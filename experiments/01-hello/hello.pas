program hello;

{ Esperimento 1: Pascal Script compila e gira con FPC su questa macchina?
  Compila ed esegue alcuni script, con funzioni dell'ospite registrate una a una
  (nessuna unità di sistema in blocco). Esce con 0 solo se ogni output è quello atteso. }

{$mode delphi}{$H+}

uses
  SysUtils, uPSCompiler, uPSRuntime, uPSUtils;

var
  Output: string;

procedure HostWrite(const S: string);
begin
  Output := Output + S;
end;

function HostIntToStr(I: Integer): string;
begin
  Result := IntToStr(I);
end;

function HostHalf(D: Double): Double;
begin
  Result := D / 2;
end;

function HostFloatToStr(D: Double): string;
begin
  Result := SysUtils.FloatToStr(D);
end;

function HostJoin(const A, B: string; N: Integer): string;
begin
  Result := A + B + IntToStr(N);
end;

function ScriptOnUses(Sender: TPSPascalCompiler; const Name: tbtString): Boolean;
begin
  Result := Name = 'SYSTEM';
  if Result then
  begin
    Sender.AddDelphiFunction('procedure Write(const S: string)');
    Sender.AddDelphiFunction('function IntToStr(I: Integer): string');
    Sender.AddDelphiFunction('function Half(D: Double): Double');
    Sender.AddDelphiFunction('function FmtFloat(D: Double): string');
    Sender.AddDelphiFunction('function Join(const A, B: string; N: Integer): string');
  end;
end;

function RunScript(const Script: string; out Error: string): Boolean;
var
  Compiler: TPSPascalCompiler;
  Exec: TPSExec;
  Data: tbtString;
  I: Integer;
begin
  Result := False;
  Error := '';
  Output := '';
  Compiler := TPSPascalCompiler.Create;
  try
    Compiler.OnUses := ScriptOnUses;
    if not Compiler.Compile(Script) then
    begin
      for I := 0 to Compiler.MsgCount - 1 do
        Error := Error + string(Compiler.Msg[I].MessageToString) + LineEnding;
      Exit;
    end;
    Compiler.GetOutput(Data);
  finally
    Compiler.Free;
  end;

  Exec := TPSExec.Create;
  try
    Exec.RegisterDelphiFunction(@HostWrite, 'WRITE', cdRegister);
    Exec.RegisterDelphiFunction(@HostIntToStr, 'INTTOSTR', cdRegister);
    Exec.RegisterDelphiFunction(@HostHalf, 'HALF', cdRegister);
    Exec.RegisterDelphiFunction(@HostFloatToStr, 'FMTFLOAT', cdRegister);
    Exec.RegisterDelphiFunction(@HostJoin, 'JOIN', cdRegister);
    if not Exec.LoadData(Data) then
    begin
      Error := 'LoadData: ' + string(TIFErrorToString(Exec.ExceptionCode, Exec.ExceptionString));
      Exit;
    end;
    if not Exec.RunScript then
    begin
      Error := Format('runtime: %s (riga %d, colonna %d)',
        [string(TIFErrorToString(Exec.ExceptionCode, Exec.ExceptionString)),
         0, 0]);
      Exit;
    end;
    if Exec.ExceptionCode <> erNoError then
    begin
      Error := 'runtime: ' + string(TIFErrorToString(Exec.ExceptionCode, Exec.ExceptionString));
      Exit;
    end;
    Result := True;
  finally
    Exec.Free;
  end;
end;

var
  Failures: Integer = 0;

procedure Check(const Name, Script, Expected: string; ExpectError: Boolean = False);
var
  Error: string;
  Ok: Boolean;
begin
  Ok := RunScript(Script, Error);
  if ExpectError then
  begin
    if Ok then
    begin
      Inc(Failures);
      WriteLn('FAIL ', Name, ': atteso un errore, output "', Output, '"');
    end
    else
      WriteLn('ok   ', Name, ': errore riportato -> ', Trim(Error));
  end
  else if not Ok then
  begin
    Inc(Failures);
    WriteLn('FAIL ', Name, ': ', Trim(Error));
  end
  else if Output <> Expected then
  begin
    Inc(Failures);
    WriteLn('FAIL ', Name, ': atteso "', Expected, '", ottenuto "', Output, '"');
  end
  else
    WriteLn('ok   ', Name, ': "', Output, '"');
end;

begin
  DefaultFormatSettings.DecimalSeparator := '.';
  Check('hello', 'begin Write(''ok''); end.', 'ok');
  Check('stringhe e cicli',
    'var i: Integer; s: string; begin s := ''''; for i := 1 to 5 do s := s + IntToStr(i * i) + '' ''; Write(s); end.',
    '1 4 9 16 25 ');
  Check('double per valore e risultato',
    'begin Write(FmtFloat(Half(5.0))); end.', '2.5');
  Check('FloatToStr predefinita', 'var e: Extended; begin e := 2.5; Write(FloatToStr(e / 2)); end.', '1.25');
  Check('piu'' parametri, risultato stringa',
    'begin Write(Join(''a'', ''b'', 42)); end.', 'ab42');
  Check('funzione dichiarata nello script',
    'function Fact(n: Integer): Integer; begin if n <= 1 then Result := 1 else Result := n * Fact(n - 1); end; ' +
    'begin Write(IntToStr(Fact(10))); end.', '3628800');
  Check('record e array dinamici nello script',
    'type TP = record x, y: Integer; end; var a: array of TP; i, t: Integer; ' +
    'begin SetLength(a, 3); for i := 0 to 2 do begin a[i].x := i; a[i].y := i * 10; end; ' +
    't := 0; for i := 0 to 2 do t := t + a[i].x + a[i].y; Write(IntToStr(t)); end.', '33');
  Check('try/except nello script',
    'var a, b: Integer; begin a := 1; b := 0; try a := a div b; Write(''no''); except Write(''preso''); end; end.',
    'preso');
  Check('errore di compilazione', 'begin Write(1 +); end.', '', True);
  Check('funzione non registrata', 'begin DeleteFile(''/etc/passwd''); end.', '', True);
  Check('errore di esecuzione', 'var a, b: Integer; begin a := 1; b := 0; a := a div b; end.', '', True);

  if Failures = 0 then
    WriteLn('TUTTO OK')
  else
    WriteLn(Failures, ' FALLIMENTI');
  Halt(Ord(Failures <> 0));
end.
