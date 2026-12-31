# Blaise defects and how they are worked around

**English** · [Italiano](../../tecnico/blaise-difetti.md)

Part of [`TECHNICAL.md`](../TECHNICAL.md).

Found with v0.16.2 and reported to the maintainer of Blaise (`segnalazione/`: `SEGNALAZIONE.md`, in English, with
the programs that reproduce them; https://github.com/graemeg/blaise/issues/280). On 2026-12-18 the author
declared all nine of them fixed. With v0.17.0 (tried again on 2026-12-23) and with the commit pinned now (`742b5a5`, on 2026-12-30) the programs in `segnalazione/` no longer
reproduce them: memory steady at two lengths, `@Result` compiles, `deadline_crash` withstands 500,000 requests
with the deadlines. The workarounds for the memory leaks have been removed, each with its own measurement
([`HISTORY.md`](../../HISTORY.md)); the others are still in the code, and the list says which. The last defect in
the list is new, and has not been reported. The rules for those who write code are in [`BLAISE.md`](../../BLAISE.md).

- **Timeouts that made the program crash**: every wait with a deadline (`ReadTimeoutMs`,
  `WriteTimeoutMs`, and the accept loop of `TTcpServer`) started a helper fibre, and under load
  on several processors the program died there (`segnalazione/deadline_crash.pas`). Fixed: the timeouts
  are back in `psphttp` as an option (`--read-timeout`; `PspDefaultReadTimeoutMs` stays 0), tested with
  1.7 million requests. Whether to keep them always on is to be decided: they cost 2-3 MB and a long settling period. The accept loop remains our own (`TPspHttpListener`): with `TTcpServer.Serve`
  the server holds up but the pages go slower ([`HISTORY.md`](../../HISTORY.md), 2026-12-18); to be decided.
- **Compiler functions that did not release the returned text** (`ReadFile`, `DoubleToStr`,
  `ParamStr`, `GetCurrentDir`, `GetEnvironmentVariable`): fixed, workaround removed. `PspReadFile`
  (`psppaths.pas`) now calls `ReadFile` (the name stays: the whole engine uses it); static files go from 79,000 to
  116,000 requests per second and memory stays steady. Not touched: `DbEnvironment` of the `basedb` library
  (it reads the environment with `getenv`: it is another project) and the real numbers, which `pspnumber` writes
  digit by digit to get Free Pascal's digits, not because of the defect.
- **Memory for every fibre created**: 154 bytes that did not come back. Fixed (`segnalazione/fiber_leak`: 100,000
  fibres, memory steady). The connections' fibres are still reused: it costs less than creating them.
- **Waiting for another fibre** (`TFiberWaitGroup`) and **`TFiberMutex`**: with the page in a child
  fibre awaited by the connection's fibre, and the stores protected by `TFiberMutex`, under load the
  server had crashed and once had stopped accepting connections. Fixed according to the author; put back
  in a copy on 2026-12-18 they withstand 8 million requests, but the pages go 15 to 25% slower
  ([`HISTORY.md`](../../HISTORY.md)). **The workaround stays** (`TPspLock` on the system mutex, the page in the
  connection's fibre, `PulseFiber` which wakes the accept loop every 20 ms) until a decision is made. To
  wait for other fibres: `FiberSleep(1)`, not `FiberYield()` nor `FiberSleep(0)`.
- **`@Testo[i]` on a `const` parameter**: if the text has another owner it is released once
  too often. To pass a text to a C function: `Pointer(Testo)`.
- **`case Funzione(...) of` on a text** did not release the value: fixed, workaround removed (`pspmultipart.pas`).
- **`@Result` in a small function** called several times by another routine stops the compiler
  ("register promotion: address taken of promoted register"): the value goes through a local variable. The
  same with the address of a parameter or of a local variable.
- **`ListDirectory`** leaked memory at every call: fixed, workaround removed. The folder of uploaded files
  is read with it (`PspListUploads` in `pspupload.pas`): gone are the libc declarations and the offset of the name
  in `struct dirent`, which held only for 64-bit Linux.
- **`THttpFiberServer`** (we do not use it): with v0.16.2 it sent headers and body in two sends, with a 40 ms
  wait on persistent connections; it answered `keep-alive` to HTTP/1.0; it did not read the request body;
  memory grew at every connection. **All four fixed**, measured on 2026-12-19 with the pinned commit
  (`e23fa5c0`) and with the main branch (`41d4d504`): 0.025 ms per request on a persistent connection; to
  HTTP/1.0 it answers `Connection: close` and closes (`keep-alive` only if asked for); the body reaches the
  handler (tested with 19 bytes, 100,000 bytes, two `POST`s on the same connection); memory steady between
  6.2 and 6.8 MB over 600,000 connections. The same with the author's updated example (`1df5a4f`). Program
  and measurements in `~/.cache/psp/prova-http-41d4d504`.
- **Partial recompilation and `abstract` methods** (new: present since `22dca1fc`; with `c8999ceb` the program
  started all the same). A class that does not override an `abstract` method inherited from a class in another
  unit, when its unit is recompiled and that of the base class is not, asks the linker for the name
  of the method without a body: the program does not start ("symbol lookup error: undefined symbol"). A build from
  scratch is fine. It happened with `TPageObject` and `TPspBeanObject`, which leave `HasMember` and `Invoke`
  of `TPspHostObject` to their descendants: this is why those two methods have a body that raises an exception
  instead of `abstract`, and `build.sh` checks that no program is missing a name (if it happens: `./build.sh clean`
  and then `./build.sh`). Tested by changing the interface of eight units, one at a time: 200 tests each time.
  The minimal program (four files) was sent to the author on 2026-12-19, in the reply to issue 280; it is
  **still there** with the main branch of that day (`41d4d504`).
- **Memory blocks above 2 KB** (not reported): above 2048 bytes (`LARGE_THRESHOLD` in `runtime.mem.pas`)
  every block or text is a region of its own taken with `mmap`. There is a per-thread cache, but it misses in
  two cases: it looks only at the last block freed, and if that is smaller than the one asked for it throws
  it away (`munmap`) and takes a new one; and a block freed by a thread other than the one that took it (a
  fibre that has moved) does not enter the cache. In addition `TTcpConn.Read` takes a block at every read
  and copies it one byte at a time (`BytesToString`). Our workaround in `psphttp`: the request reader (20 KB
  `POST` from 15,500 to 62,000 per second). **On pages it weighs little**: one `mmap` and one `munmap` per
  request above 2 KB of HTML, 2-4% of the time.
- **Reference counting across threads** (not reported): under load the pages spend their time in
  `_AtomicAddInt32` and `_AtomicSubInt32` (texts and objects shared between requests, starting with the
  compiled tree) and, for objects, in the lock of `_WeakZeroSlots`. A 30 KB page does 1,345 requests per
  second with one thread and 5,990 with 24; the bottega home page 443 with one and 3,320 with 24.
  **With many threads the speed depends on where the linker puts `WeakMutex`**: the same source does 3,340 or
  2,370 per second depending on whether the address (`nm PROGRAMMA | grep " V WeakMutex"`) modulo 64 gives 48 or
  not, and the position changes with every change to the program. With 1 and 4 threads it does not matter. Two
  measurements can be compared only with the same position. **Measured with Blaise before v0.17.0**: since that
  version `WeakMutex` is gone (a striped table, and a program with no weak references takes no lock at all:
  creating and freeing an object costs 49 ns on one thread and 64 on sixteen, on 2026-12-25); the difference
  between two builds has not been measured again.
- **SQLite memory statistics: off**, switched off by the `basedb` library when the program starts
  (`sqlite3_config(SQLITE_CONFIG_MEMSTATUS, 0)`). With them on, every block SQLite takes or releases goes through
  one mutex, and that is where the threads were queuing: the bottega home page with 24 threads went
  from 1,030 to 1,680 requests per second (with 4 from 1,160 to 1,220, with one the same). `sqlite3_memory_used`
  answers 0 and a soft memory limit has no effect: the engine does not use them.
- **The class of a site object is found without building any text** (`TPspBeanRegistry.FindClass`): two
  dictionaries filled at start-up, by the name as written and by the name in lower case, then only read. Before,
  every lookup lower-cased the name of every registered class, and every new text is memory taken and
  released: the bottega home page went from 350 to 443 requests per second with one thread, from
  1,218 to 1,646 with 4, from 1,783 to 3,322 with 24.
- Inside a Blaise program `/proc/self/status` reads as empty: memory is measured from outside
  (`/usr/bin/time -f %M`, or `/proc/PID/status` with the program's PID). Blaise objects do not go through
  `malloc`: a preloaded tracer sees only the C libraries.

The dialect (strings counted from 0, `Pos` giving −1, missing names, things not to use) is in [`BLAISE.md`](../../BLAISE.md).
- **Names of an enumeration asked from a unit with a dot in its name** (found on 2026-12-30; **fixed in the Blaise we use now**, `742b5a5`: both programs print the right output; not reported. The workaround is gone (the generator no longer refuses a unit with a dot; two tests ask for the names from such a unit);
  programs in `~/.cache/psp/segnalazione-enum`): `TType.NameOf` and `TType.TryFromName` (ADR-0143) called
  from a unit such as `dot.user`: at the second call the compilation stops ("Undeclared function 'user_0'");
  with one call per function it compiles, but the names come out wrong and the program ends with a
  segmentation fault. The same unit without the dot (`dotuser`) gives the right values. With a Blaise older
  than that commit the names are asked only from units without a dot.
- **Names of an enumeration asked from two units** (found on 2026-12-31 with Blaise `742b5a5`, not reported;
  programs in `~/.cache/psp/prova-enumname`: `shades`, `firstuser`, `seconduser`, `both`): if two units ask for
  `TType.NameOf` of the same enumeration and the second does not use the first, the compilation stops at the
  second ("No matching overload for '__enumname.firstuser.n0' with 1 argument(s)"). In the bottega it happened to
  `summaryservice` (`adminordinicontroller` already asks for it). Workaround: the name written as a text
  (`'demo'`), or a single function, in a unit they all use, that asks for the name.
- **`Halt` from inside the fiber scheduler** (found on 2026-12-23, not reported): `Halt` releases the
  program's global variables and then calls `exit()`, which makes the thread free its memory, while the
  other scheduler threads are still running and polling the reactor. Now and then the server ended an
  orderly stop with a segmentation fault (exit 139) instead of 0: 6 stops out of 80 in one build, none
  out of 160 in the one before (it depends on how the linker lays the program out). Remedy: once the
  stop is done (sessions saved, logs written and closed) `psphttp` leaves with `_exit`, tearing
  nothing down: 100 stops out of 100 with exit 0. With Blaise 0.17.0 `Halt` gave 100 stops out of 100 too: not a proof that it is fixed (it depends on the
  layout), so the remedy stays.
