# Prossime attività

Aggiornato il 2026-12-09. Da confermare con l'utente, in ordine:

1. **Due decisioni emerse dal confronto fra i due server** (difetti della versione per Free Pascal,
   non corretti perché cambiano ciò che le pagine vedono):
   - `ParseDateTime`/`IsDate` accettano mese o giorno a zero (`2026-00-10` → 30 dicembre 1899, `IsDate`
     dice «sì»). Proposta: rifiutarlo nei due server.
   - `StrToInt` in Pascal Script non dà mai errore (`'abc'` → −1; oltre i 32 bit tronca); in Blaise è
     un errore. Proposta: lasciare Pascal Script com'è (una predefinita non si sostituisce in modo
     affidabile), tenerlo scritto nel manuale, e far dare errore solo a Blaise com'è ora; oppure
     copiare il −1 in Blaise per avere pagine identiche.
2. **Versione per Blaise** (`blaise/`; stato, mancanze e difetti noti in `blaise/README.md`). L'emporio
   gira senza modifiche (pagine, dati su SQLite, `global.psp`, indirizzi con parametri, posta su
   cartella, funzioni di utilità). Prossimi passi, in ordine:
   - file caricati (`multipart/form-data`) e immagini; `REMOTE_ADDR`; arresto ordinato; registro
     delle richieste;
   - controller e viste (la bottega);
   - PostgreSQL e MySQL, `--config`, sessioni su file, posta verso un relay SMTP.
   **Alla fine** (deciso dall'utente): segnalare a chi mantiene Blaise i difetti della libreria elencati
   in `blaise/README.md` (caduta nei tempi massimi, funzioni del compilatore che non rilasciano il testo,
   memoria per fibra creata, attese fra fibre, `THttpFiberServer`), con i programmi di riproduzione di
   `~/.cache/psp/perdita`; quando i tempi massimi saranno corretti, rimetterli in `psphttp`
   (`PspDefaultReadTimeoutMs`). Fino ad allora il server Blaise non chiude le connessioni ferme: davanti
   va **sempre** un proxy con i suoi tempi massimi (nginx), anche in prova su una macchina esposta.
3. Controllare se le pull request #313 o #324 di `remobjects/pascalscript` sono entrate: in quel caso
   aggiornare `pascalscript.version`, togliere la patch, rieseguire test ed esperimenti 01 e 04.
4. Da provare a mano in un browser (finora `prova.sh` e istantanee): emporio, bottega, area riservata
   (utenti, catalogo, registro, recupero della parola), foto vere di telefono. Posta: provata contro un
   server SMTP vero in locale (aiosmtpd), non contro un relay su Internet; autenticazione e TLS non ci sono.
5. Installazione come servizio di sistema su una macchina di prova (serve root), con nginx e HTTPS.
6. Dati: certificati client verso la base; basi in sola lettura.
7. Codice all'avvio di ogni sessione.
8. Altre piattaforme (ARM64, Windows, macOS).
9. Scegliere quali idee prese da Fano Framework fare (elenco in `ROADMAP.md`, fase 6): restano token monouso, altri depositi per le sessioni.
10. Ripetere la prova di carico, più lunga, sul programma attuale: in quella di due ore la memoria è salita
   lentamente per un'ora e mezza prima di fermarsi.

Da segnalare a chi mantiene il plugin Active Mind (novità del formato dopo il suo supporto ai `.psp`):
`<!--#include file|virtual-->`, oggetti `Application` e `DB`, metodi nuovi di `Request`, `Response`
(ultimo: `Flush`), `Server` (ultimi: `RandomToken`, `TokenHash`, `PublicUrl`, `Route`, `SendMail`, `MailEnabled`, `RateLimit`, `RateRetryAfter`, `RateClear`), `Response.RedirectPermanent`, `Session`, `DB.Query` con il tipo
`TPspQuery`, `DB.LastId`, il file `before.psp` (le sue dichiarazioni valgono in ogni pagina), le funzioni di utilità, le funzioni `Flash`, `SetFlash`, `PasswordHash`, `PasswordCheck`, i metodi `Server.DeleteUpload`, `UploadCount`, `UploadName`, `Request.FileKind`, `FileImageWidth`, `FileImageHeight`, `SaveImage`, `SaveImageCropped`, `Server.ResizeUpload`, `ResizeUploadCropped`, `UploadKind`, `UploadImageWidth`, `UploadImageHeight`, e le pagine usate come viste di un controller (cartelle `_…`, oggetti riempiti dal programma), e le variabili aggiunte dal programma con `pspbean`
(dipendono dal sito: il plugin non può conoscerle dal solo `.psp`). Elenco completo in `MANUALE.md`.
