(* Un DAO generico: le operazioni di sempre su una classe del sito che sta in una tabella, senza
   scrivere l'SQL. Il disegno è quello del DAO di base di Spring e Hibernate (un DAO per entità,
   che eredita trova, elenca, salva, aggiorna, togli); qui la mappatura la fa questa unità, e la
   classe la dichiara col metodo Mapping o nel file del sito (pspmapping.pas).

     TCategoriaDao = class(TPspEntityDao)
     protected
       function NewEntity: TPspBean; override;      // Result := TCategoria.Create();
     end;

   L'SQL è composto qui: i nomi di tabella e colonne vengono dalla dichiarazione e sono accettati
   solo se sono nomi semplici (PspIsSqlName); i valori sono sempre parametri.

   Una colonna NULL si legge zero o testo vuoto (una proprietà di Pascal non è mai «nulla»), e
   si riscrive così, a meno che la dichiarazione dica EmptyIsNull per quella proprietà.

   Le associazioni (un oggetto legato, una lista di oggetti legati) si dichiarano nella mappatura
   e si caricano solo quando lo si chiede al DAO (LoadReference, LoadChildren): leggere una riga
   non ne legge altre. Salvare un oggetto non salva i suoi legati.

   Due modi di leggere. Get, Load, FindFiltered e gli altri di sempre danno oggetti staccati: due
   Get danno due oggetti, e nessuno li ricorda. Find, Require, Query e QueryFirst danno oggetti
   seguiti dalla sessione delle entità (TPspEntitySession, la Session di Hibernate): dentro una
   richiesta la stessa riga è lo stesso oggetto, per tutti i DAO che lavorano sulla stessa
   sessione dei dati. La sessione vive quanto la richiesta e non passa mai a un'altra.

   Di ogni oggetto seguito la sessione ricorda com'era quando l'ha letto: Flush scrive ciò che da
   allora è cambiato, e solo le colonne cambiate. Si scrive quando lo si chiede (Flush) e alla
   fine di InTransaction, prima della conferma; mai da soli a fine richiesta. Dentro una
   transazione una ricerca di oggetti seguiti scrive prima ciò che manca, per trovarlo.

   Ciò che non c'è: nessun caricamento pigro.

   Il lavoro lo fa la libreria pasbernate (pasbernate.core), che non conosce il motore delle pagine;
   qui c'è lo strato sopra: i nomi Psp…, le classi del sito come le descrive il generatore
   (pspbean), la sessione dei dati della richiesta (pspdb), gli errori dei dati (pspdao). *)
unit psporm;

interface

uses
  SysUtils, Generics.Collections, DateUtils, pspscript, pspdate, basedb.target, basedb.connection, pspdb, pspbean,
  pspmapping, pspdao, psptable, psplock, pasbernate.faults, pasbernate.mapping, pasbernate.meta, pasbernate.core, pasbernate.schema;

