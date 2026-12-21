{ GET /admin/entra mostra il modulo d'accesso; POST lo controlla. POST /admin/esci chiude. }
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
  SysUtils, pspform, pspauth, adminguard, modelbase, utentemodel;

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
      begin
        { dove voleva andare prima di entrare, se è nell'area e il suo ruolo lo ammette;
          altrimenti la pagina del suo ruolo }
        Casa := CasaDelRuolo(Accesso.CurrentUser().Roles);
        Dove := Accesso.ReturnAddress(Casa);
        if (Copy(Dove, 0, 7) <> '/admin/') or not RuoloPuo(Accesso.CurrentUser().Roles, ZonaDi(Dove)) then
          Dove := Casa;
        Redirect(Dove);
      end;
  end;
end;

procedure TAdminEsciController.Post;
begin
  Accesso.Logout();
  Flash('avviso', 'Sei uscito dall’area riservata.');
  Redirect('/');
end;

end.
