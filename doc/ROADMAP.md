# Roadmap

Dal prototipo a un server di pagine Pascal utilizzabile in produzione. Le fasi sono in ordine di
priorità; dentro ogni fase, le voci in ordine di esecuzione. Stato: ✅ fatto · 🔜 prossimo · ⬜ da fare.

Dal 2026-12-13 il progetto è la versione per Blaise, compilata con PasBuild; quella per Free Pascal, con cui
è nato, sta sul ramo `fpc`. Le fasi da 0 a 5 raccontano il cammino fatto su Free Pascal: ciò che elencano c'è
anche nella versione attuale, salvo le voci segnate «ramo `fpc`».

## Fase 0 — Fattibilità ✅
- ✅ Pascal Script compila e gira con FPC 3.2.3 su Linux x86-64 (con una patch di 3 righe). (ramo `fpc`)
- ✅ Nessuna perdita di memoria su esecuzioni ripetute.
- ✅ Server fcl-web minimo. (ramo `fpc`)

## Fase 1 — Nucleo ✅
- ✅ Traduttore `.psp` → un solo script, con mappa delle posizioni.
- ✅ Cache del bytecode, invalidata quando il file cambia.
- ✅ Errori con file, riga e colonna della pagina.
- ✅ Oggetti `Request`, `Response`, `Server`, `Session` in stile ASP.
- ✅ Limiti di tempo, memoria e output per esecuzione.
- ✅ Canonicalizzazione dei percorsi, collegamenti simbolici compresi.

## Fase 2 — Robustezza e sicurezza ✅
- ✅ Tetto al numero di sessioni e alla dimensione dei dati di ciascuna.
- ✅ Tetto alla dimensione della richiesta e al numero di campi (413). Il corpo è comunque già letto dal
  server incorporato: il tetto vero va nel proxy (fase 4).
- ✅ Tetto alla cache del bytecode (numero di pagine).
- ✅ Protezione CSRF: `Session.CsrfToken` e `Session.CheckCsrf`.
- ✅ Cookie con `Secure` dietro proxy HTTPS (`--trust-proxy`).
- ✅ `Session.Regenerate`.
- ✅ Riga e colonna anche negli errori di limite.
- ✅ Compilazione concorrente provata: lock globale spento.
- ✅ Allocatore della libc (`cmem`) al posto del gestore di memoria di FPC. (ramo `fpc`)
- ✅ `heaptrc` sull'intero server: 0 blocchi non liberati. Carico di 30 minuti (36,6 milioni di richieste):
  superato, dopo aver corretto la memoria trattenuta dalla libc.
- ✅ Carico di due ore (118 milioni di richieste, memoria ferma a 33 MB). ⬜ Ripeterlo più a lungo sul
  programma attuale, con upload, `Flush` e una base PostgreSQL o MySQL.
- ✅ Registro delle richieste e degli errori su file (`--log`).
- ⬜ Rotazione del registro (oggi si affida a `logrotate` con `copytruncate`).

## Fase 3 — Compatibilità con ASP (il grosso è fatto)
- ✅ Inclusione di una pagina in un'altra (`<!--#include file="…"-->` e `virtual`), con posizioni degli errori corrette
  attraverso i file e invalidazione della cache quando cambia un file incluso.
