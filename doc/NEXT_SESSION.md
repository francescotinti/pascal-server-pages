# Prossime attività

Aggiornato il 2026-12-09. Da confermare con l'utente, in ordine:

1. **Versione per Blaise** (`blaise/`; stato, mancanze e difetti noti in `blaise/README.md`). L'emporio
   gira senza modifiche (pagine, dati su SQLite, `global.psp`, indirizzi con parametri, posta su
   cartella, funzioni di utilità), e ci sono i file caricati con la riduzione delle immagini (libgd).
   Prossimi passi, in ordine:
   - **tappa 3** (piano a sé): la bottega intera, con la sua `prova.sh`. Controller, intercettori,
     viste, modulo, tabella, DAO e JSON ci sono (`blaise/examples/scheletro`, `doc/OGGETTI.md`).
     **Da decidere prima con l'utente**: il codice Pascal di un sito su Blaise si riscrive a mano
     (solo viste e pagine restano uguali), quindi la bottega sarebbero due copie da tenere allineate:
     circa 28 controller, 10 DAO, 12 modelli. Alternative da valutare nel piano: copia intera, una
     parte rappresentativa (catalogo, carrello, ordine, un pezzo dell'area riservata), o uno strato
     comune che riduca le differenze (`Db.Param`, JSON). Da guardare lì anche: gli oggetti condivisi
     su Blaise non vedono la pagina (la bottega non ne ha), `TPspDao` solo su SQLite;
   - PostgreSQL e MySQL, `--config`, sessioni su file, posta verso un relay SMTP.
   **Alla fine** (deciso dall'utente): segnalare a chi mantiene Blaise i difetti della libreria elencati
   in `blaise/README.md` (caduta nei tempi massimi, funzioni del compilatore che non rilasciano il testo,
   memoria per fibra creata, attese fra fibre, `THttpFiberServer`, `@Testo[i]` su un parametro,
   `case` su una funzione, `ListDirectory`), con i programmi di riproduzione di
   `~/.cache/psp/perdita`; quando i tempi massimi saranno corretti, rimetterli in `psphttp`
   (`PspDefaultReadTimeoutMs`). Fino ad allora il server Blaise non chiude le connessioni ferme: davanti
   va **sempre** un proxy con i suoi tempi massimi (nginx), anche in prova su una macchina esposta.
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
9. Ripetere la prova di carico, più lunga, sul programma attuale: in quella di due ore la memoria è salita
   lentamente per un'ora e mezza prima di fermarsi.

Da segnalare a chi mantiene il plugin Active Mind (novità del formato dopo il suo supporto ai `.psp`):
`<!--#include file|virtual-->`, oggetti `Application` e `DB`, metodi nuovi di `Request`, `Response`
(ultimo: `Flush`), `Server` (ultimi: `RandomToken`, `TokenHash`, `PublicUrl`, `Route`, `SendMail`, `MailEnabled`, `RateLimit`, `RateRetryAfter`, `RateClear`), `Response.RedirectPermanent`, `Session`, `DB.Query` con il tipo
`TPspQuery`, `DB.LastId`, il file `before.psp` (le sue dichiarazioni valgono in ogni pagina), le funzioni di utilità, le funzioni `Flash`, `SetFlash`, `PasswordHash`, `PasswordCheck`, i metodi `Server.DeleteUpload`, `UploadCount`, `UploadName`, `Request.FileKind`, `FileImageWidth`, `FileImageHeight`, `SaveImage`, `SaveImageCropped`, `Server.ResizeUpload`, `ResizeUploadCropped`, `UploadKind`, `UploadImageWidth`, `UploadImageHeight`, e le pagine usate come viste di un controller (cartelle `_…`, oggetti riempiti dal programma), e le variabili aggiunte dal programma con `pspbean`
(dipendono dal sito: il plugin non può conoscerle dal solo `.psp`). Elenco completo in `MANUALE.md`.
