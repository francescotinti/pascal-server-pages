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
    FOptionFields, FOptionValues, FOptionTexts: TList<String>;
    { le regole viste finora, per chi disegna i campi; e se si sta solo descrivendo, senza controllare }
    FKnown: TPspRuleSet;
    FDescribing: Boolean;
    function RulesFor(Target: TPspBean): TPspRuleSet;
    function Block(const Field, Classes, Control: string; LabelFirst: Boolean): string;
    function Attributes(const Field: string): string;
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
    { Per mostrare un modulo non ancora inviato: fa conoscere le regole (etichette, obbligo,
      lunghezze, tipi) senza controllare nulla. Prepare con le regole della classe di Target,
      PrepareAs con quelle di nome Name, Describe con un elenco. }
    procedure Describe(Rules: TPspRuleSet);
    procedure Prepare(Target: TPspBean);
    procedure PrepareAs(const Name: string);
    { Una voce dell'elenco a scelta di un campo (Select): il valore inviato e il testo mostrato. }
    procedure AddOption(const Field, OptionValue, Text: string);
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
    { Vero se al campo è stata data un'etichetta (SetLabel, le regole). }
    function HasLabel(const Field: string): Boolean;
    { Il valore in forma canonica, se un controllo lo ha convertito; altrimenti il valore. }
    function Clean(const Field: string): string;
    { Gli errori in ordine, da 1: il campo, e la riga «Etichetta: testo» per un elenco in cima al modulo. }
    function ErrorField(Number: Int): string;
    function ErrorLine(Number: Int): string;
    { Il blocco di un campo, già in HTML e da scrivere com'è: etichetta, casella col valore da
      rimostrare, errore. Obbligo, lunghezza massima e tipo della casella vengono dalle regole.
      Input sceglie il tipo dal controllo del campo (email, url, tel, date...); InputAs lo dice
      ('password', 'search'...). Select elenca le voci date con AddOption o, se non ce ne sono, i
      valori ammessi dalla regola. ErrorBox è l'elenco degli errori in cima al modulo ('' se non
      ce ne sono). Hidden è un campo nascosto col suo valore. }
    function Input(const Field: string): string;
    function InputAs(const Field, InputType: string): string;
    function TextArea(const Field: string; RowCount: Int): string;
    function Select(const Field: string): string;
    function Checkbox(const Field: string): string;
    function Hidden(const Field: string): string;
    function ErrorBox: string;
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
  FOptionFields := TList<String>.Create();
  FOptionValues := TList<String>.Create();
  FOptionTexts := TList<String>.Create();
  FKnown := TPspRuleSet.Create();
  FDescribing := False;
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

function TPspForm.HasLabel(const Field: string): Boolean;
begin
  Result := IndexIn(FLabelNames, Field) >= 0;
end;

function TPspForm.ErrorLine(Number: Int): string;
var
  Start: string;
begin
  Result := '';
  if (Number < 1) or (Number > FErrorNames.Count) then
    Exit;
  Result := FErrorTexts[Number - 1];
  { i testi del motore cominciano già con l'etichetta: non la si ripete }
  Start := Caption(FErrorNames[Number - 1]) + ': ';
  if Copy(Result, 0, Length(Start)) <> Start then
    Result := Start + Result;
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
    Result := PspRuleText(Fault, Form.Caption(Field), Limit, Form.HasLabel(Field));
end;

procedure TPspForm.Required(const Field: string; const Message: string);
begin
  FKnown.Required(Field, Message);
  if FDescribing then
    Exit;
  if Value(Field) = '' then
    RejectWith(Field, PspFaultRequired, RuleMessage(Self, Field, PspFaultRequired, '', Message));
end;

procedure TPspForm.Check(const Field: string; Validator: TValidator; const Message: string);
var
  Fault, Converted, Text: string;
begin
  if Validator = nil then
    raise Exception.Create('TPspForm.Check: manca il validatore del campo "' + Field + '"');
  FKnown.Check(Field, Validator, Message);
  if FDescribing then
    Exit;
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
    Text := PspFaultText(Validator, Fault, Caption(Field), HasLabel(Field));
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
  Joined: string;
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
          Joined := '';
          for Position := 0 to Rule.Allowed.Count - 1 do
          begin
            if Position > 0 then
              Joined := Joined + '|';
            Joined := Joined + Rule.Allowed[Position];
          end;
          FKnown.OneOf(Rule.Field, Joined, Rule.Message);
          if FDescribing then
            Continue;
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
  Rules := RulesFor(Target);
  BindMissing(Self, Rules);
  Apply(Rules);
  if Valid() then
    CopyTo(Target);
  Result := Valid();
end;

function TPspForm.RulesFor(Target: TPspBean): TPspRuleSet;
begin
  if Target = nil then
    raise Exception.Create('TPspForm: manca l''oggetto di cui prendere le regole');
  Result := TPspRuleSet.Create();
  Target.Rules(Result);
  Result.ReplaceWith(PspDeclaredRules(Target.ClassName));
end;

procedure TPspForm.Describe(Rules: TPspRuleSet);
begin
  FDescribing := True;
  try
    Apply(Rules);
  except
    on Problem: Exception do
    begin
      FDescribing := False;
      raise Exception.Create(Problem.Message);
    end;
  end;
  FDescribing := False;
end;

procedure TPspForm.Prepare(Target: TPspBean);
begin
  Describe(RulesFor(Target));
end;

procedure TPspForm.PrepareAs(const Name: string);
var
  Rules: TPspRuleSet;
begin
  Rules := PspDeclaredRules(Name);
  if Rules = nil then
    raise Exception.Create('TPspForm.PrepareAs: il file del sito non dichiara regole di nome "' + Name + '"');
  Describe(Rules);
end;

procedure TPspForm.AddOption(const Field, OptionValue, Text: string);
begin
  FOptionFields.Add(LowerCase(Field));
  FOptionValues.Add(OptionValue);
  FOptionTexts.Add(Text);
end;

function Escape(const Text: string): string;
var
  Position, Code: Int;
begin
  Result := '';
  for Position := 0 to Length(Text) - 1 do
  begin
    Code := Text[Position];
    if Code = 38 then
      Result := Result + '&amp;'
    else if Code = 60 then
      Result := Result + '&lt;'
    else if Code = 62 then
      Result := Result + '&gt;'
    else if Code = 34 then
      Result := Result + '&quot;'
    else if Code = 39 then
      Result := Result + '&#39;'
    else
      Result := Result + Copy(Text, Position, 1);
  end;
end;

{ Il tipo della casella per il controllo del campo; ExtraAttributes ciò che aiuta la tastiera di un
  telefono. Date e ore hanno la casella del browser solo se il sito le scrive come lei le manda. }
function InputTypeOf(const Kind: string; out ExtraAttributes: string): string;
begin
  ExtraAttributes := '';
  Result := 'text';
  case Kind of
    'email': Result := 'email';
    'url': Result := 'url';
    'phone': Result := 'tel';
    'integer', 'itpostcode': ExtraAttributes := ' inputmode="numeric"';
    'decimal', 'percent', 'currency': ExtraAttributes := ' inputmode="decimal"';
    'date':
      if PspDatePattern() = 'yyyy-MM-dd' then
        Result := 'date';
    'time':
      if (PspTimePattern() = 'H:mm') or (PspTimePattern() = 'HH:mm') then
        Result := 'time';
    'datetime':
      if (PspDateTimePattern() = 'yyyy-MM-ddTH:mm') or (PspDateTimePattern() = 'yyyy-MM-ddTHH:mm') then
        Result := 'datetime-local';
  end;
end;

{ id e name, sempre per primi: subito dopo viene il valore (name="x" value="y", come lo cerca chi
  legge un modulo con uno script). }
function Identity(const Field: string): string;
begin
  Result := ' id="' + Escape(Field) + '" name="' + Escape(Field) + '"';
end;

{ Ciò che le regole e l'errore aggiungono in coda: required, aria-invalid, aria-describedby. }
function TPspForm.Attributes(const Field: string): string;
begin
  Result := '';
  if FKnown.IsRequired(Field) then
    Result := Result + ' required';
  if Error(Field) <> '' then
    Result := Result + ' aria-invalid="true" aria-describedby="' + Escape(Field) + '-error"';
end;

function TPspForm.Block(const Field, Classes, Control: string; LabelFirst: Boolean): string;
var
  Caption_, Start: string;
begin
  Start := 'field';
  if Classes <> '' then
    Start := Start + ' ' + Classes;
  if FKnown.IsRequired(Field) then
    Start := Start + ' field-required';
  if Error(Field) <> '' then
    Start := Start + ' field-error';
  Caption_ := '<label for="' + Escape(Field) + '">' + Escape(Caption(Field)) + '</label>';
  Result := '<div class="' + Start + '">';
  if LabelFirst then
    Result := Result + Caption_ + Control
  else
    Result := Result + Control + Caption_;
  if Error(Field) <> '' then
    Result := Result + '<p class="field-message" id="' + Escape(Field) + '-error">' + Escape(Error(Field)) + '</p>';
  Result := Result + '</div>';
end;

function TPspForm.InputAs(const Field, InputType: string): string;
var
  Control: string;
begin
  Control := '<input type="' + Escape(InputType) + '"' + Identity(Field);
  { una parola d'ordine non si rimanda indietro }
  if LowerCase(InputType) <> 'password' then
    Control := Control + ' value="' + Escape(Value(Field)) + '"';
  if FKnown.MaxLengthOf(Field) > 0 then
    Control := Control + ' maxlength="' + IntToStr(FKnown.MaxLengthOf(Field)) + '"';
  Result := Block(Field, '', Control + Attributes(Field) + '>', True);
end;

function TPspForm.Input(const Field: string): string;
var
  Control, Extra, Kind: string;
begin
  Kind := InputTypeOf(FKnown.KindOf(Field), Extra);
  Control := '<input type="' + Kind + '"' + Identity(Field) + ' value="' + Escape(Value(Field)) + '"';
  if FKnown.MaxLengthOf(Field) > 0 then
    Control := Control + ' maxlength="' + IntToStr(FKnown.MaxLengthOf(Field)) + '"';
  Result := Block(Field, '', Control + Attributes(Field) + Extra + '>', True);
end;

function TPspForm.TextArea(const Field: string; RowCount: Int): string;
var
  Control: string;
begin
  Control := '<textarea' + Identity(Field);
  if RowCount > 0 then
    Control := Control + ' rows="' + IntToStr(RowCount) + '"';
  if FKnown.MaxLengthOf(Field) > 0 then
    Control := Control + ' maxlength="' + IntToStr(FKnown.MaxLengthOf(Field)) + '"';
  Result := Block(Field, '', Control + Attributes(Field) + '>' + Escape(Value(Field)) + '</textarea>', True);
end;

function TPspForm.Select(const Field: string): string;
var
  Control, Lower, Current: string;
  Index: Int;
  HasEmpty, Any: Boolean;
  Values, Texts: TList<String>;
  Rule: TPspRule;
begin
  Lower := LowerCase(Field);
  Values := TList<String>.Create();
  Texts := TList<String>.Create();
  for Index := 0 to FOptionFields.Count - 1 do
    if FOptionFields[Index] = Lower then
    begin
      Values.Add(FOptionValues[Index]);
      Texts.Add(FOptionTexts[Index]);
    end;
  { senza voci date dal controller: i valori ammessi dalla regola, che fanno anche da testo }
  if Values.Count = 0 then
    for Index := 0 to FKnown.Rules().Count - 1 do
    begin
      Rule := FKnown.Rules()[Index];
      if (Rule.Kind = prkOneOf) and (LowerCase(Rule.Field) = Lower) and (Values.Count = 0) then
      begin
        Values.AddRange(Rule.Allowed);
        Texts.AddRange(Rule.Allowed);
      end;
    end;
  HasEmpty := False;
  for Index := 0 to Values.Count - 1 do
    if Values[Index] = '' then
      HasEmpty := True;
  Current := Value(Field);
  Control := '<select' + Identity(Field) + Attributes(Field) + '>';
  { la voce vuota in cima, se nessuno ne ha data una: così «non ho scelto» si può dire }
  if not HasEmpty then
    Control := Control + '<option value=""></option>';
  Any := False;
  for Index := 0 to Values.Count - 1 do
  begin
    Control := Control + '<option value="' + Escape(Values[Index]) + '"';
    if (Values[Index] = Current) and not Any and ((Current <> '') or HasEmpty) then
    begin
      Control := Control + ' selected';
      Any := True;
    end;
    Control := Control + '>' + Escape(Texts[Index]) + '</option>';
  end;
  Result := Block(Field, '', Control + '</select>', True);
end;

function TPspForm.Checkbox(const Field: string): string;
var
  Control, Lower: string;
begin
  Lower := LowerCase(Value(Field));
  Control := '<input type="checkbox"' + Identity(Field) + ' value="on"';
  if (Lower = '1') or (Lower = 'on') or (Lower = 'true') then
    Control := Control + ' checked';
  Result := Block(Field, 'field-check', Control + Attributes(Field) + '>', False);
end;

function TPspForm.Hidden(const Field: string): string;
begin
  Result := '<input type="hidden" name="' + Escape(Field) + '" value="' + Escape(Value(Field)) + '">';
end;

function TPspForm.ErrorBox: string;
var
  Index: Int;
begin
  Result := '';
  if FErrorNames.Count = 0 then
    Exit;
  Result := '<div class="form-errors" role="alert"><ul>';
  for Index := 0 to FErrorNames.Count - 1 do
    Result := Result + '<li><a href="#' + Escape(FErrorNames[Index]) + '">' + Escape(ErrorLine(Index + 1)) + '</a></li>';
  Result := Result + '</ul></div>';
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
  if Maximum >= 1 then
    FKnown.MaxLength(Field, Maximum, Message);
  if FDescribing then
    Exit;
  if CharacterCount(Value(Field)) > Maximum then
    RejectWith(Field, PspFaultMaxLength, RuleMessage(Self, Field, PspFaultMaxLength, IntToStr(Maximum), Message));
end;

procedure TPspForm.Email(const Field: string; const Message: string);
begin
  if FDescribing then
  begin
    CheckAs(Field, 'email', Message);
    Exit;
  end;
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
  if Count >= 1 then
    FKnown.Digits(Field, Count, Message);
  if FDescribing then
    Exit;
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
  if Count >= 1 then
    FKnown.Letters(Field, Count, Message);
  if FDescribing then
    Exit;
  Text := Value(Field);
  if Text = '' then
    Exit;
  if (Length(Text) <> Count) or not PspOnlyChars(Text, 'abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ') then
    RejectWith(Field, PspFaultLetters, RuleMessage(Self, Field, PspFaultLetters, IntToStr(Count), Message));
end;

procedure TPspForm.OneOf(const Field: string; const Allowed: array of string; const Message: string);
var
  Position: Int;
  Joined: string;
begin
  Joined := '';
  for Position := 0 to High(Allowed) do
  begin
    if Position > 0 then
      Joined := Joined + '|';
    Joined := Joined + Allowed[Position];
  end;
  if Joined <> '' then
    FKnown.OneOf(Field, Joined, Message);
  if FDescribing then
    Exit;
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
