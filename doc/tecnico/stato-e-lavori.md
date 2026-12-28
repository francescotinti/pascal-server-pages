# Stato di salute, misure, lavori in sottofondo

[English](../en/technical/health-and-jobs.md) · **Italiano**

Fa parte di [`TECNICO.md`](../TECNICO.md).

## Stato di salute (`pspstatus.pas`)

Con `--status-port=PORTA` il programma apre una seconda porta, anche lei solo su 127.0.0.1, per chi sorveglia
il servizio (systemd, un bilanciatore, uno script): non è quella del sito, quindi il proxy non la inoltra e
da fuori non si vede. Senza l'opzione non c'è. È il «health» di Spring Boot Actuator sulla sua porta di
gestione.

| Indirizzo | Risposta |
|---|---|
| `GET /live` | 200 e `{"status":"ok"}` finché il programma risponde |
| `GET /ready` | 200 se può servire le richieste, 503 se un controllo non passa; in JSON, controllo per controllo |
| `GET /metrics` | le misure, nel formato di testo di Prometheus («Misure», più sotto) |

    {"status":"fail","checks":[{"name":"server","status":"ok"},{"name":"db:main","status":"fail","problem":"…"}]}

I controlli di `/ready`, in quest'ordine:

- `server`: non passa quando è arrivato il segnale d'arresto («arresto in corso»);
- `db:NOME`, uno per base di `--db`: una connessione e un'istruzione che legge (`select 1`; su SQLite il
  catalogo, perché `select 1` non tocca il file);
- `sessions`, solo con le sessioni in Redis o Valkey: un `PING` (con le sessioni in una base vale il controllo
  di quella base);
- quelli del sito, col loro `id`: classi che derivano da `TPspHealthCheck` (`OGGETTI.md`, «Il file del sito»);
  la bottega ne ha uno, sulla cartella delle foto, e mostra controlli e numeri in `/admin/stato`
  (`PspStatus()`: c'è anche senza `--status-port`);
- `jobs`, solo in un sito con `<job-queue>` e coi lavori accesi: non passa se chi fa girare i lavori
  non è riuscito a leggere la coda l'ultima volta che ci ha provato (la base non risponde, la tabella
  manca). Le righe fallite **non** lo fanno fallire: un lavoro andato male non toglie il programma dal
  servizio; si contano nelle misure, e lì va messo l'allarme.

Gli esiti di basi, sessioni e sito si tengono 5 secondi (`PspHealthCacheMs`): chi interroga spesso non pesa su
di loro, e un guasto si vede al più 5 secondi dopo. L'arresto si guarda a ogni richiesta. Quando la porta
risponde l'avvio è finito: migrazioni e codice d'avvio vengono prima dell'ascolto, quindi non c'è un
controllo «avvio in corso». Le altre richieste ricevono 404, un metodo diverso da `GET` e `HEAD` 405. Le
risposte non passano dai registri delle richieste.

### Chi legge `/ready`, e l'arresto

All'arresto (SIGTERM) `/ready` passa subito a 503, e con `--stop-delay=SECONDI` il sito serve ancora tutto
per quel tempo prima di smettere d'ascoltare. L'attesa serve **solo a chi interroga `/ready` da sé**, e va
scelta più lunga del tempo che gli occorre per accorgersene (intervallo delle interrogazioni per il numero di
fallimenti che vuole):

- un bilanciatore con controlli attivi (HAProxy con `option httpchk`, NGINX Plus con `health_check`) o
  Kubernetes (`readinessProbe`) tolgono il programma dal giro prima che smetta d'ascoltare, e da lì non
  gli mandano più richieste;
