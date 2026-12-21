{ Parola dimenticata. GET /admin/recupera: il modulo; POST manda, se c'è a chi, una lettera con
  un collegamento che vale una volta e per poco. GET /admin/reimposta/(token): il modulo per la
  parola nuova; POST la cambia. Sono per chi non è entrato: la guardia li lascia passare. }
unit adminrecuperocontroller;

interface

uses
  basecontroller, utentedao, accessoadmin;

const
  { quanto vale un collegamento }
  MINUTI_VALIDI = 30;
  { lo scopo dei valori monouso del motore (TPspAuth.IssueOnce) usati qui }
  SCOPO_RECUPERO = 'recupero';

type
  TAdminRecuperaController = class(TBottegaController)
  private
    FAccesso: TAccesso;
    FUtenti: TUtenteDao;
    function Disponibile: Boolean;
  protected
    procedure Get; override;
    procedure Post; override;
  published
    property Accesso: TAccesso read FAccesso write FAccesso;
    property Utenti: TUtenteDao read FUtenti write FUtenti;
  end;

  TAdminReimpostaController = class(TBottegaController)
  private
    FAccesso: TAccesso;
    FUtenti: TUtenteDao;
    { L'utente del collegamento nell'indirizzo, se vale ancora; 0 (e la pagina che lo dice) se no. }
    function UtenteDelCollegamento: Int;
  protected
    procedure Get; override;
    procedure Post; override;
  published
    property Accesso: TAccesso read FAccesso write FAccesso;
    property Utenti: TUtenteDao read FUtenti write FUtenti;
  end;

implementation

uses
  SysUtils, pspform, psppassword, psputil, modelbase, utentemodel;

