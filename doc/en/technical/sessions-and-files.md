# Sessions, forms, value checks, uploaded files

**English** · [Italiano](../../tecnico/sessioni-e-file.md)

Part of [`TECHNICAL.md`](../TECHNICAL.md).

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
