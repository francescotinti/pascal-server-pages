{ ListDirectory leaks on every call, roughly in proportion to the number of entries.
  Usage: /usr/bin/time -f "%M KB" ./list_directory_leak COUNT FOLDER   (a folder with ~20 files) }
program list_directory_leak;
uses SysUtils, Generics.Collections, IO.Files;
var
  Step, Count, Total: Int;
  Entries: TList<TDirEntry>;
begin
  Count := StrToIntDef(ParamStr(1), 1000);
  Total := 0;
  for Step := 1 to Count do
  begin
    Entries := ListDirectory(ParamStr(2));
    Total := Total + Entries.Count;
  end;
  WriteLn(Total);
end.
