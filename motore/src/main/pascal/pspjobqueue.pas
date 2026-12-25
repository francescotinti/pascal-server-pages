{ La coda dei lavori in sottofondo, nella base di dati del sito: la tabella psp_jobs. Una riga è un
  lavoro chiesto da una richiesta (Enqueue, pspbean) e non ancora fatto; chi li fa girare
  (pspjobs) ne prende una alla volta, e finito il lavoro la toglie. Un lavoro che fallisce
  torna in coda più tardi, e dopo i suoi tentativi resta come fallito, col motivo.

  Una riga la prende un programma solo: l'istruzione che la segna «in corso» tocca la riga
  soltanto se è ancora «pronta», e chi non l'ha toccata la lascia. Una riga rimasta «in corso»
  oltre PspJobLockSeconds (un programma morto a metà) torna pronta: la consegna è «almeno una
  volta», un lavoro può girare due volte e deve reggerlo.

  Solo valori passati come parametri; i momenti sono secondi dal 1970, uguali sulle tre basi. }
unit pspjobqueue;

interface

uses
  SysUtils, DateUtils, Generics.Collections, basedb.connection, pspdb, psppassword, pspmigrate, pspmail, pspbean;

const
  PspJobReady = 0;
  PspJobRunning = 1;
  PspJobFailed = 2;
  { quanto può essere lungo ciò che si dà a un lavoro (un identificativo, un piccolo JSON) }
  PspJobMaxPayload = 32768;
  { dopo quanto una riga «in corso» si considera abbandonata e torna pronta: un lavoro in coda
    deve durare meno }
  PspJobLockSeconds = 300;
  { fra quanto al più si può chiedere un lavoro }
  PspJobMaxDelaySeconds = 30 * 86400;
  PspJobMaxAttempts = 20;
  PspJobTableSql = 'create table if not exists psp_jobs (id varchar(64) not null primary key, job varchar(80) not null, '
    + 'payload text not null, state integer not null, attempts integer not null, run_after bigint not null, '
    + 'locked_at bigint not null, last_error text not null, created_at bigint not null)';
  PspJobIndexSql = 'create index psp_jobs_due on psp_jobs (state, run_after)';
  { L'ultimo giro di ogni lavoro a orario: con più programmi sulla stessa base un giro lo fa uno solo. }
  PspJobRunsTableSql = 'create table if not exists psp_job_runs (job varchar(80) not null primary key, last_run bigint not null)';
  { Un lavoro «at» gira una volta al giorno: chi trova un giro più recente di mezza giornata lo salta. }
  PspJobDailyGapSeconds = 43200;
  { Le lettere di SendMailLater sono righe della coda con questo nome (un sito non può dichiararlo:
    ha un punto), e si riprovano per un'ora abbondante prima di restare fra le fallite. }
  PspMailJobName = 'psp.mail';
  PspMailJobAttempts = 8;

type
  { La migrazione che crea la tabella della coda, da registrare nel programma del sito col suo
    numero: PspAddMigrationStep('bottega', 15, '015 lavori', TPspJobTableStep.Create()). }
  TPspJobTableStep = class(TPspMigrationStep)
  public
    procedure Run(Connection: TDbConnection); override;
  end;

  { Una riga della coda, per chi la mostra. }
  TPspQueuedJob = class
  public
    Id, Job, Payload, LastError: string;
    State, Attempts: Int;
    RunAfter, CreatedAt: Int64;
  end;

{ Mette in coda il lavoro Job con quel testo, da fare non prima di RunAfter; dà l'identificativo
  della riga. Scrive sulla sessione che riceve: se chi chiama ha una transazione aperta su quella
  base, il lavoro esiste solo se la transazione è confermata. }
function PspJobEnqueue(Session: TPspDbSession; const Base, Job, Payload: string; NowSeconds, RunAfter: Int64): string;
{ Come sopra, per un oggetto del sito: Job dev'essere un lavoro dichiarato in coda nel file del
  sito, e la base è quella di <job-queue>. }
function PspEnqueueFor(Registry: TPspBeanRegistry; Session: TPspDbSession; const Job, Payload: string;
  DelaySeconds: Int; NowSeconds: Int64): string;
{ Prende la riga pronta che aspetta da più tempo e la segna in corso; falso se non ce ne sono, o
  se un altro l'ha presa un attimo prima. Attempt: che tentativo è, da 1. }
function PspJobClaim(Session: TPspDbSession; const Base: string; NowSeconds: Int64; out Id, Job, Payload: string;
  out Attempt: Int): Boolean;
{ Il lavoro è fatto: la riga non serve più. }
procedure PspJobDone(Session: TPspDbSession; const Base, Id: string);
{ Il lavoro è fallito: torna pronto da RunAfter, col motivo. }
procedure PspJobRetry(Session: TPspDbSession; const Base, Id, Problem: string; RunAfter: Int64);
{ Il lavoro è fallito per l'ultima volta: resta, col motivo, finché qualcuno non lo rimette in coda
  o lo toglie. }
procedure PspJobFail(Session: TPspDbSession; const Base, Id, Problem: string);
{ Le righe in corso da prima di Before tornano pronte; quante. }
function PspJobRelease(Session: TPspDbSession; const Base: string; Before: Int64): Int;
{ Quante righe in quello stato. }
function PspJobCount(Session: TPspDbSession; const Base: string; State: Int): Int;
{ Le righe in quello stato, dalle ultime messe in coda, al più Limit: per chi le mostra. }
function PspJobList(Session: TPspDbSession; const Base: string; State, Limit: Int): TList<TPspQueuedJob>;
{ Una riga fallita torna pronta, coi tentativi da capo; falso se non c'è o non è fra le fallite. }
function PspJobRequeue(Session: TPspDbSession; const Base, Id: string; NowSeconds: Int64): Boolean;
{ Toglie una riga fallita; falso se non c'è o non è fra le fallite. }
function PspJobDiscard(Session: TPspDbSession; const Base, Id: string): Boolean;
{ Che cosa porta una riga, in poche parole: di una lettera il destinatario e l'oggetto, del resto
  l'inizio del testo dato al lavoro. }
function PspJobSummary(Row: TPspQueuedJob): string;
{ Fra quanto si riprova dopo il tentativo Attempt fallito: 30 secondi, poi il doppio ogni volta,
  al più un'ora. }
function PspJobBackoffSeconds(Attempt: Int): Int;
{ Mette in coda una lettera (SendMailLater): parte da chi fa girare i lavori, e se non parte si
  riprova. Who è il nome da mettere davanti ai rifiuti. }
procedure PspMailEnqueue(Session: TPspDbSession; const Base, Who, Recipient, Subject, Body: string; Draft: TPspMailDraft;
  NowSeconds: Int64);
{ Chiede il giro di un lavoro a orario: vero se tocca a chi chiama, falso se un giro c'è già stato
  da meno di GapSeconds (un altro programma, o questo prima di un riavvio). LastRun: l'ultimo giro
  che risulta. }
function PspScheduleClaim(Session: TPspDbSession; const Base, Job: string; NowSeconds: Int64; GapSeconds: Int;
  out LastRun: Int64): Boolean;
{ '' se le due tabelle ci sono, altrimenti che cosa manca. }
function PspJobTablesProblem(Session: TPspDbSession; const Base: string): string;
{ Adesso, in secondi dal 1970. }
function PspJobNowSeconds: Int64;

var
  { Messo a vero da chi ha appena accodato un lavoro in questo programma: chi fa girare i lavori
    guarda subito la coda invece di aspettare il suo giro. }
  PspJobQueueHint: Boolean;

implementation

const
  MaxProblem = 500;

procedure TPspJobTableStep.Run(Connection: TDbConnection);
begin
  Connection.Exec(PspJobTableSql);
  Connection.Exec(PspJobIndexSql);
  Connection.Exec(PspJobRunsTableSql);
end;

procedure PspMailEnqueue(Session: TPspDbSession; const Base, Who, Recipient, Subject, Body: string; Draft: TPspMailDraft;
  NowSeconds: Int64);
var
  Letter: string;
begin
  if Base = '' then
    raise Exception.Create(Who + ': ci vuole la coda dei lavori (<job-queue db="…"/> nel file del sito)');
  if (Draft <> nil) and Draft.HasAttachments() then
    raise Exception.Create(Who + ': una lettera in coda non porta allegati (li spedisce SendMail, anche da un lavoro in coda)');
  Letter := PspMailPack(Recipient, Subject, Body, Draft);
  if Length(Letter) > PspJobMaxPayload then
    raise Exception.Create(Who + ': una lettera in coda sta in ' + IntToStr(PspJobMaxPayload div 1024)
      + ' KB, con testo, HTML e copie');
  PspJobEnqueue(Session, Base, PspMailJobName, Letter, NowSeconds, NowSeconds);
end;

function PspScheduleClaim(Session: TPspDbSession; const Base, Job: string; NowSeconds: Int64; GapSeconds: Int;
  out LastRun: Int64): Boolean;
var
  Trouble: string;
begin
  LastRun := 0;
  Session.Prepare(Base, 'select last_run from psp_job_runs where job = :job');
  Session.ParamText('job', Job);
  if Session.EOF() then
  begin
    Trouble := '';
    try
      Session.Prepare(Base, 'insert into psp_job_runs (job, last_run) values (:job, :now)');
      Session.ParamText('job', Job);
      Session.ParamInteger('now', NowSeconds);
      Session.Execute();
    except
      on E: Exception do
        Trouble := E.Message;
    end;
    if Trouble = '' then
      Exit(True);
    { la riga l'ha scritta un altro programma un attimo prima? Allora il giro è suo }
    Session.Prepare(Base, 'select last_run from psp_job_runs where job = :job');
    Session.ParamText('job', Job);
    if Session.EOF() then
      raise Exception.Create(Trouble);
    LastRun := Session.FieldInt('last_run');
    Exit(False);
  end;
  LastRun := Session.FieldInt('last_run');
  if LastRun > NowSeconds - GapSeconds then
    Exit(False);
  { vale solo se nessuno ha cambiato la riga nel frattempo }
  Session.Prepare(Base, 'update psp_job_runs set last_run = :now where job = :job and last_run = :seen');
  Session.ParamInteger('now', NowSeconds);
  Session.ParamText('job', Job);
  Session.ParamInteger('seen', LastRun);
  Result := Session.Execute() = 1;
  if not Result then
    LastRun := NowSeconds;
end;

function PspJobTablesProblem(Session: TPspDbSession; const Base: string): string;
begin
  Result := '';
  try
    PspJobCount(Session, Base, PspJobReady);
    Session.Prepare(Base, 'select count(*) as jobs from psp_job_runs');
    Session.FieldInt('jobs');
  except
    on E: Exception do
      Result := '<job-queue db="' + Base + '">: nella base servono le tabelle psp_jobs e psp_job_runs, che crea il passo '
        + 'TPspJobTableStep (PspAddMigrationStep nel programma del sito): ' + PspDbText(E.Message);
  end;
end;

function PspJobNowSeconds: Int64;
begin
  Result := InstantNow().ToUnixMillis() div 1000;
end;

function PspJobBackoffSeconds(Attempt: Int): Int;
var
  Step: Int;
begin
  Result := 30;
  for Step := 2 to Attempt do
    if Result < 3600 then
      Result := Result * 2;
  if Result > 3600 then
    Result := 3600;
end;

function PspJobEnqueue(Session: TPspDbSession; const Base, Job, Payload: string; NowSeconds, RunAfter: Int64): string;
begin
  if Length(Payload) > PspJobMaxPayload then
    raise Exception.Create('Enqueue: a un lavoro si danno al più ' + IntToStr(PspJobMaxPayload div 1024)
      + ' KB (un identificativo, non i dati interi)');
  Result := PspRandomToken();
  Session.Prepare(Base, 'insert into psp_jobs (id, job, payload, state, attempts, run_after, locked_at, last_error, created_at) '
    + 'values (:id, :job, :payload, :state, 0, :run_after, 0, :problem, :created_at)');
  Session.ParamText('id', Result);
  Session.ParamText('job', Job);
  Session.ParamText('payload', Payload);
  Session.ParamInteger('state', PspJobReady);
  Session.ParamInteger('run_after', RunAfter);
  Session.ParamText('problem', '');
  Session.ParamInteger('created_at', NowSeconds);
  Session.Execute();
  PspJobQueueHint := True;
end;

function PspEnqueueFor(Registry: TPspBeanRegistry; Session: TPspDbSession; const Job, Payload: string;
  DelaySeconds: Int; NowSeconds: Int64): string;
var
  Index: Int;
begin
  Index := Registry.FindJob(Job);
  if (Index < 0) or not Registry.JobAt(Index).Queued then
    raise Exception.Create('Enqueue: «' + Job + '» non è un lavoro in coda dichiarato nel file del sito (<job id="' + Job
      + '" class="…" queue="true"/>)');
  if (DelaySeconds < 0) or (DelaySeconds > PspJobMaxDelaySeconds) then
    raise Exception.Create('Enqueue: l''attesa va da 0 a ' + IntToStr(PspJobMaxDelaySeconds) + ' secondi');
  Result := PspJobEnqueue(Session, Registry.JobQueueDb(), Job, Payload, NowSeconds, NowSeconds + DelaySeconds);
end;

function PspJobClaim(Session: TPspDbSession; const Base: string; NowSeconds: Int64; out Id, Job, Payload: string;
  out Attempt: Int): Boolean;
begin
  Id := '';
  Job := '';
  Payload := '';
  Attempt := 0;
  Session.Prepare(Base, 'select id, job, payload, attempts from psp_jobs where state = :ready and run_after <= :now '
    + 'order by run_after, id limit 1');
  Session.ParamInteger('ready', PspJobReady);
  Session.ParamInteger('now', NowSeconds);
  if Session.EOF() then
    Exit(False);
  Id := Session.Field('id');
  Job := Session.Field('job');
  Payload := Session.Field('payload');
  Attempt := Int(Session.FieldInt('attempts')) + 1;
  Session.Prepare(Base, 'update psp_jobs set state = :running, locked_at = :now, attempts = attempts + 1 '
    + 'where id = :id and state = :ready');
  Session.ParamInteger('running', PspJobRunning);
  Session.ParamInteger('now', NowSeconds);
  Session.ParamText('id', Id);
  Session.ParamInteger('ready', PspJobReady);
  Result := Session.Execute() = 1;
end;

procedure PspJobDone(Session: TPspDbSession; const Base, Id: string);
begin
  Session.Prepare(Base, 'delete from psp_jobs where id = :id');
  Session.ParamText('id', Id);
  Session.Execute();
end;

function Shortened(const Problem: string): string;
begin
  Result := Problem;
  if Length(Result) > MaxProblem then
    Result := Copy(Result, 0, MaxProblem);
end;

procedure PspJobRetry(Session: TPspDbSession; const Base, Id, Problem: string; RunAfter: Int64);
begin
  Session.Prepare(Base, 'update psp_jobs set state = :ready, run_after = :run_after, last_error = :problem where id = :id');
  Session.ParamInteger('ready', PspJobReady);
  Session.ParamInteger('run_after', RunAfter);
  Session.ParamText('problem', Shortened(Problem));
  Session.ParamText('id', Id);
  Session.Execute();
end;

procedure PspJobFail(Session: TPspDbSession; const Base, Id, Problem: string);
begin
  Session.Prepare(Base, 'update psp_jobs set state = :failed, last_error = :problem where id = :id');
  Session.ParamInteger('failed', PspJobFailed);
  Session.ParamText('problem', Shortened(Problem));
  Session.ParamText('id', Id);
  Session.Execute();
end;

function PspJobRelease(Session: TPspDbSession; const Base: string; Before: Int64): Int;
begin
  Session.Prepare(Base, 'update psp_jobs set state = :ready where state = :running and locked_at < :before');
  Session.ParamInteger('ready', PspJobReady);
  Session.ParamInteger('running', PspJobRunning);
  Session.ParamInteger('before', Before);
  Result := Session.Execute();
end;

function PspJobCount(Session: TPspDbSession; const Base: string; State: Int): Int;
begin
  Session.Prepare(Base, 'select count(*) as jobs from psp_jobs where state = :state');
  Session.ParamInteger('state', State);
  Result := Int(Session.FieldInt('jobs'));
end;

function PspJobList(Session: TPspDbSession; const Base: string; State, Limit: Int): TList<TPspQueuedJob>;
var
  Row: TPspQueuedJob;
begin
  Result := TList<TPspQueuedJob>.Create();
  Session.Prepare(Base, 'select id, job, payload, state, attempts, run_after, last_error, created_at from psp_jobs '
    + 'where state = :state order by created_at desc, id');
  Session.ParamInteger('state', State);
  while (Result.Count < Limit) and not Session.EOF() do
  begin
    Row := TPspQueuedJob.Create();
    Row.Id := Session.Field('id');
    Row.Job := Session.Field('job');
    Row.Payload := Session.Field('payload');
    Row.State := Int(Session.FieldInt('state'));
    Row.Attempts := Int(Session.FieldInt('attempts'));
    Row.RunAfter := Session.FieldInt('run_after');
    Row.LastError := Session.Field('last_error');
    Row.CreatedAt := Session.FieldInt('created_at');
    Result.Add(Row);
    Session.Next();
  end;
  { la lettura può essersi fermata prima dell'ultima riga: non deve restare aperta }
  Session.Main.Close();
end;

function PspJobRequeue(Session: TPspDbSession; const Base, Id: string; NowSeconds: Int64): Boolean;
begin
  Session.Prepare(Base, 'update psp_jobs set state = :ready, attempts = 0, run_after = :now, locked_at = 0 '
    + 'where id = :id and state = :failed');
  Session.ParamInteger('ready', PspJobReady);
  Session.ParamInteger('now', NowSeconds);
  Session.ParamText('id', Id);
  Session.ParamInteger('failed', PspJobFailed);
  Result := Session.Execute() = 1;
  if Result then
    PspJobQueueHint := True;
end;

function PspJobDiscard(Session: TPspDbSession; const Base, Id: string): Boolean;
begin
  Session.Prepare(Base, 'delete from psp_jobs where id = :id and state = :failed');
  Session.ParamText('id', Id);
  Session.ParamInteger('failed', PspJobFailed);
  Result := Session.Execute() = 1;
end;

function PspJobSummary(Row: TPspQueuedJob): string;
var
  Recipient, Subject, Body: string;
  Draft: TPspMailDraft;
begin
  if Row.Job = PspMailJobName then
  begin
    if PspMailUnpack(Row.Payload, Recipient, Subject, Body, Draft) then
      Exit('lettera a ' + Recipient + ': ' + Subject);
    Exit('lettera che non si legge');
  end;
  Result := Row.Payload;
  if Length(Result) > 80 then
    Result := Copy(Result, 0, 80) + '…';
end;

end.
