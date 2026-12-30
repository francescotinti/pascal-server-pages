# Oggetti Pascal nelle pagine

[English](en/OBJECTS.md) · **Italiano**

Le classi del sito si scrivono in Pascal, nel dialetto di Blaise (`BLAISE.md`), dentro il programma server, e
si rendono disponibili alle pagine come variabili già pronte: come i bean passati a una JSP con
`setAttribute`. (Una pagina può anche dichiarare classi sue, vedi `MANUALE.md`, «Classi nella pagina»: qui si
parla di quelle compilate nel programma.) Ci sono due vie:

- **`pspbean`** (consigliata): una riga per oggetto; il collegamento fra la classe e le pagine lo scrive un
  generatore. È il resto di questo documento.
- **a mano**, dentro `pspengine.pas`: serve solo per ciò che `pspbean` non copre. È in fondo.

Esempio completo e funzionante: `examples/negozio/` (programma, unità con due oggetti, due pagine).

## In breve

    PspBeans().Add('Carrello', 'TCarrello');                 // uno nuovo per ogni pagina
    PspBeans().AddShared('Listino', 'TListino', IlListino);  // uno solo per tutto il server
    PspRunHttpServer('negozio');

e in ogni pagina:

    <% Carrello.Aggiungi('pane', 2); %>
    <p><%= Carrello.Pezzi %> pezzi, <%= Listino.Prezzo('pane') %> <%= Listino.Valuta %></p>

## La classe

    uses pspbean;

    type
      TCarrello = class(TPspBean)
      private
        function GetPezzi: Int;
      public
        constructor Create; override;
      published
        procedure Aggiungi(const Articolo: string; Quanti: Int);
        function Conta: Int;
        function Riga(Numero: Int): TRiga;
        property Pezzi: Int read GetPezzi;
      end;

Tre cose da rispettare:

1. la classe deriva da `TPspBean`;
2. i metodi e le proprietà per le pagine stanno nella sezione `published`;
3. l'unità della classe è fra quelle date al generatore (qui sotto), e l'unità che il generatore scrive è nella
   `uses` del programma.

Che cosa vedono le pagine: **i metodi e le proprietà `published` della classe**, anche ereditati da un'altra
classe del sito, nient'altro (un metodo pubblico non esiste per le pagine). Una proprietà senza `write` è di
sola lettura anche nelle pagine.

## Il generatore

Blaise conserva, per i metodi `published`, solo nome e indirizzo, non parametri né proprietà: il collegamento
lo scrive un **generatore**, `tools/pspbeans`, che legge la sezione `published` delle classi e scrive un'unità
Pascal.

    tools/pspbeans/target/pspbeans --unit=negoziobeans --output=…/generated/negoziobeans.pas carrello.pas

Nel repository lo fa `build.sh` a ogni build, prima di compilare, per i tre siti d'esempio. I file generati
stanno nel repository (`examples/negozio/src/main/pascal/generated/negoziobeans.pas`): non si modificano a
mano, e se uno cambia va nel commit insieme alla classe che l'ha fatto cambiare.

## Tipi ammessi

| Dove | Tipi |
|---|---|
| parametri e risultati dei metodi | interi (`Int`…), `Int64`, `Boolean`, `string`, `Float64`, le date di Blaise (`TDate`, `TTime`, `TDateTime`, `TInstant`), i tipi enumerati delle unità del sito (per le pagine: il nome del valore, un testo), oggetti di una classe registrata |
| proprietà | gli stessi, meno gli oggetti |

Le date sono i record di `DateUtils`, gli stessi che le pagine hanno (`MANUALE.md`, «Date e ore»): una vista scrive
`Ordine.Creato.Date.Year`, `Ordine.Creato.ToString()`, `FormatDateTime('dd/mm/yyyy', Nota.Creata)`, e assegna
`Scadenza.Giorno := MakeDate(2026, 12, 19)`. Un campo solo non si assegna attraverso l'oggetto
(`Scadenza.Giorno.Day := 1` è un errore): si prende la data in una variabile, la si cambia e la si riassegna.
`TDuration` non è fra i tipi ammessi.

