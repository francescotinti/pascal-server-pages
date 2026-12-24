{ Le prove dal vivo di pspd: avviano il server compilato sulle pagine di un sito e gli chiedono ciò che
  chiederebbe un visitatore. Partono solo con LIVETEST=1 (./build.sh livetest): senza, questo programma
  dice che le ha saltate, così una build normale non avvia server. }
program TestRunner;

uses
  blaise.testing,
  testclient,
  emporio.livetests;

begin
  Halt(RunLiveTests());
end.
