{ Lo scheletro di un sito: controller compilati e viste (views/), con la radice in www/.

      ./build.sh compile -m scheletro
      examples/scheletro/target/scheletro --root=examples/scheletro/www \
          --views=examples/scheletro/views --context=examples/scheletro/context.xml \
          --db=scheletro=FILE --port=8080 --dev

  Oggetti, DAO, controller e indirizzi li dichiara il file del sito, context.xml. }
program scheletro;

uses
  pspdmain, scheletrobeans;

begin
  { senza il file del sito non c'è nessun indirizzo: meglio non partire }
  PspContextRequired := True;
  PspRunHttpServer('scheletro');
end.
