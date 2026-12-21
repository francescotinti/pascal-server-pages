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

  Chi lo riceve (un controller, un intercettore) chiama Login, Logout, CurrentUser, HasRole. }
unit pspauth;

interface

uses
  SysUtils, StrUtils, pspscript, pspbean, psppassword;

const
  { i valori di sessione che dicono chi è entrato, e con quale versione dell'utente }
  PspAuthSessionId = 'psp.auth.id';
  PspAuthSessionVersion = 'psp.auth.version';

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

  TPspLoginResult = (plEntered, plRefused, plTooMany);

  TPspAuth = class(TPspService)
  private
    FCurrent: TPspUser;
    FResolved: Boolean;
    FRetryKey: string;
    FStateless: Boolean;
    FMaxPerAddress, FMaxPerName, FWaitSeconds: Int;
    function Page: TPspBeanContext;
    procedure Forget;
  protected
    { Da riscrivere: l'utente con quel nome (com'è stato scritto, senza spazi attorno) e quello con
      quella chiave, dentro Account. Falso se non c'è. }
    function FindByName(const Name: string; Account: TPspUser): Boolean; virtual;
    function FindById(const Id: string; Account: TPspUser): Boolean; virtual;
    { Per il registro del sito: di loro non fanno nulla. Refused riceve il nome provato. }
    procedure Entered(Account: TPspUser); virtual;
    procedure Refused(const Name: string; TooMany: Boolean); virtual;
    procedure Left(Account: TPspUser); virtual;
  public
    constructor Create; override;
    { Controlla nome e parola. plEntered: l'utente è dentro (sessione con identificativo nuovo).
      plRefused: nome che non c'è, utente non attivo o parola sbagliata, senza dire quale.
      plTooMany: troppi tentativi da quell'indirizzo o su quel nome; la parola non è stata nemmeno
      controllata, e RetryAfter dice fra quanti secondi si può riprovare. }
    function Login(const Name, Password: string): TPspLoginResult;
    function RetryAfter: Int;
    { Fa entrare un utente senza chiedere la parola: dopo che l'ha appena scelta (registrazione,
      collegamento di recupero). }
    procedure SignIn(Account: TPspUser);
    procedure Logout;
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
    { Quanti tentativi ogni WaitSeconds: per indirizzo (chi prova da un posto solo) e per nome (chi
      prova lo stesso nome da molti indirizzi). Si cambiano nel costruttore della classe del sito. }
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

procedure TPspAuth.IgnoreSession;
begin
  FStateless := True;
  Forget();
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
  SignIn(Found);
  Result := plEntered;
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

procedure TPspAuth.Logout;
var
  Leaving: TPspUser;
begin
  Leaving := CurrentUser();
  if (Leaving.Id = '') or FStateless then
    Exit;
  SetSession(PspAuthSessionId, PspText(''));
  SetSession(PspAuthSessionVersion, PspText(''));
  Page().RenewSession();
  Forget();
  Left(Leaving);
end;

function TPspAuth.CurrentUser: TPspUser;
var
  Id: string;
  Found: TPspUser;
begin
  if not FResolved then
  begin
    Forget();
    Id := SessionText(PspAuthSessionId);
    if Id <> '' then
    begin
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
  end;
  Result := FCurrent;
end;

function TPspAuth.Authenticated: Boolean;
begin
  Result := CurrentUser().Id <> '';
end;

function TPspAuth.HasRole(const Role: string): Boolean;
begin
  Result := CurrentUser().HasRole(Role);
end;

end.
