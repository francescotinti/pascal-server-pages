{ La bottega: un sito completo con controller compilati e viste («Model 2»): negozio e area
  riservata. Le viste (views/) usano le classi dichiarate nelle pagine.

      ./build.sh compile -m bottega
      examples/bottega/avvia.sh 8091 --dev }
program bottega;

uses
  SysUtils, pspdmain, siteconfig, adminconfig, bottegabeans;

begin
  { un ambiente sbagliato (parola corta, ripristino senza nome) ferma l'avvio con una riga sola,
    come un'opzione sbagliata }
  try
    LoadAdminFromEnvironment();
  except
    on E: Exception do
    begin
      WriteLn(StdErr, 'bottega: ' + E.Message);
      Halt(2);
    end;
  end;
  RegisterModels();
  RegisterControllers();
  PspRunHttpServer('bottega');
end.
