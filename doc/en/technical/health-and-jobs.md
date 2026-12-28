# Health, metrics, background jobs

**English** · [Italiano](../../tecnico/stato-e-lavori.md)

Part of [`TECHNICAL.md`](../TECHNICAL.md).

## Health (`pspstatus.pas`)

With `--status-port=PORT` the program opens a second port, it too on 127.0.0.1 only, for whoever watches the
service (systemd, a load balancer, a script): it is not the site's port, so the proxy does not forward it and
it cannot be seen from outside. Without the option it is not there. It is the "health" of Spring Boot
Actuator on its management port.

| Address | Answer |
|---|---|
| `GET /live` | 200 and `{"status":"ok"}` as long as the program answers |
| `GET /ready` | 200 if it can serve requests, 503 if a check does not pass; in JSON, check by check |
| `GET /metrics` | the metrics, in the Prometheus text format ("Metrics", further down) |

    {"status":"fail","checks":[{"name":"server","status":"ok"},{"name":"db:main","status":"fail","problem":"…"}]}

The checks of `/ready`, in this order:

- `server`: it does not pass once the stop signal has arrived ("arresto in corso");
- `db:NAME`, one per database of `--db`: a connection and a statement that reads (`select 1`; on SQLite the
  catalogue, because `select 1` does not touch the file);
- `sessions`, only with sessions in Redis or Valkey: a `PING` (with sessions in a database the check of that
  database is enough);
- the site's own, under their `id`: classes that descend from `TPspHealthCheck` (`OBJECTS.md`, "The site file");
  the bottega has one, on the photo folder, and shows checks and numbers at `/admin/stato`
  (`PspStatus()`: it is there even without `--status-port`);
- `jobs`, only in a site with `<job-queue>` and with jobs switched on: it does not pass if whoever runs
  the jobs could not read the queue the last time it tried (the database does not answer, the table is
  missing). Failed rows do **not** make it fail: a job gone wrong does not take the program out of
  service; they are counted in the metrics, and that is where the alarm goes.

The outcomes of databases, sessions and site are kept for 5 seconds (`PspHealthCacheMs`): whoever asks often
does not weigh on them, and a fault shows at most 5 seconds later. The shutdown is looked at on every request.
When the port answers, startup is over: migrations and startup code come before listening, so there is no
"starting" check. Other requests get 404, a method other than `GET` and `HEAD` gets 405. The answers do not
go through the request logs.

### Who reads `/ready`, and the shutdown

At shutdown (SIGTERM) `/ready` turns to 503 at once, and with `--stop-delay=SECONDS` the site keeps serving
everything for that long before it stops listening. The wait is useful **only to something that polls
`/ready` by itself**, and must be longer than the time it needs to notice (polling interval times the number
of failures it wants):

- a load balancer with active checks (HAProxy with `option httpchk`, NGINX Plus with `health_check`) or
  Kubernetes (`readinessProbe`) take the program out of rotation before it stops listening, and from then
  on send it no more requests;
- **open-source nginx polls nobody**: it notices a missing program only when a real request fails
  (`max_fails`, `fail_timeout`), and with a single server in the group it never excludes it. With it the
  wait only makes the shutdown longer: leave it at 0. What protects the requests is `proxy_next_upstream
  error timeout http_503` with **at least two programs** behind it: the refused connection and the 503 of
  the shutdown go to the other one. A non-idempotent request (`POST`) already sent is not retried by nginx,
  so whoever sends one in those seconds sees the 503;
- with a single program behind the proxy, during a restart whoever arrives gets an error for a few seconds
  (502 from the proxy, or the 503): no option avoids it.

Verified with a search on 2026-12-25 (active checks only in NGINX Plus, `max_fails` ignored with a single
server, non-idempotent requests not retried since 1.9.13): from the search results and the nginx mailing
list, not by reading the nginx.org pages directly.

