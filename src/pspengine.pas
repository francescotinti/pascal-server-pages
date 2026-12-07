unit pspengine;

{ Compila ed esegue le pagine .psp con Pascal Script.

  - La pagina tradotta si compila una volta; il bytecode resta in cache e si ricompila solo quando
    il file cambia (data di modifica al nanosecondo + dimensione).
  - Lo script vede solo ciò che è registrato qui: Write e gli oggetti Request, Response, Server e
    Session (modellati su ASP), più le funzioni predefinite dell'interprete (stringhe e numeri).
    Niente file, processi o rete.
  - Ogni esecuzione ha un limite di tempo, di memoria e di dimensione dell'output.
  - Gli errori sono EPspError con file, riga e colonna DELLA PAGINA.

  L'unità non dipende da fcl-web: il server riempie un TPspRequest e legge un TPspResponse. }

{$mode objfpc}{$H+}

interface

uses
  SysUtils, Classes, SyncObjs, Contnrs, psptranslate;

const
  PspSessionCookie = 'PSPSESSIONID';

type
  TPspHeaderLookup = function(const Name: string): string of object;

  { Ciò che la pagina può leggere della richiesta. Le liste sono nome=valore. }
  TPspRequest = class
  public
    Method, URL, PathInfo, QueryStringRaw, RemoteAddr: string;
    Query, Form, Cookies, Headers: TStringList;
    HeaderLookup: TPspHeaderLookup;
    constructor Create;
    destructor Destroy; override;
    function Header(const Name: string): string;
  end;

  { Ciò che la pagina produce. Headers e Cookies sono nome=valore. }
  TPspResponse = class
  public
    StatusCode: Integer;
    StatusText: string;
    ContentType: string;
    Headers, Cookies: TStringList;
    Body: string;
    { Se non vuoto, il server deve emettere il cookie di sessione con questo valore. }
    NewSessionId: string;
    constructor Create;
    destructor Destroy; override;
  end;

  TPspEngine = class
  private
    FCache: TFPObjectHashTable;
    FLock: TCriticalSection;
    FCompileLock: TCriticalSection;
    FSessions: TObject;
    FImporter: TObject;
    FCacheEnabled: Boolean;
    FCompileCount: Int64;
    FTimeLimitMs: Integer;
    FMemoryLimit: PtrInt;
    FMaxOutputBytes: Int64;
    FMaxCachedPages: Integer;
    FSerializeCompile: Boolean;
    FIncludeRoot: string;
    function GetSessionTimeoutSecs: Integer;
    procedure SetSessionTimeoutSecs(AValue: Integer);
    function GetMaxSessions: Integer;
    procedure SetMaxSessions(AValue: Integer);
    function GetMaxSessionBytes: Integer;
    procedure SetMaxSessionBytes(AValue: Integer);
    function GetSessionCount: Integer;
    function GetCachedPages: Integer;
  public
    constructor Create;
    destructor Destroy; override;
    { Esegue la pagina. Solleva EPspError, o EFOpenError se il file manca. }
    procedure Render(const FileName: string; Request: TPspRequest; Response: TPspResponse); overload;
    { Senza richiesta: restituisce il corpo. }
    function Render(const FileName: string): string; overload;
    { Da testo in memoria: niente cache. PageName compare negli errori. }
    procedure RenderSource(const Source, PageName: string; Request: TPspRequest; Response: TPspResponse); overload;
    function RenderSource(const Source, PageName: string): string; overload;
    procedure ClearCache;
    property CacheEnabled: Boolean read FCacheEnabled write FCacheEnabled;
    property CompileCount: Int64 read FCompileCount;
    { Limiti per singola esecuzione; 0 = nessun limite. Il limite di memoria agisce solo se il
      programma usa l'unità pspmemlimit. }
    property TimeLimitMs: Integer read FTimeLimitMs write FTimeLimitMs;
    property MemoryLimit: PtrInt read FMemoryLimit write FMemoryLimit;
    property MaxOutputBytes: Int64 read FMaxOutputBytes write FMaxOutputBytes;
    property SessionTimeoutSecs: Integer read GetSessionTimeoutSecs write SetSessionTimeoutSecs;
    { Tetti alle risorse condivise fra le richieste. }
    property MaxSessions: Integer read GetMaxSessions write SetMaxSessions;
    property MaxSessionBytes: Integer read GetMaxSessionBytes write SetMaxSessionBytes;
    property SessionCount: Integer read GetSessionCount;
    property MaxCachedPages: Integer read FMaxCachedPages write FMaxCachedPages;
    property CachedPages: Integer read GetCachedPages;
    { Cartella (percorso reale) entro cui devono stare i file inclusi con <!--#include-->, e a cui
      si riferisce virtual="...". Vuota: la cartella della pagina. }
    property IncludeRoot: string read FIncludeRoot write FIncludeRoot;
    { Se vero le compilazioni avvengono una alla volta. Default: falso. }
    property SerializeCompile: Boolean read FSerializeCompile write FSerializeCompile;
  end;

function PspUrlEncode(const S: string): string;

implementation

uses
  {$ifdef unix}BaseUnix,{$endif}
  Variants, uPSCompiler, uPSRuntime, uPSUtils, uPSDebugger, pspmemlimit, psppaths;

{ ---------- richiesta e risposta ---------- }

constructor TPspRequest.Create;
begin
  Method := 'GET';
  Query := TStringList.Create;
  Form := TStringList.Create;
  Cookies := TStringList.Create;
  Headers := TStringList.Create;
end;

destructor TPspRequest.Destroy;
begin
  Query.Free;
  Form.Free;
  Cookies.Free;
  Headers.Free;
  inherited;
end;

function TPspRequest.Header(const Name: string): string;
begin
  Result := Headers.Values[Name];
  if (Result = '') and Assigned(HeaderLookup) then
    Result := HeaderLookup(Name);
end;

constructor TPspResponse.Create;
begin
  StatusCode := 200;
  StatusText := 'OK';
  ContentType := 'text/html; charset=utf-8';
  Headers := TStringList.Create;
  Cookies := TStringList.Create;
end;

destructor TPspResponse.Destroy;
begin
  Headers.Free;
  Cookies.Free;
  inherited;
end;

function PspUrlEncode(const S: string): string;
var
  I: Integer;
begin
  Result := '';
  for I := 1 to Length(S) do
    if S[I] in ['A'..'Z', 'a'..'z', '0'..'9', '-', '_', '.', '~'] then
      Result := Result + S[I]
    else
      Result := Result + '%' + IntToHex(Ord(S[I]), 2);
end;

{ Un valore che finisce in un'intestazione HTTP non può contenere ritorni a capo. }
procedure CheckHeaderText(const What, S: string);
var
  I: Integer;
begin
  for I := 1 to Length(S) do
    if S[I] in [#0, #10, #13] then
      raise Exception.CreateFmt('%s: caratteri di controllo non ammessi', [What]);
end;

procedure CheckToken(const What, S: string);
var
  I: Integer;
begin
  if S = '' then
    raise Exception.CreateFmt('%s: nome vuoto', [What]);
  for I := 1 to Length(S) do
    if not (S[I] in ['A'..'Z', 'a'..'z', '0'..'9', '-', '_', '.']) then
      raise Exception.CreateFmt('%s: nome non valido', [What]);
end;

{ ---------- sessioni (in memoria) ---------- }

type
  TSessionData = class
    Values: TStringList;
    LastUsed: TDateTime;
    Bytes: Integer;
    Csrf: string;
    constructor Create;
    destructor Destroy; override;
  end;

  TSessionStore = class
  private
    FItems: TFPObjectHashTable;
    FLock: TCriticalSection;
    FLastPurge: TDateTime;
    FExpired: TStringList;
    procedure Purge(Force: Boolean);
    procedure CollectExpired(Item: TObject; const Key: string; var Continue: Boolean);
    { Sotto lock. Restituisce la sessione, creandola (con nuovo Id) se manca. }
    function Need(var Id: string): TSessionData;
  public
    TimeoutSecs: Integer;
    MaxSessions: Integer;
    MaxSessionBytes: Integer;
    function Count: Integer;
    { Token anti-CSRF della sessione; crea sessione e token se mancano. }
    function CsrfToken(var Id: string): string;
    function CheckCsrf(const Id, Value: string): Boolean;
    { Stessi dati sotto un nuovo identificativo; il vecchio smette di valere. }
    procedure Regenerate(var Id: string);
    constructor Create;
    destructor Destroy; override;
    { Vero se l'identificativo esiste e non è scaduto; ne rinnova la scadenza. }
    function Touch(const Id: string): Boolean;
    function Get(const Id, Name: string): string;
    { Con Id vuoto crea la sessione e ne restituisce l'identificativo. }
    procedure Put(var Id: string; const Name, Value: string);
    procedure Abandon(const Id: string);
  end;

constructor TSessionData.Create;
begin
  Values := TStringList.Create;
  LastUsed := Now;
end;

destructor TSessionData.Destroy;
begin
  Values.Free;
  inherited;
end;

{ Identificativo di sessione: 128 bit dal generatore del sistema. Nessun ripiego più debole. }
function NewSessionId: string;
var
  F: TFileStream;
  Buf: array[0..15] of Byte;
  I: Integer;
begin
  F := TFileStream.Create('/dev/urandom', fmOpenRead or fmShareDenyNone);
  try
    F.ReadBuffer(Buf, SizeOf(Buf));
  finally
    F.Free;
  end;
  Result := '';
  for I := 0 to High(Buf) do
    Result := Result + LowerCase(IntToHex(Buf[I], 2));
end;

constructor TSessionStore.Create;
begin
  FItems := TFPObjectHashTable.Create(True);
  FLock := TCriticalSection.Create;
  FExpired := TStringList.Create;
  TimeoutSecs := 20 * 60;
  MaxSessions := 10000;
  MaxSessionBytes := 64 * 1024;
  FLastPurge := Now;
end;

destructor TSessionStore.Destroy;
begin
  FItems.Free;
  FLock.Free;
  FExpired.Free;
  inherited;
end;

procedure TSessionStore.CollectExpired(Item: TObject; const Key: string; var Continue: Boolean);
begin
  if (Now - TSessionData(Item).LastUsed) * SecsPerDay > TimeoutSecs then
    FExpired.Add(Key);
  Continue := True;
end;

{ Chiamata sotto lock. Al più una passata al minuto, a meno di Force. }
procedure TSessionStore.Purge(Force: Boolean);
var
  I: Integer;
begin
  if (not Force) and ((Now - FLastPurge) * SecsPerDay < 60) then
    Exit;
  FLastPurge := Now;
  FExpired.Clear;
  FItems.Iterate(@CollectExpired);
  for I := 0 to FExpired.Count - 1 do
    FItems.Delete(FExpired[I]);
  FExpired.Clear;
end;

function TSessionStore.Touch(const Id: string): Boolean;
var
  D: TSessionData;
begin
  Result := False;
  if Id = '' then
    Exit;
  FLock.Acquire;
  try
    D := TSessionData(FItems.Items[Id]);
    if D = nil then
      Exit;
    if (Now - D.LastUsed) * SecsPerDay > TimeoutSecs then
    begin
      FItems.Delete(Id);
      Exit;
    end;
    D.LastUsed := Now;
    Result := True;
  finally
    FLock.Release;
  end;
end;

function TSessionStore.Get(const Id, Name: string): string;
var
  D: TSessionData;
begin
  Result := '';
  if Id = '' then
    Exit;
  FLock.Acquire;
  try
    D := TSessionData(FItems.Items[Id]);
    if D <> nil then
      Result := D.Values.Values[Name];
  finally
    FLock.Release;
  end;
end;

function TSessionStore.Count: Integer;
begin
  FLock.Acquire;
  try
    Result := FItems.Count;
  finally
    FLock.Release;
  end;
end;

function TSessionStore.Need(var Id: string): TSessionData;
begin
  Result := nil;
  if Id <> '' then
    Result := TSessionData(FItems.Items[Id]);
  if Result = nil then
  begin
    Purge(False);
    { Al tetto si eliminano le scadute; le sessioni vive non si scartano mai: chi inonda il
      server non deve poter disconnettere gli altri. }
    if (MaxSessions > 0) and (FItems.Count >= MaxSessions) then
    begin
      { al più una passata forzata al secondo: sotto inondazione il rifiuto deve costare poco }
      if (Now - FLastPurge) * SecsPerDay >= 1 then
        Purge(True);
      if FItems.Count >= MaxSessions then
        raise Exception.Create('troppe sessioni aperte');
    end;
    Id := NewSessionId;
    Result := TSessionData.Create;
    FItems.Add(Id, Result);
  end;
end;

procedure TSessionStore.Put(var Id: string; const Name, Value: string);
var
  D: TSessionData;
  I, NewBytes: Integer;
begin
  if Pos('=', Name) > 0 then
    raise Exception.Create('Session: nome non valido');
  FLock.Acquire;
  try
    D := Need(Id);
    I := D.Values.IndexOfName(Name);
    NewBytes := D.Bytes + Length(Name) + Length(Value) + 1;
    if I >= 0 then
      Dec(NewBytes, Length(D.Values[I]));
    if (MaxSessionBytes > 0) and (NewBytes > MaxSessionBytes) then
      raise Exception.Create('Session: troppi dati in sessione');
    D.Bytes := NewBytes;
    { Values[] cancellerebbe la voce se il valore è vuoto: qui una stringa vuota resta un valore }
    if I >= 0 then
      D.Values[I] := Name + '=' + Value
    else
      D.Values.Add(Name + '=' + Value);
  finally
    FLock.Release;
  end;
end;

function TSessionStore.CsrfToken(var Id: string): string;
var
  D: TSessionData;
begin
  FLock.Acquire;
  try
    D := Need(Id);
    if D.Csrf = '' then
      D.Csrf := NewSessionId;
    Result := D.Csrf;
  finally
    FLock.Release;
  end;
end;

function TSessionStore.CheckCsrf(const Id, Value: string): Boolean;
var
  D: TSessionData;
  Expected: string;
  I: Integer;
  Diff: Byte;
begin
  Result := False;
  if (Id = '') or (Value = '') then
    Exit;
  FLock.Acquire;
  try
    D := TSessionData(FItems.Items[Id]);
    if D = nil then
      Exit;
    Expected := D.Csrf;
  finally
    FLock.Release;
  end;
  if (Expected = '') or (Length(Expected) <> Length(Value)) then
    Exit;
  { confronto a tempo costante }
  Diff := 0;
  for I := 1 to Length(Expected) do
    Diff := Diff or (Ord(Expected[I]) xor Ord(Value[I]));
  Result := Diff = 0;
end;

procedure TSessionStore.Regenerate(var Id: string);
var
  Old, Fresh: TSessionData;
  NewId: string;
begin
  if Id = '' then
    Exit;
  FLock.Acquire;
  try
    Old := TSessionData(FItems.Items[Id]);
    if Old = nil then
      Exit;
    NewId := NewSessionId;
    Fresh := TSessionData.Create;
    Fresh.Values.Assign(Old.Values);
    Fresh.Bytes := Old.Bytes;
    Fresh.Csrf := Old.Csrf;
    FItems.Add(NewId, Fresh);
    FItems.Delete(Id);
    Id := NewId;
  finally
    FLock.Release;
  end;
end;

procedure TSessionStore.Abandon(const Id: string);
begin
  if Id = '' then
    Exit;
  FLock.Acquire;
  try
    FItems.Delete(Id);
  finally
    FLock.Release;
  end;
end;

{ ---------- contesto di esecuzione e oggetti visti dallo script ---------- }

type
  TLimitHit = (lhNone, lhTime, lhMemory, lhOutput);

  TRunContext = class;

  TScriptObject = class
    Ctx: TRunContext;
  end;

  TScriptRequest = class(TScriptObject)
    function QueryString(const Name: string): string;
    function Form(const Name: string): string;
    function Cookies(const Name: string): string;
    function ServerVariables(const Name: string): string;
  end;

  TScriptResponse = class(TScriptObject)
    procedure Write(const V: Variant);
    procedure Redirect(const URL: string);
    procedure AddHeader(const Name, Value: string);
    procedure Clear;
    procedure Finish;
  end;

  TScriptServer = class(TScriptObject)
    function HTMLEncode(const S: string): string;
    function URLEncode(const S: string): string;
  end;

  TScriptSession = class(TScriptObject)
    procedure Abandon;
    procedure Regenerate;
    function CheckCsrf(const Value: string): Boolean;
  end;

  { Contesto di una singola esecuzione: nulla qui è condiviso fra richieste. }
  TRunContext = class
    Exec: TPSExec;
    Request: TPspRequest;
    Response: TPspResponse;
    Sessions: TSessionStore;
    SessionId: string;
    Buffer: TMemoryStream;
    MaxOutput: Int64;
    Deadline: QWord;
    HasDeadline: Boolean;
    Ticks: Cardinal;
    LimitHit: TLimitHit;
    { dove si trovava lo script quando è stato fermato }
    StopProc, StopPos: Cardinal;
    HasStopPos: Boolean;
    Ended: Boolean;
    SReq: TScriptRequest;
    SResp: TScriptResponse;
    SServer: TScriptServer;
    SSession: TScriptSession;
    constructor Create;
    destructor Destroy; override;
    procedure Emit(const S: string);
    procedure ScriptWrite(const V: Variant);
  end;

constructor TRunContext.Create;
begin
  Buffer := TMemoryStream.Create;
  SReq := TScriptRequest.Create;
  SReq.Ctx := Self;
  SResp := TScriptResponse.Create;
  SResp.Ctx := Self;
  SServer := TScriptServer.Create;
  SServer.Ctx := Self;
  SSession := TScriptSession.Create;
  SSession.Ctx := Self;
end;

destructor TRunContext.Destroy;
begin
  Buffer.Free;
  SReq.Free;
  SResp.Free;
  SServer.Free;
  SSession.Free;
  inherited;
end;

procedure TRunContext.Emit(const S: string);
begin
  if S = '' then
    Exit;
  if (MaxOutput > 0) and (Buffer.Size + Length(S) > MaxOutput) then
  begin
    LimitHit := lhOutput;
    raise Exception.Create('output troppo grande');
  end;
  Buffer.WriteBuffer(S[1], Length(S));
end;

procedure TRunContext.ScriptWrite(const V: Variant);
begin
  Emit(VarToStr(V));
end;

function TScriptRequest.QueryString(const Name: string): string;
begin
  Result := Ctx.Request.Query.Values[Name];
end;

function TScriptRequest.Form(const Name: string): string;
begin
  Result := Ctx.Request.Form.Values[Name];
end;

function TScriptRequest.Cookies(const Name: string): string;
begin
  Result := Ctx.Request.Cookies.Values[Name];
end;

function TScriptRequest.ServerVariables(const Name: string): string;
var
  N: string;
begin
  N := UpperCase(Name);
  if N = 'REQUEST_METHOD' then
    Result := Ctx.Request.Method
  else if N = 'QUERY_STRING' then
    Result := Ctx.Request.QueryStringRaw
  else if N = 'URL' then
    Result := Ctx.Request.URL
  else if N = 'PATH_INFO' then
    Result := Ctx.Request.PathInfo
  else if N = 'REMOTE_ADDR' then
    Result := Ctx.Request.RemoteAddr
  else if Copy(N, 1, 5) = 'HTTP_' then
    Result := Ctx.Request.Header(StringReplace(Copy(N, 6, MaxInt), '_', '-', [rfReplaceAll]))
  else
    Result := '';
end;

{ Request['nome']: prima la query string, poi il form — come Request("nome") in ASP. }
procedure RequestItemR(Self: TScriptRequest; var T: string; const Name: string);
begin
  T := Self.Ctx.Request.Query.Values[Name];
  if T = '' then
    T := Self.Ctx.Request.Form.Values[Name];
end;

procedure TScriptResponse.Write(const V: Variant);
begin
  Ctx.Emit(VarToStr(V));
end;

{ Come in ASP, Redirect scarta l'output e termina la pagina. }
procedure TScriptResponse.Redirect(const URL: string);
begin
  CheckHeaderText('Response.Redirect', URL);
  Ctx.Response.StatusCode := 302;
  Ctx.Response.StatusText := 'Found';
  Ctx.Response.Headers.Values['Location'] := URL;
  Ctx.Buffer.Clear;
  Ctx.Ended := True;
  Ctx.Exec.Stop;
end;

procedure TScriptResponse.AddHeader(const Name, Value: string);
begin
  CheckToken('Response.AddHeader', Name);
  CheckHeaderText('Response.AddHeader', Value);
  Ctx.Response.Headers.Add(Name + '=' + Value);
end;

procedure TScriptResponse.Clear;
begin
  Ctx.Buffer.Clear;
end;

{ Response.End di ASP ("end" è riservata in Pascal): termina la pagina e invia ciò che è stato scritto. }
procedure TScriptResponse.Finish;
begin
  Ctx.Ended := True;
  Ctx.Exec.Stop;
end;

{ Response.Status := '404 Not Found' }
procedure ResponseStatusR(Self: TScriptResponse; var T: string);
begin
  T := Trim(IntToStr(Self.Ctx.Response.StatusCode) + ' ' + Self.Ctx.Response.StatusText);
end;

procedure ResponseStatusW(Self: TScriptResponse; const T: string);
var
  S: string;
  P, Code: Integer;
begin
  S := Trim(T);
  CheckHeaderText('Response.Status', S);
  P := Pos(' ', S);
  if P = 0 then
    P := Length(S) + 1;
  Code := StrToIntDef(Copy(S, 1, P - 1), 0);
  if (Code < 100) or (Code > 599) then
    raise Exception.Create('Response.Status: codice non valido');
  Self.Ctx.Response.StatusCode := Code;
  Self.Ctx.Response.StatusText := Trim(Copy(S, P + 1, MaxInt));
end;

procedure ResponseContentTypeR(Self: TScriptResponse; var T: string);
begin
  T := Self.Ctx.Response.ContentType;
end;

procedure ResponseContentTypeW(Self: TScriptResponse; const T: string);
begin
  CheckHeaderText('Response.ContentType', T);
  Self.Ctx.Response.ContentType := T;
end;

{ Response.Cookies['nome'] := 'valore' }
procedure ResponseCookiesW(Self: TScriptResponse; const T: string; const Name: string);
var
  I: Integer;
begin
  CheckToken('Response.Cookies', Name);
  for I := 1 to Length(T) do
    if (T[I] <= ' ') or (T[I] in ['"', ',', ';', '\', #127]) then
      raise Exception.Create('Response.Cookies: valore con caratteri non ammessi (usa Server.URLEncode)');
  I := Self.Ctx.Response.Cookies.IndexOfName(Name);
  if I >= 0 then
    Self.Ctx.Response.Cookies.Delete(I);
  Self.Ctx.Response.Cookies.Add(Name + '=' + T);
end;

function TScriptServer.HTMLEncode(const S: string): string;
begin
  Result := PspHtmlEncode(S);
end;

function TScriptServer.URLEncode(const S: string): string;
begin
  Result := PspUrlEncode(S);
end;

procedure SessionValueR(Self: TScriptSession; var T: string; const Name: string);
begin
  T := Self.Ctx.Sessions.Get(Self.Ctx.SessionId, Name);
end;

procedure SessionValueW(Self: TScriptSession; const T: string; const Name: string);
var
  Before: string;
begin
  Before := Self.Ctx.SessionId;
  Self.Ctx.Sessions.Put(Self.Ctx.SessionId, Name, T);
  if Self.Ctx.SessionId <> Before then
    Self.Ctx.Response.NewSessionId := Self.Ctx.SessionId;
end;

procedure SessionIdR(Self: TScriptSession; var T: string);
begin
  T := Self.Ctx.SessionId;
end;

procedure SessionCsrfR(Self: TScriptSession; var T: string);
var
  Before: string;
begin
  Before := Self.Ctx.SessionId;
  T := Self.Ctx.Sessions.CsrfToken(Self.Ctx.SessionId);
  if Self.Ctx.SessionId <> Before then
    Self.Ctx.Response.NewSessionId := Self.Ctx.SessionId;
end;

function TScriptSession.CheckCsrf(const Value: string): Boolean;
begin
  Result := Ctx.Sessions.CheckCsrf(Ctx.SessionId, Value);
end;

procedure TScriptSession.Regenerate;
var
  Before: string;
begin
  Before := Ctx.SessionId;
  Ctx.Sessions.Regenerate(Ctx.SessionId);
  if Ctx.SessionId <> Before then
    Ctx.Response.NewSessionId := Ctx.SessionId;
end;

procedure TScriptSession.Abandon;
begin
  Ctx.Sessions.Abandon(Ctx.SessionId);
  Ctx.SessionId := '';
  Ctx.Response.NewSessionId := '';
end;

{ ---------- registrazione: ciò che lo script può nominare ---------- }

function ScriptOnUses(Sender: TPSPascalCompiler; const Name: tbtString): Boolean;
var
  C: TPSCompileTimeClass;
begin
  Result := Name = 'SYSTEM';
  if not Result then
    Exit;
  Sender.AddDelphiFunction('procedure ' + PspWriteProc + '(const V: Variant)');

  C := Sender.AddClassN(nil, 'TPspRequest');
  C.RegisterMethod('function QueryString(const Name: string): string');
  C.RegisterMethod('function Form(const Name: string): string');
  C.RegisterMethod('function Cookies(const Name: string): string');
  C.RegisterMethod('function ServerVariables(const Name: string): string');
  C.RegisterProperty('Item', 'string string', iptR);
  C.SetDefaultPropery('Item');

  C := Sender.AddClassN(nil, 'TPspResponse');
  C.RegisterMethod('procedure Write(const V: Variant)');
  C.RegisterMethod('procedure Redirect(const URL: string)');
  C.RegisterMethod('procedure AddHeader(const Name, Value: string)');
  C.RegisterMethod('procedure Clear');
  C.RegisterMethod('procedure Finish');
  C.RegisterProperty('Status', 'string', iptRW);
  C.RegisterProperty('ContentType', 'string', iptRW);
  C.RegisterProperty('Cookies', 'string string', iptW);

  C := Sender.AddClassN(nil, 'TPspServer');
  C.RegisterMethod('function HTMLEncode(const S: string): string');
  C.RegisterMethod('function URLEncode(const S: string): string');

  C := Sender.AddClassN(nil, 'TPspSession');
  C.RegisterMethod('procedure Abandon');
  C.RegisterMethod('procedure Regenerate');
  C.RegisterMethod('function CheckCsrf(const Value: string): Boolean');
  C.RegisterProperty('Value', 'string string', iptRW);
  C.RegisterProperty('SessionID', 'string', iptR);
  C.RegisterProperty('CsrfToken', 'string', iptR);
  C.SetDefaultPropery('Value');

  Sender.AddUsedVariableN('Request', 'TPspRequest');
  Sender.AddUsedVariableN('Response', 'TPspResponse');
  Sender.AddUsedVariableN('Server', 'TPspServer');
  Sender.AddUsedVariableN('Session', 'TPspSession');
end;

function CreateImporter: TPSRuntimeClassImporter;
var
  C: TPSRuntimeClass;
begin
  Result := TPSRuntimeClassImporter.Create;
  C := Result.Add2(TScriptRequest, 'TPSPREQUEST');
  C.RegisterMethod(@TScriptRequest.QueryString, 'QUERYSTRING');
  C.RegisterMethod(@TScriptRequest.Form, 'FORM');
  C.RegisterMethod(@TScriptRequest.Cookies, 'COOKIES');
  C.RegisterMethod(@TScriptRequest.ServerVariables, 'SERVERVARIABLES');
  C.RegisterPropertyHelper(@RequestItemR, nil, 'ITEM');

  C := Result.Add2(TScriptResponse, 'TPSPRESPONSE');
  C.RegisterMethod(@TScriptResponse.Write, 'WRITE');
  C.RegisterMethod(@TScriptResponse.Redirect, 'REDIRECT');
  C.RegisterMethod(@TScriptResponse.AddHeader, 'ADDHEADER');
  C.RegisterMethod(@TScriptResponse.Clear, 'CLEAR');
  C.RegisterMethod(@TScriptResponse.Finish, 'FINISH');
  C.RegisterPropertyHelper(@ResponseStatusR, @ResponseStatusW, 'STATUS');
  C.RegisterPropertyHelper(@ResponseContentTypeR, @ResponseContentTypeW, 'CONTENTTYPE');
  C.RegisterPropertyHelper(nil, @ResponseCookiesW, 'COOKIES');

  C := Result.Add2(TScriptServer, 'TPSPSERVER');
  C.RegisterMethod(@TScriptServer.HTMLEncode, 'HTMLENCODE');
  C.RegisterMethod(@TScriptServer.URLEncode, 'URLENCODE');

  C := Result.Add2(TScriptSession, 'TPSPSESSION');
  C.RegisterMethod(@TScriptSession.Abandon, 'ABANDON');
  C.RegisterMethod(@TScriptSession.Regenerate, 'REGENERATE');
  C.RegisterMethod(@TScriptSession.CheckCsrf, 'CHECKCSRF');
  C.RegisterPropertyHelper(@SessionCsrfR, nil, 'CSRFTOKEN');
  C.RegisterPropertyHelper(@SessionValueR, @SessionValueW, 'VALUE');
  C.RegisterPropertyHelper(@SessionIdR, nil, 'SESSIONID');
end;

type
  { per leggere la posizione corrente dell'interprete }
  TPSExecAccess = class(TPSDebugExec);

{ Chiamata dall'interprete a ogni istruzione: qui si fermano gli script fuori limite.
  L'orologio si legge una volta ogni 256 istruzioni. }
procedure ScriptOnRunLine(Sender: TPSExec);
var
  Ctx: TRunContext;
begin
  Ctx := TRunContext(Sender.Id);
  if Ctx.LimitHit = lhNone then
  begin
    Inc(Ctx.Ticks);
    if (Ctx.Ticks and 255) <> 0 then
      Exit;
    if PspMemLimitExceeded then
      Ctx.LimitHit := lhMemory
    else if Ctx.HasDeadline and (GetTickCount64 > Ctx.Deadline) then
      Ctx.LimitHit := lhTime
    else
      Exit;
  end;
  if not Ctx.HasStopPos then
  begin
    Ctx.StopProc := TPSDebugExec(Sender).GetCurrentProcNo;
    Ctx.StopPos := TPSExecAccess(Sender).FCurrentPosition;
    Ctx.HasStopPos := True;
  end;
  Sender.Stop;
end;

{ ---------- cache ---------- }

type
  TFileStamp = record
    Secs, NSecs, Size: Int64;
  end;

  TFileDep = record
    Name: string;
    Stamp: TFileStamp;
  end;
  TFileDeps = array of TFileDep;

  TCompiledPage = class
    Stamp: TFileStamp;
    Bytecode, DebugData: tbtString;
    Map: TPspLineMap;
    { nomi dei file da cui provengono le righe: [0] è la pagina, gli altri i file inclusi }
    Files: TPspFileList;
    { file inclusi e loro impronta al momento della compilazione }
    Deps: TFileDeps;
  end;

  { Carica i file inclusi di una pagina, confinandoli sotto Root, e ne annota le impronte. }
  TIncludeResolver = class
    Root: string;
    Deps: TFileDeps;
    function Load(const FromFile, Spec: string; IsVirtual: Boolean; out FileName, Content: string): Boolean;
  end;

const
  MaxIncludeBytes = 1024 * 1024;

function GetStamp(const FileName: string; out Stamp: TFileStamp): Boolean;
{$ifdef unix}
var
  Info: BaseUnix.Stat;
begin
  Result := FpStat(FileName, Info) = 0;
  if Result then
  begin
    Stamp.Secs := Info.st_mtime;
    Stamp.NSecs := Info.st_mtime_nsec;
    Stamp.Size := Info.st_size;
  end;
end;
{$else}
var
  Rec: TSearchRec;
begin
  Result := FindFirst(FileName, faAnyFile, Rec) = 0;
  if Result then
  begin
    Stamp.Secs := Rec.Time;
    Stamp.NSecs := 0;
    Stamp.Size := Rec.Size;
    FindClose(Rec);
  end;
end;
{$endif}

function SameStamp(const A, B: TFileStamp): Boolean;
begin
  Result := (A.Secs = B.Secs) and (A.NSecs = B.NSecs) and (A.Size = B.Size);
end;

function ReadFileText(const FileName: string): string;
var
  F: TFileStream;
begin
  Result := '';
  F := TFileStream.Create(FileName, fmOpenRead or fmShareDenyNone);
  try
    SetLength(Result, F.Size);
    if Result <> '' then
      F.ReadBuffer(Result[1], Length(Result));
  finally
    F.Free;
  end;
end;

function TIncludeResolver.Load(const FromFile, Spec: string; IsVirtual: Boolean;
  out FileName, Content: string): Boolean;
var
  Candidate: string;
  Stamp: TFileStamp;
  N: Integer;
begin
  Result := False;
  FileName := '';
  Content := '';
  if (Root = '') or (Pos(#0, Spec) > 0) then
    Exit;
  if IsVirtual then
    Candidate := Root + '/' + Spec
  else if (Spec <> '') and (Spec[1] = '/') then
    Exit
  else
    Candidate := ExtractFilePath(FromFile) + Spec;
  { come per le richieste: conta il percorso reale, che deve restare sotto la radice }
  FileName := PspRealPath(Candidate);
  if (FileName = '') or not PspIsUnder(Root, FileName) or DirectoryExists(FileName) then
    Exit;
  if not GetStamp(FileName, Stamp) or (Stamp.Size > MaxIncludeBytes) then
    Exit;
  Content := ReadFileText(FileName);
  N := Length(Deps);
  SetLength(Deps, N + 1);
  Deps[N].Name := FileName;
  Deps[N].Stamp := Stamp;
  Result := True;
end;

{ IncludeRoot vuota: le inclusioni sono confinate alla cartella della pagina. }
procedure CompilePage(const Source, PageName, IncludeRoot: string; Page: TCompiledPage);
var
  Script: string;
  Compiler: TPSPascalCompiler;
  I, FileIdx, PageLine, PageCol: Integer;
  Msg: TPSPascalCompilerMessage;
  Resolver: TIncludeResolver;
begin
  Resolver := TIncludeResolver.Create;
  try
    Resolver.Root := IncludeRoot;
    if Resolver.Root = '' then
      Resolver.Root := ExcludeTrailingPathDelimiter(PspRealPath(ExtractFilePath(PageName)));
    PspTranslatePage(Source, PageName, @Resolver.Load, Script, Page.Map, Page.Files);
    Page.Deps := Resolver.Deps;
  finally
    Resolver.Free;
  end;
  Compiler := TPSPascalCompiler.Create;
  try
    Compiler.OnUses := @ScriptOnUses;
    if not Compiler.Compile(Script) then
    begin
      for I := 0 to Compiler.MsgCount - 1 do
      begin
        Msg := Compiler.Msg[I];
        if Msg is TPSPascalCompilerError then
        begin
          PspMapPosition(Page.Map, Msg.Row, Msg.Col, FileIdx, PageLine, PageCol);
          raise EPspError.CreatePos(pekCompile, Page.Files[FileIdx], PageLine, PageCol,
            Msg.ShortMessageToString);
        end;
      end;
      raise EPspError.CreatePos(pekCompile, PageName, 0, 0, 'compilazione fallita');
    end;
    Compiler.GetOutput(Page.Bytecode);
    Compiler.GetDebugOutput(Page.DebugData);
  finally
    Compiler.Free;
  end;
end;

{ ---------- TPspEngine ---------- }

constructor TPspEngine.Create;
begin
  FCache := TFPObjectHashTable.Create(True);
  FLock := TCriticalSection.Create;
  FCompileLock := TCriticalSection.Create;
  FSessions := TSessionStore.Create;
  FImporter := CreateImporter;
  FCacheEnabled := True;
  FTimeLimitMs := 5000;
  FMemoryLimit := 64 * 1024 * 1024;
  FMaxOutputBytes := 16 * 1024 * 1024;
  FMaxCachedPages := 1000;
  { 60 000 compilazioni concorrenti senza lock non hanno dato errori (test
    ConcurrentCompileWithoutLock, ripetuto 50 volte): il lock resta disponibile ma spento. }
  FSerializeCompile := False;
end;

destructor TPspEngine.Destroy;
begin
  FCache.Free;
  FLock.Free;
  FCompileLock.Free;
  FSessions.Free;
  FImporter.Free;
  inherited;
end;

function TPspEngine.GetSessionTimeoutSecs: Integer;
begin
  Result := TSessionStore(FSessions).TimeoutSecs;
end;

procedure TPspEngine.SetSessionTimeoutSecs(AValue: Integer);
begin
  TSessionStore(FSessions).TimeoutSecs := AValue;
end;

function TPspEngine.GetMaxSessions: Integer;
begin
  Result := TSessionStore(FSessions).MaxSessions;
end;

procedure TPspEngine.SetMaxSessions(AValue: Integer);
begin
  TSessionStore(FSessions).MaxSessions := AValue;
end;

function TPspEngine.GetMaxSessionBytes: Integer;
begin
  Result := TSessionStore(FSessions).MaxSessionBytes;
end;

procedure TPspEngine.SetMaxSessionBytes(AValue: Integer);
begin
  TSessionStore(FSessions).MaxSessionBytes := AValue;
end;

function TPspEngine.GetSessionCount: Integer;
begin
  Result := TSessionStore(FSessions).Count;
end;

function TPspEngine.GetCachedPages: Integer;
begin
  FLock.Acquire;
  try
    Result := FCache.Count;
  finally
    FLock.Release;
  end;
end;

procedure TPspEngine.ClearCache;
begin
  FLock.Acquire;
  try
    FCache.Clear;
  finally
    FLock.Release;
  end;
end;

procedure RunPage(Engine: TPspEngine; Sessions: TSessionStore; Importer: TPSRuntimeClassImporter;
  const Bytecode, DebugData: tbtString; const Map: TPspLineMap; const Files: TPspFileList;
  const PageName: string; Request: TPspRequest; Response: TPspResponse);
const
  LimitText: array[TLimitHit] of string = ('',
    'tempo di esecuzione esaurito', 'memoria esaurita', 'output troppo grande');
var
  Exec: TPSDebugExec;
  Ctx: TRunContext;
  Pos, Row, Col: Cardinal;
  Fn: tbtString;
  FileIdx, PageLine, PageCol: Integer;
  Hit: TLimitHit;
  ErrText: string;
  HasError: Boolean;
begin
  Hit := lhNone;
  HasError := False;
  ErrText := '';
  FileIdx := 0;
  PageLine := 0;
  PageCol := 0;
  Ctx := TRunContext.Create;
  Exec := TPSDebugExec.Create;
  try
    Ctx.Exec := Exec;
    Ctx.Request := Request;
    Ctx.Response := Response;
    Ctx.Sessions := Sessions;
    Ctx.MaxOutput := Engine.MaxOutputBytes;
    Ctx.SessionId := Request.Cookies.Values[PspSessionCookie];
    { un identificativo sconosciuto o scaduto non viene mai adottato }
    if not Sessions.Touch(Ctx.SessionId) then
      Ctx.SessionId := '';

    Exec.DebugEnabled := False;
    Exec.Id := Ctx;
    Exec.OnRunLine := @ScriptOnRunLine;
    Exec.RegisterDelphiMethod(Ctx, @TRunContext.ScriptWrite, UpperCase(PspWriteProc), cdRegister);
    RegisterClassLibraryRuntime(Exec, Importer);
    if not Exec.LoadData(Bytecode) then
      raise EPspError.CreatePos(pekRuntime, PageName, 0, 0,
        'bytecode non caricabile: ' + TIFErrorToString(Exec.ExceptionCode, Exec.ExceptionString));
    Exec.LoadDebugData(DebugData);
    SetVariantToClass(Exec.GetVarNo(Exec.GetVar('REQUEST')), Ctx.SReq);
    SetVariantToClass(Exec.GetVarNo(Exec.GetVar('RESPONSE')), Ctx.SResp);
    SetVariantToClass(Exec.GetVarNo(Exec.GetVar('SERVER')), Ctx.SServer);
    SetVariantToClass(Exec.GetVarNo(Exec.GetVar('SESSION')), Ctx.SSession);

    Ctx.HasDeadline := Engine.TimeLimitMs > 0;
    if Ctx.HasDeadline then
      Ctx.Deadline := GetTickCount64 + QWord(Engine.TimeLimitMs);
    if Engine.MemoryLimit > 0 then
      PspMemLimitBegin(Engine.MemoryLimit);
    try
      try
        Exec.RunScript;
      except
        { un'allocazione rifiutata fuori dal controllo dell'interprete }
        on EPspMemoryLimit do
          Ctx.LimitHit := lhMemory;
      end;
      if (Engine.MemoryLimit > 0) and PspMemLimitExceeded then
        Ctx.LimitHit := lhMemory;
    finally
      { il tetto va tolto PRIMA di costruire messaggi ed eccezioni }
      PspMemLimitEnd;
    end;

    Hit := Ctx.LimitHit;
    if Hit <> lhNone then
    begin
      Fn := '';
      { fermato fra due istruzioni, oppure dentro una chiamata che ha sollevato un'eccezione }
      if Ctx.HasStopPos and (Ctx.StopProc <> Cardinal(-1)) then
      begin
        if Exec.TranslatePositionEx(Ctx.StopProc, Ctx.StopPos, Pos, Row, Col, Fn) then
          PspMapPosition(Map, Row, Col, FileIdx, PageLine, PageCol);
      end
      else if Exec.ExceptionCode <> erNoError then
        if Exec.TranslatePositionEx(Exec.ExceptionProcNo, Exec.ExceptionPos, Pos, Row, Col, Fn) then
          PspMapPosition(Map, Row, Col, FileIdx, PageLine, PageCol);
    end;
    if (Hit = lhNone) and (Exec.ExceptionCode <> erNoError) then
    begin
      HasError := True;
      ErrText := TIFErrorToString(Exec.ExceptionCode, Exec.ExceptionString);
      Fn := '';
      if Exec.TranslatePositionEx(Exec.ExceptionProcNo, Exec.ExceptionPos, Pos, Row, Col, Fn) then
        PspMapPosition(Map, Row, Col, FileIdx, PageLine, PageCol);
    end;
    if (Hit = lhNone) and not HasError then
    begin
      SetLength(Response.Body, Ctx.Buffer.Size);
      if Ctx.Buffer.Size > 0 then
        Move(Ctx.Buffer.Memory^, Response.Body[1], Ctx.Buffer.Size);
    end;
  finally
    PspMemLimitEnd;
    Exec.Free;
    Ctx.Free;
  end;
  if Hit <> lhNone then
    raise EPspError.CreatePos(pekLimit, Files[FileIdx], PageLine, PageCol, LimitText[Hit]);
  if HasError then
    raise EPspError.CreatePos(pekRuntime, Files[FileIdx], PageLine, PageCol, ErrText);
end;

procedure TPspEngine.RenderSource(const Source, PageName: string; Request: TPspRequest;
  Response: TPspResponse);
var
  Page: TCompiledPage;
begin
  Page := TCompiledPage.Create;
  try
    if FSerializeCompile then
      FCompileLock.Acquire;
    try
      CompilePage(Source, PageName, FIncludeRoot, Page);
      InterlockedIncrement64(FCompileCount);
    finally
      if FSerializeCompile then
        FCompileLock.Release;
    end;
    RunPage(Self, TSessionStore(FSessions), TPSRuntimeClassImporter(FImporter),
      Page.Bytecode, Page.DebugData, Page.Map, Page.Files, PageName, Request, Response);
  finally
    Page.Free;
  end;
end;

function TPspEngine.RenderSource(const Source, PageName: string): string;
var
  Req: TPspRequest;
  Resp: TPspResponse;
begin
  Req := TPspRequest.Create;
  Resp := TPspResponse.Create;
  try
    RenderSource(Source, PageName, Req, Resp);
    Result := Resp.Body;
  finally
    Req.Free;
    Resp.Free;
  end;
end;

function TPspEngine.Render(const FileName: string): string;
var
  Req: TPspRequest;
  Resp: TPspResponse;
begin
  Req := TPspRequest.Create;
  Resp := TPspResponse.Create;
  try
    Render(FileName, Req, Resp);
    Result := Resp.Body;
  finally
    Req.Free;
    Resp.Free;
  end;
end;

procedure TPspEngine.Render(const FileName: string; Request: TPspRequest; Response: TPspResponse);
var
  Stamp: TFileStamp;
  Cached, Fresh: TCompiledPage;
  Bytecode, DebugData: tbtString;
  Map: TPspLineMap;
  Files: TPspFileList;
  Deps: TFileDeps;
  DepStamp: TFileStamp;
  Found: Boolean;
  I: Integer;
begin
  if not GetStamp(FileName, Stamp) then
    raise EFOpenError.CreateFmt('pagina non trovata: %s', [FileName]);

  { Le stringhe e la mappa si copiano sotto lock (sono a conteggio di riferimenti): l'esecuzione
    resta valida anche se un'altra richiesta sostituisce intanto la voce della cache. }
  Found := False;
  if FCacheEnabled then
  begin
    FLock.Acquire;
    try
      Cached := TCompiledPage(FCache.Items[FileName]);
      if (Cached <> nil) and SameStamp(Cached.Stamp, Stamp) then
      begin
        Bytecode := Cached.Bytecode;
        DebugData := Cached.DebugData;
        Map := Cached.Map;
        Files := Cached.Files;
        Deps := Cached.Deps;
        Found := True;
      end;
    finally
      FLock.Release;
    end;
    { la pagina va ricompilata anche se è cambiato (o sparito) uno dei file che include }
    if Found then
      for I := 0 to High(Deps) do
        if not (GetStamp(Deps[I].Name, DepStamp) and SameStamp(DepStamp, Deps[I].Stamp)) then
        begin
          Found := False;
          Break;
        end;
  end;

  if not Found then
  begin
    Fresh := TCompiledPage.Create;
    try
      Fresh.Stamp := Stamp;
      if FSerializeCompile then
        FCompileLock.Acquire;
      try
        CompilePage(ReadFileText(FileName), FileName, FIncludeRoot, Fresh);
        InterlockedIncrement64(FCompileCount);
      finally
        if FSerializeCompile then
          FCompileLock.Release;
      end;
      Bytecode := Fresh.Bytecode;
      DebugData := Fresh.DebugData;
      Map := Fresh.Map;
      Files := Fresh.Files;
      if FCacheEnabled then
      begin
        FLock.Acquire;
        try
          FCache.Delete(FileName);
          { tetto semplice: superato, si riparte da vuoto (ricompilare costa meno di 1 ms) }
          if (FMaxCachedPages > 0) and (FCache.Count >= FMaxCachedPages) then
            FCache.Clear;
          FCache.Add(FileName, Fresh);
          Fresh := nil;
        finally
          FLock.Release;
        end;
      end;
    finally
      Fresh.Free;
    end;
  end;

  RunPage(Self, TSessionStore(FSessions), TPSRuntimeClassImporter(FImporter),
    Bytecode, DebugData, Map, Files, FileName, Request, Response);
end;

end.
