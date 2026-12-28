# Who is logged in: `TPspAuth` (unit `pspauth`)

**English** · [Italiano](../../oggetti/autenticazione.md)

Part of [`OBJECTS.md`](../OBJECTS.md).

Login with name and password, kept in the session. The engine does the part that is the same for every site;
the site only says **where the users are**, by deriving `TPspAuth` and overriding two methods: it is Spring
Security's `UserDetailsService`, with its `AuthenticationManager`.

    TAccesso = class(TPspAuth)
    private
      FUtenti: TUtenteDao;
    protected
      function FindByName(const Name: string; Account: TPspUser): Boolean; override;
      function FindById(const Id: string; Account: TPspUser): Boolean; override;
    published
      property Utenti: TUtenteDao read FUtenti write FUtenti;     // filled by the site file
    end;

    function TAccesso.FindByName(const Name: string; Account: TPspUser): Boolean;
    var
      Riga: TUtente;
    begin
      Riga := TUtente.Create();
      Result := Utenti.PerNome(LowerCase(Name), Riga);
      if Result then
      begin
        Account.Id := IntToStr(Riga.Id);          // the key, as text
        Account.Name := Riga.Nome;
        Account.PasswordHash := Riga.Impronta;    // written with PspPasswordHash
        Account.Roles := Riga.Ruolo;              // several roles: separated by commas or spaces
        Account.Active := Riga.Attivo;
        Account.Version := Riga.Versione;         // grows at every password change
      end;
    end;

    <bean id="accesso" class="TAccesso"/>          <!-- one per request; singleton is refused at startup -->

Whoever receives it in a `published` property (a controller, an interceptor) has:

| | |
|---|---|
| `Login(Name, Password)` | `plEntered`: logged in; `plRefused`: unknown name, inactive user or wrong password, without saying which; `plTooMany`: too many attempts, the password was not even checked |
| `RetryAfter` | after `plTooMany`: in how many seconds one can try again (for `Retry-After`) |
| `CurrentUser` | who is logged in (`TPspUser`: `Id`, `Name`, `Roles`, `Version`); never `nil`: if nobody is logged in `Id` is `''` |
| `Authenticated`, `HasRole('catalogo')` | somebody is there; has that role (case does not matter) |
| `Logout` | logs out: the session stays, with a new identifier |
| `ReturnAddress(Otherwise)` | after the login: the address wanted by whoever was sent to the login page, once only; `Otherwise` if there is none. The `<protect>` rule that redirects remembers it by itself; a guard of the site does it with `RememberReturn(Address)`. Only `GET` requests and only addresses of the site: never an external one |
| `KeepSession(Version)` | whoever is logged in has just changed their password (the version has grown): this session stays, with a new identifier; the others and the tokens fall. Call it after recognising who is logged in |
| `ClearAttempts(Name)` | resets the count of attempts for a name (after a successful password recovery) |
| `SignIn(User)` | logs in without asking for the password: right after it has been chosen (registration, recovery link) |

What the engine does, without the site writing it:

