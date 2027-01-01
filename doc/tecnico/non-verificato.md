# Che cosa manca e che cosa non è verificato

[English](../en/technical/not-verified.md) · **Italiano**

Fa parte di [`TECNICO.md`](../TECNICO.md).

## Che cosa manca

- `Response.Flush` (mandare la pagina a pezzi): il nome è riconosciuto, la chiamata dà errore.
- Tetti per pagina di tempo e di memoria, il tetto ai campi di un modulo, la cache spegnibile (`--time-limit`,
  `--memory-limit`, `--max-fields`, `--no-cache`: rifiutate all'avvio). Per la memoria c'è il tetto di 8 MB a
  testo: una pagina che raddoppia un testo senza fine (`www/prove/troppo-testo.psp`) è fermata con il processo
  a 24 MB (misurato il 2026-12-13; prima del tetto arrivava a 3,1 GB). Non è un tetto alla somma: molti testi
  grandi tenuti insieme (in un array, in oggetti) non sono contati; il riparo complessivo resta `MemoryMax`
  nel servizio (`deploy/psp.service`).
- Un tempo massimo sull'intera richiesta (c'è solo quello sul silenzio, e va chiesto: `--read-timeout`).
- Dati: `libmysqlclient` di Oracle al posto di `libmariadb`; certificati client verso la base; basi in sola
  lettura.
- Una parte di un file (`Range`); brotli.
- Nell'interprete e nelle classi: vedi «Non ci sono» e «Non c'è» in «L'interprete».
- Altre piattaforme (ARM64, Windows, macOS).

## Cose non verificate

- Lavori in sottofondo: non provati dal vivo un lavoro in corso all'arresto (l'attesa è scritta, non
  provata), più lavori insieme (`--job-workers` oltre 1), un lavoro `at` aspettato fino alla sua ora vera,
  il giorno del cambio dell'ora legale; non misurato che cosa costa alle pagine un lavoro lungo.
- Stato di salute: non provato con chi lo interroga davvero (un bilanciatore, Kubernetes, un `ExecStartPost`
  di systemd), né con PostgreSQL o MySQL spenti sotto un server acceso (provati SQLite senza la sua cartella
  e Valkey fermato); non misurato quanto costa un'interrogazione al secondo.
- Parole d'ordine: SHA-1 dentro PBKDF2, senza bcrypt o Argon2. I 600 000 giri sono meno di quanto si
  raccomanda oggi per SHA-1 (1,3 milioni): è un compromesso col tempo di un accesso. Ogni tentativo costa al
  server circa due decimi di secondo di calcolo non interrompibile: chi offre un accesso lo limita con
  `Server.RateLimit`.
- `Server.RateLimit`: conti in memoria, nel processo. Un riavvio li azzera; più processi dietro lo stesso
  proxy contano ognuno per sé; finestra fissa (al confine fra due finestre passano fino a 2 × Max); al più
  10 000 chiavi, oltre si perdono le più vecchie. Limitare per indirizzo ferma chi prova da un indirizzo,
  non chi ne usa molti, e chi condivide l'indirizzo con chi sbaglia resta fuori con lui.
- Con `--trust-proxy` l'indirizzo del visitatore è l'ultimo di `X-Forwarded-For`: vale se il proxy lo
  scrive o lo accoda (`deploy/nginx.conf` lo fa). Con più proxy in fila si vede il penultimo proxy.
- Immagini: non si leggono WebP animati, TIFF, HEIC, AVIF; non si scrive WebP. I profili di colore non
  vengono applicati (una foto in un profilo largo esce un po' spenta). Il ritaglio è solo al centro: non c'è
  un punto d'interesse. Provato con immagini generate, non con un archivio di foto vere di molte fotocamere.
- `Response.SendFile` sceglie il tipo dall'estensione del nome: per ciò che non passa da `SaveImage` (PDF,
  archivi) il contenuto si controlla solo con `Request.FileKind`, cioè la firma iniziale.
- Verifica nel browser: emporio e bottega a mano dopo gli ultimi cambi (finora `server.livetests.pas` e istantanee di
  Firefox senza finestra); foto vere di telefono.
- Il limite sulle istruzioni non interrompe una singola chiamata lunga a una funzione dell'ospite; una
  riduzione d'immagine o il calcolo di un'impronta durano quanto durano.
- Una prova di carico di ore su questa versione (quella fatta è di 15 minuti per server:
  `PRESTAZIONI.md`).
