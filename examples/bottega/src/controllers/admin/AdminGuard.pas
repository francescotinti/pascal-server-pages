unit AdminGuard;

{ La guardia dell'area /admin: gira prima di ogni controller che sta lì sotto. Senza utenti (e
  senza il primo amministratore nell'ambiente) l'area non esiste; senza accesso si va alla
  pagina d'ingresso. L'utente si rilegge dalla base a ogni richiesta: chi viene disattivato o
  cambia ruolo lo sente subito, non alla scadenza della sessione. }

{$mode objfpc}{$H+}

interface

uses
  pspbean;

const
  { il valore di sessione che dice chi è entrato: l'id dell'utente }
  SESSIONE_ADMIN = 'admin';
  { la versione dell'utente al momento dell'accesso: se la parola cambia, la sessione non vale più }
  SESSIONE_VERSIONE = 'admin-versione';

type
  TAdminGuard = class(TPspInterceptor)
  public
    function Before(Controller: TPspController): Boolean; override;
  end;

implementation

uses
  SysUtils, Variants, pspdao, AdminConfig, ModelBase, UtenteModel, UtenteDao, RegistroDao;

{ '/admin/ordini/BT0001' → 'ordini' }
function ZonaDi(const Percorso: string): string;
begin
  Result := Copy(Percorso, Length('/admin/') + 1, MaxInt);
  if Pos('/', Result) > 0 then
    Result := Copy(Result, 1, Pos('/', Result) - 1);
end;

function TAdminGuard.Before(Controller: TPspController): Boolean;
var
  Utenti: TUtenteDao;
  Registro: TRegistroDao;
  Chi: TUtente;
  Percorso: string;
  Id: Integer;
begin
  Chi := TUtente(Bean('Utente'));
  Chi.Svuota;
  Utenti := TUtenteDao.Create(Db);
  try
    if Utenti.Quanti = 0 then
    begin
      if not AdminEnabled then
      begin
        NotFound;
        ContentType('text/plain; charset=utf-8');
        Write('Pagina non trovata.');
        Exit(False);
      end;
      { il primo amministratore, dall'ambiente del programma }
      try
        Utenti.Crea(AdminName, AdminHash, 'amministratore');
      except
        on EPspDuplicateKey do
          { un'altra richiesta è arrivata prima: va bene così }
      end;
    end;
    { parola dimenticata: l'ambiente chiede di ripristinare l'amministratore (una volta per avvio) }
    if AdminResetDue then
    begin
      if Utenti.PerNome(AdminName, Chi) then
      begin
        Utenti.Aggiorna(Chi.Id, 'amministratore', True);
        Utenti.CambiaParola(Chi.Id, AdminHash);
      end
      else
        Utenti.Crea(AdminName, AdminHash, 'amministratore');
      Chi.Svuota;
      Registro := TRegistroDao.Create(Db);
      try
        Registro.Scrivi(0, AdminName, 'accesso.ripristino', AdminName, 'dall''ambiente del programma', '');
      finally
        Registro.Free;
      end;
      WriteLn(StdErr, 'bottega: amministratore «', AdminName, '» ripristinato dall''ambiente; togliere BOTTEGA_ADMIN_RESET');
    end;
    Percorso := ServerVariable('PATH_INFO');
    Id := StrToIntDef(VarToStr(GetSession(SESSIONE_ADMIN)), 0);
    if (Id > 0) and Utenti.PerId(Id, Chi) and Chi.Attivo and
      (VarToStr(GetSession(SESSIONE_VERSIONE)) = IntToStr(Chi.Versione)) then
    begin
      Chi.Permesso := RuoloPuo(Chi.Ruolo, ZonaDi(Percorso));
      Exit(True);
    end;
    Chi.Svuota;
    if Id > 0 then
      SetSession(SESSIONE_ADMIN, '');
    { accesso e recupero della parola sono per chi non è entrato }
    Result := (Percorso = '/admin/entra') or (Percorso = '/admin/recupera') or (Copy(Percorso, 1, 17) = '/admin/reimposta/');
    if not Result then
      Redirect('/admin/entra');
  finally
    Utenti.Free;
  end;
end;

end.
