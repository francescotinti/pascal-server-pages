{ Il programma dei test della bottega fa due cose. Senza altro stampa le regole del sito con ingressi
  fissati (regole.pas): è l'uscita che server.snapshots.pas pretende. Con LIVETEST=1 fa le prove dal vivo
  (bottega.livetests.pas; bottega.servertests.pas sui server delle basi, se ne è dato uno): avvia il
  programma compilato e gli chiede ciò che chiederebbe un visitatore;
  si lanciano con ./build.sh livetest -m bottega, che ne pretende il conto. }
program TestRunner;

uses
  SysUtils,
  blaise.testing,
  testclient,
  regole,
  bottega.livetests,
  bottega.servertests;

begin
  if GetEnvironmentVariable('LIVETEST') = '1' then
    Halt(RunLiveTests());
  PrintRules();
end.