- **nginx gratuito non interroga nessuno**: si accorge che un programma non c'è solo quando una richiesta vera
  fallisce (`max_fails`, `fail_timeout`), e con un solo server nel gruppo non lo esclude mai. Con lui
  l'attesa allunga soltanto l'arresto: si lascia a 0. A proteggere le richieste è `proxy_next_upstream error
  timeout http_503` con **almeno due programmi** dietro: la connessione rifiutata e il 503 dell'arresto
  passano all'altro. Una richiesta non idempotente (`POST`) già inviata nginx non la ripropone, quindi chi
  la manda in quei secondi vede il 503;
- con un solo programma dietro il proxy, durante un riavvio chi arriva riceve un errore per qualche secondo
  (502 dal proxy, o il 503): nessuna opzione lo evita.

Verificato con una ricerca il 2026-12-25 (i controlli attivi solo in NGINX Plus, `max_fails` ignorato con un
solo server, le richieste non idempotenti non riproposte dalla 1.9.13): dai risultati della ricerca e dalla
lista di posta di nginx, non leggendo direttamente le pagine di nginx.org.

Da sapere: un controllo aspetta quanto la base (fino al tempo massimo di un'istruzione, 5 secondi): con una
base ferma `/ready` risponde tardi, non subito. Il testo di `problem` è quello del driver o del sito: la
porta è per chi amministra, non va inoltrata.

### Misure (`pspmetrics.pas`)

`GET /metrics`, sulla stessa porta, dà i conti del programma nel formato di testo di Prometheus
(`text/plain; version=0.0.4`): chi li raccoglie li legge ogni tanto e ne fa grafici e allarmi. È il
`/actuator/prometheus` di Spring Boot.

| Misura | Tipo | Che cosa conta |
|---|---|---|
| `psp_requests_total{class="2xx"}` (da `1xx` a `5xx`) | counter | le risposte del sito per classe di esito, comprese quelle date dallo strato HTTP (400, 413, il 503 dell'arresto) |
| `psp_request_duration_seconds` | histogram | il tempo dalle intestazioni lette alla risposta scritta: fasce a 5, 10, 25, 50, 100, 250, 500 ms, 1, 2,5, 5, 10 s (`_bucket{le="…"}`), somma (`_sum`) e conto (`_count`) |
| `psp_requests_in_flight`, `psp_connections_open` | gauge | richieste in corso e connessioni aperte sulla porta del sito |
| `psp_sessions` | gauge | sessioni nella memoria di questo programma |
| `psp_db_connections_in_use{db="NOME"}` | gauge | connessioni che le pagine stanno usando, per base |
| `psp_db_connections_idle` | gauge | connessioni ai server delle basi tenute da parte, tutte insieme |
| `psp_pages_cached`, `psp_page_compilations_total` | gauge, counter | pagine compilate in memoria, e quante compilazioni dall'avvio |
| `psp_mail_sent_total`, `psp_mail_failed_total` | counter | lettere partite e non partite |
| `psp_rate_limit_refusals_total` | counter | tentativi oltre un limite (`Server.RateLimit`, i limiti degli accessi) |
| `psp_jobs_running` | gauge | lavori in sottofondo che stanno girando (solo coi lavori accesi, come le tre righe sotto) |
| `psp_job_runs_total{job="ID"}`, `psp_job_failures_total{job="ID"}` | counter | i giri finiti di ogni lavoro dichiarato, e quelli finiti con un errore |
| `psp_job_queue_rows{state="ready"}`, `{state="failed"}` | gauge | le righe della coda che aspettano, e quelle che hanno finito i tentativi; ricontate ogni 5 secondi da chi fa girare i lavori |
| `psp_log_events_discarded_total` | counter | righe dei registri scartate da una coda `Async` piena |
| `psp_uptime_seconds`, `psp_memory_resident_bytes`, `psp_stopping` | gauge | secondi dall'avvio, memoria del processo ora (solo su Linux, da `/proc/self/statm`), 1 dopo il segnale d'arresto |

Da sapere:

- **niente etichette per indirizzo**: con gli indirizzi a parametri (`/prodotto/7`) le serie crescerebbero
  senza tetto. Per sapere quale pagina è lenta c'è il registro delle richieste;
- le richieste alla porta dello stato non si contano;
- i conti partono da zero a ogni avvio, e sono di questo programma: con più programmi dietro il proxy chi
  raccoglie li interroga uno per uno;
- un conto è una somma atomica, senza lucchetti. Misurato il 2026-12-25 contro il programma di prima
  (`ab -k -n 40000 -c 64`, con 1 e 4 thread, `index.psp` e un file statico, due serie da tre): nessuna
  differenza fuori dal rumore (la pagina: 12 340 contro 12 380 al secondo con un thread, 38 350 contro 39 040 con
  quattro);
- le durate hanno la precisione del millisecondo: sotto, una richiesta conta zero nella somma.

Il testo è stato letto col parser di riferimento (`prometheus_client` per Python: 16 famiglie, nessun
errore); il formato è stato verificato con una ricerca il 2026-12-25 (la pagina di prometheus.io non è stata
letta direttamente). Non provato con un Prometheus vero; `deploy/prometheus.yml` è un esempio di come
lo si punta alla porta dello stato.

## Lavori in sottofondo (`pspjobs.pas`)

Un sito compilato può dichiarare lavori che girano da soli, fuori dalle richieste: classi che derivano da
`TPspJob` (`pspbean`), nel file del sito (`doc/OGGETTI.md`, «Il file del sito»). È lo `@Scheduled` di Spring.

    <job id="logCleanup" class="TLogCleanupJob" at="03:40"/>     <!-- ogni giorno a quell'ora -->
    <job id="reminders" class="TReminderJob" every="10m"/>       <!-- ogni dieci minuti -->

- `every`: un numero con la sua unità (`30s`, `10m`, `6h`, `1d`), da un secondo a trenta giorni. `at`:
  un'ora del giorno (`03:40`), quella della macchina. Uno dei due.
- Girano dentro il programma, in fibre loro: al più `--job-workers` insieme (1 se non si scrive, fino a 16;
  0 li spegne), e lo stesso lavoro mai due volte insieme. Un lavoro che dura più del suo intervallo riparte
  appena finito, una volta sola: i giri persi non si recuperano.
- A ogni giro l'oggetto è nuovo, con una sessione sua sulla base di dati e con DAO e servizi iniettati come
  a un controller. Non c'è una richiesta: sessione, modulo, risposta e file caricati danno un errore che lo
  dice. Ci sono `Db()`, i valori di `Application`, la posta (`SendMail`, `SendMailLater`, `MailHtml`,
  `MailReplyTo`, `MailCc`, `MailBcc`, `MailAttach`, `MailEnabled`; non `MailAttachUpload`), `PublicUrl`, i
  registri (`LogInfo`…).
- Un'eccezione che esce da `Run` è un giro fallito: una riga `error` del logger `psp.jobs` («lavoro
  logCleanup: fallito dopo 3 ms: …»); una transazione rimasta aperta è annullata, e il lavoro riparte al
  giro dopo. Un giro riuscito è una riga `debug`.
- **Gli orari stanno in memoria**: a ogni avvio si ricomincia. Un lavoro `at` la cui ora cade mentre il
  programma è spento salta fino al giorno dopo. Un lavoro `every` fa il primo giro dopo un intervallo, ma
  al più un minuto dopo l'avvio (se contasse un intervallo intero, uno da «ogni giorno» in un programma che
  riparte ogni giorno non girerebbe mai).
