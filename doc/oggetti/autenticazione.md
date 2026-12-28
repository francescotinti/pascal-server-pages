# Chi è entrato: `TPspAuth` (unità `pspauth`)

[English](../en/objects/authentication.md) · **Italiano**

Fa parte di [`OGGETTI.md`](../OGGETTI.md).

L'accesso con nome e parola d'ordine, tenuto nella sessione. Il motore fa la parte uguale per tutti i siti; il
sito dice solo **dove stanno gli utenti**, derivando `TPspAuth` e riscrivendo due metodi: è lo
`UserDetailsService` di Spring Security, col suo `AuthenticationManager`.

    TAccesso = class(TPspAuth)
    private
      FUtenti: TUtenteDao;
    protected
      function FindByName(const Name: string; Account: TPspUser): Boolean; override;
      function FindById(const Id: string; Account: TPspUser): Boolean; override;
    published
      property Utenti: TUtenteDao read FUtenti write FUtenti;     // la riempie il file del sito
    end;

    function TAccesso.FindByName(const Name: string; Account: TPspUser): Boolean;
    var
      Riga: TUtente;
    begin
      Riga := TUtente.Create();
      Result := Utenti.PerNome(LowerCase(Name), Riga);
      if Result then
      begin
        Account.Id := IntToStr(Riga.Id);          // la chiave, come testo
        Account.Name := Riga.Nome;
        Account.PasswordHash := Riga.Impronta;    // scritta con PspPasswordHash
        Account.Roles := Riga.Ruolo;              // più ruoli: separati da virgole o spazi
        Account.Active := Riga.Attivo;
        Account.Version := Riga.Versione;         // cresce a ogni cambio di parola
      end;
    end;

    <bean id="accesso" class="TAccesso"/>          <!-- uno per richiesta; singleton è rifiutato all'avvio -->

Chi lo riceve in una proprietà `published` (un controller, un intercettore) ha:

| | |
|---|---|
| `Login(Nome, Parola)` | `plEntered`: è dentro; `plRefused`: nome che non c'è, utente non attivo o parola sbagliata, senza dire quale; `plTooMany`: troppi tentativi, la parola non è stata nemmeno controllata |
| `RetryAfter` | dopo `plTooMany`: fra quanti secondi si può riprovare (per `Retry-After`) |
| `CurrentUser` | chi è entrato (`TPspUser`: `Id`, `Name`, `Roles`, `Version`); mai `nil`: se non è entrato nessuno `Id` è `''` |
| `Authenticated`, `HasRole('catalogo')` | c'è qualcuno; ha quel ruolo (maiuscole e minuscole non contano) |
| `Logout` | esce: la sessione resta, con un identificativo nuovo |
| `ReturnAddress(Altrimenti)` | dopo l'ingresso: l'indirizzo che voleva chi è stato rimandato alla pagina d'accesso, una volta sola; `Altrimenti` se non c'è. Lo ricorda da sé la regola `<protect>` che rimanda; una guardia del sito lo fa con `RememberReturn(Indirizzo)`. Solo richieste `GET` e solo indirizzi del sito: mai uno esterno |
| `KeepSession(Versione)` | chi è dentro ha appena cambiato la sua parola (la versione è cresciuta): questa sessione resta, con un identificativo nuovo; le altre e i token cadono. Va chiamata dopo aver riconosciuto chi è dentro |
| `ClearAttempts(Nome)` | azzera il conto dei tentativi per un nome (dopo un recupero della parola riuscito) |
| `SignIn(Utente)` | fa entrare senza chiedere la parola: dopo che l'ha appena scelta (registrazione, collegamento di recupero) |

Che cosa fa il motore, senza che il sito lo scriva:

- **Limite ai tentativi**: 5 ogni 5 minuti per indirizzo e 10 per nome (`MaxPerAddress`, `MaxPerName`,
  `WaitSeconds`: si cambiano nel costruttore della classe del sito); un ingresso riuscito li azzera.
- **Stesso tempo e stessa risposta** per un nome che non c'è, un utente non attivo e una parola sbagliata:
  l'impronta si calcola sempre.
