# Cronologia

Gli aggiornamenti eseguiti, dal più recente. Lo stato attuale è in `TECNICO.md`.

## 2026-12-28 — La cartella dei documenti divisa per argomento

- **Perché** (utente): `TECNICO.md`, `OGGETTI.md`, le loro traduzioni e `HISTORY.md` erano diventati troppo
  grandi. Piano approvato in quattro tappe (D1–D4), con le scelte: `TECNICO.md` e `OGGETTI.md` restano
  come indici (le menzioni nel codice continuano a valere) e il testo va in una cartella per argomento;
  nomi italiani in `doc/`, inglesi in `doc/en/`, uno a uno; `HISTORY.md` tiene il periodo in corso;
  `MANUALE.md` resta intero; le scelte aperte escono da `NEXT_SESSION.md`.
- **Come**: il testo si sposta senza riscriverlo (cambia solo il livello dei titoli). Uno script controlla
  che ogni riga del file di prima stia in uno e un solo file di dopo, nelle due lingue, e che ogni
  collegamento relativo porti a un file che c'è.
- **D1, `OGGETTI.md`** (1 987 righe): resta l'indice (232 righe: la classe, il generatore, i tipi, il
  programma) e otto file in `doc/oggetti/`: `programma.md`, `controller.md`, `moduli-e-tabelle.md`,
  `dao.md`, `dao-mappatura-e-query.md`, `file-del-sito.md`, `autenticazione.md`, `bottega.md`; lo stesso
  in `doc/en/objects/`. Il DAO generico (567 righe) è in due file.
- **D2, `TECNICO.md`** (1 844 righe): resta l'indice (299 righe: struttura e comandi, unità del motore,
  opzioni del server, formato delle pagine, oggetti, sicurezza) e dieci file in `doc/tecnico/`:
  `interprete.md`, `http.md`, `stato-e-lavori.md`, `registri.md`, `sessioni-e-file.md`, `posta.md`,
  `dati.md`, `prove.md`, `blaise-difetti.md`, `non-verificato.md`; lo stesso in `doc/en/technical/`. I
  conti delle verifiche e le opzioni restano nell'indice.

## 2026-12-28 — Le fibre di Blaise: dove va il tempo, e una correzione provata su una copia

- **Richiesta** (utente): prima di decidere su G1–G6, vedere se le fibre si possono correggere perché il
  Pascal vada più forte; se sì, aggiornare la bozza per l'autore di Blaise con i numeri del confronto.
- **Che cosa ho trovato** leggendo `async.io.pas`, `async.fibers.pas`, `async.reactor.epoll.pas` (commit
  `6d6f9b6a`): ogni attesa di un socket fa due `epoll_ctl` (ADD e DEL); un solo thread per volta aspetta
  nel reattore; ogni fibra pronta passa dalla coda globale (un lucchetto), sveglia sempre il thread 0
  (`futex`, che dorma o no) e scrive nell'`eventfd`, che fa tornare a vuoto la prossima `epoll_wait`;
  `GTaskMtx` preso due volte a giro; un thread senza lavoro guarda due volte la coda di tutti gli altri.
- **Correzioni**, su una copia delle unità (`~/.cache/psp/g0/patch`; gli strumenti di lavoro non sono
  toccati): 1 si sveglia un thread che dorme davvero; 2 un reattore per thread, e la prima fibra pronta
  resta sul thread che l'ha trovata; 3 una `epoll_ctl` per attesa (il descrittore resta registrato,
  `EPOLLONESHOT`); 4 nessun lucchetto a ogni giro; 5 due sole code guardate a giro da chi non ha lavoro.
- **Misura** (prototipo `pgproto`, giri di tre letture al secondo, mediana di tre; fibre, thread |
  `libpq` | Pascal che blocca | Pascal sulle fibre oggi | corrette):

  | fibre, thread | `libpq` | Pascal che blocca | fibre oggi | fibre corrette |
  |---|---|---|---|---|
  | 8, 24 | 46 110 | 46 852 | 25 417 | 42 667 |
  | 24, 24 | 79 602 | 82 616 | 37 008 | 72 617 |
  | 96, 24 | 82 333 | 83 045 | 52 117 | 78 303 |
  | 24, 4 | 26 505 | 27 242 | 28 219 | 67 701 |
  | 96, 4 | 26 403 | 26 172 | 30 113 | 67 133 |
  | 24, 1 | 7 638 | 7 903 | 27 149 | 30 534 |

  Con le istruzioni preparate (blocca | oggi | corrette): 8/24 90 652, 34 006, 76 923; 24/24 151 899,
  41 703, 119 701; 96/24 145 455, 56 206, 104 121; 24/4 51 064, 32 922, 83 333; 96/4 48 290, 35 582,
  74 766; 24/1 14 423, 29 091, 35 714. A tappe, 24 fibre su 24 thread: 37 000 oggi, 54 800 con la sola 1,
  62 500 con 1–3, 72 600 con tutte.
- **Esito**: con 4 thread le fibre corrette vanno 2,4 volte il socket che blocca; con 24 thread si
  avvicinano (88–94%, 72–85% con le istruzioni preparate) ma non lo superano: restano una `epoll_ctl` e
  una `epoll_wait` per ogni `recv`.
- **Il nostro server** gira sullo stesso scheduler: `pspd` ricompilato contro la copia
  (`~/.cache/psp/g0/pspd-fib`), richieste al secondo con `ab -k`, oggi → corretto, a 8, 24 e 96
  connessioni. File statico, 24 thread: 59 613 → 96 385, 79 903 → 129 659, 103 466 → 126 480; pagina
  `index.psp`: 35 240 → 46 239, 48 745 → 68 525, 78 531 → 77 009. Con `--threads=4`: file 35 522 →
  92 515, 44 511 → 93 019, 59 090 → 93 423; pagina 30 247 → 45 216, 35 318 → 44 852, 39 401 → 43 838.
  La pagina con tre letture su PostgreSQL (`libpq`, che blocca) non cambia: 24 thread 27 989 → 28 253 a
  24 connessioni; 4 thread 14 342 → 15 077.
- **Verifiche**: i test di Blaise per quelle unità (87, otto unità di prova) passano contro la copia,
  cinque giri su cinque; al primo giro ne falliva uno (`TestModify_ToWritable`: una mia svista in
  `Modify`, corretta). Le 210 verifiche dal vivo del server passano col `pspd` ricompilato (poi ho
  rimesso il programma di prima, e tolto da `memory-checks.log` le otto righe di quel giro: non erano
  del programma del progetto).
- **Non fatto**: il reattore di kqueue; la tabella dei descrittori (8 MB di indirizzi per reattore, tetto a
  1 048 576); l'equità fra le fibre; i timer; una prova di ore. È una proposta, non una patch pronta (nota
  del side agent): finché Blaise non cambia, nel repository non entra nulla.
- **Bozza per l'autore** (`~/.cache/psp/segnalazione-scala/BOZZA.md`): aggiunto il punto 3 con le tabelle,
  il percorso trovato, le cinque correzioni, ciò che è provato e ciò che no; allegati in `fibre/` il
  prototipo e la differenza (`fibers-proposal.diff`). Non inviata.

## 2026-12-28 — Cliente PostgreSQL in puro Pascal: la prova delle fibre, prima di G1

- **Perché prima** (nota del side agent): con S5 fatta, il cliente in Pascal può dare velocità solo
  se non tiene fermo un thread mentre aspetta la base. Era G5: l'ho anticipata col prototipo
  (`~/.cache/psp/g0/pgproto.pas`, modo `conc`), prima di scrivere la libreria.
- **Prova**: N fibre nello scheduler a più thread di Blaise (`RunSchedulerMC`, quello del server),
  ognuna con la sua connessione e i suoi giri di tre letture; il filo è un socket che blocca (la
  fibra tiene fermo il thread, come oggi con `libpq`) oppure le primitive delle fibre
  (`FiberRecvT`, `FiberSendT`: la fibra si ferma e il thread serve le altre). Giri al secondo,
  mediana di tre, somme controllate:

  | fibre, thread | `libpq` | Pascal che blocca | Pascal sulle fibre | blocca, preparate | fibre, preparate |
  |---|---|---|---|---|---|
  | 8, 24 | 45 134 | 46 852 | 25 580 | 91 691 | 33 898 |
  | 24, 24 | 81 494 | 82 759 | 36 117 | 151 899 | 43 282 |
  | 96, 24 | 84 211 | 85 409 | 52 922 | 142 433 | 58 968 |
  | 24, 4 | 26 446 | 27 042 | 29 179 | 51 502 | 33 520 |
  | 96, 4 | 25 668 | 26 087 | 30 284 | 48 338 | 35 372 |

- **Esito**: coi 24 thread di questa macchina le fibre vanno la metà del socket che blocca, e con
  le istruzioni preparate un terzo; consumano anche più CPU (2,5 s contro 1,7 s). Con 4 thread
  vincono del 10–15% senza istruzioni preparate e perdono del 30% con. Con un thread solo e 24
  connessioni vincono di molto (27 027 contro 7 571): un thread che ne serve tante è il loro caso.
  Una fibra sola su un thread: 6 906 contro 7 582.
- **Lettura**: il costo è nel fermare e riprendere una fibra fra più thread, non nel protocollo
  (`libpq` e Pascal che blocca sono pari in ogni riga). È lo stesso segno della prova del
  2026-12-18 coi pezzi del server di Blaise (15–25% più piano).
- **Non misurato**: dentro `pspd` vero; una base in rete, dove l'attesa è più lunga e fermare un
  thread costa di più.

## 2026-12-28 — Istruzioni preparate tenute da parte, tappa S5: PostgreSQL

- **Perché adesso**: G0 ha mostrato che su PostgreSQL il guadagno sta qui e non nel cliente; l'utente
  ha chiesto di farla subito con `libpq` e di portare avanti in parallelo il cliente in Pascal, per
  rifare poi le stesse misure.
- **Libreria `basedb`** (commit `e0223a4`, 32 test): `TPgStatement.Reset`. La prima volta
  un'istruzione parte intera, come prima; quando la connessione la riprende dalla cache, la prepara
  sul server con un nome suo (`PQprepare`) e da lì la lega ed esegue (`PQexecPrepared`). Così
  un'istruzione usata una volta non costa un giro di rete in più. Firme delle funzioni rilette sulla
  documentazione di libpq (versione 19, 2026-12-28).
- **Tipi dei parametri**: PostgreSQL li fissa quando prepara. Il driver ricorda con quali tipi ha
  preparato e, se un uso ne porta altri (un numero, poi un nullo), rilascia e riprepara.
- **Tabella cambiata**: provato che serve. Dopo un `alter table` una `select *` preparata risponde
  «cached plan must not change result type» (stato 0A000): il driver riprepara una volta. Dentro una
  transazione l'errore l'ha già annullata, e lo si vede.
- **Rilascio**: un'istruzione che esce dalla cache è tolta anche dal server (`DEALLOCATE` col nome
  nostro, un numero: nessun valore nel testo); il test conta le righe di `pg_prepared_statements`.
- **Da ricordare**: una connessione su cui un'istruzione fallisce non tiene più nulla (era già
  così: quella connessione non torna nel deposito).
- **Misura** (`pspd`, pagina con tre letture, spenta → accesa, richieste al secondo con 1, 8 e 24
  connessioni, mediana di tre): 3 061 → 4 258 (+39%), 15 692 → 19 763 (+26%), 23 868 → 28 056
  (+18%). In chiaro (`PGSSLMODE=disable`): 3 421 → 4 735, 17 255 → 21 746, 27 066 → 30 906. Sono i
  numeri da rifare quando il cliente in Pascal sarà sotto `basedb`.
- **Verifiche**: libreria 32 test coi tre server; 306 test del motore, prove dal vivo 210, 10 e
  276, 234 risposte registrate, senza `BASEDB_SRC`.

## 2026-12-28 — Cliente PostgreSQL in puro Pascal, tappa G0: misura e prototipo

- **Il piano** (approvata la sola G0, con uscita: fermarsi se il prototipo è oltre il 10% più lento di
  `libpq`): un cliente del protocollo di PostgreSQL scritto in Pascal, in una libreria nuova, accanto
  al driver di oggi. Nessun codice nel repository: il prototipo è in `~/.cache/psp/g0/pgproto.pas`.
- **Prototipo**: avvio senza parola d'ordine, poi le tre letture di una pagina di prova col
  protocollo esteso (Parse, Bind, Describe, Execute, Sync in un invio, come `PQexecParams`), su tre
  fili: socket che blocca, `TTcpConn` di Blaise, le primitive delle fibre (`FiberRecvT`,
  `FiberSendT`) col nostro buffer. Formati dei messaggi riletti sulla documentazione di PostgreSQL
  (pagine della versione 19, lette il 2026-12-28). Stesse risposte di `libpq` in tutti i modi.
- **Misura** (un programma, una connessione, 20 000 giri di tre letture, mediana di cinque, in
  millisecondi; server sulla stessa macchina): `libpq` chiamata direttamente, in chiaro 2 520;
  Pascal su socket che blocca 2 510; Pascal sulle primitive delle fibre 2 557 (fuori da uno
  scheduler: aspetta con `poll`); Pascal su `TTcpConn` 2 614. **Alla pari è un pareggio**: il
  tempo è quasi tutto del server. CPU del cliente: 0,14 s `libpq`, 0,21 s Pascal.
- **Due confronti sbagliati corretti per strada**. Il primo numero dava il Pascal avanti del 30%:
  `libpq` senza `sslmode` sceglie da sé «prefer» e col server di prova cifra in TLS (3 409 ms
  passando da `basedb`, 3 085 diretta), mentre il prototipo parlava in chiaro. E il modo `libpq`
  passava da `basedb`, il prototipo no (nota del side agent): lo strato di `basedb` vale 250 ms su
  2 774, il 9%, e un driver nuovo lo pagherà uguale.
- **Dove sta il guadagno**: le istruzioni tenute preparate sul server (Parse una volta sola): 1 312
  ms contro 2 510, quasi il doppio dei giri. È ciò che oggi su PostgreSQL manca. Con `libpq` si
  avrebbe lo stesso con `PQprepare` e `PQexecPrepared`, senza scrivere un cliente: non misurato.
- **Profilo con PDR** della pagina con tre letture su PostgreSQL (`pspd` con `--debug-opdf`, 79
  campioni utili su 120): il 63% del tempo della pagina è dentro `PQexecParams`, cioè quasi tutto
  attesa del server; interprete e strati nostri il resto.
- **Non misurato**: le fibre dentro lo scheduler del server con molte connessioni (è G5); il TLS
  scritto in Blaise; l'accesso con parola d'ordine.

## 2026-12-28 — Istruzioni preparate tenute da parte, tappa S4: MySQL e MariaDB

- **Libreria `basedb`** (commit `ee3caf6`, 31 test): `TMyStatement.Reset` lascia l'istruzione
  preparata sul server e libera righe, caselle e valori legati; l'uso dopo lega ed esegue senza
  `mysql_stmt_prepare`. Sempre e solo `mysql_stmt_*`: nessun valore nel testo.
- **Tabella cambiata fra due usi** (il rischio detto nel piano): provato. Dopo un `alter table` una
  `select *` tenuta da parte è rifiutata dalla libreria cliente con l'errore 2057 (il risultato ha
  altre colonne), su MariaDB e su MySQL 8; il server può anche chiedere di riprepararla (1615). In
  tutti e due i casi il driver la riprepara da sé, una volta. Il 2057 arriva solo per un'istruzione
  che legge righe, quindi rieseguirla non scrive due volte.
- **Una sorpresa**: `mysql_stmt_free_result` letto come esito dava «fallito» anche quando andava
  bene (l'esito è un byte); come nel resto del driver, non lo si guarda.
- **Misura** (`pspd`, pagina con tre letture, lo stesso programma con `--statement-cache=0` e
  senza, richieste al secondo con 1, 8 e 24 connessioni, un giro, mediana di tre): MariaDB 2 715 →
  3 934 (+45%), 13 962 → 18 226 (+31%), 24 941 → 31 291 (+25%); MySQL 8 2 441 → 3 698 (+52%),
  13 271 → 17 600 (+33%), 23 098 → 30 408 (+32%). Molto più che su SQLite: qui preparare era un giro
  di rete.
- **Il tetto del server** (`max_prepared_stmt_count`, 16 382): un programma tiene 64 istruzioni
  per connessione aperta, quindi qualche centinaio; scritto in `TECNICO.md` che cosa fare con molti
  programmi sullo stesso server. Non provato: arrivare davvero al tetto.
- **Verifiche**: libreria 31 test coi tre server; 306 test del motore, prove dal vivo 210, 10 e 276,
  234 risposte registrate, senza `BASEDB_SRC`. **Il piano S0–S4 è finito.**

## 2026-12-28 — Istruzioni preparate tenute da parte, tappa S3: nuovo profilo con PDR

- **Come**: la bottega di `e3f83f3` compilata con `--debug-opdf` (868 secondi), 150 campioni per
  pagina sotto `ab -c 1`; utili 75 (home) e 91 (prodotto): le percentuali valgono a cinque punti.
- **Preparare è sparito**: 0 campioni su 75 e 0 su 91 (era il 13–15%); nessuno nemmeno
  nell'aprire la connessione.
- **Che cosa resta, prodotto**: il controller 44% (`Trova` 26%), la vista 21%, i passi di SQLite
  14%, `_ClassRelease` 13%, il controllo della data dei file (`GetFileKind`) 11%, la descrizione
  delle colonne (`DescribeColumns`) 9%, i nomi dei parametri cercati nel testo 8%. **Home**: il
  controller 63% (`PiuVenduti` 35%, `Offerte` 13%, `Arrivi` 11%), `_ClassRelease` 12%,
  `DB.Param` 11%, i nomi dei parametri 7%.
- **I nomi dei parametri**: `DB.Param` li cercava nel testo dell'istruzione a ogni parametro, e poi
  non usava il risultato, perché lo chiede all'istruzione preparata. Ora li cerca solo se
  l'istruzione non si è lasciata preparare. Più semplice di quanto diceva il piano (tenerli con
  l'istruzione messa da parte): la libreria non cambia.
- **Misura** (un giro, come in S2, S2 → S3): home 376 → 399 e 3 445 → 3 577; categoria 1 042 → 1 061
  e 8 867 → 8 924; prodotto 1 277 → 1 314 e 12 002 → 12 432. Il rumore fra due giri dello stesso
  programma con 24 connessioni è stato del 3%.
- **Non fatto**: la descrizione delle colonne tenuta da parte. Vale il 9% sul prodotto e il 3% sulla
  home (dentro il margine), e per una colonna senza tipo dichiarato dipende dal valore della prima
  riga: tenerla da parte cambierebbe quel comportamento.
- **Verifiche**: 306 test, prove dal vivo 210, 10 e 276, 234 risposte registrate.

## 2026-12-28 — Istruzioni preparate tenute da parte, tappa S2: accese nel motore e misurate

- **Motore**: ogni connessione tiene preparate le ultime 64 istruzioni chiuse
  (`TPspDbRegistry.StatementCache`; opzione nuova `--statement-cache=N`, da 0, nessuna, a 4 096).
  Test nuovo (`StatementsKeptBetweenPages`: la pagina dopo ritrova l'istruzione, senza il valore
  legato prima; con 0 non si tiene nulla): 306 test.
- **Misura** (bottega senza `--dev`, base in `/dev/shm`, `ab -k`, mediana di tre, richieste al
  secondo con una connessione e con 24; programmi in `~/.cache/psp/misure-s2`). Tre programmi: prima
  del piano (`a8a2b1f`, un giro solo), con le connessioni tenute (S0, due giri), con le istruzioni
  tenute (S2, due giri):

  | Pagina | 1 connessione | 24 connessioni |
  |---|---|---|
  | home | 341 → 360 → 378 (+11%) | 3 380 → 3 496 → 3 519 (+4%) |
  | categoria | 863 → 1 002 → 1 054 (+22%) | 8 479 → 9 149 → 9 248 (+9%) |
  | prodotto | 1 015 → 1 188 → 1 295 (+28%) | 10 952 → 12 147 → 12 686 (+16%) |

  Il grosso viene da S0, non dalla cache: una connessione SQLite nuova rilegge lo schema alla prima
  istruzione, e nel profilo quel tempo stava sotto «preparare». La cache da sola aggiunge dal 5 al 9%
  con una connessione e dall'1 al 4% con 24: sopra la soglia del 3% detta nel piano con una
  connessione e sul prodotto, sotto su home e categoria con 24. Resta accesa.
- **Pagina con SQL scritto** (`www/messaggi.psp`, tre istruzioni corte, S0 → S2): 5 950 → 6 040 con
  una connessione, 43 300 → 43 800 con 24 (+1%): lì preparare costava già poco.
- **Non misurato**: il caso con visite rade (una connessione ferma da 30 secondi si chiude: la
  richiesta dopo apre e prepara da capo); la memoria per connessione delle 64 istruzioni tenute, se
  non attraverso le verifiche di memoria delle prove, che passano.

## 2026-12-28 — Istruzioni preparate tenute da parte, tappa S1: la cache nella libreria

- **Libreria `basedb`** (commit `cc8af7a`, 30 test): `TDbConnection.StatementCache`, quante
  istruzioni chiuse la connessione tiene preparate, per testo (0 se non lo si chiede: nessuna).
  `Close` di un'istruzione la riporta a zero senza valori legati (`TDbDriverStatement.Reset`: su
  SQLite `sqlite3_reset` e `sqlite3_clear_bindings`) e la mette da parte; `Prepare` dello stesso
  testo la riprende. Oltre il tetto esce la meno usata di recente; un'istruzione fallita non si tiene;
  alla chiusura della connessione, o se è segnata guasta, si lasciano tutte. Due aperte insieme con lo
  stesso testo sono due istruzioni. Sui driver che non sanno riportare a zero (PostgreSQL, MySQL) non
  si tiene nulla.
- **Test nuovo** (`StatementsKeptPrepared`): riuso, valori legati che non restano dalla volta
  prima, due aperte insieme, tetto, righe cambiate contate a ogni `Execute`, cambio di schema fra due
  usi (`select *` vede la colonna nuova), errore, chiusura.
- **Nel motore non cambia nulla**: la cache è spenta finché S2 non la accende. Qui solo il commit
  fissato.
- **Verifiche**: libreria 30 test coi tre server; 305 test del motore, prove dal vivo 210, 10 e 276,
  234 risposte registrate, senza `BASEDB_SRC`.

## 2026-12-28 — Istruzioni preparate tenute da parte, tappa S0: le connessioni SQLite restano fra le pagine

Piano approvato dall'utente (S1–S4: le istruzioni preparate tenute per connessione, in `basedb`; SQLite
poi MySQL; PostgreSQL fuori). Prima di scrivere si è visto che la premessa era sbagliata per SQLite: le
connessioni si chiudevano a fine pagina, e una cache per connessione sarebbe morta con la richiesta.
Aggiunta, con l'OK dell'utente, la tappa S0.

- **Perché non si tenevano**: nessun motivo scritto. Il riuso nacque per i due motori di rete, dove
  aprire costa (PostgreSQL da 410 a 10 500 richieste al secondo); SQLite restò fuori perché aprire un
  file costa poco.
- **Libreria `basedb`** (commit `e032bea`, 29 test): `TDbPool.KeepSqlite` (spento se non lo si
  chiede) e `MaxIdleSqlite`, un tetto a parte; una base in memoria non si tiene mai; una connessione
  ripresa fa ripartire il tempo massimo contato dall'apertura e dimentica le righe cambiate da chi
  l'aveva prima (`ForgetChanges`).
- **Motore**: il pool tiene le connessioni SQLite, una per thread del server (`pspdmain.pas`).
- **Stato ereditato dalla pagina di prima** (nota del side agent: non era fra i rischi detti
  all'utente). Due casi trovati dalle prove e corretti: `DB.LastId` dava l'identificativo della pagina
  precedente (ora la sessione dei dati ricorda su quali connessioni la pagina ha scritto: vale per le
  tre basi, e chiude il difetto aperto su PostgreSQL; test nuovo sui tre server,
  `LastIdOnAReusedConnection`); `DB.Execute` su una `create table` riportava le righe cambiate
  dalla pagina di prima (`sqlite3_changes` non si azzera). Una prima correzione di questo secondo
  caso cambiava anche un comportamento vecchio dentro la stessa pagina (`Execute` su una `select`
  dopo una `update`): se n'è accorta una risposta registrata, ed è stata ristretta alle connessioni
  riprese. Non corretti, accettati dall'utente: `PRAGMA` e tabelle temporanee restano per chi arriva
  dopo, come sui server.
- **La verifica di memoria del server falliva** (60 000 richieste a 20 insieme, soglia 1 500 kB):
  tre volte su tre col pool di 8 (+2 136, +1 704, +3 156 kB), 3 su 20 col tetto per thread, 0 su 20
  senza la modifica. Misure a blocchi (programmi in `~/.cache/psp/misure-s0`): senza, 26,6 MB fermi;
  col pool di 8, da 22 a 30,9 MB in 3,6 milioni di richieste, ancora in salita; con 1 o 8 richieste
  insieme, ferma; col tetto, fra 20,6 e 24,7 MB, a gradini; con `--threads=4` ferma (20,5 MB).
- **La causa** (chiesta dall'utente prima di decidere): non è una perdita. Col tracciatore
  precaricato la memoria viva delle librerie C è identica al byte a 180 000 e a 900 000 richieste
  (SQLite col tetto: 3 132 808 byte in 2 788 blocchi; PostgreSQL col programma di prima: 1 692 958 in
  11 221) mentre il programma cresce; `pmap` ai due momenti mette la crescita in una ventina di
  arene di `malloc`, 50–260 kB l'una. E c'era già senza S0 sulle basi in rete, mai guardata perché
  la verifica usa solo SQLite: PostgreSQL da 33,5 a 43,3 MB in 1,8 milioni di richieste (con
  un'arena sola ferma a 34,0; con quattro a 35,7), MariaDB da 25,9 a 28,5.
- **La verifica cambia** (deciso dall'utente): i programmi di cui la prova del server misura la
  memoria partono con `MALLOC_ARENA_MAX=1` (`MeasuredSite`). Così: 20 giri su 20 col tetto e 20 su
  20 senza.
- **Non misurato**: quanto vale S0 da sola in velocità (il guadagno atteso viene con S1); a quante
  richieste si ferma la memoria con le arene predefinite; MySQL 8 sotto carico.

## 2026-12-28 — I più venduti della home con una lettura sola

- **Dal profilo con PDR** (voce sotto): la home chiamava `PiuVenduti` una volta per categoria, e
  ogni volta una query dell'ORM leggeva i prodotti. Ora `TProdottoDao.PiuVenduti` riceve tutte
  le categorie e i loro elenchi: conta le vendite una categoria alla volta (SQL, come prima) e
  legge i prodotti di tutte in una query sola. Tre query in meno a ogni home.
- **Misura** (richieste al secondo senza `--dev`, SQL scritto → ORM; mediana di tre): home con
  una connessione 355→337 (−5%; prima della modifica −13%), con 24 connessioni 3 297→3 373
  (+2%; prima −5%). Categoria e prodotto come prima (−3% e +1%; −10% e −8%).
- **Verifiche**: 276 verifiche della bottega, 207 risposte registrate (senza i server delle basi:
  è cambiato solo il sito), pagine identiche.

## 2026-12-28 — Profilo con PDR dopo il piano dei prodotti e degli ordini: home e prodotto

- **Come**: la bottega di `248cb25` compilata con `--debug-opdf` (877 secondi), 150 campioni per
  pagina sotto `ab -c 1`; utili 84 (home) e 91 (prodotto): le percentuali valgono a cinque punti.
  Il tempo dentro il codice C (SQLite, libc) esce come «sconosciuto», 54% e 58%: si attribuisce
  solo a chi lo chiama.
- **Home**: il controller 69%, la vista 18%. `PiuVenduti` da solo 42%: la home lo chiama una volta
  per categoria (quattro), e ogni volta, dopo il conto in SQL (7% in tutto), legge i prodotti con
  una query dell'ORM (`ConQuestiNumeri`, 35%). `Arrivi` 15%, `Offerte` 8%.
- **Prodotto**: il controller 44% (`Trova` 32%, caratteristiche, etichette e foto 12%), la vista 29%,
  il controllo della data del file della vista 5%.
- **Comune alle due**: preparare l'istruzione nella base costa il 13–15% (ogni richiesta prepara
  da capo ogni istruzione: `basedb` non tiene le istruzioni preparate, e quelle dell'ORM sono
  lunghe, con le tre formule); il conteggio dei riferimenti di Blaise (`_ClassRelease`) il 12–15%.
- **Non fatto**: nessuna correzione; i candidati sono in `NEXT_SESSION.md`.

## 2026-12-28 — Transazioni e ordini sull'ORM, tappa O3: le tariffe (piano finito)

- **`TTariffa`**: entità di sola lettura sulla tabella `tariffe` (`mutable="false"` nel file del
  sito). Le leggono con una query `TSpedizioneDao` (le tariffe di una zona) e `TCarrelloDao` (la
  soglia della spedizione gratuita, a ogni pagina).
- **`paesi`** resta SQL scritto, come deciso: la chiave è il codice, un testo.
- **Velocità** (richieste al secondo senza `--dev`, SQL scritto → ORM; 1 e 24 connessioni), uguale
  a dopo P5: home 357→312 (−13%) e 3 356→3 195 (−5%); categoria 893→855 (−4%) e 8 417→8 485
  (pari); prodotto 1 137→1 018 (−10%) e 11 935→10 820 (−9%).
- **Verifiche**: 304 e 22 test, 210, 10 e 276 verifiche, 234 risposte registrate, nessuna attesa cambiata.

## 2026-12-27 — Transazioni e ordini sull'ORM, tappa O2: le scritture degli ordini

- **Creare un ordine**: dentro la transazione di sempre, un `TOrdine` con la lista delle sue
  `TRigaOrdine` va alla sessione (`Persist`); la cascata (`Cascade('Voci', 'save')`) scrive le
  righe con il numero dell'ordine, e il codice `BT2026-00042`, messo dopo aver avuto il numero, è
  la sola colonna che la conferma aggiorna. Tre istruzioni SQL scritte in meno.
- **Giacenze**: restano `update … where giacenza >= quanti`, come deciso: una sola istruzione che
  non lascia vendere due volte l'ultimo pezzo.
- **Stato**: `CambiaStato` legge l'ordine, cambia la proprietà, `Flush`.
- **Verifiche**: 276 verifiche e 234 risposte registrate senza cambi; fra queste le righe della
  base a fine scambio, cioè ordini e righe scritti dall'ORM sono uguali, colonna per colonna, a
  quelli che scriveva l'SQL.

## 2026-12-27 — Transazioni e ordini sull'ORM, tappa O1: le letture degli ordini

- **`TOrdine` è un'entità**: tabella `ordini`, le righe come legame (`Children('Voci', 'OrdineId')`,
  classe nuova `TRigaOrdine` su `ordini_righe`), il nome del paese una formula con una sottoquery
  su `paesi`. Nome, cognome e indirizzo sono conservati e non mostrati; `Destinatario` e
  `Recapito`, che le viste mostrano, li compone la classe (prima il DAO).
- **Letture**: `Trova` è una query con `left join fetch` delle righe; l'elenco dell'area è
  `FindForTable` (conta, ordina, pagina), come per i prodotti. `Crea` e `CambiaStato` sono
  ancora SQL scritto (O2).
- **Alla vista** l'ordine arriva in un contenitore, `TRicevuta`: il motore crea gli oggetti delle
  viste, e un oggetto letto dall'ORM non può prenderne il posto. Era previsto nel piano.
- **Due inciampi**: `TOrdine` come tipo in una vista vuole `<class name="TOrdine"/>` nel file del
  sito («tipo sconosciuto»); l'assegnazione su una riga sua aggiungeva una riga vuota alla pagina
  (le risposte registrate l'hanno vista: tre righe in `scambio.txt`), ora sta sulla riga della
  dichiarazione.
- **Verifiche**: 276 verifiche della bottega, 234 risposte registrate, nessuna attesa cambiata.

## 2026-12-27 — Transazioni e ordini sull'ORM, tappa T2: una transazione dentro un'altra

- **Nel motore**: `TPspDao.InTransaction` chiamata con una transazione già aperta su quella base
  non ne apre un'altra (prima: errore «transazione già aperta»): esegue il lavoro dentro quella, e
  a confermare è chi sta fuori. È la propagazione `REQUIRED` di Spring.
- **Un lavoro interno che fallisce**: la sessione dei dati segna la transazione «solo da
  annullare» (`MarkRollbackOnly`, `RollbackOnly`). Se chi sta fuori ferma l'eccezione e prosegue,
  alla fine non si conferma: annullamento e `EPspDataError`. Senza, mezzo lavoro interno sarebbe
  rimasto scritto.
- **Nella bottega**: salvare o creare un prodotto dall'area scriveva in tre transazioni (prodotto,
  caratteristiche, etichette). Ora il controller passa il lavoro a `TProdottoDao.Insieme` e i tre
  DAO scrivono in una sola.
- **Test**: due casi nuovi in `/aiuti/dati` (tre righe da due transazioni annidate; quella interna
  fallita e taciuta non lascia nulla). 304 e 22 test, 210, 10 e 276 verifiche, 234 risposte registrate.

## 2026-12-27 — Transazioni e ordini sull'ORM, tappa T1: i prodotti si scrivono tutto o niente

- **Piano approvato** (T1, T2, O1–O3) con quattro scelte: propagazione delle transazioni nel
  motore, giacenze come update scritta, `paesi` SQL scritto, `TOrdine` classe unica.
- **T1**: `TProdottoDao.Crea` e `Aggiorna` passano da `InTransaction`. L'oggetto si prepara fuori
  (in memoria), dentro la transazione stanno `Persist`, lo slug, `Flush` e `RiscriviIndirizzi`.
- **Non provato**: l'annullamento a metà (dal sito non c'è un modo pulito di far fallire il
  secondo passo). 276 verifiche della bottega e 207 risposte registrate, uguali.

## 2026-12-27 — I prodotti sull'ORM, tappa P5: la pulizia (piano finito)

- **Una classe in meno**: `TProdottoRiga` e `TProdottoRigaDao` (la riga dell'elenco dell'area, dalla
  H3d) non ci sono più. `TProdottoDao` ora deriva dal DAO generico: l'elenco dell'area è il suo
  `PerTabella` (`FindForTable` con `Fetch('CategoriaLegata')`, ordine per categoria attraverso il
  legame), sulla stessa `TProdotto` che l'area legge e scrive.
- **Caratteristiche**: l'ultima lettura in SQL di `TProdottoDao` passa a `TSchedaTecnicaDao`. Prima
  stesura: la lista del legame (`Need`), e la pagina del prodotto scendeva da −9% a −15% rispetto
  all'SQL scritto (oggetti seguiti e copie dei valori per righe che la pagina mostra e basta).
  Seconda: una query con un nome che dà solo nome e valore (una proiezione): −10% e −9%.
- **Etichetta**: `/etichetta/nome` leggeva un prodotto alla volta; ora `ConNumeri` li legge insieme.
- **Misura finale** (richieste al secondo senza `--dev`, SQL scritto → ORM; 1 e 24 connessioni):
  home 356→313 (−12%) e 3 367→3 220 (−4%); categoria 900→862 (−4%) e 8 473→8 468 (pari);
  prodotto 1 146→1 026 (−10%) e 11 829→10 712 (−9%).
- **Che cosa resta SQL scritto nei prodotti**: il conto delle vendite di `PiuVenduti` e
  `RiscriviIndirizzi`, come nel piano.
- **Verifiche**: 304 e 22 test, 210, 10 e 276 verifiche, 234 risposte registrate, nessuna attesa cambiata.

## 2026-12-27 — I prodotti sull'ORM, tappa P4: le scritture

- **Che cosa cambia**: `TProdottoDao.Crea` dà alla sessione un oggetto nuovo (`Persist`), poi gli
  mette lo slug e `Flush` scrive quella sola colonna; `Aggiorna` prende l'oggetto della riga
  (`Get`), lo cambia, e `Flush` scrive le colonne che non sono più quelle lette. Lo slug unico
  resta logica del DAO (una `Count` col linguaggio di query); `RiscriviIndirizzi` resta SQL.
- **Due classi, due mestieri**: `TProdotto` si scrive; `TProdottoInVendita` dichiara `ReadOnly`,
  così le pagine del negozio non pagano la copia dei valori (nota del side agent). Misura dopo P4
  uguale a P3: home 356→310 e 3 359→3 212, categoria 897→866 e 8 419→8 473, prodotto 1 152→1 049
  e 11 945→11 075.
- **Un difetto trovato dalle prove, tipico della sessione**: il controller dell'area decideva
  «tolto dalla vendita» confrontando, dopo il salvataggio, il prodotto che aveva in mano col
  modulo. Con la sessione quell'oggetto è lo stesso che il DAO cambia, e il confronto diceva
  sempre «uguale»: il registro scriveva «modificato». Il controller ora ricorda com'era prima.
- **Colonne**: `Indirizzo` delle viste è calcolato (di sola lettura: `prodotto/NUMERO` finché non
  c'è uno slug) e la colonna vera è `IndirizzoScritto`; slug, indirizzo e fine dell'offerta vuoti
  si scrivono NULL (`EmptyIsNull`), come li lasciava l'SQL di prima.
- **Verifiche**: 276 verifiche della bottega, 210 e 10, risposte registrate 234, senza toccare
  un'attesa.

## 2026-12-27 — I prodotti sull'ORM, tappa P3: le letture del negozio

- **Che cosa cambia nella bottega**: `TProdotto` è un'entità (`Mapping`: tabella, le formule
  `PrezzoAttuale`, `Promozione`, `Sconto`, il legame `CategoriaLegata`); `TProdottoInVendita` è la
  stessa tabella col filtro `InVendita = true`. `TProdottoDao` legge con la sessione delle entità e
  il linguaggio di query (`join fetch` della categoria, `order by` sulle formule, `Count`); la
  pagina del prodotto usa una query col nome (`perIndirizzo`, nel file del sito); il carrello
  legge con `Get('TProdottoInVendita', …)`. Restano SQL: le scritture (P4), `RiscriviIndirizzi`,
  il conto delle vendite di `PiuVenduti`, `Caratteristiche` (P5).
- **Le pagine non cambiano**: 276 verifiche della bottega e 234 risposte registrate senza toccare
  un'attesa.
- **Col debugger giusto**: l'utente ha fatto notare che per i programmi Blaise si usa PDR
  (`graemeg/opdebugger`), non `gdb`. Rifatto il profilo con `pdr` (0.7.0-SNAPSHOT, compilato dai
  sorgenti in `~/IdeaProjects/opdebugger`): si attacca al processo, sceglie il thread che lavora
  e dà la pila con file e riga. Ha mostrato ciò che `gdb` non diceva, cioè *quale riga*: ogni
  colonna letta dall'ORM cercava il nome due volte scorrendo l'elenco delle colonne (e ogni
  confronto è un riferimento preso e lasciato), e gli interi passavano da un testo. Rimedi nel
  motore: `pspdb` trova la colonna con un dizionario, `ReadWhole` dà un intero in una lettura.
- **Da sapere su `--debug-opdf`**: compilare la bottega con tutto (motore, librerie) dai sorgenti
  dura quattordici minuti, quasi tutti dopo le unità; il programma chiede due nomi che non
  esistono (`Json_Types_TJSONData_GetJSONType`, `Xml_Types_TXMLNode_GetNodeType`: metodi
  `abstract` della libreria di Blaise) e parte solo precaricando una libreria che li definisce
  vuoti; le pile che finiscono nel codice C (SQLite, la memoria) `pdr` non le risale: su 150
  campioni 68 utili.
- **Misura finale** (richieste al secondo senza `--dev`, mediana di tre, SQL scritto → ORM; 1 e 24
  connessioni): home 357→308 e 3 362→3 227; categoria 900→864 e 8 366→8 389; prodotto 1 131→1 033
  e 11 828→10 963.

## 2026-12-27 — Il costo dell'ORM, cercato prima di decidere su P3

- **Perché**: P3 (le letture dei prodotti della bottega sull'ORM) dava le stesse pagine ma dal 27 al
  61% di richieste al secondo in meno; il piano diceva di fermarsi, e l'utente ha chiesto di cercare
  il costo nella libreria prima di decidere. P3 resta fuori dal repository.
- **Come si è cercato**: qui non c'è `perf`; un campionatore fatto con `gdb` (`gdb -p PID -batch -ex
  "thread apply all bt"` un centinaio di volte sotto `ab -c 1`, poi il conto delle funzioni nelle
  pile) basta a dire dove va il tempo.
- **Che cosa si è trovato**, in ordine di peso:
  1. un errore mio nel DAO riscritto, non dell'ORM: `PiuVenduti` leggeva un prodotto alla volta
     (il 63% del tempo della home). Ora una lettura sola (`where p.id in (…)`);
  2. il piano di una classe (mappatura letta e controllata, filtro tradotto) si rifaceva per ogni
     DAO, cioè a ogni richiesta: ora la libreria lo tiene, dietro un lucchetto, finché le mappature
     dichiarate non cambiano;
  3. `pspdb` minuscolizzava tutti i nomi delle colonne a ogni lettura di una colonna per nome
     (motore; vale anche per le pagine);
  4. l'ORM leggeva e scriveva ogni proprietà con `PspBeanGet`/`PspBeanSet`, che cercano la classe
     e rifanno il nome in minuscolo ogni volta (motore: ora `TPspOrmClass` usa ciò che ha già);
  5. ogni oggetto seguito teneva una copia in testo dei suoi valori anche se la classe è di sola
     lettura; una query scritta nel codice si rileggeva a ogni chiamata e si traduceva due volte
     (una per controllarla).
- **Una perdita di memoria, nella libreria da H4d**: ogni oggetto venuto da una ricerca teneva
  l'elenco degli oggetti della stessa ricerca, sé compreso: un ciclo di riferimenti, mai liberato.
  L'ha trovata la verifica di memoria della bottega sotto carico (da 67 a 119 MB in 6000
  richieste), che non è stata ritarata: il programma di P3 senza rimedi perdeva 76 kB a richiesta,
  quello di prima zero. Ora l'elenco tiene le chiavi (`pasbernate` `503cd32`), e la memoria resta ferma.
- **Misure** (richieste al secondo senza `--dev`, mediana di tre, prima → P3, con 1 e 24 connessioni):
  all'inizio home 355→138 e 3 339→1 610, categoria 890→473 e 8 377→5 665, prodotto 1 121→707 e
  11 956→8 729; alla fine home 352→291 e 3 322→3 044, categoria 884→803 e 8 290→7 851, prodotto
  1 116→1 040 e 11 940→11 012.
- **Verifiche**: libreria 26 test sulle quattro basi; 304 + 22 test, prove dal vivo 210 / 10 / 276,
  risposte registrate 234 (con P3 nella cartella di lavoro).

## 2026-12-27 — I prodotti sull'ORM, tappa P2: il filtro fisso sulla classe

- **Che cosa fa**: `Into.Where('InVendita = true')`, `<where>` nel file del sito: una condizione
  che ogni lettura della classe porta con sé (`pasbernate` `8414bc9`, 26 test sulle quattro basi).
  Per chiave, nelle ricerche e nei conti, nel linguaggio di query, nelle `join` (dentro la
  condizione della `join`: una `left join` dà nessuno), nelle liste dei legati, in `size()`.
- **Uno scostamento fermato in tempo**: la prima stesura prendeva il filtro come SQL scritto a mano,
  come le formule, perché riusava il loro meccanismo. Il piano approvato diceva linguaggio di query
  e controllo all'avvio; una nota del side agent l'ha fatto notare prima del commit, ed è stato
  rifatto come nel piano.
- **Come**: quando nasce il piano della classe il filtro si legge come la condizione di una query
  («from TClasse where …») e si traduce una volta in SQL con le colonne scritte `{alias}.colonna`;
  da lì si applica come una formula. I valori non hanno un'istruzione loro a cui legarsi, quindi
  nel filtro vanno scritti solo quelli che non possono essere altro che numeri (interi, vero e
  falso); gli altri sono parametri della richiesta.
- **Le scritture non lo vedono**: `Update` chiede se la riga c'è senza il filtro (`RowThere`),
  altrimenti aggiornare una riga che la classe non trova direbbe «non c'è».

## 2026-12-27 — I prodotti sull'ORM, tappa P1: le proprietà calcolate

- **Il piano** (approvato dall'utente): portare `TProdottoDao` della bottega, 320 righe di SQL, sull'ORM
  in cinque tappe. Alla libreria mancavano due cose: una proprietà calcolata (il prezzo in vigore
  oggi è un `case when` che sta in ogni lettura pubblica) e un filtro fisso sulla classe.
- **Nella libreria** (`pasbernate` `63cbc5d`, 25 test sulle quattro basi): `Into.Formula(proprietà,
  SQL)`. La colonna calcolata sta nel piano come le altre, con la sua formula: ogni lettura la
  seleziona come `(formula) as nome`, criteri e ordinamenti usano l'espressione, le scritture la
  saltano, lo schema non la vede.
- **I parametri**: nella formula `:oggi` diventa `:formula_oggi` quando il piano nasce; ogni
  istruzione dell'ORM passa da un solo punto (`PrepareSql`) che dà a ogni comparsa un nome suo
  (`:formula_0`, `:formula_1`…) e lega il valore dato alla richiesta. Un nome suo per comparsa
  perché lo stesso nome due volte in un'istruzione non è cosa che tutte le basi accettino (nel DAO
  scritto a mano c'erano già `:oggi` e `:oggi2`).
- **Nel motore**: `<formula property="…">SQL</formula>` nel file del sito; `FormulaInteger`,
  `FormulaText`, `FormulaDate` sui DAO e sulla sessione; i due testi italiani.
- **Cosa da sapere**: un commento `{ … }` che cita `{alias}` si chiude lì: per quei commenti `(* … *)`.

## 2026-12-27 — Hibernate, tappa H6c: `--schema`, la bozza di ciò che manca

- **Che cosa fa**: `sito --schema=NOME` scrive le istruzioni che porterebbero la base alle classi
  conservate (`OrmSchemaDraft` della libreria, `PspSchemaDraft` nel motore): tabelle che mancano,
  colonne che mancano (`alter table … add column`), indici dei legami; poi esce (0 se non manca
  nulla, 1 se ha scritto, 2 per un errore). Non avvia il server e non tocca la base.
- **Scelta**: con `--schema` nemmeno le migrazioni si applicano. L'alternativa (applicarle e poi
  dire che cosa manca ancora) avrebbe fatto di un comando che «scrive e basta» uno che cambia la base.
- **Sulla bottega**, base vuota: dieci istruzioni (sette tabelle, tre indici). I `prodotti` escono
  con le sei colonne che le classi mappano: il resto della tabella lo conosce solo l'SQL di
  `TProdottoDao`. È il limite detto in `TECNICO.md`: la bozza è un punto di partenza.
- **Prova**: una verifica nuova nella bottega (276): nulla manca sulla base del sito; su una base
  vuota le `create table`, uguali la seconda volta (quindi non applicate); una base senza classi.
- **Non in `deploy/psp.ini`**: è un comando, come `--migrate-status`, non una voce del servizio.

## 2026-12-27 — Hibernate, tappa H6b: il confronto fra classi e base all'avvio

- **Approvato dall'utente** il resto di H6: H6b e H6c con le scelte raccomandate (mai applicare da
  soli, una mancanza ferma l'avvio, le colonne in più nella base si ignorano); H6d rimandata.
- **Com'era**: l'avvio provava ogni classe con una sola lettura a vuoto e si fermava alla prima che
  non andava, con le parole della base («non corrisponde alla classe (colonne attese: …)»).
- **Nella libreria** (`pasbernate` `5e77688`, 24 test): `OrmSchemaGaps` dice ogni tabella, colonna
  e tabella di mezzo che manca. Una domanda che non legge righe per tabella (`where 1 = 0`), e una
  per colonna solo se quella con tutte le colonne fallisce: niente cataloghi, uguale sulle quattro
  basi. `OrmSchemaDraft` (serve alla H6c) scrive le istruzioni per ciò che manca.
- **Nel motore**: `PspMappingProblem` usa il confronto e dice tutte le mancanze, una per riga, in
  italiano; di una tabella che non risponde aggiunge il motivo della base (può non essere «non c'è»:
  un permesso). `PspEntityNames`, `PspSchemaDraft`.
- **Limiti**: guarda i nomi, non i tipi; le tabelle scritte a mano (senza una classe) non le vede.

## 2026-12-27 — Hibernate, tappa H6a: le `create table` dalle classi

- **Perché solo questa parte**: l'utente ha detto di procedere in autonomia con le altre fasi del
  piano. Di H6 è stata fatta la parte che non chiede scelte sue (scrivere le istruzioni); come
  usarle nel motore accanto alle migrazioni resta un piano da fargli leggere (`NEXT_SESSION.md`).
- **Nella libreria** (`pasbernate` `873d6cd`, 24 test): unità nuova `pasbernate.schema`,
  `OrmSchemaScript(classi, dialetto)`: una tabella per tabella mappata (due classi sulla stessa
  tabella: una sola, con le colonne di tutte e due; due tipi diversi per la stessa colonna: errore),
  la tabella di mezzo dei molti a molti con le due colonne come chiave, un indice per ogni colonna
  di un legame. I tipi per SQLite, PostgreSQL e MySQL sono nella tabella di `OGGETTI.md`.
- **La prova**: su ognuna delle quattro basi le tabelle di prova si buttano e si rifanno dalle
  istruzioni; poi DAO, sessione, `join fetch`, date, numeri e il molti a molti ci lavorano sopra.
- **Nel motore**: `PspSchemaScript(Db, base, classi)`, nel dialetto di quella base; i testi
  italiani dei due errori. Non esegue nulla e nessun sito lo usa ancora.
- **Cosa da sapere**: un commento `{ … }` con una graffa dentro si chiude lì anche nell'intestazione
  di un'unità («Expected 'unit'»).

## 2026-12-27 — Hibernate, tappa H5e: la sessione come porta

- **Chiesta dall'utente** dopo H5d: «introdurre la Sessione come su Hibernate e fare in modo che
  HQL possa essere eseguito dalla Sessione», da fare in autonomia. Piano mio, non riletto da lui.
- **Nella libreria** (`pasbernate` `a1df06f`, 23 test sulle quattro basi): `TOrmSession` è ora la
  porta: `CreateQuery` (la classe è quella dopo `from`), `NamedQuery`, `Get`, `Require`,
  `Persist`, `Remove`, `Refresh`, `Evict`, `Contains`, `Need`, `Flush`, `Clear`. Dietro ha un
  DAO per classe, creato quando serve (`DaoOf`), e la mappa degli oggetti seguiti, la stessa dei
  DAO. **Rinominata**: ciò che si chiamava `TOrmSession` (la mappa) è `TOrmIdentityMap`,
  `OrmSessionOf` è `OrmIdentityMapOf`.
- **Perché la sessione non tiene gli oggetti**: la mappa sta attaccata alla sessione dei dati; se
  la porta tenesse anche la base si formerebbe un giro di riferimenti (in Blaise non si libera).
  Così la porta è leggera e se ne può creare una quando serve.
- **Nel motore**: `TPspEntitySession` (prima un altro nome della mappa) è la porta, con oggetti
  `TPspBean`; `PspEntitySession(Db())` la dà a chiunque abbia la sessione dei dati,
  `TPspEntityDao.Session()` a un DAO. Testi italiani dei due errori nuovi.
- **Nella bottega**: `TEtichettaController` cerca l'etichetta dalla sessione.

## 2026-12-27 — Hibernate, tappe H5c e H5d: valori e aggregati, il linguaggio nel motore e nella bottega

- **H5c, nella libreria** (`pasbernate` `2518070`, 22 test sulle quattro basi): `select` di
  proprietà ed espressioni con `as`, `count(*)`, `count(alias)`, `count(distinct …)`, `sum`, `min`,
  `max`, `avg`, `group by`, `having`; le righe sono `TOrmRow` (`Rows`, `FirstRow`). Un aggregato
  in `where` è rifiutato con la colonna. `List` su una query di valori e `Rows` su una di oggetti
  sono errori che dicono che cosa usare.
- **`join fetch` su una lista** (nota dell'utente dopo H5b: l'avevo rifiutato per scelta mia, e in
  HQL è l'uso più comune): ora funziona. La lista si legge subito dopo le righe, una volta per
  tutti gli oggetti trovati (la strada di `Need`): due letture invece di una, ma ogni oggetto una
  volta sola e pagine intere; senza `left` restano solo gli oggetti che hanno elementi.
- **Query con un nome** (nella libreria, perché servono a chiunque la usi): `Mapping.NamedQuery`,
  `Dao.NamedQuery`. Il testo si legge col piano della classe e si controlla dove si controllano i
  legami, senza toccare la base: un errore ferma l'avvio col nome della query.
- **H5d, nel motore**: i testi italiani di tutti gli errori del linguaggio (`TPspOrmTexts`);
  `TPspEntityDao.CreateQuery` e `NamedQuery`, che danno un `TPspEntityQuery` (liste di `TPspBean`,
  righe `TPspRow`); `<query name="…">testo</query>` dentro `<entity>` nel file del sito.
- **Nella bottega**: la pagina `/etichetta/nome`, i prodotti che portano un'etichetta
  (`TEtichettaController`, vista `etichetta.psp`), letti con la query `conEtichetta` di
  `context.xml`; nella pagina del prodotto le etichette sono collegamenti. Una verifica nuova: 275.
- **Diverso dal piano**: nel repository il commit di H5c (solo il numero della libreria) è insieme
  a quello di H5d, per non rifare due volte il giro delle prove; le query con un nome stanno nella
  libreria e non nel motore.
- **CI**: il giro di H5b è stato interrotto dal tetto di 25 minuti del lavoro (un giro ne dura
  ormai 23 e mezzo; quello ha compilato tre minuti più piano): tetto portato a 40 minuti, giro rilanciato.
- **Prove**: registrando le risposte è uscito anche il caso instabile noto di MySQL 8
  (`errore-lenta`, «interrotta: 0»): quell'attesa è stata rimessa com'era, non registrata.

## 2026-12-26 — Hibernate, tappa H5b: `join`, `join fetch`, le liste

- **Nella libreria** (`pasbernate` `e967e75`): `[inner|left] join x.Legame alias`, anche su una
  lista e su un molti a molti (una riga per elemento, come in HQL: per non avere doppioni
  `select distinct a from TAuthor a join a.Books b where b.Pages > 10`); `with` per una condizione
  in più sulla `join`; `join fetch` per avere l'oggetto legato nella stessa lettura; `is [not]
  empty` e `size()` su una lista. Con `distinct` il conto è `count(distinct chiave)` e ciò che
  ordina va fra le colonne scelte (lo vogliono PostgreSQL e MySQL). 21 test, sulle quattro basi.
- **Limiti, detti da un errore**: `with` non può passare per altri legami; `right` e `full join`
  non ci sono. A questo commit `join fetch` vale solo per un oggetto legato: su una lista era una
  scelta mia non confermata (in HQL è l'uso più comune), segnalata dall'utente; è fatta nel commit
  successivo della libreria e arriva nel motore con H5c.
- Nel motore cambia solo il commit della libreria.
- **Prove**: al primo giro è caduta la verifica di memoria dei caricamenti (+3 032 kB, soglia
  3 000): è quella instabile nota (`NEXT_SESSION.md`); rifatta, passa. Non ritarata.

## 2026-12-26 — Hibernate, tappa H5a: il linguaggio di query, il nucleo

- **Il piano** (approvato): quattro tappe. Confrontato col capitolo «HQL» della guida di Hibernate,
  letto dal sorgente della 3.6.10 su GitHub (il sito non rispondeva) e con la sintesi della 3.3 data
  dall'utente. Scelte: `from` obbligatorio, alias facoltativo, `id` come chiave, testi fra apici
  ammessi come in HQL (legati come parametri, non arrivano nell'SQL), `join` vera sulle liste.
- **Nella libreria** (`pasbernate` `8cda9fd`): unità nuova `pasbernate.hql` (l'analizzatore: testo →
  albero, senza sapere nulla di classi e basi) e `TOrmHql` nel nucleo (albero → SQL col piano
  della classe). `Dao.CreateQuery('from TBook b where b.Author.Name = :name order by b.Title')`,
  `SetText`/`SetInteger`/…, `SetFirst`, `SetMax`, `List`, `First`, `Count`. Confronti, `like`,
  `in`, `between`, `is null`, `and`/`or`/`not`, parentesi, `+ - * /`, `lower`, `upper`, `trim`,
  `length`, `coalesce`. Un percorso attraversa quanti legami vuole; `b.Author.id` non fa `join`.
  Nomi e tipi si controllano in `CreateQuery`, prima di toccare la base, e l'errore dice la colonna.
  20 test, sulle quattro basi.
- **Dove ci scostiamo da HQL, apposta**: i nomi non distinguono le maiuscole; il percorso col punto
  è una `left join` (in HQL interna: un libro senza autore sparirebbe da un elenco ordinato per
  autore); solo parametri per nome.
- **Cosa da sapere**: in Blaise `ClassName` è un metodo di ogni oggetto: un campo con quel nome
  compila e dà il nome della classe (il campo si chiama `EntityName`). Un carattere di una stringa è
  un `Byte`: `Char` non esiste.
- **Diverso dal piano**: l'albero di una query scritta nel codice si rifà a ogni `CreateQuery` (un
  deposito comune fra thread vorrebbe un lucchetto); si riusa quello delle query con un nome (H5d).
  Quanto costa rifarlo non è misurato.
- Nel motore per ora cambia solo il commit della libreria: `CreateQuery` arriva alle pagine con H5d.

## 2026-12-26 — Hibernate, tappa H4d: `Need`, il legame caricato quando serve

- **Nella libreria** (`pasbernate` `0e21065`): `Dao.Need(Oggetto, 'Legame')`. Blaise non ha proxy,
  quindi il caricamento pigro di Hibernate (il legame arriva quando lo si tocca) qui è una
  chiamata. Carica solo se manca; se l'oggetto viene da una ricerca, carica con una lettura sola
  per tutti gli oggetti di quella ricerca che non l'hanno (ogni oggetto seguito ricorda con chi
  è arrivato: `TOrmTracked.Batch`); la sessione ricorda che cosa ha caricato (`Needed`), così un
  legame trovato vuoto non si rilegge. Vale per oggetto legato, lista di figli, molti a molti.
  19 test, sulle quattro basi.
- **Nel motore**: `TPspEntityDao.Need`; la prova sta in `LinkedRows` (304 test).
- **Nella bottega**: `TSchedaTecnicaDao` aveva «se la lista è vuota, caricala», che rileggeva una
  lista vuota a ogni chiamata: ora è `Need`. Nessuna differenza nelle risposte registrate.
- **Limiti detti**: nessun tetto al gruppo; nessuna pagina della bottega lo usa in un ciclo.
- Con questa H4 è finita (versioni, sola lettura e Boolean come testo, molti a molti, `Need`).

## 2026-12-26 — Hibernate, tappa H4c: molti a molti

- **Nella libreria** (`pasbernate` `5082385`): `Mapping.ManyToMany('Tags', 'book_tags', 'book_id', 'tag_id')`.
  La tabella di mezzo non ha una classe. `LoadChildren` e `LoadChildrenOf` leggono la lista con una
  `join` (ogni riga porta accanto la chiave del suo padrone); per un oggetto seguito con la lista
  nota, `Flush` confronta le chiavi di prima e di adesso e scrive una `insert` per chi è entrato, una
  `delete` per chi è uscito. Gli elementi non si scrivono mai: dichiarare una cascata lì è un
  errore, e un elemento senza riga pure. `Remove` del padrone toglie le sue righe di mezzo. 18 test,
  sulle quattro basi.
- **Nel motore**: `<many-to-many property through own other [order]>` dentro `<entity>`, i tre testi
  italiani; la prova sta in `InTheSiteFile` (304 test).
- **Nella bottega, le etichette dei prodotti**: migrazione `017_etichette.sql` (due tabelle, due
  etichette di prova), `TEtichetta`, la lista `TSchedaTecnica.Etichette`, `TEtichettaDao.ConNome`
  (quella con quel nome, o una nuova). Il modulo del prodotto le porta come testo separato da
  virgole; `ScriviEtichette` dentro una transazione svuota la lista e la riempie: nessun SQL, le
  righe di mezzo le scrive la sessione. La pagina del prodotto le mostra. Una verifica nuova (274):
  scritte, tolta una, lasciate stare da chi salva senza quel campo, intatte quelle degli altri
  prodotti. Risposte registrate: solo aggiunte (tabelle, migrazione, il campo, le etichette del
  prodotto 1), lette riga per riga.
- **Scelte mie**: la tabella di mezzo ha solo le due colonne; il legame si dichiara da un lato; le
  etichette come testo e non come caselle (meno pagina, stessa dimostrazione).

## 2026-12-26 — Hibernate, tappa H4b: sola lettura e Boolean come testo

- **Sola lettura** (`pasbernate` `4d4e452`): `Mapping.ReadOnly()`, nel file del sito `mutable="false"` (il
  nome di Hibernate). `Save`, `Update`, `Delete`, `Persist` e `Remove` sono rifiutati («TConto si legge
  soltanto: Update è rifiutato»), e la sessione non considera cambiato un oggetto di quella classe:
  come Hibernate, che ignora in silenzio i cambi a un'entità immutabile. Nella bottega la dichiara
  `TProdottoRiga`, che ha poche colonne della tabella dei prodotti.
- **Boolean come testo**: `Mapping.BooleanAs('Attivo', 'S', 'N')`, nel file `<property name="Attivo"
  true="S" false="N"/>`. La conversione sta in tre punti soli della libreria (il valore legato a un
  parametro, la lettura di una colonna, la condizione di una ricerca), quindi vale per scritture,
  letture, `Fetch`, criteri, oggetto d'esempio, `CountBy` e sessione. Un testo che non è nessuno
  dei due si legge falso. Del «convertitore» generale del piano ho fatto questo caso solo: è
  quello nominato, e un elenco chiuso più lungo senza un uso sarebbe stato a memoria.
- **Prove**: libreria 17 test sulle quattro basi; nel motore dentro `InTheSiteFile` e
  `StoredButNotShown` (304 + 22 sulle tre basi), prove dal vivo 210, 10, 273, risposte registrate 234
  senza differenze. Nessun sito d'esempio usa il Boolean come testo.

## 2026-12-26 — Hibernate, tappa H4a: le versioni (blocco ottimistico)

Il piano di H4 è approvato (quattro tappe: versioni; sola lettura e convertitori; molti a molti;
caricamento pigro), con le scelte proposte. Questa è la prima.

- **Nella libreria** (`pasbernate` `d8a1d4c`): `Mapping.Version('Proprietà')` nomina una colonna intera.
  `Update`, `Flush` e `Remove` scrivono `… where chiave = :k and versione = :letta` e portano la
  versione alla successiva; se nessuna riga cambia e la riga c'è, è l'errore nuovo della porta
  (`Stale`: `EOrmStale`, qui `EPspStale`). Con una versione il «zero righe» di MySQL per valori
  uguali non può più capitare. 16 test, sulle quattro basi.
- **Quale versione vale** (nota arrivata a tappa in corso, accolta): la prima stesura chiedeva sempre
  il numero che sta nell'oggetto, anche per un oggetto seguito. Hibernate lì ignora ciò che si scrive
  a mano e usa la versione letta: ora è così anche da noi (la sessione la ricorda in
  `TOrmTracked.ReadVersion`). Un oggetto staccato porta la sua, ed è quello che serve al modulo web.
- **Nel motore**: `EPspStale`, i due testi italiani, `<version name [column]>` dentro `<entity>`. La
  prova sta in `StoredButNotShown` (i conti dei test non cambiano: 304), sulle quattro basi.
- **Nella bottega**: migrazione `016_versione_categorie.sql`, `TCategoria.Versione` (conservata, non
  mostrata), la versione in un campo nascosto della scheda, `Aggiorna` la rimette nell'oggetto, il
  controller trasforma `EPspStale` in «Qualcun altro ha cambiato questa categoria…». Una verifica
  nuova (273). Le risposte registrate: colonna e migrazione in `base.txt`, campo nascosto e la
  risposta al salvataggio vecchio in `scambio.txt` (lette riga per riga).
- **Scelte**: `Delete(chiave)` non chiede la versione (non ha un oggetto); la versione degli utenti
  resta fuori (serve a far uscire le sessioni).
- **Un'attesa sbagliata mia**: «200» contro «200 » (`Submit` aggiunge lo spazio della destinazione):
  il sito rispondeva giusto.

## 2026-12-26 — `basedb`: le colonne per nome, e `Fetch` rimisurato

L'ipotesi della voce qui sotto era giusta, e il rimedio è piccolo (chiesto dall'utente).

- **Il difetto**: `TDbStatement.ColumnIndex` rifaceva il minuscolo di ogni nome di colonna del
  risultato a ogni ricerca, e leggere un valore per nome cerca due volte (è NULL? quanto vale?).
- **Il rimedio** (`basedb` `1d2eb2d`): i nomi stanno in un dizionario riempito alla prima ricerca
  dell'istruzione; chi scrive il nome già in minuscolo non paga nemmeno una copia. Di due colonne con
  lo stesso nome vale la prima, come prima.
- **`Fetch` rimisurato** (stesso programma, stesse basi sulla stessa macchina; microsecondi a pagina
  di 20 righe, prime cinque pagine: solo righe / `Fetch` / poi `LoadReferences`; fra parentesi prima
  del rimedio):

  | | solo righe | `Fetch` | poi `LoadReferences` |
  |---|---|---|---|
  | SQLite | 78 (244) | 148 (507) | 215 (412) |
  | PostgreSQL | 174 (309) | 318 (640) | 380 (543) |
  | MariaDB | 174 (231) | 301 (436) | 423 (496) |
  | MySQL 8 | 568 (624) | 679 (830) | 782 (913) |

  Ora `Fetch` vince nelle prime pagine su tutte e quattro (dal 13 al 31%). In pagine lontane perde
  ancora (SQLite 294 contro 236, PostgreSQL 987 contro 670): l'unione si fa anche per le righe
  saltate, e questo non dipende da noi. Su 2 000 righe: SQLite 10,5 ms contro 13,7 (prima 45 contro
  29), sui server 14–16 contro 13–14: pari.
- **Il sito**: quasi nulla. Bottega, programma di prima contro nuovo (`ab -k -c 8 -n 8000`, tre giri
  alternati, mediana, basi in `/dev/shm`, senza `--dev`, nessuna risposta non 2xx): home 1 954 →
  1 974 richieste al secondo, categoria 5 000 → 5 093, prodotto 7 548 → 7 637, listino 4 288 → 4 348
  (1–2%). Il guadagno è di chi legge molte righe per nome: l'ORM usato da solo.
- **Verifiche**: `basedb` 28 test, `migrationsdb` 15, `authdb` 20, `pasbernate` 15, tutti coi tre
  server; qui, senza `BASEDB_SRC`, 304 + 22 sulle tre basi, prove dal vivo 210, 10, 272, risposte
  registrate 234.

## 2026-12-26 — Dopo H3: la velocità di `Fetch`, il prodotto senza categoria, lo storico della memoria

Quattro cose chieste dall'utente dopo H3.

- **Ordine per prezzo nell'area**: confermato quello sul prezzo di listino.
- **Storico delle verifiche di memoria**: `tools/livetest.sh` scrive ogni riga «(da N a M kB)» delle
  prove, passata o fallita, in `~/.cache/psp/memory-checks.log` (data, commit con `+` se ci sono
  modifiche non registrate, esito, crescita, memoria di partenza, titolo; `PSP_MEMORY_LOG` cambia il
  file, vuota lo spegne). Scrivo tutte le misure e non solo le cadute: una verifica che cade una
  volta su quaranta si giudica dalla distribuzione. Il file parte coi sei giri di oggi (una caduta:
  +3 020 kB).
- **Un prodotto senza categoria** nell'elenco dell'area: provato dal vivo (`bottega.livetests.pas`,
  la bottega sale a **272** verifiche). Resta nell'elenco con la cella vuota, il conto delle pagine
  non cambia, e ordinando per categoria viene per primo. Con l'SQL di prima (`join`) spariva.
- **Velocità di `Fetch`**, misurata nella libreria (programma `~/.cache/psp/misura-fetch/fetchbench.pas`:
  2 000 riviste, 200 editori, una su dieci senza editore; 2 000 pagine di 20 righe, tre giri, basi
  sulla stessa macchina; il programma stampa righe lette e righe con l'editore, uguali nei due modi).
  Microsecondi a pagina, prime cinque pagine: solo le righe / `Fetch` / ricerca e poi `LoadReferences`:

  | | solo righe | `Fetch` | poi `LoadReferences` |
  |---|---|---|---|
  | SQLite (in memoria) | 244 | 507 | 412 |
  | PostgreSQL | 309 | 640 | 543 |
  | MariaDB | 231 | 436 | 496 |
  | MySQL 8 | 624 | 830 | 913 |

  Con pagine prese in tutta la tabella (`offset` fino a 2 000) `Fetch` perde ovunque (SQLite 641
  contro 436, PostgreSQL 1 295 contro 993, MariaDB 960 contro 765, MySQL 1 289 contro 934): l'unione
  si fa anche per le righe saltate. Su tutta la tabella (2 000 righe) `Fetch` 45 ms contro 28–30 su
  SQLite e PostgreSQL, 27 contro 19 su MariaDB e MySQL: `LoadReferences` legge ogni editore una
  volta sola (200 righe), `Fetch` lo rilegge per ogni rivista. Con l'ordine attraverso il legame
  (l'unione c'è comunque) su PostgreSQL 997 contro 848; sulle altre basi le prime pagine erano le
  righe senza editore e non dicono nulla.
- **Che cosa ne viene**: `Fetch` non è una scorciatoia di velocità con la base in casa; vale una
  lettura coerente in una sola istruzione e un viaggio in meno, che conta solo se il viaggio costa
  (non provato: una base in rete). `OGGETTI.md` e il README della libreria ora lo dicono. Nella
  bottega l'elenco dei prodotti tiene `Fetch`: venti righe, differenza di un decimo di millisecondo.
- **Trovato misurando**: (1) `basedb` trova una colonna per nome rifacendo il minuscolo di ogni nome
  a ogni lettura (`TDbStatement.ColumnIndex`): è l'ipotesi sul costo di `Fetch`, non verificata;
  (2) `TOrmBasedb` senza `Close` lascia aperte le istruzioni preparate: il programma di misura si è
  fermato su MySQL a 16 382 (difetto del programma, ma è una trappola per chi usa la libreria da
  sola). Tutti e due in `NEXT_SESSION.md`; nessuno toccato.

## 2026-12-26 — Hibernate, tappa H3d: l'elenco dei prodotti dell'area sul DAO generico

Chiude H3. Era la O5 rimandata: l'elenco dell'area si ordina anche per categoria, e senza criteri
attraverso i legami non poteva stare sul DAO generico.

- **Bottega**: `TProdottoRiga` (`models/prodottorigamodel.pas`) è la riga della tabella `prodotti`
  con poche colonne e `Reference('Categoria', 'CategoriaId')`; `TProdottoRigaDao` non ha SQL:
  `Fetch('Categoria')` e `FindForTable`. Una lettura per il conto e una per la pagina, con la
  categoria di ogni riga. `TAdminProdottiController.Elenco` usa lui; `TProdotto` e `TProdottoDao`
  restano per il negozio (prezzo in vigore calcolato, più venduti) e per scrivere.
- **Motore**: `TPspEntityDao.SortProperty(Colonna)`, da ridefinire: quale proprietà ordina le righe
  quando chi guarda sceglie una colonna della tabella. Così l'indirizzo resta `?o=categoria` e il DAO
  dice `'Categoria.Nome'`.
- **Una differenza voluta nelle risposte registrate** (`tests/attese/bottega/scambio.txt`, una riga:
  la pagina dell'elenco ordinata per prezzo). Prima l'ordine seguiva il prezzo in vigore (con
  l'offerta) mentre la colonna mostra il prezzo di listino: i prezzi apparivano fuori ordine (39, 29,
  29, 34, 28…). Ora segue il prezzo mostrato (33, 32, 29, 29, 28…). Letta riga per riga: stesse
  colonne, stesso formato, cambia solo l'ordine. Da confermare dall'utente (`NEXT_SESSION.md`).
- **Verifiche**: 304 + 22 sulle tre basi; prove dal vivo 210, 10 e **271** (due nuove: l'ordine per
  categoria nei due versi, il prezzo più basso in cima; nella seconda avevo scritto io un'attesa
  sbagliata, 9,00 € invece di 3,50 €: controllato nei dati dimostrativi, 350 è il minimo); risposte
  registrate 234 dopo la nuova registrazione.
- Non provato: l'elenco con un prodotto senza categoria (la `left join` lo mostra con la cella
  vuota; prima, con la `join`, spariva); la velocità dell'elenco.

## 2026-12-26 — Hibernate, tappa H3c: «o» e proiezioni

Nella libreria (`pasbernate` `b099143`), poi qui col commit fissato.

- **«o»**: `Esempio.AnyOf(TPspExample.Create(nil).WhereText(…).WhereText(…))`: un gruppo di
  alternative fra parentesi, che è una condizione in più fra le altre (`(a or b) and c`). È la
  `disjunction` di Hibernate. Il gruppo porta solo criteri (anche attraverso un legame) e il suo
  `IgnoreCase`; un gruppo vuoto non aggiunge nulla (come fa Hibernate: serve ai moduli di ricerca che
  lo riempiono secondo ciò che arriva); un gruppo con esempio, ordine, `Fetch` o altri gruppi è rifiutato.
- **Proiezioni**: `CountBy(Esempio, 'Categoria.Nome', Conti)` (un `group by`: valore, quante righe;
  le righe senza valore per prime su ogni base, perché PostgreSQL e MySQL non sono d'accordo su dove
  mettere i NULL), `SumOf` (intero) e `SumFloatOf`. Nel DAO dei siti sono metodi di
  `TPspEntityDao`; `TPspCount` è la riga di un conto.
- **Verifiche**: libreria 15 test su SQLite e sui tre server (le somme tornano come decimali su
  MySQL e PostgreSQL: lette bene); qui 304 + 22 sulle tre basi, prove dal vivo 210, 10, 269, risposte
  registrate 234.
- Non fatto: minimo, massimo, media; gruppi dentro i gruppi; `TPspCount` non è un oggetto delle
  viste (un controller ne fa ciò che la vista deve vedere).

## 2026-12-26 — Hibernate, tappa H3b: `Fetch`

Nella libreria (`pasbernate` `ebbef6c`), poi qui col commit fissato.

- **Che cosa c'è**: `TPspExample.Create(nil).Fetch('Categoria')`: la tabella dell'oggetto legato è unita
  e le sue colonne sono lette nella stessa istruzione (`t1.nome as t1_nome`); ogni riga trovata ha il
  suo legato. È il «join fetch» di Hibernate: una lettura invece di due (`LoadReferences` ne faceva
  una seconda con `in`). Criteri, ordine e `Fetch` sullo stesso legame usano una sola unione.
- **Scelte**: fra oggetti staccati ognuno riceve un legato suo; nella sessione (`Query`) lo stesso
  oggetto per lo stesso legato, quello che la sessione già gestisce. Un oggetto che la sessione aveva
  già e a cui nel frattempo è stato cambiato il legame tiene ciò che ha. `FindFirst` porta il legato
  nell'oggetto dato. Una lista non si legge così (le righe si moltiplicherebbero e le pagine
  salterebbero): resta `LoadChildrenOf`, e `Fetch('Lista')` è rifiutato.
- **Verifiche**: libreria 15 test su SQLite e sui tre server; qui 304 + 22 sulle tre basi (prova in
  `orm.tests.pas`), prove dal vivo 210, 10, 269, risposte registrate 234.
- Non provato: che l'istruzione sia davvero una sola non lo conta nessun test (lo dice il codice: non
  c'è una seconda lettura); la velocità rispetto a `LoadReferences`.

## 2026-12-26 — Hibernate, tappa H3a: criteri e ordine attraverso un legame

La prima tappa fatta dentro la libreria (`pasbernate` `667ffbb`), poi portata qui col commit fissato.

- **Che cosa c'è**: in un criterio o nell'ordine il nome può essere `Legame.Proprietà`
  (`WhereText('Categoria.Nome', pcEqual, 'Tè')`, `OrderBy('Categoria.Nome')`). La tabella dell'oggetto
  legato (`Reference`) è unita con una `left join` e le colonne prendono un alias (`t0`, `t1`). È
  l'alias su un'associazione dei criteri di Hibernate, a un livello.
- **Scelte**: `left join`, così chi non ha il legato resta nell'elenco (e `WhereNull('Categoria.Nome')`
  lo trova); un legame solo (`A.B.C` rifiutato con un messaggio suo); non attraverso una lista (darebbe
  righe doppie). Una ricerca che non nomina legami scrive l'istruzione di sempre, senza alias: per chi
  c'era già non cambia nulla. Valgono conti, pagine, `Query` della sessione e l'ordine dato da fuori
  (`FindSorted`, quindi le intestazioni di una tabella).
- **Trovato strada facendo**: nella libreria la parola «ordinamento» dei messaggi era rimasta fissa in
  italiano; ora viene dai testi (`word-order`), e qui resta «ordinamento».
- **Verifiche**: libreria 15 test su SQLite e sui tre server; qui 304 + 22 sulle tre basi (una prova
  nuova in `orm.tests.pas`, coi tre messaggi nuovi in italiano), prove dal vivo e risposte registrate
  uguali. Al primo giro è caduta la verifica di memoria dei caricamenti (+3 020 kB contro 3 000): è
  quella che cade una volta su quaranta (`NEXT_SESSION.md`), i caricamenti non passano dall'ORM; al
  secondo giro 210 su 210. Soglia non toccata.
- Non misurata la velocità: le ricerche senza legami compongono lo stesso SQL di prima.

## 2026-12-26 — ORM in una libreria, tappa E4: il motore sopra `pasbernate`

L'estrazione è finita: nel motore non c'è più una copia dell'ORM.

- **Tolti** `ormcore.pas` e `ormmeta.pas`. `psporm.pas` usa `pasbernate.core`, `.meta`, `.faults`;
  `pspmapping.pas` è diventato lo strato dei nomi (`TPspMapping` è `TOrmMapping`) e porta i testi
  italiani dei messaggi della libreria (`TPspOrmTexts`, dato a `OrmUseTexts` all'avvio dell'unità): i
  siti leggono gli stessi messaggi di prima, parola per parola (lo dicono i test, non toccati).
- **Strumenti**: `PASBERNATE_REPO` e `PASBERNATE_COMMIT` in `toolchain.version`, il blocco in
  `toolchain.sh` (dopo `basedb`; `PASBERNATE_SRC` per lavorarci), la dipendenza nei sei `project.xml`.
  Le librerie sono sette.
- **Verifiche**, senza `PASBERNATE_SRC` (cioè con la libreria scaricata al commit fissato): 304 + 22
  test sulle tre basi, prove dal vivo 210, 10 e 269, risposte registrate 234; i 14 test della libreria
  sui tre server.
- Non misurata di nuovo la velocità: il codice che gira è quello di E1 (misurato uguale a prima), più
  la composizione dei messaggi, che avviene solo negli errori.
- Da qui una correzione all'ORM si fa nella libreria: push, `PASBERNATE_COMMIT` nuovo, le tre prove
  senza `PASBERNATE_SRC`. Un messaggio nuovo della libreria va aggiunto a `TPspOrmTexts`.

## 2026-12-26 — ORM in una libreria, tappa E3: il generatore dei descrittori

Tutto nel repository `pasbernate` (commit `f16d15e`); qui cambiano solo i documenti.

- **`pasbernate.generator`**: legge le unità di un programma, trova nella parte `interface` le classi
  che hanno un metodo `Mapping` (è l'`@Entity` della libreria; con `--all` tutte) e scrive un'unità coi
  loro descrittori, che si registrano da soli all'avvio (`OrmClasses()`, l'elenco predefinito: chi non
  ha un registro suo non deve scrivere altro). Diventano proprietà i campi e le proprietà delle
  sezioni `public` e `published`, ereditati compresi; un membro di un tipo che non sta in una colonna
  è lasciato fuori; una proprietà senza `write` è calcolata.
- **Il programma** è `tools/descriptors` (`pasbernate-descriptors --unit=… --output=… file…`); **il
  plugin** è lo stesso `pasbuild-generate` di questo progetto, copiato là: non aveva nulla di nostro
  dentro, ed è fatto per questo.
- `TOrmEntityDao.CreateFor(Database, 'TAutore')`: un DAO per una classe descritta senza scrivere la
  sua classe.
- **Test**: 14. Ciò che il generatore scrive da `shelf.pas` è il file che sta nel repository (provato
  che il confronto morde: cambiando una riga del file il test fallisce), e con quei descrittori si
  scrive e si rilegge su SQLite con la cascata.
- Non provato: i quattro test nuovi sui tre server (usano SQLite); il generatore su sorgenti veri
  diversi da quelli dei test. Il generatore del motore (`pspbeangen`) resta il suo: descrive le classi
  anche alle pagine, e a E4 passerà alla libreria i suoi descrittori.

## 2026-12-26 — ORM in una libreria, tappa E2: nasce `pasbernate`

Il nome l'ha scelto l'utente: `pasbernate`, perché chi conosce Hibernate capisca dal nome (come
NHibernate). Repository pubblico `francescotinti/pasbernate`, sorgenti in `~/IdeaProjects/pasbernate`.

- **Che cosa c'è**: `pasbernate.core` (da `ormcore`; il DAO si chiama `TOrmDao`), `pasbernate.meta`
  (da `ormmeta`), `pasbernate.mapping` (da `pspmapping`: `TOrmMapping`, `OrmDeclareMapping`),
  `pasbernate.faults` e `pasbernate.basedb`, nuove. Commenti tradotti in inglese da un aiutante; che il
  codice fosse rimasto identico è stato controllato togliendo i commenti e confrontando.
- **Errori con codice e parti**: i 43 messaggi italiani sono diventati `OrmFault('key-not-writable',
  [Classe, Chiave])`; il testo inglese lo compone la libreria, e chi la ospita può dare i suoi testi
  (`OrmUseTexts`). I testi italiani, ricavati dagli originali con lo stesso codice, sono in
  `tools/pasbernate-italiano.json`: serviranno a E4 perché i siti leggano gli stessi messaggi di oggi.
- **`TOrmBasedb`**: la porta verso la base sopra le connessioni di `basedb`, per chi non ha una
  sessione dei dati sua: un'istruzione alla volta, date mai assegnate come NULL, `Transact` (la sessione
  scrive prima della conferma e dimentica dopo un annullamento), errori `EOrmData`,
  `EOrmDuplicateKey`, `EOrmNotFound`.
- **Test**: 10, con due classi descritte a mano (autori e libri): piano, errori, CRUD, ricerca per
  esempio, legami, sessione, cascata; su SQLite e, con `PASBERNATE_TEST_PG`, `…_MYSQL`, `…_MYSQL8`,
  sui tre server (provato che girano davvero: con un indirizzo sbagliato il test fallisce).
- **README**: una tabella «in Hibernate → qui» in cima, e ciò che manca detto chiaro.
- Non fatto qui: il generatore dei descrittori (E3) e il motore sopra la libreria (E4): fino ad
  allora il motore usa ancora `ormcore.pas`, e le due copie vanno tenute uguali.
- Da sapere: in Blaise `Testo + Modello[Indice]` non compila («Left operand of '+' must be numeric»):
  `Copy(Modello, Indice, 1)`.

## 2026-12-26 — ORM in una libreria, tappa E1: il nucleo separato dal motore

L'utente vuole l'ORM in una libreria sua, come le altre («mattoncini» per i progetti in Blaise), prima di
H3; il nome è da scegliere fra `ormdb` e `pasbernate`. E1 è la parte che si fa qui dentro: dividere
`psporm.pas` senza cambiare nulla per i siti.

- **`ormcore.pas`**: tutto l'ORM (piano, ricerca per esempio, sessione, cascata), che ora non nomina
  più `pspbean`, `pspscript`, `pspdb`, `pspdao`, `psptable`. Usa solo `pspmapping` e `ormmeta`.
- **`ormmeta.pas`**, il confine: `TOrmClass` (il descrittore di una classe: Blaise non ha riflessione,
  quindi qualcuno deve dire quali proprietà ci sono e come si leggono), `TOrmDatabase` (la porta verso
  la base: un'istruzione, i parametri, la riga corrente, gli errori nella forma di chi ospita),
  `TOrmValue` (un valore col suo tipo, al posto di quello dell'interprete).
- **`psporm.pas`** resta, sottile: `TPspOrmClass` descrive al nucleo le classi del generatore (creata
  una volta per classe, tenuta in `TPspBeanClass.Persistence`), `TPspOrmDatabase` è la sessione dei
  dati della richiesta, `TPspEntityDao` passa ogni metodo al DAO del nucleo. I nomi di sempre
  (`TPspExample`, `TPspEntityPlan`, `EPspMapping`, `pcEqual`…) sono alias di quelli del nucleo:
  Blaise li accetta (provato con un programma a parte: alias di classe, di enumerazione, di eccezione
  in `on E:`, costanti che rinominano i valori di un'enumerazione).
- `FindForTable` resta nel motore (conosce `TPspTable`): il nucleo offre `FindSorted`.
- Siti e test non cambiano di una riga: 304 test sulle tre basi, prove dal vivo e risposte registrate
  uguali.
- **Velocità** (stessa misura di H2d, programma di prima e di adesso a giri alternati): home 1 928 e
  1 933 richieste al secondo, categoria 5 038 e 5 001, pagina di un prodotto 7 527 e 7 588. Ogni
  proprietà letta o scritta passa da una conversione in più (dal valore dell'interprete a quello del
  nucleo): non si vede.
- Da sapere: in Blaise `FOwner.ClassName` su un campo `[Unretained]` di una classe dichiarata in
  avanti non compila («Type 'FOwner' has no field 'ClassName'»): `TObject(FOwner).ClassName`.

## 2026-12-26 — Hibernate, tappa H2d: la bottega scrive dalla sessione

- **Utenti**: `CambiaParola`, `SegnaAccesso`, `Aggiorna`, `ImpostaEmail` prendono l'utente con `Find`,
  cambiano la proprietà e chiamano `Flush`: in `TUtenteDao` non c'è più SQL. Un indirizzo di posta già
  di un altro: `Flush` solleva `EPspDuplicateKey` e l'oggetto col valore rifiutato esce dalla sessione
  (`Evict`). La versione ora è «letta + 1» e non più `versione + 1` nell'SQL: lo chiuderà H4.
- **Categorie**: `Sposta` scambia l'ordine di due oggetti seguiti dentro `InTransaction`; scrive la
  sessione alla conferma.
- **Caratteristiche di un prodotto**, l'esempio di cascata: la tabella c'era già (la pagina del prodotto
  la mostra), ma dall'area non si cambiava. `TSchedaTecnica` (il prodotto visto come padrone della
  lista `Voci`, `public`) e `TCaratteristica` sono dichiarate nel file del sito con
  `cascade="save" orphans="delete"`; `TSchedaTecnicaDao.Scrivi` cambia la lista dentro una
  transazione e non contiene SQL. Nel modulo del prodotto una casella, una caratteristica per riga
  («Materiale: ferro»); un campo nascosto dice che il modulo le portava, così chi salva senza quel
  campo (le API, le prove) non le cancella. Tre verifiche nuove nella prova della bottega (269).
- **Velocità** (`ab -k -c 8`, senza `--dev`, basi in `/dev/shm`, sei giri da 8 000 richieste): la home
  1 967 richieste al secondo prima di H2 (`a22a346`), 1 903 col motore di H2c e il sito di prima,
  1 924 adesso; la pagina di un prodotto 7 685 e 7 749, la categoria 5 034 e 5 018. Tre build, differenze
  entro il 3% e non in fila: non attribuibili alla sessione (una pagina che non la usa esegue in più
  un confronto con `nil` a fine richiesta). Non misurato con 1 e 4 thread.
- **Non provato**: l'avviso con `--dev` per i cambi non scritti a fine richiesta non ha una prova
  automatica (nessun sito d'esempio ne lascia).

## 2026-12-26 — Hibernate, tappa H2c: la cascata

- **`cascade` e `orphans`** su `Children` e `Reference`, nella classe (`Into.Cascade`,
  `Into.DeleteOrphans`) e nel file del sito (attributi di `<children>` e `<reference>`). All'inizio di
  ogni `Flush`, e subito in `Persist`, la sessione passa i legami con cascata dei suoi oggetti: gli
  elementi di una lista ricevono la chiave dell'oggetto, i nuovi nascono, gli staccati si riscrivono;
  con `orphans="delete"` le righe degli elementi tolti vanno via; con `all` togliere l'oggetto toglie
  le righe della lista con una sola istruzione. Un `Reference` dà la sua chiave al legame.
- **Liste note.** Una lista si scrive solo se la sessione sa che cosa c'è nella base (caricata con
  `LoadChildren` su un oggetto seguito, o di un oggetto nato con `Persist`): altrimenti una lista
  vuota perché mai caricata sembrerebbe svuotata, e con gli orfani cancellerebbe tutto.
- **Scelte**: per un `Reference` la cascata è solo `save`; `orphans` vuole `cascade`.
- **Oggetti e liste `public`** (rimandati da H1): il generatore li descrive come legami «hidden»
  (`PspBeanPersistentNested`); pagine, JSON e richieste continuano a vedere solo quelli published.
  Solo fra oggetti semplici: le proprietà `public` che iniettano DAO e servizi restano fuori.
  `Save` è diventato una funzione dell'unità (`InsertRow`) che la sessione usa per le altre classi.
- **Verifiche**: 304 test coi tre server (nuovo `CascadeReachesTheLinked`), `testbeansgen.pas` rifatto.

## 2026-12-26 — Hibernate, tappa H2b: la sessione scrive ciò che cambia

- **Com'era e com'è.** Di ogni oggetto seguito la sessione tiene il valore di ogni colonna, come testo,
  preso alla lettura (`TPspTracked.Snapshot`). `Flush` confronta e scrive una `update` per oggetto con
  le sole colonne cambiate; poi toglie le righe segnate da `Remove`, dall'ultima seguita. `Persist`
  scrive subito (è `Save`) e da lì segue l'oggetto.
- **Quando.** `Flush()` e la fine di `InTransaction`: `TPspDbSession.Commit` avvisa ciò che ha
  attaccato (`TPspDbAttachment.BeforeCommit`, classe nuova in `pspdb.pas`: lo strato dei dati non
  conosce l'ORM), `Rollback` lo avvisa dopo (`AfterRollback`: la sessione dimentica tutto). Mai a fine
  richiesta: con `--dev` il motore scrive un avviso (logger `psp.orm`) se restano cambi non scritti.
- **Prima di una ricerca**, solo dentro una transazione (la nota dell'agente a lato: fuori, una ricerca
  dopo un modulo rifiutato scriverebbe i valori rifiutati). `TPspDbSession.InTransaction(Conn)` è nuova.
- **MySQL** dice zero righe toccate anche quando i valori sono gli stessi: per dire «la riga non c'è
  più» `Flush` la cerca con una seconda lettura, solo in quel caso.
- **Verifiche**: 303 test coi tre server (nuovo `FlushWritesWhatChanged`). L'avviso con `--dev` non ha
  ancora una prova sua: la avrà con la bottega (H2d).

## 2026-12-26 — Hibernate, tappa H2a: la sessione, identità

Piano H2 (la sessione) approvato in quattro parti, con quattro scelte: la porta è il DAO; si scrive con
`Flush()` e alla fine di `InTransaction`, mai a fine richiesta (un modulo rifiutato non deve finire
nella base); `Flush` da solo prima di una ricerca; i metodi di oggi restano. Una nota dell'agente a
lato ha fatto vedere che le scelte 2 e 3 si contraddicevano (una ricerca dopo un modulo rifiutato
avrebbe scritto i valori rifiutati): il `Flush` prima di una ricerca varrà solo dentro
`InTransaction`, come in Hibernate. Da confermare dall'utente.

- **`TPspEntitySession`** (`psporm.pas`): gli oggetti seguiti, uno per classe e chiave. Sta attaccata
  alla sessione dei dati (`TPspDbSession.Attachment`, campo nuovo, lasciato andare da `Finish`): i DAO
  di una richiesta la condividono, e non passa ad altre.
- **Nel DAO**: `Find`, `Require`, `Query`, `QuerySome`, `QueryFirst`, `Refresh`, `Evict`,
  `Contains`, `Clear`. Una ricerca non rilegge una riga già seguita. `Refresh` legge in un oggetto
  nuovo e riporta colonna per colonna, così una colonna NULL non lascia il valore di prima.
- **I legati** di un oggetto seguito sono gli oggetti della sessione (lo stesso reparto per tutti i suoi
  articoli); fra oggetti staccati resta una copia per ciascuno, come prima.
- **Verifiche**: 302 test coi tre server (nuovo `TheSameRowIsTheSameObject`), prove dal vivo e risposte
  registrate.

## 2026-12-26 — Hibernate, tappa H1c: gli utenti della bottega mappati in XML

- **`TUtente`** è un'entità senza cambiare una riga della classe (solo il commento): impronta, attivo,
  date e versione erano già proprietà `public`. La mappatura sta tutta in `context.xml`, alla maniera
  di un file hbm: `<entity class="TUtente" table="utenti" db="bottega" auto="false">` con `<id>` e nove
  `<property>` (`Email` e `Versione` con `empty-null`: l'unicità della posta non vale fra i vuoti). `Permesso`, che decide la
  guardia, non è elencata e non è una colonna.
- **`TUtenteDao`** deriva da `TPspEntityDao`: `PerId`, `PerNome`, `PerEmail`, `Elenco`, `Quanti`,
  `AmministratoriAttivi`, `Crea` senza SQL. `PerNome` e `PerEmail` usano un criterio e non un esempio
  (un nome vuoto deve trovare nessuno, non tutti). Si legge in un oggetto nuovo e si riporta in quello
  di chi chiama: `Get` lascia com'è una proprietà la cui colonna è NULL, e l'oggetto di chi chiama può
  essere già pieno (la posta tolta sarebbe rimasta).
- **Restano SQL scritto** `CambiaParola`, `SegnaAccesso`, `Aggiorna`, `ImpostaEmail`: scritture di una
  o due colonne; un `Update` della riga intera da un oggetto letto prima potrebbe rimettere un'impronta
  vecchia. Lo risolvono la sessione (H2) e le versioni (H4).
- **Le risposte registrate hanno fermato una differenza**: la riga di un utente nuovo nasceva con
  `versione` 0 invece che NULL (`tests/attese/bottega/base.txt`). Non voluta: `Versione` ha
  `empty-null="true"` come `Email`, e la riga nasce uguale a prima (`ultimo_accesso` NULL perché una
  data mai assegnata si scrive NULL).
- **La verifica di memoria dei caricamenti è fallita ancora una volta** nel giro di controllo (da 37 532
  a 42 068 kB: +4 536, soglia 3 000). Non ritarata; misurata su venti giri per parte. Col programma di
  H1: 388, 1404, 8, 8, 2032, 772, 12, 2424, 12, 1040, 1400, 400, 392, 20, 1992, 772, 8, 12, 12, 392. Col
  programma di prima di H1 (`c12c7fc`, in una cartella a parte): 16, 1408, 768, 12, 384, 8, 24, 4, 12,
  780, 780, 780, 408, 1012, 20, 1168, 8, 4, 400, 1016. Stessa mediana (circa 400), coda un po' più lunga
  nei venti di adesso ma dentro ciò che si era già visto il 2026-12-25 (fino a 2 024, una volta 3 416).
  H1 non tocca i caricamenti. Resta una decisione dell'utente (`NEXT_SESSION.md`).
- **Verifiche**: 301 test coi tre server, prove dal vivo 210, 10, 266 senza cambiare un'attesa, risposte
  registrate 234.

## 2026-12-26 — Hibernate, tappa H1b: l'ORM usa le proprietà conservate; `<id>`, `<property>`, `auto="false"`

- **`psporm`** costruisce il piano di una classe dalle published più quelle della sezione `public`
  (`PspBeanPersistent`) e le legge e scrive con `PspBeanLoad`/`PspBeanStore`: `Get`, `Save`, `Update`,
  esempio, criteri e ordine valgono per tutte e due. **`MapRow`** (`pspdao`) riempie anche loro.
- **Alla maniera dei file hbm** (domanda dell'utente: «non potremmo mappare attraverso XML le colonne
  di ogni entità?»): l'XML c'era già da O1 (`<entity>`, `<column>`); ora ha anche i nomi di Hibernate,
  `<id name column>` e `<property name column empty-null>`, e `auto="false"`: sono colonne solo la
  chiave e le proprietà elencate. Nel metodo `Mapping`: `OnlyListed()`, e `Column('Nome')` senza il
  nome della colonna per elencare. Ciò che l'XML non può fare è l'accesso al campo: Hibernate usa la
  riflessione, qui serve il codice del generatore (H1a).
- Messaggi cambiati: «non ha una proprietà «X» da conservare», «la chiave … non è una proprietà
  scrivibile» (non più «published»).
- **Verifiche**: 301 test coi tre server (nuovo `StoredButNotShown` in `orm.tests.pas`: salva, rilegge,
  cambia, cerca per esempio, per criterio, ordina, `MapRow`, solo l'elencato; e il file del sito),
  prove dal vivo 210, 10, 266, risposte registrate 234.

## 2026-12-26 — Hibernate, tappa H1a: proprietà conservate ma non mostrate, generatore e motore

L'utente ha detto l'obiettivo: un piccolo Hibernate in Pascal. Tappe H1–H6 approvate; H1 in tre parti.

- **Il problema**: il generatore teneva solo la sezione `published`, e pagine, JSON, moduli e ORM
  leggevano lo stesso elenco: «conservare» e «mostrare» erano la stessa cosa (`TUtente` non poteva
  essere un'entità senza pubblicare l'impronta della parola d'ordine).
- **Il generatore** legge anche le proprietà della sezione `public` degli oggetti del sito: quelle con
  `read` e `write` e un tipo che sta in una colonna (numeri, testo, Boolean, date). Le altre forme
  (sola lettura, liste, indici, tipi sconosciuti) si saltano senza errore. Per le classi che ne hanno
  scrive tre metodi in più (`Stored`, `StoredGet`, `StoredSet`): un canale a parte.
- **`pspbean.pas`**: `PspBeanPersistent`, `PspBeanPersistentProperty`, `PspBeanLoad`, `PspBeanStore`,
  per chi conserva. `PspBeanProperties`, `PspBeanGet` e `PspBeanSet` non cambiano: pagine, `PspJsonOf`,
  `TPspForm.CopyTo`, corpo JSON delle richieste e argomenti delle azioni non vedono nulla di nuovo.
- Blaise non ha riflessione: ciò che Hibernate fa a runtime (`access="field"`) qui lo scrive il
  generatore. La descrizione può stare in XML; l'accesso dev'essere codice compilato.
- **Verifiche**: 300 test (uno nuovo, `StoredButNotShown`: elenco, lettura e scrittura per nome, JSON,
  modulo, pagina), prove dal vivo 210, 10, 266, risposte registrate 234. `pspstdbeans.pas` non cambia;
  cambia `bottegabeans.pas` (le classi della bottega con proprietà `public`).

## 2026-12-26 — ORM, tappa O4: la bottega, a metà

- **Sul DAO generico**: `TCategoriaDao` (da `TPspEntityDao`: `Carica`, `Trova`, `Crea`, `Aggiorna` senza
  SQL; restano scritti «togli solo se è vuota» e lo scambio di posto) e `TAppLogDao` (la pagina di
  `/admin/errori` è una ricerca per esempio con `FindForTable`; classe nuova `TAppLog`). `TCategoria` ha
  una proprietà in più, `Ordine`. La tabella la dice la classe, la base il file del sito (`<entity class
  db>`): i due modi insieme.
- **Il generatore** riconosce `TPspEntityDao` come DAO (un `<bean>` del file del sito); ciò che scrive per
  i test non cambia.
- **Non spostati**, contro il piano approvato (che nominava categorie, utenti e prodotti): `TUtenteDao`,
  perché l'impronta della parola d'ordine in `TUtente` apposta non è published e il DAO generico vede solo
  le proprietà published (pubblicarla la darebbe alle viste e a `PspJsonOf`); `TProdottoDao`, perché
  `TProdotto` è un modello per le viste (prezzo in vigore, nome della categoria da un'unione) e l'elenco
  dell'area si ordina per categoria. Le strade sono in `NEXT_SESSION.md`: decide l'utente.
- **Il controllo all'avvio provato dal vivo**: con `<column property="Nome" name="titolo"/>` la bottega non
  parte (uscita 2): «TCategoria: la tabella categorie della base «bottega» non corrisponde alla classe
  (colonne attese: id, ordine, slug, titolo, descrizione): DB: no such column: titolo».
- **Verifiche**: 299 test (coi tre server), prove dal vivo 210, 10, 266 senza cambiare un'attesa, risposte
  registrate 234.

## 2026-12-26 — ORM, tappa O3: associazioni

- **Dichiarate nella mappatura** (`pspmapping.pas`): `Reference(Proprietà, Legame)` per un oggetto legato
  (molti a uno), `Children(Proprietà, Legame, Ordine)` per una lista (uno a molti); nel file del sito
  `<reference>` e `<children>` dentro `<entity>`. Le proprietà sono quelle che il generatore già descrive
  come oggetto o lista (`TPspNestedProperty`): nulla di nuovo nel generatore.
- **Caricate solo su richiesta** (`psporm.pas`): `LoadReference`, `LoadChildren`, e per un elenco intero
  `LoadReferences`, `LoadChildrenOf` con una lettura sola (`in (…)` a 200 chiavi per volta), invece di
  una per riga. Ogni oggetto riceve una copia sua del legato; una lista già piena non si ricarica.
- **Controlli**: la proprietà dev'essere un oggetto o una lista scrivibile, il legame una colonna intera
  (della classe per `Reference`, dell'altra per `Children`), l'altra classe deve avere una tabella.
  Ciò che riguarda l'altra classe si guarda dopo (`PspCheckLinks`: due classi possono nominarsi a
  vicenda), al primo caricamento e all'avvio del server.
- **Test**: `LinkedRows` (anche 450 chiavi, tre letture) e `LinksThatDoNotStand`; classi di prova
  `TArticoloLegato` e `TReparto`. 299 test, anche sui tre server.

## 2026-12-25 — ORM, tappa O2: ricerca per esempio, ordinamento, pagine

- **`TPspExample`** (`psporm.pas`): un oggetto della classe coi valori cercati; `Contains`, `StartsWith`,
  `IgnoreCase`, `Exclude`, i criteri aggiunti (`WhereInteger`, `WhereText`, `WhereFloat`, `WhereBoolean`,
  `WhereDate`, `WhereDateTime`, `WhereNull`, `WhereNotNull`, con `TPspCompare`), `OrderBy`,
  `OrderByDescending`. Zero, vuoto, falso e data mai assegnata non filtrano (scelta approvata); con la
  chiave nell'esempio conta solo quella (come in bshd5).
- **Nel DAO**: `FindFiltered`, `FindSome` (salta e prendi), `FindFirst`, `CountFiltered`, `FindForTable`
  (totale, ordine scelto da chi guarda e pagina di una `TPspTable`), `DefaultOrder` da ridefinire. In
  fondo a ogni ordine va la chiave, perché le pagine non si scambino le righe.
- **«Contiene» senza `like`**: `%` e `_` nel testo cercato sarebbero jolly, e la clausola `escape` non
  accetta ovunque un parametro (e un apice nell'SQL il motore lo rifiuta). Ogni base ha la sua funzione:
  `instr` (SQLite), `strpos` (PostgreSQL), `locate` (MySQL); la base si riconosce da `Connection().Kind`.
- **MySQL non bada a maiuscole** di suo: un'attesa del test («orzo» non trova «Orzo») era vera solo sulle
  altre due basi. Corretta l'attesa, detto nei documenti.
- **`TPspTable.Choose(Colonna, Decrescente, Pagina)`**: ordinamento e pagina senza leggere la richiesta
  (un'API, un lavoro; serviva al test).
- **Test**: `RowsByExample` in `orm.tests.pas`. 297 test, anche sui tre server.
- **Una verifica di memoria fallita una volta** nelle prove del server («memoria dopo 2000 caricamenti da
  200 kB»: da 38 860 a 42 276 kB, +3 416 contro una soglia di 3 000). Non ritarata: misurata venti giri col
  programma di questa tappa e venti con quello di O1 (`c428b80`, in una cartella a parte). O2: 208, 404,
  16, 20, 1224, 4, 388, 20, 4, 20, 12, 204, 1556, −380, 800, 8, 16, 28, 768, 2024. O1: 792, 400, 24, 784,
  396, 1788, 20, 8, 1980, 12, 16, 12, 408, 788, 416, 1016, 16, 12, 8, 8. Stessa distribuzione, con una
  coda che arriva a 2 000: il fallimento è quella coda, non questa tappa (che i caricamenti non li
  tocca). Al secondo giro le prove passano. Se la soglia è stretta lo decide l'utente.

## 2026-12-25 — ORM, tappa O1: mappatura e operazioni per chiave

Piano O1–O4 approvato dall'utente con quattro scelte: nel motore e non in una libreria nuova; la mappatura
dichiarata nei due modi delle regole (classe o file del sito); nell'esempio di ricerca zero e vuoto vogliono
dire «non filtrare»; forma a DAO come in openutils-bshd5 (letto prima di pianificare: se ne prendono le
idee, non il codice), non active record.

- **`pspmapping.pas`** (senza dipendenze dal motore): `TPspMapping` (`Table`, `Database`, `Key`, `Column`,
  `Skip`, `EmptyIsNull`), il registro delle dichiarazioni del file del sito, `PspColumnName`
  (`PrezzoCent` → `prezzo_cent`, `IVAEstera` → `iva_estera`), `PspIsSqlName`.
- **`psporm.pas`**: `TPspEntityDao` (da `TPspDao`) con `Get`, `Load`, `Exists`, `Count`, `FindAll`, `Save`,
  `Update`, `SaveOrUpdate`, `Delete`; `PspEntityPlan` controlla la dichiarazione (`EPspMapping`);
  `PspMappingProblem` la prova contro la base, e `pspdmain.pas` lo chiama all'avvio dopo le migrazioni.
- **`TPspBean.Mapping`** (virtuale, vuoto) e l'elemento **`<entity>`** del file del sito, con `<column>` e
  `<skip>`; il file vince sulla classe, cosa per cosa.
- **NULL** (nota di un agente a lato, accolta in questa tappa): una colonna NULL si legge zero o vuoto, e
  `Update` l'avrebbe riscritta così; `EmptyIsNull` per proprietà fa scrivere NULL per zero, vuoto e falso.
  Serve alla bottega in O4 (`prodotti.prezzo_offerta`).
- **Interi a 64 bit**: `MapRow` leggeva gli interi con `FieldInt`, che come nelle pagine dà 32 bit: un
  `Int64` di 5 000 000 000 tornava 705 032 704. `FillProperty` (nuovo, usato da `MapRow` e dal DAO
  generico) legge il numero intero.
- **MySQL** conta zero righe se `update` non cambia nulla: `Update` allora guarda se la riga c'è.
- **Test**: `orm.tests.pas` (4 test: nomi, dichiarazioni che non stanno in piedi, righe per chiave, file
  del sito); classe di prova `TConsegna` (date, colonna col nome suo, proprietà esclusa). 296 test, anche
  su PostgreSQL, MariaDB e MySQL 8.
- **Non provato**: il controllo all'avvio dentro un server acceso (nessun sito ha ancora un'entità: arriva
  con la bottega in O4); è provata la funzione che il server chiama.

## 2026-12-25 — Blaise al ramo principale di oggi

- **Fissato** `6d6f9b6a` (90 commit dopo la v0.17.0; costanti, confronti fra interi con e senza segno,
  chiusure dei generici). Il programma della release basta a compilarlo: nessun `BLAISE_BRIDGE`.
- **Nessuna riga cambiata** nel progetto né nelle sei librerie. Passano: 292 test (anche coi tre server
  delle basi), prove dal vivo 210, 10, 266, risposte registrate 207 e 234 (un giro su tre con
  `errore-lenta.psp` di MySQL 8 fallita: il difetto noto di MySQL); `basedb` 28, `migrationsdb` 15,
  `authdb` 20, `validator` 71, `mailkit` 28; i programmi di `segnalazione/` non riproducono nulla
  (`deadline_crash` non rifatto).
- **`logkit` fallisce un test su 79** (`TestOtherFilesAreLeftAlone`: manca `app.log.2026-12-25`), cinque
  giri su sei. **Non è Blaise**: fallisce uguale col programma della release 0.17.0. Il test usa le date dal
  22 al 26 dicembre 2026 e oggi è il 25: la causa non è stata cercata (`NEXT_SESSION.md`).
- **Un errore mio**: la prova doveva restare in `~/.cache/psp-prova`, ma un `./build.sh clean` senza
  `PSP_TOOLS`, dopo aver cambiato `toolchain.version`, ha rifatto anche il compilatore di lavoro. Il
  confronto col vecchio si è fatto col programma della release scaricato. Annotato in `CLAUDE.md`.
- **Velocità non misurata** col compilatore nuovo.
- **La bozza per l'autore** (`~/.cache/psp/segnalazione-scala/BOZZA.md`) riscritta con le misure di oggi:
  il lucchetto a ogni oggetto liberato non c'è più dalla v0.17.0 (49 ns con un thread, 64 con sedici:
  prima 47 e 860), e con lui la dipendenza dalla posizione di `WeakMutex`; restano `TTcpConn.Read`
  (97 µs per 20 KB contro 0,3: `reads.pas`) e la domanda sulle stringhe condivise (13 ns con un thread,
  816 con sedici). Non inviata.

## 2026-12-25 — NEXT_SESSION.md accorciato

- `NEXT_SESSION.md` era arrivato a 1 090 righe, importate in ogni sessione da `CLAUDE.md`: ora tiene solo
  ciò che è aperto (che cosa si fa dopo, ciò che aspetta l'utente o una risposta da fuori, ciò che non è
  stato provato, l'elenco per Active Mind).
- Le note delle tappe finite sono passate, com'erano, in `doc/NOTE_TAPPE.md` (archivio, non si aggiorna).
- `CLAUDE.md`: due regole completate (bandiera nuova, elemento nuovo del file del sito), il comando dei
  soli test del motore.

## 2026-12-25 — Bottega: /admin da solo porta alla pagina del ruolo

- **Segnalato dall'utente**: entrato come amministratore, `/admin/` dava «Pagina non trovata».
  `/admin` non ha mai avuto una pagina (chi non era entrato veniva mandato all'accesso, chi era
  entrato riceveva il 404); non viene dalle tappe della cache.
- **Rimedio, nella bottega**: `TAdminCasaController` su `/admin` rimanda alla pagina del ruolo
  (`CasaDelRuolo`); `TAdminGuard` porta `/admin/` a `/admin`, perché per il dispatcher un
  indirizzo con la barra in fondo è un altro indirizzo (vale per ogni sito: non cambiato nel motore).
- **Provato**: una verifica nuova nella prova della bottega (266); l'attesa `scambio.txt` riscritta
  (`/admin`: da 404 a 302 verso `/admin/prodotti`).

## 2026-12-25 — Cache HTTP, tappa C4: compressione

- **nginx**: `deploy/nginx.conf` comprime (gzip, da 1 KB, `gzip_vary`); il commento dice di BREACH
  e di non accendere anche quella del server. Non provato con un nginx vero.
- **Server**: `--compress` (`pspserver.pas`, `CompressBody`): risposte 200 di testo oltre 1 KB, per
  chi manda `Accept-Encoding: gzip` (`PspAcceptsGzip`, `PspCompressibleType` in `pspcache.pas`);
  `Vary: Accept-Encoding`; il validatore di un file diventa debole. Un file si comprime una volta
  (64 copie in memoria, fino a 1 MB), una pagina a ogni richiesta. Gzip è quello di Blaise
  (`Compression.Gzip`), già usato da `logkit`.
- **Misure** (4 thread, `ab -k -c 16 -n 40000`, tre giri, con e senza l'opzione sullo stesso
  programma): foglio di stile di 8 KB 33 900 → 38 400 al secondo; pagina veloce di 5,7 KB
  (379 byte compressa) 14 200 → 9 900 (−30%); pagina lenta di 5 KB 240 → 236.
- **Un errore mio durante la tappa**: la prima verifica dal vivo usava una pagina di 444 byte,
  sotto la soglia; la prova l'ha detto («394 byte non è più corto di 394»).
- **Provato**: un test nuovo (292), una verifica nella prova del server (153, quindi 210).
- Il piano C1–C4 è finito.

## 2026-12-25 — Cache HTTP, tappa C3: pagine e controller già avuti

- **Controller**: `NotModified(Versione)` (`pspbean.pas`): la risposta parte con un `ETag` debole,
  impronta della versione; se chi chiede ce l'ha già, 304 e il controller esce prima del lavoro
  (lo `stale?` di Rails, `checkNotModified` di Spring).
- **File del sito**: `<etag path="/listino"/>` (`AddBodyETag`): le pagine e i controller sotto
  quell'indirizzo rispondono con l'impronta del corpo; il server confronta dopo che la pagina è
  girata. Non per le risposte con un cookie nuovo, né se c'è già un validatore.
- **Server**: un 304 deciso da una pagina o da un controller parte senza corpo né tipo; le risposte
  con un validatore e senza `Cache-Control` ricevono `private, no-cache`.
- **Rispetto al piano**: `NotModified` prende un testo, non anche una data; nessun sito d'esempio
  usa le due cose.
- **Provato**: un test nuovo (291) sul controller e sul registro, le attese del file del sito; una
  verifica nuova nella prova del server (152, quindi 209) con una pagina sotto `<etag>`.

## 2026-12-25 — Cache HTTP, tappa C2: durate dal file del sito e indirizzi con la versione

- **File del sito**: `<cache path="/foto" max-age="3600" [immutable="true"]/>` (`AddCache`, `FindCache` in
  `pspbean.pas`): la durata delle copie dei file serviti a quell'indirizzo e sotto, file della radice
  e file di `SendFile`; vince l'indirizzo più lungo; `max-age="0"` è «richiedi ogni volta».
- **`Server.Asset('stile.css')`**: l'indirizzo con la versione del file (`stile.css?v=16-18bcfe56800`:
  dimensione e data, cioè l'`ETag` senza virgolette). Chiesto con la versione che ha adesso, il file
  parte con `max-age=31536000, immutable`; con un'altra versione no. Così stile e script si tengono
  un anno senza regole da scrivere, e cambiano indirizzo quando cambiano.
- **Rispetto al piano**: la versione non è un'impronta del contenuto (non si legge il file a ogni
  pagina, non serve memoria condivisa fra le richieste); `<cache>` non vale per le pagine.
- **Bottega**: `testa.inc` e `piede.inc` chiamano `Server.Asset`. Le risposte registrate tolgono la
  versione prima del confronto (`?v=VERSIONE`), perché viene dalla data dei file.
- **Provato**: due test nuovi (290), le attese del file del sito nei test dei controller; una verifica
  nuova nella prova del server (151, quindi 208) su `tests/contesto/sito.xml`; una pagina nuova,
  `tests/pagine/risorse.psp`, fra le risposte registrate (207, 235 coi server delle basi e Redis).

## 2026-12-25 — Cache HTTP, tappa C1: validatori e 304 per i file

Piano approvato dall'utente il 2026-12-25 (C1–C4: file, durate dal file del sito, pagine e
controller, compressione).

- **Nel motore**: `pspcache.pas`, senza dipendenze (date di HTTP scritte e lette, `ETag` di un file da
  dimensione e ultima modifica, confronto con `If-None-Match` e `If-Modified-Since`). `pspserver`
  mette i validatori su ogni file statico e su ogni file di `Response.SendFile`, e a chi li rimanda
  risponde 304 senza leggere il file; `psphttp` non scrive `Content-Length` in un 304.
- **Scostamento dalla scelta approvata**, da confermare: il piano diceva «senza `<cache>` nessun
  `Cache-Control`: come oggi, più il 304». Le due metà non stanno insieme: con `Last-Modified` e senza
  `Cache-Control` un browser tiene la copia per un tempo che sceglie lui (di solito un decimo dell'età
  del file) senza chiedere, e uno stile cambiato resterebbe vecchio. Per restare «come oggi» i file
  partono con `Cache-Control: no-cache` (tieni la copia, chiedi ogni volta). Una pagina che ha
  già deciso (`Response.Expires`) non viene toccata.
- **Nota del side agent accolta**: nella prima stesura i file sotto `<protect>` e quelli di
  `SendFile` avevano `private, no-cache`, che avrebbe impedito a un proxy di tenere le foto pubbliche
  della bottega. `private` non serve: regole e pagina girano a ogni richiesta, prima del 304.
- **Provato**: cinque test nuovi (`cache.tests.pas`: 288 in tutto), con le date andata e ritorno e
  il server su un file che cambia; una verifica nuova nella prova del server (150, quindi 207): il
  304 su una connessione vera. Le risposte registrate dei file statici hanno una riga in più
  (`cache-control: no-cache`).
- **Non provato**: un browser vero e nginx davanti (che il 304 passi com'è); il guadagno sotto
  carico (un 304 risparmia la lettura del file, costa due `stat`: non misurato).
- **Confronto con gli altri**, chiesto dall'utente: `doc/CONFRONTO.md`, dieci punti contro Spring Boot,
  Rails, Django, Laravel, ASP.NET Core e Phoenix, da una ricerca sulle loro pagine ufficiali (le fonti
  sono lì, coi segni di ciò che è stato letto e di ciò che no).
- **In passata**: tolta da «Che cosa manca» di `TECNICO.md` la riga sulla posta senza TLS (c'è dal
  2026-12-23); in `ROADMAP.md` l'ORM non è più «se servirà»: si farà (utente, 2026-12-25).

## 2026-12-25 — Lavori in sottofondo, tappa L4: la bottega, le misure, lo stato

Il piano dei lavori in sottofondo è finito.

- **Nel motore**: le righe fallite della coda si elencano, si rimettono in coda (tentativi da capo) e
  si tolgono (`PspJobList`, `PspJobRequeue`, `PspJobDiscard` in `pspjobqueue.pas`; per i siti
  `PspQueuedJobs`, `PspQueueCount`, `PspRequeueJob`, `PspDiscardJob` in `pspjobs.pas`, sulla sessione
  della richiesta); `PspJobSummary` dice che cosa porta una riga (di una lettera destinatario e
  oggetto); `PspJobs()` è chi fa girare i lavori, con `Snapshot()` per chi li mostra.
- **Misure** (`/metrics`): `psp_jobs_running`, `psp_job_runs_total{job}`, `psp_job_failures_total{job}`,
  `psp_job_queue_rows{state}`. Le righe della coda le riconta ogni 5 secondi chi fa girare i lavori
  (due `count` nella sessione che già apre per guardare la coda): chi raccoglie le misure non tocca la base.
- **`/ready`**: controllo `jobs`, che non passa solo se la coda non si lascia leggere. Scelta: una
  riga fallita non rende il programma «non pronto» (toglierlo dal bilanciatore non la sistemerebbe, e
  fermerebbe il sito per una lettera non partita); l'allarme va sulla misura delle righe fallite.
- **Bottega**: due lavori nuovi, alle 03:45 il registro dell'area (ultime ventimila righe: prima lo
  faceva `Scrivi`, ogni duecento righe, dentro la richiesta) e alle 03:50 i token dell'API revocati o
  scaduti da trenta giorni (`PurgeTokens`, con `TAccesso` consegnato al lavoro come a un controller);
  `/admin/lavori` (solo amministratori, voce nel menu): lavori dichiarati con ultimo e prossimo giro,
  conti della coda, righe fallite coi pulsanti «Riprova» e «Togli», che lasciano una riga nel registro
  dell'area (gruppo `lavoro`).
- **Non fatto, rispetto al piano**: la pulizia dei valori monouso. `authdb` toglie già gli scaduti a
  ogni valore nuovo, e non ha un'istruzione per farlo da fuori: un lavoro avrebbe chiesto una versione
  nuova della libreria per togliere righe che spariscono comunque al primo recupero di parola.
- **Provato**: il test del motore sulle quattro basi (elenco, rimessa in coda, scarto, misure,
  istantanea); la bottega, 265 verifiche (4 nuove: la pagina, una riga fallita tolta, una rimessa in
  coda e ripresa subito da chi fa girare i lavori, solo l'amministratore; la prova delle pulizie ora
  fa girare ogni secondo tutte e tre, e guarda registri, registro dell'area e token). Le righe fallite
  della prova le scrive uno script nel file della base: farne fallire una davvero chiede un'ora di tentativi.
- Nei documenti il conto delle verifiche della bottega era rimasto a 260 dopo L3 (261 solo in
  `pasbuild-plugins.properties`): ora 265 ovunque.

## 2026-12-25 — Lavori in sottofondo, tappa L3: posta in coda e più programmi

- **`SendMailLater`** nei controller e nei lavori: la lettera è una riga della coda col nome `psp.mail`
  (del motore; un sito non lo può dichiarare né chiedere con `Enqueue`), scritta in un testo solo
  (`PspMailPack`: ogni parte con la sua lunghezza davanti) con HTML, risposta e copie. Chi fa girare i
  lavori la spedisce col `TPspMailer` di sempre; otto tentativi (30 secondi, poi il doppio: poco più di
  un'ora), poi resta fra le fallite.
- **Niente allegati in coda**: la riga sta in 32 KB (su MySQL `text` ne tiene 64). Chi li vuole scrive
  un lavoro in coda che li costruisce e chiama `SendMail`: per questo il contesto dei lavori ora sa
  preparare un messaggio (`MailHtml`, copie, allegati), cosa che in L1 non faceva. In L1 i documenti
  dicevano «`SendMail` da un lavoro», ma `TPspJob` non aveva il metodo: ora c'è.
- **Un lavoro a orario in un programma solo**: tabella `psp_job_runs` (lavoro, ultimo giro). Chi sta per
  fare un giro legge la riga e la cambia solo se è ancora quella letta (confronta e scambia), e solo se
  l'ultimo giro è più vecchio dell'intervallo (mezza giornata per `at`). Ne viene anche ciò che in L1
  era rimasto da decidere: un programma riavviato sa dell'ultimo giro. Vale per i siti con
  `<job-queue>`; gli altri restano com'erano.
- `TPspJobTableStep` crea ora anche `psp_job_runs`: un passo cambiato a un'ora dalla pubblicazione,
  quando nessun sito lo usava; l'avvio controlla che le due tabelle ci siano.
- **Bottega**: migrazione 015, `<job-queue db="bottega"/>`, conferma dell'ordine con `SendMailLater`.
  Le prove che fermavano il sito subito dopo l'ordine ora aspettano la lettera (prima era partita
  prima della risposta). Una verifica nuova (261): coi lavori spenti l'ordine lascia una riga e nessuna
  lettera; un secondo programma sulla stessa base la spedisce e toglie la riga.
- **Provato**: il test del motore esteso (283, sulle quattro basi); bottega 261 al primo giro; nelle
  risposte registrate cambia una riga sola (la migrazione 015 in `base.txt`), e le lettere sono le
  stesse di prima.
- **Un 503 che la coda ha fatto emergere**: la prova sotto carico della bottega, dopo 40 ordini, entra
  nell'area riservata mentre le 40 lettere partono (80 scritture in 0,3 secondi). Tre giri su sei
  `GET /admin/attiva` rispondeva 503 «database is locked», subito e non dopo i 2 secondi d'attesa.
  Causa: il DAO cerca l'utente (una riga) e l'istruzione resta sulla sua riga, quindi la connessione
  tiene il blocco di lettura di SQLite; il deposito del secondo fattore scrive poi sulla stessa
  connessione, e SQLite rifiuta all'istante chi vuole passare da lettura a scrittura mentre un altro
  aspetta di scrivere (aspettare sarebbe uno stallo). Provato chiudendo a forza la lettura: 0 su 6.
  Rimedio tenuto: `TPspDbStatement` (`pspdb.pas`) copiata una riga chiede subito quella dopo
  (`StepAhead`); se non c'è, l'istruzione è finita e il blocco è libero. Nessun cambio per chi scrive
  pagine. Dopo: 0 giri su 30 con la coda che si svuota durante l'ingresso e i caricamenti.
- **E un difetto della bottega venuto a galla col rimedio**: con la lettura avanti un caricamento su
  dodici ogni tanto era rifiutato («La foto non si legge»: 3 giri su 36; senza la lettura avanti 0 su
  24). `RifaiFoto` usava un nome fisso per il file di prova (`prova-foto.jpg`): due richieste insieme
  se lo cancellavano. Finché le richieste restavano in fila sul blocco di SQLite non capitava. Nome
  della richiesta, come già in `AggiungiFoto`: 0 su 40.
- La prova sotto carico ora aspetta le 40 lettere (arrivano in tre decimi di secondo).
- Inciampi: `Packed` è una parola riservata di Blaise (variabile rinominata); il testo di una lettera
  con HTML esce codificato, quindi nei test si cerca l'intestazione, non il testo.

## 2026-12-25 — Lavori in sottofondo, tappa L2: la coda

- **Lavori in coda**: `<job id class queue="true" [attempts]>` e `<job-queue db>` nel file del sito;
  `Enqueue` e `EnqueueLater` negli oggetti del sito (`TPspBean`) e nei lavori stessi. La coda è la tabella
  `psp_jobs` (`pspjobqueue.pas`, unità nuova; passo compilato `TPspJobTableStep`).
- **Scelte fatte scrivendo**: l'identificativo della riga è un testo casuale e i momenti sono secondi
  dal 1970, così tabella e istruzioni sono le stesse sulle quattro basi; la riga riuscita si cancella
  (restano solo le fallite: la tabella non cresce); il fallimento aspetta 30 secondi e poi raddoppia,
  fino a un'ora; `attempts` 5 se non si scrive.
- **`Enqueue` scrive con la sessione di chi chiama**: dentro una transazione il lavoro nasce con lei.
  È ciò che serve alla conferma dell'ordine (l'ordine e la sua lettera insieme).
- **Una riga la prende uno solo** (l'aggiornamento che la segna «in corso» vale solo se è ancora
  pronta): è già la metà di L3 (più programmi sulla stessa coda). Una riga abbandonata torna pronta dopo
  5 minuti: perciò un lavoro in coda deve durare meno, e può girare due volte.
- **Provato**: un test nuovo nel motore (283), su SQLite e, con le variabili, su PostgreSQL, MariaDB e
  MySQL 8 (controllato che li tocchi davvero: con un indirizzo sbagliato fallisce); passa al primo giro
  su tutte e quattro.
- Non provato dal vivo: le fibre del server sulla coda (due righe in `pspdmain`); arriva con la posta
  in coda della bottega (L3).

## 2026-12-25 — Lavori in sottofondo, tappa L1: i lavori a orario

Piano approvato dall'utente il 2026-12-25 (L1 lavori a orario, L2 coda nella base, L3 posta in coda e più
programmi, L4 bottega), con le quattro scelte proposte: coda nella base, orari semplici (`every`, `at`),
giri persi non recuperati, consegna «almeno una volta».

- **`<job id class every|at>`** nel file del sito e **`TPspJob`** (`pspbean`): una classe del sito col
  metodo `Run`, che il server fa girare da sé (`pspjobs.pas`, unità nuova). A ogni giro un oggetto nuovo
  con una sessione sua sulla base e DAO e servizi iniettati: era il rischio scritto nel piano («un oggetto
  del sito coi suoi DAO fuori da una richiesta: visto nel codice, non provato»), ed è andato al primo
  colpo, perché il registro crea già gli oggetti di una richiesta da un contesto (`ObtainBean`): al lavoro
  si dà un contesto suo (`TPspJobContext`), dove ciò che è di una richiesta è un errore che lo dice.
- **`--job-workers=N`** (1; 0 li spegne; al più 16): le fibre che li fanno girare. Lo stesso lavoro mai
  due volte insieme; un lavoro in ritardo riparte una volta, non recupera.
- **Arresto**: dal segnale non ne partono altri; quello in corso si aspetta con le richieste, negli stessi
  10 secondi (`TPspStopHook.StillBusy`, nuovo). Nel piano avevo scritto che `TimeoutStopSec` andava
  rivisto: così non serve.
- **Nota del side agent accolta**: un lavoro `every` contava un intervallo intero dall'avvio, e gli orari
  sono in memoria: uno da «ogni giorno» in un programma che riparte ogni giorno non sarebbe girato mai,
  senza che nessuno lo dicesse. Ora il primo giro è al più un minuto dopo l'avvio (`PspJobFirstDue`).
  Il rovescio: un programma riavviato spesso fa quel lavoro più spesso del suo intervallo.
- **Posta dai lavori**: `SendMail` c'è (solo testo); i controlli sul messaggio sono usciti da
  `TPageRun.SendMail` in `PspCheckMail`, comune a pagine, controller e lavori.
- **Nella bottega** (anticipato da L4, per avere una verifica dal vivo): `TLogCleanupJob`
  (`services/logcleanupjob.pas`), alle 03:40 tiene le ultime ventimila righe di `app_logs`. Era un
  «da decidere» dei registri (la tabella cresceva senza tetto).
- **Provato**: un test nuovo nel motore (282: gli orari con l'ora data dal test, anche con l'ora della
  macchina avanti e indietro rispetto a UTC; un giro col DAO; uno che cade con una transazione aperta,
  la cui riga non resta; dodici rifiuti del file del sito); due verifiche nuove nella bottega (260): il
  suo lavoro, con un file del sito che lo fa girare ogni secondo e tenere due righe, e lo stesso
  programma con `--job-workers=0`, dove le righe restano.
- Non provato dal vivo: un lavoro in corso all'arresto; più lavori insieme; un lavoro `at` aspettato
  fino alla sua ora; il cambio dell'ora legale.

## 2026-12-25 — Stato di salute e misure, tappa M4: la bottega

- **`/admin/stato`** nella bottega (`adminstatocontroller.pas`, solo amministratori, `no-store`): i
  controlli dello stato di salute, uno per riga con ciò che non va, e i numeri del programma (richieste
  per esito, tempo medio, in corso, connessioni, sessioni, basi, pagine compilate, lettere, rifiuti,
  memoria). Li legge da `PspStatus()`, che ora c'è sempre: la porta di `--status-port` resta a richiesta.
- **Un controllo scritto dal sito**: `TUploadFolderCheck` (`services/uploadfoldercheck.pas`, dichiarato
  `singleton` in `context.xml`): la cartella delle foto deve lasciarsi scrivere. `TPspHealthCheck` dà
  per questo `UploadFolder()` e `FolderWritable()`. La cartella `services/` è nuova: aggiunta al
  comando del generatore in `pasbuild-plugins.properties`.
- **Provato dal vivo** (tre verifiche nuove nella prova della bottega, 258): tolta la scrittura alla
  cartella, `/ready` dà 503 col nome `uploads` e la pagina lo mostra; rimessa, dopo i 5 secondi degli
  esiti tenuti da parte, tutto passa. Era il punto «non provato» di M1 (un controllo del sito dal vivo).
- **`deploy/prometheus.yml`**: un esempio per chi raccoglie le misure. Scritto, non eseguito.
- **Risposte registrate**: `tests/attese/bottega/scambio.txt` rifatta coi tre server delle basi accesi;
  la differenza è la voce «Stato» nel menu dell'area (60 righe) e la riga vuota che lascia a chi non
  è amministratore (10).
- **`MANUALE.md` non è cambiato**, a differenza del piano: chi scrive pagine non vede nulla di nuovo
  (stato e misure sono del programma e dei controller); la parte per chi scrive un sito è in
  `OGGETTI.md`.
- Non fatto: la pagina vista in un browser (provata sulle risposte).

## 2026-12-25 — Stato di salute e misure, tappa M3: le misure

- **`GET /metrics`** sulla porta dello stato, nel formato di testo di Prometheus (`pspmetrics.pas`, senza
  dipendenze dal motore): richieste per classe di esito, durate a fasce, richieste in corso, connessioni
  aperte, sessioni, connessioni alle basi in uso (per base) e ferme, pagine compilate, posta partita e
  no, rifiuti del limite dei tentativi, righe dei registri scartate, tempo dall'avvio, memoria.
- **I due rischi del piano**: la memoria si legge (`/proc/self/statm` con `fopen` della libreria C: le
  funzioni dei file di Blaise lo leggono vuoto); i conti sono somme atomiche (`_AtomicAddInt64` della
  libreria di Blaise, dichiarata `external`), senza lucchetti.
- **Misurato** contro il programma di prima (commit di M2 in un albero di lavoro sotto
  `~/.cache/psp/misure-m3`): `ab -k -n 40000 -c 64`, 1 e 4 thread, `index.psp` e `stile.css`, due
  serie da tre. Un thread: pagina 12 340 contro 12 380 al secondo, file 30 040 contro 30 290; quattro
  thread: pagina 38 350 contro 39 040, file 67 030 contro 66 050. Nessuna differenza fuori dal rumore.
- **Rispetto al piano**: le connessioni ferme sono un numero solo, non per base (il deposito di `basedb`
  dà il totale); in più ci sono le compilazioni e `psp_stopping`. Le risposte date dallo strato HTTP
  (400, 413, il 503 dell'arresto) si contano; le richieste alla porta dello stato no.
- **Formato**: letto col parser di riferimento (`prometheus_client` per Python, in un ambiente sotto
  `~/.cache/psp/prom`): 16 famiglie, nessun errore. Cercato il 2026-12-25: tipo del contenuto, fasce
  con `le`, `+Inf` uguale al conto (la pagina di prometheus.io non letta direttamente).
- **Verifiche**: un test nuovo nel motore (281), una verifica nella prova del server (149, quindi 206
  con l'emporio); le verifiche di memoria della prova del server passano senza ritarature.

## 2026-12-25 — Stato di salute e misure, tappa M2: l'arresto col 503

- **Che cosa succedeva prima** (letto nel codice, non misurato): dopo SIGTERM una richiesta
  arrivata su una connessione già aperta veniva servita finché altre erano in corso, e troncata se
  arrivava all'uscita.
- **Ora**: dal segnale `/ready` dice 503 e ogni risposta chiude la sua connessione; passata l'attesa
  di `--stop-delay` (0 se non si scrive) non si ascolta più, e una richiesta nuova su una connessione
  aperta riceve `503` con `Retry-After: 5` e `Connection: close`; quelle in corso finiscono.
- **Difetto trovato dalla prova**: il passaggio all'arresto era affidato alla fibra che lo conduce, e
  con una pagina lenta in corso quella si svegliava tardi: per quel tempo si accettavano ancora
  connessioni (la verifica «dopo SIGTERM non si accettano connessioni nuove» falliva). Ora
  `PspDraining` lo decide da sé, dal segnale e dall'ora, senza aspettare quella fibra.
- **Nota del side agent accolta**: nginx gratuito non interroga `/ready`. Cercato il 2026-12-25: i
  controlli attivi sono solo di NGINX Plus; con un solo server nel gruppo `max_fails` non conta; una
  richiesta non idempotente già inviata non viene riproposta (dalla 1.9.13). Nei documenti
  (`TECNICO.md`, «Chi legge `/ready`, e l'arresto»; `deploy/`): l'attesa serve solo a chi interroga
  da sé; con nginx gratuito contano due programmi e `proxy_next_upstream … http_503`.
- **`testclient`**: `TTestConnection`, una connessione tenuta aperta (22 test suoi).
- **Verifiche**: tre nuove nella prova del server (148, quindi 205 con l'emporio).

## 2026-12-25 — Stato di salute e misure, tappa M1: la porta dello stato di salute

- **`--status-port=PORTA`**: una seconda porta su 127.0.0.1 (`pspstatus.pas`) con `GET /live` (200
  finché il programma risponde) e `GET /ready` (200 o 503, in JSON controllo per controllo). Scelta
  dell'utente: una porta a parte e non un indirizzo riservato su quella del sito, perché dietro nginx
  ogni richiesta arriva da 127.0.0.1 e basterebbe una riga del proxy dimenticata per esporla.
- **I controlli**: il server (arresto in corso), ogni base di `--db` (`PspDbProbe`: una connessione e
  un'istruzione che legge; su SQLite il catalogo, perché `select 1` non tocca il file), le sessioni
  in Redis (`PING`), e quelli del sito: classi da `TPspHealthCheck`, dichiarate `singleton` nel
  file del sito (il generatore le tratta come servizi, come `TPspAuth`). Esiti tenuti 5 secondi.
- **Il secondo ascoltatore**: `TPspHttpListener.Auxiliary`. Era il rischio del piano (`psphttp` ne
  apriva uno solo): regge senza altro che una bandiera, perché ogni ascoltatore ha già la sua coda e
  le sue fibre; quello ausiliario non conduce l'arresto e risponde finché il programma esce.
- **Il controllo «avvio finito» del piano non c'è**: migrazioni e codice d'avvio vengono prima
  dell'ascolto, quindi quando la porta risponde l'avvio è finito.
- **Verifiche**: un test nuovo nel motore (280), tre verifiche nella prova del server (145, quindi
  202 con l'emporio). A mano: Valkey fermato sotto un server acceso, `/ready` passa a 503 con
  «Redis: connessione non riuscita» entro i 5 secondi, `/live` resta 200.
- **Nota del side agent accolta per M2**: nginx gratuito non interroga da sé `/ready`; i documenti
  diranno chi può leggerlo e quando l'attesa prima dell'arresto serve (da verificare con una ricerca).

## 2026-12-24 — Intestazioni di sicurezza, tappa S4: i siti e `deploy/`

- **Scheletro**: la politica applicata (`default-src 'self'; base-uri 'self'; form-action 'self';
  frame-ancestors 'none'`) nel suo `context.xml`; **bottega**: la stessa come `csp-report-only`, come
  deciso con l'utente (passa a `csp` quando lo dice lui). Una verifica nuova per ognuno (10 e 255).
- **Nulla da spostare nella bottega**: nei file tracciati non c'è stile né script scritto nelle pagine.
  Il blocco `<style>` e i sei attributi contati nel piano venivano da `www/contatto.psp`, la pagina
  di prova dell'utente (il conto era fatto sulla cartella, non sui file del repository).
- **Provato in Firefox senza finestra**, `pspd` con quella politica applicata e una pagina fatta
  apposta: il codice QR (SVG dentro la pagina) si disegna, lo stile di `stile.css` vale, lo stile
  scritto nella pagina e lo script scritto nella pagina non hanno effetto.
- **`deploy/`**: in `psp.ini` l'esempio di un file del sito con sole intestazioni (HSTS breve e
  `report-only` per cominciare); in `nginx.conf` l'avviso di non ripeterle con `add_header`.
- **Cercato il 2026-12-24** come i browser trattano `frame-ancestors` in una politica solo di prova:
  le fonti non concordano (Firefox dalla 58 la segnala, per Safari c'è una segnalazione del 2024 che
  la dice ignorata; pagine di MDN non lette direttamente): nei documenti non se ne dice nulla, e
  contro le cornici resta `X-Frame-Options`, che il motore manda comunque.

## 2026-12-24 — Intestazioni di sicurezza, tappa S3: la politica dei contenuti

- **`<security csp="…" csp-report-only="…">`**: `Content-Security-Policy` e
  `Content-Security-Policy-Report-Only` dal file del sito, per tutto o per indirizzo, ereditate come
  le altre (`off` le spegne sotto un indirizzo). Il motore non ne ha una predefinita.
- **All'avvio** una politica vuota, su più righe, con caratteri non ASCII o con una direttiva che non
  comincia col suo nome è rifiutata; il senso non si controlla.
- **Verifiche**: eredità e rifiuti nel test delle regole; una verifica nuova nella prova del server
  (142, e 199 con l'emporio): la politica del sito su una pagina e su un 404, spenta sotto `/api` dove
  resta quella di prova.
- Sbagliato da me al primo giro: un'attesa del test nuovo (guardava il registro con la regola invece
  di uno vuoto), non il codice.

## 2026-12-24 — Intestazioni di sicurezza, tappa S2: HSTS a richiesta

- **`<security hsts="SECONDI" [hsts-subdomains="true"]>`** nella regola di tutto il sito
  (`TPspBeanRegistry.SetHsts`, `Hsts`): `Strict-Transport-Security` solo sulle risposte alle richieste
  che il proxy fidato dichiara arrivate in HTTPS. In una regola con `path` è rifiutata: il browser la
  ricorda per il nome del sito, non per l'indirizzo.
- **Senza `--trust-proxy` l'avvio si ferma** (`pspdmain.pas`): l'intestazione non partirebbe mai e
  il sito crederebbe di averla.
- **Verifiche**: gli errori del file nel test delle regole; due verifiche nuove nella prova del
  server (141, e 198 con l'emporio): con e senza `X-Forwarded-Proto: https`, su una pagina e su un
  404, l'avvio rifiutato, un sito che non la chiede.

## 2026-12-24 — Intestazioni di sicurezza, tappa S1: le tre che non chiedono scelte

- **Su ogni risposta del sito**, accanto a `nosniff`: `X-Frame-Options: DENY`,
  `Referrer-Policy: strict-origin-when-cross-origin`, `Cross-Origin-Opener-Policy: same-origin`. Le mette
  `TPspHandler.Handle` dopo aver servito la richiesta, e solo se la risposta non le porta già: così la
  pagina del recupero della bottega resta `no-referrer` senza toccarla.
- **`<security [path frame referrer opener]>`** nel file del sito (`TPspBeanRegistry.AddSecurity`,
  `FindSecurity`): per tutto il sito o per indirizzo; i valori sbagliati fermano l'avvio col motivo.
- **Eredità fra le regole**, su nota del side agent a lavoro in corso: nella prima stesura una regola
  ripartiva dai predefiniti del motore; innocuo oggi, ma con la CSP (che non ha un predefinito) una
  regola per `/admin` scritta per cambiare la cornice avrebbe lasciato `/admin` senza politica. Ora
  ciò che una regola non scrive viene dalla regola del percorso più corto che la copre, in qualunque
  ordine siano scritte (le regole si tengono in ordine di lunghezza e si ricompongono a ogni aggiunta).
- **Verifiche**: un test nuovo (279), due verifiche nuove nella prova del server (139, e 196 con
  l'emporio): le predefinite su una pagina e su un 404, la pagina che sceglie la sua, la regola di
  `/api` dal file. Le risposte registrate non cambiano (il confronto guarda altre intestazioni).

## 2026-12-24 — Cliente di prova, tappa T5: le risposte registrate, `confronta.sh` tolto

- **Le risposte registrate in Pascal** (`pspd/src/test/pascal/server.snapshots.pas`): nove prove
  (pagine di sempre con file caricati, immagini, scambi e registro; codice d'avvio, indirizzi e posta
  in una cartella; negozio; scheletro; bottega; configurazione e sessioni; posta via relay, col TLS e
  con l'utente; i tre server delle basi; le regole della bottega). 206 verifiche, 234 coi tre server
  delle basi e Valkey. `confronta.sh` è tolto; `./build.sh snapshot` passa da `tools/snapshot.sh`,
  che pretende il conto.
- **Le attese non sono cambiate di un byte**: registrate di nuovo dal programma in Pascal
  (`./build.sh snapshot -p record`, coi tre server), `git status tests/attese` non vede nulla.
- **I titoli sono quelli dello script**, tutti e 234 nello stesso ordine, confrontati con l'uscita di
  un giro vero dello script fatto subito prima.
- **Come**: le richieste sono rimaste scritte con le opzioni di `curl` (`CompareSent('modulo.psp',
  ['-d', 'a=1'])`), lette dall'unità nuova `testclient.curl`: così il porting è stato riga per riga
  (in buona parte fatto da un convertitore, poi riletto), e ciò che il server riceve è rimasto
  quello, compreso il tipo che `curl` dichiara per un file dal suo nome. Il confronto e la
  registrazione sono di `testclient.snapshot`; `testclient.text` ha `Replaced`,
  `ReplacedOnceALine` (`sed` senza `g` cambia solo il primo di ogni riga: nove dei modelli dello
  script erano così), `LinesOf`, `SortedLines`. 21 test nella libreria.
- **Rifatto in Pascal ciò che facevano tre programmi**, perché le attese vengono dalla loro uscita:
  `od -c` (le lettere nella cartella), le misure delle immagini come le dice `file` (di un WebP
  senza perdita non le dice: nell'attesa c'è il vuoto, e resta), il barattolo dei cookie di `curl`.
  I due pezzi di Python che stavano dentro lo script sono ora `tools/folder_letters.py` e
  `tools/table_rows.py`.
- **Al primo giro di ogni gruppo**: 128 su 137 nel primo (le nove sbagliate erano un a capo di
  troppo messo da me dopo l'errore di una pagina), poi negozio, scheletro e bottega (290 richieste)
  uguali subito.
- **Verifiche**: tre attese cambiate apposta (una pagina, uno scambio, una riga della base della
  bottega): tre FAIL con la riga, l'atteso e l'ottenuto. Giri interi: tre coi server delle basi (uno
  fallito su `errore-lenta.psp` di MySQL 8, il caso instabile già noto: «interrotta: 0» contro
  «1»), uno senza.
- Imparato: `DeleteTree` di ciò che non c'è è un errore (prima `FileExists` o `DirectoryExists`).

## 2026-12-24 — Cliente di prova, tappa T4: il server, `prova.sh` tolto

- **La prova del server in Pascal** (`pspd/src/test/pascal/server.livetests.pas`): dieci prove, una
  per argomento (sito d'esempio, registro e arresto ordinato, file dei registri e appender, tempi
  massimi, immagini, classi, migrazioni, negozio, scheletro e bottega sotto carico), 137 verifiche.
  `prova.sh` della radice è tolto; `./build.sh livetest` lancia tre programmi: pspd (194 con
  l'emporio), scheletro (9), bottega (254).
- **Confronto coi titoli dello script**, sull'uscita di un giro vero: 134 uguali, nello stesso
  ordine. Tolte le tre verifiche che lanciavano le prove degli altri siti (ora girano da sole; la
  bottega girava due volte); contate le tre di `silenzio.py`, che prima potevano far fallire la
  prova senza essere nel conto. Il totale resta 137 per caso.
- **Nel modulo `testclient`** (18 test): `testclient.load` (`TLoadTask`, `RunParallel`,
  `StartParallel`: visitatori su più thread, ognuno col suo browser; le verifiche dopo, dal thread
  della prova), `TTestSite.Signal`, `Pid`, `MemoryKb`, `TTestBrowser.Twin` e `UploadFile`,
  `NewMemoryFolder`.
- **Lo scheletro perdeva appunti**: 191–194 su 200, tre giri su tre, con la base nella cartella di
  lavoro (btrfs); 200 su 200, tre su tre, con la base in `/dev/shm`. Lo script teneva i dati in
  `/tmp` (tmpfs): la stessa condizione ora è esplicita (`NewMemoryFolder`) per il sito d'esempio,
  lo scheletro e la bottega sotto carico. La saturazione di SQLite sotto scritture insieme resta
  una decisione aperta (`NEXT_SESSION.md`).
- **Memoria**, un giro (kB, prima → dopo; fra parentesi lo script nello stesso pomeriggio):
  caricamenti 41 644 → 42 032 (29 716 → 28 352), riduzioni 34 448 → 34 488 (33 816 → 33 916),
  classi 24 508 → 24 564 (24 172 → 24 208), oggetti conservati 24 564 → 24 564, negozio
  19 144 → 19 144 (18 208 → 18 208), scheletro 26 660 → 26 724 (25 160 → 25 248), bottega
  39 772 → 39 976 (39 364 → 39 560), foto 40 444 → 40 792 (40 744 → 41 908). Soglie non toccate.
  Ogni verifica di memoria ora pretende anche che le richieste siano riuscite.
- **Durata**: 80 secondi contro alcuni minuti (thread di un programma invece di un `curl` a
  richiesta).
- **Verifiche**: tre attese rotte apposta (il conto dei messaggi nella base, la priorità del
  messaggio syslog, la pagina dopo la migrazione corretta): tre FAIL con atteso e ottenuto.
- Imparato: un commento `{ … }` con dentro `{}` si chiude lì (già in `CLAUDE.md`, ricapitato);
  un vettore vuoto come parametro non compila nemmeno senza chiamate in catena (`UploadFile`);
  `/proc/PID/status` di un programma appena avviato può non avere ancora `VmRSS` (si richiede).

## 2026-12-24 — Cliente di prova, tappa T3 (seconda parte): tutta la bottega, lo script tolto

- **Le altre 181 verifiche in Pascal**: accesso e secondo fattore, ordini, prodotti e foto, categorie,
  utenti e ruoli, registro, logger ed errori nella base, troppi tentativi, riavvii col ripristino
  dell'amministratore, sitemap, recupero della parola, fornitore OpenID finto, stato delle migrazioni,
  regole `<protect>` sui file, API REST coi token, relay della posta col TLS. 254 in tutto, titoli e
  ordine confrontati con lo script riga per riga; `examples/bottega/prova.sh` è tolto.
- **Al primo giro 253 su 254.** Quella che falliva, «foto col nome vecchio», ha mostrato un difetto
  dello script: pretendeva i file `foto-9-…`, ma la riga finiva con `…; [ conto = 4 ]` e bash
  giudicava solo quel conto. Provato facendo stampare allo script la cartella e la tabella nel
  momento della verifica: i file sono `foto-1-…` anche lì (tabella vuota, SQLite ridà il numero 1).
  L'attesa è stata corretta, non il sito. Resta da decidere se una foto nuova deve poter prendere il
  numero di una tolta (`NEXT_SESSION.md`).
- **Nel modulo `testclient`** (17 test): `TTestSite.UsePort` (un programma che riparte dov'era quello
  di prima), `WaitExit` (un programma che esce da solo: avvio rifiutato, `--migrate-status`),
  `CommandOutput` (l'uscita di un comando: `python3 tools/codice.py`), `HtmlDecoded`.
- **Come sono fatte**: gli esiti si confrontano come li scriveva lo script («302 /admin/ordini»,
  «401 »); la base si guarda e si cambia con `pspdb` (scadenza dei collegamenti, conto degli
  utenti), non più con Python; le misure dei JPEG, il modulo del prodotto riletto e rispedito, l'XML
  della sitemap e le lettere sono letti in Pascal. Restano in Python `codice.py`,
  `fornitore_finto.py` e `relay_finto.py`, avviati dalle prove.
- **Verifiche**: tre attese rotte apposta (le misure di una foto, un conto nella base, lo stato di
  una risposta dell'API): tre FAIL con atteso e ottenuto, le altre 251 proseguite.
- Non ci sono più `PARTI` e `BOTTEGA=` dello script, né le porte fisse.

## 2026-12-24 — Cliente di prova, tappa T3 (prima parte): la bottega fino all'ordine

- **Dal catalogo alla conferma dell'ordine**: 73 verifiche in Pascal, gli stessi titoli nello stesso
  ordine delle prime 73 dello script (confrontati riga per riga). Lo script resta e gira tutto finché
  la seconda parte non è fatta: le sue parti successive partono dallo stato che lascia la prima.
- **Il programma dei test della bottega c'era già**: stampava le regole del sito, e `confronta.sh` ne
  pretende l'uscita. PasBuild fa un programma di test per modulo, quindi ora `testrunner.pas` fa le
  prove dal vivo con `LIVETEST=1` e stampa le regole altrimenti; `regole.pas` è diventata un'unità
  (`PrintRules`). L'uscita registrata non è cambiata.
- **Nel modulo**: `testclient.text` (`HasMatch`, `FirstMatch`, `AllMatches`, `AllBetween`, `TextFrom`,
  `Joined`): le espressioni regolari di `Text.Regex` con `^` e `$` per riga, per ciò che lo script
  faceva con `grep -E` sul registro e `sed -n '/…/,$p'` sulle pagine.
- **Una differenza voluta**: `curl` toglieva i due punti da `../src/views/home.psp` prima di mandarla;
  il cliente manda l'indirizzo com'è. La verifica ora fa tutte e due le richieste.
- **Verifiche**: tre attese rotte apposta (un subtotale, la giacenza, il modo di pagare nella riga del
  registro): tre FAIL con atteso e ottenuto, le altre 70 proseguite. Un errore mio nel romperle (un
  `$'` nel testo di sostituzione di JavaScript) aveva dato un giro verde su un programma non
  ricompilato: il compilatore l'aveva detto, e l'ho rifatto.

## 2026-12-24 — Cliente di prova, tappa T2: l'emporio

- **L'acquisto di prova dell'emporio in Pascal**: 57 verifiche, gli stessi titoli nello stesso ordine
  dello script (confrontati riga per riga prima di toglierlo), in
  `pspd/src/test/pascal/emporio.livetests.pas`. L'emporio è un sito di sole pagine, senza modulo: le
  sue prove stanno con quelle del server, e `pspd` ha ora un programma di prove (`./build.sh livetest
  -m pspd`). `prova.sh` della radice chiama quello (`--suite TEmporioLiveTests`).
- **Che cosa ha sostituito che cosa**: `curl -L` → `GetFollowing`; `grep -o … | wc -l` → `ExpectCount`,
  `CountIn`; `sed -n '/a/,/b/p'` → `Between`; il programma `sqlite3` → `TPspDbSession` di `pspdb`, coi
  valori come parametri (e la verifica che lo usava, prima saltata dove `sqlite3` mancava, ora c'è
  sempre); `base64 -d` → `Base64Decode`; il controllo dell'XML con Python → `TXMLParser` di Blaise.
  Le espressioni regolari dello script erano tre, tutte sostituite da un confronto più stretto (la
  forma `categoria/nome` controllata carattere per carattere).
- **Nel modulo**: `GetFollowing`, `CountIn`, `TextBetween`, `FilesIn`; `tools/livetest.sh` passa le
  opzioni in più al programma (`--suite`).
- **Verifiche**: tre attese rotte apposta (un conto, un rimando, il totale nella lettera): tre FAIL
  con atteso e ottenuto, le altre 54 proseguite; rimesso com'era, 57 su 57.

## 2026-12-24 — Cliente di prova, tappa T1: il modulo testclient e lo scheletro

- **Piano approvato dall'utente** («Approvo T1-T4, modulo nel repository, prove separate»): riscrivere
  in Pascal le prove dal vivo, oggi script bash con `curl` e `grep` dentro stringhe passate a `eval`
  (una verifica che fallisce dice solo il titolo; chi fa un sito suo non ha niente da riusare). T1 la
  libreria e lo scheletro, T2 l'emporio, T3 la bottega, T4 `prova.sh`; `confronta.sh` (T5) si decide
  dopo T4. Restano in Python i programmi finti e `protocollo.py`, `silenzio.py`; `ab` per il carico.
- **Il modulo `testclient/`** (in inglese, riusabile, come i plugin): `TTestSite` avvia il programma su
  una porta libera con l'uscita in un file e lo ferma con SIGTERM; `TTestBrowser` tiene i cookie, manda
  moduli col token, carica file; `TTestResponse` ha le attese (`ExpectStatus`, `ExpectText`,
  `ExpectRedirect`…) che dicono atteso e ottenuto; `TLiveTestCase` è un `TTestCase` di Blaise con
  `Check('titolo')`. È il `TestRestTemplate` su una porta a caso, non `MockMvc`.
- **Scelte.** (1) Una verifica fallita **non ferma** le successive, come negli script: un'eccezione al
  primo errore avrebbe nascosto il resto della storia. (2) Il cliente HTTP è scritto qui, sopra
  `Net.Sockets`: una connessione a richiesta, l'indirizzo mandato com'è, ogni riga di intestazione
  tenuta; quello di Blaise tiene le intestazioni in un dizionario per nome (letto nel sorgente: due
  `Set-Cookie` non ci starebbero; non provato). (3) L'uscita del programma va in un file passando da
  `sh -c 'exec …'`: il processo fermato è il programma stesso, e uno che scrive molto non riempie un
  tubo. (4) Le prove stanno in `src/test/pascal` del sito, quindi `./build.sh` compila e lancia il loro
  programma, che però prova solo con `LIVETEST=1`.
- **Nota del side agent accolta**: prove saltate uscivano con 0, cioè verdi senza aver provato nulla
  se la variabile mancava per una svista. Ora `tools/livetest.sh PROGRAMMA N` mette la variabile e
  pretende l'ultima riga `ALL OK (N checks)`; e con `LIVETEST=1` un giro senza verifiche fallisce.
- **Lo scheletro**: le sue 9 verifiche (non 10, come detto nel piano) coi titoli di prima, in
  `examples/scheletro/src/test/pascal/scheletro.livetests.pas`; `examples/scheletro/prova.sh` tolto.
  `prova.sh` della radice chiama il programma nuovo; `./build.sh livetest -m scheletro` lo lancia da solo.
- **Verifiche**: i 15 test del modulo (un server HTTP finto in un thread del programma dei test);
  tre attese rotte apposta nello scheletro (testo, rimando, stato): tre FAIL con atteso e ottenuto, le
  altre sei verifiche proseguite, uscita 1; il conto sbagliato (10 al posto di 9) rifiutato.
- **Posta**: l'utente non pensa di usare Microsoft 365 come relay: OAuth resta fuori.

## 2026-12-23 — Posta, tappa E4: HTML, copie e allegati nelle pagine

- **Sei metodi che preparano il prossimo `SendMail`**: `Server.MailHtml`, `MailReplyTo`, `MailCc`,
  `MailBcc`, `MailAttach(nome, tipo, contenuto)`, `MailAttachUpload(nome)`; gli stessi nei controller
  (`MailHtml`…). Scelta: «preparare e poi spedire» invece di un oggetto `Mail` nuovo nelle pagine,
  perché `SendMail` resta com'è (nessuna pagina cambia) e non si prende un altro nome (`Log` ha già
  insegnato che un nome preso rompe le pagine che lo usavano). Il prezzo: uno stato nascosto nella
  richiesta. Per questo ciò che è preparato vale per **un messaggio solo**, riuscito o no.
- I limiti sono nel motore, non nella libreria: 10 copie, 5 allegati, 10 MB in tutto, HTML 256 KB.
  Ogni indirizzo passa da `PspIsEmail`, come il destinatario: un a capo in un indirizzo, in un nome
  d'allegato o in un tipo è un errore della pagina prima di arrivare a un'intestazione.
- **La copia nascosta in una cartella** (`dir:`): lì non c'è una busta, quindi è una riga `Bcc:` in testa
  al file. Verso un relay è solo nella busta (`confronta.sh` controlla che nella lettera non ci sia).
- **Un difetto della libreria trovato leggendo le lettere con Python**: per un nome d'allegato non
  ASCII scrivevo le due forme (`filename="ordine n_ 1.csv"` di ripiego e `filename*=UTF-8''…`), e
  il modulo `email` mostrava quella di ripiego. Ora solo la forma RFC 2231, come scrivono i programmi
  di posta (`mailkit` `dc4365b`).
- Nota del side agent accolta: i documenti dicevano che con Microsoft 365 basta una «parola d'ordine
  per le applicazioni». Non è più così: Exchange Online sta togliendo utente e parola d'ordine per
  spedire (da fine dicembre 2026 spento per impostazione predefinita). Corretti `TECNICO.md`, la
  traduzione e il README della libreria; la fonte è in `FONTI.md`.
- `tools/leggi_lettera.py`: il riassunto di una lettera (busta, intestazioni, parti) senza ciò che
  cambia a ogni invio; le attese nuove sono fatte con lui (`avvio/posta-ricca-cartella.txt`,
  `relay/ricca.txt`). Pagina di prova: `tests/pagine-avvio/posta-ricca.psp`.

## 2026-12-23 — Posta, tappa E3: un server vero e la bottega

- **Contro aiosmtpd 1.4.6** (`~/.cache/psp/smtp/server_tls.py`: TLS dall'inizio oppure STARTTLS
  obbligatorio, un utente): una lettera e poi venti a cinque alla volta, tutte arrivate sotto TLS 1.3 a
  nome dell'utente; oggetto con lettere accentate e testo col segno dell'euro riletti interi dal modulo
  `email` di Python; con la parola sbagliata nessuna lettera e nel registro «utente o parola d'ordine
  rifiutati: risposta 535 (5.7.8 Authentication credentials invalid)».
- Alla prima prova col TLS dall'inizio il registro diceva «il server non offre un modo di entrare»:
  era vero. aiosmtpd con `ssl_context` non si accorge di essere sotto TLS e, con `auth_require_tls`,
  non offre `AUTH`. Limite suo, non nostro (`FONTI.md`); il messaggio ha detto la cosa giusta.
- **La bottega** (`examples/bottega/prova.sh`, tre verifiche nuove: 254): una seconda bottega spedisce
  attraverso `relay_finto.py` col TLS e l'ingresso. La conferma dell'ordine arriva sotto TLS a nome
  dell'utente del relay; con la parola sbagliata l'ordine si fa lo stesso, la lettera non parte e il
  registro dice perché, senza la parola.
- `MANUALE.md`: chi scrive pagine sa ora che dove va la posta lo decide chi avvia il server.

## 2026-12-23 — Posta, tappa E2: utente e parola d'ordine del relay

- `--mail=smtps://UTENTE@HOST` (anche `smtp+starttls://`), con la parola d'ordine da
  `--mail-password-file`, dall'indirizzo o da `PSP_MAIL_PASSWORD`. La libreria sapeva già entrare
  (PLAIN, LOGIN): il lavoro è stato nel motore, cioè da dove arriva la parola e che cosa ferma l'avvio.
- **Che cosa ferma l'avvio**: un utente con `smtp://` (in chiaro mai), un utente senza parola, una parola
  senza utente, un file della parola che manca o è vuoto.
- **Che cosa avvisa soltanto**, come per le basi di dati: la parola sulla riga di comando (la legge
  chiunque con `ps`), il file della parola o quello di configurazione leggibili da altri.
- I rifiuti di `--mail` non ripetono più l'indirizzo com'è stato scritto ma senza utente e parola: prima
  «porta non valida in smtp://…» avrebbe stampato la parola d'ordine sull'uscita e nei registri. C'è un
  test per ognuno dei tre rifiuti, e `confronta.sh` cerca la parola di prova in tutto ciò che il server
  scrive.
- `confronta.sh`: sei casi nuovi (`tests/attese/relay/auth.txt`) contro il relay finto con
  `--auth=UTENTE:PAROLA` (la parola di prova ha i due punti dentro, per provare `%3A`).
- Non fatto: provare il relay all'avvio (una parola sbagliata si scopre alla prima lettera). Sarebbe un
  avvio che dipende dalla rete: da decidere.

## 2026-12-23 — Posta, tappa E1: la libreria `mailkit` e il TLS

Piano approvato dall'utente («Approvo E1-E4, direi libreria a sé»).

- **La sesta libreria, `mailkit`** (https://github.com/francescotinti/mailkit, in inglese, MIT, senza
  dipendenze): `mailkit.message` (il messaggio: mittente col nome, To, Cc, Bcc, Reply-To, testo, HTML,
  allegati), `mailkit.smtp` (il dialogo: in chiaro, STARTTLS, TLS dall'inizio, AUTH PLAIN e LOGIN),
  `mailkit.connection` (la connessione coi tempi massimi e il TLS), `mailkit.core` (`EMail` con le
  parti). 28 test, contro un server SMTP finto scritto in Pascal dentro il programma dei test. La forma
  era nota (il dialogo di `pspmail.pas`, la connessione col TLS di `logkit`), quindi prima la libreria:
  ha compilato al primo colpo e i 28 test sono passati alla prima esecuzione, dieci giri su dieci.
  Contiene già autenticazione, HTML e allegati (tappe E2 ed E4): il motore per ora ne usa solo il TLS.
- **Scelte fissate nella libreria, senza opzione per toglierle**: il certificato è sempre verificato;
  STARTTLS chiesto e non offerto è un errore; un testo arrivato in chiaro subito dietro la risposta a
  STARTTLS è un errore (verrebbe letto come se fosse arrivato sotto TLS); la parola d'ordine non parte
  mai senza TLS; i destinatari sono tutti o nessuno.
- **Nel motore** `pspmail.pas` è lo strato sopra: `--mail=smtps://…`, `smtp+starttls://…`, `--mail-ca`.
  Il socket di libc scritto a mano non c'è più (150 righe). I testi dei rifiuti nel registro sono
  cambiati: «destinatario rifiutato: risposta 550 (testo del relay)» al posto di «RCPT TO: risposta 550
  invece di 250»; ora dicono anche che cosa ha risposto il relay.
- **Un difetto trovato da `confronta.sh`**: la libreria rifiutava un messaggio senza testo, che il
  motore ha sempre spedito (`tests/pagine/posta.psp`, «testo vuoto»). Corretto nella libreria: nessun
  testo è un testo vuoto.
- `tools/relay_finto.py` ora sa fare TLS dall'inizio, STARTTLS, TLS non oltre l'1.2 e autenticazione;
  `confronta.sh` ha sette casi nuovi (`tests/attese/relay/tls.txt`), coi certificati di prova della
  libreria.
- Dal vivo, prima di scrivere le prove: quaranta pagine che spediscono a otto alla volta sotto TLS,
  tutte consegnate, server fermato bene. Non misurato se la richiesta che aspetta tiene fermo un thread
  o solo la sua fibra (il TLS di Blaise dentro una fibra la parcheggia; in chiaro aspetta il thread,
  come prima).
- Il motivo di un TLS non riuscito con OpenSSL è solo «the handshake failed»: non distingue un
  certificato non fidato da un nome diverso.

## 2026-12-23 — Plugin di PasBuild, tappa P3: `build.sh` e la CI sopra i plugin

- `./build.sh livetest` e `./build.sh snapshot` (con `-m bottega`, `-p record`): `build.sh` passa a
  PasBuild anche i goal dei plugin, coi suoi strumenti e il suo compilatore, senza che `pasbuild` sia
  nel `PATH`. Per quei due non genera e non compila.
- La CI chiama quelli al posto di `prova.sh` e `confronta.sh`. Effetto voluto: ora fa anche la prova
  intera della bottega (251 verifiche), che prima si lanciava solo a mano.
- `build.sh` non è sparito e non è molto più corto: ciò che PasBuild non fa (strumenti alle versioni
  fissate, `LIBRARY_PATH`, il generatore prima di compilare, il controllo dei programmi alla fine)
  resta lì. Il blocco del generatore, venti righe, è diventato una chiamata.
- Documenti: i comandi in `CLAUDE.md`, nei due README, in `TECNICO.md` e nella sua traduzione
  (che dicevano ancora «88 verifiche» per `prova.sh`: erano 137).

## 2026-12-23 — Plugin di PasBuild, tappa P2: `pasbuild livetest`, `pasbuild snapshot`

- `plugins/pasbuild-livetest`: le prove dal vivo. Senza `-m` esegue quelle del progetto (`prova.sh`)
  e poi quelle di ogni modulo che ne ha (la bottega): 388 verifiche in tutto, cioè le due prove che
  prima di un commit si lanciavano a mano. Con `-m bottega` solo la sua. Se una fallisce le altre
  si fanno lo stesso, e alla fine dice quali.
- `plugins/pasbuild-snapshot`: le risposte registrate (`confronta.sh`). Con `-p record` le riscrive.
  Un plugin non riceve argomenti suoi, ma riceve i profili: «record» è un profilo che `project.xml`
  non dichiara. Provato registrando in una cartella a parte: uguale a `tests/attese`.
- Nessuno dei due compila: provano ciò che la build ha lasciato in `target/`. Un plugin può chiedere
  a PasBuild di compilare prima (`after:compile`), ma così si salta il generatore e ogni giro costa
  mezzo minuto in più anche quando non è cambiato nulla.
- Come per `generate`, i plugin non sanno nulla di questo progetto: i comandi sono in
  `pasbuild-plugins.properties` (`livetest = …`, `livetest.bottega = …`, `snapshot = …`,
  `snapshot.record = …`). Gli script di prova restano quelli.

## 2026-12-23 — Plugin di PasBuild, tappa P1: `pasbuild generate`, PasBuild 1.12.0

- Il passo che genera gli oggetti dei siti esce da `build.sh` e diventa un plugin di PasBuild:
  `plugins/pasbuild-generate`, uno script di shell che non sa nulla di questo progetto. Che cosa
  generare lo legge da `pasbuild-plugins.properties`, accanto a `project.xml`: i moduli da compilare
  prima (`generate.requires = pspbeans`) e un comando per sito (`generate.bottega = …`).
  `pasbuild generate -m bottega` rifà solo quello. L'utente ha chiesto nomi in inglese e plugin
  riusabili: per questo i commenti del plugin sono in inglese, come nelle librerie.
- **PasBuild 1.12.0** (del 2026-12-21) al posto della 1.11.1, che ai plugin non dava né il modulo
  scelto con `-m` né il percorso del PasBuild in esecuzione. Provata prima in una cartella di
  strumenti a parte (`PSP_TOOLS=~/.cache/psp-prova`): 278 test. `toolchain.sh` ora riscarica PasBuild
  quando la versione fissata cambia (prima solo se mancava).
- Una cosa che ha fatto perdere mezz'ora: un plugin non riceve `--compiler`. Il PasBuild che il
  plugin chiama per compilare il generatore prendeva il `blaise` del `PATH` (un'altra versione) e
  rifiutava le librerie installate. Il compilatore va in `PASBUILD_COMPILER`, che PasBuild legge da sé.
- Verifiche: 278 test, `prova.sh`, `confronta.sh`, bottega; i file generati non sono cambiati.

## 2026-12-23 — Validazione: l'etichetta nei testi, l'IVA di tutti i paesi

Due decisioni dell'utente dopo la fine del piano.

- **L'etichetta dentro ogni testo nostro**: «Prezzo: il minimo è 1.», «Nome: il campo è obbligatorio.».
  Non sono stati riscritti gli ottanta testi: chi li compone (`pspvalid.pas`) mette davanti l'etichetta e
  fa minuscola la prima lettera. Vale solo se il campo ha un'etichetta vera (non il nome del campo) e
  solo per i testi nostri: uno del sito la mette dove scrive `{field}`. `ErrorLine` non la ripete.
  I testi scritti dal sito campo per campo (`message`, `required-message`) restano com'erano: la
  bottega, che li scrive quasi tutti, non è cambiata.
- **Le cifre di controllo dell'IVA per i dodici paesi che mancavano e l'Irlanda del Nord** (libreria
  `validator`, `validator.eu`): Bulgaria, Cipro, Cechia, Spagna, Francia, Irlanda, Lituania, Lettonia,
  Paesi Bassi, Romania, Svezia, Slovacchia. Ora ogni paese dell'Unione è controllato fino in fondo; dove
  il numero di una persona contiene la data di nascita (Bulgaria, Cechia, Lettonia, Slovacchia) la data
  deve esistere. Confronto con python-stdnum su 88 127 numeri generati apposta, 19 140 dei quali giusti
  (cercati provando ogni carattere di controllo): nessuna differenza, al primo giro.
- **Le regole di quei paesi sono state imparate leggendo python-stdnum** (LGPL), non scritte a memoria:
  lo ha fatto notare il side agent, e l'utente ha deciso «metti attribuzione». È nell'unità, nel README
  della libreria e in `FONTI.md`. Il Pascal è scritto da capo.
- Non accettati: i numeri di undici caratteri degli uffici dello Stato britannico (`GD8888…`).
- Verifiche: libreria 71 test; qui 278 test, `prova.sh`, `confronta.sh`, bottega 251.

## 2026-12-23 — Validazione: la bottega e lo scheletro sulle regole (V9, fine del piano)

- **Cassa** (regole nel file del sito): `<rules name="checkout">` in `context.xml` dichiara etichette,
  obblighi, lunghezze, tipi e testi; il controller fa `ValidateAs('checkout')` e tiene solo ciò che
  guarda due campi (CAP e provincia se il paese è l'Italia); la vista è una riga per campo
  (`Modulo.Input`, `Select`, `TextArea`) con `Modulo.ErrorBox` in cima. Controlli nuovi: il telefono
  (`itphone`), il CAP italiano che deve esistere (`itpostcode`, non più «cinque cifre qualsiasi»).
- **Catalogo** (regole nella classe): `TDatiProdotto.Rules`; `Modulo.Validate(Dati)` prende il posto di
  venti righe di controlli a mano; prezzo, giacenza e peso passano dai validatori (`currency`,
  `integer` coi limiti) e il controller legge i valori in forma canonica (`Clean`): «€ 61,5» ora è un
  prezzo. Le categorie dell'elenco a scelta le dà il controller (`AddOption`).
- **Utenti** (regole nel controller): l'indirizzo di posta con `CheckAs('email', 'email')`, nome e
  posta scritti dal blocco del campo. **Scheletro**: `<rules name="note">`, `ValidateAs`, due righe
  nella vista.
- **Un difetto di V8 trovato dalla prova della bottega**: la casella usciva come `name="x" required
  value="y"`, e lo script che rilegge un modulo cercava `name="x" value="y"`. Ha ragione lo script
  (è il modo ovvio di leggere un modulo): ora `id`, `name`, `value` vengono per primi, poi
  `maxlength`, `required` e gli attributi dell'errore.
- La spunta del blocco manda `on` (come una casella senza `value`): il controller dei prodotti accetta
  `on`, `1` e `true`.
- Verifiche: 278 test; `prova.sh`; `confronta.sh` con le differenze volute registrate e lette (moduli
  della bottega e dello scheletro: blocchi `div.field`, elenco degli errori, voce vuota in cima agli
  elenchi a scelta); bottega 251 verifiche (tre nuove); un'istantanea di Firefox della cassa con cinque
  errori (`~/.cache/psp/v9/cassa.png`).

## 2026-12-23 — Validazione: il blocco del campo nelle viste (V8)

- `TPspForm` scrive il blocco di un campo: `Input`, `InputAs`, `TextArea`, `Select`, `Checkbox`, `Hidden`
  e `ErrorBox` (l'elenco degli errori in cima, ognuno un collegamento al suo campo). Sono `ou:input`,
  `ou:select` e `ou:errorbox` di openutils, come metodi del modulo: etichetta, casella, valore da
  rimostrare, errore legato alla casella (`aria-invalid`, `aria-describedby`).
- `required`, `maxlength` e il tipo della casella vengono dalle regole, comunque dichiarate: il modulo
  ricorda quelle che vede (classe, file del sito, o chiamate una per una nel controller). `Prepare(Oggetto)`
  e `PrepareAs(nome)` le fanno conoscere senza controllare, per il modulo non ancora inviato.
- Scelte: per date e ore la casella del browser (`type="date"`) si usa solo se il sito scrive le date come
  il browser le manda, altrimenti una casella di testo; per i numeri mai `type="number"` (con la virgola
  si comporta male), ma una casella di testo con `inputmode`; una parola d'ordine non torna indietro; le
  classi CSS sono in inglese (`field`, `field-error`, `form-errors`…).
- `pspstdbeans.pas` rifatta. Verifiche: 278 test (quattro nuovi, più due richieste a una vista vera),
  `prova.sh`, `confronta.sh`, bottega.

## 2026-12-23 — Validazione: le regole dichiarate una volta, nei due modi (V7)

- `psprules.pas`: `TPspRuleSet`, l'elenco delle regole dei campi (etichetta e controlli, in ordine). Si
  dichiara **nella classe**, nel metodo `Rules` che ogni `TPspBean` ora ha (vuoto, da ridefinire), **oppure
  nel file del sito**: `<rules class="TCliente">` coi `<field name … required max-length type min max
  pattern one-of digits letters message>`. È la scelta dell'utente: i due modi, il secondo «per modificare
  senza ricompilare». Se dicono cose diverse vince il file, **campo per campo**: i campi che nomina seguono
  lui, gli altri la classe.
- `Modulo.Validate(Oggetto)`: una riga nel controller. Prende dalla richiesta i campi che le regole
  nominano, controlla, e se passa copia nell'oggetto. **Solo quei campi**: una proprietà scrivibile che le
  regole non nominano non la decide chi invia la richiesta (un test manda `id=99` e l'oggetto resta a 0).
  `Modulo.ValidateAs('contact')` per le regole con un nome libero (`<rules name>`), senza oggetto.
- I formati del sito nel file: `<formats numbers date time datetime currency currency-decimals>`; i testi:
  `<message key text>`. `<formats>` si legge prima del resto, ovunque sia scritto: una regola con un
  limite di data nasce col formato giusto anche se sta più su nel file (un test lo prova).
- All'avvio il file è controllato come il resto: classe che non c'è, campo che non è una proprietà
  scrivibile, tipo sconosciuto, limite scritto male, espressione sbagliata fermano il programma dicendo
  l'elemento (ventidue casi nei test).
- Un difetto trovato da un test: le regole che il file sostituiva finivano in fondo all'elenco, e gli
  errori cambiavano ordine. Ora stanno dove stavano quelle della classe.
- Una nota del side agent, accolta: il controllo `creditcard` del motore usava i sei circuiti che la
  libreria elenca (scritti a memoria, senza Maestro, UnionPay, Mir) e avrebbe rifiutato una Maestro
  buona. Ora nel motore accetta qualsiasi circuito (lunghezza e cifra di controllo); un test passa una
  Maestro. L'elenco della libreria resta com'è, per chi lo chiede apposta, col suo avviso.
- Verifiche: 274 test (sei nuovi, più tre richieste vere nel test dei moduli), `prova.sh`,
  `confronta.sh`, bottega.

## 2026-12-23 — Validazione: regole e messaggi nel motore (V6)

- `pspvalid.pas`, lo strato del motore sopra `validator`: i validatori **per nome** (ventisette: `email`,
  `iban`, `date`, `ittaxcode`…, più quelli che il sito aggiunge), i **formati del sito** (`PspSetFormats`) e
  il **testo italiano di ogni rifiuto**: il validatore dà un motivo stabile, il motore cerca il testo di
  `validatore.motivo` e poi del solo motivo (un'ottantina di testi nostri; il sito li sostituisce con
  `PspSetFaultText`).
- `TPspForm`: `Check(campo, validatore)` e `CheckAs(campo, 'iban')`; `ErrorCode` (la chiave del rifiuto,
  che non cambia col testo); `Clean` (il valore convertito: `Value` resta ciò che è stato scritto, da
  rimostrare); `SetLabel`, `Caption`, `ErrorField`, `ErrorLine` per l'elenco degli errori in cima al
  modulo. Le regole di sempre (`Required`, `MaxLength`, `Digits`…) ora accettano di non avere un
  messaggio: il testo è quello del motore. `CopyTo` mette nell'oggetto il valore convertito: una data
  scritta `5/3/2026` e controllata arriva in una proprietà `TDate` (un test lo prova).
- Nelle pagine: `IsValid(tipo, s)`, `ValueFault`, `ValueMessage`, `CleanValue`, e le scorciatoie `IsUrl`,
  `IsIban` (`tests/pagine/controlli.psp`).
- Due scelte da dire. **I testi nostri non nominano il campo** (stanno accanto alla casella: «Il campo è
  obbligatorio.»): il piano diceva «con l'etichetta del campo», e l'etichetta c'è dove serve, nella riga
  dell'elenco (`ErrorLine`: «Nome: Il campo è obbligatorio.») e nel segno `{field}` per i testi del sito.
  **I formati predefiniti restano quelli di prima**: date `2026-12-25` e ore `18:05` (ciò che mandano i
  campi `date` e `time` di un browser, e che `CopyTo` già leggeva), numeri con virgola o punto; un sito
  che fa scrivere le date a mano sceglie `d/M/yyyy` con `PspSetFormats`.
- Un difetto trovato da un test scritto apposta: i segni si riempivano uno dopo l'altro, e un'etichetta
  che conteneva `{min}` veniva riletta e riempita. Ora è una passata sola.
- `pspstdbeans.pas` rifatta col generatore (i metodi nuovi di `TPspForm` visibili alle viste).
- Verifiche: 268 test (dodici nuovi), `prova.sh`, `confronta.sh` (una risposta nuova registrata:
  `controlli.psp`), bottega.

## 2026-12-23 — Validazione: valori, Italia ed Europa (V4 e V5)

- V4, i valori (`validator.number`, `validator.date`, `validator.regex`). Questi validatori **convertono**:
  comunque sia scritto, il valore esce nella forma che legge un programma (`1.234,50` → `1234.50`,
  `5/3/2026` → `2026-03-05`, `8:05` → `08:05:00`). Come si scrivono i numeri lo dice chi chiama
  (`TNumberStyle`: italiano, inglese, semplice, e «facile», virgola o punto senza migliaia, l'idea di
  `EasyDoubleCustomEditor` di openutils): niente è preso dalla macchina. Un decimale si controlla e si
  confronta come testo, senza passare da una frazione binaria: `0,10` resta `0.10`, di qualunque
  lunghezza, e `Numerics.Decimal` di Blaise lo legge (un test somma tre volte `0.10` e trova `0.30`).
  I separatori delle migliaia, se scritti, devono stare al posto giusto: `12.34` è rifiutato, non letto
  come 1234. Le date hanno un modello (`d dd M MM yyyy H HH m mm s ss`); una data scritta bene che non
  esiste (`31/02/2026`) ha un motivo suo, `invalid`, diverso da `format`. Niente nomi dei mesi, anni
  di due cifre, fusi orari: nulla guarda l'orologio. Motivi nuovi: `min`, `max`, `fraction`, `invalid`.
- Un errore mio trovato dal primo giro dei test: il costruttore delle date controllava il modello
  leggendo un testo vuoto, e si fermava al primo campo. Ora il modello ha una scansione sua.
- V5, Italia ed Europa (`validator.it`, `validator.eu`, `validator.phone`): codice fiscale (forma,
  giorno di nascita che esiste, lettera di controllo, omocodia; anche le undici cifre di una società),
  partita IVA (ufficio e cifra di controllo), CAP, partita IVA dei 27 paesi e dell'Irlanda del Nord coi
  prefissi di VIES, telefono in forma E.164 (con un prefisso predefinito se lo si chiede: `06 1234 5678`
  → `+390612345678`).
- **Come sono stati verificati**: prima di scrivere i test, 122 000 numeri generati sono stati dati sia
  alla libreria sia a python-stdnum (una seconda implementazione, in `~/.cache/psp/stdnum-venv`). Al primo
  giro i quindici paesi di cui avevo scritto le cifre di controllo coincidevano tutti tranne Malta (pesi
  scritti male a memoria: 70 numeri giusti rifiutati su 100): corretta leggendo la loro, e lo dicono il
  README e `FONTI.md`. Il codice fiscale differiva solo sulle date che non esistono (accettavo il 31
  aprile): ora il giorno deve esistere. Dopo le correzioni, nessuna differenza.
- Da sapere: per dodici paesi (Bulgaria, Cipro, Cechia, Spagna, Francia, Irlanda, Lituania, Lettonia,
  Paesi Bassi, Romania, Svezia, Slovacchia) e l'Irlanda del Nord dell'IVA si controlla **solo la forma**:
  le loro cifre di controllo non le ho scritte (alcune hanno molte varianti), e un numero della forma
  giusta passa. Il telefono non sa quali prefissi esistono né quanto è lungo un numero di un paese.
- Verifiche: libreria 71 test (cinque giri); progetto 256 test, `prova.sh`, `confronta.sh`, bottega, col
  commit fissato e senza `VALIDATOR_SRC`. Il motore non usa ancora nulla di V4 e V5: è la tappa V6.

## 2026-12-23 — Validazione: codici e rete, e la posta del motore sulla libreria (V2 e V3)

- V2, i codici. `TValidator` è la base: dato il testo com'è stato scritto risponde con un motivo stabile
  (`''`, `format`, `length`, `checkdigit`, `country`, `brand`…) e col valore in forma canonica; `Name` più
  motivo farà la chiave dei messaggi nel motore. Sopra: `TCodeValidator` (espressione regolare, lunghezza,
  cifra di controllo; l'espressione ha un tetto di 100 000 passi: un test con `(x+x+)+y` su sessanta `x`
  è rifiutato subito), EAN e UPC, ISBN e ISSN con le conversioni, ISIN, IBAN, carte.
- Una nota del side agent, giusta: la tabella degli IBAN per paese era stata ricavata con uno script dal
  sorgente di Apache, mentre README e `FONTI.md` dicevano «nessun codice copiato», e V2 era già pubblica.
  Corretta la dicitura dappertutto (sezione «Sources» del README, commento dell'unità, `FONTI.md`);
  l'utente: «basta l'attribuzione».
- V3, la rete: indirizzi IPv4 e IPv6 (il primo modo di contare i gruppi accettava `:1::2`: riscritto
  dividendo ai due lati di `::`), Punycode scritto dalla RFC 3492 e provato contro il codec `idna` di
  Python, domini con l'elenco IANA dentro la libreria (un'unità scritta da `tools/tlds.py`), posta, URL.
- Il primo uso vero: `PspIsEmail` chiama la libreria. Prima del commit, il confronto promesso fra vecchio e
  nuovo su 61 indirizzi: 24 differenze. Passano in più i segni dello standard e i domini con lettere
  accentate; non passano più i domini inesistenti e quelli riservati alle prove, che però erano negli
  script (`ordini@bottega.example`). Proposte tre strade; l'utente ha scelto la severa, col motivo che
  conta: il codice è pubblico, e un'eccezione per i nomi di prova direbbe a un malintenzionato quali
  indirizzi finti passano. Script e test ora usano `example.com`.
- Due cose di Blaise costate tempo, ora in `CLAUDE.md`: un commento a graffe che contiene `\d{4}` o i segni
  `{|}~` si chiude lì; la stessa variabile passata come `const` e come `out` si azzera.
- Verifiche: libreria 42 test (sei giri); progetto 256 test, `prova.sh`, `confronta.sh`, bottega, col
  commit fissato e senza `VALIDATOR_SRC`.

## 2026-12-23 — Validazione: il piano e le cifre di controllo (V1)

- L'utente ha chiesto una libreria nuova, `validator`, «blocco fondamentale» come `basedb`, `authdb` e
  `logkit`, sul modello di Apache Commons Validator (`routines`), e di valutare se farla nascere come
  modulo a sé invece che dentro la bottega. Scelto il modulo a sé: sono routine pure con un elenco e casi di
  prova già noti, e `logkit` era nata così; il rischio (un'interfaccia comoda nei test e scomoda nel sito)
  si copre usando la prima routine nel motore già alla terza tappa.
- Due correzioni dell'utente al piano. «Perché funzioni e non classi?»: aveva ragione, le classi danno una
  base comune (una sola regola `Check` nei moduli, validatori del sito alla pari), la configurazione
  nell'oggetto e il disegno di Apache (`CodeValidator` che contiene una cifra di controllo). Poi
  openutils-spring, che ricordava gestire bene i moduli: letti i sorgenti (Maven Central, 2.0 e i tag 0.4).
  La parte dei moduli è piccola, ma mette insieme quattro cose che a noi mancano: conversioni decise una
  volta, regole dichiarate sulla classe, errori come codici con l'etichetta del campo, un tag per campo.
  Il piano è passato da sette a nove tappe (`NEXT_SESSION.md`); le regole si dichiareranno nei due modi,
  classe Pascal o file del sito, per scelta dell'utente.
- Visto in Blaise 0.17: `Text.Regex` ha un tetto di passi per ricerca (un'espressione scritta male non
  blocca una pagina), `Numerics.Decimal` c'è, Punycode no (va scritto per i domini con lettere accentate).
- V1: `validator.checkdigit`, 13 test. `TCheckDigit` (verifica e calcolo, nessuna eccezione: un codice che
  non si può controllare è sbagliato), `TModulusCheckDigit` per le routine a pesi e modulo, undici routine.
  I valori giusti dei test sono stati prima controllati con una seconda implementazione in Python: due che
  erano stati scritti a memoria erano sbagliati e sono stati tolti. Una differenza voluta da Apache: SEDOL
  rifiuta il calcolo su un codice che ha già sette caratteri. Un test usa le istanze condivise da otto
  thread.
- Nello stesso giro: sei aggiunte a `CLAUDE.md` dalla revisione della sessione (nomi in inglese negli
  esempi, attese che cambiano con una migrazione della bottega, come si aspetta la CI, che cosa provare a
  una versione nuova di Blaise, le API di `logkit`, come fermare MariaDB e MySQL di prova).

## 2026-12-23 — Registri: le righe in una tabella (K5 e K6)

- Ultime due tappe del terzo piano dei registri. Nella libreria (`logkit.database`, 79 test):
  `TDatabaseAppender` fa di ogni evento una riga, e la dà da scrivere a un oggetto del programma
  (`TLogRowWriter`), come la posta: la libreria resta senza dipendenze e non conosce basi di dati.
  Colonne da modelli o dal momento dell'evento, righe a gruppi (`bufferSize`, `bufferMillis`), pausa
  dopo un errore (`reconnectIntervalMillis`), tipo `Database` nel file.
- Le scelte dell'utente: la tabella la dichiara il sito con una migrazione (l'appender non crea
  nulla); niente `literal`. Per la seconda, chi scrive `columnMapping.X.literal` si vede rifiutare il
  file con la spiegazione, e i nomi di tabella e colonne (gli unici testi che entrano nell'istruzione)
  devono essere lettere, cifre e sottolineature. Un test manda come messaggio un testo con apici e un
  `drop table`: arriva intero nella colonna, su SQLite e sui tre server.
- Nel motore (`psplogdb.pas`): chi scrive prende una connessione sua dalle basi di `--db` (una
  `TPspDbSession`, come fanno le sessioni nella base), una transazione per gruppo. All'avvio, dopo le
  migrazioni, il server chiede alla base quelle colonne di quella tabella (`select … where 1 = 0`) e
  non parte se mancano: scoprirlo dalla prima riga persa sarebbe stato tardi.
- Il momento si scrive come un `TInstant` delle pagine, così `DB.FieldInstant` lo rilegge; il valore
  arriva dalla libreria come millisecondi, in testo.
- Nella bottega: `migrazioni/014_app_logs.sql`, `TAppLogDao` (sola lettura), `/admin/errori`. La
  prova usa i tre avvisi che il server scrive quando un amministratore cambia un livello.
- Un avviso nuovo per un appender `Database` senza coda: su SQLite una pagina con una transazione
  aperta sulla stessa base terrebbe ferma la riga fino al tempo massimo.
- Nei test del motore i nomi degli appender sono passati all'inglese (`queue`, `mail`), come nel
  resto; anche nel messaggio che spiega come mettere una coda davanti a un appender TLS.
- Numeri: 256 test (anche coi tre server), `prova.sh` 137, bottega 248.

## 2026-12-23 — Blaise 0.17.0

- L'utente ha segnalato l'uscita della v0.17.0 (https://github.com/graemeg/blaise/discussions/293) e
  chiesto di passarci. `toolchain.version`: tag `v0.17.0`, commit `a95836ec`, la sua release,
  `BLAISE_BRIDGE` vuoto.
- Provata prima in una cartella a parte (`PSP_TOOLS=~/.cache/psp-017`), lasciando intatti gli strumenti
  che funzionavano. Al primo giro il compilatore nasceva rotto («undefined symbol: _AtomicCASInt32»):
  ogni tappa prendeva la libreria di base accanto al programma che compilava, non quella dei sorgenti.
  `toolchain.sh` ora passa `--rtl-src` e una `--rtl-cache` vuota a ogni tappa, scrive `rtl-src` nel
  `blaise.cfg` del compilatore finito, e riscarica il programma della release quando cambia (prima
  teneva quello che trovava).
- Nessuna riga di codice cambiata, né nel progetto né nelle quattro librerie, nonostante i controlli
  nuovi (ogni indice, parametri `const`, contatori dei `for`): `basedb` 28 test, `migrationsdb` 15,
  `authdb` 20, `logkit` 73 (le prime tre anche contro PostgreSQL, MariaDB e MySQL); il progetto 255
  test, `prova.sh` 135, `confronta.sh`, bottega, e test e `confronta.sh` di nuovo coi tre server.
- `segnalazione/`: memoria ferma a 100 000 e 300 000 giri in tutti i modi (384–456 KB; `fiber_leak`
  2,2 MB), `@Result` compila, `Format` giusto, `deadline_crash` 500 000 richieste senza errori (7,8 MB).
- L'arresto con `Halt` al posto di `_exit`: 100 su 100 con esito 0, come col rimedio. Non dimostra
  che il difetto non ci sia più (la build di K3 dava 0 su 160 col compilatore vecchio).
- Non misurata la velocità.

## 2026-12-23 — Registri: HTTP verso il raccoglitore (K4), e un arresto che cadeva

- In `logkit` (`e14e372`, 73 test): `THttpAppender` sopra `TLogConnection`. Una richiesta per riga o a
  gruppi; non 2xx e nessuna risposta sono righe non scritte; la connessione resta aperta; `https` col
  TLS di K3. Il corpo è il testo delle righe (NDJSON col layout JSON): i formati di Loki e di
  Elasticsearch, che il piano nominava, vogliono un involucro loro e non sono fatti.
- Per far partire un gruppo rimasto a metà serviva qualcuno che guardasse l'ora. `PspLogTick` gira in
  una fibra, e lì il TLS non si può usare: lo fa il thread della coda `Async`, che ora si sveglia una
  volta al secondo e chiama `Idle` degli appender che ha dietro (attesa a tempo sulla condizione).
- **La CI di K3 era fallita** sulle due verifiche del TLS: in locale passavano. La causa non è dimostrata (dalla CI non si
  vedono i file): `openssl s_server` serve una connessione alla volta, e lì è un OpenSSL più vecchio. Ora `tools/ascolta.py` sa fare il TLS (anche
  fermo a 1.2), una connessione per thread, e `prova.sh` usa lui.
- **Un arresto ordinato su tredici finiva con un errore di segmento.** `prova.sh` ha fallito una volta
  «il server si ferma in ordine (esito 0)». Riprodotto con 80 avvii e arresti: 6 con esito 139 nel
  programma nuovo, 0 su 160 in quello di K3. Tolta l'allocazione dal risveglio della coda: ancora 6.
  Tolta l'attesa a tempo: 3. Tolto il giro al secondo dell'`Http`: 9. Non erano i registri. Con `gdb`:
  il thread principale dentro `exit()` (`SweepThisThread`), chiamata da `Halt` in `PulseFiber`, mentre
  un altro thread dello scheduler era in `McPollReactor` → `ReactorFdCount` → `_ClassRelease` su un
  oggetto già liberato. `Halt` smonta il programma mentre gli altri thread girano; quanto spesso si
  veda dipende dalla disposizione del programma (i due avevano `WeakMutex` a indirizzi diversi). Ora
  `psphttp`, finito l'arresto, esce con `_exit`: 100 arresti su 100 con esito 0.
- L'utente ha chiesto nomi in inglese negli esempi («appender.coda»): rinominati gli identificativi
  in `prova.sh`, nella prova della bottega e in `TECNICO.md` (`queue`, `mail`, `requests`, `far`…).
  La prima passata ha saltato quelli scritti dopo un `\n` di `printf`, e una prova è rimasta appesa
  a una FIFO che nessuno apriva: corretto, e rifatto tutto.
- `prova.sh`: 135 verifiche (righe a gruppi a un raccoglitore HTTP, intestazione, un 503).

## 2026-12-22 — Registri: TLS verso il raccoglitore (K3)

- In `logkit` (`e7da4d7`, 65 test): la connessione è una classe sua (`TLogConnection`), con il TLS
  sopra; `protocol = SSL` per `Socket` e `Syslog`. Il certificato e il nome si verificano sempre.
- La libreria di Blaise ha un TLS 1.3 scritto in Pascal, cliente e server, che si appoggia a una presa
  già aperta: si è partiti da quello, e i test hanno un server TLS loro (in un thread). Il side agent
  ha fatto notare che un raccoglitore fermo a TLS 1.2 lo avrebbe rifiutato (verificato:
  `openssl s_server -tls1_2` risponde «protocol_version»). Ora si usa OpenSSL 3 quando la macchina lo
  ha (caricato a tempo d'esecuzione, come già fa il cliente OpenID Connect) e il TLS di Blaise solo
  quando manca. Provato a mano contro `openssl s_server` con `-tls1_2` e `-tls1_3`.
- Sotto lo scheduler delle fibre il TLS parcheggia la fibra: con il lucchetto dell'appender in mano
  sarebbe un blocco. La libreria rifiuta la connessione dentro una fibra, e il server ferma l'avvio
  per un appender TLS senza `Async` davanti.
- Con il TLS l'altro capo manda dati che nessuno legge, e lo sguardo con `recv` non vedeva più la
  chiusura: ora la si chiede a `poll` (`POLLRDHUP`), anche senza TLS.
- Per i test serviva un certificato: creato con `openssl` dopo l'OK dell'utente al comando
  (`src/test/tls` in `logkit`: una CA di prova, un certificato per `localhost`, la sua chiave, che
  non protegge nulla). Vale dieci anni.
- L'avviso delle scritture fallite ora porta il motivo dato dal TLS. `prova.sh`: 132 verifiche (righe
  cifrate a un raccoglitore fermo a TLS 1.2; certificato non riconosciuto; avvio rifiutato senza coda).

## 2026-12-22 — Registri: syslog (K2)

- In `logkit` (`e3f3a50`, 60 test): unità `logkit.syslog`, `TSyslogLayout` (RFC 5424 e il
  formato BSD della RFC 3164), e il tipo `Syslog` nel file: un `Socket` con quel layout. Il nome della
  macchina viene da `gethostname` (Blaise non lo dà), il processo da `GetProcessID`.
- Scelte: il contesto dell'evento nei dati strutturati (`[mdc@32473 request="…"]`), col numero
  d'impresa degli esempi finché chi configura non dice il suo; un messaggio è sempre una riga; in TCP
  la separazione è la fine riga (`newLine`), la più diffusa, non la lunghezza davanti.
- Provato contro un `rsyslogd` 8.2604 vero, avviato da utente con un file suo (`~/.cache/psp/syslog`,
  porta 5514, UDP e TCP): dodici messaggi, nei due formati e nei due protocolli, con lettere accentate,
  un'eccezione e un contesto con virgolette e parentesi quadre. Priorità, versione, momento, macchina,
  programma, processo, dati strutturati e testo letti tutti giusti.
- Nota del side agent accolta prima del commit: col formato BSD come predefinito (quello di log4j)
  l'identificativo della richiesta spariva, e il nome del logger non c'era in nessuno dei due formati.
  Ora il predefinito è RFC 5424 e il logger è il primo dei dati strutturati (davanti al testo in BSD),
  con `includeLogger = false` per toglierlo. Riprovato contro lo stesso `rsyslogd`.
- `prova.sh`: 129 verifiche (un messaggio RFC 5424 per richiesta, col contesto, al raccoglitore finto).

## 2026-12-22 — Registri: le righe a un'altra macchina (K1), e un difetto della compressione

- L'utente ha chiesto gli appender di rete e di base di dati di log4j (pagine «network» e «database»
  del suo manuale, in `FONTI.md`). Piano K1–K6 approvato, davanti alla posta con TLS; sue scelte: prima
  la rete, tabella dei registri da una migrazione, niente `literal`. Di log4j non si prendono JPA,
  Cassandra, CouchDB (li sta togliendo lui) e MongoDB.
- K1, in `logkit` (`5bfbfde`, 55 test): unità `logkit.socket`, `TSocketAppender`, tipo `Socket` nel
  file. Scelte: nessuna connessione alla creazione (un raccoglitore spento non ferma il programma); una
  riga che non parte è contata e persa; dopo una connessione fallita si aspetta
  `reconnectionDelayMillis` senza far aspettare le righe; la presa non blocca mai dentro il sistema e
  le attese sono nostre (`poll` con un limite: 2 s per collegarsi, 2 s per chi non legge); prima di ogni
  riga uno sguardo (`recv` con `MSG_PEEK`) per sapere se l'altro capo ha chiuso, così un raccoglitore
  riavviato costa una riga e non due. Non si usano `TTcpClient` e le funzioni per le fibre di Blaise:
  parcheggerebbero la fibra col lucchetto dell'appender in mano.
- La prova dal vivo ha trovato un caso che i test non avevano: `localhost` qui è `::1` prima di
  `127.0.0.1`, UDP «si collega» a chiunque, e col raccoglitore su IPv4 tutte le righe andavano perse in
  silenzio. Ora dopo un rifiuto riferito dal sistema si passa all'indirizzo successivo (test nella
  libreria; in `prova.sh` l'appender UDP usa apposta `localhost`).
- Nel motore: avviso per un `Socket` senza coda davanti (a ogni lettura del file, anche sull'uscita
  degli errori); il testo delle scritture fallite nomina anche la rete. `tools/ascolta.py`, un
  raccoglitore finto. `prova.sh`: 128 verifiche (tre nuove: arrivo in TCP e UDP, l'avviso, raccoglitore
  fermo e ripartito).
- **Difetto di H5 trovato ripetendo i test della libreria** (1 giro su 12, poi 15 su 300): con la
  compressione, `TestFilesPutAsideAreCompressed` dava due giri invece di tre. Strumentato: «Cannot
  move to …/app.1.log: file exists». Mentre il thread che comprime rinomina e cancella, l'elenco della
  cartella fatto per scegliere il numero saltava un file che c'era, e il numero scelto era già preso;
  il file restava dov'era (nessuna riga persa) e il giro si rifaceva più tardi. Ieri venticinque giri
  di fila erano passati. Corretto: il numero non è mai più basso dell'ultimo dato per quei nomi, né
  quello di un file che esiste; 400 giri su 400. Il perché dell'elenco incompleto non è dimostrato.
- Non misurata la velocità: il percorso di una richiesta non è cambiato (il numero si calcola solo
  quando un file viene messo da parte).

## 2026-12-22 — Registri: i file messi da parte, compressi (H5)

- Scelta dell'utente: «Deflate in Pascal» invece di zlib. Prima di scriverne uno si è guardata la
  libreria di Blaise: al commit fissato ha già `Compression.Deflate` e `Compression.Gzip`. Misurato:
  22 MB di registro diventano 2,40 MB in 0,59 s (gzip di sistema: 2,31 MB in 0,16 s), e `gzip -t` e
  `zcat` lo rileggono identico, anche a pezzi da 1 MB concatenati (membri gzip: 0,3% in più). Si usa
  quello: nessuna libreria di sistema, nessun deflate nostro da mantenere.
- In `logkit` (`ebd7f10`, 49 test): unità `logkit.gzip` (`LogGzipFile`, che legge e comprime un
  megabyte alla volta e conserva la data del file; `TLogCompressor`, un thread che vive finché c'è da
  fare). Un `filePattern` che finisce in `.gz` sposta il file col nome senza `.gz` e lo passa al
  compressore; numeri e `strategy.max` contano insieme i compressi e i non ancora compressi; un file
  cancellato perché di troppo mentre lo si comprimeva non lascia la sua copia; ciò che un programma
  fermato ha lasciato non compresso si comprime al giro dopo. La chiusura non aspetta.
- Nel motore nulla da cambiare (il modello passa dal file dei registri). Verifica nuova in
  `prova.sh` (125): i file compressi letti da `gzip -t` e `zcat`, righe tante quante quelle dirette.
- Sotto carico (JSON, giri da 1 MB, quattro serie da 40 000): 76–78 000 richieste al secondo con la
  compressione, 76–79 000 senza, 80–82 000 senza registri; 38,8 MB in 0,67 MB; 160 004 righe intere
  su 160 004; memoria uguale (17–20 MB).

## 2026-12-22 — Registri: le prove che mancavano, e un difetto trovato

L'utente ha chiesto di provare tutto ciò che si poteva della lista «non provato» dei registri.

- **Difetto trovato (H2)**: all'arresto con SIGTERM la coda di un appender `Async` non veniva scritta.
  `psphttp` esce con `Halt(0)` da dentro lo scheduler, e `PspLogShutdown` stava dopo
  `RunSchedulerMC`, dove non si arriva. La verifica di `prova.sh` passava perché la coda a quel punto
  era già vuota. Trovato con una FIFO letta piano: 5 235 richieste servite, 4 262 righe arrivate.
  Corretto con un gancio d'arresto (`TLastThings` in `pspdmain.pas`: sessioni, poi registri); verifica
  nuova in `prova.sh` (FIFO che nessuno legge per tre secondi: col programma di prima 351 righe su
  801, ora tutte).
- **Mancanza trovata**: un disco pieno (`/dev/full`) non fermava le pagine ma nessuno lo diceva (lo ha
  notato anche il side agent). Ora `psplog.pas` riferisce sull'uscita degli errori quanti eventi ogni
  appender non è riuscito a scrivere; verifica in `prova.sh` (124 verifiche).
- Provati e andati bene: un server SMTP vero (aiosmtpd) con l'oggetto accentato riletto dal modulo
  `email` di Python; relay che tace e relay spento; coda davanti a un disco lento (FIFO a 40 KB al
  secondo: 8 237 richieste dirette, 9 334 con la coda che aspetta, 773 464 con quella che scarta, e
  l'avviso); `filePattern` da btrfs a tmpfs; cambio di minuto e cambio d'ora veri (alle 19:00);
  `logrotate` vero con SIGHUP; due programmi sullo stesso file che ruota (nessuna riga persa o rotta
  in una prova); la pagina dei logger in un'istantanea di Firefox e 1 515 cambi di livello sotto
  40 000 pagine; i 255 test e `confronta.sh` (223 verifiche) con PostgreSQL, MariaDB, MySQL 8 e
  Valkey accesi.
- Errore mio durante le prove: il server lasciato ad aspettare le 19:00 stava sulla porta 8195, che
  è quella della prova dell'emporio dentro `prova.sh`: un «FAIL» che non era un difetto.
- Resta non provato: un relay su Internet, un programma di posta vero, un cambio di giorno o di mese
  vero, `systemctl reload` (serve root), la pagina dei logger a mano in un browser.

## 2026-12-22 — Registri: la pagina dei logger (H4)

- Nel motore (`psplog.pas`): `PspLogLoggers` (i logger creati finora, la radice per prima, col livello
  suo, quello in vigore e i nomi degli appender) e `PspLogSetLevel` (cambia il livello di uno, o lo
  rimette a quello di sopra; rifiuta nomi e livelli che non vanno; scrive una riga `warn` di
  `psp.server` con chi l'ha fatto). La libreria non è cambiata: aveva già tutto (`LoggerNames`,
  `SetLevel`, `InheritLevel`). Test `LevelsWhileTheServerRuns` (255 test).
- Nella bottega `/admin/logger` (`TAdminLoggerController`, vista `admin/logger.psp`, voce «Logger»
  nel menu), solo per l'amministratore: una tabella coi logger e una scelta accanto a ognuno, più un
  modulo per un nome non in elenco. L'idea è `Log4jConfigurationServlet` di openutils-log4j. Il nome:
  non `/admin/registri` come nel piano, perché «Registro» nella bottega è già l'elenco delle azioni.
  Ogni cambio va nel registro dell'area (gruppo `logger`).
- Il cambio non si scrive nel file: vale fino alla rilettura (deciso dall'utente). Provato dal vivo in
  `prova.sh` della bottega: livello cambiato, file toccato, dopo sette secondi il livello è quello del
  file. Cinque verifiche nuove (245).
- Un'attesa del test era sbagliata alla prima stesura (`AssertEquals(0, Pos(…))` su una riga che c'è):
  il test falliva, non passava per errore.

## 2026-12-22 — Registri: una posta per gli errori (H3)

- In `logkit` (`c02bf6d`, 44 test): `TMailAppender`, tipo `SMTP` nel file. Le tre idee di openutils-log4j
  in una classe: l'oggetto composto da un modello (`DynamicSubjectSMTPAppender`), le righe di prima nel
  testo (`AlternateSMTPAppender`), gli errori uguali contati e riassunti a tempo scaduto
  (`ExtendedSmtpAppender`, da cui anche l'idea di mascherare i numeri per decidere che cosa è «uguale»).
  In più un tetto all'ora.
- La libreria non parla SMTP: resta senza dipendenze, e chi spedisce è un oggetto del programma
  (`TLogMailSender`, `LogMailUse`). Nel motore è la posta del server. Non ha un thread suo: il tempo dei
  riassunti lo guarda quando arriva un altro evento, al secondo (`LogMailTick`, dalla fibra dei
  registri) e alla chiusura; per non far aspettare la richiesta va dietro un `Async`.
- Un errore mio trovato dal test: l'azzeramento di chi spedisce era finito, per una sostituzione nel
  punto sbagliato, dentro la funzione che riferisce le righe scartate (ogni cinque secondi la posta dei
  registri sarebbe sparita). Il test dell'avvio senza posta l'ha mostrato subito.
- Rifatta la misura della coda a fine tappa (stesso script, tre giri): senza registri 79-82 000 al
  secondo, JSON diretto 77-78 000, dietro la coda 74-75 000, con lo scarto 73-76 000 (nessuna riga
  scartata questa volta). Tutta la macchina era un po' più lenta che un'ora prima, ma la coda resta
  sotto: costa fra lo 0 e il 5%, e la frase «non cambia» scritta in H2 è corretta nei documenti e nel
  README della libreria (`5faa3de`, solo testo).
- 1 test nel motore (254), 2 verifiche dal vivo (122): l'errore di una pagina arriva nella cartella
  della posta con l'oggetto dal modello e quelli uguali diventano un riassunto; un appender SMTP senza
  `--mail` ferma l'avvio.

## 2026-12-22 — Registri: l'appender asincrono (H2)

- In `logkit` (`08abd83`, 38 test): `TAsyncAppender`, tipo `Async` nel file. Chi scrive mette l'evento in
  una coda limitata e prosegue; un thread di sistema dell'appender (non una fibra: una scrittura ferma
  il thread) prende tutto ciò che aspetta in una volta e lo dà agli appender dietro, che compongono il
  testo e scrivono. Coda piena: si aspetta (predefinito, come in log4j) oppure si scarta contando. Il
  contesto dell'evento è copiato all'ingresso. `TLogCondition` (pthread) accanto a `TLogLock`.
- Test senza attese a tempo: un appender col cancello tiene fermo il thread dentro una scrittura, così
  «la coda è piena» è uno stato certo e non una gara. Venticinque giri di fila, tutti uguali.
- Nel motore: `PspLogShutdown` all'arresto ordinato e a ogni uscita dopo l'avvio dei registri (tredici
  `Halt` passano ora da `LeaveWith`); le righe scartate si dicono sull'uscita degli errori e su
  `psp.server`.
- **Misure** (`ab -k -n 40000 -c 64`, tre giri): senza registri 84-88 000 al secondo; JSON in un file che
  ruota 79-82 000; lo stesso dietro la coda 79 000; con `blocking = false` 79-80 000 e 1 683 righe
  scartate su 120 003 (contate). Nei tre casi con la coda che aspetta le righe sono tutte: 120 003 su
  120 003, intere, identificativi distinti. Quindi qui la coda non dà nulla: il disco è veloce e la
  scrittura è già una parte piccola della richiesta. Contro il programma di prima (`e7e925e`, quattro
  giri): con `--log` 82,7-84,4 contro 82,5-83,8 mila, senza 85,9-88,1 contro 83,2-90,8 mila.
- 1 test nuovo nel motore (253), una verifica dal vivo (120): le richieste passate dalla coda sono tante
  quante quelle scritte dirette, attraverso due riletture del file, un SIGHUP e l'arresto.

## 2026-12-22 — Registri: dove vanno i file messi da parte (H1, `filePattern`)

- L'utente, prima della posta: «serve potenziare filePattern e aggiungere gli appender asincroni», e
  prendere ciò che c'era in openutils-log4j (Apache-2.0). Letto il suo sorgente: archivio in un'altra
  cartella, posta per gli errori, pagina dei livelli, stack filtrato. Piano H1–H4; lo stack filtrato no,
  perché Blaise non dà lo stack di un'eccezione (provato con un programma di tre procedure: solo
  «Runtime error 217»).
- **H1** in `logkit` (`5de3ba9`, 32 test): `filePattern` come in log4j2. `%d{…}` è il momento della prima
  riga del file e decide il periodo (ora, giorno, mese); `%i` un numero che riparte dal più alto rimasto;
  cartelle create, anche con la data dentro.
- **Una nota del side agent, giusta**: la prima stesura riconosceva i file «suoi» da come comincia e
  finisce il nome; con un modello come `archivio/%d{yyyy-MM-dd}.log` e `strategy.max` avrebbe cancellato
  qualunque file della cartella. Ora il nome intero si confronta col modello (testo fisso dov'è, cifre
  dove vanno data e numero), il nome deve avere un testo fisso all'inizio o alla fine, e c'è un test con
  file estranei nella cartella. Lo stesso confronto vale per i nomi senza modello.
- Un file che non si riesce a mettere da parte non perde righe: si conta (`RollFailures`) e si riprova
  quando si è scritto altrettanto, non a ogni riga.
- Nel motore: nessun codice, la chiave passa dal file di `--log-config`; una verifica dal vivo in
  `prova.sh` (119).

## 2026-12-22 — I registri nelle pagine e negli oggetti del sito (G4)

- **`Log` nelle pagine**: `Log.Trace`, `Debug`, `Info`, `Warn`, `Error` e `Log.Enabled('debug')`. Ogni
  pagina ha il suo logger, col nome preso dal percorso (`/admin/ordini.psp` → `page.admin.ordini`, la
  vista di un controller → `view.…`): come in log4j un logger per classe, qui uno per pagina, e il livello
  si regola per pagina o per cartella. `Request.Id` dà l'identificativo della richiesta.
- **Lo script non riempie il disco**: al più 1000 righe per richiesta (poi un avviso e basta), testi
  tagliati a 8192 byte, a capo e caratteri di controllo resi `?` dal layout.
- **Negli oggetti del sito** (`TPspBean`): `LogInfo`, `LogWarn`, `LogError`, `LogDebug`, `LogTrace`,
  `LogIsDebug`, col logger `site.NomeDellaClasse` e la richiesta nel contesto. Nella bottega il gestore
  degli errori scrive lì (era un `WriteLn`) e la conferma scrive «ordine … ricevuto».
- 4 test nuovi (252), `tests/pagine/registro.psp` con la sua risposta registrata, una verifica nuova nella
  prova della bottega (240), che ora parte con un file dei registri: è la prima prova dal vivo di
  `--log-config` su un sito compilato.

## 2026-12-22 — I registri: la libreria logkit e il motore sopra di lei (G1, G2, G3)

- **Che cosa manca.** L'utente ha chiesto che cosa manca al framework rispetto a ciò che si usa nel 2026;
  dall'elenco (registri, posta con TLS, intestazioni di sicurezza, salute e misure, lavori in sottofondo,
  cache HTTP, Argon2id, OpenAPI, cliente di prova, passkey, lingue) ha scelto di partire dai registri, in
  una libreria a sé ispirata a log4j: nome `logkit`, configurazione nel formato `.properties`.
- **G1 e G2, la libreria** (https://github.com/francescotinti/logkit, in inglese, senza dipendenze, 27
  test): logger a gerarchia con livello ereditato e additività, appender (uscita, file, file che ruotano
  per dimensione e per giorno, memoria) con soglia, layout a modello (`%d %-5p %c - %m%n`, `%X{chiave}`)
  e JSON, configurazione da un testo `.properties` (`rootLogger`, `logger.X.name`, `appender.X.type`,
  `${env:NOME:-valore}`) che non applica nulla se qualcosa è sbagliato, e che si rilegge.
- **Il contesto non è legato al thread.** In log4j i valori di una richiesta stanno nel `ThreadContext`;
  in Blaise una fibra può riprendere su un altro thread e una memoria «per fibra» non c'è (`async.fibers`
  ha solo `CurrentFiberTask`). Scelta: il pezzo di lavoro possiede un `TLogContext` e scrive con logger
  legati a lui (`TBoundLogger`); il motore passa i valori all'evento (`LogWith`).
- **G3, il motore** (`psplog.pas`): le richieste sono eventi di `psp.access`, l'errore di una pagina di
  `psp.page`, avvio e sessioni di `psp.server`, poi `psp.migrations` e `psp.mail`. `--log=FILE` scrive
  le stesse righe di prima (`confronta.sh` le confronta con quelle registrate: uguali); `--log-config` e
  `--log-level` sono nuove; ogni risposta porta `X-Request-Id` (quello del proxy se innocuo, o uno nuovo) e
  lo stesso valore è nei registri; SIGHUP riapre i file. 6 test nuovi nel motore (248), 10 verifiche nuove
  in `prova.sh` (118).
- **Un peggioramento trovato misurando.** Con `--log` la prima versione andava a 58 000 richieste al
  secondo contro le 83 000 del programma di prima (stessa macchina, `ab -k -n 40000 -c 64`, pagina minima;
  senza registro nessuna differenza). Misurato a pezzi dentro la libreria: comporre la data costava 3,8 µs
  (un `Copy` per ogni posizione del formato), e tutto avveniva sotto l'unico lucchetto del deposito. Ora
  la data costa 0,9 µs, il testo lo compone chi scrive fuori da ogni lucchetto, e ogni appender ha il suo
  solo per la scrittura: 68–81 000 in quattro prove contro 77–84 000, e 77–80 000 col JSON e il file che
  ruota (`ab`, con un thread solo, a queste velocità è il limite). In ogni prova 40 001 righe su 40 001
  richieste, tutte intere, anche in JSON col file che ruota (dieci file, identificativi tutti distinti).
- **Inciampi.** Un commento `{ … }` con dentro `%X{request}` o `${nome}` si chiude alla prima graffa
  (tre volte: ora `(* … *)`). Il test del file riletto falliva ogni tanto: due versioni del file con la
  stessa lunghezza scritte nello stesso millisecondo; ora si confronta il testo, non l'ora di modifica.
- **Non verificato**: `logrotate` vero con `systemctl reload`; un cambio di giorno vero; un disco pieno;
  i siti compilati con `--log-config` dal vivo. All'inizio di una build è stato dato un `kill` all'emporio
  sulla porta 8090 senza guardare prima se era acceso e di chi era: se lo era, ora è fermo.

## 2026-12-22 — Il primo ingresso con Google, e la provenienza nel registro

- **L'utente è entrato nella bottega con Google**, a mano in un browser: è la prima prova con un
  fornitore vero (client registrato da lui, ritorno a `http://localhost:8091/admin/ritorno`,
  identificativo e segreto nell'ambiente). L'utente `info`, amministratore, è stato prima mandato ad
  attivare il secondo fattore con un'applicazione vera sul telefono, inquadrando il codice QR
  (prima prova del codice di `pspqr.pas` con un telefono vero), poi è entrato col codice.
- Guardando il registro dopo quell'ingresso: la riga «accesso riuscito» non diceva «da Google». La
  bottega scriveva la provenienza solo quando si entra nella stessa richiesta del ritorno dal
  fornitore; a un amministratore dopo il fornitore si chiede il codice, l'ingresso si chiude una
  richiesta dopo, e ciò che il fornitore aveva affermato non c'era più.
- Rimedio nel motore: `TPspAuth.EnteredFrom`. Chi resta a metà strada porta nella sessione, accanto
  a «chi aspetta il codice», l'emittente da cui è arrivato; `LoginCode` e `TotpConfirm` lo rileggono
  prima di `Entered`. La bottega scrive il registro con quello. Verifica in `prova.sh` della bottega:
  la riga dell'amministratore entrato col codice ha «da» e l'indirizzo del fornitore.

## 2026-12-22 — La libreria authdb, tappa L2: i depositi

- Token personali, valori monouso e secondo fattore erano in `pspauth.pas`, scritti con le
  istruzioni delle pagine (`Db().Query`). Ora sono tre classi della libreria (`TTokenStore`,
  `TOnceStore`, `TSecondFactorStore`) sopra le connessioni di `basedb`.
- **Un deposito non tiene né connessione né orologio**: ogni chiamata riceve la connessione e l'ora.
  Così lavora dentro la transazione di chi chiama, uno solo serve tutte le richieste, e un test
  sposta il tempo senza aspettare (il codice di trenta secondi dopo, il token scaduto fra due giorni).
  Il nome delle tabelle si dà alla creazione (il motore dà `psp_…`), controllato perché finisce
  nel testo dell'SQL; i valori restano parametri.
- Il motore dà ai depositi la connessione della pagina con un metodo nuovo,
  `TPspDbSession.Connection`: stessa connessione delle istruzioni del sito, chiusa o rimessa da
  parte a fine richiesta come prima.
- Errori: quelli d'uso (`EAuthStore`, con `Fault` e `Detail`) tornano i messaggi italiani di prima
  attraverso `PspStoreText`; quelli della base diventano `EPspDbError` col testo di `PspDbText`.
  I 242 test del motore sono passati senza toccarne uno.
- **Provato per la prima volta sui tre server**: lo stesso scenario dei test gira su SQLite,
  PostgreSQL 18, MariaDB 11.8 e MySQL 8.4. È ciò che restava «non provato» dalle tappe A3, B3, B5 e
  T1. Unica differenza trovata: l'elenco dei token «per nome» mette maiuscole e minuscole
  nell'ordine della base (PostgreSQL non come SQLite); il test usa nomi in minuscolo.
- `pspauth.pas` è sceso da 1 539 a circa 1 420 righe; `TPspToken` è la classe della libreria.

## 2026-12-22 — La libreria authdb, tappa L1

- Con l'OK dell'utente: repository nuovo e pubblico, https://github.com/francescotinti/authdb, in inglese
  come `basedb` e `migrationsdb`. Dentro le quattro unità che non toccano la base: parole d'ordine e
  token, codici a tempo, JWT in lettura, cliente OpenID Connect.
- **Gli errori portano le parti, non il testo**: `EPassword.Fault`, `TJwtProblem`, `EOidc` con `Fault`,
  `Request`, `Name`, `Detail`, `Status`. Il cliente OpenID ha un metodo `ErrorText` da riscrivere:
  `TPspOidcClient` del motore deriva da quello della libreria e lo riscrive in italiano, così i messaggi
  di prima sono rimasti uguali lettera per lettera.
- Nel motore le quattro unità sono rimaste come strato sottile coi nomi `Psp…`: nessun'altra unità,
  nessun sito e nessun test del motore è cambiato. È la verifica migliore: gli stessi 242 test, coi
  messaggi in italiano attesi, passano sopra la libreria.
- Nella libreria i test sono quelli del motore portati in inglese (14: i vettori delle RFC e i token
  firmati da openssl). Non portati: la prova in rete e il fornitore finto, che restano qui.
- Scelte piccole: il codice QR resta nel motore (non è autenticazione); la libreria dipende da `basedb`
  per il mutex, e ne avrà bisogno davvero con i depositi (tappa L2).

## 2026-12-22 — OpenID Connect, tappa C2: la bottega

- «Entra con…» nella pagina d'accesso, se l'ambiente configura il fornitore (`fornitoreconfig.pas`, come
  il primo amministratore: mai nei sorgenti) e il sito ha un indirizzo pubblico. Due indirizzi:
  `/admin/fornitore` (la partenza) e `/admin/ritorno`. Il cliente è uno per processo, creato alla prima
  richiesta (l'indirizzo pubblico si conosce solo allora).
- L'utente si trova dall'indirizzo di posta del profilo, che nella tabella è unico, e solo se verificato
  dal fornitore. Nessuno nasce. Il secondo fattore non ha chiesto nulla: `LoginExternal` risponde come
  `Login`, e il controller manda a `/admin/codice` o `/admin/attiva` come dopo la parola.
- Il motivo di un rifiuto va nel registro (`TAccesso.Refused` legge `ExternalReason`), non in pagina.
- `http://` verso il fornitore solo se è questa macchina: il confronto guarda dove finisce il nome
  (`http://127.0.0.1.altrove.example` è rifiutato all'avvio, ed è fra le verifiche).
- Verifiche: `prova.sh` della bottega da 226 a 239, col fornitore finto acceso dallo script sulla porta
  dopo le due dei server (e fermato dallo script, anche se esce prima: la lezione della CI di C1): il
  giro intero, il ritorno ripetuto, un altro browser, uno sconosciuto, un indirizzo non verificato, il
  «no» detto al fornitore, l'amministratore col codice, il fornitore spento (502).
  Non provato: a mano in un browser; un fornitore vero.

## 2026-12-22 — OpenID Connect, tappa C1: il cliente nel motore

- Le due risposte dell'utente: chi entra da un fornitore deve esistere già fra gli utenti; il secondo
  fattore nostro si chiede comunque agli amministratori. La seconda non ha chiesto codice: `LoginExternal`
  finisce in `SignInStep`, come `Login`.
- Blaise aveva già tutto: `Net.Http.Client` (con le fibre), HTTPS da OpenSSL caricato a richiesta, la
  verifica RSA PKCS#1 (`Security.Rsa`, moduli da 2048 bit in su), SHA-256, JSON. Scritto da noi: Base64
  per indirizzi, la lettura del JWT, il cliente (`pspoidc.pas`), i due metodi di `TPspAuth`.
- Scelte: solo il giro «authorization code» con PKCE e `nonce`; solo RS256 (`none` e HS256 rifiutati
  prima di cercare una chiave); il documento del fornitore tenuto un'ora, le chiavi rilette per un «kid»
  sconosciuto ma non più di una volta al minuto; i rimandi non si seguono; il segreto del sito
  nell'intestazione, nel corpo solo se il fornitore dichiara solo quello. Il motore non crea utenti e non
  conserva il token.
- Il ritorno vale una volta: ciò che la sessione ricorda si toglie prima di guardarlo, così uno «state»
  sbagliato brucia la partenza.
- **Trovato provando**: senza `InstallOpenSSLProvider` il cliente HTTPS di Blaise non parte («no
  GTlsProvider»), e il nostro `Fetch` nascondeva il motivo. Ora l'unità lo installa (la libreria si
  carica comunque solo alla prima richiesta) e il motivo arriva nel messaggio.
- Microsoft `common` dichiara l'emittente `…/{tenantid}/v2.0`: rifiutato, a ragione; va usato l'indirizzo
  col proprio «tenant».
- Verifiche: 242 test (otto nuovi). I token dei test sono firmati da openssl
  (`tools/fornitore_finto.py --vettori`), venti casi; il giro intero contro il fornitore finto in rete
  (`PSP_TEST_OIDC=http://127.0.0.1:8298`, anche nella CI); documento e chiavi di Google in HTTPS;
  `self-signed`, `wrong.host`, `expired` e `untrusted-root` di badssl.com tutti rifiutati (e raggiungibili
  con `curl -k`). Non provato: un ingresso vero con un fornitore vero.
- La prima CI è fallita per colpa della prova, non del codice: il fornitore finto restava acceso sulla
  porta 8198, che `prova.sh` dà poi a un server della bottega (8197 + 1); quel server non partiva e
  `tools/codice.py` leggeva una base vuota. Ora la porta è la 8298 e il passo lo ferma.

## 2026-12-22 — Codici QR (`pspqr.pas`) e il codice nella pagina di attivazione

- Chiesto dall'utente dopo la tappa T2 («crea il generatore di QR code»). Unità nuova nel motore, senza
  dipendenze: modo a byte, versione scelta da sé (1–40), quattro livelli, le otto maschere con la scelta
  per punteggio, uscita in SVG (una fila di quadretti scuri è un rettangolo solo). Alle pagine:
  `QrCode(testo)` e `QrCode(testo, livello)`.
- Scartato: i modi numerico e alfanumerico (un indirizzo `otpauth://` ha minuscole: va comunque a byte);
  un'immagine PNG (serve un compressore; l'SVG si ridimensiona da sé).
- **Verifica** con due programmi che non sono nostri, in un ambiente Python sotto `~/.cache/psp/qr-venv`:
  zxing-cpp legge i codici (513 testi casuali di lunghezze da 1 al massimo, quattro livelli: tutti letti,
  col testo giusto; in tre casi zxing ha visto anche un secondo codice a barre inesistente nell'immagine
  grande); segno, a codice pieno, dà la stessa griglia quadretto per quadretto in tutte le 160 coppie di
  versione e livello (e un byte sotto il pieno zxing legge tutte le 160). La maschera scelta è la stessa
  di segno in 103 casi su 160: la regola del disegno «a mirino» è contata in modo un po' diverso (qui:
  1-1-3-1-1 con quattro chiari da una parte, dentro la griglia); ogni maschera dà un codice valido.
- Dove le griglie differiscono da segno (testo che non riempie il codice) la differenza è sua: mette un
  byte a zero in più prima dei byte di riempimento `EC 11`. Visto leggendo i byte dalle due griglie.
- Tempi: 2,4 ms per l'indirizzo del secondo fattore (versione 8, 49 quadretti), 29 ms per la versione 40.
- La bottega mostra il codice in `/admin/attiva`, sopra la chiave da scrivere a mano. In `confronta.sh`
  il disegno è mascherato (cambia col segreto).
- Verifiche: 234 test (tre nuovi, più i casi di `QrCode` nel test delle funzioni di utilità), pagina
  `tests/pagine/qr.psp` registrata (i suoi tre codici riletti con zxing dal file registrato, lettere
  accentate comprese), bottega 226, `prova.sh`, `confronta.sh`. Non provato: un telefono vero.
- Risposte dell'utente per OpenID Connect: l'utente deve esistere già nella tabella («per il momento
  sì»); il secondo fattore nostro si chiede comunque agli amministratori.

## 2026-12-22 — Secondo fattore, tappa T2: la bottega

- `TAccesso`: `SecondFactor := True`, obbligatorio per il ruolo `amministratore`; attivazioni e rimozioni
  nel registro. Due controller nuovi accanto a quello d'accesso (`/admin/codice`, `/admin/attiva`), fuori
  dalla guardia come `/admin/entra`: decidono loro, da `PendingStep`, se chi arriva ha titolo.
- I codici di riserva si mostrano come il token dell'API: dopo un rimando, una volta (`Flash`,
  `no-store`). Scartato «nella risposta del POST»: ricaricare la pagina avrebbe chiesto di reinviare.
- Dal profilo si rifanno i codici e si toglie il secondo fattore, ridando un codice. Lasciato anche
  all'amministratore (al prossimo ingresso lo riattiva): è il modo di cambiare telefono.
- Telefono perso: la casella nella scheda dell'utente (un altro amministratore), e `BOTTEGA_ADMIN_RESET=1`
  per l'unico amministratore, che ora toglie anche il secondo fattore.
- Il recupero per posta non andava toccato: dopo la parola nuova rimanda alla pagina d'accesso, non fa
  entrare.
- Script: `tools/codice.py` calcola il codice dal segreto nella base (e azzera l'ultimo passo usato:
  le prove non aspettano mezzo minuto). È scritto con `hmac` di Python: che i suoi codici entrino è
  anche la controprova del calcolo fatto in Pascal. `entra NOME PAROLA` in `examples/bottega/prova.sh`
  fa nome, parola e secondo fattore; `prova.sh` e `confronta.sh` della radice attivano l'amministratore.
- `confronta.sh`: due differenze volute, registrate e lette (le pagine nuove con chiave e codici
  mascherati, la sezione nel profilo, una riga di registro in più, le due tabelle, il passo 13).
- Verifiche: bottega 225 (undici nuove), `./build.sh` 231 test, `prova.sh`, `confronta.sh` due volte di
  fila. Non provato: un telefono vero.

## 2026-12-22 — Secondo fattore, tappa T1: i codici a tempo nel motore

I quattro punti confermati dall'utente: segreto in una tabella del motore, dieci codici di riserva,
l'amministratore obbligato, i token delle API senza.

- `psptotp.pas`: HMAC-SHA1 (`PspHmacSha1`, in `psppassword`), Base32, HOTP e TOTP, coi vettori delle RFC
  2202, 4648, 4226 e 6238 nei test. SHA-1, sei cifre, trenta secondi: ciò che ogni applicazione capisce.
- **Chi ha dato la parola e non il codice non è entrato**: sta nella sessione come «a metà strada»
  (`psp.auth.pending`, dieci minuti), e nessuna regola, guardia o pagina lo vede come utente. Lo stesso
  stato serve all'obbligo: l'amministratore senza secondo fattore riceve `plEnroll` e da lì può solo
  attivarlo (`TotpBegin`, `TotpConfirm`, che alla conferma lo fa entrare). Così «non entra altrove finché
  non lo fa» non chiede nulla alle guardie del sito: scartata la strada «entrato, ma con un segno che ogni
  guardia deve guardare», dove una guardia dimenticata è un buco.
- Chi è a metà strada con il secondo fattore già attivo non può rifarsi il segreto (`TotpBegin` rifiuta):
  altrimenti la parola rubata basterebbe.
- Un codice vale una volta: l'ultimo passo usato sta nella riga, e passa la richiesta la cui `update …
  where last_step < :passo` cambia la riga. Finestra di un passo prima e uno dopo.
- Limite: 5 codici sbagliati per utente ogni cinque minuti (`MaxCodes`), per utente e non per indirizzo,
  perché chi prova i codici ha già la parola.
- `SignInStep`: far entrare qualcuno dopo un collegamento di recupero senza saltare il secondo fattore
  (`SignIn` resta, e lo salta: è per chi sa che cosa fa).
- Acceso solo se il sito lo dice (`SecondFactor := True`): un sito che ha i token ma non la tabella nuova
  continua a funzionare.
- Non fatto, scritto in `NEXT_SESSION.md`: il codice QR, il segreto cifrato, «ricorda questo dispositivo».
- Verifiche: 231 test (due nuovi), anche con PostgreSQL, MariaDB, MySQL 8 e Valkey; `confronta.sh`,
  `prova.sh`, bottega 214 (non cambia: non l'ha ancora acceso).

## 2026-12-22 — Sessioni nei depositi esterni: si scrivono solo i valori cambiati

Scelta dell'utente, dopo la nota sul «vince l'ultimo che scrive»: come Spring Session, una riga (o un
campo) per valore.

- `TPspSessionBackend` ora parla di **campi**: `Load` li dà tutti, `Save` riceve quelli cambiati e quelli
  tolti, più la scadenza per tutta la sessione. Il deposito in memoria tiene per ogni sessione i nomi
  cambiati e tolti dall'ultima scrittura (`Changed`, `Removed`; solo se c'è un deposito esterno), e a
  inizio richiesta mette ciò che non ha ancora scritto **sopra** ciò che rilegge, invece di tenersi la sua
  copia intera.
- Token dei moduli e durata sono campi a sé (`m:csrf`, `m:timeout`): due programmi che ne cambiano uno
  ciascuno non si pestano.
- **I token monouso dei moduli** erano un valore solo (la lista): due programmi, uno che ne consuma uno e
  uno che ne emette un altro, si sarebbero pestati proprio lì. Ora ognuno è un valore suo
  (`psp.once.TOKEN`), che si toglie quando è usato: per questo i depositi sanno anche togliere.
- Base di dati: tabella `psp_session_values`, chiave `(id, name)` con `name` = impronta del nome (lunghezza
  fissa per qualunque nome), `data` = nome e testo in esadecimale. Scrittura in una transazione, ogni
  campo «via la riga, poi di nuovo»: scartati `update` poi `insert` (su MySQL un valore riscritto uguale
  dice «nessuna riga cambiata») e l'inserimento che fallisce (su PostgreSQL annulla la transazione). La
  tabella `psp_sessions` di un'ora prima non c'è più.
- Redis: un hash per sessione, scrittura in `MULTI` … `EXEC` (`HSET`, `HDEL`, `EXPIRE`) mandata in un
  colpo solo; il cliente ora legge anche le risposte a elenco.
- Inciampo: `PspFromHex` allunga il testo un byte alla volta (lento su decine di KB): nel deposito c'è
  una conversione sua, in un passaggio.
- Verifiche: 229 test con PostgreSQL, MariaDB, MySQL 8 e Valkey accesi (due programmi che cambiano
  insieme valori diversi li ritrovano entrambi, su tutti e quattro); `confronta.sh` con tutti;
  `prova.sh`; bottega 214. Non misurato: il costo sotto carico.

## 2026-12-22 — Autenticazione, tappa B6 (seconda parte): Redis, e il token monouso fra più programmi

- **Dove sta Redis**: l'utente l'aveva pensato dentro `basedb`, poi ha lasciato libera la scelta. Sta nel
  motore: `basedb` resta una libreria di sole basi SQL. `pspredis.pas` non dipende dal resto (solo
  `SysUtils`, `StrUtils` e libc), così può diventare una libreria a sé.
- `pspredis.pas`: RESP2 su un socket di libc come `pspmail` (tempo massimo per lettura e scrittura,
  `TCP_NODELAY`); `GET`, `SET` con `EX` e `NX`, `DEL`, `PING`, `AUTH`, `SELECT`. Una risposta
  «-ERR» è un'eccezione e la connessione resta buona; un errore del socket la segna da buttare.
- `pspsessionredis.pas`: una chiave per sessione, scadenza del server; connessioni tenute da parte, e una
  ripresa che non risponde più si rifà una volta.
- **Una nota arrivata all'utente** diceva, a ragione, che il disegno della prima parte (sessione scritta
  intera, vince l'ultimo) l'avevo scelto senza chiederglielo, e che `Session.CheckOnce` valeva solo dentro
  un programma. Il secondo punto è corretto qui: `TPspSessionBackend.Claim`, un'operazione sola del
  deposito (inserimento con chiave primaria nella base, `SET … NX` in Redis) che riesce al primo che la
  chiede. Il primo punto resta, scritto fra le cose da decidere.
- Inciampi: sostituire «end.» in un file il cui commento contiene «TPspSessionBackend.» colpisce il
  commento; nei comandi di prova `grep 'a\\|b'` con due barre non trova nulla (mi ha nascosto righe «ok»
  che c'erano).
- Server di prova: Valkey 9 scompattato dal pacchetto di Fedora in `~/.cache/psp/redis` (`start.sh`, porta
  63799, parola `segreto`). Nella CI un servizio `valkey/valkey:8` e `PSP_TEST_REDIS`.
- Verifiche: 229 test, con PostgreSQL, MariaDB, MySQL 8 e Valkey accesi; `confronta.sh` con tutti e
  quattro (due `pspd` sulla stessa sessione in Redis, riavvio, cinque rifiuti dell'opzione); una volta
  `errore-lenta.psp` su MySQL 8 ha dato il suo fallimento noto, alla seconda no. `prova.sh`, bottega 214.

## 2026-12-22 — Autenticazione, tappa B6 (prima parte): le sessioni in una base di dati

Le sessioni stavano solo nella memoria del processo (e su file, per il riavvio): due programmi dietro lo
stesso indirizzo non le condividevano.

- `TPspSessionBackend` (`pspsession.pas`): quattro operazioni (`Load`, `Save`, `Remove`, `Purge`) su una
  sessione come testo solo. **Il deposito in memoria resta davanti** e nessuno dei suoi metodi cambia:
  `Touch` (inizio richiesta) rilegge dal deposito esterno, `Flush` (fine richiesta, nuovo) riscrive se la
  sessione è cambiata. Scartata l'alternativa di leggere e scrivere a ogni `Session['x']`: una pagina
  farebbe decine di istruzioni SQL.
- Le letture e le scritture esterne stanno fuori dal blocco del deposito (non fermano le altre richieste);
  una copia con modifiche non ancora scritte non viene sostituita da ciò che si rilegge.
- `pspsessiondb.pas`: tabella `psp_sessions`, creata dal server all'avvio (su MySQL `mediumtext`: il
  testo passa i 64 KB). Scrivere è `update`, poi `insert` se nessuna riga è cambiata, poi di nuovo
  `update` se l'inserimento fallisce: MySQL dice «nessuna riga cambiata» anche quando la riga c'è già
  uguale.
- Opzione `--session-store=db:NOME` (anche nel file di configurazione); rifiutata insieme a `--sessions`.
- Verifiche: 227 test (due depositi in memoria davanti a uno esterno finto; SQLite; il deposito intero su
  PostgreSQL, MariaDB e MySQL 8 dal vivo); `confronta.sh`: due `pspd` sulla stessa base vedono la stessa
  sessione, che dopo il riavvio c'è ancora, e i tre rifiuti dell'opzione. `prova.sh`, bottega 214.
- Deciso con l'utente: Redis non entra in `basedb`; sarà un'unità a sé nel motore.

## 2026-12-21 — Autenticazione, tappa B5 (seconda parte): il modulo che non si invia due volte

`Session.OnceToken` e `Session.CheckOnce(v)` nelle pagine, `OnceToken` e `OnceValid` (campo `once`) nei
controller: un token nuovo a ogni richiesta, buono per un invio solo.

- Sta **nella sessione**, non nella base: fra i suoi valori, sotto `psp.once`, i token uno dopo l'altro (32
  cifre ciascuno, al più sedici: il più vecchio esce). Così si salva con le sessioni su file e segue i dati
  quando l'identificativo cambia, senza un campo nuovo nel formato. Si toglie sotto il blocco del deposito:
  di due invii insieme passa uno solo.
- `OnceToken` apre la sessione (a differenza di `CsrfToken`): è scritto nel manuale, con la regola di
  usarlo solo nei moduli che non si devono ripetere.
- `Put` del deposito e i due metodi nuovi passano da una sola procedura (`Replace`) che tiene il conto
  dei byte della sessione.
- Inciampo: il nome di un membro di `Session` va anche in `SessionMembers` (controllo a compilazione),
  non solo nel `case` che lo esegue.
- Verifiche: 225 test (deposito, pagine, controller); `tests/pagine/monouso.psp` con lo scambio
  `monouso` in `confronta.sh` (file nuovo in `tests/attese/scambi`, nove righe in più nel registro).
  Non fatto: l'uso nella conferma dell'ordine della bottega.

## 2026-12-21 — Autenticazione, tappa B4: il token mostrato dopo un rimando

Nella bottega il token appena creato era nella risposta del `POST`: ricaricare la pagina ne creava un
altro. Ora il `POST` rimanda al profilo, che lo mostra una volta (`Flash`, con `Cache-Control: no-store`).
Non sono serviti i valori monouso di B5: un messaggio che si legge una volta c'era già. Il prezzo, scritto
nei documenti: fino alla richiesta dopo il testo sta nella sessione di chi l'ha chiesto. Verifiche: bottega
214 (il token si legge dalla pagina dopo il rimando, e ricaricando non c'è più), `confronta.sh` uguale.

## 2026-12-21 — Autenticazione, tappa B5 (prima parte): i valori monouso

Un valore che vale una volta sola e scade: ciò che la bottega faceva a mano per il collegamento di recupero.

- `TPspAuth.IssueOnce(Scopo, Carico, Minuti)` dà 64 cifre da mandare; nella tabella `psp_once` (stessa base
  dei token, passo compilato `TPspOnceTableStep`) resta l'impronta. `PeekOnce` guarda senza usare,
  `ConsumeOnce` usa (vince chi toglie la riga: una volta sola anche fra due richieste insieme), `DropOnce`
  toglie gli altri dello stesso utente. Gli scaduti si tolgono a ogni emissione.
- **Lo scopo fa parte della chiave**: un valore nato per il recupero non vale come invito.
- **Bottega**: il recupero della parola passa di qui. `TRecuperoDao` è tolto; la tabella `recuperi` resta
  nelle basi nate prima (un file di migrazione applicato non si tocca) e non si usa più. Il modulo ora usa
  il collegamento con `ConsumeOnce` subito prima di cambiare la parola: prima due invii insieme potevano
  passare entrambi.
- Il test dei server (PostgreSQL, MySQL) crea anche `psp_once`; `confronta.sh` nasconde le colonne nuove
  che cambiano a ogni giro. Verifiche: 222 test; bottega 214 (le dodici del recupero passano senza cambiare
  altro che il modo di far scadere un collegamento); in `tests/attese` la riga di `recuperi` sparisce e
  compare la migrazione 12.
- Rimandata a un commit suo la seconda parte: il token dei moduli che non si può rimandare.

## 2026-12-21 — Autenticazione, tappa B3: token sbagliati e token vecchi

- **Limite ai token sbagliati**: un `Bearer` che non vale (forma, segreto, scaduto, revocato, utente che non
  vale più) conta per l'indirizzo di chi chiama; dopo 20 in 5 minuti (`MaxTokenFailures`, `WaitSeconds`) i
  token da quell'indirizzo non si guardano più, senza leggere la base, e un indirizzo protetto risponde 429
  con `Retry-After`. Si contano solo i falliti, quindi al limitatore serve sapere se una chiave è già oltre
  senza contare: `TPspRateLimiter.Over`, nuovo. Un token giusto non azzera il conto: chi ne ha uno suo non
  deve poterlo usare per ricominciare a provare.
- **Pulizia**: `PurgeTokens(Giorni)` toglie i revocati e gli scaduti da più di N giorni; `IssueToken` la
  chiama da sé (30 giorni), senza un processo a parte. La storia resta nel registro del sito, non nella tabella.
- Verifiche: 221 test (pulizia e limite nel test dei token); bottega 214 (25 token inventati, poi 429 anche
  per uno giusto, mentre leggere senza token resta libero); `prova.sh` e `confronta.sh` senza differenze.

## 2026-12-21 — Autenticazione, tappa B2: tornare dove si voleva andare

Chi chiede un indirizzo protetto senza essere entrato viene rimandato alla pagina d'accesso; dopo l'ingresso
ora può tornare lì.

- `TPspAuth.RememberReturn(Indirizzo)` lo mette in sessione, `ReturnAddress(Altrimenti)` lo restituisce una
  volta sola. La regola `<protect>` che rimanda lo ricorda da sé (percorso e ciò che segue il «?»).
- **Mai fuori dal sito** (un «open redirect» servirebbe a chi manda collegamenti ingannevoli): si accetta
  solo un indirizzo che comincia con una «/» sola, senza «\», senza spazi né caratteri di controllo, al più
  2000 caratteri; e solo per richieste `GET` (un modulo inviato non si ripete).
- **Bottega**: la guardia lo ricorda, il controller d'ingresso ci torna solo se l'indirizzo è nell'area e il
  ruolo lo ammette (altrimenti chi ha «ordini» finirebbe sul 403 dei prodotti). `ZonaDi` ora toglie ciò che
  segue il «?».
- Verifiche: 221 test; bottega 213; in `tests/attese` una riga sola cambiata (dopo l'ingresso si va al
  profilo, chiesto prima, invece che agli ordini).

## 2026-12-21 — Autenticazione, tappa B1: le regole anche per pagine e file della radice

Una regola `<protect>` copriva solo i controller: un file vero della radice ha la precedenza e usciva a
chiunque (lo ricordava anche una nota arrivata durante A4). Ora la regola vale per tutto ciò che sta sotto `path`.

- **Un cancello, non un secondo controllo**: prima di servire un file o una pagina, `pspserver` chiede al
  dispatcher una voce (`GateEntry`) e la esegue come un controller. Così le regole restano scritte una volta
  sola (`Guard`): stesso rimando, stesso 401, stessa pagina del 403. Se passano, la risposta dice
  `GatePassed` e il server serve il file come sempre. Senza regole che lo coprono non c'è cancello: un sito
  senza `<protect>` non paga nulla.
- **Il percorso sul disco**: le regole si guardano sull'indirizzo chiesto *e* sul percorso del file dentro la
  radice. Lo stesso file si può chiedere in più modi (`%2F`, barre doppie, `..`, la cartella al posto del
  suo `index.psp`): guardare solo l'indirizzo avrebbe lasciato una strada. La prova dal vivo ne tenta nove.
- **Tolto il rifiuto all'avvio** per una cartella col nome di una regola: non serve più, e `path="/"` ora
  protegge davvero tutto (anche il foglio di stile, se non sta in `except`).
- **Costi accettati**: una pagina protetta fa due passate (regole, poi pagina); un file sotto una regola
  apre la sessione.
- **Una verifica sbagliata di A4, trovata qui**: la prova «token storpiato» cambiava l'ultima cifra in `0`;
  se era già `0` (una volta su sedici) il token restava valido, cancellava un prodotto e tre verifiche
  fallivano. Non era un difetto del programma. Ora la cifra diventa di sicuro diversa.
- Verifiche: 221 test (il cancello nei test delle regole), `prova.sh` della bottega a 213 (tre giri di
  fila), `prova.sh` e `confronta.sh` senza differenze.

## 2026-12-21 — Autenticazione, tappa A4: la bottega sopra il motore

L'area riservata della bottega e la sua API non hanno più un accesso scritto a mano: usano `TPspAuth`.

- **`TAccesso`** (`controllers/admin/accessoadmin.pas`) deriva da `TPspAuth`: `FindByName` e `FindById`
  con `TUtenteDao`, il registro negli agganci (`Entered`, `Refused`, `Left`, `TokenIssued`,
  `TokenRevoked`), `TokenBase` la base del sito. Dal controller d'ingresso sono spariti limite ai tentativi,
  impronta finta, chiavi di sessione: resta un `case` sui tre esiti di `Login`. L'unità non si chiama
  `accesso` perché il nome coprirebbe la proprietà `Accesso` di chi la riceve.
- **La guardia resta** (`TAdminGuard`), ma chiede al motore chi è entrato. Non è diventata una regola
  `<protect path="/admin">`: senza utenti l'area risponde 404 (non deve far sapere che esiste) e la regola,
  che passa prima degli intercettori, rimanderebbe alla pagina d'ingresso; e il 403 dell'area mostra una
  vista col menù di chi è entrato, che riempie la guardia. Le regole servono dove il caso è semplice: l'API.
- **`/api/prodotti`**: via `TApiGuard` e la chiave fissa `BOTTEGA_API_KEY`. Per scrivere serve un token
  personale con l'ambito `scrittura`, di un utente il cui ruolo cambia il catalogo: una riga di
  `context.xml` (`<protect … methods role scope>`). Il ruolo si guarda a ogni richiesta: tolto il ruolo, il
  token smette di scrivere. Ogni scrittura va nel registro col nome dell'utente e l'identificativo del token
  (`TokenId`, nuovo in `TPspAuth`).
- **I token dal profilo** (`/admin/profilo`): si creano (nome, ambito, giorni), si vedono una volta, si
  revocano. «scrittura» non si offre a chi non cambia il catalogo. La tabella nasce da un passo compilato,
  numero 11, accanto ai dieci file di `migrazioni/`.
- **Nel motore**, emerso dall'uso: `KeepSession(Versione)` (chi cambia la parola dal profilo resta dentro; va
  chiamata dopo aver riconosciuto chi è dentro, altrimenti la sessione porta già la versione vecchia: il
  primo test l'ha mostrato), `ClearAttempts(Nome)` (dopo un recupero riuscito), `TokenId`.
- **Verifiche**: le 196 verifiche d'accesso, ruoli, limite e recupero della bottega sono passate senza
  cambiarle, col motore sotto. Nuove: token (creazione, una sola vista, solo l'impronta nella base), 401
  senza token o con la sessione del browser, 403 per ambito e per ruolo, revoca, caduta al cambio di parola,
  registro, e il rifiuto all'avvio per una cartella della radice col nome di una regola (non era mai stato
  provato dal vivo). `prova.sh` della bottega: 210. `tests/attese`: solo aggiunte (la sezione dei token nel
  profilo, il gruppo «token» nel filtro del registro, la riga della migrazione 11).

## 2026-12-21 — Autenticazione, tappa A3: i token personali per le API

Un utente entrato fa nascere un token (`IssueToken`), un programma lo manda in `Authorization: Bearer psp_…`,
e sugli indirizzi `api="true"` quel token riempie lo stesso `CurrentUser` della sessione.

- **Opachi, non JWT** (scelta dell'utente): `psp_` + sedici cifre che lo nominano + `_` + quarantotto di
  segreto. Si cerca per le sedici cifre (chiave primaria), si confronta l'impronta SHA-256 a tempo costante.
  Nella base non c'è mai il segreto.
- **Dove sta la tabella**: il sito dice solo il nome della base (`TokenBase`); l'SQL è nel motore, uguale sui
  tre motori (niente contatori automatici: la chiave è il nome del token; i momenti sono secondi dal 1970).
  La crea una migrazione compilata, `TPspTokenTableStep`, che il sito registra col suo numero.
- **Quando cade**: revoca, scadenza, utente non attivo, parola cambiata (porta la versione dell'utente).
- **Ambito e metodo nelle regole**: `<protect path methods scope>`. Serve alla bottega: leggere
  `/api/prodotti` è libero, scrivere vuole un token con l'ambito. Con la sessione l'ambito non si guarda.
- **Un token non ne fa nascere altri**: emissione, elenco e revoca vogliono la sessione.
- **Le istruzioni girano su un'istruzione a parte** (`Db().Query`), non su quella principale della
  richiesta, che può essere a metà nelle mani di un DAO.
- **Verifiche**: 221 test (`TokensForApis`; la tabella provata anche su PostgreSQL, MariaDB e MySQL 8 dentro
  `Servers`), `prova.sh` 108, `confronta.sh` coi tre server. Non provato: le istruzioni di `TPspAuth`
  (insert, select, update) contro PostgreSQL e MySQL dal vivo: lì è provata solo la tabella.

## 2026-12-21 — Autenticazione, tappa A2: le regole nel file del sito

`<protect path role login except>`: quali indirizzi vogliono qualcuno che è entrato, e con quale ruolo.

- **Dove gira**: nel dispatcher, un passo nuovo (`Guard`) prima degli intercettori. Non è un intercettore
  perché un intercettore che dice di no non può mostrare una vista: qui il 403 passa dalla classe degli errori
  del sito (`Forbidden`, caso nuovo accanto a `Missing` e `NotAllowed`), con la testata delle altre pagine.
- **Anche per gli indirizzi che non esistono** sotto una regola: chi non è entrato viene rimandato all'accesso
  e non scopre che cosa c'è.
- **API**: su un indirizzo `api="true"` il dispatcher dice a `TPspAuth` di non guardare la sessione
  (`IgnoreSession`): lì il token dei moduli non c'è, e il cookie del visitatore potrebbe arrivare da un altro
  sito. Vale anche senza regole, per il controller che chiede `CurrentUser`. Fino alla tappa A3 un indirizzo
  API coperto da una regola risponde sempre 401.
- **Il limite**: le regole coprono i controller, non i file della radice. Per non lasciare un buco in silenzio,
  una cartella della radice col nome di una regola ferma l'avvio (controllo scritto, **non provato dal vivo**:
  `pspd` non ha una classe `TPspAuth`; si proverà con la bottega nella tappa A4).
- **Verifiche**: 220 test (`ProtectedAddresses`), `prova.sh` 108, `confronta.sh`.

## 2026-12-21 — Autenticazione, tappa A1: chi è entrato

Piano approvato dall'utente il 2026-12-21, quattro tappe: A1 chi è entrato, A2 le regole nel file del sito, A3
i token per le API, A4 la bottega sopra il motore. Le scelte dell'utente: token opachi (non JWT), la tabella
degli utenti resta del sito, regole in XML per i casi semplici e intercettori per il resto. In più, approvate
insieme: il cookie di sessione non vale sugli indirizzi `api="true"`, il limite ai tentativi dentro `Login`,
lo stesso tempo per utente inesistente e parola sbagliata, sessioni e token che cadono al cambio della parola,
token con prefisso, ultimo uso e ambito, ingressi e token nel registro della bottega.

- **A1**: `pspauth.pas`. `TPspAuth` è un servizio che il sito deriva (`FindByName`, `FindById`: dove stanno
  gli utenti) e dichiara nel file del sito; chi lo riceve ha `Login`, `Logout`, `CurrentUser`, `HasRole`,
  `SignIn`. È ciò che la bottega fa a mano in `TAdminGuard` e `TAdminEntraController`, portato nel motore.
- **Perché una classe da derivare e non un «cercatore» a parte**: il generatore conosce solo le classi delle
  unità che legge, e una proprietà di tipo `TPspAuth` (classe del motore) non l'avrebbe accettata. Con la
  classe derivata basta una riga nel generatore (`TPspAuth` conta come servizio) e il sito inietta il suo DAO
  nella sua classe, come sempre.
- **Per richiesta, mai singleton**: tiene chi è entrato; uno per tutto il server direbbe a tutti lo stesso
  utente. Il file del sito lo rifiuta all'avvio.
- **Verifiche**: 219 test (uno nuovo, `WhoIsLoggedIn`), `prova.sh` 108, `confronta.sh`. Nulla cambia per i
  siti che ci sono: la bottega passa al motore nella tappa A4.

## 2026-12-21 — Tappe L1 e L2: la libreria migrationsdb, e il motore sopra di lei

Le migrazioni sono uscite dal motore in una libreria a sé, come i driver in `basedb`:
https://github.com/francescotinti/migrationsdb (pubblica, MIT, in inglese; l'utente aveva dato l'OK a crearla).

- **Che cosa c'è**: `migrationsdb.script` (il taglio dell'SQL, `run-if-zero`) e `migrationsdb.migrator`
  (`TMigrator`: piano, applicazione, stato; passi in codice; esecutori per altre estensioni). 15 test,
  passati anche contro PostgreSQL, MariaDB e MySQL; con un indirizzo sbagliato il test dei server fallisce
  (quindi li prova davvero).
- **Le scelte**, diverse da com'era nel motore: la connessione è di chi chiama; il nome della tabella è un
  parametro (accettato solo se è un identificatore, perché entra nell'SQL); niente registro globale dei
  passi; i file `.psp` sono diventati il caso generale «un esecutore per estensione».
- **I messaggi**: tradurre frasi inglesi con parti variabili sarebbe stato fragile. La libreria solleva
  `EMigration` con le parti dell'errore (che cosa, dove, quale file, che riga, che cosa è rimasto) e il
  motore compone da quelle il testo italiano di prima (`PspMigrationText`): i test del motore sui messaggi
  sono rimasti gli stessi, salvo uno (un `.psp` senza interprete ora fallisce quando tocca a lui, non prima
  di cominciare).
- **Nel motore**: `pspmigrate.pas` da 777 righe a 270; quattro test (taglio, nomi, condizioni) sono
  passati alla libreria: 218 nel motore, 15 nella libreria. `toolchain.sh` clona e installa anche lei;
  ogni modulo ne dichiara la dipendenza.
- **Verifiche**: con la copia locale e poi **senza** (`MIGRATIONSDB_COMMIT` fissato): 218 test coi tre
  server, `prova.sh` 108, `confronta.sh` (tre server), bottega 202.

## 2026-12-20 — Migrazioni in Pascal, tappa P2: i file .psp

Una migrazione può essere una pagina: `NNN_nome.psp` nella cartella, nella numerazione dei file SQL.

- **Come gira**: `TPspEngine.RenderMigration` la esegue come `global.psp`. Il punto delicato era la
  transazione: l'oggetto `DB` di una pagina apre connessioni sue, e su SQLite una seconda connessione che
  scrive mentre la migrazione ha la sua transazione aperta resterebbe bloccata. Quindi la sessione dei dati
  della pagina riceve **in prestito** la connessione del migratore (`TPspDbSession.Lend`): per quella base
  `DB` lavora nella transazione della migrazione, non la può aprire né chiudere, e a fine pagina non la
  chiude.
- Il migratore non conosce l'interprete: riceve un esecutore (`TPspMigrationRunner`), che nel server è il
  motore delle pagine. È la forma che servirà alla libreria.
- **Bottega**: i dati dimostrativi (`009`) e il riempimento degli slug (`010`) erano in `global.psp`
  perché l'SQL non basta (date contate da oggi, `UrlSlug`); ora sono migrazioni, e `global.psp` ha solo
  il riporto delle date, che si ripete a ogni avvio. `confronta.sh`: la base è la stessa di prima, più le
  due righe nuove di `psp_migrations` (attesa registrata di nuovo).
- L'errore di una pagina di migrazione dice il nome del file senza il percorso del disco.
- **Verifiche**: 222 test; `prova.sh` 108 (una migrazione `.psp` fra quelle di prova); bottega 202.

## 2026-12-20 — Migrazioni in Pascal, tappa P1: i passi compilati

L'utente ha incollato il testo della pagina di openutils-dbmigration (nulla di ciò che promette mancava) e
ha approvato un piano in quattro tappe: migrazioni in Pascal in due forme (P1 compilate, P2 file `.psp`),
poi la libreria a parte `migrationsdb` (L1) e il motore che la usa (L2).

- **P1**: `TPspMigrationStep` con `Run(Connection)`, registrato dal programma con
  `PspAddMigrationStep(base, numero, nome, passo)`. È l'equivalente dei task Java di quella libreria, ed è
  il meccanismo che la libreria avrà di suo (non può contenere l'interprete).
- I passi stanno nella numerazione dei file e nella stessa transazione col loro segno; senza impronta
  (`codice` nella tabella).
- **Un messaggio che avrebbe mentito**, trovato dal test: un passo che conferma da sé la transazione e poi
  viene rifiutato lasciava scritto «non è rimasto nulla», mentre la sua riga c'era. Ora in quel caso il
  messaggio dice che ciò che aveva scritto può essere rimasto. Il testo è diventato «di questa migrazione»
  (non più «di questo file»).
- **Verifiche**: 221 test; `prova.sh` 108; `confronta.sh`; bottega 202.

## 2026-12-20 — Migrazioni, tappa M2: bottega e scheletro

I due siti con oggetti propri non creano più le tabelle in `global.psp`: lo schema è nei file SQL.

- **Dove si dichiarano**: `<migrations db="bottega" path="migrazioni"/>` nel file del sito, accanto a
  controller e DAO (è anche il modo di openutils-dbmigration: un bean nel file di Spring). Così i comandi
  d'avvio non cambiano: né `avvia.sh` (quello della bottega ha una modifica dell'utente), né le prove, né
  il servizio. `--migrations` resta per chi non ha un file del sito.
- **Bottega**: otto file, nell'ordine in cui lo schema è cresciuto. I primi tre e gli indici hanno
  `if not exists`, e le tre aggiunte di colonne `run-if-zero` su `pragma_table_info`: le basi nate
  prima passano senza cambiare. `global.psp` tiene i dati dimostrativi e le date riportate a oggi.
  **Un difetto evitato**: prima le colonne aggiunte venivano dopo i dati dimostrativi, e
  `update prodotti set in_vendita = 1` li metteva in vendita; ora che lo schema viene prima, l'insert dei
  dati dimostrativi dice `in_vendita = 1` da sé (senza, il negozio nuovo sarebbe stato vuoto: visto
  leggendo `global.psp` prima di provare). `confronta.sh`, che confronta la base riga per riga, conferma
  che il resto è uguale a prima: di diverso ha trovato solo le otto righe nuove di `psp_migrations`.
- **Scheletro**: `migrazioni/001_note.sql`; `www/global.psp` non c'è più.
- **Provato sulle basi vecchie**: una copia della base di oggi dell'utente (43 prodotti prima e dopo, otto
  file registrati, tre senza eseguirli) e una con le sole tabelle iniziali (riceve colonne, indici, tabelle).
- **Verifiche**: 220 test; `prova.sh` 108; `confronta.sh` (una risposta registrata di nuovo: le otto
  righe); bottega 202 (lo stato delle migrazioni).

## 2026-12-20 — Migrazioni, tappa M1: il motore

Lo schema di una base di dati cresce con file SQL numerati, applicati all'avvio (`pspmigrate.pas`).

- **Lo spunto**: l'utente ha indicato openutils-dbmigration. La pagina dell'archivio web non si lascia leggere
  dagli strumenti automatici; il progetto è però su Maven Central coi sorgenti (Apache 2.0), e lì si è letto
  come funziona: una lista di script con un numero di versione, eseguiti all'avvio se il numero supera quello
  scritto nella base; un interruttore `enabled`; «task» condizionali che eseguono un'istruzione solo se una
  domanda dà un certo numero (zero se non si dice altro). Prese queste tre idee. Due cose fatte diversamente,
  perché lì sono punti deboli: uno script che fallisce veniva scritto nel registro e la versione segnata lo
  stesso; il taglio delle istruzioni era un semplice «dividi al punto e virgola».
- **Com'è fatto**: `--migrations=NOME=CARTELLA` (una per base); tabella `psp_migrations` con una riga per
  file (numero, nome, impronta SHA-256, ora); ogni file nella sua transazione insieme alla sua riga; un
  errore ferma l'avvio con file e riga. Un file applicato e poi cambiato, o un numero nuovo più basso di uno
  applicato, fermano l'avvio. `--no-migrate` le salta, `--migrate-status` dice lo stato senza toccare nulla
  (esito 1 se manca qualcosa). `-- run-if-zero: DOMANDA` in testa a un file è il task condizionale.
- **Il taglio dell'SQL** rispetta testi, nomi fra virgolette, commenti, `$$…$$` di PostgreSQL e il corpo
  `BEGIN … END` di trigger e procedure (con i `CASE … END` dentro).
- **Le migrazioni non passano dal controllo delle pagine sugli apici**: usano `basedb` direttamente, con una
  connessione loro e senza tempo massimo.
- **Sviste nelle prove**: una funzione di shell avviata in sottofondo dà in `$!` la shell, non il server (lo
  dice già `CLAUDE.md`): un `pspd` è rimasto orfano sulla porta e ha fatto fallire il giro dopo. Quel
  processo poi non si è fermato con `SIGTERM`: non riprodotto in sei tentativi, annotato in
  `NEXT_SESSION.md`. Senza `--dev` la pagina d'errore non dice il motivo: la verifica guarda il 500.
- **Verifiche**: 219 test (11 nuovi, anche su PostgreSQL, MariaDB e MySQL con le variabili `PSP_TEST_*`);
  `prova.sh` 108 (tre nuove); `confronta.sh` coi tre server; bottega 201.

## 2026-12-20 — REST, tappa R5: l'API dei prodotti nella bottega

Ultima tappa di REST: tutto ciò che le quattro prima hanno messo nel motore, usato in un sito.

- **`/api/prodotti`** (`controllers/apiprodotticontroller.pas`): elenco a pagine di 20 (`PspJsonPage`),
  scheda, `POST` (201 con `Location`; il prodotto nasce fuori vendita, come dall'area riservata), `PUT`,
  `DELETE` (toglie dalla vendita: gli ordini fatti lo nominano). I dati entrano in `TProdottoDati`
  (`TPspRequestData`) e i controlli di merito rispondono 422. Cinque righe `api="true"` in `context.xml`;
  i DAO arrivano per tipo come agli altri controller.
- **Chi scrive**: `TApiGuard`, intercettore di `/api/prodotti`, confronta il `Bearer` con
  `BOTTEGA_API_KEY` dell'ambiente (almeno 16 caratteri). Senza la variabile le scritture rispondono 503 e
  leggere resta libero. Chi ha la chiave vede anche i prodotti fuori vendita. CORS: chiunque, solo `GET`.
- **La classe degli errori della bottega** guarda `WantsJson`: a chi parla JSON il motivo in JSON invece
  della pagina del sito. Per questo `IsApi` del controller è diventato pubblico.
- **Una svista nella prova**: le verifiche nuove stavano in fondo a `prova.sh`, dove il server è quello
  riavviato dalle prove dell'ambiente, senza la chiave: sette fallite su otto. Ora partono con un riavvio
  loro, e una verifica in più controlla proprio il caso senza chiave (503).
- **Verifiche**: 208 test; `prova.sh` 105; `confronta.sh`; bottega 201 (nove nuove).

## 2026-12-20 — REST, tappa R4: indirizzi API, Bearer, CORS

Fino a qui una scrittura in JSON chiedeva ancora il token dei moduli: un cliente senza cookie riceveva 403
(lo ha fatto notare anche una nota a margine). Questa tappa dà la via giusta.

- **`api="true"`** su `<controller>` e `<action>` del file del sito. L'indirizzo non chiede il token dei
  moduli; in cambio rifiuta con 415 i tre tipi di corpo che un modulo di un altro sito può inviare senza
  permesso (`application/x-www-form-urlencoded`, `multipart/form-data`, `text/plain`), che è la difesa
  solita delle API JSON contro le richieste falsificate. Gli errori sono sempre JSON, anche quelli degli
  intercettori attorno.
- **Chi chiama**: `BearerToken`, `SecretMatches` (confronto a tempo costante) e `Unauthorized` (401 con
  `WWW-Authenticate: Bearer`), da usare in un intercettore del sito. Solo il meccanismo, come deciso: il
  motore non emette token.
- **CORS**: `<cors path origin [methods headers max-age]>`. Il server aggiunge il permesso alle origini
  scritte e risponde da sé alla domanda `OPTIONS`; mai i cookie.
- **Verifiche**: 208 test; `prova.sh` 105 (una nuova, CORS dal vivo); `confronta.sh`; bottega 192.

## 2026-12-20 — REST, tappe R3 e R1bis: oggetti e liste, in entrata e in uscita

L'utente ha scelto di fare insieme l'uscita (R3) e il riempimento annidato in entrata (R1bis): usano la stessa
descrizione delle classi.

- **Generatore**: una proprietà published può essere un'altra classe del sito o `TList<TClasse>` (prima:
  «una proprietà non può essere un oggetto», e nessun tipo generico). Per le classi che ne hanno scrive sei
  funzioni in più (`Nested`, `Child`, `SetChild`, `ItemCount`, `Item`, `AddItem`); le altre classi generate
  non cambiano di una riga. Le pagine non vedono queste proprietà.
- **In entrata**: `PspActionObject` riempie anche oggetti e liste dal JSON annidato, a ogni livello con i
  controlli degli argomenti (ora anche su un testo qualunque: `PspArgumentInteger` e gli altri). Gli errori
  nominano il percorso: «`Righe[2].Quanti` non è un numero intero». Solo classi `TPspRequestData`, a ogni
  livello: lo controlla il generatore e di nuovo il motore. Tetti: 8 livelli, 1000 elementi.
- **In uscita**: `PspJsonOf` scende negli oggetti e nelle liste (16 livelli, poi errore: un ciclo);
  `TPspJsonArray.AddBean`, `TPspJsonObject.AddBean`; `PspJsonPage` per la pagina di un elenco.
- **Non fatto**: liste di testi o numeri.
- **Verifiche**: 207 test; `prova.sh` 104; `confronta.sh`; bottega 192.

## 2026-12-20 — REST, tappa R2: risposte ed errori in JSON

- **Dal controller**: `Created(indirizzo)` (201 con `Location`), `NoContent` (204), `Conflict` (409),
  `Unprocessable` (422) e `Fail(Stato, motivo)` che li regge tutti; `WantsJson` dice con chi si parla.
- **Gli errori a chi parla JSON** sono un «problema» (RFC 9457, `application/problem+json`, il
  `ProblemDetail` di Spring): `{"status":409,"title":"Conflict","detail":"…"}`. Unità nuova
  `pspproblem.pas`, scritta con `Json.Types` di Blaise. Lo ricevono `Fail` e i suoi, l'argomento sbagliato
  (400), il token (403), il metodo (405), e ciò che il server risponde da sé: 404, 405, 500 e il 400 del corpo
  illeggibile, che nella R1 era ancora HTML.
- **Chi parla JSON**: `Accept` che nomina JSON; se `Accept` non nomina né JSON né HTML (curl manda `*/*`),
  il tipo del corpo inviato. Un browser, che chiede `text/html`, riceve testo e pagine di sempre: nessuna
  risposta registrata è cambiata, salvo quella del corpo illeggibile. A chi parla JSON non vanno le pagine
  `404.psp` e `500.psp` del sito; la classe degli errori del sito, se c'è, decide lei.
- **Nota di percorso**: una nota a margine ha fatto presente che il corpo JSON è piatto (oggetti e liste
  annidati arrivano come testo). Proposta all'utente una tappa R1bis; non fatta senza il suo sì.
- **Verifiche**: 206 test; `prova.sh` 104; `confronta.sh` (una risposta riscritta e letta); bottega 192.

## 2026-12-20 — REST, tappa R1: il corpo JSON delle richieste

L'utente ha chiesto che cosa manca al progetto per i siti del 2026; dalla lista sono usciti due lavori, in
quest'ordine: REST e le migrazioni dello schema (piano in `NEXT_SESSION.md`). Questa è la prima tappa.

- **Che cosa fa**: una richiesta con `Content-Type: application/json` (o un tipo che finisce per `+json`) il
  cui corpo è un oggetto mette i suoi campi dove stanno quelli di un modulo. Così non cambia nulla a valle:
  `Request.Form` nelle pagine, `Form` nei controller, gli argomenti delle azioni e gli oggetti
  `TPspRequestData` (l'`@RequestBody` di Spring) si riempiono con le regole di sempre, e un valore sbagliato
  dà lo stesso 400. Unità nuova `pspjsonbody.pas`, sopra `Json.Reader` della libreria di Blaise.
- **Regole**: un testo passa com'è, numeri e Boolean come sono scritti, `null` è un campo che manca, una
  lista o un oggetto dentro restano testo JSON compatto. Un corpo che non è JSON valido o non è un oggetto:
  400 prima che parta la pagina o l'azione.
- **Verificato**: `PUT` e `PATCH` arrivavano già alle azioni (il dispatcher non ha un elenco chiuso di
  metodi); ora sono nei test. Il token dei moduli si legge anche dall'intestazione `X-CSRF-Token`.
  `RequestBody` nei controller dà il corpo com'è arrivato.
- **Non fatto qui**: il 400 del corpo illeggibile è ancora una pagina HTML (gli errori in JSON sono la R2);
  una lista di valori semplici non diventa un campo ripetuto (da decidere).
- **Verifiche**: 205 test; `prova.sh` 103 (due nuove); `confronta.sh` con due risposte nuove di `modulo.psp`.

## 2026-12-20 — Bottega e scheletro sul file del sito; e una trappola nelle misure (tappa 5b)

Seconda metà della tappa 5: i due siti con controller non hanno più `siteconfig.pas`. Tutto ciò che
registrava è in `context.xml` accanto a `views/` e `www/`, e i DAO arrivano nelle proprietà published invece
di essere creati dalla classe base dei controller.

- **Bottega**: `default-autowire="byType"`; nove DAO dichiarati; `TBottegaController` ha sette proprietà
  published (`Prodotti.Trova(…)` al posto di `Prodotti().Trova(…)`: 88 chiamate cambiate), l'area riservata le
  sue (`Utenti`, `Recuperi`); la guardia `TAdminGuard` è collegata a mano con `ref`, per mostrare l'altra strada.
  **Scheletro**: collegamento esplicito, un DAO. `build.sh` dà al generatore anche `dao/` (e i controller dello
  scheletro).
- **Tre difetti trovati portando i siti**, tutti nel motore:
  1. il file va letto **prima** che nasca il gestore delle richieste: il dispatcher legge gli indirizzi quando
     nasce, e con il file letto dopo ogni indirizzo dava 404 (i test del motore registrano prima, non lo vedevano);
  2. una proprietà di tipo oggetto rimasta vuota faceva **cadere il programma** alla prima richiesta (in Blaise
     un `nil` usato è un segnale, non un'eccezione). Ora ferma l'avvio: vale per gli oggetti dichiarati e per i
     controller, gli intercettori e la classe degli errori in uso (non per una classe base mai collegata a un
     indirizzo). Con autowire «nessun candidato» non lascia più `nil`: è un errore;
  3. un sito che dichiara tutto nel file, avviato senza `--context`, rispondeva 404 a tutto:
     `PspContextRequired` lo fa fermare con un messaggio.
- **La misura, e la trappola.** Pagina iniziale della bottega, 50 clienti, connessioni tenute: con 1 e 4 thread
  nessuna differenza (446 e 1 660 al secondo prima e dopo); con 24 thread da 3 330 a 2 390. Ho creduto fosse
  il conteggio dei riferimenti sugli oggetti condivisi e ho riscritto il percorso di ogni richiesta con tabelle
  di numeri e indirizzi di funzioni (il generatore scrive `X_Create` e `X_Assign`): **nessun effetto** (2 356).
  Nemmeno consegnare solo i due DAO che la pagina usa (2 370). Dividendo: il motore nuovo con la bottega di
  prima, dove l'iniezione non gira mai, era lento uguale (2 430). I campioni presi con gdb erano uguali nei due
  casi, salvo le attese sul mutex che Blaise prende a ogni oggetto liberato (`_WeakZeroSlots`: 206 contro 308
  campioni su 720). Su nove programmi, i veloci avevano tutti `WeakMutex` a 48 byte dall'inizio della sua linea
  di cache, i lenti a 0, 16 o 32. Prova decisiva: lo stesso sorgente con una variabile di 16 byte che lo sposta
  a 48 fa **3 336**, con tutta l'iniezione attiva. Quindi l'iniezione non costa nulla di misurabile, e il 28%
  è la posizione in memoria di una variabile di Blaise, che cambia a ogni modifica del programma.
  Il riempimento non è rimasto nel codice: non si controlla dove va il mutex, e la cura è di Blaise (non
  prendere il mutex se non esistono riferimenti deboli: da noi non ce ne sono). Aggiunto alla bozza per
  l'autore, non inviata.
- **Che cosa cambia per le misure già fatte**: il guadagno della tappa «FindClass» (da 1 783 a 3 322 con 24
  thread) era fra un programma con il mutex a 0 e uno a 48. Con 1 e 4 thread il guadagno c'era (351 → 443,
  1 218 → 1 646) e resta; quello con 24 thread va rimisurato a parità di posizione.
- **Verifiche**: 204 test (i casi del file del sito sono 47); `prova.sh` 101; `confronta.sh`; bottega 192
  verifiche (una nuova: senza `--context` non parte).

## 2026-12-20 — Il file del sito: oggetti e dipendenze in XML (tappa 5a)

L'utente ha chiesto un'iniezione delle dipendenze «simile a Spring», configurata da un file fuori dal codice.
Le sue tre scelte: formato **XML**, collegamento esplicito **e anche autowire**, e nel file **tutto** ciò che oggi
sta in `siteconfig.pas`. Questa è la prima metà: il meccanismo nel motore. La seconda (5b) porta la bottega e lo
scheletro sul file.

- **Perché XML**: è ciò che chi viene da Spring si aspetta (`applicationContext.xml`), e Blaise ha un lettore
  nella libreria standard (`Xml.Reader`), come per TOML e JSON: nessuna dipendenza nuova. YAML avrebbe chiesto un
  lettore nostro.
- **Come fa un programma compilato a creare classi per nome**: non c'è riflessione, quindi lo scrive il
  generatore. Per ogni classe che deriva da `TPspController`, `TPspInterceptor`, `TPspErrorHandler`, `TPspDao` o
  dalla nuova `TPspService` l'unità generata ha una `X_Wiring` (`TPspWiring`): come crearla, da chi deriva, le
  sue proprietà `published` scrivibili e come assegnarle per nome. Le proprietà published di un controller,
  prima vietate (solo azioni), ora sono i punti in cui il file inietta.
- **Tutto all'avvio** (`ResolveBeans`, chiamata da `PspRunHttpServer`, non da `Seal` che corre a ogni pagina):
  nomi, tipi, valori, giri, e la regola che uno singleton non tiene un oggetto di una richiesta. A ogni
  richiesta resta una ricerca nel dizionario per nome della classe e le assegnazioni; se il file non riempie
  nulla, un confronto solo.
- **Durata**: se non si scrive, `request` (in Spring è `singleton`). Scelta voluta: le richieste corrono su più
  thread e un DAO lavora sulla sessione della base di dati della richiesta; uno singleton va chiesto
  esplicitamente, e un DAO non può esserlo.
- **Autowire per tipo**: un candidato solo si collega, più candidati sono un errore che dice quali, nessuno
  lascia `nil` (come `byType` di Spring).
- **Errori**: il lettore XML di Blaise non dà la riga dei nodi, quindi un errore nomina il file e l'elemento
  coi suoi attributi; per l'XML rotto la posizione («at offset N») diventa riga e colonna.
- **Non fatto**: interfacce come tipo di una proprietà, iniezione nel costruttore, `@Qualifier`.
- **Verifiche**: 204 test (due nuovi: il file dei test riempie controller e intercettore; 42 file sbagliati o
  giusti, ciascuno col suo messaggio); `prova.sh` 101 verifiche (due nuove: `pspd --context` con una pagina che
  usa l'oggetto dichiarato; il file sbagliato, dentro la radice o mancante ferma l'avvio); `confronta.sh`;
  bottega 191. Le unità generate cambiano tutte (`pspdb` fra le `uses`, le `X_Wiring`).

## 2026-12-20 — La classe di un oggetto del sito trovata senza costruire testi

Seconda delle due tappe sulle prestazioni approvate dall'utente. Nei campioni presi sotto carico compariva
`TPspBeanRegistry.FindClass` con `_StringLowerCase`: a ogni ricerca metteva in minuscolo il nome cercato e
quello di ogni classe registrata (nella bottega una ventina), cioè una ventina di testi nuovi per ricerca, e
le ricerche sono parecchie per pagina (una per ogni oggetto che la vista usa o riceve).

- **Che cosa**: due dizionari nel registro (`FClassByName`, `FClassByLowerName`), riempiti da `Provide`
  all'avvio e poi solo letti (la ricerca di `TDictionary` non scrive). Il nome com'è scritto nella classe, che
  è il caso di ogni richiesta, si trova senza creare nessun testo; le altre grafie passano dal secondo.
- **Misura** (pagina iniziale della bottega, stesso script della voce sotto, due giri): con un thread 351 →
  443 richieste al secondo, con 4 thread 1 218 → 1 646, con 24 thread 1 783 → 3 322. Sommata alle statistiche
  di SQLite: con 24 thread da 1 032 a 3 322 in una giornata.
- **Perché tanto**: non è la conversione in sé, sono i testi creati e buttati (memoria presa e lasciata,
  conteggio dei riferimenti), che è proprio ciò che non scala fra thread.
- **Verifiche**: un controllo in più in `RegistrationsAreChecked` (nome esatto, altre grafie, nome che non
  c'è); `prova.sh`, `confronta.sh` e la `prova.sh` della bottega (191) senza differenze.

## 2026-12-20 — Statistiche di memoria di SQLite spente

Tappa approvata dall'utente dopo le misure sulle pagine sotto carico: i thread facevano la coda nel mutex con
cui SQLite conta la memoria che usa (`sqlite3Malloc`, `sqlite3_free`).

- **Che cosa**: nella libreria `basedb` (`basedb.sqlite.pas`, commit `a8d66e0`)
  `sqlite3_config(SQLITE_CONFIG_MEMSTATUS, 0)`, nella sezione `initialization` dell'unità (un thread solo) e,
  per sicurezza, prima della prima connessione. `sqlite3_config` è una funzione C con argomenti variabili:
  in Blaise si dichiara con `cdecl; varargs;`. Se il programma ha già avviato SQLite la chiamata è rifiutata
  e non cambia nulla.
- **Misura** (pagina iniziale della bottega, 8 685 byte, 50 clienti con connessioni tenute, due giri, lo
  stesso programma prima e dopo; script `~/.cache/psp/misura-2kb/bottega/misura.sh`): con un thread 344 →
  348 richieste al secondo, con 4 thread 1 162 → 1 222, con 24 thread 1 032 → 1 679. La prova di ieri con una
  libreria precaricata dava 1 795: stesso ordine.
- **Prova che è spento**: `SqliteMemoryUsed` (nuova, nella libreria) dà 0 con una connessione aperta e una
  tabella riempita; tolta la chiamata, lo stesso test trova 155 040 byte e fallisce. I test della libreria sono 28.
- **Che cosa si perde**: `sqlite3_memory_used` e il tetto morbido di memoria di SQLite; il motore non li usava.

## 2026-12-20 — Interfacce nelle pagine

Chiesto dall'utente, che provando una pagina con classi sue (`contatto.psp`) ha chiesto se si potevano
dichiarare anche le interfacce. Prima tappa del piano approvato (poi: iniezione delle dipendenze con un file
di configurazione, statistiche di memoria di SQLite, ricerca delle classi).

- **Che cosa c'è**: `type I = interface … end` con sole intestazioni di procedure e funzioni,
  `interface(Base)`, `class(Base, I1, I2)`; variabili, parametri, campi e array del tipo dell'interfaccia;
  `is` con un'interfaccia. Non ci sono `as`, i GUID e le proprietà nelle interfacce. `interface` è una parola
  riservata in più.
- **Come**: un'interfaccia è un tipo classe marcato (`IsInterface`) coi metodi senza corpo; la classe elenca
  quelle che realizza e alla compilazione si controlla che abbia ogni metodo, pubblico e con la stessa
  intestazione (l'errore sta dove la classe nomina l'interfaccia). Le chiamate attraverso un'interfaccia
  cercano il metodo per nome nella classe dell'oggetto: le posizioni dei metodi in due classi senza una base
  comune non coincidono. L'albero compilato resta di sola lettura.
- **Lasciato fuori di proposito**: `TStream` dell'esempio dell'utente non c'è nelle pagine (lo script non
  vede file né rete).
- **Verifiche**: due test nuovi (`Interfaces`, `InterfaceErrors`: 202 in tutto), due pagine in
  `tests/pagine-classi` (`interfacce.psp`, `errore-interfaccia.psp`) con due verifiche in `prova.sh` (99).

## 2026-12-20 — Che cosa frena le pagine sotto carico: misure

Chiesto dall'utente dopo le due tappe: quanto pesa sulle pagine la soglia dei 2 KB della memoria di Blaise.
Solo misure, nessuna modifica al codice. Programmi e script in `~/.cache/psp/misura-2kb` (`misura.sh`,
`campiona.sh`, `conta/conta.c` che conta `mmap` e `munmap`, `conta/senzastat.c`).

- **Precisazione su ieri**: non è vero che ogni blocco sopra i 2 KB passa dal sistema ogni volta. Blaise ha
  una cache per thread dei blocchi grandi (fino a 32, fino a 4 MB); manca il colpo quando l'ultimo blocco
  liberato è più piccolo di quello chiesto (lo butta e ne prende uno nuovo) e quando il blocco è liberato da
  un altro thread (fibra spostata). È ciò che succedeva leggendo il corpo delle richieste con misure miste.
- **La soglia sulle pagine pesa poco**. Pagine di prova da 0,5 a 100 KB: sotto i 2 KB nessuna `mmap`, sopra
  una `mmap` e una `munmap` per richiesta. Con un cliente la pagina di 3 KB costa 5 µs più del previsto
  dalle righe (4%); sotto carico `munmap` è nel 2% dei campioni di gdb.
- **Il freno vero è il conteggio dei riferimenti fra thread**: con 32 clienti la pagina di 30 KB tiene 22
  thread pieni, e metà dei campioni è in `_AtomicAddInt32` e `_AtomicSubInt32` (`_StringAddRef`,
  `_ClassAddRef` e i rilasci). Richieste al secondo con 1, 2, 4, 8, 16, 24 thread (`--threads`): pagina
  di 30 KB 1 345, 2 315, 3 974, 3 389, 5 346, 5 992; di 3 KB 8 974, 15 022, 24 215, 26 749, 38 431, 38 940;
  di 0,5 KB 19 505, 35 641, 54 046, 69 649, 89 237, 85 635. Il costo per riga scritta dall'interprete è
  1,3 µs (pagina di 100 KB, 2100 `Write`: 2,6 ms con un cliente).
- **La bottega**: pagina iniziale (8,7 KB, con dati) 337 al secondo con un thread, 1 160 con quattro, 1 040
  con ventiquattro. Il 60% dei campioni aspetta un mutex dentro `sqlite3Malloc` e `sqlite3_free`: sono le
  statistiche di memoria di SQLite, accese di serie. Spente dall'esterno con una libreria precaricata
  (`sqlite3_config(SQLITE_CONFIG_MEMSTATUS, 0)`): 1 795 con ventiquattro thread (+72%), uguale con uno.
  Dopo, in cima restano il conteggio dei riferimenti (37%) e il blocco di `_WeakZeroSlots` della libreria
  di base di Blaise (13%, preso quando un oggetto viene liberato); poi `FindClass` del registro degli
  oggetti, che mette in minuscolo il nome a ogni ricerca.
- **Altro visto**: sulle pagine piccole il mutex di sistema nostro e una `fstatat64` a richiesta anche
  senza `--dev`.

## 2026-12-20 — Il rifiuto che il cliente non riusciva a leggere

Seconda tappa del piano. Un 413 o un 431 scritto e seguito subito dalla chiusura, con dati del cliente ancora
da leggere, fa troncare la connessione dal sistema: la risposta può perdersi.

- **Misura del difetto** (`leggibile.py`, 40 prove): 1,2 MB di corpo oltre il tetto, il 413 si leggeva 31
  volte su 40 col codice di ieri e 1 su 40 dopo la tappa 1 (il lettore nuovo risponde prima, col cliente
  ancora a metà dell'invio); ora 40 su 40. È con ogni probabilità il «413 max-request» fallito una volta sola
  in `prova.sh` e mai riprodotto.
- **Il rimedio** (`psphttp.pas`): dopo un rifiuto `shutdown` della sola scrittura, poi `Discard` legge e
  butta ciò che arriva, per `PspRefusalLingerMs` (2 s) al più e fino al doppio di `--max-request`, poi si
  chiude. Chi smette di mandare e chiude (il caso normale) non aspetta nulla.
- **Memoria**: i 2 secondi usano i tempi massimi della libreria, solo sulle connessioni rifiutate. Con 16
  clienti e solo rifiuti il server sta fra 6,3 e 6,9 MB in due milioni di rifiuti (senza la modifica 3,5-3,8
  MB): un livello più alto di 2,5 MB, fermo. Le verifiche di memoria di `prova.sh` passano senza ritocchi.
  Le richieste buone non cambiano (133 000 senza corpo, 65 000 `POST` di 20 KB).
- **Prove nuove** in `tools/protocollo.py`: il 431 e il 413 si leggono venti volte su venti; chi dopo un
  rifiuto continua a mandare piano è chiuso in 2,1 s, chi manda molto al tetto dei byte. `prova.sh`: 97.

## 2026-12-20 — Il corpo delle richieste letto quattro volte più in fretta

Prima tappa del piano approvato dopo il confronto con `THttpFiberServer` (la seconda: il rifiuto che il
cliente non riesce a leggere).

- **La causa non era dove si pensava.** Cambiare la misura delle letture o usare un `TStringBuilder` spostava
  poco, e in modo strano: con un cliente solo il codice vecchio era il più veloce, con 16 clienti andava più
  piano che con 8. gdb sul server sotto carico ha mostrato i thread fermi in `mmap` e `munmap`: Blaise prende
  con `mmap` ogni blocco sopra i 2048 byte (`LARGE_THRESHOLD`; la cache c'è ma manca spesso il colpo: voce
  sopra), e `TTcpConn.Read` ne prende uno a lettura e lo
  ricopia un byte alla volta. Contava il numero di blocchi grandi per richiesta.
- **Il rimedio**: `TPspRequestReader` in `psphttp.pas`. Un blocco per connessione, letto con `FiberRecvT`;
  il corpo si riceve direttamente nel testo che arriva alla pagina (`SetLength` e il suo indirizzo, come fa
  la libreria in `TFdLineReader`). Via `Read`, `ReadFull` e `Unread` di `TTcpConn`, che resta per scrivere.
- **Misure** (programma di confronto, 50 clienti con `ab`, connessioni tenute; prima → dopo; fra parentesi
  `THttpFiberServer`): `POST` di 20 KB 15 500 → 62 000 (34 000); 200 KB 5 000 → 26 000 (6 600); 1 MB
  1 300 → 6 700 (1 300). Con un cliente solo, 20 KB: 6 400 → 35 700. Richieste senza corpo: uguali con `ab`
  (125-134 000 → 123-127 000, è il limite di `ab`), 113 000 → 128 000 con 16 processi clienti. Una
  connessione per richiesta: 25 800, uguale. Memoria: ferma fra 3,6 e 4,3 MB in un milione di `POST` (col
  codice vecchio 85 MB dopo i giri da 1 MB). Il blocco iniziale di 2, 4, 16 o 64 KB dà gli stessi numeri: 4 KB.
- **Un difetto trovato dalle prove**: col lettore nuovo le intestazioni oltre 64 KB passavano se la riga vuota
  arrivava nella stessa lettura; ora il tetto si controlla anche lì.
- **Prove nuove** in `tools/protocollo.py`: intestazione di 6000 byte (più del blocco); corpo di 288 kB in
  tre pezzi seguito da un'altra richiesta. `prova.sh` passa a 94 verifiche.
- **Aperto**: la stessa soglia vale per ogni testo sopra i 2 KB, quindi anche per l'HTML delle pagine; non
  misurato. Se pesa, è da segnalare all'autore (con l'OK dell'utente). Programmi e script in
  `~/.cache/psp/confronto-http` (`corpi.sh`, `due.py`, `get.py`, le varianti).

## 2026-12-19 — `THttpFiberServer` contro `psphttp`: il nostro resta

Chiesto dall'utente: vale la pena sostituire lo strato HTTP nostro con quello di Blaise? Due programmi con lo
stesso gestore (`loro.pas`, `nostro.pas`), compilati col compilatore fissato (`e23fa5c0`); programmi e script
(`rifiuti.py`, `velocita.sh`) in `~/.cache/psp/confronto-http`. Nulla di cambiato nel codice.

- **Velocità** (50 clienti, tre giri): connessioni tenute 130-142 000 richieste al secondo loro, 124-128 000
  noi (loro +8%); una connessione per richiesta 20 900 loro, 25 800 noi (noi +24%: è il ciclo di accettazione
  di `TTcpServer`, già misurato il 18 dicembre); `POST` di 20 KB su connessioni tenute 34 000 loro, 15 000
  noi (loro il doppio: noi leggiamo il corpo con `ReadFull` della libreria, causa non cercata).
- **Memoria**: ferma in tutti e due (loro 6,5-7,2 MB, noi 4,9-5,9 MB dopo 2,7 milioni di richieste).
- **Richieste malformate** (30 prove, le stesse byte per byte). Uguali: riga di una parola, `Content-Length`
  doppio, negativo, non numerico o oltre il tetto (413), `Transfer-Encoding: gzip` (501). `THttpFiberServer`
  risponde 200 dove noi rifiutiamo: versione `HTTP/9.9` (noi 505), riga senza versione, percorso senza barra,
  nome di intestazione con uno spazio, riga di continuazione, riga senza due punti, `%00` e `%ZZ` nel
  percorso (noi 400), indirizzo di 9000 byte (414), 150 intestazioni (431). A `HEAD` manda anche il corpo.
  Di `?a=1&a=2` dà solo il primo valore, e la query com'è arrivata non c'è.
- **Ciò che ha in più**: legge i corpi `chunked` (noi 501), risponde `100 Continue` a `Expect`, accetta gli a
  capo semplici (noi restiamo in attesa).
- **Ciò che manca, letto nei sorgenti a `41d4d504`**: le fibre delle connessioni nascono con `SpawnFiber`
  senza misura dello stack (le pagine ne vogliono 4 MB: servirebbe di nuovo la pagina in una fibra figlia,
  la strada che andava dal 15 al 25% più piano); `THttpRequest` non ha l'indirizzo di chi chiama; nessun
  tempo massimo da impostare (provato: una connessione muta resta aperta, la nostra con `--read-timeout` si
  chiude); `Stop` non aspetta le richieste in corso e a SIGTERM il programma muore (esito 143, il nostro 0
  dopo aver finito). Il lettore delle richieste è privato dell'unità: non si può prenderne un pezzo solo.
- **Conclusione**: non conviene sostituirlo. Idee da prendere, da decidere: leggere il corpo come fa lui
  (`TStringBuilder`), il `100 Continue`. Visto di passaggio: a 70 KB di intestazioni il nostro risponde 431
  e chiude mentre il cliente sta ancora scrivendo, che vede la connessione troncata invece della risposta.

## 2026-12-19 — `THttpFiberServer` riprovato: i quattro difetti non ci sono più

Chiesto dall'utente: l'autore ha cambiato Blaise (14 commit nel giorno, fino a `41d4d504`) e il suo esempio
`blaise-microservice-demo` (`1df5a4f`: si compila con la v0.17.0, `Integer` diventa `Int32`, i contatori del
generatore di carico sono atomici). Nulla di cambiato nel progetto: `toolchain.version` resta a `e23fa5c0`.

- **Compilatore del ramo principale** (`~/.cache/psp/blaise-41d4d504`): dal compilatore `2a834a18`, tre tappe
  con `--rtl-src compiler/src/main/pascal` (lì sta `rtl.platform.pas`, non in `runtime/`) e una `--rtl-cache`
  vuota per tappa; seconda e terza tappa identiche byte per byte.
- **`THttpFiberServer`** (programma `httpprova.pas` e `misura.sh` in `~/.cache/psp/prova-http-41d4d504`),
  stessi numeri col compilatore fissato e col ramo principale: connessione tenuta 0,025 ms a richiesta (erano
  40 ms); HTTP/1.0 senza chiederlo → `Connection: close` e chiusura in 10 ms, `keep-alive` solo se chiesto;
  corpo di 19 e di 100 000 byte ricevuto dal gestore, due `POST` di fila sulla stessa connessione; memoria
  fra 6,2 e 6,8 MB in sei giri da 100 000 connessioni. Le correzioni sono dell'autore, del 18 dicembre
  (`a96e8bfc`, `9804a25a`): erano già nel commit fissato, il documento diceva ancora la v0.16.2.
- **L'esempio dell'autore** compilato col ramo principale: `/health`, `/aggregate` (2,0 s, non 6) e `/compute`
  rispondono 200; `loadgen quick.json` 50 su 50; stessi esiti su connessione tenuta e HTTP/1.0; memoria fra
  6,5 e 6,8 MB in 400 000 connessioni.
- **Programmi di `segnalazione/` col ramo principale**: `fiber_leak` 1,0 e 1,6 MB a 100 000 e 300 000 fibre,
  tutte finite; `deadline_crash` 500 000 richieste, fra 6,3 e 6,5 MB.
- **Ancora presente** a `41d4d504`: la ricompilazione a pezzi coi metodi `abstract` («undefined symbol:
  ua_TBase_HasMember» dopo aver cambiato `uc.pas`), già detta all'autore. Sulle issue 280 e 292 nessuna
  risposta nuova.
- **Non fatto**: il confronto fra `THttpFiberServer` e `psphttp` (velocità, richieste rifiutate, tempi
  massimi); il nostro strato resta.

## 2026-12-19 — La data zero parte come NULL

Deciso dall'utente dopo una nota: un campo di data lasciato vuoto in un oggetto del sito è la data zero
(`0000-00-00`), e un DAO che la passava a `ParamDate` senza controllare mandava alla base l'anno 0. Misurato
scrivendo il testo `0000-00-00` in un `cast(... as date)`: PostgreSQL lo rifiuta; MariaDB e MySQL 8 lo accettano
(in una `select`; un `insert` in una colonna, con `NO_ZERO_DATE`, non è stato provato); SQLite lo tiene.
Ora `TPspDbStatement.Param` manda `NULL` per un `TDate` o un `TDateTime` con la data zero: vale per
`ParamDate`, `ParamDateTime` e per `DB.Param` nelle pagine. In lettura `MapRow` già lasciava la data zero per
un `NULL`. Un'ora `00:00:00` resta un'ora. Nello stesso giro: `CLAUDE.md` riordinato per argomento, e i
documenti rimasti indietro sulle date (README, `BLAISE.md`, `FONTI.md`).

## 2026-12-19 — Le date negli oggetti del sito e nei DAO

Chieste dall'utente, che se n'era accorto dichiarando un `TDateTime` in un record di una sua pagina.

- **Generatore e `pspbean`**: `TDate`, `TTime`, `TDateTime`, `TInstant` sono tipi ammessi per proprietà,
  parametri e risultati dei metodi (`PspToDate`/`PspFromDate` nel codice generato, che ora usa `pspdate` e
  `DateUtils`: per questo cambiano tutti i file `generated`). Negli argomenti delle azioni e nelle classi
  `TPspRequestData`: `TDate`, `TTime` (anche `18:05`), `TDateTime` (anche senza secondi e con lo spazio);
  una data che non esiste è un 400; vuota è la data zero (anno 0). Un `TInstant` in un'azione è rifiutato dal
  generatore. `TPspForm.CopyTo` ha un terzo argomento, il messaggio per le date; `MapRow` usa `FieldDate` e
  simili; `PspJsonOf` scrive il testo ISO. `TDuration` resta fuori.
- **DAO**: nella bottega e nello scheletro niente più `PspNow` e `PspFormatDateTime`. `TBaseDao` dà `Oggi`
  (`TDate`), `Adesso`, `FraMinuti`, `MomentoDi`; i parametri partono con `ParamDate` e `ParamDateTime`.
  `Ordine.Creato`, `Utente.Creato`, `Utente.UltimoAccesso` e `Nota.Creata` sono `TDateTime`; le viste dello
  scheletro usano `FormatDateTime`, la bottega `DataOra` (`modelbase`). Nella base `creato` ora ha anche i
  secondi (`2026-12-19 18:05:09`; prima `18:05`): le righe vecchie si leggono lo stesso, e a schermo resta
  `2026-12-19 18:05`. L'ordine dimostrativo, che ha solo il giorno, si mostra senza ora.
- Un test rifiutava `TDateTime` in un'azione: ora prova un tipo sconosciuto e `TInstant`.
- Provata, senza toccarla, la pagina dell'utente `examples/bottega/www/contatto.psp` (record con `TDateTime`):
  risponde 200 nell'elenco e nella modifica.
- Verifiche: 200 test, `prova.sh` 92, bottega 191, `confronta.sh` coi tre server senza differenze.

## 2026-12-19 — Segnalazione delle date inviata; `DB.FieldInstant`

- **Segnalazione** all'autore di Blaise, con l'OK dell'utente: https://github.com/graemeg/blaise/issues/292
  (date inesistenti accettate, testo in coda ignorato, `DateAddDays` e `DateDiffDays` sbagliate fuori dal
  1678–2262). Rimisurata prima dell'invio su `2a834a18` (il ramo principale del giorno) e su `e23fa5c0`:
  stessa uscita. Testo inviato e programma in `~/.cache/psp/segnalazione-date`.
- **`DB.FieldInstant`** (deciso dall'utente): `basedb` `b850bd84` ha `BindInstant`, `AsInstant`, `InstantOf`;
  un istante parte come ora universale, su PostgreSQL come `timestamptz` (provato: `12:00+02` torna
  `10:00` universali, qualunque fuso abbia la sessione). `DB.Param` accetta un `TInstant`. Su una colonna
  senza fuso l'ora scritta è presa come universale: nel manuale c'è la regola (mai l'ora locale in una colonna
  che si rilegge con `FieldInstant`). Fuori dagli anni 1678–2261 è un errore, non un valore sbagliato.

## 2026-12-19 — Le date di Blaise anche in `basedb`; i controlli che a Blaise mancano

- **`basedb`** (commit `6198d6fd`, 27 test coi tre server): `TDbStatement` ha `BindDate`, `BindTime`,
  `BindDateTime` e `AsDate`, `AsTime`, `AsDateTime` (`DateOf`, `TimeOf`, `DateTimeOf` per nome). La lettura è
  a numeri interi (`DbParseIsoDateTime`), quindi vale per qualsiasi anno; decimali dei secondi e fuso, che un
  driver tiene a parte, si sommano passando per un istante. L'interfaccia dei driver ha `BindMoment`:
  PostgreSQL dichiara il parametro `date`, `time` o `timestamp`, e nell'SQL **non serve più `cast`**.
- **Motore**: `pspdb` usa quei metodi; via i passaggi per i numeri reali (`PspMomentToDateTime`,
  `PspDateSqlText`). `FieldDate` di un'ora e `FieldTime` di una data senza ora ora sono errori. Il numero
  reale di `AsMoment` resta solo per `DB.Field`, che scrive le date come SQLdb.
- **Controlli** (chiesti dall'utente dopo aver visto che `ParseDate('2026-02-30')` passa): `IsDate`, `IsTime`,
  `IsDateTime` su un testo (forma esatta, niente in coda, data che esiste) e `IsValidDate`, `IsValidTime`,
  `IsValidDateTime` su un valore. Sono nostre, come `FormatDateTime`.
- **Trovato in Blaise** (`e23fa5c0`): `DateAddDays(MakeDate(1600, 2, 28), 2)` dà `2184-09-18`, perché passa per
  i nanosecondi di un istante (anni 1678–2262); stesso limite per `DateDiffDays`. `FormatDateTime` nostro
  contava i giorni allo stesso modo: ora li conta a interi (`DayNumber`). Bozza di segnalazione per l'autore
  in `~/.cache/psp/segnalazione-date` (non inviata: decide l'utente).
- Verifiche: 200 test, `prova.sh` 92, `confronta.sh` coi tre server, con la libreria al commit fissato.

## 2026-12-19 — Le date delle pagine sono quelle di Blaise

- **Deciso dall'utente**: le pagine seguono Blaise, non più Free Pascal (che ha il suo ramo, solo per le
  correzioni). Via le date come numeri reali: `Now`, `Date`, `ParseDateTime(formato, testo)`, `IsDate`. Al
  loro posto i cinque record di `DateUtils` (`TDate`, `TTime`, `TDateTime`, `TDuration`, `TInstant`, più
  `TTimeZoneOffset`) con campi assegnabili, metodi e funzioni dagli stessi nomi; `ParseDateTime` ha un solo
  argomento. Unica aggiunta: `FormatDateTime(formato, valore)` sui tipi nuovi, perché Blaise scrive solo ISO 8601.
- **Com'è fatto**: unità nuova `pspdate.pas`. L'interprete non sa nulla di date: l'ospite dichiara dei record
  (`TPspHost.AddRecordType`) e un membro che non è un campo diventa una funzione dell'ospite «tipo.membro» col
  record per primo argomento. I tipi sono creati una volta all'avvio e condivisi. Tolto da `pspformat.pas` il
  lettore col formato (`PspParseDateTime`, `PspIsDate`: 260 righe).
- **Dati**: `DB.Param` accetta `TDate`, `TTime`, `TDateTime` (testo ISO); nuovi `DB.FieldDate`,
  `DB.FieldTime`, `DB.FieldDateTime` (per i DAO: `ParamDate`, `ParamTime`, `ParamDateTime` e gli stessi
  `Field…` su `TPspDbSession`); `DB.FieldFloat` di una data ora è un errore, e una data nulla si chiede prima
  con `FieldIsNull` (prima usciva il 30 dicembre 1899). Per ora `pspdb` converte il numero reale che riceve da
  `basedb`: portare i tipi nella libreria è la tappa dopo.
- **Pagine aggiornate**: emporio, bottega, `www/`, le pagine di prova. Nuove `tests/pagine/date-tipi.psp` e
  `date-dati.psp`. Risposte registrate cambiate, tutte volute e rilette: `utilita.psp` perde le 78 righe di
  `ParseDateTime` e `IsDate` col formato; `dati.psp` e i `tipi.psp` di PostgreSQL, MariaDB e MySQL 8 per
  `FieldFloat` e i nulli; `divisione.psp` una riga. `date.psp` dà la stessa risposta di prima coi tipi nuovi.
- **Da sapere**: come in Blaise `ParseDate` e `MakeDate` non controllano che la data esista (il 30 febbraio
  passa) e un testo più lungo del dovuto è accettato; i millesimi si perdono in `ToString` di un istante. Con
  `IsDate` è sparito il controllo di un campo data in una riga sola.
- Verifiche: 200 test, `prova.sh` 92, `confronta.sh` coi tre server delle basi di dati.

## 2026-12-19 — Manuale, oggetti e riferimento tecnico in inglese

- `doc/en/MANUAL.md`, `OBJECTS.md`, `TECHNICAL.md`: traduzione intera di `MANUALE.md`, `OGGETTI.md` e
  `TECNICO.md` (stessi titoli, tabelle e blocchi di codice, contati sui due testi). Il codice resta com'è, coi
  nomi italiani: corrisponde ai file del repository; i messaggi dei programmi restano in italiano, con la
  spiegazione fra parentesi. Ogni documento ha in cima il collegamento all'altra lingua; `README.md` punta
  alle traduzioni. Gli altri documenti restano solo in italiano.
- Regola nuova in `CLAUDE.md`: chi cambia uno dei tre documenti cambia anche la traduzione, nello stesso commit.
- Descrizione del repository su GitHub riscritta in inglese (Blaise al posto di Free Pascal e Pascal Script,
  via FastCGI), con l'OK dell'utente.
- Traduzioni fatte da tre agenti in parallelo e controllate sui conti e a campione, non rilette riga per riga.

## 2026-12-19 — Pagina iniziale in inglese

- `README.md` è ora in inglese; il testo italiano è passato a `README.it.md` (stesso contenuto di prima), e
  ognuno dei due ha in cima il collegamento all'altro. La documentazione in `doc/` resta in italiano: la
  pagina inglese lo dice prima dell'elenco. `CLAUDE.md`: i due file si cambiano insieme.
- Non toccata la descrizione del repository su GitHub, che è in italiano e parla ancora di Free Pascal,
  Pascal Script e FastCGI: cambiarla è un'azione verso l'esterno, la decide l'utente.

## 2026-12-19 — Prova rifatta su Blaise `ea91d220` e `2a834a18`; risposta inviata all'autore

- **Sulla issue 280 nessun commento nuovo**: le righe del 19 dicembre sono commit di un fork (`lscoughlin/blaise`)
  che citano la issue. L'utente ha chiesto di rifare la prova e di rispondere.
- **Compilatori**: Blaise `ea91d220` (quello di `~/IdeaProjects/blaise-mir/upstream`), Blaise `2a834a18` (ramo
  principale del giorno) e `blaise-mir --mir-own`. `toolchain.version` non è cambiato. La catena a tappe di
  `toolchain.sh` non arriva a `2a834a18` (al compilatore che ne esce manca `_AtomicCASInt32`: si porta dietro la
  libreria di base di prima); ci si arriva dal compilatore `ea91d220` con `--rtl-src` e `--rtl-cache` puntati ai
  sorgenti nuovi, poi due volte con sé stesso (punto fisso). L'autore ha `scripts/rolling-bootstrap.sh`.
- **Programmi di `segnalazione/`**: nessun difetto con nessuno dei tre (392 KB o meno a 100 000 e 300 000 giri;
  `fiber_leak` fra 1,2 e 1,8 MB con Blaise; `deadline_crash` 500 000 richieste, fra 6,1 e 6,4 MB).
- **Il server coi quattro pezzi** (copia del progetto, programmi compilati da zero a riga di comando; i tempi
  massimi sono ora `--read-timeout=5`): a `ea91d220` tutti e cinque i passi, a `2a834a18` e con `blaise-mir` i due
  estremi. 200 test, `prova.sh` 92, `confronta.sh` 213 a ogni passo; con i quattro pezzi sui due Blaise fallisce
  solo la verifica di memoria dei 2 000 caricamenti (da 27,2 a 32,6 MB), con `blaise-mir` passa. Carico: nessuna
  caduta e nessun blocco, circa 20 milioni di richieste coi due Blaise. Richieste al secondo a `ea91d220`:

  | | `stile.css` (tenuta) | `saluto.psp` (tenuta) | `index.psp` (tenuta) | `stile.css` | `index.psp` |
  |---|---|---|---|---|---|
  | com'è ora | 113 195 | 28 379 | 71 859 | 24 655 | 16 377 |
  | + tempi massimi (5 s) | 100 201 | 28 113 | 67 744 | 20 658 | 19 870 |
  | + `TFiberMutex` | 74 787 | 23 756 | 54 306 | 20 783 | 19 942 |
  | + fibra figlia e `TFiberWaitGroup` | 66 071 | 23 246 | 52 449 | 20 439 | 19 776 |
  | + `TTcpServer.Serve` | 64 852 | 23 229 | 43 177 | 19 093 | 18 493 |

  A `2a834a18`: com'è ora 110 493, 28 197, 70 430, 24 444, 15 970; coi quattro pezzi 68 126, 22 744, 41 955,
  19 371, 18 547. Con `blaise-mir`: com'è ora 114 524, 28 823, 74 380, 24 839, 17 030; coi quattro pezzi 72 543,
  24 429, 54 712, 19 254, 18 792 (`index.psp` tenuta oscilla fra 44 000 e 57 000 da una variante all'altra).
  Memoria a `ea91d220`, giri uguali: 21,3 MB com'è ora, 25,2 coi tempi massimi, 25,8 coi quattro pezzi (27,5 dopo
  i giri a connessione tenuta). Caricamenti da 200 kB, dieci giri da 2 000: 25,5–27,7 MB com'è ora; 27,1–29,7 coi
  tempi massimi; 29,0–33,2 coi quattro pezzi senza tempi massimi; coi quattro pezzi e i tempi massimi da 29,5 a
  32,3, quasi ogni giro un po' sopra il precedente (non fermo).
- **Difetto dei metodi `abstract`** nella ricompilazione a pezzi: assente a `c8999ceb`, presente a `22dca1fc`,
  `e23fa5c0`, `ea91d220`, `2a834a18` (programma minimo eseguito con tutti e cinque).
- **Risposta inviata** con l'OK dell'utente: https://github.com/graemeg/blaise/issues/280#issuecomment-7871491085
  (esito della prova, tabella, memoria, che cosa resta nel progetto, il difetto degli `abstract`). Testo, script
  ed esiti in `~/.cache/psp/prova-issue-280` (`RISPOSTA-AUTORE.md`, `master-2a834a18/esiti`).

## 2026-12-18 — Blaise con le correzioni della issue 280 (`e23fa5c0`)

- **Risposta dell'autore** alla segnalazione (https://github.com/graemeg/blaise/issues/280, 2026-12-18): i nove
  difetti erano veri e sono corretti sul ramo principale. Chiede di provare il server con i tempi massimi di
  lettura, `TTcpServer.Serve`, `TFiberMutex` e `TFiberWaitGroup` rimessi al loro posto, perché per il punto 8
  non c'era un programma minimo.
- **Blaise fissato a `e23fa5c0`** (ramo principale del 2026-12-18). Il programma della release v0.16.2 non sa
  più compilarlo («Undeclared variable 'CurrentScope'»), e al commit `22dca1fc`, che ancora compila, dà un
  compilatore a cui manca `_ParseWholeInt` (la libreria di base resta quella della release). `toolchain.sh`
  ora procede a tappe: release → `22dca1fc` (`BLAISE_BRIDGE`) → `e23fa5c0` → `e23fa5c0` compilato da sé
  stesso. 56 secondi partendo dalla cartella di prima; il risultato è identico byte per byte al compilatore al
  punto fisso costruito a mano (7 646 024 byte). Prima di ogni tappa si butta ciò che ha lasciato la precedente.
- **Programmi di `segnalazione/` riprovati** con quel compilatore: `string_result_leak` (sei modi),
  `case_on_function_leak`, `list_directory_leak` 392 KB a 100 000 e a 300 000 giri; `fiber_leak` 1 372 e
  1 536 KB (prima 154 byte a fibra); `address_of_const_string` finisce anche a 100 000 giri;
  `address_of_result` compila; `Format` scrive `12,05`; `deadline_crash` con 2 000 ms regge 500 000
  richieste (`ab -c 20`), memoria fra 6,1 e 6,3 MB.
- **La prova chiesta dall'autore**, in una copia del progetto, un pezzo sopra l'altro; a ogni passo build da
  zero, 200 test, `prova.sh`, `confronta.sh` con i tre server delle basi, e il carico (150 raffiche miste, due
  corse da 400 000 e 200 000 richieste, 150 raffiche con i dati: 1,7 milioni di richieste). Nessuna caduta e
  nessun blocco in nessun passo; con tutti e quattro i pezzi il carico è stato ripetuto altre quattro volte
  (8 milioni di richieste in tutto). Richieste al secondo, il meglio di tre corse da 100 000 con 50 insieme:

  | | `stile.css` (tenuta) | `saluto.psp` (tenuta) | `index.psp` (tenuta) | `stile.css` | `index.psp` |
  |---|---|---|---|---|---|
  | com'è ora | 79 431 | 29 773 | 72 338 | 25 013 | 16 861 |
  | + tempi massimi (5 s) | 77 549 | 29 643 | 68 703 | 20 272 | 19 624 |
  | + `TFiberMutex` | 75 856 | 25 578 | 55 120 | 20 272 | 19 547 |
  | + fibra figlia e `TFiberWaitGroup` | 71 056 | 25 184 | 54 745 | 20 018 | 19 312 |
  | + `TTcpServer.Serve` | 68 584 | 24 850 | 52 915 | 18 863 | 18 431 |

  Memoria del server dopo giri uguali ripetuti (sei da 100 000 richieste): ferma a 21,5 MB com'è ora, a 25,5 MB
  con i tempi massimi e con tutti e quattro i pezzi. Bottega, dodici giri da 6 000 richieste: da 27,1 a 27,5 MB
  com'è ora; da 30,7 a 31,2 con i tempi massimi; da 35,4 a 37,5 con tutti e quattro (sale e scende: non una
  retta). Con i pezzi nuovi due verifiche di memoria di `prova.sh` superano la soglia (caricamenti, bottega):
  il livello si ferma più tardi e più in alto.
- **Deciso**: nel progetto entrano la versione di Blaise, i rimedi tolti e i tempi massimi; `TTcpServer.Serve`,
  `TFiberMutex` e `TFiberWaitGroup` reggono ma rallentano le pagine (dal 15 al 25%) e restano fuori finché
  non lo decide l'utente. La modifica della prova e le misure sono conservate fuori dal repository.
- **Difetto nuovo di Blaise** (da `22dca1fc`): dopo la modifica di una costante in `psphttp.pas` la build
  parziale dava un `TestRunner` che non partiva («undefined symbol: pspscript_TPspHostObject_HasMember»); da
  zero andava. Causa isolata in quattro file: una classe intermedia (`TPageObject`) che non ridefinisce un
  metodo `abstract` di un'altra unità. Rimedio: `HasMember` e `Invoke` di `TPspHostObject` con un corpo;
  `build.sh` controlla i nomi mancanti. Otto unità cambiate una alla volta: 200 test ogni volta.
- 200 test, `prova.sh` 90, `confronta.sh` 213 (`errore-lenta.psp` su MySQL 8 una volta su quattro
  «interrotta: 0», come già noto).
- **Rimedi tolti** (secondo commit): `PspReadFile` chiama `ReadFile` del compilatore (stesso esito per un file
  che manca, una cartella, un file che non si può leggere: testo vuoto); `case LowerCase(...) of` diretto in
  `pspmultipart.pas`; `PspListUploads` usa `ListDirectory` (via `opendir`, `readdir`, la posizione del nome
  nella `struct dirent` e l'ordinamento nostro: lei dà già i nomi in ordine di byte). Il commento su
  `DoubleToStr` era vecchio: i numeri li scrive `pspnumber`. Memoria prima e dopo, in kB, su giri uguali:

  | | prima | dopo |
  |---|---|---|
  | pagina che elenca 20 file caricati, 5 giri da 50 000 | 14 404 → 14 496 | 14 652 → 14 756 |
  | `stile.css`, una connessione a richiesta, 6 giri da 100 000 | 21 540 → 21 580 | 21 500 → 21 516 |
  | `saluto.psp`, connessioni tenute, 4 giri da 200 000 | 21 692 → 21 828 | 21 536 → 21 800 |
  | caricamenti da 200 kB, 5 giri da 2 000 | 26 156 → 26 548 | 27 456 → 26 448 |

  Velocità: `stile.css` con la connessione tenuta da 79 405 a 116 153 richieste al secondo; le pagine uguali
  (29 942 e 29 792; 72 497 e 72 810). 200 test, `prova.sh` 90, `confronta.sh` 213.
- **Tempi massimi** (terzo commit, poi corretto dal quarto): l'opzione `--read-timeout=SECONDI` (da 1 a 3600;
  anche nel file di configurazione). Una connessione che tace viene chiusa: prima di una richiesta, dopo una
  risposta, a metà di una richiesta (`tools/silenzio.py`, in `prova.sh` con un secondo: chiuse dopo 1,0 s; con
  `read-timeout = 2` nel file dopo 2,0 s; senza, ancora aperta dopo 8 s). Il conto riparte a ogni pezzo
  ricevuto: non ferma chi è lento. Carico con 75 secondi: 150 raffiche miste, 400 000 e 200 000 richieste, 150
  raffiche con i dati, senza cadute. Velocità con 75 secondi e senza: `stile.css` 105 018 e 112 937 con la
  connessione tenuta, 20 907 e 25 829 con una connessione a richiesta; `index.psp` 68 967 e 73 049, 19 886 e
  16 772; `saluto.psp` 29 605 e 29 970.
- **Perché il valore predefinito resta 0.** Il terzo commit aveva messo 75 secondi come predefinito e, per
  far passare la verifica dei caricamenti, ne aveva allungato il riscaldamento da 400 a 2 400. Rifacendo
  `prova.sh` è poi fallita di poco la verifica «classi» (+1 536 kB, soglia 1 500). Le misure fatte allora,
  stesso programma con e senza `--read-timeout=0`, memoria in MB:

  | | con 75 secondi | senza |
  |---|---|---|
  | caricamenti da 200 kB, venti giri da 2 000 | 23,4 dopo 400; 26,9 27,3 27,9 29,6; poi fra 28,7 e 29,7 | fra 24,3 e 27,3 |
  | oggetti del sito (`negozio`), otto giri da 2 000 | 15,4 16,7 17,1 17,4 17,5 17,6 17,5 17,6 | fra 13,45 e 13,58 |
  | riduzioni di immagini, 500 e poi dieci giri da 300 | 28,7 29,2 30,0 30,8 30,8 31,0 31,2 31,4 31,5 31,5 31,7 | fra 29,8 e 29,96 |
  | pagine con classi, 2 000 e poi quattro giri da 6 000 | 22,1 23,0 22,9 23,1 23,2 | (in `prova.sh`: +8 e +20 kB) |
  | `stile.css`, una connessione a richiesta, sei giri da 100 000 | 25,7 ferma | 21,5 ferma |

  Non è una perdita: la memoria si ferma, 2-4 MB più in alto, ma ci arriva dopo otto-diecimila richieste (le
  riduzioni dopo 3 500 salgono ancora di 0,1 MB a giro), e dodicimila connessioni semplici fatte prima non
  accorciano la salita. Con i tempi massimi accesi, in quattro corse di `prova.sh`: caricamenti +20…+784 kB e
  classi −208…+288 misurate a regime; oggetti del sito +1 068…+1 384 (soglia 1 500); riduzioni +412…+2 020
  (soglia 3 000); senza, le stesse verifiche crescono di 8-250 kB. Tenerli accesi vorrebbe dire ritarare
  quattro verifiche su otto e allungare la prova. **Deciso per ora**: `PspDefaultReadTimeoutMs` torna a 0, le
  verifiche di memoria tornano identiche a prima, l'opzione e la sua verifica restano; se accenderli sempre
  lo decide l'utente.
- 200 test, `prova.sh` 92 (due verifiche in più: le connessioni chiuse per silenzio e l'opzione sbagliata),
  `confronta.sh` 213.

## 2026-12-13 — Tetto alla lunghezza di un testo (8 MB)

- Deciso con l'utente dopo la misura della voce qui sotto: 8 MB per testo, come l'output.
- `pspscript.pas`: `MaxText` (`PspDefaultMaxText`), controllato nella concatenazione di due testi, con le
  lunghezze sommate a 64 bit; oltre, «errore di limite: testo troppo lungo (limite 8388608 byte)», che `except`
  non prende. `SetLength` e `Insert` avevano già un tetto loro (quello dell'output) e non sono cambiati.
- Misura, stessa pagina di prima (`www/prove/troppo-testo.psp`, un testo che raddoppia senza fine): 500 in 7
  millisecondi, processo a 24 456 KB. Prima: 5 secondi e 3 157 792 KB.
- Test in `Limits` (posizione e messaggio, e un testo sotto il limite che si compone); verifica in `prova.sh`
  (90). 200 test, `confronta.sh` uguale, prova della bottega uguale.
- Resta fuori: la somma di molti testi grandi tenuti insieme non è contata. Non misurato.

## 2026-12-13 — Le opzioni senza effetto fermano l'avvio; una pagina può prendere 3 GB

- Deciso dall'utente: i documenti seguono il codice, e ciò che manca si fa solo se serve.
- `--time-limit`, `--memory-limit`, `--max-fields`, `--no-cache` ora sono opzioni sconosciute come le altre
  («Opzione non riconosciuta», l'avvio si ferma). Erano tollerate con un avviso perché lo stesso file di
  configurazione servisse ai due server: il motivo non c'è più, e un limite accettato e non applicato inganna.
  Verifica nuova in `prova.sh` (89).
- Tolte `www/prove/a-pezzi.psp` (usa `Response.Flush`, che non c'è) e `www/prove/troppa-memoria.psp`.
  `lenta.psp` resta: tiene occupato il server due secondi, non promette nulla di falso.
- **Misurato prima di togliere `troppa-memoria.psp`**: la pagina (`while True do S := S + S`) risponde 500
  dopo 5 secondi con «troppe istruzioni», ma intanto il processo è salito a 3 157 792 KB (`/usr/bin/time -f %M`,
  una richiesta sola). Il server poi risponde ancora. Il testo che raddoppia non costa istruzioni, quindi il
  limite delle istruzioni non lo ferma in tempo; perché smetta di crescere dopo i 2 GB non è stato cercato.
  Non corretto in questo commit: serve un tetto alla lunghezza dei testi, da decidere (`NEXT_SESSION.md`).
- Rimandati «se servirà»: `Response.Flush`, limite di tempo per pagina, 503 durante l'arresto.

## 2026-12-13 — Documenti e deploy della versione unica (tappa 3 di 3)

Chiude il passaggio a PasBuild: i documenti dicono una versione sola.

- `doc/TECNICO.md` (nuovo) fonde `doc/pascalscript.md` e `doc/STATO.md`, tolti: riferimento tecnico della
  versione attuale, scritto rileggendo il codice dove i due divergevano. In fondo ha una sezione «Da verificare».
- Scoperto rileggendo, e ora scritto nei documenti invece del contrario: `Response.Flush` non c'è (il nome è
  riconosciuto, la pagina riceve «non c'è ancora in questa versione»); `--time-limit`, `--memory-limit`,
  `--max-fields`, `--no-cache` sono accettate e ignorate con un avviso; i limiti veri di una pagina sono venti
  milioni di istruzioni, 200 chiamate annidate, 8 MB di output, e 5 secondi per un'istruzione SQL; il token dei
  moduli senza sessione è HMAC-SHA256; all'arresto il server smette di ascoltare e aspetta 10 secondi (il 503
  alle richieste nuove non c'è). `MANUALE.md` elencava funzioni che l'interprete non ha (`Sqrt`, `Sin`,
  `StringOfChar`, `RaiseException`…): tolte, e detto ciò che del linguaggio manca (`raise`, `with`, insiemi).
- `MANUALE.md`, `OGGETTI.md` (le prime 240 righe descrivevano l'API Free Pascal: riscritte su quella attuale, col
  generatore), `BLAISE.md`, `ESTRAZIONE_DB.md`, `FONTI.md` (le fonti di Free Pascal in un capitolo «Per il ramo
  fpc»), `PRESTAZIONI.md` (nota: misure storiche), `README.md`, `CLAUDE.md`, `ROADMAP.md`, `NEXT_SESSION.md`.
- `deploy/`: via le tre opzioni senza effetto da `psp.ini` e il blocco FastCGI da `nginx.conf`; `psp.service`
  installa `pspd/target/pspd`.
- Codice, solo commenti e percorsi: intestazioni dei programmi dei siti e di `regole.pas`, `traduci.py`, la
  didascalia «dell'bottega» del listino (residuo della rinomina), i percorsi di riserva nei test
  (`motore/src/…`). L'attesa della bottega è stata riscritta per le sei didascalie, e la differenza letta.
- Provato e tolto: `prova.sh` con la cartella di lavoro sotto `~/.cache/psp` (btrfs) invece che in `/tmp`
  (tmpfs). Con la base dello scheletro su disco i «200 visitatori insieme» falliscono con «database is
  locked» (2 verifiche su 88): è la saturazione di SQLite già nota, che in `/tmp` non si vede. Gli script
  restano su `mktemp` in `/tmp` (`TMPDIR` ne sceglie un'altra), in una cartella loro.
- Restano nei commenti molte frasi «come nella versione per Free Pascal»: dicono da dove viene un comportamento
  e sono vere; il messaggio di `pspdmain` per un'opzione ignorata dice ancora «non c'è nella versione per Blaise».
- Non rifatte: le misure di velocità e memoria riportate in `TECNICO.md` (sono di prima della ristrutturazione).

## 2026-12-13 — I siti come moduli PasBuild; l'officina diventa la bottega (tappa 2 di 3)

- `examples/negozio`, `examples/scheletro`, `examples/bottega` sono moduli dell'aggregatore: `src/main/pascal`
  (con `models`, `dao`, `controllers`), `views/` e `www/` accanto. Spariti i `build.sh` dei siti e `blaise/`.
- **Bottega**: è l'officina (classi nelle viste, dispatcher, azioni), rinominata in tutto: programma, unità,
  variabili d'ambiente (`BOTTEGA_ADMIN`…), base `bottega`. La bottega di prima, con le viste compatibili con
  Free Pascal, resta sul ramo `fpc`.
- **Generatore**: PasBuild non ha un passo che generi sorgenti. `build.sh` compila `pspbeans`, lo esegue per i
  tre siti e poi lancia il goal chiesto; i file generati (`src/main/pascal/generated/*beans.pas`) stanno nel
  repository, così `pasbuild compile` funziona anche da solo, e la CI controlla che siano aggiornati.
- **Regole della bottega**: `regole.pas` è il «test» del modulo bottega (`examples/bottega/target/TestRunner`);
  `confronta.sh` ne pretende l'uscita registrata dalla versione Free Pascal.
- **Scambio della bottega in `confronta.sh`** (nota dell'agente laterale: era uscito dal confronto): rimesso,
  oltre 400 richieste dal catalogo all'area riservata, con le due lettere e le righe della base, in
  `tests/attese/bottega`. È un'istantanea del sito di oggi, non un confronto con Free Pascal (le viste sono
  altre). Tolto ciò che dipende dal giorno: date in ogni forma, anno nel codice degli ordini, colonne
  `arrivato`, `offerta_dal`, `offerta_al`. Ripetuto due volte: uguale.
- **Scheletro fuori dal repository**: provato. `./build.sh install -m psp` installa il motore nel deposito
  locale di PasBuild; la cartella copiata, con `psp` fra le dipendenze al posto di `moduleDependencies`,
  compila e passa la sua prova (`examples/scheletro/README.md`).
- `prova.sh`: 88 verifiche (la prova dell'officina è ora quella della bottega, una volta sola).
- Non verificato: che le attese non cambino in un altro giorno (controllato per ispezione, non con
  un'esecuzione a data diversa); i dati del browser sotto `~/.cache/psp/bottega` e `~/.cache/psp/officina` non
  sono stati toccati: `examples/bottega/avvia.sh` usa i primi, nati dalla bottega di prima.

## 2026-12-13 — La versione per Blaise sale nella radice, a moduli PasBuild (tappa 1 di 3)

- `project.xml` nella radice è un aggregatore (`pom`): `motore` (libreria `psp`, coi 200 test), `pspd` (il
  server), `tools/pspbeans` (il generatore). Un programma per modulo: PasBuild non ne fa due dallo stesso
  `project.xml`. I prodotti stanno nella `target/` di ogni modulo (`pspd/target/pspd`): in un progetto a moduli
  PasBuild non li mette altrove.
- `basedb` va dichiarata anche nei moduli dei programmi: una dipendenza esterna non passa da un modulo all'altro.
- Da `main` escono i sorgenti Free Pascal (`src/`, `tests/psptests.pas`, il codice Pascal dei siti in
  `examples/`, `experiments/`, `pascalscript.version`, la patch, `tests/prestazioni.sh`): restano sul ramo `fpc`.
- Gli script di `blaise/` sono nella radice (`build.sh`, `toolchain.sh`, `prova.sh`, `confronta.sh`); lo stato
  della versione, che era `blaise/README.md`, è `doc/STATO.md`; `blaise/segnalazione` è `segnalazione/` (la issue
  280 cita un commit fisso: i suoi collegamenti restano validi).
- La CI ha un job solo: strumenti, `./build.sh test`, `./prova.sh`, `./confronta.sh`.
- I quattro siti restano per ora in `blaise/examples`, compilati dai loro `build.sh`: tappa 2.

## 2026-12-13 — Blaise e PasBuild diventano il progetto; Free Pascal sul ramo `fpc` (tappa 0 di 3)

Scelta dell'utente: PasBuild come strumento di build e di test e Blaise come compilatore di tutti i progetti;
la versione per Free Pascal si isola e si tocca solo per correggere difetti. Deciso: ramo `fpc` (tag
`fpc-ultima` sull'ultimo commit comune, `afc27fe`), l'officina resta come unica bottega, `confronta.sh`
prova contro risposte registrate.

- `blaise/confronta.sh` ora avvia un server solo e pretende le risposte di `tests/attese` (198 file: pagine,
  file caricati, immagini ridotte, scambi, registro, avvio, posta, oggetti, scheletro, relay, PostgreSQL, MariaDB,
  MySQL, regole). `REGISTRA=1` le riscrive: poi si guarda `git diff tests/attese`.
- Le attese sono state registrate dai programmi Free Pascal (`PSPD`, `NEGOZIO`, `SCHELETRO`, `REGOLE` puntati
  alla build di Free Pascal) e subito dopo il server Blaise le ha rispettate tutte: è il confronto di prima,
  fermato in un file.
- Tolto dal confronto: lo scambio della bottega fra i due programmi (resta la prova dell'officina), le sessioni
  scritte da una versione e rilette dall'altra, la ricompilazione di `tests/riferimento` con `fpc`, lo scarto fra
  i punti delle immagini ridotte (restano nome, tipo e misure).
- Controllato che nessuna attesa dipenda dal giorno: le scadenze dei cookie diventano «quando», le pagine di prova
  non stampano la data di oggi.

## 2026-12-13 — I driver delle basi di dati escono in una libreria: basedb

- Deciso dall'utente: i driver di `blaise/` in un progetto PasBuild a sé, accanto al repository
  (`/home/francesco/IdeaProjects/basedb`), e ciò che riguarda la manipolazione della base disegnato come classi
  proprie della libreria, non lasciato nel motore. Nome: scartati `blaise-db` (occuperebbe il posto di una
  libreria ufficiale dell'autore del compilatore), `tabula` e `base`; scelto `basedb`. Commenti e documenti
  della libreria in inglese, chiesto a lavoro avviato; poi in inglese anche i messaggi d'errore.
- Verificato prima di partire: `psppg` usava dell'interprete solo `PspParseFloat`, `pspmysql` anche
  `PspFloatText`. Il nodo vero era `pspdb.pas`, dove generico e «delle pagine» erano mescolati.
- Nella libreria: i tre driver, `TDbTarget`, e tre classi nuove, `TDbConnection` (apertura da un indirizzo,
  configurazione, transazioni), `TDbStatement` (parametri per nome, `while Next()`, colonne coi valori veri a
  64 bit) e `TDbPool`. 26 test, anche contro PostgreSQL, MariaDB e MySQL veri. Memoria: 4,5 MB sia a 20 000 sia
  a 200 000 giri di apri, transazione, select, chiudi, tre volte (la prima misura saliva: era `ParamStr`
  dentro il ciclo del programma di prova, difetto noto di Blaise).
- Nel motore: `pspdb.pas` da 1 514 a 950 righe, sopra la libreria; tolti `pspdbdriver`, `pspsqlite`,
  `psppg`, `pspmysql`; `psplock` è `TDbLock` col nome di prima. Nessuna attesa cambiata nei 200 test, in
  `prova.sh` e in `confronta.sh`.
- Scelta fatta senza chiederla e poi segnalata: su SQLite la libreria fa ripartire il tempo massimo a ogni
  istruzione; il motore lo spegne (`DeadlinePerStatement := False`) per restare com'era.
- Cambia: un errore della base durante `Next` o una transazione esce come `EPspDbError` (prima l'eccezione del
  driver), con lo stesso messaggio; e segna la connessione come non più da tenere.
- Messaggi in inglese nella libreria senza cambiare ciò che vedono le pagine: errori tipizzati dove servono
  dati (`EDbAddress`, `EDbLibrary`, `SqlState` e `NativeCode` in `EDbError`), e in `pspdb.pas` la conversione
  ai testi italiani (`PspDbText`, `PspDbSqlState`, `PspDbMysqlCode`). `confronta.sh` uguale a prima; una volta
  su tre `errore-lenta.psp` su MySQL 8 ha dato «interrotta: 0» contro «1», il caso di tempi già noto.
- Nella CI il primo giro è caduto due volte per cause non della libreria: lo scambio della bottega a cavallo
  della mezzanotte UTC (23:59:59–00:00:30: date diverse nelle due basi), poi `errore-lenta.psp` su MySQL 8 con
  «0» dal server Blaise. Misurato in locale, 25 giri per parte: una volta su 25 sia col server Blaise di prima
  (`318fd46`) sia con quello nuovo; MySQL 8 non interrompe la `sleep(20)` e risponde dopo 20 s.
- Con l'OK dell'utente la libreria è pubblica (https://github.com/francescotinti/basedb); `toolchain.sh` la
  clona al commit di `toolchain.version`, come Blaise, così la CI la trova. `BASEDB_SRC` per lavorarci in locale.

## 2026-12-12 — Prodotti e utenti dell'area riservata dell'officina alle azioni (tappa C di 3)

- Cinque classi sono diventate tre: `TAdminProdottiController` (Elenco, Rigenera, Nuovo, Crea, Scheda, Cambia),
  `TAdminUtentiController` (Elenco, Nuovo, Crea, Scheda, Modifica), `TAdminProfiloController` (Vedi, Cambia).
  `/admin/prodotti/nuovo` e `/admin/utenti/nuovo` sono indirizzi propri, registrati prima di `/{id}`: sparito
  il confronto `QueryString('id') = 'nuovo'`.
- I moduli arrivano come oggetti: `TDatiProdotto` e `TDatiUtente` (derivano da `TPspRequestData`). I controlli
  e la riscrittura del modulo con gli errori restano a `TPspForm`: l'oggetto dà l'elenco dichiarato dei campi.
  Prezzo, giacenza e peso sono testi nell'oggetto, per mostrare l'errore accanto al campo.
- Lasciati com'erano: le azioni scelte dal campo `azione` (foto) dentro `Cambia`, e `posizione` letta con
  `Form` (scritta male oggi dà «Quella foto non c'è più», come argomento `Int` darebbe 404).
- Cambia: `?continua=x` e `da=x` scritti male danno 404 (prima valevano 1); `attivo=forse` dà 404 (prima
  valeva «no»). Le 188 verifiche di prima passano senza cambiare un'attesa; tre nuove (191): un campo in più
  (`nome`, `id`) non cambia nulla, un sì o no malformato, gli indirizzi nuovi.
- Il carrello resta con `Get`/`Post`, come deciso.

## 2026-12-12 — Oggetto come argomento: solo classi dichiarate per la richiesta (TPspRequestData)

- Una nota di revisione ha ricordato il «mass assignment»; l'utente ha chiesto che il codice sia robusto, con
  controlli anche a carico di chi programma.
- Difesa in compilazione: come argomento di un'azione il generatore accetta solo una classe che deriva da
  `TPspRequestData` (un `TPspBean` vuoto, in `pspbean.pas`). Un modello che deriva da `TPspBean` ferma la
  build con un messaggio che spiega il rischio. Prima bastava derivare da `TPspBean`.
- In `OGGETTI.md` le tre difese in ordine: generatore, forma della classe, controlli di merito nell'azione.

## 2026-12-12 — Un oggetto intero come argomento di un'azione (solo Blaise, tappa B di 3)

- `procedure Salva(Id: Int; Dati: TDatiUtente)`: se il tipo del parametro è una classe `TPspBean` nota al
  generatore, il codice generato la crea e chiama `PspActionObject`, che riempie le proprietà `published`
  scrivibili (testo, intero, `Boolean`, reale) dai campi col loro nome, cercati come gli altri argomenti.
- Scelte: un campo che manca o è vuoto lascia la proprietà com'è dal costruttore (come in Spring; per gli
  argomenti semplici invece «manca = zero»); gli interi stanno in 32 bit, perché della proprietà il motore
  sa «intero» ma non la larghezza, e un `Int` si troncherebbe in silenzio; un controller come parametro è
  rifiutato dal generatore.
- Scritto in `OGGETTI.md` il rischio del «mass assignment»: una classe fatta per il modulo, non il modello.
- Rifatta `testactionsgen.pas` (ora descrive anche `TDatiDiProva`); `testbeansgen.pas` è uguale.
- Nessun uso nell'officina in questa tappa: arriva con la C.

## 2026-12-12 — La pagina del sito anche per il 405 e per le pagine fallite (solo Blaise, tappa A di 3)

- Piano nuovo approvato dall'utente, tre tappe: A, pagina del sito per 405 ed errori nelle viste; B, un oggetto
  intero come argomento di un'azione; C, prodotti e utenti dell'area riservata dell'officina alle azioni.
- `TPspErrorHandler` ha due metodi in più: `NotAllowed(Allowed)` (stato 405 e `Allow` già messi) e
  `PageFailed(Detail): Boolean` (stato già 500). Il dispatcher crea le voci con `NotAllowedEntry` e
  `PageFailedEntry`; `TPspControllerEntry.IsMissing` è diventato `ErrorCase` (`TPspErrorCase`) con `Detail`.
- Diverso dal piano: il metodo si chiama `PageFailed`, non `ViewFailed`, perché il server lo chiama per ogni
  richiesta finita in errore (pagina della radice, vista, eccezione di un controller che nessuno ha gestito),
  non solo per le viste. Viene prima di `500.psp`; se dice di no o fallisce, tutto come prima.
- Per mostrare quella pagina il server esegue una seconda volta intercettori e classe degli errori: è una
  richiesta nuova per il motore (sessione riletta, base di dati riaperta).
- Un errore della classe degli errori non torna più al suo `Failed`.
- Officina: viste `405.psp` e `500.psp`; due verifiche in più (188). La seconda avvia un altro server senza
  `--dev` sulle viste copiate con il listino guastato: in `--dev` si vede il dettaglio, non la pagina.
- Non toccati: il 405 che un controller senza azioni scrive in `Handle` (il carrello con PUT), `BadRequest`.
- claude-mem ora blocca anche `edit` su `pspbean.pas`: le sostituzioni si fanno leggendo con `cat` e riscrivendo.

## 2026-12-12 — Argomenti delle azioni: il nome del campo senza maiuscole e minuscole

- Una nota di revisione ha fatto notare la trappola della tappa 3: il campo si cercava col nome in
  minuscolo, e un `name="PrezzoCent"` nel modulo arrivava all'azione come zero, in silenzio.
- Utente: sì al rimedio. Ora nel nome maiuscole e minuscole non contano, come nei nomi Pascal
  (`QueryStringAnyCase`, `FormAnyCase` in `TPspBeanContext`; vale il primo campo che corrisponde).
- Resta voluto, e scritto in `OGGETTI.md`: un argomento che manca vale zero senza errore.

## 2026-12-12 — Errori e 404 in un punto solo (solo Blaise, tappa 4 di 4)

- `PspBeans().SetErrorHandler(TClasse)`, con `TPspErrorHandler` che deriva da `TPspController` (così ha
  `Bean`, `View`, `Status`): `Missing` per l'indirizzo che nessuno prende, `Failed(Controller, E)` per
  l'eccezione che `OnError` non ha gestito.
- Il 404: il dispatcher ha una voce in più (`MissingEntry`) che il server esegue come un controller, quindi
  con gli intercettori; lo stato 404 lo mette il dispatcher. Nomi: nel piano era `NotFound`, ma
  `TPspController` ha già una `NotFound` (mette lo stato): `Missing`.
- Officina: `gestoreerrori.pas`; tolti `TNonTrovataController`, l'indirizzo `/{altro}` e
  `TOfficinaController.OnError`. `/a/b/c` prima dava il 404 nudo del server, ora la pagina del sito.
- Non provato dal vivo: il 503 dell'officina per un errore della base (non c'era nemmeno prima una
  verifica in `prova.sh`); il meccanismo è nei test (`ErrorsAndNotFoundInOnePlace`).
- 200 test; `prova.sh` dell'officina a 186. Il piano del dispatcher è chiuso.

## 2026-12-12 — Argomenti legati alla richiesta (solo Blaise, tappa 3 di 4)

- I parametri di un'azione li riempie il motore, per nome: `procedure Scheda(Id: Int; Foto: Int)`. Il generatore
  scrive per ognuno `PspActionInteger(Controller, 'Id')` (o `Text`, `Float`, `Boolean`).
- Dove si cerca: indirizzo se il modello ha quel nome, poi modulo, poi query (come promesso nel piano). Il
  server mette i parametri dell'indirizzo fra quelli della query: per distinguerli il controller guarda il
  modello con cui è stato registrato (`BindAction` lo riceve).
- Scoperto provando: `QueryString` e `Form` degli oggetti del sito distinguono maiuscole e minuscole, i nomi
  Pascal no. Regola: il campo è il nome del parametro in minuscolo.
- Assente o vuoto = zero; presente ma malformato = l'azione non gira e `BadRequest` risponde 400
  (`EPspBadArgument`, presa da `Handle`). Nell'officina `BadRequest` è la pagina 404 del sito: così
  `/admin/categorie/abc` resta un 404 come prima.
- Officina: le azioni di prodotto, ordini e categorie prendono i loro argomenti; `?foto=due` ora è 404
  (prima valeva 1).
- Inciampi: in Blaise il reale è `Float64` (`Double` non c'è senza `ClassicPascalTypes`); `Result` passato
  come `out` avrebbe fermato il compilatore (variabile locale).
- 199 test (`ArgumentsOfAnAction`); `prova.sh` dell'officina a 185.

## 2026-12-12 — Più azioni per controller (solo Blaise, tappa 2 di 4)

- `PspBeans().AddAction('GET', '/admin/ordini/{codice}', 'TAdminOrdiniController', 'Scheda')`: le azioni sono i
  metodi `published` senza parametri di un controller. Blaise non ha RTTI: il generatore ora legge anche le
  classi che derivano da `TPspController` e per ognuna che ha azioni scrive una `TPspActionSet`
  (`ProvideActions`); per questo la classe si registra per nome.
- Scelta dell'indirizzo: vince il primo modello che corrisponde, poi si guarda il metodo fra le azioni di quel
  modello; se manca, 405 con `Allow` (lo manda il server: nessun controller gira, nemmeno gli intercettori).
  Scartato «prova il modello dopo»: nell'officina `/{altro}` e `/{cat}/{slug}` avrebbero preso tutto e il 405
  non sarebbe mai uscito.
- L'azione la chiama `TPspController.Handle`, non il dispatcher: così `TAdminController.Handle` (controllo del
  ruolo, poi `inherited`) vale anche per le azioni senza cambiare. La prima idea, chiamarla dal dispatcher,
  avrebbe saltato quel controllo.
- `Find` del dispatcher prende anche il metodo e restituisce `Allowed`; nel motore `FindController`
  (`MatchController` resta, per GET).
- Officina: `TProdottoController` (due azioni al posto di un `Get` che distingueva i due indirizzi guardando un
  parametro), ordini e categorie dell'area riservata (due classi ciascuno → una). Cambia una risposta: POST su
  un indirizzo con sole azioni GET dà il 405 del server (con `Allow`) invece di quello scritto dal controller.
- Inciampo: nei test il registro è già chiuso (`Seal`), e `AddAction` rifiuta prima di ogni altro controllo:
  i rifiuti si provano su un `TPspBeanRegistry` creato dal test.
- 198 test (`ActionsOfAController`, `ActionsAreRegisteredByName`, `TheActionBindingIsCurrent`; file generato
  nuovo `testactionsgen.pas`); `prova.sh` dell'officina a 184.

## 2026-12-12 — Dispatcher come pezzo a sé (solo Blaise, tappa 1 di 4)

- Utente: «potenziare il framework introducendo una sorta di DispatcherServlet stile Spring». Ha scelto
  tutte e quattro le parti (più azioni per controller, argomenti legati, errori e 404 centrali, dispatcher
  come pezzo a sé), solo su Blaise e nell'officina; indirizzi dichiarati nella tabella di `siteconfig.pas`
  (scartato il commento sopra il metodo letto dal generatore: l'ordine fra classi diventerebbe implicito).
- La sessione in cui era nato il lavoro si è fermata prima del piano (una domanda letta dal servizio come
  richiesta del ragionamento interno); ripreso da zero in una sessione nuova, senza codice perso.
- Tappa 1, senza cambiare comportamento: unità nuova `pspdispatch.pas`. `TPspDispatcher` ha i passi come
  metodi virtuali (`Find`, `NewController`, `Applies`, `Invoke`, `Failed`, `Dispatch`); i modelli degli
  indirizzi (`TPspPattern`, `PspNewPattern`, `PspSplitPath`) sono usciti da `pspengine.pas` e servono
  anche a `Server.Route`. Il motore tiene un dispatcher (`TPspEngine.Dispatcher`).
- Diverso dal piano: la classe si consegna con `PspSetDispatcher(TClasse)`, non con
  `PspBeans().SetDispatcher`: `pspbean` sta sotto `pspdispatch` e non può nominarne la classe.
- A `TPspBeanContext` tre metodi per il dispatcher: `IsEnded`, `EndNow`, `SetHandlerName`.
- Inciampo: `EPspError` è dichiarata in `psptranslate`, non in `pspscript`.
- 195 test (nuovo: `TheDispatcherCanBeReplaced`).

## 2026-12-12 — Oggetti delle pagine in Session e Application (solo Blaise)

- Utente: rendere gli oggetti disponibili da una pagina all'altra; alla mia proposta («copia») ha chiesto
  se non si potesse pensare a una serializzazione: era quella, l'avevo chiamata male.
- Scelta: serializzare all'assegnazione e deserializzare alla lettura, da soli, dentro `Session` e
  `Application` (come le sessioni serializzate di Java). Scartato l'oggetto vivo in memoria: il tipo è
  legato alla pagina compilata, ci sono i cicli e la concorrenza, e le sessioni su file non lo terrebbero.
- Nell'interprete: `vkSnapshot`, `Pack`/`Unpack`, `AcceptsPageObjects`, `TPspCode.Classes`; in
  `pspsession.pas` il marcatore `o`. Una chiave mai scritta letta in una variabile di classe dà `nil`.
- Una sola direzione: un oggetto compilato del sito che legge quella chiave riceve un errore.
- Inciampi: `Packed` è una parola riservata di Blaise; in un test del motore il nome `TContatore` dava
  «identificatore doppio» (causa non cercata: rinominato).
- Nell'officina: «Visti di recente» nella scheda del prodotto (`TVisti` in `src/views/before.psp`, tenuto
  in `Session` dalla vista `prodotto.psp`; nessuna modifica al codice compilato). Diverso dal piano: si
  ricorda solo a chi ha già una sessione, perché al tetto delle sessioni il server rifiuta le nuove
  («troppe sessioni aperte») e una pagina pubblica che ne apre una per visita lo raggiungerebbe.
  La sua `prova.sh` passa da 180 a 183 verifiche.
- Errore mio: `git add blaise` ha messo nel commit `3dc989d` il file di prova dell'utente
  `blaise/examples/officina/www/test001.psp`; tolto da git nel commit dopo (resta nella storia).
- 194 test; `tests/pagine-classi` ha `before.psp` e le pagine `sessione-mette`, `sessione-legge`,
  `applicazione`, `errore-altra-classe`; `blaise/prova.sh` prova anche il riavvio con `--sessions`.

## 2026-12-12 — L'officina: un sito che usa le classi nelle viste (tappa 4 di 4)

- Utente, correggendo un mio equivoco: emporio e bottega del repository devono continuare a girare
  anche su Free Pascal («se uno scarica il repository gli deve funzionare»); la novità va in una
  **copia della bottega da eseguire con Blaise**. Nome scelto: «officina».
- `blaise/examples/officina`: copia intera di `blaise/examples/bottega` (codice Pascal) più le viste e
  la radice di `examples/bottega`, tutto rinominato; `build.sh`, `avvia.sh`, `prova.sh` suoi. Senza
  `regole.pas` (serviva al confronto con Free Pascal). Non si tiene allineata alla bottega.
- Nelle viste i pezzi di pagina ripetuti sono classi (`before.psp`): `TComponente` con `Scrivi`
  astratto, `TVetrina`, `TCampo` → `TCampoTesto`/`TCampoParola` (cambia solo l'`<input>` e il ruolo
  dell'errore), `TPassi`. 38 chiamate nelle viste riscritte (`TCampoTesto.Create(…).Scrivi`).
  L'HTML non cambia: la prova della bottega, 180 verifiche, passa con le stesse attese.
- `blaise/prova.sh` compila l'officina ed esegue la sua prova (84 verifiche in tutto).
- Regola scritta in `CLAUDE.md`: niente classi nelle pagine di emporio e bottega.

## 2026-12-12 — Classi nelle pagine: proprietà e visibilità (tappa 3 di 4)

- `private`, `protected`, `public` (e `published`, uguale a `public`) come sezioni della classe;
  `property Nome: Tipo read … write …` sopra un campo o un metodo.
- Scelte: `private` vale per la sola classe (in Delphi varrebbe per tutta l'unità: qui un'unità non
  c'è, e la regola stretta è quella che ci si aspetta venendo da Java); il controllo è alla
  compilazione, dove il membro è nominato. Una proprietà senza `write` non si assegna (errore di
  compilazione). I metodi dietro una proprietà passano per l'elenco dei metodi: se sono `virtual`
  vale quello ridefinito. Niente proprietà con indice.
- La scrittura con un metodo costruisce la chiamata all'esecuzione: l'albero dello script è in
  cache e condiviso fra le richieste, non ci si può scrivere il valore.
- Verifiche: 192 test (1 nuovo), `prova.sh` 83 (2 nuove: `proprieta.psp`, `errore-private.psp`).

## 2026-12-12 — Classi nelle pagine: ereditarietà (tappa 2 di 4)

- `T = class(Base)`, `virtual`, `override`, `abstract`, `inherited Metodo(…)` e `inherited` da solo,
  `is`. La classe che estende copia gli elenchi di campi e metodi della base e aggiunge in coda: le
  posizioni non cambiano, perciò la chiamata della tappa 1 (per posizione, nell'elenco della classe
  dell'oggetto) dà già il metodo ridefinito. `override` sostituisce la voce, un metodo ridichiarato
  senza `override` ne aggiunge una (nasconde: vale il tipo della variabile).
- Scelte: come in Delphi, `inherited` da solo (o `inherited Create`) non fa nulla se la base non ha quel
  metodo; `override` chiede la stessa intestazione e un metodo `virtual`; un campo non può riusare il
  nome di un membro della base. Da base a derivata si assegna direttamente, col controllo
  all'esecuzione: `as` e le conversioni di tipo non ci sono.
- Verifiche: 191 test (2 nuovi), `prova.sh` 81 (2 nuove: `eredita.psp`, `errore-astratto.psp`).

## 2026-12-12 — Classi nelle pagine, sul server per Blaise (tappa 1 di 4)

- Utente: «permettere di dichiarare oggetti e utilizzarli direttamente dentro ai file psp». Sta
  provando Blaise anche per altri progetti ed è orientato ad adottarlo al posto di FPC: poiché
  l'interprete della versione Blaise è nostro, le classi si fanno lì, **senza l'obbligo dello stesso
  risultato sulle due versioni** (Pascal Script non ha classi nello script). Si resta in questo
  repository. Chiesto anche: le classi compilate di modelli e controller devono continuare a funzionare.
- Piano approvato in quattro tappe: 1 classi di base; 2 ereditarietà (`class(TBase)`, `virtual`,
  `override`, `inherited`, `is`); 3 proprietà e visibilità; 4 manuale e un sito d'esempio nuovo, copia
  dell'emporio riscritta con le classi (nome proposto: «officina», da confermare).
- Tappa 1, in `pspscript.pas`: `type T = class … end` con campi, metodi, costruttori con argomenti,
  `Self`, membri per nome dentro i metodi, `nil`, `=`/`<>`, `T = class;`. Un metodo è una procedura dello
  script con `Self` nella casella 1: `CallRoutine` serve procedure, metodi e costruttori. La chiamata
  passa già per l'elenco dei metodi della classe dell'oggetto, così l'ereditarietà non la cambierà.
- Scelte: un oggetto dura fino alla fine della pagina (`Free` accettato, non fa nulla; niente
  distruttori); non entra in `Session`/`Application` né negli oggetti del server (errore); tetto di un
  milione di oggetti per pagina; una classe della pagina non può avere il nome di un tipo del programma.
- Memoria: con l'ARC due oggetti che si tengono a vicenda non si rilasciano; l'esecuzione tiene l'elenco
  degli oggetti e a fine pagina ne svuota i campi. Misurato in `prova.sh`: 6000 richieste, mille oggetti
  a coppie l'una, da 19 368 a 19 432 kB.
- Verifiche: 189 test (3 nuovi), `prova.sh` 79 (5 nuove, su `tests/pagine-classi`), `confronta.sh` 188
  senza le tre basi (lo strato dei dati non è toccato), scheletro e bottega su Blaise compilati.
- Un primo equivoco: avevo duplicato l'intero progetto in una cartella nuova; l'utente intendeva un sito
  d'esempio nuovo. La copia è stata cancellata.

## 2026-12-09 — Passaggio a Blaise 0.17.0-SNAPSHOT

- Utente: passare subito, «anche un piccolo vantaggio è importante». `blaise/toolchain.version` fissa
  il commit `c8999ceb` del ramo principale (compilato col programma della release v0.16.2);
  `toolchain.sh` rifà il compilatore quando il commit fissato cambia (prima, trovandone uno, non
  faceva nulla).
- Tolto il rimedio per `Format`: la bottega su Blaise usa `Format('%d,%.2d')` e `Format('%.5d')` come
  la versione per Free Pascal; `ConZeri` non c'è più. Gli altri rimedi restano: riprovati, servono.
- Il programma minimo della caduta con le scadenze è stato aggiunto alla issue 280 (commento).

## 2026-12-09 — Il progetto compilato con Blaise 0.17.0-SNAPSHOT

- Prova, senza cambiare la versione fissata (v0.16.2): copia di lavoro a parte e
  `PSP_TOOLS=~/.cache/psp/tools-master` (ramo principale di Blaise, `c8999ceb`). Compila senza
  modifiche: 186 test, `prova.sh` 74, `confronta.sh` 217 con le tre basi, bottega 180.
- Rimedi che là non servirebbero più: gli zeri a mano per `Format('%.2d')`; `IntToHex` c'è;
  `FloatToStr` c'è e non perde memoria (dà `166.7`, `0.3`, `1E20`); `StrToIntDef` ora accetta
  `$1F` e `0x1f` come Free Pascal (non lo spazio davanti).
- Rimedi che servono ancora (riprovati): le cinque funzioni che non rilasciano il testo, `case` su
  una funzione, `ListDirectory`, memoria per fibra, `@Testo[i]`, `@Result`, riferimento a classe
  `nil`, graffa in un commento. Mancano ancora `StringOfChar`, `StrToFloat`, `Now`, `StringReplace`.
- **Tempi massimi: ora c'è il programma minimo** (`blaise/segnalazione/deadline_crash.pas`: un
  `TTcpServer` che legge con una scadenza e risponde; `ab -c 20`). Sulla v0.16.2 cade (errore di
  segmentazione) entro 300 000 richieste, due prove su due; sul ramo principale è caduto in una
  prova su due (l'altra ha retto 500 000 richieste). Senza scadenze sulle connessioni non cade
  (300 000 richieste, tutte e due le versioni). `async.io.pas`, `net.tcp.pas`, `async.sync.pas`,
  `io.files.pas` e `net.http.server.pas` sono identici alla v0.16.2. Non ancora aggiunto alla issue.
- Nota: due versioni del compilatore nella stessa cartella si confondono i file `.o` già compilati
  («unreadable iface»): una cartella per versione.

## 2026-12-09 — Segnalazione a Blaise inviata

- Utente: «fai la segnalazione». Issue https://github.com/graemeg/blaise/issues/280, una sola (come la
  #274 già accolta là), col testo di `blaise/segnalazione/SEGNALAZIONE.md` e il collegamento ai programmi.
- Prima dell'invio, i programmi riprovati sul ramo principale di Blaise (`c8999ceb`, v0.17.0-SNAPSHOT,
  compilato in `~/.cache/psp/blaise-master`): `Format` con la precisione è già corretto (tolto
  dall'elenco, con un grazie), gli altri sei si riproducono con gli stessi numeri. Tolta anche la
  sezione «non difetti»: nel frattempo là è uscita una guida per chi viene da Free Pascal.
- La versione fissata resta la v0.16.2: i rimedi restano tutti.

## 2026-12-09 — Prestazioni dei due siti, guida a Blaise, segnalazione pronta

- **`doc/PRESTAZIONI.md`** e `tests/prestazioni.sh`: emporio e bottega sui due server, prova breve e
  15 minuti di carico per server (17,9 milioni di richieste, nessuna risposta sbagliata). Emporio
  alla pari; bottega su Blaise più lenta del 18–22%, e alla metà sulla pagina iniziale (causa non
  cercata). Una prima misura fatta con `--dev` dava Blaise avanti sulle schede dell'emporio: senza
  `--dev` è indietro del 4%.
- **`doc/BLAISE.md`**: regole per scrivere nel dialetto e portare un'unità da Free Pascal.
- **`blaise/segnalazione/`**: testo in inglese per chi mantiene Blaise e sette programmi di
  riproduzione, ricompilati e misurati tre volte ciascuno. **Non inviata**: aspetta l'OK dell'utente.
- Errore mio corretto prima dell'invio (visto anche dall'agente che osserva): il primo programma
  sulle fibre dava 2,2 GB per 600 000 fibre, ma le figlie non giravano mai (il genitore cedeva con
  `FiberYield` e loro non partivano): era memoria di fibre in attesa, non persa. Riscritto (cento
  figlie, poi il genitore dorme finché sono finite): 154 byte per fibra, come i 170 del server.
  Nella libreria ogni fibra resta in `GAllTasks` fino all'arresto: causa probabile.
- `ListDirectory` rimisurato: la perdita non è proporzionale ai file (124 byte con uno, 310 con
  venti, 12 000 con duecento). `@Testo[i]`: con uno o due giri il programma cade sempre, da tre in
  su mai.

## 2026-12-09 — Blaise: MySQL e MariaDB (tappa 4d)

- `pspmysql.pas` su `libmariadb.so.3`, caricata con `dlopen` come libpq, **solo con le istruzioni
  preparate** (`mysql_stmt_*`): i `:nome` diventano `?` e i valori partono a parte, in binario.
  `MYSQL_BIND` (112 byte) e `MYSQL_FIELD` si compongono e si leggono in memoria: il dialetto lo
  regge. Disposizione, numeri delle opzioni e dei tipi controllati su `mariadb_stmt.h`, `mysql.h` e
  `mariadb_com.h` di Connector/C 3.4 (presi dal suo deposito: il pacchetto di sviluppo non si
  scaricava). Il ripiego vietato dal piano (valori nel testo) non è servito.
- Righe tutte in memoria (`mysql_stmt_store_result`, con `STMT_ATTR_UPDATE_MAX_LENGTH` per sapere
  quanto spazio dare a ogni colonna): più istruzioni aperte sulla stessa connessione. Colonne lette
  come testo, i reali come numeri; tipi classificati come in `mysqlconn.inc` di SQLdb.
- `pspdb.pas`: ramo MySQL (socket, TLS, tetto di durata con `max_statement_time` e poi
  `max_execution_time`), `pspdao.pas` riconosce la chiave doppia dal numero 1062.
- Confronto (`tests/pagine-mysql`, in `confronta.sh` con `PSP_TEST_MYSQL` e `PSP_TEST_MYSQL8`; nella
  CI ci sono, e il lavoro `blaise` ha ora MariaDB e MySQL): diciassette tipi di colonna con valori
  e nulli, UTF-8 a quattro byte, barra rovesciata e virgolette, un valore ostile, transazioni,
  chiave doppia, istruzioni annidate, errore di SQL, istruzione interrotta. Uguali su MariaDB 11.8
  e MySQL 8.4 tranne una cosa lasciata fuori dalla pagina: una colonna `int unsigned` nulla si
  legge `0` con SQLdb e vuota con Blaise. A mano e uguali: socket Unix, `tls=require`,
  `tls=verify`, porta chiusa, parola sbagliata, connessione chiusa dalla base mentre riposa.
- Test `MysqlMarking` e `MysqlServers` (i casi d'iniezione di `TEngineTest.DbServers`: apice,
  barra rovesciata prima dell'apice, più istruzioni, `' or '1'='1`, un numero passato come testo
  ostile): 186 test.
- **Perdita trovata e tolta, nata nella 4c**: una pagina che fallisce su MySQL perdeva 47 byte.
  Non era il driver (programma a parte: fermo) né lo strato dei dati (idem); un tracciatore di
  `malloc` precaricato (`~/.cache/psp/tappa4/traccia`) ha mostrato che la libreria C non perdeva
  nulla. Era `GetEnvironmentVariable`, già nell'elenco dei difetti di Blaise, chiamata a ogni
  connessione nuova per `PSP_DB_<NOME>_PASSWORD`: con PostgreSQL non l'avevo vista perché la
  prova aveva la parola nell'indirizzo. Ora `getenv` di libc (`PspEnvironment`). Riproduzione:
  `~/.cache/psp/perdita/ambiente.pas` (78 byte a chiamata). Una prima ipotesi (un testo composto
  dentro un `try`) era sbagliata.
- Il compilatore si è fermato di nuovo («address taken of promoted register») compilando `Run`,
  dove c'erano l'indirizzo di una variabile locale e chiamate a funzioncine che prendevano
  l'indirizzo di un parametro: tolti tutti e due insieme, quale dei due fosse non l'ho separato.
- Misure e ciò che non è verificato: `blaise/README.md`, «MySQL e MariaDB». `confronta.sh` 217.
- La prima CI è fallita sul confronto, non su Blaise: con FPC 3.2.2 la versione per Free Pascal
  legge negativa una colonna `int unsigned` oltre 2^31 (4 000 000 000 → −294 967 296); in locale,
  con FPC 3.2.3, è giusta. La pagina di confronto ora usa 2 000 000 000; il difetto è scritto in
  `pascalscript.md` e resta da decidere se aggirarlo in `src/pspdb.pas`.
- Con questa la tappa 4 è chiusa.

## 2026-12-09 — Blaise: PostgreSQL (tappa 4c)

- Sonda prima (`~/.cache/psp/tappa4/sonda/sondapq.pas`): dal dialetto si carica `libpq.so.5` con
  `dlopen` e la si chiama tramite puntatori a funzione; le classi con metodi astratti
  funzionano. Diverso dal piano, e meglio: nessuna dipendenza fissa del programma (come la
  versione per Free Pascal, che carica la libreria al primo uso), nessun pacchetto di sviluppo,
  nessun controllo in più in `blaise/build.sh`.
- `pspdbdriver.pas` (connessione e istruzione astratte), `pspsqlite.pas` adattato, `psppg.pas`
  nuovo, `pspdb.pas` che parla coi due: `PspParseDbTarget` portata con gli stessi messaggi,
  valori solo come parametri (`PQexecParams`, tipi come li dichiara SQLdb), colonne dagli OID,
  connessioni tenute da parte come in `src/pspdb.pas`, stato SQL in coda agli errori (chiave
  doppia: 23505).
- Confronto coi due server sulla stessa base (`tests/pagine-pg`, in `confronta.sh` se c'è
  `PSP_TEST_PG`; nella CI c'è): quindici tipi di colonna con valori e con nulli, UTF-8 e un
  valore ostile, conteggi di insert, update e delete, somme e medie, transazione annullata,
  confermata, guasta dopo un errore, lasciata aperta; chiave doppia; istruzioni annidate;
  errore di SQL; istruzione interrotta dopo 5 secondi dal server della base. Uguali al primo
  confronto tranne due cose mie nella pagina. Provati a mano e uguali: socket Unix,
  `tls=require`, `tls=verify` con l'autorità giusta e con una sbagliata.
- Trovato confrontando: nella versione per Free Pascal un parametro seguito da `::tipo`
  (`:n::integer`) non è riconosciuto da SQLdb («l'istruzione non ha un parametro :n»); su
  Blaise sì. Si scrive `cast(:n as integer)`, che vale per tutti e due. E `DB.LastId` senza
  insert, su una connessione ripresa, dà un identificativo vecchio (annotato in
  `NEXT_SESSION.md`).
- Difetto nuovo del compilatore: `@Result` in una funzione piccola lo ferma
  (`~/.cache/psp/perdita/indirizzo_result.pas`).
- Misure e ciò che non è verificato: `blaise/README.md`, «PostgreSQL». 184 test Blaise (3
  nuovi: indirizzi, numerazione dei parametri, server vero con caduta della connessione),
  `confronta.sh` 199 con PostgreSQL, `prova.sh` 74.

## 2026-12-09 — Blaise: posta verso un relay SMTP (tappa 4b)

- Prima la sonda (`~/.cache/psp/tappa4/sonda/sonda.pas`): dal dialetto si apre un socket di
  libc (`getaddrinfo`, `socket`, `connect`, `send`, `recv` dichiarate `external`) con
  `SO_RCVTIMEO` e `SO_SNDTIMEO`. Con 1,5 s di tempo massimo: relay che tace 1505 ms, coda
  d'ascolto piena 1508 ms, porta chiusa e nome inesistente subito. I tempi massimi della
  libreria di Blaise (che fanno cadere il programma) non servono.
- `blaise/src/main/pascal/pspmail.pas`: `--mail=smtp://host[:porta]` con le regole e i
  messaggi di `src/pspmail.pas`, dialogo nella classe `TSmtpTalk` (saluto, EHLO, MAIL FROM,
  RCPT TO, DATA, QUIT; risposte su più righe; 5 secondi per passo). Niente autenticazione né
  TLS, come là.
- Misure sul server Blaise: la stessa lettera della versione per Free Pascal contro un server
  SMTP vero (aiosmtpd), byte per byte tolte data e identificativo; con tre invii fermi su un
  relay muto, 200 altre richieste servite in meno di un millesimo di secondo l'una; 1100
  lettere a 8 alla volta: memoria ferma (13180 → 13204 kB), 6 descrittori aperti alla fine.
- `blaise/tools/relay_finto.py` (solo libreria standard, così gira nella CI) e quattro
  verifiche nuove in `confronta.sh` (188): stessa lettera dai due server, stessi esiti e
  stesse righe di registro per rifiuto (550), casella piena (452 dopo il testo), relay che
  tace e relay spento; due avvii rifiutati. Un test nuovo (181): indirizzi accettati e
  rifiutati, relay che non c'è, nome che non esiste.
- Non fatto: la conferma d'ordine della bottega Blaise mandata a un relay (la bottega usa lo
  stesso `TPspMailer`; provata la pagina, non il sito intero).

## 2026-12-09 — Blaise: file di configurazione e sessioni su file (tappa 4a)

- `--config=FILE` (unità nuova `pspconfig.pas`, lettore `.ini` scritto a mano con le regole di
  `src/pspserve.pas`) e `--sessions=FILE` (`TPspSessionStore.SaveTo`/`LoadFrom`: stesso formato
  di testo della versione per Free Pascal, scrittura atomica, permessi 600, salvataggio ogni 30
  secondi e all'arresto ordinato tramite un gancio nuovo in `psphttp`, `PspStopHook`).
- **Difetto vero della versione per Free Pascal, trovato leggendo un suo file con Blaise**:
  l'ultimo uso di una sessione era scritto come ora locale spacciata per UTC (in Italia un'ora
  o due avanti). Dentro la stessa versione tornava, tranne a cavallo del cambio dell'ora (una
  sessione poteva durare un'ora di più o scadere subito). Ora sono secondi Unix veri
  (`src/pspengine.pas`, con un test che senza la correzione fallisce). Al primo riavvio dopo
  l'aggiornamento un file vecchio è letto spostato di quell'ora, una volta.
- Fuori dal piano, deciso strada facendo (segnalato anche da un agente a fianco): il server
  Blaise ignorava in silenzio le opzioni sconosciute. Ora un'opzione sconosciuta ferma l'avvio
  come nella versione per Free Pascal (un `--trust-proxi` non passa più inosservato); le
  quattro che là esistono e qui no (`--time-limit`, `--memory-limit`, `--max-fields`,
  `--no-cache`) non fermano l'avvio, perché lo stesso file serva ai due server, ma scrivono
  su stderr che non hanno effetto.
- Avvisi sulla parola d'ordine di una base (sulla riga di comando; in un file leggibile da
  altri): portati, anche se PostgreSQL e MySQL arrivano con le tappe 4c e 4d.
- **Corsa vera nella bottega, nelle due versioni**: la foto di prova prima di accettare un
  caricamento aveva un nome fisso (`prova-foto.jpg`); due caricamenti nello stesso istante si
  pestavano e uno era rifiutato come «non si legge». Nella tappa 3b la verifica delle 12 foto
  insieme era passata per caso; oggi è fallita e ha mostrato il difetto. Ora il nome è della
  richiesta: 36 foto insieme, 144 file su 144, tre volte, nei due programmi.
- La bottega avviata con l'ambiente sbagliato: una riga sola (`bottega: …`) ed esito 2 nelle
  due versioni (in Free Pascal uscivano anche due «EAccessViolation»); due verifiche nuove
  nella sua `prova.sh` (180).
- «300 messaggi insieme»: riprodotto e capito. Non è l'attesa corta: è SQLite saturo dalle
  scritture, e chi aspetta riprova a intervalli e può restare indietro oltre il tempo massimo
  («database is locked», 500, nulla scritto a metà). Uguale nelle due versioni; 5 secondi non
  bastano, WAL aiuta ma non basta (misure e strade in `NEXT_SESSION.md`). Per il piano il
  motore resta com'è; la verifica ora chiede ciò che è garantito (ogni 302 ha la sua riga,
  almeno 200 su 300 passano, il resto sono errori dichiarati).
- Verifiche: 180 test Blaise (8 nuovi: sessioni salvate e rilette, file della versione per
  Free Pascal riletto, scadute, tetti, dodici file rovinati, configurazione); `confronta.sh`
  184: stesso `.ini` ai due server, sessione scritta dall'uno e riletta dall'altro nei due
  versi (valori col loro tipo, scadenza propria, token dei moduli), sei avvii rifiutati con lo
  stesso messaggio; 105 test Free Pascal sui due interpreti, nessuna perdita di memoria;
  prove di bottega, emporio, scheletro. Una volta, in `blaise/prova.sh`, la verifica «corpo
  oltre --max-request: 413» è fallita; rifatta 12 volte prima e dopo le modifiche, sempre 413:
  non l'ho spiegata.

## 2026-12-09 — Blaise: la bottega intera (tappa 3b)

- Portato il resto: prodotti con le foto caricate, categorie, utenti e ruoli, profilo, registro,
  recupero della parola (`RecuperoDao`), sitemap e robots. Sette unità, circa 1 370 righe; in
  `siteconfig.pas` gli indirizzi sono ora gli stessi di `examples/bottega/src/BottegaConfig.pas`.
  Motore Blaise e `src/` non toccati: non mancava nulla.
- **`examples/bottega/prova.sh` passa intera contro il programma Blaise: 178 verifiche su 178**,
  al primo tentativo dopo la compilazione. `PARTI=` è sparita da `blaise/prova.sh`; la variabile
  resta nello script ma nessuno la usa.
- Scelte: il segnale «le foto col nome vecchio sono da cercare» (in Free Pascal
  `InterlockedExchange` su una variabile dell'unità) sta in `adminconfig.pas` dietro il
  `TPspLock` già creato all'avvio; l'orologio è `InstantNow().ToUnixMillis()`; i `Format` con
  `%d` sono diventati concatenazioni; il controllo del token (64 cifre esadecimali) usa
  `PspOnlyChars`.
- `blaise/tools/traduci.py` ha imparato dal lavoro: variabili locali col nome di un metodo, `try`/
  `finally` con soli `Free`, `LineEnding`, `StrToIntDef`, `Inc`; non sovrascrive più un file che
  esiste. Rifatte per prova quattro unità: restano da correggere a mano 2, 7, 24 e 32 righe.
- `confronta.sh`: lo scambio fra i due programmi copre tutto il sito, 283 richieste (prima 114)
  con risposte uguali — prodotti, 13 caricamenti di foto (JPEG, PNG, WebP, CMYK, grigia,
  progressiva, da 50 milioni di punti; GIF, WebP animata e un file di testo rifiutati) con nomi
  e misure dei file uguali (i byte no: librerie diverse), categorie, utenti, un secondo ruolo,
  registro, recupero della parola fino al nuovo accesso, sitemap con `--public-url`. Uguali
  anche le due lettere (decodificate; tolto il token) e, alla fine, le 390 righe delle due basi
  (tolte date e impronte). Il mio primo scambio non mandava la lettera di recupero (utente
  lasciato disattivo, lettere in base64 lette senza decodificarle): se ne sono accorti i
  controlli «due lettere» e li ho corretti nello script, non nel sito.
- `blaise/prova.sh`: 12 foto caricate insieme su 12 prodotti, a ognuno la sua (lo dice la
  misura), 36 file ridotti e 12 originali; 150 giri di foto caricata, rifatta, servita e tolta
  senza file rimasti. Memoria nei giri di foto, misurata a parte su 1 500 giri: da 18,5 MB sale a
  27,7 MB nei primi 650 giri, poi è ferma (27,7 → 27,9 MB negli ultimi 900). Non l'ho
  dimostrato, ma la spiegazione più probabile è la base che cresce col registro (tre righe a
  giro) fino a riempire la memoria che SQLite tiene per connessione; un'immagine persa a giro
  sarebbero centinaia di MB. La verifica nello script ammette 4 MB.
- Visto strada facendo, versione Free Pascal: avviata con l'ambiente sbagliato la bottega scrive
  il messaggio giusto ed esce con 217, ma poi stampa anche due «EAccessViolation»; la versione
  Blaise no. Annotato in `NEXT_SESSION.md`, non corretto qui.
- 172 test Blaise, 105 Free Pascal, prova della bottega sui due interpreti Free Pascal.

## 2026-12-09 — Blaise: la prima parte della bottega (tappa 3a)

- Decisione dell'utente: cominciare da una parte rappresentativa, con la bottega intera come
  obiettivo. In `blaise/examples/bottega` ci sono catalogo (home, categorie, schede, listino,
  foto disegnate), carrello (modulo e `/api/carrello`), checkout, conferma, ringraziamento, e
  dell'area riservata guardia, accesso, uscita e ordini: 12 modelli, 8 DAO interi, 16 controller.
  Viste, `www` e `global.psp` sono quelle di `examples/bottega`, non toccate. Il resto dell'area
  riservata risponde 404 (dietro la guardia) fino alla tappa 3b.
- Al motore non mancava nulla: nessuna modifica a `blaise/src/main/pascal` né a `src/`.
- **Difetto di Blaise trovato**: `Format` ignora la precisione degli interi (`%.2d`, `%.5d`),
  senza errore: 12,05 € sarebbe uscito «12,5 €» e il codice d'ordine `BT2026-42`. Riproduzione in
  `~/.cache/psp/perdita/formato_zeri.pas`, voce nei difetti di `blaise/README.md`, da segnalare
  alla fine con gli altri. Nel sito: `ConZeri`.
- Altre differenze della libreria chiuse nel sito: il carrello nella sessione (`"3=1;17=2;"`)
  riletto senza `TStringList` (`CarrelloVoci`); `StrToIntDef` di Free Pascal accetta spazi
  davanti, `$1F`, `0x1f` e tronca oltre i 32 bit, quello di Blaise no (`/prodotto/%205` dava 301
  da una parte e 404 dall'altra): funzione `Numero` con le regole di Free Pascal; `TObjectList`
  di Blaise tiene puntatori, quindi `TList<T>`; `InterlockedExchange` → `TPspLock`.
- Traduzione: `blaise/tools/traduci.py` fa la parte ripetitiva (salvato nel repository su
  indicazione di un agente a fianco: serve per la 3b); il resto a mano, elencato in testa allo
  script. Prove sul compilatore prima di scrivere: costante vettore a `array of string`, `on E do`
  senza variabile, globali inizializzate, `/` fra interi, `Math`, funzioni annidate: tutto funziona.
- `examples/bottega/prova.sh` ha la variabile `PARTI` (predefinito: tutto, come prima; `PARTI=`
  solo negozio, accesso, ordini e limite ai tentativi): unica modifica fuori da `blaise/`.
- Verifiche: 79 verifiche della prova della bottega contro il programma Blaise, 178 contro i due
  programmi Free Pascal; `confronta.sh`: 114 richieste alla bottega con risposte uguali (tolta
  `sitemap.xml`, non ancora portata), la conferma per posta uguale, e 83 righe di regole del sito
  (prezzi, carrello, numeri, pagine: `tests/riferimento/bottega_regole.pas` e
  `blaise/examples/bottega/src/regole.pas`) uguali; `blaise/prova.sh`: 40 visitatori insieme fino
  all'ordine, a ognuno il suo, 40 codici diversi, 40 lettere. Memoria: oscilla di qualche
  centinaio di kB senza crescere (26 140 → 26 232 kB fra due punti uguali del ciclo, 42 000
  richieste dopo). 172 test Blaise, 105 Free Pascal. Il lavoro `blaise` della CI passa da 10 a 20
  minuti di tempo massimo, perché `prova.sh` ora compila e prova anche la bottega.

## 2026-12-09 — Blaise: controller, intercettori e viste (tappa 2 di 3)

- Traguardo raggiunto: `examples/scheletro` gira sul server Blaise con **viste e pagine non
  modificate**, e la sua `prova.sh` dà «TUTTO OK» contro il programma Blaise
  (`blaise/examples/scheletro`). `src/` non è stato toccato.
- Prima di scrivere, prove di poche righe sul compilatore (esiti in `blaise/README.md`, «Il
  dialetto»): puntatori a metodo, vettori aperti, riferimenti a classe con costruttore virtuale,
  valori predefiniti, `is`, `raise;` funzionano. Quindi, diversamente dal piano, controller e
  intercettori si registrano **per classe** come in Free Pascal (`AddController('/x', TClasse)`),
  senza passare dal generatore, e `InTransaction(Base, @Lavoro)`, `Bind(['a', 'b'])` restano uguali.
  Due limiti trovati: un riferimento a classe non può essere `nil` (motore e server si passano un
  `TPspControllerEntry`), e una proprietà ereditata da un'altra unità non si vede senza `Self.`
  (`TPspDao.Db` è una funzione: `Db()`).
- `pspbean.pas`: `TPspController` con tutti i membri della versione per Free Pascal,
  `TPspInterceptor`, il registro di indirizzi e intercettori, e l'elenco delle proprietà di ogni
  classe del sito (nome, tipo, se si scrive), ricavato dalle dichiarazioni che il generatore già
  scriveva: è ciò che usano `TPspForm.CopyTo`, `TPspDao.MapRow` e `PspJsonOf` al posto delle
  informazioni di tipo. Per questo i modelli derivano da `TPspBean` e passano dal generatore.
- `pspengine.pas`: gli indirizzi dei controller in una tabella loro (il codice d'avvio non li
  cancella, e non può ridefinirli), esecuzione intercettori → controller → `OnError` → intercettori
  al contrario → vista; viste per nome dalla cartella `--views` (con il suo `before.psp` e le sue
  inclusioni) o pagine della radice (`/x.psp`); il controller riceve il contesto della richiesta
  direttamente, niente variabili per thread.
- Nuove `pspform.pas`, `psptable.pas`, `pspdao.pas` (solo SQLite), `pspjson.pas` (un costruttore
  piccolo scritto qui, con le regole di escape di `fpjson`; i
  numeri reali escono `12.5`, non `1.25E+001` come da `fpjson`), `pspstdbeans.pas` (generata).
  `pspdb.pas`: `EPspDbError` e i metodi per tipo sull'istruzione principale (`ParamText`…).
- **Modulo e tabella uguali byte per byte**: `tests/riferimento/tabella_modulo.pas` è un programma
  Free Pascal che scrive ciò che `TPspTable` e `TPspForm` producono in cinque scenari;
  l'uscita è in archivio e i test Blaise la vogliono identica; `confronta.sh` ricompila il programma
  e controlla che il file sia ancora attuale.
- Trovato scrivendo i test: `FileName` del controller dava il nome del visitatore non ripulito
  (ora quello di `Request.SafeFileName`, come in Free Pascal).
- Verifiche: 172 test Blaise (12 nuovi: indirizzi, controller → vista, risposte senza vista, metodi
  e token, errori, intercettori, flash e sessione, strumenti, modulo e tabella, DAO e JSON, unità
  generata attuale); `confronta.sh` «TUTTO OK» con i due programmi `scheletro` sulle stesse viste
  (25 richieste: 403 senza token, 404 con la pagina delle viste, 405, HEAD); `prova.sh` «TUTTO OK»:
  200 visitatori insieme, a ognuno il suo appunto e il suo avviso; memoria da 20 336 a 20 344 kB in
  9 000 richieste a controller e viste; 105 test Free Pascal.
- **Da sapere per la tappa 3** (nota di un agente a fianco, giusta): su Blaise il codice Pascal di
  un sito si riscrive a mano, restano uguali solo viste e pagine. Per lo scheletro sono sei unità;
  per la bottega circa 28 controller, 10 DAO e 12 modelli in due copie da tenere allineate. Va
  deciso con l'utente prima di cominciare (`NEXT_SESSION.md`).

## 2026-12-09 — Blaise: oggetti del sito nelle pagine, con un generatore (tappa 1 di 3)

- Controller e viste su Blaise non si portano com'è: Blaise conserva solo nome e indirizzo dei
  metodi `published` (niente parametri, niente proprietà), quindi `pspbean` non può ricavare i membri
  dalla classe. Scelte dell'utente: **generatore** (classi normali, una riga per oggetto) e **a
  tappe** (oggetti; poi controller, viste, modulo, tabella, JSON; poi la bottega).
- `blaise/src/main/pascal/pspbeangen.pas` e il programma `blaise/tools/pspbeans.pas`: leggono le
  unità del sito, trovano le classi che derivano da `TPspBean` e dalla sezione `published` scrivono
  l'unità che le collega alle pagine. Gli errori (tipo non ammesso, `var`/`out`, overload, campo in
  `published`) escono compilando, con file, classe e membro.
- `pspbean.pas` per Blaise: `TPspBean` (sessione, `Application`, modulo, cookie, variabili del server,
  dati a parte da quelli della pagina), registro `PspBeans()`. Motore: oggetti per pagina, condivisi,
  restituiti da altri oggetti. Interprete: `nil`, confronto fra oggetti, un oggetto passato come
  argomento. `pspdmain.pas`: il corpo di `pspd` come procedura, per i programmi con oggetti propri.
- `blaise/examples/negozio`: l'esempio portato; **le pagine di `examples/negozio/www` non cambiano**.
- Differenza non prevista nel piano, segnalata da un agente a lato: un oggetto **condiviso** su Blaise
  non vede la pagina che lo chiama. Una variabile per thread funziona (provata), ma una fibra che
  attende sulla rete può riprendere su un altro thread e l'oggetto vedrebbe la sessione di un altro
  visitatore: lasciato il divieto, spiegato in `OGGETTI.md`. La bottega non ha oggetti condivisi.
- Inciampo: un'enumerazione con nomi `vtInteger`, `vtNone`… in Blaise è nascosta dalle costanti di
  sistema con lo stesso nome, senza errore (i confronti danno sempre vero). Rinominata.
- Verifiche: 160 test Blaise (9 nuovi; `testbeansgen.pas` in archivio dev'essere ciò che il
  generatore scrive oggi); `confronta.sh`: i due `negozio` su `tests/pagine-oggetti`, 13 richieste
  uguali (errore dell'oggetto con la stessa riga e colonna); `prova.sh`: 400 visitatori insieme, a
  ognuno il suo carrello; memoria ferma in 6 000 richieste (13 208 → 13 212 kB).

## 2026-12-09 — Blaise: i JPEG grandi si decodificano già ridotti (TurboJPEG)

- Segnalato da un agente a lato: con libgd il tetto dei JPEG era 24 milioni di punti, nella versione
  per Free Pascal 50; i telefoni recenti scattano a 48–50. Utente: **«fare come fa Free Pascal»**.
- Stessa regola di `src/pspimage.pas`: la riduzione più forte (1/8, 1/4, 1/2) che resta sopra le
  misure finali, e quella che serve perché in memoria non entrino più di 8 milioni di punti. Tetti
  ora uguali: 50 milioni di punti, 8 milioni per un JPEG progressivo.
- Libreria: **TurboJPEG** (`libturbojpeg.so.0`), non libjpeg. libjpeg su un file rotto chiama una
  funzione che deve uscire con `longjmp`, impossibile da Blaise (il programma cadrebbe), e la sua
  struttura cambia fra le versioni 62 e 8; TurboJPEG ha funzioni semplici che danno un codice
  d'errore. I punti arrivano nella forma di un BMP a 24 bit, che libgd apre (`ReducedJpeg`).
- Conseguenza: una terza libreria chiesta all'avvio (pacchetti `turbojpeg`, `libturbojpeg`); qui
  non era installata e non c'è root: provata scompattata in `~/.cache/psp/turbojpeg`.
- Quadricromia (CMYK): TurboJPEG non la converte; la apre libgd se l'immagine intera sta negli 8
  milioni di punti, altrimenti «falso» (la versione per Free Pascal la accetta sempre).
- Misure: foto da 49,9 milioni di punti ridotta in 0,7 s; picco del server con quattro insieme
  179 MB (Free Pascal 102 MB). Immagini nuove in `tests/immagini`: `grande.jpg`,
  `progressiva-grande.jpg`, `cmyk.jpg`. Blaise 151 test; confronto con 78 file ridotti, scarto
  massimo fra i punti 0,3% (decodificando ridotto come là, è sceso).

## 2026-12-09 — Blaise: riduzione delle immagini con libgd

- Utente: «Se possibile prendi librerie esistenti e adatta. Creare da zero è molto costoso». Scelta
  **libgd** (pacchetti `gd`, `libgd3`): una sola libreria legge JPEG, PNG, GIF e WebP dalla memoria,
  riduce e scrive JPEG e PNG, con funzioni C che prendono un puntatore (nessuna struttura da
  ricopiare). Scartate libjpeg + libpng + libwebp (tre collegamenti e la riduzione da scrivere) e
  ImageMagick (troppo grande).
- `blaise/src/main/pascal/pspgd.pas` (le dichiarazioni), `pspimage.pas` (`PspImageResize`), i quattro
  metodi in `pspengine.pas` (`Request.SaveImage`, `SaveImageCropped`, `Server.ResizeUpload`,
  `ResizeUploadCropped`) con gli stessi controlli e messaggi della versione per Free Pascal.
- Le misure finali e il taglio sono calcolati con le stesse righe di `src/pspimage.pas`; libgd fa
  solo decodifica, ricampionamento e scrittura. Orientamento EXIF applicato da noi, punto per punto.
- Differenze dalla versione per Free Pascal: i file ridotti **non sono uguali byte per byte**
  (misurato su 60 file: stesso tipo, misure e trasparenza, scarto medio fra i punti al massimo 0,4%);
  tetto di 24 milioni di punti per un JPEG (là 50: decodifica già ridotto); trasparenza a 7 bit.
- libgd apre anche un JPEG troncato, col fondo grigio: lo si rifiuta prima (`JpegIsWhole`: il segno di
  fine dopo l'inizio dei dati), come fa la versione per Free Pascal. I messaggi di libgd sull'uscita
  degli errori sono spenti (`gdSetErrorMethod`).
- Memoria: la funzione da sola non perde nulla (1 500 giri: ferma). Dal vivo sale finché ognuno dei
  24 thread ha fatto la sua prima riduzione, poi resta ferma (29 MB da 500 a 4 000 richieste).
- Verifiche: 150 test Blaise (7 nuovi: misure, taglio, verso, trasparenza, file tagliati in ogni
  punto, i quattro metodi); `confronta.sh` con `tests/pagine/immagini.psp` (14 richieste, 60 file
  confrontati con ImageMagick); `prova.sh` con 3 000 riduzioni, quattro alla volta. CI: `libgd-dev`
  nei due lavori.

## 2026-12-09 — Moduli con file: ordine d'invio, file vuoti, 400 per un corpo non intero

- Utente, sulle tre stranezze di fcl-web copiate in Blaise: **«correggi nei due server»**.
- **Ordine d'invio**: `Request.FileName(1)` è il primo file inviato, e di un campo ripetuto
  `Request.Form` dà il primo valore, come in un modulo normale. **File vuoto**: una parte con un
  nome di file e zero byte è un file caricato (anche quella di due soli byte, un a capo, che
  fcl-web scartava); un campo file lasciato vuoto (`filename=""`) resta un campo. **Corpo non
  intero** (senza `boundary`, senza la riga di chiusura, o con testo prima del confine): **400**,
  non più un modulo vuoto. Il confine è il valore di `boundary=`, anche seguito da altri parametri
  (fcl-web prende tutto ciò che segue il primo `=`).
- Free Pascal: fcl-web ha già letto il corpo, perciò lo si rilegge da `ARequest.Content`
  (`src/pspmultipart.pas`, la stessa unità della versione per Blaise) per avere ordine e parti;
  i file restano nei suoi file temporanei (i suoi `Files`, letti dall'ultimo, sono nell'ordine
  d'invio; si abbinano controllando nome e misura), e una parte che lì non c'è vive in memoria
  (`TPspRequest.AddUploadData`; `pspimage` ha le varianti che leggono dalla memoria).
- Verifiche: 105 test sui due interpreti (due nuovi), emporio, bottega (carica foto), scheletro,
  0 blocchi non rilasciati; Blaise 143 test, `prova.sh`, `confronta.sh` con i casi nuovi (file
  vuoto, file di un a capo, 400 anche su un file statico e su un indirizzo che manca) e le due
  cartelle ancora uguali byte per byte.

## 2026-12-09 — Blaise: file caricati, indirizzo del visitatore, registro, arresto ordinato

Piano approvato dall'utente («prima i file, poi le foto»; in più `REMOTE_ADDR` e `--trust-proxy`,
registro delle richieste, arresto ordinato). Quattro passi, un commit ciascuno.

- **`REMOTE_ADDR` e `--trust-proxy`**: l'indirizzo si prende con `getpeername` sulla connessione
  accettata; `PspClientAddress` portata da `src/` (ultimo valore di `X-Forwarded-For`, solo se
  `--trust-proxy`); con un proxy fidato che dichiara `https` il cookie di sessione è `Secure`, messo
  prima di `SameSite` come fa fcl-web.
- **Registro** (`--log=FILE`): stessa riga della versione per Free Pascal; l'errore di una pagina va
  lì e non più sull'uscita. `confronta.sh` confronta i due registri (137 righe uguali).
- **Arresto ordinato**: SIGTERM e SIGINT alzano una bandiera; il server smette di ascoltare, aspetta
  le richieste in corso (al più 10 secondi) ed esce con 0. Il controllo sta nella fibra che risveglia
  il ciclo di accettazione: `FiberAccept` senza connessioni non torna. Provato anche sotto `ab`.
- **File caricati**: `pspmultipart.pas` (il corpo `multipart/form-data`, dalla memoria: nessun file
  temporaneo), `pspupload.pas` (nomi ammessi, salvataggio con `O_CREAT|O_EXCL|O_NOFOLLOW` e permessi
  640, elenco, cancellazione), `pspimageinfo.pas` (tipo dalla firma, misure dall'intestazione con
  l'orientamento EXIF, per JPEG, PNG, GIF e WebP). Nel motore: tutti i membri `Request.File…`,
  `Request.SaveFile`, `Server.Upload…`, `Server.DeleteUpload`, `Response.SendFile`; `pspd --uploads`.
  `www/carica.psp` e `www/file.psp` funzionano. La riduzione delle immagini (`SaveImage`,
  `SaveImageCropped`, `ResizeUpload`, `ResizeUploadCropped`) resta «non c'è ancora»: piano a sé.
- **Che cosa fa fcl-web con un multipart**, misurato prima di scrivere (16 casi) e copiato tale e
  quale: le parti arrivano alla pagina **dall'ultima alla prima** (il file 1 è l'ultimo inviato; di un
  campo ripetuto `Request.Form` dà l'ultimo valore, mentre in un modulo normale dà il primo); un file
  di zero byte non è un file caricato; senza la riga di chiusura non si legge nulla, senza errore.
  **Da decidere con l'utente** se lasciarle o correggerle nei due server (l'ordine sta in un punto
  solo: `PspParseMultipart`, e in `src/pspweb.pas` dove si copiano `ARequest.Files`).
- **Difetto trovato dal confronto nella versione per Free Pascal, corretto**: l'elenco di
  `Server.UploadName` era ordinato con `TStringList.Sort`, cioè secondo la lingua del sistema
  (`Zeta.TXT` ultimo in italiano, primo con `LANG=C`): lo stesso sito dava elenchi diversi su due
  macchine. Ora per byte (`CompareUploadNames`), con il suo test.
- **Tre difetti di Blaise 0.16.2 trovati e aggirati** (programmi in `~/.cache/psp/perdita`):
  `@Testo[i]` su un parametro `const` che ha un altro proprietario rilascia il testo una volta di
  troppo (`indirizzo.pas`: memoria rovinata, il test cadeva in `_StringRelease`) → `Pointer(Testo)`;
  `case Funzione(...) of` su un testo non rilascia il valore (`misura2.pas`, 39 byte a giro) → prima
  in una variabile; `ListDirectory` perde circa 110 byte per file a ogni chiamata → `opendir` e
  `readdir` di libc. Trovati i primi due perché il server perdeva 300 byte a caricamento.
- Errore mio da non ripetere: una misura di memoria fatta su `comando && server &` guarda la shell
  (il `$!` è della lista, non del server) e dice «0 kB»; il server va avviato su una riga sua.
- Verifiche: Blaise 143 test; `confronta.sh` con 44 richieste con file in più (immagini, nomi ostili,
  doppioni, file vuoto, corpi fatti a mano) e le due cartelle uguali byte per byte, permessi compresi
  (18 file); `prova.sh` con caricamento dal vivo, rifiuto senza token, registro, SIGTERM durante una
  pagina lenta, memoria ferma dopo 2 000 caricamenti da 200 kB. Free Pascal: 103 test sui due
  interpreti, emporio, bottega, scheletro, 0 blocchi non rilasciati.

## 2026-12-09 — Date a zero rifiutate nei due server; `StrToInt` resta com'è

- Utente, sulle due decisioni lasciate aperte: **«1. sono d'accordo. 2. d'accordo.»**
- **`ParseDateTime` e `IsDate` rifiutano anno, mese o giorno a zero** (`2026-00-10`, `2026-12-00`,
  `0000-01-01`): prima `ScanDateTime` restituiva la sola ora, cioè il 30 dicembre 1899, e `IsDate`
  diceva «sì». In `src/pspengine.pas` (`ScriptParseDateTime`: se il formato chiede anno, mese e giorno
  e il risultato non ha una data è un errore; il 30 dicembre 1899 scritto per intero resta leggibile)
  e in `blaise/…/pspformat.pas`. Un formato di sola ora (`hh:nn`, `hh:mm`) funziona come prima.
- **Corretto subito dopo**: la prima stesura rifiutava anche i formati parziali (`yyyy-mm`, `mm-yy`,
  come la scadenza di una carta), cosa non decisa dall'utente e segnalata da una nota: tornano
  com'erano (il testo deve corrispondere al formato, la data non si conta, e `IsDate` non controlla
  che il mese esista). Se servirà un controllo vero dei formati parziali è una scelta a parte. Diciotto casi nuovi in `tests/pagine/utilita.psp`, uguali sui due server.
- **`StrToInt`**: Pascal Script resta com'è (−1 senza errore), Blaise dà errore; l'avviso è nel manuale.
- Controlli, perché è cambiato `src/`: 103 test sui due interpreti, emporio e bottega su tutti e due,
  scheletro, 0 blocchi non rilasciati; Blaise 125 test, `prova.sh`, `confronta.sh`.

## 2026-12-09 — L'emporio gira sul server Blaise

- Utente: **«ok andiamo avanti. Che cosa proponi ora?»**, poi il piano approvato: invece di portare le
  funzioni mancanti come elenco, un traguardo che le contiene: `PSPD=blaise/target/pspd
  examples/emporio/prova.sh` deve finire con «TUTTO OK». Quattro passi, un commit ciascuno.
- **Funzioni di utilità** (`psputil.pas`, `pspformat.pas`): `FormatNumber`, `FormatMoney`, `FormatFloat`,
  `UrlSlug`, `IsEmail`, `IsDigits`, `OnlyChars`, `RandomNumber`, `ParseDateTime`, `IsDate`; `Delete` e
  `Insert` nell'interprete. Prima, tre pagine di casi dubbi chieste al server per Free Pascal (ora in
  `tests/pagine`: `utilita.psp`, `numeri-formati.psp`, `divisione.psp`, oltre 280 casi).
- **I numeri reali scritti come li scrive Free Pascal** (`pspnumber.pas`). `FloatToStr` del server Blaise
  usava le 15 cifre più vicine: su un campione di 300 000 numeri generato da Free Pascal sbagliava lo
  0,67% dei casi, e tutti i numeri sotto 0,0001 (`0.00005` usciva `5E-5`). Le regole, lette nei sorgenti
  (`flt_core.inc`, `sysstr.inc`, `fmtflt.inc`) e controllate con un modello: Free Pascal prende le cifre
  esatte del numero, le porta a 17 arrotondando al pari, poi taglia dove serve con «metà in su» e una
  correzione per le code di 9 (per questo `FormatNumber(1.005, 2)` dà `1,01` benché il numero sia
  1.00499…; e `1e25` con zero decimali dà `10000000000000001000000000`). `FormatFloat` passa da 21
  cifre a 17 e poi arrotonda una seconda volta. La nuova unità calcola le cifre esatte con interi
  grandi e applica gli stessi passi: uguale a Free Pascal su tutti i 300 000 numeri (3 000, metà dei
  quali scelti fra i casi dove l'arrotondamento più vicino darebbe un altro testo, sono un test:
  `blaise/src/test/resources/numeri.txt`).
- **Tre differenze dell'interprete trovate dal confronto e tolte**: `/` fra due interi ora è la
  divisione intera anche in Blaise (`7 / 2` = 3: così dice il manuale, e una pagina che ci conta dava
  un altro risultato); i letterali reali si leggono senza doppio arrotondamento (`1e25`,
  `9007199254740993.0`); `PATH_INFO` è il percorso com'è arrivato, con i suoi `%XX`.
- **`ParseDateTime` è `ScanDateTime` di Free Pascal**, portato passo per passo, stranezze comprese
  (decisione presa poi: voce sopra): nel formato `/` vuole il separatore delle date, che sul server è il
  trattino, quindi `dd/mm/yyyy` rifiuta `09/12/2026` (serve `'dd"/"mm"/"yyyy'`, già nel manuale); ciò che
  segue la fine del formato si ignora; **un mese o un giorno a zero non è un errore**: la data letta è
  il 30 dicembre 1899 e `IsDate` dice «sì».
- **`global.psp`, `Server.Route`, `--public-url`**: il server Blaise esegue `global.psp` prima di
  accettare richieste e non parte se fallisce; indirizzi con parametri con le stesse regole e gli
  stessi messaggi. Confronto su una seconda radice (`tests/pagine-avvio`): 24 indirizzi (segmenti
  codificati, `%2F`, parametro che vince sul `?`, modelli che non corrispondono) e sette avvii che
  devono fallire su tutti e due i server.
- **Posta su cartella** (`pspmail.pas`): `--mail=dir:…`, `--mail-from`, `Server.SendMail`,
  `Server.MailEnabled`; `smtp://` rifiutato all'avvio. I messaggi consegnati dai due server per la
  stessa pagina sono uguali, tolte data e identificativo.
- **Il traguardo**: l'acquisto di prova dell'emporio, 57 verifiche, è passato sul server Blaise alla
  prima esecuzione, senza toccare le sue pagine; ora è dentro `blaise/prova.sh`. Poi 88 richieste
  all'emporio (tutte le 43 schede, categorie, carrello, un ordine intero, sitemap, robots, 404) fatte
  ai due server con basi nuove: **nessuna differenza**, messaggio di conferma compreso.
- Carico sull'emporio (`ab`, 20 connessioni, 10 000 richieste per pagina): Blaise 4 800 richieste al
  secondo sulla home (Free Pascal 4 000–4 400), 5 700–6 300 su categoria, scheda, sitemap, carrello
  (Free Pascal 5 900–8 000); nessuna risposta sbagliata. Memoria del server Blaise su 200 000 richieste
  alternate: sale e scende di una trentina di byte a richiesta, senza crescere.
- **Trovato e non corretto: in Pascal Script `StrToInt` non dà mai errore.** `StrToInt('abc')`,
  `StrToInt('')`, `StrToInt(' 42 ')` valgono −1, e un numero troppo grande esce troncato
  (`99999999999` → 1215752191): l'interprete usa una sua funzione, non quella di Free Pascal. Una
  pagina che conta sull'eccezione per rifiutare un campo non la riceve mai. Nella versione Blaise è
  un errore, come ci si aspetta. Scritto in `pascalscript.md` e nel manuale; da decidere se
  correggerlo (sotto). `StrToFloat` invece dà errore in tutti e due.
- Altre differenze note, lasciate: un `%XX` sbagliato o un `%00` nel percorso dà 404 da Free Pascal e
  400 dallo strato HTTP di Blaise; `FormatNumber(1.5e300, 1, …)` dà `1,5E+300` da Free Pascal (oltre
  una certa grandezza cambia forma) e tutte le cifre da Blaise.
- 125 test in Blaise; `confronta.sh`: 76 richieste singole, quattro scambi, i messaggi di posta, sette
  avvii che devono fallire. `src/` non è stato toccato.

## 2026-12-09 — Blaise: SQLite e l'oggetto `DB`; due difetti trovati nella versione per Free Pascal

- Utente: **«ottimo procedi»**, poi il piano approvato: le pagine che usano `DB` e `TPspQuery` su SQLite
  danno sul server Blaise lo stesso risultato della versione per Free Pascal.
- **`pspsqlite.pas`**: le funzioni di `libsqlite3` dichiarate una per una, due classi sopra (connessione,
  istruzione). **`pspdb.pas`**: registro delle basi, sessione dei dati della pagina, istruzioni; stessi
  messaggi di `src/pspdb.pas`. Nel motore `DB` vero al posto del segnaposto e `TPspQuery` (le variabili
  che tengono un oggetto dell'ospite c'erano già nell'interprete: il passo 2 del piano non è servito).
  `pspd --db=NOME=FILE` con i controlli di `pspserve.pas`.
- **Prima di scrivere, misurato che cosa fa SQLdb** (pagina di 67 casi chiesta al server per Free
  Pascal): il tipo di una colonna è quello dichiarato, non quello del valore. `Field` di un booleano dà
  `True`, di un `timestamp` `9-12-26 08:30:00`, di una colonna `numeric` che contiene 1.75 dà `1`;
  `FieldInt` di un `integer` con 5000000000 dà 705032704, di un reale arrotonda al pari (2.5 → 2), di
  un testo è un errore; `FieldFloat` di un booleano è un errore; dopo l'ultima riga `Field` tiene i
  valori dell'ultima. Tutto copiato: la stessa pagina (`tests/pagine/dati.psp`) dà lo stesso testo.
- **Il confronto ha trovato due difetti nella versione per Free Pascal**, non in quella nuova (corretti
  in `src/pspdb.pas`, fuori dal piano che diceva di non toccare `src/`, perché il confronto li chiedeva):
  - **le chiavi esterne di SQLite erano spente** benché il codice le accendesse e questa cronologia
    lo dicesse: `ExecuteDirect` di SQLdb apre una transazione e dentro una transazione SQLite ignora
    `PRAGMA foreign_keys` senza errore. Ora si chiude la transazione e si chiama `sqlite3_exec`. Un sito
    con righe orfane già scritte non se ne accorge (SQLite non ricontrolla); una scrittura nuova che
    viola una chiave ora è rifiutata. Emporio, bottega e scheletro non dichiarano chiavi esterne.
  - **`DB.Rollback` con una select ancora aperta confermava** invece di annullare: la transazione
    smetteva d'essere «della pagina» prima di chiudere le istruzioni, e la chiusura di una select
    conferma le transazioni che non lo sono. Invertito l'ordine (anche in `Commit`). Valeva per tutti e
    tre i motori; test nuovi in `DbTransactions` e `DbServers`.
- **La libreria** (nota di un agente a lato): Blaise cerca le librerie solo in `/usr/local/lib`, `/lib`,
  `/usr/lib`; non trovandola (Fedora: `/usr/lib64`) scriveva nel programma `libsqlite3.so`, che esiste
  solo col pacchetto di sviluppo. `build.sh` esporta `LIBRARY_PATH` e fallisce se il nome resta senza
  versione; la CI installa `libsqlite3-dev` anche nel lavoro `blaise`.
- `www/messaggi.psp` ora gira su Blaise: mancava `Utf8Length`, aggiunta con `Utf8Copy`. `prova.sh`:
  messaggio inviato col token e riletto, rifiuto senza token, 300 inserimenti insieme nessuno perso,
  memoria su 60 000 richieste anche con la pagina dei dati.
- Un falso «uguali» lungo la strada: un server Free Pascal rimasto acceso sulla porta rispondeva al
  posto di quello Blaise, che non era partito. Rifatto su una porta libera controllando il file creato.
- Misure (20 connessioni, `ab`): letture con istruzione annidata 1 500/s, 0 byte a richiesta dopo il
  primo giro; scritture 60/s con un decimo di «database is locked» sotto 20 scrittori, identiche sui
  due server (SQLite senza WAL, un `fsync` a inserimento). Raffiche (`~/.cache/psp/blocco-dati.sh`: 80 fra
  letture, scritture e pagine che falliscono a metà transazione): nessuna caduta, nessun blocco, 6 file
  aperti alla fine, memoria da 6 a 14 MB, lo stesso livello delle raffiche senza dati.
- Test: Blaise 118 (erano 95), Free Pascal 103 con i casi nuovi dentro quelli esistenti; confronto 49
  richieste singole e quattro scambi.

## 2026-12-09 — Blaise: sessioni, token dei moduli, `Application`; caccia ai difetti sotto carico

- Utente: **«procedi»** sul piano (sessioni, token, `Flash`, `Application` con lo stesso risultato della
  versione per Free Pascal). Poi, davanti a cadute e blocchi: **«Per fiber siamo sicuri di fare tutto
  giusto? Hai guardato l'esempio blaise-microservice-demo?»**. Non l'avevo guardato.
- **`pspsession.pas`**: sessioni in memoria (20 minuti, 10 000, 64 KB l'una), token dei moduli, token per
  chi non ha sessione (cookie `PSPCSRF`), `Application` (1 MB, `Lock`/`Unlock`). Stessi limiti, messaggi
  e cookie della versione per Free Pascal.
- **Valori «variante»** nell'interprete: prima misurato Pascal Script su 106 casi, poi copiato; restano
  quattro differenze, scritte nel README di `blaise/`.
- **`confronta.sh`**: scambi di più richieste con un barattolo di cookie per server (sessione 18
  richieste, token 11, flash 4, `Application` 3). Due pagine di confronto sbagliate su tutti e due i
  server erano passate per «uguali»: ora si legge che cosa è stato confrontato (`MOSTRA=1`).
- **Scostamenti dal piano**: token del cookie con HMAC-SHA256 troncato a 40 cifre (la libreria ha
  quello; il piano diceva HMAC-SHA1); niente `--session-timeout` (la versione per Free Pascal non
  l'ha); `--max-body` rinominata `--max-request` come là; aggiunta `--threads`.
- **Confronto con l'esempio dell'autore**: usa `THttpFiberServer`, `SpawnFiber`, `RunSchedulerMC(0)` e
  `TTaskGroup` per le fibre figlie. Noi avevamo una fibra figlia per pagina attesa con
  `TFiberWaitGroup` e i depositi sotto `TFiberMutex`: uso lecito secondo i commenti della libreria, ma
  sotto carico una caduta (dentro `TPspPairs.Item`, richiesta già rilasciata) e un blocco (tutti i
  thread addormentati, 4 connessioni in coda, descrittore d'ascolto registrato in epoll). Causa nella
  libreria non isolata. Rimedio: la pagina gira nella fibra della connessione (stack di 4 MB), blocchi
  con un mutex del sistema (`psplock.pas`), una fibra che risveglia l'accettazione ogni 20 ms.
- **Memoria**: la misura «4,3 MB fermi» della voce precedente era falsa (guardava il processo
  sbagliato: `pgrep` prendeva la shell). In realtà cresceva, anche nella versione già pubblicata.
  Tre cause, tutte di Blaise, trovate dividendo il problema (file di misure diverse: perso un blocco
  grande come il file; pagine di una riga: perso solo con un numero reale):
  1. `ReadFile` del compilatore non rilascia il testo (anche `DoubleToStr`, `ParamStr`,
     `GetCurrentDir`, `GetEnvironmentVariable`; provate 23 funzioni) → `PspReadFile`, `Format('%.15g')`;
  2. circa 170 byte per fibra creata → fibre delle connessioni riusate;
  3. ipotesi sbagliata lungo la strada: le code dell'allocatore fra thread (svuotarle non cambiava
     nulla; con un thread solo perdeva lo stesso).
  Dopo: meno di 2 byte a richiesta su 100 000, in ogni caso provato.
- **Programmi di riproduzione** (in `~/.cache/psp/perdita`, da allegare alla segnalazione): `interne.pas`
  (le funzioni del compilatore, picco di memoria dopo 300 000 chiamate), `fibre.pas` (600 000 fibre
  vuote: 100 MB). Un mio primo programma di misura dava sempre 0 perché leggeva `/proc/self/status`
  con `ReadFile`, che per quei file restituisce vuoto: misurare da fuori (`/usr/bin/time -f %M`).
- **Carico**: sei più quattro giri di 150 raffiche miste (file, pagine, sessioni), più 420 000 richieste
  sullo scenario che si era bloccato: nessuna caduta, nessun blocco. 95 test.

## 2026-12-09 — Blaise: lo strato HTTP nostro, moduli e cookie

- Utente: i difetti della libreria di Blaise si segnalano **alla fine**, non ora.
- **`psphttp.pas`** al posto di `THttpFiberServer`: richiesta letta intera con i suoi limiti, corpo con
  `Content-Length`, risposta in un solo invio, chiusura giusta per HTTP/1.0. Severo dove due server
  potrebbero leggere due richieste diverse (due lunghezze, `Transfer-Encoding`, spazi nei nomi).
- **Caduta sotto carico** (segnalata anche dall'agente che osserva): errore di segmentazione dentro
  `async.io.DeadlineHelper` della libreria. Prima ipotesi, i nostri tempi massimi di lettura: tolti, cadeva
  ancora. Causa completa: anche `TTcpServer.Serve` accetta con una scadenza di 50 ms. Scritto un ciclo
  di accettazione nostro (`TPspHttpListener`, `FiberAccept` senza scadenza): 1 200 000 richieste in tre
  modi di connessione, nessuna caduta. Prezzo: nessun tempo massimo sulle connessioni ferme (ci pensa il proxy).
- **Effetti**: spariti la crescita di memoria per connessione (4,3 MB fermi) e i 40 ms sulle connessioni
  persistenti; file statico da 487 a 95 000 richieste al secondo con `ab -k`.
- **Motore**: `Request.Form`, `FormCount`, `FormItem`, `Cookies`, `QUERY_STRING`, `Response.SetCookie`,
  `Response.Cookies[…] :=`, `Response.Expires`; valori ripetuti nella query (`QueryCount`, `QueryItem`).
- **Come la versione per Free Pascal**: una pagina riceve ogni metodo, un file solo GET e HEAD (405).
- **`confronta.sh`** da 23 a 34 richieste (POST, cookie, metodi). Le prime pagine nuove erano sbagliate
  e davano 500 su tutti e due i server: il confronto le dava per buone. Ora un 500 non voluto è un fallimento.
- **`protocollo.py`**, chiamato da `prova.sh`: richieste malformate, in pezzi, in fila, a mano su una
  connessione. 78 test.

## 2026-12-09 — Blaise: l'interprete delle pagine

- Scelta dell'utente fra viste compilate e interprete: **«Procedi scrivendo l'interprete»**.
- **`pspscript.pas`**: lessico, grammatica a discesa ricorsiva, albero eseguito per visita. Variabili
  risolte a caselle quando si legge; `Exit`/`Break`/`Continue` con un segnale, senza eccezioni; l'albero
  non cambia eseguendo, quindi sta in cache e serve più richieste insieme (il conteggio dei riferimenti
  di Blaise è atomico: verificato nella sua documentazione). Ha compilato al primo tentativo.
- **Scostamenti dal piano**: i record e la sezione `type` erano rimandati, ma la home del sito d'esempio
  li usa: fatti subito. `and`/`or` valutano tutti e due gli operandi, come Pascal Script (che di suo non
  fa corto circuito), non come diceva il piano. La posizione di un errore d'esecuzione è l'inizio
  dell'istruzione, perché così la dà Pascal Script.
- **Differenza voluta**: `/` fra interi dà un reale. Pascal Script fa la divisione intera (già scritto
  nel manuale, col consiglio di usare un operando reale): non si è copiato il difetto.
- **`pspengine.pas`**: inclusioni dentro la radice, `before.psp`, cache per data e misura di ogni file
  coinvolto, `Request`/`Response`/`Server` in parte; ciò che manca dà un errore che lo dice.
  **`pspformat.pas`**: `Now`, `Date`, `FormatDateTime` (la `404.psp` del sito d'esempio li usa).
- **Stack**: le fibre del server hanno 64 KB; ogni pagina gira in una fibra sua da 4 MB. Provato dal
  vivo con pagine che superano ogni limite (5000 chiamate, 5000 parentesi, catena di 5000 somme): errore
  di limite, il server resta in piedi.
- **`confronta.sh`**: 23 indirizzi chiesti ai due server, stesso stato e stesso corpo byte per byte. Ha
  trovato da solo le differenze vere: `Inc(X, N)` che Pascal Script rifiuta, `IntToStr(Abs(-9))` che in
  Pascal Script dà una stringa vuota, la divisione fra interi, `am/pm` che segue le maiuscole del formato.
- **Misure**: `www/index.psp` circa 20 000 richieste al secondo con una connessione per richiesta (Free
  Pascal sulla stessa pagina: 18 400). 68 test.
- **Difetti trovati nel server HTTP di Blaise** (anche con un programma minimo): memoria che cresce a ogni
  connessione chiusa (300–800 byte), 40 ms sulle connessioni persistenti (due invii per risposta),
  `keep-alive` risposto a HTTP/1.0. Dettagli in `blaise/README.md`.

## 2026-12-09 — comincia la versione per Blaise (`blaise/`)

- Deciso dall'utente: due versioni, una per Free Pascal e una per Blaise, anche se costa il doppio.
- **Blaise v0.16.2 compilato dai sorgenti** seguendo il suo README (il programma della release compila
  il compilatore: 16 secondi, senza C né `make`). `master` era 58 commit oltre la release e chiede il
  «rolling bootstrap»: si è scelta la release, fissata in `blaise/toolchain.version`.
- **Progetto PasBuild** in `blaise/`: `project.xml`, `src/main/pascal`, `src/test/pascal`; `pasbuild test`
  con `blaise.testing`. `toolchain.sh` prepara Blaise e PasBuild da zero (provato in una cartella vuota),
  `build.sh` compila e prova, `prova.sh` controlla il server dal vivo. In CI un lavoro a parte.
- **Portate quattro unità** che non dipendono da Pascal Script, fcl-web o SQLdb: traduttore delle pagine,
  percorsi, parole d'ordine e token, limite ai tentativi; 31 test, in gran parte gli stessi casi dei test
  per Free Pascal. Il traduttore e i percorsi hanno compilato e passato i test al primo tentativo.
  PBKDF2 usa uno SHA-1 scritto lì (lo stato si copia: due blocchi per giro) e le impronte sono le stesse
  della versione per Free Pascal. `realpath` è scritto lì: Blaise non passa dalla libc.
- **Il server**: `pspd` sul server HTTP a fibre della libreria serve i file statici con le regole di
  `psppaths`; una pagina è tradotta ma non eseguita (501).
- **Ciò che non è un adattamento**: eseguire le pagine (Pascal Script non c'è: viste compilate oppure un
  interprete nuovo, da decidere), i moduli (il server della libreria non legge il corpo delle richieste),
  i dati (nessuna libreria: serve un collegamento a `libsqlite3`), `pspbean` (RTTI di Free Pascal),
  immagini. Elenco e differenze di dialetto in `blaise/README.md`.

## 2026-12-09 — scheletro di progetto, prova di PasBuild, verifiche rimaste

- **Verifiche rimaste**: recupero della parola provato dall'inizio alla fine contro un server SMTP vero
  in locale (aiosmtpd in `~/.cache/psp/smtp`): busta, intestazioni e corpo giusti, collegamento usato.
  Istantanee di `/admin/entra`, `/admin/recupera`, `/admin/reimposta/…`, profilo, registro, utente, categorie.
- **`examples/scheletro/`**: il punto di partenza per un sito nuovo (un quaderno di appunti: model, DAO, due
  controller, tre viste, `global.psp`), con `build.sh` proprio (`PSP_SRC` se copiato fuori dal repository),
  `avvia.sh`, `prova.sh` (9 controlli) e README. Non sta nel `build.sh` del motore: le sue unità hanno gli
  stessi nomi di quelle della bottega (`HomeController`, `BaseController`) e nella stessa cartella di build
  si scontrerebbero. In CI ha il suo passo.
- **PasBuild 1.11.1** (programma pronto dalle release; oggi è scritto in Blaise ma compila anche con FPC):
  una copia della bottega in `~/.cache/psp/pasbuild/bottega-pasbuild` con la disposizione di Maven
  (`src/main/pascal/` con `models/`, `dao/`, `controllers/`; `views/` e `www/` accanto) e un `project.xml`
  di venti righe. `pasbuild compile` riesce al primo tentativo, senza correzioni; il programma passa i 178
  controlli di `prova.sh`. Le sottocartelle di `src/main/pascal` diventano `-Fu` da sole. Limiti della
  prova: motore e Pascal Script dati come `-Fu` con percorsi assoluti in `<compilerOptions>`, non come
  dipendenze di PasBuild; `pasbuild test` non provato; ottimizzazione predefinita `-O1`. Nel repository non
  è entrato nulla: il `build.sh` resta com'è.

## 2026-12-08 — bottega: recupero della parola per posta

- Motore: `Server.RandomToken` (32 byte da `/dev/urandom`, 64 cifre esadecimali) e `Server.TokenHash`;
  gli stessi metodi nei controller. L'impronta è SHA-256, come nel piano. Una prima versione, pubblicata
  per pochi minuti, usava SHA-1 perché FPC 3.2.2 non ha un'unità SHA-256: per un token casuale bastava, ma
  la funzione è pubblica e qualcuno potrebbe usarla per altro. Ora `PspSha256Hex` è scritta in
  `psppassword.pas` e provata sui vettori di FIPS 180-4 (anche un milione di «a»).
- Bottega: `utenti.email` (unica, facoltativa) e `utenti.versione`; tabella `recuperi` con la sola impronta.
  `/admin/recupera` dà la stessa risposta che l'utente esista o no (da lì non si impara chi è registrato);
  limite di 5 richieste per indirizzo e 3 per nome ogni quarto d'ora. `/admin/reimposta/{token}`: 30 minuti,
  una volta; la pagina manda `Referrer-Policy: no-referrer` perché ha un segreto nell'indirizzo.
- La sessione porta la versione dell'utente: ogni cambio di parola chiude le altre sessioni (prima un cambio
  fatto da un amministratore lasciava dentro chi era già entrato). Chi è dentro al momento
  dell'aggiornamento deve rientrare una volta.
- Senza posta o senza `--public-url` il collegamento non compare e la pagina dice di chiedere a un amministratore.
- Verifiche: `prova.sh` della bottega a 178 controlli (22 nuovi), il test `ControllerAdditions` esteso.

## 2026-12-08 — bottega: registro delle azioni

- Con più utenti e ruoli mancava il modo di sapere chi ha cambiato un prezzo o tolto un prodotto. Tabella
  `registro`, una riga per azione riuscita, scritta dal controller che la compie (`Registra`); gli accessi
  falliti col nome tentato, il ripristino dall'ambiente dalla guardia.
- Gli accessi fermati dal limite ai tentativi non si scrivono: sarebbero righe a volontà per chi attacca. I
  falliti sono già limitati a cinque ogni cinque minuti per indirizzo; in ogni caso si tengono ventimila righe.
- Il filtro per gruppo accetta solo i gruppi noti; quello per utente è un parametro dell'istruzione.
- Verifiche: `prova.sh` della bottega a 156 controlli (8 nuovi).

## 2026-12-08 — bottega: catalogo completo dall'amministrazione

- Prima da `/admin` un prodotto si poteva solo modificare. Ora si crea (nasce fuori vendita), cambia
  categoria, peso e colore, e si toglie dalla vendita. Non si cancella mai: gli ordini fatti lo nominano, e
  un `delete` avrebbe lasciato righe orfane o costretto a un «cancellato» finto. Tutte le letture pubbliche
  del DAO filtrano `in_vendita`; un prodotto tolto sparisce anche dai carrelli aperti.
- Categorie dall'amministrazione; il loro slug non può essere `admin`, `carrello` e simili, perché
  `/{cat}/{slug}` è l'ultimo modello e un prodotto finirebbe sotto un indirizzo già del sito.
- Cambiando categoria (o slug della categoria) l'indirizzo ufficiale cambia: quello di prima rimanda con un
  301 cercando il prodotto dal solo slug. La pagina `/categoria/vecchio-slug` invece dà 404.
- Foto: fino a otto per prodotto, tabella `foto`. Il nome del file porta il numero della foto, non del
  prodotto né la posizione: riordinare è scambiare due numeri nella base, senza toccare file.
- Le foto col nome vecchio si convertono alla prima apertura di `/admin/prodotti` dopo l'avvio (una volta
  per processo, due secondi per volta), tenendo l'originale dov'è.
- Inciampo: `update … set indirizzo = :c || '/' || slug` è stato rifiutato dal motore («l'istruzione
  contiene un apice»): la regola vale anche per i testi fissi, e la barra è diventata parte del parametro.
- Non fatto: offerte e caratteristiche dall'amministrazione.
- Verifiche: 103 test sui due interpreti, `prova.sh` della bottega da 124 a 148 controlli, heaptrc 0,
  istantanee di prodotto e categorie.

## 2026-12-08 — indirizzo pubblico, sitemap, indirizzi ufficiali assoluti

- Primo di quattro passi scelti dall'utente (poi: catalogo completo, registro delle azioni, recupero della
  parola via posta). Serve anche all'ultimo: un collegamento in una lettera deve essere assoluto.
- `--public-url` e `Server.PublicUrl` (`PublicUrl` nei controller). Il server non ricava il proprio nome
  da `Host`, che è scritto dal visitatore: lo dice chi lo avvia, e si accettano solo schema, host e porta.
- Emporio e bottega: `/sitemap.xml` (404 senza indirizzo pubblico), `/robots.txt`, `rel="canonical"`
  assoluto, ora anche su home e categorie.
- Inciampo: nell'emporio `before.psp` lascia un a capo prima di ogni pagina, e una dichiarazione XML deve
  essere il primo byte: `Response.Clear` in testa a `sitemap.psp`.
- I prodotti di prova sono 43, non 40 come credevo scrivendo i controlli.

## 2026-12-08 — foto: ritaglio e misure rifatte dagli originali

- L'originale si teneva ma non serviva a nulla: `SaveImage` riduceva solo un file appena caricato. Ora
  `Server.ResizeUpload` e `ResizeUploadCropped` partono da un file già salvato; `UploadKind`,
  `UploadImageWidth`, `UploadImageHeight` lo descrivono. `SaveImageCropped` ritaglia al centro alla
  proporzione chiesta (mai ingrandendo: un originale piccolo resta alla sua grandezza, alla stessa
  proporzione). Il ritaglio avviene dopo riduzione e orientamento, sull'immagine già piccola.
- Nel motore la scrittura di un'immagine è una sola funzione (`WriteImage`), usata da tutte e quattro.
- Bottega: miniatura e media ora sono quadrate davvero (prima le ritagliava il CSS, su file più pesanti
  del necessario); caricare una foto e rifarla passano dallo stesso `RifaiFoto`. «Rifai tutte» lavora due
  secondi per richiesta e propone di continuare: una richiesta ha un tempo massimo.
- Verifiche: 103 test sui due interpreti (`Images` esteso: i quadrati colorati dicono se il taglio è al
  centro), `prova.sh` di emporio e bottega (4 controlli nuovi), heaptrc 0.

## 2026-12-08 — bottega: utenti e ruoli

- Prima c'era un solo amministratore, definito nell'ambiente. Ora gli utenti stanno nella base (`utenti`),
  con tre ruoli fissi: amministratore, catalogo (prodotti e foto), ordini. Tutto nella bottega: al motore
  non è servito nulla di nuovo.
- Il primo amministratore nasce dall'ambiente quando la tabella è vuota (lo crea la guardia alla prima
  richiesta sotto `/admin`: `global.psp` non vede l'ambiente, e così deve restare).
- Il ruolo non lo controlla la guardia ma `TAdminController.Handle`: un intercettore che risponde di no
  chiude la richiesta e non può mostrare una vista, e per il 403 serviva una pagina con la testata. La
  guardia decide comunque il permesso dall'indirizzo (una zona non nominata è solo dell'amministratore);
  il controller si limita a rispettarlo.
- L'utente si rilegge a ogni richiesta: disattivazione e cambio di ruolo valgono subito. Non vale subito
  il cambio di parola fatto da un amministratore: chi è già dentro ci resta fino all'uscita.
- Inciampo: una variabile `Ruoli` accanto alla costante `RUOLI` («Type mismatch»: il Pascal non distingue
  le maiuscole).
- La regola «deve restare un amministratore attivo» c'è ma oggi non può scattare: nessuno può declassare
  se stesso, quindi chi modifica è sempre un altro amministratore attivo. Resta come difesa.
- Verifiche: 103 test sui due interpreti, `prova.sh` di emporio e bottega (18 controlli nuovi), heaptrc 0,
  istantanee di elenco, modifica e profilo.
- Aggiunto dopo, su segnalazione: con gli utenti nella base una parola dimenticata dall'unico
  amministratore non si recuperava più. `BOTTEGA_ADMIN_RESET=1` all'avvio lo ripristina dall'ambiente, una
  volta per processo; provato in `prova.sh` riavviando il server sulla stessa base.

## 2026-12-08 — foto caricate: tipo vero, miniature, misure ridotte

- Chiesto dall'utente: la bottega deve creare miniature e immagini ridotte per il negozio (il mio piano si
  fermava al controllo del tipo e a un tetto di 4000 × 4000, inutilizzabile in una pagina).
- `src/pspimage.pas`: `PspFileKind` (firma), `PspImageSize` (intestazione), `PspImageResize` (decodifica,
  riduzione a media pesata sull'area, orientamento EXIF, riscrittura JPEG o PNG). Alle pagine
  `Request.FileKind`, `FileImageWidth`, `FileImageHeight`, `SaveImage`; ai controller gli stessi.
- **WebP**: l'utente ha segnalato che FPC 3.3.1 lo legge. Tre strade valutate (restare su 3.2 senza WebP,
  passare a 3.3.1, copiare le unità); scelta dell'utente: provare la copia, poi restare su 3.2. I due
  decodificatori (`fpwebpvp8`, `fpwebpvp8l`, `webpcomn`) compilano con la 3.2.3 senza modifiche; l'involucro
  `fpreadwebp` no (chiede unità nuove), e il contenitore lo legge `pspimage`. Copia in `src/fpc-webp/`.
- **JPEG**: `TFPReaderJPEG` non riduce in decodifica nonostante `Scale` e `MinWidth`, e nella 3.2.3 gira
  l'immagine da sé: comportamento diverso fra versioni, e 96 MB per una foto da 24 milioni di punti. Usato
  `pasjpeg` direttamente. Misure: 6000 × 4000 → 1200 in 60 ms e 11 MB di picco; 3600 × 2700 PNG o WebP
  → 1200 in 0,3 s e 44–54 MB (da qui il tetto di 8 milioni di punti per ciò che si decodifica intero).
  Un JPEG progressivo sta tutto in memoria (6 byte per punto): stesso tetto. Un JPEG troncato veniva
  accettato e riempito di grigio: ora è rifiutato.
- Confronto con Pillow (stessa riduzione a media): differenza media sotto 1,5 su 255 per canale, in tutti
  i formati; l'immagine senza perdita esce identica.
- Bottega: tre misure per foto (160, 600, 1200), sempre JPEG; l'originale si tiene ma non si serve (scelta
  dell'utente: senza, per cambiare misure le foto andrebbero ricaricate tutte);
  `/foto/{id}/{n}/{taglia}`; le pagine usano la misura adatta; foto non quadrate ritagliate dal CSS
  (`object-fit`). Guardata la scheda di un prodotto con una foto caricata in un'istantanea.
- Verifiche: 103 test (nuovo `Images`, con immagini di prova in `tests/immagini/`) sui due interpreti,
  `prova.sh` di emporio e bottega, heaptrc 0; dal vivo, foto da 24 milioni di punti caricata in 0,12 s.
- `X-Content-Type-Options: nosniff` e `Content-Disposition` su `SendFile` c'erano già.

## 2026-12-08 — limite ai tentativi d'accesso

- `src/pspratelimit.pas`: contatore per chiave, in memoria, a finestra fissa, uno per server. Nelle pagine
  `Server.RateLimit(chiave, max, secondi)`, `RateRetryAfter`, `RateClear`; nei controller gli stessi nomi,
  più `Header(nome, valore)` che mancava (serviva per `Retry-After`).
- Bottega: 5 tentativi ogni 5 minuti per indirizzo su `/admin/entra`; al sesto 429, e la parola non viene
  controllata (è il calcolo costoso che non si vuole far ripetere). Un accesso riuscito azzera.
- Scoperto facendolo: dietro nginx `REMOTE_ADDR` era l'indirizzo del proxy, quindi il limite avrebbe
  contato tutti insieme (e chiunque avrebbe potuto chiudere fuori l'amministratore). Ora con
  `--trust-proxy` vale l'ultimo indirizzo di `X-Forwarded-For`. Provato dal vivo con e senza l'opzione.
- Scelte: finestra fissa e non scorrevole (più semplice, basta per gli accessi); tetto di 10000 chiavi
  perché le chiavi le decide il visitatore; orologio sostituibile per provare le scadenze senza attese.
- Verifiche: 102 test sui due interpreti, `prova.sh` di emporio e bottega (4 controlli nuovi), heaptrc 0.

## 2026-12-08 — licenza MIT, verifiche, area riservata della bottega

- **Licenza**: MIT, © Francesco Tinti e Active Mind Srl (`LICENSE`, sezione nel README con le licenze di ciò
  che sta sotto). Scelta perché chi usa il progetto compila il proprio sito insieme al motore.
- **`EPspDuplicateKey`** provata su PostgreSQL, MariaDB e MySQL (dentro `ControllerAdditions`, con le
  variabili `PSP_TEST_…`): passava già col testo dell'errore; ora si guarda prima il codice del motore
  (SQLSTATE 23505, errore MySQL 1062).
- **Browser**: gli strumenti di Chrome non si sono collegati (Chrome è un Flatpak e il file di collegamento
  non c'è). Usato Firefox senza finestra con `--screenshot`. Le immagini con `loading="lazy"` restano
  bianche nell'istantanea: è l'istantanea, non il sito (verificato su una copia della pagina senza
  l'attributo). Nessun difetto d'impaginazione trovato, larga e stretta.
- **Area `/admin` della bottega**, scritta da zero con i componenti nuovi per vedere che cosa mancava.
  Mancavano, e ora ci sono nel motore: intercettori legati a un indirizzo (`AddInterceptorFor`), impronte
  delle parole d'ordine (`psppassword`: PBKDF2-HMAC-SHA1, vettori dell'RFC 6070 nei test), `RenewSession`,
  `UploadExists` / `DeleteUpload` / `SendFile` dal controller, `Server.DeleteUpload`, `UploadCount`,
  `UploadName` nelle pagine. Non mancava: gli indirizzi a più pezzi (`/admin/prodotti/{id}`) andavano già.
- L'amministratore viene dall'ambiente (`BOTTEGA_ADMIN`, `BOTTEGA_ADMIN_PASSWORD`), non da un'opzione
  `--admin` come pensato: il server rifiuta le opzioni che non conosce, e così anche il nome resta fuori
  dalla riga di comando.
- Inciampi: `kill $(pgrep -f '[b]ottega …--port=N')` nello stesso comando che poi avvia quel server uccide
  la shell (la riga contiene il testo cercato): vanno in due comandi. Il cookie è `PSPSESSIONID`.
- Verifiche: 102 test sui due interpreti con i tre server di dati, `prova.sh` di emporio e bottega sui due
  interpreti (bottega: 23 controlli nuovi sull'amministrazione), heaptrc: 0 blocchi.
- L'utente ha poi provato a mano nel browser: funziona tutto.
- Resta: limite ai tentativi d'accesso, controllo del contenuto dei file caricati.

## 2026-12-08 — il resto da Spring MVC, Spring DAO e DisplayTag

- Richiesta: completare le voci della roadmap su Spring MVC, Spring DAO e controller; guardare le
  «Alternatives» di Brook; per il JSON usare qualcosa di già esistente.
- **Motore** (`pspbean`, `pspengine` e quattro unità nuove):
  - intercettori (`TPspInterceptor`, `PspBeans.AddInterceptor`): `Before` può fermare la richiesta,
    `After` gira prima della vista, anche dopo un'eccezione gestita;
  - `OnError` nel controller: l'eccezione gestita non è più un 500;
  - valori «flash»: `Flash`/`FlashValue` nel controller, `Flash`/`SetFlash` nelle pagine. Stanno in un
    valore di sessione (`psp.flash`), ritirato alla prima lettura; leggere senza sessione non ne apre una;
  - `Json` nel controller e unità `pspjson`: `PspJsonOf(Oggetto)`, `PspJsonText(TJSONData)`;
  - posta e file caricati dal controller, sugli stessi metodi (e limiti) delle pagine;
  - `pspform` (`TPspForm`), `psptable` (`TPspTable`), `pspdao` (`TPspDao`).
- **JSON: `fpjson`**, la libreria di Free Pascal, con `fpjsonrtti` per gli oggetti. Avevo cominciato uno
  scrittore mio: tolto. `simplejson-fp` (MIT) guardata e scartata: si dichiara «in sviluppo», non
  serializza oggetti, e sarebbe una dipendenza in più per ciò che FPC ha già.
- **Alternative elencate da Brook**: mORMot (ORM e MVC con Mustache, già guardato), Free Spider (ha unità
  per moduli e tabelle, `spiderform` e `spidertable`, ma README vuoto e nessuna licenza: solo la conferma
  che i due componenti servono), fcl-web (è già la base). Nessun codice preso.
- **Bottega**: i DAO derivano da `TPspDao` (`MapRow` al posto di dodici assegnazioni in `ProdottoDao`,
  `InTransaction` in `OrdineDao`, con `EGiacenzaFinita` per annullare); `ModuloModel` tolto, il modulo è
  `TPspForm` (nelle viste `Modulo.Value`, `Modulo.Error`, `Modulo.ErrorCount`); la testata la riempie
  `TestataInterceptor`; avviso con `Flash`; JSON del carrello con `fpjson`; conferma d'ordine per posta;
  errori della base → pagina «Riprova fra poco» con 503 (`OnError` in `BaseController`), ma non con
  `--dev` (`DevMode` del controller): lì resta l'errore 500 con il messaggio della base; pagina nuova
  `/listino` con `TPspTable`.
- Inciampi: le colonne di `DB.FieldName` si contano da 1; una funzione dell'ospite legata al contesto va
  dichiarata come metodo (`@TRunContext.ScriptFlash`): una funzione libera con `Self` primo parametro,
  passata a `RegisterDelphiMethod`, ha dato un Access violation alla fine della pagina.
- Verifiche: 102 test sui due interpreti (nuovo `ControllerAdditions`), `prova.sh` di emporio e bottega
  sui due interpreti (bottega: listino e posta), heaptrc sulla bottega: 0 blocchi.
- Non verificato: `EPspDuplicateKey` con PostgreSQL e MySQL (riconosciuta dal testo dell'errore, provata
  solo con SQLite); `/listino` e pagina d'errore non guardate in un browser.

## 2026-12-08 — bottega in `models/`, `dao/`, `controllers/`, `views/`; idee da Spring MVC

- Richiesta: nomi inglesi per gli strati (Model, Controller, View), cartelle separate sotto `src/`, una
  classe per file, e Spring Web MVC come riferimento (accesso ai dati e Hibernate più avanti).
- **Motore**, tre cose prese da Spring MVC:
  - viste per nome in una cartella fuori dalla radice: `View('carrello')` con `--views=CARTELLA`, come
    `InternalResourceViewResolver` su `/WEB-INF/views`. Serviva comunque per portare le viste sotto
    `src/`. Inclusioni e `before.psp` delle viste sono relativi a quella cartella. `View('/x.psp')`
    resta, per le viste tenute nella radice in cartelle `_…`;
  - `Get` e `Post` nel controller, smistati da `Handle` (ora non più astratta); 405 per il resto;
  - `Post` chiamata solo con il token dei moduli (403 altrimenti), come fa Spring Security;
    `PostNeedsToken` per chi vuole rispondere da sé (il controller JSON della bottega).
- **Bottega**: `modello.pas` e `controllori.pas` divisi in 12 unità di model e 11 di controller
  (`CarrelloModel.pas` → `TCarrello`, `CarrelloController.pas` → `TCarrelloController`);
  registrazioni in `BottegaConfig.pas`. I nomi del
  dominio restano in italiano. In `www/` restano solo stile, script e `global.psp`.
- **Strato `dao/`**, chiesto subito dopo: nel primo riordino le query erano finite dentro i model
  (`Elenco.CaricaArrivi`); ora stanno in cinque DAO (`ProdottoDao`, `CategoriaDao`, `CarrelloDao`,
  `SpedizioneDao`, `OrdineDao`) e i model sono soli dati e regole. I DAO sono classi normali create
  sul `Db` del controller; la classe base dei controller li crea al primo uso. Costo accettato: le
  proprietà dei model sono diventate scrivibili (le riempie il DAO), quindi anche le viste potrebbero
  scriverle.
- Nomi: su richiesta, nella bottega via le variabili di una o due lettere (`H`, `C`, `I`, `P`…) in
  model, DAO, controller e viste; `H()` delle viste è diventata `Html()`, `Prodotto.Ora`
  `Prodotto.PrezzoAttuale`. Poi lo stesso nell'emporio: variabili comuni di `negozio.inc`
  (`CatN` → `NumeroCategorie`, `RigQ` → `QuantitaRighe`, `TarCosto` → `CostiTariffe`…), indici e
  parametri di ogni pagina; `categoria.psp` usava `IdCat` anche per contare le pagine, ora ha una
  variabile sua. Restano da adeguare `src/` e i test.
- Non preso da Spring, per ora: intercettori, moduli legati a oggetti con validazione, valori flash,
  mappatura per metodo dentro un solo controller. Elenco e tabella di confronto in `OGGETTI.md`.
- Verifiche: 101 test sui due interpreti (nuovo `ControllerMethodsAndViewFolder`), `prova.sh` di
  emporio e bottega sui due interpreti, heaptrc sulla bottega.

## 2026-12-08 — repository reso pubblico

- Deciso dall'utente: il repository diventa pubblico. Prima: cercati segreti e dati personali nei file e
  nella storia (nessuno; le password nel flusso di integrazione sono quelle dei server usa e getta).
- `README.md` riscritto come pagina d'ingresso: che cosa c'è, i due siti d'esempio a confronto.
- La licenza resta da scegliere: scritto nel `README.md` che per ora il riuso non è concesso.
- Bottega: nel carrello miniature, riquadro della spedizione e riepilogo, come nell'emporio.

## 2026-12-08 — controller compilati davanti alle pagine; `examples/bottega`

- Richiesta: tenere l'emporio com'è, come esempio «Model 1» (ogni pagina fa tutto), e avere un secondo
  progetto «Model 2», nel senso delle JSP: controller compilati che preparano gli oggetti, pagine che li
  mostrano. Viene dall'esperienza Java dell'utente (Spring, JSP, DisplayTag).
- **Motore**: `TPspController` in `pspbean` e `PspBeans.AddController(modello, classe)`. Il controller
  gira dentro `RunPage`, prima dello script, nello stesso contesto: così sessione, base dati e oggetti
  sono gli stessi della vista senza copiarli. Gli oggetti ora nascono alla prima richiesta
  (`ContextBean`) invece che tutti all'inizio. La parte «cache e compilazione» di `Render` è diventata
  `LoadCompiled`, usata anche per la vista.
- Scelte: le viste stanno in cartelle che cominciano con `_`, rese non servibili (una regola in
  `psppaths`, niente opzione nuova); i controller sono rotte «fisse» che `RenderStartup` non cancella e
  vengono prima delle `Server.Route`; `/` è ammesso solo per loro; un file vero vince sempre. Scartato
  un `forward` dalle pagine (`Server.Transfer`): non serve al modello e apre casi difficili dopo `Flush`.
- **`examples/bottega`**: lo stesso negozio e la stessa base dell'emporio. `src/modello.pas` (oggetti e
  query), `src/controllori.pas` (undici indirizzi, compresi foto SVG e un carrello JSON per
  JavaScript), `www/_viste/` (nessuna vista tocca `DB` o `Request`). `global.psp` è quello
  dell'emporio senza le rotte. `TElenco.Paginazione` è un primo componente riusabile, lontano ancora
  da DisplayTag. Il checkout è in due passi invece di tre; mancano desideri e posta di conferma.
- Inciampi: una procedura `Scheda` nelle viste si scontrava con l'oggetto `Scheda`; un parametro `Db`
  nei metodi degli oggetti si scontrava con `TPspBean.Db`.
- Verifiche: 100 test sui due interpreti (nuovo `ControllerThenView`), `prova.sh` di emporio e bottega
  sui due interpreti, heaptrc sulla bottega durante un acquisto: 0 blocchi.
- Cambia per i siti esistenti: un file o una cartella che comincia con `_` non è più raggiungibile.

## 2026-12-08 — query lente interrotte anche su SQLite; letto FastPlaz

- **SQLite**: era l'unica base su cui una query lenta non veniva fermata (il limite di tempo della pagina
  non può agire dentro una chiamata dell'ospite). Ora la connessione ha una scadenza, rinnovata a ogni
  pagina, e `sqlite3_progress_handler` la controlla ogni 1000 passi. Scartato `sqlite3_interrupt` da un
  altro thread: serve un sorvegliante e può colpire l'istruzione sbagliata.
- Difetto trovato dal test: interrotta durante una scrittura in transazione, SQLite annulla tutto da sé;
  SQLdb crede la transazione aperta e il suo `Rollback` solleva «no transaction is active», anche nel
  distruttore (la pagina finiva con `EDatabaseError` invece dell'errore giusto). `MarkFailed` ora riapre
  una transazione vuota quando `sqlite3_get_autocommit` dice che non ce n'è.
- Sulle altre basi l'interruzione c'era già (PostgreSQL e MariaDB ogni istruzione, MySQL di Oracle solo le
  `select`: limite del server, non nostro).
- **FastPlaz** (chiesto dall'utente): framework a controller compilati, come Fano; nessuna licenza
  riconoscibile, quindi solo idee. Annotate in `ROADMAP.md`: cache dell'output, modalità CGI, sessioni nella
  base, riavvio dopo N richieste. Non letti: wiki, `docs/`, le unità sotto `src/`.
- Socket Unix: non fatto, l'utente ha chiesto prima i vantaggi.
- Verifiche: 99 test sui due interpreti, `prova.sh`, `heaptrc` 0 blocchi.

## 2026-12-08 — indirizzi dei prodotti fatti col nome

Chiesto dall'utente: `/prodotto/24` → `/prodotto/cesoie-da-potatura`, ed eventualmente
`/giardino/cesoie-da-potatura`.

- Nel motore sono bastate due funzioni generiche: `UrlSlug` (minuscole, accenti tolti con una tabella per
  U+00C0–U+017F generata da Unicode, il resto trattini, 80 caratteri) e `Response.RedirectPermanent` (301).
  Il resto lo facevano già gli indirizzi con parametri: nessun «modulo» a parte nel server, che non può
  sapere come un sito associa nomi e righe.
- Emporio: indirizzo ufficiale `/categoria/nome` (modello `/{cat}/{slug}`, definito per ultimo);
  `/prodotto/nome`, `/prodotto/24` e `prodotto.psp?id=24` vi rimandano con 301; `<link rel="canonical">`
  nella testata. Slug e indirizzo completo sono colonne di `prodotti` riempite da `global.psp`, che aggiorna
  anche una base creata prima (provato su quella dell'utente): così i collegamenti non costano query in più
  (pagina di prodotto 5 700 richieste al secondo, home 3 400, come prima).
- Segnalato da una nota durante il lavoro: gli indirizzi nascono solo all'avvio. Un prodotto inserito dopo
  senza indirizzo ora resta raggiungibile col numero (`DoveProdotto`), con un controllo in `prova.sh`; chi
  inserisce prodotti deve calcolarlo con `UrlSlug`, ed è scritto nel manuale.
- Non fatto allora (fatto poi): `sitemap.xml`; l'indirizzo ufficiale è relativo alla radice, non assoluto.
- Verifiche: 98 test sui due interpreti, `prova.sh` (51 controlli) sui due interpreti, `heaptrc` 0 blocchi.

## 2026-12-08 — le altre mancanze dell'emporio: SQL, indirizzi, codice comune, funzioni, posta

Chiesto dall'utente dopo aver guardato l'emporio nel browser («va molto bene»).

- **Più istruzioni SQL aperte** (`DB.Query`, tipo `TPspQuery`). `TPspDbSession` teneva una sola `TSQLQuery`;
  ora ha un'istruzione principale e fino a 32 in più (`TPspDbStatement`), sulla stessa connessione. Il punto
  delicato era la transazione implicita: una scrittura dentro il ciclo di una select veniva confermata con
  `Commit`, che chiude anche le righe della select; ora, se ci sono altre istruzioni aperte, si usa
  `CommitRetaining`. Temuto e non trovato: su MySQL una seconda istruzione mentre la prima ha righe da
  leggere funziona (il connettore di FPC legge tutto il risultato all'apertura).
- **`DB.LastId`**: prima l'emporio usava `last_insert_rowid()`, solo SQLite. Vale per la pagina che ha fatto
  l'insert (un'altra pagina può avere un'altra connessione: il primo test lo dava per scontato e falliva).
- **Funzioni**: `RandomToken`, `RandomNumber` (da `/dev/urandom`, senza la distorsione del resto),
  `FormatNumber`, `IsEmail`, `IsDigits`, `OnlyChars`, `IsDate`. `FormatMoney` è nata provando l'emporio:
  `FormatNumber(C / 100, …)` dava `28,00` per 2890 centesimi, perché nelle pagine `/` fra interi è intera.
- **Indirizzi con parametri** (`Server.Route` in `global.psp`). Scartato un file di configurazione a parte:
  `global.psp` c'è già, gli errori fermano l'avvio, non serve un altro formato. I file veri hanno la
  precedenza, così un indirizzo non può nascondere un file statico. Trovato dal vivo: fcl-web consegna
  `PathInfo` non decodificato (`caff%C3%A8`), quindi i parametri si decodificano qui.
- **Codice comune** (`before.psp`). Scelta l'inclusione automatica invece di una pagina eseguita a parte:
  solo così le dichiarazioni sono visibili alle pagine. Conseguenza accettata e scritta nel manuale: un suo
  errore ferma tutte le pagine, anche quelle d'errore.
- **Posta** (`Server.SendMail`, unità `pspmail`). FPC 3.2 non ha un client SMTP: scritto il minimo, verso
  un relay senza autenticazione né TLS (quello della macchina) o in una cartella. Scartati: `sendmail` come
  processo (un processo per messaggio, e un percorso in più da configurare); autenticazione e TLS (una
  parola d'ordine da custodire e OpenSSL: rimandati). Contro l'iniezione di intestazioni: un solo
  destinatario ben formato, oggetto senza caratteri di controllo e codificato, corpo in base64.
- **Emporio aggiornato** per usare tutto: `before.psp` al posto dell'inclusione in ogni pagina,
  `/categoria/cucina` e `/prodotto/2` (con `<base href="/">`), `DB.LastId`, `FormatMoney`, `IsEmail`,
  conferma dell'ordine per posta. `prova.sh` ha quattro controlli in più (44).
- Errore mio corretto prima del commit: i parametri dell'indirizzo erano tenuti in un campo del gestore,
  condiviso fra le richieste in corso; ora sono passati come argomento.
- Verifiche: 98 test sui due interpreti (6 nuovi: funzioni, istruzioni multiple, ultimo id, codice comune,
  indirizzi, posta con un relay SMTP finto), `DbServers` esteso su PostgreSQL 18, MariaDB 11.8 e MySQL 8.4,
  `prova.sh` sui due interpreti, `heaptrc` 0 blocchi.
- Non verificato: `--mail=smtp://` contro un relay vero; gli indirizzi puliti in un browser.

## 2026-12-08 — il token dei moduli non apre più una sessione

Prima mancanza trovata dal sito d'esempio, la sola che lo rendeva inadatto a stare in rete.

- Prima: `Session.CsrfToken` creava la sessione. Una pagina pubblica con un modulo ne apriva una per ogni
  visita senza cookie; a 10 000 il tetto fermava i visitatori nuovi (misurato: 3 000 errori su 8 000 dopo le
  prime 5 000 visite).
- Ora: chi ha una sessione riceve il token della sessione, come prima. Chi non ce l'ha riceve la firma
  (HMAC-SHA1 con un segreto casuale del processo) di un valore casuale tenuto nel cookie `PSPCSRF`: nessuna
  memoria sul server. Un altro sito non può leggere il cookie né calcolare la firma. `CheckCsrf` accetta
  entrambi i token, perché un modulo può essere mostrato prima che la sessione nasca e inviato dopo.
- Scartato: alzare il tetto delle sessioni (sposta il problema e costa memoria); legare il token al solo
  cookie senza firma (chi riesce a impostare un cookie da un sottodominio lo aggirerebbe).
- HMAC-SHA1 e non SHA-256 perché FPC 3.2 ha solo `hmac` con MD5 e SHA-1; per una firma con chiave segreta
  SHA-1 è adeguato.
- Limite accettato: il segreto vive quanto il processo, quindi dopo un riavvio i moduli aperti da chi non
  aveva una sessione vanno ricaricati.
- Verifiche: test `CsrfToken` riscritto (nessuna sessione aperta, cookie, token stabile fra pagine, rifiuto
  con cookie diverso, mancante o malformato, validità dopo la nascita della sessione, errore dopo `Flush`);
  92 test e `prova.sh` verdi sui due interpreti; 25 000 visite senza cookie alla pagina di prodotto senza
  risposte non 2xx, e subito dopo un visitatore nuovo mette un prodotto nel carrello; `heaptrc` 0 blocchi.

## 2026-12-08 — primo sito vero: `examples/emporio`, un negozio sul modello di WooCommerce

Richiesta dell'utente: catalogo, home (ultimi 5 arrivi, classifica dei 5 più venduti per categoria, 5
offerte del mese), categorie in griglia 3 × 3 con paginazione, prodotto con foto, galleria ingrandibile,
caratteristiche, carrello e lista dei desideri, carrello con costi, IVA e indicazioni di spedizione,
checkout (dati, spedizione per zona geografica, pagamento), pagina di ringraziamento.

- Fatto con sole pagine `.psp`, `pspd` standard e SQLite, senza toccare `src/`: 11 pagine, 3 file inclusi,
  CSS e un piccolo JavaScript. `global.psp` crea le tabelle e 43 prodotti; le foto sono SVG disegnati da
  `foto.psp`. Prezzi in centesimi IVA inclusa, mai tenuti in sessione; ordine creato in una transazione con
  scarico delle giacenze condizionato (`where giacenza >= :q`); pagamento simulato, nessun dato di carta.
- `prova.sh`: 40 controlli con `curl` su un acquisto completo (anche tariffe per Milano, Palermo, Francia,
  Stati Uniti; token mancante; ordine non visibile a un altro visitatore). Verde sui due interpreti, in
  integrazione continua, e con `heaptrc` (0 blocchi). Quasi tutto ha funzionato alla prima stesura: i
  difetti trovati dalla prova erano due attese sbagliate e i due limiti qui sotto (decimali, nome doppio).
- Misure (8 connessioni): home 3 500 richieste/s (7 query), categoria 5 700, prodotto 6 100, foto 7 900.
- **Non verificato**: l'aspetto in un browser e il JavaScript della galleria (solo l'HTML è controllato).

Che cosa è mancato o ha pesato, in ordine:

1. **Il token dei moduli apre una sessione.** La pagina di prodotto ha due moduli, quindi ogni visita senza
   cookie occupa una sessione: dopo 10 000 (misurato con `ab`) il tetto è raggiunto e ogni nuovo visitatore
   riceve un errore finché le sessioni non scadono. Un motore di ricerca basta a provocarlo. Rimedio da
   fare nel server: token che non occupa memoria (cookie casuale più firma).
2. **Una sola istruzione SQL per volta.** Categorie e righe del carrello vanno prima copiate in array; il
   carrello fa una query per riga.
3. **Nessun codice comune automatico né indirizzi puliti**: ogni pagina include tre file e ripete i
   controlli d'ingresso; gli indirizzi sono `categoria.psp?c=cucina`.
4. **Funzioni che non ci sono**: numero casuale (il codice d'ordine è prevedibile, per questo la pagina di
   ringraziamento lo accetta solo dalla sessione che ha ordinato); ultimo id inserito (usato
   `last_insert_rowid()`, solo SQLite); importi con la virgola (`FormatFloat` usa il punto: `Euro` e
   `InChili` scritte a mano); controlli dei campi (scritti a mano in `checkout.psp`); email di conferma.
5. Interprete: una variabile locale con il nome di una funzione globale è «Duplicate identifier».
6. Ha funzionato senza attriti: SQL solo con parametri anche per 300 righe di dati iniziali, record e array
   dinamici, inclusioni con funzioni condivise, `Response.Status` 404 dentro una pagina normale, SVG da
   una pagina.

## 2026-12-08 — oggetti del sito: richiesta, basi di dati, FastCGI, oggetti da oggetti

Richiesta dell'utente: procedere con la voce rimasta in `NEXT_SESSION.md`; guardare Fano Framework.

- `TPspBean` vede la richiesta (`QueryString`, `Form`, `Cookie`, `ServerVariable`) e le basi di dati (`Db`).
  `Db` è una sessione dati distinta da quella della pagina, creata al primo uso e chiusa a fine pagina:
  condividere quella della pagina avrebbe fatto perdere alla pagina l'istruzione che sta scorrendo (c'è una
  sola istruzione in corso per sessione). Prezzo: transazioni di pagina e oggetti separate.
- Oggetti restituiti e ricevuti dai metodi: `PspBeans.AddClass(TRiga, TypeInfo(IRiga))`. Il registro ora
  tiene le classi separate dalle variabili: ogni classe è dichiarata una volta, con il suo nome Pascal (prima
  il tipo era `TPspBean_<variabile>`), e le pagine possono dichiarare `var R: TRiga`. Proprietà di tipo
  oggetto: rifiutate (non provate). Proprietà dell'oggetto restituito: resta di chi lo crea; il server non
  libera nulla, perché non può sapere se è nuovo o interno a un oggetto condiviso.
- `pspfcgimain.pas` con `PspRunFcgiServer`; `pspfcgi.pas` ridotto a una chiamata. Esempio
  `examples/negozio/negoziofcgi.pas`; le registrazioni in `RegistraNegozio`, comune ai due programmi.
- Verifiche: 92 test (2 nuovi) verdi sui due interpreti: oggetto restituito, `nil` riconosciuto e usato
  (errore di pagina), `TRiga.Create` rifiutato, richiesta letta dall'oggetto, query dell'oggetto dentro il
  ciclo di una query della pagina. Dal vivo il negozio dà lo stesso risultato via HTTP e via FastCGI dietro
  nginx; 20 000 richieste con sessione a 16 700/s senza risposte non 2xx; `heaptrc` 0 blocchi su `negozio`
  e `pspd`. Nota: senza cookie di sessione metà delle 20 000 richieste è rifiutata, perché la pagina apre una
  sessione a ogni visita e il tetto è 10 000: è il tetto che lavora, non un difetto.
- Fano Framework letto (avvio, rotte, middleware, contenitore, viste, sessioni, CSRF, distribuzione; non
  lette: validazione, configurazione, JSON, CORS, limiti di frequenza): è un framework a controller compilati,
  i suoi modelli fanno solo sostituzione di `[[nome]]`. Non c'è nulla da copiare per la sintassi delle
  pagine; le idee utili sono funzioni attorno alle pagine, elencate in `ROADMAP.md` in attesa di decisione.

## 2026-12-08 — oggetti Pascal nelle pagine con una riga (`pspbean`)

Richiesta dell'utente: documentare come si espone una classe alle pagine; renderlo semplice come passare un
bean a una JSP; mappare da soli proprietà e metodi.

- Prima servivano cinque interventi a mano in `pspengine.pas`, con la firma di ogni metodo riscritta come
  stringa e mai confrontata con il metodo vero. Ora: `PspBeans.Add('Carrello', TCarrello, TypeInfo(ICarrello))`.
- Da dove vengono le dichiarazioni: FPC 3.2 conserva i parametri dei metodi solo per le interfacce `{$M+}`
  (per le classi solo nome e indirizzo dei metodi `published`). Quindi firma dall'interfaccia, indirizzo da
  `MethodAddress`, proprietà dalle informazioni di tipo della classe. Scartata l'alternativa di scrivere le
  firme come stringhe: è proprio la duplicazione che si voleva togliere.
- `experiments/05-bean`: provato prima isolato, su entrambi gli interpreti. Ha trovato due differenze:
  `RegisterPropertyHelperName` in scrittura passa il valore per riferimento nella copia di Lazarus e per
  valore in quella di RemObjects (sulla prima: valori sbagliati e heap corrotto); le proprietà `published`
  cercate dall'interprete da sé funzionano su entrambe per interi, `Boolean`, `string`, `Double`, non per
  `Variant` (nessuna) né `Int64` (Lazarus). Scelta: nessuna funzione d'appoggio, `Int64` e `Variant` rifiutate
  nelle proprietà alla registrazione.
- Due durate: `Add` (oggetto per esecuzione di pagina, creato anche se la pagina non lo nomina: l'interprete non dice
  quali variabili dell'ospite uno script usa) e `AddShared`
  (uno per il server). Su segnalazione arrivata durante il lavoro (un oggetto per pagina nasce vuoto, mentre
  in JSP arriva riempito per la richiesta) aggiunto l'accesso alla sessione e ai valori condivisi della
  pagina chiamante: `GetSession`/`SetSession`, `GetApplication`/`SetApplication` (variabile di thread
  impostata da `RunPage`). `Request` e `DB` dall'oggetto: non fatti.
- Il corpo di `pspd` è diventato `PspRunHttpServer` in `pspdmain.pas`: un server con oggetti propri è un
  programma di sei righe. Esempio `examples/negozio` (carrello in sessione, listino condiviso con lock),
  compilato da `build.sh` e quindi anche in integrazione continua.
- Errori di registrazione (tipo non ammesso, `Extended`, metodo non `published`, interfaccia senza `{$M+}`,
  overload, nome riservato o doppio) sollevati da `Add`, all'avvio, con classe, metodo e parametro.
- Verifiche: 90 test (4 nuovi) verdi su entrambi gli interpreti; dal vivo il carrello resta separato per
  visitatore, un'eccezione dell'oggetto dà l'errore con riga e colonna della pagina; 20 000 richieste a
  16 300/s senza risposte non 2xx (`pspd` sulla pagina d'indice: 18 400/s, invariato); `heaptrc` 0 blocchi
  non liberati su `pspd` e su `negozio`.
- Trovato per strada: con il corpo in `pspdmain` il rapporto di `heaptrc` non esce più su stderr; su file
  (`HEAPTRC="log=FILE"`) sì. Motivo non cercato; comando aggiornato in `CLAUDE.md`.
- Trappola: un'unità e una funzione con lo stesso nome (`pspbeans`/`PspBeans`) si nascondono a vicenda
  («Identifier not found "Declare"»): l'unità si chiama `pspbean`.

## 2026-12-08 — riorganizzazione della documentazione (richiesta dall'utente)

- Scopo: caricare il minimo a ogni sessione. Prima si caricavano `CLAUDE.md`, `pascalscript.md` e
  `NEXT_SESSION.md` (32,5 KB); ora `CLAUDE.md` e `NEXT_SESSION.md` (5 KB).
- `CLAUDE.md` è autosufficiente: che cos'è il progetto, indice dei documenti con quando aprirli, sorgenti,
  comandi, verifiche prima del commit, regole che non si rompono, trappole.
- `pascalscript.md` è il riferimento tecnico, da aprire quando serve: solo lo stato attuale, con una sezione
  unica su limiti dell'interprete e difetti di fcl-web e SQLdb aggirati, e l'ambiente di sviluppo.
- `NEXT_SESSION.md` contiene solo le attività aperte.
- Spostati qui in fondo, senza cambiare il testo: la lettura delle fonti, le verifiche dell'esperimento 1,
  la nota di avvio, il riepilogo della sessione 1.

### Classi nelle pagine: provato, non si può
- Domanda dell'utente. Provato dal vivo: `type T = class … end` in un blocco `<%! %>` dà «Identifier
  expected», un'`interface` anche; `TStringList.Create` dà «Unknown type» (nessuna classe dell'ospite è
  registrata come istanziabile, per scelta). Record con stringhe, array dinamici di record, funzioni e
  procedure con parametri `const` e `var` funzionano.
- Finora il limite era scritto nella documentazione solo perché lo diceva la wiki di Free Pascal; ora è
  verificato. Aggiunta al manuale la sezione «Tipi propri: record sì, classi no».

### Fonti in un file a parte
- I collegamenti alle fonti stanno in `doc/FONTI.md`, con a che cosa servono e quanto sono utili; qui resta
  solo il racconto di che cosa vi è stato letto.

## 2026-12-07 — sessione 1

### Prova di carico di due ore (22:50–00:50)
- Programma del commit `2ae9cd2` (prima di `SendFile`, `Flush`, PostgreSQL e MySQL), con sessioni su file e
  una base SQLite. Carico continuo: 13 client `ab` su sei pagine e un file statico, letture e scritture
  sulla base, e ogni 10 secondi una pagina che sfora la memoria, una in ciclo infinito e una con errore.
- **118 milioni di richieste**, nessuna risposta inattesa: gli unici stati diversi da 200 sono i 404 chiesti
  apposta e i 500 di `saluto.psp` a tetto delle sessioni raggiunto (scelta del blocco A).
- **Memoria**: 8 MB all'avvio, 22 MB a 15 minuti, 30 MB a 55, 33 MB a 95, poi ferma (33,1 MB a 115 minuti,
  32,8 MB alla fine). Thread fra 7 e 10, descrittori fra 8 e 18, nessun file temporaneo rimasto.
- Alla fine il server rispondeva 200, e con SIGTERM è uscito con 0 salvando le sessioni.
- **Non coperto**: gli upload (la pagina di caricamento trovava il tetto delle sessioni pieno), e tutto ciò
  che è venuto dopo quel commit. La crescita lenta della prima ora e mezza non è stata spiegata: si ferma,
  ma una prova più lunga direbbe se è un assestamento o una perdita molto lenta.

### `libmysqlclient`, connessioni cifrate e socket Unix verso la base (richiesti dall'utente)
- **Libreria client di Oracle**: provate `libmysqlclient` 8.0 (`.so.21`), 8.4 e 9.7 (`.so.24`), oltre a
  `libmariadb` 3.4, contro MySQL 8.4 e MariaDB 11.8: l'intera serie di test passa con tutte. Unica
  combinazione che non funziona, e non dipende da noi: `libmysqlclient` 9.7 con MariaDB, perché Oracle ha
  tolto dalla libreria il metodo di autenticazione `mysql_native_password` che MariaDB usa. La libreria si
  sceglie con `PSP_LIBMYSQL=percorso` (altrimenti la prima trovata).
- **Opzioni nell'indirizzo della base**: `?socket=/percorso` (PostgreSQL: la cartella del socket; MySQL: il
  file), `?tls=require` (cifratura obbligatoria), `?tls=verify&ca=/file` (cifratura con controllo del
  certificato e del nome del server). Un'opzione sconosciuta è un errore all'avvio.
- Per MySQL socket e cifratura passano da un file di opzioni temporaneo (solo percorsi, permessi 600,
  cancellato all'arresto): i numeri delle opzioni di `mysql_options` sono diversi fra la libreria di Oracle
  e quella di MariaDB, e il connettore di FPC non passa il socket alla connessione.
- Provato dal vivo su PostgreSQL 18, MariaDB 11.8 e MySQL 8.4 con ogni libreria: socket, `tls=require`,
  `tls=verify` con l'autorità giusta (accettato) e con un'altra (rifiutato). L'intera serie di test passa
  anche via socket e via TLS verificato.
- **Da sapere**: senza `tls=` le librerie di Oracle e `libpq` cifrano se il server lo offre; `libmariadb`
  no. Chi vuole la cifratura la chieda con `tls=require` o `tls=verify`.
- L'errore di connessione a MySQL ora porta il codice (il connettore diceva solo «Server connect failed»).
- Server di prova privati (dati e script `start.sh` sotto `~/.cache/psp/{pg,maria,mysqlsrv}`, certificati
  in `~/.cache/psp/tls`, librerie di Oracle in `~/.cache/psp/mysqlclient`): MySQL 8.4 è scompattato dai
  pacchetti senza installarlo.
- Nell'integrazione continua i test girano una seconda volta con la libreria di Oracle.
- Parola d'ordine della base sulla riga di comando: è visibile con `ps`. Il server ora avvisa e il manuale
  indica i due modi sicuri (file di configurazione a 600, variabile `PSP_DB_<NOME>_PASSWORD`).

### `Response.Flush`, PostgreSQL e MySQL/MariaDB (richiesti dall'utente)
- **`Response.Flush`** manda subito al browser ciò che la pagina ha scritto. Dopo il primo invio stato,
  intestazioni, cookie, `Redirect`, `Clear`, `SendFile` e l'apertura di una sessione nuova sono un errore
  (sono già partiti), come in ASP; una sessione aperta prima si continua a usare. La risposta esce senza
  `Content-Length` e finisce con la chiusura della connessione; dietro nginx arriva a pezzi (provato).
  Un errore dopo un `Flush` non può più diventare una pagina 500: la risposta si interrompe (con `--dev`
  in coda c'è il dettaglio). Con `pspfcgi` `Flush` non fa nulla: tutto parte alla fine.
- **Difetto corretto nel farlo**: fcl-web tiene il corpo della risposta come elenco di righe, e nel mandarlo
  riscriveva i `CR LF` e aggiungeva un a-capo in fondo (`a\r\nb` usciva come `a\nb\n`). Ora il corpo esce
  byte per byte.
- **PostgreSQL e MySQL/MariaDB**: `--db=nome=postgres://utente:parola@host:porta/base` (o `mysql://…`), stesso
  oggetto `DB`, stesse regole (solo parametri, niente apici). La parola d'ordine può stare nella variabile
  `PSP_DB_<NOME>_PASSWORD`; un file di configurazione che la contiene ed è leggibile da altri dà un avviso.
  Le librerie client (`libpq.so.5`, `libmysqlclient.so.21` o `libmariadb.so.3`) si caricano al primo uso:
  chi non usa quei motori non deve averle.
- **Difetto di SQLdb evitato**: con MySQL un parametro di testo a 16 bit viene incollato nell'istruzione
  **senza apici né escape** (iniezione SQL). I testi passano come testo semplice convertito in UTF-8; c'è un
  test con un valore ostile su ogni motore.
- **Riuso delle connessioni** per i due motori di rete (fino a 8 inattive per base, chiuse dopo 30 secondi,
  provate con una `select` se ferme da più di 3): PostgreSQL da 410 a 10 500 richieste/s, MariaDB da 3400 a
  11 200. Una connessione su cui un'istruzione è fallita non si riusa; se il server della base viene
  riavviato fallisce una sola pagina, poi si riparte (provato su entrambi).
- **Query lente interrotte** su PostgreSQL (`statement_timeout`) e MariaDB (`max_statement_time`) al limite
  di tempo della pagina. Su MySQL di Oracle si usa `max_execution_time`, che vale solo per le `select`.
- Provato qui con PostgreSQL 18.6 (pacchetto `postgresql-server` installato dall'utente) e MariaDB 11.8.8,
  come server privati con i dati sotto `~/.cache/psp`, senza root; client `libpq` 18 e `libmariadb` 3.
  Nell'integrazione continua (Ubuntu, FPC 3.2.2) anche PostgreSQL 17, MariaDB 11 e **MySQL 8.4 di Oracle**,
  tutti con `libmariadb`. **Non provato**: la libreria client di Oracle (`libmysqlclient`); connessioni
  cifrate (TLS); socket Unix.
- Test: 86, verdi su entrambi gli interpreti; con `heaptrc` 0 blocchi non liberati usando i due motori e
  `Flush`. I test sui server girano solo se `PSP_TEST_PG` / `PSP_TEST_MYSQL` / `PSP_TEST_MYSQL8` indicano
  un indirizzo.

### Mostrare e far scaricare i file caricati
- Mancava: i file si salvavano fuori dal sito ma nessuna pagina poteva rimandarli al browser.
- `Response.SendFile(nome)` manda un file della cartella degli upload e termina la pagina;
  `Server.UploadExists(nome)` dice se c'è. Stesse regole sui nomi di `SaveFile`; i collegamenti simbolici
  non vengono seguiti. È la pagina a decidere chi può avere il file (controllando la sessione prima).
- Solo immagini raster, PDF, testo semplice, audio e video sono mostrati dal browser; **tutto il resto,
  compresi HTML e SVG, esce come scaricamento** (`application/octet-stream`, `attachment`, `nosniff`):
  un file caricato da un visitatore non può diventare codice eseguito nel sito.
- Esempi: `www/file.psp`, e `www/carica.psp` ora collega il file appena salvato. Test: 83, verdi su
  entrambi gli interpreti. Dal vivo: 17 000 richieste/s su un file piccolo, nessun descrittore lasciato
  aperto.

### Resti della compatibilità ASP: valori tipizzati e `global.psp`
- **`Session` e `Application` tengono anche interi, reali e booleani**, non solo stringhe:
  `Session['n'] := Session['n'] + 1` funziona senza conversioni. I tipi sopravvivono al salvataggio delle
  sessioni su file. Un valore mai scritto resta la stringa vuota. Le pagine già scritte con `IntToStr` e
  `StrToIntDef` continuano a funzionare (gli 80 test precedenti sono passati senza modifiche). Limite
  dell'interprete: interi oltre i 32 bit non sono affidabili.
- **`global.psp`** nella radice: eseguita una volta all'avvio del server (l'`Application_OnStart` di
  `global.asa`), per riempire `Application` e creare le tabelle. Non è mai servita a un visitatore (404,
  anche tramite collegamento simbolico). Se fallisce il server non parte ed esce con 1.
- Non fatti, con il motivo: `Response.Flush`/`Buffer` (fcl-web manda la risposta tutta alla fine: servirebbe
  riscrivere l'invio); `Session_OnStart`; direttive `<%@ … %>` (in ASP scelgono linguaggio e codifica, qui
  fissi: Pascal e UTF-8).
- Test: 82, verdi su entrambi gli interpreti.

### Accesso ai dati: SQLite (inizio della fase 5)
- Nuova unità `pspdb.pas` sopra SQLdb e oggetto `DB` per le pagine: `Prepare(base, sql)`, `Param(nome,
  valore)`, `ParamNull`, `Execute` (righe toccate), `EOF`/`Next`/`Field`/`FieldInt`/`FieldFloat`/
  `FieldIsNull`/`FieldCount`/`FieldName` per scorrere una select, `BeginTransaction`/`Commit`/`Rollback`.
- **Le basi le definisce il server**: `--db=NOME=FILE` (o sezione `[db]` del file di configurazione), file
  fuori dalla radice. La pagina conosce solo il nome; un nome non definito è un errore.
- **Solo query parametrizzate, imposto dal server**: un'istruzione SQL che contiene un apice è rifiutata,
  quindi un valore non può essere incollato nel testo. Provato con `x'); drop table …` come valore: resta
  un valore.
- Una connessione per richiesta, chiusa alla fine; transazione rimasta aperta (pagina finita senza `Commit`,
  errore, limite di tempo) annullata. Risultati letti una riga alla volta. Attesa di 2 secondi se la base
  è occupata; chiavi esterne attive.
- **Trovato e corretto**: creare o chiudere connessioni SQLdb da più thread insieme dà violazioni di
  accesso (ora una alla volta); un testo UTF-8 passato come parametro stringa veniva ricodificato da SQLdb
  come Latin-1 (ora passa come testo a 16 bit; provato fino alle emoji).
- Esempio `www/messaggi.psp`. Test: 80, verdi su entrambi gli interpreti. Dal vivo: 9500 richieste/s in
  sola lettura, 2700 in scrittura, lettura e scrittura insieme senza errori; `heaptrc` con base di dati e
  upload: 0 blocchi non liberati.
- I programmi ora dipendono da `libsqlite3` (in compilazione serve il pacchetto di sviluppo).

### Upload di file
- Form `multipart/form-data`: la pagina vede i file con `Request.FileCount`, `FileField(i)`, `FileName(i)`,
  `FileType(i)`, `FileSize(i)` e li salva con `Request.SaveFile(i, nome)`.
- Dove si salva lo decide il server, non la pagina: `--uploads=CARTELLA`, che **deve stare fuori dalla
  radice** (rifiutata all'avvio altrimenti), così un file caricato non può essere né eseguito né servito.
  Senza l'opzione `SaveFile` è un errore.
- Nomi: solo lettere, cifre, `.`, `-`, `_`; mai punto iniziale, mai `.psp` o `.inc`, al più 100 caratteri.
  `Request.SafeFileName(i)` riduce il nome del client a questa forma (o a vuoto). Non si sovrascrive mai:
  `SaveFile` restituisce falso se il nome esiste, anche come collegamento simbolico. File creati con
  permessi 0640.
- **Due difetti di fcl-web aggirati**: i file temporanei degli upload non venivano mai cancellati (ora a fine
  richiesta); venivano creati in `/tmp` con nomi prevedibili scelti in modo non sicuro fra thread e fra
  utenti (ora in una cartella privata 0700 con nomi casuali, rimossa all'arresto).
- Il tetto resta `--max-request` (1 MB se non indicato): per file più grandi va alzato, insieme a
  `client_max_body_size` di nginx.
- Esempio `www/carica.psp`. Test: 75. Dal vivo: 24 upload in parallelo identici all'originale, nessun
  temporaneo rimasto, nome `../../foto.bin` salvato come `foto.bin`, `cattiva.psp` rifiutata.
- Deciso dall'utente: il progetto resta riservato, la licenza è rinviata. Il plugin Active Mind supporta già
  i file `.psp`.

### Documentazione allineata
- `pascalscript.md`, «Architettura proposta»: tolta l'indicazione «FastCGI in produzione», superata dal
  limite trovato nel blocco D (una richiesta alla volta); ora dice `pspd` dietro proxy HTTP.

### Verifica di durata di 30 minuti, e la correzione che ne è uscita
- Carico: 12 connessioni su sei indirizzi (pagine, statici, 404, form che apre sessioni fino al tetto) più
  una pagina-bomba di memoria e una con errore ogni 20 secondi. **36,6 milioni di richieste**, nessuna
  risposta mancata, server vivo alla fine e uscito con 0 su SIGTERM. I 3,2 milioni di 500 sono il rifiuto
  atteso al tetto di 10 000 sessioni.
- **Difetto trovato**: la memoria del processo saliva a gradini di 32 MB, da 7 a 387 MB, senza fermarsi.
  Causa: la libc alza da sé fino a 32 MB la soglia sotto cui un blocco liberato resta nel processo, e ogni
  pagina che sfora il tetto di memoria lasciava un blocco trattenuto nell'arena del suo thread. Senza
  pagine-bomba la memoria resta a 8 MB.
- **Correzione** (`pspserve.pas`): soglia fissata a 1 MB con `mallopt` all'avvio. Riprova: 4 minuti con 6
  pagine-bomba sempre in esecuzione più il carico normale → 18 MB a carico finito (prima 74 MB dopo un
  solo minuto). Velocità invariata.
- La frase «120 pagine-bomba di fila non fanno crescere la memoria» scritta dopo il blocco A valeva solo
  per richieste una alla volta: in parallelo non era vera fino a questa correzione.

### Blocco E del piano: build riproducibile e integrazione continua
- `pascalscript.version`: repository, commit e patch di Pascal Script in un solo punto.
- `./build.sh --fetch` scarica Pascal Script a quel commit e applica la patch se la cartella manca. Provato
  da una cartella vuota: 73 test verdi.
- `.github/workflows/build.yml`: a ogni push installa FPC, compila con `--fetch`, esegue i test, avvia `pspd`
  e controlla tre risposte.
- Pull request #313 e #324 di `remobjects/pascalscript`: ancora aperte al 2026-12-07.

### Blocco D del piano: servire un sito vero
- **`pspserve.pas`**, comune ai due server: opzioni da file `.ini` (`--config=FILE`, sezione `[psp]`, la
  riga di comando prevale) con valori controllati; sessioni su file; arresto ordinato.
- **Sessioni su file** (`--sessions=FILE`): salvate ogni 30 secondi e all'arresto, ricaricate all'avvio.
  Scrittura atomica (file temporaneo, `fsync`, `rename`), permessi 0600, nomi e valori in esadecimale. Un
  file malformato non viene caricato nemmeno in parte e non impedisce l'avvio.
- **Arresto ordinato** su SIGTERM/SIGINT: le nuove richieste ricevono 503, quelle in corso hanno 10 secondi
  per finire, le sessioni vengono salvate, il processo esce con 0. Due difetti di fcl-web aggirati: la
  connessione finta con cui sblocca la `accept` va a `localhost`, che qui si risolve in `::1` (la apriamo
  noi su 127.0.0.1); un segnale che interrompe la `accept` gli fa riaprire il socket (i segnali sono
  installati con `SA_RESTART`).
- **Pagine d'errore del sito**: `404.psp` e `500.psp` nella radice, se presenti. Con `--dev` il dettaglio
  dell'errore ha la precedenza. Una pagina d'errore rotta ricade sulla risposta generica.
- **Porta occupata** o altro guasto del ciclo del server: il processo esce con codice 1 (prima restava vivo
  senza servire).
- **`pspfcgi`**: le stesse pagine via FastCGI. Provato dietro nginx 1.30: 13 richieste (pagine, statici,
  errori, uscite dalla radice, POST con e senza token) danno stato e corpo identici a `pspd` dietro proxy
  HTTP; variabili del server, cookie e sessioni corretti. Il socket lo apre il programma su 127.0.0.1 e lo
  passa sul descrittore 0, perché fcl-web scrive l'indirizzo di ascolto con i byte invertiti.
  **Limite scoperto**: il FastCGI di fcl-web serve una richiesta alla volta per processo (circa 7500
  richieste/s contro 11 800 di `pspd` dietro nginx, e una pagina lenta ferma le altre). La forma consigliata
  in produzione è quindi `pspd` dietro proxy HTTP.
- **`deploy/`**: `psp.ini`, `psp.service` (systemd, utente senza privilegi, sistema in sola lettura),
  `nginx.conf` (proxy HTTP, con la variante FastCGI). Le restrizioni dell'unità sono state provate su un
  servizio utente transitorio (`systemd-run --user`); l'installazione come servizio di sistema no.
- **`heaptrc` sull'intero server** (`PSP_HEAPTRC=1 ./build.sh`): 2700 richieste miste, comprese pagine con
  errori e bombe di memoria, poi SIGTERM → 0 blocchi non liberati.
- Esempi: `www/404.psp`, `www/500.psp`, `www/prove/lenta.psp`, `www/prove/vars.psp`.
- Test: 73 (sessioni su file, file malformati, configurazione, opzioni), verdi su entrambi gli interpreti.

### Blocco C del piano: inclusione di pagine e completamento degli oggetti ASP
- **Inclusioni**: `<!--#include file="…"-->` (relativo al file che include) e `virtual="…"` (relativo alla
  radice). Il traduttore è stato riscritto attorno a una classe che tiene, per ogni riga dello script, file,
  riga e colonna d'origine: un errore dentro un file incluso nomina quel file. Profondità massima 16, cicli
  riconosciuti, file confinati sotto la radice con lo stesso controllo sul percorso reale usato per le
  richieste (collegamenti simbolici compresi), al più 1 MB per file incluso. La cache ricorda l'impronta di
  ogni file incluso: se uno cambia o sparisce la pagina si ricompila.
- **Oggetti nuovi**: `Application['n']` con `Lock`/`Unlock` (tetto 1 MB; il blocco lasciato preso da una
  pagina che finisce o viene fermata è rilasciato dal server), `Session.Timeout`, `Response.Expires`,
  `Response.SetCookie(nome, valore, giorni, httpOnly)`, `Server.URLDecode`, `Request.QueryCount/QueryItem` e
  `FormCount/FormItem` per i valori ripetuti.
- **Funzioni di utilità**: `Now`, `Date`, `FormatDateTime`, `ParseDateTime(formato, testo)`, `FormatFloat`,
  `Utf8Length`, `Utf8Copy`. Reali sempre `Double`. Al posto di `DateToStr`/`StrToDate` previsti dal piano ci
  sono `FormatDateTime` e `ParseDateTime`, che non dipendono dalle impostazioni locali del server.
- **Scoperto**: in Pascal Script le funzioni d'appoggio delle proprietà vanno registrate subito dopo la
  `Add2` della loro classe; registrate dopo un'altra `Add2` finiscono sulla classe sbagliata e il bytecode
  non si carica («Cannot Import VALUE»). `PadL`, `PadR`, `PadZ` predefinite danno risultati sbagliati su
  questa piattaforma: non sono nel manuale.
- `doc/MANUALE.md`: guida per chi scrive pagine; ogni funzione elencata è stata provata dal vivo.
- Esempi: `www/contatore.psp` con `www/parti/testa.inc` e `piede.inc`.
- Test: 69 (16 nuovi), verdi anche sulla copia di Pascal Script di Lazarus. Dal vivo: `contatore.psp`
  5000 richieste con 8 connessioni → contatore a 5000 esatto, circa 14 000 richieste/s; `.inc` richiesto
  direttamente → 404; scadenza dei cookie in UTC.

### Blocco B del piano: file statici (e struttura per FastCGI)
- Nuova unità `psppaths.pas`: risoluzione del percorso della richiesta, con una regola sola — si confronta
  con la radice il percorso reale, e ciò che non è ammesso non esiste. Pagine `.psp` solo eseguite; statici
  solo per estensioni in un elenco di 24 tipi MIME; mai file o cartelle che iniziano con `.` (nemmeno
  raggiunti tramite collegamento simbolico); niente elenco delle cartelle.
- Nuova unità `pspweb.pas` (`TPspWebHandler`): tutta la gestione della richiesta, indipendente dal tipo di
  applicazione fcl-web. `pspd.pas` è ridotto alla lettura delle opzioni. È il punto D.1 del piano, anticipato.
- File statici: inviati da stream (5 scaricamenti di un file da 20 MB senza crescita di memoria),
  `Last-Modified` e 304 su `If-Modified-Since`, `HEAD`, 405 sugli altri metodi,
  `X-Content-Type-Options: nosniff`.
- Più severo di prima: un percorso con un segmento `.` o `..` è rifiutato anche se resterebbe dentro la
  radice (`/prove/../index.psp` ora dà 404).
- `www/stile.css` usato dalle pagine d'esempio.
- Test: 53 (6 nuovi sui percorsi). Dal vivo: `stile.css` circa 23 000 richieste/s.

### Blocco A del piano: robustezza e sicurezza
- **Sessioni con tetto**: al più 10 000 sessioni (`--max-sessions`) e 64 KB di dati ciascuna. Al tetto si
  eliminano le scadute; le vive non si scartano mai e la richiesta in più riceve un errore.
- **CSRF**: `Session.CsrfToken` e `Session.CheckCsrf(valore)` (confronto a tempo costante);
  `saluto.psp` rifiuta con 403 un POST senza token. `Session.Regenerate` cambia identificativo tenendo i dati.
- `Response.Finish`: termina la pagina inviando ciò che è stato scritto (il `Response.End` di ASP).
- **Errori di limite con riga e colonna** della pagina, come gli altri errori.
- Tetto alla cache del bytecode (1000 pagine).
- `pspd`: 413 oltre `--max-request` (default 1 MB) o `--max-fields` (default 1000); cookie `Secure` con
  `--trust-proxy` quando il proxy dichiara HTTPS; registro delle richieste con `--log=FILE`.
- **Compilazione concorrente**: 60 000 compilazioni da 8 thread senza lock, nessun errore → il lock globale
  è spento (resta la proprietà `SerializeCompile`).
- **Scoperta importante — gestore di memoria**: con quello predefinito di FPC ogni sessione tratteneva circa
  128 KB (2000 sessioni = 256 MB, 20 000 = 2,5 GB), perché un blocco vivo trattiene tutto il pezzo di heap
  del thread che l'ha allocato e il server usa un thread per connessione. Passando a `cmem` (allocatore della
  libc): 20 000 sessioni in 16 MB, e `index.psp` da circa 4700 a circa 14 000 richieste/s.
- Sotto inondazione al tetto delle sessioni il rifiuto era lento (600 richieste/s): la pulizia forzata ora
  avviene al più una volta al secondo (19 000 richieste/s).
- Limite noto, non risolvibile nel server incorporato: fcl-web legge tutto il corpo della richiesta prima di
  passarla al gestore, quindi il 413 arriva a corpo già letto. Il tetto vero va nel proxy.
- Test: 47, verdi sia con il clone sia con la copia di Lazarus.

### Provata la pull request #324 di RemObjects («Fpc linux x64»)
- Scaricata in un albero separato (`~/.cache/psp/pascalscript-pr324`, commit `2bce5e3`, 8 commit sopra il
  nostro `20c4c18`); il clone con patch resta intatto.
- Compila con FPC 3.2.3 **senza la nostra patch**. Il progetto compilato contro di essa passa i 39 test; dal
  vivo limiti, sessione e form funzionano; 4611 richieste/s contro 4711 della build attuale (differenza
  dentro il rumore di una singola misura).
- Corregge davvero i due limiti trovati: `Extended` come parametro e come risultato di una funzione
  dell'ospite ora dà il valore giusto (prima `NaN`); una procedura dello script usata come gestore di eventi
  dell'ospite viene eseguita e restituisce il risultato (`experiments/04-eventi/eventi.pas`; con il clone
  attuale la chiamata non fa nulla).
- Nessuna perdita di memoria su 2000 cicli compila/esegui (`heaptrc`).
- Non provato: `FPC_UNICODE`, che la #324 dichiara di rendere funzionante.
- **Non adottata**: è una proposta non ancora accettata, di un terzo; il progetto oggi non usa né `Extended`
  né gestori di eventi. Si resta su `20c4c18` + patch finché non entra a monte.

### Sorgente di Pascal Script: deciso il clone con patch
- Confronto con la copia inclusa in Lazarus 4.8: il progetto compila e passa i 39 test anche contro quella,
  ma è una copia parziale e più indietro (circa 2000 righe di differenza in `uPSRuntime.pas`) e la sua
  versione dipende dal pacchetto di sistema. Decisione dell'utente: restare sul clone al commit `20c4c18`.
- La patch **non è stata proposta a RemObjects**: le stesse due correzioni sono già in pull request aperte
  (#313 dall'11 luglio 2026, e #324 del 31 ottobre). Una terza proposta sarebbe solo un doppione.
- La #324 («Fpc linux x64») dichiara di correggere anche `Extended` nelle chiamate all'ospite e di aggiungere
  il gestore dei metodi su Linux x86-64, cioè due dei limiti trovati qui. Non è stata provata.

### Git e GitHub
- Progetto messo sotto git (ramo `main`) e pubblicato nel repository **privato**
  https://github.com/francescotinti/pascal-server-pages.
- Aggiunti `README.md` (con la riga di attribuzione a Pascal Script), `.gitignore` e `.gitattributes`
  (la patch contiene righe CRLF del file originale e non va normalizzata, altrimenti non si applica più).

### Documentazione
- Creata la cartella `doc/`; `pascalscript.md` spostato lì; aggiunti `HISTORY.md`, `ROADMAP.md`,
  `NEXT_SESSION.md`. `CLAUDE.md` punta ai nuovi percorsi e chiede di aggiornare `doc/` a ogni iterazione.

### Oggetti ASP, limiti, `<%= %>` senza codifica (passo 5)
- `<%= espressione %>` scrive senza codifica, come in ASP (decisione dell'utente). Tolto `WriteHtml`; la
  codifica si chiede con `Server.HTMLEncode`.
- Oggetti `Request`, `Response`, `Server`, `Session` esposti allo script come classi dell'ospite. Scelti al
  posto di funzioni semplici dopo una prova (`probe3`) che ha mostrato metodi, proprietà e proprietà
  indicizzate predefinite funzionanti su FPC x86-64.
- Sessioni in memoria: cookie `PSPSESSIONID` di 128 bit, `HttpOnly`, `SameSite=Lax`, scadenza 20 minuti;
  identificativi sconosciuti mai adottati.
- Limite di tempo con `OnRunLine` + `Stop` (non aggirabile con `try/except`); limite di memoria con la nuova
  unità `pspmemlimit` (gestore di memoria avvolto, conteggio per thread); limite di output.
- Intestazioni, redirect e cookie rifiutano ritorni a capo e nomi non validi.
- `pspd`: percorso reale con `realpath` (i collegamenti simbolici verso l'esterno danno 404); `--dev` per
  mostrare gli errori al client; `--time-limit`, `--memory-limit`.
- Pagine d'esempio `saluto.psp`, `esci.psp`, `prove/ciclo-infinito.psp`, `prove/troppa-memoria.psp`.
- Test: da 27 a 39, tutti verdi. Dal vivo: form, sessione, redirect, limiti, 120 pagine-bomba senza crescita
  di memoria; `index.psp` 4758 richieste/s (`ab -c 8`).
- Inciampi: `RunError(203)` dentro il gestore di memoria termina il processo invece di sollevare
  un'eccezione → sostituito con l'eccezione dedicata `EPspMemoryLimit`.

### Traduttore, motore, cache, server (passi 3 e 4)
- Deciso il formato: `<% %>` istruzioni nude, `<%= %>` espressione, `<%! %>` dichiarazioni; variabili valide
  per tutta la pagina.
- `psptranslate.pas`: la pagina diventa un solo script, con mappa riga/colonna script → pagina.
- `pspengine.pas`: compilazione, cache per data di modifica al nanosecondo e dimensione, esecuzione con
  contesto per richiesta, errori riportati alla pagina.
- `pspd.pas`: server fcl-web su 127.0.0.1, solo file `.psp` sotto la radice.
- `tests/psptests.pas` (fpcunit, 27 test), `build.sh`, pagine d'esempio in `www/`.
- Misure: 4386 richieste/s con cache, 1314 senza.
- Scoperte: in Pascal Script `/` fra interi è divisione intera; una funzione e l'unità che la contiene non
  possono chiamarsi allo stesso modo (`PspTranslate` → `PspTranslatePage`); `TFPHashObjectList` ha chiavi di
  al più 255 caratteri → usata `TFPObjectHashTable`.

### Esperimenti preliminari (passi 1 e 2)
- Clonato `remobjects/pascalscript` in `~/.cache/psp/pascalscript` (commit `20c4c18`).
- `experiments/01-hello`: Pascal Script gira con FPC 3.2.3 x86-64 dopo
  `patches/0001-fpc-3.2-x86_64-build.patch` (3 righe). Limiti trovati: `Extended` nelle funzioni dell'ospite
  dà `NaN`; gestori di eventi dello script non disponibili a 64 bit; le funzioni predefinite non vanno
  ridefinite con lo stesso nome.
- `experiments/02-leak`: nessuna perdita di memoria su 2000 cicli compila/esegui (`heaptrc`); 0,78 ms a ciclo
  ricompilando, 0,40 ms riusando il bytecode.
- `experiments/03-httpd`: server fcl-web minimo che risponde «hello».
- Verificati: manutenzione del repository (attivo, ultimo commit 2026-10-28), fcl-web sui sorgenti locali,
  assenza di progetti equivalenti mantenuti (Brook Server Pages abbandonato nel 2014).
- Decisione: le pagine devono poter cambiare a server acceso → Pascal Script.

### Ambiente
- `/tmp`: cancellati 2224 file `tmp-*.xpi` e 4 cartelle `Test…InFirefox…` (da 17 a 9,7 GB su 25 di quota).
  I file `gopress-*` non si toccano: quel progetto è in corso con un altro agente.

## Nota di avvio (2026-12-07)

Sezioni della nota di progetto iniziale, spostate qui il 2026-12-08 quando tutte le decisioni erano prese e
i passi fatti. Testo originale, con le revisioni già annotate allora.

### La decisione da prendere per prima

**Le pagine devono poter cambiare a server acceso, senza ricompilare?**

- **No** (le pagine le scrive solo chi sviluppa): lo scripting non serve. fcl-web ha già i template e il codice
  resta Pascal compilato — più veloce, controllato dal compilatore, niente interprete da mettere in sicurezza.
- **Sì** (pagine modificabili al volo, o scritte da altri): Pascal Script si giustifica, e il progetto è quello
  descritto sotto.

### Architettura proposta (da validare)

- **Server**: fcl-web, parte di Free Pascal. Niente Web Broker. La proposta iniziale era «server HTTP
  incorporato per lo sviluppo, FastCGI in produzione»; **rivista il 2026-12-07**: il FastCGI di fcl-web serve
  una richiesta alla volta, quindi in produzione si usa il server HTTP incorporato (`pspd`) dietro nginx come
  proxy. Un solo processo serve tutto il sito: per scalare su più processi serve prima un deposito condiviso
  per sessioni e `Application`.
- **Pagine**: file `.psp`, HTML con blocchi `<% … %>`. Da decidere subito: un blocco è un programma completo
  (`begin … end.`, come nell'originale) o le istruzioni nude; se serve una forma breve `<%= espressione %>`;
  se le variabili sopravvivono da un blocco all'altro della stessa pagina (nell'originale no: ogni blocco è
  compilato a sé).
- **Cache**: la pagina si traduce e si compila una volta, e si ricompila solo quando il file cambia. È la
  correzione del difetto principale dell'originale. Conviene tradurre l'intera pagina in **un solo** script
  (l'HTML diventa chiamate a `Write`) invece di compilare blocco per blocco.
- **API offerta allo script**: solo ciò che l'ospite registra — `Write`, parametri della richiesta, intestazioni,
  cookie, sessione. Pascal Script non vede altro.
- **Errori**: un errore di compilazione o di esecuzione di uno script deve indicare file `.psp`, riga e colonna
  della pagina, non dello script tradotto.

### Sicurezza — da fissare prima di scrivere codice

- Uno script in una pagina è **codice eseguito sul server**. Per default lo script non deve poter toccare file
  system, processi o rete: si registra una funzione solo quando serve, e mai le unità di sistema in blocco.
- Chi può scrivere o modificare una pagina `.psp` può eseguire codice: i permessi sulla cartella delle pagine
  sono parte della sicurezza.
- Tutto ciò che arriva dalla richiesta e finisce nell'HTML va codificato. **Non avviene per default**: per
  fedeltà ad ASP `<%= %>` non codifica (decisione del 2026-12-07), quindi tocca a chi scrive la pagina usare
  `Server.HTMLEncode`.
- Limite di tempo e di memoria per script, per non bloccare il server con un ciclo infinito.
- Niente percorsi di pagina presi dall'URL senza canonicalizzazione (path traversal).

### Primi passi suggeriti

1. Clonare `remobjects/pascalscript` e compilare con FPC un programma minimo che esegue
   `begin Write('ok'); end.` — verifica che l'interprete funzioni su questa macchina.
2. Un server fcl-web minimo che risponde «hello» su una porta locale.
3. Unire i due: una pagina `.psp` con un blocco, tradotta, compilata, eseguita, servita.
4. Cache per data di modifica del file; misura del tempo per richiesta con e senza cache.
5. Solo dopo: API della richiesta, sessione, codifica dell'output, limiti.

### Che cosa è stato verificato leggendo le fonti (2026-12-07)

I collegamenti sono in `FONTI.md`.

**L'articolo «Pascal Server Pages»**
- È una prova di concetto del dicembre 2011, non una libreria: un'applicazione Web Broker per **Delphi XE2**.
  Free Pascal vi compare solo come possibilità futura.
- Meccanismo: legge un file modello, trova i blocchi con la regex `\<\%(.)*?\%\>`, compila ciascuno con
  `TPSPascalCompiler`, lo esegue con `TPSExec`, sostituisce il blocco con l'output accumulato in una stringa
  globale. Esempio di blocco: `<% begin Write('Hello World'); end. %>`.
- Difetto noto: **ricompila la pagina a ogni richiesta** (lo dicono i commenti, l'autore concorda).
- Sorgenti in uno zip su Google Sites, **senza licenza dichiarata** e senza repository: non si riusano.
- Un commentatore (2013) parlava di portare l'idea nel framework Brook come «BSP»; nessun rilascio risulta
  dai commenti.

**Pascal Script (repository di RemObjects)**
- Interprete incorporabile di un sottoinsieme di Object Pascal (unità `uPSCompiler`, `uPSRuntime`, …). L'uso
  più noto è la sezione `[Code]` di Inno Setup.
- Licenza propria, «tipo BSD»: uso e ridistribuzione permessi, con l'obbligo di una riga di attribuzione
  visibile nell'about o nella documentazione del programma.
- Repository: 719 commit, 52 issue e 36 pull request aperte. **La data dell'ultimo commit non è stata letta.**

**Wiki di Free Pascal (pagine «Pascal Script» e «Pascal Script Examples»)**
- Dichiara il supporto a FPC e Lazarus su macOS, Windows, Linux, x86 a 32 e 64 bit, PowerPC, ARM; nelle versioni
  recenti di Lazarus è un componente standard.
- La pagina è ferma al 2019 e si contraddice («limitato a Intel 32 bit», «Status: Beta», sezioni «TODO»).
- Limiti citati: le classi dell'ospite si usano negli script ma **non si dichiarano classi dentro uno script**;
  l'installazione del pacchetto Lazarus può fallire su due righe di `uPSR_forms.pas`.
- Nessun accenno a usi web.

### Verifiche dell'esperimento 1 e scelte iniziali (2026-12-07)

I limiti e i difetti ancora validi sono riassunti in `pascalscript.md`; qui il testo completo, con i numeri
di allora.

Sorgenti: `experiments/01-hello/hello.pas`. Clone di Pascal Script in `~/.cache/psp/pascalscript`, build in
`~/.cache/psp/build`.

- **Pascal Script gira con FPC 3.2.3 su Linux x86-64**, ma il ramo principale (commit `20c4c18`, 2026-10-28)
  **non compila senza patch**: `patches/0001-fpc-3.2-x86_64-build.patch` (3 righe in `uPSRuntime.pas`:
  `Inc`/`Dec` su `Variant`, introdotti a maggio 2026, e una dichiarazione di `ResultAsRegister` in interfaccia
  senza implementazione su FPC a 64 bit). La copia inclusa in Lazarus 4.8
  (`/usr/lib64/lazarus/components/PascalScript/Source`) compila senza patch e dà gli stessi risultati.
- Provato e funzionante: funzioni dell'ospite con parametri e risultati `string`, `Integer`, `Double`, `Single`;
  funzioni, record, array dinamici e `try/except` dentro lo script; errori di compilazione con riga e colonna;
  una funzione non registrata (`DeleteFile`) è «Unknown identifier».
- **Difetti di fcl-web 3.2.3 aggirati** (in `pspd.pas`, `pspfcgi.pas`, `pspserve.pas`, con il motivo nel
  codice): `Application.Terminate` non sblocca la `accept` se `localhost` si risolve in `::1`; una `accept`
  interrotta da un segnale fa riaprire il socket; il FastCGI scrive l'indirizzo di ascolto con i byte
  invertiti (bind fallisce) e serve una sola connessione alla volta; SQLdb non regge la creazione di
  connessioni da più thread insieme, ricodifica i parametri di testo come Latin-1 e con MySQL incolla i
  testi a 16 bit nell'istruzione senza escape; il corpo della risposta, tenuto come elenco di righe, perde
  i `CR LF` e guadagna un a-capo finale; i file temporanei degli upload non
  vengono cancellati e hanno nomi prevedibili in `/tmp`.
- **Limiti trovati su x86-64**:
  - le funzioni d'appoggio di una proprietà (`RegisterPropertyHelper`) vanno registrate subito dopo la
    `Add2` della loro classe, altrimenti il bytecode non si carica («Cannot Import …»);
  - `PadL`, `PadR`, `PadZ` predefinite danno risultati sbagliati: non usarle;
  - una funzione dell'ospite con parametro o risultato `Extended` riceve/restituisce `NaN`: nelle funzioni
    registrate usare `Double`;
  - le procedure dello script non si possono usare come gestori di eventi dell'ospite
    (`MyAllMethodsHandler` è vuoto su FPC a 64 bit). Chiamare una procedura dello script dall'ospite resta
    possibile;
  - l'interprete registra da sé una trentina di funzioni (`IntToStr`, `FloatToStr`, `Copy`, `Pos`, `Trim`,
    `StrToInt`, …, nessuna tocca file, processi o rete): una funzione dell'ospite con lo stesso nome non le
    sostituisce in modo affidabile, quindi i nomi vanno tenuti distinti.
- **Sorgente scelta (deciso il 2026-12-07)**: il clone di RemObjects al commit `20c4c18` con la nostra patch.
  La copia di Lazarus resta un secondo riferimento per capire se un difetto è nostro o dell'interprete:
  `PASCALSCRIPT_SRC=/usr/lib64/lazarus/components/PascalScript/Source ./build.sh` (39 test verdi anche lì).
  A monte le stesse correzioni sono nelle pull request aperte #313 e #324: quando una entra, la patch non
  serve più.
- **Pull request #324 provata il 2026-12-07** (albero in `~/.cache/psp/pascalscript-pr324`): compila senza
  patch, 39 test verdi, e corregge sia `Extended` sia i gestori di eventi su x86-64. Per riprovarla:
  `PASCALSCRIPT_SRC=~/.cache/psp/pascalscript-pr324/Source PSP_BUILD=~/.cache/psp/build/main-pr324 ./build.sh`.
  Non adottata finché non viene accettata a monte.
- **Manutenzione del repository**: attivo. 719 commit, ultimo il 2026-10-28, 152 commit nel 2026. Fra le issue
  aperte toccano FPC: #296 (`array of const` a 64 bit), #198 (risultato array dinamico → AV), #154 (costruttori
  di classi dallo script, FPC 3), #150 (open array su x64), #88 (`TFileStream`). Nessuna riguarda l'uso previsto
  qui (funzioni semplici con stringhe e numeri).
- **fcl-web** (letto in `/usr/share/fpcsrc/packages/fcl-web`, unità compilate presenti in
  `/usr/lib64/fpc/3.2.3/units/x86_64-linux/fcl-web`): confermati il server HTTP incorporato (`fphttpapp`,
  `fphttpserver`), FastCGI (`fpfcgi`, `custfcgi`), il routing (`httproute`), le sessioni (`websession`,
  `iniwebsession`). I template (`fptemplate`, in fcl-base) fanno solo sostituzione di tag: niente codice.
- **Esiste già qualcosa di equivalente?** No, nulla di mantenuto e compatibile con FPC è stato trovato.
  - Brook Server Pages (BSP) è esistito, costruito proprio su Pascal Script, ed è stato abbandonato: a
    dicembre 2014 il manutentore di Brook scriveva di aspettare la correzione di una perdita di memoria in
    Pascal Script (issue #61 di `remobjects/pascalscript`, oggi chiusa; messaggio in `FONTI.md`). Il README attuale di Brook
    non cita pagine server né scripting. Non è stata fatta una ricerca nel codice dei repository di Brook.
  - Powtils/PWU (erede del vecchio «Pascal Server Pages») produce eseguibili CGI compilati; Fano ha viste
    compilate con segnaposto; mORMot 2 ha solo Mustache; DWScript ha come piattaforma Delphi e non dichiara il
    supporto a FPC.
- **Perdite di memoria** (`experiments/02-leak/leak.pas`, con `heaptrc`): nessuna. 2000 cicli di compilazione
  ed esecuzione di uno script con record, array dinamici, stringhe e un'eccezione catturata: 0 blocchi non
  liberati. Il problema che fermò BSP nel 2014 non si ripresenta in questo uso.
- **Tempi** (stesso script, build `-O2`, 20 000 cicli): circa 0,78 ms con ricompilazione a ogni giro, 0,40 ms
  riusando il bytecode. La compilazione pesa quindi metà del totale; dove vada il tempo dell'esecuzione
  (creazione di `TPSExec`, `LoadData`, lo script stesso) non è stato misurato.
- **Server fcl-web minimo** (`experiments/03-httpd/httpd.pas`): `fphttpapp` + `httproute`, in ascolto su
  127.0.0.1, risponde 200 «hello» su `/` e 404 altrove. Passo 2 fatto.
- **Decisione presa**: le pagine devono poter cambiare a server acceso → si usa Pascal Script.

### Riepilogo della sessione 1 (2026-12-07/08)

- [x] Esperimenti di fattibilità; traduttore, motore con cache, server `pspd`; oggetti in stile ASP; limiti.
- [x] Piano in cinque blocchi (A–E): robustezza, file statici, inclusioni e oggetti, messa in servizio
      dietro nginx, integrazione continua.
- [x] Upload di file (`Request.SaveFile`, `Response.SendFile`, `--uploads`).
- [x] Accesso ai dati su SQLite (oggetto `DB`, `--db`), solo query parametrizzate.
- [x] `Session`/`Application` con valori tipizzati; `global.psp`.
- [x] `Response.Flush`; PostgreSQL e MySQL/MariaDB con riuso delle connessioni (richiesti dall'utente).
- [x] `libmysqlclient`, TLS e socket Unix verso la base (richiesti dall'utente).
- [x] Deciso dall'utente: il progetto resta riservato e la licenza è rinviata; il plugin Active Mind supporta
      già i file `.psp`.
