# Fonti

Dove guardare, a che cosa serve e quanto è utile. Da aprire a richiesta. Le date sono quelle dell'ultima
lettura.

## Pascal Script (l'interprete)

| Fonte | A che cosa serve | Utilità |
|---|---|---|
| https://github.com/remobjects/pascalscript | Sorgenti dell'interprete; il commit usato è in `pascalscript.version`. Licenza «tipo BSD»: obbligo di una riga di attribuzione nella documentazione del programma. | **Essenziale.** Mantenuto (ultimo commit letto: 2026-10-28). |
| https://github.com/remobjects/pascalscript/pull/324 | «Fpc linux x64»: fa compilare su FPC a 64 bit e corregge `Extended` e i gestori di eventi. Provata il 2026-12-07: 39 test verdi senza la nostra patch. | **Da ricontrollare a ogni sessione**: quando entra, la patch si toglie. |
| https://github.com/remobjects/pascalscript/pull/313 | Stesse correzioni di compilazione della nostra patch. | Come sopra. |
| https://github.com/remobjects/pascalscript/issues | Difetti noti. Toccano FPC: #296 (`array of const` a 64 bit), #198 (risultato array dinamico), #154 (costruttori di classi dallo script), #150 (open array su x64), #88 (`TFileStream`). #61 è la perdita di memoria che fermò BSP nel 2014, chiusa. | Utile prima di esporre alle pagine un tipo nuovo (array, classi). |
| `/usr/lib64/lazarus/components/PascalScript/Source` | Copia dell'interprete inclusa in Lazarus: compila senza patch. | Secondo riferimento: dice se un difetto è nostro o dell'interprete. |
| https://wiki.freepascal.org/Pascal_Script e https://wiki.freepascal.org/Pascal_Script_Examples | Introduzione ed esempi di registrazione di funzioni e classi. | Scarsa: ferma al 2019 e contraddittoria sul supporto a 64 bit. Buoni solo gli esempi. |

## Free Pascal: librerie usate

| Fonte | A che cosa serve | Utilità |
|---|---|---|
| https://fanoframework.github.io/ | Fano Framework: applicazioni web in Free Pascal con controller, rotte, middleware, contenitore di dipendenze (licenza MIT). Lette: avvio, rotte, middleware, viste, sessioni, CSRF, distribuzione | Media: impostazione diversa (codice compilato, non pagine) e modelli con sola sostituzione `[[nome]]`; utile come elenco di funzioni che a noi mancano |
| https://fastplaz.com/ · https://github.com/fastplaz/fastplaz | FastPlaz: applicazioni web in Free Pascal, un programma compilato che fa da server HTTP o da CGI; controller, modelli (`TSimpleModel`), temi con segnaposto `[$nome]` e cache delle pagine; molte integrazioni (Telegram, OpenAI, Redis…). Attivo (ultimo commit novembre 2026). Il file di licenza contiene solo una nota di copyright: **non prendere codice**. Letti: sito, README, README dei modelli e dei temi | Bassa-media: come Fano è codice compilato, non pagine; idee utili: cache dell'output, modalità CGI, sessioni nella base |
| `/usr/share/fpcsrc/rtl/objpas/typinfo.pp` | Informazioni di tipo: `TIntfMethodTable`, `TIntfMethodEntry`, `TVmtMethodParam`, `GetPropList` | Alta per `pspbean`: dice che cosa FPC 3.2 conserva di metodi e proprietà |
| `/usr/share/fpcsrc/packages/fcl-web/src/base` | Sorgenti di fcl-web: `httpdefs.pp` (richiesta, risposta, cookie, upload), `fphttpserver.pp` (server HTTP), `custfcgi.pp` (FastCGI), `httpprotocol.pp` (nomi delle intestazioni). | **Essenziale.** La documentazione non basta: i difetti aggirati sono stati trovati tutti leggendo qui. |
| `/usr/share/fpcsrc/packages/fcl-db/src/sqldb` | Sorgenti di SQLdb: `sqldb.pp`, `postgres/pqconnection.pp`, `mysql/mysqlconn.inc`, `sqlite/`. | **Essenziale** prima di toccare `src/pspdb.pas` (tipi dei parametri, codifiche, opzioni di connessione). |
| `/usr/share/fpcsrc/packages/mysql/src/mysql.inc`, `packages/postgres/src/postgres3dyn.pp` | Caricamento delle librerie client e loro nomi. | Utile se una libreria non si carica. |

