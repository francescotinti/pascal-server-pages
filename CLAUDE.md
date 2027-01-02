# Pascal Server Pages

HTML con blocchi di Pascal (`<% … %>`) eseguiti sul server: le pagine `.psp` funzionano come le ASP. Il progetto è
scritto per il compilatore Blaise e si compila e si prova con PasBuild (un aggregatore a moduli, come un progetto
Maven multi-modulo). Repository pubblico, ramo `main`, licenza MIT.
Risposte, documentazione, commenti nel codice e messaggi di commit sono in italiano. Fa eccezione `README.md`, la
pagina iniziale su GitHub, in inglese: il testo italiano è `README.it.md` e i due si cambiano insieme. `doc/en/` ha la
traduzione di `MANUALE.md`, `OGGETTI.md` e `TECNICO.md` (`MANUAL.md`, `OBJECTS.md`, `TECHNICAL.md`), e delle loro
cartelle (`oggetti/` è `en/objects/`, `tecnico/` è `en/technical/`, file per file): chi cambia un file cambia anche la traduzione, nello stesso commit.

La versione per Free Pascal (interprete Pascal Script, fcl-web, SQLdb) sta sul ramo `fpc` (tag `fpc-ultima`), con la
sua documentazione: lì solo correzioni di difetti, e solo se servono. Nulla di `main` va tenuto allineato con lei.

Attività aperte: @doc/NEXT_SESSION.md

Le scelte aperte, le cose non provate e l'elenco per Active Mind sono in `doc/DA_DECIDERE.md`, che non si carica da
solo: aprilo quando si sceglie che cosa fare dopo, quando l'utente decide una scelta aperta (la voce si toglie o
si aggiorna lì) e per aggiungerne una nuova.

## Documentazione: leggi solo ciò che serve al compito

- `doc/TECNICO.md` — riferimento tecnico: struttura, comandi, unità del motore, opzioni del server, formato delle
  pagine, oggetti, sicurezza. **Aprilo prima di toccare `motore/`.** È anche l'indice di `doc/tecnico/`, un file
  per argomento, da aprire prima di toccare quella parte: `interprete.md`, `http.md`, `stato-e-lavori.md`,
  `registri.md`, `sessioni-e-file.md` (anche i validatori), `posta.md`, `dati.md`, `prove.md` (`testclient`,
  server di prova), `blaise-difetti.md`, `non-verificato.md`.
- `doc/MANUALE.md` — guida per chi scrive pagine.
- `doc/OGGETTI.md` — classi Pascal rese disponibili alle pagine (`pspbean`): aprilo prima di toccare `pspbean.pas`
  o di aggiungere un oggetto. È anche l'indice di `doc/oggetti/`, un file per argomento: `programma.md` (dispatcher,
  azioni: prima di `pspdispatch.pas`), `controller.md`, `moduli-e-tabelle.md`, `dao.md` e
  `dao-mappatura-e-query.md` (il DAO generico), `file-del-sito.md` (prima di `pspcontext.pas`),
  `autenticazione.md` (`TPspAuth`), `bottega.md`.
- `doc/howto/` — tredici guide «come si fa», una per compito, col corrispondente in Spring o Hibernate e il
  codice preso dai siti d'esempio (indice: `README.md`; traduzione in `doc/en/howto/`, file per file): se cambia
  il codice di un esempio citato lì, o un comando, la guida si aggiorna.
- `doc/BLAISE.md` — come si scrive per Blaise (dialetto, nomi che mancano, cose da non usare): aprilo prima di
  scrivere Pascal.
- `doc/ESTRAZIONE_DB.md` — i driver delle basi di dati sono nella libreria `basedb`, un progetto PasBuild a sé
  (repository `francescotinti/basedb`): che cosa sta dove, come si collega. Aprilo prima di toccare `pspdb.pas` o
  la libreria.
- `doc/PRESTAZIONI.md` — misure storiche dei due compilatori (lo script che le rifà è sul ramo `fpc`).
- `doc/ROADMAP.md` — piano e priorità.
- `doc/FONTI.md` — collegamenti e sorgenti da consultare, con la loro utilità.
- `doc/CONFRONTO.md` — dove siamo rispetto a Spring Boot, Rails, Django, Laravel, ASP.NET Core e Phoenix, su dieci
  punti, con le fonti (2026-12-25): da riaprire quando si sceglie che cosa fare dopo; la nostra riga si aggiorna
  quando una voce cambia.
- `doc/CONFRONTO_HIBERNATE_SPRING.md` — dove siamo rispetto ai due progetti a cui ci ispiriamo, capitolo per
  capitolo dei loro riferimenti (Hibernate ORM 7.4, Spring Framework 7.1; 2026-12-29), col quickstart di Spring
  rifatto: da riaprire per scegliere le tappe; una voce che cambia si aggiorna lì.
