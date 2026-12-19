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
  SysUtils, StrUtils, Generics.Collections, DateUtils, pspscript, pspdate, pspbean, psputil;

type
  TPspForm = class(TPspBean)
  private
    FNames, FValues, FErrorNames, FErrorTexts: TList<String>;
    function IndexOfField(const Field: string): Int;
    function IndexOfError(const Field: string): Int;
    function GetErrorCount: Int;
  public
    constructor Create; override;
    { I valori: dalla richiesta, uno per uno, dalla sessione (salvati da SaveToSession). }
    procedure Bind(const Fields: array of string);
    procedure SetValue(const Field, Text: string);
    procedure LoadFromSession(const Fields: array of string; const Prefix: string);
    procedure SaveToSession(const Prefix: string);
    { I controlli. Ognuno segna l'errore solo se il campo non ne ha già uno. Quelli sul formato
      lasciano passare il campo vuoto: l'obbligo si chiede con Required. }
    procedure Reject(const Field, Message: string);
    procedure Required(const Field, Message: string);
    procedure MaxLength(const Field: string; Maximum: Int; const Message: string);
    procedure Email(const Field, Message: string);
    procedure Digits(const Field: string; Count: Int; const Message: string);
    procedure Letters(const Field: string; Count: Int; const Message: string);
    procedure OneOf(const Field: string; const Allowed: array of string; const Message: string);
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
  if IndexOfError(Field) < 0 then
  begin
    FErrorNames.Add(Field);
    FErrorTexts.Add(Message);
  end;
end;

procedure TPspForm.Required(const Field, Message: string);
begin
  if Value(Field) = '' then
    Reject(Field, Message);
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

procedure TPspForm.MaxLength(const Field: string; Maximum: Int; const Message: string);
begin
  if CharacterCount(Value(Field)) > Maximum then
    Reject(Field, Message);
end;

procedure TPspForm.Email(const Field, Message: string);
begin
  if (Value(Field) <> '') and not PspIsEmail(Value(Field)) then
    Reject(Field, Message);
end;

procedure TPspForm.Digits(const Field: string; Count: Int; const Message: string);
var
  Text: string;
begin
  Text := Value(Field);
  if Text = '' then
    Exit;
  if (Length(Text) <> Count) or not PspOnlyChars(Text, '0123456789') then
    Reject(Field, Message);
end;

procedure TPspForm.Letters(const Field: string; Count: Int; const Message: string);
var
  Text: string;
begin
  Text := Value(Field);
  if Text = '' then
    Exit;
  if (Length(Text) <> Count) or not PspOnlyChars(Text, 'abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ') then
    Reject(Field, Message);
end;

procedure TPspForm.OneOf(const Field: string; const Allowed: array of string; const Message: string);
var
  Position: Int;
begin
  for Position := 0 to High(Allowed) do
    if Value(Field) = Allowed[Position] then
      Exit;
  Reject(Field, Message);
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
    Text := FValues[Position];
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
