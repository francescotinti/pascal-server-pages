# HTTP: lo strato del server e che cosa si serve

[English](../en/technical/http.md) · **Italiano**

Fa parte di [`TECNICO.md`](../TECNICO.md).

## Lo strato HTTP (`psphttp.pas`)

Nostro, sopra le connessioni TCP e le fibre della libreria di Blaise: una fibra per connessione, richieste
una dopo l'altra finché il cliente chiude. La pagina gira in quella stessa fibra. Le fibre si riusano: finita
una connessione aspettano la prossima, e se ne creano di nuove solo quando sono tutte occupate (fino a 256
restano pronte).

L'uso delle fibre è stato confrontato con l'esempio dell'autore di Blaise
([blaise-microservice-demo](https://github.com/graemeg/blaise-microservice-demo)): lì c'è
`THttpFiberServer` con `SpawnFiber` e `RunSchedulerMC(0)`, e fibre figlie attese con `TTaskGroup`. Qui
restano `SpawnFiber`, `RunSchedulerMC` e le letture e scritture della libreria; al posto del resto c'è
codice nostro, nato per i difetti elencati sotto. Quelli di `THttpFiberServer` oggi non ci sono più, ma
non può prendere il posto del nostro (confronto del 2026-12-19, [`HISTORY.md`](../HISTORY.md)): le sue fibre hanno
lo stack della libreria (64 KB, le pagine ne vogliono 4 MB), non dà l'indirizzo del visitatore né la query
com'è arrivata, non ha tempi massimi né arresto ordinato, e accetta richieste che il nostro rifiuta. I dati condivisi (sessioni, `Application`, cache delle
pagine, limite ai tentativi) sono protetti da `psplock.pas`, un mutex del sistema: fra `Lock` e
`Unlock` non si fa nulla che sospenda la fibra.

- Le richieste si leggono con un lettore nostro (`TPspRequestReader`): un blocco per connessione (4 KB,
  raddoppia se le intestazioni non ci stanno) e il corpo ricevuto direttamente nel suo testo, senza `Read` e
  `ReadFull` della libreria (vedi sotto, la memoria sopra i 2 KB).
- HTTP/1.0 e 1.1; connessioni persistenti (in 1.0 solo se chieste); `HEAD` senza corpo; risposta in un
  solo invio. Ogni risposta porta `X-Content-Type-Options: nosniff`.
- **Intestazioni di sicurezza**: ogni risposta che passa dal sito (pagine, file, errori, rimandi) porta anche
  `X-Frame-Options: DENY` (la pagina non si mostra nella cornice di un altro sito),
  `Referrer-Policy: strict-origin-when-cross-origin` e `Cross-Origin-Opener-Policy: same-origin`. Una pagina
  o un controller che imposta una di queste (`Response.AddHeader`, `Header`) vince: il server non ne aggiunge
  una seconda. Il sito le cambia nel file del sito (`--context`), per tutto o per indirizzo:
  `<security frame="sameorigin"/>`, `<security path="/api" frame="allow" referrer="off" opener="off"/>`.
  `frame`: `deny`, `sameorigin`, `allow` (nessuna intestazione); `referrer`: una politica di
  `Referrer-Policy` oppure `off`; `opener`: `same-origin`, `same-origin-allow-popups`, `unsafe-none`
  oppure `off`. Per un indirizzo vale la regola del percorso più lungo che lo copre; ciò che non scrive lo
  eredita dalla regola del percorso più corto (`/admin` da `/`), e in mancanza dal predefinito; l'ordine nel
  file non conta; due regole sullo stesso percorso fermano l'avvio. Non le portano le risposte che il server
  dà prima di arrivare al sito (una richiesta che non si legge: 400, 413, 431).
- **`Content-Security-Policy`**: la dichiara il sito, il motore non ne ha una sua (non sa che cosa carica
  un sito): `<security csp="default-src 'self'; frame-ancestors 'none'"/>`. Il testo va nell'intestazione
  com'è; all'avvio si controlla solo la forma (una riga, ASCII, ogni direttiva col suo nome), non il senso.
  `csp-report-only="…"` manda `Content-Security-Policy-Report-Only`: il browser segnala nella sua console ciò
  che bloccherebbe, senza bloccarlo; è il modo di provare una politica. Le due possono stare insieme. Per
  indirizzo come le altre (`<security path="/admin" csp="…"/>`), ed ereditate allo stesso modo: una regola
  per `/admin` che non scrive `csp` ha quella del sito; per non averla, `csp="off"`. Una pagina o un
  controller che manda la sua vince. Non c'è il `nonce` per gli script scritti nelle pagine, né la raccolta
  dei rapporti (`report-to` si può scrivere nella politica, ma il server non ha un indirizzo che li riceve).
  Negli esempi: lo scheletro la applica (`default-src 'self'; base-uri 'self'; form-action 'self';
  frame-ancestors 'none'`: script, stile e immagini solo dal sito, nulla scritto dentro le pagine), la bottega
  la manda come `csp-report-only`; `deploy/psp.ini` ha l'esempio per un sito di sole pagine. Provato il
  2026-12-24 in Firefox con quella politica applicata: il disegno di `QrCode` (un SVG dentro la pagina) si
  vede, lo stile di un file del sito vale, uno stile e uno script scritti nella pagina sono bloccati.
  Con nginx davanti le intestazioni le mette il server, non `add_header`: altrimenti arrivano doppie.
- **HSTS** (`Strict-Transport-Security`), solo se il sito la chiede: `<security hsts="31536000"/>` nella
  regola di tutto il sito (senza `path`: il browser la ricorda per il nome del sito), con
  `hsts-subdomains="true"` per i nomi sotto. Il server la manda solo alle richieste che il proxy dichiara
  arrivate in HTTPS (`X-Forwarded-Proto: https`), quindi vuole `--trust-proxy`: senza, l'avvio si ferma
  dicendolo. È spenta se non la si chiede perché non si ritira dal server: un browser che l'ha ricevuta
  rifiuta HTTP per quel nome per tutti i secondi scritti. Per toglierla si scrive `hsts="0"` e si aspetta che
  i visitatori ripassino. Conviene cominciare con una durata breve (`hsts="300"`). Non c'è `preload`.
- Corpo con `Content-Length`, fino a `--max-request`: oltre, 413.
- Dopo un rifiuto chiude solo la scrittura e butta ciò che il cliente sta ancora mandando, per 2 secondi al
  più e fino al doppio di `--max-request`, poi chiude: così il rifiuto si legge (chiudendo subito il sistema
  tronca la connessione e la risposta può perdersi).
- Rifiuta e chiude: riga di richiesta malformata (400), versione sconosciuta (505), indirizzo oltre
  8 KB (414), intestazioni oltre 64 KB o più di 100 (431), nome d'intestazione con spazi o righe di
  continuazione (400), due `Content-Length` diversi (400), `Transfer-Encoding` (501: davanti c'è un
  proxy che manda la lunghezza). Un `%XX` sbagliato o un `%00` nel percorso dà 400.
- **Testo UTF-8** (`psputf8.pas`, chiamato da `pspserver.pas`): ciò che la richiesta porta come testo dev'essere
  UTF-8 valido (RFC 3629: niente sequenze troncate, byte spaiati, forme troppo lunghe, surrogati, numeri oltre
  U+10FFFF) e senza il carattere zero. Altrimenti **400** prima di file, pagine, controller e basi di dati, nella
  forma degli altri errori del server (pagina minima, o «problema» JSON a chi parla JSON, col motivo), con la sola riga
  della richiesta nei registri e nessun errore. Serve perché le basi non sono d'accordo: SQLite accetta
  qualunque byte, PostgreSQL lo rifiuta anche in una ricerca, MySQL e MariaDB quando si scrive.

  | Ingresso | Controllato | Che cosa succede |
  |---|---|---|
  | percorso, query string (nomi e valori), dopo la decodifica dei `%XX` | sì, anche per un file statico | 400 |
  | corpo `application/x-www-form-urlencoded` | sì, nomi e valori decodificati | 400 |
  | `multipart/form-data`: nomi e valori dei campi, nomi dei file, tipi dichiarati | sì, quando la pagina o il controller sta per partire | 400 |
  | `multipart/form-data`: contenuto dei file | no | passa com'è |
  | corpo JSON, a ogni livello: byte e sequenze `\uXXXX` (zero e surrogati spaiati) | sì | 400 |
  | JSON scritto dentro un campo, quando riempie un oggetto o una lista di un `TPspRequestData` | sì | 400 come ogni argomento sbagliato |
  | cookie | sì | 400 |
  | le altre intestazioni (`User-Agent`, `Referer`…) | sì | la richiesta passa; ogni byte sbagliato diventa U+FFFD |
  | corpo di un altro tipo (`RequestBody` di un controller) | no | arriva com'è: può non essere testo |

  Le intestazioni si ripuliscono perché un cliente vero può mandarne una strana senza che chi lo usa possa farci
  nulla. Un cookie invece è un valore che il sito legge e può cercare nella base (le sessioni): un byte sbagliato lì è
  rifiutato, e chi ha un cookie così riceve 400 finché non lo cancella. Gli altri caratteri di controllo non si rifiutano: a capo e
  tabulazioni servono nei campi, e le basi li accettano tutti. Il controllo è un passaggio solo sui byte, senza copie;
  misurato il 2027-01-01 con un thread (`ab -k -c 24`, mediana di cinque giri, prima e dopo): file statico 24 442 e 24 352 richieste al
  secondo, `index.psp` 11 961 e 11 848, una pagina con query string e `User-Agent` lungo 14 163 e 13 953: fra lo 0,4 e l'1,5%, meno di quanto i giri differiscono fra loro.
  La porta dello stato di salute (`--status-port`) non lo fa: i suoi indirizzi sono fissi e non toccano le basi.
- Un'intestazione di risposta o un cookie con un a capo è rifiutato: una pagina non può spezzare la risposta.
- L'indirizzo del visitatore (`REMOTE_ADDR`) è quello della connessione; con `--trust-proxy` l'ultimo
  di `X-Forwarded-For`.
- Ascolta solo su 127.0.0.1. **Senza `--read-timeout` non ha tempi massimi**: una connessione ferma resta
  aperta finché il cliente non la chiude. Con `--read-timeout=SECONDI` una connessione che tace per quel
  tempo, in lettura o in scrittura, viene chiusa: prima di una richiesta, fra una richiesta e l'altra, a metà
  di una richiesta (il conto riparte a ogni pezzo ricevuto: chi manda un byte ogni tanto non è fermato). È
  spento se non lo si chiede perché con i tempi massimi la memoria di un server sale di 2-3 MB nelle prime
  diecimila richieste prima di fermarsi, e le verifiche di memoria di `server.livetests.pas` sono tarate senza
  (`HISTORY.md`, 2026-12-18). Davanti va **sempre** un proxy con i suoi tempi massimi, come nginx, anche in
  prova su una macchina esposta.

**Arresto**: SIGTERM o SIGINT → `/ready` (sulla porta dello stato) passa a 503, e da lì ogni risposta chiude la
sua connessione; per `--stop-delay` secondi (0 se non si scrive) il sito serve ancora tutto; poi smette di
ascoltare, e una richiesta che arriva su una connessione rimasta aperta riceve `503` con `Retry-After: 5` e
`Connection: close` (non è cominciata: chi l'ha mandata può riproporla); si aspettano le richieste in corso
(al più 10 secondi), si salvano le sessioni (con `--sessions`), esce con 0. Quel 503 lo dà lo strato HTTP:
non ha le intestazioni del sito e non compare nei registri delle richieste. Opzioni sbagliate → esito 2. Porta occupata o `global.psp`
fallita → esito 1.

**In produzione**: il programma (`pspd` o quello del sito) come servizio systemd dietro nginx con proxy HTTP
(`deploy/`). Il tetto vero al corpo delle richieste e i tempi massimi sull'intera richiesta vanno messi nel
proxy.

Misure (50 clienti, stessa macchina, 24 thread): file statico 80 000 richieste al secondo su connessioni
persistenti e 25 000 con una connessione per richiesta; `www/index.psp` 80 000 e 18 000. Memoria: ferma
(meno di 2 byte a richiesta su 100 000 richieste, in tutti i casi: file, pagine, errori, con e senza
connessioni persistenti); con 10 000 sessioni aperte, il tetto, 33 MB. Le altre misure sono in
`PRESTAZIONI.md`; mai misurare su un server avviato con `--dev`.

## Che cosa si serve

**File statici**: serviti solo se l'estensione è nell'elenco di `psppaths.pas` (css, js, mjs, json, html, htm,
txt, xml, csv, png, jpg, jpeg, gif, webp, avif, svg, ico, woff, woff2, ttf, pdf, mp4, webm, mp3). Tutto il
resto è 404: estensioni sconosciute (`.inc`, `.pas`, basi di dati), cartelle senza `index.psp`, e ogni
percorso con un pezzo che comincia con `.` o con `_`. Un `.psp` non viene mai restituito come sorgente. Un
file statico accetta solo `GET` e `HEAD` (405 con `Allow`). Uscite dalla radice (`..`, `%2e%2e`, `%2f`,
`//`, collegamenti simbolici verso l'esterno) non passano: il percorso reale è calcolato in `psppaths.pas`
un pezzo alla volta.

**Copia già avuta** (`pspcache.pas`): ogni file statico e ogni file mandato con `Response.SendFile` parte con i
suoi validatori, `ETag` (dimensione e momento dell'ultima modifica, in esadecimale: uguale fra più
programmi sulla stessa cartella) e `Last-Modified`. A chi li rimanda (`If-None-Match`, oppure
`If-Modified-Since` se il primo manca; solo `GET` e `HEAD`) il server risponde `304` senza corpo, senza
`Content-Type` e senza `Content-Length`, e il file non lo legge. Le regole `<protect>` e, per `SendFile`,
la pagina o il controller girano comunque prima: un 304 non arriva a chi non può avere il file. Con
quei file parte anche `Cache-Control: no-cache` (la copia si tiene, ma si richiede ogni volta), a meno
che la pagina abbia deciso altro (`Response.Expires`, un'intestazione sua): senza, un browser
sceglierebbe da sé per quanto fidarsi della copia, e uno stile cambiato resterebbe vecchio. Di
`If-Modified-Since` si legge solo la forma di oggi (`Sun, 06 Nov 1994 08:49:37 GMT`); ogni altra vale
come assente. Le pagine e le risposte dei controller non hanno validatori.

Per quanto si tiene la copia lo decide, nell'ordine: la pagina, se ha scritto lei `Cache-Control`; la
versione nell'indirizzo (`stile.css?v=VERSIONE`, ciò che dà `Server.Asset`: la versione è l'`ETag` senza
virgolette), che se è quella che il file ha adesso vale `max-age=31536000, immutable`, e se non lo è
(una pagina vecchia, un altro programma con un'altra data del file) non allunga nulla; la regola
`<cache path max-age [immutable]>` del file del sito con l'indirizzo più lungo che copre la richiesta;
altrimenti `no-cache`. La versione vale solo per i file della radice, non per `SendFile`; le regole
`<cache>` per tutti e due, mai per le pagine.

**Pagine e controller già avuti**: due modi, tutti e due con un validatore debole (`W/"…"`, 32 cifre
dell'impronta) e `Cache-Control: private, no-cache` se la risposta non ne ha uno suo. `NotModified(Versione)`
in un controller: il validatore è l'impronta di un testo scelto dal controller (una revisione, una
data), e se chi chiede ha già quella versione la risposta è un 304 e il controller esce prima di fare
il lavoro. `<etag path>` nel file del sito: il validatore è l'impronta di tipo e corpo della risposta,
calcolata dopo che la pagina è girata (SHA-256 del corpo a ogni richiesta sotto quell'indirizzo: non
misurato); vale per le risposte 200 a `GET` e `HEAD` che non portano cookie nuovi e non hanno già un
validatore. Un 304 parte senza corpo e senza tipo, qualunque cosa la pagina abbia scritto.

**Compressione** (`--compress`, spenta se non la si chiede): gzip al livello 6, quello della libreria di
Blaise (`Compression.Gzip`). Un file si comprime una volta e la copia resta in memoria finché il file non
cambia (64 file al più, fino a 1 MB l'uno; gli altri si ricomprimono a ogni richiesta); una pagina si
comprime a ogni richiesta. Il validatore di un file compresso diventa debole (`W/"…"`), e torna valido
per il 304. Niente brotli, niente risposte parziali. Misurato il 2026-12-25 (4 thread, `ab -k -c 16`,
40 000 richieste, tre giri): un foglio di stile di 8 KB da 33 900 a 38 400 al secondo (compresso è più
corto da mandare); una pagina veloce di 5,7 KB da 14 200 a 9 900 al secondo (meno 30%: circa 0,12 ms di
processore a pagina); una pagina lenta (4 ms di suo) da 240 a 236. **Da sapere**: sotto HTTPS una
pagina compressa che porta un segreto (il token dei moduli) e ripete ciò che arriva nella richiesta si
presta all'attacco BREACH: il server non fa nulla per impedirlo, ed è una ragione per lasciarla spenta
sulle pagine coi moduli. Non c'è: `Range`,
`If-Match`, `If-Unmodified-Since`, `If-Range`.

**Avvio del sito**: se nella radice c'è `global.psp`, il server la esegue una volta prima di accettare
richieste (riempire `Application`, creare tabelle, definire indirizzi). Non è raggiungibile dall'esterno. Se
fallisce, il server non parte.

**Indirizzi con parametri**: `Server.Route('/prodotto/{id}', '/prodotto.psp')`, solo durante `global.psp`
(`TPspEngine.RenderStartup`; poi l'elenco resta fisso). Si consultano solo quando `PspResolve` non trova un
file; il primo modello definito vince; i parametri, decodificati da `%XX`, entrano fra quelli della query
sostituendo gli omonimi. Al più 200 indirizzi.

**Controller** (`pspbean.pas`, `pspdispatch.pas`): indirizzi fissi registrati dal programma prima di avviare
il server (`PspBeans().AddController`, `AddAction`); vengono prima delle `Server.Route`. Il controller gira
nel contesto della richiesta e prima della vista; gli oggetti del sito sono gli stessi per controller e
vista. `Post` è chiamato solo se il modulo porta il token giusto (403 altrimenti), a meno che
`PostNeedsToken` dica di no. La vista scelta con `View('nome')` è `nome.psp` nella cartella di `--views`
(inclusioni e `before.psp` relativi a quella cartella); senza vista, o dopo `Redirect`, il corpo è ciò che
il controller ha scritto. Dettagli, azioni, argomenti legati alla richiesta e classe degli errori in
`OGGETTI.md`.

**Codice comune**: `before.psp` della radice è tradotta in testa a ogni pagina del sito (parametro `Prelude`
del traduttore: le posizioni della pagina negli errori non cambiano), tranne `global.psp` e se stessa. Entra
fra i file da cui la pagina dipende. Non è raggiungibile dall'esterno.

**Pagine d'errore del sito**: `404.psp` e `500.psp` nella radice, se ci sono, sostituiscono le risposte
generiche (con `--dev` il dettaglio dell'errore ha la precedenza). Ricevono la richiesta originale:
`Request.ServerVariables('PATH_INFO')` è il percorso chiesto. Senza `--dev`: 500 generico, e il dettaglio
solo nel registro.
