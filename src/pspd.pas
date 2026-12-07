program pspd;

{ Server delle pagine .psp: fcl-web con server HTTP incorporato.

  Uso: pspd [--root=CARTELLA] [--port=N] [--dev] [--no-cache] [--quiet]
            [--time-limit=MS] [--memory-limit=MB] [--max-request=KB] [--max-fields=N]
            [--max-sessions=N] [--trust-proxy] [--log=FILE]

  Ascolta solo su 127.0.0.1. Serve soltanto file .psp sotto la cartella radice.
  Senza --dev gli errori delle pagine vanno solo su stderr e il client riceve un 500 generico. }

{$mode objfpc}{$H+}

uses
  { cmem per primo: con il gestore di memoria predefinito di FPC un blocco ancora vivo trattiene
    l'intero pezzo di heap del thread che l'ha allocato (misurato: 128 KB per sessione). }
  {$ifdef unix}cmem, cthreads,{$endif}
  pspmemlimit, SysUtils, Classes, SyncObjs, httpdefs, httproute, fphttpapp, psptranslate, pspengine;

{$ifdef unix}
function c_realpath(path, resolved: PChar): PChar; cdecl; external 'c' name 'realpath';
procedure c_free(p: Pointer); cdecl; external 'c' name 'free';
{$endif}

var
  Engine: TPspEngine;
  Root: string;
  Quiet: Boolean = False;
  DevMode: Boolean = False;
  TrustProxy: Boolean = False;
  MaxRequestBytes: Int64 = 1024 * 1024;
  MaxFields: Integer = 1000;
  LogFile: TFileStream = nil;
  LogLock: TCriticalSection;

{ Una riga per richiesta: ora, indirizzo, metodo, percorso, stato, millisecondi, eventuale errore.
  Dal percorso e dal messaggio si tolgono i caratteri di controllo: niente righe false nel registro. }
procedure LogLine(const Addr, Method, Path: string; Status: Integer; Ms: QWord; const Err: string);
var
  S: string;
  I: Integer;
begin
  if LogFile = nil then
    Exit;
  S := Path;
  if Err <> '' then
    S := S + ' "' + Err + '"';
  for I := 1 to Length(S) do
    if S[I] < ' ' then
      S[I] := '?';
  S := Format('%s %s %s %d %dms %s'#10,
    [FormatDateTime('yyyy-mm-dd"T"hh:nn:ss', Now), Addr, Method, Status, Ms, S]);
  LogLock.Acquire;
  try
    LogFile.WriteBuffer(S[1], Length(S));
  finally
    LogLock.Release;
  end;
end;

{ Percorso reale: senza "." e "..", con i collegamenti simbolici risolti. '' se non esiste. }
function RealPath(const Path: string): string;
{$ifdef unix}
var
  P: PChar;
begin
  Result := '';
  P := c_realpath(PChar(Path), nil);
  if P <> nil then
  begin
    Result := P;
    c_free(P);
  end;
end;
{$else}
begin
  Result := ExpandFileName(Path);
  if not (FileExists(Result) or DirectoryExists(Result)) then
    Result := '';
end;
{$endif}

function IsUnderRoot(const Full: string): Boolean;
begin
  Result := (Full = Root) or (Copy(Full, 1, Length(Root) + 1) = Root + '/');
end;

{ Dal percorso della richiesta al file sotto Root; '' se non ammesso.
  Il confronto con la radice si fa sul percorso REALE: "..", byte nulli e collegamenti simbolici
  che portano fuori dalla radice non passano. }
function ResolvePage(const PathInfo: string): string;
var
  Full: string;
