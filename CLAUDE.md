Leggi @doc/pascalscript.md e @doc/NEXT_SESSION.md

Risposte, documentazione, commenti nel codice e messaggi di commit sono in italiano.

A ogni iterazione di lavoro aggiorna la documentazione in `doc/`:
- `doc/HISTORY.md` — cosa è stato fatto (in cima la voce più recente);
- `doc/NEXT_SESSION.md` — attività della sessione in corso e della successiva;
- `doc/ROADMAP.md` — quando una voce viene completata, aggiunta o cambia priorità;
- `doc/pascalscript.md` — stato, formato delle pagine, cose verificate e non verificate.
- `doc/MANUALE.md` — quando cambia ciò che vede chi scrive pagine (oggetti, opzioni, regole).

## Prima di ogni commit

- `./build.sh` e i test (comandi in `doc/NEXT_SESSION.md`), poi lo stesso sul secondo interprete:
  `PASCALSCRIPT_SRC=/usr/lib64/lazarus/components/PascalScript/Source PSP_BUILD=~/.cache/psp/build/main-laz ./build.sh`
- Un test solo: `~/.cache/psp/build/main/psptests --suite=TEngineTest.DbServers --format=plain`.
- Se tocchi `src/pspdb.pas`: avvia i server di prova e imposta `PSP_TEST_PG`, `PSP_TEST_MYSQL`,
  `PSP_TEST_MYSQL8` (vedi `doc/NEXT_SESSION.md`); senza, `DbServers` passa senza provare nulla.
- Perdite di memoria: `PSP_HEAPTRC=1 PSP_BUILD=~/.cache/psp/build/heaptrc ./build.sh`, poi avvia e
  ferma `pspd`: attesi «0 unfreed memory blocks».
- Dopo `git push`: `gh run watch` sull'ultima esecuzione; l'integrazione continua usa FPC 3.2.2 e
  altre versioni dei server e delle librerie.

## Cose che fanno perdere tempo

- `./build.sh` può fallire lasciando il programma vecchio: guarda l'esito prima di provare dal vivo.
- Una procedura inserita subito dopo un `type` spezza il blocco delle dichiarazioni («BEGIN expected»):
  mettila prima del blocco o riapri `type` dopo.
- Server, download e file di prova vanno sotto `~/.cache/psp`, mai in `/tmp` (lì ci sono file di
  altri progetti da non toccare).
- Un pacchetto che manca si può scompattare senza root: `dnf download X` e `rpm2cpio X.rpm | cpio -idm`.
- Nei risultati di `ab`, «Failed requests» su pagine di lunghezza variabile non sono errori: conta
  «Non-2xx responses».
- Difetti di fcl-web e SQLdb già aggirati: l'elenco è in `doc/pascalscript.md`; un difetto nuovo va
  aggiunto lì, con il motivo anche nel codice.
