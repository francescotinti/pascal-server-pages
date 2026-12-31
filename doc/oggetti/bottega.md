# Un sito intero: la bottega

[English](../en/objects/bottega.md) · **Italiano**

Fa parte di [`OGGETTI.md`](../OGGETTI.md).

## Come organizzare un sito: `examples/bottega`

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
SQL. Lo scambio di posto di due categorie è lo stesso dentro una transazione dichiarata
(`[Transactional]` su `TCategoriaDao.Scambia`: due oggetti seguiti, la sessione scrive alla conferma).
Così sono dichiarate tutte le transazioni del sito: l'ordine nuovo (`TOrdineDao.Scrivi`), creare e
salvare un prodotto (`TProdottoDao.Crea`, `Aggiorna`), le caratteristiche e le etichette
(`TSchedaTecnicaDao.Scrivi`, `ScriviEtichette`). Il modulo del prodotto dell'area tocca più DAO, e lo
salva un servizio, `TProductService` (`services/productservice.pas`, `<bean id="productService">`): i
suoi `CreateProduct` e `SaveProduct` sono `[Transactional('db=bottega')]`, e le transazioni dei DAO
chiamati dentro si uniscono alla sua. Un secondo servizio legge soltanto: `TSummaryService`
(`services/summaryservice.pas`) fa il riepilogo delle vendite di `/admin/riepilogo` con quattro letture
nel linguaggio di query (un `group by`, una sottoquery fra i valori di `select`, un `not exists` su una
sottoquery correlata, contato e poi elencato) dentro un metodo `[Transactional('read-only, db=bottega')]`:
i conti vedono la base nello stesso momento, e riempie un oggetto di vista senza tabella
(`TSalesSummary`, `models/salessummarymodel.pas`). Le caratteristiche di un prodotto sono l'esempio di cascata:
`TSchedaTecnica` ha la lista `Voci` nella sezione `public`, dichiarata nel file del sito con
`<children property="Voci" by="ProdottoId" order="Ordine" cascade="save" orphans="delete"/>`;
`TSchedaTecnicaDao.Scrivi` cambia la lista (una voce cambiata, una nuova, una tolta) e non contiene
SQL: l'area le fa scrivere una per riga nel modulo del prodotto.

## Un'area riservata: `/admin` nella bottega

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
  `ordini` gli ordini e il loro riepilogo (`/admin/riepilogo`). Una zona non nominata è solo dell'amministratore.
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

## Per chi viene da Spring MVC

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
| `@Transactional` | `[Transactional]` su un metodo `virtual` di un DAO o di un servizio |
| `TransactionTemplate` | `InTransaction(Base, @Metodo)` |
| `DataAccessException`, `DuplicateKeyException` | `EPspDataError`, `EPspDuplicateKey` |
| `@Autowired`, `<property ref>`, `autowire="byType"` | una proprietà `published` scrivibile, riempita dal file del sito: `<property name ref>` oppure `autowire="byType"` |
| `@Service`, `@Scope("singleton")`, `@Scope("request")` | una classe da `TPspService`, dichiarata con `<bean id class scope>`; qui se non si dice altro è `request`, non `singleton` |
| `<property name value>`, `@Value` | `<property name value>` |
| iniezione nel costruttore, `@Qualifier`, `@Primary`, `@PostConstruct`, interfacce come tipo | non ci sono: si inietta nelle proprietà, per classe; fra più candidati si sceglie con `ref` |
| Hibernate (entità, sessione, caricamento pigro, HQL) | il DAO generico `TPspEntityDao` per le operazioni per chiave (la classe dichiara la tabella: `@Entity`, `@Table`, `@Column` sono `Mapping` o `<entity>`); un campo privato persistente è una proprietà `public` (conservata, non mostrata); un file `hbm.xml` è `<entity auto="false">` con `<id>` e `<property>`. La `Session` è la sessione delle entità, per richiesta, dietro i metodi del DAO (`Find`, `Query`, `Persist`, `Remove`, `Flush`, `Refresh`, `Evict`): stesso oggetto per la stessa riga, scrittura delle sole colonne cambiate con `Flush` e alla fine di `InTransaction` (mai da sola a fine richiesta), `cascade` e `delete-orphan` sui legami. Non ancora: criteri attraverso i legami, versioni, caricamento pigro, HQL (tappe H3–H5); fino ad allora il resto è SQL scritto, con `MapRow` |
