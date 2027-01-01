# Prove: il cliente di prova e i server delle basi di dati

[English](../en/technical/testing.md) · **Italiano**

Fa parte di [`TECNICO.md`](../TECNICO.md).

## Prove dal vivo in Pascal (modulo `testclient`)

Il modulo `testclient/` (in inglese, senza nulla di questo progetto dentro: `testclient/README.md`) è una
libreria per provare un sito dal vivo: avvia il programma compilato su una porta libera, gli parla in
HTTP come un browser (cookie, moduli col token, file caricati) e dice che cosa si aspettava e che cosa
è arrivato. Le prove sono test di `blaise.testing` in `src/test/pascal` del sito; dentro un metodo,
`Check('titolo')` apre una verifica, e una che fallisce non ferma le altre.

- Lo usano lo scheletro (`examples/scheletro/src/test/pascal`, 10 verifiche), lo starter (5) e l'emporio, che non è un
  modulo: le sue prove stanno con quelle del server (`pspd/src/test/pascal/emporio.livetests.pas`, 57
  verifiche; `./build.sh livetest -m pspd`). La bottega ha tutte le sue (`examples/bottega/src/test/pascal/bottega.livetests.pas`, 293 verifiche:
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

### La bottega sui tre server

Con una delle tre variabili impostata, il `TestRunner` della bottega ha una prova in più
(`examples/bottega/src/test/pascal/bottega.servertests.pas`, classe `TBottegaServersLiveTests`, un metodo per
server: `Postgres`, `MariaDb`, `Mysql8`): lo stesso giro del sito, 130 passi, fatto prima su SQLite e poi sul
server, e ogni risposta confrontata con quella di SQLite (tolti porta, token, identificativi e momenti). Non ci
sono attese registrate; ogni passo dice anche l'esito atteso. Il giro: negozio, carrello e due ordini con le
loro lettere, ingresso col secondo fattore, ordini e riepilogo, prodotti, categorie, utenti e parola
dimenticata, API, registro, tre scritture rifiutate a metà, un riavvio sulla stessa base. La fa
`./build.sh livetest` (o `-m bottega`); da sola, con quante variabili si vuole:

    tools/livetest.sh examples/bottega/target/TestRunner 0+130 --suite TBottegaServersLiveTests

`N+M` è il conto preteso: N verifiche sempre, M in più per ogni server dato (`pasbuild-plugins.properties`).

- **La base**: della variabile si usano macchina, utente e parola, non la base. La prova ne crea una sua,
  `bottega_livetest`, e la cancella alla fine; se un giro interrotto l'ha lasciata, la cancella all'inizio. Due giri
  insieme sullo stesso server si disturbano.
- **Il permesso**: su PostgreSQL l'utente deve poter creare basi (`alter role UTENTE createdb`); su MySQL e MariaDB
  serve, una volta per server, da amministratore:

      grant all on `bottega\_%`.* to `psp`@`%`;

  (la parte dopo la chiocciola è quella di `select current_user()`: `localhost` sul MariaDB di questa macchina).
  Se manca, la prova fallisce e scrive il comando. La CI lo dà prima delle prove dal vivo.
- **PostgreSQL**: la base nasce da `template0` con `locale 'C.UTF-8'`, perché i testi si ordinino per byte come su
  SQLite. Con una lingua (`it_IT.UTF-8`) cambia l'ordine degli elenchi per nome, e la prova lo dice.
- **Il secondo fattore**: la prova legge il segreto dalla pagina `/admin/attiva` e calcola il codice con `psptotp`;
  non serve `python3`.
- **Le scritture rifiutate**: un vincolo `check` aggiunto dalla prova (un trigger su SQLite): su MySQL, col registro
  binario acceso, un trigger lo crea solo un amministratore.

Server, download e dati di prova stanno sotto `~/.cache/psp`. Prima di una prova la porta dev'essere libera
(`ss -ltn`): un server vecchio rimasto acceso risponde al posto di quello nuovo, che non parte.
