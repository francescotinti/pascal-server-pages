# La libreria di accesso ai dati: basedb

Aggiornato il 2026-12-22 (in fondo: la seconda libreria, `migrationsdb`, e la terza, `authdb`). I driver delle basi di dati (SQLite, PostgreSQL, MySQL/MariaDB) non stanno nel motore
(`motore/src/main/pascal`): stanno in **`basedb`**, un progetto PasBuild a sé con un repository suo,
https://github.com/francescotinti/basedb (pubblico dal 2026-12-13; in locale `/home/francesco/IdeaProjects/basedb`).
Non è ancora sul registro PasBuild.

## Perché

Blaise non ha accesso alle basi di dati, né nella stdlib né nei repository dell'autore. Estratti, i driver
servono a qualsiasi programma Blaise e sono la base per componenti legati ai dati su BlaiseUI. Il nome non
contiene «blaise» per scelta dell'utente: non deve occupare il posto di una libreria ufficiale.

## Che cosa sta dove

| Nella libreria (`basedb.*`) | Viene da |
|---|---|
| `basedb.driver` | `pspdbdriver.pas` |
| `basedb.sqlite`, `basedb.postgres`, `basedb.mysql` | `pspsqlite.pas`, `psppg.pas`, `pspmysql.pas` |
| `basedb.values`: `DbFloatText`, `DbParseFloat`, `DbParseInteger`, `DbParseIsoMoment` | copie di `pspnumber.pas`, `pspscript.pas`, `pspdb.pas` |
| Date di Blaise (`DateUtils`): `BindDate`, `BindTime`, `BindDateTime`, `AsDate`, `AsTime`, `AsDateTime`, `DateOf`, `TimeOf`, `DateTimeOf`, e per un `TInstant` `BindInstant`, `AsInstant`, `InstantOf`, su `TDbStatement`; `DbParseIsoDateTime` in `basedb.values`; `BindMoment` nell'interfaccia dei driver | nuove (2026-12-19): PostgreSQL riceve il parametro col suo tipo, le altre il testo ISO; la lettura è a numeri interi |
| `basedb.target`: `TDbTarget`, `DbParseTarget`, `DbEnvironment` | `PspParseDbTarget` di `pspdb.pas` |
| `basedb.connection`: `TDbConnection`, `TDbStatement`, `TDbPool`, `EDbError`, `EDbUsage` | disegnate nuove sul corpo di `NeedConn`, sulle transazioni e sulle connessioni tenute da parte di `pspdb.pas` |
| `basedb.lock`: `TDbLock` | `psplock.pas` |

Nel motore restano `TPspDbRegistry` (i nomi delle basi), `TPspDbStatement` e `TPspDbSession`, più sottili,
sopra le classi della libreria, con ciò che è delle pagine: il divieto dell'apice, l'errore di SQL consegnato
quando si esegue, i tipi e i formati di SQLdb (`PspFieldKindOf`, taglio a 32 bit), le 32 istruzioni, la parola
d'ordine da `PSP_DB_<NOME>_PASSWORD`, i messaggi `DB.…`. `psplock.pas` è `TDbLock` col nome di prima.

## Come si collega

- Il `project.xml` di ogni modulo (`motore`, `pspd`, `tools/pspbeans`, i siti di `examples/`) dichiara la dipendenza
  `basedb` `0.1.0-SNAPSHOT`.
- `toolchain.version` fissa il commit (`BASEDB_COMMIT`); `toolchain.sh` lo clona in
  `~/.cache/psp/basedb` e installa la libreria nel deposito locale di PasBuild (`~/.pasbuild/repository`).
  Per lavorare sulla libreria: `BASEDB_SRC=/home/francesco/IdeaProjects/basedb` davanti ai comandi di build;
  finito, push della libreria e `BASEDB_COMMIT` nuovo qui, nello stesso commit che ne ha bisogno.

## Scelte da ricordare

- **Tempo massimo su SQLite**: nella libreria riparte a ogni istruzione (`DeadlinePerStatement`, vero); il
  motore lo mette a falso, così per le pagine si conta dal primo uso della base nella pagina, come prima. Passare al conteggio per istruzione nelle pagine è una decisione dell'utente.
- **Lingua**: nella libreria commenti, documenti e messaggi d'errore sono in inglese. Le pagine vedono i testi
  italiani di sempre (quelli che `server.snapshots.pas` pretende), perché li ricompone `pspdb.pas`: gli indirizzi sbagliati
  da `EDbAddress` (`Problem`, `Detail`), la libreria client che manca da `EDbLibrary`, «(stato SQL …)» e
  «(errore MySQL …)» con `PspDbText`. Chi legge lo stato o il numero da un messaggio visto dalle pagine usa
  `PspDbSqlState` e `PspDbMysqlCode` (così fa `pspdao`). Un messaggio nuovo della libreria che una pagina può
  vedere va aggiunto a `PspDbText`, altrimenti esce in inglese.
