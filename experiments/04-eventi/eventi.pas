program eventi;

{ Esperimento 4: una procedura dello script usata come gestore di eventi dell'ospite (GetProcAsMethodN).
  Con il clone al commit 20c4c18 il gestore non fa nulla; con la pull request #324 di RemObjects funziona. }
{$mode delphi}{$H+}
uses SysUtils, Classes, uPSCompiler, uPSRuntime, uPSUtils;
type
  TStrEvent = function(Sender: TObject; const S: string; N: Integer; D: Double): string of object;
  TProcEvent = procedure(Sender: TObject) of object;
var Log: string;
procedure HostLog(const S: string); begin Log := Log + S + ';'; end;
function OnUses(Sender: TPSPascalCompiler; const Name: tbtString): Boolean;
begin
  Result := Name = 'SYSTEM';
  if Result then begin
    Sender.AddDelphiFunction('procedure Log(const S: string)');
    Sender.AddTypeS('TObject', 'Integer');
  end;
end;
const Script =
  'function OnStr(Sender: TObject; const S: string; N: Integer; D: Double): string; begin Log(''OnStr '' + S + '' '' + IntToStr(N) + '' '' + FloatToStr(D)); Result := S + ''!''; end; ' +
  'procedure OnProc(Sender: TObject); begin Log(''OnProc''); end; begin end.';
var C: TPSPascalCompiler; E: TPSExec; Data: tbtString; i: Integer; M1: TStrEvent; M2: TProcEvent; R: string;
begin
  DefaultFormatSettings.DecimalSeparator := '.';
  C := TPSPascalCompiler.Create; C.OnUses := OnUses; C.AllowNoEnd := False;
  if not C.Compile(Script) then begin for i := 0 to C.MsgCount-1 do WriteLn(C.Msg[i].MessageToString); Halt(1); end;
  C.GetOutput(Data); C.Free;
  E := TPSExec.Create;
  E.RegisterDelphiFunction(@HostLog, 'LOG', cdRegister);
  if not E.LoadData(Data) then begin WriteLn('load fail'); Halt(1); end;
  E.RunScript;
  M2 := TProcEvent(E.GetProcAsMethodN('ONPROC'));
  M1 := TStrEvent(E.GetProcAsMethodN('ONSTR'));
  WriteLn('assigned: ', Assigned(M1), ' ', Assigned(M2));
  M2(nil);
  R := M1(nil, 'ciao', 42, 2.5);
  WriteLn('risultato="', R, '" log=', Log);
  E.Free;
end.
