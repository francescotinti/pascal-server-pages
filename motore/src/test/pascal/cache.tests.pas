{ La cache condizionale: le date di HTTP, i validatori, e il server che a chi ha già la copia
  giusta di un file risponde 304 senza leggerlo. }
unit Cache.Tests;

interface

uses
  blaise.testing, SysUtils, StrUtils, Streams, IO.Files, psphttp, pspserver, pspcache;

type
  TCacheTests = class(TTestCase)
  private
    FFolder: string;
    procedure WriteText(const Name, Text: string);
    function Ask(Handler: TPspHandler; const Method, Path, Query, HeaderName, HeaderValue: string): TPspHttpResponse;
  protected
    procedure SetUp; override;
    procedure TearDown; override;
  published
    procedure HttpDates;
    procedure EntityTags;
    procedure WhenACopyIsStillGood;
    procedure FilesOfTheRoot;
    procedure FilesSentByAPage;
  end;

implementation

const
  { 14 novembre 2023, 22:13:20 UTC }
  FixedMillis = 1700000000000;
  FixedDate = 'Tue, 14 Nov 2023 22:13:20 GMT';

function SecondsOf(const Text: string): Int64;
begin
  if not PspParseHttpDate(Text, Result) then
    Result := -1;
end;

procedure TCacheTests.SetUp;
begin
  FFolder := ExcludeTrailingPathDelimiter(GetTempDir()) + '/pspcache-' + IntToStr(GetProcessID());
  ForceDirectories(FFolder + '/www');
  ForceDirectories(FFolder + '/caricati');
  WriteText('www/stile.css', 'body { color: black; }');
  SetModifiedMillis(FFolder + '/www/stile.css', FixedMillis);
  WriteText('www/manda.psp', '<% Response.SendFile(Request.QueryString(''nome'')); %>');
  WriteText('www/manda-un-giorno.psp', '<% Response.Expires := 1440; Response.SendFile(''nota.txt''); %>');
  WriteText('caricati/nota.txt', 'una nota');
  SetModifiedMillis(FFolder + '/caricati/nota.txt', FixedMillis);
end;

procedure TCacheTests.TearDown;
begin
  DeleteTree(FFolder);
end;

procedure TCacheTests.WriteText(const Name, Text: string);
var
  Output: TFileOutputStream;
begin
  Output := TFileOutputStream.Create(FFolder + '/' + Name);
  try
    Output.Write(Pointer(Text), Length(Text));
  finally
    Output.Close();
  end;
end;

function TCacheTests.Ask(Handler: TPspHandler; const Method, Path, Query, HeaderName, HeaderValue: string): TPspHttpResponse;
var
  Request: TPspHttpRequest;
begin
  Request := TPspHttpRequest.Create();
  Request.Method := Method;
  Request.Target := Path;
  Request.Path := Path;
  Request.RawPath := Path;
  Request.QueryString := Query;
  Request.Version := 'HTTP/1.1';
  Request.RemoteAddress := '192.0.2.7';
  if HeaderName <> '' then
    Request.Headers.Add(HeaderName, HeaderValue);
  Result := TPspHttpResponse.Create();
  Handler.Handle(Request, Result);
end;

procedure TCacheTests.HttpDates;
var
  Seconds: Int64;
begin
  AssertEquals('Thu, 01 Jan 1970 00:00:00 GMT', PspHttpDate(0));
  AssertEquals('Thu, 01 Jan 1970 00:00:00 GMT', PspHttpDate(-5));
  AssertEquals('Sun, 06 Nov 1994 08:49:37 GMT', PspHttpDate(784111777));
  AssertEquals('Tue, 29 Feb 2000 00:00:00 GMT', PspHttpDate(951782400));
  AssertEquals('Fri, 31 Dec 1999 23:59:59 GMT', PspHttpDate(946684799));
  AssertEquals(FixedDate, PspHttpDate(1700000000));
  AssertEquals('Fri, 01 Jan 2100 00:00:00 GMT', PspHttpDate(4102444800));
  AssertTrue(PspParseHttpDate('Sun, 06 Nov 1994 08:49:37 GMT', Seconds));
  AssertEquals(784111777, Seconds);
  AssertTrue(PspParseHttpDate('Tue, 29 Feb 2000 00:00:00 GMT', Seconds));
  AssertEquals(951782400, Seconds);
  AssertTrue(PspParseHttpDate('Fri, 01 Jan 2100 00:00:00 GMT', Seconds));
  AssertEquals(4102444800, Seconds);
  { andata e ritorno su un giorno per mese, da un anno bisestile a uno che non lo è }
  Seconds := 1704067200;
  while Seconds < 1767225600 do
  begin
    AssertEquals(IntToStr(Seconds), IntToStr(SecondsOf(PspHttpDate(Seconds))));
    Seconds := Seconds + 2592000 + 3661;
  end;
  { le forme vecchie, un giorno che non esiste, un fuso, un testo qualsiasi: come se non ci fosse }
  AssertFalse(PspParseHttpDate('Sunday, 06-Nov-94 08:49:37 GMT', Seconds));
  AssertFalse(PspParseHttpDate('Sun Nov  6 08:49:37 1994', Seconds));
  AssertFalse(PspParseHttpDate('Sun, 30 Feb 2000 00:00:00 GMT', Seconds));
  AssertFalse(PspParseHttpDate('Sun, 29 Feb 2001 00:00:00 GMT', Seconds));
  AssertFalse(PspParseHttpDate('Sun, 06 Nov 1994 24:00:00 GMT', Seconds));
  AssertFalse(PspParseHttpDate('Sun, 06 Nov 1994 08:49:37 CET', Seconds));
  AssertFalse(PspParseHttpDate('Sun, 06 Nov 1994 08:49:37 GMT ', Seconds));
  AssertFalse(PspParseHttpDate('Sun, 06 Xyz 1994 08:49:37 GMT', Seconds));
  AssertFalse(PspParseHttpDate('Sun, 0x Nov 1994 08:49:37 GMT', Seconds));
  AssertFalse(PspParseHttpDate('', Seconds));
  AssertFalse(PspParseHttpDate('ieri', Seconds));
