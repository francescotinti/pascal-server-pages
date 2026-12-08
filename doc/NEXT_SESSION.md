# Prossime attività

Aggiornato il 2026-12-08. Da confermare con l'utente, in ordine:

1. Controllare se le pull request #313 o #324 di `remobjects/pascalscript` sono entrate: in quel caso
   aggiornare `pascalscript.version`, togliere la patch, rieseguire test ed esperimenti 01 e 04.
2. Rimasto dopo il lavoro sulle mancanze dell'emporio: guardare in un browser gli indirizzi nuovi del sito
   (`/giardino/cesoie-da-potatura`, `/categoria/cucina`: verificati solo con `curl`); provare `--mail=smtp://…` contro un
   relay vero (provato solo con un relay finto nei test); posta con autenticazione e TLS, se serve.
   Anche la bottega (`examples/bottega/avvia.sh`) è stata verificata solo con `curl`.
3. Bottega: utenti e ruoli (`/admin/utenti`, `/admin/profilo`) verificati solo con `prova.sh` e istantanee:
   provarli a mano. Foto: provare a mano con foto vere di telefono
   (orientamento, colori) e guardare le miniature quadrate nel negozio. Catalogo (`/admin/prodotti/nuovo`,
   `/admin/categorie`, più foto con ordine): verificato con `prova.sh` e istantanee, da provare a mano.
   Registro (`/admin/registro`) e recupero della parola (`/admin/recupera`): solo `prova.sh`, con la posta
   in una cartella; da provare a mano con un relay vero.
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
