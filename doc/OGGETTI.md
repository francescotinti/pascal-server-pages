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
| parametri e risultati dei metodi | interi (`Int`…), `Int64`, `Boolean`, `string`, `Float64`, le date di Blaise (`TDate`, `TTime`, `TDateTime`, `TInstant`), oggetti di una classe registrata |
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

### Controller, intercettori e viste

Sono descritti più sotto («Controller: il codice prima della pagina»): indirizzi con parametri,
`Get`/`Post`/`Handle`, token dei moduli (403), 405, `OnError`, intercettori, `--views`, `TPspForm`,
`TPspTable`, `TPspDao`, JSON. Da sapere scrivendoli:

| | |
|---|---|
| Registrazione | `PspBeans().AddController('/nota/{id}', TNotaController)`; `AddInterceptor(TClasse)`, `AddInterceptorFor('/admin', TClasse)` |
| Oggetti riempiti dal controller | la classe deriva da `TPspBean` e passa dal generatore: `CopyTo`, `MapRow` e `PspJsonOf` trovano le proprietà dall'elenco che il generatore scrive |
| `TPspForm`, `TPspTable` | `Add('Modulo', 'TPspForm')`: il loro collegamento è già nel motore (`pspstdbeans.pas`) |
| Dati in un DAO | `Db()` è una funzione; un metodo per tipo: `Db().ParamText`, `ParamInteger`, `ParamFloat`, `ParamBoolean`, `ParamNull` |
| Basi per `TPspDao` | la chiave doppia (`EPspDuplicateKey`) è riconosciuta su SQLite, PostgreSQL e MySQL; un sito intero è provato solo su SQLite |
| `InTransaction(Base, @Lavoro)` | `TPspDaoWork = procedure of object` |
| JSON | `TPspJsonObject`, `TPspJsonArray` di `pspjson` (`AddText`, `AddInteger`, `AddFloat`, `AddBoolean`, `AddNull`, `AddObject`, `AddArray`), poi `Json(Risposta.Text())`; i numeri reali escono come `12.5` |
| `Bind`, `OneOf`, `LoadFromSession` | `['nome', 'testo']` |
| Dialetto | parentesi nelle chiamate senza argomenti, `Int`, `Float64`, niente `Free` |

**Portare un'unità scritta per Free Pascal**: `tools/traduci.py SORGENTE DESTINAZIONE` fa la parte ripetitiva
(parentesi, `Db()`, `Int`, parametri per tipo, `try`/`finally` con soli `Free`); non sovrascrive un file che c'è già; in testa allo script c'è l'elenco di ciò che resta a mano e che
il compilatore non sempre segnala (stringhe da 0, `StrToIntDef`, liste, sessione). Vedi `BLAISE.md`, «Migrare
un'unità da Free Pascal».

Una variabile condivisa fra richieste (nella bottega: «le foto vecchie sono da cercare», in `adminconfig.pas`)
sta dietro un `TPspLock` creato all'avvio, non in una variabile del controller.

#### Il dispatcher

Chi trova il controller di un indirizzo e lo esegue è una classe a sé, `TPspDispatcher` (unità
`pspdispatch`): il `DispatcherServlet` di Spring. Ogni passo è un metodo virtuale:

| Passo | Metodo | Di suo |
|---|---|---|
| trova | `Find(Method, RawPath, Params, Allowed)` | il primo modello registrato (`AddController`, `AddAction`) che corrisponde; fra le azioni di quel modello, quella del metodo |
| crea | `NewController(Handler, Context)` | un controller nuovo per la richiesta |
| protegge | `Guard(Handler, Context, Path)` | le regole `<protect>` del file del sito: rimanda chi non è entrato, 403 a chi non ha il ruolo |
| attorno | `Applies(Interceptor, Path)` | gli intercettori di quell'indirizzo: `Before`, poi `After` al contrario |
| invoca | `Invoke(Controller, Context)` | `Controller.Handle()` |
| errore | `Failed(Controller, Context, E)` | `Controller.OnError(E)`, poi la classe degli errori del sito |
| non c'è | `MissingEntry` | nessun indirizzo corrisponde: la classe degli errori del sito, se c'è |
| non ammesso | `NotAllowedEntry` | l'indirizzo ha azioni, ma non per quel metodo: la stessa classe (`NotAllowed`), con 405 e `Allow` già messi |
| fallita | `PageFailedEntry` | pagina, vista o controller falliti senza che nessuno gestisse l'errore: la stessa classe (`PageFailed`), prima di `500.psp` |

Un sito che vuole cambiarne uno deriva la classe e la consegna prima di avviare il server:

    type
      TMioDispatcher = class(TPspDispatcher)
      protected
        procedure Invoke(Controller: TPspController; Context: TPspBeanContext); override;
      end;

    PspSetDispatcher(TMioDispatcher);
    PspRunHttpServer('sito');

Il dispatcher è uno per tutto il server e serve più richieste insieme: nei suoi campi non va nulla di
una richiesta. Senza `PspSetDispatcher` il comportamento è quello descritto in questo documento.

#### Più azioni per controller

Con `AddController` una classe serve un indirizzo e ha `Get` e `Post`. Con `AddAction` una classe ha
più **azioni**, cioè metodi `published`, e ognuna si lega a un metodo HTTP e a un
indirizzo: è `@GetMapping` / `@PostMapping` su un metodo, scritto in una tabella invece che sopra il metodo.

    type
      TAdminOrdiniController = class(TAdminController)
      published
        procedure Elenco;
        procedure Scheda(const Codice: string);
        procedure CambiaStato(const Codice, Stato: string);
      end;

    PspBeans().AddAction('GET',  '/admin/ordini',          'TAdminOrdiniController', 'Elenco');
    PspBeans().AddAction('GET',  '/admin/ordini/{codice}', 'TAdminOrdiniController', 'Scheda');
    PspBeans().AddAction('POST', '/admin/ordini/{codice}', 'TAdminOrdiniController', 'CambiaStato');

- La classe si indica **per nome**, come gli oggetti delle pagine: il collegamento lo scrive il generatore,
  che quindi deve ricevere anche le unità dei controller (`pspbeans … src/main/pascal/models/*.pas src/main/pascal/controllers/*.pas`: così fa `build.sh` per la bottega).
  Un nome di classe o di azione sbagliato ferma il programma all'avvio; una funzione nella sezione
  `published` di un controller, o un parametro di un tipo non ammesso, ferma la build.
- Metodi: `GET` (vale anche per `HEAD`), `POST`, `PUT`, `PATCH`, `DELETE`. Uno stesso modello può avere
  un'azione per metodo, non un'azione e un `AddController` insieme.
- Fra modelli diversi vince il primo registrato che corrisponde all'indirizzo, come sempre. Se quel modello
  non ha un'azione per il metodo della richiesta la risposta è **405** con l'intestazione `Allow`
  (`GET, HEAD, POST`): un modello registrato dopo non la scavalca.
- Un metodo che non è `GET` o `HEAD` vuole il token dei moduli, come `Post` (403 senza; `PostNeedsToken`
  per dire di no). Il token sta nel campo `token` (del modulo o del corpo JSON) oppure nell'intestazione
  `X-CSRF-Token`.
- **Corpo JSON** (`Content-Type: application/json`, con `POST`, `PUT`, `PATCH`, `DELETE`): i campi
  dell'oggetto arrivano dove arrivano quelli di un modulo, quindi negli argomenti dell'azione e nelle
  proprietà di un argomento `TPspRequestData`, con le stesse regole (tipi, date, 400 se un valore non ha la
  forma giusta). `null` è un campo che manca; una lista o un oggetto dentro riempiono una proprietà dello
  stesso nome (qui sotto), e a un argomento di testo arrivano come testo JSON compatto; un corpo che non è un oggetto JSON valido riceve 400 prima dell'azione. `RequestBody` dà il
  corpo com'è arrivato. È l'`@RequestBody` di Spring.
- **Un indirizzo API** si dichiara nel file del sito: `<action method="POST" path="/api/prodotti"
  class="TApiProdotti" action="Crea" api="true"/>` (anche su `<controller>`). Cambia tre cose: il token dei
  moduli non serve (chi chiama non è un browser con la sua sessione, si presenta a ogni richiesta); un
  corpo che un modulo di un altro sito potrebbe inviare (`application/x-www-form-urlencoded`,
  `multipart/form-data`, `text/plain`) è rifiutato con **415**; gli errori sono sempre JSON, anche quelli
  degli intercettori attorno. `IsApi` lo dice al controller.
- **Chi chiama un'API** lo decide il sito, in un intercettore: `BearerToken` dà il token
  dell'intestazione `Authorization: Bearer …`, `SecretMatches(Dato, Atteso)` lo confronta a tempo costante,
  `Unauthorized('…')` risponde 401 con `WWW-Authenticate: Bearer`. Il motore dà il meccanismo, non emette
  token: da dove vengono (una chiave nell'ambiente, una tabella) è del sito.

      function TGuardiaApi.Before(Controller: TPspController): Boolean;
      begin
        Result := SecretMatches(BearerToken(), Chiave);
        if not Result then
          Unauthorized('serve un token');
      end;

      <interceptor path="/api" class="TGuardiaApi"/>

  **Senza un intercettore così, un indirizzo `api="true"` è aperto a chiunque**: il token dei moduli non lo
  protegge più.
- **CORS**, per chi chiama da un browser di un altro sito: `<cors path="/api"
  origin="https://app.example.it"/>` nel file del sito (più origini separate da spazi, oppure `*`;
  `methods`, `headers`, `max-age` se non bastano `GET, POST, PUT, PATCH, DELETE`, `Authorization,
  Content-Type` e 600 secondi). All'origine ammessa il server aggiunge `Access-Control-Allow-Origin` e
  risponde da sé alla domanda `OPTIONS` del browser; alle altre non dice nulla. I cookie non sono mai
  concessi (`Access-Control-Allow-Credentials` non c'è).
- **L'esempio completo** è nella bottega: `controllers/apiprodotticontroller.pas` (`/api/prodotti`: elenco a
  pagine, scheda, crea, riscrivi, togli dalla vendita) e le righe di `context.xml`. Leggere è libero; per
  scrivere serve un token personale («Chi è entrato», più sotto) che un utente dell'area riservata crea dal
  suo profilo, con l'ambito `scrittura` e un ruolo che cambia il catalogo: lo dice una regola
  (`<protect path="/api/prodotti" methods="POST, PUT, DELETE" role="amministratore, catalogo"
  scope="scrittura"/>`), non il controller. Ogni scrittura va nel registro dell'area riservata, a nome
  dell'utente e con l'identificativo del token. Chi chiama lo manda così:

      curl -H 'Authorization: Bearer psp_…' -H 'Content-Type: application/json' \
           -d '{"nome":"Lampada","prezzo":1990,"categoriaId":1}' http://127.0.0.1:8091/api/prodotti

- **Oggetti dentro oggetti e liste** (come fa Jackson): una proprietà published di una classe
  `TPspRequestData` può essere un'altra classe `TPspRequestData` oppure `TList<TClasse>` di una di esse, e
  il JSON annidato le riempie, a ogni livello con le regole di sempre:

      TRigaDati = class(TPspRequestData) … property Prodotto: Int …; property Quanti: Int …; end;
      TOrdineDati = class(TPspRequestData)
      published
        property Cliente: string read FCliente write FCliente;
        property Indirizzo: TIndirizzoDati read FIndirizzo write FIndirizzo;
        property Righe: TList<TRigaDati> read FRighe write FRighe;
      end;

      procedure Ordina(Dati: TOrdineDati);     { "cliente": "Ada", "indirizzo": (…), "righe": [(…), (…)] }

  Un valore sbagliato dà 400 col percorso del campo («`Righe[2].Quanti` non è un numero intero»). Ciò che
  manca o è `null` resta com'era (`nil`: l'azione lo controlla); la lista nasce al primo elemento. Limiti:
  8 livelli, 1000 elementi per lista, solo liste di oggetti (non di testi o numeri). Il generatore rifiuta
  una classe annidata che non deriva da `TPspRequestData`. Le pagine non vedono queste proprietà: per loro
  resta il metodo.
- **In uscita**: `PspJsonOf` scrive anche le proprietà oggetto (`null` se vuote) e le liste, per ogni classe
  `TPspBean`; `Lista.AddBean(Oggetto)` su un `TPspJsonArray` compone un elenco, e
  `Json(PspJsonPage(Lista, Pagina, PerPagina, Totale))` dà la pagina di un elenco sempre con la stessa forma:
  `{"items":[…],"page":2,"pageSize":20,"total":95,"pages":5}`.
- **Risposte di un'API**: `Created('/api/prodotti/9')` (201 con `Location`), `NoContent` (204),
  `Conflict('…')` (409), `Unprocessable('…')` (422), e `Fail(Stato, 'motivo')` per ogni altro errore.
- **Errori in JSON**: chi parla JSON (`Accept: application/json`; oppure, se `Accept` non nomina né JSON né
  HTML, un corpo inviato in JSON) riceve gli errori come «problema» (RFC 9457,
  `application/problem+json`): `{"status":409,"title":"Conflict","detail":"…"}`. Vale per `Fail` e i suoi,
  per l'argomento sbagliato (400), il token (403), il metodo (405), e per ciò che risponde il server senza
  passare da un controller (404, 405, 500, il 400 di un corpo che non si legge; a chi parla JSON non vanno le
  pagine `404.psp` e `500.psp` del sito). Un browser riceve il testo e le pagine di sempre. `WantsJson` dice
  al controller, e alla classe degli errori del sito, con chi sta parlando. È il `ProblemDetail` di Spring.
- L'azione la chiama `Handle`: chi la riscrive per un controllo comune (il ruolo, in `TAdminController`)
  finisce con `inherited Handle()`. `ActionName` dà il nome dell'azione in corso.
- Le azioni si ereditano: una classe derivata ha quelle della base.
- Intercettori, `OnError`, viste e tutto il resto valgono come per `Get` e `Post`.

**Argomenti legati.** I parametri di un'azione li riempie il motore dalla richiesta, **per nome**: sono
`@PathVariable` e `@RequestParam` senza annotazioni.

    procedure Scheda(Id: Int; Foto: Int);     { GET /admin/prodotti/{id}?foto=2 }

| | |
|---|---|
| Dove si cerca | nell'indirizzo, se il modello ha quel nome fra graffe; altrimenti nel modulo; altrimenti dopo il `?` |
| Nome del campo | il nome del parametro, **senza distinguere maiuscole e minuscole** come in Pascal: `PrezzoCent` legge `prezzocent`, `PrezzoCent`, `PREZZOCENT` (il primo che c'è). Un campo col trattino non può essere un nome Pascal: si legge con `Form` |
| Tipi | interi (`Int`, `Int64`…), `Boolean`, `string`, `Float64`, `TDate`, `TTime`, `TDateTime`, oppure una classe che deriva da `TPspRequestData` (più sotto); niente `var`, `out`, valori predefiniti |
| Date e ore | `TDate` da `2026-12-19`; `TTime` da `18:05` o `18:05:00` (ciò che manda un `<input type="time">`); `TDateTime` da `2026-12-19T18:05`, anche coi secondi o con lo spazio al posto della `T` (`datetime-local`). Una data che non esiste (30 febbraio) è un 400 come un intero scritto male. Vuota o mancante è la **data zero** (anno 0): si riconosce con `Giorno.Year = 0` |
| Manca o è vuoto | `0`, `False`, `''`: una casella non spuntata è `False`. **Nessun errore** (in Spring un `@RequestParam` che manca lo è): un campo obbligatorio si controlla nell'azione o con `TPspForm.Required` |
| Interi | cifre, con un meno davanti, al più 18 |
| Reali | col punto o con la virgola |
| `Boolean` | `1 true on si sì yes` · `0 false off no` |
| C'è ma non ha la forma del tipo | l'azione **non gira**: `BadRequest(Detail)`, che di suo risponde 400 con una riga di testo |

`BadRequest` si riscrive (è `protected`, `virtual`) per rispondere con una pagina del sito: nella bottega
`TBottegaController` la tratta come un indirizzo che non c'è (404). Un controllo che va oltre la forma
(«fra 1 e 10», «un indirizzo di posta») resta a `TPspForm` o al codice dell'azione.

**Un oggetto intero come argomento.** Se il tipo di un parametro è una classe del sito che deriva da
`TPspRequestData` (e la sua unità è fra quelle date al generatore), il motore ne crea una e la riempie: è il
`@ModelAttribute` di Spring.

    type
      TDatiUtente = class(TPspRequestData)
      published
        property Nome: string read FNome write FNome;
        property Ruolo: string read FRuolo write FRuolo;
        property Attivo: Boolean read FAttivo write FAttivo;
      end;

    procedure Salva(Id: Int; Dati: TDatiUtente);     { POST /admin/utenti/{id} }

| | |
|---|---|
| Che cosa si riempie | ogni proprietà `published` **scrivibile** di tipo testo, intero, `Boolean`, reale, `TDate`, `TTime` o `TDateTime`; le altre non si toccano |
| Da quale campo | quello col nome della proprietà, cercato come gli altri argomenti (indirizzo, modulo, query; maiuscole e minuscole non contano). Il nome del parametro (`Dati`) non conta |
| Manca o è vuoto | la proprietà resta **come l'ha lasciata il costruttore** (per una casella da spuntare il valore di partenza dev'essere `False`: una casella non spuntata non manda nulla) |
| Non ha la forma del tipo | come sopra: `BadRequest`, l'azione non gira. Gli interi stanno in 32 bit |
| L'oggetto | è nuovo a ogni richiesta e vive quanto l'azione; non è uno degli oggetti del sito (`Bean('…')`) |

**Che cosa si espone, e chi lo controlla.** La richiesta può riempire *ogni* proprietà scrivibile, anche
quelle che il modulo non mostra: chi invia a mano può aggiungere `ruolo=admin` (in Spring è il «mass
assignment»). Le difese, dalla più forte:

1. **Compilando il sito**: il generatore accetta come argomento solo una classe che deriva da
   `TPspRequestData`. Passare il modello che si salva nella base (`TUtente`, che deriva da `TPspBean` e ha
   `Id`, `Ruolo`, `Impronta`) ferma la build con un messaggio che dice perché. `TPspRequestData` è un
   `TPspBean` senza nulla in più: derivarne è la dichiarazione «questi campi li decide chi invia».
2. **Nella classe**: ci vanno solo i campi del modulo; ciò che la richiesta non deve decidere sta senza
   `write` o fuori da `published`.
3. **Nell'azione** (a carico di chi programma): i controlli di merito. Un campo che è nella classe è comunque
   scelto da chi invia: «il ruolo è uno di quelli ammessi», «solo un amministratore cambia i ruoli»,
   lunghezze e obbligatorietà restano a `TPspForm` e al codice dell'azione. Il token dei moduli lo controlla
   già `Handle` prima di chiamare l'azione.

