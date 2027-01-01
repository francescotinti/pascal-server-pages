{ I byte che diventano testo (psputf8): che cosa è UTF-8 valido senza il carattere zero, com'è e dentro i
  %XX o le sequenze di un JSON; e il 400 del server per ogni ingresso di una richiesta. }
unit Utf8.Tests;

interface

uses
  blaise.testing, SysUtils, StrUtils, Generics.Collections, psphttp, pspserver, psplog, psputf8, logkit.appender, logkit.logger;

type
  TUtf8Tests = class(TTestCase)
  private
    FMethod, FPath, FQuery, FContentType, FBody: string;
    FHeaderName, FHeaderValue: string;
    FHandler: TPspHandler;
    function Verdicts(const Text: string): string;
    procedure Usual;
    procedure Sending(const ContentType, Body: string);
    function Answer: TPspHttpResponse;
    procedure Refused(const Detail: string);
  protected
    procedure TearDown; override;
  published
    procedure ValidText;
    procedure InvalidText;
    procedure EncodedText;
    procedure JsonEscapes;
    procedure CleanedText;
    procedure TheServerRefuses;
    procedure TheServerAccepts;
  end;

implementation

const
  FormType = 'application/x-www-form-urlencoded';
  MultipartType = 'multipart/form-data; boundary=XYZ';
  FieldPart = '--XYZ' + #13#10 + 'Content-Disposition: form-data; name="';
  Closing = #13#10 + '--XYZ--';
  { U+FFFD in UTF-8 }
  Mark = '�';

function PercentEncoded(const Text: string): string;
var
  Index: Int;
begin
  Result := '';
  for Index := 0 to Length(Text) - 1 do
    Result := Result + '%' + IntToHex(Text[Index], 2);
end;

