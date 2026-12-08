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
  pspmemlimit, pspdmain;

begin
  PspRunHttpServer;
end.
