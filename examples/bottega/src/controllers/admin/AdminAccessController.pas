unit AdminAccessController;

{ GET /admin/entra mostra il modulo d'accesso; POST lo controlla. POST /admin/esci chiude. }

{$mode objfpc}{$H+}

interface

uses
  BaseController;

type
  TAdminEntraController = class(TBottegaController)
  protected
    procedure Get; override;
    procedure Post; override;
  end;

  TAdminEsciController = class(TBottegaController)
  protected
    procedure Post; override;
  end;

implementation

uses
  SysUtils, Variants, pspform, AdminConfig, AdminGuard;

const
  TENTATIVI = 5;
  ATTESA_SECONDI = 300;

procedure TAdminEntraController.Get;
begin
  if VarToStr(GetSession(SESSIONE_ADMIN)) = AdminName then
    Redirect('/admin/ordini')
  else
    Mostra('Accesso', 'admin/entra');
end;

procedure TAdminEntraController.Post;
var
  Modulo: TPspForm;
  Chiave: string;
begin
  Modulo := TPspForm(Bean('Modulo'));
  Modulo.Bind(['nome']);
  { al più TENTATIVI ogni ATTESA_SECONDI dallo stesso indirizzo: oltre, la parola non viene
    nemmeno controllata (il controllo costa, ed è ciò che chi prova a indovinare vuole ripetere) }
  Chiave := 'admin-accesso:' + ServerVariable('REMOTE_ADDR');
  if not RateLimit(Chiave, TENTATIVI, ATTESA_SECONDI) then
  begin
    Modulo.Reject('parola', Format('Troppi tentativi: riprova fra %d minuti.', [(RateRetryAfter(Chiave) + 59) div 60]));
    Status(429, 'Too Many Requests');
    Header('Retry-After', IntToStr(RateRetryAfter(Chiave)));
    Mostra('Accesso', 'admin/entra');
    Exit;
  end;
  if not AdminLogin(Modulo.Value('nome'), Form('parola')) then
  begin
    { un solo messaggio per nome e parola: non si dice quale dei due era sbagliato }
    Modulo.Reject('parola', 'Nome o parola d’ordine non validi.');
    Status(401, 'Unauthorized');
    Mostra('Accesso', 'admin/entra');
    Exit;
  end;
  { identificativo di sessione nuovo: quello di prima dell'accesso non vale più }
  RateClear(Chiave);
  RenewSession;
  SetSession(SESSIONE_ADMIN, AdminName);
  Redirect('/admin/ordini');
end;

procedure TAdminEsciController.Post;
begin
  SetSession(SESSIONE_ADMIN, '');
  RenewSession;
  Flash('avviso', 'Sei uscito dall’area riservata.');
  Redirect('/');
end;

end.