- **Errori**: ciò che viene dalla base esce dal motore come `EPspDbError`, anche dove prima usciva l'eccezione
  del driver (`Next`, transazioni): stesso messaggio, classe diversa.

## Resta da fare

1. Pubblicazione sul registro PasBuild (`pasbuild publish`): dopo, e con l'OK dell'utente. Un pacchetto pubblico
   vorrebbe una release di Blaise: dal 2026-12-23 è fissata la v0.17.0.
2. Numeri in due copie: `pspscript.pas` (`PspParseFloat`, `PspParseInteger`) e `pspnumber.pas`
   (`PspGeneralText`) restano nel motore e sono copiati in `basedb.values`. Decidere se il motore usa quelli
   della libreria.
3. Da decidere: se `pspdao` entra nella libreria; un pool che tenga anche SQLite;
   `BindBlob`.
4. Dopo: componenti legati ai dati per BlaiseUI; più avanti, e solo se serve, il
   protocollo di PostgreSQL in Pascal puro per togliere `libpq`.

## La seconda libreria: migrationsdb

Dal 2026-12-21 anche le migrazioni dello schema sono una libreria a sé, **`migrationsdb`**
(https://github.com/francescotinti/migrationsdb, pubblica, MIT, in inglese; in locale
`/home/francesco/IdeaProjects/migrationsdb`), sopra `basedb`. Si collega come `basedb`: dipendenza
`migrationsdb` `0.1.0-SNAPSHOT` nel `project.xml` di ogni modulo, `MIGRATIONSDB_COMMIT` in
`toolchain.version`, `MIGRATIONSDB_SRC` per lavorarci.

| Nella libreria | Viene da |
|---|---|
| `migrationsdb.script`: `MigrationSplitSql`, `MigrationConditionOf` | `PspSplitSql`, `PspMigrationConditionOf` di `pspmigrate.pas` |
| `migrationsdb.migrator`: `TMigrator` (`Plan`, `Apply`, `AddStep`, `AddRunner`), `TMigration`, `TMigrationStep`, `TMigrationRunner`, `EMigration` | `TPspMigrator` e i suoi tipi |

Che cosa è cambiato passando nella libreria:

- **La connessione è di chi chiama** (`TMigrator.Create(Connection, Folder, TableName)`): la libreria non
  conosce `--db` né le parole d'ordine. Il **nome della tabella** è un parametro (predefinita
  `schema_migrations`; il motore passa `psp_migrations`): entra nel testo dell'SQL, quindi è accettato solo
  se è un identificatore.
- **I passi in codice** si danno al migratore (`AddStep`), non a un registro globale: quello, per nome della
  base, resta nel motore (`PspAddMigrationStep`).
- **I file `.psp`** sono un caso di una cosa più generale: `AddRunner('.estensione', Esecutore)`. Senza
  esecutore un file con un'altra estensione non è una migrazione (viene ignorato); il motore registra
  sempre `.psp`, e se non ha l'interprete a disposizione il file fallisce quando tocca a lui.
- **Gli errori** sono `EMigration` con le parti (`Fault`, `Database`, `Name`, `Version`, `Place`, `Line`,
  `Aftermath`, `Detail`) e un messaggio inglese: il motore compone l'italiano dalle parti
  (`PspMigrationText`), senza tradurre frasi. I pochi testi fissi che arrivano in `Detail` sono in
  `PspDbText`.
- **Il registro**: `Apply` dà le migrazioni applicate (`Skipped` per quelle solo registrate), non righe di
  testo.
- Un passo compilato risulta `code` nella colonna dell'impronta (era `codice` per un giorno: nessuna base
  vera lo aveva).

Resta da fare, con l'OK dell'utente: il registro PasBuild, come per `basedb`. Da decidere: il blocco fra due
programmi che partono insieme (oggi il secondo fallisce sulla riga del primo e riparte).

## La terza libreria: authdb

Dal 2026-12-22 l'autenticazione ha la sua libreria, **`authdb`**
(https://github.com/francescotinti/authdb, pubblica, MIT, in inglese; in locale
`/home/francesco/IdeaProjects/authdb`). Si collega come le altre due: dipendenza `authdb`
`0.1.0-SNAPSHOT` nel `project.xml` di ogni modulo, `AUTHDB_COMMIT` in `toolchain.version`,
`AUTHDB_SRC` per lavorarci. Di `basedb` usa le connessioni (`TDbConnection`) e il mutex.

