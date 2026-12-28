# Registri (`psplog.pas` e la libreria `logkit`)

[English](../en/technical/logging.md) · **Italiano**

Fa parte di [`TECNICO.md`](../TECNICO.md).

Ciò che il server scrive di sé passa per dei logger a gerarchia, come in log4j (la libreria è `logkit`,
https://github.com/francescotinti/logkit: livelli, appender, layout; il suo README dice tutto il formato).

| Logger | Che cosa | Livello |
|---|---|---|
| `psp.access` | una riga per richiesta: indirizzo, metodo, stato, millisecondi, percorso, eventuale errore; gli stessi dati uno per uno nel contesto dell'evento (`request`, `address`, `method`, `status`, `millis`, `path`, `problem`) | `info` |
| `psp.page` | l'errore di una pagina (file, riga, colonna, messaggio), con `request`, `method`, `path` nel contesto | `error` |
| `psp.server` | avvio, sessioni caricate o non salvate, il file dei registri riletto o sbagliato | `info`, `warn`, `error`, `fatal` |
| `psp.migrations` | le migrazioni applicate all'avvio | `info` |
| `psp.mail` | la posta che non parte | `warn` |
| `page.…`, `view.…` | ciò che una pagina scrive con `Log.Info` e gli altri: il nome viene dal percorso (`/admin/ordini.psp` → `page.admin.ordini`; la vista di un controller → `view.…`; un punto dentro un nome diventa `_`), con `request` e `path` nel contesto. Al più `PspLogMaxPerPage` (1000) righe per richiesta, testi tagliati a `PspLogMaxText` (8192 byte) | quello chiesto dalla pagina |
| `site.…` | ciò che un oggetto del sito scrive con `LogInfo` e gli altri (`TPspBean`): `site.NomeDellaClasse`, con `request` nel contesto | quello chiesto dall'oggetto |

**Senza `--log-config`** la disposizione è quella di sempre: tutto sull'uscita del programma, il messaggio
così com'è (`--quiet` lascia passare da `warn` in su, `--log-level` lo dice per esteso); le richieste non si
scrivono. Con `--log=FILE` le richieste vanno in quel file, una riga ciascuna (`2026-12-22T12:05:09 127.0.0.1
GET 200 3ms /index.psp`, in fondo l'errore fra virgolette), e l'errore di una pagina sta solo nella sua riga,
non sull'uscita. Gli errori delle opzioni, quelli che fermano l'avvio e l'uscita di `--migrate-status` restano
sull'uscita del programma: sono per chi lo avvia.

**Con `--log-config=FILE`** decide il file, nel formato `.properties` di log4j2: appender `Console`, `File`,
`RollingFile` (per dimensione, per giorno, quanti tenerne, `filePattern` per dove vanno i file messi da parte), `Memory`, `Async` (una coda davanti ad altri appender), `SMTP` (una posta per gli errori), `Socket` (le righe a un'altra macchina, in TCP o UDP), `Syslog` (lo stesso, nel formato di syslog); layout a modello (`%d %-5p %c
[%X{request}] %m%n`) o `JsonLayout` (una riga JSON per evento, col contesto); un livello per logger. Un esempio:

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

Senza `filePattern` i file messi da parte restano accanto al file (`server.log.2026-12-21`, oppure
`.1`, `.2` se si ruota solo per dimensione). Con `filePattern`, come in log4j2, vanno dove dice lui:
`%d{…}` è il momento di ciò che il file contiene (`yyyy MM dd HH mm ss`) e dice anche ogni quanto
`policies.time` mette da parte (con `HH` ogni ora, con solo `yyyy-MM` ogni mese); `%i` è un numero da 1,
il più alto è il più recente; le cartelle che mancano vengono create e possono portare una data
(`archivio/%d{yyyy-MM}/…`). `strategy.max` cancella solo i file il cui nome intero può venire dal
modello: gli altri file della cartella non si toccano. Se un file non si riesce a mettere da parte le
righe restano dov'erano. **Un modello che finisce in `.gz` comprime i file messi da parte**
(`archivio/sito.%d{yyyy-MM-dd}.%i.log.gz`): il file viene spostato col nome senza `.gz` e compresso in un
thread suo, senza far aspettare chi scrive; quando la copia compressa è intera prende il posto del file,
con la stessa data. È gzip scritto col Deflate della libreria di Blaise (`Compression.Gzip`: nessuna
libreria di sistema), un megabyte alla volta, quindi la memoria non dipende dalla grandezza del file;
`gzip`, `zcat` e `zgrep` lo leggono. `strategy.max` conta insieme compressi e non ancora compressi.
All'arresto non si aspetta la compressione: un file rimasto non compresso lo si comprime al prossimo
file messo da parte (nella stessa cartella). `.zip`, `.bz2` e `.xz` sono rifiutati. Misurato il
2026-12-22 (JSON, giri da 1 MB, 160 004 richieste): 38,8 MB diventano 0,67 MB, tutte le righe intere;
76–78 000 richieste al secondo con la compressione e 76–79 000 senza, stessa memoria.

**Una posta per gli errori**: un appender `SMTP` manda una posta quando arriva una riga dal livello
`error` in su, con la posta del server (`--mail`, `--mail-from`: senza, il server non parte e lo dice).

    appender.mail.type = SMTP
    appender.mail.to = guardia@example.com, capo@example.com
    appender.mail.subject = [negozio] %p %c: %m
    appender.mail.layout.pattern = %d %-5p %c [%X{request}] %m%n
    appender.mail.burstSummarizingSeconds = 300
    appender.mailqueue.type = Async
    appender.mailqueue.appenderRef.a.ref = mail

    rootLogger = info, server, mailqueue

- `subject` è un modello come quello delle righe: nella casella due errori diversi sono due righe
  diverse, e lo stesso errore una conversazione sola (una riga, al più 150 byte).
- Nel testo, prima della riga dell'errore, le ultime `bufferSize` righe (20) arrivate sotto quel livello:
  che cosa è successo subito prima. `triggerLevel` cambia il livello che fa partire la posta.
- `burstSummarizingSeconds`: un errore uguale a uno già spedito in quei secondi non riparte, si conta; a
  tempo scaduto (il server guarda ogni secondo) una posta sola dice quanti altri ce ne sono stati
  (`[41 more] …`) con l'ultimo. «Uguale»: stesso logger, livello e classe dell'eccezione, e stesso
  messaggio coi numeri mascherati («ordine 41 fallito» e «ordine 42 fallito» sono lo stesso errore).
- `maxPerHour` (30; 0 per nessuno) è un tetto comunque; la posta dopo dice quante non sono partite.
- Spedire richiede tempo: l'appender va **dietro un `Async`**, come qui sopra, altrimenti la richiesta
  che causa l'errore aspetta il relay. Una posta che non parte si conta e basta (non scrive nei
  registri: finirebbe per chiamare sé stessa).
- I destinatari devono essere indirizzi (controllati all'avvio). I testi fissi del riassunto sono in
  inglese (li compone la libreria). Host, porta e mittente sono quelli del server: chiavi come
  `smtpHost` nel file sono rifiutate.

**Senza aspettare il disco**: un appender `Async` sta davanti ad altri, con una coda e un thread suo
(l'`AsyncAppender` di log4j); chi serve la richiesta mette la riga in coda e prosegue.

    appender.queue.type = Async
    appender.queue.appenderRef.a.ref = requests
    appender.queue.bufferSize = 1024
    appender.queue.blocking = true

    logger.requests.appenderRef.a.ref = queue

- `bufferSize` (1024 se non detto) è il limite della coda. Piena, con `blocking = true` (predefinito)
  chi scrive aspetta: nessuna riga si perde, e un disco che resta lento rallenta il server come senza
  coda. Con `blocking = false` la riga è scartata: il server lo dice sull'uscita degli errori e su
  `psp.server` («registri: N righe scartate…»), al più ogni `PspLogReloadSeconds`.
- All'arresto ordinato (`SIGTERM`), a una rilettura del file e a ogni uscita con errore dopo l'avvio
  dei registri la coda viene scritta tutta (`PspLogShutdown`). **Un programma ucciso (`kill -9`, un
  crollo) perde ciò che era in coda**: al più `bufferSize` righe per appender.
- Misurato su questa macchina (disco veloce, 80 000 richieste al secondo, JSON in un file che ruota):
  nessun guadagno, anzi la coda costa fra lo 0 e il 5% (due serie: 79 000 contro 79-82 000 senza coda,
  poi 74-75 000 contro 77-78 000). Serve dove una scrittura può fermarsi per millisecondi (disco di
  rete, disco carico): caso non misurato.

`psp.access` senza una voce sua eredita dalla radice: le richieste finiscono con tutto il resto. Il file è
riletto quando cambia (lo si guarda ogni `PspLogReloadSeconds`, 5 secondi), senza riavviare; se quello nuovo è
sbagliato lo si dice una volta su `psp.server` e sull'uscita degli errori, e resta in vigore quello di prima.
All'avvio un file sbagliato ferma il programma con file, riga e motivo (il motivo è nell'inglese della
libreria). `--log-config` non sta insieme a `--log` e `--log-level`. Un avvio che non riesce (porta occupata,
`global.psp` fallita) è anche un evento `fatal` di `psp.server`.

**L'identificativo della richiesta.** Ogni risposta porta `X-Request-Id`: quello mandato da chi chiede (un
proxy), se è fatto di lettere, cifre, punto, trattino e trattino basso e non supera 64 caratteri; altrimenti
uno nuovo (otto cifre esadecimali che cambiano a ogni avvio, un trattino, un conto). Sta nel contesto degli
eventi di `psp.access` e `psp.page` (`%X{request}`, o il campo `request` in JSON): la riga della richiesta
e quella del suo errore si ritrovano con lo stesso valore.

**Un appender che non riesce a scrivere** (disco pieno, file tolto di mezzo, posta che non parte) conta
gli eventi persi e non ferma le pagine. Il server lo dice ogni cinque secondi e all'arresto, sull'uscita
degli errori soltanto (`registri: l'appender NOME non è riuscito a scrivere N eventi…`): passando dai
registri la riga finirebbe magari nello stesso appender. **All'arresto ordinato** (SIGTERM) ciò che una
coda `Async` tiene viene scritto prima di uscire: l'arresto aspetta l'appender che sta dietro, quindi con
un disco fermo dura quanto lui, e con un relay che tace cinque secondi per ogni posta in coda.

**Livelli cambiati mentre il server gira** (`psplog.pas`, per i siti compilati): `PspLogLoggers()` dà i logger
creati finora (la radice per prima, poi per nome), ognuno col livello suo, quello in vigore e i nomi dei
suoi appender; `PspLogSetLevel(Nome, Livello, Chi, Problema)` cambia il livello di uno (`trace`…`off`; vuoto:
torna a prenderlo da sopra), anche di un nome che non ha ancora scritto (`page.admin`: tutte le pagine sotto
`/admin`). Il cambio non tocca il file: vale finché il programma gira e fino alla prossima rilettura del
file dei registri (cioè quando il file cambia), che rimette ciò che dice il file; `psp.server` scrive una
riga `warn` con chi l'ha fatto. Non è esposto alle pagine: lo chiama un controller, dietro i controlli del
sito (nella bottega `/admin/logger`, solo amministratori). Con più programmi dietro un proxy il cambio vale
per quello che ha ricevuto la richiesta. L'idea è la pagina dei livelli di openutils-log4j.

**SIGHUP** riapre i file dei registri (per chi li ruota da fuori, `logrotate`: entro un secondo) invece di
fermare il programma; vale anche per `--log=FILE`. `deploy/psp.service` lo manda con `systemctl reload`.

Scritture: ogni evento è una `write` sola, niente resta in memoria; chi scrive compone il testo fuori da
ogni lucchetto, e ogni appender ha il suo per la scrittura. Misurato il 2026-12-22 su questa macchina (24
thread, `ab` con 64 connessioni, pagina minima): 40 001 righe su 40 001 richieste, tutte intere, anche col file
che ruota; senza registro 82–83 000 richieste al secondo; con `--log` 68–81 000 in quattro prove (il registro scritto a
mano di prima: 77–84 000); col JSON e il file che ruota 77–80 000 in due prove. `ab` ha un thread solo e a
queste velocità è lui il limite: le differenze piccole non si vedono.

**A un'altra macchina**: un appender `Socket` manda ogni riga, com'è composta dal suo layout, a un
raccoglitore in rete (il `SocketAppender` di log4j). Con `JsonLayout` è una riga JSON per evento, ciò che
leggono gli ingressi TCP e UDP di Logstash, Vector e Fluent Bit.

    appender.far.type = Socket
    appender.far.host = registri.example.com
    appender.far.port = 5170
    appender.far.layout.type = JsonLayout
    appender.queue.type = Async
    appender.queue.appenderRef.a.ref = far
    rootLogger = info, queue

- `protocol` = `TCP` (se non si dice) oppure `UDP`; `connectTimeoutMillis` e `writeTimeoutMillis` (2000
  ciascuno), `reconnectionDelayMillis` (5000; 0 riprova a ogni riga). `SSL` è il TLS, qui sotto.
- All'avvio non ci si collega: un raccoglitore spento non ferma il server. La prima riga apre la
  connessione; il nome si risolve a ogni connessione.
- **Una riga che non parte è contata e persa**, non tenuta da parte; il server lo dice sull'uscita degli
  errori come per ogni appender che non scrive. Dopo una connessione non riuscita non si riprova per
  `reconnectionDelayMillis`: nel frattempo le righe falliscono subito, senza aspettare.
- **TCP non dà ricevuta**: ciò che è partito appena prima che il raccoglitore sparisse può andare perso
  senza che nessuno lo sappia. Prima di ogni riga l'appender guarda se l'altro capo ha chiuso: un
  raccoglitore riavviato si nota alla prima riga dopo (che è quella persa), un cavo staccato solo quando
  lo dice il sistema.
- UDP: un datagramma per riga, al più 65 507 byte; nessuno dice se è arrivato. Se il nome ha più indirizzi
  (`localhost` è spesso `::1` prima di `127.0.0.1`) e il sistema riferisce un rifiuto, si passa al successivo.
- **Va dietro un `Async`**: collegarsi e spedire a chi non legge fanno aspettare fino ai due tempi massimi
  chi serve la pagina. Un `Socket` senza coda davanti è accettato, e il server lo avvisa a ogni lettura
  del file («scrive in rete senza una coda davanti»).
- SIGHUP chiude la connessione: la riga dopo ne apre una nuova.

Provato dal vivo in `server.livetests.pas` contro `tools/ascolta.py` (un raccoglitore finto, TCP e UDP): le righe
arrivano, il raccoglitore si ferma e riparte. Non provato: un raccoglitore vero (Logstash, Vector), una rete
vera con le sue perdite, un nome che cambia indirizzo.

**A un server syslog**: un appender `Syslog` è un `Socket` col layout di syslog (il `SyslogAppender` di
log4j), per rsyslog, syslog-ng o il raccoglitore di un servizio.

    appender.sys.type = Syslog
    appender.sys.host = registri.example.com
    appender.sys.port = 514
    appender.sys.protocol = UDP
    appender.sys.appName = bottega

    <134>1 2026-12-22T11:05:09.102+01:00 web1 bottega 4242 - [mdc@32473 logger="psp.access" request="7f3a" status="200"] testo
    <134>Dec 22 11:05:09 web1 bottega[4242]: psp.access - testo

- `format` = `RFC5424` (se non si dice) oppure `BSD`, il formato vecchio, senza anno, millisecondi e
  contesto: l'identificativo della richiesta lì non c'è. In log4j il predefinito è `BSD`: qui no, proprio
  perché perde il contesto; `facility` (`LOCAL0` se non si dice; `LOCAL0`…`LOCAL7`, `USER`, `DAEMON`, `AUTH`…);
  `appName`; `hostName` (quello della macchina). `host`, `port`, `protocol` e i tempi massimi sono quelli
  di `Socket`, con gli stessi limiti; chiavi `layout.…` sono rifiutate.
- La gravità viene dal livello: `FATAL` 2, `ERROR` 3, `WARN` 4, `INFO` 6, `DEBUG` e `TRACE` 7.
- Con `RFC5424` il contesto della riga (richiesta, indirizzo, esito…) va nei dati strutturati:
  `includeMDC` (`true`), `mdcId` (`mdc`), `enterpriseNumber` (32473, il numero riservato agli esempi:
  chi ne ha uno suo lo dica).
- Il nome del logger è il primo dei dati strutturati (`RFC5424`) o sta davanti al testo (`BSD`);
  `includeLogger = false` lo toglie.
- Un messaggio è sempre una riga (i caratteri di controllo diventano spazi); l'eccezione segue il testo.
- In TCP i messaggi si separano con la fine riga (`newLine`, `true` in TCP e `false` in UDP se non si
  dice); la lunghezza davanti (l'altro modo della RFC 6587) non c'è.

Provato il 2026-12-22 contro un `rsyslogd` 8 vero avviato da utente (UDP e TCP, i due formati, testo con
lettere accentate, dati strutturati con virgolette e parentesi: tutti i campi letti giusti) e, in
`server.livetests.pas`, contro `tools/ascolta.py`. Non provato: syslog-ng, `journald`, un servizio in rete.

**Cifrato (TLS)**: `protocol = SSL` (o `TLS`) su un appender `Socket` o `Syslog`.

    appender.far.type = Syslog
    appender.far.host = registri.example.com
    appender.far.port = 6514
    appender.far.protocol = SSL
    appender.far.ssl.trustStore.location = /etc/sito/ca-del-raccoglitore.pem
    appender.queue.type = Async
    appender.queue.appenderRef.a.ref = far

- **Il certificato del raccoglitore e il suo nome si verificano sempre**: `ssl.verifyHostName = false` è
  rifiutato. Per un certificato firmato in casa, `ssl.trustStore.location` è il file PEM di chi lo ha
  firmato (non un deposito di chiavi di Java, come in log4j); senza, valgono i certificati del sistema.
  `ssl.hostName` dice il nome atteso nel certificato quando `host` è un indirizzo in cifre o un altro nome.
- **Quale TLS**: OpenSSL 3 se la macchina lo ha (`libssl.so.3`, caricata alla prima connessione: TLS 1.2
  e 1.3); se manca, il TLS della libreria di Blaise, scritto in Pascal, che parla **solo TLS 1.3**: un
  raccoglitore fermo a TLS 1.2 lo rifiuta («protocol_version»).
- **Va per forza dietro un `Async`**: dentro una fibra del server il TLS la fermerebbe col lucchetto
  dell'appender in mano. Un appender TLS senza coda ferma l'avvio (esito 2); in un file riletto viene
  accettato, le sue righe non partono e il server lo dice.
- Una connessione rifiutata per il certificato è una riga non partita come le altre; l'avviso del server
  ne porta il motivo, nell'inglese di chi fa il TLS.
- Non c'è: un certificato del cliente; UDP cifrato.

Provato il 2026-12-22: nei test della libreria contro un server TLS suo (certificato giusto, di un altro
nome, firmato da nessuno, coi due TLS); a mano contro `openssl s_server` e in `server.livetests.pas` contro `tools/ascolta.py` col TLS, anche fermi
a TLS 1.2 (`-tls1_2`). Non provato: una macchina senza `libssl.so.3` dal vivo (il ripiego è nei test),
un raccoglitore vero su Internet, un certificato scaduto o revocato.

**A un raccoglitore HTTP**: l'appender `Http` manda le righe con POST (o PUT).

    appender.web.type = Http
    appender.web.url = https://logs.example.com/ingest
    appender.web.layout.type = JsonLayout
    appender.web.headers.Authorization = Bearer ${env:LOG_TOKEN}
    appender.web.batchSize = 100
    appender.web.batchMillis = 1000
    appender.queue.type = Async
    appender.queue.appenderRef.a.ref = web
    rootLogger = info, queue

- **Il corpo è il testo delle righe, una dopo l'altra**, come le scrive il layout: con `JsonLayout` un
  oggetto JSON per riga (NDJSON, `application/x-ndjson`), che Vector, Fluent Bit, Logstash e VictoriaLogs
  leggono così com'è. **Non** si compongono i formati con un involucro loro: il push di Loki, il `_bulk`
  di Elasticsearch.
- **Una risposta da 200 a 299 vuol dire scritta; ogni altra, e nessuna risposta, non scritta**, per tutte
  le righe della richiesta: contate e perse (non si tengono da parte per rimandarle), e il server dice
  quante e perché («HTTP 503»).
- **A gruppi**: con `batchSize` sopra 1 le righe aspettano in memoria finché sono tante, o il corpo passa
  1 MB, o la più vecchia ha aspettato `batchMillis` (1000). All'arresto ordinato parte ciò che aspetta;
  un programma ucciso lo perde. Senza `batchSize` ogni riga è una richiesta.
- La connessione resta aperta fra le richieste. Una che il raccoglitore ha chiuso nel frattempo si riapre
  e la richiesta si rifà una volta: una riga può arrivare due volte, se il raccoglitore l'aveva presa e
  ha chiuso prima di rispondere.
- `https://` è il TLS di qui sopra (stesse chiavi `ssl.…`, certificato sempre verificato), e come lui
  va per forza dietro un `Async`. Con `http://` senza coda il server avvisa: ogni richiesta aspetta la
  risposta (`readTimeoutMillis`, 5000).
- `method` (`POST`, `PUT`), `contentType`, `headers.NOME = valore` (non `Host`, `Content-Length`,
  `Content-Type`), `connectTimeoutMillis`, `writeTimeoutMillis`, `readTimeoutMillis`,
  `reconnectionDelayMillis`. Un indirizzo con nome e parola d'ordine dentro è rifiutato: vanno in
  un'intestazione, meglio se presa dall'ambiente (`${env:…}`), perché il file dei registri si legge.
- Non c'è: corpo compresso, rimandi (un 301 è una riga non scritta), proxy, HTTP/2.

Provato il 2026-12-23: nei test della libreria contro un server HTTP suo, in chiaro e con TLS (risposte
che dicono no, connessioni che finiscono in ogni modo, un raccoglitore che tace); in `server.livetests.pas` contro
`tools/raccogli_http.py` (righe a gruppi, un raccoglitore che risponde 503). Non provato: un
raccoglitore vero (Vector, VictoriaLogs), il costo sotto carico.

**In una tabella di una base di dati**: l'appender `Database` fa di ogni riga dei registri una riga di una
tabella, in una delle basi di `--db` (SQLite, PostgreSQL, MariaDB, MySQL), dietro una coda:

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

- **La tabella è del sito**: la dichiara con una migrazione (nella bottega `migrazioni/014_app_logs.sql`),
  l'appender non crea nulla. All'avvio, dopo le migrazioni, il server chiede alla base quelle colonne di
  quella tabella: se la base non è fra quelle di `--db`, o la tabella o una colonna mancano, non parte e
  dice quale (esito 2). `connection` è obbligatorio.
- Una colonna prende il valore da un modello (gli stessi dei layout), oppure è il momento dell'evento
  (`isEventTimestamp = true`): quello si scrive come un `TInstant` delle pagine (su PostgreSQL una colonna
  `timestamptz`, altrove un testo) e si rilegge con `DB.FieldInstant`. Le altre colonne sono testi;
  `nullIfEmpty = true` scrive `NULL` al posto del testo vuoto. Le colonne vanno nell'ordine del file.
- **I valori passano sempre come parametri**; non c'è `literal` (in log4j un testo del file che entra
  nell'istruzione così com'è), e chi lo scrive si vede rifiutare il file. Nell'istruzione entrano solo i
  nomi di tabella e colonne, che devono essere lettere, cifre e sottolineature (un punto nella tabella,
  per lo schema).
- `bufferSize` (1) righe si scrivono insieme, in una transazione, o meno se la più vecchia aspetta da
  `bufferMillis` (1000); all'arresto ordinato ciò che aspetta viene scritto, un programma ucciso lo perde.
- Una riga che non si riesce a scrivere è persa e contata (il server lo dice sull'uscita degli errori,
  col motivo); dopo un errore l'appender non riprova per `reconnectIntervalMillis` (5000), e le righe che
  arrivano intanto si perdono subito: una base ferma non fa aspettare ogni riga.
- La connessione è sua (`psplogdb.pas`), non quella della pagina: una pagina che annulla la sua
  transazione non annulla le righe dei registri. Senza una coda davanti il server avvisa: ogni riga è una
  scrittura che la pagina aspetta, e **su SQLite una pagina con una transazione aperta sulla stessa base
  farebbe aspettare la riga fino al tempo massimo (2 secondi) per poi perderla**. Su SQLite sotto molte
  scritture conviene una base a parte per i registri (`--db=logs=…` con le sue `--migrations`).
- Ciò che i registri ricevono prima che le migrazioni siano finite (l'avvio) non arriva nella tabella.
- Un file riletto con un appender `Database` sbagliato (tabella che non c'è) è accettato: le righe si
  contano come perse, col motivo sull'uscita degli errori (il controllo è solo all'avvio).

Nella bottega `/admin/errori` (solo amministratori) mostra quelle righe, dalla più recente, col filtro
per livello. Provato il 2026-12-23: nei test del motore su SQLite e, con `PSP_TEST_PG`, `PSP_TEST_MYSQL`,
`PSP_TEST_MYSQL8`, sui tre server (un testo con apici e un `drop table` dentro arriva intero, come
valore); in `server.livetests.pas` il rifiuto all'avvio e le richieste scritte a gruppi; nella prova della bottega
la pagina. Non provato: il costo sotto carico, una base che cade e torna sotto un server acceso, una
tabella con colonne non di testo (numeri, JSON).
