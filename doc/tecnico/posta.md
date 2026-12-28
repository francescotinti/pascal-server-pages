# Posta (`pspmail.pas`, sopra la libreria `mailkit`)

[English](../en/technical/mail.md) · **Italiano**

Fa parte di [`TECNICO.md`](../TECNICO.md).

`Server.SendMail` consegna a un relay SMTP o scrive un file `.eml` per messaggio in una cartella. Messaggio e
dialogo li fa la libreria `mailkit` (https://github.com/francescotinti/mailkit: `mailkit.message`,
`mailkit.smtp`); `pspmail.pas` è lo strato sopra: le opzioni del server, un cliente nuovo per ogni messaggio
(le pagine spediscono da più thread insieme), il testo italiano dei rifiuti (`PspMailText`).

| `--mail=` | Porta se non detta | Che cosa succede |
|---|---|---|
| `smtp://HOST` | 25 | in chiaro: il relay della macchina o della rete interna |
| `smtp+starttls://HOST` | 587 | parte in chiaro, poi passa al TLS (STARTTLS) |
| `smtps://HOST` | 465 | TLS dall'inizio |
| `dir:CARTELLA` | | un file `.eml` per messaggio |

- **Il certificato del relay è sempre verificato**, per il nome scritto in `--mail`, coi certificati del
  sistema e con quelli di `--mail-ca=FILE.pem` (un relay con un'autorità propria). Non c'è un'opzione per
  saltare il controllo.
- **STARTTLS non è mai facoltativo**: con `smtp+starttls://` un relay che non lo offre è un errore, e la
  lettera non parte in chiaro (chi sta in mezzo potrebbe togliere l'offerta).
- Il TLS è OpenSSL 3 se la macchina lo ha (`libssl.so.3`: TLS 1.2 e 1.3), altrimenti il TLS 1.3 di Blaise,
  che un relay fermo al TLS 1.2 rifiuta. Come per gli appender `Socket` dei registri.
- Un destinatario, testo in base64 (al più 256 KB), oggetto codificato e senza caratteri di controllo (al
  più 200 caratteri). Al più 5 messaggi per pagina; nessun limite per visitatore.
- Ciò che una pagina o un controller preparano prima di `SendMail` (`TPspMailDraft`, tenuto nella
  richiesta e buttato dopo un messaggio): versione HTML (`multipart/alternative`, al più 256 KB), a chi
  rispondere, copie e copie nascoste (al più 10 in tutto), allegati (`multipart/mixed`; al più 5, 10 MB
  in tutto prima della codifica; nome al più 100 byte senza barre, virgolette né caratteri di controllo;
  tipo `tipo/sottotipo` o dall'estensione). Ogni indirizzo passa dallo stesso controllo del destinatario.
  La copia nascosta è solo nella busta; in una cartella (`dir:`), dove una busta non c'è, è una riga
  `Bcc:` in testa al file. Il nome non ASCII di un allegato è scritto nella sola forma RFC 2231
  (`filename*=UTF-8''…`). Un allegato sta tutto in memoria, e codificato occupa un terzo in più.
- Ogni attesa ha il suo tempo massimo (5 secondi per la connessione e per ogni risposta): un relay che tace
  ferma per quel tempo, a ogni passo, la richiesta che spedisce; le altre proseguono. La ricerca del nome
  dell'host è quella del sistema, senza un tempo nostro. Nessuna coda propria: i ritentativi sono del relay.
- Ciò che non va lo dice il registro, non la pagina (che riceve falso): «posta, HOST:PORTA: destinatario
  rifiutato: risposta 550 (testo del relay)», «TLS non riuscito: …», «il server non offre STARTTLS». Il
  motivo di un TLS non riuscito lo scrive la libreria del TLS, in inglese, e con OpenSSL dice poco («the
  handshake failed»): certificato non fidato, nome diverso e versione rifiutata non si distinguono.

**Entrare nel relay** (utente e parola d'ordine): l'utente si scrive prima dell'host,
`--mail=smtps://UTENTE@HOST`. L'host comincia dopo l'ultima `@`, quindi l'utente può essere un indirizzo di
posta scritto com'è (`smtps://info@example.org@smtp.example.org`); `%`, `/`, `?`, `#` e lo spazio si scrivono
`%XX` (`%25`, `%2F`…), e così si può scrivere ogni altro segno (`%40` per `@`). La parola d'ordine arriva, in quest'ordine, da:

1. `--mail-password-file=FILE`: un file che contiene solo lei (la fine riga in fondo non conta); se altri
   utenti lo possono leggere il server avvisa (`chmod 600`);
2. l'indirizzo stesso (`UTENTE:PAROLA@HOST`): sulla riga di comando il server avvisa, perché lì la legge
   chiunque sulla macchina; nel file di configurazione avvisa se il file è leggibile da altri;
3. `PSP_MAIL_PASSWORD` nell'ambiente (in un servizio di systemd: `EnvironmentFile` con permessi 600).

- **Mai senza TLS**: con `smtp://` un utente ferma l'avvio. Nemmeno la libreria sotto manda una parola
  d'ordine su una connessione in chiaro.
- Un utente senza parola d'ordine, o una parola senza utente, fermano l'avvio. Che la coppia sia giusta
  lo si scopre alla prima lettera (il server non prova il relay all'avvio): nel registro «utente o parola
  d'ordine rifiutati: risposta 535 (…)».
- I modi sono `AUTH PLAIN` e, se il relay offre solo quello, `LOGIN`. Niente OAuth (`XOAUTH2`): un
  fornitore che vuole solo quello non si usa. Gmail accetta una «parola d'ordine per le applicazioni».
  **Microsoft 365 (Exchange Online) sta togliendo utente e parola d'ordine per spedire**: secondo il
  calendario di Microsoft del gennaio 2026 (spostato più volte: va riletto, `FONTI.md`) dalla fine di
  dicembre 2026 è spento per impostazione predefinita (l'amministratore può riaccenderlo), la rimozione
  sarà datata nel 2027, e allora il relay risponderà `550 5.7.30`. Con Microsoft 365 conviene un
  servizio di consegna (o il suo «High Volume Email»), non la casella.
- Né l'utente né la parola d'ordine compaiono nei messaggi d'errore, nei registri o in `Scheme()`.

Provato: `server.snapshots.pas` contro `tools/relay_finto.py` in chiaro, col TLS dall'inizio (1.3 e 1.2) e con
STARTTLS, e i rifiuti (certificato di cui nessuno risponde o firmato da un altro, STARTTLS non offerto,
relay col TLS chiamato in chiaro); l'ingresso con la parola da file, ambiente e indirizzo, e i rifiuti
(parola sbagliata, relay che non offre l'ingresso, relay che lo vuole e server senza utente); quaranta
pagine che spediscono insieme sotto TLS; un server SMTP vero in locale (aiosmtpd 1.4.6 con TLS dall'inizio
e con STARTTLS, un utente, parola giusta e sbagliata; la lettera riletta dal modulo `email` di Python); la
bottega che conferma un ordine attraverso il relay finto col TLS e l'ingresso (`bottega.livetests.pas`, `MailThroughARelay`). Non provato: un relay su Internet; una macchina senza
`libssl.so.3`; se sotto TLS la richiesta che aspetta il relay tiene fermo un thread o solo la sua fibra
(non misurato).
