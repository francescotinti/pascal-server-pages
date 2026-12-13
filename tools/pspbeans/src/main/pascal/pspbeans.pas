{ Scrive l'unità che collega alle pagine le classi del sito (vedi src/main/pascal/pspbean.pas):

      pspbeans --unit=NOME --output=FILE unita1.pas [unita2.pas …]

  Va eseguito prima di compilare il sito, a ogni build. Esce con 1, e il motivo sull'uscita degli
  errori, se una dichiarazione non si può collegare. }
program pspbeans;

uses
  SysUtils, StrUtils, Generics.Collections, psppaths, pspbeangen;

function c_open(Path: Pointer; Flags, Mode: Int32): Int32; external name 'open';
function c_write(Descriptor: Int32; Data: Pointer; Count: Int): Int; external name 'write';
function c_close(Descriptor: Int32): Int32; external name 'close';

procedure Stop(const Message: string);
begin
  WriteLn(StdErr, 'pspbeans: ' + Message);
  Halt(1);
end;

var
  Sources: TList<TPspBeanSource>;
  Source: TPspBeanSource;
  Index, Written: Int;
  Argument, UnitName, Target, Output, Problem, Path: string;
  Descriptor: Int32;
begin
  Sources := TList<TPspBeanSource>.Create();
  UnitName := '';
  Target := '';
  for Index := 1 to ParamCount() do
  begin
    Argument := ParamStr(Index);
    if StartsStr('--unit=', Argument) then
      UnitName := Copy(Argument, 7, Length(Argument) - 7)
    else if StartsStr('--output=', Argument) then
      Target := Copy(Argument, 9, Length(Argument) - 9)
    else if StartsStr('--', Argument) then
      Stop('opzione sconosciuta: ' + Argument)
    else
    begin
      Source := TPspBeanSource.Create();
      Source.FileName := Argument;
      Source.Text := PspReadFile(Argument);
      if Source.Text = '' then
        Stop(Argument + ' non si legge o è vuoto');
      Sources.Add(Source);
    end;
  end;
  if (UnitName = '') or (Target = '') or (Sources.Count = 0) then
    Stop('uso: pspbeans --unit=NOME --output=FILE unita1.pas [unita2.pas …]');
  if not PspGenerateBeans(Sources, UnitName, Output, Problem) then
    Stop(Problem);
  { 577 = O_WRONLY, O_CREAT, O_TRUNC; 420 = rw-r--r-- }
  Path := Target + #0;
  Descriptor := c_open(Pointer(Path), 577, 420);
  if Descriptor < 0 then
    Stop('non posso scrivere ' + Target);
  Written := c_write(Descriptor, Pointer(Output), Length(Output));
  c_close(Descriptor);
  if Written <> Length(Output) then
    Stop('scrittura di ' + Target + ' non riuscita');
end.
