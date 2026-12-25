unit testclient.tests;

interface

uses
  blaise.testing, SysUtils, StrUtils, Generics.Collections, testclient.checks, testclient.http,
  IO.Files, testclient.browser, testclient.site, testclient.text, testclient.fakeserver, testclient.load,
  testclient.curl, testclient.snapshot;

type
  TTestClientTests = class(TTestCase)
  private
    function Answer(const Head, Body: string): TTestResponse;
  published
    procedure AnAnswerKeepsEveryHeaderLine;
    procedure AChunkedBodyIsPutTogether;
    procedure ABodyWithoutLengthIsWhatFollows;
    procedure WhatIsNotHttpIsAProblem;
    procedure LocationBecomesAPathOfTheSite;
    procedure CountBetweenAndFormToken;
    procedure PatternsAndPiecesOfAText;
    procedure AFormIsEncodedLikeABrowserDoes;
    procedure AMultipartBodyHasFieldsAndTheFile;
    procedure TheLogCountsChecksAndKeepsGoing;
    procedure ExpectationsSayWhatCameInstead;
    procedure TheRequestGoesOutAsWritten;
    procedure CookiesComeBackAndGoAway;
    procedure AFormCarriesTheTokenAndAHeaderLastsOneRequest;
    procedure ASilentOrAbsentServerIsAProblemNotAnException;
    procedure AKeptConnectionAsksLater;
    procedure AProgramIsStartedAndStopped;
    procedure AProgramThatEndsByItselfAndACommand;
    procedure ManyVisitorsAtOnceAndASignal;
    procedure LinesReplacedAndSorted;
    procedure CurlOptionsBecomeARequest;
    procedure ARecordedAnswerIsComparedOrWritten;
  end;

  { Counts how many times each visitor ran; the third one fails. }
  TCountingTask = class(TLoadTask)
  public
    Times: array[0..39] of Int;
    procedure Run(Index: Int); override;
  end;

implementation

const
  Line = #13#10;

function TTestClientTests.Answer(const Head, Body: string): TTestResponse;
begin
  Result := ParseResponse(Head + Line + Line + Body, False);
  Result.Method := 'GET';
  Result.Path := '/shop/cart';
  Result.Log := TCheckLog.Create();
  Result.Log.Quiet := True;
end;

procedure TTestClientTests.AnAnswerKeepsEveryHeaderLine;
var
  Response: TTestResponse;
begin
  Response := Self.Answer('HTTP/1.1 404 Not Found' + Line + 'Content-Type: text/html; charset=utf-8' + Line
    + 'Set-Cookie: session=abc; Path=/; HttpOnly' + Line + 'set-cookie: csrf=def; Path=/' + Line
    + 'Content-Length: 5', 'hellothis is not part of it');
  AssertEquals('', Response.Problem);
  AssertEquals(404, Response.Status);
  AssertEquals('Not Found', Response.Reason);
  AssertEquals('hello', Response.Body);
  AssertEquals('text/html; charset=utf-8', Response.Header('content-type'));
  AssertEquals(2, Response.HeaderCount('Set-Cookie'));
  AssertEquals('session=abc; Path=/; HttpOnly', Response.HeaderAt('SET-COOKIE', 0));
  AssertEquals('csrf=def; Path=/', Response.HeaderAt('Set-Cookie', 1));
  AssertEquals('', Response.HeaderAt('Set-Cookie', 2));
  AssertEquals('', Response.Header('Location'));
end;

procedure TTestClientTests.AChunkedBodyIsPutTogether;
var
  Response: TTestResponse;
begin
  Response := Self.Answer('HTTP/1.1 200 OK' + Line + 'Transfer-Encoding: chunked',
    '5' + Line + 'hello' + Line + 'b' + Line + ', big world' + Line + '0' + Line + Line);
  AssertEquals('hello, big world', Response.Body);
  AssertEquals('a head only has no body', '', ParseResponse('HTTP/1.1 200 OK' + Line + 'Content-Length: 9'
    + Line + Line, True).Body);
end;

procedure TTestClientTests.ABodyWithoutLengthIsWhatFollows;
begin
  AssertEquals('all of it', Self.Answer('HTTP/1.0 200 OK' + Line + 'Server: old', 'all of it').Body);
end;

procedure TTestClientTests.WhatIsNotHttpIsAProblem;
var
  Response: TTestResponse;
