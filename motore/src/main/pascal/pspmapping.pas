(* Come una classe del sito sta in una tabella, dichiarato una volta: nella classe (il metodo Mapping
   di un TPspBean) oppure nel file del sito (<entity>), che si cambia senza ricompilare.

   Un TPspMapping dice la tabella, la base di dati, la proprietà che fa da chiave, e per le
   proprietà che non seguono la regola il nome della colonna. La regola: ogni proprietà scrivibile,
   published (mostrata) o della sezione public (conservata ma non mostrata), è una colonna, col nome
   in minuscolo e un trattino basso davanti a ogni maiuscola dentro la parola (PrezzoCent,
   prezzo_cent). Con OnlyListed vale l'altra regola, quella dei file hbm di Hibernate: sono colonne
   solo la chiave e le proprietà che la dichiarazione elenca. Lo legge psporm.pas.

   Le dichiarazioni del file del sito stanno in un registro per nome di classe, scritto all'avvio e
   poi solo letto. Senza dipendenze dal motore.

   Le associazioni (Reference, Children) dicono solo come due classi sono legate: a caricarle è il
   DAO, quando glielo si chiede. *)
unit pspmapping;

interface

uses
  SysUtils, StrUtils, Generics.Collections;

type
  { Un'associazione dichiarata: una proprietà che è un altro oggetto (Reference) o una lista di
    oggetti (Children), e la proprietà che fa da legame. }
  TPspAssociation = class
  public
    PropertyName, By, OrderBy: string;
    IsList: Boolean;
    { '' | 'save' | 'all' }
    Cascade: string;
    Orphans: Boolean;
  end;

  TPspMapping = class
  private
    FAssociations: TList<TPspAssociation>;
    procedure Associate(const PropertyName, By, OrderBy: string; IsList: Boolean);
    FTable, FDatabase, FKey: string;
    FOnlyListed: Boolean;
    FProperties, FColumns, FSkipped, FEmptyIsNull: TList<String>;
    function IndexOfProperty(const Name: string): Int;
  public
    constructor Create;
    { La tabella: senza, la classe non è un'entità. }
    procedure Table(const Name: string);
    { Il nome della base fra quelle di --db. }
    procedure Database(const Name: string);
    { La proprietà che fa da chiave: un intero. Senza, «Id». }
    procedure Key(const PropertyName: string);
    { Una proprietà e la sua colonna; senza ColumnName la colonna ha il nome della regola (serve
      per elencare la proprietà quando vale OnlyListed). }
    procedure Column(const PropertyName: string; const ColumnName: string = '');
    { Da qui sono colonne solo la chiave e le proprietà elencate (Column, EmptyIsNull): una
      proprietà aggiunta domani alla classe non diventa una colonna da sola. }
    procedure OnlyListed;
    function IsOnlyListed: Boolean;
    { Vero se la proprietà è nominata da Column o da EmptyIsNull. }
    function IsListed(const PropertyName: string): Boolean;
    { Una proprietà che non sta nella tabella. }
    procedure Skip(const PropertyName: string);
    { Una proprietà il cui zero, o testo vuoto, o falso, si scrive NULL nella tabella: in Pascal
      una proprietà non può essere «nulla», e una colonna NULL si legge zero o vuota; senza questa
      dichiarazione leggere una riga e riscriverla cambierebbe quel NULL in 0 o ''. (Le date non
      ne hanno bisogno: una data mai assegnata parte sempre come NULL.) }
    procedure EmptyIsNull(const PropertyName: string);
    { Molti a uno: la proprietà PropertyName è un oggetto di un'altra classe con una tabella, quello
      la cui chiave sta nella proprietà By di questa classe (Categoria, per CategoriaId). }
    procedure Reference(const PropertyName, By: string);
    { Uno a molti: la proprietà PropertyName è una lista di oggetti di un'altra classe con una
      tabella, quelli che nella loro proprietà By hanno la chiave di questo (Righe, per OrdineId);
      OrderBy è la proprietà di quella classe che li ordina, se non basta la loro chiave. }
    procedure Children(const PropertyName, By: string; const OrderBy: string = '');
    { Ciò che la sessione scrive dell'oggetto lo scrive anche dei legati di PropertyName, dichiarata
      prima con Reference o Children. Mode: 'save' (i legati nuovi nascono, quelli cambiati si
      scrivono, il legame riceve la chiave) oppure 'all' (in più, tolto l'oggetto si tolgono le
      righe della lista; solo per Children). È il cascade di Hibernate. }
    procedure Cascade(const PropertyName, Mode: string);
    { Un elemento tolto dalla lista PropertyName (Children con Cascade) è una riga da togliere:
      il delete-orphan di Hibernate. }
    procedure DeleteOrphans(const PropertyName: string);
    function Associations: TList<TPspAssociation>;
    { Ciò che Other dichiara prende il posto di ciò che è dichiarato qui: tabella, base e chiave
      se le dice, e proprietà per proprietà; il resto rimane. }
    procedure ReplaceWith(Other: TPspMapping);
    function TableName: string;
    function DatabaseName: string;
    function KeyName: string;
    { '' se la proprietà segue la regola. Senza badare a maiuscole. }
    function ColumnOf(const PropertyName: string): string;
    function IsSkipped(const PropertyName: string): Boolean;
    function IsEmptyNull(const PropertyName: string): Boolean;
    { Le proprietà nominate da Column, Skip ed EmptyIsNull, per chi controlla che esistano. }
    function Named: TList<String>;
  end;

{ La dichiarazione del file del sito per una classe ('TCategoria'), senza badare a maiuscole.
  PspDeclareMapping la crea (o la rifà da capo); PspDeclaredMapping dà nil se non c'è. Si dichiara
  prima di avviare il server. }
function PspDeclareMapping(const ClassName: string): TPspMapping;
function PspDeclaredMapping(const ClassName: string): TPspMapping;
procedure PspResetMappings;

{ PrezzoCent diventa prezzo_cent, Id id, CodiceIVA codice_iva. }
function PspColumnName(const PropertyName: string): string;
{ Vero se Name può stare com'è nel testo di un'istruzione SQL: una lettera o un trattino basso,
  poi lettere, cifre e trattini bassi; al più 63. I nomi di tabelle e colonne non sono valori e
  non possono essere parametri: per questo si accettano solo questi. }
function PspIsSqlName(const Name: string): Boolean;

implementation

var
  GDeclared: TOrderedDictionary<string, TPspMapping>;

function PspDeclareMapping(const ClassName: string): TPspMapping;
begin
  if GDeclared = nil then
    GDeclared := TOrderedDictionary<string, TPspMapping>.Create();
  Result := TPspMapping.Create();
  GDeclared[LowerCase(ClassName)] := Result;
end;

function PspDeclaredMapping(const ClassName: string): TPspMapping;
begin
  Result := nil;
  if GDeclared = nil then
    Exit;
  if not GDeclared.TryGetValue(LowerCase(ClassName), Result) then
    Result := nil;
end;

procedure PspResetMappings;
begin
  GDeclared := nil;
end;

function PspColumnName(const PropertyName: string): string;
var
  Position, Code, Before, After: Int;
  Builder: TStringBuilder;
  IsUpper: Boolean;
begin
  Builder := TStringBuilder.Create();
  for Position := 0 to Length(PropertyName) - 1 do
  begin
    Code := PropertyName[Position];
    IsUpper := (Code >= 65) and (Code <= 90);
    if IsUpper and (Position > 0) then
    begin
      Before := PropertyName[Position - 1];
      After := 0;
      if Position + 1 < Length(PropertyName) then
        After := PropertyName[Position + 1];
      { una maiuscola dopo una minuscola o una cifra (prezzoCent), o l'ultima di una sigla
        seguita da una minuscola (IVAEstera: iva_estera) }
      if ((Before >= 97) and (Before <= 122)) or ((Before >= 48) and (Before <= 57))
        or ((Before >= 65) and (Before <= 90) and (After >= 97) and (After <= 122)) then
        Builder.Append('_');
    end;
    if IsUpper then
      Builder.AppendByte(Byte(Code + 32))
    else
      Builder.AppendByte(Byte(Code));
  end;
  Result := Builder.ToString();
end;

function PspIsSqlName(const Name: string): Boolean;
var
  Position, Code: Int;
begin
  Result := (Name <> '') and (Length(Name) <= 63);
  for Position := 0 to Length(Name) - 1 do
  begin
    Code := Name[Position];
    if not (((Code >= 97) and (Code <= 122)) or ((Code >= 65) and (Code <= 90)) or (Code = 95)
      or ((Code >= 48) and (Code <= 57) and (Position > 0))) then
      Result := False;
  end;
end;

constructor TPspMapping.Create;
begin
  FTable := '';
  FOnlyListed := False;
  FDatabase := '';
  FKey := '';
  FProperties := TList<String>.Create();
  FColumns := TList<String>.Create();
  FSkipped := TList<String>.Create();
  FEmptyIsNull := TList<String>.Create();
  FAssociations := TList<TPspAssociation>.Create();
end;

procedure TPspMapping.Associate(const PropertyName, By, OrderBy: string; IsList: Boolean);
var
  Index: Int;
  Found: TPspAssociation;
begin
  { l'ultima cosa detta di una proprietà è quella che vale }
  for Index := FAssociations.Count - 1 downto 0 do
    if LowerCase(FAssociations[Index].PropertyName) = LowerCase(PropertyName) then
      FAssociations.Delete(Index);
  Found := TPspAssociation.Create();
  Found.PropertyName := PropertyName;
  Found.By := By;
  Found.OrderBy := OrderBy;
  Found.IsList := IsList;
  Found.Cascade := '';
  Found.Orphans := False;
  FAssociations.Add(Found);
end;

procedure TPspMapping.Cascade(const PropertyName, Mode: string);
var
  Index: Int;
begin
  if (Mode <> 'save') and (Mode <> 'all') then
    raise Exception.Create('cascade «' + Mode + '»: vale «save» oppure «all»');
  for Index := 0 to FAssociations.Count - 1 do
    if LowerCase(FAssociations[Index].PropertyName) = LowerCase(PropertyName) then
    begin
      FAssociations[Index].Cascade := Mode;
      Exit;
    end;
  raise Exception.Create('cascade: «' + PropertyName + '» non è dichiarata con Reference o Children');
end;

procedure TPspMapping.DeleteOrphans(const PropertyName: string);
var
  Index: Int;
begin
  for Index := 0 to FAssociations.Count - 1 do
    if LowerCase(FAssociations[Index].PropertyName) = LowerCase(PropertyName) then
    begin
      FAssociations[Index].Orphans := True;
      Exit;
    end;
  raise Exception.Create('orphans: «' + PropertyName + '» non è dichiarata con Children');
end;

procedure TPspMapping.Reference(const PropertyName, By: string);
begin
  Associate(PropertyName, By, '', False);
end;

procedure TPspMapping.Children(const PropertyName, By: string; const OrderBy: string = '');
begin
  Associate(PropertyName, By, OrderBy, True);
end;

function TPspMapping.Associations: TList<TPspAssociation>;
begin
  Result := FAssociations;
end;

function TPspMapping.IndexOfProperty(const Name: string): Int;
var
  Index: Int;
begin
  Result := -1;
  for Index := 0 to FProperties.Count - 1 do
    if LowerCase(FProperties[Index]) = LowerCase(Name) then
      Result := Index;
end;

procedure TPspMapping.Table(const Name: string);
begin
  FTable := Name;
end;

procedure TPspMapping.Database(const Name: string);
begin
  FDatabase := Name;
end;

procedure TPspMapping.Key(const PropertyName: string);
begin
  FKey := PropertyName;
end;

procedure TPspMapping.Column(const PropertyName: string; const ColumnName: string);
var
  Index: Int;
begin
  Index := IndexOfProperty(PropertyName);
  if Index < 0 then
  begin
    FProperties.Add(PropertyName);
    FColumns.Add(ColumnName);
  end
  else if ColumnName <> '' then
    FColumns[Index] := ColumnName;
  { l'ultima cosa detta di una proprietà è quella che vale }
  for Index := FSkipped.Count - 1 downto 0 do
    if LowerCase(FSkipped[Index]) = LowerCase(PropertyName) then
      FSkipped.Delete(Index);
end;

procedure TPspMapping.Skip(const PropertyName: string);
var
  Index: Int;
begin
  Index := IndexOfProperty(PropertyName);
  if Index >= 0 then
  begin
    FProperties.Delete(Index);
    FColumns.Delete(Index);
  end;
  if not IsSkipped(PropertyName) then
    FSkipped.Add(PropertyName);
end;

procedure TPspMapping.EmptyIsNull(const PropertyName: string);
begin
  if not IsEmptyNull(PropertyName) then
    FEmptyIsNull.Add(PropertyName);
end;

function TPspMapping.IsEmptyNull(const PropertyName: string): Boolean;
var
  Index: Int;
begin
  Result := False;
  for Index := 0 to FEmptyIsNull.Count - 1 do
    if LowerCase(FEmptyIsNull[Index]) = LowerCase(PropertyName) then
      Result := True;
end;

procedure TPspMapping.ReplaceWith(Other: TPspMapping);
var
  Index: Int;
begin
  if Other = nil then
    Exit;
  if Other.FTable <> '' then
    FTable := Other.FTable;
  if Other.FDatabase <> '' then
    FDatabase := Other.FDatabase;
  if Other.FKey <> '' then
    FKey := Other.FKey;
  if Other.FOnlyListed then
    FOnlyListed := True;
  for Index := 0 to Other.FProperties.Count - 1 do
    Column(Other.FProperties[Index], Other.FColumns[Index]);
  for Index := 0 to Other.FSkipped.Count - 1 do
    Skip(Other.FSkipped[Index]);
  for Index := 0 to Other.FEmptyIsNull.Count - 1 do
    EmptyIsNull(Other.FEmptyIsNull[Index]);
  for Index := 0 to Other.FAssociations.Count - 1 do
  begin
    Associate(Other.FAssociations[Index].PropertyName, Other.FAssociations[Index].By, Other.FAssociations[Index].OrderBy,
      Other.FAssociations[Index].IsList);
    FAssociations[FAssociations.Count - 1].Cascade := Other.FAssociations[Index].Cascade;
    FAssociations[FAssociations.Count - 1].Orphans := Other.FAssociations[Index].Orphans;
  end;
end;

function TPspMapping.TableName: string;
begin
  Result := FTable;
end;

function TPspMapping.DatabaseName: string;
begin
  Result := FDatabase;
end;

function TPspMapping.KeyName: string;
begin
  if FKey = '' then
    Result := 'Id'
  else
    Result := FKey;
end;

function TPspMapping.ColumnOf(const PropertyName: string): string;
var
  Index: Int;
begin
  Index := IndexOfProperty(PropertyName);
  if Index < 0 then
    Result := ''
  else
    Result := FColumns[Index];
end;

function TPspMapping.IsSkipped(const PropertyName: string): Boolean;
var
  Index: Int;
begin
  Result := False;
  for Index := 0 to FSkipped.Count - 1 do
    if LowerCase(FSkipped[Index]) = LowerCase(PropertyName) then
      Result := True;
end;

procedure TPspMapping.OnlyListed;
begin
  FOnlyListed := True;
end;

function TPspMapping.IsOnlyListed: Boolean;
begin
  Result := FOnlyListed;
end;

function TPspMapping.IsListed(const PropertyName: string): Boolean;
var
  Index: Int;
begin
  Result := IndexOfProperty(PropertyName) >= 0;
  for Index := 0 to FEmptyIsNull.Count - 1 do
    if LowerCase(FEmptyIsNull[Index]) = LowerCase(PropertyName) then
      Result := True;
end;

function TPspMapping.Named: TList<String>;
var
  Index: Int;
begin
  Result := TList<String>.Create();
  for Index := 0 to FProperties.Count - 1 do
    Result.Add(FProperties[Index]);
  for Index := 0 to FSkipped.Count - 1 do
    Result.Add(FSkipped[Index]);
  for Index := 0 to FEmptyIsNull.Count - 1 do
    Result.Add(FEmptyIsNull[Index]);
end;

end.
