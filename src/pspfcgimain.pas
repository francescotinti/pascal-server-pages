unit pspfcgimain;

{ Il programma pspfcgi come procedura, come pspdmain per pspd: un server FastCGI con oggetti
  propri (pspbean) registra i suoi oggetti e poi chiama PspRunFcgiServer. Vedi doc/OGGETTI.md. }

{$mode objfpc}{$H+}

interface

{ Legge le opzioni dalla riga di comando e serve finché non arriva SIGTERM o SIGINT; a quel
  punto, finite le richieste e salvate le sessioni, termina il processo (non ritorna). Con
  opzioni sbagliate termina con codice 2. Name è il nome mostrato nei messaggi. }
procedure PspRunFcgiServer(const Name: string = 'pspfcgi');

implementation

uses
  SysUtils, Classes, {$ifdef unix}BaseUnix, Sockets,{$endif}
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

procedure PspRunFcgiServer(const Name: string);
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
      WriteLn(StdErr, 'Uso: ', Name, ' ', PspOptionsHelp);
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
      WriteLn(StdErr, Name, ': ', E.Message);
      Halt(1);
    end;
  end;
  Application.Initialize;
  if not Server.Handler.Quiet then
    WriteLn(StdErr, Name, ': FastCGI su 127.0.0.1:', Server.Port, '  radice ', Server.Handler.Root);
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
