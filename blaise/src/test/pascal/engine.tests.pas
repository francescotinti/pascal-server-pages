{ Il motore delle pagine: inclusioni, before.psp, cache, oggetti della richiesta, errori riportati
  alla pagina. Le pagine sono scritte in una cartella temporanea. }
unit Engine.Tests;

interface

uses
  blaise.testing, SysUtils, StrUtils, Streams, IO.Files, Generics.Collections, psptranslate, psppaths,
  pspengine, pspformat, psphttp;

type
  TEngineTests = class(TTestCase)
  private
    FRoot, FOutside: string;
    FEngine: TPspEngine;
    FResponse: TPspPageResponse;
    procedure Put(const Name, Content: string);
    function Render(const Name, QueryName, QueryValue: string): string;
    function ErrorOf(const Name: string): string;
    function HeaderValue(const Name: string): string;
  protected
    procedure SetUp; override;
    procedure TearDown; override;
  published
    procedure RendersAPage;
    procedure IncludesStayUnderTheRoot;
    procedure BeforePageComesFirst;
    procedure CacheFollowsTheFiles;
    procedure ErrorsPointAtThePage;
    procedure RequestAndServer;
    procedure FormsAndCookies;
    procedure ResponseControlsTheAnswer;
    procedure MissingPartsSaySo;
    procedure LimitsStopAPage;
    procedure UrlEncoding;
    procedure DateFormatting;
  end;

implementation

procedure TEngineTests.Put(const Name, Content: string);
var
  Output: TFileOutputStream;
begin
  ForceDirectories(ExtractFileDir(Name));
  Output := TFileOutputStream.Create(Name);
  if Length(Content) > 0 then
    Output.Write(@Content[0], Length(Content));
  Output.Close();
end;

procedure TEngineTests.SetUp;
var
  Base: string;
begin
  Base := ExcludeTrailingPathDelimiter(GetTempDir()) + '/pspengine-' + IntToStr(GetProcessID());
  ForceDirectories(Base + '/root');
  ForceDirectories(Base + '/outside');
  FRoot := PspRealPath(Base + '/root');
  FOutside := PspRealPath(Base + '/outside');
  FEngine := TPspEngine.Create(FRoot);
  FResponse := nil;
end;

procedure TEngineTests.TearDown;
begin
  DeleteTree(ExtractFileDir(FRoot));
end;

function TEngineTests.Render(const Name, QueryName, QueryValue: string): string;
var
  Request: TPspPageRequest;
begin
  Request := TPspPageRequest.Create();
  Request.Path := '/' + Name;
  Request.Headers.Add('x-prova', 'un valore');
  if QueryName <> '' then
    Request.Query.Add(QueryName, QueryValue);
  FResponse := TPspPageResponse.Create();
  FEngine.Render(FRoot + '/' + Name, Request, FResponse);
  Result := FResponse.Body;
end;

function TEngineTests.ErrorOf(const Name: string): string;
begin
  Result := '';
  try
    Render(Name, '', '');
  except
    on E: EPspError do
      Result := E.Message;
  end;
end;

function TEngineTests.HeaderValue(const Name: string): string;
var
  Index: Int;
begin
  Result := '';
  for Index := 0 to FResponse.HeaderNames.Count - 1 do
    if FResponse.HeaderNames[Index] = Name then
      Result := FResponse.HeaderValues[Index];
end;

procedure TEngineTests.RendersAPage;
begin
  Put(FRoot + '/a.psp', '<%! var Giro: Integer; %><ul><% for Giro := 1 to 3 do begin %><li><%= Giro * 2 %></li><% end; %></ul>');
  AssertEquals('<ul><li>2</li><li>4</li><li>6</li></ul>', Render('a.psp', '', ''));
  AssertEquals(200, FResponse.StatusCode);
  AssertEquals('text/html; charset=utf-8', FResponse.ContentType);
  Put(FRoot + '/solo-testo.psp', 'nessun codice: è, €');
  AssertEquals('nessun codice: è, €', Render('solo-testo.psp', '', ''));
end;

