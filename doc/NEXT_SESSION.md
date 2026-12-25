# Prossime attività

Aggiornato il 2026-12-25.

**Cache HTTP e compressione**, piano approvato dall'utente il 2026-12-25 (validatori sempre, durate solo
dal file del sito, `ETag` sul corpo delle pagine e compressione nel server spenti se non li si chiede);
una tappa, il suo commit, la CI verde, poi la successiva.

- C1 **fatta** (2026-12-25): `ETag`, `Last-Modified` e 304 per i file statici e per `SendFile`
  (`doc/TECNICO.md`, «Che cosa si serve»). Da sapere:
  - **confermato dall'utente il 2026-12-25** («lascia così»): i file partono con `Cache-Control: no-cache`, non «senza
    `Cache-Control`» come diceva il piano: senza, il browser terrebbe la copia per un tempo scelto
    da lui e uno stile cambiato resterebbe vecchio (`doc/HISTORY.md`). Se preferisce il
    comportamento di nginx (nessun `Cache-Control`) sono due righe in `pspserver.pas`;
  - **ogni sito lo riceve al primo avvio col programma nuovo**: nessuna pagina cambia, i file
    arrivano con tre intestazioni in più;
  - il validatore viene da dimensione e data del file: un file riscritto uguale nello stesso
    millisecondo e della stessa lunghezza passa per non cambiato;
  - una foto della bottega rifatta con lo stesso nome ha una data nuova, quindi un validatore nuovo.
  Non provato: un browser vero; nginx davanti; il costo sotto carico.
- C2 **fatta** (2026-12-25): `<cache path max-age [immutable]>` nel file del sito e `Server.Asset`
  (`doc/TECNICO.md`, «Che cosa si serve»; `doc/OGGETTI.md`, «Il file del sito»; `doc/MANUALE.md`); la
  bottega chiama stile e script con `Server.Asset`. Da sapere:
  - **la versione è dimensione e data del file, non un'impronta del contenuto** (scelta mia, rispetto
    al piano che diceva «impronta»): non si legge il file a ogni pagina e non serve una memoria
    condivisa. Lo stesso file copiato su due macchine con date diverse ha due indirizzi: funziona
    (il server ignora la versione che non è la sua e risponde `no-cache`), ma ogni macchina fa
    riscaricare. Se serve, l'impronta del contenuto è un cambio dentro `AssetAddress`;
  - l'anno di durata vale **solo** se la versione chiesta è quella che il file ha adesso: un indirizzo
    scritto a mano con una versione qualsiasi non mette in cache per un anno il file sbagliato;
  - `<cache>` vale per i file (radice e `SendFile`), **non per le pagine**: una pagina decide
    da sé con `Response.Expires`;
  - `Asset` è un nome nuovo fra i metodi di `Server` (nessuna pagina esistente cambia); una
    vista che chiama `Server.Asset` su un file che non c'è dà errore, non un indirizzo rotto;
  - **la bottega dell'utente sulla 8091 va riavviata** per le viste nuove (con `--dev` legge
    `testa.inc` che chiama `Server.Asset`, che il programma di prima non ha);
  - lo scheletro e l'emporio non usano ancora `Server.Asset`; la bottega non ha regole `<cache>`
    (le foto restano `no-cache`: una foto rifatta ha lo stesso indirizzo).
  Non provato: un browser vero (che non richieda il file con `immutable`); più macchine.
- C3 **fatta** (2026-12-25): `NotModified(Versione)` nei controller e `<etag path>` nel file del sito
  (`doc/TECNICO.md`, «Che cosa si serve»; `doc/OGGETTI.md`, «Il file del sito»). Da sapere:
  - `NotModified` prende **un testo solo** (il piano diceva «etag o data»): una data si passa come
    testo; `Last-Modified` per le pagine non c'è;
  - `NotModified` è un nome nuovo in `TPspController`: un controller di un sito che aveva già un
    metodo con quel nome non compila più;
  - con `<etag>` la pagina gira comunque: si risparmia la banda, non il lavoro; e costa uno SHA-256
    del corpo a ogni richiesta sotto quell'indirizzo (non misurato);
  - una pagina col token dei moduli ha un validatore per sessione: lo stesso visitatore riceve i 304,
    due visitatori no;
  - queste risposte partono con `Cache-Control: private, no-cache` se non ne hanno uno loro;
  - **nessun sito d'esempio li usa**: nella bottega non c'è una pagina che ne guadagni in modo
    evidente (il catalogo cambia col carrello nell'intestazione). Provati nei test e dal vivo sul
    server con `tests/contesto/sito.xml`;
  - nelle pagine senza controller non c'è `Response.NotModified`: da fare se serve.
  Non provato: un browser vero; il costo dell'impronta su pagine grandi.
- C4 **fatta** (2026-12-25): gzip in `deploy/nginx.conf` e `--compress` nel server (`doc/TECNICO.md`, «Che
  cosa si serve»). **Il piano della cache HTTP e della compressione è finito.** Da sapere:
  - spenta se non la si chiede; dietro nginx la fa lui, e **non vanno accese tutte e due**;
  - misurato (4 thread): un file statico va più veloce compresso (la copia compressa resta in
    memoria); **una pagina veloce di 5,7 KB perde il 30%** (da 14 200 a 9 900 al secondo: circa
    0,12 ms di processore a pagina); una pagina lenta non se ne accorge;
  - **BREACH**: sotto HTTPS una pagina compressa che porta il token dei moduli e ripete ciò che
    arriva nella richiesta si presta a quell'attacco. Vale per nginx come per `--compress`; il
    server non fa nulla per impedirlo (né un token mascherato a ogni risposta, come Rails e
    Django, né l'esclusione delle pagine coi moduli). **Deciso dall'utente il 2026-12-25**: resta
    così, nessuna delle due; l'esempio di nginx lo dice in un commento e comprime anche l'HTML;
  - scelte mie: soglia 1 KB, livello 6, 64 file tenuti compressi fino a 1 MB l'uno; i tipi sono
    testi, JSON, XML, script, SVG;
  - la memoria dei file compressi è al più 64 MB (64 file da 1 MB compressi: in pratica molto meno);
  - `deploy/nginx.conf` **non è stato provato con un nginx vero** (la 8080 è di un altro
    programma, e non ho avviato un secondo nginx): le direttive sono quelle del modulo gzip, scritte
    a memoria.
  Non provato: un browser vero; nginx davanti; `--compress` con 24 thread; file oltre 1 MB sotto
  carico (si ricomprimono a ogni richiesta).
- Fuori dal piano: `Range`, brotli, pagine servite da una copia pronta per N secondi, cache
  condivisa in Redis.

**ORM**: non è escluso, è rimandato (utente, 2026-12-25: «è ovvio che dovremmo implementare un ORM»);
prima di pianificarlo si legge il codice di openutils-bshd5.

**Lavori in sottofondo e a orario**, piano approvato dall'utente il 2026-12-25 (coda nella base di dati,
orari semplici `every` e `at`, giri persi non recuperati, consegna «almeno una volta»); una tappa, il suo
commit, la CI verde, poi la successiva.

- L1 **fatta** (2026-12-25): `<job id class every|at>` nel file del sito, `TPspJob`, `--job-workers`
  (`doc/TECNICO.md`, «Lavori in sottofondo»; `doc/OGGETTI.md`, «Il file del sito»); nella bottega la
  pulizia notturna di `app_logs` (`TLogCleanupJob`, alle 03:40, restano ventimila righe). Da sapere:
  - **la bottega dell'utente sulla 8091, al riavvio, avrà quel lavoro acceso**: ogni notte alle 03:40
    toglie le righe più vecchie di `app_logs` oltre le ultime ventimila (oggi la sua tabella è vuota o
    quasi: `avvia.sh` non ha `--log-config`);
  - **nota del side agent accolta**: un lavoro `every` fa il primo giro al più un minuto dopo l'avvio
    (prima: dopo un intervallo intero, e in un programma che riparte più spesso dell'intervallo non
    sarebbe girato mai). Un programma riavviato spesso lo fa quindi più spesso del suo intervallo: per
    ciò che va fatto una volta al giorno si scrive `at`. Dalla tappa L3 un sito con `<job-queue>`
    ricorda l'ultimo giro nella base, e questo non succede più (qui sotto);
  - gli orari sono in memoria: un lavoro `at` la cui ora cade a programma spento salta al giorno dopo
    (scelta approvata);
  - **con più programmi ognuno fa i suoi giri** se il sito non ha `<job-queue>` (con la coda, dalla
    tappa L3, uno solo): negli altri `--job-workers=0`;
  - all'arresto il lavoro in corso ha gli stessi 10 secondi delle richieste, poi resta a metà;
    `TimeoutStopSec` di systemd non cambia (nel piano avevo scritto che andava rivisto);
  - i file caricati non si toccano da un lavoro (`DeleteUpload` dà errore): da aggiungere se serve una pulizia delle foto;
  - la pulizia di `app_logs` era prevista in L4: anticipata per avere una verifica dal vivo.
  Non provato dal vivo: un lavoro in corso all'arresto (l'attesa è scritta, non provata); più lavori
  insieme (`--job-workers` oltre 1); un lavoro `at` aspettato fino alla sua ora vera; il cambio
  dell'ora legale; che cosa costa alle pagine un lavoro lungo.
- L2 **fatta** (2026-12-25): la coda (`doc/TECNICO.md`, «La coda»): `<job … queue="true" attempts>`,
  `<job-queue db>`, `Enqueue`, `EnqueueLater`, tabella `psp_jobs` dal passo `TPspJobTableStep`. Da sapere:
  - **nessun sito d'esempio la usa ancora**: la bottega la prende con la posta in coda (L3), e lì si
    prova dal vivo ciò che finora è provato solo nei test (le fibre del server sulla coda);
  - una riga riuscita si cancella; restano le fallite, col motivo, e **nessuno le toglie** finché non
    c'è la pagina (L4);
  - un lavoro in coda deve durare meno di 5 minuti e reggere di girare due volte (una riga «in corso»
    da più di 5 minuti torna pronta: dopo un riavvio a metà lavoro si aspetta fino a quel tempo);
  - la coda si guarda una volta al secondo: su SQLite è un'apertura della base al secondo per programma
    (non misurato che cosa costa);
  - `Enqueue` e `EnqueueLater` sono nomi presi negli oggetti del sito (`TPspBean`);
  - scelte mie, da cambiare se non piacciono: 5 tentativi se non si scrive, attese di 30 secondi che
    raddoppiano fino a un'ora, 32 KB al più per il testo dato al lavoro.
  Non provato: due programmi insieme sulla stessa coda (provate due prese di fila sulla stessa riga).
