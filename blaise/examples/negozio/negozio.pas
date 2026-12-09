{ Esempio per la versione Blaise: un server di pagine con due oggetti propri. È pspd con una riga
  in più; negoziobeans la scrive tools/pspbeans da carrello.pas (vedi build.sh qui accanto).

      blaise/examples/negozio/build.sh
      ~/.cache/psp/build/blaise-negozio/negozio --root=examples/negozio/www --port=8080 --dev }
program negozio;

uses
  pspdmain, carrello, negoziobeans;

begin
  RegistraNegozio();
  PspRunHttpServer('negozio');
end.
