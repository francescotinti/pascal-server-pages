program bottega;

{ La bottega: lo stesso negozio di examples/emporio, costruito «Model 2» (Model, View,
  Controller, come in Spring MVC con le JSP).

      src/models/        gli oggetti che le viste mostrano: dati e regole, niente SQL
      src/dao/           l'accesso ai dati: le query, e solo lì; riempiono i model
      src/controllers/   un controller per indirizzo: legge la richiesta, chiede ai DAO,
                         sceglie la vista
      src/views/         le pagine: mostrano gli oggetti, non interrogano la base e non decidono
      src/BottegaConfig  chi è registrato con quale nome e a quale indirizzo
      src/controllers/admin/   l'area riservata /admin: accesso, ordini, prodotti, foto
      www/               solo ciò che il browser può chiedere: stile, script, codice d'avvio

      ./build.sh
      examples/bottega/avvia.sh            # http://127.0.0.1:8080/
      examples/bottega/prova.sh            # un acquisto completo, con i controlli }

{$mode objfpc}{$H+}

uses
  {$ifdef unix}{$ifndef PSP_HEAPTRC}cmem,{$endif} cthreads,{$endif}
  pspmemlimit, SysUtils, pspdmain, BottegaConfig, AdminConfig;

begin
  { un ambiente sbagliato (parola corta, ripristino senza nome) ferma l'avvio con una riga sola,
    come un'opzione sbagliata: l'eccezione non deve arrivare fin fuori dal programma }
  try
    LoadAdminFromEnvironment;
  except
    on E: Exception do
    begin
      WriteLn(StdErr, 'bottega: ', E.Message);
      Halt(2);
    end;
  end;
  RegisterModels;
  RegisterControllers;
  PspRunHttpServer('bottega');
end.
