unit pspweb;

{ Gestione di una richiesta HTTP per le pagine .psp e i file statici, sopra fcl-web.
  Non dipende dal tipo di applicazione: la usano sia il server incorporato (pspd) sia FastCGI. }

{$mode objfpc}{$H+}

interface

uses
  SysUtils, Classes, SyncObjs, httpdefs, psptranslate, pspengine, psppaths;

type
  TPspWebHandler = class
  private
    FEngine: TPspEngine;
    FRoot: string;
    FLogFile: TFileStream;
    FLogLock: TCriticalSection;
    FActive: LongInt;
    procedure SendError(AResponse: TResponse; ACode: Integer; const ATitle, ADetail: string);
    function RenderPage(const Page, PathInfo: string; ARequest: TRequest; AResponse: TResponse;
      BaseCode: Integer; const BaseText: string; out ErrText: string; out PageError: Boolean): Boolean;
    function ErrorPage(Code: Integer; const CodeText, PathInfo, Failed: string; ARequest: TRequest;
      AResponse: TResponse; var ErrText: string): Boolean;
    procedure ServeStatic(const FileName, Mime: string; ARequest: TRequest; AResponse: TResponse);
    procedure LogLine(const Addr, Method, Path: string; Status: Integer; Ms: QWord; const Err: string);
  public
    { Mostra al client il dettaglio degli errori delle pagine. }
    DevMode: Boolean;
    { Non scrive gli errori su stderr. }
    Quiet: Boolean;
    { Si fida di X-Forwarded-Proto per mettere Secure sui cookie. }
    TrustProxy: Boolean;
    MaxRequestBytes: Int64;
    MaxFields: Integer;
    { Arresto in corso: le nuove richieste ricevono 503. }
    Stopping: Boolean;
    { ARoot deve esistere. Il motore è creato e posseduto dal gestore. }
    constructor Create(const ARoot: string);
    destructor Destroy; override;
    procedure OpenLog(const FileName: string);
    procedure Handle(ARequest: TRequest; AResponse: TResponse);
    { Richieste in corso in questo momento. }
    property ActiveRequests: LongInt read FActive;
    property Engine: TPspEngine read FEngine;
    property Root: string read FRoot;
  end;

implementation

uses
  {$ifdef unix}BaseUnix,{$endif} DateUtils;

type
  TRequestAccess = class(TRequest);

{ ---------- file temporanei degli upload ----------

  fcl-web li crea nella cartella temporanea comune con nomi prevedibili (CGI00000.tmp, ...) scelti
  con un controllo "esiste?" seguito dalla creazione: due richieste insieme possono scegliere lo
  stesso nome, e in una /tmp condivisa un altro utente può preparare un collegamento simbolico con
  quel nome. Qui: una cartella privata (0700, creata con mkdtemp) e nomi casuali di 128 bit. }

{$ifdef unix}
function c_mkdtemp(Template: PChar): PChar; cdecl; external 'c' name 'mkdtemp';
{$endif}

var
  UploadTempDir: string = '';

function RandomTempName(const Dir, Prefix: string): string;
var
  F: TFileStream;
  Buf: array[0..15] of Byte;
  I: Integer;
  Base: string;
begin
  F := TFileStream.Create('/dev/urandom', fmOpenRead or fmShareDenyNone);
  try
    F.ReadBuffer(Buf, SizeOf(Buf));
  finally
    F.Free;
  end;
  if Dir <> '' then
    Base := IncludeTrailingPathDelimiter(Dir)
  else
    Base := GetTempDir;
  Result := Base + Prefix;
  for I := 0 to High(Buf) do
    Result := Result + LowerCase(IntToHex(Buf[I], 2));
  Result := Result + '.tmp';
end;

procedure SetupUploadTemp;
{$ifdef unix}
var
  Template: string;
begin
  if UploadTempDir <> '' then
    Exit;
  Template := IncludeTrailingPathDelimiter(GetTempDir) + 'psp-upload-XXXXXX';
  UniqueString(Template);
  if c_mkdtemp(PChar(Template)) = nil then
    raise Exception.Create('Impossibile creare la cartella temporanea per gli upload');
  UploadTempDir := Template;
  TRequest.DefaultRequestUploadDir := UploadTempDir;
  OnGetTempFile := @RandomTempName;
end;
{$else}
begin
end;
{$endif}

procedure RemoveUploadTemp;
var
  Rec: TSearchRec;
begin
  if UploadTempDir = '' then
    Exit;
  if FindFirst(UploadTempDir + '/*.tmp', faAnyFile, Rec) = 0 then
  begin
    repeat
      DeleteFile(UploadTempDir + '/' + Rec.Name);
    until FindNext(Rec) <> 0;
    FindClose(Rec);
  end;
  RemoveDir(UploadTempDir);
  UploadTempDir := '';
