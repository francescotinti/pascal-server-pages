# Testing: the test client and the database test servers

**English** · [Italiano](../../tecnico/prove.md)

Part of [`TECHNICAL.md`](../TECHNICAL.md).

## Live tests in Pascal (the `testclient` module)

The `testclient/` module (in English, with nothing of this project inside: `testclient/README.md`) is a
library for testing a site live: it starts the compiled program on a free port, talks to it over HTTP
like a browser (cookies, forms with the token, uploaded files) and says what it expected and what
came instead. The tests are `blaise.testing` tests in the site's `src/test/pascal`; inside a method,
`Check('title')` opens a check, and one that fails does not stop the others.

- The scheletro uses it (`examples/scheletro/src/test/pascal`, 10 checks), the starter (5) and so does the emporio, which
  is not a module: its tests live with the server's (`pspd/src/test/pascal/emporio.livetests.pas`, 57
  checks; `./build.sh livetest -m pspd`). The bottega has all of hers (`examples/bottega/src/test/pascal/bottega.livetests.pas`, 289 checks:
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
`BASEDB_TEST_MYSQL`, `BASEDB_TEST_MYSQL8` ([`ESTRAZIONE_DB.md`](../../ESTRAZIONE_DB.md)).

### The bottega on the three servers

With one of the three variables set, the bottega's `TestRunner` has one more test
(`examples/bottega/src/test/pascal/bottega.servertests.pas`, class `TBottegaServersLiveTests`, one method per
server: `Postgres`, `MariaDb`, `Mysql8`): the same tour of the site, 125 steps, made first on SQLite and then on the
server, with every response compared with SQLite's (port, tokens, identifiers and moments removed). There are no
recorded responses; each step also states the outcome it expects. The tour: shop, cart and two orders with their
letters, login with the second factor, orders and summary, products, categories, users and the forgotten
password, API, log, three writes refused halfway, a restart on the same database. `./build.sh livetest` runs it
(or `-m bottega`); alone, with as many variables as you like:

    tools/livetest.sh examples/bottega/target/TestRunner 0+125 --suite TBottegaServersLiveTests

`N+M` is the count demanded: N checks always, M more for each server given (`pasbuild-plugins.properties`).

- **The database**: host, user and password come from the variable, the database does not. The test creates its
  own, `bottega_livetest`, and drops it at the end; if an interrupted run left it behind, it drops it at the start.
  Two runs at once on the same server disturb each other.
- **The permission**: on PostgreSQL the user must be able to create databases (`alter role USER createdb`); MySQL and
  MariaDB need, once per server, as administrator:

      grant all on `bottega\_%`.* to `psp`@`%`;

  (the part after the at sign is the one from `select current_user()`: `localhost` on this machine's MariaDB). When
  it is missing, the test fails and prints the command. CI grants it before the live tests.
- **PostgreSQL**: the database is created from `template0` with `locale 'C.UTF-8'`, so that texts sort by byte as on
  SQLite. With a language (`it_IT.UTF-8`) the order of the lists by name changes, and the test says so.
- **The second factor**: the test reads the secret from the `/admin/attiva` page and computes the code with
  `psptotp`; `python3` is not needed.
- **The refused writes**: a `check` constraint added by the test (a trigger on SQLite): on MySQL, with the binary log
  on, only an administrator can create a trigger.

Servers, downloads and test data live under `~/.cache/psp`. Before a test the port must be free
(`ss -ltn`): an old server left running answers in place of the new one, which does not start.
