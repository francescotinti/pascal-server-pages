# Scrivere per Blaise e migrare da Free Pascal

Regole operative, ricavate portando questo progetto (20 000 righe) da Free Pascal a
[Blaise](https://github.com/graemeg/blaise) v0.16.2, poi alla v0.17.0 e al ramo principale fissato ora (`toolchain.version`; dal 2026-12-30 il commit `742b5a5`, che ha chiesto due cose: l'unità di un tipo va nominata nella `uses` di chi lo usa, e due nomi della libreria di base presi con `external name` sono cambiati: §2 e §5). Dalla v0.17.0 ogni indice è controllato, anche
su stringhe e array statici (`S[Length(S)]` è un `ERangeError`, non un byte a caso), e il compilatore rifiuta
la scrittura in un parametro `const`, il cambio del contatore di un `for` e un'implementazione che rinomina i
parametri: il progetto e le quattro librerie sono passati senza cambiare una riga.
A ogni aggiornamento vanno riprovate (`segnalazione/` ha i programmi). Lo stato del progetto è in `doc/TECNICO.md`; i difetti con i programmi
che li riproducono in `segnalazione/`. La versione per Free Pascal da cui si è partiti sta sul ramo `fpc`.

## 1. Strumenti

- Versioni fissate in `toolchain.version` (Blaise, PasBuild, la libreria `basedb`); `./toolchain.sh` le prepara sotto `~/.cache/psp`.
- Build e test con PasBuild, dalla radice: `./build.sh` (test di tutti i moduli), `./build.sh compile` (solo i programmi),
  `./build.sh compile -m pspd` (un modulo con le sue dipendenze). Il `project.xml` della radice è l'aggregatore; i moduli
  sono `motore/` (la libreria `psp`), `pspd/`, `tools/pspbeans/` e i siti di `examples/`.
  Disposizione obbligata di un modulo: `project.xml`, `src/main/pascal/`, `src/test/pascal/`, prodotti in `target/`.
- Un programma solo, fuori dal progetto:
  `~/.cache/psp/blaise/src/compiler/target/blaise --source X.pas --output X --unit-path CARTELLA`.
- Solo Linux x86-64.
- Guarda sempre l'esito della build: se fallisce resta il programma vecchio.

## 2. Il dialetto: differenze da Free Pascal

| Free Pascal | Blaise |
|---|---|
| `{$mode objfpc}{$H+}` | nessuna direttiva di modo: un dialetto solo |
| `Integer`, `Double` | `Int` (anche `Int32`, `Int64`, `UInt8`…), `Float64` |
| stringhe contate da 1; `S[1]` è un carattere | stringhe di **byte contate da 0**; `S[0]` è un numero (`UInt8`) |
| `Pos` dà 0 se non trova | `Pos` dà **−1** |
| `Copy(S, 1, N)` | `Copy(S, 0, N)` |
| `Oggetto.Metodo;` | `Oggetto.Metodo();` — parentesi obbligatorie senza argomenti (una proprietà no) |
| `Create` … `try/finally Free` | ARC su tutte le classi: niente `Free`, niente distruttori di sola pulizia |
| `out` | `var` |
| `TStringList`, `TObjectList` | `TList<String>`, `TList<T>`, `TOrderedDictionary<K, V>` (`Generics.Collections`) |
| `Inc(X)` | funziona; `traduci.py` lo riscrive `X := X + 1` per uniformità |
| `LineEnding` | `#10` |
| `in ['0'..'9']` su un carattere | confronti sui numeri dei byte (`(B >= 48) and (B <= 57)`) |
| `S := S + Chr(…)` in un ciclo | `TStringBuilder` (`Append`, `AppendByte`, `ToString()`) |
| `GetTickCount64` | `InstantNow().ToUnixMillis()` (`DateUtils`) |
| `InterlockedExchange`, sezioni critiche | un blocco del sistema operativo (`TPspLock` in `psplock.pas`, che è `TDbLock` di `basedb`) |

Nomi che mancano e con che cosa si sostituiscono:

| Manca | Al suo posto |
|---|---|
| `IntToHex` | c'è dalla v0.17.0-SNAPSHOT |
| `StringOfChar` | `DupeString` |
| `Now` | `InstantNow()`; l'ora del posto è `LocalNow(SystemOffset())` (`DateUtils`) |
| `TDateTime` come numero reale, `FormatDateTime`, `EncodeDate` | i record di `DateUtils`: `TDate`, `TTime`, `TDateTime`, `TDuration`, `TInstant` (`MakeDate`, `ToString()`); per scrivere una data in un formato `PspDateFormat` (`pspdate.pas`) |
| `FloatToStr`, `StrToFloat` | `PspFloatText`, `PspParseFloat` (`pspscript.pas`) |
| `StringReplace` | `ReplaceAll` |
| `TStringList.Delimiter`, `Names`, `Values` | codice proprio su `TList<String>` |

Funzionano, provati: puntatori a metodo (`procedure of object`), vettori aperti con `['a', 'b']`,
`class of T` con costruttore virtuale, `virtual; abstract`, valori predefiniti dei parametri, `is`,
`raise;` dentro `on E: … do`, `on EClasse do` senza variabile, funzioni annidate, `Exit(valore)`,
`case` su stringhe, variabili globali inizializzate, `/` fra interi (dà un reale), `ClassName`.

Dal commit `742b5a5`: un tipo si usa solo se la sua unità è nella `uses` di chi lo scrive. Prima
`TList<String>` compilava anche in un'unità che non nominava `Generics.Collections`, se la nominava
un'altra; ora è «Unknown type … which is not in the uses clause», e il messaggio dice l'unità da aggiungere.

## 3. Trappole che il compilatore non segnala

Sono le più costose: il programma compila e fa un'altra cosa.

1. **Indici e `Pos`**: ogni `Pos(…) > 0` diventa `>= 0`; ogni `Copy`, ogni indice, ogni ciclo su una
   stringa va riletto. È l'errore più frequente.
2. **`Format('%.2d')`**: dalla v0.17.0-SNAPSHOT mette gli zeri come Free Pascal (prima no, in silenzio).
3. **`StrToIntDef` ha altre regole** (Free Pascal accetta uno spazio davanti; `$1F` e `0x1f` ora li accetta anche Blaise): dove
   la risposta dev'essere quella della versione di partenza serve una funzione propria (`PspParseInteger` in `pspscript.pas`).
4. **Un'enumerazione con nomi `vt…`** è nascosta dalle costanti di sistema, senza errore.
5. **ARC e riferimenti circolari**: due oggetti che si tengono a vicenda non si liberano mai. Si
   scioglie a mano (`ReleaseHost` in `pspengine.pas`).
6. **Variabili per thread**: una fibra può riprendere su un altro thread. Mai per i dati di una richiesta.
7. **Una graffa dentro un commento `{ … }`** lo chiude (`{id}` in un indirizzo): usare le tonde.

Segnalate dal compilatore, ma con un messaggio che non aiuta:

- un riferimento a classe non può essere `nil` («argument type mismatch»): si passa un oggetto che lo contiene;
- una proprietà ereditata da un'altra unità, usata senza `Self.`, dà «Undeclared variable»: farne una
  funzione (`Db()`).

Date (`DateUtils`), segnalate nella issue 292 di `graemeg/blaise`: `ParseDate`, `ParseTime`, `ParseDateTime` e
`MakeDate` **non controllano che la data esista** (`2026-02-30` passa) e non guardano il testo che segue; per un
testo arrivato da fuori si usano `PspParseDateText`, `PspParseTimeText`, `PspParseDateTimeText` (`pspdate.pas`).
`TInstant` conta nanosecondi in 64 bit: `DateAddDays`, `DateDiffDays` e `MakeInstantUtc` danno un valore sbagliato,
senza errore, fuori dagli anni 1678–2262.

## 4. Che cosa non usare (difetti di Blaise)

I difetti di questa tabella sono stati corretti in Blaise il 2026-12-18 (issue 280) e con il commit fissato
ora non si riproducono più, tranne l'ultimo, che è nuovo. Le righe rimaste sono quelle il cui rimedio è
ancora nel codice (`doc/TECNICO.md`, «Difetti di Blaise»). Tolte perché si possono usare di nuovo:
`ReadFile`, `DoubleToStr`, `GetEnvironmentVariable`, `ParamStr`, `GetCurrentDir`, `ListDirectory`,
`case Funzione(…) of` su un testo, `ReadTimeoutMs` e `WriteTimeoutMs`.

| Non usare | Perché | Al suo posto |
|---|---|---|
| `@Testo[i]` su un parametro | rilascia il testo una volta di troppo | `Pointer(Testo)` |
| `@Result`, `@Parametro` | il compilatore si ferma («address taken of promoted register») | copiare in una variabile locale |
| `TTcpServer.Serve`, `TFiberMutex`, `TFiberWaitGroup` | cadevano sotto carico; ora reggono, ma le pagine vanno dal 15 al 25% più piano (da decidere) | ciclo di accettazione proprio (`psphttp.pas`), `TPspLock`, niente fibre figlie |
| una fibra nuova per richiesta | la memoria ora torna; riusarle costa meno | fibre riusate |
| `THttpFiberServer` | 40 ms a richiesta, corpo non letto | `psphttp.pas` |
| un metodo `abstract` lasciato senza corpo da una classe intermedia di un'altra unità | dopo una ricompilazione a pezzi il programma non parte («undefined symbol») | un corpo che solleva un'eccezione nella classe base; `./build.sh clean` |

Una fibra ha 64 KB di stack: ciò che scende in profondità (l'interprete) va in una fibra con lo stack
dichiarato (`SpawnFiber` con la misura).

## 5. Librerie C

- Una funzione di libc: `function c_malloc(Size: UInt64): Pointer; external name 'malloc';`
- Una funzione della libreria di base di Blaise presa per nome (`external name '_FdWrite'`) segue i nomi
  di Blaise, che possono cambiare: dal commit `742b5a5` `WouldBlock` e `Interrupted` sono `_WouldBlock` e
  `_Interrupted`. Col nome vecchio il programma compila e non parte («undefined symbol»): si vede solo
  avviandolo. L'elenco dei nomi che restano è nei sorgenti di Blaise (`uRtlNames.pas`).
- Una libreria che può mancare si carica con `dlopen` e si chiama tramite puntatori a funzione
  (`TTipo = function(…): …; cdecl;`, `Variabile := TTipo(c_dlsym(Libreria, 'nome'))`): il programma
  parte anche senza, e per compilare non serve il pacchetto di sviluppo (`basedb.postgres`, `basedb.mysql` nella libreria `basedb`).
  Caricarla all'avvio, quando c'è un thread solo.
- Una libreria collegata direttamente (SQLite, libgd, TurboJPEG) vuole il pacchetto di sviluppo per
  compilare e `LIBRARY_PATH` con `/usr/lib64`: altrimenti nel programma finisce il nome senza versione
  (`libsqlite3.so`) e su una macchina normale non parte. `build.sh` lo controlla.
- Testo verso il C: `Pointer(Testo)` se basta leggerlo subito, altrimenti una copia con `malloc` che
  finisce con uno zero (`ToC`), liberata dopo la chiamata. Testo dal C: `BytesToString(P, strlen(P))`.
- Strutture del C: memoria presa con `malloc`, campi scritti e letti con `memcpy` alle loro posizioni,
  passando per una variabile locale (`PutInt64`, `GetPointer` in `basedb.mysql`). Le posizioni si
  controllano sull'intestazione della libreria, non a memoria.
- Niente funzioni C che escono con `longjmp` (libjpeg): il programma cadrebbe.

## 6. Migrare un'unità da Free Pascal

1. **Parte ripetitiva**: `tools/traduci.py ORIGINE.pas DESTINAZIONE.pas` (tipi, parentesi,
   `Copy(X, 1, N)`, `out`, `try/finally` con soli `Free`). Non sovrascrive una destinazione che esiste.
   L'elenco di ciò che lascia a mano è in testa al file.
2. **A mano, in quest'ordine**: indici e `Pos` (sezione 3); contenitori
   (`TStringList`, `TObjectList`); distruttori da togliere; ciò che è nella tabella della sezione 4;
   stato condiviso fra richieste dietro un `TPspLock` creato all'avvio.
3. **Compila**, correggi; il compilatore trova le parentesi mancanti e i tipi, non gli indici.
4. **Confronta il comportamento, non il codice**: stessa richiesta al programma di partenza e a quello
   nuovo, stessa risposta. Qui le risposte della versione Free Pascal sono registrate: `./build.sh snapshot`
   le pretende dal server per le pagine (`tests/attese`), e i test del motore pretendono l'uscita di
   moduli e tabelle di `tests/riferimento/tabella-modulo.txt`. È l'unico controllo che trova gli errori
   della sezione 3. Prima, la porta dev'essere libera (`ss -ltn`): un server vecchio rimasto acceso
   risponde al posto del nuovo.
5. **Memoria**: un ciclo di qualche centinaio di migliaia di richieste o chiamate, a due lunghezze
   diverse, misurato **da fuori** con `/usr/bin/time -f %M` o `VmRSS` del processo giusto (`$!` su una
   riga sua). Da dentro `/proc/self/status` si legge vuoto. Se cresce: dividere (driver da solo,
   strato sopra, server), e solo dopo fare ipotesi.
6. **Carico**: `ab` con più connessioni insieme e i thread predefiniti; cadute e blocchi escono lì.

Ciò che in Free Pascal passava per le informazioni di tipo (`published`, RTTI) qui passa per un
generatore di codice (`tools/pspbeans`, `motore/src/main/pascal/pspbeangen.pas`): `build.sh` rigenera a ogni build.

## 7. Dopo la migrazione

- Su `main` c'è una versione sola, quella per Blaise. La versione per Free Pascal sta sul ramo `fpc` (tag
  `fpc-ultima`) e si tocca solo per correggere difetti: le due non si tengono allineate.
- Una funzione nuova per le pagine va anche in `tests/pagine`, e la sua risposta in `tests/attese`
  (`./build.sh snapshot -p record`, poi si guarda la differenza), così il confronto la copre.
- Una pagina di confronto sbagliata dà 500 e, registrata così, sembra giusta: guardare il corpo prima di
  registrare.
- Una differenza trovata dal confronto non è per forza di Blaise: tre volte era un difetto della
  versione Free Pascal (ora di sessione, `:n::tipo`, `int unsigned` con FPC 3.2.2).
