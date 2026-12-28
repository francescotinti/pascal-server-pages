# Logs (`psplog.pas` and the `logkit` library)

**English** · [Italiano](../../tecnico/registri.md)

Part of [`TECHNICAL.md`](../TECHNICAL.md).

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