begin
  Result := '';
  if (PathInfo = '') or (PathInfo[1] <> '/') or (Pos(#0, PathInfo) > 0) or (Pos('\', PathInfo) > 0) then
    Exit;
  Full := RealPath(Root + PathInfo);
  if (Full = '') or not IsUnderRoot(Full) then
    Exit;
  if DirectoryExists(Full) then
  begin
    Full := RealPath(Full + '/index.psp');
    if (Full = '') or not IsUnderRoot(Full) then
      Exit;
  end;
  if ExtractFileExt(Full) <> '.psp' then
    Exit;
  if not FileExists(Full) then
    Exit;
  Result := Full;
end;

procedure SendError(AResponse: TResponse; ACode: Integer; const ATitle, ADetail: string);
begin
  AResponse.Code := ACode;
  AResponse.ContentType := 'text/html; charset=utf-8';
  AResponse.Content := '<!DOCTYPE html><meta charset="utf-8"><title>' + PspHtmlEncode(ATitle) +
    '</title><h1>' + PspHtmlEncode(ATitle) + '</h1><pre>' + PspHtmlEncode(ADetail) + '</pre>';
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

procedure CopyFields(Source: TStrings; Dest: TStrings);
var
  I: Integer;
begin
  for I := 0 to Source.Count - 1 do
    Dest.Add(Source[I]);
end;

procedure HandleRequest(ARequest: TRequest; AResponse: TResponse);
var
  Page, PathInfo, Detail: string;
  Req: TPspRequest;
  Resp: TPspResponse;
  Adapter: THeaderAdapter;
  Cookie: TCookie;
  I: Integer;
  Started: QWord;
  Secure: Boolean;
  ErrText: string;
begin
  Started := GetTickCount64;
  ErrText := '';
  PathInfo := ARequest.PathInfo;
  if PathInfo = '' then
    PathInfo := '/';
  { Nota: il server incorporato ha già letto tutto il corpo quando si arriva qui. Il tetto vero
    alla dimensione della richiesta va messo nel proxy davanti (nginx: client_max_body_size). }
  if (ARequest.ContentLength > MaxRequestBytes) or
     (ARequest.QueryFields.Count > MaxFields) or (ARequest.ContentFields.Count > MaxFields) then
  begin
    SendError(AResponse, 413, '413 Richiesta troppo grande', '');
    LogLine(ARequest.RemoteAddress, ARequest.Method, PathInfo, 413, GetTickCount64 - Started, '');
    Exit;
  end;
  Page := ResolvePage(PathInfo);
  if Page = '' then
  begin
    SendError(AResponse, 404, '404 Pagina non trovata', PathInfo);
    LogLine(ARequest.RemoteAddress, ARequest.Method, PathInfo, 404, GetTickCount64 - Started, '');
    Exit;
  end;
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
    try
      Engine.Render(Page, Req, Resp);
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
      AResponse.Content := Resp.Body;
    except
      on E: EPspError do
      begin
        ErrText := StringReplace(E.Message, Root + '/', '', []);
        if not Quiet then
          WriteLn(StdErr, E.Message);
        if DevMode then
          Detail := StringReplace(E.Message, Root + '/', '', [])
        else
          Detail := '';
        SendError(AResponse, 500, '500 Errore nella pagina', Detail);
      end;
      on E: Exception do
      begin
        ErrText := E.ClassName + ': ' + E.Message;
        if not Quiet then
          WriteLn(StdErr, E.ClassName, ': ', E.Message);
        SendError(AResponse, 500, '500 Errore interno', '');
      end;
    end;
  finally
    Adapter.Free;
    Req.Free;
    Resp.Free;
  end;
  LogLine(ARequest.RemoteAddress, ARequest.Method, PathInfo, AResponse.Code, GetTickCount64 - Started, ErrText);
end;

function ArgValue(const Arg, Name: string; out Value: string): Boolean;
begin
  Result := Copy(Arg, 1, Length(Name) + 1) = Name + '=';
  if Result then
    Value := Copy(Arg, Length(Name) + 2, MaxInt);
end;

var
  I, Port: Integer;
  V: string;
begin
  Root := GetCurrentDir;
  Port := 8080;
  LogLock := TCriticalSection.Create;
  Engine := TPspEngine.Create;
  for I := 1 to ParamCount do
  begin
    if ArgValue(ParamStr(I), '--root', V) then
      Root := V
    else if ArgValue(ParamStr(I), '--port', V) then
      Port := StrToInt(V)
    else if ArgValue(ParamStr(I), '--time-limit', V) then
      Engine.TimeLimitMs := StrToInt(V)
    else if ArgValue(ParamStr(I), '--memory-limit', V) then
      Engine.MemoryLimit := PtrInt(StrToInt(V)) * 1024 * 1024
    else if ArgValue(ParamStr(I), '--max-request', V) then
      MaxRequestBytes := Int64(StrToInt(V)) * 1024
    else if ArgValue(ParamStr(I), '--max-fields', V) then
      MaxFields := StrToInt(V)
    else if ArgValue(ParamStr(I), '--max-sessions', V) then
      Engine.MaxSessions := StrToInt(V)
    else if ArgValue(ParamStr(I), '--log', V) then
    begin
      if FileExists(V) then
        LogFile := TFileStream.Create(V, fmOpenWrite or fmShareDenyNone)
      else
        LogFile := TFileStream.Create(V, fmCreate or fmShareDenyNone);
      LogFile.Seek(0, soEnd);
    end
    else if ParamStr(I) = '--trust-proxy' then
      TrustProxy := True
    else if ParamStr(I) = '--no-cache' then
      Engine.CacheEnabled := False
    else if ParamStr(I) = '--dev' then
      DevMode := True
    else if ParamStr(I) = '--quiet' then
      Quiet := True
    else
    begin
      WriteLn(StdErr, 'Uso: pspd [--root=CARTELLA] [--port=N] [--dev] [--no-cache] [--quiet] ' +
        '[--time-limit=MS] [--memory-limit=MB] [--max-request=KB] [--max-fields=N] ' +
        '[--max-sessions=N] [--trust-proxy] [--log=FILE]');
      Halt(2);
    end;
  end;
  V := RealPath(Root);
  if (V = '') or not DirectoryExists(V) then
  begin
    WriteLn(StdErr, 'Cartella radice inesistente: ', Root);
    Halt(2);
  end;
  Root := ExcludeTrailingPathDelimiter(V);
  HTTPRouter.RegisterRoute('/*', @HandleRequest, True);
  Application.Address := '127.0.0.1';
  Application.Port := Port;
  Application.Threaded := True;
  Application.Initialize;
  if not Quiet then
    WriteLn('pspd: http://127.0.0.1:', Port, '/  radice ', Root,
      '  cache ', BoolToStr(Engine.CacheEnabled, 'attiva', 'disattivata'),
      '  limiti ', Engine.TimeLimitMs, ' ms / ', Engine.MemoryLimit div (1024 * 1024), ' MB',
      BoolToStr(DevMode, '  [sviluppo: errori mostrati al client]', ''));
  Application.Run;
end.
