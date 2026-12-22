{ I codici QR (pspqr). Le due griglie attese sono state lette da un lettore indipendente (zxing) e
  confrontate quadretto per quadretto con un'altra libreria (segno) prima di essere scritte qui;
  lo stesso confronto è stato fatto per tutte le versioni da 1 a 40 e i quattro livelli
  (doc/HISTORY.md, 2026-12-22). }
unit Qr.Tests;

interface

uses
  blaise.testing, SysUtils, StrUtils, pspqr;

type
  TQrTests = class(TTestCase)
  published
    procedure KnownGrids;
    procedure SizesAndLimits;
    procedure Drawing;
  end;

implementation

procedure TQrTests.KnownGrids;
var
  Size: Int;
begin
  AssertEquals('1111111010011011101111111'
    + '1000001001110000101000001'
    + '1011101001000010101011101'
    + '1011101011101111101011101'
    + '1011101010010011101011101'
    + '1000001011000100001000001'
    + '1111111010101010101111111'
    + '0000000011001010000000000'
    + '1000101111010011011111001'
    + '1001010011010011010011010'
    + '1001011011011111011101100'
    + '1010010100110011010100110'
    + '1110101010000110011101111'
    + '1100000011101011100010010'
    + '0000101101011111110111100'
    + '0010100100110101000110110'
    + '1111001011101101111111100'
    + '0000000010000110100010000'
    + '1111111010100000101010000'
    + '1000001001001010100011110'
    + '1011101011110110111111111'
    + '1011101000101000011100111'
    + '1011101001111111111001010'
    + '1000001000010100001111110'
    + '1111111011101101011000111',
    PspQrMatrix('https://example.com/', qlMedium, Size));
  AssertEquals(25, Size);
  AssertEquals('111111100100001111111'
    + '100000101001101000001'
    + '101110101011001011101'
    + '101110101011001011101'
    + '101110101010101011101'
    + '100000101110001000001'
    + '111111101010101111111'
    + '000000000111000000000'
    + '001001111011110111110'
    + '111001011101010100010'
    + '000001100110111110001'
    + '101011010010010101000'
    + '111011110101000110111'
    + '000000001100111000010'
    + '111111101100100001101'
    + '100000101110001010011'
    + '101110100010101001111'
    + '101110100010101101100'
    + '101110101110001111011'
    + '100000100000111101100'
    + '111111100110010111101',
    PspQrMatrix('PSP', qlHigh, Size));
  AssertEquals(21, Size);
end;

function Refused(const Text: string; Level: TPspQrLevel): string;
var
  Size: Int;
begin
  Result := '';
  try
    PspQrMatrix(Text, Level, Size);
  except
    on Problem: Exception do
      Result := Problem.Message;
  end;
end;

procedure TQrTests.SizesAndLimits;
var
  Size: Int;
  Level: TPspQrLevel;
begin
  { le capienze in byte della versione 40, dalla tabella della norma }
  AssertEquals(2953, PspQrMaxBytes(qlLow));
  AssertEquals(2331, PspQrMaxBytes(qlMedium));
  AssertEquals(1663, PspQrMaxBytes(qlQuartile));
  AssertEquals(1273, PspQrMaxBytes(qlHigh));
  { la versione 1 col livello M tiene 14 byte: uno in più e si passa alla 2 }
  PspQrMatrix(DupeString('a', 14), qlMedium, Size);
  AssertEquals(21, Size);
  PspQrMatrix(DupeString('a', 15), qlMedium, Size);
  AssertEquals(25, Size);
  { dalla versione 10 la lunghezza prende 16 bit: 213 byte ci stanno, 214 no }
  PspQrMatrix(DupeString('a', 213), qlMedium, Size);
  AssertEquals(57, Size);
  PspQrMatrix(DupeString('a', 214), qlMedium, Size);
  AssertEquals(61, Size);
  AssertEquals(177 * 177, Length(PspQrMatrix(DupeString('a', 2331), qlMedium, Size)));
  AssertEquals(177, Size);
  AssertEquals('codice QR: testo di 2332 byte, al più 2331 con questo livello di correzione', Refused(DupeString('a', 2332), qlMedium));
  AssertEquals('codice QR: testo vuoto', Refused('', qlLow));
  AssertTrue('q', PspQrLevelOf('q', Level) and (Level = qlQuartile));
  AssertTrue('L', PspQrLevelOf('L', Level) and (Level = qlLow));
  AssertTrue('H', PspQrLevelOf('H', Level) and (Level = qlHigh));
  AssertTrue('M', PspQrLevelOf('m', Level) and (Level = qlMedium));
  AssertTrue('vuoto', not PspQrLevelOf('', Level));
  AssertTrue('LM', not PspQrLevelOf('LM', Level));
end;

procedure TQrTests.Drawing;
var
  Svg: string;
begin
  Svg := PspQrSvg('PSP', qlHigh, 4);
  { 21 quadretti più quattro di bordo per parte, quattro punti l'uno }
  AssertEquals('<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 29 29" width="116" height="116" shape-rendering="crispEdges" role="img" aria-label="Codice QR">'
    + '<rect width="100%" height="100%" fill="#fff"/><path fill="#000" d="M4 4h7v1h-7zM13 4h1v1h-1zM18 4h7v1h-7zM4 5h1v1h-1z', Copy(Svg, 0, 265));
  AssertEquals('M19 24h4v1h-4zM24 24h1v1h-1z"/></svg>', Copy(Svg, Length(Svg) - 37, 37));
  AssertTrue('punti', Pos('width="290"', PspQrSvg('PSP', qlHigh, 10)) >= 0);
  Svg := '';
  try
    PspQrSvg('PSP', qlHigh, 0);
  except
    on Problem: Exception do
      Svg := Problem.Message;
  end;
  AssertEquals('codice QR: da 1 a 64 punti per quadretto', Svg);
end;

initialization
  RegisterTest(TQrTests);

end.
