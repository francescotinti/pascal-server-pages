{ Le prove dal vivo di pspd: avviano il server compilato sulle pagine di un sito e gli chiedono ciò che
  chiederebbe un visitatore (emporio.livetests: l'acquisto di prova; server.livetests: il server intero).
  Partono solo con LIVETEST=1 (./build.sh livetest): senza, questo programma dice che le ha saltate, così
  una build normale non avvia server. Con SNAPSHOT=1 ci sono anche le risposte registrate
  (server.snapshots, ./build.sh snapshot, che lancia solo quelle). }
program TestRunner;

uses
  blaise.testing,
  testclient,
  emporio.livetests,
  server.livetests,
  server.snapshots;

begin
  Halt(RunLiveTests());
end.
