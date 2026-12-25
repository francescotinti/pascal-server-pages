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
  SysUtils, DateUtils, basedb.connection, pspdb, psppassword, pspmigrate, pspbean;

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
{ Fra quanto si riprova dopo il tentativo Attempt fallito: 30 secondi, poi il doppio ogni volta,
  al più un'ora. }
function PspJobBackoffSeconds(Attempt: Int): Int;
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

end.
