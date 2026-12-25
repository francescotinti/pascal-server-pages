{ GET /admin/stato: come sta il programma, visto dall'area riservata; solo per l'amministratore.
  I controlli sono quelli di GET /ready sulla porta di --status-port (il server, le basi di dati,
  il deposito delle sessioni, quelli del sito: uploadfoldercheck), i numeri quelli di GET /metrics
  (pspmetrics): qui si leggono senza quella porta. È la pagina «health» e «metrics» di Spring Boot
  Admin sopra Actuator. I numeri ripartono da zero a ogni avvio e sono di questo programma. }
unit adminstatocontroller;

interface

uses
  basecontroller, admincontroller;

type
  TAdminStatoController = class(TAdminController)
  private
    procedure Misura(const Nome, Valore: string);
  protected
    procedure Get; override;
  end;

implementation

uses
  SysUtils, Generics.Collections, psptable, pspstatus, pspmetrics, psplog, opzionimodel;

procedure TAdminStatoController.Misura(const Nome, Valore: string);
var
  Tabella: TPspTable;
  Riga: Int;
begin
  Tabella := TPspTable(Bean('Tabella'));
  Riga := Tabella.AddRow();
  Tabella.SetCell(Riga, 'misura', Nome);
  Tabella.SetCell(Riga, 'valore', Valore);
end;

{ 3725 → «1 h 2 min 5 s» }
function Durata(Secondi: Int64): string;
begin
  Result := IntToStr(Secondi mod 60) + ' s';
  if Secondi >= 60 then
    Result := IntToStr((Secondi div 60) mod 60) + ' min ' + Result;
  if Secondi >= 3600 then
    Result := IntToStr((Secondi div 3600) mod 24) + ' h ' + Result;
  if Secondi >= 86400 then
    Result := IntToStr(Secondi div 86400) + ' g ' + Result;
end;

procedure TAdminStatoController.Get;
var
  Controlli: TOpzioni;
  Tabella: TPspTable;
  Stato: TPspStatusHandler;
  Esiti: TList<TPspHealthResult>;
  Indice, NonPassati: Int;
  Servite, Memoria: Int64;
begin
  { i controlli viaggiano nell'oggetto delle scelte: il codice è il nome del controllo, il nome
    l'esito, la nota ciò che non va; l'importo conta quelli non passati }
  Controlli := TOpzioni(Bean('Ruoli'));
  Tabella := TPspTable(Bean('Tabella'));
  Tabella.Setup('/admin/stato', 100);
  Tabella.AddColumn('misura', 'Misura', False);
  Tabella.AddColumn('valore', 'Valore', False, 'numero');
  Stato := PspStatus();
  NonPassati := 0;
  if Stato <> nil then
  begin
    Esiti := Stato.Results();
    for Indice := 0 to Esiti.Count - 1 do
      if Esiti[Indice].Problem = '' then
        Controlli.Aggiungi(Esiti[Indice].Name, 'ok', '', 0)
      else
      begin
        Controlli.Aggiungi(Esiti[Indice].Name, 'non passa', Esiti[Indice].Problem, 1);
        NonPassati := NonPassati + 1;
      end;
  end;
  if NonPassati = 0 then
    Controlli.Scelta := 'ok'
  else
    Controlli.Scelta := 'fail';
  Misura('Acceso da', Durata(PspUptimeSeconds()));
  Servite := PspRequestTotal();
  Misura('Richieste servite', IntToStr(Servite));
  Misura('— riuscite (2xx)', IntToStr(PspRequestCount(2)));
  Misura('— rimandi (3xx)', IntToStr(PspRequestCount(3)));
  Misura('— rifiutate (4xx)', IntToStr(PspRequestCount(4)));
  Misura('— errori (5xx)', IntToStr(PspRequestCount(5)));
  if Servite > 0 then
    Misura('Tempo medio di una richiesta', IntToStr(PspRequestMillis() div Servite) + ' ms');
  if Stato <> nil then
  begin
    if Stato.Site <> nil then
    begin
      Misura('Richieste in corso', IntToStr(Stato.Site.ActiveRequests()));
      Misura('Connessioni aperte', IntToStr(Stato.Site.OpenConnections()));
    end;
    if Stato.Sessions() <> nil then
      Misura('Sessioni in memoria', IntToStr(Stato.Sessions().Count()));
    if Stato.Databases() <> nil then
      for Indice := 0 to Stato.Databases().Count() - 1 do
        Misura('Connessioni in uso alla base ' + Stato.Databases().NameAt(Indice), IntToStr(Stato.Databases().InUse(Indice)));
    if Stato.Engine <> nil then
      Misura('Pagine compilate in memoria', IntToStr(Stato.Engine.CachedPages));
  end;
  Misura('Lettere partite', IntToStr(PspMailCount(True)));
  Misura('Lettere non partite', IntToStr(PspMailCount(False)));
  Misura('Tentativi oltre un limite', IntToStr(PspRateRefusalCount()));
  Misura('Righe dei registri scartate', IntToStr(PspLogDiscarded()));
  Memoria := PspResidentBytes();
  if Memoria >= 0 then
    Misura('Memoria del programma', IntToStr(Memoria div (1024 * 1024)) + ' MB');
  Tabella.Total := Tabella.RowCount;
  Header('Cache-Control', 'no-store');
  Mostra('Stato', 'admin/stato');
end;

end.
