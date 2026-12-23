# Fonti

Dove guardare, a che cosa serve e quanto è utile. Da aprire a richiesta. Le date sono quelle dell'ultima
lettura. Le fonti che servono solo alla versione per Free Pascal (ramo `fpc`) sono in fondo.

## Blaise e gli strumenti

| Fonte | A che cosa serve | Utilità |
|---|---|---|
| https://github.com/graemeg/blaise | Compilatore Object Pascal nuovo, Apache-2.0: un solo dialetto, ARC, stringhe UTF-8, fibre, un server HTTP/1.1 minimo nella libreria. | In uso: il progetto è compilato con un commit del ramo principale (`toolchain.version`); difetti segnalati nella issue 280 (`segnalazione/`). |
| https://github.com/graemeg/PasBuild | Strumento di build alla Maven per FPC e Blaise (`project.xml`, `src/main/pascal`), BSD-3. Programmi pronti nelle release. | In uso: il `project.xml` della radice è l'aggregatore, con un modulo per il motore, il server, il generatore e i siti; versione in `toolchain.version`. |
| https://github.com/graemeg/blaise-microservice-demo | Microservizio in Blaise su fibre (`aggregator.pas`, `loadgen.pas`), BSD-3. | Riferimento per l'uso delle fibre. |
| https://github.com/graemeg/blaise/issues/292 | La nostra segnalazione sulle date di `DateUtils` (2026-12-19): `ParseDate` e `MakeDate` accettano date che non esistono, le `Parse…` ignorano il testo in coda, `DateAddDays` e `DateDiffDays` sbagliano fuori dagli anni 1678–2262. | Da seguire: se l'autore corregge, si tolgono i nostri controlli doppi e i due avvisi del manuale. |
| https://github.com/francescotinti/logkit | La libreria dei registri (logger a gerarchia, livelli, appender, file che ruotano, JSON, configurazione `.properties`), un progetto PasBuild a sé, senza dipendenze. | In uso: commit fissato in `toolchain.version`; `TECNICO.md`, «Registri», e `ESTRAZIONE_DB.md`. |
| https://github.com/openmindlab/openutils-log4j | Estensioni di log4j (Apache-2.0, Fabrizio Giustina): file messi da parte in un'altra cartella, posta per gli errori con l'oggetto da modello e gli errori ripetuti riassunti, pagina che cambia i livelli dal vivo, stack filtrato. | Idee per `logkit` (tappe H1–H4), riscritte in Pascal: nessun codice copiato. Lo stack filtrato no: Blaise non dà lo stack di un'eccezione. |
| https://logging.apache.org/log4j/2.x/manual/appenders/network.html, https://logging.apache.org/log4j/2.x/manual/appenders/database.html | log4j2: gli appender di rete (Socket, Syslog, HTTP, SMTP) e di base di dati (JDBC e gli altri), coi loro attributi. | Il modello degli appender `Socket`, `Syslog`, `Http` e `Database` di `logkit` (piano K1–K6): nomi delle chiavi, `immediateFail`, `reconnectIntervalMillis`, l'avviso che spedire in modo sincrono blocca chi scrive. Lette il 2026-12-22 (la seconda per metà dal testo, per metà da un riassunto). |
| https://github.com/apache/commons-validator (`src/main/java/org/apache/commons/validator/routines`) | Apache Commons Validator: le routine (cifre di controllo, codici, ISBN, IBAN, carte, domini, posta, URL, numeri, date) e i loro test. | Il modello della libreria `validator` (piano V1–V9): elenco delle routine, disegno a classi, casi di prova. Algoritmi presi a memoria e dagli standard, valori di prova controllati con una seconda implementazione: nessun codice copiato. |
| https://repo1.maven.org/maven2/net/sourceforge/openutils/openutils-spring/2.0/ , https://repo1.maven.org/maven2/net/sourceforge/openutils/openutils-tags-spring/0.4/ | I sorgenti di openutils-spring e dei suoi tag (Openmind, Apache 2.0): `BaseFormController`, `AnnotationValidator`, `EasyDoubleCustomEditor`, i tag `ou:input`, `ou:select`, `ou:errorbox`. Scompattati in `~/.cache/psp/fonti/openutils-spring`. | Indicati dall'utente per i moduli: conversioni decise una volta, regole dichiarate sulla classe, errori come codici, un tag per campo. Idee per le tappe V6–V8, non codice. |
| https://logging.apache.org/log4j/2.x/manual/configuration.html | log4j2: logger, appender, layout, il formato `.properties`, il `ThreadContext`. | Le idee e i nomi di `logkit` vengono da lì, presi a memoria (la pagina non è stata riletta mentre si scriveva): da consultare prima di aggiungere altro (filtri, `filePattern`, appender asincroni). |
| https://github.com/francescotinti/authdb | La libreria dell'autenticazione (parole d'ordine, codici a tempo, JWT in lettura, cliente OpenID Connect), un progetto PasBuild a sé. | In uso: commit fissato in `toolchain.version`; che cosa sta dove in `ESTRAZIONE_DB.md`. |
| https://github.com/francescotinti/migrationsdb | La libreria delle migrazioni dello schema (file SQL numerati, passi in codice), un progetto PasBuild a sé sopra `basedb`. | In uso: commit fissato in `toolchain.version`; che cosa sta dove in `ESTRAZIONE_DB.md`. |
| https://github.com/francescotinti/basedb | La libreria di accesso ai dati (driver SQLite, PostgreSQL, MySQL e MariaDB), un progetto PasBuild a sé. | In uso: commit fissato in `toolchain.version`; che cosa sta dove in `ESTRAZIONE_DB.md`. |
| https://aiosmtpd.aio-libs.org/ | Server SMTP in Python, per provare la posta in locale contro un'implementazione vera. | Installato in `~/.cache/psp/smtp/venv`, con `server.py` che salva le lettere in una cartella. |

