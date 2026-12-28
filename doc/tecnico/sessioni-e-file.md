# Sessioni, moduli, controlli sui valori, file caricati

[English](../en/technical/sessions-and-files.md) · **Italiano**

Fa parte di [`TECNICO.md`](../TECNICO.md).

## Sessioni, moduli, `Application`

**Sessioni**: in memoria, e su file con `--sessions=FILE` (permessi 600; senza l'opzione si perdono al
riavvio). Scadenza 20 minuti dall'ultimo uso (`Session.Timeout` la cambia per quella sessione), create alla
prima scrittura. Cookie `PSPSESSIONID` di 128 bit casuali, `Path=/`, `HttpOnly`, `SameSite=Lax`, e `Secure`
quando un proxy fidato dichiara `https`. Al più 10 000 sessioni (`--max-sessions`) e 64 KB di dati ciascuna.

**Sessioni in un deposito esterno** (`--session-store=db:NOME` oppure `redis://…`; `TPspSessionBackend` in
`pspsession.pas`, `pspsessiondb.pas`, `pspsessionredis.pas`): per più programmi dietro lo stesso indirizzo, o per non perdere le sessioni al riavvio
senza un file. Il deposito in memoria resta davanti: a inizio richiesta la sessione del cookie si rilegge dal
deposito (una `select` per ogni richiesta che porta il cookie), a fine richiesta si riscrive solo se è
cambiata, o se la scadenza scritta sta invecchiando (un quarto della durata, al più un minuto). Da sapere:

- si scrivono solo i valori cambiati e si tolgono solo quelli tolti (una riga per valore nella base, un
  campo di hash in Redis): due programmi che cambiano nello stesso momento valori diversi della stessa
  sessione non si disturbano. Sullo **stesso** valore vince l'ultimo che scrive (dentro un programma no:
  lì vale il blocco di sempre). Ciò che un programma ha cambiato e non ancora scritto resta sopra ciò che
  rilegge;
- il token monouso dei moduli vale una volta anche fra programmi: `Session.CheckOnce` lo «prenota» nel deposito con un'operazione
  sola (un inserimento che riesce una volta; `SET … NX` in Redis), quindi di due programmi che ricevono lo
  stesso invio nello stesso istante ne passa uno. La prenotazione resta un giorno;
- se il deposito non risponde la richiesta fallisce (500): non si risponde «fatto» a ciò che non è scritto;
- il token dei moduli di chi non ha una sessione (cookie `PSPCSRF`) è firmato con un segreto del processo:
  con più programmi un modulo mostrato da uno e inviato a un altro è rifiutato, finché chi lo invia non ha
  una sessione;
- la tabella la crea il server, non le migrazioni del sito: le sessioni sono del server, come
  `psp_migrations`. Colonne: `id` della sessione, `name` (l'impronta del nome del campo), `data` (nome e
  testo in esadecimale), `expires_at` (uguale su tutte le righe della sessione); chiave `(id, name)`. La
  scrittura è una transazione. Le scadute si tolgono al più una volta al minuto;
- `--max-sessions` conta le copie in memoria di quel programma, non le righe della tabella.

**Redis** (`--session-store=redis://[:PAROLA@]HOST[:PORTA][/NUMERO]`, anche Valkey): un hash per sessione
(`psp:session:` più l'identificativo; un campo per valore) con la scadenza tenuta dal server; la scrittura è
una transazione (`MULTI` … `EXEC`). La parola d'ordine può stare
nell'indirizzo (caratteri speciali come `%XX`) o in `PSP_REDIS_PASSWORD`. Il cliente è `pspredis.pas`:
RESP2 su un socket, `GET`, `SET` con `EX` e `NX`, `DEL`, `HGETALL`, `HSET`, `HDEL`, `EXPIRE`, `PING`, `AUTH`, `SELECT`; due secondi di tempo
massimo per operazione; fino a otto connessioni tenute da parte, e una ripresa che non risponde più si
rifà una volta. **Niente TLS** (`rediss://` è rifiutato): Redis va tenuto su una rete fidata. All'avvio il
server prova un `PING`: se Redis non risponde o la parola è sbagliata non parte.

**Moduli e CSRF**: ogni modulo che modifica qualcosa porta un campo nascosto `token` col valore di
`Session.CsrfToken` (`<input type="hidden" name="token" value="<%= Session.CsrfToken %>">`) e la pagina che
lo riceve controlla `Session.CheckCsrf(Request.Form('token'))`. Esempio in `www/saluto.psp`. Con una sessione
il token è un valore casuale tenuto nella sessione; senza sessione è l'HMAC-SHA256 (segreto casuale del
processo), tagliato a 40 cifre, del valore casuale del cookie `PSPCSRF` (`HttpOnly`, `SameSite=Lax`). Il
confronto è a tempo costante. Il segreto non è salvato: dopo un riavvio i token senza sessione non valgono
più.