Worth knowing: a check waits as long as the database does (up to the statement timeout, 5 seconds): with a
stuck database `/ready` answers late, not at once. The text of `problem` is the driver's or the site's: the
port is for whoever administers the machine and must not be forwarded.

### Metrics (`pspmetrics.pas`)

`GET /metrics`, on the same port, gives the program's counts in the Prometheus text format
(`text/plain; version=0.0.4`): a collector reads them every so often and makes charts and alerts out of
them. It is Spring Boot's `/actuator/prometheus`.

| Metric | Type | What it counts |
|---|---|---|
| `psp_requests_total{class="2xx"}` (from `1xx` to `5xx`) | counter | the site's answers by class of status, including those given by the HTTP layer (400, 413, the 503 of the shutdown) |
| `psp_request_duration_seconds` | histogram | the time from the headers read to the answer written: buckets at 5, 10, 25, 50, 100, 250, 500 ms, 1, 2.5, 5, 10 s (`_bucket{le="…"}`), sum (`_sum`) and count (`_count`) |
| `psp_requests_in_flight`, `psp_connections_open` | gauge | requests in progress and connections open on the site's port |
| `psp_sessions` | gauge | sessions in the memory of this program |
| `psp_db_connections_in_use{db="NAME"}` | gauge | connections the pages are using, by database |
| `psp_db_connections_idle` | gauge | connections to database servers kept aside, all together |
| `psp_pages_cached`, `psp_page_compilations_total` | gauge, counter | compiled pages in memory, and how many compilations since startup |
| `psp_mail_sent_total`, `psp_mail_failed_total` | counter | letters that left and letters that did not |
| `psp_rate_limit_refusals_total` | counter | attempts beyond a limit (`Server.RateLimit`, the login limits) |
| `psp_jobs_running` | gauge | background jobs running right now (only with jobs switched on, like the three rows below) |
| `psp_job_runs_total{job="ID"}`, `psp_job_failures_total{job="ID"}` | counter | the finished runs of each declared job, and those that ended with an error |
| `psp_job_queue_rows{state="ready"}`, `{state="failed"}` | gauge | the rows of the queue that are waiting, and those that used up their attempts; counted again every 5 seconds by whoever runs the jobs |
| `psp_log_events_discarded_total` | counter | log lines dropped by a full `Async` queue |
| `psp_uptime_seconds`, `psp_memory_resident_bytes`, `psp_stopping` | gauge | seconds since startup, memory of the process now (Linux only, from `/proc/self/statm`), 1 after the stop signal |

Worth knowing:

- **no labels per address**: with addresses that carry parameters (`/prodotto/7`) the series would grow
  without a cap. To learn which page is slow there is the request log;
- requests to the status port are not counted;
- the counts start from zero at every startup, and belong to this program: with several programs behind the
  proxy the collector asks each one;
- a count is an atomic sum, with no locks. Measured on 2026-12-25 against the previous program
  (`ab -k -n 40000 -c 64`, with 1 and 4 threads, `index.psp` and a static file, two series of three): no
  difference outside the noise (the page: 12,340 against 12,380 per second with one thread, 38,350 against 39,040
  with four);
- durations have millisecond precision: below that, a request counts zero in the sum.

The text was read with the reference parser (`prometheus_client` for Python: 16 families, no error); the
format was verified with a search on 2026-12-25 (the prometheus.io page was not read directly). Not tried
with a real Prometheus; `deploy/prometheus.yml` is an example of how to point it at the status port.

## Background jobs (`pspjobs.pas`)

A compiled site can declare jobs that run by themselves, outside the requests: classes that descend from
`TPspJob` (`pspbean`), in the site file (`OBJECTS.md`, "The site file"). It is Spring's `@Scheduled`.

    <job id="logCleanup" class="TLogCleanupJob" at="03:40"/>     <!-- every day at that time -->
    <job id="reminders" class="TReminderJob" every="10m"/>       <!-- every ten minutes -->

