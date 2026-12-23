(* Le regole dei campi di un modulo, dichiarate una volta: nella classe (il metodo Rules di un
   TPspBean) oppure nel file del sito (<rules>), che si cambia senza ricompilare.

   Un TPspRuleSet è l'elenco: per ogni campo l'etichetta e i controlli, nell'ordine in cui vanno
   fatti. Lo applica TPspForm (Apply, Validate). I campi che un elenco nomina sono anche i soli che
   Validate prende dalla richiesta: ciò che non ha una regola non entra nell'oggetto.

   Le regole del file del sito stanno in un registro per nome, scritto all'avvio e poi solo letto. *)
unit psprules;

interface

uses
  SysUtils, Generics.Collections, validator.core, validator.regex, pspvalid;

type
  TPspRuleKind = (prkRequired, prkMaxLength, prkDigits, prkLetters, prkOneOf, prkValidator);

  TPspRule = class
  public
    Field, Message: string;
    Kind: TPspRuleKind;
    Limit: Int;
    Allowed: TList<String>;
    Validator: TValidator;
  end;

  TPspRuleSet = class
  private
    FRules: TList<TPspRule>;
    FFields, FLabelNames, FLabelTexts: TList<String>;
    function NewRule(const Field: string; Kind: TPspRuleKind; const Message: string): TPspRule;
    procedure Know(const Field: string);
  public
    constructor Create;
    { Un campo senza controlli, che Validate prende comunque dalla richiesta. }
    procedure Accept(const Field: string);
    procedure SetLabel(const Field, Text: string);
    { Gli stessi nomi e lo stesso senso delle regole di TPspForm. Senza Message il testo è quello
      del motore per quel motivo. }
    procedure Required(const Field: string; const Message: string = '');
    procedure MaxLength(const Field: string; Maximum: Int; const Message: string = '');
    procedure Digits(const Field: string; Count: Int; const Message: string = '');
    procedure Letters(const Field: string; Count: Int; const Message: string = '');
    { I valori ammessi divisi da una barra: 'S|M|L'. }
    procedure OneOf(const Field, Values: string; const Message: string = '');
    procedure Check(const Field: string; Validator: TValidator; const Message: string = '');
    { Col nome del validatore ('email', 'iban', 'date'...); un nome che non c'è solleva un'eccezione. }
    procedure CheckAs(const Field, Kind: string; const Message: string = '');
    { Un numero o una data fra due limiti, scritti nella forma del valore ('18', '99.99',
      '2026-01-01'; '' se da quel lato non c'è limite). Kind: integer, decimal, percent, currency,
      date, time, datetime. }
    procedure Range(const Field, Kind, Minimum, Maximum: string; const Message: string = '');
    { Il campo deve avere la forma di un'espressione regolare. }
    procedure Pattern(const Field, Expression: string; const Message: string = '');
    { Toglie controlli ed etichetta di un campo (il campo resta fra quelli accettati). }
    procedure Forget(const Field: string);
    { Le regole di Other prendono il posto di quelle che qui hanno gli stessi campi; gli altri
      campi restano come sono. }
    procedure ReplaceWith(Other: TPspRuleSet);
    { Per chi applica e per chi disegna il campo. }
    function Fields: TList<String>;
    function Rules: TList<TPspRule>;
    function HasField(const Field: string): Boolean;
    { '' se il campo non ha un'etichetta. }
    function LabelOf(const Field: string): string;
    function IsRequired(const Field: string): Boolean;
    { 0 se il campo non ha un massimo. }
    function MaxLengthOf(const Field: string): Int;
    { Il nome del validatore del campo ('email', 'date'...); '' se non ne ha. }
    function KindOf(const Field: string): string;
  end;

{ Le regole dichiarate nel file del sito per un nome (il nome di una classe, 'TCliente', o uno
  libero, 'checkout'), senza badare a maiuscole. PspDeclareRules le crea (o le rifà da capo);
  PspDeclaredRules dà nil se non ci sono. Si dichiara prima di avviare il server. }
function PspDeclareRules(const Name: string): TPspRuleSet;
function PspDeclaredRules(const Name: string): TPspRuleSet;
procedure PspResetRules;

implementation

var
  GDeclared: TDictionary<String, TPspRuleSet>;

constructor TPspRuleSet.Create;
begin
  inherited Create();
  FRules := TList<TPspRule>.Create();
  FFields := TList<String>.Create();
  FLabelNames := TList<String>.Create();
  FLabelTexts := TList<String>.Create();
end;

function IndexIn(Names: TList<String>; const Field: string): Int;
var
  Index: Int;
  Wanted: string;
begin
  Wanted := LowerCase(Field);
  for Index := 0 to Names.Count - 1 do
    if LowerCase(Names[Index]) = Wanted then
      Exit(Index);
  Result := -1;
end;

procedure TPspRuleSet.Know(const Field: string);
begin
  if Field = '' then
    raise Exception.Create('regole: manca il nome del campo');
  if IndexIn(FFields, Field) < 0 then
    FFields.Add(Field);
end;

function TPspRuleSet.NewRule(const Field: string; Kind: TPspRuleKind; const Message: string): TPspRule;
begin
  Know(Field);
  Result := TPspRule.Create();
  Result.Field := Field;
  Result.Kind := Kind;
  Result.Message := Message;
  FRules.Add(Result);
end;

procedure TPspRuleSet.Accept(const Field: string);
begin
  Know(Field);
end;

procedure TPspRuleSet.SetLabel(const Field, Text: string);
var
  Position: Int;
begin
  Know(Field);
  Position := IndexIn(FLabelNames, Field);
  if Position >= 0 then
    FLabelTexts[Position] := Text
  else
  begin
    FLabelNames.Add(Field);
    FLabelTexts.Add(Text);
  end;
end;

procedure TPspRuleSet.Required(const Field: string; const Message: string);
begin
  NewRule(Field, prkRequired, Message);
end;

procedure TPspRuleSet.MaxLength(const Field: string; Maximum: Int; const Message: string);
begin
  if Maximum < 1 then
    raise Exception.Create('regole: la lunghezza massima di "' + Field + '" è almeno 1');
  NewRule(Field, prkMaxLength, Message).Limit := Maximum;
end;

procedure TPspRuleSet.Digits(const Field: string; Count: Int; const Message: string);
begin
  if Count < 1 then
    raise Exception.Create('regole: le cifre di "' + Field + '" sono almeno 1');
  NewRule(Field, prkDigits, Message).Limit := Count;
end;

procedure TPspRuleSet.Letters(const Field: string; Count: Int; const Message: string);
begin
  if Count < 1 then
    raise Exception.Create('regole: le lettere di "' + Field + '" sono almeno 1');
  NewRule(Field, prkLetters, Message).Limit := Count;
end;

procedure TPspRuleSet.OneOf(const Field, Values: string; const Message: string);
begin
  if Values = '' then
    raise Exception.Create('regole: mancano i valori ammessi di "' + Field + '"');
  NewRule(Field, prkOneOf, Message).Allowed := ValidatorSplit(Values, 124);
end;

procedure TPspRuleSet.Check(const Field: string; Validator: TValidator; const Message: string);
begin
  if Validator = nil then
    raise Exception.Create('regole: manca il validatore di "' + Field + '"');
  NewRule(Field, prkValidator, Message).Validator := Validator;
end;

procedure TPspRuleSet.CheckAs(const Field, Kind: string; const Message: string);
var
  Validator: TValidator;
begin
  Validator := PspValidatorNamed(Kind);
  if Validator = nil then
    raise Exception.Create('regole: non c''è un controllo di nome "' + Kind + '" (ci sono: ' + PspValidatorNames() + ')');
  Check(Field, Validator, Message);
end;

procedure TPspRuleSet.Range(const Field, Kind, Minimum, Maximum: string; const Message: string);
begin
  Check(Field, PspLimitedValidator(Kind, Minimum, Maximum), Message);
end;

procedure TPspRuleSet.Pattern(const Field, Expression: string; const Message: string);
var
  Validator: TValidator;
begin
  Validator := nil;
  try
    Validator := TRegexValidator.Create('pattern', Expression, True, RegexStepLimit);
  except
    on Problem: Exception do
      raise Exception.Create('regole: l''espressione di "' + Field + '" non è valida: ' + Problem.Message);
  end;
  Check(Field, Validator, Message);
end;

procedure TPspRuleSet.Forget(const Field: string);
var
  Index, Position: Int;
  Wanted: string;
begin
  Wanted := LowerCase(Field);
  for Index := FRules.Count - 1 downto 0 do
    if LowerCase(FRules[Index].Field) = Wanted then
      FRules.Delete(Index);
  Position := IndexIn(FLabelNames, Field);
  if Position >= 0 then
  begin
    FLabelNames.Delete(Position);
    FLabelTexts.Delete(Position);
  end;
end;

procedure TPspRuleSet.ReplaceWith(Other: TPspRuleSet);
var
  Merged: TList<TPspRule>;
  Placed: TList<String>;
  Index, Position: Int;
  Field: string;

  procedure Place(const Wanted: string);
  var
    Each: Int;
  begin
    Placed.Add(Wanted);
    for Each := 0 to Other.FRules.Count - 1 do
      if LowerCase(Other.FRules[Each].Field) = LowerCase(Wanted) then
        Merged.Add(Other.FRules[Each]);
  end;

begin
  if Other = nil then
    Exit;
  { le regole nuove di un campo stanno dove stavano le vecchie: l'ordine degli errori non cambia.
    Sono oggetti che nessuno cambia dopo l'avvio: si possono tenere in due elenchi }
  Merged := TList<TPspRule>.Create();
  Placed := TList<String>.Create();
  for Index := 0 to FRules.Count - 1 do
    if not Other.HasField(FRules[Index].Field) then
      Merged.Add(FRules[Index])
    else if IndexIn(Placed, FRules[Index].Field) < 0 then
      Place(FRules[Index].Field);
  for Index := 0 to Other.FFields.Count - 1 do
  begin
    Field := Other.FFields[Index];
    if IndexIn(Placed, Field) < 0 then
      Place(Field);
    Know(Field);
    Position := IndexIn(FLabelNames, Field);
    if Position >= 0 then
    begin
      FLabelNames.Delete(Position);
      FLabelTexts.Delete(Position);
    end;
    if Other.LabelOf(Field) <> '' then
      SetLabel(Field, Other.LabelOf(Field));
  end;
  FRules := Merged;
end;

function TPspRuleSet.Fields: TList<String>;
begin
  Result := FFields;
end;

function TPspRuleSet.Rules: TList<TPspRule>;
begin
  Result := FRules;
end;

function TPspRuleSet.HasField(const Field: string): Boolean;
begin
  Result := IndexIn(FFields, Field) >= 0;
end;

function TPspRuleSet.LabelOf(const Field: string): string;
var
  Position: Int;
begin
  Position := IndexIn(FLabelNames, Field);
  if Position >= 0 then
    Result := FLabelTexts[Position]
  else
    Result := '';
end;

function TPspRuleSet.IsRequired(const Field: string): Boolean;
var
  Index: Int;
  Wanted: string;
begin
  Wanted := LowerCase(Field);
  for Index := 0 to FRules.Count - 1 do
    if (FRules[Index].Kind = prkRequired) and (LowerCase(FRules[Index].Field) = Wanted) then
      Exit(True);
  Result := False;
end;

function TPspRuleSet.MaxLengthOf(const Field: string): Int;
var
  Index: Int;
  Wanted: string;
  Rule: TPspRule;
begin
  Result := 0;
  Wanted := LowerCase(Field);
  for Index := 0 to FRules.Count - 1 do
  begin
    Rule := FRules[Index];
    if (LowerCase(Rule.Field) = Wanted) and ((Rule.Kind = prkMaxLength) or (Rule.Kind = prkDigits) or (Rule.Kind = prkLetters))
      and ((Result = 0) or (Rule.Limit < Result)) then
      Result := Rule.Limit;
  end;
end;

function TPspRuleSet.KindOf(const Field: string): string;
var
  Index: Int;
  Wanted: string;
begin
  Wanted := LowerCase(Field);
  for Index := 0 to FRules.Count - 1 do
    if (FRules[Index].Kind = prkValidator) and (LowerCase(FRules[Index].Field) = Wanted) then
      Exit(FRules[Index].Validator.Name);
  Result := '';
end;

function PspDeclareRules(const Name: string): TPspRuleSet;
var
  Key: string;
begin
  Key := LowerCase(Name);
  if Key = '' then
    raise Exception.Create('regole: manca il nome');
  Result := TPspRuleSet.Create();
  if GDeclared.ContainsKey(Key) then
    GDeclared[Key] := Result
  else
    GDeclared.Add(Key, Result);
end;

function PspDeclaredRules(const Name: string): TPspRuleSet;
var
  Key: string;
begin
  Key := LowerCase(Name);
  if GDeclared.ContainsKey(Key) then
    Result := GDeclared[Key]
  else
    Result := nil;
end;

procedure PspResetRules;
begin
  GDeclared := TDictionary<String, TPspRuleSet>.Create();
end;

initialization
  GDeclared := TDictionary<String, TPspRuleSet>.Create();

end.
