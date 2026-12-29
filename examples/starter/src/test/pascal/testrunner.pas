{ Le prove dal vivo del sito: avviano il programma compilato e gli chiedono ciò che chiederebbe un
  visitatore. Partono solo con LIVETEST=1: senza, questo programma dice che le ha saltate, così una
  build normale non avvia server. }
program TestRunner;

uses
  blaise.testing,
  testclient,
  starter.livetests;

begin
  Halt(RunLiveTests());
end.
