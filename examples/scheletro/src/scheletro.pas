program scheletro;

{ Il punto di partenza per un sito nuovo: un quaderno di appunti, il minimo che mostra ogni pezzo.

      src/models/        gli oggetti che le viste mostrano
      src/dao/           le istruzioni SQL, e solo lì
      src/controllers/   un controller per indirizzo
      src/views/         le pagine (fuori da www: il browser non può chiederle)
      src/SiteConfig     chi è registrato con quale nome e a quale indirizzo
      www/               ciò che il browser può chiedere, e global.psp eseguito all'avvio

      ./build.sh && ./avvia.sh 8080 --dev      # http://127.0.0.1:8080/
      ./prova.sh                               # i controlli }

{$mode objfpc}{$H+}

uses
  {$ifdef unix}{$ifndef PSP_HEAPTRC}cmem,{$endif} cthreads,{$endif}
  pspmemlimit, pspdmain, SiteConfig;

begin
  RegisterModels;
  RegisterControllers;
  PspRunHttpServer('scheletro');
end.
