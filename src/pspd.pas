program pspd;

{ Server delle pagine .psp: fcl-web con server HTTP incorporato.

  Uso: pspd [--root=CARTELLA] [--port=N] [--dev] [--no-cache] [--quiet]
            [--time-limit=MS] [--memory-limit=MB] [--max-request=KB] [--max-fields=N]
            [--max-sessions=N] [--trust-proxy] [--log=FILE]

  Ascolta solo su 127.0.0.1. Serve le pagine .psp e i file statici di tipo noto sotto la radice.
  Senza --dev gli errori delle pagine vanno solo su stderr e il client riceve un 500 generico. }

{$mode objfpc}{$H+}

uses
  { cmem per primo: con il gestore di memoria predefinito di FPC un blocco ancora vivo trattiene
    l'intero pezzo di heap del thread che l'ha allocato (misurato: 128 KB per sessione). }
  {$ifdef unix}cmem, cthreads,{$endif}
  pspmemlimit, SysUtils, Classes, httpdefs, httproute, fphttpapp, pspengine, pspweb;

const
  Usage = 'Uso: pspd [--root=CARTELLA] [--port=N] [--dev] [--no-cache] [--quiet] ' +
    '[--time-limit=MS] [--memory-limit=MB] [--max-request=KB] [--max-fields=N] ' +
    '[--max-sessions=N] [--trust-proxy] [--log=FILE]';

function ArgValue(const Arg, Name: string; out Value: string): Boolean;
begin
  Result := Copy(Arg, 1, Length(Name) + 1) = Name + '=';
  if Result then
    Value := Copy(Arg, Length(Name) + 2, MaxInt);
end;

var
  Handler: TPspWebHandler;
  I, Port: Integer;
  V, Root: string;
begin
  Root := GetCurrentDir;
  for I := 1 to ParamCount do
    if ArgValue(ParamStr(I), '--root', V) then
      Root := V;
  try
    Handler := TPspWebHandler.Create(Root);
  except
    on E: Exception do
    begin
      WriteLn(StdErr, E.Message);
      Halt(2);
    end;
  end;
  Port := 8080;
  for I := 1 to ParamCount do
  begin
    if ArgValue(ParamStr(I), '--root', V) then
      Continue
    else if ArgValue(ParamStr(I), '--port', V) then
      Port := StrToInt(V)
    else if ArgValue(ParamStr(I), '--time-limit', V) then
      Handler.Engine.TimeLimitMs := StrToInt(V)
    else if ArgValue(ParamStr(I), '--memory-limit', V) then
      Handler.Engine.MemoryLimit := PtrInt(StrToInt(V)) * 1024 * 1024
    else if ArgValue(ParamStr(I), '--max-request', V) then
      Handler.MaxRequestBytes := Int64(StrToInt(V)) * 1024
    else if ArgValue(ParamStr(I), '--max-fields', V) then
      Handler.MaxFields := StrToInt(V)
    else if ArgValue(ParamStr(I), '--max-sessions', V) then
      Handler.Engine.MaxSessions := StrToInt(V)
    else if ArgValue(ParamStr(I), '--log', V) then
      Handler.OpenLog(V)
    else if ParamStr(I) = '--trust-proxy' then
      Handler.TrustProxy := True
    else if ParamStr(I) = '--no-cache' then
      Handler.Engine.CacheEnabled := False
    else if ParamStr(I) = '--dev' then
      Handler.DevMode := True
    else if ParamStr(I) = '--quiet' then
      Handler.Quiet := True
    else
    begin
      WriteLn(StdErr, Usage);
      Halt(2);
    end;
  end;
  HTTPRouter.RegisterRoute('/*', @Handler.Handle, True);
  Application.Address := '127.0.0.1';
  Application.Port := Port;
  Application.Threaded := True;
  Application.Initialize;
  if not Handler.Quiet then
    WriteLn('pspd: http://127.0.0.1:', Port, '/  radice ', Handler.Root,
      '  cache ', BoolToStr(Handler.Engine.CacheEnabled, 'attiva', 'disattivata'),
      '  limiti ', Handler.Engine.TimeLimitMs, ' ms / ',
      Handler.Engine.MemoryLimit div (1024 * 1024), ' MB',
      BoolToStr(Handler.DevMode, '  [sviluppo: errori mostrati al client]', ''));
  Application.Run;
end.
