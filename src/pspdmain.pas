unit pspdmain;

{ Il programma pspd come procedura: un server con oggetti propri (pspbean) è un programma di
  poche righe che registra i suoi oggetti e poi chiama PspRunHttpServer. Vedi doc/OGGETTI.md. }

{$mode objfpc}{$H+}

interface

{ Legge le opzioni dalla riga di comando, serve finché non arriva SIGTERM o SIGINT, poi
  ritorna. Con opzioni sbagliate termina il programma con codice 2. Name è il nome mostrato nei
  messaggi. }
procedure PspRunHttpServer(const Name: string = 'pspd');

implementation

uses
  SysUtils, Classes, httpdefs, httproute, fphttpapp, ssockets, pspengine, pspweb, pspserve;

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

procedure PspRunHttpServer(const Name: string);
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
      WriteLn(StdErr, 'Uso: ', Name, ' ', PspOptionsHelp);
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
    WriteLn(Name, ': http://127.0.0.1:', Server.Port, '/  radice ', Server.Handler.Root,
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
end;

end.
