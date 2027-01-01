{ La bottega: un sito completo con controller compilati e viste («Model 2»): negozio e area
  riservata. Le viste (views/) usano le classi dichiarate nelle pagine. Oggetti, DAO, controller
  e indirizzi non sono scritti qui: li dichiara il file del sito, context.xml (--context).

      ./build.sh compile -m bottega
      examples/bottega/avvia.sh 8091 --dev }
program bottega;

uses
  SysUtils, pspdmain, pspmigrate, pspauth, pspjobqueue, adminconfig, fornitoreconfig, constraintcheck, bottegabeans;

begin
  { un ambiente sbagliato (parola corta, ripristino senza nome) ferma l'avvio con una riga sola,
    come un'opzione sbagliata }
  try
    LoadAdminFromEnvironment();
    { «entra con un fornitore esterno», se l'ambiente lo configura }
    LoadProviderFromEnvironment();
  except
    on E: Exception do
    begin
      WriteLn(StdErr, 'bottega: ' + E.Message);
      Halt(2);
    end;
  end;
  { la tabella dei token personali (psp_tokens) è del motore: un passo compilato, nella stessa
    numerazione dei file di migrazioni/ }
  PspAddMigrationStep('bottega', 11, '011 token', TPspTokenTableStep.Create());
  { e quella dei valori monouso (psp_once): i collegamenti per una parola nuova. La tabella
    «recuperi» del file 006 resta nelle basi nate prima, e non si usa più }
  PspAddMigrationStep('bottega', 12, '012 monouso', TPspOnceTableStep.Create());
  { e le due del secondo fattore (psp_totp, psp_totp_codes) }
  PspAddMigrationStep('bottega', 13, '013 secondo fattore', TPspTotpTableStep.Create());
  { e le due della coda dei lavori (psp_jobs, psp_job_runs), che <job-queue> di context.xml usa:
    il 014 è un file di migrazioni/ }
  PspAddMigrationStep('bottega', 15, '015 lavori', TPspJobTableStep.Create());
  { e uno del sito (constraintcheck.pas): le righe che ci sono già rispettano i vincoli che il file
    019 sta per mettere? Se no l'avvio si ferma qui e dice quali, prima di toccare le tabelle }
  PspAddMigrationStep('bottega', 18, '018 righe da vincolare', TConstraintCheckStep.Create());
  { senza il file del sito non c'è nessun indirizzo: meglio non partire }
  PspContextRequired := True;
  PspRunHttpServer('bottega');
end.
