program pspfcgi;

{ Le pagine .psp servite via FastCGI, dietro nginx o Apache.

  Uso: pspfcgi [--config=FILE] [--root=CARTELLA] [--port=N] ... (le stesse opzioni di pspd)

  Ascolta su 127.0.0.1, porta 9000 se non indicata.

  LIMITE: l'implementazione FastCGI di fcl-web serve UNA richiesta alla volta per processo. Una
  pagina lenta fa aspettare tutte le altre, e avviare più processi non aiuta perché sessioni e
  Application stanno nella memoria di ciascuno. Per un sito con più visitatori contemporanei
  conviene pspd dietro un proxy HTTP (deploy/nginx.conf mostra entrambe le forme). }

{$mode objfpc}{$H+}

uses
  {$ifdef unix}{$ifndef PSP_HEAPTRC}cmem,{$endif} cthreads,{$endif}
  pspmemlimit, SysUtils, Classes, {$ifdef unix}BaseUnix, Sockets,{$endif}
  httpdefs, httproute, custfcgi, fpfcgi, pspengine, pspweb, pspserve;

{ Apre il socket in ascolto su 127.0.0.1 e lo mette sul descrittore 0, dove il protocollo FastCGI
  lo prevede e dove fcl-web lo cerca quando non gli si dà una porta. Non si usa Address/Port di
  fcl-web perché scrive l'indirizzo con i byte nell'ordine sbagliato (verificato: bind fallisce
  con EADDRNOTAVAIL), e senza indirizzo ascolterebbe su tutte le interfacce. }
procedure ListenOnStdin(Port: Integer);
var
  S: cint;
  Addr: TInetSockAddr;
  One: cint;
begin
  S := fpSocket(AF_INET, SOCK_STREAM, 0);
  if S < 0 then
    raise Exception.Create('impossibile creare il socket');
  One := 1;
  fpSetSockOpt(S, SOL_SOCKET, SO_REUSEADDR, @One, SizeOf(One));
  FillChar(Addr, SizeOf(Addr), 0);
  Addr.sin_family := AF_INET;
  Addr.sin_port := htons(Port);
  Addr.sin_addr := StrToNetAddr('127.0.0.1');
  if fpBind(S, @Addr, SizeOf(Addr)) <> 0 then
    raise Exception.CreateFmt('porta %d non disponibile (errore %d)', [Port, SocketError]);
  if fpListen(S, 64) <> 0 then
    raise Exception.CreateFmt('listen sulla porta %d fallita (errore %d)', [Port, SocketError]);
  if S <> 0 then
  begin
    if fpDup2(S, 0) < 0 then
      raise Exception.Create('impossibile preparare il descrittore 0');
    fpClose(S);
  end;
end;

type
  TStopper = class
    procedure Stop;
  end;

{ Il ciclo di accettazione di fcl-web non si può interrompere da fuori: a richieste finite e
  sessioni salvate (lo ha già fatto chi chiama) il processo esce da qui. }
procedure TStopper.Stop;
begin
  Halt(0);
end;

var
  Server: TPspServer;
  Args: TStringList;
  Stopper: TStopper;
begin
  Args := nil;
  try
    Args := PspCollectArgs;
    Server := TPspServer.Create(Args, 9000);
  except
    on E: Exception do
    begin
      WriteLn(StdErr, E.Message);
      WriteLn(StdErr, 'Uso: pspfcgi ', PspOptionsHelp);
      Halt(2);
    end;
  end;
  Args.Free;
  Stopper := TStopper.Create;
  HTTPRouter.RegisterRoute('/*', @Server.Handler.Handle, True);
  try
    ListenOnStdin(Server.Port);
  except
    on E: Exception do
    begin
      WriteLn(StdErr, 'pspfcgi: ', E.Message);
      Halt(1);
    end;
  end;
  Application.Initialize;
  if not Server.Handler.Quiet then
    WriteLn(StdErr, 'pspfcgi: FastCGI su 127.0.0.1:', Server.Port, '  radice ', Server.Handler.Root);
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