Nella bottega: `TProdottoController` (`PerIndirizzo`, `PerNumero`), `TAdminOrdiniController`,
`TAdminCategorieController`, `TAdminProdottiController` (con `TDatiProdotto`), `TAdminUtentiController` (con
`TDatiUtente`) e `TAdminProfiloController`; gli altri controller sono rimasti con `Get` e `Post`. Due cose che
lì si vedono: i campi che un visitatore può scrivere male (prezzo, giacenza) nell'oggetto sono **testi**, perché
l'errore va mostrato accanto al campo e questo lo fa `TPspForm` (un `Int` darebbe una pagina d'errore al primo
refuso); e `/admin/utenti/nuovo` è un indirizzo suo, registrato prima di `/admin/utenti/{id}`.

#### Errori e 404 in un punto solo

Una classe per tutto il sito, il `@ControllerAdvice` di Spring:

    type
      TGestoreErrori = class(TPspErrorHandler)
      public
        procedure Missing; override;
        function Failed(Controller: TPspController; E: Exception): Boolean; override;
        procedure NotAllowed(const Allowed: string); override;
        function PageFailed(const Detail: string): Boolean; override;
      end;

    PspBeans().SetErrorHandler(TGestoreErrori);

- `Missing`: a quell'indirizzo non c'è un file, né un controller, né una pagina, **a qualunque
  profondità** (`/a/b/c`) e con qualunque metodo. Lo stato è già 404: resta da scegliere la vista. Non
  serve più un controller «prendi tutto» in fondo all'elenco (che prendeva solo gli indirizzi di un pezzo).
- `Failed`: un controller ha sollevato un'eccezione che il suo `OnError` non ha gestito. `True` = la
  risposta è quella preparata qui; `False` = errore 500 come sempre. Prima il controller, poi lei.
- `NotAllowed`: l'indirizzo ha azioni (`AddAction`), ma non per il metodo della richiesta. Lo stato è già 405 e
  l'intestazione `Allow` c'è già (`Allowed` ne è il testo, «GET, HEAD»): resta la vista. Di suo scrive una riga.
- `Forbidden`: una regola `<protect>` del file del sito chiede un ruolo che chi è entrato non ha. Lo stato è già
  403; `Detail` è l'indirizzo della regola: resta la vista. Di suo scrive una riga.
- `PageFailed`: una pagina, una vista o un controller sono falliti e nessuno ha gestito l'errore (nemmeno
  `Failed`): il server sta per rispondere 500. Lo stato è già 500; `Detail` è l'errore, già scritto nel
  registro: al visitatore non va mostrato. `True` = la risposta è quella preparata qui; `False` (così di suo)
  = `500.psp` o la pagina nuda del server. Per mostrarla il server **esegue una seconda volta** intercettori e
  classe degli errori: se falliscono anche lì (la base di dati spenta, la testata rotta) resta il 500 di sempre.
  Con `--dev` non è chiamata: si vede il dettaglio dell'errore.
- Ha gli strumenti di un controller (`Bean`, `View`, `Status`, `DevMode`…) e gli **intercettori le
  girano attorno**: la pagina d'errore ha la testata delle altre, e sotto un indirizzo protetto passa prima
  la guardia.
- Una per sito. Senza, tutto resta com'era: `404.psp` della radice o il 404 del server, `OnError` e 500.
- Un errore della classe stessa non torna a lei (`Failed` non è chiamata per i suoi errori).
- Non la riguardano: un argomento malformato (`BadRequest` del controller), il 405 che un controller senza
  azioni scrive da sé in `Handle`, il 405 di un file della radice chiesto con POST.

Nella bottega: `src/main/pascal/controllers/gestoreerrori.pas` (404, 405 e 500 con la pagina del sito, viste `404`,
`405`, `500`; 503 per gli errori della base di dati).

Esempio completo: `examples/scheletro/` (lo compila `./build.sh` dalla radice: generatore sui modelli, poi il
programma `examples/scheletro/target/scheletro`); si prova con `./build.sh livetest -m scheletro` (le prove dal vivo in Pascal: `examples/scheletro/README.md`).

## Controller: il codice prima della pagina («Model 2», MVC)

Un controller è una classe Pascal legata a un indirizzo. Gira **prima** della pagina, nella stessa
esecuzione: stessa sessione, stessa base dati (`Db`), stessi oggetti. Legge la richiesta, riempie gli
oggetti (i *model*) e sceglie la pagina che li mostra (la *view*).

    type
      TProdottoController = class(TPspController)
      protected
        procedure Get; override;                 // GET /prodotto/{id}
      end;

    procedure TProdottoController.Get;
    var
      Scheda: TScheda;
    begin
      Scheda := TScheda(Bean('Scheda'));         // lo stesso oggetto che la vista chiamerà Scheda
      if not Schede().Trova(QueryString('id'), Scheda) then   // un DAO: le query non stanno nel controller
      begin
        NotFound();                              // stato 404…
        View('404');                             // …e la vista che lo dice
        Exit;
      end;
      View('prodotto');                          // views/prodotto.psp
    end;

    PspBeans().Add('Scheda', 'TScheda');
    PspBeans().AddController('/prodotto/{id}', TProdottoController);

| Nel controller | Che cosa fa |
|---|---|
| `Get`, `Post` | da riscrivere: la richiesta arrivata con GET (o HEAD) o con POST. Quella non riscritta risponde 405 |
| `PostNeedsToken` | `Post` viene chiamata solo se il campo `token` del modulo è giusto, altrimenti 403; riscritta per restituire `False`, il controllo lo fa `Post` (con `CsrfValid`) |
| `Handle` | smista su `Get` e `Post`; la riscrive chi vuole rispondere allo stesso modo a ogni metodo |
| `Bean('Nome')` | l'oggetto registrato con quel nome, per questa richiesta (eccezione se il nome non c'è) |
| `View('nome')` | la vista da mostrare: `nome.psp` nella cartella delle viste (`--views`); anche `View('ordine/fatto')` |
| `View('/cartella/pagina.psp')` | con la barra iniziale: una pagina del sito, dalla radice |
| `Redirect(URL)`, `RedirectPermanent(URL)` | 302 o 301; la vista non viene eseguita |
| `Status(Codice, Testo)`, `NotFound`, `MethodNotAllowed` | lo stato della risposta |
| `ContentType(V)`, `Write(S)` | risposta scritta dal controller (JSON, SVG): senza `View` il corpo è questo |
| `IsPost`, `CsrfToken`, `CsrfValid` | modulo inviato; token dei moduli (lo stesso di `Session.CsrfToken`) e suo controllo |
| `OnceToken`, `OnceValid` | contro il doppio invio: un token nuovo per il campo `once` del modulo (apre la sessione), e il controllo, vero la prima volta che quel campo torna e mai più (`Session.OnceToken`, `Session.CheckOnce` nelle pagine) |
| `Flash('nome', V)`, `FlashValue('nome')` | un valore per la richiesta successiva (dopo un `Redirect`): chi lo legge lo consuma. Nelle pagine: `Flash('nome')`, `SetFlash('nome', V)` |
| `Json(Testo)` | risposta `application/json`; il testo da `PspJsonOf(Oggetto)` o da un `TPspJsonObject` (`Text()`), unità `pspjson` |
| `OnError(E)` | chiamata se `Get`/`Post` sollevano un'eccezione: se restituisce `True` la risposta è quella che ha preparato; scritta nella classe base vale per tutto il sito |
| `SendMail(A, Oggetto, Testo)`, `MailEnabled` | come `Server.SendMail` nelle pagine (stessi limiti) |
| `MailHtml(Html)`, `MailReplyTo(A)`, `MailCc(A)`, `MailBcc(A)`, `MailAttach(Nome, Tipo, Contenuto)`, `MailAttachUpload(Nome)` | preparano il prossimo `SendMail` del controller, come i metodi `Server.Mail…` nelle pagine (`MANUALE.md`, «HTML, copie e allegati») |
| `PublicUrl` | l'indirizzo pubblico del sito (`--public-url`), senza barra finale; `''` se non dato |
| `RandomToken`, `TokenHash(Token)` | un segreto casuale per un collegamento monouso, e l'impronta con cui conservarlo nella base |
| `SaveImageCropped(N, Nome, Larghezza, Altezza)`, `ResizeUpload(Origine, Nome, Larghezza, Altezza)`, `ResizeUploadCropped(...)`, `UploadKind(Nome)`, `UploadImageWidth(Nome)`, `UploadImageHeight(Nome)` | ritaglio alla proporzione chiesta; le stesse riduzioni da un file già salvato; tipo e misure di un file già salvato |
| `FileKind(N)`, `FileImageWidth(N)`, `FileImageHeight(N)`, `SaveImage(N, Nome, Larghezza, Altezza)` | il tipo vero del file dai suoi primi byte, le misure dell'immagine, e il salvataggio ridotto come `.jpg` o `.png` (vedi `MANUALE.md`, «Foto caricate») |
| `FileCount`, `FileField(N)`, `FileName(N)`, `FileType(N)`, `FileSize(N)`, `SaveFile(N, Nome)` | i file caricati, come in `Request` (N da 1; `FileName` è già ripulito) |
| `DevMode` | il server è avviato con `--dev`: per non nascondere gli errori a chi sviluppa |
| `UploadExists(Nome)`, `DeleteUpload(Nome)`, `SendFile(Nome)` | i file già nella cartella degli upload: c'è, toglilo, mandalo come risposta (niente vista) |
| `RateLimit(Chiave, Max, Secondi)`, `RateRetryAfter(Chiave)`, `RateClear(Chiave)` | limite ai tentativi: conta e dice se si è entro «Max ogni Secondi»; fra quanto riparte; azzera |
| `Header(Nome, Valore)` | un'intestazione della risposta |
| `RenewSession` | identificativo di sessione nuovo con gli stessi valori: da chiamare all'accesso (come `Session.Regenerate`) |
| `HasView` | è stata scelta una vista e non c'è un reindirizzamento: serve agli intercettori |
| `QueryString`, `Form`, `Cookie`, `ServerVariable`, `GetSession`, `SetSession`, `Db` | come in ogni oggetto |

Regole:

- **Indirizzi**: gli stessi modelli di `Server.Route` (`{nome}` = un pezzo, letto con `QueryString`), più
  `/` per la home. Un file vero a quell'indirizzo ha la precedenza; fra i modelli vince il primo
  registrato, e i controller vengono prima delle `Server.Route` di `global.psp`.
- **Cartella delle viste** (`--views=CARTELLA`, fuori dalla radice): il browser non può chiederle in nessun
  modo. Le inclusioni di una vista restano dentro quella cartella, e il `before.psp` che vale per le viste
  è quello della cartella delle viste (non quello della radice). Il nome dato a `View` ha solo lettere,
  cifre, `_`, `-` e `/`.
- In alternativa le viste possono stare nella radice, in una cartella che comincia con `_` (non servibile):
  `View('/_viste/prodotto.psp')`.
- Un controller nasce e muore con la richiesta: lo stato va negli oggetti, nella sessione o nella base.
- Un'eccezione nel controller è un errore 500 che nomina la classe; un errore nella vista indica file e
  riga della vista.
- Come ogni metodo di un oggetto, il controller **non è fermato dai limiti della pagina**, che contano le
  istruzioni dello script (le sue query sì: 5 secondi per istruzione).
- Un'eccezione che `OnError` gestisce non è più un errore 500: la risposta è la sua.

### Intercettori: codice attorno a ogni controller

    type
      TGuardia = class(TPspInterceptor)
      public
        function Before(Controller: TPspController): Boolean; override;
        procedure After(Controller: TPspController); override;
      end;

    PspBeans().AddInterceptor(TGuardia);

- `Before` gira prima del controller, nell'ordine di registrazione. Se restituisce `False` il controller
  non gira e la risposta è quella preparata lì (di solito `Redirect('/entra')`).
- `After` gira dopo il controller e prima della vista, in ordine inverso: riempie ciò che ogni vista si
  aspetta (nella bottega la testata: categorie, pezzi nel carrello, avviso). Gira anche dopo un'eccezione
  gestita da `OnError`; con `Controller.HasView` si evita il lavoro per JSON, immagini e reindirizzamenti.
- Un intercettore ha gli stessi strumenti di un controller (`Bean`, `Db`, sessione, `Redirect`…).
- `PspBeans().AddInterceptorFor('/admin', TGuardia)` lo lega a un pezzo del sito: gira per `/admin` e per
  tutto ciò che sta sotto (`/admin/ordini/7`), non per `/administrator`. Con `AddInterceptor` vale ovunque.

### Moduli: `TPspForm` (unità `pspform`)

    PspBeans().Add('Modulo', 'TPspForm');

    Modulo := TPspForm(Bean('Modulo'));
    Modulo.Bind(['nome', 'email', 'cap']);              // dai campi inviati, senza spazi attorno
    Modulo.Required('nome', 'Scrivi il nome.');
    Modulo.Email('email', 'Indirizzo non valido.');
    Modulo.Digits('cap', 5, 'Il CAP ha cinque cifre.');
    if not Modulo.Valid() then begin View('modulo'); Exit; end;
    Modulo.CopyTo(Cliente);                             // proprietà published con il nome dei campi

| Metodo | Che cosa fa |
|---|---|
| `Bind(campi)`, `SetValue`, `LoadFromSession(campi, prefisso)`, `SaveToSession(prefisso)` | i valori |
| `Required`, `MaxLength`, `Email`, `Digits(campo, quante)`, `Letters(campo, quante)`, `OneOf(campo, ammessi)`, `Reject` | i controlli: l'ultimo argomento è il messaggio, e se manca il testo è quello del motore per quel motivo; un campo tiene il primo errore; quelli sul formato lasciano passare il vuoto |
| `CheckAs(campo, 'iban')`, `Check(campo, Validatore)` | il campo passato a un validatore della libreria `validator`, per nome o come oggetto (qui sotto) |
| `SetLabel(campo, 'Indirizzo di posta')` | l'etichetta del campo, per i testi e per l'elenco degli errori |
| `Valid`, `CopyTo(Oggetto)` | esito; valori nelle proprietà (testi, interi, booleani, `TDate`, `TTime`, `TDateTime`: un intero scritto male è un errore del campo; lo è anche una data scritta male o che non esiste, col messaggio del terzo argomento, `CopyTo(Oggetto, 'Scrivi un numero.', 'Scrivi una data valida.')`; un campo di data vuoto dà la data zero, anno 0) |
| nelle viste: `Modulo.Value('nome')`, `Modulo.Error('nome')`, `Modulo.ErrorCount` | per rimostrare il modulo |
| nelle viste: `Modulo.Caption('nome')`, `Modulo.ErrorCode('nome')`, `Modulo.Clean('nome')`, `Modulo.ErrorField(N)`, `Modulo.ErrorLine(N)` | l'etichetta; il codice del rifiuto (`required`, `email.tld`); il valore convertito; gli errori in ordine, da 1: il campo e la riga «Etichetta: testo», per un elenco in cima al modulo |

#### I validatori nei moduli

    Modulo.Bind(['posta', 'conto', 'nascita', 'prezzo']);
    Modulo.SetLabel('conto', 'IBAN');
    Modulo.Required('posta');
    Modulo.CheckAs('posta', 'email');                   // «Il dominio non esiste: controlla la parte dopo l'ultimo punto.»
    Modulo.CheckAs('conto', 'iban');
    Modulo.CheckAs('nascita', 'date');                  // come il sito scrive le date
    Modulo.Check('prezzo', TDecimalValidator.Create('currency', ItalianNumbers(), 2, '0', '9999.99', '€'));
    if not Modulo.Valid() then begin View('modulo'); Exit; end;
    Conto := Modulo.Clean('conto');                     // «IT60X0542811101000000123456», comunque sia stato scritto