## L'idea e i precedenti

| Fonte | A che cosa serve | Utilità |
|---|---|---|
| https://www.yanniel.info/2011/12/pascal-server-pages-script.html | L'articolo da cui parte l'idea (2011): prova di concetto per Delphi XE2 e Web Broker, un blocco compilato alla volta, pagina ricompilata a ogni richiesta. | Solo storica. I sorgenti sono senza licenza: non si riusano. |
| https://lists.freepascal.org/pipermail/fpc-pascal/2014-December/043259.html | Il manutentore di Brook spiega perché Brook Server Pages (su Pascal Script) si fermò: una perdita di memoria dell'interprete. | Solo storica: la perdita non si ripresenta (verificato con `heaptrc`). |
| https://github.com/risoflora/brookfreepascal (sezione «Alternatives») | Elenco di framework web per FPC: Brook framework, mORMot, Free Spider, fcl-web. | Free Spider ha unità per moduli e tabelle (`spiderform`, `spidertable`) ma README vuoto e nessuna licenza: solo idee. |
| https://fanoframework.github.io/ | Fano Framework: applicazioni web in Free Pascal con controller, rotte, middleware, contenitore di dipendenze (licenza MIT). Lette: avvio, rotte, middleware, viste, sessioni, CSRF, distribuzione | Media: impostazione diversa (codice compilato, non pagine) e modelli con sola sostituzione `[[nome]]`; utile come elenco di funzioni che a noi mancano |
| https://fastplaz.com/ · https://github.com/fastplaz/fastplaz | FastPlaz: applicazioni web in Free Pascal, un programma compilato che fa da server HTTP o da CGI; controller, modelli (`TSimpleModel`), temi con segnaposto `[$nome]` e cache delle pagine; molte integrazioni (Telegram, OpenAI, Redis…). Attivo (ultimo commit novembre 2026). Il file di licenza contiene solo una nota di copyright: **non prendere codice**. Letti: sito, README, README dei modelli e dei temi | Bassa-media: come Fano è codice compilato, non pagine; idee utili: cache dell'output, modalità CGI, sessioni nella base |
| Powtils/PWU, Fano, mORMot 2, DWScript | Alternative guardate: CGI compilati, viste compilate, solo Mustache, solo Delphi. | Nessuna fa pagine interpretate su FPC: non serve tornarci. |
| https://www.rfc-editor.org/rfc/rfc8018 e https://www.rfc-editor.org/rfc/rfc6070 | PBKDF2 e i suoi vettori di prova con HMAC-SHA1, per `psppassword`. | Due vettori dell'RFC 6070 sono nei test. |

