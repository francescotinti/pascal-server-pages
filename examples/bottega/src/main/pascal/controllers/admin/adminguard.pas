{ La guardia dell'area /admin: gira prima di ogni controller che sta lì sotto. Senza utenti (e
  senza il primo amministratore nell'ambiente) l'area non esiste; senza accesso si va alla
  pagina d'ingresso. L'utente si rilegge dalla base a ogni richiesta: chi viene disattivato o
  cambia ruolo lo sente subito, non alla scadenza della sessione. }
unit adminguard;

interface

uses
  pspbean, utentedao, registrodao;

const
  { il valore di sessione che dice chi è entrato: l'id dell'utente }
  SESSIONE_ADMIN = 'admin';
  { la versione dell'utente al momento dell'accesso: se la parola cambia, la sessione non vale più }
  SESSIONE_VERSIONE = 'admin-versione';

type
  TAdminGuard = class(TPspInterceptor)
  private
    FUtenti: TUtenteDao;
    FRegistro: TRegistroDao;
  public
    function Before(Controller: TPspController): Boolean; override;
  published
    property Utenti: TUtenteDao read FUtenti write FUtenti;
    property Registro: TRegistroDao read FRegistro write FRegistro;
  end;

implementation

uses
  SysUtils, pspscript, pspdao, adminconfig, modelbase, utentemodel;

{ '/admin/ordini/BT0001' → 'ordini' }
function ZonaDi(const Percorso: string): string;
begin
  Result := Copy(Percorso, Length('/admin/'), Length(Percorso));
  if Pos('/', Result) >= 0 then
    Result := Copy(Result, 0, Pos('/', Result));
end;

function TAdminGuard.Before(Controller: TPspController): Boolean;
var
  Chi: TUtente;
  Percorso: string;
  Id: Int;
begin
  Chi := TUtente(Bean('Utente'));
  Chi.Svuota();
  begin
    if Utenti.Quanti() = 0 then
    begin
      if not AdminEnabled() then
      begin
        NotFound();
        ContentType('text/plain; charset=utf-8');
        Write('Pagina non trovata.');
        Exit(False);
      end;
      { il primo amministratore, dall'ambiente del programma }
      try
        Utenti.Crea(AdminName(), AdminHash(), 'amministratore');
      except
        on EPspDuplicateKey do
          { un'altra richiesta è arrivata prima: va bene così };
      end;
    end;
    { parola dimenticata: l'ambiente chiede di ripristinare l'amministratore (una volta per avvio) }
    if AdminResetDue() then
    begin
      if Utenti.PerNome(AdminName(), Chi) then
      begin
        Utenti.Aggiorna(Chi.Id, 'amministratore', True);
        Utenti.CambiaParola(Chi.Id, AdminHash());
      end
      else
        Utenti.Crea(AdminName(), AdminHash(), 'amministratore');
      Chi.Svuota();
      Registro.Scrivi(0, AdminName(), 'accesso.ripristino', AdminName(), 'dall''ambiente del programma', '');
      WriteLn(StdErr, 'bottega: amministratore «' + AdminName() + '» ripristinato dall''ambiente; togliere BOTTEGA_ADMIN_RESET');
    end;
    Percorso := ServerVariable('PATH_INFO');
    Id := Numero(SessionText(SESSIONE_ADMIN), 0);
    if (Id > 0) and Utenti.PerId(Id, Chi) and Chi.Attivo and
      (SessionText(SESSIONE_VERSIONE) = IntToStr(Chi.Versione)) then
    begin
      Chi.Permesso := RuoloPuo(Chi.Ruolo, ZonaDi(Percorso));
      Exit(True);
    end;
    Chi.Svuota();
    if Id > 0 then
      SetSession(SESSIONE_ADMIN, PspText(''));
    { accesso e recupero della parola sono per chi non è entrato }
    Result := (Percorso = '/admin/entra') or (Percorso = '/admin/recupera') or (Copy(Percorso, 0, 17) = '/admin/reimposta/');
    if not Result then
      Redirect('/admin/entra');
  end;
end;

end.
