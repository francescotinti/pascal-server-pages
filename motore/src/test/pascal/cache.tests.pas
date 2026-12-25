{ La cache condizionale: le date di HTTP, i validatori, e il server che a chi ha già la copia
  giusta di un file risponde 304 senza leggerlo. }
unit Cache.Tests;

interface

uses
  blaise.testing, SysUtils, StrUtils, Streams, IO.Files, Compression.Gzip, psphttp, pspserver, pspcache, pspbean;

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
    procedure DurationsOfTheSite;
    procedure VersionInTheAddress;
    procedure CompressedResponses;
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

procedure TCacheTests.DurationsOfTheSite;
var
  Registry: TPspBeanRegistry;
  Problem: string;
begin
  Registry := TPspBeanRegistry.Create();
  AssertEquals('', Registry.FindCache('/stile.css'));
  Registry.AddCache('/foto/grandi', 60, False);
  Registry.AddCache('/foto/', 3600, False);
  Registry.AddCache('/fissi', 31536000, True);
  Registry.AddCache('/foto/sempre-nuove', 0, False);
  AssertEquals('max-age=3600', Registry.FindCache('/foto'));
  AssertEquals('max-age=3600', Registry.FindCache('/foto/7.jpg'));
  AssertEquals('max-age=60', Registry.FindCache('/foto/grandi/7.jpg'));
  AssertEquals('no-cache', Registry.FindCache('/foto/sempre-nuove/7.jpg'));
  AssertEquals('max-age=31536000, immutable', Registry.FindCache('/fissi/logo.png'));
  AssertEquals('un nome che comincia allo stesso modo non è sotto', '', Registry.FindCache('/fotografie/7.jpg'));
  AssertEquals('', Registry.FindCache('/'));
  Registry.AddCache('/', 10, False);
  AssertEquals('max-age=10', Registry.FindCache('/fotografie/7.jpg'));
  AssertEquals('max-age=3600', Registry.FindCache('/foto/7.jpg'));
  Problem := '';
  try Registry.AddCache('/foto', 5, False); except on E: Exception do Problem := E.Message; end;
  AssertEquals('PspBeans.AddCache: l''indirizzo /foto ha già la sua regola', Problem);
  try Registry.AddCache('foto', 5, False); except on E: Exception do Problem := E.Message; end;
  AssertEquals('PspBeans.AddCache: l''indirizzo comincia con «/»: foto', Problem);
  try Registry.AddCache('/altro', -1, False); except on E: Exception do Problem := E.Message; end;
  AssertEquals('PspBeans.AddCache: i secondi non sono negativi', Problem);
  try Registry.AddCache('/altro', 0, True); except on E: Exception do Problem := E.Message; end;
  AssertEquals('PspBeans.AddCache: immutable vuole una durata (max-age oltre 0)', Problem);
end;

procedure TCacheTests.VersionInTheAddress;
var
  Handler: TPspHandler;
  Response: TPspHttpResponse;
  Address, Problem: string;
