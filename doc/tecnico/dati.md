# Dati (`pspdb.pas` e la libreria `basedb`)

[English](../en/technical/data.md) · **Italiano**

Fa parte di [`TECNICO.md`](../TECNICO.md).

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
annulla. Per il motore (non per le pagine) `TPspDbSession.BeginReadOnly` apre una transazione di sola lettura
(`BeginReadOnly` di `basedb`): lì `Execute` è rifiutata, dal motore e dalla base; la usa
`[Transactional('read-only')]`. `Suspend` mette da parte la connessione di una base con la sua transazione
aperta (e gli oggetti seguiti dall'ORM), e fino a `Resume` la sessione lavora su un'altra connessione alla
stessa base: è `[Transactional('requires-new')]`; una messa da parte e mai ripresa torna al deposito a fine
pagina, annullata. `DB.Prepare` tiene un'istruzione alla volta (una nuova chiude la precedente); `DB.Query` ne dà altre
(al più 32 aperte per pagina) sulla stessa connessione e transazione. `DB.LastId`: `last_insert_rowid()`,
`lastval()`, `last_insert_id()`, ma solo dopo una scrittura di questa pagina su quella connessione: prima
dà 0 (su PostgreSQL un errore), anche se la connessione viene da un'altra pagina. Molti parametri costano poco (un nome si
trova con una mappa): 5 000 valori dopo `in`, 65 ms su SQLite e 30 ms sui server (misura della libreria, 2027-01-01). Assegnare a una variabile `TPspQuery` un valore che non lo è dà errore
eseguendo.

**Tempi**: attesa di 2 secondi se la base SQLite è occupata da un'altra richiesta; un'istruzione è interrotta
dopo 5 secondi, fissi (su SQLite contati dal primo uso della base nella pagina). Le chiavi esterne di SQLite
sono accese.

**I tipi delle colonne sono quelli che dava SQLdb** nella versione per Free Pascal, non quelli del motore:
decide il tipo dichiarato (`integer` a 32 bit, `bigint`, `real`, `boolean`, `date`, `timestamp`,
`numeric`…), e solo dove manca il valore della prima riga. Per questo `Field` di un booleano dà `True`, di
una data `9-12-26`, e `FieldInt` di un `integer` grande lo tronca: le risposte registrate
(`tests/pagine/dati.psp`) lo pretendono.

## Migrazioni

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
  nulla, nemmeno le migrazioni in attesa: guarda la base com'è. Lunghezze, `unique` e
  chiavi esterne ci sono se la mappatura li dichiara (`Length`, `Unique`, `ForeignKey`); un `not null` su una
  colonna aggiunta è una riga di commento `-- …` (in inglese) davanti alla sua istruzione, che dice che cosa
  eseguire quando ogni riga ha un valore. Un vincolo che manca a una colonna che c'è già non è scritto: il
  confronto guarda solo i nomi. Il testo si legge, si corregge (valori predefiniti, indici a scelta,
  `unique` su più colonne: la mappatura non li conosce) e si salva a mano col suo numero nella cartella
  delle migrazioni. Sa solo ciò che dicono le classi: di una tabella usata
  anche da SQL scritto a mano (i `prodotti` della bottega) scrive le sole colonne mappate. Su una base
  che non ha classi conservate è un errore (esito 2).
- **Due programmi che partono insieme sulla stessa base**: il secondo che prova a registrare lo stesso file
  trova la riga del primo, il suo file si annulla e l'avvio fallisce; riparte e trova tutto applicato. Non c'è
  un blocco esplicito.
- **Dove si dichiarano**: nel file del sito, `<migrations db="NOME" path="CARTELLA"/>` (la cartella parte
  da quella del file, se non comincia con una barra): è il modo di bottega e scheletro, e i comandi d'avvio
  non cambiano. Oppure `--migrations` sulla riga di comando. La stessa base in due posti ferma l'avvio,
  prima di applicare qualunque file.
- **Una cartella per server**: i file SQL dipendono dal server (le chiavi che si numerano da sole si scrivono
  in tre modi). Nel file del sito `<migrations db="NOME" driver="postgres" path="CARTELLA"/>` vale solo se la
  base è su quel server; i driver sono `sqlite`, `postgres` e `mysql` (anche per MariaDB), e li dice
  l'indirizzo dato a `--db`. Per una base c'è al più un elemento senza `driver` e uno per driver. Vince
  quello del driver della base; se non c'è, quello senza `driver`; se ci sono solo elementi per altri
  driver l'avvio si ferma e li elenca. A una base si applica sempre una cartella sola, e
  `--migrate-status` guarda la stessa (`MigrationFolderFor` in `pspbean.pas`); `--no-migrate` e `--schema`
  non leggono nessuna cartella. I passi compilati (`PspAddMigrationStep`) valgono per tutti i server: il loro
  numero dev'essere libero in ogni cartella. `--migrations` non ha il driver.
- Nel file di configurazione: sezione `[migrations]`, una riga `nome = cartella` per base; `no-migrate = 1`
  in `[psp]`.

Le idee vengono da openutils-dbmigration (`FONTI.md`): script numerati applicati all'avvio, l'interruttore
per spegnerli, l'istruzione eseguita solo se una domanda dà zero. Diverso da lì: un errore ferma l'avvio
invece di segnare la versione come fatta, e si tiene una riga per file invece di un numero solo.

## SQLite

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

## PostgreSQL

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

## MySQL e MariaDB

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
