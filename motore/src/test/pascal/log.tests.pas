(* I registri del server (psplog, sopra la libreria logkit): la disposizione di sempre, --log,
   --log-config, l'identificativo delle richieste. *)
unit Log.Tests;

interface

uses
  blaise.testing, SysUtils, StrUtils, Streams, IO.Files, Generics.Collections, psphttp, pspserver, psplog, pspbean, pspmail,
  logkit.event, logkit.layout, logkit.appender, logkit.logger, logkit.mail, logkit.config, logkit.database,
  DateUtils, basedb.target, pspdb, psplogdb;

type
  TLogTests = class(TTestCase)
  private
    FFolder: string;
    procedure WriteText(const Name, Text: string);
    function Content(const Name: string): string;
    function SetupFailure(const AccessFile, ConfigFile, LevelText: string): string;
    function Ask(Handler: TPspHandler; const Method, Path, GivenId: string): TPspHttpResponse;
    function WithoutMoments(const Text: string): string;
    procedure RowsInOneBase(const Address: string);
  protected
    procedure SetUp; override;
    procedure TearDown; override;
  published
    procedure RequestIdentifiers;
    procedure TheUsualLayout;
    procedure RequestsInAFile;
    procedure AConfigurationFile;
    procedure SetupProblems;
    procedure TheFileIsReadAgain;
    procedure AQueueInFrontOfAFile;
    procedure AMailForAnError;
    procedure RowsInATable;
    procedure LevelsWhileTheServerRuns;
    procedure PageLoggerNames;
    procedure ThePageWritesInTheLogs;
    procedure ThePageCannotFillTheDisk;
    procedure SiteObjectsWriteToo;
  end;

  { Un oggetto del sito che scrive nei registri. }
  TChiacchierone = class(TPspBean)
  public
    function Parla: Boolean;
  end;

implementation

procedure TLogTests.SetUp;
begin
  FFolder := ExcludeTrailingPathDelimiter(GetTempDir()) + '/psplog-' + IntToStr(GetProcessID());
  ForceDirectories(FFolder + '/www');
  WriteText('www/index.psp', 'ciao');
  WriteText('www/rotta.psp', '<%! var Zero: Integer; %><% Zero := 0; Zero := 10 div Zero; %>');
end;

procedure TLogTests.TearDown;
begin
  { gli altri test trovano i registri come all'avvio di un programma silenzioso }
  PspLogSetup('', '', '', True);
  LogRepository().Reset();
  DeleteTree(FFolder);
end;

procedure TLogTests.WriteText(const Name, Text: string);
var
  Output: TFileOutputStream;
begin
  Output := TFileOutputStream.Create(FFolder + '/' + Name);
  try
    Output.Write(Pointer(Text), Length(Text));
  finally
    Output.Close();
  end;
end;

function TLogTests.Content(const Name: string): string;
begin
  if GetFileKind(FFolder + '/' + Name) = fkFile then
    Result := ReplaceAll(ReadFile(FFolder + '/' + Name), #10, '|')
  else
    Result := '(manca)';
end;

{ L'ora e i millisecondi cambiano a ogni giro: al loro posto un segno. }
function TLogTests.WithoutMoments(const Text: string): string;
var
  Rows: TList<String>;
  Index, Space, Millis, Start: Int;
  Row: string;
begin
  Result := '';
  Rows := SplitChar(Text, 124);
  for Index := 0 to Rows.Count - 1 do
  begin
    Row := Rows[Index];
    if Row = '' then
      Continue;
    Space := Pos(' ', Row);
    if (Space = 19) and (Row[10] = 84) then
      Row := 'ORA' + Copy(Row, Space, Length(Row) - Space);
    Millis := Pos('ms ', Row);
    if Millis > 0 then
    begin
      Start := Millis;
      while (Start > 0) and (Row[Start - 1] >= 48) and (Row[Start - 1] <= 57) do
        Start := Start - 1;
      Row := Copy(Row, 0, Start) + 'N' + Copy(Row, Millis, Length(Row) - Millis);
    end;
    Result := Result + Row + '|';
  end;
end;

function TLogTests.Ask(Handler: TPspHandler; const Method, Path, GivenId: string): TPspHttpResponse;
var
  Request: TPspHttpRequest;
begin
  Request := TPspHttpRequest.Create();
  Request.Method := Method;
  Request.Target := Path;
  Request.Path := Path;
  Request.RawPath := Path;
  Request.Version := 'HTTP/1.1';
  Request.RemoteAddress := '192.0.2.7';
  if GivenId <> '' then
    Request.Headers.Add('x-request-id', GivenId);
  Result := TPspHttpResponse.Create();
  Handler.Handle(Request, Result);
end;

procedure TLogTests.RequestIdentifiers;
var
  First, Second: string;
begin
  { quello di chi sta davanti, se è fatto di caratteri innocui }
  AssertEquals('abc-123_X.9', PspRequestId('abc-123_X.9'));
  AssertEquals('0123456789012345678901234567890123456789012345678901234567890123',
    PspRequestId('0123456789012345678901234567890123456789012345678901234567890123'));
  { altrimenti uno nuovo: otto cifre che cambiano a ogni avvio, un trattino, un conto }
  First := PspRequestId('');
  Second := PspRequestId('');
  AssertEquals(17, Length(First));
  AssertEquals(8, Pos('-', First));
  AssertEquals(Copy(First, 0, 9), Copy(Second, 0, 9));
  AssertTrue(First <> Second);
  AssertTrue(PspRequestId('con spazio') <> 'con spazio');
  AssertTrue(PspRequestId('a"b') <> 'a"b');
  AssertTrue(PspRequestId('riga' + #10 + 'falsa') <> 'riga' + #10 + 'falsa');
  AssertEquals(17, Length(PspRequestId('01234567890123456789012345678901234567890123456789012345678901234')));
  AssertEquals(17, Length(PspRequestId('à')));
end;

procedure TLogTests.TheUsualLayout;
var
  Repository: TLogRepository;
  Memory: TMemoryAppender;
  Handler: TPspHandler;
  Response: TPspHttpResponse;
begin
  Repository := LogRepository();
  PspLogSetup('', '', '', False);
  AssertFalse(PspLogFromFile());
  AssertEquals('INFO', LogLevelName(Repository.Root().Level()));
  AssertEquals(1, Repository.Root().Appenders().Count);
  AssertTrue(Repository.Root().Appenders()[0] is TConsoleAppender);
  { le richieste non si scrivono; l'errore di una pagina va dove va tutto il resto }
  AssertFalse(GetLogger(PspLogAccess).IsEnabled(llFatal));
  AssertTrue(GetLogger(PspLogPage).IsEnabled(llError));
  AssertTrue(GetLogger(PspLogServer).IsEnabled(llInfo));
  { al posto dell'uscita del programma, la memoria: per guardare che cosa ci arriva }
  Repository.Root().RemoveAppenders();
  Memory := TMemoryAppender.Create('memoria', nil);
  Repository.Root().AddAppender(Memory);
  Handler := TPspHandler.Create(FFolder + '/www', False);
  Response := Ask(Handler, 'GET', '/index.psp', 'da-fuori-1');
  AssertEquals(200, Response.Status);
  AssertEquals('ciao', Response.Body);
  AssertEquals('da-fuori-1', Response.Headers.First('X-Request-Id'));
  AssertEquals(0, Memory.Count());
  Response := Ask(Handler, 'GET', '/rotta.psp', '');
  AssertEquals(500, Response.Status);
  AssertEquals(17, Length(Response.Headers.First('X-Request-Id')));
  AssertEquals(1, Memory.Count());
  AssertTrue(Pos('ERROR psp.page - rotta.psp(1,', Memory.Text()) > 0);
  AssertTrue(Pos('errore di esecuzione', Memory.Text()) > 0);
  { --quiet: solo avvisi ed errori; --log-level lo dice per esteso }
  PspLogSetup('', '', '', True);
  AssertEquals('WARN', LogLevelName(Repository.Root().Level()));
  AssertFalse(GetLogger(PspLogServer).IsEnabled(llInfo));
  AssertTrue(GetLogger(PspLogPage).IsEnabled(llError));
  PspLogSetup('', '', 'debug', True);
  AssertEquals('DEBUG', LogLevelName(Repository.Root().Level()));
  AssertFalse(GetLogger(PspLogAccess).IsEnabled(llFatal));
end;

procedure TLogTests.RequestsInAFile;
var
  Handler: TPspHandler;
  Memory: TMemoryAppender;
begin
  PspLogSetup(FFolder + '/richieste.log', '', '', True);
  Memory := TMemoryAppender.Create('memoria', nil);
  LogRepository().Root().AddAppender(Memory);
  Handler := TPspHandler.Create(FFolder + '/www', False);
  Ask(Handler, 'GET', '/index.psp', '');
  Ask(Handler, 'POST', '/manca.psp', '');
  Ask(Handler, 'GET', '/rotta.psp', '');
  Ask(Handler, 'GET', '/con' + #1 + 'controllo', '');
  AssertEquals('ORA 192.0.2.7 GET 200 Nms /index.psp|ORA 192.0.2.7 POST 404 Nms /manca.psp|', Copy(WithoutMoments(Content('richieste.log')), 0, 75));
  AssertTrue(Pos('|ORA 192.0.2.7 GET 500 Nms /rotta.psp "rotta.psp(1,', WithoutMoments(Content('richieste.log'))) > 0);
  AssertTrue(Pos(' /con?controllo|', WithoutMoments(Content('richieste.log'))) > 0);
  AssertEquals(4, SplitChar(Content('richieste.log'), 124).Count - 1);
  { l'errore della pagina sta nella riga della richiesta, non altrove }
  AssertEquals(0, Memory.Count());
  LogRepository().CloseAll();
end;

procedure TLogTests.AConfigurationFile;
var
  Handler: TPspHandler;
  Rows: TList<String>;
  Response: TPspHttpResponse;
begin
  WriteText('log.properties',
    'property.dove = ' + FFolder + #10
    + 'appender.tutto.type = File' + #10
    + 'appender.tutto.fileName = ${dove}/tutto.log' + #10
    + 'appender.tutto.layout.pattern = %p %c [%X{request}] %m%n' + #10
    + 'appender.json.type = RollingFile' + #10
    + 'appender.json.fileName = ${dove}/richieste.json' + #10
    + 'appender.json.layout.type = JsonLayout' + #10
    + 'appender.json.policies.size.size = 1MB' + #10
    + 'rootLogger = warn, tutto' + #10
    + 'logger.richieste.name = psp.access' + #10
    + 'logger.richieste.level = info' + #10
    + 'logger.richieste.additivity = false' + #10
    + 'logger.richieste.appenderRef.a.ref = json' + #10);
  PspLogSetup('', FFolder + '/log.properties', '', False);
  AssertTrue(PspLogFromFile());
  Handler := TPspHandler.Create(FFolder + '/www', False);
  Ask(Handler, 'GET', '/index.psp', 'giro-1');
  Response := Ask(Handler, 'GET', '/rotta.psp', 'giro-2');
  AssertEquals('giro-2', Response.Headers.First('X-Request-Id'));
  GetLogger(PspLogServer).Info('non voluto');
  GetLogger(PspLogServer).Warn('voluto');
  { l'errore della pagina, con la richiesta a cui è toccato; e ciò che il file lascia passare }
  AssertTrue(Pos('ERROR psp.page [giro-2] rotta.psp(1,', Content('tutto.log')) = 0);
  AssertTrue(Pos('|WARN psp.server [] voluto|', Content('tutto.log')) > 0);
  AssertEquals(-1, Pos('non voluto', Content('tutto.log')));
  AssertEquals(-1, Pos('index.psp', Content('tutto.log')));
  { le richieste in JSON, coi dati uno per uno }
  Rows := SplitChar(ReadFile(FFolder + '/richieste.json'), 10);
  AssertEquals(3, Rows.Count);
  AssertTrue(Pos('"level":"INFO","logger":"psp.access","message":"192.0.2.7 GET 200 ', Rows[0]) > 0);
  AssertTrue(Pos('"context":{"request":"giro-1","address":"192.0.2.7","method":"GET","status":"200","millis":"', Rows[0]) > 0);
  AssertTrue(Pos('"path":"/index.psp"}}', Rows[0]) > 0);
  AssertTrue(Pos('"request":"giro-2"', Rows[1]) > 0);
  AssertTrue(Pos('"status":"500"', Rows[1]) > 0);
  AssertTrue(Pos('"path":"/rotta.psp","problem":"rotta.psp(1,', Rows[1]) > 0);
  LogRepository().CloseAll();
end;

function TLogTests.SetupFailure(const AccessFile, ConfigFile, LevelText: string): string;
begin
  Result := 'accettato';
  try
    PspLogSetup(AccessFile, ConfigFile, LevelText, False);
  except
    on E: Exception do
      Result := ReplaceAll(E.Message, FFolder, 'CARTELLA');
  end;
end;

procedure TLogTests.SetupProblems;
begin
  AssertEquals('--log: il file non si apre: CARTELLA/manca/richieste.log', SetupFailure(FFolder + '/manca/richieste.log', '', ''));
  AssertEquals('--log-level: atteso trace, debug, info, warn, error, fatal oppure off; trovato "tanto"', SetupFailure('', '', 'tanto'));
  AssertEquals('--log-config: CARTELLA/manca.properties: the file is not there: CARTELLA/manca.properties',
    SetupFailure('', FFolder + '/manca.properties', ''));
  WriteText('log.properties', 'rootLogger.level = info' + #10 + 'rootLogger.colore = rosso' + #10);
  AssertEquals('--log-config: CARTELLA/log.properties, riga 2: unknown key: rootLogger.colore', SetupFailure('', FFolder + '/log.properties', ''));
  AssertFalse(PspLogFromFile());
  WriteText('log.properties', 'rootLogger.level = info' + #10);
  AssertEquals('--log-config non sta insieme a --log e a --log-level: dove vanno le richieste e da quale livello lo dice il file',
    SetupFailure(FFolder + '/richieste.log', FFolder + '/log.properties', ''));
  AssertEquals('--log-config non sta insieme a --log e a --log-level: dove vanno le richieste e da quale livello lo dice il file',
    SetupFailure('', FFolder + '/log.properties', 'debug'));
  AssertEquals('accettato', SetupFailure('', FFolder + '/log.properties', ''));
  AssertTrue(PspLogFromFile());
  AssertEquals('accettato', SetupFailure('', '', 'OFF'));
  AssertFalse(PspLogFromFile());
end;

procedure TLogTests.TheFileIsReadAgain;
var
  Round: Int;
begin
  WriteText('log.properties',
    'appender.a.type = File' + #10
    + 'appender.a.fileName = ' + FFolder + '/server.log' + #10
    + 'appender.a.layout.pattern = %p %m%n' + #10
    + 'rootLogger = warn, a' + #10);
  PspLogSetup('', FFolder + '/log.properties', '', False);
  AssertFalse(GetLogger(PspLogServer).IsEnabled(llInfo));
  WriteText('log.properties',
    'appender.a.type = File' + #10
    + 'appender.a.fileName = ' + FFolder + '/server.log' + #10
    + 'appender.a.layout.pattern = %p %m%n' + #10
    + 'rootLogger = debug, a' + #10);
  { non a ogni giro: ogni PspLogReloadSeconds }
  PspLogTick();
  AssertFalse(GetLogger(PspLogServer).IsEnabled(llInfo));
  for Round := 1 to PspLogReloadSeconds do
    PspLogTick();
  AssertTrue(GetLogger(PspLogServer).IsEnabled(llDebug));
  AssertEquals('INFO registri: configurazione riletta da ' + FFolder + '/log.properties|', Content('server.log'));
  { un file sbagliato: resta quello di prima, e lo si dice una volta }
  WriteText('log.properties', 'rootLogger = tanto' + #10);
  for Round := 1 to 3 * PspLogReloadSeconds do
    PspLogTick();
  AssertTrue(GetLogger(PspLogServer).IsEnabled(llDebug));
  AssertEquals('INFO registri: configurazione riletta da ' + FFolder + '/log.properties|ERROR --log-config: ' + FFolder
    + '/log.properties, riga 1: not a level: tanto (resta in vigore la configurazione di prima)|', Content('server.log'));
  LogRepository().CloseAll();
end;

function TChiacchierone.Parla: Boolean;
begin
  LogTrace('un passo');
  LogDebug('un dettaglio');
  LogInfo('eccomi');
  LogWarn('attenzione');
  LogError('non va');
  Result := LogIsDebug();
end;

{ Un appender Async davanti a un file: le righe passano da una coda e da un thread suo, e
  all'arresto ciò che aspetta viene scritto. }
procedure TLogTests.AQueueInFrontOfAFile;
var
  Rows: TList<String>;
  Number: Int;
begin
  WriteText('log.properties',
    'property.dove = ' + FFolder + #10
    + 'appender.file.type = File' + #10
    + 'appender.file.fileName = ${dove}/coda.log' + #10
    + 'appender.file.layout.pattern = %p %c %m%n' + #10
    + 'appender.queue.type = Async' + #10
    + 'appender.queue.appenderRef.a.ref = file' + #10
    + 'appender.queue.bufferSize = 64' + #10
    + 'rootLogger = info, queue' + #10);
  PspLogSetup('', FFolder + '/log.properties', '', False);
  for Number := 1 to 500 do
    GetLogger(PspLogServer).Info('riga ' + IntToStr(Number));
  PspLogShutdown();
  Rows := SplitChar(ReadFile(FFolder + '/coda.log'), 10);
  AssertEquals(501, Rows.Count);
  AssertEquals('INFO psp.server riga 1', Rows[0]);
  AssertEquals('INFO psp.server riga 500', Rows[499]);
  { dopo l'arresto non c'è più la coda: la riga va dritta al file }
  GetLogger(PspLogServer).Warn('dopo');
  Rows := SplitChar(ReadFile(FFolder + '/coda.log'), 10);
  AssertEquals('WARN psp.server dopo', Rows[500]);
end;

{ Un appender SMTP: un errore diventa una posta per ogni destinatario, spedita con la posta
  del server; senza posta configurata lo si dice all'avvio. }
procedure TLogTests.AMailForAnError;
var
  Mailer: TPspMailer;
  Entries: TList<TDirEntry>;
  Message: string;
  Index, ToFirst, ToSecond: Int;
begin
  ForceDirectories(FFolder + '/posta');
  WriteText('log.properties',
    'appender.mail.type = SMTP' + #10
    + 'appender.mail.to = guardia@example.com, capo@example.com' + #10
    + 'appender.mail.subject = [prova] %p %c: %m' + #10
    + 'appender.mail.layout.pattern = %p %c %m%n' + #10
    + 'appender.queue.type = Async' + #10
    + 'appender.queue.appenderRef.a.ref = mail' + #10
    + 'rootLogger = info, queue' + #10);
  PspLogUseMailer(nil);
  PspLogSetup('', FFolder + '/log.properties', '', False);
  AssertEquals('--log-config: l''appender SMTP mail vuole la posta del server: mancano --mail e --mail-from', PspLogMailProblem());
  Mailer := TPspMailer.Create();
  Mailer.SetTarget('dir:' + FFolder + '/posta');
  PspLogUseMailer(Mailer);
  { manca ancora chi la manda }
  AssertTrue(PspLogMailProblem() <> '');
  Mailer.From := 'sito@example.com';
  AssertEquals('', PspLogMailProblem());
  GetLogger(PspLogServer).Info('tutto bene');
  GetLogger(PspLogServer).Error('il forno non parte');
  PspLogShutdown();
  Entries := ListDirectory(FFolder + '/posta');
  AssertEquals(2, Entries.Count);
  ToFirst := 0;
  ToSecond := 0;
  for Index := 0 to Entries.Count - 1 do
  begin
    Message := ReadFile(FFolder + '/posta/' + Entries[Index].Name);
    AssertTrue(Pos('Subject: [prova] ERROR psp.server: il forno non parte', Message) > 0);
    AssertTrue(Pos('From: <sito@example.com>', Message) >= 0);
    if Pos('To: <guardia@example.com>', Message) > 0 then
      ToFirst := ToFirst + 1;
    if Pos('To: <capo@example.com>', Message) > 0 then
      ToSecond := ToSecond + 1;
  end;
  AssertEquals(1, ToFirst);
  AssertEquals(1, ToSecond);
  AssertEquals(1, Int(LogMailAppenders(LogRepository())[0].Written));
  { un destinatario che non è un indirizzo }
  WriteText('log.properties',
    'appender.mail.type = SMTP' + #10 + 'appender.mail.to = guardia' + #10 + 'rootLogger = info, mail' + #10);
  PspLogSetup('', FFolder + '/log.properties', '', False);
  AssertEquals('--log-config: l''appender SMTP mail ha un destinatario che non è un indirizzo: guardia', PspLogMailProblem());
  PspLogUseMailer(nil);
end;

{ L'elenco dei logger e il cambio di livello mentre il programma gira (la pagina dei logger
  di un sito). }
procedure TLogTests.LevelsWhileTheServerRuns;
var
  Repository: TLogRepository;
  Memory: TMemoryAppender;
  All: TList<TPspLoggerInfo>;
  Index, Access: Int;
  Problem: string;
begin
  Repository := LogRepository();
  PspLogSetup('', '', '', False);
  Repository.Root().RemoveAppenders();
  Memory := TMemoryAppender.Create('memoria', nil);
  Repository.Root().AddAppender(Memory);
  GetLogger('site.TCarrello');
  All := PspLogLoggers();
  AssertEquals('root', All[0].Name);
  AssertEquals('info', All[0].Level);
  AssertEquals('info', All[0].OwnLevel);
  AssertEquals('memoria', All[0].Appenders);
  Access := -1;
  for Index := 1 to All.Count - 1 do
  begin
    if Index > 1 then
      AssertTrue(All[Index - 1].Name < All[Index].Name);
    if All[Index].Name = PspLogAccess then
      Access := Index;
  end;
  AssertTrue(Access > 0);
  { senza --log le richieste sono spente, e non salgono alla radice }
  AssertEquals('off', All[Access].OwnLevel);
  AssertFalse(All[Access].Additive);
  { un logger sale di livello, e lo si scrive }
  AssertFalse(GetLogger('site.TCarrello').IsEnabled(llDebug));
  AssertTrue(PspLogSetLevel('site.TCarrello', 'Debug', 'anna', Problem));
  AssertEquals('', Problem);
  AssertTrue(GetLogger('site.TCarrello').IsEnabled(llDebug));
  AssertFalse(GetLogger('site.TOrdine').IsEnabled(llDebug));
  AssertTrue(Pos('psp.server - registri: livello di site.TCarrello portato a debug, da anna', Memory.Text()) > 0);
  { una cartella intera, anche se nessuno ha ancora scritto da lì }
  AssertTrue(PspLogSetLevel('page.admin', 'trace', '', Problem));
  AssertTrue(GetLogger('page.admin.ordini').IsEnabled(llTrace));
  { e torna a prenderlo da sopra }
  AssertTrue(PspLogSetLevel('site.TCarrello', '', 'anna', Problem));
  AssertFalse(GetLogger('site.TCarrello').IsEnabled(llDebug));
  AssertTrue(Pos('registri: site.TCarrello torna a prendere il livello da sopra (info), da anna', Memory.Text()) > 0);
  All := PspLogLoggers();
  for Index := 1 to All.Count - 1 do
    if All[Index].Name = 'site.TCarrello' then
    begin
      AssertEquals('', All[Index].OwnLevel);
      AssertEquals('info', All[Index].Level);
    end;
  { ciò che non va }
  AssertFalse(PspLogSetLevel('site', 'forte', '', Problem));
  AssertEquals('livello non valido: atteso trace, debug, info, warn, error, fatal oppure off', Problem);
  AssertFalse(PspLogSetLevel('si te', 'debug', '', Problem));
  AssertEquals('nome del logger non valido', Problem);
  AssertFalse(PspLogSetLevel('', 'debug', '', Problem));
  AssertFalse(PspLogSetLevel('.site', 'debug', '', Problem));
  AssertFalse(PspLogSetLevel('site.', 'debug', '', Problem));
  AssertFalse(PspLogSetLevel('root', '', '', Problem));
  AssertEquals('la radice non ha nessuno sopra da cui prendere il livello', Problem);
  AssertTrue(PspLogSetLevel('root', 'error', '', Problem));
  AssertFalse(GetLogger('site.TOrdine').IsEnabled(llWarn));
end;

procedure TLogTests.PageLoggerNames;
begin
  AssertEquals('page.index', PspPageLogName('page', '/index.psp'));
  AssertEquals('page.admin.ordini', PspPageLogName('page', '/admin/ordini.psp'));
  AssertEquals('view.listino', PspPageLogName('view', '/listino.psp'));
  AssertEquals('view._parti.testa', PspPageLogName('view', '/_parti/testa.psp'));
  { un punto dentro un nome separerebbe due livelli: diventa un trattino basso }
  AssertEquals('page.a.b_c', PspPageLogName('page', '/a//b.c.psp'));
  AssertEquals('page.senza_barra', PspPageLogName('page', 'senza barra'));
  AssertEquals('page', PspPageLogName('page', ''));
end;

procedure TLogTests.ThePageWritesInTheLogs;
var
  Memory: TMemoryAppender;
  Handler: TPspHandler;
  Response: TPspHttpResponse;
begin
  PspLogSetup('', '', 'trace', False);
  LogRepository().Root().RemoveAppenders();
  Memory := TMemoryAppender.Create('memoria', TPatternLayout.Create('%p %c [%X{request}] %m%n'));
  LogRepository().Root().AddAppender(Memory);
  ForceDirectories(FFolder + '/www/admin');
  WriteText('www/scrive.psp', '<% Log.Info(''uno''); Log.Debug(''due '' + Request.Id); Log.Error(''riga'' + #10 + ''falsa''); Log.Trace(''tre''); %>'
    + '[<%= Request.Id %>][<% if Log.Enabled(''debug'') then Response.Write(''si'') else Response.Write(''no''); %>]');
  WriteText('www/admin/sotto.voce.psp', '<% Log.Warn(''dentro''); %>[<% if Log.Enabled(''warn'') then Response.Write(''si'') else Response.Write(''no''); %>]');
  WriteText('www/sbaglia.psp', '<% if Log.Enabled(''tanto'') then Response.Write(''si''); %>');
  WriteText('www/fatale.psp', '<% if Log.Enabled(''fatal'') then Response.Write(''si''); %>');
  Handler := TPspHandler.Create(FFolder + '/www', False);
  Response := Ask(Handler, 'GET', '/scrive.psp', 'giro-9');
  AssertEquals('[giro-9][si]', Response.Body);
  AssertEquals('INFO page.scrive [giro-9] uno' + #10 + 'DEBUG page.scrive [giro-9] due giro-9' + #10
    + 'ERROR page.scrive [giro-9] riga?falsa' + #10 + 'TRACE page.scrive [giro-9] tre' + #10, Memory.Text());
  { il nome viene dal percorso: un livello per cartella, e lo si regola per cartella }
  Memory.Clear();
  Response := Ask(Handler, 'GET', '/admin/sotto.voce.psp', 'giro-10');
  AssertEquals('[si]', Response.Body);
  AssertEquals('WARN page.admin.sotto_voce [giro-10] dentro' + #10, Memory.Text());
  Memory.Clear();
  GetLogger('page.admin').SetLevel(llError);
  Response := Ask(Handler, 'GET', '/admin/sotto.voce.psp', 'giro-11');
  AssertEquals('[no]', Response.Body);
  AssertEquals('', Memory.Text());
  GetLogger('page').SetLevel(llInfo);
  Response := Ask(Handler, 'GET', '/scrive.psp', 'giro-12');
  AssertEquals('[giro-12][no]', Response.Body);
  AssertEquals('INFO page.scrive [giro-12] uno' + #10 + 'ERROR page.scrive [giro-12] riga?falsa' + #10, Memory.Text());
  { un livello che non esiste, o che una pagina non può usare, è un errore della pagina }
  Memory.Clear();
  Response := Ask(Handler, 'GET', '/sbaglia.psp', 'giro-13');
  AssertEquals(500, Response.Status);
  AssertTrue(Pos('ERROR psp.page [giro-13] sbaglia.psp(1,', Memory.Text()) = 0);
  AssertTrue(Pos('Log.Enabled: atteso trace, debug, info, warn oppure error; trovato "tanto"', Memory.Text()) > 0);
  Response := Ask(Handler, 'GET', '/fatale.psp', '');
  AssertEquals(500, Response.Status);
end;

procedure TLogTests.ThePageCannotFillTheDisk;
var
  Memory: TMemoryAppender;
  Handler: TPspHandler;
  Lines: TList<String>;
begin
  PspLogSetup('', '', 'info', False);
  LogRepository().Root().RemoveAppenders();
  Memory := TMemoryAppender.Create('memoria', TPatternLayout.Create('%p %m%n'));
  Memory.MaxLines := 5000;
  LogRepository().Root().AddAppender(Memory);
  WriteText('www/tante.psp', '<%! var Giro: Integer; %><% for Giro := 1 to 1500 do begin Log.Debug(''non conta''); Log.Info(''riga '' + IntToStr(Giro)); end; %>fine');
  WriteText('www/lunga.psp', '<%! var Giro: Integer; Testo: String; %><% Testo := ''''; for Giro := 1 to 900 do Testo := Testo + ''0123456789''; Log.Info(Testo); %>fine');
  Handler := TPspHandler.Create(FFolder + '/www', False);
  AssertEquals('fine', Ask(Handler, 'GET', '/tante.psp', '').Body);
  Lines := Memory.Lines();
  AssertEquals(PspLogMaxPerPage + 1, Lines.Count);
  AssertEquals('INFO riga 1' + #10, Lines[0]);
  AssertEquals('INFO riga 1000' + #10, Lines[PspLogMaxPerPage - 1]);
  AssertEquals('WARN la pagina ha già scritto 1000 righe nei registri: le altre di questa richiesta sono scartate' + #10, Lines[PspLogMaxPerPage]);
  { il conto è della richiesta: la prossima riparte }
  Memory.Clear();
  AssertEquals('fine', Ask(Handler, 'GET', '/tante.psp', '').Body);
  AssertEquals(PspLogMaxPerPage + 1, Memory.Count());
  { un testo lungo è tagliato, e si dice quanto era }
  Memory.Clear();
  AssertEquals('fine', Ask(Handler, 'GET', '/lunga.psp', '').Body);
  Lines := Memory.Lines();
  AssertEquals(1, Lines.Count);
  { 8192 byte: il taglio cade dopo «01» della decina }
  AssertEquals('5678901… (9000 byte)' + #10, Copy(Lines[0], Length(Lines[0]) - Length('5678901… (9000 byte)') - 1, Length('5678901… (9000 byte)') + 1));
  AssertEquals(5 + PspLogMaxText + Length('… (9000 byte)') + 1, Length(Lines[0]));
end;

procedure TLogTests.SiteObjectsWriteToo;
var
  Memory: TMemoryAppender;
  Thing: TChiacchierone;
begin
  PspLogSetup('', '', 'info', False);
  LogRepository().Root().RemoveAppenders();
  Memory := TMemoryAppender.Create('memoria', TPatternLayout.Create('%p %c [%X{request}] %m%n'));
  LogRepository().Root().AddAppender(Memory);
  { fuori da una pagina: scrive lo stesso, senza richiesta }
  Thing := TChiacchierone.Create();
  AssertFalse(Thing.Parla());
  AssertEquals('INFO site.TChiacchierone [] eccomi' + #10 + 'WARN site.TChiacchierone [] attenzione' + #10
    + 'ERROR site.TChiacchierone [] non va' + #10, Memory.Text());
  { il livello si regola per classe, o per tutti gli oggetti del sito }
  Memory.Clear();
  GetLogger('site.TChiacchierone').SetLevel(llDebug);
  AssertTrue(Thing.Parla());
  AssertEquals(4, Memory.Count());
  Memory.Clear();
  GetLogger('site.TChiacchierone').InheritLevel();
  GetLogger('site').SetLevel(llError);
  AssertFalse(Thing.Parla());
  AssertEquals('ERROR site.TChiacchierone [] non va' + #10, Memory.Text());
end;

{ Un appender Database: le righe dei registri in una tabella di una base di --db, dietro una
  coda. La tabella è del sito: senza, lo si dice all'avvio. Address è un file SQLite o
  l'indirizzo di un server. }
procedure TLogTests.RowsInOneBase(const Address: string);
const
  Table = 'psp_prova_registri';
var
  Registry: TPspDbRegistry;
  Session: TPspDbSession;
  Kind: TDbKind;
  Moment, TextType: string;
  Number: Int;
  Before: Int64;
  Rows: TDatabaseAppender;
begin
  Registry := TPspDbRegistry.Create();
  Registry.Add('registri', Address);
  Kind := PspParseDbTarget('registri', Address).Kind;
  Session := TPspDbSession.Create(Registry);
  try
    Session.Prepare('registri', 'drop table if exists ' + Table);
    Session.Execute();
  finally
    Session.Finish();
  end;
  WriteText('log.properties',
    'appender.rows.type = Database' + #10
    + 'appender.rows.connection = registri' + #10
    + 'appender.rows.tableName = ' + Table + #10
    + 'appender.rows.columnMapping.1.name = quando' + #10
    + 'appender.rows.columnMapping.1.isEventTimestamp = true' + #10
    + 'appender.rows.columnMapping.2.name = livello' + #10
    + 'appender.rows.columnMapping.2.pattern = %p' + #10
    + 'appender.rows.columnMapping.3.name = logger' + #10
    + 'appender.rows.columnMapping.3.pattern = %c' + #10
    + 'appender.rows.columnMapping.4.name = richiesta' + #10
    + 'appender.rows.columnMapping.4.pattern = %X{request}' + #10
    + 'appender.rows.columnMapping.4.nullIfEmpty = true' + #10
    + 'appender.rows.columnMapping.5.name = messaggio' + #10
    + 'appender.rows.columnMapping.5.pattern = %m' + #10
    + 'appender.rows.bufferSize = 10' + #10
    + 'appender.queue.type = Async' + #10
    + 'appender.queue.appenderRef.a.ref = rows' + #10
    + 'rootLogger = info, queue' + #10);
  PspLogUseDatabases(nil);
  PspLogSetup('', FFolder + '/log.properties', '', False);
  AssertEquals('--log-config: l''appender Database rows scrive nella base «registri», che non è fra quelle di --db',
    PspLogDatabaseProblem());
  PspLogUseDatabases(Registry);
  { la tabella non c'è: l'appender non la crea, e lo si dice prima di servire una pagina }
  AssertEquals(0, Pos('--log-config: l''appender Database rows: la tabella ' + Table + ' della base «registri» non si legge con le '
    + 'colonne quando, livello, logger, richiesta, messaggio (', PspLogDatabaseProblem()));
  AssertTrue(Pos('La tabella la dichiara il sito, con una migrazione', PspLogDatabaseProblem()) > 0);
  Moment := 'varchar(40)';
  TextType := 'varchar(200)';
  if Kind = dkPostgres then
    Moment := 'timestamptz';
  Session := TPspDbSession.Create(Registry);
  try
    Session.Prepare('registri', 'create table ' + Table + ' (quando ' + Moment + ', livello ' + TextType + ', logger ' + TextType
      + ', richiesta ' + TextType + ', messaggio ' + TextType + ')');
    Session.Execute();
  finally
    Session.Finish();
  end;
  AssertEquals('', PspLogDatabaseProblem());
  Before := InstantNow().ToUnixMillis();
  for Number := 1 to 25 do
    GetLogger(PspLogServer).Info('riga ' + IntToStr(Number));
  { un testo qualsiasi è un valore: passa come parametro }
  GetLogger('site.Forno').Error('l''arrosto è bruciato''); drop table ' + Table + '; --');
  GetLogger(PspLogServer).Debug('sotto il livello');
  Rows := LogDatabaseAppenders(LogRepository())[0];
  { all'arresto ciò che aspetta, nella coda e nel gruppo, viene scritto }
  PspLogShutdown();
  Session := TPspDbSession.Create(Registry);
  try
    Session.Prepare('registri', 'select count(*) as quante from ' + Table);
    AssertEquals(26, Int(Session.FieldInt('quante')));
    Session.Prepare('registri', 'select count(*) as quante from ' + Table + ' where richiesta is null');
    AssertEquals(26, Int(Session.FieldInt('quante')));
    Session.Prepare('registri', 'select quando, livello, logger, messaggio from ' + Table + ' where livello = :livello');
    Session.ParamText('livello', 'ERROR');
    AssertFalse(Session.EOF());
    AssertEquals('site.Forno', Session.Field('logger'));
    AssertEquals('l''arrosto è bruciato''); drop table ' + Table + '; --', Session.Field('messaggio'));
    { il momento si rilegge come lo leggono le pagine }
    AssertTrue(Session.FieldInstant('quando').ToUnixMillis() >= Before);
    AssertTrue(Session.FieldInstant('quando').ToUnixMillis() <= InstantNow().ToUnixMillis());
    Session.Next();
    AssertTrue(Session.EOF());
    Session.Prepare('registri', 'select messaggio from ' + Table + ' where messaggio = :messaggio');
    Session.ParamText('messaggio', 'riga 25');
    AssertFalse(Session.EOF());
  finally
    Session.Finish();
  end;
  { a gruppi: meno scritture che righe }
  AssertEquals(26, Int(Rows.Written));
  AssertEquals(0, Int(Rows.Failures));
  AssertTrue(Rows.Calls < 26);
  { una colonna che la tabella non ha: le righe si contano come perse, col motivo, e nessuno si ferma }
  WriteText('log.properties',
    'appender.rows.type = Database' + #10
    + 'appender.rows.connection = registri' + #10
    + 'appender.rows.tableName = ' + Table + #10
    + 'appender.rows.columnMapping.1.name = colonna_che_non_esiste' + #10
    + 'appender.rows.columnMapping.1.pattern = %m' + #10
    + 'rootLogger = info, rows' + #10);
  PspLogSetup('', FFolder + '/log.properties', '', False);
  AssertTrue(PspLogDatabaseProblem() <> '');
  GetLogger(PspLogServer).Info('persa');
  { due: questa, e l'avviso che l'appender non ha una coda davanti }
  AssertEquals(2, Int(LogDatabaseAppenders(LogRepository())[0].Failures));
  AssertTrue(LogDatabaseAppenders(LogRepository())[0].LastError <> '');
  PspLogShutdown();
  Session := TPspDbSession.Create(Registry);
  try
    Session.Prepare('registri', 'drop table ' + Table);
    Session.Execute();
  finally
    Session.Finish();
  end;
  PspLogUseDatabases(nil);
end;

{ Su SQLite sempre; con PSP_TEST_PG, PSP_TEST_MYSQL e PSP_TEST_MYSQL8 anche sui tre server (la
  base viene sporcata con la tabella psp_prova_registri, tolta alla fine). }
procedure TLogTests.RowsInATable;
const
  Variables: array[0..2] of string = ('PSP_TEST_PG', 'PSP_TEST_MYSQL', 'PSP_TEST_MYSQL8');
var
  Index: Int;
begin
  RowsInOneBase(FFolder + '/registri.sqlite');
  for Index := 0 to 2 do
    if GetEnvironmentVariable(Variables[Index]) <> '' then
      RowsInOneBase(GetEnvironmentVariable(Variables[Index]));
  { senza dire la base }
  WriteText('log.properties',
    'appender.rows.type = Database' + #10
    + 'appender.rows.tableName = registri' + #10
    + 'appender.rows.columnMapping.1.name = messaggio' + #10
    + 'appender.rows.columnMapping.1.pattern = %m' + #10
    + 'rootLogger = off, rows' + #10);
  PspLogSetup('', FFolder + '/log.properties', '', False);
  AssertEquals('--log-config: l''appender Database rows non dice in quale base scrive (connection = NOME, uno di quelli di --db)',
    PspLogDatabaseProblem());
end;

initialization
  RegisterTest(TLogTests);

end.
