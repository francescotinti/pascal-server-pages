{ Chi è entrato: l'accesso con nome e parola d'ordine, tenuto nella sessione. Il motore fa la parte
  uguale per tutti i siti (limite ai tentativi, stesso tempo per un nome che non c'è e per una
  parola sbagliata, identificativo di sessione nuovo all'ingresso, sessioni che cadono quando la
  parola cambia); il sito dice solo dove stanno gli utenti, derivando TPspAuth e riscrivendo
  FindByName e FindById. È lo UserDetailsService di Spring Security con il suo
  AuthenticationManager.

      TAccesso = class(TPspAuth)
      private
        FUtenti: TUtenteDao;
      protected
        function FindByName(const Name: string; Account: TPspUser): Boolean; override;
        function FindById(const Id: string; Account: TPspUser): Boolean; override;
      published
        property Utenti: TUtenteDao read FUtenti write FUtenti;   // la riempie il file del sito
      end;

      <bean id="accesso" class="TAccesso"/>          uno per richiesta, mai singleton

  Chi lo riceve (un controller, un intercettore) chiama Login, Logout, CurrentUser, HasRole.

  Sugli indirizzi dichiarati API (api="true") la sessione non conta: lì chi chiama si presenta con
  un token personale («Authorization: Bearer psp_…»), che un utente entrato fa nascere con
  IssueToken. Per averli il sito riscrive TokenBase (il nome della base dove sta la tabella
  psp_tokens) e registra la migrazione TPspTokenTableStep.

  Il secondo fattore (SecondFactor := True nel costruttore, e la migrazione TPspTotpTableStep):
  dopo la parola d'ordine chi l'ha attivato deve dare il codice a tempo del suo telefono
  (psptotp), e fino ad allora non è entrato. Login risponde plSecondFactor e il sito mostra il
  modulo del codice (LoginCode); risponde plEnroll per chi è obbligato ad averlo
  (SecondFactorRequired) e non l'ha ancora: il sito mostra la pagina di attivazione (TotpBegin,
  TotpConfirm), l'unica cosa che quell'utente può fare. I token personali non lo chiedono. }
unit pspauth;

interface

uses
  SysUtils, StrUtils, Generics.Collections, DateUtils, Security.Crypto, basedb.connection, pspscript, pspdb, pspbean,
  psppassword, psptotp, pspmigrate, pspoidc, authdb.store, authdb.tokens, authdb.once, authdb.secondfactor;

