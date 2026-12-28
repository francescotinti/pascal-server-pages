# Pascal Server Pages — riferimento tecnico

[English](en/TECHNICAL.md) · **Italiano**

Stato attuale del progetto: da aprire quando serve un dettaglio, non a ogni sessione. Che cosa è successo e
perché è in `HISTORY.md`; le fonti in `FONTI.md`; il piano in `ROADMAP.md`; la guida per chi scrive pagine in
`MANUALE.md`; gli oggetti del sito, i controller e il dispatcher in `OGGETTI.md`; il dialetto di Blaise in
`BLAISE.md`; la libreria dei dati in `ESTRAZIONE_DB.md`; le misure di velocità in `PRESTAZIONI.md`.

Pagine web dinamiche: HTML con blocchi di Pascal (`<% … %>`) eseguiti sul server, come le vecchie ASP. Il
server è scritto nel dialetto di [Blaise](https://github.com/graemeg/blaise) e compilato con
[PasBuild](https://github.com/graemeg/PasBuild); il Pascal delle pagine lo esegue un interprete scritto qui
(`pspscript.pas`). Repository pubblico: https://github.com/francescotinti/pascal-server-pages. Solo Linux
x86_64, per ora.

La versione per Free Pascal (interprete Pascal Script, fcl-web, SQLdb, server FastCGI) non è su `main`: sta
sul ramo `fpc` (tag `fpc-ultima`) con la sua documentazione, e si tocca solo per correggere difetti.

Progetto distinto dal plugin Active Mind Object Pascal per IntelliJ, che supporta già i file `.psp`
(sviluppato nel suo repository): quando il formato delle pagine cambia va segnalato a chi lo mantiene (elenco
delle novità da segnalare in `NEXT_SESSION.md`).

## Struttura e comandi

La radice è un aggregatore PasBuild (`project.xml` con `packaging` `pom`); ogni modulo ha la disposizione che
PasBuild si aspetta (`project.xml`, `src/main/pascal/`, `src/test/pascal/`, `target/` per i prodotti, fuori dal
repository).

| Cartella | Che cos'è | Prodotto |
|---|---|---|
| `motore/` | la libreria `psp`: sorgenti in `motore/src/main/pascal`, test in `motore/src/test/pascal` (con `blaise.testing`), dati dei test in `motore/src/test/resources` | `motore/target/TestRunner` |
| `pspd/` | il server HTTP per i siti di sole pagine (`pspd/src/main/pascal/pspd.pas`: chiama `PspRunHttpServer`) | `pspd/target/pspd` |
| `tools/pspbeans/` | il generatore del collegamento fra le classi del sito e le pagine | `tools/pspbeans/target/pspbeans` |
| `tools/` | `protocollo.py` (HTTP a mano, usato da `server.livetests.pas`), `relay_finto.py` (relay SMTP finto, usato da `server.snapshots.pas`), `ascolta.py` (raccoglitore di registri finto, TCP, UDP e TLS, usato da `server.livetests.pas`), `raccogli_http.py` (lo stesso per HTTP), `traduci.py` (la parte ripetitiva del passaggio di un'unità da Free Pascal al dialetto) | |
| `examples/emporio` | sito completo di sole pagine («Model 1»): lo esegue `pspd` | |
| `examples/negozio` | server con un oggetto proprio (un carrello) | `examples/negozio/target/negozio` |
| `examples/scheletro` | punto di partenza per un sito nuovo con controller e viste | `examples/scheletro/target/scheletro` |
| `examples/bottega` | sito completo con controller compilati e viste («Model 2»), area riservata, classi nelle pagine, dispatcher e azioni | `examples/bottega/target/bottega` |
| `www/` | sito d'esempio e di prova di `pspd` (`index.psp`, `saluto.psp` con modulo e sessione, `contatore.psp` con inclusioni e `Application`, `carica.psp` e `file.psp` per i file caricati, `messaggi.psp` con i dati, `prove/` con errori e pagine-bomba volute) | |
| `tests/` | `pagine`, `pagine-avvio`, `pagine-pg`, `pagine-mysql`, `pagine-oggetti`, `pagine-classi` (radici di prova), `attese` (le risposte registrate), `immagini`, `riferimento/tabella-modulo.txt` (uscita attesa di modulo e tabella) | |
| `deploy/` | `psp.ini`, `psp.service` (systemd), `nginx.conf` | |
| `segnalazione/` | la segnalazione dei difetti di Blaise (inviata: non si tocca senza l'OK dell'utente) | |

I siti con codice compilato (`negozio`, `scheletro`, `bottega`) sono moduli PasBuild: `src/main/pascal/` con
`models/`, `dao/`, `controllers/` e `generated/`; `views/` (le viste, fuori dalla radice) e `www/` (la radice)
accanto. Il file `generated/<sito>beans.pas` lo scrive il generatore, sta nel repository e `build.sh` lo rifà a
ogni build (`pasbuild generate`): se cambia, va nel commit insieme alla classe che l'ha fatto cambiare.

Comandi, dalla radice:

    ./toolchain.sh                 # Blaise, PasBuild, basedb, migrationsdb, authdb, logkit, validator e mailkit alle versioni di toolchain.version, sotto ~/.cache/psp
    ./build.sh                     # generatore, poi «pasbuild test» su tutti i moduli: atteso «OK (306 tests)»
    ./build.sh compile -m pspd     # un goal e le opzioni di PasBuild: qui solo pspd con le sue dipendenze
    ./build.sh livetest            # le prove dal vivo: server ed emporio (210 verifiche), scheletro (10), bottega (276): ALL OK (N checks); -m bottega solo lei
    ./build.sh snapshot            # le risposte registrate in tests/attese: ALL OK (207 checks), 235 coi server delle basi e Redis; -p record le riscrive
    pspd/target/pspd --root=www --port=8080 --dev --db=messaggi=$HOME/.cache/psp/messaggi.sqlite \
        --uploads=$HOME/.cache/psp/uploads
    examples/emporio/avvia.sh 8090 --dev      # le sue prove: ./build.sh livetest -m pspd (57 verifiche)
    examples/bottega/avvia.sh 8091 --dev      # le sue prove: ./build.sh livetest -m bottega (276 verifiche)

Ogni giro delle prove dal vivo aggiunge le sue misure di memoria (le righe «da N a M kB», passate o
fallite) a `~/.cache/psp/memory-checks.log`: data, commit, esito, crescita in kB, memoria di partenza,
titolo, separati da tabulazioni. `PSP_MEMORY_LOG=FILE` lo sposta, `PSP_MEMORY_LOG=` lo spegne.

    examples/scheletro/avvia.sh 8080 --dev    # le sue prove: ./build.sh livetest -m scheletro (10 verifiche)

- `toolchain.version` fissa le versioni: Blaise al commit `6d6f9b6a` del 2026-12-25 (90 commit dopo la release v0.17.0),
  PasBuild 1.12.0, il commit della libreria `basedb`. `toolchain.sh` le prepara sotto `~/.cache/psp`
  (`PSP_TOOLS` per un'altra cartella): Blaise viene compilato dai suoi sorgenti a tappe, partendo dal programma
  della stessa release: il commit fissato, poi quello fissato compilato da sé stesso (un minuto in tutto), ogni
  tappa con la libreria di base dei sorgenti che compila (`--rtl-src`). `BLAISE_BRIDGE` è vuoto: serve per
  fissare un commit più nuovo della release, che il suo programma non sappia più compilare. `basedb`, `migrationsdb`, `authdb`, `logkit`, `validator` e `mailkit` vengono clonate e installate nel deposito
  locale di PasBuild. `BASEDB_SRC=/percorso` usa una copia
  locale dei sorgenti della libreria. Cambiando il commit di Blaise il compilatore si rifà; due versioni del
  compilatore nella stessa cartella si confondono i file `.o`.
- I plugin di PasBuild (`plugins/pasbuild-NOME`, script di shell senza nulla di questo progetto dentro; che
  cosa fanno qui è in `pasbuild-plugins.properties`, accanto a `project.xml`): `generate` compila il
  generatore `pspbeans` e rifà i file generati dei tre siti (`-m SITO` per uno solo); `livetest` esegue
  le prove in Pascal del server e dei siti (`-m bottega` solo lei); `snapshot` confronta le risposte
  registrate (`tools/snapshot.sh`, cioè le prove di `server.snapshots.pas`), e con `-p record` registra le attese. Gli ultimi due non compilano: provano ciò che è in `target/`. Un plugin
  non riceve `--compiler`: il compilatore va in `PASBUILD_COMPILER` (`build.sh` lo imposta). Vogliono
  PasBuild 1.12.
- `build.sh` chiama `toolchain.sh`, poi PasBuild col goal dato (predefinito `test`; anche quello di un
  plugin), dopo aver chiamato `generate` se il goal compila. Alla fine controlla con `readelf` che `pspd`, il
  programma dei test e la bottega non chiedano `libsqlite3.so`, `libgd.so` o `libturbojpeg.so` senza versione:
  succede quando manca il pacchetto di sviluppo, e quel programma non partirebbe su una macchina normale.
  Per compilare servono `sqlite-devel`, `gd-devel`, `turbojpeg-devel` (Fedora) o `libsqlite3-dev`, `libgd-dev`,
  `libturbojpeg0-dev` (Debian, Ubuntu); Blaise cerca le librerie solo in `/usr/local/lib`, `/lib`, `/usr/lib`,
  perciò `build.sh` gli dà `LIBRARY_PATH`.
- La prova del server (`pspd/src/test/pascal/server.livetests.pas`, 153 verifiche; `./build.sh livetest -m pspd`
  la fa con l'acquisto di prova dell'emporio: 210) avvia `pspd` su `www/` e controlla file statici, divieti,
  pagine, errori con la loro posizione, limiti, moduli, sessioni, file caricati, dati, e il protocollo HTTP a
  mano (`tools/protocollo.py`); poi registri, segnali e arresto ordinato, tempi massimi, immagini, le classi
  nelle pagine (`tests/pagine-classi`), le migrazioni, e negozio, scheletro e bottega sotto carico, con la
  memoria che non deve crescere. Vuole `python3` e, per la memoria sotto carico, `ab`. Le basi dei siti sotto
  carico stanno su un disco di memoria (`/dev/shm`): su un disco che sincronizza piano SQLite si satura.
- Le risposte registrate (`pspd/src/test/pascal/server.snapshots.pas`, era lo script `confronta.sh`; `./build.sh
  snapshot`): nove prove che avviano il server su `tests/pagine` e sulle altre radici di prova e pretendono da ogni richiesta
  ciò che è registrato in `tests/attese`: stato, intestazioni che contano e corpo, byte per byte; di una pagina
  che fallisce, stato, file, riga, colonna e tipo dell'errore. Un 500 è accettato solo dalle pagine
  `errore-*` e da `cookie-rifiutato.psp`. Le attese sono nate dalle risposte della versione per Free Pascal.
  `./build.sh snapshot -p record` (`SNAPSHOT_RECORD=1`) le riscrive con ciò che il server risponde ora (poi si
  guarda `git diff tests/attese`); `LIVETEST_KEEP=1` lascia le cartelle di lavoro. Con `PSP_TEST_PG`,
  `PSP_TEST_MYSQL`, `PSP_TEST_MYSQL8` provano anche `tests/pagine-pg` e `tests/pagine-mysql` sui tre server, con
  `PSP_TEST_REDIS` le sessioni in Redis. Le richieste sono scritte con le opzioni di `curl` che usava lo script
  (`testclient.curl`: `-d`, `-F`, `-H`, `-X`), così ciò che il server riceve e i titoli delle verifiche sono
  rimasti quelli; il confronto e la registrazione sono di `testclient.snapshot`. Sono nel programma dei test
  di `pspd` ma ci sono solo con `SNAPSHOT=1`: `./build.sh livetest` non le fa. Il conto preteso (207 verifiche,
  più 9 per ogni server delle basi indicato e una per Redis: 235 in tutto) lo calcola `tools/snapshot.sh` dal
  numero scritto in `pasbuild-plugins.properties`. Le porte sono libere al momento. Restano in Python
  `relay_finto.py`, `leggi_lettera.py`, `codice.py`, e due strumenti nuovi per la bottega: `folder_letters.py`
  (le lettere di una cartella, una per riga) e `table_rows.py` (le righe di ogni tabella di una base SQLite).
- Integrazione continua (`.github/workflows/build.yml`): un solo job su Ubuntu con contenitori PostgreSQL 17,
  MariaDB 11 e MySQL 8.4: `toolchain.sh`, `build.sh test`, controllo che i file generati siano quelli del
  repository (`git diff --exit-code`), `build.sh livetest`, `build.sh snapshot`.

## Prove dal vivo in Pascal (modulo `testclient`)

Il modulo `testclient/` (in inglese, senza nulla di questo progetto dentro: `testclient/README.md`) è una
libreria per provare un sito dal vivo: avvia il programma compilato su una porta libera, gli parla in
HTTP come un browser (cookie, moduli col token, file caricati) e dice che cosa si aspettava e che cosa
è arrivato. Le prove sono test di `blaise.testing` in `src/test/pascal` del sito; dentro un metodo,
`Check('titolo')` apre una verifica, e una che fallisce non ferma le altre.

- Lo usano lo scheletro (`examples/scheletro/src/test/pascal`, 10 verifiche) e l'emporio, che non è un
  modulo: le sue prove stanno con quelle del server (`pspd/src/test/pascal/emporio.livetests.pas`, 57
  verifiche; `./build.sh livetest -m pspd`). La bottega ha tutte le sue (`examples/bottega/src/test/pascal/bottega.livetests.pas`, 265 verifiche:
  negozio, area riservata, secondo fattore, fornitore esterno, API, relay della posta; vogliono `python3`
  per `tools/codice.py`, `fornitore_finto.py` e `relay_finto.py`). Il server ha le sue accanto a quelle
  dell'emporio (`server.livetests.pas`: dieci prove, una per argomento, che si lanciano anche da sole:
  `tools/livetest.sh pspd/target/TestRunner 16 --suite TServerLiveTests.ClassesInPages`). Molti visitatori
  insieme sono un `TLoadTask` (`testclient.load`, `RunParallel`); i segnali, il numero del processo e la
  memoria li dà `TTestSite` (`Signal`, `Pid`, `MemoryKb`). Il modulo della bottega aveva già un programma di test, che stampa
  le regole del sito per le risposte registrate: ora `testrunner.pas` fa le prove dal vivo con `LIVETEST=1` e
  stampa le regole (`regole.pas`, `PrintRules`) altrimenti. Un programma che esce da solo (un avvio
  rifiutato, `--migrate-status`) si aspetta con `WaitExit`; uno che riparte sulla stessa porta la prende
  con `UsePort`; l'uscita di un comando (`python3 tools/codice.py …`) la dà `CommandOutput`. Una prova che deve guardare o cambiare la base lo fa con `pspdb`
  (`TPspDbSession`), non col programma `sqlite3`.
- Il programma delle prove è fra i test che `./build.sh` compila e lancia, ma **prova davvero solo con
  `LIVETEST=1`**: senza dice che le ha saltate ed esce con 0. Per questo chi le lancia passa da
  `tools/livetest.sh PROGRAMMA N`, che mette la variabile e pretende l'ultima riga `ALL OK (N checks)`:
  prove saltate, o una verifica sparita, sono un errore. `./build.sh livetest -m scheletro` fa questo.
- Il cliente HTTP è suo (`testclient.http`, sopra `Net.Sockets`), non quello della libreria di Blaise:
  serve mandare un indirizzo com'è scritto (`/../README.md`) e leggere ogni riga di intestazione, anche
  le ripetute (due `Set-Cookie`); quello di Blaise tiene le intestazioni in un dizionario per nome
  (letto nel sorgente, non provato).
- Limiti: solo HTTP in chiaro verso 127.0.0.1, una connessione a richiesta; dei cookie si guarda solo
  il nome (non percorso, dominio, scadenza); nessun JavaScript e nessuna lettura dell'HTML.
- Cartelle di lavoro sotto `~/.cache/psp/NOME` (`SetWorkRoot`), tolte a fine prova; `LIVETEST_KEEP=1` le
  lascia. I suoi test (22) usano un server HTTP finto dentro il programma dei test.

## Le unità del motore

Tutte in `motore/src/main/pascal`.

| Unità | Che cosa fa |
|---|---|
| `psptranslate.pas` | pagina `.psp` → un solo testo Pascal; inclusioni; mappa riga/colonna dello script → pagina |
| `pspscript.pas` | l'interprete del Pascal delle pagine |
| `pspengine.pas` | il motore: inclusioni dentro la radice, `before.psp`, cache, oggetti delle pagine (`Request`, `Response`, `Server`, `Session`, `Application`, `DB`), indirizzi con parametri, errori riportati alla pagina |
| `pspdb.pas` | i dati per le pagine sopra la libreria `basedb`: basi definite all'avvio, `DB` e le istruzioni di `DB.Query` |
| `pspsession.pas` | sessioni in memoria e su file, token dei moduli, valori di `Application` |
| `psplock.pas` | il blocco per i dati condivisi, sopra il mutex del sistema |
| `psphttp.pas` | lo strato HTTP sopra `Net.Tcp`: richieste con corpo, risposte, connessioni, arresto |
| `pspstatus.pas` | lo stato di salute e le misure sulla porta di `--status-port`: `/live`, `/ready` coi controlli, `/metrics` («Stato di salute») |
| `pspjobs.pas` | i lavori in sottofondo e a orario del sito (`<job>`, `TPspJob`): quando tocca a ognuno, un giro, ciò che un lavoro vede («Lavori in sottofondo») |
| `pspjobqueue.pas` | la coda dei lavori nella base di dati (tabella `psp_jobs`): accodare, prendere una riga, riprovare, fallire; le lettere in coda; l'ultimo giro dei lavori a orario (`psp_job_runs`) («La coda») |
| `pspmetrics.pas` | i conti del programma (richieste, durate, posta, rifiuti del limite) e il loro testo nel formato di Prometheus; senza dipendenze dal motore |
| `pspserver.pas` | il gestore delle richieste: file statici, pagine, controller, `404.psp` e `500.psp` del sito, dettaglio degli errori con `--dev`, registro |
| `pspconfig.pas` | opzioni della riga di comando e file di configurazione |
| `pspdmain.pas` | il corpo del server come procedura (`PspRunHttpServer`): lo chiamano `pspd` e i programmi dei siti con oggetti propri |
| `psppaths.pas` | percorso chiesto → file da servire, con i divieti; `PspReadFile` |
| `pspformat.pas` | il formato di `FormatDateTime` e l'ora del server per il programma (qui un momento è un numero reale) |
| `pspdate.pas` | le date delle pagine: i record di `DateUtils` di Blaise (`TDate`, `TTime`, `TDateTime`, `TDuration`, `TInstant`, `TTimeZoneOffset`) come tipi già dichiarati, i loro metodi e le funzioni; `FormatDateTime` sui tipi nuovi |
| `pspnumber.pas` | i numeri reali scritti come li scrive Free Pascal: `FloatToStr`, `FormatNumber`, `FormatFloat` (provati su 3 000 numeri generati da Free Pascal: `motore/src/test/resources/numeri.txt`) |
| `psputil.pas` | `FormatNumber`, `FormatMoney`, `UrlSlug`, `IsEmail`, `IsDigits`, `OnlyChars`, `RandomNumber` |
| `pspvalid.pas` | sopra la libreria `validator`: i validatori per nome (`PspValidatorNamed`), i formati del sito (`PspSetFormats`), il testo italiano di ogni rifiuto (`PspFaultText`, `PspSetFaultText`), e `IsValid`, `ValueFault`, `ValueMessage`, `CleanValue`, `IsUrl`, `IsIban` per le pagine |
| `pspoidc.pas`, `pspjwt.pas` | sopra la libreria `authdb` (nomi del motore, messaggi in italiano): il cliente OpenID Connect (giro «authorization code» con PKCE, token d'identità RS256 controllato con le chiavi del fornitore) e i JWT in lettura; le richieste al fornitore con `Net.Http.Client` di Blaise, HTTPS da OpenSSL 3 del sistema (`libssl.so.3`, caricata alla prima richiesta: chi non usa OpenID non ne ha bisogno) |
| `pspqr.pas` | codici QR come disegno SVG (`QrCode` delle pagine, `PspQrSvg` per i programmi): modo a byte, versioni da 1 a 40, quattro livelli di correzione; senza dipendenze dal motore |
| `pspmail.pas` | posta di `Server.SendMail`: in una cartella o a un relay SMTP, anche col TLS; sopra la libreria `mailkit` (`PspMailText`: il testo italiano dei suoi rifiuti) |
| `pspmultipart.pas`, `pspupload.pas` | i moduli `multipart/form-data`; la cartella dei file caricati (nomi ammessi, salvataggio senza sovrascrivere, elenco, cancellazione) |
| `pspjsonbody.pas` | il corpo JSON di una richiesta (`application/json`, `…+json`) come campi, dove stanno quelli di un modulo; letto con `Json.Reader` di Blaise |
| `pspmigrate.pas` | le migrazioni dello schema sopra la libreria `migrationsdb`: la tabella `psp_migrations`, i passi compilati (`TPspMigrationStep`, `PspAddMigrationStep`), chi esegue i file `.psp`, i messaggi in italiano (`PspMigrationText`) |
| `psplogdb.pas` | gli appender `Database` dei registri sopra `basedb`: chi scrive le righe nelle basi di `--db`, il controllo all'avvio («Registri») |
| `psplog.pas` | i registri del server sopra la libreria `logkit`: la disposizione predefinita, `--log`, `--log-config`, la rilettura del file, SIGHUP, l'identificativo delle richieste («Registri») |
| `pspproblem.pas` | gli errori in JSON (RFC 9457, `application/problem+json`) e la regola che dice chi parla JSON (`Accept`, poi il tipo del corpo) |
| `pspimageinfo.pas`, `pspgd.pas`, `pspimage.pas` | tipo di un file dalla firma e misure di un'immagine dall'intestazione; collegamento a `libgd` e a TurboJPEG; riduzione e taglio delle immagini caricate |
| `psppassword.pas`, `psptotp.pas` | sopra la libreria `authdb` (https://github.com/francescotinti/authdb: nomi del motore, messaggi in italiano): impronte delle parole d'ordine, token monouso; i codici a tempo del secondo fattore |
| `pspratelimit.pas` | limite ai tentativi per chiave |
| `pspauth.pas` | chi è entrato: `TPspAuth`, la classe che il sito deriva per dire dove stanno gli utenti; accesso con nome e parola, tenuto nella sessione (`OGGETTI.md`, «Chi è entrato»); token personali, valori monouso e secondo fattore stanno nella base attraverso i depositi della libreria `authdb` |
| `pspbean.pas`, `pspbeangen.pas` | oggetti del sito nelle pagine, controller (`TPspController`), intercettori; il generatore del collegamento (programma `tools/pspbeans`) |
| `pspcontext.pas` | il file del sito (`--context`): legge l'XML con `Xml.Reader` di Blaise e registra ciò che dichiara. Il contenitore è in `pspbean.pas` (`TPspWiring`, scritto dal generatore per ogni controller, intercettore, classe degli errori, DAO e servizio; `DefineBean`, `ResolveBeans`, `Inject`): tutto risolto all'avvio in tabelle di numeri e indirizzi di funzioni, a ogni richiesta solo una ricerca per nome della classe e le assegnazioni (misurato sulla bottega: nessun costo, `HISTORY.md` 2026-12-20); gli oggetti di una richiesta stanno in `TPspBeanContext.RequestBeans` |
| `pspdispatch.pas` | il dispatcher dei controller (`TPspDispatcher`, sostituibile con `PspSetDispatcher`): trova il controller dell'indirizzo e lo esegue con gli intercettori; sceglie fra le azioni di un controller (`AddAction`: metodo HTTP e indirizzo → un metodo `published`, 405 con `Allow` se il metodo manca); chiama la classe degli errori del sito (`SetErrorHandler`) per i 404, i 405, le eccezioni dei controller e le pagine fallite; un'azione può ricevere un oggetto intero riempito dalla richiesta (classi `TPspRequestData`). Descritto in `OGGETTI.md`, «Il dispatcher» |
| `pspform.pas`, `psptable.pas`, `pspdao.pas`, `pspjson.pas` | per i siti con controller: modulo con validazione, tabella ordinabile a pagine, base dei DAO, JSON |
| `psporm.pas`, `pspmapping.pas` | il DAO generico (`TPspEntityDao`: `Get`, `Load`, `FindAll`, `Save`, `Update`, `SaveOrUpdate`, `Delete`; per esempio, con `TPspExample`: `FindFiltered`, `FindSome`, `FindFirst`, `CountFiltered`, `FindForTable`; la sessione delle entità, `TPspEntitySession`, cioè oggetti seguiti: `Find`, `Require`, `Query`, `Refresh`, `Evict`, e `Flush` che scrive le sole colonne cambiate, `Persist`, `Remove`) e la dichiarazione di come una classe sta in una tabella (metodo `Mapping`, `<entity>` nel file del sito); l'SQL lo compone il motore, nomi accettati solo se semplici, valori sempre parametri; all'avvio le classi con una tabella sono provate contro la base (`doc/OGGETTI.md`, «Il DAO generico») |
| libreria `pasbernate` | l'ORM: `pasbernate.core` ha piano, criteri, sessione (la porta: `TOrmSession`), oggetti seguiti (`TOrmIdentityMap`), linguaggio di query e cascata (`TOrmDao`, `TOrmHql`, `TOrmExample`); `pasbernate.meta` è il confine: il descrittore di una classe (`TOrmClass`), la porta verso la base (`TOrmDatabase`), i valori (`TOrmValue`); `pasbernate.mapping` la dichiarazione; `pasbernate.faults` i messaggi, con codice e parti. Nel motore `psporm.pas` è lo strato sopra: dà alla libreria le classi descritte dal generatore (`TPspOrmClass`), la sessione dei dati della richiesta (`TPspOrmDatabase`) e tiene i nomi `Psp…` (alias dei tipi della libreria); `pspmapping.pas` tiene i nomi della dichiarazione e i testi italiani dei messaggi (`TPspOrmTexts`) |
| `pspstdbeans.pas` | **generata** da `pspform.pas` e `psptable.pas`: se cambiano si rifà (il comando è nel test `TheStandardBindingIsCurrent`) |

Se cambia `pspbeangen.pas` si rifanno `motore/src/test/pascal/testbeansgen.pas` e `testactionsgen.pas` (i comandi
sono nei test). Modulo e tabella sono provati contro `tests/riferimento/tabella-modulo.txt`.

## Opzioni del server

Valgono per `pspd` e per i programmi dei siti (tutti chiamano `PspRunHttpServer`).

| Opzione | Significato |
|---|---|
| `--root=CARTELLA` | la radice del sito; obbligatoria |
| `--port=N` | porta su 127.0.0.1 (predefinita 8080) |
| `--dev` | mostra al client il dettaglio degli errori delle pagine; mai in produzione |
| `--quiet` | niente righe d'avvio |
| `--config=FILE` | file `.ini`: sezione `[psp]` con le stesse voci senza i trattini (`dev = 1` accende, `dev = 0` no), sezione `[db]` con una riga `nome = file o indirizzo` per base; una riga che comincia con `;` è un commento; la riga di comando prevale. Esempio in `deploy/psp.ini` |
| `--sessions=FILE` | sessioni salvate ogni 30 secondi e all'arresto, rilette all'avvio (un file rovinato non impedisce l'avvio: si parte senza sessioni) |
| `--session-store=db:NOME` | sessioni nella base `NOME` di `--db` (tabella `psp_session_values`, creata all'avvio se manca): più programmi le condividono e un riavvio non le perde. Non sta insieme a `--sessions` |
| `--session-store=redis://[:PAROLA@]HOST[:PORTA][/NUMERO]` | lo stesso, in Redis o Valkey (parola d'ordine anche da `PSP_REDIS_PASSWORD`; senza TLS) |
| `--max-sessions=N` | tetto delle sessioni (predefinito 10 000; da 1 a 10 000 000) |
| `--max-request=KB` | tetto del corpo di una richiesta (predefinito 1024; da 1 a 1 048 576): oltre, 413 |
| `--threads=N` | quanti thread eseguono le fibre; 0, il predefinito, è uno per processore (al più 1024) |
| `--read-timeout=SECONDI` | dopo quanti secondi di silenzio una connessione viene chiusa (da 1 a 3600); 0, il predefinito, è nessun tempo massimo |
| `--status-port=PORTA` | una seconda porta su 127.0.0.1 con lo stato di salute e le misure (`/live`, `/ready`, `/metrics`: «Stato di salute»); diversa da `--port`; senza l'opzione non c'è |
| `--statement-cache=N` | quante istruzioni preparate tiene ogni connessione a una base fra una pagina e l'altra (64 se non si scrive, fino a 4 096; 0: nessuna): «SQLite», «PostgreSQL», «MySQL e MariaDB» |
| `--job-workers=N` | quanti lavori in sottofondo del sito girano insieme (1 se non si scrive, fino a 16; 0: non girano): «Lavori in sottofondo» |
| `--stop-delay=SECONDI` | dopo il segnale d'arresto il sito serve ancora tutto per quei secondi (da 0, il predefinito, a 300), mentre `/ready` dice già 503: serve solo se qualcuno interroga `/ready` («Chi legge `/ready`, e l'arresto») |
| `--db=NOME=FILE` oppure `--db=NOME=postgres://…`, `mysql://…` | una base di dati, ripetibile (vedi «Dati») |
| `--uploads=CARTELLA` | dove le pagine salvano i file caricati; deve esistere e stare fuori dalla radice |
| `--views=CARTELLA` | le viste dei controller; deve esistere e stare fuori dalla radice |
| `--context=FILE` | il file del sito (XML): oggetti per le viste, DAO e servizi con chi li riceve, controller e indirizzi (`OGGETTI.md`, «Il file del sito»). Fuori dalla radice; un file sbagliato ferma l'avvio dicendo l'elemento e il motivo |
| `--migrations=NOME=CARTELLA` | le migrazioni della base `NOME` (una di `--db`): i file SQL numerati della cartella che la base non ha ancora si applicano all'avvio. Ripetibile, una per base; la cartella sta fuori dalla radice. Vedi «Migrazioni» |
| `--no-migrate` | non applica le migrazioni all'avvio |
| `--migrate-status` | scrive a che punto è ogni base e esce senza avviare il server né toccare le basi: esito 0 se è tutto applicato, 1 se manca qualcosa |
| `--schema=NOME` | scrive la bozza di ciò che manca nella base `NOME` perché corrisponda alle classi conservate del sito (`create table`, `alter table … add column`, indici) e esce senza avviare il server né toccare la base, migrazioni comprese: esito 0 se non manca nulla, 1 se ha scritto istruzioni («Migrazioni», sotto) |
| `--mail=smtp://HOST[:PORTA]`, `smtp+starttls://HOST[:PORTA]`, `smtps://HOST[:PORTA]` oppure `--mail=dir:CARTELLA`, `--mail-from=INDIRIZZO` | la posta di `Server.SendMail` e degli appender `SMTP` dei registri: un relay in chiaro (porta 25), con STARTTLS (587), col TLS dall'inizio (465), o una cartella |
| `--mail-ca=FILE.pem` | altri certificati di cui fidarsi per il TLS della posta (un relay con un'autorità propria) |
| `--mail-password-file=FILE` | la parola d'ordine dell'utente scritto in `--mail` (`smtps://UTENTE@HOST`); in alternativa `PSP_MAIL_PASSWORD` nell'ambiente |
| `--public-url=https://HOST[:PORTA]` | ciò che restituisce `Server.PublicUrl`; un valore non valido ferma l'avvio. Il motore non ricava mai l'indirizzo del sito dalla richiesta |
| `--trust-proxy` | si fida di `X-Forwarded-For` (indirizzo del visitatore) e di `X-Forwarded-Proto` (cookie `Secure` quando il proxy dichiara `https`): solo dietro un proxy che scrive lui quelle intestazioni |
| `--compress` | le risposte 200 di testo (HTML, CSS, script, JSON, XML, SVG) oltre 1 KB partono compresse con gzip per chi manda `Accept-Encoding: gzip`, con `Vary: Accept-Encoding`. Spenta se non la si chiede: dietro nginx la compressione la fa lui (`deploy/nginx.conf`), e non vanno accese tutte e due |
| `--log=FILE` | registro: una riga per richiesta (ora, indirizzo, metodo, stato, millisecondi, percorso, eventuale errore), aggiunta in fondo; i caratteri di controllo sono tolti; SIGHUP riapre il file |
| `--log-config=FILE` | i registri li decide un file `.properties` in stile log4j2 («Registri», più sotto): dove va che cosa, da quale livello, file che ruotano, JSON; riletto quando cambia. Non sta insieme a `--log` e `--log-level` |
| `--log-level=LIVELLO` | senza file dei registri: da quale livello si scrive sull'uscita (`trace`, `debug`, `info`, `warn`, `error`, `fatal`, `off`); `--quiet` vale `warn` |

Un'opzione sconosciuta, una bandiera con un valore o un'opzione senza il suo valore fermano l'avvio («Opzione
non riconosciuta», esito 2). Vale anche per `--time-limit`, `--memory-limit`, `--max-fields` e `--no-cache`, che la
versione per Free Pascal aveva e questa no: un limite che il server non applica non si accetta in silenzio. Una parola d'ordine nell'indirizzo di una base data sulla riga di comando è segnalata all'avvio.

## Formato delle pagine

- `<% istruzioni %>` — istruzioni nude; le variabili valgono per tutta la pagina.
- `<%= espressione %>` — scrive il valore **così com'è, senza codifica**, come in ASP (decisione
  dell'utente). Accetta stringhe, numeri, booleani.
- `<%! dichiarazioni %>` — `var`, `type`, `const`, funzioni e procedure: finiscono prima del `begin`.
- `<!--#include file="x.inc"-->` (relativo al file che include) e `<!--#include virtual="/x.inc"-->`
  (relativo alla radice): il file è tradotto al posto della direttiva. Fino a 16 livelli, cicli rifiutati,
  solo file sotto la radice, al più 1 MB ciascuno. Gli errori nominano il file incluso; se un file incluso
  cambia, la pagina si ricompila. Una direttiva scritta male è un errore di traduzione, non testo.
- Regole da sapere scrivendo una pagina:
  - **tutto ciò che viene dalla richiesta va scritto con `<%= Server.HTMLEncode(x) %>`**: non c'è codifica
    automatica (vale anche per ciò che si rilegge dalla base di dati);
  - ogni istruzione di un blocco finisce con `;` (il traduttore non lo aggiunge);
  - un `if`/`for` che attraversa dell'HTML vuole `begin … end`:
    `<% if x then begin %>…<% end else begin %>…<% end; %>`;
  - il primo `%>` chiude il blocco, anche dentro una stringa.

## Oggetti disponibili nelle pagine

ASP usa `("x")`, qui `('x')` per i metodi e `['x']` per le proprietà. Guida completa in `MANUALE.md`.

| Oggetto | Membri |
|---|---|
| `Log` | `Trace(s)`, `Debug(s)`, `Info(s)`, `Warn(s)`, `Error(s)`, `Enabled('livello')`: i registri del server («Registri») |
| `Request` | `Id`, `QueryString('n')`, `Form('n')`, `QueryCount('n')`, `QueryItem('n', i)`, `FormCount('n')`, `FormItem('n', i)` (valori ripetuti, da 1), `FileCount`, `FileField(i)`, `FileName(i)`, `FileType(i)`, `FileSize(i)`, `SafeFileName(i)`, `SaveFile(i, nome)` (file caricati, da 1), `FileKind(i)`, `FileImageWidth(i)`, `FileImageHeight(i)`, `SaveImage`, `SaveImageCropped`, `Cookies('n')`, `ServerVariables('n')` (`REQUEST_METHOD`, `QUERY_STRING`, `URL` e `PATH_INFO`, `REMOTE_ADDR`, `HTTP_*`; vuoto per le altre), `Request['n']` (query string, poi form) |
| `Response` | `Write(x)`, `Redirect(url)` e `RedirectPermanent(url)` (terminano la pagina), `Finish` (termina inviando l'output: il `Response.End` di ASP, perché `end` è parola riservata), `AddHeader(n, v)`, `Clear`, `Status` (es. `'404 Not Found'`), `ContentType`, `Cookies['n'] := v`, `SetCookie(n, v, giorni, httpOnly)`, `SendFile(nome)` (un file caricato; termina la pagina), `Expires := minuti` (0 = `no-store`). `Flush` è riconosciuto ma dà l'errore «non c'è ancora in questa versione» |
| `Server` | `HTMLEncode(s)`, `URLEncode(s)`, `URLDecode(s)`, `RateLimit`, `RateRetryAfter`, `RateClear`, `RandomToken`, `TokenHash`, `UploadExists(nome)`, `DeleteUpload`, `UploadCount`, `UploadName`, `UploadKind`, `UploadImageWidth`, `UploadImageHeight`, `ResizeUpload`, `ResizeUploadCropped`, `Route` (solo in `global.psp`), `SendMail`, `MailEnabled`, `MailHtml`, `MailReplyTo`, `MailCc`, `MailBcc`, `MailAttach`, `MailAttachUpload`, `PublicUrl` |
| `Session` | `Session['n']` in lettura e scrittura, `Abandon`, `SessionID`, `CsrfToken`, `CheckCsrf(v)`, `OnceToken`, `CheckOnce(v)` (token di un invio solo: sedici per sessione, fra i suoi valori coi nomi `psp.once.TOKEN`), `Regenerate`, `Timeout` (minuti, da 1 a 1440) |
| `Application` | `Application['n']` in lettura e scrittura (anche `Contents`; 1 MB in tutto, persi al riavvio), `Lock`, `Unlock` |
| `DB` | `Prepare('base', sql)`, `Query` (tipo `TPspQuery`), `Param('n', v)`, `ParamNull('n')`, `Execute`, `EOF`, `Next`, `Field('c')`, `FieldInt('c')`, `FieldFloat('c')`, `FieldDate('c')`, `FieldTime('c')`, `FieldDateTime('c')`, `FieldInstant('c')`, `FieldIsNull('c')`, `FieldCount`, `FieldName(i)` (da 1), `LastId`, `BeginTransaction('base')`, `Commit('base')`, `Rollback('base')` |

Funzioni libere dell'ospite: le date di Blaise (`pspdate.pas`: i tipi `TDate`, `TTime`, `TDateTime`, `TDuration`,
`TInstant`, `TTimeZoneOffset` coi loro metodi, e `MakeDate`, `ParseDate`, `InstantNow`, `LocalNow`, `DateAddDays`…:
l'elenco è nel manuale, «Date e ore»), `FormatDateTime(f, d)`,
`FormatFloat(f, x)`, `FormatNumber`, `FormatMoney`, `Utf8Length(s)`, `Utf8Copy(s, da, quanti)`, `UrlSlug`,
`OnlyChars`, `IsDigits`, `IsEmail`, `IsValid`, `ValueFault`, `ValueMessage`, `CleanValue`, `IsUrl`, `IsIban`, `RandomNumber`, `QrCode`, `RandomToken`, `PasswordHash`, `PasswordCheck`, `Flash`,
`SetFlash`. Un membro che un oggetto non ha dà l'errore «… non c'è ancora in questa versione», che una pagina
può prendere con `try`.

I valori di `Session` e `Application` sono valori «variante» dell'interprete (`TPspValue.Loose`): prendono il
tipo della variabile a cui si assegnano o del parametro a cui si passano; due testi restano testi per `+` e
per i confronti; un testo accanto a un numero dev'essere scritto come un numero (`'42' + 1` fa 43,
`'testo' + 1` e `'' + 1` sono errori); un reale diventa intero arrotondando al pari; un booleano accanto a un
numero vale −1 o 0.

## L'interprete (`pspscript.pas`)

Legge il testo prodotto dal traduttore, costruisce un albero una volta sola e lo esegue a ogni richiesta.
L'albero compilato (`TPspCode`, `TPspNode`) sta in cache ed è condiviso fra le richieste: **in esecuzione non
si scrive mai in un nodo**, se serve se ne crea uno nuovo. Una pagina modificata (o un suo file incluso, o
`before.psp`) è riletta alla richiesta dopo: la cache guarda data di modifica e dimensione di ogni file da cui
la pagina dipende.

- **Capisce**: `var`, `const`, `type` (record, nomi di tipo, classi), procedure e funzioni (parametri per
  valore, `const`, `var`; variabili locali; `Result`; `forward`; ricorsione), `if`, `while`, `repeat`,
  `for … to/downto`, `case` (anche con intervalli), `try … except`, `try … finally`, `Exit`, `Break`,
  `Continue`; interi a 64 bit, reali, stringhe, caratteri, booleani, `array of`, record.
- **Funzioni predefinite**: `Write`, `IntToStr`, `StrToInt`, `StrToIntDef`, `FloatToStr`, `StrToFloat`,
  `Length`, `Copy`, `Pos`, `Trim`, `UpperCase`, `LowerCase`, `Inc`, `Dec`, `Chr`, `Ord`, `Abs`, `Round`,
  `Trunc`, `SetLength`, `Delete`, `Insert`, `High`, `Low`.
- **Il Pascal che le pagine vedono** è quello classico, non il dialetto di Blaise: stringhe contate da 1,
  `Pos` dà 0 se non trova. `and` e `or` valutano sempre tutti e due gli operandi. `StrToInt` di un testo
  che non è un numero è un errore. `Inc(X, N)` e `Dec(X, N)` con due argomenti sono accettati; `Abs` di un
  intero dà un intero; `div` con un reale è un errore.
- **I controlli sui tipi avvengono eseguendo**, non leggendo: un'assegnazione col tipo sbagliato è un errore
  d'esecuzione su quella riga, non di compilazione.
- **Errori**: in italiano, con file, riga e colonna della pagina (o del file incluso). Errore di
  compilazione: la posizione del nome incriminato; errore d'esecuzione: l'inizio dell'istruzione. I nomi
  escono in minuscolo.
- **Isolamento**: lo script non vede file, processi o rete; solo le funzioni predefinite e gli oggetti
  registrati uno per uno (`TPspHost`).
- **Limiti per esecuzione**: venti milioni di istruzioni, 8 MB di output, 8 MB per un testo composto con `+`
  (`MaxText`), 200 chiamate una dentro l'altra, annidamento di espressioni e istruzioni, un milione di oggetti. Superarli dà un «errore di limite» con
  riga e colonna, che `except` non prende, e un 500; il server continua. Non c'è un tetto di tempo né di
  memoria complessiva per pagina: i tetti sono sulle istruzioni eseguite e sulla lunghezza di ogni testo. Ogni pagina gira nella fibra della connessione,
  con 4 MB di stack (riservati, non occupati).
- **Non ci sono**: array di lunghezza fissa, insiemi, `with`, `raise`, `on E: … do`, costanti locali,
  procedure annidate, `Variant`.
- Un letterale reale con più di 15 cifre o un esponente oltre ±22 può differire nell'ultima cifra da ciò che
  scriverebbe Free Pascal; `FormatNumber` di un numero enorme (`1.5e300`) scrive tutte le cifre. Di
  `FormatDateTime` mancano i codici `t`, `c` e `ddddd` (errore che lo dice).
- **Date**: i tipi sono record che l'ospite dichiara (`TPspHost.AddRecordType`): uno solo per tutto il programma,
  creato all'avvio, condiviso fra le richieste e mai modificato. Un membro che non è un campo è una funzione
  dell'ospite di nome «tipo.membro» che riceve il record per primo (`CallHost`). Come ogni record si copiano
  all'assegnazione; non si confrontano con `=`, non si scrivono con `Write`, non si conservano in `Session`.
  `ParseDate` e `MakeDate` non controllano che la data esista e non guardano che cosa segue il testo (è così in
  Blaise): i controlli sono funzioni nostre, `IsDate`, `IsTime`, `IsDateTime` su un testo e `IsValidDate`,
  `IsValidTime`, `IsValidDateTime` su un valore. `DateAddDays` e `DateDiffDays` di Blaise passano per un istante
  (nanosecondi in 64 bit): fuori dagli anni 1678–2262 danno una data sbagliata senza errore. Verso una base di
  dati una data parte coi `BindDate`, `BindTime`, `BindDateTime` di `basedb` (PostgreSQL la riceve col suo tipo,
  le altre come testo ISO); `DB.FieldDate`, `DB.FieldTime` e `DB.FieldDateTime` leggono una colonna di data o un
  testo ISO a numeri interi (`AsDate`, `AsTime`, `AsDateTime`, `DbParseIsoDateTime`), di qualsiasi anno; di una
  data `DB.FieldFloat` è un errore. Negli oggetti del sito (`pspbean`) `TDate`, `TTime`, `TDateTime` e `TInstant`
  sono tipi ammessi per proprietà, parametri e risultati; `CopyTo`, gli argomenti delle azioni, `MapRow` e `PspJsonOf`
  (testo ISO) li conoscono (`doc/OGGETTI.md`). La data zero (`0000-00-00`) parte come `NULL` (misurato il 2026-12-19: scritta come testo,
  PostgreSQL la rifiuta, MariaDB e MySQL 8 in un `cast` la accettano, SQLite la tiene). Un `TInstant` parte con `BindInstant` (ora universale; `timestamptz` su
  PostgreSQL) e si rilegge con `DB.FieldInstant` (`AsInstant`), solo per gli anni 1678–2261. Il numero reale di `AsMoment` serve ancora solo a `DB.Field`, che scrive
  una data come la scriveva SQLdb (`9-12-26`).

### Classi nelle pagine

Una pagina può dichiarare classi (`type T = class … end`) e creare oggetti. Le pagine di prova stanno in
`tests/pagine-classi` e le prova `server.livetests.pas`. Come si scrivono è nel manuale (`MANUALE.md`, «Classi nella
pagina»).

- **C'è**: campi, metodi, costruttori con argomenti, `Self`, membri usati per nome dentro i metodi, `nil`,
  `=` e `<>`, `T = class;` per due classi che si citano, oggetti in array, record, parametri e risultati;
  `class(Base)`, `virtual`, `override`, `abstract`, `inherited` (anche da solo), `is`;
  `private`, `protected`, `public`, `property … read … write`.
- **Visibilità**: controllata alla compilazione (`CheckVisible`) dove si nomina il membro: `private` vale
  per la sola classe (come `strict private` di Delphi, non per tutta l'unità), `protected` anche per chi
  la estende. **Proprietà**: `nkProperty` tiene il nodo che legge e quello che scrive (un campo o la
  chiamata di un metodo); la scrittura con un metodo costruisce la chiamata all'esecuzione, perché
  l'albero è condiviso fra le richieste e non si tocca.
- **Ereditarietà**: la classe che estende copia gli elenchi di campi e metodi della base e aggiunge i suoi
  in coda, così le posizioni restano quelle; `override` mette la procedura nuova al posto di quella della
  base, un metodo ridichiarato senza `override` va in coda (nasconde, non sostituisce). `inherited` è
  `nkCallInherited`, con la procedura già scelta alla compilazione. Un tipo va bene se la classe
  dell'oggetto è quella attesa o una che la estende (`DescendsFrom`), controllato all'esecuzione.
- **Come è fatto**: un oggetto è un `TPspInstance` (valore `vkInstance`, tipo `tyClass`); un metodo è una
  procedura dello script con `Self` nella casella 1, chiamata passando per l'elenco dei metodi della classe
  dell'oggetto (`nkCallMethod`); `Classe.Create` è `nkNew`.
- **Memoria**: l'esecuzione tiene l'elenco degli oggetti creati e a fine pagina ne svuota i campi
  (`ReleaseInstances`): con l'ARC due oggetti che si tengono a vicenda non verrebbero mai rilasciati.
  Misurato con `server.livetests.pas`: 6000 richieste da mille oggetti a coppie l'una, memoria ferma (da 19 368 a
  19 432 kB). Il tetto è un milione di oggetti per pagina.
- **Confine con l'ospite**: un oggetto della pagina dato a un oggetto del sito è un errore d'esecuzione; una
  classe della pagina non può avere il nome di un tipo dell'ospite.
- **Oggetti in `Session` e `Application`**: chi li conserva lo dichiara (`TPspHostObject.AcceptsPageObjects`).
  L'argomento è serializzato (nome della classe, poi nome e valore di ogni campo, con le lunghezze scritte;
  array, record e oggetti dentro l'oggetto compresi) in un valore `vkSnapshot`, che `PspEncodeStored` scrive
  col marcatore `o`; alla lettura nasce un oggetto nuovo della classe che la pagina dichiara con quel nome,
  senza eseguire il costruttore, e i campi si riempiono per nome secondo il tipo di oggi. È una copia:
  nessun oggetto è condiviso fra richieste. Limiti: 32 livelli (un ciclo è un errore), niente oggetti
  dell'ospite nei campi, riferimenti condivisi duplicati; un oggetto compilato del sito che legge quella
  chiave riceve un errore (`ForBean` in `pspengine.pas`).
- **Interfacce** (`type I = interface … end`, `interface(Base)`, `class(Base, I1, I2)`): un'interfaccia è
  un `TPspType` di tipo `tyClass` con `IsInterface`, senza campi, coi metodi tutti senza corpo; non entra in
  `TPspCode.Classes` e non si crea. La classe tiene in `Interfaces` quelle che realizza (anche quelle della
  base) e `CheckImplements` controlla alla compilazione che abbia ogni metodo, `public` e con la stessa
  intestazione. `DescendsFrom` vale anche per un'interfaccia (assegnazioni, parametri, `is`, oggetti
  conservati). Una chiamata da una variabile del tipo dell'interfaccia è un `nkCallMethod` con `ByName`: la
  posizione del metodo nell'interfaccia non è quella nella classe, quindi all'esecuzione il metodo si cerca
  per nome nella classe dell'oggetto (dall'ultimo: vale anche uno ridichiarato senza `override`).
- **Non c'è**: metodi di classe, overload, proprietà con indice, proprietà e GUID nelle interfacce,
  distruttori, `as` e le
  conversioni di tipo.
- Parole riservate in più: `class`, `constructor`, `destructor`, `inherited`, `is`, `interface`.

Il sito che le usa è `examples/bottega`: i pezzi di pagina che tornano più volte sono classi dichiarate in
`examples/bottega/views/before.psp` (`TComponente` con `Scrivi` astratto; `TVetrina`; `TCampo` con
`TCampoTesto` e `TCampoParola`; `TPassi`) e le viste scrivono
`TCampoTesto.Create('nome', 'Nome', 'text').Scrivi`. La scheda di un prodotto mostra i «Visti di recente»: un
oggetto `TVisti` delle viste tenuto in `Session`, senza una riga di codice compilato; si ricorda solo a chi ha
già una sessione, perché una pagina pubblica non ne apra.

## Lo strato HTTP (`psphttp.pas`)

Nostro, sopra le connessioni TCP e le fibre della libreria di Blaise: una fibra per connessione, richieste
una dopo l'altra finché il cliente chiude. La pagina gira in quella stessa fibra. Le fibre si riusano: finita
una connessione aspettano la prossima, e se ne creano di nuove solo quando sono tutte occupate (fino a 256
restano pronte).

L'uso delle fibre è stato confrontato con l'esempio dell'autore di Blaise
([blaise-microservice-demo](https://github.com/graemeg/blaise-microservice-demo)): lì c'è
`THttpFiberServer` con `SpawnFiber` e `RunSchedulerMC(0)`, e fibre figlie attese con `TTaskGroup`. Qui
restano `SpawnFiber`, `RunSchedulerMC` e le letture e scritture della libreria; al posto del resto c'è
codice nostro, nato per i difetti elencati sotto. Quelli di `THttpFiberServer` oggi non ci sono più, ma
non può prendere il posto del nostro (confronto del 2026-12-19, [`HISTORY.md`](HISTORY.md)): le sue fibre hanno
lo stack della libreria (64 KB, le pagine ne vogliono 4 MB), non dà l'indirizzo del visitatore né la query
com'è arrivata, non ha tempi massimi né arresto ordinato, e accetta richieste che il nostro rifiuta. I dati condivisi (sessioni, `Application`, cache delle
pagine, limite ai tentativi) sono protetti da `psplock.pas`, un mutex del sistema: fra `Lock` e
`Unlock` non si fa nulla che sospenda la fibra.

- Le richieste si leggono con un lettore nostro (`TPspRequestReader`): un blocco per connessione (4 KB,
  raddoppia se le intestazioni non ci stanno) e il corpo ricevuto direttamente nel suo testo, senza `Read` e
  `ReadFull` della libreria (vedi sotto, la memoria sopra i 2 KB).
- HTTP/1.0 e 1.1; connessioni persistenti (in 1.0 solo se chieste); `HEAD` senza corpo; risposta in un
  solo invio. Ogni risposta porta `X-Content-Type-Options: nosniff`.
- **Intestazioni di sicurezza**: ogni risposta che passa dal sito (pagine, file, errori, rimandi) porta anche
  `X-Frame-Options: DENY` (la pagina non si mostra nella cornice di un altro sito),
  `Referrer-Policy: strict-origin-when-cross-origin` e `Cross-Origin-Opener-Policy: same-origin`. Una pagina
  o un controller che imposta una di queste (`Response.AddHeader`, `Header`) vince: il server non ne aggiunge
  una seconda. Il sito le cambia nel file del sito (`--context`), per tutto o per indirizzo:
  `<security frame="sameorigin"/>`, `<security path="/api" frame="allow" referrer="off" opener="off"/>`.
  `frame`: `deny`, `sameorigin`, `allow` (nessuna intestazione); `referrer`: una politica di
  `Referrer-Policy` oppure `off`; `opener`: `same-origin`, `same-origin-allow-popups`, `unsafe-none`
  oppure `off`. Per un indirizzo vale la regola del percorso più lungo che lo copre; ciò che non scrive lo
  eredita dalla regola del percorso più corto (`/admin` da `/`), e in mancanza dal predefinito; l'ordine nel
  file non conta; due regole sullo stesso percorso fermano l'avvio. Non le portano le risposte che il server
  dà prima di arrivare al sito (una richiesta che non si legge: 400, 413, 431).
- **`Content-Security-Policy`**: la dichiara il sito, il motore non ne ha una sua (non sa che cosa carica
  un sito): `<security csp="default-src 'self'; frame-ancestors 'none'"/>`. Il testo va nell'intestazione
  com'è; all'avvio si controlla solo la forma (una riga, ASCII, ogni direttiva col suo nome), non il senso.
  `csp-report-only="…"` manda `Content-Security-Policy-Report-Only`: il browser segnala nella sua console ciò
  che bloccherebbe, senza bloccarlo; è il modo di provare una politica. Le due possono stare insieme. Per
  indirizzo come le altre (`<security path="/admin" csp="…"/>`), ed ereditate allo stesso modo: una regola
  per `/admin` che non scrive `csp` ha quella del sito; per non averla, `csp="off"`. Una pagina o un
  controller che manda la sua vince. Non c'è il `nonce` per gli script scritti nelle pagine, né la raccolta
  dei rapporti (`report-to` si può scrivere nella politica, ma il server non ha un indirizzo che li riceve).
  Negli esempi: lo scheletro la applica (`default-src 'self'; base-uri 'self'; form-action 'self';
  frame-ancestors 'none'`: script, stile e immagini solo dal sito, nulla scritto dentro le pagine), la bottega
  la manda come `csp-report-only`; `deploy/psp.ini` ha l'esempio per un sito di sole pagine. Provato il
  2026-12-24 in Firefox con quella politica applicata: il disegno di `QrCode` (un SVG dentro la pagina) si
  vede, lo stile di un file del sito vale, uno stile e uno script scritti nella pagina sono bloccati.
  Con nginx davanti le intestazioni le mette il server, non `add_header`: altrimenti arrivano doppie.
- **HSTS** (`Strict-Transport-Security`), solo se il sito la chiede: `<security hsts="31536000"/>` nella
  regola di tutto il sito (senza `path`: il browser la ricorda per il nome del sito), con
  `hsts-subdomains="true"` per i nomi sotto. Il server la manda solo alle richieste che il proxy dichiara
  arrivate in HTTPS (`X-Forwarded-Proto: https`), quindi vuole `--trust-proxy`: senza, l'avvio si ferma
  dicendolo. È spenta se non la si chiede perché non si ritira dal server: un browser che l'ha ricevuta
  rifiuta HTTP per quel nome per tutti i secondi scritti. Per toglierla si scrive `hsts="0"` e si aspetta che
  i visitatori ripassino. Conviene cominciare con una durata breve (`hsts="300"`). Non c'è `preload`.
- Corpo con `Content-Length`, fino a `--max-request`: oltre, 413.
- Dopo un rifiuto chiude solo la scrittura e butta ciò che il cliente sta ancora mandando, per 2 secondi al
  più e fino al doppio di `--max-request`, poi chiude: così il rifiuto si legge (chiudendo subito il sistema
  tronca la connessione e la risposta può perdersi).
- Rifiuta e chiude: riga di richiesta malformata (400), versione sconosciuta (505), indirizzo oltre
  8 KB (414), intestazioni oltre 64 KB o più di 100 (431), nome d'intestazione con spazi o righe di
  continuazione (400), due `Content-Length` diversi (400), `Transfer-Encoding` (501: davanti c'è un
  proxy che manda la lunghezza). Un `%XX` sbagliato o un `%00` nel percorso dà 400.
- Un'intestazione di risposta o un cookie con un a capo è rifiutato: una pagina non può spezzare la risposta.
- L'indirizzo del visitatore (`REMOTE_ADDR`) è quello della connessione; con `--trust-proxy` l'ultimo
  di `X-Forwarded-For`.
- Ascolta solo su 127.0.0.1. **Senza `--read-timeout` non ha tempi massimi**: una connessione ferma resta
  aperta finché il cliente non la chiude. Con `--read-timeout=SECONDI` una connessione che tace per quel
  tempo, in lettura o in scrittura, viene chiusa: prima di una richiesta, fra una richiesta e l'altra, a metà
  di una richiesta (il conto riparte a ogni pezzo ricevuto: chi manda un byte ogni tanto non è fermato). È
  spento se non lo si chiede perché con i tempi massimi la memoria di un server sale di 2-3 MB nelle prime
  diecimila richieste prima di fermarsi, e le verifiche di memoria di `server.livetests.pas` sono tarate senza
  (`HISTORY.md`, 2026-12-18). Davanti va **sempre** un proxy con i suoi tempi massimi, come nginx, anche in
  prova su una macchina esposta.

**Arresto**: SIGTERM o SIGINT → `/ready` (sulla porta dello stato) passa a 503, e da lì ogni risposta chiude la
sua connessione; per `--stop-delay` secondi (0 se non si scrive) il sito serve ancora tutto; poi smette di
ascoltare, e una richiesta che arriva su una connessione rimasta aperta riceve `503` con `Retry-After: 5` e
`Connection: close` (non è cominciata: chi l'ha mandata può riproporla); si aspettano le richieste in corso
(al più 10 secondi), si salvano le sessioni (con `--sessions`), esce con 0. Quel 503 lo dà lo strato HTTP:
non ha le intestazioni del sito e non compare nei registri delle richieste. Opzioni sbagliate → esito 2. Porta occupata o `global.psp`
fallita → esito 1.

**In produzione**: il programma (`pspd` o quello del sito) come servizio systemd dietro nginx con proxy HTTP
(`deploy/`). Il tetto vero al corpo delle richieste e i tempi massimi sull'intera richiesta vanno messi nel
proxy.

Misure (50 clienti, stessa macchina, 24 thread): file statico 80 000 richieste al secondo su connessioni
persistenti e 25 000 con una connessione per richiesta; `www/index.psp` 80 000 e 18 000. Memoria: ferma
(meno di 2 byte a richiesta su 100 000 richieste, in tutti i casi: file, pagine, errori, con e senza
connessioni persistenti); con 10 000 sessioni aperte, il tetto, 33 MB. Le altre misure sono in
`PRESTAZIONI.md`; mai misurare su un server avviato con `--dev`.

## Stato di salute (`pspstatus.pas`)

Con `--status-port=PORTA` il programma apre una seconda porta, anche lei solo su 127.0.0.1, per chi sorveglia
il servizio (systemd, un bilanciatore, uno script): non è quella del sito, quindi il proxy non la inoltra e
da fuori non si vede. Senza l'opzione non c'è. È il «health» di Spring Boot Actuator sulla sua porta di
gestione.

| Indirizzo | Risposta |
|---|---|
| `GET /live` | 200 e `{"status":"ok"}` finché il programma risponde |
| `GET /ready` | 200 se può servire le richieste, 503 se un controllo non passa; in JSON, controllo per controllo |
| `GET /metrics` | le misure, nel formato di testo di Prometheus («Misure», più sotto) |

    {"status":"fail","checks":[{"name":"server","status":"ok"},{"name":"db:main","status":"fail","problem":"…"}]}

I controlli di `/ready`, in quest'ordine:

- `server`: non passa quando è arrivato il segnale d'arresto («arresto in corso»);
- `db:NOME`, uno per base di `--db`: una connessione e un'istruzione che legge (`select 1`; su SQLite il
  catalogo, perché `select 1` non tocca il file);
- `sessions`, solo con le sessioni in Redis o Valkey: un `PING` (con le sessioni in una base vale il controllo
  di quella base);
- quelli del sito, col loro `id`: classi che derivano da `TPspHealthCheck` (`OGGETTI.md`, «Il file del sito»);
  la bottega ne ha uno, sulla cartella delle foto, e mostra controlli e numeri in `/admin/stato`
  (`PspStatus()`: c'è anche senza `--status-port`);
- `jobs`, solo in un sito con `<job-queue>` e coi lavori accesi: non passa se chi fa girare i lavori
  non è riuscito a leggere la coda l'ultima volta che ci ha provato (la base non risponde, la tabella
  manca). Le righe fallite **non** lo fanno fallire: un lavoro andato male non toglie il programma dal
  servizio; si contano nelle misure, e lì va messo l'allarme.

Gli esiti di basi, sessioni e sito si tengono 5 secondi (`PspHealthCacheMs`): chi interroga spesso non pesa su
di loro, e un guasto si vede al più 5 secondi dopo. L'arresto si guarda a ogni richiesta. Quando la porta
risponde l'avvio è finito: migrazioni e codice d'avvio vengono prima dell'ascolto, quindi non c'è un
controllo «avvio in corso». Le altre richieste ricevono 404, un metodo diverso da `GET` e `HEAD` 405. Le
risposte non passano dai registri delle richieste.

### Chi legge `/ready`, e l'arresto

All'arresto (SIGTERM) `/ready` passa subito a 503, e con `--stop-delay=SECONDI` il sito serve ancora tutto
per quel tempo prima di smettere d'ascoltare. L'attesa serve **solo a chi interroga `/ready` da sé**, e va
scelta più lunga del tempo che gli occorre per accorgersene (intervallo delle interrogazioni per il numero di
fallimenti che vuole):

- un bilanciatore con controlli attivi (HAProxy con `option httpchk`, NGINX Plus con `health_check`) o
  Kubernetes (`readinessProbe`) tolgono il programma dal giro prima che smetta d'ascoltare, e da lì non
  gli mandano più richieste;
- **nginx gratuito non interroga nessuno**: si accorge che un programma non c'è solo quando una richiesta vera
  fallisce (`max_fails`, `fail_timeout`), e con un solo server nel gruppo non lo esclude mai. Con lui
  l'attesa allunga soltanto l'arresto: si lascia a 0. A proteggere le richieste è `proxy_next_upstream error
  timeout http_503` con **almeno due programmi** dietro: la connessione rifiutata e il 503 dell'arresto
  passano all'altro. Una richiesta non idempotente (`POST`) già inviata nginx non la ripropone, quindi chi
  la manda in quei secondi vede il 503;
- con un solo programma dietro il proxy, durante un riavvio chi arriva riceve un errore per qualche secondo
  (502 dal proxy, o il 503): nessuna opzione lo evita.

Verificato con una ricerca il 2026-12-25 (i controlli attivi solo in NGINX Plus, `max_fails` ignorato con un
solo server, le richieste non idempotenti non riproposte dalla 1.9.13): dai risultati della ricerca e dalla
lista di posta di nginx, non leggendo direttamente le pagine di nginx.org.

Da sapere: un controllo aspetta quanto la base (fino al tempo massimo di un'istruzione, 5 secondi): con una
base ferma `/ready` risponde tardi, non subito. Il testo di `problem` è quello del driver o del sito: la
porta è per chi amministra, non va inoltrata.

### Misure (`pspmetrics.pas`)

`GET /metrics`, sulla stessa porta, dà i conti del programma nel formato di testo di Prometheus
(`text/plain; version=0.0.4`): chi li raccoglie li legge ogni tanto e ne fa grafici e allarmi. È il
`/actuator/prometheus` di Spring Boot.

| Misura | Tipo | Che cosa conta |
|---|---|---|
| `psp_requests_total{class="2xx"}` (da `1xx` a `5xx`) | counter | le risposte del sito per classe di esito, comprese quelle date dallo strato HTTP (400, 413, il 503 dell'arresto) |
| `psp_request_duration_seconds` | histogram | il tempo dalle intestazioni lette alla risposta scritta: fasce a 5, 10, 25, 50, 100, 250, 500 ms, 1, 2,5, 5, 10 s (`_bucket{le="…"}`), somma (`_sum`) e conto (`_count`) |
| `psp_requests_in_flight`, `psp_connections_open` | gauge | richieste in corso e connessioni aperte sulla porta del sito |
| `psp_sessions` | gauge | sessioni nella memoria di questo programma |
| `psp_db_connections_in_use{db="NOME"}` | gauge | connessioni che le pagine stanno usando, per base |
| `psp_db_connections_idle` | gauge | connessioni ai server delle basi tenute da parte, tutte insieme |
| `psp_pages_cached`, `psp_page_compilations_total` | gauge, counter | pagine compilate in memoria, e quante compilazioni dall'avvio |
| `psp_mail_sent_total`, `psp_mail_failed_total` | counter | lettere partite e non partite |
| `psp_rate_limit_refusals_total` | counter | tentativi oltre un limite (`Server.RateLimit`, i limiti degli accessi) |
| `psp_jobs_running` | gauge | lavori in sottofondo che stanno girando (solo coi lavori accesi, come le tre righe sotto) |
| `psp_job_runs_total{job="ID"}`, `psp_job_failures_total{job="ID"}` | counter | i giri finiti di ogni lavoro dichiarato, e quelli finiti con un errore |
| `psp_job_queue_rows{state="ready"}`, `{state="failed"}` | gauge | le righe della coda che aspettano, e quelle che hanno finito i tentativi; ricontate ogni 5 secondi da chi fa girare i lavori |
| `psp_log_events_discarded_total` | counter | righe dei registri scartate da una coda `Async` piena |
| `psp_uptime_seconds`, `psp_memory_resident_bytes`, `psp_stopping` | gauge | secondi dall'avvio, memoria del processo ora (solo su Linux, da `/proc/self/statm`), 1 dopo il segnale d'arresto |

Da sapere:

- **niente etichette per indirizzo**: con gli indirizzi a parametri (`/prodotto/7`) le serie crescerebbero
  senza tetto. Per sapere quale pagina è lenta c'è il registro delle richieste;
- le richieste alla porta dello stato non si contano;
- i conti partono da zero a ogni avvio, e sono di questo programma: con più programmi dietro il proxy chi
  raccoglie li interroga uno per uno;
- un conto è una somma atomica, senza lucchetti. Misurato il 2026-12-25 contro il programma di prima
  (`ab -k -n 40000 -c 64`, con 1 e 4 thread, `index.psp` e un file statico, due serie da tre): nessuna
  differenza fuori dal rumore (la pagina: 12 340 contro 12 380 al secondo con un thread, 38 350 contro 39 040 con
  quattro);
- le durate hanno la precisione del millisecondo: sotto, una richiesta conta zero nella somma.

Il testo è stato letto col parser di riferimento (`prometheus_client` per Python: 16 famiglie, nessun
errore); il formato è stato verificato con una ricerca il 2026-12-25 (la pagina di prometheus.io non è stata
letta direttamente). Non provato con un Prometheus vero; `deploy/prometheus.yml` è un esempio di come
lo si punta alla porta dello stato.

## Lavori in sottofondo (`pspjobs.pas`)

Un sito compilato può dichiarare lavori che girano da soli, fuori dalle richieste: classi che derivano da
`TPspJob` (`pspbean`), nel file del sito (`doc/OGGETTI.md`, «Il file del sito»). È lo `@Scheduled` di Spring.

    <job id="logCleanup" class="TLogCleanupJob" at="03:40"/>     <!-- ogni giorno a quell'ora -->
    <job id="reminders" class="TReminderJob" every="10m"/>       <!-- ogni dieci minuti -->

- `every`: un numero con la sua unità (`30s`, `10m`, `6h`, `1d`), da un secondo a trenta giorni. `at`:
  un'ora del giorno (`03:40`), quella della macchina. Uno dei due.
- Girano dentro il programma, in fibre loro: al più `--job-workers` insieme (1 se non si scrive, fino a 16;
  0 li spegne), e lo stesso lavoro mai due volte insieme. Un lavoro che dura più del suo intervallo riparte
  appena finito, una volta sola: i giri persi non si recuperano.
- A ogni giro l'oggetto è nuovo, con una sessione sua sulla base di dati e con DAO e servizi iniettati come
  a un controller. Non c'è una richiesta: sessione, modulo, risposta e file caricati danno un errore che lo
  dice. Ci sono `Db()`, i valori di `Application`, la posta (`SendMail`, `SendMailLater`, `MailHtml`,
  `MailReplyTo`, `MailCc`, `MailBcc`, `MailAttach`, `MailEnabled`; non `MailAttachUpload`), `PublicUrl`, i
  registri (`LogInfo`…).
- Un'eccezione che esce da `Run` è un giro fallito: una riga `error` del logger `psp.jobs` («lavoro
  logCleanup: fallito dopo 3 ms: …»); una transazione rimasta aperta è annullata, e il lavoro riparte al
  giro dopo. Un giro riuscito è una riga `debug`.
- **Gli orari stanno in memoria**: a ogni avvio si ricomincia. Un lavoro `at` la cui ora cade mentre il
  programma è spento salta fino al giorno dopo. Un lavoro `every` fa il primo giro dopo un intervallo, ma
  al più un minuto dopo l'avvio (se contasse un intervallo intero, uno da «ogni giorno» in un programma che
  riparte ogni giorno non girerebbe mai).
- **Senza `<job-queue>`** non c'è altro: un programma riavviato spesso fa un lavoro `every` più spesso del
  suo intervallo (per ciò che va fatto una volta al giorno: `at`), e con più programmi sulla stessa base
  ognuno fa i suoi giri (i lavori si tengono accesi in uno solo, `--job-workers=0` negli altri).
- **Con `<job-queue>`** l'ultimo giro di ogni lavoro a orario sta nella base, tabella `psp_job_runs`: chi
  sta per fare un giro lo chiede lì, e lo ottiene solo se l'ultimo è più vecchio dell'intervallo (per un
  lavoro `at`: di mezza giornata). Fra più programmi sulla stessa base il giro lo fa quindi uno solo, e
  un programma riavviato non rifà un giro `every` appena fatto: riprende da dove era arrivato. Se la base
  non risponde il giro si salta, con una riga `error`, e si riprova dopo un minuto. Gli orologi dei
  programmi devono andare d'accordo entro pochi secondi.
- L'ora di `at` si calcola quando il giro prima comincia: nel giorno in cui cambia l'ora legale il giro
  cade un'ora prima o dopo.
- All'arresto non ne comincia altri (dal segnale, anche durante `--stop-delay`); quello in corso si aspetta
  insieme alle richieste, entro gli stessi 10 secondi, poi il programma esce e il lavoro resta a metà (la
  transazione aperta la annulla la base). Un lavoro lungo guarda `Stopping()` fra un passo e l'altro.
- Un lavoro che chiama una libreria C (SQLite, libpq) tiene fermo un thread del server finché la chiamata
  non torna, come una pagina.
- `pspd` con sole pagine non ha lavori: servono classi compilate.

Provato nei test del motore (gli orari con l'ora data dal test, un giro col suo DAO, un giro che fallisce,
ciò che il file rifiuta) e dal vivo nella bottega (il suo lavoro fatto girare ogni secondo; `--job-workers=0`).

### La coda (`pspjobqueue.pas`)

Un lavoro può non avere orario e girare quando un oggetto del sito lo chiede: `queue="true"`.

    <job-queue db="bottega"/>
    <job id="orderMail" class="TOrderMailJob" queue="true" attempts="5"/>

    Enqueue('orderMail', Codice);                 // da un controller, un servizio, un altro lavoro
    EnqueueLater('orderMail', Codice, 600);       // non prima di dieci minuti

- La coda è la tabella `psp_jobs` nella base detta da `<job-queue>` (una per sito). La crea, con `psp_job_runs`, il passo
  compilato `TPspJobTableStep`, da registrare nel programma del sito col suo numero
  (`PspAddMigrationStep('bottega', 15, '015 lavori', TPspJobTableStep.Create())`), come la tabella dei
  token. Le istruzioni sono le stesse su SQLite, PostgreSQL, MariaDB e MySQL (provate nei test su tutte).
- `Enqueue` scrive la riga con la sessione dei dati di chi chiama (`Db()`): dentro una transazione aperta
  su quella base il lavoro esiste solo se la transazione è confermata (l'ordine e la sua lettera nascono
  insieme, o non nascono). Il testo dato al lavoro (al più 32 KB) è un identificativo, non i dati interi:
  il lavoro li rilegge.
- Chi fa girare i lavori guarda la coda una volta al secondo (subito, se il lavoro è stato chiesto nello
  stesso programma), prende la riga pronta che aspetta da più tempo e crea il lavoro come quelli a orario,
  con `Payload` (il testo) e `Attempt` (che tentativo è, da 1). Riuscito: la riga sparisce. Fallito: torna
  in coda dopo 30 secondi, poi il doppio ogni volta (al più un'ora), finché ha tentativi (`attempts`: 5 se
  non si scrive, al più 20); poi resta nella tabella come fallita (`state` 2: 0 è pronta, 1 in corso) col
  motivo in `last_error`, finché qualcuno non la toglie.
- **Consegna «almeno una volta».** Una riga presa da un programma che muore a metà torna pronta dopo 5
  minuti (`PspJobLockSeconds`) e il lavoro gira di nuovo; lo stesso se il lavoro è riuscito ma la riga non
  si è potuta togliere. Un lavoro in coda deve reggere di girare due volte (una lettera può partire due
  volte), e durare meno di 5 minuti: oltre, un'altra fibra lo riprende mentre gira ancora.
- Una riga la prende uno solo: l'istruzione che la segna «in corso» la tocca soltanto se è ancora pronta.
  Più programmi sulla stessa base possono quindi svuotare la stessa coda.
- **La posta in coda**: `SendMailLater(destinatario, oggetto, testo)`, nei controller e nei lavori, è
  `SendMail` che non aspetta il relay. La lettera diventa una riga della coda (lavoro `psp.mail`, del
  motore: non si dichiara), con l'HTML, l'indirizzo per le risposte e le copie preparati prima; parte un
  attimo dopo, e se il relay non risponde si riprova otto volte in poco più di un'ora, poi resta fra le
  fallite col motivo. Non porta allegati (li spedisce `SendMail`, anche da un lavoro in coda del sito) e
  sta in 32 KB. Gli errori di chi scrive (indirizzo non valido, posta non configurata, niente
  `<job-queue>`) escono subito, come per `SendMail`; che la lettera sia partita lo dicono i registri,
  non il controller. Può arrivare due volte. All'arresto le lettere ancora in coda restano lì, e
  partono al prossimo avvio.
- All'avvio un sito con `<job-queue>` si ferma se nella base mancano le due tabelle, dicendo quale
  passo le crea.
- Con `--job-workers=0` il programma accoda e non fa: le righe aspettano un programma che i lavori li fa
  girare.
- Un guaio della coda (la base non risponde, la tabella manca) è una riga `error` di `psp.jobs`, scritta
  una volta finché non cambia. Una riga di un lavoro che il file del sito non dichiara più è fallita
  subito.
- `Enqueue` e `EnqueueLater` sono nomi presi negli oggetti del sito (`TPspBean`): una classe che aveva
  un suo metodo con quel nome lo nasconde.
- **Le righe fallite** le vede e le sistema il sito, da una sua pagina (la bottega: `/admin/lavori`),
  con le funzioni di `pspjobs.pas` sulla sessione dei dati della richiesta: `PspQueuedJobs(Db(), stato,
  quante)` dà le righe (`TPspQueuedJob`; `PspJobSummary` dice in poche parole che cosa porta una
  riga: di una lettera il destinatario e l'oggetto), `PspQueueCount(Db(), stato)` quante sono,
  `PspRequeueJob(Db(), id)` rimette in coda una fallita coi tentativi da capo, `PspDiscardJob(Db(), id)`
  la toglie (tutte e due toccano solo una riga fallita). Dei lavori dichiarati `PspJobs().Snapshot()` dà
  giri, falliti, ultimo giro, durata, prossimo giro e ultimo errore (`PspJobs()` è `nil` coi lavori
  spenti; i numeri sono di questo programma dall'avvio).
- Non c'è: priorità fra i lavori, un lavoro chiesto una volta sola per chiave, `SendMailLater` nelle
  pagine senza controller; una pulizia automatica delle righe fallite (restano finché qualcuno non le
  toglie).

Provato nei test del motore, con l'ora data dal test, sulle quattro basi: chiesto e fatto, un fallimento e
poi la riuscita, tre fallimenti e la riga fra le fallite, un lavoro chiesto per dopo, una riga abbandonata
che torna pronta, un lavoro che ne chiede un altro, una transazione annullata, `Enqueue` e `SendMailLater`
da un controller, una lettera in coda spedita, due programmi sullo stesso lavoro a orario (il giro lo fa
uno), un programma riavviato che riprende dall'ultimo giro. Dal vivo nella bottega: la conferma
dell'ordine passa dalla coda (anche attraverso un relay col TLS); coi lavori spenti resta una riga, e un
secondo programma sulla stessa base la spedisce; una riga fallita tolta dalla pagina, e una rimessa in
coda e ripresa subito; le misure e il controllo `jobs` sulla porta dello stato. Non provato: due programmi accesi insieme sulla stessa
coda sotto carico; due programmi che scrivono insieme la prima riga di `psp_job_runs`.

## Controlli sui valori (la libreria `validator`)

I controlli su ciò che una persona scrive stanno in una libreria a sé, `validator`
(https://github.com/francescotinti/validator, sul modello delle `routines` di Apache Commons Validator; il suo
README dice tutto): cifre di controllo, codici (EAN, ISBN, ISSN, ISIN, IBAN, carte di pagamento), indirizzi IP,
domini, posta, URL, numeri (interi, decimali, percentuali, importi, coi separatori dichiarati da chi chiama),
date e ore (con un modello: `d/M/yyyy`), testi con una forma (espressione regolare con un tetto di passi),
codice fiscale, partita IVA, CAP, partita IVA dei paesi dell'Unione, telefono in forma internazionale. I
validatori di numeri e date **convertono**: il valore è sempre nella forma che legge un programma (`1234.50`,
`2026-12-25`, `+390612345678`). Ogni validatore è un oggetto (`TValidator`) che dà un **motivo** stabile (`format`,
`checkdigit`, `tld`…) e, quando il testo è giusto, il valore in forma canonica. Dice che un valore è scritto
bene, non che esiste: nessun controllo apre una connessione.

Nel motore lo strato sopra la libreria è `pspvalid.pas`: i validatori **per nome** (`PspValidatorNamed`,
`PspAddValidator` per quelli del sito), i **formati del sito** (`PspSetFormats`: stile dei numeri, modelli di
data e ora, simboli e decimali degli importi; i sette validatori `integer`, `decimal`, `percent`, `currency`,
`date`, `time`, `datetime` li seguono) e il **testo italiano di ogni rifiuto** (`PspFaultText`: cerca
`validatore.motivo`, poi il solo motivo; `PspSetFaultText` li sostituisce; i segni `{field}`, `{min}`, `{max}`,
`{pattern}` si riempiono in una passata sola, così un'etichetta che contiene un segno non viene riletta).
Formati, validatori aggiunti e testi si decidono **prima di avviare il server** e poi si leggono soltanto:
non c'è un lucchetto. Li usano `TPspForm` (`Check`, `CheckAs`, i messaggi predefiniti delle regole di
sempre, `ErrorCode`, `Clean`: `doc/OGGETTI.md`, «I validatori nei moduli») e le pagine (`IsValid`,
`ValueFault`, `ValueMessage`, `CleanValue`, `IsUrl`, `IsIban`: `tests/pagine/controlli.psp`).

Le regole dei campi si dichiarano una volta (`psprules.pas`, `TPspRuleSet`): nel metodo `Rules` di una classe
`TPspBean` oppure nel file del sito (`<rules class>`, `<rules name>`, coi `<field>`; `<formats>` e `<message>`
per formati e testi). `TPspForm.Validate(Oggetto)` costruisce l'elenco a ogni chiamata (le regole della
classe, poi quelle del file che ne prendono il posto campo per campo, allo stesso punto dell'ordine), prende
dalla richiesta solo i campi nominati, controlla e copia. Le regole del file stanno in un registro scritto
all'avvio e poi solo letto; `<formats>` si legge prima di tutto il resto del file, perché le regole coi limiti
nascono coi formati di quel momento.

Il modulo ricorda le regole che ha visto (anche quelle chiamate una per una dal controller) e con quelle
scrive il blocco di un campo nelle viste (`Input`, `InputAs`, `TextArea`, `Select`, `Checkbox`, `Hidden`,
`ErrorBox`: `doc/OGGETTI.md`, «Il blocco del campo nelle viste»): HTML già reso innocuo, classi CSS in inglese
(`field`, `field-error`…), `required` e `maxlength` presi dalle regole. `Prepare(Oggetto)` e `PrepareAs(nome)`
fanno conoscere le regole senza controllare, per il modulo non ancora inviato.

`PspIsEmail` (`psputil.pas`) è `IsEmail` nelle pagine, la regola
`Email` di `TPspForm`, il destinatario di `Server.SendMail`, `--mail-from` e i destinatari dell'appender
`SMTP`. Il dominio dopo la `@` deve finire con un dominio di primo livello dell'elenco IANA che la libreria
porta con sé (con la sua data: `TldListVersion`): un errore di battitura (`gmail.cmo`) è rifiutato, e lo sono
anche i nomi riservati alle prove (`.test`, `.example`, `.invalid`). Negli script e negli esempi si usa
`example.com`. L'elenco invecchia: lo si rifà con `tools/tlds.py` della libreria.

Il resto (regole dichiarate nella classe o nel file del sito, il blocco del campo nelle viste) è nel piano di
`NEXT_SESSION.md`.

## Registri (`psplog.pas` e la libreria `logkit`)

Ciò che il server scrive di sé passa per dei logger a gerarchia, come in log4j (la libreria è `logkit`,
https://github.com/francescotinti/logkit: livelli, appender, layout; il suo README dice tutto il formato).

| Logger | Che cosa | Livello |
|---|---|---|
| `psp.access` | una riga per richiesta: indirizzo, metodo, stato, millisecondi, percorso, eventuale errore; gli stessi dati uno per uno nel contesto dell'evento (`request`, `address`, `method`, `status`, `millis`, `path`, `problem`) | `info` |
| `psp.page` | l'errore di una pagina (file, riga, colonna, messaggio), con `request`, `method`, `path` nel contesto | `error` |
| `psp.server` | avvio, sessioni caricate o non salvate, il file dei registri riletto o sbagliato | `info`, `warn`, `error`, `fatal` |
| `psp.migrations` | le migrazioni applicate all'avvio | `info` |
| `psp.mail` | la posta che non parte | `warn` |
| `page.…`, `view.…` | ciò che una pagina scrive con `Log.Info` e gli altri: il nome viene dal percorso (`/admin/ordini.psp` → `page.admin.ordini`; la vista di un controller → `view.…`; un punto dentro un nome diventa `_`), con `request` e `path` nel contesto. Al più `PspLogMaxPerPage` (1000) righe per richiesta, testi tagliati a `PspLogMaxText` (8192 byte) | quello chiesto dalla pagina |
| `site.…` | ciò che un oggetto del sito scrive con `LogInfo` e gli altri (`TPspBean`): `site.NomeDellaClasse`, con `request` nel contesto | quello chiesto dall'oggetto |

**Senza `--log-config`** la disposizione è quella di sempre: tutto sull'uscita del programma, il messaggio
così com'è (`--quiet` lascia passare da `warn` in su, `--log-level` lo dice per esteso); le richieste non si
scrivono. Con `--log=FILE` le richieste vanno in quel file, una riga ciascuna (`2026-12-22T12:05:09 127.0.0.1
GET 200 3ms /index.psp`, in fondo l'errore fra virgolette), e l'errore di una pagina sta solo nella sua riga,
non sull'uscita. Gli errori delle opzioni, quelli che fermano l'avvio e l'uscita di `--migrate-status` restano
sull'uscita del programma: sono per chi lo avvia.

**Con `--log-config=FILE`** decide il file, nel formato `.properties` di log4j2: appender `Console`, `File`,
`RollingFile` (per dimensione, per giorno, quanti tenerne, `filePattern` per dove vanno i file messi da parte), `Memory`, `Async` (una coda davanti ad altri appender), `SMTP` (una posta per gli errori), `Socket` (le righe a un'altra macchina, in TCP o UDP), `Syslog` (lo stesso, nel formato di syslog); layout a modello (`%d %-5p %c
[%X{request}] %m%n`) o `JsonLayout` (una riga JSON per evento, col contesto); un livello per logger. Un esempio:

    property.folder = /var/log/psp

    appender.server.type = RollingFile
    appender.server.fileName = ${folder}/server.log
    appender.server.layout.pattern = %d %-5p %c [%X{request}] %m%n
    appender.server.policies.time.interval = 1
    appender.server.strategy.max = 30

    appender.requests.type = RollingFile
    appender.requests.fileName = ${folder}/richieste.json
    appender.requests.layout.type = JsonLayout
    appender.requests.filePattern = ${folder}/archivio/richieste.%d{yyyy-MM-dd}.%i.json
    appender.requests.policies.size.size = 50MB
    appender.requests.strategy.max = 10

    rootLogger = info, server

    logger.requests.name = psp.access
    logger.requests.additivity = false
    logger.requests.appenderRef.a.ref = requests

Senza `filePattern` i file messi da parte restano accanto al file (`server.log.2026-12-21`, oppure
`.1`, `.2` se si ruota solo per dimensione). Con `filePattern`, come in log4j2, vanno dove dice lui:
`%d{…}` è il momento di ciò che il file contiene (`yyyy MM dd HH mm ss`) e dice anche ogni quanto
`policies.time` mette da parte (con `HH` ogni ora, con solo `yyyy-MM` ogni mese); `%i` è un numero da 1,
il più alto è il più recente; le cartelle che mancano vengono create e possono portare una data
(`archivio/%d{yyyy-MM}/…`). `strategy.max` cancella solo i file il cui nome intero può venire dal
modello: gli altri file della cartella non si toccano. Se un file non si riesce a mettere da parte le
righe restano dov'erano. **Un modello che finisce in `.gz` comprime i file messi da parte**
(`archivio/sito.%d{yyyy-MM-dd}.%i.log.gz`): il file viene spostato col nome senza `.gz` e compresso in un
thread suo, senza far aspettare chi scrive; quando la copia compressa è intera prende il posto del file,
con la stessa data. È gzip scritto col Deflate della libreria di Blaise (`Compression.Gzip`: nessuna
libreria di sistema), un megabyte alla volta, quindi la memoria non dipende dalla grandezza del file;
`gzip`, `zcat` e `zgrep` lo leggono. `strategy.max` conta insieme compressi e non ancora compressi.
All'arresto non si aspetta la compressione: un file rimasto non compresso lo si comprime al prossimo
file messo da parte (nella stessa cartella). `.zip`, `.bz2` e `.xz` sono rifiutati. Misurato il
2026-12-22 (JSON, giri da 1 MB, 160 004 richieste): 38,8 MB diventano 0,67 MB, tutte le righe intere;
76–78 000 richieste al secondo con la compressione e 76–79 000 senza, stessa memoria.

**Una posta per gli errori**: un appender `SMTP` manda una posta quando arriva una riga dal livello
`error` in su, con la posta del server (`--mail`, `--mail-from`: senza, il server non parte e lo dice).

    appender.mail.type = SMTP
    appender.mail.to = guardia@example.com, capo@example.com
    appender.mail.subject = [negozio] %p %c: %m
    appender.mail.layout.pattern = %d %-5p %c [%X{request}] %m%n
    appender.mail.burstSummarizingSeconds = 300
    appender.mailqueue.type = Async
    appender.mailqueue.appenderRef.a.ref = mail

    rootLogger = info, server, mailqueue

- `subject` è un modello come quello delle righe: nella casella due errori diversi sono due righe
  diverse, e lo stesso errore una conversazione sola (una riga, al più 150 byte).
- Nel testo, prima della riga dell'errore, le ultime `bufferSize` righe (20) arrivate sotto quel livello:
  che cosa è successo subito prima. `triggerLevel` cambia il livello che fa partire la posta.
- `burstSummarizingSeconds`: un errore uguale a uno già spedito in quei secondi non riparte, si conta; a
  tempo scaduto (il server guarda ogni secondo) una posta sola dice quanti altri ce ne sono stati
  (`[41 more] …`) con l'ultimo. «Uguale»: stesso logger, livello e classe dell'eccezione, e stesso
  messaggio coi numeri mascherati («ordine 41 fallito» e «ordine 42 fallito» sono lo stesso errore).
- `maxPerHour` (30; 0 per nessuno) è un tetto comunque; la posta dopo dice quante non sono partite.
- Spedire richiede tempo: l'appender va **dietro un `Async`**, come qui sopra, altrimenti la richiesta
  che causa l'errore aspetta il relay. Una posta che non parte si conta e basta (non scrive nei
  registri: finirebbe per chiamare sé stessa).
- I destinatari devono essere indirizzi (controllati all'avvio). I testi fissi del riassunto sono in
  inglese (li compone la libreria). Host, porta e mittente sono quelli del server: chiavi come
  `smtpHost` nel file sono rifiutate.

**Senza aspettare il disco**: un appender `Async` sta davanti ad altri, con una coda e un thread suo
(l'`AsyncAppender` di log4j); chi serve la richiesta mette la riga in coda e prosegue.

    appender.queue.type = Async
    appender.queue.appenderRef.a.ref = requests
    appender.queue.bufferSize = 1024
    appender.queue.blocking = true

    logger.requests.appenderRef.a.ref = queue

- `bufferSize` (1024 se non detto) è il limite della coda. Piena, con `blocking = true` (predefinito)
  chi scrive aspetta: nessuna riga si perde, e un disco che resta lento rallenta il server come senza
  coda. Con `blocking = false` la riga è scartata: il server lo dice sull'uscita degli errori e su
  `psp.server` («registri: N righe scartate…»), al più ogni `PspLogReloadSeconds`.
- All'arresto ordinato (`SIGTERM`), a una rilettura del file e a ogni uscita con errore dopo l'avvio
  dei registri la coda viene scritta tutta (`PspLogShutdown`). **Un programma ucciso (`kill -9`, un
  crollo) perde ciò che era in coda**: al più `bufferSize` righe per appender.
- Misurato su questa macchina (disco veloce, 80 000 richieste al secondo, JSON in un file che ruota):
  nessun guadagno, anzi la coda costa fra lo 0 e il 5% (due serie: 79 000 contro 79-82 000 senza coda,
  poi 74-75 000 contro 77-78 000). Serve dove una scrittura può fermarsi per millisecondi (disco di
  rete, disco carico): caso non misurato.

`psp.access` senza una voce sua eredita dalla radice: le richieste finiscono con tutto il resto. Il file è
riletto quando cambia (lo si guarda ogni `PspLogReloadSeconds`, 5 secondi), senza riavviare; se quello nuovo è
sbagliato lo si dice una volta su `psp.server` e sull'uscita degli errori, e resta in vigore quello di prima.
All'avvio un file sbagliato ferma il programma con file, riga e motivo (il motivo è nell'inglese della
libreria). `--log-config` non sta insieme a `--log` e `--log-level`. Un avvio che non riesce (porta occupata,
`global.psp` fallita) è anche un evento `fatal` di `psp.server`.

**L'identificativo della richiesta.** Ogni risposta porta `X-Request-Id`: quello mandato da chi chiede (un
proxy), se è fatto di lettere, cifre, punto, trattino e trattino basso e non supera 64 caratteri; altrimenti
uno nuovo (otto cifre esadecimali che cambiano a ogni avvio, un trattino, un conto). Sta nel contesto degli
eventi di `psp.access` e `psp.page` (`%X{request}`, o il campo `request` in JSON): la riga della richiesta
e quella del suo errore si ritrovano con lo stesso valore.

**Un appender che non riesce a scrivere** (disco pieno, file tolto di mezzo, posta che non parte) conta
gli eventi persi e non ferma le pagine. Il server lo dice ogni cinque secondi e all'arresto, sull'uscita
degli errori soltanto (`registri: l'appender NOME non è riuscito a scrivere N eventi…`): passando dai
registri la riga finirebbe magari nello stesso appender. **All'arresto ordinato** (SIGTERM) ciò che una
coda `Async` tiene viene scritto prima di uscire: l'arresto aspetta l'appender che sta dietro, quindi con
un disco fermo dura quanto lui, e con un relay che tace cinque secondi per ogni posta in coda.

**Livelli cambiati mentre il server gira** (`psplog.pas`, per i siti compilati): `PspLogLoggers()` dà i logger
creati finora (la radice per prima, poi per nome), ognuno col livello suo, quello in vigore e i nomi dei
suoi appender; `PspLogSetLevel(Nome, Livello, Chi, Problema)` cambia il livello di uno (`trace`…`off`; vuoto:
torna a prenderlo da sopra), anche di un nome che non ha ancora scritto (`page.admin`: tutte le pagine sotto
`/admin`). Il cambio non tocca il file: vale finché il programma gira e fino alla prossima rilettura del
file dei registri (cioè quando il file cambia), che rimette ciò che dice il file; `psp.server` scrive una
riga `warn` con chi l'ha fatto. Non è esposto alle pagine: lo chiama un controller, dietro i controlli del
sito (nella bottega `/admin/logger`, solo amministratori). Con più programmi dietro un proxy il cambio vale
per quello che ha ricevuto la richiesta. L'idea è la pagina dei livelli di openutils-log4j.

**SIGHUP** riapre i file dei registri (per chi li ruota da fuori, `logrotate`: entro un secondo) invece di
fermare il programma; vale anche per `--log=FILE`. `deploy/psp.service` lo manda con `systemctl reload`.

Scritture: ogni evento è una `write` sola, niente resta in memoria; chi scrive compone il testo fuori da
ogni lucchetto, e ogni appender ha il suo per la scrittura. Misurato il 2026-12-22 su questa macchina (24
thread, `ab` con 64 connessioni, pagina minima): 40 001 righe su 40 001 richieste, tutte intere, anche col file
che ruota; senza registro 82–83 000 richieste al secondo; con `--log` 68–81 000 in quattro prove (il registro scritto a
mano di prima: 77–84 000); col JSON e il file che ruota 77–80 000 in due prove. `ab` ha un thread solo e a
queste velocità è lui il limite: le differenze piccole non si vedono.

**A un'altra macchina**: un appender `Socket` manda ogni riga, com'è composta dal suo layout, a un
raccoglitore in rete (il `SocketAppender` di log4j). Con `JsonLayout` è una riga JSON per evento, ciò che
leggono gli ingressi TCP e UDP di Logstash, Vector e Fluent Bit.

    appender.far.type = Socket
    appender.far.host = registri.example.com
    appender.far.port = 5170
    appender.far.layout.type = JsonLayout
    appender.queue.type = Async
    appender.queue.appenderRef.a.ref = far
    rootLogger = info, queue

- `protocol` = `TCP` (se non si dice) oppure `UDP`; `connectTimeoutMillis` e `writeTimeoutMillis` (2000
  ciascuno), `reconnectionDelayMillis` (5000; 0 riprova a ogni riga). `SSL` è il TLS, qui sotto.
- All'avvio non ci si collega: un raccoglitore spento non ferma il server. La prima riga apre la
  connessione; il nome si risolve a ogni connessione.
- **Una riga che non parte è contata e persa**, non tenuta da parte; il server lo dice sull'uscita degli
  errori come per ogni appender che non scrive. Dopo una connessione non riuscita non si riprova per
  `reconnectionDelayMillis`: nel frattempo le righe falliscono subito, senza aspettare.
- **TCP non dà ricevuta**: ciò che è partito appena prima che il raccoglitore sparisse può andare perso
  senza che nessuno lo sappia. Prima di ogni riga l'appender guarda se l'altro capo ha chiuso: un
  raccoglitore riavviato si nota alla prima riga dopo (che è quella persa), un cavo staccato solo quando
  lo dice il sistema.
- UDP: un datagramma per riga, al più 65 507 byte; nessuno dice se è arrivato. Se il nome ha più indirizzi
  (`localhost` è spesso `::1` prima di `127.0.0.1`) e il sistema riferisce un rifiuto, si passa al successivo.
- **Va dietro un `Async`**: collegarsi e spedire a chi non legge fanno aspettare fino ai due tempi massimi
  chi serve la pagina. Un `Socket` senza coda davanti è accettato, e il server lo avvisa a ogni lettura
  del file («scrive in rete senza una coda davanti»).
- SIGHUP chiude la connessione: la riga dopo ne apre una nuova.

Provato dal vivo in `server.livetests.pas` contro `tools/ascolta.py` (un raccoglitore finto, TCP e UDP): le righe
arrivano, il raccoglitore si ferma e riparte. Non provato: un raccoglitore vero (Logstash, Vector), una rete
vera con le sue perdite, un nome che cambia indirizzo.

**A un server syslog**: un appender `Syslog` è un `Socket` col layout di syslog (il `SyslogAppender` di
log4j), per rsyslog, syslog-ng o il raccoglitore di un servizio.

    appender.sys.type = Syslog
    appender.sys.host = registri.example.com
    appender.sys.port = 514
    appender.sys.protocol = UDP
    appender.sys.appName = bottega

    <134>1 2026-12-22T11:05:09.102+01:00 web1 bottega 4242 - [mdc@32473 logger="psp.access" request="7f3a" status="200"] testo
    <134>Dec 22 11:05:09 web1 bottega[4242]: psp.access - testo

- `format` = `RFC5424` (se non si dice) oppure `BSD`, il formato vecchio, senza anno, millisecondi e
  contesto: l'identificativo della richiesta lì non c'è. In log4j il predefinito è `BSD`: qui no, proprio
  perché perde il contesto; `facility` (`LOCAL0` se non si dice; `LOCAL0`…`LOCAL7`, `USER`, `DAEMON`, `AUTH`…);
  `appName`; `hostName` (quello della macchina). `host`, `port`, `protocol` e i tempi massimi sono quelli
  di `Socket`, con gli stessi limiti; chiavi `layout.…` sono rifiutate.
- La gravità viene dal livello: `FATAL` 2, `ERROR` 3, `WARN` 4, `INFO` 6, `DEBUG` e `TRACE` 7.
- Con `RFC5424` il contesto della riga (richiesta, indirizzo, esito…) va nei dati strutturati:
  `includeMDC` (`true`), `mdcId` (`mdc`), `enterpriseNumber` (32473, il numero riservato agli esempi:
  chi ne ha uno suo lo dica).
- Il nome del logger è il primo dei dati strutturati (`RFC5424`) o sta davanti al testo (`BSD`);
  `includeLogger = false` lo toglie.
- Un messaggio è sempre una riga (i caratteri di controllo diventano spazi); l'eccezione segue il testo.
- In TCP i messaggi si separano con la fine riga (`newLine`, `true` in TCP e `false` in UDP se non si
  dice); la lunghezza davanti (l'altro modo della RFC 6587) non c'è.

Provato il 2026-12-22 contro un `rsyslogd` 8 vero avviato da utente (UDP e TCP, i due formati, testo con
lettere accentate, dati strutturati con virgolette e parentesi: tutti i campi letti giusti) e, in
`server.livetests.pas`, contro `tools/ascolta.py`. Non provato: syslog-ng, `journald`, un servizio in rete.

**Cifrato (TLS)**: `protocol = SSL` (o `TLS`) su un appender `Socket` o `Syslog`.

    appender.far.type = Syslog
    appender.far.host = registri.example.com
    appender.far.port = 6514
    appender.far.protocol = SSL
    appender.far.ssl.trustStore.location = /etc/sito/ca-del-raccoglitore.pem
    appender.queue.type = Async
    appender.queue.appenderRef.a.ref = far

- **Il certificato del raccoglitore e il suo nome si verificano sempre**: `ssl.verifyHostName = false` è
  rifiutato. Per un certificato firmato in casa, `ssl.trustStore.location` è il file PEM di chi lo ha
  firmato (non un deposito di chiavi di Java, come in log4j); senza, valgono i certificati del sistema.
  `ssl.hostName` dice il nome atteso nel certificato quando `host` è un indirizzo in cifre o un altro nome.
- **Quale TLS**: OpenSSL 3 se la macchina lo ha (`libssl.so.3`, caricata alla prima connessione: TLS 1.2
  e 1.3); se manca, il TLS della libreria di Blaise, scritto in Pascal, che parla **solo TLS 1.3**: un
  raccoglitore fermo a TLS 1.2 lo rifiuta («protocol_version»).
- **Va per forza dietro un `Async`**: dentro una fibra del server il TLS la fermerebbe col lucchetto
  dell'appender in mano. Un appender TLS senza coda ferma l'avvio (esito 2); in un file riletto viene
  accettato, le sue righe non partono e il server lo dice.
- Una connessione rifiutata per il certificato è una riga non partita come le altre; l'avviso del server
  ne porta il motivo, nell'inglese di chi fa il TLS.
- Non c'è: un certificato del cliente; UDP cifrato.

Provato il 2026-12-22: nei test della libreria contro un server TLS suo (certificato giusto, di un altro
nome, firmato da nessuno, coi due TLS); a mano contro `openssl s_server` e in `server.livetests.pas` contro `tools/ascolta.py` col TLS, anche fermi
a TLS 1.2 (`-tls1_2`). Non provato: una macchina senza `libssl.so.3` dal vivo (il ripiego è nei test),
un raccoglitore vero su Internet, un certificato scaduto o revocato.

**A un raccoglitore HTTP**: l'appender `Http` manda le righe con POST (o PUT).

    appender.web.type = Http
    appender.web.url = https://logs.example.com/ingest
    appender.web.layout.type = JsonLayout
    appender.web.headers.Authorization = Bearer ${env:LOG_TOKEN}
    appender.web.batchSize = 100
    appender.web.batchMillis = 1000
    appender.queue.type = Async
    appender.queue.appenderRef.a.ref = web
    rootLogger = info, queue

- **Il corpo è il testo delle righe, una dopo l'altra**, come le scrive il layout: con `JsonLayout` un
  oggetto JSON per riga (NDJSON, `application/x-ndjson`), che Vector, Fluent Bit, Logstash e VictoriaLogs
  leggono così com'è. **Non** si compongono i formati con un involucro loro: il push di Loki, il `_bulk`
  di Elasticsearch.
- **Una risposta da 200 a 299 vuol dire scritta; ogni altra, e nessuna risposta, non scritta**, per tutte
  le righe della richiesta: contate e perse (non si tengono da parte per rimandarle), e il server dice
  quante e perché («HTTP 503»).
- **A gruppi**: con `batchSize` sopra 1 le righe aspettano in memoria finché sono tante, o il corpo passa
  1 MB, o la più vecchia ha aspettato `batchMillis` (1000). All'arresto ordinato parte ciò che aspetta;
  un programma ucciso lo perde. Senza `batchSize` ogni riga è una richiesta.
- La connessione resta aperta fra le richieste. Una che il raccoglitore ha chiuso nel frattempo si riapre
  e la richiesta si rifà una volta: una riga può arrivare due volte, se il raccoglitore l'aveva presa e
  ha chiuso prima di rispondere.
- `https://` è il TLS di qui sopra (stesse chiavi `ssl.…`, certificato sempre verificato), e come lui
  va per forza dietro un `Async`. Con `http://` senza coda il server avvisa: ogni richiesta aspetta la
  risposta (`readTimeoutMillis`, 5000).
- `method` (`POST`, `PUT`), `contentType`, `headers.NOME = valore` (non `Host`, `Content-Length`,
  `Content-Type`), `connectTimeoutMillis`, `writeTimeoutMillis`, `readTimeoutMillis`,
  `reconnectionDelayMillis`. Un indirizzo con nome e parola d'ordine dentro è rifiutato: vanno in
  un'intestazione, meglio se presa dall'ambiente (`${env:…}`), perché il file dei registri si legge.
- Non c'è: corpo compresso, rimandi (un 301 è una riga non scritta), proxy, HTTP/2.

Provato il 2026-12-23: nei test della libreria contro un server HTTP suo, in chiaro e con TLS (risposte
che dicono no, connessioni che finiscono in ogni modo, un raccoglitore che tace); in `server.livetests.pas` contro
`tools/raccogli_http.py` (righe a gruppi, un raccoglitore che risponde 503). Non provato: un
raccoglitore vero (Vector, VictoriaLogs), il costo sotto carico.

**In una tabella di una base di dati**: l'appender `Database` fa di ogni riga dei registri una riga di una
tabella, in una delle basi di `--db` (SQLite, PostgreSQL, MariaDB, MySQL), dietro una coda:

    appender.rows.type = Database
    appender.rows.connection = bottega
    appender.rows.tableName = app_logs
    appender.rows.columnMapping.1.name = logged_at
    appender.rows.columnMapping.1.isEventTimestamp = true
    appender.rows.columnMapping.2.name = level
    appender.rows.columnMapping.2.pattern = %p
    appender.rows.columnMapping.3.name = logger
    appender.rows.columnMapping.3.pattern = %c
    appender.rows.columnMapping.4.name = request
    appender.rows.columnMapping.4.pattern = %X{request}
    appender.rows.columnMapping.4.nullIfEmpty = true
    appender.rows.columnMapping.5.name = message
    appender.rows.columnMapping.5.pattern = %m
    appender.rows.filter.threshold.level = warn
    appender.queue.type = Async
    appender.queue.appenderRef.a.ref = rows
    rootLogger = info, console, queue

- **La tabella è del sito**: la dichiara con una migrazione (nella bottega `migrazioni/014_app_logs.sql`),
  l'appender non crea nulla. All'avvio, dopo le migrazioni, il server chiede alla base quelle colonne di
  quella tabella: se la base non è fra quelle di `--db`, o la tabella o una colonna mancano, non parte e
  dice quale (esito 2). `connection` è obbligatorio.
- Una colonna prende il valore da un modello (gli stessi dei layout), oppure è il momento dell'evento
  (`isEventTimestamp = true`): quello si scrive come un `TInstant` delle pagine (su PostgreSQL una colonna
  `timestamptz`, altrove un testo) e si rilegge con `DB.FieldInstant`. Le altre colonne sono testi;
  `nullIfEmpty = true` scrive `NULL` al posto del testo vuoto. Le colonne vanno nell'ordine del file.
- **I valori passano sempre come parametri**; non c'è `literal` (in log4j un testo del file che entra
  nell'istruzione così com'è), e chi lo scrive si vede rifiutare il file. Nell'istruzione entrano solo i
  nomi di tabella e colonne, che devono essere lettere, cifre e sottolineature (un punto nella tabella,
  per lo schema).
- `bufferSize` (1) righe si scrivono insieme, in una transazione, o meno se la più vecchia aspetta da
  `bufferMillis` (1000); all'arresto ordinato ciò che aspetta viene scritto, un programma ucciso lo perde.
- Una riga che non si riesce a scrivere è persa e contata (il server lo dice sull'uscita degli errori,
  col motivo); dopo un errore l'appender non riprova per `reconnectIntervalMillis` (5000), e le righe che
  arrivano intanto si perdono subito: una base ferma non fa aspettare ogni riga.
- La connessione è sua (`psplogdb.pas`), non quella della pagina: una pagina che annulla la sua
  transazione non annulla le righe dei registri. Senza una coda davanti il server avvisa: ogni riga è una
  scrittura che la pagina aspetta, e **su SQLite una pagina con una transazione aperta sulla stessa base
  farebbe aspettare la riga fino al tempo massimo (2 secondi) per poi perderla**. Su SQLite sotto molte
  scritture conviene una base a parte per i registri (`--db=logs=…` con le sue `--migrations`).
- Ciò che i registri ricevono prima che le migrazioni siano finite (l'avvio) non arriva nella tabella.
- Un file riletto con un appender `Database` sbagliato (tabella che non c'è) è accettato: le righe si
  contano come perse, col motivo sull'uscita degli errori (il controllo è solo all'avvio).

Nella bottega `/admin/errori` (solo amministratori) mostra quelle righe, dalla più recente, col filtro
per livello. Provato il 2026-12-23: nei test del motore su SQLite e, con `PSP_TEST_PG`, `PSP_TEST_MYSQL`,
`PSP_TEST_MYSQL8`, sui tre server (un testo con apici e un `drop table` dentro arriva intero, come
valore); in `server.livetests.pas` il rifiuto all'avvio e le richieste scritte a gruppi; nella prova della bottega
la pagina. Non provato: il costo sotto carico, una base che cade e torna sotto un server acceso, una
tabella con colonne non di testo (numeri, JSON).

## Che cosa si serve

**File statici**: serviti solo se l'estensione è nell'elenco di `psppaths.pas` (css, js, mjs, json, html, htm,
txt, xml, csv, png, jpg, jpeg, gif, webp, avif, svg, ico, woff, woff2, ttf, pdf, mp4, webm, mp3). Tutto il
resto è 404: estensioni sconosciute (`.inc`, `.pas`, basi di dati), cartelle senza `index.psp`, e ogni
percorso con un pezzo che comincia con `.` o con `_`. Un `.psp` non viene mai restituito come sorgente. Un
file statico accetta solo `GET` e `HEAD` (405 con `Allow`). Uscite dalla radice (`..`, `%2e%2e`, `%2f`,
`//`, collegamenti simbolici verso l'esterno) non passano: il percorso reale è calcolato in `psppaths.pas`
un pezzo alla volta.

**Copia già avuta** (`pspcache.pas`): ogni file statico e ogni file mandato con `Response.SendFile` parte con i
suoi validatori, `ETag` (dimensione e momento dell'ultima modifica, in esadecimale: uguale fra più
programmi sulla stessa cartella) e `Last-Modified`. A chi li rimanda (`If-None-Match`, oppure
`If-Modified-Since` se il primo manca; solo `GET` e `HEAD`) il server risponde `304` senza corpo, senza
`Content-Type` e senza `Content-Length`, e il file non lo legge. Le regole `<protect>` e, per `SendFile`,
la pagina o il controller girano comunque prima: un 304 non arriva a chi non può avere il file. Con
quei file parte anche `Cache-Control: no-cache` (la copia si tiene, ma si richiede ogni volta), a meno
che la pagina abbia deciso altro (`Response.Expires`, un'intestazione sua): senza, un browser
sceglierebbe da sé per quanto fidarsi della copia, e uno stile cambiato resterebbe vecchio. Di
`If-Modified-Since` si legge solo la forma di oggi (`Sun, 06 Nov 1994 08:49:37 GMT`); ogni altra vale
come assente. Le pagine e le risposte dei controller non hanno validatori.

Per quanto si tiene la copia lo decide, nell'ordine: la pagina, se ha scritto lei `Cache-Control`; la
versione nell'indirizzo (`stile.css?v=VERSIONE`, ciò che dà `Server.Asset`: la versione è l'`ETag` senza
virgolette), che se è quella che il file ha adesso vale `max-age=31536000, immutable`, e se non lo è
(una pagina vecchia, un altro programma con un'altra data del file) non allunga nulla; la regola
`<cache path max-age [immutable]>` del file del sito con l'indirizzo più lungo che copre la richiesta;
altrimenti `no-cache`. La versione vale solo per i file della radice, non per `SendFile`; le regole
`<cache>` per tutti e due, mai per le pagine.

**Pagine e controller già avuti**: due modi, tutti e due con un validatore debole (`W/"…"`, 32 cifre
dell'impronta) e `Cache-Control: private, no-cache` se la risposta non ne ha uno suo. `NotModified(Versione)`
in un controller: il validatore è l'impronta di un testo scelto dal controller (una revisione, una
data), e se chi chiede ha già quella versione la risposta è un 304 e il controller esce prima di fare
il lavoro. `<etag path>` nel file del sito: il validatore è l'impronta di tipo e corpo della risposta,
calcolata dopo che la pagina è girata (SHA-256 del corpo a ogni richiesta sotto quell'indirizzo: non
misurato); vale per le risposte 200 a `GET` e `HEAD` che non portano cookie nuovi e non hanno già un
validatore. Un 304 parte senza corpo e senza tipo, qualunque cosa la pagina abbia scritto.

**Compressione** (`--compress`, spenta se non la si chiede): gzip al livello 6, quello della libreria di
Blaise (`Compression.Gzip`). Un file si comprime una volta e la copia resta in memoria finché il file non
cambia (64 file al più, fino a 1 MB l'uno; gli altri si ricomprimono a ogni richiesta); una pagina si
comprime a ogni richiesta. Il validatore di un file compresso diventa debole (`W/"…"`), e torna valido
per il 304. Niente brotli, niente risposte parziali. Misurato il 2026-12-25 (4 thread, `ab -k -c 16`,
40 000 richieste, tre giri): un foglio di stile di 8 KB da 33 900 a 38 400 al secondo (compresso è più
corto da mandare); una pagina veloce di 5,7 KB da 14 200 a 9 900 al secondo (meno 30%: circa 0,12 ms di
processore a pagina); una pagina lenta (4 ms di suo) da 240 a 236. **Da sapere**: sotto HTTPS una
pagina compressa che porta un segreto (il token dei moduli) e ripete ciò che arriva nella richiesta si
presta all'attacco BREACH: il server non fa nulla per impedirlo, ed è una ragione per lasciarla spenta
sulle pagine coi moduli. Non c'è: `Range`,
`If-Match`, `If-Unmodified-Since`, `If-Range`.

**Avvio del sito**: se nella radice c'è `global.psp`, il server la esegue una volta prima di accettare
richieste (riempire `Application`, creare tabelle, definire indirizzi). Non è raggiungibile dall'esterno. Se
fallisce, il server non parte.

**Indirizzi con parametri**: `Server.Route('/prodotto/{id}', '/prodotto.psp')`, solo durante `global.psp`
(`TPspEngine.RenderStartup`; poi l'elenco resta fisso). Si consultano solo quando `PspResolve` non trova un
file; il primo modello definito vince; i parametri, decodificati da `%XX`, entrano fra quelli della query
sostituendo gli omonimi. Al più 200 indirizzi.

**Controller** (`pspbean.pas`, `pspdispatch.pas`): indirizzi fissi registrati dal programma prima di avviare
il server (`PspBeans().AddController`, `AddAction`); vengono prima delle `Server.Route`. Il controller gira
nel contesto della richiesta e prima della vista; gli oggetti del sito sono gli stessi per controller e
vista. `Post` è chiamato solo se il modulo porta il token giusto (403 altrimenti), a meno che
`PostNeedsToken` dica di no. La vista scelta con `View('nome')` è `nome.psp` nella cartella di `--views`
(inclusioni e `before.psp` relativi a quella cartella); senza vista, o dopo `Redirect`, il corpo è ciò che
il controller ha scritto. Dettagli, azioni, argomenti legati alla richiesta e classe degli errori in
`OGGETTI.md`.

**Codice comune**: `before.psp` della radice è tradotta in testa a ogni pagina del sito (parametro `Prelude`
del traduttore: le posizioni della pagina negli errori non cambiano), tranne `global.psp` e se stessa. Entra
fra i file da cui la pagina dipende. Non è raggiungibile dall'esterno.

**Pagine d'errore del sito**: `404.psp` e `500.psp` nella radice, se ci sono, sostituiscono le risposte
generiche (con `--dev` il dettaglio dell'errore ha la precedenza). Ricevono la richiesta originale:
`Request.ServerVariables('PATH_INFO')` è il percorso chiesto. Senza `--dev`: 500 generico, e il dettaglio
solo nel registro.

## Sessioni, moduli, `Application`

**Sessioni**: in memoria, e su file con `--sessions=FILE` (permessi 600; senza l'opzione si perdono al
riavvio). Scadenza 20 minuti dall'ultimo uso (`Session.Timeout` la cambia per quella sessione), create alla
prima scrittura. Cookie `PSPSESSIONID` di 128 bit casuali, `Path=/`, `HttpOnly`, `SameSite=Lax`, e `Secure`
quando un proxy fidato dichiara `https`. Al più 10 000 sessioni (`--max-sessions`) e 64 KB di dati ciascuna.

**Sessioni in un deposito esterno** (`--session-store=db:NOME` oppure `redis://…`; `TPspSessionBackend` in
`pspsession.pas`, `pspsessiondb.pas`, `pspsessionredis.pas`): per più programmi dietro lo stesso indirizzo, o per non perdere le sessioni al riavvio
senza un file. Il deposito in memoria resta davanti: a inizio richiesta la sessione del cookie si rilegge dal
deposito (una `select` per ogni richiesta che porta il cookie), a fine richiesta si riscrive solo se è
cambiata, o se la scadenza scritta sta invecchiando (un quarto della durata, al più un minuto). Da sapere:

- si scrivono solo i valori cambiati e si tolgono solo quelli tolti (una riga per valore nella base, un
  campo di hash in Redis): due programmi che cambiano nello stesso momento valori diversi della stessa
  sessione non si disturbano. Sullo **stesso** valore vince l'ultimo che scrive (dentro un programma no:
  lì vale il blocco di sempre). Ciò che un programma ha cambiato e non ancora scritto resta sopra ciò che
  rilegge;
- il token monouso dei moduli vale una volta anche fra programmi: `Session.CheckOnce` lo «prenota» nel deposito con un'operazione
  sola (un inserimento che riesce una volta; `SET … NX` in Redis), quindi di due programmi che ricevono lo
  stesso invio nello stesso istante ne passa uno. La prenotazione resta un giorno;
- se il deposito non risponde la richiesta fallisce (500): non si risponde «fatto» a ciò che non è scritto;
- il token dei moduli di chi non ha una sessione (cookie `PSPCSRF`) è firmato con un segreto del processo:
  con più programmi un modulo mostrato da uno e inviato a un altro è rifiutato, finché chi lo invia non ha
  una sessione;
- la tabella la crea il server, non le migrazioni del sito: le sessioni sono del server, come
  `psp_migrations`. Colonne: `id` della sessione, `name` (l'impronta del nome del campo), `data` (nome e
  testo in esadecimale), `expires_at` (uguale su tutte le righe della sessione); chiave `(id, name)`. La
  scrittura è una transazione. Le scadute si tolgono al più una volta al minuto;
- `--max-sessions` conta le copie in memoria di quel programma, non le righe della tabella.

**Redis** (`--session-store=redis://[:PAROLA@]HOST[:PORTA][/NUMERO]`, anche Valkey): un hash per sessione
(`psp:session:` più l'identificativo; un campo per valore) con la scadenza tenuta dal server; la scrittura è
una transazione (`MULTI` … `EXEC`). La parola d'ordine può stare
nell'indirizzo (caratteri speciali come `%XX`) o in `PSP_REDIS_PASSWORD`. Il cliente è `pspredis.pas`:
RESP2 su un socket, `GET`, `SET` con `EX` e `NX`, `DEL`, `HGETALL`, `HSET`, `HDEL`, `EXPIRE`, `PING`, `AUTH`, `SELECT`; due secondi di tempo
massimo per operazione; fino a otto connessioni tenute da parte, e una ripresa che non risponde più si
rifà una volta. **Niente TLS** (`rediss://` è rifiutato): Redis va tenuto su una rete fidata. All'avvio il
server prova un `PING`: se Redis non risponde o la parola è sbagliata non parte.

**Moduli e CSRF**: ogni modulo che modifica qualcosa porta un campo nascosto `token` col valore di
`Session.CsrfToken` (`<input type="hidden" name="token" value="<%= Session.CsrfToken %>">`) e la pagina che
lo riceve controlla `Session.CheckCsrf(Request.Form('token'))`. Esempio in `www/saluto.psp`. Con una sessione
il token è un valore casuale tenuto nella sessione; senza sessione è l'HMAC-SHA256 (segreto casuale del
processo), tagliato a 40 cifre, del valore casuale del cookie `PSPCSRF` (`HttpOnly`, `SameSite=Lax`). Il
confronto è a tempo costante. Il segreto non è salvato: dopo un riavvio i token senza sessione non valgono
più.

**`Application`**: valori condivisi da tutto il server, 1 MB in tutto, persi al riavvio. Una pagina che
finisce (o viene fermata) con `Application.Lock` preso lo rilascia.

**Limite ai tentativi** (`Server.RateLimit`, `RateRetryAfter`, `RateClear`; nei controller gli stessi nomi):
un contatore per tutto il server, a finestra fissa, al più 10 000 chiavi.

**Accesso** (`pspauth.pas`, per i siti con oggetti propri): chi è entrato sta nella sessione in due valori,
`psp.auth.id` (la chiave dell'utente) e `psp.auth.version` (la sua versione all'ingresso); l'utente si rilegge dal
sito a ogni richiesta e, se non c'è più, non è attivo o la versione è cambiata, i due valori si svuotano. I
tentativi si contano col limite qui sopra, con le chiavi `psp-auth-address:INDIRIZZO` e `psp-auth-name:NOME`. Un
oggetto `TPspAuth` dichiarato `singleton` ferma l'avvio. Le regole `<protect>` del file del sito le applica il
dispatcher (`Guard`), prima degli intercettori. Valgono anche per i file e le pagine della radice: prima di
servirli `pspserver` chiede al dispatcher un «cancello» (`GateEntry`, con l'indirizzo chiesto e il percorso del
file sul disco) e lo esegue come un controller; se le regole passano (`GatePassed`) serve il file. Su un indirizzo `api="true"` la sessione non dice chi è entrato: lì vale
un token personale (`Authorization: Bearer psp_…`, 69 caratteri). La tabella `psp_tokens` (`id` di sedici cifre,
`user_id`, `user_version`, `name`, `token_hash` SHA-256, `scope`, `created_at`, `expires_at`, `last_used_at` in
secondi dal 1970, `revoked`) è la stessa sui tre motori e nasce dalla migrazione compilata `TPspTokenTableStep`;
il confronto dell'impronta è a tempo costante, anche per un token che non c'è.

**Parole d'ordine** (`psppassword.pas`): PBKDF2-HMAC-SHA1, 600 000 giri, sale di 16 byte, formato
`pbkdf2-sha1$giri$sale$impronta` (lo stesso del ramo `fpc`: le impronte sono intercambiabili); parole oltre
1024 byte non si calcolano. Nelle pagine `PasswordHash`, `PasswordCheck`. Nella stessa unità i token monouso:
`Server.RandomToken` (32 byte casuali dal sistema, 64 cifre esadecimali) e `Server.TokenHash` (SHA-256 in
esadecimale, per conservarli; non per le parole d'ordine: è veloce).

## File caricati e immagini

Un modulo `multipart/form-data` è letto dal corpo già in memoria (il tetto è `--max-request`): niente file
temporanei, i file restano in memoria fino alla fine della richiesta. `Response.SendFile` legge il file
intero prima di mandarlo.

- Campi e file arrivano **nell'ordine d'invio**; una parte con un nome di file è un file anche se è vuota;
  senza nome di file è un campo.
- Il corpo deve cominciare col confine dichiarato (`boundary=`) e avere la riga di chiusura: altrimenti 400.
- I file si salvano con `Request.SaveFile(i, nome)` nella cartella di `--uploads`, fuori dalla radice. Nomi
  ristretti a lettere, cifre, `.`, `-`, `_` (mai `.psp`/`.inc`, mai punto iniziale), al più 100 caratteri.
  Il salvataggio crea il file con `O_CREAT|O_EXCL|O_NOFOLLOW` e permessi 640: un nome che c'è già, anche
  come collegamento, dà «falso».
- Il nome dato dal client (`FileName`) è testo dell'utente: si scrive con `HTMLEncode` e non si usa come nome
  di file — per quello c'è `SafeFileName`.
- `Response.SendFile(nome)` rimanda un file caricato: immagini, PDF, testo, audio e video vengono mostrati
  (`Content-Disposition: inline`), ogni altro tipo — HTML e SVG compresi — esce come scaricamento. Il tipo è
  scelto dall'estensione del nome.
- Le pagine non leggono il contenuto dei file. `Server.UploadCount` e `UploadName` elencano la cartella in
  ordine di byte (maiuscole prima), al più 10 000 nomi; `Server.DeleteUpload` cancella.

**Immagini** (`pspimageinfo.pas`, `pspgd.pas`, `pspimage.pas`): tipo dalla firma (`Request.FileKind`), misure
dall'intestazione (`FileImageWidth`, `FileImageHeight`), riduzione e riscrittura (`Request.SaveImage`,
`SaveImageCropped` col ritaglio al centro), e lo stesso su un file già salvato (`Server.ResizeUpload`,
`ResizeUploadCropped`, `UploadKind`, `UploadImageWidth`, `UploadImageHeight`); nei controller gli stessi nomi
senza prefisso. Legge JPEG, PNG, GIF (primo fotogramma) e WebP fermo; scrive JPEG (qualità 85) o PNG.
L'immagine viene sempre decodificata e riscritta: i metadati non passano, l'orientamento EXIF è applicato,
non si ingrandisce mai.

- Blaise non ha codificatori JPEG o PNG: li dà **libgd**, che legge dalla memoria. Un JPEG grande lo
  decodifica **TurboJPEG** già ridotto (a metà, un quarto, un ottavo): libgd lo aprirebbe intero, 4 byte per
  punto.
- Il programma chiede `libgd.so.3` e `libturbojpeg.so.0` (pacchetti `gd` e `turbojpeg` su Fedora,
  `libgd3` e `libturbojpeg` su Debian e Ubuntu): senza, non parte.
- Perché TurboJPEG e non libjpeg, che libgd porta già con sé: libjpeg su un file rotto chiama una
  funzione che deve uscire con `longjmp` (da Blaise il programma cadrebbe) e la sua struttura
  cambia da una versione all'altra; TurboJPEG dà un codice d'errore.
- Tetti: 50 milioni di punti per un JPEG (in memoria ne entrano al più 8 milioni), 8 milioni per un JPEG
  progressivo e per gli altri formati. Oltre: «falso».
- Un JPEG in quadricromia (CMYK) passa solo se intero sta negli 8 milioni di punti: TurboJPEG non lo
  converte e lo apre libgd.
- Un JPEG troncato, che libgd aprirebbe col fondo grigio, è rifiutato; un WebP animato anche.
- La trasparenza di libgd ha 7 bit: un PNG semitrasparente perde un bit di precisione.
- Misure: foto da 50 milioni di punti 0,7 secondi; con quattro insieme il server arriva a 179 MB. La memoria
  sale finché ogni thread del server ha fatto la sua prima riduzione, poi resta ferma (29 MB da 500 a 4 000
  richieste con una foto piccola).

## Posta (`pspmail.pas`, sopra la libreria `mailkit`)

`Server.SendMail` consegna a un relay SMTP o scrive un file `.eml` per messaggio in una cartella. Messaggio e
dialogo li fa la libreria `mailkit` (https://github.com/francescotinti/mailkit: `mailkit.message`,
`mailkit.smtp`); `pspmail.pas` è lo strato sopra: le opzioni del server, un cliente nuovo per ogni messaggio
(le pagine spediscono da più thread insieme), il testo italiano dei rifiuti (`PspMailText`).

| `--mail=` | Porta se non detta | Che cosa succede |
|---|---|---|
| `smtp://HOST` | 25 | in chiaro: il relay della macchina o della rete interna |
| `smtp+starttls://HOST` | 587 | parte in chiaro, poi passa al TLS (STARTTLS) |
| `smtps://HOST` | 465 | TLS dall'inizio |
| `dir:CARTELLA` | | un file `.eml` per messaggio |

- **Il certificato del relay è sempre verificato**, per il nome scritto in `--mail`, coi certificati del
  sistema e con quelli di `--mail-ca=FILE.pem` (un relay con un'autorità propria). Non c'è un'opzione per
  saltare il controllo.
- **STARTTLS non è mai facoltativo**: con `smtp+starttls://` un relay che non lo offre è un errore, e la
  lettera non parte in chiaro (chi sta in mezzo potrebbe togliere l'offerta).
- Il TLS è OpenSSL 3 se la macchina lo ha (`libssl.so.3`: TLS 1.2 e 1.3), altrimenti il TLS 1.3 di Blaise,
  che un relay fermo al TLS 1.2 rifiuta. Come per gli appender `Socket` dei registri.
- Un destinatario, testo in base64 (al più 256 KB), oggetto codificato e senza caratteri di controllo (al
  più 200 caratteri). Al più 5 messaggi per pagina; nessun limite per visitatore.
- Ciò che una pagina o un controller preparano prima di `SendMail` (`TPspMailDraft`, tenuto nella
  richiesta e buttato dopo un messaggio): versione HTML (`multipart/alternative`, al più 256 KB), a chi
  rispondere, copie e copie nascoste (al più 10 in tutto), allegati (`multipart/mixed`; al più 5, 10 MB
  in tutto prima della codifica; nome al più 100 byte senza barre, virgolette né caratteri di controllo;
  tipo `tipo/sottotipo` o dall'estensione). Ogni indirizzo passa dallo stesso controllo del destinatario.
  La copia nascosta è solo nella busta; in una cartella (`dir:`), dove una busta non c'è, è una riga
  `Bcc:` in testa al file. Il nome non ASCII di un allegato è scritto nella sola forma RFC 2231
  (`filename*=UTF-8''…`). Un allegato sta tutto in memoria, e codificato occupa un terzo in più.
- Ogni attesa ha il suo tempo massimo (5 secondi per la connessione e per ogni risposta): un relay che tace
  ferma per quel tempo, a ogni passo, la richiesta che spedisce; le altre proseguono. La ricerca del nome
  dell'host è quella del sistema, senza un tempo nostro. Nessuna coda propria: i ritentativi sono del relay.
- Ciò che non va lo dice il registro, non la pagina (che riceve falso): «posta, HOST:PORTA: destinatario
  rifiutato: risposta 550 (testo del relay)», «TLS non riuscito: …», «il server non offre STARTTLS». Il
  motivo di un TLS non riuscito lo scrive la libreria del TLS, in inglese, e con OpenSSL dice poco («the
  handshake failed»): certificato non fidato, nome diverso e versione rifiutata non si distinguono.

**Entrare nel relay** (utente e parola d'ordine): l'utente si scrive prima dell'host,
`--mail=smtps://UTENTE@HOST`. L'host comincia dopo l'ultima `@`, quindi l'utente può essere un indirizzo di
posta scritto com'è (`smtps://info@example.org@smtp.example.org`); `%`, `/`, `?`, `#` e lo spazio si scrivono
`%XX` (`%25`, `%2F`…), e così si può scrivere ogni altro segno (`%40` per `@`). La parola d'ordine arriva, in quest'ordine, da:

1. `--mail-password-file=FILE`: un file che contiene solo lei (la fine riga in fondo non conta); se altri
   utenti lo possono leggere il server avvisa (`chmod 600`);
2. l'indirizzo stesso (`UTENTE:PAROLA@HOST`): sulla riga di comando il server avvisa, perché lì la legge
   chiunque sulla macchina; nel file di configurazione avvisa se il file è leggibile da altri;
3. `PSP_MAIL_PASSWORD` nell'ambiente (in un servizio di systemd: `EnvironmentFile` con permessi 600).

- **Mai senza TLS**: con `smtp://` un utente ferma l'avvio. Nemmeno la libreria sotto manda una parola
  d'ordine su una connessione in chiaro.
- Un utente senza parola d'ordine, o una parola senza utente, fermano l'avvio. Che la coppia sia giusta
  lo si scopre alla prima lettera (il server non prova il relay all'avvio): nel registro «utente o parola
  d'ordine rifiutati: risposta 535 (…)».
- I modi sono `AUTH PLAIN` e, se il relay offre solo quello, `LOGIN`. Niente OAuth (`XOAUTH2`): un
  fornitore che vuole solo quello non si usa. Gmail accetta una «parola d'ordine per le applicazioni».
  **Microsoft 365 (Exchange Online) sta togliendo utente e parola d'ordine per spedire**: secondo il
  calendario di Microsoft del gennaio 2026 (spostato più volte: va riletto, `FONTI.md`) dalla fine di
  dicembre 2026 è spento per impostazione predefinita (l'amministratore può riaccenderlo), la rimozione
  sarà datata nel 2027, e allora il relay risponderà `550 5.7.30`. Con Microsoft 365 conviene un
  servizio di consegna (o il suo «High Volume Email»), non la casella.
- Né l'utente né la parola d'ordine compaiono nei messaggi d'errore, nei registri o in `Scheme()`.

Provato: `server.snapshots.pas` contro `tools/relay_finto.py` in chiaro, col TLS dall'inizio (1.3 e 1.2) e con
STARTTLS, e i rifiuti (certificato di cui nessuno risponde o firmato da un altro, STARTTLS non offerto,
relay col TLS chiamato in chiaro); l'ingresso con la parola da file, ambiente e indirizzo, e i rifiuti
(parola sbagliata, relay che non offre l'ingresso, relay che lo vuole e server senza utente); quaranta
pagine che spediscono insieme sotto TLS; un server SMTP vero in locale (aiosmtpd 1.4.6 con TLS dall'inizio
e con STARTTLS, un utente, parola giusta e sbagliata; la lettera riletta dal modulo `email` di Python); la
bottega che conferma un ordine attraverso il relay finto col TLS e l'ingresso (`bottega.livetests.pas`, `MailThroughARelay`). Non provato: un relay su Internet; una macchina senza
`libssl.so.3`; se sotto TLS la richiesta che aspetta il relay tiene fermo un thread o solo la sua fibra
(non misurato).

## Dati (`pspdb.pas` e la libreria `basedb`)

I driver sono nella libreria **`basedb`**, un progetto PasBuild a sé
(https://github.com/francescotinti/basedb, tutta in inglese; il commit usato è in `toolchain.version`): le
unità `basedb.sqlite`, `basedb.postgres`, `basedb.mysql`, `basedb.driver`, più `TDbConnection` (apertura da un
indirizzo, tempo massimo, transazioni), `TDbStatement` (parametri per nome, righe) e `TDbPool` (connessioni
tenute da parte). Il modulo `motore` la dichiara come dipendenza. In `pspdb.pas` resta ciò che è delle
pagine: il divieto dell'apice, l'errore di SQL consegnato quando si esegue, i tipi e i formati delle colonne,
le 32 istruzioni, i nomi delle basi, i messaggi `DB.…`. Un messaggio nuovo della libreria che una pagina può
vedere va tradotto in `PspDbText` (`pspdb.pas`), altrimenti esce in inglese. Che cosa sta dove è in
`ESTRAZIONE_DB.md`.

**Basi**, definite all'avvio con `--db=NOME=…` o nella sezione `[db]` del file di configurazione:

- SQLite: `--db=NOME=FILE`; cartella esistente, file **fuori dalla radice** (creato se manca).
- PostgreSQL: `--db=NOME=postgres://utente:parola@host:porta/base`.
- MySQL e MariaDB: `--db=NOME=mysql://…` (o `mariadb://…`).
- In coda all'indirizzo: `?socket=/percorso` (socket Unix), `?tls=require`, `?tls=verify&ca=/file`. Senza
  `tls=` la connessione a MySQL e MariaDB non è cifrata.
- Parola d'ordine: mai sulla riga di comando in servizio (la vede `ps`; il server avvisa) ma nel file di
  configurazione a 600 o, omessa dall'indirizzo, in `PSP_DB_<NOME>_PASSWORD`. Non compare mai nei messaggi
  d'errore.

**Nelle pagine**: `DB.Prepare('nome', 'select … where x = :x')`, `DB.Param('x', v)`, poi `DB.Execute` oppure
il ciclo `while not DB.EOF do … DB.Next`. **Un'istruzione con un apice è rifiutata** anche se l'apice è un
testo fisso: i valori passano solo come parametri. Senza `BeginTransaction` ogni `Execute` è confermata
subito; a fine pagina (anche per un errore) le istruzioni si chiudono e una transazione rimasta aperta si
annulla. `DB.Prepare` tiene un'istruzione alla volta (una nuova chiude la precedente); `DB.Query` ne dà altre
(al più 32 aperte per pagina) sulla stessa connessione e transazione. `DB.LastId`: `last_insert_rowid()`,
`lastval()`, `last_insert_id()`, ma solo dopo una scrittura di questa pagina su quella connessione: prima
dà 0 (su PostgreSQL un errore), anche se la connessione viene da un'altra pagina. Assegnare a una variabile `TPspQuery` un valore che non lo è dà errore
eseguendo.

**Tempi**: attesa di 2 secondi se la base SQLite è occupata da un'altra richiesta; un'istruzione è interrotta
dopo 5 secondi, fissi (su SQLite contati dal primo uso della base nella pagina). Le chiavi esterne di SQLite
sono accese.

**I tipi delle colonne sono quelli che dava SQLdb** nella versione per Free Pascal, non quelli del motore:
decide il tipo dichiarato (`integer` a 32 bit, `bigint`, `real`, `boolean`, `date`, `timestamp`,
`numeric`…), e solo dove manca il valore della prima riga. Per questo `Field` di un booleano dà `True`, di
una data `9-12-26`, e `FieldInt` di un `integer` grande lo tronca: le risposte registrate
(`tests/pagine/dati.psp`) lo pretendono.

### Migrazioni

Il lavoro lo fa la libreria **`migrationsdb`** (https://github.com/francescotinti/migrationsdb, un progetto
PasBuild a sé sopra `basedb`, in inglese; commit in `toolchain.version`): taglio dell'SQL, piano,
applicazione, stato, passi in codice. `pspmigrate.pas` le dà la connessione, la tabella `psp_migrations`, i
passi registrati per nome della base e chi esegue i file `.psp`, e compone i messaggi in italiano dalle
parti dell'errore della libreria (`EMigration`).

Lo schema di una base cresce con file SQL numerati in una cartella (`--migrations=NOME=CARTELLA`):
`001_tabelle.sql`, `002_indici.sql`… Il nome è un numero (da 1 a nove cifre), un trattino basso o alto, una
descrizione, `.sql`; conta il numero, non l'ordine alfabetico; gli altri file della cartella sono ignorati, un
`.sql` senza numero o due file con lo stesso numero fermano l'avvio.

- **Quando**: all'avvio, dopo aver letto le opzioni e prima di `global.psp` e della prima richiesta. Per ogni
  base il programma apre una connessione sua (senza tempo massimo per istruzione), crea se manca la tabella
  `psp_migrations` (`version`, `name`, `checksum`, `applied_at`) e applica in ordine i file che non vi
  compaiono. Scrive una riga per file applicato (non con `--quiet`).
- **Un file, una transazione**: le istruzioni del file e la riga in `psp_migrations` si confermano insieme. Un
  errore annulla il file, ferma l'avvio (esito 2) e dice file, riga dell'istruzione e messaggio della base; i
  file prima di lui restano applicati. Su MySQL e MariaDB `CREATE` e `ALTER` si confermano da sé: lì conviene
  un cambio di schema per file. Nel file non si scrivono `BEGIN` e `COMMIT`.
- **Un file applicato non si tocca**: di ogni file si conserva l'impronta (SHA-256, senza badare ai fine riga);
  se cambia dopo l'applicazione l'avvio si ferma. Si ferma anche per un file nuovo con un numero più basso
  di uno già applicato: le migrazioni nuove vanno in coda. Un file applicato e poi tolto dalla cartella non
  ferma nulla (lo stato lo dice).
- **Il taglio delle istruzioni**: al punto e virgola, ma non dentro un testo fra apici, un nome fra virgolette
  o accenti, un commento (`--`, `/* */`), un blocco `$$…$$` di PostgreSQL, il corpo `BEGIN … END` di un
  `CREATE TRIGGER`, `PROCEDURE` o `FUNCTION`. Non c'è `DELIMITER` (è un comando del client di MySQL).
- **`-- run-if-zero: DOMANDA`** nei commenti in testa al file: le istruzioni si eseguono solo se la domanda
  (una riga, un numero) dà 0; in tutti e due i casi il file risulta applicato. Serve per una base nata prima
  delle migrazioni: «aggiungi la colonna solo se non c'è».
- **Migrazioni in Pascal, compilate**: per ciò che l'SQL da solo non sa fare, il programma del sito registra
  un passo prima di `PspRunHttpServer`: `PspAddMigrationStep('bottega', 9, '009 nome', TMioPasso.Create())`,
  dove `TMioPasso` deriva da `TPspMigrationStep` e ridefinisce `Run(Connection: TDbConnection)`
  (`basedb.connection`). Sta nella stessa numerazione dei file (un numero è di un file o di un passo, non di
  tutti e due) e gira nella transazione della migrazione: non la conferma e non la annulla, per fallire
  solleva un'eccezione. Non ha impronta: nella tabella risulta `code`, e cambiarlo dopo l'applicazione
  non lo fa rieseguire, senza alcun avviso: le basi che l'hanno già eseguito restano com'erano, solo le
  nuove vedono il codice corretto. Quindi, come per un file, **una correzione è un passo nuovo con un
  numero nuovo**, mai una modifica a quello vecchio.
- **Migrazioni in Pascal, come pagine**: nella cartella, accanto ai `.sql`, un file `NNN_nome.psp` è una
  migrazione eseguita dall'interprete (`TPspEngine.RenderMigration`), come `global.psp`: senza richiesta
  né risposta, con `DB` e le funzioni delle pagine. Per la base della migrazione `DB` usa la connessione
  del migratore e la sua transazione: vede ciò che i file prima hanno fatto, e se fallisce non resta nulla.
  Lì `DB.BeginTransaction`, `Commit` e `Rollback` sono rifiutati (le altre basi si usano come sempre).
  Ha l'impronta come un file SQL; `run-if-zero` non vale (la condizione la scrive la pagina). L'errore dice
  file, riga e colonna. Esempi: `examples/bottega/migrazioni/009_dati_dimostrativi.psp` e `010_…`.
- **`--migrate-status`** elenca per ogni base i file con il loro stato (`applicata` con l'ora, `da applicare`,
  `applicata, ma il file è cambiato`, `applicata, il file non c'è più`, `fuori ordine`) e non tocca nulla.
- **`--schema=NOME`**: la bozza del prossimo file. Dopo aver aggiunto una proprietà o una classe conservata,
  `sito --schema=bottega` (con le opzioni di sempre: `--root`, `--context`, `--db`) scrive le istruzioni
  che porterebbero la base `bottega` alle classi, una per riga col punto e virgola, nel dialetto di quella
  base: una `create table` per ogni tabella che manca (anche quella di mezzo di un molti a molti), una
  `alter table … add column` per ogni colonna che manca, gli indici delle colonne dei legami. Non applica
  nulla, nemmeno le migrazioni in attesa: guarda la base com'è. Il testo si legge, si corregge (lunghezze,
  `not null`, `unique`, valori predefiniti, chiavi esterne: la mappatura non li conosce) e si salva a mano
  col suo numero nella cartella delle migrazioni. Sa solo ciò che dicono le classi: di una tabella usata
  anche da SQL scritto a mano (i `prodotti` della bottega) scrive le sole colonne mappate. Su una base
  che non ha classi conservate è un errore (esito 2).
- **Due programmi che partono insieme sulla stessa base**: il secondo che prova a registrare lo stesso file
  trova la riga del primo, il suo file si annulla e l'avvio fallisce; riparte e trova tutto applicato. Non c'è
  un blocco esplicito.
- **Dove si dichiarano**: nel file del sito, `<migrations db="NOME" path="CARTELLA"/>` (la cartella parte
  da quella del file, se non comincia con una barra): è il modo di bottega e scheletro, e i comandi d'avvio
  non cambiano. Oppure `--migrations` sulla riga di comando. La stessa base in due posti ferma l'avvio.
- Nel file di configurazione: sezione `[migrations]`, una riga `nome = cartella` per base; `no-migrate = 1`
  in `[psp]`.

Le idee vengono da openutils-dbmigration (`FONTI.md`): script numerati applicati all'avvio, l'interruttore
per spegnerli, l'istruzione eseguita solo se una domanda dà zero. Diverso da lì: un errore ferma l'avvio
invece di segnare la versione come fatta, e si tiene una riga per file invece di un numero solo.

### SQLite

Il programma chiede `libsqlite3.so.0`, che c'è dovunque c'è SQLite. Le connessioni di SQLite restano
aperte fra una pagina e l'altra come quelle dei server (al più una per thread del server, 30 secondi): ciò
che una pagina lascia sulla connessione (`PRAGMA`, tabelle temporanee) lo trova la successiva; un file
della base sostituito sotto il programma acceso si vede quando le connessioni ferme scadono. Una base in
memoria non si tiene. Ogni connessione tiene preparate le ultime 64 istruzioni chiuse (`--statement-cache`),
per testo: la pagina che prepara lo stesso testo non lo fa preparare di nuovo, e i valori legati la volta
prima non restano. Misurato il 2026-12-28 sulla bottega senza `--dev` (richieste al secondo, una
connessione e 24; prima → connessioni tenute → istruzioni tenute): home 341 → 360 → 378 e 3 380 → 3 496 →
3 519; categoria 863 → 1 002 → 1 054 e 8 479 → 9 149 → 9 248; prodotto 1 015 → 1 188 → 1 295 e 10 952 →
12 147 → 12 686. Vale con visite continue: una connessione ferma da 30 secondi si chiude, e chi arriva dopo
apre e prepara da capo. Sotto carico (20 connessioni insieme, `ab`): letture con un'istruzione annidata 1 500 al secondo,
memoria ferma (anche su pagine che falliscono a metà transazione); scritture circa 60 al secondo e, con 20
scrittori insieme, un decimo rifiutato con «database is locked» dopo i 2 secondi d'attesa: è SQLite col suo
diario predefinito, un `fsync` per inserimento. La richiesta rifiutata riceve 500 e non scrive a metà.

### PostgreSQL

- **libpq si carica quando serve** (`dlopen` di `libpq.so.5`): il programma non la chiede per partire e per
  compilare non serve il pacchetto di sviluppo. Se una base è PostgreSQL e la libreria manca, il server non
  parte e lo dice.
- **I valori sono sempre parametri** (`PQexecParams`): i `:nome` diventano `$1`, `$2`…, e ogni valore parte
  come testo, intero a 64 bit, reale, intero per un booleano, sconosciuto per un nullo. Perciò per una data
  scritta come testo si scrive `cast(:d as date)` (un `TDate`, un `TTime` o un `TDateTime` parte invece col suo
  tipo, e il cast non serve), per un booleano `:b = 1`.
- **Istruzioni tenute preparate sul server** (`--statement-cache`, 64 per connessione): la prima
  volta un'istruzione parte intera (`PQexecParams`); se la stessa connessione la rivede, dalla
  seconda volta è preparata col suo nome (`PQprepare`) e poi solo legata ed eseguita
  (`PQexecPrepared`): chi la usa una volta sola non paga un giro di rete in più. Misurato il
  2026-12-28 su una pagina con tre letture (richieste al secondo, spenta → accesa, con 1, 8 e 24
  connessioni): 3 061 → 4 258, 15 692 → 19 763, 23 868 → 28 056. Se i tipi dei parametri cambiano
  (un numero, poi un nullo) o la tabella cambia colonne («cached plan must not change result
  type»), l'istruzione si riprepara da sé; dentro una transazione quell'errore l'ha già annullata.
  Un'istruzione che esce dalle 64 è rilasciata anche sul server (`DEALLOCATE`). Da sapere: dopo
  cinque esecuzioni PostgreSQL può passare a un piano generico, uguale per ogni valore
  (`plan_cache_mode`, nella documentazione di `PREPARE`, letta il 2026-12-28).
- **Senza `sslmode` nell'indirizzo** libpq sceglie da sé («prefer»): se il server offre il TLS la
  connessione è cifrata, anche sulla stessa macchina. Sulla pagina con tre letture costa una
  decina di punti (con 1, 8 e 24 connessioni: 4 258 contro 4 735, 19 763 contro 21 746, 28 056
  contro 30 906 con `PGSSLMODE=disable` nell'ambiente) e 12 MB di memoria.
- I tipi delle colonne vengono dagli OID: interi, `bigint`, reali, `numeric` (come reale: `166.70` si legge
  `166.7`), booleani (`True`/`False`), date e ore, `timestamptz` riportato all'ora universale. Gli altri
  tipi (uuid, json, intervalli, bytea) arrivano come li scrive PostgreSQL.
- Connessioni tenute da parte fra una pagina e l'altra (al più 8 per base, 30 secondi, con una prova dopo
  3 secondi di riposo); una connessione su cui un'istruzione è fallita si chiude. `DB.LastId` è
  `lastval()`, e vale solo dopo un insert di questa pagina. Sotto carico la memoria del programma sale
  per milioni di richieste (misurato: da 33,5 a 43,3 MB con 20 richieste insieme): è memoria che `malloc`
  trattiene nelle arene dei thread, non una perdita; con `MALLOC_ARENA_MAX=1` nell'ambiente si ferma a 34 MB.
- Un errore porta in coda lo stato SQL («(stato SQL 23505)»): `TPspDao` ci riconosce la chiave doppia.
- Misure (PostgreSQL 18 in locale, 16 connessioni insieme): una select con un parametro 16 000 richieste al
  secondo. Memoria: con un thread ferma (22 044 kB per 320 000 richieste); coi 24 thread predefiniti sale
  rallentando (da 31 a 35,6 MB in 1,2 milioni di richieste, 2 byte l'una nell'ultima metà). Il driver da
  solo non perde; la causa della salita non è dimostrata, l'ipotesi sono le arene dell'allocatore, una per
  thread.

### MySQL e MariaDB

- **libmariadb si carica quando serve** (`dlopen` di `libmariadb.so.3`: pacchetto `mariadb-connector-c` su
  Fedora, `libmariadb3` su Debian e Ubuntu), come libpq. Parla con MariaDB e con MySQL di Oracle. La
  libreria di Oracle (`libmysqlclient`) non si usa: le sue strutture hanno un'altra disposizione.
- **I valori sono sempre parametri di un'istruzione preparata** (`mysql_stmt_prepare`,
  `mysql_stmt_bind_param`): i `:nome` diventano `?`, il testo dell'istruzione va al server senza valori, e
  i valori partono a parte, in binario. In `basedb.mysql.pas` non c'è, e non deve mai esserci, un punto in
  cui un valore entri nel testo dell'SQL: solo `mysql_stmt_*`.
- `MYSQL_BIND` e `MYSQL_FIELD` sono strutture del C composte e lette in memoria alle loro posizioni (Linux
  a 64 bit), controllate su `mariadb_stmt.h` e `mysql.h` di Connector/C 3.4 insieme ai numeri di opzioni e
  tipi. Sono le stesse dalla 3.0; con un'altra piattaforma vanno ricontrollate.
- **Istruzioni tenute preparate sul server** (`--statement-cache`, 64 per connessione): la pagina che
  prepara lo stesso testo lega i valori ed esegue, senza un giro di rete per preparare. Misurato il
  2026-12-28 su una pagina con tre letture (richieste al secondo, spenta → accesa, con 1, 8 e 24
  connessioni): MariaDB 2 715 → 3 934, 13 962 → 18 226, 24 941 → 31 291; MySQL 8 2 441 → 3 698, 13 271 →
  17 600, 23 098 → 30 408. Il server conta le istruzioni preparate di tutte le sue connessioni insieme
  (`max_prepared_stmt_count`, 16 382 se non lo si cambia): un programma ne tiene al più 64 per ognuna
  delle connessioni aperte (8 ferme per base, più quelle in uso); con molti programmi sullo stesso
  server si abbassa `--statement-cache` o si alza il tetto del server. Un'istruzione tenuta che il
  server vuole ripreparata, o il cui risultato ha cambiato colonne perché la tabella è cambiata, si
  riprepara da sé.
- Le righe di una select arrivano tutte insieme (`mysql_stmt_store_result`): così più istruzioni restano
  aperte sulla stessa connessione (una scrittura dentro il ciclo di una select). Una select enorme sta
  quindi in memoria intera.
- Tipi delle colonne: interi, `bigint`, `int unsigned` (come intero a 64 bit: giusto anche oltre
  2 147 483 647; nullo si legge vuoto), `decimal` (come reale: `166.70` si legge `166.7`; senza cifre
  decimali come intero), reali, date e ore (i millesimi di `datetime(3)` restano), testo.
- Tetto di durata di un'istruzione: `max_statement_time` (MariaDB, ogni istruzione) e, se il server non lo
  conosce, `max_execution_time` (MySQL, solo le select).
- Un errore porta in coda il suo numero («(errore MySQL 1062)»): `TPspDao` ci riconosce la chiave doppia. Gli
  errori di connessione portano il testo della libreria («Access denied for user…»).
- Provato su MariaDB 11.8 e MySQL 8.4 con `tests/pagine-mysql`; a mano socket Unix, `tls=require` (cifra
  `TLS_AES_256_GCM_SHA384`), `tls=verify` con l'autorità giusta e con una sbagliata, senza `tls=` (non
  cifrata), porta chiusa, parola sbagliata, connessione chiusa dalla base mentre riposa (la prima pagina
  entro 3 secondi fallisce, la successiva va; dopo 3 secondi la prova se ne accorge).
- Misure (in locale, 16 connessioni insieme): una select con un parametro 16 000 richieste al secondo su
  tutti e due i server. Memoria con un thread: ferma, su pagine buone (17 584 kB per 200 000 richieste) e su
  pagine che falliscono (17 688 kB per 40 000, ognuna con una connessione nuova). Coi thread predefiniti
  sale rallentando come con PostgreSQL (da 20,8 a 21,4 MB in 200 000 richieste).

## Sicurezza

- Uno script in una pagina è codice eseguito sul server: non vede file system, processi o rete. Una funzione
  dell'ospite si registra solo quando serve, una per una.
- Chi può scrivere o modificare una pagina `.psp` può eseguire codice: i permessi sulla cartella delle
  pagine sono parte della sicurezza (le pagine leggibili ma **non scrivibili** dall'utente del servizio).
- Ciò che arriva dalla richiesta (o dalla base di dati) e finisce nell'HTML va codificato da chi scrive la
  pagina con `Server.HTMLEncode`: per fedeltà ad ASP `<%= %>` non codifica.
- Ogni esecuzione ha limiti di istruzioni, output, profondità e oggetti; non di tempo né di memoria.
- Nessun percorso preso dalla richiesta senza canonicalizzazione; un file o una cartella il cui nome comincia
  con `_` o `.` non si serve mai; le viste dei controller, i file caricati e le basi SQLite stanno fuori
  dalla radice (lo controlla l'avvio).
- I valori entrano nell'SQL solo come parametri; un'istruzione con un apice è rifiutata.
- Token dei moduli su ogni modulo che modifica qualcosa (vedi «Sessioni, moduli, `Application`»); un
  identificativo di sessione è casuale, `HttpOnly`, `SameSite=Lax`.
- Un indirizzo dichiarato `api="true"` non ha il token dei moduli: lì la sessione del browser non vale come
  utente (`pspauth`), chi chiama si presenta a ogni richiesta.
- Intestazioni e cookie con ritorni a capo sono rifiutati; il registro toglie i caratteri di controllo.
- Il server ascolta solo su 127.0.0.1 e, senza `--read-timeout`, non chiude le connessioni ferme: davanti va
  sempre un proxy con i suoi tempi massimi e il suo tetto al corpo.
- `--dev` mostra ai visitatori il dettaglio degli errori: mai in produzione.
- `--trust-proxy` solo dietro un proxy che scrive lui `X-Forwarded-For` e `X-Forwarded-Proto`.
- La parola d'ordine di una base non va sulla riga di comando.
- La posta non ha una coda propria né ritentativi: una lettera che il relay non prende è persa (la pagina riceve falso).
- L'area riservata della bottega nasce spenta: il primo amministratore viene da `BOTTEGA_ADMIN` e
  `BOTTEGA_ADMIN_PASSWORD` (almeno 10 caratteri) al primo avvio (`examples/bottega/avvia.sh`).

## Che cosa manca

- `Response.Flush` (mandare la pagina a pezzi): il nome è riconosciuto, la chiamata dà errore.
- Tetti per pagina di tempo e di memoria, il tetto ai campi di un modulo, la cache spegnibile (`--time-limit`,
  `--memory-limit`, `--max-fields`, `--no-cache`: rifiutate all'avvio). Per la memoria c'è il tetto di 8 MB a
  testo: una pagina che raddoppia un testo senza fine (`www/prove/troppo-testo.psp`) è fermata con il processo
  a 24 MB (misurato il 2026-12-13; prima del tetto arrivava a 3,1 GB). Non è un tetto alla somma: molti testi
  grandi tenuti insieme (in un array, in oggetti) non sono contati; il riparo complessivo resta `MemoryMax`
  nel servizio (`deploy/psp.service`).
- Un tempo massimo sull'intera richiesta (c'è solo quello sul silenzio, e va chiesto: `--read-timeout`).
- Dati: `libmysqlclient` di Oracle al posto di `libmariadb`; certificati client verso la base; basi in sola
  lettura.
- Una parte di un file (`Range`); brotli.
- Nell'interprete e nelle classi: vedi «Non ci sono» e «Non c'è» in «L'interprete».
- Altre piattaforme (ARM64, Windows, macOS).

## Cose non verificate

- Lavori in sottofondo: non provati dal vivo un lavoro in corso all'arresto (l'attesa è scritta, non
  provata), più lavori insieme (`--job-workers` oltre 1), un lavoro `at` aspettato fino alla sua ora vera,
  il giorno del cambio dell'ora legale; non misurato che cosa costa alle pagine un lavoro lungo.
- Stato di salute: non provato con chi lo interroga davvero (un bilanciatore, Kubernetes, un `ExecStartPost`
  di systemd), né con PostgreSQL o MySQL spenti sotto un server acceso (provati SQLite senza la sua cartella
  e Valkey fermato); non misurato quanto costa un'interrogazione al secondo.
- Parole d'ordine: SHA-1 dentro PBKDF2, senza bcrypt o Argon2. I 600 000 giri sono meno di quanto si
  raccomanda oggi per SHA-1 (1,3 milioni): è un compromesso col tempo di un accesso. Ogni tentativo costa al
  server circa due decimi di secondo di calcolo non interrompibile: chi offre un accesso lo limita con
  `Server.RateLimit`.
- `Server.RateLimit`: conti in memoria, nel processo. Un riavvio li azzera; più processi dietro lo stesso
  proxy contano ognuno per sé; finestra fissa (al confine fra due finestre passano fino a 2 × Max); al più
  10 000 chiavi, oltre si perdono le più vecchie. Limitare per indirizzo ferma chi prova da un indirizzo,
  non chi ne usa molti, e chi condivide l'indirizzo con chi sbaglia resta fuori con lui.
- Con `--trust-proxy` l'indirizzo del visitatore è l'ultimo di `X-Forwarded-For`: vale se il proxy lo
  scrive o lo accoda (`deploy/nginx.conf` lo fa). Con più proxy in fila si vede il penultimo proxy.
- Immagini: non si leggono WebP animati, TIFF, HEIC, AVIF; non si scrive WebP. I profili di colore non
  vengono applicati (una foto in un profilo largo esce un po' spenta). Il ritaglio è solo al centro: non c'è
  un punto d'interesse. Provato con immagini generate, non con un archivio di foto vere di molte fotocamere.
- `Response.SendFile` sceglie il tipo dall'estensione del nome: per ciò che non passa da `SaveImage` (PDF,
  archivi) il contenuto si controlla solo con `Request.FileKind`, cioè la firma iniziale.
- Verifica nel browser: emporio e bottega a mano dopo gli ultimi cambi (finora `server.livetests.pas` e istantanee di
  Firefox senza finestra); foto vere di telefono.
- Il limite sulle istruzioni non interrompe una singola chiamata lunga a una funzione dell'ospite; una
  riduzione d'immagine o il calcolo di un'impronta durano quanto durano.
- Una prova di carico di ore su questa versione (quella fatta è di 15 minuti per server:
  `PRESTAZIONI.md`).
- `deploy/psp.service` installato come servizio di sistema con nginx e HTTPS (serve root); Apache.
- Posta: provata contro un server SMTP vero in locale e contro `tools/relay_finto.py`, non contro un relay su
  Internet.
- Dati: `TPspDao` e la bottega su PostgreSQL e su MySQL (le istruzioni della bottega sono scritte per
  SQLite); il server avviato senza `libpq` o `libmariadb` installate (il messaggio c'è, la prova no);
  `libmariadb` più vecchie della 3.4 in locale (la CI usa quella di Ubuntu); una select con moltissime righe;
  una base PostgreSQL che cade mentre il server lavora è provata chiudendo la connessione dal lato del server
  (`pg_terminate_backend`), non riavviando PostgreSQL; TLS verso le basi nell'integrazione continua (provato
  solo in locale).
- Con il riuso delle connessioni ai server, ciò che una pagina imposta sulla connessione (`SET …`, tabelle
  temporanee) può essere visto da una pagina successiva.
- La salita lenta della memoria coi thread predefiniti su PostgreSQL e MySQL (ferma con `--threads=1`):
  causa non dimostrata.
- Sotto scritture continue SQLite si satura e qualche richiesta aspetta oltre i 2 secondi: risponde 500
  («database is locked»), non scrive a metà. Con `--threads=1` nessuna. Le strade possibili sono in
  `NEXT_SESSION.md`. Un rifiuto *senza* attesa aveva un'altra causa, tolta il 2026-12-25: una lettura
  non finita (la ricerca di una riga sola, lasciata sulla sua riga) teneva il blocco di lettura della
  connessione, e la scrittura fatta subito dopo sulla stessa connessione, mentre un altro scriveva, era
  rifiutata all'istante. Ora `pspdb` chiede sempre una riga avanti, e la ricerca di una riga sola finisce
  appena letta. Resta possibile con una lettura di più righe lasciata a metà, o con una transazione che
  prima legge e poi scrive: non rimisurato quanto pesi ancora la saturazione.
- `Application.Lock` tenuto da una pagina lenta fa aspettare le altre che lo chiedono.
- Casi instabili noti di `server.snapshots.pas`: con MySQL 8 `errore-lenta.psp` ogni tanto dà «interrotta: 0» contro
  «1» (MySQL non interrompe la `sleep`: 1 volta su 25); lo scambio della bottega a cavallo della mezzanotte
  UTC. Nella CI: `gh run rerun <id> --failed`, e lo si riferisce.
- Una volta sola, non riprodotto: «413 max-request» fallito in `server.livetests.pas`.

## Difetti di Blaise e come sono aggirati

Trovati con la v0.16.2 e segnalati a chi mantiene Blaise (`segnalazione/`: `SEGNALAZIONE.md`, in inglese, con
i programmi che li riproducono; https://github.com/graemeg/blaise/issues/280). Il 2026-12-18 l'autore li ha
dati per corretti tutti e nove. Con la v0.17.0 (riprovati il 2026-12-23) e col commit fissato ora (il 2026-12-25, tranne `deadline_crash`) i programmi di `segnalazione/` non li
riproducono più: memoria ferma a due lunghezze, `@Result` compila, `deadline_crash` regge 500 000 richieste
con le scadenze. I rimedi per le perdite di memoria sono stati tolti, ciascuno con la sua misura
(`HISTORY.md`); gli altri sono ancora nel codice, e la lista dice quali. Gli ultimi due difetti della lista
sono nuovi, e non sono segnalati. Le regole per chi scrive codice sono in `BLAISE.md`.

- **Tempi massimi che facevano cadere il programma**: ogni attesa con scadenza (`ReadTimeoutMs`,
  `WriteTimeoutMs`, e il ciclo di accettazione di `TTcpServer`) avviava una fibra d'appoggio, e sotto carico
  su più processori il programma moriva lì (`segnalazione/deadline_crash.pas`). Corretto: i tempi massimi
  sono tornati in `psphttp` come opzione (`--read-timeout`; `PspDefaultReadTimeoutMs` resta 0), provati con
  1,7 milioni di richieste. Tenerli sempre accesi è da decidere: costano 2-3 MB e un assestamento lungo. Il ciclo di accettazione resta il nostro (`TPspHttpListener`): con `TTcpServer.Serve`
  il server regge ma le pagine vanno più piano (`HISTORY.md`, 2026-12-18); da decidere.
- **Funzioni del compilatore che non rilasciavano il testo restituito** (`ReadFile`, `DoubleToStr`,
  `ParamStr`, `GetCurrentDir`, `GetEnvironmentVariable`): corrette, rimedio tolto. `PspReadFile`
  (`psppaths.pas`) ora chiama `ReadFile` (il nome resta: lo usa tutto il motore); i file statici vanno da 79 000 a
  116 000 richieste al secondo e la memoria resta ferma. Non toccati: `DbEnvironment` della libreria `basedb`
  (legge l'ambiente con `getenv`: è un altro progetto) e i numeri reali, che `pspnumber` scrive cifra per
  cifra per avere quelle di Free Pascal, non per il difetto.
- **Memoria per ogni fibra creata**: 154 byte che non tornavano. Corretto (`segnalazione/fiber_leak`: 100 000
  fibre, memoria ferma). Le fibre delle connessioni si riusano ancora: costa meno che crearle.
- **Attesa di un'altra fibra** (`TFiberWaitGroup`) e **`TFiberMutex`**: con la pagina in una fibra
  figlia attesa dalla fibra della connessione, e i depositi protetti da `TFiberMutex`, sotto carico il
  server era caduto e una volta aveva smesso di accettare connessioni. Corretti secondo l'autore; rimessi
  in una copia il 2026-12-18 reggono 8 milioni di richieste, ma le pagine vanno dal 15 al 25% più piano
  (`HISTORY.md`). **Il rimedio resta** (`TPspLock` sul mutex di sistema, la pagina nella fibra della
  connessione, `PulseFiber` che ogni 20 ms risveglia il ciclo di accettazione) finché non si decide. Per
  aspettare altre fibre: `FiberSleep(1)`, non `FiberYield()` né `FiberSleep(0)`.
- **`@Testo[i]` su un parametro `const`**: se il testo ha un altro proprietario viene rilasciato una
  volta di troppo. Per passare un testo a una funzione C: `Pointer(Testo)`.
- **`case Funzione(...) of` su un testo** non rilasciava il valore: corretto, rimedio tolto (`pspmultipart.pas`).
- **`@Result` in una funzione piccola** chiamata più volte da un'altra routine ferma il compilatore
  («register promotion: address taken of promoted register»): il valore passa per una variabile locale. Lo
  stesso con l'indirizzo di un parametro o di una variabile locale.
- **`ListDirectory`** perdeva memoria a ogni chiamata: corretta, rimedio tolto. La cartella dei file caricati
  si legge con lei (`PspListUploads` in `pspupload.pas`): via le dichiarazioni di libc e la posizione del nome
  nella `struct dirent`, che valeva solo per Linux a 64 bit.
- **`THttpFiberServer`** (non lo usiamo): con la v0.16.2 mandava intestazioni e corpo in due invii, con 40 ms
  di attesa sulle connessioni persistenti; rispondeva `keep-alive` a HTTP/1.0; non leggeva il corpo delle
  richieste; la memoria cresceva a ogni connessione. **Corretti tutti e quattro**, misurato il 2026-12-19 col
  commit fissato (`e23fa5c0`) e col ramo principale (`41d4d504`): 0,025 ms a richiesta su una connessione
  tenuta; a HTTP/1.0 risponde `Connection: close` e chiude (`keep-alive` solo se chiesto); il corpo arriva
  al gestore (provati 19 byte, 100 000 byte, due `POST` sulla stessa connessione); memoria ferma fra 6,2 e
  6,8 MB in 600 000 connessioni. Lo stesso con l'esempio dell'autore aggiornato (`1df5a4f`). Programma e
  misure in `~/.cache/psp/prova-http-41d4d504`.
- **Ricompilazione a pezzi e metodi `abstract`** (nuovo: c'è da `22dca1fc`; con `c8999ceb` il programma
  partiva lo stesso). Una classe che non ridefinisce un metodo `abstract` ereditato da una classe di un'altra
  unità, quando la sua unità viene ricompilata e quella della classe base no, chiede al collegamento il nome
  del metodo senza corpo: il programma non parte («symbol lookup error: undefined symbol»). Una build da zero
  va bene. Capitava con `TPageObject` e `TPspBeanObject`, che lasciano a chi deriva `HasMember` e `Invoke`
  di `TPspHostObject`: per questo quei due metodi hanno un corpo che solleva un'eccezione invece di
  `abstract`, e `build.sh` controlla che a nessun programma manchi un nome (se capita: `./build.sh clean`
  e poi `./build.sh`). Provato cambiando l'interfaccia di otto unità, una alla volta: 200 test ogni volta.
  Il programma minimo (quattro file) è stato inviato all'autore il 2026-12-19, nella risposta alla issue 280;
  **c'è ancora** col ramo principale di quel giorno (`41d4d504`).
- **Blocchi di memoria sopra i 2 KB** (non segnalato): sopra i 2048 byte (`LARGE_THRESHOLD` in
  `runtime.mem.pas`) ogni blocco o testo è una zona sua presa con `mmap`. C'è una cache per thread, ma manca
  il colpo in due casi: guarda solo l'ultimo blocco liberato, e se è più piccolo di quello chiesto lo butta
  (`munmap`) e ne prende uno nuovo; e un blocco liberato da un thread diverso da quello che l'ha preso (una
  fibra che si è spostata) non entra in cache. In più `TTcpConn.Read` prende un blocco a ogni lettura e lo
  ricopia un byte alla volta (`BytesToString`). Rimedio nostro in `psphttp`: il lettore delle richieste
  (`POST` di 20 KB da 15 500 a 62 000 al secondo). **Sulle pagine pesa poco**: una `mmap` e una `munmap` per
  richiesta sopra i 2 KB di HTML, il 2-4% del tempo.
- **Conteggio dei riferimenti fra thread** (non segnalato): sotto carico le pagine passano il tempo in
  `_AtomicAddInt32` e `_AtomicSubInt32` (testi e oggetti condivisi fra le richieste, a cominciare dall'albero
  compilato) e, per gli oggetti, nel blocco di `_WeakZeroSlots`. Una pagina di 30 KB fa 1 345 richieste al
  secondo con un thread e 5 990 con 24; la pagina iniziale della bottega 443 con uno e 3 320 con 24.
  **Con molti thread la velocità dipende da dove il linker mette `WeakMutex`**: lo stesso sorgente fa 3 340 o
  2 370 al secondo secondo che l'indirizzo (`nm PROGRAMMA | grep " V WeakMutex"`) modulo 64 dia 48 oppure no, e
  la posizione cambia a ogni modifica del programma. Con 1 e 4 thread non conta. Due misure si confrontano
  solo a parità di posizione. **Misurato con Blaise di prima della v0.17.0**: da quella versione `WeakMutex`
  non c'è più (una tabella a strisce, e chi non ha riferimenti deboli non prende nessun lucchetto: creare e
  liberare un oggetto costa 49 ns con un thread e 64 con sedici, il 2026-12-25); la differenza fra due build
  non è stata rimisurata.
- **Statistiche di memoria di SQLite: spente** dalla libreria `basedb` all'avvio del programma
  (`sqlite3_config(SQLITE_CONFIG_MEMSTATUS, 0)`). Accese, ogni blocco che SQLite prende o lascia passa per un
  solo mutex, ed è lì che i thread facevano la coda: la pagina iniziale della bottega con 24 thread è passata
  da 1 030 a 1 680 richieste al secondo (con 4 da 1 160 a 1 220, con uno uguale). `sqlite3_memory_used`
  risponde 0 e un tetto morbido di memoria non ha effetto: il motore non li usa.
- **La classe di un oggetto del sito si trova senza costruire testi** (`TPspBeanRegistry.FindClass`): due
  dizionari riempiti all'avvio, per nome com'è scritto e per nome in minuscolo, poi solo letti. Prima ogni
  ricerca metteva in minuscolo il nome di ogni classe registrata, e ogni testo nuovo è memoria presa e
  lasciata: la pagina iniziale della bottega è passata da 350 a 443 richieste al secondo con un thread, da
  1 218 a 1 646 con 4, da 1 783 a 3 322 con 24.
- Dentro un programma Blaise `/proc/self/status` si legge vuoto: la memoria si misura da fuori
  (`/usr/bin/time -f %M`, o `/proc/PID/status` col PID del programma). Gli oggetti di Blaise non passano per
  `malloc`: un tracciatore precaricato vede solo le librerie C.

Il dialetto (stringhe contate da 0, `Pos` che dà −1, nomi che mancano, cose da non usare) è in `BLAISE.md`.
- **`Halt` da dentro lo scheduler delle fibre** (trovato il 2026-12-23, non segnalato): `Halt` rilascia le
  variabili globali del programma e poi chiama `exit()`, che fa liberare al thread la sua memoria, mentre
  gli altri thread dello scheduler girano ancora e interrogano il reattore. Una volta ogni tanto il server
  finiva l'arresto ordinato con un errore di segmento (esito 139) invece che con 0: 6 arresti su 80 in
  una build, nessuno su 160 in quella di prima (dipende da come il linker dispone il programma). Rimedio:
  `psphttp` finito l'arresto (sessioni salvate, registri scritti e chiusi) esce con `_exit`, senza
  smontare nulla: 100 arresti su 100 con esito 0. Con Blaise 0.17.0 anche `Halt` ha dato 100 arresti su 100: non prova che sia corretto (dipende dalla
  disposizione), quindi il rimedio resta.


## Server di prova delle basi di dati

Server privati per i test sui motori di rete (vanno riavviati dopo un riavvio della macchina):

    ~/.cache/psp/pg/start.sh                      # PostgreSQL 18, 127.0.0.1:54329
    ~/.cache/psp/maria/start.sh &                 # MariaDB 11.8, 127.0.0.1:33069
    ~/.cache/psp/mysqlsrv/start.sh &              # MySQL 8.4, 127.0.0.1:33070 (scompattato, non installato)
    export PSP_TEST_PG=postgres://psp:x@127.0.0.1:54329/psptest \
           PSP_TEST_MYSQL=mysql://psp:segreto@127.0.0.1:33069/psp \
           PSP_TEST_MYSQL8=mysql://psp:segreto@127.0.0.1:33070/psp \
           PSP_TEST_REDIS=redis://:segreto@127.0.0.1:63799

Il cliente OpenID Connect si prova contro un fornitore in rete con `PSP_TEST_OIDC`: `python3 tools/fornitore_finto.py 8298 &`
e `PSP_TEST_OIDC=http://127.0.0.1:8298` per il giro intero (lo fa la CI); `PSP_TEST_OIDC=https://accounts.google.com` per
leggere documento e chiavi di un fornitore vero in HTTPS (richieste a un servizio esterno: solo a mano).

Con le tre variabili impostate `./build.sh` (i test di `motore/src/test/pascal/db.tests.pas`) e
`./build.sh snapshot` provano anche i tre server; senza, quelle prove passano senza provare nulla. La base
indicata viene sporcata con le tabelle di prova. Varianti: in coda all'indirizzo `?socket=…`
(`~/.cache/psp/pg`, `~/.cache/psp/maria/sock`, `~/.cache/psp/mysqlsrv/sock`) oppure
`?tls=verify&ca=$HOME/.cache/psp/tls/ca.pem`. La libreria `basedb` ha i suoi test con `BASEDB_TEST_PG`,
`BASEDB_TEST_MYSQL`, `BASEDB_TEST_MYSQL8` (`ESTRAZIONE_DB.md`).

Server, download e dati di prova stanno sotto `~/.cache/psp`. Prima di una prova la porta dev'essere libera
(`ss -ltn`): un server vecchio rimasto acceso risponde al posto di quello nuovo, che non parte.

## Da verificare

Affermazioni ereditate dai due documenti di prima, non ricontrollate sul codice attuale o non collocabili con
certezza:

- Le misure riportate (richieste al secondo, memoria, tempi delle immagini) sono quelle prese prima della
  ristrutturazione in moduli: i programmi sono gli stessi, ma non sono state rifatte.
- Quante richieste fanno oggi le risposte registrate (`server.snapshots.pas`) e quante verifiche fa la sola parte di `server.livetests.pas` sul sito `www/`
  (le cifre di prima, 153 richieste singole e quattro scambi, erano del confronto fra due server).
- Il confronto delle immagini ridotte in `server.snapshots.pas` (misure, trasparenza, punti con ImageMagick, tetto
  del 2% di scarto) era fatto contro le immagini della versione per Free Pascal: da controllare contro che
  cosa si confronta ora.
- I rifiuti di `psphttp` (400, 414, 431, 501, 505) sono descritti come in origine; li prova
  `tools/protocollo.py`, non sono stati riletti uno per uno nel codice.
- `Session`: che un identificativo presentato dal client ma sconosciuto al server non venga mai adottato, e
  che al tetto delle sessioni quelle vive restino e la richiesta in più riceva un errore.
- `Session.CheckCsrf` accetta il token della sessione oppure quello del cookie `PSPCSRF`; che il cookie
  `PSPCSRF` riceva `Secure` come quello di sessione.
- Indirizzi con parametri: che un valore con caratteri di controllo o codifica sbagliata non corrisponda (404).
- `before.psp`: che valga anche per `404.psp` e `500.psp`, e che una pagina compilata senza venga
  ricompilata quando il file compare.
- Il file delle sessioni: scrittura atomica (c'è una rinomina nel codice) e compatibilità del formato col
  ramo `fpc`.
