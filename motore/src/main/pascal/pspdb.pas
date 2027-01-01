{ I dati per le pagine: l'oggetto DB e le istruzioni di DB.Query, sopra SQLite.

  Fa ciò che nella versione per Free Pascal fa src/pspdb.pas, con le stesse regole e gli stessi
  messaggi dove la pagina li vede; là sotto c'è SQLdb, qui la libreria basedb (connessioni,
  istruzioni, connessioni tenute da parte, i tre motori): questa unità ci mette ciò che è delle pagine. Di SQLdb si copia anche il
  modo di scegliere il tipo di una colonna, perché decide che cosa leggono Field, FieldInt e
  FieldFloat: conta il tipo dichiarato nella tabella (INT…, REAL, BOOLEAN, DATE…), e solo per
  le colonne senza tipo, come le espressioni, il valore della prima riga.

  Una connessione si apre alla prima istruzione della pagina; alla fine quelle di SQLite si
  chiudono, quelle ai server tornano fra le tenute da parte. }
unit pspdb;

interface

uses
  SysUtils, StrUtils, Generics.Collections, DateUtils, pspscript, pspformat, pspdate, basedb.values, basedb.driver, basedb.target,
  basedb.postgres, basedb.mysql, basedb.connection, psplock;

const
  PspMaxOpenStatements = 32;
  { quanto aspetta chi trova la base occupata da un'altra richiesta }
  PspDbBusyTimeoutMs = 2000;
  { il tempo di un'istruzione; su SQLite contato dal primo uso della base nella pagina }
  PspDefaultStatementTimeoutMs = 5000;
  { quante istruzioni preparate una connessione tiene da parte fra una pagina e l'altra (--statement-cache) }
  PspDefaultStatementCache = 64;
  PspMaxStatementCache = 4096;
  { una connessione a un server tenuta da parte: oltre questo tempo si chiude, e dopo
    PspDbIdleProbeMs si prova con un «select 1» prima di ridarla a una pagina }
  PspDbIdleMaxMs = 30000;
  PspDbIdleProbeMs = 3000;

type
  { Le basi che le pagine possono usare: nome → file o indirizzo. Si riempie all'avvio e poi si
    legge soltanto; in più ha le connessioni ai server tenute da parte fra una pagina e l'altra
    (Pool: il TDbPool di basedb). }
  TPspDbRegistry = class
  private
    FNames: TList<String>;
    FPaths: TList<String>;
    FPool: TDbPool;
    { per base, quante connessioni le pagine stanno usando ora }
    FInUse: TList<Int>;
    FUseLock: TPspLock;
  public
    StatementTimeoutMs: Int;
    { Quante istruzioni chiuse ogni connessione tiene preparate, per testo (0: nessuna): la pagina
      successiva che prepara lo stesso testo non lo fa preparare di nuovo alla base. Vale dove la
      libreria sa riportare a zero un'istruzione (SQLite). }
    StatementCache: Int;
    constructor Create;
    function IdleCount: Int;
    { Un nome non valido, già usato, o un indirizzo che non è un file sono eccezioni. }
    procedure Add(const Name, Path: string);
    function Find(const Name: string; out Path: string): Boolean;
    function Count: Int;
    { Il nome dell'Index-esima base, da 0, nell'ordine in cui sono state aggiunte. }
    function NameAt(Index: Int): string;
    { Una pagina ha preso (1) o lasciato (-1) una connessione alla base di quel nome. }
    procedure CountUse(const Name: string; Change: Int);
    { Quante connessioni all'Index-esima base sono in uso ora. }
    function InUse(Index: Int): Int;
    property Pool: TDbPool read FPool;
  end;

  { Come SQLdb classifica una colonna. }
  TPspFieldKind = (fkInteger, fkLargeInt, fkFloat, fkBoolean, fkDateTime, fkDate, fkTime, fkText);

  TPspDbSession = class;

  { Ciò che uno strato sopra attacca a una sessione dei dati per la sua durata (psporm: gli oggetti
    che segue), e che la sessione avvisa quando una transazione si chiude. }
  TPspDbAttachment = class
  public
    { Prima che la transazione su Conn sia confermata: è il momento di scrivere ciò che manca. Un
      errore qui ferma la conferma. }
    procedure BeforeCommit(Db: TPspDbSession; const Conn: string); virtual;
    { Dopo che la transazione su Conn è stata annullata. }
    procedure AfterRollback(const Conn: string); virtual;
    { Che cosa resterebbe non scritto se la sessione finisse adesso; '' se nulla. }
    function Unwritten: string; virtual;
  end;

  { Un errore che viene dalla base (SQL sbagliato, vincolo violato, base irraggiungibile), non
    dall'uso sbagliato di DB: i DAO lo distinguono dagli errori del sito (pspdao). }
  EPspDbError = class(Exception);

  { Un'istruzione di una pagina sopra il TDbStatement di basedb: ci aggiunge le regole delle pagine
    (niente apici, errore di SQL quando si esegue, tipi e formati di SQLdb). }
  TPspDbStatement = class
  private
    [Unretained] FSession: TPspDbSession;
    FConn: TDbConnection;
    FSql: string;
    FStatement: TDbStatement;
    { un errore di SQL si scopre preparando, ma la pagina lo riceve quando esegue, come con SQLdb }
    FPrepareError: string;
    FPrepared, FOpened, FAtEnd: Boolean;
    { la riga dopo quella corrente è già stata chiesta: se c'è (FAhead), e se chiederla ha dato un
      errore (FAheadProblem), che esce quando la pagina ci arriva }
    FAhead: Boolean;
    FAheadProblem: string;
    FNames: TList<String>;
    { gli stessi nomi in minuscolo, fatti una volta: ColumnOf li confronta a ogni lettura }
    FLowerNames: TList<String>;
    { il posto di ogni colonna per il suo nome com'è scritto nella base (la prima, se due hanno lo stesso) }
    FColumnByName: TDictionary<string, Int>;
    FKinds: TList<TPspFieldKind>;
    { la riga corrente; dopo l'ultima restano i suoi valori }
    FNulls: TList<Boolean>;
    FTexts: TList<String>;
    FIntegers: TList<Int64>;
    FFloats: TList<Float64>;
    { per una colonna di data o ora: il valore come lo scrive basedb coi tipi di Blaise
      («2026-12-19», «18:05:00», «2026-12-19 18:05:00»), vuoto se non è una data }
    FMoments: TList<String>;
    procedure NeedQuery;
    procedure NeedOpen;
    procedure CloseQuery;
    procedure RaisePrepareError;
    procedure DescribeColumns(HasRow: Boolean);
    procedure LoadRow;
    procedure StepAhead;
    function ColumnOf(const Name: string): Int;
  public
    constructor Create;
    procedure Prepare(const Conn, Sql: string);
    procedure Param(const Name: string; const Value: TPspValue);
    procedure ParamNull(const Name: string);
    { Esegue un'istruzione che non restituisce righe; restituisce le righe toccate. }
    function Execute: Int;
    { Le righe di una select: la prima chiamata la esegue. }
    function EOF: Boolean;
    procedure Next;
    function Field(const Name: string): string;
    function FieldIsNull(const Name: string): Boolean;
    { Per chi conserva oggetti (psporm): una colonna intera tutta intera, senza passare da un testo
      né dai 32 bit di FieldInt. 0: è nulla; 1: Value è il numero; 2: non è una colonna di interi. }
    function ReadWhole(const Name: string; out Value: Int64): Int;
    function FieldInt(const Name: string): Int64;
    function FieldFloat(const Name: string): Float64;
    { Una colonna di data, ora o data e ora, oppure un testo ISO, coi tipi di Blaise. WantTime: serve
      l'ora (DB.FieldTime) e la data può mancare; altrimenti serve la data e l'ora, se manca, è
      mezzanotte. What è il nome visto dalla pagina (DB.FieldDate), per i messaggi. Un nullo è un
      errore: si chiede prima FieldIsNull. }
    function FieldMoment(const Name, What: string; WantTime: Boolean): TDateTime;
    { Un punto nel tempo: data e ora della colonna prese come ora universale (un timestamptz di
      PostgreSQL lo è; una colonna senza fuso è ciò che vi è stato scritto). }
    function FieldInstant(const Name, What: string): TInstant;
    function FieldCount: Int;
    { Da 1, come gli altri indici visti dalle pagine. }
    function FieldName(Index: Int): string;
    procedure Close;
    function IsOpen: Boolean;
  end;

  { La connessione di una base messa da parte con la sua transazione aperta (TPspDbSession.Suspend),
    e ciò che la sessione teneva per lei. }
  TPspDbSuspended = class
  public
    Name: string;
    Connection: TDbConnection;
    Attachment: TPspDbAttachment;
    RollbackOnly: Boolean;
  end;

  { I dati di una pagina: l'istruzione di DB.Prepare, quelle di DB.Query, le connessioni. }
  TPspDbSession = class
  private
    { le connessioni messe da parte e non ancora riprese }
    FSuspended: TList<TPspDbSuspended>;
    FRegistry: TPspDbRegistry;
    FConns: TList<TDbConnection>;
    FMain: TPspDbStatement;
    FExtra: TList<TPspDbStatement>;
    { le basi la cui transazione aperta non si può più confermare (MarkRollbackOnly) }
    FRollbackOnly: TList<String>;
    { le connessioni su cui questa pagina ha eseguito una scrittura: LastId vale solo per quelle
      (una connessione ripresa ricorda l'identificativo di una pagina di prima) }
    FWritten: TList<TDbConnection>;
    procedure NoteWrite(Conn: TDbConnection);
    procedure ForgetRollbackOnly(const Conn: string);
    { la connessione di una migrazione, prestata dal server: non è di questa sessione }
    FLent: TDbConnection;
    function NeedConn(const Name: string): TDbConnection;
    procedure RefuseLent(Target: TDbConnection; const What: string);
    procedure CloseAllOn(Conn: TDbConnection);
  public
    { Ciò che uno strato sopra vuole tenere quanto dura la sessione, cioè una richiesta o un giro
      di un lavoro (psporm ci mette gli oggetti che segue). Finish lo lascia andare. }
    Attachment: TPspDbAttachment;
    constructor Create(Registry: TPspDbRegistry);
    { Per le migrazioni scritte in Pascal: la base di quel nome si usa attraverso questa
      connessione, che ha già la sua transazione aperta. La sessione non la chiude, e la pagina
      non può aprire, confermare o annullare transazioni su di lei. }
    procedure Lend(Connection: TDbConnection);
    { La connessione di questa pagina alla base di quel nome, per una libreria che lavora sulle
      connessioni di basedb (i depositi di authdb): resta della sessione, che la chiude a fine
      pagina; chi la riceve non la chiude e non ne tocca la transazione. }
    function Connection(const Name: string): TDbConnection;
    { A fine pagina: chiude le istruzioni, annulla le transazioni rimaste aperte, chiude le
      connessioni. Dopo, la sessione non si usa più. }
    procedure Finish;
    property Main: TPspDbStatement read FMain;
    { L'istruzione principale, come DB.Prepare, DB.Param… nelle pagine: per i DAO. }
    procedure Prepare(const Conn, Sql: string);
    procedure ParamText(const Name, Value: string);
    procedure ParamInteger(const Name: string; Value: Int64);
    procedure ParamFloat(const Name: string; Value: Float64);
    procedure ParamBoolean(const Name: string; Value: Boolean);
    { Le date di Blaise (DateUtils): alla base va il testo ISO, «2026-12-19 18:05:00» per un momento. }
    procedure ParamDate(const Name: string; const Value: TDate);
    procedure ParamTime(const Name: string; const Value: TTime);
    procedure ParamDateTime(const Name: string; const Value: TDateTime);
    procedure ParamInstant(const Name: string; const Value: TInstant);
    procedure ParamNull(const Name: string);
    function Execute: Int;
    function EOF: Boolean;
    procedure Next;
    function Field(const Name: string): string;
    function FieldIsNull(const Name: string): Boolean;
    { Per chi conserva oggetti (psporm): una colonna intera tutta intera, senza passare da un testo
      né dai 32 bit di FieldInt. 0: è nulla; 1: Value è il numero; 2: non è una colonna di interi. }
    function ReadWhole(const Name: string; out Value: Int64): Int;
    function FieldInt(const Name: string): Int64;
    function FieldFloat(const Name: string): Float64;
    function FieldDate(const Name: string): TDate;
    function FieldTime(const Name: string): TTime;
    function FieldDateTime(const Name: string): TDateTime;
    function FieldInstant(const Name: string): TInstant;
    function FieldCount: Int;
    function FieldName(Index: Int): string;
    { Un'altra istruzione, indipendente da quella principale: al più PspMaxOpenStatements
      aperte insieme. Un oggetto chiuso con Close viene riusato. }
    function Query(const Conn, Sql: string): TPspDbStatement;
    { L'identificativo generato dall'ultimo insert fatto dalla pagina su questa base. }
    function LastId(const Conn: string): Int64;
    procedure BeginTransaction(const Conn: string);
    { Una transazione di sola lettura: fino a Commit o Rollback Execute rifiuta ogni scrittura, e
      la rifiuta anche la base (una transazione READ ONLY; su SQLite PRAGMA query_only). }
    procedure BeginReadOnly(const Conn: string);
    { Vero se la transazione aperta su quella base è di sola lettura. }
    function ReadOnly(const Conn: string): Boolean;
    { Vero se su quella base c'è una transazione aperta. }
    function InTransaction(const Conn: string): Boolean;
    procedure Commit(const Conn: string);
    procedure Rollback(const Conn: string);
    { La transazione aperta su quella base non si conferma più: Commit la rifiuta, resta solo
      Rollback (un lavoro annidato è fallito: ciò che ha scritto a metà non deve restare). }
    procedure MarkRollbackOnly(const Conn: string);
    function RollbackOnly(const Conn: string): Boolean;
    { Il nome dell'unica base configurata; '' se non ce n'è nessuna o ce n'è più d'una. }
    function OnlyDatabase: string;
    { Mette da parte la connessione di Conn con la sua transazione aperta: fino a Resume chi chiede
      quella base lavora su un'altra connessione, senza transazione finché non ne apre una, e chi
      segue gli oggetti (Attachment) ricomincia da zero. Serve a una transazione indipendente da
      quella in corso (in Spring: REQUIRES_NEW). Le due connessioni sono due clienti della base:
      si aspettano a vicenda come farebbero due richieste. Una base SQLite in memoria non può. }
    function Suspend(const Conn: string): TPspDbSuspended;
    { Riprende la connessione messa da parte; quella usata nel frattempo torna al deposito (una
      transazione rimasta aperta lì si annulla). }
    procedure Resume(Held: TPspDbSuspended);
  end;

{ Nome di una base di dati: lettere, cifre, trattino basso; al più 32. }
function PspValidDbName(const Name: string): Boolean;
{ Vero per postgres://… e mysql://…: indirizzi di un server, non file. }
function PspDbIsUrl(const Target: string): Boolean;
{ Prova che la base di quel nome risponde, con una connessione e un'istruzione che legge: '' se
  risponde, altrimenti il motivo. Per lo stato di salute (pspstatus). }
function PspDbProbe(Registry: TPspDbRegistry; const Name: string): string;
{ Legge la destinazione di una base: un indirizzo postgres:// (o postgresql://), mysql:// (o
  mariadb://), altrimenti il file di SQLite. Senza parola d'ordine nell'indirizzo la prende da
  PSP_DB_<NOME>_PASSWORD. Un indirizzo sbagliato è un'eccezione che non riporta la parola. }
function PspParseDbTarget(const Name, Target: string): TDbTarget;
{ Il driver che serve la destinazione di una base: 'sqlite', 'postgres' o 'mysql' (che vale anche
  per MariaDB, comunque sia scritto l'indirizzo). }
function PspDbDriver(const Name, Target: string): string;
{ Vero se Driver è uno di quei nomi, scritto in minuscolo. }
function PspValidDbDriver(const Driver: string): Boolean;
{ Il tipo che SQLdb dà a una colonna dichiarata così; Known è falso se non lo riconosce (allora
  conta il valore della prima riga). }
function PspFieldKindOf(const DeclaredType: string; out Known: Boolean): TPspFieldKind;
{ I nomi dei parametri :nome di un'istruzione, in minuscolo. }
function PspSqlParamNames(const Sql: string): TList<String>;
{ Un testo 'AAAA-MM-GG', 'AAAA-MM-GG hh:mm[:ss]' o 'hh:mm[:ss]' come data delle pagine (giorni dal
  30 dicembre 1899); falso se non è scritto così. }
function PspParseIsoMoment(const Text: string; out Moment: Float64): Boolean;
{ Il messaggio di un errore di basedb o di migrationsdb (in inglese) come lo vedono le pagine e come lo scrive la versione
  per Free Pascal: «… (stato SQL 23505)», «… (errore MySQL 1062)», e i pochi testi fissi dei driver. }
function PspDbText(const Message: string): string;
{ Lo stato SQL (cinque caratteri) e il numero dell'errore di MySQL dentro un messaggio visto dalle pagine;
  '' e 0 se non ci sono. }
function PspDbSqlState(const Message: string): string;
function PspDbMysqlCode(const Message: string): Int;

implementation

const
  Apostrophe = 39;
  PageStateMarker = ' (stato SQL ';
  PageCodeMarker = ' (errore MySQL ';

function PspDbText(const Message: string): string;
begin
  if Message = 'connection closed' then
    Exit('connessione chiusa');
  if Message = 'no generated identifier' then
    Exit('nessun identificativo');
  if Message = 'empty statement' then
    Exit('istruzione vuota');
  if Message = 'out of memory while opening the connection' then
    Exit('memoria esaurita aprendo la connessione');
  if Message = 'a text for PostgreSQL cannot contain a zero byte' then
    Exit('un testo per PostgreSQL non può contenere un byte zero');
  { i testi fissi della libreria migrationsdb }
  if Message = 'the query returns no rows' then
    Exit('la domanda non dà righe');
  if Message = 'the step closed the transaction: Commit and Rollback are not its own' then
    Exit('il passo ha chiuso la transazione: Commit e Rollback non sono suoi');
  if Message = 'the runner closed the transaction: Commit and Rollback are not its own' then
    Exit('la pagina ha chiuso la transazione: Commit e Rollback non sono suoi');
  if Message = 'the step does not override Run' then
    Exit('il passo non ridefinisce Run');
  Result := ReplaceAll(ReplaceAll(Message, PgStateMarker, PageStateMarker), MysqlCodeMarker, PageCodeMarker);
end;

function PspDbSqlState(const Message: string): string;
begin
  Result := PgSqlState(ReplaceAll(Message, PageStateMarker, PgStateMarker));
end;

function PspDbMysqlCode(const Message: string): Int;
begin
  Result := MysqlErrorCode(ReplaceAll(Message, PageCodeMarker, MysqlCodeMarker));
end;

function IntegerToFloat(Number: Int64): Float64;
begin
  Result := Number;
end;

function PspValidDbName(const Name: string): Boolean;
var
  Position, Code: Int;
begin
  Result := (Name <> '') and (Length(Name) <= 32);
  if not Result then
    Exit;
  for Position := 0 to Length(Name) - 1 do
  begin
    Code := Name[Position];
    if not (((Code >= 65) and (Code <= 90)) or ((Code >= 97) and (Code <= 122))
      or ((Code >= 48) and (Code <= 57)) or (Code = 95)) then
      Exit(False);
  end;
end;

function PspDbIsUrl(const Target: string): Boolean;
begin
  Result := DbIsUrl(Target);
end;

function PspParseDbTarget(const Name, Target: string): TDbTarget;
var
  Reason: string;
begin
  try
    Result := DbParseTarget(Name, Target);
  except
    { i messaggi della libreria sono in inglese: qui quelli di sempre, uguali alla versione per Free Pascal }
    on E: EDbAddress do
    begin
      case E.Problem of
        apMissingUser: Reason := 'manca utente@host';
        apMissingDatabase: Reason := 'manca il nome della base dopo host/';
        apUnknownOption: Reason := 'opzione non riconosciuta "' + E.Detail
          + '" (ammesse socket=/percorso, tls=require, tls=verify, ca=/file)';
        apInvalidPath: Reason := 'percorso non valido';
        apVerifyNeedsCa: Reason := 'tls=verify vuole anche ca=/file con il certificato dell''autorità';
        apCaNeedsVerify: Reason := 'ca= serve solo con tls=verify';
        apInvalidPort: Reason := 'porta non valida';
      else
        Reason := 'atteso tipo://utente:parola@host:porta/base';
      end;
      raise Exception.Create('indirizzo della base ' + Name + ': ' + Reason);
    end;
  end;
  if (Result.Kind <> dkSqlite) and not Result.PasswordGiven then
    Result.Password := DbEnvironment('PSP_DB_' + UpperCase(Name) + '_PASSWORD');
end;

function PspDbDriver(const Name, Target: string): string;
begin
  case PspParseDbTarget(Name, Target).Kind of
    dkPostgres: Result := 'postgres';
    dkMysql: Result := 'mysql';
  else
    Result := 'sqlite';
  end;
end;

function PspValidDbDriver(const Driver: string): Boolean;
begin
  Result := (Driver = 'sqlite') or (Driver = 'postgres') or (Driver = 'mysql');
end;

function PspSqlParamNames(const Sql: string): TList<String>;
begin
  Result := DbParamNames(Sql);
end;

function PspParseIsoMoment(const Text: string; out Moment: Float64): Boolean;
begin
  Result := DbParseIsoMoment(Text, Moment);
end;

{ L'elenco di SQLdb (sqlite3conn.pp, FieldMap), nello stesso ordine: vale il primo nome con cui
  il tipo dichiarato comincia. Ciò che là è testo, memo o binario qui è fkText. }
function PspFieldKindOf(const DeclaredType: string; out Known: Boolean): TPspFieldKind;
var
  Upper, Inside: string;
  Open, Close, Comma, Precision, Scale: Int;
begin
  Known := True;
  Result := fkText;
  Upper := UpperCase(DeclaredType);
  if StartsStr('INT', Upper) then
    Exit(fkInteger);
  if StartsStr('LARGEINT', Upper) or StartsStr('BIGINT', Upper) then
    Exit(fkLargeInt);
  if StartsStr('SMALLINT', Upper) or StartsStr('TINYINT', Upper) or StartsStr('WORD', Upper) then
    Exit(fkInteger);
  if StartsStr('BOOLEAN', Upper) then
    Exit(fkBoolean);
  if StartsStr('REAL', Upper) or StartsStr('FLOAT', Upper) or StartsStr('DOUBLE', Upper) then
    Exit(fkFloat);
  if StartsStr('TIMESTAMP', Upper) or StartsStr('DATETIME', Upper) then
    Exit(fkDateTime);
  if StartsStr('DATE', Upper) then
    Exit(fkDate);
  if StartsStr('TIME', Upper) then
    Exit(fkTime);
  if StartsStr('CURRENCY', Upper) or StartsStr('MONEY', Upper) then
    Exit(fkFloat);
  if StartsStr('VARCHAR', Upper) or StartsStr('CHAR', Upper) then
    Exit(fkText);
  if StartsStr('NUMERIC', Upper) or StartsStr('DECIMAL', Upper) then
  begin
    { senza cifre dopo la virgola, e fino a 18 cifre, per SQLdb è un intero grande }
    Precision := 18;
    Scale := 0;
    Open := Pos('(', Upper);
    Close := Pos(')', Upper);
    if (Open >= 0) and (Close > Open) then
    begin
      Inside := Copy(Upper, Open + 1, Close - Open - 1);
      Comma := Pos(',', Inside);
      if Comma < 0 then
        Precision := StrToIntDef(Trim(Inside), Precision)
      else
      begin
        Precision := StrToIntDef(Trim(Copy(Inside, 0, Comma)), Precision);
        Scale := StrToIntDef(Trim(Copy(Inside, Comma + 1, Length(Inside) - Comma - 1)), Scale);
      end;
    end;
    if (Precision <= 18) and (Scale = 0) then
      Exit(fkLargeInt);
    Exit(fkFloat);
  end;
  if StartsStr('TEXT', Upper) or StartsStr('CLOB', Upper) or StartsStr('BLOB', Upper) or StartsStr('NCHAR', Upper)
    or StartsStr('NVARCHAR', Upper) or StartsStr('NCLOB', Upper) or StartsStr('VARBINARY', Upper)
    or StartsStr('BINARY', Upper) then
    Exit(fkText);
  Known := False;
end;

{ Un intero a 64 bit ridotto a 32, come quando Free Pascal lo assegna a un Integer. }
function WrapTo32(Number: Int64): Int64;
begin
  Result := Number and $FFFFFFFF;
  if Result >= $80000000 then
    Result := Result - $100000000;
end;

{ ---------- TPspDbRegistry ---------- }

constructor TPspDbRegistry.Create;
begin
  inherited Create();
  FNames := TList<String>.Create();
  FPaths := TList<String>.Create();
  FInUse := TList<Int>.Create();
  FUseLock := TPspLock.Create();
  FPool := TDbPool.Create();
  FPool.MaxIdle := 8;
  { anche le connessioni di SQLite restano fra una richiesta e l'altra: non per il costo di aprire
    un file, ma perché ciò che una connessione tiene (le pagine lette, le istruzioni preparate)
    non si rifaccia a ogni pagina }
  FPool.KeepSqlite := True;
  FPool.IdleMaxMs := PspDbIdleMaxMs;
  FPool.IdleProbeMs := PspDbIdleProbeMs;
  StatementTimeoutMs := PspDefaultStatementTimeoutMs;
  StatementCache := PspDefaultStatementCache;
end;

function TPspDbRegistry.IdleCount: Int;
begin
  Result := FPool.IdleCount();
end;

procedure TPspDbRegistry.Add(const Name, Path: string);
var
  Existing: string;
begin
  if not PspValidDbName(Name) then
    raise Exception.Create('nome di base di dati non valido: ' + Name);
  if Find(Name, Existing) then
    raise Exception.Create('base di dati definita due volte: ' + Name);
  { un indirizzo sbagliato o una libreria client che manca fermano l'avvio, non la prima
    pagina che usa la base }
  if PspDbIsUrl(Path) then
    try
      DbLoadDriver(PspParseDbTarget(Name, Path).Kind);
    except
      on E: EDbLibrary do
      begin
        if E.MissingFunction <> '' then
          raise Exception.Create('DB: la libreria client di ' + E.Product + ' (' + E.LibraryName
            + ') non ha la funzione ' + E.MissingFunction);
        raise Exception.Create('DB: la libreria client di ' + E.Product + ' (' + E.LibraryName
          + ') non si carica: va installata (' + E.Packages + ')');
      end;
    end;
  if Path = '' then
    raise Exception.Create('base di dati ' + Name + ': manca il file');
  FNames.Add(LowerCase(Name));
  FPaths.Add(Path);
  FInUse.Add(0);
end;

function TPspDbRegistry.Find(const Name: string; out Path: string): Boolean;
var
  Index: Int;
  Wanted: string;
begin
  Path := '';
  Wanted := LowerCase(Name);
  for Index := 0 to FNames.Count - 1 do
    if FNames[Index] = Wanted then
    begin
      Path := FPaths[Index];
      Exit(True);
    end;
  Result := False;
end;

function TPspDbRegistry.Count: Int;
begin
  Result := FNames.Count;
end;

function TPspDbRegistry.NameAt(Index: Int): string;
begin
  Result := FNames[Index];
end;

procedure TPspDbRegistry.CountUse(const Name: string; Change: Int);
var
  Index: Int;
begin
  Index := FNames.IndexOf(LowerCase(Name));
  if Index < 0 then
    Exit;
  FUseLock.Lock();
  FInUse[Index] := FInUse[Index] + Change;
  FUseLock.Unlock();
end;

function TPspDbRegistry.InUse(Index: Int): Int;
begin
  FUseLock.Lock();
  Result := FInUse[Index];
  FUseLock.Unlock();
end;

function PspDbProbe(Registry: TPspDbRegistry; const Name: string): string;
var
  Session: TPspDbSession;
  Path, Sql: string;
  AtEnd: Boolean;
begin
  Result := '';
  if not Registry.Find(Name, Path) then
    Exit('base di dati non definita');
  { su SQLite «select 1» non tocca il file: si legge il catalogo, che lo apre davvero }
  Sql := 'select 1';
  if not PspDbIsUrl(Path) then
    Sql := 'select count(*) from sqlite_master';
  Session := TPspDbSession.Create(Registry);
  try
    try
      Session.Prepare(Name, Sql);
      AtEnd := Session.EOF();
      if AtEnd then
        Result := 'nessuna risposta';
    except
      on E: Exception do
      begin
        Result := PspDbText(E.Message);
        if Result = '' then
          Result := 'errore';
      end;
    end;
  finally
    Session.Finish();
  end;
end;

{ ---------- TPspDbStatement ---------- }

constructor TPspDbStatement.Create;
begin
  inherited Create();
  FSession := nil;
  FConn := nil;
  FStatement := nil;
  FPrepared := False;
  FOpened := False;
  FAtEnd := False;
  FNames := TList<String>.Create();
  FLowerNames := TList<String>.Create();
  FColumnByName := TDictionary<string, Int>.Create();
  FKinds := TList<TPspFieldKind>.Create();
  FNulls := TList<Boolean>.Create();
  FTexts := TList<String>.Create();
  FIntegers := TList<Int64>.Create();
  FFloats := TList<Float64>.Create();
  FMoments := TList<String>.Create();
end;

function TPspDbStatement.IsOpen: Boolean;
begin
  Result := FPrepared;
end;

procedure TPspDbStatement.CloseQuery;
begin
  if FStatement <> nil then
  begin
    FStatement.Close();
    FStatement := nil;
  end;
  FConn := nil;
  FSql := '';
  FPrepareError := '';
  FPrepared := False;
  FOpened := False;
  FAtEnd := False;
  FNames.Clear();
  FLowerNames.Clear();
  FColumnByName.Clear();
  FKinds.Clear();
  FNulls.Clear();
  FTexts.Clear();
  FIntegers.Clear();
  FFloats.Clear();
end;

procedure TPspDbStatement.Close;
begin
  CloseQuery();
end;

procedure TPspDbStatement.Prepare(const Conn, Sql: string);
var
  Position: Int;
begin
  for Position := 0 to Length(Sql) - 1 do
    if Sql[Position] = Apostrophe then
      raise Exception.Create('DB: l''istruzione contiene un apice: i valori vanno passati con :nome e DB.Param');
  if Trim(Sql) = '' then
    raise Exception.Create('DB: istruzione vuota');
  CloseQuery();
  FConn := FSession.NeedConn(Conn);
  FSql := Sql;
  FPrepared := True;
  try
    FStatement := FConn.Prepare(Sql);
  except
    on E: Exception do
    begin
      FStatement := nil;
      FPrepareError := PspDbText(E.Message);
    end;
  end;
end;

procedure TPspDbStatement.NeedQuery;
begin
  if not FPrepared then
    raise Exception.Create('DB: nessuna istruzione preparata (manca DB.Prepare)');
end;

procedure TPspDbStatement.RaisePrepareError;
var
  Problem: string;
begin
  if FStatement <> nil then
    Exit;
  Problem := FPrepareError;
  raise EPspDbError.Create('DB: ' + Problem);
end;

procedure TPspDbStatement.Param(const Name: string; const Value: TPspValue);
var
  Names: TList<String>;
  Index: Int;
  Found: Boolean;
  Wanted: string;
  Day: TDate;
begin
  NeedQuery();
  if FOpened then
    raise Exception.Create('DB.Param: l''istruzione è già stata eseguita');
  Wanted := LowerCase(Name);
  Found := False;
  if FStatement <> nil then
    Found := FStatement.HasParam(Name)
  else
  begin
    { l'istruzione non si è lasciata preparare: i nomi si cercano nel testo, solo qui (cercarli a
      ogni parametro di ogni istruzione valeva il 7% di una pagina: profilo del 2026-12-28) }
    Names := PspSqlParamNames(FSql);
    for Index := 0 to Names.Count - 1 do
      if Names[Index] = Wanted then
        Found := True;
  end;
  if not Found then
    raise Exception.Create('DB.Param: l''istruzione non ha un parametro :' + Name);
  { un'istruzione sbagliata darà il suo errore quando la si esegue }
  if FStatement = nil then
    Exit;
  { le date di Blaise: basedb le dà a PostgreSQL col loro tipo, alle altre come testo ISO. La data
    zero (0000-00-00: un campo di data lasciato vuoto, una proprietà mai assegnata) parte come NULL:
    è ciò che torna leggendo un NULL, e l'anno 0 un server lo rifiuta o lo tiene come testo }
  if PspIsDateValue(Value) then
  begin
    Day := PspToDate(Value, 'DB.Param');
    if (Day.Year = 0) and (Day.Month = 0) and (Day.Day = 0) then
      FStatement.BindNull(Name)
    else
      FStatement.BindDate(Name, Day);
    Exit;
  end;
  if PspIsTimeValue(Value) then
  begin
    FStatement.BindTime(Name, PspToTime(Value, 'DB.Param'));
    Exit;
  end;
  if PspIsDateTimeValue(Value) then
  begin
    Day := PspToDateTime(Value, 'DB.Param').Date;
    if (Day.Year = 0) and (Day.Month = 0) and (Day.Day = 0) then
      FStatement.BindNull(Name)
    else
      FStatement.BindDateTime(Name, PspToDateTime(Value, 'DB.Param'));
    Exit;
  end;
  { un istante parte come ora universale: a PostgreSQL come timestamptz }
  if PspIsInstantValue(Value) then
  begin
    FStatement.BindInstant(Name, PspToInstant(Value, 'DB.Param'));
    Exit;
  end;
  case Value.Kind of
    vkNone: FStatement.BindNull(Name);
    vkBoolean: FStatement.BindBoolean(Name, Value.IntValue <> 0);
    vkInteger: FStatement.BindInteger(Name, Value.IntValue);
    vkFloat: FStatement.BindFloat(Name, Value.FloatValue);
    vkString: FStatement.BindText(Name, Value.Text);
  else
    raise Exception.Create('DB.Param: il valore di :' + Name + ' dev''essere un testo, un numero, un booleano o una data');
  end;
end;

procedure TPspDbStatement.ParamNull(const Name: string);
begin
  Param(Name, PspNone());
end;

function TPspDbStatement.Execute: Int;
var
  Conn: TDbConnection;
begin
  NeedQuery();
  if FOpened then
    raise Exception.Create('DB.Execute: l''istruzione è già stata eseguita');
  Conn := FConn;
  { prima della base, e con le stesse parole per ogni motore }
  if Conn.ReadOnly then
    raise EPspDbError.Create('DB.Execute: la transazione aperta su ' + Conn.Name + ' è di sola lettura: non si scrive');
  try
    RaisePrepareError();
    Result := FStatement.Execute();
    FSession.NoteWrite(Conn);
  except
    on E: Exception do
    begin
      { anche per un'istruzione che non si è lasciata preparare: a fine pagina la connessione
        non si tiene }
      Conn.MarkFailed();
      CloseQuery();
      raise EPspDbError.Create(PspDbText(E.Message));
    end;
  end;
  CloseQuery();
end;

{ Nomi e tipi delle colonne. Va chiamata dopo il primo passo: per una colonna senza tipo
  dichiarato conta il valore della prima riga, come fa SQLdb; senza righe è un testo. }
procedure TPspDbStatement.DescribeColumns(HasRow: Boolean);
var
  Column: Int;
  Kind: TPspFieldKind;
  Known: Boolean;
begin
  for Column := 0 to FStatement.ColumnCount() - 1 do
  begin
    FNames.Add(FStatement.ColumnName(Column));
    FLowerNames.Add(LowerCase(FStatement.ColumnName(Column)));
    if not FColumnByName.ContainsKey(FStatement.ColumnName(Column)) then
      FColumnByName.Add(FStatement.ColumnName(Column), Column);
    Kind := PspFieldKindOf(FStatement.ColumnDeclaredType(Column), Known);
    if not Known then
    begin
      Kind := fkText;
      if HasRow then
        case FStatement.ColumnType(Column) of
          DriverInteger: Kind := fkLargeInt;
          DriverFloat: Kind := fkFloat;
        end;
    end;
    FKinds.Add(Kind);
    FNulls.Add(True);
    FTexts.Add('');
    FIntegers.Add(0);
    FFloats.Add(0.0);
    FMoments.Add('');
  end;
end;

procedure TPspDbStatement.LoadRow;
var
  Column: Int;
  Moment: Float64;
  Day: TDate;
  Clock: TTime;
  Whole: TDateTime;
begin
  for Column := 0 to FNames.Count - 1 do
  begin
    FNulls.SetItem(Column, FStatement.IsNull(Column));
    FTexts.SetItem(Column, '');
    FIntegers.SetItem(Column, 0);
    FFloats.SetItem(Column, 0.0);
    FMoments.SetItem(Column, '');
    if FNulls[Column] then
      Continue;
    case FKinds[Column] of
      { SQLdb legge un INT con la funzione a 32 bit di SQLite }
      fkInteger: FIntegers.SetItem(Column, WrapTo32(FStatement.AsInteger(Column)));
      fkLargeInt: FIntegers.SetItem(Column, FStatement.AsInteger(Column));
      fkBoolean:
        if FStatement.AsInteger(Column) <> 0 then
          FIntegers.SetItem(Column, 1);
      fkFloat: FFloats.SetItem(Column, FStatement.AsFloat(Column));
      fkDateTime, fkDate, fkTime:
        begin
          if (FKinds[Column] = fkDate) and FStatement.AsDate(Column, Day) then
            FMoments.SetItem(Column, DbDateText(Day))
          else if (FKinds[Column] = fkTime) and FStatement.AsTime(Column, Clock) then
            FMoments.SetItem(Column, DbTimeText(Clock))
          else if (FKinds[Column] = fkDateTime) and FStatement.AsDateTime(Column, Whole) then
            FMoments.SetItem(Column, DbDateTimeText(Whole));
          if FStatement.AsMoment(Column, Moment) then
            FFloats.SetItem(Column, Moment);
        end;
    else
      FTexts.SetItem(Column, FStatement.AsText(Column));
    end;
  end;
end;

{ Copiata la riga corrente, si chiede subito quella dopo. Se non c'è, l'istruzione è finita adesso
  e non quando la pagina chiede un'altra riga (che per una ricerca di una riga sola non succede
  mai): su SQLite un'istruzione di lettura non finita tiene il blocco di lettura della
  connessione, e una scrittura fatta subito dopo sulla stessa connessione, mentre un altro sta
  scrivendo, verrebbe rifiutata senza aspettare («database is locked»). }
procedure TPspDbStatement.StepAhead;
begin
  FAheadProblem := '';
  try
    FAhead := FStatement.Next();
  except
    on E: Exception do
    begin
      FAhead := False;
      FAheadProblem := PspDbText(E.Message);
    end;
  end;
end;

procedure TPspDbStatement.NeedOpen;
var
  HasRow: Boolean;
begin
  NeedQuery();
  if FOpened then
    Exit;
  RaisePrepareError();
  try
    HasRow := FStatement.Next();
  except
    on E: Exception do
    begin
      { basedb ha segnato la connessione e chiuso l'istruzione: chi riprova riceve lo stesso errore }
      FStatement := nil;
      FPrepareError := PspDbText(E.Message);
      raise EPspDbError.Create(PspDbText(E.Message));
    end;
  end;
  { un'istruzione senza colonne è stata eseguita lo stesso, ma non ha righe da scorrere }
  if FStatement.ColumnCount() = 0 then
    raise Exception.Create('DB: l''istruzione non restituisce righe (per insert, update e delete c''è DB.Execute)');
  DescribeColumns(HasRow);
  FAhead := False;
  FAheadProblem := '';
  if HasRow then
  begin
    LoadRow();
    StepAhead();
  end;
  FAtEnd := not HasRow;
  FOpened := True;
end;

function TPspDbStatement.EOF: Boolean;
begin
  NeedOpen();
  Result := FAtEnd;
end;

procedure TPspDbStatement.Next;
var
  HasRow: Boolean;
begin
  NeedOpen();
  if FAtEnd then
    Exit;
  if FAheadProblem <> '' then
    raise EPspDbError.Create(FAheadProblem);
  HasRow := FAhead;
  if HasRow then
  begin
    LoadRow();
    StepAhead();
  end
  else
    FAtEnd := True;
end;

function TPspDbStatement.ColumnOf(const Name: string): Int;
var
  Column: Int;
  Wanted: string;
begin
  { scritto com'è nella base (il caso di chi legge le colonne che ha chiesto): una ricerca sola }
  if FColumnByName.TryGetValue(Name, Column) then
    Exit(Column);
  Wanted := LowerCase(Name);
  for Column := 0 to FLowerNames.Count - 1 do
    if FLowerNames[Column] = Wanted then
      Exit(Column);
  raise Exception.Create('DB: il risultato non ha una colonna «' + Name + '»');
end;

function TPspDbStatement.Field(const Name: string): string;
var
  Column: Int;
  Moment: Float64;
begin
  NeedOpen();
  Column := ColumnOf(Name);
  Result := '';
  if FNulls[Column] then
    Exit;
  case FKinds[Column] of
    fkInteger, fkLargeInt: Result := IntToStr(FIntegers[Column]);
    fkFloat: Result := PspFloatText(FFloats[Column]);
    fkBoolean:
      if FIntegers[Column] <> 0 then
        Result := 'True'
      else
        Result := 'False';
    { come DateTimeToStr, DateToStr e TimeToStr di Free Pascal senza impostazioni locali }
    fkDateTime:
      begin
        Moment := FFloats[Column];
        Result := PspFormatDateTime('d-m-yy', Moment);
        if Moment <> IntegerToFloat(Trunc(Moment)) then
          Result := Result + ' ' + PspFormatDateTime('hh:nn:ss', Moment);
      end;
    fkDate: Result := PspFormatDateTime('d-m-yy', FFloats[Column]);
    fkTime: Result := PspFormatDateTime('hh:nn:ss', FFloats[Column]);
  else
    Result := FTexts[Column];
  end;
end;

function TPspDbStatement.FieldIsNull(const Name: string): Boolean;
begin
  NeedOpen();
  Result := FNulls[ColumnOf(Name)];
end;

function TPspDbStatement.ReadWhole(const Name: string; out Value: Int64): Int;
var
  Column: Int;
begin
  NeedOpen();
  Column := ColumnOf(Name);
  Value := 0;
  if FNulls[Column] then
    Exit(0);
  if (FKinds[Column] <> fkInteger) and (FKinds[Column] <> fkLargeInt) then
    Exit(2);
  Value := FIntegers[Column];
  Result := 1;
end;

function TPspDbStatement.FieldInt(const Name: string): Int64;
var
  Column: Int;
  Number: Int64;
  Real: Float64;
begin
  NeedOpen();
  Column := ColumnOf(Name);
  Result := 0;
  case FKinds[Column] of
    fkInteger, fkLargeInt, fkBoolean: Result := WrapTo32(FIntegers[Column]);
    fkFloat:
      begin
        Real := FFloats[Column];
        if (Real > 9.2e18) or (Real < -9.2e18) then
          raise Exception.Create('DB.FieldInt: il valore di «' + Name + '» è troppo grande per un intero');
        Result := WrapTo32(Round(Real));
      end;
    fkDateTime, fkDate, fkTime:
      raise Exception.Create('DB.FieldInt: «' + Name + '» è una data, non un intero');
  else
    begin
      if not PspParseInteger(FTexts[Column], Number) or (Number > 2147483647) or (Number < -2147483648) then
        raise Exception.Create('DB.FieldInt: il valore di «' + Name + '» non è un intero');
      Result := Number;
    end;
  end;
end;

function TPspDbStatement.FieldFloat(const Name: string): Float64;
var
  Column: Int;
  Whole: Int64;
begin
  NeedOpen();
  Column := ColumnOf(Name);
  Result := 0.0;
  case FKinds[Column] of
    fkInteger, fkLargeInt: Result := IntegerToFloat(FIntegers[Column]);
    fkFloat: Result := FFloats[Column];
    fkDateTime, fkDate, fkTime:
      raise Exception.Create('DB.FieldFloat: «' + Name + '» è una data, non un numero: usa DB.FieldDate, DB.FieldTime o DB.FieldDateTime');
    fkBoolean:
      raise Exception.Create('DB.FieldFloat: «' + Name + '» è un booleano, non un numero');
  else
    begin
      if PspParseInteger(FTexts[Column], Whole) then
        Result := IntegerToFloat(Whole)
      else if not PspParseFloat(FTexts[Column], Result) then
        raise Exception.Create('DB.FieldFloat: il valore di «' + Name + '» non è un numero');
    end;
  end;
end;

function TPspDbStatement.FieldMoment(const Name, What: string; WantTime: Boolean): TDateTime;
var
  Column: Int;
  Written: string;
  HasDate, HasTime: Boolean;
begin
  NeedOpen();
  Column := ColumnOf(Name);
  if FNulls[Column] then
    raise Exception.Create(What + ': «' + Name + '» è nullo (si chiede prima con DB.FieldIsNull)');
  Written := '';
  case FKinds[Column] of
    fkDateTime, fkDate, fkTime: Written := FMoments[Column];
    fkText: Written := FTexts[Column];
  else
    raise Exception.Create(What + ': «' + Name + '» non è una data');
  end;
  if not DbParseIsoDateTime(Written, Result, HasDate, HasTime) then
    raise Exception.Create(What + ': il valore di «' + Name + '» non è una data');
  if WantTime and not HasTime then
    raise Exception.Create(What + ': «' + Name + '» è una data senza ora');
  if not WantTime and not HasDate then
    raise Exception.Create(What + ': «' + Name + '» è un''ora senza data');
end;

function TPspDbStatement.FieldInstant(const Name, What: string): TInstant;
var
  Whole: TDateTime;
begin
  Whole := FieldMoment(Name, What, False);
  { un istante conta i nanosecondi in 64 bit: fuori da questi anni darebbe un valore sbagliato in silenzio }
  if (Whole.Date.Year < 1678) or (Whole.Date.Year > 2261) then
    raise Exception.Create(What + ': l''anno ' + IntToStr(Whole.Date.Year) + ' di «' + Name
      + '» non sta in un istante (1678-2261): si legge con DB.FieldDateTime');
  Result := MakeInstantUtc(Whole.Date, Whole.Time);
end;

function TPspDbStatement.FieldCount: Int;
begin
  NeedOpen();
  Result := FNames.Count;
end;

function TPspDbStatement.FieldName(Index: Int): string;
begin
  NeedOpen();
  if (Index < 1) or (Index > FNames.Count) then
    raise Exception.Create('DB.FieldName: nessuna colonna con indice ' + IntToStr(Index));
  Result := FNames[Index - 1];
end;

{ ---------- TPspDbSession ---------- }

constructor TPspDbSession.Create(Registry: TPspDbRegistry);
begin
  inherited Create();
  FRegistry := Registry;
  FConns := TList<TDbConnection>.Create();
  FExtra := TList<TPspDbStatement>.Create();
  FRollbackOnly := TList<String>.Create();
  FWritten := TList<TDbConnection>.Create();
  FSuspended := TList<TPspDbSuspended>.Create();
  FMain := TPspDbStatement.Create();
  FMain.FSession := Self;
end;

procedure TPspDbSession.Lend(Connection: TDbConnection);
begin
  FLent := Connection;
end;

function TPspDbSession.Connection(const Name: string): TDbConnection;
begin
  Result := NeedConn(Name);
end;

procedure TPspDbSession.RefuseLent(Target: TDbConnection; const What: string);
begin
  if (FLent <> nil) and (Target = FLent) then
    raise Exception.Create(What + ': in una migrazione la transazione è del server, che la conferma se il file finisce '
      + 'bene e la annulla se fallisce');
end;

procedure TPspDbSession.Finish;
var
  Index: Int;
  Conn: TDbConnection;
begin
  Attachment := nil;
  FWritten.Clear();
  for Index := 0 to FExtra.Count - 1 do
    FExtra[Index].CloseQuery();
  FMain.CloseQuery();
  for Index := 0 to FConns.Count - 1 do
  begin
    Conn := FConns[Index];
    if FRegistry <> nil then
      FRegistry.CountUse(Conn.Name, -1);
    { una connessione torna fra quelle tenute da parte, se è sana (una base SQLite in memoria mai:
      la chiude il pool); una transazione aperta e non confermata si annulla in tutti e due i
      casi, anche dopo un errore della pagina }
    if FRegistry <> nil then
      FRegistry.Pool.Give(Conn)
    else
      Conn.Close();
  end;
  FConns.Clear();
  { una connessione messa da parte e mai ripresa (la pagina è caduta nel mezzo) torna anche lei }
  for Index := 0 to FSuspended.Count - 1 do
  begin
    Conn := FSuspended[Index].Connection;
    if FRegistry <> nil then
    begin
      FRegistry.CountUse(Conn.Name, -1);
      FRegistry.Pool.Give(Conn);
    end
    else
      Conn.Close();
  end;
  FSuspended.Clear();
end;

function TPspDbSession.Suspend(const Conn: string): TPspDbSuspended;
var
  Target: TDbConnection;
  Parsed: TDbTarget;
  Path: string;
  Index: Int;
begin
  Target := NeedConn(Conn);
  RefuseLent(Target, 'DB.Suspend');
  if not Target.InTransaction then
    raise Exception.Create('DB.Suspend: nessuna transazione aperta su ' + Conn);
  { una base SQLite in memoria è della sua connessione: un'altra ne vedrebbe una vuota }
  Path := '';
  if (FRegistry <> nil) and FRegistry.Find(Conn, Path) then
  begin
    Parsed := PspParseDbTarget(Conn, Path);
    if (Parsed.Kind = dkSqlite) and ((Parsed.Database = '') or (Pos(':memory:', Parsed.Database) >= 0)) then
      raise Exception.Create('DB.Suspend: ' + Conn + ' è una base SQLite in memoria, che ha una connessione sola');
  end;
  CloseAllOn(Target);
  Result := TPspDbSuspended.Create();
  Result.Name := LowerCase(Conn);
  Result.Connection := Target;
  Result.Attachment := Attachment;
  Result.RollbackOnly := RollbackOnly(Conn);
  ForgetRollbackOnly(Conn);
  Attachment := nil;
  for Index := FConns.Count - 1 downto 0 do
    if FConns[Index] = Target then
      FConns.Delete(Index);
  FSuspended.Add(Result);
end;

procedure TPspDbSession.Resume(Held: TPspDbSuspended);
var
  Index, Other: Int;
  Current: TDbConnection;
  Known: Boolean;
begin
  Known := False;
  for Index := FSuspended.Count - 1 downto 0 do
    if FSuspended[Index] = Held then
    begin
      FSuspended.Delete(Index);
      Known := True;
    end;
  if not Known then
    Exit;
  for Index := FConns.Count - 1 downto 0 do
    if FConns[Index].Name = Held.Name then
    begin
      Current := FConns[Index];
      CloseAllOn(Current);
      FConns.Delete(Index);
      for Other := FWritten.Count - 1 downto 0 do
        if FWritten[Other] = Current then
          FWritten.Delete(Other);
      if FRegistry <> nil then
      begin
        FRegistry.CountUse(Current.Name, -1);
        FRegistry.Pool.Give(Current);
      end
      else
        Current.Close();
    end;
  ForgetRollbackOnly(Held.Name);
  FConns.Add(Held.Connection);
  if Held.RollbackOnly then
    FRollbackOnly.Add(Held.Name);
  Attachment := Held.Attachment;
end;

function TPspDbSession.NeedConn(const Name: string): TDbConnection;
var
  Index: Int;
  Path, Wanted: string;
begin
  Wanted := LowerCase(Name);
  if (FLent <> nil) and (LowerCase(FLent.Name) = Wanted) then
    Exit(FLent);
  for Index := 0 to FConns.Count - 1 do
    if FConns[Index].Name = Wanted then
      Exit(FConns[Index]);
  if (FRegistry = nil) or not FRegistry.Find(Name, Path) then
    raise Exception.Create('DB: base di dati non definita nella configurazione del server: ' + Name);
  Result := FRegistry.Pool.Take(Name);
  if Result = nil then
  begin
    try
      Result := TDbConnection.Create(Name, PspParseDbTarget(Name, Path), FRegistry.StatementTimeoutMs,
        PspDbBusyTimeoutMs);
    except
      on E: Exception do
        raise EPspDbError.Create('DB ' + Name + ': ' + PspDbText(E.Message));
    end;
    { su SQLite il tempo di un'istruzione si conta dal primo uso della base nella pagina, come
      nella versione per Free Pascal: non riparte a ogni istruzione }
    Result.DeadlinePerStatement := False;
    Result.StatementCache := FRegistry.StatementCache;
  end;
  FConns.Add(Result);
  FRegistry.CountUse(Name, 1);
end;

procedure TPspDbSession.CloseAllOn(Conn: TDbConnection);
var
  Index: Int;
begin
  for Index := 0 to FExtra.Count - 1 do
    if FExtra[Index].FConn = Conn then
      FExtra[Index].CloseQuery();
  if FMain.FConn = Conn then
    FMain.CloseQuery();
end;

function TPspDbSession.Query(const Conn, Sql: string): TPspDbStatement;
var
  Index: Int;
begin
  Result := nil;
  for Index := 0 to FExtra.Count - 1 do
    if (Result = nil) and not FExtra[Index].IsOpen() then
      Result := FExtra[Index];
  if Result = nil then
  begin
    if FExtra.Count >= PspMaxOpenStatements then
      raise Exception.Create('DB.Query: troppe istruzioni aperte insieme (al più ' + IntToStr(PspMaxOpenStatements)
        + '): chiudi con Close quelle finite');
    Result := TPspDbStatement.Create();
    Result.FSession := Self;
    FExtra.Add(Result);
  end;
  Result.Prepare(Conn, Sql);
end;

procedure TPspDbSession.NoteWrite(Conn: TDbConnection);
var
  Index: Int;
begin
  for Index := 0 to FWritten.Count - 1 do
    if FWritten[Index] = Conn then
      Exit;
  FWritten.Add(Conn);
end;

function TPspDbSession.LastId(const Conn: string): Int64;
var
  Target: TDbConnection;
  Index: Int;
  Written: Boolean;
begin
  Target := NeedConn(Conn);
  { la connessione può venire da un'altra pagina, e ricorda l'ultimo identificativo di quella:
    finché questa pagina non ha scritto, vale come una connessione appena aperta }
  Written := False;
  for Index := 0 to FWritten.Count - 1 do
    if FWritten[Index] = Target then
      Written := True;
  if not Written then
  begin
    if Target.Kind = dkPostgres then
      raise Exception.Create('DB.LastId: su ' + Conn + ' nessun identificativo generato da un insert di questa pagina');
    Exit(0);
  end;
  try
    Result := Target.Link.LastRowId();
  except
    { PostgreSQL: errore se in questa connessione nessun insert ha ancora generato un id }
    on E: EPostgres do
      raise Exception.Create('DB.LastId: su ' + Conn + ' nessun identificativo generato da un insert di questa pagina');
    on E: Exception do
      raise EPspDbError.Create(PspDbText(E.Message));
  end;
  if (Result < 0) or (Result > 2147483647) then
    raise Exception.Create('DB.LastId: identificativo oltre i 32 bit, non rappresentabile in una pagina');
end;

procedure TPspDbSession.Prepare(const Conn, Sql: string);
begin
  FMain.Prepare(Conn, Sql);
end;

procedure TPspDbSession.ParamText(const Name, Value: string);
begin
  FMain.Param(Name, PspText(Value));
end;

procedure TPspDbSession.ParamInteger(const Name: string; Value: Int64);
begin
  FMain.Param(Name, PspInteger(Value));
end;

procedure TPspDbSession.ParamFloat(const Name: string; Value: Float64);
begin
  FMain.Param(Name, PspFloat(Value));
end;

procedure TPspDbSession.ParamBoolean(const Name: string; Value: Boolean);
begin
  FMain.Param(Name, PspBoolean(Value));
end;

procedure TPspDbSession.ParamNull(const Name: string);
begin
  FMain.ParamNull(Name);
end;

function TPspDbSession.Execute: Int;
begin
  Result := FMain.Execute();
end;

function TPspDbSession.EOF: Boolean;
begin
  Result := FMain.EOF();
end;

procedure TPspDbSession.Next;
begin
  FMain.Next();
end;

function TPspDbSession.Field(const Name: string): string;
begin
  Result := FMain.Field(Name);
end;

function TPspDbSession.FieldIsNull(const Name: string): Boolean;
begin
  Result := FMain.FieldIsNull(Name);
end;

function TPspDbSession.ReadWhole(const Name: string; out Value: Int64): Int;
begin
  Result := FMain.ReadWhole(Name, Value);
end;

function TPspDbSession.FieldInt(const Name: string): Int64;
begin
  Result := FMain.FieldInt(Name);
end;

procedure TPspDbSession.ParamDate(const Name: string; const Value: TDate);
begin
  FMain.Param(Name, PspFromDate(Value));
end;

procedure TPspDbSession.ParamTime(const Name: string; const Value: TTime);
begin
  FMain.Param(Name, PspFromTime(Value));
end;

procedure TPspDbSession.ParamDateTime(const Name: string; const Value: TDateTime);
begin
  FMain.Param(Name, PspFromDateTime(Value));
end;

procedure TPspDbSession.ParamInstant(const Name: string; const Value: TInstant);
begin
  FMain.Param(Name, PspFromInstant(Value));
end;

function TPspDbSession.FieldInstant(const Name: string): TInstant;
begin
  Result := FMain.FieldInstant(Name, 'DB.FieldInstant');
end;

function TPspDbSession.FieldDate(const Name: string): TDate;
begin
  Result := FMain.FieldMoment(Name, 'DB.FieldDate', False).Date;
end;

function TPspDbSession.FieldTime(const Name: string): TTime;
begin
  Result := FMain.FieldMoment(Name, 'DB.FieldTime', True).Time;
end;

function TPspDbSession.FieldDateTime(const Name: string): TDateTime;
begin
  Result := FMain.FieldMoment(Name, 'DB.FieldDateTime', False);
end;

function TPspDbSession.FieldFloat(const Name: string): Float64;
begin
  Result := FMain.FieldFloat(Name);
end;

function TPspDbSession.FieldCount: Int;
begin
  Result := FMain.FieldCount();
end;

function TPspDbSession.FieldName(Index: Int): string;
begin
  Result := FMain.FieldName(Index);
end;

procedure TPspDbSession.BeginTransaction(const Conn: string);
var
  Target: TDbConnection;
begin
  Target := NeedConn(Conn);
  RefuseLent(Target, 'DB.BeginTransaction');
  if Target.InTransaction then
    raise Exception.Create('DB.BeginTransaction: transazione già aperta su ' + Conn);
  CloseAllOn(Target);
  try
    Target.BeginTransaction();
  except
    on E: Exception do
      raise EPspDbError.Create(PspDbText(E.Message));
  end;
end;

procedure TPspDbSession.BeginReadOnly(const Conn: string);
var
  Target: TDbConnection;
begin
  Target := NeedConn(Conn);
  RefuseLent(Target, 'DB.BeginReadOnly');
  if Target.InTransaction then
    raise Exception.Create('DB.BeginReadOnly: transazione già aperta su ' + Conn);
  CloseAllOn(Target);
  try
    Target.BeginReadOnly();
  except
    on E: Exception do
      raise EPspDbError.Create(PspDbText(E.Message));
  end;
end;

function TPspDbSession.ReadOnly(const Conn: string): Boolean;
begin
  Result := NeedConn(Conn).ReadOnly;
end;

procedure TPspDbSession.Commit(const Conn: string);
var
  Target: TDbConnection;
begin
  Target := NeedConn(Conn);
  RefuseLent(Target, 'DB.Commit');
  if not Target.InTransaction then
    raise Exception.Create('DB.Commit: nessuna transazione aperta su ' + Conn);
  if RollbackOnly(Conn) then
    raise Exception.Create('DB.Commit: la transazione su ' + Conn + ' si può solo annullare: un lavoro al suo interno è fallito');
  { chi segue degli oggetti scrive adesso ciò che è cambiato: dentro la transazione (non in una
    di sola lettura: lì non si scrive nulla) }
  if (Attachment <> nil) and not Target.ReadOnly then
    Attachment.BeforeCommit(Self, Conn);
  CloseAllOn(Target);
  try
    Target.Commit();
  except
    on E: Exception do
      raise EPspDbError.Create(PspDbText(E.Message));
  end;
end;

procedure TPspDbSession.Rollback(const Conn: string);
var
  Target: TDbConnection;
begin
  Target := NeedConn(Conn);
  RefuseLent(Target, 'DB.Rollback');
  if not Target.InTransaction then
    raise Exception.Create('DB.Rollback: nessuna transazione aperta su ' + Conn);
  ForgetRollbackOnly(Conn);
  CloseAllOn(Target);
  try
    Target.Rollback();
  except
    on E: Exception do
      raise EPspDbError.Create(PspDbText(E.Message));
  end;
  if Attachment <> nil then
    Attachment.AfterRollback(Conn);
end;

procedure TPspDbSession.MarkRollbackOnly(const Conn: string);
begin
  if NeedConn(Conn).InTransaction and not RollbackOnly(Conn) then
    FRollbackOnly.Add(LowerCase(Conn));
end;

function TPspDbSession.RollbackOnly(const Conn: string): Boolean;
var
  Index: Int;
begin
  Result := False;
  for Index := 0 to FRollbackOnly.Count - 1 do
    if FRollbackOnly[Index] = LowerCase(Conn) then
      Result := True;
end;

procedure TPspDbSession.ForgetRollbackOnly(const Conn: string);
var
  Index: Int;
begin
  for Index := FRollbackOnly.Count - 1 downto 0 do
    if FRollbackOnly[Index] = LowerCase(Conn) then
      FRollbackOnly.Delete(Index);
end;

function TPspDbSession.InTransaction(const Conn: string): Boolean;
begin
  Result := NeedConn(Conn).InTransaction;
end;

function TPspDbSession.OnlyDatabase: string;
begin
  Result := '';
  if (FRegistry <> nil) and (FRegistry.Count() = 1) then
    Result := FRegistry.NameAt(0);
end;

procedure TPspDbAttachment.BeforeCommit(Db: TPspDbSession; const Conn: string);
begin
end;

procedure TPspDbAttachment.AfterRollback(const Conn: string);
begin
end;

function TPspDbAttachment.Unwritten: string;
begin
  Result := '';
end;

end.
