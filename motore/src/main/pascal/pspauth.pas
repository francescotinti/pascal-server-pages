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
  psppassword, psptotp, pspmigrate, pspoidc;

const
  { i valori di sessione che dicono chi è entrato, e con quale versione dell'utente }
  PspAuthSessionId = 'psp.auth.id';
  PspAuthSessionReturn = 'psp.auth.return';
  PspAuthSessionVersion = 'psp.auth.version';
  { chi ha dato la parola giusta e deve ancora dare il codice, o attivare il secondo fattore:
    il momento (secondi dal 1970), due punti, la chiave dell'utente. Vale dieci minuti. }
  PspAuthSessionPending = 'psp.auth.pending';
  PspPendingSeconds = 600;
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

  { Un token com'è nell'elenco: il segreto non c'è (si vede una volta sola, quando nasce). }
  TPspToken = class
  public
    Id, Name: string;
    { gli ambiti, in minuscolo, separati da uno spazio }
    Scope: string;
    { secondi dal 1970; 0 = mai }
    CreatedAt, ExpiresAt, LastUsedAt: Int64;
    function HasScope(const Wanted: string): Boolean;
  end;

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
    procedure SetPending(Account: TPspUser);
    function TotpRow(const UserId: string; out Secret: string; out Active: Boolean; out LastStep, CreatedAt: Int64): Boolean;
    function VerifyCode(Account: TPspUser; const Code: string): Boolean;
    function TotpSubject(const What: string): TPspUser;
    procedure WriteBackupCodes(const UserId: string; Codes: TList<String>);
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

{ Vero se Wanted è una delle parole di List (separate da uno spazio, in minuscolo). }
function HasWord(const List, Wanted: string): Boolean;
var
  Word: string;
begin
  Word := LowerCase(Trim(Wanted));
  if (Word = '') or (Pos(' ', Word) >= 0) then
    Exit(False);
  Result := Pos(' ' + Word + ' ', ' ' + List + ' ') >= 0;
end;

function TPspToken.HasScope(const Wanted: string): Boolean;
begin
  Result := HasWord(Scope, Wanted);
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

function TPspAuth.TotpRow(const UserId: string; out Secret: string; out Active: Boolean; out LastStep, CreatedAt: Int64): Boolean;
var
  Statement: TPspDbStatement;
begin
  Secret := '';
  Active := False;
  LastStep := 0;
  CreatedAt := 0;
  Statement := Db().Query(NeedTokenBase(), 'select secret, active, last_step, created_at from psp_totp where user_id = :utente');
  Statement.Param('utente', PspText(UserId));
  Result := not Statement.EOF();
  if Result then
  begin
    Secret := Statement.Field('secret');
    Active := Statement.Field('active') = '1';
    if not PspParseInteger(Statement.Field('last_step'), LastStep) then
      LastStep := 0;
    if not PspParseInteger(Statement.Field('created_at'), CreatedAt) then
      CreatedAt := 0;
  end;
  Statement.Close();
end;

function TPspAuth.TotpActiveFor(const UserId: string): Boolean;
var
  Secret: string;
  Active: Boolean;
  LastStep, CreatedAt: Int64;
begin
  Result := FSecondFactor and (UserId <> '') and TotpRow(UserId, Secret, Active, LastStep, CreatedAt) and Active;
end;

function TPspAuth.TotpActive: Boolean;
begin
  Result := (CurrentUser().Id <> '') and TotpActiveFor(CurrentUser().Id);
end;

function TPspAuth.VerifyCode(Account: TPspUser; const Code: string): Boolean;
var
  Clean, Secret, Bytes: string;
  Active: Boolean;
  LastStep, CreatedAt, Step: Int64;
  Statement: TPspDbStatement;
begin
  Result := False;
  Clean := PspCleanCode(Code);
  if (Clean = '') or not TotpRow(Account.Id, Secret, Active, LastStep, CreatedAt) or not Active then
    Exit;
  if Length(Clean) = PspTotpDigits then
  begin
    if PspBase32Decode(Secret, Bytes) and PspTotpMatch(Bytes, Clean, NowSeconds(), Step) and (Step > LastStep) then
    begin
      { un codice vale una volta: fra due richieste insieme passa quella che sposta il passo }
      Statement := Db().Query(NeedTokenBase(), 'update psp_totp set last_step = :passo where user_id = :utente and last_step < :prima');
      Statement.Param('passo', PspInteger(Step));
      Statement.Param('utente', PspText(Account.Id));
      Statement.Param('prima', PspInteger(Step));
      Result := Statement.Execute() = 1;
      Statement.Close();
    end;
  end
  else
  begin
    { un codice di riserva: vale se la sua riga c'è, e la riga si toglie }
    Statement := Db().Query(NeedTokenBase(), 'delete from psp_totp_codes where code_hash = :impronta and user_id = :utente');
    Statement.Param('impronta', PspText(PspTokenHash(Account.Id + ':' + Clean)));
    Statement.Param('utente', PspText(Account.Id));
    Result := Statement.Execute() = 1;
    Statement.Close();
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
  SetSession(PspAuthSessionPending, PspText(''));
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
  Secret: string;
  Active, Fresh: Boolean;
  LastStep, CreatedAt: Int64;
  Statement: TPspDbStatement;
begin
  Subject := TotpSubject('TotpBegin');
  Fresh := True;
  if TotpRow(Subject.Id, Secret, Active, LastStep, CreatedAt) then
  begin
    if Active then
      raise Exception.Create('TotpBegin: il secondo fattore è già attivo (prima va tolto)');
    if NowSeconds() - CreatedAt <= PspTotpUnconfirmedSeconds then
      Fresh := False
    else
    begin
      Statement := Db().Query(NeedTokenBase(), 'delete from psp_totp where user_id = :utente and active = 0');
      Statement.Param('utente', PspText(Subject.Id));
      Statement.Execute();
      Statement.Close();
    end;
  end;
  if Fresh then
  begin
    Secret := PspTotpNewSecret();
    Statement := Db().Query(NeedTokenBase(), 'insert into psp_totp (user_id, secret, active, last_step, created_at) values (:utente, :segreto, 0, 0, :nato)');
    Statement.Param('utente', PspText(Subject.Id));
    Statement.Param('segreto', PspText(Secret));
    Statement.Param('nato', PspInteger(NowSeconds()));
    Statement.Execute();
    Statement.Close();
  end;
  Result := Secret;
end;

function TPspAuth.TotpUri(const Issuer: string): string;
begin
  Result := PspTotpUri(Issuer, TotpSubject('TotpUri').Name, TotpBegin());
end;

procedure TPspAuth.WriteBackupCodes(const UserId: string; Codes: TList<String>);
var
  Statement: TPspDbStatement;
  Index: Int;
  Code: string;
begin
  Statement := Db().Query(NeedTokenBase(), 'delete from psp_totp_codes where user_id = :utente');
  Statement.Param('utente', PspText(UserId));
  Statement.Execute();
  Statement.Close();
  for Index := 1 to PspBackupCodes do
  begin
    Code := PspBackupCode();
    Statement := Db().Query(NeedTokenBase(), 'insert into psp_totp_codes (code_hash, user_id) values (:impronta, :utente)');
    Statement.Param('impronta', PspText(PspTokenHash(UserId + ':' + PspCleanCode(Code))));
    Statement.Param('utente', PspText(UserId));
    Statement.Execute();
    Statement.Close();
    if Codes <> nil then
      Codes.Add(Code);
  end;
end;

function TPspAuth.TotpConfirm(const Code: string; Codes: TList<String>): Boolean;
var
  Subject: TPspUser;
  Secret, Bytes: string;
  Active, Halfway: Boolean;
  LastStep, CreatedAt, Step: Int64;
  Statement: TPspDbStatement;
begin
  Result := False;
  Subject := TotpSubject('TotpConfirm');
  Halfway := CurrentUser().Id = '';
  if not TotpRow(Subject.Id, Secret, Active, LastStep, CreatedAt) or Active then
    Exit;
  if not PspBase32Decode(Secret, Bytes) or not PspTotpMatch(Bytes, PspCleanCode(Code), NowSeconds(), Step) then
    Exit;
  Statement := Db().Query(NeedTokenBase(), 'update psp_totp set active = 1, last_step = :passo where user_id = :utente and active = 0');
  Statement.Param('passo', PspInteger(Step));
  Statement.Param('utente', PspText(Subject.Id));
  Result := Statement.Execute() = 1;
  Statement.Close();
  if not Result then
    Exit;
  WriteBackupCodes(Subject.Id, Codes);
  TotpChanged(Subject.Id, True);
  if Halfway then
  begin
    SetSession(PspAuthSessionPending, PspText(''));
    SignIn(Subject);
  end;
end;

procedure TPspAuth.TotpNewCodes(Codes: TList<String>);
var
  Inside: TPspUser;
begin
  Inside := NeedInside('TotpNewCodes');
  if not TotpActiveFor(Inside.Id) then
    raise Exception.Create('TotpNewCodes: il secondo fattore non è attivo');
  WriteBackupCodes(Inside.Id, Codes);
end;

function TPspAuth.TotpCodesLeft: Int;
var
  Inside: TPspUser;
  Statement: TPspDbStatement;
  Count: Int64;
begin
  Result := 0;
  Inside := NeedInside('TotpCodesLeft');
  if not FSecondFactor then
    Exit;
  Statement := Db().Query(NeedTokenBase(), 'select count(*) as quanti from psp_totp_codes where user_id = :utente');
  Statement.Param('utente', PspText(Inside.Id));
  if not Statement.EOF() and PspParseInteger(Statement.Field('quanti'), Count) then
    Result := Int(Count);
  Statement.Close();
end;

function TPspAuth.TotpDisableFor(const UserId: string): Boolean;
var
  Statement: TPspDbStatement;
begin
  Result := False;
  if not FSecondFactor or (UserId = '') then
    Exit;
  Statement := Db().Query(NeedTokenBase(), 'delete from psp_totp_codes where user_id = :utente');
  Statement.Param('utente', PspText(UserId));
  Statement.Execute();
  Statement.Close();
  Statement := Db().Query(NeedTokenBase(), 'delete from psp_totp where user_id = :utente');
  Statement.Param('utente', PspText(UserId));
  Result := Statement.Execute() = 1;
  Statement.Close();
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
  Position, Code: Int;
begin
  Result := '';
  Given := Trim(Header);
  if LowerCase(Copy(Given, 0, 7)) <> 'bearer ' then
    Exit;
  Given := Trim(Copy(Given, 7, Length(Given) - 7));
  if (Length(Given) <> PspTokenLength) or (Copy(Given, 0, Length(PspTokenPrefix)) <> PspTokenPrefix) or (Given[20] <> 95) then
    Exit;
  for Position := Length(PspTokenPrefix) to Length(Given) - 1 do
  begin
    Code := Given[Position];
    if (Position <> 20) and not (((Code >= 48) and (Code <= 57)) or ((Code >= 97) and (Code <= 102))) then
      Exit;
  end;
  Result := Given;
end;

function TPspAuth.ReadToken(const Given: string): Boolean;
var
  Base, Id, UserId, Hash, Scope: string;
  Version: string;
  Expires, LastUsed, Revoked, Now: Int64;
  Statement: TPspDbStatement;
  Found: TPspUser;
  Known: Boolean;
begin
  Result := False;
  Base := TokenBase();
  Id := Copy(Given, Length(PspTokenPrefix), 16);
  { un'istruzione a parte: quella principale può essere a metà nelle mani di un DAO }
  Statement := Db().Query(Base, 'select user_id, user_version, token_hash, scope, expires_at, last_used_at, revoked '
    + 'from psp_tokens where id = :id');
  Statement.Param('id', PspText(Id));
  Known := not Statement.EOF();
  UserId := '';
  Version := '';
  Hash := '';
  Scope := '';
  Expires := 0;
  LastUsed := 0;
  Revoked := 1;
  if Known then
  begin
    UserId := Statement.Field('user_id');
    Version := IntToStr(Statement.FieldInt('user_version'));
    Hash := Statement.Field('token_hash');
    Scope := Statement.Field('scope');
    Expires := Statement.FieldInt('expires_at');
    LastUsed := Statement.FieldInt('last_used_at');
    Revoked := Statement.FieldInt('revoked');
  end;
  Statement.Close();
  { l'impronta si confronta sempre, anche per un token che non c'è: a tempo costante }
  if not ConstantTimeEqual(PspTokenHash(Given), Hash) or not Known then
    Exit;
  Now := NowSeconds();
  if (Revoked <> 0) or ((Expires <> 0) and (Expires <= Now)) then
    Exit;
  Found := TPspUser.Create();
  Found.Clear();
  if not (FindById(UserId, Found) and Found.Active and (Found.Id <> '') and (IntToStr(Found.Version) = Version)) then
    Exit;
  FCurrent := Found;
  FViaToken := True;
  FTokenScope := Scope;
  FTokenId := Id;
  Result := True;
  if Now - LastUsed >= PspTokenTouchSeconds then
  begin
    Statement := Db().Query(Base, 'update psp_tokens set last_used_at = :adesso where id = :id');
    Statement.Param('adesso', PspInteger(Now));
    Statement.Param('id', PspText(Id));
    Statement.Execute();
    Statement.Close();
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
  Base: string;
  Statement: TPspDbStatement;
  Now: Int64;
begin
  Base := NeedTokenBase();
  if (Trim(Purpose) = '') or (Length(Purpose) > 64) then
    raise Exception.Create('IssueOnce: lo scopo ha da 1 a 64 caratteri');
  if Length(Payload) > 190 then
    raise Exception.Create('IssueOnce: ciò che il valore porta con sé ha al più 190 caratteri');
  if (Minutes < 1) or (Minutes > 525600) then
    raise Exception.Create('IssueOnce: i minuti vanno da 1 a 525600 (un anno)');
  Now := NowSeconds();
  { quelli scaduti, di chiunque, si tolgono qui: la tabella non cresce da sola }
  Statement := Db().Query(Base, 'delete from psp_once where expires_at <= :adesso');
  Statement.Param('adesso', PspInteger(Now));
  Statement.Execute();
  Statement.Close();
  Result := PspRandomToken();
  Statement := Db().Query(Base, 'insert into psp_once (token_hash, purpose, payload, expires_at) values (:impronta, :scopo, :carico, :scade)');
  Statement.Param('impronta', PspText(PspTokenHash(Result)));
  Statement.Param('scopo', PspText(Purpose));
  Statement.Param('carico', PspText(Payload));
  Statement.Param('scade', PspInteger(Now + Int64(Minutes) * 60));
  Statement.Execute();
  Statement.Close();
end;

function TPspAuth.PeekOnce(const Purpose, Value: string; out Payload: string): Boolean;
var
  Statement: TPspDbStatement;
begin
  Payload := '';
  Statement := Db().Query(NeedTokenBase(), 'select payload from psp_once where token_hash = :impronta and purpose = :scopo and expires_at > :adesso');
  Statement.Param('impronta', PspText(PspTokenHash(Value)));
  Statement.Param('scopo', PspText(Purpose));
  Statement.Param('adesso', PspInteger(NowSeconds()));
  Result := not Statement.EOF();
  if Result then
    Payload := Statement.Field('payload');
  Statement.Close();
end;

function TPspAuth.ConsumeOnce(const Purpose, Value: string; out Payload: string): Boolean;
var
  Statement: TPspDbStatement;
begin
  Result := PeekOnce(Purpose, Value, Payload);
  if not Result then
    Exit;
  { fra due richieste insieme lo usa quella che toglie la riga }
  Statement := Db().Query(NeedTokenBase(), 'delete from psp_once where token_hash = :impronta and purpose = :scopo');
  Statement.Param('impronta', PspText(PspTokenHash(Value)));
  Statement.Param('scopo', PspText(Purpose));
  Result := Statement.Execute() = 1;
  Statement.Close();
  if not Result then
    Payload := '';
end;

function TPspAuth.DropOnce(const Purpose, Payload: string): Int;
var
  Statement: TPspDbStatement;
begin
  Statement := Db().Query(NeedTokenBase(), 'delete from psp_once where purpose = :scopo and payload = :carico');
  Statement.Param('scopo', PspText(Purpose));
  Statement.Param('carico', PspText(Payload));
  Result := Statement.Execute();
  Statement.Close();
end;

function TPspAuth.PurgeTokens(Days: Int): Int;
var
  Statement: TPspDbStatement;
  Limit: Int64;
begin
  if Days < 0 then
    raise Exception.Create('PurgeTokens: i giorni non sono negativi');
  Limit := NowSeconds() - Int64(Days) * 86400;
  Statement := Db().Query(NeedTokenBase(), 'delete from psp_tokens where revoked <> 0 or (expires_at <> 0 and expires_at <= :limite)');
  Statement.Param('limite', PspInteger(Limit));
  Result := Statement.Execute();
  Statement.Close();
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
  Result := HasWord(FTokenScope, Scope);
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

{ Gli ambiti come si conservano: parole in minuscolo separate da uno spazio. }
function CleanScope(const Scope: string): string;
var
  Parts: TList<String>;
  Index, Position, Code: Int;
  Word: string;
begin
  Result := '';
  Parts := SplitChar(ReplaceAll(LowerCase(Scope), ',', ' '), 32);
  for Index := 0 to Parts.Count - 1 do
  begin
    Word := Trim(Parts[Index]);
    if Word = '' then
      Continue;
    for Position := 0 to Length(Word) - 1 do
    begin
      Code := Word[Position];
      if not (((Code >= 97) and (Code <= 122)) or ((Code >= 48) and (Code <= 57)) or (Code = 45) or (Code = 95)
        or (Code = 46) or (Code = 58)) then
        raise Exception.Create('un ambito è fatto di lettere, cifre e - _ . : (' + Word + ')');
    end;
    if HasWord(Result, Word) then
      Continue;
    if Result <> '' then
      Result := Result + ' ';
    Result := Result + Word;
  end;
  if Length(Result) > 190 then
    raise Exception.Create('troppi ambiti');
end;

function TPspAuth.IssueToken(const Name, Scope: string; DaysValid: Int): string;
var
  Base, Title, Clean, Raw: string;
  Account: TPspUser;
  Statement: TPspDbStatement;
  Token: TPspToken;
  Count: Int64;
begin
  Base := NeedTokenBase();
  Account := NeedInside('IssueToken');
  Title := Trim(Name);
  if (Title = '') or (Length(Title) > 100) then
    raise Exception.Create('il nome del token ha da 1 a 100 caratteri');
  Clean := CleanScope(Scope);
  if (DaysValid < 0) or (DaysValid > 3660) then
    raise Exception.Create('i giorni di vita vanno da 0 (senza scadenza) a 3660');
  Statement := Db().Query(Base, 'select count(*) as quanti from psp_tokens where user_id = :utente and revoked = 0');
  Statement.Param('utente', PspText(Account.Id));
  Count := 0;
  if not Statement.EOF() then
    Count := Statement.FieldInt('quanti');
  Statement.Close();
  if Count >= PspMaxTokensPerUser then
    raise Exception.Create('ci sono già ' + IntToStr(PspMaxTokensPerUser) + ' token: prima se ne revoca uno');
  PurgeTokens(PspTokenKeepDays);
  Raw := PspRandomToken();
  Token := TPspToken.Create();
  Token.Id := Copy(Raw, 0, 16);
  Token.Name := Title;
  Token.Scope := Clean;
  Token.CreatedAt := NowSeconds();
  Token.ExpiresAt := 0;
  if DaysValid > 0 then
    Token.ExpiresAt := Token.CreatedAt + Int64(DaysValid) * 86400;
  Token.LastUsedAt := 0;
  Result := PspTokenPrefix + Token.Id + '_' + Copy(Raw, 16, 48);
  Statement := Db().Query(Base, 'insert into psp_tokens (id, user_id, user_version, name, token_hash, scope, created_at, '
    + 'expires_at, last_used_at, revoked) values (:id, :utente, :versione, :nome, :impronta, :ambito, :nato, :scade, 0, 0)');
  Statement.Param('id', PspText(Token.Id));
  Statement.Param('utente', PspText(Account.Id));
  Statement.Param('versione', PspInteger(Account.Version));
  Statement.Param('nome', PspText(Title));
  Statement.Param('impronta', PspText(PspTokenHash(Result)));
  Statement.Param('ambito', PspText(Clean));
  Statement.Param('nato', PspInteger(Token.CreatedAt));
  Statement.Param('scade', PspInteger(Token.ExpiresAt));
  Statement.Execute();
  Statement.Close();
  TokenIssued(Account, Token);
end;

function TPspAuth.Tokens: TList<TPspToken>;
var
  Base: string;
  Account: TPspUser;
  Statement: TPspDbStatement;
  Token: TPspToken;
begin
  Result := TList<TPspToken>.Create();
  Base := NeedTokenBase();
  Account := NeedInside('Tokens');
  Statement := Db().Query(Base, 'select id, name, scope, created_at, expires_at, last_used_at from psp_tokens '
    + 'where user_id = :utente and revoked = 0 order by name, id');
  Statement.Param('utente', PspText(Account.Id));
  while not Statement.EOF() do
  begin
    Token := TPspToken.Create();
    Token.Id := Statement.Field('id');
    Token.Name := Statement.Field('name');
    Token.Scope := Statement.Field('scope');
    Token.CreatedAt := Statement.FieldInt('created_at');
    Token.ExpiresAt := Statement.FieldInt('expires_at');
    Token.LastUsedAt := Statement.FieldInt('last_used_at');
    Result.Add(Token);
    Statement.Next();
  end;
  Statement.Close();
end;

function TPspAuth.RevokeToken(const Id: string): Boolean;
var
  Base: string;
  Account: TPspUser;
  Statement: TPspDbStatement;
begin
  Base := NeedTokenBase();
  Account := NeedInside('RevokeToken');
  Statement := Db().Query(Base, 'update psp_tokens set revoked = 1 where id = :id and user_id = :utente and revoked = 0');
  Statement.Param('id', PspText(Id));
  Statement.Param('utente', PspText(Account.Id));
  Result := Statement.Execute() > 0;
  Statement.Close();
  if Result then
    TokenRevoked(Account, Id);
end;

function TPspAuth.RevokeTokensOf(const UserId: string): Int;
var
  Statement: TPspDbStatement;
begin
  Statement := Db().Query(NeedTokenBase(), 'update psp_tokens set revoked = 1 where user_id = :utente and revoked = 0');
  Statement.Param('utente', PspText(UserId));
  Result := Statement.Execute();
  Statement.Close();
end;

end.
