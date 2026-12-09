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
  SysUtils, Classes, SyncObjs, Contnrs, psptranslate, pspdb, pspmail, pspbean, pspratelimit;

const
  PspSessionCookie = 'PSPSESSIONID';
  { Cookie del token dei moduli per chi non ha una sessione: vedi SessionCsrfR. }
  PspCsrfCookie = 'PSPCSRF';

type
  TPspHeaderLookup = function(const Name: string): string of object;

  { Un file caricato con un form multipart: sta in TempPath finché dura la richiesta. }
  TPspUpload = record
    FieldName, FileName, ContentType, TempPath: string;
    Size: Int64;
    { un file senza file temporaneo (vuoto, o che fcl-web ha scartato): il contenuto sta qui }
    InMemory: Boolean;
    Data: string;
  end;

  { Ciò che la pagina può leggere della richiesta. Le liste sono nome=valore. }
  TPspRequest = class
  public
    Method, URL, PathInfo, QueryStringRaw, RemoteAddr: string;
    Query, Form, Cookies, Headers: TStringList;
    HeaderLookup: TPspHeaderLookup;
    Uploads: array of TPspUpload;
    procedure AddUpload(const AFieldName, AFileName, AContentType, ATempPath: string; ASize: Int64);
    procedure AddUploadData(const AFieldName, AFileName, AContentType, AData: string);
    constructor Create;
    destructor Destroy; override;
    function Header(const Name: string): string;
  end;

  TPspResponse = class;

  { Chiamata da Response.Flush con il pezzo di pagina prodotto finora. Alla prima chiamata chi
    riceve deve mandare stato, intestazioni e cookie: da lì in poi non si possono più cambiare. }
  TPspFlushEvent = procedure(Response: TPspResponse; const Chunk: string) of object;

  { Ciò che la pagina produce. Headers e Cookies sono nome=valore. }
  TPspResponse = class
  public
    StatusCode: Integer;
    StatusText: string;
    ContentType: string;
    Headers, Cookies: TStringList;
    { Per i cookie creati con Response.SetCookie: nome=giorni,httpOnly (es. "tema=30,1").
      Giorni 0 = cookie di sessione del browser. }
    CookieOptions: TStringList;
    Body: string;
    { Impostati da Response.SendFile: al posto di Body il server manda questo file (percorso
      reale, nella cartella degli upload). SendFileInline: il browser può mostrarlo; altrimenti
      va proposto come scaricamento. ContentType è già quello giusto. }
    SendFilePath, SendFileName: string;
    SendFileInline: Boolean;
    { Se assegnato, Response.Flush manda subito ciò che la pagina ha scritto; se no non fa nulla
      e tutto parte alla fine. Flushed: almeno un pezzo è partito. }
    OnFlush: TPspFlushEvent;
    Flushed: Boolean;
    { Se non vuoto, il server deve emettere il cookie di sessione con questo valore. }
    NewSessionId: string;
    constructor Create;
    destructor Destroy; override;
  end;

  { Un indirizzo con parametri: "/prodotto/{id}" → pagina "/prodotto.psp". }
  TPspRoute = record
    Pattern, Target: string;
    Segs: array of string;
    { nil: l'indirizzo porta alla pagina Target; altrimenti a questo controller }
    Controller: TPspControllerClass;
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
    FViewRoot: string;
    FDevMode: Boolean;
    FUploadDir: string;
    FApplication: TObject;
    FDatabases: TPspDbRegistry;
    FRoutes: array of TPspRoute;
    { i primi sono quelli dei controller, registrati dal programma: global.psp non li tocca }
    FFixedRoutes: Integer;
    FMailer: TPspMailer;
    FRateLimiter: TPspRateLimiter;
    FPublicUrl: string;
    FRoutesOpen: Boolean;
    procedure SetPublicUrl(const Value: string);
    procedure AddRouteTo(const Pattern, Target: string; Controller: TPspControllerClass);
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
    { Per il motore: la pagina compilata, dalla cache se è ancora buona. }
    procedure LoadCompiled(const FileName: string; out Bytecode, DebugData: string;
      out Map: TPspLineMap; out Files: TPspFileList; const ARoot: string = '');
    { Esegue la pagina. Solleva EPspError, o EFOpenError se il file manca. }
    procedure Render(const FileName: string; Request: TPspRequest; Response: TPspResponse); overload;
    { Esegue il codice d'avvio del sito (global.psp): solo durante questa esecuzione le pagine
      possono definire indirizzi con Server.Route. Quelli definiti prima sono dimenticati. }
    procedure RenderStartup(const FileName: string);
    { Indirizzi con parametri. AddRoute solleva un'eccezione se il modello o la pagina non sono
      validi. MatchRoute: se Path corrisponde a un modello restituisce la pagina (indirizzo dalla
      radice) e mette in Params le coppie nome=valore. Il primo modello definito vince. }
    procedure AddRoute(const Pattern, Target: string);
    function MatchRoute(const Path: string; out Target: string; Params: TStrings): Boolean; overload;
    { Come sopra; se l'indirizzo è di un controller, Controller non è nil e Target è vuoto. }
    function MatchRoute(const Path: string; out Target: string; out Controller: TPspControllerClass;
      Params: TStrings): Boolean; overload;
    { Esegue un controller e poi, se ne ha scelta una, la pagina che fa da vista. }
    procedure RenderController(Controller: TPspControllerClass; Request: TPspRequest; Response: TPspResponse);
    function RouteCount: Integer;
    property RoutesOpen: Boolean read FRoutesOpen write FRoutesOpen;
    { Posta in uscita per Server.SendMail: va configurata prima di servire richieste. }
    property Mailer: TPspMailer read FMailer;
    { I contatori di Server.RateLimit: uno per tutto il server. }
    property RateLimiter: TPspRateLimiter read FRateLimiter;
    { L'indirizzo pubblico del sito (https://negozio.example), per Server.PublicUrl: '' se chi
      avvia il server non l'ha dato. Non si ricava mai dalla richiesta: Host lo scrive il cliente. }
    property PublicUrl: string read FPublicUrl write SetPublicUrl;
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
    { La cartella delle viste dei controller, fuori dalla radice: View('carrello') mostra
      ViewRoot/carrello.psp. Le inclusioni delle viste restano lì dentro, e il before.psp che
      vale per loro è quello di questa cartella. Percorso reale, senza barra finale. }
    property ViewRoot: string read FViewRoot write FViewRoot;
    { Il server è in modalità sviluppo (--dev): lo chiede un controller con DevMode. }
    property DevMode: Boolean read FDevMode write FDevMode;
    { Cartella in cui Request.SaveFile salva i file caricati. Vuota: salvare non è permesso.
      Deve stare FUORI dalla radice delle pagine: ciò che un visitatore carica non deve poter
      essere né eseguito né servito dal server. }
    property UploadDir: string read FUploadDir write FUploadDir;
    { Basi di dati che le pagine possono usare con l'oggetto DB, per nome. Si riempie all'avvio. }
    property Databases: TPspDbRegistry read FDatabases;
    { Sessioni su file, per sopravvivere al riavvio. Il salvataggio è atomico. LoadSessions
      restituisce quante ne ha caricate e solleva un'eccezione se il file è malformato. }
    procedure SaveSessions(const FileName: string);
    function LoadSessions(const FileName: string): Integer;
    { Se vero le compilazioni avvengono una alla volta. Default: falso. }
    property SerializeCompile: Boolean read FSerializeCompile write FSerializeCompile;
  end;

function PspUrlEncode(const S: string): string;
function PspUrlDecode(const S: string): string;

{ L'indirizzo del visitatore. Dietro un proxy la connessione arriva dal proxy: se ci si fida
  (--trust-proxy) vale l'ultimo indirizzo di X-Forwarded-For, quello scritto dal proxy più
  vicino; i precedenti li può aver scritti il visitatore. Senza fiducia, o senza intestazione,
  l'indirizzo della connessione. }
function PspClientAddress(const Connection, ForwardedFor: string; TrustProxy: Boolean): string;
{ L'indirizzo pubblico del sito (--public-url) in forma normale: schema http o https, nome
  dell'host in minuscolo, porta facoltativa, niente percorso né barra finale. Solleva
  un'eccezione se non è così: finisce nelle pagine e nella posta, e non deve poter contenere altro. }
function PspPublicUrl(const Value: string): string;
{ UrlSlug delle pagine, per i programmi compilati: da un nome a un pezzo di indirizzo. Può
  restituire '' (nome senza lettere né cifre latine). }
function PspUrlSlug(const S: string): string;

implementation

uses
  {$ifdef unix}BaseUnix, Unix,{$endif}
  Variants, DateUtils, hmac, uPSCompiler, uPSRuntime, uPSUtils, uPSDebugger, pspmemlimit, psppaths, psppassword, pspimage;

function PspPublicUrl(const Value: string): string;
var
  Rest, Host, Port: string;
  Position, Colon: Integer;
begin
  Result := Trim(Value);
  while (Result <> '') and (Result[Length(Result)] = '/') do
    SetLength(Result, Length(Result) - 1);
  if LowerCase(Copy(Result, 1, 8)) = 'https://' then
    Rest := Copy(Result, 9, MaxInt)
  else if LowerCase(Copy(Result, 1, 7)) = 'http://' then
    Rest := Copy(Result, 8, MaxInt)
  else
    raise Exception.Create('indirizzo pubblico: deve cominciare con http:// o https://');
  Port := '';
  Colon := Pos(':', Rest);
  if Colon > 0 then
  begin
    Host := Copy(Rest, 1, Colon - 1);
    Port := Copy(Rest, Colon + 1, MaxInt);
    if (Port = '') or (Length(Port) > 5) then
      raise Exception.Create('indirizzo pubblico: porta non valida');
    for Position := 1 to Length(Port) do
      if not (Port[Position] in ['0'..'9']) then
        raise Exception.Create('indirizzo pubblico: solo schema, host e porta (niente percorso)');
    if (StrToInt(Port) < 1) or (StrToInt(Port) > 65535) then
      raise Exception.Create('indirizzo pubblico: porta non valida');
  end
  else
    Host := Rest;
  for Position := 1 to Length(Host) do
    if not (Host[Position] in ['a'..'z', 'A'..'Z', '0'..'9', '.', '-']) then
      raise Exception.Create('indirizzo pubblico: solo schema, host e porta (niente percorso)');
  if (Host = '') or (Length(Host) > 253) or (Host[1] in ['.', '-']) or (Host[Length(Host)] in ['.', '-']) then
    raise Exception.Create('indirizzo pubblico: nome dell''host non valido');
  Result := LowerCase(Copy(Result, 1, Length(Result) - Length(Rest))) + LowerCase(Host);
  if Port <> '' then
    Result := Result + ':' + Port;
end;

function PspClientAddress(const Connection, ForwardedFor: string; TrustProxy: Boolean): string;
var
  Position: Integer;
  Last: string;
begin
  Result := Connection;
  if not TrustProxy then
    Exit;
  Position := Length(ForwardedFor);
  while (Position > 0) and (ForwardedFor[Position] <> ',') do
    Dec(Position);
  Last := Trim(Copy(ForwardedFor, Position + 1, MaxInt));
  if (Last = '') or (Length(Last) > 45) then
    Exit;
  for Position := 1 to Length(Last) do
    if not (Last[Position] in ['0'..'9', 'a'..'f', 'A'..'F', '.', ':']) then
      Exit;
  Result := Last;
end;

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

procedure TPspRequest.AddUpload(const AFieldName, AFileName, AContentType, ATempPath: string;
  ASize: Int64);
var
  N: Integer;
begin
  N := Length(Uploads);
  SetLength(Uploads, N + 1);
  Uploads[N].FieldName := AFieldName;
  Uploads[N].FileName := AFileName;
  Uploads[N].ContentType := AContentType;
  Uploads[N].TempPath := ATempPath;
  Uploads[N].Size := ASize;
  Uploads[N].InMemory := False;
  Uploads[N].Data := '';
end;

procedure TPspRequest.AddUploadData(const AFieldName, AFileName, AContentType, AData: string);
begin
  AddUpload(AFieldName, AFileName, AContentType, '', Length(AData));
  Uploads[High(Uploads)].InMemory := True;
  Uploads[High(Uploads)].Data := AData;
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
  CookieOptions := TStringList.Create;
end;

destructor TPspResponse.Destroy;
begin
  Headers.Free;
  Cookies.Free;
  CookieOptions.Free;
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

function PspUrlDecode(const S: string): string;
var
  I, V: Integer;
begin
  Result := '';
  I := 1;
  while I <= Length(S) do
  begin
    if S[I] = '+' then
      Result := Result + ' '
    else if (S[I] = '%') and (I + 2 <= Length(S)) and TryStrToInt('$' + Copy(S, I + 1, 2), V) then
    begin
      Result := Result + Chr(V);
      Inc(I, 2);
    end
    else
      Result := Result + S[I];
    Inc(I);
  end;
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
    { 0 = quella del server }
    TimeoutSecs: Integer;
    constructor Create;
    destructor Destroy; override;
  end;

  TSessionStore = class
  private
    FItems: TFPObjectHashTable;
    FLock: TCriticalSection;
    FLastPurge: TDateTime;
    FExpired: TStringList;
    FCsrfSecret: string;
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
    { Token dei moduli per chi non ha una sessione: la firma, con un segreto del server, del
      valore casuale che il visitatore porta nel cookie PSPCSRF. Non occupa memoria sul server. }
    function CookieToken(const Seed: string): string;
    function CheckCookieToken(const Seed, Value: string): Boolean;
    { Stessi dati sotto un nuovo identificativo; il vecchio smette di valere. }
    procedure Regenerate(var Id: string);
    function IsExpired(D: TObject): Boolean;
    function GetTimeoutMinutes(const Id: string): Integer;
    procedure SetTimeoutMinutes(var Id: string; Minutes: Integer);
    constructor Create;
    destructor Destroy; override;
    { Vero se l'identificativo esiste e non è scaduto; ne rinnova la scadenza. }
    function Touch(const Id: string): Boolean;
    function Get(const Id, Name: string): string;
    { Con Id vuoto crea la sessione e ne restituisce l'identificativo. }
    procedure Put(var Id: string; const Name, Value: string);
    procedure Abandon(const Id: string);
    { Scrive le sessioni non scadute in FileName: file temporaneo, fsync, rename. }
    procedure SaveTo(const FileName: string);
    { Carica le sessioni non scadute; restituisce quante. Solleva un'eccezione se il file è
      malformato, e in quel caso non carica nulla. }
    function LoadFrom(const FileName: string): Integer;
  private
    FDump: TStringList;
    procedure DumpOne(Item: TObject; const Key: string; var Continue: Boolean);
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
  { vale finché vive il processo: dopo un riavvio i moduli aperti da chi non ha una sessione
    vanno ricaricati }
  FCsrfSecret := NewSessionId + NewSessionId;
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
  if IsExpired(Item) then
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
    if IsExpired(D) then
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

function TSessionStore.IsExpired(D: TObject): Boolean;
var
  Limit: Integer;
begin
  Limit := TSessionData(D).TimeoutSecs;
  if Limit <= 0 then
    Limit := TimeoutSecs;
  Result := (Now - TSessionData(D).LastUsed) * SecsPerDay > Limit;
end;

function TSessionStore.GetTimeoutMinutes(const Id: string): Integer;
var
  D: TSessionData;
begin
  FLock.Acquire;
  try
    Result := TimeoutSecs div 60;
    if Id <> '' then
    begin
      D := TSessionData(FItems.Items[Id]);
      if (D <> nil) and (D.TimeoutSecs > 0) then
        Result := D.TimeoutSecs div 60;
    end;
  finally
    FLock.Release;
  end;
end;

procedure TSessionStore.SetTimeoutMinutes(var Id: string; Minutes: Integer);
begin
  { al più un giorno: una sessione non deve poter restare in memoria a tempo indeterminato }
  if (Minutes < 1) or (Minutes > 24 * 60) then
    raise Exception.Create('Session.Timeout: ammessi da 1 a 1440 minuti');
  FLock.Acquire;
  try
    Need(Id).TimeoutSecs := Minutes * 60;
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

{ Confronto a tempo costante: il tempo non dice quanti caratteri iniziali coincidono. }
function SameSecret(const Expected, Value: string): Boolean;
var
  I: Integer;
  Diff: Byte;
begin
  Result := False;
  if (Expected = '') or (Length(Expected) <> Length(Value)) then
    Exit;
  Diff := 0;
  for I := 1 to Length(Expected) do
    Diff := Diff or (Ord(Expected[I]) xor Ord(Value[I]));
  Result := Diff = 0;
end;

{ 32 cifre esadecimali minuscole, come le produce NewSessionId. }
function ValidSeed(const S: string): Boolean;
var
  I: Integer;
begin
  Result := Length(S) = 32;
  if Result then
    for I := 1 to 32 do
      if not (S[I] in ['0'..'9', 'a'..'f']) then
        Result := False;
end;

function TSessionStore.CookieToken(const Seed: string): string;
begin
  Result := HMACSHA1(FCsrfSecret, Seed);
end;

function TSessionStore.CheckCookieToken(const Seed, Value: string): Boolean;
begin
  Result := ValidSeed(Seed) and SameSecret(CookieToken(Seed), Value);
end;

function TSessionStore.CheckCsrf(const Id, Value: string): Boolean;
var
  D: TSessionData;
  Expected: string;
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
  Result := SameSecret(Expected, Value);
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
    Fresh.TimeoutSecs := Old.TimeoutSecs;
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

{ ---------- sessioni su file ----------

  Formato di testo, una sessione per blocco:
    PSPSESSIONS 1
    S <id> <ultimo uso, secondi Unix> <scadenza propria in secondi, 0 = del server> <csrf o -> <n>
    <nome in esadecimale> <valore in esadecimale, o ->        (n righe)
  Nomi e valori in esadecimale: nessun carattere può rompere il formato.
  I secondi sono Unix davvero (UTC), non l'ora locale: il file vale anche a cavallo del cambio
  dell'ora e lo rilegge la versione per Blaise. }

function ToHex(const S: string): string;
const
  Digits: array[0..15] of Char = '0123456789abcdef';
var
  I: Integer;
begin
  if S = '' then
    Exit('-');
  SetLength(Result, Length(S) * 2);
  for I := 1 to Length(S) do
  begin
    Result[I * 2 - 1] := Digits[Ord(S[I]) shr 4];
    Result[I * 2] := Digits[Ord(S[I]) and 15];
  end;
end;

function FromHex(const S: string): string;
var
  I, V: Integer;
begin
  if S = '-' then
    Exit('');
  if (S = '') or Odd(Length(S)) then
    raise Exception.Create('esadecimale non valido');
  SetLength(Result, Length(S) div 2);
  for I := 1 to Length(Result) do
  begin
    if not TryStrToInt('$' + Copy(S, I * 2 - 1, 2), V) then
      raise Exception.Create('esadecimale non valido');
    Result[I] := Chr(V);
  end;
end;

function IsHexId(const S: string): Boolean;
var
  I: Integer;
begin
  Result := Length(S) = 32;
  if Result then
    for I := 1 to 32 do
      if not (S[I] in ['0'..'9', 'a'..'f']) then
        Exit(False);
end;

procedure TSessionStore.DumpOne(Item: TObject; const Key: string; var Continue: Boolean);
var
  D: TSessionData;
  I: Integer;
  Csrf: string;
begin
  Continue := True;
  D := TSessionData(Item);
  if IsExpired(D) then
    Exit;
  Csrf := D.Csrf;
  if Csrf = '' then
    Csrf := '-';
  FDump.Add(Format('S %s %d %d %s %d', [Key, DateTimeToUnix(D.LastUsed, False), D.TimeoutSecs, Csrf,
    D.Values.Count]));
  for I := 0 to D.Values.Count - 1 do
    FDump.Add(ToHex(D.Values.Names[I]) + ' ' + ToHex(D.Values.ValueFromIndex[I]));
end;

procedure TSessionStore.SaveTo(const FileName: string);
var
  Text, Tmp: string;
  H: THandle;
begin
  FDump := TStringList.Create;
  try
    FDump.Add('PSPSESSIONS 1');
    FLock.Acquire;
    try
      FItems.Iterate(@DumpOne);
    finally
      FLock.Release;
    end;
    FDump.LineBreak := #10;
    Text := FDump.Text;
  finally
    FreeAndNil(FDump);
  end;
  { il file contiene identificativi di sessione: leggibile solo dal proprietario }
  Tmp := FileName + '.tmp';
  H := FileCreate(Tmp, fmOpenWrite, &600);
  if H = THandle(-1) then
    raise Exception.Create('sessioni: impossibile scrivere ' + Tmp);
  try
    if FileWrite(H, Text[1], Length(Text)) <> Length(Text) then
      raise Exception.Create('sessioni: scrittura incompleta di ' + Tmp);
    {$ifdef unix}fpfsync(H);{$endif}
  finally
    FileClose(H);
  end;
  if not RenameFile(Tmp, FileName) then
    raise Exception.Create('sessioni: impossibile rinominare ' + Tmp);
end;

function TSessionStore.LoadFrom(const FileName: string): Integer;
var
  L, Parts: TStringList;
  Loaded: TFPObjectList;
  Ids: TStringList;
  D: TSessionData;
  I, J, N, P: Integer;
  Line, Name, Value: string;
begin
  Result := 0;
  L := TStringList.Create;
  Parts := TStringList.Create;
  Loaded := TFPObjectList.Create(True);
  Ids := TStringList.Create;
  try
    L.LoadFromFile(FileName);
    if (L.Count = 0) or (L[0] <> 'PSPSESSIONS 1') then
      raise Exception.Create('sessioni: intestazione non riconosciuta in ' + FileName);
    Parts.Delimiter := ' ';
    Parts.StrictDelimiter := True;
    I := 1;
    while I < L.Count do
    begin
      Parts.DelimitedText := L[I];
      if (Parts.Count <> 6) or (Parts[0] <> 'S') or not IsHexId(Parts[1]) or
         ((Parts[4] <> '-') and not IsHexId(Parts[4])) then
        raise Exception.CreateFmt('sessioni: riga %d non valida in %s', [I + 1, FileName]);
      D := TSessionData.Create;
      Loaded.Add(D);
      Ids.Add(Parts[1]);
      D.LastUsed := UnixToDateTime(StrToInt64(Parts[2]), False);
      D.TimeoutSecs := StrToInt(Parts[3]);
      if Parts[4] <> '-' then
        D.Csrf := Parts[4];
      N := StrToInt(Parts[5]);
      if (N < 0) or (I + N > L.Count - 1) then
        raise Exception.CreateFmt('sessioni: file troncato alla riga %d in %s', [I + 1, FileName]);
      for J := 1 to N do
      begin
        Line := L[I + J];
        P := Pos(' ', Line);
        if P = 0 then
          raise Exception.CreateFmt('sessioni: riga %d non valida in %s', [I + J + 1, FileName]);
        Name := FromHex(Copy(Line, 1, P - 1));
        Value := FromHex(Copy(Line, P + 1, MaxInt));
        D.Values.Add(Name + '=' + Value);
        Inc(D.Bytes, Length(Name) + Length(Value) + 1);
      end;
      Inc(I, N + 1);
    end;
    { tutto il file è valido: ora si adottano le sessioni non scadute, entro i tetti }
    FLock.Acquire;
    try
      for I := 0 to Ids.Count - 1 do
      begin
        D := TSessionData(Loaded[I]);
        if IsExpired(D) or (FItems.Items[Ids[I]] <> nil) or
           ((MaxSessions > 0) and (FItems.Count >= MaxSessions)) or
           ((MaxSessionBytes > 0) and (D.Bytes > MaxSessionBytes)) then
          Continue;
        Loaded.OwnsObjects := False;
        Loaded[I] := nil;
        Loaded.OwnsObjects := True;
        FItems.Add(Ids[I], D);
        Inc(Result);
      end;
    finally
      FLock.Release;
    end;
  finally
    L.Free;
    Parts.Free;
    Loaded.Free;
    Ids.Free;
  end;
end;

{ ---------- Application: valori condivisi fra tutte le richieste ---------- }

type
  TApplicationStore = class
  private
    FValues: TStringList;
    FLock: TCriticalSection;      { protegge FValues }
    FUserLock: TCriticalSection;  { Application.Lock / Unlock }
    FBytes: Integer;
  public
    MaxBytes: Integer;
    constructor Create;
    destructor Destroy; override;
    function Get(const Name: string): string;
    procedure Put(const Name, Value: string);
    procedure UserLock;
    procedure UserUnlock;
  end;

constructor TApplicationStore.Create;
begin
  FValues := TStringList.Create;
  FLock := TCriticalSection.Create;
  FUserLock := TCriticalSection.Create;
  MaxBytes := 1024 * 1024;
end;

destructor TApplicationStore.Destroy;
begin
  FValues.Free;
  FLock.Free;
  FUserLock.Free;
  inherited;
end;

function TApplicationStore.Get(const Name: string): string;
begin
  FLock.Acquire;
  try
    Result := FValues.Values[Name];
  finally
    FLock.Release;
  end;
end;

procedure TApplicationStore.Put(const Name, Value: string);
var
  I, NewBytes: Integer;
begin
  if (Name = '') or (Pos('=', Name) > 0) then
    raise Exception.Create('Application: nome non valido');
  FLock.Acquire;
  try
    I := FValues.IndexOfName(Name);
    NewBytes := FBytes + Length(Name) + Length(Value) + 1;
    if I >= 0 then
      Dec(NewBytes, Length(FValues[I]));
    if (MaxBytes > 0) and (NewBytes > MaxBytes) then
      raise Exception.Create('Application: troppi dati');
    FBytes := NewBytes;
    if I >= 0 then
      FValues[I] := Name + '=' + Value
    else
      FValues.Add(Name + '=' + Value);
  finally
    FLock.Release;
  end;
end;

procedure TApplicationStore.UserLock;
begin
  FUserLock.Acquire;
end;

procedure TApplicationStore.UserUnlock;
begin
  FUserLock.Release;
end;

{ ---------- contesto di esecuzione e oggetti visti dallo script ---------- }

type
  TLimitHit = (lhNone, lhTime, lhMemory, lhOutput);

  TRunContext = class;

  TScriptObject = class
    Ctx: TRunContext;
  end;

  TScriptRequest = class(TScriptObject)
    function QueryCount(const Name: string): Integer;
    function QueryItem(const Name: string; Index: Integer): string;
    function FormCount(const Name: string): Integer;
    function FormItem(const Name: string; Index: Integer): string;
    function FileCount: Integer;
    function FileField(Index: Integer): string;
    function FileName(Index: Integer): string;
    function FileType(Index: Integer): string;
    function FileSize(Index: Integer): Integer;
    function SafeFileName(Index: Integer): string;
    function SaveFile(Index: Integer; const Name: string): Boolean;
    function FileKind(Index: Integer): string;
    function FileImageWidth(Index: Integer): Integer;
    function FileImageHeight(Index: Integer): Integer;
    function SaveImage(Index: Integer; const Name: string; MaxWidth, MaxHeight: Integer): Boolean;
    function SaveImageCropped(Index: Integer; const Name: string; MaxWidth, MaxHeight: Integer): Boolean;
    function QueryString(const Name: string): string;
    function Form(const Name: string): string;
    function Cookies(const Name: string): string;
    function ServerVariables(const Name: string): string;
  end;

  TScriptResponse = class(TScriptObject)
    procedure Write(const V: Variant);
    procedure Redirect(const URL: string);
    procedure RedirectPermanent(const URL: string);
    procedure AddHeader(const Name, Value: string);
    procedure Clear;
    procedure Finish;
    procedure Flush;
    procedure SendFile(const Name: string);
    procedure SetCookie(const Name, Value: string; Days: Integer; HttpOnly: Boolean);
  end;

  TScriptApplication = class(TScriptObject)
    procedure Lock;
    procedure Unlock;
  end;

  { DB: i metodi sono quelli di TPspDbSession, una per esecuzione di pagina }
  TScriptDB = class(TScriptObject)
    procedure Prepare(const Conn, SQL: string);
    procedure Param(const Name: string; const V: Variant);
    procedure ParamNull(const Name: string);
    function Execute: Integer;
    function EOF: Boolean;
    procedure Next;
    function Field(const Name: string): string;
    function FieldIsNull(const Name: string): Boolean;
    function FieldInt(const Name: string): Integer;
    function FieldFloat(const Name: string): Double;
    function FieldCount: Integer;
    function FieldName(Index: Integer): string;
    procedure BeginTransaction(const Conn: string);
    procedure Commit(const Conn: string);
    procedure Rollback(const Conn: string);
    function Query(const Conn, SQL: string): TPspDbStatement;
    function LastId(const Conn: string): Integer;
  end;

  TScriptServer = class(TScriptObject)
    function HTMLEncode(const S: string): string;
    function URLEncode(const S: string): string;
    function URLDecode(const S: string): string;
    function UploadExists(const Name: string): Boolean;
    function DeleteUpload(const Name: string): Boolean;
    function UploadCount: Integer;
    function UploadName(Index: Integer): string;
    function UploadKind(const Name: string): string;
    function UploadImageWidth(const Name: string): Integer;
    function UploadImageHeight(const Name: string): Integer;
    function ResizeUpload(const Source, Name: string; MaxWidth, MaxHeight: Integer): Boolean;
    function ResizeUploadCropped(const Source, Name: string; MaxWidth, MaxHeight: Integer): Boolean;
    function RateLimit(const Key: string; Max, Seconds: Integer): Boolean;
    function RateRetryAfter(const Key: string): Integer;
    procedure RateClear(const Key: string);
    procedure Route(const Pattern, Page: string);
    function SendMail(const ToAddr, Subject, Body: string): Boolean;
    function MailEnabled: Boolean;
    function PublicUrl: string;
    function RandomToken: string;
    function TokenHash(const Token: string): string;
  end;

  TScriptSession = class(TScriptObject)
    procedure Abandon;
    procedure Regenerate;
    function CheckCsrf(const Value: string): Boolean;
  end;

  { Contesto di una singola esecuzione: nulla qui è condiviso fra richieste. }
  TRunContext = class
    Engine: TPspEngine;
    { oggetti del sito di questa esecuzione, per indice nel registro (nil = non ancora creato) }
    BeanObjs: array of TObject;
    { la pagina scelta dal controller come vista }
    ViewName: string;
    { messaggi di posta mandati da questa esecuzione }
    MailsSent: Integer;
    Exec: TPSExec;
    Request: TPspRequest;
    Response: TPspResponse;
    Sessions: TSessionStore;
    App: TApplicationStore;
    UploadDir: string;
    Db: TPspDbSession;
    { quante volte questa esecuzione ha preso Application.Lock senza rilasciarlo }
    AppLocks: Integer;
    SessionId: string;
    Buffer: TMemoryStream;
    { byte già mandati con Response.Flush: contano nel tetto dell'output }
    FlushedBytes: Int64;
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
    SApp: TScriptApplication;
    SDb: TScriptDB;
    { oggetti del sito creati per questa esecuzione: liberati alla fine }
    Beans: TObjectList;
    { valore del cookie PSPCSRF usato in questa esecuzione (vuoto finché non serve) }
    CsrfSeed: string;
    { sessione dati degli oggetti del sito, distinta da quella della pagina }
    BeanDb: TPspDbSession;
    { valori «flash»: quelli arrivati dalla richiesta precedente (nil finché nessuno li chiede)
      e quelli lasciati da questa per la prossima }
    FlashIn, FlashOut: TStringList;
    { l'elenco dei file caricati, letto al primo uso }
    UploadNames: TStringList;
    Registry: TPspDbRegistry;
    constructor Create;
    destructor Destroy; override;
    procedure Emit(const S: string);
    procedure ScriptWrite(const V: Variant);
    procedure FlashLoad;
    function FlashRead(const Name: string): string;
    procedure FlashWrite(const Name, Value: string);
    { Flash e SetFlash delle pagine }
    function ScriptFlash(const Name: string): string;
    procedure ScriptSetFlash(const Name, Value: string);
  end;

const
  { il valore di sessione che porta i «flash» da una richiesta alla successiva }
  FlashKey = 'psp.flash';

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
  SApp := TScriptApplication.Create;
  SApp.Ctx := Self;
  SDb := TScriptDB.Create;
  SDb.Ctx := Self;
end;

destructor TRunContext.Destroy;
begin
  FlashIn.Free;
  FlashOut.Free;
  UploadNames.Free;
  Buffer.Free;
  SReq.Free;
  SResp.Free;
  SServer.Free;
  SSession.Free;
  SApp.Free;
  SDb.Free;
  Db.Free;
  { prima gli oggetti, che possono usare la loro sessione dati nel distruttore }
  Beans.Free;
  BeanDb.Free;
  inherited;
end;

procedure TRunContext.Emit(const S: string);
begin
  if S = '' then
    Exit;
  if (MaxOutput > 0) and (FlushedBytes + Buffer.Size + Length(S) > MaxOutput) then
  begin
    LimitHit := lhOutput;
    raise Exception.Create('output troppo grande');
  end;
  Buffer.WriteBuffer(S[1], Length(S));
end;

procedure SessionValueR(Self: TScriptSession; var T: Variant; const Name: string); forward;
procedure SessionValueW(Self: TScriptSession; const T: Variant; const Name: string); forward;

{ Prende i valori lasciati dalla richiesta precedente e li toglie dalla sessione: chi li legge
  li consuma. Senza sessione non c'è nulla da leggere (e non se ne apre una). }
procedure TRunContext.FlashLoad;
var
  V: Variant;
  S: string;
begin
  if FlashIn <> nil then
    Exit;
  FlashIn := TStringList.Create;
  FlashIn.Delimiter := #1;
  FlashIn.StrictDelimiter := True;
  S := '';
  if SessionId <> '' then
  begin
    SessionValueR(SSession, V, FlashKey);
    S := VarToStr(V);
  end;
  if S <> '' then
  begin
    FlashIn.DelimitedText := S;
    SessionValueW(SSession, '', FlashKey);
  end;
end;

function TRunContext.FlashRead(const Name: string): string;
var
  I: Integer;
begin
  FlashLoad;
  I := FlashIn.IndexOfName(Name);
  if I >= 0 then
    Result := FlashIn.ValueFromIndex[I]
  else
    Result := '';
end;

procedure TRunContext.FlashWrite(const Name, Value: string);
var
  I: Integer;
begin
  if (Name = '') or (Pos('=', Name) > 0) or (Pos(#1, Name) > 0) then
    raise Exception.Create('Flash: nome non valido');
  { prima si ritirano quelli in arrivo: scrivere non deve cancellarli né mescolarli ai nuovi }
  FlashLoad;
  if FlashOut = nil then
  begin
    FlashOut := TStringList.Create;
    FlashOut.Delimiter := #1;
    FlashOut.StrictDelimiter := True;
    FlashOut.QuoteChar := #0;
  end;
  I := FlashOut.IndexOfName(Name);
  if I >= 0 then
    FlashOut.Delete(I);
  FlashOut.Add(Name + '=' + StringReplace(StringReplace(Value, #1, ' ', [rfReplaceAll]), #0, ' ', [rfReplaceAll]));
  SessionValueW(SSession, FlashOut.DelimitedText, FlashKey);
end;

function TRunContext.ScriptFlash(const Name: string): string;
begin
  Result := FlashRead(Name);
end;

procedure TRunContext.ScriptSetFlash(const Name, Value: string);
begin
  FlashWrite(Name, Value);
end;

procedure TRunContext.ScriptWrite(const V: Variant);
begin
  Emit(VarToStr(V));
end;

{ Valori ripetuti (?c=1&c=2): quanti sono e l'i-esimo, contando da 1 come in ASP. }
function CountNamed(L: TStrings; const Name: string): Integer;
var
  I: Integer;
begin
  Result := 0;
  for I := 0 to L.Count - 1 do
    if L.Names[I] = Name then
      Inc(Result);
end;

function ItemNamed(L: TStrings; const Name: string; Index: Integer): string;
var
  I, N: Integer;
begin
  Result := '';
  N := 0;
  for I := 0 to L.Count - 1 do
    if L.Names[I] = Name then
    begin
      Inc(N);
      if N = Index then
        Exit(L.ValueFromIndex[I]);
    end;
end;

function TScriptRequest.QueryCount(const Name: string): Integer;
begin
  Result := CountNamed(Ctx.Request.Query, Name);
end;

function TScriptRequest.QueryItem(const Name: string; Index: Integer): string;
begin
  Result := ItemNamed(Ctx.Request.Query, Name, Index);
end;

function TScriptRequest.FormCount(const Name: string): Integer;
begin
  Result := CountNamed(Ctx.Request.Form, Name);
end;

function TScriptRequest.FormItem(const Name: string; Index: Integer): string;
begin
  Result := ItemNamed(Ctx.Request.Form, Name, Index);
end;

{ ---------- file caricati. Gli indici partono da 1. ---------- }

const
  MaxUploadNameLen = 100;

function UploadAt(Ctx: TRunContext; Index: Integer): TPspUpload;
begin
  if (Index < 1) or (Index > Length(Ctx.Request.Uploads)) then
    raise Exception.CreateFmt('Request: nessun file caricato con indice %d', [Index]);
  Result := Ctx.Request.Uploads[Index - 1];
end;

{ Nome con cui un file può essere salvato: lettere, cifre, punto, trattino, trattino basso; non
  comincia con un punto; non è una pagina né un file da includere. }
function ValidUploadName(const Name: string): Boolean;
var
  I: Integer;
  Ext: string;
begin
  Result := (Name <> '') and (Length(Name) <= MaxUploadNameLen) and (Name[1] <> '.');
  if not Result then
    Exit;
  for I := 1 to Length(Name) do
    if not (Name[I] in ['A'..'Z', 'a'..'z', '0'..'9', '.', '-', '_']) then
      Exit(False);
  Ext := LowerCase(ExtractFileExt(Name));
  Result := (Ext <> '.psp') and (Ext <> '.inc');
end;

function TScriptRequest.FileCount: Integer;
begin
  Result := Length(Ctx.Request.Uploads);
end;

function TScriptRequest.FileField(Index: Integer): string;
begin
  Result := UploadAt(Ctx, Index).FieldName;
end;

{ Il nome dato dal client, senza cartelle. Viene dall'utente: da codificare prima di scriverlo, e
  mai da usare così com'è come nome di file (per quello c'è SafeFileName). }
function TScriptRequest.FileName(Index: Integer): string;
var
  I: Integer;
begin
  Result := UploadAt(Ctx, Index).FileName;
  for I := Length(Result) downto 1 do
    if Result[I] in ['/', '\'] then
    begin
      Delete(Result, 1, I);
      Break;
    end;
end;

function TScriptRequest.FileType(Index: Integer): string;
begin
  Result := UploadAt(Ctx, Index).ContentType;
end;

function TScriptRequest.FileSize(Index: Integer): Integer;
var
  Size: Int64;
begin
  Size := UploadAt(Ctx, Index).Size;
  if Size > MaxInt then
    Size := MaxInt;
  Result := Size;
end;

{ Il nome del client ridotto a un nome accettato da SaveFile: i caratteri non ammessi diventano
  "_". Può risultare vuoto (e allora SaveFile lo rifiuta): la pagina deve prevederlo. }
function TScriptRequest.SafeFileName(Index: Integer): string;
var
  I: Integer;
  Ext: string;
begin
  Result := FileName(Index);
  for I := 1 to Length(Result) do
    if not (Result[I] in ['A'..'Z', 'a'..'z', '0'..'9', '.', '-', '_']) then
      Result[I] := '_';
  while (Result <> '') and (Result[1] = '.') do
    Delete(Result, 1, 1);
  if Length(Result) > MaxUploadNameLen then
  begin
    Ext := ExtractFileExt(Result);
    if Length(Ext) > 10 then
      Ext := '';
    Result := Copy(Result, 1, MaxUploadNameLen - Length(Ext)) + Ext;
  end;
  if not ValidUploadName(Result) then
    Result := '';
end;

{ Salva il file caricato nella cartella degli upload con il nome dato. Falso se un file con quel
  nome c'è già (non si sovrascrive mai). Errore se il nome non è ammesso o se il server non ha una
  cartella per gli upload. }
{ Il tipo vero del file, dai suoi primi byte: 'image/jpeg', 'image/png', 'image/gif',
  'image/webp', 'application/pdf', 'application/zip'; '' per tutto il resto. FileType invece è
  ciò che ha dichiarato il browser, cioè chi carica. }
function TScriptRequest.FileKind(Index: Integer): string;
var
  Upload: TPspUpload;
begin
  Upload := UploadAt(Ctx, Index);
  if Upload.InMemory then
    Result := PspDataKind(Upload.Data)
  else
    Result := PspFileKind(Upload.TempPath);
end;

{ Le dimensioni dell'immagine come si vede, lette dall'intestazione; 0 se non è un'immagine. }
function TScriptRequest.FileImageWidth(Index: Integer): Integer;
var
  Height: Integer;
  Upload: TPspUpload;
begin
  Upload := UploadAt(Ctx, Index);
  if Upload.InMemory then
    PspDataImageSize(Upload.Data, Result, Height)
  else
    PspImageSize(Upload.TempPath, Result, Height);
end;

function TScriptRequest.FileImageHeight(Index: Integer): Integer;
var
  Width: Integer;
  Upload: TPspUpload;
begin
  Upload := UploadAt(Ctx, Index);
  if Upload.InMemory then
    PspDataImageSize(Upload.Data, Width, Result)
  else
    PspImageSize(Upload.TempPath, Width, Result);
end;

{ Riduce l'immagine in SourcePath e la scrive nella cartella degli upload col nome Name, come JPEG
  o PNG secondo l'estensione. Falso se il nome esiste già o se l'immagine non si legge o è troppo
  grande: in quel caso non resta nessun file. Who è il nome della funzione, per gli errori. }
function WriteImage(Ctx: TRunContext; const SourcePath, Name: string; MaxWidth, MaxHeight: Integer;
  Crop: Boolean; const Who: string; FromData: Boolean = False; const SourceData: string = ''): Boolean;
{$ifdef unix}
var
  Destination, Extension, Kind: string;
  Handle: cint;
  Output: THandleStream;
  Memory: TStringStream;
begin
  if Ctx.UploadDir = '' then
    raise Exception.Create(Who + ': il server non ha una cartella per i file caricati');
  if not ValidUploadName(Name) then
    raise Exception.Create(Who + ': nome di file non ammesso');
  Extension := LowerCase(ExtractFileExt(Name));
  if (Extension = '.jpg') or (Extension = '.jpeg') then
    Kind := 'image/jpeg'
  else if Extension = '.png' then
    Kind := 'image/png'
  else
    raise Exception.Create(Who + ': il nome deve finire in .jpg o .png');
  if (MaxWidth < 1) or (MaxHeight < 1) or (MaxWidth > 10000) or (MaxHeight > 10000) then
    raise Exception.Create(Who + ': misure non valide');
  Destination := Ctx.UploadDir + '/' + Name;
  { O_EXCL: la creazione fallisce se il nome esiste, anche come collegamento simbolico }
  Handle := fpOpen(Destination, O_WRONLY or O_CREAT or O_EXCL, &640);
  if Handle < 0 then
  begin
    if fpGetErrno = ESysEEXIST then
      Exit(False);
    raise Exception.Create(Who + ': impossibile creare il file');
  end;
  Result := False;
  Output := THandleStream.Create(Handle);
  try
    try
      if FromData then
      begin
        { un file caricato che non ha un file temporaneo: si legge dalla memoria }
        Memory := TStringStream.Create(SourceData);
        try
          PspImageResizeStream(Memory, Output, Kind, MaxWidth, MaxHeight, Crop);
        finally
          Memory.Free;
        end;
      end
      else
        PspImageResize(SourcePath, Output, Kind, MaxWidth, MaxHeight, Crop);
      Result := True;
    except
      on EPspImage do
        Result := False;
    end;
  finally
    Output.Free;
    fpClose(Handle);
    if not Result then
      fpUnlink(Destination);
    FreeAndNil(Ctx.UploadNames);
  end;
end;
{$else}
begin
  raise Exception.Create(Who + ': non disponibile su questa piattaforma');
end;
{$endif}

{ Salva l'immagine caricata ridotta perché stia in MaxWidth × MaxHeight (mai ingrandita), come
  JPEG o PNG secondo l'estensione del nome. Il file viene decodificato e riscritto: ciò che non
  è davvero un'immagine non si salva, e i metadati non passano. Falso se il nome esiste già o se
  l'immagine non si legge o è troppo grande. Si può chiamare più volte sullo stesso file, per
  le diverse misure. SaveImageCropped dà proprio quella proporzione, tagliando al centro. }
function TScriptRequest.SaveImage(Index: Integer; const Name: string; MaxWidth, MaxHeight: Integer): Boolean;
var
  Upload: TPspUpload;
begin
  Upload := UploadAt(Ctx, Index);
  Result := WriteImage(Ctx, Upload.TempPath, Name, MaxWidth, MaxHeight, False, 'Request.SaveImage',
    Upload.InMemory, Upload.Data);
end;

function TScriptRequest.SaveImageCropped(Index: Integer; const Name: string; MaxWidth, MaxHeight: Integer): Boolean;
var
  Upload: TPspUpload;
begin
  Upload := UploadAt(Ctx, Index);
  Result := WriteImage(Ctx, Upload.TempPath, Name, MaxWidth, MaxHeight, True, 'Request.SaveImageCropped',
    Upload.InMemory, Upload.Data);
end;

function TScriptRequest.SaveFile(Index: Integer; const Name: string): Boolean;
{$ifdef unix}
var
  U: TPspUpload;
  Dest: string;
  Src, Dst: cint;
  Buf: array[0..65535] of Byte;
  N: TSsize;
  Ok: Boolean;
begin
  U := UploadAt(Ctx, Index);
  if Ctx.UploadDir = '' then
    raise Exception.Create('Request.SaveFile: il server non ha una cartella per i file caricati');
  if not ValidUploadName(Name) then
    raise Exception.Create('Request.SaveFile: nome di file non ammesso');
  Dest := Ctx.UploadDir + '/' + Name;
  if U.InMemory then
  begin
    { un file senza file temporaneo (vuoto, per esempio): il contenuto è in memoria }
    Dst := fpOpen(Dest, O_WRONLY or O_CREAT or O_EXCL, &640);
    if Dst < 0 then
    begin
      if fpGetErrno = ESysEEXIST then
        Exit(False);
      raise Exception.Create('Request.SaveFile: impossibile creare il file');
    end;
    Ok := (U.Data = '') or (fpWrite(Dst, U.Data[1], Length(U.Data)) = Length(U.Data));
    fpClose(Dst);
    if not Ok then
    begin
      fpUnlink(Dest);
      raise Exception.Create('Request.SaveFile: scrittura non riuscita');
    end;
    Exit(True);
  end;
  Src := fpOpen(U.TempPath, O_RDONLY);
  if Src < 0 then
    raise Exception.Create('Request.SaveFile: file caricato non più disponibile');
  try
    { O_EXCL: la creazione fallisce se il nome esiste, anche come collegamento simbolico }
    Dst := fpOpen(Dest, O_WRONLY or O_CREAT or O_EXCL, &640);
    if Dst < 0 then
    begin
      if fpGetErrno = ESysEEXIST then
        Exit(False);
      raise Exception.Create('Request.SaveFile: impossibile creare il file');
    end;
    Ok := False;
    try
      repeat
        N := fpRead(Src, Buf, SizeOf(Buf));
        if (N > 0) and (fpWrite(Dst, Buf, N) <> N) then
          N := -1;
      until N <= 0;
      Ok := N = 0;
    finally
      fpClose(Dst);
      if not Ok then
        fpUnlink(Dest);
    end;
    if not Ok then
      raise Exception.Create('Request.SaveFile: scrittura non riuscita');
    Result := True;
  finally
    fpClose(Src);
  end;
end;
{$else}
begin
  raise Exception.Create('Request.SaveFile: non disponibile su questa piattaforma');
end;
{$endif}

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
{ Dopo Response.Flush stato, intestazioni e cookie sono già dal browser. }
procedure HeadersOpen(Ctx: TRunContext; const What: string);
begin
  if Ctx.Response.Flushed then
    raise Exception.Create(What + ': non più possibile dopo Response.Flush (le intestazioni sono già partite)');
end;

{ Una sessione nuova ha bisogno di un cookie: dopo Response.Flush non si può più mandare. }
procedure SessionOpen(Ctx: TRunContext);
begin
  if Ctx.Response.Flushed and (Ctx.SessionId = '') then
    raise Exception.Create('Session: la sessione va aperta prima di Response.Flush');
end;

{ Manda subito al browser ciò che la pagina ha scritto finora. }
procedure TScriptResponse.Flush;
var
  Chunk: string;
begin
  if not Assigned(Ctx.Response.OnFlush) then
    Exit;
  SetLength(Chunk, Ctx.Buffer.Size);
  if Ctx.Buffer.Size > 0 then
    Move(Ctx.Buffer.Memory^, Chunk[1], Ctx.Buffer.Size);
  Inc(Ctx.FlushedBytes, Ctx.Buffer.Size);
  Ctx.Buffer.Clear;
  Ctx.Response.Flushed := True;
  Ctx.Response.OnFlush(Ctx.Response, Chunk);
end;

procedure TScriptResponse.Redirect(const URL: string);
begin
  HeadersOpen(Ctx, 'Response.Redirect');
  CheckHeaderText('Response.Redirect', URL);
  Ctx.Response.StatusCode := 302;
  Ctx.Response.StatusText := 'Found';
  Ctx.Response.Headers.Values['Location'] := URL;
  Ctx.Buffer.Clear;
  Ctx.Ended := True;
  Ctx.Exec.Stop;
end;

{ Come Redirect, ma dice a browser e motori di ricerca che l'indirizzo è cambiato per sempre
  (301): serve quando una pagina ha un indirizzo nuovo e il vecchio deve cedergli il posto. }
procedure TScriptResponse.RedirectPermanent(const URL: string);
begin
  HeadersOpen(Ctx, 'Response.RedirectPermanent');
  CheckHeaderText('Response.RedirectPermanent', URL);
  Ctx.Response.StatusCode := 301;
  Ctx.Response.StatusText := 'Moved Permanently';
  Ctx.Response.Headers.Values['Location'] := URL;
  Ctx.Buffer.Clear;
  Ctx.Ended := True;
  Ctx.Exec.Stop;
end;

procedure TScriptResponse.AddHeader(const Name, Value: string);
begin
  HeadersOpen(Ctx, 'Response.AddHeader');
  CheckToken('Response.AddHeader', Name);
  CheckHeaderText('Response.AddHeader', Value);
  Ctx.Response.Headers.Add(Name + '=' + Value);
end;

procedure TScriptResponse.Clear;
begin
  HeadersOpen(Ctx, 'Response.Clear');
  Ctx.Buffer.Clear;
end;

{ Response.End di ASP ("end" è riservata in Pascal): termina la pagina e invia ciò che è stato scritto. }
procedure TScriptResponse.Finish;
begin
  Ctx.Ended := True;
  Ctx.Exec.Stop;
end;

{ ---------- rimandare al browser un file caricato ---------- }

{ Percorso del file nella cartella degli upload, o '' se non c'è. Solo file veri: un
  collegamento simbolico non viene seguito. }
function UploadPath(Ctx: TRunContext; const Name: string): string;
{$ifdef unix}
var
  Info: BaseUnix.Stat;
{$endif}
begin
  Result := '';
  if (Ctx.UploadDir = '') or not ValidUploadName(Name) then
    Exit;
  {$ifdef unix}
  if (fpLStat(Ctx.UploadDir + '/' + Name, Info) = 0) and fpS_ISREG(Info.st_mode) then
    Result := Ctx.UploadDir + '/' + Name;
  {$endif}
end;

{ Tipi che il browser può mostrare senza rischi anche se il contenuto viene da uno sconosciuto.
  Niente HTML, SVG o script: caricati da un visitatore e mostrati dal sito sarebbero codice
  eseguito con i diritti del sito. Tutto il resto viene proposto come scaricamento. }
function InlineMime(const Ext: string): string;
const
  Types: array[0..10, 0..1] of string = (
    ('.png', 'image/png'), ('.jpg', 'image/jpeg'), ('.jpeg', 'image/jpeg'), ('.gif', 'image/gif'),
    ('.webp', 'image/webp'), ('.avif', 'image/avif'), ('.pdf', 'application/pdf'),
    ('.txt', 'text/plain; charset=utf-8'), ('.mp4', 'video/mp4'), ('.webm', 'video/webm'),
    ('.mp3', 'audio/mpeg'));
var
  I: Integer;
begin
  for I := 0 to High(Types) do
    if Types[I, 0] = Ext then
      Exit(Types[I, 1]);
  Result := '';
end;

{ Manda al browser un file della cartella degli upload e termina la pagina. È la pagina a
  decidere chi può averlo: prima di chiamarla si controlla la sessione. }
procedure TScriptResponse.SendFile(const Name: string);
var
  Path, Mime: string;
begin
  HeadersOpen(Ctx, 'Response.SendFile');
  if Ctx.UploadDir = '' then
    raise Exception.Create('Response.SendFile: il server non ha una cartella per i file caricati');
  if not ValidUploadName(Name) then
    raise Exception.Create('Response.SendFile: nome di file non ammesso');
  Path := UploadPath(Ctx, Name);
  if Path = '' then
    raise Exception.Create('Response.SendFile: file inesistente');
  Mime := InlineMime(LowerCase(ExtractFileExt(Name)));
  Ctx.Response.SendFileInline := Mime <> '';
  if Mime = '' then
    Mime := 'application/octet-stream';
  Ctx.Response.ContentType := Mime;
  Ctx.Response.SendFilePath := Path;
  Ctx.Response.SendFileName := Name;
  Ctx.Buffer.Clear;
  Ctx.Ended := True;
  Ctx.Exec.Stop;
end;

{ Server.Route('/prodotto/{id}', '/prodotto.psp'): solo nel codice d'avvio, così l'elenco degli
  indirizzi non cambia mentre il server risponde. }
procedure TScriptServer.Route(const Pattern, Page: string);
begin
  if (Ctx.Engine = nil) or not Ctx.Engine.RoutesOpen then
    raise Exception.Create('Server.Route: gli indirizzi si definiscono solo in ' + PspGlobalPage);
  Ctx.Engine.AddRoute(Pattern, Page);
end;

{ Server.SendMail: un messaggio di solo testo a un destinatario. Gli usi sbagliati sono errori
  della pagina; una consegna non riuscita (relay fermo) restituisce falso, e la pagina decide. }
function TScriptServer.SendMail(const ToAddr, Subject, Body: string): Boolean;
const
  MaxPerPage = 5;
var
  I: Integer;
  Err: string;
begin
  if (Ctx.Engine = nil) or not Ctx.Engine.Mailer.Configured then
    raise Exception.Create('Server.SendMail: posta non configurata (opzioni --mail e --mail-from del server)');
  if not PspIsEmail(ToAddr) then
    raise Exception.Create('Server.SendMail: indirizzo del destinatario non valido');
  if (Subject = '') or (Length(Subject) > PspMailMaxSubject) then
    raise Exception.CreateFmt('Server.SendMail: oggetto vuoto o più lungo di %d byte', [PspMailMaxSubject]);
  for I := 1 to Length(Subject) do
    if Subject[I] < ' ' then
      raise Exception.Create('Server.SendMail: l''oggetto non può contenere a capo o caratteri di controllo');
  if Length(Body) > PspMailMaxBody then
    raise Exception.CreateFmt('Server.SendMail: testo oltre %d KB', [PspMailMaxBody div 1024]);
  { una pagina non è un programma per spedire posta in massa }
  if Ctx.MailsSent >= MaxPerPage then
    raise Exception.CreateFmt('Server.SendMail: al più %d messaggi per pagina', [MaxPerPage]);
  Inc(Ctx.MailsSent);
  Result := Ctx.Engine.Mailer.Send(ToAddr, Subject, Body, Err);
  if not Result then
    WriteLn(StdErr, Err);
end;

{ Vero se chi ha avviato il server ha configurato la posta: una pagina può così fare a meno
  della conferma via email dove la posta non c'è (in sviluppo). }
{ Server.RandomToken: un segreto casuale di 64 cifre esadecimali, per un collegamento che vale
  una volta. Server.TokenHash: l'impronta con cui conservarlo nella base al posto del token. }
function TScriptServer.RandomToken: string;
begin
  Result := PspRandomToken;
end;

function TScriptServer.TokenHash(const Token: string): string;
begin
  Result := PspTokenHash(Token);
end;

procedure TPspEngine.SetPublicUrl(const Value: string);
begin
  if Trim(Value) = '' then
    FPublicUrl := ''
  else
    FPublicUrl := PspPublicUrl(Value);
end;

{ Server.PublicUrl: l'indirizzo pubblico del sito, senza barra finale, o '' se chi ha avviato
  il server non l'ha dato (--public-url). Serve per i collegamenti assoluti: posta, sitemap. }
function TScriptServer.PublicUrl: string;
begin
  if Ctx.Engine = nil then
    Result := ''
  else
    Result := Ctx.Engine.PublicUrl;
end;

function TScriptServer.MailEnabled: Boolean;
begin
  Result := (Ctx.Engine <> nil) and Ctx.Engine.Mailer.Configured;
end;

function TScriptServer.UploadExists(const Name: string): Boolean;
begin
  Result := UploadPath(Ctx, Name) <> '';
end;

{ Server.DeleteUpload: toglie un file dalla cartella degli upload. Falso se non c'era. Come per
  SendFile, è la pagina a decidere chi può farlo. }
{ Il percorso di un file già nella cartella degli upload, per le funzioni che lo leggono; '' se
  non c'è. Who è il nome della funzione, per gli errori. }
function ExistingUpload(Ctx: TRunContext; const Name, Who: string): string;
begin
  if Ctx.UploadDir = '' then
    raise Exception.Create(Who + ': il server non ha una cartella per i file caricati');
  if not ValidUploadName(Name) then
    raise Exception.Create(Who + ': nome di file non ammesso');
  Result := UploadPath(Ctx, Name);
end;

{ Tipo (dai primi byte) e misure di un file già salvato: come Request.FileKind e
  Request.FileImageWidth per uno appena caricato. '' e 0 se il file non c'è. }
function TScriptServer.UploadKind(const Name: string): string;
var
  Path: string;
begin
  Path := ExistingUpload(Ctx, Name, 'Server.UploadKind');
  if Path = '' then
    Result := ''
  else
    Result := PspFileKind(Path);
end;

function TScriptServer.UploadImageWidth(const Name: string): Integer;
var
  Path: string;
  Height: Integer;
begin
  Result := 0;
  Path := ExistingUpload(Ctx, Name, 'Server.UploadImageWidth');
  if Path <> '' then
    PspImageSize(Path, Result, Height);
end;

function TScriptServer.UploadImageHeight(const Name: string): Integer;
var
  Path: string;
  Width: Integer;
begin
  Result := 0;
  Path := ExistingUpload(Ctx, Name, 'Server.UploadImageHeight');
  if Path <> '' then
    PspImageSize(Path, Width, Result);
end;

{ Come Request.SaveImage, ma partendo da un file già salvato (Source): serve a rifare le misure
  di una foto dal suo originale. Falso se Source non c'è, se Name esiste già o se l'immagine non
  si legge. }
function TScriptServer.ResizeUpload(const Source, Name: string; MaxWidth, MaxHeight: Integer): Boolean;
var
  Path: string;
begin
  Path := ExistingUpload(Ctx, Source, 'Server.ResizeUpload');
  Result := (Path <> '') and WriteImage(Ctx, Path, Name, MaxWidth, MaxHeight, False, 'Server.ResizeUpload');
end;

function TScriptServer.ResizeUploadCropped(const Source, Name: string; MaxWidth, MaxHeight: Integer): Boolean;
var
  Path: string;
begin
  Path := ExistingUpload(Ctx, Source, 'Server.ResizeUploadCropped');
  Result := (Path <> '') and WriteImage(Ctx, Path, Name, MaxWidth, MaxHeight, True, 'Server.ResizeUploadCropped');
end;

function TScriptServer.DeleteUpload(const Name: string): Boolean;
var
  Path: string;
begin
  if Ctx.UploadDir = '' then
    raise Exception.Create('Server.DeleteUpload: il server non ha una cartella per i file caricati');
  if not ValidUploadName(Name) then
    raise Exception.Create('Server.DeleteUpload: nome di file non ammesso');
  Path := UploadPath(Ctx, Name);
  Result := (Path <> '') and DeleteFile(Path);
  FreeAndNil(Ctx.UploadNames);
end;

{ L'ordine dell'elenco: byte per byte (maiuscole prima delle minuscole). TStringList.Sort userebbe
  l'ordinamento della lingua del sistema, e lo stesso sito darebbe elenchi diversi su due macchine. }
function CompareUploadNames(List: TStringList; First, Second: Integer): Integer;
begin
  Result := CompareStr(List[First], List[Second]);
end;

{ L'elenco dei file caricati, in ordine di nome, letto una volta per pagina (al più MaxListed:
  una cartella enorme non deve fermare la pagina). }
procedure NeedUploadNames(Ctx: TRunContext);
const
  MaxListed = 10000;
var
  Found: TSearchRec;
begin
  if Ctx.UploadNames <> nil then
    Exit;
  Ctx.UploadNames := TStringList.Create;
  if Ctx.UploadDir = '' then
    Exit;
  if FindFirst(Ctx.UploadDir + '/*', faAnyFile and not faDirectory, Found) = 0 then
  begin
    repeat
      if ValidUploadName(Found.Name) and (UploadPath(Ctx, Found.Name) <> '') then
        Ctx.UploadNames.Add(Found.Name);
    until (FindNext(Found) <> 0) or (Ctx.UploadNames.Count >= MaxListed);
    FindClose(Found);
  end;
  Ctx.UploadNames.CustomSort(@CompareUploadNames);
end;

function TScriptServer.UploadCount: Integer;
begin
  NeedUploadNames(Ctx);
  Result := Ctx.UploadNames.Count;
end;

{ Da 1, come i file della richiesta. }
function TScriptServer.UploadName(Index: Integer): string;
begin
  NeedUploadNames(Ctx);
  if (Index < 1) or (Index > Ctx.UploadNames.Count) then
    raise Exception.CreateFmt('Server.UploadName: nessun file con indice %d', [Index]);
  Result := Ctx.UploadNames[Index - 1];
end;

{ Server.RateLimit('accesso:' + indirizzo, 5, 300): conta un tentativo e dice se è ancora entro
  «5 ogni 300 secondi». Il conto è del server, non della sessione: cambiare cookie non lo azzera. }
function TScriptServer.RateLimit(const Key: string; Max, Seconds: Integer): Boolean;
begin
  if Ctx.Engine = nil then
    Exit(True);
  Result := Ctx.Engine.RateLimiter.Hit(Key, Max, Seconds);
end;

function TScriptServer.RateRetryAfter(const Key: string): Integer;
begin
  if Ctx.Engine = nil then
    Exit(0);
  Result := Ctx.Engine.RateLimiter.RetryAfter(Key);
end;

procedure TScriptServer.RateClear(const Key: string);
begin
  if Ctx.Engine <> nil then
    Ctx.Engine.RateLimiter.Clear(Key);
end;

procedure CheckCookieValue(const Value: string);
var
  I: Integer;
begin
  for I := 1 to Length(Value) do
    if (Value[I] <= ' ') or (Value[I] in ['"', ',', ';', '\', #127]) then
      raise Exception.Create('cookie: valore con caratteri non ammessi (usa Server.URLEncode)');
end;

{ Cookie con durata in giorni (0 = finché il browser resta aperto) e HttpOnly. }
procedure TScriptResponse.SetCookie(const Name, Value: string; Days: Integer; HttpOnly: Boolean);
var
  I: Integer;
begin
  HeadersOpen(Ctx, 'Response.SetCookie');
  CheckToken('Response.SetCookie', Name);
  CheckCookieValue(Value);
  if (Days < 0) or (Days > 3650) then
    raise Exception.Create('Response.SetCookie: giorni fra 0 e 3650');
  I := Ctx.Response.Cookies.IndexOfName(Name);
  if I >= 0 then
    Ctx.Response.Cookies.Delete(I);
  Ctx.Response.Cookies.Add(Name + '=' + Value);
  I := Ctx.Response.CookieOptions.IndexOfName(Name);
  if I >= 0 then
    Ctx.Response.CookieOptions.Delete(I);
  Ctx.Response.CookieOptions.Add(Name + '=' + IntToStr(Days) + ',' + IntToStr(Ord(HttpOnly)));
end;

{ Response.Expires := minuti; zero o meno: la pagina non va tenuta in cache. }
procedure ResponseExpiresW(Self: TScriptResponse; const T: Integer);
begin
  HeadersOpen(Self.Ctx, 'Response.Expires');
  if T <= 0 then
    Self.Ctx.Response.Headers.Values['Cache-Control'] := 'no-store'
  else
    Self.Ctx.Response.Headers.Values['Cache-Control'] := 'max-age=' + IntToStr(Int64(T) * 60);
end;

procedure TScriptDB.Prepare(const Conn, SQL: string);
begin
  Ctx.Db.Prepare(Conn, SQL);
end;

procedure TScriptDB.Param(const Name: string; const V: Variant);
begin
  Ctx.Db.Param(Name, V);
end;

procedure TScriptDB.ParamNull(const Name: string);
begin
  Ctx.Db.ParamNull(Name);
end;

function TScriptDB.Execute: Integer;
begin
  Result := Ctx.Db.Execute;
end;

function TScriptDB.EOF: Boolean;
begin
  Result := Ctx.Db.EOF;
end;

procedure TScriptDB.Next;
begin
  Ctx.Db.Next;
end;

function TScriptDB.Field(const Name: string): string;
begin
  Result := Ctx.Db.Field(Name);
end;

function TScriptDB.FieldIsNull(const Name: string): Boolean;
begin
  Result := Ctx.Db.FieldIsNull(Name);
end;

function TScriptDB.FieldInt(const Name: string): Integer;
begin
  Result := Ctx.Db.FieldInt(Name);
end;

function TScriptDB.FieldFloat(const Name: string): Double;
begin
  Result := Ctx.Db.FieldFloat(Name);
end;

function TScriptDB.FieldCount: Integer;
begin
  Result := Ctx.Db.FieldCount;
end;

function TScriptDB.FieldName(Index: Integer): string;
begin
  Result := Ctx.Db.FieldName(Index);
end;

procedure TScriptDB.BeginTransaction(const Conn: string);
begin
  Ctx.Db.BeginTransaction(Conn);
end;

procedure TScriptDB.Commit(const Conn: string);
begin
  Ctx.Db.Commit(Conn);
end;

procedure TScriptDB.Rollback(const Conn: string);
begin
  Ctx.Db.Rollback(Conn);
end;

{ Un'istruzione in più, indipendente da quella di DB.Prepare: resta della sessione dati della
  pagina, che la libera alla fine. }
function TScriptDB.Query(const Conn, SQL: string): TPspDbStatement;
begin
  Result := Ctx.Db.Query(Conn, SQL);
end;

function TScriptDB.LastId(const Conn: string): Integer;
begin
  Result := Ctx.Db.LastId(Conn);
end;

procedure TScriptApplication.Lock;
begin
  Ctx.App.UserLock;
  Inc(Ctx.AppLocks);
end;

procedure TScriptApplication.Unlock;
begin
  if Ctx.AppLocks > 0 then
  begin
    Dec(Ctx.AppLocks);
    Ctx.App.UserUnlock;
  end;
end;

{ ---------- valori tipizzati di Session e Application ----------

  I depositi tengono stringhe. Un intero, un reale o un booleano è salvato con un prefisso
  (#1 e una lettera) e torna alla pagina con il suo tipo; una stringa è salvata così com'è, a
  meno che cominci per #1. Un valore mai scritto torna come stringa vuota. }

var
  StoreFormat: TFormatSettings;

function EncodeStored(const V: Variant): string;
var
  S: string;
begin
  case VarType(V) and varTypeMask of
    varBoolean:
      Result := #1'b' + IntToStr(Ord(Boolean(V)));
    varSmallint, varInteger, varShortInt, varByte, varWord, varLongWord, varInt64, varQWord:
      Result := #1'i' + IntToStr(Int64(V));
    varSingle, varDouble, varCurrency, varDate:
      Result := #1'f' + FloatToStrF(Double(V), ffGeneral, 17, 0, StoreFormat);
  else
    begin
      S := VarToStr(V);
      if (S <> '') and (S[1] = #1) then
        Result := #1's' + S
      else
        Result := S;
    end;
  end;
end;

function DecodeStored(const S: string): Variant;
var
  I: Int64;
  Body: string;
begin
  if (Length(S) < 2) or (S[1] <> #1) then
    Exit(S);
  Body := Copy(S, 3, MaxInt);
  case S[2] of
    'b': Result := Body = '1';
    'i':
      begin
        I := StrToInt64Def(Body, 0);
        if (I >= Low(Integer)) and (I <= High(Integer)) then
          Result := Integer(I)
        else
          Result := I;
      end;
    'f': Result := StrToFloatDef(Body, 0, StoreFormat);
    's': Result := Body;
  else
    Result := S;
  end;
end;

procedure ApplicationValueR(Self: TScriptApplication; var T: Variant; const Name: string);
begin
  T := DecodeStored(Self.Ctx.App.Get(Name));
end;

procedure ApplicationValueW(Self: TScriptApplication; const T: Variant; const Name: string);
begin
  Self.Ctx.App.Put(Name, EncodeStored(T));
end;

procedure SessionTimeoutR(Self: TScriptSession; var T: Integer);
begin
  T := Self.Ctx.Sessions.GetTimeoutMinutes(Self.Ctx.SessionId);
end;

procedure SessionTimeoutW(Self: TScriptSession; const T: Integer);
var
  Before: string;
begin
  SessionOpen(Self.Ctx);
  Before := Self.Ctx.SessionId;
  Self.Ctx.Sessions.SetTimeoutMinutes(Self.Ctx.SessionId, T);
  if Self.Ctx.SessionId <> Before then
    Self.Ctx.Response.NewSessionId := Self.Ctx.SessionId;
end;

{ ---------- funzioni di utilità: date, numeri, UTF-8. I reali sono Double, mai Extended. ---------- }

function ScriptNow: Double;
begin
  Result := Now;
end;

function ScriptDate: Double;
begin
  Result := Date;
end;

function ScriptFormatDateTime(const Fmt: string; D: Double): string;
begin
  Result := FormatDateTime(Fmt, D);
end;

function ScriptFormatFloat(const Fmt: string; X: Double): string;
begin
  Result := FormatFloat(Fmt, X);
end;

{ Vero se il formato chiede una data intera: anno («y»), giorno («d») e mese («m» non preceduta
  da un'ora: lì sono i minuti), fuori dalle virgolette. Le stesse regole con cui ScanDateTime
  legge il formato. Un formato parziale («yyyy-mm», «mm-yy») non è una data intera. }
function FormatAsksDate(const Fmt: string): Boolean;
var
  Position: Integer;
  Code, LastToken, Quote: Char;
  HasYear, HasMonth, HasDay: Boolean;
begin
  Result := False;
  HasYear := False;
  HasMonth := False;
  HasDay := False;
  LastToken := ' ';
  Quote := #0;
  for Position := 1 to Length(Fmt) do
  begin
    Code := UpCase(Fmt[Position]);
    if Quote <> #0 then
    begin
      if Code = Quote then
        Quote := #0;
      Continue;
    end;
    if Code in ['''', '"'] then
    begin
      Quote := Code;
      Continue;
    end;
    { un codice ripetuto («mm») è un codice solo }
    if (Position > 1) and (Code = UpCase(Fmt[Position - 1])) then
      Continue;
    if Code = 'Y' then
      HasYear := True
    else if Code = 'D' then
      HasDay := True
    else if (Code = 'M') and (LastToken <> 'H') then
      HasMonth := True;
    if HasYear and HasMonth and HasDay then
      Exit(True);
    { «:» non cambia l'ultimo codice visto: «hh:mm» sono ore e minuti }
    if Code <> ':' then
      LastToken := Code;
  end;
end;

{ ScanDateTime di Free Pascal, con un difetto in meno: se anno, mese o giorno valgono zero non
  dà errore e restituisce la sola ora, cioè il 30 dicembre 1899, così «2026-00-10» passava per
  una data. Qui, quando il formato chiede anno, mese e giorno, è un errore. (Quel giorno,
  scritto per intero, resta leggibile.) Un formato parziale («yyyy-mm») resta com'era: il testo
  deve corrispondere, la data non si conta. }
function ScriptParseDateTime(const Fmt, S: string): Double;
begin
  Result := ScanDateTime(Fmt, S);
  if (Trunc(Result) = 0) and FormatAsksDate(Fmt) and (Pos('1899', S) = 0) then
    raise Exception.Create('ParseDateTime: anno, mese o giorno a zero: ' + S);
end;

function ScriptUtf8Length(const S: string): Integer;
var
  I: Integer;
begin
  Result := 0;
  for I := 1 to Length(S) do
    if (Ord(S[I]) and $C0) <> $80 then
      Inc(Result);
end;

{ ---------- funzioni aggiunte dopo il primo sito vero (examples/emporio) ---------- }

{ 32 cifre esadecimali dal generatore del sistema: per codici che non si devono indovinare. }
function ScriptRandomToken: string;
begin
  Result := NewSessionId;
end;

{ Un intero fra 0 e Max - 1, tutti con la stessa probabilità. }
function ScriptRandomNumber(Max: Integer): Integer;
var
  F: TFileStream;
  V, Limit: Cardinal;
begin
  if Max < 1 then
    raise Exception.Create('RandomNumber: il massimo dev''essere almeno 1');
  { si scartano i valori dell'ultima fetta incompleta, che renderebbero più probabili i primi }
  Limit := (High(Cardinal) div Cardinal(Max)) * Cardinal(Max);
  F := TFileStream.Create('/dev/urandom', fmOpenRead or fmShareDenyNone);
  try
    repeat
      F.ReadBuffer(V, SizeOf(V));
    until V < Limit;
  finally
    F.Free;
  end;
  Result := V mod Cardinal(Max);
end;

{ FormatNumber(1234.5, 2, ',', '.') = '1.234,50'. I separatori li sceglie la pagina: il server
  non ha una lingua. }
function ScriptFormatNumber(X: Double; Decimals: Integer; const DecSep, ThouSep: string): string;
var
  F: TFormatSettings;
  S, IntPart, Frac: string;
  P, I: Integer;
  Neg: Boolean;
begin
  if (Decimals < 0) or (Decimals > 10) then
    raise Exception.Create('FormatNumber: decimali fra 0 e 10');
  if (Length(DecSep) > 4) or (Length(ThouSep) > 4) then
    raise Exception.Create('FormatNumber: separatore troppo lungo');
  F := DefaultFormatSettings;
  F.DecimalSeparator := '.';
  S := FloatToStrF(X, ffFixed, 18, Decimals, F);
  Neg := (S <> '') and (S[1] = '-');
  if Neg then
    Delete(S, 1, 1);
  P := Pos('.', S);
  if P > 0 then
  begin
    IntPart := Copy(S, 1, P - 1);
    Frac := Copy(S, P + 1, Length(S));
  end
  else
  begin
    IntPart := S;
    Frac := '';
  end;
  if ThouSep <> '' then
  begin
    I := Length(IntPart) - 3;
    while I > 0 do
    begin
      Insert(ThouSep, IntPart, I + 1);
      Dec(I, 3);
    end;
  end;
  Result := IntPart;
  if Frac <> '' then
    Result := Result + DecSep + Frac;
  { "-0,00" non si scrive }
  if Neg and (Pos('1', S) + Pos('2', S) + Pos('3', S) + Pos('4', S) + Pos('5', S) + Pos('6', S) +
    Pos('7', S) + Pos('8', S) + Pos('9', S) > 0) then
    Result := '-' + Result;
end;

{ Da un nome a un pezzo di indirizzo: UrlSlug('Lampada da tavolo in ottone') =
  'lampada-da-tavolo-in-ottone'. Minuscole, lettere accentate ridotte alla lettera base, tutto il
  resto diventa un trattino (mai due di fila, mai in testa o in coda), al più 80 caratteri. Può
  restituire '' (testo senza lettere né cifre latine): chi chiama deve prevederlo. }
function ScriptUrlSlug(const S: string): string;
const
  { U+00C0..U+00FF: la lettera base di ogni carattere ('' = si salta, es. × e ÷) }
  Latin1: array[$C0..$FF] of string = (
    'a', 'a', 'a', 'a', 'a', 'a', 'ae', 'c', 'e', 'e', 'e', 'e', 'i', 'i', 'i', 'i',
    'd', 'n', 'o', 'o', 'o', 'o', 'o', '', 'o', 'u', 'u', 'u', 'u', 'y', 'th', 'ss',
    'a', 'a', 'a', 'a', 'a', 'a', 'ae', 'c', 'e', 'e', 'e', 'e', 'i', 'i', 'i', 'i',
    'd', 'n', 'o', 'o', 'o', 'o', 'o', '', 'o', 'u', 'u', 'u', 'u', 'y', 'th', 'y');
  { U+0100..U+017F (Latin Extended-A): una lettera per carattere }
  LatinA = 'aaaaaaccccccccddddeeeeeeeeeegggggggghhhhiiiiiiiiiiiijjkkklllllll' +
    'lllnnnnnnnnnoooooooorrrrrrssssssssttttttuuuuuuuuuuuuwwyyyzzzzzzs';
var
  I, Code: Integer;
  Piece: string;
  Dash: Boolean;
begin
  Result := '';
  Dash := False;
  I := 1;
  while (I <= Length(S)) and (Length(Result) < 80) do
  begin
    Piece := '';
    case S[I] of
      'a'..'z', '0'..'9': Piece := S[I];
      'A'..'Z': Piece := Chr(Ord(S[I]) + 32);
      #$C3..#$C5:
        if (I < Length(S)) and ((Ord(S[I + 1]) and $C0) = $80) then
        begin
          Code := ((Ord(S[I]) and $1F) shl 6) or (Ord(S[I + 1]) and $3F);
          if (Code >= $C0) and (Code <= $FF) then
            Piece := Latin1[Code]
          else if (Code >= $100) and (Code - $100 < Length(LatinA)) then
            Piece := LatinA[Code - $100 + 1];
          Inc(I);
        end;
    end;
    if Piece <> '' then
    begin
      if Dash and (Result <> '') then
        Result := Result + '-';
      Dash := False;
      Result := Result + Piece;
    end
    else
      Dash := True;
    Inc(I);
  end;
  if Length(Result) > 80 then
    SetLength(Result, 80);
  while (Result <> '') and (Result[Length(Result)] = '-') do
    SetLength(Result, Length(Result) - 1);
end;

function PspUrlSlug(const S: string): string;
begin
  Result := ScriptUrlSlug(S);
end;

{ Un importo tenuto in centesimi: FormatMoney(123450, ',', '.') = '1.234,50'. Solo aritmetica
  intera: nelle pagine "/" fra due interi è una divisione intera, e Cents / 100 perderebbe i
  centesimi. }
function ScriptFormatMoney(Cents: Integer; const DecSep, ThouSep: string): string;
var
  V: Int64;
  IntPart, Frac: string;
  I: Integer;
begin
  if (Length(DecSep) > 4) or (Length(ThouSep) > 4) then
    raise Exception.Create('FormatMoney: separatore troppo lungo');
  V := Abs(Int64(Cents));
  IntPart := IntToStr(V div 100);
  Frac := IntToStr(V mod 100);
  if Length(Frac) < 2 then
    Frac := '0' + Frac;
  if ThouSep <> '' then
  begin
    I := Length(IntPart) - 3;
    while I > 0 do
    begin
      Insert(ThouSep, IntPart, I + 1);
      Dec(I, 3);
    end;
  end;
  Result := IntPart + DecSep + Frac;
  if Cents < 0 then
    Result := '-' + Result;
end;

{ Vero se S non è vuota ed è fatta solo di caratteri presenti in Allowed (confronto per byte:
  per lettere accentate non serve). }
function ScriptOnlyChars(const S, Allowed: string): Boolean;
var
  I: Integer;
begin
  Result := S <> '';
  for I := 1 to Length(S) do
    if Pos(S[I], Allowed) = 0 then
      Exit(False);
end;

function ScriptIsDigits(const S: string): Boolean;
begin
  Result := ScriptOnlyChars(S, '0123456789');
end;

{ Forma di un indirizzo email (pspmail): non dice se la casella esiste. }
function ScriptIsEmail(const S: string): Boolean;
begin
  Result := PspIsEmail(S);
end;

{ Vero se S è una data scritta nel formato Fmt (quello di ParseDateTime). }
function ScriptIsDate(const Fmt, S: string): Boolean;
begin
  Result := False;
  if (S = '') or (Length(S) > 40) then
    Exit;
  try
    ScriptParseDateTime(Fmt, S);
    Result := True;
  except
  end;
end;

{ Copy contando i caratteri (code point) e non i byte. Index parte da 1. }
function ScriptUtf8Copy(const S: string; Index, Count: Integer): string;
var
  I, N, StartByte: Integer;
begin
  Result := '';
  if (Index < 1) or (Count < 1) then
    Exit;
  N := 0;
  StartByte := 0;
  for I := 1 to Length(S) do
    if (Ord(S[I]) and $C0) <> $80 then
    begin
      Inc(N);
      if N = Index then
        StartByte := I;
      if N = Index + Count then
        Exit(Copy(S, StartByte, I - StartByte));
    end;
  if StartByte > 0 then
    Result := Copy(S, StartByte, MaxInt);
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
  HeadersOpen(Self.Ctx, 'Response.Status');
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
  HeadersOpen(Self.Ctx, 'Response.ContentType');
  CheckHeaderText('Response.ContentType', T);
  Self.Ctx.Response.ContentType := T;
end;

{ Response.Cookies['nome'] := 'valore' }
procedure ResponseCookiesW(Self: TScriptResponse; const T: string; const Name: string);
var
  I: Integer;
begin
  HeadersOpen(Self.Ctx, 'Response.Cookies');
  CheckToken('Response.Cookies', Name);
  CheckCookieValue(T);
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

function TScriptServer.URLDecode(const S: string): string;
begin
  Result := PspUrlDecode(S);
end;

procedure SessionValueR(Self: TScriptSession; var T: Variant; const Name: string);
begin
  T := DecodeStored(Self.Ctx.Sessions.Get(Self.Ctx.SessionId, Name));
end;

procedure SessionValueW(Self: TScriptSession; const T: Variant; const Name: string);
var
  Before: string;
begin
  SessionOpen(Self.Ctx);
  Before := Self.Ctx.SessionId;
  Self.Ctx.Sessions.Put(Self.Ctx.SessionId, Name, EncodeStored(T));
  if Self.Ctx.SessionId <> Before then
    Self.Ctx.Response.NewSessionId := Self.Ctx.SessionId;
end;

procedure SessionIdR(Self: TScriptSession; var T: string);
begin
  T := Self.Ctx.SessionId;
end;

{ Session.CsrfToken. Chi ha una sessione riceve il token della sessione. Chi non ce l'ha non ne
  apre una per questo: una pagina pubblica con un modulo, visitata da chiunque (anche dai motori
  di ricerca), esaurirebbe il tetto delle sessioni (misurato su examples/emporio: 10 000 visite e
  i visitatori nuovi ricevono un errore). Riceve invece la firma di un valore casuale tenuto nel
  cookie PSPCSRF: un altro sito non può né leggere il cookie né calcolare la firma. }
procedure SessionCsrfR(Self: TScriptSession; var T: string);
var
  Before, Seed: string;
  Ctx: TRunContext;
begin
  Ctx := Self.Ctx;
  if Ctx.SessionId = '' then
  begin
    if Ctx.CsrfSeed = '' then
    begin
      Seed := Ctx.Request.Cookies.Values[PspCsrfCookie];
      if not ValidSeed(Seed) then
      begin
        HeadersOpen(Ctx, 'Session.CsrfToken');
        Seed := NewSessionId;
        Ctx.Response.Cookies.Add(PspCsrfCookie + '=' + Seed);
        { "giorni,httpOnly": dura quanto il browser, invisibile a JavaScript }
        Ctx.Response.CookieOptions.Add(PspCsrfCookie + '=0,1');
      end;
      Ctx.CsrfSeed := Seed;
    end;
    T := Ctx.Sessions.CookieToken(Ctx.CsrfSeed);
    Exit;
  end;
  SessionOpen(Self.Ctx);
  Before := Self.Ctx.SessionId;
  T := Self.Ctx.Sessions.CsrfToken(Self.Ctx.SessionId);
  if Self.Ctx.SessionId <> Before then
    Self.Ctx.Response.NewSessionId := Self.Ctx.SessionId;
end;

{ Vale il token della sessione, e vale quello legato al cookie: un modulo può essere stato
  mostrato prima che la sessione nascesse e inviato dopo. }
function TScriptSession.CheckCsrf(const Value: string): Boolean;
var
  Seed: string;
begin
  Result := Ctx.Sessions.CheckCsrf(Ctx.SessionId, Value);
  if Result or (Value = '') then
    Exit;
  Seed := Ctx.CsrfSeed;
  if Seed = '' then
    Seed := Ctx.Request.Cookies.Values[PspCsrfCookie];
  Result := Ctx.Sessions.CheckCookieToken(Seed, Value);
end;

procedure TScriptSession.Regenerate;
var
  Before: string;
begin
  HeadersOpen(Ctx, 'Session.Regenerate');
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
  Sender.AddDelphiFunction('function Now: Double');
  Sender.AddDelphiFunction('function Date: Double');
  Sender.AddDelphiFunction('function FormatDateTime(const Fmt: string; D: Double): string');
  Sender.AddDelphiFunction('function FormatFloat(const Fmt: string; X: Double): string');
  Sender.AddDelphiFunction('function ParseDateTime(const Fmt, S: string): Double');
  Sender.AddDelphiFunction('function Utf8Length(const S: string): Integer');
  Sender.AddDelphiFunction('function Utf8Copy(const S: string; Index, Count: Integer): string');
  Sender.AddDelphiFunction('function RandomToken: string');
  Sender.AddDelphiFunction('function PasswordHash(const Password: string): string');
  Sender.AddDelphiFunction('function PasswordCheck(const Password, Stored: string): Boolean');
  Sender.AddDelphiFunction('function Flash(const Name: string): string');
  Sender.AddDelphiFunction('procedure SetFlash(const Name, Value: string)');
  Sender.AddDelphiFunction('function RandomNumber(Max: Integer): Integer');
  Sender.AddDelphiFunction('function FormatNumber(X: Double; Decimals: Integer; const DecSep, ThouSep: string): string');
  Sender.AddDelphiFunction('function FormatMoney(Cents: Integer; const DecSep, ThouSep: string): string');
  Sender.AddDelphiFunction('function UrlSlug(const S: string): string');
  Sender.AddDelphiFunction('function OnlyChars(const S, Allowed: string): Boolean');
  Sender.AddDelphiFunction('function IsDigits(const S: string): Boolean');
  Sender.AddDelphiFunction('function IsEmail(const S: string): Boolean');
  Sender.AddDelphiFunction('function IsDate(const Fmt, S: string): Boolean');

  C := Sender.AddClassN(nil, 'TPspRequest');
  C.RegisterMethod('function QueryString(const Name: string): string');
  C.RegisterMethod('function Form(const Name: string): string');
  C.RegisterMethod('function Cookies(const Name: string): string');
  C.RegisterMethod('function ServerVariables(const Name: string): string');
  C.RegisterMethod('function QueryCount(const Name: string): Integer');
  C.RegisterMethod('function QueryItem(const Name: string; Index: Integer): string');
  C.RegisterMethod('function FormCount(const Name: string): Integer');
  C.RegisterMethod('function FormItem(const Name: string; Index: Integer): string');
  C.RegisterMethod('function FileCount: Integer');
  C.RegisterMethod('function FileField(Index: Integer): string');
  C.RegisterMethod('function FileName(Index: Integer): string');
  C.RegisterMethod('function FileType(Index: Integer): string');
  C.RegisterMethod('function FileSize(Index: Integer): Integer');
  C.RegisterMethod('function SafeFileName(Index: Integer): string');
  C.RegisterMethod('function SaveFile(Index: Integer; const Name: string): Boolean');
  C.RegisterMethod('function FileKind(Index: Integer): string');
  C.RegisterMethod('function FileImageWidth(Index: Integer): Integer');
  C.RegisterMethod('function FileImageHeight(Index: Integer): Integer');
  C.RegisterMethod('function SaveImage(Index: Integer; const Name: string; MaxWidth, MaxHeight: Integer): Boolean');
  C.RegisterMethod('function SaveImageCropped(Index: Integer; const Name: string; MaxWidth, MaxHeight: Integer): Boolean');
  C.RegisterProperty('Item', 'string string', iptR);
  C.SetDefaultPropery('Item');

  C := Sender.AddClassN(nil, 'TPspResponse');
  C.RegisterMethod('procedure Write(const V: Variant)');
  C.RegisterMethod('procedure Redirect(const URL: string)');
  C.RegisterMethod('procedure RedirectPermanent(const URL: string)');
  C.RegisterMethod('procedure AddHeader(const Name, Value: string)');
  C.RegisterMethod('procedure Clear');
  C.RegisterMethod('procedure Finish');
  C.RegisterProperty('Status', 'string', iptRW);
  C.RegisterProperty('ContentType', 'string', iptRW);
  C.RegisterProperty('Cookies', 'string string', iptW);
  C.RegisterMethod('procedure SetCookie(const Name, Value: string; Days: Integer; HttpOnly: Boolean)');
  C.RegisterMethod('procedure SendFile(const Name: string)');
  C.RegisterMethod('procedure Flush');
  C.RegisterProperty('Expires', 'Integer', iptW);

  C := Sender.AddClassN(nil, 'TPspServer');
  C.RegisterMethod('function HTMLEncode(const S: string): string');
  C.RegisterMethod('function URLEncode(const S: string): string');
  C.RegisterMethod('function URLDecode(const S: string): string');
  C.RegisterMethod('function UploadExists(const Name: string): Boolean');
  C.RegisterMethod('function DeleteUpload(const Name: string): Boolean');
  C.RegisterMethod('function UploadCount: Integer');
  C.RegisterMethod('function UploadName(Index: Integer): string');
  C.RegisterMethod('function UploadKind(const Name: string): string');
  C.RegisterMethod('function UploadImageWidth(const Name: string): Integer');
  C.RegisterMethod('function UploadImageHeight(const Name: string): Integer');
  C.RegisterMethod('function ResizeUpload(const Source, Name: string; MaxWidth, MaxHeight: Integer): Boolean');
  C.RegisterMethod('function ResizeUploadCropped(const Source, Name: string; MaxWidth, MaxHeight: Integer): Boolean');
  C.RegisterMethod('function RateLimit(const Key: string; Max, Seconds: Integer): Boolean');
  C.RegisterMethod('function RateRetryAfter(const Key: string): Integer');
  C.RegisterMethod('procedure RateClear(const Key: string)');
  C.RegisterMethod('procedure Route(const Pattern, Page: string)');
  C.RegisterMethod('function SendMail(const ToAddr, Subject, Body: string): Boolean');
  C.RegisterMethod('function MailEnabled: Boolean');
  C.RegisterMethod('function PublicUrl: string');
  C.RegisterMethod('function RandomToken: string');
  C.RegisterMethod('function TokenHash(const Token: string): string');

  C := Sender.AddClassN(nil, 'TPspSession');
  C.RegisterMethod('procedure Abandon');
  C.RegisterMethod('procedure Regenerate');
  C.RegisterMethod('function CheckCsrf(const Value: string): Boolean');
  C.RegisterProperty('Value', 'Variant string', iptRW);
  C.RegisterProperty('SessionID', 'string', iptR);
  C.RegisterProperty('CsrfToken', 'string', iptR);
  C.RegisterProperty('Timeout', 'Integer', iptRW);
  C.SetDefaultPropery('Value');

  C := Sender.AddClassN(nil, 'TPspApplication');
  C.RegisterMethod('procedure Lock');
  C.RegisterMethod('procedure Unlock');
  { "Contents" come in ASP: Application.Contents('n') là, Application['n'] qui. }
  C.RegisterProperty('Contents', 'Variant string', iptRW);
  C.SetDefaultPropery('Contents');

  Sender.AddUsedVariableN('Request', 'TPspRequest');
  Sender.AddUsedVariableN('Response', 'TPspResponse');
  Sender.AddUsedVariableN('Server', 'TPspServer');
  Sender.AddUsedVariableN('Session', 'TPspSession');
  Sender.AddUsedVariableN('Application', 'TPspApplication');

  { le istruzioni aperte con DB.Query: stessi metodi di DB, senza Prepare }
  C := Sender.AddClassN(nil, 'TPspQuery');
  C.RegisterMethod('procedure Param(const Name: string; const V: Variant)');
  C.RegisterMethod('procedure ParamNull(const Name: string)');
  C.RegisterMethod('function Execute: Integer');
  C.RegisterMethod('function EOF: Boolean');
  C.RegisterMethod('procedure Next');
  C.RegisterMethod('function Field(const Name: string): string');
  C.RegisterMethod('function FieldIsNull(const Name: string): Boolean');
  C.RegisterMethod('function FieldInt(const Name: string): Integer');
  C.RegisterMethod('function FieldFloat(const Name: string): Double');
  C.RegisterMethod('function FieldCount: Integer');
  C.RegisterMethod('function FieldName(Index: Integer): string');
  C.RegisterMethod('procedure Close');

  C := Sender.AddClassN(nil, 'TPspDB');
  C.RegisterMethod('function Query(const Conn, SQL: string): TPspQuery');
  C.RegisterMethod('function LastId(const Conn: string): Integer');
  C.RegisterMethod('procedure Prepare(const Conn, SQL: string)');
  C.RegisterMethod('procedure Param(const Name: string; const V: Variant)');
  C.RegisterMethod('procedure ParamNull(const Name: string)');
  C.RegisterMethod('function Execute: Integer');
  C.RegisterMethod('function EOF: Boolean');
  C.RegisterMethod('procedure Next');
  C.RegisterMethod('function Field(const Name: string): string');
  C.RegisterMethod('function FieldIsNull(const Name: string): Boolean');
  C.RegisterMethod('function FieldInt(const Name: string): Integer');
  C.RegisterMethod('function FieldFloat(const Name: string): Double');
  C.RegisterMethod('function FieldCount: Integer');
  C.RegisterMethod('function FieldName(Index: Integer): string');
  C.RegisterMethod('procedure BeginTransaction(const Conn: string)');
  C.RegisterMethod('procedure Commit(const Conn: string)');
  C.RegisterMethod('procedure Rollback(const Conn: string)');
  Sender.AddUsedVariableN('DB', 'TPspDB');
  { gli oggetti del sito (pspbean): dichiarati dalle loro informazioni di tipo }
  PspBeans.Declare(Sender);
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
  C.RegisterMethod(@TScriptRequest.QueryCount, 'QUERYCOUNT');
  C.RegisterMethod(@TScriptRequest.QueryItem, 'QUERYITEM');
  C.RegisterMethod(@TScriptRequest.FormCount, 'FORMCOUNT');
  C.RegisterMethod(@TScriptRequest.FormItem, 'FORMITEM');
  C.RegisterMethod(@TScriptRequest.FileCount, 'FILECOUNT');
  C.RegisterMethod(@TScriptRequest.FileField, 'FILEFIELD');
  C.RegisterMethod(@TScriptRequest.FileName, 'FILENAME');
  C.RegisterMethod(@TScriptRequest.FileType, 'FILETYPE');
  C.RegisterMethod(@TScriptRequest.FileSize, 'FILESIZE');
  C.RegisterMethod(@TScriptRequest.SafeFileName, 'SAFEFILENAME');
  C.RegisterMethod(@TScriptRequest.SaveFile, 'SAVEFILE');
  C.RegisterMethod(@TScriptRequest.FileKind, 'FILEKIND');
  C.RegisterMethod(@TScriptRequest.FileImageWidth, 'FILEIMAGEWIDTH');
  C.RegisterMethod(@TScriptRequest.FileImageHeight, 'FILEIMAGEHEIGHT');
  C.RegisterMethod(@TScriptRequest.SaveImage, 'SAVEIMAGE');
  C.RegisterMethod(@TScriptRequest.SaveImageCropped, 'SAVEIMAGECROPPED');
  C.RegisterPropertyHelper(@RequestItemR, nil, 'ITEM');

  C := Result.Add2(TScriptResponse, 'TPSPRESPONSE');
  C.RegisterMethod(@TScriptResponse.Write, 'WRITE');
  C.RegisterMethod(@TScriptResponse.Redirect, 'REDIRECT');
  C.RegisterMethod(@TScriptResponse.RedirectPermanent, 'REDIRECTPERMANENT');
  C.RegisterMethod(@TScriptResponse.AddHeader, 'ADDHEADER');
  C.RegisterMethod(@TScriptResponse.Clear, 'CLEAR');
  C.RegisterMethod(@TScriptResponse.Finish, 'FINISH');
  C.RegisterPropertyHelper(@ResponseStatusR, @ResponseStatusW, 'STATUS');
  C.RegisterPropertyHelper(@ResponseContentTypeR, @ResponseContentTypeW, 'CONTENTTYPE');
  C.RegisterPropertyHelper(nil, @ResponseCookiesW, 'COOKIES');
  C.RegisterMethod(@TScriptResponse.SetCookie, 'SETCOOKIE');
  C.RegisterMethod(@TScriptResponse.SendFile, 'SENDFILE');
  C.RegisterMethod(@TScriptResponse.Flush, 'FLUSH');
  C.RegisterPropertyHelper(nil, @ResponseExpiresW, 'EXPIRES');

  C := Result.Add2(TScriptServer, 'TPSPSERVER');
  C.RegisterMethod(@TScriptServer.HTMLEncode, 'HTMLENCODE');
  C.RegisterMethod(@TScriptServer.URLEncode, 'URLENCODE');
  C.RegisterMethod(@TScriptServer.URLDecode, 'URLDECODE');
  C.RegisterMethod(@TScriptServer.UploadExists, 'UPLOADEXISTS');
  C.RegisterMethod(@TScriptServer.DeleteUpload, 'DELETEUPLOAD');
  C.RegisterMethod(@TScriptServer.UploadCount, 'UPLOADCOUNT');
  C.RegisterMethod(@TScriptServer.UploadName, 'UPLOADNAME');
  C.RegisterMethod(@TScriptServer.UploadKind, 'UPLOADKIND');
  C.RegisterMethod(@TScriptServer.UploadImageWidth, 'UPLOADIMAGEWIDTH');
  C.RegisterMethod(@TScriptServer.UploadImageHeight, 'UPLOADIMAGEHEIGHT');
  C.RegisterMethod(@TScriptServer.ResizeUpload, 'RESIZEUPLOAD');
  C.RegisterMethod(@TScriptServer.ResizeUploadCropped, 'RESIZEUPLOADCROPPED');
  C.RegisterMethod(@TScriptServer.RateLimit, 'RATELIMIT');
  C.RegisterMethod(@TScriptServer.RateRetryAfter, 'RATERETRYAFTER');
  C.RegisterMethod(@TScriptServer.RateClear, 'RATECLEAR');
  C.RegisterMethod(@TScriptServer.Route, 'ROUTE');
  C.RegisterMethod(@TScriptServer.SendMail, 'SENDMAIL');
  C.RegisterMethod(@TScriptServer.MailEnabled, 'MAILENABLED');
  C.RegisterMethod(@TScriptServer.PublicUrl, 'PUBLICURL');
  C.RegisterMethod(@TScriptServer.RandomToken, 'RANDOMTOKEN');
  C.RegisterMethod(@TScriptServer.TokenHash, 'TOKENHASH');

  C := Result.Add2(TScriptSession, 'TPSPSESSION');
  C.RegisterMethod(@TScriptSession.Abandon, 'ABANDON');
  C.RegisterMethod(@TScriptSession.Regenerate, 'REGENERATE');
  C.RegisterMethod(@TScriptSession.CheckCsrf, 'CHECKCSRF');
  C.RegisterPropertyHelper(@SessionCsrfR, nil, 'CSRFTOKEN');
  C.RegisterPropertyHelper(@SessionTimeoutR, @SessionTimeoutW, 'TIMEOUT');
  C.RegisterPropertyHelper(@SessionValueR, @SessionValueW, 'VALUE');
  C.RegisterPropertyHelper(@SessionIdR, nil, 'SESSIONID');

  C := Result.Add2(TScriptApplication, 'TPSPAPPLICATION');
  C.RegisterMethod(@TScriptApplication.Lock, 'LOCK');
  C.RegisterMethod(@TScriptApplication.Unlock, 'UNLOCK');
  C.RegisterPropertyHelper(@ApplicationValueR, @ApplicationValueW, 'CONTENTS');

  C := Result.Add2(TScriptDB, 'TPSPDB');
  C.RegisterMethod(@TScriptDB.Prepare, 'PREPARE');
  C.RegisterMethod(@TScriptDB.Param, 'PARAM');
  C.RegisterMethod(@TScriptDB.ParamNull, 'PARAMNULL');
  C.RegisterMethod(@TScriptDB.Execute, 'EXECUTE');
  C.RegisterMethod(@TScriptDB.EOF, 'EOF');
  C.RegisterMethod(@TScriptDB.Next, 'NEXT');
  C.RegisterMethod(@TScriptDB.Field, 'FIELD');
  C.RegisterMethod(@TScriptDB.FieldIsNull, 'FIELDISNULL');
  C.RegisterMethod(@TScriptDB.FieldInt, 'FIELDINT');
  C.RegisterMethod(@TScriptDB.FieldFloat, 'FIELDFLOAT');
  C.RegisterMethod(@TScriptDB.FieldCount, 'FIELDCOUNT');
  C.RegisterMethod(@TScriptDB.FieldName, 'FIELDNAME');
  C.RegisterMethod(@TScriptDB.BeginTransaction, 'BEGINTRANSACTION');
  C.RegisterMethod(@TScriptDB.Commit, 'COMMIT');
  C.RegisterMethod(@TScriptDB.Rollback, 'ROLLBACK');
  C.RegisterMethod(@TScriptDB.Query, 'QUERY');
  C.RegisterMethod(@TScriptDB.LastId, 'LASTID');

  C := Result.Add2(TPspDbStatement, 'TPSPQUERY');
  C.RegisterMethod(@TPspDbStatement.Param, 'PARAM');
  C.RegisterMethod(@TPspDbStatement.ParamNull, 'PARAMNULL');
  C.RegisterMethod(@TPspDbStatement.Execute, 'EXECUTE');
  C.RegisterMethod(@TPspDbStatement.EOF, 'EOF');
  C.RegisterMethod(@TPspDbStatement.Next, 'NEXT');
  C.RegisterMethod(@TPspDbStatement.Field, 'FIELD');
  C.RegisterMethod(@TPspDbStatement.FieldIsNull, 'FIELDISNULL');
  C.RegisterMethod(@TPspDbStatement.FieldInt, 'FIELDINT');
  C.RegisterMethod(@TPspDbStatement.FieldFloat, 'FIELDFLOAT');
  C.RegisterMethod(@TPspDbStatement.FieldCount, 'FIELDCOUNT');
  C.RegisterMethod(@TPspDbStatement.FieldName, 'FIELDNAME');
  C.RegisterMethod(@TPspDbStatement.Close, 'CLOSE');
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
    { compilata con before.psp in testa }
    Prelude: Boolean;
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
procedure CompilePage(const Source, PageName, IncludeRoot: string; Page: TCompiledPage;
  const Prelude: string = '');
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
    PspTranslatePage(Source, PageName, Prelude, @Resolver.Load, Script, Page.Map, Page.Files);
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
var
  I: Integer;
begin
  FCache := TFPObjectHashTable.Create(True);
  FLock := TCriticalSection.Create;
  FCompileLock := TCriticalSection.Create;
  FSessions := TSessionStore.Create;
  FApplication := TApplicationStore.Create;
  FDatabases := TPspDbRegistry.Create;
  FMailer := TPspMailer.Create;
  FRateLimiter := TPspRateLimiter.Create;
  FImporter := CreateImporter;
  PspBeans.Import(TPSRuntimeClassImporter(FImporter));
  for I := 0 to PspBeans.ControllerCount - 1 do
    AddRouteTo(PspBeans.ControllerPattern(I), '', PspBeans.ControllerClass(I));
  FFixedRoutes := Length(FRoutes);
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
  FApplication.Free;
  FDatabases.Free;
  FMailer.Free;
  FRateLimiter.Free;
  FImporter.Free;
  inherited;
end;

{ ---------- indirizzi con parametri ---------- }

const
  PspMaxRoutes = 200;

function RouteName(const Seg: string): string;
begin
  Result := Copy(Seg, 2, Length(Seg) - 2);
end;

function IsRouteParam(const Seg: string): Boolean;
begin
  Result := (Length(Seg) > 2) and (Seg[1] = '{') and (Seg[Length(Seg)] = '}');
end;

procedure SplitPath(const Path: string; out Segs: TStringArray);
var
  I, Start, N: Integer;
begin
  Segs := nil;
  N := 0;
  Start := 2;
  for I := 2 to Length(Path) + 1 do
    if (I > Length(Path)) or (Path[I] = '/') then
    begin
      SetLength(Segs, N + 1);
      Segs[N] := Copy(Path, Start, I - Start);
      Inc(N);
      Start := I + 1;
    end;
end;

{ Decodifica %XX di un segmento dell'indirizzo (fcl-web consegna il percorso così com'è
  arrivato). Il "+" resta un "+": è uno spazio solo dopo il "?". Falso se la codifica è
  sbagliata o se il risultato contiene caratteri di controllo. }
function DecodeSegment(const S: string; out Value: string): Boolean;
var
  I, H: Integer;
begin
  Result := False;
  Value := '';
  I := 1;
  while I <= Length(S) do
  begin
    if S[I] = '%' then
    begin
      if (I + 2 > Length(S)) or not TryStrToInt('$' + Copy(S, I + 1, 2), H) or
        not (S[I + 1] in ['0'..'9', 'A'..'F', 'a'..'f']) then
        Exit;
      Value := Value + Chr(H);
      Inc(I, 3);
    end
    else
    begin
      Value := Value + S[I];
      Inc(I);
    end;
  end;
  for I := 1 to Length(Value) do
    if Value[I] < ' ' then
      Exit;
  Result := Value <> '';
end;

procedure TPspEngine.AddRoute(const Pattern, Target: string);
begin
  AddRouteTo(Pattern, Target, nil);
end;

procedure TPspEngine.AddRouteTo(const Pattern, Target: string; Controller: TPspControllerClass);
const
  Plain = ['A'..'Z', 'a'..'z', '0'..'9', '-', '_', '.', '~'];
  Ident = ['A'..'Z', 'a'..'z', '0'..'9', '_'];
var
  Segs: TStringArray;
  I, J, N: Integer;
  S: string;
  Full, Mime: string;
begin
  if Length(FRoutes) >= PspMaxRoutes then
    raise Exception.CreateFmt('Server.Route: troppi indirizzi (al più %d)', [PspMaxRoutes]);
  { la radice del sito può essere solo di un controller: per le pagine c'è index.psp }
  if (Pattern = '') or (Pattern[1] <> '/') or (Length(Pattern) > 200) or
    ((Length(Pattern) < 2) and (Controller = nil)) then
    raise Exception.Create('Server.Route: il modello comincia con / e ha almeno un segmento: ' + Pattern);
  SplitPath(Pattern, Segs);
  for I := 0 to High(Segs) do
  begin
    S := Segs[I];
    if (Pattern = '/') then
      Break;
    if IsRouteParam(S) then
    begin
      for J := 2 to Length(S) - 1 do
        if not (S[J] in Ident) then
          raise Exception.Create('Server.Route: nome di parametro non valido in ' + Pattern);
      for J := 0 to I - 1 do
        if SameText(Segs[J], S) then
          raise Exception.Create('Server.Route: parametro ripetuto in ' + Pattern);
    end
    else
    begin
      if (S = '') or (S[1] = '.') then
        raise Exception.Create('Server.Route: segmento vuoto o nascosto in ' + Pattern);
      for J := 1 to Length(S) do
        if not (S[J] in Plain) then
          raise Exception.Create('Server.Route: carattere non ammesso in ' + Pattern +
            ' (lettere, cifre, - _ . ~ oppure {nome})');
    end;
  end;
  for N := 0 to High(FRoutes) do
    if FRoutes[N].Pattern = Pattern then
      raise Exception.Create('Server.Route: indirizzo già definito: ' + Pattern);
  { la pagina deve esistere ed essere una pagina del sito: si scopre all'avvio, non al primo
    visitatore }
  if (Controller = nil) and (FIncludeRoot <> '') and (PspResolve(FIncludeRoot, Target, Full, Mime) <> pkPage) then
    raise Exception.Create('Server.Route: ' + Pattern + ' porta a una pagina che non esiste: ' + Target);
  if (Controller = nil) and (FIncludeRoot = '') and ((Target = '') or (Target[1] <> '/')) then
    raise Exception.Create('Server.Route: la pagina si indica dalla radice del sito: ' + Target);
  N := Length(FRoutes);
  SetLength(FRoutes, N + 1);
  FRoutes[N].Pattern := Pattern;
  FRoutes[N].Target := Target;
  FRoutes[N].Segs := Segs;
  FRoutes[N].Controller := Controller;
end;

function TPspEngine.MatchRoute(const Path: string; out Target: string; Params: TStrings): Boolean;
var
  Controller: TPspControllerClass;
begin
  Result := MatchRoute(Path, Target, Controller, Params) and (Controller = nil);
end;

function TPspEngine.MatchRoute(const Path: string; out Target: string; out Controller: TPspControllerClass;
  Params: TStrings): Boolean;
var
  Segs: TStringArray;
  R, I: Integer;
  Ok: Boolean;
  Value: string;
begin
  Result := False;
  Target := '';
  Controller := nil;
  if (Length(FRoutes) = 0) or (Path = '') or (Path[1] <> '/') or (Pos(#0, Path) > 0) then
    Exit;
  SplitPath(Path, Segs);
  for R := 0 to High(FRoutes) do
  begin
    if Length(FRoutes[R].Segs) <> Length(Segs) then
      Continue;
    Ok := True;
    for I := 0 to High(Segs) do
      if IsRouteParam(FRoutes[R].Segs[I]) then
      begin
        if not DecodeSegment(Segs[I], Value) then
          Ok := False;
      end
      else if FRoutes[R].Segs[I] <> Segs[I] then
        Ok := False;
    if not Ok then
      Continue;
    Params.Clear;
    for I := 0 to High(Segs) do
      if IsRouteParam(FRoutes[R].Segs[I]) and DecodeSegment(Segs[I], Value) then
        Params.Add(RouteName(FRoutes[R].Segs[I]) + '=' + Value);
    Target := FRoutes[R].Target;
    Controller := FRoutes[R].Controller;
    Exit(True);
  end;
end;

function TPspEngine.RouteCount: Integer;
begin
  Result := Length(FRoutes) - FFixedRoutes;
end;

procedure TPspEngine.RenderStartup(const FileName: string);
begin
  SetLength(FRoutes, FFixedRoutes);
  FRoutesOpen := True;
  try
    Render(FileName);
  finally
    FRoutesOpen := False;
  end;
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

procedure TPspEngine.SaveSessions(const FileName: string);
begin
  TSessionStore(FSessions).SaveTo(FileName);
end;

function TPspEngine.LoadSessions(const FileName: string): Integer;
begin
  Result := TSessionStore(FSessions).LoadFrom(FileName);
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

type
  { La pagina in esecuzione vista dagli oggetti del sito (pspbean). }
  TContextAccess = class(TPspPageAccess)
    Ctx: TRunContext;
    function SessionGet(const Name: string): Variant; override;
    procedure SessionSet(const Name: string; const Value: Variant); override;
    function ApplicationGet(const Name: string): Variant; override;
    procedure ApplicationSet(const Name: string; const Value: Variant); override;
    function QueryString(const Name: string): string; override;
    function Form(const Name: string): string; override;
    function Cookie(const Name: string): string; override;
    function ServerVariable(const Name: string): string; override;
    function BeanDb: TPspDbSession; override;
    function Bean(const Name: string): TObject; override;
    procedure SetView(const Page: string); override;
    procedure Redirect(const URL: string; Permanent: Boolean); override;
    procedure SetStatus(Code: Integer; const Text: string); override;
    procedure SetContentType(const Value: string); override;
    procedure Write(const S: string); override;
    function CsrfToken: string; override;
    function CheckCsrf(const Value: string): Boolean; override;
    function FlashGet(const Name: string): string; override;
    function HasView: Boolean; override;
    function DevMode: Boolean; override;
    procedure FlashSet(const Name, Value: string); override;
    function SendMail(const ToAddr, Subject, Body: string): Boolean; override;
    function MailEnabled: Boolean; override;
    function PublicUrl: string; override;
    function FileCount: Integer; override;
    function FileField(Index: Integer): string; override;
    function FileName(Index: Integer): string; override;
    function FileType(Index: Integer): string; override;
    function FileSize(Index: Integer): Integer; override;
    function SaveFile(Index: Integer; const Name: string): Boolean; override;
    function FileKind(Index: Integer): string; override;
    function FileImageWidth(Index: Integer): Integer; override;
    function FileImageHeight(Index: Integer): Integer; override;
    function SaveImage(Index: Integer; const Name: string; MaxWidth, MaxHeight: Integer): Boolean; override;
    function SaveImageCropped(Index: Integer; const Name: string; MaxWidth, MaxHeight: Integer): Boolean; override;
    function UploadKind(const Name: string): string; override;
    function UploadImageWidth(const Name: string): Integer; override;
    function UploadImageHeight(const Name: string): Integer; override;
    function ResizeUpload(const Source, Name: string; MaxWidth, MaxHeight: Integer): Boolean; override;
    function ResizeUploadCropped(const Source, Name: string; MaxWidth, MaxHeight: Integer): Boolean; override;
    function UploadExists(const Name: string): Boolean; override;
    function DeleteUpload(const Name: string): Boolean; override;
    procedure SendFile(const Name: string); override;
    procedure RenewSession; override;
    function RateLimit(const Key: string; Max, Seconds: Integer): Boolean; override;
    function RateRetryAfter(const Key: string): Integer; override;
    procedure RateClear(const Key: string); override;
    procedure SetHeader(const Name, Value: string); override;
  end;

function TContextAccess.DevMode: Boolean;
begin
  Result := (Ctx.Engine <> nil) and Ctx.Engine.DevMode;
end;

function TContextAccess.HasView: Boolean;
begin
  Result := (Ctx.ViewName <> '') and not Ctx.Ended;
end;

function TContextAccess.FlashGet(const Name: string): string;
begin
  Result := Ctx.FlashRead(Name);
end;

procedure TContextAccess.FlashSet(const Name, Value: string);
begin
  Ctx.FlashWrite(Name, Value);
end;

function TContextAccess.SendMail(const ToAddr, Subject, Body: string): Boolean;
begin
  Result := Ctx.SServer.SendMail(ToAddr, Subject, Body);
end;

function TContextAccess.PublicUrl: string;
begin
  Result := Ctx.SServer.PublicUrl;
end;

function TContextAccess.MailEnabled: Boolean;
begin
  Result := Ctx.SServer.MailEnabled;
end;

function TContextAccess.FileCount: Integer;
begin
  Result := Ctx.SReq.FileCount;
end;

function TContextAccess.FileField(Index: Integer): string;
begin
  Result := Ctx.SReq.FileField(Index);
end;

function TContextAccess.FileName(Index: Integer): string;
begin
  Result := Ctx.SReq.SafeFileName(Index);
end;

function TContextAccess.FileType(Index: Integer): string;
begin
  Result := Ctx.SReq.FileType(Index);
end;

function TContextAccess.FileSize(Index: Integer): Integer;
begin
  Result := Ctx.SReq.FileSize(Index);
end;

function TContextAccess.UploadExists(const Name: string): Boolean;
begin
  Result := Ctx.SServer.UploadExists(Name);
end;

function TContextAccess.DeleteUpload(const Name: string): Boolean;
begin
  Result := Ctx.SServer.DeleteUpload(Name);
end;

procedure TContextAccess.SendFile(const Name: string);
begin
  Ctx.SResp.SendFile(Name);
  Ctx.ViewName := '';
end;

function TContextAccess.RateLimit(const Key: string; Max, Seconds: Integer): Boolean;
begin
  Result := Ctx.SServer.RateLimit(Key, Max, Seconds);
end;

function TContextAccess.RateRetryAfter(const Key: string): Integer;
begin
  Result := Ctx.SServer.RateRetryAfter(Key);
end;

procedure TContextAccess.RateClear(const Key: string);
begin
  Ctx.SServer.RateClear(Key);
end;

procedure TContextAccess.SetHeader(const Name, Value: string);
begin
  Ctx.SResp.AddHeader(Name, Value);
end;

procedure TContextAccess.RenewSession;
begin
  Ctx.SSession.Regenerate;
end;

function TContextAccess.FileKind(Index: Integer): string;
begin
  Result := Ctx.SReq.FileKind(Index);
end;

function TContextAccess.FileImageWidth(Index: Integer): Integer;
begin
  Result := Ctx.SReq.FileImageWidth(Index);
end;

function TContextAccess.FileImageHeight(Index: Integer): Integer;
begin
  Result := Ctx.SReq.FileImageHeight(Index);
end;

function TContextAccess.SaveImageCropped(Index: Integer; const Name: string; MaxWidth, MaxHeight: Integer): Boolean;
begin
  Result := Ctx.SReq.SaveImageCropped(Index, Name, MaxWidth, MaxHeight);
end;

function TContextAccess.UploadKind(const Name: string): string;
begin
  Result := Ctx.SServer.UploadKind(Name);
end;

function TContextAccess.UploadImageWidth(const Name: string): Integer;
begin
  Result := Ctx.SServer.UploadImageWidth(Name);
end;

function TContextAccess.UploadImageHeight(const Name: string): Integer;
begin
  Result := Ctx.SServer.UploadImageHeight(Name);
end;

function TContextAccess.ResizeUpload(const Source, Name: string; MaxWidth, MaxHeight: Integer): Boolean;
begin
  Result := Ctx.SServer.ResizeUpload(Source, Name, MaxWidth, MaxHeight);
end;

function TContextAccess.ResizeUploadCropped(const Source, Name: string; MaxWidth, MaxHeight: Integer): Boolean;
begin
  Result := Ctx.SServer.ResizeUploadCropped(Source, Name, MaxWidth, MaxHeight);
end;

function TContextAccess.SaveImage(Index: Integer; const Name: string; MaxWidth, MaxHeight: Integer): Boolean;
begin
  Result := Ctx.SReq.SaveImage(Index, Name, MaxWidth, MaxHeight);
end;

function TContextAccess.SaveFile(Index: Integer; const Name: string): Boolean;
begin
  Result := Ctx.SReq.SaveFile(Index, Name);
end;

{ L'oggetto del sito numero Index per questa esecuzione: quello condiviso, oppure uno nuovo che
  muore con l'esecuzione. Controller e pagina ricevono lo stesso. }
function ContextBean(Ctx: TRunContext; Index: Integer): TObject;
var
  Owned: Boolean;
begin
  if Length(Ctx.BeanObjs) = 0 then
    SetLength(Ctx.BeanObjs, PspBeans.Count);
  if Ctx.BeanObjs[Index] = nil then
  begin
    Ctx.BeanObjs[Index] := PspBeans.Instance(Index, Owned);
    if Owned then
    begin
      if Ctx.Beans = nil then
        Ctx.Beans := TObjectList.Create(True);
      Ctx.Beans.Add(Ctx.BeanObjs[Index]);
    end;
  end;
  Result := Ctx.BeanObjs[Index];
end;

function TContextAccess.Bean(const Name: string): TObject;
var
  I: Integer;
begin
  Result := nil;
  for I := 0 to PspBeans.Count - 1 do
    if SameText(PspBeans.VarName(I), Name) then
      Exit(ContextBean(Ctx, I));
end;

procedure TContextAccess.SetView(const Page: string);
var
  I: Integer;
begin
  if Page = '' then
    raise Exception.Create('Controller.View: manca il nome della vista');
  { '/cartella/pagina.psp' è una pagina del sito; 'carrello' o 'ordine/grazie' è il nome di una
    vista nella cartella delle viste }
  if Page[1] <> '/' then
  begin
    for I := 1 to Length(Page) do
      if not (Page[I] in ['A'..'Z', 'a'..'z', '0'..'9', '_', '-', '/']) then
        raise Exception.Create('Controller.View: nome di vista non valido: ' + Page);
    if (Pos('//', Page) > 0) or (Page[Length(Page)] = '/') then
      raise Exception.Create('Controller.View: nome di vista non valido: ' + Page);
  end;
  Ctx.ViewName := Page;
end;

procedure TContextAccess.Redirect(const URL: string; Permanent: Boolean);
begin
  CheckHeaderText('Controller.Redirect', URL);
  if Permanent then
  begin
    Ctx.Response.StatusCode := 301;
    Ctx.Response.StatusText := 'Moved Permanently';
  end
  else
  begin
    Ctx.Response.StatusCode := 302;
    Ctx.Response.StatusText := 'Found';
  end;
  Ctx.Response.Headers.Values['Location'] := URL;
  Ctx.Buffer.Clear;
  Ctx.ViewName := '';
  Ctx.Ended := True;
end;

procedure TContextAccess.SetStatus(Code: Integer; const Text: string);
begin
  if (Code < 100) or (Code > 599) then
    raise Exception.Create('Controller.Status: codice non valido');
  CheckHeaderText('Controller.Status', Text);
  Ctx.Response.StatusCode := Code;
  Ctx.Response.StatusText := Text;
end;

procedure TContextAccess.SetContentType(const Value: string);
begin
  CheckHeaderText('Controller.ContentType', Value);
  Ctx.Response.ContentType := Value;
end;

procedure TContextAccess.Write(const S: string);
begin
  Ctx.Emit(S);
end;

function TContextAccess.CsrfToken: string;
begin
  SessionCsrfR(Ctx.SSession, Result);
end;

function TContextAccess.CheckCsrf(const Value: string): Boolean;
begin
  Result := Ctx.SSession.CheckCsrf(Value);
end;

function TContextAccess.QueryString(const Name: string): string;
begin
  Result := Ctx.SReq.QueryString(Name);
end;

function TContextAccess.Form(const Name: string): string;
begin
  Result := Ctx.SReq.Form(Name);
end;

function TContextAccess.Cookie(const Name: string): string;
begin
  Result := Ctx.SReq.Cookies(Name);
end;

function TContextAccess.ServerVariable(const Name: string): string;
begin
  Result := Ctx.SReq.ServerVariables(Name);
end;

{ La sessione dati degli oggetti del sito: creata alla prima richiesta, liberata con il contesto. }
function TContextAccess.BeanDb: TPspDbSession;
begin
  if Ctx.BeanDb = nil then
    Ctx.BeanDb := TPspDbSession.Create(Ctx.Registry);
  Result := Ctx.BeanDb;
end;

function TContextAccess.SessionGet(const Name: string): Variant;
begin
  SessionValueR(Ctx.SSession, Result, Name);
end;

procedure TContextAccess.SessionSet(const Name: string; const Value: Variant);
begin
  SessionValueW(Ctx.SSession, Value, Name);
end;

function TContextAccess.ApplicationGet(const Name: string): Variant;
begin
  ApplicationValueR(Ctx.SApp, Result, Name);
end;

procedure TContextAccess.ApplicationSet(const Name: string; const Value: Variant);
begin
  ApplicationValueW(Ctx.SApp, Value, Name);
end;

procedure RunPage(Engine: TPspEngine; Sessions: TSessionStore; App: TApplicationStore;
  Importer: TPSRuntimeClassImporter;
  const ABytecode, ADebugData: tbtString; const AMap: TPspLineMap; const AFiles: TPspFileList;
  const APageName: string; Request: TPspRequest; Response: TPspResponse;
  Controller: TPspControllerClass = nil);
const
  LimitText: array[TLimitHit] of string = ('',
    'tempo di esecuzione esaurito', 'memoria esaurita', 'output troppo grande');
var
  Exec: TPSDebugExec;
  Ctx: TRunContext;
  BeanIdx: Integer;
  BeanVar: Cardinal;
  Access: TContextAccess;
  Bytecode, DebugData: tbtString;
  Map: TPspLineMap;
  Files: TPspFileList;
  PageName, ViewFile, ViewBase: string;
  Ctl: TPspController;
  Around: TObjectList;
  DoScript, Proceed: Boolean;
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
  Bytecode := ABytecode;
  DebugData := ADebugData;
  Map := AMap;
  Files := AFiles;
  PageName := APageName;
  DoScript := True;
  Ctx := TRunContext.Create;
  Access := TContextAccess.Create;
  Access.Ctx := Ctx;
  PspSetCurrentPage(Access);
  Exec := TPSDebugExec.Create;
  try
    Ctx.Exec := Exec;
    Ctx.Request := Request;
    Ctx.Response := Response;
    Ctx.Sessions := Sessions;
    Ctx.App := App;
    Ctx.UploadDir := Engine.UploadDir;
    Engine.Databases.StatementTimeoutMs := Engine.TimeLimitMs;
    Ctx.Db := TPspDbSession.Create(Engine.Databases);
    Ctx.Registry := Engine.Databases;
    Ctx.Engine := Engine;
    Ctx.MaxOutput := Engine.MaxOutputBytes;
    Ctx.SessionId := Request.Cookies.Values[PspSessionCookie];
    { un identificativo sconosciuto o scaduto non viene mai adottato }
    if not Sessions.Touch(Ctx.SessionId) then
      Ctx.SessionId := '';

    { Il controller gira qui: stessa sessione, stessa base dati e stessi oggetti che poi vedrà la
      pagina. È codice compilato: il limite di tempo della pagina non lo può fermare (le sue query
      sì, le ferma la base). Poi si carica la vista che ha scelto. }
    if Controller <> nil then
    begin
      SetLength(Files, 1);
      Files[0] := Controller.ClassName;
      Ctl := Controller.Create;
      Around := TObjectList.Create(True);
      try
        try
          { gli intercettori del sito: Before nell'ordine di registrazione; il primo che dice
            di no ferma tutto, e la risposta è quella che ha preparato }
          Proceed := True;
          for BeanIdx := 0 to PspBeans.InterceptorCount - 1 do
          begin
            { quelli legati a un indirizzo girano solo lì sotto }
            ViewBase := PspBeans.InterceptorPath(BeanIdx);
            if (ViewBase <> '') and (Request.PathInfo <> ViewBase) and
              (Copy(Request.PathInfo, 1, Length(ViewBase) + 1) <> ViewBase + '/') then
              Continue;
            Around.Add(PspBeans.InterceptorClass(BeanIdx).Create);
            if not TPspInterceptor(Around.Last).Before(Ctl) then
            begin
              Proceed := False;
              Ctx.Ended := True;
              Break;
            end;
          end;
          if Proceed then
          begin
            { un'eccezione di Handle che OnError gestisce non salta gli After: la vista
              d'errore vuole la stessa testata delle altre }
            try
              if not Ctx.Ended then
                Ctl.Handle;
            except
              on E: EPspError do
                raise;
              on E: Exception do
                if not Ctl.OnError(E) then
                  raise;
            end;
            for BeanIdx := Around.Count - 1 downto 0 do
              TPspInterceptor(Around[BeanIdx]).After(Ctl);
          end;
        except
          on E: EPspError do
            raise;
          on E: Exception do
            raise EPspError.CreatePos(pekRuntime, Controller.ClassName, 0, 0, E.Message);
        end;
      finally
        Around.Free;
        Ctl.Free;
      end;
      if Ctx.LimitHit <> lhNone then
        raise EPspError.CreatePos(pekLimit, Controller.ClassName, 0, 0, LimitText[Ctx.LimitHit]);
      DoScript := (not Ctx.Ended) and (Ctx.ViewName <> '');
      if DoScript then
      begin
        if Ctx.ViewName[1] = '/' then
        begin
          ViewBase := Engine.IncludeRoot;
          ViewFile := PspRealPath(ViewBase + Ctx.ViewName);
        end
        else
        begin
          ViewBase := Engine.ViewRoot;
          if ViewBase = '' then
            raise EPspError.CreatePos(pekRuntime, Controller.ClassName, 0, 0,
              'nessuna cartella delle viste (opzione --views): ' + Ctx.ViewName);
          ViewFile := PspRealPath(ViewBase + '/' + Ctx.ViewName + '.psp');
        end;
        if (ViewBase = '') or (ViewFile = '') or not PspIsUnder(ViewBase, ViewFile) or
          (ExtractFileExt(ViewFile) <> '.psp') then
          raise EPspError.CreatePos(pekRuntime, Controller.ClassName, 0, 0,
            'la vista non esiste o non è una pagina del sito: ' + Ctx.ViewName);
        Engine.LoadCompiled(ViewFile, Bytecode, DebugData, Map, Files, ViewBase);
        PageName := ViewFile;
      end;
    end;

    Exec.DebugEnabled := False;
    Exec.Id := Ctx;
    Exec.OnRunLine := @ScriptOnRunLine;
    Exec.RegisterDelphiMethod(Ctx, @TRunContext.ScriptWrite, UpperCase(PspWriteProc), cdRegister);
    Exec.RegisterDelphiFunction(@ScriptNow, 'NOW', cdRegister);
    Exec.RegisterDelphiFunction(@ScriptDate, 'DATE', cdRegister);
    Exec.RegisterDelphiFunction(@ScriptFormatDateTime, 'FORMATDATETIME', cdRegister);
    Exec.RegisterDelphiFunction(@ScriptFormatFloat, 'FORMATFLOAT', cdRegister);
    Exec.RegisterDelphiFunction(@ScriptParseDateTime, 'PARSEDATETIME', cdRegister);
    Exec.RegisterDelphiFunction(@ScriptUtf8Length, 'UTF8LENGTH', cdRegister);
    Exec.RegisterDelphiFunction(@ScriptUtf8Copy, 'UTF8COPY', cdRegister);
    Exec.RegisterDelphiFunction(@ScriptRandomToken, 'RANDOMTOKEN', cdRegister);
    Exec.RegisterDelphiFunction(@PspPasswordHash, 'PASSWORDHASH', cdRegister);
    Exec.RegisterDelphiFunction(@PspPasswordCheck, 'PASSWORDCHECK', cdRegister);
    Exec.RegisterDelphiMethod(Ctx, @TRunContext.ScriptFlash, 'FLASH', cdRegister);
    Exec.RegisterDelphiMethod(Ctx, @TRunContext.ScriptSetFlash, 'SETFLASH', cdRegister);
    Exec.RegisterDelphiFunction(@ScriptRandomNumber, 'RANDOMNUMBER', cdRegister);
    Exec.RegisterDelphiFunction(@ScriptFormatNumber, 'FORMATNUMBER', cdRegister);
    Exec.RegisterDelphiFunction(@ScriptFormatMoney, 'FORMATMONEY', cdRegister);
    Exec.RegisterDelphiFunction(@ScriptUrlSlug, 'URLSLUG', cdRegister);
    Exec.RegisterDelphiFunction(@ScriptOnlyChars, 'ONLYCHARS', cdRegister);
    Exec.RegisterDelphiFunction(@ScriptIsDigits, 'ISDIGITS', cdRegister);
    Exec.RegisterDelphiFunction(@ScriptIsEmail, 'ISEMAIL', cdRegister);
    Exec.RegisterDelphiFunction(@ScriptIsDate, 'ISDATE', cdRegister);
    RegisterClassLibraryRuntime(Exec, Importer);
    if DoScript then
    begin
    if not Exec.LoadData(Bytecode) then
      raise EPspError.CreatePos(pekRuntime, PageName, 0, 0,
        'bytecode non caricabile: ' + TIFErrorToString(Exec.ExceptionCode, Exec.ExceptionString));
    Exec.LoadDebugData(DebugData);
    SetVariantToClass(Exec.GetVarNo(Exec.GetVar('REQUEST')), Ctx.SReq);
    SetVariantToClass(Exec.GetVarNo(Exec.GetVar('RESPONSE')), Ctx.SResp);
    SetVariantToClass(Exec.GetVarNo(Exec.GetVar('SERVER')), Ctx.SServer);
    SetVariantToClass(Exec.GetVarNo(Exec.GetVar('SESSION')), Ctx.SSession);
    SetVariantToClass(Exec.GetVarNo(Exec.GetVar('APPLICATION')), Ctx.SApp);
    SetVariantToClass(Exec.GetVarNo(Exec.GetVar('DB')), Ctx.SDb);
    for BeanIdx := 0 to PspBeans.Count - 1 do
    begin
      BeanVar := Exec.GetVar(tbtString(PspBeans.VarName(BeanIdx)));
      if BeanVar = InvalidVal then
        Continue;
      SetVariantToClass(Exec.GetVarNo(BeanVar), ContextBean(Ctx, BeanIdx));
    end;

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
      { una pagina che finisce (o viene fermata) con Application.Lock preso non blocca le altre }
      while Ctx.AppLocks > 0 do
      begin
        Dec(Ctx.AppLocks);
        App.UserUnlock;
      end;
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
    PspSetCurrentPage(nil);
    Access.Free;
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
    RunPage(Self, TSessionStore(FSessions), TApplicationStore(FApplication),
      TPSRuntimeClassImporter(FImporter),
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
  Bytecode, DebugData: string;
  Map: TPspLineMap;
  Files: TPspFileList;
begin
  LoadCompiled(FileName, Bytecode, DebugData, Map, Files);
  RunPage(Self, TSessionStore(FSessions), TApplicationStore(FApplication),
    TPSRuntimeClassImporter(FImporter), Bytecode, DebugData, Map, Files, FileName, Request, Response);
end;

procedure TPspEngine.RenderController(Controller: TPspControllerClass; Request: TPspRequest;
  Response: TPspResponse);
begin
  RunPage(Self, TSessionStore(FSessions), TApplicationStore(FApplication),
    TPSRuntimeClassImporter(FImporter), '', '', nil, nil, Controller.ClassName, Request, Response, Controller);
end;

{ La pagina compilata, dalla cache se è ancora buona. }
procedure TPspEngine.LoadCompiled(const FileName: string; out Bytecode, DebugData: string;
  out Map: TPspLineMap; out Files: TPspFileList; const ARoot: string = '');
var
  Root: string;
  Stamp: TFileStamp;
  Cached, Fresh: TCompiledPage;
  Deps: TFileDeps;
  DepStamp: TFileStamp;
  Found, UsePrelude: Boolean;
  Prelude: string;
  I: Integer;
begin
  if not GetStamp(FileName, Stamp) then
    raise EFOpenError.CreateFmt('pagina non trovata: %s', [FileName]);
  { la radice per inclusioni e codice comune: quella del sito, o quella delle viste }
  Root := ARoot;
  if Root = '' then
    Root := FIncludeRoot;
  { before.psp della radice va in testa a ogni pagina del sito, tranne il codice d'avvio (che
    gira senza visitatore) e se stessa }
  UsePrelude := (Root <> '') and (FileName <> Root + '/' + PspGlobalPage) and
    (FileName <> Root + '/' + PspBeforePage) and FileExists(Root + '/' + PspBeforePage);
  Prelude := '';
  if UsePrelude then
    Prelude := '/' + PspBeforePage;

  { Le stringhe e la mappa si copiano sotto lock (sono a conteggio di riferimenti): l'esecuzione
    resta valida anche se un'altra richiesta sostituisce intanto la voce della cache. }
  Found := False;
  if FCacheEnabled then
  begin
    FLock.Acquire;
    try
      Cached := TCompiledPage(FCache.Items[FileName]);
      { before.psp comparsa dopo la compilazione: fra i file inclusi non c'è, va ricompilata }
      if (Cached <> nil) and SameStamp(Cached.Stamp, Stamp) and (Cached.Prelude = UsePrelude) then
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
      Fresh.Prelude := UsePrelude;
      if FSerializeCompile then
        FCompileLock.Acquire;
      try
        CompilePage(ReadFileText(FileName), FileName, Root, Fresh, Prelude);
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

end;

initialization
  StoreFormat := DefaultFormatSettings;
  StoreFormat.DecimalSeparator := '.';
  StoreFormat.ThousandSeparator := #0;
end.