Un validatore dice **perché** rifiuta, con un motivo stabile (`format`, `checkdigit`, `tld`, `min`…), e il
motore ne fa il testo: prima cerca quello del validatore per quel motivo (`iban.checkdigit`), poi quello del
solo motivo (`checkdigit`). `ErrorCode` dà quella chiave, che non cambia se cambia il testo: è ciò che serve a
un programma (un'API, un test). Il valore giusto esce **convertito** in una forma sola (`Clean`): l'IBAN senza
spazi e in maiuscole, `1.234,50` come `1234.50`, `25/12/2026` come `2026-12-25`, un telefono come
`+390612345678`. `Value` resta ciò che la persona ha scritto, da rimostrare; `CopyTo` mette nell'oggetto il
valore convertito (una data scritta all'italiana arriva in una proprietà `TDate`).

| Nome | Che cosa controlla |
|---|---|
| `email`, `url`, `domain`, `ip`, `ipv4`, `ipv6` | posta, indirizzi `http` e `https`, nomi di dominio, indirizzi IP |
| `iban`, `creditcard`, `isbn`, `issn`, `isin`, `ean13`, `ean8`, `upca` | codici con la loro cifra di controllo; `creditcard` accetta **qualsiasi circuito** (da 12 a 19 cifre e la cifra di controllo: trova l'errore di battitura, non dice che la carta è di un circuito che il sito accetta) |
| `integer`, `decimal`, `percent`, `currency` | numeri, scritti come vuole il sito |
| `date`, `time`, `datetime` | date e ore, scritte come vuole il sito |
| `ittaxcode`, `itvat`, `itpostcode` | codice fiscale, partita IVA, CAP |
| `euvat` | partita IVA di un paese dell'Unione, con le due lettere davanti |
| `phone`, `itphone` | telefono col prefisso internazionale; il secondo mette `+39` se manca |

Dicono che un valore è **scritto bene**, non che esiste: nessuno apre una connessione. I limiti di ognuno
sono nel README della libreria (per esempio: la partita IVA di un paese dell'Unione è controllata nella forma e nelle cifre di controllo, non che sia registrata).

**I formati del sito** si decidono una volta, nel file del sito:

    <formats numbers="italian" date="d/M/yyyy" time="H:mm" currency="€ EUR" currency-decimals="2"/>

oppure dal programma, prima di avviare il server (unità `pspvalid`):

    PspSetFormats('italian', 'd/M/yyyy', 'H:mm', 'd/M/yyyy H:mm', '€ EUR', 2);

Numeri: `italian` (`1.234,5`), `english` (`1,234.5`), `plain` (`1234.5`), `easy` (virgola o punto per i
decimali, niente migliaia). Date e ore: un modello con `d dd M MM yyyy H HH m mm s ss`. Senza questa chiamata
valgono `easy` e ciò che mandano i campi `date`, `time` e `datetime-local` di un browser (`2026-12-25`,
`18:05`, `2026-12-25T18:05`): un sito che fa scrivere le date a mano in un campo di testo sceglie il modello
italiano.

**I testi** si sostituiscono, uno per uno, con `PspSetFaultText('iban.checkdigit', '{field}: una cifra è
sbagliata.')` o per il solo motivo (`PspSetFaultText('required', 'Manca: {field}.')`); `{field}` è l'etichetta
del campo, `{min}` e `{max}` i limiti del validatore, `{pattern}` come va scritta una data (`g/m/aaaa`). I
nostri testi cominciano con l'etichetta del campo, quando ne ha una («Prezzo: il minimo è 1.»; senza
etichetta, «Il minimo è 1.»); quelli del sito la mettono dove scrivono `{field}`. L'elenco in cima al
modulo lo fa `ErrorLine`, che non ripete un'etichetta già scritta. Un controllo del sito si aggiunge con `PspAddValidator('plate', TRegexValidator.Create('plate',
'[A-Z]{2}\d{3}[A-Z]{2}', True, RegexStepLimit))` e poi si usa per nome. Nel file del sito un testo si
sostituisce con `<message key="required" text="Manca: {field}."/>`.

#### Le regole dichiarate una volta

Scrivere i controlli nel controller va bene per un modulo; quando lo stesso oggetto si riempie in più
punti, le regole si dichiarano **una volta**, in uno di due posti (è l'`AnnotationValidator` di
openutils-spring, senza le annotazioni che Pascal non ha).

**Nella classe**, accanto alle proprietà (unità `psprules`):

    TCliente = class(TPspBean)
    public
      procedure Rules(Into: TPspRuleSet); override;
    published
      property Nome: string read FNome write FNome;
      property Posta: string read FPosta write FPosta;
      property Nascita: TDate read FNascita write FNascita;
    end;

    procedure TCliente.Rules(Into: TPspRuleSet);
    begin
      Into.SetLabel('nome', 'Nome');
      Into.Required('nome');
      Into.MaxLength('nome', 80);
      Into.SetLabel('posta', 'Indirizzo di posta');
      Into.Required('posta');
      Into.CheckAs('posta', 'email');
      Into.Range('nascita', 'date', '1900-01-01', '');     // limiti nella forma del valore
    end;

**Nel file del sito**, che si cambia senza ricompilare:

    <rules class="TCliente">
      <field name="Nome" label="Nome" required="true" max-length="80"/>
      <field name="Posta" label="Indirizzo di posta" required="true" type="email"/>
      <field name="Nascita" type="date" min="1900-01-01" message="Controlla la data di nascita."/>
    </rules>

Nel controller resta una riga:

    Modulo := TPspForm(Bean('Modulo'));
    if not Modulo.Validate(Cliente) then begin View('cliente'); Exit; end;
    Clienti.Save(Cliente);

`Validate` prende dalla richiesta **i campi che le regole nominano** (senza spazi attorno), fa i controlli
nell'ordine in cui sono scritti e, se passano, mette i valori nell'oggetto come `CopyTo`. Un campo che le
regole non nominano non viene letto: chi invia la richiesta non decide una proprietà che il modulo non
prevede (`Into.Accept('note')`, o `<field name="Note"/>`, per un campo senza controlli). Se i due posti
dicono cose diverse **vince il file del sito, campo per campo**: i campi che nomina seguono lui (etichetta
e controlli, tutti), gli altri restano come li dichiara la classe.

| In Pascal | Nel file del sito (`<field name="…"`) | |
|---|---|---|
| `SetLabel(campo, testo)` | `label="…"` | l'etichetta |
| `Required(campo)` | `required="true"`, `required-message="…"` | obbligatorio |
| `MaxLength(campo, 80)` | `max-length="80"` | lunghezza massima |
| `Digits(campo, 5)`, `Letters(campo, 2)` | `digits="5"`, `letters="2"` | solo cifre, solo lettere, quante |
| `OneOf(campo, 'S\|M\|L')` | `one-of="S\|M\|L"` | uno dei valori |
| `CheckAs(campo, 'iban')`, `Check(campo, Validatore)` | `type="iban"` | un validatore, per nome |
| `Range(campo, 'integer', '18', '130')` | `type="integer" min="18" max="130"` | fra due limiti: `integer`, `decimal`, `percent`, `currency`, `date`, `time`, `datetime` |
| `Pattern(campo, '[A-Z]{2}\d{3}')` | `pattern="[A-Z]{2}\d{3}"` | un'espressione regolare (tutto il valore) |
| `Accept(campo)` | `<field name="…"/>` | un campo senza controlli |
| ultimo argomento | `message="…"` | il testo al posto di quello del motore |

Un modulo che non riempie un oggetto ha regole con un nome suo, solo nel file del sito:
`<rules name="contact">…</rules>` e `Modulo.ValidateAs('contact')`. All'avvio il file è controllato: una
classe che non c'è, un campo che non è una proprietà scrivibile, un tipo sconosciuto, un limite scritto male
fermano il programma dicendo quale. `<formats>` vale per tutto il file ovunque sia scritto; chi cambia
`date` o `time` senza dire `datetime` ottiene «data, spazio, ora».

#### Il blocco del campo nelle viste

Etichetta, casella, valore da rimostrare ed errore sono sempre gli stessi quattro pezzi: li scrive il modulo
(sono `ou:input`, `ou:select` ed `ou:errorbox` di openutils, come metodi invece che come tag).

    <form method="post">
      <%= Modulo.ErrorBox %>
      <%= Modulo.Input('nome') %>
      <%= Modulo.Input('posta') %>
      <%= Modulo.Select('paese') %>
      <%= Modulo.TextArea('note', 4) %>
      <%= Modulo.Checkbox('privacy') %>
      <input type="hidden" name="token" value="<%= Token %>">
      <button>Invia</button>
    </form>

`Modulo.Input('posta')` dopo un invio sbagliato scrive:

    <div class="field field-required field-error">
      <label for="posta">Indirizzo di posta</label>
      <input type="email" id="posta" name="posta" value="ada@gmail.cmo" maxlength="120"
             required aria-invalid="true" aria-describedby="posta-error">
      <p class="field-message" id="posta-error">Il dominio non esiste: controlla la parte dopo l'ultimo punto.</p>
    </div>

(su una riga sola). Tutto ciò che viene da fuori è già reso innocuo: il risultato si scrive com'è, con
`<%= … %>`, **senza** `Html()` attorno.

| Nella vista | Che cosa scrive |
|---|---|
| `Input(campo)` | la casella; il tipo viene dal controllo del campo: `email`, `url`, `tel`; `date`, `time`, `datetime-local` solo se il sito scrive date e ore come le manda il browser, altrimenti testo; per i numeri una casella di testo con la tastiera giusta (`inputmode`) |
| `InputAs(campo, 'password')` | la casella del tipo detto; una parola d'ordine non viene rimandata indietro |
| `TextArea(campo, righe)` | il testo su più righe |
| `Select(campo)` | l'elenco a scelta: le voci date dal controller con `Modulo.AddOption(campo, valore, testo)`, o i valori ammessi dalla regola (`OneOf`, `one-of`); in cima una voce vuota, se nessuno ne ha data una |
| `Checkbox(campo)` | la spunta, con l'etichetta dopo |
| `Hidden(campo)` | il campo nascosto col suo valore |
| `ErrorBox` | l'elenco degli errori («Etichetta: testo», ognuno un collegamento al suo campo); niente se non ce ne sono |

`required` e `maxlength` vengono **dalle regole**, comunque siano state dichiarate (classe, file del sito,
controller): una regola cambiata nel file del sito cambia anche la casella. Per un modulo non ancora inviato
il controller le fa conoscere senza controllare nulla:

    procedure TClienteController.Get;
    begin
      TPspForm(Bean('Modulo')).Prepare(Cliente);          // o PrepareAs('contact')
      View('cliente');
    end;

Le classi CSS sono `field`, `field-required`, `field-error`, `field-check`, `field-message`,
`form-errors`: l'aspetto è del foglio di stile del sito. Con `required` il browser ferma l'invio di un campo
vuoto prima che arrivi al server: i controlli del server restano, perché una richiesta si può mandare anche
senza browser.

Dove guardare un esempio intero: nella bottega la cassa prende le regole dal file del sito
(`<rules name="checkout">` in `context.xml`, `checkoutcontroller.pas`, `views/checkout.psp`; il CAP secondo
il paese resta nel controller, perché guarda due campi), il modulo di un prodotto dalla classe
(`TDatiProdotto.Rules` in `adminprodotticontroller.pas`, `views/admin/prodotto.psp`), quello di un utente
dai controlli chiamati nel controller; nello scheletro gli appunti (`<rules name="note">`).

### Tabelle: `TPspTable` (unità `psptable`)

Sul modello di DisplayTag: il controller dichiara colonne e righe, la vista scrive `<%= Tabella.Render %>`
e ottiene `<table>` con intestazioni che ordinano e collegamenti alle pagine.

    PspBeans().Add('Tabella', 'TPspTable');

    Tabella.Setup('/listino', 15);                      // indirizzo e righe per pagina
    Tabella.AddColumn('nome', 'Prodotto', True);        // nome, titolo, ordinabile
    Tabella.AddColumn('prezzo', 'Prezzo', True, 'numero');   // con una classe CSS
    Tabella.ReadRequest('nome');                        // ?o=colonna&d=giu&p=3
    // senza la richiesta (un'API, un lavoro): Tabella.Choose('nome', False, 3);
    Tabella.Total := Prodotti().Quanti();
    Prodotti().Listino(Tabella.SortColumn, Tabella.Descending, Tabella.Offset, Tabella.PageSize, Elenco);
    Riga := Tabella.AddRow();
    Tabella.SetCell(Riga, 'nome', Prodotto.Nome);       // testo: esce protetto
    Tabella.SetCellHtml(Riga, 'prezzo', '<b>3,00 €</b>');

- `SortColumn` è sempre uno dei nomi dichiarati ordinabili (altrimenti quello predefinito): il DAO lo
  traduce in un pezzo di SQL scritto da lui, e nell'SQL non arriva mai testo del visitatore.
- Nelle viste anche `Tabella.Pager`, `Tabella.Cell(riga, 'colonna')`, `RowCount`, `Total`, `Page`, `Pages`,
  `Caption`, `CssClass`, `EmptyText`. Esempio: `/listino` nella bottega.

### DAO: `TPspDao` (unità `pspdao`)

    TProdottoDao = class(TPspDao) … end;        Dao := TProdottoDao.Create(Db());

| Nel DAO | Che cosa fa |
|---|---|
| `MapRow(Oggetto)` | la riga corrente nelle proprietà published che hanno il nome delle colonne (`peso_g` → `PesoG`); colonne senza proprietà e valori NULL si saltano. Una proprietà `TDate`, `TTime`, `TDateTime` o `TInstant` prende la colonna con `FieldDate`, `FieldTime`, `FieldDateTime`, `FieldInstant` (una colonna di data o un testo ISO; un testo che non è una data è un errore). Per i nomi diversi basta un `as` nella query. La classe dell'oggetto dev'essere fra quelle date al generatore |
| `InTransaction(Base, @Metodo)` | apre la transazione, esegue il metodo (senza parametri: ciò che gli serve sta nei campi del DAO), conferma; a un'eccezione annulla e la rilancia. Chiamata dentro un'altra (dello stesso DAO, di un altro, o dopo un `DB.BeginTransaction` della pagina) **si unisce a quella aperta**, come `REQUIRED` di Spring: conferma e annullamento sono di chi sta fuori. Se il lavoro interno fallisce, la transazione non si conferma più nemmeno se chi sta fuori ferma l'eccezione: esce `EPspDataError` e non resta nulla |
| `Guarded(@Metodo)` | esegue senza transazione, con la stessa traduzione degli errori |
| `EPspDataError`, `EPspDuplicateKey` | gli errori della base escono da `InTransaction` e `Guarded` con questa forma, qualunque sia il motore; il secondo per un'unicità violata |

### Il DAO generico: `TPspEntityDao` (unità `psporm`, `pspmapping`)

Per le operazioni di sempre su una tabella l'SQL non si scrive: una classe dice in quale tabella sta, e il suo
DAO eredita trova, elenca, salva, aggiorna, togli. È il DAO di base che in Spring si costruisce sopra
Hibernate (un DAO per entità); qui la mappatura la fa il motore.

    TCategoria = class(TPspBean)
    public
      procedure Mapping(Into: TPspMapping); override;
    published
      property Id: Int …; property Nome: string …; property PrezzoCent: Int …;
    end;

    procedure TCategoria.Mapping(Into: TPspMapping);
    begin
      Into.Table('categorie');
      Into.Database('bottega');          // il nome della base, uno di quelli di --db
    end;

    TCategoriaDao = class(TPspEntityDao)
    protected
      function NewEntity: TPspBean; override;      // Result := TCategoria.Create();
    end;

La regola dei nomi è quella di `MapRow` al contrario: ogni proprietà scrivibile (published, o `public`: più sotto) è una colonna,
`PrezzoCent` è `prezzo_cent`; la chiave è `Id`. Una proprietà di sola lettura è calcolata e non ha colonna.

| Nel metodo `Mapping` | Nel file del sito | Che cosa dice |
|---|---|---|
| `Table('categorie')` | `<entity class="TCategoria" table="categorie">` | la tabella; senza, la classe non è un'entità |
| `Database('bottega')` | `db="bottega"` | la base di dati |
| `Key('Codice')` | `key="Codice"` | la proprietà che fa da chiave, un intero; senza, `Id` |
| `Column('Nome', 'titolo')` | `<column property="Nome" name="titolo"/>` | una colonna che non ha il nome della regola |
| `EmptyIsNull('Sconto')` | `<column property="Sconto" empty-null="true"/>` | zero, testo vuoto e falso si scrivono NULL |
| `Skip('Nota')` | `<skip property="Nota"/>` | una proprietà che nella tabella non c'è |

Le due dichiarazioni si sommano come le regole dei moduli: prima la classe, poi il file del sito, che dove
dice altro vince (si cambia una tabella senza ricompilare).

| Nel DAO | Che cosa fa |
|---|---|
| `Get(Chiave, Oggetto)` | riempie l'oggetto con la riga; falso, e l'oggetto resta com'è, se non c'è |
| `Load(Chiave, Oggetto)` | come `Get`, ma la riga deve esserci: altrimenti `EPspNotFound` |
| `Exists(Chiave)`, `Count()` | se c'è; quante sono |
| `FindAll(Lista)` | tutte, in ordine di chiave, aggiunte a una `TList<TPspBean>` |
| `Save(Oggetto)` | una riga nuova; con la chiave a zero la sceglie la base e l'oggetto la riceve; restituisce la chiave |
| `Update(Oggetto)` | scrive tutte le colonne della riga con quella chiave; falso se la riga non c'è |
| `SaveOrUpdate(Oggetto)` | `Save` se la chiave è zero o la riga manca, altrimenti `Update` |
| `Delete(Chiave)` | falso se la riga non c'era |

Da sapere:

- **NULL.** Una proprietà di Pascal non è mai «nulla»: una colonna NULL si legge zero o testo vuoto, e
  `Update` la riscriverebbe così. Dove il NULL conta (un prezzo d'offerta che non c'è) si dichiara
  `EmptyIsNull`. Le date non ne hanno bisogno: una data mai assegnata parte sempre come NULL.
- **Nessuna magia nei metodi di questa tabella.** Due `Get` danno due oggetti staccati; ciò che cambia in
  un oggetto arriva alla base solo con `Update`; nulla si carica da solo. Chi vuole lo stesso oggetto
  per la stessa riga usa la sessione («La sessione», più sotto). Gli errori sono quelli di `TPspDao` (`EPspDuplicateKey` per un valore
  unico già preso), e `InTransaction` vale come per ogni DAO.
- **I nomi non sono valori.** Tabella e colonne entrano nel testo dell'SQL, quindi sono accettati solo
  nomi semplici (lettere, cifre, trattini bassi); i valori sono sempre parametri.
- **All'avvio** il server prova ogni classe con una tabella contro la base vera, dopo le migrazioni
  (in Hibernate: `hbm2ddl.auto=validate`): una tabella, una colonna o la tabella di mezzo di un molti a
  molti che manca ferma l'avvio, invece di un errore al primo visitatore. Le mancanze sono dette tutte
  insieme, una per riga: «TProdotto: nella tabella prodotti della base «bottega» manca la colonna
  giacenza». Guarda i nomi, non i tipi; ciò che la base ha in più non lo riguarda. (`--no-migrate` e
  `--migrate-status` saltano il controllo.)
- Un DAO generico può avere anche metodi suoi con l'SQL scritto a mano: resta un `TPspDao`.
- Non c'è ancora (`doc/ROADMAP.md`, tappe H2–H6): una sessione che ricorda gli oggetti, caricamento
  pigro, un linguaggio di query, lo schema generato dalle classi; per ultime chiavi composte ed ereditarietà.

#### La sessione: la stessa riga è lo stesso oggetto

Accanto ai metodi di sempre, che danno oggetti staccati, il DAO ne ha altri che danno oggetti **seguiti
dalla sessione delle entità**: è la `Session` di Hibernate. Dentro una richiesta la stessa riga è lo
stesso oggetto, da qualunque DAO la si chieda.

    Utente := TUtente(Utenti.Require(Id));
    Stesso := TUtente(Utenti.Find(Id));          // Stesso = Utente: non si rilegge la riga

| Hibernate | Nel DAO | Che cosa fa |
|---|---|---|
| `session.get` | `Find(Chiave)` | l'oggetto seguito di quella riga; `nil` se la riga non c'è |
| `session.load` | `Require(Chiave)` | come `Find`, ma la riga deve esserci: `EPspNotFound` |
| `criteria.list()` | `Query(Esempio, Lista)`, `QuerySome(Esempio, DaSaltare, Quante, Lista)`, `QueryFirst(Esempio)` | come `FindFiltered`, `FindSome`, `FindFirst`, ma con oggetti seguiti; `QueryFirst` dà `nil` se non ce n'è |
| `session.refresh` | `Refresh(Oggetto)` | rilegge dalla base un oggetto seguito; falso se la riga non c'è più (e l'oggetto non è più seguito) |
| `session.evict` | `Evict(Oggetto)` | la sessione non lo segue più |
| `session.contains` | `Contains(Oggetto)` | se è l'oggetto che la sessione segue per la sua riga |
| `session.clear` | `Clear()` | la sessione dimentica tutto, di ogni classe |
| `session.flush` | `Flush()` | scrive ciò che è cambiato negli oggetti seguiti, di ogni classe: una `update` per oggetto, con le sole colonne cambiate; dice quante righe ha scritto o tolto |
| `session.persist` | `Persist(Oggetto)` | una riga nuova, subito (come `Save`: l'oggetto riceve la chiave); da lì l'oggetto è seguito |
| `session.remove` | `Remove(Oggetto)` | un oggetto seguito da togliere: la riga va via al prossimo `Flush`; da subito `Find` non lo dà più |

Da sapere:

- **Quanto vive.** La sessione sta attaccata alla sessione dei dati della richiesta (o del giro di un
  lavoro in sottofondo): nasce al primo uso, la condividono tutti i DAO di quella richiesta, e finisce
  con lei. Non passa mai a un'altra richiesta: un servizio `singleton` non tiene oggetti seguiti.
- **Una ricerca non rilegge ciò che la sessione segue già**: una riga già seguita torna col suo oggetto
  com'è adesso, anche se nella base è cambiata. Per rileggerla: `Refresh`.
- **`Find` può dare `nil`**, e in Blaise usare un `nil` fa cadere il programma: si controlla, oppure si
  chiama `Require`.
- **I legati.** `LoadReference` e `LoadChildren` su un oggetto seguito gli danno gli oggetti che la
  sessione segue: dieci prodotti della stessa categoria ricevono lo stesso oggetto `TCategoria`, lo
  stesso che darebbe `Categorie.Find`. Su oggetti staccati resta una copia per ciascuno.
- **L'SQL scritto a mano non passa dalla sessione**: dopo un'istruzione scritta che cambia una riga
  seguita, `Refresh` o `Evict`.
- I due modi convivono: `Get`, `Load`, `FindFiltered`, `Save`, `Update` non toccano la sessione.

**Scrivere ciò che cambia.** Di ogni oggetto seguito la sessione ricorda com'era quando l'ha letto. Si
cambia l'oggetto, e la scrittura la fa la sessione:

    Utente := TUtente(Utenti.Require(Id));
    Utente.Ruolo := 'gestore';
    Utenti.Flush();                 // update utenti set ruolo = :… where id = :…

- **Quando si scrive.** Solo in due momenti: quando si chiama `Flush()`, e alla fine di
  `InTransaction`, subito prima della conferma (se il lavoro solleva un'eccezione non si scrive nulla).
  **Mai da soli a fine richiesta**: un controller che copia un modulo in un oggetto seguito e poi lo
  rifiuta non ha scritto niente. Chi dimentica `Flush` perde il cambio: con `--dev` il server lo dice
  nei registri (logger `psp.orm`: «la richiesta finisce con cambi non scritti…», con classe, chiave e
  proprietà).
- **Solo le colonne cambiate.** Se cambia il ruolo si scrive il ruolo: una colonna che un altro ha
  cambiato nel frattempo resta com'è. Un valore rimesso com'era non è un cambio. Nulla di cambiato,
  nessuna istruzione.
- **Dentro `InTransaction` una ricerca scrive prima ciò che manca** (`Query`, `QuerySome`,
  `QueryFirst`): così trova ciò che è appena cambiato, come in Hibernate. Fuori da una transazione no:
  lì si scrive solo con `Flush`.
- **Se la transazione si annulla** la sessione dimentica tutti i suoi oggetti: ciò che dicono non è più
  ciò che la base ha. Si rileggono.
- **Fuori da una transazione** `Flush` scrive un oggetto alla volta: se il terzo fallisce i primi due
  sono scritti. Per tutto o niente: `InTransaction`.
- **L'ordine**: prima le righe cambiate, nell'ordine in cui gli oggetti sono stati seguiti, poi le righe
  da togliere, dall'ultima seguita alla prima. `Persist` scrive subito.
- **Una riga sparita** mentre l'oggetto cambiava: `Flush` solleva `EPspNotFound`. La chiave di un
  oggetto seguito non si cambia (`EPspMapping`).
- **Due richieste sulla stessa riga**: vince l'ultima che scrive, colonna per colonna, a meno che la
  classe dichiari una versione (qui sotto).

**La versione: il blocco ottimistico.** Una classe può dichiarare una proprietà intera che conta le
scritture della riga: è il `@Version` di Hibernate.

    Into.Version('Versione');            { nel metodo Mapping; nel file del sito: <version name="Versione"/> }

Ogni scrittura della riga (`Update`, `Flush`, `Remove`) chiede alla base che la riga abbia ancora la
versione letta (`… where id = :k and versione = :letta`) e la porta alla successiva. Se nel frattempo
un altro ha scritto, nessuna riga cambia e la scrittura solleva `EPspStale`: nulla è stato scritto.

- **Un oggetto staccato** (`Get`, `Load`, poi `Update`) porta la sua versione: vale quella che sta
  nell'oggetto. È il modo del modulo web: la versione letta va in un campo nascosto, torna con
  l'invio, la si rimette nell'oggetto prima di `Update`; chi salva una scheda aperta prima
  dell'ultima modifica è rifiutato. Nella bottega: la scheda di una categoria
  (`TCategoriaDao.Aggiorna`, `admincategoriecontroller`).
- **Un oggetto seguito** (`Find`, `Require`, `Query`, poi `Flush`) ha la versione che la sessione ha
  letto: un numero scritto a mano nella proprietà è ignorato e sovrascritto alla prossima scrittura,
  come in Hibernate.
- `Remove` chiede la versione; una riga già sparita non è un errore. `Delete(chiave)`, che non ha un
  oggetto, non la chiede.
- Una riga che non c'è resta `False` per `Update` ed `EPspNotFound` per `Flush`: `EPspStale` vuol dire
  che c'è, con un'altra versione.
- Una riga nuova nasce con la versione che l'oggetto ha (zero); la colonna è intera, mai NULL.

**Molti a molti.** Una lista di oggetti di un'altra classe, quando chi va con chi sta nelle righe di una
tabella di mezzo che non ha una classe: è il `many-to-many` di Hibernate.

    Into.ManyToMany('Etichette', 'prodotti_etichette', 'prodotto_id', 'etichetta_id', 'Nome');

    <many-to-many property="Etichette" through="prodotti_etichette" own="prodotto_id" other="etichetta_id" order="Nome"/>

`through` è la tabella di mezzo, `own` la sua colonna con la chiave di questa classe, `other` quella con
la chiave dell'altra, `order` (se serve) la proprietà dell'altra classe che ordina la lista.

- **Leggere**: `LoadChildren(Oggetto, 'Etichette')`, o `LoadChildrenOf` per una lista di oggetti in una
  lettura sola. Con oggetti seguiti la stessa etichetta è lo stesso oggetto in tutte le liste.
- **Scrivere**: per un oggetto seguito la cui lista la sessione conosce (caricata con `LoadChildren`, o
  di un oggetto appena creato con `Persist`), `Flush` e la fine di `InTransaction` aggiungono una riga
  alla tabella di mezzo per ogni elemento entrato nella lista e ne tolgono una per ogni elemento
  uscito. Una lista mai caricata non si tocca.
- **Gli elementi non si scrivono mai** (qui non c'è cascata, e dichiararla è un errore): un elemento
  che non ha ancora una riga va salvato prima (`Persist`), altrimenti `Flush` lo rifiuta.
- Togliere l'oggetto (`Remove`) toglie le sue righe di mezzo, non gli elementi; togliere un elemento
  non toglie le righe che lo nominano.
- Criteri, ordine e `Fetch` non attraversano una lista.

Nella bottega: le etichette di un prodotto (`TSchedaTecnica.Etichette`, `TSchedaTecnicaDao.ScriviEtichette`:
il DAO cambia la lista e nient'altro).

**Caricare un legame quando serve: `Need`.** Hibernate carica un legame pigro nel momento in cui il
programma lo tocca, con un oggetto finto al posto di quello vero (il proxy). Blaise non ha proxy:
il programma lo dice.

    Prodotti.Query(nil, Elenco);                  { oggetti seguiti, nessun legame caricato }
    for Indice := 0 to Elenco.Count - 1 do
    begin
      Prodotti.Need(Elenco[Indice], 'Categoria'); { una lettura al primo giro, nessuna dopo }
      …
    end;

- Il legame si carica solo se non c'è già: `Need` dà per quanti oggetti ha caricato, 0 se non
  c'era nulla da fare.
- Gli oggetti arrivati dalla stessa ricerca (`Query`, `QuerySome`) si caricano insieme, con una
  lettura sola: chiesto dentro un ciclo non costa una lettura per oggetto (il `@BatchSize` di
  Hibernate, senza il numero).
- La sessione ricorda che cosa `Need` ha caricato: un legame trovato vuoto non si rilegge nella
  stessa richiesta. Una lista caricata con `LoadChildren`, o riempita dal programma, vale come presente.
- Vale per un oggetto legato, una lista di figli e una lista molti a molti; solo per oggetti
  seguiti (per gli altri restano `LoadReference` e `LoadChildren`).

Nella bottega: `TSchedaTecnicaDao` carica così le caratteristiche e le etichette di un prodotto.

**La cascata: scrivere anche i legati.** Un legame dichiarato con `cascade` dice che ciò che la sessione
scrive di un oggetto lo scrive anche dei suoi legati. È il `cascade` di Hibernate.

| Nella classe (`Mapping`) | Nel file del sito | Che cosa fa |
|---|---|---|
| `Into.Cascade('Righe', 'save')` | `<children … cascade="save"/>` | gli elementi della lista ricevono la chiave dell'oggetto; quelli nuovi nascono, quelli cambiati si scrivono |
| `Into.Cascade('Righe', 'all')` | `<children … cascade="all"/>` | in più: tolto l'oggetto (`Remove`) vanno via le righe della lista, tutte, anche mai caricate |
| `Into.DeleteOrphans('Righe')` | `<children … cascade="…" orphans="delete"/>` | un elemento tolto dalla lista è una riga da togliere |
| `Into.Cascade('Categoria', 'save')` | `<reference … cascade="save"/>` | l'oggetto legato che non ha ancora una riga nasce, e la sua chiave va nel legame (`CategoriaId`) |

    Ordine := TOrdine.Create();
    Ordine.Righe := TList<TRiga>.Create();
    Ordine.Righe.Add(Riga);                 // Riga.OrdineId lo mette la sessione
    Ordini.Persist(Ordine);                 // nasce l'ordine, e nascono le righe

    Ordine := TOrdine(Ordini.Require(Id));
    Ordini.LoadChildren(Ordine, 'Righe');
    Ordine.Righe.Delete(0);                 // con orphans="delete": la riga va via
    Ordine.Righe[0].Quanti := 3;
    Ordini.Flush();

- **Una lista va caricata prima di cambiarla** (`LoadChildren`): la sessione scrive una lista solo se sa
  che cosa c'è nella base, cioè se l'ha caricata lei o se l'oggetto è nato con `Persist`. Una lista
  vuota perché mai caricata non è una lista svuotata: non va via nulla.
- **Un oggetto staccato messo in una lista** (letto con `Get`, o arrivato da un modulo con la sua
  chiave) si riscrive intero e da lì è seguito. Con la chiave a zero è una riga nuova.
- **`Reference`**: l'oggetto legato dà la sua chiave al legame a ogni `Flush` (cambiare
  `Prodotto.Categoria` cambia `CategoriaId`); se è `nil` il legame resta com'è. Per un `Reference`
  la cascata è solo `save`: togliere una riga non toglie quella a cui punta.
- Senza `cascade` nulla cambia: i legati si scrivono ognuno col suo DAO.

**Legami che le pagine non vedono.** Un oggetto o una lista di oggetti del sito nella sezione `public`
(invece che `published`) si dichiara come legame allo stesso modo: lo vede chi conserva l'oggetto, non
le pagine, `PspJsonOf`, i moduli, il JSON delle richieste. Vale fra oggetti semplici (non per le
proprietà con cui il file del sito inietta DAO e servizi).

#### Conservare senza mostrare: le proprietà `public`

Una proprietà `published` è una colonna **e** si vede nelle pagine, nel JSON, nei moduli. Una proprietà
della sezione `public` con `read` e `write` è una colonna e basta: la legge e la scrive solo chi conserva
l'oggetto (il DAO generico, `MapRow`). È il posto dell'impronta di una parola d'ordine, di un numero di
versione, di una data di servizio. In Hibernate è un campo privato persistente con `@JsonIgnore`; qui la
divisione la fa la sezione in cui la proprietà è dichiarata.

    TConto = class(TPspBean)
    public
      procedure Mapping(Into: TPspMapping); override;
      property Impronta: string read FImpronta write FImpronta;   // conservata, mai mostrata
    published
      property Id: Int read FId write FId;                        // conservata e mostrata
      property Titolare: string read FTitolare write FTitolare;
    end;

Per la tabella le due specie sono uguali: stessa regola dei nomi, stesse dichiarazioni, e valgono
nell'esempio, nei criteri (`WhereText('Impronta', …)`) e nell'ordine. Non le vedono le pagine,
`PspJsonOf`, `TPspForm.CopyTo`, il corpo JSON di una richiesta, gli argomenti delle azioni. Tipi: quelli
delle colonne (interi, `Boolean`, `string`, `Float64`, le date); una proprietà `public` di sola lettura,
con indice, o di un altro tipo non è conservata e non dà errore. Serve una `property`: un campo
`private` da solo non si conserva (Blaise non ha riflessione: l'accesso lo scrive il generatore, che
legge le dichiarazioni).

**Solo ciò che è elencato.** Di suo ogni proprietà scrivibile è una colonna (la regola di JPA). Con
`Into.OnlyListed()`, o `auto="false"` nel file del sito, vale la regola dei file `hbm.xml` di
Hibernate: sono colonne solo la chiave e le proprietà elencate, e una proprietà aggiunta domani alla
classe non diventa una colonna da sola. Nel file del sito l'elenco si scrive coi nomi di Hibernate:

    <entity class="TConto" table="conti" db="bottega" auto="false">
      <id name="Id" column="id"/>
      <property name="Titolare"/>
      <property name="Impronta" column="hash"/>
      <property name="Scadenza" empty-null="true"/>
    </entity>

| Nel metodo `Mapping` | Nel file del sito | Che cosa dice |
|---|---|---|
| `OnlyListed()` | `auto="false"` | sono colonne solo la chiave e le proprietà elencate |
| `Key('Id')` e `Column('Id', 'id')` | `<id name="Id" [column="id"]/>` | la chiave e la sua colonna |
| `Version('Versione')` | `<version name="Versione" [column="versione"]/>` | la proprietà che conta le scritture della riga (il blocco ottimistico) |
| `ReadOnly()` | `mutable="false"` su `<entity>` | la classe si legge soltanto: `Save`, `Update`, `Delete`, `Persist`, `Remove` sono rifiutati (`EPspMapping`) e la sessione non scrive ciò che cambia in un suo oggetto. Per una classe che mostra una parte di una tabella (nella bottega `TProdottoInVendita`, i prodotti come li vede il negozio) o una vista |
| `BooleanAs('Attivo', 'S', 'N')` | `<property name="Attivo" true="S" false="N"/>` | un Boolean conservato come due testi: scritto, letto, cercato (`WhereBoolean`, l'oggetto d'esempio) e contato come Boolean; un testo che non è nessuno dei due si legge falso |
| `Column('Titolare')`, `Column('Impronta', 'hash')` | `<property name="Impronta" [column="hash"] [empty-null="true"]/>` | elenca una proprietà; senza `column` la colonna ha il nome della regola |

`<property>` e `<column>` dicono la stessa cosa (cambia chi si chiama `name`): il primo è per chi viene
da Hibernate.

#### Proprietà calcolate: `Formula`

Una proprietà che la base calcola a ogni lettura, senza una colonna sua: la `@Formula` di Hibernate
(`<formula>` nei file hbm). Serve a ciò che oggi obbliga a scrivere l'SQL a mano: un prezzo che dipende
dal giorno, un totale, uno sconto.

    Into.Formula('PrezzoAttuale', 'case when :oggi between {alias}.offerta_dal and {alias}.offerta_al '
      + 'then {alias}.prezzo_offerta else {alias}.prezzo end');

    <entity class="TProdotto" …>
      <formula property="PrezzoAttuale">case when :oggi between {alias}.offerta_dal and {alias}.offerta_al
        then {alias}.prezzo_offerta else {alias}.prezzo end</formula>
    </entity>

    Prodotti.FormulaDate('oggi', Oggi());        { una volta, per tutta la richiesta }
    Prodotti.CreateQuery('from TProdotto p where p.PrezzoAttuale < 1000 order by p.PrezzoAttuale').List(Trovati);

- **Si legge con ogni riga**, comunque ci si arrivi (`Load`, `Find`, una ricerca, una query, un oggetto
  o una lista legati), e si usa dove si usa una proprietà: criteri, ordinamenti, `SumOf`, linguaggio di query.
- **Non si scrive mai**: un valore messo nell'oggetto è ignorato da `Save`, `Update` e dalla sessione;
  per lo schema (`--schema`, il confronto all'avvio) non è una colonna.
- **Il testo è SQL**, per la base del sito. Le colonne della tabella della classe si scrivono
  `{alias}.colonna`: l'ORM ci mette davanti il nome giusto, anche quando la classe è raggiunta con una
  `join`. Un apice nel testo è rifiutato dal motore come in ogni istruzione: un testo fisso va in un parametro.
- **I parametri** (`:oggi`) prendono il valore dato con `FormulaInteger`, `FormulaText`, `FormulaDate`
  su un DAO qualunque o sulla sessione: vale per tutti i DAO della stessa richiesta. Una lettura che
  incontra una formula senza il suo valore è un errore che dice il nome del parametro.
- La chiave, la versione e la colonna di un legame non possono essere formule.

#### Un filtro fisso sulla classe: `Where`

Una condizione che ogni lettura della classe porta con sé: la `@Where` di Hibernate (`where="…"` su
`<class>` nei file hbm).

    Into.Where('InVendita = true');

    <entity class="TProdotto" …>
      <where>InVendita = true and PrezzoAttuale &gt;= :minimo</where>
    </entity>

- **Le righe che lascia fuori per la classe non ci sono**, comunque ci si arrivi: per chiave (`Load`,
  `Find`, `Exists`: «non trovato»), nelle ricerche, nei conti e nelle query, come oggetto legato (si
  legge come nessuno), come elemento di una lista, in `size()` e `is empty`.
- **Non tocca ciò che si scrive**: una riga che la classe non troverà si può salvare e aggiornare.
- **Due classi sulla stessa tabella**, una col filtro e una senza, vedono la parte e il tutto: il
  negozio e l'amministrazione.
- **Si scrive col linguaggio di query**, sulle sole proprietà della classe (anche quelle calcolate;
  non attraverso i legami), e **si controlla all'avvio**: un nome che non esiste ferma il server col
  testo e la colonna. Un valore è un numero intero, `true` o `false`; ogni altro è un parametro
  (`:minimo`), dato una volta per richiesta come quelli delle formule (`FormulaInteger('minimo', …)`).

#### Cercare per esempio: `TPspExample`

Si riempie un oggetto della classe con ciò che si cerca e lo si dà al DAO: è il `findFiltered` del DAO di
base di Spring con Hibernate. Le proprietà dell'esempio che hanno un valore diventano condizioni, tutte
da soddisfare.

    Cercato := TProdotto.Create();
    Cercato.Nome := QueryString('q');                 // '' = non conta
    Cercato.CategoriaId := Categoria;                 // 0 = non conta
    Esempio := TPspExample.Create(Cercato).Contains().IgnoreCase().OrderBy('Nome');
    Prodotti.FindForTable(Esempio, Tabella, Trovati);   // la pagina che la tabella sta mostrando

**Zero, testo vuoto, falso e una data mai assegnata vogliono dire «questa proprietà non conta»**: in Pascal
non c'è un «nullo» per dirlo. Per cercare proprio lo zero o il falso si aggiunge un criterio. Le ore
(`TTime`) e gli istanti non fanno mai da esempio. Se l'esempio ha la chiave, conta solo quella.

| Sull'esempio | Che cosa fa |
|---|---|
| `Contains()`, `StartsWith()` | i testi dell'esempio si cercano dentro la colonna, o al suo inizio, invece che uguali. I segni `%` e `_` sono lettere come le altre |
| `IgnoreCase()` | i testi si confrontano senza badare a maiuscole. Senza, decide la base: MySQL di suo non ci bada, SQLite e PostgreSQL sì. In SQLite `lower` conosce solo le lettere senza accento |
| `Exclude('Prezzo')` | una proprietà dell'esempio che non deve fare da condizione |
| `WhereInteger`, `WhereText`, `WhereFloat`, `WhereDate`, `WhereDateTime` `(Proprietà, Confronto, Valore)` | un criterio in più; il confronto è `pcEqual`, `pcNotEqual`, `pcLess`, `pcLessOrEqual`, `pcGreater`, `pcGreaterOrEqual`, e per i testi `pcContains`, `pcStartsWith` |
| `WhereBoolean(Proprietà, Valore)`, `WhereNull(Proprietà)`, `WhereNotNull(Proprietà)` | sì o no; colonna NULL o no |
| `OrderBy('Nome')`, `OrderByDescending('Prezzo')` | l'ordine; più chiamate, più chiavi. In fondo va sempre la chiave della tabella, perché le pagine non si scambino le righe |
| `'Categoria.Nome'` al posto di una proprietà | in un criterio (`WhereText('Categoria.Nome', pcEqual, 'Tè')`) o nell'ordine (`OrderBy('Categoria.Nome')`): la proprietà di un oggetto legato (`Reference`). La tabella legata è unita con una `left join`: chi non ha il legato resta nell'elenco, e `WhereNull('Categoria.Nome')` lo trova. Un legame solo (`A.B.C` è rifiutato), e non attraverso una lista |
| `Fetch('Categoria')` | ogni riga trovata arriva col suo oggetto legato (`Reference`), letto nella stessa istruzione: è il «join fetch» di Hibernate, al posto di `LoadReferences` dopo la ricerca. Misurato il 2026-12-26 con la base sulla stessa macchina: nelle prime pagine di un elenco è dal 15 al 30% più rapido delle due letture; in pagine lontane (un `offset` grande) è più lento, perché l'unione si fa anche per le righe saltate; su un elenco intero i due modi si equivalgono. Chi non ha il legato resta con la proprietà vuota. Con `FindFiltered` ogni riga ha un oggetto suo; con `Query` (la sessione) le righe dello stesso legato ricevono lo stesso oggetto. Una lista (`Children`) non si legge così: `LoadChildrenOf` |
| `AnyOf(TPspExample.Create(nil).WhereText(…).WhereText(…))` | «o»: basta che valga uno dei criteri del gruppo; il gruppo intero è una condizione in più, in «e» con le altre (`(a or b) and c`). Più gruppi, più condizioni. Il gruppo porta solo criteri (anche attraverso un legame) e il suo `IgnoreCase`; vuoto non aggiunge nulla. È la `disjunction` di Hibernate |

`TPspExample.Create(nil)` è un esempio senza oggetto: valgono solo i criteri. I metodi restituiscono
l'esempio, per scriverli in fila.

| Nel DAO | Che cosa fa |
|---|---|
| `FindFiltered(Esempio, Lista)` | le righe che somigliano all'esempio, nel suo ordine (`nil`: tutte) |
| `FindSome(Esempio, DaSaltare, Quante, Lista)` | lo stesso, a pezzi |
| `FindFirst(Esempio, Oggetto)` | la prima dentro l'oggetto; falso, e l'oggetto resta com'è, se non ce n'è |
| `CountFiltered(Esempio)` | quante sono |
| `CountBy(Esempio, 'Categoria.Nome', Conti)` | quante righe per ogni valore di una proprietà (anche attraverso un legame), senza leggerle: `Conti` è una `TList<TPspCount>`, ogni voce con `Text()` (il valore come testo), `Count` e `IsNull` (le righe che non hanno un valore: vengono per prime). È un `group by` |
| `SumOf(Esempio, 'PrezzoCent')`, `SumFloatOf(Esempio, 'Peso')` | la somma di una proprietà intera, o di un numero qualsiasi; zero se non c'è nessuna riga |
| `FindForTable(Esempio, Tabella, Lista)` | una pagina per una `TPspTable` che ha già letto la richiesta (`ReadRequest`): scrive `Total` nella tabella, ordina per la colonna scelta da chi guarda (il nome della colonna della tabella è quello di una proprietà: `AddColumn('nome', …)`) e poi come dice l'esempio, prende le righe della pagina |
| `DefaultOrder(Into)` (da ridefinire) | l'ordine di una ricerca che non ne chiede uno: `Into.OrderBy('Nome')`; senza, la chiave |
| `SortProperty(Colonna)` (da ridefinire) | per `FindForTable`: la proprietà che ordina le righe quando chi guarda sceglie quella colonna della tabella. Senza, il nome della colonna è quello della proprietà; si ridefinisce quando la colonna mostra altro, per esempio un oggetto legato: `'categoria'` diventa `'CategoriaLegata.Nome'` (nella bottega: `TProdottoDao`) |

Un nome di proprietà che la classe non ha, o un criterio col valore di un altro tipo, è un errore di chi
scrive (`EPspMapping`) detto alla prima ricerca. I nomi delle proprietà non entrano mai nell'SQL: diventano
il nome della colonna dichiarata, oppure sono rifiutati.

#### Associazioni: un oggetto legato, una lista di oggetti legati

Una proprietà published che è un altro oggetto del sito, o una `TList` di essi, può essere un legame fra
due tabelle. La mappatura dice solo com'è fatto il legame; **a caricarlo è il DAO, quando glielo si chiede**:
leggere un prodotto non legge la sua categoria (in Hibernate sarebbe un `@ManyToOne` che non si carica mai
da solo, né subito né al primo uso).

    TProdotto = class(TPspBean) …
      property CategoriaId: Int …;                       // la colonna categoria_id
      property Categoria: TCategoria …;                  // l'oggetto legato
      property Caratteristiche: TList<TCaratteristica> …;
    end;

    procedure TProdotto.Mapping(Into: TPspMapping);
    begin
      Into.Table('prodotti');
      Into.Database('bottega');
      Into.Reference('Categoria', 'CategoriaId');                    // molti a uno
      Into.Children('Caratteristiche', 'ProdottoId', 'Ordine');      // uno a molti, in quell'ordine
    end;

    Prodotti.Load(Id, Prodotto);
    Prodotti.LoadReference(Prodotto, 'Categoria');
    Prodotti.LoadChildren(Prodotto, 'Caratteristiche');

| Nella mappatura | Nel file del sito | Che cosa dice |
|---|---|---|
| `Reference('Categoria', 'CategoriaId')` | `<reference property="Categoria" by="CategoriaId"/>` | molti a uno: l'oggetto è la riga dell'altra classe la cui chiave sta in `CategoriaId` di questa |
| `Children('Righe', 'OrdineId', 'Riga')` | `<children property="Righe" by="OrdineId" order="Riga"/>` | uno a molti: la lista sono le righe dell'altra classe che in `OrdineId` hanno la chiave di questa; l'ordine (facoltativo) è una proprietà dell'altra classe, poi la sua chiave |

| Nel DAO | Che cosa fa |
|---|---|
| `LoadReference(Oggetto, 'Categoria')` | riempie la proprietà; falso, e la proprietà resta vuota, se il legame è zero o la riga non c'è |
| `LoadReferences(Lista, 'Categoria')` | lo stesso per un elenco intero **con una lettura sola**, non una per riga (il «problema N+1»); ogni oggetto riceve una copia sua |
| `LoadChildren(Oggetto, 'Righe')` | riempie la lista, che dev'essere vuota; restituisce quante |
| `LoadChildrenOf(Lista, 'Righe')` | lo stesso per un elenco intero, con una lettura sola |

Da sapere: l'altra classe deve avere la sua tabella (il suo `Mapping`); le due proprietà (oggetto o lista)
vogliono `write`; salvare un oggetto non salva i suoi legati (ognuno col suo DAO, dentro `InTransaction`
se devono andare insieme); un oggetto legato compare in `PspJsonOf` come ogni proprietà oggetto. Criteri e
ordine attraversano un oggetto legato col nome `Legame.Proprietà` (`'Categoria.Nome'`, sopra); l'oggetto d'esempio no. All'avvio i legami sono
controllati con le classi.

#### Il linguaggio di query: `CreateQuery`

Per le ricerche che un esempio non sa dire c'è un linguaggio alla maniera di HQL, il linguaggio di
Hibernate: si parla di **classi e proprietà**, non di tabelle e colonne, e l'SQL lo scrive l'ORM per
la base in uso.

    Prodotti.CreateQuery('from TProdotto p where p.CategoriaLegata.Nome = :nome and p.Prezzo < :tetto order by p.Nome')
      .SetText('nome', 'Giardino').SetInteger('tetto', 5000).SetMax(20).List(Trovati);

- **La forma**: `[select …] from Classe [alias] [join …] [where …] [group by …] [having …] [order by …]`.
  La classe è quella del DAO. Le parole del linguaggio sono inglesi; maiuscole e minuscole non contano,
  nemmeno nei nomi di classi e proprietà (in HQL contano: qui valgono le regole del Pascal).
- **I valori** entrano come parametri per nome (`:nome`), con `SetText`, `SetInteger`, `SetFloat`,
  `SetBoolean`, `SetDate`, `SetTime`, `SetDateTime`, `SetInstant`. Un testo fra apici o un numero
  scritti nella query sono ammessi come in HQL, e sono legati come parametri anche loro: nell'SQL non
  arriva mai un valore. Non ci sono i parametri a posizione (`?`).
- **Condizioni**: `= <> != < <= > >=`, `like`, `in (…)`, `between … and …`, `is [not] null`,
  `and`, `or`, `not`, parentesi; `+ - * /`; `lower`, `upper`, `trim`, `length`, `coalesce`.
- **Attraverso i legami**: `p.Categoria.Nome` attraversa un oggetto legato, anche più d'uno; `id` è la
  chiave (`p.Categoria.id` non legge la tabella della categoria). Un percorso col punto è una `left
  join`: un prodotto senza categoria non sparisce da un elenco ordinato per categoria (in HQL sparirebbe).
- **`join`** scritta: `[inner|left] join p.Legame alias [with condizione]`, anche su una lista e su un
  molti a molti. Su una lista dà una riga per elemento, come in HQL: per non avere doppioni
  `select distinct s from TSchedaTecnica s join s.Etichette e where e.Nome like 'r%'`. Senza join:
  `s.Etichette is empty`, `is not empty`, `size(s.Etichette) >= 2`.
- **`join fetch`**: `from TProdotto p join fetch p.CategoriaLegata` porta la categoria nella stessa
  lettura. Su una lista (`from TSchedaTecnica s left join fetch s.Voci`) la lista arriva con una seconda
  lettura, una sola per tutti gli oggetti trovati: ogni oggetto compare una volta e le pagine sono
  intere (in HQL è una lettura sola, con l'oggetto ripetuto per ogni elemento e le pagine tagliate
  in memoria). Vale dalla classe della query, senza `with`.
- **Leggere**: `List(Into)`, `First` (nil se non c'è), `Count`; `SetFirst` e `SetMax` per le pagine. Gli
  oggetti sono seguiti dalla sessione, come quelli di `Query`.
- **Valori invece di oggetti**: con `select` di proprietà, espressioni, `count(*)`, `count(alias)`,
  `count(distinct …)`, `sum`, `min`, `max`, `avg`, e `group by`, `having`:

      Righe := TList<TPspRow>.Create();
      Categorie.CreateQuery('select c.Nome, count(p) as quanti from TCategoria c left join c.Prodotti p '
        + 'group by c.Nome having count(p) > 0 order by quanti desc').Rows(Righe);
      … Righe[0].AsText(0), Righe[0].AsInteger(Righe[0].IndexOf('quanti'))

  Una riga è un `TPspRow`: `AsText`, `AsInteger`, `AsFloat`, `AsBoolean`, `IsNull`, per posizione
  (da 0) o col nome dato con `as` (`IndexOf`). `FirstRow` dà la prima, nil se non ce n'è.
- **Errori**: nomi e tipi si controllano in `CreateQuery`, prima di toccare la base, e l'errore dice la
  colonna del testo: «query, colonna 30: la classe TArticolo non ha una proprietà «Colore»».
- **Query con un nome**: una query che serve spesso si dichiara con la classe, come le *named query*
  di Hibernate, e si usa con `Dao.NamedQuery('nome')`:

      Into.NamedQuery('conEtichetta', 'select s.id from TSchedaTecnica s join s.Etichette e where e.Nome = :nome');

      <query name="conEtichetta">select s.id from TSchedaTecnica s join s.Etichette e where e.Nome = :nome</query>

  Il testo si legge una volta sola e si controlla all'avvio, con le classi: una query che non sta in
  piedi ferma il programma dicendo il suo nome, non la pagina che un giorno la userebbe. Una query
  scritta nel codice (`CreateQuery`) si rilegge a ogni chiamata. Nel file del sito un «minore» si
  scrive `&lt;`.
- **Che cosa non c'è** (c'è in HQL): sottoquery, `update` e `delete` in blocco, `select new`, più
  classi dopo `from`, query polimorfe, `right` e `full join`, `elements()`, `member of`. Per quelle
  resta l'SQL scritto in un DAO.

Nella bottega: la pagina `/etichetta/nome` (i prodotti con un'etichetta) usa la query `conEtichetta`
dichiarata in `context.xml` (`TSchedaTecnicaDao.ConEtichetta`, `TEtichettaController`).

#### La sessione come porta: `TPspEntitySession`

In Hibernate si lavora dalla `Session`: una porta sola per tutte le classi. Qui c'è accanto ai DAO:
chi ha la sessione dei dati della richiesta la chiede con `PspEntitySession(Db())` (un controller,
un servizio, un DAO scritto a mano); un `TPspEntityDao` l'ha già, `Session()`.

    Sessione := PspEntitySession(Db());
    Sessione.CreateQuery('from TEtichetta e where e.Nome = :nome').SetText('nome', Nome).First();
    Categoria := TCategoria(Sessione.Get('TCategoria', 3));
    Categoria.Nome := 'Giardino e orto';
    Sessione.Persist(Nuova);
    Sessione.Remove(Vecchia);
    Sessione.Flush();

| Hibernate | Nella sessione | Che cosa fa |
|---|---|---|
| `session.createQuery(hql)` | `CreateQuery(Testo)` | una query su una classe qualsiasi: è quella dopo `from` |
| `session.getNamedQuery(nome)` | `NamedQuery('TClasse', 'nome')` | una query dichiarata con un nome: i nomi sono della classe |
| `session.get(Classe.class, 3)` | `Get('TClasse', 3)` | l'oggetto seguito di quella riga; `nil` se non c'è. La classe si dice per nome |
| `session.load` | `Require('TClasse', 3)` | come `Get`, ma la riga deve esserci: `EPspNotFound` (legge subito: non ci sono proxy) |
| `persist`, `remove`, `refresh`, `evict`, `contains`, `flush`, `clear` | gli stessi nomi | come nel DAO, ma per un oggetto di qualunque classe |
| `Hibernate.initialize(…)` | `Need(Oggetto, 'Legame')` | il legame caricato quando serve |
| `session.beginTransaction()` | `InTransaction` del DAO | la transazione resta della sessione dei dati |

La sessione e i DAO lavorano sugli stessi oggetti seguiti: una riga letta dalla sessione è lo stesso
oggetto che dà `Find` del suo DAO, e viceversa. La sessione non sostituisce i DAO: le ricerche di una
classe stanno bene nel suo DAO (per esempio, a pagine, per una `TPspTable`); la sessione serve al
codice che lavora su più classi, o che non ha un DAO per quella classe. Quando si scrive vale ciò che
vale per i DAO: `Flush` quando lo si chiede e alla fine di `InTransaction`, mai da soli a fine richiesta.

Nella bottega: `TEtichettaController` cerca l'etichetta dalla sessione, senza un metodo nel suo DAO.

#### Lo schema dalle classi: `PspSchemaScript`

Dalle classi mappate l'ORM sa scrivere le istruzioni che creano le loro tabelle: è lo `SchemaExport`
di Hibernate (`hbm2ddl`).

    Classi := TList<String>.Create();
    Classi.Add('TCategoria');
    Classi.Add('TProdotto');
    Istruzioni := PspSchemaScript(Db(), 'bottega', Classi);    { nel dialetto di quella base }

Dà una `create table` per tabella (due classi sulla stessa tabella: una tabella con le colonne di
tutte e due), la tabella di mezzo di ogni molti a molti, un indice per ogni colonna di un legame.
**Le scrive e basta**: non tocca la base. Servono a una base di prova, o come bozza del file di una
migrazione; lo schema di un sito resta nelle sue migrazioni.

| | SQLite | PostgreSQL | MySQL, MariaDB |
|---|---|---|---|
| la chiave | `integer primary key` | `bigserial primary key` | `bigint auto_increment primary key` |
| intero | `integer` | `bigint` | `bigint` |
| Boolean | `integer` | `integer` | `integer` |
| numero | `real` | `double precision` | `double` |
| testo, Boolean come testo | `text` | `text` | `text` |
| data, ora | `text` | `date`, `time` | `date`, `time` |
| data con ora | `text` | `timestamp` | `datetime(3)` |
| istante | `text` | `timestamp with time zone` | `datetime(3)` |

La mappatura non conosce lunghezze, `unique`, `not null`, valori predefiniti né chiavi esterne:
nelle istruzioni non ci sono (ogni colonna tranne la chiave accetta NULL, come in Hibernate quando
non si dice nulla), e vanno aggiunti a mano dove servono. Non c'è l'aggiornamento di uno schema che
esiste (`hbm2ddl.auto=update`): il confronto con la base lo fa l'avvio (sopra, «All'avvio»), e ferma
il server senza cambiare nulla.

Per una base che esiste già c'è la **bozza di ciò che manca**: `sito --schema=bottega` scrive le
`create table` delle tabelle che mancano e le `alter table … add column` delle colonne che mancano, e
esce. È il testo del prossimo file delle migrazioni, da leggere e correggere: il server non lo applica e
non lo salva (`TECNICO.md`, «Migrazioni»). Dal codice: `PspSchemaDraft(Db(), PspBeans(), 'bottega')`.

### Il file del sito: oggetti e dipendenze in XML (unità `pspcontext`)

Ciò che il programma dichiara in Pascal con `PspBeans().Add`, `AddController`, `AddAction` e gli altri si può
scrivere in un file XML letto all'avvio (`--context=FILE`, fuori dalla radice come le viste): è
l'`applicationContext.xml` di Spring. In più il file **collega gli oggetti fra loro**: dichiara DAO e servizi e
li consegna a chi li chiede (iniezione delle dipendenze). Le classi restano compilate nel programma; il file le
nomina, e il generatore ha scritto come crearle e riempirle per nome. Le due strade stanno insieme: ciò che è nel
file si aggiunge a ciò che il programma ha registrato.

    <beans default-autowire="byType">
      <class name="TProdotto"/>                          <!-- AddClass: una classe che le viste incontrano -->
      <object name="Sito" class="TSito"/>                <!-- Add: una variabile delle viste -->

      <bean id="categorie" class="TCategoriaDao"/>       <!-- un DAO, uno per richiesta -->
      <bean id="posta" class="TPosta" scope="singleton"> <!-- un servizio, uno per tutto il server -->
        <property name="Mittente" value="negozio@example.com"/>
      </bean>
      <bean class="TCheckoutController">                 <!-- come riempire un controller -->
        <property name="Categorie" ref="categorie"/>
      </bean>

      <interceptor class="TTestataInterceptor"/>
      <interceptor path="/admin" class="TAdminGuard"/>
      <error-handler class="TGestoreErrori"/>
      <controller path="/" class="THomeController"/>
      <action method="GET" path="/prodotto/{id}" class="TProdottoController" action="PerNumero"/>
    </beans>

**Chi riceve**: una classe dichiara ciò che le serve con una proprietà `published` scrivibile.

    TCheckoutController = class(TPspController)
    private
      FCategorie: TCategoriaDao;
    published
      property Categorie: TCategoriaDao read FCategorie write FCategorie;   // la riempie il file
      procedure Mostra;                                                      // un'azione, come prima
    end;

Ricevono controller, intercettori, la classe degli errori e gli stessi DAO e servizi. Il tipo della proprietà è
un DAO (deriva da `TPspDao`), un servizio (deriva da `TPspService`, il `@Service`: una classe `TPspBean` senza
azioni né membri per le pagine) oppure un valore: `string`, un intero, `Boolean` (`true`, `false`), `Float64`
(col punto). Le unità dei DAO e dei servizi vanno date al generatore insieme alle altre.

| Nel file | Che cosa fa |
|---|---|
| `<class name>`, `<object name class>` | `AddClass`, `Add` |
| `<controller path class>`, `<action method path class action>` | `AddController`, `AddAction`; l'ordine conta come nel programma |
| `<interceptor class [path]>`, `<error-handler class>` | `AddInterceptor`, `AddInterceptorFor`, `SetErrorHandler` |
| `<cors path origin [methods headers max-age]>` | `AddCors` |
| `<cache path max-age [immutable]>` | `AddCache`: per quanti secondi il browser tiene, senza richiederli, i file serviti a quell'indirizzo e sotto (file della radice e file di `SendFile`, non le pagine); `max-age="0"` = si richiede ogni volta, che è ciò che vale senza regole; `immutable="true"` solo dove il contenuto di un indirizzo non cambia mai. Vince la regola dell'indirizzo più lungo. Stile e script non ne hanno bisogno: `Server.Asset` dà loro un indirizzo con la versione, che vale un anno |
| `<etag path>` | `AddBodyETag`: le pagine e i controller a quell'indirizzo e sotto rispondono col validatore del loro corpo (`ETag`), e a chi ha già quella risposta il server manda un 304. La pagina gira lo stesso: si risparmia l'invio, non il lavoro (per risparmiare il lavoro: `NotModified` nel controller). Non per una risposta che porta un cookie nuovo |
| `<security [path frame referrer opener hsts hsts-subdomains csp csp-report-only]>` | `AddSecurity`, `SetHsts`: le intestazioni di sicurezza di quegli indirizzi (tutto il sito senza `path`; `hsts` solo lì, e vuole `--trust-proxy`); ciò che una regola non scrive lo eredita da quella del percorso più corto (`TECNICO.md`, «Intestazioni di sicurezza») |
| `<protect path [role login except methods scope]>` | `AddProtection`: quegli indirizzi vogliono qualcuno che è entrato («Chi è entrato», più sotto) |
| `<migrations db path>` | `AddMigrations`: la cartella dei file SQL numerati di una base di dati, applicati all'avvio (`TECNICO.md`, «Migrazioni»); `path` parte dalla cartella di questo file |
| `<formats numbers date time datetime currency currency-decimals>` | `PspSetFormats`: come il sito scrive numeri e date («I validatori nei moduli»); vale per tutto il file |
| `<message key text>` | `PspSetFaultText`: il testo di un rifiuto (`required`, `iban.checkdigit`) |
| `<rules class>` o `<rules name>`, con dentro `<field name …>` | le regole dei campi di un modulo, per una classe o con un nome libero («Le regole dichiarate una volta») |
| `<entity class [table db key auto mutable]>`, con dentro `<id name [column]>`, `<version name [column]>`, `<property name [column] [empty-null] [true false]>`, `<column property [name] [empty-null]>`, `<skip property>`, `<formula property>SQL</formula>`, `<where>condizione</where>`, `<reference property by [cascade]>`, `<children property by [order] [cascade] [orphans]>`, `<many-to-many property through own other [order]>`, `<query name>testo</query>` | come una classe sta in una tabella, per il DAO generico («Il DAO generico») |
| `<bean id class [scope] [autowire]>` | un DAO o un servizio. `scope="request"` (se non si scrive): uno per richiesta, lo stesso per tutti quelli che lo ricevono in quella richiesta, creato solo se qualcuno lo chiede; un DAO lavora sulla base di dati della richiesta (`Db()`), un servizio ha gli strumenti di `TPspBean`. `scope="singleton"`: uno per tutto il server, creato all'avvio (solo un servizio) |
| `<bean class>` senza `id` | come riempire un controller, un intercettore o la classe degli errori (che nascono comunque a ogni richiesta) |
| `<property name ref>` | la proprietà riceve l'oggetto con quell'`id` |
| `<property name value>` | la proprietà riceve il valore scritto |
| `autowire="byType"` su un `<bean>`, `default-autowire="byType"` su `<beans>` | le proprietà non nominate si riempiono da sole con l'unico oggetto dichiarato del loro tipo (o di una classe che ne deriva). Più candidati: errore, si sceglie con `ref`. Quello di `<beans>` vale anche per i controller, gli intercettori e la classe degli errori che il file non nomina |

**Tutto è controllato all'avvio**, e un errore ferma il server col file, l'elemento e il motivo: una classe che non
c'è, una proprietà che la classe non ha, un `ref` senza oggetto o di tipo sbagliato, un valore che non è un
numero, un attributo o un elemento sconosciuto, un oggetto `singleton` che terrebbe un oggetto di una richiesta,
un giro (A tiene B che tiene A), e **una proprietà di tipo oggetto rimasta vuota** in un oggetto dichiarato o in
un controller, un intercettore o una classe degli errori in uso (in Blaise usare un `nil` non è un'eccezione:
cade il programma; per questo si ferma prima). Un sito che dichiara tutto nel file mette
`PspContextRequired := True` prima di `PspRunHttpServer`: senza `--context` non parte.

    sito.xml: <controller path="/" class="THomController">: la classe THomController non è fra quelle descritte dal generatore …

**Un controllo dello stato di salute** è un servizio che deriva da `TPspHealthCheck` (`pspbean`), dichiarato
`singleton`: `/ready`, sulla porta di `--status-port`, lo interroga e lo riferisce col suo `id`
(`TECNICO.md`, «Stato di salute»). `Check` dà `''` se va bene, altrimenti che cosa non va in una riga;
un'eccezione vale come un controllo non passato. È l'`HealthIndicator` di Spring.

    type
      TUploadFolderCheck = class(TPspHealthCheck)
      public
        function Check: string; override;
      end;

    function TUploadFolderCheck.Check: string;
    begin
      Result := '';
      if (UploadFolder() <> '') and not FolderWritable(UploadFolder()) then
        Result := 'la cartella delle foto non si lascia scrivere';
    end;

    <bean id="uploads" class="TUploadFolderCheck" scope="singleton" autowire="no"/>

È quello della bottega (`examples/bottega/src/main/pascal/services/uploadfoldercheck.pas`). `UploadFolder()`
è la cartella di `--uploads` (vuota se il server non ne ha una), `FolderWritable(cartella)` dice se il
programma può crearci file: sono i due strumenti che la classe di base dà, perché un controllo vive fuori
dalle richieste: non ha sessione né `Db()`, non può ricevere un DAO, e `Check` può essere chiamato da più
richieste insieme (non tiene stato). Le basi di `--db` le controlla già il server. Senza
`scope="singleton"` l'avvio si ferma.

**Un lavoro in sottofondo** è una classe che deriva da `TPspJob` (`pspbean`), dichiarata con `<job>`
invece che con `<bean>`: il server la fa girare da sé, a intervalli (`every="10m"`) o a un'ora del giorno
(`at="03:40"`), fuori dalle richieste (`TECNICO.md`, «Lavori in sottofondo»). È lo `@Scheduled` di Spring.

    type
      TLogCleanupJob = class(TPspJob)
      private
        FAppLogs: TAppLogDao;
        FKeep: Int;
      public
        procedure Run; override;
      published
        property AppLogs: TAppLogDao read FAppLogs write FAppLogs;
        property Keep: Int read FKeep write FKeep;
      end;

    procedure TLogCleanupJob.Run;
    begin
      FAppLogs.TieniLeUltime(FKeep);
    end;

    <job id="logCleanup" class="TLogCleanupJob" at="03:40">
      <property name="Keep" value="20000"/>
    </job>

È quello della bottega (`services/logcleanupjob.pas`): ogni notte, delle righe dei registri finite nella
base restano le ultime ventimila. A differenza di un controllo dello stato di salute, un lavoro **riceve i
DAO**: a ogni giro il server crea un oggetto nuovo, con una sessione sua sulla base, e gli riempie le
proprietà come a un controller (qui `AppLogs` per tipo, `Keep` dal file). Non ha una richiesta:
`GetSession`, `Form` e gli altri danno un errore che lo dice; ha `Db()`, la posta (`SendMail`,
`SendMailLater`, `MailHtml` e gli altri, tranne i file caricati), i registri. Se
`Run` lascia uscire un'eccezione il giro è fallito: va nei registri (`psp.jobs`), ciò che era in una
transazione aperta è annullato, e il lavoro riparte al giro dopo. Un lavoro lungo guarda `Stopping()` fra
un passo e l'altro: all'arresto ha pochi secondi. Gli orari stanno in memoria (un giro che cade a programma
spento è perso); con più programmi sulla stessa base un giro lo fa uno solo se il sito ha la coda
(`<job-queue>`, qui sotto), altrimenti ognuno fa i suoi: i limiti sono in `TECNICO.md`.

Un lavoro riceve anche gli altri oggetti del sito, non solo i DAO: nella bottega la pulizia dei token
(`services/tokencleanupjob.pas`) riceve `TAccesso`, la classe che deriva da `TPspAuth`, e ne chiama
`PurgeTokens`; quella del registro dell'area (`auditcleanupjob.pas`) il suo DAO. **Che cosa hanno fatto i
lavori** lo mostra una pagina del sito: nella bottega `/admin/lavori` (`adminlavoricontroller.pas`, solo
amministratori) elenca i lavori dichiarati con l'ultimo giro e il prossimo (`PspJobs().Snapshot()`), la
coda, e le righe fallite, che da lì si rimettono in coda o si tolgono (`PspQueuedJobs`, `PspRequeueJob`,
`PspDiscardJob`: `TECNICO.md`, «La coda»).

**Un lavoro in coda** è lo stesso `TPspJob`, senza orario: `<job id="orderMail" class="TOrderMailJob"
queue="true" attempts="5"/>`, con `<job-queue db="bottega"/>` che dice in quale base sta la coda (tabella
`psp_jobs`, dal passo compilato `TPspJobTableStep`). Un controller, un servizio o un altro lavoro lo chiede
con `Enqueue('orderMail', Codice)` (o `EnqueueLater(…, secondi)`) e la richiesta non lo aspetta: gira dopo,
con `Payload` (il testo dato: un identificativo, da cui rileggere i dati) e `Attempt` (che tentativo è).
Se fallisce si riprova più tardi, fino ad `attempts` volte, poi resta nella tabella col motivo. Chiesto
dentro una transazione, esiste solo se la transazione è confermata. Può girare due volte (consegna «almeno
una volta»): va scritto perché non faccia danni. È lo `@Async` di Spring, con una coda che sopravvive al
riavvio (`TECNICO.md`, «La coda»).

**Una lettera in coda** non chiede un lavoro scritto dal sito: in un controller (o in un lavoro)
`SendMailLater(destinatario, oggetto, testo)` al posto di `SendMail`, con `MailHtml`, `MailReplyTo`,
`MailCc` e `MailBcc` prima, come sempre. Chi ha fatto la richiesta non aspetta il relay, e se il relay
non risponde la lettera si riprova da sé per un'ora abbondante. Non porta allegati. La bottega conferma
così gli ordini (`confermacontroller.pas`).

**Lo stato in una pagina dell'area riservata.** `PspStatus()` (unità `pspstatus`) dà a un controller ciò che
la porta di `--status-port` dà a chi sorveglia, anche se quella porta è spenta: `PspStatus().Results()` sono
gli esiti dei controlli (`Name`, `Problem` vuoto se passa; tenuti 5 secondi), e i numeri si leggono da
`pspmetrics` (`PspRequestTotal()`, `PspRequestCount(2)`, `PspRequestMillis()`, `PspMailCount(True)`,
`PspRateRefusalCount()`, `PspUptimeSeconds()`, `PspResidentBytes()`) e dallo stesso oggetto
(`Site.ActiveRequests()`, `Site.OpenConnections()`, `Sessions().Count()`, `Databases().InUse(indice)`,
`Engine.CachedPages`). Nella bottega è `/admin/stato` (`adminstatocontroller.pas`), solo per
l'amministratore: il testo di un controllo non passato è quello del driver, e non va mostrato a tutti. È la
pagina di Spring Boot Admin sopra Actuator.

Uno `singleton` è condiviso da tutte le richieste, che corrono insieme su più thread: i suoi campi si leggono
soltanto, oppure si proteggono (`psplock`). Non ha una richiesta: `Db()`, `GetSession` e gli altri strumenti lì
danno errore. Dal programma le stesse cose si fanno con `PspBeans().DefineBean`, `AddControllerByName`,
`AddInterceptorByName`, `SetErrorHandlerByName`, e il file si legge con `PspLoadContextFile`.

### Chi è entrato: `TPspAuth` (unità `pspauth`)

L'accesso con nome e parola d'ordine, tenuto nella sessione. Il motore fa la parte uguale per tutti i siti; il
sito dice solo **dove stanno gli utenti**, derivando `TPspAuth` e riscrivendo due metodi: è lo
`UserDetailsService` di Spring Security, col suo `AuthenticationManager`.

    TAccesso = class(TPspAuth)
    private
      FUtenti: TUtenteDao;
    protected
      function FindByName(const Name: string; Account: TPspUser): Boolean; override;
      function FindById(const Id: string; Account: TPspUser): Boolean; override;
    published
      property Utenti: TUtenteDao read FUtenti write FUtenti;     // la riempie il file del sito
    end;

    function TAccesso.FindByName(const Name: string; Account: TPspUser): Boolean;
    var
      Riga: TUtente;
    begin
      Riga := TUtente.Create();
      Result := Utenti.PerNome(LowerCase(Name), Riga);
      if Result then
      begin
        Account.Id := IntToStr(Riga.Id);          // la chiave, come testo
        Account.Name := Riga.Nome;
        Account.PasswordHash := Riga.Impronta;    // scritta con PspPasswordHash
        Account.Roles := Riga.Ruolo;              // più ruoli: separati da virgole o spazi
        Account.Active := Riga.Attivo;
        Account.Version := Riga.Versione;         // cresce a ogni cambio di parola
      end;
    end;

    <bean id="accesso" class="TAccesso"/>          <!-- uno per richiesta; singleton è rifiutato all'avvio -->

Chi lo riceve in una proprietà `published` (un controller, un intercettore) ha:

| | |
|---|---|
| `Login(Nome, Parola)` | `plEntered`: è dentro; `plRefused`: nome che non c'è, utente non attivo o parola sbagliata, senza dire quale; `plTooMany`: troppi tentativi, la parola non è stata nemmeno controllata |
| `RetryAfter` | dopo `plTooMany`: fra quanti secondi si può riprovare (per `Retry-After`) |
| `CurrentUser` | chi è entrato (`TPspUser`: `Id`, `Name`, `Roles`, `Version`); mai `nil`: se non è entrato nessuno `Id` è `''` |
| `Authenticated`, `HasRole('catalogo')` | c'è qualcuno; ha quel ruolo (maiuscole e minuscole non contano) |
| `Logout` | esce: la sessione resta, con un identificativo nuovo |
| `ReturnAddress(Altrimenti)` | dopo l'ingresso: l'indirizzo che voleva chi è stato rimandato alla pagina d'accesso, una volta sola; `Altrimenti` se non c'è. Lo ricorda da sé la regola `<protect>` che rimanda; una guardia del sito lo fa con `RememberReturn(Indirizzo)`. Solo richieste `GET` e solo indirizzi del sito: mai uno esterno |
| `KeepSession(Versione)` | chi è dentro ha appena cambiato la sua parola (la versione è cresciuta): questa sessione resta, con un identificativo nuovo; le altre e i token cadono. Va chiamata dopo aver riconosciuto chi è dentro |
| `ClearAttempts(Nome)` | azzera il conto dei tentativi per un nome (dopo un recupero della parola riuscito) |
| `SignIn(Utente)` | fa entrare senza chiedere la parola: dopo che l'ha appena scelta (registrazione, collegamento di recupero) |

Che cosa fa il motore, senza che il sito lo scriva:

- **Limite ai tentativi**: 5 ogni 5 minuti per indirizzo e 10 per nome (`MaxPerAddress`, `MaxPerName`,
  `WaitSeconds`: si cambiano nel costruttore della classe del sito); un ingresso riuscito li azzera.
- **Stesso tempo e stessa risposta** per un nome che non c'è, un utente non attivo e una parola sbagliata:
  l'impronta si calcola sempre.
- **Identificativo di sessione nuovo** all'ingresso e all'uscita (`RenewSession`).
- **L'utente si rilegge a ogni richiesta** (una volta sola, alla prima domanda): chi è stato disattivato o tolto
  non è più dentro; e la sessione porta la `Version` dell'ingresso, così un cambio di parola chiude le altre
  sessioni di quell'utente. Chiedere chi è entrato non apre una sessione.
- **Tre avvisi per il registro del sito**, da riscrivere se servono: `Entered(Utente)`, `Refused(Nome, Troppi)`,
  `Left(Utente)`.

Da sapere: la proprietà di chi lo riceve ha il tipo della classe del sito (`TAccesso`), non `TPspAuth`.

**Le regole nel file del sito** (`<protect>`): quali indirizzi vogliono qualcuno che è entrato, e con quale
ruolo, senza scrivere un intercettore. È l'`<intercept-url pattern access>` di Spring Security.

    <bean id="accesso" class="TAccesso"/>
    <protect path="/admin" login="/admin/entra" except="/admin/recupera, /admin/reimposta"/>
    <protect path="/admin/ordini" role="amministratore, ordini"/>

| Attributo | |
|---|---|
| `path` | l'indirizzo e tutto ciò che sta sotto (`/admin` copre `/admin/ordini/7`, non `/administrator`); `/` è tutto il sito |
| `role` | i ruoli fra cui averne uno, separati da virgole o spazi; senza, basta essere entrati |
| `login` | dove mandare un browser che non è entrato (302); quell'indirizzo resta aperto. Senza: 401 |
| `except` | altri indirizzi che restano aperti, con ciò che sta sotto |
| `methods` | i metodi HTTP per cui la regola vale (`POST, PUT, DELETE`); senza, tutti. `GET` vale anche per `HEAD` |
| `scope` | gli ambiti fra cui un token deve averne uno (`scrittura`); chi è entrato con la sessione passa comunque |

- Devono essere soddisfatte **tutte** le regole che coprono l'indirizzo (la prima che dice di no risponde).
- **Chi non è entrato**: un browser va a `login`; chi parla JSON (`Accept`, o un indirizzo `api="true"`) riceve
  401 come «problema» JSON.
- **Chi non ha il ruolo**: 403. Con una classe degli errori del sito la risposta è la sua
  (`TPspErrorHandler.Forbidden(Detail)`, con la vista e la testata delle altre pagine); a chi parla JSON un
  «problema» 403.
- Le regole girano **prima** degli intercettori e del controller, e valgono anche per un indirizzo che sotto
  `path` non esiste (chi non è entrato non scopre quali indirizzi ci sono).
- **Anche i file e le pagine della radice**: una regola copre i controller, le pagine `.psp` servite
  direttamente e i file veri (un PDF, un'immagine) sotto `path`, anche con `path="/"`. Per un file il
  server guarda sia l'indirizzo chiesto sia il percorso del file sul disco: scriverlo in un altro modo
  (`%2F`, barre doppie, la cartella al posto del suo `index.psp`) non lo fa uscire. Chi non è entrato
  riceve lo stesso rimando o lo stesso 401 di un controller. Da sapere: con `path="/"` anche il foglio di
  stile vuole l'accesso, se non sta in `except`; una richiesta sotto una regola apre la sessione anche per
  un'immagine (fuori dalle regole un file non costa nulla di più); una pagina protetta si esegue dopo le
  regole, in una seconda passata.
- **Su un indirizzo `api="true"` la sessione del browser non dice chi è** (lì il token dei moduli non c'è:
  un altro sito potrebbe far partire la richiesta col cookie del visitatore): `CurrentUser` è vuoto e
  `Login` è rifiutato. Lì chi chiama si presenta con un token (qui sotto).
- Serve un oggetto di una classe che deriva da `TPspAuth`, uno solo: senza, le regole fermano l'avvio.
  Dal programma: `PspBeans().AddProtection(Path, Roles, Login, Open)`.

Ciò che una regola non sa dire (un permesso che dipende dai dati) resta in un intercettore, che riceve lo
stesso oggetto: `if not Accesso.Authenticated() then Redirect('/entra')`.

**I token personali per le API**: un utente entrato fa nascere un token, lo dà a un programma, e quel
programma lo manda a ogni richiesta in `Authorization: Bearer psp_…`. Valgono **solo sugli indirizzi
`api="true"`**, dove riempiono lo stesso `CurrentUser`. Sono testi opachi (non JWT): si revocano, e nella base
c'è solo la loro impronta.

    function TAccesso.TokenBase: string;          // dove sta la tabella psp_tokens: il nome dato a --db
    begin
      Result := 'bottega';
    end;

    PspAddMigrationStep('bottega', 11, '011 token', TPspTokenTableStep.Create());   // nel programma, prima di PspRunHttpServer

    <protect path="/api/prodotti" methods="POST, PUT, DELETE" scope="scrittura"/>   <!-- leggere è libero -->

| | |
|---|---|
| `IssueToken(Nome, Ambiti, Giorni)` | un token nuovo per chi è entrato **con la sessione**: restituisce il testo, che si vede solo qui. `Ambiti`: parole separate da virgole o spazi (`'lettura scrittura'`); `Giorni` 0 = senza scadenza. Un dato sbagliato è un'eccezione col motivo |
| `Tokens` | i token non revocati di chi è entrato (`TPspToken`: `Id`, `Name`, `Scope`, `CreatedAt`, `ExpiresAt`, `LastUsedAt` in secondi dal 1970, 0 = mai) |
| `RevokeToken(Id)` | revoca un token di chi è entrato; `RevokeTokensOf(Chiave)` tutti quelli di un utente, per chi amministra |
| `ViaToken`, `HasScope('scrittura')` | la richiesta si è presentata con un token; ha quell'ambito (con la sessione `HasScope` è sempre vero: lì decidono i ruoli) |
| `TokenId` | l'identificativo (non segreto) del token della richiesta, `''` senza token: per il registro del sito |
| `PurgeTokens(Giorni)` | toglie dalla tabella i token revocati e quelli scaduti da più di `Giorni`: quanti. `IssueToken` lo fa da sé (30 giorni) |
| `TokenRetryAfter` | troppi token sbagliati da questo indirizzo (`MaxTokenFailures`, 20 ogni `WaitSeconds`): fra quanti secondi si riparte, 0 se non è così. Intanto i token non si guardano, nemmeno quelli giusti; su un indirizzo protetto il motore risponde 429 con `Retry-After`. Un token giusto non azzera il conto |

- **Valori monouso** (il collegamento per una parola nuova, la conferma di un indirizzo di posta, un
  invito): valgono una volta e scadono, e non serve essere entrati. Stanno nella tabella `psp_once`, nella
  stessa base dei token, da un passo compilato suo (`TPspOnceTableStep`); nella base c'è solo l'impronta.

  | | |
  |---|---|
  | `IssueOnce(Scopo, Carico, Minuti)` | un valore nuovo (64 cifre), da mandare a chi lo deve usare. `Scopo` dice a che cosa serve (un valore nato per una cosa non vale per un'altra), `Carico` ciò che porta con sé (la chiave dell'utente) |
  | `PeekOnce(Scopo, Valore, Carico)` | vero se vale ancora, senza usarlo: per mostrare il modulo |
  | `ConsumeOnce(Scopo, Valore, Carico)` | lo usa: vero una volta sola, anche fra due richieste insieme |
  | `DropOnce(Scopo, Carico)` | toglie tutti quelli di uno scopo con quel carico (gli altri collegamenti dello stesso utente): quanti |

- **Secondo fattore** (codici a tempo, TOTP: sei cifre che l'applicazione sul telefono cambia ogni trenta
  secondi; unità `psptotp`). Si accende nel costruttore della classe del sito (`SecondFactor := True`) e
  vuole la base dei token e il passo compilato `TPspTotpTableStep` (tabelle `psp_totp`, col segreto di ogni
  utente, e `psp_totp_codes`, con le impronte dei codici di riserva). Chi l'ha attivato, dopo la parola
  d'ordine **non è ancora entrato**: `Login` risponde `plSecondFactor` e il sito mostra il modulo del
  codice. Chi è obbligato ad averlo (`SecondFactorRequired`, da riscrivere: di suo nessuno) e non l'ha
  riceve `plEnroll`: non è entrato, e l'unica cosa che può fare è attivarlo. È il `MfaAuthenticationHandler`
  che in Spring Security si scrive a mano.

  | | |
  |---|---|
  | `Login(Nome, Parola)` | due esiti in più: `plSecondFactor` (manca il codice), `plEnroll` (deve attivarlo) |
  | `LoginCode(Codice)` | il codice del telefono o un codice di riserva: `plEntered`, `plRefused`, `plTooMany` (`MaxCodes`, 5 sbagliati per utente ogni `WaitSeconds`) |
  | `PendingStep`, `PendingUser` | che cosa manca a chi ha dato la parola in questa sessione (`plSecondFactor`, `plEnroll`, `plRefused` = nessuno), e chi è. Vale dieci minuti |
  | `TotpBegin` | il segreto (32 caratteri) da mostrare a chi attiva: chi è entrato, o chi ha ricevuto `plEnroll`. Lo stesso finché non è confermato |
  | `TotpUri(NomeDelSito)` | lo stesso segreto come indirizzo `otpauth://`, per un collegamento o un codice QR |
  | `TotpConfirm(Codice, Codici)` | il primo codice dell'applicazione: se è giusto il secondo fattore è attivo, `Codici` riceve i dieci codici di riserva (si vedono solo qui) e chi era a metà strada è dentro |
  | `TotpActive`, `TotpActiveFor(Id)` | vero se chi è entrato, o quell'utente, l'ha attivo |
  | `TotpCheck(Codice)` | chi è entrato ridà un codice: prima di toglierlo o di rifare i codici di riserva |
  | `TotpDisable`, `TotpDisableFor(Id)` | lo toglie a chi è entrato, o a un utente (chi amministra, per un telefono perso) |
  | `TotpNewCodes(Codici)`, `TotpCodesLeft` | dieci codici di riserva nuovi (quelli di prima cadono); quanti ne restano |
  | `SignInStep(Utente)` | come `SignIn`, ma col secondo fattore: per chi rientra da un collegamento di recupero, così la posta non lo salta |

  Un codice vale **una volta** (anche fra due richieste insieme) e si accetta quello del mezzo minuto prima
  e dopo, per un orologio non preciso; un codice di riserva, usato, sparisce. I token personali delle API
  **non** lo chiedono: chi ne crea uno è già entrato col secondo fattore. Avviso per il registro:
  `TotpChanged(Id, Attivo)`. Limiti: il segreto è nella base **in chiaro** (serve per calcolare i codici:
  chi legge la base li può generare); l'ora del server deve essere giusta. Il codice QR dell'indirizzo lo
  disegna `QrCode(indirizzo)` in una vista, o `PspQrSvg` (`pspqr.pas`) in un programma.
- **Entrare con un fornitore esterno** (OpenID Connect: Google, Microsoft, Keycloak…; in Spring è
  `oauth2Login`). Il sito si registra presso il fornitore, che gli dà un identificativo e un segreto e vuole
  sapere l'indirizzo di ritorno. Nel programma un oggetto per fornitore, creato una volta e usato da tutte
  le richieste (tiene da parte il documento e le chiavi del fornitore):

      Google := TPspOidcClient.Create('https://accounts.google.com', Identificativo, Segreto,
        'https://negozio.example/admin/ritorno');

  | In `TPspAuth` | |
  |---|---|
  | `ExternalBegin(Fornitore)` | l'indirizzo del fornitore a cui rimandare il browser; ricorda nella sessione i tre valori casuali del giro (dieci minuti) |
  | `LoginExternal(Fornitore, Code, State)` | all'indirizzo di ritorno, coi due campi che il fornitore manda: cambia il codice col token d'identità, lo controlla, chiede al sito chi è, e lo fa entrare. Risponde come `Login`: `plEntered`, `plSecondFactor`, `plEnroll`, `plRefused`, `plTooMany` |
  | `ExternalReason` | perché `plRefused`: per il registro, non per chi sta entrando (a lui un messaggio solo) |
  | `ExternalClaims` | ciò che il fornitore ha affermato: `Issuer`, `Subject`, `Email`, `EmailVerified`, `Name` |
  | `EnteredFrom` | dentro `Entered`: l'emittente del fornitore da cui arriva chi sta entrando, `''` se ha dato la parola; vale anche quando in mezzo c'è stato il codice del secondo fattore o la sua attivazione (lì `ExternalClaims` è `nil`: è un'altra richiesta) |
  | `FindExternal(Claims, Account)` | **da riscrivere**: l'utente del sito che corrisponde. Di suo falso: nessuno entra così |

  **Chi è l'utente lo decide il sito**, in `FindExternal`: il motore non crea utenti. Di solito è quello con
  quell'indirizzo di posta, **solo se `Claims.EmailVerified`** (un indirizzo non verificato l'ha scritto
  chiunque); meglio ancora quello a cui il sito ha legato la coppia `Issuer` e `Subject`, che non cambia
  se la persona cambia indirizzo. Il **secondo fattore** del sito vale anche per chi arriva da fuori:
  `LoginExternal` finisce come `Login`, quindi chi l'ha attivo deve dare il codice e chi è obbligato
  deve attivarlo. Il ritorno vale **una volta** e solo nella sessione da cui si è partiti; un utente non
  attivo non entra; al più venti ritorni ogni cinque minuti per indirizzo (quattro volte `MaxPerAddress`).
  Se il fornitore rimanda con `error=…` (la persona ha detto di no) il sito lo vede dal campo e non chiama
  `LoginExternal`, o lo chiama con un codice vuoto e riceve `plRefused`.

  Del token d'identità si controlla ciò che la norma chiede: firma **RS256** con le chiavi che il fornitore
  pubblica (mai `none`, mai una firma col segreto condiviso), emittente, destinatario (`aud`, `azp`),
  scadenza e data (un minuto di scarto fra gli orologi: `Leeway`), `nonce`. Le richieste al fornitore
  vanno in HTTPS col certificato controllato; `AllowHttp` ammette `http://` solo per le prove
  (`tools/fornitore_finto.py`), `TrustCaFile` aggiunge un'autorità per un fornitore interno. `Scope` è
  ciò che si chiede (`openid email profile`). Il motore non conserva il token né chiede altro al fornitore:
  finito l'ingresso, la sessione è quella di sempre. Limiti: solo RS256 (è quella che ogni fornitore deve
  avere; niente ES256); niente uscita presso il fornitore (chi esce dal sito resta entrato da lui);
  l'emittente dev'essere scritto esattamente come nei token (per Microsoft quello col proprio «tenant»:
  `https://login.microsoftonline.com/<tenant>/v2.0`, non `common`); serve OpenSSL 3 sul server
  (`libssl.so.3`).

