program leak;

{ Esperimento 2: compilare ed eseguire lo stesso script molte volte perde memoria?
  Compilato con -gh (heaptrc): alla fine heaptrc elenca i blocchi non liberati.
  Uso: leak [iterazioni] [ricompila=1|0] }

{$mode delphi}{$H+}

uses
  SysUtils, uPSCompiler, uPSRuntime, uPSUtils;

var
  Output: string;

procedure HostWrite(const S: string);
begin
  Output := Output + S;
end;

function OnUses(Sender: TPSPascalCompiler; const Name: tbtString): Boolean;
begin
  Result := Name = 'SYSTEM';
  if Result then
    Sender.AddDelphiFunction('procedure Write(const S: string)');
end;

function CompileScript(const Script: string): tbtString;
var
  Compiler: TPSPascalCompiler;
begin
  Compiler := TPSPascalCompiler.Create;
  try
    Compiler.OnUses := OnUses;
    if not Compiler.Compile(Script) then
      raise Exception.Create('compilazione fallita');
    Compiler.GetOutput(Result);
  finally
    Compiler.Free;
  end;
end;

procedure Run(const Data: tbtString);
var
  Exec: TPSExec;
begin
  Output := '';
  Exec := TPSExec.Create;
  try
    Exec.RegisterDelphiFunction(@HostWrite, 'WRITE', cdRegister);
    if not Exec.LoadData(Data) then
      raise Exception.Create('LoadData fallita');
    Exec.RunScript;
  finally
    Exec.Free;
  end;
end;

const
  Script =
    'type TP = record name: string; n: Integer; end; ' +
    'var a: array of TP; i: Integer; s: string; ' +
    'function Row(const p: TP): string; begin Result := ''<tr><td>'' + p.name + ''</td><td>'' + IntToStr(p.n) + ''</td></tr>''; end; ' +
    'begin SetLength(a, 20); for i := 0 to 19 do begin a[i].name := ''riga '' + IntToStr(i); a[i].n := i * i; end; ' +
    's := ''''; for i := 0 to 19 do s := s + Row(a[i]); Write(s); ' +
    'try i := 0; i := 10 div i; except Write(''!''); end; end.';

var
  N, I: Integer;
  Recompile: Boolean;
  Data: tbtString;
  Before, After: PtrUInt;
  T: QWord;
begin
  N := StrToIntDef(ParamStr(1), 10000);
  Recompile := ParamStr(2) <> '0';
  Data := CompileScript(Script);
  Run(Data);
  Before := GetHeapStatus.TotalAllocated;
  T := GetTickCount64;
  for I := 1 to N do
  begin
    if Recompile then
      Data := CompileScript(Script);
    Run(Data);
  end;
  T := GetTickCount64 - T;
  After := GetHeapStatus.TotalAllocated;
  WriteLn(Format('%d iterazioni, ricompila=%s: %d ms (%.1f us l''una), heap prima %d, dopo %d, differenza %d byte, output %d caratteri',
    [N, BoolToStr(Recompile, True), T, T * 1000 / N, Before, After, Int64(After) - Int64(Before), Length(Output)]));
end.
