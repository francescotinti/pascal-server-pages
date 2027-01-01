# Writing `.psp` pages

**English** · [Italiano](../MANUALE.md)

A `.psp` page is an HTML file with Pascal inside it. The server translates it into a program, compiles it the
first time and runs it again on every request; if the file changes, it recompiles it by itself.

Anyone who knows classic ASP will find the same objects (`Request`, `Response`, `Server`, `Session`,
`Application`) with Pascal syntax in place of VBScript.

## The three kinds of block

```
<%! var Nome: string; I: Integer; %>          declarations: variables, types, constants, functions
<% Nome := Request.QueryString('nome'); %>    statements
<p>Ciao <%= Server.HTMLEncode(Nome) %></p>    expression: its value ends up in the page
```

- Variables declared in a `<%! %>` block are valid throughout the page and in included files.
- `<%= x %>` accepts strings, numbers and booleans and writes them **exactly as they are**.
- Inside a `<% %>` block you write to the page with `Write(x)` or `Response.Write(x)`.

## Your own types: records

Besides the objects the server makes available (`Request`, `Response`, … and those added by whoever runs the
server: classes compiled into the program, see `OBJECTS.md`), a page gives its data a shape
with records, with functions and procedures that receive them, or with classes (next section):

```
<%!
  type TPunto = record X, Y: Integer; Nome: string; end;
  function Somma(const P: TPunto): Integer; begin Result := P.X + P.Y; end;
  procedure Sposta(var P: TPunto; D: Integer); begin P.X := P.X + D; end;
  var P: TPunto; Lista: array of TPunto;
%>
<% P.X := 1; P.Y := 2; Sposta(P, 10); SetLength(Lista, 1); Lista[0] := P; %>
<%= Somma(P) %>
```

Types and functions used by several pages go in an `.inc` file and are included.

## Classes in the page

A page can declare classes and create objects.

```
<%!
  type
    TCarrello = class
      Cliente: string;
      Pezzi: Integer;
      constructor Create(const Chi: string);
      procedure Aggiungi(Quanti: Integer);
      function Vuoto: Boolean;
    end;

  constructor TCarrello.Create(const Chi: string);
  begin
    Cliente := Chi;
  end;

  procedure TCarrello.Aggiungi(Quanti: Integer);
  begin
    Pezzi := Pezzi + Quanti;
  end;

  function TCarrello.Vuoto: Boolean;
  begin
    Result := Pezzi = 0;
  end;

  var Carrello: TCarrello;
%>
<% Carrello := TCarrello.Create('Ada'); Carrello.Aggiungi(2); %>
<%= Carrello.Cliente %>: <%= Carrello.Pezzi %> pezzi
```

- The class declares the fields and the method headers; the body of each method is written afterwards, with
  `procedure Classe.Metodo`, and the header must be the same.
- An object is created with `Classe.Create(…)`. Without a declared constructor, `Create` with no arguments applies. A
  variable not yet assigned is `nil`, and using it gives an error with the line of the page.
- Inside a method, the fields and the other methods are used by name, or with `Self.`; a field hides a
  global variable with the same name.
- **An object is not copied**: `Secondo := Primo` gives two names to the same object (a record, instead, is copied).
  `=` and `<>` tell whether they are the same object.
- Objects live wherever any other value lives: variables, parameters, results, `array of TCarrello`, fields
  of a record or of another object. Two classes that refer to each other are announced with `TAltra = class;`.
- **An object lasts until the end of the page**, then the server releases it by itself. `Free` is accepted and does
  nothing; there are no destructors. A page can create at most one million objects.
- An object of the page **can be put in `Session` and in `Application`** and found again in another page
  (see below, "Objects from one page to another"). It cannot be passed to the server's other objects.
- The classes compiled into the program (models, site objects, what a controller gives to the view) are
  something else (`OBJECTS.md`); a class of the page cannot take the name of one of them.
- A class can implement one or more **interfaces** (further down, "Interfaces").
- **There are no**: class methods, overloads, indexed properties.

