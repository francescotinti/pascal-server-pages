# Controllers, interceptors and views

**English** · [Italiano](../../oggetti/programma.md)

Part of [`OBJECTS.md`](../OBJECTS.md).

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

## The dispatcher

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

## Several actions per controller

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

## Errors and 404 in a single place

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
