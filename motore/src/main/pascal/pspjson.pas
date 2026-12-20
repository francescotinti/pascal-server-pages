{ JSON per le risposte dei controller.

      Json(PspJsonOf(Carrello));                                   // le proprietà published
      Risposta := TPspJsonObject.Create();
      Risposta.AddInteger('pezzi', 3);
      Risposta.AddText('avviso', 'Ne restano 2');
      Json(Risposta.Text());

  Nella versione per Free Pascal si compone con le classi di fpjson; qui, che fpjson non c'è, con
  queste due. Il testo prodotto è lo stesso (niente spazi, stessi caratteri protetti), tranne i
  numeri reali: là 1.2500000000000000E+001, qui 12.5. Chi legge JSON li intende uguali. }
unit pspjson;

interface

uses
  SysUtils, StrUtils, Generics.Collections, DateUtils, pspscript, pspdate, pspbean;

type
  TPspJsonArray = class;

  TPspJsonObject = class
  private
    FParts: TList<String>;
  public
    constructor Create;
    procedure AddText(const Name, Value: string);
    procedure AddInteger(const Name: string; Value: Int64);
    procedure AddFloat(const Name: string; Value: Float64);
    procedure AddBoolean(const Name: string; Value: Boolean);
    procedure AddNull(const Name: string);
    procedure AddObject(const Name: string; Value: TPspJsonObject);
    procedure AddArray(const Name: string; Value: TPspJsonArray);
    { un valore già scritto in JSON (per esempio da PspJsonOf) }
    procedure AddJson(const Name, Json: string);
    { un oggetto del sito, con PspJsonOf (nil: null) }
    procedure AddBean(const Name: string; Value: TPspBean);
    function Text: string;
  end;

  TPspJsonArray = class
  private
    FParts: TList<String>;
  public
    constructor Create;
    procedure AddText(const Value: string);
    procedure AddInteger(Value: Int64);
    procedure AddFloat(Value: Float64);
    procedure AddBoolean(Value: Boolean);
    procedure AddNull;
    procedure AddObject(Value: TPspJsonObject);
    procedure AddArray(Value: TPspJsonArray);
    procedure AddJson(const Json: string);
    procedure AddBean(Value: TPspBean);
    function Text: string;
  end;

{ Un testo fra virgolette, coi caratteri protetti come vuole JSON. }
function PspJsonString(const Text: string): string;
function PspJsonNumber(Value: Float64): string;
{ Un oggetto JSON con le proprietà published dell'oggetto, in ordine alfabetico come
  nella versione per Free Pascal; 'null' se l'oggetto è nil. La sua classe dev'essere fra quelle
  date al generatore. }
{ Le proprietà published di un oggetto: prima i valori, in ordine alfabetico, poi le proprietà che
  sono oggetti (un oggetto JSON, o null) e liste (TList<TClasse>: una lista JSON), anch'esse
  scritte così, fino a PspJsonMaxDepth livelli. }
function PspJsonOf(Source: TPspBean): string;
{ Una pagina di un elenco, sempre con la stessa forma:
  "items": [...], "page": 2, "pageSize": 20, "total": 95, "pages": 5 }
function PspJsonPage(Items: TPspJsonArray; Page, PageSize, Total: Int64): string;

const
  PspJsonMaxDepth = 16;

implementation

function PspJsonString(const Text: string): string;
const
  HexDigits = '0123456789ABCDEF';
var
  Builder: TStringBuilder;
  Position, Code: Int;