const
  { i valori di sessione che dicono chi è entrato, e con quale versione dell'utente }
  PspAuthSessionId = 'psp.auth.id';
  PspAuthSessionReturn = 'psp.auth.return';
  PspAuthSessionVersion = 'psp.auth.version';
  { chi ha dato la parola giusta e deve ancora dare il codice, o attivare il secondo fattore:
    il momento (secondi dal 1970), due punti, la chiave dell'utente. Vale dieci minuti. }
  PspAuthSessionPending = 'psp.auth.pending';
  PspPendingSeconds = 600;
  { da quale fornitore esterno è arrivato chi è a metà strada ('' = ha dato la parola): accompagna
    PspAuthSessionPending, e a ingresso finito lo dice EnteredFrom }
  PspAuthSessionPendingFrom = 'psp.auth.pending.from';
  { chi è stato mandato da un fornitore esterno e deve ancora tornare: il momento, e i tre valori
    casuali del giro (State, Nonce, Verifier) con l'impronta del fornitore. Vale dieci minuti. }
  PspAuthSessionExternal = 'psp.auth.external';
  { la chiave del limite ai ritorni da un fornitore: segue l'indirizzo }
  PspAuthExternalRateKey = 'psp-auth-external:';
  { quanti codici di riserva nascono all'attivazione }
  PspBackupCodes = 10;
  { la chiave del limite ai codici sbagliati: segue l'utente }
  PspAuthCodeRateKey = 'psp-auth-code:';
  { un segreto mostrato e mai confermato si rifà dopo un giorno }
  PspTotpUnconfirmedSeconds = 86400;

  { I token personali per le API: «psp_», sedici cifre che lo nominano (si vedono negli elenchi e
    servono a revocarlo), un trattino basso e il segreto. Nella base c'è solo l'impronta. }
  PspTokenPrefix = 'psp_';
  PspTokenLength = 69;
  PspMaxTokensPerUser = 50;
  { ogni quanti secondi si riscrive «ultimo uso»: non una scrittura a richiesta }
  PspTokenTouchSeconds = 300;
  { per quanti giorni un token scaduto resta nella tabella prima che IssueToken lo tolga }
  PspTokenKeepDays = 30;
  { la chiave del limite ai token sbagliati: segue l'indirizzo di chi chiama }
  PspAuthTokenRateKey = 'psp-auth-token:';
  { La tabella dei token, uguale su SQLite, PostgreSQL e MySQL: i momenti sono secondi dal 1970
    (0 = mai). La crea TPspTokenTableStep, una migrazione compilata, oppure un file SQL del sito
    con questo testo. }
  PspTokenTableSql = 'create table if not exists psp_tokens (id varchar(32) not null primary key, '
    + 'user_id varchar(190) not null, user_version integer not null, name varchar(190) not null, '
    + 'token_hash varchar(64) not null, scope varchar(190) not null, created_at bigint not null, '
    + 'expires_at bigint not null, last_used_at bigint not null, revoked integer not null)';
  { I valori monouso (IssueOnce): del valore si tiene solo l'impronta. }
  PspOnceTableSql = 'create table if not exists psp_once (token_hash varchar(64) not null primary key, '
    + 'purpose varchar(64) not null, payload varchar(190) not null, expires_at bigint not null)';

  { Il secondo fattore: il segreto di ogni utente (in Base32: deve restare leggibile, è ciò con
    cui si calcolano i codici), se è attivo, e l'ultimo passo di tempo usato (un codice non
    vale due volte). Dei codici di riserva si tiene l'impronta. }
  PspTotpTableSql = 'create table if not exists psp_totp (user_id varchar(190) not null primary key, '
    + 'secret varchar(64) not null, active integer not null, last_step bigint not null, created_at bigint not null)';
  PspTotpCodesTableSql = 'create table if not exists psp_totp_codes (code_hash varchar(64) not null primary key, '
    + 'user_id varchar(190) not null)';

type
  { Un utente come lo vede il motore: lo riempie il sito (FindByName, FindById). }
  TPspUser = class
  public
    { la chiave dell'utente come testo; '' = nessuno }
    Id: string;
    Name: string;
    { l'impronta della parola d'ordine (PspPasswordHash) }
    PasswordHash: string;
    { i nomi dei ruoli, separati da virgole o spazi }
    Roles: string;
    { un utente non attivo non entra, e se è dentro esce alla richiesta successiva }
    Active: Boolean;
    { cresce quando la parola cambia: le sessioni aperte con la versione di prima non valgono più }
    Version: Int;
    procedure Clear;
    { maiuscole e minuscole non contano; un ruolo vuoto non ce l'ha nessuno }
    function HasRole(const Role: string): Boolean;
  end;

  { plSecondFactor: la parola è giusta, manca il codice (LoginCode). plEnroll: la parola è giusta,
    ma chi è obbligato al secondo fattore deve prima attivarlo (TotpBegin, TotpConfirm). In tutti
    e due i casi l'utente non è entrato. }
  TPspLoginResult = (plEntered, plRefused, plTooMany, plSecondFactor, plEnroll);

  { Un token com'è nell'elenco: il segreto non c'è (si vede una volta sola, quando nasce). È quello
    della libreria authdb: Id, Name, Scope (gli ambiti, in minuscolo, separati da uno spazio),
    CreatedAt, ExpiresAt, LastUsedAt (secondi dal 1970; 0 = mai), HasScope. }
  TPspToken = TToken;

  { La migrazione che crea la tabella dei token, da registrare nel programma del sito col suo
    numero: PspAddMigrationStep('bottega', 11, '011 token', TPspTokenTableStep.Create()). }
  TPspTokenTableStep = class(TPspMigrationStep)
  public
    procedure Run(Connection: TDbConnection); override;
  end;

  { La migrazione che crea la tabella dei valori monouso, da registrare come quella dei token:
    PspAddMigrationStep('bottega', 12, '012 monouso', TPspOnceTableStep.Create()). }
  TPspOnceTableStep = class(TPspMigrationStep)
  public
    procedure Run(Connection: TDbConnection); override;
  end;

  { La migrazione che crea le due tabelle del secondo fattore, da registrare come le altre:
    PspAddMigrationStep('bottega', 13, '013 secondo fattore', TPspTotpTableStep.Create()). }
  TPspTotpTableStep = class(TPspMigrationStep)
  public
    procedure Run(Connection: TDbConnection); override;
  end;

  TPspAuth = class(TPspService)
  private
    FCurrent: TPspUser;
    FResolved: Boolean;
    FRetryKey: string;
    FStateless, FViaToken: Boolean;
    FTokenScope, FTokenId: string;
    FTokenBlocked: Boolean;
    FMaxTokenFailures: Int;
    function ReadToken(const Given: string): Boolean;
    FMaxPerAddress, FMaxPerName, FWaitSeconds: Int;
    function Page: TPspBeanContext;
    procedure Forget;
    procedure ResolveSession;
    procedure ResolveToken;
    function NeedTokenBase: string;
    function NeedInside(const What: string): TPspUser;
    FSecondFactor: Boolean;
    FMaxCodes: Int;
    FExternalReason: string;
    FExternalClaims: TPspOidcClaims;
    FEnteredFrom: string;
    procedure SetPending(Account: TPspUser);
    procedure PendingEnds;
    function StoreConnection: TDbConnection;
    function VerifyCode(Account: TPspUser; const Code: string): Boolean;
    function TotpSubject(const What: string): TPspUser;
  protected
    { Da riscrivere: vero per chi non può entrare senza secondo fattore (gli amministratori).
      Di suo falso: il secondo fattore è di chi lo vuole. Conta solo con SecondFactor acceso. }
    function SecondFactorRequired(Account: TPspUser): Boolean; virtual;
    { Per il registro: il secondo fattore di quell'utente è stato attivato (Active) o tolto. }
    procedure TotpChanged(const UserId: string; Active: Boolean); virtual;
    { Da riscrivere per far entrare con un fornitore esterno: l'utente del sito che corrisponde a
      ciò che il fornitore afferma (di solito: quello con quell'indirizzo di posta, se
      Claims.EmailVerified; meglio ancora quello a cui è stata legata la coppia Issuer e Subject).
      Di suo falso: nessuno entra così. Il motore non crea utenti. }
    function FindExternal(Claims: TPspOidcClaims; Account: TPspUser): Boolean; virtual;
    { Da riscrivere: l'utente con quel nome (com'è stato scritto, senza spazi attorno) e quello con
      quella chiave, dentro Account. Falso se non c'è. }
    function FindByName(const Name: string; Account: TPspUser): Boolean; virtual;
    function FindById(const Id: string; Account: TPspUser): Boolean; virtual;
    { Per il registro del sito: di loro non fanno nulla. Refused riceve il nome provato. }
    procedure Entered(Account: TPspUser); virtual;
    procedure Refused(const Name: string; TooMany: Boolean); virtual;
    procedure Left(Account: TPspUser); virtual;
    { Da riscrivere per avere i token: il nome della base di dati (quello di --db) dove sta la
      tabella psp_tokens. Di suo '': i token non ci sono. }
    function TokenBase: string; virtual;
    { Altri due avvisi per il registro: un token nato, uno revocato (Id lo nomina). }
    procedure TokenIssued(Account: TPspUser; Token: TPspToken); virtual;
    procedure TokenRevoked(Account: TPspUser; const Id: string); virtual;
  public
    constructor Create; override;
    { Controlla nome e parola. plEntered: l'utente è dentro (sessione con identificativo nuovo).
      plRefused: nome che non c'è, utente non attivo o parola sbagliata, senza dire quale.
      plTooMany: troppi tentativi da quell'indirizzo o su quel nome; la parola non è stata nemmeno
      controllata, e RetryAfter dice fra quanti secondi si può riprovare. }
    function Login(const Name, Password: string): TPspLoginResult;
    { ---- il secondo fattore (serve SecondFactor := True, TokenBase e TPspTotpTableStep) ---- }
    { Dopo plSecondFactor: il codice a sei cifre del telefono, oppure un codice di riserva (che
      da quel momento non vale più). plEntered: l'utente è dentro. plRefused: codice sbagliato,
      già usato, o nessuno aveva dato la parola negli ultimi dieci minuti. plTooMany: troppi
      codici sbagliati per quell'utente (MaxCodes ogni WaitSeconds; RetryAfter dice l'attesa). }
    function LoginCode(const Code: string): TPspLoginResult;
    { Che cosa manca a chi ha dato la parola giusta in questa sessione: plSecondFactor (il
      codice), plEnroll (attivare il secondo fattore), plRefused (nessuno è a metà strada). Per
      decidere se mostrare il modulo del codice o rimandare alla pagina d'accesso. }
    function PendingStep: TPspLoginResult;
    { Chi è a metà strada (Id '' se nessuno): per scrivere il suo nome nella pagina. }
    function PendingUser: TPspUser;
    { Come SignIn, ma col secondo fattore: chi l'ha attivo deve ancora dare il codice, chi è
      obbligato deve attivarlo. Per far entrare qualcuno dopo un collegamento di recupero senza
      che la posta diventi un modo per saltare il secondo fattore. }
    function SignInStep(Account: TPspUser): TPspLoginResult;
    { ---- entrare con un fornitore esterno (OpenID Connect: pspoidc) ---- }
    { ExternalBegin dà l'indirizzo del fornitore a cui rimandare il browser, e ricorda nella
      sessione i valori casuali del giro (dieci minuti). Il fornitore rimanda poi all'indirizzo
      di ritorno con «code» e «state»: LoginExternal li riceve, cambia il codice col token
      d'identità, lo controlla, chiede al sito chi è (FindExternal) e lo fa entrare come dopo
      una parola giusta: plEntered, oppure plSecondFactor o plEnroll, perché il secondo fattore
      del sito vale anche per chi arriva da fuori. plRefused: qualcosa non va (ritorno non
      chiesto o chiesto due volte, token non valido, nessun utente del sito, utente non attivo);
      il motivo, per il registro e non per chi sta entrando, è in ExternalReason. plTooMany:
      troppi ritorni da quell'indirizzo. ExternalClaims: ciò che il fornitore ha affermato
      nell'ultimo LoginExternal (nil se non si è arrivati a saperlo). }
    function ExternalBegin(Client: TPspOidcClient): string;
    function LoginExternal(Client: TPspOidcClient; const Code, State: string): TPspLoginResult;
    function ExternalReason: string;
    function ExternalClaims: TPspOidcClaims;
    { Dentro Entered: l'emittente del fornitore esterno da cui arriva chi sta entrando, '' se ha
      dato la parola d'ordine. Vale anche quando fra il ritorno dal fornitore e l'ingresso c'è
      stato il codice del secondo fattore, o la sua attivazione (ExternalClaims lì è nil: è
      un'altra richiesta). }
    function EnteredFrom: string;
    { Attivazione, per chi è entrato o per chi ha ricevuto plEnroll. TotpBegin dà il segreto
      (Base32) da mostrare, lo stesso finché non è confermato; TotpUri lo veste da indirizzo
      «otpauth://» per le applicazioni. TotpConfirm riceve il primo codice che l'applicazione
      mostra: se è giusto il secondo fattore è attivo, Codes riceve i codici di riserva (si
      vedono solo qui: nella base c'è l'impronta) e chi era a metà strada è dentro. }
    function TotpBegin: string;
    function TotpUri(const Issuer: string): string;
    function TotpConfirm(const Code: string; Codes: TList<String>): Boolean;
    { Vero se chi è entrato (o quell'utente) ha il secondo fattore attivo. }
    function TotpActive: Boolean;
    function TotpActiveFor(const UserId: string): Boolean;
    { Chi è entrato ridà un codice (prima di togliere il secondo fattore o di rifare i codici
      di riserva): stesse regole e stesso limite di LoginCode. }
    function TotpCheck(const Code: string): Boolean;
    { Toglie il secondo fattore a chi è entrato, o a un utente (per chi amministra: telefono
      perso). Falso se non l'aveva. Chi è obbligato dovrà riattivarlo al prossimo ingresso. }
    function TotpDisable: Boolean;
    function TotpDisableFor(const UserId: string): Boolean;
    { Dieci codici di riserva nuovi per chi è entrato; quelli di prima non valgono più. }
    procedure TotpNewCodes(Codes: TList<String>);
    function TotpCodesLeft: Int;
    function RetryAfter: Int;
    { Azzera il conto dei tentativi per un nome: chi ha appena scelto una parola nuova da un
      collegamento di recupero non deve aspettare per i tentativi di prima. }
    procedure ClearAttempts(const Name: string);
    { Fa entrare un utente senza chiedere la parola: dopo che l'ha appena scelta (registrazione,
      collegamento di recupero). }
    procedure SignIn(Account: TPspUser);
    procedure Logout;
    { Tornare dove si voleva andare. RememberReturn ricorda in sessione l'indirizzo chiesto da chi
      non è entrato (lo fa da sé una regola <protect> che rimanda alla pagina d'accesso; una
      guardia del sito può farlo allo stesso modo). ReturnAddress, dopo l'ingresso, lo restituisce
      una volta sola; Fallback se non c'è. Si ricordano solo richieste GET e solo indirizzi del
      sito (una «/» sola in testa, niente «\», al più 2000 caratteri): mai un indirizzo esterno. }
    procedure RememberReturn(const Address: string);
    function ReturnAddress(const Fallback: string): string;
    { Chi è dentro ha appena cambiato la sua parola, e la versione dell'utente è cresciuta: questa
      sessione resta sua (con un identificativo nuovo), le altre e i suoi token cadono. Chi è
      dentro va riconosciuto prima del cambio (Authenticated, CurrentUser): dopo, la sessione porta
      la versione vecchia e non varrebbe più. }
    procedure KeepSession(NewVersion: Int);
    { Chi è entrato, riletto dal sito una volta per richiesta: chi è stato disattivato o ha cambiato
      parola non è più dentro. Mai nil: se non è entrato nessuno, Id è ''. }
    function CurrentUser: TPspUser;
    function Authenticated: Boolean;
    function HasRole(const Role: string): Boolean;
    { Per il dispatcher, su un indirizzo dichiarato API (api="true"): lì il token dei moduli non
      c'è, quindi la sessione del browser non deve dire chi è (un altro sito potrebbe far partire
      la richiesta col cookie del visitatore). Dopo, CurrentUser non guarda la sessione e non si
      entra con Login. }
    procedure IgnoreSession;
    { ---- i token personali per le API (serve TokenBase) ---- }
    { Un token nuovo per chi è entrato con la sessione: il testo da mandare in «Authorization:
      Bearer …», che si vede solo qui. Name lo descrive; Scope sono gli ambiti (parole separate da
      virgole o spazi: «lettura scrittura»; '' = nessuno); DaysValid i giorni di vita, 0 = senza
      scadenza. Vale finché non è revocato o scaduto e finché l'utente è attivo e non cambia
      parola. Un dato sbagliato è un'eccezione col motivo. }
    function IssueToken(const Name, Scope: string; DaysValid: Int): string;
    { I token non revocati di chi è entrato, per nome. }
    function Tokens: TList<TPspToken>;
    { Revoca un token di chi è entrato; falso se non è suo o non c'è. }
    function RevokeToken(const Id: string): Boolean;
    { Revoca tutti i token di un utente (per chi amministra): quanti erano. }
    function RevokeTokensOf(const UserId: string): Int;
    { Vero se la richiesta si è presentata con un token (su un indirizzo API). }
    function ViaToken: Boolean;
    { Vero se chi è entrato può fare ciò che quell'ambito dice: con un token, se il token ce l'ha;
      con la sessione sempre (lì decidono i ruoli). }
    function HasScope(const Scope: string): Boolean;
    { L'identificativo (non segreto) del token di questa richiesta, '' se non è entrata con un token:
      per scrivere nel registro del sito con quale token è stata fatta una cosa. }
    function TokenId: string;
    { Troppi token sbagliati da questo indirizzo (MaxTokenFailures ogni WaitSeconds): i token non
      si guardano nemmeno, nemmeno quelli giusti, e questo dice fra quanti secondi si riparte
      (0 se non è così). Il dispatcher risponde 429 con Retry-After sugli indirizzi protetti. }
    function TokenRetryAfter: Int;
    { Toglie dalla tabella i token revocati e quelli scaduti da più di Days giorni: quanti. Lo fa
      da sé IssueToken (con PspTokenKeepDays), così la tabella non cresce senza che nessuno la
      guardi. }
    function PurgeTokens(Days: Int): Int;
    { Valori che valgono una volta sola e scadono: il collegamento per una parola nuova, la
      conferma di un indirizzo di posta, un invito. Stanno nella base dei token (TokenBase,
      tabella psp_once), e non serve essere entrati.
      IssueOnce dà il valore da mandare (64 cifre: nella base resta la sua impronta); Purpose
      dice a che cosa serve (un valore nato per una cosa non vale per un'altra), Payload ciò che
      porta con sé (la chiave dell'utente), Minutes per quanto vale. PeekOnce dice se vale
      ancora, senza usarlo (per mostrare il modulo); ConsumeOnce lo usa: vero una volta sola,
      anche fra due richieste insieme. DropOnce toglie tutti quelli di uno scopo con quel
      Payload (gli altri collegamenti dello stesso utente): quanti. }
    function IssueOnce(const Purpose, Payload: string; Minutes: Int): string;
    function PeekOnce(const Purpose, Value: string; out Payload: string): Boolean;
    function ConsumeOnce(const Purpose, Value: string; out Payload: string): Boolean;
    function DropOnce(const Purpose, Payload: string): Int;
    { Quanti tentativi ogni WaitSeconds: per indirizzo (chi prova da un posto solo) e per nome (chi
      prova lo stesso nome da molti indirizzi). Si cambiano nel costruttore della classe del sito. }
    property MaxTokenFailures: Int read FMaxTokenFailures write FMaxTokenFailures;
    { Il secondo fattore è acceso per questo sito (di suo no). MaxCodes: quanti codici sbagliati
      per utente ogni WaitSeconds. }
    property SecondFactor: Boolean read FSecondFactor write FSecondFactor;
    property MaxCodes: Int read FMaxCodes write FMaxCodes;
    property MaxPerAddress: Int read FMaxPerAddress write FMaxPerAddress;
    property MaxPerName: Int read FMaxPerName write FMaxPerName;
    property WaitSeconds: Int read FWaitSeconds write FWaitSeconds;
  end;

{ I depositi nella base, della libreria authdb, coi nomi delle tabelle del motore (psp_tokens,
  psp_once, psp_totp, psp_totp_codes): per un programma che li vuole usare fuori da una richiesta,
  su una connessione sua. }
function PspTokenStore: TTokenStore;
function PspOnceStore: TOnceStore;
function PspSecondFactorStore: TSecondFactorStore;
{ Il testo italiano di un errore dei depositi (EAuthStore). }
function PspStoreText(Fault: TStoreFault; const Detail: string): string;

implementation

const
  AddressKeyPrefix = 'psp-auth-address:';
  NameKeyPrefix = 'psp-auth-name:';
  { Un'impronta ben fatta di nessuna parola: per un nome che non c'è si calcola lo stesso, così il
    tempo della risposta non dice se l'utente esiste. }
  DummySalt = '00112233445566778899aabbccddeeff';
  DummyDigest = '0123456789abcdef0123456789abcdef01234567';

function DummyHash: string;
begin
  Result := 'pbkdf2-sha1$' + IntToStr(PspPasswordRounds) + '$' + DummySalt + '$' + DummyDigest;
end;

var
  { I depositi della libreria: non tengono né connessione né stato, li usano tutte le richieste. }
  SharedTokenStore: TTokenStore;
  SharedOnceStore: TOnceStore;
  SharedSecondFactorStore: TSecondFactorStore;

function PspTokenStore: TTokenStore;
begin
  Result := SharedTokenStore;
end;

function PspOnceStore: TOnceStore;
begin
  Result := SharedOnceStore;
end;

function PspSecondFactorStore: TSecondFactorStore;
begin
  Result := SharedSecondFactorStore;
end;

function PspStoreText(Fault: TStoreFault; const Detail: string): string;
begin
  case Fault of
    sfTableName: Result := 'il nome di una tabella è fatto di lettere, cifre e trattini bassi: ' + Detail;
    sfTokenName: Result := 'il nome del token ha da 1 a 100 caratteri';
    sfScopeWord: Result := 'un ambito è fatto di lettere, cifre e - _ . : (' + Detail + ')';
    sfScopeTooLong: Result := 'troppi ambiti';
    sfTokenDays: Result := 'i giorni di vita vanno da 0 (senza scadenza) a 3660';
    sfTooManyTokens: Result := 'ci sono già ' + Detail + ' token: prima se ne revoca uno';
    sfPurgeDays: Result := 'PurgeTokens: i giorni non sono negativi';
    sfOncePurpose: Result := 'IssueOnce: lo scopo ha da 1 a 64 caratteri';
    sfOncePayload: Result := 'IssueOnce: ciò che il valore porta con sé ha al più 190 caratteri';
    sfOnceMinutes: Result := 'IssueOnce: i minuti vanno da 1 a 525600 (un anno)';
  else
    Result := 'TotpBegin: il secondo fattore è già attivo (prima va tolto)';
  end;
end;

procedure TPspTokenTableStep.Run(Connection: TDbConnection);
begin
  Connection.Exec(PspTokenTableSql);
end;

procedure TPspOnceTableStep.Run(Connection: TDbConnection);
begin
  Connection.Exec(PspOnceTableSql);
end;

procedure TPspTotpTableStep.Run(Connection: TDbConnection);
begin
  Connection.Exec(PspTotpTableSql);
  Connection.Exec(PspTotpCodesTableSql);
end;

procedure TPspUser.Clear;
begin
  Id := '';
  Name := '';
  PasswordHash := '';
  Roles := '';
  Active := False;
  Version := 0;
end;

function TPspUser.HasRole(const Role: string): Boolean;
var
  Wanted: string;
begin
  Wanted := LowerCase(Trim(Role));
  if (Wanted = '') or (Pos(' ', Wanted) >= 0) or (Pos(',', Wanted) >= 0) then
    Exit(False);
  Result := Pos(' ' + Wanted + ' ', ' ' + ReplaceAll(LowerCase(Roles), ',', ' ') + ' ') >= 0;
end;

constructor TPspAuth.Create;
begin
  inherited Create();
  FCurrent := nil;
  FResolved := False;
  FRetryKey := '';
  FStateless := False;
  FViaToken := False;
  FTokenScope := '';
  FTokenId := '';
  FTokenBlocked := False;
  FMaxTokenFailures := 20;
  FSecondFactor := False;
  FEnteredFrom := '';
  FMaxCodes := 5;
  FMaxPerAddress := 5;
  FMaxPerName := 10;
  FWaitSeconds := 300;
end;

function TPspAuth.Page: TPspBeanContext;
begin
  if Self.Context = nil then
    raise Exception.Create(Self.ClassName + ': l''accesso vive dentro una richiesta (scope="request"), non fuori');
  Result := Self.Context;
end;

function TPspAuth.FindByName(const Name: string; Account: TPspUser): Boolean;
begin
  raise Exception.Create(Self.ClassName + ': manca FindByName');
end;

function TPspAuth.FindById(const Id: string; Account: TPspUser): Boolean;
begin
  raise Exception.Create(Self.ClassName + ': manca FindById');
end;

procedure TPspAuth.Entered(Account: TPspUser);
begin
end;

procedure TPspAuth.Refused(const Name: string; TooMany: Boolean);
begin
end;

procedure TPspAuth.Left(Account: TPspUser);
begin
end;

function TPspAuth.TokenBase: string;
begin
  Result := '';
end;

procedure TPspAuth.TokenIssued(Account: TPspUser; Token: TPspToken);
begin
end;

procedure TPspAuth.TokenRevoked(Account: TPspUser; const Id: string);
begin
end;

procedure TPspAuth.IgnoreSession;
begin
  if FStateless then
    Exit;
  FStateless := True;
  { chi è lo dirà il token, alla prima domanda }
  FCurrent := nil;
  FResolved := False;
end;

procedure TPspAuth.Forget;
begin
  FCurrent := TPspUser.Create();
  FCurrent.Clear();
  FResolved := True;
end;

function TPspAuth.Login(const Name, Password: string): TPspLoginResult;
var
  Given, AddressKey, NameKey: string;
  Found: TPspUser;
  Right: Boolean;
begin
  if FStateless then
    raise Exception.Create(Self.ClassName + ': su un indirizzo API non si entra con la sessione');
  Given := Trim(Name);
  AddressKey := AddressKeyPrefix + ServerVariable('REMOTE_ADDR');
  NameKey := NameKeyPrefix + LowerCase(Given);
  { oltre il limite la parola non viene nemmeno controllata: il controllo costa, ed è ciò che chi
    prova a indovinare vuole ripetere }
  FRetryKey := '';
  if not Page().RateLimit(AddressKey, FMaxPerAddress, FWaitSeconds) then
    FRetryKey := AddressKey
  else if not Page().RateLimit(NameKey, FMaxPerName, FWaitSeconds) then
    FRetryKey := NameKey;
  if FRetryKey <> '' then
  begin
    Refused(Given, True);
    Exit(plTooMany);
  end;
  Found := TPspUser.Create();
  Found.Clear();
  Right := False;
  if (Given <> '') and FindByName(Given, Found) and Found.Active and (Found.Id <> '') then
    Right := PspPasswordCheck(Password, Found.PasswordHash)
  else
    PspPasswordCheck(Password, DummyHash());
  if not Right then
  begin
    Refused(Given, False);
    Exit(plRefused);
  end;
  Page().RateClear(AddressKey);
  Page().RateClear(NameKey);
  Result := SignInStep(Found);
end;

function TPspAuth.SecondFactorRequired(Account: TPspUser): Boolean;
begin
  Result := False;
end;

procedure TPspAuth.TotpChanged(const UserId: string; Active: Boolean);
begin
end;

function NowSeconds: Int64;
begin
  Result := InstantNow().ToUnixMillis() div 1000;
end;

procedure TPspAuth.SetPending(Account: TPspUser);
begin
  SetSession(PspAuthSessionPending, PspText(IntToStr(NowSeconds()) + ':' + Account.Id));
  SetSession(PspAuthSessionPendingFrom, PspText(FEnteredFrom));
end;

{ Chi era a metà strada sta per entrare: da dove era arrivato, e la sessione non lo ricorda più. }
procedure TPspAuth.PendingEnds;
begin
  FEnteredFrom := SessionText(PspAuthSessionPendingFrom);
  SetSession(PspAuthSessionPending, PspText(''));
  SetSession(PspAuthSessionPendingFrom, PspText(''));
end;

function TPspAuth.SignInStep(Account: TPspUser): TPspLoginResult;
begin
  if (Account = nil) or (Account.Id = '') then
    raise Exception.Create(Self.ClassName + '.SignInStep: l''utente non ha una chiave');
  if FStateless then
    raise Exception.Create(Self.ClassName + ': su un indirizzo API non si entra con la sessione');
  if FSecondFactor and TotpActiveFor(Account.Id) then
  begin
    SetPending(Account);
    Result := plSecondFactor;
  end
  else if FSecondFactor and SecondFactorRequired(Account) then
  begin
    NeedTokenBase();
    SetPending(Account);
    Result := plEnroll;
  end
  else
  begin
    SignIn(Account);
    Result := plEntered;
  end;
end;

function TPspAuth.FindExternal(Claims: TPspOidcClaims; Account: TPspUser): Boolean;
begin
  Result := False;
end;

function TPspAuth.ExternalReason: string;
begin
  Result := FExternalReason;
end;

function TPspAuth.ExternalClaims: TPspOidcClaims;
begin
  Result := FExternalClaims;
end;

function TPspAuth.EnteredFrom: string;
begin
  Result := FEnteredFrom;
end;

{ Il fornitore e il sito come li conosce questo oggetto: un ritorno vale solo per chi è partito
  verso lo stesso fornitore. }
function ExternalMark(Client: TPspOidcClient): string;
begin
  Result := PspTokenHash(Client.Issuer + ' ' + Client.ClientId);
end;

function TPspAuth.ExternalBegin(Client: TPspOidcClient): string;
var
  State, Nonce, Verifier: string;
begin
  if FStateless then
    raise Exception.Create(Self.ClassName + ': su un indirizzo API non si entra con la sessione');
  State := PspRandomToken();
  Nonce := PspRandomToken();
  Verifier := PspRandomToken();
  { prima l'indirizzo: se il fornitore non risponde non resta nulla in sessione }
  Result := Client.AuthorizationUrl(State, Nonce, Verifier);
  SetSession(PspAuthSessionExternal, PspText(IntToStr(NowSeconds()) + ':' + State + ':' + Nonce + ':' + Verifier
    + ':' + ExternalMark(Client)));
end;

{ Il pezzo numero Index (da 0) di un testo diviso da due punti; '' se non c'è. }
function ColonPiece(const Text: string; Index: Int): string;
var
  Position, Start, Seen: Int;
begin
  Result := '';
  Start := 0;
  Seen := 0;
  for Position := 0 to Length(Text) do
    if (Position = Length(Text)) or (Text[Position] = 58) then
    begin
      if Seen = Index then
        Result := Copy(Text, Start, Position - Start);
      Seen := Seen + 1;
      Start := Position + 1;
    end;
end;

{ Uguali, senza fermarsi alla prima differenza. }
function SameSecret(const Left, Right: string): Boolean;
var
  Position, Difference: Int;
begin
  Difference := Length(Left) xor Length(Right);
  for Position := 0 to Length(Left) - 1 do
    if Position < Length(Right) then
      Difference := Difference or (Left[Position] xor Right[Position]);
  Result := Difference = 0;
end;

function TPspAuth.LoginExternal(Client: TPspOidcClient; const Code, State: string): TPspLoginResult;
var
  Kept, AddressKey, Shown: string;
  Since: Int64;
  Found: TPspUser;
begin
  if FStateless then
    raise Exception.Create(Self.ClassName + ': su un indirizzo API non si entra con la sessione');
  FExternalReason := '';
  FExternalClaims := nil;
  AddressKey := PspAuthExternalRateKey + ServerVariable('REMOTE_ADDR');
  FRetryKey := '';
  if not Page().RateLimit(AddressKey, FMaxPerAddress * 4, FWaitSeconds) then
  begin
    FRetryKey := AddressKey;
    FExternalReason := 'troppi ritorni dal fornitore da questo indirizzo';
    Refused('', True);
    Exit(plTooMany);
  end;
  { ciò che la sessione ricorda vale una volta: lo si toglie prima di guardarlo }
  Kept := SessionText(PspAuthSessionExternal);
  if Kept <> '' then
    SetSession(PspAuthSessionExternal, PspText(''));
  Since := 0;
  if (Kept = '') or not PspParseInteger(ColonPiece(Kept, 0), Since) then
    FExternalReason := 'ritorno dal fornitore senza una partenza da questa sessione'
  else if (NowSeconds() - Since > PspPendingSeconds) or (NowSeconds() < Since) then
    FExternalReason := 'ritorno dal fornitore dopo più di dieci minuti'
  else if not SameSecret(ColonPiece(Kept, 4), ExternalMark(Client)) then
    FExternalReason := 'ritorno da un fornitore diverso da quello di partenza'
  else if (State = '') or not SameSecret(ColonPiece(Kept, 1), State) then
    FExternalReason := 'ritorno dal fornitore con uno «state» che non è il nostro'
  else if Code = '' then
    FExternalReason := 'il fornitore non ha dato un codice';
  if FExternalReason = '' then
    try
      FExternalClaims := Client.Redeem(Code, ColonPiece(Kept, 3), ColonPiece(Kept, 2));
    except
      on Problem: Exception do
      begin
        FExternalClaims := nil;
        FExternalReason := Problem.Message;
      end;
    end;
  Found := TPspUser.Create();
  Found.Clear();
  Shown := '';
  if FExternalReason = '' then
  begin
    Shown := FExternalClaims.Email;
    if Shown = '' then
      Shown := FExternalClaims.Subject;
    if not FindExternal(FExternalClaims, Found) or (Found.Id = '') then
      FExternalReason := 'nessun utente del sito per chi arriva dal fornitore'
    else if not Found.Active then
      FExternalReason := 'utente non attivo';
  end;
  if FExternalReason <> '' then
  begin
    Refused(Shown, False);
    Exit(plRefused);
  end;
  Page().RateClear(AddressKey);
  FEnteredFrom := FExternalClaims.Issuer;
  Result := SignInStep(Found);
end;

function TPspAuth.PendingUser: TPspUser;
var
  Text, Id: string;
  Colon: Int;
  Since: Int64;
  Found: TPspUser;
begin
  Result := TPspUser.Create();
  Result.Clear();
  if FStateless then
    Exit;
  Text := SessionText(PspAuthSessionPending);
  if Text = '' then
    Exit;
  Colon := Pos(':', Text);
  Since := 0;
  Id := '';
  if (Colon > 0) and PspParseInteger(Copy(Text, 0, Colon), Since) then
    Id := Copy(Text, Colon + 1, Length(Text) - Colon - 1);
  Found := TPspUser.Create();
  Found.Clear();
  if (Id <> '') and (NowSeconds() - Since <= PspPendingSeconds) and (NowSeconds() >= Since)
    and FindById(Id, Found) and Found.Active and (Found.Id <> '') then
    Result := Found
  else
    { troppo tardi, o l'utente non c'è più: si riparte dalla parola }
    SetSession(PspAuthSessionPending, PspText(''));
end;

function TPspAuth.PendingStep: TPspLoginResult;
var
  Waiting: TPspUser;
begin
  Result := plRefused;
  if not FSecondFactor then
    Exit;
  Waiting := PendingUser();
  if Waiting.Id = '' then
    Exit;
  if TotpActiveFor(Waiting.Id) then
    Result := plSecondFactor
  else
    Result := plEnroll;
end;

{ La connessione della base dei token, per i depositi della libreria authdb: è quella della
  pagina, quindi sta dentro la sua transazione se ne ha una aperta, e si chiude con lei. }
function TPspAuth.StoreConnection: TDbConnection;
begin
  Result := Db().Connection(NeedTokenBase());
end;

function TPspAuth.TotpActiveFor(const UserId: string): Boolean;
var
  Connection: TDbConnection;
begin
  Result := False;
  if not FSecondFactor or (UserId = '') then
    Exit;
  Connection := StoreConnection();
  try
    Result := PspSecondFactorStore().IsActive(Connection, UserId);
  except
    on E: EAuthStore do
      raise Exception.Create(PspStoreText(E.Fault, E.Detail));
    on E: Exception do
      raise EPspDbError.Create(PspDbText(E.Message));
  end;
end;

function TPspAuth.TotpActive: Boolean;
begin
  Result := (CurrentUser().Id <> '') and TotpActiveFor(CurrentUser().Id);
end;

function TPspAuth.VerifyCode(Account: TPspUser; const Code: string): Boolean;
var
  Connection: TDbConnection;
begin
  Connection := StoreConnection();
  try
    Result := PspSecondFactorStore().Verify(Connection, Account.Id, Code, NowSeconds());
  except
    on E: EAuthStore do
      raise Exception.Create(PspStoreText(E.Fault, E.Detail));
    on E: Exception do
      raise EPspDbError.Create(PspDbText(E.Message));
  end;
end;

function TPspAuth.LoginCode(const Code: string): TPspLoginResult;
var
  Waiting: TPspUser;
  Key: string;
begin
  FRetryKey := '';
  Waiting := PendingUser();
  if (Waiting.Id = '') or not TotpActiveFor(Waiting.Id) then
    Exit(plRefused);
  Key := PspAuthCodeRateKey + Waiting.Id;
  if not Page().RateLimit(Key, FMaxCodes, FWaitSeconds) then
  begin
    FRetryKey := Key;
    Refused(Waiting.Name, True);
    Exit(plTooMany);
  end;
  if not VerifyCode(Waiting, Code) then
  begin
    Refused(Waiting.Name, False);
    Exit(plRefused);
  end;
  Page().RateClear(Key);
  PendingEnds();
  SignIn(Waiting);
  Result := plEntered;
end;

function TPspAuth.TotpCheck(const Code: string): Boolean;
var
  Inside: TPspUser;
  Key: string;
begin
  Result := False;
  FRetryKey := '';
  Inside := NeedInside('TotpCheck');
  Key := PspAuthCodeRateKey + Inside.Id;
  if not Page().RateLimit(Key, FMaxCodes, FWaitSeconds) then
    FRetryKey := Key
  else if VerifyCode(Inside, Code) then
  begin
    Page().RateClear(Key);
    Result := True;
  end;
end;

{ Chi attiva: chi è entrato con la sessione, oppure chi è a metà strada. }
function TPspAuth.TotpSubject(const What: string): TPspUser;
begin
  if not FSecondFactor then
    raise Exception.Create(Self.ClassName + '.' + What + ': il secondo fattore non è acceso (SecondFactor)');
  if FStateless then
    raise Exception.Create(What + ': non da un indirizzo API');
  Result := CurrentUser();
  if Result.Id = '' then
    Result := PendingUser();
  if Result.Id = '' then
    raise Exception.Create(What + ': serve essere entrati, o aver appena dato la parola d''ordine');
end;

function TPspAuth.TotpBegin: string;
var
  Subject: TPspUser;
  Connection: TDbConnection;
begin
  Subject := TotpSubject('TotpBegin');
  Connection := StoreConnection();
  try
    Result := PspSecondFactorStore().Start(Connection, Subject.Id, NowSeconds());
  except
    on E: EAuthStore do
      raise Exception.Create(PspStoreText(E.Fault, E.Detail));
    on E: Exception do
      raise EPspDbError.Create(PspDbText(E.Message));
  end;
end;

function TPspAuth.TotpUri(const Issuer: string): string;
begin
  Result := PspTotpUri(Issuer, TotpSubject('TotpUri').Name, TotpBegin());
end;

function TPspAuth.TotpConfirm(const Code: string; Codes: TList<String>): Boolean;
var
  Subject: TPspUser;
  Halfway: Boolean;
  Connection: TDbConnection;
begin
  Subject := TotpSubject('TotpConfirm');
  Halfway := CurrentUser().Id = '';
  Connection := StoreConnection();
  try
    Result := PspSecondFactorStore().Confirm(Connection, Subject.Id, Code, NowSeconds(), Codes);
  except
    on E: EAuthStore do
      raise Exception.Create(PspStoreText(E.Fault, E.Detail));
    on E: Exception do
      raise EPspDbError.Create(PspDbText(E.Message));
  end;
  if not Result then
    Exit;
  TotpChanged(Subject.Id, True);
  if Halfway then
  begin
    PendingEnds();
    SignIn(Subject);
  end;
end;

procedure TPspAuth.TotpNewCodes(Codes: TList<String>);
var
  Inside: TPspUser;
  Connection: TDbConnection;
begin
  Inside := NeedInside('TotpNewCodes');
  if not TotpActiveFor(Inside.Id) then
    raise Exception.Create('TotpNewCodes: il secondo fattore non è attivo');
  Connection := StoreConnection();
  try
    PspSecondFactorStore().NewBackupCodes(Connection, Inside.Id, Codes);
  except
    on E: EAuthStore do
      raise Exception.Create(PspStoreText(E.Fault, E.Detail));
    on E: Exception do
      raise EPspDbError.Create(PspDbText(E.Message));
  end;
end;

function TPspAuth.TotpCodesLeft: Int;
var
  Inside: TPspUser;
  Connection: TDbConnection;
begin
  Result := 0;
  Inside := NeedInside('TotpCodesLeft');
  if not FSecondFactor then
    Exit;
  Connection := StoreConnection();
  try
    Result := PspSecondFactorStore().BackupCodesLeft(Connection, Inside.Id);
  except
    on E: EAuthStore do
      raise Exception.Create(PspStoreText(E.Fault, E.Detail));
    on E: Exception do
      raise EPspDbError.Create(PspDbText(E.Message));
  end;
end;

function TPspAuth.TotpDisableFor(const UserId: string): Boolean;
var
  Connection: TDbConnection;
begin
  Result := False;
  if not FSecondFactor or (UserId = '') then
    Exit;
  Connection := StoreConnection();
  try
    Result := PspSecondFactorStore().Disable(Connection, UserId);
  except
    on E: EAuthStore do
      raise Exception.Create(PspStoreText(E.Fault, E.Detail));
    on E: Exception do
      raise EPspDbError.Create(PspDbText(E.Message));
  end;
  if Result then
    TotpChanged(UserId, False);
end;

function TPspAuth.TotpDisable: Boolean;
begin
  Result := TotpDisableFor(NeedInside('TotpDisable').Id);
end;

procedure TPspAuth.ClearAttempts(const Name: string);
begin
  Page().RateClear(NameKeyPrefix + LowerCase(Trim(Name)));
end;

function TPspAuth.TokenId: string;
begin
  CurrentUser();
  Result := FTokenId;
end;

function TPspAuth.RetryAfter: Int;
begin
  Result := 0;
  if FRetryKey <> '' then
    Result := Page().RateRetryAfter(FRetryKey);
end;

procedure TPspAuth.SignIn(Account: TPspUser);
begin
  if (Account = nil) or (Account.Id = '') then
    raise Exception.Create(Self.ClassName + '.SignIn: l''utente non ha una chiave');
  if FStateless then
    raise Exception.Create(Self.ClassName + ': su un indirizzo API non si entra con la sessione');
  { identificativo di sessione nuovo: quello di prima dell'ingresso non vale più }
  Page().RenewSession();
  SetSession(PspAuthSessionId, PspText(Account.Id));
  SetSession(PspAuthSessionVersion, PspText(IntToStr(Account.Version)));
  FCurrent := Account;
  FResolved := True;
  Entered(Account);
end;

{ Un indirizzo di questo sito, che si può dare a un rimando senza portare altrove. }
function SafeReturn(const Address: string): Boolean;
var
  Index: Int;
begin
  Result := (Address <> '') and (Length(Address) <= 2000) and (Address[0] = 47) and (Copy(Address, 0, 2) <> '//')
    and (Pos('\', Address) < 0);
  if Result then
    for Index := 0 to Length(Address) - 1 do
      if (Address[Index] <= 32) or (Address[Index] = 127) then
        Exit(False);
end;

procedure TPspAuth.RememberReturn(const Address: string);
begin
  if FStateless or (ServerVariable('REQUEST_METHOD') <> 'GET') or not SafeReturn(Address) then
    Exit;
  SetSession(PspAuthSessionReturn, PspText(Address));
end;

function TPspAuth.ReturnAddress(const Fallback: string): string;
begin
  Result := '';
  if not FStateless then
  begin
    Result := SessionText(PspAuthSessionReturn);
    if Result <> '' then
      SetSession(PspAuthSessionReturn, PspText(''));
  end;
  if not SafeReturn(Result) then
    Result := Fallback;
end;

procedure TPspAuth.Logout;
var
  Leaving: TPspUser;
begin
  Leaving := CurrentUser();
  if FStateless then
    Exit;
  { anche chi era a metà strada (parola data, codice no) smette di esserlo }
  if SessionText(PspAuthSessionPending) <> '' then
    SetSession(PspAuthSessionPending, PspText(''));
  if SessionText(PspAuthSessionExternal) <> '' then
    SetSession(PspAuthSessionExternal, PspText(''));
  if Leaving.Id = '' then
    Exit;
  SetSession(PspAuthSessionId, PspText(''));
  SetSession(PspAuthSessionVersion, PspText(''));
  Page().RenewSession();
  Forget();
  Left(Leaving);
end;

procedure TPspAuth.ResolveSession;
var
  Id: string;
  Found: TPspUser;
begin
  Id := SessionText(PspAuthSessionId);
  if Id = '' then
    Exit;
  Found := TPspUser.Create();
  Found.Clear();
  if FindById(Id, Found) and Found.Active and (Found.Id <> '')
    and (SessionText(PspAuthSessionVersion) = IntToStr(Found.Version)) then
    FCurrent := Found
  else
  begin
    { disattivato, tolto, o la parola è cambiata: la sessione non dice più nessuno }
    SetSession(PspAuthSessionId, PspText(''));
    SetSession(PspAuthSessionVersion, PspText(''));
  end;
end;

{ Il token di «Authorization: Bearer …», se ha la forma giusta; altrimenti ''. }
function BearerOf(const Header: string): string;
var
  Given: string;
begin
  Result := '';
  Given := Trim(Header);
  if LowerCase(Copy(Given, 0, 7)) <> 'bearer ' then
    Exit;
  Given := Trim(Copy(Given, 7, Length(Given) - 7));
  if PspTokenStore().WellFormed(Given) then
    Result := Given;
end;

function TPspAuth.ReadToken(const Given: string): Boolean;
var
  UserId: string;
  Version, Now: Int64;
  Token: TPspToken;
  Found: TPspUser;
  Connection: TDbConnection;
begin
  Result := False;
  Now := NowSeconds();
  { la connessione della pagina, con un'istruzione sua: quella principale può essere a metà nelle
    mani di un DAO }
  Connection := Db().Connection(TokenBase());
  try
    if not PspTokenStore().Find(Connection, Given, Now, UserId, Version, Token) then
      Exit;
  except
    on E: EAuthStore do
      raise Exception.Create(PspStoreText(E.Fault, E.Detail));
    on E: Exception do
      raise EPspDbError.Create(PspDbText(E.Message));
  end;
  Found := TPspUser.Create();
  Found.Clear();
  if not (FindById(UserId, Found) and Found.Active and (Found.Id <> '') and (Int64(Found.Version) = Version)) then
    Exit;
  FCurrent := Found;
  FViaToken := True;
  FTokenScope := Token.Scope;
  FTokenId := Token.Id;
  Result := True;
  try
    PspTokenStore().Touch(Connection, Token, Now);
  except
    on E: EAuthStore do
      raise Exception.Create(PspStoreText(E.Fault, E.Detail));
    on E: Exception do
      raise EPspDbError.Create(PspDbText(E.Message));
  end;
end;

{ Il token della richiesta. Uno sbagliato (forma, segreto, scaduto, revocato, di un utente che non
  vale più) conta per l'indirizzo di chi chiama; oltre il limite non si guarda più nulla, per non
  lasciar provare segreti a volontà. Uno giusto non azzera il conto: chi ha un token suo non deve
  poterlo usare per ricominciare a provare. }
procedure TPspAuth.ResolveToken;
var
  Header, Key: string;
begin
  if TokenBase() = '' then
    Exit;
  Header := Trim(ServerVariable('HTTP_AUTHORIZATION'));
  if LowerCase(Copy(Header, 0, 7)) <> 'bearer ' then
    Exit;
  Key := PspAuthTokenRateKey + ServerVariable('REMOTE_ADDR');
  if Page().RateOver(Key, FMaxTokenFailures) then
  begin
    FTokenBlocked := True;
    Exit;
  end;
  if (BearerOf(Header) = '') or not ReadToken(BearerOf(Header)) then
    Page().RateLimit(Key, FMaxTokenFailures, FWaitSeconds);
end;

function TPspAuth.TokenRetryAfter: Int;
begin
  CurrentUser();
  Result := 0;
  if FTokenBlocked then
  begin
    Result := Page().RateRetryAfter(PspAuthTokenRateKey + ServerVariable('REMOTE_ADDR'));
    if Result < 1 then
      Result := 1;
  end;
end;

function TPspAuth.IssueOnce(const Purpose, Payload: string; Minutes: Int): string;
var
  Connection: TDbConnection;
begin
  Connection := StoreConnection();
  try
    Result := PspOnceStore().Issue(Connection, Purpose, Payload, Minutes, NowSeconds());
  except
    on E: EAuthStore do
      raise Exception.Create(PspStoreText(E.Fault, E.Detail));
    on E: Exception do
      raise EPspDbError.Create(PspDbText(E.Message));
  end;
end;

function TPspAuth.PeekOnce(const Purpose, Value: string; out Payload: string): Boolean;
var
  Connection: TDbConnection;
begin
  Payload := '';
  Connection := StoreConnection();
  try
    Result := PspOnceStore().Peek(Connection, Purpose, Value, NowSeconds(), Payload);
  except
    on E: EAuthStore do
      raise Exception.Create(PspStoreText(E.Fault, E.Detail));
    on E: Exception do
      raise EPspDbError.Create(PspDbText(E.Message));
  end;
end;

function TPspAuth.ConsumeOnce(const Purpose, Value: string; out Payload: string): Boolean;
var
  Connection: TDbConnection;
begin
  Payload := '';
  Connection := StoreConnection();
  try
    Result := PspOnceStore().Consume(Connection, Purpose, Value, NowSeconds(), Payload);
  except
    on E: EAuthStore do
      raise Exception.Create(PspStoreText(E.Fault, E.Detail));
    on E: Exception do
      raise EPspDbError.Create(PspDbText(E.Message));
  end;
end;

function TPspAuth.DropOnce(const Purpose, Payload: string): Int;
var
  Connection: TDbConnection;
begin
  Connection := StoreConnection();
  try
    Result := PspOnceStore().Drop(Connection, Purpose, Payload);
  except
    on E: EAuthStore do
      raise Exception.Create(PspStoreText(E.Fault, E.Detail));
    on E: Exception do
      raise EPspDbError.Create(PspDbText(E.Message));
  end;
end;

function TPspAuth.PurgeTokens(Days: Int): Int;
var
  Connection: TDbConnection;
begin
  if Days < 0 then
    raise Exception.Create('PurgeTokens: i giorni non sono negativi');
  Connection := StoreConnection();
  try
    Result := PspTokenStore().Purge(Connection, Days, NowSeconds());
  except
    on E: EAuthStore do
      raise Exception.Create(PspStoreText(E.Fault, E.Detail));
    on E: Exception do
      raise EPspDbError.Create(PspDbText(E.Message));
  end;
end;

function TPspAuth.CurrentUser: TPspUser;
begin
  if not FResolved then
  begin
    Forget();
    if FStateless then
      ResolveToken()
    else
      ResolveSession();
  end;
  Result := FCurrent;
end;

procedure TPspAuth.KeepSession(NewVersion: Int);
var
  Account: TPspUser;
begin
  Account := NeedInside('KeepSession');
  Account.Version := NewVersion;
  Page().RenewSession();
  SetSession(PspAuthSessionVersion, PspText(IntToStr(NewVersion)));
end;

function TPspAuth.Authenticated: Boolean;
begin
  Result := CurrentUser().Id <> '';
end;

function TPspAuth.HasRole(const Role: string): Boolean;
begin
  Result := CurrentUser().HasRole(Role);
end;

function TPspAuth.ViaToken: Boolean;
begin
  Result := (CurrentUser().Id <> '') and FViaToken;
end;

function TPspAuth.HasScope(const Scope: string): Boolean;
begin
  if CurrentUser().Id = '' then
    Exit(False);
  if not FViaToken then
    Exit(True);
  Result := TokenScopeHas(FTokenScope, Scope);
end;

function TPspAuth.NeedTokenBase: string;
begin
  Result := TokenBase();
  if Result = '' then
    raise Exception.Create(Self.ClassName + ': i token non sono accesi (manca TokenBase)');
end;

{ Chi è entrato con la sessione: i token si chiedono e si revocano da dentro, non con un altro token. }
function TPspAuth.NeedInside(const What: string): TPspUser;
begin
  if FStateless then
    raise Exception.Create(What + ': non da un indirizzo API (un token non ne fa nascere altri)');
  Result := CurrentUser();
  if Result.Id = '' then
    raise Exception.Create(What + ': serve essere entrati');
end;

function TPspAuth.IssueToken(const Name, Scope: string; DaysValid: Int): string;
var
  Account: TPspUser;
  Token: TPspToken;
  Connection: TDbConnection;
begin
  Connection := StoreConnection();
  Account := NeedInside('IssueToken');
  try
    Result := PspTokenStore().Issue(Connection, Account.Id, Account.Version, Name, Scope, DaysValid, NowSeconds(), Token);
    { quelli revocati, e quelli scaduti da un pezzo, si tolgono qui: la tabella non cresce da sola }
    PspTokenStore().Purge(Connection, PspTokenKeepDays, NowSeconds());
  except
    on E: EAuthStore do
      raise Exception.Create(PspStoreText(E.Fault, E.Detail));
    on E: Exception do
      raise EPspDbError.Create(PspDbText(E.Message));
  end;
  TokenIssued(Account, Token);
end;

function TPspAuth.Tokens: TList<TPspToken>;
var
  Account: TPspUser;
  Connection: TDbConnection;
begin
  Connection := StoreConnection();
  Account := NeedInside('Tokens');
  try
    Result := PspTokenStore().List(Connection, Account.Id);
  except
    on E: EAuthStore do
      raise Exception.Create(PspStoreText(E.Fault, E.Detail));
    on E: Exception do
      raise EPspDbError.Create(PspDbText(E.Message));
  end;
end;

function TPspAuth.RevokeToken(const Id: string): Boolean;
var
  Account: TPspUser;
  Connection: TDbConnection;
begin
  Connection := StoreConnection();
  Account := NeedInside('RevokeToken');
  try
    Result := PspTokenStore().Revoke(Connection, Id, Account.Id);
  except
    on E: EAuthStore do
      raise Exception.Create(PspStoreText(E.Fault, E.Detail));
    on E: Exception do
      raise EPspDbError.Create(PspDbText(E.Message));
  end;
  if Result then
    TokenRevoked(Account, Id);
end;

function TPspAuth.RevokeTokensOf(const UserId: string): Int;
var
  Connection: TDbConnection;
begin
  Connection := StoreConnection();
  try
    Result := PspTokenStore().RevokeAll(Connection, UserId);
  except
    on E: EAuthStore do
      raise Exception.Create(PspStoreText(E.Fault, E.Detail));
    on E: Exception do
      raise EPspDbError.Create(PspDbText(E.Message));
  end;
end;

initialization
  SharedTokenStore := TTokenStore.Create('psp_tokens', PspTokenPrefix);
  SharedTokenStore.MaxPerUser := PspMaxTokensPerUser;
  SharedTokenStore.TouchSeconds := PspTokenTouchSeconds;
  SharedOnceStore := TOnceStore.Create('psp_once');
  SharedSecondFactorStore := TSecondFactorStore.Create('psp_totp', 'psp_totp_codes');
  SharedSecondFactorStore.BackupCodes := PspBackupCodes;
  SharedSecondFactorStore.UnconfirmedSeconds := PspTotpUnconfirmedSeconds;

end.
