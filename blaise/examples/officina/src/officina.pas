{ L'officina: la bottega (examples/bottega) copiata per intero, solo per Blaise. Controller
  compilati e viste («Model 2») come là, ma le viste e la radice sono sue (src/views e www)
  perché usano le classi dichiarate nelle pagine, che la versione per Free Pascal non ha.

      blaise/examples/officina/build.sh
      blaise/examples/officina/avvia.sh 8094 --dev }
program officina;

uses
  SysUtils, pspdmain, siteconfig, adminconfig, officinabeans;

begin
  { un ambiente sbagliato (parola corta, ripristino senza nome) ferma l'avvio con una riga sola,
    come un'opzione sbagliata }
  try
    LoadAdminFromEnvironment();
  except
    on E: Exception do
    begin
      WriteLn(StdErr, 'officina: ' + E.Message);
      Halt(2);
    end;
  end;
  RegisterModels();
  RegisterControllers();
  PspRunHttpServer('officina');
end.