- `doc/HISTORY.md` — cronologia, misure, motivi delle scelte, dal 25 dicembre 2026: solo se serve sapere perché o
  quando. Le voci più vecchie sono in `doc/storia/`, un file per periodo (l'elenco è in cima a `HISTORY.md`).
- `doc/NOTE_TAPPE.md` — archivio: le note di ogni tappa finita fino al 2026-12-25 (scelte, cose da sapere,
  cose non provate), com'erano in `NEXT_SESSION.md`. Non si aggiorna.

A ogni iterazione di lavoro aggiorna: `HISTORY.md` (voce nuova in cima: è lì che va il racconto),
`NEXT_SESSION.md` (solo ciò che resta da fare; una scelta nuova per l'utente va in `DA_DECIDERE.md`), `ROADMAP.md` (voci completate o cambiate),
`TECNICO.md` e i file di `tecnico/` (solo lo stato attuale, senza storia), `MANUALE.md` (se cambia ciò che vede chi scrive
pagine). Una fonte nuova va in `FONTI.md`, non in `HISTORY.md`.

## Struttura

`project.xml` nella radice è l'aggregatore (`pom`). Un modulo fa un solo programma; i prodotti stanno nella
`target/` di ogni modulo (PasBuild non li mette altrove). Sorgenti in `src/main/pascal`, test in `src/test/pascal`.

- `motore/` — la libreria `psp`, coi 325 test. In `motore/src/main/pascal`: `psptranslate.pas` pagina → script ·
  `pspscript.pas` interprete · `pspengine.pas` compilazione, cache, oggetti delle pagine · `pspsession.pas` sessioni (`pspsessiondb.pas`, `pspsessionredis.pas`: nella base di dati, in Redis; `pspredis.pas` il cliente Redis, senza dipendenze dal motore) ·
  `psphttp.pas`, `pspserver.pas`, `pspdmain.pas` HTTP e corpo del server (`pspconfig.pas` opzioni; `pspcache.pas` validatori, 304 e scelta della compressione, senza dipendenze dal motore; `pspstatus.pas` lo stato di salute e le misure sulla porta di `--status-port`, `pspmetrics.pas` i conti, senza dipendenze dal motore; `pspjobs.pas` i lavori in sottofondo e a orario del sito, `<job>` e `TPspJob`, `pspjobqueue.pas` la loro coda nella base, tabella `psp_jobs`) · `pspdb.pas` dati,
  sopra `basedb` · `psppaths.pas` percorso → file · `pspmail.pas` posta (sopra `mailkit`) · `pspmultipart.pas`, `pspupload.pas` moduli
  con file · `pspjsonbody.pas` corpo JSON delle richieste · `pspproblem.pas` errori in JSON · `psplog.pas` registri del server (logger `psp.…`, `--log`, `--log-config`), sopra `logkit` (`psplogdb.pas`: gli appender `Database`, sopra `basedb`) · `pspmigrate.pas` migrazioni dello schema (`--migrations`), sopra `migrationsdb` · `pspimage.pas`, `pspimageinfo.pas`, `pspgd.pas` foto caricate (libgd, TurboJPEG) · `pspbean.pas` oggetti
  del sito, controller, intercettori · `pspbeangen.pas` il generatore · `pspdispatch.pas` dispatcher e azioni · `pspcontext.pas` il file del sito (`--context`, XML: oggetti, DAO e
  servizi iniettati, indirizzi, formati e regole dei moduli, entità) ·
  `pspform.pas`, `psptable.pas`, `pspdao.pas`, `pspjson.pas` modulo, tabella, base dei DAO, JSON · `psporm.pas` il DAO generico (`TPspEntityDao`: lo strato sopra la libreria `pasbernate`), `pspmapping.pas` come una classe sta in una tabella (metodo `Mapping`, `<entity>`; senza dipendenze dal motore) ·
  `psppassword.pas`, `pspratelimit.pas` · `pspauth.pas` chi è entrato (`TPspAuth`, che il sito deriva), `psptotp.pas` i codici a tempo del secondo fattore, `pspqr.pas` i codici QR, `pspoidc.pas` il cliente OpenID Connect («entra con un fornitore esterno»), `pspjwt.pas` i JWT in lettura · `pspnumber.pas`, `pspformat.pas`, `pspdate.pas` (le date di Blaise nelle pagine), `pspvalid.pas` (i controlli sui valori: validatori per nome, formati del sito, testi dei rifiuti; sopra `validator`), `psprules.pas` (le regole dei campi dichiarate una volta: nella classe, metodo `Rules`, o nel file del sito, `<rules>`),
  `psputil.pas`, `psplock.pas`, `psputf8.pas` (il testo di una richiesta è UTF-8 valido e senza zeri? se no 400; senza dipendenze dal motore) · `pspstdbeans.pas` è scritto dal generatore (non a mano).
- `pspd/` — il server delle pagine (`pspd/target/pspd`).
- `testclient/` — la libreria delle prove dal vivo in Pascal (in inglese, 22 test suoi; `testclient/README.md`): avvia il
  programma compilato, gli parla in HTTP con cookie e moduli, dice atteso e ottenuto. La usano lo scheletro
  (`examples/scheletro/src/test/pascal`) l'emporio (`pspd/src/test/pascal`) e la bottega (`examples/bottega/src/test/pascal`, dove il `TestRunner` senza `LIVETEST=1` stampa le regole per le risposte registrate) e il server (`pspd/src/test/pascal/server.livetests.pas`, 157 verifiche: era `prova.sh`; `server.snapshots.pas`, le risposte registrate: era `confronta.sh`).
- `tools/pspbeans/` — il generatore degli oggetti del sito; `tools/livetest.sh` (lancia un programma di prove dal vivo e ne pretende il conto delle verifiche; scrive le misure di memoria in `~/.cache/psp/memory-checks.log`), `tools/snapshot.sh` (lo stesso per le risposte registrate: il conto dipende dai server delle basi indicati); `folder_letters.py`, `table_rows.py` (lettere di una cartella e righe di una base, per le risposte registrate della bottega); `tools/relay_finto.py`, `leggi_lettera.py`, `protocollo.py`, `silenzio.py`, `ascolta.py`, `raccogli_http.py`,
  `fornitore_finto.py` (prove; l'ultimo è un fornitore OpenID Connect finto), `codice.py` (il codice a tempo di un utente, per gli script di prova), `traduci.py` (porta un'unità da Free Pascal). `toolchain.sh` scarica Blaise, PasBuild, `basedb`, `migrationsdb`, `pasbernate`, `authdb`, `logkit`, `validator` e `mailkit` ai
  commit di `toolchain.version`.
- `examples/emporio` — sito di sole pagine («Model 1»), eseguito da `pspd`; l'acquisto di prova è in
  `pspd/src/test/pascal/emporio.livetests.pas` (57 verifiche; `./build.sh livetest -m pspd` le fa con le 157 del server).
- `examples/starter` — il sito vuoto (una pagina, un controller `/hello`, senza base; nomi in inglese, `run.sh`,
  5 verifiche): `tools/new-site.sh CARTELLA [NOME]` ne fa un sito fuori dal repository col suo `build.sh`
  (`tools/new-site/`). Se cambia lo starter, riprovare lo script (i suoi `sed` cercano i nomi dello starter).
- `examples/negozio`, `examples/scheletro`, `examples/bottega` — moduli con oggetti propri: `src/main/pascal`
  (`models/`, `dao/` (SQL solo lì), `controllers/`, `services/` nella bottega (i controlli dello stato di salute, i lavori in sottofondo: si vedono in `/admin/lavori`; `TProductService`, il servizio con le transazioni dichiarate; `TSummaryService`, il riepilogo delle vendite in sola lettura, con `group by` e sottoquery), `generated/`), `views/` e `www/` accanto; in bottega e
  scheletro `context.xml` (il file del sito, `--context`) dichiara oggetti, DAO iniettati, indirizzi e la
  cartella `migrazioni/` (lo schema: file SQL numerati; un cambio è un file nuovo, quelli applicati non si toccano). La bottega è il sito
  completo («Model 2», area riservata, classi nelle viste, dispatcher e azioni; `avvia.sh 8091 --dev`, `src/test/pascal/bottega.livetests.pas`:
  attese 293 verifiche, 130 in più per ogni server delle basi dato: `bottega.servertests.pas` rifà il giro su PostgreSQL, MariaDB e MySQL e lo confronta con SQLite; tre cartelle di migrazioni, `migrazioni`, `migrazioni-postgres`, `migrazioni-mysql`: un cambio dello schema è un file nuovo in tutte e tre); è il posto dove provare ciò che è nuovo. Lo scheletro è il punto di partenza per un sito
  nuovo (il suo README dice come usarlo fuori dal repository).
- `tests/pagine*` pagine di prova · `tests/contesto` file del sito di prova · `tests/migrazioni` file SQL numerati di prova · `tests/attese` le risposte registrate · `tests/immagini` ·
  `tests/riferimento/tabella-modulo.txt` uscita di modulo e tabella attesa dai test.
- `plugins/` i plugin di PasBuild (`pasbuild-generate`: gli oggetti dei siti; `pasbuild-livetest`: le prove dal vivo; `pasbuild-snapshot`: le risposte registrate), `pasbuild-plugins.properties` che cosa fanno qui ·
  `www/` esempi per `pspd` · `deploy/` servizio e nginx · `segnalazione/` la issue 280 di `graemeg/blaise`.
- Libreria `basedb` (driver SQLite, PostgreSQL, MySQL): commit fissato in `toolchain.version`, clonata in
  `~/.cache/psp/basedb`; per lavorarci `BASEDB_SRC=~/IdeaProjects/basedb` davanti ai comandi di build; tutta in
  inglese; suo `build.sh` con `PASBUILD`, `BLAISE` e `BASEDB_TEST_PG`, `BASEDB_TEST_MYSQL`, `BASEDB_TEST_MYSQL8`:
  attesi 36 test (`PASBUILD=~/.cache/psp/pasbuild/bin/pasbuild`,
  `BLAISE=~/.cache/psp/blaise/src/compiler/target/blaise`). Un messaggio nuovo della libreria che una pagina può vedere va in `PspDbText` (`pspdb.pas`),
  altrimenti esce in inglese.
- Libreria `migrationsdb` (migrazioni dello schema, sopra `basedb`; repository `francescotinti/migrationsdb`):
  come `basedb`, commit in `toolchain.version`, clonata in `~/.cache/psp/migrationsdb`, in inglese; per lavorarci
  `MIGRATIONSDB_SRC=~/IdeaProjects/migrationsdb`; suo `build.sh` con `MIGRATIONSDB_TEST_PG`, `…_MYSQL`,
  `…_MYSQL8`: attesi 15 test. I suoi errori sono `EMigration` con le parti (`Fault`, `Place`, `Detail`…):
  il testo italiano lo compone `PspMigrationText` (`pspmigrate.pas`).

- Libreria `pasbernate` (l'ORM, ispirato a Hibernate: sessione come porta per ogni classe, DAO per entità, oggetti seguiti, scrittura delle
  sole colonne cambiate, cascata, ricerca per esempio, linguaggio di query alla HQL, `create table` dalle classi, generatore dei descrittori; sopra `basedb`; repository
  `francescotinti/pasbernate`): come le altre, commit in `toolchain.version`, clonata in `~/.cache/psp/pasbernate`,
  in inglese; per lavorarci `PASBERNATE_SRC=~/IdeaProjects/pasbernate`; suo `build.sh` con `PASBERNATE_TEST_PG`,
  `…_MYSQL`, `…_MYSQL8`: attesi 63 test. Nel motore `psporm.pas` e `pspmapping.pas` sono lo strato sopra di lei
  (nomi `Psp…`, alias dei suoi tipi): i suoi errori portano un codice e le parti, il testo italiano è in
  `TPspOrmTexts` (`pspmapping.pas`): un messaggio nuovo della libreria va aggiunto lì (il test `EveryMessageIsInItalian` dice quali mancano). Una
  correzione all'ORM si fa nella libreria, non qui.

- Libreria `authdb` (parole d'ordine, codici a tempo, JWT in lettura, cliente OpenID Connect, depositi nella base
  di token, valori monouso e secondo fattore; repository
  `francescotinti/authdb`): come le altre due, commit in `toolchain.version`, clonata in `~/.cache/psp/authdb`, in
  inglese; per lavorarci `AUTHDB_SRC=~/IdeaProjects/authdb`; suo `build.sh` con `AUTHDB_TEST_PG`, `…_MYSQL`, `…_MYSQL8`: attesi 20 test. Nel motore
  `psppassword.pas`, `psptotp.pas`, `pspjwt.pas`, `pspoidc.pas` e i depositi di `pspauth.pas` sono lo strato sopra di lei (nomi `Psp…`): i suoi
  errori portano le parti (`Fault`…), il testo italiano lo compongono `PspPasswordText`, `PspJwtProblemText`,
  `PspOidcText`, `PspStoreText`.

- Libreria `logkit` (registri: logger a gerarchia, livelli, appender, file che ruotano, JSON, configurazione
  `.properties` in stile log4j2; senza dipendenze; repository `francescotinti/logkit`): come le altre, commit in
  `toolchain.version`, clonata in `~/.cache/psp/logkit`, in inglese; per lavorarci
  `LOGKIT_SRC=~/IdeaProjects/logkit`; suo `build.sh`: attesi 79 test. Nel motore `psplog.pas` è lo strato
  sopra di lei; il motivo di un file dei registri sbagliato esce nell'inglese della libreria.

- Libreria `validator` (controlli sui valori scritti da una persona: cifre di controllo, codici, IBAN, carte,
  indirizzi IP, domini, posta, URL, numeri, date, codice fiscale, partita IVA, IVA europea, telefono; a classi, sul modello di Apache Commons Validator; senza dipendenze;
  repository `francescotinti/validator`): come le altre, commit in `toolchain.version`, clonata in
  `~/.cache/psp/validator`, in inglese; per lavorarci `VALIDATOR_SRC=~/IdeaProjects/validator`; suo `build.sh`:
  attesi 71 test. Nel motore `pspvalid.pas` è lo strato sopra di lei (i suoi motivi diventano testi italiani: `PspFaultText`).
  L'elenco dei domini di primo livello è dentro la libreria (`tools/tlds.py` lo rifà): un indirizzo di posta
  con un dominio che non esiste, o riservato alle prove (`.test`, `.example`), è rifiutato: negli script
  `example.com`.

- Libreria `mailkit` (posta in uscita: messaggi con testo, HTML e allegati, cliente SMTP con TLS e
  autenticazione; senza dipendenze; repository `francescotinti/mailkit`): come le altre, commit in
  `toolchain.version`, clonata in `~/.cache/psp/mailkit`, in inglese; per lavorarci
  `MAILKIT_SRC=~/IdeaProjects/mailkit`; suo `build.sh`: attesi 28 test (un server SMTP finto dentro il
  programma dei test). Nel motore `pspmail.pas` è lo strato sopra di lei: i suoi errori portano le parti
  (`Fault`, `Code`, `Detail`), il testo italiano lo compone `PspMailText`. Le risposte registrate prendono da lei i
  certificati di prova del TLS (`src/test/tls`).

## Comandi

    ./build.sh                       # strumenti, generatore, tutti i moduli e i test: attesi «OK (325 tests)»
    ./build.sh test -m psp           # solo i test del motore (due minuti); il giro intero ne dura cinque
    ./build.sh compile -m bottega    # un modulo con le sue dipendenze (goal e opzioni sono quelli di PasBuild)
    ./build.sh livetest              # le prove dal vivo: server ed emporio (214 verifiche), scheletro (10), starter (5), bottega (293; 683 coi tre server delle basi): quattro righe «ALL OK (N checks)»
    ./build.sh livetest -m pspd      # server ed emporio; una prova sola: tools/livetest.sh pspd/target/TestRunner 16 --suite TServerLiveTests.ClassesInPages
    ./build.sh livetest -m bottega   # la bottega da sola (tools/livetest.sh examples/bottega/target/TestRunner 293+130: 130 in più per ogni `PSP_TEST_PG`, `PSP_TEST_MYSQL`, `PSP_TEST_MYSQL8` impostata)
    ./build.sh snapshot              # le risposte di tests/attese (server.snapshots.pas): «ALL OK (207 checks)», 235 coi server delle basi e Redis; -p record le riscrive
    pspd/target/pspd --root=www --port=8080 --dev
    examples/emporio/avvia.sh 8090 --dev ; examples/bottega/avvia.sh 8091 --dev

Con `PSP_TEST_PG`, `PSP_TEST_MYSQL`, `PSP_TEST_MYSQL8` (indirizzi in `doc/tecnico/prove.md`) test e risposte registrate provano
anche i tre server delle basi di dati; con `PSP_TEST_OIDC` il cliente OpenID Connect contro un fornitore in rete (`python3 tools/fornitore_finto.py 8298 &` e
`PSP_TEST_OIDC=http://127.0.0.1:8298`); con `PSP_TEST_REDIS` le sessioni in Redis (Valkey di prova:
`~/.cache/psp/redis/start.sh`, porta 63799, accetta `stop`).

## Prima di ogni commit

- `./build.sh && ./build.sh livetest && ./build.sh snapshot` (i due ultimi non compilano; sono le
  prove in Pascal del server e dei siti, e le risposte registrate; un gruppo solo:
  `SNAPSHOT=1 tools/livetest.sh pspd/target/TestRunner 3 --suite TSnapshotTests.TheShop`), con `PSP_TEST_PG`, `PSP_TEST_MYSQL`, `PSP_TEST_MYSQL8` impostate se
  tocchi i dati. Se cambia solo un sito: `./build.sh compile -m SITO` e le sue prove (`./build.sh livetest -m bottega`).
- Se `./build.sh snapshot` dice una differenza voluta: `./build.sh snapshot -p record`, poi leggere `git diff tests/attese`
  riga per riga prima del commit. Una differenza non voluta è un difetto, non un'attesa da riscrivere.
- I file generati (`examples/*/src/main/pascal/generated`) li rifà `build.sh`: se cambiano vanno nel commit (la
  CI lo controlla).
- Se cambia `pspbeangen.pas` rifare `motore/src/test/pascal/testbeansgen.pas` e `testactionsgen.pas`; se cambiano
  anche `pspform.pas` o `psptable.pas`, `motore/src/main/pascal/pspstdbeans.pas` (i comandi sono nei test).
  Ordine: `./build.sh` (fallisce, ma rifà `tools/pspbeans`), i comandi da dentro `motore/`, di nuovo `./build.sh`.
  Un tipo nuovo ammesso dal generatore: cambiano anche i test che ne elencano i tipi rifiutati
  (`beans.tests.pas`, `controller.tests.pas`).
- Se cambia `basedb`: si lavora con `BASEDB_SRC`, poi push della libreria, `BASEDB_COMMIT` nuovo in
  `toolchain.version`, e le tre prove rifatte **senza** `BASEDB_SRC` prima del commit che la usa. Lo stesso per
  `migrationsdb` (`MIGRATIONSDB_SRC`, `MIGRATIONSDB_COMMIT`), per `pasbernate` (`PASBERNATE_SRC`, `PASBERNATE_COMMIT`), per `authdb` (`AUTHDB_SRC`, `AUTHDB_COMMIT`) e per
  `logkit` (`LOGKIT_SRC`, `LOGKIT_COMMIT`), per `validator` (`VALIDATOR_SRC`, `VALIDATOR_COMMIT`) e per
  `mailkit` (`MAILKIT_SRC`, `MAILKIT_COMMIT`).
- Ogni funzione nuova esposta alle pagine ha il suo test, e una pagina in `tests/pagine`.
- Una verifica nuova nella prova del server o in quella della bottega cambia il conto (157 e quindi 214, 293; 130 per server in `bottega.servertests.pas`) in
  `pasbuild-plugins.properties`, `CLAUDE.md`, `doc/TECNICO.md` e `doc/en/TECHNICAL.md`.
- Un'opzione nuova del server: nome in `KnownOptions` (`pspdmain.pas`, con la dimensione dell'array),
  `deploy/psp.ini`, `doc/TECNICO.md`; se è una bandiera senza valore anche in `FlagNames`
  (`pspconfig.pas`, con la dimensione) e nella riga «Uso:». Un metodo nuovo di `Server`: nome in `ServerMembers`
  (`pspengine.pas`) e nell'elenco per Active Mind in fondo a `doc/DA_DECIDERE.md`.
- Un elemento nuovo del file del sito: il caso in `pspcontext.pas`, l'elenco nel messaggio «elemento
  sconosciuto» (e la sua attesa in `controller.tests.pas`), la riga in `doc/oggetti/file-del-sito.md` e `doc/en/objects/site-file.md`.
- Una verifica di memoria della prova del server (`server.livetests.pas`) che fallisce dopo una modifica non si ritara (soglia, riscaldamento):
  si misura a lungo lo stesso programma con e senza la modifica (venti giri), e se è un livello più alto e non
  una perdita lo decide l'utente.
- La prova della bottega sui server crea e cancella la base `bottega_livetest`: su MariaDB e MySQL l'utente
  delle prove deve avere il permesso su `bottega\_%` (`doc/tecnico/prove.md`; sui server locali c'è già).
- Una migrazione nuova nella bottega (un file in ognuna delle tre cartelle) cambia il conto dei file in `bottega.livetests.pas` (`MigrationStatus`) e le attese
  `tests/attese/bottega/base.txt` e `scambio.txt`; una voce nuova nel menu dell'area cambia le stesse attese
  per ogni ruolo. Si registrano coi tre server delle basi accesi.
- Le librerie non hanno una CI: prima del push di una libreria il suo `build.sh` coi tre server, e la riga
  «OK (N tests)» letta; il conto nuovo va nel suo paragrafo qui.
- Dopo `git push`: aspettare una quindicina di secondi, poi `gh run list --limit 1` e
  `gh run view ID --json conclusion,status` finché è `completed`.

## Regole che non si rompono

- Nomi che si spiegano da soli per variabili, parametri e funzioni: niente abbreviazioni di una o due
  lettere (`H`, `C`, `I`, `P`), nemmeno per gli indici dei cicli.
- Lo script non vede file, processi o rete: le funzioni dell'ospite si registrano una per una.
- SQL: valori solo come parametri. In `basedb.mysql.pas` (libreria `basedb`) mai un valore dentro il testo
  dell'SQL: solo `mysql_stmt_*`.
- Un file o una cartella il cui nome comincia con `_` o `.` non si serve mai; le viste dei controller stanno
  fuori dalla radice (`--views`).
- Interprete (`pspscript.pas`): l'albero compilato (`TPspCode`, `TPspNode`) è condiviso fra le richieste; in
  esecuzione non si scrive mai in un nodo, se serve se ne crea uno nuovo.
- Il server non chiude le connessioni ferme, a meno di `--read-timeout=SECONDI` (spento se non lo si chiede:
  con i tempi massimi le verifiche di memoria della prova del server andrebbero ritarate, `doc/storia/2026-12-18_21.md`):
  davanti va sempre un proxy con i suoi tempi massimi (nginx).
- I nomi scelti da noi in esempi, file di configurazione e script di prova (appender, logger, tabelle, colonne,
  classi nuove) sono in inglese: `appender.queue`, non `appender.coda`. La prosa dei documenti resta in italiano.
- Ciò che i documenti dicono di un servizio esterno (che cosa accetta Gmail, Microsoft 365, un fornitore)
  si verifica con una ricerca prima di scriverlo, con la data; se la pagina di chi lo offre non è stata
  letta, lo si dice.
- `segnalazione/` (inviata: issue 280 di `graemeg/blaise`): niente altro, nemmeno un commento, senza l'OK
  esplicito dell'utente; ogni misura citata lì va rifatta prima dell'invio.

## Cose che fanno perdere tempo

### Build e strumenti

- `./build.sh` può fallire lasciando il programma vecchio: guarda l'esito prima di provare dal vivo.
- PasBuild: una dipendenza esterna (`basedb`, `migrationsdb`, `pasbernate`, `authdb`, `logkit`, `validator`, `mailkit`) va dichiarata in ogni modulo che la usa, non passa dal modulo da
  cui si dipende; nel `project.xml` non ci sono variabili; non c'è un passo che generi sorgenti (lo fa
  il plugin `generate`, che `build.sh` chiama prima di compilare); il programma dei test si chiama sempre `TestRunner` e parte da dentro `target/`.
- Una libreria nuova: `toolchain.version`, `toolchain.sh`, la dipendenza nei sei `project.xml`, il suo
  paragrafo qui, `doc/FONTI.md`; i conti «sette librerie» in questo file.
- Plugin di PasBuild (`plugins/pasbuild-NOME`, in inglese e senza nulla di questo progetto dentro: che cosa
  fanno qui lo dice `pasbuild-plugins.properties`): ricevono il modulo di `-m` ma non altri argomenti (un'opzione
  sconosciuta è un errore), e nemmeno `--compiler`: il compilatore va in `PASBUILD_COMPILER`, altrimenti il
  PasBuild che il plugin chiama prende il `blaise` del `PATH` («Dependency … not found for target …»).
- Un programma che dopo una build parziale non parte («undefined symbol»): è il difetto dei metodi `abstract`
  (`doc/tecnico/blaise-difetti.md`); `./build.sh clean && ./build.sh`.
- Blaise è fissato a un commit del ramo principale dopo la v0.17.0 (`toolchain.version`): cambiando commit o release, `toolchain.sh` rifà il
  compilatore a tappe (un minuto) e butta ciò che il precedente aveva lasciato; per un commit più nuovo della
  release il suo programma può non bastare (`BLAISE_BRIDGE`). Una versione nuova si prova prima in una cartella
  a parte (`PSP_TOOLS=~/.cache/psp-prova ./build.sh`), senza toccare gli strumenti che funzionano: con
  `toolchain.version` cambiato **ogni** `./build.sh` senza `PSP_TOOLS` (anche `clean`) rifà il compilatore di
  lavoro. Il vecchio vero, per un confronto: `~/.cache/psp/blaise/dl/blaise-v…/blaise` (il programma della release).
- Versione nuova di Blaise, oltre alle prove del progetto: il `build.sh` di ognuna delle sette librerie (coi
  tre server delle basi dove le usano), i programmi di `segnalazione/`, `doc/BLAISE.md`. `toolchain.sh` passa `--rtl-src` a
  ogni tappa: senza, il compilatore nasce con `_AtomicCASInt32` non risolto.
- SQLite, libgd e TurboJPEG (`gd-devel`, `turbojpeg-devel`; `libgd-dev`, `libturbojpeg0-dev`): per compilare serve
  il pacchetto di sviluppo; `build.sh` fallisce se un programma chiede `libsqlite3.so`, `libgd.so` o
  `libturbojpeg.so` senza versione (Blaise non cerca in `/usr/lib64`: `LIBRARY_PATH`).
- Un pacchetto che manca si scompatta senza root: `dnf download X` e `rpm2cpio X.rpm | cpio -idm`.
- Due build con strumenti diversi (`PSP_TOOLS`, un `git worktree` con un altro Blaise) mai insieme: il
  deposito locale di PasBuild è uno solo e una prende le librerie dell'altra («undefined symbol»).
- Uno script del REPL si ferma a 10 minuti e la CI ne dura 25–30: l'attesa dopo `git push` va in più
  script (tre o quattro), non in uno.
- Più agenti insieme (uno per libreria): nessuno lancia `./build.sh install` né ferma i server delle basi; il
  motore si rifà dopo, senza `…_SRC`, coi commit nuovi in `toolchain.version`.

### Blaise

- Blaise: dialetto, nomi che mancano e cose da non usare sono in `doc/BLAISE.md` (leggilo prima di scrivere).
  Le due che costano di più: stringhe contate da 0 e `Pos` che dà −1.
- Date di Blaise: `ParseDate` e `MakeDate` non controllano che la data esista (si usano `PspParseDateText` e
  simili di `pspdate.pas`); `TInstant`, `DateAddDays` e `DateDiffDays` valgono solo per gli anni 1678–2262
  (issue 292 di `graemeg/blaise`).
- Per aspettare altre fibre `FiberSleep(1)`, non `FiberYield()` né `FiberSleep(0)` (non partivano mai: l'autore
  lo dà per corretto, non riprovato).

### Test

- I test del motore leggono file con percorsi relativi a `motore/target` (`../../tests/…`, `../src/test/pascal/…`).
- Test degli errori in `script.tests.pas` (`C riga:colonna messaggio`): errore di compilazione = posizione del nome
  incriminato, errore d'esecuzione = inizio dell'istruzione; i nomi escono in minuscolo. Calcolare la colonna dal
  testo prima di compilare: un test fallito mostra solo la prima attesa sbagliata.
- Un `AssertTrue` fallito non mostra il suo messaggio né la riga: per sapere quale, lo si cambia per un momento
  in `AssertEquals`, che stampa atteso e ottenuto.
- Prove dal vivo in Pascal: il `TestRunner` di un sito parte davvero solo con `LIVETEST=1` (senza dice
  «skipped» ed esce con 0): si lancia con `tools/livetest.sh PROGRAMMA N`, mai da solo per dire che passa.
  Una verifica nuova cambia N in `pasbuild-plugins.properties`. `./build.sh compile -m SITO` non rifà il
  `TestRunner`: dopo aver cambiato una prova, `./build.sh test-compile -m SITO`.
- Prove sotto carico in Pascal: i visitatori sono un `TLoadTask` (`testclient.load`), ognuno col suo
  `TTestBrowser` senza registro (`Twin()` per lo stesso visitatore da più thread); le verifiche si fanno dopo,
  dal thread della prova. La base di un sito sotto carico va in `NewMemoryFolder` (`/dev/shm`): su btrfs
  SQLite si satura e lo scheletro perde appunti (8 su 200, tre volte su tre).
- Una verifica portata da uno script: `a && b; c` in bash giudica solo `c`. Portandola si controllano tutte
  le parti, e un'attesa mai controllata può risultare sbagliata (`foto-9-…` nella bottega): si guarda che cosa
  fa davvero il sito prima di decidere chi ha torto.
- Le prove della bottega vogliono `python3` (`tools/codice.py`, `fornitore_finto.py`, `relay_finto.py`) e i
  certificati di prova di `mailkit`; durano poco più di un minuto (sette secondi sono l'attesa della rilettura
  del file dei registri). Per rifare solo quel
  programma dopo una modifica: il comando in `target/pasbuild-status/test-compile/compiler.log`, dalla
  cartella del modulo.
- `Packed` è una parola riservata di Blaise: una variabile con quel nome dà «Expected 'begin'». Un campo `ClassName` compila ma dà il nome della classe (è un metodo di ogni oggetto); `Char` non esiste (un carattere di stringa è un `Byte`).
- Prove instabili note, da rilanciare e riferire (non sono la modifica): `HealthAndStatus` («--status-port … non
  la porta del sito»: `FreePort` ha dato due volte la stessa porta) e lo scheletro sotto carico (199 su 200).
- Un test che gira anche sui tre server: MySQL confronta i testi senza badare a maiuscole (un'attesa «non
  trova» vera su SQLite lì è falsa); le lunghezze di `Copy` e `Length` sono in byte (`«` ne vale due):
  per un inizio di messaggio `Pos(…) = 0`.
- In uno script del REPL, `testo.replace(a, b)` con un `$'` dentro `b` (la fine di un'espressione regolare
  in Pascal: `…[a-z]+$'`) incolla il resto del file: passare una funzione (`() => b`).
- Un vettore aperto vuoto (`Post('/x', [])`, `Upload(…, [], …)`) non compila («Expression has no value
  type»), con o senza chiamata in catena: un metodo senza quel parametro (`Press`, `UploadFile`).
- Test dei controller: il registro `PspBeans()` è già chiuso («gli oggetti si registrano prima di avviare il
  server»); i rifiuti di `AddController`/`AddAction` si provano su un `TPspBeanRegistry.Create()` del test.
- Un'unità di test nuova: `initialization RegisterTest(TClasse);` in fondo e il nome in `testrunner.pas`;
  senza, il conto dei test non cambia e nessuno avvisa.
- Cercare un'intestazione nel testo di una risposta: `Pos('Content-Type', …)` trova anche
  `X-Content-Type-Options`; si cerca `#13#10 + 'Content-Type:'`.
- Una pagina scritta dentro un test: dichiarazioni in `<%! var … %>` (non `var … begin … end.` in `<% %>`),
  `Response.Cookies['nome']` con le quadre.
- Una verifica che dipende da una soglia (compressione: 1 KB): guardare prima quanto è lunga la pagina di
  prova (`wc -c tests/attese/pagine/NOME.1.txt`).

### Pagine, viste e oggetti

- Una classe con la versione (`Into.Version`): chi salva da un modulo manda la versione letta (campo nascosto),
  anche negli script di prova; senza, il salvataggio è rifiutato come scheda vecchia.
- `[Transactional]` vale solo per l'oggetto creato dal file del sito (è la sottoclasse `TClasse_Transactional`
  scritta dal generatore): `TClasse.Create` in un'unità letta dal generatore è un errore alla build; in un test
  dà la classe senza transazione. Il nome scritto nel sito: `PspSiteClassName(Oggetto)`, non `ClassName`.