**Una data facoltativa.** Una proprietà `TDate` non può essere «vuota»: un campo non compilato dà la data zero
(`0000-00-00`), senza errore. Verso la base di dati la data zero parte come `NULL`: lo fanno `ParamDate` e
`ParamDateTime` (e `DB.Param` nelle pagine), senza nulla da scrivere nel DAO. In lettura `MapRow` salta i valori
nulli e la proprietà resta data zero: andata e ritorno coincidono. Chi vuole un errore per una data che manca lo
chiede prima (`TPspForm.Required`, oppure `Data.Year = 0`); una colonna `not null` lo dà comunque.

- Parametri per valore e `const`; `var` e `out` sono rifiutati dal generatore, e così i valori predefiniti.
- Niente overload, array o tipi generici come parametri; niente proprietà con indice (usa un metodo:
  `Riga(Numero)`); niente `Variant`.
- Un tipo non ammesso o due membri con lo stesso nome: **l'errore arriva dal generatore, cioè compilando**,
  con file, classe e membro. Un nome di variabile già usato (`Request`, `Session`, …) o una classe non
  registrata: l'errore arriva da `PspBeans().Add`, all'avvio. Non alla prima pagina.
- `PspBeans().Declarations('TCarrello')` restituisce le dichiarazioni che le pagine vedranno, una per riga:
  utile per controllare e per documentare.
- In una classe del sito non usare per un tipo nomi che cominciano per `vt` (`vtInteger`…): Blaise li ha già
  come costanti.

## Durata dell'oggetto

| Registrazione | Oggetto | Stato |
|---|---|---|
| `PspBeans().Add(nome, classe)` | creato con `Create` a ogni esecuzione di pagina | vuoto a ogni pagina: ciò che deve durare va in sessione o nella base dati |
| `PspBeans().AddShared(nome, classe, oggetto)` | uno solo per tutto il server | condiviso da **più richieste insieme**: i suoi metodi si proteggono con un blocco (`TPspLock`) |

La classe si indica **per nome**. L'oggetto è creato a ogni pagina, **anche se la pagina non lo usa**: il
costruttore dev'essere leggero (niente connessioni o letture di file lì dentro; si fanno al primo metodo che
ne ha bisogno). Il costruttore è `constructor Create; override;` senza parametri, e chiama
`inherited Create()`. Le registrazioni vanno fatte **prima** di avviare il server: dopo, `Add` solleva
un'eccezione.

## Che cosa vede l'oggetto della pagina che lo chiama

Dentro un metodo o una proprietà chiamati da una pagina, `TPspBean` offre (metodi protetti):

| Metodo | Equivale nelle pagine a |
|---|---|
| `GetSession('n')`, `SessionText('n')`, `SetSession('n', PspText(…))` | `Session['n']`: `GetSession` dà un valore dell'interprete (`TPspValue`), `SessionText` il testo; `SetSession` apre la sessione se non c'è |
| `GetApplication('n')`, `SetApplication('n', V)` | `Application['n']` |
| `LogInfo('…')`, `LogWarn`, `LogError`, `LogDebug`, `LogTrace`; `LogIsDebug()` | `Log.Info` e gli altri: una riga nei registri del server. Il logger dell'oggetto si chiama `site.NomeDellaClasse` (`site.TConfermaController`): nel file di `--log-config` si regola per classe, o per tutti con `site`. La riga porta l'identificativo della richiesta; funziona anche fuori da una pagina (senza identificativo) |
| `QueryString('n')`, `Form('n')`, `Cookie('n')`, `ServerVariable('n')` | i metodi di `Request` con lo stesso nome (il nome del campo distingue maiuscole e minuscole) |
| `Db().Prepare`, `Db().ParamText` (`ParamInteger`, `ParamFloat`, `ParamBoolean`, `ParamNull`), `Db().Execute`, `Db().EOF`, `Db().Next`, `Db().Field…`, transazioni | l'oggetto `DB` |

