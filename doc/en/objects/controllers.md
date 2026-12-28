# Controllers: the code before the page ("Model 2", MVC)

**English** · [Italiano](../../oggetti/controller.md)

Part of [`OBJECTS.md`](../OBJECTS.md).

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

## Interceptors: code around every controller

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
