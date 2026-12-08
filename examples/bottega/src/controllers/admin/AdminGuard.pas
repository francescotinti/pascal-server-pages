unit AdminGuard;

{ La guardia dell'area /admin: gira prima di ogni controller che sta lì sotto. Senza
  amministratore configurato l'area non esiste; senza accesso si va alla pagina d'ingresso. }

{$mode objfpc}{$H+}

interface

uses
  pspbean;

const
  { il valore di sessione che dice chi è entrato }
  SESSIONE_ADMIN = 'admin';

type
  TAdminGuard = class(TPspInterceptor)
  public
    function Before(Controller: TPspController): Boolean; override;
  end;

implementation

uses
  Variants, AdminConfig;

function TAdminGuard.Before(Controller: TPspController): Boolean;
begin
  if not AdminEnabled then
  begin
    NotFound;
    ContentType('text/plain; charset=utf-8');
    Write('Pagina non trovata.');
    Exit(False);
  end;
  Result := (ServerVariable('PATH_INFO') = '/admin/entra') or
    (VarToStr(GetSession(SESSIONE_ADMIN)) = AdminName);
  if not Result then
    Redirect('/admin/entra');
end;

end.
