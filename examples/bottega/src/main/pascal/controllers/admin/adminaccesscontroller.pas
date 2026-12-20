{ GET /admin/entra mostra il modulo d'accesso; POST lo controlla. POST /admin/esci chiude. }
unit adminaccesscontroller;

interface

uses
  basecontroller, utentedao;

type
  TAdminEntraController = class(TBottegaController)
  private
    FUtenti: TUtenteDao;
  protected
    procedure Get; override;
    procedure Post; override;
  published
    property Utenti: TUtenteDao read FUtenti write FUtenti;
  end;

  TAdminEsciController = class(TBottegaController)
  protected
    procedure Post; override;
  end;

implementation

uses
  SysUtils, pspscript, pspform, psppassword, adminconfig, adminguard, modelbase, utentemodel;

const
  { per indirizzo: chi prova a indovinare da un posto solo }
  TENTATIVI = 5;
  { per nome: chi prova lo stesso nome da molti indirizzi }
  TENTATIVI_PER_NOME = 10;
  ATTESA_SECONDI = 300;

procedure TAdminEntraController.Get;
var
  Chi: TUtente;
begin
  Chi := TUtente(Bean('Utente'));
  if Chi.Id > 0 then
    Redirect(CasaDelRuolo(Chi.Ruolo))
  else
    Mostra('Accesso', 'admin/entra');
end;

procedure TAdminEntraController.Post;
var
  Modulo: TPspForm;
  Chi: TUtente;
  Nome, ChiaveIndirizzo, ChiaveNome, Fermata: string;
  Giusta: Boolean;
begin
  Modulo := TPspForm(Bean('Modulo'));
  Modulo.Bind(['nome']);
  Nome := LowerCase(Trim(Modulo.Value('nome')));
  { oltre il limite la parola non viene nemmeno controllata (il controllo costa, ed è ciò che
    chi prova a indovinare vuole ripetere) }
  ChiaveIndirizzo := 'admin-accesso:' + ServerVariable('REMOTE_ADDR');
  ChiaveNome := 'admin-nome:' + Nome;
  Fermata := '';
  if not RateLimit(ChiaveIndirizzo, TENTATIVI, ATTESA_SECONDI) then
    Fermata := ChiaveIndirizzo
  else if not RateLimit(ChiaveNome, TENTATIVI_PER_NOME, ATTESA_SECONDI) then
    Fermata := ChiaveNome;
  if Fermata <> '' then
  begin
    Modulo.Reject('parola', 'Troppi tentativi: riprova fra ' + IntToStr((RateRetryAfter(Fermata) + 59) div 60) + ' minuti.');
    Status(429, 'Too Many Requests');
    Header('Retry-After', IntToStr(RateRetryAfter(Fermata)));
    Mostra('Accesso', 'admin/entra');
    Exit;
  end;
  Chi := TUtente(Bean('Utente'));
  begin
    { l'impronta si calcola sempre, anche per un nome che non c'è o un utente disattivato:
      stesso tempo e stesso messaggio nei tre casi }
    if Utenti.PerNome(Nome, Chi) and Chi.Attivo then
      Giusta := PspPasswordCheck(Form('parola'), Chi.Impronta)
    else
    begin
      PspPasswordCheck(Form('parola'), ImprontaFinta());
      Giusta := False;
    end;
    if not Giusta then
    begin
      Chi.Svuota();
      RegistraTentativo(Nome, 'accesso.fallito', '');
      Modulo.Reject('parola', 'Nome o parola d’ordine non validi.');
      Status(401, 'Unauthorized');
      Mostra('Accesso', 'admin/entra');
      Exit;
    end;
    RateClear(ChiaveIndirizzo);
    RateClear(ChiaveNome);
    { identificativo di sessione nuovo: quello di prima dell'accesso non vale più }
    RenewSession();
    SetSession(SESSIONE_ADMIN, PspText(IntToStr(Chi.Id)));
    SetSession(SESSIONE_VERSIONE, PspText(IntToStr(Chi.Versione)));
    Utenti.SegnaAccesso(Chi.Id);
    Registra('accesso.riuscito', '', '');
    Redirect(CasaDelRuolo(Chi.Ruolo));
  end;
end;

procedure TAdminEsciController.Post;
begin
  if TUtente(Bean('Utente')).Id > 0 then
    Registra('accesso.uscita', '', '');
  SetSession(SESSIONE_ADMIN, PspText(''));
  RenewSession();
  Flash('avviso', 'Sei uscito dall’area riservata.');
  Redirect('/');
end;

end.