begin
  Response := ParseResponse('220 mail.example.org ESMTP' + Line, False);
  AssertEquals(0, Response.Status);
  AssertTrue(Pos('not an HTTP answer', Response.Problem) >= 0);
  Response.Log := TCheckLog.Create();
  Response.Log.Quiet := True;
  Response.Log.Check('a page');
  Response.ExpectStatus(200).ExpectText('welcome');
  AssertEquals('a page', Response.Log.Finish());
end;

procedure TTestClientTests.LocationBecomesAPathOfTheSite;
begin
  AssertEquals('/note/1', Self.Answer('HTTP/1.1 302 Found' + Line + 'Location: http://127.0.0.1:8195/note/1', '').Location());
  AssertEquals('/', Self.Answer('HTTP/1.1 302 Found' + Line + 'Location: http://localhost:8195', '').Location());
  AssertEquals('/note/1?saved=1', Self.Answer('HTTP/1.1 302 Found' + Line + 'Location: /note/1?saved=1', '').Location());
  AssertEquals('relative to the folder of the page asked', '/shop/checkout',
    Self.Answer('HTTP/1.1 302 Found' + Line + 'Location: checkout', '').Location());
  AssertEquals('another site stays whole', 'https://accounts.example.org/authorize?x=1',
    Self.Answer('HTTP/1.1 302 Found' + Line + 'Location: https://accounts.example.org/authorize?x=1', '').Location());
  AssertEquals('', Self.Answer('HTTP/1.1 200 OK', '').Location());
end;

procedure TTestClientTests.CountBetweenAndFormToken;
var
  Response: TTestResponse;
begin
  Response := Self.Answer('HTTP/1.1 200 OK', '<li>one</li><li>two</li><li>three</li>'
    + '<form><input type="hidden" name="token" value="0a1b2c"><input name="title" value="x"></form>');
  AssertEquals(3, Response.Count('<li>'));
  AssertEquals(0, Response.Count('<td>'));
  AssertEquals('occurrences do not overlap', 2, Self.Answer('HTTP/1.1 200 OK', 'aaaa').Count('aa'));
  AssertEquals('two', Response.Between('one</li><li>', '</li>'));
  AssertEquals('', Response.Between('<li>four', '</li>'));
  AssertEquals('', Response.Between('<li>', '</ul>'));
  AssertEquals('0a1b2c', Response.FormToken());
  AssertTrue(Response.Contains('three'));
  AssertEquals(2, CountIn('<tr><td></td></tr><tr></tr>', '<tr>'));
  AssertEquals('b', TextBetween('a[b]c[d]', '[', ']'));
  AssertFalse(Response.Contains('four'));
end;

procedure TTestClientTests.PatternsAndPiecesOfAText;
const
  Log = 'INFO site.TOrders [0a1b2c3d-00000001] order BT2026-7 received: card' + #10
    + 'WARN site.TMail [0a1b2c3d-00000002] the letter did not leave' + #10;
var
  Prices: TList<string>;
begin
  AssertTrue(HasMatch(Log, '^INFO site\.TOrders \[[0-9a-f]{8}-[0-9a-f]{8}\] order BT[A-Z0-9-]+ received: [a-z]+$'));
  AssertFalse('a line is matched from its start to its end', HasMatch(Log, '^site\.TOrders'));
  AssertTrue('the second line starts a line too', HasMatch(Log, '^WARN .* leave$'));
  AssertFalse(HasMatch(Log, 'warn'));
  AssertTrue(HasMatchNoCase(Log, 'warn SITE'));
  AssertEquals('BT2026-7', FirstMatch(Log, 'BT[0-9]+-[0-9]+'));
  AssertEquals('', FirstMatch(Log, 'EM[0-9]+'));
  Prices := AllMatches('<td>12,50 €</td><td>x</td><td>7,00 €</td>', '[0-9]*,[0-9][0-9] €</td>');
  AssertEquals(2, Prices.Count);
  AssertEquals('7,00 €</td>', Prices[1]);
  AssertEquals('a/b c/d ', Joined(AllBetween('<a href="a/b">x</a><a href="c/d">y</a><a href="cut', 'href="', '"'), ' '));
  AssertEquals(0, AllBetween('nothing here', 'href="', '"').Count);
  AssertEquals('<ul class="seen">x</ul>', TextFrom('<p>before</p><ul class="seen">x</ul>', '<ul class="seen"'));
  AssertEquals('', TextFrom('<p>before</p>', '<ul'));
end;