procedure TEngineTests.IncludesStayUnderTheRoot;
begin
  Put(FRoot + '/parti/testa.inc', '[testa <%= Titolo %>]');
  Put(FRoot + '/parti/piede.inc', '[piede]');
  Put(FRoot + '/sub/pagina.psp', '<%! var Titolo: string; %><% Titolo := ''T''; %><!--#include file="../parti/testa.inc"-->'
    + 'corpo<!--#include virtual="/parti/piede.inc"-->');
  AssertEquals('[testa T]corpo[piede]', Render('sub/pagina.psp', '', ''));
  Put(FOutside + '/segreto.inc', 'segreto');
  Put(FRoot + '/esce.psp', '<!--#include file="../outside/segreto.inc"-->');
  AssertTrue(ErrorOf('esce.psp'), Pos('errore di traduzione', ErrorOf('esce.psp')) >= 0);
  CreateSymlink(FOutside + '/segreto.inc', FRoot + '/parti/collegato.inc');
  Put(FRoot + '/collegamento.psp', '<!--#include file="parti/collegato.inc"-->');
  AssertTrue(ErrorOf('collegamento.psp'), Pos('errore di traduzione', ErrorOf('collegamento.psp')) >= 0);
end;

procedure TEngineTests.BeforePageComesFirst;
begin
  Put(FRoot + '/before.psp', '<%! function Doppio(Numero: Integer): Integer; begin Result := Numero * 2 end; %>');
  Put(FRoot + '/usa.psp', '<%= Doppio(21) %>');
  AssertEquals('42', Render('usa.psp', '', ''));
  Put(FRoot + '/sub/usa.psp', '<%= Doppio(4) %>');
  AssertEquals('anche nelle sottocartelle', '8', Render('sub/usa.psp', '', ''));
end;

procedure TEngineTests.CacheFollowsTheFiles;
begin
  Put(FRoot + '/parte.inc', 'uno');
  Put(FRoot + '/pagina.psp', '<!--#include file="parte.inc"-->!');
  AssertEquals('uno!', Render('pagina.psp', '', ''));
  AssertEquals('uno!', Render('pagina.psp', '', ''));
  AssertEquals('la seconda volta viene dalla cache', 1, FEngine.Compilations);
  Put(FRoot + '/parte.inc', 'cambiato');
  AssertEquals('un file incluso è cambiato', 'cambiato!', Render('pagina.psp', '', ''));
  AssertEquals(2, FEngine.Compilations);
  Put(FRoot + '/pagina.psp', '<!--#include file="parte.inc"-->?!');
  AssertEquals('la pagina è cambiata', 'cambiato?!', Render('pagina.psp', '', ''));
  AssertEquals(3, FEngine.Compilations);
  Put(FRoot + '/before.psp', '<%! const Aggiunta = 1; %>');
  AssertEquals('cambiato?!', Render('pagina.psp', '', ''));
  AssertEquals('before.psp è comparsa', 4, FEngine.Compilations);
  DeleteFile(FRoot + '/before.psp');
  AssertEquals('cambiato?!', Render('pagina.psp', '', ''));
  AssertEquals('before.psp è sparita', 5, FEngine.Compilations);
  AssertEquals('cambiato?!', Render('pagina.psp', '', ''));
  AssertEquals(5, FEngine.Compilations);
end;

