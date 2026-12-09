{ "case F(...) of" on a string returned by a function does not release that string.
  Usage: /usr/bin/time -f "%M KB" ./case_on_function_leak MODE COUNT
    MODE 0: case Pick(Step) of ...            (leaks)
    MODE 1: Text := Pick(Step); case Text of  (flat) }
program case_on_function_leak;
uses SysUtils;
function Pick(Step: Int): string;
begin
  Result := 'value-number-' + IntToStr(Step mod 3);
end;
var
  Step, Mode, Count, Total: Int;
  Text: string;
begin
  Mode := StrToIntDef(ParamStr(1), 0);
  Count := StrToIntDef(ParamStr(2), 100000);
  Total := 0;
  for Step := 1 to Count do
    if Mode = 0 then
    begin
      case Pick(Step) of
        'value-number-0': Total := Total + 1;
        'value-number-1': Total := Total + 2;
      else
        Total := Total + 3;
      end;
    end
    else
    begin
      Text := Pick(Step);
      case Text of
        'value-number-0': Total := Total + 1;
        'value-number-1': Total := Total + 2;
      else
        Total := Total + 3;
      end;
    end;
  WriteLn(Total);
end.
