# Il file del sito: oggetti e dipendenze in XML (unità `pspcontext`)

[English](../en/objects/site-file.md) · **Italiano**

Fa parte di [`OGGETTI.md`](../OGGETTI.md).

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
(col punto). Le unità dei DAO e dei servizi vanno date al generatore insieme alle altre. Un DAO o un servizio
con metodi `[Transactional]` nasce qui come la sottoclasse che apre le transazioni
([`dao.md`](dao.md#transazioni-dichiarate-transactional)): è il motivo per cui quegli oggetti si chiedono al file del sito e non
si creano a mano.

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
| `<migrations db path [driver]>` | `AddMigrations`: la cartella dei file SQL numerati di una base di dati, applicati all'avvio (`TECNICO.md`, «Migrazioni»); `path` parte dalla cartella di questo file. Con `driver` (`sqlite`, `postgres`, `mysql`, che vale anche per MariaDB) la cartella vale solo se la base è su quel server, e vince su quella senza `driver`: per una base, al più un elemento senza `driver` e uno per driver |
| `<formats numbers date time datetime currency currency-decimals>` | `PspSetFormats`: come il sito scrive numeri e date («I validatori nei moduli»); vale per tutto il file |
| `<message key text>` | `PspSetFaultText`: il testo di un rifiuto (`required`, `iban.checkdigit`) |
| `<rules class>` o `<rules name>`, con dentro `<field name …>` | le regole dei campi di un modulo, per una classe o con un nome libero («Le regole dichiarate una volta») |
| `<entity class [table db key auto mutable]>`, con dentro `<id name [column] [length] [not-null]>`, `<version name [column]>`, `<property name [column] [empty-null] [true false] [enum] [length] [not-null] [unique]>`, `<column property [name] [empty-null]>`, `<skip property>`, `<formula property>SQL</formula>`, `<where>condizione</where>`, `<reference property by [cascade] [foreign-key]>`, `<children property by [order] [cascade] [orphans] [foreign-key]>`, `<many-to-many property through own other [order] [foreign-key]>`, `<query name>testo</query>` | come una classe sta in una tabella, per il DAO generico («Il DAO generico»); `length`, `not-null`, `unique` e `foreign-key` solo per lo schema scritto dalle classi (`dao-mappatura-e-query.md`, «Lunghezze e vincoli») |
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
