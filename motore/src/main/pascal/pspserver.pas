{ Il gestore delle richieste: dal percorso al file con le regole di psppaths, poi il file statico
  così com'è oppure la pagina eseguita dal motore (pspengine).

  La pagina gira nella fibra della connessione, che per questo nasce con uno stack grande
  (PspPageStackBytes, dato a TPspHttpListener): l'interprete visita un albero e ha bisogno di
  spazio in proporzione a quanto sono annidate espressioni e chiamate. Niente fibre figlie da
  aspettare: nella libreria l'attesa di un'altra fibra può tornare prima del tempo. }
unit pspserver;

interface

uses
  SysUtils, StrUtils, DateUtils, Generics.Collections, IO.Files, psppaths, psplock, pspformat,
  psptranslate, pspengine, psphttp, pspcache, psppassword, Compression.Gzip, pspmultipart, pspjsonbody, psputf8, pspproblem, pspbean, psplog,
  logkit.event, logkit.logger;

const
  { Stack della fibra di una connessione, dove gira la pagina: basta ai limiti di annidamento
    dell'interprete. È memoria riservata, non occupata: conta solo quella che la pagina tocca. }
  PspPageStackBytes = 4194304;
  { --compress: sotto questa misura comprimere non vale la spesa; il livello di gzip; quanti file
    già compressi si tengono, e fino a che misura ognuno. }
  PspCompressMinBytes = 1024;
  PspCompressLevel = 6;
  PspCompressedFilesKept = 64;
  PspCompressedFileMaxBytes = 1048576;

type
  TPspHandler = class(IPspHttpHandler)
  private
    FRoot: string;
    FDev: Boolean;
    FTrustProxy, FCompress: Boolean;
    FAccessLog, FPageLog: TLogger;
    { --compress: i file già compressi, per chiave (validatore e indirizzo) }
    FZipLock: TPspLock;
    FZipKeys, FZipBodies: TList<string>;
    procedure LogLine(Request: TPspHttpRequest; Status: Int; Millis: Int64; const Problem: string);
    procedure LogPageProblem(Request: TPspHttpRequest; const Problem: string);
    procedure Serve(Request: TPspHttpRequest; Response: TPspHttpResponse; out Problem: string);
    procedure CompressBody(Request: TPspHttpRequest; Response: TPspHttpResponse);
    function CompressedFile(const Key, Body: string): string;
    FEngine: TPspEngine;
    function RenderPage(const Full: string; ARequest: TPspHttpRequest; BaseStatus: Int;
      AResponse: TPspHttpResponse; RouteParams: TPspPairs; Controller: TPspControllerEntry; out Problem: string): Boolean;
    function RenderInto(const Full: string; ARequest: TPspHttpRequest; BaseStatus: Int;
      AResponse: TPspHttpResponse; RouteParams: TPspPairs; Controller: TPspControllerEntry; out Problem: string;
      out GatePassed: Boolean): Boolean;
    { Le regole <protect> per un file o una pagina della radice (Full, sul disco). Vero = si
      serve. Falso = la risposta è già pronta (rimando alla pagina d'accesso, 401, 403, 500). }
    function GateAllows(const Full: string; ARequest: TPspHttpRequest; AResponse: TPspHttpResponse;
      out Problem: string): Boolean;
    procedure ServePage(const Full: string; ARequest: TPspHttpRequest; AResponse: TPspHttpResponse;
      RouteParams: TPspPairs; Controller: TPspControllerEntry; out Problem: string);
    procedure SendError(ARequest: TPspHttpRequest; AResponse: TPspHttpResponse; Status: Int; const Title, Detail: string);
    function ErrorPage(Status: Int; const Failed: string; ARequest: TPspHttpRequest;
      AResponse: TPspHttpResponse): Boolean;
  public
    { Root è la radice del sito: dev'esistere. Dev mostra il dettaglio degli errori delle pagine. }
    constructor Create(const Root: string; Dev: Boolean);
    procedure Handle(Request: TPspHttpRequest; Response: TPspHttpResponse);
    { Si fida di X-Forwarded-For per l'indirizzo del visitatore e di X-Forwarded-Proto per mettere
      Secure sui cookie: solo dietro un proxy che scrive lui quelle intestazioni. }
    property TrustProxy: Boolean read FTrustProxy write FTrustProxy;
    { --compress: le risposte di testo oltre un kilobyte partono compresse con gzip per chi lo
      accetta. Spento se non lo si chiede: davanti c'è di solito un proxy che lo fa lui, e sotto
      HTTPS una pagina compressa che porta un segreto e ripete ciò che arriva dalla richiesta si
      presta all'attacco BREACH. }
    property Compress: Boolean read FCompress write FCompress;
    property Root: string read FRoot;
    property Engine: TPspEngine read FEngine;
  end;

implementation

constructor TPspHandler.Create(const Root: string; Dev: Boolean);
begin
  inherited Create();
  FRoot := PspRealPath(Root);
  if FRoot = '' then
    raise Exception.Create('la radice non esiste: ' + Root);
  FDev := Dev;
  FTrustProxy := False;
  FCompress := False;
  FZipLock := TPspLock.Create();
  FZipKeys := TList<string>.Create();
  FZipBodies := TList<string>.Create();
  FAccessLog := GetLogger(PspLogAccess);
  FPageLog := GetLogger(PspLogPage);
  FEngine := TPspEngine.Create(FRoot);
  FEngine.DevMode := Dev;
end;

{ Una riga per richiesta sul logger psp.access: indirizzo, metodo, stato, millisecondi, percorso,
  eventuale errore (l'ora la mette chi scrive la riga). Gli stessi dati, uno per uno, sono nel
  contesto dell'evento: chi scrive in JSON li ha come campi. I caratteri di controllo li toglie
  il layout: niente righe false nel registro. }
procedure TPspHandler.LogLine(Request: TPspHttpRequest; Status: Int; Millis: Int64; const Problem: string);
var
  Keys, Values: TList<String>;
  Line: string;
begin
  if not FAccessLog.IsEnabled(llInfo) then
    Exit;
  Line := Request.RemoteAddress + ' ' + Request.Method + ' ' + IntToStr(Status) + ' ' + IntToStr(Millis) + 'ms '
    + Request.RawPath;
  if Problem <> '' then
    Line := Line + ' "' + Problem + '"';
  Keys := TList<String>.Create();
  Values := TList<String>.Create();
  Keys.Add('request');
  Values.Add(Request.RequestId);
  Keys.Add('address');
  Values.Add(Request.RemoteAddress);
  Keys.Add('method');
  Values.Add(Request.Method);
  Keys.Add('status');
  Values.Add(IntToStr(Status));
  Keys.Add('millis');
  Values.Add(IntToStr(Millis));
  Keys.Add('path');
  Values.Add(Request.RawPath);
  if Problem <> '' then
  begin
    Keys.Add('problem');
    Values.Add(Problem);
  end;
  FAccessLog.LogWith(llInfo, Line, nil, Keys, Values);
end;

{ L'errore di una pagina sul logger psp.page, con la richiesta a cui è toccato. }
procedure TPspHandler.LogPageProblem(Request: TPspHttpRequest; const Problem: string);
var
  Keys, Values: TList<String>;
begin
  if not FPageLog.IsEnabled(llError) then
    Exit;
  Keys := TList<String>.Create();
  Values := TList<String>.Create();
  Keys.Add('request');
  Values.Add(Request.RequestId);
  Keys.Add('method');
  Values.Add(Request.Method);
  Keys.Add('path');
  Values.Add(Request.RawPath);
  FPageLog.LogWith(llError, Problem, nil, Keys, Values);
end;

{ L'errore che il server dà di suo: una pagina minima, oppure un «problema» JSON a chi parla JSON. }
procedure TPspHandler.SendError(ARequest: TPspHttpRequest; AResponse: TPspHttpResponse; Status: Int; const Title, Detail: string);
begin
  if PspWantsJson(ARequest.Header('accept'), ARequest.Header('content-type')) then
    AResponse.SetText(Status, PspProblemType, PspProblemJson(Status, PspStatusText(Status), Detail))
  else
    AResponse.SetText(Status, 'text/html; charset=utf-8', '<!DOCTYPE html><meta charset="utf-8"><title>'
    + PspHtmlEncode(Title) + '</title><h1>' + PspHtmlEncode(Title) + '</h1><pre>' + PspHtmlEncode(Detail) + '</pre>');
end;

procedure AddUnlessGiven(Response: TPspHttpResponse; const Name, Value: string);
var
  Index: Int;
  Lower: string;
begin
  if Value = '' then
    Exit;
  Lower := LowerCase(Name);
  for Index := 0 to Response.Headers.Names.Count - 1 do
    if LowerCase(Response.Headers.Names[Index]) = Lower then
      Exit;
  Response.AddHeader(Name, Value);
end;

{ I validatori di un file (ETag, Last-Modified), e Unchanged vero se chi chiede ha già la copia
  giusta: allora la risposta è un 304 e il file non si legge nemmeno. Falso se il file non c'è. }
function FileValidators(const FileName: string; Request: TPspHttpRequest; out ETag, Modified: string;
  out Unchanged: Boolean): Boolean;
var
  Size, Millis: Int64;
begin
  ETag := '';
  Modified := '';
  Unchanged := False;
  Size := FileSize(FileName);
  Millis := GetModifiedMillis(FileName);
  Result := (Size >= 0) and (Millis >= 0);
  if not Result then
    Exit;
  ETag := PspFileETag(Size, Millis);
  Modified := PspHttpDate(Millis div 1000);
  Unchanged := PspNotModified(Request.Method, Request.Header('if-none-match'), Request.Header('if-modified-since'),
    ETag, Millis);
end;

{ Perché una richiesta porta testo che non si accetta. }
function NotCleanText(const What: string): string;
begin
  Result := What + ' non è testo UTF-8 valido, o contiene il carattere zero';
end;

{ Le intestazioni che non sono UTF-8 si ripuliscono, non si rifiutano: un cliente vero può mandare uno
  User-Agent o un Referer strano, e chi lo usa non ci può fare nulla. I cookie no: li guarda TextFault.
  (Il carattere zero in un'intestazione non arriva qui: lo rifiuta già PspParseHead.) }
procedure CleanHeaders(Request: TPspHttpRequest);
var
  Index: Int;
begin
  for Index := 0 to Request.Headers.Values.Count - 1 do
    if (Request.Headers.Names[Index] <> 'cookie') and not PspIsCleanText(Request.Headers.Values[Index]) then
      Request.Headers.Values[Index] := PspCleanedText(Request.Headers.Values[Index]);
end;

{ '' se ciò che la richiesta porta come testo è UTF-8 valido e senza il carattere zero; altrimenti che cosa
  non va, per il 400. Percorso, query string, cookie, corpo di un modulo o JSON. Il corpo di un modulo con
  file no: lì un file ha i byte che vuole, e i campi si guardano quando sono stati separati (RenderInto).
  Un corpo di un altro tipo resta com'è: può non essere testo. }
function TextFault(Request: TPspHttpRequest): string;
var
  Index: Int;
  ContentType: string;
begin
  if not PspIsCleanEncoded(Request.RawPath) then
  begin
    { il percorso finisce comunque nei registri, e da lì magari in una base: coi byte buoni }
    Request.RawPath := PspCleanedText(Request.RawPath);
    Exit(NotCleanText('il percorso'));
  end;
  if not PspIsCleanEncoded(Request.QueryString) then
    Exit(NotCleanText('un parametro dell''indirizzo'));
  for Index := 0 to Request.Headers.Names.Count - 1 do
    if (Request.Headers.Names[Index] = 'cookie') and not PspIsCleanText(Request.Headers.Values[Index]) then
      Exit(NotCleanText('un cookie'));
  Result := '';
  if Request.Body = '' then
    Exit;
  ContentType := Request.Header('content-type');
  if PspIsMultipart(ContentType) then
    Exit;
  if StartsStr('application/x-www-form-urlencoded', LowerCase(ContentType)) then
  begin
    if not PspIsCleanEncoded(Request.Body) then
      Result := NotCleanText('un campo del modulo');
  end
  else if PspIsJsonType(ContentType) and not PspIsCleanJson(Request.Body) then
    Result := NotCleanText('un testo del corpo JSON');
end;

{ I campi di un modulo con file: nomi, valori, nomi dei file e tipi dichiarati. Il contenuto dei file no. }
function MultipartIsClean(Form: TPspPairs; Uploads: TList<TPspUpload>): Boolean;
var
  Index: Int;
begin
  Result := True;
  { di un file, fra i campi c'è il nome }
  for Index := 0 to Form.Names.Count - 1 do
    if not (PspIsCleanText(Form.Names[Index]) and PspIsCleanText(Form.Values[Index])) then
      Exit(False);
  for Index := 0 to Uploads.Count - 1 do
    if not PspIsCleanText(Uploads[Index].ContentType) then
      Exit(False);
end;

{ Per quanto si può tenere la copia di un file servito a quell'indirizzo: un anno se l'indirizzo
  porta la versione che il file ha adesso (?v=…, Server.Asset); altrimenti ciò che dice il file del
  sito (<cache>), e senza regole la copia si tiene ma si richiede ogni volta. Una versione che non
  è quella di adesso (una pagina vecchia, un altro programma) non allunga nulla. }
function FileCacheControl(Request: TPspHttpRequest; const ETag: string; Versioned: Boolean): string;
var
  Query: TPspPairs;
begin
  if Versioned and (ETag <> '') and (Pos('v=', Request.QueryString) >= 0) then
  begin
    Query := TPspPairs.Create();
    PspParsePairs(Request.QueryString, Query);
    if '"' + Query.First('v') + '"' = ETag then
      Exit(PspVersionedCacheControl);
  end;
  Result := PspBeans().FindCache(Request.Path);
  if Result = '' then
    Result := 'no-cache';
end;

{ Esegue la pagina e, se va bene, riempie la risposta; altrimenti Problem dice perché. }
function TPspHandler.RenderPage(const Full: string; ARequest: TPspHttpRequest; BaseStatus: Int;
  AResponse: TPspHttpResponse; RouteParams: TPspPairs; Controller: TPspControllerEntry; out Problem: string): Boolean;
var
  GatePassed: Boolean;
begin
  Result := RenderInto(Full, ARequest, BaseStatus, AResponse, RouteParams, Controller, Problem, GatePassed);
end;

function TPspHandler.GateAllows(const Full: string; ARequest: TPspHttpRequest; AResponse: TPspHttpResponse;
  out Problem: string): Boolean;
var
  Gate: TPspControllerEntry;
  Passed: Boolean;
begin
  Problem := '';
  { il percorso dentro la radice com'è sul disco: lo stesso file chiesto con un indirizzo scritto
    in un altro modo (%2F, barre doppie, la cartella al posto del suo index) resta sotto la regola }
  Gate := FEngine.Dispatcher.GateEntry(ARequest.Path, Copy(Full, Length(FRoot), Length(Full)), ARequest.Method);
  if Gate = nil then
    Exit(True);
  Passed := False;
  if RenderInto('', ARequest, 200, AResponse, nil, Gate, Problem, Passed) then
    Exit(Passed);
  { le regole non si sono potute guardare (la base di dati non risponde): non si serve nulla }
  if FDev then
    SendError(ARequest, AResponse, 500, '500 Errore nella pagina', Problem)
  else
  begin
    LogPageProblem(ARequest, Problem);
    SendError(ARequest, AResponse, 500, '500 Errore nella pagina', '');
  end;
  Result := False;
end;

function TPspHandler.RenderInto(const Full: string; ARequest: TPspHttpRequest; BaseStatus: Int;
  AResponse: TPspHttpResponse; RouteParams: TPspPairs; Controller: TPspControllerEntry; out Problem: string;
  out GatePassed: Boolean): Boolean;
var
  Request: TPspPageRequest;
  Response: TPspPageResponse;
  Index, Position: Int;
  ETag, Modified, BodyTag: string;
  Unchanged: Boolean;
begin
  Request := TPspPageRequest.Create();
  Request.Method := ARequest.Method;
  { PATH_INFO è il percorso com'è arrivato, con i suoi %XX, come nella versione per Free Pascal }
  Request.Path := ARequest.RawPath;
  Request.QueryString := ARequest.QueryString;
  Request.RequestId := ARequest.RequestId;
  Request.RemoteAddr := PspClientAddress(ARequest.RemoteAddress, ARequest.Header('x-forwarded-for'), FTrustProxy);
  Request.Headers := ARequest.Headers;
  PspParsePairs(ARequest.QueryString, Request.Query);
  { i parametri dell'indirizzo (Server.Route) vincono su quelli con lo stesso nome dopo il «?» }
  if RouteParams <> nil then
    for Index := 0 to RouteParams.Names.Count - 1 do
    begin
      Position := Request.Query.Names.Count - 1;
      while Position >= 0 do
      begin
        if LowerCase(Request.Query.Names[Position]) = LowerCase(RouteParams.Names[Index]) then
        begin
          Request.Query.Names.Delete(Position);
          Request.Query.Values.Delete(Position);
        end;
        Dec(Position);
      end;
      Request.Query.Add(RouteParams.Names[Index], RouteParams.Values[Index]);
    end;
  GatePassed := False;
  PspParseCookies(ARequest.Header('cookie'), Request.Cookies);
  { un modulo con file (multipart: campi e file, nell'ordine d'invio) oppure inviato nel modo solito }
  if (ARequest.Body <> '') and PspIsMultipart(ARequest.Header('content-type')) then
  begin
    PspParseMultipart(ARequest.Header('content-type'), ARequest.Body, Request.Form, Request.Uploads);
    if not MultipartIsClean(Request.Form, Request.Uploads) then
    begin
      SendError(ARequest, AResponse, 400, '400 Richiesta non valida', NotCleanText('un campo del modulo'));
      Problem := '';
      Exit(True);
    end;
  end
  else if StartsStr('application/x-www-form-urlencoded', LowerCase(ARequest.Header('content-type'))) then
    PspParsePairs(ARequest.Body, Request.Form)
  else if (ARequest.Body <> '') and PspIsJsonType(ARequest.Header('content-type')) then
  begin
    { un corpo JSON: i suoi campi stanno dove stanno quelli di un modulo. Se non si legge, la
      pagina o il controller non partono nemmeno. }
    if not PspJsonFields(ARequest.Body, Request.Form, Problem) then
    begin
      SendError(ARequest, AResponse, 400, '400 Richiesta non valida', Problem);
      Problem := '';
      Exit(True);
    end;
  end;
  { il corpo com'è arrivato, per chi lo vuole leggere da sé (un controller: RequestBody) }
  Request.Body := ARequest.Body;
  Response := TPspPageResponse.Create();
  Response.StatusCode := BaseStatus;
  Response.StatusText := PspStatusText(BaseStatus);
  Problem := '';
  Result := True;
  try
    if Controller <> nil then
      FEngine.RenderController(Controller, Request, Response)
    else
      FEngine.Render(Full, Request, Response);
  except
    on E: Exception do
    begin
      Result := False;
      { negli errori i file si chiamano dalla radice del sito, non col percorso del disco }
      Problem := ReplaceAll(E.Message, FRoot + '/', '');
    end;
  end;
  if not Result then
    Exit;
  { le regole lasciano passare un file della radice: lo serve chi ha chiamato, questa risposta non serve }
  if Response.GatePassed then
  begin
    GatePassed := True;
    Exit;
  end;
  { Response.SendFile: il corpo è il file. Il nome è già ristretto a lettere, cifre, punto e
    trattini: può stare nell'intestazione com'è. }
  Unchanged := False;
  ETag := '';
  Modified := '';
  BodyTag := '';
  { <etag> nel file del sito: il validatore di una pagina è l'impronta di ciò che ha scritto. La
    pagina gira comunque (si risparmia l'invio, non il lavoro); non per una risposta che porta un
    cookie nuovo, né se la pagina ha già il suo validatore (NotModified di un controller) }
  if (Response.SendFilePath = '') and (Response.StatusCode = 200) and (Response.CookieLines.Count = 0)
    and ((ARequest.Method = 'GET') or (ARequest.Method = 'HEAD')) and PspBeans().HasBodyETag(ARequest.Path) then
  begin
    BodyTag := 'W/"' + Copy(PspTokenHash(Response.ContentType + #10 + Response.Body), 0, 32) + '"';
    for Index := 0 to Response.HeaderNames.Count - 1 do
      if LowerCase(Response.HeaderNames[Index]) = 'etag' then
        BodyTag := '';
    if BodyTag <> '' then
      Unchanged := PspETagListed(ARequest.Header('if-none-match'), BodyTag);
  end;
  if Response.SendFilePath <> '' then
  begin
    { come per un file della radice: chi ha già la copia giusta riceve un 304, e il file non si legge }
    if not (FileValidators(Response.SendFilePath, ARequest, ETag, Modified, Unchanged) and Unchanged
      and (Response.StatusCode = 200)) then
    begin
      Unchanged := False;
      Response.Body := PspReadFile(Response.SendFilePath);
    end;
  end;
  { un 304, deciso qui o dal controller (NotModified), non porta corpo né tipo }
  if Unchanged or (Response.StatusCode = 304) then
    AResponse.SetText(304, '', '')
  else
  begin
    AResponse.SetText(Response.StatusCode, Response.ContentType, Response.Body);
    AResponse.StatusText := Response.StatusText;
  end;
  for Index := 0 to Response.HeaderNames.Count - 1 do
    AResponse.AddHeader(Response.HeaderNames[Index], Response.HeaderValues[Index]);
  if Response.SendFilePath = '' then
  begin
    AddUnlessGiven(AResponse, 'ETag', BodyTag);
    { una risposta composta per chi la chiede, col suo validatore: la copia è solo sua, e la
      richiede ogni volta }
    if AResponse.Headers.First('ETag') <> '' then
      AddUnlessGiven(AResponse, 'Cache-Control', 'private, no-cache');
  end;
  if Response.SendFilePath <> '' then
  begin
    { ciò che la pagina ha deciso da sé (Response.Expires, un'intestazione sua) resta com'è }
    AddUnlessGiven(AResponse, 'ETag', ETag);
    AddUnlessGiven(AResponse, 'Last-Modified', Modified);
    AddUnlessGiven(AResponse, 'Cache-Control', FileCacheControl(ARequest, ETag, False));
    { X-Content-Type-Options: nosniff c'è già in ogni risposta di questo server (psphttp) }
    if Response.SendFileInline then
      AResponse.AddHeader('Content-Disposition', 'inline; filename="' + Response.SendFileName + '"')
    else
      AResponse.AddHeader('Content-Disposition', 'attachment; filename="' + Response.SendFileName + '"');
  end;
  for Index := 0 to Response.CookieLines.Count - 1 do
  begin
    { Secure solo se un proxy fidato dichiara che il cliente è arrivato in HTTPS }
    if FTrustProxy and (LowerCase(ARequest.Header('x-forwarded-proto')) = 'https') then
      AResponse.AddHeader('Set-Cookie', ReplaceAll(Response.CookieLines[Index], '; SameSite=', '; Secure; SameSite='))
    else
      AResponse.AddHeader('Set-Cookie', Response.CookieLines[Index]);
  end;
end;

{ La pagina d'errore del sito (<radice>/404.psp o 500.psp), se c'è e non è quella che ha fallito. }
function TPspHandler.ErrorPage(Status: Int; const Failed: string; ARequest: TPspHttpRequest;
  AResponse: TPspHttpResponse): Boolean;
var
  Page, Problem: string;
begin
  Page := FRoot + '/' + IntToStr(Status) + '.psp';
  Result := (Page <> Failed) and (GetFileKind(Page, True) = fkFile)
    and RenderPage(Page, ARequest, Status, AResponse, nil, nil, Problem);
end;

{ Esegue la pagina; se fallisce, in sviluppo mostra il dettaglio, altrimenti la pagina d'errore del sito. }
procedure TPspHandler.ServePage(const Full: string; ARequest: TPspHttpRequest; AResponse: TPspHttpResponse;
  RouteParams: TPspPairs; Controller: TPspControllerEntry; out Problem: string);
var
  Central: TPspControllerEntry;
  Second: string;
begin
  if RenderPage(Full, ARequest, 200, AResponse, RouteParams, Controller, Problem) then
    Exit;
  if FDev then
    SendError(ARequest, AResponse, 500, '500 Errore nella pagina', Problem)
  else
  begin
    { sul logger psp.page: senza --log va sull'uscita del programma, con --log è già nella riga
      della richiesta }
    LogPageProblem(ARequest, Problem);
    { prima la classe degli errori del sito (una volta sola: se è lei ad aver fallito, no) }
    Central := nil;
    if (Controller = nil) or (Controller.ErrorCase = pecNone) then
      Central := FEngine.Dispatcher.PageFailedEntry(Problem);
    if (Central <> nil) and RenderPage('', ARequest, 500, AResponse, nil, Central, Second) then
      Exit;
    if PspWantsJson(ARequest.Header('accept'), ARequest.Header('content-type'))
      or not ErrorPage(500, Full, ARequest, AResponse) then
      SendError(ARequest, AResponse, 500, '500 Errore nella pagina', '');
  end;
end;

{ Un'intestazione che il server mette da sé: non se la risposta la porta già (l'ha scelta una
  pagina o un controller), né se il valore è vuoto (il sito l'ha spenta). }
{ Un file compresso una volta resta in memoria finché non cambia (la chiave porta il suo
  validatore, cioè dimensione e data): i più recenti, pochi e non grandi. }
function TPspHandler.CompressedFile(const Key, Body: string): string;
var
  Index: Int;
begin
  Result := '';
  FZipLock.Lock();
  try
    for Index := 0 to FZipKeys.Count - 1 do
      if FZipKeys[Index] = Key then
        Result := FZipBodies[Index];
  finally
    FZipLock.Unlock();
  end;
  if Result <> '' then
    Exit;
  Result := GzipCompress(Body, PspCompressLevel);
  if Length(Body) > PspCompressedFileMaxBytes then
    Exit;
  FZipLock.Lock();
  try
    if FZipKeys.Count >= PspCompressedFilesKept then
    begin
      FZipKeys.Delete(0);
      FZipBodies.Delete(0);
    end;
    FZipKeys.Add(Key);
    FZipBodies.Add(Result);
  finally
    FZipLock.Unlock();
  end;
end;

{ --compress: il corpo di una risposta 200 di testo, oltre un kilobyte, parte compresso per chi lo
  accetta. Vary dice alle cache che la risposta dipende da Accept-Encoding; il validatore di un
  file diventa debole, perché i byte non sono più quelli del file. }
procedure TPspHandler.CompressBody(Request: TPspHttpRequest; Response: TPspHttpResponse);
var
  Zipped, Tag: string;
  Index: Int;
begin
  if (Response.Status <> 200) or (Length(Response.Body) < PspCompressMinBytes)
    or not PspCompressibleType(Response.ContentType) or (Response.Headers.First('Content-Encoding') <> '') then
    Exit;
  Response.AddHeader('Vary', 'Accept-Encoding');
  if not PspAcceptsGzip(Request.Header('accept-encoding')) then
    Exit;
  Tag := Response.Headers.First('ETag');
  if (Tag <> '') and (Tag[0] = 34) then
    Zipped := CompressedFile(Tag + ' ' + Request.Path, Response.Body)
  else
    Zipped := GzipCompress(Response.Body, PspCompressLevel);
  if Length(Zipped) >= Length(Response.Body) then
    Exit;
  Response.Body := Zipped;
  Response.AddHeader('Content-Encoding', 'gzip');
  for Index := 0 to Response.Headers.Names.Count - 1 do
    if (LowerCase(Response.Headers.Names[Index]) = 'etag') and (Response.Headers.Values[Index] <> '')
      and (Response.Headers.Values[Index][0] = 34) then
      Response.Headers.Values[Index] := 'W/' + Response.Headers.Values[Index];
end;

procedure TPspHandler.Handle(Request: TPspHttpRequest; Response: TPspHttpResponse);
var
  Started: Int64;
  Problem: string;
  Security: TPspSecurityRule;
begin
  Started := InstantNow().ToUnixMillis();
  Problem := '';
  CleanHeaders(Request);
  { l'identificativo della richiesta: quello di chi sta davanti (un proxy), se ne manda uno, o
    uno nuovo; torna nella risposta e sta in ogni riga dei registri che la riguarda }
  Request.RequestId := PspRequestId(Request.Header('x-request-id'));
  Serve(Request, Response, Problem);
  { le intestazioni di sicurezza (<security> nel file del sito, o le predefinite): su ogni risposta,
    anche un file, un errore o un rimando }
  Security := PspBeans().FindSecurity(Request.Path);
  AddUnlessGiven(Response, 'X-Frame-Options', Security.Frame);
  AddUnlessGiven(Response, 'Referrer-Policy', Security.Referrer);
  AddUnlessGiven(Response, 'Cross-Origin-Opener-Policy', Security.Opener);
  AddUnlessGiven(Response, 'Content-Security-Policy', Security.Csp);
  AddUnlessGiven(Response, 'Content-Security-Policy-Report-Only', Security.CspReportOnly);
  { HSTS: solo a chi è arrivato in HTTPS, e questo lo sa dire solo un proxy fidato }
  if FTrustProxy and (LowerCase(Request.Header('x-forwarded-proto')) = 'https') then
    AddUnlessGiven(Response, 'Strict-Transport-Security', PspBeans().Hsts());
  if FCompress then
    CompressBody(Request, Response);
  Response.AddHeader('X-Request-Id', Request.RequestId);
  LogLine(Request, Response.Status, InstantNow().ToUnixMillis() - Started, Problem);
end;

procedure TPspHandler.Serve(Request: TPspHttpRequest; Response: TPspHttpResponse; out Problem: string);
var
  Cors: TPspCorsRule;
  Full, Mime, Target, Allowed, ETag, Modified, Fault: string;
  Kind: TPspPathKind;
  Unchanged: Boolean;
  Params: TPspPairs;
  Controller: TPspControllerEntry;
begin
  Problem := '';
  Response.AddHeader('X-Content-Type-Options', 'nosniff');
  Fault := TextFault(Request);
  { CORS (<cors> nel file del sito): a un'origine ammessa si dice che può leggere la risposta, e alla
    domanda che il browser fa prima (OPTIONS) si risponde qui, senza arrivare a pagine e controller }
  if Request.Header('origin') <> '' then
  begin
    Cors := PspBeans().FindCors(Request.Path);
    if (Cors <> nil) and Cors.Allows(Request.Header('origin')) then
    begin
      if Cors.Any then
        Response.AddHeader('Access-Control-Allow-Origin', '*')
      else
      begin
        Response.AddHeader('Access-Control-Allow-Origin', Request.Header('origin'));
        Response.AddHeader('Vary', 'Origin');
      end;
      if (Request.Method = 'OPTIONS') and (Request.Header('access-control-request-method') <> '') then
      begin
        Response.AddHeader('Access-Control-Allow-Methods', Cors.Methods);
        Response.AddHeader('Access-Control-Allow-Headers', Cors.Headers);
        Response.AddHeader('Access-Control-Max-Age', IntToStr(Cors.MaxAge));
        Response.SetText(204, 'text/plain; charset=utf-8', '');
        Exit;
      end;
    end;
  end;
  { testo che non è UTF-8, o col carattere zero: si ferma qui, prima di file, pagine, controller e basi }
  if Fault <> '' then
  begin
    SendError(Request, Response, 400, '400 Richiesta non valida', Fault);
    Exit;
  end;
  { un modulo con file dev'essere intero: senza confine o senza la riga di chiusura è una richiesta
    sbagliata, non un modulo vuoto }
  if (Request.Body <> '') and PspIsMultipart(Request.Header('content-type'))
    and not PspMultipartIsComplete(Request.Header('content-type'), Request.Body) then
  begin
    SendError(Request, Response, 400, '400 Richiesta non valida', '');
    Exit;
  end;
  Kind := PspResolve(FRoot, Request.Path, Full, Mime);
  { un file o una pagina della radice sotto una regola <protect>: prima le regole }
  if ((Kind = pkStatic) or (Kind = pkPage)) and not GateAllows(Full, Request, Response, Problem) then
    Exit;
  if Kind = pkStatic then
  begin
    { un file si legge soltanto; una pagina riceve ogni metodo e decide lei (REQUEST_METHOD) }
    if (Request.Method <> 'GET') and (Request.Method <> 'HEAD') then
    begin
      Response.AddHeader('Allow', 'GET, HEAD');
      SendError(Request, Response, 405, '405 Metodo non ammesso', '');
    end
    else
    begin
      { chi ha già la copia giusta riceve un 304 senza corpo. Senza una durata dichiarata dal sito
        (<cache>, o la versione nell'indirizzo) la copia si può tenere ma va richiesta ogni volta
        (no-cache): altrimenti il browser deciderebbe da sé per quanto fidarsene }
      if FileValidators(Full, Request, ETag, Modified, Unchanged) and Unchanged then
        Response.SetText(304, '', '')
      else
        Response.SetText(200, Mime, PspReadFile(Full));
      AddUnlessGiven(Response, 'ETag', ETag);
      AddUnlessGiven(Response, 'Last-Modified', Modified);
      AddUnlessGiven(Response, 'Cache-Control', FileCacheControl(Request, ETag, True));
    end;
  end
  else if Kind = pkPage then
    ServePage(Full, Request, Response, nil, nil, Problem)
  else
  begin
    { nessun file a quell'indirizzo: forse è un indirizzo con parametri (Server.Route) }
    { nessun file a quell'indirizzo: un controller del programma, poi gli indirizzi di global.psp }
    Params := TPspPairs.Create();
    Controller := FEngine.FindController(Request.Method, Request.RawPath, Params, Allowed);
    if Controller <> nil then
      ServePage('', Request, Response, Params, Controller, Problem)
    else if Allowed <> '' then
    begin
      { l'indirizzo ha azioni, ma non per questo metodo: la classe degli errori del sito, se c'è }
      Controller := FEngine.Dispatcher.NotAllowedEntry(Allowed);
      if Controller <> nil then
        ServePage('', Request, Response, nil, Controller, Problem)
      else
      begin
        Response.AddHeader('Allow', Allowed);
        SendError(Request, Response, 405, '405 Metodo non ammesso', '');
      end;
    end
    else if FEngine.MatchRoute(Request.RawPath, Target, Params) and (PspResolve(FRoot, Target, Full, Mime) = pkPage) then
    begin
      { un indirizzo di global.psp porta a una pagina della radice: le regole valgono anche per lei }
      if GateAllows(Full, Request, Response, Problem) then
        ServePage(Full, Request, Response, Params, nil, Problem);
    end
    else
    begin
      { nulla a quell'indirizzo: la classe degli errori del sito, se c'è, con i suoi intercettori }
      Controller := FEngine.Dispatcher.MissingEntry();
      if Controller <> nil then
        ServePage('', Request, Response, nil, Controller, Problem)
      else if PspWantsJson(Request.Header('accept'), Request.Header('content-type'))
        or not ErrorPage(404, '', Request, Response) then
        SendError(Request, Response, 404, '404 Pagina non trovata', Request.RawPath);
    end;
  end;
end;

end.