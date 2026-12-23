{ Gli utenti dell'area riservata: una classe, un'azione per indirizzo e metodo (context.xml).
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
    FAttivo, FTogliFattore: Boolean;
  published
    property Nome: string read FNome write FNome;
    property Ruolo: string read FRuolo write FRuolo;
    property Email: string read FEmail write FEmail;
    property Attivo: Boolean read FAttivo write FAttivo;
    { la parola com'è scritta, spazi compresi: vive quanto la richiesta, si salva solo l'impronta }
    property Parola: string read FParola write FParola;
    { telefono perso: l'amministratore toglie il secondo fattore a un altro utente }
    property TogliFattore: Boolean read FTogliFattore write FTogliFattore;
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
  private
    { la vista del profilo, con la tabella dei token di chi è entrato }
    procedure MostraProfilo;
  published
    procedure Vedi;
    procedure Cambia(const Azione, Attuale, Nuova, Ripeti, Email: string);
    { i token personali per l'API (/api/prodotti): li tiene il motore, TAccesso }
    procedure Emetti(const Nome, Ambito: string; Giorni: Int);
    procedure Revoca(const Id: string);
    { il secondo fattore di chi è entrato: rifare i codici di riserva o toglierlo, ridando un codice }
    procedure Fattore(const Azione, Codice: string);
  end;

implementation

uses
  SysUtils, Generics.Collections, psptable, pspdao, psputil, pspscript, psppassword, pspauth, modelbase, opzionimodel;

const
  PAROLA_CORTA = 'Almeno 10 caratteri.';

{ L'indirizzo di posta scritto in un modulo, in minuscolo; '' è ammesso (nessun indirizzo).
  Falso, con l'errore nel modulo, se non è un indirizzo. }
function LeggiEmail(Modulo: TPspForm; var Email: string): Boolean;
begin
  Email := LowerCase(Trim(Modulo.Value('email')));
  Modulo.SetValue('email', Email);
  { il validatore del motore: un indirizzo scritto bene, con un dominio che esiste }
  Modulo.MaxLength('email', 120, 'Non è un indirizzo di posta.');
  Modulo.CheckAs('email', 'email', 'Non è un indirizzo di posta.');
  Result := Modulo.Error('email') = '';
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
  Trovati := Utenti.Elenco();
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
  { le etichette delle caselle che la vista scrive con Modulo.Input }
  Modulo().SetLabel('nome', 'Nome (lettere minuscole, cifre, punto, trattino)');
  Modulo().SetLabel('email', 'Indirizzo di posta, per recuperare la parola (facoltativo)');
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
  if not Utenti.PerId(Id, Altro) then
  begin
    NonTrovata();
    Exit;
  end;
  Modulo().SetValue('id', IntToStr(Altro.Id));
  Modulo().SetValue('nome', Altro.Nome);
  Modulo().SetValue('ruolo', Altro.Ruolo);
  Modulo().SetValue('attivo', IntToStr(Ord(Altro.Attivo)));
  Modulo().SetValue('email', Altro.Email);
  if Accesso.TotpActiveFor(IntToStr(Altro.Id)) then
    Modulo().SetValue('fattore', '1');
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
      Utenti.Crea(Nome, PspPasswordHash(Dati.Parola), Modulo().Value('ruolo'));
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
    if Utenti.PerNome(Nome, Creato) and not Utenti.ImpostaEmail(Creato.Id, Email) then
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
  if not Utenti.PerId(Id, Altro) then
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
  if Accesso.TotpActiveFor(IntToStr(Altro.Id)) then
    Modulo().SetValue('fattore', '1');
  { il ruolo l'ha scritto chi invia: vale solo se è uno di quelli che esistono }
  Modulo().OneOf('ruolo', RUOLI, 'Scegli un ruolo.');
  Ruolo := Modulo().Value('ruolo');
  Parola := Dati.Parola;
  PerdeIlComando := (Altro.Ruolo = 'amministratore') and Altro.Attivo and ((Ruolo <> 'amministratore') or not Attivo);
  if (Altro.Id = Chi().Id) and ((Ruolo <> Altro.Ruolo) or not Attivo) then
    Modulo().Reject('ruolo', 'Non puoi cambiare il tuo ruolo né disattivarti: lo fa un altro amministratore.')
  else if PerdeIlComando and (Utenti.AmministratoriAttivi() <= 1) then
    Modulo().Reject('ruolo', 'Deve restare almeno un amministratore attivo.');
  if (Parola <> '') and not ParolaAccettabile(Parola) then
    Modulo().Reject('parola', PAROLA_CORTA);
  if Modulo().Valid() and (Email <> Altro.Email) then
  begin
    if Utenti.ImpostaEmail(Altro.Id, Email) then
      Registra('utente.modificato', Altro.Nome, 'indirizzo di posta cambiato')
    else
      Modulo().Reject('email', 'Questo indirizzo è già di un altro utente.');
  end;
  if not Modulo().Valid() then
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
  { il proprio si toglie dal profilo, con un codice; il registro lo scrive TAccesso }
  if Dati.TogliFattore and (Altro.Id <> Chi().Id) then
    Accesso.TotpDisableFor(IntToStr(Altro.Id));
  Flash('avviso', 'Utente ' + Altro.Nome + ' aggiornato.');
  Redirect('/admin/utenti');
end;

procedure TAdminProfiloController.MostraProfilo;
var
  Tabella: TPspTable;
  Emessi: TList<TPspToken>;
  Indice, Riga: Int;
  Token: TPspToken;
begin
  Tabella := TPspTable(Bean('Tabella'));
  Tabella.Setup('/admin/profilo', PspMaxTokensPerUser);
  Tabella.AddColumn('nome', 'Nome', False);
  Tabella.AddColumn('ambiti', 'Può', False);
  Tabella.AddColumn('creato', 'Creato', False);
  Tabella.AddColumn('scade', 'Scade', False);
  Tabella.AddColumn('usato', 'Ultimo uso', False);
  Tabella.AddColumn('revoca', '', False);
  { il secondo fattore: se è attivo, e quanti codici di riserva restano }
  if Accesso.TotpActive() then
  begin
    TPspForm(Bean('Modulo')).SetValue('fattore', '1');
    TPspForm(Bean('Modulo')).SetValue('codici-rimasti', IntToStr(Accesso.TotpCodesLeft()));
  end;
  Emessi := Accesso.Tokens();
  Tabella.Total := Emessi.Count;
  for Indice := 0 to Emessi.Count - 1 do
  begin
    Token := Emessi[Indice];
    Riga := Tabella.AddRow();
    Tabella.SetCell(Riga, 'nome', Token.Name);
    Tabella.SetCell(Riga, 'ambiti', Token.Scope);
    Tabella.SetCell(Riga, 'creato', DataOraDaSecondi(Token.CreatedAt));
    if Token.ExpiresAt = 0 then
      Tabella.SetCell(Riga, 'scade', 'mai')
    else
      Tabella.SetCell(Riga, 'scade', DataOraDaSecondi(Token.ExpiresAt));
    if Token.LastUsedAt = 0 then
      Tabella.SetCell(Riga, 'usato', 'mai')
    else
      Tabella.SetCell(Riga, 'usato', DataOraDaSecondi(Token.LastUsedAt));
    { l'identificativo non è il segreto: sta anche nel registro }
    Tabella.SetCellHtml(Riga, 'revoca', '<button name="id" value="' + Html(Token.Id) + '">Revoca</button>');
  end;
  Mostra('Il tuo profilo', 'admin/profilo');
end;

procedure TAdminProfiloController.Vedi;
var
  Nuovo: string;
begin
  TPspForm(Bean('Modulo')).SetValue('email', Chi().Email);
  { il token appena creato: si legge una volta (dopo, il messaggio non c'è più) e non si conserva }
  Nuovo := FlashValue('token-nuovo');
  if Nuovo <> '' then
  begin
    TPspForm(Bean('Modulo')).SetValue('token-nuovo', Nuovo);
    Header('Cache-Control', 'no-store');
  end;
  { lo stesso per i codici di riserva appena nati }
  Nuovo := FlashValue('codici-riserva');
  if Nuovo <> '' then
  begin
    TPspForm(Bean('Modulo')).SetValue('codici-riserva', Nuovo);
    Header('Cache-Control', 'no-store');
  end;
  MostraProfilo();
end;

{ Un token nuovo: il testo intero si vede una volta sola, nella pagina dopo; nella base resta la
  sua impronta. «scrittura» solo a chi nell'area riservata può cambiare il catalogo (e la regola
  di context.xml lo riguarda a ogni richiesta: un ruolo tolto dopo vale subito). }
procedure TAdminProfiloController.Emetti(const Nome, Ambito: string; Giorni: Int);
var
  Modulo: TPspForm;
  Ambiti: string;
begin
  Modulo := TPspForm(Bean('Modulo'));
  Modulo.SetValue('email', Chi().Email);
  Modulo.SetValue('nome', Trim(Nome));
  Ambiti := 'lettura';
  if Ambito = 'scrittura' then
    Ambiti := 'lettura scrittura'
  else if Ambito <> 'lettura' then
    Modulo.Reject('nome', 'Scegli che cosa può fare il token.');
  if (Trim(Nome) = '') or (Length(Trim(Nome)) > 100) then
    Modulo.Reject('nome', 'Dai un nome al token: a che cosa serve (al più 100 caratteri).')
  else if (Giorni < 0) or (Giorni > 3660) then
    Modulo.Reject('nome', 'I giorni di vita vanno da 0 (senza scadenza) a 3660.')
  else if (Ambito = 'scrittura') and not RuoloPuo(Chi().Ruolo, 'prodotti') then
    Modulo.Reject('nome', 'Il tuo ruolo non cambia il catalogo: il token può solo leggere.')
  else if Accesso.Tokens().Count >= PspMaxTokensPerUser then
    Modulo.Reject('nome', 'Hai già ' + IntToStr(PspMaxTokensPerUser) + ' token: prima revocane uno.');
  if not Modulo.Valid() then
  begin
    MostraProfilo();
    Exit;
  end;
  { il registro lo scrive TAccesso (TokenIssued): nome e ambiti, mai il testo del token. Il testo
    si mostra dopo un rimando (ricaricare la pagina non ne crea un altro): fino alla richiesta
    dopo sta nella sessione di chi l'ha chiesto, poi non c'è più }
  Flash('token-nuovo', Accesso.IssueToken(Trim(Nome), Ambiti, Giorni));
  Redirect('/admin/profilo');
end;

procedure TAdminProfiloController.Revoca(const Id: string);
begin
  if Accesso.RevokeToken(Id) then
    Flash('avviso', 'Token revocato: da adesso non vale più.')
  else
    Flash('avviso', 'Quel token non c’è più.');
  Redirect('/admin/profilo');
end;

{ Chi è dentro ridà un codice (una sessione rubata non basta), poi: codici di riserva nuovi, o
  via il secondo fattore. Un amministratore che lo toglie dovrà riattivarlo al prossimo ingresso. }
procedure TAdminProfiloController.Fattore(const Azione, Codice: string);
var
  Modulo: TPspForm;
  Codici: TList<String>;
  Testo: string;
  Indice: Int;
begin
  Modulo := TPspForm(Bean('Modulo'));
  Modulo.SetValue('email', Chi().Email);
  if not Accesso.TotpActive() then
  begin
    Redirect('/admin/profilo');
    Exit;
  end;
  if not Accesso.TotpCheck(Codice) then
  begin
    if Accesso.RetryAfter() > 0 then
      Modulo.Reject('codice', 'Troppi tentativi: riprova fra qualche minuto.')
    else
      Modulo.Reject('codice', 'Codice non valido.');
    MostraProfilo();
    Exit;
  end;
  if Azione = 'togli' then
  begin
    Accesso.TotpDisable();
    if Chi().Ruolo = 'amministratore' then
      Flash('avviso', 'Secondo fattore tolto: al prossimo ingresso dovrai attivarlo di nuovo.')
    else
      Flash('avviso', 'Secondo fattore tolto: da adesso basta la parola d’ordine.');
  end
  else
  begin
    Codici := TList<String>.Create();
    Accesso.TotpNewCodes(Codici);
    Testo := '';
    for Indice := 0 to Codici.Count - 1 do
      Testo := Testo + Codici[Indice] + ' ';
    Flash('codici-riserva', Trim(Testo));
    Registra('accesso.codici-riserva', Chi().Nome, 'rifatti dal profilo');
  end;
  Redirect('/admin/profilo');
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
    if LeggiEmail(Modulo, Scritto) and not Utenti.ImpostaEmail(Chi().Id, Scritto) then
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
    MostraProfilo();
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
  Utenti.CambiaParola(Chi().Id, PspPasswordHash(Nuova));
  Registra('utente.parola', Chi().Nome, 'cambiata dal profilo');
  { la versione è cresciuta: le altre sessioni di questo utente e i suoi token sono fuori, questa resta }
  Utenti.PerId(Chi().Id, Chi());
  Accesso.KeepSession(Chi().Versione);
  Flash('avviso', 'Parola d’ordine cambiata.');
  Redirect('/admin/profilo');
end;

end.