**`Application`**: valori condivisi da tutto il server, 1 MB in tutto, persi al riavvio. Una pagina che
finisce (o viene fermata) con `Application.Lock` preso lo rilascia.

**Limite ai tentativi** (`Server.RateLimit`, `RateRetryAfter`, `RateClear`; nei controller gli stessi nomi):
un contatore per tutto il server, a finestra fissa, al più 10 000 chiavi.

**Accesso** (`pspauth.pas`, per i siti con oggetti propri): chi è entrato sta nella sessione in due valori,
`psp.auth.id` (la chiave dell'utente) e `psp.auth.version` (la sua versione all'ingresso); l'utente si rilegge dal
sito a ogni richiesta e, se non c'è più, non è attivo o la versione è cambiata, i due valori si svuotano. I
tentativi si contano col limite qui sopra, con le chiavi `psp-auth-address:INDIRIZZO` e `psp-auth-name:NOME`. Un
oggetto `TPspAuth` dichiarato `singleton` ferma l'avvio. Le regole `<protect>` del file del sito le applica il
dispatcher (`Guard`), prima degli intercettori. Valgono anche per i file e le pagine della radice: prima di
servirli `pspserver` chiede al dispatcher un «cancello» (`GateEntry`, con l'indirizzo chiesto e il percorso del
file sul disco) e lo esegue come un controller; se le regole passano (`GatePassed`) serve il file. Su un indirizzo `api="true"` la sessione non dice chi è entrato: lì vale
un token personale (`Authorization: Bearer psp_…`, 69 caratteri). La tabella `psp_tokens` (`id` di sedici cifre,
`user_id`, `user_version`, `name`, `token_hash` SHA-256, `scope`, `created_at`, `expires_at`, `last_used_at` in
secondi dal 1970, `revoked`) è la stessa sui tre motori e nasce dalla migrazione compilata `TPspTokenTableStep`;
il confronto dell'impronta è a tempo costante, anche per un token che non c'è.

