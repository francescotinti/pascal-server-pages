{ Le funzioni di utilità delle pagine che non sono date né numeri reali: FormatNumber,
  FormatMoney, UrlSlug, OnlyChars, IsDigits, IsEmail, RandomNumber. Stesse regole e stessi
  messaggi della versione per Free Pascal (src/pspengine.pas, src/pspmail.pas). }
unit psputil;

interface

uses
  SysUtils, StrUtils, Generics.Collections, pspnumber, psppassword;

{ FormatNumber(1234.5, 2, ',', '.') = '1.234,50'. I separatori li sceglie la pagina. }
function PspFormatNumber(Number: Float64; Decimals: Int64; const DecimalSep, ThousandSep: string): string;
{ Un importo in centesimi: FormatMoney(123450, ',', '.') = '1.234,50'. Solo aritmetica intera. }
function PspFormatMoney(Cents: Int64; const DecimalSep, ThousandSep: string): string;
{ Da un nome a un pezzo di indirizzo: minuscole, lettere accentate ridotte alla lettera base, il
  resto un trattino (mai due di fila, né in testa o in coda), al più 80 caratteri. Può dare ''. }
function PspUrlSlug(const Text: string): string;
{ Vero se Text non è vuoto ed è fatto solo di byte presenti in Allowed. }
function PspOnlyChars(const Text, Allowed: string): Boolean;
function PspIsDigits(const Text: string): Boolean;
{ La forma di un indirizzo email: non dice se la casella esiste. }
function PspIsEmail(const Text: string): Boolean;
{ Un intero fra 0 e Max - 1, tutti con la stessa probabilità, dal generatore del sistema. }
function PspRandomNumber(Max: Int64): Int64;

implementation

const
  Letters = 'abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ';
  Digits = '0123456789';
  { U+00C0..U+00FF: la lettera base di ogni carattere («-» = si salta, come × e ÷) }
  Latin1 = 'a a a a a a ae c e e e e i i i i d n o o o o o - o u u u u y th ss '
    + 'a a a a a a ae c e e e e i i i i d n o o o o o - o u u u u y th y';
  { U+0100..U+017F: una lettera per carattere }
  LatinA = 'aaaaaaccccccccddddeeeeeeeeeegggggggghhhhiiiiiiiiiiiijjkkklllllll'
    + 'lllnnnnnnnnnoooooooorrrrrrssssssssttttttuuuuuuuuuuuuwwyyyzzzzzzs';
  MaxSlugLength = 80;

{ Il separatore delle migliaia ogni tre cifre, da destra. }
function Grouped(const IntegerDigits, ThousandSep: string): string;
var
  Builder: TStringBuilder;
  Position, Count: Int;
begin
  if ThousandSep = '' then
    Exit(IntegerDigits);
  Count := Length(IntegerDigits);
  Builder := TStringBuilder.Create();
  for Position := 0 to Count - 1 do
  begin
    if (Position > 0) and ((Count - Position) mod 3 = 0) then
      Builder.Append(ThousandSep);
    Builder.AppendByte(IntegerDigits[Position]);
  end;
  Result := Builder.ToString();
end;

function PspFormatNumber(Number: Float64; Decimals: Int64; const DecimalSep, ThousandSep: string): string;
var
  Fixed, IntegerPart, Fraction: string;
  Dot, Position: Int;
  Negative, NotZero: Boolean;
begin
  if (Decimals < 0) or (Decimals > 10) then
    raise Exception.Create('FormatNumber: decimali fra 0 e 10');
  if (Length(DecimalSep) > 4) or (Length(ThousandSep) > 4) then
    raise Exception.Create('FormatNumber: separatore troppo lungo');
  Fixed := PspFixedText(Number, Int(Decimals));
  Negative := (Fixed <> '') and (Fixed[0] = 45);
  if Negative then
    Fixed := Copy(Fixed, 1, Length(Fixed) - 1);
  Dot := Pos('.', Fixed);
  if Dot >= 0 then
  begin
    IntegerPart := Copy(Fixed, 0, Dot);
    Fraction := Copy(Fixed, Dot + 1, Length(Fixed) - Dot - 1);
  end
  else
  begin
    IntegerPart := Fixed;
    Fraction := '';
  end;
  Result := Grouped(IntegerPart, ThousandSep);
  if Fraction <> '' then
    Result := Result + DecimalSep + Fraction;
  { «-0,00» non si scrive }
  NotZero := False;
  for Position := 0 to Length(Fixed) - 1 do
    if (Fixed[Position] >= 49) and (Fixed[Position] <= 57) then
      NotZero := True;
  if Negative and NotZero then
    Result := '-' + Result;
end;

function PspFormatMoney(Cents: Int64; const DecimalSep, ThousandSep: string): string;
var
  Amount: Int64;
  Fraction: string;