- **Identificativo di sessione nuovo** all'ingresso e all'uscita (`RenewSession`).
- **L'utente si rilegge a ogni richiesta** (una volta sola, alla prima domanda): chi è stato disattivato o tolto
  non è più dentro; e la sessione porta la `Version` dell'ingresso, così un cambio di parola chiude le altre
  sessioni di quell'utente. Chiedere chi è entrato non apre una sessione.
- **Tre avvisi per il registro del sito**, da riscrivere se servono: `Entered(Utente)`, `Refused(Nome, Troppi)`,
  `Left(Utente)`.

Da sapere: la proprietà di chi lo riceve ha il tipo della classe del sito (`TAccesso`), non `TPspAuth`.

**Le regole nel file del sito** (`<protect>`): quali indirizzi vogliono qualcuno che è entrato, e con quale
ruolo, senza scrivere un intercettore. È l'`<intercept-url pattern access>` di Spring Security.

    <bean id="accesso" class="TAccesso"/>
    <protect path="/admin" login="/admin/entra" except="/admin/recupera, /admin/reimposta"/>
    <protect path="/admin/ordini" role="amministratore, ordini"/>

| Attributo | |
|---|---|
| `path` | l'indirizzo e tutto ciò che sta sotto (`/admin` copre `/admin/ordini/7`, non `/administrator`); `/` è tutto il sito |
| `role` | i ruoli fra cui averne uno, separati da virgole o spazi; senza, basta essere entrati |
| `login` | dove mandare un browser che non è entrato (302); quell'indirizzo resta aperto. Senza: 401 |
| `except` | altri indirizzi che restano aperti, con ciò che sta sotto |
| `methods` | i metodi HTTP per cui la regola vale (`POST, PUT, DELETE`); senza, tutti. `GET` vale anche per `HEAD` |
| `scope` | gli ambiti fra cui un token deve averne uno (`scrittura`); chi è entrato con la sessione passa comunque |

- Devono essere soddisfatte **tutte** le regole che coprono l'indirizzo (la prima che dice di no risponde).
- **Chi non è entrato**: un browser va a `login`; chi parla JSON (`Accept`, o un indirizzo `api="true"`) riceve
  401 come «problema» JSON.
- **Chi non ha il ruolo**: 403. Con una classe degli errori del sito la risposta è la sua
  (`TPspErrorHandler.Forbidden(Detail)`, con la vista e la testata delle altre pagine); a chi parla JSON un
  «problema» 403.
- Le regole girano **prima** degli intercettori e del controller, e valgono anche per un indirizzo che sotto
  `path` non esiste (chi non è entrato non scopre quali indirizzi ci sono).