- **Com'è fatto**: `psp_`, sedici cifre che lo nominano (l'`Id` degli elenchi e della revoca), un trattino basso,
  quarantotto cifre di segreto. Il prefisso serve a riconoscerlo se finisce dove non deve (un deposito, un registro).
- **Quando smette di valere**: revocato, scaduto, utente non attivo o tolto, **parola cambiata** (porta la
  `Version` dell'utente, come la sessione).
- Un token non ne fa nascere altri e non revoca: `IssueToken`, `Tokens` e `RevokeToken` vogliono la sessione.
  Al più 50 token per utente.
- «Ultimo uso» si riscrive al più ogni cinque minuti, non a ogni richiesta.
- **La tabella** `psp_tokens` la crea `TPspTokenTableStep`, una migrazione compilata da registrare col proprio
  numero (`TECNICO.md`, «Migrazioni»); il suo testo è `PspTokenTableSql`, uguale su SQLite, PostgreSQL e MySQL.
- Due avvisi in più per il registro: `TokenIssued(Utente, Token)`, `TokenRevoked(Utente, Id)`.

### Come organizzare un sito: `examples/bottega`

    project.xml                        il modulo PasBuild: programma, dipendenze (motore, basedb)
    context.xml                        il file del sito: oggetti delle viste, DAO e chi li riceve, indirizzi
    src/main/pascal/bottega.pas        il programma: avvia (ciò che c'è da registrare lo dice context.xml)
    src/main/pascal/models/            una classe per file (carrellomodel.pas → TCarrello): dati e regole, niente SQL
    src/main/pascal/dao/               l'accesso ai dati (carrellodao.pas → TCarrelloDao): le query stanno solo qui
    src/main/pascal/controllers/       un controller per file (carrellocontroller.pas → TCarrelloController)
    src/main/pascal/controllers/admin/ l'area riservata: guardia (adminguard), base col controllo del ruolo
                                       (admincontroller), accesso, ordini, prodotti e foto, utenti e profilo
    src/main/pascal/adminconfig.pas    il primo amministratore, dall'ambiente del programma
    src/main/pascal/generated/         bottegabeans.pas, scritta dal generatore: non si modifica a mano
    views/                             le viste (.psp), le parti incluse, before.psp
    www/                               solo ciò che il browser può chiedere: stile, script, global.psp
    migrazioni/                        lo schema della base: file SQL numerati (e due .psp, in Pascal), applicati all'avvio (context.xml)

Le sottocartelle di `src/main/pascal` non vanno dichiarate: `project.xml` nomina solo il programma
(`bottega.pas`). Si compila con `./build.sh` dalla radice del repository (programma:
`examples/bottega/target/bottega`), si avvia con `examples/bottega/avvia.sh PORTA --dev`, si prova con
`./build.sh livetest -m bottega` (`src/test/pascal/bottega.livetests.pas`). Le viste usano anche le classi dichiarate nelle pagine (`views/before.psp`).

Chi chiama chi: il controller chiede a un DAO di riempire un model, poi sceglie la vista; la vista legge
il model. Un DAO è una classe Pascal qualunque (non un oggetto del sito) creata sulla sessione della base
della richiesta. Nella bottega li dichiara `context.xml` (`<bean id="prodotti" class="TProdottoDao"/>`) e li
ricevono le proprietà published della classe base dei controller (`Prodotti.Trova(…)`, `Carrelli.Carica(…)`),
per tipo (`default-autowire="byType"`); la guardia dell'area riservata li riceve scritti uno per uno, come
esempio dell'altra strada. Senza il file si creano a mano: `TProdottoDao.Create(Db())`.
Perché un DAO possa riempirli, i model hanno proprietà scrivibili: le viste, per convenzione, le leggono
soltanto. Il nome della base (`--db=bottega=…`) è scritto in un posto solo, `basedao.pas`.

Tre DAO non scrivono l'SQL delle operazioni di sempre: derivano dal DAO generico (`TPspEntityDao`, «Il DAO
generico»). `TCategoriaDao` legge, crea e cambia le categorie con `FindFiltered`, `Get`, `Save`, `Update`
(resta a mano «togli solo se è vuota»); `TAppLogDao` dà a `/admin/errori`
la sua pagina con una ricerca per esempio e `FindForTable`. La tabella la dice la classe (`TCategoria.Mapping`),
la base il file del sito (`<entity class="TCategoria" db="bottega"/>`). `TUtenteDao` legge, conta, elenca
e crea gli utenti; qui la mappatura sta tutta nel file del sito, colonna per colonna come in un file
`hbm.xml` (`<entity class="TUtente" table="utenti" db="bottega" auto="false">` con `<id>` e i
`<property>`): l'impronta della parola d'ordine, la versione e le date sono proprietà della sezione
`public` di `TUtente`, conservate ma mai mostrate alle viste né al JSON («Conservare senza mostrare»).
Le sue scritture di una o due colonne (cambio della parola, ultimo accesso, ruolo, posta) passano dalla
sessione: `Find`, si cambia la proprietà, `Flush` scrive quella colonna sola; in `TUtenteDao` non c'è
SQL. Lo scambio di posto di due categorie è lo stesso dentro `InTransaction` (due oggetti seguiti, la
sessione scrive alla conferma). Le caratteristiche di un prodotto sono l'esempio di cascata:
`TSchedaTecnica` ha la lista `Voci` nella sezione `public`, dichiarata nel file del sito con
`<children property="Voci" by="ProdottoId" order="Ordine" cascade="save" orphans="delete"/>`;
`TSchedaTecnicaDao.Scrivi` cambia la lista (una voce cambiata, una nuova, una tolta) e non contiene
SQL: l'area le fa scrivere una per riga nel modulo del prodotto.

### Un'area riservata: `/admin` nella bottega

- **Chi entra**: gli utenti stanno nella base (`utenti`: nome, impronta della parola, ruolo, attivo), con
  `TUtente` e `TUtenteDao`. Il primo amministratore nasce dall'ambiente (`BOTTEGA_ADMIN`,
  `BOTTEGA_ADMIN_PASSWORD`, almeno 10 caratteri) quando la tabella è vuota; poi l'ambiente non conta più.
  Senza utenti e senza ambiente `/admin` dà 404. Parola dimenticata: un avvio con `BOTTEGA_ADMIN_RESET=1`
  e le due variabili ricrea quell'amministratore, o lo riporta attivo, con quella parola (poi va tolta).