| Nella libreria | Nel motore, sopra di lei |
|---|---|
| `authdb.password`: `PasswordHash`, `PasswordCheck`, `AuthRandomToken`, `AuthTokenHash`, `AuthHmacSha1`, `AuthPbkdf2Sha1`, `EPassword` | `psppassword.pas`: gli stessi coi nomi `Psp…`, `PspPasswordText` |
| `authdb.totp`: `TotpCode`, `TotpMatch`, `TotpNewSecret`, `TotpUri`, `TotpBackupCode`, Base32 | `psptotp.pas`: gli stessi coi nomi `Psp…` |
| `authdb.jwt`: `JwtRead`, `TJwt`, `JwtSignedRs256`, `TJwtProblem` | `pspjwt.pas`: `PspJwtRead` col motivo in italiano, `TPspJwt` |
| `authdb.oidc`: `TOidcClient`, `TOidcClaims`, `EOidc` (con `Fault`, `Request`, `Detail`…) | `pspoidc.pas`: `TPspOidcClient` (deriva da quello della libreria e ne riscrive `ErrorText` in italiano), `PspOidcText` |
| `authdb.tokens`: `TTokenStore`, `TToken` (token personali: `Issue`, `Find`, `Touch`, `List`, `Revoke`, `Purge`) | `pspauth.pas`: `IssueToken`, `Tokens`, `RevokeToken`… di `TPspAuth`; `TPspToken`; `PspTokenStore` (tabella `psp_tokens`) |
| `authdb.once`: `TOnceStore` (valori monouso: `Issue`, `Peek`, `Consume`, `Drop`) | `pspauth.pas`: `IssueOnce`, `PeekOnce`, `ConsumeOnce`, `DropOnce`; `PspOnceStore` (tabella `psp_once`) |
| `authdb.secondfactor`: `TSecondFactorStore` (segreto e codici di riserva: `Start`, `Confirm`, `Verify`, `Disable`) | `pspauth.pas`: `TotpBegin`, `TotpConfirm`, `LoginCode`…; `PspSecondFactorStore` (tabelle `psp_totp`, `psp_totp_codes`) |
| `authdb.store`: `EAuthStore` (con `Fault`, `Detail`) | `pspauth.pas`: `PspStoreText` |

Gli errori della libreria sono in inglese e portano le parti (`Fault`…): il testo italiano lo compone
il motore, come per `migrationsdb`. Un messaggio nuovo della libreria va quindi aggiunto anche in
`PspPasswordText`, `PspJwtProblemText`, `PspOidcText` o `PspStoreText`.

**I depositi** (dal 2026-12-22, tappa L2) non tengono una connessione né un orologio: ogni chiamata
riceve la connessione di `basedb` su cui lavorare e l'ora in secondi dal 1970. Il motore dà loro la
connessione della pagina (`TPspDbSession.Connection`, che resta della pagina: stessa transazione,
chiusa a fine richiesta) e l'ora sua; i nomi delle tabelle (`psp_…`) li sceglie il motore quando
crea i tre depositi, condivisi fra le richieste. Un errore della base esce dalla libreria com'è
(`EDbError`) e `pspauth.pas` lo rende `EPspDbError` col testo di `PspDbText`, come faceva
un'istruzione di pagina.

Restano nel motore: `TPspAuth` (chi è entrato, la sessione, i limiti ai tentativi, i ganci del sito),
le regole `<protect>`, il dispatcher, le migrazioni compilate che creano le tabelle, il codice QR.
Il fornitore OpenID finto (`tools/fornitore_finto.py`) e la prova in rete (`PSP_TEST_OIDC`) sono
qui, non nella libreria.

## La quinta libreria: validator

Dal 2026-12-23 i controlli sui valori hanno la loro libreria, **`validator`**
(https://github.com/francescotinti/validator, pubblica, MIT, in inglese; in locale
`/home/francesco/IdeaProjects/validator`), sul modello delle `routines` di Apache Commons Validator. Non ha
dipendenze (non tocca i dati) e si collega come le altre: dipendenza `validator` nei `project.xml`,
`VALIDATOR_COMMIT` in `toolchain.version`, `VALIDATOR_SRC` per lavorarci. È nata come modulo a sé, non
estratta dal motore. Stato e uso nel motore: `doc/TECNICO.md`, «Controlli sui valori».

## La quarta libreria: logkit

Dal 2026-12-22 i registri hanno la loro libreria, **`logkit`** (https://github.com/francescotinti/logkit,
pubblica, MIT, in inglese; in locale `/home/francesco/IdeaProjects/logkit`), ispirata a log4j. Non ha
dipendenze (nemmeno `basedb`: non tocca i dati) e si collega come le altre: dipendenza `logkit`
`0.1.0-SNAPSHOT` nel `project.xml` di ogni modulo, `LOGKIT_COMMIT` in `toolchain.version`, `LOGKIT_SRC`
per lavorarci.

