{ Le migrazioni: lo schema di una base di dati cresce con file SQL numerati, tenuti in una
  cartella accanto al sito (001_tabelle.sql, 002_indici.sql…). All'avvio il programma applica
  quelli che la base non ha ancora, in ordine, ognuno nella sua transazione, e lo scrive nella
  tabella psp_migrations: la base sa da sé a che punto è.

  Accanto ai file SQL ci sono le migrazioni in Pascal: i passi compilati nel programma del sito
  (TPspMigrationStep) e i file .psp eseguiti dall'interprete (pspengine).

  Il lavoro lo fa la libreria migrationsdb (un progetto a sé, sopra basedb): qui restano la
  tabella psp_migrations, i passi registrati per nome della base, i file .psp e i messaggi in
  italiano, ricavati dalle parti dell'errore della libreria.

  Le idee vengono da openutils-dbmigration (script numerati applicati all'avvio, un interruttore
  per spegnerli, l'istruzione eseguita solo se una domanda dà zero); in più qui un errore ferma
  l'avvio invece di segnare la versione come fatta, e un file già applicato non si può cambiare.

  Un file può cominciare con un commento

      -- run-if-zero: select count(*) from pragma_table_info('prodotti') where name = 'peso_g'

  e allora le sue istruzioni si eseguono solo se la domanda dà 0 (la colonna non c'è ancora); in
  tutti e due i casi il file risulta applicato. Serve per le basi nate prima delle migrazioni. }
unit pspmigrate;

interface

uses
  SysUtils, StrUtils, Generics.Collections, basedb.target, basedb.connection, migrationsdb.script, migrationsdb.migrator,
  pspdb;

const
  PspMigrationsTable = 'psp_migrations';
  { l'estensione delle migrazioni scritte come pagine }
  PspMigrationPageExtension = '.psp';

type
  { Una migrazione scritta in Pascal e compilata nel programma del sito, per ciò che l'SQL da solo
    non sa fare (ricavare un valore con una funzione, leggere un file). Il programma la registra
    con PspAddMigrationStep prima di avviare il server; sta nella stessa numerazione dei file.
    Run lavora sulla connessione che riceve, dentro la transazione della migrazione: non la
    conferma e non la annulla; per fallire solleva un'eccezione, e di ciò che ha fatto non resta
    nulla. }
  TPspMigrationStep = class(TMigrationStep)
  end;

  { Chi sa eseguire una migrazione scritta come pagina (un file .psp nella cartella): il server
    ne dà uno al migratore, che da solo non ha l'interprete. RunFile lavora sulla connessione e
    nella transazione che riceve, come un passo compilato. }
  TPspMigrationRunner = class(TMigrationRunner)
  end;

  { Le migrazioni di una base del sito: il migratore della libreria, con la sua connessione. }
  TPspMigrator = class
  private
    FBase, FFolder: string;
    FConn: TDbConnection;
    FMigrator: TMigrator;
    function Need: TMigrator;
  public
    { Chi esegue i file .psp, da dare prima di Plan e di Apply; senza, un file .psp nella
      cartella fallisce quando tocca a lui. }
    ScriptRunner: TPspMigrationRunner;
    { Target è ciò che segue il nome in --db (file o indirizzo). Si collega subito. }
    constructor Create(const BaseName, Target, Folder: string);
    { I file della cartella, i passi compilati e le righe della tabella, messi insieme, in ordine
      di numero. CreateTable: crea la tabella se manca (per applicare); senza, una base che non
      l'ha risulta con tutto da applicare e non viene toccata (per dire lo stato). }
    function Plan(CreateTable: Boolean): TList<TMigration>;
    { Applica ciò che manca; in Log una riga per migrazione. Dà quante ne ha applicate. Un file
      cambiato dopo l'applicazione, un numero fuori ordine o un errore sollevano un'eccezione
      col messaggio in italiano: della migrazione fallita non resta nulla. }
    function Apply(Log: TList<String>): Int;
    procedure Close;
  end;

{ Registra un passo compilato fra le migrazioni della base Db, col suo numero e un nome che lo
  descrive (finisce nella tabella e nei messaggi). Un passo non ha impronta: se il suo codice
  cambia dopo l'applicazione nessuno se ne accorge, e non viene rieseguito. }
procedure PspAddMigrationStep(const Db: string; Version: Int; const Name: string; Step: TPspMigrationStep);
{ Toglie tutti i passi registrati (per i test). }
procedure PspClearMigrationSteps;

function PspMigrationStateText(State: TMigrationState): string;
{ L'errore della libreria, in italiano. }
function PspMigrationText(Problem: EMigration): string;

implementation

type
  { Al posto di chi esegue le pagine, quando non c'è. }
  TNoPageRunner = class(TMigrationRunner)
  public
    procedure RunFile(const FileName: string; Connection: TDbConnection); override;
  end;

var
  GStepDbs, GStepNames: TList<String>;
  GStepVersions: TList<Int>;
  GSteps: TList<TPspMigrationStep>;

procedure TNoPageRunner.RunFile(const FileName: string; Connection: TDbConnection);
begin
  raise Exception.Create('qui non c''è chi esegue le migrazioni scritte come pagine');
end;

procedure NeedStepLists;
begin
  if GSteps <> nil then
    Exit;
  GStepDbs := TList<String>.Create();
  GStepNames := TList<String>.Create();
  GStepVersions := TList<Int>.Create();
  GSteps := TList<TPspMigrationStep>.Create();
end;

procedure PspAddMigrationStep(const Db: string; Version: Int; const Name: string; Step: TPspMigrationStep);
var
  Index: Int;
begin
  NeedStepLists();
  if (Db = '') or (Name = '') or (Length(Name) > MigrationMaxName) or (Step = nil) then
    raise Exception.Create('PspAddMigrationStep: servono la base di dati, un nome (al più ' + IntToStr(MigrationMaxName)
      + ' caratteri) e il passo');
  if (Version < 1) or (Version > MigrationMaxVersion) then
    raise Exception.Create('PspAddMigrationStep: il numero va da 1 a ' + IntToStr(MigrationMaxVersion) + ', non ' + IntToStr(Version));
  for Index := 0 to GSteps.Count - 1 do
    if (GStepVersions[Index] = Version) and (LowerCase(GStepDbs[Index]) = LowerCase(Db)) then
      raise Exception.Create('PspAddMigrationStep: la base ' + Db + ' ha già un passo col numero ' + IntToStr(Version) + ': '
        + GStepNames[Index]);
  GStepDbs.Add(Db);
  GStepNames.Add(Name);
  GStepVersions.Add(Version);
  GSteps.Add(Step);
end;

procedure PspClearMigrationSteps;
begin
  GSteps := nil;
  NeedStepLists();
end;

function PspMigrationStateText(State: TMigrationState): string;
begin
  case State of
    msPending: Result := 'da applicare';
    msApplied: Result := 'applicata';
    msChanged: Result := 'applicata, ma il file è cambiato';
    msNoFile: Result := 'applicata, il file non c''è più';
  else
    Result := 'fuori ordine';
  end;
end;

function PspMigrationText(Problem: EMigration): string;
var
  Where, After: string;
begin
  case Problem.Place of
    mpCondition: Where := ', ' + MigrationRunIfZero;
    mpStatement: Where := ', riga ' + IntToStr(Problem.Line);
    mpCode: Where := ', nel codice';
    mpRecording: Where := ', nel registrarla';
  else
    Where := '';
  end;
  case Problem.Aftermath of
    maNothingLeft: After := ' (di questa migrazione non è rimasto nulla)';
    maMayBeLeft: After := ' (ciò che aveva già scritto può essere rimasto)';
    maMysqlSchemaStays: After := ' (su MySQL le istruzioni che cambiano lo schema, se già eseguite, restano)';
  else
    After := '';
  end;
  case Problem.Fault of
    mfFolderUnreadable: Result := 'migrazioni di ' + Problem.Database + ': la cartella non si legge: ' + Problem.Detail;
    mfBadFileName: Result := 'migrazioni di ' + Problem.Database + ': ' + Problem.Name
      + ': il nome di una migrazione comincia col suo numero (001_descrizione.sql)';
    mfDuplicateNumber: Result := 'migrazioni di ' + Problem.Database + ': due file col numero ' + IntToStr(Problem.Version) + ': '
      + Problem.Other + ' e ' + Problem.Name;
    mfFileAndStep: Result := 'migrazioni di ' + Problem.Database + ': il numero ' + IntToStr(Problem.Version) + ' è sia del file '
      + Problem.Name + ' sia del passo compilato ' + Problem.Other;
    mfChanged: Result := 'la migrazione ' + Problem.Name + ' è già applicata alla base ' + Problem.Database
      + ' ma il file è cambiato: una migrazione applicata non si tocca, se ne aggiunge una nuova';
    mfOutOfOrder: Result := 'la migrazione ' + Problem.Name + ' ha un numero più basso di una già applicata alla base '
      + Problem.Database + ': le migrazioni nuove vanno in coda';
    mfChangedWhileApplying: Result := 'migrazione ' + Problem.Name + ' (base ' + Problem.Database
      + '): il file è cambiato mentre lo si applicava';
    mfFailed: Result := 'migrazione ' + Problem.Name + ' (base ' + Problem.Database + ')' + Where + ': '
      + PspDbText(Problem.Detail) + After;
    mfDatabase: Result := 'migrazioni di ' + Problem.Database + ': ' + PspDbText(Problem.Detail);
  else
    Result := 'migrazioni di ' + Problem.Database + ': ' + Problem.Detail;
  end;
end;

constructor TPspMigrator.Create(const BaseName, Target, Folder: string);
begin
  FBase := BaseName;
  FFolder := Folder;
  try
    { nessun tempo massimo per istruzione: una migrazione può essere lunga }
    FConn := TDbConnection.Create(BaseName, PspParseDbTarget(BaseName, Target), 0, PspDbBusyTimeoutMs);
  except
    on E: Exception do
      raise Exception.Create('migrazioni di ' + BaseName + ': ' + PspDbText(E.Message));
  end;
end;

procedure TPspMigrator.Close;
begin
  if FConn <> nil then
    FConn.Close();
end;

{ Il migratore della libreria, fatto la prima volta che serve: con la tabella di PSP, i passi
  compilati di questa base e chi esegue le pagine. }
function TPspMigrator.Need: TMigrator;
var
  Index: Int;
begin
  if FMigrator = nil then
  begin
    FMigrator := TMigrator.Create(FConn, FFolder, PspMigrationsTable);
    if ScriptRunner <> nil then
      FMigrator.AddRunner(PspMigrationPageExtension, ScriptRunner)
    else
      FMigrator.AddRunner(PspMigrationPageExtension, TNoPageRunner.Create());
    NeedStepLists();
    for Index := 0 to GSteps.Count - 1 do
      if LowerCase(GStepDbs[Index]) = LowerCase(FBase) then
        FMigrator.AddStep(GStepVersions[Index], GStepNames[Index], GSteps[Index]);
  end;
  Result := FMigrator;
end;

function TPspMigrator.Plan(CreateTable: Boolean): TList<TMigration>;
begin
  try
    Result := Need().Plan(CreateTable);
  except
    on E: EMigration do
      raise Exception.Create(PspMigrationText(E));
  end;
end;

function TPspMigrator.Apply(Log: TList<String>): Int;
var
  Applied: TList<TMigration>;
  Problem: string;
  Index: Int;
begin
  Result := 0;
  Problem := '';
  Applied := TList<TMigration>.Create();
  try
    Result := Need().Apply(Applied);
  except
    on E: EMigration do
      Problem := PspMigrationText(E);
  end;
  { anche se una ha fallito, quelle applicate prima di lei si dicono }
  for Index := 0 to Applied.Count - 1 do
    if Applied[Index].Skipped then
      Log.Add(FBase + ': ' + Applied[Index].Name + ' registrata senza eseguirla (' + MigrationRunIfZero + ' non serve)')
    else
      Log.Add(FBase + ': ' + Applied[Index].Name + ' applicata');
  if Problem <> '' then
    raise Exception.Create(Problem);
end;

end.
