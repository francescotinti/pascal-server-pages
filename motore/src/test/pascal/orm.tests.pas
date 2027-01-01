{ Il DAO generico (psporm.pas) e la dichiarazione di come una classe sta in una tabella
  (pspmapping.pas): su SQLite sempre; con PSP_TEST_PG, PSP_TEST_MYSQL e PSP_TEST_MYSQL8 anche sui
  tre server (la base viene sporcata con le tabelle psp_prova_articoli e psp_prova_consegne, tolte
  alla fine). }
unit orm.tests;

interface

uses
  blaise.testing, SysUtils, StrUtils, IO.Files, Generics.Collections, DateUtils, pspscript, pspdb, pspbean, pspmapping, pspdao, psporm,
  pspcontext, psptable, pspjson, psppaths, testbeans;

type
  TArticoloDao = class(TPspEntityDao)
  protected
    function NewEntity: TPspBean; override;
  end;

  TConsegnaDao = class(TPspEntityDao)
  protected
    function NewEntity: TPspBean; override;
  end;

  TLegatoDao = class(TPspEntityDao)
  private
    procedure RenameWork;
    procedure FailingWork;
  protected
    function NewEntity: TPspBean; override;
    { la colonna «reparto» di una tabella mostra il nome del reparto }
    function SortProperty(const Column: string): string; override;
  public
    { ciò che RenameInTransaction ha trovato cercando dentro la transazione }
    FoundInside: Int;
    procedure RenameInTransaction;
    procedure FailInTransaction;
  end;

  TRepartoDao = class(TPspEntityDao)
  protected
    function NewEntity: TPspBean; override;
  end;

  { di una classe con proprietà conservate ma non mostrate (sezione public) }
  TContoDao = class(TPspEntityDao)
  protected
    function NewEntity: TPspBean; override;
  public
    { come un DAO scritto a mano: un'istruzione sua e MapRow }
    function ReadByHand(KeyValue: Int64; Target: TConto): Boolean;
  end;

  { un DAO che dice il suo ordine: dal meno caro }
  TArticoloPerPrezzoDao = class(TArticoloDao)
  protected
    procedure DefaultOrder(Into: TPspExample); override;
  end;

  TPraticaDao = class(TPspEntityDao)
  protected
    function NewEntity: TPspBean; override;
  end;

  { di una classe con lunghezze e vincoli per lo schema }
  TTesseraDao = class(TPspEntityDao)
  protected
    function NewEntity: TPspBean; override;
  end;

  { di una classe che non dichiara una tabella }
  TScadenzaDao = class(TPspEntityDao)
  protected
    function NewEntity: TPspBean; override;
  end;

  TOrmTests = class(TTestCase)
  private
    FFolder: string;
    function PlanProblem(Entity: TPspBean): string;
    function Loaded(const Xml: string): string;
    function ArticleMapping: TPspMapping;
    procedure Run(Session: TPspDbSession; const Sql: string);
    procedure CreateTables(Session: TPspDbSession; const Address: string);
    procedure OnOneBase(const Address: string);
    procedure ByExampleOnOneBase(const Address: string);
    procedure LinkedOnOneBase(const Address: string);
    procedure StoredOnOneBase(const Address: string);
    procedure IdentityOnOneBase(const Address: string);
    procedure FlushOnOneBase(const Address: string);
    procedure CascadeOnOneBase(const Address: string);
    procedure TextKeyOnOneBase(const Address: string);
    procedure EnumsOnOneBase(const Address: string);
    function ScriptOf(const ClassNames: array of string): string;
    function LinksProblem(Entity: TPspBean): string;
    function SaveProblem(Dao: TTesseraDao; const Code: string; DepartmentId: Int): string;
    procedure ConstraintsOnOneBase(const Address: string);
    procedure QueryLanguageOnOneBase(const Address: string);
    function QueryProblem(Dao: TPspEntityDao; const Text: string): string;
    function LinkedNames(Department: TReparto): string;
    function Keys(Dao: TArticoloDao; Example: TPspExample): string;
    function SearchProblem(Dao: TPspEntityDao; Example: TPspExample): string;
  protected
    procedure SetUp; override;
    procedure TearDown; override;
  published
    procedure NamesOfColumns;
    procedure DeclarationsThatDoNotStand;
    procedure RowsByKey;
    procedure InTheSiteFile;
    procedure RowsByExample;
    procedure LinkedRows;
    procedure LinksThatDoNotStand;
    procedure StoredButNotShown;
    procedure TheSameRowIsTheSameObject;
    procedure FlushWritesWhatChanged;
    procedure CascadeReachesTheLinked;
    procedure KeysOfText;
    procedure EnumeratedProperties;
    procedure ConstraintsInTheSchema;
    procedure ConstraintsThatDoNotStand;
    procedure TheDatabaseRefuses;
    procedure QueryLanguage;
    procedure EveryMessageIsInItalian;
  end;

implementation

function YesNo(Flag: Boolean): string;
begin
  if Flag then
    Result := 'si'
  else
    Result := 'no';
end;

function TPraticaDao.NewEntity: TPspBean;
begin
  Result := TPratica.Create();
end;

function TArticoloDao.NewEntity: TPspBean;
begin
  Result := TArticolo.Create();
end;

function TContoDao.NewEntity: TPspBean;
begin
  Result := TConto.Create();
end;

function TContoDao.ReadByHand(KeyValue: Int64; Target: TConto): Boolean;
begin
  Db().Prepare('orm', 'select * from psp_prova_conti where id = :id');
  Db().ParamInteger('id', KeyValue);
  Result := not Db().EOF();
  if Result then
    MapRow(Target);
end;

function TConsegnaDao.NewEntity: TPspBean;
begin
  Result := TConsegna.Create();
end;

function TLegatoDao.NewEntity: TPspBean;
begin
  Result := TArticoloLegato.Create();
end;

function TLegatoDao.SortProperty(const Column: string): string;
begin
  if Column = 'reparto' then
    Result := 'Reparto.Nome'
  else
    Result := Column;
end;

function TRepartoDao.NewEntity: TPspBean;
begin
  Result := TReparto.Create();
end;

procedure TArticoloPerPrezzoDao.DefaultOrder(Into: TPspExample);
begin
  Into.OrderBy('PrezzoCent');
end;

function TTesseraDao.NewEntity: TPspBean;
begin
  Result := TTessera.Create();
end;

function TScadenzaDao.NewEntity: TPspBean;
begin
  Result := TScadenza.Create();
end;

procedure TOrmTests.SetUp;
begin
  FFolder := ExcludeTrailingPathDelimiter(GetTempDir()) + '/psporm-' + IntToStr(GetProcessID());
  ForceDirectories(FFolder);
  PspResetMappings();
end;

procedure TOrmTests.TearDown;
begin
  PspResetMappings();
  DeleteTree(FFolder);
end;

function TOrmTests.PlanProblem(Entity: TPspBean): string;
begin
  Result := '';
  try
    if PspEntityPlan(Entity) = nil then
      Result := 'non è un''entità';
  except
    on E: EPspMapping do
      Result := E.Message;
  end;
end;

{ TArticolo non dice nulla di sé: la sua tabella la dichiara il file del sito. }
function TOrmTests.ArticleMapping: TPspMapping;
begin
  Result := PspDeclareMapping('TArticolo');
  Result.Table('psp_prova_articoli');
  Result.Database('orm');
end;

procedure TOrmTests.NamesOfColumns;
var
  Declared, Other: TPspMapping;
begin
  AssertEquals('id', PspColumnName('Id'));
  AssertEquals('prezzo_cent', PspColumnName('PrezzoCent'));
  AssertEquals('nome', PspColumnName('nome'));
  AssertEquals('codice_iva', PspColumnName('CodiceIVA'));
  AssertEquals('iva_estera', PspColumnName('IVAEstera'));
  AssertEquals('riga2_testo', PspColumnName('Riga2Testo'));
  AssertEquals('gia_fatto', PspColumnName('gia_fatto'));
  AssertEquals('', PspColumnName(''));
  AssertTrue(PspIsSqlName('prodotti'));
  AssertTrue(PspIsSqlName('_riga_2'));
  AssertFalse(PspIsSqlName(''));
  AssertFalse(PspIsSqlName('2righe'));
  AssertFalse(PspIsSqlName('prodotti; drop table utenti'));
  AssertFalse(PspIsSqlName('a.b'));
  AssertFalse(PspIsSqlName('nome"'));
  AssertFalse(PspIsSqlName('città'));
  AssertFalse(PspIsSqlName('abcdefghabcdefghabcdefghabcdefghabcdefghabcdefghabcdefghabcdefgh'));
  { una dichiarazione, e un'altra che ne prende il posto dove dice qualcosa }
  Declared := TPspMapping.Create();
  AssertEquals('|Id|', Declared.TableName() + '|' + Declared.KeyName() + '|' + Declared.DatabaseName());
  Declared.Table('articoli');
  Declared.Database('negozio');
  Declared.Column('Nome', 'titolo');
  Declared.Skip('Peso');
  AssertEquals('titolo', Declared.ColumnOf('NOME'));
  AssertEquals('', Declared.ColumnOf('Peso'));
  AssertTrue(Declared.IsSkipped('peso'));
  Other := TPspMapping.Create();
  Other.Table('merci');
  Other.Key('Codice');
  Other.Column('Peso', 'peso_kg');
  Other.Skip('Nome');
  Declared.ReplaceWith(Other);
  Declared.ReplaceWith(nil);
  AssertEquals('merci|Codice|negozio', Declared.TableName() + '|' + Declared.KeyName() + '|' + Declared.DatabaseName());
  AssertEquals('peso_kg', Declared.ColumnOf('Peso'));
  AssertFalse(Declared.IsSkipped('Peso'));
  AssertTrue(Declared.IsSkipped('Nome'));
  AssertEquals('', Declared.ColumnOf('Nome'));
  AssertEquals(2, Declared.Named().Count);
  { il registro del file del sito non bada a maiuscole }
  AssertTrue(PspDeclaredMapping('TArticolo') = nil);
  PspDeclareMapping('TArticolo').Table('articoli');
  AssertEquals('articoli', PspDeclaredMapping('tarticolo').TableName());
  PspResetMappings();
  AssertTrue(PspDeclaredMapping('TArticolo') = nil);
end;

procedure TOrmTests.DeclarationsThatDoNotStand;
var
  Found: TPspEntityPlan;
  Message: string;
  Dao: TScadenzaDao;
  Articles: TArticoloDao;
begin
  { senza tabella non è un'entità, e il suo DAO lo dice a chi lo usa }
  AssertEquals('non è un''entità', PlanProblem(TArticolo.Create()));
  Dao := TScadenzaDao.Create(TPspDbSession.Create(TPspDbRegistry.Create()));
  Message := '';
  try
    Dao.Count();
  except
    on E: EPspMapping do
      Message := E.Message;
  end;
  AssertEquals('TScadenzaDao: la classe TScadenza non dichiara una tabella (il metodo Mapping, o <entity> nel file del sito)', Message);
  PspDeclareMapping('TArticolo').Table('articoli');
  AssertEquals('TArticolo: manca la base di dati della tabella articoli (Database nel metodo Mapping, db nel file del sito)',
    PlanProblem(TArticolo.Create()));
  PspDeclareMapping('TArticolo').Table('articoli; drop table utenti');
  AssertEquals('TArticolo: «articoli; drop table utenti» non è il nome di una tabella (lettere, cifre e trattini bassi)',
    PlanProblem(TArticolo.Create()));
  ArticleMapping().Column('Colore', 'colore');
  AssertEquals('TArticolo: la classe non ha una proprietà «Colore» da conservare', PlanProblem(TArticolo.Create()));
  ArticleMapping().Skip('Colore');
  AssertEquals('TArticolo: la classe non ha una proprietà «Colore» da conservare', PlanProblem(TArticolo.Create()));
  ArticleMapping().Column('Nome', 'nome"; --');
  AssertEquals('TArticolo: «nome"; --» (proprietà Nome) non è il nome di una colonna (lettere, cifre e trattini bassi)',
    PlanProblem(TArticolo.Create()));
  ArticleMapping().Column('Peso', 'NOME');
  AssertEquals('TArticolo: le proprietà «Nome» e «Peso» hanno la stessa colonna, NOME', PlanProblem(TArticolo.Create()));
  ArticleMapping().Column('Doppio', 'doppio');
  AssertEquals('TArticolo: la proprietà «Doppio» è di sola lettura, non può avere una colonna', PlanProblem(TArticolo.Create()));
  ArticleMapping().Key('Codice');
  AssertEquals('TArticolo: la chiave «Codice» non è una proprietà scrivibile della classe', PlanProblem(TArticolo.Create()));
  ArticleMapping().Key('Doppio');
  AssertEquals('TArticolo: la chiave «Doppio» non è una proprietà scrivibile della classe', PlanProblem(TArticolo.Create()));
  ArticleMapping().Key('Peso');
  AssertEquals('TArticolo: la chiave «Peso» dev''essere un numero intero o un testo', PlanProblem(TArticolo.Create()));
  { una chiave di testo è ammessa: la dà il programma }
  ArticleMapping().Key('Nome');
  AssertEquals('', PlanProblem(TArticolo.Create()));
  ArticleMapping().EmptyIsNull('Id');
  AssertEquals('TArticolo: la chiave «Id» non può essere NULL', PlanProblem(TArticolo.Create()));
  ArticleMapping().EmptyIsNull('Colore');
  AssertEquals('TArticolo: la classe non ha una proprietà «Colore» da conservare', PlanProblem(TArticolo.Create()));
  { una dichiarazione che sta in piedi: le colonne nell'ordine delle proprietà, senza quella calcolata }
  ArticleMapping().Column('Grande', 'big_number');
  Found := PspEntityPlan(TArticolo.Create());
  AssertEquals('TArticolo|psp_prova_articoli|orm|id', Found.TypeName + '|' + Found.Table + '|' + Found.Database + '|' + Found.Key.Column);
  AssertEquals('id, nome, prezzo_cent, peso, attivo, big_number', Found.ColumnList());
  { la classe che dice tutto da sé }
  Found := PspEntityPlan(TConsegna.Create());
  AssertEquals('psp_prova_consegne|orm', Found.Table + '|' + Found.Database);
  AssertEquals('id, title_text, giorno, alle, quando, visto', Found.ColumnList());
  { e il file del sito che le cambia una cosa sola }
  PspDeclareMapping('TConsegna').Column('Nota', 'nota');
  AssertEquals('id, title_text, nota, giorno, alle, quando, visto', PspEntityPlan(TConsegna.Create()).ColumnList());
  { un oggetto di un'altra classe }
  ArticleMapping();
  Articles := TArticoloDao.Create(TPspDbSession.Create(TPspDbRegistry.Create()));
  Message := '';
  try
    Articles.Save(TConsegna.Create());
  except
    on E: EPspMapping do
      Message := E.Message;
  end;
  AssertEquals('TArticoloDao.Save: questo DAO conserva TArticolo, non TConsegna', Message);
  Message := '';
  try
    Articles.Update(nil);
  except
    on E: EPspMapping do
      Message := E.Message;
  end;
  AssertEquals('TArticoloDao.Update: manca l''oggetto', Message);
end;

{ '' se il file del sito con dentro Xml si carica, altrimenti il messaggio. }
function TOrmTests.Loaded(const Xml: string): string;
var
  Registry: TPspBeanRegistry;
begin
  Registry := TPspBeanRegistry.Create();
  Registry.Provide(PspBeans().FindClass('TArticolo'));
  Registry.Provide(PspBeans().FindClass('TConsegna'));
  Registry.Provide(PspBeans().FindClass('TReparto'));
  Registry.Provide(PspBeans().FindClass('TConto'));
  Registry.Provide(PspBeans().FindClass('TPratica'));
  Registry.Provide(PspBeans().FindClass('TArticoloLegato'));
  Registry.Provide(PspBeans().FindClass('TTessera'));
  Result := '';
  try
    PspLoadContextText(Registry, '<beans>' + Xml + '</beans>', 'sito.xml');
  except
    on E: Exception do
      Result := E.Message;
  end;
end;

procedure TOrmTests.InTheSiteFile;
var
  Found: TPspEntityPlan;
  Message: string;
begin
  AssertEquals('', Loaded('<entity class="TArticolo" table="merci" db="negozio" key="Id">'
    + '<column property="Nome" name="titolo"/><column property="PrezzoCent" empty-null="true"/>'
    + '<column property="Peso" name="peso_kg" empty-null="true"/><skip property="Grande"/></entity>'));
  Found := PspEntityPlan(TArticolo.Create());
  AssertEquals('merci|negozio|id, titolo, prezzo_cent, peso_kg, attivo', Found.Table + '|' + Found.Database + '|' + Found.ColumnList());
  AssertFalse(Found.Columns[1].EmptyIsNull);
  AssertTrue(Found.Columns[2].EmptyIsNull);
  AssertTrue(Found.Columns[3].EmptyIsNull);
  { la classe ha detto tabella e base: il file ne cambia una parte }
  PspResetMappings();
  AssertEquals('', Loaded('<entity class="TConsegna" db="archivio"><column property="Nota" name="nota"/></entity>'));
  Found := PspEntityPlan(TConsegna.Create());
  AssertEquals('psp_prova_consegne|archivio|id, title_text, nota, giorno, alle, quando, visto',
    Found.Table + '|' + Found.Database + '|' + Found.ColumnList());
  { la chiave può essere un testo: un codice che dà il programma }
  PspResetMappings();
  AssertEquals('', Loaded('<entity class="TReparto" table="reparti" db="negozio"><id name="Nome" column="code"/></entity>'));
  Found := PspEntityPlan(TReparto.Create());
  AssertEquals('code', Found.Key.Column);
  { alla maniera di un file hbm: la chiave, le proprietà elencate (anche quelle che non si mostrano),
    e nient'altro }
  PspResetMappings();
  AssertEquals('', Loaded('<entity class="TConto" auto="false"><id name="Id" column="id"/>'
    + '<property name="Titolare" column="holder"/><property name="Impronta" empty-null="true"/></entity>'));
  Found := PspEntityPlan(TConto.Create());
  AssertEquals('psp_prova_conti|orm|id, holder, impronta', Found.Table + '|' + Found.Database + '|' + Found.ColumnList());
  AssertFalse(Found.Columns[1].EmptyIsNull);
  AssertTrue(Found.Columns[2].EmptyIsNull);
  { una classe che si legge soltanto, e un Boolean conservato come due testi }
  PspResetMappings();
  AssertEquals('', Loaded('<entity class="TArticolo" table="merci" db="negozio" mutable="false">'
    + '<property name="Attivo" true="S" false="N"/></entity>'));
  Found := PspEntityPlan(TArticolo.Create());
  AssertTrue(Found.ReadOnly);
  AssertEquals('S|N', Found.ColumnOf('Attivo').TrueText + '|' + Found.ColumnOf('Attivo').FalseText);
  PspResetMappings();
  AssertEquals('', Loaded('<entity class="TArticolo" table="merci" db="negozio"><property name="Nome" true="S" false="N"/></entity>'));
  AssertEquals('TArticolo: «Nome» è conservata come testo: dev''essere un Boolean, con due testi diversi e non vuoti',
    PlanProblem(TArticolo.Create()));
  PspResetMappings();
  AssertEquals('sito.xml: <entity class="TConto" mutable="forse">: mutable: si scrive "true" (si legge e si scrive) o "false" (si legge soltanto)',
    Loaded('<entity class="TConto" mutable="forse"/>'));
  { molti a molti: la lista, la tabella di mezzo e le sue due colonne }
  PspResetMappings();
  AssertEquals('', Loaded('<entity class="TConto"><many-to-many property="Movimenti" through="conti_movimenti" own="conto_id" '
    + 'other="articolo_id" order="Nome"/></entity>'));
  Found := PspEntityPlan(TConto.Create());
  AssertEquals('conti_movimenti|conto_id|articolo_id|Nome', Found.LinkOf('Movimenti').Through + '|' + Found.LinkOf('Movimenti').OwnColumn + '|'
    + Found.LinkOf('Movimenti').OtherColumn + '|' + Found.LinkOf('Movimenti').OrderBy);
  PspResetMappings();
  AssertEquals('', Loaded('<entity class="TConto"><many-to-many property="Movimenti" through="conti; drop" own="conto_id" other="articolo_id"/></entity>'));
  AssertEquals('TConto.Movimenti: la tabella di mezzo e le sue due colonne devono essere nomi SQL (lettere, cifre e trattini bassi)',
    PlanProblem(TConto.Create()));
  PspResetMappings();
  AssertEquals('sito.xml: <entity class="TConto">: <many-to-many property="Movimenti" through="conti_movimenti">: manca l''attributo «own»',
    Loaded('<entity class="TConto"><many-to-many property="Movimenti" through="conti_movimenti"/></entity>'));
  { senza auto="false" le elencate cambiano nome e le altre restano colonne }
  PspResetMappings();
  AssertEquals('', Loaded('<entity class="TConto"><property name="Impronta" column="hash"/></entity>'));
  AssertEquals('id, titolare, hash, tentativi, scadenza', PspEntityPlan(TConto.Create()).ColumnList());
  PspResetMappings();
  AssertEquals('sito.xml: <entity class="TConto" auto="forse">: auto: si scrive "true" (ogni proprietà scrivibile è una colonna) o "false" (solo quelle elencate)',
    Loaded('<entity class="TConto" auto="forse"/>'));
  PspResetMappings();
  AssertEquals('sito.xml: <entity class="TConto">: <property name="Sigla">: la classe TConto non ha una proprietà con questo nome che si possa conservare',
    Loaded('<entity class="TConto"><property name="Sigla"/></entity>'));
  PspResetMappings();
  AssertEquals('sito.xml: <entity class="TConto">: <property name="Titolare" column="no me">: column: «no me» non è il nome di una colonna (lettere, cifre e trattini bassi)',
    Loaded('<entity class="TConto"><property name="Titolare" column="no me"/></entity>'));
  { i rifiuti }
  PspResetMappings();
  AssertEquals('sito.xml: <entity>: manca l''attributo «class»', Loaded('<entity/>'));
  AssertEquals('sito.xml: <entity class="TMaiVista">: la classe TMaiVista non è fra quelle descritte dal generatore',
    Loaded('<entity class="TMaiVista"/>'));
  AssertEquals('sito.xml: <entity class="TArticolo" tabella="merci">: attributo sconosciuto «tabella» (ammessi: class table db key auto mutable)',
    Loaded('<entity class="TArticolo" tabella="merci"/>'));
  AssertEquals('sito.xml: <entity class="TArticolo" table="merci; drop table x">: table: «merci; drop table x» non è il nome di una tabella (lettere, cifre e trattini bassi)',
    Loaded('<entity class="TArticolo" table="merci; drop table x"/>'));
  PspResetMappings();
  AssertEquals('sito.xml: <entity class="TArticolo" table="merci">: <campo>: dentro <entity> stanno solo <id>, <version>, <property>, <column>, <skip>, <formula>, <where>, <reference>, <children>, <many-to-many> e <query>',
    Loaded('<entity class="TArticolo" table="merci"><campo/></entity>'));
  (* le proprietà calcolate: il testo SQL sta dentro l'elemento *)
  PspResetMappings();
  AssertEquals('', Loaded('<entity class="TArticolo" table="merci" db="negozio"><formula property="Grande">{alias}.prezzo_cent * :volte</formula></entity>'));
  AssertEquals('{alias}.prezzo_cent * :volte', PspDeclaredMapping('TArticolo').FormulaOf('grande'));
  AssertEquals('', PlanProblem(TArticolo.Create()));
  PspResetMappings();
  AssertEquals('sito.xml: <entity class="TArticolo" table="merci" db="negozio">: <formula property="Grande">: manca il testo della formula (SQL, con le colonne scritte {alias}.colonna)',
    Loaded('<entity class="TArticolo" table="merci" db="negozio"><formula property="Grande"/></entity>'));
  PspResetMappings();
  AssertEquals('', Loaded('<entity class="TArticolo" table="merci" db="negozio"><formula property="Colore">1</formula></entity>'));
  AssertEquals('TArticolo: la classe non ha una proprietà «Colore» da conservare', PlanProblem(TArticolo.Create()));
  PspResetMappings();
  AssertEquals('', Loaded('<entity class="TArticolo" table="merci" db="negozio"><formula property="Id">1</formula></entity>'));
  AssertEquals('TArticolo: «Id» è calcolata (Formula): non può essere la chiave né la colonna di un legame', PlanProblem(TArticolo.Create()));
  { il filtro fisso della classe: una condizione del linguaggio di query, controllata col piano }
  PspResetMappings();
  AssertEquals('', Loaded('<entity class="TArticolo" table="merci" db="negozio"><where>Attivo = true and PrezzoCent &gt;= :minimo</where></entity>'));
  AssertEquals('', PlanProblem(TArticolo.Create()));
  AssertEquals('(({alias}.attivo = 1 and {alias}.prezzo_cent >= :formula_minimo))', PspEntityPlan(TArticolo.Create()).Where);
  PspResetMappings();
  AssertEquals('', Loaded('<entity class="TArticolo" table="merci" db="negozio"><where>Colore = 1</where></entity>'));
  AssertEquals('TArticolo: il filtro fisso «from TArticolo where Colore = 1»: query, colonna 22: la classe TArticolo non ha una proprietà «Colore»', PlanProblem(TArticolo.Create()));
  PspResetMappings();
  AssertEquals('sito.xml: <entity class="TArticolo" table="merci" db="negozio">: <where>: manca la condizione del filtro',
    Loaded('<entity class="TArticolo" table="merci" db="negozio"><where/></entity>'));
  { le query con un nome: il testo sta dentro l'elemento; una che non sta in piedi ferma l'avvio col suo nome }
  PspResetMappings();
  AssertEquals('', Loaded('<entity class="TArticolo" table="merci" db="negozio"><query name="cari">from TArticolo a where a.PrezzoCent &gt; :soglia order by a.Nome</query></entity>'));
  AssertEquals('', PlanProblem(TArticolo.Create()));
  AssertEquals(1, PspEntityPlan(TArticolo.Create()).QueryNames.Count);
  PspResetMappings();
  AssertEquals('', Loaded('<entity class="TArticolo" table="merci" db="negozio"><query name="rotta">from TArticolo a where</query></entity>'));
  AssertEquals('TArticolo: la query «rotta»: query, colonna 23: atteso un valore (una proprietà, un numero, un testo, un parametro), trovato la fine della query',
    PlanProblem(TArticolo.Create()));
  PspResetMappings();
  AssertEquals('', Loaded('<entity class="TArticolo" table="merci" db="negozio"><query name="rotta">from TArticolo a where a.Colore = 1</query></entity>'));
  Message := '';
  try
    PspCheckLinks(PspEntityPlan(TArticolo.Create()));
  except
    on E: EPspMapping do
      Message := E.Message;
  end;
  AssertEquals('TArticolo: la query «rotta»: query, colonna 24: la classe TArticolo non ha una proprietà «Colore»', Message);
  PspResetMappings();
  AssertEquals('sito.xml: <entity class="TArticolo" table="merci">: <query>: manca l''attributo «name»',
    Loaded('<entity class="TArticolo" table="merci"><query>from TArticolo</query></entity>'));
  PspResetMappings();
  AssertEquals('sito.xml: <entity class="TArticolo" table="altre">: <query name="vuota">: manca il testo della query',
    Loaded('<entity class="TArticolo" table="altre"><query name="vuota"> </query></entity>'));
  PspResetMappings();
  AssertEquals('sito.xml: <entity class="TArticolo" table="merci">: <column property="Colore" name="colore">: la classe TArticolo non ha una proprietà con questo nome che si possa conservare',
    Loaded('<entity class="TArticolo" table="merci"><column property="Colore" name="colore"/></entity>'));
  PspResetMappings();
  AssertEquals('sito.xml: <entity class="TArticolo" table="merci">: <column property="Nome">: ci vuole name (il nome della colonna) oppure empty-null="true", o tutti e due',
    Loaded('<entity class="TArticolo" table="merci"><column property="Nome"/></entity>'));
  PspResetMappings();
  AssertEquals('sito.xml: <entity class="TArticolo" table="merci">: <column property="Nome" name="no me">: name: «no me» non è il nome di una colonna (lettere, cifre e trattini bassi)',
    Loaded('<entity class="TArticolo" table="merci"><column property="Nome" name="no me"/></entity>'));
  PspResetMappings();
  AssertEquals('sito.xml: <entity class="TArticolo" table="merci">: <column property="Nome" empty-null="si">: empty-null: si scrive solo empty-null="true"',
    Loaded('<entity class="TArticolo" table="merci"><column property="Nome" empty-null="si"/></entity>'));
  PspResetMappings();
  AssertEquals('sito.xml: <entity class="TArticolo" table="merci">: <skip property="Nome" name="x">: attributo sconosciuto «name» (ammessi: property)',
    Loaded('<entity class="TArticolo" table="merci"><skip property="Nome" name="x"/></entity>'));
  PspResetMappings();
  AssertEquals('sito.xml: <entity class="TArticolo" table="altre">: la classe TArticolo ha già un <entity>',
    Loaded('<entity class="TArticolo" table="merci"/><entity class="TArticolo" table="altre"/>'));
end;

procedure TOrmTests.Run(Session: TPspDbSession; const Sql: string);
begin
  Session.Prepare('orm', Sql);
  Session.Execute();
end;

procedure TOrmTests.CreateTables(Session: TPspDbSession; const Address: string);
begin
  Run(Session, 'drop table if exists psp_prova_articoli');
  Run(Session, 'drop table if exists psp_prova_consegne');
  if Pos('postgres', Address) = 0 then
  begin
    Run(Session, 'create table psp_prova_articoli (id serial primary key, nome text not null unique, prezzo_cent integer, '
      + 'peso double precision, attivo integer, grande bigint)');
    Run(Session, 'create table psp_prova_consegne (id serial primary key, title_text text, giorno date, alle time, '
      + 'quando timestamp, visto timestamptz)');
  end
  else if Pos('mysql', Address) = 0 then
  begin
    Run(Session, 'create table psp_prova_articoli (id integer auto_increment primary key, nome varchar(190) not null unique, '
      + 'prezzo_cent integer, peso double, attivo integer, grande bigint) default charset=utf8mb4');
    Run(Session, 'create table psp_prova_consegne (id integer auto_increment primary key, title_text varchar(190), giorno date, '
      + 'alle time, quando datetime, visto datetime) default charset=utf8mb4');
  end
  else
  begin
    Run(Session, 'create table psp_prova_articoli (id integer primary key, nome text not null unique, prezzo_cent integer, '
      + 'peso real, attivo integer, grande bigint)');
    Run(Session, 'create table psp_prova_consegne (id integer primary key, title_text text, giorno text, alle text, '
      + 'quando text, visto text)');
  end;
end;

procedure TOrmTests.OnOneBase(const Address: string);
var
  Registry: TPspDbRegistry;
  Session: TPspDbSession;
  Articles: TArticoloDao;
  Deliveries: TConsegnaDao;
  Article, Again: TArticolo;
  Delivery, Read: TConsegna;
  Everything: TList<TPspBean>;
  First, Second: Int64;
  Message, Names: string;
  Index: Int;
  Beans: TPspBeanRegistry;
  Declared: TPspMapping;
  Draft: TList<String>;
  Computed: TArticoloDao;
begin
  PspResetMappings();
  ArticleMapping();
  Registry := TPspDbRegistry.Create();
  Registry.Add('orm', Address);
  Session := TPspDbSession.Create(Registry);
  CreateTables(Session, Address);
  Articles := TArticoloDao.Create(Session);
  Deliveries := TConsegnaDao.Create(Session);
  AssertEquals(0, Int(Articles.Count()));
  { una riga nuova: la chiave la dà la base, e l'oggetto la riceve }
  Article := TArticolo.Create();
  Article.Nome := 'Tè «verde» d''Assam';
  Article.PrezzoCent := 1250;
  Article.Peso := 0.25;
  Article.Attivo := True;
  Article.Grande := 5000000000;
  First := Articles.Save(Article);
  AssertTrue(First > 0);
  AssertEquals(Int(First), Article.Id);
  { con la chiave scelta da chi scrive }
  Article := TArticolo.Create();
  Article.Id := 40;
  Article.Nome := 'Caffè';
  Second := Articles.Save(Article);
  AssertEquals(40, Int(Second));
  AssertEquals(2, Int(Articles.Count()));
  { si rilegge com'era }
  Again := TArticolo.Create();
  AssertTrue(Articles.Get(First, Again));
  AssertEquals('Tè «verde» d''Assam|1250|0.25|si|5000000000',
    Again.Nome + '|' + IntToStr(Again.PrezzoCent) + '|' + FloatToStr(Again.Peso) + '|' + YesNo(Again.Attivo)
    + '|' + IntToStr(Again.Grande));
  AssertEquals(Int(First), Again.Id);
  AssertTrue(Articles.Exists(40));
  AssertFalse(Articles.Exists(41));
  { una chiave che non c'è: Get dice di no e non tocca l'oggetto, Load solleva }
  Again := TArticolo.Create();
  Again.Nome := 'intatto';
  AssertFalse(Articles.Get(41, Again));
  AssertEquals('intatto', Again.Nome);
  Message := '';
  try
    Articles.Load(41, Again);
  except
    on E: EPspNotFound do
      Message := E.Message;
  end;
  AssertEquals('TArticolo: nessuna riga con id = 41', Message);
  Articles.Load(40, Again);
  AssertEquals('Caffè|0|no', Again.Nome + '|' + IntToStr(Again.PrezzoCent) + '|' + YesNo(Again.Attivo));
  { tutte, in ordine di chiave }
  Everything := TList<TPspBean>.Create();
  Articles.FindAll(Everything);
  Names := '';
  for Index := 0 to Everything.Count - 1 do
    Names := Names + TArticolo(Everything[Index]).Nome + ';';
  AssertEquals('Tè «verde» d''Assam;Caffè;', Names);
  { una riga cambiata; due volte uguale (MySQL conta zero righe cambiate) resta un sì }
  Again.PrezzoCent := 300;
  Again.Attivo := True;
  Again.Nome := 'Caffè d''orzo';
  AssertTrue(Articles.Update(Again));
  AssertTrue(Articles.Update(Again));
  Article := TArticolo.Create();
  Articles.Load(40, Article);
  AssertEquals('Caffè d''orzo|300|si', Article.Nome + '|' + IntToStr(Article.PrezzoCent) + '|' + YesNo(Article.Attivo));
  { una riga che non c'è non si aggiorna }
  Article.Id := 77;
  Article.Nome := 'Orzo';
  AssertFalse(Articles.Update(Article));
  AssertEquals(2, Int(Articles.Count()));
  { SaveOrUpdate: la scrive se manca, la cambia se c'è }
  Articles.SaveOrUpdate(Article);
  AssertEquals(3, Int(Articles.Count()));
  Article.PrezzoCent := 90;
  Articles.SaveOrUpdate(Article);
  AssertEquals(3, Int(Articles.Count()));
  Again := TArticolo.Create();
  Articles.Load(77, Again);
  AssertEquals('Orzo|90', Again.Nome + '|' + IntToStr(Again.PrezzoCent));
  Article := TArticolo.Create();
  Article.Nome := 'Cicoria';
  Articles.SaveOrUpdate(Article);
  AssertTrue(Article.Id > 0);
  AssertEquals(4, Int(Articles.Count()));
  { un nome già preso: l'errore è quello dei DAO scritti a mano }
  Article := TArticolo.Create();
  Article.Nome := 'Orzo';
  Message := '';
  try
    Articles.Save(Article);
  except
    on E: EPspDuplicateKey do
      Message := 'già presente';
  end;
  AssertEquals('già presente', Message);
  AssertEquals(4, Int(Articles.Count()));
  { via una riga }
  AssertTrue(Articles.Delete(77));
  AssertFalse(Articles.Delete(77));
  AssertEquals(3, Int(Articles.Count()));
  { le date, una colonna col nome suo, una proprietà che non sta nella tabella }
  Delivery := TConsegna.Create();
  Delivery.Titolo := 'Pacco';
  Delivery.Nota := 'non si conserva';
  Delivery.Giorno := MakeDate(2024, 2, 29);
  Delivery.Alle := MakeTime(6, 45, 0);
  Delivery.Quando := MakeDateTime(MakeDate(2026, 12, 25), MakeTime(23, 59, 58));
  Delivery.Visto := MakeInstantUnix(86400);
  First := Deliveries.Save(Delivery);
  Read := TConsegna.Create();
  Deliveries.Load(First, Read);
  AssertEquals('Pacco||2024-02-29|06:45:00|2026-12-25 23:59:58|86400',
    Read.Titolo + '|' + Read.Nota + '|' + Read.Giorno.ToString() + '|' + Read.Alle.ToString() + '|'
    + ReplaceAll(Read.Quando.ToString(), 'T', ' ') + '|' + IntToStr(Read.Visto.ToUnixMillis() div 1000));
  { una data mai assegnata si conserva come NULL e si rilegge non assegnata }
  Delivery := TConsegna.Create();
  Delivery.Titolo := 'Senza giorno';
  Second := Deliveries.Save(Delivery);
  Session.Prepare('orm', 'select count(*) as empty_days from psp_prova_consegne where giorno is null and id = :id');
  Session.ParamInteger('id', Second);
  AssertEquals(1, Int(Session.FieldInt('empty_days')));
  Read := TConsegna.Create();
  Deliveries.Load(Second, Read);
  AssertEquals('Senza giorno|0', Read.Titolo + '|' + IntToStr(Read.Giorno.Year));
  Read.Giorno := MakeDate(2027, 1, 6);
  AssertTrue(Deliveries.Update(Read));
  Delivery := TConsegna.Create();
  Deliveries.Load(Second, Delivery);
  AssertEquals('2027-01-06', Delivery.Giorno.ToString());
  { zero e vuoto scritti come NULL, per le colonne che lo dichiarano; le altre restano 0 e '' }
  ArticleMapping().EmptyIsNull('PrezzoCent');
  PspDeclaredMapping('TArticolo').EmptyIsNull('Peso');
  Articles := TArticoloDao.Create(Session);
  Article := TArticolo.Create();
  Article.Nome := 'Senza prezzo';
  First := Articles.Save(Article);
  Session.Prepare('orm', 'select count(*) as found_rows from psp_prova_articoli where prezzo_cent is null and peso is null '
    + 'and grande = 0 and attivo = 0 and id = :id');
  Session.ParamInteger('id', First);
  AssertEquals(1, Int(Session.FieldInt('found_rows')));
  { letta e riscritta resta NULL; con un valore non lo è più }
  Again := TArticolo.Create();
  Articles.Load(First, Again);
  AssertEquals(0, Again.PrezzoCent);
  AssertTrue(Articles.Update(Again));
  Session.Prepare('orm', 'select count(*) as found_rows from psp_prova_articoli where prezzo_cent is null and id = :id');
  Session.ParamInteger('id', First);
  AssertEquals(1, Int(Session.FieldInt('found_rows')));
  Again.PrezzoCent := 5;
  AssertTrue(Articles.Update(Again));
  Session.Prepare('orm', 'select count(*) as found_rows from psp_prova_articoli where prezzo_cent = 5 and peso is null and id = :id');
  Session.ParamInteger('id', First);
  AssertEquals(1, Int(Session.FieldInt('found_rows')));
  (* una proprietà calcolata: la base la calcola a ogni lettura; il suo parametro si dà una volta *)
  Declared := ArticleMapping();
  Declared.Formula('Grande', '{alias}.prezzo_cent * :volte');
  Computed := TArticoloDao.Create(Session);
  Message := '';
  try
    Computed.Load(First, Again);
  except
    on E: EPspMapping do
      Message := E.Message;
  end;
  AssertEquals('formula: il parametro «volte» non ha un valore (si dà una volta per richiesta: FormulaInteger, FormulaText, FormulaDate)', Message);
  Computed.FormulaInteger('volte', 3);
  Computed.Load(First, Again);
  AssertEquals(15, Int(Again.Grande));
  AssertEquals(1, Int(Computed.CreateQuery('from TArticolo a where a.Grande = 15 and a.id = :id').SetInteger('id', First).Count()));
  { non si scrive: il numero messo nell'oggetto resta lì, la riga non cambia }
  Again.Grande := 99;
  AssertTrue(Computed.Update(Again));
  Computed.Load(First, Again);
  AssertEquals(15, Int(Again.Grande));
  { un filtro fisso: le righe che lascia fuori per la classe non ci sono, nemmeno per chiave }
  Declared := ArticleMapping();
  Declared.Where('PrezzoCent > :soglia');
  Computed := TArticoloDao.Create(Session);
  Computed.FormulaInteger('soglia', 100);
  AssertFalse(Computed.Get(First, Again));
  Computed.FormulaInteger('soglia', 1);
  AssertTrue(Computed.Get(First, Again));
  AssertEquals(1, Int(Computed.CreateQuery('from TArticolo a where a.id = :id').SetInteger('id', First).Count()));
  ArticleMapping();
  { all'avvio: le classi con una tabella contro la base vera }
  Beans := TPspBeanRegistry.Create();
  Beans.Provide(PspBeans().FindClass('TArticolo'));
  Beans.Provide(PspBeans().FindClass('TConsegna'));
  Beans.Provide(PspBeans().FindClass('TScadenza'));
  AssertEquals('', PspMappingProblem(Session, Beans));
  ArticleMapping().Column('Peso', 'peso_kg');
  AssertEquals('TArticolo: nella tabella psp_prova_articoli della base «orm» manca la colonna peso_kg', PspMappingProblem(Session, Beans));
  Declared := ArticleMapping();
  Declared.Column('Peso', 'peso_kg');
  Declared.Column('Nome', 'titolo');
  AssertEquals('TArticolo: nella tabella psp_prova_articoli della base «orm» mancano le colonne titolo, peso_kg', PspMappingProblem(Session, Beans));
  { la bozza di ciò che manca: una colonna per riga, col tipo di quella base }
  Draft := PspSchemaDraft(Session, Beans, 'orm');
  AssertEquals(2, Draft.Count);
  AssertEquals('alter table psp_prova_articoli add column titolo text', Draft[0]);
  AssertEquals(0, Pos('alter table psp_prova_articoli add column peso_kg ', Draft[1]));
  AssertEquals(0, PspSchemaDraft(Session, Beans, 'altra').Count);
  ArticleMapping().Key('Codice');
  AssertEquals('TArticolo: la chiave «Codice» non è una proprietà scrivibile della classe', PspMappingProblem(Session, Beans));
  ArticleMapping();
  Run(Session, 'drop table psp_prova_consegne');
  ArticleMapping().Column('Peso', 'peso_kg');
  { due mancanze: dette tutte e due, una per riga; della tabella anche il motivo della base }
  Message := PspMappingProblem(Session, Beans);
  AssertEquals(0, Pos('TArticolo: nella tabella psp_prova_articoli della base «orm» manca la colonna peso_kg' + #10
    + 'TConsegna: nella base «orm» manca la tabella psp_prova_consegne: ', Message));
  ArticleMapping();
  AssertEquals(0, Pos('create table psp_prova_consegne (id ', PspSchemaDraft(Session, Beans, 'orm')[0]));
  AssertEquals(1, PspSchemaDraft(Session, Beans, 'orm').Count);
  Run(Session, 'drop table psp_prova_articoli');
  Session.Finish();
end;

{ Una classe con proprietà della sezione public: per la tabella sono colonne come le altre (si
  salvano, si rileggono, fanno da esempio e da criterio), per il JSON non ci sono. }
procedure TOrmTests.StoredOnOneBase(const Address: string);
var
  Registry: TPspDbRegistry;
  Session: TPspDbSession;
  Accounts: TContoDao;
  Account, Read, Sample: TConto;
  Found: TList<TPspBean>;
  Declared: TPspMapping;
  First, Second: Int64;
  Json, Late: string;
begin
  PspResetMappings();
  Registry := TPspDbRegistry.Create();
  Registry.Add('orm', Address);
  Session := TPspDbSession.Create(Registry);
  Run(Session, 'drop table if exists psp_prova_conti');
  if Pos('postgres', Address) = 0 then
    Run(Session, 'create table psp_prova_conti (id serial primary key, titolare text, impronta text, tentativi integer, scadenza date)')
  else if Pos('mysql', Address) = 0 then
    Run(Session, 'create table psp_prova_conti (id integer auto_increment primary key, titolare varchar(190), impronta varchar(190), '
      + 'tentativi integer, scadenza date) default charset=utf8mb4')
  else
    Run(Session, 'create table psp_prova_conti (id integer primary key, titolare text, impronta text, tentativi integer, scadenza text)');
  Accounts := TContoDao.Create(Session);
  { le published, poi quelle della sezione public; non quella di sola lettura né la lista }
  AssertEquals('id, titolare, impronta, tentativi, scadenza', PspEntityPlan(TConto.Create()).ColumnList());
  Account := TConto.Create();
  Account.Titolare := 'Ada';
  Account.Impronta := 'x9-abc';
  Account.Tentativi := 2;
  Account.Scadenza := MakeDate(2027, 1, 31);
  First := Accounts.Save(Account);
  Read := TConto.Create();
  AssertTrue(Accounts.Get(First, Read));
  AssertEquals('Ada|x9-abc|2|2027-01-31', Read.Titolare + '|' + Read.Impronta + '|' + IntToStr(Read.Tentativi) + '|' + Read.Scadenza.ToString());
  { il JSON dell'oggetto letto dalla base non porta ciò che non si mostra }
  Json := PspJsonOf(Read);
  AssertTrue(Json, Pos('Ada', Json) >= 0);
  AssertTrue(Json, Pos('x9-abc', Json) < 0);
  AssertTrue(Json, Pos('2027', Json) < 0);
  { si cambiano }
  Read.Impronta := 'nuova';
  Read.Tentativi := 3;
  Accounts.Update(Read);
  Read := TConto.Create();
  AssertTrue(Accounts.Get(First, Read));
  AssertEquals('Ada|nuova|3', Read.Titolare + '|' + Read.Impronta + '|' + IntToStr(Read.Tentativi));
  { fanno da esempio, da criterio e da ordine }
  Account := TConto.Create();
  Account.Titolare := 'Bea';
  Account.Impronta := 'altra';
  Second := Accounts.Save(Account);
  Sample := TConto.Create();
  Sample.Impronta := 'nuova';
  Found := TList<TPspBean>.Create();
  Accounts.FindFiltered(TPspExample.Create(Sample), Found);
  AssertEquals(1, Found.Count);
  AssertEquals('Ada', TConto(Found[0]).Titolare);
  Found := TList<TPspBean>.Create();
  Accounts.FindFiltered(TPspExample.Create(nil).WhereInteger('Tentativi', pcGreaterOrEqual, 3), Found);
  AssertEquals(1, Found.Count);
  AssertEquals(Int(First), TConto(Found[0]).Id);
  Found := TList<TPspBean>.Create();
  Accounts.FindFiltered(TPspExample.Create(nil).OrderBy('Impronta'), Found);
  AssertEquals(2, Found.Count);
  AssertEquals(Int(Second), TConto(Found[0]).Id);
  { un DAO scritto a mano che legge la riga con MapRow riempie le stesse proprietà }
  Read := TConto.Create();
  AssertTrue(Accounts.ReadByHand(First, Read));
  AssertEquals('Ada|nuova|3|2027-01-31', Read.Titolare + '|' + Read.Impronta + '|' + IntToStr(Read.Tentativi) + '|' + Read.Scadenza.ToString());
  { «solo ciò che è elencato»: le altre proprietà non sono colonne, né lette né scritte }
  Declared := PspDeclareMapping('TConto');
  Declared.OnlyListed();
  Declared.Column('Titolare');
  Declared.Column('Impronta');
  Accounts := TContoDao.Create(Session);
  AssertEquals('id, titolare, impronta', PspEntityPlan(TConto.Create()).ColumnList());
  Read := TConto.Create();
  AssertTrue(Accounts.Get(First, Read));
  AssertEquals('Ada|nuova|0', Read.Titolare + '|' + Read.Impronta + '|' + IntToStr(Read.Tentativi));
  Read.Impronta := 'terza';
  Read.Tentativi := 99;
  Accounts.Update(Read);
  PspResetMappings();
  Accounts := TContoDao.Create(Session);
  Read := TConto.Create();
  AssertTrue(Accounts.Get(First, Read));
  AssertEquals('Ada|terza|3|2027-01-31', Read.Titolare + '|' + Read.Impronta + '|' + IntToStr(Read.Tentativi) + '|' + Read.Scadenza.ToString());
  { la versione (il blocco ottimistico), detta dal file del sito: i tentativi fanno da versione. Due
    leggono la stessa riga: il primo che scrive la porta alla versione dopo, il secondo è rifiutato }
  AssertEquals('', Loaded('<entity class="TConto"><version name="Tentativi"/></entity>'));
  Accounts := TContoDao.Create(Session);
  Account := TConto.Create();
  AssertTrue(Accounts.Get(First, Account));
  AssertTrue(Accounts.Get(First, Read));
  Account.Titolare := 'Prima';
  AssertTrue(Accounts.Update(Account));
  AssertEquals(4, Account.Tentativi);
  Read.Titolare := 'Seconda';
  Late := '';
  try
    Accounts.Update(Read);
  except
    on E: EPspStale do
      Late := E.Message;
  end;
  AssertEquals('TConto: la riga con id = ' + IntToStr(First) + ' è stata scritta da qualcun altro dopo la lettura (aveva la versione 3)', Late);
  Read := TConto.Create();
  AssertTrue(Accounts.Get(First, Read));
  AssertEquals('Prima|4', Read.Titolare + '|' + IntToStr(Read.Tentativi));
  { anche per un oggetto seguito: la sessione chiede la versione che l'oggetto porta }
  Account := TConto(Accounts.Require(First));
  Run(Session, 'update psp_prova_conti set tentativi = 9 where id = ' + IntToStr(First));
  Account.Titolare := 'Tardi';
  Late := '';
  try
    Accounts.Flush();
  except
    on E: EPspStale do
      Late := E.Message;
  end;
  AssertEquals('TConto: la riga con id = ' + IntToStr(First) + ' è stata scritta da qualcun altro dopo la lettura (aveva la versione 4)', Late);
  Accounts.Clear();
  { una classe che si legge soltanto: ogni scrittura è rifiutata, e la sessione non scrive }
  PspResetMappings();
  AssertEquals('', Loaded('<entity class="TConto" mutable="false"/>'));
  Accounts := TContoDao.Create(Session);
  Account := TConto(Accounts.Require(First));
  Account.Titolare := 'Mai scritto';
  AssertEquals(0, Accounts.Flush());
  Late := '';
  try
    Accounts.Update(Account);
  except
    on E: EPspMapping do
      Late := E.Message;
  end;
  AssertEquals('TConto si legge soltanto: Update è rifiutato', Late);
  Accounts.Clear();
  Read := TConto.Create();
  AssertTrue(Accounts.Get(First, Read));
  AssertEquals('Prima', Read.Titolare);
  { una versione che non può esserlo }
  PspResetMappings();
  AssertEquals('', Loaded('<entity class="TConto"><version name="Titolare"/></entity>'));
  AssertEquals('TConto: la versione «Titolare» dev''essere una colonna intera, non la chiave, mai NULL', PlanProblem(TConto.Create()));
  PspResetMappings();
  Run(Session, 'drop table psp_prova_conti');
  Session.Finish();
end;

{ La sessione delle entità: dentro una sessione dei dati la stessa riga è lo stesso oggetto, per
  ogni DAO; ciò che viene da Get e FindFiltered resta staccato. }
procedure TOrmTests.IdentityOnOneBase(const Address: string);
const
  Names: array[0..4] of string = ('Pane', 'Latte', 'Chiodi', 'Burro', 'Senza reparto');
  Departments: array[0..4] of Int = (1, 1, 2, 1, 0);
  Places: array[0..4] of Int = (3, 1, 1, 2, 0);
var
  Registry: TPspDbRegistry;
  Session, Another: TPspDbSession;
  Linked, Other, Elsewhere: TLegatoDao;
  Departments_: TRepartoDao;
  Article: TArticoloLegato;
  Department: TReparto;
  First, Second, Fifth: TPspBean;
  All, Some: TList<TPspBean>;
  Index: Int;
  Message: string;
begin
  PspResetMappings();
  Registry := TPspDbRegistry.Create();
  Registry.Add('orm', Address);
  Session := TPspDbSession.Create(Registry);
  Run(Session, 'drop table if exists psp_prova_legati');
  Run(Session, 'drop table if exists psp_prova_reparti');
  Run(Session, 'create table psp_prova_reparti (id integer primary key, nome varchar(80))');
  Run(Session, 'create table psp_prova_legati (id integer primary key, nome varchar(80), reparto_id integer, posto integer)');
  Linked := TLegatoDao.Create(Session);
  Other := TLegatoDao.Create(Session);
  Departments_ := TRepartoDao.Create(Session);
  for Index := 1 to 3 do
  begin
    Department := TReparto.Create();
    Department.Id := Index;
    Department.Nome := 'Reparto ' + IntToStr(Index);
    Departments_.Save(Department);
  end;
  for Index := 0 to 4 do
  begin
    Article := TArticoloLegato.Create();
    Article.Id := Index + 1;
    Article.Nome := Names[Index];
    Article.RepartoId := Departments[Index];
    Article.Posto := Places[Index];
    Linked.Save(Article);
  end;
  AssertEquals(0, PspEntitySession(Session).Count());
  { la stessa riga è lo stesso oggetto, anche chiesta a un altro DAO della stessa sessione }
  First := Linked.Find(1);
  AssertTrue(First <> nil);
  AssertTrue(Linked.Find(1) = First);
  AssertTrue(Other.Find(1) = First);
  AssertTrue(Linked.Require(1) = First);
  AssertTrue(Linked.Contains(First));
  AssertEquals(1, PspEntitySession(Session).Count());
  { ciò che viene da Load resta staccato }
  Article := TArticoloLegato.Create();
  Linked.Load(1, Article);
  AssertFalse(Linked.Contains(Article));
  { una riga che non c'è }
  AssertTrue(Linked.Find(99) = nil);
  Message := '';
  try
    Linked.Require(99);
  except
    on E: EPspNotFound do
      Message := E.Message;
  end;
  AssertEquals('TArticoloLegato: nessuna riga con id = 99', Message);
  { una ricerca dà gli stessi oggetti, e com'è adesso quello che la sessione segue già }
  TArticoloLegato(First).Nome := 'ritoccato';
  All := TList<TPspBean>.Create();
  Linked.Query(nil, All);
  AssertEquals(5, All.Count);
  AssertTrue(All[0] = First);
  AssertEquals('ritoccato', TArticoloLegato(All[0]).Nome);
  AssertEquals(5, PspEntitySession(Session).Count());
  AssertTrue(Linked.QueryFirst(TPspExample.Create(nil).WhereInteger('Id', pcEqual, 1)) = First);
  AssertTrue(Linked.QueryFirst(TPspExample.Create(nil).WhereInteger('Id', pcEqual, 99)) = nil);
  Some := TList<TPspBean>.Create();
  Linked.QuerySome(nil, 1, 2, Some);
  AssertEquals(2, Some.Count);
  AssertTrue(Some[0] = All[1]);
  AssertTrue(Some[1] = All[2]);
  { FindFiltered resta com'era: oggetti nuovi, letti dalla base }
  Some := TList<TPspBean>.Create();
  Linked.FindFiltered(nil, Some);
  AssertTrue(Some[0] <> First);
  AssertEquals('Pane', TArticoloLegato(Some[0]).Nome);
  { Refresh rilegge dalla base; una colonna NULL riporta la proprietà a vuota }
  AssertTrue(Linked.Refresh(First));
  AssertEquals('Pane', TArticoloLegato(First).Nome);
  Run(Session, 'update psp_prova_legati set nome = null, posto = 7 where id = 1');
  AssertEquals('Pane|3', TArticoloLegato(First).Nome + '|' + IntToStr(TArticoloLegato(First).Posto));
  AssertTrue(Linked.Refresh(First));
  AssertEquals('|7', TArticoloLegato(First).Nome + '|' + IntToStr(TArticoloLegato(First).Posto));
  { una riga tolta a mano: Refresh lo dice, e l'oggetto non è più seguito }
  Fifth := Linked.Find(5);
  Run(Session, 'delete from psp_prova_legati where id = 5');
  AssertFalse(Linked.Refresh(Fifth));
  AssertFalse(Linked.Contains(Fifth));
  AssertEquals('Senza reparto', TArticoloLegato(Fifth).Nome);
  AssertTrue(Linked.Find(5) = nil);
  { Evict: la sessione non lo segue più, e la riga si rilegge in un oggetto nuovo }
  Second := Linked.Find(2);
  Linked.Evict(Second);
  AssertFalse(Linked.Contains(Second));
  AssertTrue(Linked.Find(2) <> Second);
  { un oggetto non seguito non si rilegge }
  Message := '';
  try
    Linked.Refresh(Second);
  except
    on E: EPspMapping do
      Message := E.Message;
  end;
  AssertEquals('TLegatoDao.Refresh: l''oggetto non è seguito dalla sessione (lo è quello che viene da Find, Require, Query)', Message);
  { Clear dimentica tutto }
  Linked.Clear();
  AssertEquals(0, PspEntitySession(Session).Count());
  AssertFalse(Linked.Contains(First));
  { i legati di oggetti seguiti sono gli oggetti della sessione: lo stesso reparto per tutti }
  All := TList<TPspBean>.Create();
  Linked.Query(nil, All);
  AssertEquals(4, All.Count);
  Linked.LoadReferences(All, 'Reparto');
  AssertTrue(TArticoloLegato(All[0]).Reparto <> nil);
  AssertTrue(TArticoloLegato(All[0]).Reparto = TArticoloLegato(All[1]).Reparto);
  AssertTrue(TArticoloLegato(All[0]).Reparto = TArticoloLegato(All[3]).Reparto);
  AssertTrue(TArticoloLegato(All[0]).Reparto <> TArticoloLegato(All[2]).Reparto);
  AssertTrue(Departments_.Find(1) = TPspBean(TArticoloLegato(All[0]).Reparto));
  AssertEquals(6, PspEntitySession(Session).Count());
  { e la lista di un reparto seguito è fatta degli articoli che la sessione segue già }
  Department := TReparto(Departments_.Find(1));
  AssertEquals(3, Departments_.LoadChildren(Department, 'Articoli'));
  AssertTrue(TPspBean(Department.Articoli[0]) = Linked.Find(2));
  AssertTrue(TPspBean(Department.Articoli[1]) = Linked.Find(4));
  AssertTrue(TPspBean(Department.Articoli[2]) = Linked.Find(1));
  AssertEquals(6, PspEntitySession(Session).Count());
  { un'altra sessione dei dati (un'altra richiesta) ha oggetti suoi }
  Another := TPspDbSession.Create(Registry);
  Elsewhere := TLegatoDao.Create(Another);
  AssertTrue(Elsewhere.Find(1) <> Linked.Find(1));
  AssertEquals(1, PspEntitySession(Another).Count());
  Another.Finish();
  Run(Session, 'drop table psp_prova_legati');
  Run(Session, 'drop table psp_prova_reparti');
  Session.Finish();
  { a fine richiesta la sessione lascia andare i suoi oggetti }
  AssertTrue(Session.Attachment = nil);
end;

{ Dentro una transazione: cambia un oggetto seguito e lo cerca col valore nuovo (la ricerca scrive
  prima ciò che manca); alla conferma si scrive il resto. }
procedure TLegatoDao.RenameWork;
var
  Found: TList<TPspBean>;
begin
  TArticoloLegato(Require(1)).Nome := 'Pagnotta';
  Found := TList<TPspBean>.Create();
  Query(TPspExample.Create(nil).WhereText('Nome', pcEqual, 'Pagnotta'), Found);
  FoundInside := Found.Count;
  TArticoloLegato(Require(2)).Posto := 42;
end;

procedure TLegatoDao.RenameInTransaction;
begin
  InTransaction('orm', @RenameWork);
end;

procedure TLegatoDao.FailingWork;
begin
  TArticoloLegato(Require(1)).Nome := 'mai scritto';
  Flush();
  raise Exception.Create('lavoro fallito');
end;

procedure TLegatoDao.FailInTransaction;
begin
  InTransaction('orm', @FailingWork);
end;

{ Flush scrive ciò che è cambiato negli oggetti seguiti, e solo le colonne cambiate. }
procedure TOrmTests.FlushOnOneBase(const Address: string);
const
  Names: array[0..3] of string = ('Pane', 'Latte', 'Chiodi', 'Burro');
var
  Registry: TPspDbRegistry;
  Session: TPspDbSession;
  Linked: TLegatoDao;
  Article, Fresh: TArticoloLegato;
  Found: TList<TPspBean>;
  Index: Int;
  Message: string;
  Suspended: TPspDbSuspended;
begin
  PspResetMappings();
  Registry := TPspDbRegistry.Create();
  Registry.Add('orm', Address);
  Session := TPspDbSession.Create(Registry);
  Run(Session, 'drop table if exists psp_prova_legati');
  Run(Session, 'create table psp_prova_legati (id integer primary key, nome varchar(80), reparto_id integer, posto integer)');
  Linked := TLegatoDao.Create(Session);
  for Index := 0 to 3 do
  begin
    Article := TArticoloLegato.Create();
    Article.Id := Index + 1;
    Article.Nome := Names[Index];
    Article.RepartoId := 1;
    Article.Posto := Index;
    Linked.Save(Article);
  end;
  { nulla è cambiato: nulla da scrivere }
  Article := TArticoloLegato(Linked.Require(1));
  AssertEquals(0, Linked.Flush());
  AssertEquals('', PspEntitySession(Session).Unwritten());
  { cambia una colonna: si scrive quella sola (il posto, cambiato a mano nella base, resta) }
  Article.Nome := 'Pane nero';
  AssertEquals('TArticoloLegato 1 (Nome)', PspEntitySession(Session).Unwritten());
  Run(Session, 'update psp_prova_legati set posto = 9 where id = 1');
  AssertEquals(1, Linked.Flush());
  Fresh := TArticoloLegato.Create();
  Linked.Load(1, Fresh);
  AssertEquals('Pane nero|9', Fresh.Nome + '|' + IntToStr(Fresh.Posto));
  { scritto: un secondo Flush non scrive più }
  AssertEquals(0, Linked.Flush());
  AssertEquals('', PspEntitySession(Session).Unwritten());
  { due oggetti, più colonne; un valore rimesso com'era non è un cambio }
  Article.Nome := 'altro';
  Article.Nome := 'Pane nero';
  Article.RepartoId := 2;
  Article.Posto := 5;
  TArticoloLegato(Linked.Require(2)).Nome := 'Latte intero';
  TArticoloLegato(Linked.Require(3)).Posto := 2;
  AssertEquals('TArticoloLegato 1 (RepartoId, Posto); TArticoloLegato 2 (Nome)', PspEntitySession(Session).Unwritten());
  AssertEquals(2, Linked.Flush());
  Linked.Load(1, Fresh);
  AssertEquals('Pane nero|2|5', Fresh.Nome + '|' + IntToStr(Fresh.RepartoId) + '|' + IntToStr(Fresh.Posto));
  Linked.Load(2, Fresh);
  AssertEquals('Latte intero', Fresh.Nome);
  { un oggetto staccato non si scrive mai da solo }
  Fresh.Nome := 'staccato';
  AssertEquals(0, Linked.Flush());
  { Persist: la riga nasce subito, l'oggetto è seguito e i suoi cambi li scrive Flush }
  Article := TArticoloLegato.Create();
  Article.Id := 5;
  Article.Nome := 'Uova';
  Article.RepartoId := 1;
  AssertEquals(5, Linked.Persist(Article));
  AssertTrue(Linked.Contains(Article));
  AssertTrue(Linked.Find(Article.Id) = TPspBean(Article));
  AssertEquals(5, Linked.CountFiltered(nil));
  Article.Nome := 'Uova fresche';
  AssertEquals(1, Linked.Flush());
  Linked.Load(Article.Id, Fresh);
  AssertEquals('Uova fresche', Fresh.Nome);
  Message := '';
  try
    Linked.Persist(Article);
  except
    on E: EPspMapping do
      Message := E.Message;
  end;
  AssertEquals('TLegatoDao.Persist: l''oggetto è già seguito dalla sessione: ciò che cambia lo scrive Flush', Message);
  { Remove: la riga va via al Flush; da subito la sessione non lo dà più }
  Linked.Remove(Article);
  AssertFalse(Linked.Contains(Article));
  AssertTrue(Linked.Find(Article.Id) = nil);
  AssertEquals(5, Linked.CountFiltered(nil));
  AssertEquals('TArticoloLegato ' + IntToStr(Article.Id) + ' (da togliere)', PspEntitySession(Session).Unwritten());
  AssertEquals(1, Linked.Flush());
  AssertEquals(4, Linked.CountFiltered(nil));
  AssertEquals(0, Linked.Flush());
  { un oggetto non seguito non si toglie così }
  Message := '';
  try
    Linked.Remove(Fresh);
  except
    on E: EPspMapping do
      Message := E.Message;
  end;
  AssertEquals('TLegatoDao.Remove: l''oggetto non è seguito dalla sessione (lo è quello che viene da Find, Require, Query)', Message);
  { la chiave di un oggetto seguito non si cambia }
  Article := TArticoloLegato(Linked.Require(4));
  Article.Id := 40;
  Message := '';
  try
    Linked.Flush();
  except
    on E: EPspMapping do
      Message := E.Message;
  end;
  AssertEquals('TArticoloLegato: la chiave di un oggetto seguito non si cambia (era 4)', Message);
  Article.Id := 4;
  { una riga tolta da altri mentre l'oggetto cambiava: Flush lo dice }
  Article.Nome := 'Burro salato';
  Run(Session, 'delete from psp_prova_legati where id = 4');
  Message := '';
  try
    Linked.Flush();
  except
    on E: EPspNotFound do
      Message := E.Message;
  end;
  AssertEquals('TArticoloLegato: la riga con id = 4 non c''è più: ciò che è cambiato nell''oggetto non si può scrivere', Message);
  Linked.Evict(Article);
  { fuori da una transazione una ricerca non scrive nulla }
  TArticoloLegato(Linked.Require(3)).Nome := 'Viti';
  Found := TList<TPspBean>.Create();
  Linked.Query(TPspExample.Create(nil).WhereText('Nome', pcEqual, 'Viti'), Found);
  AssertEquals(0, Found.Count);
  Linked.Load(3, Fresh);
  AssertEquals('Chiodi', Fresh.Nome);
  TArticoloLegato(Linked.Require(3)).Nome := 'Chiodi';
  { dentro InTransaction: la ricerca trova ciò che è appena cambiato, e alla conferma si scrive tutto }
  Linked.RenameInTransaction();
  AssertEquals(1, Linked.FoundInside);
  AssertEquals('', PspEntitySession(Session).Unwritten());
  Linked.Load(1, Fresh);
  AssertEquals('Pagnotta', Fresh.Nome);
  Linked.Load(2, Fresh);
  AssertEquals(42, Fresh.Posto);
  { un lavoro che fallisce: la base torna com'era e la sessione dimentica i suoi oggetti }
  Article := TArticoloLegato(Linked.Require(1));
  Message := '';
  try
    Linked.FailInTransaction();
  except
    on E: Exception do
      Message := E.Message;
  end;
  AssertEquals('lavoro fallito', Message);
  AssertEquals(0, PspEntitySession(Session).Count());
  AssertFalse(Linked.Contains(Article));
  AssertEquals('Pagnotta', TArticoloLegato(Linked.Require(1)).Nome);
  { la base dei metodi [Transactional] di questo DAO è quella della sua classe }
  AssertEquals('orm', Linked.TransactionDatabase());
  { in una transazione di sola lettura la sessione non scrive, né prima di una ricerca né alla
    conferma: ciò che è cambiato resta da scrivere }
  Session.BeginReadOnly('orm');
  TArticoloLegato(Linked.Require(1)).Nome := 'Sola lettura';
  Found := TList<TPspBean>.Create();
  Linked.Query(TPspExample.Create(nil).WhereText('Nome', pcEqual, 'Sola lettura'), Found);
  AssertEquals(0, Found.Count);
  Session.Commit('orm');
  Linked.Load(1, Fresh);
  AssertEquals('Pagnotta', Fresh.Nome);
  { e una scrittura chiesta lì dentro è rifiutata }
  Session.BeginReadOnly('orm');
  Message := '';
  try
    Linked.Flush();
  except
    on E: Exception do
      Message := E.Message;
  end;
  Session.Rollback('orm');
  AssertEquals('DB.Execute: la transazione aperta su orm è di sola lettura: non si scrive', Message);
  Linked.Load(1, Fresh);
  AssertEquals('Pagnotta', Fresh.Nome);
  { una transazione indipendente (Suspend, come fa requires-new) ha oggetti suoi: ciò che è cambiato
    in quelli di fuori non lo scrive lei, e resta da scrivere a chi riprende }
  Session.BeginTransaction('orm');
  TArticoloLegato(Linked.Require(2)).Posto := 77;
  Suspended := Session.Suspend('orm');
  AssertEquals(0, PspEntitySession(Session).Count());
  Session.BeginTransaction('orm');
  AssertEquals(42, TArticoloLegato(Linked.Require(2)).Posto);
  Session.Commit('orm');
  Session.Resume(Suspended);
  AssertEquals(77, TArticoloLegato(Linked.Require(2)).Posto);
  Session.Rollback('orm');
  Linked.Load(2, Fresh);
  AssertEquals(42, Fresh.Posto);
  Run(Session, 'drop table psp_prova_legati');
  Session.Finish();
end;

{ La cascata: ciò che la sessione scrive di un oggetto lo scrive anche dei suoi legati. }
procedure TOrmTests.CascadeOnOneBase(const Address: string);
var
  Registry: TPspDbRegistry;
  Session: TPspDbSession;
  Linked: TLegatoDao;
  Departments: TRepartoDao;
  Department, Another: TReparto;
  Article, Fresh: TArticoloLegato;
  Rows: TList<TPspBean>;
  KeyColumn, Seen, Message: string;
  Index: Int;
  FirstKey, SecondKey: Int64;
begin
  PspResetMappings();
  AssertEquals('', Loaded('<entity class="TReparto"><children property="Articoli" by="RepartoId" order="Posto" cascade="all" orphans="delete"/></entity>'
    + '<entity class="TArticoloLegato"><reference property="Reparto" by="RepartoId" cascade="save"/></entity>'));
  Registry := TPspDbRegistry.Create();
  Registry.Add('orm', Address);
  Session := TPspDbSession.Create(Registry);
  KeyColumn := 'id integer primary key';
  if Pos('postgres', Address) = 0 then
    KeyColumn := 'id serial primary key'
  else if Pos('mysql', Address) = 0 then
    KeyColumn := 'id integer auto_increment primary key';
  Run(Session, 'drop table if exists psp_prova_legati');
  Run(Session, 'drop table if exists psp_prova_reparti');
  Run(Session, 'create table psp_prova_reparti (' + KeyColumn + ', nome varchar(80))');
  Run(Session, 'create table psp_prova_legati (' + KeyColumn + ', nome varchar(80), reparto_id integer, posto integer)');
  Linked := TLegatoDao.Create(Session);
  Departments := TRepartoDao.Create(Session);
  { un reparto nuovo coi suoi articoli: Persist scrive lui e loro, e loro ricevono la sua chiave }
  Department := TReparto.Create();
  Department.Nome := 'Alimentari';
  Department.Articoli := TList<TArticoloLegato>.Create();
  for Index := 1 to 3 do
  begin
    Article := TArticoloLegato.Create();
    Article.Nome := 'Articolo ' + IntToStr(Index);
    Article.Posto := Index;
    Department.Articoli.Add(Article);
  end;
  FirstKey := Departments.Persist(Department);
  AssertTrue(FirstKey > 0);
  AssertEquals(3, Linked.CountFiltered(nil));
  for Index := 0 to 2 do
  begin
    AssertTrue(Department.Articoli[Index].Id > 0);
    AssertEquals(FirstKey, Department.Articoli[Index].RepartoId);
    AssertTrue(Linked.Contains(Department.Articoli[Index]));
  end;
  AssertEquals(0, Departments.Flush());
  { un articolo cambiato, uno aggiunto, uno tolto dalla lista: un Flush solo }
  Department.Articoli[0].Nome := 'Articolo primo';
  SecondKey := Department.Articoli[1].Id;
  Department.Articoli.Delete(1);
  Article := TArticoloLegato.Create();
  Article.Nome := 'Articolo 4';
  Article.Posto := 4;
  Department.Articoli.Add(Article);
  AssertEquals(3, Departments.Flush());
  Rows := TList<TPspBean>.Create();
  Linked.FindFiltered(nil, Rows);
  Seen := '';
  for Index := 0 to Rows.Count - 1 do
    Seen := Seen + TArticoloLegato(Rows[Index]).Nome + ';';
  AssertEquals('Articolo primo;Articolo 3;Articolo 4;', Seen);
  AssertEquals(FirstKey, Article.RepartoId);
  Fresh := TArticoloLegato.Create();
  AssertFalse(Linked.Get(SecondKey, Fresh));
  AssertEquals(0, Departments.Flush());
  { un'altra richiesta: la lista si carica, e da lì la sessione sa che cosa c'è }
  Session.Finish();
  Session := TPspDbSession.Create(Registry);
  Linked := TLegatoDao.Create(Session);
  Departments := TRepartoDao.Create(Session);
  Department := TReparto(Departments.Require(FirstKey));
  { una lista mai caricata non è una lista svuotata: nulla va via }
  AssertEquals(0, Departments.Flush());
  AssertEquals(3, Linked.CountFiltered(nil));
  AssertEquals(3, Departments.LoadChildren(Department, 'Articoli'));
  Department.Articoli.Delete(0);
  AssertEquals(1, Departments.Flush());
  AssertEquals(2, Linked.CountFiltered(nil));
  { un oggetto staccato che ha già la sua riga, messo nella lista: si riscrive col legame }
  Another := TReparto.Create();
  Another.Nome := 'Ferramenta';
  SecondKey := Departments.Persist(Another);
  Fresh := TArticoloLegato.Create();
  AssertTrue(Linked.Get(Department.Articoli[0].Id, Fresh));
  Linked.Evict(Department.Articoli[0]);
  Department.Articoli.Delete(0);
  Departments.Evict(Department);
  Fresh.Nome := 'Spostato';
  Another.Articoli := TList<TArticoloLegato>.Create();
  Another.Articoli.Add(Fresh);
  AssertEquals(1, Departments.Flush());
  Article := TArticoloLegato.Create();
  Linked.Load(Fresh.Id, Article);
  AssertEquals('Spostato|' + IntToStr(SecondKey), Article.Nome + '|' + IntToStr(Article.RepartoId));
  { Reference con cascade: l'oggetto legato nuovo nasce, e la sua chiave va nel legame }
  Article := TArticoloLegato.Create();
  Article.Nome := 'Con reparto nuovo';
  Article.Reparto := TReparto.Create();
  Article.Reparto.Nome := 'Giardino';
  Linked.Persist(Article);
  AssertTrue(Article.Reparto.Id > 0);
  AssertEquals(Article.Reparto.Id, Article.RepartoId);
  AssertTrue(Departments.Contains(Article.Reparto));
  { il legame è stato messo dopo la nascita della riga: lo scrive Flush }
  AssertEquals(1, Linked.Flush());
  Fresh := TArticoloLegato.Create();
  Linked.Load(Article.Id, Fresh);
  AssertEquals(Article.Reparto.Id, Fresh.RepartoId);
  { cambiare l'oggetto legato cambia il legame }
  Article.Reparto := TReparto(Departments.Require(SecondKey));
  AssertEquals(1, Linked.Flush());
  Linked.Load(Article.Id, Fresh);
  AssertEquals(SecondKey, Fresh.RepartoId);
  { cascade «all»: tolto il reparto, vanno via i suoi articoli (anche quelli mai caricati) }
  AssertEquals(2, Linked.CountFiltered(TPspExample.Create(nil).WhereInteger('RepartoId', pcEqual, SecondKey)));
  Departments.Remove(Departments.Require(SecondKey));
  AssertEquals(1, Departments.Flush());
  AssertEquals(0, Linked.CountFiltered(TPspExample.Create(nil).WhereInteger('RepartoId', pcEqual, SecondKey)));
  AssertFalse(Linked.Contains(Article));
  AssertTrue(Departments.Find(SecondKey) = nil);
  Run(Session, 'drop table psp_prova_legati');
  Run(Session, 'drop table psp_prova_reparti');
  Session.Finish();
  { le dichiarazioni sbagliate }
  PspResetMappings();
  AssertEquals('sito.xml: <entity class="TReparto">: <children property="Articoli" by="RepartoId" cascade="tutto">: cascade «tutto»: vale «save» oppure «all»',
    Loaded('<entity class="TReparto"><children property="Articoli" by="RepartoId" cascade="tutto"/></entity>'));
  PspResetMappings();
  AssertEquals('sito.xml: <entity class="TReparto">: <children property="Articoli" by="RepartoId" orphans="keep">: orphans «keep»: vale solo «delete»',
    Loaded('<entity class="TReparto"><children property="Articoli" by="RepartoId" orphans="keep"/></entity>'));
  PspResetMappings();
  AssertEquals('', Loaded('<entity class="TArticoloLegato"><reference property="Reparto" by="RepartoId" cascade="all"/></entity>'));
  Message := '';
  try
    PspEntityPlan(TArticoloLegato.Create());
  except
    on E: EPspMapping do
      Message := E.Message;
  end;
  AssertEquals('TArticoloLegato.Reparto: per un oggetto legato (Reference) la cascata è solo «save»: togliere una riga non toglie quella a cui punta', Message);
  { una lista della sezione public (le pagine non la vedono) si dichiara come legame }
  PspResetMappings();
  AssertEquals('', Loaded('<entity class="TConto"><children property="Movimenti" by="RepartoId" cascade="save"/></entity>'));
  AssertEquals(1, PspEntityPlan(TConto.Create()).Links.Count);
  AssertTrue(PspEntityPlan(TConto.Create()).LinkOf('movimenti').Nested.Hidden);
  PspResetMappings();
  AssertEquals('', Loaded('<entity class="TReparto"><children property="Articoli" by="RepartoId" orphans="delete"/></entity>'));
  Message := '';
  try
    PspEntityPlan(TReparto.Create());
  except
    on E: EPspMapping do
      Message := E.Message;
  end;
  AssertEquals('TReparto.Articoli: «orphans» vale per una lista (Children) dichiarata con cascade', Message);
  PspResetMappings();
end;

{ Una classe con la chiave di testo: il reparto col nome per chiave, e gli articoli legati per nome. }
procedure TOrmTests.TextKeyOnOneBase(const Address: string);
var
  Registry: TPspDbRegistry;
  Session: TPspDbSession;
  Departments: TRepartoDao;
  Articles: TLegatoDao;
  Door: TPspEntitySession;
  Department, Read: TReparto;
  Article: TArticoloLegato;
  Found: TList<TPspBean>;
  Message: string;
  Index: Int;
begin
  PspResetMappings();
  Registry := TPspDbRegistry.Create();
  Registry.Add('orm', Address);
  Session := TPspDbSession.Create(Registry);
  Run(Session, 'drop table if exists psp_prova_legati');
  Run(Session, 'drop table if exists psp_prova_reparti');
  Run(Session, 'create table psp_prova_reparti (nome varchar(80) primary key, id integer)');
  Run(Session, 'create table psp_prova_legati (id integer primary key, nome varchar(80), reparto_id integer, posto integer)');
  { nel file del sito: <id name="Nome"/>; qui la stessa cosa detta in Pascal }
  PspDeclareMapping('TReparto').Table('psp_prova_reparti');
  PspDeclaredMapping('TReparto').Database('orm');
  PspDeclaredMapping('TReparto').Key('Nome');
  Departments := TRepartoDao.Create(Session);
  Articles := TLegatoDao.Create(Session);
  { la riga: la chiave la dà il programma }
  for Index := 1 to 3 do
  begin
    Department := TReparto.Create();
    Department.Nome := 'R' + IntToStr(Index);
    Department.Id := Index * 10;
    AssertEquals(0, Int(Departments.Save(Department)));
  end;
  Read := TReparto.Create();
  AssertTrue(Departments.GetByText('R2', Read));
  AssertEquals(20, Read.Id);
  AssertFalse(Departments.GetByText('R9', Read));
  AssertTrue(Departments.ExistsByText('R3'));
  Departments.LoadByText('R3', Read);
  AssertEquals(30, Read.Id);
  AssertEquals(3, Int(Departments.Count()));
  { i rifiuti, in italiano }
  Message := '';
  try
    Departments.Save(TReparto.Create());
  except
    on E: EPspMapping do
      Message := E.Message;
  end;
  AssertEquals('TReparto: la chiave «Nome» è un testo e la dà il programma: è vuota', Message);
  Message := '';
  try
    Departments.Find(1);
  except
    on E: EPspMapping do
      Message := E.Message;
  end;
  AssertEquals('TRepartoDao.Find: la chiave della classe è un testo: il metodo è FindByText', Message);
  Message := '';
  try
    Articles.FindByText('uno');
  except
    on E: EPspMapping do
      Message := E.Message;
  end;
  AssertEquals('TLegatoDao.FindByText: la chiave della classe è un numero: il metodo è quello senza «ByText»', Message);
  Message := '';
  try
    Departments.LoadByText('R9', Read);
  except
    on E: EPspNotFound do
      Message := E.Message;
  end;
  AssertEquals('TReparto: nessuna riga con nome = R9', Message);
  { la sessione: la stessa riga è lo stesso oggetto; Flush scrive la sola colonna cambiata }
  Department := TReparto(Departments.FindByText('R1'));
  AssertTrue(Departments.FindByText('R1') = Department);
  AssertTrue(Departments.RequireByText('R1') = Department);
  AssertTrue(Departments.FindByText('R9') = nil);
  Door := TPspEntitySession.Create(Session);
  AssertTrue(Door.GetByText('TReparto', 'R1') = Department);
  AssertTrue(Door.RequireByText('TReparto', 'R1') = Department);
  AssertTrue(Door.GetByText('TReparto', 'R9') = nil);
  AssertTrue(Door.CreateQuery('from TReparto r where r.Nome = :nome').SetText('nome', 'R1').First() = Department);
  Department.Id := 11;
  AssertEquals(1, Departments.Flush());
  Session.Prepare('orm', 'select id from psp_prova_reparti where nome = :nome');
  Session.ParamText('nome', 'R1');
  AssertEquals(11, Int(Session.FieldInt('id')));
  { un oggetto nuovo dato alla sessione, poi tolto }
  Department := TReparto.Create();
  Department.Nome := 'R4';
  AssertEquals(0, Int(Door.Persist(Department)));
  AssertTrue(Departments.FindByText('R4') = Department);
  Departments.Remove(Department);
  AssertEquals(1, Departments.Flush());
  AssertFalse(Departments.ExistsByText('R4'));
  AssertTrue(Departments.DeleteByText('R3'));
  AssertFalse(Departments.DeleteByText('R3'));
  Found := TList<TPspBean>.Create();
  Departments.FindAll(Found);
  AssertEquals(2, Found.Count);
  AssertEquals('R1', TReparto(Found[0]).Nome);
  Run(Session, 'drop table psp_prova_legati');
  Run(Session, 'drop table psp_prova_reparti');
  PspResetMappings();
end;

{ Le proprietà di un tipo enumerato: per le pagine e il JSON il nome del valore; nella tabella il
  nome (lo stato) o il numero (l'urgenza), come dice la mappatura. }
procedure TOrmTests.EnumsOnOneBase(const Address: string);
var
  Registry: TPspDbRegistry;
  Session: TPspDbSession;
  Files: TPraticaDao;
  First, Read: TPratica;
  Found: TList<TPspBean>;
  Args: TList<TPspValue>;
  Message: string;
begin
  PspResetMappings();
  Registry := TPspDbRegistry.Create();
  Registry.Add('orm', Address);
  Session := TPspDbSession.Create(Registry);
  Run(Session, 'drop table if exists psp_prova_pratiche');
  Run(Session, 'create table psp_prova_pratiche (id integer primary key, titolo varchar(80), stato varchar(40), urgenza integer)');
  { ---- per chi mostra: il nome, e si assegna col nome ---- }
  First := TPratica.Create();
  First.Id := 1;
  First.Titolo := 'Rimborso';
  First.Stato := spInAttesa;
  First.Urgenza := urAlta;
  AssertEquals('in attesa', PspBeanGet(First, 'Stato').Text);
  AssertEquals('{"Id":1,"Stato":"in attesa","Titolo":"Rimborso"}', PspJsonOf(First));
  PspBeanStore(First, PspBeanPersistentProperty(First, 'Stato'), PspText('CHIUSA'));
  AssertEquals(2, Ord(First.Stato));
  PspBeanStore(First, PspBeanPersistentProperty(First, 'Stato'), PspText(''));
  AssertEquals(0, Ord(First.Stato));
  Message := '';
  try
    PspBeanStore(First, PspBeanPersistentProperty(First, 'Stato'), PspText('persa'));
  except
    on E: Exception do
      Message := E.Message;
  end;
  AssertEquals('TPratica.Stato: «persa» non è un valore di TStatoPratica', Message);
  { un metodo che dà o riceve un valore enumerato: il nome anche lì }
  Args := TList<TPspValue>.Create();
  AssertEquals('in attesa', PspBeans().FindClass('TPratica').Wrap(First).Invoke('prossimo', Args, False).Text);
  Args.Add(PspText('chiusa'));
  PspBeans().FindClass('TPratica').Wrap(First).Invoke('porta', Args, False);
  AssertEquals(2, Ord(First.Stato));
  First.Stato := spInAttesa;
  { ---- nella tabella: il nome dello stato, il numero dell'urgenza ---- }
  Files := TPraticaDao.Create(Session);
  Files.Save(First);
  Session.Prepare('orm', 'select count(*) as found_rows from psp_prova_pratiche where stato = :stato and urgenza = 1');
  Session.ParamText('stato', 'in attesa');
  AssertEquals(1, Int(Session.FieldInt('found_rows')));
  Read := TPratica(Files.Find(1));
  AssertEquals(1, Ord(Read.Stato));
  AssertEquals(1, Ord(Read.Urgenza));
  { cambiate in un oggetto seguito: una update con le due colonne }
  Read.Stato := spChiusa;
  Read.Urgenza := urSubito;
  AssertEquals(1, Files.Flush());
  AssertEquals(0, Files.Flush());
  Session.Prepare('orm', 'select count(*) as found_rows from psp_prova_pratiche where stato = :stato and urgenza = 2');
  Session.ParamText('stato', 'chiusa');
  AssertEquals(1, Int(Session.FieldInt('found_rows')));
  { condizioni e query parlano della colonna: il nome, il numero }
  Found := TList<TPspBean>.Create();
  Files.FindFiltered(TPspExample.Create(nil).WhereText('Stato', ocEqual, 'chiusa').WhereInteger('Urgenza', ocEqual, 2), Found);
  AssertEquals(1, Found.Count);
  AssertEquals(1, Int(Files.CreateQuery('from TPratica p where p.Stato = :stato and p.Urgenza = 2').SetText('stato', 'chiusa').Count()));
  { ciò che nella tabella non è un valore del tipo è un errore che dice classe e proprietà }
  Session.Prepare('orm', 'update psp_prova_pratiche set stato = :stato');
  Session.ParamText('stato', 'smarrita');
  Session.Execute();
  Files.Clear();
  Message := '';
  try
    Files.Find(1);
  except
    on E: Exception do
      Message := E.Message;
  end;
  AssertEquals('TPratica.Stato: «smarrita» non è un valore di TStatoPratica', Message);
  { NULL è il primo valore }
  Run(Session, 'update psp_prova_pratiche set stato = null, urgenza = null');
  Files.Clear();
  Read := TPratica(Files.Find(1));
  AssertEquals(0, Ord(Read.Stato));
  AssertEquals(0, Ord(Read.Urgenza));
  { ---- il file del sito può dire l'altra forma: lo stato per numero ---- }
  Files.Clear();
  PspResetMappings();
  AssertEquals('', Loaded('<entity class="TPratica"><property name="Stato" enum="number" column="urgenza"/><skip property="Urgenza"/></entity>'));
  Run(Session, 'update psp_prova_pratiche set urgenza = 1');
  { un DAO nuovo: il piano della classe lo tiene il DAO }
  Files := TPraticaDao.Create(Session);
  Read := TPratica(Files.Find(1));
  AssertEquals(1, Ord(Read.Stato));
  PspResetMappings();
  AssertEquals('sito.xml: <entity class="TPratica">: <property name="Stato" enum="si">: enum: si scrive "name" (il nome del valore, in una colonna di testo) o "number" (il suo numero)',
    Loaded('<entity class="TPratica"><property name="Stato" enum="si"/></entity>'));
  PspResetMappings();
  AssertEquals('', Loaded('<entity class="TPratica"><property name="Titolo" enum="name"/></entity>'));
  AssertEquals('TPratica: la proprietà «Titolo» non è di un tipo enumerato: EnumByName ed EnumByNumber sono per quelle', PlanProblem(TPratica.Create()));
  PspResetMappings();
  Run(Session, 'drop table psp_prova_pratiche');
end;

procedure TOrmTests.EnumeratedProperties;
const
  Variables: array[0..2] of string = ('PSP_TEST_PG', 'PSP_TEST_MYSQL', 'PSP_TEST_MYSQL8');
var
  Index: Int;
begin
  EnumsOnOneBase(FFolder + '/orm.sqlite');
  for Index := 0 to 2 do
    if GetEnvironmentVariable(Variables[Index]) <> '' then
      EnumsOnOneBase(GetEnvironmentVariable(Variables[Index]));
end;

procedure TOrmTests.KeysOfText;
const
  Variables: array[0..2] of string = ('PSP_TEST_PG', 'PSP_TEST_MYSQL', 'PSP_TEST_MYSQL8');
var
  Index: Int;
begin
  TextKeyOnOneBase(FFolder + '/orm.sqlite');
  for Index := 0 to 2 do
    if GetEnvironmentVariable(Variables[Index]) <> '' then
      TextKeyOnOneBase(GetEnvironmentVariable(Variables[Index]));
end;

procedure TOrmTests.CascadeReachesTheLinked;
const
  Variables: array[0..2] of string = ('PSP_TEST_PG', 'PSP_TEST_MYSQL', 'PSP_TEST_MYSQL8');
var
  Index: Int;
begin
  CascadeOnOneBase(FFolder + '/orm.sqlite');
  for Index := 0 to 2 do
    if GetEnvironmentVariable(Variables[Index]) <> '' then
      CascadeOnOneBase(GetEnvironmentVariable(Variables[Index]));
end;

procedure TOrmTests.FlushWritesWhatChanged;
const
  Variables: array[0..2] of string = ('PSP_TEST_PG', 'PSP_TEST_MYSQL', 'PSP_TEST_MYSQL8');
var
  Index: Int;
begin
  FlushOnOneBase(FFolder + '/orm.sqlite');
  for Index := 0 to 2 do
    if GetEnvironmentVariable(Variables[Index]) <> '' then
      FlushOnOneBase(GetEnvironmentVariable(Variables[Index]));
end;

procedure TOrmTests.TheSameRowIsTheSameObject;
const
  Variables: array[0..2] of string = ('PSP_TEST_PG', 'PSP_TEST_MYSQL', 'PSP_TEST_MYSQL8');
var
  Index: Int;
begin
  IdentityOnOneBase(FFolder + '/orm.sqlite');
  for Index := 0 to 2 do
    if GetEnvironmentVariable(Variables[Index]) <> '' then
      IdentityOnOneBase(GetEnvironmentVariable(Variables[Index]));
end;

procedure TOrmTests.StoredButNotShown;
const
  Variables: array[0..2] of string = ('PSP_TEST_PG', 'PSP_TEST_MYSQL', 'PSP_TEST_MYSQL8');
var
  Index: Int;
begin
  StoredOnOneBase(FFolder + '/orm.sqlite');
  for Index := 0 to 2 do
    if GetEnvironmentVariable(Variables[Index]) <> '' then
      StoredOnOneBase(GetEnvironmentVariable(Variables[Index]));
end;

procedure TOrmTests.RowsByKey;
const
  Variables: array[0..2] of string = ('PSP_TEST_PG', 'PSP_TEST_MYSQL', 'PSP_TEST_MYSQL8');
var
  Index: Int;
begin
  OnOneBase(FFolder + '/orm.sqlite');
  for Index := 0 to 2 do
    if GetEnvironmentVariable(Variables[Index]) <> '' then
      OnOneBase(GetEnvironmentVariable(Variables[Index]));
end;

{ Le chiavi delle righe trovate, nell'ordine: '3,4,1'. }
function TOrmTests.Keys(Dao: TArticoloDao; Example: TPspExample): string;
var
  Found: TList<TPspBean>;
  Index: Int;
begin
  Found := TList<TPspBean>.Create();
  Dao.FindFiltered(Example, Found);
  Result := '';
  for Index := 0 to Found.Count - 1 do
  begin
    if Index > 0 then
      Result := Result + ',';
    Result := Result + IntToStr(TArticolo(Found[Index]).Id);
  end;
  AssertEquals(Found.Count, Int(Dao.CountFiltered(Example)));
end;

function TOrmTests.SearchProblem(Dao: TPspEntityDao; Example: TPspExample): string;
begin
  Result := '';
  try
    Dao.CountFiltered(Example);
    Dao.FindFiltered(Example, TList<TPspBean>.Create());
  except
    on E: EPspMapping do
      Result := E.Message;
  end;
end;

procedure TOrmTests.ByExampleOnOneBase(const Address: string);
const
  Names: array[0..4] of string = ('Tè verde', 'Tè nero', 'Caffè 100%', 'caffè d_orzo', 'Orzo');
  Prices: array[0..4] of Int = (1250, 900, 300, 300, 0);
  Weights: array[0..4] of Float64 = (0.25, 0.25, 0.5, 0, 0);
  Active: array[0..4] of Boolean = (True, False, True, True, False);
var
  Registry: TPspDbRegistry;
  Session: TPspDbSession;
  Articles: TArticoloDao;
  ByPrice: TArticoloPerPrezzoDao;
  Article, Wanted: TArticolo;
  Found: TList<TPspBean>;
  Table: TPspTable;
  Index: Int;
begin
  PspResetMappings();
  { il peso zero si conserva NULL: serve ai criteri «è NULL» }
  ArticleMapping().EmptyIsNull('Peso');
  Registry := TPspDbRegistry.Create();
  Registry.Add('orm', Address);
  Session := TPspDbSession.Create(Registry);
  CreateTables(Session, Address);
  Articles := TArticoloDao.Create(Session);
  for Index := 0 to 4 do
  begin
    Article := TArticolo.Create();
    Article.Id := Index + 1;
    Article.Nome := Names[Index];
    Article.PrezzoCent := Prices[Index];
    Article.Peso := Weights[Index];
    Article.Attivo := Active[Index];
    Articles.Save(Article);
  end;
  { senza esempio, o con un esempio vuoto: tutte, in ordine di chiave }
  AssertEquals('1,2,3,4,5', Keys(Articles, nil));
  AssertEquals('1,2,3,4,5', Keys(Articles, TPspExample.Create(TArticolo.Create())));
  AssertEquals('1,2,3,4,5', Keys(Articles, TPspExample.Create(nil)));
  { un testo: uguale, contenuto, all'inizio }
  Wanted := TArticolo.Create();
  Wanted.Nome := 'Tè nero';
  AssertEquals('2', Keys(Articles, TPspExample.Create(Wanted)));
  Wanted.Nome := 'Tè';
  AssertEquals('', Keys(Articles, TPspExample.Create(Wanted)));
  AssertEquals('1,2', Keys(Articles, TPspExample.Create(Wanted).Contains()));
  Wanted.Nome := 'CAFF';
  AssertEquals('3,4', Keys(Articles, TPspExample.Create(Wanted).Contains().IgnoreCase()));
  AssertEquals('3,4', Keys(Articles, TPspExample.Create(Wanted).StartsWith().IgnoreCase()));
  Wanted.Nome := 'orz';
  AssertEquals('4,5', Keys(Articles, TPspExample.Create(Wanted).Contains().IgnoreCase()));
  AssertEquals('5', Keys(Articles, TPspExample.Create(Wanted).StartsWith().IgnoreCase()));
  Wanted.Nome := 'ORZO';
  AssertEquals('5', Keys(Articles, TPspExample.Create(Wanted).IgnoreCase()));
  { i segni che in un like sarebbero jolly qui sono lettere }
  Wanted.Nome := '%';
  AssertEquals('3', Keys(Articles, TPspExample.Create(Wanted).Contains()));
  Wanted.Nome := '_';
  AssertEquals('4', Keys(Articles, TPspExample.Create(Wanted).Contains()));
  Wanted.Nome := 'x'' or 1 = 1 --';
  AssertEquals('', Keys(Articles, TPspExample.Create(Wanted).Contains()));
  { numeri e sì: tutte le condizioni insieme; zero e falso non contano }
  Wanted := TArticolo.Create();
  Wanted.PrezzoCent := 300;
  AssertEquals('3,4', Keys(Articles, TPspExample.Create(Wanted)));
  { (senza IgnoreCase le maiuscole contano o no secondo la base: MySQL di suo non ci bada) }
  Wanted.Nome := 'd_orzo';
  AssertEquals('4', Keys(Articles, TPspExample.Create(Wanted).Contains()));
  Wanted.PrezzoCent := 999;
  AssertEquals('', Keys(Articles, TPspExample.Create(Wanted).Contains()));
  AssertEquals('4', Keys(Articles, TPspExample.Create(Wanted).Contains().Exclude('prezzocent')));
  Wanted := TArticolo.Create();
  Wanted.Attivo := True;
  AssertEquals('1,3,4', Keys(Articles, TPspExample.Create(Wanted)));
  Wanted.Peso := 0.25;
  AssertEquals('1', Keys(Articles, TPspExample.Create(Wanted)));
  { con la chiave nell'esempio conta solo quella }
  Wanted.Id := 5;
  AssertEquals('5', Keys(Articles, TPspExample.Create(Wanted)));
  { i criteri aggiunti: anche lo zero e il falso, che l'esempio non sa dire }
  AssertEquals('5', Keys(Articles, TPspExample.Create(nil).WhereInteger('PrezzoCent', pcEqual, 0)));
  AssertEquals('2,5', Keys(Articles, TPspExample.Create(nil).WhereBoolean('Attivo', False)));
  AssertEquals('1,2', Keys(Articles, TPspExample.Create(nil).WhereInteger('PrezzoCent', pcGreaterOrEqual, 900)));
  AssertEquals('1', Keys(Articles, TPspExample.Create(nil).WhereInteger('PrezzoCent', pcGreater, 900)));
  AssertEquals('3,4,5', Keys(Articles, TPspExample.Create(nil).WhereInteger('PrezzoCent', pcLess, 900)));
  AssertEquals('2,3,4,5', Keys(Articles, TPspExample.Create(nil).WhereInteger('PrezzoCent', pcLessOrEqual, 900)));
  AssertEquals('1,2,5', Keys(Articles, TPspExample.Create(nil).WhereInteger('prezzocent', pcNotEqual, 300)));
  AssertEquals('3', Keys(Articles, TPspExample.Create(nil).WhereFloat('Peso', pcGreater, 0.3)));
  AssertEquals('1,2,3,4', Keys(Articles, TPspExample.Create(nil).WhereText('Nome', pcNotEqual, 'Orzo')));
  AssertEquals('1,2', Keys(Articles, TPspExample.Create(nil).WhereText('Nome', pcStartsWith, 'Tè')));
  AssertEquals('1', Keys(Articles, TPspExample.Create(nil).WhereText('Nome', pcContains, 'VERDE').IgnoreCase()));
  AssertEquals('4,5', Keys(Articles, TPspExample.Create(nil).WhereNull('Peso')));
  AssertEquals('1,2,3', Keys(Articles, TPspExample.Create(nil).WhereNotNull('Peso')));
  Wanted := TArticolo.Create();
  Wanted.Attivo := True;
  AssertEquals('3,4', Keys(Articles, TPspExample.Create(Wanted).WhereInteger('PrezzoCent', pcLess, 1000)));
  AssertEquals('4', Keys(Articles, TPspExample.Create(Wanted).WhereInteger('PrezzoCent', pcLess, 1000).WhereNull('Peso')));
  { l'ordine: più chiavi, e in fondo la chiave della tabella }
  AssertEquals('3,4,1,5,2', Keys(Articles, TPspExample.Create(nil).OrderByDescending('Attivo').OrderBy('PrezzoCent')));
  AssertEquals('5,4,3,2,1', Keys(Articles, TPspExample.Create(nil).OrderByDescending('Id')));
  AssertEquals('1,2,3,4,5', Keys(Articles, TPspExample.Create(nil).OrderByDescending('PrezzoCent')));
  { l'ordine che dice il DAO, quando chi cerca non ne dice uno }
  ByPrice := TArticoloPerPrezzoDao.Create(Session);
  AssertEquals('5,3,4,2,1', Keys(ByPrice, nil));
  AssertEquals('3,4,1', Keys(ByPrice, TPspExample.Create(Wanted)));
  AssertEquals('1,3,4', Keys(ByPrice, TPspExample.Create(Wanted).OrderBy('Id')));
  { alcune righe, la prima }
  Found := TList<TPspBean>.Create();
  Articles.FindSome(TPspExample.Create(nil).OrderByDescending('Attivo').OrderBy('PrezzoCent'), 1, 2, Found);
  AssertEquals(2, Found.Count);
  AssertEquals('4|1', IntToStr(TArticolo(Found[0]).Id) + '|' + IntToStr(TArticolo(Found[1]).Id));
  AssertEquals('caffè d_orzo|300|si', TArticolo(Found[0]).Nome + '|' + IntToStr(TArticolo(Found[0]).PrezzoCent) + '|'
    + YesNo(TArticolo(Found[0]).Attivo));
  Found := TList<TPspBean>.Create();
  Articles.FindSome(nil, 5, 10, Found);
  AssertEquals(0, Found.Count);
  Articles.FindSome(nil, 3, 10, Found);
  AssertEquals(2, Found.Count);
  Article := TArticolo.Create();
  AssertTrue(Articles.FindFirst(TPspExample.Create(Wanted).OrderByDescending('PrezzoCent'), Article));
  AssertEquals('1|Tè verde|1250', IntToStr(Article.Id) + '|' + Article.Nome + '|' + IntToStr(Article.PrezzoCent));
  AssertFalse(Articles.FindFirst(TPspExample.Create(nil).WhereInteger('PrezzoCent', pcGreater, 5000), Article));
  AssertEquals('Tè verde', Article.Nome);
  { una pagina per una tabella: il totale, l'ordine scelto da chi guarda, le righe della pagina }
  Table := TPspTable.Create();
  Table.Setup('/articoli', 2);
  Table.AddColumn('nome', 'Nome', True);
  Table.AddColumn('prezzocent', 'Prezzo', True);
  Table.Choose('prezzocent', True, 2);
  Found := TList<TPspBean>.Create();
  Articles.FindForTable(nil, Table, Found);
  AssertEquals('5|3|2', IntToStr(Table.Total) + '|' + IntToStr(Table.Pages) + '|' + IntToStr(Found.Count));
  AssertEquals('3|4', IntToStr(TArticolo(Found[0]).Id) + '|' + IntToStr(TArticolo(Found[1]).Id));
  Table.Choose('prezzocent', False, 1);
  Found := TList<TPspBean>.Create();
  Articles.FindForTable(TPspExample.Create(Wanted), Table, Found);
  AssertEquals('3|2|2', IntToStr(Table.Total) + '|' + IntToStr(Table.Pages) + '|' + IntToStr(Found.Count));
  AssertEquals('3|4', IntToStr(TArticolo(Found[0]).Id) + '|' + IntToStr(TArticolo(Found[1]).Id));
  Table.Choose('', False, 3);
  Found := TList<TPspBean>.Create();
  ByPrice.FindForTable(nil, Table, Found);
  AssertEquals('5|1|1', IntToStr(Table.Total) + '|' + IntToStr(Found.Count) + '|' + IntToStr(TArticolo(Found[0]).Id));
  { gli sbagli di chi scrive }
  AssertEquals('TArticoloDao: criterio: la classe TArticolo non ha una colonna per la proprietà «Colore»',
    SearchProblem(Articles, TPspExample.Create(nil).WhereText('Colore', pcEqual, 'rosso')));
  AssertEquals('TArticoloDao: criterio: la classe TArticolo non ha una colonna per la proprietà «Doppio»',
    SearchProblem(Articles, TPspExample.Create(nil).WhereInteger('Doppio', pcEqual, 2)));
  AssertEquals('TArticoloDao: il criterio sulla proprietà «PrezzoCent» di TArticolo ha un valore di un altro tipo',
    SearchProblem(Articles, TPspExample.Create(nil).WhereText('PrezzoCent', pcEqual, '300')));
  AssertEquals('TArticoloDao: «contiene» e «comincia con» valgono solo per i testi, non per la proprietà «PrezzoCent» di TArticolo',
    SearchProblem(Articles, TPspExample.Create(nil).WhereInteger('PrezzoCent', pcContains, 3)));
  AssertEquals('TArticoloDao.FindFiltered: questo DAO conserva TArticolo, non TConsegna',
    SearchProblem(Articles, TPspExample.Create(TConsegna.Create())));
  Found := TList<TPspBean>.Create();
  try
    Articles.FindFiltered(TPspExample.Create(nil).OrderBy('nome; drop table psp_prova_articoli'), Found);
    Fail('un ordinamento che non è una proprietà doveva essere rifiutato');
  except
    on E: EPspMapping do
      AssertEquals('TArticoloDao: ordinamento: la classe TArticolo non ha una colonna per la proprietà «nome; drop table psp_prova_articoli»', E.Message);
  end;
  try
    Articles.FindSome(nil, -1, 5, Found);
    Fail('righe negative dovevano essere rifiutate');
  except
    on E: EPspMapping do
      AssertEquals('TArticoloDao.FindSome: righe da saltare e da prendere non possono essere negative', E.Message);
  end;
  AssertEquals(5, Int(Articles.Count()));
  Run(Session, 'drop table psp_prova_articoli');
  Run(Session, 'drop table psp_prova_consegne');
  Session.Finish();
end;

procedure TOrmTests.RowsByExample;
const
  Variables: array[0..2] of string = ('PSP_TEST_PG', 'PSP_TEST_MYSQL', 'PSP_TEST_MYSQL8');
var
  Index: Int;
begin
  ByExampleOnOneBase(FFolder + '/esempi.sqlite');
  for Index := 0 to 2 do
    if GetEnvironmentVariable(Variables[Index]) <> '' then
      ByExampleOnOneBase(GetEnvironmentVariable(Variables[Index]));
end;

{ I nomi degli articoli di un reparto, nell'ordine della lista: 'Pane;Latte;'. }
function TOrmTests.LinkedNames(Department: TReparto): string;
var
  Index: Int;
begin
  Result := '';
  if Department.Articoli = nil then
    Exit('(nessuna lista)');
  for Index := 0 to Department.Articoli.Count - 1 do
    Result := Result + Department.Articoli[Index].Nome + ';';
end;

procedure TOrmTests.LinkedOnOneBase(const Address: string);
const
  Names: array[0..4] of string = ('Pane', 'Latte', 'Chiodi', 'Burro', 'Senza reparto');
  Departments: array[0..4] of Int = (1, 1, 2, 1, 0);
  Places: array[0..4] of Int = (3, 1, 1, 2, 0);
var
  Registry: TPspDbRegistry;
  Session: TPspDbSession;
  Linked: TLegatoDao;
  Departments_: TRepartoDao;
  Article: TArticoloLegato;
  Department: TReparto;
  Everything, All: TList<TPspBean>;
  Counts: TList<TPspCount>;
  Index: Int;
  Message, Seen: string;
  Beans: TPspBeanRegistry;
  Found: TList<TPspRow>;
  Classes, Script: TList<String>;
  Table: TPspTable;
  Example: TPspExample;
  Attempt: Int;

  { I nomi degli articoli di una lista, in fila. }
  function NamesOf(Articles: TList<TPspBean>): string;
  var
    Position: Int;
  begin
    Result := '';
    for Position := 0 to Articles.Count - 1 do
      Result := Result + TArticoloLegato(Articles[Position]).Nome + ';';
  end;

begin
  PspResetMappings();
  AssertEquals('', Loaded('<entity class="TArticoloLegato"><query name="delReparto">from TArticoloLegato a where a.Reparto.Nome = :nome</query></entity>'));
  Registry := TPspDbRegistry.Create();
  Registry.Add('orm', Address);
  Session := TPspDbSession.Create(Registry);
  Run(Session, 'drop table if exists psp_prova_legati');
  Run(Session, 'drop table if exists psp_prova_reparti');
  Run(Session, 'create table psp_prova_reparti (id integer primary key, nome varchar(80))');
  Run(Session, 'create table psp_prova_legati (id integer primary key, nome varchar(80), reparto_id integer, posto integer)');
  Linked := TLegatoDao.Create(Session);
  Departments_ := TRepartoDao.Create(Session);
  for Index := 1 to 3 do
  begin
    Department := TReparto.Create();
    Department.Id := Index;
    Department.Nome := 'Reparto ' + IntToStr(Index);
    Departments_.Save(Department);
  end;
  for Index := 0 to 4 do
  begin
    Article := TArticoloLegato.Create();
    Article.Id := Index + 1;
    Article.Nome := Names[Index];
    Article.RepartoId := Departments[Index];
    Article.Posto := Places[Index];
    Linked.Save(Article);
  end;
  { leggere una riga non legge i legati }
  Article := TArticoloLegato.Create();
  Linked.Load(1, Article);
  AssertTrue(Article.Reparto = nil);
  { l'oggetto legato, quando lo si chiede }
  AssertTrue(Linked.LoadReference(Article, 'Reparto'));
  AssertEquals('1|Reparto 1', IntToStr(Article.Reparto.Id) + '|' + Article.Reparto.Nome);
  { senza legame, o con un legame a una riga che non c'è: no, e la proprietà è vuota }
  Linked.Load(5, Article);
  AssertFalse(Linked.LoadReference(Article, 'reparto'));
  AssertTrue(Article.Reparto = nil);
  Article.RepartoId := 99;
  Article.Reparto := TReparto.Create();
  AssertFalse(Linked.LoadReference(Article, 'Reparto'));
  AssertTrue(Article.Reparto = nil);
  { per un elenco intero, con una lettura sola; ognuno ha un oggetto suo }
  Everything := TList<TPspBean>.Create();
  Linked.FindAll(Everything);
  Linked.LoadReferences(Everything, 'Reparto');
  Seen := '';
  for Index := 0 to Everything.Count - 1 do
    if TArticoloLegato(Everything[Index]).Reparto = nil then
      Seen := Seen + '-;'
    else
      Seen := Seen + TArticoloLegato(Everything[Index]).Reparto.Nome + ';';
  AssertEquals('Reparto 1;Reparto 1;Reparto 2;Reparto 1;-;', Seen);
  AssertTrue(TArticoloLegato(Everything[0]).Reparto <> TArticoloLegato(Everything[1]).Reparto);
  TArticoloLegato(Everything[0]).Reparto.Nome := 'cambiato';
  AssertEquals('Reparto 1', TArticoloLegato(Everything[1]).Reparto.Nome);
  Linked.LoadReferences(TList<TPspBean>.Create(), 'Reparto');
  { la lista dei legati, nell'ordine dichiarato (il posto), poi la chiave }
  Department := TReparto.Create();
  Departments_.Load(1, Department);
  AssertEquals('(nessuna lista)', LinkedNames(Department));
  AssertEquals(3, Departments_.LoadChildren(Department, 'Articoli'));
  AssertEquals('Latte;Burro;Pane;', LinkedNames(Department));
  AssertEquals('1|2', IntToStr(Department.Articoli[0].RepartoId) + '|' + IntToStr(Department.Articoli[0].Id));
  { una lista già piena non si ricarica }
  Message := '';
  try
    Departments_.LoadChildren(Department, 'Articoli');
  except
    on E: EPspMapping do
      Message := E.Message;
  end;
  AssertEquals('TRepartoDao.LoadChildren: la lista «Articoli» di TReparto ha già degli elementi: si carica in un oggetto appena letto', Message);
  { un reparto vuoto }
  Department := TReparto.Create();
  Departments_.Load(3, Department);
  AssertEquals(0, Departments_.LoadChildren(Department, 'Articoli'));
  { per un elenco intero }
  All := TList<TPspBean>.Create();
  Departments_.FindAll(All);
  Departments_.LoadChildrenOf(All, 'Articoli');
  AssertEquals('Latte;Burro;Pane;|Chiodi;|0', LinkedNames(TReparto(All[0])) + '|' + LinkedNames(TReparto(All[1])) + '|'
    + IntToStr(PspBeanItemCount(All[2], PspBeanNested(All[2])[0])));
  { Need: chiesto per un reparto seguito, caricato per i tre della stessa ricerca; poi c'è già,
    anche per quello trovato vuoto }
  All := TList<TPspBean>.Create();
  Departments_.Query(nil, All);
  AssertEquals(3, Departments_.Need(All[2], 'Articoli'));
  AssertEquals(0, Departments_.Need(All[0], 'Articoli'));
  AssertEquals(0, Departments_.Need(All[2], 'Articoli'));
  AssertEquals('Latte;Burro;Pane;|Chiodi;|0', LinkedNames(TReparto(All[0])) + '|' + LinkedNames(TReparto(All[1])) + '|'
    + IntToStr(PspBeanItemCount(All[2], PspBeanNested(All[2])[0])));
  { criteri e ordine attraverso il legame: «Reparto.Nome» unisce la tabella dei reparti }
  All := TList<TPspBean>.Create();
  Linked.FindFiltered(TPspExample.Create(nil).WhereText('Reparto.Nome', pcEqual, 'Reparto 1').OrderBy('Nome'), All);
  Seen := '';
  for Index := 0 to All.Count - 1 do
    Seen := Seen + TArticoloLegato(All[Index]).Nome + ';';
  AssertEquals('Burro;Latte;Pane;', Seen);
  All := TList<TPspBean>.Create();
  Linked.FindFiltered(TPspExample.Create(nil).WhereInteger('RepartoId', pcGreater, 0).OrderByDescending('Reparto.Nome').OrderBy('Nome'), All);
  Seen := '';
  for Index := 0 to All.Count - 1 do
    Seen := Seen + TArticoloLegato(All[Index]).Nome + ';';
  AssertEquals('Chiodi;Burro;Latte;Pane;', Seen);
  AssertEquals(1, Int(Linked.CountFiltered(TPspExample.Create(nil).WhereText('Reparto.Nome', pcContains, '2'))));
  { l'articolo senza reparto non c'è (inner join, come in Hibernate); con LeftJoin c'è, e lo si può chiedere }
  AssertEquals(0, Int(Linked.CountFiltered(TPspExample.Create(nil).WhereNull('Reparto.Nome'))));
  AssertEquals(1, Int(Linked.CountFiltered(TPspExample.Create(nil).LeftJoin('Reparto').WhereNull('Reparto.Nome'))));
  { il legame da solo e la chiave del legato sono la colonna dell'articolo: nessuna join, nessuna riga persa }
  AssertEquals(1, Int(Linked.CountFiltered(TPspExample.Create(nil).WhereInteger('Reparto', pcEqual, 0))));
  AssertEquals(1, Int(Linked.CountFiltered(TPspExample.Create(nil).WhereInteger('Reparto.Id', pcEqual, 2))));
  AssertEquals(5, Int(Linked.CountFiltered(TPspExample.Create(nil).OrderBy('Reparto.Id'))));
  Message := '';
  try
    Linked.FindFiltered(TPspExample.Create(nil).WhereText('Reparto.Articoli.Nome', pcEqual, 'x'), TList<TPspBean>.Create());
  except
    on E: EPspMapping do
      Message := E.Message;
  end;
  { più passi sono ammessi, ma non attraverso una lista }
  AssertEquals('TLegatoDao: criterio: «Reparto.Articoli.Nome» attraversa la lista «Articoli»: si attraversa solo un oggetto legato (Reference)', Message);
  { Fetch: il reparto arriva con ogni articolo, nella stessa istruzione; chi non ne ha resta senza }
  All := TList<TPspBean>.Create();
  Linked.FindFiltered(TPspExample.Create(nil).Fetch('Reparto').OrderBy('Nome'), All);
  Seen := '';
  for Index := 0 to All.Count - 1 do
    if TArticoloLegato(All[Index]).Reparto = nil then
      Seen := Seen + TArticoloLegato(All[Index]).Nome + '=-;'
    else
      Seen := Seen + TArticoloLegato(All[Index]).Nome + '=' + TArticoloLegato(All[Index]).Reparto.Nome + ';';
  AssertEquals('Burro=Reparto 1;Chiodi=Reparto 2;Latte=Reparto 1;Pane=Reparto 1;Senza reparto=-;', Seen);
  { Fetch con un ordine attraverso lo stesso legame: la join è una, quella interna; con LeftJoin chi non ha il reparto resta }
  All := TList<TPspBean>.Create();
  Linked.FindFiltered(TPspExample.Create(nil).Fetch('Reparto').OrderByDescending('Reparto.Nome').OrderBy('Nome'), All);
  AssertEquals('Chiodi;Burro;Latte;Pane;', NamesOf(All));
  All := TList<TPspBean>.Create();
  Linked.FindFiltered(TPspExample.Create(nil).LeftJoin('Reparto').Fetch('Reparto').OrderByDescending('Reparto.Nome').OrderBy('Nome'), All);
  AssertEquals(5, All.Count);
  { una pagina per una tabella ordinata per una colonna del legame: il totale è quello delle righe che l'elenco
    dà, nei due versi e con una pagina sola o più d'una; con LeftJoin sono tutte }
  for Attempt := 0 to 7 do
  begin
    Table := TPspTable.Create();
    if Attempt mod 2 = 0 then
      Table.Setup('/legati', 10)
    else
      Table.Setup('/legati', 2);
    Table.AddColumn('nome', 'Nome', True);
    Table.AddColumn('reparto', 'Reparto', True);
    All := TList<TPspBean>.Create();
    Index := 1;
    repeat
      Example := TPspExample.Create(nil).Fetch('Reparto').OrderBy('Nome');
      if Attempt >= 4 then
        Example.LeftJoin('Reparto');
      Table.Choose('reparto', (Attempt div 2) mod 2 = 1, Index);
      Linked.FindForTable(Example, Table, All);
      Index := Index + 1;
    until Index > Table.Pages;
    if Attempt >= 4 then
      AssertEquals('5|5', IntToStr(Table.Total) + '|' + IntToStr(All.Count))
    else if Attempt < 2 then
      AssertEquals('4|Burro;Latte;Pane;Chiodi;', IntToStr(Table.Total) + '|' + NamesOf(All))
    else
      AssertEquals('4|Chiodi;Burro;Latte;Pane;', IntToStr(Table.Total) + '|' + NamesOf(All));
  end;
  { per una colonna della classe non si perde nessuno, neanche senza LeftJoin }
  Table.Choose('nome', False, 1);
  All := TList<TPspBean>.Create();
  Linked.FindForTable(TPspExample.Create(nil).Fetch('Reparto'), Table, All);
  AssertEquals('5|Burro;Chiodi;', IntToStr(Table.Total) + '|' + NamesOf(All));
  { LeftJoin vuole un oggetto legato che c'è }
  AssertEquals('TLegatoDao: LeftJoin: «Vicini»: la classe TArticoloLegato non ha un oggetto legato «Vicini» (si dichiara con Reference)',
    SearchProblem(Linked, TPspExample.Create(nil).LeftJoin('Vicini')));
  Message := '';
  try
    Departments_.FindFiltered(TPspExample.Create(nil).Fetch('Articoli'), TList<TPspBean>.Create());
  except
    on E: EPspMapping do
      Message := E.Message;
  end;
  AssertEquals('TRepartoDao.Fetch: la classe TReparto non dichiara un oggetto legato «Articoli» (Reference nel metodo Mapping, <reference> nel file del sito)', Message);
  { «o»: un gruppo di alternative è una condizione fra le altre }
  All := TList<TPspBean>.Create();
  Linked.FindFiltered(TPspExample.Create(nil).WhereInteger('Posto', pcGreater, 0)
    .AnyOf(TPspExample.Create(nil).WhereText('Nome', pcStartsWith, 'Pa').WhereText('Reparto.Nome', pcEqual, 'Reparto 2')).OrderBy('Nome'), All);
  Seen := '';
  for Index := 0 to All.Count - 1 do
    Seen := Seen + TArticoloLegato(All[Index]).Nome + ';';
  AssertEquals('Chiodi;Pane;', Seen);
  Message := '';
  try
    Linked.FindFiltered(TPspExample.Create(nil).AnyOf(TPspExample.Create(nil).Fetch('Reparto')), TList<TPspBean>.Create());
  except
    on E: EPspMapping do
      Message := E.Message;
  end;
  AssertEquals('TLegatoDao: un gruppo di alternative (AnyOf) porta solo criteri: niente esempio, ordine, Fetch, LeftJoin o altri gruppi', Message);
  AssertEquals(Message, SearchProblem(Linked, TPspExample.Create(nil).AnyOf(TPspExample.Create(nil).LeftJoin('Reparto'))));
  { proiezioni: quanti articoli per reparto (chi non ne ha non c'è; con LeftJoin c'è, per primo), e le somme }
  Counts := TList<TPspCount>.Create();
  Linked.CountBy(nil, 'Reparto.Nome', Counts);
  Seen := '';
  for Index := 0 to Counts.Count - 1 do
    Seen := Seen + Counts[Index].Text() + '=' + IntToStr(Counts[Index].Count) + ';';
  AssertEquals('Reparto 1=3;Reparto 2=1;', Seen);
  Counts := TList<TPspCount>.Create();
  Linked.CountBy(TPspExample.Create(nil).LeftJoin('Reparto'), 'Reparto.Nome', Counts);
  Seen := '';
  for Index := 0 to Counts.Count - 1 do
    if Counts[Index].IsNull then
      Seen := Seen + '(nessuno)=' + IntToStr(Counts[Index].Count) + ';'
    else
      Seen := Seen + Counts[Index].Text() + '=' + IntToStr(Counts[Index].Count) + ';';
  AssertEquals('(nessuno)=1;Reparto 1=3;Reparto 2=1;', Seen);
  AssertEquals(7, Int(Linked.SumOf(nil, 'Posto')));
  AssertEquals(6, Int(Linked.SumOf(TPspExample.Create(nil).WhereText('Reparto.Nome', pcEqual, 'Reparto 1'), 'Posto')));
  AssertTrue(Abs(Linked.SumFloatOf(nil, 'Posto') - 7) < 0.0001);
  Message := '';
  try
    Linked.SumOf(nil, 'Nome');
  except
    on E: EPspMapping do
      Message := E.Message;
  end;
  AssertEquals('TLegatoDao.SumOf: la proprietà «Nome» di TArticoloLegato non è un numero del tipo chiesto', Message);
  Message := '';
  try
    Linked.FindFiltered(TPspExample.Create(nil).OrderBy('Vicini.Nome'), TList<TPspBean>.Create());
  except
    on E: EPspMapping do
      Message := E.Message;
  end;
  AssertEquals('TLegatoDao: ordinamento: «Vicini.Nome»: la classe TArticoloLegato non ha un oggetto legato «Vicini» (si dichiara con Reference)', Message);
  Message := '';
  try
    Departments_.FindFiltered(TPspExample.Create(nil).WhereText('Articoli.Nome', pcEqual, 'x'), TList<TPspBean>.Create());
  except
    on E: EPspMapping do
      Message := E.Message;
  end;
  AssertEquals('TRepartoDao: criterio: «Articoli.Nome» attraversa la lista «Articoli»: si attraversa solo un oggetto legato (Reference)', Message);
  { gli sbagli di chi scrive }
  Message := '';
  try
    Linked.LoadReference(Article, 'Vicini');
  except
    on E: EPspMapping do
      Message := E.Message;
  end;
  AssertEquals('TLegatoDao.LoadReference: la classe TArticoloLegato non dichiara un oggetto legato «Vicini» (Reference nel metodo Mapping, <reference> nel file del sito)', Message);
  Message := '';
  try
    Departments_.LoadChildren(Department, 'Nome');
  except
    on E: EPspMapping do
      Message := E.Message;
  end;
  AssertEquals('TRepartoDao.LoadChildren: la classe TReparto non dichiara una lista «Nome» (Children nel metodo Mapping, <children> nel file del sito)', Message);
  { all'avvio le due classi stanno in piedi; salvare non tocca i legati }
  Beans := TPspBeanRegistry.Create();
  Beans.Provide(PspBeans().FindClass('TArticoloLegato'));
  Beans.Provide(PspBeans().FindClass('TReparto'));
  AssertEquals('', PspMappingProblem(Session, Beans));
  Department := TReparto.Create();
  Departments_.Load(1, Department);
  Departments_.LoadChildren(Department, 'Articoli');
  Department.Articoli[0].Nome := 'non scritto';
  AssertTrue(Departments_.Update(Department));
  Linked.Load(2, Article);
  AssertEquals('Latte', Article.Nome);
  { molte chiavi: più letture, lo stesso risultato }
  Everything := TList<TPspBean>.Create();
  for Index := 1 to 450 do
  begin
    Article := TArticoloLegato.Create();
    Article.Id := 100 + Index;
    Article.RepartoId := 1 + (Index mod 3);
    Everything.Add(Article);
  end;
  Linked.LoadReferences(Everything, 'Reparto');
  AssertEquals('Reparto 2|Reparto 1', TArticoloLegato(Everything[0]).Reparto.Nome + '|' + TArticoloLegato(Everything[449]).Reparto.Nome);
  All := TList<TPspBean>.Create();
  for Index := 1 to 450 do
  begin
    Department := TReparto.Create();
    Department.Id := Index;
    All.Add(Department);
  end;
  Departments_.LoadChildrenOf(All, 'Articoli');
  AssertEquals('Latte;Burro;Pane;|Chiodi;|0', LinkedNames(TReparto(All[0])) + '|' + LinkedNames(TReparto(All[1])) + '|'
    + IntToStr(PspBeanItemCount(All[449], PspBeanNested(All[449])[0])));
  { ---- il linguaggio di query: classi e proprietà, non tabelle e colonne ---- }
  Everything := TList<TPspBean>.Create();
  Linked.CreateQuery('from TArticoloLegato a where a.Reparto.Nome = :nome order by a.Posto').SetText('nome', 'Reparto 1').List(Everything);
  Seen := '';
  for Index := 0 to Everything.Count - 1 do
    Seen := Seen + TArticoloLegato(Everything[Index]).Nome + ';';
  AssertEquals('Latte;Burro;Pane;', Seen);
  AssertEquals('Chiodi', TArticoloLegato(Linked.CreateQuery('from TArticoloLegato a join fetch a.Reparto where a.Nome like ''Chi%''').First()).Nome);
  AssertEquals(2, Int(Linked.CreateQuery('from TArticoloLegato a where a.Posto >= 2').Count()));
  { una lista chiesta con join fetch: i reparti coi loro articoli }
  Everything := TList<TPspBean>.Create();
  Departments_.CreateQuery('from TReparto r join fetch r.Articoli order by r.Nome').List(Everything);
  AssertEquals(2, Everything.Count);
  AssertEquals('Latte;Burro;Pane;', LinkedNames(TReparto(Everything[0])));
  { valori invece di oggetti: quanti articoli per reparto }
  Found := TList<TPspRow>.Create();
  Departments_.CreateQuery('select r.Nome, count(a) as quanti from TReparto r left join r.Articoli a group by r.Nome order by r.Nome').Rows(Found);
  Seen := '';
  for Index := 0 to Found.Count - 1 do
    Seen := Seen + Found[Index].AsText(0) + ':' + IntToStr(Found[Index].AsInteger(Found[Index].IndexOf('quanti'))) + '|';
  AssertEquals('Reparto 1:3|Reparto 2:1|Reparto 3:0|', Seen);
  { la query con un nome, dichiarata nel file del sito }
  AssertEquals(3, Int(Linked.NamedQuery('delReparto').SetText('nome', 'Reparto 1').Count()));
  { la sessione: una porta sola per tutte le classi; la stessa riga è lo stesso oggetto dei DAO }
  Everything := TList<TPspBean>.Create();
  PspEntitySession(Session).CreateQuery('from TReparto r where size(r.Articoli) >= :quanti').SetInteger('quanti', 2).List(Everything);
  AssertEquals(1, Everything.Count);
  AssertTrue(Everything[0] = Departments_.Find(1));
  AssertTrue(Linked.Session().Get('TReparto', 1) = Everything[0]);
  AssertTrue(Linked.Session().Get('TReparto', 77) = nil);
  AssertEquals(3, Int(Linked.Session().NamedQuery('TArticoloLegato', 'delReparto').SetText('nome', 'Reparto 1').Count()));
  Department := TReparto.Create();
  Department.Id := 9;
  Department.Nome := 'Reparto 9';
  AssertEquals(9, Int(Linked.Session().Persist(Department)));
  TReparto(Everything[0]).Nome := 'Reparto uno';
  AssertEquals(1, Linked.Session().Flush());
  AssertEquals(2, Int(Departments_.Session().CreateQuery('from TReparto r where r.Nome in (''Reparto uno'', ''Reparto 9'')').Count()));
  Linked.Session().Remove(Department);
  TReparto(Everything[0]).Nome := 'Reparto 1';
  AssertEquals(2, Linked.Session().Flush());
  Message := '';
  try
    Linked.Session().CreateQuery('from TNessuno n');
  except
    on E: EPspMapping do
      Message := E.Message;
  end;
  AssertEquals('query, colonna 6: non c''è una classe «TNessuno»', Message);
  { gli errori sono in italiano e dicono la colonna }
  Message := '';
  try
    Linked.CreateQuery('from TArticoloLegato a where a.Colore = 1');
  except
    on E: EPspMapping do
      Message := E.Message;
  end;
  AssertEquals('query, colonna 30: la classe TArticoloLegato non ha una proprietà «Colore»', Message);
  { ---- sottoquery: in, exists, un valore; dentro si nominano gli alias di fuori ---- }
  AssertTrue(Departments_.CreateQuery('from TReparto r where r.Articoli is not empty').Count() > 0);
  AssertEquals(Int(Departments_.CreateQuery('from TReparto r where r.Articoli is not empty').Count()),
    Int(Departments_.CreateQuery('from TReparto r where exists (from TArticoloLegato a where a.Reparto.id = r.id)').Count()));
  AssertEquals(Int(Departments_.CreateQuery('from TReparto r where r.Articoli is empty').Count()),
    Int(Departments_.CreateQuery('from TReparto r where not exists (select a.id from TArticoloLegato a where a.Reparto.id = r.id)').Count()));
  AssertEquals(Int(Departments_.CreateQuery('select distinct r from TReparto r join r.Articoli a where a.Posto >= :posto').SetInteger('posto', 2).Count()),
    Int(Departments_.CreateQuery('from TReparto r where r.id in (select a.Reparto.id from TArticoloLegato a where a.Posto >= :posto)').SetInteger('posto', 2).Count()));
  AssertTrue(Linked.CreateQuery('from TArticoloLegato a where a.Posto = (select max(x.Posto) from TArticoloLegato x)').Count() >= 1);
  AssertEquals(Int(Linked.CreateQuery('from TArticoloLegato a where a.Posto = (select max(x.Posto) from TArticoloLegato x)').Count()),
    Int(Linked.CreateQuery('from TArticoloLegato a join a.Reparto r with a.Posto = (select max(x.Posto) from TArticoloLegato x)').Count())
    + Int(Linked.CreateQuery('from TArticoloLegato a where a.Reparto.id is null and a.Posto = (select max(x.Posto) from TArticoloLegato x)').Count()));
  { tutte le righe della sottoquery, o qualcuna; e una sottoquery fra i valori di select }
  AssertEquals(Int(Linked.CreateQuery('from TArticoloLegato a where a.Posto = (select max(x.Posto) from TArticoloLegato x)').Count()),
    Int(Linked.CreateQuery('from TArticoloLegato a where a.Posto >= all (select x.Posto from TArticoloLegato x)').Count()));
  AssertEquals(Int(Departments_.CreateQuery('from TReparto r where r.Articoli is not empty').Count()),
    Int(Departments_.CreateQuery('from TReparto r where r.id = any (select a.Reparto.id from TArticoloLegato a)').Count()));
  Found := TList<TPspRow>.Create();
  Departments_.CreateQuery('select r.Nome, (select count(*) from TArticoloLegato a where a.Reparto.id = r.id) from TReparto r '
    + 'where r.id = :numero').SetInteger('numero', 1).Rows(Found);
  AssertEquals(1, Found.Count);
  AssertEquals(Int(Linked.CreateQuery('from TArticoloLegato a where a.Reparto.id = 1').Count()), Int(Found[0].AsInteger(1)));
  { oggetti confrontati come oggetti, per chiave; member of ed elements() }
  AssertEquals(Int(Departments_.CreateQuery('from TReparto r where r.Articoli is not empty').Count()),
    Int(Departments_.CreateQuery('from TReparto r where exists (from TArticoloLegato a where a.Reparto = r)').Count()));
  AssertEquals(Int(Departments_.CreateQuery('from TReparto r where r.Articoli is not empty').Count()),
    Int(Departments_.CreateQuery('from TReparto r where r in (select a.Reparto from TArticoloLegato a)').Count()));
  AssertEquals(Int(Linked.CreateQuery('from TArticoloLegato a where a.Reparto.id = 1').Count()),
    Int(Linked.CreateQuery('from TArticoloLegato a where a.Reparto = :reparto').SetInteger('reparto', 1).Count()));
  AssertEquals(Int(Linked.CreateQuery('from TArticoloLegato a where a.Reparto.id = 1').Count()),
    Int(Linked.CreateQuery('from TArticoloLegato a where exists (from TReparto r where a member of r.Articoli and r.id = 1)').Count()));
  AssertEquals(Int(Departments_.CreateQuery('from TReparto r where r.Articoli is not empty').Count()),
    Int(Departments_.CreateQuery('from TReparto r where exists elements(r.Articoli)').Count()));
  Message := '';
  try
    Departments_.CreateQuery('from TReparto r where r member of r.Articoli');
  except
    on E: EPspMapping do
      Message := E.Message;
  end;
  AssertEquals('query, colonna 23: TArticoloLegato e TReparto non vanno insieme', Message);
  { anche in «having» }
  Found := TList<TPspRow>.Create();
  Departments_.CreateQuery('select r.Nome from TReparto r left join r.Articoli a group by r.Nome '
    + 'having count(a) >= (select count(*) from TReparto x where x.id = 1)').Rows(Found);
  AssertEquals(Int(Departments_.CreateQuery('from TReparto r where size(r.Articoli) >= 1').Count()), Found.Count);
  Message := '';
  try
    Departments_.CreateQuery('from TReparto r where r.id in (select a.id, a.Posto from TArticoloLegato a)');
  except
    on E: EPspMapping do
      Message := E.Message;
  end;
  AssertEquals('query, colonna 32: una sottoquery usata come valore sceglie un valore solo («select x from …»)', Message);
  Message := '';
  try
    Departments_.CreateQuery('from TReparto r where exists (from TArticoloLegato a join fetch a.Reparto)');
  except
    on E: EPspMapping do
      Message := E.Message;
  end;
  AssertEquals('query, colonna 59: atteso una join senza «fetch» (una sottoquery non dà oggetti), trovato «fetch»', Message);
  Message := '';
  try
    Linked.NamedQuery('altra');
  except
    on E: EPspMapping do
      Message := E.Message;
  end;
  AssertEquals('TLegatoDao.NamedQuery: la classe TArticoloLegato non dichiara una query «altra» (NamedQuery nel metodo Mapping, <query> nel file del sito)',
    Message);
  { ---- lo schema dalle classi: le tabelle rifatte dalle istruzioni scritte dall'ORM ---- }
  Linked.Session().Clear();
  Run(Session, 'drop table psp_prova_legati');
  Run(Session, 'drop table psp_prova_reparti');
  Classes := TList<String>.Create();
  Classes.Add('TReparto');
  Classes.Add('TArticoloLegato');
  Script := PspSchemaScript(Session, 'orm', Classes);
  AssertEquals(3, Script.Count);
  AssertEquals('create index ix_psp_prova_legati_reparto_id on psp_prova_legati (reparto_id)', Script[2]);
  for Index := 0 to Script.Count - 1 do
    Run(Session, Script[Index]);
  Department := TReparto.Create();
  Department.Nome := 'Reparto nuovo';
  Departments_.Session().Persist(Department);
  AssertTrue(Department.Id > 0);
  Article := TArticoloLegato.Create();
  Article.Nome := 'Viti';
  Article.RepartoId := Department.Id;
  Article.Posto := 4;
  Linked.Session().Persist(Article);
  Linked.Session().Clear();
  AssertEquals('Viti del Reparto nuovo', TArticoloLegato(Linked.CreateQuery('from TArticoloLegato a join fetch a.Reparto where a.Posto = 4').First()).Nome
    + ' del ' + TArticoloLegato(Linked.CreateQuery('from TArticoloLegato a join fetch a.Reparto where a.Posto = 4').First()).Reparto.Nome);
  Message := '';
  try
    Classes.Add('TNessuno');
    PspSchemaScript(Session, 'orm', Classes);
  except
    on E: EPspMapping do
      Message := E.Message;
  end;
  AssertEquals('schema: «TNessuno» non è una classe conservata (nessuno la descrive, o non dichiara una tabella)', Message);
  Run(Session, 'drop table psp_prova_legati');
  Run(Session, 'drop table psp_prova_reparti');
  Session.Finish();
end;

procedure TOrmTests.LinkedRows;
const
  Variables: array[0..2] of string = ('PSP_TEST_PG', 'PSP_TEST_MYSQL', 'PSP_TEST_MYSQL8');
var
  Index: Int;
begin
  LinkedOnOneBase(FFolder + '/legati.sqlite');
  for Index := 0 to 2 do
    if GetEnvironmentVariable(Variables[Index]) <> '' then
      LinkedOnOneBase(GetEnvironmentVariable(Variables[Index]));
end;

{ Il messaggio di una query che non sta in piedi; '' se sta. }
function TOrmTests.QueryProblem(Dao: TPspEntityDao; const Text: string): string;
begin
  Result := '';
  try
    Dao.CreateQuery(Text);
  except
    on E: EPspMapping do
      Result := E.Message;
  end;
end;

{ Il linguaggio di query attraverso lo strato del motore: una lista come parametro, NULL, case e
  funzioni, oggetti fra i valori di select, update e delete con Execute (i costrutti uno per uno li
  prova la libreria); e più query messe insieme, sottoquery con un limite, più valori insieme. }
procedure TOrmTests.QueryLanguageOnOneBase(const Address: string);
const
  Names: array[0..4] of string = ('Pane', 'Latte', 'Chiodi', 'Burro', 'Senza reparto');
  Departments: array[0..4] of Int = (1, 1, 2, 1, 0);
  Places: array[0..4] of Int = (3, 1, 1, 2, 0);
  REFUSED = 'DB.Execute: la transazione aperta su orm è di sola lettura: non si scrive';
var
  Registry: TPspDbRegistry;
  Session: TPspDbSession;
  Linked: TLegatoDao;
  Warehouse: TRepartoDao;
  Article, Before: TArticoloLegato;
  Department: TReparto;
  Found: TList<TPspBean>;
  Rows: TList<TPspRow>;
  Numbers: TList<Int>;
  Texts: TList<String>;
  Index: Int;
  Message, Seen: string;
begin
  PspResetMappings();
  { una query con un nome può essere un update: si controlla all'avvio come le altre }
  AssertEquals('', Loaded('<entity class="TArticoloLegato"><query name="rinomina">update TArticoloLegato a set a.Nome = :nome where a.id = :numero</query></entity>'));
  Registry := TPspDbRegistry.Create();
  Registry.Add('orm', Address);
  Session := TPspDbSession.Create(Registry);
  Run(Session, 'drop table if exists psp_prova_legati');
  Run(Session, 'drop table if exists psp_prova_reparti');
  Run(Session, 'create table psp_prova_reparti (id integer primary key, nome varchar(80))');
  Run(Session, 'create table psp_prova_legati (id integer primary key, nome varchar(80), reparto_id integer, posto integer)');
  Linked := TLegatoDao.Create(Session);
  Warehouse := TRepartoDao.Create(Session);
  PspCheckLinks(PspEntityPlan(TArticoloLegato.Create()));
  for Index := 1 to 3 do
  begin
    Department := TReparto.Create();
    Department.Id := Index;
    Department.Nome := 'Reparto ' + IntToStr(Index);
    Warehouse.Save(Department);
  end;
  for Index := 0 to 4 do
  begin
    Article := TArticoloLegato.Create();
    Article.Id := Index + 1;
    Article.Nome := Names[Index];
    Article.RepartoId := Departments[Index];
    Article.Posto := Places[Index];
    Linked.Save(Article);
  end;
  { ---- una lista come parametro; vuota: «in» nessuna riga, «not in» tutte ---- }
  Numbers := TList<Int>.Create();
  AssertEquals(0, Int(Linked.CreateQuery('from TArticoloLegato a where a.id in :numeri').SetIntegers('numeri', Numbers).Count()));
  AssertEquals(5, Int(Linked.CreateQuery('from TArticoloLegato a where a.id not in :numeri').SetIntegers('numeri', Numbers).Count()));
  Numbers.Add(4);
  Numbers.Add(1);
  Numbers.Add(3);
  Found := TList<TPspBean>.Create();
  Linked.CreateQuery('from TArticoloLegato a where a.id in :numeri order by a.id').SetIntegers('numeri', Numbers).List(Found);
  Seen := '';
  for Index := 0 to Found.Count - 1 do
    Seen := Seen + TArticoloLegato(Found[Index]).Nome + ';';
  AssertEquals('Pane;Chiodi;Burro;', Seen);
  Texts := TList<String>.Create();
  Texts.Add('Latte');
  Texts.Add('L''altro');
  AssertEquals(1, Int(Linked.CreateQuery('from TArticoloLegato a where a.Nome in (:nomi)').SetTexts('nomi', Texts).Count()));
  { nessun valore: la condizione facoltativa }
  AssertEquals(5, Int(Linked.CreateQuery('from TArticoloLegato a where :nome is null or a.Nome = :nome').SetNull('nome').Count()));
  AssertEquals(1, Int(Linked.CreateQuery('from TArticoloLegato a where :nome is null or a.Nome = :nome').SetText('nome', 'Pane').Count()));
  { ---- case, una funzione, la divisione fra interi: gli stessi valori su ogni base ---- }
  Rows := TList<TPspRow>.Create();
  Linked.CreateQuery('select upper(a.Nome), case when a.Posto >= :alto then ''alto'' else ''basso'' end, a.Posto / 2 '
    + 'from TArticoloLegato a where a.id <= 3 order by a.id').SetInteger('alto', 2).Rows(Rows);
  Seen := '';
  for Index := 0 to Rows.Count - 1 do
    Seen := Seen + Rows[Index].AsText(0) + ':' + Rows[Index].AsText(1) + ':' + Rows[Index].AsText(2) + '|';
  AssertEquals('PANE:alto:1|LATTE:basso:0|CHIODI:basso:0|', Seen);
  { ---- oggetti fra i valori di select: seguiti dalla sessione, gli stessi dei DAO ---- }
  Rows := TList<TPspRow>.Create();
  Warehouse.CreateQuery('select r, count(a) as quanti from TReparto r left join r.Articoli a group by r order by r.Nome').Rows(Rows);
  Seen := '';
  for Index := 0 to Rows.Count - 1 do
    Seen := Seen + TReparto(Rows[Index].AsObject(0)).Nome + ':' + Rows[Index].AsText(Rows[Index].IndexOf('quanti')) + '|';
  AssertEquals('Reparto 1:3|Reparto 2:1|Reparto 3:0|', Seen);
  AssertTrue(Rows[0].AsObject(0) = Warehouse.Find(1));
  { l'oggetto legato da solo: List dà quelli. Il percorso è una inner join: chi non ha un reparto non dà una riga }
  Found := TList<TPspBean>.Create();
  Linked.CreateQuery('select a.Reparto from TArticoloLegato a where a.id >= 4 order by a.id').List(Found);
  AssertEquals(1, Found.Count);
  AssertTrue(Found[0] = Warehouse.Find(1));
  { con la left join scritta la dà, e l'oggetto è nil }
  Found := TList<TPspBean>.Create();
  Linked.CreateQuery('select r from TArticoloLegato a left join a.Reparto r where a.id >= 4 order by a.id').List(Found);
  AssertEquals(2, Found.Count);
  AssertTrue(Found[0] = Warehouse.Find(1));
  AssertTrue(Found[1] = nil);
  { ---- chi non ha l'oggetto legato («Senza reparto», l'articolo 5): con un percorso col punto sparisce, come in
    HQL, anche se il percorso è solo nell'ordine o in un ramo di «or»; il legame da solo non toglie nulla ---- }
  Found := TList<TPspBean>.Create();
  Linked.CreateQuery('from TArticoloLegato a order by a.Reparto.Nome, a.id').List(Found);
  Seen := '';
  for Index := 0 to Found.Count - 1 do
    Seen := Seen + TArticoloLegato(Found[Index]).Nome + ';';
  AssertEquals('Pane;Latte;Burro;Chiodi;', Seen);
  AssertEquals(1, Int(Linked.CreateQuery('from TArticoloLegato a where a.Reparto.Nome = :nome or a.Posto = 0').SetText('nome', 'Reparto 2').Count()));
  AssertEquals(0, Int(Linked.CreateQuery('from TArticoloLegato a where a.Reparto.Nome is null').Count()));
  AssertEquals(0, Linked.CreateQuery('update TArticoloLegato a set a.Nome = ''Perso'' where a.Reparto.Nome is null').Execute());
  AssertEquals(2, Int(Linked.CreateQuery('from TArticoloLegato a where a.Reparto.id = 2 or a.Posto = 0').Count()));
  { resta con la left join scritta e il suo alias }
  AssertEquals(2, Int(Linked.CreateQuery('from TArticoloLegato a left join a.Reparto r where r.Nome = :nome or a.Posto = 0').SetText('nome', 'Reparto 2').Count()));
  Found := TList<TPspBean>.Create();
  Linked.CreateQuery('from TArticoloLegato a left join a.Reparto r order by r.Nome, a.id').List(Found);
  AssertEquals(5, Found.Count);
  { la regola è la stessa coi criteri del DAO: sparisce, e con LeftJoin resta }
  Found := TList<TPspBean>.Create();
  Linked.FindFiltered(TPspExample.Create(nil).OrderBy('Reparto.Nome'), Found);
  AssertEquals(4, Found.Count);
  AssertEquals(4, Int(Linked.CountFiltered(TPspExample.Create(nil).OrderBy('Reparto.Nome'))));
  AssertEquals(1, Int(Linked.CountFiltered(TPspExample.Create(nil)
    .AnyOf(TPspExample.Create(nil).WhereText('Reparto.Nome', pcEqual, 'Reparto 2').WhereInteger('Posto', pcEqual, 0)))));
  Found := TList<TPspBean>.Create();
  Linked.FindFiltered(TPspExample.Create(nil).LeftJoin('Reparto').OrderBy('Reparto.Nome'), Found);
  AssertEquals(5, Found.Count);
  AssertEquals(2, Int(Linked.CountFiltered(TPspExample.Create(nil).LeftJoin('Reparto')
    .AnyOf(TPspExample.Create(nil).WhereText('Reparto.Nome', pcEqual, 'Reparto 2').WhereInteger('Posto', pcEqual, 0)))));
  { ---- più query messe insieme: di valori, e di oggetti (quelli della sessione) ---- }
  Rows := TList<TPspRow>.Create();
  Linked.CreateQuery('select a.Nome as nome from TArticoloLegato a where a.Posto >= :posto '
    + 'union select r.Nome from TReparto r where r.id = 3 order by nome').SetInteger('posto', 2).Rows(Rows);
  Seen := '';
  for Index := 0 to Rows.Count - 1 do
    Seen := Seen + Rows[Index].AsText(0) + ';';
  AssertEquals('Burro;Pane;Reparto 3;', Seen);
  Found := TList<TPspBean>.Create();
  Linked.CreateQuery('from TArticoloLegato a where a.Posto = 3 union from TArticoloLegato a where a.Reparto.Nome = :nome order by Nome')
    .SetText('nome', 'Reparto 1').List(Found);
  Seen := '';
  for Index := 0 to Found.Count - 1 do
    Seen := Seen + TArticoloLegato(Found[Index]).Nome + ';';
  AssertEquals('Burro;Latte;Pane;', Seen);
  AssertTrue(Found[2] = Linked.Require(1));
  { ---- una sottoquery col suo ordine e il suo limite; più valori insieme ---- }
  Found := TList<TPspBean>.Create();
  Linked.CreateQuery('from TArticoloLegato a where a.id in (select x.id from TArticoloLegato x order by x.Posto desc limit 2) order by a.id').List(Found);
  Seen := '';
  for Index := 0 to Found.Count - 1 do
    Seen := Seen + TArticoloLegato(Found[Index]).Nome + ';';
  AssertEquals('Pane;Burro;', Seen);
  { di ogni reparto, l'articolo col posto più alto }
  Found := TList<TPspBean>.Create();
  Linked.CreateQuery('from TArticoloLegato a where (a.RepartoId, a.Posto) in (select x.RepartoId, max(x.Posto) '
    + 'from TArticoloLegato x where x.RepartoId > 0 group by x.RepartoId) order by a.id').List(Found);
  Seen := '';
  for Index := 0 to Found.Count - 1 do
    Seen := Seen + TArticoloLegato(Found[Index]).Nome + ';';
  AssertEquals('Pane;Chiodi;', Seen);
  { la condizione di una join attraverso un altro legame: prima era un errore }
  AssertEquals(1, Int(Warehouse.CreateQuery('from TReparto r join r.Articoli a with a.Reparto.Nome = :nome').SetText('nome', 'Reparto 2').Count()));
  AssertEquals('query, colonna 29: «except all» non c''è: SQLite non lo ha',
    QueryProblem(Warehouse, 'select r.id from TReparto r except all select a.id from TArticoloLegato a'));
  AssertEquals('query, colonna 55: 2 valori confrontati con 3',
    QueryProblem(Linked, 'from TArticoloLegato a where (a.RepartoId, a.Posto) = (1, 2, 3)'));
  { ---- update: quante righe; la sessione dimentica gli oggetti di quella tabella ---- }
  Before := TArticoloLegato(Linked.Require(1));
  AssertEquals(3, Linked.CreateQuery('update TArticoloLegato a set a.Posto = a.Posto + :altri where a.Reparto.Nome = :nome')
    .SetInteger('altri', 10).SetText('nome', 'Reparto 1').Execute());
  AssertEquals(3, Before.Posto);
  AssertFalse(Linked.Contains(Before));
  AssertEquals(13, TArticoloLegato(Linked.Require(1)).Posto);
  AssertEquals(1, Linked.NamedQuery('rinomina').SetText('nome', 'Pagnotta').SetInteger('numero', 1).Execute());
  AssertEquals('Pagnotta', TArticoloLegato(Linked.Require(1)).Nome);
  { in una transazione ciò che manca si scrive prima, e la query lo trova }
  Session.BeginTransaction('orm');
  TArticoloLegato(Linked.Require(2)).Nome := 'Latte fresco';
  AssertEquals(1, Linked.Session().CreateQuery('update TArticoloLegato a set a.Posto = 20 where a.Nome = :nome').SetText('nome', 'Latte fresco').Execute());
  Session.Commit('orm');
  Before := TArticoloLegato(Linked.Require(2));
  AssertEquals('Latte fresco|20', Before.Nome + '|' + IntToStr(Before.Posto));
  { fuori, un cambiamento non scritto è un errore e non una perdita }
  Before.Nome := 'Latte intero';
  Message := '';
  try
    Linked.CreateQuery('delete from TArticoloLegato').Execute();
  except
    on E: EPspMapping do
      Message := E.Message;
  end;
  AssertEquals('TLegatoDao.Execute: TArticoloLegato 2 ha cambiamenti non ancora scritti, e la sessione sta per dimenticarlo: prima Flush, oppure tutto in una transazione', Message);
  Linked.Clear();
  AssertEquals(5, Int(Linked.Count()));
  { ---- delete ---- }
  AssertEquals(1, Warehouse.CreateQuery('delete from TReparto r where r.Articoli is empty').Execute());
  AssertEquals(2, Int(Warehouse.Count()));
  { ---- in sola lettura (è la transazione che apre [Transactional('read-only')]) si legge e non si
    scrive: lo stesso rifiuto di Save ---- }
  Session.BeginReadOnly('orm');
  Message := '';
  try
    Linked.CreateQuery('update TArticoloLegato a set a.Posto = 0').Execute();
  except
    on E: EPspDataError do
      Message := E.Message;
  end;
  AssertEquals(REFUSED, Message);
  Message := '';
  try
    Linked.CreateQuery('delete from TArticoloLegato').Execute();
  except
    on E: EPspDataError do
      Message := E.Message;
  end;
  AssertEquals(REFUSED, Message);
  Article := TArticoloLegato.Create();
  Article.Id := 50;
  Message := '';
  try
    Linked.Save(Article);
  except
    on E: EPspDataError do
      Message := E.Message;
  end;
  AssertEquals(REFUSED, Message);
  AssertEquals(5, Int(Linked.Count()));
  Session.Rollback('orm');
  AssertEquals(0, Int(Linked.CreateQuery('from TArticoloLegato a where a.Posto = 0 and a.id <= 4').Count()));
  { ---- gli errori nuovi, in italiano ---- }
  Message := '';
  try
    Linked.CreateQuery('from TArticoloLegato a').Execute();
  except
    on E: EPspMapping do
      Message := E.Message;
  end;
  AssertEquals('TLegatoDao: Execute vale per un «update» o un «delete»: questa query si legge con List, First, Rows o FirstRow', Message);
  Message := '';
  try
    Linked.CreateQuery('delete from TArticoloLegato').Count();
  except
    on E: EPspMapping do
      Message := E.Message;
  end;
  AssertEquals('TLegatoDao: la query è un «update» o un «delete»: si esegue con Execute, e non ha righe da leggere, da contare o da limitare', Message);
  AssertEquals('query, colonna 62: con «select distinct» l''ordine è una proprietà degli oggetti scelti, o di uno a cui sono legati: '
    + 'a.Nome può averne più d''uno per ciascuno (ci vuole «group by», con l''ordine per il suo min o max)',
    QueryProblem(Warehouse, 'select distinct r from TReparto r join r.Articoli a order by a.Nome'));
  { l'elenco delle funzioni lo dà la libreria }
  Message := QueryProblem(Linked, 'from TArticoloLegato a where capovolto(a.Nome) = :nome');
  AssertTrue(Message, Pos('query, colonna 30: funzione sconosciuta «capovolto» (ci sono ', Message) = 0);
  AssertTrue(Message, Pos('substring', Message) > 0);
  { le ultime due righe soltanto: la sottoquery legge la tabella da cui si cancella, che MySQL da
    solo rifiuta (nella bottega è la pulizia dei registri, che nessuna prova dal vivo fa partire) }
  AssertEquals(3, Linked.CreateQuery('delete from TArticoloLegato a where a.id <= (select max(latest.id) from TArticoloLegato latest) - :righe')
    .SetInteger('righe', 2).Execute());
  AssertEquals(2, Int(Linked.CreateQuery('from TArticoloLegato a where a.id >= 4').Count()));
  AssertEquals(2, Int(Linked.Count()));
  Run(Session, 'drop table psp_prova_legati');
  Run(Session, 'drop table psp_prova_reparti');
  Session.Finish();
end;

procedure TOrmTests.QueryLanguage;
const
  Variables: array[0..2] of string = ('PSP_TEST_PG', 'PSP_TEST_MYSQL', 'PSP_TEST_MYSQL8');
var
  Index: Int;
begin
  QueryLanguageOnOneBase(FFolder + '/query.sqlite');
  for Index := 0 to 2 do
    if GetEnvironmentVariable(Variables[Index]) <> '' then
      QueryLanguageOnOneBase(GetEnvironmentVariable(Variables[Index]));
end;

{ Ogni messaggio di pasbernate ha il suo testo italiano, con le stesse parti: uno che manca uscirebbe
  in inglese. L'elenco dei codici la libreria non lo dà: si legge nel suo sorgente, dove build.sh l'ha
  preso (PASBERNATE_SRC, oppure la cartella degli strumenti). }
procedure TOrmTests.EveryMessageIsInItalian;
const
  ADDED = 'GEnglish.Add(''';
var
  Folder, Source, Fault, English, Italian, Missing: string;
  Texts: TPspOrmTexts;
  Parts: TList<String>;
  Start, Finish, Number, Faults: Int;
begin
  Folder := GetEnvironmentVariable('PASBERNATE_SRC');
  if Folder = '' then
  begin
    Folder := GetEnvironmentVariable('PSP_TOOLS');
    if Folder = '' then
      Folder := GetEnvironmentVariable('HOME') + '/.cache/psp';
    Folder := Folder + '/pasbernate';
  end;
  Source := PspReadFile(Folder + '/src/main/pascal/pasbernate.faults.pas');
  AssertTrue('non si legge pasbernate.faults.pas in ' + Folder, Source <> '');
  Texts := TPspOrmTexts.Create();
  Parts := TList<String>.Create();
  for Number := 1 to 9 do
    Parts.Add('<' + IntToStr(Number) + '>');
  Missing := '';
  Faults := 0;
  Start := Pos(ADDED, Source);
  while Start >= 0 do
  begin
    Source := Copy(Source, Start + Length(ADDED), Length(Source) - Start - Length(ADDED));
    Fault := Copy(Source, 0, Pos('''', Source));
    { il testo inglese finisce con la chiamata: dentro non c'è mai «');» }
    Finish := Pos(''');', Source);
    English := Copy(Source, 0, Finish);
    Italian := Texts.Compose(Fault, Parts);
    if Italian = '' then
      Missing := Missing + Fault + ' '
    else
      for Number := 1 to 9 do
        if (Pos('%' + IntToStr(Number), English) >= 0) <> (Pos('<' + IntToStr(Number) + '>', Italian) >= 0) then
          Missing := Missing + Fault + '(%' + IntToStr(Number) + ') ';
    Faults := Faults + 1;
    Start := Pos(ADDED, Source);
  end;
  AssertEquals('', Missing);
  AssertTrue('i messaggi letti sono ' + IntToStr(Faults), Faults > 100);
end;

procedure TOrmTests.LinksThatDoNotStand;
var
  Found: TPspEntityPlan;
  Problem: string;
begin
  { le due classi dicono i loro legami da sé }
  Found := PspEntityPlan(TArticoloLegato.Create());
  AssertEquals('id, nome, reparto_id, posto', Found.ColumnList());
  AssertEquals('1|Reparto|RepartoId|no', IntToStr(Found.Links.Count) + '|' + Found.Links[0].Nested.Name + '|' + Found.Links[0].By + '|'
    + YesNo(Found.Links[0].IsList));
  Found := PspEntityPlan(TReparto.Create());
  AssertEquals('Articoli|RepartoId|Posto|si', Found.Links[0].Nested.Name + '|' + Found.Links[0].By + '|' + Found.Links[0].OrderBy + '|'
    + YesNo(Found.Links[0].IsList));
  PspCheckLinks(Found);
  { dal file del sito, che vince sulla classe proprietà per proprietà }
  AssertEquals('', Loaded('<entity class="TReparto"><children property="Articoli" by="RepartoId" order="Nome"/></entity>'
    + '<entity class="TArticoloLegato"><reference property="Reparto" by="Posto"/></entity>'));
  AssertEquals('Nome', PspEntityPlan(TReparto.Create()).Links[0].OrderBy);
  AssertEquals('Posto', PspEntityPlan(TArticoloLegato.Create()).Links[0].By);
  PspResetMappings();
  AssertEquals('sito.xml: <entity class="TReparto">: <children property="Articoli">: manca l''attributo «by»',
    Loaded('<entity class="TReparto"><children property="Articoli"/></entity>'));
  PspResetMappings();
  AssertEquals('sito.xml: <entity class="TReparto">: <reference property="Articoli" by="Id" order="Nome">: attributo sconosciuto «order» (ammessi: property by cascade foreign-key)',
    Loaded('<entity class="TReparto"><reference property="Articoli" by="Id" order="Nome"/></entity>'));
  { le dichiarazioni che non stanno in piedi }
  PspResetMappings();
  PspDeclareMapping('TReparto').Reference('Articoli', 'Id');
  AssertEquals('TReparto: la proprietà «Articoli» è una lista, non un oggetto: si dichiara con Children', PlanProblem(TReparto.Create()));
  PspDeclareMapping('TArticoloLegato').Children('Reparto', 'Id');
  AssertEquals('TArticoloLegato: la proprietà «Reparto» è un oggetto, non una lista: si dichiara con Reference', PlanProblem(TArticoloLegato.Create()));
  PspDeclareMapping('TArticoloLegato').Reference('Nome', 'RepartoId');
  AssertEquals('TArticoloLegato: la classe non ha una proprietà «Nome» che sia un oggetto o una lista di oggetti del sito',
    PlanProblem(TArticoloLegato.Create()));
  PspDeclareMapping('TArticoloLegato').Reference('Reparto', 'Colore');
  AssertEquals('TArticoloLegato.Reparto: il legame «Colore» non è una proprietà intera o di testo con una colonna della classe',
    PlanProblem(TArticoloLegato.Create()));
  { un legame di testo verso una classe con la chiave intera: la classe da sola sta in piedi, lo si vede guardando l'altra }
  PspResetMappings();
  PspDeclareMapping('TArticoloLegato').Reference('Reparto', 'Nome');
  AssertEquals('', PlanProblem(TArticoloLegato.Create()));
  Problem := '';
  try
    PspCheckLinks(PspEntityPlan(TArticoloLegato.Create()));
  except
    on E: EPspMapping do
      Problem := E.Message;
  end;
  AssertEquals('TArticoloLegato.Reparto: il legame «Nome» e la chiave della classe TReparto non sono dello stesso tipo (numero, testo)', Problem);
  { il legame di una lista sta nell'altra classe: lo si vede guardando fino in fondo }
  PspResetMappings();
  PspDeclareMapping('TReparto').Children('Articoli', 'Nome');
  Problem := '';
  try
    PspCheckLinks(PspEntityPlan(TReparto.Create()));
  except
    on E: EPspMapping do
      Problem := E.Message;
  end;
  AssertEquals('TReparto.Articoli: il legame «Nome» della classe TArticoloLegato e la chiave di TReparto non sono dello stesso tipo (numero, testo)', Problem);
  PspDeclareMapping('TReparto').Children('Articoli', 'RepartoId', 'Colore');
  Problem := '';
  try
    PspCheckLinks(PspEntityPlan(TReparto.Create()));
  except
    on E: EPspMapping do
      Problem := E.Message;
  end;
  AssertEquals('TReparto.Articoli: l''ordine «Colore» non è una proprietà con una colonna della classe TArticoloLegato', Problem);
  { una classe legata che non ha una tabella }
  PspResetMappings();
  PspDeclareMapping('TArticoloLegato').Children('Vicini', 'RepartoId');
  PspCheckLinks(PspEntityPlan(TArticoloLegato.Create()));
  { (PspDeclareMapping rifà la dichiarazione da capo: le due cose si dicono sulla stessa) }
  PspDeclareMapping('TArticoloLegato').Skip('Posto');
  PspDeclaredMapping('TArticoloLegato').Children('Vicini', 'Posto');
  Problem := '';
  try
    PspCheckLinks(PspEntityPlan(TArticoloLegato.Create()));
  except
    on E: EPspMapping do
      Problem := E.Message;
  end;
  AssertEquals('TArticoloLegato.Vicini: il legame «Posto» non è una proprietà intera o di testo con una colonna della classe TArticoloLegato', Problem);
end;

{ Lo schema di quelle classi su SQLite, un'istruzione per riga. }
function TOrmTests.ScriptOf(const ClassNames: array of string): string;
var
  Registry: TPspDbRegistry;
  Session: TPspDbSession;
  Classes, Script: TList<String>;
  Index: Int;
begin
  Registry := TPspDbRegistry.Create();
  Registry.Add('orm', FFolder + '/schema.sqlite');
  Session := TPspDbSession.Create(Registry);
  Classes := TList<String>.Create();
  for Index := 0 to Length(ClassNames) - 1 do
    Classes.Add(ClassNames[Index]);
  Script := PspSchemaScript(Session, 'orm', Classes);
  Session.Finish();
  Result := '';
  for Index := 0 to Script.Count - 1 do
    Result := Result + Script[Index] + #10;
end;

{ Lunghezze e vincoli dichiarati dalla classe (metodo Mapping) e dal file del sito, nello schema. }
procedure TOrmTests.ConstraintsInTheSchema;
const
  ReferenceIndex = 'create index ix_psp_prova_legati_reparto_id on psp_prova_legati (reparto_id)';
  PlainItems = 'create table psp_prova_legati (id integer primary key, nome text, reparto_id integer, posto integer';
  ItemsForeignKey = ', constraint fk_psp_prova_legati_reparto_id foreign key (reparto_id) references psp_prova_reparti (id))';
begin
  { chi non dichiara nulla ha lo schema di prima }
  AssertEquals('create table psp_prova_reparti (id integer primary key, nome text)' + #10 + PlainItems + ')' + #10 + ReferenceIndex + #10,
    ScriptOf(['TReparto', 'TArticoloLegato']));
  { dal metodo Mapping; la tabella a cui una chiave esterna punta viene prima, comunque siano date }
  AssertEquals('create table psp_prova_reparti (id integer primary key, nome text)' + #10
    + 'create table psp_prova_tessere (id integer primary key, codice varchar(12) not null unique, titolare text, reparto_id integer, '
    + 'constraint fk_psp_prova_tessere_reparto_id foreign key (reparto_id) references psp_prova_reparti (id))' + #10
    + 'create index ix_psp_prova_tessere_reparto_id on psp_prova_tessere (reparto_id)' + #10, ScriptOf(['TTessera', 'TReparto']));
  { dal file del sito: una proprietà, e la chiave esterna detta dalla parte dell'oggetto legato }
  AssertEquals('', Loaded('<entity class="TReparto"><property name="Nome" length="80" not-null="true" unique="true"/></entity>'
    + '<entity class="TArticoloLegato"><reference property="Reparto" by="RepartoId" foreign-key="true"/></entity>'));
  AssertEquals('create table psp_prova_reparti (id integer primary key, nome varchar(80) not null unique)' + #10
    + PlainItems + ItemsForeignKey + #10 + ReferenceIndex + #10, ScriptOf(['TReparto', 'TArticoloLegato']));
  { la stessa chiave esterna detta dalla parte della lista; «false» è come non dirlo }
  PspResetMappings();
  AssertEquals('', Loaded('<entity class="TReparto"><property name="Nome" not-null="false" unique="false"/>'
    + '<children property="Articoli" by="RepartoId" foreign-key="true"/></entity>'
    + '<entity class="TArticoloLegato"><reference property="Reparto" by="RepartoId" foreign-key="false"/></entity>'));
  AssertEquals('create table psp_prova_reparti (id integer primary key, nome text)' + #10
    + PlainItems + ItemsForeignKey + #10 + ReferenceIndex + #10, ScriptOf(['TReparto', 'TArticoloLegato']));
  { una chiave di testo con la sua lunghezza, e la tabella di mezzo di un molti a molti }
  PspResetMappings();
  AssertEquals('', Loaded('<entity class="TConto" auto="false"><id name="Titolare" length="20" not-null="true"/>'
    + '<many-to-many property="Movimenti" through="psp_prova_movimenti" own="conto" other="articolo_id" foreign-key="true"/></entity>'));
  AssertEquals(PlainItems + ')' + #10 + 'create table psp_prova_conti (titolare varchar(20) primary key not null)' + #10
    + 'create table psp_prova_movimenti (conto varchar(20) not null, articolo_id integer not null, primary key (conto, articolo_id), '
    + 'constraint fk_psp_prova_movimenti_conto foreign key (conto) references psp_prova_conti (titolare), '
    + 'constraint fk_psp_prova_movimenti_articolo_id foreign key (articolo_id) references psp_prova_legati (id))' + #10
    + ReferenceIndex + #10 + 'create index ix_psp_prova_movimenti_articolo_id on psp_prova_movimenti (articolo_id)' + #10,
    ScriptOf(['TArticoloLegato', 'TConto']));
  { il file aggiunge a ciò che la classe dice: cambia la lunghezza, «false» non toglie il resto... }
  PspResetMappings();
  AssertEquals('', Loaded('<entity class="TTessera"><property name="Codice" length="30" not-null="false"/></entity>'));
  AssertEquals(0, Pos('create table psp_prova_reparti (id integer primary key, nome text)' + #10
    + 'create table psp_prova_tessere (id integer primary key, codice varchar(30) not null unique, titolare text, reparto_id integer, constraint ',
    ScriptOf(['TReparto', 'TTessera'])));
  { ...ma un legame riscritto riparte da capo: senza foreign-key la chiave esterna non c'è più }
  PspResetMappings();
  AssertEquals('', Loaded('<entity class="TTessera"><reference property="Reparto" by="RepartoId"/></entity>'));
  AssertTrue(Pos('foreign key', ScriptOf(['TReparto', 'TTessera'])) < 0);
end;

{ '' se i legami della classe stanno in piedi, altrimenti il messaggio. }
function TOrmTests.LinksProblem(Entity: TPspBean): string;
begin
  Result := '';
  try
    PspCheckLinks(PspEntityPlan(Entity));
  except
    on E: EPspMapping do
      Result := E.Message;
  end;
end;

procedure TOrmTests.ConstraintsThatDoNotStand;
var
  Message: string;
begin
  { scritti male nel file del sito }
  AssertEquals('sito.xml: <entity class="TReparto">: <property name="Nome" length="tanti">: length è un numero, non «tanti»',
    Loaded('<entity class="TReparto"><property name="Nome" length="tanti"/></entity>'));
  PspResetMappings();
  AssertEquals('sito.xml: <entity class="TReparto">: <property name="Nome" length="0">: length: almeno 1 carattere, non 0',
    Loaded('<entity class="TReparto"><property name="Nome" length="0"/></entity>'));
  PspResetMappings();
  AssertEquals('sito.xml: <entity class="TReparto">: <property name="Nome" not-null="si">: not-null è true oppure false, non «si»',
    Loaded('<entity class="TReparto"><property name="Nome" not-null="si"/></entity>'));
  PspResetMappings();
  AssertEquals('sito.xml: <entity class="TReparto">: <property name="Nome" unique="">: unique è true oppure false, non «»',
    Loaded('<entity class="TReparto"><property name="Nome" unique=""/></entity>'));
  PspResetMappings();
  AssertEquals('sito.xml: <entity class="TArticoloLegato">: <reference property="Reparto" by="RepartoId" foreign-key="1">: foreign-key è true oppure false, non «1»',
    Loaded('<entity class="TArticoloLegato"><reference property="Reparto" by="RepartoId" foreign-key="1"/></entity>'));
  { dove non si scrivono }
  PspResetMappings();
  AssertEquals('sito.xml: <entity class="TReparto">: <property name="Nome" lunghezza="8">: attributo sconosciuto «lunghezza» '
    + '(ammessi: name column empty-null true false enum length not-null unique)',
    Loaded('<entity class="TReparto"><property name="Nome" lunghezza="8"/></entity>'));
  PspResetMappings();
  AssertEquals('sito.xml: <entity class="TReparto">: <id name="Id" unique="true">: attributo sconosciuto «unique» (ammessi: name column length not-null)',
    Loaded('<entity class="TReparto"><id name="Id" unique="true"/></entity>'));
  PspResetMappings();
  AssertEquals('sito.xml: <entity class="TReparto">: <version name="Id" not-null="true">: attributo sconosciuto «not-null» (ammessi: name column)',
    Loaded('<entity class="TReparto"><version name="Id" not-null="true"/></entity>'));
  PspResetMappings();
  AssertEquals('sito.xml: <entity class="TReparto">: <column property="Nome" length="8">: attributo sconosciuto «length» (ammessi: property name empty-null)',
    Loaded('<entity class="TReparto"><column property="Nome" length="8"/></entity>'));
  PspResetMappings();
  AssertEquals('sito.xml: <entity class="TReparto">: <children property="Articoli" foreign="true">: attributo sconosciuto «foreign» '
    + '(ammessi: property by order cascade orphans foreign-key)',
    Loaded('<entity class="TReparto"><children property="Articoli" foreign="true"/></entity>'));
  PspResetMappings();
  AssertEquals('sito.xml: <entity class="TConto">: <many-to-many property="Movimenti" cascade="save">: attributo sconosciuto «cascade» '
    + '(ammessi: property through own other order foreign-key)',
    Loaded('<entity class="TConto"><many-to-many property="Movimenti" cascade="save"/></entity>'));
  { dichiarazioni che la classe non regge: i testi della libreria, in italiano }
  PspResetMappings();
  AssertEquals('', Loaded('<entity class="TArticoloLegato"><property name="Posto" length="8"/></entity>'));
  AssertEquals('TArticoloLegato: la proprietà «Posto» ha una lunghezza, ma la sua colonna non è un testo', PlanProblem(TArticoloLegato.Create()));
  ArticleMapping().Length('Nome', 0);
  AssertEquals('TArticolo: la lunghezza della proprietà «Nome» dev''essere almeno 1 (è 0)', PlanProblem(TArticolo.Create()));
  ArticleMapping().Formula('Grande', '1');
  PspDeclaredMapping('TArticolo').NotNull('Grande');
  AssertEquals('TArticolo: «Grande» è calcolata (Formula): non ha una colonna a cui dare una lunghezza, «not null» o «unique»',
    PlanProblem(TArticolo.Create()));
  ArticleMapping().Unique('Doppio');
  AssertEquals('TArticolo: la proprietà «Doppio» è di sola lettura, non può avere una colonna', PlanProblem(TArticolo.Create()));
  ArticleMapping().Unique('Colore');
  AssertEquals('TArticolo: la classe non ha una proprietà «Colore» da conservare', PlanProblem(TArticolo.Create()));
  ArticleMapping().ForeignKey('Nome');
  AssertEquals('TArticolo: chiave esterna: «Nome» non è un legame dichiarato con Reference, Children o ManyToMany', PlanProblem(TArticolo.Create()));
  PspResetMappings();
  PspDeclareMapping('TReparto').Database('altra');
  AssertEquals('TTessera.Reparto: una chiave esterna non esce dalla sua base: TTessera sta in «orm», TReparto in «altra»',
    LinksProblem(TTessera.Create()));
  { due classi sulla stessa tabella con due lunghezze }
  PspResetMappings();
  PspDeclareMapping('TReparto').Length('Nome', 40);
  PspDeclareMapping('TArticoloLegato').Table('psp_prova_reparti');
  PspDeclaredMapping('TArticoloLegato').Length('Nome', 80);
  Message := '';
  try
    ScriptOf(['TReparto', 'TArticoloLegato']);
  except
    on E: EPspMapping do
      Message := E.Message;
  end;
  AssertEquals('schema: la colonna nome della tabella psp_prova_reparti è varchar(40) per una classe e varchar(80) per un''altra', Message);
end;

{ '' se la tessera si salva; «doppione» o «rifiutata» se la base non la vuole. }
function TOrmTests.SaveProblem(Dao: TTesseraDao; const Code: string; DepartmentId: Int): string;
var
  Card: TTessera;
begin
  Card := TTessera.Create();
  Card.Codice := Code;
  Card.RepartoId := DepartmentId;
  Result := '';
  try
    Dao.Save(Card);
  except
    on E: EPspDuplicateKey do
      Result := 'doppione';
    on E: EPspDataError do
      Result := 'rifiutata';
  end;
end;

{ Le tabelle fatte dallo schema delle classi: i vincoli li fa valere la base. }
procedure TOrmTests.ConstraintsOnOneBase(const Address: string);
var
  Registry: TPspDbRegistry;
  Session: TPspDbSession;
  Cards: TTesseraDao;
  Departments: TRepartoDao;
  Department: TReparto;
  Classes, Script, Draft: TList<String>;
  Beans: TPspBeanRegistry;
  Index, DepartmentKey: Int;
  Message: string;
begin
  PspResetMappings();
  PspDeclareMapping('TReparto').Length('Nome', 80);
  Registry := TPspDbRegistry.Create();
  Registry.Add('orm', Address);
  Session := TPspDbSession.Create(Registry);
  Run(Session, 'drop table if exists psp_prova_tessere');
  Run(Session, 'drop table if exists psp_prova_reparti');
  Classes := TList<String>.Create();
  Classes.Add('TTessera');
  Classes.Add('TReparto');
  Script := PspSchemaScript(Session, 'orm', Classes);
  AssertEquals(3, Script.Count);
  for Index := 0 to Script.Count - 1 do
    Run(Session, Script[Index]);
  Cards := TTesseraDao.Create(Session);
  Departments := TRepartoDao.Create(Session);
  Department := TReparto.Create();
  Department.Nome := 'Soci';
  DepartmentKey := Int(Departments.Save(Department));
  AssertEquals('', SaveProblem(Cards, 'A1', DepartmentKey));
  AssertEquals('doppione', SaveProblem(Cards, 'A1', DepartmentKey));
  { vuoto è NULL (EmptyIsNull), e la colonna è «not null» }
  AssertEquals('rifiutata', SaveProblem(Cards, '', DepartmentKey));
  { un reparto che non c'è; nessun reparto va bene }
  AssertEquals('rifiutata', SaveProblem(Cards, 'B2', DepartmentKey + 99));
  AssertEquals('', SaveProblem(Cards, 'B2', 0));
  { la lunghezza conta i caratteri, non i byte; SQLite non li conta }
  AssertEquals('', SaveProblem(Cards, 'èèèèèèèèèèèè', 0));
  if (Pos('postgres', Address) = 0) or (Pos('mysql', Address) = 0) then
    AssertEquals('rifiutata', SaveProblem(Cards, 'C234567890123', 0))
  else
    AssertEquals('', SaveProblem(Cards, 'C234567890123', 0));
  { una riga a cui un'altra punta non si toglie }
  Message := '';
  try
    Departments.Delete(DepartmentKey);
  except
    on E: EPspDataError do
      Message := 'rifiutata';
  end;
  AssertEquals('rifiutata', Message);
  AssertEquals(1, Int(Departments.Count()));
  { la bozza: la tabella c'è, mancano le colonne. «not null» è un commento davanti all'istruzione }
  Run(Session, 'drop table psp_prova_tessere');
  Run(Session, 'create table psp_prova_tessere (id integer primary key, titolare varchar(80))');
  Beans := TPspBeanRegistry.Create();
  Beans.Provide(PspBeans().FindClass('TReparto'));
  Beans.Provide(PspBeans().FindClass('TTessera'));
  Draft := PspSchemaDraft(Session, Beans, 'orm');
  AssertEquals(0, Pos('-- psp_prova_tessere.codice is «not null» in the mapping: ', Draft[0]));
  AssertTrue(Pos(#10 + 'alter table psp_prova_tessere add column codice varchar(12)', Draft[0]) > 0);
  AssertEquals(0, Pos('alter table psp_prova_tessere add column reparto_id ', Draft[1]));
  AssertTrue(Pos('references psp_prova_reparti (id)', Draft[1]) > 0);
  { la base la accetta com'è scritta, commento compreso, e poi alle classi non manca nulla }
  for Index := 0 to Draft.Count - 1 do
    Run(Session, Draft[Index]);
  AssertEquals(0, PspSchemaDraft(Session, Beans, 'orm').Count);
  Run(Session, 'drop table psp_prova_tessere');
  Run(Session, 'drop table psp_prova_reparti');
  Session.Finish();
end;

procedure TOrmTests.TheDatabaseRefuses;
const
  Variables: array[0..2] of string = ('PSP_TEST_PG', 'PSP_TEST_MYSQL', 'PSP_TEST_MYSQL8');
var
  Index: Int;
begin
  ConstraintsOnOneBase(FFolder + '/vincoli.sqlite');
  for Index := 0 to 2 do
    if GetEnvironmentVariable(Variables[Index]) <> '' then
      ConstraintsOnOneBase(GetEnvironmentVariable(Variables[Index]));
end;

initialization
  RegisterTest(TOrmTests);

end.
