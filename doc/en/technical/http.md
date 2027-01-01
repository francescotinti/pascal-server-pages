# HTTP: the server layer and what is served

**English** · [Italiano](../../tecnico/http.md)

Part of [`TECHNICAL.md`](../TECHNICAL.md).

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
cannot take the place of ours (comparison of 2026-12-19, [`HISTORY.md`](../../HISTORY.md)): its fibres have the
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
- **UTF-8 text** (`psputf8.pas`, called by `pspserver.pas`): what the request carries as text must be valid UTF-8
  (RFC 3629: no truncated sequences, stray bytes, overlong forms, surrogates, numbers beyond U+10FFFF) and without
  the zero character. Otherwise **400** before files, pages, controllers and databases, in the same form as the
  server's other errors (a minimal page, or a JSON "problem" for whoever speaks JSON, with the reason), with only the
  request's line in the logs and no error. It is needed because the databases do not agree: SQLite accepts any byte,
  PostgreSQL refuses it even in a search, MySQL and MariaDB when writing.

  | Input | Checked | What happens |
  |---|---|---|
  | path, query string (names and values), after decoding the `%XX` | yes, also for a static file | 400 |
  | `application/x-www-form-urlencoded` body | yes, decoded names and values | 400 |
  | `multipart/form-data`: field names and values, file names, declared types | yes, when the page or the controller is about to start | 400 |
  | `multipart/form-data`: contents of the files | no | passes as it is |
  | JSON body, at every level: bytes and `\uXXXX` sequences (zero and lone surrogates) | yes | 400 |
  | JSON written inside a field, when it fills an object or a list of a `TPspRequestData` | yes | 400 like any wrong argument |
  | cookies | yes | 400 |
  | the other headers (`User-Agent`, `Referer`…) | yes | the request goes through; every wrong byte becomes U+FFFD |
  | body of another type (a controller's `RequestBody`) | no | arrives as it is: it may not be text |

  Headers are cleaned because a real client may send a strange one and the person using it can do nothing about it.
  A cookie, instead, is a value the site reads and may look up in the database (the sessions): a wrong byte there is refused,
  and whoever has such a cookie gets 400 until it is deleted. The other control characters are not refused: line breaks and tabs are
  needed in the fields, and the databases accept them all. The check is a single pass over the bytes, without copies;
  measured on 2027-01-01 with one thread (`ab -k -c 24`, median of five rounds, before and after): static file 24 442 and 24 352 requests per
  second, `index.psp` 11 961 and 11 848, a page with a query string and a long `User-Agent` 14 163 and 13 953: between 0.4 and 1.5%, less than the rounds differ from one another.
  The health status port (`--status-port`) does not do it: its addresses are fixed and do not touch the databases.
- A response header or a cookie with a line break is refused: a page cannot split the response.
- The visitor's address (`REMOTE_ADDR`) is that of the connection; with `--trust-proxy` the last one
  in `X-Forwarded-For`.
- It listens only on 127.0.0.1. **Without `--read-timeout` it has no timeouts**: an idle connection stays
  open until the client closes it. With `--read-timeout=SECONDI` a connection that is silent for that
  time, reading or writing, is closed: before a request, between one request and the next, in the middle
  of a request (the count restarts at every piece received: someone who sends a byte every now and then is not
  stopped). It is off unless asked for because with the timeouts the memory of a server rises by 2-3 MB in the
  first ten thousand requests before stopping, and the memory checks of `server.livetests.pas` are calibrated without them
  ([`HISTORY.md`](../../HISTORY.md), 2026-12-18). In front there must **always** be a proxy with its own timeouts,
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
[`PRESTAZIONI.md`](../../PRESTAZIONI.md); never measure on a server started with `--dev`.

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
[`OBJECTS.md`](../OBJECTS.md).

**Common code**: the root's `before.psp` is translated at the head of every page of the site (the translator's
`Prelude` parameter: the page's positions in errors do not change), except `global.psp` and itself. It joins
the files the page depends on. It cannot be reached from outside.

**The site's error pages**: `404.psp` and `500.psp` in the root, if present, replace the generic
responses (with `--dev` the error detail takes precedence). They receive the original request:
`Request.ServerVariables('PATH_INFO')` is the requested path. Without `--dev`: generic 500, and the detail
only in the log.
