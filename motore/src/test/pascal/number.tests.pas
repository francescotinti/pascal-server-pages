{ I numeri scritti come li scrive Free Pascal. Il campione src/test/resources/numeri.txt (3 000
  numeri, metà dei quali dove l'arrotondamento «al più vicino» darebbe un altro testo) è stato
  generato con Free Pascal 3.2.3: ogni riga ha i 64 bit di un Double in esadecimale e poi, separati
  da «|», FloatToStr, Str(x:0:0), Str(x:0:2), Str(x:0:3), Str(x:0:10) e FormatFloat con i formati
  elencati in Formats. }
unit Number.Tests;

interface

uses
  blaise.testing, SysUtils, StrUtils, Generics.Collections, psppaths, pspnumber;

type
  TNumberTests = class(TTestCase)
  published
    procedure KnownCases;
    procedure SampleFromFreePascal;
  end;

implementation

const
  Formats = '0.00|#,##0.###|0|0.0000000|0.00E+00|#.##';

function HexValue(const Text: string; Start, Count: Int): Int64;
var
  Position, Code: Int;
begin
  Result := 0;
  for Position := Start to Start + Count - 1 do
  begin
    Code := Text[Position];
    if Code >= 65 then
      Result := Result * 16 + (Code - 55)
    else
      Result := Result * 16 + (Code - 48);
  end;
end;

{ Il Double che ha questi 64 bit, ricostruito con moltiplicazioni e divisioni per due (esatte). }
function DoubleFromBits(const Hex: string): Float64;
var
  High, Low, Mantissa: Int64;
  Exponent, Step: Int;
begin
  High := HexValue(Hex, 0, 8);
  Low := HexValue(Hex, 8, 8);
  Exponent := Int((High div 1048576) mod 2048);
  Mantissa := (High mod 1048576) * 4294967296 + Low;
  if Exponent > 0 then
  begin
    Mantissa := Mantissa + 4503599627370496;
    Exponent := Exponent - 1075;
  end
  else
    Exponent := -1074;
  Result := Mantissa;
  for Step := 1 to Exponent do
    Result := Result * 2.0;
  for Step := 1 to -Exponent do
    Result := Result / 2.0;
  if High >= 2147483648 then
    Result := -Result;
end;

procedure TNumberTests.KnownCases;
begin
  { il numero in memoria è 1.00499999999999989: Free Pascal lo arrotonda in su lo stesso }
  AssertEquals('1.01', PspFixedText(1.005, 2));
  AssertEquals('2.68', PspFixedText(2.675, 2));
  AssertEquals('3', PspFixedText(2.5, 0));
  AssertEquals('0.13', PspFixedText(0.125, 2));
  AssertEquals('-0.01', PspFixedText(-0.006, 2));
  AssertEquals('-0.00', PspFixedText(-0.001, 2));
  AssertEquals('0.000', PspFixedText(0.0, 3));
  AssertEquals('1000.000', PspFixedText(999.9999, 3));
  AssertEquals('10000000000000001000000000', PspFixedText(1e25, 0));
  AssertEquals('123456789.1234567800', PspFixedText(123456789.12345678, 10));
  AssertEquals('1.005', PspGeneralText(1.0049999999999999));
  AssertEquals('123456789.123457', PspGeneralText(123456789.12345678));
  AssertEquals('0.00005', PspGeneralText(0.00005));
  AssertEquals('1E-6', PspGeneralText(0.000001));
  AssertEquals('1E20', PspGeneralText(1e20));
  AssertEquals('1.5E-7', PspGeneralText(0.00000015));
  AssertEquals('-2.5', PspGeneralText(-2.5));
  AssertEquals('0', PspGeneralText(0.0));
  AssertEquals('100000000000000', PspGeneralText(1e14));
  AssertEquals('1E15', PspGeneralText(1e15));
  AssertEquals('1234.50', PspFormatFloat('0.00', 1234.5));
  AssertEquals('1.00', PspFormatFloat('0.00', 1.005));
  AssertEquals('1,234,567.89', PspFormatFloat('#,##0.00', 1234567.891));
  AssertEquals('', PspFormatFloat('#', 0.0));
  AssertEquals('007', PspFormatFloat('000', 7.0));
  AssertEquals('.5', PspFormatFloat('#.##', 0.5));
  AssertEquals('3.00 kg', PspFormatFloat('0.00 kg', 3.0));
  AssertEquals('(5.00)', PspFormatFloat('0.00;(0.00)', -5.0));
  AssertEquals('zero', PspFormatFloat('0.00;neg 0.00;zero', 0.0));
  AssertEquals('-2', PspFormatFloat('0.00;;zero', -2.0));
  AssertEquals('1.2E+04', PspFormatFloat('0.0E+00', 12345.0));
  AssertEquals('1.20E-04', PspFormatFloat('0.00E-00', 0.00012));
  AssertEquals('0.00E+00', PspFormatFloat('0.00E+00', 0.0));
  AssertEquals('5E+0', PspFormatFloat('#.##E+0', 5.0));
  AssertEquals('1E20', PspFormatFloat('0.00', 1e20));
  AssertEquals('1.5', PspFormatFloat('', 1.5));
  AssertEquals('t5', PspFormatFloat('''t''0', 5.0));
  AssertEquals('0,012.3', PspFormatFloat('0,000.0', 12.25));
  AssertEquals('-0.00', PspFormatFloat('0.00', -0.001));
  AssertEquals('1-2', PspFormatFloat('0-0', 12.0));
  AssertEquals('0.5%', PspFormatFloat('0.0%', 0.5));
end;

procedure TNumberTests.SampleFromFreePascal;
var
  Lines, Parts, Patterns: TList<String>;
  Index, Column, Wrong: Int;
  Number: Float64;
  Got, First, Content: string;
begin
  { PasBuild avvia i test da un'altra cartella: si prova da lì e dalla cartella del progetto }
  Content := PspReadFile('src/test/resources/numeri.txt');
  if Content = '' then
    Content := PspReadFile('../src/test/resources/numeri.txt');
  if Content = '' then
    Content := PspReadFile('../../src/test/resources/numeri.txt');
  Lines := SplitChar(Content, 10);
  Patterns := SplitChar(Formats, 124);
  AssertTrue('il campione src/test/resources/numeri.txt non si legge', Lines.Count > 1000);
  Wrong := 0;
  First := '';
  for Index := 0 to Lines.Count - 1 do
  begin
    if Length(Lines[Index]) < 16 then
      Continue;
    Parts := SplitChar(Lines[Index], 124);
    Number := DoubleFromBits(Parts[0]);
    for Column := 1 to Parts.Count - 1 do
    begin
      case Column of
        1: Got := PspGeneralText(Number);
        2: Got := PspFixedText(Number, 0);
        3: Got := PspFixedText(Number, 2);
        4: Got := PspFixedText(Number, 3);
        5: Got := PspFixedText(Number, 10);
      else
        Got := PspFormatFloat(Patterns[Column - 6], Number);
      end;
      if Got <> Parts[Column] then
      begin
        Inc(Wrong);
        if First = '' then
          First := Parts[0] + ' colonna ' + IntToStr(Column) + ': atteso ' + Parts[Column] + ', trovato ' + Got;
      end;
    end;
  end;
  AssertEquals(IntToStr(Wrong) + ' differenze; la prima: ' + First, 0, Wrong);
end;

initialization
  RegisterTest(TNumberTests);

end.
