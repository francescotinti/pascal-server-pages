# L'interprete (`pspscript.pas`)

[English](../en/technical/interpreter.md) · **Italiano**

Fa parte di [`TECNICO.md`](../TECNICO.md).

Legge il testo prodotto dal traduttore, costruisce un albero una volta sola e lo esegue a ogni richiesta.
L'albero compilato (`TPspCode`, `TPspNode`) sta in cache ed è condiviso fra le richieste: **in esecuzione non
si scrive mai in un nodo**, se serve se ne crea uno nuovo. Una pagina modificata (o un suo file incluso, o
`before.psp`) è riletta alla richiesta dopo: la cache guarda data di modifica e dimensione di ogni file da cui
la pagina dipende.

- **Capisce**: `var`, `const`, `type` (record, nomi di tipo, classi), procedure e funzioni (parametri per
  valore, `const`, `var`; variabili locali; `Result`; `forward`; ricorsione), `if`, `while`, `repeat`,
  `for … to/downto`, `case` (anche con intervalli), `try … except`, `try … finally`, `Exit`, `Break`,
  `Continue`; interi a 64 bit, reali, stringhe, caratteri, booleani, `array of`, record.
- **Funzioni predefinite**: `Write`, `IntToStr`, `StrToInt`, `StrToIntDef`, `FloatToStr`, `StrToFloat`,
  `Length`, `Copy`, `Pos`, `Trim`, `UpperCase`, `LowerCase`, `Inc`, `Dec`, `Chr`, `Ord`, `Abs`, `Round`,
  `Trunc`, `SetLength`, `Delete`, `Insert`, `High`, `Low`.
- **Il Pascal che le pagine vedono** è quello classico, non il dialetto di Blaise: stringhe contate da 1,
  `Pos` dà 0 se non trova. `and` e `or` valutano sempre tutti e due gli operandi. `StrToInt` di un testo
  che non è un numero è un errore. `Inc(X, N)` e `Dec(X, N)` con due argomenti sono accettati; `Abs` di un
  intero dà un intero; `div` con un reale è un errore.
- **I controlli sui tipi avvengono eseguendo**, non leggendo: un'assegnazione col tipo sbagliato è un errore
  d'esecuzione su quella riga, non di compilazione.
- **Errori**: in italiano, con file, riga e colonna della pagina (o del file incluso). Errore di
  compilazione: la posizione del nome incriminato; errore d'esecuzione: l'inizio dell'istruzione. I nomi
  escono in minuscolo.
- **Isolamento**: lo script non vede file, processi o rete; solo le funzioni predefinite e gli oggetti
  registrati uno per uno (`TPspHost`).
- **Limiti per esecuzione**: venti milioni di istruzioni, 8 MB di output, 8 MB per un testo composto con `+`
  (`MaxText`), 200 chiamate una dentro l'altra, annidamento di espressioni e istruzioni, un milione di oggetti. Superarli dà un «errore di limite» con
  riga e colonna, che `except` non prende, e un 500; il server continua. Non c'è un tetto di tempo né di
  memoria complessiva per pagina: i tetti sono sulle istruzioni eseguite e sulla lunghezza di ogni testo. Ogni pagina gira nella fibra della connessione,
  con 4 MB di stack (riservati, non occupati).
- **Non ci sono**: array di lunghezza fissa, insiemi, `with`, `raise`, `on E: … do`, costanti locali,
  procedure annidate, `Variant`.
- Un letterale reale con più di 15 cifre o un esponente oltre ±22 può differire nell'ultima cifra da ciò che
  scriverebbe Free Pascal; `FormatNumber` di un numero enorme (`1.5e300`) scrive tutte le cifre. Di
  `FormatDateTime` mancano i codici `t`, `c` e `ddddd` (errore che lo dice).
- **Date**: i tipi sono record che l'ospite dichiara (`TPspHost.AddRecordType`): uno solo per tutto il programma,
  creato all'avvio, condiviso fra le richieste e mai modificato. Un membro che non è un campo è una funzione
  dell'ospite di nome «tipo.membro» che riceve il record per primo (`CallHost`). Come ogni record si copiano
  all'assegnazione; non si confrontano con `=`, non si scrivono con `Write`, non si conservano in `Session`.
  `ParseDate` e `MakeDate` non controllano che la data esista e non guardano che cosa segue il testo (è così in
  Blaise): i controlli sono funzioni nostre, `IsDate`, `IsTime`, `IsDateTime` su un testo e `IsValidDate`,
  `IsValidTime`, `IsValidDateTime` su un valore. `DateAddDays` e `DateDiffDays` di Blaise passano per un istante
  (nanosecondi in 64 bit): fuori dagli anni 1678–2262 danno una data sbagliata senza errore. Verso una base di
  dati una data parte coi `BindDate`, `BindTime`, `BindDateTime` di `basedb` (PostgreSQL la riceve col suo tipo,
  le altre come testo ISO); `DB.FieldDate`, `DB.FieldTime` e `DB.FieldDateTime` leggono una colonna di data o un
  testo ISO a numeri interi (`AsDate`, `AsTime`, `AsDateTime`, `DbParseIsoDateTime`), di qualsiasi anno; di una
  data `DB.FieldFloat` è un errore. Negli oggetti del sito (`pspbean`) `TDate`, `TTime`, `TDateTime` e `TInstant`
  sono tipi ammessi per proprietà, parametri e risultati; `CopyTo`, gli argomenti delle azioni, `MapRow` e `PspJsonOf`
  (testo ISO) li conoscono (`doc/OGGETTI.md`). La data zero (`0000-00-00`) parte come `NULL` (misurato il 2026-12-19: scritta come testo,
  PostgreSQL la rifiuta, MariaDB e MySQL 8 in un `cast` la accettano, SQLite la tiene). Un `TInstant` parte con `BindInstant` (ora universale; `timestamptz` su
  PostgreSQL) e si rilegge con `DB.FieldInstant` (`AsInstant`), solo per gli anni 1678–2261. Il numero reale di `AsMoment` serve ancora solo a `DB.Field`, che scrive
  una data come la scriveva SQLdb (`9-12-26`).

