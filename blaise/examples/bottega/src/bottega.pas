{ La bottega per la versione Blaise: controller compilati e viste («Model 2»). Le viste e la
  radice sono quelle di examples/bottega (src/views e www), senza modifiche; qui c'è lo stesso
  codice Pascal portato nel dialetto di Blaise, tutto: negozio e area riservata. Una modifica
  a examples/bottega/src va ripetuta qui.

      blaise/examples/bottega/build.sh
      BOTTEGA=~/.cache/psp/build/blaise-bottega/bottega examples/bottega/avvia.sh 8091 --dev }
program bottega;

uses
  SysUtils, pspdmain, siteconfig, adminconfig, bottegabeans;

begin
  { un ambiente sbagliato (parola corta, ripristino senza nome) ferma l'avvio con una riga sola,
    come un'opzione sbagliata }
  try
    LoadAdminFromEnvironment();
  except
    on E: Exception do
    begin
      WriteLn(StdErr, 'bottega: ' + E.Message);
      Halt(2);
    end;
  end;
  RegisterModels();
  RegisterControllers();
  PspRunHttpServer('bottega');
end.
