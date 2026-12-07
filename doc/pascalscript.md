# Pascal Server Pages su Free Pascal — nota di progetto

Scritta il 2026-12-07 come nota di avvio e tenuta aggiornata: descrive lo stato attuale. La cronologia è in
`HISTORY.md`, il piano in `ROADMAP.md`, le attività correnti in `NEXT_SESSION.md`. È un progetto **distinto** dal plugin
Active Mind Object Pascal per IntelliJ: non va sviluppato in quel repository.

Repository: https://github.com/francescotinti/pascal-server-pages (privato).

## L'idea

Pagine web dinamiche scritte come HTML con blocchi di Pascal incorporati (`<% … %>`), eseguite sul server da un
programma Free Pascal tramite l'interprete Pascal Script. L'analogo, in Pascal, di PHP o delle vecchie ASP.

## Cosa è stato verificato (lettura delle fonti, 2026-12-07)

**L'articolo «Pascal Server Pages» — https://www.yanniel.info/2011/12/pascal-server-pages-script.html**
- È una prova di concetto del dicembre 2011, non una libreria: un'applicazione Web Broker per **Delphi XE2**.
  Free Pascal vi compare solo come possibilità futura.
- Meccanismo: legge un file modello, trova i blocchi con la regex `\<\%(.)*?\%\>`, compila ciascuno con
  `TPSPascalCompiler`, lo esegue con `TPSExec`, sostituisce il blocco con l'output accumulato in una stringa
  globale. Esempio di blocco: `<% begin Write('Hello World'); end. %>`.
- Difetto noto: **ricompila la pagina a ogni richiesta** (lo dicono i commenti, l'autore concorda).
- Sorgenti in uno zip su Google Sites, **senza licenza dichiarata** e senza repository: non si riusano.
- Un commentatore (2013) parlava di portare l'idea nel framework Brook come «BSP»; nessun rilascio risulta
  dai commenti.

**Pascal Script — https://github.com/remobjects/pascalscript**
- Interprete incorporabile di un sottoinsieme di Object Pascal (unità `uPSCompiler`, `uPSRuntime`, …). L'uso
  più noto è la sezione `[Code]` di Inno Setup.
- Licenza propria, «tipo BSD»: uso e ridistribuzione permessi, con l'obbligo di una riga di attribuzione
  visibile nell'about o nella documentazione del programma.
- Repository: 719 commit, 52 issue e 36 pull request aperte. **La data dell'ultimo commit non è stata letta.**

**Wiki di Free Pascal — https://wiki.freepascal.org/Pascal_Script** (esempi:
https://wiki.freepascal.org/Pascal_Script_Examples)
- Dichiara il supporto a FPC e Lazarus su macOS, Windows, Linux, x86 a 32 e 64 bit, PowerPC, ARM; nelle versioni
  recenti di Lazarus è un componente standard.
- La pagina è ferma al 2019 e si contraddice («limitato a Intel 32 bit», «Status: Beta», sezioni «TODO»).
- Limiti citati: le classi dell'ospite si usano negli script ma **non si dichiarano classi dentro uno script**;
  l'installazione del pacchetto Lazarus può fallire su due righe di `uPSR_forms.pas`.
- Nessun accenno a usi web.

## Verifiche del 2026-12-07 (esperimento 1)

Sorgenti: `experiments/01-hello/hello.pas`. Clone di Pascal Script in `~/.cache/psp/pascalscript`, build in
`~/.cache/psp/build`.

- **Pascal Script gira con FPC 3.2.3 su Linux x86-64**, ma il ramo principale (commit `20c4c18`, 2026-10-28)
  **non compila senza patch**: `patches/0001-fpc-3.2-x86_64-build.patch` (3 righe in `uPSRuntime.pas`:
  `Inc`/`Dec` su `Variant`, introdotti a maggio 2026, e una dichiarazione di `ResultAsRegister` in interfaccia
  senza implementazione su FPC a 64 bit). La copia inclusa in Lazarus 4.8
  (`/usr/lib64/lazarus/components/PascalScript/Source`) compila senza patch e dà gli stessi risultati.
- Provato e funzionante: funzioni dell'ospite con parametri e risultati `string`, `Integer`, `Double`, `Single`;
  funzioni, record, array dinamici e `try/except` dentro lo script; errori di compilazione con riga e colonna;
  una funzione non registrata (`DeleteFile`) è «Unknown identifier».
- **Difetti di fcl-web 3.2.3 aggirati** (in `pspd.pas`, `pspfcgi.pas`, `pspserve.pas`, con il motivo nel
  codice): `Application.Terminate` non sblocca la `accept` se `localhost` si risolve in `::1`; una `accept`
  interrotta da un segnale fa riaprire il socket; il FastCGI scrive l'indirizzo di ascolto con i byte
  invertiti (bind fallisce) e serve una sola connessione alla volta; SQLdb non regge la creazione di
  connessioni da più thread insieme, ricodifica i parametri di testo come Latin-1 e con MySQL incolla i
  testi a 16 bit nell'istruzione senza escape; il corpo della risposta, tenuto come elenco di righe, perde
  i `CR LF` e guadagna un a-capo finale; i file temporanei degli upload non
  vengono cancellati e hanno nomi prevedibili in `/tmp`.
- **Limiti trovati su x86-64**:
  - le funzioni d'appoggio di una proprietà (`RegisterPropertyHelper`) vanno registrate subito dopo la
    `Add2` della loro classe, altrimenti il bytecode non si carica («Cannot Import …»);
  - `PadL`, `PadR`, `PadZ` predefinite danno risultati sbagliati: non usarle;
  - una funzione dell'ospite con parametro o risultato `Extended` riceve/restituisce `NaN`: nelle funzioni
    registrate usare `Double`;
  - le procedure dello script non si possono usare come gestori di eventi dell'ospite
    (`MyAllMethodsHandler` è vuoto su FPC a 64 bit). Chiamare una procedura dello script dall'ospite resta
    possibile;
  - l'interprete registra da sé una trentina di funzioni (`IntToStr`, `FloatToStr`, `Copy`, `Pos`, `Trim`,
    `StrToInt`, …, nessuna tocca file, processi o rete): una funzione dell'ospite con lo stesso nome non le
    sostituisce in modo affidabile, quindi i nomi vanno tenuti distinti.