- **Senza `<job-queue>`** non c'è altro: un programma riavviato spesso fa un lavoro `every` più spesso del
  suo intervallo (per ciò che va fatto una volta al giorno: `at`), e con più programmi sulla stessa base
  ognuno fa i suoi giri (i lavori si tengono accesi in uno solo, `--job-workers=0` negli altri).
- **Con `<job-queue>`** l'ultimo giro di ogni lavoro a orario sta nella base, tabella `psp_job_runs`: chi
  sta per fare un giro lo chiede lì, e lo ottiene solo se l'ultimo è più vecchio dell'intervallo (per un
  lavoro `at`: di mezza giornata). Fra più programmi sulla stessa base il giro lo fa quindi uno solo, e
  un programma riavviato non rifà un giro `every` appena fatto: riprende da dove era arrivato. Se la base
  non risponde il giro si salta, con una riga `error`, e si riprova dopo un minuto. Gli orologi dei
  programmi devono andare d'accordo entro pochi secondi.
- L'ora di `at` si calcola quando il giro prima comincia: nel giorno in cui cambia l'ora legale il giro
  cade un'ora prima o dopo.
- All'arresto non ne comincia altri (dal segnale, anche durante `--stop-delay`); quello in corso si aspetta
  insieme alle richieste, entro gli stessi 10 secondi, poi il programma esce e il lavoro resta a metà (la
  transazione aperta la annulla la base). Un lavoro lungo guarda `Stopping()` fra un passo e l'altro.
