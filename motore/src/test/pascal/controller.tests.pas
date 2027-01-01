{ Controller, intercettori e viste (pspbean, pspengine) e gli aiuti pspform, psptable, pspdao,
  pspjson. I controller di prova sono in testcontrollers.pas e si registrano qui, all'avvio del
  programma di prova. Tabella e modulo devono dare lo stesso testo della versione per Free Pascal,
  che sta in tests/riferimento/tabella-modulo.txt. }
unit Controller.Tests;

interface

uses
  blaise.testing, SysUtils, StrUtils, Streams, IO.Files, Generics.Collections, psppaths, pspscript, pspengine,
  psptranslate, psphttp, pspmultipart, pspupload, pspbean, pspdispatch, pspform, psptable, pspjson, pspjsonbody, pspproblem, pspcontext, pspstdbeans, pspdb, pspstatus, pspmetrics, pspjobs, pspjobqueue, pspmail, pspratelimit, testbeans,
  testbeansgen, testcontrollers, testactionsgen, pspbeangen, pspauth, psptotp, DateUtils;

type
  TControllerTests = class(TTestCase)
  private
    FBase, FRoot, FViews: string;
    FEngine: TPspEngine;
    FResponse: TPspPageResponse;
    { i cookie del visitatore, da una richiesta all'altra }
    FCookies: TPspPairs;
    { se non è nil, il file caricato con la prossima richiesta }
    FUpload: TPspUpload;
    { l'intestazione Accept delle richieste che seguono, se non è vuota }
    FAccept, FIfNoneMatch: string;
    { il token dell'intestazione Authorization delle richieste che seguono, se non è vuoto }
    FBearer: string;
    { un registro a parte, per provare ciò che si rifiuta registrando }
    FRegistry: TPspBeanRegistry;
    procedure Save(const FileName, Text: string);
    function Ask(const Method, Path, Query, Form: string): string;
    function Get(const Path, Query: string): string;
    function ErrorOf(const Path, Query: string): string;
    function HeaderOf(const Name: string): string;
    function Reference: string;
    function MainFile(const Name: string): string;
    function Refused(const Method, Pattern, TypeName, Action: string): string;
    function Missing(const Method, Path, Query: string): string;
    function Central(Entry: TPspControllerEntry; const Method, Path, Query: string): string;
    function ContextProblem(const Xml: string): string;
    function RawContextProblem(const Text: string): string;
    function JobRows: Int;
    function QueueCount(const Base: string; State: Int): Int;
    function EnqueueProblem(Registry: TPspBeanRegistry; const Base, Job, Payload: string; Delay: Int): string;
    procedure QueueOnOneBase(const Base: string);
    function LetterWith(const Mark: string): string;
  protected
    procedure SetUp; override;
    procedure TearDown; override;
  published
    procedure AddressesOfControllers;
    procedure ControllerThenView;
    procedure AnswersWithoutAView;
    procedure MethodsAndToken;
    procedure ErrorsOfControllersAndViews;
    procedure Interceptors;
    procedure TheDispatcherCanBeReplaced;
    procedure ActionsOfAController;
    procedure ArgumentsOfAnAction;
    procedure ActionsAreRegisteredByName;
    procedure ErrorsAndNotFoundInOnePlace;
    procedure TheActionBindingIsCurrent;
    procedure TheSiteFileFillsControllers;
    procedure DeclaredTransactions;
    procedure DeclaredTransactionsOnTheServers;
    procedure JsonBodiesFillActions;
    procedure ApiAnswersAndProblems;
    procedure NestedJsonInAndOut;
    procedure ApiAddressesAndCors;
    procedure SecurityHeadersByAddress;
    procedure VersionOfAResponse;
    procedure HealthAndReadiness;
    procedure MeasuresForWhoWatches;
    procedure JobsOnASchedule;
    procedure JobsInAQueue;
    procedure TheSiteFileIsChecked;
    procedure MigrationsInTheSiteFile;
    procedure MigrationsForEachDriver;
    procedure FlashAndSession;
    procedure WhoIsLoggedIn;
    procedure ProtectedAddresses;
    procedure TokensForApis;
    procedure ValuesThatWorkOnce;
    procedure SecondFactorAfterThePassword;
    procedure EnteringFromAnotherProvider;
    procedure FormsSentOnce;
    procedure ToolsOfTheController;
    procedure TableAndFormLikeFreePascal;
    procedure FormInAView;
    procedure DaoAndJson;
    procedure TheStandardBindingIsCurrent;
  end;

implementation

procedure TControllerTests.Save(const FileName, Text: string);
var
  Output: TFileOutputStream;
begin
  ForceDirectories(ExtractFileDir(FileName));
  Output := TFileOutputStream.Create(FileName);
  if Text <> '' then
    Output.Write(Pointer(Text), Length(Text));
  Output.Close();
end;

procedure TControllerTests.SetUp;
begin
  FBase := ExcludeTrailingPathDelimiter(GetTempDir()) + '/pspctl-' + IntToStr(GetProcessID());
  ForceDirectories(FBase + '/root');
  ForceDirectories(FBase + '/viste/parti');
  FRoot := PspRealPath(FBase + '/root');
  FViews := PspRealPath(FBase + '/viste');
  Save(FViews + '/before.psp', '<%! function Riquadro(const Testo: string): string; begin Result := ''['' + Testo + '']''; end; %>');
  Save(FViews + '/parti/testa.inc', 'testa:');
  Save(FViews + '/mostra.psp', '<!--#include file="parti/testa.inc"--><%= Riquadro(ArticoloDiProva.Nome) %> <%= Session[''visto''] %>');
  Save(FViews + '/sotto/dentro.psp', 'dentro');
  Save(FViews + '/rotta.psp', 'riga uno' + #10 + '<% Write(StrToInt(''abc'')); %>');
  Save(FViews + '/blocco.psp', '<%= ModuloDiProva.ErrorBox %><%= ModuloDiProva.Input(''nome'') %><%= ModuloDiProva.Checkbox(''attivo'') %>');
  Save(FViews + '/modulo.psp', '<%= ModuloDiProva.ErrorCount %>|<%= Server.HTMLEncode(ModuloDiProva.Value(''nome'')) %>|<%= Server.HTMLEncode(ModuloDiProva.Error(''vuoto'')) %>|<%= ModuloDiProva.Error(''nome'') %>');
  Save(FViews + '/tabella.psp', '<%= TabellaDiProva.RowCount %> di <%= TabellaDiProva.Total %>, pagina <%= TabellaDiProva.Page %> di <%= TabellaDiProva.Pages %>: <%= TabellaDiProva.Cell(0, ''nome'') %><% TabellaDiProva.EmptyText := ''vuota''; %><%= Length(TabellaDiProva.Pager) > 0 %>');
  Save(FRoot + '/vista-radice.psp', 'radice: <%= ArticoloDiProva.Nome %>');
  FEngine := TPspEngine.Create(FRoot);
  FEngine.ViewRoot := FViews;
  FEngine.Databases.Add('prova', FBase + '/prova.sqlite');
  FResponse := nil;
  FUpload := nil;
  FCookies := TPspPairs.Create();
end;

procedure TControllerTests.TearDown;
begin
  DeleteTree(FBase);
end;

{ Come fa il server: il controller dell'indirizzo, i suoi parametri fra quelli della richiesta. }
{ Un indirizzo dichiarato API nel file del sito: niente token dei moduli, il token Bearer lo
  controlla l'intercettore del sito, gli errori sono sempre JSON, un corpo da modulo è rifiutato.
  E le regole CORS dello stesso file. }
procedure TControllerTests.ApiAddressesAndCors;
var
  Rule: TPspCorsRule;
begin
  FAccept := '';
  FBearer := '';
  AssertEquals('{"status":401,"title":"Unauthorized","detail":"serve un token"}', Ask('POST', '/api/cose', '', '{"prodotto": 3, "quanti": 2}'));
  AssertEquals(401, FResponse.StatusCode);
  AssertEquals('WWW-Authenticate: Bearer', FResponse.HeaderNames[0] + ': ' + FResponse.HeaderValues[0]);
  FBearer := 'chiave-sbagliata';
  Ask('GET', '/api/stato', '', '');
  AssertEquals(401, FResponse.StatusCode);
  FBearer := 'chiave-di-prova';
  AssertEquals('{"ok":true}', Get('/api/stato', ''));
  { senza token dei moduli: basta il Bearer }
  AssertEquals('{"Prodotto":3,"Quanti":2}', Ask('POST', '/api/cose', '', '{"prodotto": 3, "quanti": 2}'));
  AssertEquals(201, FResponse.StatusCode);
  { ciò che un modulo di un altro sito potrebbe inviare: no }
  AssertEquals('{"status":415,"title":"Unsupported Media Type","detail":"Questo indirizzo accetta JSON (Content-Type: application/json), non i campi di un modulo."}', Ask('POST', '/api/cose', '', 'prodotto=3&quanti=2'));
  AssertEquals(415, FResponse.StatusCode);
  { gli errori sono JSON anche per chi chiede altro }
  FAccept := 'text/html';
  AssertEquals('{"status":400,"title":"Bad Request","detail":"Richiesta non valida: il parametro «Prodotto» non è un numero intero."}', Ask('POST', '/api/cose', '', '{"prodotto": "tre"}'));
  FAccept := '';
  FBearer := '';
  { CORS: la regola copre /api e ciò che sta sotto, per le origini scritte }
  Rule := PspBeans().FindCors('/api/cose');
  AssertTrue(Rule <> nil);
  AssertTrue(Rule.Allows('https://app.example.it') and Rule.Allows('https://altra.example.it')
    and not Rule.Allows('https://cattivo.example.it') and not Rule.Allows('https://app.example.it.cattivo.it'));
  AssertEquals(60, Rule.MaxAge);
  AssertEquals('GET, POST, PUT, PATCH, DELETE|Authorization, Content-Type', Rule.Methods + '|' + Rule.Headers);
  AssertTrue((PspBeans().FindCors('/api') = Rule) and (PspBeans().FindCors('/apina') = nil) and (PspBeans().FindCors('/') = nil));
  { ciò che il file rifiuta }
  AssertEquals('sito.xml: <controller path="/x" class="TCtlTutto" api="forse">: api è true oppure false, non «forse»', ContextProblem('<controller path="/x" class="TCtlTutto" api="forse"/>'));
  AssertEquals('sito.xml: <cors path="/api">: manca l''attributo «origin»', ContextProblem('<cors path="/api"/>'));
  AssertEquals('sito.xml: <cors path="/api" origin="app.example.it">: PspBeans.AddCors: un''origine è «*» oppure schema e nome, senza barra in fondo (https://app.example.it): app.example.it', ContextProblem('<cors path="/api" origin="app.example.it"/>'));
  AssertEquals('sito.xml: <cors path="/api" origin="https://app.example.it/">: PspBeans.AddCors: un''origine è «*» oppure schema e nome, senza barra in fondo (https://app.example.it): https://app.example.it/', ContextProblem('<cors path="/api" origin="https://app.example.it/"/>'));
  AssertEquals('sito.xml: <cors path="api" origin="*">: PspBeans.AddCors: l''indirizzo comincia con «/»: api', ContextProblem('<cors path="api" origin="*"/>'));
  AssertEquals('sito.xml: <cors path="/api" origin="*" max-age="presto">: max-age è un numero di secondi, non «presto»', ContextProblem('<cors path="/api" origin="*" max-age="presto"/>'));
  AssertEquals('', ContextProblem('<cors path="/" origin="*" methods="GET" headers="X-Chiave" max-age="0"/>'
    + '<action method="GET" path="/azioni" class="TCtlAzioni" action="Elenco" api="true"/>'));
end;

{ Ciò che la porta dello stato di salute risponde: stato e corpo. }
function StatusAnswer(Handler: TPspStatusHandler; const Method, Path: string): string;
var
  Request: TPspHttpRequest;
  Response: TPspHttpResponse;
begin
  Request := TPspHttpRequest.Create();
  Request.Method := Method;
  Request.Path := Path;
  Response := TPspHttpResponse.Create();
  Handler.Handle(Request, Response);
  Result := IntToStr(Response.Status) + ' ' + Response.Body;
end;

{ Lo stato di salute (pspstatus): /live dice che il programma risponde, /ready fa i controlli (le
  basi, quelli del sito) e risponde 503 se uno non passa, dicendo quale. }
procedure TControllerTests.HealthAndReadiness;
const
  ServerOk = '{"name":"server","status":"ok"}';
var
  Registry: TPspBeanRegistry;
  Databases: TPspDbRegistry;
  Handler: TPspStatusHandler;
  Answer, Start: string;
begin
  Handler := TPspStatusHandler.Create(nil, nil, nil);
  AssertEquals('200 {"status":"ok"}', StatusAnswer(Handler, 'GET', '/live'));
  AssertEquals('200 {"status":"ok"}', StatusAnswer(Handler, 'HEAD', '/live'));
  AssertEquals('200 {"status":"ok","checks":[' + ServerOk + ']}', StatusAnswer(Handler, 'GET', '/ready'));
  AssertEquals('405 405 Method Not Allowed', StatusAnswer(Handler, 'POST', '/ready'));
  AssertEquals('404 404 Not Found', StatusAnswer(Handler, 'GET', '/'));
  AssertEquals('404 404 Not Found', StatusAnswer(Handler, 'GET', '/ready/'));
  { le basi: una che risponde, poi una la cui cartella non c'è }
  Databases := TPspDbRegistry.Create();
  Databases.Add('main', FBase + '/salute.sqlite');
  Handler := TPspStatusHandler.Create(Databases, nil, nil);
  AssertEquals('200 {"status":"ok","checks":[' + ServerOk + ',{"name":"db:main","status":"ok"}]}', StatusAnswer(Handler, 'GET', '/ready'));
  Databases.Add('lost', FBase + '/non-esiste/salute.sqlite');
  { l'esito è tenuto da parte per qualche secondo: la base nuova non si vede subito }
  AssertEquals('200 {"status":"ok","checks":[' + ServerOk + ',{"name":"db:main","status":"ok"}]}', StatusAnswer(Handler, 'GET', '/ready'));
  Handler.CacheMs := 0;
  Answer := StatusAnswer(Handler, 'GET', '/ready');
  Start := '503 {"status":"fail","checks":[' + ServerOk + ',{"name":"db:main","status":"ok"},{"name":"db:lost","status":"fail","problem":"';
  AssertEquals(Start, Copy(Answer, 0, Length(Start)));
  { i controlli del sito: oggetti dichiarati nel file, col loro id; uno che cade non passa }
  Registry := TPspBeanRegistry.Create();
  Registry.ProvideWiring(PspBeans().FindWiring('THealthProbe'));
  PspLoadContextText(Registry, '<beans><bean id="disk" class="THealthProbe" scope="singleton"/>'
    + '<bean id="queue" class="THealthProbe" scope="singleton"><property name="Problem" value="coda piena"/></bean>'
    + '<bean id="fallen" class="THealthProbe" scope="singleton"><property name="Problem" value="boom"/></bean></beans>', 'sito.xml');
  Registry.ResolveBeans();
  AssertEquals(3, Registry.HealthCheckCount());
  Handler := TPspStatusHandler.Create(nil, nil, Registry);
  AssertEquals('503 {"status":"fail","checks":[' + ServerOk + ',{"name":"disk","status":"ok"},'
    + '{"name":"queue","status":"fail","problem":"coda piena"},{"name":"fallen","status":"fail","problem":"il controllo è caduto"}]}',
    StatusAnswer(Handler, 'GET', '/ready'));
  AssertEquals('sito.xml: <bean id="disk" class="THealthProbe">: THealthProbe è un controllo dello stato di salute: vive fuori dalle richieste, va dichiarato con scope="singleton"',
    ContextProblem('<bean id="disk" class="THealthProbe"/>'));
end;

{ I lavori in sottofondo (pspjobs): quando tocca a ognuno, un giro con un DAO suo, un giro che
  fallisce, e ciò che il file del sito rifiuta. L'ora la dà il test. }
procedure TControllerTests.JobsOnASchedule;
const
  { 2026-01-01 00:00:00 UTC }
  Midnight = 1767225600000;
  Minute = 60000;
  NotAJobText = ': un lavoro in sottofondo gira fuori dalle richieste, non ha sessione, modulo né risposta';
var
  Registry: TPspBeanRegistry;
  Runner: TPspJobRunner;
  Entry: TPspJobEntry;
begin
  Entry := TPspJobEntry.Create();
  Entry.EverySeconds := 90;
  Entry.AtMinute := -1;
  AssertEquals(IntToStr(Midnight + 90000), IntToStr(PspJobNextDue(Entry, Midnight, 0)));
  { il primo giro dopo l'avvio: dopo un intervallo, ma al più dopo un minuto (uno da «ogni sei ore»
    in un programma che riparte spesso deve girare lo stesso) }
  AssertEquals(IntToStr(Midnight + 60000), IntToStr(PspJobFirstDue(Entry, Midnight, 0)));
  Entry.EverySeconds := 21600;
  AssertEquals(IntToStr(Midnight + 60000), IntToStr(PspJobFirstDue(Entry, Midnight, 0)));
  AssertEquals(IntToStr(Midnight + 21600000), IntToStr(PspJobNextDue(Entry, Midnight, 0)));
  Entry.EverySeconds := 10;
  AssertEquals(IntToStr(Midnight + 10000), IntToStr(PspJobFirstDue(Entry, Midnight, 0)));
  { alle 03:30: fra tre ore e mezza; alle 03:30 in punto tocca domani }
  Entry.EverySeconds := 0;
  Entry.AtMinute := 210;
  AssertEquals(IntToStr(Midnight + 210 * Minute), IntToStr(PspJobNextDue(Entry, Midnight, 0)));
  AssertEquals(IntToStr(Midnight + 210 * Minute + 86400000), IntToStr(PspJobNextDue(Entry, Midnight + 210 * Minute, 0)));
  { l'ora è quella della macchina: un'ora avanti rispetto a UTC, poi cinque indietro }
  AssertEquals(IntToStr(Midnight + 150 * Minute), IntToStr(PspJobNextDue(Entry, Midnight, 3600)));
  AssertEquals(IntToStr(Midnight + 510 * Minute), IntToStr(PspJobNextDue(Entry, Midnight, -18000)));
  Registry := TPspBeanRegistry.Create();
  Registry.ProvideWiring(PspBeans().FindWiring('TJobProbe'));
  Registry.ProvideWiring(PspBeans().FindWiring('TDaoProva'));
  PspLoadContextText(Registry, '<beans><bean id="dao" class="TDaoProva"/>'
    + '<job id="writer" class="TJobProbe" every="10s"><property name="Dao" ref="dao"/></job>'
    + '<job id="broken" class="TJobProbe" every="1m" autowire="byType"><property name="Mode" value="broken"/></job>'
    + '<job id="lost" class="TJobProbe" at="03:30" autowire="byType"><property name="Mode" value="session"/></job></beans>', 'sito.xml');
  Registry.ResolveBeans();
  AssertEquals(3, Registry.JobCount());
  Runner := TPspJobRunner.Create(FEngine, Registry);
  AssertEquals(3, Runner.Count());
  { finché non parte nessuno gira; poi il primo giro è dopo un intervallo (qui più corto di un minuto) }
  AssertFalse(Runner.RunDue(Midnight + 86400000, 0));
  Runner.Start(Midnight, 0);
  AssertFalse(Runner.RunDue(Midnight + 9999, 0));
  AssertTrue(Runner.RunDue(Midnight + 10000, 0));
  AssertEquals('1', IntToStr(Runner.Runs('writer')));
  AssertEquals('', Runner.LastProblem('writer'));
  AssertEquals(1, JobRows());
  AssertFalse(Runner.RunDue(Midnight + 19999, 0));
  AssertTrue(Runner.RunDue(Midnight + 20000, 0));
  AssertEquals(2, JobRows());
  { a un minuto tocca a due: prima a chi aspetta da più tempo; quello che cade non lascia la sua
    riga (la transazione aperta è annullata) e il suo motivo resta }
  AssertTrue(Runner.RunDue(Midnight + Minute, 0));
  AssertEquals(3, JobRows());
  AssertEquals('0', IntToStr(Runner.Runs('broken')));
  AssertTrue(Runner.RunDue(Midnight + Minute, 0));
  AssertFalse(Runner.RunDue(Midnight + Minute, 0));
  AssertEquals(3, JobRows());
  AssertEquals('1', IntToStr(Runner.Runs('broken')));
  AssertEquals('1', IntToStr(Runner.Failures('broken')));
  AssertEquals('giro rotto', Runner.LastProblem('broken'));
  AssertEquals('0', IntToStr(Runner.Failures('writer')));
  { dopo dieci minuti senza giri non se ne recuperano cinquanta: uno per lavoro }
  AssertTrue(Runner.RunDue(Midnight + 10 * Minute, 0));
  AssertTrue(Runner.RunDue(Midnight + 10 * Minute, 0));
  AssertFalse(Runner.RunDue(Midnight + 10 * Minute, 0));
  AssertEquals('4', IntToStr(Runner.Runs('writer')));
  AssertEquals('2', IntToStr(Runner.Runs('broken')));
  { quello a orario, alle 03:30; chiede la sessione, che fuori dalle richieste non c'è }
  AssertEquals('0', IntToStr(Runner.Runs('lost')));
  AssertEquals(IntToStr(Midnight + 210 * Minute), IntToStr(Runner.NextDue('lost')));
  while Runner.RunDue(Midnight + 210 * Minute, 0) do
  begin
  end;
  AssertEquals('1', IntToStr(Runner.Runs('lost')));
  AssertEquals('GetSession' + NotAJobText, Runner.LastProblem('lost'));
  AssertEquals(IntToStr(Midnight + 210 * Minute + 86400000), IntToStr(Runner.NextDue('lost')));
  AssertEquals(0, Runner.Busy());
  AssertEquals('-1', IntToStr(Runner.Runs('nessuno')));
  { ciò che il file del sito rifiuta }
  AssertEquals('sito.xml: <job id="a" class="TJobProbe">: ci vuole every (ogni quanto: 10m), at (a che ora: 03:30) oppure queue="true" (quando qualcuno lo chiede), uno dei tre',
    ContextProblem('<job id="a" class="TJobProbe"/>'));
  AssertEquals('sito.xml: <job id="a" class="TJobProbe" every="10m" at="03:30">: ci vuole every (ogni quanto: 10m), at (a che ora: 03:30) oppure queue="true" (quando qualcuno lo chiede), uno dei tre',
    ContextProblem('<job id="a" class="TJobProbe" every="10m" at="03:30"/>'));
  AssertEquals('sito.xml: <job id="a" class="TJobProbe" every="10x">: every è un numero con la sua unità (30s, 10m, 6h, 1d), da un secondo a trenta giorni, non «10x»',
    ContextProblem('<job id="a" class="TJobProbe" every="10x"/>'));
  AssertEquals('sito.xml: <job id="a" class="TJobProbe" every="0s">: every è un numero con la sua unità (30s, 10m, 6h, 1d), da un secondo a trenta giorni, non «0s»',
    ContextProblem('<job id="a" class="TJobProbe" every="0s"/>'));
  AssertEquals('sito.xml: <job id="a" class="TJobProbe" every="31d">: every è un numero con la sua unità (30s, 10m, 6h, 1d), da un secondo a trenta giorni, non «31d»',
    ContextProblem('<job id="a" class="TJobProbe" every="31d"/>'));
  AssertEquals('sito.xml: <job id="a" class="TJobProbe" at="24:00">: at è un''ora del giorno scritta 03:30 (da 00:00 a 23:59), non «24:00»',
    ContextProblem('<job id="a" class="TJobProbe" at="24:00"/>'));
  AssertEquals('sito.xml: <job id="a" class="TJobProbe" at="3:30">: at è un''ora del giorno scritta 03:30 (da 00:00 a 23:59), non «3:30»',
    ContextProblem('<job id="a" class="TJobProbe" at="3:30"/>'));
  AssertEquals('sito.xml: <job id="a" class="TDaoProva" every="1h">: TDaoProva non è un lavoro in sottofondo: la classe deve derivare da TPspJob',
    ContextProblem('<job id="a" class="TDaoProva" every="1h"/>'));
  AssertEquals('sito.xml: <job class="TJobProbe" every="1h">: manca l''attributo «id»',
    ContextProblem('<job class="TJobProbe" every="1h"/>'));
  AssertEquals('sito.xml: <bean id="a" class="TJobProbe">: TJobProbe è un lavoro in sottofondo: si dichiara con <job id="…" class="…" every="…"/>, non con <bean>',
    ContextProblem('<bean id="a" class="TJobProbe"/>'));
  AssertEquals('sito.xml: <job id="a" class="TJobProbe" every="1h">: c''è già un oggetto con id «a»',
    ContextProblem('<bean id="a" class="TDaoProva"/><job id="a" class="TJobProbe" every="1h"/>'));
  AssertEquals('«a» (TJobProbe): la proprietà «Dao» (TDaoProva) resta vuota: serve <property name="Dao" ref="…"/> oppure autowire="byType"',
    ContextProblem('<job id="a" class="TJobProbe" every="1h"/>'));
  AssertEquals('', ContextProblem('<bean id="dao" class="TDaoProva"/><job id="a" class="TJobProbe" every="1h" autowire="byType"/>'));
end;

{ I lavori in coda (pspjobqueue, pspjobs): su SQLite sempre; con PSP_TEST_PG, PSP_TEST_MYSQL e
  PSP_TEST_MYSQL8 anche sui tre server (la base viene sporcata con la tabella psp_jobs, tolta alla fine). }
{ La lettera della cartella della posta che contiene Mark; '' se non c'è. }
function TControllerTests.LetterWith(const Mark: string): string;
var
  Letters: TList<TDirEntry>;
  LetterIndex: Int;
begin
  Result := '';
  Letters := ListDirectory(FBase + '/posta-coda');
  for LetterIndex := 0 to Letters.Count - 1 do
    if Pos(Mark, PspReadFile(FBase + '/posta-coda/' + Letters[LetterIndex].Name)) >= 0 then
      Result := PspReadFile(FBase + '/posta-coda/' + Letters[LetterIndex].Name);
end;

procedure TControllerTests.JobsInAQueue;
const
  Variables: array[0..2] of string = ('PSP_TEST_PG', 'PSP_TEST_MYSQL', 'PSP_TEST_MYSQL8');
var
  Index: Int;
  Session: TPspDbSession;
  OneText, Recipient, Subject, Body: string;
  Draft: TPspMailDraft;
begin
  { una lettera in un testo solo, e ripresa }
  Draft := TPspMailDraft.Create();
  Draft.SetHtml('<p>città: 5:x</p>');
  Draft.SetReplyTo('bottega@example.com');
  Draft.AddCc('uno@example.com');
  Draft.AddBcc('due@example.com');
  Draft.AddBcc('tre@example.com');
  OneText := PspMailPack('anna@example.com', 'Oggetto: con due punti', 'Riga uno' + #10 + '12:riga due', Draft);
  AssertTrue(PspMailUnpack(OneText, Recipient, Subject, Body, Draft));
  AssertEquals('anna@example.com|Oggetto: con due punti|Riga uno' + #10 + '12:riga due', Recipient + '|' + Subject + '|' + Body);
  AssertEquals(OneText, PspMailPack(Recipient, Subject, Body, Draft));
  AssertEquals('2:m116:anna@example.com1:a1:b0:0:1:01:0', PspMailPack('anna@example.com', 'a', 'b', nil));
  AssertFalse(PspMailUnpack('', Recipient, Subject, Body, Draft));
  AssertFalse(PspMailUnpack('non una lettera', Recipient, Subject, Body, Draft));
  AssertFalse(PspMailUnpack(Copy(OneText, 0, Length(OneText) - 3), Recipient, Subject, Body, Draft));
  AssertFalse(PspMailUnpack(OneText + '1:x', Recipient, Subject, Body, Draft));
  AssertFalse(PspMailUnpack('2:m116:anna@example.com1:a1:b0:0:1:11:x1:0', Recipient, Subject, Body, Draft));
  AssertEquals(30, PspJobBackoffSeconds(1));
  AssertEquals(60, PspJobBackoffSeconds(2));
  AssertEquals(1920, PspJobBackoffSeconds(7));
  AssertEquals(3600, PspJobBackoffSeconds(8));
  AssertEquals(3600, PspJobBackoffSeconds(20));
  { da un controller: Enqueue scrive la riga con la sessione dei dati della richiesta }
  Session := TPspDbSession.Create(FEngine.Databases);
  Session.Prepare('prova', PspJobTableSql);
  Session.Execute();
  Session.Finish();
  AssertEquals(0, QueueCount('prova', PspJobReady));
  Get('/iniettato', 'chi=ada&accoda=un+ordine');
  AssertEquals(1, QueueCount('prova', PspJobReady));
  { SendMailLater da un controller: senza posta è un errore di chi scrive, con la posta è una riga della coda }
  AssertEquals('TCtlIniettato: errore di esecuzione: Controller.MailHtml: posta non configurata (opzioni --mail e --mail-from del server)',
    ErrorOf('/iniettato', 'chi=ada&lettera=anna@example.com'));
  ForceDirectories(FBase + '/posta-coda');
  FEngine.Mailer.SetTarget('dir:' + FBase + '/posta-coda');
  FEngine.Mailer.From := 'negozio@example.org';
  Get('/iniettato', 'chi=ada&lettera=anna@example.com');
  AssertEquals(2, QueueCount('prova', PspJobReady));
  AssertEquals('', LetterWith('In coda dal controller'));
  Session := TPspDbSession.Create(FEngine.Databases);
  Session.Prepare('prova', 'select payload from psp_jobs where job = :job');
  Session.ParamText('job', PspMailJobName);
  AssertEquals('2:m116:anna@example.com22:In coda dal controller6:Grazie13:<p>Grazie</p>0:1:117:copia@example.com1:0', Session.Field('payload'));
  Session.Finish();
  AssertEquals('TCtlIniettato: errore di esecuzione: Controller.SendMailLater: indirizzo del destinatario non valido', ErrorOf('/iniettato', 'chi=ada&lettera=anna'));
  QueueOnOneBase('prova');
  for Index := 0 to 2 do
    if GetEnvironmentVariable(Variables[Index]) <> '' then
    begin
      FEngine.Databases.Add('coda' + IntToStr(Index), GetEnvironmentVariable(Variables[Index]));
      QueueOnOneBase('coda' + IntToStr(Index));
    end;
  { ciò che il file del sito rifiuta }
  AssertEquals('il lavoro «a» è in coda (queue="true"): serve <job-queue db="…"/>, la base di dati con la tabella psp_jobs',
    ContextProblem('<job id="a" class="TJobProbe" queue="true" autowire="byType"/><bean id="dao" class="TDaoProva"/>'));
  AssertEquals('sito.xml: <job-queue db="altra">: la coda dei lavori è una sola: c''è già quella nella base «prova»',
    ContextProblem('<job-queue db="prova"/><job-queue db="altra"/>'));
  AssertEquals('sito.xml: <job id="a" class="TJobProbe" queue="yes">: queue è true, oppure non si scrive',
    ContextProblem('<job id="a" class="TJobProbe" queue="yes"/>'));
  AssertEquals('sito.xml: <job id="a" class="TJobProbe" queue="true" attempts="0">: i tentativi di un lavoro in coda vanno da 1 a 20',
    ContextProblem('<job id="a" class="TJobProbe" queue="true" attempts="0"/>'));
  AssertEquals('sito.xml: <job id="a" class="TJobProbe" queue="true" attempts="21">: i tentativi di un lavoro in coda vanno da 1 a 20',
    ContextProblem('<job id="a" class="TJobProbe" queue="true" attempts="21"/>'));
  AssertEquals('sito.xml: <job id="a" class="TJobProbe" every="1h" attempts="3">: attempts vale per un lavoro in coda (queue="true"): uno a orario riparte al giro dopo',
    ContextProblem('<job id="a" class="TJobProbe" every="1h" attempts="3"/>'));
  AssertEquals('sito.xml: <job-queue db="no good">: db è il nome di una base di --db, non «no good»',
    ContextProblem('<job-queue db="no good"/>'));
  AssertEquals('sito.xml: <job id="a" class="TJobProbe" every="1h" queue="true">: ci vuole every (ogni quanto: 10m), at (a che ora: 03:30) oppure queue="true" (quando qualcuno lo chiede), uno dei tre',
    ContextProblem('<job id="a" class="TJobProbe" every="1h" queue="true"/>'));
end;

function TControllerTests.QueueCount(const Base: string; State: Int): Int;
var
  Session: TPspDbSession;
begin
  Session := TPspDbSession.Create(FEngine.Databases);
  Result := PspJobCount(Session, Base, State);
  Session.Finish();
end;

function TControllerTests.EnqueueProblem(Registry: TPspBeanRegistry; const Base, Job, Payload: string; Delay: Int): string;
var
  Session: TPspDbSession;
begin
  Result := '';
  Session := TPspDbSession.Create(FEngine.Databases);
  try
    PspEnqueueFor(Registry, Session, Job, Payload, Delay, 1767225600);
  except
    on E: Exception do
      Result := E.Message;
  end;
  Session.Finish();
end;

{ La coda nella base Base (il lavoro di prova scrive le sue righe sempre nella base «prova»). L'ora la dà il test. }
function YesNo(Value: Boolean): string;
begin
  if Value then
    Result := 'si'
  else
    Result := 'no';
end;

procedure TControllerTests.QueueOnOneBase(const Base: string);
const
  { 2026-01-01 00:00:00 UTC, in secondi e in millisecondi }
  Zero = 1767225600;
  ZeroMs = 1767225600000;
var
  Registry: TPspBeanRegistry;
  Runner: TPspJobRunner;
  Session: TPspDbSession;
  Id, Job, Payload, TooLong, Letter, Refusal: string;
  Attempt, Rows, Turns: Int;
  Other, Restarted: TPspJobRunner;
  Draft: TPspMailDraft;
  FailedRows, WaitingRows: TList<TPspQueuedJob>;
  Unreadable, Another: TPspQueuedJob;
  States: TList<TPspJobState>;
  Into: TPspMetricsText;
  Measures, Schedules: string;
  RowIndex, LetterRows: Int;
begin
  TooLong := 'aaaaaaaaaaaaaaaa';
  while Length(TooLong) <= PspJobMaxPayload do
    TooLong := TooLong + TooLong;
  Session := TPspDbSession.Create(FEngine.Databases);
  Session.Prepare(Base, 'drop table if exists psp_jobs');
  Session.Execute();
  Session.Prepare(Base, PspJobTableSql);
  Session.Execute();
  Session.Prepare(Base, PspJobIndexSql);
  Session.Execute();
  Session.Prepare(Base, 'drop table if exists psp_job_runs');
  Session.Execute();
  Session.Prepare(Base, PspJobRunsTableSql);
  Session.Execute();
  Session.Finish();
  Registry := TPspBeanRegistry.Create();
  Registry.ProvideWiring(PspBeans().FindWiring('TJobProbe'));
  Registry.ProvideWiring(PspBeans().FindWiring('TDaoProva'));
  PspLoadContextText(Registry, '<beans><job-queue db="' + Base + '"/><bean id="dao" class="TDaoProva"/>'
    + '<job id="mailer" class="TJobProbe" queue="true" attempts="3" autowire="byType"/>'
    + '<job id="tick" class="TJobProbe" every="10s" autowire="byType"/>'
    + '<job id="hourly" class="TJobProbe" every="1h" autowire="byType"/></beans>', 'sito.xml');
  Registry.ResolveBeans();
  Runner := TPspJobRunner.Create(FEngine, Registry);
  AssertFalse(Runner.RunQueued(ZeroMs));
  { un lavoro chiesto, fatto, e la riga sparisce }
  AssertEquals('', EnqueueProblem(Registry, Base, 'mailer', 'ciao', 0));
  AssertEquals(1, QueueCount(Base, PspJobReady));
  AssertTrue(Runner.RunQueued(ZeroMs + 10));
  Rows := JobRows();
  AssertEquals(0, QueueCount(Base, PspJobReady));
  AssertEquals('1', IntToStr(Runner.Runs('mailer')));
  AssertFalse(Runner.RunQueued(ZeroMs + 20));
  { uno che la prima volta fallisce: torna in coda, non prima di trenta secondi, e la seconda riesce }
  AssertEquals('', EnqueueProblem(Registry, Base, 'mailer', 'flaky', 0));
  AssertTrue(Runner.RunQueued(ZeroMs + 2000));
  AssertEquals('la prima volta non va', Runner.LastProblem('mailer'));
  AssertEquals(1, QueueCount(Base, PspJobReady));
  AssertEquals(Rows, JobRows());
  AssertFalse(Runner.RunQueued(ZeroMs + 4000));
  AssertFalse(Runner.RunQueued(ZeroMs + 29000));
  AssertTrue(Runner.RunQueued(ZeroMs + 33000));
  AssertEquals(Rows + 1, JobRows());
  AssertEquals(0, QueueCount(Base, PspJobReady));
  AssertEquals('1', IntToStr(Runner.Failures('mailer')));
  AssertEquals('', Runner.LastProblem('mailer'));
  { uno che fallisce sempre: tre tentativi (attempts), poi resta fra i falliti col motivo }
  AssertEquals('', EnqueueProblem(Registry, Base, 'mailer', 'broken', 0));
  AssertTrue(Runner.RunQueued(ZeroMs + 41000));
  AssertTrue(Runner.RunQueued(ZeroMs + 72000));
  AssertFalse(Runner.RunQueued(ZeroMs + 100000));
  AssertTrue(Runner.RunQueued(ZeroMs + 133000));
  AssertEquals(0, QueueCount(Base, PspJobReady));
  AssertEquals(1, QueueCount(Base, PspJobFailed));
  AssertFalse(Runner.RunQueued(ZeroMs + 200000));
  AssertEquals(Rows + 1, JobRows());
  Session := TPspDbSession.Create(FEngine.Databases);
  Session.Prepare(Base, 'select job, payload, attempts, last_error from psp_jobs where state = :failed');
  Session.ParamInteger('failed', PspJobFailed);
  AssertEquals('mailer broken 3 giro rotto', Session.Field('job') + ' ' + Session.Field('payload') + ' '
    + IntToStr(Session.FieldInt('attempts')) + ' ' + Session.Field('last_error'));
  Session.Finish();
  { uno chiesto per dopo }
  AssertEquals('', EnqueueProblem(Registry, Base, 'mailer', 'ciao', 600));
  AssertFalse(Runner.RunQueued(ZeroMs + 599000));
  AssertTrue(Runner.RunQueued(ZeroMs + 601000));
  AssertEquals(Rows + 2, JobRows());
  { una riga presa da un programma che poi muore: nessun altro la prende, finché non è passato il
    tempo dopo il quale si considera abbandonata; allora gira (per la seconda volta) }
  AssertEquals('', EnqueueProblem(Registry, Base, 'mailer', 'ciao', 0));
  Session := TPspDbSession.Create(FEngine.Databases);
  AssertTrue(PspJobClaim(Session, Base, Zero + 900, Id, Job, Payload, Attempt));
  AssertEquals('mailer ciao 1', Job + ' ' + Payload + ' ' + IntToStr(Attempt));
  AssertFalse(PspJobClaim(Session, Base, Zero + 900, Id, Job, Payload, Attempt));
  Session.Finish();
  AssertFalse(Runner.RunQueued(ZeroMs + 1199000));
  AssertTrue(Runner.RunQueued(ZeroMs + 1300000));
  AssertEquals(Rows + 3, JobRows());
  AssertEquals(0, QueueCount(Base, PspJobRunning));
  { una riga di un lavoro che il file non dichiara: fallita subito, senza riprovare }
  Session := TPspDbSession.Create(FEngine.Databases);
  PspJobEnqueue(Session, Base, 'ghost', '', Zero + 1400, Zero + 1400);
  Session.Finish();
  AssertTrue(Runner.RunQueued(ZeroMs + 1401000));
  AssertEquals(2, QueueCount(Base, PspJobFailed));
  AssertEquals(0, QueueCount(Base, PspJobReady));
  { un lavoro ne chiede un altro }
  AssertEquals('', EnqueueProblem(Registry, Base, 'mailer', 'again', 0));
  AssertTrue(Runner.RunQueued(ZeroMs + 1500000));
  AssertEquals(1, QueueCount(Base, PspJobReady));
  Session := TPspDbSession.Create(FEngine.Databases);
  Session.Prepare(Base, 'select payload from psp_jobs where state = :ready');
  Session.ParamInteger('ready', PspJobReady);
  AssertEquals('chiesto da un lavoro', Session.Field('payload'));
  Session.Finish();
  { chiesto dentro una transazione poi annullata: il lavoro non c'è }
  Session := TPspDbSession.Create(FEngine.Databases);
  Session.BeginTransaction(Base);
  PspEnqueueFor(Registry, Session, 'mailer', 'mai', 0, Zero + 1600);
  Session.Rollback(Base);
  Session.Finish();
  AssertEquals(1, QueueCount(Base, PspJobReady));
  { ciò che Enqueue rifiuta }
  AssertEquals('Enqueue: «tick» non è un lavoro in coda dichiarato nel file del sito (<job id="tick" class="…" queue="true"/>)',
    EnqueueProblem(Registry, Base, 'tick', '', 0));
  AssertEquals('Enqueue: «nessuno» non è un lavoro in coda dichiarato nel file del sito (<job id="nessuno" class="…" queue="true"/>)',
    EnqueueProblem(Registry, Base, 'nessuno', '', 0));
  AssertEquals('Enqueue: l''attesa va da 0 a 2592000 secondi', EnqueueProblem(Registry, Base, 'mailer', '', -1));
  AssertEquals('Enqueue: a un lavoro si danno al più 32 KB (un identificativo, non i dati interi)',
    EnqueueProblem(Registry, Base, 'mailer', TooLong, 0));
  { una lettera in coda (SendMailLater): parte da chi fa girare i lavori, con l'HTML e le copie }
  Draft := TPspMailDraft.Create();
  Draft.SetHtml('<p>Grazie dalla base ' + Base + '</p>');
  Draft.AddBcc('archivio@example.com');
  Session := TPspDbSession.Create(FEngine.Databases);
  PspMailEnqueue(Session, Base, 'SendMailLater', 'anna@example.com', 'Lettera in coda ' + Base, 'Grazie dell''ordine', Draft, Zero + 1700);
  Session.Finish();
  AssertEquals('', LetterWith('Subject: Lettera in coda ' + Base));
  AssertTrue(Runner.RunQueued(ZeroMs + 1701000));
  Letter := LetterWith('Subject: Lettera in coda ' + Base);
  AssertTrue(Pos('To: <anna@example.com>', Letter) >= 0);
  AssertTrue(Pos('Bcc: <archivio@example.com>', Letter) >= 0);
  AssertTrue(Pos('Content-Type: text/html', Letter) >= 0);
  AssertEquals(1, QueueCount(Base, PspJobReady));
  AssertEquals(2, QueueCount(Base, PspJobFailed));
  { una riga che non è una lettera: fallita subito }
  Session := TPspDbSession.Create(FEngine.Databases);
  PspJobEnqueue(Session, Base, PspMailJobName, 'non una lettera', Zero + 1800, Zero + 1800);
  Session.Finish();
  AssertTrue(Runner.RunQueued(ZeroMs + 1801000));
  AssertEquals(3, QueueCount(Base, PspJobFailed));
  { un lavoro spedisce (con l'HTML preparato) e mette in coda una lettera }
  AssertEquals('', EnqueueProblem(Registry, Base, 'mailer', 'direct', 0));
  AssertTrue(Runner.RunQueued(ZeroMs + 1900000));
  AssertEquals('', Runner.LastProblem('mailer'));
  AssertTrue(Pos('Content-Type: text/html', LetterWith('Subject: Dal lavoro, subito')) >= 0);
  AssertEquals('', EnqueueProblem(Registry, Base, 'mailer', 'letter', 0));
  AssertTrue(Runner.RunQueued(ZeroMs + 1910000));
  AssertEquals('', Runner.LastProblem('mailer'));
  AssertEquals(2, QueueCount(Base, PspJobReady));
  { ciò che una lettera in coda rifiuta }
  Session := TPspDbSession.Create(FEngine.Databases);
  Refusal := '';
  try
    PspMailEnqueue(Session, '', 'SendMailLater', 'anna@example.com', 'Oggetto', 'Testo', nil, Zero);
  except
    on E: Exception do
      Refusal := E.Message;
  end;
  AssertEquals('SendMailLater: ci vuole la coda dei lavori (<job-queue db="…"/> nel file del sito)', Refusal);
  Draft := TPspMailDraft.Create();
  Draft.Attach('nota.txt', '', 'ciao');
  try
    PspMailEnqueue(Session, Base, 'SendMailLater', 'anna@example.com', 'Oggetto', 'Testo', Draft, Zero);
  except
    on E: Exception do
      Refusal := E.Message;
  end;
  AssertEquals('SendMailLater: una lettera in coda non porta allegati (li spedisce SendMail, anche da un lavoro in coda)', Refusal);
  try
    PspMailEnqueue(Session, Base, 'SendMailLater', 'anna@example.com', 'Oggetto', TooLong, nil, Zero);
  except
    on E: Exception do
      Refusal := E.Message;
  end;
  AssertEquals('SendMailLater: una lettera in coda sta in 32 KB, con testo, HTML e copie', Refusal);
  Session.Finish();
  AssertEquals(2, QueueCount(Base, PspJobReady));
  { quelli a orario girano accanto a quelli in coda; con la coda l'ultimo giro sta nella base
    (psp_job_runs), e fra due programmi un giro lo fa uno solo }
  Other := TPspJobRunner.Create(FEngine, Registry);
  Runner.Start(ZeroMs, 0);
  Other.Start(ZeroMs, 0);
  AssertTrue(Runner.RunDue(ZeroMs + 10000, 0));
  AssertTrue(Other.RunDue(ZeroMs + 10000, 0));
  AssertEquals('1 0', IntToStr(Runner.Runs('tick')) + ' ' + IntToStr(Other.Runs('tick')));
  AssertTrue(Other.RunDue(ZeroMs + 20000, 0));
  AssertTrue(Runner.RunDue(ZeroMs + 20000, 0));
  AssertEquals('1 1', IntToStr(Runner.Runs('tick')) + ' ' + IntToStr(Other.Runs('tick')));
  AssertFalse(Runner.RunDue(ZeroMs + 20500, 0));
  { quello di ogni ora fa il primo giro entro un minuto dall'avvio; un programma riavviato dopo
    trova il giro già fatto, e riprende da lì invece di rifarlo }
  Turns := 0;
  while Runner.RunDue(ZeroMs + 60000, 0) and (Turns < 10) do
    Turns := Turns + 1;
  AssertEquals('1', IntToStr(Runner.Runs('hourly')));
  Restarted := TPspJobRunner.Create(FEngine, Registry);
  Restarted.Start(ZeroMs + 100000, 0);
  Turns := 0;
  while Restarted.RunDue(ZeroMs + 160000, 0) and (Turns < 10) do
    Turns := Turns + 1;
  AssertEquals('0', IntToStr(Restarted.Runs('hourly')));
  AssertEquals('3660000', IntToStr(Restarted.NextDue('hourly') - ZeroMs));
  Turns := 0;
  while Restarted.RunDue(ZeroMs + 3660000, 0) and (Turns < 10) do
    Turns := Turns + 1;
  AssertEquals('1', IntToStr(Restarted.Runs('hourly')));
  AssertEquals(0, Runner.Busy());
  { le misure: i giri per lavoro, e le righe della coda all'ultimo conto (tre fallite) }
  Into := TPspMetricsText.Create();
  PspWriteJobMetrics(Into, Runner);
  Measures := Into.Text();
  AssertEquals('si', YesNo(Pos('psp_jobs_running 0' + #10, Measures) >= 0));
  AssertEquals('si', YesNo(Pos('psp_job_runs_total{job="tick"} 2' + #10, Measures) >= 0));
  AssertEquals('si', YesNo(Pos('psp_job_runs_total{job="hourly"} 1' + #10, Measures) >= 0));
  AssertEquals('si', YesNo(Pos('psp_job_failures_total{job="mailer"} 4' + #10, Measures) >= 0));
  AssertEquals('si', YesNo(Pos('psp_job_queue_rows{state="failed"} 3' + #10, Measures) >= 0));
  Into := TPspMetricsText.Create();
  PspWriteJobMetrics(Into, nil);
  AssertEquals('', Into.Text());
  AssertEquals('si', YesNo(Runner.HasQueue()));
  AssertEquals('', Runner.QueueProblem());
  { ciò che si sa di ogni lavoro, per chi lo mostra }
  States := Runner.Snapshot();
  AssertEquals(Runner.Count(), States.Count);
  Schedules := '';
  for RowIndex := 0 to States.Count - 1 do
    Schedules := Schedules + States[RowIndex].Entry.Id + '=' + PspJobScheduleText(States[RowIndex].Entry) + ';';
  AssertEquals('si', YesNo(Pos('hourly=ogni 1 h;', Schedules) >= 0));
  AssertEquals('si', YesNo(Pos('mailer=in coda;', Schedules) >= 0));
  { la coda per chi la mostra: le fallite, una rimessa in coda, una tolta }
  Session := TPspDbSession.Create(FEngine.Databases);
  FailedRows := PspJobList(Session, Base, PspJobFailed, 10);
  AssertEquals(3, FailedRows.Count);
  AssertEquals(2, PspJobList(Session, Base, PspJobFailed, 2).Count);
  Unreadable := nil;
  Another := nil;
  for RowIndex := 0 to FailedRows.Count - 1 do
    if FailedRows[RowIndex].Job = PspMailJobName then
      Unreadable := FailedRows[RowIndex]
    else
      Another := FailedRows[RowIndex];
  AssertEquals('lettera che non si legge', PspJobSummary(Unreadable));
  AssertEquals('si', YesNo(Unreadable.LastError <> ''));
  AssertEquals('si', YesNo(Another.Attempts >= 1));
  WaitingRows := PspJobList(Session, Base, PspJobReady, 10);
  LetterRows := 0;
  for RowIndex := 0 to WaitingRows.Count - 1 do
    if StartsStr('lettera a anna@example.com: ', PspJobSummary(WaitingRows[RowIndex])) then
      LetterRows := LetterRows + 1;
  AssertEquals(2, WaitingRows.Count);
  AssertEquals('si', YesNo(LetterRows >= 1));
  AssertEquals('no', YesNo(PspJobRequeue(Session, Base, 'nessuna', Zero + 5000)));
  AssertEquals('si', YesNo(PspJobRequeue(Session, Base, Unreadable.Id, Zero + 5000)));
  AssertEquals('no', YesNo(PspJobRequeue(Session, Base, Unreadable.Id, Zero + 5000)));
  AssertEquals('no', YesNo(PspJobDiscard(Session, Base, Unreadable.Id)));
  AssertEquals('si', YesNo(PspJobDiscard(Session, Base, Another.Id)));
  AssertEquals('no', YesNo(PspJobDiscard(Session, Base, Another.Id)));
  Session.Finish();
  AssertEquals(1, QueueCount(Base, PspJobFailed));
  AssertEquals(WaitingRows.Count + 1, QueueCount(Base, PspJobReady));
  Session := TPspDbSession.Create(FEngine.Databases);
  Session.Prepare(Base, 'drop table psp_job_runs');
  Session.Execute();
  Session.Finish();
  Session := TPspDbSession.Create(FEngine.Databases);
  Session.Prepare(Base, 'drop table psp_jobs');
  Session.Execute();
  Session.Finish();
end;

{ Le righe scritte dal lavoro di prova. }
function TControllerTests.JobRows: Int;
var
  Session: TPspDbSession;
begin
  Session := TPspDbSession.Create(FEngine.Databases);
  Session.Prepare('prova', 'select count(*) as quante from articoli');
  Result := Int(Session.FieldInt('quante'));
  Session.Finish();
end;

{ Le misure (pspmetrics) e /metrics: i conti sono del programma intero, quindi si guardano le
  differenze; il testo è quello del formato di Prometheus. }
procedure TControllerTests.MeasuresForWhoWatches;
var
  Ok, NotFound, Failed, Total, Millis, Refusals: Int64;
  Into: TPspMetricsText;
  Limiter: TPspRateLimiter;
  Databases: TPspDbRegistry;
  Session: TPspDbSession;
  Handler: TPspStatusHandler;
  Answer: string;
begin
  Ok := PspRequestCount(2);
  NotFound := PspRequestCount(4);
  Failed := PspRequestCount(5);
  Total := PspRequestTotal();
  Millis := PspRequestMillis();
  PspCountRequest(200, 3);
  PspCountRequest(204, 30);
  PspCountRequest(404, 0);
  PspCountRequest(500, 20000);
  { un esito che non esiste conta fra gli errori del server }
  PspCountRequest(999, 1);
  AssertEquals(2, Int(PspRequestCount(2) - Ok));
  AssertEquals(1, Int(PspRequestCount(4) - NotFound));
  AssertEquals(2, Int(PspRequestCount(5) - Failed));
  AssertEquals(5, Int(PspRequestTotal() - Total));
  AssertEquals(20034, Int(PspRequestMillis() - Millis));
  AssertEquals(0, Int(PspRequestCount(7)));
  { il limite dei tentativi: conta solo quelli di troppo }
  Refusals := PspRateRefusalCount();
  Limiter := TPspRateLimiter.Create();
  AssertTrue(Limiter.Hit('misure', 1, 60));
  AssertTrue(not Limiter.Hit('misure', 1, 60));
  AssertTrue(not Limiter.Hit('misure', 1, 60));
  AssertEquals(2, Int(PspRateRefusalCount() - Refusals));
  { il testo: una misura, i suoi valori, le etichette protette }
  Into := TPspMetricsText.Create();
  Into.Describe('psp_things_total', 'counter', 'Things.');
  Into.Value('psp_things_total', '', 7);
  Into.Value('psp_things_total', 'kind="' + PspMetricLabel('a"b\c' + #10) + '"', 2);
  Into.Thousandths('psp_seconds_sum', '', 20034);
  Into.Thousandths('psp_seconds_sum', 'x="y"', 5);
  AssertEquals('# HELP psp_things_total Things.' + #10 + '# TYPE psp_things_total counter' + #10
    + 'psp_things_total 7' + #10 + 'psp_things_total{kind="a\"b\\c\n"} 2' + #10
    + 'psp_seconds_sum 20.034' + #10 + 'psp_seconds_sum{x="y"} 0.005' + #10, Into.Text());
  { le connessioni alle basi in uso: una mentre la pagina lavora, nessuna dopo }
  Databases := TPspDbRegistry.Create();
  Databases.Add('main', FBase + '/misure.sqlite');
  Session := TPspDbSession.Create(Databases);
  Session.Prepare('main', 'select 1');
  AssertTrue(not Session.EOF());
  AssertEquals(1, Databases.InUse(0));
  Session.Finish();
  AssertEquals(0, Databases.InUse(0));
  { /metrics }
  Handler := TPspStatusHandler.Create(Databases, nil, nil);
  Answer := StatusAnswer(Handler, 'GET', '/metrics');
  AssertEquals('200 # HELP psp_requests_total Requests answered by the site, by class of status.', Copy(Answer, 0, Pos(#10, Answer)));
  AssertTrue(Pos(#10 + 'psp_requests_total{class="2xx"} ' + IntToStr(PspRequestCount(2)) + #10, Answer) >= 0);
  AssertTrue(Pos(#10 + 'psp_request_duration_seconds_bucket{le="+Inf"} ' + IntToStr(PspRequestTotal()) + #10, Answer) >= 0);
  AssertTrue(Pos(#10 + 'psp_request_duration_seconds_count ' + IntToStr(PspRequestTotal()) + #10, Answer) >= 0);
  AssertTrue(Pos(#10 + 'psp_db_connections_in_use{db="main"} 0' + #10, Answer) >= 0);
  AssertTrue(Pos(#10 + 'psp_stopping 0' + #10, Answer) >= 0);
  AssertEquals('405 405 Method Not Allowed', StatusAnswer(Handler, 'DELETE', '/metrics'));
  { lo stato per chi lo mostra da dentro il sito }
  PspSetStatus(Handler);
  AssertTrue(PspStatus() = Handler);
  AssertTrue(PspStatus().Databases() = Databases);
  PspSetStatus(nil);
end;

function HstsOf(Seconds: Int): string;
var
  Registry: TPspBeanRegistry;
begin
  Registry := TPspBeanRegistry.Create();
  Registry.SetHsts(Seconds, False);
  Result := Registry.Hsts();
end;

{ <security>: le intestazioni di sicurezza per indirizzo. Senza regole valgono le predefinite; fra più
  regole vince quella dell'indirizzo più lungo; ciò che una regola non dice lo eredita da quella
  dell'indirizzo più corto che la copre, in qualunque ordine siano scritte. }
procedure TControllerTests.VersionOfAResponse;
var
  Registry: TPspBeanRegistry;
  Tag, Problem: string;
begin
  { NotModified: la risposta parte col validatore della sua versione }
  AssertEquals('tutto: GET ', Ask('GET', '/tutto', 'versione=7', ''));
  AssertEquals(200, FResponse.StatusCode);
  Tag := HeaderOf('ETag');
  AssertEquals(36, Length(Tag));
  AssertTrue(StartsStr('W/"', Tag));
  { chi ha già quella versione: 304, e il controller non scrive nulla }
  FIfNoneMatch := Tag;
  AssertEquals('', Ask('GET', '/tutto', 'versione=7', ''));
  AssertEquals(304, FResponse.StatusCode);
  AssertEquals(Tag, HeaderOf('ETag'));
  AssertEquals('', Ask('HEAD', '/tutto', 'versione=7', ''));
  AssertEquals(304, FResponse.StatusCode);
  { un'altra versione, o una richiesta che cambia qualcosa: la risposta intera }
  AssertEquals('tutto: GET ', Ask('GET', '/tutto', 'versione=8', ''));
  AssertEquals(200, FResponse.StatusCode);
  AssertTrue(HeaderOf('ETag') <> Tag);
  AssertEquals('tutto: POST ', Ask('POST', '/tutto', 'versione=7', ''));
  AssertEquals(200, FResponse.StatusCode);
  FIfNoneMatch := '"altro", ' + Tag;
  AssertEquals('', Ask('GET', '/tutto', 'versione=7', ''));
  FIfNoneMatch := '';
  AssertEquals('tutto: GET ', Ask('GET', '/tutto', 'versione=7', ''));
  { <etag>: gli indirizzi le cui pagine rispondono col validatore del corpo }
  Registry := TPspBeanRegistry.Create();
  AssertFalse(Registry.HasBodyETag('/listino'));
  Registry.AddBodyETag('/listino/');
  Registry.AddBodyETag('/chi-siamo.psp');
  AssertTrue(Registry.HasBodyETag('/listino') and Registry.HasBodyETag('/listino/pentole') and Registry.HasBodyETag('/chi-siamo.psp'));
  AssertFalse(Registry.HasBodyETag('/listini') or Registry.HasBodyETag('/') or Registry.HasBodyETag('/chi-siamo.psp.bak'));
  Problem := '';
  try Registry.AddBodyETag('/listino'); except on E: Exception do Problem := E.Message; end;
  AssertEquals('PspBeans.AddBodyETag: l''indirizzo /listino c''è già', Problem);
end;

procedure TControllerTests.SecurityHeadersByAddress;
var
  Registry: TPspBeanRegistry;
  Rule: TPspSecurityRule;
begin
  Registry := TPspBeanRegistry.Create();
  Rule := Registry.FindSecurity('/qualsiasi/cosa');
  AssertEquals('DENY|strict-origin-when-cross-origin|same-origin', Rule.Frame + '|' + Rule.Referrer + '|' + Rule.Opener);
  Registry.AddSecurity('/admin/', 'sameorigin', 'no-referrer', '', '', 'default-src ''none''');
  Registry.AddSecurity('/', 'allow', 'off', 'off', ' default-src ''self''; img-src ''self'' data:; ', '');
  Registry.AddSecurity('/admin/stampe', '', '', 'same-origin-allow-popups', 'off', '');
  Rule := Registry.FindSecurity('/catalogo');
  AssertEquals('||', Rule.Frame + '|' + Rule.Referrer + '|' + Rule.Opener);
  Rule := Registry.FindSecurity('/admin/utenti');
  AssertEquals('SAMEORIGIN|no-referrer|', Rule.Frame + '|' + Rule.Referrer + '|' + Rule.Opener);
  AssertTrue(Registry.FindSecurity('/admin') = Rule);
  AssertEquals('||', Registry.FindSecurity('/administrator').Frame + '|' + Registry.FindSecurity('/administrator').Referrer + '|');
  Rule := Registry.FindSecurity('/admin/stampe/7');
  AssertEquals('SAMEORIGIN|no-referrer|same-origin-allow-popups', Rule.Frame + '|' + Rule.Referrer + '|' + Rule.Opener);
  { la politica dei contenuti: nessuna se il sito non la scrive; /admin eredita quella del sito e
    aggiunge la sua di prova; sotto /admin/stampe è spenta, quella di prova resta }
  AssertEquals('|', TPspBeanRegistry.Create().FindSecurity('/x').Csp + '|' + TPspBeanRegistry.Create().FindSecurity('/x').CspReportOnly);
  AssertEquals('default-src ''self''; img-src ''self'' data:;|', Registry.FindSecurity('/catalogo').Csp + '|' + Registry.FindSecurity('/catalogo').CspReportOnly);
  AssertEquals('default-src ''self''; img-src ''self'' data:;|default-src ''none''', Registry.FindSecurity('/admin/utenti').Csp + '|' + Registry.FindSecurity('/admin/utenti').CspReportOnly);
  AssertEquals('|default-src ''none''', Registry.FindSecurity('/admin/stampe/7').Csp + '|' + Registry.FindSecurity('/admin/stampe/7').CspReportOnly);
  AssertEquals('sito.xml: <security csp="">: una politica vuota non dice nulla: per non mandarla si scrive off', ContextProblem('<security csp=""/>'));
  AssertEquals('sito.xml: <security csp-report-only="''self''">: PspBeans.AddSecurity: csp-report-only: una direttiva comincia col suo nome (default-src, script-src…), non «''self''»', ContextProblem('<security csp-report-only="''self''"/>'));
  AssertEquals('sito.xml: <security csp="default-src ''self'';; img-src *">: PspBeans.AddSecurity: csp: una direttiva comincia col suo nome (default-src, script-src…), non «»', ContextProblem('<security csp="default-src ''self'';; img-src *"/>'));
  AssertEquals('sito.xml: <security csp="default-src ''self'' è">: PspBeans.AddSecurity: csp sta su una riga, in caratteri ASCII', ContextProblem('<security csp="default-src ''self'' è"/>'));
  AssertEquals('', ContextProblem('<security csp="default-src ''self''; frame-ancestors ''none''" csp-report-only="off"/><security path="/admin" csp="off"/>'));
  { ciò che il file rifiuta }
  AssertEquals('sito.xml: <security frame="forse">: PspBeans.AddSecurity: frame è deny, sameorigin oppure allow, non «forse»', ContextProblem('<security frame="forse"/>'));
  AssertEquals('sito.xml: <security referrer="mai">: PspBeans.AddSecurity: referrer è off oppure una politica di Referrer-Policy (no-referrer, same-origin, strict-origin-when-cross-origin…), non «mai»', ContextProblem('<security referrer="mai"/>'));
  AssertEquals('sito.xml: <security opener="origin unsafe-url">: PspBeans.AddSecurity: opener è off, same-origin, same-origin-allow-popups oppure unsafe-none, non «origin unsafe-url»', ContextProblem('<security opener="origin unsafe-url"/>'));
  AssertEquals('sito.xml: <security path="admin">: PspBeans.AddSecurity: l''indirizzo comincia con «/»: admin', ContextProblem('<security path="admin"/>'));
  AssertEquals('sito.xml: <security path="/admin/">: PspBeans.AddSecurity: l''indirizzo /admin ha già la sua regola', ContextProblem('<security path="/admin"/><security path="/admin/"/>'));
  AssertEquals('', ContextProblem('<security/><security path="/api" frame="allow" referrer="off" opener="unsafe-none"/>'));
  { HSTS: per tutto il sito, a richiesta }
  AssertEquals('', Registry.Hsts());
  Registry.SetHsts(31536000, True);
  AssertEquals('max-age=31536000; includeSubDomains', Registry.Hsts());
  AssertEquals('max-age=0', HstsOf(0));
  AssertEquals('sito.xml: <security hsts="un anno">: hsts è un numero di secondi, non «un anno»', ContextProblem('<security hsts="un anno"/>'));
  AssertEquals('sito.xml: <security path="/admin" hsts="600">: hsts vale per tutto il sito: va nella regola senza path, non in quella di /admin', ContextProblem('<security path="/admin" hsts="600"/>'));
  AssertEquals('sito.xml: <security hsts-subdomains="true">: hsts-subdomains senza hsts', ContextProblem('<security hsts-subdomains="true"/>'));
  AssertEquals('sito.xml: <security hsts="600" hsts-subdomains="si">: hsts-subdomains è true oppure false, non «si»', ContextProblem('<security hsts="600" hsts-subdomains="si"/>'));
  AssertEquals('', ContextProblem('<security hsts="600" hsts-subdomains="false" frame="sameorigin"/>'));
end;

{ Un ordine col suo indirizzo e le sue righe: il corpo JSON riempie gli oggetti annidati e le
  liste, PspJsonOf li riscrive; gli errori nominano il campo col suo percorso. }
procedure TControllerTests.NestedJsonInAndOut;
var
  Token: string;
begin
  FAccept := '';
  Token := Get('/ctl/token', '');
  AssertEquals('{"Cliente":"Ada","Indirizzo":{"Citta":"Pisa","Via":"Via Roma 1"},"Righe":[{"Prodotto":3,"Quanti":2},{"Prodotto":7,"Quanti":0}],"Archiviate":[]}', Ask('POST', '/ordina', '', '{"cliente": "Ada", "indirizzo": {"via": "Via Roma 1", "CITTA": "Pisa", "altro": 5}, '
    + '"righe": [{"prodotto": 3, "quanti": 2}, {"prodotto": "7"}], "archiviate": [{"prodotto": 1}], "token": "' + Token + '"}'));
  { ciò che manca resta com'era: nessun indirizzo, nessuna riga }
  AssertEquals('{"Cliente":"Eva","Indirizzo":null,"Righe":[],"Archiviate":[]}', Ask('POST', '/ordina', '', '{"cliente": "Eva", "indirizzo": null, "righe": [], "token": "' + Token + '"}'));
  { gli errori: il percorso del campo, e la forma sbagliata }
  AssertEquals('{"status":400,"title":"Bad Request","detail":"Richiesta non valida: il parametro «Righe[2].Quanti» non è un numero intero."}', Ask('POST', '/ordina', '', '{"righe": [{"prodotto": 3}, {"quanti": "due"}], "token": "' + Token + '"}'));
  AssertEquals(400, FResponse.StatusCode);
  AssertEquals('{"status":400,"title":"Bad Request","detail":"Richiesta non valida: il parametro «Righe» non è una lista."}', Ask('POST', '/ordina', '', '{"righe": {"prodotto": 3}, "token": "' + Token + '"}'));
  AssertEquals('{"status":400,"title":"Bad Request","detail":"Richiesta non valida: il parametro «Righe[1]» non è un oggetto."}', Ask('POST', '/ordina', '', '{"righe": [3], "token": "' + Token + '"}'));
  AssertEquals('{"status":400,"title":"Bad Request","detail":"Richiesta non valida: il parametro «Indirizzo» non è un oggetto."}', Ask('POST', '/ordina', '', '{"indirizzo": "Via Roma", "token": "' + Token + '"}'));
  { un JSON dentro un campo di un modulo: le sue sequenze non portano byte che il server rifiuterebbe }
  AssertTrue(Pos('il parametro «Righe» ha un testo che non è UTF-8 valido, o contiene il carattere zero',
    Ask('POST', '/ordina', '', 'righe=[{"prodotto":"\u0000"}]&token=' + Token)) >= 0);
  AssertEquals(400, FResponse.StatusCode);
  { una pagina di un elenco }
  AssertEquals('{"items":[{"Prodotto":21,"Quanti":1},{"Prodotto":22,"Quanti":2}],"page":2,"pageSize":2,"total":5,"pages":3}', Get('/pagina/2', ''));
end;

{ Le risposte di un'API (201 con Location, 204, 409, 422) e gli errori: un «problema» JSON a chi
  parla JSON, la riga di testo di sempre agli altri. }
procedure TControllerTests.ApiAnswersAndProblems;
begin
  FAccept := '';
  AssertEquals('{"id":9}', Get('/esiti/creato', ''));
  AssertEquals(201, FResponse.StatusCode);
  AssertEquals('Location', FResponse.HeaderNames[FResponse.HeaderNames.Count - 1]);
  AssertEquals('/azioni/9', FResponse.HeaderValues[FResponse.HeaderValues.Count - 1]);
  AssertEquals('', Get('/esiti/nulla', ''));
  AssertEquals(204, FResponse.StatusCode);
  { senza dire nulla: testo }
  AssertEquals('il nome «Ada» c''è già', Get('/esiti/conflitto', ''));
  AssertEquals(409, FResponse.StatusCode);
  AssertEquals('text/plain; charset=utf-8', FResponse.ContentType);
  AssertEquals('altro', Get('/esiti/chi', ''));
  { chi chiede JSON riceve il problema }
  FAccept := 'text/html;q=0.5, application/json';
  AssertEquals('json', Get('/esiti/chi', ''));
  AssertEquals('{"status":409,"title":"Conflict","detail":"il nome «Ada» c''è già"}', Get('/esiti/conflitto', ''));
  AssertEquals(409, FResponse.StatusCode);
  AssertEquals('application/problem+json; charset=utf-8', FResponse.ContentType);
  AssertEquals('{"status":422,"title":"Unprocessable Content","detail":"il nome manca"}', Get('/esiti/invalido', ''));
  AssertEquals(422, FResponse.StatusCode);
  { anche gli errori che dà il controller di suo: argomento sbagliato, token, metodo }
  AssertEquals('{"status":400,"title":"Bad Request","detail":"Richiesta non valida: il parametro «Id» non è un numero intero."}', Get('/azioni/sette', ''));
  AssertEquals(400, FResponse.StatusCode);
  AssertEquals('{"status":403,"title":"Forbidden","detail":"Modulo scaduto o non valido: torna indietro e ricarica la pagina."}', Ask('PUT', '/registra/7', '', 'nome=Ada'));
  AssertEquals(403, FResponse.StatusCode);
  { un browser chiede HTML: anche se manda JSON riceve testo; chi manda JSON senza dire altro, JSON }
  FAccept := 'text/html,application/xhtml+xml,*/*;q=0.8';
  AssertEquals('Modulo scaduto o non valido: torna indietro e ricarica la pagina.', Ask('PUT', '/registra/7', '', '{"nome": "Ada"}'));
  FAccept := '*/*';
  AssertEquals('{"status":403,"title":"Forbidden","detail":"Modulo scaduto o non valido: torna indietro e ricarica la pagina."}', Ask('PUT', '/registra/7', '', '{"nome": "Ada"}'));
  FAccept := '';
  AssertTrue(PspWantsJson('application/problem+json', '') and PspWantsJson('', 'application/json; charset=utf-8')
    and PspWantsJson('*/*', 'application/json') and not PspWantsJson('*/*', '') and not PspWantsJson('text/html', 'application/json')
    and not PspWantsJson('', 'text/plain'));
  AssertEquals('{"status":500,"title":"Internal Server Error"}', PspProblemJson(500, PspProblemTitle(500), ''));
end;

{ Un corpo JSON riempie gli argomenti di un'azione e i suoi oggetti come i campi di un modulo,
  con qualunque metodo; il token dei moduli sta nel corpo. }
procedure TControllerTests.JsonBodiesFillActions;
var
  Token, Problem, Body, Prefix: string;
  Fields: TPspPairs;
begin
  Token := Get('/ctl/token', '');
  { testo, intero, Boolean, reale; ciò che manca resta com'era; l'indirizzo vince sul corpo }
  AssertEquals('7|Ada "la prima"|3|si|2.5|ospite',
    Ask('PUT', '/registra/7', '', '{"nome": "Ada \"la prima\"", "quanti": 3, "attivo": true, "prezzo": 2.5, "id": 99, "token": "' + Token + '"}'));
  AssertEquals('8|Zoë|1|no|0|ospite', Ask('PATCH', '/registra/8', '', '{"nome": "Zo\u00eb", "attivo": false, "prezzo": null, "token": "' + Token + '"}'));
  { senza token: come un modulo }
  AssertEquals('{"status":403,"title":"Forbidden","detail":"Modulo scaduto o non valido: torna indietro e ricarica la pagina."}', Ask('PUT', '/registra/7', '', '{"nome": "Ada"}'));
  { un valore che non ha la forma del tipo: 400, come per un modulo; a chi manda JSON l'errore torna in JSON }
  AssertEquals('{"status":400,"title":"Bad Request","detail":"Richiesta non valida: il parametro «Quanti» non è un numero intero."}', Ask('PUT', '/registra/7', '', '{"quanti": "tre", "token": "' + Token + '"}'));
  AssertEquals(400, FResponse.StatusCode);
  { una lista o un oggetto dentro arrivano come testo JSON compatto; il corpo intero si può leggere }
  Body := '{"righe": [1, {"a": "b c"}], "nome": "Ada", "token": "' + Token + '"}';
  AssertEquals('[1,{"a":"b c"}]|Ada|' + IntToStr(Length(Body)), Ask('POST', '/corpo', '', Body));
  { il corpo dev'essere un oggetto, e JSON valido }
  Fields := TPspPairs.Create();
  AssertTrue(not PspJsonFields('[1, 2]', Fields, Problem));
  AssertEquals('il corpo JSON dev''essere un oggetto: { "nome": valore, … }', Problem);
  AssertTrue(not PspJsonFields('{"a": }', Fields, Problem));
  Prefix := 'il corpo non è JSON valido (';
  AssertEquals(Prefix, Copy(Problem, 0, Length(Prefix)));
  AssertEquals(0, Fields.Names.Count);
  AssertTrue(PspIsJsonType('application/json; charset=utf-8') and PspIsJsonType('Application/Problem+JSON')
    and not PspIsJsonType('text/plain') and not PspIsJsonType('application/jsonx'));
end;

function TControllerTests.Ask(const Method, Path, Query, Form: string): string;
var
  Request: TPspPageRequest;
  Params: TPspPairs;
  Controller: TPspControllerEntry;
  Index, Semicolon, Equals: Int;
  Line, Allowed, Problem: string;
begin
  Problem := '';
  Request := TPspPageRequest.Create();
  Request.Method := Method;
  Request.Path := Path;
  Request.QueryString := Query;
  PspParsePairs(Query, Request.Query);
  { come fa il server: un corpo JSON diventa campi, come quelli di un modulo }
  Request.Body := Form;
  if FAccept <> '' then
    Request.Headers.Add('accept', FAccept);
  if FIfNoneMatch <> '' then
    Request.Headers.Add('if-none-match', FIfNoneMatch);
  if FBearer <> '' then
    Request.Headers.Add('authorization', 'Bearer ' + FBearer);
  if StartsStr('{', Form) then
    Request.Headers.Add('content-type', 'application/json')
  else if Form <> '' then
    Request.Headers.Add('content-type', 'application/x-www-form-urlencoded');
  if StartsStr('{', Form) then
    AssertTrue(Problem, PspJsonFields(Form, Request.Form, Problem))
  else
    PspParsePairs(Form, Request.Form);
  for Index := 0 to FCookies.Names.Count - 1 do
    Request.Cookies.Add(FCookies.Names[Index], FCookies.Values[Index]);
  if FUpload <> nil then
  begin
    Request.Uploads.Add(FUpload);
    FUpload := nil;
  end;
  Params := TPspPairs.Create();
  Controller := FEngine.FindController(Method, Path, Params, Allowed);
  AssertTrue('nessun controller per ' + Method + ' ' + Path, Controller <> nil);
  { davanti a quelli scritti dopo il «?»: a parità di nome vale l'indirizzo, come nel server }
  for Index := 0 to Params.Names.Count - 1 do
  begin
    Request.Query.Names.Insert(0, Params.Names[Index]);
    Request.Query.Values.Insert(0, Params.Values[Index]);
  end;
  FResponse := TPspPageResponse.Create();
  FEngine.RenderController(Controller, Request, FResponse);
  for Index := 0 to FResponse.CookieLines.Count - 1 do
  begin
    Line := FResponse.CookieLines[Index];
    Semicolon := Pos(';', Line);
    if Semicolon < 0 then
      Semicolon := Length(Line);
    Equals := Pos('=', Line);
    FCookies.Names.Insert(0, Copy(Line, 0, Equals));
    FCookies.Values.Insert(0, Copy(Line, Equals + 1, Semicolon - Equals - 1));
  end;
  Result := FResponse.Body;
end;

function TControllerTests.Get(const Path, Query: string): string;
begin
  Result := Ask('GET', Path, Query, '');
end;

function TControllerTests.ErrorOf(const Path, Query: string): string;
begin
  Result := '';
  try
    Get(Path, Query);
  except
    on E: EPspError do
      Result := E.Message;
  end;
end;

function TControllerTests.HeaderOf(const Name: string): string;
var
  Index: Int;
begin
  Result := '';
  for Index := 0 to FResponse.HeaderNames.Count - 1 do
    if FResponse.HeaderNames[Index] = Name then
      Result := FResponse.HeaderValues[Index];
end;

function TControllerTests.Reference: string;
const
  Name = 'tests/riferimento/tabella-modulo.txt';
begin
  Result := PspReadFile(Name);
  if Result = '' then
    Result := PspReadFile('../' + Name);
  if Result = '' then
    Result := PspReadFile('../../' + Name);
  AssertTrue(Name + ' non si legge', Result <> '');
end;

procedure TControllerTests.AddressesOfControllers;
var
  Params: TPspPairs;
  Target: string;
begin
  Params := TPspPairs.Create();
  AssertTrue(FEngine.MatchController('/ctl/vista', Params) <> nil);
  AssertEquals('vista', Params.First('azione'));
  AssertTrue('la radice', FEngine.MatchController('/', TPspPairs.Create()) <> nil);
  AssertTrue(FEngine.MatchController('/ctl', TPspPairs.Create()) = nil);
  AssertTrue(FEngine.MatchController('/ctl/a/b', TPspPairs.Create()) = nil);
  AssertTrue(FEngine.MatchController('/altro', TPspPairs.Create()) = nil);
  Params := TPspPairs.Create();
  AssertTrue(FEngine.MatchController('/zona/caff%C3%A8', Params) <> nil);
  AssertEquals('caffè', Params.First('dove'));
  { gli indirizzi dei controller non sono fra quelli delle pagine, e il codice d'avvio non li toglie }
  AssertEquals(0, FEngine.RouteCount());
  AssertFalse(FEngine.MatchRoute('/ctl/vista', Target, TPspPairs.Create()));
  Save(FRoot + '/pagina.psp', 'pagina');
  Save(FRoot + '/global.psp', '<% Server.Route(''/p/{n}'', ''/pagina.psp''); %>');
  FEngine.RenderStartup(FRoot + '/global.psp');
  AssertEquals(1, FEngine.RouteCount());
  AssertTrue(FEngine.MatchController('/ctl/vista', TPspPairs.Create()) <> nil);
  AssertTrue(FEngine.MatchRoute('/p/7', Target, TPspPairs.Create()));
  { un indirizzo di un controller non si può ridefinire da global.psp }
  Save(FRoot + '/global.psp', '<% Server.Route(''/ctl/{azione}'', ''/pagina.psp''); %>');
  try
    FEngine.RenderStartup(FRoot + '/global.psp');
    Fail('indirizzo doppio accettato');
  except
    on E: EPspError do
      AssertTrue(E.Message, Pos('indirizzo già definito', E.Message) >= 0);
  end;
end;

procedure TControllerTests.ControllerThenView;
begin
  { il controller riempie un oggetto e la sessione; la vista, con before.psp e le inclusioni
    della cartella delle viste, li mostra }
  AssertEquals('testa:[dal controller] in sessione', Get('/ctl/vista', ''));
  AssertEquals(200, FResponse.StatusCode);
  AssertEquals('text/html; charset=utf-8', FResponse.ContentType);
  AssertEquals('dentro', Get('/ctl/sotto', ''));
  { una pagina del sito come vista: senza il before.psp delle viste }
  AssertEquals('radice: per la radice', Get('/ctl/radice', ''));
  { ciò che il controller scrive viene prima di ciò che scrive la vista }
  AssertEquals('prima|testa:[] in sessione', Get('/ctl/prima', ''));
  { la vista si rilegge se cambia }
  Save(FViews + '/sotto/dentro.psp', 'dentro, cambiata');
  AssertEquals('dentro, cambiata', Get('/ctl/sotto', ''));
end;

procedure TControllerTests.AnswersWithoutAView;
begin
  AssertEquals('', Get('/ctl/rimanda', ''));
  AssertEquals(302, FResponse.StatusCode);
  AssertEquals('Found', FResponse.StatusText);
  AssertEquals('/altrove?x=1', HeaderOf('Location'));
  AssertEquals('', Get('/ctl/sempre', ''));
  AssertEquals(301, FResponse.StatusCode);
  AssertEquals('/nuovo', HeaderOf('Location'));
  AssertEquals('scritto dal controller', Get('/ctl/scrive', ''));
  AssertEquals('text/plain; charset=utf-8', FResponse.ContentType);
  AssertEquals('creato', Get('/ctl/stato', ''));
  AssertEquals(201, FResponse.StatusCode);
  AssertEquals('Created', FResponse.StatusText);
  AssertEquals('si', HeaderOf('X-Prova'));
  AssertEquals('non trovata', Get('/ctl/nontrovata', ''));
  AssertEquals(404, FResponse.StatusCode);
  AssertEquals('azione sconosciuta', Get('/ctl/boh', ''));
  { un controller che non sceglie la vista e non scrive: risposta vuota }
  AssertEquals('{"pezzi":3,"avviso":"Zoë \"ok\" <b>"}', Get('/aiuti/json', ''));
  AssertEquals('application/json; charset=utf-8', FResponse.ContentType);
end;

procedure TControllerTests.MethodsAndToken;
var
  Token: string;
begin
  { POST senza il token dei moduli: 403, e Post non gira }
  AssertEquals('Modulo scaduto o non valido: torna indietro e ricarica la pagina.', Ask('POST', '/ctl/x', '', 'campo=uno'));
  AssertEquals(403, FResponse.StatusCode);
  AssertEquals('text/plain; charset=utf-8', FResponse.ContentType);
  Ask('POST', '/ctl/x', '', 'campo=uno&token=sbagliato');
  AssertEquals(403, FResponse.StatusCode);
  { il token è lo stesso che le pagine hanno da Session.CsrfToken }
  Token := Get('/ctl/token', '');
  AssertTrue(Token, Length(Token) >= 32);
  AssertEquals(Token, Get('/ctl/token', ''));
  AssertEquals('post: uno', Ask('POST', '/ctl/x', '', 'campo=uno&token=' + Token));
  AssertEquals(200, FResponse.StatusCode);
  { chi non riscrive Post risponde 405; così per i metodi che Handle non conosce }
  AssertEquals('solo get', Get('/sologet', ''));
  AssertEquals('solo get', Ask('HEAD', '/sologet', '', ''));
  AssertEquals('Metodo non ammesso per questo indirizzo.', Ask('POST', '/sologet', '', 'token=' + Token));
  AssertEquals(405, FResponse.StatusCode);
  AssertEquals('Method Not Allowed', FResponse.StatusText);
  Ask('PUT', '/ctl/x', '', '');
  AssertEquals(405, FResponse.StatusCode);
  Ask('GET', '/senzatoken', '', '');
  AssertEquals(405, FResponse.StatusCode);
  { PostNeedsToken falso: niente controllo }
  AssertEquals('post senza token: due', Ask('POST', '/senzatoken', '', 'campo=due'));
  { Handle riscritta: ogni metodo }
  AssertEquals('tutto: DELETE ', Ask('DELETE', '/tutto', '', ''));
end;

{ Più azioni in una classe: il dispatcher sceglie per metodo e indirizzo. }
procedure TControllerTests.ActionsOfAController;
var
  Token, Allowed: string;
  Params: TPspPairs;
begin
  AssertEquals('elenco', Get('/azioni', ''));
  AssertEquals('scheda 7 (Scheda)', Get('/azioni/7', ''));
  AssertEquals('scheda 7 (Scheda)', Ask('HEAD', '/azioni/7', '', ''));
  { un metodo che scrive vuole il token, come Post }
  AssertEquals('Modulo scaduto o non valido: torna indietro e ricarica la pagina.', Ask('POST', '/azioni/7', '', 'campo=uno'));
  AssertEquals(403, FResponse.StatusCode);
  Ask('DELETE', '/azioni/7', '', '');
  AssertEquals(403, FResponse.StatusCode);
  Token := Get('/ctl/token', '');
  AssertEquals('salvato 7: uno', Ask('POST', '/azioni/7', '', 'campo=uno&token=' + Token));
  AssertEquals(200, FResponse.StatusCode);
  AssertEquals('tolto 7', Ask('DELETE', '/azioni/7', '', 'token=' + Token));
  { l'indirizzo c'è, il metodo no: nessun controller, e l'elenco dei metodi per il 405. Il
    modello che viene dopo (/azioni/(resto), ogni metodo) non lo scavalca }
  Params := TPspPairs.Create();
  AssertTrue(FEngine.FindController('PUT', '/azioni/7', Params, Allowed) = nil);
  AssertEquals('GET, HEAD, POST, DELETE', Allowed);
  AssertEquals(0, Params.Names.Count);
  AssertTrue(FEngine.FindController('POST', '/azioni', Params, Allowed) = nil);
  AssertEquals('GET, HEAD', Allowed);
  { un indirizzo che non c'è: nessun elenco }
  AssertTrue(FEngine.FindController('GET', '/azioni/7/altro', Params, Allowed) = nil);
  AssertEquals('', Allowed);
  { Handle riscritta fa il suo controllo e poi lascia fare: l'azione è ereditata }
  AssertEquals('chiuso', Get('/chiuse', ''));
  AssertEquals(403, FResponse.StatusCode);
  AssertEquals('elenco', Get('/chiuse', 'chiave=si'));
end;

{ I parametri di un'azione si riempiono dalla richiesta, per nome. }
procedure TControllerTests.ArgumentsOfAnAction;
var
  Token: string;
begin
  { dall'indirizzo: e lì vale l'indirizzo, non un parametro con lo stesso nome dopo il «?» }
  AssertEquals('scheda 7 (Scheda)', Get('/azioni/7', 'id=99'));
  AssertEquals('scheda -3 (Scheda)', Get('/azioni/-3', ''));
  { da dopo il «?», ognuno nel suo tipo; la virgola dei decimali vale il punto }
  AssertEquals('pentola|2|si|12.5', Get('/cerca/pentola', 'pagina=2&solo=si&prezzo=12,5'));
  AssertEquals('pentola|2|no|0.25', Get('/cerca/pentola', 'pagina=2&solo=false&prezzo=0.25'));
  { nel nome del campo maiuscole e minuscole non contano, come nei nomi Pascal; vale il primo }
  AssertEquals('pentola|3|si|1.5', Get('/cerca/pentola', 'PAGINA=3&Solo=1&prezzo=1.5&pagina=9'));
  { ciò che manca, o è vuoto, vale zero, falso, testo vuoto }
  AssertEquals('pentola|0|no|0', Get('/cerca/pentola', 'pagina=&altro=1'));
  { dal modulo, che viene prima di ciò che sta dopo il «?» }
  Token := Get('/ctl/token', '');
  AssertEquals('salvato 7: dal modulo', Ask('POST', '/azioni/7', 'campo=dal+punto+di+domanda', 'campo=dal+modulo&token=' + Token));
  AssertEquals('salvato 7: dal punto di domanda', Ask('POST', '/azioni/7', 'campo=dal+punto+di+domanda', 'token=' + Token));
  AssertEquals('salvato 7: scritto Campo', Ask('POST', '/azioni/7', 'campo=query', 'Campo=scritto+Campo&token=' + Token));
  { c'è ma non ha la forma del tipo: 400, e l'azione non gira }
  AssertEquals('Richiesta non valida: il parametro «Id» non è un numero intero.', Get('/azioni/abc', ''));
  AssertEquals(400, FResponse.StatusCode);
  AssertEquals('Bad Request', FResponse.StatusText);
  AssertEquals('text/plain; charset=utf-8', FResponse.ContentType);
  Get('/azioni/1234567890123456789', '');
  AssertEquals(400, FResponse.StatusCode);
  Get('/azioni/-', '');
  AssertEquals(400, FResponse.StatusCode);
  Get('/azioni/7.5', '');
  AssertEquals(400, FResponse.StatusCode);
  AssertEquals('Richiesta non valida: il parametro «Solo» non è un sì o un no.', Get('/cerca/x', 'solo=forse'));
  AssertEquals('Richiesta non valida: il parametro «Solo» non è un sì o un no.', Get('/cerca/x', 'solo=true+on'));
  AssertEquals('Richiesta non valida: il parametro «Prezzo» non è un numero.', Get('/cerca/x', 'prezzo=caro'));
  AssertEquals('Richiesta non valida: il parametro «Pagina» non è un numero intero.', Get('/cerca/x', 'pagina=2a'));
  { un oggetto intero: ogni proprietà scrivibile prende il campo col suo nome, come gli altri
    argomenti; ciò che manca resta come l'ha lasciato il costruttore; senza write non si tocca }
  AssertEquals('7|Ada|3|si|12.5|ospite', Get('/registra/7', 'nome=Ada&quanti=3&attivo=on&prezzo=12,5&ruolo=admin'));
  AssertEquals('7||1|no|0|ospite', Get('/registra/7', ''));
  AssertEquals('7|Ada|1|no|0|ospite', Get('/registra/7', 'NOME=Ada&quanti='));
  { anche dall'indirizzo, che vince sulla query }
  AssertEquals('7|Bruno|1|no|0|ospite', Get('/registra/7/Bruno', 'nome=Ada'));
  { un campo malformato ferma l'azione come per gli argomenti semplici }
  AssertEquals('Richiesta non valida: il parametro «Quanti» non è un numero intero.', Get('/registra/7', 'quanti=tre'));
  AssertEquals('Richiesta non valida: il parametro «Quanti» non è un numero intero.', Get('/registra/7', 'quanti=3000000000'));
  AssertEquals('Richiesta non valida: il parametro «Attivo» non è un sì o un no.', Get('/registra/7', 'attivo=forse'));
  AssertEquals(400, FResponse.StatusCode);
  { le date di Blaise: una data, un'ora (anche senza secondi), una data con l'ora; anche dentro un oggetto }
  AssertEquals('2026-12-19|18:05:00|2027-01-01T08:30:00|1970-02-28|06:45:10|2026-12-19T18:05:00',
    Get('/prenota', 'giorno=2026-12-19&alle=18:05&entro=2027-01-01T08:30&nascita=1970-02-28&sveglia=06:45:10&quando=2026-12-19+18:05'));
  AssertEquals('2024-02-29|00:00:00|0000-00-00T00:00:00|0000-00-00|00:00:00|0000-00-00T00:00:00', Get('/prenota/2024-02-29', 'giorno=2020-01-01'));
  AssertEquals('Richiesta non valida: il parametro «Giorno» non è una data (AAAA-MM-GG).', Get('/prenota/2026-02-30', ''));
  AssertEquals(400, FResponse.StatusCode);
  AssertEquals('Richiesta non valida: il parametro «Giorno» non è una data (AAAA-MM-GG).', Get('/prenota', 'giorno=19/12/2026'));
  AssertEquals('Richiesta non valida: il parametro «Alle» non è un''ora (HH:MM).', Get('/prenota', 'alle=25:00'));
  AssertEquals('Richiesta non valida: il parametro «Entro» non è una data con l''ora (AAAA-MM-GGTHH:MM).', Get('/prenota', 'entro=2026-12-19'));
  AssertEquals('Richiesta non valida: il parametro «Nascita» non è una data (AAAA-MM-GG).', Get('/prenota', 'nascita=2026-13-01'));
  { il controller può rispondere a modo suo }
  AssertEquals('no: il parametro «Id» non è un numero intero', Get('/chiuse/x', 'chiave=si'));
  AssertEquals(422, FResponse.StatusCode);
  AssertEquals('scheda 5 (Scheda)', Get('/chiuse/5', 'chiave=si'));
end;

function TControllerTests.Refused(const Method, Pattern, TypeName, Action: string): string;
begin
  Result := '';
  try
    FRegistry.AddAction(Method, Pattern, TypeName, Action);
  except
    on E: Exception do
      Result := E.Message;
  end;
end;

{ Su un registro suo: quello del programma di prova è già chiuso. }
procedure TControllerTests.ActionsAreRegisteredByName;
var
  Message: string;
begin
  FRegistry := TPspBeanRegistry.Create();
  FRegistry.ProvideActions(PspBeans().FindActions('TCtlAzioni'));
  FRegistry.AddAction('GET', '/azioni', 'TCtlAzioni', 'Elenco');
  FRegistry.AddAction('POST', '/azioni', 'TCtlAzioni', 'Salva');
  FRegistry.AddController('/tutto', TCtlTutto);
  AssertEquals(3, FRegistry.ControllerCount());
  AssertEquals('PspBeans.AddAction: metodo non ammesso (GET, POST, PUT, PATCH, DELETE): get',
    Refused('get', '/nuovo', 'TCtlAzioni', 'Elenco'));
  AssertEquals('PspBeans.AddAction: metodo non ammesso (GET, POST, PUT, PATCH, DELETE): HEAD',
    Refused('HEAD', '/nuovo', 'TCtlAzioni', 'Elenco'));
  Message := Refused('GET', '/nuovo', 'TCtlProva', 'Get');
  AssertTrue(Message, StartsStr('PspBeans.AddAction: la classe TCtlProva non ha azioni descritte dal generatore', Message));
  AssertEquals('PspBeans.AddAction: TCtlAzioni non ha un''azione «Manca» (un metodo published)',
    Refused('GET', '/nuovo', 'tctlazioni', 'Manca'));
  { stesso modello: una volta per metodo, e non insieme a un controller intero }
  AssertEquals('PspBeans.AddAction: indirizzo già registrato: GET /azioni', Refused('GET', '/azioni', 'TCtlAzioni', 'Scheda'));
  AssertEquals('PspBeans.AddAction: indirizzo già registrato: POST /tutto', Refused('POST', '/tutto', 'TCtlAzioni', 'Salva'));
  Message := '';
  try
    FRegistry.AddController('/azioni', TCtlTutto);
  except
    on E: Exception do
      Message := E.Message;
  end;
  AssertEquals('PspBeans.AddController: indirizzo già registrato: /azioni', Message);
  AssertEquals(3, FRegistry.ControllerCount());
  { e dopo l'avvio del server non si registra più }
  Message := '';
  try
    PspBeans().AddAction('GET', '/tardi', 'TCtlAzioni', 'Elenco');
  except
    on E: Exception do
      Message := E.Message;
  end;
  AssertEquals('PspBeans.AddAction: gli oggetti si registrano prima di avviare il server', Message);
end;

{ testactionsgen.pas è in archivio: dev'essere ciò che il generatore scrive oggi da
  testcontrollers.pas. Se fallisce: tools/pspbeans --unit=testactionsgen
  --output=src/test/pascal/testactionsgen.pas src/test/pascal/testcontrollers.pas }
procedure TControllerTests.TheActionBindingIsCurrent;
var
  Sources: TList<TPspBeanSource>;
  Source: TPspBeanSource;
  Output, Problem: string;
begin
  Sources := TList<TPspBeanSource>.Create();
  Source := TPspBeanSource.Create();
  Source.FileName := 'testcontrollers.pas';
  Source.Text := PspReadFile('src/test/pascal/testcontrollers.pas');
  if Source.Text = '' then
    Source.Text := PspReadFile('../src/test/pascal/testcontrollers.pas');
  if Source.Text = '' then
    Source.Text := PspReadFile('motore/src/test/pascal/testcontrollers.pas');
  AssertTrue('testcontrollers.pas non si legge', Source.Text <> '');
  Sources.Add(Source);
  AssertTrue(PspGenerateBeans(Sources, 'testactionsgen', Output, Problem));
  AssertEquals('', Problem);
  AssertTrue('testactionsgen.pas va rifatta col generatore', (Output = PspReadFile('src/test/pascal/testactionsgen.pas'))
    or (Output = PspReadFile('../src/test/pascal/testactionsgen.pas'))
    or (Output = PspReadFile('motore/src/test/pascal/testactionsgen.pas')));
  { ciò che in un controller non può essere un'azione si scopre qui, compilando il sito }
  Sources := TList<TPspBeanSource>.Create();
  Source := TPspBeanSource.Create();
  Source.FileName := 'sbagliato.pas';
  Source.Text := 'unit sbagliato; interface type TCtlBase = class(TPspController) end; '
    + 'TCtlSbagliato = class(TCtlBase) published function Quanti: Int; end; implementation end.';
  Sources.Add(Source);
  AssertTrue(not PspGenerateBeans(Sources, 'x', Output, Problem));
  AssertEquals('sbagliato.pas: TCtlSbagliato.Quanti: nella sezione published di un controller stanno le azioni, che sono procedure, e le proprietà che il file del sito riempie', Problem);
  Source.Text := 'unit sbagliato; interface type TCtlSbagliato = class(TPspController) published procedure Scheda(Id: Int; Quanto: Currency); end; implementation end.';
  AssertTrue(not PspGenerateBeans(Sources, 'x', Output, Problem));
  AssertEquals('sbagliato.pas: TCtlSbagliato.Scheda: il tipo «Currency» del parametro «Quanto» non è ammesso in un''azione (interi, Boolean, string, Float64, TDate, TTime, TDateTime, oppure una classe che deriva da TPspRequestData, descritta al generatore)', Problem);
  { un tipo enumerato è ammesso nelle proprietà e nei metodi delle classi, non come argomento di un'azione }
  Source.Text := 'unit sbagliato; interface type TTinta = (rosso, verde); TCtlSbagliato = class(TPspController) published procedure Scheda(Tinta: TTinta); end; implementation end.';
  AssertTrue(not PspGenerateBeans(Sources, 'x', Output, Problem));
  AssertEquals('sbagliato.pas: TCtlSbagliato.Scheda: il tipo «TTinta» del parametro «Tinta» non è ammesso in un''azione (interi, Boolean, string, Float64, TDate, TTime, TDateTime, oppure una classe che deriva da TPspRequestData, descritta al generatore)', Problem);
  { i nomi di un tipo enumerato li chiede l'unità generata: può avere un punto nel nome (fino a
    dicembre 2026 Blaise li sbagliava da un'unità così, e questa, che ha un punto, li chiede) }
  Source.Text := 'unit colorato; interface type TTinta = (rosso, verde); TColorato = class(TPspBean) published property Tinta: TTinta read FTinta; end; implementation end.';
  AssertTrue(PspGenerateBeans(Sources, 'sito.beans', Output, Problem));
  AssertEquals('', Problem);
  AssertEquals('urAlta|urSubito', TUrgenza.NameOf(urAlta) + '|' + TUrgenza.NameOf(urSubito));
  { una richiesta porta date e ore scritte, non un punto nel tempo }
  Source.Text := 'unit sbagliato; interface type TCtlSbagliato = class(TPspController) published procedure Scheda(Quando: TInstant); end; implementation end.';
  AssertTrue(not PspGenerateBeans(Sources, 'x', Output, Problem));
  AssertTrue(Problem, Pos('il parametro «Quando» è un TInstant', Problem) >= 0);
  { il modello che si salva nella base non può fare da argomento: solo una classe nata per il modulo }
  Source.Text := 'unit sbagliato; interface type TUtenteVero = class(TPspBean) end; TCtlSbagliato = class(TPspController) published procedure Salva(Dati: TUtenteVero); end; implementation end.';
  AssertTrue(not PspGenerateBeans(Sources, 'x', Output, Problem));
  AssertTrue(Problem, Pos('la classe «TUtenteVero» del parametro «Dati» non deriva da TPspRequestData', Problem) >= 0);
  Source.Text := 'unit giusto; interface type TDatiBase = class(TPspRequestData) end; TDatiUtente = class(TDatiBase) end; TCtlGiusto = class(TPspController) published procedure Salva(Dati: TDatiUtente); end; implementation end.';
  AssertTrue(Problem, PspGenerateBeans(Sources, 'x', Output, Problem));
  Source.Text := 'unit sbagliato; interface type TCtlAltro = class(TPspController) end; TCtlSbagliato = class(TPspController) published procedure Scheda(Altro: TCtlAltro); end; implementation end.';
  AssertTrue(not PspGenerateBeans(Sources, 'x', Output, Problem));
  AssertTrue(Problem, Pos('il tipo «TCtlAltro» del parametro «Altro» non è ammesso', Problem) >= 0);
  Source.Text := 'unit sbagliato; interface type TCtlSbagliato = class(TPspController) published procedure Scheda(var Id: Int); end; implementation end.';
  AssertTrue(not PspGenerateBeans(Sources, 'x', Output, Problem));
  AssertTrue(Problem, Pos('i parametri passano solo per valore', Problem) >= 0);
  { un controller senza metodi published non ha azioni, ma il file del sito lo può nominare }
  Source.Text := 'unit solito; interface type TCtlSolito = class(TPspController) protected procedure Get; override; end; implementation end.';
  AssertTrue(Problem, PspGenerateBeans(Sources, 'x', Output, Problem));
  AssertTrue(Pos('TCtlSolito_Actions', Output) < 0);
  AssertTrue(Pos('PspBeans().ProvideWiring(TCtlSolito_Wiring.Create());', Output) >= 0);
  { un'unità senza nulla che il generatore conosca }
  Source.Text := 'unit vuota; interface type TQualunque = class end; implementation end.';
  AssertTrue(not PspGenerateBeans(Sources, 'x', Output, Problem));
  AssertEquals('nessuna classe che derivi da TPspBean nella parte interface delle unità date', Problem);
  { una proprietà published che il file del sito non saprebbe riempire }
  Source.Text := 'unit sbagliato; interface type TCtlSbagliato = class(TPspController) published property Quando: TDate read FQuando write FQuando; end; implementation end.';
  AssertTrue(not PspGenerateBeans(Sources, 'x', Output, Problem));
  AssertTrue(Problem, StartsStr('sbagliato.pas: TCtlSbagliato.Quando: il tipo «TDate» non è ammesso in una proprietà che il file del sito riempie', Problem));
  Source.Text := 'unit sbagliato; interface type TAltra = class end; TCtlSbagliato = class(TPspController) published property Altra: TAltra read FAltra write FAltra; end; implementation end.';
  AssertTrue(not PspGenerateBeans(Sources, 'x', Output, Problem));
  AssertTrue(Problem, StartsStr('sbagliato.pas: TCtlSbagliato.Altra: il tipo «TAltra» non è ammesso', Problem));
end;

{ Come fa il server quando a un indirizzo non c'è nulla: la voce del dispatcher per il 404. }
function TControllerTests.Missing(const Method, Path, Query: string): string;
begin
  Result := Central(FEngine.Dispatcher.MissingEntry(), Method, Path, Query);
end;

{ Esegue una voce che il dispatcher ha creato per la classe degli errori del sito. }
function TControllerTests.Central(Entry: TPspControllerEntry; const Method, Path, Query: string): string;
var
  Request: TPspPageRequest;
  Index: Int;
begin
  Request := TPspPageRequest.Create();
  Request.Method := Method;
  Request.Path := Path;
  Request.QueryString := Query;
  PspParsePairs(Query, Request.Query);
  for Index := 0 to FCookies.Names.Count - 1 do
    Request.Cookies.Add(FCookies.Names[Index], FCookies.Values[Index]);
  AssertTrue('il sito di prova ha una classe degli errori', Entry <> nil);
  FResponse := TPspPageResponse.Create();
  FEngine.RenderController(Entry, Request, FResponse);
  Result := FResponse.Body;
end;

{ La classe degli errori del sito (SetErrorHandler): i 404 e le eccezioni dei controller. }
procedure TControllerTests.ErrorsAndNotFoundInOnePlace;
var
  Params: TPspPairs;
  Allowed, Message: string;
  Registry: TPspBeanRegistry;
begin
  { nessun controller a quell'indirizzo, a qualunque profondità: risponde lei, con lo stato già 404 }
  Params := TPspPairs.Create();
  AssertTrue(FEngine.FindController('GET', '/nessuno/qui/sotto', Params, Allowed) = nil);
  AssertEquals('', Allowed);
  AssertEquals('qui non c''è nulla: GET', Missing('GET', '/nessuno/qui/sotto', ''));
  AssertEquals(404, FResponse.StatusCode);
  AssertEquals('Not Found', FResponse.StatusText);
  AssertEquals('qui non c''è nulla: POST', Missing('POST', '/nessuno', ''));
  AssertEquals(404, FResponse.StatusCode);
  { con una vista e con gli intercettori attorno, come un controller }
  AssertEquals('[prima][dopo: vista si]testa:[non trovata] ', Missing('GET', '/nessuno', 'vista=si&guardia=dopo'));
  AssertEquals(404, FResponse.StatusCode);
  AssertEquals('fermato', Missing('GET', '/nessuno', 'guardia=ferma'));
  AssertEquals(403, FResponse.StatusCode);
  Missing('GET', '/zona/qui/sotto', '');
  AssertEquals('si', HeaderOf('X-Zona'));
  { un'eccezione di un controller: prima il suo OnError, poi lei; se nemmeno lei, 500 come sempre }
  AssertEquals('TCtlProva: errore di esecuzione: guasto del controller', ErrorOf('/ctl/errore', ''));
  AssertEquals('centrale: TCtlProva: guasto del controller', Get('/ctl/errore', 'centrale=si'));
  AssertEquals(503, FResponse.StatusCode);
  AssertEquals('gestito: previsto', Get('/ctl/gestito', 'centrale=si'));
  AssertEquals(500, FResponse.StatusCode);
  { gli After girano anche dopo un errore gestito da lei }
  AssertEquals('[prima]centrale: TCtlProva: guasto del controller[dopo: vista no]', Get('/ctl/errore', 'centrale=si&guardia=dopo'));
  { anche un'azione }
  AssertEquals('centrale: TCtlAzioni: azione rotta', Get('/azioni/13', 'centrale=si'));
  { il metodo che l'indirizzo non ha: stato e Allow già messi, a lei la pagina }
  AssertTrue(FEngine.FindController('DELETE', '/azioni', Params, Allowed) = nil);
  AssertEquals('non ammesso, solo: ' + Allowed, Central(FEngine.Dispatcher.NotAllowedEntry(Allowed), 'DELETE', '/azioni', ''));
  AssertEquals(405, FResponse.StatusCode);
  AssertEquals('Method Not Allowed', FResponse.StatusText);
  AssertEquals(Allowed, HeaderOf('Allow'));
  AssertEquals('[prima]non ammesso, solo: GET, HEAD[dopo: vista no]',
    Central(FEngine.Dispatcher.NotAllowedEntry('GET, HEAD'), 'POST', '/azioni/7', 'guardia=dopo'));
  { una richiesta finita in errore: stato già 500, a lei la pagina }
  AssertEquals('qualcosa non ha funzionato (vista.psp riga 3)',
    Central(FEngine.Dispatcher.PageFailedEntry('vista.psp riga 3'), 'GET', '/ctl/errore', 'pagina=si'));
  AssertEquals(500, FResponse.StatusCode);
  { se non la gestisce, o fallisce a sua volta, la voce solleva: il server risponde come sempre,
    e il suo Failed non è chiamato per un errore suo }
  Message := '';
  try
    Central(FEngine.Dispatcher.PageFailedEntry('errore di prima'), 'GET', '/ctl/errore', 'centrale=si');
  except
    on E: Exception do
      Message := E.Message;
  end;
  AssertEquals('TErroriDiProva: errore di esecuzione: errore di prima', Message);
  Message := '';
  try
    Central(FEngine.Dispatcher.PageFailedEntry('errore di prima'), 'GET', '/ctl/errore', 'pagina=rotta&centrale=si');
  except
    on E: Exception do
      Message := E.Message;
  end;
  AssertEquals('TErroriDiProva: errore di esecuzione: anche la pagina d''errore è rotta', Message);
  { una sola per sito }
  Registry := TPspBeanRegistry.Create();
  AssertTrue(not Registry.HasErrorHandler());
  Registry.SetErrorHandler(TErroriDiProva);
  AssertTrue(Registry.HasErrorHandler());
  Message := '';
  try
    Registry.SetErrorHandler(TErroriDiProva);
  except
    on E: Exception do
      Message := E.Message;
  end;
  AssertEquals('PspBeans.SetErrorHandler: la classe degli errori del sito è già stata scelta', Message);
end;

{ Un sito consegna la sua classe di dispatcher: vale per i motori creati dopo. }
procedure TControllerTests.TheDispatcherCanBeReplaced;
begin
  AssertEquals('scritto dal controller', Get('/ctl/scrive', ''));
  PspSetDispatcher(TDispatcherDiProva);
  try
    FEngine := TPspEngine.Create(FRoot);
    FEngine.ViewRoot := FViews;
    { il passo «invoca» riscritto, poi quello di sempre }
    AssertEquals('[TCtlProva]scritto dal controller', Get('/ctl/scrive', ''));
    { ciò che il controller scrive, compreso il dispatcher, viene prima della vista }
    AssertEquals('[TCtlProva]testa:[dal controller] in sessione', Get('/ctl/vista', ''));
    { il passo «errore» riscritto: prima il controller, poi il dispatcher }
    AssertEquals('[TCtlProva]gestito: previsto', Get('/ctl/gestito', ''));
    AssertEquals('[TCtlProva]dal dispatcher: guasto del controller', Get('/ctl/errore', ''));
    AssertEquals(500, FResponse.StatusCode);
    { trovare l'indirizzo resta quello di sempre }
    AssertTrue(FEngine.MatchController('/ctl/a/b', TPspPairs.Create()) = nil);
  finally
    PspSetDispatcher(TPspDispatcher);
  end;
  FEngine := TPspEngine.Create(FRoot);
  AssertEquals('scritto dal controller', Get('/ctl/scrive', ''));
end;

procedure TControllerTests.ErrorsOfControllersAndViews;
var
  Message: string;
begin
  AssertEquals('TCtlProva: errore di esecuzione: guasto del controller', ErrorOf('/ctl/errore', ''));
  { OnError dice «gestita»: la risposta è la sua }
  AssertEquals('gestito: previsto', Get('/ctl/gestito', ''));
  AssertEquals(500, FResponse.StatusCode);
  AssertEquals('TCtlProva: errore di esecuzione: la vista non esiste o non è una pagina del sito: non-esiste',
    ErrorOf('/ctl/manca', ''));
  AssertEquals('TCtlProva: errore di esecuzione: Controller.View: nome di vista non valido: ../segreta',
    ErrorOf('/ctl/nome', ''));
  AssertEquals('TCtlProva: errore di esecuzione: Controller.Bean: nessun oggetto registrato col nome «Nessuno»',
    ErrorOf('/ctl/oggetto', ''));
  { un errore dentro la vista: col suo file e la sua riga }
  Message := ErrorOf('/ctl/rotta', '');
  AssertTrue(Message, Pos('/viste/rotta.psp(2,', Message) >= 0);
  AssertTrue(Message, Pos('errore di esecuzione', Message) >= 0);
  { una vista della radice che non c'è, o che non è una pagina }
  Save(FRoot + '/vista-radice.psp', '<% Write(Sconosciuta); %>');
  Message := ErrorOf('/ctl/radice', '');
  AssertTrue(Message, Pos('vista-radice.psp(1,', Message) >= 0);
  AssertTrue(Message, Pos('errore di compilazione', Message) >= 0);
  { senza cartella delle viste una vista per nome è un errore; quelle della radice no }
  FEngine.ViewRoot := '';
  AssertEquals('TCtlProva: errore di esecuzione: nessuna cartella delle viste (opzione --views): mostra',
    ErrorOf('/ctl/vista', ''));
  Save(FRoot + '/vista-radice.psp', 'radice');
  AssertEquals('radice', Get('/ctl/radice', ''));
end;

procedure TControllerTests.Interceptors;
begin
  { Before che dice di no: il controller non gira, la risposta è quella dell'intercettore }
  AssertEquals('fermato', Get('/ctl/vista', 'guardia=ferma'));
  AssertEquals(403, FResponse.StatusCode);
  AssertEquals('', Get('/ctl/vista', 'guardia=rimanda'));
  AssertEquals(302, FResponse.StatusCode);
  AssertEquals('/ingresso', HeaderOf('Location'));
  { After gira dopo il controller e prima della vista, e sa se c'è una vista }
  AssertEquals('[prima][dopo: vista si]testa:[dal controller] in sessione', Get('/ctl/vista', 'guardia=dopo'));
  AssertEquals('[prima]scritto dal controller[dopo: vista no]', Get('/ctl/scrive', 'guardia=dopo'));
  AssertEquals('[dopo: vista no]', Get('/ctl/rimanda', 'guardia=dopo'));
  { anche dopo un errore che OnError ha gestito }
  AssertEquals('[prima]gestito: previsto[dopo: vista no]', Get('/ctl/gestito', 'guardia=dopo'));
  { quello legato a un indirizzo: lì e sotto, non dove il nome comincia soltanto uguale }
  AssertEquals('tutto: GET ', Get('/zona', ''));
  AssertEquals('si', HeaderOf('X-Zona'));
  AssertEquals('tutto: GET dentro', Get('/zona/dentro', ''));
  AssertEquals('si', HeaderOf('X-Zona'));
  AssertEquals('tutto: GET ', Get('/zonale', ''));
  AssertEquals('', HeaderOf('X-Zona'));
  Get('/tutto', '');
  AssertEquals('', HeaderOf('X-Zona'));
  try
    PspBeans().AddInterceptorFor('zona', TGuardiaZona);
    Fail('indirizzo senza barra accettato');
  except
    on E: Exception do
      AssertTrue(E.Message, Pos('comincia con /', E.Message) >= 0);
  end;
end;

procedure TControllerTests.FlashAndSession;
var
  Before: string;
begin
  { un valore per la richiesta dopo: si legge una volta }
  Get('/ctl/flash', '');
  AssertEquals(302, FResponse.StatusCode);
  AssertEquals('[salvato]', Get('/ctl/leggeflash', ''));
  AssertEquals('[]', Get('/ctl/leggeflash', ''));
  { la sessione rinnovata: identificativo nuovo, stessi valori }
  Get('/ctl/rinnova', '');
  Before := FCookies.First('PSPSESSIONID');
  AssertTrue(Before <> '');
  AssertEquals('[ada]', Get('/ctl/chi', ''));
  Get('/ctl/rinnova', '');
  AssertTrue('identificativo cambiato', FCookies.First('PSPSESSIONID') <> Before);
  AssertEquals('[ada]', Get('/ctl/chi', ''));
end;

{ pspauth: l'accesso con nome e parola, tenuto nella sessione. }
procedure TControllerTests.WhoIsLoggedIn;
var
  Before: string;
begin
  VersioneDiAda := 1;
  AvvisiDiAccesso := '';
  AssertEquals('nessuno', Get('/accesso/chi', ''));
  AssertEquals('leggere chi è entrato non apre una sessione', '', FCookies.First('PSPSESSIONID'));
  { parola sbagliata, nome che non c'è, utente non attivo: la stessa risposta }
  AssertEquals('rifiutato', Get('/accesso/entra', 'nome=ada&parola=sbagliata'));
  AssertEquals('rifiutato', Get('/accesso/entra', 'nome=bea&parola=segreta'));
  AssertEquals('nessuno', Get('/accesso/chi', ''));
  { una sessione di prima dell'ingresso: all'ingresso l'identificativo cambia }
  Get('/ctl/rinnova', '');
  Before := FCookies.First('PSPSESSIONID');
  AssertTrue(Before <> '');
  AssertEquals('entrato ada', Get('/accesso/entra', 'nome=+Ada+&parola=segreta'));
  AssertTrue('identificativo cambiato', FCookies.First('PSPSESSIONID') <> Before);
  AssertEquals('ada|1|amministratore|catalogo', Get('/accesso/chi', ''));
  { la parola cambiata da dentro: questa sessione resta, con un identificativo nuovo }
  Before := FCookies.First('PSPSESSIONID');
  AssertEquals('tenuta', Get('/accesso/tieni', ''));
  AssertTrue('identificativo cambiato', FCookies.First('PSPSESSIONID') <> Before);
  AssertEquals('ada|1|amministratore|catalogo', Get('/accesso/chi', ''));
  { la parola cambia altrove (la versione cresce): la sessione non vale più, nemmeno se torna com'era }
  VersioneDiAda := 3;
  AssertEquals('nessuno', Get('/accesso/chi', ''));
  VersioneDiAda := 1;
  AssertEquals('nessuno', Get('/accesso/chi', ''));
  { dentro e fuori; un ingresso riuscito azzera il conto dei tentativi }
  AssertEquals('entrato ada', Get('/accesso/entra', 'nome=ada&parola=segreta'));
  Before := FCookies.First('PSPSESSIONID');
  AssertEquals('uscito', Get('/accesso/esci', ''));
  AssertTrue('identificativo cambiato', FCookies.First('PSPSESSIONID') <> Before);
  AssertEquals('nessuno', Get('/accesso/chi', ''));
  AssertEquals('uscito', Get('/accesso/esci', ''));
  { tre tentativi per indirizzo: al quarto la parola non si guarda più, nemmeno quella giusta }
  AssertEquals('rifiutato', Get('/accesso/entra', 'nome=ada&parola=uno'));
  AssertEquals('rifiutato', Get('/accesso/entra', 'nome=nessuno&parola=due'));
  AssertEquals('rifiutato', Get('/accesso/entra', 'nome=&parola=tre'));
  AssertEquals('troppi', Get('/accesso/entra', 'nome=ada&parola=segreta'));
  AssertEquals('nessuno', Get('/accesso/chi', ''));
  AssertEquals('?ada?bea+ada+ada-ada?ada?nessuno?!ada', AvvisiDiAccesso);
  { uno per richiesta: per tutto il server direbbe a tutti lo stesso utente }
  AssertEquals('sito.xml: <bean id="a" class="TAccessoProva" scope="singleton">: TAccessoProva dice chi è entrato in una richiesta: non può essere singleton',
    ContextProblem('<bean id="a" class="TAccessoProva" scope="singleton"/>'));
end;

{ <protect> nel file del sito: chi non è entrato, chi non ha il ruolo, le API. }
procedure TControllerTests.ProtectedAddresses;
begin
  VersioneDiAda := 1;
  { chi non è entrato: un browser va alla pagina d'accesso, chi parla JSON riceve 401 }
  AssertEquals('', Get('/riservata/casa', ''));
  AssertEquals(302, FResponse.StatusCode);
  AssertEquals('/accesso/chi', HeaderOf('Location'));
  FAccept := 'application/json';
  AssertEquals(PspProblemJson(401, 'Unauthorized', 'Serve l''accesso.'), Get('/riservata/casa', ''));
  AssertEquals(401, FResponse.StatusCode);
  FAccept := '';
  { l'indirizzo lasciato aperto, e quelli fuori dalla regola }
  AssertEquals('tutto: GET aperta', Get('/riservata/aperta', ''));
  AssertEquals('nessuno', Get('/accesso/chi', ''));
  { un indirizzo che non c'è, sotto la regola: non dice che non c'è }
  Missing('GET', '/riservata/non/esiste', '');
  AssertEquals(302, FResponse.StatusCode);
  { un file o una pagina della radice (il server li serve prima dei controller): fuori dalle regole
    non c'è cancello, sotto una regola sì, anche se l'indirizzo è scritto in un altro modo }
  AssertTrue('fuori dalle regole', FEngine.Dispatcher.GateEntry('/libera/nota.txt', '/libera/nota.txt', 'GET') = nil);
  Central(FEngine.Dispatcher.GateEntry('/riservata/nota.txt', '/riservata/nota.txt', 'GET'), 'GET', '/riservata/nota.txt', '');
  AssertEquals(302, FResponse.StatusCode);
  AssertEquals('/accesso/chi', HeaderOf('Location'));
  AssertTrue('chi non è entrato non passa', not FResponse.GatePassed);
  Central(FEngine.Dispatcher.GateEntry('/riservata%2Fnota.txt', '/riservata/nota.txt', 'GET'), 'GET', '/riservata%2Fnota.txt', '');
  AssertEquals(302, FResponse.StatusCode);
  AssertTrue('nemmeno scrivendolo in un altro modo', not FResponse.GatePassed);
  { dove voleva andare: la regola lo ricorda, e lo si riprende una volta sola }
  AssertEquals('', Get('/riservata/casa', 'pagina=2'));
  AssertEquals(302, FResponse.StatusCode);
  AssertEquals('/riservata/casa?pagina=2', Get('/accesso/torna', ''));
  AssertEquals('/casa', Get('/accesso/torna', ''));
  { mai un indirizzo che porta fuori dal sito }
  Get('/accesso/ricorda', 'dove=/dentro/al/sito');
  AssertEquals('/dentro/al/sito', Get('/accesso/torna', ''));
  Get('/accesso/ricorda', 'dove=//altrove.example/x');
  AssertEquals('/casa', Get('/accesso/torna', ''));
  Get('/accesso/ricorda', 'dove=https://altrove.example/x');
  AssertEquals('/casa', Get('/accesso/torna', ''));
  Get('/accesso/ricorda', 'dove=/%5Caltrove.example');
  AssertEquals('/casa', Get('/accesso/torna', ''));
  { entrata: ada è amministratore e catalogo; ciò che voleva resta dopo l'ingresso }
  Get('/riservata/capi', '');
  AssertEquals('entrato ada', Get('/accesso/entra', 'nome=ada&parola=segreta'));
  AssertEquals('/riservata/capi', Get('/accesso/torna', ''));
  AssertEquals('tutto: GET casa', Get('/riservata/casa', ''));
  AssertEquals('tutto: GET capi', Get('/riservata/capi', ''));
  AssertEquals('qui non c''è nulla: GET', Missing('GET', '/riservata/non/esiste', ''));
  { il file della radice: chi è entrato passa, e la risposta resta al server; senza il ruolo no }
  AssertEquals('', Central(FEngine.Dispatcher.GateEntry('/riservata/nota.txt', '/riservata/nota.txt', 'GET'), 'GET', '/riservata/nota.txt', ''));
  AssertTrue('chi è entrato passa', FResponse.GatePassed);
  AssertEquals('vietato: /riservata/ordini', Central(FEngine.Dispatcher.GateEntry('/riservata/ordini/elenco.pdf', '/riservata/ordini/elenco.pdf', 'GET'), 'GET', '/riservata/ordini/elenco.pdf', ''));
  AssertEquals(403, FResponse.StatusCode);
  AssertTrue('senza il ruolo non passa', not FResponse.GatePassed);
  { senza il ruolo: 403 dalla classe degli errori del sito, o in JSON }
  AssertEquals('vietato: /riservata/ordini', Get('/riservata/ordini', ''));
  AssertEquals(403, FResponse.StatusCode);
  FAccept := 'application/json';
  AssertEquals(PspProblemJson(403, 'Forbidden', 'Accesso non consentito.'), Get('/riservata/ordini', ''));
  AssertEquals(403, FResponse.StatusCode);
  FAccept := '';
  { un'API: la sessione del browser lì non dice chi è (il token dei moduli non c'è) }
  AssertEquals(PspProblemJson(401, 'Unauthorized', 'Serve l''accesso.'), Get('/api/chiusa', ''));
  AssertEquals(401, FResponse.StatusCode);
  AssertEquals('Bearer', HeaderOf('WWW-Authenticate'));
  { uscita: di nuovo fuori }
  AssertEquals('uscito', Get('/accesso/esci', ''));
  Get('/riservata/capi', '');
  AssertEquals(302, FResponse.StatusCode);
  { all'avvio: serve chi dice chi è entrato, e uno solo }
  AssertEquals('<protect> vuole un oggetto che dica chi è entrato: una classe che deriva da TPspAuth, dichiarata con <bean id="…" class="…"/>',
    ContextProblem('<protect path="/x"/>'));
  AssertEquals('', ContextProblem('<bean id="a" class="TAccessoProva"/><protect path="/x" role="uno due" login="/x/entra" except="/x/a, /x/b"/>'));
  AssertEquals('più di un oggetto dice chi è entrato (classi che derivano da TPspAuth): ne serve uno solo',
    ContextProblem('<bean id="a" class="TAccessoProva"/><bean id="b" class="TAccessoProva"/>'));
  AssertEquals('sito.xml: <protect path="x">: PspBeans.AddProtection: l''indirizzo comincia con una sola «/» e non ha spazi: x',
    ContextProblem('<protect path="x"/>'));
  AssertEquals('sito.xml: <protect path="/x" login="//altrove.example">: PspBeans.AddProtection: l''indirizzo d''accesso comincia con una sola «/» e non ha spazi: //altrove.example',
    ContextProblem('<protect path="/x" login="//altrove.example"/>'));
  AssertEquals('sito.xml: <protect path="/x" ruolo="a">: attributo sconosciuto «ruolo» (ammessi: path role login except methods scope)',
    ContextProblem('<protect path="/x" ruolo="a"/>'));
end;

{ I token personali: nascono da dentro, valgono solo sugli indirizzi API, hanno ambito e scadenza,
  si revocano, e cadono quando l'utente cambia parola. }
procedure TControllerTests.TokensForApis;
var
  Token, Solo, Terzo, Guasto: string;
  Giro: Int;
begin
  VersioneDiAda := 1;
  AvvisiDiAccesso := '';
  AssertEquals('pronta', Get('/accesso/prepara', ''));
  { da fuori non si chiede un token }
  AssertEquals('errore: IssueToken: serve essere entrati', Get('/accesso/gettone', 'nome=ci&ambito=lettura&giorni=0'));
  AssertEquals('entrato ada', Get('/accesso/entra', 'nome=ada&parola=segreta'));
  AssertEquals('errore: il nome del token ha da 1 a 100 caratteri', Get('/accesso/gettone', 'nome=+&ambito=lettura&giorni=0'));
  AssertEquals('errore: un ambito è fatto di lettere, cifre e - _ . : (tutto!)', Get('/accesso/gettone', 'nome=ci&ambito=tutto!&giorni=0'));
  AssertEquals('errore: i giorni di vita vanno da 0 (senza scadenza) a 3660', Get('/accesso/gettone', 'nome=ci&ambito=&giorni=-1'));
  Token := Get('/accesso/gettone', 'nome=CI&ambito=Lettura,+scrittura+lettura&giorni=30');
  AssertEquals(69, Length(Token));
  AssertEquals('psp_', Copy(Token, 0, 4));
  Solo := Get('/accesso/gettone', 'nome=solo+lettura&ambito=lettura&giorni=0');
  AssertEquals(69, Length(Solo));
  AssertEquals('CI|lettura scrittura|trenta giorni;solo lettura|lettura|mai;', Get('/accesso/gettoni', ''));
  { su un indirizzo API la sessione non conta, il token sì }
  AssertEquals('nessuno', Get('/servizio/chi', ''));
  FBearer := Token;
  AssertEquals('ada|1|amministratore|catalogo|token|scrittura', Get('/servizio/chi', ''));
  AssertEquals('ada|1|amministratore|catalogo|token|scrittura', Ask('POST', '/servizio/scrivi', '', '{"a":1}'));
  AssertEquals('ada|1|amministratore|catalogo|token|scrittura', Ask('DELETE', '/servizio/chi', '', ''));
  { fuori dalle API un token non dice nulla: lì vale la sessione, e un token non ne fa nascere altri }
  AssertEquals('ada|1|amministratore|catalogo', Get('/accesso/chi', ''));
  { senza l'ambito: 403; senza token: 401 }
  FBearer := Solo;
  AssertEquals('ada|1|amministratore|catalogo|token', Get('/servizio/chi', ''));
  AssertEquals(PspProblemJson(403, 'Forbidden', 'Il token non ha l''ambito richiesto.'), Ask('POST', '/servizio/scrivi', '', '{"a":1}'));
  AssertEquals(403, FResponse.StatusCode);
  FBearer := '';
  AssertEquals(PspProblemJson(401, 'Unauthorized', 'Serve l''accesso.'), Ask('POST', '/servizio/scrivi', '', '{"a":1}'));
  AssertEquals(PspProblemJson(401, 'Unauthorized', 'Serve l''accesso.'), Ask('DELETE', '/servizio/chi', '', ''));
  AssertEquals('Bearer', HeaderOf('WWW-Authenticate'));
  { un segreto sbagliato, una forma sbagliata }
  if Token[68] = 48 then
    Guasto := Copy(Token, 0, 68) + '1'
  else
    Guasto := Copy(Token, 0, 68) + '0';
  FBearer := Guasto;
  AssertEquals('nessuno', Get('/servizio/chi', ''));
  FBearer := 'chiave-di-prova';
  AssertEquals('nessuno', Get('/servizio/chi', ''));
  { revocato: non vale più, e dall'elenco sparisce; uno di un altro non si revoca }
  FBearer := '';
  AssertEquals('si', Get('/accesso/revoca', 'quale=' + Copy(Solo, 4, 16)));
  AssertEquals('no', Get('/accesso/revoca', 'quale=' + Copy(Solo, 4, 16)));
  AssertEquals('CI|lettura scrittura|trenta giorni;', Get('/accesso/gettoni', ''));
  FBearer := Solo;
  AssertEquals('nessuno', Get('/servizio/chi', ''));
  { scaduto }
  FBearer := '';
  AssertEquals('1', Get('/accesso/scade', 'quale=' + Copy(Token, 4, 16)));
  FBearer := Token;
  AssertEquals('nessuno', Get('/servizio/chi', ''));
  { la pulizia toglie il revocato e lo scaduto, e solo quelli }
  FBearer := '';
  AssertEquals('2', Get('/accesso/pulisci', ''));
  AssertEquals('0', Get('/accesso/pulisci', ''));
  AssertEquals('', Get('/accesso/gettoni', ''));
  { la parola cambia: i token di prima non valgono più }
  Terzo := Get('/accesso/gettone', 'nome=terzo&ambito=&giorni=1');
  FBearer := Terzo;
  AssertEquals('ada|1|amministratore|catalogo|token', Get('/servizio/chi', ''));
  VersioneDiAda := 2;
  AssertEquals('nessuno', Get('/servizio/chi', ''));
  VersioneDiAda := 1;
  { troppi token sbagliati dallo stesso indirizzo: poi non si guardano più, nemmeno quello giusto }
  FBearer := Guasto;
  for Giro := 1 to 8 do
    AssertEquals('nessuno', Get('/servizio/chi', ''));
  AssertEquals(PspProblemJson(429, 'Too Many Requests', 'Troppi token sbagliati da questo indirizzo: riprova più tardi.'),
    Ask('POST', '/servizio/scrivi', '', '{"a":1}'));
  AssertEquals(429, FResponse.StatusCode);
  AssertTrue('dice fra quanto', StrToIntDef(HeaderOf('Retry-After'), 0) > 0);
  FBearer := Terzo;
  AssertEquals('nessuno', Get('/servizio/chi', ''));
  Ask('POST', '/servizio/scrivi', '', '{"a":1}');
  AssertEquals(429, FResponse.StatusCode);
  { passato il tempo (qui: azzerato il conto) quello giusto vale di nuovo }
  FEngine.RateLimiter.Clear(PspAuthTokenRateKey);
  AssertEquals('ada|1|amministratore|catalogo|token', Get('/servizio/chi', ''));
  FBearer := '';
  AssertEquals('+ada*CI*solo lettura/ada*terzo', AvvisiDiAccesso);
  { nel file del sito }
  AssertEquals('sito.xml: <protect path="/x" methods="GET, COPY">: PspBeans.AddProtection: un metodo è GET, POST, PUT, PATCH o DELETE, non «COPY»',
    ContextProblem('<protect path="/x" methods="GET, COPY"/>'));
end;

{ I valori monouso di TPspAuth (IssueOnce): il collegamento per una parola nuova e simili. }
procedure TControllerTests.ValuesThatWorkOnce;
var
  Primo, Secondo, Terzo: string;
begin
  AssertEquals('pronta', Get('/accesso/prepara', ''));
  { non serve essere entrati }
  Primo := Get('/accesso/monouso', 'scopo=recupero&carico=7&minuti=30');
  AssertEquals(64, Length(Primo));
  { guardarlo non lo usa; vale per il suo scopo e basta }
  AssertEquals('vale: 7', Get('/accesso/guarda', 'scopo=recupero&valore=' + Primo));
  AssertEquals('vale: 7', Get('/accesso/guarda', 'scopo=recupero&valore=' + Primo));
  AssertEquals('non vale', Get('/accesso/guarda', 'scopo=invito&valore=' + Primo));
  AssertEquals('non vale', Get('/accesso/usa', 'scopo=invito&valore=' + Primo));
  AssertEquals('non vale', Get('/accesso/guarda', 'scopo=recupero&valore=' + Copy(Primo, 0, 63)));
  AssertEquals('non vale', Get('/accesso/guarda', 'scopo=recupero&valore='));
  { usato una volta, non vale più }
  AssertEquals('usato: 7', Get('/accesso/usa', 'scopo=recupero&valore=' + Primo));
  AssertEquals('non vale', Get('/accesso/usa', 'scopo=recupero&valore=' + Primo));
  AssertEquals('non vale', Get('/accesso/guarda', 'scopo=recupero&valore=' + Primo));
  { tutti quelli di un utente si tolgono insieme; quelli di un altro restano }
  Primo := Get('/accesso/monouso', 'scopo=recupero&carico=7&minuti=30');
  Secondo := Get('/accesso/monouso', 'scopo=recupero&carico=7&minuti=30');
  Terzo := Get('/accesso/monouso', 'scopo=recupero&carico=8&minuti=30');
  AssertTrue('ogni valore è diverso', Primo <> Secondo);
  AssertEquals('2', Get('/accesso/lascia', 'scopo=recupero&carico=7'));
  AssertEquals('non vale', Get('/accesso/guarda', 'scopo=recupero&valore=' + Secondo));
  AssertEquals('vale: 8', Get('/accesso/guarda', 'scopo=recupero&valore=' + Terzo));
  { scaduto non vale, e alla prossima emissione sparisce dalla tabella }
  AssertEquals('1', Get('/accesso/invecchia', ''));
  AssertEquals('non vale', Get('/accesso/guarda', 'scopo=recupero&valore=' + Terzo));
  AssertEquals('non vale', Get('/accesso/usa', 'scopo=recupero&valore=' + Terzo));
  Primo := Get('/accesso/monouso', 'scopo=recupero&carico=9&minuti=1');
  AssertEquals('0', Get('/accesso/lascia', 'scopo=recupero&carico=8'));
  AssertEquals('vale: 9', Get('/accesso/guarda', 'scopo=recupero&valore=' + Primo));
  { dati sbagliati }
  AssertEquals('errore: IssueOnce: lo scopo ha da 1 a 64 caratteri', Get('/accesso/monouso', 'scopo=+&carico=7&minuti=30'));
  AssertEquals('errore: IssueOnce: i minuti vanno da 1 a 525600 (un anno)', Get('/accesso/monouso', 'scopo=recupero&carico=7&minuti=0'));
end;

{ Un codice certamente sbagliato: quello giusto con la prima cifra cambiata. }
function WrongCode(const Right: string): string;
begin
  if Copy(Right, 0, 1) = '7' then
    Result := '3' + Copy(Right, 1, 5)
  else
    Result := '7' + Copy(Right, 1, 5);
end;

{ pspauth e psptotp: dopo la parola d'ordine, il codice a tempo. }
function StateOf(const Address: string): string;
var
  Mark: Int;
begin
  Result := '';
  Mark := Pos('&state=', Address);
  if Mark >= 0 then
    Result := Copy(Address, Mark + 7, 64);
end;

{ Entrare con un fornitore esterno (OpenID Connect): TPspAuth.ExternalBegin e LoginExternal, con un
  fornitore che non esce dal programma (testcontrollers.pas); il token d'identità lo prova oidc.tests.pas. }
procedure TControllerTests.EnteringFromAnotherProvider;
var
  Address, State, Wrong, Text: string;
begin
  SecondoFattoreAcceso := False;
  SecondoFattoreObbligatorio := False;
  AssertEquals('pronta', Get('/accesso/prepara', ''));
  Get('/accesso/esci', '');
  AvvisiDiAccesso := '';
  { un ritorno che nessuno ha chiesto }
  AssertEquals('rifiutato|ritorno dal fornitore senza una partenza da questa sessione', Get('/accesso/dal-fornitore', 'codice=ada&stato=abc'));
  Address := Get('/accesso/parti', '');
  AssertEquals('https://fornitore.example/entra?response_type=code&client_id=sito-di-prova'
    + '&redirect_uri=https%3A%2F%2Fsito.example%2Faccesso%2Ftorna&scope=openid%20email%20profile&state=', Copy(Address, 0, 170));
  State := StateOf(Address);
  AssertEquals(64, Length(State));
  AssertTrue(Address, Pos('&code_challenge_method=S256', Address) >= 0);
  { due partenze non hanno gli stessi valori }
  AssertTrue('state nuovo', StateOf(Get('/accesso/parti', '')) <> State);
  State := StateOf(Get('/accesso/parti', ''));
  { uno «state» che non è il nostro: rifiutato, e la partenza non vale più nemmeno con quello giusto }
  if Copy(State, 0, 1) = 'a' then
    Wrong := 'b' + Copy(State, 1, 63)
  else
    Wrong := 'a' + Copy(State, 1, 63);
  AssertEquals('rifiutato|ritorno dal fornitore con uno «state» che non è il nostro', Get('/accesso/dal-fornitore', 'codice=ada&stato=' + Wrong));
  AssertEquals('rifiutato|ritorno dal fornitore senza una partenza da questa sessione', Get('/accesso/dal-fornitore', 'codice=ada&stato=' + State));
  AssertEquals('nessuno', Get('/accesso/chi', ''));
  { il giro buono: il fornitore dice ada@example.com, verificato, e ada è un'utente del sito }
  UltimoGiro := '';
  State := StateOf(Get('/accesso/parti', ''));
  AssertEquals('entrato ada|', Get('/accesso/dal-fornitore', 'codice=ada&stato=' + State));
  AssertEquals('64/64', UltimoGiro);
  AssertTrue('è dentro', Get('/accesso/chi', '') <> 'nessuno');
  { lo stesso ritorno non vale due volte }
  AssertEquals('rifiutato|ritorno dal fornitore senza una partenza da questa sessione', Get('/accesso/dal-fornitore', 'codice=ada&stato=' + State));
  Get('/accesso/esci', '');
  AssertEquals('nessuno', Get('/accesso/chi', ''));
  { chi il sito non conosce non nasce da sé; un indirizzo non verificato non vale; un utente non attivo non entra }
  State := StateOf(Get('/accesso/parti', ''));
  AssertEquals('rifiutato|nessun utente del sito per chi arriva dal fornitore', Get('/accesso/dal-fornitore', 'codice=ignoto&stato=' + State));
  State := StateOf(Get('/accesso/parti', ''));
  AssertEquals('rifiutato|nessun utente del sito per chi arriva dal fornitore', Get('/accesso/dal-fornitore', 'codice=non-verificato&stato=' + State));
  State := StateOf(Get('/accesso/parti', ''));
  AssertEquals('rifiutato|utente non attivo', Get('/accesso/dal-fornitore', 'codice=bea&stato=' + State));
  { il fornitore rifiuta il codice, o non lo dà (chi ha detto di no alla sua pagina) }
  State := StateOf(Get('/accesso/parti', ''));
  AssertEquals('rifiutato|OpenID: scambio del codice: il fornitore ha risposto 400 (invalid_grant)', Get('/accesso/dal-fornitore', 'codice=guasto&stato=' + State));
  State := StateOf(Get('/accesso/parti', ''));
  AssertEquals('rifiutato|il fornitore non ha dato un codice', Get('/accesso/dal-fornitore', 'codice=&stato=' + State));
  AssertEquals('nessuno', Get('/accesso/chi', ''));
  { una partenza di più di dieci minuti fa }
  AssertEquals('fatto', Get('/accesso/partenza-vecchia', ''));
  AssertEquals('rifiutato|ritorno dal fornitore dopo più di dieci minuti', Get('/accesso/dal-fornitore', 'codice=ada&stato=stato-vecchio'));
  { il registro del sito ha saputo tutto, col nome che il fornitore ha detto quando l'ha detto, e da
    quale fornitore è arrivata chi è entrata (EnteredFrom) }
  AssertEquals('???+ada da https://fornitore.example?-ada?ignoto@example.com?ada@example.com?bea@example.com???', AvvisiDiAccesso);
  { il secondo fattore del sito vale anche per chi arriva da fuori: ada, che comanda, non è ancora dentro }
  SecondoFattoreAcceso := True;
  SecondoFattoreObbligatorio := True;
  State := StateOf(Get('/accesso/parti', ''));
  Text := Get('/accesso/dal-fornitore', 'codice=ada&stato=' + State);
  AssertTrue(Text, (Text = 'codice|') or (Text = 'attiva|'));
  AssertEquals('nessuno', Get('/accesso/chi', ''));
  Get('/accesso/esci', '');
  SecondoFattoreAcceso := False;
  SecondoFattoreObbligatorio := False;
end;

procedure TControllerTests.SecondFactorAfterThePassword;
var
  Secret, Bytes, Text, Code, Later: string;
  Moment: Int64;
  Index: Int;
  Backup: TList<String>;
begin
  SecondoFattoreAcceso := True;
  SecondoFattoreObbligatorio := False;
  AvvisiDiAccesso := '';
  AssertEquals('pronta', Get('/accesso/prepara', ''));
  { facoltativo: chi non l'ha attivato entra con la sola parola }
  AssertEquals('entrato ada', Get('/accesso/entra', 'nome=ada&parola=segreta'));
  AssertEquals('nessuno a metà|spento|0', Get('/accesso/fattore', ''));
  { lo attiva da dentro: il segreto è lo stesso finché non lo conferma }
  Secret := Get('/accesso/avvia', '');
  AssertEquals(32, Length(Secret));
  AssertEquals(Secret, Get('/accesso/avvia', ''));
  AssertEquals('otpauth://totp/Sito%20di%20prova:ada?secret=' + Secret + '&issuer=Sito%20di%20prova&algorithm=SHA1&digits=6&period=30',
    Get('/accesso/indirizzo', ''));
  AssertTrue('è Base32', PspBase32Decode(Secret, Bytes));
  Moment := InstantNow().ToUnixMillis() div 1000;
  Code := PspTotpCode(Bytes, Moment);
  AssertEquals('no', Get('/accesso/conferma', 'codice=' + WrongCode(Code)));
  AssertEquals('nessuno a metà|spento|0', Get('/accesso/fattore', ''));
  Text := Get('/accesso/conferma', 'codice=' + Code);
  AssertEquals('attivo: ', Copy(Text, 0, 8));
  AssertEquals(8 + 10 * 11 + 9, Length(Text));
  Backup := TList<String>.Create();
  for Index := 0 to 9 do
    Backup.Add(Copy(Text, 8 + 12 * Index, 11));
  AssertEquals('nessuno a metà|attivo|10', Get('/accesso/fattore', ''));
  AssertEquals('no', Get('/accesso/conferma', 'codice=' + Code));
  AssertEquals('errore: TotpBegin: il secondo fattore è già attivo (prima va tolto)', Get('/accesso/avvia', ''));
  AssertEquals('uscito', Get('/accesso/esci', ''));
  { ora la parola non basta: finché non dà il codice non è entrato }
  AssertEquals('codice', Get('/accesso/entra', 'nome=ada&parola=segreta'));
  AssertEquals('nessuno', Get('/accesso/chi', ''));
  AssertEquals('manca il codice a ada', Get('/accesso/fattore', ''));
  { chi è a metà strada non può rifarsi il segreto }
  AssertEquals('errore: TotpBegin: il secondo fattore è già attivo (prima va tolto)', Get('/accesso/avvia', ''));
  AssertEquals('rifiutato', Get('/accesso/codice', 'codice=' + WrongCode(Code)));
  AssertEquals('rifiutato', Get('/accesso/codice', 'codice='));
  { il codice dell'attivazione è già stato usato: non vale due volte }
  AssertEquals('rifiutato', Get('/accesso/codice', 'codice=' + Code));
  AssertEquals('nessuno', Get('/accesso/chi', ''));
  { quello del mezzo minuto dopo sì (scritto con uno spazio in mezzo, come lo mostrano le applicazioni) }
  Later := PspTotpCode(Bytes, Moment + 30);
  AssertEquals('entrato ada', Get('/accesso/codice', 'codice=' + Copy(Later, 0, 3) + '+' + Copy(Later, 3, 3)));
  AssertEquals('ada|1|amministratore|catalogo', Get('/accesso/chi', ''));
  AssertEquals('nessuno a metà|attivo|10', Get('/accesso/fattore', ''));
  AssertEquals('uscito', Get('/accesso/esci', ''));
  { un codice di riserva vale una volta }
  AssertEquals('codice', Get('/accesso/entra', 'nome=ada&parola=segreta'));
  AssertEquals('entrato ada', Get('/accesso/codice', 'codice=' + Backup[0]));
  AssertEquals('nessuno a metà|attivo|9', Get('/accesso/fattore', ''));
  AssertEquals('uscito', Get('/accesso/esci', ''));
  AssertEquals('codice', Get('/accesso/entra', 'nome=ada&parola=segreta'));
  AssertEquals('rifiutato', Get('/accesso/codice', 'codice=' + Backup[0]));
  { maiuscole, spazi e trattino non contano }
  AssertEquals('entrato ada', Get('/accesso/codice', 'codice=+' + UpperCase(Copy(Backup[1], 0, 5)) + '+' + Copy(Backup[1], 6, 5)));
  AssertEquals('nessuno a metà|attivo|8', Get('/accesso/fattore', ''));
  { da dentro: ridare un codice, rifare i codici di riserva }
  AssertEquals('1', Get('/accesso/riparti', ''));
  AssertEquals('sbagliato', Get('/accesso/ricontrolla', 'codice=' + WrongCode(Code)));
  AssertEquals('giusto', Get('/accesso/ricontrolla', 'codice=' + PspTotpCode(Bytes, InstantNow().ToUnixMillis() div 1000)));
  Text := Get('/accesso/riserva', '');
  AssertEquals(10 * 11 + 9, Length(Text));
  AssertEquals('nessuno a metà|attivo|10', Get('/accesso/fattore', ''));
  AssertEquals('uscito', Get('/accesso/esci', ''));
  { quelli di prima non valgono più; uno nuovo sì }
  AssertEquals('codice', Get('/accesso/entra', 'nome=ada&parola=segreta'));
  AssertEquals('rifiutato', Get('/accesso/codice', 'codice=' + Backup[2]));
  AssertEquals('entrato ada', Get('/accesso/codice', 'codice=' + Copy(Text, 0, 11)));
  AssertEquals('uscito', Get('/accesso/esci', ''));
  { chi rientra da un collegamento di recupero deve comunque dare il codice }
  AssertEquals('codice', Get('/accesso/rientra', ''));
  AssertEquals('nessuno', Get('/accesso/chi', ''));
  { uscire toglie anche chi è a metà strada; una parola data troppo tempo fa non conta più }
  AssertEquals('uscito', Get('/accesso/esci', ''));
  AssertEquals('nessuno a metà', Get('/accesso/fattore', ''));
  AssertEquals('rifiutato', Get('/accesso/codice', 'codice=' + Copy(Text, 12, 11)));
  AssertEquals('fatto', Get('/accesso/attesa', ''));
  AssertEquals('nessuno a metà', Get('/accesso/fattore', ''));
  AssertEquals('rifiutato', Get('/accesso/codice', 'codice=' + Copy(Text, 12, 11)));
  { lo toglie (qui: chi amministra, per un telefono perso): di nuovo la sola parola }
  AssertEquals('tolto', Get('/accesso/spegni', 'chi=1'));
  AssertEquals('non c''era', Get('/accesso/spegni', 'chi=1'));
  AssertEquals('entrato ada', Get('/accesso/entra', 'nome=ada&parola=segreta'));
  AssertEquals('nessuno a metà|spento|0', Get('/accesso/fattore', ''));
  AssertEquals('errore: TotpNewCodes: il secondo fattore non è attivo', Get('/accesso/riserva', ''));
  AssertEquals('uscito', Get('/accesso/esci', ''));
  { obbligatorio per gli amministratori: dopo la parola ada può solo attivarlo }
  SecondoFattoreObbligatorio := True;
  AssertEquals('attiva', Get('/accesso/entra', 'nome=ada&parola=segreta'));
  AssertEquals('nessuno', Get('/accesso/chi', ''));
  AssertEquals('deve attivare ada', Get('/accesso/fattore', ''));
  AssertEquals('rifiutato', Get('/accesso/codice', 'codice=' + Code));
  Later := Get('/accesso/avvia', '');
  AssertEquals(32, Length(Later));
  AssertTrue('un segreto nuovo', Later <> Secret);
  AssertTrue('è Base32', PspBase32Decode(Later, Bytes));
  AssertEquals('no', Get('/accesso/conferma', 'codice=' + WrongCode(PspTotpCode(Bytes, InstantNow().ToUnixMillis() div 1000))));
  AssertEquals('nessuno', Get('/accesso/chi', ''));
  Text := Get('/accesso/conferma', 'codice=' + PspTotpCode(Bytes, InstantNow().ToUnixMillis() div 1000));
  AssertEquals('attivo: ', Copy(Text, 0, 8));
  { confermato: è dentro }
  AssertEquals('ada|1|amministratore|catalogo', Get('/accesso/chi', ''));
  AssertEquals('nessuno a metà|attivo|10', Get('/accesso/fattore', ''));
  AssertEquals('uscito', Get('/accesso/esci', ''));
  { troppi codici sbagliati: poi non passa nemmeno quello giusto }
  AssertEquals('1', Get('/accesso/riparti', ''));
  AssertEquals('codice', Get('/accesso/entra', 'nome=ada&parola=segreta'));
  for Index := 1 to 5 do
    AssertEquals('rifiutato', Get('/accesso/codice', 'codice=' + WrongCode(PspTotpCode(Bytes, InstantNow().ToUnixMillis() div 1000))));
  AssertEquals('troppi', Get('/accesso/codice', 'codice=' + PspTotpCode(Bytes, InstantNow().ToUnixMillis() div 1000)));
  AssertEquals('nessuno', Get('/accesso/chi', ''));
  { ciò che il sito ha saputo: attivato, tolto, attivato }
  AssertTrue('attivato', Pos('#1', AvvisiDiAccesso) >= 0);
  AssertTrue('tolto, poi attivato di nuovo', Pos('~1', AvvisiDiAccesso) > Pos('#1', AvvisiDiAccesso));
  SecondoFattoreAcceso := False;
  SecondoFattoreObbligatorio := False;
end;

{ OnceToken e OnceValid del controller: il campo «once» vale per un invio solo. }
procedure TControllerTests.FormsSentOnce;
var
  Token, Once, Other: string;
begin
  Once := Get('/accesso/modulo', '');
  AssertEquals(32, Length(Once));
  Other := Get('/accesso/modulo', '');
  Token := Get('/ctl/token', '');
  AssertEquals('già inviato', Ask('POST', '/accesso/invio', '', 'token=' + Token));
  AssertEquals('accettato', Ask('POST', '/accesso/invio', '', 'once=' + Once + '&token=' + Token));
  AssertEquals('già inviato', Ask('POST', '/accesso/invio', '', 'once=' + Once + '&token=' + Token));
  AssertEquals('accettato', Ask('POST', '/accesso/invio', '', 'once=' + Other + '&token=' + Token));
  AssertEquals('già inviato', Ask('POST', '/accesso/invio', '', 'once=' + Other + '&token=' + Token));
end;

procedure TControllerTests.ToolsOfTheController;
var
  Answer, Letter: string;
  Letters: TList<TDirEntry>;
  LetterIndex: Int;
begin
  AssertEquals('no|no', Get('/ctl/dev', ''));
  FEngine.DevMode := True;
  AssertEquals('si|no', Get('/ctl/dev', ''));
  AssertEquals('si', Get('/ctl/limite', ''));
  AssertEquals('si', Get('/ctl/limite', ''));
  AssertEquals('no:', Copy(Get('/ctl/limite', ''), 0, 3));
  Get('/ctl/azzera', '');
  AssertEquals('si', Get('/ctl/limite', ''));
  Get('/ctl/azzera', '');
  AssertEquals('[]', Get('/ctl/pubblico', ''));
  FEngine.SetPublicUrl('https://Negozio.example/');
  AssertEquals('[https://negozio.example]', Get('/ctl/pubblico', ''));
  Answer := Get('/ctl/gettone', '');
  AssertEquals(129, Length(Answer));
  AssertEquals('ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad', Copy(Answer, 65, 64));
  AssertTrue(Copy(Answer, 0, 64) <> Copy(Get('/ctl/gettone', ''), 0, 64));
  { posta }
  AssertEquals('no', Get('/ctl/posta', ''));
  ForceDirectories(FBase + '/posta');
  FEngine.Mailer.SetTarget('dir:' + FBase + '/posta');
  FEngine.Mailer.From := 'negozio@example.org';
  AssertEquals('spedita', Get('/ctl/posta', ''));
  { file caricati }
  ForceDirectories(FBase + '/caricati');
  FEngine.UploadDir := PspRealPath(FBase + '/caricati');
  FUpload := TPspUpload.Create();
  FUpload.FieldName := 'allegato';
  FUpload.FileName := 'C:\Documenti\relazione (1).PDF';
  FUpload.ContentType := 'application/pdf';
  FUpload.Data := '%PDF-1.4 abc';
  AssertEquals('1|allegato|relazione__1_.PDF|application/pdf|12|application/pdf|si|no|si', Get('/ctl/file', ''));
  AssertEquals('%PDF-1.4 abc', PspReadFile(FBase + '/caricati/salvato.txt'));
  { posta con HTML, copie e allegati dal controller (uno è il file appena salvato fra i caricati) }
  AssertEquals('spedita', Get('/ctl/postaricca', ''));
  Letter := '';
  Letters := ListDirectory(FBase + '/posta');
  for LetterIndex := 0 to Letters.Count - 1 do
    if Pos('Subject: Ricca dal controller', PspReadFile(FBase + '/posta/' + Letters[LetterIndex].Name)) >= 0 then
      Letter := PspReadFile(FBase + '/posta/' + Letters[LetterIndex].Name);
  AssertTrue(Letter, StartsStr('Bcc: <archivio@example.org>' + #13#10, Letter));
  AssertTrue(Letter, Pos(#13#10 + 'Cc: <copia@example.org>' + #13#10, Letter) > 0);
  AssertTrue(Letter, Pos(#13#10 + 'Reply-To: <assistenza@example.org>' + #13#10, Letter) > 0);
  AssertTrue(Letter, Pos('Content-Type: text/html; charset=utf-8', Letter) > 0);
  AssertTrue(Letter, Pos('filename="righe.csv"', Letter) > 0);
  AssertTrue(Letter, Pos('filename="salvato.txt"', Letter) > 0);
  AssertTrue(Letter, Pos('JVBERi0xLjQgYWJj', Letter) > 0);
  AssertTrue(ErrorOf('/ctl/postasbagliata', ''), Pos('Controller.MailCc: indirizzo non valido', ErrorOf('/ctl/postasbagliata', '')) >= 0);
  AssertEquals('', Get('/ctl/manda', ''));
  AssertEquals(FEngine.UploadDir + '/salvato.txt', FResponse.SendFilePath);
  AssertEquals('text/plain; charset=utf-8', FResponse.ContentType);
  AssertEquals('si|no', Get('/ctl/togli', ''));
end;

procedure TControllerTests.TableAndFormLikeFreePascal;
var
  Answer: string;
begin
  Answer := Get('/aiuti/tabella', 'o=prezzo&d=giu&p=3&totale=95&righe=2')
    + Get('/aiuti/tabella', 'o=note&d=&p=0&totale=0&righe=0')
    + Get('/aiuti/tabella', 'o=&d=su&p=1234567&totale=25&righe=1')
    + Get('/aiuti/tabella', 'o=nome&d=&p=7&totale=200&righe=1')
    + Ask('POST', '/aiuti/modulo', '', 'nome=++Ada++&id=42&prezzocent=dodici&attivo=ON&grande=12345678901');
  AssertEquals(Reference(), Answer);
end;

procedure TControllerTests.FormInAView;
begin
  { la vista rimostra valori ed errori; i nomi dei campi non badano a maiuscole }
  AssertEquals('1|&lt;Ada&gt;|Manca &lt;vuoto&gt;.|', Ask('POST', '/aiuti/modulo', 'vista=1', 'nome=+<Ada>+'));
  { da una richiesta all'altra, nella sessione }
  AssertEquals('salvato', Ask('POST', '/aiuti/modulo', 'salva=1', 'nome=Ada&id=7'));
  AssertEquals('[Ada|7|]', Get('/aiuti/modulo', 'carica=1'));
  { Validate: le regole della classe (TArticolo.Rules), i campi presi dalla richiesta senza spazi
    attorno. Id e Grande non hanno una regola: chi li manda non li decide }
  AssertEquals('True 0 [Lampada] 1250 TRUE 0 []',
    Ask('POST', '/aiuti/modulo', 'regole=1', 'nome=++Lampada++&prezzocent=1250&attivo=on&id=99&grande=5'));
  AssertEquals('False 2 Nome: il campo è obbligatorio.|Prezzo: il minimo è 1. []',
    Ask('POST', '/aiuti/modulo', 'regole=1', 'nome=&prezzocent=0&id=99'));
  AssertEquals('False 1 Prezzo: Quanto costa?| []', Ask('POST', '/aiuti/modulo', 'regole=1', 'nome=Vaso'));
  { il blocco del campo scritto dalla vista: vuoto alla prima richiesta, con valore ed errore dopo }
  AssertEquals('<div class="field field-required"><label for="nome">Nome</label>'
    + '<input type="text" id="nome" name="nome" value="" maxlength="20" required></div>'
    + '<div class="field field-check"><input type="checkbox" id="attivo" name="attivo" value="on"><label for="attivo">attivo</label></div>',
    Get('/aiuti/modulo', 'blocco=1'));
  AssertEquals('<div class="form-errors" role="alert"><ul><li><a href="#prezzocent">Prezzo: il minimo è 1.</a></li></ul></div>'
    + '<div class="field field-required"><label for="nome">Nome</label>'
    + '<input type="text" id="nome" name="nome" value="&lt;Vaso&gt;" maxlength="20" required></div>'
    + '<div class="field field-check"><input type="checkbox" id="attivo" name="attivo" value="on" checked><label for="attivo">attivo</label></div>',
    Ask('POST', '/aiuti/modulo', 'blocco=1', 'nome=<Vaso>&prezzocent=0&attivo=on'));
  { la tabella in una vista: proprietà e metodi }
  AssertEquals('2 di 25, pagina 2 di 3: Tè &lt;1&gt;True', Get('/aiuti/tabella', 'vista=1&p=2&totale=25&righe=2'));
end;

procedure TControllerTests.DaoAndJson;
begin
  AssertEquals('creati 1 2' + #10
    + 'riga: 6 {"Attivo":true,"Doppio":2,"Grande":2000000000,"Id":1,"Nome":"tè","Peso":0.25,"PrezzoCent":450}' + #10
    + 'manca: -1' + #10
    + 'doppia: chiave doppia' + #10
    + 'conta: 2' + #10
    + 'sito: errore del sito' + #10
    + 'conta: 2' + #10
    + 'guasto: errore dei dati' + #10
    + 'conta: 4' + #10
    + 'annidate: 7' + #10
    + 'taciuta: InTransaction: un lavoro dentro la transazione è fallito, e la transazione è annullata' + #10
    + 'conta: 7' + #10, Get('/aiuti/dati', ''));
  AssertEquals('{"testo":"a\"b\\c/d\te\nf\u0001g è €","ok":true,"niente":null,"reale":0.1,'
    + '"valori":[1,"due",2.5,false,null,{}],"oggetto":null}', Get('/aiuti/jsontutto', ''));
  { le date: dal modulo, dalla base di dati (anche di un anno lontano), in JSON come testo ISO }
  AssertEquals('0 || {"Alle":"18:05:00","Giorno":"2026-12-19","Quando":"2026-12-19T18:05:00","Visto":"1970-01-01T00:00:00Z"}' + #10
    + 'riga: 4 {"Alle":"06:45:00","Giorno":"2024-02-29","Quando":"1800-06-15T23:59:58","Visto":"1970-01-02T00:00:00Z"}',
    Ask('POST', '/aiuti/date', '', 'giorno=2026-12-19&alle=18:05&quando=2026-12-19T18:05'));
  AssertTrue('date scritte male: un errore per campo, e l''oggetto resta com''era',
    StartsStr('3 data no|data no|data no {"Alle":"00:00:00","Giorno":"0000-00-00","Quando":"0000-00-00T00:00:00","Visto":"1970-01-01T00:00:00Z"}' + #10,
      Ask('POST', '/aiuti/date', '', 'giorno=2026-02-30&alle=sera&quando=2026-12-19')));
  AssertEquals('null', PspJsonOf(nil));
  AssertEquals('"\b\f\r"', PspJsonString(Chr(8) + Chr(12) + Chr(13)));
end;

{ Il file del sito su un registro a parte: Xml sta dentro <beans>. Restituisce il motivo del rifiuto,
  '' se va tutto bene. }
{ <migrations>: la cartella parte da quella del file del sito, se non è un percorso intero. }
procedure TControllerTests.MigrationsInTheSiteFile;
var
  Registry: TPspBeanRegistry;
begin
  Registry := TPspBeanRegistry.Create();
  PspLoadContextText(Registry, '<beans><migrations db="negozio" path="migrazioni"/><migrations db="altra" path="/srv/sql"/></beans>',
    '/srv/sito/context.xml');
  AssertEquals(2, Registry.MigrationCount());
  AssertEquals('negozio=/srv/sito/migrazioni', Registry.MigrationDb(0) + '=' + Registry.MigrationFolder(0));
  AssertEquals('altra=/srv/sql', Registry.MigrationDb(1) + '=' + Registry.MigrationFolder(1));
  AssertEquals('sito.xml: <migrations db="A" path="due">: PspBeans.AddMigrations: le migrazioni della base «A» sono già dichiarate',
    ContextProblem('<migrations db="a" path="uno"/><migrations db="A" path="due"/>'));
  AssertEquals('sito.xml: <migrations db="a" path="uno" quando="mai">: attributo sconosciuto «quando» (ammessi: db driver path)',
    ContextProblem('<migrations db="a" path="uno" quando="mai"/>'));
end;

{ <migrations driver>: una cartella per server, e quella senza driver come riserva. }
procedure TControllerTests.MigrationsForEachDriver;
var
  Registry: TPspBeanRegistry;
  Problem: string;
begin
  Registry := TPspBeanRegistry.Create();
  PspLoadContextText(Registry, '<beans><migrations db="shop" driver="postgres" path="migrations-postgres"/><migrations db="shop" path="migrations"/>'
    + '<migrations db="Shop" driver="mysql" path="/srv/mysql"/><migrations db="logs" driver="sqlite" path="logs-sqlite"/>'
    + '<migrations db="logs" driver="mysql" path="logs-mysql"/></beans>', '/srv/site/context.xml');
  AssertEquals(5, Registry.MigrationCount());
  AssertEquals('postgres||mysql', Registry.MigrationDriver(0) + '|' + Registry.MigrationDriver(1) + '|' + Registry.MigrationDriver(2));
  { vince quella del driver, prima o dopo che sia scritta; le altre basi non c'entrano }
  AssertEquals('/srv/site/migrations-postgres', Registry.MigrationFolderFor('shop', 'postgres'));
  AssertEquals('/srv/mysql', Registry.MigrationFolderFor('SHOP', 'mysql'));
  AssertEquals('/srv/site/migrations', Registry.MigrationFolderFor('shop', 'sqlite'));
  AssertEquals('/srv/site/logs-sqlite', Registry.MigrationFolderFor('logs', 'sqlite'));
  AssertEquals('', Registry.MigrationFolderFor('other', 'sqlite'));
  Problem := '';
  try
    Registry.MigrationFolderFor('logs', 'postgres');
  except
    on E: Exception do
      Problem := E.Message;
  end;
  AssertEquals('<migrations>: la base «logs» usa il driver postgres, ma ci sono cartelle di migrazioni solo per: sqlite, mysql '
    + '(serve un elemento con driver="postgres", o uno senza driver)', Problem);
  { i rifiuti alla lettura: il doppione, il driver che non c'è o vuoto }
  AssertEquals('sito.xml: <migrations db="A" driver="mysql" path="due">: PspBeans.AddMigrations: le migrazioni della base «A» per il driver mysql sono già dichiarate',
    ContextProblem('<migrations db="a" driver="mysql" path="uno"/><migrations db="A" driver="mysql" path="due"/>'));
  AssertEquals('sito.xml: <migrations db="a" driver="mariadb" path="uno">: PspBeans.AddMigrations: driver sconosciuto «mariadb» (ammessi: sqlite, postgres, mysql; per MariaDB è mysql)',
    ContextProblem('<migrations db="a" driver="mariadb" path="uno"/>'));
  AssertEquals('sito.xml: <migrations db="a" driver="" path="uno">: manca l''attributo «driver»',
    ContextProblem('<migrations db="a" driver="" path="uno"/>'));
  { il driver di una base, dal suo indirizzo }
  AssertEquals('sqlite', PspDbDriver('shop', '/srv/shop.sqlite'));
  AssertEquals('postgres', PspDbDriver('shop', 'postgresql://user:x@host/shop'));
  AssertEquals('mysql', PspDbDriver('shop', 'mariadb://user:x@host/shop'));
end;

function TControllerTests.ContextProblem(const Xml: string): string;
begin
  Result := RawContextProblem('<beans>' + Xml + '</beans>');
end;

function TControllerTests.RawContextProblem(const Text: string): string;
var
  Registry: TPspBeanRegistry;
  Names: TList<String>;
  Index: Int;
begin
  Registry := TPspBeanRegistry.Create();
  Names := SplitChar('TContatoreProva TContatoreDoppio TContatoreLegato TArchivioProva TDaoProva TCtlIniettato '
    + 'TGuardiaIniettata TErroriDiProva TCtlTutto TCtlAzioni TAccessoProva THealthProbe TJobProbe', 32);
  for Index := 0 to Names.Count - 1 do
    Registry.ProvideWiring(PspBeans().FindWiring(Names[Index]));
  Registry.Provide(PspBeans().FindClass('TArticolo'));
  Registry.ProvideActions(PspBeans().FindActions('TCtlAzioni'));
  Result := '';
  try
    PspLoadContextText(Registry, Text, 'sito.xml');
    Registry.ResolveBeans();
  except
    on E: Exception do
      Result := E.Message;
  end;
end;

procedure TControllerTests.TheSiteFileIsChecked;
begin
  { un file vuoto va bene }
  AssertEquals('',
    ContextProblem(''));
  { ciò che si vede leggendo il file: l'errore nomina il file e l'elemento }
  AssertEquals('sito.xml: <bean id="a" class="TManca">: la classe TManca non è fra quelle descritte dal generatore (deriva da TPspController, TPspInterceptor, TPspErrorHandler, TPspDao o TPspService? la sua unità è fra quelle date a pspbeans?)',
    ContextProblem('<bean id="a" class="TManca"/>'));
  AssertEquals('sito.xml: <bean class="TContatoreProva">: manca l''id: è il nome con cui gli altri chiedono un TContatoreProva',
    ContextProblem('<bean class="TContatoreProva"/>'));
  AssertEquals('sito.xml: <bean id="A" class="TContatoreDoppio">: c''è già un oggetto con id «A»',
    ContextProblem('<bean id="a" class="TContatoreProva"/><bean id="A" class="TContatoreDoppio"/>'));
  AssertEquals('sito.xml: <bean id="a" class="TContatoreProva" scope="prototype">: scope è request (uno per richiesta) oppure singleton (uno per tutto il server), non «prototype»',
    ContextProblem('<bean id="a" class="TContatoreProva" scope="prototype"/>'));
  AssertEquals('sito.xml: <bean id="d" class="TDaoProva" scope="singleton">: TDaoProva è un DAO: lavora sulla base di dati di una richiesta, non può essere singleton',
    ContextProblem('<bean id="d" class="TDaoProva" scope="singleton"/>'));
  AssertEquals('sito.xml: <bean id="c" class="TCtlIniettato">: TCtlIniettato nasce a ogni richiesta e nessuno lo riceve: non ha né id né scope',
    ContextProblem('<bean id="c" class="TCtlIniettato"/>'));
  AssertEquals('sito.xml: <bean class="tctliniettato">: la classe TCtlIniettato è dichiarata due volte',
    ContextProblem('<bean class="TCtlIniettato"/><bean class="tctliniettato"/>'));
  { ciò che si vede solo mettendo insieme gli oggetti (ResolveBeans): il server ci mette davanti il file }
  AssertEquals('«a» (TContatoreProva) non ha una proprietà published scrivibile «Manca»',
    ContextProblem('<bean id="a" class="TContatoreProva"><property name="Manca" value="1"/></bean>'));
  AssertEquals('«a» (TContatoreProva): la proprietà «Passo»: «dieci» non è un numero intero',
    ContextProblem('<bean id="a" class="TContatoreProva"><property name="Passo" value="dieci"/></bean>'));
  AssertEquals('«a» (TContatoreProva): la proprietà «Attivo»: «si» non è true né false',
    ContextProblem('<bean id="a" class="TContatoreProva"><property name="Attivo" value="si"/></bean>'));
  AssertEquals('«a» (TContatoreProva): la proprietà «Peso»: «2,5» non è un numero (col punto)',
    ContextProblem('<bean id="a" class="TContatoreProva"><property name="Peso" value="2,5"/></bean>'));
  AssertEquals('«a» (TContatoreProva): la proprietà «Passo» è un valore (integer): si scrive con value, non con ref',
    ContextProblem('<bean id="a" class="TContatoreProva"><property name="Passo" ref="a"/></bean>'));
  AssertEquals('TCtlIniettato: la proprietà «Dao» è un oggetto (TDaoProva): si scrive con ref, non con value',
    ContextProblem('<bean class="TCtlIniettato"><property name="Dao" value="x"/></bean>'));
  AssertEquals('TCtlIniettato: la proprietà «Dao» chiede «manca», ma nessun oggetto ha quell''id',
    ContextProblem('<bean class="TCtlIniettato"><property name="Dao" ref="manca"/></bean>'));
  AssertEquals('TCtlIniettato: la proprietà «Dao» è un TDaoProva, e «a» (TContatoreProva) non lo è',
    ContextProblem('<bean id="a" class="TContatoreProva"/><bean class="TCtlIniettato"><property name="Dao" ref="a"/></bean>'));
  AssertEquals('«r» (TArchivioProva) è singleton e non può tenere «d» (TDaoProva), che vive una richiesta sola',
    ContextProblem('<bean id="d" class="TDaoProva"/><bean id="r" class="TArchivioProva" scope="singleton"><property name="Dao" ref="d"/></bean>'));
  AssertEquals('«r» (TArchivioProva) è singleton e non può tenere «d» (TDaoProva), che vive una richiesta sola (proprietà «Dao»)',
    ContextProblem('<bean id="d" class="TDaoProva"/><bean id="r" class="TArchivioProva" scope="singleton" autowire="byType"/>'));
  AssertEquals('TCtlIniettato: per la proprietà «Contatore» ci sono più oggetti del tipo TContatoreProva (uno, due): va scelto con <property name="Contatore" ref="…"/>',
    ContextProblem('<bean id="d" class="TDaoProva"/><bean id="uno" class="TContatoreProva"/><bean id="due" class="TContatoreDoppio"/><bean class="TCtlIniettato" autowire="byType"/>'));
  AssertEquals('«a» (TContatoreProva): la proprietà «passo» è scritta due volte',
    ContextProblem('<bean id="a" class="TContatoreProva"><property name="Passo" value="1"/><property name="passo" value="2"/></bean>'));
  { la forma degli elementi }
  AssertEquals('sito.xml: <bean id="a" class="TContatoreProva">: <property name="Passo">: ci vuole ref (l''id di un altro oggetto) oppure value (un valore), uno dei due',
    ContextProblem('<bean id="a" class="TContatoreProva"><property name="Passo"/></bean>'));
  AssertEquals('sito.xml: <bean id="a" class="TContatoreProva">: <property name="Passo" value="1" ref="a">: ci vuole ref (l''id di un altro oggetto) oppure value (un valore), uno dei due',
    ContextProblem('<bean id="a" class="TContatoreProva"><property name="Passo" value="1" ref="a"/></bean>'));
  AssertEquals('sito.xml: <bean id="a" class="TContatoreProva">: dentro <bean> stanno solo <property>, non <valore>',
    ContextProblem('<bean id="a" class="TContatoreProva"><valore/></bean>'));
  AssertEquals('sito.xml: <bean id="a" class="TContatoreProva" colore="x">: attributo sconosciuto «colore» (ammessi: id class scope autowire)',
    ContextProblem('<bean id="a" class="TContatoreProva" colore="x"/>'));
  AssertEquals('sito.xml: <bean id="a" class="TContatoreProva" autowire="si">: autowire è byType oppure no, non «si»',
    ContextProblem('<bean id="a" class="TContatoreProva" autowire="si"/>'));
  AssertEquals('sito.xml: <fagiolo>: elemento sconosciuto (ammessi: class, object, bean, job, job-queue, controller, action, interceptor, error-handler, cors, cache, etag, security, protect, migrations, formats, message, rules, entity)',
    ContextProblem('<fagiolo/>'));
  AssertEquals('sito.xml: <etag>: manca l''attributo «path»', ContextProblem('<etag/>'));
  AssertEquals('sito.xml: <etag path="listino">: PspBeans.AddBodyETag: l''indirizzo comincia con «/»: listino', ContextProblem('<etag path="listino"/>'));
  AssertEquals('sito.xml: <cache path="/foto" max-age="un''ora">: max-age è un numero di secondi, non «un''ora»',
    ContextProblem('<cache path="/foto" max-age="un''ora"/>'));
  AssertEquals('sito.xml: <cache path="/foto">: manca l''attributo «max-age»', ContextProblem('<cache path="/foto"/>'));
  AssertEquals('sito.xml: <cache path="/foto" max-age="60" immutable="forse">: immutable è true oppure false, non «forse»',
    ContextProblem('<cache path="/foto" max-age="60" immutable="forse"/>'));
  AssertEquals('sito.xml: <cache path="/foto" max-age="0" immutable="true">: PspBeans.AddCache: immutable vuole una durata (max-age oltre 0)',
    ContextProblem('<cache path="/foto" max-age="0" immutable="true"/>'));
  AssertEquals('sito.xml: <cache path="/foto" max-age="60" public="true">: attributo sconosciuto «public» (ammessi: path max-age immutable)',
    ContextProblem('<cache path="/foto" max-age="60" public="true"/>'));
  AssertEquals('sito.xml: <controller path="/x" class="TGuardiaIniettata">: la classe TGuardiaIniettata non è un controller (non deriva da TPspController)',
    ContextProblem('<controller path="/x" class="TGuardiaIniettata"/>'));
  AssertEquals('sito.xml: <controller path="/x">: manca l''attributo «class»',
    ContextProblem('<controller path="/x"/>'));
  AssertEquals('sito.xml: <interceptor class="TCtlIniettato">: la classe TCtlIniettato non è un intercettore (non deriva da TPspInterceptor)',
    ContextProblem('<interceptor class="TCtlIniettato"/>'));
  AssertEquals('sito.xml: <error-handler class="TCtlIniettato">: la classe TCtlIniettato non è una classe degli errori (non deriva da TPspErrorHandler)',
    ContextProblem('<error-handler class="TCtlIniettato"/>'));
  AssertEquals('sito.xml: <controller path="/x" class="TCtlTutto">: PspBeans.AddController: indirizzo già registrato: /x',
    ContextProblem('<controller path="/x" class="TCtlTutto"/><controller path="/x" class="TCtlTutto"/>'));
  AssertEquals('sito.xml: <action method="GET" path="/a" class="TCtlAzioni" action="Manca">: PspBeans.AddAction: TCtlAzioni non ha un''azione «Manca» (un metodo published)',
    ContextProblem('<action method="GET" path="/a" class="TCtlAzioni" action="Manca"/>'));
  AssertEquals('sito.xml: <object name="Request" class="TArticolo">: PspBeans.Add: il nome «Request» è già di un oggetto delle pagine',
    ContextProblem('<object name="Request" class="TArticolo"/>'));
  AssertEquals('sito.xml: <class name="TManca">: pspbean: la classe TManca non è fra quelle descritte dal generatore (deriva da TPspBean? la sua unità è fra quelle date a pspbeans?)',
    ContextProblem('<class name="TManca"/>'));
  { una proprietà di tipo oggetto che resta vuota ferma l'avvio: scritta a mano, con autowire, in un controller che il file non nomina, in un servizio }
  AssertEquals('TCtlIniettato: la proprietà «Contatore» (TContatoreProva) resta vuota: serve <property name="Contatore" ref="…"/> oppure autowire="byType"',
    ContextProblem('<bean id="d" class="TDaoProva"/><bean class="TCtlIniettato"><property name="Dao" ref="d"/></bean>'));
  AssertEquals('TCtlIniettato: la proprietà «Contatore» resta vuota: nessun oggetto dichiarato è un TContatoreProva (manca un <bean id="…" class="TContatoreProva"/>)',
    ContextProblem('<bean id="d" class="TDaoProva"/><bean class="TCtlIniettato" autowire="byType"/>'));
  AssertEquals('TCtlIniettato: la proprietà «Dao» (TDaoProva) resta vuota: serve <property name="Dao" ref="…"/> oppure autowire="byType"',
    ContextProblem('<bean id="d" class="TDaoProva"/><controller path="/x" class="TCtlIniettato"/>'));
  AssertEquals('«arch» (TArchivioProva): la proprietà «Dao» (TDaoProva) resta vuota: serve <property name="Dao" ref="…"/> oppure autowire="byType"',
    ContextProblem('<bean id="arch" class="TArchivioProva"/>'));
  { un giro }
  AssertEquals('gli oggetti si tengono in giro: «lega» (TContatoreLegato) → «arch» (TArchivioProva) → «lega» (TContatoreLegato)',
    ContextProblem('<bean id="d" class="TDaoProva"/><bean id="lega" class="TContatoreLegato"><property name="Archivio" ref="arch"/></bean><bean id="arch" class="TArchivioProva"><property name="Contatore" ref="lega"/><property name="Dao" ref="d"/></bean>'));
  { una classe che estende quella della proprietà va bene; e ogni elemento insieme }
  AssertEquals('',
    ContextProblem('<bean id="d" class="TDaoProva"/><bean id="due" class="TContatoreDoppio"/><bean id="arch" class="TArchivioProva" autowire="byType"/><bean class="TCtlIniettato" autowire="byType"><property name="Contatore" ref="due"/></bean>'));
  AssertEquals('',
    ContextProblem('<class name="TArticolo"/><object name="Articolo" class="TArticolo"/><bean id="d" class="TDaoProva"/><bean id="conta" class="TContatoreProva" scope="singleton"/><bean id="arch" class="TArchivioProva" autowire="byType"/><bean class="TGuardiaIniettata" autowire="byType"/><interceptor class="TGuardiaIniettata"/><interceptor path="/zona" class="TGuardiaIniettata"/><error-handler class="TErroriDiProva"/><controller path="/x" class="TCtlTutto"/><action method="GET" path="/a" class="TCtlAzioni" action="Elenco"/>'));
  { XML rotto: riga e colonna; l'elemento più esterno; default-autowire vale anche per chi il file non nomina }
  AssertEquals('sito.xml: riga 2, colonna 13: XML non valido (expected a name)',
    RawContextProblem('<beans><bean id="a"' + #10 + '  class="T" <oops></beans>'));
  AssertEquals('sito.xml: l''elemento più esterno dev''essere <beans>',
    RawContextProblem('<fagioli/>'));
  AssertEquals('sito.xml: <beans default-autowire="forse">: default-autowire è byType oppure no, non «forse»',
    RawContextProblem('<beans default-autowire="forse"/>'));
  AssertEquals('TCtlIniettato: per la proprietà «Contatore» ci sono più oggetti del tipo TContatoreProva (uno, due): va scelto con <property name="Contatore" ref="…"/>',
    RawContextProblem('<beans default-autowire="byType"><bean id="d" class="TDaoProva"/><bean id="uno" class="TContatoreProva"/><bean id="due" class="TContatoreDoppio"/><bean class="TCtlIniettato"/></beans>'));
  AssertEquals('sito.xml: <beans colore="x">: attributo sconosciuto «colore» (ammessi: default-autowire)',
    RawContextProblem('<beans colore="x"/>'));
  AssertEquals('',
    RawContextProblem('<beans default-autowire="byType"><bean id="d" class="TDaoProva"/><bean id="conta" class="TContatoreProva"/><bean id="arch" class="TArchivioProva"/><controller path="/x" class="TCtlIniettato"/><interceptor class="TGuardiaIniettata"/></beans>'));
end;

{ Il file dei test (TestContext, in testcontrollers.pas): il controller riceve il DAO della
  richiesta, il contatore di tutto il server (coi valori scritti nel file: alla seconda richiesta
  ha contato ancora) e un servizio riempito da solo (autowire); l'intercettore pure, e gli oggetti
  di una richiesta sono gli stessi per tutti. }
procedure TControllerTests.TheSiteFileFillsControllers;
begin
  AssertEquals('[guardia ada]conta & somma|10|attivo|10|righe 0|stesso dao|stesso contatore|ada', Get('/iniettato', 'chi=ada'));
  AssertEquals('[guardia bea]conta & somma|20|attivo|10|righe 0|stesso dao|stesso contatore|bea', Get('/iniettato', 'chi=bea'));
end;

{ [Transactional]: il metodo gira in una transazione, aperta dalla sottoclasse che il generatore
  scrive e che il file del sito crea. Stesse regole di InTransaction. }
procedure TControllerTests.DeclaredTransactions;
var
  Session: TPspDbSession;
  Make: TPspCreateFunction;
  ByHand, Wired: TDaoDichiarato;
begin
  AssertEquals('classe: TDaoDichiarato_Transactional, nel sito TDaoDichiarato' + #10
    + 'due: 2' + #10
    + 'doppia: chiave doppia' + #10
    + 'conta: 2' + #10
    + 'sito: errore del sito' + #10
    + 'conta: 2' + #10
    + 'funzione: 3' + #10
    + 'tre: 6' + #10
    + 'tre rotte: chiave doppia' + #10
    + 'conta: 6' + #10
    + 'taciuta: TServizioDichiarato.TaceIlGuasto: un lavoro dentro la transazione è fallito, e la transazione è annullata' + #10
    + 'conta: 6' + #10
    + 'dentro: si, dopo: no' + #10
    + 'unita: 8 si' + #10
    + 'annullata: 6' + #10
    + 'lettura: 6' + #10
    + 'scrive: DB.Execute: la transazione aperta su prova è di sola lettura: non si scrive' + #10
    + 'conta: 6' + #10
    + 'per nome: 7' + #10
    + 'manca: DB: base di dati non definita nella configurazione del server: manca' + #10
    + 'unita in lettura: -1' + #10
    + 'alla fine: 8' + #10
    + 'a parte: 9' + #10
    + 'a parte e guasto: errore del sito' + #10
    + 'resta: 10, dopo: no', Get('/dichiarate', ''));
  { creato a mano l'oggetto è la classe com'è scritta: il metodo gira senza transazione, e la riga
    scritta prima dell'errore resta. Per questo il generatore rifiuta un sito che lo fa
    (beans.tests: TransactionalMethods); qui lo si può fare perché questa unità lui non la legge }
  Session := TPspDbSession.Create(FEngine.Databases);
  ByHand := TDaoDichiarato.Create(Session);
  AssertEquals('TDaoDichiarato', ByHand.ClassName);
  AssertEquals(10, ByHand.Conta());
  try
    ByHand.UnoPoiGuasto('a mano');
  except
    on E: Exception do
      AssertEquals('errore del sito', E.Message);
  end;
  AssertEquals(11, ByHand.Conta());
  { lo stesso, con l'oggetto come lo crea il file del sito }
  Make := PspBeans().FindWiring('TDaoDichiarato').Creator();
  Wired := TDaoDichiarato(Make(Session));
  AssertEquals('TDaoDichiarato_Transactional', Wired.ClassName);
  try
    Wired.UnoPoiGuasto('dal file');
  except
    on E: Exception do
      AssertEquals('errore del sito', E.Message);
  end;
  AssertEquals(11, Wired.Conta());
  AssertFalse(Session.InTransaction('prova'));
  Session.Finish();
end;

{ Lo stesso sui tre server delle basi (PSP_TEST_PG, PSP_TEST_MYSQL, PSP_TEST_MYSQL8): ciò che un
  metodo [Transactional] ha scritto prima di un errore non resta, sia l'errore del sito o della
  base; in sola lettura non si scrive; 'requires-new' conferma per conto suo anche se chi chiama
  poi annulla (qui anche dopo che chi chiama ha scritto: su SQLite non si può). }
procedure TControllerTests.DeclaredTransactionsOnTheServers;
const
  Variables: array[0..2] of string = ('PSP_TEST_PG', 'PSP_TEST_MYSQL', 'PSP_TEST_MYSQL8');
var
  Server: Int;
  Address, Message, KeyColumn: string;
  Registry: TPspDbRegistry;
  Session: TPspDbSession;
  Make: TPspCreateFunction;
  Wired: TDaoDichiarato;
begin
  Make := PspBeans().FindWiring('TDaoDichiarato').Creator();
  for Server := 0 to 2 do
  begin
    Address := GetEnvironmentVariable(Variables[Server]);
    if Address = '' then
      Continue;
    Registry := TPspDbRegistry.Create();
    Registry.Add('prova', Address);
    Session := TPspDbSession.Create(Registry);
    if Pos('postgres', Address) = 0 then
      KeyColumn := 'id serial primary key'
    else
      KeyColumn := 'id integer auto_increment primary key';
    Session.Prepare('prova', 'drop table if exists dichiarate');
    Session.Execute();
    Session.Prepare('prova', 'create table dichiarate (' + KeyColumn + ', nome varchar(80) not null unique)');
    Session.Execute();
    Wired := TDaoDichiarato(Make(Session));
    AssertEquals('TDaoDichiarato_Transactional', Wired.ClassName);
    Wired.DueDichiarate('uno', 'due');
    AssertEquals(Variables[Server] + ': due righe', 2, Wired.Conta());
    AssertFalse(Session.InTransaction('prova'));
    { un errore del sito dopo una riga }
    Message := '';
    try
      Wired.UnoPoiGuasto('tre');
    except
      on E: Exception do
        Message := E.Message;
    end;
    AssertEquals('errore del sito', Message);
    AssertEquals(Variables[Server] + ': dopo l''errore del sito', 2, Wired.Conta());
    { un errore della base alla seconda riga: la prima non resta }
    Message := '';
    try
      Wired.DueDichiarate('quattro', 'uno');
    except
      on E: Exception do
        Message := E.Message;
    end;
    AssertTrue(Variables[Server] + ': la chiave doppia è un errore', Message <> '');
    AssertEquals(Variables[Server] + ': dopo l''errore della base', 2, Wired.Conta());
    AssertFalse(Session.InTransaction('prova'));
    { sola lettura }
    AssertEquals(2, Wired.ContaInLettura());
    Message := '';
    try
      Wired.ScriveInLettura('cinque');
    except
      on E: Exception do
        Message := E.Message;
    end;
    AssertEquals('DB.Execute: la transazione aperta su prova è di sola lettura: non si scrive', Message);
    AssertEquals(Variables[Server] + ': dopo la scrittura rifiutata', 2, Wired.Conta());
    { una transazione sua: chi chiama scrive, poi annulla; la riga a parte resta, l'altra no }
    Session.BeginTransaction('prova');
    Wired.Inserisci('fuori');
    Wired.UnoAParte('a parte');
    AssertTrue(Session.InTransaction('prova'));
    Session.Rollback('prova');
    AssertEquals(Variables[Server] + ': dopo l''annullamento di chi chiama', 3, Wired.Conta());
    Session.Prepare('prova', 'select count(*) as quante from dichiarate where nome = :nome');
    Session.ParamText('nome', 'a parte');
    AssertEquals(1, Int(Session.FieldInt('quante')));
    Session.Prepare('prova', 'drop table dichiarate');
    Session.Execute();
    Session.Finish();
  end;
end;

function TControllerTests.MainFile(const Name: string): string;
begin
  Result := PspReadFile('src/main/pascal/' + Name);
  if Result = '' then
    Result := PspReadFile('../src/main/pascal/' + Name);
  if Result = '' then
    Result := PspReadFile('motore/src/main/pascal/' + Name);
  AssertTrue('src/main/pascal/' + Name + ' non si legge', Result <> '');
end;

{ pspstdbeans.pas è in archivio: dev'essere ciò che il generatore scrive oggi da pspform.pas e
  psptable.pas. Se fallisce: tools/pspbeans --unit=pspstdbeans --output=src/main/pascal/pspstdbeans.pas
  src/main/pascal/pspform.pas src/main/pascal/psptable.pas }
procedure TControllerTests.TheStandardBindingIsCurrent;
var
  Sources: TList<TPspBeanSource>;
  Source: TPspBeanSource;
  Output, Problem: string;
begin
  Sources := TList<TPspBeanSource>.Create();
  Source := TPspBeanSource.Create();
  Source.FileName := 'pspform.pas';
  Source.Text := MainFile('pspform.pas');
  Sources.Add(Source);
  Source := TPspBeanSource.Create();
  Source.FileName := 'psptable.pas';
  Source.Text := MainFile('psptable.pas');
  Sources.Add(Source);
  AssertTrue(PspGenerateBeans(Sources, 'pspstdbeans', Output, Problem));
  AssertEquals('', Problem);
  AssertTrue('pspstdbeans.pas va rifatta col generatore', Output = MainFile('pspstdbeans.pas'));
end;

initialization
  RegisterTestControllers();
  RegisterTest(TControllerTests);

end.
