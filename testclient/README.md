# testclient

Live tests for a web site, written in Pascal (Blaise): the compiled program is started on a free port
and asked over HTTP what a visitor would ask. Closer to Spring's `TestRestTemplate` on a random port
than to `MockMvc`: nothing is simulated, the program under test is the one that will be deployed.

    procedure TNotesLiveTests.FromTheEmptyListToTheDeletedNote;
    var
      Site: TTestSite;
      Browser: TTestBrowser;
      Page: TTestResponse;
    begin
      Site := Self.NewSite(ProgramFolder() + '/scheletro');
      Site.Option('--root=' + ExtractFileDir(ProgramFolder()) + '/www');
      Site.Option('--db=scheletro=' + Self.NewFolder('base') + '/base.sqlite');
      Self.StartSite(Site, '/stile.css');
      Browser := Self.NewBrowser(Site);

      Self.Check('home: the list is empty');
      Page := Browser.Get('/').ExpectStatus(200).ExpectText('No notes yet');

      Self.Check('a form without the token: 403');
      Browser.Post('/', ['title=Intruder']).ExpectStatus(403);

      Browser.Token := Page.FormToken();
      Self.Check('a saved note: on to its page');
      Browser.Post('/', ['title=Milk & bread']).ExpectRedirect(302, '/note/1');

      Self.Done();
    end;

- `TLiveTestCase` (unit `testclient`) is a `TTestCase` of `blaise.testing`. `Check('title')` opens a
  check; a failed expectation fails that check and the test, but the checks after it still run. Every
  check prints `ok   title` or `FAIL title` with what was expected and what came instead. The sites
  are stopped (SIGTERM) and the work folders removed when the method ends, however it ends.
  `NewFolder` gives a work folder; `NewMemoryFolder` one on a memory disk (`/dev/shm`), for the
  database of a load test that a slow disk would otherwise decide.
- `TTestSite` (`testclient.site`): the program, its options and environment, a free port (`UsePort` to
  start again where another was), `WaitExit` for one that ends by itself, `CommandOutput` for a command; its output
  in a file (`Output`), `Stop` with the exit status; `Signal('HUP')`, `Pid`, and `MemoryKb` (what
  the program holds right now, from `/proc`).
- `TTestConnection` (`testclient.http`): a connection kept open, for a request sent long after the
  connection was made (`Ask(Request, TimeoutMs)` sends it as written and reads one answer).
- `TTestBrowser` (`testclient.browser`): keeps cookies, `Get`, `Head`, `Post` (a form), `Press` (a
  form with no fields), `Upload` (multipart, one file; `UploadFile` when the file is the only field), `Send` (any method and body), `WithHeader` (for
  the next request only), `Follow`, `GetFollowing`. Redirects are not followed unless asked. The path goes out as
  written (`/../file` is not tidied up).
- `testclient.load`: many visitors at once. A `TLoadTask` says what visitor number N does
  (`Run(Index)`, with a browser of its own: `TTestBrowser.Create(Port, nil)`, or `Twin()` of another
  for the same cookies) and keeps what it saw in a place of its own; `RunParallel(Task, Count,
  Parallel)` runs them on a few threads and waits, `StartParallel` starts them and returns at once
  (a request still under way while the program is told to stop). The checks are made afterwards, by
  the thread of the test: the log is not for several threads.
- `testclient.text`: what a shell script did with grep, sed and sort: `HasMatch`, `FirstMatch`, `AllMatches`
  (regular expressions, `^` and `$` per line), `Replaced`, `ReplacedOnceALine` (`sed s/…/…/` without its `g`),
  `LinesOf`, `SortedLines` (byte order), `AllBetween`, `TextFrom`, `Joined`, `HtmlDecoded`.
- `testclient.curl`: a request written with the options of a curl command line, for tests that were shell
  scripts and must keep sending what curl sent: `ParseCurl(['-d', 'a=1', '-H', 'X-Name: value'])` gives a
  `TCurlRequest`, `CurlSend(Browser, Path, Request)` sends it with the cookies of the browser. It knows `-d`,
  `--data-binary`, `--data-urlencode`, `-F` (fields and files, with `;type=` and `;filename=`, and the type
  curl guesses from the name), `-H`, `-X`, `-I`, `-o`; any other option is refused by name.
- `testclient.snapshot`: recorded answers. `TSnapshots.Create(Folder, Recording)`; `Matches(Name, Text)`
  compares the text, byte for byte, with the file of that name (or writes it, when recording);
  `Replace(Actual, Stable)` first swaps what changes from run to run (a work folder, a port) for a fixed
  word; `Difference` says the first line that differs. A program that uses it decides by itself when to
  record (an environment variable).
- `TTestResponse` (`testclient.http`): `Status`, `Body`, every header line (`HeaderAt`, `HeaderCount`),
  `Location`, `Count`, `Between`, `FormToken`, and the expectations `ExpectStatus`, `ExpectText`,
  `ExpectNoText`, `ExpectCount`, `ExpectBody`, `ExpectHeader`, `ExpectNoHeader`, `ExpectRedirect`.

## Running

The test program of a site ends with `Halt(RunLiveTests())`. It runs the tests **only with
`LIVETEST=1`** in the environment: without it it says that they were skipped and exits with 0, so the
program can live among the tests `pasbuild test` runs without starting servers at every build. Whoever
runs the live tests must therefore check that they ran: the last line is `ALL OK (N checks)`, and with
`LIVETEST=1` a run without a single check fails. Work folders go under `$LIVETEST_WORK`, or what
`SetWorkRoot` says, or `~/.cache/livetest`; `LIVETEST_KEEP=1` keeps them.

## Limits

- Plain HTTP to 127.0.0.1, one connection per request (`Connection: close`).
- Cookies are kept by name only: path, domain and expiry dates are not looked at (a cookie is dropped
  when it comes back empty, with `Max-Age=0` or with an expiry in 1970).
- No JavaScript, no HTML parsing: the expectations look for text.

Its own tests (`pasbuild test -m testclient`, 22) use a small HTTP server inside the test program.
