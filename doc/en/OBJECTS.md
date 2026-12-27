# Pascal objects in pages

**English** · [Italiano](../OGGETTI.md)

The site's classes are written in Pascal, in the Blaise dialect (`../BLAISE.md`, in Italian), inside the server
program, and are made available to pages as ready-made variables: like the beans handed to a JSP with
`setAttribute`. (A page can also declare classes of its own, see `MANUAL.md`, "Classes in the page": this document
is about the ones compiled into the program.) There are two ways:

- **`pspbean`** (recommended): one line per object; the binding between the class and the pages is written by a
  generator. This is the rest of this document.
- **by hand**, inside `pspengine.pas`: needed only for what `pspbean` does not cover. It is at the end.

Complete working example: `examples/negozio/` (program, a unit with two objects, two pages).

## In short

    PspBeans().Add('Carrello', 'TCarrello');                 // a new one for every page
    PspBeans().AddShared('Listino', 'TListino', IlListino);  // a single one for the whole server
    PspRunHttpServer('negozio');

and in every page:

    <% Carrello.Aggiungi('pane', 2); %>
    <p><%= Carrello.Pezzi %> pezzi, <%= Listino.Prezzo('pane') %> <%= Listino.Valuta %></p>

## The class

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

Three things to respect:

1. the class derives from `TPspBean`;
2. the methods and properties meant for pages are in the `published` section;
3. the unit of the class is among those given to the generator (below), and the unit the generator writes is in
   the program's `uses`.

What pages see: **the `published` methods and properties of the class**, including those inherited from another
class of the site, and nothing else (a public method does not exist for pages). A property without `write` is
read-only in pages too.

## The generator

For `published` methods Blaise keeps only name and address, not parameters or properties: the binding is
written by a **generator**, `tools/pspbeans`, which reads the `published` section of the classes and writes a
Pascal unit.

    tools/pspbeans/target/pspbeans --unit=negoziobeans --output=…/generated/negoziobeans.pas carrello.pas

In the repository `build.sh` does this at every build, before compiling, for the three example sites. The
generated files are in the repository (`examples/negozio/src/main/pascal/generated/negoziobeans.pas`): they are
not edited by hand, and if one changes it goes into the commit together with the class that made it change.

## Allowed types

| Where | Types |
|---|---|
| method parameters and results | integers (`Int`…), `Int64`, `Boolean`, `string`, `Float64`, Blaise's dates (`TDate`, `TTime`, `TDateTime`, `TInstant`), objects of a registered class |
| properties | the same, minus objects |

The dates are the records of `DateUtils`, the same ones the pages have (`MANUAL.md`, "Dates and times"): a view writes
`Ordine.Creato.Date.Year`, `Ordine.Creato.ToString()`, `FormatDateTime('dd/mm/yyyy', Nota.Creata)`, and assigns
`Scadenza.Giorno := MakeDate(2026, 12, 19)`. A single field cannot be assigned through the object
(`Scadenza.Giorno.Day := 1` is an error): take the date into a variable, change it and assign it back.
`TDuration` is not among the allowed types.

**An optional date.** A `TDate` property cannot be "empty": a field left blank gives the zero date
(`0000-00-00`), with no error. Towards the database the zero date travels as `NULL`: `ParamDate` and
`ParamDateTime` do it (and `DB.Param` in the pages), with nothing to write in the DAO. On reading, `MapRow` skips
null values and the property stays the zero date: the round trip matches. If a missing date must be an error, ask
first (`TPspForm.Required`, or `Data.Year = 0`); a `not null` column gives one anyway.

- Parameters by value and `const`; `var` and `out` are rejected by the generator, and so are default values.
- No overloads, arrays or generic types as parameters; no indexed properties (use a method:
  `Riga(Numero)`); no `Variant`.
- A type that is not allowed, or two members with the same name: **the error comes from the generator, that is,
  when compiling**, with file, class and member. A variable name already in use (`Request`, `Session`, …) or a
  class that is not registered: the error comes from `PspBeans().Add`, at startup. Not at the first page.
- `PspBeans().Declarations('TCarrello')` returns the declarations that pages will see, one per line:
  useful for checking and for documenting.
- In a class of the site do not use type names that begin with `vt` (`vtInteger`…): Blaise already has them
  as constants.

## Lifetime of the object

| Registration | Object | State |
|---|---|---|
| `PspBeans().Add(nome, classe)` | created with `Create` at every page execution | empty at every page: what has to last goes into the session or the database |
| `PspBeans().AddShared(nome, classe, oggetto)` | a single one for the whole server | shared by **several requests at once**: its methods are protected with a lock (`TPspLock`) |

The class is given **by name**. The object is created at every page, **even if the page does not use it**: the
constructor must be light (no connections or file reads in there; they are done in the first method that
needs them). The constructor is `constructor Create; override;` with no parameters, and it calls
`inherited Create()`. Registrations must be made **before** starting the server: afterwards, `Add` raises
an exception.

## What the object sees of the page that calls it

Inside a method or a property called by a page, `TPspBean` offers (protected methods):

| Method | Equivalent in pages to |
|---|---|
| `GetSession('n')`, `SessionText('n')`, `SetSession('n', PspText(…))` | `Session['n']`: `GetSession` gives an interpreter value (`TPspValue`), `SessionText` the text; `SetSession` opens the session if there is none |
| `GetApplication('n')`, `SetApplication('n', V)` | `Application['n']` |
| `LogInfo('…')`, `LogWarn`, `LogError`, `LogDebug`, `LogTrace`; `LogIsDebug()` | `Log.Info` and the others: a line in the server's logs. The object's logger is called `site.ClassName` (`site.TConfermaController`): in the `--log-config` file it is set per class, or for all with `site`. The line carries the identifier of the request; it also works outside a page (without an identifier) |
| `QueryString('n')`, `Form('n')`, `Cookie('n')`, `ServerVariable('n')` | the methods of `Request` with the same name (the field name is case-sensitive) |
| `Db().Prepare`, `Db().ParamText` (`ParamInteger`, `ParamFloat`, `ParamBoolean`, `ParamNull`), `Db().Execute`, `Db().EOF`, `Db().Next`, `Db().Field…`, transactions | the `DB` object |

- This is how a "per page" object turns out to be already filled in for the current visitor: it reads its state
  back from the session or the database (see `TCarrello` in the example).
- `Db()` is a data session **separate** from the page's, shared by the objects during the same
  execution: the statement the page is iterating over is not touched; the transactions of the page and of
  the objects are distinct; at the end of the page it closes by itself. Values always go as parameters
  (`Db().ParamText`…), never pasted into the SQL. The database names are those of `--db`.
- **Rule of thumb:** writes that must succeed or fail together are all done from the page or
  all from the object. An example of what goes wrong: the page opens a transaction and saves the order, the
  object decrements the stock; if the page rolls back, the stock stays decremented.
- **A shared object (`AddShared`) does not see the page**: `GetSession`, `Form`, `Db` and the others raise
  an exception. Requests are fibers that move from one thread to another: if the object's method waits
  on the network the fiber may resume on another thread, and an object that remembered "the page of
  this thread" would see the session of **another visitor**. Whatever a shared object needs from the
  page is passed to it by the page as an argument. A "per page" object (`Add`), and the ones it
  returns, do see the page.
- Outside a page call they raise an exception.
- `Response` is not accessible: the object returns values, the page does the writing.

## Objects returned by other objects

    PspBeans().AddClass('TRiga');                 // before the class that names it
    PspBeans().Add('Carrello', 'TCarrello');      // function Riga(Numero: Int): TRiga;

    <%! var R: TRiga; %>
    <% R := Carrello.Riga(1); %> <%= R.Quanti %> × <%= R.Articolo %> = <%= R.Importo %>

- `AddClass` registers a class without a variable; in pages the type has the name of the Pascal class. The
  classes of `Add` and `AddShared` can be used this way too.
- A method can return or receive an object of a registered class; a property cannot.
- **Who owns the returned object: nobody.** Blaise counts references: the object lives as long as someone
  holds it.
- `nil` is allowed: the page recognises it with `if R = nil`; calling a method on `nil` is a page
  error, not a crash. Two variables holding the same object are equal (`=`).
- Pages do not create site objects (`TRiga.Create` does not exist) and do not free them.

## Errors

An exception raised by the object becomes a page error, with file, line and column of the call and
the exception's message; the page can catch it with `try … except`. The message reaches the visitor
only in development mode: do not put confidential data in it.

## The program

A server with its own objects is `pspd` with the registrations in front (`examples/negozio/src/main/pascal/negozio.pas`):

    program negozio;

    uses
      pspdmain, carrello, negoziobeans;

    begin
      RegistraNegozio();     // the PspBeans().Add… calls, in carrello.pas
      PspRunHttpServer('negozio');
    end.

`negoziobeans` is the unit written by the generator. Options, configuration file and shutdown are those of
`pspd`. The site is a PasBuild module (`examples/negozio/project.xml`: it depends on the engine and on `basedb`),
listed in the root `project.xml`: `./build.sh` compiles it, and the program is
`examples/negozio/target/negozio`.

### Controllers, interceptors and views

They are described further down ("Controllers: the code before the page"): addresses with parameters,
`Get`/`Post`/`Handle`, form token (403), 405, `OnError`, interceptors, `--views`, `TPspForm`,
`TPspTable`, `TPspDao`, JSON. Things to know when writing them:

| | |
|---|---|
| Registration | `PspBeans().AddController('/nota/{id}', TNotaController)`; `AddInterceptor(TClasse)`, `AddInterceptorFor('/admin', TClasse)` |
| Objects filled in by the controller | the class derives from `TPspBean` and goes through the generator: `CopyTo`, `MapRow` and `PspJsonOf` find the properties from the list the generator writes |
| `TPspForm`, `TPspTable` | `Add('Modulo', 'TPspForm')`: their binding is already in the engine (`pspstdbeans.pas`) |
| Data in a DAO | `Db()` is a function; one method per type: `Db().ParamText`, `ParamInteger`, `ParamFloat`, `ParamBoolean`, `ParamNull` |
| Databases for `TPspDao` | the duplicate key (`EPspDuplicateKey`) is recognised on SQLite, PostgreSQL and MySQL; a whole site has been tested only on SQLite |
| `InTransaction(Base, @Lavoro)` | `TPspDaoWork = procedure of object` |
| JSON | `TPspJsonObject`, `TPspJsonArray` of `pspjson` (`AddText`, `AddInteger`, `AddFloat`, `AddBoolean`, `AddNull`, `AddObject`, `AddArray`), then `Json(Risposta.Text())`; real numbers come out as `12.5` |
| `Bind`, `OneOf`, `LoadFromSession` | `['nome', 'testo']` |
| Dialect | parentheses in calls without arguments, `Int`, `Float64`, no `Free` |

**Porting a unit written for Free Pascal**: `tools/traduci.py SORGENTE DESTINAZIONE` does the repetitive part
(parentheses, `Db()`, `Int`, parameters by type, `try`/`finally` with only `Free` calls); it does not overwrite a file that already exists; at the top of the script there is the list of what is left to do by hand and that
the compiler does not always report (strings from 0, `StrToIntDef`, lists, session). See `../BLAISE.md`, "Migrare
un'unità da Free Pascal".

A variable shared between requests (in the bottega: "the old photos still have to be looked for", in `adminconfig.pas`)
sits behind a `TPspLock` created at startup, not in a variable of the controller.

#### The dispatcher

What finds the controller of an address and runs it is a class of its own, `TPspDispatcher` (unit
`pspdispatch`): Spring's `DispatcherServlet`. Every step is a virtual method:

| Step | Method | By default |
|---|---|---|
| find | `Find(Method, RawPath, Params, Allowed)` | the first registered pattern (`AddController`, `AddAction`) that matches; among the actions of that pattern, the one for the method |
| create | `NewController(Handler, Context)` | a new controller for the request |
| protects | `Guard(Handler, Context, Path)` | the `<protect>` rules of the site file: sends away whoever is not logged in, 403 to whoever lacks the role |
| around | `Applies(Interceptor, Path)` | the interceptors of that address: `Before`, then `After` in reverse |
| invoke | `Invoke(Controller, Context)` | `Controller.Handle()` |
| error | `Failed(Controller, Context, E)` | `Controller.OnError(E)`, then the site's error class |
| missing | `MissingEntry` | no address matches: the site's error class, if there is one |
| not allowed | `NotAllowedEntry` | the address has actions, but not for that method: the same class (`NotAllowed`), with 405 and `Allow` already set |
| failed | `PageFailedEntry` | a page, view or controller failed and nobody handled the error: the same class (`PageFailed`), before `500.psp` |

A site that wants to change one of them derives the class and hands it over before starting the server:

    type
      TMioDispatcher = class(TPspDispatcher)
      protected
        procedure Invoke(Controller: TPspController; Context: TPspBeanContext); override;
      end;

    PspSetDispatcher(TMioDispatcher);
    PspRunHttpServer('sito');

There is one dispatcher for the whole server and it serves several requests at once: nothing belonging to a
request goes into its fields. Without `PspSetDispatcher` the behaviour is the one described in this document.

#### Several actions per controller

With `AddController` a class serves one address and has `Get` and `Post`. With `AddAction` a class has
several **actions**, that is, `published` methods, and each one is bound to an HTTP method and to an
address: it is `@GetMapping` / `@PostMapping` on a method, written in a table instead of above the method.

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

- The class is given **by name**, like the objects of the pages: the binding is written by the generator,
  which therefore must also receive the units of the controllers (`pspbeans … src/main/pascal/models/*.pas src/main/pascal/controllers/*.pas`: this is what `build.sh` does for the bottega).
  A wrong class or action name stops the program at startup; a function in the
  `published` section of a controller, or a parameter of a type that is not allowed, stops the build.
- Methods: `GET` (also valid for `HEAD`), `POST`, `PUT`, `PATCH`, `DELETE`. One pattern can have
  one action per method, not an action and an `AddController` together.
- Among different patterns the first registered one that matches the address wins, as always. If that pattern
  has no action for the method of the request the response is **405** with the `Allow` header
  (`GET, HEAD, POST`): a pattern registered later does not override it.
- A method that is not `GET` or `HEAD` requires the form token, like `Post` (403 without it; `PostNeedsToken`
  to say no). The token is in the `token` field (of the form or of the JSON body) or in the `X-CSRF-Token`
  header.
- **JSON body** (`Content-Type: application/json`, with `POST`, `PUT`, `PATCH`, `DELETE`): the fields of the
  object arrive where those of a form arrive, so in the arguments of the action and in the properties of a
  `TPspRequestData` argument, with the same rules (types, dates, 400 if a value does not have the right
  shape). `null` is a missing field; a list or an object inside fill a property of the same name (below),
  and reach a text argument as compact JSON text; a body that is
  not a valid JSON object gets 400 before the action. `RequestBody` gives the body as it arrived. It is
  Spring's `@RequestBody`.
- **An API address** is declared in the site file: `<action method="POST" path="/api/prodotti"
  class="TApiProdotti" action="Crea" api="true"/>` (also on `<controller>`). It changes three things: the
  form token is not needed (the caller is not a browser with its session, it identifies itself at every
  request); a body that a form on another site could send (`application/x-www-form-urlencoded`,
  `multipart/form-data`, `text/plain`) is refused with **415**; errors are always JSON, including those of
  the interceptors around it. `IsApi` tells the controller.
- **Who calls an API** is decided by the site, in an interceptor: `BearerToken` gives the token of the
  `Authorization: Bearer …` header, `SecretMatches(Given, Expected)` compares it in constant time,
  `Unauthorized('…')` answers 401 with `WWW-Authenticate: Bearer`. The engine gives the mechanism, it does
  not issue tokens: where they come from (a key in the environment, a table) is the site's business.

      function TGuardiaApi.Before(Controller: TPspController): Boolean;
      begin
        Result := SecretMatches(BearerToken(), Chiave);
        if not Result then
          Unauthorized('serve un token');
      end;

      <interceptor path="/api" class="TGuardiaApi"/>

  **Without such an interceptor, an `api="true"` address is open to anyone**: the form token no longer
  protects it.
- **CORS**, for callers in a browser on another site: `<cors path="/api"
  origin="https://app.example.it"/>` in the site file (several origins separated by spaces, or `*`;
  `methods`, `headers`, `max-age` if `GET, POST, PUT, PATCH, DELETE`, `Authorization, Content-Type` and
  600 seconds are not enough). To an allowed origin the server adds `Access-Control-Allow-Origin` and
  answers the browser's `OPTIONS` question itself; to the others it says nothing. Cookies are never
  granted (there is no `Access-Control-Allow-Credentials`).
