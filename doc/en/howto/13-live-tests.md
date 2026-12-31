# How to test the site live

**English** · [Italiano](../../howto/13-prove-dal-vivo.md)

At the end the site has a test program that starts the compiled program on a free port, asks it over HTTP
what a visitor would ask (with cookies and forms) and says expected and actual, check by check.

## In Spring

This is an integration test with `TestRestTemplate` on a random port (`@SpringBootTest` with
`webEnvironment = RANDOM_PORT`), rather than `MockMvc`: nothing is simulated, the program under test is the
one that will be deployed. The difference: there is no context loaded inside the test; the site is another
process, and the test sees it only from outside (HTTP answers, what it writes, its database).

## The steps

1. **Give the module of the site the library and the test program.** `testclient` is a module of the
   repository; the test program is always called `TestRunner`. From `examples/starter/project.xml`:

   ```xml
   <moduleDependencies>
     <module>../../motore</module>
     <module>../../testclient</module>
   </moduleDependencies>

   <test>
     <framework>blaise</framework>
     <testSource>testrunner.pas</testSource>
   </test>
   ```

2. **Write the test program.** It lists the units of the tests and ends with `Halt(RunLiveTests())`. From
   `examples/starter/src/test/pascal/testrunner.pas`:

   ```pascal
   program TestRunner;
   uses
     blaise.testing,
     testclient,
     starter.livetests;
   begin
     Halt(RunLiveTests());
   end.
   ```

3. **Write the test: start the site, open the checks, close with `Done`.** The class derives from
   `TLiveTestCase` (unit `testclient`), which is a `TTestCase` of `blaise.testing`. From
   `examples/starter/src/test/pascal/starter.livetests.pas`:

   ```pascal
   procedure TStarterLiveTests.ThePageAndTheController;
   { … }
     SiteFolder := ExtractFileDir(ProgramFolder());
     Site := Self.NewSite(ProgramFolder() + '/starter');
     Site.Option('--root=' + SiteFolder + '/www');
     Site.Option('--context=' + SiteFolder + '/context.xml');
     Site.Option('--quiet');
     Self.StartSite(Site, '/');
     Browser := Self.NewBrowser(Site);
     Self.Check('la pagina: saluta il mondo');
     Browser.Get('/').ExpectStatus(200).ExpectText('<h1>Hello World!</h1>');
   { … }
     Self.Done();
   end;
   initialization
     SetWorkRoot(GetEnvironmentVariable('HOME') + '/.cache/psp/starter');
     RegisterTest(TStarterLiveTests);
   ```

   `NewSite` takes the compiled program (`ProgramFolder()` is `target/`, where `TestRunner` also lives),
   `Option` adds a command-line option, `StartSite` starts it on a free port and waits until it answers at
   the given address. `Check('title')` opens a check: a failed expectation fails it, but the checks after it
   still run. The site is stopped and the work folders removed when the method ends, however it ends.

4. **Use the test browser for cookies and forms.** `TTestBrowser` keeps cookies; `Post` sends a form
   (`field=value` pairs), `Press` a form with no fields; redirects are not followed unless asked. The
   database is a new file in a work folder. From
   `examples/scheletro/src/test/pascal/scheletro.livetests.pas`:

   ```pascal
     Site.Option('--db=scheletro=' + Self.NewFolder('base') + '/base.sqlite');
   { … }
     Page := Browser.Get('/').ExpectText('Ancora nessun appunto');
   { … }
     Self.Check('modulo senza token: 403');
     Browser.Post('/', ['titolo=Intruso']).ExpectStatus(403);
     Browser.Token := Page.FormToken();
   { … }
     Self.Check('appunto salvato: si va alla sua pagina');
     Browser.Post('/', ['titolo=Latte & <pane>', 'testo=Domani mattina']).ExpectRedirect(302, '/nota/1');
   { … }
     Self.Check('appunto tolto');
     Browser.Press('/nota/1').ExpectRedirect(302, '/');
   ```

   Expectations are chained on the response (`TTestResponse`): `ExpectStatus`, `ExpectText`,
   `ExpectNoText`, `ExpectCount`, `ExpectBody`, `ExpectHeader`, `ExpectNoHeader`, `ExpectRedirect`. They look
   for text: there is no HTML parsing and no JavaScript.

