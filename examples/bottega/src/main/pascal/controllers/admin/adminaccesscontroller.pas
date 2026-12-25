{ GET /admin/entra mostra il modulo d'accesso; POST lo controlla. POST /admin/esci chiude.
  Il secondo fattore: dopo la parola giusta chi l'ha attivo va a /admin/codice (il codice a
  tempo del telefono, o uno di riserva) e fino ad allora non è entrato; un amministratore che
  non l'ha va a /admin/attiva, e non può fare altro. /admin/attiva serve anche a chi è già
  dentro e lo vuole (dal profilo).
  Con un fornitore esterno configurato (fornitoreconfig): GET /admin/fornitore manda il browser
  da lui, GET /admin/ritorno è dove lui lo rimanda; poi tutto prosegue come dopo la parola. }
unit adminaccesscontroller;

interface

uses
  basecontroller, accessoadmin;

type
  TAdminEntraController = class(TBottegaController)
  private
    FAccesso: TAccesso;
  protected
    procedure Get; override;
    procedure Post; override;
  published
    property Accesso: TAccesso read FAccesso write FAccesso;
  end;

  TAdminCodiceController = class(TBottegaController)
  private
    FAccesso: TAccesso;
  protected
    procedure Get; override;
    procedure Post; override;
  published
    property Accesso: TAccesso read FAccesso write FAccesso;
  end;

  TAdminAttivaController = class(TBottegaController)
  private
    FAccesso: TAccesso;
    { vero se questa richiesta può attivare: chi è dentro e non l'ha, o chi ha appena dato la parola e lo deve }
    function PuoAttivare: Boolean;
    procedure MostraAttivazione;
  protected
    procedure Get; override;
    procedure Post; override;
  published
    property Accesso: TAccesso read FAccesso write FAccesso;
  end;

  { «Entra con…»: la partenza verso il fornitore esterno }
  TAdminFornitoreController = class(TBottegaController)
  private
    FAccesso: TAccesso;
  protected
    procedure Get; override;
  published
    property Accesso: TAccesso read FAccesso write FAccesso;
  end;

  { e il ritorno: il fornitore rimanda qui il browser, con «code» e «state» (o con «error») }
  TAdminRitornoController = class(TBottegaController)
  private
    FAccesso: TAccesso;
  protected
    procedure Get; override;
  published
    property Accesso: TAccesso read FAccesso write FAccesso;
  end;

  { /admin, senza altro: chi è entrato va alla pagina del suo ruolo (chi non è entrato lo ha già
    mandato all'accesso TAdminGuard) }
  TAdminCasaController = class(TBottegaController)
  private
    FAccesso: TAccesso;
  protected
    procedure Get; override;
  published
    property Accesso: TAccesso read FAccesso write FAccesso;
  end;

  TAdminEsciController = class(TBottegaController)
  private
    FAccesso: TAccesso;
  protected
    procedure Post; override;
  published
    property Accesso: TAccesso read FAccesso write FAccesso;
  end;

implementation

uses
  SysUtils, Generics.Collections, pspform, pspauth, pspoidc, adminguard, fornitoreconfig, modelbase, utentemodel;

const
  NOME_DEL_SITO = 'La bottega';

{ Dove va chi è appena entrato: dove voleva andare prima, se è nell'area e il suo ruolo lo
  ammette; altrimenti la pagina del suo ruolo. }
function DoveAndare(Accesso: TAccesso): string;
var
  Casa: string;
begin
  Casa := CasaDelRuolo(Accesso.CurrentUser().Roles);
  Result := Accesso.ReturnAddress(Casa);
  if (Copy(Result, 0, 7) <> '/admin/') or not RuoloPuo(Accesso.CurrentUser().Roles, ZonaDi(Result)) then
    Result := Casa;
end;

procedure TAdminEntraController.Get;
var
  Chi: TUtente;
begin
  Chi := TUtente(Bean('Utente'));
  if Chi.Id > 0 then
    Redirect(CasaDelRuolo(Chi.Ruolo))
  else
  begin
    Sito().Fornitore := ProviderOffered(PublicUrl());
    Mostra('Accesso', 'admin/entra');
  end;
end;

{ Il motore prepara il giro (ExternalBegin: tre valori casuali, ricordati nella sessione per dieci
  minuti) e dà l'indirizzo del fornitore. Se il fornitore non risponde, la pagina d'accesso lo dice. }
procedure TAdminFornitoreController.Get;
var
  Fornitore: TPspOidcClient;
  Chi: TUtente;
  Dove: string;
begin
  Fornitore := ProviderClient(PublicUrl());
  Chi := TUtente(Bean('Utente'));
  if Fornitore = nil then
    NonTrovata()
  else if Chi.Id > 0 then
    Redirect(CasaDelRuolo(Chi.Ruolo))
  else
  begin
    Dove := '';
    try
      Dove := Accesso.ExternalBegin(Fornitore);
    except
      on Problem: Exception do
        RegistraTentativo('', 'accesso.fornitore', Copy(Problem.Message, 0, 200));
    end;
    if Dove <> '' then
      Redirect(Dove)
    else
    begin
      TPspForm(Bean('Modulo')).Reject('fornitore', ProviderLabel() + ' non risponde: riprova fra poco, o entra con nome e parola d’ordine.');
      Status(502, 'Bad Gateway');
      Sito().Fornitore := ProviderLabel();
      Mostra('Accesso', 'admin/entra');
    end;
  end;
end;

{ Il controllo è del motore (LoginExternal): il ritorno vale una volta e solo nella sessione da cui
  si è partiti; il codice si cambia col token d'identità, che viene controllato; l'utente lo trova
  TAccesso.FindExternal. Da lì è come dopo la parola: chi ha il secondo fattore dà il codice, un
  amministratore che non l'ha lo attiva. A chi non entra si dice una cosa sola; il motivo è nel
  registro (TAccesso.Refused). }
procedure TAdminRitornoController.Get;
var
  Fornitore: TPspOidcClient;
  Modulo: TPspForm;
  Chi: TUtente;
begin
  Fornitore := ProviderClient(PublicUrl());
  Chi := TUtente(Bean('Utente'));
  if Fornitore = nil then
  begin
    NonTrovata();
    Exit;
  end;
  if Chi.Id > 0 then
  begin
    Redirect(CasaDelRuolo(Chi.Ruolo));
    Exit;
  end;
  Modulo := TPspForm(Bean('Modulo'));
  Sito().Fornitore := ProviderLabel();
  case Accesso.LoginExternal(Fornitore, QueryString('code'), QueryString('state')) of
    plTooMany:
      begin
        Modulo.Reject('fornitore', 'Troppi tentativi: riprova fra ' + IntToStr((Accesso.RetryAfter() + 59) div 60) + ' minuti.');
        Status(429, 'Too Many Requests');
        Header('Retry-After', IntToStr(Accesso.RetryAfter()));
        Mostra('Accesso', 'admin/entra');
      end;
    plRefused:
      begin
        Modulo.Reject('fornitore', 'L’ingresso con ' + ProviderLabel() + ' non è riuscito.');
        Status(401, 'Unauthorized');
        Mostra('Accesso', 'admin/entra');
      end;
    plEntered:
      Redirect(DoveAndare(Accesso));
    plSecondFactor:
      Redirect('/admin/codice');
    plEnroll:
      Redirect('/admin/attiva');
  end;
end;

{ Il controllo è del motore (TAccesso.Login): al più 5 tentativi ogni 5 minuti per indirizzo e 10
  per nome, lo stesso tempo e lo stesso messaggio per nome inesistente, utente disattivato e
  parola sbagliata, identificativo di sessione nuovo all'ingresso. Il registro lo scrive TAccesso. }
procedure TAdminEntraController.Post;
var
  Modulo: TPspForm;
  Casa, Dove: string;
begin
  Modulo := TPspForm(Bean('Modulo'));
  Modulo.Bind(['nome']);
  Sito().Fornitore := ProviderOffered(PublicUrl());
  case Accesso.Login(Modulo.Value('nome'), Form('parola')) of
    plTooMany:
      begin
        Modulo.Reject('parola', 'Troppi tentativi: riprova fra ' + IntToStr((Accesso.RetryAfter() + 59) div 60) + ' minuti.');
        Status(429, 'Too Many Requests');
        Header('Retry-After', IntToStr(Accesso.RetryAfter()));
        Mostra('Accesso', 'admin/entra');
      end;
    plRefused:
      begin
        Modulo.Reject('parola', 'Nome o parola d’ordine non validi.');
        Status(401, 'Unauthorized');
        Mostra('Accesso', 'admin/entra');
      end;
    plEntered:
      Redirect(DoveAndare(Accesso));
    { la parola è giusta, ma non è ancora dentro }
    plSecondFactor:
      Redirect('/admin/codice');
    plEnroll:
      Redirect('/admin/attiva');
  end;
end;

procedure TAdminCodiceController.Get;
begin
  if Accesso.PendingStep() = plSecondFactor then
    Mostra('Codice di verifica', 'admin/codice')
  else
    Redirect('/admin/entra');
end;

{ Il controllo è del motore (LoginCode): un codice vale una volta, al più 5 sbagliati ogni 5
  minuti per utente, e dieci minuti di tempo dopo la parola. }
procedure TAdminCodiceController.Post;
var
  Modulo: TPspForm;
  Esito: TPspLoginResult;
begin
  Modulo := TPspForm(Bean('Modulo'));
  Esito := Accesso.LoginCode(Form('codice'));
  if Esito = plEntered then
    Redirect(DoveAndare(Accesso))
  else if Esito = plTooMany then
  begin
    Modulo.Reject('codice', 'Troppi tentativi: riprova fra ' + IntToStr((Accesso.RetryAfter() + 59) div 60) + ' minuti.');
    Status(429, 'Too Many Requests');
    Header('Retry-After', IntToStr(Accesso.RetryAfter()));
    Mostra('Codice di verifica', 'admin/codice');
  end
  else if Accesso.PendingStep() = plSecondFactor then
  begin
    Modulo.Reject('codice', 'Codice non valido.');
    Status(401, 'Unauthorized');
    Mostra('Codice di verifica', 'admin/codice');
  end
  else
  begin
    Flash('avviso', 'Il tempo per il codice è finito: rientra con nome e parola d’ordine.');
    Redirect('/admin/entra');
  end;
end;

function TAdminAttivaController.PuoAttivare: Boolean;
begin
  if Accesso.Authenticated() then
    Result := not Accesso.TotpActive()
  else
    Result := Accesso.PendingStep() = plEnroll;
end;

{ Il segreto è lo stesso finché non viene confermato: ricaricare la pagina non lo cambia. }
procedure TAdminAttivaController.MostraAttivazione;
var
  Modulo: TPspForm;
begin
  Modulo := TPspForm(Bean('Modulo'));
  Modulo.SetValue('segreto', Accesso.TotpBegin());
  Modulo.SetValue('indirizzo', Accesso.TotpUri(NOME_DEL_SITO));
  if not Accesso.Authenticated() then
    Modulo.SetValue('obbligo', '1');
  { la pagina porta un segreto: non deve restare in memoria }
  Header('Cache-Control', 'no-store');
  Mostra('Attiva il secondo fattore', 'admin/attiva');
end;

procedure TAdminAttivaController.Get;
begin
  if PuoAttivare() then
    MostraAttivazione()
  else if Accesso.Authenticated() then
    Redirect('/admin/profilo')
  else
    Redirect('/admin/entra');
end;

{ Il primo codice che l'applicazione mostra conferma che il segreto è arrivato sul telefono: da
  qui il secondo fattore è attivo, e chi era a metà strada è dentro. I codici di riserva si
  vedono una volta, nella pagina dopo (il profilo). }
procedure TAdminAttivaController.Post;
var
  Codici: TList<String>;
  Testo: string;
  Indice: Int;
begin
  if not PuoAttivare() then
  begin
    if Accesso.Authenticated() then
      Redirect('/admin/profilo')
    else
      Redirect('/admin/entra');
    Exit;
  end;
  Codici := TList<String>.Create();
  if not Accesso.TotpConfirm(Form('codice'), Codici) then
  begin
    TPspForm(Bean('Modulo')).Reject('codice', 'Codice non valido: guarda che l’ora del telefono sia giusta e riprova.');
    Status(422, 'Unprocessable Content');
    MostraAttivazione();
    Exit;
  end;
  Testo := '';
  for Indice := 0 to Codici.Count - 1 do
    Testo := Testo + Codici[Indice] + ' ';
  Flash('codici-riserva', Trim(Testo));
  Flash('avviso', 'Secondo fattore attivo: da adesso dopo la parola d’ordine serve il codice del telefono.');
  Redirect('/admin/profilo');
end;

procedure TAdminCasaController.Get;
begin
  Redirect(CasaDelRuolo(Accesso.CurrentUser().Roles));
end;

procedure TAdminEsciController.Post;
begin
  Accesso.Logout();
  Flash('avviso', 'Sei uscito dall’area riservata.');
  Redirect('/');
end;

end.
