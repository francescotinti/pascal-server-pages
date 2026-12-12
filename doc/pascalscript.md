# Pascal Server Pages — riferimento tecnico

Stato attuale del progetto: da aprire quando serve un dettaglio, non a ogni sessione. Che cosa è successo e
perché è in `HISTORY.md`; le fonti in `FONTI.md`; il piano in `ROADMAP.md`; la guida per chi scrive pagine in `MANUALE.md`.

Pagine web dinamiche: HTML con blocchi di Pascal (`<% … %>`) eseguiti sul server da un programma Free Pascal
tramite l'interprete Pascal Script, come le vecchie ASP. Repository pubblico:
https://github.com/francescotinti/pascal-server-pages. Progetto distinto dal plugin Active Mind Object Pascal
per IntelliJ, che supporta già i file `.psp` (sviluppato nel suo repository): quando il formato delle pagine
cambia va segnalato a chi lo mantiene (elenco delle novità da segnalare in `NEXT_SESSION.md`).

## Che cosa c'è e come si comporta

**Opzioni di `pspd` e `pspfcgi`**: `--config=FILE` (file `.ini`, sezione `[psp]`, stesse voci senza `--`; la
riga di comando prevale; esempio in `deploy/psp.ini`), `--sessions=FILE` (sessioni salvate ogni 30 secondi
e all'arresto, ricaricate all'avvio; l'ultimo uso è in secondi Unix veri, UTC), `--root`, `--port`, `--dev` (mostra
al client il dettaglio degli errori; senza, 500 generico e dettaglio solo su stderr), `--no-cache`, `--quiet`,
`--time-limit=MS` (default 5000), `--memory-limit=MB` (default 64), `--max-request=KB` (default 1024),
`--max-fields=N` (default 1000), `--uploads=CARTELLA`, `--views=CARTELLA` (viste dei controller, fuori dalla radice), `--db=NOME=FILE` (ripetibile), `--max-sessions=N` (default 10 000), `--trust-proxy` (cookie `Secure` quando
il proxy dichiara `X-Forwarded-Proto: https`), `--log=FILE` (una riga per richiesta),
`--mail=smtp://HOST[:PORTA]` oppure `--mail=dir:CARTELLA` e `--mail-from=INDIRIZZO` (posta di `Server.SendMail`). `--public-url=https://HOST[:PORTA]` (solo schema, host
e porta: rifiutato all'avvio se c'è altro) è ciò che restituisce `Server.PublicUrl`; il motore non ricava mai
l'indirizzo del sito dalla richiesta.

**Cosa c'è**

- `src/psptranslate.pas` — traduce la pagina in un solo script e tiene la mappa riga/colonna script → pagina.
- `src/pspengine.pas` — compila, tiene il bytecode in cache (ricompila se cambiano data di modifica al
  nanosecondo o dimensione), esegue con un contesto per richiesta; oggetti `Request`, `Response`, `Server`,
  `Session`; sessioni in memoria; limiti. Non dipende da fcl-web.
- `src/pspdb.pas` — accesso ai dati tramite SQLdb (SQLite, PostgreSQL, MySQL/MariaDB): registro delle basi,
  connessioni riusate, sessione per richiesta.
- `src/pspmemlimit.pas` — tetto di memoria per thread, avvolgendo il gestore di memoria di FPC.
- `src/psppaths.pas` — dal percorso della richiesta al file: pagina, file statico o niente.
- `src/pspweb.pas` — gestione della richiesta sopra fcl-web (pagine, statici, errori, registro), comune a
  tutti i tipi di server.
- `src/pspserve.pas` — comune ai due server: opzioni e file di configurazione, sessioni su file, arresto
  ordinato su SIGTERM/SIGINT.
- `src/pspd.pas` — server HTTP su 127.0.0.1, un thread per connessione. È anche la forma consigliata in
  produzione, dietro un proxy.
- `src/pspfcgi.pas` — lo stesso via FastCGI (127.0.0.1, porta 9000). Una richiesta alla volta.
- `src/pspbean.pas`, `pspdmain.pas`, `pspfcgimain.pas` — oggetti Pascal del sito nelle pagine, controller,
  intercettori e corpo dei due server come procedure: vedi `OGGETTI.md`.