procedure TEngineTests.ErrorsPointAtThePage;
begin
  Put(FRoot + '/compila.psp', '<p>prima</p>' + Chr(10) + '<%' + Chr(10) + '  Write(Sconosciuta);' + Chr(10) + '%>');
  AssertEquals('compila.psp(3,9): errore di compilazione: identificatore sconosciuto: sconosciuta', ErrorOf('compila.psp'));
  Put(FRoot + '/esegue.psp', '<%! var Numero: Integer; %>' + Chr(10) + '<p>prima</p>' + Chr(10) + '<%' + Chr(10)
    + '  Numero := 0;' + Chr(10) + '  Numero := 10 div Numero;' + Chr(10) + '%>');
  AssertEquals('esegue.psp(5,3): errore di esecuzione: divisione per zero', ErrorOf('esegue.psp'));
  Put(FRoot + '/parti/rotta.inc', 'riga uno' + Chr(10) + '<% Numero := 1 div Numero; %>');
  Put(FRoot + '/incluso.psp', '<%! var Numero: Integer; %>' + Chr(10) + '<!--#include file="parti/rotta.inc"-->');
  AssertEquals('l''errore è nel file incluso', 'parti/rotta.inc(2,4): errore di esecuzione: divisione per zero', ErrorOf('incluso.psp'));
  Put(FRoot + '/aperta.psp', '<p>' + Chr(10) + '<% Write(1);');
  AssertTrue(ErrorOf('aperta.psp'), Pos('errore di traduzione', ErrorOf('aperta.psp')) >= 0);
  AssertTrue(Pos('errore di traduzione', ErrorOf('non-esiste.psp')) >= 0);
end;

procedure TEngineTests.FormsAndCookies;
var
  Request: TPspPageRequest;
  Lines: string;
  Index: Int;
begin
  Put(FRoot + '/modulo.psp', '<%= Request.Form(''nome'') %>|<%= Request[''nome''] %>|<%= Request[''citta''] %>|'
    + '<%= Request.FormCount(''scelta'') %>|<%= Request.FormItem(''scelta'', 2) %>|<%= Request.QueryItem(''nome'', 1) %>|'
    + '<%= Request.Cookies(''gusto'') %>|<%= Request.ServerVariables(''QUERY_STRING'') %>'
    + '<% Response.SetCookie(''durevole'', ''uno'', 2, True); Response.SetCookie(''visibile'', ''due'', 0, False);'
    + ' Response.Cookies[''semplice''] := ''prima''; Response.Cookies[''semplice''] := ''dopo''; Response.Expires := 5; %>');
  Request := TPspPageRequest.Create();
  Request.Method := 'POST';
  Request.QueryString := 'nome=query';
  Request.Query.Add('nome', 'query');
  Request.Form.Add('nome', 'modulo');
  Request.Form.Add('citta', 'Londra');
  Request.Form.Add('scelta', 'uno');
  Request.Form.Add('scelta', 'due');
  Request.Cookies.Add('gusto', 'limone');
  FResponse := TPspPageResponse.Create();
  FEngine.Render(FRoot + '/modulo.psp', Request, FResponse);
  AssertEquals('modulo|query|Londra|2|due|query|limone|nome=query', FResponse.Body);
  Lines := '';
  for Index := 0 to FResponse.CookieLines.Count - 1 do
    Lines := Lines + FResponse.CookieLines[Index] + '|';
  AssertTrue(Lines, StartsStr('durevole=uno; Path=/; Expires=', Lines));
  AssertTrue(Lines, EndsStr(' GMT; HttpOnly; SameSite=Lax|visibile=due; Path=/; SameSite=Lax|semplice=dopo; Path=/|', Lines));
  AssertEquals('max-age=300', HeaderValue('Cache-Control'));
  Put(FRoot + '/rotto.psp', '<% Response.Cookies[''nome''] := ''a;b''; %>');
  AssertTrue(Pos('cookie: valore con caratteri non ammessi', ErrorOf('rotto.psp')) >= 0);
  Put(FRoot + '/rotto2.psp', '<% Response.SetCookie(''no me'', ''x'', 0, True); %>');
  AssertTrue(ErrorOf('rotto2.psp') <> '');
  Put(FRoot + '/rotto3.psp', '<% Response.SetCookie(''nome'', ''x'', 4000, True); %>');
  AssertTrue(Pos('giorni fra 0 e 3650', ErrorOf('rotto3.psp')) >= 0);
  Put(FRoot + '/legge.psp', '<%= Response.Cookies[''nome''] %>');
  AssertTrue(Pos('si può solo assegnare', ErrorOf('legge.psp')) >= 0);
end;

