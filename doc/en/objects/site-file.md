# The site file: objects and dependencies in XML (unit `pspcontext`)

**English** · [Italiano](../../oggetti/file-del-sito.md)

Part of [`OBJECTS.md`](../OBJECTS.md).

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
`false`), `Float64` (with the dot). The units of the DAOs and services are given to the generator with the others. A DAO or a
service with `[Transactional]` methods is born here as the subclass that opens the transactions
([`dao.md`](dao.md#declared-transactions-transactional)): this is why those objects are asked of the site file and not created
by hand.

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
| `<migrations db path [driver]>` | `AddMigrations`: the folder of the numbered SQL files of a database, applied at start-up (`TECHNICAL.md`, "Migrations"); `path` starts from the folder of this file. With `driver` (`sqlite`, `postgres`, `mysql`, which also covers MariaDB) the folder counts only if the database is on that server, and wins over the one without `driver`: for one database, at most one element without `driver` and one per driver |
| `<formats numbers date time datetime currency currency-decimals>` | `PspSetFormats`: how the site writes numbers and dates ("Validators in forms"); it holds for the whole file |
| `<message key text>` | `PspSetFaultText`: the text of a refusal (`required`, `iban.checkdigit`) |
| `<rules class>` or `<rules name>`, with `<field name …>` inside | the rules of the fields of a form, for a class or with a free name ("Rules declared once") |
| `<entity class [table db key auto mutable]>`, with `<id name [column] [length] [not-null]>`, `<version name [column]>`, `<property name [column] [empty-null] [true false] [enum] [length] [not-null] [unique]>`, `<column property [name] [empty-null]>`, `<skip property>`, `<formula property>SQL</formula>`, `<where>condition</where>`, `<reference property by [cascade] [foreign-key]>`, `<children property by [order] [cascade] [orphans] [foreign-key]>`, `<many-to-many property through own other [order] [foreign-key]>`, `<query name>text</query>` inside | how a class lives in a table, for the generic DAO ("The generic DAO"); `length`, `not-null`, `unique` and `foreign-key` only for the schema written from the classes (`dao-mapping-and-queries.md`, "Lengths and constraints") |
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