**Objects from one page to another.** An object is assigned to `Session` (the visitor's) or to `Application`
(everyone's) like a number or a text, and another page reads it back into a variable of its class:

```
<% Carrello.Aggiungi(2); Session['carrello'] := Carrello; %>      { one page }

<% Carrello := Session['carrello'];                               { another }
   if Carrello = nil then Carrello := TCarrello.Create('nessuno'); %>
```

The server serialises it when you assign it and deserialises it when you read it, by itself: like a session
attribute in a JSP with serialised sessions. Things to know:

- **A copy is saved**: the name of the class and the value of the fields (numbers, texts, booleans, arrays, records, other
  objects of the page). Whatever you change afterwards must be assigned again (`Session['carrello'] := Carrello`), and every read
  gives a new object. The constructor is not run again.
- **The class must be declared where all the pages that use the object can see it**: `before.psp` or an
  included file. The reader must have a class with the same name, otherwise the error says so. Methods are not
  saved: those of the reading page apply.
- If the class changes between a save and a read, a new field starts from its initial value and a
  removed one (or one that has changed type) is ignored.
- A key never written gives `nil`. For `Application`, read, change and write back between `Lock` and `Unlock`.
- You cannot store an object that contains itself (or more than 32 objects one inside the other), nor one that holds
  a server object (`TProdotto`, a query): the error names the field. Two fields that hold the same
  object come back as two distinct objects.
- The cap of every session applies (64 kB), and with `--sessions` the object survives a restart.
- **Only a page reads it back.** Compiled code (controllers, models, site objects) does not know the
  classes of the pages: if it reads that key it gets an error. What a controller has to read or decide
  (the cart of a shop) is better kept in a compiled class.

A class can **extend another**: it takes its fields and methods, adds more, and redefines those that the
base has declared `virtual`.

```
<%!
  type
    TFigura = class
      Nome: string;
      constructor Create(const Come: string);
      function Area: Double; virtual; abstract;
      function Descrizione: string;
    end;

    TRettangolo = class(TFigura)
      Base, Altezza: Double;
      constructor Create(Larga, Alta: Double);
      function Area: Double; override;
    end;

  constructor TFigura.Create(const Come: string);
  begin
    Nome := Come;
  end;

  function TFigura.Descrizione: string;
  begin
    Result := Nome + ' di area ' + FormatFloat('0.00', Area);
  end;

  constructor TRettangolo.Create(Larga, Alta: Double);
  begin
    inherited Create('rettangolo');
    Base := Larga;
    Altezza := Alta;
  end;

  function TRettangolo.Area: Double;
  begin
    Result := Base * Altezza;
  end;

  var Figura: TFigura;
%>
<% Figura := TRettangolo.Create(2, 3.5); %>
<%= Figura.Descrizione %>
```

- `virtual;` in the base and `override;` in the extending class: the method of the class **of the object** applies,
  even if the variable is of the base type and even when the caller is a method of the base (above,
  `Descrizione` uses the rectangle's `Area`). The header must be the same. The two words are written
  only inside the class, not where the body is written.
- A method redeclared **without** `override` hides the one of the base: the type of the variable applies.
- `virtual; abstract;` declares a method without a body, to be redefined; calling it on an object that has not
  redefined it is a runtime error.
- `inherited Metodo(…)` calls the method of the base on the same object; `inherited;` alone calls the one
  with the same name and the same arguments (and does nothing if the base does not have it). The constructor of the base
  is called this way, from the constructor.
- Where an object of the base is needed, one of a class that extends it will do (variables, parameters, arrays).
  The other way round, `Rettangolo := Figura` succeeds only if the object really is a rectangle, otherwise it is a
  runtime error; `Figura is TRettangolo` asks first. `as` and the type cast `TRettangolo(Figura)`
  are not available.
- `TNuova = class(TBase);` declares a class identical to the base, with another name.

A whole site that uses classes in its views is `examples/bottega`: in `views/before.psp` the form
fields are a class `TCampo` with two classes that extend it, and every view writes
`TCampoTesto.Create('nome', 'Nome', 'text').Scrivi`. There the page of a product also shows the "Visti di
recente" (recently viewed): a `TVisti` object kept in `Session`, as explained above.

**Visibility and properties.** Inside the class, `private`, `protected` and `public` open a section; with
nothing, the members are public.

```
<%!
  type
    TConto = class
    private
      FSaldo: Double;
      FNome: string;
      procedure ScriviNome(const Nuovo: string);
    public
      function Versa(Quanto: Double): Boolean;
      property Saldo: Double read FSaldo;
      property Nome: string read FNome write ScriviNome;
    end;
%>
```

- `private`: the member is used only in the methods of that class. `protected`: also in the methods of the classes
  that extend it. Using it elsewhere is a compile error, with line and column.
- `property Nome: Tipo read … write …;` gives a public name to a piece of data: after `read` comes a field of the same
  type or a function without parameters, after `write` a field or a procedure with a single parameter. Without
  `write` the property is read-only (above, the balance changes only with `Versa`).
- Whoever uses the object writes `Conto.Nome := 'Ada'` and `Conto.Saldo` as for a field; if there is a method behind it,
  it is called, and if it is `virtual` the one of the object's class applies.

**Interfaces.** An interface says what an object can do, without saying how: it is a list of procedure and
function headers. The classes that implement it need have nothing else in common, and a variable of the
interface type holds an object of any of them.

```
<%!
  type
    IVoce = interface
      function Titolo: string;
      function Importo: Double;
    end;

    TArticolo = class(IVoce)
      Nome: string;
      Prezzo: Double;
      function Titolo: string;
      function Importo: Double;
    end;

    TSpedizione = class(IVoce)
      Chili: Integer;
      function Titolo: string;
      function Importo: Double;
    end;

  { … the method bodies … }

  var Conto: array of IVoce; Giro: Integer;
%>
<% for Giro := 0 to Length(Conto) - 1 do begin %>
<%= Conto[Giro].Titolo %>: <%= FormatFloat('0.00', Conto[Giro].Importo) %>
<% end; %>
```

- The class names the interfaces after `class(`: `class(IVoce)`, `class(TBase, IVoce, IAltra)`. The class
  to extend, if any, is only one and comes first.
- The class must have **every method** of the interface, `public` and with the same header; it may also
  have inherited it, or declare it `abstract` and leave it to those that extend it. If one is missing, the
  compile error says which, at the line where the class names the interface.
- A class that extends another also implements its interfaces, without repeating them.
- An interface can extend another: `IScontabile = interface(IVoce)`.
- The interface type is used wherever a class is: variables, parameters, results, fields, arrays.
  From there only the methods of the interface can be called; the method of the **object's** class always applies.
- `Voce is IScontabile` tells whether the object implements that interface; if so, it can be assigned to a
  variable of that type (`Scontabile := Voce`) or of its class. An object that does not implement it gives an
  error with the line of the page.
- An interface cannot be created (`IVoce.Create` is an error) and has neither fields nor properties.
- A field of an interface type is stored in `Session` like the others: the object comes back with its class.

## Four rules that avoid almost every error

1. **Every statement ends with `;`**, even the last one before `%>`.
2. **An `if`, `for` or `while` that encloses HTML needs `begin … end`:**

   ```
   <% if Voti > 5 then begin %>
     <p>Promosso</p>
   <% end else begin %>
     <p>Rimandato</p>
   <% end; %>
   ```
3. **Everything that comes from the user is written with `Server.HTMLEncode`.** `<%= %>` encodes nothing: writing
   `<%= Request.QueryString('q') %>` lets anyone inject HTML and JavaScript into the page.
4. **`/` between two integers is integer division** (`5 / 2` gives 2). For a real result you need a real operand:
   `5.0 / 2`, or a `Double` variable.

Other things to know: the first `%>` closes the block even if it is inside a string; real numbers to be
passed to the server's functions are `Double`.

## Including one file in another

```
<!--#include file="parti/testa.inc"-->       path relative to the file that contains the directive
<!--#include virtual="/parti/piede.inc"-->   path relative to the root of the site
```

The included file is treated as if its text were in place of the directive: it can contain HTML, blocks
and other inclusions (up to 16 levels). It must be under the root of the site. An `.inc` file is never served
directly to the browser. Errors point to the included file, with line and column.

## The objects

In ASP you write `Request.QueryString("x")`; here `Request.QueryString('x')`. Where ASP uses parentheses to
read **and write** (`Session("x") = 1`), here you use square brackets: `Session['x'] := '1'`.

### Request — what comes in

| | |
|---|---|
| `Request.Id` | the identifier of this request: the same one that is in the server's logs and in the `X-Request-Id` header of the response (to show on an error page: "tell us this code") |
| `Request.QueryString('n')` | URL parameter (`?n=…`) |
| `Request.Form('n')` | field of a form sent with POST; or field of a JSON body (below) |
| `Request['n']` | first the URL, then the form |
| `Request.Cookies('n')` | cookie |
| `Request.QueryCount('n')`, `Request.QueryItem('n', i)` | repeated parameters (`?c=1&c=2`): how many there are and the i-th, from 1 |
| `Request.FormCount('n')`, `Request.FormItem('n', i)` | the same for the form |
| `Request.ServerVariables('n')` | `REQUEST_METHOD`, `QUERY_STRING`, `URL`, `PATH_INFO`, `REMOTE_ADDR`, and every header as `HTTP_USER_AGENT` |

**JSON body.** A request with `Content-Type: application/json` whose body is an object is read like a form:
`{"nome": "Ada", "quanti": 3, "attivo": true}` gives `Request.Form('nome')` = `Ada`, `quanti` = `3`,
`attivo` = `true`. A `null` field is like a missing field; a list or an object inside arrive as compact JSON
text (`[1,2]`). A body that is not valid JSON, or is not an object, gets **400** and the page does not
start. To whoever speaks JSON the server's errors (400, 404, 405, 500) come back in JSON:
`{"status":404,"title":"Not Found","detail":"/address"}`. The form token applies here too: it goes in the `token` field of the body.

A missing parameter is `''`. A value that reaches the page is always valid UTF-8 without the zero character: a request that
carries anything else gets **400** and the page does not start (the contents of an uploaded file, instead, are what they are).

### Response — what goes out

| | |
|---|---|
| `Response.Write(x)` | writes to the page |
| `Response.Redirect('altra.psp')` | sends the browser elsewhere and ends the page |
| `Response.RedirectPermanent('/nuovo')` | the same, but for good (301): see "URLs made from the name" |
| `Response.Finish` | ends the page, sending what has been written (in ASP: `Response.End`) |
| `Response.Clear` | throws away what has been written so far |
| `Response.Status := '404 Not Found'` | status code |
| `Response.ContentType := 'text/plain; charset=utf-8'` | content type |
| `Response.AddHeader('X-Nome', 'valore')` | header; a security one that the server sets by itself (`X-Frame-Options`, `Referrer-Policy`, `Cross-Origin-Opener-Policy`, `Content-Security-Policy`) chosen here replaces the server's |
| `Response.Expires := 10` | the browser may keep the page for 10 minutes; `0` = never |
| `Response.Cookies['n'] := 'v'` | cookie that lasts as long as the browser stays open |
| `Response.SetCookie('n', 'v', 30, True)` | 30-day cookie; the last parameter hides it from JavaScript |

The value of a cookie cannot contain spaces, commas or semicolons: for free text use
`Server.URLEncode` and, when reading, `Server.URLDecode`.

### Server

| | |
|---|---|
| `Server.HTMLEncode(s)` | makes `<`, `>`, `&`, `"`, `'` harmless |
| `Server.URLEncode(s)`, `Server.URLDecode(s)` | for composing and reading URLs |
| `Server.SendMail(a, oggetto, testo)` | sends a mail message, see "Sending mail" |
| `Server.MailHtml(html)`, `MailReplyTo(a)`, `MailCc(a)`, `MailBcc(a)`, `MailAttach(nome, tipo, contenuto)`, `MailAttachUpload(nome)` | prepare the next `SendMail`: HTML version, whom to reply to, copies, attachments |
| `Server.MailEnabled` | true if the server has mail configured |
| `Server.PublicUrl` | what the site is called from outside (`https://negozio.example`, without a trailing slash), or `''` if whoever starts the server has not said so (`--public-url`): for absolute links in mail, the sitemap, `rel="canonical"`. Do not use the `Host` of the request: the visitor writes it |
| `Server.Asset('stile.css')` | the address of a file of the site with its version at the end (`stile.css?v=…`): as long as the file does not change the browser keeps it for a year without asking again, and when it changes the address is another one. For stylesheets, scripts and fixed images: `<link rel="stylesheet" href="<%= Server.Asset('stile.css') %>">`. An error if it is not a file the site serves |
| `Server.RandomToken` | a random secret of 64 hexadecimal digits, different every time: for a link that is valid once (password recovery, confirmation of an address) |
| `Server.TokenHash(token)` | the hash with which to store that token in the database in its place (SHA-256, 64 hexadecimal digits): whoever reads the database cannot use the links that are still valid. It is not for passwords: for those there is `PasswordHash` |
| `Server.Route(modello, pagina)` | only in `global.psp`, see "URLs with parameters" |

### Session — data of one visitor

| | |
|---|---|
| `Session['n']` | value (string), read and write |
| `Session.Abandon` | closes the session |
| `Session.Timeout := 30` | minutes of inactivity before expiry (default 20) |
| `Session.SessionID` | identifier |
| `Session.CsrfToken`, `Session.CheckCsrf(v)` | protection of forms, see below (they do not open a session) |
| `Session.OnceToken`, `Session.CheckOnce(v)` | a form that cannot be sent twice, see below (`OnceToken` opens the session) |
| `Session.Regenerate` | new identifier, same data: to be called after a successful login |

The session is created at the first write. Values can be strings, integers, reals or booleans, and
come back with their type: `Session['visite'] := Session['visite'] + 1`. A value never written is the empty
string: before calculating with it, initialise it (or read it with `StrToIntDef(Session['x'], 0)`).

### Log — lines in the server's logs

```
<%
  Log.Info('ordine ' + Codice + ' ricevuto');
  Log.Warn('pagamento rifiutato: ' + Motivo);
  if Log.Enabled('debug') then
    Log.Debug('carrello: ' + Riepilogo());     { the text is composed only if someone reads it }
%>
```

| | |
|---|---|
| `Log.Trace(s)`, `Log.Debug(s)`, `Log.Info(s)`, `Log.Warn(s)`, `Log.Error(s)` | a line in the logs, at that level |
| `Log.Enabled('debug')` | true if a line at that level would be written (`trace`, `debug`, `info`, `warn`, `error`) |

Where the lines go and from which level is decided by whoever starts the server, not by the page: with
nothing else they go to the program's output from `info` up (`--quiet`: from `warn`); with `--log-config` a
file says everything (`TECHNICAL.md`, "Logs"). Each page has its own logger, named after its path:
`/admin/ordini.psp` writes as `page.admin.ordini` (the view of a controller as `view.…`), so in the log
configuration file the level of one page or of one folder can be raised or lowered
(`logger.x.name = page.admin`, `logger.x.level = debug`). Every line carries the identifier of the request
(`Request.Id`).

- Do not write passwords, tokens, card numbers, or more personal data than necessary to the logs: logs are
  kept, and whoever administers the server reads them.
- Line breaks and control characters in the text become `?`: a line stays a line, even if the text comes
  from a visitor.
- A page writes at most 1000 lines per request (then a warning, and the others are discarded) and a text
  over 8192 bytes is cut.
- `Log` is a name already taken: a variable `Log` in a page gives "Duplicate identifier".

### Application — data shared by everyone

```
<%
  Application.Lock;
  Application['visite'] := IntToStr(StrToIntDef(Application['visite'], 0) + 1);
  Application.Unlock;
%>
```

`Lock` and `Unlock` are needed when you read a value and write it back: without them, two simultaneous requests
tread on each other's toes. If the page ends or fails while holding the lock, the server releases it.

## Uploading files

```
<form method="post" enctype="multipart/form-data">
  <input type="hidden" name="token" value="<%= Session.CsrfToken %>">
  <input type="file" name="allegato">
</form>
```

```
<%! var I: Integer; Nome: string; %>
<%
  for I := 1 to Request.FileCount do
  begin
    Nome := Request.SafeFileName(I);
    if (Nome <> '') and Request.SaveFile(I, Nome) then
      Write('Salvato ' + Server.HTMLEncode(Nome));
  end;
%>
```

| | |
|---|---|
| `Request.FileCount` | how many files have arrived |
| `Request.FileField(i)` | name of the form field |
| `Request.FileName(i)` | name given by the browser: it is user text, it must be encoded and not used as a file name |
| `Request.SafeFileName(i)` | the same name reduced to letters, digits, `.`, `-`, `_`; it can be empty |
| `Request.FileType(i)`, `Request.FileSize(i)` | type declared by the browser (do not trust it) and size in bytes |
| `Request.SaveFile(i, 'nome')` | saves; false if that name already exists |
| `Request.FileKind(i)` | the **real** type, from the first bytes of the file: `image/jpeg`, `image/png`, `image/gif`, `image/webp`, `application/pdf`, `application/zip`; empty for everything else. `FileType` is only what the browser declares: do not trust it |
| `Request.FileImageWidth(i)`, `Request.FileImageHeight(i)` | the dimensions of the image as it is seen; 0 if it is not an image |
| `Request.SaveImageCropped(i, 'nome.jpg', larghezza, altezza)` | like `SaveImage`, but the result has exactly that aspect ratio: it fills the box and crops at the centre what is left over (thumbnails all the same) |
| `Server.ResizeUpload('originale.jpg', 'nome.jpg', larghezza, altezza)`, `Server.ResizeUploadCropped(...)` | the same two reductions starting from a file already saved: to redo the sizes of a photo from its original |
| `Server.UploadKind('nome')`, `Server.UploadImageWidth('nome')`, `Server.UploadImageHeight('nome')` | real type and dimensions of a file already saved |
| `Request.SaveImage(i, 'nome.jpg', larghezza, altezza)` | saves the image reduced so that it fits within those dimensions (never enlarged), as JPEG or PNG according to the extension of the name; false if the name exists, if it is not a readable image or if it is too large |

| `Server.UploadExists('nome')` | true if that file has been saved |
| `Server.DeleteUpload('nome')` | removes it; false if it was not there |
| `Server.UploadCount`, `Server.UploadName(i)` | how many files there are and the name of the i-th (from 1, in name order, upper case before lower case; at most 10000) |
| `Response.SendFile('nome')` | sends the file to the browser and ends the page; to whoever already holds the same copy it answers 304, without sending it again |

Files arrive in the order in which the form sends them. An empty file is a file (of zero bytes); a file field
left empty does not count. A form that arrives incomplete gets a 400 without the page being run.

Files end up in the folder chosen by whoever administers the server (`--uploads`), outside the site: a page
cannot decide where to write, nor overwrite. To show a file or have it downloaded you need a page that
sends it, and that decides who may have it:

```
<%
  if Session['utente'] = '' then Response.Redirect('accedi.psp');
  if Server.UploadExists(Request.QueryString('nome')) then
    Response.SendFile(Request.QueryString('nome'));
  Response.Status := '404 Not Found';
%>
```

Then `<img src="file.psp?nome=foto.jpg">`. Images, PDF, text, audio and video are shown; every other
type is offered as a download. There is no list of the files: the saved names must be kept in the
database. The name cannot end in
`.psp` or `.inc`. Complete example: `www/carica.psp`.

## Reading and writing data

Databases are defined by whoever administers the server, giving each one a name; the page uses that name and
does not know (nor does it need to know) where the database is:

    --db=messaggi=/var/lib/psp/messaggi.sqlite              SQLite, a file
    --db=negozio=postgres://psp:parola@127.0.0.1:5432/negozio    PostgreSQL
    --db=clienti=mysql://psp:parola@127.0.0.1:3306/clienti       MySQL or MariaDB

**The password must not be written on the command line** outside of tests: there, anyone with
access to the machine can read it (`ps`), and the server warns about it. In production use one of these two ways:

- the address in the `[db]` section of the configuration file (`--config`), kept with `600` permissions;
- the address without a password (`postgres://psp@host/base`) and the password in the environment variable
  `PSP_DB_<NOME>_PASSWORD` (for `negozio`: `PSP_DB_NEGOZIO_PASSWORD`).

At the end of the address you can ask for a Unix socket (`?socket=/var/run/postgresql` for PostgreSQL, the socket
file for MySQL) or for encryption (`?tls=require`, or `?tls=verify&ca=/etc/psp/ca.pem` to also check
who is answering).

The SQL is that of the chosen engine: pages are not translated from one dialect to another.

```
<%
  DB.Prepare('messaggi', 'select autore, testo from messaggi where autore = :chi order by id desc');
  DB.Param('chi', Request.QueryString('autore'));
  while not DB.EOF do
  begin
%>
  <li><%= Server.HTMLEncode(DB.Field('autore')) %>: <%= Server.HTMLEncode(DB.Field('testo')) %></li>
<%
    DB.Next;
  end;
%>
```

```
<%
  DB.Prepare('messaggi', 'insert into messaggi (autore, testo) values (:autore, :testo)');
  DB.Param('autore', Request.Form('autore'));
  DB.Param('testo', Request.Form('testo'));
  DB.Execute;
%>
```

| | |
|---|---|
| `DB.Prepare('base', sql)` | prepares a statement; closes the previous one |
| `DB.Param('nome', valore)` | value of `:nome`: string, integer, real, boolean (saved as 0/1), `TDate`, `TTime`, `TDateTime` |
| `DB.ParamNull('nome')` | `:nome` is NULL |
| `DB.Execute` | runs insert, update, delete…; returns how many rows it affected |
| `DB.EOF`, `DB.Next` | step through the rows of a select (the first call runs it) |
| `DB.Field('col')`, `DB.FieldInt('col')`, `DB.FieldFloat('col')` | value of the column in the current row |
| `DB.FieldDate('col')`, `DB.FieldTime('col')`, `DB.FieldDateTime('col')`, `DB.FieldInstant('col')` | the column as `TDate`, `TTime`, `TDateTime`, `TInstant` (see "Dates and times") |
| `DB.FieldIsNull('col')` | true if the column is NULL (`Field` would give `''`) |
| `DB.FieldCount`, `DB.FieldName(i)` | columns of the result, from 1 |
| `DB.BeginTransaction('base')`, `DB.Commit('base')`, `DB.Rollback('base')` | several statements that take effect all together or not at all |
| `DB.LastId('base')` | the identifier generated by the last `insert` of this page |
| `DB.Query('base', sql)` | another statement, independent of the one of `DB.Prepare`: see below |

Three things to know:

- **Values are always passed with `:nome` and `DB.Param`.** An SQL statement that contains a single quote (`'`) is
  rejected: writing `'… where nome = ''' + x + ''''` is not possible, and this is deliberate.
- **What is read back from the database is still user text**: it must be written with `Server.HTMLEncode`.
- A transaction that is open and not committed is rolled back when the page ends, even because of an error.

- With PostgreSQL and MySQL the connection stays open and serves other pages: do not leave settings
  (`SET …`) or temporary tables in it counting on them to disappear.
- A statement that lasts more than 5 seconds is interrupted (on Oracle's MySQL only
  `select` statements): the page gets an error and, if it was in a transaction, nothing remains written.

- **`DB.Prepare` closes the previous statement.** To query or write the database while stepping through the
  rows of another select, use `DB.Query`, which returns an object with the same methods as `DB`
  (`Param`, `ParamNull`, `Execute`, `EOF`, `Next`, `Field…`) plus `Close`:

  ```
  <%! var q: TPspQuery; %>
  <%
    DB.Prepare('negozio', 'select id, nome from categorie order by nome');
    while not DB.EOF do
    begin
      q := DB.Query('negozio', 'select count(*) as n from prodotti where categoria_id = :c');
      q.Param('c', DB.FieldInt('id'));
      Write(Server.HTMLEncode(DB.Field('nome')) + ': ' + q.Field('n') + '<br>');
      q.Close;
      DB.Next;
    end;
  %>
  ```

  `Close` must be called when the statement is no longer needed (inside a loop, on every iteration): at most
  32 can remain open. It is not needed after `Execute`, nor at the end of the page. The same rules as for `DB.Prepare` apply
  (no single quotes), and the same transaction of the page.
- `DB.LastId` applies to the `insert` statements made by the same page; with PostgreSQL it is an error to ask for it before
  an `insert` that generates an identifier.
- The connection to the database is not new for every page: the server keeps it and gives it to the next page.
  What a page leaves on the connection (a `PRAGMA`, a temporary table) is found by whoever comes next: a page
  should not count on a clean connection, nor leave anything behind.

Complete examples: `www/messaggi.psp`; a whole site in `examples/emporio`.

## Code at site start-up

If there is a `global.psp` file in the root, the server runs it once only, before accepting requests.
It is used to prepare what the pages expect to find:

```
<%
  Application['visite'] := 0;
  DB.Prepare('messaggi', 'create table if not exists messaggi (id integer primary key, testo text)');
  DB.Execute;
%>
```

No visitor can request it, and what it writes goes nowhere. If it contains an error the
server does not start, and says so.

### Tables: migrations are better

For tables there is a better way than `create table if not exists` in `global.psp`, which can create but not
change: a folder of numbered SQL files, outside the root, which the server applies at start-up, once and in
the order of the numbers (`--migrations=messaggi=FOLDER`, where `messaggi` is the name of the database; a
site with a site file declares it there: `<migrations db="messaggi" path="migrazioni"/>`).

    migrazioni/001_messaggi.sql      create table messaggi (id integer primary key, testo text);
    migrazioni/002_autore.sql        alter table messaggi add column autore text not null default '';

Every schema change is a new file at the end: a file already applied is not modified (the server notices and
does not start). A file is plain SQL, several statements separated by semicolons, run all together or not at
all; quoted texts are written normally here. If a file fails the server does not start and tells the file and
the line. `--migrate-status` tells where the database stands without touching it. When `global.psp` runs
the migrations are already applied. Details are in `TECHNICAL.md`, "Migrations".

Where SQL is not enough (a value computed with a function, a date counted from today) the migration is
written in Pascal: a `.psp` file in the same folder and in the same numbering.

    migrazioni/003_sigle.psp
    <%
      DB.Prepare('messaggi', 'select id, autore from messaggi');
      while not DB.EOF do
      begin
        Sigla := DB.Query('messaggi', 'update messaggi set sigla = :s where id = :id');
        Sigla.Param('s', UpperCase(DB.Field('autore')));
        Sigla.Param('id', DB.FieldInt('id'));
        Sigla.Execute;
        DB.Next;
      end;
    %>

(`Sigla: TPspQuery` is declared in a `<%! %>` block.) What holds for `global.psp` holds here: no visitor,
no response. In addition, the transaction belongs to the server: `DB.BeginTransaction`, `DB.Commit` and
`DB.Rollback` are not used here; if the page ends well everything is committed together, if it fails
nothing is left.

## URLs with parameters

In `global.psp` you can give pages addresses without `.psp` and without `?`:

```
<%
  Server.Route('/prodotto/{id}', '/prodotto.psp');
  Server.Route('/blog/{anno}/{titolo}', '/articolo.psp');
%>
```

`/prodotto/42` runs `prodotto.psp`, which reads the parameter with `Request.QueryString('id')`, as if
the address were `prodotto.psp?id=42` (which keeps working). Things to know:

- a real file at that address takes precedence; among the patterns, the first one defined wins;
- a `{nome}` matches a single, non-empty segment; the value arrives already decoded (`caff%C3%A8` → `caffè`) and
  is user text like any other parameter; if the visitor adds `?id=…` the one from the address wins;
- the page must exist, otherwise the server does not start; addresses are defined only in `global.psp`
  (at most 200) and change only by restarting the server;
- at `/prodotto/42` relative links (`stile.css`, `carrello.psp`) point inside `/prodotto/`: it is best to
  put `<base href="/">` in the head or to write them from the root (`/stile.css`).

### URLs made from the name, for search engines

To have `/giardino/cesoie-da-potatura` instead of `/prodotto/24`, URLs with parameters and
two functions are enough:

- `UrlSlug('Cesoie da potatura')` gives `cesoie-da-potatura`: lower case, accented letters reduced to the base
  letter (`Caffè` → `caffe`), everything else a hyphen, at most 80 characters. It must be computed **when the
  row is inserted** and saved in the database in a column with a unique index, not recomputed on every page:
  that way the product is looked up by that column. Two names can give the same result (you add the
  number) and a name without Latin letters gives `''`. If the name changes later, the saved address stays as it is:
  for search engines that is a good thing; whoever wants to change it must redirect from the old one to the new one.
- `Response.RedirectPermanent(indirizzo)` is like `Response.Redirect` but answers 301: it tells search
  engines that the old address is replaced by the new one.

```
<% { global.psp: the most specific patterns first, the generic one last }
  Server.Route('/prodotto/{id}', '/prodotto.psp');
  Server.Route('/{cat}/{slug}', '/prodotto.psp');
%>
```

The page looks up the product by `cat` and `slug`; if it was called with the number, it looks it up by number and
redirects with `Response.RedirectPermanent` to the official address; if it does not find it, it answers
`Response.Status := '404 Not Found'`. In the head it is best to declare the official address with
`<link rel="canonical" href="…">`. A generic pattern such as `/{cat}/{slug}` captures every two-segment
address that is not a file: it is up to the page to answer 404 for those it does not know. Complete example:
`examples/emporio` (`global.psp`, `prodotto.psp`).

## Pages as views of a controller

A site can also be built in layers (MVC): Pascal classes compiled into the program (the *controllers*)
read the request and query the database, and the pages only show the objects they receive. The pages
are then *views* and live in a folder outside the root of the site, given to the server with
`--views=CARTELLA`: the browser cannot request them, only a controller shows them. A view is a page
like the others; by convention it uses neither `DB` nor `Request`, only the site objects. For views, the
`before.psp` and the inclusions of the views folder apply, not those of the root. How controllers are
written: `OBJECTS.md`; example: `examples/bottega`.

It also applies without `--views`: in the root, **whatever begins with `_` cannot be requested from the browser**,
but it can be included and a controller can show it.

## Code common to all pages

If there is a `before.psp` file in the root, the server puts it at the top of every page, as if each one
began with `<!--#include virtual="/before.psp"-->`. Its declarations (`<%! … %>`) are therefore
available everywhere, and its code runs before that of the page: it can check that the visitor
has logged in and, if not, send them elsewhere with `Response.Redirect` (the page then does not run).

```
<%!
function Html(const Testo: string): string;
begin
  Result := Server.HTMLEncode(Testo);
end;
%><%
  if (Session['utente'] = '') and (Request.ServerVariables('PATH_INFO') <> '/entra.psp') then
    Response.Redirect('/entra.psp');
%>
```

Beware:

- **an error in `before.psp` is an error of every page**, including `404.psp` and `500.psp`: the visitor
  sees the server's generic error. After every change it is best to open a page straight away; better to keep
  few things in it, and simple ones;
- it also applies to the error pages: a `Response.Redirect` written there also fires on a non-existent
  address, unless it is excluded;
- it does not apply to `global.psp`, which runs without a visitor;
- whatever it writes outside the blocks (even a line break) comes out at the top of every page: close one block and
  open the next on the same line (`%><%`);
- no visitor can request it.

## Sending mail

```
<%
  if Server.MailEnabled then
    if not Server.SendMail(Email, 'Ordine ricevuto', 'Grazie, il tuo ordine è il n. ' + Codice) then
      Write('Non siamo riusciti a mandarti la conferma.');
%>
```

`Server.SendMail(destinatario, oggetto, testo)` sends a text message (UTF-8) to one address,
from the sender chosen by whoever starts the server (`--mail-from`). It returns false if delivery fails: the
page carries on and decides what to do. These, instead, are page errors: mail not configured (that is what
`Server.MailEnabled` is for), a recipient that is not a single, well-formed address, a subject that is empty, has a line break
or exceeds 200 bytes, a text over 256 KB, more than 5 messages in the same page. An address written by the
visitor can be passed as it is: if it contains anything besides an address it is rejected.

A public form that sends mail to an address chosen by the visitor can be used to pester
others: it must be protected with the form token and, if needed, with a per-visitor limit kept in the session.

### HTML, copies and attachments

What a message has beyond its text is **prepared before** `SendMail`, and holds for that message only
(delivered or not): the next `SendMail` starts again from a plain-text message.

```
<%
  Server.MailHtml('<p>Grazie, il tuo ordine è il n. <b>' + Server.HTMLEncode(Codice) + '</b>.</p>');
  Server.MailReplyTo('assistenza@example.org');
  Server.MailBcc('archivio@example.org');
  Server.MailAttach('ordine-' + Codice + '.csv', 'text/csv', Righe);
  Server.MailAttachUpload('condizioni.pdf');
  Server.SendMail(Email, 'Ordine ricevuto', 'Grazie, il tuo ordine è il n. ' + Codice);
%>
```

| Method | What it prepares |
|---|---|
| `Server.MailHtml(html)` | the HTML version, beside the text of `SendMail`: the reader sees one or the other, depending on their program. The text must be written all the same, and well: some read only that |
| `Server.MailReplyTo(indirizzo)` | where the reader's reply goes, if not to the sender of the site |
| `Server.MailCc(indirizzo)`, `Server.MailBcc(indirizzo)` | a copy, and a hidden copy (the others do not see it); one call per address, at most 10 in all |
| `Server.MailAttach(nome, tipo, contenuto)` | an attachment made by the page: the name the reader will see, the type (`'text/csv'`, `'application/pdf'`; `''` = from the extension of the name), the content |
| `Server.MailAttachUpload(nome)` | a file of the uploads folder (`--uploads`), under its name |

At most 5 attachments and 10 MB in all per message; the HTML at most 256 KB, like the text. An address
that is not an address, an attachment name with a slash or a line break, a file that is not there are
errors of the page, as for `SendMail`. To remember:

- **in the HTML, values go through `Server.HTMLEncode`**, as in a page: what the visitor wrote (a name,
  a note) would otherwise end up as HTML in the reader's mail;
- images inside the HTML are not attached "inline": they are put with an absolute address
  (`Server.PublicUrl`), and many mail programs show them only if the reader asks;
- an address chosen by the visitor **must not be put in copy** without the limits above: every copy is
  one more letter leaving in the name of the site;
- a relay can refuse a message too large for it: the page receives false and the reason is in the logs.

Where the mail goes is decided by whoever starts the server, not by the page: a folder, the relay of the
machine, or a mail provider reached over TLS with user and password (`--mail`, `--mail-ca`,
`--mail-password-file`: `TECHNICAL.md`, "Mail"). If the relay refuses, the page receives false and the
reason is in the logs of the server.

## Safe forms

Every form that changes something carries a hidden field with the session token, and the page that receives it
checks it:

```
<form method="post" action="salva.psp">
  <input type="hidden" name="token" value="<%= Session.CsrfToken %>">
  …
</form>
```

```
<%
  if not Session.CheckCsrf(Request.Form('token')) then
  begin
    Response.Status := '403 Forbidden';
    Response.Finish;
  end;
%>
```

Without this check, a page of another site can make the browser of one of your users submit the form.

`Session.CsrfToken` does not open a session: to whoever does not have one it gives a token tied to a cookie (`PSPCSRF`),
which takes up no memory on the server. A form can therefore be in a public page visited by anyone.
Two things to know: after a restart of the
server, the forms opened by those who did not have a session must be reloaded; a form shown before the
session was created remains valid afterwards too.

### A form that is not sent twice

A double click on "Confirm", or the "back" button followed by another submission, repeat the same request: two
orders instead of one. `Session.OnceToken` gives a new token each time you ask for it; `Session.CheckOnce(v)` is
true the first time it receives it and never again, even if the two submissions arrive together.

```
<form method="post" action="ordina.psp">
  <input type="hidden" name="token" value="<%= Session.CsrfToken %>">
  <input type="hidden" name="once" value="<%= Session.OnceToken %>">
  …
</form>
```

```
<%
  if not Session.CheckOnce(Request.Form('once')) then
  begin
    Response.Redirect('ordini.psp');   { already received: show the outcome, do not redo it }
    Response.Finish;
  end;
%>
```

It does not replace `CheckCsrf`: use both. `OnceToken` opens a session (the token lives there), so it belongs
in forms that do something that must not be repeated, not in every page. A session keeps sixteen of them:
whoever opens a seventeenth form without sending the others finds the oldest expired. If the form comes back
with an error (a wrong field), the token is already used: when showing it again, ask for another one.

## Dates and times

Dates are those of Blaise (unit `DateUtils`): five distinct types, made of integers, each with a single
meaning. There is no date as a real number.

| Type | What it is | Fields | Methods |
|---|---|---|---|
| `TDate` | a calendar day, with no time | `Year`, `Month`, `Day` | `DayOfWeek` (1 = Monday … 7 = Sunday), `IsLeapYear`, `DaysInMonth`, `ToString` (`2026-12-19`) |
| `TTime` | a time of day | `Hour`, `Minute`, `Second`, `Nanosecond` | `ToString` (`18:05:00`), `ToStringNano` |
| `TDateTime` | day and time, with no time zone | `Date` (a `TDate`), `Time` (a `TTime`) | `ToString` (`2026-12-19T18:05:00`) |
| `TInstant` | an exact point in time, in universal time | `Nanoseconds` (since 1970) | `ToUtcDateTime`, `ToLocalDateTime(offset)`, `ToUnixSeconds`, `ToUnixMillis`, `ToString` (`2026-12-19T17:05:00Z`), `ToStringOffset(offset)`, `Subtract(other)` (a duration), `AddDuration(d)`, `SubtractDuration(d)`, `IsAfter(other)`, `IsBefore(other)`, `Equals(other)` |
| `TDuration` | a span of time, possibly negative | `Nanoseconds` | `TotalSeconds`, `TotalMilliseconds`, `TotalMinutes`, `TotalHours`, `TotalDays`, `IsNegative`, `Abs`, `ToString` (`PT3H25M10S`) |
| `TTimeZoneOffset` | the distance from universal time | `TotalSeconds` | `Hours`, `Minutes`, `ToString` (`+01:00`, `Z`) |

```
<%! var Oggi, Scadenza: TDate; Adesso: TDateTime; %>
<%
  Adesso := LocalNow(SystemOffset());          { the server's day and time }
  Oggi := Adesso.Date;
  Scadenza := DateAddDays(Oggi, 30);
  Scadenza.Day := 1;                           { fields can be assigned; Oggi does not change }
%>
<p>Oggi è il <%= FormatDateTime('dd"/"mm"/"yyyy', Oggi) %>, sono le <%= Adesso.Time.ToString() %>.</p>
<% if DateBefore(Oggi, Scadenza) then begin %><p>Scade il <%= Scadenza.ToString() %>.</p><% end; %>
```

- **Building:** `MakeDate(year, month, day)`, `MakeTime(hours, minutes, seconds)`, `MakeTimeNano`,
  `MakeDateTime(date, time)`, `MakeInstantUtc(date, time)`, `MakeInstantLocal(date, time, offset)`,
  `MakeInstantUnix(seconds)`, `MakeInstantUnixMillis`, `MakeDurationSeconds`, `MakeDurationMillis`,
  `MakeDurationNanos`, `MakeOffset(hours, minutes)`.
- **Now:** `InstantNow` (the instant), `LocalNow(offset)` (day and time at that offset), `SystemOffset` (the
  server's offset). Today: `LocalNow(SystemOffset()).Date`.
- **Reading a text** (ISO 8601 only): `ParseDate('2026-12-19')`, `ParseTime('18:05:00')`,
  `ParseDateTime('2026-12-19T18:05:00')`, `ParseInstant('2026-12-19T18:05:00+01:00')`, `ParseDuration('PT90M')`,
  `ParseOffset('+01:00')`. A text that does not have that form is a page error (catch it with
  `try … except`). **They do not check that the date exists**: `ParseDate('2026-02-30')` and
  `MakeDate(2026, 2, 30)` give a `TDate` whose day is 30, as in Blaise, and what follows the text is not looked at.
- **Checking** (functions of ours, Blaise does not have them): `IsDate(text)`, `IsTime(text)`, `IsDateTime(text)`
  are true if the text is exactly `2026-12-19`, `18:05:00`, `2026-12-19T18:05:00`, with nothing after it, and the
  date exists; `IsValidDate(d)`, `IsValidTime(t)`, `IsValidDateTime(m)` say the same of a value built with
  `MakeDate` or changed one field at a time. A form field is checked before it is read:
  `if IsDate(Request.Form('nascita')) then Nascita := ParseDate(Request.Form('nascita'))`. An
  `<input type="time">` sends `18:05`, with no seconds: add `':00'`.
- **Computing:** `DateAddDays(d, n)`, `DateAddMonths`, `DateAddYears`, `DateDiffDays(a, b)` (days from `a` to
  `b`), `DurationAdd`, `DurationSubtract`, `DurationNegate`, `IsLeapYear(year)`, `DaysInMonth(year, month)`,
  `DayOfWeek(d)`. `DateAddDays` and `DateDiffDays` hold for the years 1678 to 2262 (in Blaise they go through an
  instant, which is a number of nanoseconds): outside that range they give a wrong date, with no error.
- **Comparing:** `DateEquals(a, b)`, `DateBefore`, `DateAfter`; for instants `IsAfter`, `IsBefore`,
  `Equals`. Two dates cannot be compared with `=` or `<`.
- **For the reader:** `FormatDateTime(format, value)` with a `TDate`, a `TTime` or a `TDateTime` (the only
  function Blaise does not have): `FormatDateTime('dd"/"mm"/"yyyy hh":"nn', Adesso)`. In the format `d`, `m`,
  `y`, `h`, `n` (minutes), `s`, the names of days and months (`dddd`, `mmmm`, in English); `/` and `:` are
  replaced by the system's separators: to have them literally, put them in double quotes.
- A variable of these types is a value: assigning it copies it, and changing a field of the copy does not touch
  the original. `<%= %>` does not write a date: write `Data.ToString()` or `FormatDateTime`. In `Session` and
  `Application` store the text (`Data.ToString()`) and read it back with `ParseDate`.
- The site's objects (those compiled into the program) can have properties and methods of these types:
  `Ordine.Creato.Date.Year`, `FormatDateTime('dd/mm/yyyy', Nota.Creata)` (`OBJECTS.md`, "Allowed types").
- A method with no arguments can be written with or without parentheses (`Data.ToString`, `Data.ToString()`).

With a database: `DB.Param('giorno', Data)` accepts a `TDate`, a `TTime` or a `TDateTime` (PostgreSQL receives
it with its type, and the SQL needs no `cast`; the other databases as ISO text: `2026-12-19`, `18:05:00`,
`2026-12-19 18:05:00`); `DB.FieldDate('col')`,
`DB.FieldTime('col')` and `DB.FieldDateTime('col')` read a date column or an ISO text, of any year
(`FieldDate` of a time and `FieldTime` of a date with no time are errors). On a null column they give an error: ask `DB.FieldIsNull('col')` first. The zero date (`MakeDate(0, 0, 0)`, what is left of a date field left blank in one of the site's objects) travels as `NULL`. `DB.FieldFloat` of a date is an error.

An **instant** (`TInstant`) is a point in time, with no zone: `DB.Param('visto', InstantNow())` sends it as
universal time (on PostgreSQL it is a `timestamptz`, elsewhere the ISO text), and `DB.FieldInstant('col')` reads it
back. Of a `timestamptz` column it gives the exact instant, whatever the zone of the session; of a column with no
zone it takes date and time as universal time, that is what `DB.Param` had written there. It holds for the years
1678 to 2261: outside that range it is an error, and the column is read with `DB.FieldDateTime`.

**Mind the columns with no zone** (MySQL, MariaDB, SQLite, and PostgreSQL's `timestamp`): `DB.FieldInstant` cannot
know in which zone the time was written. If the page saved local time there (`LocalNow(SystemOffset())`) and then
reads it back with `DB.FieldInstant`, the instant is wrong by an hour or two, with no error. The rule: a column
that is read back with `DB.FieldInstant` always receives a `TInstant` (or universal time), never local time.

## Available functions

- **Strings:** `Length`, `Copy`, `Pos`, `Delete`, `Insert`, `Trim`, `UpperCase`, `LowerCase`, `Chr`, `Ord`.
- **UTF-8 text:** `Utf8Length(s)` and `Utf8Copy(s, da, quanti)` count characters; `Length` and `Copy` count
  bytes (`Length('caffè')` gives 6).
- **Numbers:** `IntToStr`, `StrToInt`, `StrToIntDef`, `StrToFloat`, `FloatToStr`, `FormatFloat('0.00', x)`,
  `Round`, `Trunc`, `Abs`, `Inc`, `Dec`.
- **Numbers for display:** `FormatNumber(x, decimali, sepDecimali, sepMigliaia)`:
  `FormatNumber(1234.5, 2, ',', '.')` gives `1.234,50`. For amounts kept in cents,
  `FormatMoney(centesimi, ',', '.')`: `FormatMoney(123450, ',', '.')` gives `1.234,50` (do not use
  `centesimi / 100`: between two integers `/` is integer division).
- **Random values:** `RandomToken` gives 32 unpredictable hexadecimal digits (order codes, confirmation
  links); `RandomNumber(n)` an integer between 0 and n − 1.
- **Uploaded photos:** never show the original (if you keep it to redo the sizes with
  `Server.ResizeUpload`, do not serve it: it still has the camera data). Check `Request.FileKind(i)`, then call
  `Request.SaveImage` once for every size you need (for example 160 for thumbnails, 600 and 1200
  for pages): the image is decoded and rewritten, so what is not really an image is not
  saved, the phone photo comes out upright and the camera data (location included) does not get through.
  It reads JPEG, PNG, GIF and WebP; it writes `.jpg` (transparency becomes white) or `.png`. Limits: 8 million
  pixels for PNG, GIF, WebP and progressive JPEGs, 50 million for other JPEGs. SVG is not among the
  accepted images: it can contain scripts.
- **Passwords:** in the database you save `PasswordHash(parola)`, never the password; at login
  `PasswordCheck(parolaScritta, improntaSalvata)`. The hash is slow on purpose (about two tenths of a
  second) and different every time. After a successful login call `Session.Regenerate`.
- **Limiting attempts:** `Server.RateLimit('accesso:' + Request.ServerVariables('REMOTE_ADDR'), 5, 300)`
  counts one attempt and gives false when there are more than 5 in 300 seconds: then answer 429 without checking
  anything. `Server.RateRetryAfter(chiave)` says in how many seconds attempts can start again, `Server.RateClear(chiave)`
  resets it (after a successful login). The count belongs to the server, not to the session. Behind a proxy you need
  `--trust-proxy`, otherwise `REMOTE_ADDR` is the address of the proxy and everyone is counted together.
- **Notices for the next page:** `SetFlash('avviso', 'Salvato.')` before `Response.Redirect`; the
  destination page reads it with `Flash('avviso')`, once only (it disappears on reading; empty if there is none).
  It lives in the session: `SetFlash` opens it, `Flash` does not.
- **URLs:** `UrlSlug(s)`, see "URLs made from the name".
- **QR codes:** `QrCode(text)` gives the QR code of a text (usually a URL) as an SVG drawing, to be written
  into the page as it is: `<div class="qr"><%= QrCode('https://example.com/') %></div>`. The drawing is black
  on white, with the light border readers want, four points per module: the size on screen is set with CSS
  (`.qr svg { width: 12rem; height: 12rem; }`), and it must not be stretched nor drawn light on dark. The
  second argument, if present, is how much of the code may be damaged and still be read: `'L'` (7%), `'M'`
  (15%, used when not given), `'Q'` (25%), `'H'` (30%); more correction, more modules. The text goes as it
  is, in UTF-8, up to 2,331 bytes at level `M` (2,953 with `L`, 1,273 with `H`): the longer it is, the denser
  the code and the harder to scan (a URL of a hundred characters reads well). An empty text, one too long or
  an unknown level is a page error. The text ends up in the drawing: do not put there what whoever looks at
  the screen must not see.
- **Field checks:** `IsEmail(s)` (the form, not the existence of the mailbox: before the `@`, letters, digits and the signs of the standard, in pieces divided by a single dot; after it, a domain name ending in a top-level domain that exists, also with accented letters, like `ada@münchen.de`; `ada@gmail.cmo` and `ada@prova.example` are refused), `IsDigits(s)`,
  `OnlyChars(s, ammessi)` (true if `s` is not empty and has only characters from `ammessi`). The other checks are called **by name**: `IsValid(kind, s)` (true or false), `ValueFault(kind, s)` (the fault, a word that does not change: `format`, `checkdigit`, `tld`, `min`…; empty when the value is right), `ValueMessage(kind, s)` (the text, in Italian, to show to whoever got it wrong), `CleanValue(kind, s)` (the value in a single form: `CleanValue('iban', 'it60 x054…')` gives the IBAN without spaces and in capitals, `CleanValue('decimal', '12,50')` gives `12.50`, `CleanValue('itphone', '06 1234 5678')` gives `+390612345678`; empty when the value is not right). The kinds: `email`, `url`, `domain`, `ip`, `ipv4`, `ipv6`, `iban`, `creditcard`, `isbn`, `issn`, `isin`, `ean13`, `ean8`, `upca`, `integer`, `decimal`, `percent`, `currency`, `date`, `time`, `datetime`, `ittaxcode` (Italian tax code), `itvat` (Italian VAT number), `itpostcode` (Italian postcode), `euvat` (VAT number with the two letters of the country), `phone`, `itphone` (puts `+39` when missing), plus those the site adds; a kind that does not exist is a page error. Two shortcuts: `IsUrl(s)`, `IsIban(s)`. They say a value is written right, not that it exists. Numbers and dates are written the way the site decided (if it did not: comma or dot for the decimals, `2026-12-25`, `18:05`). **Names taken** from this version: a page that declares `IsValid`, `ValueFault`, `ValueMessage`, `CleanValue`, `IsUrl` or `IsIban` no longer compiles. Beware: **`StrToInt` of a text that is not a number is a page
  error**: a numeric field is checked with `IsDigits` or `StrToIntDef`.
- **Dates:** see "Dates and times".
- **Arrays:** `array of` with `SetLength`, `Low`, `High`. Fixed-length arrays and sets are not available.
- `FormatFloat` and `FloatToStr` always use the point (`FormatFloat('0.00', 2.5)` gives `2.50`): for the comma
  there are `FormatNumber` and `FormatMoney`.
- A local variable cannot have the same name as a function of the page ("Duplicate identifier").
- **Exceptions:** `try … except … end`, `try … finally … end`. There is no `raise` and no `on E: … do`: the statements are
  written straight after `except`.
- **Not available** either: `with`, constants declared inside a procedure, and a `type` section inside a procedure.

These do not exist, and cannot be called: functions for files, processes or the network. A script sees only what is
listed in this manual.

## The page arrives all at once

The page reaches the browser when it is finished. `Response.Flush` (sending the beginning straight away) is not there: calling it is
a page error.

## Style and scripts: in a file, not in the page

A site can declare a content policy (`Content-Security-Policy`, in the site file: `TECHNICAL.md`,
"Security headers"). With the most common one, `default-src 'self'`, the browser accepts only what comes
from the site itself: `<link rel="stylesheet" href="stile.css">`, `<script src="sito.js">`, the site's
images. It ignores what is written inside the page: a `<style>` block, a `style="…"` attribute, a
`<script>` with code inside, `onclick="…"`. The Pascal of the `<% … %>` blocks has nothing to do with it:
it runs on the server, and the browser never sees it. The drawing of `QrCode` shows under that policy too.

## Limits

Every page can execute at most twenty million statements, with at most 200 calls nested one inside the other, and
write at most 8 MB; a text built with `+` does not exceed 8 MB. Whatever exceeds a limit is stopped and the visitor gets a 500 error; a
`try … except` in the page does not prevent it. There is no cap on the time or on the overall memory of a page; an SQL
statement is interrupted after 5 seconds. A session holds at most 64 KB; `Application` 1 MB in all.

## When something goes wrong

When the server is started with `--dev`, the error appears in the browser with file, line and column
(here: "compile error: unknown identifier: nmoe"):

    saluto.psp(12,7): errore di compilazione: identificatore sconosciuto: nmoe

Without `--dev` the visitor sees a generic 500 and the detail goes to the server log.

## Differences from ASP, in brief

| ASP (VBScript) | Here (Pascal) |
|---|---|
| `Request.QueryString("x")` | `Request.QueryString('x')` |
| `Session("x") = "v"` | `Session['x'] := 'v'` |
| `Application("x")` | `Application['x']` |
| `Response.End` | `Response.Finish` |
| `Response.Flush` | not available: the page arrives all at once |
| `Response.Cookies("n") = "v"` | `Response.Cookies['n'] := 'v'` |
| `<% If x Then %>…<% End If %>` | `<% if x then begin %>…<% end; %>` |
| values of any type in `Session` | strings, integers, reals, booleans, objects of the page's classes |
| `global.asa`, `Application_OnStart` | `global.psp` in the root |
| `ADODB.Connection`, `Recordset` | `DB` object, with parameters only |
| `Server.CreateObject`, `Server.MapPath`, file access | not available |
| `Class … End Class` (VBScript 5) | `type T = class … end`, see "Classes in the page" |
