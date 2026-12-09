# Pascal Server Pages

HTML con blocchi di Pascal (`<% … %>`) eseguiti sul server da un programma Free Pascal tramite Pascal
Script: le pagine `.psp` funzionano come le ASP. Repository pubblico, ramo `main`, licenza MIT.
Risposte, documentazione, commenti nel codice e messaggi di commit sono in italiano.

Attività aperte: @doc/NEXT_SESSION.md

## Documentazione: leggi solo ciò che serve al compito

- `doc/pascalscript.md` — riferimento tecnico: opzioni dei server, formato delle pagine, oggetti, limiti
  dell'interprete, difetti di fcl-web e SQLdb aggirati, cose non verificate, server di prova. **Aprilo
  prima di toccare `src/`.**
- `doc/MANUALE.md` — guida per chi scrive pagine.
- `doc/OGGETTI.md` — classi Pascal rese disponibili alle pagine (`pspbean`): aprilo prima di toccare
  `src/pspbean.pas` o di aggiungere un oggetto.
- `doc/ROADMAP.md` — piano e priorità.
- `doc/FONTI.md` — collegamenti e sorgenti da consultare (interprete, fcl-web, SQLdb), con la loro utilità.
- `doc/HISTORY.md` — cronologia, misure, motivi delle scelte: solo se serve sapere perché o quando.

A ogni iterazione di lavoro aggiorna: `HISTORY.md` (voce nuova in cima: è lì che va il racconto),
`NEXT_SESSION.md` (solo ciò che resta da fare), `ROADMAP.md` (voci completate o cambiate),
`pascalscript.md` (solo lo stato attuale, senza storia), `MANUALE.md` (se cambia ciò che vede chi scrive
pagine). Una fonte nuova va in `FONTI.md`, non in `HISTORY.md`.

## Sorgenti