procedure TEngineTests.RequestAndServer;
begin
  Put(FRoot + '/chiede.psp', '<%= Request.QueryString(''nome'') %>|<%= Request.QueryString(''manca'') %>|<%= Request[''nome''] %>|'
    + '<%= Request.QueryCount(''nome'') %>|<%= Request.ServerVariables(''request_method'') %>|'
    + '<%= Request.ServerVariables(''PATH_INFO'') %>|<%= Request.ServerVariables(''HTTP_X_PROVA'') %>');
  AssertEquals('Ada||Ada|1|GET|/chiede.psp|un valore', Render('chiede.psp', 'nome', 'Ada'));
  Put(FRoot + '/server.psp', '<%= Server.HTMLEncode(''<a&b>'') %>|<%= Server.URLEncode(''a b&c'') %>|<%= Server.URLDecode(''a+b%26c'') %>|'
    + '<%= Length(Server.RandomToken) %>|<%= Length(Server.TokenHash(''x'')) %>|<%= PasswordCheck(''segreta'', PasswordHash(''segreta'')) %>');
  AssertEquals('&lt;a&amp;b&gt;|a%20b%26c|a b&c|64|64|True', Render('server.psp', '', ''));
  Put(FRoot + '/limite.psp', '<% if Server.RateLimit(''prova'', 2, 60) then Write(''si'') else Write(''no:'' + IntToStr(Server.RateRetryAfter(''prova''))); %>');
  FEngine.RateLimiter.ClockOverride := 1000000;
  AssertEquals('si', Render('limite.psp', '', ''));
  AssertEquals('si', Render('limite.psp', '', ''));
  AssertEquals('no:60', Render('limite.psp', '', ''));
end;

procedure TEngineTests.ResponseControlsTheAnswer;
begin
  Put(FRoot + '/rimanda.psp', 'prima<% Response.Redirect(''/altrove?x=1''); %>dopo');
  AssertEquals('', Render('rimanda.psp', '', ''));
  AssertEquals(302, FResponse.StatusCode);
  AssertEquals('/altrove?x=1', HeaderValue('Location'));
  Put(FRoot + '/sempre.psp', '<% Response.RedirectPermanent(''/nuovo''); %>');
  Render('sempre.psp', '', '');
  AssertEquals(301, FResponse.StatusCode);
  Put(FRoot + '/stato.psp', '<% Response.Status := ''404 Non trovato''; Response.ContentType := ''text/plain''; '
    + 'Response.AddHeader(''X-Uno'', ''due''); %><%= Response.Status %>');
  AssertEquals('404 Non trovato', Render('stato.psp', '', ''));
  AssertEquals(404, FResponse.StatusCode);
  AssertEquals('Non trovato', FResponse.StatusText);
  AssertEquals('text/plain', FResponse.ContentType);
  AssertEquals('due', HeaderValue('X-Uno'));
  Put(FRoot + '/finisce.psp', 'scartato<% Response.Clear; %>tenuto<% Response.Write(1); Response.Finish; %>mai');
  AssertEquals('tenuto1', Render('finisce.psp', '', ''));
  { niente a capo nelle intestazioni: una pagina non può aggiungerne di sue né spezzare la risposta }
  Put(FRoot + '/spezza.psp', '<% Response.AddHeader(''X-Uno'', ''a'' + #13#10 + ''Set-Cookie: x=1''); %>');
  AssertTrue(ErrorOf('spezza.psp'), Pos('caratteri di controllo non ammessi', ErrorOf('spezza.psp')) >= 0);
  Put(FRoot + '/spezza2.psp', '<% Response.Redirect(''/a'' + #10 + ''X: y''); %>');
  AssertTrue(Pos('caratteri di controllo non ammessi', ErrorOf('spezza2.psp')) >= 0);
  Put(FRoot + '/nome.psp', '<% Response.AddHeader(''X Uno:'', ''a''); %>');
  AssertTrue(Pos('nome non valido', ErrorOf('nome.psp')) >= 0);
  Put(FRoot + '/codice.psp', '<% Response.Status := ''99 Strano''; %>');
  AssertTrue(Pos('codice non valido', ErrorOf('codice.psp')) >= 0);
end;

