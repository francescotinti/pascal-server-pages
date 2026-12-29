{ Un sito vuoto da cui partire: una pagina (www/index.psp) e un controller (/hello).

      ./build.sh compile -m starter
      examples/starter/run.sh 8080 --dev

  Gli indirizzi dei controller li dichiara il file del sito, context.xml. }
program starter;

uses
  pspdmain, starterbeans;

begin
  { senza il file del sito non c'è nessun indirizzo: meglio non partire }
  PspContextRequired := True;
  PspRunHttpServer('starter');
end.
