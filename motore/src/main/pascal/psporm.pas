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

   Ciò che non c'è: nessun caricamento pigro. *)
unit psporm;

interface

uses
  SysUtils, StrUtils, Generics.Collections, DateUtils, pspscript, pspdate, basedb.target, basedb.connection, pspdb, pspbean,
  pspmapping, pspdao, psptable;

type
  { La dichiarazione di una classe non sta in piedi: manca la tabella, una proprietà non esiste,
    un nome non è un nome. È un errore di chi scrive il sito, non dei dati. }
  EPspMapping = class(Exception);
  { Load non ha trovato la riga. }
  EPspNotFound = class(EPspDataError);

  { Una proprietà e la sua colonna. }
  TPspEntityColumn = class
  public
    Prop: TPspBeanProperty;
    Column: string;
    { zero, testo vuoto e falso si scrivono NULL }
    EmptyIsNull: Boolean;
  end;

  { Un'associazione della classe: la proprietà oggetto o lista, e il legame. }
  TPspEntityLink = class
  public
    Nested: TPspNestedProperty;
    By, OrderBy: string;
    IsList: Boolean;
    { '' (nulla), 'save' (ciò che la sessione scrive dell'oggetto lo scrive anche dei legati),
      'all' (in più, tolto l'oggetto si tolgono i legati di una lista) }
    Cascade: string;
    { un elemento tolto dalla lista è una riga da togliere }
    Orphans: Boolean;
  end;

  { La dichiarazione di una classe, controllata e messa in ordine: ciò che serve a comporre l'SQL. }
  TPspEntityPlan = class
  public
    Links: TList<TPspEntityLink>;
    { nil se la classe non ha una colonna per quella proprietà; senza badare a maiuscole }
    function ColumnOf(const PropertyName: string): TPspEntityColumn;
    function LinkOf(const PropertyName: string): TPspEntityLink;
  public
    TypeName, Table, Database: string;
    Key: TPspEntityColumn;
    { tutte, chiave compresa, nell'ordine delle proprietà della classe }
    Columns: TList<TPspEntityColumn>;
    { 'id, nome, prezzo_cent' }
    function ColumnList: string;
  end;

  { Come si confronta una proprietà con un valore, nei criteri aggiunti a un esempio. }
  TPspCompare = (pcEqual, pcNotEqual, pcLess, pcLessOrEqual, pcGreater, pcGreaterOrEqual, pcContains, pcStartsWith,
    pcIsNull, pcIsNotNull);

  TPspCriterion = class
  public
    PropertyName: string;
    Compare: TPspCompare;
    { il tipo che la proprietà deve avere, e il valore }
    Kind: TPspPropertyKind;
    Value: TPspValue;
  end;

  TPspOrder = class
  public
    PropertyName: string;
    Descending: Boolean;
  end;

  (* Una ricerca per esempio: un oggetto della classe con dentro i valori cercati, e come cercarli.
     Le proprietà dell'esempio che hanno un valore diventano condizioni, tutte da soddisfare; zero,
     testo vuoto, falso e una data mai assegnata vogliono dire «questa proprietà non conta» (in
     Pascal non c'è un «nullo» per dirlo): per cercare proprio lo zero o il falso si aggiunge un
     criterio (WhereInteger, WhereBoolean). Le ore (TTime) e gli istanti non fanno mai da esempio.
     Se l'esempio ha la chiave, conta solo quella.

       Esempio := TPspExample.Create(Cercato).Contains().IgnoreCase().OrderBy('Nome');

     I metodi restituiscono l'esempio stesso, per scriverli in fila. Un nome di proprietà sbagliato
     lo dice il DAO quando cerca (EPspMapping). *)
  TPspExample = class
  private
    FSample: TPspBean;
    FContains, FStartsWith, FIgnoreCase: Boolean;
    FExcluded: TList<String>;
    FCriteria: TList<TPspCriterion>;
    FOrders: TList<TPspOrder>;
    function Add(const PropertyName: string; Compare: TPspCompare; Kind: TPspPropertyKind; const Value: TPspValue): TPspExample;
  public
    { Sample può essere nil: valgono solo i criteri aggiunti. }
    constructor Create(Sample: TPspBean);
    { I testi dell'esempio si cercano dentro la colonna («contiene»), o al suo inizio, invece che uguali. }
    function Contains: TPspExample;
    function StartsWith: TPspExample;
    { I testi si confrontano senza badare a maiuscole (anche quelli dei criteri aggiunti). }
    function IgnoreCase: TPspExample;
    { Una proprietà dell'esempio che non deve fare da condizione. }
    function Exclude(const PropertyName: string): TPspExample;
    { Criteri in più, oltre a ciò che dice l'esempio. }
    function WhereInteger(const PropertyName: string; Compare: TPspCompare; Value: Int64): TPspExample;
    function WhereText(const PropertyName: string; Compare: TPspCompare; const Value: string): TPspExample;
    function WhereFloat(const PropertyName: string; Compare: TPspCompare; Value: Float64): TPspExample;
    function WhereBoolean(const PropertyName: string; Value: Boolean): TPspExample;
    function WhereDate(const PropertyName: string; Compare: TPspCompare; const Value: TDate): TPspExample;
    function WhereDateTime(const PropertyName: string; Compare: TPspCompare; const Value: TDateTime): TPspExample;
    function WhereNull(const PropertyName: string): TPspExample;
    function WhereNotNull(const PropertyName: string): TPspExample;
    { L'ordine: più chiamate, più chiavi d'ordinamento. In fondo va sempre la chiave della tabella,
      perché le pagine non si scambino le righe. }
    function OrderBy(const PropertyName: string): TPspExample;
    function OrderByDescending(const PropertyName: string): TPspExample;
    function Sample: TPspBean;
    function IsContains: Boolean;
    function IsStartsWith: Boolean;
    function IsIgnoreCase: Boolean;
    function IsExcluded(const PropertyName: string): Boolean;
    function Criteria: TList<TPspCriterion>;
    function Orders: TList<TPspOrder>;
  end;

  { Un valore da legare a un parametro dell'istruzione composta. }
  TPspBoundValue = class
  public
    Param, What: string;
    Kind: TPspPropertyKind;
    Value: TPspValue;
  end;

  { Un oggetto seguito dalla sessione: la riga di quella chiave, in quella tabella. }
  TPspTracked = class
  public
    Entity: TPspBean;
    Plan: TPspEntityPlan;
    Key: Int64;
    { il valore di ogni colonna del piano quando l'oggetto è stato letto o scritto l'ultima volta,
      come testo: ciò che Flush confronta }
    Snapshot: TList<String>;
    { da togliere dalla base al prossimo Flush }
    Removed: Boolean;
    { non più seguito: il suo posto nell'elenco resta, vuoto }
    Gone: Boolean;
    { le liste di cui la sessione sa che cosa c'è nella base (caricate con LoadChildren, o di un
      oggetto nato con Persist): per nome della proprietà in minuscolo, le chiavi delle righe }
    Known: TOrderedDictionary<string, TList<Int64>>;
  end;

  { Gli oggetti seguiti durante una richiesta (o un giro di un lavoro): per classe e chiave ce n'è
    uno solo. Sta attaccata alla sessione dei dati (TPspDbSession.Attachment), così i DAO di una
    richiesta la condividono; non si crea a mano: la usano i metodi del DAO. }
  TPspEntitySession = class(TPspDbAttachment)
  private
    FByKey: TOrderedDictionary<string, TPspTracked>;
    { gli stessi, nell'ordine in cui sono stati seguiti }
    FAll: TList<TPspTracked>;
    FCount: Int;
    function ChangedColumns(Found: TPspTracked): TList<Int>;
    function CascadeLink(Db: TPspDbSession; Found: TPspTracked; Link: TPspEntityLink): Int;
    procedure RemoveChildren(Db: TPspDbSession; Found: TPspTracked);
    procedure WriteChanges(Db: TPspDbSession; Found: TPspTracked; Changed: TList<Int>);
    function NameOf(const TypeName: string; Key: Int64): string;
  public
    constructor Create;
    { Nil se quella riga non è seguita. }
    function Find(const TypeName: string; Key: Int64): TPspTracked;
    function Track(Plan: TPspEntityPlan; Entity: TPspBean; Key: Int64): TPspTracked;
    procedure Forget(const TypeName: string; Key: Int64);
    procedure Clear;
    { quanti oggetti segue }
    function Count: Int;
    { Da adesso «com'era» è com'è ora. }
    procedure Remember(Found: TPspTracked);
    { Porta nella base i legati di un oggetto seguito, per i legami dichiarati con cascade: l'oggetto
      di un Reference che non ha ancora una riga nasce, e la sua chiave va nel legame; gli elementi
      di una lista nota ricevono la chiave dell'oggetto, quelli nuovi nascono, quelli staccati si
      riscrivono, e con orphans le righe degli elementi tolti dalla lista vanno via. Restituisce
      quante righe ha scritto o tolto. }
    function Cascade(Db: TPspDbSession; Found: TPspTracked): Int;
    { La lista PropertyName di Found è nota: nella base ci sono le righe con quelle chiavi. }
    procedure KnowList(Found: TPspTracked; const PropertyName: string; Keys: TList<Int64>);
    { Scrive ciò che è cambiato negli oggetti seguiti (solo le colonne cambiate), poi toglie le
      righe degli oggetti da togliere; OnlyDatabase restringe a una base, '' vuol dire tutte.
      Restituisce quante righe ha scritto o tolto. Una riga che non c'è più: EPspNotFound. }
    function Flush(Db: TPspDbSession; const OnlyDatabase: string): Int;
    procedure BeforeCommit(Db: TPspDbSession; const Conn: string); override;
    procedure AfterRollback(const Conn: string); override;
    function Unwritten: string; override;
  end;

  TPspEntityDao = class(TPspDao)
  private
    FPlan: TPspEntityPlan;
    function Entities: TPspEntitySession;
    { Vero se Entity è proprio l'oggetto che la sessione segue per la sua chiave. }
    function IsFollowed(Entity: TPspBean): Boolean;
    procedure NeedFollowed(Entity: TPspBean; const What: string);
    { L'oggetto che la sessione segue per la riga letta in Row: quello che c'era già, oppure Row
      stesso, che da qui è seguito. }
    function Adopt(Source: TPspEntityPlan; Row: TPspBean): TPspBean;
    procedure BindValue(const Param: string; Kind: TPspPropertyKind; const Value: TPspValue; const What: string);
    function ColumnFor(const PropertyName, What: string): TPspEntityColumn;
    function Condition(Column: TPspEntityColumn; Compare: TPspCompare; Kind: TPspPropertyKind; const Value: TPspValue;
      IgnoreCase: Boolean; Bound: TList<TPspBoundValue>): string;
    function WhereOf(Example: TPspExample; Bound: TList<TPspBoundValue>): string;
    function OrderOf(Example: TPspExample; const FirstProperty: string; FirstDescending: Boolean): string;
    procedure Search(Example: TPspExample; const Order: string; Offset, Limit: Int64; Into: TList<TPspBean>; Followed: Boolean);
    procedure Bind(const Param: string; Entity: TPspBean; Column: TPspEntityColumn);
    procedure Fill(Target: TPspBean);
    procedure FillWith(Source: TPspEntityPlan; Target: TPspBean);
    function LinkFor(const PropertyName, What: string; IsList: Boolean): TPspEntityLink;
    procedure ReadRelated(Related: TPspEntityPlan; RelatedClass: TPspBeanClass; Match: TPspEntityColumn; Keys: TList<Int64>;
      const Order: string; Into: TList<TPspBean>);
    procedure NeedSameClass(Entity: TPspBean; const What: string);
    function KeyOf(Entity: TPspBean): Int64;
  protected
    { Un oggetto nuovo della classe di questo DAO: Result := TCategoria.Create(). }
    function NewEntity: TPspBean; virtual; abstract;
    { La dichiarazione della classe, letta una volta per DAO. }
    function Plan: TPspEntityPlan;
    { L'ordine di una ricerca che non ne chiede uno: qui la chiave; un DAO può dirne un altro
      (Into.OrderBy('Nome')). }
    procedure DefaultOrder(Into: TPspExample); virtual;
  public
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
    { ---- per esempio ---- }
    { Le righe che somigliano all'esempio, nel suo ordine, aggiunte a Into. Example nil: tutte. }
    procedure FindFiltered(Example: TPspExample; Into: TList<TPspBean>);
    { Lo stesso, saltandone Offset e prendendone al più Limit. }
    procedure FindSome(Example: TPspExample; Offset, Limit: Int64; Into: TList<TPspBean>);
    { La prima, dentro Target. Falso, e Target resta com'è, se non ce n'è. }
    function FindFirst(Example: TPspExample; Target: TPspBean): Boolean;
    function CountFiltered(Example: TPspExample): Int64;
    { Una pagina per una TPspTable che ha già letto la richiesta (ReadRequest): il totale va nella
      tabella, l'ordine è la colonna scelta da chi guarda (il nome della colonna della tabella è
      quello di una proprietà), poi quello dell'esempio; le righe sono quelle della pagina. }
    procedure FindForTable(Example: TPspExample; Table: TPspTable; Into: TList<TPspBean>);
    { ---- oggetti seguiti dalla sessione: la stessa riga è lo stesso oggetto ---- }
    { L'oggetto della riga con quella chiave: lo stesso a ogni chiamata nella richiesta, da
      qualunque DAO. Nil se la riga non c'è (in Blaise usare un nil fa cadere il programma: si
      controlla, oppure si chiama Require). }
    function Find(KeyValue: Int64): TPspBean;
    { Come Find, ma la riga deve esserci: altrimenti EPspNotFound. }
    function Require(KeyValue: Int64): TPspBean;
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

{ La sessione delle entità di una sessione dei dati: la crea alla prima richiesta. }
function PspEntitySession(Db: TPspDbSession): TPspEntitySession;

{ Le associazioni di un piano guardate fino in fondo: la classe legata esiste, ha una tabella, e
  il legame è una sua colonna intera. Un errore: EPspMapping. (PspEntityPlan non lo fa, perché due
  classi possono nominarsi a vicenda.) }
procedure PspCheckLinks(Found: TPspEntityPlan);
{ La dichiarazione di Entity (il suo metodo Mapping, poi il file del sito), controllata. Nil se la
  classe non dichiara una tabella: non è un'entità. Un errore nella dichiarazione: EPspMapping. }
function PspEntityPlan(Entity: TPspBean): TPspEntityPlan;
{ Prova la dichiarazione di ogni classe del registro che ha una tabella contro la base vera
  (un'istruzione che non legge righe): '' se va tutto bene, altrimenti che cosa non va, per
  l'avvio del server. }
function PspMappingProblem(Session: TPspDbSession; Registry: TPspBeanRegistry): string;

implementation

function TPspEntityPlan.ColumnList: string;
var
  Index: Int;
begin
  Result := '';
  for Index := 0 to Columns.Count - 1 do
  begin
    if Index > 0 then
      Result := Result + ', ';
    Result := Result + Columns[Index].Column;
  end;
end;

function TPspEntityPlan.ColumnOf(const PropertyName: string): TPspEntityColumn;
var
  Index: Int;
begin
  Result := nil;
  for Index := 0 to Columns.Count - 1 do
    if Columns[Index].Prop.LowerName = LowerCase(PropertyName) then
      Result := Columns[Index];
end;

function TPspEntityPlan.LinkOf(const PropertyName: string): TPspEntityLink;
var
  Index: Int;
begin
  Result := nil;
  for Index := 0 to Links.Count - 1 do
    if Links[Index].Nested.LowerName = LowerCase(PropertyName) then
      Result := Links[Index];
end;

{ Il piano della classe legata da Link. }
function RelatedPlan(Found: TPspEntityPlan; Link: TPspEntityLink; out RelatedClass: TPspBeanClass): TPspEntityPlan;
begin
  RelatedClass := PspBeans().FindClass(Link.Nested.TypeName);
  if RelatedClass = nil then
    raise EPspMapping.Create(Found.TypeName + '.' + Link.Nested.Name + ': la classe ' + Link.Nested.TypeName
      + ' non è fra quelle descritte dal generatore');
  Result := PspEntityPlan(RelatedClass.NewBean());
  if Result = nil then
    raise EPspMapping.Create(Found.TypeName + '.' + Link.Nested.Name + ': la classe ' + Link.Nested.TypeName
      + ' non dichiara una tabella');
end;

procedure PspCheckLinks(Found: TPspEntityPlan);
var
  Index: Int;
  Link: TPspEntityLink;
  Related: TPspEntityPlan;
  RelatedClass: TPspBeanClass;
  Match: TPspEntityColumn;
begin
  for Index := 0 to Found.Links.Count - 1 do
  begin
    Link := Found.Links[Index];
    Related := RelatedPlan(Found, Link, RelatedClass);
    if not Link.IsList then
      Continue;
    Match := Related.ColumnOf(Link.By);
    if (Match = nil) or (Match.Prop.Kind <> propInteger) then
      raise EPspMapping.Create(Found.TypeName + '.' + Link.Nested.Name + ': il legame «' + Link.By
        + '» non è una proprietà intera con una colonna della classe ' + Related.TypeName);
    if (Link.OrderBy <> '') and (Related.ColumnOf(Link.OrderBy) = nil) then
      raise EPspMapping.Create(Found.TypeName + '.' + Link.Nested.Name + ': l''ordine «' + Link.OrderBy
        + '» non è una proprietà con una colonna della classe ' + Related.TypeName);
  end;
end;

function PspEntityPlan(Entity: TPspBean): TPspEntityPlan;
var
  Nested: TList<TPspNestedProperty>;
  Wanted: TPspAssociation;
  Link: TPspEntityLink;
  Match: TPspEntityColumn;
  Declared: TPspMapping;
  Properties: TList<TPspBeanProperty>;
  Named: TList<String>;
  Found: TPspBeanProperty;
  Item: TPspEntityColumn;
  Index, Other: Int;
  Title, KeyName: string;
begin
  Result := nil;
  Title := Entity.ClassName;
  Declared := TPspMapping.Create();
  Entity.Mapping(Declared);
  Declared.ReplaceWith(PspDeclaredMapping(Entity.ClassName));
  if Declared.TableName() = '' then
    Exit;
  if not PspIsSqlName(Declared.TableName()) then
    raise EPspMapping.Create(Title + ': «' + Declared.TableName() + '» non è il nome di una tabella (lettere, cifre e trattini bassi)');
  if Declared.DatabaseName() = '' then
    raise EPspMapping.Create(Title + ': manca la base di dati della tabella ' + Declared.TableName() + ' (Database nel metodo Mapping, db nel file del sito)');
  { le published e quelle della sezione public: per una tabella sono colonne tutte e due }
  Properties := PspBeanPersistent(Entity);
  { ciò che la dichiarazione nomina deve esistere }
  Named := Declared.Named();
  for Index := 0 to Named.Count - 1 do
    if PspBeanPersistentProperty(Entity, Named[Index]) = nil then
      raise EPspMapping.Create(Title + ': la classe non ha una proprietà «' + Named[Index] + '» da conservare');
  Nested := PspBeanPersistentNested(Entity);
  Result := TPspEntityPlan.Create();
  Result.TypeName := Title;
  Result.Table := Declared.TableName();
  Result.Database := Declared.DatabaseName();
  Result.Columns := TList<TPspEntityColumn>.Create();
  Result.Key := nil;
  KeyName := LowerCase(Declared.KeyName());
  for Index := 0 to Properties.Count - 1 do
  begin
    Found := Properties[Index];
    if Declared.IsSkipped(Found.Name) then
      Continue;
    { con OnlyListed sono colonne solo la chiave e ciò che la dichiarazione elenca }
    if Declared.IsOnlyListed() and not Declared.IsListed(Found.Name) and (Found.LowerName <> KeyName) then
      Continue;
    { una proprietà di sola lettura è calcolata: non ha una colonna, a meno che la si dichiari }
    if not Found.Writable then
    begin
      if Declared.ColumnOf(Found.Name) <> '' then
        raise EPspMapping.Create(Title + ': la proprietà «' + Found.Name + '» è di sola lettura, non può avere una colonna');
      Continue;
    end;
    if Found.Kind = propOther then
      raise EPspMapping.Create(Title + ': la proprietà «' + Found.Name + '» è di un tipo che non si conserva in una colonna: va esclusa (Skip)');
    Item := TPspEntityColumn.Create();
    Item.Prop := Found;
    Item.Column := Declared.ColumnOf(Found.Name);
    if Item.Column = '' then
      Item.Column := PspColumnName(Found.Name);
    Item.EmptyIsNull := Declared.IsEmptyNull(Found.Name);
    if not PspIsSqlName(Item.Column) then
      raise EPspMapping.Create(Title + ': «' + Item.Column + '» (proprietà ' + Found.Name + ') non è il nome di una colonna (lettere, cifre e trattini bassi)');
    for Other := 0 to Result.Columns.Count - 1 do
      if LowerCase(Result.Columns[Other].Column) = LowerCase(Item.Column) then
        raise EPspMapping.Create(Title + ': le proprietà «' + Result.Columns[Other].Prop.Name + '» e «' + Found.Name
          + '» hanno la stessa colonna, ' + Item.Column);
    Result.Columns.Add(Item);
    if Found.LowerName = KeyName then
      Result.Key := Item;
  end;
  if Result.Key = nil then
    raise EPspMapping.Create(Title + ': la chiave «' + Declared.KeyName() + '» non è una proprietà scrivibile della classe');
  { le associazioni: la proprietà oggetto o lista deve esserci e potersi scrivere; per un oggetto
    il legame è una colonna intera di questa classe (per una lista è dell'altra: PspCheckLinks) }
  Result.Links := TList<TPspEntityLink>.Create();
  for Index := 0 to Declared.Associations().Count - 1 do
  begin
    Wanted := Declared.Associations()[Index];
    Link := TPspEntityLink.Create();
    Link.Nested := nil;
    for Other := 0 to Nested.Count - 1 do
      if Nested[Other].LowerName = LowerCase(Wanted.PropertyName) then
        Link.Nested := Nested[Other];
    if Link.Nested = nil then
      raise EPspMapping.Create(Title + ': la classe non ha una proprietà «' + Wanted.PropertyName
        + '» che sia un oggetto o una lista di oggetti del sito');
    if Link.Nested.IsList <> Wanted.IsList then
    begin
      if Wanted.IsList then
        raise EPspMapping.Create(Title + ': la proprietà «' + Link.Nested.Name + '» è un oggetto, non una lista: si dichiara con Reference')
      else
        raise EPspMapping.Create(Title + ': la proprietà «' + Link.Nested.Name + '» è una lista, non un oggetto: si dichiara con Children');
    end;
    if not Link.Nested.Writable then
      raise EPspMapping.Create(Title + ': la proprietà «' + Link.Nested.Name + '» è di sola lettura: il DAO non potrebbe riempirla');
    Link.By := Wanted.By;
    Link.OrderBy := Wanted.OrderBy;
    Link.IsList := Wanted.IsList;
    Link.Cascade := Wanted.Cascade;
    Link.Orphans := Wanted.Orphans;
    if not Link.IsList and (Link.Cascade = 'all') then
      raise EPspMapping.Create(Title + '.' + Link.Nested.Name + ': per un oggetto legato (Reference) la cascata è solo «save»: togliere una riga non toglie quella a cui punta');
    if Link.Orphans and (not Link.IsList or (Link.Cascade = '')) then
      raise EPspMapping.Create(Title + '.' + Link.Nested.Name + ': «orphans» vale per una lista (Children) dichiarata con cascade');
    if not Link.IsList then
    begin
      Match := Result.ColumnOf(Link.By);
      if (Match = nil) or (Match.Prop.Kind <> propInteger) then
        raise EPspMapping.Create(Title + '.' + Link.Nested.Name + ': il legame «' + Link.By
          + '» non è una proprietà intera con una colonna della classe');
    end;
    Result.Links.Add(Link);
  end;
  if Result.Key.EmptyIsNull then
    raise EPspMapping.Create(Title + ': la chiave «' + Result.Key.Prop.Name + '» non può essere NULL');
  if Result.Key.Prop.Kind <> propInteger then
    raise EPspMapping.Create(Title + ': la chiave «' + Result.Key.Prop.Name + '» dev''essere un numero intero');
end;

function PspMappingProblem(Session: TPspDbSession; Registry: TPspBeanRegistry): string;
var
  Index: Int;
  Entity: TPspBean;
  Found: TPspEntityPlan;
begin
  Result := '';
  for Index := 0 to Registry.ClassCount() - 1 do
  begin
    Found := nil;
    try
      Entity := Registry.ClassAt(Index).NewBean();
      Found := PspEntityPlan(Entity);
    except
      on E: EPspMapping do
        Exit(E.Message);
      on E: Exception do
        { una classe che non si crea da sola (le serve altro) non è un'entità }
        Found := nil;
    end;
    if Found = nil then
      Continue;
    try
      PspCheckLinks(Found);
    except
      on E: EPspMapping do
        Exit(E.Message);
    end;
    try
      Session.Prepare(Found.Database, 'select ' + Found.ColumnList() + ' from ' + Found.Table + ' where 1 = 0');
      Session.EOF();
    except
      on E: Exception do
        Exit(Found.TypeName + ': la tabella ' + Found.Table + ' della base «' + Found.Database
          + '» non corrisponde alla classe (colonne attese: ' + Found.ColumnList() + '): ' + PspDbText(E.Message));
    end;
  end;
end;

function TPspEntityDao.Plan: TPspEntityPlan;
var
  Sample: TPspBean;
begin
  if FPlan = nil then
  begin
    Sample := NewEntity();
    FPlan := PspEntityPlan(Sample);
    if FPlan = nil then
      raise EPspMapping.Create(Self.ClassName + ': la classe ' + Sample.ClassName + ' non dichiara una tabella (il metodo Mapping, o <entity> nel file del sito)');
  end;
  Result := FPlan;
end;

procedure TPspEntityDao.NeedSameClass(Entity: TPspBean; const What: string);
begin
  if Entity = nil then
    raise EPspMapping.Create(Self.ClassName + '.' + What + ': manca l''oggetto');
  if Entity.ClassName <> Plan().TypeName then
    raise EPspMapping.Create(Self.ClassName + '.' + What + ': questo DAO conserva ' + Plan().TypeName + ', non ' + Entity.ClassName);
end;

function TPspEntityDao.KeyOf(Entity: TPspBean): Int64;
begin
  Result := PspBeanLoad(Entity, Plan().Key.Prop).IntValue;
end;

{ Un valore a un parametro dell'istruzione principale di Db, secondo il tipo della proprietà. }
procedure BindKind(Db: TPspDbSession; const Param: string; Kind: TPspPropertyKind; const Value: TPspValue; const What: string);
begin
  case Kind of
    propInteger: Db.ParamInteger(Param, Value.IntValue);
    propBoolean: Db.ParamBoolean(Param, Value.IntValue <> 0);
    propFloat: Db.ParamFloat(Param, Value.FloatValue);
    propText: Db.ParamText(Param, Value.Text);
    { la data zero (una proprietà mai assegnata) parte come NULL: lo fa la sessione }
    propDate: Db.ParamDate(Param, PspToDate(Value, What));
    propTime: Db.ParamTime(Param, PspToTime(Value, What));
    propDateTime: Db.ParamDateTime(Param, PspToDateTime(Value, What));
    propInstant: Db.ParamInstant(Param, PspToInstant(Value, What));
  end;
end;

{ La proprietà di Entity che sta in Column, al parametro Param. }
procedure BindColumn(Db: TPspDbSession; const TypeName, Param: string; Entity: TPspBean; Column: TPspEntityColumn);
var
  Value: TPspValue;
begin
  Value := PspBeanLoad(Entity, Column.Prop);
  if Column.EmptyIsNull and (((Column.Prop.Kind = propText) and (Value.Text = ''))
    or (((Column.Prop.Kind = propInteger) or (Column.Prop.Kind = propBoolean)) and (Value.IntValue = 0))
    or ((Column.Prop.Kind = propFloat) and (Value.FloatValue = 0))) then
  begin
    Db.ParamNull(Param);
    Exit;
  end;
  BindKind(Db, Param, Column.Prop.Kind, Value, TypeName + '.' + Column.Prop.Name);
end;

{ Il valore di una proprietà come testo, per confrontare com'era con com'è. }
function ValueText(Kind: TPspPropertyKind; const Value: TPspValue; const What: string): string;
begin
  case Kind of
    propInteger, propBoolean: Result := IntToStr(Value.IntValue);
    propFloat: Result := FloatToStr(Value.FloatValue);
    propText: Result := 't' + Value.Text;
    propDate: Result := PspToDate(Value, What).ToString();
    propTime: Result := PspToTime(Value, What).ToString();
    propDateTime: Result := PspToDateTime(Value, What).ToString();
    propInstant: Result := IntToStr(PspToInstant(Value, What).ToUnixMillis());
  else
    Result := '';
  end;
end;

{ Una riga nuova per Entity nella tabella di Plan; con la chiave a zero il numero lo dà la base, e
  l'oggetto lo riceve. Restituisce la chiave. }
function InsertRow(Db: TPspDbSession; Plan: TPspEntityPlan; Entity: TPspBean): Int64;
var
  Index, Position: Int;
  Names, Marks: string;
  WithKey: Boolean;
  Column: TPspEntityColumn;
begin
  Result := PspBeanLoad(Entity, Plan.Key.Prop).IntValue;
  { con la chiave a zero la colonna non si scrive: il numero lo dà la base }
  WithKey := Result <> 0;
  Names := '';
  Marks := '';
  Position := 0;
  for Index := 0 to Plan.Columns.Count - 1 do
  begin
    Column := Plan.Columns[Index];
    if (Column = Plan.Key) and not WithKey then
      Continue;
    if Position > 0 then
    begin
      Names := Names + ', ';
      Marks := Marks + ', ';
    end;
    Names := Names + Column.Column;
    Marks := Marks + ':p' + IntToStr(Index);
    Position := Position + 1;
  end;
  try
    Db.Prepare(Plan.Database, 'insert into ' + Plan.Table + ' (' + Names + ') values (' + Marks + ')');
    for Index := 0 to Plan.Columns.Count - 1 do
    begin
      Column := Plan.Columns[Index];
      if (Column = Plan.Key) and not WithKey then
        Continue;
      BindColumn(Db, Plan.TypeName, 'p' + IntToStr(Index), Entity, Column);
    end;
    Db.Execute();
    if not WithKey then
    begin
      Result := Db.LastId(Plan.Database);
      PspBeanStore(Entity, Plan.Key.Prop, PspInteger(Result));
    end;
  except
    on E: Exception do
    begin
      PspTranslateDataError(E);
      raise;
    end;
  end;
end;

procedure TPspEntityDao.Bind(const Param: string; Entity: TPspBean; Column: TPspEntityColumn);
begin
  BindColumn(Db(), Plan().TypeName, Param, Entity, Column);
end;

procedure TPspEntityDao.BindValue(const Param: string; Kind: TPspPropertyKind; const Value: TPspValue; const What: string);
begin
  BindKind(Db(), Param, Kind, Value, What);
end;

procedure TPspEntityDao.DefaultOrder(Into: TPspExample);
begin
end;

function TPspEntityDao.ColumnFor(const PropertyName, What: string): TPspEntityColumn;
begin
  Result := Plan().ColumnOf(PropertyName);
  if Result = nil then
    raise EPspMapping.Create(Self.ClassName + ': ' + What + ': la classe ' + Plan().TypeName + ' non ha una colonna per la proprietà «'
      + PropertyName + '»');
end;

{ Una condizione su una colonna; il valore, se c'è, va fra quelli da legare. Il «contiene» non usa
  like: i segni % e _ dentro il testo cercato resterebbero jolly, e la clausola escape non accetta
  ovunque un parametro. Ogni base ha la sua funzione che dice dove un testo sta dentro un altro. }
function TPspEntityDao.Condition(Column: TPspEntityColumn; Compare: TPspCompare; Kind: TPspPropertyKind; const Value: TPspValue;
  IgnoreCase: Boolean; Bound: TList<TPspBoundValue>): string;
var
  Item: TPspBoundValue;
  Left, Right, Found: string;
begin
  if Compare = pcIsNull then
    Exit(Column.Column + ' is null');
  if Compare = pcIsNotNull then
    Exit(Column.Column + ' is not null');
  if Kind <> Column.Prop.Kind then
    raise EPspMapping.Create(Self.ClassName + ': il criterio sulla proprietà «' + Column.Prop.Name + '» di ' + Plan().TypeName
      + ' ha un valore di un altro tipo');
  if ((Compare = pcContains) or (Compare = pcStartsWith)) and (Kind <> propText) then
    raise EPspMapping.Create(Self.ClassName + ': «contiene» e «comincia con» valgono solo per i testi, non per la proprietà «'
      + Column.Prop.Name + '» di ' + Plan().TypeName);
  Item := TPspBoundValue.Create();
  Item.Param := 'w' + IntToStr(Bound.Count);
  Item.What := Plan().TypeName + '.' + Column.Prop.Name;
  Item.Kind := Kind;
  Item.Value := Value;
  Bound.Add(Item);
  Left := Column.Column;
  Right := ':' + Item.Param;
  if IgnoreCase and (Kind = propText) then
  begin
    Left := 'lower(' + Left + ')';
    Right := 'lower(' + Right + ')';
  end;
  case Compare of
    pcEqual: Result := Left + ' = ' + Right;
    pcNotEqual: Result := Left + ' <> ' + Right;
    pcLess: Result := Left + ' < ' + Right;
    pcLessOrEqual: Result := Left + ' <= ' + Right;
    pcGreater: Result := Left + ' > ' + Right;
    pcGreaterOrEqual: Result := Left + ' >= ' + Right;
  else
    begin
      case Db().Connection(Plan().Database).Kind of
        dkPostgres: Found := 'strpos(' + Left + ', ' + Right + ')';
        dkMysql: Found := 'locate(' + Right + ', ' + Left + ')';
      else
        Found := 'instr(' + Left + ', ' + Right + ')';
      end;
      if Compare = pcContains then
        Result := Found + ' > 0'
      else
        Result := Found + ' = 1';
    end;
  end;
end;

{ ' where …' oppure ''. }
function TPspEntityDao.WhereOf(Example: TPspExample; Bound: TList<TPspBoundValue>): string;
var
  Index: Int;
  Column: TPspEntityColumn;
  Value: TPspValue;
  Counts: Boolean;
  Compare: TPspCompare;
  Parts: TList<String>;
  Criterion: TPspCriterion;
begin
  Result := '';
  if Example = nil then
    Exit;
  Parts := TList<String>.Create();
  if Example.Sample() <> nil then
  begin
    NeedSameClass(Example.Sample(), 'FindFiltered');
    for Index := 0 to Example.Criteria().Count - 1 do
      ColumnFor(Example.Criteria()[Index].PropertyName, 'criterio');
    if KeyOf(Example.Sample()) <> 0 then
      { un esempio con la chiave cerca quella riga: il resto dell'esempio non conta }
      Parts.Add(Condition(Plan().Key, pcEqual, propInteger, PspInteger(KeyOf(Example.Sample())), False, Bound))
    else
      for Index := 0 to Plan().Columns.Count - 1 do
      begin
        Column := Plan().Columns[Index];
        if Example.IsExcluded(Column.Prop.Name) then
          Continue;
        Value := PspBeanLoad(Example.Sample(), Column.Prop);
        Compare := pcEqual;
        case Column.Prop.Kind of
          propInteger, propBoolean: Counts := Value.IntValue <> 0;
          propFloat: Counts := Value.FloatValue <> 0;
          propText:
            begin
              Counts := Value.Text <> '';
              if Example.IsContains() then
                Compare := pcContains
              else if Example.IsStartsWith() then
                Compare := pcStartsWith;
            end;
          propDate: Counts := PspToDate(Value, Column.Prop.Name).Year <> 0;
          propDateTime: Counts := PspToDateTime(Value, Column.Prop.Name).Date.Year <> 0;
        else
          Counts := False;
        end;
        if Counts then
          Parts.Add(Condition(Column, Compare, Column.Prop.Kind, Value, Example.IsIgnoreCase(), Bound));
      end;
  end;
  for Index := 0 to Example.Criteria().Count - 1 do
  begin
    Criterion := Example.Criteria()[Index];
    Parts.Add(Condition(ColumnFor(Criterion.PropertyName, 'criterio'), Criterion.Compare, Criterion.Kind, Criterion.Value,
      Example.IsIgnoreCase(), Bound));
  end;
  for Index := 0 to Parts.Count - 1 do
    if Index = 0 then
      Result := ' where ' + Parts[Index]
    else
      Result := Result + ' and ' + Parts[Index];
end;

{ ' order by …': prima la colonna chiesta da fuori (una tabella), poi l'ordine dell'esempio o
  quello del DAO, in fondo la chiave. }
function TPspEntityDao.OrderOf(Example: TPspExample; const FirstProperty: string; FirstDescending: Boolean): string;
var
  Index: Int;
  Wanted: TPspExample;
  Column: TPspEntityColumn;
  Seen: TList<String>;

  procedure Append(Found: TPspEntityColumn; Descending: Boolean);
  begin
    if Seen.IndexOf(Found.Column) >= 0 then
      Exit;
    Seen.Add(Found.Column);
    if Result <> '' then
      Result := Result + ', ';
    Result := Result + Found.Column;
    if Descending then
      Result := Result + ' desc';
  end;

begin
  Result := '';
  Seen := TList<String>.Create();
  if FirstProperty <> '' then
    Append(ColumnFor(FirstProperty, 'ordinamento'), FirstDescending);
  Wanted := Example;
  if (Wanted = nil) or (Wanted.Orders().Count = 0) then
  begin
    Wanted := TPspExample.Create(nil);
    DefaultOrder(Wanted);
  end;
  for Index := 0 to Wanted.Orders().Count - 1 do
  begin
    Column := ColumnFor(Wanted.Orders()[Index].PropertyName, 'ordinamento');
    Append(Column, Wanted.Orders()[Index].Descending);
  end;
  Append(Plan().Key, False);
  Result := ' order by ' + Result;
end;

{ Limit < 0: senza limite. }
procedure TPspEntityDao.Search(Example: TPspExample; const Order: string; Offset, Limit: Int64; Into: TList<TPspBean>; Followed: Boolean);
var
  Bound: TList<TPspBoundValue>;
  Index: Int;
  Sql: string;
  Entity: TPspBean;
  Waiting: TPspTracked;
begin
  { dentro una transazione una ricerca di oggetti seguiti deve trovare ciò che è appena cambiato:
    prima lo si scrive. Fuori no: si scrive solo quando lo si chiede (Flush) }
  if Followed and Db().InTransaction(Plan().Database) then
    Entities().Flush(Db(), Plan().Database);
  Bound := TList<TPspBoundValue>.Create();
  Sql := 'select ' + Plan().ColumnList() + ' from ' + Plan().Table + WhereOf(Example, Bound) + Order;
  if Limit >= 0 then
    Sql := Sql + ' limit :row_limit offset :row_offset';
  try
    Db().Prepare(Plan().Database, Sql);
    for Index := 0 to Bound.Count - 1 do
      BindValue(Bound[Index].Param, Bound[Index].Kind, Bound[Index].Value, Bound[Index].What);
    if Limit >= 0 then
    begin
      Db().ParamInteger('row_limit', Limit);
      Db().ParamInteger('row_offset', Offset);
    end;
    while not Db().EOF() do
    begin
      Entity := NewEntity();
      Fill(Entity);
      if Followed then
      begin
        Waiting := Entities().Find(Plan().TypeName, KeyOf(Entity));
        { una riga che aspetta di essere tolta non si trova più }
        if (Waiting <> nil) and Waiting.Removed then
        begin
          Db().Next();
          Continue;
        end;
        Entity := Adopt(Plan(), Entity);
      end;
      Into.Add(Entity);
      Db().Next();
    end;
  except
    on E: Exception do
    begin
      PspTranslateDataError(E);
      raise;
    end;
  end;
end;

procedure TPspEntityDao.FindFiltered(Example: TPspExample; Into: TList<TPspBean>);
begin
  Search(Example, OrderOf(Example, '', False), 0, -1, Into, False);
end;

procedure TPspEntityDao.FindSome(Example: TPspExample; Offset, Limit: Int64; Into: TList<TPspBean>);
begin
  if (Offset < 0) or (Limit < 0) then
    raise EPspMapping.Create(Self.ClassName + '.FindSome: righe da saltare e da prendere non possono essere negative');
  Search(Example, OrderOf(Example, '', False), Offset, Limit, Into, False);
end;

function TPspEntityDao.FindFirst(Example: TPspExample; Target: TPspBean): Boolean;
var
  Found: TList<TPspBean>;
  Index: Int;
begin
  NeedSameClass(Target, 'FindFirst');
  Found := TList<TPspBean>.Create();
  Search(Example, OrderOf(Example, '', False), 0, 1, Found, False);
  Result := Found.Count > 0;
  if Result then
    for Index := 0 to Plan().Columns.Count - 1 do
      PspBeanStore(Target, Plan().Columns[Index].Prop, PspBeanLoad(Found[0], Plan().Columns[Index].Prop));
end;

function TPspEntityDao.CountFiltered(Example: TPspExample): Int64;
var
  Bound: TList<TPspBoundValue>;
  Index: Int;
begin
  Result := 0;
  Bound := TList<TPspBoundValue>.Create();
  try
    Db().Prepare(Plan().Database, 'select count(*) as row_count from ' + Plan().Table + WhereOf(Example, Bound));
    for Index := 0 to Bound.Count - 1 do
      BindValue(Bound[Index].Param, Bound[Index].Kind, Bound[Index].Value, Bound[Index].What);
    Result := Db().FieldInt('row_count');
  except
    on E: Exception do
    begin
      PspTranslateDataError(E);
      raise;
    end;
  end;
end;

procedure TPspEntityDao.FindForTable(Example: TPspExample; Table: TPspTable; Into: TList<TPspBean>);
begin
  if Table = nil then
    raise EPspMapping.Create(Self.ClassName + '.FindForTable: manca la tabella');
  { prima il totale: è da quello che la tabella sa quali pagine esistono }
  Table.Total := Int(CountFiltered(Example));
  Search(Example, OrderOf(Example, Table.SortColumn, Table.Descending), Table.Offset, Table.PageSize, Into, False);
end;

{ ---------- TPspExample ---------- }

constructor TPspExample.Create(Sample: TPspBean);
begin
  FSample := Sample;
  FExcluded := TList<String>.Create();
  FCriteria := TList<TPspCriterion>.Create();
  FOrders := TList<TPspOrder>.Create();
end;

function TPspExample.Contains: TPspExample;
begin
  FContains := True;
  FStartsWith := False;
  Result := Self;
end;

function TPspExample.StartsWith: TPspExample;
begin
  FStartsWith := True;
  FContains := False;
  Result := Self;
end;

function TPspExample.IgnoreCase: TPspExample;
begin
  FIgnoreCase := True;
  Result := Self;
end;

function TPspExample.Exclude(const PropertyName: string): TPspExample;
begin
  FExcluded.Add(LowerCase(PropertyName));
  Result := Self;
end;

function TPspExample.Add(const PropertyName: string; Compare: TPspCompare; Kind: TPspPropertyKind; const Value: TPspValue): TPspExample;
var
  Criterion: TPspCriterion;
begin
  Criterion := TPspCriterion.Create();
  Criterion.PropertyName := PropertyName;
  Criterion.Compare := Compare;
  Criterion.Kind := Kind;
  Criterion.Value := Value;
  FCriteria.Add(Criterion);
  Result := Self;
end;

function TPspExample.WhereInteger(const PropertyName: string; Compare: TPspCompare; Value: Int64): TPspExample;
begin
  Result := Add(PropertyName, Compare, propInteger, PspInteger(Value));
end;

function TPspExample.WhereText(const PropertyName: string; Compare: TPspCompare; const Value: string): TPspExample;
begin
  Result := Add(PropertyName, Compare, propText, PspText(Value));
end;

function TPspExample.WhereFloat(const PropertyName: string; Compare: TPspCompare; Value: Float64): TPspExample;
begin
  Result := Add(PropertyName, Compare, propFloat, PspFloat(Value));
end;

function TPspExample.WhereBoolean(const PropertyName: string; Value: Boolean): TPspExample;
begin
  Result := Add(PropertyName, pcEqual, propBoolean, PspBoolean(Value));
end;

function TPspExample.WhereDate(const PropertyName: string; Compare: TPspCompare; const Value: TDate): TPspExample;
begin
  Result := Add(PropertyName, Compare, propDate, PspFromDate(Value));
end;

function TPspExample.WhereDateTime(const PropertyName: string; Compare: TPspCompare; const Value: TDateTime): TPspExample;
begin
  Result := Add(PropertyName, Compare, propDateTime, PspFromDateTime(Value));
end;

function TPspExample.WhereNull(const PropertyName: string): TPspExample;
begin
  Result := Add(PropertyName, pcIsNull, propOther, PspInteger(0));
end;

function TPspExample.WhereNotNull(const PropertyName: string): TPspExample;
begin
  Result := Add(PropertyName, pcIsNotNull, propOther, PspInteger(0));
end;

function TPspExample.OrderBy(const PropertyName: string): TPspExample;
var
  Order: TPspOrder;
begin
  Order := TPspOrder.Create();
  Order.PropertyName := PropertyName;
  Order.Descending := False;
  FOrders.Add(Order);
  Result := Self;
end;

function TPspExample.OrderByDescending(const PropertyName: string): TPspExample;
begin
  Result := OrderBy(PropertyName);
  FOrders[FOrders.Count - 1].Descending := True;
end;

function TPspExample.Sample: TPspBean;
begin
  Result := FSample;
end;

function TPspExample.IsContains: Boolean;
begin
  Result := FContains;
end;

function TPspExample.IsStartsWith: Boolean;
begin
  Result := FStartsWith;
end;

function TPspExample.IsIgnoreCase: Boolean;
begin
  Result := FIgnoreCase;
end;

function TPspExample.IsExcluded(const PropertyName: string): Boolean;
begin
  Result := FExcluded.IndexOf(LowerCase(PropertyName)) >= 0;
end;

function TPspExample.Criteria: TList<TPspCriterion>;
begin
  Result := FCriteria;
end;

function TPspExample.Orders: TList<TPspOrder>;
begin
  Result := FOrders;
end;

procedure TPspEntityDao.Fill(Target: TPspBean);
begin
  FillWith(Plan(), Target);
end;

procedure TPspEntityDao.FillWith(Source: TPspEntityPlan; Target: TPspBean);
var
  Index: Int;
begin
  for Index := 0 to Source.Columns.Count - 1 do
    FillProperty(Target, Source.Columns[Index].Prop, Source.Columns[Index].Column);
end;

function TPspEntityDao.LinkFor(const PropertyName, What: string; IsList: Boolean): TPspEntityLink;
begin
  Result := Plan().LinkOf(PropertyName);
  if (Result = nil) or (Result.IsList <> IsList) then
  begin
    if IsList then
      raise EPspMapping.Create(Self.ClassName + '.' + What + ': la classe ' + Plan().TypeName + ' non dichiara una lista «'
        + PropertyName + '» (Children nel metodo Mapping, <children> nel file del sito)')
    else
      raise EPspMapping.Create(Self.ClassName + '.' + What + ': la classe ' + Plan().TypeName + ' non dichiara un oggetto legato «'
        + PropertyName + '» (Reference nel metodo Mapping, <reference> nel file del sito)');
  end;
end;

const
  { quante chiavi in un «in (…)»: sotto i limiti di ogni base, e l'istruzione resta corta }
  KeysPerRead = 200;

{ Le righe della classe legata la cui colonna Match ha uno dei valori di Keys, aggiunte a Into. }
procedure TPspEntityDao.ReadRelated(Related: TPspEntityPlan; RelatedClass: TPspBeanClass; Match: TPspEntityColumn; Keys: TList<Int64>;
  const Order: string; Into: TList<TPspBean>);
var
  Start, Index, Last: Int;
  Marks: string;
  Row: TPspBean;
begin
  Start := 0;
  while Start < Keys.Count do
  begin
    Last := Start + KeysPerRead - 1;
    if Last > Keys.Count - 1 then
      Last := Keys.Count - 1;
    Marks := '';
    for Index := Start to Last do
    begin
      if Index > Start then
        Marks := Marks + ', ';
      Marks := Marks + ':k' + IntToStr(Index - Start);
    end;
    try
      Db().Prepare(Related.Database, 'select ' + Related.ColumnList() + ' from ' + Related.Table + ' where ' + Match.Column
        + ' in (' + Marks + ') order by ' + Order);
      for Index := Start to Last do
        Db().ParamInteger('k' + IntToStr(Index - Start), Keys[Index]);
      while not Db().EOF() do
      begin
        Row := RelatedClass.NewBean();
        FillWith(Related, Row);
        Into.Add(Row);
        Db().Next();
      end;
    except
      on E: Exception do
      begin
        PspTranslateDataError(E);
        raise;
      end;
    end;
    Start := Last + 1;
  end;
end;

{ Una copia: un oggetto nuovo con le stesse colonne. }
function CopyOf(Related: TPspEntityPlan; RelatedClass: TPspBeanClass; Source: TPspBean): TPspBean;
var
  Index: Int;
begin
  Result := RelatedClass.NewBean();
  for Index := 0 to Related.Columns.Count - 1 do
    PspBeanStore(Result, Related.Columns[Index].Prop, PspBeanLoad(Source, Related.Columns[Index].Prop));
end;

procedure TPspEntityDao.LoadReferences(Entities: TList<TPspBean>; const PropertyName: string);
var
  Link: TPspEntityLink;
  Related: TPspEntityPlan;
  RelatedClass, OwnClass: TPspBeanClass;
  Keys: TList<Int64>;
  Rows: TList<TPspBean>;
  ByKey: TOrderedDictionary<string, TPspBean>;
  Used: TOrderedDictionary<string, Boolean>;
  Index: Int;
  Wanted: Int64;
  Found: TPspBean;
  Seen, Given: Boolean;
begin
  Link := LinkFor(PropertyName, 'LoadReference', False);
  PspCheckLinks(Plan());
  Related := RelatedPlan(Plan(), Link, RelatedClass);
  OwnClass := PspBeans().FindClass(Plan().TypeName);
  Keys := TList<Int64>.Create();
  Used := TOrderedDictionary<string, Boolean>.Create();
  for Index := 0 to Entities.Count - 1 do
  begin
    NeedSameClass(Entities[Index], 'LoadReference');
    Wanted := PspBeanLoad(Entities[Index], Plan().ColumnOf(Link.By).Prop).IntValue;
    if (Wanted <> 0) and not Used.TryGetValue(IntToStr(Wanted), Seen) then
    begin
      Used[IntToStr(Wanted)] := True;
      Keys.Add(Wanted);
    end;
  end;
  Rows := TList<TPspBean>.Create();
  ReadRelated(Related, RelatedClass, Related.Key, Keys, Related.Key.Column, Rows);
  ByKey := TOrderedDictionary<string, TPspBean>.Create();
  for Index := 0 to Rows.Count - 1 do
    ByKey[IntToStr(PspBeanLoad(Rows[Index], Related.Key.Prop).IntValue)] := Rows[Index];
  Used := TOrderedDictionary<string, Boolean>.Create();
  for Index := 0 to Entities.Count - 1 do
  begin
    Wanted := PspBeanLoad(Entities[Index], Plan().ColumnOf(Link.By).Prop).IntValue;
    Found := nil;
    if (Wanted = 0) or not ByKey.TryGetValue(IntToStr(Wanted), Found) then
      Continue;
    Given := Used.TryGetValue(IntToStr(Wanted), Seen);
    if IsFollowed(Entities[Index]) then
    begin
      { un oggetto seguito riceve il legato che la sessione segue: lo stesso per tutti }
      if Given and (Self.Entities().Find(Related.TypeName, Wanted) = nil) then
        Found := CopyOf(Related, RelatedClass, Found);
      Found := Adopt(Related, Found);
    end
    else if Given then
      { fra oggetti staccati il primo riceve l'oggetto letto, gli altri una copia: nessuno
        condivide un oggetto con un altro }
      Found := CopyOf(Related, RelatedClass, Found);
    Used[IntToStr(Wanted)] := True;
    OwnClass.SetChild(Entities[Index], Link.Nested.LowerName, Found);
  end;
end;

function TPspEntityDao.LoadReference(Entity: TPspBean; const PropertyName: string): Boolean;
var
  One: TList<TPspBean>;
  Link: TPspEntityLink;
begin
  NeedSameClass(Entity, 'LoadReference');
  Link := LinkFor(PropertyName, 'LoadReference', False);
  One := TList<TPspBean>.Create();
  One.Add(Entity);
  { per dire se è stato trovato: prima la proprietà si vuota }
  PspBeans().FindClass(Plan().TypeName).SetChild(Entity, Link.Nested.LowerName, nil);
  LoadReferences(One, PropertyName);
  Result := PspBeanChild(Entity, Link.Nested) <> nil;
end;

procedure TPspEntityDao.LoadChildrenOf(Entities: TList<TPspBean>; const PropertyName: string);
var
  Link: TPspEntityLink;
  Related: TPspEntityPlan;
  RelatedClass, OwnClass: TPspBeanClass;
  Match: TPspEntityColumn;
  Keys: TList<Int64>;
  Rows: TList<TPspBean>;
  Owners: TOrderedDictionary<string, TList<TPspBean>>;
  Same: TList<TPspBean>;
  Index, Position: Int;
  Own: Int64;
  Order: string;
  Child: TPspBean;
  Given: Boolean;
begin
  Link := LinkFor(PropertyName, 'LoadChildren', True);
  PspCheckLinks(Plan());
  Related := RelatedPlan(Plan(), Link, RelatedClass);
  OwnClass := PspBeans().FindClass(Plan().TypeName);
  Match := Related.ColumnOf(Link.By);
  Keys := TList<Int64>.Create();
  Owners := TOrderedDictionary<string, TList<TPspBean>>.Create();
  for Index := 0 to Entities.Count - 1 do
  begin
    NeedSameClass(Entities[Index], 'LoadChildren');
    if PspBeanItemCount(Entities[Index], Link.Nested) > 0 then
      raise EPspMapping.Create(Self.ClassName + '.LoadChildren: la lista «' + Link.Nested.Name + '» di ' + Plan().TypeName
        + ' ha già degli elementi: si carica in un oggetto appena letto');
    Own := KeyOf(Entities[Index]);
    if Own = 0 then
      Continue;
    Same := nil;
    if not Owners.TryGetValue(IntToStr(Own), Same) then
    begin
      Same := TList<TPspBean>.Create();
      Owners[IntToStr(Own)] := Same;
      Keys.Add(Own);
    end;
    Same.Add(Entities[Index]);
  end;
  Order := Related.Key.Column;
  if Link.OrderBy <> '' then
    Order := Related.ColumnOf(Link.OrderBy).Column + ', ' + Order;
  Rows := TList<TPspBean>.Create();
  ReadRelated(Related, RelatedClass, Match, Keys, Order, Rows);
  for Index := 0 to Rows.Count - 1 do
  begin
    Same := nil;
    if not Owners.TryGetValue(IntToStr(PspBeanLoad(Rows[Index], Match.Prop).IntValue), Same) then
      Continue;
    Given := False;
    for Position := 0 to Same.Count - 1 do
    begin
      Child := Rows[Index];
      if IsFollowed(Same[Position]) then
      begin
        { nella lista di un oggetto seguito entrano gli oggetti che la sessione segue }
        if Given and (Self.Entities().Find(Related.TypeName, PspBeanLoad(Child, Related.Key.Prop).IntValue) = nil) then
          Child := CopyOf(Related, RelatedClass, Child);
        Child := Adopt(Related, Child);
      end
      else if Given then
        Child := CopyOf(Related, RelatedClass, Child);
      Given := True;
      OwnClass.AddItem(Same[Position], Link.Nested.LowerName, Child);
    end;
  end;
  { da qui la sessione sa che cosa c'è nella base per le liste dei suoi oggetti }
  for Index := 0 to Entities.Count - 1 do
    if IsFollowed(Entities[Index]) then
    begin
      Keys := TList<Int64>.Create();
      for Position := 0 to OwnClass.ItemCount(Entities[Index], Link.Nested.LowerName) - 1 do
        Keys.Add(PspBeanLoad(OwnClass.Item(Entities[Index], Link.Nested.LowerName, Position), Related.Key.Prop).IntValue);
      Self.Entities().KnowList(Self.Entities().Find(Plan().TypeName, KeyOf(Entities[Index])), Link.Nested.LowerName, Keys);
    end;
end;

function TPspEntityDao.LoadChildren(Entity: TPspBean; const PropertyName: string): Int;
var
  One: TList<TPspBean>;
begin
  NeedSameClass(Entity, 'LoadChildren');
  One := TList<TPspBean>.Create();
  One.Add(Entity);
  LoadChildrenOf(One, PropertyName);
  Result := PspBeanItemCount(Entity, LinkFor(PropertyName, 'LoadChildren', True).Nested);
end;

{ ---------- la sessione delle entità ---------- }

constructor TPspEntitySession.Create;
begin
  FByKey := TOrderedDictionary<string, TPspTracked>.Create();
  FAll := TList<TPspTracked>.Create();
  FCount := 0;
end;

function TPspEntitySession.NameOf(const TypeName: string; Key: Int64): string;
begin
  Result := LowerCase(TypeName) + '#' + IntToStr(Key);
end;

function TPspEntitySession.Find(const TypeName: string; Key: Int64): TPspTracked;
begin
  Result := nil;
  if not FByKey.TryGetValue(NameOf(TypeName, Key), Result) then
    Result := nil;
end;

function TPspEntitySession.Track(Plan: TPspEntityPlan; Entity: TPspBean; Key: Int64): TPspTracked;
begin
  if Find(Plan.TypeName, Key) = nil then
    FCount := FCount + 1;
  Result := TPspTracked.Create();
  Result.Entity := Entity;
  Result.Plan := Plan;
  Result.Key := Key;
  Result.Removed := False;
  Result.Gone := False;
  Result.Known := TOrderedDictionary<string, TList<Int64>>.Create();
  Remember(Result);
  FByKey[NameOf(Plan.TypeName, Key)] := Result;
  FAll.Add(Result);
end;

procedure TPspEntitySession.Remember(Found: TPspTracked);
var
  Index: Int;
begin
  Found.Snapshot := TList<String>.Create();
  for Index := 0 to Found.Plan.Columns.Count - 1 do
    Found.Snapshot.Add(ValueText(Found.Plan.Columns[Index].Prop.Kind, PspBeanLoad(Found.Entity, Found.Plan.Columns[Index].Prop),
      Found.Plan.TypeName + '.' + Found.Plan.Columns[Index].Prop.Name));
end;

{ Le colonne del piano (per posizione) il cui valore non è più quello ricordato. }
function TPspEntitySession.ChangedColumns(Found: TPspTracked): TList<Int>;
var
  Index: Int;
begin
  Result := TList<Int>.Create();
  for Index := 0 to Found.Plan.Columns.Count - 1 do
    if ValueText(Found.Plan.Columns[Index].Prop.Kind, PspBeanLoad(Found.Entity, Found.Plan.Columns[Index].Prop),
        Found.Plan.TypeName + '.' + Found.Plan.Columns[Index].Prop.Name) <> Found.Snapshot[Index] then
      Result.Add(Index);
end;

procedure TPspEntitySession.WriteChanges(Db: TPspDbSession; Found: TPspTracked; Changed: TList<Int>);
var
  Position: Int;
  Pairs: string;
  Column: TPspEntityColumn;
begin
  Pairs := '';
  for Position := 0 to Changed.Count - 1 do
  begin
    Column := Found.Plan.Columns[Changed[Position]];
    if Column = Found.Plan.Key then
      raise EPspMapping.Create(Found.Plan.TypeName + ': la chiave di un oggetto seguito non si cambia (era ' + IntToStr(Found.Key) + ')');
    if Position > 0 then
      Pairs := Pairs + ', ';
    Pairs := Pairs + Column.Column + ' = :p' + IntToStr(Changed[Position]);
  end;
  Db.Prepare(Found.Plan.Database, 'update ' + Found.Plan.Table + ' set ' + Pairs + ' where ' + Found.Plan.Key.Column + ' = :k');
  for Position := 0 to Changed.Count - 1 do
    BindColumn(Db, Found.Plan.TypeName, 'p' + IntToStr(Changed[Position]), Found.Entity, Found.Plan.Columns[Changed[Position]]);
  Db.ParamInteger('k', Found.Key);
  if Db.Execute() = 0 then
  begin
    { MySQL dice zero anche quando i valori scritti sono quelli che c'erano: si guarda se la riga c'è }
    Db.Prepare(Found.Plan.Database, 'select ' + Found.Plan.Key.Column + ' from ' + Found.Plan.Table + ' where ' + Found.Plan.Key.Column + ' = :k');
    Db.ParamInteger('k', Found.Key);
    if Db.EOF() then
      raise EPspNotFound.Create(Found.Plan.TypeName + ': la riga con ' + Found.Plan.Key.Column + ' = ' + IntToStr(Found.Key)
        + ' non c''è più: ciò che è cambiato nell''oggetto non si può scrivere');
  end;
end;

procedure TPspEntitySession.KnowList(Found: TPspTracked; const PropertyName: string; Keys: TList<Int64>);
begin
  Found.Known[LowerCase(PropertyName)] := Keys;
end;

function TPspEntitySession.CascadeLink(Db: TPspDbSession; Found: TPspTracked; Link: TPspEntityLink): Int;
var
  Related: TPspEntityPlan;
  RelatedClass, OwnClass: TPspBeanClass;
  Child: TPspBean;
  ChildKey: Int64;
  Other: TPspTracked;
  Before, After: TList<Int64>;
  Everything: TList<Int>;
  Index, Position: Int;
  Still: Boolean;
  Match: TPspEntityColumn;
begin
  Result := 0;
  Related := RelatedPlan(Found.Plan, Link, RelatedClass);
  OwnClass := PspBeans().FindClass(Found.Plan.TypeName);
  if not Link.IsList then
  begin
    { un oggetto legato: se non ha ancora una riga nasce adesso; la sua chiave va nel legame }
    Child := OwnClass.Child(Found.Entity, Link.Nested.LowerName);
    if Child = nil then
      Exit;
    ChildKey := PspBeanLoad(Child, Related.Key.Prop).IntValue;
    if ChildKey = 0 then
    begin
      ChildKey := InsertRow(Db, Related, Child);
      Track(Related, Child, ChildKey);
      Result := 1;
    end;
    PspBeanStore(Found.Entity, Found.Plan.ColumnOf(Link.By).Prop, PspInteger(ChildKey));
    Exit;
  end;
  { una lista: solo se la sessione sa che cosa c'è nella base, altrimenti una lista vuota perché
    mai caricata sembrerebbe una lista svuotata }
  Before := nil;
  if not Found.Known.TryGetValue(Link.Nested.LowerName, Before) then
    Exit;
  Match := Related.ColumnOf(Link.By);
  After := TList<Int64>.Create();
  for Index := 0 to OwnClass.ItemCount(Found.Entity, Link.Nested.LowerName) - 1 do
  begin
    Child := OwnClass.Item(Found.Entity, Link.Nested.LowerName, Index);
    PspBeanStore(Child, Match.Prop, PspInteger(Found.Key));
    ChildKey := PspBeanLoad(Child, Related.Key.Prop).IntValue;
    if ChildKey = 0 then
    begin
      ChildKey := InsertRow(Db, Related, Child);
      Track(Related, Child, ChildKey);
      Result := Result + 1;
    end
    else
    begin
      Other := Find(Related.TypeName, ChildKey);
      if Other = nil then
      begin
        { un oggetto staccato che ha già la sua riga: si riscrive intero, e da qui è seguito }
        Other := Track(Related, Child, ChildKey);
        Everything := TList<Int>.Create();
        for Position := 0 to Related.Columns.Count - 1 do
          if Related.Columns[Position] <> Related.Key then
            Everything.Add(Position);
        WriteChanges(Db, Other, Everything);
        Result := Result + 1;
      end
      else if Other.Entity <> Child then
        raise EPspMapping.Create(Found.Plan.TypeName + '.' + Link.Nested.Name + ': nella lista c''è un oggetto ' + Related.TypeName
          + ' con la chiave ' + IntToStr(ChildKey) + ', ma la sessione ne segue già un altro per quella riga');
      { quello seguito: se è cambiato (anche solo il legame appena messo) lo scrive Flush }
    end;
    After.Add(ChildKey);
  end;
  if Link.Orphans then
    for Index := 0 to Before.Count - 1 do
    begin
      Still := False;
      for Position := 0 to After.Count - 1 do
        if After[Position] = Before[Index] then
          Still := True;
      if Still then
        Continue;
      Db.Prepare(Related.Database, 'delete from ' + Related.Table + ' where ' + Related.Key.Column + ' = :k');
      Db.ParamInteger('k', Before[Index]);
      Db.Execute();
      Forget(Related.TypeName, Before[Index]);
      Result := Result + 1;
    end;
  Found.Known[Link.Nested.LowerName] := After;
end;

function TPspEntitySession.Cascade(Db: TPspDbSession; Found: TPspTracked): Int;
var
  Index: Int;
begin
  Result := 0;
  for Index := 0 to Found.Plan.Links.Count - 1 do
    if Found.Plan.Links[Index].Cascade <> '' then
      Result := Result + CascadeLink(Db, Found, Found.Plan.Links[Index]);
end;

{ Prima di togliere la riga di Found: le righe delle sue liste dichiarate con cascade «all». }
procedure TPspEntitySession.RemoveChildren(Db: TPspDbSession; Found: TPspTracked);
var
  Index, Position: Int;
  Link: TPspEntityLink;
  Related: TPspEntityPlan;
  RelatedClass: TPspBeanClass;
  Match: TPspEntityColumn;
  Other: TPspTracked;
begin
  for Index := 0 to Found.Plan.Links.Count - 1 do
  begin
    Link := Found.Plan.Links[Index];
    if not Link.IsList or (Link.Cascade <> 'all') then
      Continue;
    Related := RelatedPlan(Found.Plan, Link, RelatedClass);
    Match := Related.ColumnOf(Link.By);
    Db.Prepare(Related.Database, 'delete from ' + Related.Table + ' where ' + Match.Column + ' = :k');
    Db.ParamInteger('k', Found.Key);
    Db.Execute();
    { gli oggetti seguiti di quelle righe non hanno più una riga }
    for Position := 0 to FAll.Count - 1 do
    begin
      Other := FAll[Position];
      if not Other.Gone and (Other.Plan.TypeName = Related.TypeName)
          and (PspBeanLoad(Other.Entity, Match.Prop).IntValue = Found.Key) then
        Forget(Related.TypeName, Other.Key);
    end;
  end;
end;

function TPspEntitySession.Flush(Db: TPspDbSession; const OnlyDatabase: string): Int;
var
  Index: Int;
  Found: TPspTracked;
  Changed: TList<Int>;
begin
  Result := 0;
  try
    { prima i legati (cascade): un oggetto nato qui entra nell'elenco, e più avanti tocca a lui }
    Index := 0;
    while Index < FAll.Count do
    begin
      Found := FAll[Index];
      Index := Index + 1;
      if Found.Gone or Found.Removed or ((OnlyDatabase <> '') and (Found.Plan.Database <> OnlyDatabase)) then
        Continue;
      Result := Result + Cascade(Db, Found);
    end;
    { prima ciò che è cambiato, nell'ordine in cui gli oggetti sono stati seguiti }
    for Index := 0 to FAll.Count - 1 do
    begin
      Found := FAll[Index];
      if Found.Gone or Found.Removed or ((OnlyDatabase <> '') and (Found.Plan.Database <> OnlyDatabase)) then
        Continue;
      Changed := ChangedColumns(Found);
      if Changed.Count = 0 then
        Continue;
      WriteChanges(Db, Found, Changed);
      Remember(Found);
      Result := Result + 1;
    end;
    { poi le righe da togliere, dall'ultima: chi è stato seguito dopo (un figlio) va via prima }
    for Index := FAll.Count - 1 downto 0 do
    begin
      Found := FAll[Index];
      if Found.Gone or not Found.Removed or ((OnlyDatabase <> '') and (Found.Plan.Database <> OnlyDatabase)) then
        Continue;
      RemoveChildren(Db, Found);
      Db.Prepare(Found.Plan.Database, 'delete from ' + Found.Plan.Table + ' where ' + Found.Plan.Key.Column + ' = :k');
      Db.ParamInteger('k', Found.Key);
      Db.Execute();
      Forget(Found.Plan.TypeName, Found.Key);
      Result := Result + 1;
    end;
  except
    on E: Exception do
    begin
      PspTranslateDataError(E);
      raise;
    end;
  end;
end;

procedure TPspEntitySession.BeforeCommit(Db: TPspDbSession; const Conn: string);
begin
  Flush(Db, Conn);
end;

procedure TPspEntitySession.AfterRollback(const Conn: string);
begin
  { ciò che gli oggetti dicono non è più ciò che la base ha: si riparte da capo }
  Clear();
end;

function TPspEntitySession.Unwritten: string;
var
  Index, Position: Int;
  Found: TPspTracked;
  Changed: TList<Int>;
begin
  Result := '';
  for Index := 0 to FAll.Count - 1 do
  begin
    Found := FAll[Index];
    if Found.Gone then
      Continue;
    if Found.Removed then
    begin
      if Result <> '' then
        Result := Result + '; ';
      Result := Result + Found.Plan.TypeName + ' ' + IntToStr(Found.Key) + ' (da togliere)';
      Continue;
    end;
    Changed := ChangedColumns(Found);
    if Changed.Count = 0 then
      Continue;
    if Result <> '' then
      Result := Result + '; ';
    Result := Result + Found.Plan.TypeName + ' ' + IntToStr(Found.Key) + ' (';
    for Position := 0 to Changed.Count - 1 do
    begin
      if Position > 0 then
        Result := Result + ', ';
      Result := Result + Found.Plan.Columns[Changed[Position]].Prop.Name;
    end;
    Result := Result + ')';
  end;
end;

procedure TPspEntitySession.Forget(const TypeName: string; Key: Int64);
begin
  if Find(TypeName, Key) = nil then
    Exit;
  Find(TypeName, Key).Gone := True;
  { il posto resta, vuoto: Find lo legge come «non seguita» }
  FByKey[NameOf(TypeName, Key)] := nil;
  FCount := FCount - 1;
end;

procedure TPspEntitySession.Clear;
begin
  FAll := TList<TPspTracked>.Create();
  FByKey := TOrderedDictionary<string, TPspTracked>.Create();
  FCount := 0;
end;

function TPspEntitySession.Count: Int;
begin
  Result := FCount;
end;

function PspEntitySession(Db: TPspDbSession): TPspEntitySession;
begin
  if Db.Attachment = nil then
    Db.Attachment := TPspEntitySession.Create();
  Result := TPspEntitySession(Db.Attachment);
end;

function TPspEntityDao.Entities: TPspEntitySession;
begin
  Result := PspEntitySession(Db());
end;

function TPspEntityDao.IsFollowed(Entity: TPspBean): Boolean;
var
  Found: TPspTracked;
begin
  Found := Entities().Find(Plan().TypeName, KeyOf(Entity));
  Result := (Found <> nil) and (Found.Entity = Entity) and not Found.Removed;
end;

procedure TPspEntityDao.NeedFollowed(Entity: TPspBean; const What: string);
begin
  NeedSameClass(Entity, What);
  if not IsFollowed(Entity) then
    raise EPspMapping.Create(Self.ClassName + '.' + What + ': l''oggetto non è seguito dalla sessione (lo è quello che viene da Find, Require, Query)');
end;

function TPspEntityDao.Adopt(Source: TPspEntityPlan; Row: TPspBean): TPspBean;
var
  Found: TPspTracked;
  KeyValue: Int64;
begin
  KeyValue := PspBeanLoad(Row, Source.Key.Prop).IntValue;
  Found := Entities().Find(Source.TypeName, KeyValue);
  if Found <> nil then
    Exit(Found.Entity);
  Entities().Track(Source, Row, KeyValue);
  Result := Row;
end;

function TPspEntityDao.Find(KeyValue: Int64): TPspBean;
var
  Found: TPspTracked;
begin
  Found := Entities().Find(Plan().TypeName, KeyValue);
  if Found <> nil then
  begin
    { una riga da togliere non c'è già più }
    if Found.Removed then
      Exit(nil);
    Exit(Found.Entity);
  end;
  Result := NewEntity();
  if Get(KeyValue, Result) then
    Entities().Track(Plan(), Result, KeyValue)
  else
    Result := nil;
end;

function TPspEntityDao.Require(KeyValue: Int64): TPspBean;
begin
  Result := Find(KeyValue);
  if Result = nil then
    raise EPspNotFound.Create(Plan().TypeName + ': nessuna riga con ' + Plan().Key.Column + ' = ' + IntToStr(KeyValue));
end;

procedure TPspEntityDao.Query(Example: TPspExample; Into: TList<TPspBean>);
begin
  Search(Example, OrderOf(Example, '', False), 0, -1, Into, True);
end;

procedure TPspEntityDao.QuerySome(Example: TPspExample; Offset, Limit: Int64; Into: TList<TPspBean>);
begin
  if Limit < 0 then
    Limit := 0;
  if Offset < 0 then
    Offset := 0;
  Search(Example, OrderOf(Example, '', False), Offset, Limit, Into, True);
end;

function TPspEntityDao.QueryFirst(Example: TPspExample): TPspBean;
var
  Found: TList<TPspBean>;
begin
  Result := nil;
  Found := TList<TPspBean>.Create();
  Search(Example, OrderOf(Example, '', False), 0, 1, Found, True);
  if Found.Count > 0 then
    Result := Found[0];
end;

function TPspEntityDao.Refresh(Entity: TPspBean): Boolean;
var
  Read: TPspBean;
  Index: Int;
begin
  NeedFollowed(Entity, 'Refresh');
  { in un oggetto nuovo, e da lì colonna per colonna: una colonna NULL non lascia il valore di prima }
  Read := NewEntity();
  Result := Get(KeyOf(Entity), Read);
  if not Result then
  begin
    Entities().Forget(Plan().TypeName, KeyOf(Entity));
    Exit;
  end;
  for Index := 0 to Plan().Columns.Count - 1 do
    PspBeanStore(Entity, Plan().Columns[Index].Prop, PspBeanLoad(Read, Plan().Columns[Index].Prop));
  Entities().Remember(Entities().Find(Plan().TypeName, KeyOf(Entity)));
end;

function TPspEntityDao.Persist(Entity: TPspBean): Int64;
var
  Found: TPspTracked;
  Index: Int;
begin
  NeedSameClass(Entity, 'Persist');
  if IsFollowed(Entity) then
    raise EPspMapping.Create(Self.ClassName + '.Persist: l''oggetto è già seguito dalla sessione: ciò che cambia lo scrive Flush');
  if KeyOf(Entity) <> 0 then
  begin
    Found := Entities().Find(Plan().TypeName, KeyOf(Entity));
    if Found <> nil then
      raise EPspMapping.Create(Self.ClassName + '.Persist: la sessione segue già un altro oggetto per la riga ' + IntToStr(KeyOf(Entity)));
  end;
  Result := Save(Entity);
  Found := Entities().Track(Plan(), Entity, Result);
  { di un oggetto appena nato la base non ha legati: le sue liste sono note, vuote }
  for Index := 0 to Plan().Links.Count - 1 do
    if Plan().Links[Index].IsList then
      Entities().KnowList(Found, Plan().Links[Index].Nested.LowerName, TList<Int64>.Create());
  try
    Entities().Cascade(Db(), Found);
  except
    on E: Exception do
    begin
      PspTranslateDataError(E);
      raise;
    end;
  end;
end;

procedure TPspEntityDao.Remove(Entity: TPspBean);
begin
  NeedFollowed(Entity, 'Remove');
  Entities().Find(Plan().TypeName, KeyOf(Entity)).Removed := True;
end;

function TPspEntityDao.Flush: Int;
begin
  Result := Entities().Flush(Db(), '');
end;

procedure TPspEntityDao.Evict(Entity: TPspBean);
begin
  NeedSameClass(Entity, 'Evict');
  if IsFollowed(Entity) then
    Entities().Forget(Plan().TypeName, KeyOf(Entity));
end;

function TPspEntityDao.Contains(Entity: TPspBean): Boolean;
begin
  NeedSameClass(Entity, 'Contains');
  Result := IsFollowed(Entity);
end;

procedure TPspEntityDao.Clear;
begin
  Entities().Clear();
end;

function TPspEntityDao.Get(KeyValue: Int64; Target: TPspBean): Boolean;
begin
  NeedSameClass(Target, 'Get');
  Result := False;
  try
    Db().Prepare(Plan().Database, 'select ' + Plan().ColumnList() + ' from ' + Plan().Table + ' where ' + Plan().Key.Column + ' = :k');
    Db().ParamInteger('k', KeyValue);
    Result := not Db().EOF();
    if Result then
      Fill(Target);
  except
    on E: Exception do
    begin
      PspTranslateDataError(E);
      raise;
    end;
  end;
end;

procedure TPspEntityDao.Load(KeyValue: Int64; Target: TPspBean);
begin
  if not Get(KeyValue, Target) then
    raise EPspNotFound.Create(Plan().TypeName + ': nessuna riga con ' + Plan().Key.Column + ' = ' + IntToStr(KeyValue));
end;

function TPspEntityDao.Exists(KeyValue: Int64): Boolean;
begin
  Result := False;
  try
    Db().Prepare(Plan().Database, 'select ' + Plan().Key.Column + ' from ' + Plan().Table + ' where ' + Plan().Key.Column + ' = :k');
    Db().ParamInteger('k', KeyValue);
    Result := not Db().EOF();
  except
    on E: Exception do
    begin
      PspTranslateDataError(E);
      raise;
    end;
  end;
end;

procedure TPspEntityDao.FindAll(Into: TList<TPspBean>);
var
  Entity: TPspBean;
begin
  try
    Db().Prepare(Plan().Database, 'select ' + Plan().ColumnList() + ' from ' + Plan().Table + ' order by ' + Plan().Key.Column);
    while not Db().EOF() do
    begin
      Entity := NewEntity();
      Fill(Entity);
      Into.Add(Entity);
      Db().Next();
    end;
  except
    on E: Exception do
    begin
      PspTranslateDataError(E);
      raise;
    end;
  end;
end;

function TPspEntityDao.Count: Int64;
begin
  Result := 0;
  try
    Db().Prepare(Plan().Database, 'select count(*) as row_count from ' + Plan().Table);
    Result := Db().FieldInt('row_count');
  except
    on E: Exception do
    begin
      PspTranslateDataError(E);
      raise;
    end;
  end;
end;

function TPspEntityDao.Save(Entity: TPspBean): Int64;
begin
  NeedSameClass(Entity, 'Save');
  Result := InsertRow(Db(), Plan(), Entity);
end;

function TPspEntityDao.Update(Entity: TPspBean): Boolean;
var
  Index, Position: Int;
  Pairs: string;
  Column: TPspEntityColumn;
begin
  NeedSameClass(Entity, 'Update');
  Result := False;
  Pairs := '';
  Position := 0;
  for Index := 0 to Plan().Columns.Count - 1 do
  begin
    Column := Plan().Columns[Index];
    if Column = Plan().Key then
      Continue;
    if Position > 0 then
      Pairs := Pairs + ', ';
    Pairs := Pairs + Column.Column + ' = :p' + IntToStr(Index);
    Position := Position + 1;
  end;
  { una tabella di sola chiave non ha nulla da aggiornare: basta sapere se la riga c'è }
  if Position = 0 then
    Exit(Exists(KeyOf(Entity)));
  try
    Db().Prepare(Plan().Database, 'update ' + Plan().Table + ' set ' + Pairs + ' where ' + Plan().Key.Column + ' = :k');
    for Index := 0 to Plan().Columns.Count - 1 do
    begin
      Column := Plan().Columns[Index];
      if Column <> Plan().Key then
        Bind('p' + IntToStr(Index), Entity, Column);
    end;
    Db().ParamInteger('k', KeyOf(Entity));
    { MySQL conta zero righe se i valori sono già quelli: allora si guarda se la riga c'è }
    Result := Db().Execute() > 0;
  except
    on E: Exception do
    begin
      PspTranslateDataError(E);
      raise;
    end;
  end;
  if not Result then
    Result := Exists(KeyOf(Entity));
end;

procedure TPspEntityDao.SaveOrUpdate(Entity: TPspBean);
begin
  NeedSameClass(Entity, 'SaveOrUpdate');
  if (KeyOf(Entity) = 0) or not Update(Entity) then
    Save(Entity);
end;

function TPspEntityDao.Delete(KeyValue: Int64): Boolean;
begin
  Result := False;
  try
    Db().Prepare(Plan().Database, 'delete from ' + Plan().Table + ' where ' + Plan().Key.Column + ' = :k');
    Db().ParamInteger('k', KeyValue);
    Result := Db().Execute() > 0;
  except
    on E: Exception do
    begin
      PspTranslateDataError(E);
      raise;
    end;
  end;
end;

end.
