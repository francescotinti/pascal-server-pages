program bottega;

{ La bottega: lo stesso negozio di examples/emporio, costruito «Model 2».

  examples/emporio   «Model 1»: solo pagine, ogni pagina fa tutto (richiesta, base dati, HTML).
  examples/bottega   «Model 2»: controller e oggetti compilati (questo programma), e le pagine
                     di www/_viste che si limitano a mostrare ciò che ricevono.

      ./build.sh
      examples/bottega/avvia.sh            # http://127.0.0.1:8080/
      examples/bottega/prova.sh            # un acquisto completo, con i controlli }

{$mode objfpc}{$H+}

uses
  {$ifdef unix}{$ifndef PSP_HEAPTRC}cmem,{$endif} cthreads,{$endif}
  pspmemlimit, pspdmain, modello, controllori;

begin
  RegistraModello;
  RegistraControllori;
  PspRunHttpServer('bottega');
end.
