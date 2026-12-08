unit AdminUtentiController;

{ /admin/utenti: l'elenco. /admin/utenti/nuovo e /admin/utenti/{id}: creare un utente, cambiarne
  ruolo, stato e parola d'ordine. /admin/profilo: la propria parola. I primi due solo per gli
  amministratori (lo decide la guardia dall'indirizzo). }

{$mode objfpc}{$H+}

interface

uses
  pspform, AdminController, UtenteModel;

type
  TAdminUtentiController = class(TAdminController)
  protected
    procedure Get; override;
  end;

  TAdminUtenteController = class(TAdminController)
  private
    procedure CaricaRuoli(const Scelto: string);
    procedure MostraModulo(const Titolo: string);
    procedure Crea(Modulo: TPspForm);
    procedure Modifica(Modulo: TPspForm; Altro: TUtente);
  protected
    procedure Get; override;
    procedure Post; override;
  end;

  TAdminProfiloController = class(TAdminController)
  protected
    procedure Get; override;
    procedure Post; override;
  end;

implementation

uses
  SysUtils, Contnrs, psptable, pspdao, pspmail, psppassword, ModelBase, OpzioniModel, AdminGuard;

const
  PAROLA_CORTA = 'Almeno 10 caratteri.';

{ L'indirizzo di posta scritto in un modulo, in minuscolo; '' è ammesso (nessun indirizzo).
  Falso, con l'errore nel modulo, se non è un indirizzo. }
function LeggiEmail(Modulo: TPspForm; out Email: string): Boolean;
begin
  Email := LowerCase(Trim(Modulo.Value('email')));
  Modulo.SetValue('email', Email);
  Result := (Email = '') or ((Length(Email) <= 120) and PspIsEmail(Email));
  if not Result then
    Modulo.Reject('email', 'Non è un indirizzo di posta.');
end;

procedure TAdminUtentiController.Get;
var
  Tabella: TPspTable;
  Trovati: TObjectList;
  Indice, Riga: Integer;
  Utente: TUtente;
begin
  Tabella := TPspTable(Bean('Tabella'));
  Tabella.Setup('/admin/utenti', 50);
  Tabella.AddColumn('nome', 'Nome', False);
  Tabella.AddColumn('ruolo', 'Ruolo', False);
  Tabella.AddColumn('attivo', 'Attivo', False);
  Tabella.AddColumn('creato', 'Creato', False);
  Tabella.AddColumn('accesso', 'Ultimo accesso', False);
  Trovati := Utenti.Elenco;
  try
    Tabella.Total := Trovati.Count;
    for Indice := 0 to Trovati.Count - 1 do
    begin
      Utente := TUtente(Trovati[Indice]);
      Riga := Tabella.AddRow;
      Tabella.SetCellHtml(Riga, 'nome', '<a href="admin/utenti/' + IntToStr(Utente.Id) + '">' + Html(Utente.Nome) + '</a>');
      Tabella.SetCell(Riga, 'ruolo', Utente.Ruolo);
      if Utente.Attivo then
        Tabella.SetCell(Riga, 'attivo', 'sì')
      else
        Tabella.SetCell(Riga, 'attivo', 'no');
      Tabella.SetCell(Riga, 'creato', Utente.Creato);
      Tabella.SetCell(Riga, 'accesso', Utente.UltimoAccesso);
    end;
  finally
    Trovati.Free;
  end;
  Mostra('Utenti', 'admin/utenti');
end;

procedure TAdminUtenteController.CaricaRuoli(const Scelto: string);
var
  Scelte: TOpzioni;
  Indice: Integer;
begin
  { la variabile non può chiamarsi come la costante RUOLI: il Pascal non distingue le maiuscole }
  Scelte := TOpzioni(Bean('Ruoli'));
  for Indice := 0 to High(RUOLI) do
    Scelte.Aggiungi(RUOLI[Indice], RUOLI[Indice], DESCRIZIONI_RUOLI[Indice], 0);
  Scelte.Scelta := Scelto;
end;

procedure TAdminUtenteController.MostraModulo(const Titolo: string);
begin
  CaricaRuoli(TPspForm(Bean('Modulo')).Value('ruolo'));
  Mostra(Titolo, 'admin/utente');
end;

procedure TAdminUtenteController.Get;
var
  Modulo: TPspForm;
  Altro: TUtente;
begin
  Modulo := TPspForm(Bean('Modulo'));
  if QueryString('id') = 'nuovo' then
  begin
    Modulo.SetValue('id', 'nuovo');
    Modulo.SetValue('ruolo', 'ordini');
    Modulo.SetValue('attivo', '1');
    MostraModulo('Nuovo utente');
    Exit;
  end;
  Altro := TUtente.Create;
  try
    if not Utenti.PerId(StrToIntDef(QueryString('id'), 0), Altro) then
    begin
      NonTrovata;
      Exit;
    end;
    Modulo.SetValue('id', IntToStr(Altro.Id));
    Modulo.SetValue('nome', Altro.Nome);
    Modulo.SetValue('ruolo', Altro.Ruolo);
    Modulo.SetValue('attivo', IntToStr(Ord(Altro.Attivo)));
    Modulo.SetValue('email', Altro.Email);
    MostraModulo('Utente ' + Altro.Nome);
  finally
    Altro.Free;
  end;
end;

procedure TAdminUtenteController.Post;
var
  Modulo: TPspForm;
  Altro: TUtente;
begin
  Modulo := TPspForm(Bean('Modulo'));
  if QueryString('id') = 'nuovo' then
  begin
    Crea(Modulo);
    Exit;
  end;
  Altro := TUtente.Create;
  try
    if Utenti.PerId(StrToIntDef(QueryString('id'), 0), Altro) then
      Modifica(Modulo, Altro)
    else
      NonTrovata;
  finally
    Altro.Free;
  end;
end;

procedure TAdminUtenteController.Crea(Modulo: TPspForm);
var
  Nome, Email, Esito: string;
  Nuovo: TUtente;
begin
  Modulo.Bind(['nome', 'ruolo', 'email']);
  LeggiEmail(Modulo, Email);
  Modulo.SetValue('id', 'nuovo');
  Modulo.SetValue('attivo', '1');
  Nome := LowerCase(Trim(Modulo.Value('nome')));
  Modulo.SetValue('nome', Nome);
  Modulo.Required('nome', 'Scrivi un nome.');
  if (Nome <> '') and not NomeUtenteValido(Nome) then
    Modulo.Reject('nome', 'Da 3 a 40 fra lettere minuscole, cifre, punto e trattino.');
  Modulo.OneOf('ruolo', RUOLI, 'Scegli un ruolo.');
  if not ParolaAccettabile(Form('parola')) then
    Modulo.Reject('parola', PAROLA_CORTA);
  if Modulo.Valid then
    try
      Utenti.Crea(Nome, PspPasswordHash(Form('parola')), Modulo.Value('ruolo'));
    except
      on EPspDuplicateKey do
        Modulo.Reject('nome', 'C’è già un utente con questo nome.');
    end;
  if not Modulo.Valid then
  begin
    MostraModulo('Nuovo utente');
    Exit;
  end;
  Esito := 'Utente ' + Nome + ' creato.';
  if Email <> '' then
  begin
    Nuovo := TUtente.Create;
    try
      if Utenti.PerNome(Nome, Nuovo) and not Utenti.ImpostaEmail(Nuovo.Id, Email) then
        Esito := 'Utente ' + Nome + ' creato, ma senza indirizzo di posta: quello scritto è già di un altro utente.';
    finally
      Nuovo.Free;
    end;
  end;
  Registra('utente.creato', Nome, 'ruolo ' + Modulo.Value('ruolo'));
  Flash('avviso', Esito);
  Redirect('/admin/utenti');
end;

procedure TAdminUtenteController.Modifica(Modulo: TPspForm; Altro: TUtente);
var
  Ruolo, Parola, Email: string;
  Attivo, PerdeIlComando: Boolean;
begin
  Modulo.Bind(['ruolo', 'email']);
  LeggiEmail(Modulo, Email);
  Attivo := Form('attivo') = '1';
  Modulo.SetValue('id', IntToStr(Altro.Id));
  Modulo.SetValue('nome', Altro.Nome);
  Modulo.SetValue('attivo', IntToStr(Ord(Attivo)));
  Modulo.OneOf('ruolo', RUOLI, 'Scegli un ruolo.');
  Ruolo := Modulo.Value('ruolo');
  Parola := Form('parola');
  PerdeIlComando := (Altro.Ruolo = 'amministratore') and Altro.Attivo and ((Ruolo <> 'amministratore') or not Attivo);
  if (Altro.Id = Chi.Id) and ((Ruolo <> Altro.Ruolo) or not Attivo) then
    Modulo.Reject('ruolo', 'Non puoi cambiare il tuo ruolo né disattivarti: lo fa un altro amministratore.')
  else if PerdeIlComando and (Utenti.AmministratoriAttivi <= 1) then
    Modulo.Reject('ruolo', 'Deve restare almeno un amministratore attivo.');
  if (Parola <> '') and not ParolaAccettabile(Parola) then
    Modulo.Reject('parola', PAROLA_CORTA);
  if Modulo.Valid and (Email <> Altro.Email) then
  begin
    if Utenti.ImpostaEmail(Altro.Id, Email) then
      Registra('utente.modificato', Altro.Nome, 'indirizzo di posta cambiato')
    else
      Modulo.Reject('email', 'Questo indirizzo è già di un altro utente.');
  end;
  if not Modulo.Valid then
  begin
    MostraModulo('Utente ' + Altro.Nome);
    Exit;
  end;
  Utenti.Aggiorna(Altro.Id, Ruolo, Attivo);
  if (Ruolo <> Altro.Ruolo) or (Attivo <> Altro.Attivo) then
  begin
    if Attivo then
      Registra('utente.modificato', Altro.Nome, 'ruolo ' + Ruolo + ', può entrare')
    else
      Registra('utente.modificato', Altro.Nome, 'ruolo ' + Ruolo + ', non può entrare');
  end;
  if Parola <> '' then
  begin
    Utenti.CambiaParola(Altro.Id, PspPasswordHash(Parola));
    Registra('utente.parola', Altro.Nome, 'cambiata da un amministratore');
  end;
  Flash('avviso', 'Utente ' + Altro.Nome + ' aggiornato.');
  Redirect('/admin/utenti');
end;

procedure TAdminProfiloController.Get;
begin
  TPspForm(Bean('Modulo')).SetValue('email', Chi.Email);
  Mostra('Il tuo profilo', 'admin/profilo');
end;

{ Due moduli, tutti e due con la parola attuale: cambiare la parola, oppure (azione=email)
  l'indirizzo a cui arriva il collegamento per recuperarla. }
procedure TAdminProfiloController.Post;
var
  Modulo: TPspForm;
  Chiave, Email: string;
  CambiaEmail: Boolean;
begin
  Modulo := TPspForm(Bean('Modulo'));
  CambiaEmail := Form('azione') = 'email';
  Modulo.Bind(['email']);
  if not CambiaEmail then
    Modulo.SetValue('email', Chi.Email);
  Email := '';
  { anche chi è già dentro non può provare la parola attuale all'infinito (una sessione rubata) }
  Chiave := 'admin-profilo:' + IntToStr(Chi.Id);
  if not RateLimit(Chiave, 5, 300) then
    Modulo.Reject('attuale', 'Troppi tentativi: riprova fra qualche minuto.')
  else if not PspPasswordCheck(Form('attuale'), Chi.Impronta) then
    Modulo.Reject('attuale', 'La parola attuale non è questa.')
  else if CambiaEmail then
  begin
    if LeggiEmail(Modulo, Email) and not Utenti.ImpostaEmail(Chi.Id, Email) then
      Modulo.Reject('email', 'Questo indirizzo è già di un altro utente.');
  end
  else
  begin
    if not ParolaAccettabile(Form('nuova')) then
      Modulo.Reject('nuova', PAROLA_CORTA)
    else if Form('nuova') <> Form('ripeti') then
      Modulo.Reject('ripeti', 'Le due parole non sono uguali.');
  end;
  if not Modulo.Valid then
  begin
    Modulo.SetValue('azione', Form('azione'));
    Mostra('Il tuo profilo', 'admin/profilo');
    Exit;
  end;
  RateClear(Chiave);
  if CambiaEmail then
  begin
    Registra('utente.modificato', Chi.Nome, 'indirizzo di posta cambiato dal profilo');
    Flash('avviso', 'Indirizzo di posta salvato.');
    Redirect('/admin/profilo');
    Exit;
  end;
  Utenti.CambiaParola(Chi.Id, PspPasswordHash(Form('nuova')));
  Registra('utente.parola', Chi.Nome, 'cambiata dal profilo');
  { la versione è cresciuta: le altre sessioni di questo utente sono fuori, questa resta }
  Utenti.PerId(Chi.Id, Chi);
  RenewSession;
  SetSession(SESSIONE_VERSIONE, IntToStr(Chi.Versione));
  Flash('avviso', 'Parola d’ordine cambiata.');
  Redirect('/admin/profilo');
end;

end.
