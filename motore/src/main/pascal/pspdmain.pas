{ Il corpo del server HTTP per Blaise, come procedura: pspd lo chiama così com'è, un sito con
  oggetti propri (pspbean) lo chiama dopo averli registrati (examples/negozio). Il nostro strato
  HTTP (psphttp) sta sopra le fibre e le connessioni TCP della libreria: una fibra per connessione.

      PROGRAMMA --root=CARTELLA [--port=8080] [--config=FILE] [--sessions=FILE] [--dev] …

  Ascolta solo su 127.0.0.1, come la versione per Free Pascal: davanti va un proxy. }
unit pspdmain;

interface

{ Legge le opzioni, avvia il server e non torna finché non viene fermato. ProgramName è il nome
  mostrato nei messaggi. }
procedure PspRunHttpServer(const ProgramName: string);

var
  { Un sito che dichiara tutto nel file del sito lo mette a True prima di PspRunHttpServer: senza
    --context il server non parte, invece di rispondere 404 a ogni indirizzo. }
  PspContextRequired: Boolean;

implementation

uses
  SysUtils, StrUtils, Generics.Collections, IO.Files, async.fibers, psphttp, psppaths, pspdb, pspserver, pspstatus, pspjobs, pspmetrics, psputil, pspconfig, pspstdbeans, pspbean, pspcontext, pspmigrate, psporm, pspsessiondb, pspredis, pspsessionredis, psplog, psplogdb, logkit.logger, basedb.connection, migrationsdb.migrator, runtime.thread;