- `deploy/psp.service` installato come servizio di sistema con nginx e HTTPS (serve root); Apache.
- Posta: provata contro un server SMTP vero in locale e contro `tools/relay_finto.py`, non contro un relay su
  Internet.
- Dati: `TPspDao` e la bottega su PostgreSQL e su MySQL (le istruzioni della bottega sono scritte per
  SQLite); il server avviato senza `libpq` o `libmariadb` installate (il messaggio c'è, la prova no);
  `libmariadb` più vecchie della 3.4 in locale (la CI usa quella di Ubuntu); una select con moltissime righe;
  una base PostgreSQL che cade mentre il server lavora è provata chiudendo la connessione dal lato del server
  (`pg_terminate_backend`), non riavviando PostgreSQL; TLS verso le basi nell'integrazione continua (provato
  solo in locale).
- Con il riuso delle connessioni ai server, ciò che una pagina imposta sulla connessione (`SET …`, tabelle
  temporanee) può essere visto da una pagina successiva.
- La salita lenta della memoria coi thread predefiniti su PostgreSQL e MySQL (ferma con `--threads=1`):
  causa non dimostrata.
- Sotto scritture continue SQLite si satura e qualche richiesta aspetta oltre i 2 secondi: risponde 500
  («database is locked»), non scrive a metà. Con `--threads=1` nessuna. Le strade possibili sono in
  `DA_DECIDERE.md`. Un rifiuto *senza* attesa aveva un'altra causa, tolta il 2026-12-25: una lettura
  non finita (la ricerca di una riga sola, lasciata sulla sua riga) teneva il blocco di lettura della
  connessione, e la scrittura fatta subito dopo sulla stessa connessione, mentre un altro scriveva, era
  rifiutata all'istante. Ora `pspdb` chiede sempre una riga avanti, e la ricerca di una riga sola finisce
  appena letta. Resta possibile con una lettura di più righe lasciata a metà, o con una transazione che
  prima legge e poi scrive: non rimisurato quanto pesi ancora la saturazione.
- `Application.Lock` tenuto da una pagina lenta fa aspettare le altre che lo chiedono.
- Casi instabili noti di `server.snapshots.pas`: con MySQL 8 `errore-lenta.psp` ogni tanto dà «interrotta: 0» contro
  «1» (MySQL non interrompe la `sleep`: 1 volta su 25); lo scambio della bottega a cavallo della mezzanotte
  UTC. Nella CI: `gh run rerun <id> --failed`, e lo si riferisce.
- Una volta sola, non riprodotto: «413 max-request» fallito in `server.livetests.pas`.

## Da verificare

Affermazioni ereditate dai due documenti di prima, non ricontrollate sul codice attuale o non collocabili con
certezza:

- Le misure riportate (richieste al secondo, memoria, tempi delle immagini) sono quelle prese prima della
  ristrutturazione in moduli: i programmi sono gli stessi, ma non sono state rifatte.
- Quante richieste fanno oggi le risposte registrate (`server.snapshots.pas`) e quante verifiche fa la sola parte di `server.livetests.pas` sul sito `www/`
  (le cifre di prima, 153 richieste singole e quattro scambi, erano del confronto fra due server).
- Il confronto delle immagini ridotte in `server.snapshots.pas` (misure, trasparenza, punti con ImageMagick, tetto
  del 2% di scarto) era fatto contro le immagini della versione per Free Pascal: da controllare contro che
  cosa si confronta ora.
- I rifiuti di `psphttp` (400, 414, 431, 501, 505) sono descritti come in origine; li prova
  `tools/protocollo.py`, non sono stati riletti uno per uno nel codice.
- `Session`: che un identificativo presentato dal client ma sconosciuto al server non venga mai adottato, e
  che al tetto delle sessioni quelle vive restino e la richiesta in più riceva un errore.
- `Session.CheckCsrf` accetta il token della sessione oppure quello del cookie `PSPCSRF`; che il cookie
  `PSPCSRF` riceva `Secure` come quello di sessione.
- Indirizzi con parametri: che un valore con caratteri di controllo o con un `%XX` sbagliato non corrisponda (i byte che non sono UTF-8 danno 400: provato).
- `before.psp`: che valga anche per `404.psp` e `500.psp`, e che una pagina compilata senza venga
  ricompilata quando il file compare.
- Il file delle sessioni: scrittura atomica (c'è una rinomina nel codice) e compatibilità del formato col
  ramo `fpc`.
