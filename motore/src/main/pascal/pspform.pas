{ Un modulo inviato dal visitatore: i valori dei campi, i controlli, gli errori da rimostrare.
  Stessi membri della versione per Free Pascal (src/pspform.pas).

  Nel controller:
      Modulo := TPspForm(Bean('Modulo'));
      Modulo.Bind(['nome', 'email', 'eta']);            // dai campi della richiesta, senza spazi attorno
      Modulo.Required('nome', 'Scrivi il nome.');
      Modulo.Email('email', 'Indirizzo non valido.');
      if Modulo.Valid() then
        Modulo.CopyTo(Cliente)                          // proprietà published con lo stesso nome
      else
        View('modulo');                                 // la vista rimostra valori ed errori

  Nella vista:  Modulo.Value('nome'), Modulo.Error('nome'), Modulo.ErrorCount

  Registrazione:  PspBeans().Add('Modulo', 'TPspForm');   (il collegamento è in pspstdbeans.pas)
  Un campo ha al più un errore: resta il primo. }
unit pspform;

interface

uses
  SysUtils, StrUtils, Generics.Collections, DateUtils, validator.core, pspscript, pspdate, pspbean, psputil, pspvalid, psprules;

type
  TPspForm = class(TPspBean)
  private
    FNames, FValues, FErrorNames, FErrorTexts, FErrorCodes: TList<String>;
    FLabelNames, FLabelTexts, FCleanNames, FCleanValues: TList<String>;
    function IndexOfField(const Field: string): Int;
    function IndexOfError(const Field: string): Int;
    function GetErrorCount: Int;
  public
    constructor Create; override;
    { I valori: dalla richiesta, uno per uno, dalla sessione (salvati da SaveToSession). }
    procedure Bind(const Fields: array of string);
    procedure SetValue(const Field, Text: string);
    { Vero se il modulo ha già quel campo, anche vuoto. }
    function HasValue(const Field: string): Boolean;
    { Il campo come arriva dalla richiesta. }
    function RequestField(const Field: string): string;
    procedure LoadFromSession(const Fields: array of string; const Prefix: string);
    procedure SaveToSession(const Prefix: string);
    { L'etichetta di un campo, per i testi che la nominano e per l'elenco degli errori. }
    procedure SetLabel(const Field, Text: string);
    { I controlli. Ognuno segna l'errore solo se il campo non ne ha già uno. Quelli sul formato
      lasciano passare il campo vuoto: l'obbligo si chiede con Required. Senza Message il testo è
      quello del motore per quel motivo (pspvalid.pas: PspSetFaultText lo sostituisce). }
    procedure Reject(const Field, Message: string);
    { Il rifiuto col suo codice ('required', 'email.tld'), che ErrorCode restituisce. }
    procedure RejectWith(const Field, Code, Message: string);
    procedure Required(const Field: string; const Message: string = '');
    procedure MaxLength(const Field: string; Maximum: Int; const Message: string = '');
    procedure Email(const Field: string; const Message: string = '');
    procedure Digits(const Field: string; Count: Int; const Message: string = '');
    procedure Letters(const Field: string; Count: Int; const Message: string = '');
    procedure OneOf(const Field: string; const Allowed: array of string; const Message: string = '');
    { Il campo passato a un validatore della libreria validator. Se il valore è giusto, Clean ne dà
      la forma canonica («1.234,50» diventa «1234.50»), che è ciò che CopyTo mette nell'oggetto;
      Value resta ciò che è stato scritto, da rimostrare. }
    procedure Check(const Field: string; Validator: TValidator; const Message: string = '');
    { Lo stesso, col nome del validatore ('email', 'iban', 'date'...: PspValidatorNames). Un nome
      che non c'è solleva un'eccezione. }
    procedure CheckAs(const Field, Kind: string; const Message: string = '');
    { Le regole dichiarate una volta (psprules.pas): mette le etichette e fa i controlli, nell'ordine. }
    procedure Apply(Rules: TPspRuleSet);
    { Le regole della classe di Target (il suo metodo Rules, e ciò che il file del sito sostituisce
      con <rules class="…">). Prende dalla richiesta i campi che le regole nominano e che il modulo
      non ha ancora (solo quelli: ciò che non ha una regola non entra nell'oggetto), fa i controlli
      e, se passano, mette i valori in Target come CopyTo. Vero se il modulo non ha errori. }
    function Validate(Target: TPspBean): Boolean;
    { Lo stesso con le regole che il file del sito dichiara con un nome suo (<rules name="…">),
      senza un oggetto da riempire. Un nome che non c'è solleva un'eccezione. }
    function ValidateAs(const Name: string): Boolean;
    function Valid: Boolean;
    { Mette i valori nelle proprietà published di Target che hanno il nome di un campo (senza
      badare a maiuscole): testi, interi, booleani («1», «on», «true»), date e ore (TDate
      «2026-12-19», TTime «18:05», TDateTime «2026-12-19T18:05»; un campo vuoto è la data zero).
      Un intero scritto male diventa un errore del campo, con NumberMessage; una data scritta
      male o che non esiste, con DateMessage. La classe di Target dev'essere fra quelle
      date al generatore. }
    procedure CopyTo(Target: TPspBean; const NumberMessage: string = 'Scrivi un numero.';
      const DateMessage: string = 'Scrivi una data valida.');
  published
    function Value(const Field: string): string;
    function Error(const Field: string): string;
    { Il codice del rifiuto ('required', 'email.tld'); '' se il campo non ha errori o ne ha uno
      segnato con Reject. }
    function ErrorCode(const Field: string): string;
    { L'etichetta del campo; il suo nome se non ne ha una. }
    function Caption(const Field: string): string;
    { Il valore in forma canonica, se un controllo lo ha convertito; altrimenti il valore. }
    function Clean(const Field: string): string;
    { Gli errori in ordine, da 1: il campo, e la riga «Etichetta: testo» per un elenco in cima al modulo. }
    function ErrorField(Number: Int): string;
    function ErrorLine(Number: Int): string;
    property ErrorCount: Int read GetErrorCount;
  end;

implementation

constructor TPspForm.Create;
begin
  inherited Create();
  FNames := TList<String>.Create();
  FValues := TList<String>.Create();
  FErrorNames := TList<String>.Create();
  FErrorTexts := TList<String>.Create();
  FErrorCodes := TList<String>.Create();
  FLabelNames := TList<String>.Create();
  FLabelTexts := TList<String>.Create();
  FCleanNames := TList<String>.Create();
  FCleanValues := TList<String>.Create();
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

procedure SetIn(Names, Texts: TList<String>; const Field, Text: string);
var
  Position: Int;
begin
  Position := IndexIn(Names, Field);
  if Position >= 0 then
    Texts[Position] := Text
  else
  begin
    Names.Add(Field);
    Texts.Add(Text);
  end;
end;

{ I nomi dei campi non badano a maiuscole, come nella versione per Free Pascal. }
function TPspForm.IndexOfField(const Field: string): Int;
var
  Index: Int;
  Wanted: string;
begin
  Wanted := LowerCase(Field);
  for Index := 0 to FNames.Count - 1 do
    if LowerCase(FNames[Index]) = Wanted then
      Exit(Index);
  Result := -1;
end;

function TPspForm.IndexOfError(const Field: string): Int;
var
  Index: Int;
  Wanted: string;
begin
  Wanted := LowerCase(Field);
  for Index := 0 to FErrorNames.Count - 1 do
    if LowerCase(FErrorNames[Index]) = Wanted then
      Exit(Index);
  Result := -1;
end;

procedure TPspForm.SetValue(const Field, Text: string);
var
  Position: Int;
begin
  Position := IndexOfField(Field);
  if Position >= 0 then
  begin
    FNames.Delete(Position);
    FValues.Delete(Position);
  end;
  FNames.Add(Field);
  FValues.Add(Text);
  { un valore nuovo non ha più la forma canonica di quello di prima }
  Position := IndexIn(FCleanNames, Field);
  if Position >= 0 then
  begin
    FCleanNames.Delete(Position);
    FCleanValues.Delete(Position);
  end;
end;

procedure TPspForm.SetLabel(const Field, Text: string);
begin
  SetIn(FLabelNames, FLabelTexts, Field, Text);
end;

function TPspForm.Caption(const Field: string): string;
var
  Position: Int;
begin
  Position := IndexIn(FLabelNames, Field);
  if Position >= 0 then
    Result := FLabelTexts[Position]
  else
    Result := Field;
end;

function TPspForm.Clean(const Field: string): string;
var
  Position: Int;
begin
  Position := IndexIn(FCleanNames, Field);
  if Position >= 0 then
    Result := FCleanValues[Position]
  else
    Result := Value(Field);
end;

function TPspForm.ErrorCode(const Field: string): string;
var
  Position: Int;
begin
  Position := IndexOfError(Field);
  if Position >= 0 then
    Result := FErrorCodes[Position]
  else
    Result := '';
end;

function TPspForm.ErrorField(Number: Int): string;
begin
  if (Number >= 1) and (Number <= FErrorNames.Count) then
    Result := FErrorNames[Number - 1]
  else
    Result := '';
end;

function TPspForm.ErrorLine(Number: Int): string;
begin
  if (Number >= 1) and (Number <= FErrorNames.Count) then
    Result := Caption(FErrorNames[Number - 1]) + ': ' + FErrorTexts[Number - 1]
  else
    Result := '';
end;

procedure TPspForm.Bind(const Fields: array of string);
var
  Position: Int;
begin
  for Position := 0 to High(Fields) do
    SetValue(Fields[Position], Trim(Form(Fields[Position])));
end;

procedure TPspForm.LoadFromSession(const Fields: array of string; const Prefix: string);
var
  Position: Int;
begin
  for Position := 0 to High(Fields) do
    SetValue(Fields[Position], SessionText(Prefix + Fields[Position]));
end;

procedure TPspForm.SaveToSession(const Prefix: string);
var
  Position: Int;
begin
  for Position := 0 to FNames.Count - 1 do
    SetSession(Prefix + FNames[Position], PspText(FValues[Position]));
end;

function TPspForm.Value(const Field: string): string;
var
  Position: Int;
begin
  Position := IndexOfField(Field);
  if Position >= 0 then
    Result := FValues[Position]
  else
    Result := '';
end;

function TPspForm.Error(const Field: string): string;
var
  Position: Int;
begin
  Position := IndexOfError(Field);
  if Position >= 0 then
    Result := FErrorTexts[Position]
  else
    Result := '';
end;

function TPspForm.GetErrorCount: Int;
begin
  Result := FErrorNames.Count;
end;

function TPspForm.Valid: Boolean;
begin
  Result := FErrorNames.Count = 0;
end;

procedure TPspForm.Reject(const Field, Message: string);
begin
  RejectWith(Field, '', Message);
end;

procedure TPspForm.RejectWith(const Field, Code, Message: string);
begin
  if IndexOfError(Field) < 0 then
  begin
    FErrorNames.Add(Field);
    FErrorTexts.Add(Message);
    FErrorCodes.Add(Code);
  end;
end;

{ Il testo scelto da chi chiama, o quello del motore per quel motivo. }
function RuleMessage(Form: TPspForm; const Field, Fault, Limit, Message: string): string;
begin
  if Message <> '' then
    Result := Message
  else
    Result := PspRuleText(Fault, Form.Caption(Field), Limit);
end;

procedure TPspForm.Required(const Field: string; const Message: string);
begin
  if Value(Field) = '' then
    RejectWith(Field, PspFaultRequired, RuleMessage(Self, Field, PspFaultRequired, '', Message));
end;

procedure TPspForm.Check(const Field: string; Validator: TValidator; const Message: string);
var
  Fault, Converted, Text: string;
begin
  if Validator = nil then
    raise Exception.Create('TPspForm.Check: manca il validatore del campo "' + Field + '"');
  if (Value(Field) = '') or (IndexOfError(Field) >= 0) then
    Exit;
  Fault := Validator.Validate(Value(Field), Converted);
  if Fault = FaultNone then
  begin
    SetIn(FCleanNames, FCleanValues, Field, Converted);
    Exit;
  end;
  Text := Message;
  if Text = '' then
    Text := PspFaultText(Validator, Fault, Caption(Field));
  RejectWith(Field, Validator.Name + '.' + Fault, Text);
end;

procedure TPspForm.CheckAs(const Field, Kind: string; const Message: string);
var
  Validator: TValidator;
begin
  Validator := PspValidatorNamed(Kind);
  if Validator = nil then
    raise Exception.Create('TPspForm.CheckAs: non c''è un controllo di nome "' + Kind + '" (ci sono: '
      + PspValidatorNames() + ')');
  Check(Field, Validator, Message);
end;

{ Quanti caratteri, contati come fa la versione per Free Pascal (unità UTF-16: uno fuori dal
  piano di base vale due). }
function CharacterCount(const Text: string): Int;
var
  Position, Code: Int;
begin
  Result := 0;
  for Position := 0 to Length(Text) - 1 do
  begin
    Code := Text[Position];
    if (Code < 128) or (Code >= 192) then
      Result := Result + 1;
    if Code >= 240 then
      Result := Result + 1;
  end;
end;

procedure TPspForm.Apply(Rules: TPspRuleSet);
var
  Index, Position: Int;
  Rule: TPspRule;
  Fields: TList<String>;
  Found: Boolean;
begin
  if Rules = nil then
    Exit;
  Fields := Rules.Fields();
  for Index := 0 to Fields.Count - 1 do
    if Rules.LabelOf(Fields[Index]) <> '' then
      SetLabel(Fields[Index], Rules.LabelOf(Fields[Index]));
  for Index := 0 to Rules.Rules().Count - 1 do
  begin
    Rule := Rules.Rules()[Index];
    case Rule.Kind of
      prkRequired: Required(Rule.Field, Rule.Message);
      prkMaxLength: MaxLength(Rule.Field, Rule.Limit, Rule.Message);
      prkDigits: Digits(Rule.Field, Rule.Limit, Rule.Message);
      prkLetters: Letters(Rule.Field, Rule.Limit, Rule.Message);
      prkValidator: Check(Rule.Field, Rule.Validator, Rule.Message);
      prkOneOf:
        begin
          { come OneOf: un campo vuoto non è fra i valori ammessi, se non c'è scritto }
          Found := False;
          for Position := 0 to Rule.Allowed.Count - 1 do
            if Value(Rule.Field) = Rule.Allowed[Position] then
              Found := True;
          if not Found then
            RejectWith(Rule.Field, PspFaultOneOf, RuleMessage(Self, Rule.Field, PspFaultOneOf, '', Rule.Message));
        end;
    end;
  end;
end;

{ I campi delle regole che il modulo non ha ancora: dalla richiesta, senza spazi attorno. }
procedure BindMissing(Form: TPspForm; Rules: TPspRuleSet);
var
  Index: Int;
  Fields: TList<String>;
begin
  Fields := Rules.Fields();
  for Index := 0 to Fields.Count - 1 do
    if not Form.HasValue(Fields[Index]) then
      Form.SetValue(Fields[Index], Trim(Form.RequestField(Fields[Index])));
end;

function TPspForm.HasValue(const Field: string): Boolean;
begin
  Result := IndexOfField(Field) >= 0;
end;

function TPspForm.RequestField(const Field: string): string;
begin
  Result := Form(Field);
end;

function TPspForm.Validate(Target: TPspBean): Boolean;
var
  Rules: TPspRuleSet;
begin
  if Target = nil then
    raise Exception.Create('TPspForm.Validate: manca l''oggetto');
  Rules := TPspRuleSet.Create();
  Target.Rules(Rules);
  Rules.ReplaceWith(PspDeclaredRules(Target.ClassName));
  BindMissing(Self, Rules);
  Apply(Rules);
  if Valid() then
    CopyTo(Target);
  Result := Valid();
end;

function TPspForm.ValidateAs(const Name: string): Boolean;
var
  Rules: TPspRuleSet;
begin
  Rules := PspDeclaredRules(Name);
  if Rules = nil then
    raise Exception.Create('TPspForm.ValidateAs: il file del sito non dichiara regole di nome "' + Name + '"');
  BindMissing(Self, Rules);
  Apply(Rules);
  Result := Valid();
end;

procedure TPspForm.MaxLength(const Field: string; Maximum: Int; const Message: string);
begin
  if CharacterCount(Value(Field)) > Maximum then
    RejectWith(Field, PspFaultMaxLength, RuleMessage(Self, Field, PspFaultMaxLength, IntToStr(Maximum), Message));
end;

procedure TPspForm.Email(const Field: string; const Message: string);
begin
  { come prima: gli spazi attorno non si perdonano (Bind li ha già tolti) }
  if (Value(Field) <> '') and (Value(Field) <> ValidatorTrim(Value(Field))) then
    RejectWith(Field, 'email.format', RuleMessage(Self, Field, 'email.format', '', Message))
  else
    CheckAs(Field, 'email', Message);
end;

procedure TPspForm.Digits(const Field: string; Count: Int; const Message: string);
var
  Text: string;
begin
  Text := Value(Field);
  if Text = '' then
    Exit;
  if (Length(Text) <> Count) or not PspOnlyChars(Text, '0123456789') then
    RejectWith(Field, PspFaultDigits, RuleMessage(Self, Field, PspFaultDigits, IntToStr(Count), Message));
end;

procedure TPspForm.Letters(const Field: string; Count: Int; const Message: string);
var
  Text: string;
begin
  Text := Value(Field);
  if Text = '' then
    Exit;
  if (Length(Text) <> Count) or not PspOnlyChars(Text, 'abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ') then
    RejectWith(Field, PspFaultLetters, RuleMessage(Self, Field, PspFaultLetters, IntToStr(Count), Message));
end;

procedure TPspForm.OneOf(const Field: string; const Allowed: array of string; const Message: string);
var
  Position: Int;
begin
  for Position := 0 to High(Allowed) do
    if Value(Field) = Allowed[Position] then
      Exit;
  RejectWith(Field, PspFaultOneOf, RuleMessage(Self, Field, PspFaultOneOf, '', Message));
end;

procedure TPspForm.CopyTo(Target: TPspBean; const NumberMessage: string; const DateMessage: string);
var
  Position: Int;
  Number: Int64;
  Day: TDate;
  Clock: TTime;
  Whole: TDateTime;
  Found: TPspBeanProperty;
  Field, Text, Lower: string;
begin
  for Position := 0 to FNames.Count - 1 do
  begin
    Field := FNames[Position];
    { ciò che un controllo ha convertito: «25/12/2026» è già «2026-12-25» }
    Text := Clean(Field);
    Found := PspBeanProperty(Target, Field);
    if (Found = nil) or not Found.Writable then
      Continue;
    if Found.Kind = propText then
      PspBeanSet(Target, Field, PspText(Text))
    else if Found.Kind = propInteger then
    begin
      Number := 0;
      if Text = '' then
        PspBeanSet(Target, Field, PspInteger(0))
      else if (Length(Text) <= 10) and PspParseInteger(Text, Number) and (Number >= -2147483648) and (Number <= 2147483647) then
        PspBeanSet(Target, Field, PspInteger(Number))
      else
        Reject(Field, NumberMessage);
    end
    else if Found.Kind = propBoolean then
    begin
      Lower := LowerCase(Text);
      PspBeanSet(Target, Field, PspBoolean((Text = '1') or (Lower = 'on') or (Lower = 'true')));
    end
    { le date di Blaise: un campo vuoto è la data zero, una data che non esiste è un errore del campo }
    else if Found.Kind = propDate then
    begin
      if PspParseDateText(Text, Day) or (Text = '') then
        PspBeanSet(Target, Field, PspFromDate(Day))
      else
        Reject(Field, DateMessage);
    end
    else if Found.Kind = propTime then
    begin
      if PspParseTimeText(Text, Clock) or (Text = '') then
        PspBeanSet(Target, Field, PspFromTime(Clock))
      else
        Reject(Field, DateMessage);
    end
    else if Found.Kind = propDateTime then
    begin
      if PspParseDateTimeText(Text, Whole) or (Text = '') then
        PspBeanSet(Target, Field, PspFromDateTime(Whole))
      else
        Reject(Field, DateMessage);
    end;
  end;
end;

end.
