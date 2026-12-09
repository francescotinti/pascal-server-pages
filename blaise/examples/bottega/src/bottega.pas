{ La bottega per la versione Blaise: controller compilati e viste («Model 2»). Le viste e la
  radice sono quelle di examples/bottega (src/views e www), senza modifiche; qui c'è lo stesso
  codice Pascal portato nel dialetto di Blaise: catalogo, carrello, ordine, e dell'area
  riservata l'accesso e gli ordini. Il resto dell'area riservata non è ancora portato.

      blaise/examples/bottega/build.sh
      BOTTEGA=~/.cache/psp/build/blaise-bottega/bottega examples/bottega/avvia.sh 8091 --dev }
program bottega;

uses
  pspdmain, siteconfig, adminconfig, bottegabeans;

begin
  LoadAdminFromEnvironment();
  RegisterModels();
  RegisterControllers();
  PspRunHttpServer('bottega');
end.