- Un lavoro che chiama una libreria C (SQLite, libpq) tiene fermo un thread del server finché la chiamata
  non torna, come una pagina.
- `pspd` con sole pagine non ha lavori: servono classi compilate.

Provato nei test del motore (gli orari con l'ora data dal test, un giro col suo DAO, un giro che fallisce,
ciò che il file rifiuta) e dal vivo nella bottega (il suo lavoro fatto girare ogni secondo; `--job-workers=0`).

### La coda (`pspjobqueue.pas`)

Un lavoro può non avere orario e girare quando un oggetto del sito lo chiede: `queue="true"`.

    <job-queue db="bottega"/>
    <job id="orderMail" class="TOrderMailJob" queue="true" attempts="5"/>

    Enqueue('orderMail', Codice);                 // da un controller, un servizio, un altro lavoro
    EnqueueLater('orderMail', Codice, 600);       // non prima di dieci minuti

- La coda è la tabella `psp_jobs` nella base detta da `<job-queue>` (una per sito). La crea, con `psp_job_runs`, il passo
  compilato `TPspJobTableStep`, da registrare nel programma del sito col suo numero
  (`PspAddMigrationStep('bottega', 15, '015 lavori', TPspJobTableStep.Create())`), come la tabella dei
  token. Le istruzioni sono le stesse su SQLite, PostgreSQL, MariaDB e MySQL (provate nei test su tutte).
- `Enqueue` scrive la riga con la sessione dei dati di chi chiama (`Db()`): dentro una transazione aperta
  su quella base il lavoro esiste solo se la transazione è confermata (l'ordine e la sua lettera nascono
  insieme, o non nascono). Il testo dato al lavoro (al più 32 KB) è un identificativo, non i dati interi:
  il lavoro li rilegge.
- Chi fa girare i lavori guarda la coda una volta al secondo (subito, se il lavoro è stato chiesto nello
  stesso programma), prende la riga pronta che aspetta da più tempo e crea il lavoro come quelli a orario,
  con `Payload` (il testo) e `Attempt` (che tentativo è, da 1). Riuscito: la riga sparisce. Fallito: torna
  in coda dopo 30 secondi, poi il doppio ogni volta (al più un'ora), finché ha tentativi (`attempts`: 5 se
  non si scrive, al più 20); poi resta nella tabella come fallita (`state` 2: 0 è pronta, 1 in corso) col
  motivo in `last_error`, finché qualcuno non la toglie.
- **Consegna «almeno una volta».** Una riga presa da un programma che muore a metà torna pronta dopo 5
  minuti (`PspJobLockSeconds`) e il lavoro gira di nuovo; lo stesso se il lavoro è riuscito ma la riga non
  si è potuta togliere. Un lavoro in coda deve reggere di girare due volte (una lettera può partire due
  volte), e durare meno di 5 minuti: oltre, un'altra fibra lo riprende mentre gira ancora.