begin
  Handler := TPspHandler.Create(FFolder + '/www', False);
  AssertEquals('stile.css?v=16-18bcfe56800', Handler.Engine.AssetAddress('stile.css'));
  AssertEquals('/stile.css?v=16-18bcfe56800', Handler.Engine.AssetAddress('/stile.css'));
  WriteText('www/risorse.psp', '[<%= Server.Asset(''stile.css'') %>]');
  Response := Ask(Handler, 'GET', '/risorse.psp', '', '', '');
  AssertEquals('[stile.css?v=16-18bcfe56800]', Response.Body);
  { l'indirizzo con la versione di adesso: un anno, senza richiederlo; il 304 lo ripete }
  Response := Ask(Handler, 'GET', '/stile.css', 'v=16-18bcfe56800', '', '');
  AssertEquals(200, Response.Status);
  AssertEquals('max-age=31536000, immutable', Response.Headers.First('Cache-Control'));
  Response := Ask(Handler, 'GET', '/stile.css', 'v=16-18bcfe56800', 'if-none-match', '"16-18bcfe56800"');
  AssertEquals(304, Response.Status);
  AssertEquals('max-age=31536000, immutable', Response.Headers.First('Cache-Control'));
  { una versione che non è quella di adesso, o un altro parametro: come senza }
  AssertEquals('no-cache', Ask(Handler, 'GET', '/stile.css', 'v=16-0', '', '').Headers.First('Cache-Control'));
  AssertEquals('no-cache', Ask(Handler, 'GET', '/stile.css', 'v=', '', '').Headers.First('Cache-Control'));
  AssertEquals('no-cache', Ask(Handler, 'GET', '/stile.css', 'w=16-18bcfe56800', '', '').Headers.First('Cache-Control'));
  { il file cambia: l'indirizzo è un altro, e quello di prima non vale più un anno }
  WriteText('www/stile.css', 'body { color: white; }');
  SetModifiedMillis(FFolder + '/www/stile.css', FixedMillis + 5000);
  Address := Handler.Engine.AssetAddress('stile.css');
  AssertTrue(Address <> 'stile.css?v=16-18bcfe56800');
  AssertEquals('no-cache', Ask(Handler, 'GET', '/stile.css', 'v=16-18bcfe56800', '', '').Headers.First('Cache-Control'));
  AssertEquals('max-age=31536000, immutable',
    Ask(Handler, 'GET', '/stile.css', Copy(Address, 10, Length(Address)), '', '').Headers.First('Cache-Control'));
  { solo i file che il sito serve }
  Problem := '';
  try Handler.Engine.AssetAddress('manca.css'); except on E: Exception do Problem := E.Message; end;
  AssertEquals('Server.Asset: non è un file che il sito serve: manca.css', Problem);
  try Handler.Engine.AssetAddress('risorse.psp'); except on E: Exception do Problem := E.Message; end;
  AssertEquals('Server.Asset: non è un file che il sito serve: risorse.psp', Problem);
  try Handler.Engine.AssetAddress('../caricati/nota.txt'); except on E: Exception do Problem := E.Message; end;
  AssertEquals('Server.Asset: non è un file che il sito serve: ../caricati/nota.txt', Problem);
  try Handler.Engine.AssetAddress('stile.css?x=1'); except on E: Exception do Problem := E.Message; end;
  AssertEquals('Server.Asset: il nome di un file del sito, senza «?» né «#»', Problem);
  try Handler.Engine.AssetAddress(''); except on E: Exception do Problem := E.Message; end;
  AssertEquals('Server.Asset: il nome di un file del sito, senza «?» né «#»', Problem);
end;

procedure TCacheTests.CompressedResponses;
var
  Handler: TPspHandler;
  Response, Again: TPspHttpResponse;
  Sheet, Tag: string;
  Line: Int;
begin
  AssertTrue(PspAcceptsGzip('gzip'));
  AssertTrue(PspAcceptsGzip('br, GZIP;q=0.8, deflate'));
  AssertTrue(PspAcceptsGzip('deflate , gzip ; q=1'));
  AssertFalse(PspAcceptsGzip(''));
  AssertFalse(PspAcceptsGzip('br, deflate'));
  AssertFalse(PspAcceptsGzip('gzip;q=0'));
  AssertFalse(PspAcceptsGzip('gzip; q=0.0, br'));
  AssertFalse('solo per nome', PspAcceptsGzip('*'));
  AssertFalse(PspAcceptsGzip('gzipped'));
  AssertTrue(PspCompressibleType('text/html; charset=utf-8') and PspCompressibleType('TEXT/CSS')
    and PspCompressibleType('application/json') and PspCompressibleType('application/problem+json')
    and PspCompressibleType('image/svg+xml') and PspCompressibleType('application/javascript'));
  AssertFalse(PspCompressibleType('image/png') or PspCompressibleType('application/pdf') or PspCompressibleType('')
    or PspCompressibleType('video/mp4') or PspCompressibleType('application/octet-stream'));
  Sheet := '';
  for Line := 1 to 80 do
    Sheet := Sheet + '.riga-' + IntToStr(Line) + ' { color: black; margin: 0 }' + #10;
  WriteText('www/grande.css', Sheet);
  WriteText('www/grande.psp', '<%! var Riga: Integer; %><% for Riga := 1 to 200 do Write(''riga numero '' + IntToStr(Riga) + #10); %>');
  WriteText('www/piccola.psp', 'ciao');
  Handler := TPspHandler.Create(FFolder + '/www', False);
  { spenta se non la si chiede }
  Response := Ask(Handler, 'GET', '/grande.css', '', 'accept-encoding', 'gzip');
  AssertEquals(Sheet, Response.Body);
  AssertEquals('', Response.Headers.First('Content-Encoding') + Response.Headers.First('Vary'));
  Tag := Response.Headers.First('ETag');
  Handler.Compress := True;
  { un file: compresso, col validatore diventato debole, e Vary }
  Response := Ask(Handler, 'GET', '/grande.css', '', 'accept-encoding', 'br, gzip');
  AssertEquals('200 gzip Accept-Encoding', IntToStr(Response.Status) + ' ' + Response.Headers.First('Content-Encoding') + ' ' + Response.Headers.First('Vary'));
  AssertEquals('W/' + Tag, Response.Headers.First('ETag'));
  AssertEquals('text/css; charset=utf-8', Response.ContentType);
  AssertTrue(Length(Response.Body) < Length(Sheet) div 3);
  AssertEquals(Sheet, GzipDecompress(Response.Body));
  { la seconda volta gli stessi byte, senza ricomprimere }
  Again := Ask(Handler, 'GET', '/grande.css', '', 'accept-encoding', 'gzip');
  AssertTrue(Again.Body = Response.Body);
  { chi non lo accetta riceve il file com'è, con Vary e il validatore forte }
  Response := Ask(Handler, 'GET', '/grande.css', '', '', '');
  AssertEquals(Sheet, Response.Body);
  AssertEquals('|Accept-Encoding|' + Tag, Response.Headers.First('Content-Encoding') + '|' + Response.Headers.First('Vary') + '|' + Response.Headers.First('ETag'));
  AssertEquals(Sheet, Ask(Handler, 'GET', '/grande.css', '', 'accept-encoding', 'gzip;q=0').Body);
  { il validatore debole che torna indietro vale il 304, che non si comprime }
  Response := Ask(Handler, 'GET', '/grande.css', '', 'if-none-match', 'W/' + Tag);
  AssertEquals(304, Response.Status);
  AssertEquals('', Response.Headers.First('Content-Encoding') + Response.Headers.First('Vary'));
  { il file cambia: non esce la copia compressa di prima }
  WriteText('www/grande.css', Sheet + '.nuova { color: red }' + #10);
  SetModifiedMillis(FFolder + '/www/grande.css', FixedMillis + 9000);
  Response := Ask(Handler, 'GET', '/grande.css', '', 'accept-encoding', 'gzip');
  AssertEquals(Sheet + '.nuova { color: red }' + #10, GzipDecompress(Response.Body));
  { una pagina grande sì, una piccola e un file corto no }
  Response := Ask(Handler, 'GET', '/grande.psp', '', 'accept-encoding', 'gzip');
  AssertEquals('200 gzip', IntToStr(Response.Status) + ' ' + Response.Headers.First('Content-Encoding'));
  AssertTrue(StartsStr('riga numero 1' + #10 + 'riga numero 2' + #10, GzipDecompress(Response.Body)));
  Response := Ask(Handler, 'GET', '/piccola.psp', '', 'accept-encoding', 'gzip');
  AssertEquals('ciao', Response.Body);
  AssertEquals('', Response.Headers.First('Content-Encoding') + Response.Headers.First('Vary'));
  Response := Ask(Handler, 'GET', '/stile.css', '', 'accept-encoding', 'gzip');
  AssertEquals('body { color: black; }', Response.Body);
  { un errore resta com'è }
  Response := Ask(Handler, 'GET', '/manca.css', '', 'accept-encoding', 'gzip');
  AssertEquals(404, Response.Status);
  AssertEquals('', Response.Headers.First('Content-Encoding'));
end;

initialization
  RegisterTest(TCacheTests);

end.
