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
delle novità da segnalare in `DA_DECIDERE.md`).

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
| `examples/starter` | sito vuoto: una pagina e un controller, senza base di dati. `tools/new-site.sh CARTELLA [NOME]` ne fa una copia fuori dal repository, col suo `build.sh` (`tools/new-site/`: ciò che il sito riceve) | `examples/starter/target/starter` |
| `examples/scheletro` | sito piccolo con controller, viste, un DAO, un modulo e le migrazioni | `examples/scheletro/target/scheletro` |
| `examples/bottega` | sito completo con controller compilati e viste («Model 2»), area riservata, classi nelle pagine, dispatcher e azioni | `examples/bottega/target/bottega` |
| `www/` | sito d'esempio e di prova di `pspd` (`index.psp`, `saluto.psp` con modulo e sessione, `contatore.psp` con inclusioni e `Application`, `carica.psp` e `file.psp` per i file caricati, `messaggi.psp` con i dati, `prove/` con errori e pagine-bomba volute) | |
| `tests/` | `pagine`, `pagine-avvio`, `pagine-pg`, `pagine-mysql`, `pagine-oggetti`, `pagine-classi` (radici di prova), `attese` (le risposte registrate), `immagini`, `riferimento/tabella-modulo.txt` (uscita attesa di modulo e tabella) | |
| `deploy/` | `psp.ini`, `psp.service` (systemd), `nginx.conf` | |
| `segnalazione/` | la segnalazione dei difetti di Blaise (inviata: non si tocca senza l'OK dell'utente) | |

I siti con codice compilato (`negozio`, `starter`, `scheletro`, `bottega`) sono moduli PasBuild: `src/main/pascal/` con
`models/`, `dao/`, `controllers/` e `generated/`; `views/` (le viste, fuori dalla radice) e `www/` (la radice)
accanto. Il file `generated/<sito>beans.pas` lo scrive il generatore, sta nel repository e `build.sh` lo rifà a
ogni build (`pasbuild generate`): se cambia, va nel commit insieme alla classe che l'ha fatto cambiare.

Comandi, dalla radice:

    ./toolchain.sh                 # Blaise, PasBuild, basedb, migrationsdb, authdb, logkit, validator e mailkit alle versioni di toolchain.version, sotto ~/.cache/psp
    ./build.sh                     # generatore, poi «pasbuild test» su tutti i moduli: atteso «OK (325 tests)»
    ./build.sh compile -m pspd     # un goal e le opzioni di PasBuild: qui solo pspd con le sue dipendenze
    ./build.sh livetest            # le prove dal vivo: server ed emporio (214 verifiche), scheletro (10), starter (5), bottega (293; 683 coi tre server delle basi): ALL OK (N checks); -m bottega solo lei
    ./build.sh snapshot            # le risposte registrate in tests/attese: ALL OK (207 checks), 235 coi server delle basi e Redis; -p record le riscrive
    pspd/target/pspd --root=www --port=8080 --dev --db=messaggi=$HOME/.cache/psp/messaggi.sqlite \
        --uploads=$HOME/.cache/psp/uploads
    examples/emporio/avvia.sh 8090 --dev      # le sue prove: ./build.sh livetest -m pspd (57 verifiche)
    examples/bottega/avvia.sh 8091 --dev      # le sue prove: ./build.sh livetest -m bottega (293 verifiche)

Ogni giro delle prove dal vivo aggiunge le sue misure di memoria (le righe «da N a M kB», passate o
fallite) a `~/.cache/psp/memory-checks.log`: data, commit, esito, crescita in kB, memoria di partenza,
titolo, separati da tabulazioni. `PSP_MEMORY_LOG=FILE` lo sposta, `PSP_MEMORY_LOG=` lo spegne.

    examples/scheletro/avvia.sh 8080 --dev    # le sue prove: ./build.sh livetest -m scheletro (10 verifiche)
    examples/starter/run.sh 8080 --dev        # le sue prove: ./build.sh livetest -m starter (5 verifiche)
    tools/new-site.sh ~/siti/agenda           # un sito proprio fuori dal repository: poi ./build.sh e ./run.sh lì dentro

