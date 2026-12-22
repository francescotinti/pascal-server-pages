{ Chi è entrato nell'area riservata: la classe che dice al motore dove stanno gli utenti (TPspAuth,
  unità pspauth: lo UserDetailsService di Spring Security). Il motore fa il resto: limite ai
  tentativi, stesso tempo per un nome che non c'è e per una parola sbagliata, sessione nuova
  all'ingresso, sessioni e token che cadono quando la parola cambia. Qui: gli utenti dalla base,
  le righe del registro, e la base in cui stanno i token per l'API. Il secondo fattore (codici a
  tempo) è acceso: di chi lo vuole, e obbligatorio per gli amministratori. Chi entra con un
  fornitore esterno (fornitoreconfig) dev'essere già un utente: lo si trova dall'indirizzo di
  posta, e il secondo fattore vale anche per lui.

  context.xml lo dichiara (<bean id="accesso" class="TAccesso"/>) e lo consegna a chi ha una
  proprietà Accesso: la guardia, i controller dell'area, l'API dei prodotti. }
unit accessoadmin;

interface

uses
  SysUtils, pspauth, pspoidc, utentedao, registrodao, utentemodel;

type
  TAccesso = class(TPspAuth)
  private
    FUtenti: TUtenteDao;
    FRegistro: TRegistroDao;
    procedure Copia(Riga: TUtente; Account: TPspUser);
    procedure Scrivi(Account: TPspUser; const Azione, Oggetto, Dettaglio: string);
  protected
    function FindByName(const Name: string; Account: TPspUser): Boolean; override;
    function FindById(const Id: string; Account: TPspUser): Boolean; override;
    function FindExternal(Claims: TPspOidcClaims; Account: TPspUser): Boolean; override;
    procedure Entered(Account: TPspUser); override;
    procedure Refused(const Name: string; TooMany: Boolean); override;
    procedure Left(Account: TPspUser); override;
    function TokenBase: string; override;
    procedure TokenIssued(Account: TPspUser; Token: TPspToken); override;
    procedure TokenRevoked(Account: TPspUser; const Id: string); override;
    function SecondFactorRequired(Account: TPspUser): Boolean; override;
    procedure TotpChanged(const UserId: string; Active: Boolean); override;
  public
    constructor Create; override;
  published
    property Utenti: TUtenteDao read FUtenti write FUtenti;
    property Registro: TRegistroDao read FRegistro write FRegistro;
  end;

implementation

uses
  basedao, modelbase;

constructor TAccesso.Create;
begin
  inherited Create();
  SecondFactor := True;
end;

{ Chi comanda non entra con la sola parola: dopo averla data può soltanto attivare il secondo
  fattore (/admin/attiva). Gli altri ruoli lo attivano dal profilo, se vogliono. }
function TAccesso.SecondFactorRequired(Account: TPspUser): Boolean;
begin
  Result := Account.HasRole('amministratore');
end;

{ Nel registro: chi l'ha fatto (chi è entrato; all'attivazione obbligata, l'utente stesso) e a chi. }
procedure TAccesso.TotpChanged(const UserId: string; Active: Boolean);
var
  Riga: TUtente;
  Autore: TPspUser;
  Azione: string;
begin
  Riga := TUtente.Create();
  if not Utenti.PerId(StrToIntDef(UserId, 0), Riga) then
    Exit;
  if Active then
    Azione := 'accesso.fattore-attivato'
  else
    Azione := 'accesso.fattore-tolto';
  Autore := CurrentUser();
  if Autore.Id = '' then
    Registro.Scrivi(Riga.Id, Riga.Nome, Azione, Riga.Nome, '', ServerVariable('REMOTE_ADDR'))
  else
    Registro.Scrivi(StrToIntDef(Autore.Id, 0), Autore.Name, Azione, Riga.Nome, '', ServerVariable('REMOTE_ADDR'));
end;

procedure TAccesso.Copia(Riga: TUtente; Account: TPspUser);
begin
  Account.Id := IntToStr(Riga.Id);
  Account.Name := Riga.Nome;
  Account.PasswordHash := Riga.Impronta;
  Account.Roles := Riga.Ruolo;
  Account.Active := Riga.Attivo;
  Account.Version := Riga.Versione;
end;

function TAccesso.FindByName(const Name: string; Account: TPspUser): Boolean;
var
  Riga: TUtente;
begin
  Riga := TUtente.Create();
  Result := Utenti.PerNome(LowerCase(Name), Riga);
  if Result then
    Copia(Riga, Account);
end;

function TAccesso.FindById(const Id: string; Account: TPspUser): Boolean;
var
  Riga: TUtente;
  Numero: Int;
begin
  Riga := TUtente.Create();
  Numero := StrToIntDef(Id, 0);
  Result := (Numero > 0) and Utenti.PerId(Numero, Riga);
  if Result then
    Copia(Riga, Account);
end;

{ Chi arriva da un fornitore esterno è l'utente che ha quell'indirizzo di posta (unico nella
  tabella, salvato in minuscolo), e solo se il fornitore dice di averlo verificato: un indirizzo
  non verificato l'ha scritto chiunque. Nessuno nasce qui. }
function TAccesso.FindExternal(Claims: TPspOidcClaims; Account: TPspUser): Boolean;
var
  Riga: TUtente;
begin
  Riga := TUtente.Create();
  Result := Claims.EmailVerified and Utenti.PerEmail(LowerCase(Trim(Claims.Email)), Riga);
  if Result then
    Copia(Riga, Account);
end;

procedure TAccesso.Scrivi(Account: TPspUser; const Azione, Oggetto, Dettaglio: string);
begin
  Registro.Scrivi(StrToIntDef(Account.Id, 0), Account.Name, Azione, Oggetto, Dettaglio, ServerVariable('REMOTE_ADDR'));
end;

procedure TAccesso.Entered(Account: TPspUser);
begin
  Utenti.SegnaAccesso(StrToIntDef(Account.Id, 0));
  { da dove: solo se è entrato in questa richiesta, senza passare dal codice del secondo fattore }
  if ExternalClaims() <> nil then
    Scrivi(Account, 'accesso.riuscito', '', 'da ' + ExternalClaims().Issuer)
  else
    Scrivi(Account, 'accesso.riuscito', '', '');
end;

{ Un tentativo fallito si scrive col nome provato; mai la parola. Quelli fermati dal limite no:
  riempirebbero il registro proprio quando qualcuno prova a indovinare. Per chi arrivava da un
  fornitore esterno il nome è il suo indirizzo di posta, e si scrive il motivo (a lui non si dice). }
procedure TAccesso.Refused(const Name: string; TooMany: Boolean);
var
  Dettaglio: string;
begin
  Dettaglio := '';
  if ExternalReason() <> '' then
    Dettaglio := Copy('dal fornitore: ' + ExternalReason(), 0, 200);
  if not TooMany then
    Registro.Scrivi(0, LowerCase(Name), 'accesso.fallito', '', Dettaglio, ServerVariable('REMOTE_ADDR'));
end;

procedure TAccesso.Left(Account: TPspUser);
begin
  Scrivi(Account, 'accesso.uscita', '', '');
end;

function TAccesso.TokenBase: string;
begin
  Result := BASE;
end;

procedure TAccesso.TokenIssued(Account: TPspUser; Token: TPspToken);
begin
  Scrivi(Account, 'token.creato', Token.Name, 'ambiti: ' + Token.Scope);
end;

procedure TAccesso.TokenRevoked(Account: TPspUser; const Id: string);
begin
  Scrivi(Account, 'token.revocato', Id, '');
end;

end.