- L3 **fatta** (2026-12-25): `SendMailLater` nei controller e nei lavori (`doc/TECNICO.md`, «La coda»);
  con `<job-queue>` un lavoro a orario gira in un programma solo (tabella `psp_job_runs`); la bottega
  conferma gli ordini dalla coda. Da sapere:
  - **la bottega dell'utente sulla 8091, al riavvio, riceve la migrazione 015** (tabelle `psp_jobs` e
    `psp_job_runs`, vuote) e manda la conferma dell'ordine dalla coda, se ha la posta configurata;
  - **il passo `TPspJobTableStep` ora crea due tabelle** (in L2 una): chi avesse applicato quello di L2
    nell'ora fra i due commit non ha `psp_job_runs`, e l'avvio glielo dice (nessun sito d'esempio lo
    usava);
  - **ricordare l'ultimo giro nella base** (la decisione lasciata all'utente in L1) è arrivato da sé con
    la tabella che serve al blocco fra programmi: con `<job-queue>` un lavoro `every` non si rifà dopo
    un riavvio se l'intervallo non è passato. Senza `<job-queue>` resta com'era;
  - un sito con `<job-queue>` e senza le tabelle **non parte** (dice quale passo le crea);
  - una lettera in coda non porta allegati e sta in 32 KB; si riprova otto volte in poco più di un'ora,
    poi resta fra le fallite (**nessuno le toglie né le rimanda** finché non c'è la pagina, L4); può
    arrivare due volte; il controller non sa se è partita (lo dicono i registri);
  - le lettere ancora in coda all'arresto partono al prossimo avvio, non prima di uscire;
  - se la base della coda non risponde, un giro a orario si salta e si riprova dopo un minuto;
  - `SendMail` da un lavoro ora porta HTML, copie e allegati; `SendMailLater`, `MailHtml`, `MailReplyTo`,
    `MailCc`, `MailBcc`, `MailAttach`, `MailEnabled`, `SendMail` sono nomi presi in `TPspJob`;
  - **un difetto trovato da questa tappa, non dei lavori**: mentre la coda si svuotava, una richiesta
    che leggeva una riga e poi scriveva sulla stessa connessione (l'attivazione del secondo fattore)
    riceveva subito un 503 «database is locked» (3 giri su 6 della prova sotto carico). Causa e rimedio
    in `doc/HISTORY.md`: `pspdb` ora chiede una riga avanti. Vale per ogni pagina e ogni base (su
    PostgreSQL e MySQL non cambia nulla di visibile); un errore nel leggere la riga dopo esce quando
    la pagina ci arriva, come prima;
  - **un secondo difetto, della bottega, venuto a galla con quel rimedio**: `RifaiFoto` usava un nome
    fisso per il file di prova, e due foto caricate insieme potevano cancellarselo (una rifiutata come
    «non si legge»: 3 giri su 36). Ora il nome è della richiesta. Prima non si vedeva perché le
    richieste restavano in fila sul blocco di SQLite;
  - con SQLite un lavoro in sottofondo è uno scrittore in più: chi scrive nello stesso istante aspetta
    (fino a 2 secondi), come fra due richieste;
  - scelte mie: otto tentativi per una lettera; mezza giornata come distanza minima fra due giri di un
    lavoro `at`; il recupero della parola d'ordine della bottega resta con `SendMail` (chi lo chiede
    aspetta la lettera subito).
  Non fatto: `Server.SendMailLater` nelle pagine senza controller (un sito di sole pagine non ha di
  solito un file del sito, quindi nemmeno la coda): da fare se serve. Non provato: due programmi accesi
  insieme sotto carico sulla stessa coda (provati uno dopo l'altro dal vivo, e due insieme nei test con
  l'ora data dal test); due programmi che scrivono insieme la prima riga di `psp_job_runs` (il ramo è
  scritto, non provato); orologi discordi fra le macchine.
- L4 **fatta** (2026-12-25): nella bottega le pulizie notturne del registro dell'area (03:45) e dei
  token (03:50) e la pagina `/admin/lavori`; misure dei lavori in `/metrics`, controllo `jobs` in
  `/ready` (`doc/TECNICO.md`, «La coda», «Misure», «Stato di salute»). **Il piano dei lavori in
  sottofondo è finito.** Da sapere:
  - **la bottega dell'utente sulla 8091, al riavvio**, avrà la voce «Lavori» nel menu e le tre
    pulizie della notte; il registro dell'area non si accorcia più mentre si scrive, ma alle 03:45:
    **con `--job-workers=0`, o con un programma che di notte è spento, non si accorcia mai** (un
    lavoro `at` perso non si recupera);
  - una riga fallita **non** porta `/ready` a 503 (scelta mia: un lavoro andato male non deve
    togliere il sito dal servizio): si vede in `/admin/lavori` e nella misura
    `psp_job_queue_rows{state="failed"}`, e nessuno avvisa se non c'è un allarme su quella;
  - le righe fallite restano finché qualcuno non le toglie dalla pagina (nessuna pulizia automatica);
  - una lettera rimessa in coda dalla pagina può arrivare due volte;
  - la pagina mostra i giri del programma che risponde (con più programmi ognuno i suoi); la coda è
    la stessa per tutti;
  - `/admin/lavori` mostra destinatario e oggetto delle lettere fallite (solo agli amministratori);
  - **la pulizia dei valori monouso non c'è** (era nel piano): `authdb` toglie già gli scaduti a ogni
    valore nuovo e non ha un'istruzione per farlo da fuori; se serve, è una funzione nuova della
    libreria.
  Non provato: la pagina in un browser; un lavoro `at` aspettato fino alla sua ora; le misure con un
  Prometheus vero; che cosa costano i due conti ogni 5 secondi (su SQLite stanno nell'apertura della
  base che c'è già, una al secondo).
- Fuori dal piano: lavori scritti come pagine `.psp`, un processo separato che fa solo lavori, priorità
  fra code, lavori concatenati, espressioni cron.

**Stato di salute e misure**, piano approvato dall'utente il 2026-12-25 (porta a parte, 503 dopo l'attesa,
misure nel formato di Prometheus); una tappa, il suo commit, la CI verde, poi la successiva.

- M1 **fatta** (2026-12-25): `--status-port=PORTA`, con `GET /live` e `GET /ready` (`doc/TECNICO.md`,
  «Stato di salute»); i controlli del sito sono classi da `TPspHealthCheck` dichiarate `singleton`
  (`doc/OGGETTI.md`, «Il file del sito»). Da sapere:
  - spenta se non la si chiede; ascolta solo su 127.0.0.1 e non va inoltrata dal proxy (il testo di un
    controllo non passato è quello del driver);
  - gli esiti di basi, sessioni e sito si tengono 5 secondi: un guasto si vede al più 5 secondi dopo;
  - **il controllo «avvio finito e migrazioni applicate» del piano non c'è**: si ascolta solo dopo, quindi
    una porta che risponde lo dice già;
  - un controllo del sito non può usare un DAO (vive fuori dalle richieste); le basi le prova il server;
  - con una base ferma (non spenta) `/ready` aspetta fino a 5 secondi prima di rispondere;
  - le richieste alla porta dello stato non compaiono nei registri delle richieste.
  Non provato: chi la interroga davvero (bilanciatore, Kubernetes, systemd); PostgreSQL o MySQL spenti
  sotto un server acceso (provati SQLite senza cartella e Valkey fermato); un controllo del sito dal vivo
  (provato nei test del motore: arriva con la bottega, M4); il costo di un'interrogazione al secondo.
- M2 **fatta** (2026-12-25): `--stop-delay=SECONDI` e il 503 con `Retry-After` alle richieste nuove
  durante l'arresto (`doc/TECNICO.md`, «Lo strato HTTP» e «Chi legge `/ready`, e l'arresto»). Da sapere:
  - **nota del side agent accolta**: nginx gratuito non interroga `/ready` (lo fanno HAProxy, Kubernetes,
    NGINX Plus). Con lui l'attesa allunga solo l'arresto e resta a 0; contano due programmi e
    `proxy_next_upstream error timeout http_503` (esempio in `deploy/nginx.conf`), e una `POST` già
    inviata non viene riproposta. Con un programma solo, durante il riavvio chi arriva vede un errore;
  - **con un programma solo il 503 non migliora nulla**: prima una richiesta arrivata in quei secondi su
    una connessione aperta veniva servita (o troncata all'uscita), ora riceve il 503. La finestra è il
    tempo in cui altre richieste stanno finendo (al più 10 secondi). L'alternativa, servirla e chiudere
    la connessione, è una riga in `psphttp.pas`: **da decidere dall'utente** se la preferisce;
  - quel 503 lo dà lo strato HTTP: senza le intestazioni del sito, e non è nei registri delle richieste;
  - dal segnale ogni risposta chiude la sua connessione (anche durante l'attesa);
  - `TimeoutStopSec` di systemd deve superare `stop-delay` più 10 (`deploy/psp.service` ha 20);
  - un secondo SIGTERM durante l'attesa non la accorcia.
  Non provato: l'arresto dietro un nginx vero con due programmi, HAProxy, Kubernetes (provate le
  risposte del programma); le richieste che arrivano nell'istante dell'uscita (una connessione ferma
  viene chiusa dall'uscita del programma).
- M3 **fatta** (2026-12-25): `GET /metrics` sulla porta dello stato, nel formato di testo di Prometheus
  (`doc/TECNICO.md`, «Misure»). Da sapere:
  - niente etichette per indirizzo (le serie crescerebbero senza tetto): quale pagina è lenta lo dice il
    registro delle richieste;
  - i conti ripartono da zero a ogni avvio e sono di un programma solo;
  - le connessioni ferme alle basi sono un numero solo, non per base (rispetto al piano);
  - le durate hanno la precisione del millisecondo;
  - la memoria c'è solo su Linux;
  - misurato: nessuna differenza di velocità col programma di prima (1 e 4 thread).
  Non provato: un Prometheus vero che raccoglie (letto il testo col parser di riferimento per Python);
  il costo con 24 thread (misurato con 1 e 4); le misure dopo giorni di servizio.
- M4 **fatta** (2026-12-25): nella bottega `/admin/stato` (controlli e numeri, solo amministratori) e
  un controllo scritto dal sito sulla cartella delle foto (`doc/OGGETTI.md`, «Il file del sito»);
  `deploy/prometheus.yml`. **Il piano dello stato di salute e delle misure è finito.** Da sapere:
  - **la bottega dell'utente sulla 8091 va riavviata** per avere la pagina (gira col programma di
    prima, e con `--dev` il menu nuovo porta a un indirizzo che quel programma non ha);
  - `examples/bottega/avvia.sh` non è stato toccato (è dell'utente): la pagina funziona lo stesso,
    `/ready` e `/metrics` ci sono solo aggiungendo `--status-port=PORTA`;
  - la pagina mostra i numeri del programma che risponde: con più programmi dietro il proxy ognuno
    dà i suoi;
  - `MANUALE.md` non è cambiato (chi scrive pagine non vede nulla di nuovo).
  Non provato: la pagina in un browser; `deploy/prometheus.yml` con un Prometheus vero.
  **Da decidere dall'utente** (da M2): durante l'arresto, servire la richiesta arrivata su una
  connessione aperta e chiuderla, invece del 503 (una riga in `psphttp.pas`).
- Fuori dal piano: tracce distribuite, invio delle misure a un raccoglitore, contatori dichiarati dalle
  pagine, misure per singola pagina, la pagina di stato nello scheletro.

**Intestazioni di sicurezza**, piano approvato dall'utente il 2026-12-24 (accese per tutti, solo dal file
del sito, bottega in `report-only` all'inizio); una tappa, il suo commit, la CI verde, poi la successiva.

- S1 **fatta** (2026-12-24): `X-Frame-Options: DENY`, `Referrer-Policy: strict-origin-when-cross-origin`,
  `Cross-Origin-Opener-Policy: same-origin` su ogni risposta; `<security [path frame referrer opener]>` nel
  file del sito (`doc/TECNICO.md`, «Intestazioni di sicurezza»). Da sapere:
  - **ogni sito le riceve al primo avvio col programma nuovo**: uno mostrato nella cornice di un altro sito
    smette di vedersi finché non scrive `frame="sameorigin"` o `frame="allow"`;
  - una pagina o un controller che imposta la stessa intestazione vince (il recupero della parola della
    bottega resta `no-referrer`);
  - una regola per un indirizzo **eredita** ciò che non scrive da quella del percorso più corto (nota del
    side agent accolta: senza, con la CSP una regola per `/admin` sarebbe rimasta senza politica);
  - non le portano le risposte date prima di arrivare al sito (400, 413, 431 di una richiesta che non si
    legge);
  - solo dal file del sito: `pspd` senza `--context` ha le predefinite e non le può cambiare.
  Non provato: le intestazioni in un browser (provate sulle risposte); il costo sotto carico (tre
  intestazioni e una ricerca fra le regole a risposta: non misurato).
- S2 **fatta** (2026-12-24): HSTS a richiesta (`<security hsts="SECONDI" [hsts-subdomains="true"]>`, solo
  nella regola di tutto il sito; `doc/TECNICO.md`, «Intestazioni di sicurezza»). Da sapere:
  - spenta se non la si chiede, perché non si ritira dal server; per toglierla `hsts="0"`;
  - si manda solo a chi arriva in HTTPS secondo il proxy (`X-Forwarded-Proto`): senza `--trust-proxy`
    l'avvio si ferma dicendo perché;
  - niente `preload` (l'iscrizione all'elenco dei browser è una scelta di chi ha il dominio);
  - nessun sito d'esempio la chiede: l'esempio per chi installa arriva con `deploy/` in S4.
  Non provato: un browser vero dietro nginx con HTTPS (provate le risposte, con l'intestazione del proxy
  scritta dalla prova).
- S3 **fatta** (2026-12-24): `Content-Security-Policy` dichiarata dal sito (`<security csp="…"
  csp-report-only="…">`), per indirizzo ed ereditata come le altre; `csp="off"` la spegne sotto un
  indirizzo. Da sapere:
  - il motore non ne ha una predefinita: un sito che non la scrive non la manda;
  - all'avvio si controlla la forma, non il senso: una direttiva col nome sbagliato (`scrip-src`) passa, e
    il browser la ignora dicendolo nella console;
  - una pagina che manda la sua `Content-Security-Policy` sostituisce quella del sito, non la restringe.
  Non provato: una politica in un browser (arriva con la bottega, S4).
- S4 **fatta** (2026-12-24): lo scheletro applica la politica (`default-src 'self'; base-uri 'self';
  form-action 'self'; frame-ancestors 'none'`), la bottega la manda come `csp-report-only`;
  `deploy/psp.ini` e `deploy/nginx.conf`; `MANUALE.md`, «Stile e script: in un file, non nella pagina».
  **Il piano delle intestazioni di sicurezza è finito.** Da sapere:
  - **la bottega dell'utente sulla 8091 va riavviata** per avere le intestazioni (gira col programma di
    prima); in `report-only` non blocca nulla: la console del browser (F12) dice ciò che bloccherebbe;
  - **da decidere dall'utente**: quando la console è pulita, in `examples/bottega/context.xml` si cambia
    `csp-report-only` in `csp` (e l'attesa della prova, `bottega.livetests.pas`);
  - nei file tracciati della bottega non c'è stile né script scritto nelle pagine: il blocco `<style>` e
    i sei `style="…"` contati nel piano sono in `www/contatto.psp`, che è dell'utente (non aperto: contato
    per differenza). Sotto la politica vera quella pagina perderebbe quello stile;
  - `form-action 'self'`: un modulo che invia a un altro sito sarebbe bloccato (la bottega non ne ha:
    «Entra con…» è un collegamento);
  - l'emporio e le pagine di `www/` non hanno un file del sito, quindi nessuna politica: hanno le tre
    intestazioni predefinite.
  Non provato: la bottega intera in un browser con la politica applicata (provata in Firefox una pagina
  con `QrCode`, stile e script, sotto quella politica); Chrome e Safari; HSTS dietro un nginx vero.
- Fuori dal piano: `nonce` per gli script nelle pagine, raccolta dei rapporti, `Permissions-Policy`.

**Validazione e moduli**, piano approvato dall'utente il 2026-12-23: una libreria a sé, `validator`
(https://github.com/francescotinti/validator, pubblica, in inglese, MIT, senza dipendenze), sul modello delle
`routines` di Apache Commons Validator, **a classi** (`TCheckDigit`, poi `TValidator`: lo ha chiesto l'utente;
le funzioni restano come involucri per le pagine); con le idee di openutils-spring per i moduli. Questa volta
**prima la libreria** (modulo, test, poi motore e bottega), non l'estrazione dal motore: la forma è nota. Una
tappa, il suo commit, la CI verde, poi la successiva.

- V1 **fatta** (2026-12-23): cifre di controllo (`validator.checkdigit`, 13 test): Luhn, EAN-13, ISBN-10 e
  13, ISSN, ISIN, IBAN, ABA, CUSIP, SEDOL, Verhoeff; verifica e calcolo; un'istanza condivisa per ognuna.
  Da sapere: i valori di prova sono stati controllati con una seconda implementazione (in Python) prima di
  entrare nei test.
- V2 **fatta** (2026-12-23): `TValidator` (`validator.core`: un motivo stabile e il valore in forma
  canonica) e i codici: `TCodeValidator` (espressione regolare di `Text.Regex`, lunghezza, cifra), EAN-13,
  EAN-8, UPC-A, ISBN (con conversione a 13), ISSN, ISIN, IBAN (89 paesi), carte di pagamento per circuito.
  Da sapere: **la tabella degli IBAN per paese è ricavata con uno script da `IBANValidator.java` di Apache**
  (unica parte presa dal loro sorgente; detto nel README, nell'unità e in `FONTI.md`; all'utente «basta
  l'attribuzione»); i circuiti delle carte e i loro intervalli sono scritti a memoria (amex, visa,
  mastercard, discover, diners, jcb: niente Maestro, UnionPay, Mir), da rivedere prima di usarli per
  rifiutare un pagamento; una carta «giusta» è solo un numero scritto bene.
- V3 **fatta** (2026-12-23): rete (`validator.inet`, `.punycode`, `.tlds`, `.domain`, `.email`, `.url`; 42
  test in tutto) e **primo uso nel motore**: `PspIsEmail` chiama la libreria, che ora è in
  `toolchain.version`, `toolchain.sh` e nei sei `project.xml`. Da sapere:
  - confronto fra vecchio e nuovo controllo su 61 indirizzi, riferito all'utente: ora passano i segni dello
    standard prima della `@` (`o'brien@…`, `a!b@…`) e i domini con lettere accentate; non passano più i
    domini di primo livello che non esistono (`gmail.cmo`) né quelli riservati alle prove (`.test`,
    `.example`, `.invalid`, `.local`). **Scelta dell'utente: severi** (nessuna eccezione per i nomi di prova:
    il sorgente è pubblico, e un'eccezione direbbe a chiunque quali indirizzi finti passano di sicuro); gli
    script e i test ora usano `example.com`. Un sito che spediva a un dominio di prova va cambiato;
  - l'elenco dei domini di primo livello è una copia di quello IANA del 2026-12-23 (1 435 nomi): invecchia,
    e un dominio nato dopo è rifiutato finché non si rifà l'unità (`tools/tlds.py`) e si fissa il commit
    nuovo. Da decidere: ogni quanto, e se farlo fare alla CI;
  - Punycode è la sola codifica, non tutto IDNA: niente normalizzazione dei caratteri composti (una `ü`
    scritta come `u` più dieresi dà un altro nome), minuscole solo per latino, greco e cirillico;
  - posta: rifiutati la parte fra virgolette, le lettere accentate prima della `@`, l'indirizzo fra
    quadre; URL: `http` e `https`, rifiutati nome e parola d'ordine prima dell'host;
  - non provato: i validatori di rete contro un elenco grande di indirizzi veri; la velocità (ogni
    controllo di un dominio cerca in un testo di 11 KB: non misurato).
- V4 **fatta** (2026-12-23): valori (`validator.number`, `.date`, `.regex`): interi, decimali,
  percentuali, importi, date e ore con un modello, testi con una forma; minimo e massimo; i validatori
  **convertono** (`1.234,50` → `1234.50`, `5/3/2026` → `2026-03-05`). Da sapere: come si scrivono i
  numeri lo dice chi chiama (`ItalianNumbers()`, `EasyNumbers()`…), niente viene dalla macchina; i
  separatori delle migliaia scritti male sono rifiutati (`12.34`); le date non hanno nomi dei mesi, anni
  di due cifre né fusi; i limiti di un decimale e di una data si danno come testo nella forma del valore.
  Non c'è un validatore che dia direttamente un `TDecimal` o un `TDate` di Blaise (la libreria dà il
  testo canonico, che `DecFromStr` legge: provato; per le date `Parse` dà le parti come numeri): il
  motore farà il passo in V6.
- V5 **fatta** (2026-12-23): Italia ed Europa (`validator.it`, `.eu`, `.phone`; 71 test in tutto):
  codice fiscale (anche omocodia e società), partita IVA, CAP, IVA dei paesi dell'Unione, telefono
  E.164. Verificati contro python-stdnum su 122 000 numeri generati: nessuna differenza dopo due
  correzioni (`HISTORY.md`). Dal 2026-12-23 l'IVA di **ogni** paese dell'Unione ha le sue cifre di controllo (i dodici
  che mancavano e l'Irlanda del Nord: deciso dall'utente; regole imparate leggendo python-stdnum, con
  l'attribuzione nell'unità e nel README, e confrontate con lui su 88 000 numeri). Da sapere: non sono
  accettati i numeri degli uffici dello Stato britannico (`GD8888…`); il codice fiscale non sa
  se il comune esiste (servirebbe l'elenco dei codici catastali) né confronta nome e data con altri
  campi del modulo; il CAP è solo un intervallo (00010–98168); il telefono non sa quali prefissi
  esistono, e il prefisso predefinito va bene per l'Italia (lo zero resta) ma non per i paesi dove lo
  zero iniziale cade.
- V6 **fatta** (2026-12-23): nel motore `pspvalid.pas` (validatori per nome, formati del sito, testo
  italiano di ogni rifiuto), `TPspForm.Check`, `CheckAs`, `ErrorCode`, `Clean`, `SetLabel`, `ErrorLine`;
  nelle pagine `IsValid`, `ValueFault`, `ValueMessage`, `CleanValue`, `IsUrl`, `IsIban` (`doc/OGGETTI.md`,
  «I validatori nei moduli»). Da sapere:
  - **i testi nostri cominciano con l'etichetta** («Prezzo: il minimo è 1.»), deciso dall'utente il
    2026-12-23: la mette chi compone il testo, se il campo ha un'etichetta vera; i testi del sito la
    mettono dove scrivono `{field}`. Accanto alla casella l'etichetta si legge due volte (sopra e nel
    testo): è ciò che è stato chiesto;
  - **i formati predefiniti sono rimasti quelli di prima** (date `2026-12-25`, ore `18:05`, numeri con
    virgola o punto): un sito li cambia con `PspSetFormats`, per ora solo dal Pascal (dal file del sito
    in V7). Da decidere se il predefinito deve diventare quello italiano;
  - i limiti nei testi escono nella forma del valore («La data non può essere prima del 2026-01-01.»),
    non in quella del sito;
  - **nomi presi nelle pagine**: `IsValid`, `ValueFault`, `ValueMessage`, `CleanValue`, `IsUrl`, `IsIban`
    (una pagina che li dichiarava non compila più);
  - formati, validatori del sito e testi si impostano prima di avviare il server: cambiarli dopo non è
    protetto da un lucchetto;
  - `creditcard` nel motore accetta **qualsiasi circuito** (nota del side agent accolta il 2026-12-23):
    i sei circuiti della libreria, scritti a memoria e senza Maestro, UnionPay e Mir, restano solo per
    chi crea `TCreditCardValidator` coi nomi. Da fare prima di usarli in una cassa: verificarne gli
    intervalli con una fonte e decidere quali aggiungere;
  - `Email` del modulo ora passa dal validatore: il codice del rifiuto è `email.tld`, `email.format`…
  Non provato: i testi letti da una persona in un modulo vero (arriva con la bottega, V9); il costo di
  un controllo sotto carico. Non fatto: gli errori campo per campo dentro il «problema» JSON (ora c'è
  `ErrorCode`: da decidere se `Unprocessable` deve portarli).
- V7 **fatta** (2026-12-23): le regole dichiarate una volta, nei due modi (`psprules.pas`;
  `doc/OGGETTI.md`, «Le regole dichiarate una volta»): il metodo `Rules` della classe oppure
  `<rules class>` nel file del sito; `Modulo.Validate(Oggetto)`, `Modulo.ValidateAs('nome')`;
  `<formats>` e `<message>` nel file del sito. Da sapere:
  - se classe e file dicono cose diverse **vince il file, campo per campo** (scelta mia: l'utente ha
    chiesto i due modi, non come si compongono; l'alternativa era «il file sostituisce tutta la classe»);
  - `Validate` legge dalla richiesta **solo i campi che le regole nominano**: un campo senza controlli
    va dichiarato (`Accept`, `<field name="…"/>`), altrimenti non arriva nell'oggetto. È voluto (chi
    invia la richiesta non decide proprietà che il modulo non prevede), ma chi si aspetta che ogni
    proprietà scrivibile si riempia da sé lo trova strano;
  - `TPspBean` ha un metodo nuovo, `Rules`: una classe di un sito che aveva già un membro con quel nome
    non compila più;
  - `<formats>`, `<message>` e `<rules>` valgono per tutto il programma (non per registro): due file del
    sito nello stesso programma li condividono;
  - le regole della classe si ricostruiscono a ogni `Validate` (qualche oggetto a richiesta: non
    misurato).
  Non provato: un sito vero che cambia una regola nel file e riparte (arriva con la bottega, V9); il
  file del sito non si rilegge da solo (`--dev` ricarica le pagine, non il file: va riavviato).
  Non fatto: regole che guardano due campi insieme (conferma della parola d'ordine, data di fine dopo
  quella d'inizio): restano nel controller con `Reject`.
- V8 **fatta** (2026-12-23): il blocco del campo nelle viste (`Modulo.Input`, `InputAs`, `TextArea`,
  `Select`, `Checkbox`, `Hidden`, `ErrorBox`; `Prepare`, `PrepareAs`, `AddOption`; `doc/OGGETTI.md`, «Il
  blocco del campo nelle viste»). Da sapere:
  - con `required` nella casella **il browser ferma un campo vuoto prima del server**: il testo che la
    persona vede in quel caso è del browser, non il nostro. Se l'utente preferisce i testi del sito,
    si toglie l'attributo (una riga in `Attributes`, `pspform.pas`) o si mette `novalidate` sul modulo;
  - l'HTML è uno solo, deciso dal motore (`div.field`, `label`, casella, `p.field-message`): un sito
    che vuole un'altra struttura continua a scrivere il suo blocco con `Value`, `Error`, `Caption`;
  - non c'è l'inverso di `CopyTo` (riempire il modulo da un oggetto, per la modifica di una scheda:
    le date andrebbero riscritte nel formato del sito): oggi il controller fa `SetValue` campo per
    campo. Da fare se serve nella bottega (V9);
  - gruppi di scelte (`radio`), più valori nello stesso campo, file: non ci sono.
  Non provato: il blocco in un browser e con un lettore di schermo (arriva con la bottega, V9).
- V9 **fatta** (2026-12-23): bottega e scheletro sulle regole; **il piano di `validator` è finito**.
  Cassa dal file del sito (`<rules name="checkout">`), prodotto dalla classe (`TDatiProdotto.Rules`),
  utente dal controller, appunti dello scheletro dal file (`<rules name="note">`). Da sapere:
  - **la bottega dell'utente sulla 8091 va riavviata**: gira col programma di prima, e con `--dev`
    legge le viste nuove, che chiamano `Modulo.Input` (che quel programma non ha): cassa, prodotto e
    utente lì danno errore finché non riparte;
  - nella cassa ora **il telefono è controllato** (`itphone`: da 8 a 15 cifre col prefisso, +39 se
    manca; chi compra dall'estero deve scrivere il suo `+…`) e **il CAP italiano deve esistere**
    (00010–98168): prima passava qualsiasi testo nel primo e cinque cifre qualsiasi nel secondo;
  - gli elenchi a scelta scritti dal blocco hanno **una voce vuota in cima** (paese, categoria): chi
    la sceglie riceve il rifiuto del campo. Se non piace: `AddOption` con un valore vuoto e un testo
    («Scegli…») la sostituisce, oppure si toglie dal motore;
  - il modulo del prodotto non ha `novalidate`: lì il browser ferma i campi obbligatori vuoti col suo
    testo; la cassa ce l'ha (testi nostri);
  - nell'elenco degli errori l'etichetta è quella della casella: «Telefono (facoltativo): …»;
  - restano scritti a mano (`TCampoTesto` di `before.psp`): ingresso, recupero, profilo, categorie,
    e nel modulo dell'utente ruolo, parole d'ordine e spunte.
  Non provato: i moduli a mano in un browser, un lettore di schermo (fatta un'istantanea di Firefox
  della cassa con gli errori). Non fatto: riempire il modulo da un oggetto (l'inverso di `CopyTo`);
  i formati italiani nel file del sito della bottega (`<formats>`: i prezzi si scrivono già con la
  virgola, le date nei moduli non ci sono).
- Fuori dal piano: il motore a regole XML di Apache (`validator-rules.xml`); controlli che chiedono la rete
  (esistenza del dominio di posta, VIES); l'editor di openutils che carica un oggetto dal suo identificativo.
- **Plugin di PasBuild**, piano approvato dall'utente il 2026-12-23 (nomi in inglese e plugin
  riusabili in un altro progetto: lo ha chiesto lui): eseguibili `plugins/pasbuild-NOME`, ciò che
  fanno qui è in `pasbuild-plugins.properties`.
  - P1 **fatta** (2026-12-23): `pasbuild generate` (gli oggetti dei siti; `-m SITO` per uno solo), che
    `build.sh` chiama al posto del suo blocco di prima; **PasBuild 1.12.0** fissata («usa la versione
    più recente»: la 1.11.1 non dava ai plugin né il modulo né il proprio percorso). Da sapere: un
    plugin non riceve `--compiler`: serve `PASBUILD_COMPILER` nell'ambiente (`build.sh` lo imposta);
    PasBuild 1.12 rifiuta un'opzione che non conosce (prima la ignorava, con tutte quelle dopo); ha
    anche le build in parallelo (`-T`), **non provate** qui.
  - P2 **fatta** (2026-12-23): `pasbuild livetest` (`prova.sh` e poi la prova della bottega; `-m
    bottega` solo lei) e `pasbuild snapshot` (`confronta.sh`; `-p record` registra le attese, come
    `REGISTRA=1`). Da sapere: **non compilano** (provano ciò che c'è in `target/`: prima `./build.sh`),
    perché far compilare a PasBuild prima del plugin salterebbe il generatore e costa mezzo minuto a
    giro; «record» è un profilo perché un plugin non riceve argomenti suoi (PasBuild non si lamenta di
    un profilo che `project.xml` non dichiara, se non compila); gli script `prova.sh` e `confronta.sh`
    restano, e sono ciò che i plugin chiamano: riscriverli in Pascal è il lavoro del cliente di prova.
  - P3 **fatta** (2026-12-23): `./build.sh livetest`, `./build.sh snapshot` (anche `-p record`,
    `-m bottega`); la CI li usa; documenti sui comandi nuovi. **Il piano dei plugin è finito.** Da
    sapere: **la CI ora fa anche la prova intera della bottega** (251 verifiche: prima non la faceva),
    e dura di più; `build.sh` è rimasto, più corto di poco: prepara gli strumenti, dice a PasBuild
    dove sono compilatore e librerie, chiama `generate` prima di compilare e controlla i programmi
    alla fine. Da decidere: quel controllo finale (`ldd`, `readelf`) come quarto plugin (`pasbuild
    linkcheck`?), che lascerebbe a `build.sh` solo strumenti e ambiente; le build in parallelo di
    PasBuild 1.12 (`-T`), non provate.
- **Posta con TLS e autenticazione**, piano approvato dall'utente il 2026-12-23 («Approvo E1-E4, direi
  libreria a sé»): la libreria `mailkit` (https://github.com/francescotinti/mailkit, pubblica, in
  inglese, MIT, senza dipendenze; il nome l'ho scelto io, sul modello di `logkit`: l'utente non ha
  obiettato) e `pspmail.pas` sopra di lei.
  - E1 **fatta** (2026-12-23): la libreria (28 test) e il TLS nel motore: `--mail=smtps://HOST` (465),
    `smtp+starttls://HOST` (587), `--mail-ca=FILE.pem` (`doc/TECNICO.md`, «Posta»). Da sapere:
    - **i testi dei rifiuti nel registro sono cambiati** («posta, HOST:PORTA: destinatario rifiutato:
      risposta 550 (…)»): chi li cercava nei registri con un filtro lo deve aggiornare;
    - certificato sempre verificato e STARTTLS mai facoltativo, senza opzioni per allentare: un relay
      col certificato scaduto o di un altro nome non riceve posta finché non lo si sistema o non si dà
      la sua autorità con `--mail-ca`;
    - con OpenSSL il motivo di un TLS non riuscito è solo «the handshake failed»;
    - la libreria ha già autenticazione, HTML e allegati (provati nei suoi test): il motore non li
      espone ancora.
    Non provato: un relay su Internet (servono credenziali dell'utente); una macchina senza
    `libssl.so.3`; se sotto TLS la richiesta che aspetta tiene fermo un thread o la sua fibra.
  - E2 **fatta** (2026-12-23): `--mail=smtps://UTENTE@HOST`, parola d'ordine da
    `--mail-password-file`, dall'indirizzo o da `PSP_MAIL_PASSWORD` (`doc/TECNICO.md`, «Posta»). Da
    sapere:
    - una coppia sbagliata **non ferma l'avvio**: si scopre alla prima lettera, nel registro («utente o
      parola d'ordine rifiutati: risposta 535»). Da decidere: provare il relay all'avvio (l'avvio
      dipenderebbe dalla rete), oppure un comando a parte che spedisce una lettera di prova;
    - niente OAuth (`XOAUTH2`), come da piano: con Gmail serve una «parola d'ordine per le
      applicazioni». **Microsoft 365 sta togliendo utente e parola d'ordine per spedire** (nota del
      side agent accolta il 2026-12-23, verificata con una ricerca: spento per impostazione
      predefinita da fine dicembre 2026, rimozione da datare nel 2027; date spostate più volte, la
      pagina di Microsoft non è stata letta direttamente). L'utente il 2026-12-24: non pensa
      di usare Microsoft 365 come relay, quindi OAuth resta fuori;
    - l'utente può essere un indirizzo di posta scritto com'è (`smtps://info@example.org@smtp.example.org`:
      l'host comincia dopo l'ultima `@`); `%XX` serve solo per `%`, `/`, `?`, `#` e lo spazio;
    - la parola d'ordine sta in memoria in chiaro per tutta la vita del programma.
    Non provato: un relay vero (servono le credenziali dell'utente); `AUTH LOGIN` dal vivo attraverso
    il server (provato nei test della libreria; il relay finto offre tutti e due e il cliente sceglie
    PLAIN).
  - E3 **fatta** (2026-12-23): aiosmtpd in locale con TLS e utente (dall'inizio e STARTTLS, parola
    giusta e sbagliata); la bottega conferma un ordine attraverso un relay col TLS e l'ingresso (tre
    verifiche nuove nella sua prova: 254). Da sapere: **`examples/bottega/avvia.sh` non è stato toccato**
    (è dell'utente): per spedire davvero dalla bottega del browser vanno aggiunti lì `--mail=smtps://…`
    e `--mail-password-file` (o `PSP_MAIL_PASSWORD`) col conto di un fornitore. Non provato: un relay
    su Internet (Gmail, un fornitore italiano, un servizio di consegna): serve un conto dell'utente.
  - E4 **fatta** (2026-12-23): `Server.MailHtml`, `MailReplyTo`, `MailCc`, `MailBcc`, `MailAttach`,
    `MailAttachUpload` nelle pagine e gli stessi nei controller (`doc/MANUALE.md`, «HTML, copie e
    allegati»). **Il piano della posta è finito.** Da sapere:
    - si **prepara prima** e poi si chiama `SendMail`; ciò che è preparato vale per un messaggio solo
      (scelta mia, per non toccare `SendMail` e non prendere un nome nuovo nelle pagine: l'alternativa
      era un oggetto `Mail`). Se l'utente preferisce l'oggetto, è un cambio di superficie;
    - limiti scelti da me: 10 copie, 5 allegati, 10 MB in tutto, HTML 256 KB; il destinatario resta uno;
    - **nomi presi fra i metodi di `Server`** (non fra i nomi liberi delle pagine): nessuna pagina
      esistente cambia;
    - in una cartella (`dir:`) la copia nascosta è una riga `Bcc:` in testa al file;
    - non c'è il nome del mittente («Bottega <ordini@…>»): `--mail-from` è solo un indirizzo. La
      libreria lo sa fare (`FromName`): da decidere se serve (`--mail-from-name`?);
    - le immagini «in linea» nell'HTML (`cid:`) non ci sono; la bottega **non usa ancora** l'HTML
      nella conferma dell'ordine (resta di solo testo): da fare se l'utente lo vuole.
    Non provato: un messaggio con allegati letto in un programma di posta vero (letto col modulo
    `email` di Python); allegati vicini ai 10 MB sotto carico (stanno in memoria, codificati un terzo
    in più); i metodi dei controller dal vivo in un sito (provati nei test del motore e, dalle pagine,
    dal vivo).
- **Cliente di prova**, piano approvato dall'utente il 2026-12-24 («Approvo T1-T4, modulo nel
  repository, prove separate»): le prove dal vivo riscritte in Pascal col modulo `testclient/`
  (`doc/TECNICO.md`, «Prove dal vivo in Pascal»). A ogni tappa lo script vecchio si toglie solo quando
  il nuovo ha le stesse verifiche, con gli stessi titoli e lo stesso conto, e tre rotte apposta
  falliscono.
  - T1 **fatta** (2026-12-24): il modulo (15 test) e lo scheletro (9 verifiche;
    `examples/scheletro/prova.sh` tolto). Da sapere:
    - le prove partono **solo con `LIVETEST=1`**; `./build.sh` compila e lancia il loro programma, che
      senza la variabile dice «skipped» ed esce con 0. Chi le lancia passa da `tools/livetest.sh
      PROGRAMMA N`, che pretende il conto (nota del side agent accolta);
    - una verifica fallita non ferma le successive (come negli script);
    - il cliente HTTP è scritto nel modulo; quello di Blaise non è stato provato, solo letto;
    - dei cookie si guarda solo il nome: un sito che ne mette due uguali su percorsi diversi non si
      prova bene così.
    Non provato: un sito fuori dal repository con `testclient` installato nel deposito di PasBuild
    (scritto nel README dello scheletro, non eseguito); il modulo su un'altra piattaforma.
  - T2 **fatta** (2026-12-24): l'emporio, 57 verifiche coi titoli di prima
    (`pspd/src/test/pascal/emporio.livetests.pas`; `examples/emporio/prova.sh` tolto). Da sapere:
    l'emporio non è un modulo PasBuild, quindi le sue prove stanno nel modulo `pspd` (`./build.sh
    livetest -m pspd`), dove andranno anche quelle di `prova.sh` (T4); la verifica del prodotto
    inserito a mano ora c'è sempre (prima solo se la macchina aveva il programma `sqlite3`), perché
    la base si tocca con `pspdb`; l'XML della sitemap lo legge il lettore XML di Blaise, non più Python.
  - T3, prima parte **fatta** (2026-12-24): la bottega dal catalogo alla conferma dell'ordine, 73
    verifiche coi titoli di prima (`examples/bottega/src/test/pascal/bottega.livetests.pas`). Da
    sapere: **lo script `examples/bottega/prova.sh` c'è ancora e gira tutto** (le parti dopo partono
    dallo stato che lascia la prima): per ora quelle 73 verifiche si fanno due volte; il programma dei
    test della bottega fa due cose (le regole per `confronta.sh`, e con `LIVETEST=1` le prove dal
    vivo); la richiesta `/../src/views/home.psp` ora arriva al server com'è scritta (`curl` toglieva
    i due punti prima di mandarla), oltre che nella forma di prima.
  - T3, seconda parte **fatta** (2026-12-24): area riservata, secondo fattore, prodotti e foto,
    utenti e ruoli, registro, logger, riavvii, recupero della parola, fornitore esterno, migrazioni,
    regole sui file, API coi token, relay della posta: 254 verifiche in tutto, coi titoli e l'ordine
    dello script; **`examples/bottega/prova.sh` è tolto**. Da sapere:
    - **una verifica dello script non controllava ciò che diceva**: «foto col nome vecchio» pretendeva
      i file `foto-9-…`, ma finiva con `…; [ conto = 4 ]` e bash giudicava solo il conto. I file si
      chiamano `foto-1-…` (anche con lo script): la tabella delle foto a quel punto è vuota e SQLite
      ridà il numero 1. L'attesa ora è `foto-1-…`. **Da decidere**: una foto nuova può prendere il
      numero, e quindi l'indirizzo e il nome dei file, di una tolta (un browser o un proxy con la
      vecchia in memoria mostrerebbe quella): se conta, `autoincrement` sulla tabella `foto` con
      una migrazione nuova;
    - altre verifiche dello script con la stessa forma (`a && b; c`) giudicavano solo l'ultima parte:
      in Pascal si controllano tutte, e passano;
    - le prove della bottega non hanno più `PARTI` (i gruppi a scelta: nessuno li usava) né
      `BOTTEGA=` per provare un altro programma: provano `target/bottega`;
    - le porte le sceglie il sistema (libere al momento), non più PORTA e le tre dopo;
    - servono `python3` e, per il relay, i certificati di prova di `mailkit` (come prima);
    - `prova.sh` della radice lancia le prove della bottega come una delle sue 137 verifiche, e
      `./build.sh livetest` le rilancia dopo: la bottega gira due volte (un minuto in più), finché T4
      non toglie lo script.
  - T4 **fatta** (2026-12-24): il server (`pspd/src/test/pascal/server.livetests.pas`, 137 verifiche
    in dieci prove; **`prova.sh` della radice è tolto**). `./build.sh livetest` ora dà tre righe
    `ALL OK`: pspd (server ed emporio, 194), scheletro (9), bottega (254). Da sapere:
    - **il conto è ancora 137 ma non sono le stesse 137**: 134 hanno il titolo di prima; le tre che
      lanciavano le prove di scheletro, bottega ed emporio non ci sono più (quelle prove girano per
      conto loro, e la bottega non gira più due volte); le tre di `silenzio.py` (connessioni chiuse
      per silenzio) ora si contano (prima fallivano la prova senza comparire nel conto);
    - **le basi dei siti sotto carico stanno su un disco di memoria** (`/dev/shm`,
      `NewMemoryFolder`), come faceva lo script con `/tmp`: sul disco (btrfs) lo scheletro perde
      8 appunti su 200, tre volte su tre. È la saturazione di SQLite già nota (qui sotto, punto 1:
      WAL o coda delle scritture, da decidere): la prova non la nasconde più di prima, ma non la
      misura nemmeno;
    - senza `ab` la verifica di memoria delle 60 000 richieste **fallisce** dicendo che cosa manca
      (prima si saltava): la CI ora installa `apache2-utils`;
    - le verifiche di memoria hanno in più la prova che le richieste sono riuscite (quante risposte
      200, o 403 dove il giro finisce con un modulo rifiutato); le soglie sono quelle di prima;
    - i visitatori insieme sono thread di un programma solo, non più centinaia di `curl`: il
      carico arriva più fitto (tutto il giro dura 80 secondi; lo script alcuni minuti). I livelli
      di memoria misurati sono vicini a quelli dello script, tranne i caricamenti da 200 kB (42 MB
      contro 28: quattro in corso insieme davvero), dove la crescita resta sotto la soglia;
    - non ci sono più `PSPD=`, `PORTA=` e le altre variabili dello script: le porte sono libere
      al momento, il server è `pspd/target/pspd`;
    - una prova sola: `tools/livetest.sh pspd/target/TestRunner N --suite TServerLiveTests.NOME`.
    Restano in Python `relay_finto.py`, `fornitore_finto.py`, `ascolta.py`, `raccogli_http.py`,
    `protocollo.py`, `silenzio.py`, `codice.py`; `ab` per il carico. Non provato: la prova su
    una macchina senza `/dev/shm` (ripiega sulla cartella di lavoro, dove lo scheletro può
    fallire); venti giri di fila delle verifiche di memoria (fatti tre giri interi).
    Da decidere: i carichi di negozio, scheletro e bottega stanno nel modulo `pspd` (come nello
    script) e ne usano i programmi di `examples/*/target`: spostarli ognuno nel suo modulo
    cambierebbe i conti (9, 254) e darebbe un modulo di prove al negozio.
  - T5 **fatta** (2026-12-24, confermata dall'utente quel giorno): le risposte registrate
    (`pspd/src/test/pascal/server.snapshots.pas`, nove prove; **`confronta.sh` è tolto**). `./build.sh
    snapshot` dà `ALL OK (206 checks)`, 234 coi tre server delle basi e Redis. **Il piano del cliente
    di prova è finito.** Da sapere:
    - le attese di `tests/attese` non sono cambiate (registrate di nuovo: nessuna differenza), e i
      titoli sono quelli dello script, tutti nello stesso ordine;
    - le richieste restano scritte con le opzioni di `curl` (`testclient.curl`): una verifica nuova
      si aggiunge come prima, una riga con indirizzo e opzioni;
    - queste prove stanno nel programma dei test di `pspd` ma ci sono solo con `SNAPSHOT=1`
      (`./build.sh livetest` non le fa); un gruppo solo:
      `SNAPSHOT=1 tools/livetest.sh pspd/target/TestRunner 3 --suite TSnapshotTests.TheShop`;
    - non ci sono più le variabili dello script: `REGISTRA=1` è `./build.sh snapshot -p record`
      (`SNAPSHOT_RECORD=1`), `TIENI=1` è `LIVETEST_KEEP=1`; `MOSTRA`, `ATTESE`, `PSPD=`, `PORTA=`
      non hanno un sostituto (le porte sono libere al momento);
    - una verifica fallita dice la prima riga diversa, con atteso e ottenuto, non più le venti
      righe di `diff`;
    - il conto dipende dall'ambiente (206, più 9 per server delle basi, più una per Redis): lo
      calcola `tools/snapshot.sh` dal 206 di `pasbuild-plugins.properties`;
    - non servono più `curl`, `file` e `od`; servono ancora `python3`, `sha256sum`, `stat`.
    Non provato: le prove su una macchina dove `file` darebbe altre misure (non lo si chiama più:
    le misure le legge il Pascal, come le dava `file` qui); quanto spesso fallisce ora
    `errore-lenta.psp` con MySQL 8 (una volta su tre giri: con lo script era una su 25, tre giri non
    bastano a dire se è cambiato).
  - **Deciso dall'utente il 2026-12-24**: `testclient` resta un modulo di questo repository;
    estrarlo in un repository suo si farà «più avanti quando servirà» (un sito fuori dal repository
    che vuole le prove dal vivo).
- Dopo il cliente di prova, il resto dell'elenco deciso il 2026-12-23.

**Registri (logging)**, piano approvato dall'utente il 2026-12-22 («nome logkit, formato properties»): una
libreria a sé ispirata a log4j, come `basedb` e `authdb`; una tappa, il suo commit, la CI verde, poi la
successiva.

- G1 e G2 **fatte**: la libreria `logkit` (https://github.com/francescotinti/logkit, pubblica, in inglese,
  73 test): logger a gerarchia, livelli, appender (uscita, file, file che ruotano, memoria), layout a modello
  e JSON, contesto, configurazione `.properties` in stile log4j2 con rilettura. Da sapere: il README è stato letto dall'utente il 2026-12-22; non ha una CI sua; la configurazione di log4j2 è stata presa a memoria (non ci sono filtri oltre la soglia). Provati il 2026-12-22: due programmi sullo stesso
  file che ruota (6 001 righe su 6 001, tutte intere: una prova sola, non una garanzia), un disco pieno
  (`/dev/full`: le pagine vanno e il server lo dice), un cambio di minuto e uno d'ora veri. Non provato:
  un cambio di giorno o di mese vero.
- G3 **fatta**: il motore sopra la libreria (`psplog.pas`; `doc/TECNICO.md`, «Registri»): `--log=FILE`
  scrive le righe di prima (ora da `psp.access`), `--log-config=FILE`, `--log-level`, `X-Request-Id` in
  ogni risposta e nei registri, SIGHUP che riapre i file. **Da sapere**: senza file dei registri i messaggi
  escono senza il prefisso `pspd: ` di prima, e quelli che andavano sull'uscita degli errori («sessioni
  caricate») ora vanno su quella normale; SIGHUP non ferma più il programma; il motivo di un file sbagliato
  è in inglese (la libreria dà un testo, non le parti: da decidere se darle un elenco di casi, come le
  altre). Gli avvisi di `pspconfig.pas` sulla parola d'ordine leggibile restano `WriteLn` (arrivano prima
  che i registri siano disposti). Provato il 2026-12-22: `logrotate` vero, con `kill -HUP` nel suo `postrotate` (non `systemctl reload`: serve root); i registri dei siti
  compilati (bottega, scheletro) con `--log-config` dal vivo (stesso codice di `pspd`, provato lì).
  Non misurato: i registri sotto carico con uno strumento più veloce di `ab` (a 80 000 richieste al secondo
  il limite è lui), né su una pagina vera per ore.
- G4 **fatta**: `Log` nelle pagine (`Log.Info`…, `Log.Enabled`; un logger per pagina, `page.…` o `view.…`),
  `Request.Id`, `LogInfo`… negli oggetti del sito (`site.NomeDellaClasse`); `tests/pagine/registro.psp`;
  nella bottega il gestore degli errori e la conferma dell'ordine scrivono nei registri, e la sua `prova.sh`
  parte con un file dei registri. Da sapere: `Log` è ora un nome preso nelle pagine (un sito che aveva una
  variabile `Log` non compila più quella pagina); la bottega scrive «ordine … ricevuto» senza dati di chi
  compra (da decidere che cos'altro merita una riga: ingressi, rifiuti, posta non partita). Non provato:
  l'identificativo nelle righe di un oggetto del sito chiamato da una pagina senza controller (provato dal
  controller, dal vivo, e fuori da una pagina, nei test). Da decidere: `Log` nei passi di migrazione e nel
  codice d'avvio (oggi funziona, col logger `page` senza nome di pagina: non provato).
- **Secondo piano dei registri**, approvato dall'utente il 2026-12-22 («prima serve potenziare filePattern
  e aggiungere gli appender asincroni. La compressione può venire dopo», con le idee di openutils-log4j):
  - H1 **fatta**: `filePattern` (`doc/TECNICO.md`, «Registri»): cartella e nome dei file messi da parte,
    `%d{…}` che decide il periodo, `%i`; `strategy.max` tocca solo i file il cui nome intero viene dal
    modello (nota del side agent accolta: test con file estranei nella cartella). Da sapere: senza
    modello, col giro per giorno, ora si cancellano solo `file.AAAA-MM-GG` e `file.AAAA-MM-GG.N` (prima
    ogni `file.qualcosa`); il numero riparte dal più alto rimasto, non dal primo libero. Provati il 2026-12-22: un
    modello su un altro disco (da btrfs a tmpfs: 3 002 righe su 3 002 in 37 file), un cambio di minuto
    e uno d'ora veri. Non provato: un cambio di mese vero. Da sapere: la cartella di `fileName` deve
    esistere (quelle del modello si creano da sé).
  - H2 **fatta**: appender `Async` (`doc/TECNICO.md`, «Registri»): coda limitata e un thread suo davanti
    ad altri appender, `blocking` oppure scarto contato e riferito dal server, coda scritta all'arresto
    ordinato, alla rilettura e a ogni uscita con errore (`PspLogShutdown`). Da sapere: un programma
    ucciso perde ciò che era in coda; su questa macchina non dà guadagno, costa fra lo 0 e il 5% (disco veloce; due serie di
    misure). Provato il 2026-12-22 con un disco lento
    davvero (una FIFO letta a 40 KB al secondo, dieci secondi di carico): diretto 8 237 richieste
    servite, dietro la coda che aspetta 9 334, dietro la coda che scarta 773 464, con l'avviso delle
    righe scartate sull'uscita. **Quella prova ha trovato un difetto**: con SIGTERM la coda non veniva
    scritta (corretto, con una verifica in `prova.sh`). Da sapere: l'arresto aspetta che la coda sia
    scritta, quindi con un disco o un relay fermi dura quanto loro (cinque secondi per posta in coda).
    Non provato: un sito
    compilato che esce senza passare da `PspRunHttpServer`. Da decidere: `--log` dietro una coda
    (oggi diretto).
  - H3 **fatta**: appender `SMTP` (`doc/TECNICO.md`, «Registri»): una posta per ogni riga da `error` in
    su, oggetto da modello, le righe di prima nel testo, errori uguali contati in un riassunto, tetto
    all'ora; spedisce con la posta del server (`--mail`, `--mail-from`; TLS e autenticazione verranno
    con la posta, deciso dall'utente). Da sapere: i testi fissi del riassunto («[3 more]», «The same was
    logged…») sono in inglese, li compone la libreria (da decidere se darle i testi dal programma); un
    file riletto con un appender SMTP e senza posta configurata è accettato, e le poste si contano come
    non partite (il controllo è solo all'avvio). Provati il 2026-12-22: un server SMTP vero in locale
    (aiosmtpd), con l'oggetto con lettere accentate riletto intero da un lettore di posta (il modulo
    `email` di Python); un relay che tace (senza coda la pagina che sbaglia aspetta 5 secondi, le
    altre no; dietro una coda che scarta nessuna aspetta, e il server dice quante righe ha scartato);
    un relay spento (il rifiuto è immediato). Non provato: un relay su Internet; un programma di posta
    vero.
  - H4 **fatta**: elenco dei logger e cambio di livello dal vivo (`PspLogLoggers`, `PspLogSetLevel` in
    `psplog.pas`; nella bottega `/admin/logger`, solo amministratori; `doc/TECNICO.md`, «Registri»). Il
    cambio vale fino alla rilettura del file (cioè quando il file cambia), come deciso. Da sapere: la
    pagina si chiama `/admin/logger` e non `/admin/registri`, perché nella bottega «Registro» è già
    l'elenco di chi ha fatto che cosa; senza file dei registri il cambio dura fino al riavvio; con più
    programmi dietro un proxy vale per quello che riceve la richiesta; l'elenco mostra i logger creati
    finora (una pagina mai aperta non c'è: le si dà un livello scrivendone il nome). Provato il 2026-12-22: la pagina in un'istantanea di Firefox; 1 515 cambi di livello durante
    40 000 pagine, nessun errore (in un'altra serie due 500 «database is locked»: è SQLite sotto le
    scritture del registro dell'area, già noto). Non provato: la pagina a mano in un browser. Da decidere: la
    stessa funzione nelle pagine senza controller (oggi solo dai siti compilati); lo scheletro non ha
    la pagina.
  - H5 **fatta** (2026-12-22): compressione dei file messi da parte, quando `filePattern` finisce in
    `.gz` (`doc/TECNICO.md`, «Registri»). L'utente ha scelto «Deflate in Pascal»: si usa quello della
    libreria di Blaise (`Compression.Gzip`, già nel compilatore fissato), non uno scritto da noi.
    Da sapere: all'arresto la compressione in corso non si aspetta (il file resta non compresso fino
    al prossimo giro nella stessa cartella: con una cartella per mese, uno rimasto nel mese prima
    resta così); un file che non si riesce a comprimere resta com'è e nessuno lo riferisce (c'è il
    conto, `CompressFailures`, non l'avviso del server); `.zip`, `.bz2`, `.xz` rifiutati; il livello
    di compressione è fisso (6). Non provato: file da centinaia di MB (provati 22 MB in un colpo e
    giri da 1 MB sotto carico); un disco pieno durante la compressione.
  - Non si fa: lo stack filtrato (`FilteredPatternLayout`): Blaise non dà lo stack di un'eccezione
    (verificato il 2026-12-22: `Exception` ha solo `Message`, un'eccezione non presa stampa «Runtime
    error 217»). 
- **Terzo piano dei registri**, approvato dall'utente il 2026-12-22: gli appender di rete e di base di
  dati di log4j, **prima** della posta con TLS. Scelte dell'utente: prima la rete, poi la base; la tabella
  dei registri la dichiara il sito con una migrazione (l'appender non crea tabelle); niente `literal`
  (solo valori passati come parametri).
  - K1 **fatta**: appender `Socket`, TCP e UDP (`logkit.socket`; `doc/TECNICO.md`, «Registri»; il
    server avvisa se non ha una coda davanti; `tools/ascolta.py` per le prove). Da sapere: una riga che
    non parte è persa (non c'è una scorta in memoria, come `immediateFail` di log4j); le due costanti
    `MSG_PEEK` e `SOCK_DGRAM` sono scritte nella libreria (uguali su Linux, BSD e macOS). Non provato:
    un raccoglitore vero (Logstash, Vector), una rete vera, IPv6 dal vivo (provato solo il passaggio da
    `::1` a `127.0.0.1`), il costo sotto carico (il percorso di una richiesta non è cambiato: non misurato).
  - K2 **fatta**: appender `Syslog` (`logkit.syslog`, `TSyslogLayout`; `doc/TECNICO.md`, «Registri»):
    RFC 5424 e BSD, il contesto nei dati strutturati. Provato contro un `rsyslogd` 8 vero avviato da
    utente (`~/.cache/psp/syslog`, porta 5514). Da sapere: se non si dice, il formato è RFC 5424 (in log4j è BSD, che perde
    il contesto: nota del side agent accolta) e il protocollo TCP, come in log4j; il numero
    d'impresa predefinito è 32473 (quello degli esempi), non quello di log4j; in TCP solo la fine riga,
    non la lunghezza davanti; il nome del logger è nei dati strutturati, o davanti al testo in BSD
    (`includeLogger`). Non provato: syslog-ng, `journald`, un servizio in rete.
  - K3 **fatta**: TLS per `Socket` e `Syslog` (`protocol = SSL`; `doc/TECNICO.md`, «Registri»):
    certificato e nome sempre verificati, `ssl.trustStore.location` in PEM. OpenSSL 3 se la macchina lo
    ha (TLS 1.2 e 1.3), altrimenti il TLS 1.3 di Blaise (nota del side agent accolta: col solo TLS di
    Blaise un raccoglitore fermo a 1.2 rifiutava). Da sapere: va per forza dietro un `Async` (senza,
    l'avvio si ferma); nel repository di `logkit` c'è una chiave privata **di prova**
    (`src/test/tls`, fatta apposta, scade nel dicembre 2036: allora i test del TLS falliranno e va
    rifatta); `prova.sh` la prende dalla copia di `logkit` sotto `~/.cache/psp`. Non provato: una
    macchina senza `libssl.so.3` dal vivo, un raccoglitore vero su Internet, un certificato scaduto.
    Da decidere: un certificato del cliente.
  - K4 **fatta** (2026-12-23): appender `Http` (`logkit.http`; `doc/TECNICO.md`, «Registri»): una
    richiesta per riga o a gruppi (`batchSize`, `batchMillis`), intestazioni, `https`, connessione
    tenuta. Da sapere: il corpo è NDJSON (Vector, Fluent Bit, Logstash, VictoriaLogs); **i formati di
    Loki e di Elasticsearch `_bulk` non si compongono** (il piano li nominava: da decidere se servono);
    una riga può arrivare due volte dopo una connessione caduta; il thread di ogni coda `Async` ora si
    sveglia una volta al secondo. Non provato: un raccoglitore vero, il costo sotto carico (non
    misurato: il percorso di una richiesta senza `Http` è cambiato solo per quel risveglio).
  - **Difetto trovato durante K4, non dei registri**: l'arresto ordinato finiva ogni tanto con un errore
    di segmento (`Halt` di Blaise da dentro lo scheduler; `doc/TECNICO.md`, «Difetti di Blaise»). Ora
    `psphttp` esce con `_exit`. Con Blaise 0.17.0 e `Halt`: 100 arresti su 100, che non prova nulla
    (dipende dalla disposizione del programma): il rimedio resta. Da fare se l'utente lo vuole: un
    programma piccolo che lo riproduce, per l'autore (invio solo col suo OK).
  - **Blaise 0.17.0 fissata il 2026-12-23** (uscita il 22: https://github.com/graemeg/blaise/discussions/293),
    su richiesta dell'utente. Progetto e quattro librerie passano senza cambiare una riga: 255 test,
    `prova.sh`, `confronta.sh`, bottega, anche coi tre server delle basi; i programmi di
    `segnalazione/` non riproducono più nessuno dei nove difetti. Da sapere: `toolchain.sh` ora passa
    `--rtl-src` a ogni tappa (senza, il compilatore nasceva con `_AtomicCASInt32` non risolto) e
    riscarica il programma della release quando cambia. **Non misurata la velocità** con la 0.17.0
    (l'annuncio parla di arm64; su x86-64 non si sa). Non rifatto: il generatore del riferimento
    delle API in `~/blaise-doc` (va rieseguito a ogni versione). La cartella dell'utente
    `~/IdeaProjects/blaise` è aggiornata nei sorgenti (`93fd0238`), non nel programma compilato.
    Da decidere, ora che c'è una release: i rimedi rimasti in `doc/TECNICO.md` («Difetti di
    Blaise») da togliere uno alla volta misurando; `InstallBlaiseTlsProvider` per la posta con TLS.
  - Dal 2026-12-23, per richiesta dell'utente, i nomi scelti da noi negli esempi e nei file di prova
    sono in inglese (`appender.queue`, non `appender.coda`): rinominati in `prova.sh`, nella prova
    della bottega e in `doc/TECNICO.md`.
  - K5 e K6 **fatte** (2026-12-23): appender `Database` (`logkit.database`, e nel motore
    `psplogdb.pas` sopra `basedb`; `doc/TECNICO.md`, «Registri»): una riga dei registri è una riga di
    una tabella di una base di `--db`, su una connessione sua, a gruppi in una transazione; valori
    solo come parametri, nessun `literal`; la tabella la dichiara il sito con una migrazione, e
    all'avvio il server controlla che ci sia. Nella bottega `/admin/errori` (tabella `app_logs`,
    `migrazioni/014_app_logs.sql`). Il terzo piano dei registri è finito. Da sapere:
    - **al primo avvio col programma nuovo la base dell'utente sotto `~/.cache/psp/bottega` riceve la
      tabella `app_logs`**, vuota: la pagina si riempie solo se il file dei registri ha l'appender
      (`examples/bottega/avvia.sh` è dell'utente e non ha `--log-config`: non toccato);
    - i nomi nuovi sono in inglese dove li sceglie chi configura (tabella `app_logs`, colonne
      `logged_at`, `level`…, classe `TAppLogDao`); l'indirizzo e il titolo della pagina sono in
      italiano come il resto del sito (`/admin/errori`): da cambiare se l'utente li vuole diversi;
    - le colonne sono testi, più quella del momento (un `TInstant`: su PostgreSQL `timestamptz`);
    - su SQLite, senza coda e con una pagina in transazione sulla stessa base, la riga aspetta
      2 secondi e si perde (il server avvisa di un appender senza coda);
    - ciò che i registri ricevono durante l'avvio, prima della fine delle migrazioni, non arriva
      nella tabella; il motivo di una riga non scritta esce nella lingua della base, non tradotto.
    Non provato: il costo sotto carico; una base che cade e torna sotto un server acceso (la pausa
    dopo un errore è provata nei test della libreria con uno scrittore finto); colonne non di testo;
    la pagina a mano in un browser. Da decidere: la pulizia delle righe vecchie di `app_logs` (oggi
    crescono senza tetto: il registro dell'area ne tiene ventimila); la stessa pagina nello scheletro.
  - **Difetto di H5 trovato e corretto durante K1**: un file messo da parte poteva chiedere un numero
    già preso mentre il thread che comprime rinominava nella stessa cartella (un elenco della cartella
    fatto in quel momento saltava un file che c'era: una volta ogni 20–80 giri dei test, su tmpfs). Il
    file restava dov'era fino al giro dopo: nessuna riga persa. Ora il numero non è mai più basso
    dell'ultimo dato né quello di un file che esiste (400 giri su 400). Non capito fino in fondo: perché
    l'elenco salti un file presente (tmpfs sotto rinomine, oppure `ListDirectory` di Blaise).
- Dopo i registri, nell'ordine approvato (ognuno da pianificare a tappe): posta con TLS e autenticazione;
  intestazioni di sicurezza; salute e misure; lavori in sottofondo; cache HTTP e compressione; Argon2id;
  OpenAPI; cliente di prova; passkey; lingue (`ROADMAP.md`).

**Il progetto è ora uno solo**: Blaise e PasBuild su `main`, a moduli (`motore`, `pspd`, `tools/pspbeans`, i siti
in `examples/`); la versione per Free Pascal è sul ramo `fpc` (tag `fpc-ultima`) e riceve solo correzioni.
Da fare dopo il passaggio:

- I dati del browser sotto `~/.cache/psp/bottega` sono della bottega di prima, quelli sotto
  `~/.cache/psp/officina` dell'officina, che ora è la bottega: `examples/bottega/avvia.sh` usa i primi. Da
  decidere quale base tenere (`PSP_BOTTEGA_DB` sceglie il file).
- Inglese: tradotti la pagina iniziale e tre documenti (`doc/en/`). Le traduzioni non sono state rilette riga
  per riga: una lettura dell'utente. Da decidere se tradurre altro (`BLAISE.md`, `ESTRAZIONE_DB.md`,
  `examples/scheletro/README.md`).
- Date di Blaise: fatte nelle pagine e in `basedb`, coi controlli nostri (`IsDate`, `IsValidDate`…) e
  `DB.FieldInstant`. Segnalazione all'autore di Blaise **inviata il 2026-12-19**:
  https://github.com/graemeg/blaise/issues/292 (aspettare la risposta; se corregge `ParseDate` e `DateAddDays`,
  togliere dal manuale i due avvisi). Fatte anche negli oggetti del sito (`pspbean`: proprietà,
  parametri, azioni, `CopyTo`, `MapRow`, JSON) e nei DAO di bottega e scheletro. La data zero (campo vuoto) parte come `NULL`. Da
  decidere: `TDuration` negli oggetti.
- Sul ramo `fpc` la CI parte solo per `main`: se si farà una correzione lì, cambiare `branches` nel suo workflow.
- `doc/PRESTAZIONI.md` è storico (due compilatori): rifare le misure della versione attuale, con uno script nuovo.
- `doc/TECNICO.md` è nato fondendo due documenti: ha in fondo una sezione «Da verificare».
- Memoria per pagina: c'è il tetto di 8 MB a testo (`MaxText`). Non contata la somma di molti testi grandi
  tenuti insieme (array, oggetti): da decidere se serve un conto complessivo; non misurato quanto può prendere
  una pagina scritta apposta.
- Decisi il 2026-12-13, restano «se servirà»: `Response.Flush`, il limite di tempo per pagina (il 503 alle
  richieste nuove durante l'arresto è fatto: tappa M2, 2026-12-25).

**La libreria `basedb`** (accesso ai dati per Blaise): fatta e pubblica, https://github.com/francescotinti/basedb;
il motore la usa al commit fissato in `toolchain.version` (stato e scelte in `doc/ESTRAZIONE_DB.md`).
Resta, con l'OK dell'utente: il registro PasBuild (`pasbuild publish`; vorrebbe una release di Blaise). Da
decidere: tempo massimo di SQLite per istruzione anche nelle pagine; numeri in due copie (`pspscript`,
`pspnumber` e `basedb.values`); se `pspdao` entra nella libreria. Con la stessa strada si può pubblicare il
motore (`psp`) come libreria: oggi si installa in locale con `./build.sh install -m psp`.

**La libreria `migrationsdb`** (migrazioni dello schema per Blaise, sopra `basedb`): fatta e pubblica dal
2026-12-21, https://github.com/francescotinti/migrationsdb; il motore la usa al commit di `toolchain.version`
(`doc/ESTRAZIONE_DB.md`, in fondo). Il piano P1, P2, L1, L2 è finito: passi compilati
(`TPspMigrationStep`), file `.psp` nella cartella delle migrazioni, la libreria, il motore sopra di lei.
Restano:

- Con l'OK dell'utente: il registro PasBuild, come per `basedb`. Il README della libreria non è stato
  riletto dall'utente.
- Da decidere: un passo compilato non ha impronta (cambiato dopo l'applicazione non riparte e nessuno
  avvisa: la regola «una correzione è un passo nuovo» è nei documenti). Si potrebbe dare al passo
  un'impronta dichiarata da chi lo scrive (un testo di versione), così un cambio verrebbe rifiutato come
  per un file.
- Da sapere: `before.psp` della radice vale anche per una migrazione `.psp`, come per `global.psp` (non
  provato che cosa succede se scrive o legge la sessione).
- Da decidere: il blocco fra due programmi che partono insieme sulla stessa base (oggi il secondo fallisce
  sulla riga del primo e riparte); emporio e negozio sulle migrazioni (schema ancora in `global.psp`);
  i file della bottega per PostgreSQL e MySQL.
- La riga di `doc/FONTI.md` su openutils-dbmigration dice ancora che la pagina dell'archivio non si legge
  da qui: l'utente ne ha incollato il testo (nulla di ciò che promette mancava); da aggiornare se lo vuole.

**Secondo fattore (TOTP)**, coi quattro punti confermati dall'utente il 2026-12-22 (segreto in una tabella
del motore; dieci codici di riserva mostrati una volta; l'amministratore che non l'ha attivato può solo
attivarlo; i token delle API senza secondo fattore):

- T1 **fatta**: nel motore (`psptotp.pas`; `TPspAuth`: `SecondFactor`, `LoginCode`, `TotpBegin`,
  `TotpConfirm`…; `doc/OGGETTI.md`, «Chi è entrato»). Da decidere: il segreto è nella base in chiaro
  (cifrarlo con una chiave del server?); «ricorda questo dispositivo» non c'è. Il codice QR c'è dal
  2026-12-22 (`pspqr.pas`, `QrCode` nelle pagine). **Provato dall'utente il 2026-12-22**: un'applicazione vera su un telefono
  (attivazione e codice d'ingresso, nella bottega). Le istruzioni sono provate su PostgreSQL e MySQL nei test della libreria
  `authdb`, non attraverso il motore.
- T2 **fatta**: la bottega (`/admin/codice`, `/admin/attiva`, il profilo, la scheda dell'utente, il
  ripristino dall'ambiente; `doc/OGGETTI.md`, «Un'area riservata»; `tools/codice.py` per gli script).
  **Da sapere**: al primo ingresso dopo questo cambio ogni amministratore (anche quello della base
  dell'utente sotto `~/.cache/psp/bottega`) viene mandato ad attivarlo, e serve un'applicazione sul
  telefono; se non si vuole, `SecondFactorRequired` in `accessoadmin.pas` è il punto. **Provato dall'utente il 2026-12-22** a
  mano in un browser, con un telefono vero (attivazione, poi ingresso col codice). Il codice QR della pagina di
  attivazione è stato inquadrato dal telefono dell'utente quel giorno (prima era letto solo da zxing). Da decidere: una colonna «secondo fattore» nell'elenco degli utenti.
- OpenID Connect come cliente. Risposte dell'utente (2026-12-22): chi entra con un fornitore esterno deve
  esistere già nella tabella degli utenti («per il momento sì»: non nasce al primo ingresso); agli
  amministratori il secondo fattore nostro si chiede comunque.
  - C1 **fatta**: nel motore (`pspoidc.pas`, `pspjwt.pas`; `TPspAuth`: `ExternalBegin`, `LoginExternal`,
    `FindExternal`; `doc/OGGETTI.md`, «Chi è entrato»; `tools/fornitore_finto.py`, `PSP_TEST_OIDC`).
    Provato: i controlli del token con token firmati da openssl; il giro intero contro il fornitore finto
    in rete; documento e chiavi di Google in HTTPS; quattro certificati non validi di badssl.com, tutti
    rifiutati. **Provato dall'utente il 2026-12-22**: un ingresso vero con Google
    (client registrato da lui, ritorno a `http://localhost:8091/admin/ritorno`). **Non provato**: altri
    fornitori veri (Microsoft, Keycloak); il server senza `libssl.so.3`; il costo di una verifica RSA sotto carico. Da decidere: ES256; l'uscita presso il fornitore; un posto nel file del
    sito per dichiarare i fornitori (oggi si creano nel programma).
  - C2 **fatta**: la bottega (`fornitoreconfig.pas`, `/admin/fornitore`, `/admin/ritorno`, «Entra con…»
    nella pagina d'accesso; `doc/OGGETTI.md`, «Un'area riservata»). Si accende dall'ambiente
    (`BOTTEGA_OIDC_ISSUER`, `BOTTEGA_OIDC_CLIENT`, `BOTTEGA_OIDC_SECRET`, `BOTTEGA_OIDC_NAME`) e vuole
    `--public-url`: **`examples/bottega/avvia.sh` non è stato toccato** (è dell'utente), quindi sul
    server del browser il pulsante non c'è finché non le imposta lui. **Provato dall'utente il 2026-12-22** a mano in un browser, con Google: l'utente
    `info` (amministratore, creato quel giorno nella base sotto `~/.cache/psp/bottega`) entra, e gli viene
    chiesto il codice del telefono. Da allora il registro dice da quale fornitore è arrivato anche chi è
    passato dal codice (`EnteredFrom`). Da decidere: legare l'utente alla coppia emittente e `sub` invece che al solo
    indirizzo di posta (oggi chi cambia indirizzo nel profilo cambia anche con chi entra da fuori); un
    utente senza parola d'ordine, che entra solo da fuori; più fornitori insieme.
- Codici QR (`pspqr.pas`): solo il modo a byte. Se servirà: i modi numerico e alfanumerico (codici più
  piccoli per sole cifre o maiuscole), un'immagine PNG oltre all'SVG, i colori.

**Autenticazione, secondo piano** (approvato dall'utente il 2026-12-21; una tappa, il suo commit, la CI
verde, poi la successiva):

- B1 **fatta**: le regole `<protect>` valgono anche per le pagine `.psp` e i file della radice (`GateEntry`
  nel dispatcher, `GateAllows` in `pspserver`); il rifiuto all'avvio per una cartella col nome di una regola
  non c'è più. Non provato: una regola con ruolo su un file dal vivo (solo nei test); il costo sotto carico
  di un file protetto (apre la sessione a ogni richiesta).
- B2 **fatta**: tornare all'indirizzo chiesto dopo l'accesso (`RememberReturn`, `ReturnAddress`; solo
  `GET`, solo indirizzi interni). Nella bottega: solo se è nell'area e il ruolo lo ammette. Da sapere:
  ricordare l'indirizzo apre una sessione anche a chi non è entrato.
- B3 **fatta**: limite ai token sbagliati (`MaxTokenFailures`, 20 ogni 5 minuti per indirizzo: poi 429 con
  `Retry-After`, anche per un token giusto); `PurgeTokens`, che `IssueToken` chiama da sé. Da sapere: più
  programmi dietro lo stesso indirizzo (un NAT) condividono il conto. Non provato: `delete` dei token su
  PostgreSQL e MySQL dal vivo.
- B5 **fatta**: valori monouso con scadenza nella base (`IssueOnce`, `PeekOnce`,
  `ConsumeOnce`, `DropOnce`; tabella `psp_once`); il recupero della parola della bottega li usa
  (`TRecuperoDao` non c'è più; la tabella `recuperi` resta nelle basi nate prima, vuota di senso: da
  decidere se toglierla con un file di migrazione). Seconda parte: il token dei moduli che vale un invio solo (`Session.OnceToken`,
  `Session.CheckOnce`; `OnceToken`, `OnceValid` nei controller). **Non ancora usato nella bottega**
  (la conferma dell'ordine è il posto giusto: tocca la vista, il controller e i tre script di prova che
  inviano `/conferma`): da fare se l'utente lo vuole. Non provato: le istruzioni di `psp_once` su PostgreSQL e MySQL dal vivo (provata la tabella).
- B4 **fatta**: nella bottega il token appena creato si mostra dopo un rimando (`Flash`, letto una volta
  dal profilo, con `no-store`): ricaricare la pagina non ne crea un altro. Da sapere: fino alla richiesta
  dopo il testo del token sta nella sessione di chi l'ha chiesto (con le sessioni su file, anche lì).
- B6 **fatta**: il deposito delle sessioni è sostituibile (`TPspSessionBackend`), con la base di dati
  (`--session-store=db:NOME`, tabella `psp_session_values`) e Redis o Valkey (`redis://…`; cliente
  `pspredis.pas`, nel motore e senza dipendenze: deciso con l'utente il 2026-12-22 che Redis **non** sta
  in `basedb`; estraibile in una libreria sua, nessun repository nuovo senza il suo OK). Stato e limiti in
  `doc/TECNICO.md`, «Sessioni in un deposito esterno». Dal 2026-12-22, per scelta dell'utente, si scrivono
  solo i valori cambiati (una riga o un campo per valore): fra due programmi resta «vince l'ultimo» solo
  sullo stesso valore. Da sapere: chi avesse provato il deposito nella base nell'ora prima di questo
  cambio ha una tabella `psp_sessions` che non serve più (si può cancellare).
  Da decidere anche: un segreto condiviso per `PSPCSRF` fra più programmi; TLS verso Redis. Non
  misurato: il costo sotto carico (una lettura a richiesta; su SQLite ogni operazione apre la base). Non
  provato: Redis vero (provato Valkey 9 in locale; nella CI Valkey 8), Redis con utente (ACL), un
  Redis riavviato sotto un server acceso (la ripresa è scritta, non provata dal vivo).
- Poi: secondo fattore (TOTP), obbligatorio per gli amministratori e facoltativo per gli altri; OpenID
  Connect come cliente («entra con un fornitore esterno»; C1 nel motore, C2 nella bottega). Risposte dell'utente del 2026-12-22 qui sopra
  (deve esistere già; secondo fattore comunque agli amministratori). JWT: non si emettono (i token restano opachi); si leggono solo per OpenID.
- La libreria `authdb` (in inglese, come `basedb`; OK dell'utente il 2026-12-22):
  https://github.com/francescotinti/authdb, pubblica; il motore la usa al commit di `toolchain.version`
  (`doc/ESTRAZIONE_DB.md`, «La terza libreria»).
  - L1 **fatta**: `authdb.password`, `authdb.totp`, `authdb.jwt`, `authdb.oidc` (14 test suoi, 20 coi depositi); nel motore
    `psppassword`, `psptotp`, `pspjwt`, `pspoidc` sono lo strato sopra (nomi `Psp…`, messaggi in italiano):
    pagine, siti e test del motore non sono cambiati. Da sapere: il README della libreria non è stato riletto
    dall'utente; la prova in rete col fornitore finto resta qui (`PSP_TEST_OIDC`), non nella libreria; il
    codice QR resta nel motore (`pspqr.pas`). Con l'OK dell'utente, come per le altre: il registro PasBuild.
  - L2 **fatta**: i depositi nella base (`authdb.tokens`, `authdb.once`, `authdb.secondfactor`; 20 test
    della libreria); `pspauth.pas` li usa sulla connessione della pagina (`TPspDbSession.Connection`).
    Pagine, siti e test del motore non sono cambiati. Le istruzioni di token, valori monouso e secondo
    fattore sono ora **provate su PostgreSQL, MariaDB e MySQL** nei test della libreria (con
    `AUTHDB_TEST_PG`, `…_MYSQL`, `…_MYSQL8`); non attraverso il motore (i test dell'accesso del motore
    girano su SQLite), e la CI della libreria non c'è (non ha un workflow suo: da decidere). Da decidere
    anche: il segreto del secondo fattore cifrato con una chiave del programma; due programmi insieme
    sullo stesso codice (le istruzioni sono scritte perché ne passi uno: non misurato).

**Autenticazione nel motore** (piano approvato dall'utente il 2026-12-21; una tappa, il suo commit, la CI
verde, poi la successiva). Scelte dell'utente: token opachi, tabella degli utenti del sito, regole in XML per
i casi semplici.

- A1 **fatta**: `pspauth.pas`, `TPspAuth` (`doc/OGGETTI.md`, «Chi è entrato»). Da sapere: `MaxPerAddress` e
  gli altri limiti si cambiano nel costruttore, non dal file del sito (il generatore non vede le proprietà di
  una classe del motore).
- A2 **fatta**: `<protect path role login except>` (`doc/OGGETTI.md`, «Chi è entrato»), applicate dal
  dispatcher (`Guard`); `TPspErrorHandler.Forbidden`; la sessione non vale sugli indirizzi `api="true"`.
  Le regole valgono anche per pagine e file della radice dalla tappa B1 (qui sotto).
- A3 **fatta**: token personali (`IssueToken`, `Tokens`, `RevokeToken`, `HasScope`; tabella `psp_tokens` da
  `TPspTokenTableStep`; `<protect … methods scope>`). Non provato: le istruzioni dei token contro PostgreSQL
  e MySQL dal vivo (provata lì solo la tabella). Da decidere, se servirà: un limite ai tentativi con token
  sbagliati; la pulizia dei token scaduti o revocati (oggi restano nella tabella).
- A4 **fatta**: la bottega sopra il motore (`TAccesso` in `accessoadmin.pas`; token dal profilo;
  `/api/prodotti` con `<protect … role scope>` al posto di `TApiGuard` e di `BOTTEGA_API_KEY`, che non
  esistono più; ingressi, uscite, rifiuti, token e scritture dall'API nel registro). Scelta da rivedere con
  l'utente: l'area `/admin` resta sotto `TAdminGuard` (che ora chiede al motore chi è entrato) e non sotto
  una regola `<protect>`, perché senza utenti l'area risponde 404 e una regola rimanderebbe alla pagina
  d'ingresso; i ruoli per zona restano in `RuoloPuo`. Non provato: la bottega a mano in un browser dopo il
  cambio. Se servirà: «ricordami», secondo fattore, OAuth/OpenID, JWT (`ROADMAP.md`).

**REST (R1–R5) e migrazioni (M1, M2) sono finiti**:

- R1 **fatta**: corpo JSON → campi (`pspjsonbody.pas`), quindi argomenti delle azioni, oggetti
  `TPspRequestData`, `Request.Form`; `RequestBody`; token anche in `X-CSRF-Token`. Da decidere con
  l'utente: una lista di valori semplici oggi arriva come testo JSON (`["uno","due"]`), non come campo ripetuto.
- R2 **fatta**: `Created`, `NoContent`, `Conflict`, `Unprocessable`, `Fail`, `WantsJson`; errori come
  «problema» JSON (`pspproblem.pas`) dal controller e dal server. Resta, se serve: gli errori campo per campo
  di un `TPspForm` dentro il problema (oggi `Unprocessable` porta un testo solo); la classe degli errori di un
  sito deve guardare `WantsJson` da sé (la bottega lo farà in R5).
- R3 e R1bis **fatte** insieme: proprietà oggetto e `TList<TClasse>` nel generatore, riempite dal JSON
  annidato (solo classi `TPspRequestData`) e scritte da `PspJsonOf`; `AddBean`, `PspJsonPage`. Restano, se
  servono: liste di testi o numeri (`TList<String>`); queste proprietà visibili alle pagine (oggi no).
- R4 **fatta**: `api="true"` su `<controller>` e `<action>`, `BearerToken`, `SecretMatches`,
  `Unauthorized`, `<cors>`. L'emissione dei token va con l'autenticazione nel motore (terzo lavoro). Da
  sapere: un indirizzo `api="true"` senza intercettore è aperto; il 404 sotto `/api` è JSON solo se chi
  chiama lo chiede (`Accept`), perché nessun indirizzo dichiarato corrisponde.
- R5 **fatta**: `/api/prodotti` nella bottega (`apiprodotticontroller.pas`; dal 2026-12-21 si scrive con un token
  personale, tappa A4: `TApiGuard` e `BOTTEGA_API_KEY` non ci sono più). La
  classe degli errori della bottega ora risponde in JSON a chi parla JSON. Non fatto: OpenAPI dal generatore; `Accept` per scegliere il formato; versioni.
- M1 **fatta**: `pspmigrate.pas`, `--migrations=NOME=CARTELLA`, `--no-migrate`, `--migrate-status`
  (`doc/TECNICO.md`, «Migrazioni»). Le idee di openutils-dbmigration sono prese dai suoi sorgenti su Maven
  Central (la pagina dell'archivio web non si lascia leggere da qui): se l'utente ricorda dalla pagina altro
  che voleva, lo dica. Da decidere: il blocco fra due programmi che partono insieme (oggi il secondo fallisce
  e riparte); migrazioni scritte in Pascal (oggi solo SQL); tornare indietro (non c'è, come deciso).
  **Non spiegato**: durante le prove un `pspd` rimasto orfano (root e base cancellate sotto di lui) non si è
  fermato con `SIGTERM` e rispondeva ancora; sei tentativi di rifarlo, tutti fermati bene. Se ricapita:
  `eu-stack -p PID` prima di chiuderlo (allora: tutti i thread fermi in `McWorkerLoop`).
- M2 **fatta**: `<migrations db path>` nel file del sito; bottega (`migrazioni/001…008`) e scheletro
  (`001_note.sql`, senza più `global.psp`) sulle migrazioni; `global.psp` della bottega tiene solo i dati
  dimostrativi. Le basi nate prima passano senza cambiare (provato su una copia di
  `~/.cache/psp/bottega/bottega.sqlite` e su una base «della prima ora»): al primo avvio col programma nuovo
  la base dell'utente riceve la tabella `psp_migrations`. Restano: emporio e negozio (schema ancora in
  `global.psp`, niente file del sito); bottega su PostgreSQL e MySQL (i file sono per SQLite).

Il resto, da confermare con l'utente, in ordine:

00. **Il file del sito** (`--context=FILE`, XML; `doc/OGGETTI.md`, «Il file del sito»): fatto, e bottega e
   scheletro lo usano (`context.xml`, DAO iniettati). Da decidere: interfacce come tipo di una proprietà
   iniettata; un file che ne include altri; il negozio (ancora in Pascal, senza controller).
   **Da sapere per le misure**: con 24 thread la velocità dipende da dove il linker mette `WeakMutex` di Blaise
   (±30% fra due build dello stesso sorgente, `HISTORY.md` 2026-12-20). Il guadagno della tappa «FindClass»
   (da 1 783 a 3 322) è stato misurato fra due programmi con posizioni diverse: va rifatto a parità di
   posizione. Nella bozza per l'autore di Blaise (`~/.cache/psp/segnalazione-scala/BOZZA.md`, non inviata) c'è
   ora anche questo, con la proposta di non prendere il mutex quando non esistono riferimenti deboli.

0. **Dispatcher stile `DispatcherServlet`** (`pspdispatch.pas`, `doc/OGGETTI.md`, «Il dispatcher» e i capitoli
   dopo; si prova nella bottega): i due piani sono chiusi. L'utente ci sta pensando: costanti delle azioni scritte
   dal generatore (un nome sbagliato in `AddAction` oggi ferma l'avvio, non la compilazione) e argomenti
   obbligatori. Non verificato dal vivo: il 503 della bottega per un errore della base di dati; la bottega a mano
   in un browser dopo questi cambi.
   `errore-lenta.psp` su MySQL 8 in `confronta.sh`: una volta su 25 «interrotta: 0» (MySQL non interrompe la
   `sleep`). L'utente ha deciso di lasciarlo così (2026-12-13): nella CI si rilancia.

0bis. **Classi nelle pagine**: fatte (classi di base, ereditarietà, proprietà e visibilità, interfacce; gli oggetti si
   conservano in `Session` e `Application`, serializzati; stato in `doc/TECNICO.md`). Da decidere con l'utente se
   servono: metodi di classe, overload, `as` e conversioni di tipo, nomi delle classi con le maiuscole
   nei messaggi d'errore.

1. **Blaise** (difetti e rimedi in `doc/TECNICO.md`). Segnalazione inviata il 2026-12-09
   (https://github.com/graemeg/blaise/issues/280, testo e programmi in `segnalazione/`); **l'autore ha risposto il
   2026-12-18**: tutti e nove i difetti corretti. Il progetto è fissato dal 2026-12-23 alla v0.17.0, dove i
   programmi di `segnalazione/` non li riproducono più. I rimedi per le perdite di memoria sono tolti
   (`PspReadFile` chiama `ReadFile`, `case` su una funzione, `ListDirectory`). I tempi massimi sono tornati in `psphttp`
   come opzione: `--read-timeout=SECONDI` chiude chi tace (non chi è lento); senza, come prima, il server non
   chiude le connessioni ferme e davanti va **sempre** un proxy con i suoi tempi massimi (nginx), anche in
   prova su una macchina esposta.
   **Da decidere con l'utente**: i tempi massimi sempre accesi (`PspDefaultReadTimeoutMs` a 75 000). Reggono
   il carico, ma con loro la memoria di ogni server sale di 2-3 MB nelle prime diecimila richieste: quattro
   verifiche di memoria di `prova.sh` su otto finiscono vicine alla soglia o oltre e andrebbero misurate a
   regime (numeri in `HISTORY.md`, 2026-12-18).
   **Da decidere con l'utente**: `TTcpServer.Serve`, `TFiberMutex` e `TFiberWaitGroup` al posto del ciclo di
   accettazione nostro, del mutex di sistema e della pagina nella fibra della connessione. Provati come chiede
   l'autore: reggono il carico, le pagine vanno dal 15 al 25% più piano (numeri in `HISTORY.md`; la modifica e
   le misure sono in `~/.cache/psp/prova-issue-280`).
   **Risposta inviata il 2026-12-19** (prova rifatta a `ea91d220` e a `2a834a18`, col difetto nuovo della
   ricompilazione a pezzi coi metodi `abstract`): aspettare che cosa dice l'autore. Riprovato il 2026-12-19 a `41d4d504`: i difetti di
   `THttpFiberServer` non ci sono più (nemmeno al commit fissato), quello dei metodi `abstract` c'è ancora.
   Confrontato con `psphttp` il 2026-12-19: il nostro resta (`HISTORY.md`). Fatto il 2026-12-20: il corpo delle
   richieste letto da un lettore nostro (`POST` di 20 KB quattro volte più veloce). Fatto anche il rifiuto che il cliente non
   riusciva a leggere (431, 413: ora si chiude dopo aver buttato ciò che arriva). Misurato il 2026-12-20 che cosa frena le
   pagine sotto carico (`HISTORY.md`): la soglia dei 2 KB pesa poco (2-4%). **Da decidere**, in ordine di
   guadagno (le statistiche di memoria di SQLite sono spente dal 2026-12-20, in `basedb`: pagina iniziale
   della bottega da 1 030 a 1 680 al secondo con 24 thread): (b) il
   conteggio dei riferimenti fra thread (albero compilato e testi condivisi): è il freno maggiore, ed è di
   Blaise più che nostro; (c) la `fstatat64` a richiesta senza `--dev` (`FindClass` è fatta il 2026-12-20:
   con 24 thread da 1 783 a 3 322 al secondo; da rifare il campionamento per vedere che cosa frena adesso); (d) una segnalazione all'autore di Blaise (cache dei blocchi grandi, `BytesToString`,
   `_WeakZeroSlots`, scalabilità dell'ARC), con l'OK dell'utente. Deciso di non
   fare: `100 Continue`. La catena di `toolchain.sh`
   non arriva a `2a834a18` (`_AtomicCASInt32`): per fissare un commit più nuovo serve `--rtl-src compiler/src/main/pascal` nelle tappe
   (come si è fatto a mano: `doc/HISTORY.md`, 2026-12-19).
   **Trovato il 2026-12-25** (tappa L3 dei lavori): parte di quei rifiuti non veniva dall'attesa ma da
   una lettura non finita che teneva il blocco di lettura (rifiuto all'istante alla scrittura dopo). Ora
   `pspdb` legge una riga avanti e la ricerca di una riga sola libera subito il blocco. **Da rimisurare**
   le 300 scritture a 30 alla volta e lo scheletro su disco: possono essere migliorati, non lo so.
   **Da decidere**: sotto scritture continue SQLite si satura e qualche richiesta aspetta oltre
   `PspDbBusyTimeoutMs` (2 s): risponde 500 («database is locked»), non scrive a metà. Misurato il 2026-12-09 con
   300 scritture a 30 alla volta: perse da 7 a 30 su 300; col file in WAL il tempo scende da 17 a 6,5 s ma ne
   restano; con un thread solo (`--threads=1`) nessuna. Visto di nuovo il 2026-12-13: `prova.sh` con i dati su
   disco (btrfs) invece che in `/tmp` (tmpfs) fallisce i «200 visitatori insieme» dello scheletro. Le strade: WAL con `synchronous=NORMAL` (file `-wal` e
   `-shm` accanto alla base, da dire nel manuale), oppure una coda delle scritture dentro il processo (si può con
   `sqlite3_stmt_readonly`).
   **Non verificato**: bottega e `TPspDao` su PostgreSQL e su MySQL (le istruzioni della bottega sono per SQLite);
   la lettera d'ordine della bottega attraverso un relay; il server senza `libpq` o `libmariadb` installate; la
   salita lenta della memoria coi thread predefiniti su PostgreSQL e MySQL (ferma con `--threads=1`; causa non
   dimostrata).
   **Da decidere** (piccolo): `DB.LastId` su PostgreSQL, senza un insert nella pagina, su una connessione ripresa
   dà l'identificativo di una pagina precedente invece dell'errore promesso dal manuale.
2. Da provare a mano in un browser (finora `prova.sh` e istantanee): emporio, bottega, area riservata
   (utenti, catalogo, registro, recupero della parola), foto vere di telefono. Posta: provata contro un
   server SMTP vero in locale (aiosmtpd), non contro un relay su Internet; autenticazione e TLS non ci sono.
3. Installazione come servizio di sistema su una macchina di prova (serve root), con nginx e HTTPS.
4. Dati: certificati client verso la base; basi in sola lettura.
5. Codice all'avvio di ogni sessione.
6. Altre piattaforme (ARM64, Windows, macOS).
7. Scegliere quali idee prese da Fano Framework fare (elenco in `ROADMAP.md`, fase 6): restano token monouso,
   altri depositi per le sessioni.
8. Prestazioni: cercare perché la pagina iniziale della bottega andava alla metà rispetto alla versione Free
   Pascal; misurare le scritture nella base e una prova di ore.

Da segnalare a chi mantiene il plugin Active Mind (novità del formato dopo il suo supporto ai `.psp`):
`<!--#include file|virtual-->`, oggetti `Application` e `DB`, metodi nuovi di `Request`, `Response`
(ultimo: `Flush`), `Server` (ultimi: `Asset`, `RandomToken`, `TokenHash`, `PublicUrl`, `Route`, `SendMail`, `MailEnabled`, `MailHtml`, `MailReplyTo`, `MailCc`, `MailBcc`, `MailAttach`, `MailAttachUpload`, `RateLimit`, `RateRetryAfter`, `RateClear`), `Response.RedirectPermanent`, `Session` (ultimi: `OnceToken`, `CheckOnce`), le funzioni `IsValid`, `ValueFault`, `ValueMessage`, `CleanValue`, `IsUrl`, `IsIban`, i metodi del modulo nelle viste (`Input`, `InputAs`, `TextArea`, `Select`, `Checkbox`, `Hidden`, `ErrorBox`, `Caption`, `Clean`, `ErrorCode`, `ErrorField`, `ErrorLine`), l'oggetto `Log` (`Trace`, `Debug`, `Info`, `Warn`, `Error`, `Enabled`), `Request.Id`, `DB.Query` con il tipo
`TPspQuery`, `DB.LastId`, il file `before.psp` (le sue dichiarazioni valgono in ogni pagina), le funzioni di utilità, le funzioni `Flash`, `SetFlash`, `QrCode`, `PasswordHash`, `PasswordCheck`, i metodi `Server.DeleteUpload`, `UploadCount`, `UploadName`, `Request.FileKind`, `FileImageWidth`, `FileImageHeight`, `SaveImage`, `SaveImageCropped`, `Server.ResizeUpload`, `ResizeUploadCropped`, `UploadKind`, `UploadImageWidth`, `UploadImageHeight`, e le pagine usate come viste di un controller (cartelle `_…`, oggetti riempiti dal programma), le classi dichiarate nelle pagine (`class`, `constructor`, `inherited`, `virtual`, `override`, `abstract`, `property`, `private`, `protected`, `public`, `is`, `interface` con `class(Base, IUno)`), le date coi tipi di Blaise (`TDate`, `TTime`, `TDateTime`, `TDuration`, `TInstant`, `TTimeZoneOffset`, con campi e metodi: `Data.Year`, `Data.ToString()`; le funzioni `MakeDate`, `ParseDate`, `LocalNow`, `InstantNow`, `DateAddDays` e le altre di `DateUtils`; le nostre `IsDate`, `IsTime`, `IsDateTime`, `IsValidDate`, `IsValidTime`, `IsValidDateTime`; `FormatDateTime(formato, valore)`; `DB.FieldDate`, `FieldTime`, `FieldDateTime`, `FieldInstant`; tolte `Now`, `Date`, `ParseDateTime(formato, testo)`, `IsDate(formato, testo)`), e le variabili aggiunte dal programma con `pspbean`
(dipendono dal sito: il plugin non può conoscerle dal solo `.psp`). Elenco completo in `MANUALE.md`.