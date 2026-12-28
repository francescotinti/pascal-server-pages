# Controller, intercettori e viste

[English](../en/objects/program.md) · **Italiano**

Fa parte di [`OGGETTI.md`](../OGGETTI.md).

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

## Il dispatcher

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

## Più azioni per controller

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

## Errori e 404 in un punto solo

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
