{ I lavori in sottofondo e a orario: classi del sito che derivano da TPspJob (pspbean), dichiarate
  nel file del sito con <job id="…" class="…" every="10m"/> oppure at="03:30". Girano dentro il
  programma, in fibre loro (pspdmain), al più --job-workers insieme; lo stesso lavoro non gira mai
  due volte insieme. A ogni giro l'oggetto è nuovo, con la sua sessione sulla base di dati e i suoi
  DAO: come in una richiesta, senza la richiesta. Un giro fallito va nei registri (psp.jobs) e il
  lavoro riparte al giro dopo. È lo @Scheduled di Spring.

  Gli orari sono in memoria: un giro che cade mentre il programma è spento è perso, e con più
  programmi ognuno fa i suoi giri. }
unit pspjobs;

interface

uses
  SysUtils, Generics.Collections, DateUtils, logkit.logger, psphttp, psplock, psplog, pspscript, pspdb, pspsession,
  pspmail, pspbean, pspjobqueue, pspmetrics, pspengine;

const
  PspLogJobs = 'psp.jobs';
  PspMaxJobWorkers = 16;
  { Un lavoro a intervalli fa il primo giro al più tardi tanto dopo l'avvio: se contasse un
    intervallo intero, uno da «ogni giorno» in un programma che riparte ogni giorno non girerebbe mai. }
  PspJobFirstDelayMs = 60000;
  { Ogni quanto si guarda la coda quando è vuota (chi accoda in questo programma la fa guardare
    subito), e ogni quanto si rimettono in coda le righe abbandonate da un programma morto. }
  PspJobPollMs = 1000;
  PspJobReleaseEveryMs = 60000;
  { Ogni quanto si ricontano le righe della coda, per le misure. }
  PspJobCountEveryMs = 5000;

