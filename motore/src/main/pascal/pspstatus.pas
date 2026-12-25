{ Lo stato di salute del programma, su una porta a parte (--status-port), che ascolta solo su
  127.0.0.1 e non è quella del sito: il proxy non la inoltra, la interroga chi sorveglia il
  servizio (systemd, un bilanciatore, uno script).

      GET /live    200 finché il programma risponde
      GET /ready   200 se può servire le richieste, 503 se no; in JSON, controllo per controllo
      GET /metrics le misure, nel formato di testo di Prometheus (pspmetrics)

  I controlli di /ready: il server (non si sta fermando), ogni base di --db (una connessione e
  un'istruzione che legge), il deposito esterno delle sessioni, e quelli scritti dal sito
  (TPspHealthCheck, pspbean). Quando la porta risponde l'avvio è finito: migrazioni e codice
  d'avvio vengono prima dell'ascolto. È il «health» di Spring Boot Actuator, con «liveness» e
  «readiness». }
unit pspstatus;

interface

uses
  SysUtils, Generics.Collections, DateUtils, psphttp, psplock, pspdb, pspsession, pspbean, pspjson, pspmetrics, pspengine, pspjobs, psplog;

const
  { Per quanto vale l'esito dei controlli che toccano basi, depositi e sito: chi interroga spesso
    non pesa su di loro. L'arresto in corso si guarda sempre. }
  PspHealthCacheMs = 5000;

type
  { L'esito di un controllo: Problem vuoto se va bene. }
  TPspHealthResult = class
  public
    Name, Problem: string;
    constructor Create(const AName, AProblem: string);
  end;

  TPspStatusHandler = class(IPspHttpHandler)
  private
    FDatabases: TPspDbRegistry;
    FSessions: TPspSessionStore;
    FBeans: TPspBeanRegistry;
    FLock: TPspLock;
    FCached: TList<TPspHealthResult>;
    FCachedAtMs: Int64;
    { Esegue i controlli, senza guardare gli esiti tenuti da parte. }
    function Probed: TList<TPspHealthResult>;
  public
    { Per quanto valgono gli esiti (PspHealthCacheMs); 0 = si rifanno a ogni richiesta. }
    CacheMs: Int64;
    { Per le misure, se ci sono: le connessioni della porta del sito e il motore delle pagine. }
    Site: TPspHttpConnections;
    Engine: TPspEngine;
    { Le basi di --db e il deposito delle sessioni, per chi mostra i numeri. }
    function Databases: TPspDbRegistry;
    function Sessions: TPspSessionStore;
    { Sessions e Beans possono essere nil (nessun deposito, nessun controllo del sito). }
    constructor Create(Databases: TPspDbRegistry; Sessions: TPspSessionStore; Beans: TPspBeanRegistry);
    procedure Handle(Request: TPspHttpRequest; Response: TPspHttpResponse);
    { Gli esiti dei controlli, il server per primo: tenuti da parte per CacheMs. }
    function Results: TList<TPspHealthResult>;
    { La risposta di /ready; Ready è falso se un controllo non passa. }
    function ReadyJson(out Ready: Boolean): string;
    { La risposta di /metrics. }
    function MetricsText: string;
  end;

{ Lo stato del programma per chi lo mostra da dentro il sito (una pagina dell'area riservata):
  c'è anche senza --status-port; nil finché il server non è avviato. }
function PspStatus: TPspStatusHandler;
procedure PspSetStatus(Handler: TPspStatusHandler);

implementation

var
  GStatus: TPspStatusHandler;

function PspStatus: TPspStatusHandler;
begin
  Result := GStatus;
end;

procedure PspSetStatus(Handler: TPspStatusHandler);
begin
  GStatus := Handler;
end;

constructor TPspHealthResult.Create(const AName, AProblem: string);
begin
  inherited Create();
  Name := AName;
  Problem := AProblem;
end;

constructor TPspStatusHandler.Create(Databases: TPspDbRegistry; Sessions: TPspSessionStore; Beans: TPspBeanRegistry);
begin
  inherited Create();
  FDatabases := Databases;
  FSessions := Sessions;
  FBeans := Beans;
  FLock := TPspLock.Create();
  FCached := nil;
  FCachedAtMs := 0;
  CacheMs := PspHealthCacheMs;
  Site := nil;
  Engine := nil;
end;

function TPspStatusHandler.Probed: TList<TPspHealthResult>;
var
  Index: Int;
  Problem: string;
begin
  Result := TList<TPspHealthResult>.Create();
  if FDatabases <> nil then
    for Index := 0 to FDatabases.Count() - 1 do
      Result.Add(TPspHealthResult.Create('db:' + FDatabases.NameAt(Index), PspDbProbe(FDatabases, FDatabases.NameAt(Index))));
  if (FSessions <> nil) and (FSessions.Backend <> nil) then
  begin
    Problem := '';
    try
      FSessions.Backend.Probe();
    except
      on E: Exception do
      begin
        Problem := E.Message;
        if Problem = '' then
          Problem := 'errore';
      end;
    end;
    Result.Add(TPspHealthResult.Create('sessions', Problem));
  end;
  if FBeans <> nil then
    for Index := 0 to FBeans.HealthCheckCount() - 1 do
    begin
      Problem := '';
      try
        Problem := FBeans.HealthCheck(Index).Check();
      except
        on E: Exception do
        begin
          Problem := E.Message;
          if Problem = '' then
            Problem := 'errore';
        end;
      end;
      Result.Add(TPspHealthResult.Create(FBeans.HealthCheckId(Index), Problem));
    end;
  { la coda dei lavori: non passa se chi fa girare i lavori non riesce a leggerla (una riga
    fallita non toglie il programma dal servizio: quelle si contano nelle misure) }
  if (PspJobs() <> nil) and PspJobs().HasQueue() then
    Result.Add(TPspHealthResult.Create('jobs', PspJobs().QueueProblem()));
end;

function TPspStatusHandler.Results: TList<TPspHealthResult>;
var
  NowMs: Int64;
  Kept, Fresh: TList<TPspHealthResult>;
  Index: Int;
begin
  NowMs := InstantNow().ToUnixMillis();
  Kept := nil;
  FLock.Lock();
  if (FCached <> nil) and (CacheMs > 0) and (NowMs - FCachedAtMs < CacheMs) and (NowMs >= FCachedAtMs) then
    Kept := FCached;
  FLock.Unlock();
  if Kept = nil then
  begin
    { fuori dal lucchetto: una base lenta non ferma chi chiede /live; due richieste insieme
      possono rifare i controlli tutte e due, e vale l'esito dell'ultima }
    Fresh := Probed();
    FLock.Lock();
    FCached := Fresh;
    FCachedAtMs := NowMs;
    FLock.Unlock();
    Kept := Fresh;
  end;
  Result := TList<TPspHealthResult>.Create();
  if PspStopRequested() then
    Result.Add(TPspHealthResult.Create('server', 'arresto in corso'))
  else
    Result.Add(TPspHealthResult.Create('server', ''));
  for Index := 0 to Kept.Count - 1 do
    Result.Add(Kept[Index]);
end;

function TPspStatusHandler.ReadyJson(out Ready: Boolean): string;
var
  Found: TList<TPspHealthResult>;
  Answer, Item: TPspJsonObject;
  Items: TPspJsonArray;
  Index: Int;
begin
  Found := Results();
  Ready := True;
  Items := TPspJsonArray.Create();
  for Index := 0 to Found.Count - 1 do
  begin
    Item := TPspJsonObject.Create();
    Item.AddText('name', Found[Index].Name);
    if Found[Index].Problem = '' then
      Item.AddText('status', 'ok')
    else
    begin
      Ready := False;
      Item.AddText('status', 'fail');
      Item.AddText('problem', Found[Index].Problem);
    end;
    Items.AddObject(Item);
  end;
  Answer := TPspJsonObject.Create();
  if Ready then
    Answer.AddText('status', 'ok')
  else
    Answer.AddText('status', 'fail');
  Answer.AddArray('checks', Items);
  Result := Answer.Text();
end;

function TPspStatusHandler.Databases: TPspDbRegistry;
begin
  Result := FDatabases;
end;

function TPspStatusHandler.Sessions: TPspSessionStore;
begin
  Result := FSessions;
end;

function TPspStatusHandler.MetricsText: string;
var
  Into: TPspMetricsText;
  Index: Int;
begin
  Into := TPspMetricsText.Create();
  PspWriteCountedMetrics(Into);
  if Site <> nil then
  begin
    Into.Describe('psp_requests_in_flight', 'gauge', 'Requests being served right now.');
    Into.Value('psp_requests_in_flight', '', Site.ActiveRequests());
    Into.Describe('psp_connections_open', 'gauge', 'Connections open on the port of the site.');
    Into.Value('psp_connections_open', '', Site.OpenConnections());
  end;
  if FSessions <> nil then
  begin
    Into.Describe('psp_sessions', 'gauge', 'Sessions held in the memory of this program.');
    Into.Value('psp_sessions', '', FSessions.Count());
  end;
  if (FDatabases <> nil) and (FDatabases.Count() > 0) then
  begin
    Into.Describe('psp_db_connections_in_use', 'gauge', 'Database connections held by pages right now, by database.');
    for Index := 0 to FDatabases.Count() - 1 do
      Into.Value('psp_db_connections_in_use', 'db="' + PspMetricLabel(FDatabases.NameAt(Index)) + '"', FDatabases.InUse(Index));
    Into.Describe('psp_db_connections_idle', 'gauge', 'Connections to database servers kept for the next page.');
    Into.Value('psp_db_connections_idle', '', FDatabases.IdleCount());
  end;
  if Engine <> nil then
  begin
    Into.Describe('psp_pages_cached', 'gauge', 'Compiled pages kept in memory.');
    Into.Value('psp_pages_cached', '', Engine.CachedPages);
    Into.Describe('psp_page_compilations_total', 'counter', 'Pages compiled since the start.');
    Into.Value('psp_page_compilations_total', '', Engine.Compilations);
  end;
  PspWriteJobMetrics(Into, PspJobs());
  Into.Describe('psp_log_events_discarded_total', 'counter', 'Log events dropped by a full Async queue.');
  Into.Value('psp_log_events_discarded_total', '', PspLogDiscarded());
  Into.Describe('psp_stopping', 'gauge', '1 once the stop signal has arrived.');
  if PspStopRequested() then
    Into.Value('psp_stopping', '', 1)
  else
    Into.Value('psp_stopping', '', 0);
  Result := Into.Text();
end;

procedure TPspStatusHandler.Handle(Request: TPspHttpRequest; Response: TPspHttpResponse);
var
  Ready: Boolean;
  Body: string;
begin
  Response.AddHeader('Cache-Control', 'no-store');
  Response.AddHeader('X-Content-Type-Options', 'nosniff');
  if (Request.Path <> '/live') and (Request.Path <> '/ready') and (Request.Path <> '/metrics') then
  begin
    Response.SetText(404, 'text/plain; charset=utf-8', '404 Not Found');
    Exit;
  end;
  if (Request.Method <> 'GET') and (Request.Method <> 'HEAD') then
  begin
    Response.AddHeader('Allow', 'GET, HEAD');
    Response.SetText(405, 'text/plain; charset=utf-8', '405 Method Not Allowed');
    Exit;
  end;
  if Request.Path = '/live' then
  begin
    Response.SetText(200, 'application/json', '{"status":"ok"}');
    Exit;
  end;
  if Request.Path = '/metrics' then
  begin
    Response.SetText(200, 'text/plain; version=0.0.4; charset=utf-8', MetricsText());
    Exit;
  end;
  Body := ReadyJson(Ready);
  if Ready then
    Response.SetText(200, 'application/json', Body)
  else
    Response.SetText(503, 'application/json', Body);
end;

end.
