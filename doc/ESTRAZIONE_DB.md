# La libreria di accesso ai dati: basedb

Aggiornato il 2026-12-13. I driver delle basi di dati (SQLite, PostgreSQL, MySQL/MariaDB) non stanno nel motore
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
  italiani di sempre (quelli che `confronta.sh` pretende), perché li ricompone `pspdb.pas`: gli indirizzi sbagliati
  da `EDbAddress` (`Problem`, `Detail`), la libreria client che manca da `EDbLibrary`, «(stato SQL …)» e
  «(errore MySQL …)» con `PspDbText`. Chi legge lo stato o il numero da un messaggio visto dalle pagine usa
  `PspDbSqlState` e `PspDbMysqlCode` (così fa `pspdao`). Un messaggio nuovo della libreria che una pagina può
  vedere va aggiunto a `PspDbText`, altrimenti esce in inglese.
- **Errori**: ciò che viene dalla base esce dal motore come `EPspDbError`, anche dove prima usciva l'eccezione
  del driver (`Next`, transazioni): stesso messaggio, classe diversa.

## Resta da fare

1. Pubblicazione sul registro PasBuild (`pasbuild publish`): dopo, e con l'OK dell'utente. Un pacchetto pubblico
   vorrebbe una release di Blaise, non la v0.17.0-SNAPSHOT fissata oggi.
2. Numeri in due copie: `pspscript.pas` (`PspParseFloat`, `PspParseInteger`) e `pspnumber.pas`
   (`PspGeneralText`) restano nel motore e sono copiati in `basedb.values`. Decidere se il motore usa quelli
   della libreria.
3. Da decidere: se `pspdao` entra nella libreria; un pool che tenga anche SQLite;
   `BindBlob`.
4. Dopo: migrazioni dello schema; componenti legati ai dati per BlaiseUI; più avanti, e solo se serve, il
   protocollo di PostgreSQL in Pascal puro per togliere `libpq`.

## Come si controlla

- La libreria: `PASBUILD=… BLAISE=… build.sh` nella sua cartella, con `BASEDB_TEST_PG`, `BASEDB_TEST_MYSQL`,
  `BASEDB_TEST_MYSQL8` impostate: attesi 27 test (senza, i server non sono provati).
- Il motore: `./build.sh` (200 test), `./prova.sh`, `./confronta.sh` con `PSP_TEST_*` impostate.