- **Sorgente scelta (deciso il 2026-12-07)**: il clone di RemObjects al commit `20c4c18` con la nostra patch.
  La copia di Lazarus resta un secondo riferimento per capire se un difetto è nostro o dell'interprete:
  `PASCALSCRIPT_SRC=/usr/lib64/lazarus/components/PascalScript/Source ./build.sh` (39 test verdi anche lì).
  A monte le stesse correzioni sono nelle pull request aperte #313 e #324: quando una entra, la patch non
  serve più.
- **Pull request #324 provata il 2026-12-07** (albero in `~/.cache/psp/pascalscript-pr324`): compila senza
  patch, 39 test verdi, e corregge sia `Extended` sia i gestori di eventi su x86-64. Per riprovarla:
  `PASCALSCRIPT_SRC=~/.cache/psp/pascalscript-pr324/Source PSP_BUILD=~/.cache/psp/build/main-pr324 ./build.sh`.
  Non adottata finché non viene accettata a monte.
- **Manutenzione del repository**: attivo. 719 commit, ultimo il 2026-10-28, 152 commit nel 2026. Fra le issue
  aperte toccano FPC: #296 (`array of const` a 64 bit), #198 (risultato array dinamico → AV), #154 (costruttori
  di classi dallo script, FPC 3), #150 (open array su x64), #88 (`TFileStream`). Nessuna riguarda l'uso previsto
  qui (funzioni semplici con stringhe e numeri).
- **fcl-web** (letto in `/usr/share/fpcsrc/packages/fcl-web`, unità compilate presenti in
  `/usr/lib64/fpc/3.2.3/units/x86_64-linux/fcl-web`): confermati il server HTTP incorporato (`fphttpapp`,
  `fphttpserver`), FastCGI (`fpfcgi`, `custfcgi`), il routing (`httproute`), le sessioni (`websession`,
  `iniwebsession`). I template (`fptemplate`, in fcl-base) fanno solo sostituzione di tag: niente codice.
