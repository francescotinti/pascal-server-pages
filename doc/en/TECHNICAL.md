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
of new features to report is in [`NEXT_SESSION.md`](../NEXT_SESSION.md) (in Italian)).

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
| `examples/scheletro` | starting point for a new site with controllers and views | `examples/scheletro/target/scheletro` |
| `examples/bottega` | complete site with compiled controllers and views ("Model 2"), restricted area, classes in the pages, dispatcher and actions | `examples/bottega/target/bottega` |
| `www/` | example and test site for `pspd` (`index.psp`, `saluto.psp` with a form and a session, `contatore.psp` with includes and `Application`, `carica.psp` and `file.psp` for uploaded files, `messaggi.psp` with data, `prove/` with deliberate errors and bomb pages) | |
| `tests/` | `pagine`, `pagine-avvio`, `pagine-pg`, `pagine-mysql`, `pagine-oggetti`, `pagine-classi` (test roots), `attese` (the recorded responses), `immagini`, `riferimento/tabella-modulo.txt` (expected output of form and table) | |
| `deploy/` | `psp.ini`, `psp.service` (systemd), `nginx.conf` | |
| `segnalazione/` | the report of the Blaise defects (sent: not to be touched without the user's OK) | |

The sites with compiled code (`negozio`, `scheletro`, `bottega`) are PasBuild modules: `src/main/pascal/` with
`models/`, `dao/`, `controllers/` and `generated/`; `views/` (the views, outside the root) and `www/` (the root)
alongside. The file `generated/<sito>beans.pas` is written by the generator, lives in the repository and is
remade by `build.sh` at every build: if it changes, it goes into the commit together with the class that made
it change.

Commands, from the root:

    ./toolchain.sh                 # Blaise, PasBuild, basedb, migrationsdb, authdb, logkit, validator and mailkit at the versions in toolchain.version, under ~/.cache/psp
    ./build.sh                     # generator, then "pasbuild test" on all modules: expected "OK (306 tests)"
    ./build.sh compile -m pspd     # a PasBuild goal and options: here only pspd with its dependencies
    ./build.sh livetest            # the live tests: server and emporio (210 checks), scheletro (10), bottega (276): ALL OK (N checks); -m bottega for her alone
    ./build.sh snapshot            # the responses recorded in tests/attese: ALL OK (207 checks), 235 with the database servers and Redis; -p record rewrites them
    pspd/target/pspd --root=www --port=8080 --dev --db=messaggi=$HOME/.cache/psp/messaggi.sqlite \
        --uploads=$HOME/.cache/psp/uploads
    examples/emporio/avvia.sh 8090 --dev      # its tests: ./build.sh livetest -m pspd (57 checks)
    examples/bottega/avvia.sh 8091 --dev      # its tests: ./build.sh livetest -m bottega (276 checks)

Every run of the live tests appends its memory measurements (the lines "da N a M kB", passed or
failed) to `~/.cache/psp/memory-checks.log`: date, commit, outcome, growth in kB, starting memory,
title, tab-separated. `PSP_MEMORY_LOG=FILE` moves it, `PSP_MEMORY_LOG=` turns it off.

    examples/scheletro/avvia.sh 8080 --dev    # its tests: ./build.sh livetest -m scheletro (10 checks)

- `toolchain.version` pins the versions: Blaise at commit `6d6f9b6a` of 2026-12-25 (90 commits after the v0.17.0 release),
  PasBuild 1.12.0, the commit of the `basedb` library. `toolchain.sh` prepares them under `~/.cache/psp`
  (`PSP_TOOLS` for another folder): Blaise is compiled from its sources in stages, starting from the binary
  of the same release: the pinned commit, then the pinned one compiled by itself (one minute in all), each
  stage with the base library of the sources it compiles (`--rtl-src`). `BLAISE_BRIDGE` is empty: it is for
  pinning a commit newer than the release, which its binary can no longer compile. `basedb`, `migrationsdb`, `authdb`, `logkit`, `validator` and `mailkit` are cloned and installed into PasBuild's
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
- The server's live test (`pspd/src/test/pascal/server.livetests.pas`, 153 checks; `./build.sh livetest -m pspd`
  runs it with the emporio's test purchase: 210) starts `pspd` on `www/` and checks static files, refusals,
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

## Live tests in Pascal (the `testclient` module)

The `testclient/` module (in English, with nothing of this project inside: `testclient/README.md`) is a
library for testing a site live: it starts the compiled program on a free port, talks to it over HTTP
like a browser (cookies, forms with the token, uploaded files) and says what it expected and what
came instead. The tests are `blaise.testing` tests in the site's `src/test/pascal`; inside a method,
`Check('title')` opens a check, and one that fails does not stop the others.

- The scheletro uses it (`examples/scheletro/src/test/pascal`, 10 checks) and so does the emporio, which
  is not a module: its tests live with the server's (`pspd/src/test/pascal/emporio.livetests.pas`, 57
  checks; `./build.sh livetest -m pspd`). The bottega has all of hers (`examples/bottega/src/test/pascal/bottega.livetests.pas`, 265 checks:
  shop, reserved area, second factor, external provider, API, mail relay; they want `python3` for
  `tools/codice.py`, `fornitore_finto.py` and `relay_finto.py`). The server has its own next to the
  emporio's (`server.livetests.pas`: ten tests, one per subject, that can also be run alone:
  `tools/livetest.sh pspd/target/TestRunner 16 --suite TServerLiveTests.ClassesInPages`). Many visitors at
  once are a `TLoadTask` (`testclient.load`, `RunParallel`); signals, the process number and the memory
  come from `TTestSite` (`Signal`, `Pid`, `MemoryKb`). The bottega module already had a test program, which prints the site's
  rules for the recorded responses: now `testrunner.pas` runs the live tests with `LIVETEST=1` and prints the
  rules (`regole.pas`, `PrintRules`) otherwise. A program that ends by itself (a refused start,
  `--migrate-status`) is waited for with `WaitExit`; one that starts again on the same port takes it
  with `UsePort`; the output of a command (`python3 tools/codice.py …`) comes from `CommandOutput`. A test that must look at or change the database does it with `pspdb`
  (`TPspDbSession`), not with the `sqlite3` program.
- The test program is among the tests `./build.sh` compiles and runs, but it **really tests only with
  `LIVETEST=1`**: without it it says the tests were skipped and exits with 0. So whoever runs them goes
  through `tools/livetest.sh PROGRAM N`, which sets the variable and demands the last line
  `ALL OK (N checks)`: skipped tests, or a check that vanished, are an error. `./build.sh livetest -m
  scheletro` does this.
- The HTTP client is its own (`testclient.http`, on `Net.Sockets`), not the one of Blaise's library: it
  must send an address as written (`/../README.md`) and read every header line, repeated ones included
  (two `Set-Cookie`); Blaise's keeps the headers in a dictionary by name (read in the source, not tried).
- Limits: plain HTTP to 127.0.0.1 only, one connection per request; of a cookie only the name is looked
  at (not path, domain, expiry); no JavaScript and no HTML parsing.