- **The complete example** is in the bottega: `controllers/apiprodotticontroller.pas` (`/api/prodotti`: paged
  list, single product, create, rewrite, take off sale) and the lines of `context.xml`. Reading is free; to
  write one needs a personal token ("Who is logged in", further down) that a user of the reserved area creates
  from their profile, with the `scrittura` scope and a role that changes the catalogue: a rule says so
  (`<protect path="/api/prodotti" methods="POST, PUT, DELETE" role="amministratore, catalogo"
  scope="scrittura"/>`), not the controller. Every write goes into the reserved area's log, in the user's
  name and with the token's identifier. The caller sends it like this:

      curl -H 'Authorization: Bearer psp_…' -H 'Content-Type: application/json' \
           -d '{"nome":"Lampada","prezzo":1990,"categoriaId":1}' http://127.0.0.1:8091/api/prodotti

- **Objects inside objects, and lists** (as Jackson does): a published property of a `TPspRequestData` class
  can be another `TPspRequestData` class or a `TList<TClasse>` of one of them, and the nested JSON fills
  them, at every level with the usual rules:

      TRigaDati = class(TPspRequestData) … property Prodotto: Int …; property Quanti: Int …; end;
      TOrdineDati = class(TPspRequestData)
      published
        property Cliente: string read FCliente write FCliente;
        property Indirizzo: TIndirizzoDati read FIndirizzo write FIndirizzo;
        property Righe: TList<TRigaDati> read FRighe write FRighe;
      end;

      procedure Ordina(Dati: TOrdineDati);     { "cliente": "Ada", "indirizzo": (…), "righe": [(…), (…)] }

  A wrong value gives 400 with the path of the field ("`Righe[2].Quanti` is not an integer"). What is
  missing or `null` stays as it was (`nil`: the action checks); the list is created at the first element.
  Limits: 8 levels, 1000 elements per list, only lists of objects (not of texts or numbers). The generator
  refuses a nested class that does not derive from `TPspRequestData`. Pages do not see these properties:
  for them the method remains.
- **On the way out**: `PspJsonOf` also writes object properties (`null` if empty) and lists, for every
  `TPspBean` class; `Lista.AddBean(Oggetto)` on a `TPspJsonArray` builds a list, and
  `Json(PspJsonPage(Lista, Pagina, PerPagina, Totale))` gives one page of a list always in the same shape:
  `{"items":[…],"page":2,"pageSize":20,"total":95,"pages":5}`.
- **Answers of an API**: `Created('/api/prodotti/9')` (201 with `Location`), `NoContent` (204),
  `Conflict('…')` (409), `Unprocessable('…')` (422), and `Fail(Status, 'reason')` for any other error.
- **Errors in JSON**: whoever speaks JSON (`Accept: application/json`; or, if `Accept` names neither JSON nor
  HTML, a body sent as JSON) receives errors as a "problem" (RFC 9457, `application/problem+json`):
  `{"status":409,"title":"Conflict","detail":"…"}`. This holds for `Fail` and its relatives, for the wrong
  argument (400), the token (403), the method (405), and for what the server answers without going through
  a controller (404, 405, 500, the 400 of a body that cannot be read; the site's `404.psp` and `500.psp`
  pages do not go to whoever speaks JSON). A browser gets the usual text and pages. `WantsJson` tells the
  controller, and the site's error class, whom it is talking to. It is Spring's `ProblemDetail`.
- The action is called by `Handle`: whoever overrides it for a common check (the role, in `TAdminController`)
  ends with `inherited Handle()`. `ActionName` gives the name of the action in progress.
- Actions are inherited: a derived class has those of its base.
- Interceptors, `OnError`, views and everything else apply as for `Get` and `Post`.

**Bound arguments.** The parameters of an action are filled in by the engine from the request, **by name**: they are
`@PathVariable` and `@RequestParam` without annotations.

    procedure Scheda(Id: Int; Foto: Int);     { GET /admin/prodotti/{id}?foto=2 }

| | |
|---|---|
| Where it is looked for | in the address, if the pattern has that name in braces; otherwise in the form; otherwise after the `?` |
| Field name | the name of the parameter, **case-insensitive** as in Pascal: `PrezzoCent` reads `prezzocent`, `PrezzoCent`, `PREZZOCENT` (the first one present). A field with a hyphen cannot be a Pascal name: it is read with `Form` |
| Types | integers (`Int`, `Int64`…), `Boolean`, `string`, `Float64`, `TDate`, `TTime`, `TDateTime`, or a class that derives from `TPspRequestData` (further down); no `var`, `out`, default values |
| Dates and times | `TDate` from `2026-12-19`; `TTime` from `18:05` or `18:05:00` (what an `<input type="time">` sends); `TDateTime` from `2026-12-19T18:05`, also with seconds or with a space instead of the `T` (`datetime-local`). A date that does not exist (30 February) is a 400 like a badly written integer. Empty or missing is the **zero date** (year 0): recognise it with `Giorno.Year = 0` |
| Missing or empty | `0`, `False`, `''`: an unticked checkbox is `False`. **No error** (in Spring a missing `@RequestParam` is one): a required field is checked in the action or with `TPspForm.Required` |
| Integers | digits, with a minus in front, at most 18 |
| Reals | with a dot or with a comma |
| `Boolean` | `1 true on si sì yes` · `0 false off no` |
| Present but not in the shape of the type | the action **does not run**: `BadRequest(Detail)`, which by default answers 400 with a line of text |

`BadRequest` can be overridden (it is `protected`, `virtual`) to answer with a page of the site: in the bottega
`TBottegaController` treats it as an address that does not exist (404). A check that goes beyond the shape
("between 1 and 10", "an e-mail address") is left to `TPspForm` or to the code of the action.

**A whole object as an argument.** If the type of a parameter is a class of the site that derives from
`TPspRequestData` (and its unit is among those given to the generator), the engine creates one and fills it in: it is
Spring's `@ModelAttribute`.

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
| What gets filled in | every **writable** `published` property of type text, integer, `Boolean`, real, `TDate`, `TTime` or `TDateTime`; the others are not touched |
| From which field | the one with the name of the property, looked for like the other arguments (address, form, query; case does not matter). The name of the parameter (`Dati`) does not matter |
| Missing or empty | the property stays **as the constructor left it** (for a checkbox the starting value must be `False`: an unticked checkbox sends nothing) |
| Not in the shape of the type | as above: `BadRequest`, the action does not run. Integers fit in 32 bits |
| The object | is new at every request and lives as long as the action; it is not one of the site objects (`Bean('…')`) |