- **Recupero per posta** (`AdminRecuperoController`, `RecuperoDao`): «Parola dimenticata?» compare in
  `/admin/entra` solo se il server ha posta e `--public-url`. `/admin/recupera` risponde allo stesso modo che
  l'utente esista o no, e ha un limite per indirizzo e per nome chiesto; se l'utente ha registrato un indirizzo
  (dal profilo, con la parola attuale, o da `/admin/utenti/{id}`) parte una lettera con
  `/admin/reimposta/<token>`, valido 30 minuti e una volta. Nella base c'è solo l'impronta del token.
- **Sopra il motore**: chi è entrato lo dice `TAccesso` (`accessoadmin.pas`), che deriva da `TPspAuth`
  («Chi è entrato», qui sopra): trova gli utenti con `TUtenteDao`, scrive nel registro ingressi, uscite,
  rifiuti e token creati o revocati, e nomina la base dei token. Limite ai tentativi, tempo uguale, sessione
  nuova e token sono del motore. Alla bottega resta ciò che è suo: il primo amministratore dall'ambiente,
  l'area che senza utenti non esiste (404), i ruoli per zona, il recupero della parola.
- **Sessioni e parola**: `utenti.versione` cresce a ogni cambio di parola (profilo, amministratore, recupero,
  ambiente) e la sessione porta quella dell'accesso: il motore le confronta, così un cambio di parola chiude
  le altre sessioni di quell'utente e fa cadere i suoi token. Chi la cambia dal profilo resta dentro
  (`KeepSession`).
