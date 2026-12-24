{ Lo strato HTTP: lettura della richiesta e ciò che rifiuta, coppie di un modulo, cookie, la
  risposta com'è sul filo. Le connessioni vere sono provate da server.livetests.pas (pspd). }
unit Http.Tests;

interface

uses
  blaise.testing, SysUtils, StrUtils, psphttp;

type
  THttpTests = class(TTestCase)
  private
    function Refusal(const Head: string): Int;
  published
    procedure ReadsARequest;
    procedure RefusesWhatIsMalformed;
    procedure BodyLength;
    procedure PercentDecoding;
    procedure FormPairs;
    procedure CookiePairs;
    procedure KeepAliveByVersion;
    procedure ResponseOnTheWire;
    procedure HeadersCannotBeSplit;
  end;

implementation

function THttpTests.Refusal(const Head: string): Int;
var
  Request: TPspHttpRequest;
  ContentLength: Int64;
begin
  Request := TPspHttpRequest.Create();
  Result := PspParseHead(Head, Request, ContentLength);
end;

procedure THttpTests.ReadsARequest;
var
  Request: TPspHttpRequest;
  ContentLength: Int64;
begin
  Request := TPspHttpRequest.Create();
  AssertEquals(0, PspParseHead('POST /cartella/pagina%20mia.psp?nome=Ada&x=a%20b HTTP/1.1' + #13#10
    + 'Host: esempio.it' + #13#10 + 'X-Prova:   un valore  ' + #13#10 + 'Content-Length: 12', Request, ContentLength));
  AssertEquals('POST', Request.Method);
  AssertEquals('/cartella/pagina mia.psp', Request.Path);
  AssertEquals('nome=Ada&x=a%20b', Request.QueryString);
  AssertEquals('1.1', Request.Version);
  AssertEquals('esempio.it', Request.Header('HOST'));
  AssertEquals('un valore', Request.Header('x-prova'));
  AssertEquals('', Request.Header('manca'));
  AssertTrue(ContentLength = 12);
  { righe che finiscono col solo a capo, e nessun corpo dichiarato }
  Request := TPspHttpRequest.Create();
  AssertEquals(0, PspParseHead('GET / HTTP/1.0' + #10 + 'Host: x', Request, ContentLength));
  AssertEquals('1.0', Request.Version);
  AssertEquals('', Request.QueryString);
  AssertTrue(ContentLength = -1);
end;

procedure THttpTests.RefusesWhatIsMalformed;
var
  Many: string;
  Index: Int;
begin
  AssertEquals(400, Refusal(''));
  AssertEquals(400, Refusal('GET /'));
  AssertEquals(400, Refusal('GET  / HTTP/1.1'));
  AssertEquals(400, Refusal('get / HTTP/1.1'));
  AssertEquals(400, Refusal('GET pagina.psp HTTP/1.1'));
  AssertEquals(400, Refusal('GET http://altro/ HTTP/1.1'));
  AssertEquals(400, Refusal('GET /a%zz HTTP/1.1'));
  AssertEquals(400, Refusal('GET /a%00b HTTP/1.1'));
  AssertEquals(400, Refusal('GET / FTP/1.1'));
  AssertEquals(505, Refusal('GET / HTTP/2.0'));
  AssertEquals(414, Refusal('GET /' + DupeString('a', 9000) + ' HTTP/1.1'));
  AssertEquals(400, Refusal('GET / HTTP/1.1' + #13#10 + 'senza due punti'));
  AssertEquals(400, Refusal('GET / HTTP/1.1' + #13#10 + 'Nome con spazio: x'));
  AssertEquals(400, Refusal('GET / HTTP/1.1' + #13#10 + 'Host: x' + #13#10 + ' continuazione: y'));
  AssertEquals(400, Refusal('GET / HTTP/1.1' + #13#10 + 'Host: a' + #13 + 'b'));
  AssertEquals(501, Refusal('POST / HTTP/1.1' + #13#10 + 'Transfer-Encoding: chunked'));
  Many := 'GET / HTTP/1.1';
  for Index := 1 to 101 do
    Many := Many + #13#10 + 'X-' + IntToStr(Index) + ': v';
  AssertEquals(431, Refusal(Many));
end;

procedure THttpTests.BodyLength;
begin
  AssertEquals(400, Refusal('POST / HTTP/1.1' + #13#10 + 'Content-Length: -1'));
  AssertEquals(400, Refusal('POST / HTTP/1.1' + #13#10 + 'Content-Length: 1 2'));
  AssertEquals(400, Refusal('POST / HTTP/1.1' + #13#10 + 'Content-Length: +5'));
  AssertEquals(400, Refusal('POST / HTTP/1.1' + #13#10 + 'Content-Length:'));
  AssertEquals(400, Refusal('POST / HTTP/1.1' + #13#10 + 'Content-Length: 9999999999999999'));
  { due lunghezze diverse: è il modo di far vedere a due server due richieste diverse }
  AssertEquals(400, Refusal('POST / HTTP/1.1' + #13#10 + 'Content-Length: 5' + #13#10 + 'Content-Length: 6'));
  AssertEquals(0, Refusal('POST / HTTP/1.1' + #13#10 + 'Content-Length: 5' + #13#10 + 'Content-Length: 5'));
end;

procedure THttpTests.PercentDecoding;
var
  Decoded: string;
begin
  AssertTrue(PspPercentDecode('a%20b+c%C3%A8', True, Decoded));
  AssertEquals('a b cè', Decoded);
  AssertTrue(PspPercentDecode('a+b%2f%2F', False, Decoded));
  AssertEquals('a+b//', Decoded);
  AssertFalse(PspPercentDecode('100%', True, Decoded));
  AssertEquals('100%', Decoded);
  AssertFalse(PspPercentDecode('%4', True, Decoded));
  AssertEquals('%4', Decoded);
  AssertFalse(PspPercentDecode('%zz!', True, Decoded));
  AssertEquals('%zz!', Decoded);
  AssertTrue(PspPercentDecode('fine%41', True, Decoded));
  AssertEquals('fineA', Decoded);
end;

procedure THttpTests.FormPairs;
var
  Pairs: TPspPairs;
begin
  Pairs := TPspPairs.Create();
  PspParsePairs('nome=Ada+Lovelace&scelta=uno&scelta=due&vuoto=&solo&&testo=a%26b%3Dc&x=1=2', Pairs);
  AssertEquals('Ada Lovelace', Pairs.First('nome'));
  AssertEquals(2, Pairs.CountOf('scelta'));
  AssertEquals('due', Pairs.Item('scelta', 2));
  AssertEquals('', Pairs.Item('scelta', 3));
  AssertEquals('', Pairs.Item('scelta', 0));
  AssertEquals(1, Pairs.CountOf('vuoto'));
  AssertEquals(1, Pairs.CountOf('solo'));
  AssertEquals('a&b=c', Pairs.First('testo'));
  AssertEquals('1=2', Pairs.First('x'));
  AssertEquals(0, Pairs.CountOf('Nome'));
  AssertEquals(7, Pairs.Names.Count);
  Pairs := TPspPairs.Create();
  PspParsePairs('', Pairs);
  AssertEquals(0, Pairs.Names.Count);
end;

procedure THttpTests.CookiePairs;
var
  Pairs: TPspPairs;
begin
  Pairs := TPspPairs.Create();
  PspParseCookies('gusto=limone;  altro=x=y ; senza ; =vuoto; ultimo=', Pairs);
  AssertEquals('limone', Pairs.First('gusto'));
  AssertEquals('x=y', Pairs.First('altro'));
  AssertEquals(1, Pairs.CountOf('ultimo'));
  AssertEquals(3, Pairs.Names.Count);
end;

procedure THttpTests.KeepAliveByVersion;
var
  Request: TPspHttpRequest;
begin
  Request := TPspHttpRequest.Create();
  AssertTrue('1.1 resta aperta', PspKeepsAlive(Request));
  Request.Headers.Add('connection', 'Close');
  AssertFalse(PspKeepsAlive(Request));
  Request := TPspHttpRequest.Create();
  Request.Version := '1.0';
  AssertFalse('1.0 si chiude', PspKeepsAlive(Request));
  Request.Headers.Add('connection', 'Keep-Alive');
  AssertTrue(PspKeepsAlive(Request));
end;

procedure THttpTests.ResponseOnTheWire;
var
  Response: TPspHttpResponse;
begin
  Response := TPspHttpResponse.Create();
  Response.SetText(404, 'text/plain', 'manca');
  Response.AddHeader('X-Prova', 'uno');
  AssertEquals('HTTP/1.1 404 Not Found' + #13#10 + 'Content-Type: text/plain' + #13#10 + 'Content-Length: 5' + #13#10
    + 'Connection: close' + #13#10 + 'X-Prova: uno' + #13#10 + #13#10 + 'manca', PspBuildResponse(Response, False, True));
  { HEAD: stessa lunghezza, niente corpo }
  Response.StatusText := 'Sparita';
  AssertEquals('HTTP/1.1 404 Sparita' + #13#10 + 'Content-Type: text/plain' + #13#10 + 'Content-Length: 5' + #13#10
    + 'Connection: keep-alive' + #13#10 + 'X-Prova: uno' + #13#10 + #13#10, PspBuildResponse(Response, True, False));
end;

procedure THttpTests.HeadersCannotBeSplit;
var
  Response: TPspHttpResponse;
begin
  Response := TPspHttpResponse.Create();
  Response.AddHeader('X-Buona', 'valore');
  Response.AddHeader('X-Rotta', 'a' + #13#10 + 'Set-Cookie: rubato=1');
  Response.AddHeader('X-Rotta' + #10 + 'Altra', 'b');
  Response.AddHeader('Con: due punti', 'c');
  Response.AddHeader('', 'd');
  AssertEquals(1, Response.Headers.Names.Count);
  AssertEquals('valore', Response.Headers.First('X-Buona'));
end;

initialization
  RegisterTest(THttpTests);

end.