- È così che un oggetto «per pagina» risulta già riempito per il visitatore corrente: rilegge il suo stato
  dalla sessione o dalla base dati (vedi `TCarrello` nell'esempio).
- `Db()` è una sessione dati **a parte** da quella della pagina, comune agli oggetti durante la stessa
  esecuzione: l'istruzione che la pagina sta scorrendo non viene toccata; le transazioni della pagina e
  degli oggetti sono distinte; alla fine della pagina si chiude da sé. I valori vanno sempre come parametri
  (`Db().ParamText`…), mai incollati nell'SQL. I nomi delle basi sono quelli di `--db`.
- **Regola pratica:** le scritture che devono riuscire o fallire insieme si fanno tutte dalla pagina oppure
  tutte dall'oggetto. Esempio di ciò che non va: la pagina apre una transazione e salva l'ordine, l'oggetto
  scala il magazzino; se la pagina annulla, il magazzino resta scalato.
- **Un oggetto condiviso (`AddShared`) non vede la pagina**: `GetSession`, `Form`, `Db` e gli altri sollevano
  un'eccezione. Le richieste sono fibre che passano da un thread all'altro: se il metodo dell'oggetto fa
  un'attesa di rete la fibra può riprendere su un altro thread, e un oggetto che ricordasse «la pagina di
  questo thread» vedrebbe la sessione di **un altro visitatore**. Ciò che a un oggetto condiviso serve della
  pagina glielo passa la pagina come argomento. Un oggetto «per pagina» (`Add`), e quelli che lui
  restituisce, la pagina la vedono.
- Fuori da una chiamata di pagina sollevano un'eccezione.
- `Response` non è accessibile: l'oggetto restituisce valori, a scrivere è la pagina.

## Oggetti restituiti da altri oggetti

    PspBeans().AddClass('TRiga');                 // prima della classe che la nomina
    PspBeans().Add('Carrello', 'TCarrello');      // function Riga(Numero: Int): TRiga;

    <%! var R: TRiga; %>
    <% R := Carrello.Riga(1); %> <%= R.Quanti %> × <%= R.Articolo %> = <%= R.Importo %>

- `AddClass` registra una classe senza variabile; nelle pagine il tipo ha il nome della classe Pascal. Anche
  le classi di `Add` e `AddShared` si possono usare così.
- Un metodo può restituire o ricevere un oggetto di una classe registrata; una proprietà no.
- **Di chi è l'oggetto restituito: di nessuno.** Blaise conta i riferimenti: l'oggetto vive finché qualcuno
  lo tiene.
- `nil` è ammesso: la pagina lo riconosce con `if R = nil`; chiamare un metodo su `nil` è un errore della
  pagina, non un crash. Due variabili che tengono lo stesso oggetto sono uguali (`=`).
- Le pagine non creano oggetti del sito (`TRiga.Create` non esiste) e non li liberano.

## Errori

Un'eccezione sollevata dall'oggetto diventa un errore della pagina, con file, riga e colonna della chiamata e
il messaggio dell'eccezione; la pagina può prenderla con `try … except`. Il messaggio arriva al visitatore
solo in modalità sviluppo: non metterci dati riservati.

## Il programma

Un server con oggetti propri è `pspd` con le registrazioni davanti (`examples/negozio/src/main/pascal/negozio.pas`):

    program negozio;

    uses
      pspdmain, carrello, negoziobeans;

    begin
      RegistraNegozio();     // le PspBeans().Add…, in carrello.pas
      PspRunHttpServer('negozio');
    end.

`negoziobeans` è l'unità scritta dal generatore. Opzioni, file di configurazione e arresto sono quelli di
`pspd`. Il sito è un modulo PasBuild (`examples/negozio/project.xml`: dipende dal motore e da `basedb`),
elencato nel `project.xml` della radice: lo compila `./build.sh`, e il programma è
`examples/negozio/target/negozio`.

## Controller, moduli, DAO, file del sito: file per file

Il resto di questo documento è diviso per argomento nella cartella `oggetti/`:

| File | Che cosa c'è |
|---|---|
| [`oggetti/programma.md`](oggetti/programma.md) | ciò che c'è da sapere scrivendo controller, intercettori e viste; il dispatcher; più azioni per controller; errori e 404 in un punto solo |
| [`oggetti/controller.md`](oggetti/controller.md) | i controller («Model 2», MVC) e gli intercettori |
| [`oggetti/moduli-e-tabelle.md`](oggetti/moduli-e-tabelle.md) | `TPspForm` (validatori, regole dichiarate una volta, il blocco del campo nelle viste) e `TPspTable` |
| [`oggetti/dao.md`](oggetti/dao.md) | `TPspDao` e il DAO generico `TPspEntityDao`: mappatura, operazioni per chiave, la sessione |
| [`oggetti/dao-mappatura-e-query.md`](oggetti/dao-mappatura-e-query.md) | il seguito del DAO generico: proprietà `public`, enumerazioni e convertitori, `Formula`, `Where`, la ricerca per esempio, le associazioni, il linguaggio di query, `TPspEntitySession`, lo schema dalle classi |
| [`oggetti/file-del-sito.md`](oggetti/file-del-sito.md) | il file del sito (`--context`): oggetti, dipendenze, indirizzi, regole, entità |
| [`oggetti/autenticazione.md`](oggetti/autenticazione.md) | `TPspAuth`: chi è entrato, secondo fattore, token, OpenID Connect |
| [`oggetti/bottega.md`](oggetti/bottega.md) | come organizzare un sito, l'area riservata `/admin`, il confronto con Spring MVC |

## Sicurezza

Il metodo di un oggetto è codice Pascal senza i limiti delle pagine: può aprire file, processi e rete, e
**non è fermato dai limiti della pagina** (che contano le istruzioni dello script).
Quindi: ogni metodo controlla i suoi argomenti come se venissero da un estraneo, non riceve percorsi di
file né SQL dalla pagina, e non resta in attesa senza un proprio limite di tempo.

## Che cosa non c'è

- Le pagine non creano oggetti del sito: usano quelli registrati e quelli che ricevono dai metodi.
- Nessun accesso a `Response` dall'oggetto; di `Request` solo i quattro metodi elencati (non i file
  caricati né i valori ripetuti).