- Work folders under `~/.cache/psp/NAME` (`SetWorkRoot`), removed when the test ends; `LIVETEST_KEEP=1`
  keeps them. Its own tests (22) use a fake HTTP server inside the test program.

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
| `pspproblem.pas` | errors in JSON (RFC 9457, `application/problem+json`) and the rule that says who speaks JSON (`Accept`, then the type of the body) |
| `pspimageinfo.pas`, `pspgd.pas`, `pspimage.pas` | kind of a file from its signature and dimensions of an image from its header; binding to `libgd` and to TurboJPEG; resizing and cropping of uploaded images |
| `psppassword.pas`, `psptotp.pas` | on top of the `authdb` library (https://github.com/francescotinti/authdb: the engine's names, Italian messages): password hashes, one-time tokens; the time-based codes of the second factor |
| `pspratelimit.pas` | limit on attempts per key |
| `pspauth.pas` | who is logged in: `TPspAuth`, the class the site derives to say where the users are; login with name and password, kept in the session (`OBJECTS.md`, "Who is logged in"); personal tokens, single-use values and the second factor are kept in the database through the stores of the `authdb` library |
| `pspbean.pas`, `pspbeangen.pas` | site objects in the pages, controllers (`TPspController`), interceptors; the generator of the binding (program `tools/pspbeans`) |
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

## The interpreter (`pspscript.pas`)

It reads the text produced by the translator, builds a tree once and runs it at every request.
The compiled tree (`TPspCode`, `TPspNode`) is cached and shared among requests: **at run time a node is
never written to**; if one is needed, a new one is created. A modified page (or one of its included files, or
`before.psp`) is read again at the next request: the cache looks at the modification date and size of every
file the page depends on.

- **It understands**: `var`, `const`, `type` (records, type names, classes), procedures and functions (parameters
  by value, `const`, `var`; local variables; `Result`; `forward`; recursion), `if`, `while`, `repeat`,
  `for … to/downto`, `case` (also with ranges), `try … except`, `try … finally`, `Exit`, `Break`,
  `Continue`; 64-bit integers, reals, strings, characters, booleans, `array of`, records.
- **Predefined functions**: `Write`, `IntToStr`, `StrToInt`, `StrToIntDef`, `FloatToStr`, `StrToFloat`,
  `Length`, `Copy`, `Pos`, `Trim`, `UpperCase`, `LowerCase`, `Inc`, `Dec`, `Chr`, `Ord`, `Abs`, `Round`,
  `Trunc`, `SetLength`, `Delete`, `Insert`, `High`, `Low`.
- **The Pascal that the pages see** is the classic one, not the Blaise dialect: strings counted from 1,
  `Pos` gives 0 if it does not find. `and` and `or` always evaluate both operands. `StrToInt` of a text
  that is not a number is an error. `Inc(X, N)` and `Dec(X, N)` with two arguments are accepted; `Abs` of an
  integer gives an integer; `div` with a real is an error.
- **Type checks happen when running**, not when reading: an assignment with the wrong type is a run-time
  error on that line, not a compile error.
- **Errors**: in Italian, with file, line and column of the page (or of the included file). Compile
  error: the position of the offending name; run-time error: the start of the statement. Names
  come out in lower case.
- **Isolation**: the script does not see files, processes or the network; only the predefined functions and the
  objects registered one by one (`TPspHost`).
- **Limits per execution**: twenty million statements, 8 MB of output, 8 MB for a text built with `+`
  (`MaxText`), 200 calls one inside another, nesting of expressions and statements, one million objects. Exceeding them gives an "errore di limite" ("limit error") with
  line and column, which `except` does not catch, and a 500; the server carries on. There is no cap on time or on
  overall memory per page: the caps are on the statements executed and on the length of each text. Every page runs in the connection's fibre,
  with 4 MB of stack (reserved, not occupied).
- **Not there**: fixed-length arrays, sets, `with`, `raise`, `on E: … do`, local constants,
  nested procedures, `Variant`.
- A real literal with more than 15 digits or an exponent beyond ±22 may differ in the last digit from what
  Free Pascal would write; `FormatNumber` of a huge number (`1.5e300`) writes all the digits. Of
  `FormatDateTime` the codes `t`, `c` and `ddddd` are missing (an error says so).
- **Dates**: the types are records declared by the host (`TPspHost.AddRecordType`): a single one for the whole
  program, created at start-up, shared between requests and never modified. A member that is not a field is a
  host function named "type.member" that receives the record first (`CallHost`). Like every record they are
  copied on assignment; they cannot be compared with `=`, written with `Write` or stored in `Session`.
  `ParseDate` and `MakeDate` do not check that the date exists and do not look at what follows the text (that is
  how Blaise does it): the checks are functions of ours, `IsDate`, `IsTime`, `IsDateTime` on a text and
  `IsValidDate`, `IsValidTime`, `IsValidDateTime` on a value. Blaise's `DateAddDays` and `DateDiffDays` go through
  an instant (nanoseconds in 64 bits): outside the years 1678–2262 they give a wrong date with no error. Towards a
  database a date travels through `BindDate`, `BindTime`, `BindDateTime` of `basedb` (PostgreSQL receives it with
  its type, the others as ISO text); `DB.FieldDate`, `DB.FieldTime` and `DB.FieldDateTime` read a date column or
  an ISO text as integers (`AsDate`, `AsTime`, `AsDateTime`, `DbParseIsoDateTime`), of any year; `DB.FieldFloat`
  of a date is an error. In the site's objects (`pspbean`) `TDate`, `TTime`, `TDateTime` and `TInstant`
  are allowed types for properties, parameters and results; `CopyTo`, action arguments, `MapRow` and `PspJsonOf` (ISO
  text) know them (`doc/en/OBJECTS.md`). The zero date (`0000-00-00`) travels as `NULL` (measured on 2026-12-19: written as text,
  PostgreSQL refuses it, MariaDB and MySQL 8 accept it in a `cast`, SQLite keeps it). A `TInstant` travels through `BindInstant` (universal time; `timestamptz` on PostgreSQL)
  and is read back with `DB.FieldInstant` (`AsInstant`), only for the years 1678–2261. The real number of `AsMoment` is now only used by `DB.Field`, which writes a date the
  way SQLdb wrote it (`9-12-26`).

### Classes in the pages

A page can declare classes (`type T = class … end`) and create objects. The test pages are in
`tests/pagine-classi` and are tested by `server.livetests.pas`. How to write them is in the manual ([`MANUAL.md`](MANUAL.md),
"Classes in the page").

- **There is**: fields, methods, constructors with arguments, `Self`, members used by name inside methods, `nil`,
  `=` and `<>`, `T = class;` for two classes that refer to each other, objects in arrays, records, parameters and
  results; `class(Base)`, `virtual`, `override`, `abstract`, `inherited` (also on its own), `is`;
  `private`, `protected`, `public`, `property … read … write`.
- **Visibility**: checked at compile time (`CheckVisible`) where the member is named: `private` holds
  for the class alone (like Delphi's `strict private`, not for the whole unit), `protected` also for those
  that extend it. **Properties**: `nkProperty` holds the node that reads and the one that writes (a field or the
  call of a method); writing through a method builds the call at run time, because
  the tree is shared among requests and is not touched.
- **Inheritance**: the extending class copies the base's lists of fields and methods and appends its own
  at the end, so the positions stay the same; `override` puts the new procedure in place of the base's
  one, a method redeclared without `override` goes at the end (it hides, it does not replace). `inherited` is
  `nkCallInherited`, with the procedure already chosen at compile time. A type is fine if the object's
  class is the expected one or one that extends it (`DescendsFrom`), checked at run time.
- **How it is made**: an object is a `TPspInstance` (value `vkInstance`, type `tyClass`); a method is a
  script procedure with `Self` in slot 1, called by going through the method list of the object's
  class (`nkCallMethod`); `Classe.Create` is `nkNew`.
- **Memory**: the execution keeps the list of the objects created and at the end of the page empties their fields
  (`ReleaseInstances`): with ARC two objects that hold each other would never be released.
  Measured with `server.livetests.pas`: 6000 requests of a thousand objects in pairs each, memory steady (from 19,368 to
  19,432 kB). The cap is one million objects per page.
- **Boundary with the host**: a page object given to a site object is a run-time error; a
  page class cannot have the name of a host type.
- **Objects in `Session` and `Application`**: whoever stores them declares it (`TPspHostObject.AcceptsPageObjects`).
  The argument is serialised (name of the class, then name and value of every field, with the lengths written;
  arrays, records and objects inside the object included) into a `vkSnapshot` value, which `PspEncodeStored` writes
  with the marker `o`; on reading, a new object is born of the class that the page declares with that name,
  without running the constructor, and the fields are filled by name according to today's type. It is a copy:
  no object is shared among requests. Limits: 32 levels (a cycle is an error), no host
  objects in the fields, shared references duplicated; a compiled site object that reads that
  key receives an error (`ForBean` in `pspengine.pas`).
- **Interfaces** (`type I = interface … end`, `interface(Base)`, `class(Base, I1, I2)`): an interface is
  a `TPspType` of kind `tyClass` with `IsInterface`, with no fields and all its methods without a body; it does
  not enter `TPspCode.Classes` and cannot be created. The class keeps in `Interfaces` those it implements (the
  base's too) and `CheckImplements` checks at compile time that it has every method, `public` and with the same
  header. `DescendsFrom` also holds for an interface (assignments, parameters, `is`, stored objects). A call
  from a variable of the interface type is an `nkCallMethod` with `ByName`: the position of the method in the
  interface is not the one in the class, so at run time the method is looked up by name in the object's class
  (from the last: one redeclared without `override` applies too).
- **There is no**: class methods, overloads, indexed properties, properties and GUIDs in interfaces,
  destructors, `as` and
  type conversions.
- Additional reserved words: `class`, `constructor`, `destructor`, `inherited`, `is`, `interface`.

The site that uses them is `examples/bottega`: the pieces of page that come up several times are classes declared
in `examples/bottega/views/before.psp` (`TComponente` with an abstract `Scrivi`; `TVetrina`; `TCampo` with
`TCampoTesto` and `TCampoParola`; `TPassi`) and the views write
`TCampoTesto.Create('nome', 'Nome', 'text').Scrivi`. A product's page shows the "Visti di recente" ("Recently
viewed"): a `TVisti` object of the views kept in `Session`, without a line of compiled code; it is remembered
only for those who already have a session, so that a public page does not open one.

## The HTTP layer (`psphttp.pas`)

Our own, on top of the TCP connections and the fibres of the Blaise library: one fibre per connection, requests
one after another until the client closes. The page runs in that same fibre. Fibres are reused: when a
connection is finished they wait for the next one, and new ones are created only when all are busy (up to 256
stay ready).

The use of fibres was compared with the example by the author of Blaise
([blaise-microservice-demo](https://github.com/graemeg/blaise-microservice-demo)): there, there is
`THttpFiberServer` with `SpawnFiber` and `RunSchedulerMC(0)`, and child fibres awaited with `TTaskGroup`. Here
`SpawnFiber`, `RunSchedulerMC` and the library's reads and writes remain; in place of the rest there is
our own code, born because of the defects listed below. Those of `THttpFiberServer` are gone today, but it
cannot take the place of ours (comparison of 2026-12-19, [`HISTORY.md`](../HISTORY.md)): its fibres have the
library's stack (64 KB, the pages want 4 MB), it gives neither the visitor's address nor the query as it
arrived, it has no timeouts and no orderly shutdown, and it accepts requests that ours refuses. The shared data (sessions, `Application`, page
cache, limit on attempts) are protected by `psplock.pas`, a system mutex: between `Lock` and
`Unlock` nothing is done that suspends the fibre.

- Requests are read by a reader of our own (`TPspRequestReader`): one block per connection (4 KB, doubled
  if the headers do not fit) and the body received straight into its text, without the library's `Read` and
  `ReadFull` (see below, memory above 2 KB).
- HTTP/1.0 and 1.1; persistent connections (in 1.0 only if asked for); `HEAD` without a body; response in a
  single send. Every response carries `X-Content-Type-Options: nosniff`.
- **Security headers**: every response that goes through the site (pages, files, errors, redirects) also
  carries `X-Frame-Options: DENY` (the page is not shown inside another site's frame),
  `Referrer-Policy: strict-origin-when-cross-origin` and `Cross-Origin-Opener-Policy: same-origin`. A page or
  a controller that sets one of these (`Response.AddHeader`, `Header`) wins: the server does not add a
  second one. The site changes them in the site file (`--context`), for everything or by address:
  `<security frame="sameorigin"/>`, `<security path="/api" frame="allow" referrer="off" opener="off"/>`.
  `frame`: `deny`, `sameorigin`, `allow` (no header); `referrer`: a `Referrer-Policy` policy or `off`;
  `opener`: `same-origin`, `same-origin-allow-popups`, `unsafe-none` or `off`. For an address the rule
  of the longest path covering it applies; what it does not write it inherits from the rule of the shorter
  path (`/admin` from `/`), and failing that from the default; the order in the file does not matter; two
  rules on the same path stop the start. The responses the server gives before reaching the site (a request
  that cannot be read: 400, 413, 431) do not carry them.
- **`Content-Security-Policy`**: the site declares it, the engine has none of its own (it does not know
  what a site loads): `<security csp="default-src 'self'; frame-ancestors 'none'"/>`. The text goes into the
  header as it is; at start only the form is checked (one line, ASCII, every directive with its name), not
  the meaning. `csp-report-only="…"` sends `Content-Security-Policy-Report-Only`: the browser reports in
  its console what it would block, without blocking it; it is the way to try a policy. The two can be there
  together. By address like the others (`<security path="/admin" csp="…"/>`), and inherited the same way: a
  rule for `/admin` that does not write `csp` has the site's; to have none, `csp="off"`. A page or a
  controller that sends its own wins. There is no `nonce` for scripts written inside pages, nor a
  collector for reports (`report-to` can be written in the policy, but the server has no address receiving
  them). In the examples: the scheletro enforces it (`default-src 'self'; base-uri 'self'; form-action 'self';
  frame-ancestors 'none'`: scripts, style and images only from the site, nothing written inside pages), the
  bottega sends it as `csp-report-only`; `deploy/psp.ini` has the example for a pages-only site. Tested on
  2026-12-24 in Firefox with that policy enforced: the drawing of `QrCode` (an SVG inside the page) shows,
  the style of a site file applies, a style and a script written inside the page are blocked. With nginx in
  front the headers are set by the server, not by `add_header`: otherwise they arrive twice.
- **HSTS** (`Strict-Transport-Security`), only if the site asks for it: `<security hsts="31536000"/>` in the
  rule for the whole site (without `path`: the browser remembers it by the site's name), with
  `hsts-subdomains="true"` for the names below. The server sends it only to requests the proxy declares as
  arrived over HTTPS (`X-Forwarded-Proto: https`), so it wants `--trust-proxy`: without it the start stops
  and says so. It is off unless asked because it cannot be taken back from the server: a browser that
  received it refuses HTTP for that name for all the seconds written. To remove it, write `hsts="0"` and
  wait for the visitors to come by again. Better to begin with a short duration (`hsts="300"`). There is no
  `preload`.
- Body with `Content-Length`, up to `--max-request`: beyond it, 413.
- After a refusal it closes only the writing side and discards what the client is still sending, for 2
  seconds at most and up to twice `--max-request`, then closes: this way the refusal can be read (closing at
  once makes the system cut the connection, and the response may be lost).
- It refuses and closes: malformed request line (400), unknown version (505), address over
  8 KB (414), headers over 64 KB or more than 100 (431), header name with spaces or continuation
  lines (400), two different `Content-Length` (400), `Transfer-Encoding` (501: in front there is a
  proxy that sends the length). A wrong `%XX` or a `%00` in the path gives 400.
- A response header or a cookie with a line break is refused: a page cannot split the response.
- The visitor's address (`REMOTE_ADDR`) is that of the connection; with `--trust-proxy` the last one
  in `X-Forwarded-For`.
- It listens only on 127.0.0.1. **Without `--read-timeout` it has no timeouts**: an idle connection stays
  open until the client closes it. With `--read-timeout=SECONDI` a connection that is silent for that
  time, reading or writing, is closed: before a request, between one request and the next, in the middle
  of a request (the count restarts at every piece received: someone who sends a byte every now and then is not
  stopped). It is off unless asked for because with the timeouts the memory of a server rises by 2-3 MB in the
  first ten thousand requests before stopping, and the memory checks of `server.livetests.pas` are calibrated without them
  ([`HISTORY.md`](../HISTORY.md), 2026-12-18). In front there must **always** be a proxy with its own timeouts,
  such as nginx, even when testing on an exposed machine.

**Shutdown**: SIGTERM or SIGINT → `/ready` (on the status port) turns to 503, and from then on every answer
closes its connection; for `--stop-delay` seconds (0 if not written) the site keeps serving everything; then it
stops listening, and a request that arrives on a connection left open gets `503` with `Retry-After: 5` and
`Connection: close` (it has not started: whoever sent it may send it again); the requests in progress are
waited for (at most 10 seconds), the sessions are saved (with `--sessions`), it exits with 0. That 503 comes
from the HTTP layer: it does not carry the site's headers and does not appear in the request logs. Wrong options → exit code 2. Port in use or `global.psp`
failed → exit code 1.

**In production**: the program (`pspd` or the site's own) as a systemd service behind nginx with an HTTP proxy
(`deploy/`). The real cap on the request body and the timeouts on the whole request must be set in the
proxy.

Measurements (50 clients, same machine, 24 threads): static file 80,000 requests per second on persistent
connections and 25,000 with one connection per request; `www/index.psp` 80,000 and 18,000. Memory: steady
(less than 2 bytes per request over 100,000 requests, in all cases: files, pages, errors, with and without
persistent connections); with 10,000 sessions open, the cap, 33 MB. The other measurements are in
[`PRESTAZIONI.md`](../PRESTAZIONI.md); never measure on a server started with `--dev`.

## Health (`pspstatus.pas`)

With `--status-port=PORT` the program opens a second port, it too on 127.0.0.1 only, for whoever watches the
service (systemd, a load balancer, a script): it is not the site's port, so the proxy does not forward it and
it cannot be seen from outside. Without the option it is not there. It is the "health" of Spring Boot
Actuator on its management port.

| Address | Answer |
|---|---|
| `GET /live` | 200 and `{"status":"ok"}` as long as the program answers |
| `GET /ready` | 200 if it can serve requests, 503 if a check does not pass; in JSON, check by check |
| `GET /metrics` | the metrics, in the Prometheus text format ("Metrics", further down) |

    {"status":"fail","checks":[{"name":"server","status":"ok"},{"name":"db:main","status":"fail","problem":"…"}]}

The checks of `/ready`, in this order:

- `server`: it does not pass once the stop signal has arrived ("arresto in corso");
- `db:NAME`, one per database of `--db`: a connection and a statement that reads (`select 1`; on SQLite the
  catalogue, because `select 1` does not touch the file);
- `sessions`, only with sessions in Redis or Valkey: a `PING` (with sessions in a database the check of that
  database is enough);
- the site's own, under their `id`: classes that descend from `TPspHealthCheck` (`OBJECTS.md`, "The site file");
  the bottega has one, on the photo folder, and shows checks and numbers at `/admin/stato`
  (`PspStatus()`: it is there even without `--status-port`);
- `jobs`, only in a site with `<job-queue>` and with jobs switched on: it does not pass if whoever runs
  the jobs could not read the queue the last time it tried (the database does not answer, the table is
  missing). Failed rows do **not** make it fail: a job gone wrong does not take the program out of
  service; they are counted in the metrics, and that is where the alarm goes.

The outcomes of databases, sessions and site are kept for 5 seconds (`PspHealthCacheMs`): whoever asks often
does not weigh on them, and a fault shows at most 5 seconds later. The shutdown is looked at on every request.
When the port answers, startup is over: migrations and startup code come before listening, so there is no
"starting" check. Other requests get 404, a method other than `GET` and `HEAD` gets 405. The answers do not
go through the request logs.

### Who reads `/ready`, and the shutdown

At shutdown (SIGTERM) `/ready` turns to 503 at once, and with `--stop-delay=SECONDS` the site keeps serving
everything for that long before it stops listening. The wait is useful **only to something that polls
`/ready` by itself**, and must be longer than the time it needs to notice (polling interval times the number
of failures it wants):

- a load balancer with active checks (HAProxy with `option httpchk`, NGINX Plus with `health_check`) or
  Kubernetes (`readinessProbe`) take the program out of rotation before it stops listening, and from then
  on send it no more requests;
- **open-source nginx polls nobody**: it notices a missing program only when a real request fails
  (`max_fails`, `fail_timeout`), and with a single server in the group it never excludes it. With it the
  wait only makes the shutdown longer: leave it at 0. What protects the requests is `proxy_next_upstream
  error timeout http_503` with **at least two programs** behind it: the refused connection and the 503 of
  the shutdown go to the other one. A non-idempotent request (`POST`) already sent is not retried by nginx,
  so whoever sends one in those seconds sees the 503;
- with a single program behind the proxy, during a restart whoever arrives gets an error for a few seconds
  (502 from the proxy, or the 503): no option avoids it.

Verified with a search on 2026-12-25 (active checks only in NGINX Plus, `max_fails` ignored with a single
server, non-idempotent requests not retried since 1.9.13): from the search results and the nginx mailing
list, not by reading the nginx.org pages directly.

Worth knowing: a check waits as long as the database does (up to the statement timeout, 5 seconds): with a
stuck database `/ready` answers late, not at once. The text of `problem` is the driver's or the site's: the
port is for whoever administers the machine and must not be forwarded.

### Metrics (`pspmetrics.pas`)

`GET /metrics`, on the same port, gives the program's counts in the Prometheus text format
(`text/plain; version=0.0.4`): a collector reads them every so often and makes charts and alerts out of
them. It is Spring Boot's `/actuator/prometheus`.

| Metric | Type | What it counts |
|---|---|---|
| `psp_requests_total{class="2xx"}` (from `1xx` to `5xx`) | counter | the site's answers by class of status, including those given by the HTTP layer (400, 413, the 503 of the shutdown) |
| `psp_request_duration_seconds` | histogram | the time from the headers read to the answer written: buckets at 5, 10, 25, 50, 100, 250, 500 ms, 1, 2.5, 5, 10 s (`_bucket{le="…"}`), sum (`_sum`) and count (`_count`) |
| `psp_requests_in_flight`, `psp_connections_open` | gauge | requests in progress and connections open on the site's port |
| `psp_sessions` | gauge | sessions in the memory of this program |
| `psp_db_connections_in_use{db="NAME"}` | gauge | connections the pages are using, by database |
| `psp_db_connections_idle` | gauge | connections to database servers kept aside, all together |
| `psp_pages_cached`, `psp_page_compilations_total` | gauge, counter | compiled pages in memory, and how many compilations since startup |
| `psp_mail_sent_total`, `psp_mail_failed_total` | counter | letters that left and letters that did not |
| `psp_rate_limit_refusals_total` | counter | attempts beyond a limit (`Server.RateLimit`, the login limits) |
| `psp_jobs_running` | gauge | background jobs running right now (only with jobs switched on, like the three rows below) |
| `psp_job_runs_total{job="ID"}`, `psp_job_failures_total{job="ID"}` | counter | the finished runs of each declared job, and those that ended with an error |
| `psp_job_queue_rows{state="ready"}`, `{state="failed"}` | gauge | the rows of the queue that are waiting, and those that used up their attempts; counted again every 5 seconds by whoever runs the jobs |
| `psp_log_events_discarded_total` | counter | log lines dropped by a full `Async` queue |
| `psp_uptime_seconds`, `psp_memory_resident_bytes`, `psp_stopping` | gauge | seconds since startup, memory of the process now (Linux only, from `/proc/self/statm`), 1 after the stop signal |

Worth knowing:

- **no labels per address**: with addresses that carry parameters (`/prodotto/7`) the series would grow
  without a cap. To learn which page is slow there is the request log;
- requests to the status port are not counted;
- the counts start from zero at every startup, and belong to this program: with several programs behind the
  proxy the collector asks each one;
- a count is an atomic sum, with no locks. Measured on 2026-12-25 against the previous program
  (`ab -k -n 40000 -c 64`, with 1 and 4 threads, `index.psp` and a static file, two series of three): no
  difference outside the noise (the page: 12,340 against 12,380 per second with one thread, 38,350 against 39,040
  with four);
- durations have millisecond precision: below that, a request counts zero in the sum.

The text was read with the reference parser (`prometheus_client` for Python: 16 families, no error); the
format was verified with a search on 2026-12-25 (the prometheus.io page was not read directly). Not tried
with a real Prometheus; `deploy/prometheus.yml` is an example of how to point it at the status port.

## Background jobs (`pspjobs.pas`)

A compiled site can declare jobs that run by themselves, outside the requests: classes that descend from
`TPspJob` (`pspbean`), in the site file (`OBJECTS.md`, "The site file"). It is Spring's `@Scheduled`.

    <job id="logCleanup" class="TLogCleanupJob" at="03:40"/>     <!-- every day at that time -->
    <job id="reminders" class="TReminderJob" every="10m"/>       <!-- every ten minutes -->

- `every`: a number with its unit (`30s`, `10m`, `6h`, `1d`), from one second to thirty days. `at`: a
  time of the day (`03:40`), the machine's. One of the two.
- They run inside the program, in fibers of their own: at most `--job-workers` at once (1 when not written,
  up to 16; 0 turns them off), and the same job never twice at once. A job that lasts longer than its
  interval starts again as soon as it ends, once: missed runs are not made up.
- At every run the object is new, with a database session of its own and with DAOs and services injected
  as into a controller. There is no request: session, form, response and uploaded files give an error that
  says so. There are `Db()`, the values of `Application`, the mail (`SendMail`, `SendMailLater`,
  `MailHtml`, `MailReplyTo`, `MailCc`, `MailBcc`, `MailAttach`, `MailEnabled`; not `MailAttachUpload`),
  `PublicUrl`, the logs (`LogInfo`…).
- An exception that leaves `Run` is a failed run: an `error` line of the logger `psp.jobs` ("lavoro
  logCleanup: fallito dopo 3 ms: …"); a transaction left open is rolled back, and the job starts again at
  the next run. A successful run is a `debug` line.
- **The schedule lives in memory**: every start begins anew. An `at` job whose time falls while the program
  is down is skipped until the next day. An `every` job makes its first run after one interval, but at most
  one minute after startup (if it counted a whole interval, an "every day" job in a program restarted every
  day would never run).
- **Without `<job-queue>`** there is nothing else: a program restarted often runs an `every` job more
  often than its interval (for what must be done once a day: `at`), and with several programs on the same
  database each one makes its own runs (keep the jobs on in one only, `--job-workers=0` in the others).
- **With `<job-queue>`** the last run of every scheduled job is in the database, table `psp_job_runs`:
  whoever is about to make a run asks for it there, and gets it only if the last one is older than the
  interval (for an `at` job: than half a day). Among several programs on the same database the run is
  therefore made by one only, and a restarted program does not repeat an `every` run just made: it picks
  up from where it was. If the database does not answer the run is skipped, with an `error` line, and
  tried again after a minute. The clocks of the programs must agree within a few seconds.
- The time of `at` is computed when the previous run starts: on the day the clocks change the run falls an
  hour early or late.
- At shutdown no new job starts (from the signal, also during `--stop-delay`); the one running is awaited
  together with the requests, within the same 10 seconds, then the program exits and the job is left
  halfway (the open transaction is rolled back by the database). A long job looks at `Stopping()` between
  one step and the next.
- A job that calls a C library (SQLite, libpq) holds a server thread until the call returns, like a page.
- `pspd` with pages only has no jobs: compiled classes are needed.

Tried in the engine tests (the schedule with the time given by the test, a run with its DAO, a failing
run, what the file refuses) and live in the bottega (its job made to run every second; `--job-workers=0`).

### The queue (`pspjobqueue.pas`)

A job may have no schedule and run when an object of the site asks for it: `queue="true"`.

    <job-queue db="bottega"/>
    <job id="orderMail" class="TOrderMailJob" queue="true" attempts="5"/>

    Enqueue('orderMail', Code);                   // from a controller, a service, another job
    EnqueueLater('orderMail', Code, 600);         // not before ten minutes

- The queue is the table `psp_jobs` in the database named by `<job-queue>` (one per site). It is created, with `psp_job_runs`,
  by the compiled step `TPspJobTableStep`, to be registered in the site's program with its number
  (`PspAddMigrationStep('bottega', 15, '015 lavori', TPspJobTableStep.Create())`), like the tokens table.
  The statements are the same on SQLite, PostgreSQL, MariaDB and MySQL (tried in the tests on all of them).
- `Enqueue` writes the row with the caller's data session (`Db()`): inside a transaction open on that
  database the job exists only if the transaction is committed (the order and its letter are born
  together, or not at all). The text given to the job (at most 32 KB) is an identifier, not the whole
  data: the job reads them again.
- Whoever runs the jobs looks at the queue once a second (at once, if the job was asked for in the same
  program), takes the ready row that has waited longest and creates the job like the scheduled ones, with
  `Payload` (the text) and `Attempt` (which attempt it is, from 1). Succeeded: the row goes away. Failed:
  it goes back to the queue after 30 seconds, then twice as long each time (at most an hour), as long as
  it has attempts (`attempts`: 5 when not written, at most 20); then it stays in the table as failed
  (`state` 2: 0 is ready, 1 running) with the reason in `last_error`, until somebody removes it.
- **"At least once" delivery.** A row taken by a program that dies halfway becomes ready again after 5
  minutes (`PspJobLockSeconds`) and the job runs again; the same if the job succeeded but the row could
  not be removed. A queued job must stand running twice (a letter may leave twice), and last less than 5
  minutes: beyond that, another fiber takes it again while it is still running.
- A row is taken by one only: the statement that marks it "running" touches it only if it is still ready.
  Several programs on the same database can therefore empty the same queue.
- **Mail in the queue**: `SendMailLater(recipient, subject, text)`, in controllers and jobs, is
  `SendMail` that does not wait for the relay. The letter becomes a row of the queue (job `psp.mail`, the
  engine's own: it is not declared), with the HTML, the reply address and the copies prepared before; it
  leaves a moment later, and if the relay does not answer it is tried eight times in a little over an
  hour, then it stays among the failed with the reason. It carries no attachments (`SendMail` sends
  those, also from a queued job of the site) and fits in 32 KB. The writer's mistakes (invalid address,
  mail not configured, no `<job-queue>`) come out at once, as for `SendMail`; whether the letter left is
  told by the logs, not by the controller. It may arrive twice. At shutdown the letters still in the
  queue stay there, and leave at the next start.
- At startup a site with `<job-queue>` stops if the two tables are missing from the database, saying
  which step creates them.
- With `--job-workers=0` the program enqueues and does not run: the rows wait for a program that runs
  the jobs.
- A trouble with the queue (the database does not answer, the table is missing) is an `error` line of
  `psp.jobs`, written once until it changes. A row of a job the site file no longer declares fails at
  once.
- `Enqueue` and `EnqueueLater` are names taken in the site's objects (`TPspBean`): a class that had a
  method of its own with that name hides it.
- **Failed rows** are seen and dealt with by the site, from a page of its own (the bottega:
  `/admin/lavori`), with the functions of `pspjobs.pas` on the request's data session:
  `PspQueuedJobs(Db(), state, howMany)` gives the rows (`TPspQueuedJob`; `PspJobSummary` says in a few
  words what a row carries: for a letter, recipient and subject), `PspQueueCount(Db(), state)` how many
  there are, `PspRequeueJob(Db(), id)` puts a failed one back in the queue with its attempts starting
  over, `PspDiscardJob(Db(), id)` removes it (both touch only a failed row). For the declared jobs
  `PspJobs().Snapshot()` gives runs, failures, last run, duration, next run and last error (`PspJobs()`
  is `nil` with jobs switched off; the numbers are this program's since its start).
- There is no: priority among jobs, a job asked only once per key, `SendMailLater` in pages without a
  controller; an automatic cleanup of failed rows (they stay until someone removes them).

Tried in the engine tests, with the time given by the test, on the four databases: asked and done, a
failure and then success, three failures and the row among the failed, a job asked for later, an
abandoned row that becomes ready again, a job that asks for another, a rolled back transaction, `Enqueue`
and `SendMailLater` from a controller, a queued letter sent, two programs on the same scheduled job (one
makes the run), a restarted program that picks up from the last run. Live in the bottega: the order
confirmation goes through the queue (also through a relay with TLS); with the jobs off a row stays, and
a second program on the same database sends it; a failed row removed from the page, and one put back in
the queue and picked up at once; the metrics and the `jobs` check on the status port. Not tried: two programs running together on the same
queue under load; two programs writing the first row of `psp_job_runs` together.

## Checks on values (the `validator` library)

The checks on what a person writes live in a library of their own, `validator`
(https://github.com/francescotinti/validator, on the model of the `routines` of Apache Commons Validator; its
README says everything): check digits, codes (EAN, ISBN, ISSN, ISIN, IBAN, payment cards), IP addresses,
domains, e-mail, URLs, numbers (integers, decimals, percentages, amounts, with the separators declared by the
caller), dates and times (with a pattern: `d/M/yyyy`), texts with a shape (a regular expression with a limit
of steps), the Italian tax code, VAT number and postcode, the VAT numbers of the countries of the Union,
telephone numbers in the international form. The validators of numbers and dates **convert**: the value is
always in the form a program reads (`1234.50`, `2026-12-25`, `+390612345678`). Every validator is an object (`TValidator`) that gives a stable **fault** (`format`,
`checkdigit`, `tld`…) and, when the text is right, the value in its canonical form. It says that a value is
written right, not that it exists: no check opens a connection.

In the engine the layer on top of the library is `pspvalid.pas`: the validators **by name**
(`PspValidatorNamed`, `PspAddValidator` for those of the site), the **formats of the site** (`PspSetFormats`:
style of the numbers, patterns of date and time, symbols and decimals of amounts; the seven validators
`integer`, `decimal`, `percent`, `currency`, `date`, `time`, `datetime` follow them) and the **Italian text of
every refusal** (`PspFaultText`: it looks for `validator.fault`, then for the fault alone; `PspSetFaultText`
replaces them; the marks `{field}`, `{min}`, `{max}`, `{pattern}` are filled in a single pass, so a label that
contains a mark is not read again). Formats, added validators and texts are decided **before the server
starts** and then only read: there is no lock. They are used by `TPspForm` (`Check`, `CheckAs`, the default
messages of the old rules, `ErrorCode`, `Clean`: `doc/en/OBJECTS.md`, "Validators in forms") and by the pages
(`IsValid`, `ValueFault`, `ValueMessage`, `CleanValue`, `IsUrl`, `IsIban`: `tests/pagine/controlli.psp`).

The rules of the fields are declared once (`psprules.pas`, `TPspRuleSet`): in the `Rules` method of a
`TPspBean` class or in the site file (`<rules class>`, `<rules name>`, with `<field>`; `<formats>` and
`<message>` for formats and texts). `TPspForm.Validate(Oggetto)` builds the list at every call (the rules of
the class, then those of the file that take their place field by field, at the same point of the order),
takes from the request only the named fields, checks and copies. The rules of the file live in a registry
written at startup and then only read; `<formats>` is read before the rest of the file, because the rules
with limits are born with the formats of that moment.

The form remembers the rules it has seen (also those called one by one by the controller) and with them it
writes the block of a field in views (`Input`, `InputAs`, `TextArea`, `Select`, `Checkbox`, `Hidden`,
`ErrorBox`: `doc/en/OBJECTS.md`, "The field block in views"): HTML already made harmless, CSS classes in
English (`field`, `field-error`…), `required` and `maxlength` taken from the rules. `Prepare(Oggetto)` and
`PrepareAs(name)` make the rules known without checking, for the form not yet submitted.

`PspIsEmail` (`psputil.pas`) is `IsEmail` in pages, the
`Email` rule of `TPspForm`, the recipient of `Server.SendMail`, `--mail-from` and the recipients of the
`SMTP` appender. The domain after the `@` must end in a top-level domain of the IANA list that the library
carries (with its date: `TldListVersion`): a typing mistake (`gmail.cmo`) is refused, and so are the names
reserved for tests (`.test`, `.example`, `.invalid`). Scripts and examples use `example.com`. The list
ages: it is rewritten with the library's `tools/tlds.py`.

The rest (rules declared in the class or in the site file, the field block in views) is in the plan of
`NEXT_SESSION.md`.

## Logs (`psplog.pas` and the `logkit` library)

What the server writes about itself goes through hierarchical loggers, as in log4j (the library is `logkit`,
https://github.com/francescotinti/logkit: levels, appenders, layouts; its README has the whole format).

| Logger | What | Level |
|---|---|---|
| `psp.access` | one line per request: address, method, status, milliseconds, path, error if any; the same data one by one in the event's context (`request`, `address`, `method`, `status`, `millis`, `path`, `problem`) | `info` |
| `psp.page` | the error of a page (file, line, column, message), with `request`, `method`, `path` in the context | `error` |
| `psp.server` | startup, sessions loaded or not saved, the log configuration file read again or wrong | `info`, `warn`, `error`, `fatal` |
| `psp.migrations` | the migrations applied at startup | `info` |
| `psp.mail` | mail that does not leave | `warn` |
| `page.…`, `view.…` | what a page writes with `Log.Info` and the others: the name comes from the path (`/admin/ordini.psp` → `page.admin.ordini`; the view of a controller → `view.…`; a dot inside a name becomes `_`), with `request` and `path` in the context. At most `PspLogMaxPerPage` (1000) lines per request, texts cut at `PspLogMaxText` (8192 bytes) | the one the page asks for |
| `site.…` | what a site object writes with `LogInfo` and the others (`TPspBean`): `site.ClassName`, with `request` in the context | the one the object asks for |

**Without `--log-config`** the arrangement is the one it always was: everything on the program's output, the
message as it is (`--quiet` lets through `warn` and above, `--log-level` says it in full); requests are not
written. With `--log=FILE` requests go to that file, one line each (`2026-12-22T12:05:09 127.0.0.1
GET 200 3ms /index.psp`, the error in quotes at the end), and the error of a page is only in its line, not on
the output. Option errors, those that stop startup and the output of `--migrate-status` stay on the program's
output: they are for whoever starts it.

**With `--log-config=FILE`** the file decides, in log4j2's `.properties` format: appenders `Console`, `File`,
`RollingFile` (by size, by day, how many to keep, `filePattern` for where the files put aside go), `Memory`, `Async` (a queue in front of other appenders), `SMTP` (a mail for errors), `Socket` (the lines to another machine, over TCP or UDP), `Syslog` (the same, in the syslog format); a pattern layout (`%d %-5p %c
[%X{request}] %m%n`) or `JsonLayout` (one JSON line per event, with the context); a level per logger. An example:

    property.folder = /var/log/psp

    appender.server.type = RollingFile
    appender.server.fileName = ${folder}/server.log
    appender.server.layout.pattern = %d %-5p %c [%X{request}] %m%n
    appender.server.policies.time.interval = 1
    appender.server.strategy.max = 30

    appender.requests.type = RollingFile
    appender.requests.fileName = ${folder}/richieste.json
    appender.requests.layout.type = JsonLayout
    appender.requests.filePattern = ${folder}/archivio/richieste.%d{yyyy-MM-dd}.%i.json
    appender.requests.policies.size.size = 50MB
    appender.requests.strategy.max = 10

    rootLogger = info, server

    logger.requests.name = psp.access
    logger.requests.additivity = false
    logger.requests.appenderRef.a.ref = requests

Without `filePattern` the files put aside stay next to the file (`server.log.2026-12-21`, or `.1`,
`.2` when rolling by size only). With `filePattern`, as in log4j2, they go where it says: `%d{…}` is
the moment of what the file holds (`yyyy MM dd HH mm ss`) and also says how often `policies.time`
puts a file aside (with `HH` every hour, with only `yyyy-MM` every month); `%i` is a number from 1,
the highest being the newest; folders that are missing are created and can carry a date
(`archivio/%d{yyyy-MM}/…`). `strategy.max` deletes only files whose whole name can come from the
pattern: the other files of the folder are not touched. If a file cannot be put aside the lines stay
where they were. **A pattern ending in `.gz` compresses the files put aside**
(`archivio/sito.%d{yyyy-MM-dd}.%i.log.gz`): the file is moved under the name without `.gz` and compressed in a
thread of its own, without making whoever writes wait; when the compressed copy is whole it takes the place
of the file, with the same date. It is gzip written with the Deflate of the Blaise library
(`Compression.Gzip`: no system library), a megabyte at a time, so memory does not depend on the size of the
file; `gzip`, `zcat` and `zgrep` read it. `strategy.max` counts compressed and not yet compressed together.
At shutdown the compression is not waited for: a file left uncompressed is compressed at the next file put
aside (in the same folder). `.zip`, `.bz2` and `.xz` are refused. Measured on 2026-12-22 (JSON, 1 MB
files, 160,004 requests): 38.8 MB become 0.67 MB, every line whole; 76–78,000 requests per second with
compression and 76–79,000 without, same memory.

**A mail for errors**: an `SMTP` appender sends a mail when a line at level `error` or above arrives,
with the server's mail (`--mail`, `--mail-from`: without them the server does not start, and says so).

    appender.mail.type = SMTP
    appender.mail.to = guardia@example.com, capo@example.com
    appender.mail.subject = [negozio] %p %c: %m
    appender.mail.layout.pattern = %d %-5p %c [%X{request}] %m%n
    appender.mail.burstSummarizingSeconds = 300
    appender.mailqueue.type = Async
    appender.mailqueue.appenderRef.a.ref = mail

    rootLogger = info, server, mailqueue

- `subject` is a pattern like the one of the lines: in the mailbox two different errors are two
  different lines, and the same error is one conversation (one line, at most 150 bytes).
- In the text, before the line of the error, the last `bufferSize` lines (20) that arrived under that
  level: what happened just before. `triggerLevel` changes the level that sends the mail.
- `burstSummarizingSeconds`: an error equal to one already sent within those seconds is not sent again,
  it is counted; when the time is over (the server looks every second) a single mail says how many
  more there were (`[41 more] …`) with the last one. "Equal": same logger, level and exception class,
  and same message with its numbers masked ("order 41 failed" and "order 42 failed" are the same
  error).
- `maxPerHour` (30; 0 for none) is a ceiling in any case; the next mail says how many did not leave.
- Sending takes time: the appender goes **behind an `Async`**, as above, otherwise the request that
  causes the error waits for the relay. A mail that does not leave is only counted (it does not write
  to the logs: it would end up calling itself).
- The recipients must be addresses (checked at start-up). The fixed texts of the summary are in
  English (the library composes them). Host, port and sender are the server's: keys such as
  `smtpHost` in the file are refused.

**Without waiting for the disk**: an `Async` appender stands in front of others, with a queue and a
thread of its own (log4j's `AsyncAppender`); whoever serves the request puts the line in the queue and
goes on.

    appender.queue.type = Async
    appender.queue.appenderRef.a.ref = requests
    appender.queue.bufferSize = 1024
    appender.queue.blocking = true

    logger.requests.appenderRef.a.ref = queue

- `bufferSize` (1024 if not said) is the limit of the queue. When it is full, with `blocking = true`
  (the default) whoever writes waits: no line is lost, and a disk that stays slow slows the server as
  without the queue. With `blocking = false` the line is discarded: the server says so on standard
  error and on `psp.server` ("registri: N righe scartate…"), at most every `PspLogReloadSeconds`.
- On an orderly stop (`SIGTERM`), when the file is read again and at every exit with an error after
  the logs are set up, the whole queue is written (`PspLogShutdown`). **A program that is killed
  (`kill -9`, a crash) loses what was in the queue**: at most `bufferSize` lines per appender.
- Measured on this machine (fast disk, 80 000 requests a second, JSON into a rolling file): no gain,
  the queue rather costs between 0 and 5% (two series: 79 000 against 79-82 000 without the queue,
  then 74-75 000 against 77-78 000). It is for where a write can stop for milliseconds (network disk,
  busy disk): a case that was not measured.

`psp.access` without an entry of its own inherits from the root: requests end up with everything else. The
file is read again when it changes (it is looked at every `PspLogReloadSeconds`, 5 seconds), without a
restart; if the new one is wrong this is said once on `psp.server` and on standard error, and the previous one
stays in force. At startup a wrong file stops the program with file, line and reason (the reason is in the
library's English). `--log-config` does not go together with `--log` and `--log-level`. A startup that fails
(port taken, `global.psp` failed) is also a `fatal` event of `psp.server`.

**The request identifier.** Every response carries `X-Request-Id`: the one sent by whoever asks (a proxy), if
it is made of letters, digits, dot, hyphen and underscore and is no longer than 64 characters; otherwise a new
one (eight hexadecimal digits that change at every start, a hyphen, a count). It is in the context of the
events of `psp.access` and `psp.page` (`%X{request}`, or the `request` field in JSON): the line of the
request and that of its error are found by the same value.

**An appender that cannot write** (disk full, file moved away, mail that does not leave) counts the
events lost and does not stop the pages. The server says so every five seconds and at shutdown, on standard
error only (`registri: l'appender NAME non è riuscito a scrivere N eventi…`): through the logs the line
might end up in the same appender. **At an orderly stop** (SIGTERM) what an `Async` queue holds is written
before leaving: the stop waits for the appender behind, so with a stuck disk it lasts as long as the disk,
and with a silent relay five seconds for each mail in the queue.

**Levels changed while the server runs** (`psplog.pas`, for compiled sites): `PspLogLoggers()` gives the
loggers created so far (the root first, then by name), each with its own level, the level in force and the
names of its appenders; `PspLogSetLevel(Name, Level, Who, Problem)` changes the level of one
(`trace`…`off`; empty: back to taking it from above), also of a name that has not written yet
(`page.admin`: every page under `/admin`). The change does not touch the file: it holds while the program
runs and until the next re-read of the log file (that is, when the file changes), which puts back what the
file says; `psp.server` writes a `warn` line with who did it. It is not exposed to pages: a controller
calls it, behind the site's own checks (in the bottega `/admin/logger`, administrators only). With several
programs behind a proxy the change holds for the one that received the request. The idea is the levels page
of openutils-log4j.

**SIGHUP** reopens the log files (for whoever rotates them from outside, `logrotate`: within a second) instead
of stopping the program; this also holds for `--log=FILE`. `deploy/psp.service` sends it with
`systemctl reload`.

Writes: each event is a single `write`, nothing waits in memory; the writer composes the text outside any
lock, and each appender has its own for the write. Measured on 2026-12-22 on this machine (24 threads, `ab`
with 64 connections, a minimal page): 40,001 lines for 40,001 requests, all whole, also with the file rolling;
without a log 82–83,000 requests a second; with `--log` 68–81,000 in four runs (the previous hand-written
log: 77–84,000); with JSON and the file rolling 77–80,000 in two runs. `ab` has a single thread and at these
speeds it is the limit: small differences do not show.

**To another machine**: a `Socket` appender sends each line, as its layout composes it, to a collector
on the network (log4j's `SocketAppender`). With `JsonLayout` that is one JSON line per event, what the
TCP and UDP inputs of Logstash, Vector and Fluent Bit read.

    appender.far.type = Socket
    appender.far.host = logs.example.com
    appender.far.port = 5170
    appender.far.layout.type = JsonLayout
    appender.queue.type = Async
    appender.queue.appenderRef.a.ref = far
    rootLogger = info, queue

- `protocol` = `TCP` (when not said) or `UDP`; `connectTimeoutMillis` and `writeTimeoutMillis` (2000
  each), `reconnectionDelayMillis` (5000; 0 tries again at every line). `SSL` is TLS, below.
- Nothing connects at startup: a collector that is down does not stop the server. The first line opens
  the connection; the name is resolved at every connection.
- **A line that cannot be sent is counted and lost**, not kept aside; the server says so on standard
  error, as for any appender that does not write. After a connection that failed nothing is tried for
  `reconnectionDelayMillis`: meanwhile lines fail at once, without waiting.
- **TCP gives no receipt**: what left just before the collector went away can be lost without anyone
  knowing. Before each line the appender looks whether the other end has closed: a collector that was
  restarted is noticed at the first line after it (which is the one lost), a pulled cable only when the
  system says so.
- UDP: one datagram per line, at most 65,507 bytes; nobody says whether it arrived. When the name has
  several addresses (`localhost` is often `::1` before `127.0.0.1`) and the system reports a refusal, the
  next one is used.
- **It belongs behind an `Async`**: connecting, and sending to someone who does not read, make whoever
  serves the page wait up to the two timeouts. A `Socket` with no queue in front is accepted, and the
  server warns about it every time the file is read ("scrive in rete senza una coda davanti").
- SIGHUP closes the connection: the next line opens a new one.

Tested live in `server.livetests.pas` against `tools/ascolta.py` (a fake collector, TCP and UDP): the lines arrive,
the collector stops and starts again. Not tested: a real collector (Logstash, Vector), a real network with
its losses, a name that changes address.

**To a syslog server**: a `Syslog` appender is a `Socket` with the syslog layout (log4j's
`SyslogAppender`), for rsyslog, syslog-ng or the collector of a service.

    appender.sys.type = Syslog
    appender.sys.host = logs.example.com
    appender.sys.port = 514
    appender.sys.protocol = UDP
    appender.sys.appName = bottega

    <134>1 2026-12-22T11:05:09.102+01:00 web1 bottega 4242 - [mdc@32473 logger="psp.access" request="7f3a" status="200"] text
    <134>Dec 22 11:05:09 web1 bottega[4242]: psp.access - text

- `format` = `RFC5424` (when not said) or `BSD`, the old format, with no year, milliseconds or context:
  the request identifier is not there. In log4j the default is `BSD`: not here, precisely because it
  loses the context; `facility` (`LOCAL0` when not said; `LOCAL0`…`LOCAL7`, `USER`, `DAEMON`, `AUTH`…);
  `appName`; `hostName` (the machine's). `host`, `port`, `protocol` and the timeouts are those of
  `Socket`, with the same limits; `layout.…` keys are refused.
- The severity comes from the level: `FATAL` 2, `ERROR` 3, `WARN` 4, `INFO` 6, `DEBUG` and `TRACE` 7.
- With `RFC5424` the context of the line (request, address, status…) goes into the structured data:
  `includeMDC` (`true`), `mdcId` (`mdc`), `enterpriseNumber` (32473, the number reserved for examples:
  say yours if you have one).
- The logger's name is the first of the structured data (`RFC5424`) or stands in front of the text
  (`BSD`); `includeLogger = false` leaves it out.
- A message is always one line (control characters become spaces); the exception follows the text.
- Over TCP messages are separated by the end of line (`newLine`, `true` over TCP and `false` over UDP
  when not said); the length in front (the other way of RFC 6587) is not there.

Tested on 2026-12-22 against a real `rsyslogd` 8 started as a user (UDP and TCP, both formats, text with
accented letters, structured data with quotes and brackets: every field read correctly) and, in
`server.livetests.pas`, against `tools/ascolta.py`. Not tested: syslog-ng, `journald`, a service on the network.

**Encrypted (TLS)**: `protocol = SSL` (or `TLS`) on a `Socket` or `Syslog` appender.

    appender.far.type = Syslog
    appender.far.host = logs.example.com
    appender.far.port = 6514
    appender.far.protocol = SSL
    appender.far.ssl.trustStore.location = /etc/site/collector-ca.pem
    appender.queue.type = Async
    appender.queue.appenderRef.a.ref = far

- **The collector's certificate and its name are always verified**: `ssl.verifyHostName = false` is
  refused. For a certificate signed in house, `ssl.trustStore.location` is the PEM file of who signed it
  (not a Java key store, as in log4j); without it, the system's certificates apply. `ssl.hostName` says
  the name expected in the certificate when `host` is a numeric address or another name.
- **Which TLS**: OpenSSL 3 if the machine has it (`libssl.so.3`, loaded at the first connection: TLS 1.2
  and 1.3); if it is missing, the TLS of Blaise's library, written in Pascal, which speaks **TLS 1.3
  only**: a collector that stops at TLS 1.2 refuses it ("protocol_version").
- **It must be behind an `Async`**: inside a fiber of the server, TLS would park it with the appender's
  lock held. A TLS appender with no queue stops startup (exit 2); in a file read again it is accepted,
  its lines are not sent and the server says so.
- A connection refused for its certificate is a line not sent like any other; the server's warning
  carries the reason, in the English of whoever does the TLS.
- Not there: a client certificate; encrypted UDP.

Tested on 2026-12-22: in the library's tests against a TLS server of its own (right certificate, one of
another name, one signed by nobody, with both TLS implementations); by hand against `openssl s_server` and in `server.livetests.pas` against
`tools/ascolta.py` with TLS, also stopped at TLS 1.2. Not tested: a machine without `libssl.so.3`
live (the fallback is in the tests), a real collector on the Internet, an expired or revoked certificate.

**To an HTTP collector**: the `Http` appender sends the lines with POST (or PUT).

    appender.web.type = Http
    appender.web.url = https://logs.example.com/ingest
    appender.web.layout.type = JsonLayout
    appender.web.headers.Authorization = Bearer ${env:LOG_TOKEN}
    appender.web.batchSize = 100
    appender.web.batchMillis = 1000
    appender.queue.type = Async
    appender.queue.appenderRef.a.ref = web
    rootLogger = info, queue

- **The body is the text of the lines, one after the other**, as the layout writes them: with
  `JsonLayout` a JSON object per line (NDJSON, `application/x-ndjson`), which Vector, Fluent Bit,
  Logstash and VictoriaLogs read as it is. Formats with an envelope of their own are **not** composed:
  Loki's push, Elasticsearch's `_bulk`.
- **An answer from 200 to 299 means written; any other, and no answer, not written**, for all the lines
  of the request: counted and lost (they are not kept to be sent again), and the server says how many
  and why ("HTTP 503").
- **In groups**: with `batchSize` above 1 the lines wait in memory until there are that many, or the
  body passes 1 MB, or the oldest has waited `batchMillis` (1000). An orderly stop sends what waits; a
  killed program loses it. Without `batchSize` each line is a request.
- The connection stays open between requests. One that the collector closed in the meantime is opened
  again and the request made again once: a line can arrive twice, if the collector had taken it and
  closed before answering.
- `https://` is the TLS above (same `ssl.…` keys, certificate always verified), and like it must be
  behind an `Async`. With `http://` and no queue the server warns: each request waits for its answer
  (`readTimeoutMillis`, 5000).
- `method` (`POST`, `PUT`), `contentType`, `headers.NAME = value` (not `Host`, `Content-Length`,
  `Content-Type`), `connectTimeoutMillis`, `writeTimeoutMillis`, `readTimeoutMillis`,
  `reconnectionDelayMillis`. An address with a name and password in it is refused: they go in a
  header, better taken from the environment (`${env:…}`), because the log file can be read.
- Not there: a compressed body, redirects (a 301 is a line not written), proxies, HTTP/2.

Tested on 2026-12-23: in the library's tests against an HTTP server of its own, plain and over TLS
(answers that say no, connections that end in every way, a collector that keeps silent); in `server.livetests.pas`
against `tools/raccogli_http.py` (lines in groups, a collector that answers 503). Not tested: a real
collector (Vector, VictoriaLogs), the cost under load.

**To a table of a database**: the `Database` appender makes each log line a row of a table, in one of
the databases of `--db` (SQLite, PostgreSQL, MariaDB, MySQL), behind a queue:

    appender.rows.type = Database
    appender.rows.connection = bottega
    appender.rows.tableName = app_logs
    appender.rows.columnMapping.1.name = logged_at
    appender.rows.columnMapping.1.isEventTimestamp = true
    appender.rows.columnMapping.2.name = level
    appender.rows.columnMapping.2.pattern = %p
    appender.rows.columnMapping.3.name = logger
    appender.rows.columnMapping.3.pattern = %c
    appender.rows.columnMapping.4.name = request
    appender.rows.columnMapping.4.pattern = %X{request}
    appender.rows.columnMapping.4.nullIfEmpty = true
    appender.rows.columnMapping.5.name = message
    appender.rows.columnMapping.5.pattern = %m
    appender.rows.filter.threshold.level = warn
    appender.queue.type = Async
    appender.queue.appenderRef.a.ref = rows
    rootLogger = info, console, queue

- **The table belongs to the site**: it declares it with a migration (in the bottega
  `migrazioni/014_app_logs.sql`), the appender creates nothing. At startup, after the migrations, the
  server asks the database for those columns of that table: if the database is not among those of
  `--db`, or the table or a column is missing, it does not start and says which (exit code 2).
  `connection` is mandatory.
- A column takes its value from a pattern (the same as the layouts), or is the moment of the event
  (`isEventTimestamp = true`): that one is written as a `TInstant` of the pages (on PostgreSQL a
  `timestamptz` column, elsewhere a text) and is read back with `DB.FieldInstant`. The other columns
  are texts; `nullIfEmpty = true` writes `NULL` instead of the empty text. The columns go in the order
  of the file.
- **The values always travel as parameters**; there is no `literal` (in log4j, a text of the file that
  enters the statement as it is), and a file that has one is refused. Only the names of the table and of
  the columns enter the statement, and they must be letters, digits and underscores (one dot in the
  table, for the schema).
- `bufferSize` (1) rows are written together, in one transaction, or fewer if the oldest has waited
  `bufferMillis` (1000); at an orderly stop what waits is written, a killed program loses it.
- A row that cannot be written is lost and counted (the server says so on standard error, with the
  reason); after a failure the appender does not try again for `reconnectIntervalMillis` (5000), and
  the rows that arrive meanwhile are lost at once: a database that is down does not make every row wait.
- The connection is its own (`psplogdb.pas`), not the page's: a page that rolls its transaction back
  does not roll back the log rows. Without a queue in front the server warns: each row is a write the
  page waits for, and **on SQLite a page with an open transaction on the same database would make the
  row wait up to the busy timeout (2 seconds) and then lose it**. On SQLite under many writes a separate
  database for the logs is better (`--db=logs=…` with its own `--migrations`).
- What the logs receive before the migrations are over (startup) does not reach the table.
- A re-read file with a wrong `Database` appender (a table that is not there) is accepted: the rows are
  counted as lost, with the reason on standard error (the check is only at startup).

In the bottega `/admin/errori` (administrators only) shows those rows, most recent first, with a filter
by level. Tested on 2026-12-23: in the engine's tests on SQLite and, with `PSP_TEST_PG`,
`PSP_TEST_MYSQL`, `PSP_TEST_MYSQL8`, on the three servers (a text with quotes and a `drop table` in it
arrives whole, as a value); in `server.livetests.pas` the refusal at startup and the requests written in groups;
in the bottega's test the page. Not tested: the cost under load, a database that goes down and comes
back under a running server, a table with non-text columns (numbers, JSON).

## What is served

**Static files**: served only if the extension is in the list in `psppaths.pas` (css, js, mjs, json, html, htm,
txt, xml, csv, png, jpg, jpeg, gif, webp, avif, svg, ico, woff, woff2, ttf, pdf, mp4, webm, mp3). Everything
else is 404: unknown extensions (`.inc`, `.pas`, databases), folders without `index.psp`, and every
path with a segment that starts with `.` or with `_`. A `.psp` is never returned as source. A
static file accepts only `GET` and `HEAD` (405 with `Allow`). Escapes from the root (`..`, `%2e%2e`, `%2f`,
`//`, symbolic links pointing outside) do not get through: the real path is computed in `psppaths.pas`
one segment at a time.

**A copy already held** (`pspcache.pas`): every static file and every file sent with `Response.SendFile` goes
out with its validators, `ETag` (size and time of the last change, in hexadecimal: the same across several
programs on the same folder) and `Last-Modified`. To whoever sends them back (`If-None-Match`, or
`If-Modified-Since` when the first is missing; `GET` and `HEAD` only) the server answers `304` with no body,
no `Content-Type` and no `Content-Length`, and does not read the file. The `<protect>` rules and, for
`SendFile`, the page or the controller still run first: a 304 never reaches someone who may not have the
file. Those files also carry `Cache-Control: no-cache` (the copy is kept, but asked for again every time),
unless the page decided otherwise (`Response.Expires`, a header of its own): without it a browser would
choose by itself how long to trust the copy, and a changed stylesheet would stay old. Of
`If-Modified-Since` only today's form is read (`Sun, 06 Nov 1994 08:49:37 GMT`); any other counts as
absent. Pages and controller responses have no validators.

How long the copy is kept is decided, in this order, by: the page, if it wrote `Cache-Control` itself; the
version in the address (`stile.css?v=VERSION`, what `Server.Asset` gives: the version is the `ETag` without
quotes), which, when it is the one the file has now, means `max-age=31536000, immutable`, and when it is
not (an old page, another program with another file date) lengthens nothing; the rule
`<cache path max-age [immutable]>` of the site file with the longest address covering the request;
otherwise `no-cache`. The version holds only for files of the root, not for `SendFile`; the `<cache>`
rules for both, never for pages.

**Pages and controllers already held**: two ways, both with a weak validator (`W/"…"`, 32 digits of the
digest) and `Cache-Control: private, no-cache` when the response has none of its own. `NotModified(Version)`
in a controller: the validator is the digest of a text chosen by the controller (a revision, a date), and
if the caller already holds that version the response is a 304 and the controller leaves before doing the
work. `<etag path>` in the site file: the validator is the digest of the type and body of the response,
computed after the page has run (SHA-256 of the body at every request under that address: not measured);
it holds for 200 responses to `GET` and `HEAD` that carry no new cookie and have no validator already. A
304 goes out with no body and no type, whatever the page wrote.

**Compression** (`--compress`, off unless asked): gzip at level 6, the one of the Blaise library
(`Compression.Gzip`). A file is compressed once and the copy stays in memory until the file changes (64
files at most, up to 1 MB each; the others are compressed again at every request); a page is compressed
at every request. The validator of a compressed file becomes weak (`W/"…"`), and is still good for the
304. No brotli, no partial responses. Measured on 2026-12-25 (4 threads, `ab -k -c 16`, 40,000 requests,
three rounds): an 8 KB style sheet from 33,900 to 38,400 a second (compressed, it is shorter to send); a
fast 5.7 KB page from 14,200 to 9,900 a second (30% less: about 0.12 ms of processor per page); a slow
page (4 ms of its own) from 240 to 236. **To know**: under HTTPS a compressed page that carries a secret
(the form token) and echoes what comes in the request lends itself to the BREACH attack: the server does
nothing to prevent it, and that is a reason to leave it off on pages with forms. Not there: `Range`, `If-Match`,
`If-Unmodified-Since`, `If-Range`.

**Site startup**: if there is a `global.psp` in the root, the server runs it once before accepting
requests (filling `Application`, creating tables, defining routes). It cannot be reached from outside. If
it fails, the server does not start.

**Routes with parameters**: `Server.Route('/prodotto/{id}', '/prodotto.psp')`, only during `global.psp`
(`TPspEngine.RenderStartup`; afterwards the list stays fixed). They are consulted only when `PspResolve` does not
find a file; the first pattern defined wins; the parameters, decoded from `%XX`, join those of the query,
replacing any with the same name. At most 200 routes.

**Controllers** (`pspbean.pas`, `pspdispatch.pas`): fixed addresses registered by the program before starting
the server (`PspBeans().AddController`, `AddAction`); they come before the `Server.Route` ones. The controller runs
in the context of the request and before the view; the site objects are the same for controller and
view. `Post` is called only if the form carries the right token (403 otherwise), unless
`PostNeedsToken` says no. The view chosen with `View('nome')` is `nome.psp` in the `--views` folder
(includes and `before.psp` relative to that folder); without a view, or after `Redirect`, the body is what
the controller has written. Details, actions, arguments bound to the request and the error class are in
[`OBJECTS.md`](OBJECTS.md).

**Common code**: the root's `before.psp` is translated at the head of every page of the site (the translator's
`Prelude` parameter: the page's positions in errors do not change), except `global.psp` and itself. It joins
the files the page depends on. It cannot be reached from outside.

**The site's error pages**: `404.psp` and `500.psp` in the root, if present, replace the generic
responses (with `--dev` the error detail takes precedence). They receive the original request:
`Request.ServerVariables('PATH_INFO')` is the requested path. Without `--dev`: generic 500, and the detail
only in the log.

## Sessions, forms, `Application`

**Sessions**: in memory, and on file with `--sessions=FILE` (permissions 600; without the option they are lost on
restart). They expire 20 minutes after the last use (`Session.Timeout` changes this for that session), and are
created at the first write. Cookie `PSPSESSIONID` of 128 random bits, `Path=/`, `HttpOnly`, `SameSite=Lax`, and
`Secure` when a trusted proxy declares `https`. At most 10,000 sessions (`--max-sessions`) and 64 KB of data each.

**Sessions in an external store** (`--session-store=db:NAME` or `redis://…`; `TPspSessionBackend` in
`pspsession.pas`, `pspsessiondb.pas`, `pspsessionredis.pas`): for several programs behind the same address, or to keep sessions across a restart
without a file. The in-memory store stays in front: at the start of a request the cookie's session is read
again from the store (one `select` for every request carrying the cookie), at the end it is written back only
if it changed, or if the written expiry is getting old (a quarter of the duration, at most one minute). To know:

- only the changed values are written and only the removed ones are removed (one row per value in the
  database, one hash field in Redis): two programs changing different values of the same session at the same
  moment do not disturb each other. On the **same** value the last writer wins (not inside one program: there
  the usual lock applies). What a program has changed and not yet written stays on top of what it reads back;
- the single-submission form token works once across programs too: `Session.CheckOnce` "claims" it in the store with a
  single operation (an insert that succeeds once; `SET … NX` in Redis), so of two programs receiving the same
  submission at the same instant only one passes. The claim lasts one day;
- if the store does not answer, the request fails (500): the server does not answer "done" for what is not
  written;
- the form token of those without a session (`PSPCSRF` cookie) is signed with a secret of the process: with
  several programs a form shown by one and sent to another is refused, until the sender has a session;
- the table is created by the server, not by the site's migrations: sessions belong to the server, like
  `psp_migrations`. Columns: `id` of the session, `name` (the hash of the field's name), `data` (name and text
  in hexadecimal), `expires_at` (the same on all rows of the session); key `(id, name)`. Writing is a
  transaction. Expired ones are removed at most once a minute;
- `--max-sessions` counts the in-memory copies of that program, not the rows of the table.

**Redis** (`--session-store=redis://[:PASSWORD@]HOST[:PORT][/NUMBER]`, Valkey too): one hash per session
(`psp:session:` plus the identifier; one field per value) with the expiry kept by the server; writing is a
transaction (`MULTI` … `EXEC`). The password can be in the address
(special characters as `%XX`) or in `PSP_REDIS_PASSWORD`. The client is `pspredis.pas`: RESP2 over a socket,
`GET`, `SET` with `EX` and `NX`, `DEL`, `HGETALL`, `HSET`, `HDEL`, `EXPIRE`, `PING`, `AUTH`, `SELECT`; a two-second limit per operation; up to
eight connections kept aside, and a reused one that no longer answers is reopened once. **No TLS**
(`rediss://` is refused): Redis must be kept on a trusted network. At startup the server tries a `PING`: if
Redis does not answer or the password is wrong, it does not start.

**Forms and CSRF**: every form that modifies something carries a hidden field `token` with the value of
`Session.CsrfToken` (`<input type="hidden" name="token" value="<%= Session.CsrfToken %>">`) and the page that
receives it checks `Session.CheckCsrf(Request.Form('token'))`. Example in `www/saluto.psp`. With a session
the token is a random value kept in the session; without a session it is the HMAC-SHA256 (random secret of the
process), cut to 40 digits, of the random value of the `PSPCSRF` cookie (`HttpOnly`, `SameSite=Lax`). The
comparison is constant-time. The secret is not saved: after a restart the tokens without a session are no longer
valid.

**`Application`**: values shared by the whole server, 1 MB in all, lost on restart. A page that
ends (or is stopped) while holding `Application.Lock` releases it.

**Limit on attempts** (`Server.RateLimit`, `RateRetryAfter`, `RateClear`; in controllers the same names):
one counter for the whole server, with a fixed window, at most 10,000 keys.

**Login** (`pspauth.pas`, for sites with their own objects): who is logged in is in the session in two values,
`psp.auth.id` (the user's key) and `psp.auth.version` (its version at login); the user is read again from the
site at every request and, if it is no longer there, is not active or the version has changed, the two values
are emptied. Attempts are counted with the limit above, with the keys `psp-auth-address:ADDRESS` and
`psp-auth-name:NAME`. A `TPspAuth` object declared `singleton` stops the startup. The `<protect>` rules of the
site file are applied by the dispatcher (`Guard`), before the interceptors. They hold for the files and pages of
the root too: before serving them `pspserver` asks the dispatcher for a "gate" (`GateEntry`, with the address asked
for and the path of the file on disk) and runs it like a controller; if the rules pass (`GatePassed`) it serves the
file. On an `api="true"` address the session does not say
who is logged in: there a personal token counts (`Authorization: Bearer psp_…`, 69 characters). The `psp_tokens`
table (`id` of sixteen digits, `user_id`, `user_version`, `name`, `token_hash` SHA-256, `scope`, `created_at`,
`expires_at`, `last_used_at` in seconds since 1970, `revoked`) is the same on the three engines and is created by
the compiled migration `TPspTokenTableStep`; the hash comparison is constant-time, even for a token that does not exist.

**Passwords** (`psppassword.pas`): PBKDF2-HMAC-SHA1, 600,000 rounds, 16-byte salt, format
`pbkdf2-sha1$giri$sale$impronta` (the same as the `fpc` branch: the hashes are interchangeable); passwords over
1024 bytes are not computed. In the pages `PasswordHash`, `PasswordCheck`. In the same unit the one-time tokens:
`Server.RandomToken` (32 random bytes from the system, 64 hexadecimal digits) and `Server.TokenHash` (SHA-256 in
hexadecimal, for storing them; not for passwords: it is fast).

## Uploaded files and images

A `multipart/form-data` form is read from the body already in memory (the cap is `--max-request`): no temporary
files, the files stay in memory until the end of the request. `Response.SendFile` reads the whole
file before sending it.

- Fields and files arrive **in the order they were sent**; a part with a file name is a file even if it is empty;
  without a file name it is a field.
- The body must start with the declared boundary (`boundary=`) and have the closing line: otherwise 400.
- Files are saved with `Request.SaveFile(i, nome)` in the `--uploads` folder, outside the root. Names
  restricted to letters, digits, `.`, `-`, `_` (never `.psp`/`.inc`, never a leading dot), at most 100 characters.
  Saving creates the file with `O_CREAT|O_EXCL|O_NOFOLLOW` and permissions 640: a name that already exists, even
  as a link, gives "false".
- The name given by the client (`FileName`) is user text: it is written with `HTMLEncode` and is not used as a
  file name — for that there is `SafeFileName`.
- `Response.SendFile(nome)` sends back an uploaded file: images, PDF, text, audio and video are displayed
  (`Content-Disposition: inline`), every other type — HTML and SVG included — goes out as a download. The type is
  chosen from the extension of the name.
- The pages do not read the content of the files. `Server.UploadCount` and `UploadName` list the folder in
  byte order (upper case first), at most 10,000 names; `Server.DeleteUpload` deletes.

**Images** (`pspimageinfo.pas`, `pspgd.pas`, `pspimage.pas`): kind from the signature (`Request.FileKind`),
dimensions from the header (`FileImageWidth`, `FileImageHeight`), resizing and rewriting (`Request.SaveImage`,
`SaveImageCropped` with the crop at the centre), and the same on a file already saved (`Server.ResizeUpload`,
`ResizeUploadCropped`, `UploadKind`, `UploadImageWidth`, `UploadImageHeight`); in controllers the same names
without the prefix. It reads JPEG, PNG, GIF (first frame) and still WebP; it writes JPEG (quality 85) or PNG.
The image is always decoded and rewritten: metadata do not get through, the EXIF orientation is applied,
it is never enlarged.

- Blaise has no JPEG or PNG encoders: **libgd** provides them, and it reads from memory. A large JPEG is
  decoded by **TurboJPEG** already reduced (to a half, a quarter, an eighth): libgd would open it whole, 4 bytes
  per pixel.
- The program asks for `libgd.so.3` and `libturbojpeg.so.0` (packages `gd` and `turbojpeg` on Fedora,
  `libgd3` and `libturbojpeg` on Debian and Ubuntu): without them, it does not start.
- Why TurboJPEG and not libjpeg, which libgd already brings with it: on a broken file libjpeg calls a
  function that must exit with `longjmp` (from Blaise the program would crash) and its structure
  changes from one version to the next; TurboJPEG gives an error code.
- Caps: 50 million pixels for a JPEG (at most 8 million of them enter memory), 8 million for a progressive
  JPEG and for the other formats. Beyond: "false".
- A four-colour (CMYK) JPEG gets through only if the whole of it fits in the 8 million pixels: TurboJPEG does not
  convert it and libgd opens it.
- A truncated JPEG, which libgd would open with a grey bottom, is refused; an animated WebP too.
- libgd's transparency has 7 bits: a semi-transparent PNG loses one bit of precision.
- Measurements: a 50-million-pixel photo 0.7 seconds; with four at once the server reaches 179 MB. Memory
  rises until every thread of the server has done its first resize, then stays steady (29 MB from 500 to 4,000
  requests with a small photo).

## Mail (`pspmail.pas`, on top of the `mailkit` library)

`Server.SendMail` delivers to an SMTP relay or writes one `.eml` file per message in a folder. Message and
dialogue are made by the `mailkit` library (https://github.com/francescotinti/mailkit: `mailkit.message`,
`mailkit.smtp`); `pspmail.pas` is the layer on top: the options of the server, a new client for every
message (pages send from several threads at once), the Italian text of the refusals (`PspMailText`).

| `--mail=` | Port if not said | What happens |
|---|---|---|
| `smtp://HOST` | 25 | in clear: the relay of the machine or of the inner network |
| `smtp+starttls://HOST` | 587 | starts in clear, then moves to TLS (STARTTLS) |
| `smtps://HOST` | 465 | TLS from the start |
| `dir:CARTELLA` | | one `.eml` file per message |

- **The certificate of the relay is always verified**, for the name written in `--mail`, against the
  certificates of the system and those of `--mail-ca=FILE.pem` (a relay with an authority of its own). There
  is no option to skip the check.
- **STARTTLS is never optional**: with `smtp+starttls://` a relay that does not offer it is an error, and
  the letter does not leave in clear (whoever sits in the middle could take the offer away).
- The TLS is OpenSSL 3 if the machine has it (`libssl.so.3`: TLS 1.2 and 1.3), otherwise the TLS 1.3 of
  Blaise, which a relay stuck at TLS 1.2 refuses. As for the `Socket` appenders of the logs.
- One recipient, text in base64 (at most 256 KB), subject encoded and without control characters (at most
  200 characters). At most 5 messages per page; no limit per visitor.
- What a page or a controller prepare before `SendMail` (`TPspMailDraft`, kept in the request and
  thrown away after one message): HTML version (`multipart/alternative`, at most 256 KB), whom to reply
  to, copies and hidden copies (at most 10 in all), attachments (`multipart/mixed`; at most 5, 10 MB in
  all before encoding; name at most 100 bytes without slashes, quotes or control characters; type
  `type/subtype` or from the extension). Every address goes through the same check as the recipient.
  The hidden copy is only in the envelope; in a folder (`dir:`), where there is no envelope, it is a
  `Bcc:` line at the top of the file. The non-ASCII name of an attachment is written in the RFC 2231
  form only (`filename*=UTF-8''…`). An attachment is all in memory, and encoded it takes a third more.
- Every wait has its limit (5 seconds for the connection and for each reply): a relay that stays silent
  holds up for that long, at each step, the request that is sending; the others carry on. Looking up the
  name of the host is the system's, without a limit of ours. No queue of its own: retries are the relay's
  business.
- What goes wrong is said by the log, not by the page (which receives false): "posta, HOST:PORTA:
  destinatario rifiutato: risposta 550 (text of the relay)", "TLS non riuscito: …", "il server non offre
  STARTTLS". The reason of a failed TLS is written by the TLS library, in English, and with OpenSSL it says
  little ("the handshake failed"): a certificate that is not trusted, another name and a refused version
  cannot be told apart.

**Signing in to the relay** (user and password): the user is written before the host,
`--mail=smtps://UTENTE@HOST`. The host starts after the last `@`, so the user can be a mail address written
as it is (`smtps://info@example.org@smtp.example.org`); `%`, `/`, `?`, `#` and the space are written `%XX`
(`%25`, `%2F`…), and any other sign can be written that way too (`%40` for `@`). The password comes, in this order, from:

1. `--mail-password-file=FILE`: a file holding only the password (the line end at the bottom does not
   count); if other users can read it the server warns (`chmod 600`);
2. the address itself (`UTENTE:PAROLA@HOST`): on the command line the server warns, because there anyone
   on the machine reads it; in the configuration file it warns if the file is readable by others;
3. `PSP_MAIL_PASSWORD` in the environment (in a systemd service: `EnvironmentFile` with mode 600).

- **Never without TLS**: with `smtp://` a user stops the startup. The library underneath does not send a
  password over a clear connection either.
- A user without a password, or a password without a user, stop the startup. Whether the pair is right
  is found out at the first letter (the server does not try the relay at startup): in the log "utente o
  parola d'ordine rifiutati: risposta 535 (…)".
- The ways are `AUTH PLAIN` and, if the relay offers only that, `LOGIN`. No OAuth (`XOAUTH2`): a
  provider that wants only that cannot be used. Gmail accepts an "app password". **Microsoft 365
  (Exchange Online) is retiring user and password for sending**: by Microsoft's schedule of January 2026
  (moved several times: to be read again, `FONTI.md`) from the end of December 2026 it is off by default
  (the administrator can turn it back on), the removal will be dated in 2027, and then the relay will
  answer `550 5.7.30`. With Microsoft 365 a delivery service (or its "High Volume Email") is the way,
  not the mailbox.
- Neither the user nor the password appear in error messages, in the logs or in `Scheme()`.

Tested: `server.snapshots.pas` against `tools/relay_finto.py` in clear, with TLS from the start (1.3 and 1.2) and
with STARTTLS, and the refusals (a certificate nobody vouches for or signed by someone else, STARTTLS not
offered, a TLS relay called in clear); signing in with the password from a file, the environment and the
address, and the refusals (wrong password, a relay that does not offer sign-in, a relay that wants it and
a server without a user); forty pages sending at once over TLS; a real SMTP server on this machine
(aiosmtpd 1.4.6 with TLS from the start and with STARTTLS, a user, right and wrong password; the letter
read back by the `email` module of Python); the bottega confirming an order through the fake relay with
TLS and sign-in (`bottega.livetests.pas`, `MailThroughARelay`). Not tested: a relay on the Internet; a machine without
`libssl.so.3`; whether over TLS the request waiting for the relay holds up a thread or only its fiber (not
measured).

## Data (`pspdb.pas` and the `basedb` library)

The drivers are in the **`basedb`** library, a PasBuild project of its own
(https://github.com/francescotinti/basedb, all in English; the commit used is in `toolchain.version`): the
units `basedb.sqlite`, `basedb.postgres`, `basedb.mysql`, `basedb.driver`, plus `TDbConnection` (opening from an
address, timeout, transactions), `TDbStatement` (parameters by name, rows) and `TDbPool` (connections
kept aside). The `motore` module declares it as a dependency. What belongs to the pages stays in `pspdb.pas`:
the ban on the apostrophe, the SQL error delivered when the statement is executed, the types and formats of the
columns, the 32 statements, the names of the databases, the `DB.…` messages. A new message of the library that a
page can see must be translated in `PspDbText` (`pspdb.pas`), otherwise it comes out in English. What lives where
is in [`ESTRAZIONE_DB.md`](../ESTRAZIONE_DB.md).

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
is rolled back. `DB.Prepare` holds one statement at a time (a new one closes the previous one); `DB.Query` gives
others (at most 32 open per page) on the same connection and transaction. `DB.LastId`: `last_insert_rowid()`,
`lastval()`, `last_insert_id()`, but only after a write of this page on that connection: before that it
gives 0 (on PostgreSQL an error), even when the connection comes from another page. Assigning to a `TPspQuery` variable a value that is not one gives an error
when running.

**Times**: a wait of 2 seconds if the SQLite database is busy with another request; a statement is interrupted
after 5 seconds, fixed (on SQLite counted from the first use of the database in the page). SQLite's foreign keys
are on.

**The column types are those that SQLdb gave** in the Free Pascal version, not those of the database engine:
the declared type decides (32-bit `integer`, `bigint`, `real`, `boolean`, `date`, `timestamp`,
`numeric`…), and only where it is missing the value of the first row. This is why `Field` of a boolean gives
`True`, of a date `9-12-26`, and `FieldInt` of a large `integer` truncates it: the recorded responses
(`tests/pagine/dati.psp`) demand it.

### Migrations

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
  nothing, not even the pending migrations: it looks at the database as it is. The text is to be read,
  corrected (lengths, `not null`, `unique`, defaults, foreign keys: the mapping does not know them) and
  saved by hand with its number in the migrations folder. It knows only what the classes say: of a table
  also used by hand-written SQL (the `prodotti` of the bottega) it writes only the mapped columns. On a
  database with no persistent classes it is an error (exit code 2).
- **Two programs starting together on the same database**: the second one that tries to record the same file
  finds the row of the first, its file is undone and its start-up fails; it restarts and finds everything
  applied. There is no explicit lock.
- **Where they are declared**: in the site file, `<migrations db="NAME" path="FOLDER"/>` (the folder starts
  from that of the file, unless it begins with a slash): this is how bottega and scheletro do it, and the
  start-up commands do not change. Or `--migrations` on the command line. The same database in two places
  stops the start-up.
- In the configuration file: section `[migrations]`, one line `name = folder` per database; `no-migrate = 1`
  in `[psp]`.

The ideas come from openutils-dbmigration (`FONTI.md`): numbered scripts applied at start-up, the switch to
turn them off, the statement run only if a query gives zero. Different from it: an error stops the start-up
instead of marking the version as done, and one row per file is kept instead of a single number.

### SQLite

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

### PostgreSQL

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

### MySQL and MariaDB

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

## What is missing

- `Response.Flush` (sending the page in pieces): the name is recognised, the call gives an error.
- Per-page caps on time and memory, the cap on the fields of a form, a cache that can be turned off (`--time-limit`,
  `--memory-limit`, `--max-fields`, `--no-cache`: refused at startup). For memory there is the cap of 8 MB per
  text: a page that doubles a text endlessly (`www/prove/troppo-testo.psp`) is stopped with the process
  at 24 MB (measured on 2026-12-13; before the cap it reached 3.1 GB). It is not a cap on the sum: many large
  texts held together (in an array, in objects) are not counted; the overall safeguard remains `MemoryMax`
  in the service (`deploy/psp.service`).
- A timeout on the whole request (there is only the one on silence, and it must be asked for: `--read-timeout`).
- Data: Oracle's `libmysqlclient` in place of `libmariadb`; client certificates towards the database; read-only
  databases.
- Part of a file (`Range`); brotli.
- In the interpreter and in the classes: see "Not there" and "There is no" in "The interpreter".
- Other platforms (ARM64, Windows, macOS).

## Things not verified

- Background jobs: not tried live a job running at shutdown (the wait is written, not tried), several jobs
  at once (`--job-workers` above 1), an `at` job awaited until its real time, the day the clocks change;
  not measured what a long job costs the pages.
- Health: not tried with something that really polls it (a load balancer, Kubernetes, a systemd
  `ExecStartPost`), nor with PostgreSQL or MySQL switched off under a running server (tried: SQLite without
  its folder, and Valkey stopped); the cost of one poll per second is not measured.
- Passwords: SHA-1 inside PBKDF2, without bcrypt or Argon2. The 600,000 rounds are fewer than what is
  recommended today for SHA-1 (1.3 million): it is a compromise with the time of a login. Every attempt costs the
  server about two tenths of a second of uninterruptible computation: whoever offers a login limits it with
  `Server.RateLimit`.
- `Server.RateLimit`: counts in memory, in the process. A restart resets them; several processes behind the same
  proxy each count for themselves; fixed window (at the boundary between two windows up to 2 × Max get through);
  at most 10,000 keys, beyond that the oldest are lost. Limiting by address stops those who try from one address,
  not those who use many, and whoever shares the address with someone who gets it wrong stays out with them.
- With `--trust-proxy` the visitor's address is the last one in `X-Forwarded-For`: this holds if the proxy
  writes it or appends it (`deploy/nginx.conf` does). With several proxies in a row, the last-but-one proxy is seen.
- Images: animated WebP, TIFF, HEIC, AVIF are not read; WebP is not written. Colour profiles are not
  applied (a photo in a wide profile comes out a little dull). The crop is only at the centre: there is no
  point of interest. Tested with generated images, not with an archive of real photos from many cameras.
- `Response.SendFile` chooses the type from the extension of the name: for what does not go through `SaveImage`
  (PDF, archives) the content is checked only with `Request.FileKind`, that is, the initial signature.
- Verification in the browser: emporio and bottega by hand after the latest changes (so far `server.livetests.pas` and
  screenshots from headless Firefox); real phone photos.
- The limit on statements does not interrupt a single long call to a host function; an
  image resize or the computation of a hash last as long as they last.
- A load test lasting hours on this version (the one done is 15 minutes per server:
  [`PRESTAZIONI.md`](../PRESTAZIONI.md)).
- `deploy/psp.service` installed as a system service with nginx and HTTPS (needs root); Apache.
- Mail: tested against a real local SMTP server and against `tools/relay_finto.py`, not against a relay on the
  Internet.
- Data: `TPspDao` and the bottega on PostgreSQL and on MySQL (the bottega's statements are written for
  SQLite); the server started without `libpq` or `libmariadb` installed (the message is there, the test is not);
  `libmariadb` older than 3.4 locally (the CI uses Ubuntu's); a select with a great many rows;
  a PostgreSQL database that goes down while the server is working is tested by closing the connection from the
  server side (`pg_terminate_backend`), not by restarting PostgreSQL; TLS towards the databases in continuous
  integration (tested only locally).
- With the reuse of connections to the servers, what a page sets on the connection (`SET …`, temporary
  tables) can be seen by a later page.
- The slow rise of memory with the default threads on PostgreSQL and MySQL (steady with `--threads=1`):
  cause not proven.
- Under continuous writes SQLite saturates and some requests wait beyond the 2 seconds: it answers 500
  ("database is locked"), it does not write halfway. With `--threads=1` none. The possible ways forward are in
  [`NEXT_SESSION.md`](../NEXT_SESSION.md). A refusal *without* waiting had another cause, removed on 2026-12-25: an
  unfinished read (the lookup of a single row, left on its row) held the connection's read lock, and the
  write made right after on the same connection, while another was writing, was refused at once. Now
  `pspdb` always asks for one row ahead, and the lookup of a single row ends as soon as it is read. It
  is still possible with a read of several rows left halfway, or with a transaction that reads first and
  then writes: not measured again how much the saturation still weighs.
- `Application.Lock` held by a slow page makes the others that ask for it wait.
- Known unstable cases of `server.snapshots.pas`: with MySQL 8 `errore-lenta.psp` now and then gives "interrotta: 0"
  ("interrupted: 0") instead of "1" (MySQL does not interrupt the `sleep`: 1 time in 25); the bottega's exchange
  straddling midnight UTC. In the CI: `gh run rerun <id> --failed`, and it is reported.
- Once only, not reproduced: "413 max-request" failed in `server.livetests.pas`.

## Blaise defects and how they are worked around

Found with v0.16.2 and reported to the maintainer of Blaise (`segnalazione/`: `SEGNALAZIONE.md`, in English, with
the programs that reproduce them; https://github.com/graemeg/blaise/issues/280). On 2026-12-18 the author
declared all nine of them fixed. With v0.17.0 (tried again on 2026-12-23) and with the commit pinned now (on 2026-12-25, except `deadline_crash`) the programs in `segnalazione/` no longer
reproduce them: memory steady at two lengths, `@Result` compiles, `deadline_crash` withstands 500,000 requests
with the deadlines. The workarounds for the memory leaks have been removed, each with its own measurement
([`HISTORY.md`](../HISTORY.md)); the others are still in the code, and the list says which. The last defect in
the list is new, and has not been reported. The rules for those who write code are in [`BLAISE.md`](../BLAISE.md).

- **Timeouts that made the program crash**: every wait with a deadline (`ReadTimeoutMs`,
  `WriteTimeoutMs`, and the accept loop of `TTcpServer`) started a helper fibre, and under load
  on several processors the program died there (`segnalazione/deadline_crash.pas`). Fixed: the timeouts
  are back in `psphttp` as an option (`--read-timeout`; `PspDefaultReadTimeoutMs` stays 0), tested with
  1.7 million requests. Whether to keep them always on is to be decided: they cost 2-3 MB and a long settling period. The accept loop remains our own (`TPspHttpListener`): with `TTcpServer.Serve`
  the server holds up but the pages go slower ([`HISTORY.md`](../HISTORY.md), 2026-12-18); to be decided.
- **Compiler functions that did not release the returned text** (`ReadFile`, `DoubleToStr`,
  `ParamStr`, `GetCurrentDir`, `GetEnvironmentVariable`): fixed, workaround removed. `PspReadFile`
  (`psppaths.pas`) now calls `ReadFile` (the name stays: the whole engine uses it); static files go from 79,000 to
  116,000 requests per second and memory stays steady. Not touched: `DbEnvironment` of the `basedb` library
  (it reads the environment with `getenv`: it is another project) and the real numbers, which `pspnumber` writes
  digit by digit to get Free Pascal's digits, not because of the defect.
- **Memory for every fibre created**: 154 bytes that did not come back. Fixed (`segnalazione/fiber_leak`: 100,000
  fibres, memory steady). The connections' fibres are still reused: it costs less than creating them.
- **Waiting for another fibre** (`TFiberWaitGroup`) and **`TFiberMutex`**: with the page in a child
  fibre awaited by the connection's fibre, and the stores protected by `TFiberMutex`, under load the
  server had crashed and once had stopped accepting connections. Fixed according to the author; put back
  in a copy on 2026-12-18 they withstand 8 million requests, but the pages go 15 to 25% slower
  ([`HISTORY.md`](../HISTORY.md)). **The workaround stays** (`TPspLock` on the system mutex, the page in the
  connection's fibre, `PulseFiber` which wakes the accept loop every 20 ms) until a decision is made. To
  wait for other fibres: `FiberSleep(1)`, not `FiberYield()` nor `FiberSleep(0)`.
- **`@Testo[i]` on a `const` parameter**: if the text has another owner it is released once
  too often. To pass a text to a C function: `Pointer(Testo)`.
- **`case Funzione(...) of` on a text** did not release the value: fixed, workaround removed (`pspmultipart.pas`).
- **`@Result` in a small function** called several times by another routine stops the compiler
  ("register promotion: address taken of promoted register"): the value goes through a local variable. The
  same with the address of a parameter or of a local variable.
- **`ListDirectory`** leaked memory at every call: fixed, workaround removed. The folder of uploaded files
  is read with it (`PspListUploads` in `pspupload.pas`): gone are the libc declarations and the offset of the name
  in `struct dirent`, which held only for 64-bit Linux.
- **`THttpFiberServer`** (we do not use it): with v0.16.2 it sent headers and body in two sends, with a 40 ms
  wait on persistent connections; it answered `keep-alive` to HTTP/1.0; it did not read the request body;
  memory grew at every connection. **All four fixed**, measured on 2026-12-19 with the pinned commit
  (`e23fa5c0`) and with the main branch (`41d4d504`): 0.025 ms per request on a persistent connection; to
  HTTP/1.0 it answers `Connection: close` and closes (`keep-alive` only if asked for); the body reaches the
  handler (tested with 19 bytes, 100,000 bytes, two `POST`s on the same connection); memory steady between
  6.2 and 6.8 MB over 600,000 connections. The same with the author's updated example (`1df5a4f`). Program
  and measurements in `~/.cache/psp/prova-http-41d4d504`.
- **Partial recompilation and `abstract` methods** (new: present since `22dca1fc`; with `c8999ceb` the program
  started all the same). A class that does not override an `abstract` method inherited from a class in another
  unit, when its unit is recompiled and that of the base class is not, asks the linker for the name
  of the method without a body: the program does not start ("symbol lookup error: undefined symbol"). A build from
  scratch is fine. It happened with `TPageObject` and `TPspBeanObject`, which leave `HasMember` and `Invoke`
  of `TPspHostObject` to their descendants: this is why those two methods have a body that raises an exception
  instead of `abstract`, and `build.sh` checks that no program is missing a name (if it happens: `./build.sh clean`
  and then `./build.sh`). Tested by changing the interface of eight units, one at a time: 200 tests each time.
  The minimal program (four files) was sent to the author on 2026-12-19, in the reply to issue 280; it is
  **still there** with the main branch of that day (`41d4d504`).
- **Memory blocks above 2 KB** (not reported): above 2048 bytes (`LARGE_THRESHOLD` in `runtime.mem.pas`)
  every block or text is a region of its own taken with `mmap`. There is a per-thread cache, but it misses in
  two cases: it looks only at the last block freed, and if that is smaller than the one asked for it throws
  it away (`munmap`) and takes a new one; and a block freed by a thread other than the one that took it (a
  fibre that has moved) does not enter the cache. In addition `TTcpConn.Read` takes a block at every read
  and copies it one byte at a time (`BytesToString`). Our workaround in `psphttp`: the request reader (20 KB
  `POST` from 15,500 to 62,000 per second). **On pages it weighs little**: one `mmap` and one `munmap` per
  request above 2 KB of HTML, 2-4% of the time.
- **Reference counting across threads** (not reported): under load the pages spend their time in
  `_AtomicAddInt32` and `_AtomicSubInt32` (texts and objects shared between requests, starting with the
  compiled tree) and, for objects, in the lock of `_WeakZeroSlots`. A 30 KB page does 1,345 requests per
  second with one thread and 5,990 with 24; the bottega home page 443 with one and 3,320 with 24.
  **With many threads the speed depends on where the linker puts `WeakMutex`**: the same source does 3,340 or
  2,370 per second depending on whether the address (`nm PROGRAMMA | grep " V WeakMutex"`) modulo 64 gives 48 or
  not, and the position changes with every change to the program. With 1 and 4 threads it does not matter. Two
  measurements can be compared only with the same position. **Measured with Blaise before v0.17.0**: since that
  version `WeakMutex` is gone (a striped table, and a program with no weak references takes no lock at all:
  creating and freeing an object costs 49 ns on one thread and 64 on sixteen, on 2026-12-25); the difference
  between two builds has not been measured again.
- **SQLite memory statistics: off**, switched off by the `basedb` library when the program starts
  (`sqlite3_config(SQLITE_CONFIG_MEMSTATUS, 0)`). With them on, every block SQLite takes or releases goes through
  one mutex, and that is where the threads were queuing: the bottega home page with 24 threads went
  from 1,030 to 1,680 requests per second (with 4 from 1,160 to 1,220, with one the same). `sqlite3_memory_used`
  answers 0 and a soft memory limit has no effect: the engine does not use them.
- **The class of a site object is found without building any text** (`TPspBeanRegistry.FindClass`): two
  dictionaries filled at start-up, by the name as written and by the name in lower case, then only read. Before,
  every lookup lower-cased the name of every registered class, and every new text is memory taken and
  released: the bottega home page went from 350 to 443 requests per second with one thread, from
  1,218 to 1,646 with 4, from 1,783 to 3,322 with 24.
- Inside a Blaise program `/proc/self/status` reads as empty: memory is measured from outside
  (`/usr/bin/time -f %M`, or `/proc/PID/status` with the program's PID). Blaise objects do not go through
  `malloc`: a preloaded tracer sees only the C libraries.

The dialect (strings counted from 0, `Pos` giving −1, missing names, things not to use) is in [`BLAISE.md`](../BLAISE.md).
- **`Halt` from inside the fiber scheduler** (found on 2026-12-23, not reported): `Halt` releases the
  program's global variables and then calls `exit()`, which makes the thread free its memory, while the
  other scheduler threads are still running and polling the reactor. Now and then the server ended an
  orderly stop with a segmentation fault (exit 139) instead of 0: 6 stops out of 80 in one build, none
  out of 160 in the one before (it depends on how the linker lays the program out). Remedy: once the
  stop is done (sessions saved, logs written and closed) `psphttp` leaves with `_exit`, tearing
  nothing down: 100 stops out of 100 with exit 0. With Blaise 0.17.0 `Halt` gave 100 stops out of 100 too: not a proof that it is fixed (it depends on the
  layout), so the remedy stays.


## Database test servers

Private servers for the tests on the network engines (they must be restarted after a reboot of the machine):

    ~/.cache/psp/pg/start.sh                      # PostgreSQL 18, 127.0.0.1:54329
    ~/.cache/psp/maria/start.sh &                 # MariaDB 11.8, 127.0.0.1:33069
    ~/.cache/psp/mysqlsrv/start.sh &              # MySQL 8.4, 127.0.0.1:33070 (unpacked, not installed)
    export PSP_TEST_PG=postgres://psp:x@127.0.0.1:54329/psptest \
           PSP_TEST_MYSQL=mysql://psp:segreto@127.0.0.1:33069/psp \
           PSP_TEST_MYSQL8=mysql://psp:segreto@127.0.0.1:33070/psp \
           PSP_TEST_REDIS=redis://:segreto@127.0.0.1:63799

The OpenID Connect client is tested against a provider on the network with `PSP_TEST_OIDC`: `python3 tools/fornitore_finto.py 8298 &`
and `PSP_TEST_OIDC=http://127.0.0.1:8298` for the whole flow (CI does it); `PSP_TEST_OIDC=https://accounts.google.com` to
read the document and keys of a real provider over HTTPS (requests to an outside service: by hand only).

With the three variables set, `./build.sh` (the tests in `motore/src/test/pascal/db.tests.pas`) and
`./build.sh snapshot` also test the three servers; without them, those tests pass without testing anything. The
database indicated gets dirtied with the test tables. Variants: at the end of the address `?socket=…`
(`~/.cache/psp/pg`, `~/.cache/psp/maria/sock`, `~/.cache/psp/mysqlsrv/sock`) or
`?tls=verify&ca=$HOME/.cache/psp/tls/ca.pem`. The `basedb` library has its own tests with `BASEDB_TEST_PG`,
`BASEDB_TEST_MYSQL`, `BASEDB_TEST_MYSQL8` ([`ESTRAZIONE_DB.md`](../ESTRAZIONE_DB.md)).

Servers, downloads and test data live under `~/.cache/psp`. Before a test the port must be free
(`ss -ltn`): an old server left running answers in place of the new one, which does not start.

## To be verified

Statements inherited from the two earlier documents, not rechecked against the current code or not placeable
with certainty:

- The measurements reported (requests per second, memory, image times) are those taken before the
  restructuring into modules: the programs are the same, but they have not been redone.
- How many requests the recorded responses (`server.snapshots.pas`) make today and how many checks the `www/` site part alone of `server.livetests.pas` makes
  (the earlier figures, 153 single requests and four exchanges, were from the comparison between two servers).
- The comparison of the resized images in `server.snapshots.pas` (dimensions, transparency, pixels with ImageMagick, cap
  of 2% difference) was made against the images of the Free Pascal version: to be checked what
  it is compared against now.
- The refusals of `psphttp` (400, 414, 431, 501, 505) are described as originally; `tools/protocollo.py`
  tests them, they have not been reread one by one in the code.
- `Session`: that an identifier presented by the client but unknown to the server is never adopted, and
  that at the cap on sessions the live ones stay and the extra request receives an error.
- `Session.CheckCsrf` accepts the session's token or that of the `PSPCSRF` cookie; that the `PSPCSRF` cookie
  receives `Secure` like the session one.
- Routes with parameters: that a value with control characters or wrong encoding does not match (404).
- `before.psp`: that it also applies to `404.psp` and `500.psp`, and that a page compiled without it is
  recompiled when the file appears.
- The sessions file: atomic write (there is a rename in the code) and compatibility of the format with the
  `fpc` branch.