- **Anche i file e le pagine della radice**: una regola copre i controller, le pagine `.psp` servite
  direttamente e i file veri (un PDF, un'immagine) sotto `path`, anche con `path="/"`. Per un file il
  server guarda sia l'indirizzo chiesto sia il percorso del file sul disco: scriverlo in un altro modo
  (`%2F`, barre doppie, la cartella al posto del suo `index.psp`) non lo fa uscire. Chi non è entrato
  riceve lo stesso rimando o lo stesso 401 di un controller. Da sapere: con `path="/"` anche il foglio di
  stile vuole l'accesso, se non sta in `except`; una richiesta sotto una regola apre la sessione anche per
  un'immagine (fuori dalle regole un file non costa nulla di più); una pagina protetta si esegue dopo le
  regole, in una seconda passata.
- **Su un indirizzo `api="true"` la sessione del browser non dice chi è** (lì il token dei moduli non c'è:
  un altro sito potrebbe far partire la richiesta col cookie del visitatore): `CurrentUser` è vuoto e
  `Login` è rifiutato. Lì chi chiama si presenta con un token (qui sotto).
- Serve un oggetto di una classe che deriva da `TPspAuth`, uno solo: senza, le regole fermano l'avvio.
  Dal programma: `PspBeans().AddProtection(Path, Roles, Login, Open)`.

Ciò che una regola non sa dire (un permesso che dipende dai dati) resta in un intercettore, che riceve lo
stesso oggetto: `if not Accesso.Authenticated() then Redirect('/entra')`.

**I token personali per le API**: un utente entrato fa nascere un token, lo dà a un programma, e quel
programma lo manda a ogni richiesta in `Authorization: Bearer psp_…`. Valgono **solo sugli indirizzi
`api="true"`**, dove riempiono lo stesso `CurrentUser`. Sono testi opachi (non JWT): si revocano, e nella base
c'è solo la loro impronta.

    function TAccesso.TokenBase: string;          // dove sta la tabella psp_tokens: il nome dato a --db
    begin
      Result := 'bottega';
    end;

    PspAddMigrationStep('bottega', 11, '011 token', TPspTokenTableStep.Create());   // nel programma, prima di PspRunHttpServer

    <protect path="/api/prodotti" methods="POST, PUT, DELETE" scope="scrittura"/>   <!-- leggere è libero -->

| | |
|---|---|
| `IssueToken(Nome, Ambiti, Giorni)` | un token nuovo per chi è entrato **con la sessione**: restituisce il testo, che si vede solo qui. `Ambiti`: parole separate da virgole o spazi (`'lettura scrittura'`); `Giorni` 0 = senza scadenza. Un dato sbagliato è un'eccezione col motivo |
| `Tokens` | i token non revocati di chi è entrato (`TPspToken`: `Id`, `Name`, `Scope`, `CreatedAt`, `ExpiresAt`, `LastUsedAt` in secondi dal 1970, 0 = mai) |
| `RevokeToken(Id)` | revoca un token di chi è entrato; `RevokeTokensOf(Chiave)` tutti quelli di un utente, per chi amministra |
| `ViaToken`, `HasScope('scrittura')` | la richiesta si è presentata con un token; ha quell'ambito (con la sessione `HasScope` è sempre vero: lì decidono i ruoli) |
| `TokenId` | l'identificativo (non segreto) del token della richiesta, `''` senza token: per il registro del sito |
| `PurgeTokens(Giorni)` | toglie dalla tabella i token revocati e quelli scaduti da più di `Giorni`: quanti. `IssueToken` lo fa da sé (30 giorni) |
| `TokenRetryAfter` | troppi token sbagliati da questo indirizzo (`MaxTokenFailures`, 20 ogni `WaitSeconds`): fra quanti secondi si riparte, 0 se non è così. Intanto i token non si guardano, nemmeno quelli giusti; su un indirizzo protetto il motore risponde 429 con `Retry-After`. Un token giusto non azzera il conto |

- **Valori monouso** (il collegamento per una parola nuova, la conferma di un indirizzo di posta, un
  invito): valgono una volta e scadono, e non serve essere entrati. Stanno nella tabella `psp_once`, nella
  stessa base dei token, da un passo compilato suo (`TPspOnceTableStep`); nella base c'è solo l'impronta.

  | | |
  |---|---|
  | `IssueOnce(Scopo, Carico, Minuti)` | un valore nuovo (64 cifre), da mandare a chi lo deve usare. `Scopo` dice a che cosa serve (un valore nato per una cosa non vale per un'altra), `Carico` ciò che porta con sé (la chiave dell'utente) |
  | `PeekOnce(Scopo, Valore, Carico)` | vero se vale ancora, senza usarlo: per mostrare il modulo |
  | `ConsumeOnce(Scopo, Valore, Carico)` | lo usa: vero una volta sola, anche fra due richieste insieme |
  | `DropOnce(Scopo, Carico)` | toglie tutti quelli di uno scopo con quel carico (gli altri collegamenti dello stesso utente): quanti |

- **Secondo fattore** (codici a tempo, TOTP: sei cifre che l'applicazione sul telefono cambia ogni trenta
  secondi; unità `psptotp`). Si accende nel costruttore della classe del sito (`SecondFactor := True`) e
  vuole la base dei token e il passo compilato `TPspTotpTableStep` (tabelle `psp_totp`, col segreto di ogni
  utente, e `psp_totp_codes`, con le impronte dei codici di riserva). Chi l'ha attivato, dopo la parola
  d'ordine **non è ancora entrato**: `Login` risponde `plSecondFactor` e il sito mostra il modulo del
  codice. Chi è obbligato ad averlo (`SecondFactorRequired`, da riscrivere: di suo nessuno) e non l'ha
  riceve `plEnroll`: non è entrato, e l'unica cosa che può fare è attivarlo. È il `MfaAuthenticationHandler`
  che in Spring Security si scrive a mano.

  | | |
  |---|---|
  | `Login(Nome, Parola)` | due esiti in più: `plSecondFactor` (manca il codice), `plEnroll` (deve attivarlo) |
  | `LoginCode(Codice)` | il codice del telefono o un codice di riserva: `plEntered`, `plRefused`, `plTooMany` (`MaxCodes`, 5 sbagliati per utente ogni `WaitSeconds`) |
  | `PendingStep`, `PendingUser` | che cosa manca a chi ha dato la parola in questa sessione (`plSecondFactor`, `plEnroll`, `plRefused` = nessuno), e chi è. Vale dieci minuti |
  | `TotpBegin` | il segreto (32 caratteri) da mostrare a chi attiva: chi è entrato, o chi ha ricevuto `plEnroll`. Lo stesso finché non è confermato |
  | `TotpUri(NomeDelSito)` | lo stesso segreto come indirizzo `otpauth://`, per un collegamento o un codice QR |
  | `TotpConfirm(Codice, Codici)` | il primo codice dell'applicazione: se è giusto il secondo fattore è attivo, `Codici` riceve i dieci codici di riserva (si vedono solo qui) e chi era a metà strada è dentro |
  | `TotpActive`, `TotpActiveFor(Id)` | vero se chi è entrato, o quell'utente, l'ha attivo |
  | `TotpCheck(Codice)` | chi è entrato ridà un codice: prima di toglierlo o di rifare i codici di riserva |
  | `TotpDisable`, `TotpDisableFor(Id)` | lo toglie a chi è entrato, o a un utente (chi amministra, per un telefono perso) |
  | `TotpNewCodes(Codici)`, `TotpCodesLeft` | dieci codici di riserva nuovi (quelli di prima cadono); quanti ne restano |
  | `SignInStep(Utente)` | come `SignIn`, ma col secondo fattore: per chi rientra da un collegamento di recupero, così la posta non lo salta |

  Un codice vale **una volta** (anche fra due richieste insieme) e si accetta quello del mezzo minuto prima
  e dopo, per un orologio non preciso; un codice di riserva, usato, sparisce. I token personali delle API
  **non** lo chiedono: chi ne crea uno è già entrato col secondo fattore. Avviso per il registro:
  `TotpChanged(Id, Attivo)`. Limiti: il segreto è nella base **in chiaro** (serve per calcolare i codici:
  chi legge la base li può generare); l'ora del server deve essere giusta. Il codice QR dell'indirizzo lo
  disegna `QrCode(indirizzo)` in una vista, o `PspQrSvg` (`pspqr.pas`) in un programma.
- **Entrare con un fornitore esterno** (OpenID Connect: Google, Microsoft, Keycloak…; in Spring è
  `oauth2Login`). Il sito si registra presso il fornitore, che gli dà un identificativo e un segreto e vuole
  sapere l'indirizzo di ritorno. Nel programma un oggetto per fornitore, creato una volta e usato da tutte
  le richieste (tiene da parte il documento e le chiavi del fornitore):

      Google := TPspOidcClient.Create('https://accounts.google.com', Identificativo, Segreto,
        'https://negozio.example/admin/ritorno');

  | In `TPspAuth` | |
  |---|---|
  | `ExternalBegin(Fornitore)` | l'indirizzo del fornitore a cui rimandare il browser; ricorda nella sessione i tre valori casuali del giro (dieci minuti) |
  | `LoginExternal(Fornitore, Code, State)` | all'indirizzo di ritorno, coi due campi che il fornitore manda: cambia il codice col token d'identità, lo controlla, chiede al sito chi è, e lo fa entrare. Risponde come `Login`: `plEntered`, `plSecondFactor`, `plEnroll`, `plRefused`, `plTooMany` |
  | `ExternalReason` | perché `plRefused`: per il registro, non per chi sta entrando (a lui un messaggio solo) |
  | `ExternalClaims` | ciò che il fornitore ha affermato: `Issuer`, `Subject`, `Email`, `EmailVerified`, `Name` |
  | `EnteredFrom` | dentro `Entered`: l'emittente del fornitore da cui arriva chi sta entrando, `''` se ha dato la parola; vale anche quando in mezzo c'è stato il codice del secondo fattore o la sua attivazione (lì `ExternalClaims` è `nil`: è un'altra richiesta) |
  | `FindExternal(Claims, Account)` | **da riscrivere**: l'utente del sito che corrisponde. Di suo falso: nessuno entra così |

  **Chi è l'utente lo decide il sito**, in `FindExternal`: il motore non crea utenti. Di solito è quello con
  quell'indirizzo di posta, **solo se `Claims.EmailVerified`** (un indirizzo non verificato l'ha scritto
  chiunque); meglio ancora quello a cui il sito ha legato la coppia `Issuer` e `Subject`, che non cambia
  se la persona cambia indirizzo. Il **secondo fattore** del sito vale anche per chi arriva da fuori:
  `LoginExternal` finisce come `Login`, quindi chi l'ha attivo deve dare il codice e chi è obbligato
  deve attivarlo. Il ritorno vale **una volta** e solo nella sessione da cui si è partiti; un utente non
  attivo non entra; al più venti ritorni ogni cinque minuti per indirizzo (quattro volte `MaxPerAddress`).
  Se il fornitore rimanda con `error=…` (la persona ha detto di no) il sito lo vede dal campo e non chiama
  `LoginExternal`, o lo chiama con un codice vuoto e riceve `plRefused`.

  Del token d'identità si controlla ciò che la norma chiede: firma **RS256** con le chiavi che il fornitore
  pubblica (mai `none`, mai una firma col segreto condiviso), emittente, destinatario (`aud`, `azp`),
  scadenza e data (un minuto di scarto fra gli orologi: `Leeway`), `nonce`. Le richieste al fornitore
  vanno in HTTPS col certificato controllato; `AllowHttp` ammette `http://` solo per le prove
  (`tools/fornitore_finto.py`), `TrustCaFile` aggiunge un'autorità per un fornitore interno. `Scope` è
  ciò che si chiede (`openid email profile`). Il motore non conserva il token né chiede altro al fornitore:
  finito l'ingresso, la sessione è quella di sempre. Limiti: solo RS256 (è quella che ogni fornitore deve
  avere; niente ES256); niente uscita presso il fornitore (chi esce dal sito resta entrato da lui);
  l'emittente dev'essere scritto esattamente come nei token (per Microsoft quello col proprio «tenant»:
  `https://login.microsoftonline.com/<tenant>/v2.0`, non `common`); serve OpenSSL 3 sul server
  (`libssl.so.3`).

- **Com'è fatto**: `psp_`, sedici cifre che lo nominano (l'`Id` degli elenchi e della revoca), un trattino basso,
  quarantotto cifre di segreto. Il prefisso serve a riconoscerlo se finisce dove non deve (un deposito, un registro).
- **Quando smette di valere**: revocato, scaduto, utente non attivo o tolto, **parola cambiata** (porta la
  `Version` dell'utente, come la sessione).
- Un token non ne fa nascere altri e non revoca: `IssueToken`, `Tokens` e `RevokeToken` vogliono la sessione.
  Al più 50 token per utente.
- «Ultimo uso» si riscrive al più ogni cinque minuti, non a ogni richiesta.
- **La tabella** `psp_tokens` la crea `TPspTokenTableStep`, una migrazione compilata da registrare col proprio
  numero (`TECNICO.md`, «Migrazioni»); il suo testo è `PspTokenTableSql`, uguale su SQLite, PostgreSQL e MySQL.
- Due avvisi in più per il registro: `TokenIssued(Utente, Token)`, `TokenRevoked(Utente, Id)`.