5. **For an API: any method, body and header.** `Send` sends method, type and body; `WithHeader` holds for
   the next request only. From the `Api` function of
   `examples/bottega/src/test/pascal/bottega.livetests.pas`:

   ```pascal
     Client := Self.Stranger();
     if Token <> '' then
       Client.WithHeader('Authorization', 'Bearer ' + Token);
     if Json <> '' then
       Result := Client.Send(Method, Path, 'application/json', Json)
   ```

   The same file also has a command that ends by itself (`--migrate-status`: `Command.Start()`,
   `WaitExit`, `Output`), a restart on the same port (`UsePort`) and environment variables (`Environment`).

6. **Write down the count of checks.** The test program really runs only with `LIVETEST=1`: without it, it
   says the tests were skipped and exits with 0. That is why `tools/livetest.sh PROGRAM N` runs it: it sets
   the variable and demands the last line `ALL OK (N checks)`. From `pasbuild-plugins.properties`:

   ```
   livetest.scheletro = tools/livetest.sh examples/scheletro/target/TestRunner 10
   livetest.starter = tools/livetest.sh examples/starter/target/TestRunner 5
   ```

   `./build.sh livetest -m starter` runs that line. A new check changes the number there.

7. **Recorded answers, briefly.** Another way of testing is to compare every answer, byte for byte, with a
   recorded file: `testclient.snapshot` does it (`TSnapshots`: `Matches`, `Replace` for what changes from
   run to run). In the repository these are the tests of `pspd/src/test/pascal/server.snapshots.pas`, with
   the expected files in `tests/attese`: `./build.sh snapshot` compares them, `./build.sh snapshot -p
   record` rewrites them, and then `git diff tests/attese` is read line by line.

## Trying it

    ./build.sh                              # also compiles target/TestRunner
    ./build.sh livetest -m starter          # expected last line: ALL OK (5 checks)
    tools/livetest.sh examples/starter/target/TestRunner 5

`./build.sh livetest` does not compile: it tests what is in `target/`. Every check prints `ok   title` or
`FAIL title` with what was expected and what came instead; the last line is `ALL OK (5 checks)`. The work
folders are where `SetWorkRoot` says and disappear when the test ends; `LIVETEST_KEEP=1` keeps them.

## Typical errors

- Running `target/TestRunner` by itself and reading exit status 0 as "it passes": without `LIVETEST=1` the
  tests are skipped. Run it with `tools/livetest.sh PROGRAM N`.
- A check added or removed without changing the number: «ERRORE: attesa l'ultima riga «ALL OK (N
  checks)», trovata «…»».
- A new test unit without `initialization RegisterTest(TClass);` at the bottom, or without its name in
  `testrunner.pas`: the count does not change and nobody warns.
- An empty open array (`Post('/x', [])`) does not compile ("Expression has no value type"): for a form
  with no fields there is `Press`, for a file alone `UploadFile`.
- Looking for a header in the text of a response: `Content-Type` is also found inside
  `X-Content-Type-Options`. For headers there is `ExpectHeader`.

## To learn more

- [01-new-site.md](01-new-site.md): the new site, which is born with its live tests.
- [../../../testclient/README.md](../../../testclient/README.md): all the classes of the library, the
  limits, load tests (`testclient.load`).
- [../technical/testing.md](../technical/testing.md): who uses the library in the repository, the database
  test servers.
- [../TECHNICAL.md](../TECHNICAL.md): the `livetest` and `snapshot` commands and their counts.