- `src/pspmultipart.pas` — le parti di un modulo con file, rilette dal corpo (ordine, file vuoti, completezza).
- `src/pspimage.pas` — immagini caricate: tipo dalla firma (`Request.FileKind`), misure dall'intestazione
  (`FileImageWidth`, `FileImageHeight`), riduzione e riscrittura (`Request.SaveImage`, `SaveImageCropped`
  col ritaglio al centro), e lo stesso su un file già salvato (`Server.ResizeUpload`,
  `ResizeUploadCropped`, `UploadKind`, `UploadImageWidth`, `UploadImageHeight`); nei controller gli stessi
  nomi senza prefisso. Legge JPEG, PNG, GIF, WebP; scrive JPEG (qualità 85) o PNG; applica
  l'orientamento EXIF e non copia i metadati. WebP: decodificatori di FPC 3.3.1 copiati in `src/fpc-webp/`
  (LGPL con eccezione di collegamento; `LEGGIMI.md` lì dice origine e come aggiornarli).
- Difetto di fcl-image aggirato: `TFPReaderJPEG` (FPC 3.2) ignora `Scale` e `MinWidth`/`MinHeight`, quindi
  decodifica sempre l'immagine intera (una foto da 24 milioni di punti: 96 MB), e nella 3.2.3 gira
  l'immagine secondo l'EXIF senza dirlo. `pspimage` usa direttamente `pasjpeg`, che riduce in decodifica
  a 1/2, 1/4, 1/8: la stessa foto si riduce a 1200 punti in 60 ms con 11 MB.
- `src/pspratelimit.pas` — limite ai tentativi per chiave (`Server.RateLimit`, `RateRetryAfter`,
  `RateClear`; nei controller gli stessi nomi), un contatore per tutto il server.
