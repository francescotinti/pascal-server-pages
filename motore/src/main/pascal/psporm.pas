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
  SysUtils, StrUtils, Generics.Collections, DateUtils, pspscript, pspdate, pspdb, pspbean, pspmapping, pspdao;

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

  TPspEntityDao = class(TPspDao)
  private
    FPlan: TPspEntityPlan;
    procedure Bind(const Param: string; Entity: TPspBean; Column: TPspEntityColumn);
    procedure Fill(Target: TPspBean);
    procedure NeedSameClass(Entity: TPspBean; const What: string);
    function KeyOf(Entity: TPspBean): Int64;
  protected
    { Un oggetto nuovo della classe di questo DAO: Result := TCategoria.Create(). }
    function NewEntity: TPspBean; virtual; abstract;
    { La dichiarazione della classe, letta una volta per DAO. }
    function Plan: TPspEntityPlan;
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
  case Column.Prop.Kind of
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
