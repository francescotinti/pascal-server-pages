{ I numeri reali scritti come li scrive Free Pascal: FloatToStr, Str(x:0:d) e FormatFloat.

  Perché un'unità a sé: le pagine devono dare lo stesso testo sui due server, e Free Pascal non
  arrotonda «al più vicino». Prende 17 cifre significative del numero (flt_core.inc, «Grisu»), poi
  taglia dove serve con la regola «metà in su» e una correzione per le code di 9
  (GRISU1_F2A_AGRESSIVE_ROUNDUP): per questo 1.005 con due decimali dà 1.01 benché il numero
  in memoria sia 1.00499999999999989. Qui le cifre si calcolano esatte, con interi lunghi, e poi
  si applicano le stesse regole. Un modello di queste regole è stato confrontato con Free Pascal
  su 300 000 numeri: una differenza, in un formato di ripiego per numeri oltre 10^18. }
unit pspnumber;

interface

uses
  SysUtils, StrUtils, Generics.Collections;

type
  { Le cifre decimali di un numero positivo: vale 0,c1c2c3… × 10^DotPos. }
  TPspDecimal = class
  public
    Digits: TList<Int>;
    DotPos: Int;
    constructor Create;
  end;

{ Come FloatToStr: al più 15 cifre significative, senza zeri in coda. }
function PspGeneralText(Number: Float64): string;
{ Come Str(Number:0:Decimals): parte intera, punto, Decimals cifre. }
function PspFixedText(Number: Float64; Decimals: Int): string;
{ Come FormatFloat, con punto decimale e virgola per le migliaia. }
function PspFormatFloat(const Format: string; Number: Float64): string;

implementation

const
  LimbBase = 1000000000;
  { quante cifre Free Pascal chiede per un Double e per un Extended }
  DoubleDigits = 17;
  ExtendedDigits = 21;
  { le cifre mostrate dal formato generale e dal formato esponenziale di FloatToDecimal }
  GeneralDigits = 15;
  DecimalDigits = 17;
  TwoTo53 = 9007199254740992.0;
  TwoTo62 = 4611686018427387904.0;

constructor TPspDecimal.Create;
begin
  inherited Create();
  Digits := TList<Int>.Create();
  DotPos := 0;
end;

function WholeToFloat(Number: Int64): Float64;
begin
  Result := Number;
end;

function IsNotANumber(Number: Float64): Boolean;
begin
  Result := Number <> Number;
end;

function IsInfinite(Number: Float64): Boolean;
begin
  Result := (Number > 1.7976931348623157e308) or (Number < -1.7976931348623157e308);
end;

{ ------------------------------------------------------------------ cifre esatte }

{ Number = Mantissa × 2^Exponent, con Mantissa intera. Moltiplicare e dividere per due è esatto. }
procedure Decompose(Number: Float64; out Mantissa: Int64; out Exponent: Int);
var
  Scaled: Float64;
begin
  Scaled := Number;
  Exponent := 0;
  while Scaled >= TwoTo62 do
  begin
    Scaled := Scaled / 2.0;
    Inc(Exponent);
  end;
  { sotto 2^53 può avere una parte dopo la virgola: la si porta via raddoppiando }
  while (Scaled < TwoTo53) and (WholeToFloat(Trunc(Scaled)) <> Scaled) do
  begin
    Scaled := Scaled * 2.0;
    Dec(Exponent);
  end;
  Mantissa := Trunc(Scaled);
end;

procedure MultiplyLimbs(Limbs: TList<Int64>; Factor: Int64);
var
  Index: Int;
  Carry, Product: Int64;
begin
  Carry := 0;
  for Index := 0 to Limbs.Count - 1 do
  begin
    Product := Limbs[Index] * Factor + Carry;
    Limbs[Index] := Product mod LimbBase;
    Carry := Product div LimbBase;
  end;
  while Carry > 0 do
  begin
    Limbs.Add(Carry mod LimbBase);
    Carry := Carry div LimbBase;
  end;
end;

