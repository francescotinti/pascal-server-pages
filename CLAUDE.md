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
- `doc/BLAISE.md` — come si scrive per Blaise e come si porta un'unità da Free Pascal: aprilo prima di
  toccare `blaise/`.
- `doc/ESTRAZIONE_DB.md` — i driver delle basi di dati di `blaise/` sono nella libreria `basedb`, un progetto
  PasBuild a sé (repository `francescotinti/basedb`): che cosa sta dove, come si collega, che cosa resta da fare. Aprilo prima di
  toccare `blaise/src/main/pascal/pspdb.pas` o la libreria.
- `doc/PRESTAZIONI.md` — misure dei due siti sui due compilatori (`tests/prestazioni.sh` le rifà).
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
non è nel `build.sh` del motore) · `deploy/` servizio e nginx.

`blaise/` è la seconda versione, nel dialetto di Blaise, con PasBuild (stato in `blaise/README.md`):
- `blaise/build.sh`: attesi 200 test; con `PSP_TEST_PG`, `PSP_TEST_MYSQL`, `PSP_TEST_MYSQL8` prova anche i tre server.
- `blaise/prova.sh` il server dal vivo; `blaise/confronta.sh` le stesse pagine ai due server (`tests/pagine`,
  `tests/pagine-avvio` (quella con `global.psp`), `tests/pagine-pg`, `tests/pagine-mysql`): stesso risultato.
- Classi dichiarate nelle pagine (`type T = class`): solo qui, per scelta dell'utente (2026-12-12). Stato in
  `blaise/README.md`, «Classi nelle pagine»; pagine di prova in `tests/pagine-classi` (le prova `blaise/prova.sh`, non `confronta.sh`).
- Dispatcher dei controller `pspdispatch.pas` (`TPspDispatcher`, sostituibile con `PspSetDispatcher`) e più azioni per
  controller (`PspBeans().AddAction`, metodi `published` letti dal generatore, parametri riempiti dalla richiesta, anche un oggetto intero; errori, 404, 405 e pagine fallite in una classe, `SetErrorHandler`): solo qui, per scelta dell'utente (2026-12-12); descritto in `doc/OGGETTI.md` («Il dispatcher»), si prova nell'officina.
- Interprete `pspscript.pas`, HTTP `psphttp.pas`, dati `pspdb.pas` sopra la libreria `basedb` (driver SQLite,
  PostgreSQL, MySQL; commit fissato in `blaise/toolchain.version`, clonato in `~/.cache/psp/basedb`; per lavorarci
  `BASEDB_SRC=~/IdeaProjects/basedb`; tutta in inglese; suo `build.sh` con `PASBUILD`, `BLAISE` e `BASEDB_TEST_PG`,
  `BASEDB_TEST_MYSQL`, `BASEDB_TEST_MYSQL8`: attesi 26 test). Un messaggio nuovo della libreria che una pagina
  può vedere va in `PspDbText` (`pspdb.pas`), altrimenti esce in inglese.
- Oggetti del sito: `pspbean.pas` più il generatore `tools/pspbeans`. Se cambia `pspbeangen.pas` rifare
  `src/test/pascal/testbeansgen.pas` e `testactionsgen.pas` (le azioni dei controller); se cambiano anche `pspform.pas` o `psptable.pas`, `src/main/pascal/pspstdbeans.pas`
  (i comandi sono nei test).
- `blaise/examples/officina`: la bottega copiata per intero, **solo per Blaise** (codice, viste e radice suoi; `build.sh`,
  `avvia.sh 8094 --dev`, `prova.sh`: attese 191 verifiche). Le sue viste usano le classi nelle pagine (`src/views/before.psp`).
  Non si tiene allineata alla bottega: è il posto dove provare ciò che esiste solo su Blaise.
- Siti: `blaise/examples/negozio`, `scheletro`, `bottega` (ognuno col suo `build.sh`; la bottega intera:
  `BOTTEGA=~/.cache/psp/build/blaise-bottega/bottega examples/bottega/prova.sh`); usano le viste di `examples/`, il
  codice Pascal è riscritto nel dialetto (`blaise/tools/traduci.py` fa la parte ripetitiva).
- `tests/riferimento`: uscita di modulo e tabella della versione FPC, attesa uguale dai test Blaise; un caso nuovo
  delle regole va in `tests/riferimento/bottega_regole.pas` e in `blaise/examples/bottega/src/regole.pas`.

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
- Se cambia `blaise/`, `tests/pagine*`, `tests/riferimento`, `examples/emporio`, `examples/scheletro` o
  `examples/bottega` (con `PSP_TEST_PG`, `PSP_TEST_MYSQL`, `PSP_TEST_MYSQL8` impostate se tocchi i dati):
  `examples/scheletro/build.sh && blaise/examples/scheletro/build.sh && blaise/examples/bottega/build.sh`, poi
  `blaise/build.sh && blaise/prova.sh && blaise/confronta.sh` (`prova.sh` esegue anche l'acquisto di prova
  dell'emporio e la prova dell'officina). Se cambia solo l'officina: il suo `build.sh` e la sua `prova.sh`.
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
- Emporio e bottega (`examples/`) devono girare anche su Free Pascal: chi scarica il repository li deve poter usare.
  Niente classi nelle loro pagine e viste; ciò che esiste solo su Blaise va nell'officina.
- Due versioni allineate (eccezioni, solo su Blaise: le classi nelle pagine e il dispatcher `pspdispatch.pas`): una modifica a un'unità portata si ripete nell'altra (`src/` ↔ `blaise/src/main/pascal`,
  `examples/bottega/src` ↔ `blaise/examples/bottega/src`); una funzione nuova per le pagine va anche in `tests/pagine`.
