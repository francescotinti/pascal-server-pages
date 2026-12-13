{ Lo scheletro di un sito per la versione Blaise: controller compilati e viste. Le viste e la
  radice sono quelle di examples/scheletro (src/views e www), senza modifiche; qui c'è lo stesso
  codice Pascal portato nel dialetto di Blaise.

      blaise/examples/scheletro/build.sh
      ~/.cache/psp/build/blaise-scheletro/scheletro --root=examples/scheletro/www \
          --views=examples/scheletro/src/views --db=scheletro=FILE --port=8080 --dev }
program scheletro;

uses
  pspdmain, siteconfig, scheletrobeans;

begin
  RegisterModels();
  RegisterControllers();
  PspRunHttpServer('scheletro');
end.
