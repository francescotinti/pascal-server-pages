program pspd;

{ Server delle pagine .psp: fcl-web con server HTTP incorporato, un thread per connessione.

  Uso: pspd [--config=FILE] [--root=CARTELLA] [--port=N] [--dev] [--no-cache] [--quiet]
            [--time-limit=MS] [--memory-limit=MB] [--max-request=KB] [--max-fields=N]
            [--max-sessions=N] [--trust-proxy] [--log=FILE] [--sessions=FILE]

  Ascolta solo su 127.0.0.1: in produzione sta dietro un proxy (vedi deploy/nginx.conf).
  Serve le pagine .psp e i file statici di tipo noto sotto la radice. Senza --dev gli errori
  delle pagine vanno solo su stderr e il client riceve un 500 generico (o 500.psp, se c'è).
  SIGTERM e SIGINT: le richieste in corso finiscono, le sessioni vengono salvate, poi esce. }

{$mode objfpc}{$H+}

uses
  { cmem per primo: con il gestore di memoria predefinito di FPC un blocco ancora vivo trattiene
    l'intero pezzo di heap del thread che l'ha allocato (misurato: 128 KB per sessione).
    PSP_HEAPTRC serve solo alla ricerca di perdite di memoria (build.sh). }
  {$ifdef unix}{$ifndef PSP_HEAPTRC}cmem,{$endif} cthreads,{$endif}
  pspmemlimit, SysUtils, Classes, httpdefs, httproute, fphttpapp, ssockets, pspengine, pspweb, pspserve;

type
  TStopper = class
    procedure Stop;
  end;

{ Terminate ferma il ciclo di accettazione solo alla connessione successiva, e la connessione
  finta che fcl-web apre da sé va a "localhost", che può risolversi in ::1 dove non ascoltiamo
  (verificato: il processo restava in accept). La apriamo noi all'indirizzo giusto. }
procedure TStopper.Stop;
begin
  Application.Terminate;
  try
    TInetSocket.Create('127.0.0.1', Application.Port).Free;
  except
    { se la connessione fallisce il server ha già smesso di ascoltare }
  end;
end;

var
  Server: TPspServer;
  Args: TStringList;
  Stopper: TStopper;
begin
  Args := nil;
  try
    Args := PspCollectArgs;
    Server := TPspServer.Create(Args, 8080);
  except
    on E: Exception do
    begin
      WriteLn(StdErr, E.Message);
      WriteLn(StdErr, 'Uso: pspd ', PspOptionsHelp);
      Halt(2);
    end;
  end;
  Args.Free;
  Stopper := TStopper.Create;
  Server.Handler.Streaming := True;
  HTTPRouter.RegisterRoute('/*', @Server.Handler.Handle, True);
  Application.Address := '127.0.0.1';
  Application.Port := Server.Port;
  Application.Threaded := True;
  Application.Initialize;
  if not Server.Handler.Quiet then
    WriteLn('pspd: http://127.0.0.1:', Server.Port, '/  radice ', Server.Handler.Root,
      '  cache ', BoolToStr(Server.Handler.Engine.CacheEnabled, 'attiva', 'disattivata'),
      '  limiti ', Server.Handler.Engine.TimeLimitMs, ' ms / ',
      Server.Handler.Engine.MemoryLimit div (1024 * 1024), ' MB',
      BoolToStr(Server.Handler.DevMode, '  [sviluppo: errori mostrati al client]', ''));
  { un errore del ciclo del server (porta occupata, socket guasto) deve far uscire il processo
    con un codice d'errore, non lasciarlo vivo senza servire: ci pensa chi lo sorveglia (systemd) }
  Application.StopOnException := True;
  Application.ExceptionExitCode := 1;
  Server.Start(@Stopper.Stop);
  Application.Run;
  Server.Finish;
  Server.Free;
  Stopper.Free;
end.
