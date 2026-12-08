# Prossime attività

Aggiornato il 2026-12-09. Da confermare con l'utente, in ordine:

1. **Prossimo passo, deciso dall'utente il 2026-12-09**: prendere il compilatore Blaise
   (https://github.com/graemeg/blaise) e sfruttare ciò che esiste già in
   https://github.com/graemeg/blaise-microservice-demo (server HTTP su fibre, 6000 richieste insieme). Da
   chiarire all'inizio che cosa si porta: Blaise è un altro dialetto (un solo modo, stringhe UTF-8 da 0,
   ARC su tutte le classi, niente GUID nelle interfacce) e non ha fcl-web, SQLdb né Pascal Script, che oggi
   sono le fondamenta del motore. Letti solo i due README: nulla è stato ancora compilato con Blaise.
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
