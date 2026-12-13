{ Format ignores the precision of integer specifiers: %.2d and %.5d do not pad with zeros.
  Expected (Free Pascal, Delphi):  12,05 / BT2026-00042 / [007]
  Blaise v0.16.2 prints:           12,5  / BT2026-42    / [7]    (no error) }
program format_precision;
uses SysUtils;
begin
  WriteLn(Format('%d,%.2d', [12, 5]));
  WriteLn(Format('BT%d-%.5d', [2026, 42]));
  WriteLn(Format('[%.3d]', [7]));
end.
