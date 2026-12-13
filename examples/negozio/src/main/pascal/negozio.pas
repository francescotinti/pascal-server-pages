{ Un server di pagine con due oggetti propri. È pspd con una riga in più; negoziobeans (in generated/)
  la scrive tools/pspbeans da carrello.pas: lo fa build.sh, nella radice del repository.

      ./build.sh compile -m negozio
      examples/negozio/target/negozio --root=examples/negozio/www --port=8080 --dev }
program negozio;

uses
  pspdmain, carrello, negoziobeans;

begin
  RegistraNegozio();
  PspRunHttpServer('negozio');
end.