{ Le tre domande sullo stesso testo: com'è, coi byte scritti %XX, dentro un JSON. Una lettera per ogni sì. }
function TUtf8Tests.Verdicts(const Text: string): string;
begin
  Result := '';
  if PspIsCleanText(Text) then
    Result := Result + 'T';
  if PspIsCleanEncoded(PercentEncoded(Text)) then
    Result := Result + 'E';
  if PspIsCleanJson('{"a": "' + Text + '"}') then
    Result := Result + 'J';
end;

procedure TUtf8Tests.ValidText;
begin
  AssertEquals('TEJ', Verdicts(''));
  AssertEquals('TEJ', Verdicts('Ada'));
  AssertEquals('TEJ', Verdicts('caffè € 🙂'));
  { gli altri caratteri di controllo passano }
  AssertEquals('TEJ', Verdicts(Chr(1) + 'a' + #9 + 'b' + #13#10 + 'c' + Chr(27) + Chr(127)));
  { il primo e l'ultimo di ogni lunghezza, e quelli attorno ai surrogati }
  AssertEquals('TEJ', Verdicts(Chr(194) + Chr(128) + Chr(223) + Chr(191)));
  AssertEquals('TEJ', Verdicts(Chr(224) + Chr(160) + Chr(128) + Chr(239) + Chr(191) + Chr(191)));
  AssertEquals('TEJ', Verdicts(Chr(237) + Chr(159) + Chr(191) + Chr(238) + Chr(128) + Chr(128)));
  AssertEquals('TEJ', Verdicts(Chr(240) + Chr(144) + Chr(128) + Chr(128) + Chr(244) + Chr(143) + Chr(191) + Chr(191)));
end;

procedure TUtf8Tests.InvalidText;
begin
  { il carattere zero, in testa, in mezzo, in fondo }
  AssertEquals('', Verdicts(Chr(0)));
  AssertEquals('', Verdicts('a' + Chr(0) + 'b'));
  AssertEquals('', Verdicts('a' + Chr(0)));
  { byte che non cominciano nulla }
  AssertEquals('', Verdicts(Chr(255)));
  AssertEquals('', Verdicts('a' + Chr(128)));
  AssertEquals('', Verdicts('è' + Chr(191)));
  { sequenze troncate: in fondo, prima di una lettera, prima di un'altra sequenza }
  AssertEquals('', Verdicts(Chr(195)));
  AssertEquals('', Verdicts(Chr(226) + Chr(130)));
  AssertEquals('', Verdicts(Chr(240) + Chr(159) + Chr(153)));
  AssertEquals('', Verdicts(Chr(195) + 'a'));
  AssertEquals('', Verdicts(Chr(226) + Chr(130) + 'è'));
  { forme troppo lunghe: lo zero in due byte, la barra in tre, U+07FF in tre, U+FFFF in quattro }
  AssertEquals('', Verdicts(Chr(192) + Chr(128)));
  AssertEquals('', Verdicts(Chr(193) + Chr(191)));
  AssertEquals('', Verdicts(Chr(224) + Chr(128) + Chr(175)));
  AssertEquals('', Verdicts(Chr(224) + Chr(159) + Chr(191)));
  AssertEquals('', Verdicts(Chr(240) + Chr(143) + Chr(191) + Chr(191)));
  { surrogati, e oltre U+10FFFF }
  AssertEquals('', Verdicts(Chr(237) + Chr(160) + Chr(128)));
  AssertEquals('', Verdicts(Chr(237) + Chr(191) + Chr(191)));
  AssertEquals('', Verdicts(Chr(244) + Chr(144) + Chr(128) + Chr(128)));
  AssertEquals('', Verdicts(Chr(245) + Chr(128) + Chr(128) + Chr(128)));
end;

procedure TUtf8Tests.EncodedText;
begin
  AssertTrue(PspIsCleanEncoded('nome=Ada+Lovelace&citta=caff%C3%A8&vuoto'));
  { metà com'è e metà coi %XX: il testo che ne viene è buono }
  AssertTrue(PspIsCleanEncoded(Chr(195) + '%A8'));
  { un % che non è un codice resta un % }
  AssertTrue(PspIsCleanEncoded('100%&a=%zz&b=%4'));
  { decodificato una volta sola: «%2500» è il testo «%00» }
  AssertTrue(PspIsCleanEncoded('%2500'));
  AssertFalse(PspIsCleanEncoded('a=%00'));
  AssertFalse(PspIsCleanEncoded('%ff=1'));
  AssertFalse(PspIsCleanEncoded('a=%E8'));
  { una sequenza non passa da un campo all'altro }
  AssertFalse(PspIsCleanEncoded('a=%C3&%A8=b'));
  AssertFalse(PspIsCleanEncoded('a=%C3'));
end;

procedure TUtf8Tests.JsonEscapes;
begin
  AssertTrue(PspIsCleanJson('{"a": "\u00e8 \uD83D\uDE42 \n \" \u0001"}'));
  { una coppia in minuscolo, e i numeri attorno ai surrogati }
  AssertTrue(PspIsCleanJson('{"a": "\ud83d\ude42\uffff\ud7ff\ue000"}'));
  { due barre rovesce sono una barra scritta: ciò che segue è testo }
  AssertTrue(PspIsCleanJson('{"a": "\\u0000 \\ud800"}'));
  AssertFalse(PspIsCleanJson('{"a": "\u0000"}'));
  AssertFalse(PspIsCleanJson('{"a": "\\\u0000"}'));
  AssertFalse(PspIsCleanJson('{"a\u0000": 1}'));
  AssertFalse(PspIsCleanJson('{"a": [{"b": "x\u0000"}]}'));
  AssertFalse(PspIsCleanJson('{"a": "\ud800"}'));
  AssertFalse(PspIsCleanJson('{"a": "\ud800x"}'));
  AssertFalse(PspIsCleanJson('{"a": "\ud800\u0041"}'));
  AssertFalse(PspIsCleanJson('{"a": "\ud800\ud800"}'));
  AssertFalse(PspIsCleanJson('{"a": "\udc00"}'));
  AssertFalse(PspIsCleanJson('{"a": "\udc00\ud800"}'));
  { scritto male: qui passa, lo rifiuta chi legge il JSON }
  AssertTrue(PspIsCleanJson('{"a": "\u00'));
  AssertTrue(PspIsCleanJson('\'));
end;

procedure TUtf8Tests.CleanedText;
begin
  AssertEquals('caffè', PspCleanedText('caffè'));
  AssertEquals('caff' + Mark, PspCleanedText('caff' + Chr(232)));
  AssertEquals('a' + Mark + 'bè' + Mark + Mark, PspCleanedText('a' + Chr(0) + 'bè' + Chr(226) + Chr(130)));
  AssertEquals(Mark + 'è', PspCleanedText(Chr(195) + 'è'));
  AssertTrue(PspIsCleanText(PspCleanedText(Chr(237) + Chr(160) + Chr(128) + Chr(255))));
end;

{ ---------- il server ---------- }

{ Una richiesta che va bene: www/prove/vars.psp scrive query, User-Agent, X-Prova, a, b e il cookie c. }
procedure TUtf8Tests.Usual;
begin
  FMethod := 'GET';
  FPath := '/prove/vars.psp';
  FQuery := '';
  FContentType := '';
  FBody := '';
  FHeaderName := '';
  FHeaderValue := '';
end;

procedure TUtf8Tests.Sending(const ContentType, Body: string);
begin
  Usual();
  FMethod := 'POST';
  FContentType := ContentType;
  FBody := Body;
end;

function TUtf8Tests.Answer: TPspHttpResponse;
var
  Request: TPspHttpRequest;
  Head, Target: string;
  ContentLength: Int64;
begin
  Request := TPspHttpRequest.Create();
  Target := FPath;
  if FQuery <> '' then
    Target := Target + '?' + FQuery;
  Head := FMethod + ' ' + Target + ' HTTP/1.1' + #13#10 + 'Host: esempio.it';
  if FContentType <> '' then
    Head := Head + #13#10 + 'Content-Type: ' + FContentType;
  if FHeaderName <> '' then
    Head := Head + #13#10 + FHeaderName + ': ' + FHeaderValue;
  AssertEquals(0, PspParseHead(Head, Request, ContentLength));
  Request.Body := FBody;
  Result := TPspHttpResponse.Create();
  FHandler.Handle(Request, Result);
end;

{ Lo stato e il motivo scritto nella pagina; poi la richiesta torna quella che va bene. }
procedure TUtf8Tests.Refused(const Detail: string);
var
  Response: TPspHttpResponse;
  Start: Int;
begin
  Response := Answer();
  Start := Pos('<pre>', Response.Body) + 5;
  AssertEquals('400 ' + Detail + ' non è testo UTF-8 valido, o contiene il carattere zero',
    IntToStr(Response.Status) + ' ' + Copy(Response.Body, Start, Pos('</pre>', Response.Body) - Start));
  Usual();
end;

procedure TUtf8Tests.TearDown;
begin
  PspLogSetup('', '', '', True);
  LogRepository().Reset();
end;

procedure TUtf8Tests.TheServerRefuses;
var
  Memory: TMemoryAppender;
  Response: TPspHttpResponse;
  Index: Int;
begin
  Memory := TMemoryAppender.Create('memoria', nil);
  PspLogSetup('', '', '', True);
  LogRepository().Root().AddAppender(Memory);
  FHandler := TPspHandler.Create('../../www', False);
  Usual();
  AssertEquals(200, Answer().Status);
  FPath := '/non-esiste/%ff';
  Refused('il percorso');
  FPath := '/non-esiste/' + Chr(232);
  Refused('il percorso');
  FPath := '/prove/%C3/vars.psp';
  Refused('il percorso');
  FQuery := 'a=%ff';
  Refused('un parametro dell&#39;indirizzo');
  FQuery := '%E8=1';
  Refused('un parametro dell&#39;indirizzo');
  FQuery := 'a=b%00';
  Refused('un parametro dell&#39;indirizzo');
  { anche per un file }
  FPath := '/stile.css';
  FQuery := 'v=%ff';
  Refused('un parametro dell&#39;indirizzo');
  FHeaderName := 'Cookie';
  FHeaderValue := 'c=caff' + Chr(232);
  Refused('un cookie');
  Sending(FormType, 'b=caff%E8');
  Refused('un campo del modulo');
  Sending(FormType, 'b=a' + Chr(0));
  Refused('un campo del modulo');
  { un modulo con file: il valore, il nome del campo, il nome del file, il tipo dichiarato }
  Sending(MultipartType, FieldPart + 'b"' + #13#10#13#10 + 'caff' + Chr(232) + Closing);
  Refused('un campo del modulo');
  Sending(MultipartType, FieldPart + Chr(232) + '"' + #13#10#13#10 + 'x' + Closing);
  Refused('un campo del modulo');
  Sending(MultipartType, FieldPart + 'f"; filename="citt' + Chr(224) + '.jpg"' + #13#10#13#10 + 'x' + Closing);
  Refused('un campo del modulo');
  Sending(MultipartType, FieldPart + 'f"; filename="a.jpg"' + #13#10 + 'Content-Type: image/' + Chr(255) + #13#10#13#10 + 'x' + Closing);
  Refused('un campo del modulo');
  { a chi parla JSON il rifiuto è un «problema» }
  for Index := 0 to 2 do
  begin
    case Index of
      0: Sending('application/json', '{"b": "a\u0000"}');
      1: Sending('application/json', '{"b": "a\ud800"}');
      2: Sending('application/json', '{"b": "caff' + Chr(232) + '"}');
    end;
    Response := Answer();
    AssertEquals('{"status":400,"title":"Bad Request","detail":"un testo del corpo JSON non è testo UTF-8 valido, o contiene il carattere zero"}', Response.Body);
    AssertEquals(400, Response.Status);
  end;
  Usual();
  FPath := '/non-esiste/%ff';
  FHeaderName := 'Accept';
  FHeaderValue := 'application/json';
  Response := Answer();
  AssertEquals('{"status":400,"title":"Bad Request","detail":"il percorso non è testo UTF-8 valido, o contiene il carattere zero"}', Response.Body);
  { nei registri nemmeno una riga }
  AssertEquals(0, Memory.Count());
end;

procedure TUtf8Tests.TheServerAccepts;
var
  Response: TPspHttpResponse;
begin
  PspLogSetup('', '', '', True);
  FHandler := TPspHandler.Create('../../www', False);
  { a capo e tabulazioni nei campi, lettere accentate ovunque }
  Sending(FormType, 'b=riga+uno%0D%0Ariga%09due+%F0%9F%99%82');
  FQuery := 'a=caff%C3%A8%0A';
  FHeaderName := 'Cookie';
  FHeaderValue := 'c=tè';
  AssertTrue(Pos('|caffè' + #10 + '|riga uno' + #13#10 + 'riga' + #9 + 'due 🙂|tè', Answer().Body) > 0);
  { un'intestazione che non è UTF-8 non rompe la visita: arriva alla pagina ripulita }
  Usual();
  FHeaderName := 'User-Agent';
  FHeaderValue := 'Citt' + Chr(224) + '/1.0';
  Response := Answer();
  AssertEquals(200, Response.Status);
  AssertTrue(Pos('|Citt' + Mark + '/1.0|', Response.Body) > 0);
  { il contenuto di un file non è testo }
  Sending(MultipartType, FieldPart + 'b"; filename="città.jpg"' + #13#10 + 'Content-Type: image/jpeg' + #13#10#13#10
    + Chr(255) + Chr(216) + Chr(0) + Closing);
  Response := Answer();
  AssertEquals(200, Response.Status);
  AssertTrue(Pos('|città.jpg|', Response.Body) > 0);
  { nemmeno un corpo di un tipo che il motore non legge }
  Sending('application/octet-stream', Chr(255) + Chr(0));
  AssertEquals(200, Answer().Status);
end;

initialization
  RegisterTest(TUtf8Tests);

end.
