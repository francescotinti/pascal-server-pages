unit pspweb;

{ Gestione di una richiesta HTTP per le pagine .psp e i file statici, sopra fcl-web.
  Non dipende dal tipo di applicazione: la usano sia il server incorporato (pspd) sia FastCGI. }

{$mode objfpc}{$H+}

interface

uses
  SysUtils, Classes, SyncObjs, httpdefs, httpprotocol, psptranslate, pspengine, psppaths, pspbean, pspmultipart;

type
  TPspWebHandler = class
  private
    FEngine: TPspEngine;
    FRoot: string;
    FLogFile: TFileStream;
    FLogLock: TCriticalSection;
    FActive: LongInt;
    procedure SendError(AResponse: TResponse; ACode: Integer; const ATitle, ADetail: string);
    procedure ServePage(const Page, PathInfo: string; ARequest: TRequest; AResponse: TResponse;
      RouteParams: TStrings; var ErrText: string; Controller: TPspControllerClass = nil);
    function RenderPage(const Page, PathInfo: string; ARequest: TRequest; AResponse: TResponse;
      BaseCode: Integer; const BaseText: string; out ErrText: string; out PageError: Boolean;
      RouteParams: TStrings = nil; Controller: TPspControllerClass = nil): Boolean;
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
    { Vero se il server sotto sa mandare la risposta a pezzi (quello HTTP di pspd sì, FastCGI
      no): solo allora Response.Flush manda davvero; altrimenti tutto parte alla fine. }
    Streaming: Boolean;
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

{ Il corpo della risposta, byte per byte. Non si usa Response.Content: fcl-web lo tiene come
  elenco di righe e nel mandarlo aggiunge un a-capo in fondo e riscrive i CR LF (verificato:
  "a\r\nb" usciva come "a\nb\n"), il che rovina tutto ciò che non è testo a righe. }
procedure SetBody(Response: TResponse; const Bytes: string);
begin
  Response.FreeContentStream := True;
  Response.ContentStream := TStringStream.Create(Bytes);
end;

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

{ Campi e file di un modulo multipart/form-data, nell'ordine d'invio. fcl-web li dà dall'ultimo al
  primo e scarta i file vuoti (difetto suo: pspmultipart.pas), perciò il corpo si rilegge qui. I
  file restano nei file temporanei di fcl-web, cancellati a fine richiesta: i suoi Files, letti
  dall'ultimo, sono nell'ordine d'invio. Una parte-file che non ha lì il suo file (vuota, o di due
  soli byte, o di misura diversa) si tiene in memoria. }
procedure FillFromMultipart(ARequest: TRequest; Req: TPspRequest);
var
  Parts: TPspParts;
  Body: string;
  PartIndex, FileIndex: Integer;
begin
  Body := ARequest.Content;
  Parts := PspMultipartParts(ARequest.ContentType, Body);
  FileIndex := ARequest.Files.Count - 1;
  for PartIndex := 0 to High(Parts) do
    if Parts[PartIndex].FileName = '' then
      Req.Form.Add(Parts[PartIndex].Name + '=' + Copy(Body, Parts[PartIndex].DataStart, Parts[PartIndex].DataLength))
    else
    begin
      { di un file, fra i campi resta il nome dato dal cliente }
      Req.Form.Add(Parts[PartIndex].Name + '=' + Parts[PartIndex].FileName);
      if (FileIndex >= 0) and (Parts[PartIndex].DataLength > 0)
        and (ARequest.Files[FileIndex].Size = Parts[PartIndex].DataLength)
        and (ARequest.Files[FileIndex].FileName = Parts[PartIndex].FileName) then
      begin
        Req.AddUpload(Parts[PartIndex].Name, Parts[PartIndex].FileName, Parts[PartIndex].ContentType,
          ARequest.Files[FileIndex].LocalFileName, ARequest.Files[FileIndex].Size);
        Dec(FileIndex);
      end
      else
        Req.AddUploadData(Parts[PartIndex].Name, Parts[PartIndex].FileName, Parts[PartIndex].ContentType,
          Copy(Body, Parts[PartIndex].DataStart, Parts[PartIndex].DataLength));
    end;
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
  SetBody(AResponse, '<!DOCTYPE html><meta charset="utf-8"><title>' + PspHtmlEncode(ATitle) +
    '</title><h1>' + PspHtmlEncode(ATitle) + '</h1><pre>' + PspHtmlEncode(ADetail) + '</pre>');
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

type
  TResponseAccess = class(TResponse);