end;

type
  THeaderAdapter = class
    Request: TRequest;
    function Lookup(const Name: string): string;
  end;

function THeaderAdapter.Lookup(const Name: string): string;
begin
  Result := Request.GetFieldByName(Name);
end;

procedure CopyFields(Source, Dest: TStrings);
var
  I: Integer;
begin
  for I := 0 to Source.Count - 1 do
    Dest.Add(Source[I]);
end;

{ Data HTTP (sempre GMT, nomi inglesi indipendenti dalla lingua del sistema). }
function HttpDate(UnixTime: Int64): string;
const
  Days: array[1..7] of string = ('Sun', 'Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat');
  Months: array[1..12] of string = ('Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep',
    'Oct', 'Nov', 'Dec');
var
  D: TDateTime;
  Y, M, Dy, H, N, S, Ms: Word;
begin
  D := UnixToDateTime(UnixTime);
  DecodeDate(D, Y, M, Dy);
  DecodeTime(D, H, N, S, Ms);
  Result := Format('%s, %.2d %s %.4d %.2d:%.2d:%.2d GMT', [Days[DayOfWeek(D)], Dy, Months[M], Y, H, N, S]);
end;

constructor TPspWebHandler.Create(const ARoot: string);
begin
  FRoot := ExcludeTrailingPathDelimiter(PspRealPath(ARoot));
  if (FRoot = '') or not DirectoryExists(FRoot) then
    raise Exception.CreateFmt('Cartella radice inesistente: %s', [ARoot]);
  SetupUploadTemp;
  FEngine := TPspEngine.Create;
  FEngine.IncludeRoot := FRoot;
  FLogLock := TCriticalSection.Create;
  MaxRequestBytes := 1024 * 1024;
  MaxFields := 1000;
end;

destructor TPspWebHandler.Destroy;
begin
  FEngine.Free;
  FLogFile.Free;
  FLogLock.Free;
  inherited;
end;

procedure TPspWebHandler.OpenLog(const FileName: string);
begin
  if FileExists(FileName) then
    FLogFile := TFileStream.Create(FileName, fmOpenWrite or fmShareDenyNone)
  else
    FLogFile := TFileStream.Create(FileName, fmCreate or fmShareDenyNone);
  FLogFile.Seek(0, soEnd);
end;

{ Una riga per richiesta: ora, indirizzo, metodo, stato, millisecondi, percorso, eventuale errore.
  Dal percorso e dal messaggio si tolgono i caratteri di controllo: niente righe false nel registro. }
procedure TPspWebHandler.LogLine(const Addr, Method, Path: string; Status: Integer; Ms: QWord;
  const Err: string);
var
  S: string;
  I: Integer;
begin
  if FLogFile = nil then
    Exit;
  S := Path;
  if Err <> '' then
    S := S + ' "' + Err + '"';
  for I := 1 to Length(S) do
    if S[I] < ' ' then
      S[I] := '?';
  S := Format('%s %s %s %d %dms %s'#10,
    [FormatDateTime('yyyy-mm-dd"T"hh:nn:ss', Now), Addr, Method, Status, Ms, S]);
  FLogLock.Acquire;
  try
    FLogFile.WriteBuffer(S[1], Length(S));
  finally
    FLogLock.Release;
  end;
end;

procedure TPspWebHandler.SendError(AResponse: TResponse; ACode: Integer; const ATitle, ADetail: string);
begin
  AResponse.Code := ACode;
  AResponse.ContentType := 'text/html; charset=utf-8';
  AResponse.Content := '<!DOCTYPE html><meta charset="utf-8"><title>' + PspHtmlEncode(ATitle) +
    '</title><h1>' + PspHtmlEncode(ATitle) + '</h1><pre>' + PspHtmlEncode(ADetail) + '</pre>';
end;

procedure TPspWebHandler.ServeStatic(const FileName, Mime: string; ARequest: TRequest;
  AResponse: TResponse);
var
  Modified: string;
{$ifdef unix}
  Info: BaseUnix.Stat;
{$endif}
begin
  if (ARequest.Method <> 'GET') and (ARequest.Method <> 'HEAD') then
  begin
    AResponse.SetCustomHeader('Allow', 'GET, HEAD');
    SendError(AResponse, 405, '405 Metodo non ammesso', '');
    Exit;
  end;
  Modified := '';
{$ifdef unix}
  if FpStat(FileName, Info) = 0 then
    Modified := HttpDate(Info.st_mtime);
{$endif}
  AResponse.ContentType := Mime;
  AResponse.SetCustomHeader('X-Content-Type-Options', 'nosniff');
  if Modified <> '' then
  begin
    AResponse.SetCustomHeader('Last-Modified', Modified);
    if ARequest.GetFieldByName('If-Modified-Since') = Modified then
    begin
      AResponse.Code := 304;
      AResponse.CodeText := 'Not Modified';
      Exit;
    end;
  end;
  if ARequest.Method = 'HEAD' then
    Exit;
  { il file si invia dallo stream, senza caricarlo in memoria }
  AResponse.ContentStream := TFileStream.Create(FileName, fmOpenRead or fmShareDenyNone);
  AResponse.FreeContentStream := True;