**What is exposed, and who checks it.** The request can fill in *every* writable property, including
those the form does not show: someone submitting by hand can add `ruolo=admin` (in Spring this is "mass
assignment"). The defences, strongest first:

1. **When compiling the site**: the generator accepts as an argument only a class that derives from
   `TPspRequestData`. Passing the model that is saved in the database (`TUtente`, which derives from `TPspBean` and has
   `Id`, `Ruolo`, `Impronta`) stops the build with a message that says why. `TPspRequestData` is a
   `TPspBean` with nothing added: deriving from it is the declaration "these fields are decided by whoever submits".
2. **In the class**: only the fields of the form go there; what the request must not decide stays without
   `write` or outside `published`.
3. **In the action** (the programmer's responsibility): the checks on substance. A field that is in the class is in any
   case chosen by whoever submits: "the role is one of the allowed ones", "only an administrator changes roles",
   lengths and required fields are left to `TPspForm` and to the code of the action. The form token is already
   checked by `Handle` before calling the action.

In the bottega: `TProdottoController` (`PerIndirizzo`, `PerNumero`), `TAdminOrdiniController`,
`TAdminCategorieController`, `TAdminProdottiController` (with `TDatiProdotto`), `TAdminUtentiController` (with
`TDatiUtente`) and `TAdminProfiloController`; the other controllers have stayed with `Get` and `Post`. Two things that
can be seen there: the fields a visitor can get wrong (price, stock) are **texts** in the object, because
the error has to be shown next to the field and that is done by `TPspForm` (an `Int` would give an error page at the first
typo); and `/admin/utenti/nuovo` is an address of its own, registered before `/admin/utenti/{id}`.

#### Errors and 404 in a single place

One class for the whole site, Spring's `@ControllerAdvice`:

    type
      TGestoreErrori = class(TPspErrorHandler)
      public
        procedure Missing; override;
        function Failed(Controller: TPspController; E: Exception): Boolean; override;
        procedure NotAllowed(const Allowed: string); override;
        function PageFailed(const Detail: string): Boolean; override;
      end;

    PspBeans().SetErrorHandler(TGestoreErrori);

- `Missing`: at that address there is no file, no controller and no page, **at any
  depth** (`/a/b/c`) and with any method. The status is already 404: what remains is choosing the view. A
  "catch-all" controller at the end of the list (which only caught one-segment addresses) is no longer needed.
- `Failed`: a controller raised an exception that its `OnError` did not handle. `True` = the
  response is the one prepared here; `False` = error 500 as always. First the controller, then this class.
- `NotAllowed`: the address has actions (`AddAction`), but not for the method of the request. The status is already 405 and
  the `Allow` header is already there (`Allowed` is its text, "GET, HEAD"): what remains is the view. By default it writes one line.
- `Forbidden`: a `<protect>` rule of the site file asks for a role that whoever is logged in lacks. The status is
  already 403; `Detail` is the address of the rule: what remains is the view. By default it writes one line.
- `PageFailed`: a page, a view or a controller failed and nobody handled the error (not even
  `Failed`): the server is about to answer 500. The status is already 500; `Detail` is the error, already written to the
  log: it must not be shown to the visitor. `True` = the response is the one prepared here; `False` (the default)
  = `500.psp` or the server's bare page. To show it the server **runs** interceptors and error class
  **a second time**: if they fail there too (the database down, the page header broken) the usual 500 remains.
  With `--dev` it is not called: the detail of the error is shown.
- It has the tools of a controller (`Bean`, `View`, `Status`, `DevMode`…) and the **interceptors run
  around it**: the error page has the same page header as the others, and under a protected address the guard
  goes first.
- One per site. Without it, everything stays as it was: the root's `404.psp` or the server's 404, `OnError` and 500.
- An error of the class itself does not come back to it (`Failed` is not called for its own errors).
- These do not concern it: a malformed argument (the controller's `BadRequest`), the 405 that a controller without
  actions writes by itself in `Handle`, the 405 of a file in the root requested with POST.

In the bottega: `src/main/pascal/controllers/gestoreerrori.pas` (404, 405 and 500 with the site's page, views `404`,
`405`, `500`; 503 for database errors).

Complete example: `examples/scheletro/` (`./build.sh` from the root compiles it: generator on the models, then the
program `examples/scheletro/target/scheletro`); it is tested with `./build.sh livetest -m scheletro` (the live tests in Pascal: `examples/scheletro/README.md`).

## Controllers: the code before the page ("Model 2", MVC)

A controller is a Pascal class bound to an address. It runs **before** the page, in the same
execution: same session, same database (`Db`), same objects. It reads the request, fills in the
objects (the *models*) and chooses the page that shows them (the *view*).

    type
      TProdottoController = class(TPspController)
      protected
        procedure Get; override;                 // GET /prodotto/{id}
      end;

    procedure TProdottoController.Get;
    var
      Scheda: TScheda;
    begin
      Scheda := TScheda(Bean('Scheda'));         // the same object the view will call Scheda
      if not Schede().Trova(QueryString('id'), Scheda) then   // a DAO: queries do not live in the controller
      begin
        NotFound();                              // status 404…
        View('404');                             // …and the view that says so
        Exit;
      end;
      View('prodotto');                          // views/prodotto.psp
    end;

    PspBeans().Add('Scheda', 'TScheda');
    PspBeans().AddController('/prodotto/{id}', TProdottoController);

| In the controller | What it does |
|---|---|
| `Get`, `Post` | to be overridden: the request that arrived with GET (or HEAD) or with POST. The one not overridden answers 405 |
| `PostNeedsToken` | `Post` is called only if the form's `token` field is right, otherwise 403; overridden to return `False`, the check is done by `Post` (with `CsrfValid`) |
| `Handle` | dispatches to `Get` and `Post`; overridden by whoever wants to answer every method in the same way |
| `Bean('Nome')` | the object registered with that name, for this request (exception if the name does not exist) |
| `View('nome')` | the view to show: `nome.psp` in the views folder (`--views`); also `View('ordine/fatto')` |
| `View('/cartella/pagina.psp')` | with the leading slash: a page of the site, from the root |
| `Redirect(URL)`, `RedirectPermanent(URL)` | 302 or 301; the view is not executed |
| `Status(Codice, Testo)`, `NotFound`, `MethodNotAllowed` | the status of the response |
| `ContentType(V)`, `Write(S)` | response written by the controller (JSON, SVG): without `View` the body is this |
| `IsPost`, `CsrfToken`, `CsrfValid` | form submitted; form token (the same as `Session.CsrfToken`) and its check |
| `OnceToken`, `OnceValid` | against double submission: a new token for the form's `once` field (opens the session), and the check, true the first time that field comes back and never again (`Session.OnceToken`, `Session.CheckOnce` in pages) |
| `Flash('nome', V)`, `FlashValue('nome')` | a value for the next request (after a `Redirect`): whoever reads it consumes it. In pages: `Flash('nome')`, `SetFlash('nome', V)` |
| `Json(Testo)` | `application/json` response; the text from `PspJsonOf(Oggetto)` or from a `TPspJsonObject` (`Text()`), unit `pspjson` |
| `OnError(E)` | called if `Get`/`Post` raise an exception: if it returns `True` the response is the one it prepared; written in the base class it applies to the whole site |
| `SendMail(A, Oggetto, Testo)`, `MailEnabled` | like `Server.SendMail` in pages (same limits) |
| `MailHtml(Html)`, `MailReplyTo(A)`, `MailCc(A)`, `MailBcc(A)`, `MailAttach(Nome, Tipo, Contenuto)`, `MailAttachUpload(Nome)` | prepare the next `SendMail` of the controller, like the `Server.Mail…` methods in pages (`MANUAL.md`, "HTML, copies and attachments") |
| `PublicUrl` | the public address of the site (`--public-url`), without a trailing slash; `''` if not given |
| `RandomToken`, `TokenHash(Token)` | a random secret for a single-use link, and the hash with which to keep it in the database |
| `SaveImageCropped(N, Nome, Larghezza, Altezza)`, `ResizeUpload(Origine, Nome, Larghezza, Altezza)`, `ResizeUploadCropped(...)`, `UploadKind(Nome)`, `UploadImageWidth(Nome)`, `UploadImageHeight(Nome)` | cropping to the requested proportion; the same reductions from a file already saved; type and dimensions of a file already saved |
| `FileKind(N)`, `FileImageWidth(N)`, `FileImageHeight(N)`, `SaveImage(N, Nome, Larghezza, Altezza)` | the real type of the file from its first bytes, the dimensions of the image, and saving it reduced as `.jpg` or `.png` (see `MANUAL.md`, "Uploaded photos") |
| `FileCount`, `FileField(N)`, `FileName(N)`, `FileType(N)`, `FileSize(N)`, `SaveFile(N, Nome)` | the uploaded files, as in `Request` (N from 1; `FileName` is already cleaned up) |
| `DevMode` | the server was started with `--dev`: so as not to hide errors from the developer |
| `UploadExists(Nome)`, `DeleteUpload(Nome)`, `SendFile(Nome)` | the files already in the uploads folder: it exists, remove it, send it as the response (no view) |
| `RateLimit(Chiave, Max, Secondi)`, `RateRetryAfter(Chiave)`, `RateClear(Chiave)` | limit on attempts: counts and says whether one is within "Max every Secondi"; how long until it starts again; resets |
| `Header(Nome, Valore)` | a header of the response |
| `RenewSession` | a new session identifier with the same values: to be called at login (like `Session.Regenerate`) |
| `HasView` | a view has been chosen and there is no redirect: useful to interceptors |
| `QueryString`, `Form`, `Cookie`, `ServerVariable`, `GetSession`, `SetSession`, `Db` | as in every object |

Rules:

- **Addresses**: the same patterns as `Server.Route` (`{nome}` = one segment, read with `QueryString`), plus
  `/` for the home page. A real file at that address takes precedence; among the patterns the first one
  registered wins, and controllers come before the `Server.Route` calls of `global.psp`.
- **Views folder** (`--views=CARTELLA`, outside the root): the browser cannot request them in any
  way. The includes of a view stay inside that folder, and the `before.psp` that applies to views
  is the one in the views folder (not the one in the root). The name given to `View` has only letters,
  digits, `_`, `-` and `/`.
- Alternatively the views can be in the root, in a folder that begins with `_` (not servable):
  `View('/_viste/prodotto.psp')`.
- A controller is born and dies with the request: state goes into the objects, the session or the database.
- An exception in the controller is a 500 error that names the class; an error in the view indicates file and
  line of the view.
- Like every method of an object, the controller **is not stopped by the page limits**, which count the
  statements of the script (its queries are: 5 seconds per statement).
- An exception that `OnError` handles is no longer a 500 error: the response is its own.

### Interceptors: code around every controller

    type
      TGuardia = class(TPspInterceptor)
      public
        function Before(Controller: TPspController): Boolean; override;
        procedure After(Controller: TPspController); override;
      end;

    PspBeans().AddInterceptor(TGuardia);

- `Before` runs before the controller, in registration order. If it returns `False` the controller
  does not run and the response is the one prepared there (usually `Redirect('/entra')`).
- `After` runs after the controller and before the view, in reverse order: it fills in what every view
  expects (in the bottega the page header: categories, items in the cart, notice). It also runs after an exception
  handled by `OnError`; with `Controller.HasView` the work is avoided for JSON, images and redirects.
- An interceptor has the same tools as a controller (`Bean`, `Db`, session, `Redirect`…).
- `PspBeans().AddInterceptorFor('/admin', TGuardia)` binds it to a part of the site: it runs for `/admin` and for
  everything underneath (`/admin/ordini/7`), not for `/administrator`. With `AddInterceptor` it applies everywhere.

### Forms: `TPspForm` (unit `pspform`)

    PspBeans().Add('Modulo', 'TPspForm');

    Modulo := TPspForm(Bean('Modulo'));
    Modulo.Bind(['nome', 'email', 'cap']);              // from the submitted fields, trimmed
    Modulo.Required('nome', 'Scrivi il nome.');
    Modulo.Email('email', 'Indirizzo non valido.');
    Modulo.Digits('cap', 5, 'Il CAP ha cinque cifre.');
    if not Modulo.Valid() then begin View('modulo'); Exit; end;
    Modulo.CopyTo(Cliente);                             // published properties with the names of the fields

| Method | What it does |
|---|---|
| `Bind(campi)`, `SetValue`, `LoadFromSession(campi, prefisso)`, `SaveToSession(prefisso)` | the values |
| `Required`, `MaxLength`, `Email`, `Digits(campo, quante)`, `Letters(campo, quante)`, `OneOf(campo, ammessi)`, `Reject` | the checks: the last argument is the message, and without it the text is the engine's for that fault; a field keeps the first error; the ones on format let an empty value through |
| `CheckAs(campo, 'iban')`, `Check(campo, Validatore)` | the field given to a validator of the `validator` library, by name or as an object (below) |
| `SetLabel(campo, 'Indirizzo di posta')` | the label of the field, for the texts and for the list of the errors |
| `Valid`, `CopyTo(Oggetto)` | outcome; values into the properties (texts, integers, booleans, `TDate`, `TTime`, `TDateTime`: a badly written integer is an error of the field; so is a date that is badly written or does not exist, with the message of the third argument, `CopyTo(Oggetto, 'Scrivi un numero.', 'Scrivi una data valida.')`; an empty date field gives the zero date, year 0) |
| in views: `Modulo.Value('nome')`, `Modulo.Error('nome')`, `Modulo.ErrorCount` | to show the form again |
| in views: `Modulo.Caption('nome')`, `Modulo.ErrorCode('nome')`, `Modulo.Clean('nome')`, `Modulo.ErrorField(N)`, `Modulo.ErrorLine(N)` | the label; the code of the refusal (`required`, `email.tld`); the converted value; the errors in order, from 1: the field and the line "Label: text", for a list at the top of the form |

#### Validators in forms

    Modulo.Bind(['posta', 'conto', 'nascita', 'prezzo']);
    Modulo.SetLabel('conto', 'IBAN');
    Modulo.Required('posta');
    Modulo.CheckAs('posta', 'email');                   // «Il dominio non esiste: controlla la parte dopo l'ultimo punto.»
    Modulo.CheckAs('conto', 'iban');
    Modulo.CheckAs('nascita', 'date');                  // the way the site writes dates
    Modulo.Check('prezzo', TDecimalValidator.Create('currency', ItalianNumbers(), 2, '0', '9999.99', '€'));
    if not Modulo.Valid() then begin View('modulo'); Exit; end;
    Conto := Modulo.Clean('conto');                     // «IT60X0542811101000000123456», however it was written

A validator says **why** it refuses, with a stable fault (`format`, `checkdigit`, `tld`, `min`…), and the
engine makes the text from it: first it looks for the text of that validator for that fault
(`iban.checkdigit`), then for the one of the fault alone (`checkdigit`). `ErrorCode` gives that key, which
does not change when the text does: it is what a program needs (an API, a test). The right value comes out
**converted** to a single form (`Clean`): the IBAN without spaces and in capitals, `1.234,50` as `1234.50`,
`25/12/2026` as `2026-12-25`, a telephone as `+390612345678`. `Value` stays what the person wrote, to show
again; `CopyTo` puts the converted value into the object (a date written the Italian way reaches a `TDate`
property).

| Name | What it checks |
|---|---|
| `email`, `url`, `domain`, `ip`, `ipv4`, `ipv6` | e-mail, `http` and `https` addresses, domain names, IP addresses |
| `iban`, `creditcard`, `isbn`, `issn`, `isin`, `ean13`, `ean8`, `upca` | codes with their check digit; `creditcard` accepts **any brand** (12 to 19 digits and the check digit: it finds the typing mistake, it does not say the card is of a brand the site accepts) |
| `integer`, `decimal`, `percent`, `currency` | numbers, written the way the site wants |
| `date`, `time`, `datetime` | dates and times, written the way the site wants |
| `ittaxcode`, `itvat`, `itpostcode` | Italian tax code, VAT number, postcode |
| `euvat` | VAT number of a country of the Union, with its two letters in front |
| `phone`, `itphone` | telephone with the international prefix; the second puts `+39` when it is missing |

They say that a value is **written right**, not that it exists: none opens a connection. The limits of each
are in the README of the library (for example: the VAT number of a country of the Union is checked in its shape
and check digits, not that it is registered).

**The formats of the site** are decided once, in the site file:

    <formats numbers="italian" date="d/M/yyyy" time="H:mm" currency="€ EUR" currency-decimals="2"/>

or from the program, before the server starts (unit `pspvalid`):

    PspSetFormats('italian', 'd/M/yyyy', 'H:mm', 'd/M/yyyy H:mm', '€ EUR', 2);

Numbers: `italian` (`1.234,5`), `english` (`1,234.5`), `plain` (`1234.5`), `easy` (comma or dot for the
decimals, no thousands). Dates and times: a pattern with `d dd M MM yyyy H HH m mm s ss`. Without this call
the formats are `easy` and what the `date`, `time` and `datetime-local` fields of a browser send
(`2026-12-25`, `18:05`, `2026-12-25T18:05`): a site where dates are typed by hand in a text field chooses
the Italian pattern.

**The texts** (Italian) are replaced, one by one, with `PspSetFaultText('iban.checkdigit', '{field}: una
cifra è sbagliata.')` or for the fault alone (`PspSetFaultText('required', 'Manca: {field}.')`); `{field}` is
the label of the field, `{min}` and `{max}` the limits of the validator, `{pattern}` how a date is to be
written (`g/m/aaaa`). Our texts begin with the label of the field, when it has one ("Prezzo: il minimo è 1.";
without a label, "Il minimo è 1."); those of the site put it where they write `{field}`. The list at the
top of the form is made by `ErrorLine`, which does not repeat a label already written. A check of the site is added with `PspAddValidator('plate',
TRegexValidator.Create('plate', '[A-Z]{2}\d{3}[A-Z]{2}', True, RegexStepLimit))` and then used by name. In the
site file a text is replaced with `<message key="required" text="Manca: {field}."/>`.

#### Rules declared once

Writing the checks in the controller is fine for one form; when the same object is filled in several
places, the rules are declared **once**, in one of two places (it is the `AnnotationValidator` of
openutils-spring, without the annotations Pascal does not have).

**In the class**, next to the properties (unit `psprules`):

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
      Into.Range('nascita', 'date', '1900-01-01', '');     // limits in the form of the value
    end;

**In the site file**, which is changed without recompiling:

    <rules class="TCliente">
      <field name="Nome" label="Nome" required="true" max-length="80"/>
      <field name="Posta" label="Indirizzo di posta" required="true" type="email"/>
      <field name="Nascita" type="date" min="1900-01-01" message="Controlla la data di nascita."/>
    </rules>

One line is left in the controller:

    Modulo := TPspForm(Bean('Modulo'));
    if not Modulo.Validate(Cliente) then begin View('cliente'); Exit; end;
    Clienti.Save(Cliente);

`Validate` takes from the request **the fields the rules name** (trimmed), runs the checks in the order
they are written and, if they pass, puts the values into the object like `CopyTo`. A field the rules do
not name is not read: whoever sends the request does not decide a property the form does not foresee
(`Into.Accept('note')`, or `<field name="Note"/>`, for a field without checks). When the two places
disagree **the site file wins, field by field**: the fields it names follow it (label and checks, all of
them), the others stay as the class declares them.

| In Pascal | In the site file (`<field name="…"`) | |
|---|---|---|
| `SetLabel(campo, testo)` | `label="…"` | the label |
| `Required(campo)` | `required="true"`, `required-message="…"` | required |
| `MaxLength(campo, 80)` | `max-length="80"` | maximum length |
| `Digits(campo, 5)`, `Letters(campo, 2)` | `digits="5"`, `letters="2"` | digits only, letters only, how many |
| `OneOf(campo, 'S\|M\|L')` | `one-of="S\|M\|L"` | one of the values |
| `CheckAs(campo, 'iban')`, `Check(campo, Validatore)` | `type="iban"` | a validator, by name |
| `Range(campo, 'integer', '18', '130')` | `type="integer" min="18" max="130"` | between two limits: `integer`, `decimal`, `percent`, `currency`, `date`, `time`, `datetime` |
| `Pattern(campo, '[A-Z]{2}\d{3}')` | `pattern="[A-Z]{2}\d{3}"` | a regular expression (the whole value) |
| `Accept(campo)` | `<field name="…"/>` | a field without checks |
| last argument | `message="…"` | the text instead of the engine's |

A form that does not fill an object has rules with a name of their own, in the site file only:
`<rules name="contact">…</rules>` and `Modulo.ValidateAs('contact')`. At startup the file is checked: a
class that does not exist, a field that is not a writable property, an unknown type, a badly written limit
stop the program saying which. `<formats>` holds for the whole file wherever it is written; changing
`date` or `time` without saying `datetime` gives "date, space, time".

#### The field block in views

Label, input, value to show again and error are always the same four pieces: the form writes them (they
are `ou:input`, `ou:select` and `ou:errorbox` of openutils, as methods instead of tags).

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

After a wrong submission `Modulo.Input('posta')` writes:

    <div class="field field-required field-error">
      <label for="posta">Indirizzo di posta</label>
      <input type="email" id="posta" name="posta" value="ada@gmail.cmo" maxlength="120"
             required aria-invalid="true" aria-describedby="posta-error">
      <p class="field-message" id="posta-error">Il dominio non esiste: controlla la parte dopo l'ultimo punto.</p>
    </div>

(on one line). Everything that comes from outside is already made harmless: the result is written as it
is, with `<%= … %>`, **without** `Html()` around it.

| In the view | What it writes |
|---|---|
| `Input(campo)` | the input; its type comes from the check of the field: `email`, `url`, `tel`; `date`, `time`, `datetime-local` only if the site writes dates and times the way the browser sends them, otherwise text; for numbers a text input with the right keyboard (`inputmode`) |
| `InputAs(campo, 'password')` | the input of the given type; a password is not sent back |
| `TextArea(campo, righe)` | the text on several lines |
| `Select(campo)` | the choice list: the entries given by the controller with `Modulo.AddOption(campo, valore, testo)`, or the values allowed by the rule (`OneOf`, `one-of`); an empty entry on top, if nobody gave one |
| `Checkbox(campo)` | the tick box, with the label after it |
| `Hidden(campo)` | the hidden field with its value |
| `ErrorBox` | the list of the errors ("Label: text", each a link to its field); nothing when there are none |

`required` and `maxlength` come **from the rules**, however they were declared (class, site file,
controller): a rule changed in the site file changes the input too. For a form not yet submitted the
controller makes them known without checking anything:

    procedure TClienteController.Get;
    begin
      TPspForm(Bean('Modulo')).Prepare(Cliente);          // or PrepareAs('contact')
      View('cliente');
    end;

The CSS classes are `field`, `field-required`, `field-error`, `field-check`, `field-message`,
`form-errors`: the look belongs to the style sheet of the site. With `required` the browser stops the
submission of an empty field before it reaches the server: the checks of the server stay, because a request
can be sent without a browser too.

Where to look at a whole example: in the bottega the checkout takes the rules from the site file
(`<rules name="checkout">` in `context.xml`, `checkoutcontroller.pas`, `views/checkout.psp`; the postcode
according to the country stays in the controller, because it looks at two fields), the form of a product
from the class (`TDatiProdotto.Rules` in `adminprodotticontroller.pas`, `views/admin/prodotto.psp`), that of
a user from the checks called in the controller; in the scheletro the notes (`<rules name="note">`).

### Tables: `TPspTable` (unit `psptable`)

Modelled on DisplayTag: the controller declares columns and rows, the view writes `<%= Tabella.Render %>`
and gets a `<table>` with headings that sort and links to the pages.

    PspBeans().Add('Tabella', 'TPspTable');

    Tabella.Setup('/listino', 15);                      // address and rows per page
    Tabella.AddColumn('nome', 'Prodotto', True);        // name, title, sortable
    Tabella.AddColumn('prezzo', 'Prezzo', True, 'numero');   // with a CSS class
    Tabella.ReadRequest('nome');                        // ?o=colonna&d=giu&p=3
    // without the request (an API, a job): Tabella.Choose('nome', False, 3);
    Tabella.Total := Prodotti().Quanti();
    Prodotti().Listino(Tabella.SortColumn, Tabella.Descending, Tabella.Offset, Tabella.PageSize, Elenco);
    Riga := Tabella.AddRow();
    Tabella.SetCell(Riga, 'nome', Prodotto.Nome);       // text: comes out escaped
    Tabella.SetCellHtml(Riga, 'prezzo', '<b>3,00 €</b>');

- `SortColumn` is always one of the names declared sortable (otherwise the default one): the DAO
  translates it into a piece of SQL written by the DAO itself, and no visitor text ever reaches the SQL.
- In views also `Tabella.Pager`, `Tabella.Cell(riga, 'colonna')`, `RowCount`, `Total`, `Page`, `Pages`,
  `Caption`, `CssClass`, `EmptyText`. Example: `/listino` in the bottega.

### DAO: `TPspDao` (unit `pspdao`)

    TProdottoDao = class(TPspDao) … end;        Dao := TProdottoDao.Create(Db());

| In the DAO | What it does |
|---|---|
| `MapRow(Oggetto)` | the current row into the published properties that have the names of the columns (`peso_g` → `PesoG`); columns without a property and NULL values are skipped. A `TDate`, `TTime`, `TDateTime` or `TInstant` property takes the column with `FieldDate`, `FieldTime`, `FieldDateTime`, `FieldInstant` (a date column or an ISO text; a text that is not a date is an error). For different names an `as` in the query is enough. The class of the object must be among those given to the generator |
| `InTransaction(Base, @Metodo)` | opens the transaction, runs the method (without parameters: what it needs is in the fields of the DAO), commits; on an exception it rolls back and re-raises it. Called inside another one (of the same DAO, of another, or after a `DB.BeginTransaction` of the page) it **joins the open one**, like Spring's `REQUIRED`: committing and rolling back belong to the outer one. If the inner work fails, the transaction can no longer be committed even when the outer work swallows the exception: `EPspDataError` comes out and nothing is left |
| `Guarded(@Metodo)` | runs without a transaction, with the same translation of errors |
| `EPspDataError`, `EPspDuplicateKey` | database errors come out of `InTransaction` and `Guarded` in this form, whatever the engine; the second one for a violated uniqueness constraint |

### The generic DAO: `TPspEntityDao` (units `psporm`, `pspmapping`)

For the usual operations on a table no SQL is written: a class says which table it lives in, and its DAO
inherits find, list, save, update, delete. It is the base DAO that in Spring is built on top of Hibernate
(one DAO per entity); here the mapping is done by the engine.

    TCategoria = class(TPspBean)
    public
      procedure Mapping(Into: TPspMapping); override;
    published
      property Id: Int …; property Nome: string …; property PrezzoCent: Int …;
    end;

    procedure TCategoria.Mapping(Into: TPspMapping);
    begin
      Into.Table('categorie');
      Into.Database('bottega');          // the name of the database, one of those of --db
    end;

    TCategoriaDao = class(TPspEntityDao)
    protected
      function NewEntity: TPspBean; override;      // Result := TCategoria.Create();
    end;

The naming rule is the one of `MapRow` in reverse: every writable property (published, or `public`: further down) is a column,
`PrezzoCent` is `prezzo_cent`; the key is `Id`. A read-only property is computed and has no column.

| In the `Mapping` method | In the site file | What it says |
|---|---|---|
| `Table('categorie')` | `<entity class="TCategoria" table="categorie">` | the table; without it the class is not an entity |
| `Database('bottega')` | `db="bottega"` | the database |
| `Key('Codice')` | `key="Codice"` | the property that is the key, an integer; without it, `Id` |
| `Column('Nome', 'titolo')` | `<column property="Nome" name="titolo"/>` | a column whose name is not the one of the rule |
| `EmptyIsNull('Sconto')` | `<column property="Sconto" empty-null="true"/>` | zero, empty text and false are written as NULL |
| `Skip('Nota')` | `<skip property="Nota"/>` | a property that is not in the table |

The two declarations add up like the rules of the forms: first the class, then the site file, which wins
where it says something else (a table is changed without recompiling).

| In the DAO | What it does |
|---|---|
| `Get(Key, Object)` | fills the object with the row; false, and the object stays as it is, if there is none |
| `Load(Key, Object)` | like `Get`, but the row must exist: otherwise `EPspNotFound` |
| `Exists(Key)`, `Count()` | whether it exists; how many there are |
| `FindAll(List)` | all of them, in key order, added to a `TList<TPspBean>` |
| `Save(Object)` | a new row; with the key at zero the database chooses it and the object receives it; returns the key |
| `Update(Object)` | writes all the columns of the row with that key; false if the row does not exist |
| `SaveOrUpdate(Object)` | `Save` if the key is zero or the row is missing, otherwise `Update` |
| `Delete(Key)` | false if the row was not there |

Worth knowing:

- **NULL.** A Pascal property is never "null": a NULL column is read as zero or empty text, and `Update`
  would write it back that way. Where NULL matters (an offer price that is not there) declare
  `EmptyIsNull`. Dates do not need it: a date never assigned always goes as NULL.
- **No magic in the methods of this table.** Two `Get` give two detached objects; what changes in an
  object reaches the database only with `Update`; nothing loads by itself. Who wants the same object
  for the same row uses the session ("The session", further down). The errors are those of `TPspDao` (`EPspDuplicateKey` for a unique
  value already taken), and `InTransaction` works as for every DAO.
- **Names are not values.** Table and columns enter the text of the SQL, so only simple names are accepted
  (letters, digits, underscores); values are always parameters.
- **At startup** the server tries every class with a table against the real database, after the
  migrations (in Hibernate: `hbm2ddl.auto=validate`): a missing table, column or table in the middle of a
  many-to-many stops the startup, instead of an error for the first visitor. What is missing is said all
  together, one line each: «TProdotto: nella tabella prodotti della base «bottega» manca la colonna
  giacenza». It looks at names, not at types; what the database has in addition is not its business.
  (`--no-migrate` and `--migrate-status` skip the check.)
- A generic DAO may also have methods of its own with hand-written SQL: it is still a `TPspDao`.
- Not there yet (`doc/ROADMAP.md`, stages H2–H6): a session that remembers the objects, lazy loading, a
  query language, the schema generated from the classes; last, composite keys and inheritance.

#### The session: the same row is the same object

Beside the usual methods, which give detached objects, the DAO has others that give objects **followed by
the entity session**: it is Hibernate's `Session`. Within a request the same row is the same object,
whichever DAO is asked.

    Utente := TUtente(Utenti.Require(Id));
    Stesso := TUtente(Utenti.Find(Id));          // Stesso = Utente: the row is not read again

| Hibernate | In the DAO | What it does |
|---|---|---|
| `session.get` | `Find(Key)` | the followed object of that row; `nil` if the row is not there |
| `session.load` | `Require(Key)` | like `Find`, but the row must be there: `EPspNotFound` |
| `criteria.list()` | `Query(Example, List)`, `QuerySome(Example, Skip, HowMany, List)`, `QueryFirst(Example)` | like `FindFiltered`, `FindSome`, `FindFirst`, but with followed objects; `QueryFirst` gives `nil` if there is none |
| `session.refresh` | `Refresh(Object)` | reads a followed object again from the database; false if the row is gone (and the object is no longer followed) |
| `session.evict` | `Evict(Object)` | the session no longer follows it |
| `session.contains` | `Contains(Object)` | whether it is the object the session follows for its row |
| `session.clear` | `Clear()` | the session forgets everything, of every class |
| `session.flush` | `Flush()` | writes what changed in the followed objects, of every class: one `update` per object, with the changed columns only; tells how many rows it wrote or removed |
| `session.persist` | `Persist(Object)` | a new row, at once (like `Save`: the object receives the key); from there the object is followed |
| `session.remove` | `Remove(Object)` | a followed object to remove: the row goes at the next `Flush`; from now `Find` no longer gives it |

To know:

- **How long it lives.** The session is attached to the data session of the request (or of one run of a
  background job): it is born at first use, all the DAOs of that request share it, and it ends with it.
  It never passes to another request: a `singleton` service does not keep followed objects.
- **A query does not read again what the session already follows**: a row already followed comes back
  with its object as it is now, even if it changed in the database. To read it again: `Refresh`.
- **`Find` can give `nil`**, and in Blaise using a `nil` crashes the program: check it, or call
  `Require`.
- **The linked ones.** `LoadReference` and `LoadChildren` on a followed object give it the objects the
  session follows: ten products of the same category receive the same `TCategoria` object, the one
  `Categorie.Find` would give. On detached objects each still gets its own copy.
- **Hand-written SQL does not go through the session**: after a written statement that changes a
  followed row, `Refresh` or `Evict`.
- The two ways live together: `Get`, `Load`, `FindFiltered`, `Save`, `Update` do not touch the session.

**Writing what changes.** Of every followed object the session remembers how it was when it read it. You
change the object, and the session does the writing:

    Utente := TUtente(Utenti.Require(Id));
    Utente.Ruolo := 'gestore';
    Utenti.Flush();                 // update utenti set ruolo = :… where id = :…

- **When it writes.** At two moments only: when `Flush()` is called, and at the end of
  `InTransaction`, right before the commit (if the work raises an exception nothing is written).
  **Never by itself at the end of a request**: a controller that copies a form into a followed object
  and then rejects it has written nothing. Who forgets `Flush` loses the change: with `--dev` the
  server says so in the logs (logger `psp.orm`, with class, key and properties).
- **Only the changed columns.** If the role changes the role is written: a column someone else changed
  meanwhile stays as it is. A value put back as it was is not a change. Nothing changed, no statement.
- **Inside `InTransaction` a query first writes what is missing** (`Query`, `QuerySome`,
  `QueryFirst`): so it finds what just changed, as in Hibernate. Outside a transaction it does not:
  there only `Flush` writes.
- **If the transaction is rolled back** the session forgets all its objects: what they say is no longer
  what the database has. Read them again.
- **Outside a transaction** `Flush` writes one object at a time: if the third fails the first two are
  written. For all or nothing: `InTransaction`.
- **The order**: first the changed rows, in the order the objects were followed, then the rows to
  remove, from the last followed to the first. `Persist` writes at once.
- **A row gone** while the object was changing: `Flush` raises `EPspNotFound`. The key of a followed
  object is not changed (`EPspMapping`).
- **Two requests on the same row**: the last to write wins, column by column, unless the class
  declares a version (below).

**The version: optimistic locking.** A class can declare an integer property that counts the writes
of the row: it is Hibernate's `@Version`.

    Into.Version('Versione');            { in the Mapping method; in the site file: <version name="Versione"/> }

Every write of the row (`Update`, `Flush`, `Remove`) asks the database that the row still has the
version that was read (`… where id = :k and versione = :read`) and moves it to the next. If someone
else wrote in the meantime, no row changes and the write raises `EPspStale`: nothing was written.

- **A detached object** (`Get`, `Load`, then `Update`) carries its version: the one in the object
  counts. It is the way of the web form: the version read goes into a hidden field, comes back with
  the submission, and is put back into the object before `Update`; whoever saves a form opened
  before the last change is refused. In the bottega: the form of a category
  (`TCategoriaDao.Aggiorna`, `admincategoriecontroller`).
- **A followed object** (`Find`, `Require`, `Query`, then `Flush`) has the version the session
  read: a number written by hand into the property is ignored and overwritten at the next write, as
  in Hibernate.
- `Remove` asks for the version; a row already gone is not an error. `Delete(key)`, which has no
  object, does not ask.
- A row that is not there is still `False` for `Update` and `EPspNotFound` for `Flush`: `EPspStale`
  means it is there, with another version.
- A new row starts with the version the object has (zero); the column is an integer, never NULL.

**Many to many.** A list of objects of another class, when who goes with whom is in the rows of a table
in the middle that has no class: it is Hibernate's `many-to-many`.

    Into.ManyToMany('Etichette', 'prodotti_etichette', 'prodotto_id', 'etichetta_id', 'Nome');

    <many-to-many property="Etichette" through="prodotti_etichette" own="prodotto_id" other="etichetta_id" order="Nome"/>

`through` is the table in the middle, `own` its column with the key of this class, `other` the one with
the key of the other, `order` (if needed) the property of the other class that orders the list.

- **Reading**: `LoadChildren(Object, 'Etichette')`, or `LoadChildrenOf` for a list of objects in one
  read. With followed objects the same tag is the same object in every list.
- **Writing**: for a followed object whose list the session knows (loaded with `LoadChildren`, or of
  an object just created with `Persist`), `Flush` and the end of `InTransaction` add a row to the
  table in the middle for each item that entered the list and remove one for each item that left.
  A list never loaded is not touched.
- **The items are never written** (there is no cascade here, and declaring one is an error): an item
  that has no row yet must be saved first (`Persist`), otherwise `Flush` refuses it.
- Removing the object (`Remove`) removes its rows in the middle, not the items; removing an item does
  not remove the rows that name it.
- Criteria, order and `Fetch` do not go through a list.

In the bottega: the tags of a product (`TSchedaTecnica.Etichette`, `TSchedaTecnicaDao.ScriviEtichette`:
the DAO changes the list and nothing else).

**Loading a link when it is needed: `Need`.** Hibernate loads a lazy link the moment the program
touches it, with a fake object in place of the real one (the proxy). Blaise has no proxies: the
program says it.

    Prodotti.Query(nil, Elenco);                  { followed objects, no link loaded }
    for Indice := 0 to Elenco.Count - 1 do
    begin
      Prodotti.Need(Elenco[Indice], 'Categoria'); { one read at the first turn, none after }
      …
    end;

- The link is loaded only if it is not there yet: `Need` returns for how many objects it loaded,
  0 if there was nothing to do.
- The objects that came from the same search (`Query`, `QuerySome`) are loaded together, with one
  read: asked inside a loop it does not cost a read per object (Hibernate's `@BatchSize`, without
  the number).
- The session remembers what `Need` loaded: a link found empty is not read again in the same
  request. A list loaded with `LoadChildren`, or filled by the program, counts as present.
- It works for a linked object, a list of children and a many-to-many list; only for followed
  objects (for the others there are `LoadReference` and `LoadChildren`).

In the bottega: `TSchedaTecnicaDao` loads the features and the tags of a product this way.

**Cascade: writing the linked ones too.** A link declared with `cascade` says that what the session
writes of an object it also writes of its linked ones. It is Hibernate's `cascade`.

| In the class (`Mapping`) | In the site file | What it does |
|---|---|---|
| `Into.Cascade('Righe', 'save')` | `<children … cascade="save"/>` | the items of the list receive the key of the object; new ones are born, changed ones are written |
| `Into.Cascade('Righe', 'all')` | `<children … cascade="all"/>` | in addition: when the object is removed (`Remove`) the rows of the list go, all of them, even never loaded |
| `Into.DeleteOrphans('Righe')` | `<children … cascade="…" orphans="delete"/>` | an item taken out of the list is a row to remove |
| `Into.Cascade('Categoria', 'save')` | `<reference … cascade="save"/>` | the linked object that has no row yet is born, and its key goes into the link (`CategoriaId`) |

    Ordine := TOrdine.Create();
    Ordine.Righe := TList<TRiga>.Create();
    Ordine.Righe.Add(Riga);                 // the session sets Riga.OrdineId
    Ordini.Persist(Ordine);                 // the order is born, and so are the rows

    Ordine := TOrdine(Ordini.Require(Id));
    Ordini.LoadChildren(Ordine, 'Righe');
    Ordine.Righe.Delete(0);                 // with orphans="delete": the row goes
    Ordine.Righe[0].Quanti := 3;
    Ordini.Flush();

- **A list must be loaded before changing it** (`LoadChildren`): the session writes a list only if it
  knows what is in the database, that is if it loaded it or if the object was born with `Persist`. A
  list empty because never loaded is not an emptied list: nothing goes.
- **A detached object put in a list** (read with `Get`, or come from a form with its key) is rewritten
  whole and from there is followed. With a zero key it is a new row.
- **`Reference`**: the linked object gives its key to the link at every `Flush` (changing
  `Prodotto.Categoria` changes `CategoriaId`); if it is `nil` the link stays as it is. For a
  `Reference` the cascade is only `save`: removing a row does not remove the one it points to.
- Without `cascade` nothing changes: the linked ones are written each with its own DAO.

**Links the pages do not see.** An object or a list of site objects in the `public` section (instead of
`published`) is declared as a link in the same way: who stores the object sees it, not the pages,
`PspJsonOf`, the forms, the JSON of requests. It holds between plain objects (not for the properties
through which the site file injects DAOs and services).

#### Stored but not shown: the `public` properties

A `published` property is a column **and** is seen by pages, JSON and forms. A property of the `public`
section with `read` and `write` is a column and nothing else: only who stores the object reads and
writes it (the generic DAO, `MapRow`). It is the place for the hash of a password, a version number, a
housekeeping date. In Hibernate it is a persistent private field with `@JsonIgnore`; here the section
the property is declared in makes the split.

    TConto = class(TPspBean)
    public
      procedure Mapping(Into: TPspMapping); override;
      property Impronta: string read FImpronta write FImpronta;   // stored, never shown
    published
      property Id: Int read FId write FId;                        // stored and shown
      property Titolare: string read FTitolare write FTitolare;
    end;

For the table the two kinds are the same: same naming rule, same declarations, and they count in the
example, in the criteria (`WhereText('Impronta', …)`) and in the order. They are not seen by pages,
`PspJsonOf`, `TPspForm.CopyTo`, the JSON body of a request, the arguments of the actions. Types: those
of the columns (integers, `Boolean`, `string`, `Float64`, the dates); a `public` property that is
read-only, indexed, or of another type is not stored and gives no error. A `property` is needed: a
`private` field alone is not stored (Blaise has no reflection: the access is written by the generator,
which reads the declarations).

**Only what is listed.** By default every writable property is a column (the JPA rule). With
`Into.OnlyListed()`, or `auto="false"` in the site file, the rule of Hibernate's `hbm.xml` files
holds: only the key and the listed properties are columns, and a property added tomorrow to the class
does not become a column by itself. In the site file the list is written with Hibernate's names:

    <entity class="TConto" table="conti" db="bottega" auto="false">
      <id name="Id" column="id"/>
      <property name="Titolare"/>
      <property name="Impronta" column="hash"/>
      <property name="Scadenza" empty-null="true"/>
    </entity>

| In the `Mapping` method | In the site file | What it says |
|---|---|---|
| `OnlyListed()` | `auto="false"` | only the key and the listed properties are columns |
| `Key('Id')` and `Column('Id', 'id')` | `<id name="Id" [column="id"]/>` | the key and its column |
| `Version('Versione')` | `<version name="Versione" [column="versione"]/>` | the property that counts the writes of the row (optimistic locking) |
| `ReadOnly()` | `mutable="false"` on `<entity>` | the class is only read: `Save`, `Update`, `Delete`, `Persist`, `Remove` are refused (`EPspMapping`) and the session does not write what changes in one of its objects. For a class that shows a part of a table (in the bottega `TProdottoInVendita`, the products as the shop sees them) or a view |
| `BooleanAs('Attivo', 'S', 'N')` | `<property name="Attivo" true="S" false="N"/>` | a Boolean stored as two texts: written, read, searched (`WhereBoolean`, the sample object) and counted as a Boolean; a text that is neither reads as false |
| `Column('Titolare')`, `Column('Impronta', 'hash')` | `<property name="Impronta" [column="hash"] [empty-null="true"]/>` | lists a property; without `column` the column has the name of the rule |

`<property>` and `<column>` say the same thing (what is called `name` changes): the first is for who
comes from Hibernate.

#### Computed properties: `Formula`

A property the database computes at every read, with no column of its own: Hibernate's `@Formula`
(`<formula>` in hbm files). It serves what today forces hand-written SQL: a price that depends on the
day, a total, a discount.

    Into.Formula('PrezzoAttuale', 'case when :oggi between {alias}.offerta_dal and {alias}.offerta_al '
      + 'then {alias}.prezzo_offerta else {alias}.prezzo end');

    <entity class="TProdotto" …>
      <formula property="PrezzoAttuale">case when :oggi between {alias}.offerta_dal and {alias}.offerta_al
        then {alias}.prezzo_offerta else {alias}.prezzo end</formula>
    </entity>

    Prodotti.FormulaDate('oggi', Oggi());        { once, for the whole request }
    Prodotti.CreateQuery('from TProdotto p where p.PrezzoAttuale < 1000 order by p.PrezzoAttuale').List(Trovati);

- **It is read with every row**, however the row is reached (`Load`, `Find`, a search, a query, a linked
  object or list), and it is used wherever a property is: criteria, orders, `SumOf`, the query language.
- **It is never written**: a value put in the object is ignored by `Save`, `Update` and the session;
  for the schema (`--schema`, the comparison at startup) it is not a column.
- **The text is SQL**, for the database of the site. The columns of the class's table are written
  `{alias}.column`: the ORM puts the right name in front, also when the class is reached through a
  `join`. An apostrophe in the text is refused by the engine as in any statement: a fixed text goes in a parameter.
- **The parameters** (`:oggi`) take the value given with `FormulaInteger`, `FormulaText`, `FormulaDate`
  on any DAO or on the session: it holds for every DAO of the same request. A read that meets a formula
  whose parameter has no value is an error that names the parameter.
- The key, the version and the column of a link cannot be formulas.

#### A fixed filter on the class: `Where`

A condition every read of the class carries: Hibernate's `@Where` (`where="…"` on `<class>` in hbm
files).

    Into.Where('InVendita = true');

    <entity class="TProdotto" …>
      <where>InVendita = true and PrezzoAttuale &gt;= :minimo</where>
    </entity>

- **The rows it leaves out do not exist for the class**, however they are reached: by key (`Load`,
  `Find`, `Exists`: "not found"), in searches, counts and queries, as a linked object (it reads as
  none), as an item of a list, in `size()` and `is empty`.
- **It does not touch what is written**: a row the class will not find can be saved and updated.
- **Two classes on the same table**, one with the filter and one without, see the part and the whole:
  the shop and the administration.
- **It is written in the query language**, on the properties of the class alone (computed ones too;
  not through links), and **it is checked at startup**: a name that does not exist stops the server
  with the text and the column. A value is a whole number, `true` or `false`; anything else is a
  parameter (`:minimo`), given once per request like those of the formulas (`FormulaInteger('minimo', …)`).

#### Query by example: `TPspExample`

Fill an object of the class with what you are looking for and hand it to the DAO: it is the `findFiltered`
of the base DAO of Spring with Hibernate. The properties of the example that have a value become
conditions, all to be met.

    Cercato := TProdotto.Create();
    Cercato.Nome := QueryString('q');                 // '' = does not count
    Cercato.CategoriaId := Categoria;                 // 0 = does not count
    Esempio := TPspExample.Create(Cercato).Contains().IgnoreCase().OrderBy('Nome');
    Prodotti.FindForTable(Esempio, Tabella, Trovati);   // the page the table is showing

**Zero, empty text, false and a date never assigned mean "this property does not count"**: Pascal has no
"null" to say it. To look for exactly zero or false add a criterion. Times (`TTime`) and instants never act
as an example. If the example has the key, only the key counts.

| On the example | What it does |
|---|---|
| `Contains()`, `StartsWith()` | the texts of the example are looked for inside the column, or at its start, instead of equal. The signs `%` and `_` are letters like the others |
| `IgnoreCase()` | texts are compared ignoring case. Without it the database decides: MySQL ignores case by itself, SQLite and PostgreSQL do not. In SQLite `lower` only knows unaccented letters |
| `Exclude('Prezzo')` | a property of the example that must not act as a condition |
| `WhereInteger`, `WhereText`, `WhereFloat`, `WhereDate`, `WhereDateTime` `(Property, Compare, Value)` | one more criterion; the comparison is `pcEqual`, `pcNotEqual`, `pcLess`, `pcLessOrEqual`, `pcGreater`, `pcGreaterOrEqual`, and for texts `pcContains`, `pcStartsWith` |
| `WhereBoolean(Property, Value)`, `WhereNull(Property)`, `WhereNotNull(Property)` | yes or no; NULL column or not |
| `OrderBy('Nome')`, `OrderByDescending('Prezzo')` | the order; more calls, more sort keys. The key of the table always goes last, so that pages do not swap rows |
| `'Categoria.Nome'` in place of a property | in a criterion (`WhereText('Categoria.Nome', pcEqual, 'Tè')`) or in the order (`OrderBy('Categoria.Nome')`): the property of a linked object (`Reference`). The linked table is joined with a `left join`: a row with no linked object stays in the list, and `WhereNull('Categoria.Nome')` finds it. One link only (`A.B.C` is refused), and not through a list |
| `Fetch('Categoria')` | each row found comes with its linked object (`Reference`), read in the same statement: Hibernate's "join fetch", in place of `LoadReferences` after the search. Measured on 2026-12-26 with the database on the same machine: on the first pages of a list it is 15 to 30% quicker than the two reads; on far pages (a large `offset`) it is slower, because the join is done for the skipped rows too; on a whole list the two ways are about the same. A row with no linked object keeps the property empty. With `FindFiltered` each row has an object of its own; with `Query` (the session) the rows of the same linked object receive the same object. A list (`Children`) is not read this way: `LoadChildrenOf` |
| `AnyOf(TPspExample.Create(nil).WhereText(…).WhereText(…))` | "or": one of the criteria of the group is enough; the whole group is one more condition, in "and" with the others (`(a or b) and c`). More groups, more conditions. The group carries criteria only (through a link too) and its own `IgnoreCase`; an empty one adds nothing. Hibernate's `disjunction` |

`TPspExample.Create(nil)` is an example without an object: only the criteria count. The methods return the
example, to write them in a row.

| In the DAO | What it does |
|---|---|
| `FindFiltered(Example, List)` | the rows that resemble the example, in its order (`nil`: all) |
| `FindSome(Example, ToSkip, HowMany, List)` | the same, in pieces |
| `FindFirst(Example, Object)` | the first one into the object; false, and the object stays as it is, if there is none |
| `CountFiltered(Example)` | how many there are |
| `CountBy(Example, 'Categoria.Nome', Counts)` | how many rows for each value of a property (through a link too), without reading them: `Counts` is a `TList<TPspCount>`, each entry with `Text()` (the value as text), `Count` and `IsNull` (the rows with no value: they come first). It is a `group by` |
| `SumOf(Example, 'PrezzoCent')`, `SumFloatOf(Example, 'Peso')` | the sum of an integer property, or of any number; zero when there is no row |
| `FindForTable(Example, Table, List)` | a page for a `TPspTable` that has already read the request (`ReadRequest`): writes `Total` into the table, orders by the column chosen by the viewer (the name of the table column is that of a property: `AddColumn('nome', …)`) and then as the example says, takes the rows of the page |
| `DefaultOrder(Into)` (to override) | the order of a search that does not ask for one: `Into.OrderBy('Nome')`; without it, the key |
| `SortProperty(Column)` (to override) | for `FindForTable`: the property that orders the rows when the viewer picks that column of the table. Without it, the name of the column is that of the property; override it when the column shows something else, for instance a linked object: `'categoria'` becomes `'CategoriaLegata.Nome'` (in the bottega: `TProdottoDao`) |

A property name the class does not have, or a criterion with a value of another type, is a mistake of the
writer (`EPspMapping`) reported at the first search. Property names never enter the SQL: they become the
name of the declared column, or they are refused.

#### Associations: a linked object, a list of linked objects

A published property that is another object of the site, or a `TList` of them, can be a link between two
tables. The mapping only says how the link is made; **the DAO loads it, when asked**: reading a product
does not read its category (in Hibernate it would be a `@ManyToOne` that never loads by itself, neither
at once nor on first use).

    TProdotto = class(TPspBean) …
      property CategoriaId: Int …;                       // the column categoria_id
      property Categoria: TCategoria …;                  // the linked object
      property Caratteristiche: TList<TCaratteristica> …;
    end;

    procedure TProdotto.Mapping(Into: TPspMapping);
    begin
      Into.Table('prodotti');
      Into.Database('bottega');
      Into.Reference('Categoria', 'CategoriaId');                    // many to one
      Into.Children('Caratteristiche', 'ProdottoId', 'Ordine');      // one to many, in that order
    end;

    Prodotti.Load(Id, Prodotto);
    Prodotti.LoadReference(Prodotto, 'Categoria');
    Prodotti.LoadChildren(Prodotto, 'Caratteristiche');

| In the mapping | In the site file | What it says |
|---|---|---|
| `Reference('Categoria', 'CategoriaId')` | `<reference property="Categoria" by="CategoriaId"/>` | many to one: the object is the row of the other class whose key is in `CategoriaId` of this one |
| `Children('Righe', 'OrdineId', 'Riga')` | `<children property="Righe" by="OrdineId" order="Riga"/>` | one to many: the list is the rows of the other class that have the key of this one in `OrdineId`; the order (optional) is a property of the other class, then its key |

| In the DAO | What it does |
|---|---|
| `LoadReference(Object, 'Categoria')` | fills the property; false, and the property stays empty, if the link is zero or the row does not exist |
| `LoadReferences(List, 'Categoria')` | the same for a whole list **with a single read**, not one per row (the "N+1 problem"); every object receives a copy of its own |
| `LoadChildren(Object, 'Righe')` | fills the list, which must be empty; returns how many |
| `LoadChildrenOf(List, 'Righe')` | the same for a whole list, with a single read |

Worth knowing: the other class must have its own table (its `Mapping`); the two properties (object or list)
need `write`; saving an object does not save its linked ones (each with its DAO, inside `InTransaction` if
they must go together); a linked object appears in `PspJsonOf` like every object property. Criteria and
order cross a linked object with the name `Link.Property` (`'Categoria.Nome'`, above); the sample object does not. At startup the links are checked
with the classes.

#### The query language: `CreateQuery`

For the searches an example cannot express there is a language in the manner of HQL, Hibernate's
language: it speaks of **classes and properties**, not tables and columns, and the ORM writes the SQL
for the database in use.

    Prodotti.CreateQuery('from TProdotto p where p.CategoriaLegata.Nome = :nome and p.Prezzo < :tetto order by p.Nome')
      .SetText('nome', 'Giardino').SetInteger('tetto', 5000).SetMax(20).List(Trovati);

- **The form**: `[select …] from Class [alias] [join …] [where …] [group by …] [having …] [order by …]`.
  The class is that of the DAO. The words of the language are English; case does not matter, not even
  in the names of classes and properties (in HQL it does: here Pascal's rules apply).
- **Values** enter as named parameters (`:nome`), with `SetText`, `SetInteger`, `SetFloat`,
  `SetBoolean`, `SetDate`, `SetTime`, `SetDateTime`, `SetInstant`. A quoted text or a number written
  in the query is accepted as in HQL, and is bound as a parameter too: a value never reaches the SQL.
  There are no positional parameters (`?`).
- **Conditions**: `= <> != < <= > >=`, `like`, `in (…)`, `between … and …`, `is [not] null`,
  `and`, `or`, `not`, parentheses; `+ - * /`; `lower`, `upper`, `trim`, `length`, `coalesce`.
- **Through the links**: `p.Categoria.Nome` crosses a linked object, more than one too; `id` is the
  key (`p.Categoria.id` does not read the table of the category). A dotted path is a `left join`: a
  product with no category does not vanish from a list ordered by category (in HQL it would).
- **`join`** written out: `[inner|left] join p.Link alias [with condition]`, also on a list and on a
  many-to-many. On a list it gives a row per item, as in HQL: to avoid duplicates
  `select distinct s from TSchedaTecnica s join s.Etichette e where e.Nome like 'r%'`. Without a join:
  `s.Etichette is empty`, `is not empty`, `size(s.Etichette) >= 2`.
- **`join fetch`**: `from TProdotto p join fetch p.CategoriaLegata` brings the category in the same
  read. On a list (`from TSchedaTecnica s left join fetch s.Voci`) the list arrives with a second
  read, one for all the objects found: each object appears once and pages are whole (in HQL it is a
  single read, with the object repeated for each item and pages cut in memory). It works from the
  class of the query, without `with`.
- **Reading**: `List(Into)`, `First` (nil if none), `Count`; `SetFirst` and `SetMax` for pages. The
  objects are followed by the session, like those of `Query`.
- **Values instead of objects**: with a `select` of properties, expressions, `count(*)`, `count(alias)`,
  `count(distinct …)`, `sum`, `min`, `max`, `avg`, and `group by`, `having`:

      Righe := TList<TPspRow>.Create();
      Categorie.CreateQuery('select c.Nome, count(p) as quanti from TCategoria c left join c.Prodotti p '
        + 'group by c.Nome having count(p) > 0 order by quanti desc').Rows(Righe);
      … Righe[0].AsText(0), Righe[0].AsInteger(Righe[0].IndexOf('quanti'))

  A row is a `TPspRow`: `AsText`, `AsInteger`, `AsFloat`, `AsBoolean`, `IsNull`, by position (from
  0) or with the name given with `as` (`IndexOf`). `FirstRow` gives the first, nil if there is none.
- **Errors**: names and types are checked in `CreateQuery`, before touching the database, and the
  error says the column of the text: «query, colonna 30: la classe TArticolo non ha una proprietà «Colore»».
- **Named queries**: a query that is needed often is declared with the class, like Hibernate's named
  queries, and used with `Dao.NamedQuery('name')`:

      Into.NamedQuery('conEtichetta', 'select s.id from TSchedaTecnica s join s.Etichette e where e.Nome = :nome');

      <query name="conEtichetta">select s.id from TSchedaTecnica s join s.Etichette e where e.Nome = :nome</query>

  The text is read once and checked at startup, with the classes: a query that does not hold stops
  the program saying its name, not the page that would one day use it. A query written in the code
  (`CreateQuery`) is read again at every call. In the site file a "less than" is written `&lt;`.
- **What is not there** (HQL has it): subqueries, bulk `update` and `delete`, `select new`, several
  classes after `from`, polymorphic queries, `right` and `full join`, `elements()`, `member of`. For
  those there is still SQL written in a DAO.

In the bottega: the page `/etichetta/name` (the products with a tag) uses the query `conEtichetta`
declared in `context.xml` (`TSchedaTecnicaDao.ConEtichetta`, `TEtichettaController`).

#### The session as the door: `TPspEntitySession`

In Hibernate you work from the `Session`: one door for every class. Here it stands beside the DAOs:
whoever has the data session of the request asks for it with `PspEntitySession(Db())` (a controller,
a service, a hand-written DAO); a `TPspEntityDao` already has it, `Session()`.

    Sessione := PspEntitySession(Db());
    Sessione.CreateQuery('from TEtichetta e where e.Nome = :nome').SetText('nome', Nome).First();
    Categoria := TCategoria(Sessione.Get('TCategoria', 3));
    Categoria.Nome := 'Giardino e orto';
    Sessione.Persist(Nuova);
    Sessione.Remove(Vecchia);
    Sessione.Flush();

| Hibernate | In the session | What it does |
|---|---|---|
| `session.createQuery(hql)` | `CreateQuery(Text)` | a query on any class: the one after `from` |
| `session.getNamedQuery(name)` | `NamedQuery('TClass', 'name')` | a query declared with a name: names belong to the class |
| `session.get(Class.class, 3)` | `Get('TClass', 3)` | the followed object of that row; `nil` if it is not there. The class is given by name |
| `session.load` | `Require('TClass', 3)` | like `Get`, but the row must be there: `EPspNotFound` (it reads at once: there are no proxies) |
| `persist`, `remove`, `refresh`, `evict`, `contains`, `flush`, `clear` | the same names | as in the DAO, but for an object of any class |
| `Hibernate.initialize(…)` | `Need(Object, 'Link')` | the link loaded when needed |
| `session.beginTransaction()` | the DAO's `InTransaction` | the transaction stays with the data session |

The session and the DAOs work on the same followed objects: a row read by the session is the same
object its DAO's `Find` gives, and the other way round. The session does not replace the DAOs: the
searches of one class sit well in its DAO (by example, paged, for a `TPspTable`); the session is for
code that works on several classes, or that has no DAO for that class. Writing follows the rules of
the DAOs: `Flush` when asked and at the end of `InTransaction`, never by itself at the end of a request.

In the bottega: `TEtichettaController` looks the tag up from the session, with no method in its DAO.

#### The schema from the classes: `PspSchemaScript`

From the mapped classes the ORM can write the statements that create their tables: it is Hibernate's
`SchemaExport` (`hbm2ddl`).

    Classi := TList<String>.Create();
    Classi.Add('TCategoria');
    Classi.Add('TProdotto');
    Istruzioni := PspSchemaScript(Db(), 'bottega', Classi);    { in the dialect of that database }

It gives a `create table` per table (two classes on the same table: one table with the columns of
both), the table in the middle of every many-to-many, an index for every column of a link. **It only
writes them**: it does not touch the database. They serve a test database, or as the draft of a
migration file; the schema of a site stays in its migrations.

| | SQLite | PostgreSQL | MySQL, MariaDB |
|---|---|---|---|
| the key | `integer primary key` | `bigserial primary key` | `bigint auto_increment primary key` |
| integer | `integer` | `bigint` | `bigint` |
| Boolean | `integer` | `integer` | `integer` |
| number | `real` | `double precision` | `double` |
| text, Boolean as text | `text` | `text` | `text` |
| date, time | `text` | `date`, `time` | `date`, `time` |
| date with time | `text` | `timestamp` | `datetime(3)` |
| instant | `text` | `timestamp with time zone` | `datetime(3)` |

The mapping knows no lengths, `unique`, `not null`, defaults or foreign keys: the statements have
none (every column but the key accepts NULL, as in Hibernate when nothing is said), and they are added
by hand where needed. There is no update of an existing schema (`hbm2ddl.auto=update`): the comparison
with the database is done at startup (above, "At startup"), and it stops the server without changing
anything.

For a database that is already there, there is the **draft of what is missing**: `site --schema=bottega`
writes the `create table` of the missing tables and the `alter table … add column` of the missing
columns, and exits. It is the text of the next migration file, to read and correct: the server neither
applies nor saves it (`TECHNICAL.md`, "Migrations"). From code: `PspSchemaDraft(Db(), PspBeans(), 'bottega')`.

### The site file: objects and dependencies in XML (unit `pspcontext`)

What the program declares in Pascal with `PspBeans().Add`, `AddController`, `AddAction` and the others can be
written in an XML file read at startup (`--context=FILE`, outside the root like the views): it is Spring's
`applicationContext.xml`. In addition the file **wires the objects together**: it declares DAOs and services and
hands them to whoever asks for them (dependency injection). The classes stay compiled in the program; the file
names them, and the generator has written how to create and fill them by name. The two ways live together: what
is in the file is added to what the program has registered.

    <beans default-autowire="byType">
      <class name="TProdotto"/>                          <!-- AddClass: a class the views come across -->
      <object name="Sito" class="TSito"/>                <!-- Add: a variable of the views -->

      <bean id="categorie" class="TCategoriaDao"/>       <!-- a DAO, one per request -->
      <bean id="posta" class="TPosta" scope="singleton"> <!-- a service, one for the whole server -->
        <property name="Mittente" value="negozio@example.com"/>
      </bean>
      <bean class="TCheckoutController">                 <!-- how to fill a controller -->
        <property name="Categorie" ref="categorie"/>
      </bean>

      <interceptor class="TTestataInterceptor"/>
      <interceptor path="/admin" class="TAdminGuard"/>
      <error-handler class="TGestoreErrori"/>
      <controller path="/" class="THomeController"/>
      <action method="GET" path="/prodotto/{id}" class="TProdottoController" action="PerNumero"/>
    </beans>

**Who receives**: a class declares what it needs with a writable `published` property.

    TCheckoutController = class(TPspController)
    private
      FCategorie: TCategoriaDao;
    published
      property Categorie: TCategoriaDao read FCategorie write FCategorie;   // filled by the file
      procedure Mostra;                                                      // an action, as before
    end;

Controllers, interceptors, the error class and the DAOs and services themselves receive. The type of the property
is a DAO (it descends from `TPspDao`), a service (it descends from `TPspService`, the `@Service`: a `TPspBean`
class with no actions and no members for the pages) or a value: `string`, an integer, `Boolean` (`true`,
`false`), `Float64` (with the dot). The units of the DAOs and services are given to the generator with the others.

| In the file | What it does |
|---|---|
| `<class name>`, `<object name class>` | `AddClass`, `Add` |
| `<controller path class>`, `<action method path class action>` | `AddController`, `AddAction`; the order matters as in the program |
| `<interceptor class [path]>`, `<error-handler class>` | `AddInterceptor`, `AddInterceptorFor`, `SetErrorHandler` |
| `<cors path origin [methods headers max-age]>` | `AddCors` |
| `<cache path max-age [immutable]>` | `AddCache`: for how many seconds the browser keeps, without asking again, the files served at that address and below (files of the root and files of `SendFile`, not pages); `max-age="0"` = asked for every time, which is what holds without rules; `immutable="true"` only where the content of an address never changes. The rule of the longest address wins. Stylesheets and scripts do not need it: `Server.Asset` gives them an address with the version, good for a year |
| `<etag path>` | `AddBodyETag`: the pages and controllers at that address and below answer with the validator of their body (`ETag`), and to whoever already holds that response the server sends a 304. The page still runs: what is saved is the sending, not the work (to save the work: `NotModified` in the controller). Not for a response carrying a new cookie |
| `<security [path frame referrer opener hsts hsts-subdomains csp csp-report-only]>` | `AddSecurity`, `SetHsts`: the security headers of those addresses (the whole site without `path`; `hsts` only there, and it wants `--trust-proxy`); what a rule does not write it inherits from the rule of the shorter path (`TECHNICAL.md`, "Security headers") |
| `<protect path [role login except methods scope]>` | `AddProtection`: those addresses want somebody logged in ("Who is logged in", below) |
| `<migrations db path>` | `AddMigrations`: the folder of the numbered SQL files of a database, applied at start-up (`TECHNICAL.md`, "Migrations"); `path` starts from the folder of this file |
| `<formats numbers date time datetime currency currency-decimals>` | `PspSetFormats`: how the site writes numbers and dates ("Validators in forms"); it holds for the whole file |
| `<message key text>` | `PspSetFaultText`: the text of a refusal (`required`, `iban.checkdigit`) |
| `<rules class>` or `<rules name>`, with `<field name …>` inside | the rules of the fields of a form, for a class or with a free name ("Rules declared once") |
| `<entity class [table db key auto mutable]>`, with `<id name [column]>`, `<version name [column]>`, `<property name [column] [empty-null] [true false]>`, `<column property [name] [empty-null]>`, `<skip property>`, `<formula property>SQL</formula>`, `<where>condition</where>`, `<reference property by [cascade]>`, `<children property by [order] [cascade] [orphans]>`, `<many-to-many property through own other [order]>`, `<query name>text</query>` inside | how a class lives in a table, for the generic DAO ("The generic DAO") |
| `<bean id class [scope] [autowire]>` | a DAO or a service. `scope="request"` (when not written): one per request, the same for everyone who receives it in that request, created only if someone asks for it; a DAO works on the database of the request (`Db()`), a service has the tools of `TPspBean`. `scope="singleton"`: one for the whole server, created at startup (a service only) |
| `<bean class>` without `id` | how to fill a controller, an interceptor or the error class (which are born at every request anyway) |
| `<property name ref>` | the property receives the object with that `id` |
| `<property name value>` | the property receives the written value |
| `autowire="byType"` on a `<bean>`, `default-autowire="byType"` on `<beans>` | the properties not named are filled by themselves with the only declared object of their type (or of a class that descends from it). Several candidates: an error, choose with `ref`. The one on `<beans>` also applies to the controllers, interceptors and error class the file does not name |

**Everything is checked at startup**, and an error stops the server with the file, the element and the reason: a
class that is not there, a property the class does not have, a `ref` with no object or of the wrong type, a value
that is not a number, an unknown attribute or element, a `singleton` object that would hold an object of one
request, a loop (A holds B which holds A), and **an object-typed property left empty** in a declared object or in
a controller, an interceptor or an error class in use (in Blaise using a `nil` is not an exception: the program
crashes; that is why it stops earlier). A site that declares everything in the file sets
`PspContextRequired := True` before `PspRunHttpServer`: without `--context` it does not start.

    sito.xml: <controller path="/" class="THomController">: la classe THomController non è fra quelle descritte dal generatore …

**A health check** is a service that descends from `TPspHealthCheck` (`pspbean`), declared `singleton`:
`/ready`, on the port of `--status-port`, asks it and reports it under its `id` (`TECHNICAL.md`, "Health").
`Check` gives `''` when all is well, otherwise what is wrong in one line; an exception counts as a check
that did not pass. It is Spring's `HealthIndicator`.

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

It is the bottega's (`examples/bottega/src/main/pascal/services/uploadfoldercheck.pas`). `UploadFolder()` is
the folder of `--uploads` (empty if the server has none), `FolderWritable(folder)` says whether the program
can create files in it: they are the two tools the base class gives, because a check lives outside the
requests: it has no session and no `Db()`, it cannot receive a DAO, and `Check` may be called by several
requests at once (it keeps no state). The databases of `--db` are already checked by the server. Without
`scope="singleton"` startup stops.

**A background job** is a class that descends from `TPspJob` (`pspbean`), declared with `<job>` instead
of `<bean>`: the server runs it by itself, at intervals (`every="10m"`) or at a time of the day
(`at="03:40"`), outside the requests (`TECHNICAL.md`, "Background jobs"). It is Spring's `@Scheduled`.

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

It is the bottega's (`services/logcleanupjob.pas`): every night, of the log lines that ended up in the
database the last twenty thousand remain. Unlike a health check, a job **receives DAOs**: at every run the
server creates a new object, with a database session of its own, and fills its properties as it does for a
controller (here `AppLogs` by type, `Keep` from the file). It has no request: `GetSession`, `Form` and
the others give an error that says so; it has `Db()`, the mail (`SendMail`, `SendMailLater`, `MailHtml`
and the others, except uploaded files), the logs. If `Run` lets an exception
out the run has failed: it goes to the logs (`psp.jobs`), what was in an open transaction is rolled back,
and the job starts again at the next run. A long job looks at `Stopping()` between one step and the next:
at shutdown it has a few seconds. The schedule lives in memory (a run that falls while the program is down
is lost); with several programs on the same database a run is made by one only if the site has the queue
(`<job-queue>`, below), otherwise each makes its own: the limits are in `TECHNICAL.md`.

A job receives the other objects of the site too, not only the DAOs: in the bottega the token cleanup
(`services/tokencleanupjob.pas`) receives `TAccesso`, the class that descends from `TPspAuth`, and calls
its `PurgeTokens`; the cleanup of the area's audit log (`auditcleanupjob.pas`) its DAO. **What the jobs
have done** is shown by a page of the site: in the bottega `/admin/lavori` (`adminlavoricontroller.pas`,
administrators only) lists the declared jobs with their last and next run (`PspJobs().Snapshot()`), the
queue, and the failed rows, which from there are put back in the queue or removed (`PspQueuedJobs`,
`PspRequeueJob`, `PspDiscardJob`: `TECHNICAL.md`, "The queue").

**A queued job** is the same `TPspJob`, without a schedule: `<job id="orderMail" class="TOrderMailJob"
queue="true" attempts="5"/>`, with `<job-queue db="bottega"/>` saying which database holds the queue (table
`psp_jobs`, from the compiled step `TPspJobTableStep`). A controller, a service or another job asks for it
with `Enqueue('orderMail', Code)` (or `EnqueueLater(…, seconds)`) and the request does not wait for it: it
runs later, with `Payload` (the text given: an identifier, from which to read the data again) and
`Attempt` (which attempt it is). If it fails it is tried again later, up to `attempts` times, then it
stays in the table with the reason. Asked inside a transaction, it exists only if the transaction is
committed. It may run twice ("at least once" delivery): write it so that it does no harm. It is Spring's
`@Async`, with a queue that survives a restart (`TECHNICAL.md`, "The queue").

**A queued letter** needs no job written by the site: in a controller (or in a job)
`SendMailLater(recipient, subject, text)` instead of `SendMail`, with `MailHtml`, `MailReplyTo`, `MailCc`
and `MailBcc` before it, as always. Whoever made the request does not wait for the relay, and if the
relay does not answer the letter is tried again by itself for a little over an hour. It carries no
attachments. The bottega confirms orders this way (`confermacontroller.pas`).

**The status in a page of the reserved area.** `PspStatus()` (unit `pspstatus`) gives a controller what the
port of `--status-port` gives to whoever watches, even when that port is off: `PspStatus().Results()` are
the outcomes of the checks (`Name`, `Problem` empty when it passes; kept for 5 seconds), and the numbers are
read from `pspmetrics` (`PspRequestTotal()`, `PspRequestCount(2)`, `PspRequestMillis()`,
`PspMailCount(True)`, `PspRateRefusalCount()`, `PspUptimeSeconds()`, `PspResidentBytes()`) and from the
same object (`Site.ActiveRequests()`, `Site.OpenConnections()`, `Sessions().Count()`,
`Databases().InUse(index)`, `Engine.CachedPages`). In the bottega it is `/admin/stato`
(`adminstatocontroller.pas`), for the administrator only: the text of a check that did not pass is the
driver's, and must not be shown to everyone. It is the Spring Boot Admin page on top of Actuator.

A `singleton` is shared by all the requests, which run together on several threads: its fields are only read, or
they are protected (`psplock`). It has no request: `Db()`, `GetSession` and the other tools give an error there.
From the program the same things are done with `PspBeans().DefineBean`, `AddControllerByName`,
`AddInterceptorByName`, `SetErrorHandlerByName`, and the file is read with `PspLoadContextFile`.

### Who is logged in: `TPspAuth` (unit `pspauth`)

Login with name and password, kept in the session. The engine does the part that is the same for every site;
the site only says **where the users are**, by deriving `TPspAuth` and overriding two methods: it is Spring
Security's `UserDetailsService`, with its `AuthenticationManager`.

    TAccesso = class(TPspAuth)
    private
      FUtenti: TUtenteDao;
    protected
      function FindByName(const Name: string; Account: TPspUser): Boolean; override;
      function FindById(const Id: string; Account: TPspUser): Boolean; override;
    published
      property Utenti: TUtenteDao read FUtenti write FUtenti;     // filled by the site file
    end;

    function TAccesso.FindByName(const Name: string; Account: TPspUser): Boolean;
    var
      Riga: TUtente;
    begin
      Riga := TUtente.Create();
      Result := Utenti.PerNome(LowerCase(Name), Riga);
      if Result then
      begin
        Account.Id := IntToStr(Riga.Id);          // the key, as text
        Account.Name := Riga.Nome;
        Account.PasswordHash := Riga.Impronta;    // written with PspPasswordHash
        Account.Roles := Riga.Ruolo;              // several roles: separated by commas or spaces
        Account.Active := Riga.Attivo;
        Account.Version := Riga.Versione;         // grows at every password change
      end;
    end;

    <bean id="accesso" class="TAccesso"/>          <!-- one per request; singleton is refused at startup -->

Whoever receives it in a `published` property (a controller, an interceptor) has:

| | |
|---|---|
| `Login(Name, Password)` | `plEntered`: logged in; `plRefused`: unknown name, inactive user or wrong password, without saying which; `plTooMany`: too many attempts, the password was not even checked |
| `RetryAfter` | after `plTooMany`: in how many seconds one can try again (for `Retry-After`) |
| `CurrentUser` | who is logged in (`TPspUser`: `Id`, `Name`, `Roles`, `Version`); never `nil`: if nobody is logged in `Id` is `''` |
| `Authenticated`, `HasRole('catalogo')` | somebody is there; has that role (case does not matter) |
| `Logout` | logs out: the session stays, with a new identifier |
| `ReturnAddress(Otherwise)` | after the login: the address wanted by whoever was sent to the login page, once only; `Otherwise` if there is none. The `<protect>` rule that redirects remembers it by itself; a guard of the site does it with `RememberReturn(Address)`. Only `GET` requests and only addresses of the site: never an external one |
| `KeepSession(Version)` | whoever is logged in has just changed their password (the version has grown): this session stays, with a new identifier; the others and the tokens fall. Call it after recognising who is logged in |
| `ClearAttempts(Name)` | resets the count of attempts for a name (after a successful password recovery) |
| `SignIn(User)` | logs in without asking for the password: right after it has been chosen (registration, recovery link) |

What the engine does, without the site writing it:

- **Limit on attempts**: 5 every 5 minutes per address and 10 per name (`MaxPerAddress`, `MaxPerName`,
  `WaitSeconds`: changed in the constructor of the site's class); a successful login resets them.
- **Same time and same answer** for an unknown name, an inactive user and a wrong password: the hash is always
  computed.
- **New session identifier** at login and at logout (`RenewSession`).
- **The user is read again at every request** (once, at the first question): whoever has been deactivated or
  removed is no longer logged in; and the session carries the `Version` of the login, so a password change
  closes that user's other sessions. Asking who is logged in does not open a session.
- **Three notices for the site's log**, to override if needed: `Entered(User)`, `Refused(Name, TooMany)`,
  `Left(User)`.

To know: the property of whoever receives it has the type of the site's class (`TAccesso`), not `TPspAuth`.

**The rules in the site file** (`<protect>`): which addresses want somebody logged in, and with which role,
without writing an interceptor. It is Spring Security's `<intercept-url pattern access>`.

    <bean id="accesso" class="TAccesso"/>
    <protect path="/admin" login="/admin/entra" except="/admin/recupera, /admin/reimposta"/>
    <protect path="/admin/ordini" role="amministratore, ordini"/>

| Attribute | |
|---|---|
| `path` | the address and everything below it (`/admin` covers `/admin/ordini/7`, not `/administrator`); `/` is the whole site |
| `role` | the roles of which one is needed, separated by commas or spaces; without it, being logged in is enough |
| `login` | where to send a browser that is not logged in (302); that address stays open. Without it: 401 |
| `except` | other addresses that stay open, with what is below them |
| `methods` | the HTTP methods the rule holds for (`POST, PUT, DELETE`); without it, all. `GET` also covers `HEAD` |
| `scope` | the scopes of which a token must have one (`scrittura`); whoever logged in with the session passes anyway |

- **All** the rules that cover the address must be satisfied (the first one that says no answers).
- **Not logged in**: a browser goes to `login`; whoever speaks JSON (`Accept`, or an `api="true"` address)
  receives 401 as a JSON "problem".
- **Without the role**: 403. With a site error class the answer is its own
  (`TPspErrorHandler.Forbidden(Detail)`, with the view and the header of the other pages); to whoever speaks
  JSON a 403 "problem".
- The rules run **before** the interceptors and the controller, and also hold for an address that does not
  exist below `path` (whoever is not logged in does not find out which addresses exist).
- **Files and pages of the root too**: a rule covers the controllers, the `.psp` pages served directly
  and the real files (a PDF, a picture) under `path`, with `path="/"` as well. For a file the server
  looks at both the address asked for and the path of the file on disk: writing it another way (`%2F`,
  double slashes, the folder instead of its `index.psp`) does not let it out. Whoever has not logged in
  gets the same redirect or the same 401 as for a controller. To know: with `path="/"` the style sheet
  wants the login too, unless it is in `except`; a request under a rule opens the session even for a
  picture (outside the rules a file costs nothing more); a protected page runs after the rules, in a
  second pass.
- **On an `api="true"` address the browser session does not say who it is** (the form token is not there:
  another site could start the request with the visitor's cookie): `CurrentUser` is empty and `Login` is
  refused. There the caller identifies itself with a token (below).
- An object of a class deriving from `TPspAuth` is needed, exactly one: without it, the rules stop the startup.
  From the program: `PspBeans().AddProtection(Path, Roles, Login, Open)`.

What a rule cannot say (a permission that depends on the data) stays in an interceptor, which receives the
same object: `if not Accesso.Authenticated() then Redirect('/entra')`.

**Personal tokens for the APIs**: a logged-in user creates a token, gives it to a program, and that program
sends it at every request in `Authorization: Bearer psp_…`. They count **only on `api="true"` addresses**,
where they fill the same `CurrentUser`. They are opaque texts (not JWT): they can be revoked, and the database
holds only their hash.

    function TAccesso.TokenBase: string;          // where the psp_tokens table is: the name given to --db
    begin
      Result := 'bottega';
    end;

    PspAddMigrationStep('bottega', 11, '011 token', TPspTokenTableStep.Create());   // in the program, before PspRunHttpServer

    <protect path="/api/prodotti" methods="POST, PUT, DELETE" scope="scrittura"/>   <!-- reading is free -->

| | |
|---|---|
| `IssueToken(Name, Scopes, Days)` | a new token for whoever logged in **with the session**: it returns the text, which is shown only here. `Scopes`: words separated by commas or spaces (`'lettura scrittura'`); `Days` 0 = no expiry. Wrong data is an exception with the reason |
| `Tokens` | the non-revoked tokens of whoever is logged in (`TPspToken`: `Id`, `Name`, `Scope`, `CreatedAt`, `ExpiresAt`, `LastUsedAt` in seconds since 1970, 0 = never) |
| `RevokeToken(Id)` | revokes a token of whoever is logged in; `RevokeTokensOf(Key)` all those of a user, for administrators |
| `ViaToken`, `HasScope('scrittura')` | the request identified itself with a token; it has that scope (with the session `HasScope` is always true: there the roles decide) |
| `TokenId` | the (non-secret) identifier of the request's token, `''` without a token: for the site's log |
| `PurgeTokens(Days)` | removes from the table the revoked tokens and those expired for more than `Days`: how many. `IssueToken` does it by itself (30 days) |
| `TokenRetryAfter` | too many wrong tokens from this address (`MaxTokenFailures`, 20 every `WaitSeconds`): in how many seconds it starts again, 0 if that is not the case. Meanwhile tokens are not looked at, not even the right ones; on a protected address the engine answers 429 with `Retry-After`. A right token does not reset the count |

- **One-time values** (the link for a new password, the confirmation of an e-mail address, an invitation):
  they work once and expire, and one does not need to be logged in. They live in the `psp_once` table, in
  the same database as the tokens, from a compiled step of its own (`TPspOnceTableStep`); the database holds
  only the hash.

  | | |
  |---|---|
  | `IssueOnce(Purpose, Payload, Minutes)` | a new value (64 digits), to send to whoever must use it. `Purpose` says what it is for (a value born for one thing does not work for another), `Payload` what it carries (the user's key) |
  | `PeekOnce(Purpose, Value, Payload)` | true if it still works, without using it: to show the form |
  | `ConsumeOnce(Purpose, Value, Payload)` | uses it: true once only, even between two requests at the same time |
  | `DropOnce(Purpose, Payload)` | removes all those of a purpose with that payload (the other links of the same user): how many |

- **Second factor** (time-based codes, TOTP: six digits that the app on the phone changes every thirty
  seconds; unit `psptotp`). It is switched on in the constructor of the site's class (`SecondFactor := True`)
  and wants the tokens' database and the compiled step `TPspTotpTableStep` (tables `psp_totp`, with each
  user's secret, and `psp_totp_codes`, with the hashes of the backup codes). Whoever has activated it, after
  the password **is not logged in yet**: `Login` answers `plSecondFactor` and the site shows the code form.
  Whoever is required to have it (`SecondFactorRequired`, to override: by default nobody) and does not,
  gets `plEnroll`: not logged in, and the only thing they can do is activate it. It is the
  `MfaAuthenticationHandler` one writes by hand in Spring Security.

  | | |
  |---|---|
  | `Login(Name, Password)` | two more outcomes: `plSecondFactor` (the code is missing), `plEnroll` (must activate it) |
  | `LoginCode(Code)` | the phone's code or a backup code: `plEntered`, `plRefused`, `plTooMany` (`MaxCodes`, 5 wrong ones per user every `WaitSeconds`) |
  | `PendingStep`, `PendingUser` | what is missing for whoever gave the password in this session (`plSecondFactor`, `plEnroll`, `plRefused` = nobody), and who it is. Lasts ten minutes |
  | `TotpBegin` | the secret (32 characters) to show to whoever activates: someone logged in, or someone who got `plEnroll`. The same until it is confirmed |
  | `TotpUri(SiteName)` | the same secret as an `otpauth://` address, for a link or a QR code |
  | `TotpConfirm(Code, Codes)` | the app's first code: if right the second factor is active, `Codes` receives the ten backup codes (seen only here) and whoever was halfway is in |
  | `TotpActive`, `TotpActiveFor(Id)` | true if whoever is logged in, or that user, has it active |
  | `TotpCheck(Code)` | whoever is logged in gives a code again: before removing it or renewing the backup codes |
  | `TotpDisable`, `TotpDisableFor(Id)` | removes it from whoever is logged in, or from a user (an administrator, for a lost phone) |
  | `TotpNewCodes(Codes)`, `TotpCodesLeft` | ten new backup codes (the previous ones stop working); how many are left |
  | `SignInStep(User)` | like `SignIn`, but with the second factor: for whoever comes back from a recovery link, so e-mail does not skip it |

  A code works **once** (even between two requests at the same time), and the one of the half minute before
  and after is accepted, for a clock that is not exact; a backup code, once used, disappears. Personal API
  tokens do **not** ask for it: whoever creates one has already logged in with the second factor. Notice for
  the log: `TotpChanged(Id, Active)`. Limits: the secret is in the database **in clear** (it is needed to
  compute the codes: whoever reads the database can generate them); the server's clock must be right. The QR
  code of the address is drawn by `QrCode(address)` in a view, or by `PspQrSvg` (`pspqr.pas`) in a program.
- **Logging in with an external provider** (OpenID Connect: Google, Microsoft, Keycloak…; in Spring it is
  `oauth2Login`). The site registers with the provider, which gives it an identifier and a secret and wants
  to know the return address. In the program, one object per provider, created once and used by every
  request (it keeps the provider's document and keys):

      Google := TPspOidcClient.Create('https://accounts.google.com', Identifier, Secret,
        'https://shop.example/admin/ritorno');

  | In `TPspAuth` | |
  |---|---|
  | `ExternalBegin(Provider)` | the provider's address to send the browser to; remembers in the session the three random values of the round (ten minutes) |
  | `LoginExternal(Provider, Code, State)` | at the return address, with the two fields the provider sends: exchanges the code for the ID token, checks it, asks the site who it is, and logs them in. Answers like `Login`: `plEntered`, `plSecondFactor`, `plEnroll`, `plRefused`, `plTooMany` |
  | `ExternalReason` | why `plRefused`: for the log, not for whoever is logging in (one message only for them) |
  | `ExternalClaims` | what the provider stated: `Issuer`, `Subject`, `Email`, `EmailVerified`, `Name` |
  | `EnteredFrom` | inside `Entered`: the issuer of the provider the person logging in comes from, `''` if they gave the password; it also holds when the second-factor code or its activation came in between (there `ExternalClaims` is `nil`: it is another request) |
  | `FindExternal(Claims, Account)` | **to override**: the site's user that corresponds. False by default: nobody gets in this way |

  **Who the user is, the site decides**, in `FindExternal`: the engine does not create users. Usually it is
  the one with that e-mail address, **only if `Claims.EmailVerified`** (an unverified address was written
  by anybody); better still the one to whom the site has bound the pair `Issuer` and `Subject`, which does
  not change if the person changes address. The site's **second factor** also holds for whoever comes from
  outside: `LoginExternal` ends like `Login`, so whoever has it active must give the code and whoever is
  required must activate it. The return works **once** and only in the session one started from; a user
  who is not active does not get in; at most twenty returns every five minutes per address (four times
  `MaxPerAddress`). If the provider sends back `error=…` (the person said no) the site sees it from the
  field and does not call `LoginExternal`, or calls it with an empty code and gets `plRefused`.

  Of the ID token, what the standard asks is checked: **RS256** signature with the keys the provider
  publishes (never `none`, never a signature with the shared secret), issuer, audience (`aud`, `azp`),
  expiry and date (one minute of difference between clocks: `Leeway`), `nonce`. Requests to the provider
  go over HTTPS with the certificate checked; `AllowHttp` admits `http://` for tests only
  (`tools/fornitore_finto.py`), `TrustCaFile` adds an authority for an internal provider. `Scope` is what
  is asked (`openid email profile`). The engine does not keep the token nor ask the provider anything
  else: once logged in, the session is the usual one. Limits: RS256 only (it is the one every provider must
  have; no ES256); no logout at the provider (whoever leaves the site stays logged in there); the issuer
  must be written exactly as in the tokens (for Microsoft the one with one's own tenant:
  `https://login.microsoftonline.com/<tenant>/v2.0`, not `common`); OpenSSL 3 is needed on the server
  (`libssl.so.3`).

- **How it is made**: `psp_`, sixteen digits that name it (the `Id` of lists and revocation), an underscore,
  forty-eight digits of secret. The prefix helps to recognise it if it ends up where it should not (a repository, a log).
- **When it stops counting**: revoked, expired, user not active or removed, **password changed** (it carries the
  user's `Version`, like the session).
- A token does not create others and does not revoke: `IssueToken`, `Tokens` and `RevokeToken` want the session.
  At most 50 tokens per user.
- "Last use" is rewritten at most every five minutes, not at every request.
- **The table** `psp_tokens` is created by `TPspTokenTableStep`, a compiled migration to register with its own
  number (`TECHNICAL.md`, "Migrations"); its text is `PspTokenTableSql`, the same on SQLite, PostgreSQL and MySQL.
- Two more notices for the log: `TokenIssued(User, Token)`, `TokenRevoked(User, Id)`.

### How to organise a site: `examples/bottega`

    project.xml                        the PasBuild module: program, dependencies (engine, basedb)
    context.xml                        the site file: objects of the views, DAOs and who receives them, addresses
    src/main/pascal/bottega.pas        the program: starts (what there is to register is in context.xml)
    src/main/pascal/models/            one class per file (carrellomodel.pas → TCarrello): data and rules, no SQL
    src/main/pascal/dao/               data access (carrellodao.pas → TCarrelloDao): the queries live only here
    src/main/pascal/controllers/       one controller per file (carrellocontroller.pas → TCarrelloController)
    src/main/pascal/controllers/admin/ the reserved area: guard (adminguard), base with the role check
                                       (admincontroller), login, orders, products and photos, users and profile
    src/main/pascal/adminconfig.pas    the first administrator, from the program's environment
    src/main/pascal/generated/         bottegabeans.pas, written by the generator: not edited by hand
    views/                             the views (.psp), the included parts, before.psp
    www/                               only what the browser can request: style, scripts, global.psp
    migrazioni/                        the schema of the database: numbered SQL files (and two .psp, in Pascal), applied at start-up (context.xml)

The subfolders of `src/main/pascal` do not have to be declared: `project.xml` names only the program
(`bottega.pas`). It is compiled with `./build.sh` from the root of the repository (program:
`examples/bottega/target/bottega`), started with `examples/bottega/avvia.sh PORTA --dev`, tested with
`./build.sh livetest -m bottega` (`src/test/pascal/bottega.livetests.pas`). The views also use the classes declared in pages (`views/before.psp`).

Who calls whom: the controller asks a DAO to fill in a model, then chooses the view; the view reads
the model. A DAO is an ordinary Pascal class (not a site object) created on the database session
of the request. In the bottega `context.xml` declares them (`<bean id="prodotti" class="TProdottoDao"/>`) and the
published properties of the base class of the controllers receive them (`Prodotti.Trova(…)`,
`Carrelli.Carica(…)`), by type (`default-autowire="byType"`); the guard of the reserved area receives them written
one by one, as an example of the other way. Without the file they are created by hand: `TProdottoDao.Create(Db())`.
So that a DAO can fill them in, the models have writable properties: the views, by convention, only
read them. The name of the database (`--db=bottega=…`) is written in one place only, `basedao.pas`.

Three DAOs do not write the SQL of the usual operations: they derive from the generic DAO (`TPspEntityDao`,
"The generic DAO"). `TCategoriaDao` reads, creates and changes the categories with `FindFiltered`, `Get`,
`Save`, `Update` (hand-written remains "delete only if empty");
`TAppLogDao` gives `/admin/errori` its page with a query by example and `FindForTable`. The class says the
table (`TCategoria.Mapping`), the site file the database (`<entity class="TCategoria" db="bottega"/>`).
`TUtenteDao` reads, counts, lists and creates the users; here the whole mapping is in the site file,
column by column as in an `hbm.xml` file (`<entity class="TUtente" table="utenti" db="bottega"
auto="false">` with `<id>` and the `<property>` elements): the hash of the password, the version and
the dates are properties of the `public` section of `TUtente`, stored but never shown to the views or
to JSON ("Stored but not shown"). Its writes of one or two columns (password change, last access, role,
mail) go through the session: `Find`, change the property, `Flush` writes that column only; there is no
SQL in `TUtenteDao`. The swap of place of two categories is the same inside `InTransaction` (two followed
objects, the session writes at the commit). The characteristics of a product are the cascade example:
`TSchedaTecnica` has the list `Voci` in the `public` section, declared in the site file with
`<children property="Voci" by="ProdottoId" order="Ordine" cascade="save" orphans="delete"/>`;
`TSchedaTecnicaDao.Scrivi` changes the list (one item changed, one new, one removed) and contains no
SQL: the reserved area lets you write them one per line in the product form.

### A reserved area: `/admin` in the bottega

- **Who gets in**: the users are in the database (`utenti`: name, password hash, role, active), with
  `TUtente` and `TUtenteDao`. The first administrator is created from the environment (`BOTTEGA_ADMIN`,
  `BOTTEGA_ADMIN_PASSWORD`, at least 10 characters) when the table is empty; after that the environment no longer counts.
  Without users and without the environment `/admin` gives 404. Forgotten password: a start with `BOTTEGA_ADMIN_RESET=1`
  and the two variables recreates that administrator, or makes it active again, with that password (then it must be removed).
- **Recovery by e-mail** (`AdminRecuperoController`, `RecuperoDao`): «Parola dimenticata?» ("Forgot your password?") appears in
  `/admin/entra` only if the server has mail and `--public-url`. `/admin/recupera` answers in the same way whether
  the user exists or not, and has a limit per address and per name requested; if the user has registered an e-mail address
  (from the profile, with the current password, or from `/admin/utenti/{id}`) a message is sent with
  `/admin/reimposta/<token>`, valid for 30 minutes and once. In the database there is only the hash of the token.
- **On top of the engine**: who is logged in is said by `TAccesso` (`accessoadmin.pas`), which derives from
  `TPspAuth` ("Who is logged in", above): it finds the users with `TUtenteDao`, writes logins, logouts,
  refusals and tokens created or revoked into the log, and names the database of the tokens. Limit on attempts,
  equal time, new session and tokens belong to the engine. What stays with the bottega is its own: the first
  administrator from the environment, the area that does not exist without users (404), the roles per zone,
  the password recovery.
- **Sessions and password**: `utenti.versione` grows at every password change (profile, administrator, recovery,
  environment) and the session carries the one of the login: the engine compares them, so a password change closes
  the other sessions of that user and makes their tokens fall. Whoever changes it from the profile stays in
  (`KeepSession`).
- **Tokens for the API**, from the profile (`/admin/profilo`): name, what it may do (`lettura`, or `lettura
  scrittura` for those who may change the catalogue), days of life. The text is shown once, in the page
  after the creation (a redirect: reloading it does not create another); the table keeps name, scopes, dates and the button to revoke it. The `psp_tokens` table
  comes from a compiled step (`PspAddMigrationStep('bottega', 11, '011 token', TPspTokenTableStep.Create())`
  in `bottega.pas`).
- **Second factor** (time-based codes; "Who is logged in", above): required for the `amministratore` role
  (`TAccesso.SecondFactorRequired`), optional for the others. After the right password whoever has it active
  goes to `/admin/codice` (the phone's code, or a backup one) and until then the guard does not see them; an
  administrator who does not have it goes to `/admin/attiva` and can do nothing else: there they find the key
  to scan as a QR code (`QrCode` in the view) or to type by hand into the app (and the `otpauth://` link),
  give the first code, and are in. The ten backup codes
  are shown once, in the profile, after the redirect. From the profile, giving a code again: new backup
  codes, or removing the second factor (an administrator activates it again at the next login: this is how
  one changes phone). Lost phone: another administrator removes it from the user's page; for the only
  administrator, starting with `BOTTEGA_ADMIN_RESET=1` removes that too. Password recovery by e-mail does not
  skip it (afterwards one logs in from the login page). In the log: `accesso.fattore-attivato`,
  `accesso.fattore-tolto`, `accesso.codici-riserva`. The tables come from compiled step 13
  (`TPspTotpTableStep`). In the test scripts the code is computed by `tools/codice.py`, from the secret in the
  database.
- **Logging in with an external provider** (OpenID Connect; "Who is logged in", above): it is there only if the
  environment configures it (`fornitoreconfig.pas`): `BOTTEGA_OIDC_ISSUER` (the provider's address, over
  HTTPS), `BOTTEGA_OIDC_CLIENT`, `BOTTEGA_OIDC_SECRET`, `BOTTEGA_OIDC_NAME` (the name on the button), and if
  the site has `--public-url`: the return address to register with the provider is that plus
  `/admin/ritorno`. Then the login page has "Entra con…": `/admin/fornitore` sends to the provider,
  `/admin/ritorno` receives the answer. **Whoever arrives must already be a user**: `TAccesso.FindExternal`
  looks them up by e-mail address (the one in the profile, unique), and only if the provider says it has
  verified it; nobody is created at first login. The second factor holds all the same: an administrator is
  asked for the code anyway. Whoever does not get in is told one thing only; the reason is in the log
  (`accesso.fallito`, "dal fornitore: …"). Without configuration the button is not there and the two
  addresses give 404; a provider that does not answer gives 502 on the login page, and name and password
  still work. In the bottega's live tests the provider is `tools/fornitore_finto.py`.
- **Roles**, a fixed list in `ModelBase` (`RuoloPuo`): `amministratore` everything, `catalogo` products, categories and photos,
  `ordini` the orders. A zone that is not named belongs to the administrator only.
- **Guard**: `TAdminGuard`, bound to `/admin`: whoever has not logged in goes to `/admin/entra`. It reads the user
  back from the database at every request (someone who is deactivated or changes role feels it at once) and fills in the
  `Utente` object for the views. The role is checked by `TAdminController.Handle`, the base of the area's controllers:
  403 with a page, without calling `Get` or `Post`. The guard does not do it because an interceptor that says
  no cannot show a view.
- **Login**: a single message and the same time for a non-existent name, a deactivated user and a wrong
  password (the hash is always computed); `RenewSession` before marking the login. At most 5 attempts
  every 5 minutes per address and 10 per name (`RateLimit`): beyond that, 429 with `Retry-After` and the password is
  not even checked.
- **Users** (`/admin/utenti`, administrators only): create, change role, deactivate, give a new
  password. Nobody changes their own role or deactivates themselves. `/admin/profilo`: everyone changes their own password,
  giving the current one.
- **Orders and products**: `TPspTable` for the lists, `TPspForm` for editing, `Flash` for the outcome.
- **Photos**: up to eight per product, one row each in the `foto` table (`FotoDao`: which ones, in what order,
  from which original). The type is read from the file (`FileKind`), not from what the browser declares. The
  original is saved (`originale-foto-12.jpg`: no address serves it, it still has the camera data) and from it
  `RifaiFoto` writes three sizes, always JPEG (`foto-12-mini.jpg`…): thumbnail and medium square, cropped at the
  centre (160 and 600 pixels), large uncropped (1200). The number in the name is that of the photo, not of the product:
  moving it or removing it renames nothing. `/foto/{id}/{n}/{taglia}` sends the photo that the product has in
  position `n`; without uploaded photos the four drawn ones apply. «Rifai le misure» ("Redo the sizes") repeats the same path
  from the originals, for one product or for all (two seconds per request, then it offers to continue). The photos
  from when there was only one per product (`originale-prodotto-7.*`) are converted at the first opening of
  `/admin/prodotti` after startup.
- **Log** (`RegistroDao`, `/admin/registro`, administrator only): who did what, from which
  address. Every controller of the area calls `Registra(Azione, Oggetto, Dettaglio)` after a successful action
  (`prodotto.creato`, `foto.tolta`, `ordine.stato`, `utente.parola`…: the part before the dot is the group
  one filters by); a failed login is written with `RegistraTentativo` and the name tried. A password never
  ends up in it. The rows cannot be modified from the site; beyond twenty thousand the oldest are removed.
- **Loggers** (`TAdminLoggerController`, `/admin/logger`, administrator only): the program's logs (those
  of `--log-config`, not the log above, which lives in the database): the list of loggers with the level in
  force and where they write, and next to each a choice to change its level while the server runs
  (`PspLogLoggers`, `PspLogSetLevel` in `psplog.pas`; `doc/en/TECHNICAL.md`, "Logs"). A level can also be
  given to a name that is not in the list (`page.admin`). The change holds until the log file is re-read
  and ends up in the area's log (`logger.livello`).
- **Errors** (`TAdminErroriController`, `/admin/errori`, administrator only): warnings and errors of the
  program's logs that ended up in the database, most recent first, with a filter by level and the
  request identifier. The `Database` appender of the logs writes them (`doc/en/TECHNICAL.md`, "Logs")
  into the `app_logs` table, declared by `migrazioni/014_app_logs.sql`; `TAppLogDao` only reads them.
  Without that appender in the log file the table stays empty.
- **Catalogue** (role `catalogo`): `/admin/prodotti/nuovo` creates a product, which starts off not for sale;
  `/admin/categorie` creates, renames, reorders and removes (only if empty) the categories. A product is not
  deleted: `in_vendita = 0` removes it from shop, price list, sitemap and carts (every public read of
  `ProdottoDao` filters `IN_VENDITA`; the administration uses `PerAmministrazione` and `Listino(…, True)`), while the
  orders already placed stay whole because their rows have their own name and price. The official address
  (`categoria/slug`) is rewritten when the product changes category or the category changes slug
  (`RiscriviIndirizzi`); the previous address redirects with a 301. The slug of a category cannot be a
  word that the site uses as the first segment (`SlugCategoriaValido`). `PspUrlSlug` (unit `psputil`) is
  the `UrlSlug` of the pages, for compiled programs.

### For those coming from Spring MVC

| Spring MVC | Here |
|---|---|
| `DispatcherServlet`, `@RequestMapping("/prodotto/{id}")` | the dispatcher, a replaceable class (`TPspDispatcher`, above), and `PspBeans().AddController('/prodotto/{id}', …)` |
| `@GetMapping`, `@PostMapping` | `Get`, `Post` of the controller (one controller per address, not per method); or `AddAction('GET', indirizzo, classe, azione)`: several methods in the same class |
| `@PathVariable`, `@RequestParam` | `QueryString('id')`, `Form('nome')`; or the parameters of an action, filled in by name (`procedure Scheda(Id: Int)`) |
| `@ModelAttribute` on a parameter | `TPspForm.CopyTo(Oggetto)`; or a parameter whose type is a `TPspRequestData` class (`procedure Salva(Dati: TDatiUtente)`) |
| `Model.addAttribute("scheda", …)` | `Bean('Scheda')`: the object already exists, the controller fills it in |
| logical view name and `InternalResourceViewResolver` (`/WEB-INF/views/` + name + `.jsp`) | `View('prodotto')` and `--views=CARTELLA` (+ name + `.psp`) |
| `/WEB-INF`: not reachable from the browser | the views folder is outside the root |
| `return "redirect:/carrello"` | `Redirect('/carrello')` |
| `@ResponseBody` | `ContentType` + `Write`, without `View` |
| Spring Security's CSRF token, mandatory in POSTs | `PostNeedsToken` (yes, unless stated otherwise) |
| `@RestController` with sessionless Spring Security (`csrf().disable()`, `Bearer` filter) | `api="true"` on the address and the tokens of `TPspAuth` (`IssueToken`, `<protect … scope>`); or an interceptor with `BearerToken` |
| `@CrossOrigin`, `CorsRegistry` | `<cors path origin>` in the site file |
| `<intercept-url pattern access>`, `authorizeHttpRequests`, `AccessDeniedHandler` | `<protect path role login except>` in the site file; `TPspErrorHandler.Forbidden` |
| `@RequestBody` | a JSON body fills the arguments of the action and its `TPspRequestData` object, like a form |
| `ResponseEntity.created(…)`, `noContent()`, `ProblemDetail` | `Created`, `NoContent`, `Fail` (`Conflict`, `Unprocessable`): the problem in JSON to whoever speaks JSON |
| `WebRequest.checkNotModified(…)`, `ShallowEtagHeaderFilter` | `NotModified(Version)` in the controller; `<etag path>` in the site file |
| `applicationContext.xml`, `@Configuration` class | the site file (`context.xml`, `--context=FILE`, above); or the same things in Pascal, with `PspBeans()` |
| `HandlerInterceptor` (`preHandle`, `postHandle`), common `@ModelAttribute` | `TPspInterceptor` (`Before`, `After`) and `PspBeans().AddInterceptor` |
| `@ExceptionHandler` in the controller, `@ControllerAdvice` | `OnError` of the controller; for the whole site `TPspErrorHandler` with `PspBeans().SetErrorHandler` (`Missing`, `Failed`, `NotAllowed`, `PageFailed`: the error pages of `web.xml`, `<error-page>`) |
| `@Valid`, `BindingResult`, `<form:errors>` | `TPspForm`: `Bind`, the checks, `Valid`, `CopyTo`; in the view `Modulo.Error('campo')` |
| `RedirectAttributes.addFlashAttribute` | `Flash('avviso', …)` before `Redirect`; then `FlashValue` or, in the page, `Flash('avviso')` |
| `@ResponseBody` with Jackson | `Json(PspJsonOf(Oggetto))`, with objects and lists inside; `PspJsonPage` for one page of a list (Spring Data's `Page`) |
| `@ExceptionHandler`, `@ControllerAdvice` | `OnError` in the base class of the controllers |
| `HandlerInterceptor` with `addPathPatterns("/admin/**")` | `PspBeans().AddInterceptorFor('/admin', …)` |
| Spring Security's `PasswordEncoder`, `changeSessionId()` | `PspPasswordHash` / `PspPasswordCheck`, `RenewSession` |
| `UserDetailsService`, `UserDetails`, `AuthenticationManager`, `SecurityContextHolder` | a class from `TPspAuth` (`FindByName`, `FindById`), `TPspUser`, `Login`, `CurrentUser` |
| `JavaMailSender`, `MultipartFile` | `SendMail`, `FileCount`… `SaveFile` of the controller |
| DisplayTag (`<display:table>`, `sortable`, `pagesize`) | `TPspTable` and `<%= Tabella.Render %>` |
| `@Repository`, DAO | the classes of `src/main/pascal/dao/`, from `TPspDao`: SQL with parameters |
| `RowMapper`, `BeanPropertyRowMapper` | `MapRow(Oggetto)` |
| `TransactionTemplate`, `@Transactional` | `InTransaction(Base, @Metodo)` |
| `DataAccessException`, `DuplicateKeyException` | `EPspDataError`, `EPspDuplicateKey` |
| `@Autowired`, `<property ref>`, `autowire="byType"` | a writable `published` property, filled by the site file: `<property name ref>` or `autowire="byType"` |
| `@Service`, `@Scope("singleton")`, `@Scope("request")` | a class from `TPspService`, declared with `<bean id class scope>`; here the default is `request`, not `singleton` |
| `<property name value>`, `@Value` | `<property name value>` |
| constructor injection, `@Qualifier`, `@Primary`, `@PostConstruct`, interfaces as the type | not there: injection goes into properties, by class; among several candidates choose with `ref` |
| Hibernate (entities, session, lazy loading, HQL) | the generic DAO `TPspEntityDao` for the operations by key (the class declares the table: `@Entity`, `@Table`, `@Column` are `Mapping` or `<entity>`); a persistent private field is a `public` property (stored, not shown); an `hbm.xml` file is `<entity auto="false">` with `<id>` and `<property>`. The `Session` is the entity session, per request, behind the DAO methods (`Find`, `Query`, `Persist`, `Remove`, `Flush`, `Refresh`, `Evict`): same object for the same row, only the changed columns written with `Flush` and at the end of `InTransaction` (never by itself at the end of a request), `cascade` and `delete-orphan` on links. Not yet: criteria across links, versions, lazy loading, HQL (stages H3–H5); until then the rest is written SQL, with `MapRow` |

## Security

The method of an object is Pascal code without the limits of pages: it can open files, processes and the network, and
**it is not stopped by the page limits** (which count the statements of the script).
So: every method checks its arguments as if they came from a stranger, does not receive file
paths or SQL from the page, and does not wait without a time limit of its own.

## What is not there

- Pages do not create site objects: they use the registered ones and the ones they receive from methods.
- No access to `Response` from the object; of `Request` only the four methods listed (not the uploaded
  files nor repeated values).
- Properties of object type in the objects for the pages (in controllers and services the site file fills them); `Variant`; indexed properties; arrays as parameters; `var` and `out` parameters.
- Automatic "per session" lifetime: it is obtained with `Add` plus `GetSession`/`SetSession`.

## By hand, in `pspengine.pas`

Needed for what `pspbean` does not cover: indexed properties (`Session['n']`), objects that have to write
to the response. This is how `Request`, `Response`, `Server`, `Session`, `Application`, `DB` are made.
Three steps, all in `motore/src/main/pascal/pspengine.pas`:

1. **The class**, derived from `TPageObject` (a `TPspHostObject` of the interpreter with `Run`, the execution in
   progress: request, response, session).
2. **The members**: `HasMember(Member)` says which names exist (in lower case; for the built-in objects it is a
   list, like `RequestMembers`); `Invoke(Member, Args, IsAssignment)` executes them with a `case` on the name,
   reading the arguments from the `Args` list (`TPspValue`) and returning a `TPspValue`. `IsAssignment` is
   true when the page writes (`Oggetto.Nome := …`).
3. **The binding to the variable**, where the page's host is built, next to the others:
   `Result.AddObject('Cosa', Cosa)`.

Rules (a mistake here shows up only at run time):

- a name in the `HasMember` list without its branch in `Invoke` gives the page the error «… non c'è ancora
  in questa versione» ("… is not there yet in this version");
- the script does not see files, processes or the network: every member is added one by one;
- a test for every method and property, and a page in `tests/pagine` (covered by `server.snapshots.pas`).
