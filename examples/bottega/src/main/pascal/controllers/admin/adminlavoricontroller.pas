{ I lavori in sottofondo visti dall'area riservata. GET /admin/lavori: i lavori dichiarati nel file
  del sito, con l'orario, l'ultimo giro e il prossimo (Elenco); la coda (quante righe aspettano,
  quante sono in corso) e le righe fallite, cioè quelle che hanno finito i tentativi, col motivo.
  POST: una riga fallita si rimette in coda, coi tentativi da capo, oppure si toglie (Cambia).
  Solo per l'amministratore. I giri sono quelli di questo programma dall'avvio; la coda è nella
  base, quindi è la stessa per tutti i programmi che la usano. È la pagina dei «failed jobs» di
  chi ha una coda (Sidekiq, Quartz con la sua console). }
unit adminlavoricontroller;

interface

uses
  basecontroller, admincontroller;

type
  TAdminLavoriController = class(TAdminController)
  published
    procedure Elenco;
    procedure Cambia(const Azione, Riga: string);
  end;

implementation

uses
  SysUtils, Generics.Collections, pspbean, pspform, psptable, pspjobqueue, pspjobs, modelbase, opzionimodel;

const
  RIGHE_MOSTRATE = 50;

function Pulsante(const Token, Azione, Riga, Testo: string): string;
begin
  Result := '<form method="post" action="admin/lavori"><input type="hidden" name="token" value="' + Html(Token) + '">'
    + '<input type="hidden" name="azione" value="' + Azione + '"><input type="hidden" name="riga" value="' + Html(Riga) + '">'
    + '<button>' + Testo + '</button></form>';
end;

{ L'elenco dei lavori viaggia nell'oggetto delle scelte: il codice è l'id del lavoro, il nome il
  suo orario, la nota l'errore dell'ultimo giro (vuota se è riuscito); il resto sta nel modulo. }
procedure TAdminLavoriController.Elenco;
var
  Lavori: TOpzioni;
  Dati: TPspForm;
  Tabella: TPspTable;
  Stati: TList<TPspJobState>;
  Fallite: TList<TPspQueuedJob>;
  Voce: TPspJobEntry;
  Indice, Posto: Int;
  Problema, Numero: string;
begin
  Lavori := TOpzioni(Bean('Ruoli'));
  Dati := TPspForm(Bean('Modulo'));
  Tabella := TPspTable(Bean('Tabella'));
  Stati := nil;
  if PspJobs() <> nil then
    Stati := PspJobs().Snapshot()
  else
    Dati.SetValue('spenti', '1');
  for Indice := 0 to PspBeans().JobCount() - 1 do
  begin
    Voce := PspBeans().JobAt(Indice);
    Problema := '';
    Numero := IntToStr(Indice);
    if Stati <> nil then
    begin
      Problema := Stati[Indice].LastProblem;
      if Stati[Indice].LastStartMs > 0 then
        Dati.SetValue('ultimo-' + Numero, DataOraDaSecondi(Stati[Indice].LastStartMs div 1000));
      if Stati[Indice].Running then
        Dati.SetValue('durata-' + Numero, 'in corso')
      else if Stati[Indice].Runs > 0 then
        Dati.SetValue('durata-' + Numero, IntToStr(Stati[Indice].LastMillis) + ' ms');
      Dati.SetValue('giri-' + Numero, IntToStr(Stati[Indice].Runs));
      Dati.SetValue('falliti-' + Numero, IntToStr(Stati[Indice].Failures));
      if Stati[Indice].NextDueMs > 0 then
        Dati.SetValue('prossimo-' + Numero, DataOraDaSecondi(Stati[Indice].NextDueMs div 1000));
    end;
    Lavori.Aggiungi(Voce.Id, PspJobScheduleText(Voce), Problema, Ord(Problema <> ''));
  end;
  Tabella.Setup('/admin/lavori', RIGHE_MOSTRATE);
  Tabella.AddColumn('quando', 'Chiesto', False);
  Tabella.AddColumn('lavoro', 'Lavoro', False);
  Tabella.AddColumn('cosa', 'Che cosa', False);
  Tabella.AddColumn('tentativi', 'Tentativi', False, 'numero');
  Tabella.AddColumn('errore', 'Ultimo errore', False);
  Tabella.AddColumn('azioni', '', False);
  if PspBeans().JobQueueDb() <> '' then
  begin
    Dati.SetValue('coda', '1');
    Dati.SetValue('pronte', IntToStr(PspQueueCount(Db(), PspJobReady)));
    Dati.SetValue('in-corso', IntToStr(PspQueueCount(Db(), PspJobRunning)));
    Dati.SetValue('fallite', IntToStr(PspQueueCount(Db(), PspJobFailed)));
    Fallite := PspQueuedJobs(Db(), PspJobFailed, RIGHE_MOSTRATE);
    for Indice := 0 to Fallite.Count - 1 do
    begin
      Posto := Tabella.AddRow();
      Tabella.SetCell(Posto, 'quando', DataOraDaSecondi(Fallite[Indice].CreatedAt));
      Tabella.SetCell(Posto, 'lavoro', Fallite[Indice].Job);
      Tabella.SetCell(Posto, 'cosa', PspJobSummary(Fallite[Indice]));
      Tabella.SetCell(Posto, 'tentativi', IntToStr(Fallite[Indice].Attempts));
      Tabella.SetCell(Posto, 'errore', Fallite[Indice].LastError);
      Tabella.SetCellHtml(Posto, 'azioni', Pulsante(CsrfToken(), 'riprova', Fallite[Indice].Id, 'Riprova')
        + ' ' + Pulsante(CsrfToken(), 'togli', Fallite[Indice].Id, 'Togli'));
    end;
  end;
  Tabella.Total := Tabella.RowCount;
  Header('Cache-Control', 'no-store');
  Mostra('Lavori', 'admin/lavori');
end;

procedure TAdminLavoriController.Cambia(const Azione, Riga: string);
var
  Fatto: Boolean;
begin
  if PspBeans().JobQueueDb() = '' then
    Flash('avviso', 'Questo sito non ha una coda dei lavori.')
  else if Azione = 'riprova' then
  begin
    Fatto := PspRequeueJob(Db(), Trim(Riga));
    if Fatto then
    begin
      Registra('lavoro.rimesso', Trim(Riga), '');
      Flash('avviso', 'Rimesso in coda: parte al prossimo giro, coi tentativi da capo.');
    end
    else
      Flash('avviso', 'Quella riga non è più fra le fallite.');
  end
  else if Azione = 'togli' then
  begin
    Fatto := PspDiscardJob(Db(), Trim(Riga));
    if Fatto then
    begin
      Registra('lavoro.tolto', Trim(Riga), '');
      Flash('avviso', 'Riga tolta dalla coda.');
    end
    else
      Flash('avviso', 'Quella riga non è più fra le fallite.');
  end
  else
    Flash('avviso', 'Azione sconosciuta.');
  Redirect('/admin/lavori');
end;

end.