- In `basedb.mysql.pas` (libreria `basedb`) mai un valore dentro il testo dell'SQL: solo `mysql_stmt_*`.
- `blaise/segnalazione/` (inviata: issue 280 di `graemeg/blaise`): niente altro, nemmeno un commento, senza l'OK esplicito dell'utente; ogni misura citata lì
  va rifatta prima dell'invio.

## Cose che fanno perdere tempo

- `./build.sh` può fallire lasciando il programma vecchio: guarda l'esito prima di provare dal vivo.
- In una vista, un nome uguale a quello di un oggetto del sito dà «Duplicate identifier»; in una classe
  `TPspBean` un parametro `Db` si scontra con il metodo ereditato.
- Per fermare un server di prova: `kill $(pgrep -f '[b]ottega --root=.*--port=8091')`, in un comando a sé
  (se la stessa riga poi riavvia quel server, contiene il testo cercato e muore la shell); `pkill -f` senza
  la parentesi quadra colpisce anche la shell che lo esegue.
- I server lasciati accesi per il browser (emporio 8090, bottega 8091; su Blaise 8092 e 8093, officina 8094; la 8080 è di un altro programma)
  vanno riavviati dopo ogni build: `--dev` ricarica le pagine, non il programma.
- `blaise/prova.sh` ricompila negozio, scheletro, bottega e officina per Blaise: prima fermare i server del
  browser che usano quei programmi (8093, 8094), dopo riavviarli.
- Interprete Blaise (`pspscript.pas`): l'albero compilato (`TPspCode`, `TPspNode`) è condiviso fra le richieste;
  in esecuzione non si scrive mai in un nodo, se serve se ne crea uno nuovo.
- Test degli errori in `script.tests.pas` (`C riga:colonna messaggio`): errore di compilazione = posizione del nome
  incriminato, errore d'esecuzione = inizio dell'istruzione; i nomi escono in minuscolo. Calcolare la colonna dal
  testo prima di compilare: un test fallito mostra solo la prima attesa sbagliata.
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
- Blaise: dialetto, nomi che mancano e cose da non usare sono in `doc/BLAISE.md` (leggilo prima di scrivere).
  Le due che costano di più: stringhe contate da 0 e `Pos` che dà −1;
  niente funzioni che non rilasciano il testo (`ReadFile`, `DoubleToStr`, `GetEnvironmentVariable`).
  Una pagina di confronto sbagliata dà 500 su tutti e due i server: guarda il corpo.
- Prima di confrontare due server controlla che la porta sia libera (`ss -ltn`): un server vecchio rimasto
  acceso risponde al posto di quello nuovo, che non parte, e il confronto dice «uguali».
- Blaise, SQLite, libgd e TurboJPEG (riduzione delle immagini: `gd-devel`, `turbojpeg-devel`; `libgd-dev`, `libturbojpeg0-dev`): per compilare serve il pacchetto di sviluppo; `blaise/build.sh` fallisce se il programma
  chiede `libsqlite3.so`, `libgd.so` o `libturbojpeg.so` senza versione (Blaise non cerca in `/usr/lib64`: `LIBRARY_PATH`).
- Velocità: mai sui server avviati con `--dev` (cambia chi è avanti); `tests/prestazioni.sh` avvia i suoi.
- Un programma che dimostra una perdita stampa la prova che il lavoro è avvenuto (quante fibre finite,
  quante righe lette) e si misura a due lunghezze, tre volte.
- Blaise, perdita di memoria: prima dividere (driver da solo, strato dei dati, server), poi le ipotesi.
  Gli oggetti di Blaise non passano per `malloc`: un tracciatore precaricato vede solo le librerie C.
- Blaise: per aspettare altre fibre `FiberSleep(1)`, non `FiberYield()` né `FiberSleep(0)` (non partono mai);
  ogni fibra creata resta in memoria fino all'arresto (154 byte).
- Blaise è fissato a un commit (`blaise/toolchain.version`): cambiandolo, `blaise/toolchain.sh` rifà il
  compilatore; due versioni del compilatore nella stessa cartella si confondono i file `.o`.
- In locale FPC è 3.2.3, nella CI 3.2.2: una pagina di confronto può passare qui e fallire là
  (MySQL `int unsigned` oltre 2^31 si legge negativo con la 3.2.2).
- Test Blaise dei controller: il registro `PspBeans()` è già chiuso («gli oggetti si registrano prima di avviare il
  server»); i rifiuti di `AddController`/`AddAction` si provano su un `TPspBeanRegistry.Create()` del test.
- Blaise, `QueryString` e `Form` degli oggetti distinguono maiuscole e minuscole nel nome del campo; solo gli
  argomenti delle azioni no (`QueryStringAnyCase`, `FormAnyCase`).
- `confronta.sh` con MySQL 8: `errore-lenta.psp` ogni tanto fallisce («interrotta: 0» contro «1»), su uno qualsiasi dei
  due server: MySQL non interrompe la `sleep` (misurato il 2026-12-13: 1 volta su 25, uguale prima e dopo `basedb`).
  Nella CI: `gh run rerun <id> --failed` e lo si riferisce. Idem se lo scambio della bottega cade a cavallo della
  mezzanotte UTC (date diverse nelle due basi).
- Memoria di un server di prova: `$!` del programma avviato su una riga sua (dopo `comando && server &`
  il `$!` è della shell), non `pgrep` (prende la shell e misura quella); dentro un programma Blaise `/proc/self/status` si legge vuoto: `/usr/bin/time -f %M`.