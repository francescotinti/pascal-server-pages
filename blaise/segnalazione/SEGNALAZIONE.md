# Blaise v0.16.2 and master — defects found while porting a web server

<!-- Bozza della segnalazione per chi mantiene Blaise (https://github.com/graemeg/blaise). È in inglese
     perché la legge chi mantiene il compilatore. Inviata il 2026-12-09 con l'OK dell'utente come issue 280;
     il programma del punto 7 è stato aggiunto dopo, con un commento alla issue. -->

**Context.** We ported Pascal Server Pages (an HTML-with-Pascal page server, about 20 000 lines, MIT)
from Free Pascal to Blaise: a page interpreter, an HTTP/1.1 layer on fibers, SQLite, PostgreSQL and
MySQL through C libraries, image resizing through libgd. The port passes 186 tests and answers
byte-for-byte like the Free Pascal version on some 200 compared requests. Blaise did the job; the
items below are what we had to work around on the way.

**Environment.** Everything was found on Blaise `v0.16.2` (commit `a25a5fce`, release tarball
`blaise-v0.16.2-linux-x86_64`), which is what the project was pinned to, and then re-run on `master`
at `c8999ceb` (2026-12-09, `v0.17.0-SNAPSHOT`), built from source with the v0.16.2 release binary.
PasBuild 1.11.1, Linux x86-64 (Fedora 44; CI on Ubuntu). Memory is measured from outside with
`/usr/bin/time -f "%M KB"` (peak resident size).

**How to run a reproduction.** Each `.pas` file in this folder is self-contained:

    blaise --source NAME.pas --output NAME
    /usr/bin/time -f "%M KB" ./NAME ARGUMENTS

The numbers quoted are from one idle machine (24 logical cores), each measurement run three times
with v0.16.2 on 2026-12-09 after recompiling every program; on `master` each was run twice and gave
the same figures within 1%.

**Already fixed on master** (thank you): `Format` now honours a precision on `%d` — it printed
`12,5` for `Format('%d,%.2d', [12, 5])` on v0.16.2, and prints `12,05` on `c8999ceb`
(`format_precision.pas`). It is left out of the list below.

Items 1–7 have a standalone program and still reproduce on `master` at `c8999ceb` (the program for
item 7 was added after the report was filed). Items 8–9 were seen only inside the server under load,
on v0.16.2; they have no minimal program yet and were not re-tested on `master`.

| # | Area | Summary | Reproduction |
|---|---|---|---|
| 1 | RTL | `DoubleToStr`, `ParamStr`, `GetCurrentDir`, `ReadFile`, `GetEnvironmentVariable` never release their result | `string_result_leak.pas` |
| 2 | Compiler | `case F(...) of` on a string leaks the string | `case_on_function_leak.pas` |
| 3 | Stdlib | `ListDirectory` leaks on every call | `list_directory_leak.pas` |
| 4 | Fibers | every spawned fiber costs about 154 bytes that are not returned after it ends | `fiber_leak.pas` |
| 5 | Compiler | `@Data[i]` on a `const` string parameter over-releases the string | `address_of_const_string.pas` |
| 6 | Compiler | `@Result` in a small function stops the compiler | `address_of_result.pas` |
| 7 | async.io | deadlines (`ReadTimeoutMs`, `WriteTimeoutMs`, `TTcpServer.Serve`) crash under load | `deadline_crash.pas` |
| 8 | Fibers | `TFiberWaitGroup` + `TFiberMutex` under load: one crash, one hang | none yet |
| 9 | Net.Http | `THttpFiberServer`: observations | none yet |

---

## 1. RTL functions that never release the string they return

`string_result_leak.pas MODE COUNT` — peak memory, three runs each (lowest–highest).

| Mode | Function | 100 000 calls | 1 000 000 calls | Lost per call |
|---|---|---|---|---|
| 0 | `IntToStr` (control) | 392 KB | 392–396 KB | 0 |
| 1 | `DoubleToStr` | 4 864–5 056 KB | 75 328 KB | 78 bytes |
| 2 | `ParamStr(0)` | 7 936 KB | 78 400 KB | 78 bytes |
| 3 | `GetCurrentDir` | 13 696–14 272 KB | 140 224–140 992 KB | 141 bytes |
| 4 | `ReadFile('/etc/hostname')` | 4 288–4 480 KB | 45 568–46 144 KB | 47 bytes |
| 5 | `GetEnvironmentVariable('HOME')` | 7 936 KB | 78 016–78 400 KB | 78 bytes |
| 6 | `Format` (control) | 392 KB | 392 KB | 0 |

The loss grows with the size of the returned text (with `ReadFile`, with the file). In an earlier
round we tried 23 functions with the same method; the other ones (`IntToStr`, `Copy`, `UpperCase`,
`Trim`, `ExtractFileName`, `ChangeFileExt`, `Format`, `ReplaceAll`, `DupeString`, …) were flat.
Workarounds: `Format('%.15g')` for reals, `open`/`read` from libc for files, `getenv` from libc for
the environment.

## 2. `case F(...) of` on a string does not release the string

`case_on_function_leak.pas MODE COUNT` — three runs each.

| Mode | Code | 100 000 | 1 000 000 | Lost per iteration |
|---|---|---|---|---|
| 0 | `case Pick(Step) of 'a': …` | 7 932 KB | 78 012–78 396 KB | 78 bytes |
| 1 | `Text := Pick(Step); case Text of 'a': …` | 392 KB | 392 KB | 0 |

## 3. `ListDirectory` leaks on every call

`list_directory_leak.pas COUNT FOLDER` — three runs each, folders of empty files.

| Files in the folder | Fewer calls | More calls | Lost per call |
|---|---|---|---|
| 1 | 10 000: 1 216–1 408 KB | 100 000: 12 352 KB | about 124 bytes |
| 20 | 10 000: 3 136 KB | 100 000: 30 784–31 168 KB | about 310 bytes |
| 200 | 1 000: 11 776 KB | 10 000: 120 064–120 448 KB | about 12 000 bytes |

Workaround: `opendir`/`readdir` from libc.

## 4. Memory per spawned fiber is not returned after the fiber has ended

`fiber_leak.pas MODE COUNT` — a parent fiber spawns 100 empty children, sleeps until all of them
have ended, and repeats; at most 100 children are alive at any time. `RunSchedulerMC(1)`. The
program prints how many children ran to their end (all of them, in every run below).

| Mode | 100 000 fibers | 600 000 fibers | 1 200 000 fibers |
|---|---|---|---|
| 0, the parent only sleeps (control) | 392 KB | 392 KB | — |
| 1, spawns and waits | 16 508–16 860 KB | 93 664–94 220 KB | 186 260 KB |

That is about 154 bytes per fiber, linear. It matches what we saw in the server with one fiber per
connection (about 170 bytes per connection). A likely cause, from reading `async.fibers.pas`: every
task is added to `GAllTasks` (`McRegisterTask`) and that list is cleared only when the scheduler
stops, so a long-running server keeps one `TFiberTask` per fiber ever spawned. We did not verify
that this accounts for all of it. Workaround: a fixed set of fibers, reused.

Seen while writing this program, not measured further: if the parent waits with `FiberYield()` (or
`FiberSleep(0)`) in a loop instead of `FiberSleep(1)`, the spawned children never run and the
program does not end, with one worker.

## 5. `@Data[i]` on a `const` string parameter over-releases the string

`address_of_const_string.pas N` — a procedure with a `const Data: string` parameter takes
`@Data[Offset]`; the caller passes a string that has another owner (a field of an object) and calls
it `N` times.

| `N` | Result, five runs each |
|---|---|
| 1, 2 | segmentation fault at the end (exit 139), every time; the two `WriteLn` lines are printed first |
| 3, 5, 10, 50 | ends normally (exit 0), every time |

The dependence on `N` fits a reference count that goes wrong rather than a plain crash. In the server
it showed up as a crash much later, in unrelated code. Workaround: `Pointer(Data)` to pass a string
to a C function.

## 6. `@Result` in a small function stops the compiler

`address_of_result.pas` does not compile:

    Code generation error: register promotion: address taken of promoted register in TThing_Create: 	leaq %rbx, %rax

The function is `GetPointer` (two lines, `c_memcpy(@Result, …, 8)`), called in a loop from a
constructor. `GetPointerOk` in the same file, which copies through a local variable, compiles when
used instead. We hit the same message again with the address of a parameter and of a local variable
in a bigger routine; we did not separate those two cases.

## 7. Deadlines crash the program under load

Every wait with a deadline (`ReadTimeoutMs`, `WriteTimeoutMs`, and the accept loop of
`TTcpServer.Serve`, which uses a 50 ms one) starts a helper fiber (`async.io.DeadlineHelper`). With
`RunSchedulerMC` on several cores and `ab -c 20` against our server, the process died repeatedly
with a segmentation fault inside that helper (a jump to an invalid address). Removing our own read
timeouts was not enough: it stopped only when we also replaced `TTcpServer.Serve` with an accept loop
without a deadline (`FiberAccept`). After that: 1 200 000 requests, no crash.

Standalone program, added after filing: `deadline_crash.pas PORT READ_TIMEOUT_MS`, a `TTcpServer` whose
handler sets `ReadTimeoutMs` and `WriteTimeoutMs`, reads the request lines and answers; load with
`ab -q -n 100000 -c 20`, repeated. With a 2000 ms deadline: segmentation fault within 300 000
requests on v0.16.2 (2 runs out of 2) and in 1 run out of 2 on `master` (the other served 500 000).
With deadline 0: 300 000 requests, no crash, on both.

Consequence for us: the server has no timeout on idle connections and must sit behind a proxy. This
is the item we would most like to see fixed.

## 8. `TFiberWaitGroup` and `TFiberMutex` under load (no standalone program yet)

With the page running in a child fiber awaited through `TFiberWaitGroup`, and shared stores guarded by
`TFiberMutex` — a use the library comments allow — under load we saw one segmentation fault (reading
a request object that had already been released) and one hang (all scheduler threads asleep, four
connections waiting in the listen queue, the listening descriptor still registered in epoll). We did
not isolate the cause. Running the page in the connection's own fiber and using an operating-system
mutex made both disappear (more than a million requests since).

## 9. `THttpFiberServer` — observations (we do not use it)

- headers and body are sent with two writes: about 40 ms of delay per request on keep-alive
  connections (it looks like Nagle meeting delayed ACK; our own layer sends one write and has no delay);
- `Connection: keep-alive` is answered to HTTP/1.0 clients that did not ask for it;
- the request body is not read;
- memory grows with every connection (item 4).
