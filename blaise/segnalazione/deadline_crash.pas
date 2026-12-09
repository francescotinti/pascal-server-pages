{ A minimal TCP server on fibers: every connection reads one request with a read deadline and
  answers a fixed HTTP response. Under load on several cores it should simply keep answering.
  Usage: ./deadline_crash PORT READ_TIMEOUT_MS [WORKERS]      (READ_TIMEOUT_MS 0 = no deadline)
  Load:  ab -q -n 300000 -c 20 http://127.0.0.1:PORT/ }
program deadline_crash;
uses SysUtils, async.fibers, Net.Sockets, Net.Tcp;
type
  THandler = class(IConnHandler)
  public
    TimeoutMs: Int64;
    procedure Handle(AConn: TTcpConn);
  end;
var
  Server: TTcpServer;
  Handler: THandler;
procedure THandler.Handle(AConn: TTcpConn);
var
  Line: string;
begin
  AConn.ReadTimeoutMs := TimeoutMs;
  AConn.WriteTimeoutMs := TimeoutMs;
  while AConn.ReadLine(Line) do
    if Line = '' then
      Break;
  AConn.Write('HTTP/1.0 200 OK' + #13#10 + 'Content-Length: 2' + #13#10 + 'Connection: close' + #13#10 + #13#10 + 'ok');
  AConn.Close();
end;
procedure Main(Arg: Pointer);
begin
  Server.Serve(Handler);
end;
begin
  Server := TTcpServer.Create(UInt16(StrToIntDef(ParamStr(1), 8299)));
  Handler := THandler.Create();
  Handler.TimeoutMs := StrToIntDef(ParamStr(2), 2000);
  if not Server.Start() then
  begin
    WriteLn('cannot listen');
    Halt(2);
  end;
  SpawnFiber(@Main, nil);
  RunSchedulerMC(StrToIntDef(ParamStr(3), 0));
end.
