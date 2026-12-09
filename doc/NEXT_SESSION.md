# Prossime attività

Aggiornato il 2026-12-09. Da confermare con l'utente, in ordine:

1. **Versione per Blaise** (`blaise/`; stato, mancanze e difetti noti in `blaise/README.md`). L'emporio
   gira senza modifiche (pagine, dati su SQLite, `global.psp`, indirizzi con parametri, posta su
   cartella, funzioni di utilità), e ci sono i file caricati con la riduzione delle immagini (libgd).
   Prossimi passi, in ordine:
   - **tappa 3b** (piano a sé; deciso dall'utente: l'obiettivo è la bottega intera): il resto
     dell'area riservata in `blaise/examples/bottega` — prodotti con le foto caricate
     (`AdminProdottiController`: `GetTickCount64` → `InstantNow().ToUnixMillis()`,
     `InterlockedExchange` → `TPspLock`), categorie, utenti e ruoli, registro, recupero della
     parola (`RecuperoDao`), sitemap e robots. Si parte da `blaise/tools/traduci.py`; i DAO sono
     già interi. Alla fine `PARTI=` sparisce da `blaise/prova.sh` (la `prova.sh` della bottega
     intera contro Blaise), il confronto non salta più `sitemap.xml`, e in `siteconfig.pas` si
     tolgono i quattro indirizzi provvisori verso `TNonTrovataController`;
   - PostgreSQL e MySQL, `--config`, sessioni su file, posta verso un relay SMTP.
   **Alla fine** (deciso dall'utente): segnalare a chi mantiene Blaise i difetti della libreria elencati
   in `blaise/README.md` (`Format` che ignora la precisione degli interi, caduta nei tempi massimi, funzioni del compilatore che non rilasciano il testo,
   memoria per fibra creata, attese fra fibre, `THttpFiberServer`, `@Testo[i]` su un parametro,
   `case` su una funzione, `ListDirectory`), con i programmi di riproduzione di
   `~/.cache/psp/perdita`; quando i tempi massimi saranno corretti, rimetterli in `psphttp`
   (`PspDefaultReadTimeoutMs`). Fino ad allora il server Blaise non chiude le connessioni ferme: davanti
   va **sempre** un proxy con i suoi tempi massimi (nginx), anche in prova su una macchina esposta.
   **Da decidere**: nella CI del 2026-12-09 la verifica «300 messaggi insieme, nessuno perso» di
   `blaise/prova.sh` è fallita una volta (passata rilanciando; prima volta in dodici esecuzioni).
   Con 30 scritture SQLite insieme su una macchina lenta una può aspettare più dei 2 secondi di
   `PspDbBusyTimeoutMs` (uguale nelle due versioni) e la pagina risponde 500: o si allunga
   l'attesa, o la prova usa meno scritture insieme. Non dipende dalla bottega.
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
