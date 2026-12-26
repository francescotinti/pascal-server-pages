(* Un DAO generico: le operazioni di sempre su una classe del sito che sta in una tabella, senza
   scrivere l'SQL. Il disegno è quello del DAO di base di Spring e Hibernate (un DAO per entità,
   che eredita trova, elenca, salva, aggiorna, togli); qui la mappatura la fa questa unità, e la
   classe la dichiara col metodo Mapping o nel file del sito (pspmapping.pas).

     TCategoriaDao = class(TOrmAccess)
     protected
       function NewEntity: TObject; override;      // Result := TCategoria.Create();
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
   seguiti dalla sessione delle entità (TOrmSession, la Session di Hibernate): dentro una
   richiesta la stessa riga è lo stesso oggetto, per tutti i DAO che lavorano sulla stessa
   sessione dei dati. La sessione vive quanto la richiesta e non passa mai a un'altra.

   Di ogni oggetto seguito la sessione ricorda com'era quando l'ha letto: Flush scrive ciò che da
   allora è cambiato, e solo le colonne cambiate. Si scrive quando lo si chiede (Flush) e alla
   fine di InTransaction, prima della conferma; mai da soli a fine richiesta. Dentro una
   transazione una ricerca di oggetti seguiti scrive prima ciò che manca, per trovarlo.

   Ciò che non c'è: nessun caricamento pigro. *)
unit ormcore;

interface

uses
  SysUtils, StrUtils, Generics.Collections, DateUtils, pspmapping, ormmeta;