- `REMOTE_ADDR`: l'indirizzo della connessione; con `--trust-proxy` l'ultimo di `X-Forwarded-For`.
- `src/psppassword.pas` — impronte delle parole d'ordine: PBKDF2-HMAC-SHA1, 600000 giri, sale di 16 byte,
  formato `pbkdf2-sha1$giri$sale$impronta`; confronto a tempo costante. Nelle pagine `PasswordHash`,
  `PasswordCheck`. Nella stessa unità i token monouso: `Server.RandomToken` (32 byte da `/dev/urandom`, 64
  cifre esadecimali) e `Server.TokenHash` (SHA-256 in esadecimale, per conservarli; non per le parole d'ordine: è veloce). FPC
  3.2.2 non ha SHA-256: `PspSha256Hex` è scritta lì, provata sui vettori di FIPS 180-4.
- `src/pspform.pas`, `psptable.pas`, `pspdao.pas`, `pspjson.pas` — per i siti con controller: modulo con
  validazione, tabella ordinabile a pagine, base dei DAO, JSON (sopra `fpjson` di FPC). Vedi `OGGETTI.md`.
- `deploy/` — `psp.ini`, `psp.service` (systemd), `nginx.conf`.
- `tests/psptests.pas` — 86 test fpcunit; `www/` — esempi (`index.psp`, `saluto.psp` con form e sessione,
  `contatore.psp` con inclusioni e `Application`, `prove/` con errori e pagine-bomba volute).
- `doc/MANUALE.md` — guida per chi scrive pagine.

**Formato delle pagine (deciso: come ASP)**

- `<% istruzioni %>` — istruzioni nude; le variabili valgono per tutta la pagina.
- `<%= espressione %>` — scrive il valore **così com'è, senza codifica**, come in ASP (decisione
  dell'utente, 2026-12-07). Accetta stringhe, numeri, booleani.
- `<%! dichiarazioni %>` — `var`, `type`, `const`, funzioni e procedure: finiscono prima del `begin`.
- `<!--#include file="x.inc"-->` (relativo al file che include) e `<!--#include virtual="/x.inc"-->`
  (relativo alla radice): il file è tradotto al posto della direttiva. Fino a 16 livelli, cicli rifiutati,
  solo file sotto la radice, al più 1 MB ciascuno. Gli errori nominano il file incluso; se un file incluso
  cambia, la pagina si ricompila. Una direttiva scritta male è un errore di traduzione, non testo.
- Regole da sapere scrivendo una pagina:
  - **tutto ciò che viene dalla richiesta va scritto con `<%= Server.HTMLEncode(x) %>`**: non c'è codifica
    automatica (vale anche per ciò che si rilegge dalla base di dati);
  - ogni istruzione di un blocco finisce con `;` (il traduttore non lo aggiunge);
  - un `if`/`for` che attraversa dell'HTML vuole `begin … end`:
    `<% if x then begin %>…<% end else begin %>…<% end; %>`;
  - il primo `%>` chiude il blocco, anche dentro una stringa;
  - in Pascal Script `/` fra due interi fa la divisione intera (`5 / 2` = 2): serve almeno un operando reale.

**Oggetti disponibili nelle pagine** (ASP usa `("x")`, qui `('x')` per i metodi e `['x']` per le proprietà)

| Oggetto | Membri |
|---|---|
| `Request` | `QueryString('n')`, `Form('n')`, `QueryCount('n')`, `QueryItem('n', i)`, `FormCount('n')`, `FormItem('n', i)` (valori ripetuti, da 1), `FileCount`, `FileField(i)`, `FileName(i)`, `FileType(i)`, `FileSize(i)`, `SafeFileName(i)`, `SaveFile(i, nome)` (file caricati, da 1), `Cookies('n')`, `ServerVariables('n')` (`REQUEST_METHOD`, `QUERY_STRING`, `URL`, `PATH_INFO`, `REMOTE_ADDR`, `HTTP_*`), `Request['n']` (query string, poi form) |
| `Response` | `Write(x)`, `Redirect(url)` (termina la pagina), `Finish` (termina inviando l'output: il `Response.End` di ASP), `AddHeader(n, v)`, `Clear`, `Status` (es. `'404 Not Found'`), `ContentType`, `Cookies['n'] := v`, `SetCookie(n, v, giorni, httpOnly)`, `SendFile(nome)` (un file caricato; termina la pagina), `Flush` (manda subito ciò che è scritto), `Expires := minuti` (0 = `no-store`) |
| `Server` | `HTMLEncode(s)`, `URLEncode(s)`, `URLDecode(s)`, `UploadExists(nome)` |
| `Session` | `Session['n']` in lettura e scrittura (stringhe, interi, reali, booleani), `Abandon`, `SessionID`, `CsrfToken`, `CheckCsrf(v)`, `Regenerate`, `Timeout` (minuti, da 1 a 1440) |
| `DB` | `Prepare('base', sql)`, `Param('n', v)`, `ParamNull('n')`, `Execute`, `EOF`, `Next`, `Field('c')`, `FieldInt('c')`, `FieldFloat('c')`, `FieldIsNull('c')`, `FieldCount`, `FieldName(i)`, `BeginTransaction('base')`, `Commit('base')`, `Rollback('base')` |
| `Application` | `Application['n']` in lettura e scrittura (stringhe, interi, reali, booleani; 1 MB in tutto, persi al riavvio), `Lock`, `Unlock` |

In più `Write(x)`, forma breve di `Response.Write(x)`, e le funzioni `Now`, `Date`, `FormatDateTime(f, d)`,
`ParseDateTime(f, s)`, `FormatFloat(f, x)`, `Utf8Length(s)`, `Utf8Copy(s, da, quanti)`. Guida completa in
`MANUALE.md`. `Response.End` si chiama `Response.Finish`: `end` è
parola riservata in Pascal.

**Form e CSRF**: ogni form che modifica qualcosa porta `<input type="hidden" name="token"
value="<%= Session.CsrfToken %>">` e la pagina che lo riceve controlla
`Session.CheckCsrf(Request.Form('token'))`. Esempio in `www/saluto.psp`.

**File statici**: serviti solo se l'estensione è nell'elenco di `psppaths.pas` (css, js, json, html, txt,
xml, csv, immagini, font, pdf, audio e video comuni). Tutto il resto è 404: file che iniziano con `.`,
estensioni sconosciute (`.inc`, `.pas`, basi di dati), cartelle senza `index.psp`. Un `.psp` non viene mai
restituito come sorgente.

**Sessioni**: in memoria, e su file con `--sessions=FILE` (scrittura atomica, permessi 0600; senza l'opzione
si perdono al riavvio). Scadenza 20 minuti dall'ultimo uso, create alla prima scrittura. Cookie `PSPSESSIONID` di 128 bit da `/dev/urandom`, `HttpOnly`, `SameSite=Lax`. Un identificativo
presentato dal client ma sconosciuto al server non viene mai adottato. Al più 10 000 sessioni e 64 KB di
dati ciascuna; al tetto le sessioni vive restano e la richiesta in più riceve un errore.

**Upload**: difetti di fcl-web aggirati (`src/pspmultipart.pas`, `FillFromMultipart` in `pspweb.pas`): consegna le
parti di un `multipart/form-data` dall'ultima alla prima, scarta i file di zero byte o di un solo a capo, prende
come confine tutto ciò che segue il primo `=` e, se manca la riga di chiusura, non legge nulla senza dirlo. Il
corpo si rilegge da `ARequest.Content`: campi e file nell'ordine d'invio, i file vuoti sono file (in memoria: non
hanno un file temporaneo), un corpo non intero riceve 400. L'elenco di `Server.UploadName` è in ordine di byte
(maiuscole prima), non secondo la lingua del sistema.
I file di un form `multipart/form-data` si salvano con `Request.SaveFile(i, nome)` nella
cartella data con `--uploads=CARTELLA`, che deve stare fuori dalla radice. Nomi ristretti a lettere, cifre,
`.`, `-`, `_` (mai `.psp`/`.inc`, mai punto iniziale); nessuna sovrascrittura. Il nome dato dal client
(`FileName`) è testo dell'utente: si scrive con `HTMLEncode` e non si usa come nome di file — per quello c'è
`SafeFileName`. Per rimandare un file al browser: `Response.SendFile(nome)` (e `Server.UploadExists(nome)`);
immagini, PDF, testo, audio e video vengono mostrati, ogni altro tipo — HTML e SVG compresi — esce come
scaricamento. Le pagine non possono leggere il contenuto dei file né elencarli: i nomi vanno tenuti nella
base di dati. Tetto di dimensione: `--max-request`.

**Dati**: basi definite all'avvio: SQLite con `--db=NOME=FILE` (file fuori dalla radice; creato se manca),
PostgreSQL con `--db=NOME=postgres://utente:parola@host:porta/base`, MySQL/MariaDB con `mysql://…` (parola
d'ordine: mai sulla riga di comando in servizio — la vede `ps`, il server avvisa — ma nel file di
configurazione a 600 o in `PSP_DB_<NOME>_PASSWORD`; librerie client caricate al primo uso; connessioni riusate fra
le pagine; query lente interrotte al limite di tempo della pagina, su MySQL di Oracle solo le `select`;
su SQLite con `sqlite3_progress_handler`, scadenza contata dal primo uso della base nella pagina).
Difetto aggirato: SQLite, interrotta mentre scrive, annulla da sé la transazione e SQLdb, che la crede
aperta, fallisce al `Rollback` («no transaction is active») fin dentro il distruttore: `MarkFailed` riapre
una transazione vuota.
Difetto aggirato: `ExecuteDirect` di SQLdb apre una transazione, e dentro una transazione SQLite ignora
`PRAGMA foreign_keys = ON` senza errore: le chiavi esterne si accendono con `sqlite3_exec` dopo aver chiuso
la transazione. `Commit` e `Rollback` chiudono le istruzioni **prima** di togliere alla transazione il
segno «della pagina»: al contrario, la chiusura di una select aperta confermava ciò che si voleva annullare.
In coda all'indirizzo: `?socket=/percorso` (socket Unix), `?tls=require`, `?tls=verify&ca=/file`. Senza
`tls=` `libmariadb` non cifra. `PSP_LIBMYSQL` sceglie la libreria MySQL (provate `libmariadb` 3.4 e
`libmysqlclient` 8.0, 8.4, 9.7).
La pagina usa il nome: `DB.Prepare('nome', 'select … where x = :x')`, `DB.Param('x', v)`, poi `DB.Execute`
oppure il ciclo `while not DB.EOF do … DB.Next`. Un'istruzione con un apice è rifiutata: i valori passano
solo come parametri. Senza `BeginTransaction` ogni `Execute` è confermata subito; una transazione non
chiusa viene annullata a fine pagina. Un'istruzione alla volta per pagina (una nuova `Prepare` chiude la
precedente).

**Avvio del sito**: se nella radice c'è `global.psp`, il server la esegue una volta prima di accettare
richieste (riempire `Application`, creare tabelle). Non è raggiungibile dall'esterno. Se fallisce, il server
non parte.

**Indirizzi con parametri**: `Server.Route('/prodotto/{id}', '/prodotto.psp')`, solo durante `global.psp`
(`TPspEngine.RenderStartup` apre l'elenco, poi resta fisso: si legge senza lock). Si consultano solo quando
`PspResolve` non trova un file; il primo modello definito vince; i parametri, decodificati da `%XX`
(fcl-web consegna `PathInfo` non decodificato), entrano fra quelli della query sostituendo gli omonimi. Un
valore con caratteri di controllo o codifica sbagliata non corrisponde (404). Al più 200 indirizzi.

**Controller** (`pspbean`: `TPspController`, `PspBeans.AddController(modello, classe)`): indirizzi fissi
registrati dal programma, aggiunti alle rotte alla nascita del motore e conservati da `RenderStartup`
(vengono prima delle `Server.Route`; `/` ammesso solo per loro). `TPspEngine.RenderController` esegue
`Handle` dentro `RunPage`, nel contesto della richiesta e prima dello script; gli oggetti del sito si
creano alla prima richiesta (`ContextBean`) e sono gli stessi per controller e vista. `Handle` smista su
`Get`/`Post` (405 per gli altri metodi; `Post` solo con il token dei moduli, 403 altrimenti). La vista
scelta con `View` si carica con `LoadCompiled` (stessa cache delle pagine): `View('nome')` è
`ViewRoot/nome.psp` (`--views`; inclusioni e `before.psp` relativi a `ViewRoot`, passata come radice a
`LoadCompiled`), `View('/x.psp')` è un `.psp` sotto la radice del sito;
senza vista, o dopo `Redirect`, il corpo è ciò che il controller ha scritto. Errori del controller:
`EPspError` con il nome della classe al posto del file. Un pezzo di percorso che comincia con `_` non è
servibile (`psppaths.HasDotSegment`), come quelli che cominciano con un punto. Dettagli in `OGGETTI.md`.

**Codice comune**: `before.psp` della radice è tradotta in testa a ogni pagina del sito (parametro `Prelude`
di `PspTranslatePage`: le posizioni della pagina negli errori non cambiano), tranne `global.psp` e se
stessa; vale anche per `404.psp` e `500.psp`. Entra fra i file da cui la pagina dipende; una pagina
compilata senza viene ricompilata quando il file compare. Non è raggiungibile dall'esterno.

**Posta** (`src/pspmail.pas`): `Server.SendMail` consegna a un relay SMTP senza autenticazione né TLS
(quello della macchina: nessuna parola d'ordine da custodire) o scrive un file `.eml` per messaggio in una
cartella. Un destinatario, solo testo, corpo in base64, oggetto codificato (RFC 2047); attese di rete al più
5 secondi ciascuna, dentro la richiesta (nessuna coda propria: i ritentativi sono del relay). Al più 5
messaggi per pagina; nessun limite per visitatore.

**Più istruzioni SQL**: `DB.Query` dà un'istruzione in più (`TPspDbStatement`, al più 32 aperte per pagina,
riusate dopo `Close`) sulla stessa connessione e transazione di `DB.Prepare`. Fuori da una transazione
esplicita, una scrittura con altre select aperte è confermata con `CommitRetaining` (un `Commit` chiuderebbe
le loro righe) e la transazione di lettura si chiude quando si chiude l'ultima. Provato su SQLite,
PostgreSQL, MariaDB e MySQL. `DB.LastId`: `last_insert_rowid()`, `lastval()`, `last_insert_id()`. Su PostgreSQL un parametro seguito da `::tipo`
(`:n::integer`) non è riconosciuto da SQLdb («l'istruzione non ha un parametro :n»): si scrive
`cast(:n as integer)`. La versione Blaise ha PostgreSQL, MySQL e MariaDB con le stesse regole (`blaise/README.md`); con MySQL usa solo `libmariadb` e le istruzioni preparate.

**Pagine d'errore del sito**: `404.psp` e `500.psp` nella radice, se ci sono, sostituiscono le risposte
generiche (con `--dev` il dettaglio dell'errore ha la precedenza). Ricevono la richiesta originale:
`Request.ServerVariables('PATH_INFO')` è il percorso chiesto.

**Arresto**: SIGTERM o SIGINT → 503 alle nuove richieste, 10 secondi a quelle in corso per finire, sessioni
salvate, uscita con 0. Porta occupata o guasto del ciclo del server → uscita con 1.

**In produzione**: `pspd` come servizio systemd dietro nginx con proxy HTTP (`deploy/`). `pspfcgi` funziona
ma serve una richiesta alla volta, e più processi non condividono sessioni né `Application`.

**Limiti per esecuzione**: tempo (controllato dall'interprete a ogni istruzione, non aggirabile con
`try/except`), memoria (un'allocazione oltre il tetto fallisce), output (16 MB). Superarne uno dà un errore
«di limite» con riga e colonna e un 500.

**Misure** (`ab -c 8`, pagine piccole): `index.psp` circa 14 000 richieste/s con cache; una `select` su
PostgreSQL o MariaDB circa 10 000; 20 000 sessioni occupano 16 MB. Due ore di carico continuo (118 milioni
di richieste): memoria ferma a 33 MB. Le altre misure sono in `HISTORY.md`.

**Verificato dai test e dal vivo**: errori con file, riga e colonna della pagina; UTF-8 intatto; 8 thread in
parallelo senza errori; `DeleteFile`, `Halt`, `TFileStream` inesistenti per lo script; intestazioni e cookie
con ritorni a capo rifiutati; uscite dalla radice (`..`, `%2e%2e`, `%2f`, `%00`, `//`, collegamenti simbolici
verso l'esterno) → 404.

## Interprete e librerie: limiti e difetti aggirati

**Pascal Script**: clone di `remobjects/pascalscript` in `~/.cache/psp/pascalscript`, fissato al commit di
`pascalscript.version` (`20c4c18`, 2026-10-28) con `patches/0001-fpc-3.2-x86_64-build.patch`: senza, quel
commit non compila con FPC 3.2 a 64 bit. Le stesse correzioni sono nelle pull request #313 e #324, aperte a
monte: quando una entra la patch non serve più (#324 provata: corregge anche `Extended` e i gestori di
eventi). La copia inclusa in Lazarus (`/usr/lib64/lazarus/components/PascalScript/Source`) compila senza patch
ed è il secondo riferimento: se un test fallisce su una sola delle due, il difetto è dell'interprete.

Limiti su x86-64, tutti verificati:
- le funzioni d'appoggio di una proprietà (`RegisterPropertyHelper`) vanno registrate subito dopo la `Add2`
  della loro classe, altrimenti il bytecode non si carica («Cannot Import …»);
- nelle funzioni dell'ospite i reali sono `Double`: con `Extended` arriva `NaN`;
- una funzione dell'ospite non deve avere il nome di una predefinita (`IntToStr`, `FloatToStr`, `Copy`,
  `Pos`, `Trim`, `StrToInt`, … una trentina, nessuna tocca file, processi o rete): non la sostituisce in modo
  affidabile;
- `PadL`, `PadR`, `PadZ` predefinite danno risultati sbagliati;
- **`StrToInt` predefinita non dà mai errore**: di un testo che non è un numero (`'abc'`, `''`, `' 42 '`) vale −1,
  e un numero oltre i 32 bit esce troncato (`'99999999999'` → 1215752191). L'interprete usa una sua funzione
  (`uPSUtils`), non quella di Free Pascal. Per controllare un campo: `IsDigits` prima, oppure `StrToIntDef` con
  un valore che non può essere giusto. `StrToFloat` invece dà errore. (La versione Blaise dà errore.)
- `ScanDateTime` di Free Pascal con anno, mese o giorno a zero non dà errore e restituisce la sola ora (il 30
  dicembre 1899): `ParseDateTime` e `IsDate` lo rifiutano da sé (`ScriptParseDateTime`) quando il formato chiede anno, mese e
  giorno; con un formato parziale (`yyyy-mm`) la data non si conta e il mese non è controllato. Ciò che segue la fine
  del formato resta ignorato;
- le procedure dello script non possono fare da gestori di eventi dell'ospite (chiamarle dall'ospite sì);
- gli interi oltre i 32 bit vengono troncati; `/` fra due interi è la divisione intera;
- (solo versione per Free Pascal: sul server per Blaise le classi nelle pagine ci sono, vedi
  `blaise/README.md`, «Classi nelle pagine») in uno script non si dichiarano classi né interfacce (errore di compilazione) e non c'è nessuna classe
  dell'ospite istanziabile (`TStringList` è «Unknown type»): le pagine usano record, array e funzioni,
  più gli oggetti registrati dal programma (`pspbean`, vedi `OGGETTI.md`);
- `RegisterPropertyHelperName` in scrittura passa il valore per valore nel clone di RemObjects e per
  riferimento nella copia di Lazarus: non usarla. Le proprietà `published` l'interprete le legge e scrive
  da sé (`GetPropInfo`), tranne `Variant` (nessuna delle due copie) e `Int64` (copia di Lazarus): `pspbean`
  le rifiuta alla registrazione;
- Free Pascal 3.2 dà i parametri dei metodi solo per le interfacce `{$M+}`, non per le classi: per questo
  `pspbean` chiede un'interfaccia.

**fcl-web 3.2.3**, difetti aggirati (il motivo è anche nel codice, in `pspd.pas`, `pspfcgi.pas`,
`pspserve.pas`, `pspweb.pas`):
- `Application.Terminate` non sblocca la `accept` se `localhost` si risolve in `::1`;
- una `accept` interrotta da un segnale fa riaprire il socket (i segnali si installano con `SA_RESTART`);
- il FastCGI scrive l'indirizzo di ascolto con i byte invertiti e serve una connessione alla volta;
- il corpo della risposta, tenuto come elenco di righe, perde i `CR LF` e guadagna un a-capo finale: si manda
  come stream (`SetBody` in `pspweb.pas`), mai con `Response.Content`;
- i file temporanei degli upload non vengono cancellati e hanno nomi prevedibili in `/tmp`;
- il corpo della richiesta viene letto tutto prima di arrivare al gestore: il 413 arriva a corpo già letto.

**SQLdb**, difetti aggirati (in `pspdb.pas`):
- creare, aprire e distruggere connessioni da più thread insieme dà violazioni di accesso (un lock globale);
- i parametri di testo vengono ricodificati come Latin-1 (si passano a 16 bit);
- con MySQL un parametro `ftWideString` viene incollato nell'istruzione **senza apici né escape**: il valore
  resta a 16 bit ma il tipo dichiarato dev'essere `ftString`;
- il connettore MySQL non passa socket né opzioni TLS e i numeri di `mysql_options` cambiano fra la libreria
  di Oracle e quella di MariaDB: si usa un file di opzioni temporaneo;
- un errore di connessione a MySQL dice solo «Server connect failed»: si aggiunge il codice;
- **non aggirato**: con FPC 3.2.2 una colonna MySQL `int unsigned` oltre 2 147 483 647 si legge negativa
  (SQLdb la tratta come intero a 32 bit col segno); con FPC 3.2.3, quello usato in locale, è giusta. Fino a una correzione: `bigint`.

**Memoria**: `cmem` dev'essere la prima unità dei programmi (con il gestore di FPC ogni sessione trattiene
128 KB) e `pspserve` fissa `M_MMAP_THRESHOLD` a 1 MB (senza, ogni pagina che sfora il tetto lascia fino a
32 MB per thread). Non togliere né l'una né l'altra.

## Cosa NON è stato verificato / non è ancora fatto

- Parole d'ordine: SHA-1 dentro PBKDF2 perché FPC 3.2 non ha SHA-256 (arriva con la 3.3), né bcrypt o
  Argon2. I 600000 giri sono meno di quanto si raccomanda oggi per SHA-1 (1,3 milioni): è un compromesso
  col tempo di un accesso, da rivedere con FPC 3.3. Ogni tentativo costa al server due decimi di secondo
  di calcolo non interrompibile: chi offre un accesso lo limita con `Server.RateLimit`.
- `Server.RateLimit`: conti in memoria, nel processo. Un riavvio li azzera; più processi dietro lo stesso
  proxy contano ognuno per sé; finestra fissa (al confine fra due finestre passano fino a 2 × Max); al più
  10000 chiavi, oltre si perdono le più vecchie. Limitare per indirizzo ferma chi prova da un indirizzo,
  non chi ne usa molti, e chi condivide l'indirizzo con chi sbaglia resta fuori con lui.
- Con `--trust-proxy` l'indirizzo del visitatore è l'ultimo di `X-Forwarded-For`: vale se il proxy lo
  scrive o lo accoda (`deploy/nginx.conf` lo fa). Con più proxy in fila si vede il penultimo proxy.
- Immagini (`pspimage`): 8 milioni di punti al più per PNG, GIF, WebP e JPEG progressivi (si decodificano
  interi: 4–6 byte per punto, col tetto di 64 MB per pagina), 50 milioni per i JPEG normali (decodificati
  già ridotti). Non si leggono WebP animati, TIFF, HEIC, AVIF; non si scrive WebP. Di un GIF animato si
  prende il primo fotogramma. I profili di colore non vengono applicati (una foto in un profilo largo esce
  un po' spenta). Il ritaglio è solo al centro: non c'è un punto d'interesse. Provato con immagini generate, non
  con un archivio di foto vere di molte fotocamere.
- `Server.SendFile` sceglie il tipo dall'estensione del nome: per ciò che non passa da `SaveImage` (PDF,
  archivi) il contenuto si controlla solo con `Request.FileKind`, cioè la firma iniziale.
- Verifica nel browser: fatta con istantanee di Firefox senza finestra (impaginazione larga e stretta di
  home, categoria, prodotto, listino, amministrazione). La bottega con l'area `/admin` è stata poi provata
  a mano nel browser dall'utente (2026-12-08): tutto funzionante.
- Il server incorporato di fcl-web legge tutto il corpo della richiesta prima di passarla al gestore: il 413
  arriva a corpo già letto. In produzione il tetto va nel proxy.
- Il limite di tempo non interrompe una singola chiamata lunga a una funzione dell'ospite o predefinita (oggi
  nessuna è lenta; quelle che allocano sono fermate dal tetto di memoria).
- Verifica di durata oltre le due ore, e con il programma attuale: quella di due ore (118 milioni di
  richieste, memoria da 8 a 33 MB e poi ferma) è stata fatta prima di `SendFile`, `Flush`, PostgreSQL e
  MySQL, e non copriva gli upload.
- `deploy/psp.service` installato come servizio di sistema (provate solo le restrizioni, su un servizio
  utente transitorio); Apache; socket Unix.
- L'integrazione continua usa il Free Pascal di Ubuntu (3.2.2), qui c'è il 3.2.3.
- Certificati client verso la base (c'è solo il controllo del server); TLS con le librerie nell'integrazione
  continua (provato solo in locale). `libmysqlclient` 9.7 non si collega a MariaDB (limite di Oracle). `Response.Flush` via `pspfcgi` non manda nulla prima della fine.
- Con il riuso delle connessioni, ciò che una pagina imposta sulla connessione (`SET …`, tabelle
  temporanee) può essere visto da una pagina successiva.
- La memoria usata da SQLite non conta nel tetto di memoria della pagina. Su SQLite l'attesa di una base
  occupata da un'altra richiesta (`busy_timeout`) non è accorciata dal limite di tempo della pagina.
- Upload via `pspfcgi` (provato solo con `pspd`).
- `Application.Lock` tenuto da una pagina lenta fa aspettare le altre che lo chiedono, fino al limite di
  tempo di quella pagina (5 s): l'attesa non è contata nel loro limite di tempo se avviene dentro la chiamata.
- Interi oltre i 32 bit in `Session`/`Application` (l'interprete li tronca).

## Sicurezza

- Uno script in una pagina è codice eseguito sul server: non vede file system, processi o rete. Una funzione
  dell'ospite si registra solo quando serve, una per una, mai le unità di sistema in blocco.
- Chi può scrivere o modificare una pagina `.psp` può eseguire codice: i permessi sulla cartella delle
  pagine sono parte della sicurezza.
- Ciò che arriva dalla richiesta (o dalla base di dati) e finisce nell'HTML va codificato da chi scrive la
  pagina con `Server.HTMLEncode`: per fedeltà ad ASP `<%= %>` non codifica (decisione del 2026-12-07).
- Ogni esecuzione ha limiti di tempo, memoria e output.
- Nessun percorso preso dalla richiesta senza canonicalizzazione; i valori entrano nell'SQL solo come
  parametri.
- Token dei moduli: con una sessione è un valore casuale tenuto nella sessione; senza sessione è
  HMAC-SHA1 (segreto casuale del processo, 256 bit) del valore casuale del cookie `PSPCSRF` (`HttpOnly`,
  `SameSite=Lax`, `Secure` come il cookie di sessione). `CheckCsrf` accetta l'uno o l'altro, con confronto a
  tempo costante. Il segreto non è salvato: dopo un riavvio i token senza sessione non valgono più.

## Ambiente di sviluppo

- Free Pascal 3.2.3 (`/usr/bin/fpc`), sorgenti RTL e FCL in `/usr/share/fpcsrc` (fcl-web in
  `packages/fcl-web`, SQLdb in `packages/fcl-db/src/sqldb`), Lazarus 4.8, GDB. L'integrazione continua
  (`.github/workflows/build.yml`) usa Ubuntu con FPC 3.2.2 e contenitori PostgreSQL, MariaDB e MySQL.
- `build.sh` compila in `~/.cache/psp/build/main` (`PSP_BUILD` per un'altra cartella); `--fetch` scarica
  Pascal Script e applica la patch; `PASCALSCRIPT_SRC` sceglie un altro albero; `PSP_HEAPTRC=1` compila con
  `heaptrc` al posto di `cmem` (il rapporto va chiesto su file: `HEAPTRC="log=FILE"`; da quando il corpo di
  `pspd` sta in `pspdmain` su stderr non esce più, motivo non cercato).
- `/tmp` è un tmpfs con quota, usato anche da altri progetti: build, download e dati di prova vanno sotto
  `~/.cache/psp`.
- Server di prova privati per i test sui motori di rete (vanno riavviati dopo un riavvio della macchina):

      ~/.cache/psp/pg/start.sh                      # PostgreSQL 18, 127.0.0.1:54329
      ~/.cache/psp/maria/start.sh &                 # MariaDB 11.8, 127.0.0.1:33069
      ~/.cache/psp/mysqlsrv/start.sh &              # MySQL 8.4, 127.0.0.1:33070 (scompattato, non installato)
      export PSP_TEST_PG=postgres://psp:x@127.0.0.1:54329/psptest \
             PSP_TEST_MYSQL=mysql://psp:segreto@127.0.0.1:33069/psp \
             PSP_TEST_MYSQL8=mysql://psp:segreto@127.0.0.1:33070/psp

  Varianti: in coda all'indirizzo `?socket=…` (`~/.cache/psp/pg`, `~/.cache/psp/maria/sock`,
  `~/.cache/psp/mysqlsrv/sock`) oppure `?tls=verify&ca=$HOME/.cache/psp/tls/ca.pem`; la libreria di Oracle con
  `PSP_LIBMYSQL=~/.cache/psp/mysqlclient/mysql-libs/usr/lib64/mysql/libmysqlclient.so.24`.
- Server di sviluppo con tutto acceso:

      ~/.cache/psp/build/main/pspd --root=www --port=8080 --dev \
          --db=messaggi=$HOME/.cache/psp/messaggi.sqlite --uploads=$HOME/.cache/psp/uploads
