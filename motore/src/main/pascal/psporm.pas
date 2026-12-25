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

   Ciò che non c'è: nessuna memoria degli oggetti letti (due Get danno due oggetti), nessuna
   scrittura automatica di ciò che cambia (si chiama Update), nessun caricamento pigro. *)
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

  { La dichiarazione di una classe, controllata e messa in ordine: ciò che serve a comporre l'SQL. }
  TPspEntityPlan = class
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

  TPspEntityDao = class(TPspDao)
  private
    FPlan: TPspEntityPlan;
    procedure BindValue(const Param: string; Kind: TPspPropertyKind; const Value: TPspValue; const What: string);
    function ColumnFor(const PropertyName, What: string): TPspEntityColumn;
    function Condition(Column: TPspEntityColumn; Compare: TPspCompare; Kind: TPspPropertyKind; const Value: TPspValue;
      IgnoreCase: Boolean; Bound: TList<TPspBoundValue>): string;
    function WhereOf(Example: TPspExample; Bound: TList<TPspBoundValue>): string;
    function OrderOf(Example: TPspExample; const FirstProperty: string; FirstDescending: Boolean): string;
    procedure Search(Example: TPspExample; const Order: string; Offset, Limit: Int64; Into: TList<TPspBean>);
    procedure Bind(const Param: string; Entity: TPspBean; Column: TPspEntityColumn);
    procedure Fill(Target: TPspBean);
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
  end;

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

function PspEntityPlan(Entity: TPspBean): TPspEntityPlan;
var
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
  Properties := PspBeanProperties(Entity);
  { ciò che la dichiarazione nomina deve esistere }
  Named := Declared.Named();
  for Index := 0 to Named.Count - 1 do
    if PspBeanProperty(Entity, Named[Index]) = nil then
      raise EPspMapping.Create(Title + ': la classe non ha una proprietà published «' + Named[Index] + '»');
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
    raise EPspMapping.Create(Title + ': la chiave «' + Declared.KeyName() + '» non è una proprietà published scrivibile della classe');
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
  Result := PspBeanGet(Entity, Plan().Key.Prop.Name).IntValue;
end;

procedure TPspEntityDao.Bind(const Param: string; Entity: TPspBean; Column: TPspEntityColumn);
var
  Value: TPspValue;
  What: string;
begin
  Value := PspBeanGet(Entity, Column.Prop.Name);
  What := Plan().TypeName + '.' + Column.Prop.Name;
  if Column.EmptyIsNull and (((Column.Prop.Kind = propText) and (Value.Text = ''))
    or (((Column.Prop.Kind = propInteger) or (Column.Prop.Kind = propBoolean)) and (Value.IntValue = 0))
    or ((Column.Prop.Kind = propFloat) and (Value.FloatValue = 0))) then
  begin
    Db().ParamNull(Param);
    Exit;
  end;
  BindValue(Param, Column.Prop.Kind, Value, What);
end;

procedure TPspEntityDao.BindValue(const Param: string; Kind: TPspPropertyKind; const Value: TPspValue; const What: string);
begin
  case Kind of
    propInteger: Db().ParamInteger(Param, Value.IntValue);
    propBoolean: Db().ParamBoolean(Param, Value.IntValue <> 0);
    propFloat: Db().ParamFloat(Param, Value.FloatValue);
    propText: Db().ParamText(Param, Value.Text);
    { la data zero (una proprietà mai assegnata) parte come NULL: lo fa la sessione }
    propDate: Db().ParamDate(Param, PspToDate(Value, What));
    propTime: Db().ParamTime(Param, PspToTime(Value, What));
    propDateTime: Db().ParamDateTime(Param, PspToDateTime(Value, What));
    propInstant: Db().ParamInstant(Param, PspToInstant(Value, What));
  end;
end;

procedure TPspEntityDao.DefaultOrder(Into: TPspExample);
begin
end;

function TPspEntityDao.ColumnFor(const PropertyName, What: string): TPspEntityColumn;
var
  Index: Int;
begin
  Result := nil;
  for Index := 0 to Plan().Columns.Count - 1 do
    if Plan().Columns[Index].Prop.LowerName = LowerCase(PropertyName) then
      Result := Plan().Columns[Index];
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
        Value := PspBeanGet(Example.Sample(), Column.Prop.Name);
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
procedure TPspEntityDao.Search(Example: TPspExample; const Order: string; Offset, Limit: Int64; Into: TList<TPspBean>);
var
  Bound: TList<TPspBoundValue>;
  Index: Int;
  Sql: string;
  Entity: TPspBean;
begin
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
  Search(Example, OrderOf(Example, '', False), 0, -1, Into);
end;

procedure TPspEntityDao.FindSome(Example: TPspExample; Offset, Limit: Int64; Into: TList<TPspBean>);
begin
  if (Offset < 0) or (Limit < 0) then
    raise EPspMapping.Create(Self.ClassName + '.FindSome: righe da saltare e da prendere non possono essere negative');
  Search(Example, OrderOf(Example, '', False), Offset, Limit, Into);
end;

function TPspEntityDao.FindFirst(Example: TPspExample; Target: TPspBean): Boolean;
var
  Found: TList<TPspBean>;
  Index: Int;
begin
  NeedSameClass(Target, 'FindFirst');
  Found := TList<TPspBean>.Create();
  Search(Example, OrderOf(Example, '', False), 0, 1, Found);
  Result := Found.Count > 0;
  if Result then
    for Index := 0 to Plan().Columns.Count - 1 do
      PspBeanSet(Target, Plan().Columns[Index].Prop.Name, PspBeanGet(Found[0], Plan().Columns[Index].Prop.Name));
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
  Search(Example, OrderOf(Example, Table.SortColumn, Table.Descending), Table.Offset, Table.PageSize, Into);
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
var
  Index: Int;
begin
  for Index := 0 to Plan().Columns.Count - 1 do
    FillProperty(Target, Plan().Columns[Index].Prop, Plan().Columns[Index].Column);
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
var
  Index, Position: Int;
  Names, Marks: string;
  WithKey: Boolean;
  Column: TPspEntityColumn;
begin
  NeedSameClass(Entity, 'Save');
  Result := KeyOf(Entity);
  { con la chiave a zero la colonna non si scrive: il numero lo dà la base }
  WithKey := Result <> 0;
  Names := '';
  Marks := '';
  Position := 0;
  for Index := 0 to Plan().Columns.Count - 1 do
  begin
    Column := Plan().Columns[Index];
    if (Column = Plan().Key) and not WithKey then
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
    Db().Prepare(Plan().Database, 'insert into ' + Plan().Table + ' (' + Names + ') values (' + Marks + ')');
    for Index := 0 to Plan().Columns.Count - 1 do
    begin
      Column := Plan().Columns[Index];
      if (Column = Plan().Key) and not WithKey then
        Continue;
      Bind('p' + IntToStr(Index), Entity, Column);
    end;
    Db().Execute();
    if not WithKey then
    begin
      Result := Db().LastId(Plan().Database);
      PspBeanSet(Entity, Plan().Key.Prop.Name, PspInteger(Result));
    end;
  except
    on E: Exception do
    begin
      PspTranslateDataError(E);
      raise;
    end;
  end;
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
