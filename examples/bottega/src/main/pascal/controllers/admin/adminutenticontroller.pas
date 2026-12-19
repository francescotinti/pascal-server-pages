{ Gli utenti dell'area riservata: una classe, un'azione per indirizzo e metodo (siteconfig.pas).
  GET /admin/utenti: l'elenco (Elenco). GET /admin/utenti/nuovo: il modulo vuoto (Nuovo); POST crea
  l'utente (Crea). GET /admin/utenti/(id): il modulo di un utente (Scheda); POST ne cambia ruolo,
  stato e parola d'ordine (Modifica). /admin/profilo, in una classe sua: la propria parola e il
  proprio indirizzo di posta (Vedi, Cambia). Gli utenti solo per gli amministratori (lo decide la
  guardia dall'indirizzo). I campi del modulo arrivano alle azioni come un oggetto, TDatiUtente. }
unit adminutenticontroller;

interface

uses
  pspbean, pspform, admincontroller, utentemodel;

type
  { I campi del modulo di un utente: il motore la riempie dalla richiesta e la passa alle azioni.
    Deriva da TPspRequestData: ogni sua proprietà la decide chi invia la richiesta, anche a mano.
    Per questo non è TUtente (che ha il numero, l'impronta della parola, la versione) e per
    questo ciò che c'è va comunque controllato nell'azione: Ruolo dev'essere uno di RUOLI, e
    nessuno cambia il proprio. Che chi chiama sia un amministratore l'ha già deciso la guardia. }
  TDatiUtente = class(TPspRequestData)
  private
    FNome, FRuolo, FEmail, FParola: string;
    FAttivo: Boolean;
  published
    property Nome: string read FNome write FNome;
    property Ruolo: string read FRuolo write FRuolo;
    property Email: string read FEmail write FEmail;
    property Attivo: Boolean read FAttivo write FAttivo;
    { la parola com'è scritta, spazi compresi: vive quanto la richiesta, si salva solo l'impronta }
    property Parola: string read FParola write FParola;
  end;

  TAdminUtentiController = class(TAdminController)
  private
    function Modulo: TPspForm;
    procedure CaricaRuoli(const Scelto: string);
    procedure MostraModulo(const Titolo: string);
  published
    procedure Elenco;
    procedure Nuovo;
    procedure Crea(Dati: TDatiUtente);
    procedure Scheda(Id: Int);
    procedure Modifica(Id: Int; Dati: TDatiUtente);
  end;

  TAdminProfiloController = class(TAdminController)
  published
    procedure Vedi;
    procedure Cambia(const Azione, Attuale, Nuova, Ripeti, Email: string);
  end;

implementation

uses
  SysUtils, Generics.Collections, psptable, pspdao, psputil, pspscript, psppassword, modelbase, opzionimodel, adminguard;

const
  PAROLA_CORTA = 'Almeno 10 caratteri.';

{ L'indirizzo di posta scritto in un modulo, in minuscolo; '' è ammesso (nessun indirizzo).
  Falso, con l'errore nel modulo, se non è un indirizzo. }
function LeggiEmail(Modulo: TPspForm; var Email: string): Boolean;
begin
  Email := LowerCase(Trim(Modulo.Value('email')));
  Modulo.SetValue('email', Email);
  Result := (Email = '') or ((Length(Email) <= 120) and PspIsEmail(Email));
  if not Result then
    Modulo.Reject('email', 'Non è un indirizzo di posta.');
end;

function TAdminUtentiController.Modulo: TPspForm;
begin
  Result := TPspForm(Bean('Modulo'));
end;

procedure TAdminUtentiController.Elenco;
var
  Tabella: TPspTable;
  Trovati: TList<TUtente>;
  Indice, Riga: Int;
  Utente: TUtente;
begin
  Tabella := TPspTable(Bean('Tabella'));
  Tabella.Setup('/admin/utenti', 50);
  Tabella.AddColumn('nome', 'Nome', False);
  Tabella.AddColumn('ruolo', 'Ruolo', False);
  Tabella.AddColumn('attivo', 'Attivo', False);
  Tabella.AddColumn('creato', 'Creato', False);
  Tabella.AddColumn('accesso', 'Ultimo accesso', False);
  Trovati := Utenti().Elenco();
  Tabella.Total := Trovati.Count;
  for Indice := 0 to Trovati.Count - 1 do
  begin
    Utente := Trovati[Indice];
    Riga := Tabella.AddRow();
    Tabella.SetCellHtml(Riga, 'nome', '<a href="admin/utenti/' + IntToStr(Utente.Id) + '">' + Html(Utente.Nome) + '</a>');
    Tabella.SetCell(Riga, 'ruolo', Utente.Ruolo);
    if Utente.Attivo then
      Tabella.SetCell(Riga, 'attivo', 'sì')
    else
      Tabella.SetCell(Riga, 'attivo', 'no');
    Tabella.SetCell(Riga, 'creato', DataOra(Utente.Creato));
    Tabella.SetCell(Riga, 'accesso', DataOra(Utente.UltimoAccesso));
  end;
  Mostra('Utenti', 'admin/utenti');
end;

procedure TAdminUtentiController.CaricaRuoli(const Scelto: string);
var
  Scelte: TOpzioni;
  Indice: Int;
begin
  { la variabile non può chiamarsi come la costante RUOLI: il Pascal non distingue le maiuscole }
  Scelte := TOpzioni(Bean('Ruoli'));
  for Indice := 0 to High(RUOLI) do
    Scelte.Aggiungi(RUOLI[Indice], RUOLI[Indice], DESCRIZIONI_RUOLI[Indice], 0);
  Scelte.Scelta := Scelto;
end;

procedure TAdminUtentiController.MostraModulo(const Titolo: string);
begin
  CaricaRuoli(Modulo().Value('ruolo'));
  Mostra(Titolo, 'admin/utente');
end;

procedure TAdminUtentiController.Nuovo;
begin
  Modulo().SetValue('id', 'nuovo');
  Modulo().SetValue('ruolo', 'ordini');
  Modulo().SetValue('attivo', '1');
  MostraModulo('Nuovo utente');
end;

procedure TAdminUtentiController.Scheda(Id: Int);
var
  Altro: TUtente;
begin
  Altro := TUtente.Create();
  if not Utenti().PerId(Id, Altro) then
  begin
    NonTrovata();
    Exit;
  end;
  Modulo().SetValue('id', IntToStr(Altro.Id));
  Modulo().SetValue('nome', Altro.Nome);
  Modulo().SetValue('ruolo', Altro.Ruolo);
  Modulo().SetValue('attivo', IntToStr(Ord(Altro.Attivo)));
  Modulo().SetValue('email', Altro.Email);
  MostraModulo('Utente ' + Altro.Nome);
end;

procedure TAdminUtentiController.Crea(Dati: TDatiUtente);
var
  Nome, Email, Esito: string;
  Creato: TUtente;
begin
  { dal modulo dipendono la vista (i valori da riscrivere, gli errori accanto ai campi) e i controlli }
  Modulo().SetValue('ruolo', Trim(Dati.Ruolo));
  Modulo().SetValue('email', Trim(Dati.Email));
  LeggiEmail(Modulo(), Email);
  Modulo().SetValue('id', 'nuovo');
  Modulo().SetValue('attivo', '1');
  Nome := LowerCase(Trim(Dati.Nome));
  Modulo().SetValue('nome', Nome);
  Modulo().Required('nome', 'Scrivi un nome.');
  if (Nome <> '') and not NomeUtenteValido(Nome) then
    Modulo().Reject('nome', 'Da 3 a 40 fra lettere minuscole, cifre, punto e trattino.');
  { il ruolo l'ha scritto chi invia: vale solo se è uno di quelli che esistono }
  Modulo().OneOf('ruolo', RUOLI, 'Scegli un ruolo.');
  if not ParolaAccettabile(Dati.Parola) then
    Modulo().Reject('parola', PAROLA_CORTA);
  if Modulo().Valid() then
    try
      Utenti().Crea(Nome, PspPasswordHash(Dati.Parola), Modulo().Value('ruolo'));
    except
      on EPspDuplicateKey do
        Modulo().Reject('nome', 'C’è già un utente con questo nome.');
    end;
  if not Modulo().Valid() then
  begin
    MostraModulo('Nuovo utente');
    Exit;
  end;
  Esito := 'Utente ' + Nome + ' creato.';
  if Email <> '' then
  begin
    Creato := TUtente.Create();
    if Utenti().PerNome(Nome, Creato) and not Utenti().ImpostaEmail(Creato.Id, Email) then
      Esito := 'Utente ' + Nome + ' creato, ma senza indirizzo di posta: quello scritto è già di un altro utente.';
  end;
  Registra('utente.creato', Nome, 'ruolo ' + Modulo().Value('ruolo'));
  Flash('avviso', Esito);
  Redirect('/admin/utenti');
end;

procedure TAdminUtentiController.Modifica(Id: Int; Dati: TDatiUtente);
var
  Ruolo, Parola, Email: string;
  Attivo, PerdeIlComando: Boolean;
  Altro: TUtente;
begin
  Altro := TUtente.Create();
  if not Utenti().PerId(Id, Altro) then
  begin
    NonTrovata();
    Exit;
  end;
  { il nome non si cambia: quello di Dati, se chi invia l'ha aggiunto, non si guarda nemmeno }
  Modulo().SetValue('ruolo', Trim(Dati.Ruolo));
  Modulo().SetValue('email', Trim(Dati.Email));
  LeggiEmail(Modulo(), Email);
  Attivo := Dati.Attivo;
  Modulo().SetValue('id', IntToStr(Altro.Id));
  Modulo().SetValue('nome', Altro.Nome);
  Modulo().SetValue('attivo', IntToStr(Ord(Attivo)));
  { il ruolo l'ha scritto chi invia: vale solo se è uno di quelli che esistono }
  Modulo().OneOf('ruolo', RUOLI, 'Scegli un ruolo.');
  Ruolo := Modulo().Value('ruolo');
  Parola := Dati.Parola;
  PerdeIlComando := (Altro.Ruolo = 'amministratore') and Altro.Attivo and ((Ruolo <> 'amministratore') or not Attivo);
  if (Altro.Id = Chi().Id) and ((Ruolo <> Altro.Ruolo) or not Attivo) then
    Modulo().Reject('ruolo', 'Non puoi cambiare il tuo ruolo né disattivarti: lo fa un altro amministratore.')
  else if PerdeIlComando and (Utenti().AmministratoriAttivi() <= 1) then
    Modulo().Reject('ruolo', 'Deve restare almeno un amministratore attivo.');
  if (Parola <> '') and not ParolaAccettabile(Parola) then
    Modulo().Reject('parola', PAROLA_CORTA);
  if Modulo().Valid() and (Email <> Altro.Email) then
  begin
    if Utenti().ImpostaEmail(Altro.Id, Email) then
      Registra('utente.modificato', Altro.Nome, 'indirizzo di posta cambiato')
    else
      Modulo().Reject('email', 'Questo indirizzo è già di un altro utente.');
  end;
  if not Modulo().Valid() then
  begin
    MostraModulo('Utente ' + Altro.Nome);
    Exit;
  end;
  Utenti().Aggiorna(Altro.Id, Ruolo, Attivo);
  if (Ruolo <> Altro.Ruolo) or (Attivo <> Altro.Attivo) then
  begin
    if Attivo then
      Registra('utente.modificato', Altro.Nome, 'ruolo ' + Ruolo + ', può entrare')
    else
      Registra('utente.modificato', Altro.Nome, 'ruolo ' + Ruolo + ', non può entrare');
  end;
  if Parola <> '' then
  begin
    Utenti().CambiaParola(Altro.Id, PspPasswordHash(Parola));
    Registra('utente.parola', Altro.Nome, 'cambiata da un amministratore');
  end;
  Flash('avviso', 'Utente ' + Altro.Nome + ' aggiornato.');
  Redirect('/admin/utenti');
end;

procedure TAdminProfiloController.Vedi;
begin
  TPspForm(Bean('Modulo')).SetValue('email', Chi().Email);
  Mostra('Il tuo profilo', 'admin/profilo');
end;

{ Due moduli, tutti e due con la parola attuale: cambiare la parola, oppure (azione=email)
  l'indirizzo a cui arriva il collegamento per recuperarla. }
procedure TAdminProfiloController.Cambia(const Azione, Attuale, Nuova, Ripeti, Email: string);
var
  Modulo: TPspForm;
  Chiave, Scritto: string;
  CambiaEmail: Boolean;
begin
  Modulo := TPspForm(Bean('Modulo'));
  CambiaEmail := Azione = 'email';
  Modulo.SetValue('email', Trim(Email));
  if not CambiaEmail then
    Modulo.SetValue('email', Chi().Email);
  Scritto := '';
  { anche chi è già dentro non può provare la parola attuale all'infinito (una sessione rubata) }
  Chiave := 'admin-profilo:' + IntToStr(Chi().Id);
  if not RateLimit(Chiave, 5, 300) then
    Modulo.Reject('attuale', 'Troppi tentativi: riprova fra qualche minuto.')
  else if not PspPasswordCheck(Attuale, Chi().Impronta) then
    Modulo.Reject('attuale', 'La parola attuale non è questa.')
  else if CambiaEmail then
  begin
    if LeggiEmail(Modulo, Scritto) and not Utenti().ImpostaEmail(Chi().Id, Scritto) then
      Modulo.Reject('email', 'Questo indirizzo è già di un altro utente.');
  end
  else
  begin
    if not ParolaAccettabile(Nuova) then
      Modulo.Reject('nuova', PAROLA_CORTA)
    else if Nuova <> Ripeti then
      Modulo.Reject('ripeti', 'Le due parole non sono uguali.');
  end;
  if not Modulo.Valid() then
  begin
    Modulo.SetValue('azione', Azione);
    Mostra('Il tuo profilo', 'admin/profilo');
    Exit;
  end;
  RateClear(Chiave);
  if CambiaEmail then
  begin
    Registra('utente.modificato', Chi().Nome, 'indirizzo di posta cambiato dal profilo');
    Flash('avviso', 'Indirizzo di posta salvato.');
    Redirect('/admin/profilo');
    Exit;
  end;
  Utenti().CambiaParola(Chi().Id, PspPasswordHash(Nuova));
  Registra('utente.parola', Chi().Nome, 'cambiata dal profilo');
  { la versione è cresciuta: le altre sessioni di questo utente sono fuori, questa resta }
  Utenti().PerId(Chi().Id, Chi());
  RenewSession();
  SetSession(SESSIONE_VERSIONE, PspText(IntToStr(Chi().Versione)));
  Flash('avviso', 'Parola d’ordine cambiata.');
  Redirect('/admin/profilo');
end;

end.