- **Limit on attempts**: 5 every 5 minutes per address and 10 per name (`MaxPerAddress`, `MaxPerName`,
  `WaitSeconds`: changed in the constructor of the site's class); a successful login resets them.
- **Same time and same answer** for an unknown name, an inactive user and a wrong password: the hash is always
  computed.
- **New session identifier** at login and at logout (`RenewSession`).
- **The user is read again at every request** (once, at the first question): whoever has been deactivated or
  removed is no longer logged in; and the session carries the `Version` of the login, so a password change
  closes that user's other sessions. Asking who is logged in does not open a session.
- **Three notices for the site's log**, to override if needed: `Entered(User)`, `Refused(Name, TooMany)`,
  `Left(User)`.

To know: the property of whoever receives it has the type of the site's class (`TAccesso`), not `TPspAuth`.

**The rules in the site file** (`<protect>`): which addresses want somebody logged in, and with which role,
without writing an interceptor. It is Spring Security's `<intercept-url pattern access>`.

    <bean id="accesso" class="TAccesso"/>
    <protect path="/admin" login="/admin/entra" except="/admin/recupera, /admin/reimposta"/>
    <protect path="/admin/ordini" role="amministratore, ordini"/>

| Attribute | |
|---|---|
| `path` | the address and everything below it (`/admin` covers `/admin/ordini/7`, not `/administrator`); `/` is the whole site |
| `role` | the roles of which one is needed, separated by commas or spaces; without it, being logged in is enough |
| `login` | where to send a browser that is not logged in (302); that address stays open. Without it: 401 |
| `except` | other addresses that stay open, with what is below them |
| `methods` | the HTTP methods the rule holds for (`POST, PUT, DELETE`); without it, all. `GET` also covers `HEAD` |
| `scope` | the scopes of which a token must have one (`scrittura`); whoever logged in with the session passes anyway |

- **All** the rules that cover the address must be satisfied (the first one that says no answers).
- **Not logged in**: a browser goes to `login`; whoever speaks JSON (`Accept`, or an `api="true"` address)
  receives 401 as a JSON "problem".
- **Without the role**: 403. With a site error class the answer is its own
  (`TPspErrorHandler.Forbidden(Detail)`, with the view and the header of the other pages); to whoever speaks
  JSON a 403 "problem".
- The rules run **before** the interceptors and the controller, and also hold for an address that does not
  exist below `path` (whoever is not logged in does not find out which addresses exist).
- **Files and pages of the root too**: a rule covers the controllers, the `.psp` pages served directly
  and the real files (a PDF, a picture) under `path`, with `path="/"` as well. For a file the server
  looks at both the address asked for and the path of the file on disk: writing it another way (`%2F`,
  double slashes, the folder instead of its `index.psp`) does not let it out. Whoever has not logged in
  gets the same redirect or the same 401 as for a controller. To know: with `path="/"` the style sheet
  wants the login too, unless it is in `except`; a request under a rule opens the session even for a
  picture (outside the rules a file costs nothing more); a protected page runs after the rules, in a
  second pass.
- **On an `api="true"` address the browser session does not say who it is** (the form token is not there:
  another site could start the request with the visitor's cookie): `CurrentUser` is empty and `Login` is
  refused. There the caller identifies itself with a token (below).
- An object of a class deriving from `TPspAuth` is needed, exactly one: without it, the rules stop the startup.
  From the program: `PspBeans().AddProtection(Path, Roles, Login, Open)`.

What a rule cannot say (a permission that depends on the data) stays in an interceptor, which receives the
same object: `if not Accesso.Authenticated() then Redirect('/entra')`.

**Personal tokens for the APIs**: a logged-in user creates a token, gives it to a program, and that program
sends it at every request in `Authorization: Bearer psp_…`. They count **only on `api="true"` addresses**,
where they fill the same `CurrentUser`. They are opaque texts (not JWT): they can be revoked, and the database
holds only their hash.

    function TAccesso.TokenBase: string;          // where the psp_tokens table is: the name given to --db
    begin
      Result := 'bottega';
    end;

    PspAddMigrationStep('bottega', 11, '011 token', TPspTokenTableStep.Create());   // in the program, before PspRunHttpServer

    <protect path="/api/prodotti" methods="POST, PUT, DELETE" scope="scrittura"/>   <!-- reading is free -->

| | |
|---|---|
| `IssueToken(Name, Scopes, Days)` | a new token for whoever logged in **with the session**: it returns the text, which is shown only here. `Scopes`: words separated by commas or spaces (`'lettura scrittura'`); `Days` 0 = no expiry. Wrong data is an exception with the reason |
| `Tokens` | the non-revoked tokens of whoever is logged in (`TPspToken`: `Id`, `Name`, `Scope`, `CreatedAt`, `ExpiresAt`, `LastUsedAt` in seconds since 1970, 0 = never) |
| `RevokeToken(Id)` | revokes a token of whoever is logged in; `RevokeTokensOf(Key)` all those of a user, for administrators |
| `ViaToken`, `HasScope('scrittura')` | the request identified itself with a token; it has that scope (with the session `HasScope` is always true: there the roles decide) |
| `TokenId` | the (non-secret) identifier of the request's token, `''` without a token: for the site's log |
| `PurgeTokens(Days)` | removes from the table the revoked tokens and those expired for more than `Days`: how many. `IssueToken` does it by itself (30 days) |
| `TokenRetryAfter` | too many wrong tokens from this address (`MaxTokenFailures`, 20 every `WaitSeconds`): in how many seconds it starts again, 0 if that is not the case. Meanwhile tokens are not looked at, not even the right ones; on a protected address the engine answers 429 with `Retry-After`. A right token does not reset the count |

- **One-time values** (the link for a new password, the confirmation of an e-mail address, an invitation):
  they work once and expire, and one does not need to be logged in. They live in the `psp_once` table, in
  the same database as the tokens, from a compiled step of its own (`TPspOnceTableStep`); the database holds
  only the hash.

  | | |
  |---|---|
  | `IssueOnce(Purpose, Payload, Minutes)` | a new value (64 digits), to send to whoever must use it. `Purpose` says what it is for (a value born for one thing does not work for another), `Payload` what it carries (the user's key) |
  | `PeekOnce(Purpose, Value, Payload)` | true if it still works, without using it: to show the form |
  | `ConsumeOnce(Purpose, Value, Payload)` | uses it: true once only, even between two requests at the same time |
  | `DropOnce(Purpose, Payload)` | removes all those of a purpose with that payload (the other links of the same user): how many |

- **Second factor** (time-based codes, TOTP: six digits that the app on the phone changes every thirty
  seconds; unit `psptotp`). It is switched on in the constructor of the site's class (`SecondFactor := True`)
  and wants the tokens' database and the compiled step `TPspTotpTableStep` (tables `psp_totp`, with each
  user's secret, and `psp_totp_codes`, with the hashes of the backup codes). Whoever has activated it, after
  the password **is not logged in yet**: `Login` answers `plSecondFactor` and the site shows the code form.
  Whoever is required to have it (`SecondFactorRequired`, to override: by default nobody) and does not,
  gets `plEnroll`: not logged in, and the only thing they can do is activate it. It is the
  `MfaAuthenticationHandler` one writes by hand in Spring Security.

  | | |
  |---|---|
  | `Login(Name, Password)` | two more outcomes: `plSecondFactor` (the code is missing), `plEnroll` (must activate it) |
  | `LoginCode(Code)` | the phone's code or a backup code: `plEntered`, `plRefused`, `plTooMany` (`MaxCodes`, 5 wrong ones per user every `WaitSeconds`) |
  | `PendingStep`, `PendingUser` | what is missing for whoever gave the password in this session (`plSecondFactor`, `plEnroll`, `plRefused` = nobody), and who it is. Lasts ten minutes |
  | `TotpBegin` | the secret (32 characters) to show to whoever activates: someone logged in, or someone who got `plEnroll`. The same until it is confirmed |
  | `TotpUri(SiteName)` | the same secret as an `otpauth://` address, for a link or a QR code |
  | `TotpConfirm(Code, Codes)` | the app's first code: if right the second factor is active, `Codes` receives the ten backup codes (seen only here) and whoever was halfway is in |
  | `TotpActive`, `TotpActiveFor(Id)` | true if whoever is logged in, or that user, has it active |
  | `TotpCheck(Code)` | whoever is logged in gives a code again: before removing it or renewing the backup codes |
  | `TotpDisable`, `TotpDisableFor(Id)` | removes it from whoever is logged in, or from a user (an administrator, for a lost phone) |
  | `TotpNewCodes(Codes)`, `TotpCodesLeft` | ten new backup codes (the previous ones stop working); how many are left |
  | `SignInStep(User)` | like `SignIn`, but with the second factor: for whoever comes back from a recovery link, so e-mail does not skip it |

  A code works **once** (even between two requests at the same time), and the one of the half minute before
  and after is accepted, for a clock that is not exact; a backup code, once used, disappears. Personal API
  tokens do **not** ask for it: whoever creates one has already logged in with the second factor. Notice for
  the log: `TotpChanged(Id, Active)`. Limits: the secret is in the database **in clear** (it is needed to
  compute the codes: whoever reads the database can generate them); the server's clock must be right. The QR
  code of the address is drawn by `QrCode(address)` in a view, or by `PspQrSvg` (`pspqr.pas`) in a program.
- **Logging in with an external provider** (OpenID Connect: Google, Microsoft, Keycloak…; in Spring it is
  `oauth2Login`). The site registers with the provider, which gives it an identifier and a secret and wants
  to know the return address. In the program, one object per provider, created once and used by every
  request (it keeps the provider's document and keys):

      Google := TPspOidcClient.Create('https://accounts.google.com', Identifier, Secret,
        'https://shop.example/admin/ritorno');

  | In `TPspAuth` | |
  |---|---|
  | `ExternalBegin(Provider)` | the provider's address to send the browser to; remembers in the session the three random values of the round (ten minutes) |
  | `LoginExternal(Provider, Code, State)` | at the return address, with the two fields the provider sends: exchanges the code for the ID token, checks it, asks the site who it is, and logs them in. Answers like `Login`: `plEntered`, `plSecondFactor`, `plEnroll`, `plRefused`, `plTooMany` |
  | `ExternalReason` | why `plRefused`: for the log, not for whoever is logging in (one message only for them) |
  | `ExternalClaims` | what the provider stated: `Issuer`, `Subject`, `Email`, `EmailVerified`, `Name` |
  | `EnteredFrom` | inside `Entered`: the issuer of the provider the person logging in comes from, `''` if they gave the password; it also holds when the second-factor code or its activation came in between (there `ExternalClaims` is `nil`: it is another request) |
  | `FindExternal(Claims, Account)` | **to override**: the site's user that corresponds. False by default: nobody gets in this way |

  **Who the user is, the site decides**, in `FindExternal`: the engine does not create users. Usually it is
  the one with that e-mail address, **only if `Claims.EmailVerified`** (an unverified address was written
  by anybody); better still the one to whom the site has bound the pair `Issuer` and `Subject`, which does
  not change if the person changes address. The site's **second factor** also holds for whoever comes from
  outside: `LoginExternal` ends like `Login`, so whoever has it active must give the code and whoever is
  required must activate it. The return works **once** and only in the session one started from; a user
  who is not active does not get in; at most twenty returns every five minutes per address (four times
  `MaxPerAddress`). If the provider sends back `error=…` (the person said no) the site sees it from the
  field and does not call `LoginExternal`, or calls it with an empty code and gets `plRefused`.

  Of the ID token, what the standard asks is checked: **RS256** signature with the keys the provider
  publishes (never `none`, never a signature with the shared secret), issuer, audience (`aud`, `azp`),
  expiry and date (one minute of difference between clocks: `Leeway`), `nonce`. Requests to the provider
  go over HTTPS with the certificate checked; `AllowHttp` admits `http://` for tests only
  (`tools/fornitore_finto.py`), `TrustCaFile` adds an authority for an internal provider. `Scope` is what
  is asked (`openid email profile`). The engine does not keep the token nor ask the provider anything
  else: once logged in, the session is the usual one. Limits: RS256 only (it is the one every provider must
  have; no ES256); no logout at the provider (whoever leaves the site stays logged in there); the issuer
  must be written exactly as in the tokens (for Microsoft the one with one's own tenant:
  `https://login.microsoftonline.com/<tenant>/v2.0`, not `common`); OpenSSL 3 is needed on the server
  (`libssl.so.3`).

- **How it is made**: `psp_`, sixteen digits that name it (the `Id` of lists and revocation), an underscore,
  forty-eight digits of secret. The prefix helps to recognise it if it ends up where it should not (a repository, a log).
- **When it stops counting**: revoked, expired, user not active or removed, **password changed** (it carries the
  user's `Version`, like the session).
- A token does not create others and does not revoke: `IssueToken`, `Tokens` and `RevokeToken` want the session.
  At most 50 tokens per user.
- "Last use" is rewritten at most every five minutes, not at every request.
- **The table** `psp_tokens` is created by `TPspTokenTableStep`, a compiled migration to register with its own
  number (`TECHNICAL.md`, "Migrations"); its text is `PspTokenTableSql`, the same on SQLite, PostgreSQL and MySQL.
- Two more notices for the log: `TokenIssued(User, Token)`, `TokenRevoked(User, Id)`.
