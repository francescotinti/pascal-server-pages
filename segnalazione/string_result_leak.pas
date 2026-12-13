{ Some RTL functions returning a string never release the returned text: memory grows on every call.
  Usage: /usr/bin/time -f "%M KB" ./string_result_leak MODE COUNT
    MODE 0 IntToStr (control: flat)   1 DoubleToStr   2 ParamStr   3 GetCurrentDir
         4 ReadFile('/etc/hostname')  5 GetEnvironmentVariable('HOME')   6 Format (control: flat)
  Compare the peak memory of COUNT=100000 and COUNT=1000000. }
program string_result_leak;
uses SysUtils, StrUtils;
var
  Step, Mode, Count, Total: Int;
  Text: string;
begin
  Mode := StrToIntDef(ParamStr(1), 0);
  Count := StrToIntDef(ParamStr(2), 100000);
  Total := 0;
  for Step := 1 to Count do
  begin
    if Mode = 0 then Text := IntToStr(Step)
    else if Mode = 1 then Text := DoubleToStr(1.5 + Step)
    else if Mode = 2 then Text := ParamStr(0)
    else if Mode = 3 then Text := GetCurrentDir()
    else if Mode = 4 then Text := ReadFile('/etc/hostname')
    else if Mode = 5 then Text := GetEnvironmentVariable('HOME')
    else Text := Format('%d of %s', [Step, 'sample']);
    Total := Total + Length(Text);
  end;
  WriteLn(Total);
end.