- `toolchain.version` fissa le versioni: Blaise al commit `742b5a52` del 2026-12-30 (259 commit dopo la release v0.17.0; si presenta come v0.18.0-SNAPSHOT),
  PasBuild 1.12.0, il commit della libreria `basedb`. `toolchain.sh` le prepara sotto `~/.cache/psp`
  (`PSP_TOOLS` per un'altra cartella): Blaise viene compilato dai suoi sorgenti a tappe, partendo dal programma
  della stessa release: il commit fissato, poi quello fissato compilato da sé stesso (un minuto in tutto), ogni
  tappa con la libreria di base dei sorgenti che compila (`--rtl-src`). `BLAISE_BRIDGE` (ora il commit fissato prima, `6d6f9b6a`) dice per quali commit passare quando
  quello fissato è più nuovo della release e il suo programma non sa più compilarlo. `basedb`, `migrationsdb`, `authdb`, `logkit`, `validator` e `mailkit` vengono clonate e installate nel deposito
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
- La prova del server (`pspd/src/test/pascal/server.livetests.pas`, 157 verifiche; `./build.sh livetest -m pspd`
  la fa con l'acquisto di prova dell'emporio: 214) avvia `pspd` su `www/` e controlla file statici, divieti,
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
| `psputf8.pas` | i byte che diventano testo: UTF-8 valido e senza il carattere zero, com'è, coi `%XX` o dentro un JSON (il 400 di una richiesta: `tecnico/http.md`); senza dipendenze dal motore |
| `pspproblem.pas` | gli errori in JSON (RFC 9457, `application/problem+json`) e la regola che dice chi parla JSON (`Accept`, poi il tipo del corpo) |
| `pspimageinfo.pas`, `pspgd.pas`, `pspimage.pas` | tipo di un file dalla firma e misure di un'immagine dall'intestazione; collegamento a `libgd` e a TurboJPEG; riduzione e taglio delle immagini caricate |
| `psppassword.pas`, `psptotp.pas` | sopra la libreria `authdb` (https://github.com/francescotinti/authdb: nomi del motore, messaggi in italiano): impronte delle parole d'ordine, token monouso; i codici a tempo del secondo fattore |
| `pspratelimit.pas` | limite ai tentativi per chiave |
| `pspauth.pas` | chi è entrato: `TPspAuth`, la classe che il sito deriva per dire dove stanno gli utenti; accesso con nome e parola, tenuto nella sessione (`OGGETTI.md`, «Chi è entrato»); token personali, valori monouso e secondo fattore stanno nella base attraverso i depositi della libreria `authdb` |
| `pspbean.pas`, `pspbeangen.pas` | oggetti del sito nelle pagine, controller (`TPspController`), intercettori; il generatore del collegamento (programma `tools/pspbeans`), che per i metodi `[Transactional]` (`TransactionalAttribute`) di DAO e servizi scrive la sottoclasse che apre la transazione (`PspTransactionEnter`, `Leave`, `Fail` in `pspdao.pas`, le stesse mosse di `InTransaction`) |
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

## Il resto, file per file

Il resto del riferimento è diviso per argomento nella cartella `tecnico/`:

| File | Che cosa c'è |
|---|---|
| [`tecnico/interprete.md`](tecnico/interprete.md) | l'interprete: che cosa accetta, i limiti, le classi nelle pagine |
| [`tecnico/http.md`](tecnico/http.md) | connessioni, richieste, intestazioni, cache e compressione; quali file e indirizzi si servono |
| [`tecnico/stato-e-lavori.md`](tecnico/stato-e-lavori.md) | `--status-port`, `/ready` e l'arresto, le misure; i lavori in sottofondo e la loro coda |
| [`tecnico/registri.md`](tecnico/registri.md) | i registri: `--log`, `--log-config`, logger, appender, formati |
| [`tecnico/sessioni-e-file.md`](tecnico/sessioni-e-file.md) | sessioni (memoria, base, Redis), token dei moduli, `Application`; i validatori; i file caricati e le immagini |
| [`tecnico/posta.md`](tecnico/posta.md) | la posta in uscita: opzioni, TLS, autenticazione |
| [`tecnico/dati.md`](tecnico/dati.md) | le basi di dati: connessioni, istruzioni tenute da parte, migrazioni, SQLite, PostgreSQL, MySQL e MariaDB |
| [`tecnico/prove.md`](tecnico/prove.md) | le prove dal vivo in Pascal (`testclient`); i server di prova e gli indirizzi per `PSP_TEST_*` |
| [`tecnico/blaise-difetti.md`](tecnico/blaise-difetti.md) | i difetti di Blaise e come sono aggirati |
| [`tecnico/non-verificato.md`](tecnico/non-verificato.md) | che cosa manca, le cose non verificate, le cose da verificare |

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
- Un testo della richiesta (percorso, parametri, campi, JSON, cookie) che non è UTF-8 valido o contiene il carattere zero riceve
  400 e non arriva né alle pagine né alla base (`tecnico/http.md`).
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
