unit AdminRecuperoController;

{ Parola dimenticata. GET /admin/recupera: il modulo; POST manda, se c'è a chi, una lettera con
  un collegamento che vale una volta e per poco. GET /admin/reimposta/{token}: il modulo per la
  parola nuova; POST la cambia. Sono per chi non è entrato: la guardia li lascia passare. }

{$mode objfpc}{$H+}

interface

uses
  BaseController, UtenteDao, RecuperoDao;

type
  TAdminRecuperaController = class(TBottegaController)
  private
    function Disponibile: Boolean;
  protected
    procedure Get; override;
    procedure Post; override;
  end;

  TAdminReimpostaController = class(TBottegaController)
  private
    { L'utente del collegamento nell'indirizzo, se vale ancora; 0 (e la pagina che lo dice) se no. }
    function UtenteDelCollegamento(Recuperi: TRecuperoDao): Integer;
  protected
    procedure Get; override;
    procedure Post; override;
  end;

implementation

uses
  SysUtils, pspform, psppassword, ModelBase, UtenteModel;

const
  { per indirizzo di chi chiede, e per nome o indirizzo di posta chiesto }
  RICHIESTE = 5;
  RICHIESTE_PER_NOME = 3;
  ATTESA_SECONDI = 900;
  { la stessa risposta che l'utente esista o no: da qui non si impara chi è registrato }
  RISPOSTA = 'Se quel nome o indirizzo è di un utente che ha registrato la sua posta, è partita una lettera con un collegamento valido %d minuti.';

{ Senza posta, o senza sapere come si chiama il sito da fuori, un collegamento non si può mandare. }
function TAdminRecuperaController.Disponibile: Boolean;
begin
  Result := MailEnabled and (PublicUrl <> '');
end;

procedure TAdminRecuperaController.Get;
begin
  TPspForm(Bean('Modulo')).SetValue('disponibile', IntToStr(Ord(Disponibile)));
  Mostra('Parola dimenticata', 'admin/recupera');
end;

procedure TAdminRecuperaController.Post;
var
  Modulo: TPspForm;
  Utenti: TUtenteDao;
  Recuperi: TRecuperoDao;
  Chi: TUtente;
  Cercato, Token: string;
  Trovato: Boolean;
begin
  Modulo := TPspForm(Bean('Modulo'));
  Modulo.Bind(['chi']);
  Modulo.SetValue('disponibile', IntToStr(Ord(Disponibile)));
  Cercato := LowerCase(Trim(Modulo.Value('chi')));
  if not Disponibile then
    Modulo.Reject('chi', 'Su questo sito il recupero per posta non è configurato: chiedi a un amministratore.')
  else if (Cercato = '') or (Length(Cercato) > 120) then
    Modulo.Reject('chi', 'Scrivi il tuo nome o il tuo indirizzo di posta.')
  else if not RateLimit('admin-recupero:' + ServerVariable('REMOTE_ADDR'), RICHIESTE, ATTESA_SECONDI) or
    not RateLimit('admin-recupero-nome:' + Cercato, RICHIESTE_PER_NOME, ATTESA_SECONDI) then
  begin
    Modulo.Reject('chi', 'Troppe richieste: riprova più tardi.');
    Status(429, 'Too Many Requests');
  end;
  if not Modulo.Valid then
  begin
    Mostra('Parola dimenticata', 'admin/recupera');
    Exit;
  end;
  Chi := TUtente.Create;
  Utenti := TUtenteDao.Create(Db);
  Recuperi := TRecuperoDao.Create(Db);
  try
    if Pos('@', Cercato) > 0 then
      Trovato := Utenti.PerEmail(Cercato, Chi)
    else
      Trovato := Utenti.PerNome(Cercato, Chi);
    if Trovato and Chi.Attivo and (Chi.Email <> '') then
    begin
      { il token va solo nella lettera: nella base resta la sua impronta }
      Token := RandomToken;
      Recuperi.Crea(Chi.Id, TokenHash(Token));
      if SendMail(Chi.Email, 'Bottega: scegli una parola nuova',
        'Qualcuno, speriamo tu, ha chiesto di cambiare la parola d''ordine di «' + Chi.Nome + '» nell''area riservata della Bottega.' + LineEnding + LineEnding +
        'Per sceglierne una nuova apri questo collegamento entro ' + IntToStr(MINUTI_VALIDI) + ' minuti:' + LineEnding +
        PublicUrl + '/admin/reimposta/' + Token + LineEnding + LineEnding +
        'Vale una volta sola. Se non l''hai chiesto tu, non fare nulla: la parola resta quella di prima.' + LineEnding) then
        RegistraTentativo(Chi.Nome, 'recupero.chiesto', 'lettera mandata')
      else
        RegistraTentativo(Chi.Nome, 'recupero.chiesto', 'lettera non consegnata');
    end;
  finally
    Recuperi.Free;
    Utenti.Free;
    Chi.Free;
  end;
  Flash('avviso', Format(RISPOSTA, [MINUTI_VALIDI]));
  Redirect('/admin/entra');
end;

function TAdminReimpostaController.UtenteDelCollegamento(Recuperi: TRecuperoDao): Integer;
var
  Token: string;
  Posizione: Integer;
begin
  Result := 0;
  Token := QueryString('token');
  { un token è fatto di 64 cifre esadecimali: ogni altra cosa non si cerca nemmeno }
  if Length(Token) = 64 then
  begin
    Result := -1;
    for Posizione := 1 to Length(Token) do
      if not (Token[Posizione] in ['0'..'9', 'a'..'f']) then
        Result := 0;
    if Result = -1 then
      Result := Recuperi.UtenteDi(TokenHash(Token));
  end;
  { la pagina porta un segreto nell'indirizzo: non deve finire altrove come provenienza, né restare in memoria }
  Header('Referrer-Policy', 'no-referrer');
  Header('Cache-Control', 'no-store');
  if Result = 0 then
  begin
    Status(404, 'Not Found');
    TPspForm(Bean('Modulo')).SetValue('scaduto', '1');
    Mostra('Collegamento non valido', 'admin/reimposta');
  end;
end;

procedure TAdminReimpostaController.Get;
var
  Recuperi: TRecuperoDao;
begin
  Recuperi := TRecuperoDao.Create(Db);
  try
    if UtenteDelCollegamento(Recuperi) > 0 then
    begin
      TPspForm(Bean('Modulo')).SetValue('token', QueryString('token'));
      Mostra('Scegli una parola nuova', 'admin/reimposta');
    end;
  finally
    Recuperi.Free;
  end;
end;

procedure TAdminReimpostaController.Post;
var
  Modulo: TPspForm;
  Utenti: TUtenteDao;
  Recuperi: TRecuperoDao;
  Chi: TUtente;
  UtenteId: Integer;
begin
  Modulo := TPspForm(Bean('Modulo'));
  Chi := TUtente.Create;
  Utenti := TUtenteDao.Create(Db);
  Recuperi := TRecuperoDao.Create(Db);
  try
    UtenteId := UtenteDelCollegamento(Recuperi);
    if UtenteId = 0 then
      Exit;
    if not Utenti.PerId(UtenteId, Chi) or not Chi.Attivo then
    begin
      { disattivato dopo aver chiesto il collegamento: non rientra da qui }
      Recuperi.Consuma(UtenteId);
      Status(404, 'Not Found');
      Modulo.SetValue('scaduto', '1');
      Mostra('Collegamento non valido', 'admin/reimposta');
      Exit;
    end;
    if not ParolaAccettabile(Form('nuova')) then
      Modulo.Reject('nuova', Format('Almeno %d caratteri.', [PAROLA_MINIMA]))
    else if Form('nuova') <> Form('ripeti') then
      Modulo.Reject('ripeti', 'Le due parole non sono uguali.');
    if not Modulo.Valid then
    begin
      Modulo.SetValue('token', QueryString('token'));
      Mostra('Scegli una parola nuova', 'admin/reimposta');
      Exit;
    end;
    { la versione dell'utente cresce: chi era dentro con la parola di prima è fuori }
    Utenti.CambiaParola(Chi.Id, PspPasswordHash(Form('nuova')));
    Recuperi.Consuma(Chi.Id);
    RegistraTentativo(Chi.Nome, 'recupero.completato', 'parola cambiata dal collegamento');
    RateClear('admin-nome:' + Chi.Nome);
    RenewSession;
    Flash('avviso', 'Parola d’ordine cambiata: ora puoi entrare.');
    Redirect('/admin/entra');
  finally
    Recuperi.Free;
    Utenti.Free;
    Chi.Free;
  end;
end;

end.