## Classi nelle pagine

Una pagina può dichiarare classi (`type T = class … end`) e creare oggetti. Le pagine di prova stanno in
`tests/pagine-classi` e le prova `server.livetests.pas`. Come si scrivono è nel manuale (`MANUALE.md`, «Classi nella
pagina»).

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
- **Come è fatto**: un oggetto è un `TPspInstance` (valore `vkInstance`, tipo `tyClass`); un metodo è una
  procedura dello script con `Self` nella casella 1, chiamata passando per l'elenco dei metodi della classe
  dell'oggetto (`nkCallMethod`); `Classe.Create` è `nkNew`.
- **Memoria**: l'esecuzione tiene l'elenco degli oggetti creati e a fine pagina ne svuota i campi
  (`ReleaseInstances`): con l'ARC due oggetti che si tengono a vicenda non verrebbero mai rilasciati.
  Misurato con `server.livetests.pas`: 6000 richieste da mille oggetti a coppie l'una, memoria ferma (da 19 368 a
  19 432 kB). Il tetto è un milione di oggetti per pagina.
- **Confine con l'ospite**: un oggetto della pagina dato a un oggetto del sito è un errore d'esecuzione; una
  classe della pagina non può avere il nome di un tipo dell'ospite.
- **Oggetti in `Session` e `Application`**: chi li conserva lo dichiara (`TPspHostObject.AcceptsPageObjects`).
  L'argomento è serializzato (nome della classe, poi nome e valore di ogni campo, con le lunghezze scritte;
  array, record e oggetti dentro l'oggetto compresi) in un valore `vkSnapshot`, che `PspEncodeStored` scrive
  col marcatore `o`; alla lettura nasce un oggetto nuovo della classe che la pagina dichiara con quel nome,
  senza eseguire il costruttore, e i campi si riempiono per nome secondo il tipo di oggi. È una copia:
  nessun oggetto è condiviso fra richieste. Limiti: 32 livelli (un ciclo è un errore), niente oggetti
  dell'ospite nei campi, riferimenti condivisi duplicati; un oggetto compilato del sito che legge quella
  chiave riceve un errore (`ForBean` in `pspengine.pas`).
- **Interfacce** (`type I = interface … end`, `interface(Base)`, `class(Base, I1, I2)`): un'interfaccia è
  un `TPspType` di tipo `tyClass` con `IsInterface`, senza campi, coi metodi tutti senza corpo; non entra in
  `TPspCode.Classes` e non si crea. La classe tiene in `Interfaces` quelle che realizza (anche quelle della
  base) e `CheckImplements` controlla alla compilazione che abbia ogni metodo, `public` e con la stessa
  intestazione. `DescendsFrom` vale anche per un'interfaccia (assegnazioni, parametri, `is`, oggetti
  conservati). Una chiamata da una variabile del tipo dell'interfaccia è un `nkCallMethod` con `ByName`: la
  posizione del metodo nell'interfaccia non è quella nella classe, quindi all'esecuzione il metodo si cerca
  per nome nella classe dell'oggetto (dall'ultimo: vale anche uno ridichiarato senza `override`).
- **Non c'è**: metodi di classe, overload, proprietà con indice, proprietà e GUID nelle interfacce,
  distruttori, `as` e le
  conversioni di tipo.
- Parole riservate in più: `class`, `constructor`, `destructor`, `inherited`, `is`, `interface`.

Il sito che le usa è `examples/bottega`: i pezzi di pagina che tornano più volte sono classi dichiarate in
`examples/bottega/views/before.psp` (`TComponente` con `Scrivi` astratto; `TVetrina`; `TCampo` con
`TCampoTesto` e `TCampoParola`; `TPassi`) e le viste scrivono
`TCampoTesto.Create('nome', 'Nome', 'text').Scrivi`. La scheda di un prodotto mostra i «Visti di recente»: un
oggetto `TVisti` delle viste tenuto in `Session`, senza una riga di codice compilato; si ricorda solo a chi ha
già una sessione, perché una pagina pubblica non ne apra.