`src/psptranslate.pas` pagina → script · `pspengine.pas` compilazione, cache, oggetti delle pagine, sessioni ·
`pspdb.pas` dati (SQLite, PostgreSQL, MySQL) · `pspweb.pas` richiesta HTTP sopra fcl-web · `psppaths.pas`
percorso → file · `pspmail.pas` posta in uscita · `pspmultipart.pas` parti di un modulo con file (rilette dal corpo: fcl-web le dà al contrario) · `pspserve.pas` opzioni, arresto · `pspmemlimit.pas` tetto di
memoria · `pspbean.pas` oggetti del sito, controller e intercettori (`TPspController`) · `pspform.pas`,
`psptable.pas`, `pspdao.pas`, `pspjson.pas` modulo, tabella, base dei DAO, JSON per i controller ·
`psppassword.pas` impronte delle parole d'ordine · `pspratelimit.pas` limite ai tentativi · `pspimage.pas` foto caricate (tipo, misure, riduzione; WebP da
`src/fpc-webp/`, copia di FPC 3.3.1: non modificarla) · `pspdmain.pas` e `pspfcgimain.pas`
corpo dei due server (`PspRunHttpServer`, `PspRunFcgiServer`) · `pspd.pas` server HTTP · `pspfcgi.pas` FastCGI
· `tests/psptests.pas` (fpcunit) · `www/` esempi · `examples/negozio/` server con oggetti propri ·
`examples/emporio/` sito completo di sole pagine («Model 1») (`prova.sh`: acquisto di prova, da rieseguire se
cambia il motore) · `examples/bottega/` lo stesso sito con controller compilati e viste («Model 2»: `src/models/`,
`src/dao/` (SQL solo lì), `src/controllers/` (con `admin/`, l'area riservata), `src/views/`, una classe per
file; sua `prova.sh`) · `examples/scheletro/` punto di partenza per un sito nuovo (suoi `build.sh`, `prova.sh`:
non è nel `build.sh` del motore) · `blaise/` la seconda versione, nel dialetto di Blaise, con PasBuild
(`blaise/build.sh`: attesi 186 test; con `PSP_TEST_PG`, `PSP_TEST_MYSQL`, `PSP_TEST_MYSQL8` prova anche PostgreSQL, MariaDB e MySQL, come `blaise/confronta.sh` con `tests/pagine-pg` e `tests/pagine-mysql`; `blaise/prova.sh`; `blaise/confronta.sh` chiede `tests/pagine` e
`tests/pagine-avvio` (quella con `global.psp`) ai due server e vuole lo stesso risultato; interprete in `pspscript.pas`, HTTP in `psphttp.pas`; oggetti del sito: `pspbean.pas` più il generatore `tools/pspbeans` (`blaise/examples/negozio/build.sh`; se cambia `pspbeangen.pas` rifare `src/test/pascal/testbeansgen.pas` e, anche se cambiano `pspform.pas` o `psptable.pas`, `src/main/pascal/pspstdbeans.pas`: i comandi sono nei test; controller e viste: `blaise/examples/scheletro/build.sh` e `blaise/examples/bottega/build.sh` (la bottega intera: `BOTTEGA=~/.cache/psp/build/blaise-bottega/bottega examples/bottega/prova.sh`), codice del sito riscritto nel dialetto (`blaise/tools/traduci.py` fa la parte ripetitiva), viste di `examples/`; una modifica a `examples/bottega/src` va ripetuta in `blaise/examples/bottega/src`, e un caso nuovo delle regole in `tests/riferimento/bottega_regole.pas` e `blaise/examples/bottega/src/regole.pas`; `tests/riferimento`: uscita di modulo e tabella della versione FPC, attesa uguale dai test Blaise); stato in `blaise/README.md`) · `deploy/` servizio e nginx.

## Comandi

    ./build.sh                                              # --fetch la prima volta
    ~/.cache/psp/build/main/psptests --all --format=plain   # attesi 105 test verdi, dalla radice (usa tests/immagini)
    ~/.cache/psp/build/main/psptests --suite=TEngineTest.DbServers --format=plain   # un test solo
    ~/.cache/psp/build/main/pspd --root=www --port=8080 --dev
    examples/emporio/avvia.sh 8090 --dev                    # Model 1; la bottega: examples/bottega/avvia.sh 8091 --dev

## Prima di ogni commit

- Build e test, poi lo stesso sul secondo interprete:
  `PASCALSCRIPT_SRC=/usr/lib64/lazarus/components/PascalScript/Source PSP_BUILD=~/.cache/psp/build/main-laz ./build.sh`
- Se tocchi `src/pspdb.pas`: server di prova avviati e `PSP_TEST_PG`, `PSP_TEST_MYSQL`, `PSP_TEST_MYSQL8`
  impostate (comandi in `doc/pascalscript.md`); senza, `DbServers` passa senza provare nulla.
- Perdite di memoria: `PSP_HEAPTRC=1 PSP_BUILD=~/.cache/psp/build/heaptrc ./build.sh`, poi avvia `pspd` con
  `HEAPTRC="log=FILE"`, fai qualche richiesta, fermalo: in FILE attesi «0 unfreed memory blocks» (su stderr
  il rapporto non esce più).
- Se cambia `blaise/` (con `PSP_TEST_PG`, `PSP_TEST_MYSQL`, `PSP_TEST_MYSQL8` impostate se tocchi i dati), `tests/pagine*`, `tests/riferimento`, `examples/emporio`, `examples/scheletro` o `examples/bottega`: `examples/scheletro/build.sh && blaise/examples/scheletro/build.sh && blaise/examples/bottega/build.sh`, poi `blaise/build.sh && blaise/prova.sh && blaise/confronta.sh`
  (`prova.sh` esegue anche l'acquisto di prova dell'emporio sul server Blaise).
- Se cambia il motore: `examples/emporio/prova.sh` e `examples/bottega/prova.sh`, anche sul secondo
  interprete (`PSPD=~/.cache/psp/build/main-laz/pspd`, `BOTTEGA=~/.cache/psp/build/main-laz/bottega`);
  attesa l'ultima riga «TUTTO OK». Anche `examples/scheletro/build.sh && examples/scheletro/prova.sh`.
- Ogni funzione nuova esposta alle pagine ha il suo test.
- Dopo `git push`: `gh run watch` sull'ultima esecuzione (lì FPC è 3.2.2, con altri server e librerie).

## Regole che non si rompono

- Nomi che si spiegano da soli per variabili, parametri e funzioni: niente abbreviazioni di una o due
  lettere (`H`, `C`, `I`, `P`), nemmeno per gli indici dei cicli. Fatto in `examples/bottega` ed
  `examples/emporio`; `src/` e i test si adeguano quando li si tocca.
- Lo script non vede file, processi o rete: le funzioni dell'ospite si registrano una per una.
- `cmem` prima unità dei programmi e `mallopt` in `pspserve`: non toglierli.
- Funzioni dell'ospite: reali `Double` (mai `Extended`), nomi diversi dalle predefinite dell'interprete,
  `RegisterPropertyHelper` subito dopo la `Add2` della sua classe.
- SQL: valori solo come parametri; con MySQL mai un parametro `ftWideString` (iniezione).
- Un file o una cartella il cui nome comincia con `_` o `.` non si serve mai; le viste dei controller stanno
  fuori dalla radice (`--views`).
- Corpo delle risposte con `SetBody` (`pspweb.pas`), mai `Response.Content`.

## Cose che fanno perdere tempo

- `./build.sh` può fallire lasciando il programma vecchio: guarda l'esito prima di provare dal vivo.
- In una vista, un nome uguale a quello di un oggetto del sito dà «Duplicate identifier»; in una classe
  `TPspBean` un parametro `Db` si scontra con il metodo ereditato.
- Per fermare un server di prova: `kill $(pgrep -f '[b]ottega --root=.*--port=8091')`, in un comando a sé
  (se la stessa riga poi riavvia quel server, contiene il testo cercato e muore la shell); `pkill -f` senza
  la parentesi quadra colpisce anche la shell che lo esegue.
- I server lasciati accesi per il browser (emporio 8090, bottega 8091; la 8080 è di un altro programma)
  vanno riavviati dopo ogni build: `--dev` ricarica le pagine, non il programma.
- Per contare elementi nell'HTML di una pagina: `grep -o … | wc -l`, non `grep -c` (conta le righe).
- `DB.FieldName(N)` conta da 1. Una funzione dell'ospite legata al contesto si registra come metodo
  (`@TRunContext.Nome`), non come funzione libera con `Self`: altrimenti Access violation a fine pagina.
- Una procedura inserita subito dopo un `type` spezza il blocco delle dichiarazioni («BEGIN expected»).
- Server, download e dati di prova sotto `~/.cache/psp`, mai in `/tmp` (file di altri progetti: non toccarli).
- Un pacchetto che manca si scompatta senza root: `dnf download X` e `rpm2cpio X.rpm | cpio -idm`.
- In `ab`, «Failed requests» su pagine di lunghezza variabile non sono errori: conta «Non-2xx responses».
- Un'istruzione SQL con un apice è rifiutata dal motore anche se l'apice è un testo fisso (`|| '/' ||`):
  passalo come parametro.
- Un difetto nuovo di fcl-web, SQLdb o Pascal Script va scritto in `doc/pascalscript.md` e nel codice.
- Blaise: stringhe di byte da 0 (`S[0]` è un numero, `Pos` dà −1), parentesi obbligatorie nelle chiamate
  senza argomenti, niente `IntToHex`/`StringOfChar`/`Now`/`FloatToStr`/`Double` (`Float64`), niente enumerazioni con nomi `vt…` (già costanti di sistema: nascoste senza errore), in un commento `{…}` niente graffe (`{id}` lo chiude), `Format('%.2d')` ignora la precisione senza errore (zeri a mano), `StrToIntDef` ha regole diverse da FPC, un riferimento a classe non può essere `nil`, una proprietà ereditata da un'altra unità si usa come funzione (`Db()`); una modifica al motore FPC che tocca
  un'unità portata va ripetuta in `blaise/src/main/pascal`; una funzione nuova per le pagine va anche in
  `tests/pagine` (una pagina di confronto sbagliata dà 500 su tutti e due: guarda il corpo). Niente tempi
  massimi di `Net.Tcp` né `TTcpServer` (fanno cadere il programma sotto carico: `blaise/README.md`); niente
  `ReadFile`, `DoubleToStr` né `GetEnvironmentVariable` fuori dall'avvio (non rilasciano il testo: `PspReadFile`, `PspFloatText`, `PspEnvironment`), niente fibra nuova
  per richiesta (170 byte persi l'una), niente `TFiberMutex`/`TFiberWaitGroup` (`psplock.pas`), niente `@Testo[i]` su un parametro (rovina la memoria:
  `Pointer(Testo)`), niente `case Funzione(...) of` su un testo né `ListDirectory` (perdono memoria), niente `@Result` né `@Parametro` (il compilatore si ferma: una variabile locale); in `pspmysql.pas` mai un valore dentro il testo dell'SQL (solo `mysql_stmt_*`).
- Prima di confrontare due server controlla che la porta sia libera (`ss -ltn`): un server vecchio rimasto
  acceso risponde al posto di quello nuovo, che non parte, e il confronto dice «uguali».
- Blaise, SQLite, libgd e TurboJPEG (riduzione delle immagini: `gd-devel`, `turbojpeg-devel`; `libgd-dev`, `libturbojpeg0-dev`): per compilare serve il pacchetto di sviluppo; `blaise/build.sh` fallisce se il programma
  chiede `libsqlite3.so`, `libgd.so` o `libturbojpeg.so` senza versione (Blaise non cerca in `/usr/lib64`: `LIBRARY_PATH`).
- Memoria di un server di prova: `$!` del programma avviato su una riga sua (dopo `comando && server &`
  il `$!` è della shell), non `pgrep` (prende la shell e misura quella); dentro un programma Blaise `/proc/self/status` si legge vuoto: `/usr/bin/time -f %M`.
