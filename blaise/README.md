# Pascal Server Pages su Blaise

La seconda versione del progetto, scritta nel dialetto di [Blaise](https://github.com/graemeg/blaise) e
compilata con [PasBuild](https://github.com/graemeg/PasBuild). Quella per Free Pascal (`../src`) resta la
versione completa: questa esegue le pagine, con moduli, cookie e sessioni, ma non ha ancora i dati.

    ./build.sh            # prepara gli strumenti se mancano, poi «pasbuild test»: attesi 95 test verdi
    ./build.sh compile    # solo il programma: target/pspd
    target/pspd --root=../www --port=8080 --dev
    ./prova.sh            # il server dal vivo sul sito d'esempio; ultima riga attesa: TUTTO OK
    ./confronta.sh        # le stesse pagine ai due server, Free Pascal e Blaise: TUTTO OK

`toolchain.version` fissa le versioni (Blaise v0.16.2, PasBuild 1.11.1); `toolchain.sh` le prepara sotto
`~/.cache/psp`: Blaise viene compilato dai suoi sorgenti con il programma della release, come dice il suo
README (una ventina di secondi). Solo Linux x86_64, per ora.

La disposizione è quella che PasBuild si aspetta: `project.xml`, `src/main/pascal/` (i sorgenti),
`src/test/pascal/` (i test, con `blaise.testing`), `target/` (i prodotti, non nel repository).

## Che cosa c'è

| Unità | Che cosa fa | Test |
|---|---|---|
| `psptranslate.pas` | pagina `.psp` → testo Pascal, inclusioni, posizioni degli errori (portata: stesso testo) | 12 |
| `pspscript.pas` | **l'interprete** del Pascal delle pagine: al posto di Pascal Script, scritto qui | 26 |
| `pspengine.pas` | il motore: inclusioni dentro la radice, `before.psp`, cache, oggetti delle pagine, errori riportati alla pagina | 16 |
| `pspsession.pas` | sessioni in memoria, token dei moduli, valori di `Application` | 11 |
| `psplock.pas` | il blocco per i dati condivisi, sopra il mutex del sistema | con gli altri |
| `psphttp.pas` | lo strato HTTP sopra `Net.Tcp`: richieste con corpo, risposte, connessioni | 9 |
| `pspformat.pas` | date come numeri reali, `FormatDateTime` | 1 |
| `psppaths.pas` | percorso chiesto → file da servire, con i divieti (portata) | 8 |
| `psppassword.pas` | impronte delle parole d'ordine, token (portata: impronte intercambiabili) | 6 |
| `pspratelimit.pas` | limite ai tentativi (portata) | 5 |
| `pspserver.pas`, `pspd.pas` | il server: file statici, pagine, `404.psp` e `500.psp` del sito, dettaglio degli errori con `--dev` | `prova.sh`, `protocollo.py` |

`confronta.sh` chiede le pagine di `../tests/pagine` al server per Free Pascal e a questo e pretende lo
stesso stato, le stesse intestazioni e lo stesso corpo, byte per byte; di una pagina che fallisce, lo
stesso file, riga, colonna e tipo d'errore. Oggi: 34 richieste singole (anche moduli inviati, cookie,
metodi) e quattro scambi di più richieste con un barattolo di cookie per server (sessione, token dei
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
  `Lock`, `Unlock`), le funzioni `Flash` e `SetFlash`. Gli altri membri che la versione per Free Pascal
  ha, e `DB`, danno l'errore «… non c'è ancora in questa versione» (che una pagina può prendere con `try`).
- **Isolamento**: lo script non vede file, processi o rete; solo le funzioni predefinite e gli oggetti
  registrati uno per uno (`TPspHost`).
- **Limiti**: venti milioni di istruzioni, 8 MB di output, 200 chiamate una dentro l'altra, annidamento
  di espressioni e istruzioni. Superarli dà un «errore di limite» che `except` non prende; il server
  continua. Ogni pagina gira in una fibra con 4 MB di stack.
- **Non ci sono ancora**: array di lunghezza fissa, insiemi, `with`, `raise`, `on E: … do`, costanti
  locali, procedure annidate, `Variant`.

### Dove si comporta diversamente da Pascal Script

Le pagine vedono il Pascal classico (stringhe contate da 1, `Pos` dà 0 se non trova) e, come in Pascal
Script, `and` e `or` valutano sempre tutti e due gli operandi. Le differenze volute:

- `/` fra due interi dà un reale (`5 / 2` = 2.5); Pascal Script fa la divisione intera. Chi segue il
  manuale (un operando reale: `5.0 / 2`) ha lo stesso risultato sui due.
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
booleano accanto a un numero vale -1 o 0. Differenze rimaste: `/` fra due interi (come sopra); gli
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
- Ascolta solo su 127.0.0.1. **Non ha tempi massimi**: una connessione ferma resta aperta finché il
  cliente non la chiude (il motivo è qui sotto). Davanti va un proxy con i suoi tempi massimi, come nginx.

Opzioni di `pspd`: `--root`, `--port`, `--dev`, `--quiet`, `--max-request=KB`, `--max-sessions=N` (come
nella versione per Free Pascal), `--threads=N` (quanti thread eseguono le fibre; 0, il predefinito, è uno
per processore).

Misure (50 clienti, stessa macchina, 24 thread): file statico 80 000 richieste al secondo su connessioni
persistenti e 25 000 con una connessione per richiesta; `www/index.psp` 80 000 e 18 000. Memoria: ferma
(meno di 2 byte a richiesta su 100 000 richieste, in tutti i casi: file, pagine, errori, con e senza
connessioni persistenti); con 10 000 sessioni aperte, il tetto, 33 MB. Le misure di memoria della
versione precedente («4,3 MB fermi») erano sbagliate: guardavano un altro processo.

## Che cosa manca

- **Sessioni salvate su file** al riavvio (`--sessions`): oggi stanno solo in memoria.
- **Dati.** Nessuna libreria per le basi di dati: serve un collegamento a `libsqlite3`.
- **File caricati** (`multipart/form-data`: oggi `Request.Form` legge solo i moduli inviati nel modo solito).
- **Il resto**: immagini, posta (la libreria ha `Net.Smtp`), controller e viste (`pspbean`), `Server.Route`,
  `global.psp` all'avvio, registro delle richieste, arresto ordinato, `REMOTE_ADDR`.

## Difetti di Blaise (v0.16.2) e come sono aggirati

Misurati qui; da segnalare a chi mantiene Blaise (deciso con l'utente: alla fine del lavoro). I
programmi di poche righe che li riproducono senza nulla di nostro sono descritti in `doc/HISTORY.md`.

- **Tempi massimi che fanno cadere il programma.** Ogni attesa con scadenza (`ReadTimeoutMs`,
  `WriteTimeoutMs`, e il ciclo di accettazione di `TTcpServer`, che ne usa una di 50 ms) avvia una fibra
  d'appoggio (`async.io.DeadlineHelper`); sotto carico su più processori il programma muore lì con un
  errore di segmentazione (salto a un indirizzo non valido). Riprodotto più volte con `ab -c 20`. Per
  questo `psphttp` non usa scadenze e ha un ciclo di accettazione suo (`TPspHttpListener`).
- **Funzioni del compilatore che non rilasciano il testo restituito**: `ReadFile`, `DoubleToStr`,
  `ParamStr`, `GetCurrentDir`, `GetEnvironmentVariable` (300 000 chiamate: da 13 a 23 MB persi; le altre
  provate, da `IntToStr` a `Format`, sono a posto). Un file servito era un file perso, e ogni numero
  reale scritto da una pagina 64 byte. Al loro posto: `PspReadFile` (`psppaths.pas`) e `Format('%.15g')`
  dentro `PspFloatText`. `ParamStr` e `GetCurrentDir` restano, usate solo all'avvio.
- **Memoria per ogni fibra creata**: circa 170 byte che non tornano (600 000 fibre vuote: 100 MB). Per
  questo le fibre delle connessioni si riusano.
- **Attesa di un'altra fibra** (`TFiberWaitGroup`) e **`TFiberMutex`**: con la pagina in una fibra
  figlia attesa dalla fibra della connessione, e i depositi protetti da `TFiberMutex`, sotto carico il
  server è caduto (errore di segmentazione dentro la lettura di una richiesta già rilasciata) e una
  volta ha smesso di accettare connessioni, con tutti i thread addormentati e quattro connessioni in
  coda. La causa esatta dentro la libreria non è stata isolata; tolte le fibre figlie e quel mutex, più
  di un milione di richieste in raffiche senza cadute né blocchi. Per prudenza resta anche una fibra che
  ogni 20 ms risveglia il ciclo di accettazione (`PulseFiber`).
- **`THttpFiberServer`** (non lo usiamo): intestazioni e corpo in due invii, con 40 ms di attesa sulle
  connessioni persistenti; `keep-alive` risposto a HTTP/1.0; corpo delle richieste non letto; memoria
  che cresce a ogni connessione (la fibra creata, vedi sopra).

## Il dialetto, in pratica

- le stringhe sono byte contati da 0: `S[0]` è un numero (`UInt8`), `Copy(S, 0, N)`, `Pos` dà −1 se non trova;
- una chiamata senza argomenti vuole le parentesi: `Lista.Count` è una proprietà, `Oggetto.Metodo()` una chiamata;
- niente `{$mode}`, niente `Free` obbligatorio (ARC su tutte le classi), `Int` al posto di `Integer`;
  attenzione ai riferimenti circolari, che l'ARC non scioglie (`ReleaseHost` in `pspengine.pas`);
- al posto dei puntatori a metodo (`of object`) un'interfaccia, senza GUID;
- liste e dizionari generici (`TList<String>`, `TOrderedDictionary<K, V>`) al posto di `TStringList`;
- `case` funziona anche sulle stringhe;
- nomi che mancano e si sostituiscono: `IntToHex`, `StringOfChar` (`DupeString`), `Now` (`InstantNow`),
  `FloatToStr` (`DoubleToStr`), `StrToFloat`, `StringReplace` (`ReplaceAll`), `ExtractFileExt`, `realpath`;
- una fibra ha 64 KB di stack: ciò che scende in profondità va in una fibra sua (`SpawnFiber` con la misura).
