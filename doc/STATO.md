# Pascal Server Pages su Blaise

La seconda versione del progetto, scritta nel dialetto di [Blaise](https://github.com/graemeg/blaise) e
compilata con [PasBuild](https://github.com/graemeg/PasBuild). Quella per Free Pascal (`../src`) resta la
versione completa: questa esegue le pagine, con moduli, cookie, sessioni e dati su SQLite.

    ./build.sh            # prepara gli strumenti se mancano, poi «pasbuild test»: attesi 200 test verdi
    ./build.sh compile    # solo il programma: target/pspd
    target/pspd --root=../www --port=8080 --dev --db=messaggi=$HOME/messaggi.sqlite
    ./prova.sh            # il server dal vivo sul sito d'esempio; ultima riga attesa: TUTTO OK
    ./confronta.sh        # le stesse pagine ai due server, Free Pascal e Blaise: TUTTO OK

`toolchain.version` fissa le versioni (Blaise v0.17.0-SNAPSHOT, un commit del ramo principale; PasBuild 1.11.1); `toolchain.sh` le prepara sotto
`~/.cache/psp`: Blaise viene compilato dai suoi sorgenti con il programma della release, come dice il suo
README (una ventina di secondi). Solo Linux x86_64, per ora.

La disposizione è quella che PasBuild si aspetta: `project.xml`, `src/main/pascal/` (i sorgenti),
`src/test/pascal/` (i test, con `blaise.testing`), `target/` (i prodotti, non nel repository).

## Un sito intero: l'emporio

`examples/emporio` (17 pagine: catalogo, carrello, checkout, ordine, conferma per posta, sitemap) gira
su questo server senza modifiche: `PSPD=blaise/target/pspd examples/emporio/prova.sh` passa le stesse 57
verifiche che passa sul server per Free Pascal, e `prova.sh` qui lo esegue ogni volta. Le sue pagine
chieste ai due server con basi nuove (88 richieste, un ordine intero) sono uguali byte per byte. Per
vederlo nel browser: `PSPD=blaise/target/pspd examples/emporio/avvia.sh 8090 --dev`.

## Che cosa c'è

| Unità | Che cosa fa | Test |
|---|---|---|
| `psptranslate.pas` | pagina `.psp` → testo Pascal, inclusioni, posizioni degli errori (portata: stesso testo) | 12 |
| `pspscript.pas` | **l'interprete** del Pascal delle pagine: al posto di Pascal Script, scritto qui | 26 |
| `pspengine.pas` | il motore: inclusioni dentro la radice, `before.psp`, cache, oggetti delle pagine, errori riportati alla pagina | 19 |
| `pspdb.pas` sopra la libreria `basedb` (un progetto a sé: vedi «I dati») | nella libreria: ciò che si chiede a un motore di dati, il collegamento a `libsqlite3`, quello a `libpq` (PostgreSQL) e quello a `libmariadb` (MySQL e MariaDB), connessioni, istruzioni e connessioni tenute da parte; in `pspdb.pas`: basi definite all'avvio, `DB` e le istruzioni di `DB.Query`, con i tipi delle colonne come li dà SQLdb | 20 |
| `pspsession.pas` | sessioni in memoria, token dei moduli, valori di `Application` | 11 |
| `psplock.pas` | il blocco per i dati condivisi, sopra il mutex del sistema (è `TDbLock` di `basedb`, col nome del motore) | con gli altri |
| `psphttp.pas` | lo strato HTTP sopra `Net.Tcp`: richieste con corpo, risposte, connessioni | 9 |
| `pspformat.pas` | date come numeri reali, `FormatDateTime`, `ParseDateTime` (le regole di `ScanDateTime`) | con il motore |
| `pspnumber.pas` | i numeri reali scritti come li scrive Free Pascal: `FloatToStr`, `FormatNumber`, `FormatFloat` | 2, su 3 000 numeri generati da Free Pascal |
| `psputil.pas` | `FormatNumber`, `FormatMoney`, `UrlSlug`, `IsEmail`, `IsDigits`, `OnlyChars`, `RandomNumber` | con il motore |
| `pspmail.pas` | posta di `Server.SendMail`: in una cartella (`--mail=dir:…`) o a un relay SMTP (`--mail=smtp://host[:porta]`, senza autenticazione né TLS, come nella versione per Free Pascal). Il relay si raggiunge con un socket di libc e i suoi tempi massimi (`SO_RCVTIMEO`, `SO_SNDTIMEO`), non con `Net.Smtp` della libreria: un relay che tace ferma per 5 secondi al più il thread di quella richiesta, le altre proseguono | con il motore, `confronta.sh` con `tools/relay_finto.py` |
| `pspmultipart.pas` | i moduli `multipart/form-data` (campi e file, nell'ordine d'invio) | 14 con le due qui sotto |
| `pspupload.pas` | la cartella dei file caricati: nomi ammessi, salvataggio senza sovrascrivere, elenco, cancellazione | |
| `pspbean.pas`, `pspbeangen.pas` | oggetti del sito nelle pagine; il generatore del loro collegamento (programma `tools/pspbeans.pas`) | 9 |
| `pspform.pas`, `psptable.pas`, `pspdao.pas`, `pspjson.pas`, `pspstdbeans.pas` | controller (`TPspController` è in `pspbean.pas`), modulo, tabella, base dei DAO, JSON; `pspstdbeans.pas` è **generata** da `pspform.pas` e `psptable.pas` (se cambiano si rifà: il comando è nel test `TheStandardBindingIsCurrent`) | 18; modulo e tabella contro l'uscita della versione per Free Pascal (`../tests/riferimento`) |
| `pspdispatch.pas` | il dispatcher dei controller (`TPspDispatcher`): trova il controller dell'indirizzo e lo esegue con gli intercettori; sceglie anche fra le azioni di un controller (`AddAction`: metodo HTTP e indirizzo → un metodo `published`, 405 con `Allow` se il metodo manca); chiama la classe degli errori del sito (`SetErrorHandler`) per i 404, i 405, le eccezioni dei controller e le pagine fallite; un'azione può ricevere un oggetto intero riempito dalla richiesta (classi `TPspRequestData`); i passi sono metodi virtuali e un sito consegna la sua classe con `PspSetDispatcher`. **Solo su Blaise** (`doc/OGGETTI.md`, «Il dispatcher») | fra quelli dei controller |
| `pspdmain.pas` | il corpo del server come procedura: `pspd` e i programmi con oggetti propri | |
| `pspimageinfo.pas` | tipo di un file dalla firma, misure di un'immagine dall'intestazione (JPEG, PNG, GIF, WebP) | |
| `pspgd.pas`, `pspimage.pas` | il collegamento a `libgd` e a TurboJPEG; riduzione e taglio delle immagini caricate | 7, più una nell'interprete |
| `psppaths.pas` | percorso chiesto → file da servire, con i divieti (portata) | 8 |
| `psppassword.pas` | impronte delle parole d'ordine, token (portata: impronte intercambiabili) | 6 |
| `pspratelimit.pas` | limite ai tentativi (portata) | 5 |
| `pspserver.pas`, `pspd.pas` | il server: file statici, pagine, `404.psp` e `500.psp` del sito, dettaglio degli errori con `--dev` | `prova.sh`, `protocollo.py` |

`confronta.sh` chiede le pagine di `../tests/pagine` al server per Free Pascal e a questo e pretende lo
stesso stato, le stesse intestazioni e lo stesso corpo, byte per byte; di una pagina che fallisce, lo
stesso file, riga, colonna e tipo d'errore. Ogni server ha la sua base SQLite, vuota all'avvio
(`--db=prova=…`). Poi i due server ripartono su `../tests/pagine-avvio`, che ha una `global.psp`: indirizzi
con parametri, `Server.PublicUrl`, posta su cartella (i messaggi consegnati devono essere uguali, tolte data
e identificativo) e sette avvii che devono fallire su tutti e due (indirizzo verso una pagina che manca,
errore in `global.psp`, `--public-url` o `--mail` sbagliati). I primi due server hanno anche una cartella `--uploads` ciascuno: 51 richieste con file (immagini, nomi ostili, doppioni, file vuoto, corpi fatti a mano, rilettura, cancellazione), poi le due cartelle confrontate byte per byte, permessi compresi; 14 richieste che riducono e tagliano immagini, coi 60 file ridotti confrontati per tipo, misure, trasparenza e punti; e il registro delle richieste (`--log`), riga per riga. Oggi: 153 richieste singole (anche moduli inviati, cookie, metodi, dati, oltre 280 casi di formati, date e divisioni) e quattro scambi di più richieste con un barattolo di cookie per server (sessione, token dei
moduli, messaggi «flash», `Application`: 36 richieste), nessuna differenza. `MOSTRA=1 ./confronta.sh` fa
vedere ciò che gli scambi hanno confrontato. Una pagina che dà 500 su tutti e due senza volerlo conta come fallita.

## L'interprete

Legge il testo prodotto dal traduttore, costruisce un albero una volta sola e lo esegue a ogni
richiesta; l'albero non cambia durante l'esecuzione, perciò sta in cache ed è usato da più richieste
insieme. Una pagina modificata (o un suo file incluso, o `before.psp`) è riletta alla richiesta dopo.

- **Capisce**: `var`, `const`, `type` (record e nomi di tipo), procedure e funzioni (parametri per
  valore, `const`, `var`; variabili locali; `Result`; `forward`; ricorsione), `if`, `while`, `repeat`,
  `for … to/downto`, `case` (anche con intervalli), `try … except`, `try … finally`, `Exit`, `Break`,
  `Continue`; interi a 64 bit, reali, stringhe, caratteri, booleani, `array of`, record.
- **Funzioni predefinite**: `Write`, `IntToStr`, `StrToInt`, `StrToIntDef`, `FloatToStr`, `StrToFloat`,
  `Length`, `Copy`, `Pos`, `Trim`, `UpperCase`, `LowerCase`, `Inc`, `Dec`, `Chr`, `Ord`, `Abs`, `Round`,
  `Trunc`, `SetLength`, `High`, `Low`; dal motore `Now`, `Date`, `FormatDateTime`, `RandomToken`,
  `PasswordHash`, `PasswordCheck`.
- **Oggetti**: `Response` (`Write`, `Redirect`, `RedirectPermanent`, `AddHeader`, `Clear`, `Finish`,
  `Status`, `ContentType`, `SetCookie`, `Cookies[…] :=`, `Expires`), `Request` (`QueryString`, `QueryCount`,
  `QueryItem`, `Form`, `FormCount`, `FormItem`, `Cookies`, `ServerVariables`, `Request['nome']`), `Server` (`HTMLEncode`, `URLEncode`, `URLDecode`, `RateLimit`, `RateRetryAfter`,
  `RateClear`, `RandomToken`, `TokenHash`), `Session` (`Session['nome']`, `SessionID`, `Timeout`,
  `CsrfToken`, `CheckCsrf`, `Regenerate`, `Abandon`), `Application` (`Application['nome']`, `Contents`,
  `Lock`, `Unlock`), `DB` (tutti i suoi membri, e il tipo `TPspQuery` per le istruzioni di `DB.Query`),
  le funzioni `Flash`, `SetFlash`, `Utf8Length`, `Utf8Copy`. Gli altri membri che la versione per Free
  Pascal ha danno l'errore «… non c'è ancora in questa versione» (che una pagina può prendere con `try`).
- **Isolamento**: lo script non vede file, processi o rete; solo le funzioni predefinite e gli oggetti
  registrati uno per uno (`TPspHost`).
- **Limiti**: venti milioni di istruzioni, 8 MB di output, 200 chiamate una dentro l'altra, annidamento
  di espressioni e istruzioni. Superarli dà un «errore di limite» che `except` non prende; il server
  continua. Ogni pagina gira in una fibra con 4 MB di stack.
- **Non ci sono ancora**: array di lunghezza fissa, insiemi, `with`, `raise`, `on E: … do`, costanti
  locali, procedure annidate, `Variant`.

### Classi nelle pagine

Una pagina può dichiarare classi (`type T = class … end`) e creare oggetti: la versione per Free Pascal non
può (Pascal Script le rifiuta), perciò **qui le due versioni non sono allineate**, per scelta. Le pagine di
prova stanno in `../tests/pagine-classi`, che `confronta.sh` non manda al server per Free Pascal; le prova
`prova.sh`. Come si scrivono è nel manuale (`../doc/MANUALE.md`, «Classi nella pagina»).

- **C'è**: campi, metodi, costruttori con argomenti, `Self`, membri usati per nome dentro i metodi, `nil`,
  `=` e `<>`, `T = class;` per due classi che si citano, oggetti in array, record, parametri e risultati;
  `class(Base)`, `virtual`, `override`, `abstract`, `inherited` (anche da solo), `is`;
  `private`, `protected`, `public`, `property … read … write`.
- **Visibilità**: controllata alla compilazione (`CheckVisible`) dove si nomina il membro: `private` vale
  per la sola classe (come `strict private` di Delphi, non per tutta l'unità), `protected` anche per chi
  la estende. **Proprietà**: `nkProperty` tiene il nodo che legge e quello che scrive (un campo o la
  chiamata di un metodo); la scrittura con un metodo costruisce la chiamata all'esecuzione, perché
  l'albero è condiviso fra le richieste e non si tocca.
- **Ereditarietà**: la classe che estende copia gli elenchi di campi e metodi della base e aggiunge i suoi
  in coda, così le posizioni restano quelle; `override` mette la procedura nuova al posto di quella della
  base, un metodo ridichiarato senza `override` va in coda (nasconde, non sostituisce). `inherited` è
  `nkCallInherited`, con la procedura già scelta alla compilazione. Un tipo va bene se la classe
  dell'oggetto è quella attesa o una che la estende (`DescendsFrom`), controllato all'esecuzione.
- **Come è fatto** (`pspscript.pas`): un oggetto è un `TPspInstance` (valore `vkInstance`, tipo `tyClass`);
  un metodo è una procedura dello script con `Self` nella casella 1, chiamata passando per l'elenco dei
  metodi della classe dell'oggetto (`nkCallMethod`); `Classe.Create` è `nkNew`.
- **Memoria**: l'esecuzione tiene l'elenco degli oggetti creati e a fine pagina ne svuota i campi
  (`ReleaseInstances`): con l'ARC due oggetti che si tengono a vicenda non verrebbero mai rilasciati.
  Misurato con `prova.sh`: 6000 richieste da mille oggetti a coppie l'una, memoria ferma (da 19 368 a
  19 432 kB). Il tetto è un milione di oggetti per pagina (`MaxObjects`).
- **Confine con l'ospite**: un oggetto della pagina dato a un oggetto del sito è un errore d'esecuzione; una
  classe della pagina non può avere il nome di un tipo dell'ospite.
- **Oggetti in `Session` e `Application`**: chi li conserva lo dichiara (`TPspHostObject.AcceptsPageObjects`).
  `CallHost` serializza l'argomento (`Pack`: nome della classe, poi nome e valore di ogni campo, con le
  lunghezze scritte; array, record e oggetti dentro l'oggetto compresi) in un valore `vkSnapshot`, che
  `PspEncodeStored` scrive col marcatore `o`; alla lettura `Unpack` crea un oggetto nuovo della classe che la
  pagina dichiara con quel nome (`TPspCode.Classes`), senza eseguire il costruttore, e riempie i campi per
  nome secondo il tipo di oggi. È una copia: nessun oggetto è condiviso fra richieste. Limiti: 32 livelli
  (un ciclo è un errore), niente oggetti dell'ospite nei campi, riferimenti condivisi duplicati; un oggetto
  compilato del sito che legge quella chiave riceve un errore (`ForBean` in `pspengine.pas`).
- **Non c'è**: metodi di classe, interfacce, overload, proprietà con indice, `as` e le conversioni di tipo.
- Parole riservate in più: `class`, `constructor`, `destructor`, `inherited`, `is` (lo sono anche in Pascal Script).

Un sito che le usa: `examples/officina`, la bottega copiata per intero (codice Pascal, viste e radice suoi),
dove i pezzi di pagina che tornano più volte sono classi dichiarate in `src/views/before.psp`
(`TComponente` con `Scrivi` astratto; `TVetrina`; `TCampo` con `TCampoTesto` e `TCampoParola`; `TPassi`) e
le viste scrivono `TCampoTesto.Create('nome', 'Nome', 'text').Scrivi`. L'HTML è quello della bottega: le 180
verifiche della sua `prova.sh` passano senza cambiare un'attesa. In più la scheda di un prodotto mostra i
«Visti di recente»: un oggetto `TVisti` delle viste tenuto in `Session`, senza una riga di codice compilato
(altre 3 verifiche: 183). Si ricorda solo a chi ha già una sessione, perché una pagina pubblica non ne apra.
Tre suoi controller hanno più azioni in una classe, legate agli indirizzi con `AddAction` in `src/siteconfig.pas`
(`TProdottoController`, `TAdminOrdiniController`, `TAdminCategorieController`; `doc/OGGETTI.md`, «Più azioni per
controller»), e i parametri di quelle azioni vengono dalla richiesta (`procedure PerIndirizzo(const Cat, Slug: string;
Foto: Int)`): per questo il suo `build.sh` dà al generatore anche `src/controllers`. Errori della base di dati e indirizzi che
non ci sono li prende una classe sola, `TGestoreErrori` (`SetErrorHandler`), che mostra
la pagina del sito anche per il 405 e per una vista fallita (viste `405` e `500`). Prodotti e utenti dell'area riservata
ricevono i moduli come oggetti (`TDatiProdotto`, `TDatiUtente`: classi `TPspRequestData`). Verifiche: 191.

    examples/officina/build.sh
    examples/officina/avvia.sh 8094 --dev
    examples/officina/prova.sh

### Dove si comporta diversamente da Pascal Script

Le pagine vedono il Pascal classico (stringhe contate da 1, `Pos` dà 0 se non trova) e, come in Pascal
Script, `and` e `or` valutano sempre tutti e due gli operandi. Le differenze volute:

- `StrToInt` di un testo che non è un numero è un errore; in Pascal Script vale −1 senza errore, e un
  numero oltre i 32 bit esce troncato (`pascalscript.md`): differenza voluta, decisa dall'utente.
  `StrToIntDef` è uguale sui due;
- gli interi sono a 64 bit (in Pascal Script oltre i 32 bit vengono troncati);
- `Inc(X, N)` e `Dec(X, N)` con due argomenti sono accettati; `Abs` di un intero dà un intero;
- i controlli sui tipi avvengono eseguendo, non leggendo: un'assegnazione col tipo sbagliato è un
  errore d'esecuzione su quella riga, non di compilazione;
- i messaggi d'errore sono in italiano e diversi nel testo; file, riga e colonna coincidono.

I valori di `Session` e `Application` in Pascal Script sono `Variant`: qui sono valori «variante»
dell'interprete (`TPspValue.Loose`), con le stesse regole, misurate su un centinaio di casi: prendono
il tipo della variabile a cui si assegnano o del parametro a cui si passano; due testi restano testi
per `+` e per i confronti; un testo accanto a un numero dev'essere scritto come un numero (`'42' + 1`
fa 43, `'testo' + 1` e `'' + 1` sono errori); un reale diventa intero arrotondando al pari; un
booleano accanto a un numero vale -1 o 0. Differenze rimaste: gli
interi oltre i 32 bit, qui conservati; `Chr`, `Ord` e l'indice di un array accettano un valore di
sessione (Pascal Script li rifiuta leggendo); `div` con un reale è un errore (Pascal Script divide).

## Lo strato HTTP (`psphttp.pas`)

Nostro, sopra le connessioni TCP e le fibre della libreria: una fibra per connessione, richieste una
dopo l'altra finché il cliente chiude. La pagina gira in quella stessa fibra, che per questo ha uno
stack di 4 MB (riservati, non occupati). Le fibre si riusano: finita una connessione aspettano la
prossima, e se ne creano di nuove solo quando sono tutte occupate (fino a 256 restano pronte).

L'uso delle fibre è stato confrontato con l'esempio dell'autore di Blaise
([blaise-microservice-demo](https://github.com/graemeg/blaise-microservice-demo)): lì c'è
`THttpFiberServer` con `SpawnFiber` e `RunSchedulerMC(0)`, e fibre figlie attese con `TTaskGroup`. Qui
restano `SpawnFiber`, `RunSchedulerMC` e le letture e scritture della libreria; al posto del resto c'è
codice nostro, per i difetti elencati sotto. I dati condivisi (sessioni, `Application`, cache delle
pagine, limite ai tentativi) sono protetti da `psplock.pas`, un mutex del sistema: fra `Lock` e
`Unlock` non si fa nulla che sospenda la fibra.

- HTTP/1.0 e 1.1; connessioni persistenti (in 1.0 solo se chieste); `HEAD` senza corpo; risposta in un
  solo invio.
- Corpo con `Content-Length`, fino a `--max-request` (1024 KB se non detto): oltre, 413.
- Rifiuta e chiude: riga di richiesta malformata (400), versione sconosciuta (505), indirizzo oltre
  8 KB (414), intestazioni oltre 64 KB o più di 100 (431), nome d'intestazione con spazi o righe di
  continuazione (400), due `Content-Length` diversi (400), `Transfer-Encoding` (501: davanti c'è un
  proxy che manda la lunghezza).
- Un'intestazione di risposta con un a capo è scartata: una pagina non può spezzare la risposta.
- SIGTERM e SIGINT: smette di ascoltare, aspetta le richieste in corso (al più 10 secondi), esce con 0.
- L'indirizzo del visitatore (`REMOTE_ADDR`) è quello della connessione; con `--trust-proxy` l'ultimo
  di `X-Forwarded-For`, e il cookie di sessione è `Secure` se il proxy dichiara `https`.
- Ascolta solo su 127.0.0.1. **Non ha tempi massimi**: una connessione ferma resta aperta finché il
  cliente non la chiude (il motivo è qui sotto). Davanti va un proxy con i suoi tempi massimi, come nginx.

Opzioni di `pspd`: `--root`, `--port`, `--dev`, `--quiet`, `--max-request=KB`, `--max-sessions=N`, `--db=NOME=FILE`,
`--public-url`, `--mail=dir:CARTELLA` o `--mail=smtp://HOST[:PORTA]`, `--mail-from`, `--trust-proxy`, `--log=FILE`, `--uploads=CARTELLA` (come
nella versione per Free Pascal), `--config=FILE` (file `.ini`: sezione `[psp]` con le stesse voci senza i
trattini, sezione `[db]` con una riga `nome = file` per base; la riga di comando prevale; unità
`pspconfig.pas`), `--sessions=FILE` (sessioni salvate ogni 30 secondi e all'arresto, rilette all'avvio; il
file, permessi 600, ha lo stesso formato nelle due versioni: scritto dall'una, lo rilegge l'altra). Un'opzione
sconosciuta ferma l'avvio («Opzione non riconosciuta», esito 2), come là. `--threads=N` (quanti thread eseguono le fibre; 0, il predefinito, è uno
per processore).

Misure (50 clienti, stessa macchina, 24 thread): file statico 80 000 richieste al secondo su connessioni
persistenti e 25 000 con una connessione per richiesta; `www/index.psp` 80 000 e 18 000. Memoria: ferma
(meno di 2 byte a richiesta su 100 000 richieste, in tutti i casi: file, pagine, errori, con e senza
connessioni persistenti); con 10 000 sessioni aperte, il tetto, 33 MB. Le misure di memoria della
versione precedente («4,3 MB fermi») erano sbagliate: guardavano un altro processo.

## I dati (`pspdb.pas` e la libreria `basedb`)

Dal 2026-12-13 i driver non stanno più qui: sono nella libreria **`basedb`**, un progetto PasBuild a sé
(https://github.com/francescotinti/basedb, tutta in inglese; il commit usato è in `toolchain.version`, una copia
locale si indica con `BASEDB_SRC`). `blaise/toolchain.sh` la clona e la installa nel deposito locale di PasBuild, `project.xml` la dichiara come
dipendenza, i `build.sh` dei siti ne aggiungono i sorgenti con `--unit-path`. Dove sotto si legge
`pspsqlite.pas`, `psppg.pas`, `pspmysql.pas` o `pspdbdriver.pas` si intenda `basedb.sqlite`, `basedb.postgres`,
`basedb.mysql`, `basedb.driver`. Di là stanno anche `TDbConnection` (apertura da un indirizzo, tempo massimo,
transazioni), `TDbStatement` (parametri per nome, righe) e `TDbPool` (connessioni tenute da parte); in
`pspdb.pas` resta ciò che è delle pagine: il divieto dell'apice, l'errore di SQL consegnato quando si esegue,
i tipi e i formati di SQLdb, il taglio a 32 bit, le 32 istruzioni, i nomi delle basi, i messaggi `DB.…`.

`--db=NOME=FILE`, ripetibile, definisce una base SQLite: nome valido, cartella esistente, file **fuori
dalla radice** delle pagine (creato se manca), come nella versione per Free Pascal. Un indirizzo
`postgres://` o `mysql://` è rifiutato all'avvio: quei motori qui non ci sono ancora.

- Blaise non ha SQLdb: `pspsqlite.pas` dichiara le funzioni di `libsqlite3` che servono e `pspdb.pas`
  rifà ciò che le pagine vedono. Stessi messaggi e stesse regole: un'istruzione con un apice è rifiutata,
  i valori entrano solo come parametri, al più 32 istruzioni di `DB.Query` aperte, a fine pagina (anche
  per un errore) le istruzioni si chiudono, la transazione rimasta aperta si annulla e la connessione si
  chiude; attesa di 2 secondi se la base è occupata, chiavi esterne accese, istruzione interrotta dopo
  5 secondi.
- **I tipi delle colonne sono quelli di SQLdb**, non quelli di SQLite: decide il tipo dichiarato
  (`integer` a 32 bit, `bigint`, `real`, `boolean`, `date`, `timestamp`, `numeric`…), e solo dove manca
  il valore della prima riga. Per questo `Field` di un booleano dà `True`, di una data `9-12-26`, e
  `FieldInt` di un `integer` grande lo tronca: lo fa la versione per Free Pascal, e le pagine di confronto
  (`tests/pagine/dati.psp`: 67 righe di casi misurati là) pretendono lo stesso qui.
- La libreria: il programma chiede `libsqlite3.so.0`, che c'è dovunque c'è SQLite. Per compilare serve
  il pacchetto di sviluppo (`sqlite-devel`, `libsqlite3-dev`) e `build.sh` passa a Blaise le cartelle
  dove cercarlo (`LIBRARY_PATH`): Blaise guarda solo `/usr/local/lib`, `/lib`, `/usr/lib`, e se non
  trova la libreria scrive nel programma il nome senza versione, che sulle macchine normali non esiste.
  `build.sh` fallisce se succede.
- Differenze note: assegnare a una variabile `TPspQuery` un valore che non lo è dà errore eseguendo
  (Pascal Script lo dà compilando); il tempo massimo di un'istruzione è fisso a 5 secondi (là è il
  limite di tempo della pagina, che qui non c'è: qui il limite è sulle istruzioni eseguite).
- Sotto carico (20 connessioni insieme, `ab`): letture con un'istruzione annidata 1 500 al secondo,
  memoria ferma (0 byte a richiesta dopo il primo giro, anche su pagine che falliscono a metà
  transazione); scritture circa 60 al secondo e, con 20 scrittori insieme, un decimo rifiutato con
  «database is locked» dopo i 2 secondi d'attesa. I due numeri delle scritture sono gli stessi della
  versione per Free Pascal: è SQLite col suo diario predefinito, un `fsync` per inserimento.

### PostgreSQL (`psppg.pas`)

`--db=NOME=postgres://utente:parola@host:porta/base` (anche `?socket=/cartella`, `?tls=require`,
`?tls=verify&ca=/file`; senza parola nell'indirizzo vale `PSP_DB_<NOME>_PASSWORD`), come nella versione per
Free Pascal: stesse regole, stessi messaggi per un indirizzo sbagliato.

- `pspdbdriver.pas` è ciò che `pspdb.pas` chiede a un motore (connessione, istruzione); `pspsqlite.pas` e
  `psppg.pas` ne sono le due versioni. `pspdb.pas` non sa con quale parla.
- **libpq si carica quando serve** (`dlopen` di `libpq.so.5`, chiamata tramite puntatori a funzione): il
  programma non la chiede per partire e per compilare non serve il pacchetto di sviluppo. Se una base è
  PostgreSQL e la libreria manca, il server non parte e lo dice.
- **I valori sono sempre parametri** (`PQexecParams`): i `:nome` diventano `$1`, `$2`…, e ogni valore parte
  col tipo che gli dà SQLdb nella versione per Free Pascal (testo, intero a 64 bit, reale, intero per un
  booleano, sconosciuto per un nullo). Perciò valgono le stesse regole: per una data `cast(:d as date)`,
  per un booleano `:b = 1`.
- I tipi delle colonne vengono dagli OID e si leggono come là: interi, `bigint`, reali, `numeric` (come
  reale: `166.70` si legge `166.7`), booleani (`True`/`False`), date e ore, `timestamptz` riportato all'ora
  universale. Gli altri tipi (uuid, json, intervalli, bytea) arrivano come li scrive PostgreSQL: non
  confrontati con la versione per Free Pascal.
- Connessioni tenute da parte fra una pagina e l'altra (al più 8 per base, 30 secondi, con una prova dopo
  3 secondi di riposo), come là; una connessione su cui un'istruzione è fallita si chiude. `DB.LastId` è
  `lastval()`: su una connessione ripresa può dare l'identificativo di una pagina precedente, in tutte e
  due le versioni.
- Un errore porta in coda lo stato SQL («(stato SQL 23505)»): `TPspDao` ci riconosce la chiave doppia.
- Misure (2026-12-09, PostgreSQL 18 in locale, 16 connessioni insieme): una select con un parametro
  16 000 richieste al secondo (la versione per Free Pascal 13 000; senza riuso delle connessioni erano
  2 500). Memoria: con un thread ferma (22 044 kB per 320 000 richieste); coi 24 thread predefiniti sale
  rallentando (da 31 a 35,6 MB in 1,2 milioni di richieste, 2 byte l'una nell'ultima metà). Il driver da
  solo non perde (120 000 istruzioni in un programma a parte: memoria ferma); la causa della salita non
  l'ho dimostrata, l'ipotesi sono le arene dell'allocatore, una per thread.
- **Non verificato**: `TPspDao` e la bottega su PostgreSQL (le istruzioni della bottega sono scritte per
  SQLite); una base che cade mentre il server lavora è provata chiudendo la connessione dal lato del
  server (`pg_terminate_backend`), non riavviando PostgreSQL.

### MySQL e MariaDB (`pspmysql.pas`)

`--db=NOME=mysql://utente:parola@host:porta/base` (o `mariadb://…`; anche `?socket=/file`, `?tls=require`,
`?tls=verify&ca=/file`; senza parola nell'indirizzo vale `PSP_DB_<NOME>_PASSWORD`), come nella versione per
Free Pascal.

- **libmariadb si carica quando serve** (`dlopen` di `libmariadb.so.3`: pacchetto `mariadb-connector-c` su
  Fedora, `libmariadb3` su Debian e Ubuntu), come libpq. Parla con MariaDB e con MySQL di Oracle. La
  libreria di Oracle (`libmysqlclient`, che la versione per Free Pascal sa usare con `PSP_LIBMYSQL`) qui
  non si usa: le sue strutture hanno un'altra disposizione.
- **I valori sono sempre parametri di un'istruzione preparata** (`mysql_stmt_prepare`,
  `mysql_stmt_bind_param`): i `:nome` diventano `?`, il testo dell'istruzione va al server senza valori, e
  i valori partono a parte, in binario (testo con la sua lunghezza, intero a 64 bit, reale, nullo; un
  booleano è 0 o 1). Nel file non c'è un punto in cui un valore entri nel testo dell'SQL. È più stretto
  della versione per Free Pascal, dove SQLdb i valori li scrive nel testo con le sue regole di protezione.
- `MYSQL_BIND` e `MYSQL_FIELD` sono strutture del C composte e lette in memoria alle loro posizioni (Linux
  a 64 bit), controllate su `mariadb_stmt.h` e `mysql.h` di Connector/C 3.4 insieme ai numeri di opzioni e
  tipi. Sono le stesse dalla 3.0; con un'altra piattaforma vanno ricontrollate.
- Le righe di una select arrivano tutte insieme (`mysql_stmt_store_result`): così più istruzioni restano
  aperte sulla stessa connessione (una scrittura dentro il ciclo di una select). Una select enorme sta
  quindi in memoria intera, come in SQLdb.
- I tipi delle colonne si leggono come li legge SQLdb: interi, `bigint`, `int unsigned` (come intero a 64
  bit), `decimal` (come reale: `166.70` si legge `166.7`; senza cifre decimali come intero), reali, date e
  ore (i millesimi di `datetime(3)` restano), testo. Differenze note, tutte e due su `int unsigned`: nulla si
  legge `0` nella versione per Free Pascal e vuota qui; oltre 2 147 483 647 la versione per Free Pascal
  compilata con FPC 3.2.2 la legge negativa (4 000 000 000 diventa −294 967 296), qui è giusta.
- Tetto di durata di un'istruzione, come là: `max_statement_time` (MariaDB, ogni istruzione) e, se il
  server non lo conosce, `max_execution_time` (MySQL, solo le select).
- Un errore porta in coda il suo numero («(errore MySQL 1062)»): `TPspDao` ci riconosce la chiave doppia.
  Gli errori di connessione qui portano il testo della libreria («Access denied for user…»); nella
  versione per Free Pascal solo «Server connect failed» e il numero. La parola d'ordine non compare mai.
- Provati e uguali nei due server, su MariaDB 11.8 e MySQL 8.4: `tests/pagine-mysql` (in `confronta.sh`
  con `PSP_TEST_MYSQL` e `PSP_TEST_MYSQL8`); a mano socket Unix, `tls=require` (cifra
  `TLS_AES_256_GCM_SHA384`), `tls=verify` con l'autorità giusta e con una sbagliata, senza `tls=`
  (non cifrata), porta chiusa, parola sbagliata, connessione chiusa dalla base mentre riposa (la prima
  pagina entro 3 secondi fallisce, la successiva va; dopo 3 secondi la prova se ne accorge).
- Misure (2026-12-09, in locale, 16 connessioni insieme): una select con un parametro 16 000 richieste
  al secondo su tutti e due i server (la versione per Free Pascal 15 000 su MariaDB, 12 000 su MySQL).
  Memoria con un thread: ferma, su pagine buone (17 584 kB per 200 000 richieste) e su pagine che
  falliscono (17 688 kB per 40 000, ognuna con una connessione nuova). Coi thread predefiniti sale
  rallentando come con PostgreSQL (da 20,8 a 21,4 MB in 200 000 richieste).
- **Non verificato**: il server avviato senza la libreria installata (il messaggio c'è, la prova no);
  `TPspDao` e la bottega su MySQL; `libmariadb` più vecchie della 3.4 in locale (la CI usa quella di
  Ubuntu); una select con moltissime righe.

## Riduzione delle immagini

`Request.SaveImage`, `SaveImageCropped`, `Server.ResizeUpload` e `ResizeUploadCropped` fanno ciò che
fanno nella versione per Free Pascal, con gli stessi controlli e gli stessi messaggi. Blaise non ha
codificatori JPEG o PNG: li dà **libgd** (`pspgd.pas`), che legge JPEG, PNG, GIF e WebP dalla memoria.
Un JPEG grande lo decodifica **TurboJPEG** già ridotto (a metà, un quarto, un ottavo), con la regola
della versione per Free Pascal: libgd lo aprirebbe intero, 4 byte per punto.

- Il programma chiede `libgd.so.3` e `libturbojpeg.so.0` (pacchetti `gd` e `turbojpeg` su Fedora,
  `libgd3` e `libturbojpeg` su Debian e Ubuntu): senza, `pspd` non parte. Per compilare servono i
  pacchetti di sviluppo (`gd-devel`, `turbojpeg-devel`; `libgd-dev`, `libturbojpeg0-dev`);
  `build.sh` fallisce se il programma chiede un nome senza versione, come per SQLite.
- Perché TurboJPEG e non libjpeg, che libgd porta già con sé: libjpeg su un file rotto chiama una
  funzione che deve uscire con `longjmp` (da Blaise il programma cadrebbe) e la sua struttura
  cambia da una versione all'altra; TurboJPEG dà un codice d'errore.
- Misure finali, taglio e orientamento (EXIF) sono calcolati qui con le stesse righe di
  `src/pspimage.pas`: i due server danno immagini con le stesse misure, lo stesso verso, lo stesso
  taglio e la stessa trasparenza. **I byte no**: decodifica, ricampionamento e scrittura sono di
  libgd. `confronta.sh` confronta i punti con ImageMagick (scarto medio massimo misurato: 0,4%;
  tetto 2%; decodificando i JPEG già ridotti come là, lo scarto misurato è 0,3%).
- Tetti, gli stessi della versione per Free Pascal: 50 milioni di punti per un JPEG (in memoria ne
  entrano al più 8 milioni), 8 milioni per un JPEG progressivo e per gli altri formati. Oltre: «falso».
- Un JPEG in quadricromia (CMYK) passa solo se intero sta negli 8 milioni di punti: TurboJPEG non lo
  converte e lo apre libgd. La versione per Free Pascal lo accetta fino a 50 milioni.
- Foto da 50 milioni di punti: 0,7 secondi; con quattro insieme il server arriva a 179 MB (la
  versione per Free Pascal a 102 MB).
- Un JPEG troncato, che libgd aprirebbe col fondo grigio, è rifiutato; un WebP animato anche.
- La trasparenza di libgd ha 7 bit: un PNG semitrasparente perde un bit di precisione.
- Memoria: sale finché ogni thread del server ha fatto la sua prima riduzione, poi resta ferma
  (29 MB da 500 a 4 000 richieste con una foto piccola).

## Che cosa manca

- **Dati**: `libmysqlclient` di Oracle al posto di `libmariadb` (`PSP_LIBMYSQL`); certificati client.
- **Tetti per pagina** della versione per Free Pascal: `--time-limit`, `--memory-limit`, `--max-fields`, e
  `--no-cache`. Qui c'è un tetto ai passi eseguiti, non alla memoria. Le quattro opzioni non fermano
  l'avvio (lo stesso file di configurazione serve ai due server) ma **non hanno effetto**: lo dice una riga
  su stderr per ciascuna.
- **Il resto**: la bottega c'è intera (`examples/bottega`: negozio e area riservata, 180 verifiche su 180 della sua `prova.sh`) (controller e viste: `doc/OGGETTI.md`, «Controller, intercettori e viste su Blaise», ed `examples/scheletro`; il codice Pascal di un sito si riscrive nel dialetto, viste e pagine no); `TPspDao` su altre basi; il tetto ai campi di un modulo (1 000 nella versione per
  Free Pascal, 413 oltre).

## File caricati

Un modulo `multipart/form-data` è letto dal corpo già in memoria (il tetto è `--max-request`): niente file
temporanei, i file restano in memoria fino alla fine della richiesta. `Response.SendFile` legge il file
intero prima di mandarlo. Le regole, uguali nella versione per Free Pascal (che ha la stessa unità,
`src/pspmultipart.pas`, per correggere ciò che fcl-web fa di suo):

- campi e file arrivano **nell'ordine d'invio**;
- una parte con un nome di file è un file anche se è vuota; senza nome di file è un campo;
- il corpo deve cominciare col confine dichiarato (`boundary=`) e avere la riga di chiusura: altrimenti 400.

Il salvataggio crea il file con `O_CREAT|O_EXCL|O_NOFOLLOW` e permessi 640: un nome che c'è già, anche
come collegamento, dà «falso». L'elenco è in ordine di byte (maiuscole prima), al più 10 000 nomi.

Di `ParseDateTime` mancano i codici `t`, `c`, `ddddd` e `am/pm` (errore che lo dice). Differenze piccole
lasciate: un `%XX` sbagliato o un `%00` nel percorso dà 400 (404 dalla versione per Free Pascal);
`FormatNumber` di un numero enorme (`1.5e300`) scrive tutte le cifre (là `1,5E+300`); un letterale reale
con più di 15 cifre o un esponente oltre ±22 può differire nell'ultima cifra.

## Difetti di Blaise e come sono aggirati

Trovati con la v0.16.2 e riprovati con la v0.17.0-SNAPSHOT fissata ora (`c8999ceb`): ci sono ancora
tutti tranne uno (`Format`).

Misurati qui. La segnalazione per chi mantiene Blaise è in `segnalazione/` (`SEGNALAZIONE.md`, in
inglese, con i programmi che li riproducono senza nulla di nostro): inviata il 2026-12-09,
https://github.com/graemeg/blaise/issues/280. Sul ramo principale di Blaise `Format` è già corretto. Le regole che
ne derivano per chi scrive codice sono in `../doc/BLAISE.md`.

- **Tempi massimi che fanno cadere il programma.** Ogni attesa con scadenza (`ReadTimeoutMs`,
  `WriteTimeoutMs`, e il ciclo di accettazione di `TTcpServer`, che ne usa una di 50 ms) avvia una fibra
  d'appoggio (`async.io.DeadlineHelper`); sotto carico su più processori il programma muore lì con un
  errore di segmentazione (salto a un indirizzo non valido). Riprodotto più volte con `ab -c 20`, ora
  anche con un programma minimo (`segnalazione/deadline_crash.pas`), anche sulla v0.17.0-SNAPSHOT. Per
  questo `psphttp` non usa scadenze e ha un ciclo di accettazione suo (`TPspHttpListener`).
- **Corretto nella v0.17.0-SNAPSHOT**: `Format` ignorava la precisione degli interi (`%.2d` dava `5` e
  non `05`). La bottega ora usa `Format('%d,%.2d')` e `Format('%.5d')` come nella versione per Free
  Pascal; `ConZeri` non c'è più.
- **Funzioni del compilatore che non rilasciano il testo restituito**: `ReadFile`, `DoubleToStr`,
  `ParamStr`, `GetCurrentDir`, `GetEnvironmentVariable` (300 000 chiamate: da 13 a 23 MB persi; le altre
  provate, da `IntToStr` a `Format`, sono a posto). Un file servito era un file perso, e ogni numero
  reale scritto da una pagina 64 byte. Al loro posto: `PspReadFile` (`psppaths.pas`) e `Format('%.15g')`
  dentro `PspFloatText`; per l'ambiente `getenv` di libc (`PspEnvironment` in `pspdb.pas`: la parola
  d'ordine di una base si legge a ogni connessione nuova, ed erano 47 byte persi l'una). `ParamStr` e
  `GetCurrentDir` restano, usate solo all'avvio.
- **Memoria per ogni fibra creata**: circa 170 byte che non tornano (600 000 fibre vuote: 100 MB;
  rimisurato a 154 byte l'una; nella libreria ogni fibra resta nell'elenco `GAllTasks` fino all'arresto). Per
  questo le fibre delle connessioni si riusano.
- **Attesa di un'altra fibra** (`TFiberWaitGroup`) e **`TFiberMutex`**: con la pagina in una fibra
  figlia attesa dalla fibra della connessione, e i depositi protetti da `TFiberMutex`, sotto carico il
  server è caduto (errore di segmentazione dentro la lettura di una richiesta già rilasciata) e una
  volta ha smesso di accettare connessioni, con tutti i thread addormentati e quattro connessioni in
  coda. La causa esatta dentro la libreria non è stata isolata; tolte le fibre figlie e quel mutex, più
  di un milione di richieste in raffiche senza cadute né blocchi. Per prudenza resta anche una fibra che
  ogni 20 ms risveglia il ciclo di accettazione (`PulseFiber`).
- **`@Testo[i]` su un parametro `const`**: se il testo ha un altro proprietario viene rilasciato una
  volta di troppo, e chi lo possiede resta con memoria liberata (`~/.cache/psp/perdita/indirizzo.pas`:
  cade all'uscita). Per passare un testo a una funzione C: `Pointer(Testo)`.
- **`case Funzione(...) of` su un testo** non rilascia il valore (39 byte a giro): prima in una variabile.
- **`@Result` in una funzione piccola** chiamata più volte da un'altra routine ferma il compilatore
  («register promotion: address taken of promoted register»; `~/.cache/psp/perdita/indirizzo_result.pas`):
  il valore passa per una variabile locale (`GetPointer` in `psppg.pas`). È successo di nuovo in `pspmysql.pas`
  con l'indirizzo di un parametro e di una variabile locale (non separati): ora `PutInt64` e le altre
  copiano prima in una variabile loro.
- **`ListDirectory`** perde memoria a ogni chiamata (rimisurato: 124 byte con un file, 310 con 20,
  12 000 con 200): la cartella dei file
  caricati si legge con `opendir` e `readdir` di libc (`pspupload.pas`).
- **`THttpFiberServer`** (non lo usiamo): intestazioni e corpo in due invii, con 40 ms di attesa sulle
  connessioni persistenti; `keep-alive` risposto a HTTP/1.0; corpo delle richieste non letto; memoria
  che cresce a ogni connessione (la fibra creata, vedi sopra).

## Il dialetto, in pratica

- le stringhe sono byte contati da 0: `S[0]` è un numero (`UInt8`), `Copy(S, 0, N)`, `Pos` dà −1 se non trova;
- una chiamata senza argomenti vuole le parentesi: `Lista.Count` è una proprietà, `Oggetto.Metodo()` una chiamata;
- niente `{$mode}`, niente `Free` obbligatorio (ARC su tutte le classi), `Int` al posto di `Integer`;
  attenzione ai riferimenti circolari, che l'ARC non scioglie (`ReleaseHost` in `pspengine.pas`);
- i puntatori a metodo ci sono (`procedure of object`, `@Metodo`), e così i vettori aperti (`array of string`
  con `['a', 'b']`), i riferimenti a classe con costruttore virtuale (`class of T`, `Tipo.Create()`), i valori
  predefiniti dei parametri, `is`, `raise;` dentro `on E: … do`, `Oggetto.ClassName` (provati per i controller);
- un riferimento a classe **non può essere `nil`** («argument type mismatch») e non ha `ClassName`: si passa un
  oggetto che lo contiene (`TPspControllerEntry`);
- una **proprietà** ereditata da una classe di un'altra unità, usata senza `Self.`, dà «Undeclared variable»:
  se serve a chi deriva si fa funzione (`TPspDao.Db()`);
- provati per la bottega, funzionano: una costante `array[0..N] of string` passata a un `array of string`,
  `on EClasse do` senza variabile (anche col corpo vuoto), variabili globali inizializzate, `/` fra interi
  (dà un reale), `Cos`, `Sin`, `Pi` di `Math`, funzioni annidate, `Exit(valore)`, `Self.ClassName`;
- `StrToIntDef` non segue le regole di Free Pascal (là uno spazio davanti, `$1F`, `0x1f` sono numeri, e oltre
  i 32 bit il numero viene troncato): dove le due versioni di un sito devono rispondere uguale serve una
  funzione propria (`Numero` nella bottega); `TStringList` non ha `Delimiter`, `Names`, `Values`, e
  `TObjectList` tiene puntatori (l'ARC non trattiene gli oggetti): `TList<T>`;
- le variabili per thread funzionano, ma una fibra può riprendere su un altro thread: non usarle per la richiesta;
- liste e dizionari generici (`TList<String>`, `TOrderedDictionary<K, V>`) al posto di `TStringList`;
- `case` funziona anche sulle stringhe;
- nomi che mancano e si sostituiscono: `IntToHex`, `StringOfChar` (`DupeString`), `Now` (`InstantNow`),
  `FloatToStr` (`DoubleToStr`), `StrToFloat`, `StringReplace` (`ReplaceAll`), `ExtractFileExt`, `realpath`;
- una fibra ha 64 KB di stack: ciò che scende in profondità va in una fibra sua (`SpawnFiber` con la misura).