- **Token per l'API**, dal profilo (`/admin/profilo`): nome, che cosa può (`lettura`, oppure `lettura
  scrittura` per chi può cambiare il catalogo), giorni di vita. Il testo si vede una volta, nella pagina
  dopo la creazione (un rimando: ricaricarla non ne crea un altro); in tabella restano nome, ambiti, date e il pulsante per revocarlo. La tabella `psp_tokens`
  nasce da un passo compilato (`PspAddMigrationStep('bottega', 11, '011 token', TPspTokenTableStep.Create())`
  in `bottega.pas`).
- **Secondo fattore** (codici a tempo; «Chi è entrato», qui sopra): obbligatorio per il ruolo
  `amministratore` (`TAccesso.SecondFactorRequired`), facoltativo per gli altri. Dopo la parola giusta chi
  l'ha attivo va a `/admin/codice` (il codice del telefono, o uno di riserva) e fino ad allora la guardia non
  lo vede; un amministratore che non l'ha va a `/admin/attiva` e non può fare altro: lì trova la chiave da
  inquadrare come codice QR (`QrCode` nella vista) o da scrivere a mano nell'applicazione (e il collegamento
  `otpauth://`), dà il primo codice, ed entra. I dieci codici
  di riserva si vedono una volta, nel profilo, dopo il rimando. Dal profilo, ridando un codice: codici di
  riserva nuovi, o via il secondo fattore (un amministratore lo riattiva al prossimo ingresso: serve a
  cambiare telefono). Telefono perso: un altro amministratore lo toglie dalla scheda dell'utente; per
  l'unico amministratore, l'avvio con `BOTTEGA_ADMIN_RESET=1` toglie anche quello. Il recupero della parola
  per posta non lo salta (dopo, si entra dalla pagina d'accesso). Nel registro: `accesso.fattore-attivato`,
  `accesso.fattore-tolto`, `accesso.codici-riserva`. Le tabelle nascono dal passo compilato 13
  (`TPspTotpTableStep`). Negli script di prova il codice lo calcola `tools/codice.py`, dal segreto nella base.
- **Entrare con un fornitore esterno** (OpenID Connect; «Chi è entrato», qui sopra): c'è solo se l'ambiente lo
  configura (`fornitoreconfig.pas`): `BOTTEGA_OIDC_ISSUER` (l'indirizzo del fornitore, in HTTPS),
  `BOTTEGA_OIDC_CLIENT`, `BOTTEGA_OIDC_SECRET`, `BOTTEGA_OIDC_NAME` (il nome sul pulsante), e se il sito ha
  `--public-url`: l'indirizzo di ritorno da registrare presso il fornitore è quello più `/admin/ritorno`.
  Allora la pagina d'accesso ha «Entra con…»: `/admin/fornitore` manda dal fornitore, `/admin/ritorno`
  riceve la risposta. **Chi arriva deve essere già un utente**: `TAccesso.FindExternal` lo cerca
  dall'indirizzo di posta (quello del profilo, unico), e solo se il fornitore dice di averlo verificato;
  nessuno nasce al primo ingresso. Il secondo fattore vale lo stesso: a un amministratore il codice si
  chiede comunque. A chi non entra la pagina dice una cosa sola; il motivo è nel registro
  (`accesso.fallito`, «dal fornitore: …»). Senza configurazione il pulsante non c'è e i due indirizzi danno
  404; un fornitore che non risponde dà 502 sulla pagina d'accesso, e con nome e parola si entra comunque.
  Nelle prove della bottega il fornitore è `tools/fornitore_finto.py`.
- **Ruoli**, un elenco fisso in `ModelBase` (`RuoloPuo`): `amministratore` tutto, `catalogo` prodotti, categorie e foto,
  `ordini` gli ordini. Una zona non nominata è solo dell'amministratore.
- **Guardia**: `TAdminGuard`, legato a `/admin`: chi non è entrato va a `/admin/entra`. Rilegge l'utente
  dalla base a ogni richiesta (chi viene disattivato o cambia ruolo lo sente subito) e riempie l'oggetto
  `Utente` per le viste. Il ruolo lo guarda `TAdminController.Handle`, la base dei controller dell'area:
  403 con una pagina, senza chiamare `Get` o `Post`. Non lo fa la guardia perché un intercettore che dice
  di no non può mostrare una vista.
- **Accesso**: un solo messaggio e lo stesso tempo per nome inesistente, utente disattivato e parola
  sbagliata (l'impronta si calcola sempre); `RenewSession` prima di segnare l'accesso. Al più 5 tentativi
  ogni 5 minuti per indirizzo e 10 per nome (`RateLimit`): oltre, 429 con `Retry-After` e la parola non
  viene nemmeno controllata.
- **Utenti** (`/admin/utenti`, solo amministratori): creare, cambiare ruolo, disattivare, dare una parola
  nuova. Nessuno cambia il proprio ruolo né si disattiva. `/admin/profilo`: ognuno cambia la sua parola,
  dando quella attuale.
- **Ordini e prodotti**: `TPspTable` per gli elenchi, `TPspForm` per la modifica, `Flash` per l'esito.
- **Foto**: fino a otto per prodotto, una riga ciascuna nella tabella `foto` (`FotoDao`: quali, in che ordine,
  da quale originale). Il tipo si legge dal file (`FileKind`), non da ciò che dichiara il browser. Si salva
  l'originale (`originale-foto-12.jpg`: nessun indirizzo lo serve, ha ancora i dati della fotocamera) e da lì
  `RifaiFoto` scrive tre misure, sempre JPEG (`foto-12-mini.jpg`…): miniatura e media quadrate, ritagliate al
  centro (160 e 600 punti), grande intera (1200). Il numero nel nome è quello della foto, non del prodotto:
  spostarla o toglierla non rinomina nulla. `/foto/{id}/{n}/{taglia}` manda la foto che il prodotto ha in
  posizione `n`; senza foto caricate valgono le quattro disegnate. «Rifai le misure» ripete lo stesso percorso
  dagli originali, per un prodotto o per tutti (due secondi per richiesta, poi propone di continuare). Le foto
  di quando ce n'era una sola per prodotto (`originale-prodotto-7.*`) si convertono alla prima apertura di
  `/admin/prodotti` dopo l'avvio.
- **Registro** (`RegistroDao`, `/admin/registro`, solo amministratore): chi ha fatto che cosa, da quale
  indirizzo. Ogni controller dell'area chiama `Registra(Azione, Oggetto, Dettaglio)` dopo un'azione riuscita
  (`prodotto.creato`, `foto.tolta`, `ordine.stato`, `utente.parola`…: la parte prima del punto è il gruppo per
  cui si filtra); un accesso fallito si scrive con `RegistraTentativo` e il nome provato. Non ci finisce mai
  una parola d'ordine. Le righe non si modificano dal sito; oltre ventimila si tolgono le più vecchie.
- **Logger** (`TAdminLoggerController`, `/admin/logger`, solo amministratore): i registri del programma
  (quelli di `--log-config`, non il registro qui sopra, che sta nella base): l'elenco dei logger col livello
  in vigore e dove scrivono, e accanto a ognuno una scelta per cambiarne il livello mentre il server gira
  (`PspLogLoggers`, `PspLogSetLevel` di `psplog.pas`; `doc/TECNICO.md`, «Registri»). Si può dare un livello
  anche a un nome che non è in elenco (`page.admin`). Il cambio vale fino alla rilettura del file dei
  registri e finisce nel registro dell'area (`logger.livello`).
- **Errori** (`TAdminErroriController`, `/admin/errori`, solo amministratore): avvisi ed errori dei registri
  del programma finiti nella base, dal più recente, col filtro per livello e l'identificativo della
  richiesta. Li scrive l'appender `Database` dei registri (`doc/TECNICO.md`, «Registri») nella tabella
  `app_logs`, dichiarata da `migrazioni/014_app_logs.sql`; `TAppLogDao` li legge soltanto. Senza
  quell'appender nel file dei registri la tabella resta vuota.
- **Catalogo** (ruolo `catalogo`): `/admin/prodotti/nuovo` crea un prodotto, che nasce fuori vendita;
  `/admin/categorie` crea, rinomina, riordina e toglie (solo se vuote) le categorie. Un prodotto non si
  cancella: `in_vendita = 0` lo toglie da negozio, listino, sitemap e carrelli (ogni lettura pubblica di
  `ProdottoDao` filtra `IN_VENDITA`; l'amministrazione usa `PerAmministrazione` e `Listino(…, True)`), mentre gli
  ordini fatti restano interi perché le loro righe hanno nome e prezzo propri. L'indirizzo ufficiale
  (`categoria/slug`) si riscrive quando il prodotto cambia categoria o la categoria cambia slug
  (`RiscriviIndirizzi`); l'indirizzo di prima rimanda con un 301. Lo slug di una categoria non può essere una
  parola che il sito usa come primo pezzo (`SlugCategoriaValido`). `PspUrlSlug` (unità `psputil`) è
  l'`UrlSlug` delle pagine, per i programmi compilati.

### Per chi viene da Spring MVC

| Spring MVC | Qui |
|---|---|
| `DispatcherServlet`, `@RequestMapping("/prodotto/{id}")` | il dispatcher, una classe sostituibile (`TPspDispatcher`, sopra), e `PspBeans().AddController('/prodotto/{id}', …)` |
| `@GetMapping`, `@PostMapping` | `Get`, `Post` del controller (un controller per indirizzo, non per metodo); oppure `AddAction('GET', indirizzo, classe, azione)`: più metodi nella stessa classe |
| `@PathVariable`, `@RequestParam` | `QueryString('id')`, `Form('nome')`; oppure i parametri di un'azione, riempiti per nome (`procedure Scheda(Id: Int)`) |
| `@ModelAttribute` su un parametro | `TPspForm.CopyTo(Oggetto)`; oppure un parametro il cui tipo è una classe `TPspRequestData` (`procedure Salva(Dati: TDatiUtente)`) |
| `Model.addAttribute("scheda", …)` | `Bean('Scheda')`: l'oggetto esiste già, il controller lo riempie |
| nome logico della vista e `InternalResourceViewResolver` (`/WEB-INF/views/` + nome + `.jsp`) | `View('prodotto')` e `--views=CARTELLA` (+ nome + `.psp`) |
| `/WEB-INF`: non raggiungibile dal browser | la cartella delle viste sta fuori dalla radice |
| `return "redirect:/carrello"` | `Redirect('/carrello')` |
| `@ResponseBody` | `ContentType` + `Write`, senza `View` |
| token CSRF di Spring Security, obbligatorio nei POST | `PostNeedsToken` (sì, se non si dice altro) |
| `@RestController` con Spring Security senza sessione (`csrf().disable()`, filtro del `Bearer`) | `api="true"` sull'indirizzo e i token di `TPspAuth` (`IssueToken`, `<protect … scope>`); oppure un intercettore con `BearerToken` |
| `@CrossOrigin`, `CorsRegistry` | `<cors path origin>` nel file del sito |
| `<intercept-url pattern access>`, `authorizeHttpRequests`, `AccessDeniedHandler` | `<protect path role login except>` nel file del sito; `TPspErrorHandler.Forbidden` |
| `@RequestBody` | un corpo JSON riempie gli argomenti dell'azione e il suo oggetto `TPspRequestData`, come un modulo |
| `ResponseEntity.created(…)`, `noContent()`, `ProblemDetail` | `Created`, `NoContent`, `Fail` (`Conflict`, `Unprocessable`): il problema in JSON a chi parla JSON |
| `WebRequest.checkNotModified(…)`, `ShallowEtagHeaderFilter` | `NotModified(Versione)` nel controller; `<etag path>` nel file del sito |
| `applicationContext.xml`, classe `@Configuration` | il file del sito (`context.xml`, `--context=FILE`, sopra); oppure le stesse cose in Pascal, con `PspBeans()` |
| `HandlerInterceptor` (`preHandle`, `postHandle`), `@ModelAttribute` comuni | `TPspInterceptor` (`Before`, `After`) e `PspBeans().AddInterceptor` |
| `@ExceptionHandler` nel controller, `@ControllerAdvice` | `OnError` del controller; per tutto il sito `TPspErrorHandler` con `PspBeans().SetErrorHandler` (`Missing`, `Failed`, `NotAllowed`, `PageFailed`: le pagine d'errore di `web.xml`, `<error-page>`) |
| `@Valid`, `BindingResult`, `<form:errors>` | `TPspForm`: `Bind`, i controlli, `Valid`, `CopyTo`; nella vista `Modulo.Error('campo')` |
| `RedirectAttributes.addFlashAttribute` | `Flash('avviso', …)` prima di `Redirect`; poi `FlashValue` o, nella pagina, `Flash('avviso')` |
| `@ResponseBody` con Jackson | `Json(PspJsonOf(Oggetto))`, con oggetti e liste dentro; `PspJsonPage` per la pagina di un elenco (il `Page` di Spring Data) |
| `@ExceptionHandler`, `@ControllerAdvice` | `OnError` nella classe base dei controller |
| `HandlerInterceptor` con `addPathPatterns("/admin/**")` | `PspBeans().AddInterceptorFor('/admin', …)` |
| `PasswordEncoder`, `changeSessionId()` di Spring Security | `PspPasswordHash` / `PspPasswordCheck`, `RenewSession` |
| `UserDetailsService`, `UserDetails`, `AuthenticationManager`, `SecurityContextHolder` | una classe da `TPspAuth` (`FindByName`, `FindById`), `TPspUser`, `Login`, `CurrentUser` |
| `JavaMailSender`, `MultipartFile` | `SendMail`, `FileCount`… `SaveFile` del controller |
| DisplayTag (`<display:table>`, `sortable`, `pagesize`) | `TPspTable` e `<%= Tabella.Render %>` |
| `@Repository`, DAO | le classi di `src/main/pascal/dao/`, da `TPspDao`: SQL con parametri |
| `RowMapper`, `BeanPropertyRowMapper` | `MapRow(Oggetto)` |
| `TransactionTemplate`, `@Transactional` | `InTransaction(Base, @Metodo)` |
| `DataAccessException`, `DuplicateKeyException` | `EPspDataError`, `EPspDuplicateKey` |
| `@Autowired`, `<property ref>`, `autowire="byType"` | una proprietà `published` scrivibile, riempita dal file del sito: `<property name ref>` oppure `autowire="byType"` |
| `@Service`, `@Scope("singleton")`, `@Scope("request")` | una classe da `TPspService`, dichiarata con `<bean id class scope>`; qui se non si dice altro è `request`, non `singleton` |
| `<property name value>`, `@Value` | `<property name value>` |
| iniezione nel costruttore, `@Qualifier`, `@Primary`, `@PostConstruct`, interfacce come tipo | non ci sono: si inietta nelle proprietà, per classe; fra più candidati si sceglie con `ref` |
| Hibernate (entità, sessione, caricamento pigro, HQL) | il DAO generico `TPspEntityDao` per le operazioni per chiave (la classe dichiara la tabella: `@Entity`, `@Table`, `@Column` sono `Mapping` o `<entity>`); un campo privato persistente è una proprietà `public` (conservata, non mostrata); un file `hbm.xml` è `<entity auto="false">` con `<id>` e `<property>`. La `Session` è la sessione delle entità, per richiesta, dietro i metodi del DAO (`Find`, `Query`, `Persist`, `Remove`, `Flush`, `Refresh`, `Evict`): stesso oggetto per la stessa riga, scrittura delle sole colonne cambiate con `Flush` e alla fine di `InTransaction` (mai da sola a fine richiesta), `cascade` e `delete-orphan` sui legami. Non ancora: criteri attraverso i legami, versioni, caricamento pigro, HQL (tappe H3–H5); fino ad allora il resto è SQL scritto, con `MapRow` |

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