- Proprietà di tipo oggetto negli oggetti per le pagine (nei controller e nei servizi le riempie il file del sito); `Variant`; proprietà con indice; array come parametri; parametri `var` e `out`.
- Durata «per sessione» automatica: si ottiene con `Add` più `GetSession`/`SetSession`.

## A mano, in `pspengine.pas`

Serve per ciò che `pspbean` non copre: proprietà con indice (`Session['n']`), oggetti che devono scrivere
nella risposta. È il modo in cui sono fatti `Request`, `Response`, `Server`, `Session`, `Application`, `DB`.
Tre passi, tutti in `motore/src/main/pascal/pspengine.pas`:

1. **La classe**, derivata da `TPageObject` (un `TPspHostObject` dell'interprete con `Run`, l'esecuzione in
   corso: richiesta, risposta, sessione).
2. **I membri**: `HasMember(Member)` dice quali nomi esistono (in minuscolo; per gli oggetti di serie è un
   elenco, come `RequestMembers`); `Invoke(Member, Args, IsAssignment)` li esegue con un `case` sul nome,
   leggendo gli argomenti dalla lista `Args` (`TPspValue`) e restituendo un `TPspValue`. `IsAssignment` è
   vero quando la pagina scrive (`Oggetto.Nome := …`).
3. **Il legame con la variabile**, dove si costruisce l'ospite della pagina, accanto agli altri:
   `Result.AddObject('Cosa', Cosa)`.

Regole (un errore qui si vede solo a tempo di esecuzione):

- un nome nell'elenco di `HasMember` senza il suo ramo in `Invoke` dà alla pagina l'errore «… non c'è ancora
  in questa versione»;
- lo script non vede file, processi o rete: ogni membro si aggiunge uno per uno;
- un test per ogni metodo e proprietà, e una pagina in `tests/pagine` (la copre `server.snapshots.pas`).