var
  GServer: TPspHttpListener;
  GHandler: TPspHandler;
  GConnections: TPspHttpConnections;
  { la porta dello stato di salute (--status-port), se c'è }
  GStatusServer: TPspHttpListener;
  GStatusConnections: TPspHttpConnections;
  GStatusHandler: TPspStatusHandler;
  { i lavori in sottofondo dichiarati dal sito; nil se non ce ne sono o sono spenti }
  GJobs: TPspJobRunner;
  GArgs: TList<String>;

const
  SaveEverySeconds = 30;

procedure ServerFiber(Arg: Pointer);
begin
  GServer.Serve();
end;

procedure StatusFiber(Arg: Pointer);
begin
  GStatusServer.Serve();
end;

{ Il valore di --nome=valore fra le opzioni raccolte (file di configurazione, poi riga di
  comando); Default se non c'è. }
function Option(const Name, Default: string): string;
begin
  Result := PspArgValue(GArgs, Name, Default);
end;

function Flag(const Name: string): Boolean;
begin
  Result := PspArgFlag(GArgs, Name);
end;

const
  KnownOptions: array[0..32] of string = ('root', 'port', 'max-request', 'max-sessions', 'threads', 'read-timeout',
    'db', 'public-url', 'mail', 'mail-from', 'mail-ca', 'mail-password-file', 'log', 'uploads', 'views', 'context', 'sessions', 'dev', 'quiet',
    'trust-proxy', 'help', 'migrations', 'no-migrate', 'migrate-status', 'schema',
    'session-store', 'log-config', 'log-level', 'status-port', 'stop-delay', 'job-workers', 'compress', 'statement-cache');

{ Un'opzione sconosciuta ferma l'avvio: un nome sbagliato (--trust-proxi) non deve passare in
  silenzio, e nemmeno un limite che il server non applica (--time-limit, --memory-limit). }
procedure CheckOptions;
var
  Index, Known: Int;
  Name: string;
  Found, WantsValue: Boolean;
begin
  for Index := 0 to GArgs.Count - 1 do
  begin
    Name := PspArgName(GArgs[Index]);
    Found := False;
    for Known := 0 to High(KnownOptions) do
      if KnownOptions[Known] = Name then
        Found := True;
    { una bandiera non ha valore, le altre lo vogliono }
    WantsValue := Pos('=', GArgs[Index]) >= 0;
    if Found and (PspIsFlagName(Name) = WantsValue) then
      Found := False;
    if not Found then
      raise Exception.Create('Opzione non riconosciuta: ' + GArgs[Index]);
  end;
end;

{ Le sessioni su file (--sessions): salvate all'arresto ordinato e ogni mezzo minuto, come nella
  versione per Free Pascal. }
type
  TSessionSaver = class(TPspStopHook)
  public
    FileName: string;
    procedure Save;
    procedure BeforeExit; override;
  end;

var
  GSessionSaver: TSessionSaver;

procedure TSessionSaver.Save;
begin
  try
    GHandler.Engine.Sessions.SaveTo(FileName);
  except
    on E: Exception do
      GetLogger(PspLogServer).Error(E.Message);
  end;
end;

procedure TSessionSaver.BeforeExit;
begin
  Save();
end;

{ Le ultime cose di un arresto ordinato. psphttp esce con Halt(0) da dentro lo scheduler, e a ciò
  che sta dopo RunSchedulerMC non si arriva: le sessioni, se hanno un file, e ciò che i registri
  tengono in coda vanno scritti da qui. }
type
  TLastThings = class(TPspStopHook)
  public
    procedure BeforeExit; override;
    function StillBusy: Boolean; override;
  end;

function TLastThings.StillBusy: Boolean;
begin
  Result := (GJobs <> nil) and (GJobs.Busy() > 0);
end;

{ Una delle fibre che fanno girare i lavori in sottofondo (--job-workers): prende un lavoro a cui
  tocca, lo fa, e se non ce ne sono aspetta un quarto di secondo. Dal segnale d'arresto non ne
  comincia altri. }
procedure JobFiber(Arg: Pointer);
begin
  while not PspStopRequested() do
    if not GJobs.RunDue(PspJobClockMs(), PspJobOffsetSeconds()) then
      if not GJobs.RunQueued(PspJobClockMs()) then
        FiberSleep(250);
end;

procedure TLastThings.BeforeExit;
begin
  if GSessionSaver <> nil then
    GSessionSaver.Save();
  PspLogShutdown();
end;

{ Una volta al secondo: i file dei registri riaperti dopo un SIGHUP, il file di --log-config
  riletto se è cambiato. }
procedure LogFiber(Arg: Pointer);
begin
  while not PspStopRequested() do
  begin
    FiberSleep(1000);
    if not PspStopRequested() then
      PspLogTick();
  end;
end;

procedure SessionSaverFiber(Arg: Pointer);
begin
  while not PspStopRequested() do
  begin
    FiberSleep(SaveEverySeconds * 1000);
    if not PspStopRequested() then
      GSessionSaver.Save();
  end;
end;

{ Le basi di dati: ogni --db=NOME=FILE, con gli stessi controlli della versione per Free Pascal.
  Il file può non esserci ancora (SQLite lo crea), la sua cartella sì, e fuori dalla radice delle
  pagine, come tutto ciò che non dev'essere servito. }
procedure AddDatabases;
var
  Index, Equal: Int;
  Value, Name, Target, Folder: string;
begin
  for Index := 0 to GArgs.Count - 1 do
  begin
    if not StartsStr('--db=', GArgs[Index]) then
      Continue;
    Value := Copy(GArgs[Index], 5, Length(GArgs[Index]) - 5);
    Equal := Pos('=', Value);
    if Equal < 1 then
      raise Exception.Create('--db: atteso NOME=FILE');
    Name := Copy(Value, 0, Equal);
    Target := Copy(Value, Equal + 1, Length(Value) - Equal - 1);
    if PspDbIsUrl(Target) then
    begin
      { un server (PostgreSQL): l'indirizzo lo controlla il registro, che rifiuta ciò che non c'è }
      GHandler.Engine.Databases.Add(Name, Target);
      Continue;
    end;
    Folder := ExtractFileDir(Target);
    if Folder = '' then
      Folder := '.';
    Folder := PspRealPath(Folder);
    if (Folder = '') or (GetFileKind(Folder, True) <> fkDirectory) then
      raise Exception.Create('--db: la cartella del file non esiste: ' + Target);
    if PspIsUnder(GHandler.Root, Folder) then
      raise Exception.Create('--db: il file deve stare fuori dalla radice delle pagine');
    GHandler.Engine.Databases.Add(Name, Folder + '/' + ExtractFileName(Target));
  end;
end;

{ I file .psp della cartella delle migrazioni li esegue il motore delle pagine. }
type
  TEngineMigrationRunner = class(TPspMigrationRunner)
  public
    procedure RunFile(const FileName: string; Connection: TDbConnection); override;
  end;

procedure TEngineMigrationRunner.RunFile(const FileName: string; Connection: TDbConnection);
begin
  GHandler.Engine.RenderMigration(FileName, Connection);
end;

{ Le migrazioni di una base: i file SQL numerati della cartella che la base non ha ancora si
  applicano qui. Con StatusOnly non si tocca nulla e si scrive a che punto è: dà quante
  migrazioni non sono a posto. Origin dice dove è scritta la cartella, per i messaggi. }
function MigrateOne(const Name, GivenFolder, Origin: string; StatusOnly: Boolean): Int;
var
  Line: Int;
  Folder, Target, Row: string;
  Migrator: TPspMigrator;
  Log: TList<String>;
  Plan: TList<TMigration>;
begin
  Result := 0;
  Folder := PspRealPath(GivenFolder);
  if (Folder = '') or (GetFileKind(Folder, True) <> fkDirectory) then
    raise Exception.Create(Origin + ': cartella inesistente: ' + GivenFolder);
  if (Folder = GHandler.Root) or PspIsUnder(GHandler.Root, Folder) then
    raise Exception.Create(Origin + ': la cartella deve stare fuori dalla radice delle pagine');
  if not GHandler.Engine.Databases.Find(Name, Target) then
    raise Exception.Create(Origin + ': la base «' + Name + '» non è fra quelle di --db');
  Migrator := TPspMigrator.Create(Name, Target, Folder);
  Migrator.ScriptRunner := TEngineMigrationRunner.Create();
  if StatusOnly then
  begin
    try
      Plan := Migrator.Plan(False);
    except
      on E: Exception do
      begin
        Migrator.Close();
        raise;
      end;
    end;
    Migrator.Close();
    if Plan.Count = 0 then
      WriteLn(Name + ': nessuna migrazione nella cartella');
    for Line := 0 to Plan.Count - 1 do
    begin
      Row := Name + ': ' + Plan[Line].Name + ': ' + PspMigrationStateText(Plan[Line].State);
      if Plan[Line].AppliedAt <> '' then
        Row := Row + ' (' + Plan[Line].AppliedAt + ')';
      WriteLn(Row);
      if (Plan[Line].State <> msApplied) and (Plan[Line].State <> msNoFile) then
        Inc(Result);
    end;
    Exit;
  end;
  Log := TList<String>.Create();
  try
    Migrator.Apply(Log);
  except
    on E: Exception do
    begin
      { ciò che è andato a buon fine prima dell'errore resta applicato: lo si dice }
      for Line := 0 to Log.Count - 1 do
        GetLogger(PspLogMigrations).Info('migrazioni di ' + Log[Line]);
      Migrator.Close();
      raise;
    end;
  end;
  Migrator.Close();
  for Line := 0 to Log.Count - 1 do
    GetLogger(PspLogMigrations).Info('migrazioni di ' + Log[Line]);
end;

{ Le classi del sito che stanno in una tabella (il metodo Mapping, <entity> nel file del sito),
  provate contro la base vera dopo le migrazioni: '' se corrispondono. }
function EntityProblem: string;
var
  Session: TPspDbSession;
begin
  Session := TPspDbSession.Create(GHandler.Engine.Databases);
  Result := PspMappingProblem(Session, PspBeans());
  try
    Session.Finish();
  except
    on E: Exception do
      if Result = '' then
        Result := PspDbText(E.Message);
  end;
end;

{ --schema=NOME: la bozza di ciò che manca nella base NOME perché corrisponda alle classi
  conservate del sito, un'istruzione per riga chiusa dal punto e virgola. Non esegue nulla: è il
  testo da leggere, correggere e salvare come prossimo file delle migrazioni. Dà quante istruzioni
  ha scritto. }
function WriteSchemaDraft(const Database: string): Int;
var
  Session: TPspDbSession;
  Draft: TList<String>;
  Index: Int;
begin
  if PspEntityNames(PspBeans(), Database).Count = 0 then
    raise Exception.Create('--schema: nessuna classe conservata sta nella base «' + Database + '» (le basi sono quelle di --db; le classi, quelle con una tabella)');
  Session := TPspDbSession.Create(GHandler.Engine.Databases);
  Draft := PspSchemaDraft(Session, PspBeans(), Database);
  Session.Finish();
  Result := Draft.Count;
  if Result = 0 then
    WriteLn('-- ' + Database + ': alle classi non manca nulla');
  for Index := 0 to Draft.Count - 1 do
    WriteLn(Draft[Index] + ';');
end;

{ La cartella dichiarata nel file del sito per una base, secondo il server dove sta: quella col suo
  driver, altrimenti quella senza. }
function SiteMigrationFolder(const Name: string): string;
var
  Target: string;
begin
  if not GHandler.Engine.Databases.Find(Name, Target) then
    raise Exception.Create('<migrations>: la base «' + Name + '» non è fra quelle di --db');
  Result := PspBeans().MigrationFolderFor(Name, PspDbDriver(Name, Target));
end;

{ Le migrazioni dichiarate nel file del sito (<migrations>) e quelle di
  --migrations=NOME=CARTELLA, una cartella per base di dati: all'avvio, prima del codice d'avvio del sito
  e della prima richiesta. Un errore solleva un'eccezione: il server non parte con uno schema a
  metà. --no-migrate le salta (le applica un altro, o le si vuole guardare prima); con StatusOnly
  (--migrate-status) si scrive solo a che punto è ogni base. }
function RunMigrations(StatusOnly: Boolean): Int;
var
  Index, Equal, Other: Int;
  Value, Name: string;
  Seen, SiteNames, SiteFolders, GivenNames, GivenFolders: TList<String>;
begin
  Result := 0;
  Seen := TList<String>.Create();
  SiteNames := TList<String>.Create();
  SiteFolders := TList<String>.Create();
  GivenNames := TList<String>.Create();
  GivenFolders := TList<String>.Create();
  { prima si decide tutto, poi si applica: una dichiarazione sbagliata non lascia una base migrata
    e l'altra no }
  for Index := 0 to PspBeans().MigrationCount() - 1 do
  begin
    Name := PspBeans().MigrationDb(Index);
    { la stessa base può avere più elementi, uno per driver: la cartella è una sola }
    if Seen.IndexOf(LowerCase(Name)) < 0 then
    begin
      Seen.Add(LowerCase(Name));
      SiteNames.Add(Name);
    end;
  end;
  for Index := 0 to GArgs.Count - 1 do
  begin
    if not StartsStr('--migrations=', GArgs[Index]) then
      Continue;
    Value := Copy(GArgs[Index], 13, Length(GArgs[Index]) - 13);
    Equal := Pos('=', Value);
    if Equal < 1 then
      raise Exception.Create('--migrations: atteso NOME=CARTELLA');
    Name := Copy(Value, 0, Equal);
    for Other := 0 to Seen.Count - 1 do
      if Seen[Other] = LowerCase(Name) then
        raise Exception.Create('--migrations: le migrazioni della base «' + Name + '» sono dichiarate due volte');
    Seen.Add(LowerCase(Name));
    GivenNames.Add(Name);
    GivenFolders.Add(Copy(Value, Equal + 1, Length(Value) - Equal - 1));
  end;
  for Index := 0 to SiteNames.Count - 1 do
    SiteFolders.Add(SiteMigrationFolder(SiteNames[Index]));
  for Index := 0 to SiteNames.Count - 1 do
    Result := Result + MigrateOne(SiteNames[Index], SiteFolders[Index], '<migrations>', StatusOnly);
  for Index := 0 to GivenNames.Count - 1 do
    Result := Result + MigrateOne(GivenNames[Index], GivenFolders[Index], '--migrations', StatusOnly);
  if StatusOnly and (Seen.Count = 0) then
    raise Exception.Create('--migrate-status: nessuna cartella di migrazioni (--migrations=NOME=CARTELLA, o <migrations> nel file del sito)');
end;

{ Un avvio che non riesce: sull'uscita del programma, come sempre; e nei registri, se li decide
  un file (chi li raccoglie lo vede anche lì). }
procedure StartFailure(const Text: string);
begin
  WriteLn(Text);
  if PspLogFromFile() then
    GetLogger(PspLogServer).Fatal(Text);
end;

{ La parola d'ordine del relay della posta, da un file che contiene solo lei (la fine riga in
  fondo non conta). Un file che altri utenti possono leggere lo si dice, come per le basi di dati. }
function MailPasswordFrom(const FileName: string): string;
var
  Last: Int;
begin
  if GetFileKind(FileName) <> fkFile then
    raise Exception.Create('--mail-password-file: ' + FileName + ' non è un file');
  Result := PspReadFile(FileName);
  Last := Length(Result);
  while (Last > 0) and ((Result[Last - 1] = 10) or (Result[Last - 1] = 13)) do
    Last := Last - 1;
  Result := Copy(Result, 0, Last);
  if Result = '' then
    raise Exception.Create('--mail-password-file: ' + FileName + ' è vuoto');
  if (GetPermissions(FileName) and 63) <> 0 then
    WriteLn(StdErr, 'attenzione: ' + FileName + ' contiene la parola d''ordine della posta ed è leggibile da altri utenti (chmod 600)');
end;

{ Esce, dopo aver scritto ciò che i registri tengono in coda. }
procedure LeaveWith(Code: Int);
begin
  PspLogShutdown();
  Halt(Code);
end;

procedure PspRunHttpServer(const ProgramName: string);
var
  Unsettled: Int;
  SchemaOnly: Boolean;
  Root, Uploads, Views, ContextFile: string;
  Port, StatusPort, StopDelay, JobWorkers, WorkerIndex, MaxBodyKb, MaxSessions, Threads, ReadTimeoutSeconds, StatementCache, Loaded: Int;
  SessionFile, SessionStore: string;
  SessionBackend: TPspDbSessionBackend;
  RedisBackend: TPspRedisSessionBackend;
  RedisTarget: TPspRedisTarget;
begin
  try
    GArgs := PspCollectArgs();
    CheckOptions();
  except
    on E: Exception do
    begin
      WriteLn(ProgramName + ': ' + E.Message);
      Halt(2);
    end;
  end;
  SchemaOnly := Option('schema', '') <> '';
  Root := Option('root', '');
  Port := StrToIntDef(Option('port', '8080'), 0);
  if (Root = '') or (Port < 1) or (Port > 65535) then
  begin
    WriteLn('Uso: ' + ProgramName + ' --root=CARTELLA [--port=8080] [--max-request=KB] [--max-sessions=N] [--threads=N] [--read-timeout=SECONDI] [--status-port=PORTA] [--stop-delay=SECONDI] [--job-workers=N] [--statement-cache=N] [--db=NOME=FILE|postgres://UTENTE@HOST[:PORTA]/BASE|mysql://UTENTE@HOST[:PORTA]/BASE ...] [--public-url=https://HOST] [--mail=dir:CARTELLA|smtp://HOST[:PORTA]|smtp+starttls://HOST|smtps://HOST] [--mail-ca=FILE.pem] [--mail-password-file=FILE] [--mail-from=INDIRIZZO] [--trust-proxy] [--compress] [--log=FILE] [--log-config=FILE] [--log-level=LIVELLO] [--sessions=FILE] [--session-store=db:NOME|redis://HOST[:PORTA]] [--uploads=CARTELLA] [--views=CARTELLA] [--context=FILE] [--migrations=NOME=CARTELLA ...] [--no-migrate] [--migrate-status] [--schema=NOME] [--config=FILE] [--dev]');
    Halt(2);
  end;
  try
    { il file del sito (oggetti, DAO e servizi, controller e indirizzi), prima di tutto il resto:
      il dispatcher legge gli indirizzi quando nasce. Poi si controlla ciò che è dichiarato, lì o
      nel programma: un nome sbagliato ferma l'avvio. Il file sta fuori dalla radice, come le
      viste (lo si guarda più sotto, quando la radice è nota). }
    ContextFile := '';
    if PspContextRequired and (Option('context', '') = '') then
      raise Exception.Create('manca --context=FILE: il file del sito, con gli oggetti, i controller e gli indirizzi');
    if Option('context', '') <> '' then
    begin
      ContextFile := PspRealPath(Option('context', ''));
      if (ContextFile = '') or (GetFileKind(ContextFile, True) <> fkFile) then
        raise Exception.Create('--context: file inesistente: ' + Option('context', ''));
      PspLoadContextFile(PspBeans(), ContextFile);
    end;
    try
      PspBeans().ResolveBeans();
    except
      on E: Exception do
      begin
        if ContextFile <> '' then
          raise Exception.Create(ContextFile + ': ' + E.Message);
        raise;
      end;
    end;
    { i registri prima di tutto ciò che può scriverci: --log (le richieste in un file), oppure
      --log-config (un file che dice tutto), oppure la disposizione di sempre }
    PspLogSetup(Option('log', ''), Option('log-config', ''), Option('log-level', ''), Flag('quiet'));
    GHandler := TPspHandler.Create(Root, Flag('dev'));
    GHandler.TrustProxy := Flag('trust-proxy');
    GHandler.Compress := Flag('compress');
    AddDatabases();
    { la cartella dei file caricati: fuori dalla radice, perché un file caricato non dev'essere
      né eseguito né servito }
    if Option('uploads', '') <> '' then
    begin
      Uploads := PspRealPath(Option('uploads', ''));
      if (Uploads = '') or (GetFileKind(Uploads, True) <> fkDirectory) then
        raise Exception.Create('--uploads: cartella inesistente: ' + Option('uploads', ''));
      if (Uploads = GHandler.Root) or PspIsUnder(GHandler.Root, Uploads) or PspIsUnder(Uploads, GHandler.Root) then
        raise Exception.Create('--uploads: la cartella deve stare fuori dalla radice delle pagine');
      GHandler.Engine.UploadDir := Uploads;
      PspUploadFolder := Uploads;
    end;
    { le viste dei controller: fuori dalla radice, così nessuno le chiede direttamente }
    if Option('views', '') <> '' then
    begin
      Views := PspRealPath(Option('views', ''));
      if (Views = '') or (GetFileKind(Views, True) <> fkDirectory) then
        raise Exception.Create('--views: cartella inesistente: ' + Option('views', ''));
      if (Views = GHandler.Root) or PspIsUnder(GHandler.Root, Views) then
        raise Exception.Create('--views: la cartella deve stare fuori dalla radice delle pagine');
      GHandler.Engine.ViewRoot := Views;
    end;
    if (ContextFile <> '') and PspIsUnder(GHandler.Root, ContextFile) then
      raise Exception.Create('--context: il file deve stare fuori dalla radice delle pagine');
    { HSTS si manda solo a chi è arrivato in HTTPS, e questo lo dice il proxy: senza un proxy fidato
      non partirebbe mai, e il sito crederebbe di averla }
    if (PspBeans().Hsts() <> '') and not Flag('trust-proxy') then
      raise Exception.Create(ContextFile + ': <security hsts>: serve --trust-proxy, perché l''intestazione si manda '
        + 'solo alle richieste che il proxy dichiara arrivate in HTTPS (X-Forwarded-Proto)');
    Unsettled := 0;
    if Flag('migrate-status') then
      Unsettled := RunMigrations(True)
    else if SchemaOnly then
      { --schema guarda la base com'è: non applica nulla, nemmeno le migrazioni }
      Unsettled := WriteSchemaDraft(Option('schema', ''))
    else if not Flag('no-migrate') then
      RunMigrations(False);
    { gli appender Database dei registri scrivono nelle basi di --db; la loro tabella la dichiara
      il sito con una migrazione, quindi si controlla dopo le migrazioni }
    PspLogUseDatabases(GHandler.Engine.Databases);
    if not Flag('migrate-status') and not SchemaOnly and (PspLogDatabaseProblem() <> '') then
      raise Exception.Create(PspLogDatabaseProblem());
    { lo stesso per la coda dei lavori: le sue tabelle le crea un passo di migrazione del sito }
    if not Flag('migrate-status') and not SchemaOnly and (PspJobQueueProblem(GHandler.Engine, PspBeans()) <> '') then
      raise Exception.Create(PspJobQueueProblem(GHandler.Engine, PspBeans()));
    { le classi conservate da un DAO generico: tabella e colonne devono esserci, altrimenti il
      primo errore lo vedrebbe un visitatore }
    if not Flag('migrate-status') and not SchemaOnly and not Flag('no-migrate') and (EntityProblem() <> '') then
      raise Exception.Create(EntityProblem());
    { dove va la posta di Server.SendMail, e chi la manda }
    if Option('mail', '') <> '' then
      GHandler.Engine.Mailer.SetTarget(Option('mail', ''));
    if Option('mail-ca', '') <> '' then
    begin
      if (GHandler.Engine.Mailer.Scheme() <> 'smtps') and (GHandler.Engine.Mailer.Scheme() <> 'smtp+starttls') then
        raise Exception.Create('--mail-ca: serve solo con --mail=smtps://… o smtp+starttls://…');
      GHandler.Engine.Mailer.SetCaFile(Option('mail-ca', ''));
    end;
    { la parola d'ordine dell'utente del relay: da un file, dall'ambiente, o già nell'indirizzo }
    if Option('mail-password-file', '') <> '' then
      GHandler.Engine.Mailer.SetPassword(MailPasswordFrom(Option('mail-password-file', '')))
    else if (GHandler.Engine.Mailer.User <> '') and not GHandler.Engine.Mailer.HasPassword() then
      GHandler.Engine.Mailer.SetPassword(GetEnvironmentVariable('PSP_MAIL_PASSWORD'));
    if GHandler.Engine.Mailer.AccountProblem() <> '' then
      raise Exception.Create(GHandler.Engine.Mailer.AccountProblem());
    if Option('mail-from', '') <> '' then
    begin
      if not PspIsEmail(Option('mail-from', '')) then
        raise Exception.Create('--mail-from: atteso un indirizzo, trovato "' + Option('mail-from', '') + '"');
      GHandler.Engine.Mailer.From := Option('mail-from', '');
    end;
    { gli appender SMTP dei registri spediscono con la stessa posta }
    PspLogUseMailer(GHandler.Engine.Mailer);
    if PspLogMailProblem() <> '' then
      raise Exception.Create(PspLogMailProblem());
    { l'indirizzo con cui il sito è raggiunto da fuori: per Server.PublicUrl }
    try
      GHandler.Engine.SetPublicUrl(Option('public-url', ''));
    except
      on E: Exception do
        raise Exception.Create('--public-url: ' + E.Message + ' (trovato "' + Option('public-url', '') + '")');
    end;
  except
    on E: Exception do
    begin
      WriteLn(ProgramName + ': ' + E.Message);
      LeaveWith(2);
    end;
  end;
  { --migrate-status, --schema: detto lo stato o scritta la bozza, si esce; 1 se qualcosa non è a posto }
  if Flag('migrate-status') or SchemaOnly then
  begin
    if Unsettled > 0 then
      LeaveWith(1);
    LeaveWith(0);
  end;
  GConnections := TPspHttpConnections.Create(GHandler);
  { gli stessi nomi e limiti della versione per Free Pascal }
  MaxBodyKb := StrToIntDef(Option('max-request', '1024'), 0);
  if (MaxBodyKb < 1) or (MaxBodyKb > 1048576) then
  begin
    WriteLn(ProgramName + ': --max-request fra 1 e 1048576 (KB)');
    LeaveWith(2);
  end;
  MaxSessions := StrToIntDef(Option('max-sessions', '10000'), 0);
  if (MaxSessions < 1) or (MaxSessions > 10000000) then
  begin
    WriteLn(ProgramName + ': --max-sessions fra 1 e 10000000');
    LeaveWith(2);
  end;
  { quanti thread eseguono le fibre: 0 = uno per processore }
  Threads := StrToIntDef(Option('threads', '0'), -1);
  if (Threads < 0) or (Threads > 1024) then
  begin
    WriteLn(ProgramName + ': --threads fra 0 (uno per processore) e 1024');
    LeaveWith(2);
  end;
  { le connessioni SQLite tenute da parte: una per thread. Con meno, quelle in più si aprono e si
    chiudono di continuo accanto a quelle tenute, e la memoria del programma sale (misurato) }
  if Threads > 0 then
    GHandler.Engine.Databases.Pool.MaxIdleSqlite := Threads
  else
    GHandler.Engine.Databases.Pool.MaxIdleSqlite := GetCPUCount();
  { quante istruzioni preparate tiene ogni connessione alla base: 0 = nessuna }
  StatementCache := StrToIntDef(Option('statement-cache', IntToStr(PspDefaultStatementCache)), -1);
  if (StatementCache < 0) or (StatementCache > PspMaxStatementCache) then
  begin
    WriteLn(ProgramName + ': --statement-cache fra 0 (nessuna istruzione tenuta da parte) e ' + IntToStr(PspMaxStatementCache));
    LeaveWith(2);
  end;
  GHandler.Engine.Databases.StatementCache := StatementCache;
  { quanto può tacere una connessione prima di essere chiusa }
  ReadTimeoutSeconds := StrToIntDef(Option('read-timeout', IntToStr(PspDefaultReadTimeoutMs div 1000)), -1);
  if (ReadTimeoutSeconds < 0) or (ReadTimeoutSeconds > 3600) then
  begin
    WriteLn(ProgramName + ': --read-timeout fra 0 (nessun tempo massimo) e 3600 (secondi)');
    LeaveWith(2);
  end;
  { la porta dello stato di salute: un'altra, e solo se la si chiede }
  StatusPort := 0;
  if Option('status-port', '') <> '' then
  begin
    StatusPort := StrToIntDef(Option('status-port', ''), 0);
    if (StatusPort < 1) or (StatusPort > 65535) or (StatusPort = Port) then
    begin
      WriteLn(ProgramName + ': --status-port fra 1 e 65535, e non la porta del sito');
      LeaveWith(2);
    end;
  end;
  { per quanto, dopo il segnale d'arresto, si serve ancora tutto }
  StopDelay := StrToIntDef(Option('stop-delay', '0'), -1);
  if (StopDelay < 0) or (StopDelay > 300) then
  begin
    WriteLn(ProgramName + ': --stop-delay fra 0 (ci si ferma subito) e 300 (secondi)');
    LeaveWith(2);
  end;
  PspStopDelaySeconds := StopDelay;
  JobWorkers := StrToIntDef(Option('job-workers', '1'), -1);
  if (JobWorkers < 0) or (JobWorkers > PspMaxJobWorkers) then
  begin
    WriteLn(ProgramName + ': --job-workers fra 0 (i lavori in sottofondo non girano) e ' + IntToStr(PspMaxJobWorkers));
    LeaveWith(2);
  end;
  GHandler.Engine.Sessions.MaxSessions := MaxSessions;
  { le sessioni di prima del riavvio: un file rovinato non deve impedire l'avvio }
  SessionFile := Option('sessions', '');
  { le sessioni in un deposito esterno: più programmi le vedono, un riavvio non le perde }
  SessionStore := Option('session-store', '');
  RedisTarget := nil;
  if SessionStore <> '' then
  begin
    if SessionFile <> '' then
    begin
      WriteLn(ProgramName + ': --session-store e --sessions non stanno insieme (le sessioni sono già nel deposito)');
      LeaveWith(2);
    end;
    if Copy(SessionStore, 0, 5) = 'redis' then
    begin
      { la parola d'ordine può stare fuori dalla riga di comando: PSP_REDIS_PASSWORD }
      try
        RedisTarget := PspRedisParseTarget(SessionStore);
      except
        on E: Exception do
        begin
          WriteLn(ProgramName + ': --session-store: ' + E.Message);
          LeaveWith(2);
        end;
      end;
      if RedisTarget.Password = '' then
        RedisTarget.Password := GetEnvironmentVariable('PSP_REDIS_PASSWORD');
    end
    else if (Copy(SessionStore, 0, 3) <> 'db:') or not PspValidDbName(Copy(SessionStore, 3, Length(SessionStore) - 3)) then
    begin
      WriteLn(ProgramName + ': --session-store=db:NOME (una base di --db) oppure redis://[:PAROLA@]HOST[:PORTA][/NUMERO]');
      LeaveWith(2);
    end;
    try
      if RedisTarget <> nil then
      begin
        RedisBackend := TPspRedisSessionBackend.Create(RedisTarget);
        RedisBackend.Prepare();
        GHandler.Engine.Sessions.Backend := RedisBackend;
      end
      else
      begin
        SessionBackend := TPspDbSessionBackend.Create(GHandler.Engine.Databases, Copy(SessionStore, 3, Length(SessionStore) - 3));
        SessionBackend.Prepare();
        GHandler.Engine.Sessions.Backend := SessionBackend;
      end;
    except
      on E: Exception do
      begin
        WriteLn(ProgramName + ': --session-store: ' + PspDbText(E.Message));
        LeaveWith(1);
      end;
    end;
  end;
  if SessionFile <> '' then
  begin
    if GetFileKind(SessionFile, True) = fkFile then
      try
        Loaded := GHandler.Engine.Sessions.LoadFrom(SessionFile);
        GetLogger(PspLogServer).Info('sessioni caricate: ' + IntToStr(Loaded));
      except
        on E: Exception do
          GetLogger(PspLogServer).Warn(E.Message + ' (si parte senza sessioni)');
      end;
    GSessionSaver := TSessionSaver.Create();
    GSessionSaver.FileName := SessionFile;
  end;
  GConnections.MaxBodyBytes := MaxBodyKb * 1024;
  GConnections.ReadTimeoutMs := Int64(ReadTimeoutSeconds) * 1000;
  { Codice d'avvio del sito: tipicamente riempie Application, crea le tabelle, definisce gli
    indirizzi. Se fallisce il server non parte: un sito avviato a metà è peggio di un sito fermo. }
  if GetFileKind(GHandler.Root + '/' + PspGlobalPage, True) = fkFile then
    try
      GHandler.Engine.RenderStartup(GHandler.Root + '/' + PspGlobalPage);
    except
      on E: Exception do
      begin
        StartFailure(PspGlobalPage + ' è fallita, il server non parte: ' + ReplaceAll(E.Message, GHandler.Root + '/', ''));
        LeaveWith(1);
      end;
    end;
  GServer := TPspHttpListener.Create(GConnections);
  GServer.StackBytes := PspPageStackBytes;
  if not GServer.Start(Port) then
  begin
    StartFailure(ProgramName + ': la porta ' + IntToStr(Port) + ' non è disponibile');
    LeaveWith(1);
  end;
  GStatusServer := nil;
  { lo stato c'è sempre (lo può mostrare una pagina del sito: PspStatus); la porta solo a richiesta }
  GStatusHandler := TPspStatusHandler.Create(GHandler.Engine.Databases, GHandler.Engine.Sessions, PspBeans());
  GStatusHandler.Site := GConnections;
  GStatusHandler.Engine := GHandler.Engine;
  PspSetStatus(GStatusHandler);
  if StatusPort > 0 then
  begin
    GStatusConnections := TPspHttpConnections.Create(GStatusHandler);
    { nessuno manda un corpo a questa porta }
    GStatusConnections.MaxBodyBytes := 1024;
    GStatusConnections.Auxiliary := True;
    GStatusConnections.ReadTimeoutMs := Int64(ReadTimeoutSeconds) * 1000;
    GStatusServer := TPspHttpListener.Create(GStatusConnections);
    GStatusServer.Auxiliary := True;
    if not GStatusServer.Start(StatusPort) then
    begin
      StartFailure(ProgramName + ': la porta ' + IntToStr(StatusPort) + ' (--status-port) non è disponibile');
      LeaveWith(1);
    end;
  end;
  PspMetricsStarted();
  GetLogger(PspLogServer).Info(ProgramName + ' (Blaise): http://127.0.0.1:' + IntToStr(Port) + '/  radice ' + GHandler.Root);
  if StatusPort > 0 then
    GetLogger(PspLogServer).Info('stato di salute e misure: http://127.0.0.1:' + IntToStr(StatusPort) + '/live, /ready, /metrics');
  PspInstallStopSignals();
  PspInstallReopenSignal();
  SpawnFiber(@ServerFiber, nil);
  if GStatusServer <> nil then
    SpawnFiber(@StatusFiber, nil);
  SpawnFiber(@LogFiber, nil);
  if GSessionSaver <> nil then
    SpawnFiber(@SessionSaverFiber, nil);
  GJobs := nil;
  { anche senza lavori dichiarati, se c'è la coda: le lettere di SendMailLater sono righe sue }
  if (PspBeans().JobCount() > 0) or (PspBeans().JobQueueDb() <> '') then
  begin
    if JobWorkers = 0 then
      GetLogger(PspLogServer).Info('lavori in sottofondo: dichiarati ' + IntToStr(PspBeans().JobCount()) + ', spenti (--job-workers=0)')
    else
    begin
      GJobs := TPspJobRunner.Create(GHandler.Engine, PspBeans());
      GJobs.Start(PspJobClockMs(), PspJobOffsetSeconds());
      PspSetJobs(GJobs);
      for WorkerIndex := 1 to JobWorkers do
        SpawnFiber(@JobFiber, nil);
      GetLogger(PspLogServer).Info('lavori in sottofondo: dichiarati ' + IntToStr(PspBeans().JobCount()) + ', al più '
        + IntToStr(JobWorkers) + ' insieme');
    end;
  end;
  PspStopHook := TLastThings.Create();
  RunSchedulerMC(Threads);
  { qui si arriva solo se lo scheduler finisce da sé }
  PspLogShutdown();
end;

end.