**Parole d'ordine** (`psppassword.pas`): PBKDF2-HMAC-SHA1, 600 000 giri, sale di 16 byte, formato
`pbkdf2-sha1$giri$sale$impronta` (lo stesso del ramo `fpc`: le impronte sono intercambiabili); parole oltre
1024 byte non si calcolano. Nelle pagine `PasswordHash`, `PasswordCheck`. Nella stessa unità i token monouso:
`Server.RandomToken` (32 byte casuali dal sistema, 64 cifre esadecimali) e `Server.TokenHash` (SHA-256 in
esadecimale, per conservarli; non per le parole d'ordine: è veloce).

## Controlli sui valori (la libreria `validator`)

I controlli su ciò che una persona scrive stanno in una libreria a sé, `validator`
(https://github.com/francescotinti/validator, sul modello delle `routines` di Apache Commons Validator; il suo
README dice tutto): cifre di controllo, codici (EAN, ISBN, ISSN, ISIN, IBAN, carte di pagamento), indirizzi IP,
domini, posta, URL, numeri (interi, decimali, percentuali, importi, coi separatori dichiarati da chi chiama),
date e ore (con un modello: `d/M/yyyy`), testi con una forma (espressione regolare con un tetto di passi),
codice fiscale, partita IVA, CAP, partita IVA dei paesi dell'Unione, telefono in forma internazionale. I
validatori di numeri e date **convertono**: il valore è sempre nella forma che legge un programma (`1234.50`,
`2026-12-25`, `+390612345678`). Ogni validatore è un oggetto (`TValidator`) che dà un **motivo** stabile (`format`,
`checkdigit`, `tld`…) e, quando il testo è giusto, il valore in forma canonica. Dice che un valore è scritto
bene, non che esiste: nessun controllo apre una connessione.

Nel motore lo strato sopra la libreria è `pspvalid.pas`: i validatori **per nome** (`PspValidatorNamed`,
`PspAddValidator` per quelli del sito), i **formati del sito** (`PspSetFormats`: stile dei numeri, modelli di
data e ora, simboli e decimali degli importi; i sette validatori `integer`, `decimal`, `percent`, `currency`,
`date`, `time`, `datetime` li seguono) e il **testo italiano di ogni rifiuto** (`PspFaultText`: cerca
`validatore.motivo`, poi il solo motivo; `PspSetFaultText` li sostituisce; i segni `{field}`, `{min}`, `{max}`,
`{pattern}` si riempiono in una passata sola, così un'etichetta che contiene un segno non viene riletta).
Formati, validatori aggiunti e testi si decidono **prima di avviare il server** e poi si leggono soltanto:
non c'è un lucchetto. Li usano `TPspForm` (`Check`, `CheckAs`, i messaggi predefiniti delle regole di
sempre, `ErrorCode`, `Clean`: `doc/OGGETTI.md`, «I validatori nei moduli») e le pagine (`IsValid`,
`ValueFault`, `ValueMessage`, `CleanValue`, `IsUrl`, `IsIban`: `tests/pagine/controlli.psp`).

Le regole dei campi si dichiarano una volta (`psprules.pas`, `TPspRuleSet`): nel metodo `Rules` di una classe
`TPspBean` oppure nel file del sito (`<rules class>`, `<rules name>`, coi `<field>`; `<formats>` e `<message>`
per formati e testi). `TPspForm.Validate(Oggetto)` costruisce l'elenco a ogni chiamata (le regole della
classe, poi quelle del file che ne prendono il posto campo per campo, allo stesso punto dell'ordine), prende
dalla richiesta solo i campi nominati, controlla e copia. Le regole del file stanno in un registro scritto
all'avvio e poi solo letto; `<formats>` si legge prima di tutto il resto del file, perché le regole coi limiti
nascono coi formati di quel momento.

Il modulo ricorda le regole che ha visto (anche quelle chiamate una per una dal controller) e con quelle
scrive il blocco di un campo nelle viste (`Input`, `InputAs`, `TextArea`, `Select`, `Checkbox`, `Hidden`,
`ErrorBox`: `doc/OGGETTI.md`, «Il blocco del campo nelle viste»): HTML già reso innocuo, classi CSS in inglese
(`field`, `field-error`…), `required` e `maxlength` presi dalle regole. `Prepare(Oggetto)` e `PrepareAs(nome)`
fanno conoscere le regole senza controllare, per il modulo non ancora inviato.

`PspIsEmail` (`psputil.pas`) è `IsEmail` nelle pagine, la regola
`Email` di `TPspForm`, il destinatario di `Server.SendMail`, `--mail-from` e i destinatari dell'appender
`SMTP`. Il dominio dopo la `@` deve finire con un dominio di primo livello dell'elenco IANA che la libreria
porta con sé (con la sua data: `TldListVersion`): un errore di battitura (`gmail.cmo`) è rifiutato, e lo sono
anche i nomi riservati alle prove (`.test`, `.example`, `.invalid`). Negli script e negli esempi si usa
`example.com`. L'elenco invecchia: lo si rifà con `tools/tlds.py` della libreria.

Il resto (regole dichiarate nella classe o nel file del sito, il blocco del campo nelle viste) è nel piano di
`NEXT_SESSION.md`.

## File caricati e immagini

Un modulo `multipart/form-data` è letto dal corpo già in memoria (il tetto è `--max-request`): niente file
temporanei, i file restano in memoria fino alla fine della richiesta. `Response.SendFile` legge il file
intero prima di mandarlo.

- Campi e file arrivano **nell'ordine d'invio**; una parte con un nome di file è un file anche se è vuota;
  senza nome di file è un campo.
- Il corpo deve cominciare col confine dichiarato (`boundary=`) e avere la riga di chiusura: altrimenti 400.
- I file si salvano con `Request.SaveFile(i, nome)` nella cartella di `--uploads`, fuori dalla radice. Nomi
  ristretti a lettere, cifre, `.`, `-`, `_` (mai `.psp`/`.inc`, mai punto iniziale), al più 100 caratteri.
  Il salvataggio crea il file con `O_CREAT|O_EXCL|O_NOFOLLOW` e permessi 640: un nome che c'è già, anche
  come collegamento, dà «falso».
- Il nome dato dal client (`FileName`) è testo dell'utente: si scrive con `HTMLEncode` e non si usa come nome
  di file — per quello c'è `SafeFileName`.
- `Response.SendFile(nome)` rimanda un file caricato: immagini, PDF, testo, audio e video vengono mostrati
  (`Content-Disposition: inline`), ogni altro tipo — HTML e SVG compresi — esce come scaricamento. Il tipo è
  scelto dall'estensione del nome.
- Le pagine non leggono il contenuto dei file. `Server.UploadCount` e `UploadName` elencano la cartella in
  ordine di byte (maiuscole prima), al più 10 000 nomi; `Server.DeleteUpload` cancella.

**Immagini** (`pspimageinfo.pas`, `pspgd.pas`, `pspimage.pas`): tipo dalla firma (`Request.FileKind`), misure
dall'intestazione (`FileImageWidth`, `FileImageHeight`), riduzione e riscrittura (`Request.SaveImage`,
`SaveImageCropped` col ritaglio al centro), e lo stesso su un file già salvato (`Server.ResizeUpload`,
`ResizeUploadCropped`, `UploadKind`, `UploadImageWidth`, `UploadImageHeight`); nei controller gli stessi nomi
senza prefisso. Legge JPEG, PNG, GIF (primo fotogramma) e WebP fermo; scrive JPEG (qualità 85) o PNG.
L'immagine viene sempre decodificata e riscritta: i metadati non passano, l'orientamento EXIF è applicato,
non si ingrandisce mai.

