{ Lo scheletro di un sito: controller compilati e viste (views/), con la radice in www/.

      ./build.sh compile -m scheletro
      examples/scheletro/target/scheletro --root=examples/scheletro/www \
          --views=examples/scheletro/views --db=scheletro=FILE --port=8080 --dev }
program scheletro;

uses
  pspdmain, siteconfig, scheletrobeans;

begin
  RegisterModels();
  RegisterControllers();
  PspRunHttpServer('scheletro');
end.