const
  { per indirizzo di chi chiede, e per nome o indirizzo di posta chiesto }
  RICHIESTE = 5;
  RICHIESTE_PER_NOME = 3;
  ATTESA_SECONDI = 900;
  { la stessa risposta che l'utente esista o no: da qui non si impara chi è registrato }
  RISPOSTA_PRIMA = 'Se quel nome o indirizzo è di un utente che ha registrato la sua posta, è partita una lettera con un collegamento valido ';
  RISPOSTA_DOPO = ' minuti.';

{ Senza posta, o senza sapere come si chiama il sito da fuori, un collegamento non si può mandare. }
function TAdminRecuperaController.Disponibile: Boolean;
begin
  Result := MailEnabled() and (PublicUrl() <> '');
end;

procedure TAdminRecuperaController.Get;
begin
  TPspForm(Bean('Modulo')).SetValue('disponibile', IntToStr(Ord(Disponibile())));
  Mostra('Parola dimenticata', 'admin/recupera');
end;

procedure TAdminRecuperaController.Post;
var
  Modulo: TPspForm;
  Chi: TUtente;
  Cercato, Token: string;
  Trovato: Boolean;
begin
  Modulo := TPspForm(Bean('Modulo'));
  Modulo.Bind(['chi']);
  Modulo.SetValue('disponibile', IntToStr(Ord(Disponibile())));
  Cercato := LowerCase(Trim(Modulo.Value('chi')));
  if not Disponibile() then
    Modulo.Reject('chi', 'Su questo sito il recupero per posta non è configurato: chiedi a un amministratore.')
  else if (Cercato = '') or (Length(Cercato) > 120) then
    Modulo.Reject('chi', 'Scrivi il tuo nome o il tuo indirizzo di posta.')
  else if not RateLimit('admin-recupero:' + ServerVariable('REMOTE_ADDR'), RICHIESTE, ATTESA_SECONDI) or
    not RateLimit('admin-recupero-nome:' + Cercato, RICHIESTE_PER_NOME, ATTESA_SECONDI) then
  begin
    Modulo.Reject('chi', 'Troppe richieste: riprova più tardi.');
    Status(429, 'Too Many Requests');
  end;
  if not Modulo.Valid() then
  begin
    Mostra('Parola dimenticata', 'admin/recupera');
    Exit;
  end;
  Chi := TUtente.Create();
  if Pos('@', Cercato) >= 0 then
    Trovato := Utenti.PerEmail(Cercato, Chi)
  else
    Trovato := Utenti.PerNome(Cercato, Chi);
  if Trovato and Chi.Attivo and (Chi.Email <> '') then
  begin
    { un valore monouso del motore: va solo nella lettera, nella base resta la sua impronta }
    Token := Accesso.IssueOnce(SCOPO_RECUPERO, IntToStr(Chi.Id), MINUTI_VALIDI);
    if SendMail(Chi.Email, 'Bottega: scegli una parola nuova',
      'Qualcuno, speriamo tu, ha chiesto di cambiare la parola d''ordine di «' + Chi.Nome + '» nell''area riservata dell''Bottega.' + #10 + #10 +
      'Per sceglierne una nuova apri questo collegamento entro ' + IntToStr(MINUTI_VALIDI) + ' minuti:' + #10 +
      PublicUrl() + '/admin/reimposta/' + Token + #10 + #10 +
      'Vale una volta sola. Se non l''hai chiesto tu, non fare nulla: la parola resta quella di prima.' + #10) then
      RegistraTentativo(Chi.Nome, 'recupero.chiesto', 'lettera mandata')
    else
      RegistraTentativo(Chi.Nome, 'recupero.chiesto', 'lettera non consegnata');
  end;
  Flash('avviso', RISPOSTA_PRIMA + IntToStr(MINUTI_VALIDI) + RISPOSTA_DOPO);
  Redirect('/admin/entra');
end;

function TAdminReimpostaController.UtenteDelCollegamento: Int;
var
  Token, Carico: string;
begin
  Result := 0;
  Token := QueryString('token');
  { un token è fatto di 64 cifre esadecimali: ogni altra cosa non si cerca nemmeno }
  if (Length(Token) = 64) and PspOnlyChars(Token, '0123456789abcdef') and Accesso.PeekOnce(SCOPO_RECUPERO, Token, Carico) then
    Result := Numero(Carico, 0);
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
begin
  if UtenteDelCollegamento() > 0 then
  begin
    TPspForm(Bean('Modulo')).SetValue('token', QueryString('token'));
    Mostra('Scegli una parola nuova', 'admin/reimposta');
  end;
end;

procedure TAdminReimpostaController.Post;
var
  Modulo: TPspForm;
  Chi: TUtente;
  UtenteId: Int;
  Carico: string;
begin
  Modulo := TPspForm(Bean('Modulo'));
  Chi := TUtente.Create();
  UtenteId := UtenteDelCollegamento();
  if UtenteId = 0 then
    Exit;
  if not Utenti.PerId(UtenteId, Chi) or not Chi.Attivo then
  begin
    { disattivato dopo aver chiesto il collegamento: non rientra da qui }
    Accesso.DropOnce(SCOPO_RECUPERO, IntToStr(UtenteId));
    Status(404, 'Not Found');
    Modulo.SetValue('scaduto', '1');
    Mostra('Collegamento non valido', 'admin/reimposta');
    Exit;
  end;
  if not ParolaAccettabile(Form('nuova')) then
    Modulo.Reject('nuova', 'Almeno ' + IntToStr(PAROLA_MINIMA) + ' caratteri.')
  else if Form('nuova') <> Form('ripeti') then
    Modulo.Reject('ripeti', 'Le due parole non sono uguali.');
  if not Modulo.Valid() then
  begin
    Modulo.SetValue('token', QueryString('token'));
    Mostra('Scegli una parola nuova', 'admin/reimposta');
    Exit;
  end;
  { il collegamento si usa qui, una volta sola anche fra due invii insieme }
  if not Accesso.ConsumeOnce(SCOPO_RECUPERO, QueryString('token'), Carico) then
  begin
    Status(404, 'Not Found');
    Modulo.SetValue('scaduto', '1');
    Mostra('Collegamento non valido', 'admin/reimposta');
    Exit;
  end;
  { la versione dell'utente cresce: chi era dentro con la parola di prima è fuori }
  Utenti.CambiaParola(Chi.Id, PspPasswordHash(Form('nuova')));
  { gli altri collegamenti chiesti da quell'utente non valgono più }
  Accesso.DropOnce(SCOPO_RECUPERO, IntToStr(Chi.Id));
  RegistraTentativo(Chi.Nome, 'recupero.completato', 'parola cambiata dal collegamento');
  Accesso.ClearAttempts(Chi.Nome);
  RenewSession();
  Flash('avviso', 'Parola d’ordine cambiata: ora puoi entrare.');
  Redirect('/admin/entra');
end;

end.