procedure TEngineTests.MissingPartsSaySo;
begin
  Put(FRoot + '/sessione.psp', '<%= Session.SessionID %>');
  AssertEquals('sessione.psp(1,1): errore di esecuzione: Session non c''è ancora in questa versione', ErrorOf('sessione.psp'));
  Put(FRoot + '/dati.psp', '<% DB.Prepare(''x'', ''select 1''); %>');
  AssertTrue(Pos('DB non c''è ancora', ErrorOf('dati.psp')) >= 0);
  Put(FRoot + '/modulo.psp', '<%= Request.FileCount %>');
  AssertTrue(Pos('Request.filecount non c''è ancora', ErrorOf('modulo.psp')) >= 0);
  Put(FRoot + '/inventato.psp', '<%= Request.Inventato %>');
  AssertTrue(Pos('errore di compilazione: request non ha il membro «inventato»', ErrorOf('inventato.psp')) >= 0);
end;

procedure TEngineTests.LimitsStopAPage;
begin
  FEngine.MaxSteps := 5000;
  FEngine.MaxOutput := 2000;
  Put(FRoot + '/ciclo.psp', '<% while True do begin end; %>');
  AssertTrue(ErrorOf('ciclo.psp'), Pos('ciclo.psp(1,24): errore di limite', ErrorOf('ciclo.psp')) >= 0);
  Put(FRoot + '/lunga.psp', '<%! var Giro: Integer; %><% for Giro := 1 to 500 do Write(''0123456789''); %>');
  AssertTrue(ErrorOf('lunga.psp'), Pos('errore di limite: la pagina produce troppo testo', ErrorOf('lunga.psp')) >= 0);
  Put(FRoot + '/ricorre.psp', '<%! procedure Senza; begin Senza end; %><% Senza; %>');
  AssertTrue(ErrorOf('ricorre.psp'), Pos('errore di limite', ErrorOf('ricorre.psp')) >= 0);
end;

procedure TEngineTests.UrlEncoding;
begin
  AssertEquals('a%20b%2Fc%C3%A8~-_.', PspUrlEncode('a b/cè~-_.'));
  AssertEquals('a b/cè%', PspUrlDecode('a+b%2Fc%C3%A8%'));
  AssertEquals('%zz', PspUrlDecode('%zz'));
end;

procedure TEngineTests.DateFormatting;
var
  Year, Month, Day, WeekDay: Int;
begin
  AssertEquals('15/03/2023', PspFormatDateTime('dd"/"mm"/"yyyy', 45000.0));
  AssertEquals('18:00:00', PspFormatDateTime('hh":"nn":"ss', 45000.75));
  AssertEquals('Wednesday 15 March 2023, Wed Mar', PspFormatDateTime('dddd d mmmm yyyy, ddd mmm', 45000.0));
  AssertEquals('06:15 03', PspFormatDateTime('hh:mm', 45000.26041666667) + ' ' + PspFormatDateTime('mm', 45000.26041666667));
  AssertEquals('6 pm 06 A', PspFormatDateTime('h am/pm', 45000.75) + ' ' + PspFormatDateTime('hh A/P', 45000.25));
  AssertEquals('29/02/2024', PspFormatDateTime('dd"/"mm"/"yyyy', 45351.0));
  AssertEquals('1-1-00 12.11.15', PspFormatDateTime('d/m/yy h.n.s', 36526.5078125));
  PspDecodeDay(0, Year, Month, Day, WeekDay);
  AssertEquals('1899-12-30 7', IntToStr(Year) + '-' + IntToStr(Month) + '-' + IntToStr(Day) + ' ' + IntToStr(WeekDay));
  PspDecodeDay(25569, Year, Month, Day, WeekDay);
  AssertEquals('1970-1-1 5', IntToStr(Year) + '-' + IntToStr(Month) + '-' + IntToStr(Day) + ' ' + IntToStr(WeekDay));
  AssertTrue(PspNow() > 46000.0);
  AssertTrue(PspToday() <= PspNow());
end;

initialization
  RegisterTest(TEngineTests);

end.