| Nella libreria | Che cosa |
|---|---|
| `logkit.event` | livelli (`TRACE`…`FATAL`, `OFF`), l'evento (`TLogEvent`) |
| `logkit.logger` | `TLogger` (gerarchia per nome, livello ereditato, additività), `TLogRepository`, `GetLogger` |
| `logkit.appender` | `TConsoleAppender`, `TFileAppender`, `TRollingFileAppender` (dimensione, giorno o periodo, quanti tenerne, `UsePattern` per cartella e nome dei file messi da parte), `TMemoryAppender`; soglia per appender |
| `logkit.async` | `TAsyncAppender`: una coda limitata e un thread suo davanti ad altri appender (attesa o scarto contato, coda scritta alla chiusura); `LogAsyncDiscarded` |
| `logkit.gzip` | `LogGzipFile`, `TLogCompressor`: i file messi da parte compressi in un thread suo (un modello che finisce in `.gz`), col Deflate della libreria di Blaise |
| `logkit.socket` | `TSocketAppender`: ogni riga a un'altra macchina, in TCP, UDP o TLS (`TLogConnection`; OpenSSL se c'è, altrimenti il TLS 1.3 di Blaise) (nessuna connessione alla creazione, attesa fra i tentativi, tempi massimi, righe non partite contate) |
| `logkit.syslog` | `TSyslogLayout`: i messaggi di syslog, RFC 5424 e BSD (priorità, macchina, programma, processo, contesto come dati strutturati); con `TSocketAppender` è il tipo `Syslog` |
| `logkit.http` | `THttpAppender`: le righe a un raccoglitore HTTP, una per richiesta o a gruppi (NDJSON), `https` compreso; sopra `TLogConnection` |
| `logkit.database` | `TDatabaseAppender`: ogni riga dei registri una riga di una tabella (colonne da modelli o il momento dell'evento, valori sempre come parametri, righe a gruppi, pausa dopo un errore); chi scrive è un `TLogRowWriter` del programma (`LogDatabaseUse`), nel motore `psplogdb` sopra `basedb` |
| `logkit.mail` | `TMailAppender`: una posta per un errore (oggetto da modello, righe precedenti, errori ripetuti riassunti, tetto all'ora); chi spedisce è un `TLogMailSender` del programma (`LogMailUse`), nel motore `pspmail` |
| `logkit.layout`, `logkit.json` | `TPatternLayout` (`%d %-5p %c - %m%n`, `%X{chiave}`), `TJsonLayout` |
| `logkit.context` | `TLogContext` e `TBoundLogger`: i valori che ogni riga di una richiesta porta (non legati al thread: una fibra può riprendere su un altro) |
| `logkit.config` | `LogConfigure`, `TLogConfigFile`: il formato `.properties` di log4j2, con la rilettura |

Nel motore lo strato sopra è `psplog.pas` (nomi dei logger `psp.…`, la disposizione predefinita, `--log`,
`--log-config`, SIGHUP, l'identificativo delle richieste): `doc/TECNICO.md`, «Registri». A differenza
delle altre tre, gli errori del file di configurazione (`ELogConfig`: `Line`, `Problem`) portano un
testo inglese e non delle parti: il motore mette in italiano solo la cornice («--log-config: FILE, riga N:»).
La libreria non ha una CI sua.

## Come si controlla

- `authdb`: `PASBUILD=… BLAISE=… build.sh` nella sua cartella, con `AUTHDB_TEST_PG`, `AUTHDB_TEST_MYSQL`,
  `AUTHDB_TEST_MYSQL8`: attesi 20 test (senza le variabili i depositi sono provati solo su SQLite).

- `migrationsdb`: `PASBUILD=… BLAISE=… build.sh` nella sua cartella, con `MIGRATIONSDB_TEST_PG`,
  `MIGRATIONSDB_TEST_MYSQL`, `MIGRATIONSDB_TEST_MYSQL8`: attesi 15 test (`basedb` già installata nel
  deposito locale di PasBuild: lo fa `toolchain.sh`).

- La libreria: `PASBUILD=… BLAISE=… build.sh` nella sua cartella, con `BASEDB_TEST_PG`, `BASEDB_TEST_MYSQL`,
  `BASEDB_TEST_MYSQL8` impostate: attesi 28 test (senza, i server non sono provati).
- Il motore: `./build.sh` (204 test), `./build.sh livetest`, `./build.sh snapshot` con `PSP_TEST_*` impostate.
