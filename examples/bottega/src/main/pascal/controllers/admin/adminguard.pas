{ La guardia dell'area /admin: gira prima di ogni controller che sta lì sotto. Senza utenti (e
  senza il primo amministratore nell'ambiente) l'area non esiste; senza accesso si va alla
  pagina d'ingresso. Chi è entrato lo dice TAccesso (il motore rilegge l'utente a ogni richiesta:
  chi viene disattivato o cambia parola è fuori subito). Resta qui ciò che una regola <protect>
  non sa dire: il primo amministratore dall'ambiente, e l'area che senza utenti non esiste. }
unit adminguard;

interface

uses
  pspbean, utentedao, registrodao, accessoadmin;

type
  TAdminGuard = class(TPspInterceptor)
  private
    FUtenti: TUtenteDao;
    FRegistro: TRegistroDao;
    FAccesso: TAccesso;
  public
    function Before(Controller: TPspController): Boolean; override;
  published
    property Utenti: TUtenteDao read FUtenti write FUtenti;
    property Registro: TRegistroDao read FRegistro write FRegistro;
    { chi è entrato lo dice il motore (TPspAuth), con gli utenti di questo sito }
    property Accesso: TAccesso read FAccesso write FAccesso;
  end;

{ La zona dell'area riservata di un indirizzo: '/admin/ordini/BT0001?p=2' → 'ordini'. }
function ZonaDi(const Percorso: string): string;

implementation

uses
  SysUtils, pspscript, pspdao, adminconfig, modelbase, utentemodel;

function ZonaDi(const Percorso: string): string;
begin
  Result := Copy(Percorso, Length('/admin/'), Length(Percorso));
  if Pos('?', Result) >= 0 then
    Result := Copy(Result, 0, Pos('?', Result));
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
        { anche il telefono può essere perso: il secondo fattore si toglie, e al primo ingresso
          lo deve attivare di nuovo }
        Accesso.TotpDisableFor(IntToStr(Chi.Id));
      end
      else
        Utenti.Crea(AdminName(), AdminHash(), 'amministratore');
      Chi.Svuota();
      Registro.Scrivi(0, AdminName(), 'accesso.ripristino', AdminName(), 'dall''ambiente del programma', '');
      WriteLn(StdErr, 'bottega: amministratore «' + AdminName() + '» ripristinato dall''ambiente; togliere BOTTEGA_ADMIN_RESET');
    end;
    Percorso := ServerVariable('PATH_INFO');
    { /admin/ con la barra in fondo è per il dispatcher un altro indirizzo, che nessuno serve:
      vale /admin (TAdminCasaController) }
    if Percorso = '/admin/' then
    begin
      Redirect('/admin');
      Exit(False);
    end;
    { chi è entrato, se è ancora attivo e non ha cambiato parola, lo sa il motore; qui si riempie
      l'oggetto che le viste chiamano Utente, e si guarda che cosa il suo ruolo ammette }
    Id := 0;
    if Accesso.Authenticated() then
      Id := Numero(Accesso.CurrentUser().Id, 0);
    if (Id > 0) and Utenti.PerId(Id, Chi) then
    begin
      Chi.Permesso := RuoloPuo(Chi.Ruolo, ZonaDi(Percorso));
      Exit(True);
    end;
    Chi.Svuota();
    { accesso, codice, attivazione obbligata, ingresso da un fornitore esterno e recupero della parola sono per chi non è entrato
      (codice e attivazione servono solo a chi ha appena dato la parola giusta: lo guardano loro) }
    Result := (Percorso = '/admin/entra') or (Percorso = '/admin/codice') or (Percorso = '/admin/attiva')
      or (Percorso = '/admin/fornitore') or (Percorso = '/admin/ritorno') or (Percorso = '/admin/recupera') or (Copy(Percorso, 0, 17) = '/admin/reimposta/');
    if not Result then
    begin
      { dopo l'ingresso torna dove voleva andare (TAdminEntraController) }
      if ServerVariable('QUERY_STRING') <> '' then
        Accesso.RememberReturn(Percorso + '?' + ServerVariable('QUERY_STRING'))
      else
        Accesso.RememberReturn(Percorso);
      Redirect('/admin/entra');
    end;
  end;
end;

end.