## L'idea e i precedenti

| Fonte | A che cosa serve | Utilità |
|---|---|---|
| https://www.yanniel.info/2011/12/pascal-server-pages-script.html | L'articolo da cui parte l'idea (2011): prova di concetto per Delphi XE2 e Web Broker, un blocco compilato alla volta, pagina ricompilata a ogni richiesta. | Solo storica. I sorgenti sono senza licenza: non si riusano. |
| https://lists.freepascal.org/pipermail/fpc-pascal/2014-December/043259.html | Il manutentore di Brook spiega perché Brook Server Pages (su Pascal Script) si fermò: una perdita di memoria dell'interprete. | Solo storica: la perdita non si ripresenta (verificato con `heaptrc`). |
| https://github.com/risoflora/brookfreepascal (sezione «Alternatives») | Elenco di framework web per FPC: Brook framework, mORMot, Free Spider, fcl-web. | Free Spider ha unità per moduli e tabelle (`spiderform`, `spidertable`) ma README vuoto e nessuna licenza: solo idee. |
| https://wiki.freepascal.org/fcl-json | `fpjson`, `fpjsonrtti`: la libreria JSON di FPC, usata da `pspjson`. | `TJSONStreamer.ObjectToJSON` per le proprietà published; `FormatJSON` con `foSkipWhiteSpace` per il testo compatto. |
| https://www.rfc-editor.org/rfc/rfc8018 e https://www.rfc-editor.org/rfc/rfc6070 | PBKDF2 e i suoi vettori di prova con HMAC-SHA1, per `psppassword`. | Due vettori dell'RFC 6070 sono nei test. |
| https://gitlab.com/freepascal.org/fpc/source/-/tree/main/packages/fcl-image/src | Sorgenti di fcl-image nel ramo di sviluppo (3.3.1): lettori e scrittori WebP, immagini compatte, EXIF. | Da qui vengono i file di `src/fpc-webp/`. |
| https://github.com/ikelaiah/simplejson-fp | JSON per FPC 3.2.2+, MIT, senza dipendenze. | Scartata: «in sviluppo», niente oggetti via RTTI; `fpjson` è già in FPC. |
| Powtils/PWU, Fano, mORMot 2, DWScript | Alternative guardate: CGI compilati, viste compilate, solo Mustache, solo Delphi. | Nessuna fa pagine interpretate su FPC: non serve tornarci. |
| https://github.com/graemeg/PasBuild | Strumento di build alla Maven per FPC e Blaise (`project.xml`, `src/main/pascal`), BSD-3. Programmi pronti nelle release. | Provato l'1.11.1 su una copia della bottega: compila senza correzioni (vedi `HISTORY.md`, 2026-12-09). |
| https://github.com/graemeg/blaise | Compilatore Object Pascal nuovo, Apache-2.0: un solo dialetto, ARC, stringhe UTF-8, fibre, un server HTTP/1.1 minimo nella libreria. | In uso: `blaise/` è compilato con un commit del ramo principale (`blaise/toolchain.version`); difetti segnalati nella issue 280. |
| https://github.com/graemeg/blaise-microservice-demo | Microservizio in Blaise su fibre (`aggregator.pas`, `loadgen.pas`), BSD-3. | Da cui partire per il passo su Blaise. |
| https://aiosmtpd.aio-libs.org/ | Server SMTP in Python, per provare la posta in locale contro un'implementazione vera. | Installato in `~/.cache/psp/smtp/venv`, con `server.py` che salva le lettere in una cartella. |

## Il progetto

| Fonte | A che cosa serve |
|---|---|
| https://docs.spring.io/spring-framework/reference/web/webmvc.html | Spring Web MVC: modello per controller, nomi logici delle viste, metodi per verbo HTTP. Confronto voce per voce in `OGGETTI.md`. Utile. Da leggere più avanti: accesso ai dati (Spring DAO) e Hibernate. |
| https://github.com/francescotinti/pascal-server-pages | Repository (pubblico dal 2026-12-08) e integrazione continua (`gh run list`, `gh run watch`). |
