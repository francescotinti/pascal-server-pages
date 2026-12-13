# Prossime attività

Aggiornato il 2026-12-13.

**La libreria `basedb`** (accesso ai dati per Blaise): fatta e pubblica, https://github.com/francescotinti/basedb;
`blaise/` la usa al commit fissato in `blaise/toolchain.version` (stato e scelte in `doc/ESTRAZIONE_DB.md`).
Resta, con l'OK dell'utente: il registro PasBuild (`pasbuild publish`; vorrebbe una release di Blaise). Da
decidere: tempo massimo di SQLite per istruzione anche nelle pagine; numeri in due copie (`pspscript`,
`pspnumber` e `basedb.values`); se `pspdao` entra nella libreria.

Il resto, da confermare con l'utente, in ordine:

0. **Dispatcher stile `DispatcherServlet`, solo su Blaise, nell'officina**: fatte tutte e quattro le tappe
   (dispatcher a sé e sostituibile, `AddAction`, argomenti legati, `SetErrorHandler`; `doc/OGGETTI.md`, «Il
   dispatcher» e i tre capitoli dopo). Secondo piano approvato (2026-12-12), tre tappe: **A fatta** (pagina del
   sito per il 405 e per le pagine fallite: `NotAllowed`, `PageFailed`); **B fatta**: un oggetto intero come
   argomento di un'azione (`@ModelAttribute`, `PspActionObject`); **C fatta**: prodotti e utenti dell'area riservata
   dell'officina alle azioni, coi moduli come oggetti (`TPspRequestData`; il carrello resta com'è: sceglie
   l'azione da un campo del modulo). Il piano è chiuso. L'utente ci
   sta pensando: costanti delle azioni scritte dal generatore (un nome sbagliato in `AddAction` oggi ferma
   l'avvio, non la compilazione) e argomenti obbligatori. Non verificato dal vivo:
   il 503 dell'officina per un errore della base di dati; l'officina a mano in un browser dopo questi cambi.
   Da segnalare al plugin Active Mind: nulla (non cambia ciò che una pagina `.psp` può scrivere).
   `errore-lenta.psp` su MySQL 8 in `confronta.sh`: una volta su 25 «interrotta: 0» su uno dei due server (misurato
   il 2026-12-13, non dipende da `basedb`): MySQL non interrompe la `sleep`. Da decidere se cambiare la pagina di
   prova (una query lenta vera al posto di `sleep`) o tollerare il caso.

0bis. **Classi nelle pagine, solo su Blaise**: fatte tutte e quattro le tappe (classi di base, ereditarietà,
   proprietà e visibilità, e il sito `blaise/examples/officina`; stato in `blaise/README.md`, «Classi nelle
   pagine»). Gli oggetti delle pagine si conservano in `Session` e `Application` (serializzati). Da decidere con l'utente se servono: interfacce, metodi di
   classe, overload, `as` e conversioni di tipo, nomi delle classi con le maiuscole nei messaggi d'errore.
   Non verificato: l'officina a mano in un browser. Le classi nelle pagine sono da segnalare al plugin
   Active Mind (elenco in fondo).

1. **Versione per Blaise** (`blaise/`; stato, mancanze e difetti noti in `blaise/README.md`). L'emporio
   gira senza modifiche (pagine, dati su SQLite, `global.psp`, indirizzi con parametri, posta su
   cartella, funzioni di utilità), e ci sono i file caricati con la riduzione delle immagini (libgd).
   La bottega c'è intera (`blaise/examples/bottega`: codice del sito in due copie da tenere allineate).
   Ci sono anche `--config`, sessioni su file, relay SMTP, PostgreSQL, MySQL e MariaDB: la tappa 4 è chiusa.
   **Segnalazione inviata** il 2026-12-09: https://github.com/graemeg/blaise/issues/280 (una issue sola, come
   la #274 di un altro utente; testo e programmi in `blaise/segnalazione/`). Da seguire: risposte, e a ogni
   release di Blaise riprovare i programmi e togliere i rimedi che non servono più. Sul ramo principale
   (`c8999ceb`, v0.17.0-SNAPSHOT) `Format` con la precisione è già corretto e c'è `FloatToStr`; gli altri sei
   si riproducono ancora. Per i tempi massimi ora c'è il programma minimo
   (`blaise/segnalazione/deadline_crash.pas`: cade anche sul ramo principale): aggiunto alla issue con un commento. Senza programma minimo: `TFiberWaitGroup`/`TFiberMutex`,
   `THttpFiberServer`. Il progetto è ora fissato alla v0.17.0-SNAPSHOT (`c8999ceb`): quando esce la v0.17.0,
   fissare quella (tag e release in `blaise/toolchain.version`) e riprovare i programmi. In origine: segnalare a chi mantiene Blaise i difetti della libreria elencati
   in `blaise/README.md` (`Format` che ignora la precisione degli interi, caduta nei tempi massimi, funzioni del compilatore che non rilasciano il testo,
   memoria per fibra creata, attese fra fibre, `THttpFiberServer`, `@Testo[i]` su un parametro,
   `case` su una funzione, `ListDirectory`, `@Result` che ferma il compilatore), con i programmi di riproduzione di
   `~/.cache/psp/perdita`; quando i tempi massimi saranno corretti, rimetterli in `psphttp`
   (`PspDefaultReadTimeoutMs`). Fino ad allora il server Blaise non chiude le connessioni ferme: davanti
   va **sempre** un proxy con i suoi tempi massimi (nginx), anche in prova su una macchina esposta.
   **Da decidere** (motore, tutte e due le versioni): sotto scritture continue SQLite si satura e
   qualche richiesta aspetta oltre `PspDbBusyTimeoutMs` (2 s): risponde 500 («database is
   locked»), non scrive a metà. Misurato il 2026-12-09 con 300 scritture a 30 alla volta e un
   disco che sincronizza in 6,6 ms: perse da 7 a 30 su 300 nelle due versioni; con 5 s di attesa
   ne restano; col file in WAL il tempo scende da 17 a 6,5 s ma ne restano; con un thread solo
   (`--threads=1`) nessuna. Le strade: WAL con `synchronous=NORMAL` (file `-wal` e `-shm`
   accanto alla base, da dire nel manuale), oppure una coda delle scritture dentro il processo
   (su Blaise si può con `sqlite3_stmt_readonly`; su SQLdb è più difficile). La verifica di
   `blaise/prova.sh` ora chiede ciò che è garantito: ogni 302 ha la sua riga.
   **Non verificato** della tappa 4: bottega e `TPspDao` su PostgreSQL e su MySQL (le istruzioni della
   bottega sono per SQLite); la lettera d'ordine della bottega attraverso un relay; il server Blaise senza
   `libpq` o `libmariadb` installate; la salita lenta della memoria coi thread predefiniti su PostgreSQL e
   MySQL (ferma con `--threads=1`; causa non dimostrata). Una volta sola, non riprodotto: «413
   max-request» fallito in `blaise/prova.sh`.
   **Da decidere** (versione Free Pascal con FPC 3.2.2): una colonna MySQL `int unsigned` oltre 2^31 si
   legge negativa (difetto di SQLdb; con FPC 3.2.3 in locale è giusta); aggirarlo in `src/pspdb.pas` o lasciare la
   nota del manuale tecnico («usare `bigint`»).
   **Da decidere** (piccolo, tutte e due le versioni): `DB.LastId` su PostgreSQL, senza un insert
   nella pagina, su una connessione ripresa dà l'identificativo di una pagina precedente invece
   dell'errore promesso dal manuale.
2. Controllare se le pull request #313 o #324 di `remobjects/pascalscript` sono entrate: in quel caso
   aggiornare `pascalscript.version`, togliere la patch, rieseguire test ed esperimenti 01 e 04.
3. Da provare a mano in un browser (finora `prova.sh` e istantanee): emporio, bottega, area riservata
   (utenti, catalogo, registro, recupero della parola), foto vere di telefono. Posta: provata contro un
   server SMTP vero in locale (aiosmtpd), non contro un relay su Internet; autenticazione e TLS non ci sono.
4. Installazione come servizio di sistema su una macchina di prova (serve root), con nginx e HTTPS.
5. Dati: certificati client verso la base; basi in sola lettura.
6. Codice all'avvio di ogni sessione.
7. Altre piattaforme (ARM64, Windows, macOS).
8. Scegliere quali idee prese da Fano Framework fare (elenco in `ROADMAP.md`, fase 6): restano token monouso, altri depositi per le sessioni.
9. Prestazioni (`doc/PRESTAZIONI.md`): cercare perché la pagina iniziale della bottega su Blaise va alla
   metà; misurare le scritture nella base e una prova di ore (quella fatta è di 15 minuti per server).
   Ripetere la prova di carico, più lunga, sul programma attuale: in quella di due ore la memoria è salita
   lentamente per un'ora e mezza prima di fermarsi.

Da segnalare a chi mantiene il plugin Active Mind (novità del formato dopo il suo supporto ai `.psp`):
`<!--#include file|virtual-->`, oggetti `Application` e `DB`, metodi nuovi di `Request`, `Response`
(ultimo: `Flush`), `Server` (ultimi: `RandomToken`, `TokenHash`, `PublicUrl`, `Route`, `SendMail`, `MailEnabled`, `RateLimit`, `RateRetryAfter`, `RateClear`), `Response.RedirectPermanent`, `Session`, `DB.Query` con il tipo
`TPspQuery`, `DB.LastId`, il file `before.psp` (le sue dichiarazioni valgono in ogni pagina), le funzioni di utilità, le funzioni `Flash`, `SetFlash`, `PasswordHash`, `PasswordCheck`, i metodi `Server.DeleteUpload`, `UploadCount`, `UploadName`, `Request.FileKind`, `FileImageWidth`, `FileImageHeight`, `SaveImage`, `SaveImageCropped`, `Server.ResizeUpload`, `ResizeUploadCropped`, `UploadKind`, `UploadImageWidth`, `UploadImageHeight`, e le pagine usate come viste di un controller (cartelle `_…`, oggetti riempiti dal programma), le classi dichiarate nelle pagine (solo sul server per Blaise: `class`, `constructor`, `inherited`, `virtual`, `override`, `abstract`, `property`, `private`, `protected`, `public`, `is`), e le variabili aggiunte dal programma con `pspbean`
(dipendono dal sito: il plugin non può conoscerle dal solo `.psp`). Elenco completo in `MANUALE.md`.