begin
  Builder := TStringBuilder.Create();
  Builder.AppendByte(34);
  for Position := 0 to Length(Text) - 1 do
  begin
    Code := Text[Position];
    if Code = 34 then
      Builder.Append('\"')
    else if Code = 92 then
      Builder.Append('\\')
    else if Code = 8 then
      Builder.Append('\b')
    else if Code = 9 then
      Builder.Append('\t')
    else if Code = 10 then
      Builder.Append('\n')
    else if Code = 12 then
      Builder.Append('\f')
    else if Code = 13 then
      Builder.Append('\r')
    else if Code < 32 then
    begin
      Builder.Append('\u00');
      Builder.AppendByte(HexDigits[Code div 16]);
      Builder.AppendByte(HexDigits[Code mod 16]);
    end
    else
      Builder.AppendByte(UInt8(Code));
  end;
  Builder.AppendByte(34);
  Result := Builder.ToString();
end;

function PspJsonNumber(Value: Float64): string;
begin
  Result := PspFloatText(Value);
end;

function Joined(Parts: TList<String>; const Open, Close: string): string;
var
  Builder: TStringBuilder;
  Index: Int;
begin
  Builder := TStringBuilder.Create();
  Builder.Append(Open);
  for Index := 0 to Parts.Count - 1 do
  begin
    if Index > 0 then
      Builder.AppendByte(44);
    Builder.Append(Parts[Index]);
  end;
  Builder.Append(Close);
  Result := Builder.ToString();
end;

function BooleanText(Value: Boolean): string;
begin
  if Value then
    Result := 'true'
  else
    Result := 'false';
end;

constructor TPspJsonObject.Create;
begin
  FParts := TList<String>.Create();
end;

procedure TPspJsonObject.AddJson(const Name, Json: string);
begin
  FParts.Add(PspJsonString(Name) + ':' + Json);
end;

procedure TPspJsonObject.AddText(const Name, Value: string);
begin
  AddJson(Name, PspJsonString(Value));
end;

procedure TPspJsonObject.AddInteger(const Name: string; Value: Int64);
begin
  AddJson(Name, IntToStr(Value));
end;

procedure TPspJsonObject.AddFloat(const Name: string; Value: Float64);
begin
  AddJson(Name, PspJsonNumber(Value));
end;

procedure TPspJsonObject.AddBoolean(const Name: string; Value: Boolean);
begin
  AddJson(Name, BooleanText(Value));
end;

procedure TPspJsonObject.AddNull(const Name: string);
begin
  AddJson(Name, 'null');
end;

procedure TPspJsonObject.AddObject(const Name: string; Value: TPspJsonObject);
begin
  if Value = nil then
    AddNull(Name)
  else
    AddJson(Name, Value.Text());
end;

procedure TPspJsonObject.AddArray(const Name: string; Value: TPspJsonArray);
begin
  if Value = nil then
    AddNull(Name)
  else
    AddJson(Name, Value.Text());
end;

function TPspJsonObject.Text: string;
begin
  Result := Joined(FParts, '{', '}');
end;

constructor TPspJsonArray.Create;
begin
  FParts := TList<String>.Create();
end;

procedure TPspJsonArray.AddJson(const Json: string);
begin
  FParts.Add(Json);
end;

procedure TPspJsonArray.AddText(const Value: string);
begin
  FParts.Add(PspJsonString(Value));
end;

procedure TPspJsonArray.AddInteger(Value: Int64);
begin
  FParts.Add(IntToStr(Value));
end;

procedure TPspJsonArray.AddFloat(Value: Float64);
begin
  FParts.Add(PspJsonNumber(Value));
end;

procedure TPspJsonArray.AddBoolean(Value: Boolean);
begin
  FParts.Add(BooleanText(Value));
end;

procedure TPspJsonArray.AddNull;
begin
  FParts.Add('null');
end;

procedure TPspJsonArray.AddObject(Value: TPspJsonObject);
begin
  if Value = nil then
    AddNull()
  else
    FParts.Add(Value.Text());
end;

procedure TPspJsonArray.AddArray(Value: TPspJsonArray);
begin
  if Value = nil then
    AddNull()
  else
    FParts.Add(Value.Text());
end;

function TPspJsonArray.Text: string;
begin
  Result := Joined(FParts, '[', ']');
