unit pspform;

{ Un modulo inviato dal visitatore: i valori dei campi, i controlli, gli errori da rimostrare.

  Nel controller:
      Modulo := TPspForm(Bean('Modulo'));
      Modulo.Bind(['nome', 'email', 'eta']);            // dai campi della richiesta, senza spazi attorno
      Modulo.Required('nome', 'Scrivi il nome.');
      Modulo.Email('email', 'Indirizzo non valido.');
      if Modulo.Valid then
        Modulo.CopyTo(Cliente)                          // proprietà published con lo stesso nome
      else
        View('modulo');                                 // la vista rimostra valori ed errori

  Nella vista:  Modulo.Value('nome'), Modulo.Error('nome'), Modulo.ErrorCount

  Registrazione:  PspBeans.Add('Modulo', TPspForm, TypeInfo(IPspForm));
  Un campo ha al più un errore: resta il primo. }

{$mode objfpc}{$H+}

interface

uses
  SysUtils, Classes, TypInfo, Variants, pspbean;

type
  {$M+}
  IPspForm = interface
    ['{6B5C1D0E-7A0B-4E0C-9C11-1F3D2A4B5C01}']
    function Value(const Field: string): string;
    function Error(const Field: string): string;
  end;
  {$M-}

  TPspForm = class(TPspBean, IPspForm)
  private
    FValues, FErrors: TStringList;
    function GetErrorCount: Integer;
  public
    constructor Create; override;
    destructor Destroy; override;
    { I valori: dalla richiesta, uno per uno, dalla sessione (salvati da SaveToSession). }
    procedure Bind(const Fields: array of string);
    procedure SetValue(const Field, AValue: string);
    procedure LoadFromSession(const Fields: array of string; const Prefix: string);
    procedure SaveToSession(const Prefix: string);
    { I controlli. Ognuno segna l'errore solo se il campo non ne ha già uno. Quelli sul formato
      lasciano passare il campo vuoto: l'obbligo si chiede con Required. }
    procedure Reject(const Field, Message: string);
    procedure Required(const Field, Message: string);
    procedure MaxLength(const Field: string; Maximum: Integer; const Message: string);
    procedure Email(const Field, Message: string);
    procedure Digits(const Field: string; Count: Integer; const Message: string);
    procedure Letters(const Field: string; Count: Integer; const Message: string);
    procedure OneOf(const Field: string; const Allowed: array of string; const Message: string);
    function Valid: Boolean;
    { Mette i valori nelle proprietà published di Target che hanno il nome di un campo (senza
      badare a maiuscole): testi, interi, booleani («1», «on», «true»). Un intero scritto male
      diventa un errore del campo, con NumberMessage. }
    procedure CopyTo(Target: TObject; const NumberMessage: string = 'Scrivi un numero.');
  published
    function Value(const Field: string): string;
    function Error(const Field: string): string;
    property ErrorCount: Integer read GetErrorCount;
  end;

implementation

uses
  pspmail;

constructor TPspForm.Create;
begin
  inherited;
  FValues := TStringList.Create;
  FErrors := TStringList.Create;
end;

destructor TPspForm.Destroy;
begin
  FValues.Free;
  FErrors.Free;
  inherited;
end;

procedure TPspForm.SetValue(const Field, AValue: string);
var
  Position: Integer;
begin
  { non Values[]: un valore vuoto toglierebbe la voce }
  Position := FValues.IndexOfName(Field);
  if Position >= 0 then
    FValues.Delete(Position);
  FValues.Add(Field + '=' + AValue);
end;

procedure TPspForm.Bind(const Fields: array of string);
var
  Position: Integer;
begin
  for Position := 0 to High(Fields) do
    SetValue(Fields[Position], Trim(Form(Fields[Position])));
end;

procedure TPspForm.LoadFromSession(const Fields: array of string; const Prefix: string);
var
  Position: Integer;
begin
  for Position := 0 to High(Fields) do
    SetValue(Fields[Position], VarToStr(GetSession(Prefix + Fields[Position])));
end;

procedure TPspForm.SaveToSession(const Prefix: string);
var
  Position: Integer;
begin
  for Position := 0 to FValues.Count - 1 do
    SetSession(Prefix + FValues.Names[Position], FValues.ValueFromIndex[Position]);
end;

function TPspForm.Value(const Field: string): string;
var
  Position: Integer;
begin
  Position := FValues.IndexOfName(Field);
  if Position >= 0 then
    Result := FValues.ValueFromIndex[Position]
  else
    Result := '';
end;

function TPspForm.Error(const Field: string): string;
begin
  Result := FErrors.Values[Field];
end;

function TPspForm.GetErrorCount: Integer;
begin
  Result := FErrors.Count;
end;

function TPspForm.Valid: Boolean;
begin
  Result := FErrors.Count = 0;
end;

procedure TPspForm.Reject(const Field, Message: string);
begin
  if FErrors.IndexOfName(Field) < 0 then
    FErrors.Add(Field + '=' + Message);
end;

procedure TPspForm.Required(const Field, Message: string);
begin
  if Value(Field) = '' then
    Reject(Field, Message);
end;

procedure TPspForm.MaxLength(const Field: string; Maximum: Integer; const Message: string);
begin
  if Length(UTF8Decode(Value(Field))) > Maximum then
    Reject(Field, Message);
end;

procedure TPspForm.Email(const Field, Message: string);
begin
  if (Value(Field) <> '') and not PspIsEmail(Value(Field)) then
    Reject(Field, Message);
end;

procedure TPspForm.Digits(const Field: string; Count: Integer; const Message: string);
var
  Text: string;
  Position: Integer;
begin
  Text := Value(Field);
  if Text = '' then
    Exit;
  if Length(Text) <> Count then
    Reject(Field, Message);
  for Position := 1 to Length(Text) do
    if not (Text[Position] in ['0'..'9']) then
      Reject(Field, Message);
end;

procedure TPspForm.Letters(const Field: string; Count: Integer; const Message: string);
var
  Text: string;
  Position: Integer;
begin
  Text := Value(Field);
  if Text = '' then
    Exit;
  if Length(Text) <> Count then
    Reject(Field, Message);
  for Position := 1 to Length(Text) do
    if not (Text[Position] in ['A'..'Z', 'a'..'z']) then
      Reject(Field, Message);
end;

procedure TPspForm.OneOf(const Field: string; const Allowed: array of string; const Message: string);
var
  Position: Integer;
begin
  for Position := 0 to High(Allowed) do
    if Value(Field) = Allowed[Position] then
      Exit;
  Reject(Field, Message);
end;

procedure TPspForm.CopyTo(Target: TObject; const NumberMessage: string);
var
  Position, Number: Integer;
  Info: PPropInfo;
  Field, Text: string;
begin
  for Position := 0 to FValues.Count - 1 do
  begin
    Field := FValues.Names[Position];
    Text := FValues.ValueFromIndex[Position];
    Info := GetPropInfo(Target, Field);
    if (Info = nil) or (Info^.SetProc = nil) then
      Continue;
    case Info^.PropType^.Kind of
      tkSString, tkLString, tkAString:
        SetStrProp(Target, Info, Text);
      tkInteger, tkInt64:
        if Text = '' then
          SetOrdProp(Target, Info, 0)
        else if (Length(Text) <= 10) and TryStrToInt(Text, Number) then
          SetOrdProp(Target, Info, Number)
        else
          Reject(Field, NumberMessage);
      tkBool:
        SetOrdProp(Target, Info, Ord((Text = '1') or SameText(Text, 'on') or SameText(Text, 'true')));
    end;
  end;
end;

end.
