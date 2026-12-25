{ Il DAO generico (psporm.pas) e la dichiarazione di come una classe sta in una tabella
  (pspmapping.pas): su SQLite sempre; con PSP_TEST_PG, PSP_TEST_MYSQL e PSP_TEST_MYSQL8 anche sui
  tre server (la base viene sporcata con le tabelle psp_prova_articoli e psp_prova_consegne, tolte
  alla fine). }
unit orm.tests;

interface

uses
  blaise.testing, SysUtils, StrUtils, IO.Files, Generics.Collections, DateUtils, pspdb, pspbean, pspmapping, pspdao, psporm,
  pspcontext, testbeans;

type
  TArticoloDao = class(TPspEntityDao)
  protected
    function NewEntity: TPspBean; override;
  end;

  TConsegnaDao = class(TPspEntityDao)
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
  protected
    procedure SetUp; override;
    procedure TearDown; override;
  published
    procedure NamesOfColumns;
    procedure DeclarationsThatDoNotStand;
    procedure RowsByKey;
    procedure InTheSiteFile;
  end;

implementation

function YesNo(Flag: Boolean): string;
begin
  if Flag then
    Result := 'si'
  else
    Result := 'no';
end;

function TArticoloDao.NewEntity: TPspBean;
begin
  Result := TArticolo.Create();
end;

function TConsegnaDao.NewEntity: TPspBean;
begin
  Result := TConsegna.Create();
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
  AssertEquals('TArticolo: la classe non ha una proprietà published «Colore»', PlanProblem(TArticolo.Create()));
  ArticleMapping().Skip('Colore');
  AssertEquals('TArticolo: la classe non ha una proprietà published «Colore»', PlanProblem(TArticolo.Create()));
  ArticleMapping().Column('Nome', 'nome"; --');
  AssertEquals('TArticolo: «nome"; --» (proprietà Nome) non è il nome di una colonna (lettere, cifre e trattini bassi)',
    PlanProblem(TArticolo.Create()));
  ArticleMapping().Column('Peso', 'NOME');
  AssertEquals('TArticolo: le proprietà «Nome» e «Peso» hanno la stessa colonna, NOME', PlanProblem(TArticolo.Create()));
  ArticleMapping().Column('Doppio', 'doppio');
  AssertEquals('TArticolo: la proprietà «Doppio» è di sola lettura, non può avere una colonna', PlanProblem(TArticolo.Create()));
  ArticleMapping().Key('Codice');
  AssertEquals('TArticolo: la chiave «Codice» non è una proprietà published scrivibile della classe', PlanProblem(TArticolo.Create()));
  ArticleMapping().Key('Doppio');
  AssertEquals('TArticolo: la chiave «Doppio» non è una proprietà published scrivibile della classe', PlanProblem(TArticolo.Create()));
  ArticleMapping().Key('Nome');
  AssertEquals('TArticolo: la chiave «Nome» dev''essere un numero intero', PlanProblem(TArticolo.Create()));
  ArticleMapping().EmptyIsNull('Id');
  AssertEquals('TArticolo: la chiave «Id» non può essere NULL', PlanProblem(TArticolo.Create()));
  ArticleMapping().EmptyIsNull('Colore');
  AssertEquals('TArticolo: la classe non ha una proprietà published «Colore»', PlanProblem(TArticolo.Create()));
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
  { i rifiuti }
  PspResetMappings();
  AssertEquals('sito.xml: <entity>: manca l''attributo «class»', Loaded('<entity/>'));
  AssertEquals('sito.xml: <entity class="TMaiVista">: la classe TMaiVista non è fra quelle descritte dal generatore',
    Loaded('<entity class="TMaiVista"/>'));
  AssertEquals('sito.xml: <entity class="TArticolo" tabella="merci">: attributo sconosciuto «tabella» (ammessi: class table db key)',
    Loaded('<entity class="TArticolo" tabella="merci"/>'));
  AssertEquals('sito.xml: <entity class="TArticolo" table="merci; drop table x">: table: «merci; drop table x» non è il nome di una tabella (lettere, cifre e trattini bassi)',
    Loaded('<entity class="TArticolo" table="merci; drop table x"/>'));
  PspResetMappings();
  AssertEquals('sito.xml: <entity class="TArticolo" table="merci">: <campo>: dentro <entity> stanno solo <column> e <skip>',
    Loaded('<entity class="TArticolo" table="merci"><campo/></entity>'));
  PspResetMappings();
  AssertEquals('sito.xml: <entity class="TArticolo" table="merci">: <column property="Colore" name="colore">: la classe TArticolo non ha una proprietà published con questo nome',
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
  ArticleMapping();
  { all'avvio: le classi con una tabella contro la base vera }
  Beans := TPspBeanRegistry.Create();
  Beans.Provide(PspBeans().FindClass('TArticolo'));
  Beans.Provide(PspBeans().FindClass('TConsegna'));
  Beans.Provide(PspBeans().FindClass('TScadenza'));
  AssertEquals('', PspMappingProblem(Session, Beans));
  ArticleMapping().Column('Peso', 'peso_kg');
  Message := PspMappingProblem(Session, Beans);
  AssertEquals(0, Pos('TArticolo: la tabella psp_prova_articoli della base «orm» non corrisponde alla classe (colonne attese: '
    + 'id, nome, prezzo_cent, peso_kg, attivo, grande): ', Message));
  { poi viene il motivo, con le parole della base }
  AssertTrue(Pos('peso_kg', Copy(Message, 160, Length(Message))) >= 0);
  ArticleMapping().Key('Codice');
  AssertEquals('TArticolo: la chiave «Codice» non è una proprietà published scrivibile della classe', PspMappingProblem(Session, Beans));
  ArticleMapping();
  Run(Session, 'drop table psp_prova_consegne');
  AssertEquals(0, Pos('TConsegna: la tabella psp_prova_consegne della base «orm» non corrisponde', PspMappingProblem(Session, Beans)));
  Run(Session, 'drop table psp_prova_articoli');
  Session.Finish();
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

initialization
  RegisterTest(TOrmTests);

end.