- **Esiste già qualcosa di equivalente?** No, nulla di mantenuto e compatibile con FPC è stato trovato.
  - Brook Server Pages (BSP) è esistito, costruito proprio su Pascal Script, ed è stato abbandonato: a
    dicembre 2014 il manutentore di Brook scriveva di aspettare la correzione di una perdita di memoria in
    Pascal Script (issue #61 di `remobjects/pascalscript`, oggi chiusa —
    https://lists.freepascal.org/pipermail/fpc-pascal/2014-December/043259.html). Il README attuale di Brook
    non cita pagine server né scripting. Non è stata fatta una ricerca nel codice dei repository di Brook.
  - Powtils/PWU (erede del vecchio «Pascal Server Pages») produce eseguibili CGI compilati; Fano ha viste
    compilate con segnaposto; mORMot 2 ha solo Mustache; DWScript ha come piattaforma Delphi e non dichiara il
    supporto a FPC.
- **Perdite di memoria** (`experiments/02-leak/leak.pas`, con `heaptrc`): nessuna. 2000 cicli di compilazione
  ed esecuzione di uno script con record, array dinamici, stringhe e un'eccezione catturata: 0 blocchi non
  liberati. Il problema che fermò BSP nel 2014 non si ripresenta in questo uso.
- **Tempi** (stesso script, build `-O2`, 20 000 cicli): circa 0,78 ms con ricompilazione a ogni giro, 0,40 ms
  riusando il bytecode. La compilazione pesa quindi metà del totale; dove vada il tempo dell'esecuzione
  (creazione di `TPSExec`, `LoadData`, lo script stesso) non è stato misurato.
- **Server fcl-web minimo** (`experiments/03-httpd/httpd.pas`): `fphttpapp` + `httproute`, in ascolto su
  127.0.0.1, risponde 200 «hello» su `/` e 404 altrove. Passo 2 fatto.
- **Decisione presa**: le pagine devono poter cambiare a server acceso → si usa Pascal Script.

## Stato al 2026-12-07: il piano in cinque blocchi (A–E) è completato

**Come si compila e si prova**

    ./build.sh --fetch                           # scarica Pascal Script se manca, poi compila
    ./build.sh                                   # pspd, pspfcgi e test in ~/.cache/psp/build/main
    ~/.cache/psp/build/main/psptests --all --format=plain
    ~/.cache/psp/build/main/pspd --root=www --port=8080 --dev     # poi http://127.0.0.1:8080/

`build.sh` si aspetta Pascal Script in `~/.cache/psp/pascalscript/Source` (variabile `PASCALSCRIPT_SRC`), con
`patches/0001-fpc-3.2-x86_64-build.patch` applicata; `--fetch` lo prepara leggendo `pascalscript.version`.
`PSP_HEAPTRC=1` compila con `heaptrc` al posto di `cmem` (usare una `PSP_BUILD` a parte). A ogni push GitHub
Actions compila da zero ed esegue i test (`.github/workflows/build.yml`).

Opzioni di `pspd` e `pspfcgi`: `--config=FILE` (file `.ini`, sezione `[psp]`, stesse voci senza `--`; la
riga di comando prevale; esempio in `deploy/psp.ini`), `--sessions=FILE` (sessioni salvate ogni 30 secondi
e all'arresto, ricaricate all'avvio), `--root`, `--port`, `--dev` (mostra
al client il dettaglio degli errori; senza, 500 generico e dettaglio solo su stderr), `--no-cache`, `--quiet`,
`--time-limit=MS` (default 5000), `--memory-limit=MB` (default 64), `--max-request=KB` (default 1024),
`--max-fields=N` (default 1000), `--uploads=CARTELLA`, `--db=NOME=FILE` (ripetibile), `--max-sessions=N` (default 10 000), `--trust-proxy` (cookie `Secure` quando
il proxy dichiara `X-Forwarded-Proto: https`), `--log=FILE` (una riga per richiesta).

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

**Upload**: i file di un form `multipart/form-data` si salvano con `Request.SaveFile(i, nome)` nella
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
le pagine; query lente interrotte al limite di tempo della pagina, su MySQL di Oracle solo le `select`).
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

