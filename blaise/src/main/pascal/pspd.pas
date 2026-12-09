{ Pascal Server Pages su Blaise: il server HTTP, con il nostro strato HTTP (psphttp) sopra le
  fibre e le connessioni TCP della libreria: una fibra per connessione.

      pspd --root=CARTELLA [--port=8080] [--max-body=KB] [--dev]

  Ascolta solo su 127.0.0.1, come la versione per Free Pascal: davanti va un proxy. }
program pspd;

uses
  SysUtils, StrUtils, async.fibers, psphttp, pspserver;

var
  GServer: TPspHttpListener;
  GHandler: TPspHandler;
  GConnections: TPspHttpConnections;

procedure ServerFiber(Arg: Pointer);
begin
  GServer.Serve();
end;

{ Il valore di --nome=valore fra gli argomenti; Default se non c'è. }
function Option(const Name, Default: string): string;
var
  Index: Int;
  Prefix: string;
begin
  Result := Default;
  Prefix := '--' + Name + '=';
  for Index := 1 to ParamCount() do
    if StartsStr(Prefix, ParamStr(Index)) then
      Result := Copy(ParamStr(Index), Length(Prefix), Length(ParamStr(Index)) - Length(Prefix));
end;

function Flag(const Name: string): Boolean;
var
  Index: Int;
begin
  Result := False;
  for Index := 1 to ParamCount() do
    if ParamStr(Index) = '--' + Name then
      Result := True;
end;

var
  Root: string;
  Port, MaxBodyKb: Int;
begin
  Root := Option('root', '');
  Port := StrToIntDef(Option('port', '8080'), 0);
  if (Root = '') or (Port < 1) or (Port > 65535) then
  begin
    WriteLn('Uso: pspd --root=CARTELLA [--port=8080] [--max-body=KB] [--dev]');
    Halt(2);
  end;
  try
    GHandler := TPspHandler.Create(Root, Flag('dev'));
  except
    on E: Exception do
    begin
      WriteLn('pspd: ' + E.Message);
      Halt(2);
    end;
  end;
  GConnections := TPspHttpConnections.Create(GHandler);
  MaxBodyKb := StrToIntDef(Option('max-body', '1024'), 0);
  if (MaxBodyKb < 1) or (MaxBodyKb > 1048576) then
  begin
    WriteLn('pspd: --max-body fra 1 e 1048576 (KB)');
    Halt(2);
  end;
  GConnections.MaxBodyBytes := MaxBodyKb * 1024;
  GServer := TPspHttpListener.Create(GConnections);
  if not GServer.Start(Port) then
  begin
    WriteLn('pspd: la porta ' + IntToStr(Port) + ' non è disponibile');
    Halt(1);
  end;
  if not Flag('quiet') then
    WriteLn('pspd (Blaise): http://127.0.0.1:' + IntToStr(Port) + '/  radice ' + GHandler.Root);
  SpawnFiber(@ServerFiber, nil);
  RunSchedulerMC(0);
end.
