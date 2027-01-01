# Data (`pspdb.pas` and the `basedb` library)

**English** · [Italiano](../../tecnico/dati.md)

Part of [`TECHNICAL.md`](../TECHNICAL.md).

The drivers are in the **`basedb`** library, a PasBuild project of its own
(https://github.com/francescotinti/basedb, all in English; the commit used is in `toolchain.version`): the
units `basedb.sqlite`, `basedb.postgres`, `basedb.mysql`, `basedb.driver`, plus `TDbConnection` (opening from an
address, timeout, transactions), `TDbStatement` (parameters by name, rows) and `TDbPool` (connections
kept aside). The `motore` module declares it as a dependency. What belongs to the pages stays in `pspdb.pas`:
the ban on the apostrophe, the SQL error delivered when the statement is executed, the types and formats of the
columns, the 32 statements, the names of the databases, the `DB.…` messages. A new message of the library that a
page can see must be translated in `PspDbText` (`pspdb.pas`), otherwise it comes out in English. What lives where
is in [`ESTRAZIONE_DB.md`](../../ESTRAZIONE_DB.md).

**Databases**, defined at startup with `--db=NOME=…` or in the `[db]` section of the configuration file:

- SQLite: `--db=NOME=FILE`; existing folder, file **outside the root** (created if missing).
- PostgreSQL: `--db=NOME=postgres://utente:parola@host:porta/base`.
- MySQL and MariaDB: `--db=NOME=mysql://…` (or `mariadb://…`).
- At the end of the address: `?socket=/percorso` (Unix socket), `?tls=require`, `?tls=verify&ca=/file`. Without
  `tls=` the connection to MySQL and MariaDB is not encrypted.
- Password: never on the command line in service (`ps` sees it; the server warns) but in the configuration
  file at 600 or, omitted from the address, in `PSP_DB_<NOME>_PASSWORD`. It never appears in error
  messages.

**In the pages**: `DB.Prepare('nome', 'select … where x = :x')`, `DB.Param('x', v)`, then `DB.Execute` or
the loop `while not DB.EOF do … DB.Next`. **A statement with an apostrophe is refused** even if the apostrophe
is a fixed text: values pass only as parameters. Without `BeginTransaction` every `Execute` is committed
at once; at the end of the page (also because of an error) the statements are closed and a transaction left open
is rolled back. For the engine (not for the pages) `TPspDbSession.BeginReadOnly` opens a read-only transaction
(`BeginReadOnly` of `basedb`): there `Execute` is refused, by the engine and by the database; it is used by
`[Transactional('read-only')]`. `Suspend` sets aside the connection of a database with its open transaction
(and the objects followed by the ORM), and until `Resume` the session works on another connection to the same
database: this is `[Transactional('requires-new')]`; one set aside and never resumed goes back to the pool at
the end of the page, rolled back. `DB.Prepare` holds one statement at a time (a new one closes the previous one); `DB.Query` gives
others (at most 32 open per page) on the same connection and transaction. `DB.LastId`: `last_insert_rowid()`,
`lastval()`, `last_insert_id()`, but only after a write of this page on that connection: before that it
gives 0 (on PostgreSQL an error), even when the connection comes from another page. Many parameters cost little (a name is
found through a map): 5,000 values after `in`, 65 ms on SQLite and 30 ms on the servers (measured in the library, 2027-01-01). Assigning to a `TPspQuery` variable a value that is not one gives an error
when running.

**Times**: a wait of 2 seconds if the SQLite database is busy with another request; a statement is interrupted
after 5 seconds, fixed (on SQLite counted from the first use of the database in the page). SQLite's foreign keys
are on.

**The column types are those that SQLdb gave** in the Free Pascal version, not those of the database engine:
the declared type decides (32-bit `integer`, `bigint`, `real`, `boolean`, `date`, `timestamp`,
`numeric`…), and only where it is missing the value of the first row. This is why `Field` of a boolean gives
`True`, of a date `9-12-26`, and `FieldInt` of a large `integer` truncates it: the recorded responses
(`tests/pagine/dati.psp`) demand it.

## Migrations

The work is done by the **`migrationsdb`** library (https://github.com/francescotinti/migrationsdb, a
PasBuild project of its own on top of `basedb`, in English; commit in `toolchain.version`): SQL splitting,
plan, apply, status, steps in code. `pspmigrate.pas` gives it the connection, the `psp_migrations` table,
the steps registered by database name and the runner of `.psp` files, and builds the Italian messages
from the parts of the library's error (`EMigration`).

The schema of a database grows with numbered SQL files in a folder (`--migrations=NAME=FOLDER`):
`001_tables.sql`, `002_indexes.sql`… The name is a number (one to nine digits), an underscore or a hyphen, a
description, `.sql`; the number counts, not the alphabetical order; other files in the folder are ignored, an
`.sql` file without a number or two files with the same number stop the start-up.

- **When**: at start-up, after reading the options and before `global.psp` and the first request. For each
  database the program opens a connection of its own (no statement timeout), creates the table
  `psp_migrations` if missing (`version`, `name`, `checksum`, `applied_at`) and applies in order the files
  that are not in it. It writes one line per applied file (not with `--quiet`).
- **One file, one transaction**: the statements of the file and its row in `psp_migrations` are committed
  together. An error undoes the file, stops the start-up (exit code 2) and tells the file, the line of the
  statement and the message of the database; the files before it stay applied. On MySQL and MariaDB `CREATE`
  and `ALTER` commit by themselves: there, one schema change per file is best. Do not write `BEGIN` and
  `COMMIT` in the file.
- **An applied file is not touched**: a fingerprint of each file is kept (SHA-256, line endings ignored); if
  it changes after being applied the start-up stops. It also stops for a new file with a number lower than
  one already applied: new migrations go at the end. A file applied and then removed from the folder stops
  nothing (the status says so).
- **Splitting the statements**: at the semicolon, but not inside a quoted text, a name in double quotes or
  backticks, a comment (`--`, `/* */`), a PostgreSQL `$$…$$` block, the `BEGIN … END` body of a
  `CREATE TRIGGER`, `PROCEDURE` or `FUNCTION`. There is no `DELIMITER` (it is a command of the MySQL client).
- **`-- run-if-zero: QUERY`** in the comments at the top of the file: the statements run only if the query
  (one row, one number) gives 0; in both cases the file counts as applied. It is for a database born before
  the migrations: "add the column only if it is not there".
- **Migrations in Pascal, compiled**: for what SQL alone cannot do, the site's program registers a step
  before `PspRunHttpServer`: `PspAddMigrationStep('bottega', 9, '009 name', TMyStep.Create())`, where
  `TMyStep` derives from `TPspMigrationStep` and overrides `Run(Connection: TDbConnection)`
  (`basedb.connection`). It shares the numbering of the files (a number belongs to a file or to a step, not
  both) and runs inside the transaction of the migration: it neither commits nor rolls back, and fails by
  raising an exception. It has no fingerprint: the table says `code`, and changing it after it was applied
  does not run it again, with no warning: the databases that already ran it stay as they were, only new
  ones see the corrected code. So, as for a file, **a fix is a new step with a new number**, never a
  change to the old one.
- **Migrations in Pascal, as pages**: in the folder, next to the `.sql` files, a file `NNN_name.psp` is a
  migration run by the interpreter (`TPspEngine.RenderMigration`), like `global.psp`: no request and no
  response, with `DB` and the functions of the pages. For the database of the migration `DB` uses the
  connection of the migrator and its transaction: it sees what the files before it did, and if it fails
  nothing is left. There `DB.BeginTransaction`, `Commit` and `Rollback` are refused (other databases are
  used as always). It has a fingerprint like an SQL file; `run-if-zero` does not apply (the page writes its
  own condition). The error tells file, line and column. Examples:
  `examples/bottega/migrazioni/009_dati_dimostrativi.psp` and `010_…`.
- **`--migrate-status`** lists for each database the files with their state (`applicata` with the time,
  `da applicare`, `applicata, ma il file è cambiato`, `applicata, il file non c'è più`, `fuori ordine`:
  applied, to apply, applied but the file changed, applied and the file is gone, out of order) and touches nothing.
- **`--schema=NAME`**: the draft of the next file. After adding a property or a persistent class,
  `site --schema=bottega` (with the usual options: `--root`, `--context`, `--db`) writes the statements
  that would bring the database `bottega` to the classes, one per line with a semicolon, in the dialect of
  that database: a `create table` for every missing table (also the one in the middle of a many-to-many),
  an `alter table … add column` for every missing column, the indexes of the link columns. It applies
  nothing, not even the pending migrations: it looks at the database as it is. Lengths, `unique`
  and foreign keys are there if the mapping declares them (`Length`, `Unique`, `ForeignKey`); a `not null` on
  an added column is a comment line `-- …` in front of its statement, which says what to run once every row
  has a value. A constraint missing on a column that is already there is not written: the comparison looks
  at names only. The text is to be read, corrected (defaults, indexes of your own, `unique` over several
  columns: the mapping does not know them) and saved by hand with its number in the migrations folder. It knows only what the classes say: of a table
  also used by hand-written SQL (the `prodotti` of the bottega) it writes only the mapped columns. On a
  database with no persistent classes it is an error (exit code 2).
- **Two programs starting together on the same database**: the second one that tries to record the same file
  finds the row of the first, its file is undone and its start-up fails; it restarts and finds everything
  applied. There is no explicit lock.
- **Where they are declared**: in the site file, `<migrations db="NAME" path="FOLDER"/>` (the folder starts
  from that of the file, unless it begins with a slash): this is how bottega and scheletro do it, and the
  start-up commands do not change. Or `--migrations` on the command line. The same database in two places
  stops the start-up, before any file is applied.
- **One folder per server**: SQL files depend on the server (self-numbering keys are written in three ways).
  In the site file `<migrations db="NAME" driver="postgres" path="FOLDER"/>` counts only if the database is on
  that server; the drivers are `sqlite`, `postgres` and `mysql` (MariaDB too), and the address given to
  `--db` tells which one it is. For one database there is at most one element without `driver` and one per
  driver. The one for the driver of the database wins; if there is none, the one without `driver`; if there
  are only elements for other drivers the start-up stops and lists them. A single folder is ever applied to
  a database, and `--migrate-status` looks at the same one (`MigrationFolderFor` in `pspbean.pas`);
  `--no-migrate` and `--schema` read no folder at all. Compiled steps (`PspAddMigrationStep`) hold for every
  server: their number must be free in every folder. `--migrations` has no driver.
- In the configuration file: section `[migrations]`, one line `name = folder` per database; `no-migrate = 1`
  in `[psp]`.

The ideas come from openutils-dbmigration (`FONTI.md`): numbered scripts applied at start-up, the switch to
turn them off, the statement run only if a query gives zero. Different from it: an error stops the start-up
instead of marking the version as done, and one row per file is kept instead of a single number.

## SQLite

The program asks for `libsqlite3.so.0`, which is there wherever SQLite is. SQLite's connections stay
open between one page and the next like those of the servers (at most one per thread of the server, 30
seconds): what a page leaves on the connection (`PRAGMA`, temporary tables) is found by the next one; a
database file replaced under the running program is seen when the idle connections expire. A database in
memory is not kept. Each connection keeps prepared the last 64 closed statements (`--statement-cache`), by
their text: the page that prepares the same text does not have it prepared again, and the values bound the
time before do not stay. Measured on 2026-12-28 on the bottega without `--dev` (requests per second, one
connection and 24; before → connections kept → statements kept): home 341 → 360 → 378 and 3,380 → 3,496 →
3,519; category 863 → 1,002 → 1,054 and 8,479 → 9,149 → 9,248; product 1,015 → 1,188 → 1,295 and 10,952 →
12,147 → 12,686. It holds with continuous visits: a connection idle for 30 seconds is closed, and whoever
comes next opens and prepares from scratch. Under load (20 connections at once, `ab`): reads with a nested statement 1,500 per second,
memory steady (also on pages that fail in the middle of a transaction); writes about 60 per second and, with 20
writers at once, a tenth refused with "database is locked" after the 2 seconds of waiting: it is SQLite with its
default journal, one `fsync` per insert. The refused request receives a 500 and does not write halfway.

## PostgreSQL

- **libpq is loaded when needed** (`dlopen` of `libpq.so.5`): the program does not ask for it in order to start,
  and compiling does not need the development package. If a database is PostgreSQL and the library is missing,
  the server does not start and says so.
- **Values are always parameters** (`PQexecParams`): the `:nome` become `$1`, `$2`…, and every value leaves
  as text, 64-bit integer, real, integer for a boolean, unknown for a null. So for a date
  written as text you write `cast(:d as date)` (a `TDate`, a `TTime` or a `TDateTime` travels with its own type
  instead, and no cast is needed), for a boolean `:b = 1`.
- **Statements kept prepared on the server** (`--statement-cache`, 64 per connection): the first
  time a statement goes whole (`PQexecParams`); if the same connection sees it again, from the
  second time it is prepared under a name (`PQprepare`) and then only bound and executed
  (`PQexecPrepared`): a statement used once does not pay one more network round trip. Measured on
  2026-12-28 on a page with three reads (requests per second, off → on, with 1, 8 and 24
  connections): 3,061 → 4,258, 15,692 → 19,763, 23,868 → 28,056. If the types of the parameters
  change (a number, then a null) or the table changes columns ("cached plan must not change result
  type"), the statement is prepared anew by itself; inside a transaction that error has already
  cancelled it. A statement that leaves the 64 is released on the server too (`DEALLOCATE`). To
  know: after five executions PostgreSQL may switch to a generic plan, the same for every value
  (`plan_cache_mode`, in the documentation of `PREPARE`, read on 2026-12-28).
- **Without `sslmode` in the address** libpq chooses by itself ("prefer"): if the server offers TLS
  the connection is encrypted, even on the same machine. On the page with three reads it costs
  about ten points (with 1, 8 and 24 connections: 4,258 against 4,735, 19,763 against 21,746,
  28,056 against 30,906 with `PGSSLMODE=disable` in the environment) and 12 MB of memory.
- The column types come from the OIDs: integers, `bigint`, reals, `numeric` (as a real: `166.70` reads
  `166.7`), booleans (`True`/`False`), dates and times, `timestamptz` brought back to universal time. The other
  types (uuid, json, intervals, bytea) arrive as PostgreSQL writes them.
- Connections kept aside between one page and the next (at most 8 per database, 30 seconds, with a probe after
  3 seconds of rest); a connection on which a statement has failed is closed. `DB.LastId` is
  `lastval()`, and holds only after an insert of this page. Under load the memory of the program rises
  for millions of requests (measured: from 33.5 to 43.3 MB with 20 requests at once): it is memory that
  `malloc` keeps in the arenas of the threads, not a leak; with `MALLOC_ARENA_MAX=1` in the environment
  it stops at 34 MB.
- An error carries the SQL state at the end ("(stato SQL 23505)"): `TPspDao` recognises the duplicate key by it.
- Measurements (local PostgreSQL 18, 16 connections at once): a select with one parameter 16,000 requests per
  second. Memory: with one thread steady (22,044 kB for 320,000 requests); with the default 24 threads it rises,
  slowing down (from 31 to 35.6 MB in 1.2 million requests, 2 bytes each in the last half). The driver on its
  own does not leak; the cause of the rise is not proven, the hypothesis is the allocator's arenas, one per
  thread.

## MySQL and MariaDB

- **libmariadb is loaded when needed** (`dlopen` of `libmariadb.so.3`: package `mariadb-connector-c` on
  Fedora, `libmariadb3` on Debian and Ubuntu), like libpq. It talks to MariaDB and to Oracle's MySQL. Oracle's
  library (`libmysqlclient`) is not used: its structures have a different layout.
- **Values are always parameters of a prepared statement** (`mysql_stmt_prepare`,
  `mysql_stmt_bind_param`): the `:nome` become `?`, the text of the statement goes to the server without values,
  and the values leave separately, in binary. In `basedb.mysql.pas` there is not, and there must never be, a place
  where a value enters the text of the SQL: only `mysql_stmt_*`.
- `MYSQL_BIND` and `MYSQL_FIELD` are C structures composed and read in memory at their offsets (64-bit
  Linux), checked against `mariadb_stmt.h` and `mysql.h` of Connector/C 3.4 together with the numbers of options
  and types. They have been the same since 3.0; on another platform they must be rechecked.
- **Statements kept prepared on the server** (`--statement-cache`, 64 per connection): the page that
  prepares the same text binds the values and executes, without a network round trip to prepare. Measured on
  2026-12-28 on a page with three reads (requests per second, off → on, with 1, 8 and 24 connections):
  MariaDB 2,715 → 3,934, 13,962 → 18,226, 24,941 → 31,291; MySQL 8 2,441 → 3,698, 13,271 → 17,600,
  23,098 → 30,408. The server counts the prepared statements of all its connections together
  (`max_prepared_stmt_count`, 16,382 unless changed): a program keeps at most 64 for each of its open
  connections (8 idle per database, plus the ones in use); with many programs on the same server, lower
  `--statement-cache` or raise the server's limit. A kept statement that the server wants prepared again,
  or whose result has changed columns because the table changed, is prepared anew by itself.
- The rows of a select arrive all together (`mysql_stmt_store_result`): this way several statements stay
  open on the same connection (a write inside the loop of a select). A huge select is therefore
  held whole in memory.
- Column types: integers, `bigint`, `int unsigned` (as a 64-bit integer: correct also beyond
  2,147,483,647; null reads as empty), `decimal` (as a real: `166.70` reads `166.7`; without decimal
  digits as an integer), reals, dates and times (the milliseconds of `datetime(3)` stay), text.
- Cap on the duration of a statement: `max_statement_time` (MariaDB, every statement) and, if the server does not
  know it, `max_execution_time` (MySQL, selects only).
- An error carries its number at the end ("(errore MySQL 1062)"): `TPspDao` recognises the duplicate key by it.
  Connection errors carry the library's text ("Access denied for user…").
- Tested on MariaDB 11.8 and MySQL 8.4 with `tests/pagine-mysql`; by hand Unix socket, `tls=require` (cipher
  `TLS_AES_256_GCM_SHA384`), `tls=verify` with the right authority and with a wrong one, without `tls=` (not
  encrypted), closed port, wrong password, connection closed by the database while it rests (the first page
  within 3 seconds fails, the next one works; after 3 seconds the probe notices).
- Measurements (local, 16 connections at once): a select with one parameter 16,000 requests per second on
  both servers. Memory with one thread: steady, on good pages (17,584 kB for 200,000 requests) and on
  pages that fail (17,688 kB for 40,000, each with a new connection). With the default threads it
  rises, slowing down, as with PostgreSQL (from 20.8 to 21.4 MB in 200,000 requests).