- Blaise non ha codificatori JPEG o PNG: li dà **libgd**, che legge dalla memoria. Un JPEG grande lo
  decodifica **TurboJPEG** già ridotto (a metà, un quarto, un ottavo): libgd lo aprirebbe intero, 4 byte per
  punto.
- Il programma chiede `libgd.so.3` e `libturbojpeg.so.0` (pacchetti `gd` e `turbojpeg` su Fedora,
  `libgd3` e `libturbojpeg` su Debian e Ubuntu): senza, non parte.
- Perché TurboJPEG e non libjpeg, che libgd porta già con sé: libjpeg su un file rotto chiama una
  funzione che deve uscire con `longjmp` (da Blaise il programma cadrebbe) e la sua struttura
  cambia da una versione all'altra; TurboJPEG dà un codice d'errore.
- Tetti: 50 milioni di punti per un JPEG (in memoria ne entrano al più 8 milioni), 8 milioni per un JPEG
  progressivo e per gli altri formati. Oltre: «falso».
- Un JPEG in quadricromia (CMYK) passa solo se intero sta negli 8 milioni di punti: TurboJPEG non lo
  converte e lo apre libgd.
- Un JPEG troncato, che libgd aprirebbe col fondo grigio, è rifiutato; un WebP animato anche.
- La trasparenza di libgd ha 7 bit: un PNG semitrasparente perde un bit di precisione.
- Misure: foto da 50 milioni di punti 0,7 secondi; con quattro insieme il server arriva a 179 MB. La memoria
  sale finché ogni thread del server ha fatto la sua prima riduzione, poi resta ferma (29 MB da 500 a 4 000
  richieste con una foto piccola).