- Una riga la prende uno solo: l'istruzione che la segna «in corso» la tocca soltanto se è ancora pronta.
  Più programmi sulla stessa base possono quindi svuotare la stessa coda.
- **La posta in coda**: `SendMailLater(destinatario, oggetto, testo)`, nei controller e nei lavori, è
  `SendMail` che non aspetta il relay. La lettera diventa una riga della coda (lavoro `psp.mail`, del
  motore: non si dichiara), con l'HTML, l'indirizzo per le risposte e le copie preparati prima; parte un
  attimo dopo, e se il relay non risponde si riprova otto volte in poco più di un'ora, poi resta fra le
  fallite col motivo. Non porta allegati (li spedisce `SendMail`, anche da un lavoro in coda del sito) e
  sta in 32 KB. Gli errori di chi scrive (indirizzo non valido, posta non configurata, niente
  `<job-queue>`) escono subito, come per `SendMail`; che la lettera sia partita lo dicono i registri,
  non il controller. Può arrivare due volte. All'arresto le lettere ancora in coda restano lì, e
  partono al prossimo avvio.
- All'avvio un sito con `<job-queue>` si ferma se nella base mancano le due tabelle, dicendo quale
  passo le crea.
- Con `--job-workers=0` il programma accoda e non fa: le righe aspettano un programma che i lavori li fa
  girare.
- Un guaio della coda (la base non risponde, la tabella manca) è una riga `error` di `psp.jobs`, scritta
  una volta finché non cambia. Una riga di un lavoro che il file del sito non dichiara più è fallita
  subito.
- `Enqueue` e `EnqueueLater` sono nomi presi negli oggetti del sito (`TPspBean`): una classe che aveva
  un suo metodo con quel nome lo nasconde.
- **Le righe fallite** le vede e le sistema il sito, da una sua pagina (la bottega: `/admin/lavori`),
  con le funzioni di `pspjobs.pas` sulla sessione dei dati della richiesta: `PspQueuedJobs(Db(), stato,
  quante)` dà le righe (`TPspQueuedJob`; `PspJobSummary` dice in poche parole che cosa porta una
  riga: di una lettera il destinatario e l'oggetto), `PspQueueCount(Db(), stato)` quante sono,
  `PspRequeueJob(Db(), id)` rimette in coda una fallita coi tentativi da capo, `PspDiscardJob(Db(), id)`
  la toglie (tutte e due toccano solo una riga fallita). Dei lavori dichiarati `PspJobs().Snapshot()` dà
  giri, falliti, ultimo giro, durata, prossimo giro e ultimo errore (`PspJobs()` è `nil` coi lavori
  spenti; i numeri sono di questo programma dall'avvio).
- Non c'è: priorità fra i lavori, un lavoro chiesto una volta sola per chiave, `SendMailLater` nelle
  pagine senza controller; una pulizia automatica delle righe fallite (restano finché qualcuno non le
  toglie).

Provato nei test del motore, con l'ora data dal test, sulle quattro basi: chiesto e fatto, un fallimento e
poi la riuscita, tre fallimenti e la riga fra le fallite, un lavoro chiesto per dopo, una riga abbandonata
che torna pronta, un lavoro che ne chiede un altro, una transazione annullata, `Enqueue` e `SendMailLater`
da un controller, una lettera in coda spedita, due programmi sullo stesso lavoro a orario (il giro lo fa
uno), un programma riavviato che riprende dall'ultimo giro. Dal vivo nella bottega: la conferma
dell'ordine passa dalla coda (anche attraverso un relay col TLS); coi lavori spenti resta una riga, e un
secondo programma sulla stessa base la spedisce; una riga fallita tolta dalla pagina, e una rimessa in
coda e ripresa subito; le misure e il controllo `jobs` sulla porta dello stato. Non provato: due programmi accesi insieme sulla stessa
coda sotto carico; due programmi che scrivono insieme la prima riga di `psp_job_runs`.