- ✅ `Response.Finish` (il `Response.End` di ASP), `Response.Expires`.
- ⬜ `Response.Flush` (c'era nella versione per Free Pascal, ramo `fpc`; qui la pagina arriva tutta insieme): se
  servirà. ⬜ `Response.Buffer`.
- ✅ Tetto alla lunghezza di un testo (8 MB): un testo che raddoppia senza fine non porta più il server a 3 GB.
  ⬜ Tetto alla memoria complessiva di una pagina.
- ✅ Cookie con scadenza e `HttpOnly`: `Response.SetCookie`. ⬜ Percorso e dominio.
- ✅ `Server.URLDecode`. ⬜ `Server.MapPath` (serve solo quando ci sarà accesso ai file, fase 5).
- ✅ `Application['n']`: valori condivisi fra tutte le richieste, con `Lock`/`Unlock` e tetto di 1 MB.
- ✅ `Session.Timeout`. ✅ Valori di sessione e di `Application` non stringa (interi, reali, booleani).
- ✅ Valori ripetuti in query string e form: `Request.QueryCount/QueryItem`, `FormCount/FormItem`.
- ⏸ Direttive di pagina `<%@ … %>`: non servono finché linguaggio e codifica sono fissi (Pascal, UTF-8).
- ✅ Equivalente di `global.asa` per l'avvio dell'applicazione: `global.psp`. ⬜ Codice all'avvio di ogni
  sessione.
- ✅ Funzioni di utilità: formattazione di numeri, stringhe UTF-8. ✅ Date e ore coi tipi di Blaise (`TDate`,
  `TTime`, `TDateTime`, `TDuration`, `TInstant`) al posto dei numeri reali di Free Pascal; ✅ gli stessi tipi
  nella libreria `basedb` (`BindDate`, `AsDate` e simili), `DB.FieldInstant`, le date negli oggetti del sito
  (`pspbean`) e nei DAO di bottega e scheletro.

## Fase 4 — Servire un sito vero
- ✅ File statici con elenco esplicito di tipi MIME, `Last-Modified`/304, niente file nascosti.
- ✅ Dietro nginx: `pspd` con proxy HTTP; esempi in `deploy/`. (`pspfcgi`, FastCGI: ramo `fpc`.) ⬜ Apache.
- ✅ File di configurazione `.ini` (`--config`).
- ✅ Pagine d'errore del sito: `404.psp`, `500.psp`.
- ✅ Upload di file (`multipart/form-data`): `Request.SaveFile` in una cartella fuori dalla radice
  (`--uploads`), e `Response.SendFile` per rimandarli al browser. ⬜ Cancellarli ed elencarli.
- ✅ Arresto ordinato (SIGTERM), unità systemd con utente senza privilegi (`deploy/psp.service`).
- ⬜ Socket Unix al posto della porta TCP locale.
- ✅ Sessioni su file (`--sessions`), per sopravvivere al riavvio.

## Fase 5 — Dati
- ✅ SQLite dalle pagine (oggetto `DB`), **solo** con query parametrizzate e con basi definite nella
  configurazione del server, mai nella pagina.
- ✅ PostgreSQL e MySQL/MariaDB (`--db=nome=postgres://…` o `mysql://…`), con riuso delle connessioni e
  interruzione delle query lente. ✅ Libreria client di Oracle, TLS (`?tls=`) e socket Unix
  (`?socket=`) verso la base. ⬜ Certificati client.
- ✅ Interruzione di una query lenta anche su SQLite. ⬜ Basi in sola lettura.
- ⬜ Lettura di file di dati in una cartella dedicata, sotto controllo del server.
- ⬜ Chiamate HTTP in uscita verso un elenco di host ammessi (da valutare se serve).

## Fase 6 — Distribuzione e strumenti
- ✅ Repository git (GitHub, pubblico dal 2026-12-08), licenza MIT.
- ✅ Sorgente di Pascal Script: clone al commit `20c4c18` con patch (copia di Lazarus come riferimento).
- ⬜ (ramo `fpc`) Seguire le pull request #313 e #324 di `remobjects/pascalscript`: quando entrano,
  aggiornare il commit fissato e togliere la patch.
- ✅ Build riproducibile (`./build.sh`, strumenti alle versioni di `toolchain.version`) e integrazione continua
  (GitHub Actions).
- ✅ Manuale per chi scrive pagine: `doc/MANUALE.md`.
- ✅ Oggetti Pascal del sito nelle pagine con una riga (`pspbean`, `doc/OGGETTI.md`, `examples/negozio`).
- ✅ Oggetti del sito: accesso a richiesta e basi di dati, oggetti che restituiscono oggetti (`AddClass`).
- ✅ Primo sito vero: `examples/emporio`, negozio completo dal catalogo all'ordine, con prova automatica
  (`./build.sh livetest`, anche in integrazione continua).
- ✅ Token dei moduli senza sessione sul server (cookie `PSPCSRF` più firma).
- ✅ Più istruzioni SQL aperte insieme (`DB.Query`), ultimo id inserito (`DB.LastId`), importi e numeri con
  la virgola, valori casuali, controlli dei campi, posta (`Server.SendMail`).
- ✅ Indirizzi con parametri (`Server.Route`) e codice comune a tutte le pagine (`before.psp`).
- ✅ Indirizzi fatti col nome (`UrlSlug`, `Response.RedirectPermanent`; nell'emporio `/giardino/cesoie-da-potatura`).
- ✅ Controller compilati davanti alle pagine («Model 2»): `TPspController`, `PspBeans.AddController`;
  `examples/bottega` è l'emporio rifatto così, con le sue prove dal vivo.
- ✅ Da Spring MVC: viste per nome in una cartella fuori dalla radice (`--views`, come `/WEB-INF/views`),
  `Get`/`Post` nel controller con 405 per il resto, token dei moduli obbligatorio nei POST; bottega
  riordinata in `models/`, `dao/`, `controllers/`, `views/`, una classe per file (le query solo nei DAO).
- ✅ Da Spring MVC, il resto (tabella di confronto in `OGGETTI.md`): intercettori (`TPspInterceptor`),
  moduli con validazione (`TPspForm`), valori «flash», risposte JSON (`pspjson`), gestione
  comune delle eccezioni (`OnError`).
- ✅ Da Spring DAO: `TPspDao` con mappatura riga → oggetto (`MapRow`), transazioni (`InTransaction`),
  eccezioni uniformi (`EPspDataError`, `EPspDuplicateKey`).
- ✅ Controller: posta e file caricati (`SendMail`, `FileCount`… `SaveFile`), componente tabella sul modello
  di DisplayTag (`TPspTable`: colonne, ordinamento, pagine; nella bottega `/listino`).
- ✅ Area riservata della bottega (`/admin`: accesso, ordini, prodotti, foto) e ciò che le serviva nel
  motore: intercettori legati a un indirizzo (`AddInterceptorFor`), parole d'ordine (`PasswordHash`,
  `PasswordCheck`), `RenewSession`, file caricati dal controller (`UploadExists`, `DeleteUpload`,
  `SendFile`) e, nelle pagine, `Server.DeleteUpload`, `UploadCount`, `UploadName`.
- ✅ Limite ai tentativi (`Server.RateLimit`, nei controller `RateLimit`), usato dall'accesso della bottega;
  con `--trust-proxy` `REMOTE_ADDR` è il visitatore e non il proxy.
- ✅ File caricati: tipo vero dal contenuto (`FileKind`), misure, e foto ridotte e riscritte in più misure
  (`SaveImage`: JPEG, PNG, GIF, WebP in ingresso; orientamento applicato, metadati tolti). La bottega salva
  miniatura, media e grande.
- ✅ Ritaglio al centro (`SaveImageCropped`) e misure rifatte da un file già salvato (`Server.ResizeUpload`):
  la bottega tiene l'originale e rifà miniature e misure quando serve.
- ⬜ Immagini, se servirà: punto d'interesse per il ritaglio, scrittura WebP, profili di colore,
  HEIC/AVIF.
- ✅ Bottega, catalogo dall'amministrazione: prodotti nuovi, «in vendita» al posto della cancellazione,
  categorie (creare, rinominare, riordinare, togliere se vuote), fino a otto foto per prodotto con ordine.
- ⬜ Catalogo, il resto: offerte e caratteristiche dall'amministrazione, varianti (taglie, colori), importazione.
- ✅ Bottega: più utenti nella base, con ruoli (amministratore, catalogo, ordini), gestione da `/admin/utenti`,
  cambio della propria parola; il primo amministratore nasce dall'ambiente.
- ✅ Bottega: registro delle azioni dell'area riservata (`/admin/registro`).
- ✅ Bottega: recupero della parola per posta, con `Server.RandomToken` e `Server.TokenHash` nel motore; un
  cambio di parola chiude le altre sessioni.
- ✅ Scheletro di progetto (`examples/scheletro/`) da cui partire per un sito con controller e viste.
- ✅ PasBuild per tutto il progetto (2026-12-13): aggregatore a moduli (`motore`, `pspd`, `tools/pspbeans`, i siti),
  test e prove da lì; il motore si installa come libreria (`./build.sh install -m psp`) e un sito fuori dal
  repository lo dichiara come dipendenza (`examples/scheletro/README.md`). ⬜ Pubblicarlo sul registro PasBuild.
- ✅ Versione per Blaise, con un interprete suo, uno strato HTTP suo e i dati sopra `basedb`: dal 2026-12-13 è il
  progetto (`main`). Prima di diventarlo ha dato le stesse risposte della versione per Free Pascal sulle pagine di
  prova, sull'emporio, sullo scheletro e sulla bottega: quelle risposte sono registrate in `tests/attese` e
  `./build.sh snapshot` (`server.snapshots.pas`) le pretende a ogni modifica. Difetti di Blaise aggirati e ciò che manca: `doc/TECNICO.md`;
  segnalati a chi mantiene Blaise (https://github.com/graemeg/blaise/issues/280, 2026-12-09). Compilata con Blaise
  v0.17.0 (la release, fissata in `toolchain.version` dal 2026-12-23; l'autore vi ha corretto i difetti
  segnalati). I rimedi si tolgono uno alla volta, misurando.
- ✅ Driver delle basi di dati in una libreria a sé, `basedb` (https://github.com/francescotinti/basedb): il
  motore la usa al commit fissato (`doc/ESTRAZIONE_DB.md`). ⬜ Registro PasBuild.
- ✅ Classi dichiarate nelle pagine (`type T = class`).
  Fatte le classi di base (campi, metodi, costruttori) e l'ereditarietà (`virtual`, `override`, `inherited`,
  `is`), proprietà e visibilità, le interfacce (`interface`, `class(Base, I)`), e un sito che le usa nelle viste (`examples/bottega`). Gli oggetti si conservano in `Session` e `Application`, serializzati.
- ✅ Dispatcher dei controller sul modello di `DispatcherServlet`, provato nella bottega
  (piano del 2026-12-12 in quattro tappe). Fatte la 1, il dispatcher è un pezzo a sé e sostituibile
  (`pspdispatch.pas`), la 2, più azioni per controller (`AddAction`), la 3, i parametri delle azioni riempiti dalla
  richiesta, e la 4, errori e 404 in un punto solo (`SetErrorHandler`). Secondo piano, tre tappe: ✅ A, pagina
  del sito anche per 405 e pagine fallite; ✅ B, un oggetto intero come argomento; ✅ C, prodotti e utenti
  dell'area riservata della bottega alle azioni.
- ⬜ Emerso dall'area riservata: secondo
  fattore; antivirus sui file che non sono immagini (un servizio esterno, dal programma ospite).
- **Autenticazione nel motore** (piano approvato il 2026-12-21, quattro tappe). ✅ A1: chi è entrato
  (`pspauth.pas`, `TPspAuth`: accesso con nome e parola nella sessione, limite ai tentativi, versione
  dell'utente). ✅ A2: le regole nel file del sito (`<protect path role login except>`, applicate dal
  dispatcher; 403 dalla classe degli errori; la sessione non vale sugli indirizzi API). ✅ A3: i token personali per
  le API (opachi, revocabili, con ambito e scadenza; `<protect … methods scope>`). ✅ A4: la bottega sopra il motore
  (`TAccesso`; token dal profilo; `/api/prodotti` con una regola al posto della chiave fissa; registro). Secondo piano (approvato il 2026-12-21): ✅ B1 le regole anche per pagine e file della radice; ✅ B2
  ritorno all'indirizzo chiesto; ✅ B3 limite e pulizia dei token; ✅ B5 valori monouso nella base e token dei moduli di un invio solo; ✅ B4 token mostrato dopo
  un rimando; ✅ B6 sessioni nella base di dati e in Redis; ✅ secondo fattore (TOTP: codici a tempo, codici di riserva; nella bottega obbligatorio per gli amministratori, facoltativo per gli altri; codice QR da `pspqr.pas`); OpenID Connect come
  cliente: ✅ C1 nel motore (`pspoidc.pas`, `pspjwt.pas`, `TPspAuth.LoginExternal`), ✅ C2 nella bottega («Entra con…», solo per chi è già un utente, col secondo fattore); la libreria `authdb` (https://github.com/francescotinti/authdb): ✅ L1 parole d'ordine, codici a tempo, JWT in lettura e cliente OpenID Connect, col motore sopra di lei; ✅ L2 i depositi nella base (token, monouso, secondo fattore), provati su SQLite, PostgreSQL, MariaDB e MySQL. Se servirà: «ricordami». Non si farà: emettere JWT.
- ✅ **REST** (piano approvato il 2026-12-20, cinque tappe). ✅ R1: il corpo JSON di una richiesta
  riempie gli argomenti delle azioni e gli oggetti `TPspRequestData`, e le pagine lo leggono con
  `Request.Form`. ✅ R2: risposte (`Created`, `NoContent`, `Conflict`, `Unprocessable`, `Fail`) ed errori in JSON
  (`application/problem+json`) a chi parla JSON. ✅ R3 con R1bis: proprietà che sono oggetti e liste di oggetti
  (`TList<TClasse>`), riempite dal JSON annidato e scritte da `PspJsonOf`; `PspJsonPage` per le pagine di un elenco. ✅ R4: indirizzi `api="true"` nel file del sito (senza token dei moduli, 415 ai corpi da
  modulo, errori sempre JSON), `BearerToken`, `SecretMatches`, `Unauthorized` per l'intercettore del sito
  (solo il meccanismo), `<cors>`. ✅ R5: `/api/prodotti` nella bottega, con la guardia della chiave. Dopo: OpenAPI dal generatore, `Accept`, versioni.
- ✅ **Migrazioni in Pascal e libreria `migrationsdb`** (piano del 2026-12-20). ✅ P1: passi compilati
  (`TPspMigrationStep`). ✅ P2: file `.psp` eseguiti dall'interprete nella transazione della migrazione. ✅ L1: la libreria `migrationsdb`
  (https://github.com/francescotinti/migrationsdb, 15 test, tre server). ✅ L2: il motore la usa
  (`toolchain.version`), `pspmigrate.pas` ridotto a ciò che è delle pagine.
- ✅ **Migrazioni dello schema**: ✅ M1, il motore (`pspmigrate.pas`): file SQL numerati, tabella
  `psp_migrations`, un file per transazione, all'avvio (`--migrations`, `--no-migrate`, `--migrate-status`),
  `run-if-zero`; spunto da openutils-dbmigration (`FONTI.md`). ✅ M2: `<migrations>` nel file del sito; bottega (otto file) e scheletro sulle migrazioni, le basi
  nate prima comprese.
- ⬜ Ciò che resta di quel mondo, se servirà: esportazione della tabella (CSV).
- **ORM** (piano approvato il 2026-12-25; idee da openutils-bshd5, mai il codice; nel motore, `psporm.pas`; forma a DAO):
  ✅ O1 mappatura e operazioni per chiave (`TPspEntityDao`, metodo `Mapping` e `<entity>`, `EmptyIsNull`, controllo all'avvio);
  ✅ O2 ricerca per esempio (`TPspExample`: «contiene», senza badare a maiuscole, proprietà escluse, criteri aggiunti; zero e vuoto = non filtrare), ordinamento, pezzi e pagine per `TPspTable` (`FindForTable`);
  ✅ O3 associazioni (`Reference`, `Children`; `LoadReference`, `LoadChildren` e le due per un elenco intero con una lettura sola), caricate solo quando il DAO lo chiede;
  ✅ O4 la bottega sul DAO generico, in parte: categorie (`TCategoriaDao`) ed elenco degli errori dell'area (`TAppLogDao`); documenti e confronto con Spring. Non spostati, da decidere (`DA_DECIDERE.md`): utenti (l'impronta della parola d'ordine non è published) e prodotti (letture con unioni e prezzo calcolato).
- **Un piccolo Hibernate in Pascal** (obiettivo dell'utente, 2026-12-26; tappe H1–H6 approvate in quest'ordine, ognuna col suo piano da approvare). Il DAO generico O1–O4 è il primo pezzo. Blaise non ha riflessione né proxy: ciò che Hibernate fa a runtime qui lo scrive il generatore.
  ✅ H1 proprietà conservate ma non mostrate (il generatore descrive all'ORM anche ciò che non è published): sblocca `TUtente`. ✅ H1a generatore e motore; ✅ H1b l'ORM le usa, con `<id>`, `<property>` e `auto="false"` alla maniera dei file hbm; ✅ H1c gli utenti della bottega mappati in XML (letture e creazione; le scritture di una colonna aspettano H2 e H4);
  ✅ H2 la sessione (✅ H2a identità: `Find`, `Require`, `Query`, `Refresh`, `Evict`; ✅ H2b scrittura: `Flush` delle sole colonne cambiate, `Persist`, `Remove`, la fine di `InTransaction`; ✅ H2c cascata (`cascade`, `orphans`, oggetti e liste `public` come legami); ✅ H2d la bottega: utenti, scambio delle categorie e caratteristiche dei prodotti dalla sessione): stesso oggetto per la stessa riga in una richiesta, scrittura al commit di ciò che è cambiato, cascata;
  ✅ H3 criteri e ordine attraverso i legami, dentro `pasbernate`: ✅ H3a `WhereText('Categoria.Nome', …)` e `OrderBy('Categoria.Nome')` (una `left join`, un legame solo; era la O5); ✅ H3b `Fetch('Categoria')`: l'oggetto legato letto con la riga, nella stessa istruzione; ✅ H3c «o» (`AnyOf`: un gruppo di alternative) e proiezioni (`CountBy`, `SumOf`, `SumFloatOf`); ✅ H3d l'elenco dei prodotti dell'area della bottega sull'ORM (`TProdottoRiga`, `TProdottoRigaDao`; `SortProperty` nel DAO generico);
  ✅ H4 (2026-12-26), dentro `pasbernate`: ✅ H4a versioni (blocco ottimistico: `Version`, `<version>`, `EPspStale`; nella bottega la scheda di una categoria); ✅ H4b entità di sola lettura (`ReadOnly`, `mutable="false"`; `TProdottoRiga`) e Boolean conservati come testo (`BooleanAs`, `true`/`false` su `<property>`); ✅ H4c molti a molti (`ManyToMany`, `<many-to-many>`: la tabella di mezzo non ha una classe, la sessione ne aggiunge e toglie le righe; nella bottega le etichette dei prodotti); ✅ H4d caricamento su richiesta nella forma che Blaise permette (`Need`: solo se manca, per tutti gli oggetti della stessa ricerca in una lettura);
  ✅ H5 un linguaggio di query alla HQL, piano approvato il 2026-12-26, dentro `pasbernate`: ✅ H5a il nucleo (`Dao.CreateQuery('from TBook b where … order by …')`: percorsi attraverso i legami, parametri per nome, testi fra apici legati come parametri, pagine, `First`, `Count`, errori con la colonna); ✅ H5b `join`, `join fetch`, `with`, criteri attraverso una lista con `select distinct`, `is empty`, `size()`; ✅ H5c `select` di valori, `count`/`sum`/`min`/`max`/`avg`, `group by`, `having` (`Rows`, `TPspRow`), e `join fetch` anche su una lista; ✅ H5d motore (testi italiani, `TPspEntityDao.CreateQuery`, query con un nome nel file del sito) e bottega (la pagina dei prodotti con un'etichetta); ✅ H5e la sessione come porta, alla maniera di Hibernate (`PspEntitySession(Db())`, `Dao.Session()`: `CreateQuery` su qualunque classe, `Get`, `Persist`, `Remove`, `Flush`; chiesta dall'utente il 2026-12-27);
  ✅ H6 lo schema dalle classi, accanto alle migrazioni: ✅ H6a le istruzioni `create table` dalle classi mappate, per le tre basi (`OrmSchemaScript` nella libreria, `PspSchemaScript` nel motore: le scrive, non le esegue); ✅ H6b il confronto con la base all'avvio (`validate`): tutte le mancanze insieme, tabelle, colonne e tabelle di mezzo; ✅ H6c `--schema=NOME`: la bozza di ciò che manca (`create table`, `alter table … add column`, indici), scritta e mai applicata; ✅ H6d lunghezze e vincoli nella mappatura (ripresa il 2027-01-01, tappe D1–D3): ✅ D1 nella libreria (`Length`, `NotNull`, `Unique`, `ForeignKey`; lo schema e la bozza li scrivono per le tre basi); ✅ D2 nel motore (`length`, `not-null`, `unique`, `foreign-key` nel file del sito; testi italiani); ✅ D3 la bottega (i vincoli che le tre cartelle di migrazioni hanno tutte; la prova confronta la bozza con la base).
  **Il linguaggio di query verso HQL** (utente, 2027-01-01; confronto con la guida 7.4.18): ✅ L1 liste come parametro, `on`, Boolean come condizione, `ilike`, `nulls first/last`, `limit` nel testo; ✅ L2 `case` e funzioni; ✅ L3 oggetti nella `select`, più classi, `right join`; ✅ L4 `update` e `delete` con `Execute`; ✅ L5 `union`, `intersect`, `except`, tuple, sottoquery complete; ✅ nel motore (`TPspEntityQuery`, testi italiani) e nella bottega (le scritture rimaste a mano); ✅ il percorso col punto è una `inner join` come in HQL (anche nei criteri del DAO, con `LeftJoin` per tenere le righe); ✅ liste lunghe in `basedb`; ⬜ L6 tabelle derivate e CTE, ⬜ L7 funzioni finestra: da decidere.
  **I prodotti della bottega sull'ORM** (approvato il 2026-12-27, tappe P1–P5): ✅ P1 proprietà calcolate (`Formula`, `<formula>`: la `@Formula` di Hibernate, coi parametri dati una volta per richiesta); ✅ P2 un filtro fisso sulla classe (`Where`, `<where>`: la `@Where` di Hibernate, scritto col linguaggio di query e controllato all'avvio); ✅ P3 le letture del negozio; ✅ P4 le scritture; ✅ P5 pulizia (`TProdottoRiga`, la pagina dell'etichetta).
  **Transazioni e ordini della bottega sull'ORM** (approvato il 2026-12-27): ✅ T1 creare e salvare un prodotto in una transazione; ✅ T2 `InTransaction` annidata si unisce a quella aperta, e il modulo del prodotto si salva in una sola; ✅ O1 letture degli ordini (`TOrdine`, `TRigaOrdine`); ✅ O2 scritture degli ordini (cascata sulle righe; le giacenze restano una update scritta); ✅ O3 tariffe (`paesi` resta SQL scritto: chiave di testo). Restano SQL scritto `PiuVenduti` e `RiscriviIndirizzi`.
  **Istruzioni preparate tenute da parte** (approvato il 2026-12-28): ✅ S0 le connessioni SQLite restano fra le pagine; ✅ S1 la cache nella libreria `basedb` (SQLite, `StatementCache`); ✅ S2 accesa nel motore e misurata (`--statement-cache`); ✅ S3 nuovo profilo (preparare sparito; `DB.Param` senza la ricerca dei nomi); ✅ S4 MySQL e MariaDB; ✅ S5 PostgreSQL (con `libpq`).
  **Cliente PostgreSQL in puro Pascal** (piano del 2026-12-28): ✅ G0 misura e prototipo (alla pari con `libpq`; il guadagno sono le istruzioni preparate); prova delle fibre anticipata (2026-12-28): con 24 thread vanno la metà, vincono solo con pochi thread; una correzione dello scheduler provata su una copia di Blaise le porta a 2,4 volte il socket che blocca con 4 thread e all'88–94% con 24 (proposta inviata all'autore il 2026-12-29: issue 300 di `graemeg/blaise`). G1 il cuore del protocollo; G2 istruzioni con parametri; G3 TLS, socket Unix, tempi massimi; G4 istruzioni tenute da parte; G5 fibre; G6 nel motore: ferme, da decidere dopo la prova.
  Per ultime, se serviranno: chiavi composte, ereditarietà. L'ORM va in una libreria sua, `pasbernate` (utente, 2026-12-26; repository `francescotinti/pasbernate`), prima di H3: ✅ E1 il nucleo separato dal motore dentro questo repository (`ormcore`, `ormmeta`; `psporm` strato sopra); ✅ E2 il repository coi test sulle tre basi (10 test; messaggi in inglese con codice e parti; `TOrmBasedb`, la porta sopra `basedb`); ✅ E3 il generatore dei descrittori (`pasbernate.generator`, il programma `pasbernate-descriptors`, col plugin `pasbuild-generate`; 14 test); ✅ E4 il motore sopra la libreria (la copia nel motore non c'è più; i messaggi tornano in italiano da `TPspOrmTexts`). H3 nasce nella libreria: a condizioni e ordine attraverso un legame, b `Fetch`, c «o» e proiezioni, d i prodotti della bottega.
- ✅ SEO, il resto: `--public-url` e `Server.PublicUrl`; `sitemap.xml`, `robots.txt` e indirizzi ufficiali
  assoluti in emporio e bottega.
- ⬜ Posta: autenticazione e TLS verso un relay remoto, messaggi HTML, limite per visitatore.
- ✅ Iniezione delle dipendenze alla Spring: il file del sito in XML (`--context=FILE`), con DAO e servizi
  consegnati alle proprietà published (`ref`, `value`, autowire per tipo), durata `request` o `singleton`.
  Bottega e scheletro sono sul file (`context.xml` al posto di `siteconfig.pas`, DAO iniettati).
  ⬜ Se servirà: interfacce come tipo di una proprietà.
- ⬜ Idee da Fano Framework (`FONTI.md`), da decidere: risposte JSON, token CSRF monouso, limite di richieste
  per visitatore, sessioni in cookie cifrato o nella base dati.
- ⬜ Idee da FastPlaz (`FONTI.md`), da decidere: pagine servite da una copia già pronta per N secondi (cache
  dell'output), lo stesso programma anche come CGI per l'hosting condiviso, sessioni nella base dati,
  riavvio dopo N richieste. Già presenti da noi: token dei moduli, cookie protetti, arresto ordinato.
- ⬜ Altre piattaforme: Linux ARM64, Windows, macOS (l'interprete ha percorsi di chiamata diversi per CPU).
- ✅ Supporto dei file `.psp` nel plugin Active Mind Object Pascal per IntelliJ: già implementato nel plugin
  (comunicato dall'utente il 2026-12-07; non verificato da questo progetto).

- **Ciò che manca rispetto a un framework del 2026** (elenco fatto il 2026-12-22, ordine approvato dall'utente;
  ogni voce va pianificata a tappe quando ci si arriva). Prima i **registri**, in una libreria a sé ispirata a
  log4j (`logkit`, https://github.com/francescotinti/logkit): ✅ G1 logger, livelli, appender, layout a
  modello; ✅ G2 file che ruotano, JSON, contesto, configurazione `.properties`; ✅ G3 il motore sopra la
  libreria (`psplog.pas`: logger `psp.…`, `--log-config`, `--log-level`, `X-Request-Id`, SIGHUP);
  ✅ G4 l'oggetto `Log` nelle pagine (`Log.Info`, un logger per pagina), `Request.Id`, `LogInfo` negli oggetti
  del sito (un logger per classe), la bottega che li usa.
  Secondo piano dei registri (approvato il 2026-12-22, con le idee di openutils-log4j): ✅ H1 `filePattern`
  (cartella e nome dei file messi da parte, periodo dal modello); ✅ H2 appender asincrono (`Async`: coda limitata, un thread suo, attesa o scarto contato, coda scritta all'arresto); ✅ H3 posta per
  gli errori (appender `SMTP`: oggetto da modello, righe precedenti, errori ripetuti riassunti), sopra la posta com'è; ✅ H4 pagina dei logger
  (elenco e cambio di livello dal vivo, solo amministratori; il cambio vale fino alla rilettura del file:
  `PspLogLoggers`, `PspLogSetLevel`, `/admin/logger` nella bottega).
  ✅ H5 compressione dei file messi da parte (`filePattern` che finisce in `.gz`, col Deflate della libreria di Blaise, in un thread suo).
  Terzo piano dei registri (approvato il 2026-12-22: gli appender di rete e di base di dati di log4j, prima
  della posta): ✅ K1 `Socket` (TCP e UDP); ✅ K2 `Syslog` (RFC 5424 e BSD); ✅ K3 TLS per i due (OpenSSL se c'è, altrimenti il TLS 1.3 di Blaise); ✅ K4 `Http`
  (anche a blocchi); ✅ K5 `Database` nella libreria (colonne mappate, blocchi, pausa dopo un errore; chi scrive lo dà il
  programma); ✅ K6 `Database` nel motore, sopra `basedb` (`psplogdb.pas`; tabella da una migrazione, nessun `literal`;
  nella bottega `/admin/errori`).
  Prima del resto, deciso il 2026-12-23: **validazione e moduli**, la libreria `validator`
  (https://github.com/francescotinti/validator, sul modello di Apache Commons Validator, a classi) e sopra di lei
  i moduli del motore, con le idee di openutils-spring: ✅ V1 cifre di controllo; ✅ V2 codici (ISBN, IBAN,
  carte); ✅ V3 rete (indirizzi, domini, posta, URL) e primo uso nel motore (`IsEmail`); ✅ V4 valori (numeri, date,
  espressioni regolari); ✅ V5 Italia ed Europa (codice fiscale, partita IVA, IVA europea, CAP, telefono); ✅ V6 regole e messaggi a codice nel motore (`pspvalid.pas`, `TPspForm.Check`); ✅ V7 regole
  dichiarate nella classe o nel file del sito (`psprules.pas`, `Modulo.Validate(Oggetto)`, `<rules>`, `<formats>`); ✅ V8 il blocco del campo nelle viste (`Modulo.Input`, `Select`, `ErrorBox`…); ✅ V9 bottega. Poi i
  plugin di PasBuild (`pasbuild generate` ✅, `livetest` ✅, `snapshot` ✅, `build.sh` e CI sopra di loro ✅: `DA_DECIDERE.md`).
  Poi, in ordine: 1 posta con TLS e autenticazione (libreria `mailkit`): ✅ E1 TLS (`smtps://`, `smtp+starttls://`, `--mail-ca`), ✅ E2 autenticazione (utente in `--mail`, `--mail-password-file`, `PSP_MAIL_PASSWORD`), ✅ E3 prove e siti (aiosmtpd, la bottega attraverso un relay col TLS), ✅ E4 HTML, copie e allegati (`Server.MailHtml`, `MailReplyTo`, `MailCc`, `MailBcc`, `MailAttach`, `MailAttachUpload`); 2 intestazioni di sicurezza: ✅ S1 `X-Frame-Options`, `Referrer-Policy`, `Cross-Origin-Opener-Policy` e `<security>` nel file del sito, ✅ S2 HSTS a richiesta (`<security hsts>`), ✅ S3 `Content-Security-Policy` dichiarata dal sito (`csp`, `csp-report-only`), ✅ S4 scheletro, bottega (`report-only`) e `deploy/`; 3 stato di salute e misure: ✅ M1 la porta di `--status-port` con `/live` e `/ready` (basi, sessioni in Redis, controlli del sito: `TPspHealthCheck`), ✅ M2 l'arresto col 503 (`--stop-delay`, `Retry-After`; chi legge `/ready` e chi no), ✅ M3 le misure (`/metrics` nel formato di Prometheus: richieste per classe, durate a fasce, connessioni, sessioni, basi, posta, memoria), ✅ M4 bottega (`/admin/stato`, il controllo sulla cartella delle foto), `deploy/prometheus.yml`, documenti;
  4 lavori in sottofondo e a orario: ✅ L1 i lavori a orario (`<job>` nel file del sito, `TPspJob`, `--job-workers`; nella bottega la pulizia notturna di `app_logs`), ✅ L2 la coda nella base (`<job queue="true">`, `<job-queue db>`, `Enqueue`, tabella `psp_jobs`, tentativi con attesa crescente), ✅ L3 posta in coda (`SendMailLater`; la bottega conferma così gli ordini) e più programmi sulla stessa base (un lavoro a orario gira in uno solo, tabella `psp_job_runs`), ✅ L4 bottega (pulizie notturne di registro e token, pagina `/admin/lavori` con le righe fallite da rimettere in coda o togliere), misure dei lavori in `/metrics` e controllo `jobs` in `/ready`; 5 cache HTTP e compressione: ✅ C1 validatori e 304 per i file statici e per `SendFile` (`pspcache.pas`), ✅ C2 durate dal file del sito (`<cache path max-age immutable>`) e indirizzi con la versione (`Server.Asset`; la bottega li usa per stile e script), ✅ C3 304 per pagine e controller (`NotModified` nei controller, `<etag path>` nel file del sito), ✅ C4 compressione (gzip in `deploy/nginx.conf`; `--compress` nel server, spenta se non la si chiede);
  ⬜ 6 Argon2id in `authdb` (le impronte vecchie restano valide); ⬜ 7 OpenAPI dal generatore; 8 un cliente
  di prova per i siti (anticipato; modulo `testclient`): ✅ T1 la libreria e lo scheletro, ✅ T2 l'emporio, ✅ T3 la bottega, ✅ T4 il server (`prova.sh` tolto), ✅ T5 le risposte registrate (`confronta.sh` tolto); ⬜ 9 passkey; ⬜ 10 lingue. In parallelo, quando lo si vuole: la bottega su PostgreSQL e
  MySQL, le scritture su SQLite.

- **Verso Spring e Hibernate** (utente, 2026-12-29; il confronto è `CONFRONTO_HIBERNATE_SPRING.md`). Piano
  approvato il 2026-12-29, con le scelte: solo l'attributo (niente XML), `requires-new` come seconda
  propagazione, niente attributo sulle azioni dei controller, `InTransaction` resta.
  ✅ V il progetto vuoto (`examples/starter`: una pagina e un controller `/hello`; `tools/new-site.sh` ne
  fa un sito fuori dal repository in tre passi);
  ✅ TX1 `[Transactional]` sui metodi `virtual` di DAO e servizi: il generatore scrive la sottoclasse che
  apre, conferma o annulla (stesso comportamento di `InTransaction`), e il file del sito crea lei. Un
  oggetto creato a mano sarebbe della classe originale, senza transazione e senza avviso (in Spring: `new`
  al posto dell'iniezione): il generatore lo rifiuta nelle unità che legge, un test lo mostra, la regola è
  in `doc/oggetti/dao.md`;
  ✅ TX2 sola lettura e base nominata (`[Transactional('read-only')]`, `'db=nome'`; nella libreria
  `basedb`: `BeginReadOnly`);
  ✅ TX3 `requires-new` (`TPspDbSession.Suspend` e `Resume`: una seconda connessione alla stessa base
  nella richiesta; su SQLite vale solo finché la transazione di fuori non ha scritto);
  ✅ TX4 la bottega: i quattro DAO passano all'attributo (i campi d'appoggio non ci sono più), e un
  servizio vero, `TProductService`, salva il prodotto dell'area con caratteristiche ed etichette.
  **Il piano è finito.**

- **Chiavi di testo, enumerazioni e convertitori** (piano approvato il 2026-12-30, con le scelte: chiavi
  composte fuori dal piano; la chiave di testo la dà chi crea l'oggetto, non la base; metodi con nome
  proprio accanto a quelli di oggi, `GetByText`…; lo stato dell'ordine resta nella base col testo di
  oggi; il ruolo dell'utente resta un testo).
  ✅ K0 lettura e disegno (`HISTORY.md`); ✅ K1 nella libreria la classe con chiave di testo
  (`GetByText`, `FindByText`…; le pagine del negozio vanno come prima, misurato); ✅ K2 i
  legami verso una classe con chiave di testo (oggetto legato, lista, molti a molti, cascata); ✅ K3 nel motore (`TPspEntityDao` e `TPspEntitySession` coi metodi `…ByText`, `<id>`, testi);
  ✅ K4 la bottega: `TPaese` entità, `TSpedizioneDao` senza SQL, il nome del paese dell'ordine dal legame.
  ✅ C0 lettura (enumerazioni in Blaise e nel generatore); ✅ C1 nella libreria il convertitore di una
  proprietà, con i due pronti per le enumerazioni; ✅ C2 nel generatore e nel motore (proprietà di un tipo enumerato nelle classi del sito: per le pagine il nome; `<property enum>`); ✅ C3 la bottega:
  lo stato dell'ordine.
  ✅ F1 l'annullamento provato dal sito anche per `CreateProduct` e per l'ordine; ✅ F2 l'annullamento
  di `[Transactional]` sui tre server delle basi, nei test del motore; ✅ F3 l'elenco delle «scelte
  mie da confermare» dell'ORM, in domande brevi per l'utente (risposte: sì a tutte, 2026-12-30).
- **Sottoquery nel linguaggio di query** (chieste dall'utente il 2026-12-30): ✅ Q1 nella libreria
  (`in (select …)`, `exists (…)`, una sottoquery come valore; correlate); ✅ Q2 nel motore (testi
  italiani, test, documenti).
- **Sottoquery come in HQL, costi, how-to** (approvato il 2026-12-30, in quest'ordine). ✅ **A1**: `all`,
  `any`, `some`, `every` davanti a una sottoquery; la sottoquery nel `select`, provata e dichiarata.
  ✅ **A2**: confronto fra oggetti (`p.Categoria = c`, `select p` in una sottoquery), `member of`,
  `elements()`. ✅ **M**: la misura (sottoquery, join, `is empty`/`size()`, SQL scritto; il costo di leggere
  e tradurre il testo), nella libreria su 300 autori e 6 000 libri (la base della bottega è troppo piccola
  per vedere differenze) e sulle quattro basi. ✅ **D**: `doc/howto/` con la traduzione, un file per compito, tredici titoli (sito nuovo,
  controller, intercettore, oggetti e iniezione, vista, entità e DAO, sessione, query, servizio con
  `[Transactional]`, validazione, migrazioni, REST, prove dal vivo). Fuori: A3 (sottoquery nel `from`,
  `lateral`, con `order by` e `limit` dentro), finché un sito non la chiede. I nomi restano senza
  distinzione fra maiuscole e minuscole (in HQL la fanno): scostamento voluto.
  ✅ **Il primo uso in un sito** (2026-12-31): il riepilogo delle vendite della bottega, `/admin/riepilogo`
  (`group by`, sottoquery nel `select`, `not exists`, un servizio `[Transactional('read-only')]`).
- **La bottega su PostgreSQL e MySQL** (utente, 2027-01-01). ✅ 1: `<migrations driver>`, una cartella di
  migrazioni per server. ✅ 2: le cartelle della bottega per PostgreSQL e MySQL, date vere. ✅ 3: una
  prova ripetibile del sito sui tre server (`bottega.servertests.pas`).

## Rischi noti
- **Blaise è giovane**: il progetto è fissato a un commit di una versione non ancora rilasciata, e aggira
  difetti del compilatore e della sua libreria (`doc/tecnico/blaise-difetti.md`). Ogni funzione nuova esposta alle pagine va
  provata con un test; a ogni release i rimedi vanno riprovati.
- **Il server non chiude le connessioni ferme** se non con `--read-timeout` (spento se non lo si chiede):
  davanti va sempre un proxy.
- **`<%= %>` non codifica**: l'XSS dipende dalla disciplina di chi scrive le pagine.
- **Tutto in un processo**: un difetto dell'interprete che corrompe la memoria abbatte l'intero server.
  Più processi ridurrebbero il danno, ma sessioni e `Application` stanno nella memoria di ciascuno: servirebbe
  prima un deposito condiviso.