procedure TTestClientTests.AFormIsEncodedLikeABrowserDoes;
var
  Fields: TList<string>;
begin
  AssertEquals('Latte+%26+%3Cpane%3E', FormEncode('Latte & <pane>'));
  AssertEquals('a-b_c.d~e', FormEncode('a-b_c.d~e'));
  AssertEquals('caff%C3%A8', FormEncode('caffè'));
  AssertEquals('%0D%0A%25', FormEncode(#13#10 + '%'));
  Fields := TList<string>.Create();
  Fields.Add('title=Milk & bread');
  Fields.Add('formula=a=b');
  Fields.Add('empty=');
  Fields.Add('bare');
  AssertEquals('title=Milk+%26+bread&formula=a%3Db&empty=&bare=', FormBody(Fields));
end;

procedure TTestClientTests.AMultipartBodyHasFieldsAndTheFile;
var
  Fields: TList<string>;
begin
  Fields := TList<string>.Create();
  Fields.Add('title=A photo');
  AssertEquals('--edge' + Line + 'Content-Disposition: form-data; name="title"' + Line + Line + 'A photo' + Line
    + '--edge' + Line + 'Content-Disposition: form-data; name="photo"; filename="sea.jpg"' + Line
    + 'Content-Type: image/jpeg' + Line + Line + #255#216 + 'bytes' + Line + '--edge--' + Line,
    MultipartBody(Fields, 'photo', 'sea.jpg', 'image/jpeg', #255#216 + 'bytes', 'edge'));
end;

procedure TTestClientTests.TheLogCountsChecksAndKeepsGoing;
var
  Log: TCheckLog;
  Before, FailedBefore: Int;
begin
  Before := TotalChecks();
  FailedBefore := TotalFailedChecks();
  Log := TCheckLog.Create();
  Log.Quiet := True;
  AssertEquals('nothing checked, nothing failed', '', Log.Finish());
  Log.Check('first');
  Log.Check('second');
  Log.Fail('expected this, got that');
  Log.Fail('and this too');
  Log.Check('third');
  AssertEquals(2, Log.Count);
  AssertEquals('second', Log.Finish());
  AssertEquals(3, Log.Count);
  AssertEquals(1, Log.Failed);
  AssertEquals(Before + 3, TotalChecks());
  AssertEquals(FailedBefore + 1, TotalFailedChecks());
  Log := TCheckLog.Create();
  Log.Quiet := True;
  Log.Fail('before any check');
  AssertEquals('(outside any check)', Log.Finish());
  AssertEquals('one line\nand anothe… (31 bytes)', ShortText('one line' + #13#10 + 'and another, cut here', 20));
end;

procedure TTestClientTests.ExpectationsSayWhatCameInstead;
var
  Response: TTestResponse;
begin
  Response := Self.Answer('HTTP/1.1 302 Found' + Line + 'Location: /note/1' + Line + 'Cache-Control: no-store',
    '<p>Saved</p><p>Saved</p>');
  Response.Log.Check('all right');
  Response.ExpectStatus(302).ExpectText('Saved').ExpectNoText('Error').ExpectCount('<p>', 2)
    .ExpectHeader('cache-control', 'NO-STORE').ExpectNoHeader('Set-Cookie').ExpectRedirect(302, '/note/1')
    .ExpectBody('<p>Saved</p><p>Saved</p>');
  Response.Log.Check('wrong status');
  Response.ExpectStatus(200);
  Response.Log.Check('missing text');
  Response.ExpectText('Deleted');
  Response.Log.Check('unwanted text');
  Response.ExpectNoText('Saved');
  Response.Log.Check('wrong count');
  Response.ExpectCount('<p>', 3);
  Response.Log.Check('wrong header');
  Response.ExpectHeader('Cache-Control', 'public');
  Response.Log.Check('missing header');
  Response.ExpectHeader('ETag', '"');
  Response.Log.Check('unwanted header');
  Response.ExpectNoHeader('Location');
  Response.Log.Check('wrong place');
  Response.ExpectRedirect(302, '/note/2');
  Response.Log.Check('wrong kind of redirect');
  Response.ExpectRedirect(301, '/note/1');
  Response.Log.Check('wrong body');
  Response.ExpectBody('<p>Saved</p>');
  AssertEquals('wrong status' + #10 + 'missing text' + #10 + 'unwanted text' + #10 + 'wrong count' + #10
    + 'wrong header' + #10 + 'missing header' + #10 + 'unwanted header' + #10 + 'wrong place' + #10
    + 'wrong kind of redirect' + #10 + 'wrong body', Response.Log.Finish());
  AssertEquals(11, Response.Log.Count);
end;

procedure TTestClientTests.TheRequestGoesOutAsWritten;
var
  Server: TFakeHttp;
  Browser: TTestBrowser;
  Response: TTestResponse;
begin
  Server := TFakeHttp.Create();
  Server.Start();
  try
    Browser := TTestBrowser.Create(Server.Port, nil);
    Server.Answer := 'HTTP/1.1 200 OK' + Line + 'Content-Type: text/plain' + Line + 'Content-Length: 5' + Line + Line + 'hello';
    Response := Browser.Get('/../README.md?a=1&b=%20');
    AssertEquals('', Response.Problem);
    AssertEquals(200, Response.Status);
    AssertEquals('hello', Response.Body);
    AssertEquals('GET', Response.Method);
    AssertTrue('the path is not tidied up', StartsStr('GET /../README.md?a=1&b=%20 HTTP/1.1' + Line, Server.Last()));
    AssertTrue(Pos(Line + 'Host: 127.0.0.1:' + IntToStr(Server.Port) + Line, Server.Last()) >= 0);
    AssertTrue(Pos(Line + 'Connection: close' + Line, Server.Last()) >= 0);
    AssertTrue('no cookies yet', Pos('Cookie:', Server.Last()) < 0);
    Browser.Get('without-a-slash');
    AssertTrue(StartsStr('GET /without-a-slash HTTP/1.1', Server.Last()));
    Response := Browser.Head('/page');
    AssertTrue(StartsStr('HEAD /page HTTP/1.1', Server.Last()));
    AssertEquals('a HEAD has no body, whatever follows', '', Response.Body);
    Browser.Send('PUT', '/api/products/7', 'application/json', '{"price": 12}');
    AssertTrue(StartsStr('PUT /api/products/7 HTTP/1.1', Server.Last()));
    AssertTrue(Pos(Line + 'Content-Type: application/json' + Line, Server.Last()) >= 0);
    AssertTrue(Pos(Line + 'Content-Length: 13' + Line, Server.Last()) >= 0);
    AssertTrue(EndsStr(Line + Line + '{"price": 12}', Server.Last()));
    AssertEquals('http://127.0.0.1:' + IntToStr(Server.Port) + '/a/b', Browser.Address('a/b'));
    AssertEquals(4, Server.Requests.Count);
  finally
    Server.Finish();
  end;
end;

procedure TTestClientTests.CookiesComeBackAndGoAway;
var
  Server: TFakeHttp;
  Browser: TTestBrowser;
begin
  Server := TFakeHttp.Create();
  Server.Start();
  try
    Browser := TTestBrowser.Create(Server.Port, nil);
    Server.Answer := 'HTTP/1.1 200 OK' + Line + 'Set-Cookie: PSPSESSIONID=aaa111; Path=/; HttpOnly; SameSite=Lax' + Line
      + 'Set-Cookie: PSPCSRF=bbb222; Path=/' + Line + 'Content-Length: 0' + Line + Line;
    Browser.Get('/');
    AssertEquals('aaa111', Browser.Cookie('PSPSESSIONID'));
    AssertEquals('bbb222', Browser.Cookie('PSPCSRF'));
    Server.Answer := 'HTTP/1.1 200 OK' + Line + 'Set-Cookie: PSPSESSIONID=ccc333; Path=/' + Line + 'Content-Length: 0' + Line + Line;
    Browser.Get('/second');
    AssertTrue('both cookies of the first answer went back',
      Pos(Line + 'Cookie: PSPSESSIONID=aaa111; PSPCSRF=bbb222' + Line, Server.Last()) >= 0);
    AssertEquals('a new value replaces the old one', 'ccc333', Browser.Cookie('PSPSESSIONID'));
    Server.Answer := 'HTTP/1.1 200 OK' + Line
      + 'Set-Cookie: PSPSESSIONID=; Path=/; Expires=Thu, 01 Jan 1970 00:00:00 GMT' + Line
      + 'Set-Cookie: PSPCSRF=x; Max-Age=0' + Line + 'Content-Length: 0' + Line + Line;
    Browser.Get('/logout');
    AssertEquals('', Browser.Cookie('PSPSESSIONID'));
    AssertEquals('', Browser.Cookie('PSPCSRF'));
    Server.Answer := 'HTTP/1.1 200 OK' + Line + 'Content-Length: 0' + Line + Line;
    Browser.Get('/after');
    AssertTrue('nothing left to send', Pos('Cookie:', Server.Last()) < 0);
    Browser.SetCookie('basket', '7');
    Browser.Get('/with');
    AssertTrue(Pos(Line + 'Cookie: basket=7' + Line, Server.Last()) >= 0);
    Browser.ClearCookies();
    AssertEquals('', Browser.Cookie('basket'));
  finally
    Server.Finish();
  end;
end;

procedure TTestClientTests.AFormCarriesTheTokenAndAHeaderLastsOneRequest;
var
  Server: TFakeHttp;
  Browser: TTestBrowser;
  Response: TTestResponse;
begin
  Server := TFakeHttp.Create();
  Server.Start();
  try
    Browser := TTestBrowser.Create(Server.Port, nil);
    Server.Answer := 'HTTP/1.1 302 Found' + Line + 'Location: /note/1' + Line + 'Content-Length: 0' + Line + Line;
    Response := Browser.Post('/', ['title=Milk & bread', 'text=']);
    AssertTrue(StartsStr('POST / HTTP/1.1', Server.Last()));
    AssertTrue(Pos(Line + 'Content-Type: application/x-www-form-urlencoded' + Line, Server.Last()) >= 0);
    AssertTrue('without a token none is sent', EndsStr(Line + Line + 'title=Milk+%26+bread&text=', Server.Last()));
    Browser.Token := '0a1b2c';
    Browser.Post('/', ['title=x']);
    AssertTrue(EndsStr(Line + Line + 'token=0a1b2c&title=x', Server.Last()));
    Browser.Post('/', ['title=x', 'token=mine']);
    AssertTrue('a token among the fields wins', EndsStr(Line + Line + 'title=x&token=mine', Server.Last()));
    Browser.Press('/empty');
    AssertTrue(Pos(Line + 'Content-Length: 12' + Line, Server.Last()) >= 0);
    Browser.Follow(Response);
    AssertTrue(StartsStr('GET /note/1 HTTP/1.1', Server.Last()));
    Response := Browser.GetFollowing('/old');
    AssertEquals('a server that always redirects is left after ten hops', 302, Response.Status);
    AssertEquals('the first request and ten more', 16, Server.Requests.Count);
    Browser.WithHeader('Accept', 'application/json').WithHeader('X-Api-Key', 'k').Get('/api');
    AssertTrue(Pos(Line + 'Accept: application/json' + Line + 'X-Api-Key: k' + Line, Server.Last()) >= 0);
    Browser.Get('/api');
    AssertTrue('only the request it was set for', Pos('Accept:', Server.Last()) < 0);
    Browser.Upload('/photos', ['title=Sea'], 'photo', 'sea.jpg', 'image/jpeg', #255#216 + 'bytes');
    AssertTrue(Pos(Line + 'Content-Type: multipart/form-data; boundary=', Server.Last()) >= 0);
    AssertTrue(Pos('name="token"' + Line + Line + '0a1b2c' + Line, Server.Last()) >= 0);
    AssertTrue(Pos('name="photo"; filename="sea.jpg"' + Line + 'Content-Type: image/jpeg' + Line + Line + #255#216 + 'bytes' + Line,
      Server.Last()) >= 0);
  finally
    Server.Finish();
  end;
end;

procedure TTestClientTests.ASilentOrAbsentServerIsAProblemNotAnException;
var
  Server: TFakeHttp;
  Browser: TTestBrowser;
  Response: TTestResponse;
  Port: Int;
begin
  Port := FreePort();
  Browser := TTestBrowser.Create(Port, nil);
  Response := Browser.Get('/');
  AssertEquals(0, Response.Status);
  AssertEquals('no connection to 127.0.0.1:' + IntToStr(Port), Response.Problem);
  Server := TFakeHttp.Create();
  Server.Start();
  try
    Browser := TTestBrowser.Create(Server.Port, nil);
    Server.Answer := '';
    Response := Browser.Get('/');
    AssertEquals('the server closed without an answer', Response.Problem);
    Server.Answer := 'HTTP/1.1 200 OK' + Line + 'Content-Length: 50' + Line + Line + 'cut short';
    Response := Browser.Get('/');
    AssertEquals('what arrived is kept', 'cut short', Response.Body);
    AssertEquals(200, Response.Status);
  finally
    Server.Finish();
  end;
end;

procedure TTestClientTests.AKeptConnectionAsksLater;
var
  Server: TFakeHttp;
  Kept: TTestConnection;
  Response: TTestResponse;
begin
  Kept := TTestConnection.Create(FreePort());
  AssertTrue(not Kept.Connected());
  AssertEquals('no connection', Kept.Ask('GET / HTTP/1.1' + Line + Line, 500).Problem);
  Server := TFakeHttp.Create();
  Server.Start();
  try
    Kept := TTestConnection.Create(Server.Port);
    AssertTrue(Kept.Connected());
    PauseMs(200);
    Response := Kept.Ask('GET /later HTTP/1.1' + Line + 'Host: here' + Line + Line, 3000);
    AssertEquals('', Response.Problem);
    AssertEquals(200, Response.Status);
    AssertEquals('ok', Response.Body);
    AssertTrue(StartsStr('GET /later HTTP/1.1', Server.Last()));
    Kept.Close();
    AssertTrue(not Kept.Connected());
  finally
    Server.Finish();
  end;
end;

procedure TTestClientTests.AProgramIsStartedAndStopped;
var
  Site: TTestSite;
  Folder: string;
  Waited: Int;
begin
  Folder := GetEnvironmentVariable('HOME') + '/.cache/psp/testclient-tests';
  Site := TTestSite.Create('/bin/sh', Folder + '/output.txt');
  Site.PortOption := '';
  Site.Environment('GREETING', 'hello from the program');
  Site.Option('-c');
  Site.Option('echo "$GREETING"; echo "to the errors" >&2; exec sleep 30');
  AssertTrue(Site.Port > 0);
  Site.Start();
  AssertTrue(Site.Running());
  Waited := 0;
  while (Pos('errors', Site.Output()) < 0) and (Waited < 3000) do
  begin
    PauseMs(20);
    Waited := Waited + 20;
  end;
  AssertEquals('hello from the program' + #10 + 'to the errors' + #10, Site.Output());
  AssertFalse('nothing answers on its port', Site.WaitReady('/', 100));
  AssertTrue('ended by the signal, not by itself', Site.Stop() <> 0);
  AssertFalse(Site.Running());
  AssertEquals('the second stop says the same', Site.Stop(), Site.Stop());
  PutFile(Folder + '/sub/note.txt', 'kept');
  AssertEquals('kept', FileText(Folder + '/sub/note.txt'));
  AssertEquals('', FileText(Folder + '/sub/missing.txt'));
  PutFile(Folder + '/sub/another.txt', '');
  AssertEquals(2, FilesIn(Folder + '/sub').Count);
  AssertEquals('another.txt', FilesIn(Folder + '/sub')[0]);
  AssertEquals('only files, and none of a folder that is not there', 1, FilesIn(Folder).Count + FilesIn(Folder + '/nowhere').Count);
  Site := TTestSite.Create(Folder + '/no-such-program', Folder + '/output.txt');
  AssertRaises('ETestSite', procedure begin Site.Start(); end);
  DeleteTree(Folder);
end;

procedure TCountingTask.Run(Index: Int);
begin
  Times[Index] := Times[Index] + 1;
  if Index = 2 then
    raise Exception.Create('the third visitor fails');
end;

procedure TTestClientTests.ManyVisitorsAtOnceAndASignal;
var
  Task: TCountingTask;
  Site: TTestSite;
  Folder: string;
  Index, Once: Int;
begin
  Task := TCountingTask.Create();
  AssertEquals('one visitor failed, the others went on', 1, RunParallel(Task, 40, 6));
  Once := 0;
  for Index := 0 to 39 do
    if Task.Times[Index] = 1 then
      Once := Once + 1;
  AssertEquals('each visitor exactly once', 40, Once);
  Task := TCountingTask.Create();
  AssertEquals('more threads than visitors', 0, RunParallel(Task, 2, 8));
  AssertEquals(1, Task.Times[1]);
  Task := TCountingTask.Create();
  AssertEquals('started, then waited for', 1, StartParallel(Task, 5, 2).Wait());
  AssertEquals(1, Task.Times[4]);
  Folder := GetEnvironmentVariable('HOME') + '/.cache/psp/testclient-tests';
  Site := TTestSite.Create('/bin/sh', Folder + '/signal.txt');
  Site.PortOption := '';
  Site.Option('-c');
  Site.Option('trap "echo hung up; exit 7" HUP; while true; do sleep 0.1; done');
  AssertEquals('before the start there is no memory to read', -1, Site.MemoryKb());
  AssertFalse(Site.Signal('HUP'));
  Site.Start();
  AssertTrue(Site.Pid() > 1);
  Site.WaitExit(200);
  AssertTrue('a shell holds some memory', Site.MemoryKb() > 100);
  Site.WaitExit(300);
  AssertTrue(Site.Signal('HUP'));
  AssertEquals(7, Site.WaitExit(3000));
  AssertEquals('hung up' + #10, Site.Output());
  DeleteTree(Folder);
end;

procedure TTestClientTests.AProgramThatEndsByItselfAndACommand;
var
  Site: TTestSite;
  Folder, Written: string;
  ExitCode: Int;
begin
  Folder := GetEnvironmentVariable('HOME') + '/.cache/psp/testclient-tests';
  Site := TTestSite.Create('/bin/sh', Folder + '/refused.txt');
  Site.UsePort(4321);
  AssertEquals(4321, Site.Port);
  Site.PortOption := 'port ';
  Site.Option('-c');
  Site.Option('echo "refused: $0"; exit 2');
  Site.Start();
  AssertEquals(2, Site.WaitExit(3000));
  AssertEquals('refused: port 4321' + #10, Site.Output());
  AssertEquals('stopping it afterwards says the same', 2, Site.Stop());
  Site := TTestSite.Create('/bin/sh', Folder + '/slow.txt');
  Site.PortOption := '';
  Site.Option('-c');
  Site.Option('exec sleep 30');
  Site.Start();
  AssertEquals('still running when the time is over', -1, Site.WaitExit(100));
  AssertTrue(Site.Running());
  Site.Stop();
  Written := CommandOutput(['sh', '-c', 'echo written; echo wrong >&2; exit 3'], ExitCode);
  AssertEquals(3, ExitCode);
  AssertEquals('written' + #10 + 'wrong' + #10, Written);
  CommandOutput(['no-such-command-anywhere'], ExitCode);
  AssertTrue('a command that is not there does not end with 0', ExitCode <> 0);
  AssertEquals('a < b & "c" ''d''', HtmlDecoded('a &lt; b &amp; &quot;c&quot; &#39;d&#39;'));
  AssertEquals('&lt;', HtmlDecoded('&amp;lt;'));
  DeleteTree(Folder);
end;

procedure TTestClientTests.LinesReplacedAndSorted;
var
  Lines: TList<string>;
begin
  AssertEquals('id=… and id=…', Replaced('id=0123abcd and id=ffff0000', 'id=[0-9a-f]{8}', 'id=…'));
  AssertEquals('the group comes back', 'key: <…>', Replaced('key: <abc>', '(key: <)[a-z]+', '$1…'));
  AssertEquals('only the first of each line, as sed without g', 'x=… x=2' + #10 + 'none' + #10 + 'x=… x=4',
    ReplacedOnceALine('x=1 x=2' + #10 + 'none' + #10 + 'x=3 x=4', 'x=[0-9]', 'x=…'));
  AssertEquals('the last line end stays', 'b' + #10, ReplacedOnceALine('a' + #10, 'a', 'b'));
  AssertEquals('', ReplacedOnceALine('', 'a', 'b'));
  Lines := LinesOf('one' + #10 + #10 + 'three');
  AssertEquals(3, Lines.Count);
  AssertEquals('', Lines[1]);
  AssertEquals('three', Lines[2]);
  AssertEquals(0, LinesOf('').Count);
  AssertEquals('byte order: capitals first, a prefix before the longer one',
    'B' + #10 + 'a' + #10 + 'ab' + #10 + 'b' + #10, SortedLines('b' + #10 + 'ab' + #10 + 'B' + #10 + 'a'));
end;

procedure TTestClientTests.CurlOptionsBecomeARequest;
var
  Request: TCurlRequest;
  Folder: string;
  Refused: Boolean;
begin
  Request := ParseCurl(['-d', 'a=1', '-d', 'b=2', '-H', 'X-Asked: yes']);
  AssertEquals('POST', Request.Method);
  AssertEquals('a=1&b=2', Request.Body);
  AssertEquals('application/x-www-form-urlencoded', Request.ContentType);
  AssertEquals(1, Request.Headers.Count);
  AssertEquals(6, Request.OptionCount);
  Request := ParseCurl(['--data-urlencode', 'name=a b&c=è', '-H', 'Content-Type: text/plain', '-X', 'PUT']);
  AssertEquals('PUT', Request.Method);
  AssertEquals('name=a%20b%26c%3D%C3%A8', Request.Body);
  AssertEquals('the header decides the type', 'text/plain', Request.ContentType);
  AssertEquals(0, Request.Headers.Count);
  Request := ParseCurl(['-I', '-o', '/dev/null']);
  AssertEquals('HEAD', Request.Method);
  AssertFalse(Request.BodyWanted);
  AssertEquals(3, Request.OptionCount);
  AssertEquals('GET', TCurlRequest.Create().Method);
  AssertEquals('image/jpeg', CurlFileType('Photo.JPG'));
  AssertEquals('', CurlFileType('archive.zip'));
  Folder := GetEnvironmentVariable('HOME') + '/.cache/psp/testclient-tests';
  PutFile(Folder + '/note.txt', 'hello');
  Request := ParseCurl(['-F', 'title=one', '-F', 'file=@' + Folder + '/note.txt;filename=a"b.dat']);
  AssertEquals('POST', Request.Method);
  AssertTrue(StartsStr('multipart/form-data; boundary=', Request.ContentType));
  AssertTrue('a field', Pos('name="title"' + Line + Line + 'one' + Line, Request.Body) >= 0);
  AssertTrue('a file: the quote in its name is escaped, the type comes from the file read',
    Pos('name="file"; filename="a%22b.dat"' + Line + 'Content-Type: text/plain' + Line + Line + 'hello' + Line, Request.Body) >= 0);
  AssertTrue(EndsStr('--' + Line, Request.Body));
  Request := ParseCurl(['-F', 'file=@' + Folder + '/note.txt;type=image/png']);
  AssertTrue(Pos('filename="note.txt"' + Line + 'Content-Type: image/png', Request.Body) >= 0);
  Refused := False;
  try
    ParseCurl(['--compressed', 'x']);
  except
    on Problem: Exception do
      Refused := Pos('--compressed', Problem.Message) >= 0;
  end;
  AssertTrue('an option it does not know is refused by name', Refused);
  DeleteTree(Folder);
end;

procedure TTestClientTests.ARecordedAnswerIsComparedOrWritten;
var
  Recorder, Reader: TSnapshots;
  Folder: string;
begin
  Folder := GetEnvironmentVariable('HOME') + '/.cache/psp/testclient-tests';
  Recorder := TSnapshots.Create(Folder + '/recorded', True);
  Recorder.Replace('/tmp/work-123', 'WORK');
  AssertTrue(Recorder.Matches('pages/home.txt', 'status: 200' + #10 + 'saved in /tmp/work-123/a' + #10));
  AssertEquals('what changes is written as a fixed word', 'status: 200' + #10 + 'saved in WORK/a' + #10,
    FileText(Folder + '/recorded/pages/home.txt'));
  Reader := TSnapshots.Create(Folder + '/recorded', False);
  Reader.Replace('/tmp/work-456', 'WORK');
  AssertTrue(Reader.Matches('pages/home.txt', 'status: 200' + #10 + 'saved in /tmp/work-456/a' + #10));
  AssertEquals('', Reader.Difference());
  { the same word for another value: the newer one counts }
  Reader.Replace('/tmp/work-789', 'WORK');
  AssertTrue(Reader.Matches('pages/home.txt', 'status: 200' + #10 + 'saved in /tmp/work-789/a' + #10));
  AssertFalse(Reader.Matches('pages/home.txt', 'status: 200' + #10 + 'saved in /elsewhere/a' + #10));
  AssertEquals('pages/home.txt, line 2: expected "saved in WORK/a", got "saved in /elsewhere/a"', Reader.Difference());
  AssertFalse('comparing does not write', Reader.Matches('pages/other.txt', 'x'));
  AssertTrue(Pos('nothing is recorded as pages/other.txt', Reader.Difference()) >= 0);
  AssertFalse(FileExists(Folder + '/recorded/pages/other.txt'));
  AssertEquals('', FirstDifference('same' + #10, 'same' + #10));
  AssertTrue(Pos('the recorded text ends here', FirstDifference('a' + #10, 'a' + #10 + 'b' + #10)) >= 0);
  DeleteTree(Folder);
end;

initialization
  RegisterTest(TTestClientTests);

end.