end;

{ Esegue una pagina e ne copia il risultato nella risposta. BaseCode è lo stato di partenza
  (200, oppure 404/500 per le pagine d'errore): la pagina può cambiarlo. Se la pagina fallisce
  restituisce falso senza toccare la risposta; PageError dice se l'errore è della pagina. }
function TPspWebHandler.RenderPage(const Page, PathInfo: string; ARequest: TRequest;
  AResponse: TResponse; BaseCode: Integer; const BaseText: string; out ErrText: string;
  out PageError: Boolean): Boolean;
var
  Req: TPspRequest;
  Resp: TPspResponse;
  Adapter: THeaderAdapter;
  Cookie: TCookie;
  I: Integer;
  Secure: Boolean;
  Opt: string;
  Days: Integer;
begin
  Result := False;
  PageError := False;
  ErrText := '';
  { Secure solo se un proxy fidato dichiara che il client è arrivato in HTTPS }
  Secure := TrustProxy and (LowerCase(ARequest.GetCustomHeader('X-Forwarded-Proto')) = 'https');
  Req := TPspRequest.Create;
  Resp := TPspResponse.Create;
  Adapter := THeaderAdapter.Create;
  try
    Adapter.Request := ARequest;
    Req.Method := ARequest.Method;
    Req.URL := ARequest.URL;
    Req.PathInfo := PathInfo;
    Req.QueryStringRaw := ARequest.QueryString;
    Req.RemoteAddr := ARequest.RemoteAddress;
    Req.HeaderLookup := @Adapter.Lookup;
    CopyFields(ARequest.QueryFields, Req.Query);
    CopyFields(ARequest.ContentFields, Req.Form);
    CopyFields(ARequest.CookieFields, Req.Cookies);
    { i file caricati stanno in file temporanei di fcl-web, cancellati a fine richiesta }
    for I := 0 to ARequest.Files.Count - 1 do
      Req.AddUpload(ARequest.Files[I].FieldName, ARequest.Files[I].FileName,
        ARequest.Files[I].ContentType, ARequest.Files[I].LocalFileName, ARequest.Files[I].Size);
    Resp.StatusCode := BaseCode;
    Resp.StatusText := BaseText;
    try
      FEngine.Render(Page, Req, Resp);
      AResponse.Code := Resp.StatusCode;
      AResponse.CodeText := Resp.StatusText;
      AResponse.ContentType := Resp.ContentType;
      for I := 0 to Resp.Headers.Count - 1 do
        AResponse.SetCustomHeader(Resp.Headers.Names[I], Resp.Headers.ValueFromIndex[I]);
      for I := 0 to Resp.Cookies.Count - 1 do
      begin
        Cookie := AResponse.Cookies.Add;
        Cookie.Name := Resp.Cookies.Names[I];
        Cookie.Value := Resp.Cookies.ValueFromIndex[I];
        Cookie.Path := '/';
        Cookie.Secure := Secure;
        { opzioni di Response.SetCookie: "giorni,httpOnly" }
        Opt := Resp.CookieOptions.Values[Cookie.Name];
        if Opt <> '' then
        begin
          Days := StrToIntDef(Copy(Opt, 1, Pos(',', Opt) - 1), 0);
          if Days > 0 then
            Cookie.Expires := LocalTimeToUniversal(Now) + Days;  { fcl-web la scrive come GMT }
          Cookie.HttpOnly := Copy(Opt, Pos(',', Opt) + 1, 1) = '1';
          Cookie.SameSite := ssLax;
        end;
      end;
      if Resp.NewSessionId <> '' then
      begin
        Cookie := AResponse.Cookies.Add;
        Cookie.Name := PspSessionCookie;
        Cookie.Value := Resp.NewSessionId;
        Cookie.Path := '/';
        Cookie.HttpOnly := True;
        Cookie.SameSite := ssLax;
        Cookie.Secure := Secure;
      end;
      if Resp.SendFilePath <> '' then
      begin
        { Response.SendFile: il file degli upload, dallo stream. Il nome è già ristretto a
          lettere, cifre, punto e trattini: può stare nell'intestazione così com'è. }
        AResponse.SetCustomHeader('X-Content-Type-Options', 'nosniff');
        if Resp.SendFileInline then
          AResponse.SetCustomHeader('Content-Disposition', 'inline; filename="' + Resp.SendFileName + '"')
        else
          AResponse.SetCustomHeader('Content-Disposition', 'attachment; filename="' + Resp.SendFileName + '"');
        AResponse.ContentStream := TFileStream.Create(Resp.SendFilePath, fmOpenRead or fmShareDenyNone);
        AResponse.FreeContentStream := True;
      end
      else
        AResponse.Content := Resp.Body;
      Result := True;
    except
      on E: EPspError do
      begin
        PageError := True;
        ErrText := StringReplace(E.Message, FRoot + '/', '', []);
        if not Quiet then
          WriteLn(StdErr, E.Message);
      end;
      on E: Exception do
      begin
        ErrText := E.ClassName + ': ' + E.Message;
        if not Quiet then
          WriteLn(StdErr, ErrText);
      end;
    end;
  finally
    Adapter.Free;
    Req.Free;
    Resp.Free;
  end;
end;

{ Pagina d'errore del sito: <radice>/404.psp o 500.psp, se c'è. Failed è la pagina che ha
  causato l'errore: una 500.psp rotta non richiama se stessa. Se la pagina d'errore fallisce a
  sua volta restituisce falso e chi chiama manda la risposta generica. }
function TPspWebHandler.ErrorPage(Code: Integer; const CodeText, PathInfo, Failed: string;
  ARequest: TRequest; AResponse: TResponse; var ErrText: string): Boolean;
var
  Page, Err2: string;
  PageError: Boolean;
begin
  Page := FRoot + '/' + IntToStr(Code) + '.psp';
  Result := (Page <> Failed) and FileExists(Page) and
    RenderPage(Page, PathInfo, ARequest, AResponse, Code, CodeText, Err2, PageError);
  if (not Result) and (Err2 <> '') then
  begin
    if ErrText <> '' then
      ErrText := ErrText + ' | ';
    ErrText := ErrText + Err2;
  end;
end;

procedure TPspWebHandler.Handle(ARequest: TRequest; AResponse: TResponse);
var
  PathInfo, Full, Mime, ErrText, Detail: string;
  Started: QWord;
  PageError: Boolean;
begin
  if Stopping then
  begin
    AResponse.SetCustomHeader('Retry-After', '5');
    SendError(AResponse, 503, '503 Servizio in arresto', '');
    Exit;
  end;
  InterlockedIncrement(FActive);
  try
  Started := GetTickCount64;
  ErrText := '';
  PathInfo := ARequest.PathInfo;
  if PathInfo = '' then
    PathInfo := '/';
  { Nota: il server incorporato ha già letto tutto il corpo quando si arriva qui. Il tetto vero
    alla dimensione della richiesta va messo nel proxy davanti (nginx: client_max_body_size). }
  if (ARequest.ContentLength > MaxRequestBytes) or
     (ARequest.QueryFields.Count > MaxFields) or (ARequest.ContentFields.Count > MaxFields) then
    SendError(AResponse, 413, '413 Richiesta troppo grande', '')
  else
    case PspResolve(FRoot, PathInfo, Full, Mime) of
      pkPage:
        if not RenderPage(Full, PathInfo, ARequest, AResponse, 200, 'OK', ErrText, PageError) then
        begin
          { in sviluppo si mostra sempre il dettaglio; altrimenti la pagina d'errore del sito }
          if DevMode and PageError then
            SendError(AResponse, 500, '500 Errore nella pagina', ErrText)
          else if not ErrorPage(500, 'Internal Server Error', PathInfo, Full, ARequest, AResponse,
            ErrText) then
          begin
            if PageError then
              Detail := '500 Errore nella pagina'
            else
              Detail := '500 Errore interno';
            SendError(AResponse, 500, Detail, '');
          end;
        end;
      pkStatic:
        ServeStatic(Full, Mime, ARequest, AResponse);
    else
      if not ErrorPage(404, 'Not Found', PathInfo, '', ARequest, AResponse, ErrText) then
        SendError(AResponse, 404, '404 Pagina non trovata', PathInfo);
    end;
  LogLine(ARequest.RemoteAddress, ARequest.Method, PathInfo, AResponse.Code, GetTickCount64 - Started,
    ErrText);
  finally
    { fcl-web non cancella da sé i file temporanei degli upload (verificato: restavano in /tmp) }
    try
      TRequestAccess(ARequest).DeleteTempUploadedFiles;
    except
    end;
    InterlockedDecrement(FActive);
  end;
end;

finalization
  RemoveUploadTemp;
end.
