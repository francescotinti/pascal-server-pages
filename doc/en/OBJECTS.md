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
| method parameters and results | integers (`Int`…), `Int64`, `Boolean`, `string`, `Float64`, Blaise's dates (`TDate`, `TTime`, `TDateTime`, `TInstant`), the enumerated types of the units of the site (for pages: the name of the value, a text), objects of a registered class |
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

## Controllers, forms, DAOs, site file: file by file

The rest of this document is split by topic in the `objects/` folder:

| File | What is in it |
|---|---|
| [`objects/program.md`](objects/program.md) | what to know when writing controllers, interceptors and views; the dispatcher; several actions per controller; errors and 404 in one place |
| [`objects/controllers.md`](objects/controllers.md) | controllers ("Model 2", MVC) and interceptors |
| [`objects/forms-and-tables.md`](objects/forms-and-tables.md) | `TPspForm` (validators, rules declared once, the field block in views) and `TPspTable` |
| [`objects/dao.md`](objects/dao.md) | `TPspDao` and the generic DAO `TPspEntityDao`: mapping, operations by key, the session |
| [`objects/dao-mapping-and-queries.md`](objects/dao-mapping-and-queries.md) | the generic DAO continued: `public` properties, enumerations and converters, `Formula`, `Where`, query by example, associations, the query language, `TPspEntitySession`, the schema from the classes |
| [`objects/site-file.md`](objects/site-file.md) | the site file (`--context`): objects, dependencies, addresses, rules, entities |
| [`objects/authentication.md`](objects/authentication.md) | `TPspAuth`: who is logged in, second factor, tokens, OpenID Connect |
| [`objects/bottega.md`](objects/bottega.md) | how to organise a site, the reserved area `/admin`, the comparison with Spring MVC |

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
