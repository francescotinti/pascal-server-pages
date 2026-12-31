# A whole site: the bottega

**English** · [Italiano](../../oggetti/bottega.md)

Part of [`OBJECTS.md`](../OBJECTS.md).

## How to organise a site: `examples/bottega`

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
SQL in `TUtenteDao`. All the site's transactions are declared with `[Transactional]`: the new order (`TOrdineDao.Scrivi`),
creating and saving a product (`TProdottoDao.Crea`, `Aggiorna`), features and tags
(`TSchedaTecnicaDao.Scrivi`, `ScriviEtichette`). The product form of the reserved area touches several
DAOs, and a service saves it, `TProductService` (`services/productservice.pas`,
`<bean id="productService">`): its `CreateProduct` and `SaveProduct` are
`[Transactional('db=bottega')]`, and the transactions of the DAOs called inside join its own. A second service only reads: `TSummaryService`
(`services/summaryservice.pas`) builds the sales summary of `/admin/riepilogo` with four reads in the
query language (a `group by`, a subquery among the values of `select`, a `not exists` on a correlated
subquery, counted and then listed) inside a `[Transactional('read-only, db=bottega')]` method: the
figures see the database at the same moment, and it fills a view object with no table
(`TSalesSummary`, `models/salessummarymodel.pas`). The swap of place of two categories is the same inside a declared transaction (`TCategoriaDao.Scambia`) (two followed
objects, the session writes at the commit). The characteristics of a product are the cascade example:
`TSchedaTecnica` has the list `Voci` in the `public` section, declared in the site file with
`<children property="Voci" by="ProdottoId" order="Ordine" cascade="save" orphans="delete"/>`;
`TSchedaTecnicaDao.Scrivi` changes the list (one item changed, one new, one removed) and contains no
SQL: the reserved area lets you write them one per line in the product form.

## A reserved area: `/admin` in the bottega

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
  `ordini` the orders and their summary (`/admin/riepilogo`). A zone that is not named belongs to the administrator only.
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

## For those coming from Spring MVC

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
| `@Transactional` | `[Transactional]` on a `virtual` method of a DAO or of a service |
| `TransactionTemplate` | `InTransaction(Base, @Metodo)` |
| `DataAccessException`, `DuplicateKeyException` | `EPspDataError`, `EPspDuplicateKey` |
| `@Autowired`, `<property ref>`, `autowire="byType"` | a writable `published` property, filled by the site file: `<property name ref>` or `autowire="byType"` |
| `@Service`, `@Scope("singleton")`, `@Scope("request")` | a class from `TPspService`, declared with `<bean id class scope>`; here the default is `request`, not `singleton` |
| `<property name value>`, `@Value` | `<property name value>` |
| constructor injection, `@Qualifier`, `@Primary`, `@PostConstruct`, interfaces as the type | not there: injection goes into properties, by class; among several candidates choose with `ref` |
| Hibernate (entities, session, lazy loading, HQL) | the generic DAO `TPspEntityDao` for the operations by key (the class declares the table: `@Entity`, `@Table`, `@Column` are `Mapping` or `<entity>`); a persistent private field is a `public` property (stored, not shown); an `hbm.xml` file is `<entity auto="false">` with `<id>` and `<property>`. The `Session` is the entity session, per request, behind the DAO methods (`Find`, `Query`, `Persist`, `Remove`, `Flush`, `Refresh`, `Evict`): same object for the same row, only the changed columns written with `Flush` and at the end of `InTransaction` (never by itself at the end of a request), `cascade` and `delete-orphan` on links. Not yet: criteria across links, versions, lazy loading, HQL (stages H3–H5); until then the rest is written SQL, with `MapRow` |