{ Le prime Wanted cifre significative di Number (> 0), esatte. Si ferma prima se il numero
  finisce; Sticky dice se dopo l'ultima cifra data resta qualcosa che non è zero. }
function ExactDigits(Number: Float64; Wanted: Int; out Sticky: Boolean): TPspDecimal;
var
  Limbs: TList<Int64>;
  Mantissa, Power, Limb, Divisor: Int64;
  Exponent, Left, Step, Index, Total, Place, Digit: Int;
begin
  Result := TPspDecimal.Create();
  Sticky := False;
  Decompose(Number, Mantissa, Exponent);
  Limbs := TList<Int64>.Create();
  while Mantissa > 0 do
  begin
    Limbs.Add(Mantissa mod LimbBase);
    Mantissa := Mantissa div LimbBase;
  end;
  if Exponent >= 0 then
  begin
    Left := Exponent;
    while Left > 0 do
    begin
      Step := Left;
      if Step > 30 then
        Step := 30;
      Power := 1;
      for Index := 1 to Step do
        Power := Power * 2;
      MultiplyLimbs(Limbs, Power);
      Left := Left - Step;
    end;
  end
  else
  begin
    { m / 2^k = m × 5^k / 10^k: l'intero m × 5^k ha le stesse cifre }
    Left := -Exponent;
    while Left > 0 do
    begin
      Step := Left;
      if Step > 13 then
        Step := 13;
      Power := 1;
      for Index := 1 to Step do
        Power := Power * 5;
      MultiplyLimbs(Limbs, Power);
      Left := Left - Step;
    end;
  end;
  Total := 0;
  for Index := Limbs.Count - 1 downto 0 do
  begin
    Limb := Limbs[Index];
    if (Result.Digits.Count >= Wanted) and (Index < Limbs.Count - 1) then
    begin
      { le cifre che servono ci sono già: del resto basta sapere se è zero }
      if Limb <> 0 then
        Sticky := True;
      Total := Total + 9;
      Continue;
    end;
    Divisor := LimbBase div 10;
    Place := 9;
    if Index = Limbs.Count - 1 then
      { il pezzo più alto non ha zeri davanti }
      while (Divisor > 1) and (Limb < Divisor) do
      begin
        Divisor := Divisor div 10;
        Dec(Place);
      end;
    Total := Total + Place;
    while Divisor > 0 do
    begin
      Digit := Int((Limb div Divisor) mod 10);
      if Result.Digits.Count < Wanted then
        Result.Digits.Add(Digit)
      else if Digit <> 0 then
        Sticky := True;
      Divisor := Divisor div 10;
    end;
  end;
  if Exponent >= 0 then
    Result.DotPos := Total
  else
    Result.DotPos := Total + Exponent;
  if not Sticky then
    while (Result.Digits.Count > 1) and (Result.Digits[Result.Digits.Count - 1] = 0) do
      Result.Digits.Delete(Result.Digits.Count - 1);
end;

procedure Truncate(Digits: TList<Int>; Count: Int);
begin
  while Digits.Count > Count do
    Digits.Delete(Digits.Count - 1);
end;

{ round_digits di flt_core.inc: taglia a Keep cifre. Con HalfEven una metà esatta va alla cifra
  pari; senza, metà in su, e un 4 seguito solo da 9 fino alla penultima cifra (che dev'essere
  almeno 8) vale come un 5: è la correzione di Free Pascal per i numeri come 1.00499999999999989. }
procedure RoundDigits(Value: TPspDecimal; Keep: Int; HalfEven: Boolean);
var
  Count, Index, RoundDigit: Int;
  OnlyNines, ExactHalf: Boolean;
begin
  Count := Value.Digits.Count;
  RoundDigit := Value.Digits[Keep];
  if not HalfEven and (RoundDigit = 4) and (Keep < Count - 3) and (Value.Digits[Count - 2] >= 8) then
  begin
    OnlyNines := True;
    for Index := Keep + 1 to Count - 3 do
      if Value.Digits[Index] <> 9 then
        OnlyNines := False;
    if OnlyNines then
      RoundDigit := 9;
  end;
  if RoundDigit < 5 then
  begin
    Truncate(Value.Digits, Keep);
    Exit;
  end;
  if (RoundDigit = 5) and HalfEven and ((Keep = 0) or (Value.Digits[Keep - 1] mod 2 = 0)) then
  begin
    ExactHalf := True;
    for Index := Keep + 1 to Count - 1 do
      if Value.Digits[Index] <> 0 then
        ExactHalf := False;
    if ExactHalf then
    begin
      Truncate(Value.Digits, Keep);
      Exit;
    end;
  end;
  Index := Keep;
  while Index > 0 do
  begin
    Dec(Index);
    Value.Digits[Index] := Value.Digits[Index] + 1;
    if Value.Digits[Index] < 10 then
    begin
      { il riporto si ferma qui: le cifre dopo, diventate zero, non si tengono }
      Truncate(Value.Digits, Index + 1);
      Exit;
    end;
  end;
  { il riporto è uscito dalla prima cifra }
  Value.Digits.Clear();
  Value.Digits.Add(1);
  Value.DotPos := Value.DotPos + 1;
end;

{ Le cifre che Free Pascal ha in mano prima di impaginare: Needed è 17 per un Double, 21 per un
  Extended. Number > 0. }
function SourceDigits(Number: Float64; Needed: Int): TPspDecimal;
var
  Sticky: Boolean;
begin
  Result := ExactDigits(Number, Needed + 1, Sticky);
  if Sticky and (Result.Digits.Count >= Needed + 1) then
    Result.Digits.Add(1);
  if Result.Digits.Count > Needed then
    RoundDigits(Result, Needed, True);
end;

{ La forma esponenziale: Shown cifre (con zeri in coda se servono), e l'esponente è DotPos - 1. }
function ScientificDigits(Number: Float64; Needed, Shown: Int): TPspDecimal;
begin
  if Number = 0.0 then
  begin
    Result := TPspDecimal.Create();
    Result.DotPos := 1;
  end
  else
  begin
    if Number < 0.0 then
      Number := -Number;
    Result := SourceDigits(Number, Needed);
    if Result.Digits.Count > Shown then
      RoundDigits(Result, Shown, False);
  end;
  while Result.Digits.Count < Shown do
    Result.Digits.Add(0);
end;

procedure AppendDigits(Builder: TStringBuilder; Digits: TList<Int>; First, Count: Int);
var
  Index: Int;
begin
  for Index := First to First + Count - 1 do
    Builder.AppendByte(48 + Digits[Index]);
end;

procedure AppendZeros(Builder: TStringBuilder; Count: Int);
var
  Index: Int;
begin
  for Index := 1 to Count do
    Builder.AppendByte(48);
end;

function SpecialText(Number: Float64; out Text: string): Boolean;
begin
  Result := True;
  if IsNotANumber(Number) then
    Text := 'Nan'
  else if IsInfinite(Number) then
  begin
    if Number > 0.0 then
      Text := '+Inf'
    else
      Text := '-Inf';
  end
  else
    Result := False;
end;

{ ------------------------------------------------------------------ Str(x:0:d) }

function PspFixedText(Number: Float64; Decimals: Int): string;
var
  Value: TPspDecimal;
  Builder: TStringBuilder;
  Cut, LeadingZeros, Written, Have: Int;
begin
  if SpecialText(Number, Result) then
    Exit;
  if Decimals < 0 then
    Decimals := 0;
  if Number = 0.0 then
  begin
    Value := TPspDecimal.Create();
    Value.DotPos := 1;
  end
  else if Number < 0.0 then
    Value := SourceDigits(-Number, DoubleDigits)
  else
    Value := SourceDigits(Number, DoubleDigits);
  Cut := Value.DotPos + Decimals;
  if Cut < 0 then
    Value.Digits.Clear()
  else if Cut < Value.Digits.Count then
    RoundDigits(Value, Cut, False);
  Have := Value.Digits.Count;
  Builder := TStringBuilder.Create();
  if Number < 0.0 then
    Builder.AppendByte(45);
  if (Value.DotPos <= 0) or (Have = 0) then
    Builder.AppendByte(48)
  else if Value.DotPos > Have then
  begin
    AppendDigits(Builder, Value.Digits, 0, Have);
    AppendZeros(Builder, Value.DotPos - Have);
  end
  else
    AppendDigits(Builder, Value.Digits, 0, Value.DotPos);
  if Decimals > 0 then
  begin
    Builder.AppendByte(46);
    Written := 0;
    if Have > 0 then
    begin
      LeadingZeros := 0;
      if Value.DotPos < 0 then
        LeadingZeros := -Value.DotPos;
      if LeadingZeros > Decimals then
        LeadingZeros := Decimals;
      AppendZeros(Builder, LeadingZeros);
      Written := LeadingZeros;
      if Value.DotPos <= 0 then
      begin
        AppendDigits(Builder, Value.Digits, 0, Have);
        Written := Written + Have;
      end
      else if Value.DotPos < Have then
      begin
        AppendDigits(Builder, Value.Digits, Value.DotPos, Have - Value.DotPos);
        Written := Written + Have - Value.DotPos;
      end;
    end;
    AppendZeros(Builder, Decimals - Written);
  end;
  Result := Builder.ToString();
end;

{ ------------------------------------------------------------------ FloatToStr }

{ FloatToStrF(x, ffGeneral, 15, 0): forma solita se l'esponente sta fra -5 e 14, altrimenti
  mantissa ed esponente («1E20», «1.5E-7»). }
function GeneralText(Number: Float64; Needed: Int): string;
var
  Value: TPspDecimal;
  Builder: TStringBuilder;
  Exponent, Last, IntegerDigits: Int;
begin
  if SpecialText(Number, Result) then
    Exit;
  if Number = 0.0 then
    Exit('0');
  Value := ScientificDigits(Number, Needed, GeneralDigits);
  Exponent := Value.DotPos - 1;
  { gli zeri in coda non si scrivono }
  Last := Value.Digits.Count - 1;
  while (Last > 0) and (Value.Digits[Last] = 0) do
    Dec(Last);
  Builder := TStringBuilder.Create();
  if Number < 0.0 then
    Builder.AppendByte(45);
  if (Exponent < GeneralDigits) and (Exponent > -6) then
  begin
    if Exponent >= 0 then
    begin
      IntegerDigits := Exponent + 1;
      AppendDigits(Builder, Value.Digits, 0, IntegerDigits);
      if Last >= IntegerDigits then
      begin
        Builder.AppendByte(46);
        AppendDigits(Builder, Value.Digits, IntegerDigits, Last - IntegerDigits + 1);
      end;
    end
    else
    begin
      Builder.Append('0.');
      AppendZeros(Builder, -Exponent - 1);
      AppendDigits(Builder, Value.Digits, 0, Last + 1);
    end;
  end
  else
  begin
    AppendDigits(Builder, Value.Digits, 0, 1);
    if Last >= 1 then
    begin
      Builder.AppendByte(46);
      AppendDigits(Builder, Value.Digits, 1, Last);
    end;
    Builder.AppendByte(69);
    if Exponent < 0 then
    begin
      Builder.AppendByte(45);
      Exponent := -Exponent;
    end;
    Builder.Append(IntToStr(Exponent));
  end;
  Result := Builder.ToString();
end;

function PspGeneralText(Number: Float64): string;
begin
  Result := GeneralText(Number, DoubleDigits);
end;

{ ------------------------------------------------------------------ FormatFloat }

type
  { FloatToDecimal e IntFloatToTextFmt (sysstr.inc, fmtflt.inc), con gli stessi nomi dove si può. }
  TFloatFormatter = class
  public
    Section: string;
    Digits: TList<Int>;
    Exponent: Int;
    Negative, IsZero: Boolean;
    ThousandSep, IsScientific: Boolean;
    DecimalPos, FirstDigit, LastDigit, RequestedDigits, ExpSize: Int;
    Current, PadZeroes, DistToDecimal: Int;
    Output: TStringBuilder;
    procedure ToDecimal(Number: Float64; Precision, Decimals: Int);
    procedure AnalyzeFormat;
    procedure WriteDigit(Digit: Int);
    function GetDigit: Int;
    procedure CopyDigit;
    procedure WriteExponent(SignCode, Value: Int);
    procedure Run;
  end;

const
  NoDigit = -1;

{ Le 17 cifre della forma esponenziale di un Extended, tagliate a Decimals cifre dopo la virgola
  (o a Precision cifre in tutto) con «5 o più in su», senza altre correzioni. }
procedure TFloatFormatter.ToDecimal(Number: Float64; Precision, Decimals: Int);
var
  Value: TPspDecimal;
  Keep, Index: Int;
begin
  Negative := Number < 0.0;
  IsZero := Number = 0.0;
  Value := ScientificDigits(Number, ExtendedDigits, DecimalDigits);
  Digits := Value.Digits;
  Exponent := Value.DotPos;
  { dopo le 17 cifre Free Pascal ha zeri: ne bastano fino a Precision }
  while Digits.Count < 40 do
    Digits.Add(0);
  if Decimals + Exponent < Precision then
    Keep := Decimals + Exponent
  else
    Keep := Precision;
  if Keep >= 40 then
    Keep := 39;
  if Keep = 0 then
  begin
    if Digits[0] >= 5 then
    begin
      Digits.Clear();
      Digits.Add(1);
      Inc(Exponent);
    end
    else
      Digits.Clear();
  end
  else if Keep > 0 then
  begin
    if Digits[Keep] >= 5 then
    begin
      Index := Keep;
      repeat
        Dec(Index);
        Digits[Index] := Digits[Index] + 1;
      until (Index = 0) or (Digits[Index] < 10);
      Truncate(Digits, Index + 1);
      if Digits[0] = 10 then
      begin
        Digits.Clear();
        Digits.Add(1);
        Inc(Exponent);
      end;
    end
    else
    begin
      Truncate(Digits, Keep);
      while (Digits.Count > 0) and (Digits[Digits.Count - 1] = 0) do
        Digits.Delete(Digits.Count - 1);
    end;
  end
  else
    Digits.Clear();
  if IsZero then
  begin
    Exponent := 0;
    Negative := False;
  end;
end;

procedure TFloatFormatter.AnalyzeFormat;
var
  Position, Count, Code, Quote: Int;
  InQuote: Boolean;
begin
  ThousandSep := False;
  IsScientific := False;
  DecimalPos := 0;
  FirstDigit := 1000000;
  LastDigit := 0;
  RequestedDigits := 0;
  ExpSize := 0;
  Count := Length(Section);
  Position := 0;
  InQuote := False;
  Quote := 0;
  while Position < Count do
  begin
    Code := Section[Position];
    if (Code = 34) or (Code = 39) then
    begin
      if InQuote then
        InQuote := Code <> Quote
      else
      begin
        InQuote := True;
        Quote := Code;
      end;
    end
    else if not InQuote then
    begin
      if Code = 46 then
      begin
        if DecimalPos = 0 then
          DecimalPos := RequestedDigits + 1;
      end
      else if Code = 44 then
        ThousandSep := True
      else if (Code = 101) or (Code = 69) then
      begin
        Inc(Position);
        if Position < Count - 1 then
        begin
          Code := Section[Position];
          IsScientific := (Code = 43) or (Code = 45);
          if IsScientific then
            while (Position < Count - 1) and (Section[Position + 1] = 48) do
            begin
              Inc(ExpSize);
              Inc(Position);
            end;
          if ExpSize > 4 then
            ExpSize := 4;
        end;
      end
      else if Code = 35 then
        Inc(RequestedDigits)
      else if Code = 48 then
      begin
        if RequestedDigits < FirstDigit then
          FirstDigit := RequestedDigits + 1;
        Inc(RequestedDigits);
        LastDigit := RequestedDigits + 1;
      end;
    end;
    Inc(Position);
  end;
  if DecimalPos = 0 then
    DecimalPos := RequestedDigits + 1;
  LastDigit := DecimalPos - LastDigit;
  if LastDigit > 0 then
    LastDigit := 0;
  FirstDigit := DecimalPos - FirstDigit;
  if FirstDigit < 0 then
    FirstDigit := 0;
end;

procedure TFloatFormatter.WriteDigit(Digit: Int);
begin
  if Digit = NoDigit then
    Exit;
  Dec(DistToDecimal);
  if DistToDecimal = -1 then
  begin
    Output.AppendByte(46);
    Output.AppendByte(48 + Digit);
  end
  else
  begin
    Output.AppendByte(48 + Digit);
    if ThousandSep and (DistToDecimal mod 3 = 0) and (DistToDecimal > 1) then
      Output.AppendByte(44);
  end;
end;

function TFloatFormatter.GetDigit: Int;
begin
  Result := NoDigit;
  if Current < Digits.Count then
  begin
    Result := Digits[Current];
    Inc(Current);
  end
  else if DistToDecimal <= LastDigit then
    Dec(DistToDecimal)
  else
    Result := 0;
end;

procedure TFloatFormatter.CopyDigit;
begin
  if PadZeroes = 0 then
    WriteDigit(GetDigit())
  else if PadZeroes < 0 then
  begin
    Inc(PadZeroes);
    if DistToDecimal <= FirstDigit then
      WriteDigit(0)
    else
      Dec(DistToDecimal);
  end
  else
  begin
    while PadZeroes > 0 do
    begin
      WriteDigit(GetDigit());
      Dec(PadZeroes);
    end;
    WriteDigit(GetDigit());
  end;
end;

procedure TFloatFormatter.WriteExponent(SignCode, Value: Int);
var
  Text: string;
begin
  if IsZero then
    Value := 0;
  if Value < 0 then
    Text := IntToStr(-Value)
  else
    Text := IntToStr(Value);
  if Value < 0 then
    Output.AppendByte(45)
  else if SignCode = 43 then
    Output.AppendByte(43);
  AppendZeros(Output, ExpSize - Length(Text));
  Output.Append(Text);
end;

procedure TFloatFormatter.Run;
var
  Position, Count, Code, Quote: Int;
  InLiteral: Boolean;
begin
  Count := Length(Section);
  Position := 0;
  Current := 0;
  Quote := 32;
  InLiteral := False;
  while Position < Count do
  begin
    Code := Section[Position];
    if (Code = 34) or (Code = 39) then
    begin
      if InLiteral then
        InLiteral := Code <> Quote
      else
      begin
        InLiteral := True;
        Quote := Code;
      end;
    end
    else if InLiteral then
      Output.AppendByte(Code)
    else if (Code = 48) or (Code = 35) then
      CopyDigit()
    else if (Code = 46) or (Code = 44) then
    begin
      { il punto e le migliaia li scrive WriteDigit }
    end
    else if (Code = 101) or (Code = 69) then
    begin
      Output.AppendByte(Code);
      if IsScientific then
      begin
        Inc(Position);
        if Position < Count then
        begin
          Code := Section[Position];
          if (Code = 43) or (Code = 45) then
          begin
            WriteExponent(Code, Exponent - DecimalPos + 1);
            while (Position < Count - 1) and (Section[Position + 1] = 48) do
              Inc(Position);
          end;
        end;
      end
      else if Position < Count - 1 then
      begin
        Inc(Position);
        Output.AppendByte(Section[Position]);
      end;
    end
    else
      Output.AppendByte(Code);
    Inc(Position);
  end;
end;

function PspFormatFloat(const Format: string; Number: Float64): string;
var
  Formatter: TFloatFormatter;
  Starts: TList<Int>;
  Position, Code, Quote, Chosen, SectionCount: Int;
  InQuote: Boolean;
begin
  if SpecialText(Number, Result) then
    Exit;
  { fino a tre parti separate da «;»: positivi, negativi, zero }
  if Number > 0.0 then
    Chosen := 1
  else if Number < 0.0 then
    Chosen := 2
  else
    Chosen := 3;
  Starts := TList<Int>.Create();
  Starts.Add(0);
  InQuote := False;
  Quote := 0;
  for Position := 0 to Length(Format) - 1 do
  begin
    Code := Format[Position];
    if (Code = 59) and not InQuote then
    begin
      if Starts.Count > 3 then
        raise Exception.Create('FormatFloat: formato non valido');
      Starts.Add(Position + 1);
    end
    else if (Code = 34) or (Code = 39) then
    begin
      if InQuote then
        InQuote := Code <> Quote
      else
      begin
        InQuote := True;
        Quote := Code;
      end;
    end;
  end;
  SectionCount := Starts.Count;
  Starts.Add(Length(Format) + 1);
  if SectionCount < Chosen then
    Chosen := 1;
  Formatter := TFloatFormatter.Create();
  Formatter.Section := Copy(Format, Starts[Chosen - 1], Starts[Chosen] - Starts[Chosen - 1] - 1);
  Formatter.AnalyzeFormat();
  if Formatter.IsScientific then
    Formatter.ToDecimal(Number, Formatter.RequestedDigits, 9999)
  else
    Formatter.ToDecimal(Number, 18, Formatter.RequestedDigits - Formatter.DecimalPos + 1);
  { una parte vuota, o un numero troppo grande per il formato: come FloatToStr }
  if (Length(Formatter.Section) = 0) or ((Formatter.Exponent >= 18) and not Formatter.IsScientific) then
    Exit(GeneralText(Number, ExtendedDigits));
  Formatter.DistToDecimal := Formatter.DecimalPos - 1;
  Formatter.PadZeroes := 0;
  if not Formatter.IsScientific then
  begin
    Formatter.PadZeroes := Formatter.Exponent - (Formatter.DecimalPos - 1);
    if Formatter.PadZeroes >= 0 then
      Formatter.DistToDecimal := Formatter.Exponent;
  end;
  Formatter.Output := TStringBuilder.Create();
  if Formatter.Negative and (Chosen = 1) then
    Formatter.Output.AppendByte(45);
  Formatter.Run();
  Result := Formatter.Output.ToString();
end;

end.
