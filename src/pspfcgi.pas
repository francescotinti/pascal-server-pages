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
  pspmemlimit, pspfcgimain;

begin
  PspRunFcgiServer;
end.
