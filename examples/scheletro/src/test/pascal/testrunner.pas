{ Le prove dal vivo dello scheletro: avviano il programma compilato e gli chiedono ciò che chiederebbe
  un visitatore. Partono solo con LIVETEST=1 (./build.sh livetest): senza, questo programma dice che
  le ha saltate, così una build normale non avvia server. }
program TestRunner;

uses
  blaise.testing,
  testclient,
  scheletro.livetests;

begin
  Halt(RunLiveTests());
end.
