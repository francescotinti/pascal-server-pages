# Pascal Server Pages su Blaise

La seconda versione del progetto, scritta nel dialetto di [Blaise](https://github.com/graemeg/blaise) e
compilata con [PasBuild](https://github.com/graemeg/PasBuild). Quella per Free Pascal (`../src`) resta la
versione completa: questa esegue già le pagine, ma senza moduli, sessioni e dati.

    ./build.sh            # prepara gli strumenti se mancano, poi «pasbuild test»: attesi 68 test verdi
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
| `pspengine.pas` | il motore: inclusioni dentro la radice, `before.psp`, cache, oggetti delle pagine, errori riportati alla pagina | 10 |
| `pspformat.pas` | date come numeri reali, `FormatDateTime` | 1 |
| `psppaths.pas` | percorso chiesto → file da servire, con i divieti (portata) | 8 |
| `psppassword.pas` | impronte delle parole d'ordine, token (portata: impronte intercambiabili) | 6 |
| `pspratelimit.pas` | limite ai tentativi (portata) | 5 |
| `pspserver.pas`, `pspd.pas` | il server: file statici, pagine, `404.psp` e `500.psp` del sito, dettaglio degli errori con `--dev` | `prova.sh` |

`confronta.sh` chiede le pagine di `../tests/pagine` al server per Free Pascal e a questo e pretende lo
stesso stato, le stesse intestazioni e lo stesso corpo, byte per byte; di una pagina che fallisce, lo
stesso file, riga, colonna e tipo d'errore. Oggi: 23 indirizzi, nessuna differenza.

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
  `Status`, `ContentType`), `Request` (`QueryString`, `QueryCount`, `QueryItem`, `ServerVariables`,
  `Request['nome']`), `Server` (`HTMLEncode`, `URLEncode`, `URLDecode`, `RateLimit`, `RateRetryAfter`,
  `RateClear`, `RandomToken`, `TokenHash`). Gli altri membri che la versione per Free Pascal ha, e
  `Session`, `Application`, `DB`, danno l'errore «… non c'è ancora in questa versione».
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

## Che cosa manca

- **Moduli (POST), cookie, sessioni.** Il server HTTP della libreria non legge il corpo delle richieste
  e non dà la query string com'è arrivata: serve un nostro strato HTTP sopra `Net.Tcp`.
- **Dati.** Nessuna libreria per le basi di dati: serve un collegamento a `libsqlite3`.
- **Il resto**: `Application`, file caricati, immagini, posta (la libreria ha `Net.Smtp`), controller e
  viste (`pspbean`), `Server.Route`, `global.psp` all'avvio, registro delle richieste, arresto ordinato.

## Difetti del server HTTP della libreria (Blaise v0.16.2)

Misurati qui, anche con un programma minimo che usa solo `THttpFiberServer`:

- **memoria**: cresce a ogni connessione chiusa e non torna (circa 300 byte nel programma minimo, fino a
  800 nel nostro): 100 000 connessioni, 30–80 MB. Sulle connessioni persistenti non cresce.
- **connessioni persistenti lente**: intestazioni e corpo partono in due invii, e la seconda richiesta
  sulla stessa connessione aspetta circa 40 ms (Nagle). Con una connessione per richiesta, come fa nginx
  per impostazione predefinita: circa 20 000 richieste al secondo, pagine comprese (Free Pascal: 18 400).
- **HTTP/1.0**: a una richiesta senza `Connection` risponde `keep-alive` e non chiude (`ab` senza `-k`
  resta in attesa: usare `ab -H "Connection: close"`).

Sono un motivo in più per scrivere il nostro strato HTTP; il primo e il secondo vanno segnalati a chi
mantiene Blaise.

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