end;

function JsonOfDepth(Source: TPspBean; Depth: Int): string;
var
  Properties, Sorted: TList<TPspBeanProperty>;
  Nested: TList<TPspNestedProperty>;
  Items: TPspJsonArray;
  Index, Place, Position: Int;
  Value: TPspValue;
  Answer: TPspJsonObject;
begin
  if Source = nil then
    Exit('null');
  if Depth > PspJsonMaxDepth then
    raise Exception.Create('PspJsonOf: oggetti annidati oltre ' + IntToStr(PspJsonMaxDepth) + ' livelli (un oggetto che contiene se stesso?)');
  Properties := PspBeanProperties(Source);
  { in ordine alfabetico, senza badare a maiuscole }
  Sorted := TList<TPspBeanProperty>.Create();
  for Index := 0 to Properties.Count - 1 do
  begin
    Place := 0;
    while (Place < Sorted.Count) and (Sorted[Place].LowerName <= Properties[Index].LowerName) do
      Place := Place + 1;
    Sorted.Insert(Place, Properties[Index]);
  end;
  Answer := TPspJsonObject.Create();
  for Index := 0 to Sorted.Count - 1 do
  begin
    Value := PspBeanGet(Source, Sorted[Index].Name);
    case Sorted[Index].Kind of
      propText: Answer.AddText(Sorted[Index].Name, Value.Text);
      propInteger: Answer.AddInteger(Sorted[Index].Name, Value.IntValue);
      propBoolean: Answer.AddBoolean(Sorted[Index].Name, Value.IntValue <> 0);
      propFloat: Answer.AddFloat(Sorted[Index].Name, Value.FloatValue);
      { le date come testo ISO 8601 }
      propDate: Answer.AddText(Sorted[Index].Name, PspToDate(Value, 'PspJsonOf').ToString());
      propTime: Answer.AddText(Sorted[Index].Name, PspToTime(Value, 'PspJsonOf').ToString());
      propDateTime: Answer.AddText(Sorted[Index].Name, PspToDateTime(Value, 'PspJsonOf').ToString());
      propInstant: Answer.AddText(Sorted[Index].Name, PspToInstant(Value, 'PspJsonOf').ToString());
    end;
  end;
  Nested := PspBeanNested(Source);
  for Index := 0 to Nested.Count - 1 do
    if Nested[Index].IsList then
    begin
      Items := TPspJsonArray.Create();
      for Position := 0 to PspBeanItemCount(Source, Nested[Index]) - 1 do
        Items.AddJson(JsonOfDepth(PspBeanItem(Source, Nested[Index], Position), Depth + 1));
      Answer.AddArray(Nested[Index].Name, Items);
    end
    else
      Answer.AddJson(Nested[Index].Name, JsonOfDepth(PspBeanChild(Source, Nested[Index]), Depth + 1));
  Result := Answer.Text();
end;

function PspJsonOf(Source: TPspBean): string;
begin
  Result := JsonOfDepth(Source, 1);
end;

procedure TPspJsonObject.AddBean(const Name: string; Value: TPspBean);
begin
  AddJson(Name, PspJsonOf(Value));
end;

procedure TPspJsonArray.AddBean(Value: TPspBean);
begin
  AddJson(PspJsonOf(Value));
end;

function PspJsonPage(Items: TPspJsonArray; Page, PageSize, Total: Int64): string;
var
  Answer: TPspJsonObject;
  Pages: Int64;
begin
  Pages := 0;
  if PageSize > 0 then
    Pages := (Total + PageSize - 1) div PageSize;
  Answer := TPspJsonObject.Create();
  Answer.AddArray('items', Items);
  Answer.AddInteger('page', Page);
  Answer.AddInteger('pageSize', PageSize);
  Answer.AddInteger('total', Total);
  Answer.AddInteger('pages', Pages);
  Result := Answer.Text();
end;

end.
