{ Pascal Server Pages su Blaise: il server HTTP, sopra il server a fibre della libreria.

      pspd --root=CARTELLA [--port=8080] [--dev]

  Ascolta solo su 127.0.0.1, come la versione per Free Pascal: davanti va un proxy. }
program pspd;

uses
  SysUtils, StrUtils, async.fibers, Net.Tcp, Net.Http.Server, pspserver;

var
  GServer: THttpFiberServer;
  GHandler: TPspHandler;

procedure ServerFiber(Arg: Pointer);
begin
  GServer.Serve(GHandler);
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
  Port: Int;
begin
  Root := Option('root', '');
  Port := StrToIntDef(Option('port', '8080'), 0);
  if (Root = '') or (Port < 1) or (Port > 65535) then
  begin
    WriteLn('Uso: pspd --root=CARTELLA [--port=8080] [--dev]');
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
  GServer := THttpFiberServer.Create(Port);
  if not GServer.Start() then
  begin
    WriteLn('pspd: la porta ' + IntToStr(Port) + ' non è disponibile');
    Halt(1);
  end;
  if not Flag('quiet') then
    WriteLn('pspd (Blaise): http://127.0.0.1:' + IntToStr(Port) + '/  radice ' + GHandler.Root);
  SpawnFiber(@ServerFiber, nil);
  RunSchedulerMC(0);
end.