type
  { Ciò che un lavoro vede al posto della pagina: la base di dati, i valori di Application, la
    posta. Tutto ciò che è di una richiesta (sessione, modulo, risposta) è un errore che lo dice. }
  TPspJobContext = class(TPspBeanContext)
  private
    FEngine: TPspEngine;
    FRegistry: TPspBeanRegistry;
    FDb: TPspDbSession;
    FMailsSent: Int;
    FDraft: TPspMailDraft;
  public
    constructor Create(Engine: TPspEngine; Registry: TPspBeanRegistry);
    { Un lavoro può chiederne un altro. }
    procedure Enqueue(const Job, Payload: string; DelaySeconds: Int); override;
    procedure SendMailLater(const Recipient, Subject, Body: string); override;
    { A fine giro: chiude la sessione dei dati (una transazione rimasta aperta è annullata). }
    procedure Finish;
    function Stopping: Boolean; override;
    function GetSession(const Name: string): TPspValue; override;
    procedure SetSession(const Name: string; const Value: TPspValue); override;
    function GetApplication(const Name: string): TPspValue; override;
    procedure SetApplication(const Name: string; const Value: TPspValue); override;
    function QueryString(const Name: string): string; override;
    function Form(const Name: string): string; override;
    function Cookie(const Name: string): string; override;
    function ServerVariable(const Name: string): string; override;
    function Db: TPspDbSession; override;
    function Bean(const Name: string): TPspBean; override;
    procedure SetView(const Page: string); override;
    procedure Redirect(const Url: string; Permanent: Boolean); override;
    procedure SetStatus(Code: Int; const Text: string); override;
    procedure SetContentType(const Value: string); override;
    procedure Emit(const Text: string); override;
    function CsrfToken: string; override;
    function CheckCsrf(const Value: string): Boolean; override;
    function OnceToken: string; override;
    function CheckOnce(const Value: string): Boolean; override;
    function RequestBody: string; override;
    function FlashGet(const Name: string): string; override;
    procedure FlashSet(const Name, Value: string); override;
    function HasView: Boolean; override;
    function DevMode: Boolean; override;
    function SendMail(const Recipient, Subject, Body: string): Boolean; override;
    procedure MailPrepare(const Who, What, First, Second, Third: string); override;
    function MailEnabled: Boolean; override;
    function PublicUrl: string; override;
    function FileCount: Int; override;
    function FileField(Index: Int): string; override;
    function FileName(Index: Int): string; override;
    function FileType(Index: Int): string; override;
    function FileSize(Index: Int): Int; override;
    function SaveFile(Index: Int; const Name: string): Boolean; override;
    function FileKind(Index: Int): string; override;
    function FileImageWidth(Index: Int): Int; override;
    function FileImageHeight(Index: Int): Int; override;
    function SaveImage(Index: Int; const Name: string; MaxWidth, MaxHeight: Int; Crop: Boolean): Boolean; override;
    function UploadKind(const Name: string): string; override;
    function UploadImageWidth(const Name: string): Int; override;
    function UploadImageHeight(const Name: string): Int; override;
    function ResizeUpload(const Source, Name: string; MaxWidth, MaxHeight: Int; Crop: Boolean): Boolean; override;
    function UploadExists(const Name: string): Boolean; override;
    function DeleteUpload(const Name: string): Boolean; override;
    procedure SendFile(const Name: string); override;
    procedure RenewSession; override;
    function RateLimit(const Key: string; Max, Seconds: Int): Boolean; override;
    function RateRetryAfter(const Key: string): Int; override;
    function RateOver(const Key: string; Max: Int): Boolean; override;
    procedure RateClear(const Key: string); override;
    procedure SetHeader(const Name, Value: string); override;
    function IsEnded: Boolean; override;
    procedure EndNow; override;
    procedure PassGate; override;
    procedure SetHandlerName(const Name: string); override;
    function QueryStringAnyCase(const Name: string): string; override;
    function FormAnyCase(const Name: string): string; override;
  end;

  { Un lavoro dichiarato, con ciò che gli è successo finora. }
  TPspJobState = class
  public
    Entry: TPspJobEntry;
    Index: Int;
    { quando tocca di nuovo a lui (millisecondi dall'epoca) }
    NextDueMs: Int64;
    Running: Boolean;
    Runs, Failures: Int64;
    LastStartMs, LastMillis: Int64;
    LastProblem: string;
  end;

  TPspJobRunner = class
  private
    FEngine: TPspEngine;
    FRegistry: TPspBeanRegistry;
    FLock: TPspLock;
    FStates: TList<TPspJobState>;
    FBusy: Int;
    FNextQueuePollMs, FNextReleaseMs, FNextCountMs: Int64;
    FQueueReady, FQueueFailed: Int64;
    FQueueProblem: string;
    function Find(const Id: string): TPspJobState;
    function RunState(State: TPspJobState; const Payload: string; Attempt: Int): string;
    procedure QueueTrouble(const Problem: string);
    function ScheduleAllows(State: TPspJobState; NowMs: Int64): Boolean;
    function SendQueuedMail(const Letter: string; out Hopeless: Boolean): string;
  public
    { Registry: il registro del sito, dopo ResolveBeans. }
    constructor Create(Engine: TPspEngine; Registry: TPspBeanRegistry);
    { Fissa il primo giro di ogni lavoro, contando da NowMs (PspJobFirstDue). }
    procedure Start(NowMs: Int64; OffsetSeconds: Int);
    function Count: Int;
    { Fa girare, in questa fibra, un lavoro a cui tocca e che non sta già girando; falso se non ce
      n'è nessuno. NowMs e OffsetSeconds: l'ora, e i secondi fra l'ora della macchina e UTC. }
    function RunDue(NowMs: Int64; OffsetSeconds: Int): Boolean;
    { Prende dalla coda (psp_jobs, nella base di <job-queue>) un lavoro pronto e lo fa girare, in
      questa fibra; falso se non c'è nulla da fare o se la coda è stata guardata da poco. Finito:
      riuscito, la riga sparisce; fallito, torna in coda più tardi (PspJobBackoffSeconds) finché
      ha tentativi, poi resta come fallito. }
    function RunQueued(NowMs: Int64): Boolean;
    { Quanti lavori stanno girando adesso. }
    function Busy: Int;
    { Di un lavoro, per id: i giri finiti, quelli falliti, il motivo dell'ultimo fallito ('' se
      l'ultimo è riuscito), quando tocca di nuovo. -1 e '' se l'id non c'è. }
    function Runs(const Id: string): Int64;
    function Failures(const Id: string): Int64;
    function LastProblem(const Id: string): string;
    function NextDue(const Id: string): Int64;
    { Una copia di ciò che si sa di ogni lavoro dichiarato, per chi lo mostra. }
    function Snapshot: TList<TPspJobState>;
    { Vero se il sito ha una coda (<job-queue>). }
    function HasQueue: Boolean;
    { '' se l'ultima volta la coda si è lasciata leggere, altrimenti che cosa non andava. }
    function QueueProblem: string;
    { Le righe pronte e quelle fallite all'ultimo conto (ogni PspJobCountEveryMs); -1 se non si sa. }
    function QueueReady: Int64;
    function QueueFailed: Int64;
  end;

{ Chi fa girare i lavori in questo programma; nil se non ce ne sono o sono spenti (--job-workers=0). }
function PspJobs: TPspJobRunner;
procedure PspSetJobs(Runner: TPspJobRunner);
{ Le misure dei lavori nel formato di Prometheus; nulla se Runner è nil. }
procedure PspWriteJobMetrics(Into: TPspMetricsText; Runner: TPspJobRunner);
{ L'orario di un lavoro in parole: «ogni 10 min», «alle 03:40», «in coda». }
function PspJobScheduleText(Entry: TPspJobEntry): string;
{ La coda vista da un sito (una pagina dell'area riservata), sulla sessione dei dati della
  richiesta: le righe in uno stato (PspJobReady, PspJobRunning, PspJobFailed), quante sono, una
  fallita rimessa in coda o tolta. Errore se il sito non ha <job-queue>. }
function PspQueuedJobs(Session: TPspDbSession; State, Limit: Int): TList<TPspQueuedJob>;
function PspQueueCount(Session: TPspDbSession; State: Int): Int;
function PspRequeueJob(Session: TPspDbSession; const Id: string): Boolean;
function PspDiscardJob(Session: TPspDbSession; const Id: string): Boolean;

{ Quando tocca a un lavoro dopo FromMs: fra un intervallo, oppure alla prossima volta che l'ora
  della macchina (UTC più OffsetSeconds) è quella scritta. }
function PspJobNextDue(Entry: TPspJobEntry; FromMs: Int64; OffsetSeconds: Int): Int64;
{ Il primo giro in un programma partito a StartMs: per un lavoro a intervalli dopo un intervallo,
  ma non oltre PspJobFirstDelayMs; per uno a orario, alla sua ora. Gli orari stanno in memoria: a
  ogni avvio si ricomincia da qui. }
function PspJobFirstDue(Entry: TPspJobEntry; StartMs: Int64; OffsetSeconds: Int): Int64;
function PspJobClockMs: Int64;
function PspJobOffsetSeconds: Int;
{ All'avvio, per un sito con <job-queue>: '' se le tabelle della coda ci sono, altrimenti che cosa manca. }
function PspJobQueueProblem(Engine: TPspEngine; Registry: TPspBeanRegistry): string;

implementation

const
  DayMs = 86400000;

function PspJobClockMs: Int64;
begin
  Result := InstantNow().ToUnixMillis();
end;

function PspJobQueueProblem(Engine: TPspEngine; Registry: TPspBeanRegistry): string;
var
  Session: TPspDbSession;
begin
  Result := '';
  if Registry.JobQueueDb() = '' then
    Exit;
  Session := TPspDbSession.Create(Engine.Databases);
  Result := PspJobTablesProblem(Session, Registry.JobQueueDb());
  try
    Session.Finish();
  except
    on E: Exception do
      if Result = '' then
        Result := PspDbText(E.Message);
  end;
end;

function PspJobOffsetSeconds: Int;
begin
  Result := Int(SystemOffset().TotalSeconds);
end;

function PspJobNextDue(Entry: TPspJobEntry; FromMs: Int64; OffsetSeconds: Int): Int64;
var
  OfDay, Wait: Int64;
begin
  if Entry.EverySeconds > 0 then
    Exit(FromMs + Int64(Entry.EverySeconds) * 1000);
  OfDay := (FromMs + Int64(OffsetSeconds) * 1000) mod DayMs;
  if OfDay < 0 then
    OfDay := OfDay + DayMs;
  Wait := Int64(Entry.AtMinute) * 60000 - OfDay;
  if Wait <= 0 then
    Wait := Wait + DayMs;
  Result := FromMs + Wait;
end;

function PspJobFirstDue(Entry: TPspJobEntry; StartMs: Int64; OffsetSeconds: Int): Int64;
begin
  if (Entry.EverySeconds > 0) and (Int64(Entry.EverySeconds) * 1000 > PspJobFirstDelayMs) then
    Exit(StartMs + PspJobFirstDelayMs);
  Result := PspJobNextDue(Entry, StartMs, OffsetSeconds);
end;

{ ---------- ciò che un lavoro vede ---------- }

function Outside(const What: string): Exception;
begin
  Result := Exception.Create(What + ': un lavoro in sottofondo gira fuori dalle richieste, non ha sessione, modulo né risposta');
end;

constructor TPspJobContext.Create(Engine: TPspEngine; Registry: TPspBeanRegistry);
begin
  inherited Create();
  FEngine := Engine;
  FRegistry := Registry;
  FDb := nil;
  FMailsSent := 0;
end;

procedure TPspJobContext.Finish;
begin
  if FDb <> nil then
  begin
    FDb.Finish();
    FDb := nil;
  end;
end;

procedure TPspJobContext.Enqueue(const Job, Payload: string; DelaySeconds: Int);
begin
  PspEnqueueFor(FRegistry, Db(), Job, Payload, DelaySeconds, PspJobNowSeconds());
end;

function TPspJobContext.Stopping: Boolean;
begin
  Result := PspStopRequested();
end;

function TPspJobContext.Db: TPspDbSession;
begin
  if FDb = nil then
    FDb := TPspDbSession.Create(FEngine.Databases);
  Result := FDb;
end;

function TPspJobContext.GetApplication(const Name: string): TPspValue;
begin
  Result := PspDecodeStored(FEngine.Application.Get(Name));
  if Result.Kind = vkSnapshot then
    raise Exception.Create('«' + Name + '» tiene un oggetto di una classe delle pagine: lo legge solo una pagina');
  Result := PspLoose(Result);
end;

procedure TPspJobContext.SetApplication(const Name: string; const Value: TPspValue);
begin
  FEngine.Application.Put(Name, PspEncodeStored(Value));
end;

function TPspJobContext.DevMode: Boolean;
begin
  Result := FEngine.DevMode;
end;

function TPspJobContext.MailEnabled: Boolean;
begin
  Result := FEngine.Mailer.Configured();
end;

function TPspJobContext.PublicUrl: string;
begin
  Result := FEngine.PublicUrl;
end;

{ Come da una pagina: gli stessi controlli e lo stesso tetto di messaggi, qui per giro. }
function TPspJobContext.SendMail(const Recipient, Subject, Body: string): Boolean;
var
  Problem: string;
  Draft: TPspMailDraft;
begin
  PspCheckMail(FEngine, 'SendMail', Recipient, Subject, Body);
  if FMailsSent >= PspMailMaxPerPage then
    raise Exception.Create('SendMail: al più ' + IntToStr(PspMailMaxPerPage) + ' messaggi per giro di un lavoro');
  FMailsSent := FMailsSent + 1;
  Problem := '';
  Draft := FDraft;
  { ciò che è stato preparato vale per un messaggio solo, riuscito o no }
  FDraft := nil;
  Result := FEngine.Mailer.SendWith(Recipient, Subject, Body, Draft, Problem);
  if Problem <> '' then
    GetLogger(PspLogMail).Warn(Problem);
end;

function TPspJobContext.GetSession(const Name: string): TPspValue;
begin
  raise Outside('GetSession');
end;

procedure TPspJobContext.SetSession(const Name: string; const Value: TPspValue);
begin
  raise Outside('SetSession');
end;

function TPspJobContext.QueryString(const Name: string): string;
begin
  raise Outside('QueryString');
end;

function TPspJobContext.Form(const Name: string): string;
begin
  raise Outside('Form');
end;

function TPspJobContext.Cookie(const Name: string): string;
begin
  raise Outside('Cookie');
end;

function TPspJobContext.ServerVariable(const Name: string): string;
begin
  raise Outside('ServerVariable');
end;

function TPspJobContext.Bean(const Name: string): TPspBean;
begin
  raise Outside('Bean');
end;

procedure TPspJobContext.SetView(const Page: string);
begin
  raise Outside('SetView');
end;

procedure TPspJobContext.Redirect(const Url: string; Permanent: Boolean);
begin
  raise Outside('Redirect');
end;

procedure TPspJobContext.SetStatus(Code: Int; const Text: string);
begin
  raise Outside('SetStatus');
end;

procedure TPspJobContext.SetContentType(const Value: string);
begin
  raise Outside('SetContentType');
end;

procedure TPspJobContext.Emit(const Text: string);
begin
  raise Outside('Emit');
end;

function TPspJobContext.CsrfToken: string;
begin
  raise Outside('CsrfToken');
end;

function TPspJobContext.CheckCsrf(const Value: string): Boolean;
begin
  raise Outside('CheckCsrf');
end;

function TPspJobContext.OnceToken: string;
begin
  raise Outside('OnceToken');
end;

function TPspJobContext.CheckOnce(const Value: string): Boolean;
begin
  raise Outside('CheckOnce');
end;

function TPspJobContext.RequestBody: string;
begin
  raise Outside('RequestBody');
end;

function TPspJobContext.FlashGet(const Name: string): string;
begin
  raise Outside('FlashGet');
end;

procedure TPspJobContext.FlashSet(const Name, Value: string);
begin
  raise Outside('FlashSet');
end;

function TPspJobContext.HasView: Boolean;
begin
  raise Outside('HasView');
end;

{ Come da una pagina, tranne i file caricati, che da qui non si raggiungono. }
procedure TPspJobContext.MailPrepare(const Who, What, First, Second, Third: string);
var
  Refusal: string;
begin
  if What = 'mailattachupload' then
    raise Outside('MailAttachUpload');
  if not FEngine.Mailer.Configured() then
    raise Exception.Create(Who + ': posta non configurata (opzioni --mail e --mail-from del server)');
  if FDraft = nil then
    FDraft := TPspMailDraft.Create();
  Refusal := '';
  try
    case What of
      'mailhtml': FDraft.SetHtml(First);
      'mailreplyto': FDraft.SetReplyTo(First);
      'mailcc': FDraft.AddCc(First);
      'mailbcc': FDraft.AddBcc(First);
      'mailattach': FDraft.Attach(First, Second, Third);
    end;
  except
    on E: Exception do
      Refusal := E.Message;
  end;
  if Refusal <> '' then
    raise Exception.Create(Who + ': ' + Refusal);
end;

procedure TPspJobContext.SendMailLater(const Recipient, Subject, Body: string);
var
  Draft: TPspMailDraft;
begin
  PspCheckMail(FEngine, 'SendMailLater', Recipient, Subject, Body);
  if FMailsSent >= PspMailMaxPerPage then
    raise Exception.Create('SendMailLater: al più ' + IntToStr(PspMailMaxPerPage) + ' messaggi per giro di un lavoro');
  Draft := FDraft;
  FDraft := nil;
  PspMailEnqueue(Db(), FRegistry.JobQueueDb(), 'SendMailLater', Recipient, Subject, Body, Draft, PspJobNowSeconds());
  FMailsSent := FMailsSent + 1;
end;

function TPspJobContext.FileCount: Int;
begin
  raise Outside('FileCount');
end;

function TPspJobContext.FileField(Index: Int): string;
begin
  raise Outside('FileField');
end;

function TPspJobContext.FileName(Index: Int): string;
begin
  raise Outside('FileName');
end;

function TPspJobContext.FileType(Index: Int): string;
begin
  raise Outside('FileType');
end;

function TPspJobContext.FileSize(Index: Int): Int;
begin
  raise Outside('FileSize');
end;

function TPspJobContext.SaveFile(Index: Int; const Name: string): Boolean;
begin
  raise Outside('SaveFile');
end;

function TPspJobContext.FileKind(Index: Int): string;
begin
  raise Outside('FileKind');
end;

function TPspJobContext.FileImageWidth(Index: Int): Int;
begin
  raise Outside('FileImageWidth');
end;

function TPspJobContext.FileImageHeight(Index: Int): Int;
begin
  raise Outside('FileImageHeight');
end;

function TPspJobContext.SaveImage(Index: Int; const Name: string; MaxWidth, MaxHeight: Int; Crop: Boolean): Boolean;
begin
  raise Outside('SaveImage');
end;

function TPspJobContext.UploadKind(const Name: string): string;
begin
  raise Outside('UploadKind');
end;

function TPspJobContext.UploadImageWidth(const Name: string): Int;
begin
  raise Outside('UploadImageWidth');
end;

function TPspJobContext.UploadImageHeight(const Name: string): Int;
begin
  raise Outside('UploadImageHeight');
end;

function TPspJobContext.ResizeUpload(const Source, Name: string; MaxWidth, MaxHeight: Int; Crop: Boolean): Boolean;
begin
  raise Outside('ResizeUpload');
end;

function TPspJobContext.UploadExists(const Name: string): Boolean;
begin
  raise Outside('UploadExists');
end;

function TPspJobContext.DeleteUpload(const Name: string): Boolean;
begin
  raise Outside('DeleteUpload');
end;

procedure TPspJobContext.SendFile(const Name: string);
begin
  raise Outside('SendFile');
end;

procedure TPspJobContext.RenewSession;
begin
  raise Outside('RenewSession');
end;

function TPspJobContext.RateLimit(const Key: string; Max, Seconds: Int): Boolean;
begin
  raise Outside('RateLimit');
end;

function TPspJobContext.RateRetryAfter(const Key: string): Int;
begin
  raise Outside('RateRetryAfter');
end;

function TPspJobContext.RateOver(const Key: string; Max: Int): Boolean;
begin
  raise Outside('RateOver');
end;

procedure TPspJobContext.RateClear(const Key: string);
begin
  raise Outside('RateClear');
end;

procedure TPspJobContext.SetHeader(const Name, Value: string);
begin
  raise Outside('SetHeader');
end;

function TPspJobContext.IsEnded: Boolean;
begin
  raise Outside('IsEnded');
end;

procedure TPspJobContext.EndNow;
begin
  raise Outside('EndNow');
end;

procedure TPspJobContext.PassGate;
begin
  raise Outside('PassGate');
end;

procedure TPspJobContext.SetHandlerName(const Name: string);
begin
  raise Outside('SetHandlerName');
end;

function TPspJobContext.QueryStringAnyCase(const Name: string): string;
begin
  raise Outside('QueryStringAnyCase');
end;

function TPspJobContext.FormAnyCase(const Name: string): string;
begin
  raise Outside('FormAnyCase');
end;

{ ---------- chi li fa girare ---------- }

constructor TPspJobRunner.Create(Engine: TPspEngine; Registry: TPspBeanRegistry);
var
  Index: Int;
  State: TPspJobState;
begin
  inherited Create();
  FEngine := Engine;
  FRegistry := Registry;
  FLock := TPspLock.Create();
  FStates := TList<TPspJobState>.Create();
  FBusy := 0;
  FNextQueuePollMs := 0;
  FNextReleaseMs := 0;
  FNextCountMs := 0;
  FQueueReady := -1;
  FQueueFailed := -1;
  FQueueProblem := '';
  for Index := 0 to Registry.JobCount() - 1 do
  begin
    State := TPspJobState.Create();
    State.Entry := Registry.JobAt(Index);
    State.Index := Index;
    State.NextDueMs := 0;
    State.Running := False;
    State.Runs := 0;
    State.Failures := 0;
    State.LastStartMs := 0;
    State.LastMillis := 0;
    State.LastProblem := '';
    FStates.Add(State);
  end;
end;

procedure TPspJobRunner.Start(NowMs: Int64; OffsetSeconds: Int);
var
  Index: Int;
begin
  FLock.Lock();
  try
    for Index := 0 to FStates.Count - 1 do
      if FStates[Index].Entry.Queued then
        { un lavoro in coda non ha orario }
        FStates[Index].NextDueMs := 0
      else
        FStates[Index].NextDueMs := PspJobFirstDue(FStates[Index].Entry, NowMs, OffsetSeconds);
  finally
    FLock.Unlock();
  end;
end;

function TPspJobRunner.Count: Int;
begin
  Result := FStates.Count;
end;

function TPspJobRunner.Busy: Int;
begin
  FLock.Lock();
  try
    Result := FBusy;
  finally
    FLock.Unlock();
  end;
end;

function TPspJobRunner.RunDue(NowMs: Int64; OffsetSeconds: Int): Boolean;
var
  Index: Int;
  Chosen: TPspJobState;
begin
  Chosen := nil;
  FLock.Lock();
  try
    { fra quelli a cui tocca, quello che aspetta da più tempo }
    for Index := 0 to FStates.Count - 1 do
      if not FStates[Index].Running and (FStates[Index].NextDueMs > 0) and (FStates[Index].NextDueMs <= NowMs)
        and ((Chosen = nil) or (FStates[Index].NextDueMs < Chosen.NextDueMs)) then
        Chosen := FStates[Index];
    if Chosen <> nil then
    begin
      Chosen.Running := True;
      Chosen.LastStartMs := NowMs;
      { il prossimo giro si conta dall'inizio di questo: se dura più del suo intervallo, riparte
        appena finito, una volta sola }
      Chosen.NextDueMs := PspJobNextDue(Chosen.Entry, NowMs, OffsetSeconds);
    end;
  finally
    FLock.Unlock();
  end;
  Result := Chosen <> nil;
  if Result then
    if Self.ScheduleAllows(Chosen, NowMs) then
      RunState(Chosen, '', 1);
end;

{ Con una coda (<job-queue>) l'ultimo giro di ogni lavoro a orario sta nella base, tabella
  psp_job_runs: fra più programmi sulla stessa base il giro lo fa uno solo, e un programma
  riavviato sa quando è stato l'ultimo. Senza coda ogni programma fa i suoi giri. Se la base non
  risponde il giro si salta e si riprova fra un minuto. }
function TPspJobRunner.ScheduleAllows(State: TPspJobState; NowMs: Int64): Boolean;
var
  Session: TPspDbSession;
  Base, Trouble: string;
  Gap: Int;
  LastRun, Resume: Int64;
begin
  Base := FRegistry.JobQueueDb();
  if Base = '' then
    Exit(True);
  if State.Entry.EverySeconds > 0 then
    Gap := State.Entry.EverySeconds
  else
    Gap := PspJobDailyGapSeconds;
  Result := False;
  Trouble := '';
  LastRun := 0;
  Session := TPspDbSession.Create(FEngine.Databases);
  try
    Result := PspScheduleClaim(Session, Base, State.Entry.Id, NowMs div 1000, Gap, LastRun);
  except
    on E: Exception do
      Trouble := PspDbText(E.Message);
  end;
  try
    Session.Finish();
  except
    on E: Exception do
      if Trouble = '' then
        Trouble := PspDbText(E.Message);
  end;
  if Trouble <> '' then
  begin
    Result := False;
    QueueTrouble(Trouble);
  end;
  if Result then
    Exit;
  FLock.Lock();
  try
    State.Running := False;
    if Trouble <> '' then
      State.NextDueMs := NowMs + 60000
    else if State.Entry.EverySeconds > 0 then
    begin
      { si riprende da dove è arrivato chi ha fatto l'ultimo giro }
      Resume := (LastRun + Gap) * 1000;
      if (Resume > NowMs) and (Resume < State.NextDueMs) then
        State.NextDueMs := Resume;
    end;
  finally
    FLock.Unlock();
  end;
  if Trouble = '' then
    GetLogger(PspLogJobs).Debug('lavoro ' + State.Entry.Id + ': il giro c''è già stato (un altro programma, o questo prima del riavvio)');
end;

{ Una lettera di SendMailLater presa dalla coda. Dà il motivo se non è partita; Hopeless se
  riprovare non serve. }
function TPspJobRunner.SendQueuedMail(const Letter: string; out Hopeless: Boolean): string;
var
  Recipient, Subject, Body, Problem: string;
  Draft: TPspMailDraft;
begin
  Result := '';
  Hopeless := False;
  if not PspMailUnpack(Letter, Recipient, Subject, Body, Draft) then
  begin
    Hopeless := True;
    Exit('la riga non contiene una lettera che si legge');
  end;
  if not FEngine.Mailer.Configured() then
    Exit('posta non configurata in questo programma (opzioni --mail e --mail-from)');
  FLock.Lock();
  try
    FBusy := FBusy + 1;
  finally
    FLock.Unlock();
  end;
  Problem := '';
  try
    if not FEngine.Mailer.SendWith(Recipient, Subject, Body, Draft, Problem) and (Problem = '') then
      Problem := 'la lettera non è partita';
  except
    on E: Exception do
      Problem := E.Message;
  end;
  FLock.Lock();
  try
    FBusy := FBusy - 1;
  finally
    FLock.Unlock();
  end;
  if Problem <> '' then
    GetLogger(PspLogMail).Warn(Problem);
  Result := Problem;
end;

{ Un guaio della coda (la base non risponde, la tabella manca) si scrive una volta, non a ogni
  sguardo: di nuovo solo quando cambia. }
procedure TPspJobRunner.QueueTrouble(const Problem: string);
var
  Tell: Boolean;
begin
  FLock.Lock();
  try
    Tell := (Problem <> '') and (Problem <> FQueueProblem);
    FQueueProblem := Problem;
  finally
    FLock.Unlock();
  end;
  if Tell then
    GetLogger(PspLogJobs).Error('lavori, tabelle psp_jobs e psp_job_runs nella base ' + FRegistry.JobQueueDb() + ': ' + Problem);
end;

function TPspJobRunner.RunQueued(NowMs: Int64): Boolean;
var
  Session: TPspDbSession;
  Base, Id, Job, Payload, Problem, Trouble: string;
  Attempt, Index, Limit: Int;
  Look, Release, Recount, Claimed, Hopeless: Boolean;
  NowSeconds, Ready, Failed: Int64;
  Log: TLogger;
begin
  Result := False;
  Base := FRegistry.JobQueueDb();
  if Base = '' then
    Exit;
  FLock.Lock();
  try
    Look := PspJobQueueHint or (NowMs >= FNextQueuePollMs);
    Release := False;
    Recount := False;
    if Look then
    begin
      PspJobQueueHint := False;
      FNextQueuePollMs := NowMs + PspJobPollMs;
      Release := NowMs >= FNextReleaseMs;
      if Release then
        FNextReleaseMs := NowMs + PspJobReleaseEveryMs;
      Recount := NowMs >= FNextCountMs;
      if Recount then
        FNextCountMs := NowMs + PspJobCountEveryMs;
    end;
  finally
    FLock.Unlock();
  end;
  if not Look then
    Exit;
  NowSeconds := NowMs div 1000;
  Claimed := False;
  Trouble := '';
  Session := TPspDbSession.Create(FEngine.Databases);
  try
    if Release then
      PspJobRelease(Session, Base, NowSeconds - PspJobLockSeconds);
    if Recount then
    begin
      Ready := PspJobCount(Session, Base, PspJobReady);
      Failed := PspJobCount(Session, Base, PspJobFailed);
      FLock.Lock();
      try
        FQueueReady := Ready;
        FQueueFailed := Failed;
      finally
        FLock.Unlock();
      end;
    end;
    Claimed := PspJobClaim(Session, Base, NowSeconds, Id, Job, Payload, Attempt);
  except
    on E: Exception do
      Trouble := PspDbText(E.Message);
  end;
  try
    Session.Finish();
  except
    on E: Exception do
      if Trouble = '' then
        Trouble := PspDbText(E.Message);
  end;
  QueueTrouble(Trouble);
  if not Claimed then
    Exit;
  Result := True;
  { ce ne possono essere altri: la coda si riguarda subito }
  FLock.Lock();
  try
    FNextQueuePollMs := 0;
  finally
    FLock.Unlock();
  end;
  Log := GetLogger(PspLogJobs);
  Index := FRegistry.FindJob(Job);
  Limit := 0;
  if Job = PspMailJobName then
  begin
    Problem := Self.SendQueuedMail(Payload, Hopeless);
    if not Hopeless then
      Limit := PspMailJobAttempts;
  end
  else if (Index < 0) or not FRegistry.JobAt(Index).Queued then
  begin
    { una riga di un lavoro che il file del sito non dichiara più: riprovare non serve }
    Problem := 'nel file del sito non c''è un lavoro in coda con questo nome';
    Log.Error('lavoro ' + Job + ': ' + Problem);
  end
  else
  begin
    Problem := RunState(FStates[Index], Payload, Attempt);
    Limit := FRegistry.JobAt(Index).MaxAttempts;
  end;
  Trouble := '';
  Session := TPspDbSession.Create(FEngine.Databases);
  try
    if Problem = '' then
      PspJobDone(Session, Base, Id)
    else if Attempt >= Limit then
    begin
      PspJobFail(Session, Base, Id, Problem);
      if Limit > 0 then
        Log.Error('lavoro ' + Job + ': tentativo ' + IntToStr(Attempt) + ', l''ultimo: resta fra i falliti');
    end
    else
    begin
      PspJobRetry(Session, Base, Id, Problem, NowSeconds + PspJobBackoffSeconds(Attempt));
      Log.Warn('lavoro ' + Job + ': tentativo ' + IntToStr(Attempt) + ' di ' + IntToStr(Limit)
        + ', si riprova fra ' + IntToStr(PspJobBackoffSeconds(Attempt)) + ' secondi');
    end;
  except
    on E: Exception do
      Trouble := PspDbText(E.Message);
  end;
  try
    Session.Finish();
  except
    on E: Exception do
      if Trouble = '' then
        Trouble := PspDbText(E.Message);
  end;
  { la riga resta «in corso»: tornerà pronta dopo PspJobLockSeconds, e il lavoro girerà di nuovo }
  QueueTrouble(Trouble);
end;

{ Un giro: fuori dal blocco, perché un lavoro può sospendere la fibra (rete, posta). Dà il motivo
  se è fallito, '' se è riuscito. }
function TPspJobRunner.RunState(State: TPspJobState; const Payload: string; Attempt: Int): string;
var
  Context: TPspJobContext;
  Job: TPspJob;
  Problem: string;
  Began, Millis: Int64;
  Log: TLogger;
begin
  Log := GetLogger(PspLogJobs);
  Problem := '';
  FLock.Lock();
  Began := PspJobClockMs();
  try
    FBusy := FBusy + 1;
    State.LastStartMs := Began;
  finally
    FLock.Unlock();
  end;
  Context := TPspJobContext.Create(FEngine, FRegistry);
  try
    Job := FRegistry.NewJob(State.Index, Context);
    Job.Payload := Payload;
    Job.Attempt := Attempt;
    Job.Run();
  except
    on E: Exception do
    begin
      Problem := E.Message;
      if Problem = '' then
        Problem := 'errore senza testo';
    end;
  end;
  try
    Context.Finish();
  except
    on E: Exception do
      if Problem = '' then
        Problem := E.Message;
  end;
  Millis := PspJobClockMs() - Began;
  FLock.Lock();
  try
    State.Running := False;
    State.Runs := State.Runs + 1;
    State.LastMillis := Millis;
    State.LastProblem := Problem;
    if Problem <> '' then
      State.Failures := State.Failures + 1;
    FBusy := FBusy - 1;
  finally
    FLock.Unlock();
  end;
  if Problem <> '' then
    Log.Error('lavoro ' + State.Entry.Id + ': fallito dopo ' + IntToStr(Millis) + ' ms: ' + Problem)
  else
    Log.Debug('lavoro ' + State.Entry.Id + ': fatto in ' + IntToStr(Millis) + ' ms');
  Result := Problem;
end;

function TPspJobRunner.Find(const Id: string): TPspJobState;
var
  Index: Int;
begin
  Result := nil;
  for Index := 0 to FStates.Count - 1 do
    if FStates[Index].Entry.Id = Id then
      Exit(FStates[Index]);
end;

function TPspJobRunner.Runs(const Id: string): Int64;
var
  State: TPspJobState;
begin
  Result := -1;
  State := Find(Id);
  if State = nil then
    Exit;
  FLock.Lock();
  try
    Result := State.Runs;
  finally
    FLock.Unlock();
  end;
end;

function TPspJobRunner.Failures(const Id: string): Int64;
var
  State: TPspJobState;
begin
  Result := -1;
  State := Find(Id);
  if State = nil then
    Exit;
  FLock.Lock();
  try
    Result := State.Failures;
  finally
    FLock.Unlock();
  end;
end;

function TPspJobRunner.LastProblem(const Id: string): string;
var
  State: TPspJobState;
begin
  Result := '';
  State := Find(Id);
  if State = nil then
    Exit;
  FLock.Lock();
  try
    Result := State.LastProblem;
  finally
    FLock.Unlock();
  end;
end;

function TPspJobRunner.NextDue(const Id: string): Int64;
var
  State: TPspJobState;
begin
  Result := -1;
  State := Find(Id);
  if State = nil then
    Exit;
  FLock.Lock();
  try
    Result := State.NextDueMs;
  finally
    FLock.Unlock();
  end;
end;

function TPspJobRunner.Snapshot: TList<TPspJobState>;
var
  Index: Int;
  Copied: TPspJobState;
begin
  Result := TList<TPspJobState>.Create();
  FLock.Lock();
  try
    for Index := 0 to FStates.Count - 1 do
    begin
      Copied := TPspJobState.Create();
      Copied.Entry := FStates[Index].Entry;
      Copied.Index := FStates[Index].Index;
      Copied.NextDueMs := FStates[Index].NextDueMs;
      Copied.Running := FStates[Index].Running;
      Copied.Runs := FStates[Index].Runs;
      Copied.Failures := FStates[Index].Failures;
      Copied.LastStartMs := FStates[Index].LastStartMs;
      Copied.LastMillis := FStates[Index].LastMillis;
      Copied.LastProblem := FStates[Index].LastProblem;
      Result.Add(Copied);
    end;
  finally
    FLock.Unlock();
  end;
end;

function TPspJobRunner.HasQueue: Boolean;
begin
  Result := FRegistry.JobQueueDb() <> '';
end;

function TPspJobRunner.QueueProblem: string;
begin
  FLock.Lock();
  try
    Result := FQueueProblem;
  finally
    FLock.Unlock();
  end;
end;

function TPspJobRunner.QueueReady: Int64;
begin
  FLock.Lock();
  try
    Result := FQueueReady;
  finally
    FLock.Unlock();
  end;
end;

function TPspJobRunner.QueueFailed: Int64;
begin
  FLock.Lock();
  try
    Result := FQueueFailed;
  finally
    FLock.Unlock();
  end;
end;

var
  GRunner: TPspJobRunner;

function PspJobs: TPspJobRunner;
begin
  Result := GRunner;
end;

procedure PspSetJobs(Runner: TPspJobRunner);
begin
  GRunner := Runner;
end;

procedure PspWriteJobMetrics(Into: TPspMetricsText; Runner: TPspJobRunner);
var
  States: TList<TPspJobState>;
  Index: Int;
begin
  if Runner = nil then
    Exit;
  States := Runner.Snapshot();
  Into.Describe('psp_jobs_running', 'gauge', 'Background jobs running right now.');
  Into.Value('psp_jobs_running', '', Runner.Busy());
  if States.Count > 0 then
  begin
    Into.Describe('psp_job_runs_total', 'counter', 'Runs of a background job finished since the start, by job.');
    for Index := 0 to States.Count - 1 do
      Into.Value('psp_job_runs_total', 'job="' + PspMetricLabel(States[Index].Entry.Id) + '"', States[Index].Runs);
    Into.Describe('psp_job_failures_total', 'counter', 'Runs of a background job that ended with an error, by job.');
    for Index := 0 to States.Count - 1 do
      Into.Value('psp_job_failures_total', 'job="' + PspMetricLabel(States[Index].Entry.Id) + '"', States[Index].Failures);
  end;
  if Runner.HasQueue() and (Runner.QueueReady() >= 0) then
  begin
    Into.Describe('psp_job_queue_rows', 'gauge', 'Rows of the job queue, by state: waiting for their turn, or failed for good.');
    Into.Value('psp_job_queue_rows', 'state="ready"', Runner.QueueReady());
    Into.Value('psp_job_queue_rows', 'state="failed"', Runner.QueueFailed());
  end;
end;

function PspJobScheduleText(Entry: TPspJobEntry): string;
begin
  if Entry.Queued then
    Result := 'in coda'
  else if Entry.EverySeconds > 0 then
  begin
    if Entry.EverySeconds mod 86400 = 0 then
      Result := 'ogni ' + IntToStr(Entry.EverySeconds div 86400) + ' g'
    else if Entry.EverySeconds mod 3600 = 0 then
      Result := 'ogni ' + IntToStr(Entry.EverySeconds div 3600) + ' h'
    else if Entry.EverySeconds mod 60 = 0 then
      Result := 'ogni ' + IntToStr(Entry.EverySeconds div 60) + ' min'
    else
      Result := 'ogni ' + IntToStr(Entry.EverySeconds) + ' s';
  end
  else
    Result := 'alle ' + Format('%.2d:%.2d', [Entry.AtMinute div 60, Entry.AtMinute mod 60]);
end;

function SiteQueue(const Who: string): string;
begin
  Result := PspBeans().JobQueueDb();
  if Result = '' then
    raise Exception.Create(Who + ': il sito non ha una coda dei lavori (<job-queue> nel file del sito)');
end;

function PspQueuedJobs(Session: TPspDbSession; State, Limit: Int): TList<TPspQueuedJob>;
begin
  Result := PspJobList(Session, SiteQueue('PspQueuedJobs'), State, Limit);
end;

function PspQueueCount(Session: TPspDbSession; State: Int): Int;
begin
  Result := PspJobCount(Session, SiteQueue('PspQueueCount'), State);
end;

function PspRequeueJob(Session: TPspDbSession; const Id: string): Boolean;
begin
  Result := PspJobRequeue(Session, SiteQueue('PspRequeueJob'), Id, PspJobNowSeconds());
end;

function PspDiscardJob(Session: TPspDbSession; const Id: string): Boolean;
begin
  Result := PspJobDiscard(Session, SiteQueue('PspDiscardJob'), Id);
end;

end.
