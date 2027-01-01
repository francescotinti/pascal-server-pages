# Pascal Server Pages — technical reference

**English** · [Italiano](../TECNICO.md)

Current state of the project: to be opened when a detail is needed, not at every session. What happened and
why is in [`HISTORY.md`](../HISTORY.md) (in Italian); the sources in [`FONTI.md`](../FONTI.md) (in Italian);
the plan in [`ROADMAP.md`](../ROADMAP.md) (in Italian); the guide for page authors in
[`MANUAL.md`](MANUAL.md); the site objects, the controllers and the dispatcher in [`OBJECTS.md`](OBJECTS.md);
the Blaise dialect in [`BLAISE.md`](../BLAISE.md) (in Italian); the data library in
[`ESTRAZIONE_DB.md`](../ESTRAZIONE_DB.md) (in Italian); the speed measurements in
[`PRESTAZIONI.md`](../PRESTAZIONI.md) (in Italian).

Dynamic web pages: HTML with blocks of Pascal (`<% … %>`) run on the server, like the old ASP. The
server is written in the dialect of [Blaise](https://github.com/graemeg/blaise) and compiled with
[PasBuild](https://github.com/graemeg/PasBuild); the Pascal of the pages is run by an interpreter written here
(`pspscript.pas`). Public repository: https://github.com/francescotinti/pascal-server-pages. Linux
x86_64 only, for now.

The version for Free Pascal (Pascal Script interpreter, fcl-web, SQLdb, FastCGI server) is not on `main`: it is
on the `fpc` branch (tag `fpc-ultima`) with its own documentation, and is touched only to fix defects.

A separate project from the Active Mind Object Pascal plugin for IntelliJ, which already supports `.psp` files
(developed in its own repository): when the page format changes, its maintainer must be told (the list
of new features to report is in [`DA_DECIDERE.md`](../DA_DECIDERE.md) (in Italian)).

## Layout and commands

The root is a PasBuild aggregator (`project.xml` with `packaging` `pom`); every module has the layout that
PasBuild expects (`project.xml`, `src/main/pascal/`, `src/test/pascal/`, `target/` for the products, outside the
repository).

| Folder | What it is | Product |
|---|---|---|
| `motore/` | the `psp` library: sources in `motore/src/main/pascal`, tests in `motore/src/test/pascal` (with `blaise.testing`), test data in `motore/src/test/resources` | `motore/target/TestRunner` |
| `pspd/` | the HTTP server for pages-only sites (`pspd/src/main/pascal/pspd.pas`: it calls `PspRunHttpServer`) | `pspd/target/pspd` |
| `tools/pspbeans/` | the generator of the binding between the site's classes and the pages | `tools/pspbeans/target/pspbeans` |
| `tools/` | `protocollo.py` (HTTP by hand, used by `server.livetests.pas`), `relay_finto.py` (fake SMTP relay, used by `server.snapshots.pas`), `ascolta.py` (fake log collector, TCP, UDP and TLS, used by `server.livetests.pas`), `raccogli_http.py` (the same for HTTP), `traduci.py` (the repetitive part of porting a unit from Free Pascal to the dialect) | |
| `examples/emporio` | complete pages-only site ("Model 1"): run by `pspd` | |
| `examples/negozio` | server with an object of its own (a shopping cart) | `examples/negozio/target/negozio` |
| `examples/starter` | empty site: one page and one controller, no database. `tools/new-site.sh FOLDER [NAME]` makes a copy of it outside the repository, with its own `build.sh` (`tools/new-site/`: what the site receives) | `examples/starter/target/starter` |
| `examples/scheletro` | small site with controllers, views, a DAO, a form and migrations | `examples/scheletro/target/scheletro` |
| `examples/bottega` | complete site with compiled controllers and views ("Model 2"), restricted area, classes in the pages, dispatcher and actions | `examples/bottega/target/bottega` |
| `www/` | example and test site for `pspd` (`index.psp`, `saluto.psp` with a form and a session, `contatore.psp` with includes and `Application`, `carica.psp` and `file.psp` for uploaded files, `messaggi.psp` with data, `prove/` with deliberate errors and bomb pages) | |
| `tests/` | `pagine`, `pagine-avvio`, `pagine-pg`, `pagine-mysql`, `pagine-oggetti`, `pagine-classi` (test roots), `attese` (the recorded responses), `immagini`, `riferimento/tabella-modulo.txt` (expected output of form and table) | |
| `deploy/` | `psp.ini`, `psp.service` (systemd), `nginx.conf` | |
| `segnalazione/` | the report of the Blaise defects (sent: not to be touched without the user's OK) | |

The sites with compiled code (`negozio`, `starter`, `scheletro`, `bottega`) are PasBuild modules: `src/main/pascal/` with
`models/`, `dao/`, `controllers/` and `generated/`; `views/` (the views, outside the root) and `www/` (the root)
alongside. The file `generated/<sito>beans.pas` is written by the generator, lives in the repository and is
remade by `build.sh` at every build: if it changes, it goes into the commit together with the class that made
it change.

Commands, from the root:

    ./toolchain.sh                 # Blaise, PasBuild, basedb, migrationsdb, authdb, logkit, validator and mailkit at the versions in toolchain.version, under ~/.cache/psp
    ./build.sh                     # generator, then "pasbuild test" on all modules: expected "OK (325 tests)"
    ./build.sh compile -m pspd     # a PasBuild goal and options: here only pspd with its dependencies
    ./build.sh livetest            # the live tests: server and emporio (214 checks), scheletro (10), starter (5), bottega (293; 683 with the three database servers): ALL OK (N checks); -m bottega for her alone
    ./build.sh snapshot            # the responses recorded in tests/attese: ALL OK (207 checks), 235 with the database servers and Redis; -p record rewrites them
    pspd/target/pspd --root=www --port=8080 --dev --db=messaggi=$HOME/.cache/psp/messaggi.sqlite \
        --uploads=$HOME/.cache/psp/uploads
    examples/emporio/avvia.sh 8090 --dev      # its tests: ./build.sh livetest -m pspd (57 checks)
    examples/bottega/avvia.sh 8091 --dev      # its tests: ./build.sh livetest -m bottega (293 checks)

Every run of the live tests appends its memory measurements (the lines "da N a M kB", passed or
failed) to `~/.cache/psp/memory-checks.log`: date, commit, outcome, growth in kB, starting memory,
title, tab-separated. `PSP_MEMORY_LOG=FILE` moves it, `PSP_MEMORY_LOG=` turns it off.

    examples/scheletro/avvia.sh 8080 --dev    # its tests: ./build.sh livetest -m scheletro (10 checks)
    examples/starter/run.sh 8080 --dev        # its tests: ./build.sh livetest -m starter (5 checks)
    tools/new-site.sh ~/sites/agenda          # a site of your own outside the repository: then ./build.sh and ./run.sh in there

- `toolchain.version` pins the versions: Blaise at commit `742b5a52` of 2026-12-30 (259 commits after the v0.17.0 release; it calls itself v0.18.0-SNAPSHOT),
  PasBuild 1.12.0, the commit of the `basedb` library. `toolchain.sh` prepares them under `~/.cache/psp`
  (`PSP_TOOLS` for another folder): Blaise is compiled from its sources in stages, starting from the binary
  of the same release: the pinned commit, then the pinned one compiled by itself (one minute in all), each
  stage with the base library of the sources it compiles (`--rtl-src`). `BLAISE_BRIDGE` (now the commit pinned before, `6d6f9b6a`) lists the commits to go through when
  the pinned one is newer than the release and its binary can no longer compile it. `basedb`, `migrationsdb`, `authdb`, `logkit`, `validator` and `mailkit` are cloned and installed into PasBuild's
  local repository. `BASEDB_SRC=/percorso` uses a local
  copy of the library's sources. Changing the Blaise commit rebuilds the compiler; two versions of the
  compiler in the same folder mix up each other's `.o` files.
- The PasBuild plugins (`plugins/pasbuild-NAME`, shell scripts with nothing of this project inside; what
  they do here is in `pasbuild-plugins.properties`, next to `project.xml`): `generate` compiles the
  `pspbeans` generator and remakes the generated files of the three sites (`-m SITE` for one only);
  `livetest` runs the tests in Pascal of the server and of the sites (`-m bottega` for her alone); `snapshot` compares the
  recorded responses (`tools/snapshot.sh`, that is the tests of `server.snapshots.pas`), and with `-p record` records the expectations. The last two do not compile: they test
  what is in `target/`. A plugin does not receive `--compiler`: the compiler goes in `PASBUILD_COMPILER`
  (`build.sh` sets it). They need PasBuild 1.12.
- `build.sh` calls `toolchain.sh`, then PasBuild with the given goal (default `test`; a plugin's too),
  after calling `generate` if the goal compiles. At the end it checks with `readelf` that `pspd`,
  the test program and the bottega do not ask for `libsqlite3.so`, `libgd.so` or `libturbojpeg.so` without a
  version: this happens when the development package is missing, and that program would not start on a normal
  machine. To compile you need `sqlite-devel`, `gd-devel`, `turbojpeg-devel` (Fedora) or `libsqlite3-dev`,
  `libgd-dev`, `libturbojpeg0-dev` (Debian, Ubuntu); Blaise looks for libraries only in `/usr/local/lib`, `/lib`,
  `/usr/lib`, so `build.sh` gives it `LIBRARY_PATH`.
- The server's live test (`pspd/src/test/pascal/server.livetests.pas`, 157 checks; `./build.sh livetest -m pspd`
  runs it with the emporio's test purchase: 214) starts `pspd` on `www/` and checks static files, refusals,
  pages, errors with their position, limits, forms, sessions, uploaded files, data, and the HTTP protocol by
  hand (`tools/protocollo.py`); then logs, signals and orderly shutdown, timeouts, images, the classes in the
  pages (`tests/pagine-classi`), migrations, and negozio, scheletro and bottega under load, with memory that
  must not grow. It wants `python3` and, for memory under load, `ab`. The databases of the sites under load
  live on a memory disk (`/dev/shm`): on a disk that syncs slowly SQLite saturates.
- The recorded responses (`pspd/src/test/pascal/server.snapshots.pas`, formerly the script `confronta.sh`;
  `./build.sh snapshot`): nine tests that start the server on `tests/pagine` and on the other test roots and demand from every request
  what is recorded in `tests/attese`: status, the headers that matter and the body, byte for byte; for a page
  that fails, status, file, line, column and kind of error. A 500 is accepted only from the
  `errore-*` pages and from `cookie-rifiutato.psp`. The expectations were born from the responses of the Free
  Pascal version. `./build.sh snapshot -p record` (`SNAPSHOT_RECORD=1`) rewrites them with what the server
  answers now (then you look at `git diff tests/attese`); `LIVETEST_KEEP=1` keeps the working folders. With
  `PSP_TEST_PG`, `PSP_TEST_MYSQL`, `PSP_TEST_MYSQL8` they also test `tests/pagine-pg` and `tests/pagine-mysql` on
  the three servers, with `PSP_TEST_REDIS` the sessions in Redis. The requests are written with the `curl`
  options the script used (`testclient.curl`: `-d`, `-F`, `-H`, `-X`), so what the server receives and the
  titles of the checks stayed the same; comparing and recording belong to `testclient.snapshot`. They are in
  the test program of `pspd` but exist only with `SNAPSHOT=1`: `./build.sh livetest` does not run them. The
  demanded count (207 checks, plus 9 for every database server given and one for Redis: 235 in all) is
  computed by `tools/snapshot.sh` from the number written in `pasbuild-plugins.properties`. The ports are the
  ones free at the moment. Still in Python: `relay_finto.py`, `leggi_lettera.py`, `codice.py`, and two new
  tools for the bottega: `folder_letters.py` (the letters of a folder, one per line) and `table_rows.py` (the
  rows of every table of an SQLite database).
- Continuous integration (`.github/workflows/build.yml`): a single job on Ubuntu with PostgreSQL 17,
  MariaDB 11 and MySQL 8.4 containers: `toolchain.sh`, `build.sh test`, a check that the generated files are
  those in the repository (`git diff --exit-code`), `build.sh livetest`, `build.sh snapshot`.

## The engine's units

All in `motore/src/main/pascal`.

| Unit | What it does |
|---|---|
| `psptranslate.pas` | `.psp` page → a single Pascal text; includes; map from script line/column → page |
| `pspscript.pas` | the interpreter of the pages' Pascal |
| `pspengine.pas` | the engine: includes inside the root, `before.psp`, cache, the page objects (`Request`, `Response`, `Server`, `Session`, `Application`, `DB`), routes with parameters, errors reported back to the page |
| `pspdb.pas` | data for the pages on top of the `basedb` library: databases defined at startup, `DB` and the statements of `DB.Query` |
| `pspsession.pas` | sessions in memory and on file, form tokens, `Application` values |
| `psplock.pas` | the lock for shared data, on top of the system mutex |
| `psphttp.pas` | the HTTP layer on top of `Net.Tcp`: requests with a body, responses, connections, shutdown |
| `pspstatus.pas` | health and metrics on the port of `--status-port`: `/live`, `/ready` with its checks, `/metrics` ("Health") |
| `pspjobs.pas` | the site's background and scheduled jobs (`<job>`, `TPspJob`): when each one is due, a run, what a job sees ("Background jobs") |
| `pspjobqueue.pas` | the queue of jobs in the database (table `psp_jobs`): enqueue, take a row, retry, fail; queued letters; the last run of scheduled jobs (`psp_job_runs`) ("The queue") |
| `pspmetrics.pas` | the program's counts (requests, durations, mail, rate-limit refusals) and their text in the Prometheus format; no dependencies on the engine |
| `pspserver.pas` | the request handler: static files, pages, controllers, the site's `404.psp` and `500.psp`, error detail with `--dev`, log |
| `pspconfig.pas` | command-line options and configuration file |
| `pspdmain.pas` | the body of the server as a procedure (`PspRunHttpServer`): called by `pspd` and by the programs of the sites with objects of their own |
| `psppaths.pas` | requested path → file to serve, with the refusals; `PspReadFile` |
| `pspformat.pas` | the format of `FormatDateTime` and the server's clock for the program (here a moment is a real number) |
| `pspdate.pas` | the dates of the pages: the records of Blaise's `DateUtils` (`TDate`, `TTime`, `TDateTime`, `TDuration`, `TInstant`, `TTimeZoneOffset`) as predeclared types, their methods and the functions; `FormatDateTime` on the new types |
| `pspnumber.pas` | real numbers written the way Free Pascal writes them: `FloatToStr`, `FormatNumber`, `FormatFloat` (tested on 3,000 numbers generated by Free Pascal: `motore/src/test/resources/numeri.txt`) |
| `psputil.pas` | `FormatNumber`, `FormatMoney`, `UrlSlug`, `IsEmail`, `IsDigits`, `OnlyChars`, `RandomNumber` |
| `pspvalid.pas` | on top of the `validator` library: the validators by name (`PspValidatorNamed`), the formats of the site (`PspSetFormats`), the Italian text of every refusal (`PspFaultText`, `PspSetFaultText`), and `IsValid`, `ValueFault`, `ValueMessage`, `CleanValue`, `IsUrl`, `IsIban` for the pages |
| `pspoidc.pas`, `pspjwt.pas` | on top of the `authdb` library (the engine's names, Italian messages): the OpenID Connect client ("authorization code" flow with PKCE, RS256 ID token checked with the provider's keys) and JWTs for reading; requests to the provider with Blaise's `Net.Http.Client`, HTTPS from the system's OpenSSL 3 (`libssl.so.3`, loaded at the first request: a site that does not use OpenID does not need it) |
| `pspqr.pas` | QR codes as an SVG drawing (`QrCode` in pages, `PspQrSvg` for programs): byte mode, versions 1 to 40, four error-correction levels; no dependencies on the engine |
| `pspmail.pas` | mail for `Server.SendMail`: into a folder or to an SMTP relay, also over TLS; on top of the `mailkit` library (`PspMailText`: the Italian text of its refusals) |
| `pspmultipart.pas`, `pspupload.pas` | `multipart/form-data` forms; the folder of uploaded files (allowed names, saving without overwriting, listing, deletion) |
| `pspjsonbody.pas` | the JSON body of a request (`application/json`, `…+json`) as fields, where those of a form are; read with Blaise's `Json.Reader` |
| `pspmigrate.pas` | schema migrations on top of the `migrationsdb` library: the `psp_migrations` table, compiled steps (`TPspMigrationStep`, `PspAddMigrationStep`), the runner of `.psp` files, the Italian messages (`PspMigrationText`) |
| `psplogdb.pas` | the `Database` appenders of the logs on top of `basedb`: who writes the rows into the databases of `--db`, the check at startup ("Logs") |
| `psplog.pas` | the server's logs on top of the `logkit` library: the default arrangement, `--log`, `--log-config`, re-reading the file, SIGHUP, the request identifier ("Logs") |
| `psputf8.pas` | the bytes that become text: valid UTF-8 without the zero character, as it is, with the `%XX` or inside a JSON (the 400 of a request: `technical/http.md`); no dependencies on the engine |
| `pspproblem.pas` | errors in JSON (RFC 9457, `application/problem+json`) and the rule that says who speaks JSON (`Accept`, then the type of the body) |
| `pspimageinfo.pas`, `pspgd.pas`, `pspimage.pas` | kind of a file from its signature and dimensions of an image from its header; binding to `libgd` and to TurboJPEG; resizing and cropping of uploaded images |
| `psppassword.pas`, `psptotp.pas` | on top of the `authdb` library (https://github.com/francescotinti/authdb: the engine's names, Italian messages): password hashes, one-time tokens; the time-based codes of the second factor |
| `pspratelimit.pas` | limit on attempts per key |
| `pspauth.pas` | who is logged in: `TPspAuth`, the class the site derives to say where the users are; login with name and password, kept in the session (`OBJECTS.md`, "Who is logged in"); personal tokens, single-use values and the second factor are kept in the database through the stores of the `authdb` library |
| `pspbean.pas`, `pspbeangen.pas` | site objects in the pages, controllers (`TPspController`), interceptors; the generator of the binding (program `tools/pspbeans`), which for the `[Transactional]` methods (`TransactionalAttribute`) of DAOs and services writes the subclass that opens the transaction (`PspTransactionEnter`, `Leave`, `Fail` in `pspdao.pas`, the same moves as `InTransaction`) |
| `pspcontext.pas` | the site file (`--context`): reads the XML with Blaise's `Xml.Reader` and registers what it declares. The container is in `pspbean.pas` (`TPspWiring`, written by the generator for every controller, interceptor, error class, DAO and service; `DefineBean`, `ResolveBeans`, `Inject`): everything resolved at startup into tables of numbers and function addresses, at each request only one lookup by class name and the assignments (measured on the bottega: no cost, `HISTORY.md` 2026-12-20); the objects of a request live in `TPspBeanContext.RequestBeans` |
| `pspdispatch.pas` | the dispatcher of the controllers (`TPspDispatcher`, replaceable with `PspSetDispatcher`): it finds the controller for the address and runs it with the interceptors; it chooses among the actions of a controller (`AddAction`: HTTP method and address → a `published` method, 405 with `Allow` if the method is missing); it calls the site's error class (`SetErrorHandler`) for 404s, 405s, controller exceptions and failed pages; an action can receive a whole object filled from the request (`TPspRequestData` classes). Described in [`OBJECTS.md`](OBJECTS.md), "The dispatcher" |
| `pspform.pas`, `psptable.pas`, `pspdao.pas`, `pspjson.pas` | for sites with controllers: form with validation, sortable paged table, base of the DAOs, JSON |
| `psporm.pas`, `pspmapping.pas` | the generic DAO (`TPspEntityDao`: `Get`, `Load`, `FindAll`, `Save`, `Update`, `SaveOrUpdate`, `Delete`; by example, with `TPspExample`: `FindFiltered`, `FindSome`, `FindFirst`, `CountFiltered`, `FindForTable`; the entity session, `TPspEntitySession`, that is followed objects: `Find`, `Require`, `Query`, `Refresh`, `Evict`, and `Flush` writing only the changed columns, `Persist`, `Remove`) and the declaration of how a class lives in a table (`Mapping` method, `<entity>` in the site file); the engine composes the SQL, names accepted only if simple, values always parameters; at startup the classes with a table are tried against the database (`doc/en/OBJECTS.md`, "The generic DAO") |
| library `pasbernate` | the ORM: `pasbernate.core` holds plan, criteria, session (the door: `TOrmSession`), followed objects (`TOrmIdentityMap`), query language and cascade (`TOrmDao`, `TOrmHql`, `TOrmExample`); `pasbernate.meta` is the boundary: the descriptor of a class (`TOrmClass`), the port to the database (`TOrmDatabase`), the values (`TOrmValue`); `pasbernate.mapping` the mapping; `pasbernate.faults` the messages, with a code and parts. In the engine `psporm.pas` is the layer above: it gives the library the classes described by the generator (`TPspOrmClass`), the data session of the request (`TPspOrmDatabase`) and keeps the `Psp…` names (aliases of the library types); `pspmapping.pas` keeps the names of the mapping and the Italian texts of the messages (`TPspOrmTexts`) |
| `pspstdbeans.pas` | **generated** from `pspform.pas` and `psptable.pas`: if they change it is remade (the command is in the test `TheStandardBindingIsCurrent`) |

If `pspbeangen.pas` changes, `motore/src/test/pascal/testbeansgen.pas` and `testactionsgen.pas` are remade (the
commands are in the tests). Form and table are tested against `tests/riferimento/tabella-modulo.txt`.

## Server options

They apply to `pspd` and to the sites' programs (all of them call `PspRunHttpServer`).

| Option | Meaning |
|---|---|
| `--root=CARTELLA` | the root of the site; mandatory |
| `--port=N` | port on 127.0.0.1 (default 8080) |
| `--dev` | shows the client the detail of page errors; never in production |
| `--quiet` | no startup lines |
| `--config=FILE` | `.ini` file: a `[psp]` section with the same entries without the dashes (`dev = 1` turns it on, `dev = 0` does not), a `[db]` section with one line `nome = file o indirizzo` per database; a line that starts with `;` is a comment; the command line prevails. Example in `deploy/psp.ini` |
| `--sessions=FILE` | sessions saved every 30 seconds and at shutdown, read back at startup (a damaged file does not prevent startup: the server starts without sessions) |
| `--session-store=db:NAME` | sessions in the `NAME` database of `--db` (table `psp_session_values`, created at startup if missing): several programs share them and a restart does not lose them. Cannot be combined with `--sessions` |
| `--session-store=redis://[:PASSWORD@]HOST[:PORT][/NUMBER]` | the same, in Redis or Valkey (password also from `PSP_REDIS_PASSWORD`; no TLS) |
| `--max-sessions=N` | cap on sessions (default 10,000; from 1 to 10,000,000) |
| `--max-request=KB` | cap on the body of a request (default 1024; from 1 to 1,048,576): beyond it, 413 |
| `--threads=N` | how many threads run the fibres; 0, the default, is one per processor (at most 1024) |
| `--read-timeout=SECONDI` | after how many seconds of silence a connection is closed (from 1 to 3600); 0, the default, is no timeout |
| `--status-port=PORT` | a second port on 127.0.0.1 with health and metrics (`/live`, `/ready`, `/metrics`: "Health"); different from `--port`; without the option it is not there |
| `--statement-cache=N` | how many prepared statements each connection to a database keeps between one page and the next (64 when not written, up to 4,096; 0: none): "SQLite", "PostgreSQL", "MySQL and MariaDB" |
| `--job-workers=N` | how many of the site's background jobs run at once (1 when not written, up to 16; 0: they do not run): "Background jobs" |
| `--stop-delay=SECONDS` | after the stop signal the site keeps serving everything for that many seconds (from 0, the default, to 300), while `/ready` already says 503: useful only if something polls `/ready` ("Who reads `/ready`, and the shutdown") |
| `--db=NOME=FILE` or `--db=NOME=postgres://…`, `mysql://…` | a database, repeatable (see "Data") |
| `--uploads=CARTELLA` | where the pages save uploaded files; it must exist and be outside the root |
| `--views=CARTELLA` | the controllers' views; it must exist and be outside the root |
| `--context=FILE` | the site file (XML): objects for the views, DAOs and services with who receives them, controllers and addresses (`OBJECTS.md`, "The site file"). Outside the root; a wrong file stops the startup naming the element and the reason |
| `--migrations=NAME=FOLDER` | the migrations of database `NAME` (one of `--db`): the numbered SQL files of the folder that the database does not have yet are applied at start-up. Repeatable, one per database; the folder is outside the root. See "Migrations" |
| `--no-migrate` | does not apply the migrations at start-up |
| `--migrate-status` | writes where each database stands and exits without starting the server or touching the databases: exit code 0 if everything is applied, 1 if something is missing |
| `--schema=NAME` | writes the draft of what the database `NAME` lacks to match the persistent classes of the site (`create table`, `alter table … add column`, indexes) and exits without starting the server or touching the database, migrations included: exit code 0 if nothing is missing, 1 if it wrote statements ("Migrations", below) |
| `--mail=smtp://HOST[:PORTA]`, `smtp+starttls://HOST[:PORTA]`, `smtps://HOST[:PORTA]` or `--mail=dir:CARTELLA`, `--mail-from=INDIRIZZO` | the mail of `Server.SendMail` and of the `SMTP` appenders of the logs: a relay in clear (port 25), with STARTTLS (587), with TLS from the start (465), or a folder |
| `--mail-ca=FILE.pem` | more certificates to trust for the TLS of the mail (a relay with an authority of its own) |
| `--mail-password-file=FILE` | the password of the user written in `--mail` (`smtps://UTENTE@HOST`); or else `PSP_MAIL_PASSWORD` in the environment |
| `--public-url=https://HOST[:PORTA]` | what `Server.PublicUrl` returns; an invalid value stops startup. The engine never derives the site's address from the request |
| `--trust-proxy` | trusts `X-Forwarded-For` (the visitor's address) and `X-Forwarded-Proto` (`Secure` cookie when the proxy declares `https`): only behind a proxy that writes those headers itself |
| `--compress` | 200 responses of text (HTML, CSS, scripts, JSON, XML, SVG) over 1 KB go out compressed with gzip to whoever sends `Accept-Encoding: gzip`, with `Vary: Accept-Encoding`. Off unless asked: behind nginx the compression is his (`deploy/nginx.conf`), and the two must not both be on |
| `--log=FILE` | log: one line per request (time, address, method, status, milliseconds, path, error if any), appended at the end; control characters are removed; SIGHUP reopens the file |
| `--log-config=FILE` | the logs are decided by a `.properties` file in the style of log4j2 ("Logs", further down): what goes where, from which level, rolling files, JSON; read again when it changes. Does not go together with `--log` and `--log-level` |
| `--log-level=LIVELLO` | without a log configuration file: from which level things are written to the output (`trace`, `debug`, `info`, `warn`, `error`, `fatal`, `off`); `--quiet` means `warn` |

An unknown option, a flag with a value or an option without its value stops startup ("Opzione
non riconosciuta", "option not recognised", exit code 2). This also holds for `--time-limit`, `--memory-limit`, `--max-fields` and `--no-cache`, which the
Free Pascal version had and this one does not: a limit that the server does not enforce is not accepted silently. A password in the address of a database given on the command line is reported at startup.

## Page format

- `<% istruzioni %>` — bare statements; variables hold for the whole page.
- `<%= espressione %>` — writes the value **as it is, without encoding**, as in ASP (the user's
  decision). It accepts strings, numbers, booleans.
- `<%! dichiarazioni %>` — `var`, `type`, `const`, functions and procedures: they end up before the `begin`.
- `<!--#include file="x.inc"-->` (relative to the including file) and `<!--#include virtual="/x.inc"-->`
  (relative to the root): the file is translated in place of the directive. Up to 16 levels, cycles refused,
  only files under the root, at most 1 MB each. Errors name the included file; if an included file
  changes, the page is recompiled. A badly written directive is a translation error, not text.
- Rules to know when writing a page:
  - **everything that comes from the request must be written with `<%= Server.HTMLEncode(x) %>`**: there is no
    automatic encoding (this also holds for what is read back from the database);
  - every statement of a block ends with `;` (the translator does not add it);
  - an `if`/`for` that spans some HTML needs `begin … end`:
    `<% if x then begin %>…<% end else begin %>…<% end; %>`;
  - the first `%>` closes the block, even inside a string.

## Objects available in the pages

ASP uses `("x")`, here it is `('x')` for methods and `['x']` for properties. Complete guide in [`MANUAL.md`](MANUAL.md).

| Object | Members |
|---|---|
| `Log` | `Trace(s)`, `Debug(s)`, `Info(s)`, `Warn(s)`, `Error(s)`, `Enabled('level')`: the server's logs ("Logs") |
| `Request` | `Id`, `QueryString('n')`, `Form('n')`, `QueryCount('n')`, `QueryItem('n', i)`, `FormCount('n')`, `FormItem('n', i)` (repeated values, from 1), `FileCount`, `FileField(i)`, `FileName(i)`, `FileType(i)`, `FileSize(i)`, `SafeFileName(i)`, `SaveFile(i, nome)` (uploaded files, from 1), `FileKind(i)`, `FileImageWidth(i)`, `FileImageHeight(i)`, `SaveImage`, `SaveImageCropped`, `Cookies('n')`, `ServerVariables('n')` (`REQUEST_METHOD`, `QUERY_STRING`, `URL` and `PATH_INFO`, `REMOTE_ADDR`, `HTTP_*`; empty for the others), `Request['n']` (query string, then form) |
| `Response` | `Write(x)`, `Redirect(url)` and `RedirectPermanent(url)` (they end the page), `Finish` (ends it sending the output: ASP's `Response.End`, because `end` is a reserved word), `AddHeader(n, v)`, `Clear`, `Status` (e.g. `'404 Not Found'`), `ContentType`, `Cookies['n'] := v`, `SetCookie(n, v, giorni, httpOnly)`, `SendFile(nome)` (an uploaded file; ends the page), `Expires := minuti` (0 = `no-store`). `Flush` is recognised but gives the error "non c'è ancora in questa versione" ("not in this version yet") |
| `Server` | `HTMLEncode(s)`, `URLEncode(s)`, `URLDecode(s)`, `RateLimit`, `RateRetryAfter`, `RateClear`, `RandomToken`, `TokenHash`, `UploadExists(nome)`, `DeleteUpload`, `UploadCount`, `UploadName`, `UploadKind`, `UploadImageWidth`, `UploadImageHeight`, `ResizeUpload`, `ResizeUploadCropped`, `Route` (only in `global.psp`), `SendMail`, `MailEnabled`, `MailHtml`, `MailReplyTo`, `MailCc`, `MailBcc`, `MailAttach`, `MailAttachUpload`, `PublicUrl` |
| `Session` | `Session['n']` for reading and writing, `Abandon`, `SessionID`, `CsrfToken`, `CheckCsrf(v)`, `OnceToken`, `CheckOnce(v)` (single-submission tokens: sixteen per session, among its values with the names `psp.once.TOKEN`), `Regenerate`, `Timeout` (minutes, from 1 to 1440) |
| `Application` | `Application['n']` for reading and writing (also `Contents`; 1 MB in all, lost on restart), `Lock`, `Unlock` |
| `DB` | `Prepare('base', sql)`, `Query` (type `TPspQuery`), `Param('n', v)`, `ParamNull('n')`, `Execute`, `EOF`, `Next`, `Field('c')`, `FieldInt('c')`, `FieldFloat('c')`, `FieldDate('c')`, `FieldTime('c')`, `FieldDateTime('c')`, `FieldInstant('c')`, `FieldIsNull('c')`, `FieldCount`, `FieldName(i)` (from 1), `LastId`, `BeginTransaction('base')`, `Commit('base')`, `Rollback('base')` |

Free functions of the host: the Blaise dates (`pspdate.pas`: the types `TDate`, `TTime`, `TDateTime`, `TDuration`,
`TInstant`, `TTimeZoneOffset` with their methods, and `MakeDate`, `ParseDate`, `InstantNow`, `LocalNow`,
`DateAddDays`…: the list is in the manual, "Dates and times"), `FormatDateTime(f, d)`,
`FormatFloat(f, x)`, `FormatNumber`, `FormatMoney`, `Utf8Length(s)`, `Utf8Copy(s, da, quanti)`, `UrlSlug`,
`OnlyChars`, `IsDigits`, `IsEmail`, `IsValid`, `ValueFault`, `ValueMessage`, `CleanValue`, `IsUrl`, `IsIban`, `RandomNumber`, `QrCode`, `RandomToken`, `PasswordHash`, `PasswordCheck`, `Flash`,
`SetFlash`. A member that an object does not have gives the error "… non c'è ancora in questa versione", which a
page can catch with `try`.

The values of `Session` and `Application` are "variant" values of the interpreter (`TPspValue.Loose`): they take
the type of the variable they are assigned to or of the parameter they are passed to; two texts remain texts for
`+` and for comparisons; a text next to a number must be written as a number (`'42' + 1` gives 43,
`'testo' + 1` and `'' + 1` are errors); a real becomes an integer by rounding half to even; a boolean next to a
number is worth −1 or 0.

## The rest, file by file

The rest of the reference is split by topic in the `technical/` folder:

| File | What is in it |
|---|---|
| [`technical/interpreter.md`](technical/interpreter.md) | the interpreter: what it accepts, the limits, classes in pages |
| [`technical/http.md`](technical/http.md) | connections, requests, headers, cache and compression; which files and addresses are served |
| [`technical/health-and-jobs.md`](technical/health-and-jobs.md) | `--status-port`, `/ready` and shutdown, metrics; background jobs and their queue |
| [`technical/logging.md`](technical/logging.md) | logging: `--log`, `--log-config`, loggers, appenders, layouts |
| [`technical/sessions-and-files.md`](technical/sessions-and-files.md) | sessions (memory, database, Redis), form tokens, `Application`; validators; uploaded files and images |
| [`technical/mail.md`](technical/mail.md) | outgoing mail: options, TLS, authentication |
| [`technical/data.md`](technical/data.md) | databases: connections, kept statements, migrations, SQLite, PostgreSQL, MySQL and MariaDB |
| [`technical/testing.md`](technical/testing.md) | live tests in Pascal (`testclient`); the test servers and the addresses for `PSP_TEST_*` |
| [`technical/blaise-defects.md`](technical/blaise-defects.md) | Blaise defects and how they are worked around |
| [`technical/not-verified.md`](technical/not-verified.md) | what is missing, what was not verified, what is to be verified |

## Security

- A script in a page is code run on the server: it does not see the file system, processes or the network. A
  host function is registered only when needed, one by one.
- Whoever can write or modify a `.psp` page can run code: the permissions on the pages
  folder are part of the security (pages readable but **not writable** by the service's user).
- What arrives from the request (or from the database) and ends up in the HTML must be encoded by the page
  author with `Server.HTMLEncode`: out of fidelity to ASP, `<%= %>` does not encode.
- Every execution has limits on statements, output, depth and objects; not on time or memory.
- No path taken from the request without canonicalisation; a file or a folder whose name starts
  with `_` or `.` is never served; the controllers' views, the uploaded files and the SQLite databases are outside
  the root (startup checks this).
- A text of the request (path, parameters, fields, JSON, cookies) that is not valid UTF-8 or contains the zero character gets
  400 and reaches neither the pages nor the database (`technical/http.md`).
- Values enter the SQL only as parameters; a statement with an apostrophe is refused.
- Form tokens on every form that modifies something (see "Sessions, forms, `Application`"); a
  session identifier is random, `HttpOnly`, `SameSite=Lax`.
- An address declared `api="true"` has no form token: there the browser session does not count as a
  user (`pspauth`), the caller identifies itself at every request.
- Headers and cookies with line breaks are refused; the log removes control characters.
- The server listens only on 127.0.0.1 and, without `--read-timeout`, does not close idle connections: in front
  there must always be a proxy with its own timeouts and its own cap on the body.
- `--dev` shows visitors the detail of the errors: never in production.
- `--trust-proxy` only behind a proxy that writes `X-Forwarded-For` and `X-Forwarded-Proto` itself.
- The password of a database does not go on the command line.
- Mail has no queue of its own and no retries: a letter the relay does not take is lost (the page receives false).
- The bottega's restricted area is born switched off: the first administrator comes from `BOTTEGA_ADMIN` and
  `BOTTEGA_ADMIN_PASSWORD` (at least 10 characters) at the first start (`examples/bottega/avvia.sh`).