type
  { La dichiarazione di una classe non sta in piedi: manca la tabella, una proprietà non esiste,
    un nome non è un nome. È un errore di chi scrive il sito, non dei dati. }
  EOrmMapping = class(Exception);

  { Una proprietà e la sua colonna. }
  TOrmColumn = class
  public
    Prop: TOrmProperty;
    Column: string;
    { zero, testo vuoto e falso si scrivono NULL }
    EmptyIsNull: Boolean;
  end;

  { Un'associazione della classe: la proprietà oggetto o lista, e il legame. }
  TOrmLink = class
  public
    Nested: TOrmNested;
    By, OrderBy: string;
    IsList: Boolean;
    { '' (nulla), 'save' (ciò che la sessione scrive dell'oggetto lo scrive anche dei legati),
      'all' (in più, tolto l'oggetto si tolgono i legati di una lista) }
    Cascade: string;
    { un elemento tolto dalla lista è una riga da togliere }
    Orphans: Boolean;
  end;

  { La dichiarazione di una classe, controllata e messa in ordine: ciò che serve a comporre l'SQL. }
  TOrmPlan = class
  public
    Links: TList<TOrmLink>;
    { nil se la classe non ha una colonna per quella proprietà; senza badare a maiuscole }
    function ColumnOf(const PropertyName: string): TOrmColumn;
    function LinkOf(const PropertyName: string): TOrmLink;
  public
    TypeName, Table, Database: string;
    Key: TOrmColumn;
    { tutte, chiave compresa, nell'ordine delle proprietà della classe }
    Columns: TList<TOrmColumn>;
    { 'id, nome, prezzo_cent' }
    function ColumnList: string;
  end;

  { Come si confronta una proprietà con un valore, nei criteri aggiunti a un esempio. }
  TOrmCompare = (ocEqual, ocNotEqual, ocLess, ocLessOrEqual, ocGreater, ocGreaterOrEqual, ocContains, ocStartsWith,
    ocIsNull, ocIsNotNull);

  TOrmCriterion = class
  public
    PropertyName: string;
    Compare: TOrmCompare;
    { il tipo che la proprietà deve avere, e il valore }
    Kind: TOrmKind;
    Value: TOrmValue;
  end;

  TOrmOrder = class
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

       Esempio := TOrmExample.Create(Cercato).Contains().IgnoreCase().OrderBy('Nome');

     I metodi restituiscono l'esempio stesso, per scriverli in fila. Un nome di proprietà sbagliato
     lo dice il DAO quando cerca (EOrmMapping). *)
  TOrmExample = class
  private
    FSample: TObject;
    FContains, FStartsWith, FIgnoreCase: Boolean;
    FExcluded: TList<String>;
    FCriteria: TList<TOrmCriterion>;
    FOrders: TList<TOrmOrder>;
    function Add(const PropertyName: string; Compare: TOrmCompare; Kind: TOrmKind; const Value: TOrmValue): TOrmExample;
  public
    { Sample può essere nil: valgono solo i criteri aggiunti. }
    constructor Create(Sample: TObject);
    { I testi dell'esempio si cercano dentro la colonna («contiene»), o al suo inizio, invece che uguali. }
    function Contains: TOrmExample;
    function StartsWith: TOrmExample;
    { I testi si confrontano senza badare a maiuscole (anche quelli dei criteri aggiunti). }
    function IgnoreCase: TOrmExample;
    { Una proprietà dell'esempio che non deve fare da condizione. }
    function Exclude(const PropertyName: string): TOrmExample;
    { Criteri in più, oltre a ciò che dice l'esempio. }
    function WhereInteger(const PropertyName: string; Compare: TOrmCompare; Value: Int64): TOrmExample;
    function WhereText(const PropertyName: string; Compare: TOrmCompare; const Value: string): TOrmExample;
    function WhereFloat(const PropertyName: string; Compare: TOrmCompare; Value: Float64): TOrmExample;
    function WhereBoolean(const PropertyName: string; Value: Boolean): TOrmExample;
    function WhereDate(const PropertyName: string; Compare: TOrmCompare; const Value: TDate): TOrmExample;
    function WhereDateTime(const PropertyName: string; Compare: TOrmCompare; const Value: TDateTime): TOrmExample;
    function WhereNull(const PropertyName: string): TOrmExample;
    function WhereNotNull(const PropertyName: string): TOrmExample;
    { L'ordine: più chiamate, più chiavi d'ordinamento. In fondo va sempre la chiave della tabella,
      perché le pagine non si scambino le righe. }
    function OrderBy(const PropertyName: string): TOrmExample;
    function OrderByDescending(const PropertyName: string): TOrmExample;
    function Sample: TObject;
    function IsContains: Boolean;
    function IsStartsWith: Boolean;
    function IsIgnoreCase: Boolean;
    function IsExcluded(const PropertyName: string): Boolean;
    function Criteria: TList<TOrmCriterion>;
    function Orders: TList<TOrmOrder>;
  end;

  { Un valore da legare a un parametro dell'istruzione composta. }
  TOrmBound = class
  public
    Param, What: string;
    Kind: TOrmKind;
    Value: TOrmValue;
  end;

  { Un oggetto seguito dalla sessione: la riga di quella chiave, in quella tabella. }
  TOrmTracked = class
  public
    Entity: TObject;
    Plan: TOrmPlan;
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
    uno solo. Sta attaccata alla sessione dei dati (TOrmDatabase.Attach), così i DAO di una
    richiesta la condividono; non si crea a mano: la usano i metodi del DAO. }
  TOrmSession = class
  private
    FByKey: TOrderedDictionary<string, TOrmTracked>;
    { gli stessi, nell'ordine in cui sono stati seguiti }
    FAll: TList<TOrmTracked>;
    FCount: Int;
    function ChangedColumns(Found: TOrmTracked): TList<Int>;
    function CascadeLink(Db: TOrmDatabase; Found: TOrmTracked; Link: TOrmLink): Int;
    procedure RemoveChildren(Db: TOrmDatabase; Found: TOrmTracked);
    procedure WriteChanges(Db: TOrmDatabase; Found: TOrmTracked; Changed: TList<Int>);
    function NameOf(const TypeName: string; Key: Int64): string;
  public
    constructor Create;
    { Nil se quella riga non è seguita. }
    function Find(const TypeName: string; Key: Int64): TOrmTracked;
    function Track(Plan: TOrmPlan; Entity: TObject; Key: Int64): TOrmTracked;
    procedure Forget(const TypeName: string; Key: Int64);
    procedure Clear;
    { quanti oggetti segue }
    function Count: Int;
    { Da adesso «com'era» è com'è ora. }
    procedure Remember(Found: TOrmTracked);
    { Porta nella base i legati di un oggetto seguito, per i legami dichiarati con cascade: l'oggetto
      di un Reference che non ha ancora una riga nasce, e la sua chiave va nel legame; gli elementi
      di una lista nota ricevono la chiave dell'oggetto, quelli nuovi nascono, quelli staccati si
      riscrivono, e con orphans le righe degli elementi tolti dalla lista vanno via. Restituisce
      quante righe ha scritto o tolto. }
    function Cascade(Db: TOrmDatabase; Found: TOrmTracked): Int;
    { La lista PropertyName di Found è nota: nella base ci sono le righe con quelle chiavi. }
    procedure KnowList(Found: TOrmTracked; const PropertyName: string; Keys: TList<Int64>);
    { Scrive ciò che è cambiato negli oggetti seguiti (solo le colonne cambiate), poi toglie le
      righe degli oggetti da togliere; OnlyDatabase restringe a una base, '' vuol dire tutte.
      Restituisce quante righe ha scritto o tolto. Una riga che non c'è più: l'errore «la riga non c'è» di chi ospita. }
    function Flush(Db: TOrmDatabase; const OnlyDatabase: string): Int;
    procedure BeforeCommit(Db: TOrmDatabase; const Conn: string);
    procedure AfterRollback(const Conn: string);
    function Unwritten: string;
  end;

  TOrmAccess = class
  private
    FPlan: TOrmPlan;
    function Entities: TOrmSession;
    { Vero se Entity è proprio l'oggetto che la sessione segue per la sua chiave. }
    function IsFollowed(Entity: TObject): Boolean;
    procedure NeedFollowed(Entity: TObject; const What: string);
    { L'oggetto che la sessione segue per la riga letta in Row: quello che c'era già, oppure Row
      stesso, che da qui è seguito. }
    function Adopt(Source: TOrmPlan; Row: TObject): TObject;
    procedure BindValue(const Param: string; Kind: TOrmKind; const Value: TOrmValue; const What: string);
    function ColumnFor(const PropertyName, What: string): TOrmColumn;
    function Condition(Column: TOrmColumn; Compare: TOrmCompare; Kind: TOrmKind; const Value: TOrmValue;
      IgnoreCase: Boolean; Bound: TList<TOrmBound>): string;
    function WhereOf(Example: TOrmExample; Bound: TList<TOrmBound>): string;
    function OrderOf(Example: TOrmExample; const FirstProperty: string; FirstDescending: Boolean): string;
    procedure Search(Example: TOrmExample; const Order: string; Offset, Limit: Int64; Into: TList<TObject>; Followed: Boolean);
    procedure Bind(const Param: string; Entity: TObject; Column: TOrmColumn);
    procedure Fill(Target: TObject);
    procedure FillWith(Source: TOrmPlan; Target: TObject);
    function LinkFor(const PropertyName, What: string; IsList: Boolean): TOrmLink;
    procedure ReadRelated(Related: TOrmPlan; RelatedClass: TOrmClass; Match: TOrmColumn; Keys: TList<Int64>;
      const Order: string; Into: TList<TObject>);
    procedure NeedSameClass(Entity: TObject; const What: string);
    function KeyOf(Entity: TObject): Int64;
  protected
    { Un oggetto nuovo della classe di questo DAO: Result := TCategoria.Create(). }
    function NewEntity: TObject; virtual; abstract;
    { La base di dati su cui lavora. }
    function Db: TOrmDatabase; virtual; abstract;
    { Il nome con cui i messaggi indicano questo DAO: qui quello della classe. }
    function Title: string; virtual;
    { L'ordine di una ricerca che non ne chiede uno: qui la chiave; un DAO può dirne un altro
      (Into.OrderBy('Nome')). }
    procedure DefaultOrder(Into: TOrmExample); virtual;
  public
    { La dichiarazione della classe, letta una volta per DAO. }
    function Plan: TOrmPlan;
    { Riempie Target con la riga di quella chiave. Falso, e Target resta com'è, se non c'è. }
    function Get(KeyValue: Int64; Target: TObject): Boolean;
    { Come Get, ma la riga deve esserci: altrimenti l'errore «la riga non c'è» di chi ospita. }
    procedure Load(KeyValue: Int64; Target: TObject);
    function Exists(KeyValue: Int64): Boolean;
    { Tutte le righe, in ordine di chiave, aggiunte a Into. }
    procedure FindAll(Into: TList<TObject>);
    function Count: Int64;
    { Una riga nuova. Con la chiave a zero la sceglie la base, e l'oggetto la riceve; restituisce
      la chiave. Una chiave o un valore unico già presenti: l'errore di chi ospita. }
    function Save(Entity: TObject): Int64;
    { Scrive tutte le colonne della riga con la chiave dell'oggetto. Falso se la riga non c'è. }
    function Update(Entity: TObject): Boolean;
    { Save se la chiave è zero o la riga non c'è, altrimenti Update. }
    procedure SaveOrUpdate(Entity: TObject);
    { Falso se la riga non c'era. }
    function Delete(KeyValue: Int64): Boolean;
    { ---- associazioni: si caricano solo quando lo si chiede qui ---- }
    { L'oggetto legato (Mapping.Reference) dentro la proprietà di Entity. Falso, e la proprietà
      resta com'è, se il legame è zero o la riga non c'è. }
    function LoadReference(Entity: TObject; const PropertyName: string): Boolean;
    { Lo stesso per tutti gli oggetti di una lista, con una lettura sola (non una per oggetto).
      Ogni oggetto riceve una copia sua, anche quando il legato è lo stesso. }
    procedure LoadReferences(Entities: TList<TObject>; const PropertyName: string);
    { Gli oggetti legati (Mapping.Children) dentro la lista di Entity, che dev'essere vuota;
      restituisce quanti. }
    function LoadChildren(Entity: TObject; const PropertyName: string): Int;
    procedure LoadChildrenOf(Entities: TList<TObject>; const PropertyName: string);
    { ---- per esempio ---- }
    { Le righe che somigliano all'esempio, nel suo ordine, aggiunte a Into. Example nil: tutte. }
    procedure FindFiltered(Example: TOrmExample; Into: TList<TObject>);
    { Lo stesso, saltandone Offset e prendendone al più Limit. }
    procedure FindSome(Example: TOrmExample; Offset, Limit: Int64; Into: TList<TObject>);
    { La prima, dentro Target. Falso, e Target resta com'è, se non ce n'è. }
    function FindFirst(Example: TOrmExample; Target: TObject): Boolean;
    function CountFiltered(Example: TOrmExample): Int64;
    { Come FindSome, ma prima di ogni altro ordine viene la proprietà FirstProperty ('' se non c'è):
      è l'ordine scelto da chi guarda una tabella a pagine. }
    procedure FindSorted(Example: TOrmExample; const FirstProperty: string; FirstDescending: Boolean; Offset, Limit: Int64;
      Into: TList<TObject>);
    { ---- oggetti seguiti dalla sessione: la stessa riga è lo stesso oggetto ---- }
    { L'oggetto della riga con quella chiave: lo stesso a ogni chiamata nella richiesta, da
      qualunque DAO. Nil se la riga non c'è (in Blaise usare un nil fa cadere il programma: si
      controlla, oppure si chiama Require). }
    function Find(KeyValue: Int64): TObject;
    { Come Find, ma la riga deve esserci: altrimenti l'errore «la riga non c'è» di chi ospita. }
    function Require(KeyValue: Int64): TObject;
    { Come FindFiltered, FindSome e FindFirst, ma gli oggetti sono seguiti: una riga che la sessione
      segue già torna col suo oggetto, com'è adesso, non riletta. QueryFirst dà nil se non ce n'è. }
    procedure Query(Example: TOrmExample; Into: TList<TObject>);
    procedure QuerySome(Example: TOrmExample; Offset, Limit: Int64; Into: TList<TObject>);
    function QueryFirst(Example: TOrmExample): TObject;
    { Rilegge dalla base un oggetto seguito, colonna per colonna (una colonna NULL lo riporta al
      valore di un oggetto nuovo). Falso se la riga non c'è più: l'oggetto resta com'è e non è più
      seguito. Serve dopo un'istruzione scritta a mano, che la sessione non vede. }
    function Refresh(Entity: TObject): Boolean;
    { Da qui la sessione non lo segue più: un altro Find rilegge la riga in un oggetto nuovo. }
    procedure Evict(Entity: TObject);
    function Contains(Entity: TObject): Boolean;
    { La sessione dimentica tutti gli oggetti, di ogni classe. }
    procedure Clear;
    { ---- scrivere ciò che cambia ---- }
    { Una riga nuova, subito (come Save: l'oggetto riceve la chiave), e da qui l'oggetto è seguito. }
    function Persist(Entity: TObject): Int64;
    { Un oggetto seguito da togliere dalla base: la riga si toglie al prossimo Flush; da subito
      Find non lo dà più e Contains dice no. }
    procedure Remove(Entity: TObject);
    { Scrive ciò che è cambiato in tutti gli oggetti seguiti, di ogni classe: una update per
      oggetto, con le sole colonne cambiate. Restituisce quante righe ha scritto o tolto. }
    function Flush: Int;
  end;

{ La sessione delle entità di una sessione dei dati: la crea alla prima richiesta. }
function OrmSessionOf(Db: TOrmDatabase): TOrmSession;

{ Le associazioni di un piano guardate fino in fondo: la classe legata esiste, ha una tabella, e
  il legame è una sua colonna intera. Un errore: EOrmMapping. (OrmPlanOf non lo fa, perché due
  classi possono nominarsi a vicenda.) }
procedure OrmCheckLinks(Found: TOrmPlan);
{ La dichiarazione di Entity (il suo metodo Mapping, poi il file del sito), controllata. Nil se la
  classe non dichiara una tabella: non è un'entità. Un errore nella dichiarazione: EOrmMapping. }
function OrmPlanOf(Entity: TObject): TOrmPlan;

implementation

function TOrmPlan.ColumnList: string;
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

function TOrmPlan.ColumnOf(const PropertyName: string): TOrmColumn;
var
  Index: Int;
begin
  Result := nil;
  for Index := 0 to Columns.Count - 1 do
    if Columns[Index].Prop.LowerName = LowerCase(PropertyName) then
      Result := Columns[Index];
end;

function TOrmPlan.LinkOf(const PropertyName: string): TOrmLink;
var
  Index: Int;
begin
  Result := nil;
  for Index := 0 to Links.Count - 1 do
    if Links[Index].Nested.LowerName = LowerCase(PropertyName) then
      Result := Links[Index];
end;

{ Il piano della classe legata da Link. }
function RelatedPlan(Found: TOrmPlan; Link: TOrmLink; out RelatedClass: TOrmClass): TOrmPlan;
begin
  RelatedClass := OrmClassNamed(Link.Nested.TypeName);
  if RelatedClass = nil then
    raise EOrmMapping.Create(Found.TypeName + '.' + Link.Nested.Name + ': la classe ' + Link.Nested.TypeName
      + ' non è fra quelle descritte dal generatore');
  Result := OrmPlanOf(RelatedClass.NewObject());
  if Result = nil then
    raise EOrmMapping.Create(Found.TypeName + '.' + Link.Nested.Name + ': la classe ' + Link.Nested.TypeName
      + ' non dichiara una tabella');
end;

procedure OrmCheckLinks(Found: TOrmPlan);
var
  Index: Int;
  Link: TOrmLink;
  Related: TOrmPlan;
  RelatedClass: TOrmClass;
  Match: TOrmColumn;
begin
  for Index := 0 to Found.Links.Count - 1 do
  begin
    Link := Found.Links[Index];
    Related := RelatedPlan(Found, Link, RelatedClass);
    if not Link.IsList then
      Continue;
    Match := Related.ColumnOf(Link.By);
    if (Match = nil) or (Match.Prop.Kind <> okInteger) then
      raise EOrmMapping.Create(Found.TypeName + '.' + Link.Nested.Name + ': il legame «' + Link.By
        + '» non è una proprietà intera con una colonna della classe ' + Related.TypeName);
    if (Link.OrderBy <> '') and (Related.ColumnOf(Link.OrderBy) = nil) then
      raise EOrmMapping.Create(Found.TypeName + '.' + Link.Nested.Name + ': l''ordine «' + Link.OrderBy
        + '» non è una proprietà con una colonna della classe ' + Related.TypeName);
  end;
end;

function OrmPlanOf(Entity: TObject): TOrmPlan;
var
  Nested: TList<TOrmNested>;
  Wanted: TPspAssociation;
  Link: TOrmLink;
  Match: TOrmColumn;
  Declared: TPspMapping;
  Properties: TList<TOrmProperty>;
  Named: TList<String>;
  Found: TOrmProperty;
  Item: TOrmColumn;
  Index, Other: Int;
  Title, KeyName: string;
  Described: TOrmClass;
begin
  Result := nil;
  Title := Entity.ClassName;
  Described := OrmClassNamed(Title);
  if Described = nil then
    raise Exception.Create('la classe ' + Title + ' non è fra quelle descritte (nessuno ne conosce le proprietà)');
  Declared := TPspMapping.Create();
  Described.Declare(Entity, Declared);
  Declared.ReplaceWith(PspDeclaredMapping(Entity.ClassName));
  if Declared.TableName() = '' then
    Exit;
  if not PspIsSqlName(Declared.TableName()) then
    raise EOrmMapping.Create(Title + ': «' + Declared.TableName() + '» non è il nome di una tabella (lettere, cifre e trattini bassi)');
  if Declared.DatabaseName() = '' then
    raise EOrmMapping.Create(Title + ': manca la base di dati della tabella ' + Declared.TableName() + ' (Database nel metodo Mapping, db nel file del sito)');
  { le published e quelle della sezione public: per una tabella sono colonne tutte e due }
  Properties := Described.Properties;
  { ciò che la dichiarazione nomina deve esistere }
  Named := Declared.Named();
  for Index := 0 to Named.Count - 1 do
    if Described.PropertyNamed(Named[Index]) = nil then
      raise EOrmMapping.Create(Title + ': la classe non ha una proprietà «' + Named[Index] + '» da conservare');
  Nested := Described.Nested;
  Result := TOrmPlan.Create();
  Result.TypeName := Title;
  Result.Table := Declared.TableName();
  Result.Database := Declared.DatabaseName();
  Result.Columns := TList<TOrmColumn>.Create();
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
        raise EOrmMapping.Create(Title + ': la proprietà «' + Found.Name + '» è di sola lettura, non può avere una colonna');
      Continue;
    end;
    if Found.Kind = okOther then
      raise EOrmMapping.Create(Title + ': la proprietà «' + Found.Name + '» è di un tipo che non si conserva in una colonna: va esclusa (Skip)');
    Item := TOrmColumn.Create();
    Item.Prop := Found;
    Item.Column := Declared.ColumnOf(Found.Name);
    if Item.Column = '' then
      Item.Column := PspColumnName(Found.Name);
    Item.EmptyIsNull := Declared.IsEmptyNull(Found.Name);
    if not PspIsSqlName(Item.Column) then
      raise EOrmMapping.Create(Title + ': «' + Item.Column + '» (proprietà ' + Found.Name + ') non è il nome di una colonna (lettere, cifre e trattini bassi)');
    for Other := 0 to Result.Columns.Count - 1 do
      if LowerCase(Result.Columns[Other].Column) = LowerCase(Item.Column) then
        raise EOrmMapping.Create(Title + ': le proprietà «' + Result.Columns[Other].Prop.Name + '» e «' + Found.Name
          + '» hanno la stessa colonna, ' + Item.Column);
    Result.Columns.Add(Item);
    if Found.LowerName = KeyName then
      Result.Key := Item;
  end;
  if Result.Key = nil then
    raise EOrmMapping.Create(Title + ': la chiave «' + Declared.KeyName() + '» non è una proprietà scrivibile della classe');
  { le associazioni: la proprietà oggetto o lista deve esserci e potersi scrivere; per un oggetto
    il legame è una colonna intera di questa classe (per una lista è dell'altra: OrmCheckLinks) }
  Result.Links := TList<TOrmLink>.Create();
  for Index := 0 to Declared.Associations().Count - 1 do
  begin
    Wanted := Declared.Associations()[Index];
    Link := TOrmLink.Create();
    Link.Nested := nil;
    for Other := 0 to Nested.Count - 1 do
      if Nested[Other].LowerName = LowerCase(Wanted.PropertyName) then
        Link.Nested := Nested[Other];
    if Link.Nested = nil then
      raise EOrmMapping.Create(Title + ': la classe non ha una proprietà «' + Wanted.PropertyName
        + '» che sia un oggetto o una lista di oggetti del sito');
    if Link.Nested.IsList <> Wanted.IsList then
    begin
      if Wanted.IsList then
        raise EOrmMapping.Create(Title + ': la proprietà «' + Link.Nested.Name + '» è un oggetto, non una lista: si dichiara con Reference')
      else
        raise EOrmMapping.Create(Title + ': la proprietà «' + Link.Nested.Name + '» è una lista, non un oggetto: si dichiara con Children');
    end;
    if not Link.Nested.Writable then
      raise EOrmMapping.Create(Title + ': la proprietà «' + Link.Nested.Name + '» è di sola lettura: il DAO non potrebbe riempirla');
    Link.By := Wanted.By;
    Link.OrderBy := Wanted.OrderBy;
    Link.IsList := Wanted.IsList;
    Link.Cascade := Wanted.Cascade;
    Link.Orphans := Wanted.Orphans;
    if not Link.IsList and (Link.Cascade = 'all') then
      raise EOrmMapping.Create(Title + '.' + Link.Nested.Name + ': per un oggetto legato (Reference) la cascata è solo «save»: togliere una riga non toglie quella a cui punta');
    if Link.Orphans and (not Link.IsList or (Link.Cascade = '')) then
      raise EOrmMapping.Create(Title + '.' + Link.Nested.Name + ': «orphans» vale per una lista (Children) dichiarata con cascade');
    if not Link.IsList then
    begin
      Match := Result.ColumnOf(Link.By);
      if (Match = nil) or (Match.Prop.Kind <> okInteger) then
        raise EOrmMapping.Create(Title + '.' + Link.Nested.Name + ': il legame «' + Link.By
          + '» non è una proprietà intera con una colonna della classe');
    end;
    Result.Links.Add(Link);
  end;
  if Result.Key.EmptyIsNull then
    raise EOrmMapping.Create(Title + ': la chiave «' + Result.Key.Prop.Name + '» non può essere NULL');
  if Result.Key.Prop.Kind <> okInteger then
    raise EOrmMapping.Create(Title + ': la chiave «' + Result.Key.Prop.Name + '» dev''essere un numero intero');
end;

function TOrmAccess.Title: string;
begin
  Result := Self.ClassName;
end;

function TOrmAccess.Plan: TOrmPlan;
var
  Sample: TObject;
begin
  if FPlan = nil then
  begin
    Sample := NewEntity();
    FPlan := OrmPlanOf(Sample);
    if FPlan = nil then
      raise EOrmMapping.Create(Title() + ': la classe ' + Sample.ClassName + ' non dichiara una tabella (il metodo Mapping, o <entity> nel file del sito)');
  end;
  Result := FPlan;
end;

procedure TOrmAccess.NeedSameClass(Entity: TObject; const What: string);
begin
  if Entity = nil then
    raise EOrmMapping.Create(Title() + '.' + What + ': manca l''oggetto');
  if Entity.ClassName <> Plan().TypeName then
    raise EOrmMapping.Create(Title() + '.' + What + ': questo DAO conserva ' + Plan().TypeName + ', non ' + Entity.ClassName);
end;

function TOrmAccess.KeyOf(Entity: TObject): Int64;
begin
  Result := OrmLoad(Entity, Plan().Key.Prop).IntValue;
end;

{ Un valore a un parametro dell'istruzione principale di Db, secondo il tipo della proprietà. }
procedure BindKind(Db: TOrmDatabase; const Param: string; Kind: TOrmKind; const Value: TOrmValue; const What: string);
begin
  case Kind of
    okInteger: Db.ParamInteger(Param, Value.IntValue);
    okBoolean: Db.ParamBoolean(Param, Value.IntValue <> 0);
    okFloat: Db.ParamFloat(Param, Value.FloatValue);
    okText: Db.ParamText(Param, Value.Text);
    { la data zero (una proprietà mai assegnata) parte come NULL: lo fa la sessione }
    okDate: Db.ParamDate(Param, Value.Date);
    okTime: Db.ParamTime(Param, Value.Time);
    okDateTime: Db.ParamDateTime(Param, Value.DateTime);
    okInstant: Db.ParamInstant(Param, Value.Instant);
  end;
end;

{ La proprietà di Entity che sta in Column, al parametro Param. }
procedure BindColumn(Db: TOrmDatabase; const TypeName, Param: string; Entity: TObject; Column: TOrmColumn);
var
  Value: TOrmValue;
begin
  Value := OrmLoad(Entity, Column.Prop);
  if Column.EmptyIsNull and (((Column.Prop.Kind = okText) and (Value.Text = ''))
    or (((Column.Prop.Kind = okInteger) or (Column.Prop.Kind = okBoolean)) and (Value.IntValue = 0))
    or ((Column.Prop.Kind = okFloat) and (Value.FloatValue = 0))) then
  begin
    Db.ParamNull(Param);
    Exit;
  end;
  BindKind(Db, Param, Column.Prop.Kind, Value, TypeName + '.' + Column.Prop.Name);
end;

{ Il valore di una proprietà come testo, per confrontare com'era con com'è. }
function ValueText(Kind: TOrmKind; const Value: TOrmValue; const What: string): string;
begin
  case Kind of
    okInteger, okBoolean: Result := IntToStr(Value.IntValue);
    okFloat: Result := FloatToStr(Value.FloatValue);
    okText: Result := 't' + Value.Text;
    okDate: Result := Value.Date.ToString();
    okTime: Result := Value.Time.ToString();
    okDateTime: Result := Value.DateTime.ToString();
    okInstant: Result := IntToStr(Value.Instant.ToUnixMillis());
  else
    Result := '';
  end;
end;

{ Una riga nuova per Entity nella tabella di Plan; con la chiave a zero il numero lo dà la base, e
  l'oggetto lo riceve. Restituisce la chiave. }
function InsertRow(Db: TOrmDatabase; Plan: TOrmPlan; Entity: TObject): Int64;
var
  Index, Position: Int;
  Names, Marks: string;
  WithKey: Boolean;
  Column: TOrmColumn;
begin
  Result := OrmLoad(Entity, Plan.Key.Prop).IntValue;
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
      OrmStore(Entity, Plan.Key.Prop, OrmInteger(Result));
    end;
  except
    on E: Exception do
    begin
      Db.Translate(E);
      raise;
    end;
  end;
end;

procedure TOrmAccess.Bind(const Param: string; Entity: TObject; Column: TOrmColumn);
begin
  BindColumn(Db(), Plan().TypeName, Param, Entity, Column);
end;

procedure TOrmAccess.BindValue(const Param: string; Kind: TOrmKind; const Value: TOrmValue; const What: string);
begin
  BindKind(Db(), Param, Kind, Value, What);
end;

procedure TOrmAccess.DefaultOrder(Into: TOrmExample);
begin
end;

function TOrmAccess.ColumnFor(const PropertyName, What: string): TOrmColumn;
begin
  Result := Plan().ColumnOf(PropertyName);
  if Result = nil then
    raise EOrmMapping.Create(Title() + ': ' + What + ': la classe ' + Plan().TypeName + ' non ha una colonna per la proprietà «'
      + PropertyName + '»');
end;

{ Una condizione su una colonna; il valore, se c'è, va fra quelli da legare. Il «contiene» non usa
  like: i segni % e _ dentro il testo cercato resterebbero jolly, e la clausola escape non accetta
  ovunque un parametro. Ogni base ha la sua funzione che dice dove un testo sta dentro un altro. }
function TOrmAccess.Condition(Column: TOrmColumn; Compare: TOrmCompare; Kind: TOrmKind; const Value: TOrmValue;
  IgnoreCase: Boolean; Bound: TList<TOrmBound>): string;
var
  Item: TOrmBound;
  Left, Right, Found: string;
begin
  if Compare = ocIsNull then
    Exit(Column.Column + ' is null');
  if Compare = ocIsNotNull then
    Exit(Column.Column + ' is not null');
  if Kind <> Column.Prop.Kind then
    raise EOrmMapping.Create(Title() + ': il criterio sulla proprietà «' + Column.Prop.Name + '» di ' + Plan().TypeName
      + ' ha un valore di un altro tipo');
  if ((Compare = ocContains) or (Compare = ocStartsWith)) and (Kind <> okText) then
    raise EOrmMapping.Create(Title() + ': «contiene» e «comincia con» valgono solo per i testi, non per la proprietà «'
      + Column.Prop.Name + '» di ' + Plan().TypeName);
  Item := TOrmBound.Create();
  Item.Param := 'w' + IntToStr(Bound.Count);
  Item.What := Plan().TypeName + '.' + Column.Prop.Name;
  Item.Kind := Kind;
  Item.Value := Value;
  Bound.Add(Item);
  Left := Column.Column;
  Right := ':' + Item.Param;
  if IgnoreCase and (Kind = okText) then
  begin
    Left := 'lower(' + Left + ')';
    Right := 'lower(' + Right + ')';
  end;
  case Compare of
    ocEqual: Result := Left + ' = ' + Right;
    ocNotEqual: Result := Left + ' <> ' + Right;
    ocLess: Result := Left + ' < ' + Right;
    ocLessOrEqual: Result := Left + ' <= ' + Right;
    ocGreater: Result := Left + ' > ' + Right;
    ocGreaterOrEqual: Result := Left + ' >= ' + Right;
  else
    begin
      case Db().Dialect(Plan().Database) of
        odPostgres: Found := 'strpos(' + Left + ', ' + Right + ')';
        odMysql: Found := 'locate(' + Right + ', ' + Left + ')';
      else
        Found := 'instr(' + Left + ', ' + Right + ')';
      end;
      if Compare = ocContains then
        Result := Found + ' > 0'
      else
        Result := Found + ' = 1';
    end;
  end;
end;

{ ' where …' oppure ''. }
function TOrmAccess.WhereOf(Example: TOrmExample; Bound: TList<TOrmBound>): string;
var
  Index: Int;
  Column: TOrmColumn;
  Value: TOrmValue;
  Counts: Boolean;
  Compare: TOrmCompare;
  Parts: TList<String>;
  Criterion: TOrmCriterion;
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
      Parts.Add(Condition(Plan().Key, ocEqual, okInteger, OrmInteger(KeyOf(Example.Sample())), False, Bound))
    else
      for Index := 0 to Plan().Columns.Count - 1 do
      begin
        Column := Plan().Columns[Index];
        if Example.IsExcluded(Column.Prop.Name) then
          Continue;
        Value := OrmLoad(Example.Sample(), Column.Prop);
        Compare := ocEqual;
        case Column.Prop.Kind of
          okInteger, okBoolean: Counts := Value.IntValue <> 0;
          okFloat: Counts := Value.FloatValue <> 0;
          okText:
            begin
              Counts := Value.Text <> '';
              if Example.IsContains() then
                Compare := ocContains
              else if Example.IsStartsWith() then
                Compare := ocStartsWith;
            end;
          okDate: Counts := Value.Date.Year <> 0;
          okDateTime: Counts := Value.DateTime.Date.Year <> 0;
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
function TOrmAccess.OrderOf(Example: TOrmExample; const FirstProperty: string; FirstDescending: Boolean): string;
var
  Index: Int;
  Wanted: TOrmExample;
  Column: TOrmColumn;
  Seen: TList<String>;

  procedure Append(Found: TOrmColumn; Descending: Boolean);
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
    Wanted := TOrmExample.Create(nil);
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
procedure TOrmAccess.Search(Example: TOrmExample; const Order: string; Offset, Limit: Int64; Into: TList<TObject>; Followed: Boolean);
var
  Bound: TList<TOrmBound>;
  Index: Int;
  Sql: string;
  Entity: TObject;
  Waiting: TOrmTracked;
begin
  { dentro una transazione una ricerca di oggetti seguiti deve trovare ciò che è appena cambiato:
    prima lo si scrive. Fuori no: si scrive solo quando lo si chiede (Flush) }
  if Followed and Db().InTransaction(Plan().Database) then
    Entities().Flush(Db(), Plan().Database);
  Bound := TList<TOrmBound>.Create();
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
      Db().Translate(E);
      raise;
    end;
  end;
end;

procedure TOrmAccess.FindFiltered(Example: TOrmExample; Into: TList<TObject>);
begin
  Search(Example, OrderOf(Example, '', False), 0, -1, Into, False);
end;

procedure TOrmAccess.FindSome(Example: TOrmExample; Offset, Limit: Int64; Into: TList<TObject>);
begin
  if (Offset < 0) or (Limit < 0) then
    raise EOrmMapping.Create(Title() + '.FindSome: righe da saltare e da prendere non possono essere negative');
  Search(Example, OrderOf(Example, '', False), Offset, Limit, Into, False);
end;

function TOrmAccess.FindFirst(Example: TOrmExample; Target: TObject): Boolean;
var
  Found: TList<TObject>;
  Index: Int;
begin
  NeedSameClass(Target, 'FindFirst');
  Found := TList<TObject>.Create();
  Search(Example, OrderOf(Example, '', False), 0, 1, Found, False);
  Result := Found.Count > 0;
  if Result then
    for Index := 0 to Plan().Columns.Count - 1 do
      OrmStore(Target, Plan().Columns[Index].Prop, OrmLoad(Found[0], Plan().Columns[Index].Prop));
end;

function TOrmAccess.CountFiltered(Example: TOrmExample): Int64;
var
  Bound: TList<TOrmBound>;
  Index: Int;
begin
  Result := 0;
  Bound := TList<TOrmBound>.Create();
  try
    Db().Prepare(Plan().Database, 'select count(*) as row_count from ' + Plan().Table + WhereOf(Example, Bound));
    for Index := 0 to Bound.Count - 1 do
      BindValue(Bound[Index].Param, Bound[Index].Kind, Bound[Index].Value, Bound[Index].What);
    Result := Db().FieldInt('row_count');
  except
    on E: Exception do
    begin
      Db().Translate(E);
      raise;
    end;
  end;
end;

procedure TOrmAccess.FindSorted(Example: TOrmExample; const FirstProperty: string; FirstDescending: Boolean; Offset, Limit: Int64;
  Into: TList<TObject>);
begin
  Search(Example, OrderOf(Example, FirstProperty, FirstDescending), Offset, Limit, Into, False);
end;

{ ---------- TOrmExample ---------- }

constructor TOrmExample.Create(Sample: TObject);
begin
  FSample := Sample;
  FExcluded := TList<String>.Create();
  FCriteria := TList<TOrmCriterion>.Create();
  FOrders := TList<TOrmOrder>.Create();
end;

function TOrmExample.Contains: TOrmExample;
begin
  FContains := True;
  FStartsWith := False;
  Result := Self;
end;

function TOrmExample.StartsWith: TOrmExample;
begin
  FStartsWith := True;
  FContains := False;
  Result := Self;
end;

function TOrmExample.IgnoreCase: TOrmExample;
begin
  FIgnoreCase := True;
  Result := Self;
end;

function TOrmExample.Exclude(const PropertyName: string): TOrmExample;
begin
  FExcluded.Add(LowerCase(PropertyName));
  Result := Self;
end;

function TOrmExample.Add(const PropertyName: string; Compare: TOrmCompare; Kind: TOrmKind; const Value: TOrmValue): TOrmExample;
var
  Criterion: TOrmCriterion;
begin
  Criterion := TOrmCriterion.Create();
  Criterion.PropertyName := PropertyName;
  Criterion.Compare := Compare;
  Criterion.Kind := Kind;
  Criterion.Value := Value;
  FCriteria.Add(Criterion);
  Result := Self;
end;

function TOrmExample.WhereInteger(const PropertyName: string; Compare: TOrmCompare; Value: Int64): TOrmExample;
begin
  Result := Add(PropertyName, Compare, okInteger, OrmInteger(Value));
end;

function TOrmExample.WhereText(const PropertyName: string; Compare: TOrmCompare; const Value: string): TOrmExample;
begin
  Result := Add(PropertyName, Compare, okText, OrmText(Value));
end;

function TOrmExample.WhereFloat(const PropertyName: string; Compare: TOrmCompare; Value: Float64): TOrmExample;
begin
  Result := Add(PropertyName, Compare, okFloat, OrmFloat(Value));
end;

function TOrmExample.WhereBoolean(const PropertyName: string; Value: Boolean): TOrmExample;
begin
  Result := Add(PropertyName, ocEqual, okBoolean, OrmBoolean(Value));
end;

function TOrmExample.WhereDate(const PropertyName: string; Compare: TOrmCompare; const Value: TDate): TOrmExample;
begin
  Result := Add(PropertyName, Compare, okDate, OrmDate(Value));
end;

function TOrmExample.WhereDateTime(const PropertyName: string; Compare: TOrmCompare; const Value: TDateTime): TOrmExample;
begin
  Result := Add(PropertyName, Compare, okDateTime, OrmDateTime(Value));
end;

function TOrmExample.WhereNull(const PropertyName: string): TOrmExample;
begin
  Result := Add(PropertyName, ocIsNull, okOther, OrmInteger(0));
end;

function TOrmExample.WhereNotNull(const PropertyName: string): TOrmExample;
begin
  Result := Add(PropertyName, ocIsNotNull, okOther, OrmInteger(0));
end;

function TOrmExample.OrderBy(const PropertyName: string): TOrmExample;
var
  Order: TOrmOrder;
begin
  Order := TOrmOrder.Create();
  Order.PropertyName := PropertyName;
  Order.Descending := False;
  FOrders.Add(Order);
  Result := Self;
end;

function TOrmExample.OrderByDescending(const PropertyName: string): TOrmExample;
begin
  Result := OrderBy(PropertyName);
  FOrders[FOrders.Count - 1].Descending := True;
end;

function TOrmExample.Sample: TObject;
begin
  Result := FSample;
end;

function TOrmExample.IsContains: Boolean;
begin
  Result := FContains;
end;

function TOrmExample.IsStartsWith: Boolean;
begin
  Result := FStartsWith;
end;

function TOrmExample.IsIgnoreCase: Boolean;
begin
  Result := FIgnoreCase;
end;

function TOrmExample.IsExcluded(const PropertyName: string): Boolean;
begin
  Result := FExcluded.IndexOf(LowerCase(PropertyName)) >= 0;
end;

function TOrmExample.Criteria: TList<TOrmCriterion>;
begin
  Result := FCriteria;
end;

function TOrmExample.Orders: TList<TOrmOrder>;
begin
  Result := FOrders;
end;

procedure TOrmAccess.Fill(Target: TObject);
begin
  FillWith(Plan(), Target);
end;

procedure TOrmAccess.FillWith(Source: TOrmPlan; Target: TObject);
var
  Index: Int;
  Value: TOrmValue;
begin
  for Index := 0 to Source.Columns.Count - 1 do
    if Db().Read(Source.Columns[Index].Column, Source.Columns[Index].Prop.Kind, Value) then
      OrmStore(Target, Source.Columns[Index].Prop, Value);
end;

function TOrmAccess.LinkFor(const PropertyName, What: string; IsList: Boolean): TOrmLink;
begin
  Result := Plan().LinkOf(PropertyName);
  if (Result = nil) or (Result.IsList <> IsList) then
  begin
    if IsList then
      raise EOrmMapping.Create(Title() + '.' + What + ': la classe ' + Plan().TypeName + ' non dichiara una lista «'
        + PropertyName + '» (Children nel metodo Mapping, <children> nel file del sito)')
    else
      raise EOrmMapping.Create(Title() + '.' + What + ': la classe ' + Plan().TypeName + ' non dichiara un oggetto legato «'
        + PropertyName + '» (Reference nel metodo Mapping, <reference> nel file del sito)');
  end;
end;

const
  { quante chiavi in un «in (…)»: sotto i limiti di ogni base, e l'istruzione resta corta }
  KeysPerRead = 200;

{ Le righe della classe legata la cui colonna Match ha uno dei valori di Keys, aggiunte a Into. }
procedure TOrmAccess.ReadRelated(Related: TOrmPlan; RelatedClass: TOrmClass; Match: TOrmColumn; Keys: TList<Int64>;
  const Order: string; Into: TList<TObject>);
var
  Start, Index, Last: Int;
  Marks: string;
  Row: TObject;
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
        Row := RelatedClass.NewObject();
        FillWith(Related, Row);
        Into.Add(Row);
        Db().Next();
      end;
    except
      on E: Exception do
      begin
        Db().Translate(E);
        raise;
      end;
    end;
    Start := Last + 1;
  end;
end;

{ Una copia: un oggetto nuovo con le stesse colonne. }
function CopyOf(Related: TOrmPlan; RelatedClass: TOrmClass; Source: TObject): TObject;
var
  Index: Int;
begin
  Result := RelatedClass.NewObject();
  for Index := 0 to Related.Columns.Count - 1 do
    OrmStore(Result, Related.Columns[Index].Prop, OrmLoad(Source, Related.Columns[Index].Prop));
end;

procedure TOrmAccess.LoadReferences(Entities: TList<TObject>; const PropertyName: string);
var
  Link: TOrmLink;
  Related: TOrmPlan;
  RelatedClass, OwnClass: TOrmClass;
  Keys: TList<Int64>;
  Rows: TList<TObject>;
  ByKey: TOrderedDictionary<string, TObject>;
  Used: TOrderedDictionary<string, Boolean>;
  Index: Int;
  Wanted: Int64;
  Found: TObject;
  Seen, Given: Boolean;
begin
  Link := LinkFor(PropertyName, 'LoadReference', False);
  OrmCheckLinks(Plan());
  Related := RelatedPlan(Plan(), Link, RelatedClass);
  OwnClass := OrmClassNamed(Plan().TypeName);
  Keys := TList<Int64>.Create();
  Used := TOrderedDictionary<string, Boolean>.Create();
  for Index := 0 to Entities.Count - 1 do
  begin
    NeedSameClass(Entities[Index], 'LoadReference');
    Wanted := OrmLoad(Entities[Index], Plan().ColumnOf(Link.By).Prop).IntValue;
    if (Wanted <> 0) and not Used.TryGetValue(IntToStr(Wanted), Seen) then
    begin
      Used[IntToStr(Wanted)] := True;
      Keys.Add(Wanted);
    end;
  end;
  Rows := TList<TObject>.Create();
  ReadRelated(Related, RelatedClass, Related.Key, Keys, Related.Key.Column, Rows);
  ByKey := TOrderedDictionary<string, TObject>.Create();
  for Index := 0 to Rows.Count - 1 do
    ByKey[IntToStr(OrmLoad(Rows[Index], Related.Key.Prop).IntValue)] := Rows[Index];
  Used := TOrderedDictionary<string, Boolean>.Create();
  for Index := 0 to Entities.Count - 1 do
  begin
    Wanted := OrmLoad(Entities[Index], Plan().ColumnOf(Link.By).Prop).IntValue;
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

function TOrmAccess.LoadReference(Entity: TObject; const PropertyName: string): Boolean;
var
  One: TList<TObject>;
  Link: TOrmLink;
begin
  NeedSameClass(Entity, 'LoadReference');
  Link := LinkFor(PropertyName, 'LoadReference', False);
  One := TList<TObject>.Create();
  One.Add(Entity);
  { per dire se è stato trovato: prima la proprietà si vuota }
  OrmClassNamed(Plan().TypeName).SetChild(Entity, Link.Nested.LowerName, nil);
  LoadReferences(One, PropertyName);
  Result := OrmClassNamed(Plan().TypeName).Child(Entity, Link.Nested.LowerName) <> nil;
end;

procedure TOrmAccess.LoadChildrenOf(Entities: TList<TObject>; const PropertyName: string);
var
  Link: TOrmLink;
  Related: TOrmPlan;
  RelatedClass, OwnClass: TOrmClass;
  Match: TOrmColumn;
  Keys: TList<Int64>;
  Rows: TList<TObject>;
  Owners: TOrderedDictionary<string, TList<TObject>>;
  Same: TList<TObject>;
  Index, Position: Int;
  Own: Int64;
  Order: string;
  Child: TObject;
  Given: Boolean;
begin
  Link := LinkFor(PropertyName, 'LoadChildren', True);
  OrmCheckLinks(Plan());
  Related := RelatedPlan(Plan(), Link, RelatedClass);
  OwnClass := OrmClassNamed(Plan().TypeName);
  Match := Related.ColumnOf(Link.By);
  Keys := TList<Int64>.Create();
  Owners := TOrderedDictionary<string, TList<TObject>>.Create();
  for Index := 0 to Entities.Count - 1 do
  begin
    NeedSameClass(Entities[Index], 'LoadChildren');
    if OwnClass.ItemCount(Entities[Index], Link.Nested.LowerName) > 0 then
      raise EOrmMapping.Create(Title() + '.LoadChildren: la lista «' + Link.Nested.Name + '» di ' + Plan().TypeName
        + ' ha già degli elementi: si carica in un oggetto appena letto');
    Own := KeyOf(Entities[Index]);
    if Own = 0 then
      Continue;
    Same := nil;
    if not Owners.TryGetValue(IntToStr(Own), Same) then
    begin
      Same := TList<TObject>.Create();
      Owners[IntToStr(Own)] := Same;
      Keys.Add(Own);
    end;
    Same.Add(Entities[Index]);
  end;
  Order := Related.Key.Column;
  if Link.OrderBy <> '' then
    Order := Related.ColumnOf(Link.OrderBy).Column + ', ' + Order;
  Rows := TList<TObject>.Create();
  ReadRelated(Related, RelatedClass, Match, Keys, Order, Rows);
  for Index := 0 to Rows.Count - 1 do
  begin
    Same := nil;
    if not Owners.TryGetValue(IntToStr(OrmLoad(Rows[Index], Match.Prop).IntValue), Same) then
      Continue;
    Given := False;
    for Position := 0 to Same.Count - 1 do
    begin
      Child := Rows[Index];
      if IsFollowed(Same[Position]) then
      begin
        { nella lista di un oggetto seguito entrano gli oggetti che la sessione segue }
        if Given and (Self.Entities().Find(Related.TypeName, OrmLoad(Child, Related.Key.Prop).IntValue) = nil) then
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
        Keys.Add(OrmLoad(OwnClass.Item(Entities[Index], Link.Nested.LowerName, Position), Related.Key.Prop).IntValue);
      Self.Entities().KnowList(Self.Entities().Find(Plan().TypeName, KeyOf(Entities[Index])), Link.Nested.LowerName, Keys);
    end;
end;

function TOrmAccess.LoadChildren(Entity: TObject; const PropertyName: string): Int;
var
  One: TList<TObject>;
begin
  NeedSameClass(Entity, 'LoadChildren');
  One := TList<TObject>.Create();
  One.Add(Entity);
  LoadChildrenOf(One, PropertyName);
  Result := OrmClassNamed(Plan().TypeName).ItemCount(Entity, LinkFor(PropertyName, 'LoadChildren', True).Nested.LowerName);
end;

{ ---------- la sessione delle entità ---------- }

constructor TOrmSession.Create;
begin
  FByKey := TOrderedDictionary<string, TOrmTracked>.Create();
  FAll := TList<TOrmTracked>.Create();
  FCount := 0;
end;

function TOrmSession.NameOf(const TypeName: string; Key: Int64): string;
begin
  Result := LowerCase(TypeName) + '#' + IntToStr(Key);
end;

function TOrmSession.Find(const TypeName: string; Key: Int64): TOrmTracked;
begin
  Result := nil;
  if not FByKey.TryGetValue(NameOf(TypeName, Key), Result) then
    Result := nil;
end;

function TOrmSession.Track(Plan: TOrmPlan; Entity: TObject; Key: Int64): TOrmTracked;
begin
  if Find(Plan.TypeName, Key) = nil then
    FCount := FCount + 1;
  Result := TOrmTracked.Create();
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

procedure TOrmSession.Remember(Found: TOrmTracked);
var
  Index: Int;
begin
  Found.Snapshot := TList<String>.Create();
  for Index := 0 to Found.Plan.Columns.Count - 1 do
    Found.Snapshot.Add(ValueText(Found.Plan.Columns[Index].Prop.Kind, OrmLoad(Found.Entity, Found.Plan.Columns[Index].Prop),
      Found.Plan.TypeName + '.' + Found.Plan.Columns[Index].Prop.Name));
end;

{ Le colonne del piano (per posizione) il cui valore non è più quello ricordato. }
function TOrmSession.ChangedColumns(Found: TOrmTracked): TList<Int>;
var
  Index: Int;
begin
  Result := TList<Int>.Create();
  for Index := 0 to Found.Plan.Columns.Count - 1 do
    if ValueText(Found.Plan.Columns[Index].Prop.Kind, OrmLoad(Found.Entity, Found.Plan.Columns[Index].Prop),
        Found.Plan.TypeName + '.' + Found.Plan.Columns[Index].Prop.Name) <> Found.Snapshot[Index] then
      Result.Add(Index);
end;

procedure TOrmSession.WriteChanges(Db: TOrmDatabase; Found: TOrmTracked; Changed: TList<Int>);
var
  Position: Int;
  Pairs: string;
  Column: TOrmColumn;
begin
  Pairs := '';
  for Position := 0 to Changed.Count - 1 do
  begin
    Column := Found.Plan.Columns[Changed[Position]];
    if Column = Found.Plan.Key then
      raise EOrmMapping.Create(Found.Plan.TypeName + ': la chiave di un oggetto seguito non si cambia (era ' + IntToStr(Found.Key) + ')');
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
      Db.NotFound(Found.Plan.TypeName + ': la riga con ' + Found.Plan.Key.Column + ' = ' + IntToStr(Found.Key)
        + ' non c''è più: ciò che è cambiato nell''oggetto non si può scrivere');
  end;
end;

procedure TOrmSession.KnowList(Found: TOrmTracked; const PropertyName: string; Keys: TList<Int64>);
begin
  Found.Known[LowerCase(PropertyName)] := Keys;
end;

function TOrmSession.CascadeLink(Db: TOrmDatabase; Found: TOrmTracked; Link: TOrmLink): Int;
var
  Related: TOrmPlan;
  RelatedClass, OwnClass: TOrmClass;
  Child: TObject;
  ChildKey: Int64;
  Other: TOrmTracked;
  Before, After: TList<Int64>;
  Everything: TList<Int>;
  Index, Position: Int;
  Still: Boolean;
  Match: TOrmColumn;
begin
  Result := 0;
  Related := RelatedPlan(Found.Plan, Link, RelatedClass);
  OwnClass := OrmClassNamed(Found.Plan.TypeName);
  if not Link.IsList then
  begin
    { un oggetto legato: se non ha ancora una riga nasce adesso; la sua chiave va nel legame }
    Child := OwnClass.Child(Found.Entity, Link.Nested.LowerName);
    if Child = nil then
      Exit;
    ChildKey := OrmLoad(Child, Related.Key.Prop).IntValue;
    if ChildKey = 0 then
    begin
      ChildKey := InsertRow(Db, Related, Child);
      Track(Related, Child, ChildKey);
      Result := 1;
    end;
    OrmStore(Found.Entity, Found.Plan.ColumnOf(Link.By).Prop, OrmInteger(ChildKey));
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
    OrmStore(Child, Match.Prop, OrmInteger(Found.Key));
    ChildKey := OrmLoad(Child, Related.Key.Prop).IntValue;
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
        raise EOrmMapping.Create(Found.Plan.TypeName + '.' + Link.Nested.Name + ': nella lista c''è un oggetto ' + Related.TypeName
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

function TOrmSession.Cascade(Db: TOrmDatabase; Found: TOrmTracked): Int;
var
  Index: Int;
begin
  Result := 0;
  for Index := 0 to Found.Plan.Links.Count - 1 do
    if Found.Plan.Links[Index].Cascade <> '' then
      Result := Result + CascadeLink(Db, Found, Found.Plan.Links[Index]);
end;

{ Prima di togliere la riga di Found: le righe delle sue liste dichiarate con cascade «all». }
procedure TOrmSession.RemoveChildren(Db: TOrmDatabase; Found: TOrmTracked);
var
  Index, Position: Int;
  Link: TOrmLink;
  Related: TOrmPlan;
  RelatedClass: TOrmClass;
  Match: TOrmColumn;
  Other: TOrmTracked;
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
          and (OrmLoad(Other.Entity, Match.Prop).IntValue = Found.Key) then
        Forget(Related.TypeName, Other.Key);
    end;
  end;
end;

function TOrmSession.Flush(Db: TOrmDatabase; const OnlyDatabase: string): Int;
var
  Index: Int;
  Found: TOrmTracked;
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
      Db.Translate(E);
      raise;
    end;
  end;
end;

procedure TOrmSession.BeforeCommit(Db: TOrmDatabase; const Conn: string);
begin
  Flush(Db, Conn);
end;

procedure TOrmSession.AfterRollback(const Conn: string);
begin
  { ciò che gli oggetti dicono non è più ciò che la base ha: si riparte da capo }
  Clear();
end;

function TOrmSession.Unwritten: string;
var
  Index, Position: Int;
  Found: TOrmTracked;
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

procedure TOrmSession.Forget(const TypeName: string; Key: Int64);
begin
  if Find(TypeName, Key) = nil then
    Exit;
  Find(TypeName, Key).Gone := True;
  { il posto resta, vuoto: Find lo legge come «non seguita» }
  FByKey[NameOf(TypeName, Key)] := nil;
  FCount := FCount - 1;
end;

procedure TOrmSession.Clear;
begin
  FAll := TList<TOrmTracked>.Create();
  FByKey := TOrderedDictionary<string, TOrmTracked>.Create();
  FCount := 0;
end;

function TOrmSession.Count: Int;
begin
  Result := FCount;
end;

function OrmSessionOf(Db: TOrmDatabase): TOrmSession;
begin
  if Db.Attached() = nil then
    Db.Attach(TOrmSession.Create());
  Result := TOrmSession(Db.Attached());
end;

function TOrmAccess.Entities: TOrmSession;
begin
  Result := OrmSessionOf(Db());
end;

function TOrmAccess.IsFollowed(Entity: TObject): Boolean;
var
  Found: TOrmTracked;
begin
  Found := Entities().Find(Plan().TypeName, KeyOf(Entity));
  Result := (Found <> nil) and (Found.Entity = Entity) and not Found.Removed;
end;

procedure TOrmAccess.NeedFollowed(Entity: TObject; const What: string);
begin
  NeedSameClass(Entity, What);
  if not IsFollowed(Entity) then
    raise EOrmMapping.Create(Title() + '.' + What + ': l''oggetto non è seguito dalla sessione (lo è quello che viene da Find, Require, Query)');
end;

function TOrmAccess.Adopt(Source: TOrmPlan; Row: TObject): TObject;
var
  Found: TOrmTracked;
  KeyValue: Int64;
begin
  KeyValue := OrmLoad(Row, Source.Key.Prop).IntValue;
  Found := Entities().Find(Source.TypeName, KeyValue);
  if Found <> nil then
    Exit(Found.Entity);
  Entities().Track(Source, Row, KeyValue);
  Result := Row;
end;

function TOrmAccess.Find(KeyValue: Int64): TObject;
var
  Found: TOrmTracked;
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

function TOrmAccess.Require(KeyValue: Int64): TObject;
begin
  Result := Find(KeyValue);
  if Result = nil then
    Db().NotFound(Plan().TypeName + ': nessuna riga con ' + Plan().Key.Column + ' = ' + IntToStr(KeyValue));
end;

procedure TOrmAccess.Query(Example: TOrmExample; Into: TList<TObject>);
begin
  Search(Example, OrderOf(Example, '', False), 0, -1, Into, True);
end;

procedure TOrmAccess.QuerySome(Example: TOrmExample; Offset, Limit: Int64; Into: TList<TObject>);
begin
  if Limit < 0 then
    Limit := 0;
  if Offset < 0 then
    Offset := 0;
  Search(Example, OrderOf(Example, '', False), Offset, Limit, Into, True);
end;

function TOrmAccess.QueryFirst(Example: TOrmExample): TObject;
var
  Found: TList<TObject>;
begin
  Result := nil;
  Found := TList<TObject>.Create();
  Search(Example, OrderOf(Example, '', False), 0, 1, Found, True);
  if Found.Count > 0 then
    Result := Found[0];
end;

function TOrmAccess.Refresh(Entity: TObject): Boolean;
var
  Read: TObject;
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
    OrmStore(Entity, Plan().Columns[Index].Prop, OrmLoad(Read, Plan().Columns[Index].Prop));
  Entities().Remember(Entities().Find(Plan().TypeName, KeyOf(Entity)));
end;

function TOrmAccess.Persist(Entity: TObject): Int64;
var
  Found: TOrmTracked;
  Index: Int;
begin
  NeedSameClass(Entity, 'Persist');
  if IsFollowed(Entity) then
    raise EOrmMapping.Create(Title() + '.Persist: l''oggetto è già seguito dalla sessione: ciò che cambia lo scrive Flush');
  if KeyOf(Entity) <> 0 then
  begin
    Found := Entities().Find(Plan().TypeName, KeyOf(Entity));
    if Found <> nil then
      raise EOrmMapping.Create(Title() + '.Persist: la sessione segue già un altro oggetto per la riga ' + IntToStr(KeyOf(Entity)));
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
      Db().Translate(E);
      raise;
    end;
  end;
end;

procedure TOrmAccess.Remove(Entity: TObject);
begin
  NeedFollowed(Entity, 'Remove');
  Entities().Find(Plan().TypeName, KeyOf(Entity)).Removed := True;
end;

function TOrmAccess.Flush: Int;
begin
  Result := Entities().Flush(Db(), '');
end;

procedure TOrmAccess.Evict(Entity: TObject);
begin
  NeedSameClass(Entity, 'Evict');
  if IsFollowed(Entity) then
    Entities().Forget(Plan().TypeName, KeyOf(Entity));
end;

function TOrmAccess.Contains(Entity: TObject): Boolean;
begin
  NeedSameClass(Entity, 'Contains');
  Result := IsFollowed(Entity);
end;

procedure TOrmAccess.Clear;
begin
  Entities().Clear();
end;

function TOrmAccess.Get(KeyValue: Int64; Target: TObject): Boolean;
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
      Db().Translate(E);
      raise;
    end;
  end;
end;

procedure TOrmAccess.Load(KeyValue: Int64; Target: TObject);
begin
  if not Get(KeyValue, Target) then
    Db().NotFound(Plan().TypeName + ': nessuna riga con ' + Plan().Key.Column + ' = ' + IntToStr(KeyValue));
end;

function TOrmAccess.Exists(KeyValue: Int64): Boolean;
begin
  Result := False;
  try
    Db().Prepare(Plan().Database, 'select ' + Plan().Key.Column + ' from ' + Plan().Table + ' where ' + Plan().Key.Column + ' = :k');
    Db().ParamInteger('k', KeyValue);
    Result := not Db().EOF();
  except
    on E: Exception do
    begin
      Db().Translate(E);
      raise;
    end;
  end;
end;

procedure TOrmAccess.FindAll(Into: TList<TObject>);
var
  Entity: TObject;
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
      Db().Translate(E);
      raise;
    end;
  end;
end;

function TOrmAccess.Count: Int64;
begin
  Result := 0;
  try
    Db().Prepare(Plan().Database, 'select count(*) as row_count from ' + Plan().Table);
    Result := Db().FieldInt('row_count');
  except
    on E: Exception do
    begin
      Db().Translate(E);
      raise;
    end;
  end;
end;

function TOrmAccess.Save(Entity: TObject): Int64;
begin
  NeedSameClass(Entity, 'Save');
  Result := InsertRow(Db(), Plan(), Entity);
end;

function TOrmAccess.Update(Entity: TObject): Boolean;
var
  Index, Position: Int;
  Pairs: string;
  Column: TOrmColumn;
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
      Db().Translate(E);
      raise;
    end;
  end;
  if not Result then
    Result := Exists(KeyOf(Entity));
end;

procedure TOrmAccess.SaveOrUpdate(Entity: TObject);
begin
  NeedSameClass(Entity, 'SaveOrUpdate');
  if (KeyOf(Entity) = 0) or not Update(Entity) then
    Save(Entity);
end;

function TOrmAccess.Delete(KeyValue: Int64): Boolean;
begin
  Result := False;
  try
    Db().Prepare(Plan().Database, 'delete from ' + Plan().Table + ' where ' + Plan().Key.Column + ' = :k');
    Db().ParamInteger('k', KeyValue);
    Result := Db().Execute() > 0;
  except
    on E: Exception do
    begin
      Db().Translate(E);
      raise;
    end;
  end;
end;

end.
