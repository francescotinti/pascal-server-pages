{ La base dei controller dell'area riservata: prima di tutto guarda se il ruolo di chi è entrato
  ammette questo indirizzo (lo ha già deciso la guardia, TAdminGuard). Chi non può riceve 403
  con una pagina, senza che Get o Post vengano chiamati. Un controller sotto /admin che non
  deriva da qui chiede comunque l'accesso (la guardia), ma non guarda il ruolo: derivare sempre. }
unit admincontroller;

interface

uses
  basecontroller, utentemodel, utentedao, accessoadmin;

type
  TAdminController = class(TBottegaController)
  private
    FUtenti: TUtenteDao;
    FAccesso: TAccesso;
  protected
    { chi è entrato }
    function Chi: TUtente;
  public
    procedure Handle; override;
  published
    property Utenti: TUtenteDao read FUtenti write FUtenti;
    { chi è entrato, per il motore: la sessione, i token per l'API }
    property Accesso: TAccesso read FAccesso write FAccesso;
  end;

implementation

function TAdminController.Chi: TUtente;
begin
  Result := TUtente(Bean('Utente'));
end;

procedure TAdminController.Handle;
begin
  if Chi().Permesso then
    inherited Handle()
  else
  begin
    Status(403, 'Forbidden');
    Mostra('Accesso negato', 'admin/vietato');
  end;
end;

end.