## Il progetto

| Fonte | A che cosa serve |
|---|---|
| https://docs.spring.io/spring-framework/reference/web/webmvc.html | Spring Web MVC: modello per controller, nomi logici delle viste, metodi per verbo HTTP. Confronto voce per voce in `OGGETTI.md`. Utile. Da leggere più avanti: accesso ai dati (Spring DAO) e Hibernate. |
| https://github.com/francescotinti/pascal-server-pages | Repository (pubblico dal 2026-12-08) e integrazione continua (`gh run list`, `gh run watch`). |

## Per il ramo fpc

Servono solo alla versione per Free Pascal (interprete Pascal Script, fcl-web, SQLdb), che sta sul ramo `fpc`:
i percorsi `src/…` e `pascalscript.version` citati qui sono di quel ramo.

| Fonte | A che cosa serve | Utilità |
|---|---|---|
| https://github.com/remobjects/pascalscript | Sorgenti dell'interprete; il commit usato è in `pascalscript.version`. Licenza «tipo BSD»: obbligo di una riga di attribuzione nella documentazione del programma. | **Essenziale.** Mantenuto (ultimo commit letto: 2026-10-28). |
| https://github.com/remobjects/pascalscript/pull/324 | «Fpc linux x64»: fa compilare su FPC a 64 bit e corregge `Extended` e i gestori di eventi. Provata il 2026-12-07: 39 test verdi senza la nostra patch. | **Da ricontrollare a ogni sessione**: quando entra, la patch si toglie. |
| https://github.com/remobjects/pascalscript/pull/313 | Stesse correzioni di compilazione della nostra patch. | Come sopra. |
| https://github.com/remobjects/pascalscript/issues | Difetti noti. Toccano FPC: #296 (`array of const` a 64 bit), #198 (risultato array dinamico), #154 (costruttori di classi dallo script), #150 (open array su x64), #88 (`TFileStream`). #61 è la perdita di memoria che fermò BSP nel 2014, chiusa. | Utile prima di esporre alle pagine un tipo nuovo (array, classi). |
| `/usr/lib64/lazarus/components/PascalScript/Source` | Copia dell'interprete inclusa in Lazarus: compila senza patch. | Secondo riferimento: dice se un difetto è nostro o dell'interprete. |
| https://wiki.freepascal.org/Pascal_Script e https://wiki.freepascal.org/Pascal_Script_Examples | Introduzione ed esempi di registrazione di funzioni e classi. | Scarsa: ferma al 2019 e contraddittoria sul supporto a 64 bit. Buoni solo gli esempi. |
| `/usr/share/fpcsrc/rtl/objpas/typinfo.pp` | Informazioni di tipo: `TIntfMethodTable`, `TIntfMethodEntry`, `TVmtMethodParam`, `GetPropList` | Alta per `pspbean`: dice che cosa FPC 3.2 conserva di metodi e proprietà |
| `/usr/share/fpcsrc/packages/fcl-web/src/base` | Sorgenti di fcl-web: `httpdefs.pp` (richiesta, risposta, cookie, upload), `fphttpserver.pp` (server HTTP), `custfcgi.pp` (FastCGI), `httpprotocol.pp` (nomi delle intestazioni). | **Essenziale.** La documentazione non basta: i difetti aggirati sono stati trovati tutti leggendo qui. |
| `/usr/share/fpcsrc/packages/fcl-db/src/sqldb` | Sorgenti di SQLdb: `sqldb.pp`, `postgres/pqconnection.pp`, `mysql/mysqlconn.inc`, `sqlite/`. | **Essenziale** prima di toccare `src/pspdb.pas` (tipi dei parametri, codifiche, opzioni di connessione). |
| `/usr/share/fpcsrc/packages/mysql/src/mysql.inc`, `packages/postgres/src/postgres3dyn.pp` | Caricamento delle librerie client e loro nomi. | Utile se una libreria non si carica. |
| https://wiki.freepascal.org/fcl-json | `fpjson`, `fpjsonrtti`: la libreria JSON di FPC, usata da `pspjson`. | `TJSONStreamer.ObjectToJSON` per le proprietà published; `FormatJSON` con `foSkipWhiteSpace` per il testo compatto. |
| https://gitlab.com/freepascal.org/fpc/source/-/tree/main/packages/fcl-image/src | Sorgenti di fcl-image nel ramo di sviluppo (3.3.1): lettori e scrittori WebP, immagini compatte, EXIF. | Da qui vengono i file di `src/fpc-webp/`. |
| https://github.com/ikelaiah/simplejson-fp | JSON per FPC 3.2.2+, MIT, senza dipendenze. | Scartata: «in sviluppo», niente oggetti via RTTI; `fpjson` è già in FPC. |
| https://web.archive.org/web/20100330072007/http://www.openmindlab.com/lab/products/dbmigration.html | openutils-dbmigrations (Openmind): migrazioni dello schema per applicazioni Java con Spring, progetto non più in rete. | Indicata dall'utente come spunto per le migrazioni (tappa M1): da leggere prima di disegnarle; se ne prendono le idee. |
| https://repo1.maven.org/maven2/net/sourceforge/openutils/openutils-dbmigration/2.2.0/ | I sorgenti di openutils-dbmigration 2.2.0 (licenza Apache 2.0) su Maven Central: `DbSetupManagerImpl`, `ScriptBasedDbUpdate`, `GenericConditionalTask`. | Letti al posto della pagina qui sopra, che l'archivio web non dà agli strumenti automatici. Prese le idee (script numerati all'avvio, interruttore, condizione «se la domanda dà zero»), non il codice: `pspmigrate.pas`. |
| https://www.iso.org/standard/62021.html | ISO/IEC 18004:2015, la norma dei codici QR (a pagamento); le tabelle di capienza e dei blocchi di correzione sono riportate uguali in molte fonti libere. | `pspqr.pas`. |
| https://github.com/zxing-cpp/zxing-cpp , https://github.com/heuer/segno | Un lettore di codici a barre e un generatore di QR in Python (`pip install zxing-cpp segno pillow` in un ambiente sotto `~/.cache/psp/qr-venv`). | Usati solo per verificare `pspqr.pas`: zxing legge i nostri codici, segno dà la stessa griglia a codice pieno. Segno, quando il testo non riempie il codice, mette un byte a zero in più prima del riempimento: lì le griglie differiscono e ha ragione la nostra (la legge zxing). |
| https://openid.net/specs/openid-connect-core-1_0.html , https://openid.net/specs/openid-connect-discovery-1_0.html | OpenID Connect Core e Discovery: il giro «authorization code», che cosa controllare in un token d'identità (capitolo 3.1.3.7), il documento `/.well-known/openid-configuration`. | `pspoidc.pas`. Con RFC 6749 (OAuth 2.0), RFC 7636 (PKCE: l'esempio dell'appendice B è nei test), RFC 7519, 7515, 7517, 7518 (JWT, firma, chiavi, RS256). |
| https://badssl.com/ | Siti con certificati sbagliati apposta (scaduto, di un altro nome, firmato da sé, autorità sconosciuta). | Per vedere che il cliente HTTPS rifiuta: `PSP_TEST_OIDC=https://expired.badssl.com` deve fallire con «nessuna risposta dal fornitore». |