begin
  if (Length(DecimalSep) > 4) or (Length(ThousandSep) > 4) then
    raise Exception.Create('FormatMoney: separatore troppo lungo');
  Amount := Cents;
  if Amount < 0 then
    Amount := -Amount;
  Fraction := IntToStr(Amount mod 100);
  if Length(Fraction) < 2 then
    Fraction := '0' + Fraction;
  Result := Grouped(IntToStr(Amount div 100), ThousandSep) + DecimalSep + Fraction;
  if Cents < 0 then
    Result := '-' + Result;
end;

function PspUrlSlug(const Text: string): string;
var
  Builder: TStringBuilder;
  Bases: TList<String>;
  Position, Code, Point, Written: Int;
  Piece: string;
  Dash: Boolean;
begin
  Builder := TStringBuilder.Create();
  Bases := nil;
  Written := 0;
  Dash := False;
  Position := 0;
  while (Position < Length(Text)) and (Written < MaxSlugLength) do
  begin
    Piece := '';
    Code := Text[Position];
    if ((Code >= 97) and (Code <= 122)) or ((Code >= 48) and (Code <= 57)) then
      Piece := Chr(Code)
    else if (Code >= 65) and (Code <= 90) then
      Piece := Chr(Code + 32)
    else if (Code >= 195) and (Code <= 197) then
    begin
      { due byte: U+00C0..U+017F }
      if (Position < Length(Text) - 1) and ((Text[Position + 1] and 192) = 128) then
      begin
        Point := ((Code and 31) * 64) + (Text[Position + 1] and 63);
        if (Point >= 192) and (Point <= 255) then
        begin
          if Bases = nil then
            Bases := SplitChar(Latin1, 32);
          Piece := Bases[Point - 192];
          if Piece = '-' then
            Piece := '';
        end
        else if (Point >= 256) and (Point - 256 < Length(LatinA)) then
          Piece := Chr(LatinA[Point - 256]);
        Inc(Position);
      end;
    end;
    if Piece <> '' then
    begin
      if Dash and (Written > 0) then
      begin
        Builder.AppendByte(45);
        Inc(Written);
      end;
      Dash := False;
      Builder.Append(Piece);
      Written := Written + Length(Piece);
    end
    else
      Dash := True;
    Inc(Position);
  end;
  Result := Builder.ToString();
  if Length(Result) > MaxSlugLength then
    Result := Copy(Result, 0, MaxSlugLength);
  while (Result <> '') and (Result[Length(Result) - 1] = 45) do
    Result := Copy(Result, 0, Length(Result) - 1);
end;

function PspOnlyChars(const Text, Allowed: string): Boolean;
var
  Position: Int;
begin
  Result := Text <> '';
  for Position := 0 to Length(Text) - 1 do
    if Pos(Chr(Text[Position]), Allowed) < 0 then
      Exit(False);
end;

function PspIsDigits(const Text: string): Boolean;
begin
  Result := PspOnlyChars(Text, Digits);
end;

function PspIsEmail(const Text: string): Boolean;
var
  At, Position, Start: Int;
  Local, Domain, Part: string;
begin
  Result := False;
  At := Pos('@', Text);
  if (At < 1) or (Length(Text) > 254) then
    Exit;
  Local := Copy(Text, 0, At);
  Domain := Copy(Text, At + 1, Length(Text) - At - 1);
  if (Length(Local) > 64) or not PspOnlyChars(Local, Letters + Digits + '._%+-') then
    Exit;
  if (Local[0] = 46) or (Local[Length(Local) - 1] = 46) or (Pos('..', Local) >= 0) then
    Exit;
  if (Domain = '') or (Pos('.', Domain) < 0) then
    Exit;
  Domain := Domain + '.';
  Start := 0;
  Part := '';
  for Position := 0 to Length(Domain) - 1 do
    if Domain[Position] = 46 then
    begin
      Part := Copy(Domain, Start, Position - Start);
      if (Part = '') or (Length(Part) > 63) or not PspOnlyChars(Part, Letters + Digits + '-')
        or (Part[0] = 45) or (Part[Length(Part) - 1] = 45) then
        Exit;
      Start := Position + 1;
    end;
  { l'ultima etichetta: almeno due lettere }
  Result := (Length(Part) >= 2) and PspOnlyChars(Part, Letters);
end;

function PspRandomNumber(Max: Int64): Int64;
var
  Token: string;
  Value, Limit: Int64;
  Position, Code: Int;
begin
  if Max < 1 then
    raise Exception.Create('RandomNumber: il massimo dev''essere almeno 1');
  { si scartano i valori dell'ultima fetta incompleta, che renderebbero più probabili i primi }
  Limit := (4294967295 div Max) * Max;
  repeat
    Token := PspRandomToken();
    Value := 0;
    for Position := 0 to 7 do
    begin
      Code := Token[Position];
      if Code >= 97 then
        Value := Value * 16 + (Code - 87)
      else
        Value := Value * 16 + (Code - 48);
    end;
  until Value < Limit;
  Result := Value mod Max;
end;

end.