type
  { Porta il risultato di una pagina nella risposta di fcl-web: stato, intestazioni e cookie una
    volta sola (alla fine, o al primo Response.Flush), poi il contenuto. }
  TPageOutput = class
    Response: TResponse;
    Secure: Boolean;
    HeadDone: Boolean;
    procedure ApplyHead(Resp: TPspResponse);
    procedure Flush(Resp: TPspResponse; const Chunk: string);
    procedure SendPiece(const Chunk: string; Last: Boolean);
  end;

procedure TPageOutput.ApplyHead(Resp: TPspResponse);
var
  Cookie: TCookie;
  I, Days: Integer;
  Opt: string;
begin
  if HeadDone then
    Exit;
  HeadDone := True;
  Response.Code := Resp.StatusCode;
  Response.CodeText := Resp.StatusText;
  Response.ContentType := Resp.ContentType;
  for I := 0 to Resp.Headers.Count - 1 do
    Response.SetCustomHeader(Resp.Headers.Names[I], Resp.Headers.ValueFromIndex[I]);
  for I := 0 to Resp.Cookies.Count - 1 do
  begin
    Cookie := Response.Cookies.Add;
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
    Cookie := Response.Cookies.Add;
    Cookie.Name := PspSessionCookie;
    Cookie.Value := Resp.NewSessionId;
    Cookie.Path := '/';
    Cookie.HttpOnly := True;
    Cookie.SameSite := ssLax;
    Cookie.Secure := Secure;
  end;
end;

{ Un pezzo di pagina mandato subito. La lunghezza totale non si conosce: niente Content-Length,
  la fine della risposta è la chiusura della connessione (il server di fcl-web la chiude comunque
  dopo ogni richiesta). }