- `every`: a number with its unit (`30s`, `10m`, `6h`, `1d`), from one second to thirty days. `at`: a
  time of the day (`03:40`), the machine's. One of the two.
- They run inside the program, in fibers of their own: at most `--job-workers` at once (1 when not written,
  up to 16; 0 turns them off), and the same job never twice at once. A job that lasts longer than its
  interval starts again as soon as it ends, once: missed runs are not made up.
- At every run the object is new, with a database session of its own and with DAOs and services injected
  as into a controller. There is no request: session, form, response and uploaded files give an error that
  says so. There are `Db()`, the values of `Application`, the mail (`SendMail`, `SendMailLater`,
  `MailHtml`, `MailReplyTo`, `MailCc`, `MailBcc`, `MailAttach`, `MailEnabled`; not `MailAttachUpload`),
  `PublicUrl`, the logs (`LogInfo`…).
- An exception that leaves `Run` is a failed run: an `error` line of the logger `psp.jobs` ("lavoro
  logCleanup: fallito dopo 3 ms: …"); a transaction left open is rolled back, and the job starts again at
  the next run. A successful run is a `debug` line.
- **The schedule lives in memory**: every start begins anew. An `at` job whose time falls while the program
  is down is skipped until the next day. An `every` job makes its first run after one interval, but at most
  one minute after startup (if it counted a whole interval, an "every day" job in a program restarted every
  day would never run).
- **Without `<job-queue>`** there is nothing else: a program restarted often runs an `every` job more
  often than its interval (for what must be done once a day: `at`), and with several programs on the same
  database each one makes its own runs (keep the jobs on in one only, `--job-workers=0` in the others).
- **With `<job-queue>`** the last run of every scheduled job is in the database, table `psp_job_runs`:
  whoever is about to make a run asks for it there, and gets it only if the last one is older than the
  interval (for an `at` job: than half a day). Among several programs on the same database the run is
  therefore made by one only, and a restarted program does not repeat an `every` run just made: it picks
  up from where it was. If the database does not answer the run is skipped, with an `error` line, and
  tried again after a minute. The clocks of the programs must agree within a few seconds.
- The time of `at` is computed when the previous run starts: on the day the clocks change the run falls an
  hour early or late.
- At shutdown no new job starts (from the signal, also during `--stop-delay`); the one running is awaited
  together with the requests, within the same 10 seconds, then the program exits and the job is left
  halfway (the open transaction is rolled back by the database). A long job looks at `Stopping()` between
  one step and the next.
- A job that calls a C library (SQLite, libpq) holds a server thread until the call returns, like a page.
- `pspd` with pages only has no jobs: compiled classes are needed.

Tried in the engine tests (the schedule with the time given by the test, a run with its DAO, a failing
run, what the file refuses) and live in the bottega (its job made to run every second; `--job-workers=0`).

### The queue (`pspjobqueue.pas`)

A job may have no schedule and run when an object of the site asks for it: `queue="true"`.

    <job-queue db="bottega"/>
    <job id="orderMail" class="TOrderMailJob" queue="true" attempts="5"/>

    Enqueue('orderMail', Code);                   // from a controller, a service, another job
    EnqueueLater('orderMail', Code, 600);         // not before ten minutes

- The queue is the table `psp_jobs` in the database named by `<job-queue>` (one per site). It is created, with `psp_job_runs`,
  by the compiled step `TPspJobTableStep`, to be registered in the site's program with its number
  (`PspAddMigrationStep('bottega', 15, '015 lavori', TPspJobTableStep.Create())`), like the tokens table.
  The statements are the same on SQLite, PostgreSQL, MariaDB and MySQL (tried in the tests on all of them).
- `Enqueue` writes the row with the caller's data session (`Db()`): inside a transaction open on that
  database the job exists only if the transaction is committed (the order and its letter are born
  together, or not at all). The text given to the job (at most 32 KB) is an identifier, not the whole
  data: the job reads them again.
- Whoever runs the jobs looks at the queue once a second (at once, if the job was asked for in the same
  program), takes the ready row that has waited longest and creates the job like the scheduled ones, with
  `Payload` (the text) and `Attempt` (which attempt it is, from 1). Succeeded: the row goes away. Failed:
  it goes back to the queue after 30 seconds, then twice as long each time (at most an hour), as long as
  it has attempts (`attempts`: 5 when not written, at most 20); then it stays in the table as failed
  (`state` 2: 0 is ready, 1 running) with the reason in `last_error`, until somebody removes it.
- **"At least once" delivery.** A row taken by a program that dies halfway becomes ready again after 5
  minutes (`PspJobLockSeconds`) and the job runs again; the same if the job succeeded but the row could
  not be removed. A queued job must stand running twice (a letter may leave twice), and last less than 5
  minutes: beyond that, another fiber takes it again while it is still running.
- A row is taken by one only: the statement that marks it "running" touches it only if it is still ready.
  Several programs on the same database can therefore empty the same queue.
- **Mail in the queue**: `SendMailLater(recipient, subject, text)`, in controllers and jobs, is
  `SendMail` that does not wait for the relay. The letter becomes a row of the queue (job `psp.mail`, the
  engine's own: it is not declared), with the HTML, the reply address and the copies prepared before; it
  leaves a moment later, and if the relay does not answer it is tried eight times in a little over an
  hour, then it stays among the failed with the reason. It carries no attachments (`SendMail` sends
  those, also from a queued job of the site) and fits in 32 KB. The writer's mistakes (invalid address,
  mail not configured, no `<job-queue>`) come out at once, as for `SendMail`; whether the letter left is
  told by the logs, not by the controller. It may arrive twice. At shutdown the letters still in the
  queue stay there, and leave at the next start.
- At startup a site with `<job-queue>` stops if the two tables are missing from the database, saying
  which step creates them.
- With `--job-workers=0` the program enqueues and does not run: the rows wait for a program that runs
  the jobs.
- A trouble with the queue (the database does not answer, the table is missing) is an `error` line of
  `psp.jobs`, written once until it changes. A row of a job the site file no longer declares fails at
  once.
- `Enqueue` and `EnqueueLater` are names taken in the site's objects (`TPspBean`): a class that had a
  method of its own with that name hides it.
- **Failed rows** are seen and dealt with by the site, from a page of its own (the bottega:
  `/admin/lavori`), with the functions of `pspjobs.pas` on the request's data session:
  `PspQueuedJobs(Db(), state, howMany)` gives the rows (`TPspQueuedJob`; `PspJobSummary` says in a few
  words what a row carries: for a letter, recipient and subject), `PspQueueCount(Db(), state)` how many
  there are, `PspRequeueJob(Db(), id)` puts a failed one back in the queue with its attempts starting
  over, `PspDiscardJob(Db(), id)` removes it (both touch only a failed row). For the declared jobs
  `PspJobs().Snapshot()` gives runs, failures, last run, duration, next run and last error (`PspJobs()`
  is `nil` with jobs switched off; the numbers are this program's since its start).
- There is no: priority among jobs, a job asked only once per key, `SendMailLater` in pages without a
  controller; an automatic cleanup of failed rows (they stay until someone removes them).

Tried in the engine tests, with the time given by the test, on the four databases: asked and done, a
failure and then success, three failures and the row among the failed, a job asked for later, an
abandoned row that becomes ready again, a job that asks for another, a rolled back transaction, `Enqueue`
and `SendMailLater` from a controller, a queued letter sent, two programs on the same scheduled job (one
makes the run), a restarted program that picks up from the last run. Live in the bottega: the order
confirmation goes through the queue (also through a relay with TLS); with the jobs off a row stays, and
a second program on the same database sends it; a failed row removed from the page, and one put back in
the queue and picked up at once; the metrics and the `jobs` check on the status port. Not tried: two programs running together on the same
queue under load; two programs writing the first row of `psp_job_runs` together.
