# What is missing and what is not verified

**English** · [Italiano](../../tecnico/non-verificato.md)

Part of [`TECHNICAL.md`](../TECHNICAL.md).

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
  [`PRESTAZIONI.md`](../../PRESTAZIONI.md)).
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
  [`DA_DECIDERE.md`](../../DA_DECIDERE.md). A refusal *without* waiting had another cause, removed on 2026-12-25: an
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
- Routes with parameters: that a value with control characters or a wrong `%XX` does not match (bytes that are not UTF-8 give 400: tested).
- `before.psp`: that it also applies to `404.psp` and `500.psp`, and that a page compiled without it is
  recompiled when the file appears.
- The sessions file: atomic write (there is a rename in the code) and compatibility of the format with the
  `fpc` branch.