procedure TPageOutput.SendPiece(const Chunk: string; Last: Boolean);
begin
  SetBody(Response, Chunk);
  if not Response.HeadersSent then
  begin
    Response.SetHeader(hhContentLength, '');
    Response.SetCustomHeader('Connection', 'close');
    { nginx, se c'è, non deve trattenere i pezzi per mandarli tutti insieme }
    Response.SetCustomHeader('X-Accel-Buffering', 'no');
    Response.SendHeaders;
  end;
  if Last then
    Response.SendContent
  else if Chunk <> '' then
    TResponseAccess(Response).DoSendContent;
end;

procedure TPageOutput.Flush(Resp: TPspResponse; const Chunk: string);
begin
  ApplyHead(Resp);
  SendPiece(Chunk, False);
end;

{ Esegue una pagina e ne porta il risultato nella risposta. BaseCode è lo stato di partenza
  (200, oppure 404/500 per le pagine d'errore): la pagina può cambiarlo. Se la pagina fallisce
  restituisce falso senza toccare la risposta; PageError dice se l'errore è della pagina.
  Eccezione: se la pagina fallisce dopo un Response.Flush la risposta è già in viaggio e non si
  può più sostituire con una pagina d'errore: si chiude lì (vero, con ErrText per il registro). }
function TPspWebHandler.RenderPage(const Page, PathInfo: string; ARequest: TRequest;
  AResponse: TResponse; BaseCode: Integer; const BaseText: string; out ErrText: string;
  out PageError: Boolean; RouteParams: TStrings; Controller: TPspControllerClass): Boolean;
var
  Req: TPspRequest;
  Resp: TPspResponse;
  Adapter: THeaderAdapter;
  Output: TPageOutput;
  I: Integer;
begin
  Result := False;
  PageError := False;
  ErrText := '';
  Req := TPspRequest.Create;
  Resp := TPspResponse.Create;
  Adapter := THeaderAdapter.Create;
  Output := TPageOutput.Create;
  try
    Output.Response := AResponse;
    { Secure solo se un proxy fidato dichiara che il client è arrivato in HTTPS }
    Output.Secure := TrustProxy and (LowerCase(ARequest.GetCustomHeader('X-Forwarded-Proto')) = 'https');
    Adapter.Request := ARequest;
    Req.Method := ARequest.Method;
    Req.URL := ARequest.URL;
    Req.PathInfo := PathInfo;
    Req.QueryStringRaw := ARequest.QueryString;
    Req.RemoteAddr := PspClientAddress(ARequest.RemoteAddress, ARequest.GetCustomHeader('X-Forwarded-For'), TrustProxy);
    Req.HeaderLookup := @Adapter.Lookup;
    CopyFields(ARequest.QueryFields, Req.Query);
    { i parametri dell'indirizzo ("/prodotto/{id}") si leggono come quelli dopo il "?", e
      vincono su un parametro con lo stesso nome messo dal visitatore }
    if RouteParams <> nil then
      for I := 0 to RouteParams.Count - 1 do
      begin
        while Req.Query.IndexOfName(RouteParams.Names[I]) >= 0 do
          Req.Query.Delete(Req.Query.IndexOfName(RouteParams.Names[I]));
        Req.Query.Add(RouteParams[I]);
      end;
    if (ARequest.Content <> '') and PspIsMultipart(ARequest.ContentType) then
      FillFromMultipart(ARequest, Req)
    else
      CopyFields(ARequest.ContentFields, Req.Form);
    CopyFields(ARequest.CookieFields, Req.Cookies);
    Resp.StatusCode := BaseCode;
    Resp.StatusText := BaseText;
    if Streaming then
      Resp.OnFlush := @Output.Flush;
    try
      if Controller <> nil then
        FEngine.RenderController(Controller, Req, Resp)
      else
        FEngine.Render(Page, Req, Resp);
      if Resp.Flushed then
        Output.SendPiece(Resp.Body, True)
      else
      begin
        Output.ApplyHead(Resp);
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
          SetBody(AResponse, Resp.Body);
      end;
      Result := True;
    except
      on E: Exception do
      begin
        PageError := E is EPspError;
        if PageError then
          ErrText := StringReplace(E.Message, FRoot + '/', '', [])
        else
          ErrText := E.ClassName + ': ' + E.Message;
        if not Quiet then
          WriteLn(StdErr, E.Message);
        if Resp.Flushed and AResponse.HeadersSent and not AResponse.ContentSent then
        begin
          try
            if DevMode and PageError then
              Output.SendPiece(#10'<pre>' + PspHtmlEncode(ErrText) + '</pre>', True)
            else
              Output.SendPiece('', True);
          except
            { il client se n'è andato: non c'è più nessuno a cui dirlo }
          end;
          Result := True;
        end;
      end;
    end;
  finally
    Output.Free;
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

{ Esegue una pagina per un visitatore; se fallisce manda la pagina d'errore. }
procedure TPspWebHandler.ServePage(const Page, PathInfo: string; ARequest: TRequest;
  AResponse: TResponse; RouteParams: TStrings; var ErrText: string; Controller: TPspControllerClass);
var
  Detail: string;
  PageError, Ok: Boolean;
begin
  Ok := RenderPage(Page, PathInfo, ARequest, AResponse, 200, 'OK', ErrText, PageError, RouteParams, Controller);
  if Ok then
    Exit;
  { in sviluppo si mostra sempre il dettaglio; altrimenti la pagina d'errore del sito }
  if DevMode and PageError then
    SendError(AResponse, 500, '500 Errore nella pagina', ErrText)
  else if not ErrorPage(500, 'Internal Server Error', PathInfo, Page, ARequest, AResponse, ErrText) then
  begin
    if PageError then
      Detail := '500 Errore nella pagina'
    else
      Detail := '500 Errore interno';
    SendError(AResponse, 500, Detail, '');
  end;
end;

procedure TPspWebHandler.Handle(ARequest: TRequest; AResponse: TResponse);
var
  PathInfo, Full, Mime, ErrText, Target: string;
  Started: QWord;
  Params: TStringList;
  Controller: TPspControllerClass;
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
  else if (ARequest.Content <> '') and PspIsMultipart(ARequest.ContentType)
      and not PspMultipartIsComplete(ARequest.ContentType, ARequest.Content) then
    { un modulo con file dev'essere intero: senza confine o senza la riga di chiusura fcl-web
      non legge nulla e non lo dice; è una richiesta sbagliata, non un modulo vuoto }
    SendError(AResponse, 400, '400 Richiesta non valida', '')
  else
    case PspResolve(FRoot, PathInfo, Full, Mime) of
      pkPage:
        ServePage(Full, PathInfo, ARequest, AResponse, nil, ErrText);
      pkStatic:
        ServeStatic(Full, Mime, ARequest, AResponse);
    else
      begin
        { nessun file a quell'indirizzo: forse è un indirizzo con parametri (Server.Route) }
        Params := TStringList.Create;
        try
          Controller := nil;
          if FEngine.MatchRoute(PathInfo, Target, Controller, Params) and (Controller <> nil) then
            ServePage('', PathInfo, ARequest, AResponse, Params, ErrText, Controller)
          else if (Controller = nil) and (Target <> '') and (PspResolve(FRoot, Target, Full, Mime) = pkPage) then
            ServePage(Full, PathInfo, ARequest, AResponse, Params, ErrText)
          else if not ErrorPage(404, 'Not Found', PathInfo, '', ARequest, AResponse, ErrText) then
            SendError(AResponse, 404, '404 Pagina non trovata', PathInfo);
        finally
          Params.Free;
        end;
      end;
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