**Pagine d'errore del sito**: `404.psp` e `500.psp` nella radice, se ci sono, sostituiscono le risposte
generiche (con `--dev` il dettaglio dell'errore ha la precedenza). Ricevono la richiesta originale:
`Request.ServerVariables('PATH_INFO')` è il percorso chiesto.

**Arresto**: SIGTERM o SIGINT → 503 alle nuove richieste, 10 secondi a quelle in corso per finire, sessioni
salvate, uscita con 0. Porta occupata o guasto del ciclo del server → uscita con 1.

**In produzione**: `pspd` come servizio systemd dietro nginx con proxy HTTP (`deploy/`). `pspfcgi` funziona
ma serve una richiesta alla volta, e più processi non condividono sessioni né `Application`.

**Limiti per esecuzione**: tempo (controllato dall'interprete a ogni istruzione, non aggirabile con
`try/except`), memoria (un'allocazione oltre il tetto fallisce), output (16 MB). Superarne uno dà un errore
«di limite» con riga e colonna e un 500. Provato: 4 minuti con 6 pagine-bomba sempre in esecuzione, in
parallelo al carico normale, e la memoria del processo torna a 18 MB.

**Misure** (`ab -c 8`, pagine piccole): `index.psp` circa 14 000 richieste/s con cache. Prima di passare
all'allocatore della libc (`cmem`) erano circa 4700. 20 000 sessioni occupano 16 MB.

**Gestore di memoria**: i programmi usano `cmem` come prima unità. Con il gestore predefinito di FPC, in un
server con un thread per connessione, ogni oggetto che sopravvive alla richiesta (una sessione) trattiene
circa 128 KB. Non togliere `cmem`. All'avvio `pspserve` fissa a 1 MB la soglia `M_MMAP_THRESHOLD`
della libc: senza, ogni pagina che sfora il tetto di memoria lascia fino a 32 MB trattenuti per thread
(misurato: 387 MB dopo 30 minuti). Non togliere nemmeno quella.

**Verificato dai test e dal vivo**: errori con file, riga e colonna della pagina; UTF-8 intatto; 8 thread in
parallelo senza errori; `DeleteFile`, `Halt`, `TFileStream` inesistenti per lo script; intestazioni e cookie
con ritorni a capo rifiutati; uscite dalla radice (`..`, `%2e%2e`, `%2f`, `%00`, `//`, collegamenti simbolici
verso l'esterno) → 404.

## Cosa NON è stato verificato / non è ancora fatto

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
- Su SQLite una query lenta non è interrotta dal limite di tempo; la memoria usata da SQLite non conta nel tetto di
  memoria della pagina.
- Upload via `pspfcgi` (provato solo con `pspd`).
- `Application.Lock` tenuto da una pagina lenta fa aspettare le altre che lo chiedono, fino al limite di
  tempo di quella pagina (5 s): l'attesa non è contata nel loro limite di tempo se avviene dentro la chiamata.
- Interi oltre i 32 bit in `Session`/`Application` (l'interprete li tronca).

## La decisione da prendere per prima

**Le pagine devono poter cambiare a server acceso, senza ricompilare?**

- **No** (le pagine le scrive solo chi sviluppa): lo scripting non serve. fcl-web ha già i template e il codice
  resta Pascal compilato — più veloce, controllato dal compilatore, niente interprete da mettere in sicurezza.
- **Sì** (pagine modificabili al volo, o scritte da altri): Pascal Script si giustifica, e il progetto è quello
  descritto sotto.

## Architettura proposta (da validare)

- **Server**: fcl-web, parte di Free Pascal. Niente Web Broker. La proposta iniziale era «server HTTP
  incorporato per lo sviluppo, FastCGI in produzione»; **rivista il 2026-12-07**: il FastCGI di fcl-web serve
  una richiesta alla volta, quindi in produzione si usa il server HTTP incorporato (`pspd`) dietro nginx come
  proxy. Un solo processo serve tutto il sito: per scalare su più processi serve prima un deposito condiviso
  per sessioni e `Application`.
- **Pagine**: file `.psp`, HTML con blocchi `<% … %>`. Da decidere subito: un blocco è un programma completo
  (`begin … end.`, come nell'originale) o le istruzioni nude; se serve una forma breve `<%= espressione %>`;
  se le variabili sopravvivono da un blocco all'altro della stessa pagina (nell'originale no: ogni blocco è
  compilato a sé).
- **Cache**: la pagina si traduce e si compila una volta, e si ricompila solo quando il file cambia. È la
  correzione del difetto principale dell'originale. Conviene tradurre l'intera pagina in **un solo** script
  (l'HTML diventa chiamate a `Write`) invece di compilare blocco per blocco.
- **API offerta allo script**: solo ciò che l'ospite registra — `Write`, parametri della richiesta, intestazioni,
  cookie, sessione. Pascal Script non vede altro.
- **Errori**: un errore di compilazione o di esecuzione di uno script deve indicare file `.psp`, riga e colonna
  della pagina, non dello script tradotto.

## Sicurezza — da fissare prima di scrivere codice

- Uno script in una pagina è **codice eseguito sul server**. Per default lo script non deve poter toccare file
  system, processi o rete: si registra una funzione solo quando serve, e mai le unità di sistema in blocco.
- Chi può scrivere o modificare una pagina `.psp` può eseguire codice: i permessi sulla cartella delle pagine
  sono parte della sicurezza.
- Tutto ciò che arriva dalla richiesta e finisce nell'HTML va codificato. **Non avviene per default**: per
  fedeltà ad ASP `<%= %>` non codifica (decisione del 2026-12-07), quindi tocca a chi scrive la pagina usare
  `Server.HTMLEncode`.
- Limite di tempo e di memoria per script, per non bloccare il server con un ciclo infinito.
- Niente percorsi di pagina presi dall'URL senza canonicalizzazione (path traversal).

## Primi passi suggeriti

1. Clonare `remobjects/pascalscript` e compilare con FPC un programma minimo che esegue
   `begin Write('ok'); end.` — verifica che l'interprete funzioni su questa macchina.
2. Un server fcl-web minimo che risponde «hello» su una porta locale.
3. Unire i due: una pagina `.psp` con un blocco, tradotta, compilata, eseguita, servita.
4. Cache per data di modifica del file; misura del tempo per richiesta con e senza cache.
5. Solo dopo: API della richiesta, sessione, codifica dell'output, limiti.

## Ambiente già disponibile su questa macchina

- Free Pascal 3.2.3 (`/usr/bin/fpc`, pacchetto 3.2.4~rc1), sorgenti RTL e FCL in `/usr/share/fpcsrc`
  (fcl-web è in `/usr/share/fpcsrc/packages/fcl-web`), Lazarus 4.8, GDB 18.1.
- `/tmp` è un tmpfs con quota utente di 25 GB, riempito dagli artefatti di test di altri progetti (il
  2026-12-07 era al 67 %, riportato al 38 %): download e build vanno sotto `~/.cache/psp` o nella cartella del
  progetto.
- Il plugin Active Mind Object Pascal (1.47.0) è installabile in IntelliJ IDEA per lavorare ai sorgenti `.pas`
  del nuovo progetto; per fargli risolvere le unità di Pascal Script basta aggiungere la sua cartella `Source`
  ai percorsi delle unità (*Settings → Tools → Free Pascal*).

## Rapporto con il plugin IntelliJ

Il plugin Active Mind Object Pascal supporta già i file `.psp` (comunicato dall'utente il 2026-12-07; lo
sviluppo è avvenuto nel repository del plugin, non qui). Quando il formato delle pagine cambia — nuovi tipi
di blocco, direttive, oggetti — va segnalato a chi mantiene il plugin.
