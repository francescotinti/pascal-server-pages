# Mail (`pspmail.pas`, on top of the `mailkit` library)

**English** · [Italiano](../../tecnico/posta.md)

Part of [`TECHNICAL.md`](../TECHNICAL.md).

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
