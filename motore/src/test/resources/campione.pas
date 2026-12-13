program campione;
{$mode objfpc}{$H+}
uses SysUtils;
var
  Giro, Scelta: Integer;
  Valore: Double;
  Bits: QWord absolute Valore;
  Fisso0, Fisso2, Fisso3, Fisso10: string;

function Caso: Double;
var Numeratore: Int64; Potenza: Integer;
begin
  Scelta := Random(6);
  case Scelta of
    0: begin Numeratore := Random(2000000000); Potenza := Random(7); Result := Numeratore; while Potenza > 0 do begin Result := Result / 10; Dec(Potenza); end; end;
    1: Result := (Random(1000000) + 1) / (Random(999) + 1);
    2: Result := Random * Exp((Random(60) - 25) * Ln(10));
    3: begin Result := (Random(100000) * 10 + 5) / 1000; if Random(2) = 0 then Result := Result * (1 + (Random(9) - 4) * 2.220446049250313e-16); end;
    4: Result := Int(Random * 1e15) / (Random(4) * 999 + 1) * 1000;
  else
    Result := Random(100000) / 100 + Random(1000) / 100000;
  end;
  if Random(5) = 0 then Result := -Result;
end;

begin
  RandSeed := 20261209;
  DefaultFormatSettings.DecimalSeparator := '.';
  DefaultFormatSettings.ThousandSeparator := ',';
  for Giro := 1 to 300000 do
  begin
    Valore := Caso;
    Str(Valore:0:0, Fisso0); Str(Valore:0:2, Fisso2); Str(Valore:0:3, Fisso3); Str(Valore:0:10, Fisso10);
    WriteLn(IntToHex(Bits, 16), '|', FloatToStr(Valore), '|', Fisso0, '|', Fisso2, '|', Fisso3, '|', Fisso10, '|',
      FormatFloat('0.00', Valore), '|', FormatFloat('#,##0.###', Valore), '|', FormatFloat('0', Valore), '|', FormatFloat('0.0000000', Valore), '|', FormatFloat('0.00E+00', Valore), '|', FormatFloat('#.##', Valore));
  end;
end.