- Una proprietà `public` scrivibile di un tipo semplice è una colonna per il DAO generico (conservata, non
  mostrata): aggiunta a un'entità senza `auto="false"` va esclusa (`Skip`), o l'avvio dice la colonna che manca.
- Un percorso col punto attraverso un legame (`p.Categoria.Nome`) è una `inner join`, nel linguaggio di query e
  nei criteri del DAO (`WhereText`, `OrderBy`, anche solo nell'ordine): chi non ha l'oggetto legato sparisce.
  Per tenerlo: `left join p.Categoria c` nella query, `LeftJoin('Categoria')` sull'esempio. `Fetch` da solo non
  toglie righe; `p.Categoria.id` e `p.Categoria is null` non fanno join.
- In una vista, un nome uguale a quello di un oggetto del sito dà «Duplicate identifier»; in una classe
  `TPspBean` un parametro `Db` si scontra con il metodo ereditato.
- `DB.FieldName(N)` conta da 1. Una procedura inserita subito dopo un `type` spezza il blocco delle dichiarazioni
  («BEGIN expected»).
- `QueryString` e `Form` degli oggetti distinguono maiuscole e minuscole nel nome del campo; solo gli
  argomenti delle azioni no (`QueryStringAnyCase`, `FormAnyCase`).
- Un'istruzione SQL con un apice è rifiutata dal motore anche se l'apice è un testo fisso (`|| '/' ||`):
  passalo come parametro.
- Per il dispatcher un indirizzo con la barra in fondo (`/admin/`) è un altro indirizzo; il file del sito rifiuta
  solo l'`<interceptor path>` che finisce con la barra: `/admin/` lo rimanda un intercettore (`TAdminGuard` nella bottega).

### Registri

- In una pagina `Log` è l'oggetto dei registri: una variabile con quel nome dà «Duplicate identifier».
- Un commento `{ … }` che contiene una graffa (`%X{chiave}`, `${nome}`, `\d{4}`, l'elenco dei segni `{|}~`) si chiude lì: per quei commenti `(* … *)`.
- Una funzione con un parametro `const` e uno `out`: mai la stessa variabile in tutti e due i posti
  (`Validate(Testo, Testo)`): l'uscita azzerata cancella l'ingresso.
- `logkit` dal Pascal: `Repository.Root().AddAppender(…)`, `Logger.SetLevel(…)` e `Level()` sono metodi, non
  proprietà; `TAsyncAppender.Create(nome, capienza)`. Una stringa di Blaise non ha `.Split`.
- Un avviso del server sui registri (appender senza coda davanti) è a sua volta una riga dei registri: un test
  che conta le righe la trova.
- Dopo una modifica ai registri: misurare con `--log` e senza contro il programma di prima (`git worktree`
  sotto `~/.cache/psp`, `ab -k -n 40000 -c 64`): comporre il testo sotto un lucchetto comune costa il 30%.

### Server di prova e risposte registrate

- Server, download e dati di prova sotto `~/.cache/psp`, mai in `/tmp` (file di altri progetti: non toccarli).
- I server lasciati accesi per il browser (emporio 8090, bottega 8091; la 8080 è di un altro programma) vanno
  fermati prima di una build e riavviati dopo: `--dev` ricarica le pagine, non il programma.
- Per fermare un server di prova: `kill $(pgrep -f '[b]ottega --root=.*--port=8091')`, in un comando a sé
  (se la stessa riga poi riavvia quel server, contiene il testo cercato e muore la shell); `pkill -f` senza
  la parentesi quadra colpisce anche la shell che lo esegue.
- Basi di prova: `~/.cache/psp/pg/start.sh` accetta anche `stop`; MariaDB e MySQL restano in primo piano, vanno
  avviati in sottofondo e fermati a fine prova.
- MariaDB e MySQL di prova si fermano col pid di chi ascolta sulla porta (`ss -ltnp | grep 33069`, poi `kill PID`;
  33070 per MySQL): `kill $(pgrep …)` con un risultato vuoto dà errore.
- Risposte registrate (`server.snapshots.pas`): le richieste si scrivono con le opzioni di `curl`
  (`CompareSent('pagina.psp', ['-d', 'a=1'])`: il titolo e il nome dell'attesa ne dipendono); gli ordinamenti sono
  per byte (`SortedLines`); ciò che dipende dal giorno va tolto prima di registrare (scadenze, date, anno). `sed
  s/…/…/` senza `g` cambia solo il primo di ogni riga: `ReplacedOnceALine`, non `Replaced`. Una verifica nuova
  cambia il 207 di `pasbuild-plugins.properties` (e i 9 per server in `tools/snapshot.sh` se è fra le pagine
  delle basi).
- Risposte registrate con MySQL 8: `errore-lenta.psp` ogni tanto fallisce («interrotta: 0» contro «1»): MySQL non
  interrompe la `sleep` (misurato il 2026-12-13: 1 volta su 25). Nella CI: `gh run rerun <id> --failed` e lo si
  riferisce.
- Posta: `tools/relay_finto.py` ha `--tls=CERT,CHIAVE`, `--starttls=CERT,CHIAVE`, `--tls12`,
  `--auth=UTENTE:PAROLA`, `--auth-clear` (certificati di prova in `mailkit/src/test/tls`); una lettera si
  rilegge con `python3 tools/leggi_lettera.py FILE.eml`. La prova della bottega occupa quattro porte (da
  PORTA a PORTA+3).
- aiosmtpd col TLS dall'inizio (`ssl_context`) non offre AUTH se `auth_require_tls` è vero: va messo a
  `False`.
- Un'attesa composta da uno script (`tls.txt`, `auth.txt`): togliere gli spazi in fondo alle righe
  (`sed 's/ *$//'`) prima di registrare.
- Per contare elementi nell'HTML di una pagina: `grep -o … | wc -l`, non `grep -c` (conta le righe).
- Risposte registrate: anche ciò che cambia a ogni checkout va tolto prima di registrare (la versione di
  `Server.Asset`: `?v=VERSIONE`); un indirizzo nuovo o cambiato nell'area della bottega cambia `scambio.txt`.

### Misure di velocità e di memoria

- Velocità: mai sui server avviati con `--dev`.
- Con molti thread due build dello stesso sorgente differivano del 30% secondo dove il linker metteva
  `WeakMutex` di Blaise: dalla v0.17.0 quel lucchetto non c'è più (`nm` mostra `Stripes`), ma la differenza
  non è stata rimisurata. Prima di attribuire una differenza a una modifica: confrontare programmi con lo
  stesso resto, oppure con 1 e 4 thread.
- In `ab`, «Failed requests» su pagine di lunghezza variabile non sono errori: conta «Non-2xx responses».
- Un programma che dimostra una perdita stampa la prova che il lavoro è avvenuto (quante fibre finite,
  quante righe lette) e si misura a due lunghezze, tre volte.
- Perdita di memoria: prima dividere (driver da solo, strato dei dati, server), poi le ipotesi.
  Gli oggetti di Blaise non passano per `malloc`: un tracciatore precaricato vede solo le librerie C.
- Memoria di un server di prova: `$!` del programma avviato su una riga sua (dopo `comando && server &`
  il `$!` è della shell), non `pgrep` (prende la shell e misura quella); dentro un programma Blaise
  `/proc/self/status` si legge vuoto: `/usr/bin/time -f %M`.
- Debug di un programma Blaise: PDR (`graemeg/opdebugger`; `pdr` è nell'archivio della release,
  `~/.cache/psp/blaise/dl/blaise-v…/pdr`; il programma va compilato con `--debug-opdf`), non `gdb`
  (utente, 2026-12-27). Sorgenti in `~/IdeaProjects/opdebugger` (`git pull`, poi `pasbuild compile -m pdr-cli` col
  nostro Blaise nel `PATH`: `pdr-cli/target/pdr`). Dove va il tempo: `pdr --quiet --batch -ex "attach PID" -ex
  "cs 60" -ex detach PROGRAMMA` un centinaio di volte sotto `ab -c 1`, contando funzioni e righe. Con
  `--debug-opdf` il sito va compilato a mano dai sorgenti (il comando di `compiler.log` senza le cartelle
  `units`: quattordici minuti) e parte solo con `LD_PRELOAD` di una libreria che definisce vuoti i due nomi
  `abstract` che mancano (`HISTORY.md`, 2026-12-27, P3).
- I programmi di cui la prova del server misura la memoria partono con `MALLOC_ARENA_MAX=1`
  (`MeasuredSite` in `server.livetests.pas`): con un'arena di `malloc` per thread la memoria sale a gradini
  per milioni di richieste senza che ci sia una perdita (`HISTORY.md`, 2026-12-28). Per distinguere: il
  tracciatore precaricato (memoria viva uguale a due lunghezze) e `pmap -x` ai due momenti.
- Le connessioni (SQLite comprese) passano da una pagina all'altra: ciò che una pagina lascia sulla
  connessione (`PRAGMA`, tabelle temporanee) lo trova la successiva.
- Blaise conta i riferimenti: due oggetti che si tengono a vicenda (una lista che contiene chi la possiede)
  non si liberano mai. Una crescita a ogni richiesta dopo una modifica: cercare prima un ciclo.
- Il costo di qualcosa che si aggiunge a ogni risposta si misura su una pagina veloce: `utilita.psp` impiega
  4 ms di suo e lo nasconde. Le pagine di `tests/pagine` vogliono il loro `before.psp`: non si copiano da sole
  in un'altra radice.