type
  { La dichiarazione di una classe non sta in piedi: manca la tabella, una proprietà non esiste,
    un nome non è un nome. È un errore di chi scrive il sito, non dei dati. }
  EPspMapping = EOrmMapping;
  { Load non ha trovato la riga. }
  EPspNotFound = class(EPspDataError);
  { La riga ha una versione (Mapping: Version) e non è più quella che l'oggetto aveva letto:
    qualcun altro l'ha scritta nel frattempo, e questa scrittura non è avvenuta. }
  EPspStale = class(EPspDataError);

  { I tipi del nucleo, coi nomi di sempre. }
  TPspEntityColumn = TOrmColumn;
  TPspEntityLink = TOrmLink;
  TPspEntityPlan = TOrmPlan;
  TPspCompare = TOrmCompare;
  TPspCriterion = TOrmCriterion;
  TPspOrder = TOrmOrder;
  { Una ricerca per esempio: TPspExample.Create(Cercato).Contains().IgnoreCase().OrderBy('Nome').
    Un nome col punto ('Categoria.Nome'), in un criterio o nell'ordine, attraversa un oggetto legato
    con una inner join, come in Hibernate: chi non ce l'ha sparisce. Per tenerlo: LeftJoin('Categoria'). }
  TPspExample = TOrmExample;
  { Una riga di CountBy: il valore (IsNull: le righe che non ne hanno uno), il testo (Text()) e
    quante righe (Count). }
  TPspCount = TOrmCount;
  TPspTracked = TOrmTracked;
  { Una riga di una query che sceglie valori (select a.Nome, count(b) …): AsText(0), AsInteger(1),
    AsFloat, AsBoolean, IsNull, IndexOf('nome dato con as'). Di una che sceglie anche oggetti
    (select a, count(b) …): TAutore(Riga.AsObject(0)), seguito dalla sessione; nil se non c'è. }
  TPspRow = TOrmRow;

const
  pcEqual = ocEqual;
  pcNotEqual = ocNotEqual;
  pcLess = ocLess;
  pcLessOrEqual = ocLessOrEqual;
  pcGreater = ocGreater;
  pcGreaterOrEqual = ocGreaterOrEqual;
  pcContains = ocContains;
  pcStartsWith = ocStartsWith;
  pcIsNull = ocIsNull;
  pcIsNotNull = ocIsNotNull;

type
  { Una proprietà di una classe del sito, per il nucleo. }
  TPspOrmProperty = class(TOrmProperty)
  public
    Source: TPspBeanProperty;
  end;

  { Una classe del sito, descritta dal generatore, come la vede il nucleo. }
  TPspOrmClass = class(TOrmClass)
  private
    FSource: TPspBeanClass;
  public
    constructor CreateFor(Source: TPspBeanClass);
    function TypeName: string; override;
    function NewObject: TObject; override;
    procedure Declare(Entity: TObject; Into: TPspMapping); override;
    function Load(Entity: TObject; Found: TOrmProperty): TOrmValue; override;
    procedure Store(Entity: TObject; Found: TOrmProperty; const Value: TOrmValue); override;
    function Child(Entity: TObject; const Name: string): TObject; override;
    procedure SetChild(Entity: TObject; const Name: string; Value: TObject); override;
    function ItemCount(Entity: TObject; const Name: string): Int; override;
    function Item(Entity: TObject; const Name: string; Index: Int): TObject; override;
    procedure AddItem(Entity: TObject; const Name: string; Value: TObject); override;
  end;

  { Le classi del registro degli oggetti del sito, per il nucleo. }
  TPspOrmRegistry = class(TOrmRegistry)
  public
    function Find(const TypeName: string): TOrmClass; override;
  end;

  { La sessione dei dati di una richiesta, come porta verso la base per il nucleo. }
  TPspOrmDatabase = class(TOrmDatabase)
  private
    [Unretained] FSession: TPspDbSession;
  public
    constructor Create(Session: TPspDbSession);
    procedure Prepare(const Database, Sql: string); override;
    procedure ParamInteger(const Name: string; Value: Int64); override;
    procedure ParamFloat(const Name: string; Value: Float64); override;
    procedure ParamBoolean(const Name: string; Value: Boolean); override;
    procedure ParamText(const Name, Value: string); override;
    procedure ParamNull(const Name: string); override;
    procedure ParamDate(const Name: string; const Value: TDate); override;
    procedure ParamTime(const Name: string; const Value: TTime); override;
    procedure ParamDateTime(const Name: string; const Value: TDateTime); override;
    procedure ParamInstant(const Name: string; const Value: TInstant); override;
    function Execute: Int; override;
    function EOF: Boolean; override;
    procedure Next; override;
    function FieldInt(const Column: string): Int64; override;
    function Read(const Column: string; Kind: TOrmKind; out Value: TOrmValue): Boolean; override;
    function LastId(const Database: string): Int64; override;
    function InTransaction(const Database: string): Boolean; override;
    function Dialect(const Database: string): TOrmDialect; override;
    procedure Translate(E: Exception); override;
    procedure NotFound(const Text: string); override;
    procedure Stale(const Text: string); override;
    function Attached: TObject; override;
    procedure Attach(Value: TObject); override;
  end;

  { La sessione delle entità attaccata alla sessione dei dati: scrive prima di una conferma,
    dimentica dopo un annullamento. }
  TPspOrmAttachment = class(TPspDbAttachment)
  public
    Entities: TOrmIdentityMap;
    procedure BeforeCommit(Db: TPspDbSession; const Conn: string); override;
    procedure AfterRollback(const Conn: string); override;
    function Unwritten: string; override;
  end;

  TPspEntityDao = class;

  { Una query scritta nel linguaggio dell'ORM (in Hibernate: HQL, e l'oggetto Query): si parla
    di classi e proprietà, non di tabelle e colonne.
      Prodotti.CreateQuery('from TProdotto p where p.Categoria.Nome = :nome order by p.Prezzo')
        .SetText('nome', 'Giardino').SetMax(20).List(Trovati);
    Un percorso col punto è una inner join, come in HQL: un prodotto senza categoria sparisce, anche se il
    percorso è solo nell'ordine. Per tenerlo: left join p.Categoria c, e poi c.Nome. La regola è la stessa
    per i criteri di TPspExample: lì, per tenerlo, LeftJoin('Categoria').
    I valori entrano solo come parametri (:nome); un testo fra apici dentro la query è ammesso ed
    è legato come parametro anche lui. Gli oggetti letti sono seguiti dalla sessione. }
  TPspEntityQuery = class
  private
    FInner: TOrmHql;
  public
    constructor Create(Inner: TOrmHql);
    function SetText(const Name, Value: string): TPspEntityQuery;
    function SetInteger(const Name: string; Value: Int64): TPspEntityQuery;
    function SetFloat(const Name: string; Value: Float64): TPspEntityQuery;
    function SetBoolean(const Name: string; Value: Boolean): TPspEntityQuery;
    function SetDate(const Name: string; const Value: TDate): TPspEntityQuery;
    function SetTime(const Name: string; const Value: TTime): TPspEntityQuery;
    function SetDateTime(const Name: string; const Value: TDateTime): TPspEntityQuery;
    function SetInstant(const Name: string; const Value: TInstant): TPspEntityQuery;
    { Nessun valore (NULL), di qualunque tipo: nessun confronto lo trova, «:nome is null» sì. }
    function SetNull(const Name: string): TPspEntityQuery;
    { Una lista di valori, solo dopo «in»: p.id in :numeri (in Hibernate: setParameterList). I valori
      sono copiati. Con una lista vuota «in» non trova nulla e «not in» trova tutto. }
    function SetIntegers(const Name: string; Values: TList<Int>): TPspEntityQuery;
    function SetTexts(const Name: string; Values: TList<String>): TPspEntityQuery;
    { Le pagine: quante righe saltare, quante prenderne al più. }
    function SetFirst(Offset: Int64): TPspEntityQuery;
    function SetMax(Limit: Int64): TPspEntityQuery;
    { Gli oggetti trovati, aggiunti a Into; il primo (nil se non ce n'è); quanti sono senza leggerli. }
    procedure List(Into: TList<TPspBean>);
    function First: TPspBean;
    function Count: Int64;
    { Per una query che sceglie valori (select …): le sue righe, o la prima (nil se non ce n'è). }
    procedure Rows(Into: TList<TPspRow>);
    function FirstRow: TPspRow;
    { Esegue un «update» o un «delete» (in Hibernate: executeUpdate): quante righe ha cambiato, come
      le conta la base (in un update MySQL e MariaDB non contano quelle che avevano già quei valori).
        Ordini.CreateQuery('update TProdotto p set p.Giacenza = p.Giacenza - :quanti where p.id = :id')…
      È una scrittura come le altre: in una transazione di sola lettura è rifiutata. Dentro una
      transazione scrive prima ciò che manca (Flush); dopo, la sessione dimentica gli oggetti di
      quella tabella. Fuori da una transazione un oggetto cambiato e non scritto è un errore, non una
      perdita. Nessuna cascata. }
    function Execute: Int;
  end;

  { Il DAO del nucleo che lavora per un TPspEntityDao. }
  TPspOrmAccess = class(TOrmDao)
  private
    [Unretained] FOwner: TPspEntityDao;
    FPort: TPspOrmDatabase;
  protected
    function NewEntity: TObject; override;
    function Db: TOrmDatabase; override;
    function Title: string; override;
    procedure DefaultOrder(Into: TOrmExample); override;
  end;

  { La sessione, come in Hibernate: la porta unica di una richiesta verso gli oggetti conservati,
    per ogni classe. Chi ha la sessione dei dati della richiesta (un DAO, un controller, un
    servizio: Db()) la chiede con PspEntitySession(Db()); un TPspEntityDao l'ha già (Session).
      Sessione.CreateQuery('from TProdotto p where p.CategoriaLegata.Nome = :nome').SetText('nome', 'Giardino').List(Trovati);
      Categoria := TCategoria(Sessione.Get('TCategoria', 3));
      Sessione.Persist(Nuova);  Sessione.Remove(Vecchia);  Sessione.Flush();
    La classe di una query è quella dopo «from»; quella di un oggetto è la sua. Gli oggetti sono
    seguiti: la stessa riga è lo stesso oggetto, che la legga la sessione o un DAO, per tutta la
    richiesta. Costa poco crearla: le righe le ricorda la sessione dei dati, non lei. }
  TPspEntitySession = class
  private
    FInner: TOrmSession;
  public
    constructor Create(Db: TPspDbSession);
    function CreateQuery(const Text: string): TPspEntityQuery;
    { Una query che una classe dichiara con un nome: NamedQuery('TSchedaTecnica', 'conEtichetta'). }
    function NamedQuery(const TypeName, Name: string): TPspEntityQuery;
    { Il valore di un parametro delle formule, per tutta la richiesta (vedi TPspEntityDao). }
    procedure FormulaInteger(const Name: string; Value: Int64);
    procedure FormulaText(const Name, Value: string);
    procedure FormulaDate(const Name: string; const Value: TDate);
    { L'oggetto di quella riga, lo stesso a ogni chiamata; nil se la riga non c'è. Require: EPspNotFound. }
    function Get(const TypeName: string; Key: Int64): TPspBean;
    function Require(const TypeName: string; Key: Int64): TPspBean;
    { Gli stessi per una classe con la chiave di testo (un codice che dà il programma). }
    function GetByText(const TypeName, KeyText: string): TPspBean;
    function RequireByText(const TypeName, KeyText: string): TPspBean;
    { Un oggetto nuovo diventa una riga ed è seguito; dà la chiave. }
    function Persist(Entity: TPspBean): Int64;
    { La riga di un oggetto seguito sparisce al prossimo Flush (o alla conferma di InTransaction). }
    procedure Remove(Entity: TPspBean);
    function Refresh(Entity: TPspBean): Boolean;
    procedure Evict(Entity: TPspBean);
    function Contains(Entity: TPspBean): Boolean;
    function Need(Entity: TPspBean; const PropertyName: string): Int;
    { Scrive ciò che è cambiato negli oggetti seguiti, le sole colonne cambiate: quante righe. }
    function Flush: Int;
    procedure Clear;
    { Quanti oggetti sono seguiti; che cosa scriverebbe Flush, in parole ('' se nulla). }
    function Count: Int;
    function Unwritten: string;
  end;

  TPspEntityDao = class(TPspDao)
  private
    FAccess: TPspOrmAccess;
    FSession: TPspEntitySession;
    function Access: TPspOrmAccess;
  protected
    { Un oggetto nuovo della classe di questo DAO: Result := TCategoria.Create(). }
    function NewEntity: TPspBean; virtual; abstract;
    { La dichiarazione della classe, letta una volta per DAO. }
    function Plan: TPspEntityPlan;
    { L'ordine di una ricerca che non ne chiede uno: qui la chiave; un DAO può dirne un altro
      (Into.OrderBy('Nome')). }
    procedure DefaultOrder(Into: TPspExample); virtual;
    { La proprietà che ordina le righe quando chi guarda sceglie quella colonna di una TPspTable
      (FindForTable). Se non lo si ridefinisce, il nome della colonna è quello della proprietà; un
      DAO lo ridefinisce quando la colonna mostra altro, per esempio un oggetto legato:
      'categoria' diventa 'Categoria.Nome' (con LeftJoin('Categoria') sull'esempio, se le righe che
      non hanno una categoria devono restare). }
    function SortProperty(const Column: string): string; virtual;
  public
    { la base della classe di questo DAO }
    function TransactionDatabase: string; override;
    { Riempie Target con la riga di quella chiave. Falso, e Target resta com'è, se non c'è. }
    function Get(KeyValue: Int64; Target: TPspBean): Boolean;
    { Come Get, ma la riga deve esserci: altrimenti EPspNotFound. }
    procedure Load(KeyValue: Int64; Target: TPspBean);
    function Exists(KeyValue: Int64): Boolean;
    { Tutte le righe, in ordine di chiave, aggiunte a Into. }
    procedure FindAll(Into: TList<TPspBean>);
    function Count: Int64;
    { Una riga nuova. Con la chiave a zero la sceglie la base, e l'oggetto la riceve; restituisce
      la chiave. Una chiave o un valore unico già presenti: EPspDuplicateKey. }
    function Save(Entity: TPspBean): Int64;
    { Scrive tutte le colonne della riga con la chiave dell'oggetto. Falso se la riga non c'è. }
    function Update(Entity: TPspBean): Boolean;
    { Save se la chiave è zero o la riga non c'è, altrimenti Update. }
    procedure SaveOrUpdate(Entity: TPspBean);
    { Falso se la riga non c'era. }
    function Delete(KeyValue: Int64): Boolean;
    { ---- una classe con la chiave di testo (Key di una proprietà string: un codice che dà il
      programma, mai la base): gli stessi metodi col nome …ByText. Ogni tipo di chiave rifiuta i
      metodi dell'altro. Save e Persist rifiutano una chiave vuota e restituiscono 0. ---- }
    function GetByText(const KeyText: string; Target: TPspBean): Boolean;
    procedure LoadByText(const KeyText: string; Target: TPspBean);
    function ExistsByText(const KeyText: string): Boolean;
    function DeleteByText(const KeyText: string): Boolean;
    { ---- associazioni: si caricano solo quando lo si chiede qui ---- }
    { L'oggetto legato (Mapping.Reference) dentro la proprietà di Entity. Falso, e la proprietà
      resta com'è, se il legame è zero o la riga non c'è. }
    function LoadReference(Entity: TPspBean; const PropertyName: string): Boolean;
    { Lo stesso per tutti gli oggetti di una lista, con una lettura sola (non una per oggetto).
      Ogni oggetto riceve una copia sua, anche quando il legato è lo stesso. }
    procedure LoadReferences(Entities: TList<TPspBean>; const PropertyName: string);
    { Gli oggetti legati (Mapping.Children) dentro la lista di Entity, che dev'essere vuota;
      restituisce quanti. }
    function LoadChildren(Entity: TPspBean; const PropertyName: string): Int;
    procedure LoadChildrenOf(Entities: TList<TPspBean>; const PropertyName: string);
    { Il caricamento pigro, detto a voce: il legame di un oggetto seguito (un oggetto, una lista,
      anche molti a molti) si carica quando serve, e solo se non c'è già. Se l'oggetto viene da una
      ricerca (Query, QuerySome) si carica con la stessa lettura per tutti gli oggetti di quella
      ricerca: chiesto dentro un ciclo costa una lettura, non una per oggetto. La sessione ricorda:
      un legame trovato vuoto non si rilegge. Dà per quanti oggetti ha caricato; 0 se c'era già. }
    function Need(Entity: TPspBean; const PropertyName: string): Int;
    { ---- il linguaggio di query ---- }
    { Una query sulla classe di questo DAO, scritta qui: nomi e tipi si controllano subito, prima
      di toccare la base, e l'errore dice la colonna del testo. }
    function CreateQuery(const Text: string): TPspEntityQuery;
    { Una query che la classe dichiara con un nome (NamedQuery nel metodo Mapping, <query> nel
      file del sito): letta una volta e controllata all'avvio. }
    function NamedQuery(const Name: string): TPspEntityQuery;
    { ---- le proprietà calcolate ---- }
    { Il valore di un parametro delle formule (Formula nel metodo Mapping, <formula> nel file del
      sito: «:oggi»). Si dà una volta: vale per tutti i DAO e le query della stessa richiesta,
      finché non lo si ridà. Una lettura che incontra una formula senza il suo valore è un errore
      che dice il nome del parametro. }
    procedure FormulaInteger(const Name: string; Value: Int64);
    procedure FormulaText(const Name, Value: string);
    procedure FormulaDate(const Name: string; const Value: TDate);
    { La sessione delle entità di questa richiesta: la porta verso le altre classi. }
    function Session: TPspEntitySession;
    { ---- per esempio ---- }
    { Le righe che somigliano all'esempio, nel suo ordine, aggiunte a Into. Example nil: tutte. }
    procedure FindFiltered(Example: TPspExample; Into: TList<TPspBean>);
    { Lo stesso, saltandone Offset e prendendone al più Limit. }
    procedure FindSome(Example: TPspExample; Offset, Limit: Int64; Into: TList<TPspBean>);
    { La prima, dentro Target. Falso, e Target resta com'è, se non ce n'è. }
    function FindFirst(Example: TPspExample; Target: TPspBean): Boolean;
    function CountFiltered(Example: TPspExample): Int64;
    { Proiezioni: che cosa danno insieme le righe di un esempio, senza leggerle.
      CountBy: quante righe per ogni valore di una proprietà (o di 'Legame.Proprietà'); prima le
      righe che non hanno un valore, poi nell'ordine del valore.
      SumOf: la somma di una proprietà intera; SumFloatOf: di un numero, intero o no. Zero se
      non c'è nessuna riga. Le righe sono quelle di FindFiltered: un ordine attraverso un legame,
      senza LeftJoin, toglie anche qui chi non ha l'oggetto legato. }
    procedure CountBy(Example: TPspExample; const PropertyName: string; Into: TList<TPspCount>);
    function SumOf(Example: TPspExample; const PropertyName: string): Int64;
    function SumFloatOf(Example: TPspExample; const PropertyName: string): Float64;
    { Una pagina per una TPspTable che ha già letto la richiesta (ReadRequest): il totale va nella
      tabella, l'ordine è la colonna scelta da chi guarda (il nome della colonna della tabella è
      quello di una proprietà), poi quello dell'esempio; le righe sono quelle della pagina. Se la
      colonna scelta passa per un legame, chi non ha l'oggetto legato non è né nell'elenco né nel
      totale, a meno che l'esempio dica LeftJoin. }
    procedure FindForTable(Example: TPspExample; Table: TPspTable; Into: TList<TPspBean>);
    { ---- oggetti seguiti dalla sessione: la stessa riga è lo stesso oggetto ---- }
    { L'oggetto della riga con quella chiave: lo stesso a ogni chiamata nella richiesta, da
      qualunque DAO. Nil se la riga non c'è (in Blaise usare un nil fa cadere il programma: si
      controlla, oppure si chiama Require). }
    function Find(KeyValue: Int64): TPspBean;
    { Come Find, ma la riga deve esserci: altrimenti EPspNotFound. }
    function Require(KeyValue: Int64): TPspBean;
    { Find e Require per una classe con la chiave di testo. }
    function FindByText(const KeyText: string): TPspBean;
    function RequireByText(const KeyText: string): TPspBean;
    { Come FindFiltered, FindSome e FindFirst, ma gli oggetti sono seguiti: una riga che la sessione
      segue già torna col suo oggetto, com'è adesso, non riletta. QueryFirst dà nil se non ce n'è. }
    procedure Query(Example: TPspExample; Into: TList<TPspBean>);
    procedure QuerySome(Example: TPspExample; Offset, Limit: Int64; Into: TList<TPspBean>);
    function QueryFirst(Example: TPspExample): TPspBean;
    { Rilegge dalla base un oggetto seguito, colonna per colonna (una colonna NULL lo riporta al
      valore di un oggetto nuovo). Falso se la riga non c'è più: l'oggetto resta com'è e non è più
      seguito. Serve dopo un'istruzione scritta a mano, che la sessione non vede. }
    function Refresh(Entity: TPspBean): Boolean;
    { Da qui la sessione non lo segue più: un altro Find rilegge la riga in un oggetto nuovo. }
    procedure Evict(Entity: TPspBean);
    function Contains(Entity: TPspBean): Boolean;
    { La sessione dimentica tutti gli oggetti, di ogni classe. }
    procedure Clear;
    { ---- scrivere ciò che cambia ---- }
    { Una riga nuova, subito (come Save: l'oggetto riceve la chiave), e da qui l'oggetto è seguito. }
    function Persist(Entity: TPspBean): Int64;
    { Un oggetto seguito da togliere dalla base: la riga si toglie al prossimo Flush; da subito
      Find non lo dà più e Contains dice no. }
    procedure Remove(Entity: TPspBean);
    { Scrive ciò che è cambiato in tutti gli oggetti seguiti, di ogni classe: una update per
      oggetto, con le sole colonne cambiate. Restituisce quante righe ha scritto o tolto. }
    function Flush: Int;
  end;

{ La sessione delle entità di una sessione dei dati: la porta verso ogni classe conservata. }
function PspEntitySession(Db: TPspDbSession): TPspEntitySession;

{ Lo schema dalle classi (in Hibernate: SchemaExport, hbm2ddl): le istruzioni che creano le tabelle
  di quelle classi nella base Database della sessione, nel dialetto di quella base. Le scrive e
  basta: eseguirle, e quando, lo decide chi chiama (una base di prova, la bozza di una migrazione).
  Tabelle, tabelle di mezzo dei molti a molti, un indice per ogni colonna di un legame; lunghezze,
  not null, unique e chiavi esterne dove la mappatura li dichiara (Length, NotNull, Unique,
  ForeignKey). Non i valori predefiniti, gli indici a scelta, un unique su più colonne: la mappatura
  non li conosce. }
function PspSchemaScript(Db: TPspDbSession; const Database: string; TypeNames: TList<String>): TList<String>;

{ Le associazioni di un piano guardate fino in fondo: la classe legata esiste, ha una tabella, e
  il legame è una sua colonna intera. Un errore: EPspMapping. (PspEntityPlan non lo fa, perché due
  classi possono nominarsi a vicenda.) }
procedure PspCheckLinks(Found: TPspEntityPlan);
{ La dichiarazione di Entity (il suo metodo Mapping, poi il file del sito), controllata. Nil se la
  classe non dichiara una tabella: non è un'entità. Un errore nella dichiarazione: EPspMapping. }
function PspEntityPlan(Entity: TPspBean): TPspEntityPlan;
{ Prova la dichiarazione di ogni classe del registro che ha una tabella, e poi le classi contro la
  base vera (in Hibernate: hbm2ddl «validate»; istruzioni che non leggono righe): '' se va tutto
  bene, altrimenti che cosa non va, per l'avvio del server. Un errore in una dichiarazione è detto
  da solo; ciò che manca nella base (tabelle, colonne, tabelle di mezzo) è detto tutto insieme,
  una riga per mancanza. Guarda i nomi, non i tipi; ciò che la base ha in più non la riguarda. }
function PspMappingProblem(Session: TPspDbSession; Registry: TPspBeanRegistry): string;
{ I nomi delle classi del registro che hanno una tabella (le entità); con Database non vuoto solo
  quelle di quella base. Una dichiarazione sbagliata: EPspMapping. }
function PspEntityNames(Registry: TPspBeanRegistry; const Database: string): TList<String>;
{ La bozza di ciò che manca nella base Database perché corrisponda alle classi del registro: le
  create table, le «alter table … add column», gli indici. Vuota se non manca nulla. Non esegue
  nulla: è il testo da leggere, correggere e salvare come migrazione. }
function PspSchemaDraft(Session: TPspDbSession; Registry: TPspBeanRegistry; const Database: string): TList<String>;

implementation

var
  { per creare una volta sola la descrizione di una classe, da più thread }
  GDescribing: TPspLock;

{ ---------- le classi del sito per il nucleo ---------- }

function KindOf(Kind: TPspPropertyKind): TOrmKind;
begin
  case Kind of
    propText: Result := okText;
    propInteger: Result := okInteger;
    propBoolean: Result := okBoolean;
    propFloat: Result := okFloat;
    propDate: Result := okDate;
    propTime: Result := okTime;
    propDateTime: Result := okDateTime;
    propInstant: Result := okInstant;
  else
    Result := okOther;
  end;
end;

constructor TPspOrmClass.CreateFor(Source: TPspBeanClass);
var
  Index: Int;
  Given: TPspBeanProperty;
  Simple: TPspOrmProperty;
  Linked: TPspNestedProperty;
  Nest: TOrmNested;
begin
  inherited Create();
  FSource := Source;
  for Index := 0 to Source.PersistentProperties.Count - 1 do
  begin
    Given := Source.PersistentProperties[Index];
    Simple := TPspOrmProperty.Create();
    Simple.Name := Given.Name;
    Simple.LowerName := Given.LowerName;
    Simple.Kind := KindOf(Given.Kind);
    { un tipo enumerato: la libreria lo conserva per nome o per numero, come dice la mappatura }
    if Given.IsEnum then
      Simple.Kind := okEnum;
    Simple.Writable := Given.Writable;
    Simple.Hidden := Given.Hidden;
    Simple.Owner := Self;
    Simple.Source := Given;
    Properties.Add(Simple);
  end;
  for Index := 0 to Source.PersistentNested.Count - 1 do
  begin
    Linked := Source.PersistentNested[Index];
    Nest := TOrmNested.Create();
    Nest.Name := Linked.Name;
    Nest.LowerName := Linked.LowerName;
    Nest.TypeName := Linked.TypeName;
    Nest.IsList := Linked.IsList;
    Nest.Writable := Linked.Writable;
    Nest.Hidden := Linked.Hidden;
    Nested.Add(Nest);
  end;
end;

function TPspOrmClass.TypeName: string;
begin
  Result := FSource.TypeName();
end;

function TPspOrmClass.NewObject: TObject;
begin
  Result := FSource.NewBean();
end;

procedure TPspOrmClass.Declare(Entity: TObject; Into: TPspMapping);
begin
  TPspBean(Entity).Mapping(Into);
end;

function TPspOrmClass.Load(Entity: TObject; Found: TOrmProperty): TOrmValue;
var
  Value: TPspValue;
begin
  if Found.Hidden then
    Value := FSource.StoredGet(TPspBean(Entity), Found.LowerName)
  else
    { la classe e il nome in minuscolo sono già qui: PspBeanGet li cercherebbe a ogni proprietà di ogni riga }
    Value := FSource.Wrap(TPspBean(Entity)).Invoke(Found.LowerName, TList<TPspValue>.Create(), False);
  case Found.Kind of
    okInteger: Result := OrmInteger(Value.IntValue);
    okBoolean: Result := OrmBoolean(Value.IntValue <> 0);
    okFloat: Result := OrmFloat(Value.FloatValue);
    okText: Result := OrmText(Value.Text);
    { il valore di una proprietà enumerata porta il nome e, accanto, il numero }
    okEnum: Result := OrmEnum(Value.Text, Value.IntValue);
    okDate: Result := OrmDate(PspToDate(Value, Found.Name));
    okTime: Result := OrmTime(PspToTime(Value, Found.Name));
    okDateTime: Result := OrmDateTime(PspToDateTime(Value, Found.Name));
    okInstant: Result := OrmInstant(PspToInstant(Value, Found.Name));
  else
    Result := OrmText('');
  end;
end;

procedure TPspOrmClass.Store(Entity: TObject; Found: TOrmProperty; const Value: TOrmValue);
var
  Given: TPspValue;
  Args: TList<TPspValue>;
begin
  case Found.Kind of
    okInteger: Given := PspInteger(Value.IntValue);
    okBoolean: Given := PspBoolean(Value.IntValue <> 0);
    okFloat: Given := PspFloat(Value.FloatValue);
    okText: Given := PspText(Value.Text);
    okEnum:
      if Value.Kind = okInteger then
        Given := PspInteger(Value.IntValue)
      else
        Given := PspText(Value.Text);
    okDate: Given := PspFromDate(Value.Date);
    okTime: Given := PspFromTime(Value.Time);
    okDateTime: Given := PspFromDateTime(Value.DateTime);
    okInstant: Given := PspFromInstant(Value.Instant);
  else
    Exit;
  end;
  Args := TList<TPspValue>.Create();
  Args.Add(Given);
  if not Found.Hidden then
  begin
    FSource.Wrap(TPspBean(Entity)).Invoke(Found.LowerName, Args, True);
    Exit;
  end;
  FSource.StoredSet(TPspBean(Entity), Found.LowerName, Args);
end;

function TPspOrmClass.Child(Entity: TObject; const Name: string): TObject;
begin
  Result := FSource.Child(TPspBean(Entity), Name);
end;

procedure TPspOrmClass.SetChild(Entity: TObject; const Name: string; Value: TObject);
begin
  FSource.SetChild(TPspBean(Entity), Name, TPspBean(Value));
end;

function TPspOrmClass.ItemCount(Entity: TObject; const Name: string): Int;
begin
  Result := FSource.ItemCount(TPspBean(Entity), Name);
end;

function TPspOrmClass.Item(Entity: TObject; const Name: string; Index: Int): TObject;
begin
  Result := FSource.Item(TPspBean(Entity), Name, Index);
end;

procedure TPspOrmClass.AddItem(Entity: TObject; const Name: string; Value: TObject);
begin
  FSource.AddItem(TPspBean(Entity), Name, TPspBean(Value));
end;

function TPspOrmRegistry.Find(const TypeName: string): TOrmClass;
var
  Source: TPspBeanClass;
begin
  Result := nil;
  Source := PspBeans().FindClass(TypeName);
  if Source = nil then
    Exit;
  if Source.Persistence = nil then
  begin
    { la prima richiesta che la vuole la crea; due insieme: una sola }
    GDescribing.Lock();
    try
      if Source.Persistence = nil then
        Source.Persistence := TPspOrmClass.CreateFor(Source);
    finally
      GDescribing.Unlock();
    end;
  end;
  Result := TOrmClass(Source.Persistence);
end;

{ ---------- la sessione dei dati per il nucleo ---------- }

constructor TPspOrmDatabase.Create(Session: TPspDbSession);
begin
  FSession := Session;
end;

procedure TPspOrmDatabase.Prepare(const Database, Sql: string);
begin
  FSession.Prepare(Database, Sql);
end;

procedure TPspOrmDatabase.ParamInteger(const Name: string; Value: Int64);
begin
  FSession.ParamInteger(Name, Value);
end;

procedure TPspOrmDatabase.ParamFloat(const Name: string; Value: Float64);
begin
  FSession.ParamFloat(Name, Value);
end;

procedure TPspOrmDatabase.ParamBoolean(const Name: string; Value: Boolean);
begin
  FSession.ParamBoolean(Name, Value);
end;

procedure TPspOrmDatabase.ParamText(const Name, Value: string);
begin
  FSession.ParamText(Name, Value);
end;

procedure TPspOrmDatabase.ParamNull(const Name: string);
begin
  FSession.ParamNull(Name);
end;

procedure TPspOrmDatabase.ParamDate(const Name: string; const Value: TDate);
begin
  FSession.ParamDate(Name, Value);
end;

procedure TPspOrmDatabase.ParamTime(const Name: string; const Value: TTime);
begin
  FSession.ParamTime(Name, Value);
end;

procedure TPspOrmDatabase.ParamDateTime(const Name: string; const Value: TDateTime);
begin
  FSession.ParamDateTime(Name, Value);
end;

procedure TPspOrmDatabase.ParamInstant(const Name: string; const Value: TInstant);
begin
  FSession.ParamInstant(Name, Value);
end;

function TPspOrmDatabase.Execute: Int;
begin
  Result := FSession.Execute();
end;

function TPspOrmDatabase.EOF: Boolean;
begin
  Result := FSession.EOF();
end;

procedure TPspOrmDatabase.Next;
begin
  FSession.Next();
end;

function TPspOrmDatabase.FieldInt(const Column: string): Int64;
begin
  Result := FSession.FieldInt(Column);
end;

function TPspOrmDatabase.Read(const Column: string; Kind: TOrmKind; out Value: TOrmValue): Boolean;
var
  Whole: Int64;
begin
  Result := False;
  { un intero in una colonna di interi, il caso di quasi ogni chiave e di ogni legame: una lettura sola }
  if Kind = okInteger then
    case FSession.ReadWhole(Column, Whole) of
      0:
        begin
          Value := OrmInteger(0);
          Exit;
        end;
      1:
        begin
          Value := OrmInteger(Whole);
          Exit(True);
        end;
    end;
  Value := OrmText('');
  if FSession.FieldIsNull(Column) then
    Exit;
  case Kind of
    okInteger:
      begin
        { FieldInt, come nelle pagine, dà un intero a 32 bit: una proprietà Int64 lo vuole intero.
          Ciò che non è scritto come un intero (un numero con la virgola, un testo) resta a FieldInt,
          che arrotonda o dice che cosa non va }
        if not PspParseInteger(FSession.Field(Column), Whole) then
          Whole := FSession.FieldInt(Column);
        Value := OrmInteger(Whole);
      end;
    okBoolean: Value := OrmBoolean(FSession.FieldInt(Column) <> 0);
    okFloat: Value := OrmFloat(FSession.FieldFloat(Column));
    okText: Value := OrmText(FSession.Field(Column));
    okDate: Value := OrmDate(FSession.FieldDate(Column));
    okTime: Value := OrmTime(FSession.FieldTime(Column));
    okDateTime: Value := OrmDateTime(FSession.FieldDateTime(Column));
    okInstant: Value := OrmInstant(FSession.FieldInstant(Column));
  else
    Exit;
  end;
  Result := True;
end;

function TPspOrmDatabase.LastId(const Database: string): Int64;
begin
  Result := FSession.LastId(Database);
end;

{ La libreria lo chiede per sapere se scrivere ciò che manca prima di una ricerca: in una
  transazione di sola lettura no. }
function TPspOrmDatabase.InTransaction(const Database: string): Boolean;
begin
  Result := FSession.InTransaction(Database) and not FSession.ReadOnly(Database);
end;

function TPspOrmDatabase.Dialect(const Database: string): TOrmDialect;
begin
  case FSession.Connection(Database).Kind of
    dkPostgres: Result := odPostgres;
    dkMysql: Result := odMysql;
  else
    Result := odSqlite;
  end;
end;

procedure TPspOrmDatabase.Translate(E: Exception);
begin
  PspTranslateDataError(E);
end;

procedure TPspOrmDatabase.Stale(const Text: string);
begin
  raise EPspStale.Create(Text);
end;

procedure TPspOrmDatabase.NotFound(const Text: string);
begin
  raise EPspNotFound.Create(Text);
end;

function TPspOrmDatabase.Attached: TObject;
begin
  Result := nil;
  if (FSession.Attachment <> nil) and (FSession.Attachment is TPspOrmAttachment) then
    Result := TPspOrmAttachment(FSession.Attachment).Entities;
end;

procedure TPspOrmDatabase.Attach(Value: TObject);
var
  Holder: TPspOrmAttachment;
begin
  Holder := TPspOrmAttachment.Create();
  Holder.Entities := TOrmIdentityMap(Value);
  FSession.Attachment := Holder;
end;

procedure TPspOrmAttachment.BeforeCommit(Db: TPspDbSession; const Conn: string);
begin
  Entities.BeforeCommit(TPspOrmDatabase.Create(Db), Conn);
end;

procedure TPspOrmAttachment.AfterRollback(const Conn: string);
begin
  Entities.AfterRollback(Conn);
end;

function TPspOrmAttachment.Unwritten: string;
begin
  Result := Entities.Unwritten();
end;

{ ---------- le funzioni di sempre ---------- }

function PspEntitySession(Db: TPspDbSession): TPspEntitySession;
begin
  Result := TPspEntitySession.Create(Db);
end;

function PspSchemaScript(Db: TPspDbSession; const Database: string; TypeNames: TList<String>): TList<String>;
begin
  Result := OrmSchemaScript(TypeNames, TPspOrmDatabase.Create(Db).Dialect(Database));
end;

constructor TPspEntitySession.Create(Db: TPspDbSession);
begin
  FInner := TOrmSession.Create(TPspOrmDatabase.Create(Db));
end;

function TPspEntitySession.CreateQuery(const Text: string): TPspEntityQuery;
begin
  Result := TPspEntityQuery.Create(FInner.CreateQuery(Text));
end;

function TPspEntitySession.NamedQuery(const TypeName, Name: string): TPspEntityQuery;
begin
  Result := TPspEntityQuery.Create(FInner.NamedQuery(TypeName, Name));
end;

procedure TPspEntitySession.FormulaInteger(const Name: string; Value: Int64);
begin
  FInner.FormulaInteger(Name, Value);
end;

procedure TPspEntitySession.FormulaText(const Name, Value: string);
begin
  FInner.FormulaText(Name, Value);
end;

procedure TPspEntitySession.FormulaDate(const Name: string; const Value: TDate);
begin
  FInner.FormulaDate(Name, Value);
end;

procedure TPspEntityDao.FormulaInteger(const Name: string; Value: Int64);
begin
  Access().FormulaInteger(Name, Value);
end;

procedure TPspEntityDao.FormulaText(const Name, Value: string);
begin
  Access().FormulaText(Name, Value);
end;

procedure TPspEntityDao.FormulaDate(const Name: string; const Value: TDate);
begin
  Access().FormulaDate(Name, Value);
end;

function TPspEntitySession.Get(const TypeName: string; Key: Int64): TPspBean;
begin
  Result := TPspBean(FInner.Get(TypeName, Key));
end;

function TPspEntitySession.Require(const TypeName: string; Key: Int64): TPspBean;
begin
  Result := TPspBean(FInner.Require(TypeName, Key));
end;

function TPspEntitySession.GetByText(const TypeName, KeyText: string): TPspBean;
begin
  Result := TPspBean(FInner.GetByText(TypeName, KeyText));
end;

function TPspEntitySession.RequireByText(const TypeName, KeyText: string): TPspBean;
begin
  Result := TPspBean(FInner.RequireByText(TypeName, KeyText));
end;

function TPspEntitySession.Persist(Entity: TPspBean): Int64;
begin
  Result := FInner.Persist(Entity);
end;

procedure TPspEntitySession.Remove(Entity: TPspBean);
begin
  FInner.Remove(Entity);
end;

function TPspEntitySession.Refresh(Entity: TPspBean): Boolean;
begin
  Result := FInner.Refresh(Entity);
end;

procedure TPspEntitySession.Evict(Entity: TPspBean);
begin
  FInner.Evict(Entity);
end;

function TPspEntitySession.Contains(Entity: TPspBean): Boolean;
begin
  Result := FInner.Contains(Entity);
end;

function TPspEntitySession.Need(Entity: TPspBean; const PropertyName: string): Int;
begin
  Result := FInner.Need(Entity, PropertyName);
end;

function TPspEntitySession.Flush: Int;
begin
  Result := FInner.Flush();
end;

procedure TPspEntitySession.Clear;
begin
  FInner.Clear();
end;

function TPspEntitySession.Count: Int;
begin
  Result := FInner.Count();
end;

function TPspEntitySession.Unwritten: string;
begin
  Result := FInner.Unwritten();
end;

function TPspEntityDao.Session: TPspEntitySession;
begin
  if FSession = nil then
    FSession := TPspEntitySession.Create(Db());
  Result := FSession;
end;

procedure PspCheckLinks(Found: TPspEntityPlan);
begin
  OrmCheckLinks(Found);
end;

function PspEntityPlan(Entity: TPspBean): TPspEntityPlan;
begin
  Result := OrmPlanOf(Entity);
end;

function PspEntityNames(Registry: TPspBeanRegistry; const Database: string): TList<String>;
var
  Index: Int;
  Found: TPspEntityPlan;
begin
  Result := TList<String>.Create();
  for Index := 0 to Registry.ClassCount() - 1 do
  begin
    Found := nil;
    try
      Found := PspEntityPlan(Registry.ClassAt(Index).NewBean());
    except
      on E: EPspMapping do
        raise;
      on E: Exception do
        { una classe che non si crea da sola (le serve altro) non è un'entità }
        Found := nil;
    end;
    if Found = nil then
      Continue;
    if (Database = '') or (LowerCase(Found.Database) = LowerCase(Database)) then
      Result.Add(Found.TypeName);
  end;
end;

function PspMappingProblem(Session: TPspDbSession; Registry: TPspBeanRegistry): string;
var
  Index: Int;
  Names: TList<String>;
  Gaps: TList<TOrmSchemaGap>;
begin
  Result := '';
  try
    Names := PspEntityNames(Registry, '');
    for Index := 0 to Names.Count - 1 do
      PspCheckLinks(PspEntityPlan(Registry.FindClass(Names[Index]).NewBean()));
  except
    on E: EPspMapping do
      Exit(E.Message);
  end;
  Gaps := OrmSchemaGaps(TPspOrmDatabase.Create(Session), Names);
  for Index := 0 to Gaps.Count - 1 do
  begin
    if Index > 0 then
      Result := Result + #10;
    Result := Result + Gaps[Index].Text();
    { una tabella che non risponde: il motivo con le parole della base (può non essere «non c'è») }
    if (Gaps[Index].Columns.Count = 0) and (Gaps[Index].Detail <> '') then
      Result := Result + ': ' + PspDbText(Gaps[Index].Detail);
  end;
end;

function PspSchemaDraft(Session: TPspDbSession; Registry: TPspBeanRegistry; const Database: string): TList<String>;
begin
  Result := OrmSchemaDraft(TPspOrmDatabase.Create(Session), PspEntityNames(Registry, Database));
end;

{ ---------- TPspOrmAccess ---------- }

function TPspOrmAccess.NewEntity: TObject;
begin
  Result := FOwner.NewEntity();
end;

function TPspOrmAccess.Db: TOrmDatabase;
begin
  if FPort = nil then
    FPort := TPspOrmDatabase.Create(FOwner.Db());
  Result := FPort;
end;

function TPspOrmAccess.Title: string;
begin
  Result := PspSiteClassName(TObject(FOwner));
end;

procedure TPspOrmAccess.DefaultOrder(Into: TOrmExample);
begin
  FOwner.DefaultOrder(Into);
end;

{ ---------- TPspEntityDao ---------- }

{ Le liste del nucleo sono di TObject, quelle dei siti di TPspBean. }
procedure Give(Found: TList<TObject>; Into: TList<TPspBean>);
var
  Index: Int;
begin
  for Index := 0 to Found.Count - 1 do
    Into.Add(TPspBean(Found[Index]));
end;

function Plain(Entities: TList<TPspBean>): TList<TObject>;
var
  Index: Int;
begin
  Result := TList<TObject>.Create();
  for Index := 0 to Entities.Count - 1 do
    Result.Add(Entities[Index]);
end;

function TPspEntityDao.Access: TPspOrmAccess;
begin
  if FAccess = nil then
  begin
    FAccess := TPspOrmAccess.Create(nil);
    FAccess.FOwner := Self;
  end;
  Result := FAccess;
end;

function TPspEntityDao.Plan: TPspEntityPlan;
begin
  Result := Access().Plan();
end;

function TPspEntityDao.TransactionDatabase: string;
begin
  Result := Plan().Database;
end;

procedure TPspEntityDao.DefaultOrder(Into: TPspExample);
begin
end;

function TPspEntityDao.Get(KeyValue: Int64; Target: TPspBean): Boolean;
begin
  Result := Access().Get(KeyValue, Target);
end;

procedure TPspEntityDao.Load(KeyValue: Int64; Target: TPspBean);
begin
  Access().Load(KeyValue, Target);
end;

function TPspEntityDao.Exists(KeyValue: Int64): Boolean;
begin
  Result := Access().Exists(KeyValue);
end;

procedure TPspEntityDao.FindAll(Into: TList<TPspBean>);
var
  Found: TList<TObject>;
begin
  Found := TList<TObject>.Create();
  Access().FindAll(Found);
  Give(Found, Into);
end;

function TPspEntityDao.Count: Int64;
begin
  Result := Access().Count();
end;

function TPspEntityDao.Save(Entity: TPspBean): Int64;
begin
  Result := Access().Save(Entity);
end;

function TPspEntityDao.Update(Entity: TPspBean): Boolean;
begin
  Result := Access().Update(Entity);
end;

procedure TPspEntityDao.SaveOrUpdate(Entity: TPspBean);
begin
  Access().SaveOrUpdate(Entity);
end;

function TPspEntityDao.Delete(KeyValue: Int64): Boolean;
begin
  Result := Access().Delete(KeyValue);
end;

function TPspEntityDao.GetByText(const KeyText: string; Target: TPspBean): Boolean;
begin
  Result := Access().GetByText(KeyText, Target);
end;

procedure TPspEntityDao.LoadByText(const KeyText: string; Target: TPspBean);
begin
  Access().LoadByText(KeyText, Target);
end;

function TPspEntityDao.ExistsByText(const KeyText: string): Boolean;
begin
  Result := Access().ExistsByText(KeyText);
end;

function TPspEntityDao.DeleteByText(const KeyText: string): Boolean;
begin
  Result := Access().DeleteByText(KeyText);
end;

function TPspEntityDao.FindByText(const KeyText: string): TPspBean;
begin
  Result := TPspBean(Access().FindByText(KeyText));
end;

function TPspEntityDao.RequireByText(const KeyText: string): TPspBean;
begin
  Result := TPspBean(Access().RequireByText(KeyText));
end;

function TPspEntityDao.LoadReference(Entity: TPspBean; const PropertyName: string): Boolean;
begin
  Result := Access().LoadReference(Entity, PropertyName);
end;

procedure TPspEntityDao.LoadReferences(Entities: TList<TPspBean>; const PropertyName: string);
begin
  Access().LoadReferences(Plain(Entities), PropertyName);
end;

function TPspEntityDao.LoadChildren(Entity: TPspBean; const PropertyName: string): Int;
begin
  Result := Access().LoadChildren(Entity, PropertyName);
end;

constructor TPspEntityQuery.Create(Inner: TOrmHql);
begin
  FInner := Inner;
end;

function TPspEntityQuery.SetText(const Name, Value: string): TPspEntityQuery;
begin
  FInner.SetText(Name, Value);
  Result := Self;
end;

function TPspEntityQuery.SetInteger(const Name: string; Value: Int64): TPspEntityQuery;
begin
  FInner.SetInteger(Name, Value);
  Result := Self;
end;

function TPspEntityQuery.SetFloat(const Name: string; Value: Float64): TPspEntityQuery;
begin
  FInner.SetFloat(Name, Value);
  Result := Self;
end;

function TPspEntityQuery.SetBoolean(const Name: string; Value: Boolean): TPspEntityQuery;
begin
  FInner.SetBoolean(Name, Value);
  Result := Self;
end;

function TPspEntityQuery.SetDate(const Name: string; const Value: TDate): TPspEntityQuery;
begin
  FInner.SetDate(Name, Value);
  Result := Self;
end;

function TPspEntityQuery.SetTime(const Name: string; const Value: TTime): TPspEntityQuery;
begin
  FInner.SetTime(Name, Value);
  Result := Self;
end;

function TPspEntityQuery.SetDateTime(const Name: string; const Value: TDateTime): TPspEntityQuery;
begin
  FInner.SetDateTime(Name, Value);
  Result := Self;
end;

function TPspEntityQuery.SetInstant(const Name: string; const Value: TInstant): TPspEntityQuery;
begin
  FInner.SetInstant(Name, Value);
  Result := Self;
end;

function TPspEntityQuery.SetNull(const Name: string): TPspEntityQuery;
begin
  FInner.SetNull(Name);
  Result := Self;
end;

function TPspEntityQuery.SetIntegers(const Name: string; Values: TList<Int>): TPspEntityQuery;
begin
  FInner.SetIntegers(Name, Values);
  Result := Self;
end;

function TPspEntityQuery.SetTexts(const Name: string; Values: TList<String>): TPspEntityQuery;
begin
  FInner.SetTexts(Name, Values);
  Result := Self;
end;

function TPspEntityQuery.SetFirst(Offset: Int64): TPspEntityQuery;
begin
  FInner.SetFirst(Offset);
  Result := Self;
end;

function TPspEntityQuery.SetMax(Limit: Int64): TPspEntityQuery;
begin
  FInner.SetMax(Limit);
  Result := Self;
end;

procedure TPspEntityQuery.List(Into: TList<TPspBean>);
var
  Found: TList<TObject>;
begin
  Found := TList<TObject>.Create();
  FInner.List(Found);
  Give(Found, Into);
end;

function TPspEntityQuery.First: TPspBean;
begin
  Result := TPspBean(FInner.First());
end;

function TPspEntityQuery.Count: Int64;
begin
  Result := FInner.Count();
end;

procedure TPspEntityQuery.Rows(Into: TList<TPspRow>);
begin
  FInner.Rows(Into);
end;

function TPspEntityQuery.FirstRow: TPspRow;
begin
  Result := FInner.FirstRow();
end;

function TPspEntityQuery.Execute: Int;
begin
  Result := FInner.Execute();
end;

function TPspEntityDao.CreateQuery(const Text: string): TPspEntityQuery;
begin
  Result := TPspEntityQuery.Create(Access().CreateQuery(Text));
end;

function TPspEntityDao.NamedQuery(const Name: string): TPspEntityQuery;
begin
  Result := TPspEntityQuery.Create(Access().NamedQuery(Name));
end;

function TPspEntityDao.Need(Entity: TPspBean; const PropertyName: string): Int;
begin
  Result := Access().Need(Entity, PropertyName);
end;

procedure TPspEntityDao.LoadChildrenOf(Entities: TList<TPspBean>; const PropertyName: string);
begin
  Access().LoadChildrenOf(Plain(Entities), PropertyName);
end;

procedure TPspEntityDao.FindFiltered(Example: TPspExample; Into: TList<TPspBean>);
var
  Found: TList<TObject>;
begin
  Found := TList<TObject>.Create();
  Access().FindFiltered(Example, Found);
  Give(Found, Into);
end;

procedure TPspEntityDao.FindSome(Example: TPspExample; Offset, Limit: Int64; Into: TList<TPspBean>);
var
  Found: TList<TObject>;
begin
  Found := TList<TObject>.Create();
  Access().FindSome(Example, Offset, Limit, Found);
  Give(Found, Into);
end;

function TPspEntityDao.FindFirst(Example: TPspExample; Target: TPspBean): Boolean;
begin
  Result := Access().FindFirst(Example, Target);
end;

function TPspEntityDao.CountFiltered(Example: TPspExample): Int64;
begin
  Result := Access().CountFiltered(Example);
end;

procedure TPspEntityDao.CountBy(Example: TPspExample; const PropertyName: string; Into: TList<TPspCount>);
begin
  Access().CountBy(Example, PropertyName, Into);
end;

function TPspEntityDao.SumOf(Example: TPspExample; const PropertyName: string): Int64;
begin
  Result := Access().SumOf(Example, PropertyName);
end;

function TPspEntityDao.SumFloatOf(Example: TPspExample; const PropertyName: string): Float64;
begin
  Result := Access().SumFloatOf(Example, PropertyName);
end;

function TPspEntityDao.SortProperty(const Column: string): string;
begin
  Result := Column;
end;

procedure TPspEntityDao.FindForTable(Example: TPspExample; Table: TPspTable; Into: TList<TPspBean>);
var
  Found: TList<TObject>;
  FirstProperty: string;
begin
  if Table = nil then
    raise EPspMapping.Create(Self.ClassName + '.FindForTable: manca la tabella');
  FirstProperty := SortProperty(Table.SortColumn);
  { prima il totale: è da quello che la tabella sa quali pagine esistono. Con lo stesso ordine
    dell'elenco: attraverso un legame l'ordine toglie le righe che non hanno l'oggetto legato }
  Table.Total := Int(Access().CountSorted(Example, FirstProperty));
  Found := TList<TObject>.Create();
  Access().FindSorted(Example, FirstProperty, Table.Descending, Table.Offset, Table.PageSize, Found);
  Give(Found, Into);
end;

function TPspEntityDao.Find(KeyValue: Int64): TPspBean;
begin
  Result := TPspBean(Access().Find(KeyValue));
end;

function TPspEntityDao.Require(KeyValue: Int64): TPspBean;
begin
  Result := TPspBean(Access().Require(KeyValue));
end;

procedure TPspEntityDao.Query(Example: TPspExample; Into: TList<TPspBean>);
var
  Found: TList<TObject>;
begin
  Found := TList<TObject>.Create();
  Access().Query(Example, Found);
  Give(Found, Into);
end;

procedure TPspEntityDao.QuerySome(Example: TPspExample; Offset, Limit: Int64; Into: TList<TPspBean>);
var
  Found: TList<TObject>;
begin
  Found := TList<TObject>.Create();
  Access().QuerySome(Example, Offset, Limit, Found);
  Give(Found, Into);
end;

function TPspEntityDao.QueryFirst(Example: TPspExample): TPspBean;
begin
  Result := TPspBean(Access().QueryFirst(Example));
end;

function TPspEntityDao.Refresh(Entity: TPspBean): Boolean;
begin
  Result := Access().Refresh(Entity);
end;

procedure TPspEntityDao.Evict(Entity: TPspBean);
begin
  Access().Evict(Entity);
end;

function TPspEntityDao.Contains(Entity: TPspBean): Boolean;
begin
  Result := Access().Contains(Entity);
end;

procedure TPspEntityDao.Clear;
begin
  Access().Clear();
end;

function TPspEntityDao.Persist(Entity: TPspBean): Int64;
begin
  Result := Access().Persist(Entity);
end;

procedure TPspEntityDao.Remove(Entity: TPspBean);
begin
  Access().Remove(Entity);
end;

function TPspEntityDao.Flush: Int;
begin
  Result := Access().Flush();
end;

initialization
  GDescribing := TPspLock.Create();
  OrmUseRegistry(TPspOrmRegistry.Create());

end.