end;

procedure TCacheTests.EntityTags;
begin
  AssertEquals('"ff-18bcfe56800"', PspFileETag(255, FixedMillis));
  AssertEquals('"0-0"', PspFileETag(0, 0));
  AssertTrue(PspFileETag(10, 1000) <> PspFileETag(10, 1001));
  AssertTrue(PspFileETag(10, 1000) <> PspFileETag(11, 1000));
  AssertTrue(PspETagListed('"a"', '"a"'));
  AssertTrue(PspETagListed('"x", "a" ,"z"', '"a"'));
  AssertTrue(PspETagListed('W/"a"', '"a"'));
  AssertTrue(PspETagListed('"a"', 'W/"a"'));
  AssertTrue(PspETagListed(' * ', '"a"'));
  AssertFalse(PspETagListed('"b"', '"a"'));
  AssertFalse(PspETagListed('a', '"a"'));
  AssertFalse(PspETagListed('"aa"', '"a"'));
  AssertFalse(PspETagListed('', '"a"'));
  AssertFalse(PspETagListed(' , ,', '"a"'));
end;

procedure TCacheTests.WhenACopyIsStillGood;
begin
  AssertTrue(PspNotModified('GET', '"a"', '', '"a"', FixedMillis));
  AssertTrue(PspNotModified('HEAD', '"a"', '', '"a"', FixedMillis));
  AssertFalse('solo chi legge', PspNotModified('POST', '"a"', '', '"a"', FixedMillis));
  AssertFalse(PspNotModified('GET', '"b"', '', '"a"', FixedMillis));
  { la data: la copia vale se il file non è cambiato dopo; i millesimi del file non contano }
  AssertTrue(PspNotModified('GET', '', FixedDate, '"a"', FixedMillis));
  AssertTrue(PspNotModified('GET', '', FixedDate, '"a"', FixedMillis + 999));
  AssertFalse(PspNotModified('GET', '', FixedDate, '"a"', FixedMillis + 1000));
  AssertTrue(PspNotModified('GET', '', 'Fri, 01 Jan 2100 00:00:00 GMT', '"a"', FixedMillis));
  AssertFalse(PspNotModified('GET', '', 'Sun, 06 Nov 1994 08:49:37 GMT', '"a"', FixedMillis));
  { se c'è il validatore decide lui, anche contro la data }
  AssertFalse(PspNotModified('GET', '"b"', FixedDate, '"a"', FixedMillis));
  AssertTrue(PspNotModified('GET', '"a"', 'Sun, 06 Nov 1994 08:49:37 GMT', '"a"', FixedMillis));
  AssertFalse(PspNotModified('GET', '', '', '"a"', FixedMillis));
  AssertFalse(PspNotModified('GET', '', 'ieri', '"a"', FixedMillis));
end;

procedure TCacheTests.FilesOfTheRoot;
var
  Handler: TPspHandler;
  Response: TPspHttpResponse;
  Tag, Wire: string;
begin
  Handler := TPspHandler.Create(FFolder + '/www', False);
  Response := Ask(Handler, 'GET', '/stile.css', '', '', '');
  AssertEquals(200, Response.Status);
  AssertEquals('body { color: black; }', Response.Body);
  Tag := Response.Headers.First('ETag');
  AssertEquals('"16-18bcfe56800"', Tag);
  AssertEquals(FixedDate, Response.Headers.First('Last-Modified'));
  AssertEquals('no-cache', Response.Headers.First('Cache-Control'));
  { chi ha già quella copia: 304, senza corpo, senza tipo e senza lunghezza, coi validatori }
  Response := Ask(Handler, 'GET', '/stile.css', '', 'if-none-match', Tag);
  AssertEquals(304, Response.Status);
  AssertEquals('', Response.Body);
  AssertEquals('', Response.ContentType);
  AssertEquals(Tag, Response.Headers.First('ETag'));
  AssertEquals(FixedDate, Response.Headers.First('Last-Modified'));
  AssertEquals('no-cache', Response.Headers.First('Cache-Control'));
  AssertEquals('nosniff', Response.Headers.First('X-Content-Type-Options'));
  Wire := PspBuildResponse(Response, True, True);
  AssertTrue(StartsStr('HTTP/1.1 304 Not Modified' + #13#10, Wire));
  AssertEquals(-1, Pos(#13#10 + 'Content-Length:', Wire));
  AssertEquals(-1, Pos(#13#10 + 'Content-Type:', Wire));
  AssertEquals(304, Ask(Handler, 'HEAD', '/stile.css', '', 'if-none-match', 'W/' + Tag).Status);
  AssertEquals(304, Ask(Handler, 'GET', '/stile.css', '', 'if-none-match', '"altro", ' + Tag).Status);
  AssertEquals(304, Ask(Handler, 'GET', '/stile.css', '', 'if-modified-since', FixedDate).Status);
  { una copia diversa o più vecchia: il file intero }
  AssertEquals(200, Ask(Handler, 'GET', '/stile.css', '', 'if-none-match', '"altro"').Status);
  Response := Ask(Handler, 'GET', '/stile.css', '', 'if-modified-since', 'Sun, 06 Nov 1994 08:49:37 GMT');
  AssertEquals(200, Response.Status);
  AssertEquals('body { color: black; }', Response.Body);
  AssertEquals(200, Ask(Handler, 'GET', '/stile.css', '', 'if-modified-since', 'ieri').Status);
  { un file si legge soltanto, qualunque cosa dica chi lo chiede di avere }
  AssertEquals(405, Ask(Handler, 'POST', '/stile.css', '', 'if-none-match', Tag).Status);
  { il file cambia: il validatore di prima non vale più }
  WriteText('www/stile.css', 'body { color: white; }');
  SetModifiedMillis(FFolder + '/www/stile.css', FixedMillis + 5000);
  Response := Ask(Handler, 'GET', '/stile.css', '', 'if-none-match', Tag);
  AssertEquals(200, Response.Status);
  AssertEquals('body { color: white; }', Response.Body);
  AssertTrue(Response.Headers.First('ETag') <> Tag);
  AssertEquals(200, Ask(Handler, 'GET', '/stile.css', '', 'if-modified-since', FixedDate).Status);
  { una pagina non ha validatori: la sua risposta si compone ogni volta }
  WriteText('www/index.psp', 'ciao');
  Response := Ask(Handler, 'GET', '/index.psp', '', 'if-none-match', '*');
  AssertEquals(200, Response.Status);
  AssertEquals('', Response.Headers.First('ETag'));
  AssertEquals('', Response.Headers.First('Cache-Control'));
end;

procedure TCacheTests.FilesSentByAPage;
var
  Handler: TPspHandler;
  Response: TPspHttpResponse;
  Tag: string;
begin
  Handler := TPspHandler.Create(FFolder + '/www', False);
  Handler.Engine.UploadDir := FFolder + '/caricati';
  Response := Ask(Handler, 'GET', '/manda.psp', 'nome=nota.txt', '', '');
  AssertEquals(200, Response.Status);
  AssertEquals('una nota', Response.Body);
  Tag := Response.Headers.First('ETag');
  AssertEquals('"8-18bcfe56800"', Tag);
  AssertEquals(FixedDate, Response.Headers.First('Last-Modified'));
  AssertEquals('no-cache', Response.Headers.First('Cache-Control'));
  AssertEquals('inline; filename="nota.txt"', Response.Headers.First('Content-Disposition'));
  Response := Ask(Handler, 'GET', '/manda.psp', 'nome=nota.txt', 'if-none-match', Tag);
  AssertEquals(304, Response.Status);
  AssertEquals('', Response.Body);
  AssertEquals('', Response.ContentType);
  AssertEquals('', Response.StatusText);
  AssertEquals(Tag, Response.Headers.First('ETag'));
  AssertEquals('no-cache', Response.Headers.First('Cache-Control'));
  AssertEquals(304, Ask(Handler, 'GET', '/manda.psp', 'nome=nota.txt', 'if-modified-since', FixedDate).Status);
  AssertEquals(200, Ask(Handler, 'GET', '/manda.psp', 'nome=nota.txt', 'if-none-match', '"altro"').Status);
  { la durata che la pagina ha deciso resta la sua, sul file intero e sul 304 }
  Response := Ask(Handler, 'GET', '/manda-un-giorno.psp', '', '', '');
  AssertEquals(200, Response.Status);
  AssertEquals('max-age=86400', Response.Headers.First('Cache-Control'));
  Response := Ask(Handler, 'GET', '/manda-un-giorno.psp', '', 'if-none-match', Tag);
  AssertEquals(304, Response.Status);
  AssertEquals('max-age=86400', Response.Headers.First('Cache-Control'));
end;

initialization
  RegisterTest(TCacheTests);

end.
