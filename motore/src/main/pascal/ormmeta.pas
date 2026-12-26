{ Ciò che il nucleo dell'ORM (ormcore) chiede a chi lo ospita, e nient'altro: è il confine della
  futura libreria. Tre cose.

  - I valori (TOrmValue) e i tipi delle proprietà (TOrmKind).
  - Il descrittore di una classe (TOrmClass): quali proprietà ha, come si leggono e si scrivono,
    come si crea un oggetto, quali oggetti e liste contiene. Blaise non ha riflessione: lo
    realizza chi sa descrivere le classi (qui il motore, coi dati del generatore: psporm).
  - La porta verso la base di dati (TOrmDatabase): un'istruzione alla volta, parametri per nome,
    lettura della riga corrente (qui la sessione dei dati di una richiesta: psporm).

  Senza dipendenze dal motore delle pagine. }
unit ormmeta;

interface

uses
  SysUtils, Generics.Collections, DateUtils, pspmapping;

type
  TOrmKind = (okText, okInteger, okBoolean, okFloat, okDate, okTime, okDateTime, okInstant, okOther);

  { Il valore di una proprietà: vale il campo del suo Kind (un Boolean sta in IntValue, 0 o 1). }
  TOrmValue = record
    Kind: TOrmKind;
    IntValue: Int64;
    FloatValue: Float64;
    Text: string;
    Date: TDate;
    Time: TTime;
    DateTime: TDateTime;
    Instant: TInstant;
  end;

  TOrmClass = class;

  { Una proprietà di un tipo semplice. }
  TOrmProperty = class
  public
    Name, LowerName: string;
    Kind: TOrmKind;
    Writable: Boolean;
    { conservata ma non mostrata da chi ospita (qui: sezione public) }
    Hidden: Boolean;
    Owner: TOrmClass;
  end;

  { Una proprietà che è un altro oggetto, o una lista di oggetti. }
  TOrmNested = class
  public
    Name, LowerName, TypeName: string;
    IsList, Writable, Hidden: Boolean;
  end;

  { Il descrittore di una classe. I nomi passati a Child, SetChild, ItemCount, Item, AddItem sono
    in minuscolo. }
  TOrmClass = class
  public
    Properties: TList<TOrmProperty>;
    Nested: TList<TOrmNested>;
    function TypeName: string; virtual; abstract;
    function NewObject: TObject; virtual; abstract;
    { Ciò che la classe stessa dichiara di come sta in una tabella (il suo metodo Mapping). }
    procedure Declare(Entity: TObject; Into: TPspMapping); virtual; abstract;
    function Load(Entity: TObject; Found: TOrmProperty): TOrmValue; virtual; abstract;
    procedure Store(Entity: TObject; Found: TOrmProperty; const Value: TOrmValue); virtual; abstract;
    function Child(Entity: TObject; const Name: string): TObject; virtual; abstract;
    procedure SetChild(Entity: TObject; const Name: string; Value: TObject); virtual; abstract;
    function ItemCount(Entity: TObject; const Name: string): Int; virtual; abstract;
    function Item(Entity: TObject; const Name: string; Index: Int): TObject; virtual; abstract;
    procedure AddItem(Entity: TObject; const Name: string; Value: TObject); virtual; abstract;
    { nil se non c'è; senza badare a maiuscole }
    function PropertyNamed(const Name: string): TOrmProperty;
  end;

  { Chi conosce le classi: per nome (senza badare a maiuscole). }
  TOrmRegistry = class
  public
    function Find(const TypeName: string): TOrmClass; virtual; abstract;
  end;

  TOrmDialect = (odSqlite, odPostgres, odMysql);

  { La porta verso la base: un'istruzione principale alla volta (Prepare la sostituisce), i
    parametri per nome, la riga corrente. Database è il nome di una base fra quelle di chi ospita. }
  TOrmDatabase = class
  public
    procedure Prepare(const Database, Sql: string); virtual; abstract;
    procedure ParamInteger(const Name: string; Value: Int64); virtual; abstract;
    procedure ParamFloat(const Name: string; Value: Float64); virtual; abstract;
    procedure ParamBoolean(const Name: string; Value: Boolean); virtual; abstract;
    procedure ParamText(const Name, Value: string); virtual; abstract;
    procedure ParamNull(const Name: string); virtual; abstract;
    procedure ParamDate(const Name: string; const Value: TDate); virtual; abstract;
    procedure ParamTime(const Name: string; const Value: TTime); virtual; abstract;
    procedure ParamDateTime(const Name: string; const Value: TDateTime); virtual; abstract;
    procedure ParamInstant(const Name: string; const Value: TInstant); virtual; abstract;
    { Esegue un'istruzione che non legge righe: quante ne ha toccate. }
    function Execute: Int; virtual; abstract;
    { Vero se non c'è una riga corrente (la prima chiamata esegue l'istruzione). }
    function EOF: Boolean; virtual; abstract;
    procedure Next; virtual; abstract;
    function FieldInt(const Column: string): Int64; virtual; abstract;
    { La colonna della riga corrente come valore di quel tipo. Falso se è NULL. }
    function Read(const Column: string; Kind: TOrmKind; out Value: TOrmValue): Boolean; virtual; abstract;
    function LastId(const Database: string): Int64; virtual; abstract;
    function InTransaction(const Database: string): Boolean; virtual; abstract;
    function Dialect(const Database: string): TOrmDialect; virtual; abstract;
    { Se E viene dalla base ne solleva un'altra, nella forma che chi ospita dà agli errori dei
      dati; altrimenti non fa nulla, e chi chiama rilancia. }
    procedure Translate(E: Exception); virtual; abstract;
    { Solleva l'errore «la riga non c'è», nella forma di chi ospita. }
    procedure NotFound(const Text: string); virtual; abstract;
    { Ciò che il nucleo tiene per la durata di questa sessione dei dati (la sessione delle
      entità): nil finché non lo attacca. }
    function Attached: TObject; virtual; abstract;
    procedure Attach(Value: TObject); virtual; abstract;
  end;

function OrmInteger(Number: Int64): TOrmValue;
function OrmFloat(Number: Float64): TOrmValue;
function OrmBoolean(Flag: Boolean): TOrmValue;
function OrmText(const Text: string): TOrmValue;
function OrmDate(const Value: TDate): TOrmValue;
function OrmTime(const Value: TTime): TOrmValue;
function OrmDateTime(const Value: TDateTime): TOrmValue;
function OrmInstant(const Value: TInstant): TOrmValue;

{ Chi conosce le classi: lo dice una volta chi ospita. }
procedure OrmUseRegistry(Registry: TOrmRegistry);
{ nil se nessuno la descrive. }
function OrmClassNamed(const TypeName: string): TOrmClass;
function OrmLoad(Entity: TObject; Found: TOrmProperty): TOrmValue;
procedure OrmStore(Entity: TObject; Found: TOrmProperty; const Value: TOrmValue);

implementation

var
  GRegistry: TOrmRegistry;

function TOrmClass.PropertyNamed(const Name: string): TOrmProperty;
var
  Index: Int;
  Lower: string;
begin
  Result := nil;
  Lower := LowerCase(Name);
  for Index := 0 to Properties.Count - 1 do
    if Properties[Index].LowerName = Lower then
      Exit(Properties[Index]);
end;

function Plain(Kind: TOrmKind): TOrmValue;
begin
  Result.Kind := Kind;
  Result.IntValue := 0;
  Result.FloatValue := 0.0;
  Result.Text := '';
end;

function OrmInteger(Number: Int64): TOrmValue;
begin
  Result := Plain(okInteger);
  Result.IntValue := Number;
end;

function OrmFloat(Number: Float64): TOrmValue;
begin
  Result := Plain(okFloat);
  Result.FloatValue := Number;
end;

function OrmBoolean(Flag: Boolean): TOrmValue;
begin
  Result := Plain(okBoolean);
  if Flag then
    Result.IntValue := 1;
end;

function OrmText(const Text: string): TOrmValue;
begin
  Result := Plain(okText);
  Result.Text := Text;
end;

function OrmDate(const Value: TDate): TOrmValue;
begin
  Result := Plain(okDate);
  Result.Date := Value;
end;

function OrmTime(const Value: TTime): TOrmValue;
begin
  Result := Plain(okTime);
  Result.Time := Value;
end;

function OrmDateTime(const Value: TDateTime): TOrmValue;
begin
  Result := Plain(okDateTime);
  Result.DateTime := Value;
end;

function OrmInstant(const Value: TInstant): TOrmValue;
begin
  Result := Plain(okInstant);
  Result.Instant := Value;
end;

procedure OrmUseRegistry(Registry: TOrmRegistry);
begin
  GRegistry := Registry;
end;

function OrmClassNamed(const TypeName: string): TOrmClass;
begin
  Result := nil;
  if GRegistry <> nil then
    Result := GRegistry.Find(TypeName);
end;

function OrmLoad(Entity: TObject; Found: TOrmProperty): TOrmValue;
begin
  Result := Found.Owner.Load(Entity, Found);
end;

procedure OrmStore(Entity: TObject; Found: TOrmProperty; const Value: TOrmValue);
begin
  Found.Owner.Store(Entity, Found, Value);
end;

end.
