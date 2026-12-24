{ Il motore delle pagine: inclusioni, before.psp, cache, oggetti della richiesta, errori riportati
  alla pagina. Le pagine sono scritte in una cartella temporanea. }
unit Engine.Tests;

interface

uses
  blaise.testing, SysUtils, StrUtils, DateUtils, Streams, IO.Files, Generics.Collections, psptranslate, psppaths,
  pspengine, pspformat, psphttp, pspsession, pspmultipart, pspmail, mailkit.core;

type
  TEngineTests = class(TTestCase)
  private
    FRoot, FOutside: string;
    FEngine: TPspEngine;
    FResponse: TPspPageResponse;
    procedure Put(const Name, Content: string);
    function Render(const Name, QueryName, QueryValue: string): string;
    function ErrorOf(const Name: string): string;
    function RouteError(const Pattern, Target: string): string;
    function Matched(const RawPath: string): string;
    function HeaderValue(const Name: string): string;
    function Visit(const Name: string; var Jar: string): string;
    function Offer(const Jar, Token: string): string;
    function CookieLine(const Name: string): string;
    function VisitError(const Name: string; var Jar: string): string;
    function Upload(const Name, Field, FileName, Kind, Data: string): string;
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
    procedure SessionLivesAcrossRequests;
    procedure SessionValuesBehaveLikeVariants;
    procedure PageObjectsInSessionAndApplication;
    procedure FormTokens;
    procedure OneSubmitTokens;
    procedure FlashIsReadOnce;
    procedure ApplicationIsShared;
    procedure ResponseControlsTheAnswer;
    procedure MissingPartsSaySo;
    procedure Utf8Characters;
    procedure UtilityFunctions;
    procedure DatesFromText;
    procedure StartupAndRoutes;
    procedure PublicAddress;
    procedure MailToAFolder;
    procedure MailToARelay;
    procedure VisitorAddress;
    procedure UploadedFiles;
    procedure SavedFiles;
    procedure SendsASavedFile;
    procedure ReducedImages;
    procedure DataFromAPage;
    procedure DataErrorsAndTheEndOfThePage;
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
    Output.Write(Pointer(Content), Length(Content));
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

{ Una visita con un barattolo di cookie: «nome=valore; nome=valore», aggiornato con quelli che la
  pagina manda. }
function TEngineTests.Visit(const Name: string; var Jar: string): string;
var
  Request: TPspPageRequest;
  Kept: TPspPairs;
  Index, Position, Ending: Int;
  CookieName, Line: string;
begin
  Request := TPspPageRequest.Create();
  Request.Path := '/' + Name;
  PspParseCookies(Jar, Request.Cookies);
  FResponse := TPspPageResponse.Create();
  FEngine.Render(FRoot + '/' + Name, Request, FResponse);
  Result := FResponse.Body;
  Kept := TPspPairs.Create();
  PspParseCookies(Jar, Kept);
  for Index := 0 to FResponse.CookieLines.Count - 1 do
  begin
    Line := FResponse.CookieLines[Index];
    CookieName := FResponse.CookieNames[Index];
    Ending := Pos(';', Line);
    if Ending < 0 then
      Ending := Length(Line);
    for Position := 0 to Kept.Names.Count - 1 do
      if Kept.Names[Position] = CookieName then
      begin
        Kept.Names.Delete(Position);
        Kept.Values.Delete(Position);
        Break;
      end;
    Kept.Add(CookieName, Copy(Line, Length(CookieName) + 1, Ending - Length(CookieName) - 1));
  end;
  Jar := '';
  for Index := 0 to Kept.Names.Count - 1 do
  begin
    if Index > 0 then
      Jar := Jar + '; ';
    Jar := Jar + Kept.Names[Index] + '=' + Kept.Values[Index];
  end;
end;

function TEngineTests.VisitError(const Name: string; var Jar: string): string;
begin
  Result := '';
  try
    Visit(Name, Jar);
  except
    on E: EPspError do
      Result := E.Message;
  end;
end;

function TEngineTests.CookieLine(const Name: string): string;
var
  Index: Int;
begin
  Result := '';
  for Index := 0 to FResponse.CookieNames.Count - 1 do
    if FResponse.CookieNames[Index] = Name then
      Result := FResponse.CookieLines[Index];
end;

procedure TEngineTests.SessionLivesAcrossRequests;
var
  Jar, Other, First, Line: string;
begin
  Put(FRoot + '/conta.psp', '<% Session[''visite''] := StrToIntDef(Session[''visite''], 0) + 1; %>'
    + '<%= Session[''visite''] %>|<%= Length(Session.SessionID) %>|<%= Session.Timeout %>');
  Put(FRoot + '/legge.psp', '[<%= Session[''visite''] %>]<%= Length(Session.SessionID) %>');
  Put(FRoot + '/rinnova.psp', '<% Session.Regenerate; %><%= Session[''visite''] %>');
  Put(FRoot + '/esce.psp', '<% Session.Abandon; %>[<%= Session[''visite''] %>]<%= Length(Session.SessionID) %>');
  Put(FRoot + '/durata.psp', '<% Session.Timeout := 5; %><%= Session.Timeout %>');
  Jar := '';
  { chi legge soltanto non apre una sessione e non riceve cookie }
  AssertEquals('[]0', Visit('legge.psp', Jar));
  AssertEquals('', Jar);
  AssertEquals(0, FEngine.Sessions.Count());
  AssertEquals('1|32|20', Visit('conta.psp', Jar));
  Line := CookieLine(PspSessionCookie);
  AssertTrue(Line, StartsStr(PspSessionCookie + '=', Line) and EndsStr('; Path=/; HttpOnly; SameSite=Lax', Line));
  First := Jar;
  AssertEquals('2|32|20', Visit('conta.psp', Jar));
  AssertEquals('il cookie si manda una volta sola', '', CookieLine(PspSessionCookie));
  AssertEquals('[2]32', Visit('legge.psp', Jar));
  { un altro visitatore ha la sua }
  Other := '';
  AssertEquals('1|32|20', Visit('conta.psp', Other));
  AssertTrue(Other <> Jar);
  AssertEquals(2, FEngine.Sessions.Count());
  { identificativo nuovo, stessi dati; il vecchio non vale più }
  AssertEquals('2', Visit('rinnova.psp', Jar));
  AssertTrue(Jar <> First);
  AssertTrue(CookieLine(PspSessionCookie) <> '');
  AssertEquals('[2]32', Visit('legge.psp', Jar));
  AssertEquals('[]0', Visit('legge.psp', First));
  AssertEquals('5', Visit('durata.psp', Jar));
  { scaduta: come se non ci fosse mai stata }
  FEngine.Sessions.ClockOverride := InstantNow().ToUnixMillis() + 6 * 60000;
  AssertEquals('[]0', Visit('legge.psp', Jar));
  FEngine.Sessions.ClockOverride := 0;
  AssertEquals('[1]32', Visit('legge.psp', Other));
  AssertEquals('[]0', Visit('esce.psp', Other));
  AssertEquals('', CookieLine(PspSessionCookie));
  AssertEquals('[]0', Visit('legge.psp', Other));
  { un identificativo inventato dal visitatore non diventa una sessione }
  Jar := PspSessionCookie + '=0123456789abcdef0123456789abcdef';
  AssertEquals('1|32|20', Visit('conta.psp', Jar));
  AssertTrue(Jar <> PspSessionCookie + '=0123456789abcdef0123456789abcdef');
end;

procedure TEngineTests.SessionValuesBehaveLikeVariants;
var
  Jar: string;
begin
  Put(FRoot + '/semina.psp', '<% Session[''n''] := 5; Session[''r''] := 2.5; Session[''b''] := True; Session[''s''] := ''testo'';'
    + ' Session[''num''] := ''42''; Session[''grande''] := 3000000000; %>ok');
  Jar := '';
  AssertEquals('ok', Visit('semina.psp', Jar));
  { tornano col loro tipo, e si scrivono }
  Put(FRoot + '/a.psp', '<%= Session[''n''] %>|<%= Session[''r''] %>|<%= Session[''b''] %>|<%= Session[''s''] %>|<%= Session[''mai''] %>|<%= Session[''grande''] %>');
  AssertEquals('5|2.5|True|testo||3000000000', Visit('a.psp', Jar));
  { prendono il tipo della variabile }
  Put(FRoot + '/b.psp', '<%! var N: Integer; S: string; R: Double; B: Boolean; %><% N := Session[''n'']; S := Session[''n'']; R := Session[''n'']; B := Session[''b'']; '
    + 'Write(N + 1); Write(''|'' + S + ''|''); Write(R / 2); if B then Write(''|vero''); N := Session[''num'']; Write(N + 1); N := Session[''r'']; Write(N); S := Session[''mai'']; Write(''['' + S + '']''); %>');
  AssertEquals('6|5|2.5|vero432[]', Visit('b.psp', Jar));
  { nelle operazioni: due testi restano testi, un testo accanto a un numero dev'essere un numero }
  Put(FRoot + '/c.psp', '<%= Session[''n''] + 1 %>|<%= Session[''n''] + Session[''r''] %>|<%= Session[''s''] + '' in coda'' %>|<%= Session[''num''] + 1 %>|'
    + '<%= Session[''num''] + Session[''num''] %>|<%= Session[''n''] * 2 %>|<%= -Session[''n''] %>|<%= Session[''mai''] + ''x'' %>|<%= Session[''n''] mod 2 %>');
  AssertEquals('6|7.5|testo in coda|43|4242|10|-5|x|1', Visit('c.psp', Jar));
  Put(FRoot + '/d.psp', '<%= Session[''mai''] = '''' %>|<%= Session[''n''] = 5 %>|<%= Session[''n''] = ''5'' %>|<%= Session[''num''] > 5 %>|<%= Session[''num''] > ''5'' %>|'
    + '<%= not Session[''b''] %>|<%= Session[''n''] > Session[''r''] %><% if Session[''b''] then Write(''|si''); if Session[''n''] then Write(''|si''); %>');
  AssertEquals('True|True|True|True|False|False|True|si|si', Visit('d.psp', Jar));
  { passati a funzioni e oggetti }
  Put(FRoot + '/e.psp', '<%! procedure Mostra(const Testo: string); begin Write(''['' + Testo + '']''); end; var Indice: Integer; %><% Mostra(Session[''n'']); Write(IntToStr(Session[''n''])); '
    + 'Write(Length(Session[''s''])); Write(UpperCase(Session[''s''])); Write(Server.HTMLEncode(Session[''n''])); Write(StrToIntDef(Session[''mai''], 7)); '
    + 'for Indice := 1 to Session[''n''] do Write(Indice); case Session[''n''] of 5: Write(''cinque''); else Write(''altro''); end; Session[''copia''] := Session[''n'']; Write(Session[''copia''] + 1); %>');
  AssertEquals('[5]55TESTO5712345cinque6', Visit('e.psp', Jar));
  { ciò che non si può convertire è un errore su quella riga, non un valore a caso }
  Put(FRoot + '/f1.psp', '<%! var N: Integer; %><% N := Session[''mai'']; %>');
  Put(FRoot + '/f2.psp', '<% Write(''testo '' + Session[''n'']); %>');
  Put(FRoot + '/f3.psp', '<% Session[''c''] := Session[''mai''] + 1; %>');
  Put(FRoot + '/f4.psp', '<% if Session[''mai''] then Write(''x''); %>');
  Put(FRoot + '/f5.psp', '<% if Session[''mai''] = 0 then Write(''x''); %>');
  Put(FRoot + '/f6.psp', '<% Inc(Session[''n'']); %>');
  AssertTrue('f1', Pos('errore di esecuzione', VisitError('f1.psp', Jar)) >= 0);
  AssertTrue('f2', Pos('errore di esecuzione', VisitError('f2.psp', Jar)) >= 0);
  AssertTrue('f3', Pos('errore di esecuzione', VisitError('f3.psp', Jar)) >= 0);
  AssertTrue('f4', Pos('errore di esecuzione', VisitError('f4.psp', Jar)) >= 0);
  AssertTrue('f5', Pos('errore di esecuzione', VisitError('f5.psp', Jar)) >= 0);
  AssertTrue(Pos('errore di compilazione', ErrorOf('f6.psp')) >= 0);
end;

{ Un oggetto di una classe della pagina messo in Session o in Application si ritrova in un'altra
  pagina: basta che la classe sia dichiarata dove la vedono tutte e due (qui before.psp). }
procedure TEngineTests.PageObjectsInSessionAndApplication;
var
  Jar, Other: string;
begin
  Put(FRoot + '/before.psp', '<%! type TRiga = class Nome: string; Quanti: Integer; end; '
    + 'TCarrello = class Righe: array of TRiga; procedure Aggiungi(const Articolo: string; Pezzi: Integer); function Pezzi: Integer; end; '
    + 'TVisite = class Quante: Integer; end; '
    + 'procedure TCarrello.Aggiungi(const Articolo: string; Pezzi: Integer); begin SetLength(Righe, Length(Righe) + 1); '
    + 'Righe[High(Righe)] := TRiga.Create; Righe[High(Righe)].Nome := Articolo; Righe[High(Righe)].Quanti := Pezzi; end; '
    + 'function TCarrello.Pezzi: Integer; var Indice: Integer; begin Result := 0; '
    + 'for Indice := 0 to High(Righe) do Result := Result + Righe[Indice].Quanti; end; '
    + 'function CarrelloDellaSessione: TCarrello; begin Result := Session[''carrello'']; '
    + 'if Result = nil then Result := TCarrello.Create; end; %>');
  Put(FRoot + '/pane.psp', '<%! var Carrello: TCarrello; %><% Carrello := CarrelloDellaSessione; Carrello.Aggiungi(''pane'', 2); '
    + 'Session[''carrello''] := Carrello; %>ok');
  Put(FRoot + '/latte.psp', '<%! var Carrello: TCarrello; %><% Carrello := CarrelloDellaSessione; Carrello.Aggiungi(''latte <1>'', 3); '
    + 'Session[''carrello''] := Carrello; Carrello.Aggiungi(''mai salvato'', 100); %>ok');
  Put(FRoot + '/mostra.psp', '<%! var Carrello: TCarrello; Indice: Integer; %><% Carrello := CarrelloDellaSessione; '
    + 'for Indice := 0 to High(Carrello.Righe) do Write(Carrello.Righe[Indice].Nome + ''='' + IntToStr(Carrello.Righe[Indice].Quanti) + '' ''); %>'
    + 'pezzi <%= Carrello.Pezzi %>');
  Put(FRoot + '/conta.psp', '<%! var Contatore: TVisite; %><% Application.Lock; Contatore := Application[''contatore'']; '
    + 'if Contatore = nil then Contatore := TVisite.Create; Inc(Contatore.Quante); Application[''contatore''] := Contatore; '
    + 'Application.Unlock; %><%= Contatore.Quante %>');
  Jar := '';
  { chi non ha ancora messo nulla trova nil, e non apre una sessione }
  AssertEquals('pezzi 0', Visit('mostra.psp', Jar));
  AssertEquals('', Jar);
  AssertEquals('ok', Visit('pane.psp', Jar));
  AssertEquals('ok', Visit('latte.psp', Jar));
  { ciò che si cambia dopo l'assegnazione non è salvato }
  AssertEquals('pane=2 latte <1>=3 pezzi 5', Visit('mostra.psp', Jar));
  { un altro visitatore ha il suo carrello; Application è di tutti }
  Other := '';
  AssertEquals('ok', Visit('pane.psp', Other));
  AssertEquals('pane=2 pezzi 2', Visit('mostra.psp', Other));
  AssertEquals('1', Visit('conta.psp', Jar));
  AssertEquals('2', Visit('conta.psp', Other));
end;

{ La pagina usa.psp con quei cookie e quel token nell'indirizzo: ciò che risponde. }
function TEngineTests.Offer(const Jar, Token: string): string;
var
  Request: TPspPageRequest;
begin
  Request := TPspPageRequest.Create();
  PspParseCookies(Jar, Request.Cookies);
  Request.Query.Add('o', Token);
  FResponse := TPspPageResponse.Create();
  FEngine.Render(FRoot + '/usa.psp', Request, FResponse);
  Result := FResponse.Body;
end;

{ Session.OnceToken e Session.CheckOnce: un modulo che non si può inviare due volte. }
procedure TEngineTests.OneSubmitTokens;
var
  Jar, First, Second: string;
  Before: Int;
begin
  Put(FRoot + '/unavolta.psp', '<%= Session.OnceToken %>');
  Put(FRoot + '/usa.psp', '<%= Session.CheckOnce(Request.QueryString(''o'')) %>');
  Before := FEngine.Sessions.Count();
  AssertEquals('False', Offer('', DupeString('a', 32)));
  AssertEquals('controllare non apre una sessione', Before, FEngine.Sessions.Count());
  Jar := '';
  First := Visit('unavolta.psp', Jar);
  AssertEquals(32, Length(First));
  AssertEquals('chiederlo apre la sessione', Before + 1, FEngine.Sessions.Count());
  AssertTrue(Jar, StartsStr(PspSessionCookie + '=', Jar));
  Second := Visit('unavolta.psp', Jar);
  AssertTrue('ognuno è diverso', First <> Second);
  AssertEquals('stessa sessione', Before + 1, FEngine.Sessions.Count());
  AssertEquals('False', Offer('', First));
  AssertEquals('True', Offer(Jar, First));
  AssertEquals('False', Offer(Jar, First));
  AssertEquals('False', Offer(Jar, ''));
  AssertEquals('True', Offer(Jar, Second));
  AssertEquals('False', Offer(Jar, Second));
end;

procedure TEngineTests.FormTokens;
var
  Jar, Token, Empty, Line, SessionToken: string;
  Request: TPspPageRequest;
begin
  Put(FRoot + '/modulo.psp', '<%= Session.CsrfToken %>');
  Put(FRoot + '/apre.psp', '<% Session[''utente''] := ''ada''; %><%= Session.CsrfToken %>');
  Put(FRoot + '/controlla.psp', '<%= Session.CheckCsrf(Request.QueryString(''t'')) %>');
  { senza sessione: un cookie col seme, la firma come token, nessuna sessione aperta }
  Jar := '';
  Token := Visit('modulo.psp', Jar);
  AssertEquals(40, Length(Token));
  Line := CookieLine(PspCsrfCookie);
  AssertTrue(Line, StartsStr(PspCsrfCookie + '=', Line) and EndsStr('; Path=/; HttpOnly; SameSite=Lax', Line));
  AssertEquals(0, FEngine.Sessions.Count());
  AssertEquals('stesso seme, stesso token', Token, Visit('modulo.psp', Jar));
  AssertEquals('il cookie c''è già', '', CookieLine(PspCsrfCookie));
  Request := TPspPageRequest.Create();
  PspParseCookies(Jar, Request.Cookies);
  Request.Query.Add('t', Token);
  FResponse := TPspPageResponse.Create();
  FEngine.Render(FRoot + '/controlla.psp', Request, FResponse);
  AssertEquals('True', FResponse.Body);
  Request := TPspPageRequest.Create();
  PspParseCookies(Jar, Request.Cookies);
  Request.Query.Add('t', Copy(Token, 0, 39) + 'x');
  FResponse := TPspPageResponse.Create();
  FEngine.Render(FRoot + '/controlla.psp', Request, FResponse);
  AssertEquals('False', FResponse.Body);
  { senza il cookie il token non vale: è ciò che ferma un altro sito }
  Request := TPspPageRequest.Create();
  Request.Query.Add('t', Token);
  FResponse := TPspPageResponse.Create();
  FEngine.Render(FRoot + '/controlla.psp', Request, FResponse);
  AssertEquals('False', FResponse.Body);
  Empty := '';
  AssertEquals('False', Visit('controlla.psp', Empty));
  { con la sessione: il token è della sessione, e quello del cookie vale ancora (il modulo può
    essere stato mostrato prima dell'accesso) }
  SessionToken := Visit('apre.psp', Jar);
  AssertEquals(32, Length(SessionToken));
  AssertEquals(SessionToken, Visit('modulo.psp', Jar));
  Request := TPspPageRequest.Create();
  PspParseCookies(Jar, Request.Cookies);
  Request.Query.Add('t', SessionToken);
  FResponse := TPspPageResponse.Create();
  FEngine.Render(FRoot + '/controlla.psp', Request, FResponse);
  AssertEquals('True', FResponse.Body);
  Request := TPspPageRequest.Create();
  PspParseCookies(Jar, Request.Cookies);
  Request.Query.Add('t', Token);
  FResponse := TPspPageResponse.Create();
  FEngine.Render(FRoot + '/controlla.psp', Request, FResponse);
  AssertEquals('True', FResponse.Body);
end;

procedure TEngineTests.FlashIsReadOnce;
var
  Jar, Empty: string;
begin
  Put(FRoot + '/lascia.psp', '<% SetFlash(''esito'', ''salvato''); SetFlash(''nota'', ''a=b''); SetFlash(''esito'', ''salvato due volte''); %>fatto');
  Put(FRoot + '/mostra.psp', '[<%= Flash(''esito'') %>][<%= Flash(''nota'') %>][<%= Flash(''manca'') %>][<%= Flash(''esito'') %>]');
  Put(FRoot + '/passa.psp', '<% SetFlash(''nuovo'', Flash(''esito'') + ''!''); %>[<%= Flash(''nuovo'') %>]');
  Jar := '';
  Empty := '';
  AssertEquals('senza sessione non c''è nulla, e non se ne apre una', '[][][][]', Visit('mostra.psp', Empty));
  AssertEquals('', Empty);
  AssertEquals('fatto', Visit('lascia.psp', Jar));
  AssertTrue(Jar <> '');
  AssertEquals('[salvato due volte][a=b][][salvato due volte]', Visit('mostra.psp', Jar));
  AssertEquals('letti una volta, non ci sono più', '[][][][]', Visit('mostra.psp', Jar));
  { ciò che si scrive si legge alla richiesta dopo, non in questa }
  AssertEquals('fatto', Visit('lascia.psp', Jar));
  AssertEquals('[]', Visit('passa.psp', Jar));
  Put(FRoot + '/nuovo.psp', '[<%= Flash(''nuovo'') %>][<%= Flash(''esito'') %>]');
  AssertEquals('[salvato due volte!][]', Visit('nuovo.psp', Jar));
  Put(FRoot + '/rotto.psp', '<% SetFlash(''a=b'', ''x''); %>');
  AssertTrue(Pos('Flash: nome non valido', ErrorOf('rotto.psp')) >= 0);
end;

procedure TEngineTests.ApplicationIsShared;
var
  First, Second: string;
begin
  Put(FRoot + '/visite.psp', '<% Application.Lock; Application[''visite''] := StrToIntDef(Application[''visite''], 0) + 1; '
    + 'Application.Unlock; %><%= Application[''visite''] %>|<%= Application.Contents(''visite'') %>');
  First := '';
  Second := '';
  AssertEquals('1|1', Visit('visite.psp', First));
  AssertEquals('2|2', Visit('visite.psp', Second));
  AssertEquals('non serve una sessione', '', First);
  { una pagina che finisce, o fallisce, col blocco preso non ferma le altre }
  Put(FRoot + '/dimentica.psp', '<% Application.Lock; Application.Lock; Application[''x''] := ''y''; %>ok');
  AssertEquals('ok', Visit('dimentica.psp', First));
  Put(FRoot + '/cade.psp', '<% Application.Lock; Write(1 div (Length(''a'') - 1)); %>');
  AssertTrue(Pos('divisione per zero', ErrorOf('cade.psp')) >= 0);
  Put(FRoot + '/libera.psp', '<% Application.Unlock; Application.Unlock; %>ok');
  AssertEquals('ok', Visit('libera.psp', First));
  AssertEquals('3|3', Visit('visite.psp', First));
  Put(FRoot + '/nome.psp', '<% Application[''''] := 1; %>');
  AssertTrue(Pos('Application: nome non valido', ErrorOf('nome.psp')) >= 0);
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
  Put(FRoot + '/modulo.psp', '<% Response.Flush; %>');
  AssertTrue(Pos('Response.flush non c''è ancora', ErrorOf('modulo.psp')) >= 0);
  Put(FRoot + '/inventato.psp', '<%= Request.Inventato %>');
  AssertTrue(Pos('errore di compilazione: request non ha il membro «inventato»', ErrorOf('inventato.psp')) >= 0);
end;

procedure TEngineTests.Utf8Characters;
begin
  Put(FRoot + '/utf8.psp', '<%= Utf8Length(''Zoë €'') %> <%= Utf8Length('''') %> [<%= Utf8Copy(''Zoë € fine'', 3, 3) %>]'
    + '[<%= Utf8Copy(''Zoë'', 3, 10) %>][<%= Utf8Copy(''Zoë'', 0, 2) %>][<%= Utf8Copy(''Zoë'', 4, 1) %>][<%= Utf8Copy(''Zoë'', 1, 0) %>]');
  AssertEquals('5 0 [ë €][ë][][][]', Render('utf8.psp', '', ''));
end;

{ Le funzioni di utilità, con i risultati misurati sulla versione per Free Pascal. }
procedure TEngineTests.UtilityFunctions;
begin
  Put(FRoot + '/numeri.psp', '<%= FormatNumber(1234567.891, 2, '','', ''.'') %> <%= FormatNumber(1.005, 2, '','', ''.'') %>'
    + ' <%= FormatNumber(-0.001, 2, '','', ''.'') %> <%= FormatNumber(-1234.5, 1, '','', ''.'') %> <%= FormatNumber(7, 0, '','', ''.'') %>'
    + ' <%= FormatMoney(123450, '','', ''.'') %> <%= FormatMoney(-5, '','', ''.'') %> <%= FormatMoney(0, ''.'', '''') %>'
    + ' <%= FormatFloat(''0.00'', 2.5) %> <%= FormatFloat(''#,##0.00'', 1234567.891) %> <%= FormatFloat(''0'', 7) %>');
  AssertEquals('1.234.567,89 1,01 0,00 -1.234,5 7 1.234,50 -0,05 0.00 2.50 1,234,567.89 7', Render('numeri.psp', '', ''));
  Put(FRoot + '/decimali.psp', '<%= FormatNumber(1, 11, '','', ''.'') %>');
  AssertTrue(ErrorOf('decimali.psp'), Pos('errore di esecuzione: FormatNumber: decimali fra 0 e 10', ErrorOf('decimali.psp')) >= 0);
  Put(FRoot + '/separatore.psp', '<%= FormatMoney(1, ''lungo'', ''.'') %>');
  AssertTrue(ErrorOf('separatore.psp'), Pos('FormatMoney: separatore troppo lungo', ErrorOf('separatore.psp')) >= 0);
  Put(FRoot + '/slug.psp', '[<%= UrlSlug(''  Tè  VERDE -- bio!  '') %>][<%= UrlSlug(''Straße Ærø Þór'') %>][<%= UrlSlug(''Łódź Čapek'') %>]'
    + '[<%= UrlSlug(''日本語 ok'') %>][<%= UrlSlug(''---'') %>][<%= Length(UrlSlug(Request.QueryString(''lungo''))) %>]');
  AssertEquals('[te-verde-bio][strasse-aero-thor][lodz-capek][ok][][80]',
    Render('slug.psp', 'lungo', DupeString('parola lunga ', 20)));
  { QrCode: il disegno SVG di pspqr (qr.tests.pas), col livello M se non lo si dice }
  Put(FRoot + '/qr.psp', '<%= Copy(QrCode(''PSP'', ''h''), 1, 62) %>|<%= Pos(''viewBox="0 0 29 29"'', QrCode(''PSP'')) > 0 %>|<%= QrCode(''PSP'') = QrCode(''PSP'', ''M'') %>'
    + '|<%= QrCode(''PSP'') = QrCode(''PSP'', ''H'') %>');
  AssertEquals('<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 29 29" wi|True|True|False', Render('qr.psp', '', ''));
  Put(FRoot + '/qr-vuoto.psp', '<%= QrCode('''') %>');
  AssertTrue(ErrorOf('qr-vuoto.psp'), Pos('QrCode: codice QR: testo vuoto', ErrorOf('qr-vuoto.psp')) >= 0);
  Put(FRoot + '/qr-livello.psp', '<%= QrCode(''a'', ''X'') %>');
  AssertTrue(ErrorOf('qr-livello.psp'), Pos('QrCode: livello di correzione L, M, Q o H', ErrorOf('qr-livello.psp')) >= 0);
  Put(FRoot + '/qr-argomenti.psp', '<%= QrCode() %>');
  AssertTrue(ErrorOf('qr-argomenti.psp'), Pos('QrCode: attesi 1 o 2 argomenti, trovati 0', ErrorOf('qr-argomenti.psp')) >= 0);
  Put(FRoot + '/campi.psp', '<%! procedure Dice(Valore: Boolean); begin if Valore then Write(''s'') else Write(''n''); end; %>'
    + '<% Dice(IsEmail(''ada@example.com'')); Dice(IsEmail(''a@b.c'')); Dice(IsEmail(''a..b@example.com'')); Dice(IsEmail(''a@-b.com''));'
    + ' Dice(IsDigits(''0123'')); Dice(IsDigits('''')); Dice(IsDigits(''12a'')); Dice(OnlyChars(''abba'', ''ab'')); Dice(OnlyChars(''abc'', ''ab'')); %>');
  AssertEquals('snnnsnnsn', Render('campi.psp', '', ''));
  { i controlli della libreria validator, per nome }
  Put(FRoot + '/controlli.psp', '<%! procedure Dice(Valore: Boolean); begin if Valore then Write(''s'') else Write(''n''); end; %>'
    + '<% Dice(IsValid(''iban'', ''IT60 X054 2811 1010 0000 0123 456'')); Dice(IsValid(''iban'', ''IT61X0542811101000000123456''));'
    + ' Dice(IsIban(''IT60X0542811101000000123456'')); Dice(IsUrl(''https://example.com/a?b=1'')); Dice(IsUrl(''example.com'')); %>'
    + '|<%= ValueFault(''iban'', ''IT61X0542811101000000123456'') %>|<%= CleanValue(''ittaxcode'', ''rssmra85t10a562s'') %>'
    + '|<%= ValueMessage(''itvat'', ''123'') %>|<%= CleanValue(''decimal'', ''12,50'') %>|<%= ValueFault(''date'', ''2026-02-31'') %>');
  AssertEquals('snssn|checkdigit|RSSMRA85T10A562S|La partita IVA ha 11 cifre.|12.50|invalid', Render('controlli.psp', '', ''));
  Put(FRoot + '/controllo-ignoto.psp', '<%= IsValid(''codice'', ''x'') %>');
  AssertTrue(ErrorOf('controllo-ignoto.psp'), Pos('non c''è un controllo di nome "codice"', ErrorOf('controllo-ignoto.psp')) >= 0);
  Put(FRoot + '/controllo-argomenti.psp', '<%= IsValid(''iban'') %>');
  AssertTrue(ErrorOf('controllo-argomenti.psp'), Pos('IsValid', ErrorOf('controllo-argomenti.psp')) >= 0);
  Put(FRoot + '/caso.psp', '<%! var Giro, Fuori, Numero: Integer; %><% for Giro := 1 to 500 do begin Numero := RandomNumber(7);'
    + ' if (Numero < 0) or (Numero > 6) then Fuori := Fuori + 1; end; %><%= Fuori %> <%= RandomNumber(1) %>');
  AssertEquals('0 0', Render('caso.psp', '', ''));
  Put(FRoot + '/zero.psp', '<%= RandomNumber(0) %>');
  AssertTrue(ErrorOf('zero.psp'), Pos('RandomNumber: il massimo dev''essere almeno 1', ErrorOf('zero.psp')) >= 0);
end;

{ I tipi delle date sono quelli di Blaise (DateUtils); la pagina di tutti i casi è tests/pagine/date-tipi.psp. }
procedure TEngineTests.DatesFromText;
begin
  Put(FRoot + '/date.psp', '<%! var Giorno, Altro: TDate; Momento: TDateTime; %>'
    + '<% Giorno := ParseDate(''2026-12-09''); Altro := Giorno; Altro.Day := 31; Momento := ParseDateTime(''2026-12-09T08:30:15''); Momento.Time.Hour := 9; %>'
    + '<%= Giorno.ToString() %> <%= Altro.ToString %> <%= Momento.ToString() %> <%= DateAddDays(Giorno, 1).ToString() %>'
    + ' <%= FormatDateTime(''dd"/"mm"/"yyyy hh":"nn'', Momento) %> <%= Giorno.DayOfWeek() %> <%= MakeDate(2024, 2, 1).DaysInMonth() %>'
    + ' <%= InstantNow().ToUtcDateTime().Date.Year > 2025 %>');
  AssertEquals('2026-12-09 2026-12-31 2026-12-09T09:30:15 2026-12-10 09/12/2026 09:30 3 29 True', Render('date.psp', '', ''));
  { i controlli che Blaise non fa: una data che non esiste, testo in coda }
  Put(FRoot + '/controlli.psp', '<%= IsDate(''2024-02-29'') %> <%= IsDate(''2026-02-30'') %> <%= IsDate(''2026-12-09x'') %> <%= IsTime(''08:30:00'') %>'
    + ' <%= IsTime(''08:60:00'') %> <%= IsDateTime(''2026-12-09T08:30:00'') %> <%= IsValidDate(MakeDate(2026, 4, 31)) %> <%= IsValidDate(MakeDate(2026, 4, 30)) %>'
    + ' <%= IsValidTime(MakeTime(24, 0, 0)) %>');
  AssertEquals('True False False True False True False True False', Render('controlli.psp', '', ''));
  Put(FRoot + '/non-data.psp', '<%= ParseDate(''non una data'').ToString() %>');
  AssertTrue(ErrorOf('non-data.psp'), Pos('errore di esecuzione: parsedate: attesa una cifra', ErrorOf('non-data.psp')) >= 0);
  Put(FRoot + '/due.psp', '<%= ParseDateTime(''yyyy-mm-dd'', ''2026-12-09'').ToString() %>');
  AssertTrue(ErrorOf('due.psp'), Pos('ParseDateTime: attesi 1 argomenti, trovati 2', ErrorOf('due.psp')) >= 0);
  Put(FRoot + '/membro.psp', '<%! var Giorno: TDate; %><%= Giorno.Settimana %>');
  AssertTrue(ErrorOf('membro.psp'), Pos('il record non ha il campo «settimana»', ErrorOf('membro.psp')) >= 0);
  Put(FRoot + '/tipo.psp', '<%! var Giorno: TDate; %><% Giorno := MakeTime(1, 2, 3); %>');
  AssertTrue(ErrorOf('tipo.psp'), Pos('tipo non compatibile: atteso tdate, trovato record', ErrorOf('tipo.psp')) >= 0);
  Put(FRoot + '/altro.psp', '<%= DateAddDays(MakeTime(1, 2, 3), 1).ToString() %>');
  AssertTrue(ErrorOf('altro.psp'), Pos('DateAddDays: atteso un TDate', ErrorOf('altro.psp')) >= 0);
  Put(FRoot + '/formato.psp', '<%= FormatDateTime(''yyyy'', 45000) %>');
  AssertTrue(ErrorOf('formato.psp'), Pos('FormatDateTime: il secondo argomento dev''essere un TDate, un TTime o un TDateTime', ErrorOf('formato.psp')) >= 0);
  Put(FRoot + '/vecchia.psp', '<%= Now %>');
  AssertTrue(ErrorOf('vecchia.psp'), Pos('identificatore sconosciuto: now', ErrorOf('vecchia.psp')) >= 0);
  Put(FRoot + '/doppio.psp', '<%! type TDate = record Giorno: Integer; end; %>ok');
  AssertTrue(ErrorOf('doppio.psp'), Pos('identificatore doppio: tdate', ErrorOf('doppio.psp')) >= 0);
end;

function TEngineTests.RouteError(const Pattern, Target: string): string;
begin
  Result := '';
  try
    FEngine.AddRoute(Pattern, Target);
  except
    on E: Exception do
      Result := E.Message;
  end;
end;

{ La pagina e i parametri trovati per un indirizzo: "pagina nome=valore …", o '' se nessuno. }
function TEngineTests.Matched(const RawPath: string): string;
var
  Params: TPspPairs;
  Target: string;
  Index: Int;
begin
  Params := TPspPairs.Create();
  if not FEngine.MatchRoute(RawPath, Target, Params) then
    Exit('');
  Result := Target;
  for Index := 0 to Params.Names.Count - 1 do
    Result := Result + ' ' + Params.Names[Index] + '=' + Params.Values[Index];
end;

{ global.psp gira una volta all'avvio; solo lì si definiscono gli indirizzi con parametri. }
procedure TEngineTests.StartupAndRoutes;
var
  Problem: string;
begin
  Put(FRoot + '/prodotto.psp', 'id <%= Request.QueryString(''id'') %> avvio <%= Application[''avvio''] %>');
  Put(FRoot + '/articolo.psp', 'articolo');
  Put(FRoot + '/global.psp', '<% Application[''avvio''] := ''fatto''; Server.Route(''/prodotto/{id}'', ''/prodotto.psp'');'
    + ' Server.Route(''/blog/{anno}/{titolo}'', ''/articolo.psp''); Server.Route(''/fisso/qui'', ''/articolo.psp''); %>');
  FEngine.RenderStartup(FRoot + '/global.psp');
  AssertEquals(3, FEngine.RouteCount());
  AssertEquals('id 42 avvio fatto', Render('prodotto.psp', 'id', '42'));
  AssertEquals('/prodotto.psp id=42', Matched('/prodotto/42'));
  AssertEquals('/prodotto.psp id=caffè & tè', Matched('/prodotto/caff%C3%A8%20%26%20t%C3%A8'));
  AssertEquals('/prodotto.psp id=a/b+c', Matched('/prodotto/a%2Fb+c'));
  AssertEquals('/articolo.psp anno=2026 titolo=ciao', Matched('/blog/2026/ciao'));
  AssertEquals('/articolo.psp', Matched('/fisso/qui'));
  AssertEquals('', Matched('/prodotto'));
  AssertEquals('', Matched('/prodotto/'));
  AssertEquals('', Matched('/prodotto/42/'));
  AssertEquals('', Matched('/PRODOTTO/42'));
  AssertEquals('', Matched('/prodotto/%zz'));
  AssertEquals('', Matched('/prodotto/%0A'));
  AssertEquals('', Matched('/blog/2026'));
  AssertEquals('', Matched('prodotto/42'));
  { a server avviato l'elenco non cambia più }
  Put(FRoot + '/tardi.psp', '<% Server.Route(''/tardi/{id}'', ''/prodotto.psp''); %>');
  AssertTrue(ErrorOf('tardi.psp'), Pos('Server.Route: gli indirizzi si definiscono solo in global.psp', ErrorOf('tardi.psp')) >= 0);
  AssertEquals(3, FEngine.RouteCount());
  AssertTrue(Pos('già definito', RouteError('/prodotto/{id}', '/prodotto.psp')) >= 0);
  AssertTrue(Pos('pagina che non esiste', RouteError('/altro/{id}', '/manca.psp')) >= 0);
  AssertTrue(Pos('pagina che non esiste', RouteError('/altro/{id}', '/global.psp')) >= 0);
  AssertTrue(Pos('almeno un segmento', RouteError('/', '/prodotto.psp')) >= 0);
  AssertTrue(Pos('almeno un segmento', RouteError('senza-barra', '/prodotto.psp')) >= 0);
  AssertTrue(Pos('parametro ripetuto', RouteError('/a/{id}/{ID}', '/prodotto.psp')) >= 0);
  AssertTrue(Pos('nome di parametro non valido', RouteError('/a/{un-id}', '/prodotto.psp')) >= 0);
  AssertTrue(Pos('segmento vuoto o nascosto', RouteError('/a//b', '/prodotto.psp')) >= 0);
  AssertTrue(Pos('segmento vuoto o nascosto', RouteError('/a/.b', '/prodotto.psp')) >= 0);
  AssertTrue(Pos('carattere non ammesso', RouteError('/a/b c', '/prodotto.psp')) >= 0);
  AssertEquals(3, FEngine.RouteCount());
  { un avvio ripetuto dimentica gli indirizzi di prima; un errore arriva a chi avvia }
  Put(FRoot + '/global.psp', '<% Server.Route(''/solo/{id}'', ''/prodotto.psp''); Server.Route(''/rotto/{id}'', ''/manca.psp''); %>');
  Problem := '';
  try
    FEngine.RenderStartup(FRoot + '/global.psp');
  except
    on E: Exception do
      Problem := E.Message;
  end;
  AssertTrue(Problem, Pos('/rotto/{id} porta a una pagina che non esiste: /manca.psp', Problem) >= 0);
  AssertEquals(1, FEngine.RouteCount());
  AssertEquals('', Matched('/prodotto/42'));
  AssertEquals('/prodotto.psp id=7', Matched('/solo/7'));
end;

procedure TEngineTests.PublicAddress;
var
  Problem: string;
begin
  Put(FRoot + '/dove.psp', '[<%= Server.PublicUrl %>]');
  AssertEquals('[]', Render('dove.psp', '', ''));
  FEngine.SetPublicUrl('  HTTPS://Negozio.Example:8443/ ');
  AssertEquals('[https://negozio.example:8443]', Render('dove.psp', '', ''));
  AssertEquals('http://localhost', PspPublicUrl('http://localhost//'));
  Problem := '';
  try PspPublicUrl('negozio.example'); except on E: Exception do Problem := E.Message; end;
  AssertTrue(Problem, Pos('deve cominciare con http:// o https://', Problem) >= 0);
  Problem := '';
  try PspPublicUrl('https://negozio.example/negozio'); except on E: Exception do Problem := E.Message; end;
  AssertTrue(Problem, Pos('niente percorso', Problem) >= 0);
  Problem := '';
  try PspPublicUrl('https://negozio.example:99999'); except on E: Exception do Problem := E.Message; end;
  AssertTrue(Problem, Pos('porta non valida', Problem) >= 0);
  Problem := '';
  try PspPublicUrl('https://-negozio.example'); except on E: Exception do Problem := E.Message; end;
  AssertTrue(Problem, Pos('host non valido', Problem) >= 0);
  Problem := '';
  try PspPublicUrl('https://a"><script>.example'); except on E: Exception do Problem := E.Message; end;
  AssertTrue(Problem, Problem <> '');
end;

{ Il messaggio della cartella che contiene Marker; '' se non c'è. }
function MailWith(const Folder, Marker: string): string;
var
  Names: TList<TDirEntry>;
  Index: Int;
  Content: string;
begin
  Result := '';
  Names := ListDirectory(Folder);
  for Index := 0 to Names.Count - 1 do
    if EndsStr('.eml', Names[Index].Name) then
    begin
      Content := PspReadFile(Folder + '/' + Names[Index].Name);
      if Pos(Marker, Content) >= 0 then
        Result := Content;
    end;
end;

{ Server.SendMail consegna in una cartella un file per messaggio; gli usi sbagliati sono errori. }
procedure TEngineTests.MailToAFolder;
const
  RichRefusals: array[0..5] of string = ('Server.MailCc: indirizzo non valido', 'Server.MailReplyTo: indirizzo non valido',
    'Server.MailAttach: il nome dell''allegato non può contenere barre', 'Server.MailAttach: tipo dell''allegato non valido',
    'Server.MailAttachUpload: ', 'Server.MailAttach: nome dell''allegato vuoto');
var
  Names: TList<TDirEntry>;
  Message, Problem, Rich: string;
  Index: Int;
begin
  Put(FRoot + '/posta.psp', '<% if Server.MailEnabled then Write(''si'') else Write(''no''); %>'
    + '<% if Request.QueryString(''a'') <> '''' then if Server.SendMail(Request.QueryString(''a''), ''Conferma: è così'', ''Grazie.'' + #10 + ''Totale: 166,70 €'') then Write('' spedito''); %>');
  AssertEquals('no', Render('posta.psp', '', ''));
  AssertTrue(ErrorOf('posta.psp') = '');
  Problem := '';
  try Render('posta.psp', 'a', 'ada@example.com'); except on E: Exception do Problem := E.Message; end;
  AssertTrue(Problem, Pos('Server.SendMail: posta non configurata', Problem) >= 0);
  Problem := '';
  try FEngine.Mailer.SetTarget('posta:qui'); except on E: Exception do Problem := E.Message; end;
  AssertTrue(Problem, Pos('atteso smtp://host[:porta] oppure dir:/percorso', Problem) >= 0);
  Problem := '';
  try FEngine.Mailer.SetTarget('dir:' + FOutside + '/manca'); except on E: Exception do Problem := E.Message; end;
  AssertTrue(Problem, Pos('la cartella non esiste', Problem) >= 0);
  FEngine.Mailer.SetTarget('dir:' + FOutside);
  AssertEquals('no', Render('posta.psp', '', ''));
  FEngine.Mailer.From := 'ordini@example.com';
  AssertEquals('si spedito', Render('posta.psp', 'a', 'ada@example.com'));
  Names := ListDirectory(FOutside);
  AssertEquals(1, Names.Count);
  AssertTrue(Names[0].Name, EndsStr('.eml', Names[0].Name));
  Message := PspReadFile(FOutside + '/' + Names[0].Name);
  AssertTrue(Message, StartsStr('Date: ', Message));
  AssertTrue(Message, Pos(#13#10 + 'From: <ordini@example.com>' + #13#10 + 'To: <ada@example.com>' + #13#10
    + 'Subject: =?UTF-8?B?Q29uZmVybWE6IMOoIGNvc8Os?=' + #13#10 + 'Message-ID: <', Message) > 0);
  AssertTrue(Message, Pos('@example.com>' + #13#10 + 'MIME-Version: 1.0' + #13#10 + 'Content-Type: text/plain; charset=utf-8'
    + #13#10 + 'Content-Transfer-Encoding: base64' + #13#10 + #13#10 + 'R3JhemllLgpUb3RhbGU6IDE2Niw3MCDigqw=' + #13#10, Message) > 0);
  Problem := '';
  try Render('posta.psp', 'a', 'ada@example.com' + #13#10 + 'Bcc: altri@example.com'); except on E: Exception do Problem := E.Message; end;
  AssertTrue(Problem, Pos('indirizzo del destinatario non valido', Problem) >= 0);
  { ciò che si prepara prima di SendMail: HTML, a chi rispondere, copie, allegati; vale per un messaggio solo }
  Put(FRoot + '/ricca.psp', '<% Server.MailHtml(''<p>Grazie, <b>Ada</b>.</p>''); Server.MailReplyTo(''assistenza@example.com''); '
    + 'Server.MailCc(''copia@example.com''); Server.MailBcc(''archivio@example.com''); '
    + 'Server.MailAttach(''ordine è.csv'', '''', ''codice;pezzi'' + #13#10 + ''BT1;2''); '
    + 'Server.MailAttach(''dati.bin'', ''application/x-prova'', ''abc''); '
    + 'if Server.SendMail(''ada@example.com'', ''Ricca'', ''Grazie, Ada.'') then Write(''uno ''); '
    + 'if Server.SendMail(''ada@example.com'', ''Semplice'', ''Solo testo'') then Write(''due''); %>');
  AssertEquals('uno due', Render('ricca.psp', '', ''));
  Rich := MailWith(FOutside, 'Subject: Ricca');
  AssertTrue(Rich, Pos('Bcc: <archivio@example.com>' + #13#10 + 'Date: ', Rich) = 0);
  AssertTrue(Rich, Pos(#13#10 + 'Cc: <copia@example.com>' + #13#10, Rich) > 0);
  AssertTrue(Rich, Pos(#13#10 + 'Reply-To: <assistenza@example.com>' + #13#10, Rich) > 0);
  AssertTrue(Rich, Pos('Content-Type: multipart/mixed; boundary="', Rich) > 0);
  AssertTrue(Rich, Pos('Content-Type: multipart/alternative; boundary="', Rich) > 0);
  AssertTrue(Rich, Pos('Content-Type: text/html; charset=utf-8', Rich) > 0);
  AssertTrue(Rich, Pos('Content-Type: text/csv', Rich) > 0);
  AssertTrue(Rich, Pos('Content-Type: application/x-prova', Rich) > 0);
  AssertTrue(Rich, Pos('filename="dati.bin"', Rich) > 0);
  AssertTrue(Rich, Pos('YWJj', Rich) > 0);
  { il secondo messaggio della stessa pagina è di nuovo di solo testo, senza copie }
  Rich := MailWith(FOutside, 'Subject: Semplice');
  AssertEquals(-1, Pos('multipart', Rich));
  AssertEquals(-1, Pos('Cc:', Rich));
  AssertEquals(-1, Pos('Reply-To:', Rich));
  { gli usi sbagliati sono errori della pagina, col nome del metodo }
  Put(FRoot + '/sbagli.psp', '<%! var Quale: string; %><% Quale := Request.QueryString(''n''); '
    + 'if Quale = ''1'' then Server.MailCc(''non un indirizzo''); '
    + 'if Quale = ''2'' then Server.MailReplyTo(''ada@example.com'' + #13#10 + ''Bcc: altri@example.com''); '
    + 'if Quale = ''3'' then Server.MailAttach(''../../etc/passwd'', '''', ''x''); '
    + 'if Quale = ''4'' then Server.MailAttach(''nota.txt'', ''text/plain'' + #13#10 + ''X-Altro: 1'', ''x''); '
    + 'if Quale = ''5'' then Server.MailAttachUpload(''manca.pdf''); '
    + 'if Quale = ''6'' then Server.MailAttach('''', '''', ''x''); %>');
  for Index := 1 to 6 do
  begin
    Problem := '';
    try Render('sbagli.psp', 'n', IntToStr(Index)); except on E: Exception do Problem := E.Message; end;
    AssertTrue(IntToStr(Index) + ': ' + Problem, Pos(RichRefusals[Index - 1], Problem) >= 0);
  end;
  Put(FRoot + '/troppe-copie.psp', '<%! var Giro: Integer; %><% for Giro := 1 to 11 do Server.MailBcc(''copia'' + IntToStr(Giro) + ''@example.com''); %>');
  Problem := '';
  try Render('troppe-copie.psp', '', ''); except on E: Exception do Problem := E.Message; end;
  AssertTrue(Problem, Pos('Server.MailBcc: al più 10 copie per messaggio', Problem) >= 0);
  Put(FRoot + '/troppi-allegati.psp', '<%! var Giro: Integer; %><% for Giro := 1 to 6 do Server.MailAttach(''nota'' + IntToStr(Giro) + ''.txt'', '''', ''x''); %>');
  Problem := '';
  try Render('troppi-allegati.psp', '', ''); except on E: Exception do Problem := E.Message; end;
  AssertTrue(Problem, Pos('Server.MailAttach: al più 5 allegati per messaggio', Problem) >= 0);
  Put(FRoot + '/troppi.psp', '<%! var Giro: Integer; %><% for Giro := 1 to 6 do Server.SendMail(''ada@example.com'', ''Oggetto'', ''Testo''); %>');
  Problem := ErrorOf('troppi.psp');
  AssertTrue(Problem, Pos('al più 5 messaggi per pagina', Problem) >= 0);
  Put(FRoot + '/a-capo.psp', '<% Server.SendMail(''ada@example.com'', ''Oggetto'' + #13#10 + ''Bcc: altri@example.com'', ''Testo''); %>');
  AssertTrue(ErrorOf('a-capo.psp'), Pos('non può contenere a capo', ErrorOf('a-capo.psp')) >= 0);
  { uno di prima, i due di ricca.psp, i cinque di troppi.psp }
  AssertEquals(8, ListDirectory(FOutside).Count);
end;

{ --mail=smtp://host[:porta]: gli indirizzi accettati e rifiutati, e un relay che non c'è: la
  pagina lo sa (False), il motivo va a chi guarda il registro. Il dialogo vero è in server.snapshots.pas. }
procedure TEngineTests.MailToARelay;
const
  Wrong: array[0..7] of string = ('smtp://', 'smtp://utente:parola@host', 'smtp://host/percorso', 'smtp://host:0',
    'smtp://host:65536', 'smtp://host:25x', 'smtp://host:', 'smtp://:25');
  Reason: array[0..7] of string = ('--mail: atteso smtp://host', 'solo sotto TLS',
    '--mail: atteso smtp://host', 'porta non valida', 'porta non valida', 'porta non valida',
    'porta non valida', 'nome dell''host non valido');
var
  Problem: string;
  Index: Int;
begin
  for Index := 0 to 7 do
  begin
    Problem := '';
    try FEngine.Mailer.SetTarget(Wrong[Index]); except on E: Exception do Problem := E.Message; end;
    AssertTrue(Wrong[Index] + ': ' + Problem, Pos(Reason[Index], Problem) >= 0);
  end;
  Problem := '';
  try FEngine.Mailer.SetTarget('smtp://host_strano'); except on E: Exception do Problem := E.Message; end;
  AssertTrue(Problem, Pos('nome dell''host non valido', Problem) >= 0);
  FEngine.Mailer.SetTarget('smtp://posta.example.org');
  AssertEquals('posta.example.org', FEngine.Mailer.Host);
  AssertEquals(25, FEngine.Mailer.Port);
  AssertEquals('smtp', FEngine.Mailer.Scheme());
  { col TLS: dall'inizio (465) oppure dopo STARTTLS (587) }
  FEngine.Mailer.SetTarget('smtps://posta.example.org');
  AssertEquals(465, FEngine.Mailer.Port);
  AssertEquals('smtps', FEngine.Mailer.Scheme());
  FEngine.Mailer.SetTarget('smtp+starttls://posta.example.org');
  AssertEquals(587, FEngine.Mailer.Port);
  AssertEquals('smtp+starttls', FEngine.Mailer.Scheme());
  FEngine.Mailer.SetTarget('smtps://posta.example.org:2465');
  AssertEquals(2465, FEngine.Mailer.Port);
  Problem := '';
  { l'utente del relay: solo sotto TLS; la parola d'ordine nell'indirizzo o data dopo }
  FEngine.Mailer.SetTarget('smtps://utente@posta.example.org');
  AssertEquals('utente', FEngine.Mailer.User);
  AssertEquals('posta.example.org', FEngine.Mailer.Host);
  AssertFalse(FEngine.Mailer.HasPassword());
  AssertTrue(Pos('manca la parola d''ordine', FEngine.Mailer.AccountProblem()) >= 0);
  FEngine.Mailer.SetPassword('segreta');
  AssertEquals('', FEngine.Mailer.AccountProblem());
  FEngine.Mailer.SetTarget('smtp+starttls://info%40example.org:due%3Apunti%40@posta.example.org:2587');
  AssertEquals('info@example.org', FEngine.Mailer.User);
  AssertTrue(FEngine.Mailer.HasPassword());
  AssertEquals(2587, FEngine.Mailer.Port);
  { un indirizzo di posta come utente, scritto com'è: l'host comincia dopo l'ultima @ }
  FEngine.Mailer.SetTarget('smtps://info@example.org:con@dentro:e:due:punti@posta.example.org');
  AssertEquals('info@example.org', FEngine.Mailer.User);
  AssertEquals('posta.example.org', FEngine.Mailer.Host);
  AssertTrue(FEngine.Mailer.HasPassword());
  AssertEquals('', FEngine.Mailer.AccountProblem());
  { un indirizzo senza utente toglie quello di prima; una parola senza utente si dice }
  FEngine.Mailer.SetTarget('smtps://posta.example.org');
  AssertEquals('', FEngine.Mailer.User);
  AssertFalse(FEngine.Mailer.HasPassword());
  FEngine.Mailer.SetPassword('segreta');
  AssertTrue(Pos('manca l''utente', FEngine.Mailer.AccountProblem()) >= 0);
  FEngine.Mailer.SetPassword('');
  { in chiaro mai, e il rifiuto non ripete né l'utente né la parola }
  Problem := '';
  try FEngine.Mailer.SetTarget('smtp://utente:segreta@posta.example.org'); except on E: Exception do Problem := E.Message; end;
  AssertTrue(Problem, Pos('solo sotto TLS', Problem) >= 0);
  AssertEquals(-1, Pos('segreta', Problem));
  Problem := '';
  try FEngine.Mailer.SetTarget('smtps://utente:segreta%ZZ@posta.example.org'); except on E: Exception do Problem := E.Message; end;
  AssertTrue(Problem, Pos('scritti male in smtps://posta.example.org', Problem) >= 0);
  AssertEquals(-1, Pos('segreta', Problem));
  Problem := '';
  try FEngine.Mailer.SetTarget('smtps://utente:segreta@posta.example.org:99999'); except on E: Exception do Problem := E.Message; end;
  AssertTrue(Problem, Pos('porta non valida in smtps://posta.example.org:99999', Problem) >= 0);
  AssertEquals(-1, Pos('segreta', Problem));
  AssertEquals('', FEngine.Mailer.User);
  Problem := '';
  try FEngine.Mailer.SetCaFile(FOutside + '/manca.pem'); except on E: Exception do Problem := E.Message; end;
  AssertTrue(Problem, Pos('--mail-ca: il file non esiste', Problem) >= 0);
  { una cartella dopo un relay: niente schema }
  FEngine.Mailer.SetTarget('dir:' + FOutside);
  AssertEquals('', FEngine.Mailer.Scheme());
  FEngine.Mailer.SetTarget('smtp://127.0.0.1:1');
  AssertEquals('127.0.0.1', FEngine.Mailer.Host);
  AssertEquals(1, FEngine.Mailer.Port);
  AssertTrue(not FEngine.Mailer.Configured());
  FEngine.Mailer.From := 'ordini@example.com';
  AssertTrue(FEngine.Mailer.Configured());
  { sulla porta 1 non ascolta nessuno }
  AssertTrue(not FEngine.Mailer.Send('ada@example.com', 'Oggetto', 'Testo', Problem));
  AssertEquals('posta, 127.0.0.1:1: connessione non riuscita', Problem);
  FEngine.Mailer.SetTarget('smtp://non.esiste.invalid');
  AssertTrue(not FEngine.Mailer.Send('ada@example.com', 'Oggetto', 'Testo', Problem));
  AssertEquals('posta, non.esiste.invalid:25: nome dell''host non trovato', Problem);
  Put(FRoot + '/relay.psp', '<% if Server.SendMail(''ada@example.com'', ''Oggetto'', ''Testo'') then Write(''spedito'') else Write(''non spedito''); %>');
  FEngine.Mailer.SetTarget('smtp://127.0.0.1:1');
  AssertEquals('non spedito', Render('relay.psp', '', ''));
  { i motivi che dà la libreria, in italiano }
  AssertEquals('destinatario rifiutato: risposta 550 (5.1.1 sconosciuto)', PspMailText(mfRecipient, 550, 'ada@example.com 5.1.1 sconosciuto', 'h:25'));
  AssertEquals('destinatario rifiutato: risposta 550', PspMailText(mfRecipient, 550, 'ada@example.com', 'h:25'));
  AssertEquals('messaggio rifiutato: risposta 452 (4.2.2 casella piena)', PspMailText(mfData, 452, '4.2.2 casella piena', 'h:25'));
  AssertEquals('connessione non riuscita', PspMailText(mfConnect, 0, 'h:25', 'h:25'));
  AssertEquals('il server ha chiuso la connessione', PspMailText(mfConnect, 0, 'the server closed the connection', 'h:25'));
  AssertEquals('il server non risponde (tempo massimo superato)', PspMailText(mfTimeout, 0, '', 'h:25'));
  AssertEquals('il server non offre STARTTLS', PspMailText(mfNoStartTls, 0, '', 'h:25'));
  AssertEquals('TLS non riuscito: certificate verify failed', PspMailText(mfTls, 0, 'certificate verify failed', 'h:25'));
  AssertEquals('saluto rifiutato: risposta 554 (no)', PspMailText(mfGreeting, 554, 'no', 'h:25'));
end;

{ REMOTE_ADDR: l'indirizzo della connessione, o l'ultimo di X-Forwarded-For se ci si fida del proxy. }
procedure TEngineTests.VisitorAddress;
var
  Request: TPspPageRequest;
begin
  AssertEquals('127.0.0.1', PspClientAddress('127.0.0.1', '203.0.113.7', False));
  AssertEquals('203.0.113.7', PspClientAddress('127.0.0.1', '203.0.113.7', True));
  AssertEquals('203.0.113.7', PspClientAddress('127.0.0.1', '198.51.100.1, 203.0.113.7 ', True));
  AssertEquals('2001:db8::1', PspClientAddress('127.0.0.1', '2001:db8::1', True));
  AssertEquals('127.0.0.1', PspClientAddress('127.0.0.1', '', True));
  AssertEquals('127.0.0.1', PspClientAddress('127.0.0.1', '203.0.113.7,', True));
  AssertEquals('127.0.0.1', PspClientAddress('127.0.0.1', '203.0.113.7, <script>', True));
  AssertEquals('127.0.0.1', PspClientAddress('127.0.0.1', DupeString('1', 46), True));
  Put(FRoot + '/chi.psp', '[<%= Request.ServerVariables(''REMOTE_ADDR'') %>]');
  Request := TPspPageRequest.Create();
  Request.RemoteAddr := '203.0.113.7';
  FResponse := TPspPageResponse.Create();
  FEngine.Render(FRoot + '/chi.psp', Request, FResponse);
  AssertEquals('[203.0.113.7]', FResponse.Body);
end;

{ DB e TPspQuery dalle pagine, su una base fuori dalla radice. }
procedure TEngineTests.DataFromAPage;
var
  Jar: string;
begin
  FEngine.Databases.Add('prova', FOutside + '/prova.sqlite');
  Put(FRoot + '/crea.psp', '<% DB.Prepare(''prova'', ''create table voci (id integer primary key, nome text, prezzo real, categoria integer)'');'
    + ' Write(DB.Execute); %>');
  AssertEquals('0', Render('crea.psp', '', ''));
  Put(FRoot + '/aggiungi.psp', '<% DB.Prepare(''prova'', ''insert into voci (nome, prezzo, categoria) values (:nome, :prezzo, :categoria)'');'
    + ' DB.Param(''nome'', Request.QueryString(''nome'')); DB.Param(''prezzo'', 1.5); DB.Param(''categoria'', Length(Request.QueryString(''nome'')));'
    + ' Write(DB.Execute); Write('' '' + IntToStr(DB.LastId(''prova''))); %>');
  AssertEquals('1 1', Render('aggiungi.psp', 'nome', 'Tè <verde>'));
  AssertEquals('1 2', Render('aggiungi.psp', 'nome', 'Caffè'));
  Put(FRoot + '/elenco.psp', '<%! var Somma: Double; %><% DB.Prepare(''prova'', ''select id, nome, prezzo from voci order by id'');'
    + ' while not DB.EOF do begin Somma := Somma + DB.FieldFloat(''prezzo''); %>[<%= DB.FieldInt(''id'') * 10 %> <%= Server.HTMLEncode(DB.Field(''nome'')) %>]'
    + '<% DB.Next; end; %> <%= Somma %> <%= DB.FieldCount %> <%= DB.FieldName(2) %>');
  AssertEquals('[10 Tè &lt;verde&gt;][20 Caffè] 3 3 nome', Render('elenco.psp', '', ''));
  Put(FRoot + '/annidata.psp', '<%! var Conta: TPspQuery; %><% DB.Prepare(''prova'', ''select id, nome from voci order by id'');'
    + ' while not DB.EOF do begin Conta := DB.Query(''prova'', ''select count(*) as n from voci where id <= :fino'');'
    + ' Conta.Param(''fino'', DB.FieldInt(''id'')); Write(DB.Field(''nome'') + ''='' + Conta.Field(''n'') + '';''); Conta.Close; DB.Next; end; %>');
  AssertEquals('Tè <verde>=1;Caffè=2;', Render('annidata.psp', '', ''));
  { un valore di sessione passa a DB.Param col suo tipo }
  Put(FRoot + '/sessione.psp', '<% Session[''quale''] := 2; DB.Prepare(''prova'', ''select nome, typeof(:q) as tipo from voci where id = :q'');'
    + ' DB.Param(''q'', Session[''quale'']); Write(DB.Field(''nome'') + '' '' + DB.Field(''tipo'')); %>');
  Jar := '';
  AssertEquals('Caffè integer', Visit('sessione.psp', Jar));
  Put(FRoot + '/nullo.psp', '<% DB.Prepare(''prova'', ''select :v as v''); DB.ParamNull(''v'');'
    + ' if DB.FieldIsNull(''v'') then Write(''nullo''); %>');
  AssertEquals('nullo', Render('nullo.psp', '', ''));
end;

procedure TEngineTests.DataErrorsAndTheEndOfThePage;
begin
  FEngine.Databases.Add('prova', FOutside + '/prova.sqlite');
  Put(FRoot + '/crea.psp', '<% DB.Prepare(''prova'', ''create table n (v integer)''); DB.Execute; %>fatto');
  AssertEquals('fatto', Render('crea.psp', '', ''));
  Put(FRoot + '/ignota.psp', '<% DB.Prepare(''altra'', ''select 1''); %>');
  AssertEquals('ignota.psp(1,4): errore di esecuzione: DB: base di dati non definita nella configurazione del server: altra',
    ErrorOf('ignota.psp'));
  Put(FRoot + '/apice.psp', '<%' + #10 + ' DB.Prepare(''prova'', ''select * from n where v = '''''' + Request.QueryString(''v'') + ''''''''); %>');
  AssertTrue(ErrorOf('apice.psp'), Pos('apice.psp(2,2): errore di esecuzione: DB: l''istruzione contiene un apice', ErrorOf('apice.psp')) >= 0);
  { una pagina può prendere l'errore e andare avanti }
  Put(FRoot + '/presa.psp', '<% try DB.Prepare(''prova'', ''select sbagliata da''); if DB.EOF then Write(''x''); except Write(''presa''); end; %>');
  AssertEquals('presa', Render('presa.psp', '', ''));
  { una transazione lasciata aperta, anche per un errore, non lascia nulla }
  Put(FRoot + '/a-meta.psp', '<% DB.BeginTransaction(''prova''); DB.Prepare(''prova'', ''insert into n (v) values (1)''); DB.Execute;'
    + ' DB.Prepare(''prova'', ''insert into manca (v) values (1)''); DB.Execute; DB.Commit(''prova''); %>');
  AssertTrue(ErrorOf('a-meta.psp'), Pos('errore di esecuzione', ErrorOf('a-meta.psp')) >= 0);
  Put(FRoot + '/aperta.psp', '<% DB.BeginTransaction(''prova''); DB.Prepare(''prova'', ''insert into n (v) values (2)''); DB.Execute; %>aperta');
  AssertEquals('aperta', Render('aperta.psp', '', ''));
  Put(FRoot + '/conta.psp', '<% DB.Prepare(''prova'', ''select count(*) as quante from n''); %><%= DB.Field(''quante'') %>');
  AssertEquals('0', Render('conta.psp', '', ''));
  Put(FRoot + '/confermata.psp', '<% DB.BeginTransaction(''prova''); DB.Prepare(''prova'', ''insert into n (v) values (3)''); DB.Execute; DB.Commit(''prova''); %>');
  Render('confermata.psp', '', '');
  AssertEquals('1', Render('conta.psp', '', ''));
  Put(FRoot + '/membro.psp', '<% DB.Inventato; %>');
  AssertTrue(ErrorOf('membro.psp'), Pos('errore di compilazione: db non ha il membro «inventato»', ErrorOf('membro.psp')) >= 0);
  Put(FRoot + '/tipo.psp', '<%! var Conta: TPspQuery; %><% Conta := 3; %>');
  { Pascal Script lo rifiuta compilando; qui l'errore arriva eseguendo }
  AssertTrue(ErrorOf('tipo.psp'), Pos('tipo non compatibile: atteso oggetto', ErrorOf('tipo.psp')) >= 0);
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

{ Esegue la pagina con un file caricato; il risultato è il corpo oppure, dopo «ERRORE: », il messaggio. }
function TEngineTests.Upload(const Name, Field, FileName, Kind, Data: string): string;
var
  Request: TPspPageRequest;
  Sent: TPspUpload;
begin
  Request := TPspPageRequest.Create();
  Request.Method := 'POST';
  Request.Path := '/' + Name;
  if FileName <> '' then
  begin
    Sent := TPspUpload.Create();
    Sent.FieldName := Field;
    Sent.FileName := FileName;
    Sent.ContentType := Kind;
    Sent.Data := Data;
    Request.Uploads.Add(Sent);
  end;
  FResponse := TPspPageResponse.Create();
  try
    FEngine.Render(FRoot + '/' + Name, Request, FResponse);
    Result := FResponse.Body;
  except
    on E: EPspError do
      Result := 'ERRORE: ' + E.Message;
  end;
end;

function TestImage(const Name: string): string;
begin
  Result := PspReadFile('../tests/immagini/' + Name);
  if Result = '' then
    Result := PspReadFile('../../tests/immagini/' + Name);
  if Result = '' then
    Result := PspReadFile('../../../tests/immagini/' + Name);
  if Result = '' then
    Result := PspReadFile('tests/immagini/' + Name);
end;

procedure TEngineTests.UploadedFiles;
var
  Photo: string;
begin
  Photo := TestImage('girata.jpg');
  AssertTrue('tests/immagini/girata.jpg non si legge', Photo <> '');
  Put(FRoot + '/vede.psp', '<%= Request.FileCount %>|<%= Request.FileField(1) %>|<%= Request.FileName(1) %>|'
    + '<%= Request.FileType(1) %>|<%= Request.FileSize(1) %>|<%= Request.SafeFileName(1) %>|<%= Request.FileKind(1) %>|'
    + '<%= Request.FileImageWidth(1) %>x<%= Request.FileImageHeight(1) %>');
  { il tipo dichiarato è una bugia di chi carica: quello vero viene dai byte }
  AssertEquals('1|foto|foto bella.png|image/png|' + IntToStr(Length(Photo)) + '|foto_bella.png|image/jpeg|320x480',
    Upload('vede.psp', 'foto', 'C:\Utenti\ada\foto bella.png', 'image/png', Photo));
  AssertEquals('1|doc|passwd|text/plain|4|passwd||0x0', Upload('vede.psp', 'doc', '../../etc/passwd', 'text/plain', 'ciao'));
  AssertTrue(Pos('Request: nessun file caricato con indice 1', Upload('vede.psp', '', '', '', '')) >= 0);
  Put(FRoot + '/quanti.psp', '<%= Request.FileCount %>');
  AssertEquals('0', Upload('quanti.psp', '', '', '', ''));
  Put(FRoot + '/zero.psp', '<%= Request.FileName(0) %>');
  AssertTrue(Pos('Request: nessun file caricato con indice 0', Upload('zero.psp', 'a', 'a.txt', '', 'x')) >= 0);
  { senza cartella dei caricati salvare è un errore della pagina }
  Put(FRoot + '/salva.psp', '<% if Request.SaveFile(1, Request.SafeFileName(1)) then Write(''salvato'') else Write(''c è già''); %>');
  AssertTrue(Pos('Request.SaveFile: il server non ha una cartella per i file caricati',
    Upload('salva.psp', 'a', 'nota.txt', 'text/plain', 'x')) >= 0);
  FEngine.UploadDir := FOutside;
  AssertEquals('salvato', Upload('salva.psp', 'a', 'nota.txt', 'text/plain', 'solo testo'));
  AssertEquals('solo testo', PspReadFile(FOutside + '/nota.txt'));
  AssertEquals('c è già', Upload('salva.psp', 'a', 'nota.txt', 'text/plain', 'altro'));
  AssertEquals('solo testo', PspReadFile(FOutside + '/nota.txt'));
  AssertEquals('salvato', Upload('salva.psp', 'a', 'girata.jpg', 'image/jpeg', Photo));
  AssertTrue('la foto salvata è cambiata', PspReadFile(FOutside + '/girata.jpg') = Photo);
  { un nome che SafeFileName svuota (una pagina) non si salva }
  AssertTrue(Pos('Request.SaveFile: nome di file non ammesso', Upload('salva.psp', 'a', 'cattiva.psp', '', 'x')) >= 0);
  Put(FRoot + '/fuori.psp', '<% Request.SaveFile(1, ''../root/entra.psp''); %>');
  AssertTrue(Pos('Request.SaveFile: nome di file non ammesso', Upload('fuori.psp', 'a', 'a.txt', '', 'x')) >= 0);
  AssertTrue(GetFileKind(FRoot + '/entra.psp', True) = fkNone);
end;

{ I quattro metodi che riducono un'immagine: da un file appena caricato o da uno già salvato. }
procedure TEngineTests.ReducedImages;
begin
  Put(FRoot + '/riduce.psp', '<%= Request.SaveImage(1, ''piccola.jpg'', 100, 100) %> <%= Request.SaveImageCropped(1, ''quadra.png'', 100, 100) %> '
    + '<%= Request.SaveImage(1, ''piccola.jpg'', 50, 50) %> <%= Request.SaveFile(1, ''originale.bin'') %> '
    + '<%= Server.ResizeUpload(''originale.bin'', ''dopo.jpeg'', 60, 600) %> <%= Server.ResizeUploadCropped(''originale.bin'', ''striscia.png'', 300, 100) %> '
    + '<%= Server.ResizeUpload(''manca.bin'', ''nulla.jpg'', 60, 60) %>|<%= Server.UploadKind(''piccola.jpg'') %> <%= Server.UploadImageWidth(''piccola.jpg'') %>x'
    + '<%= Server.UploadImageHeight(''piccola.jpg'') %> <%= Server.UploadImageWidth(''quadra.png'') %>x<%= Server.UploadImageHeight(''quadra.png'') %> '
    + '<%= Server.UploadImageWidth(''dopo.jpeg'') %>x<%= Server.UploadImageHeight(''dopo.jpeg'') %> <%= Server.UploadImageWidth(''striscia.png'') %>x'
    + '<%= Server.UploadImageHeight(''striscia.png'') %> <%= Server.UploadCount %>');
  AssertTrue(Pos('Request.SaveImage: il server non ha una cartella per i file caricati',
    Upload('riduce.psp', 'foto', 'girata.jpg', 'image/jpeg', TestImage('girata.jpg'))) >= 0);
  FEngine.UploadDir := FOutside;
  AssertEquals('True True False True True True False|image/jpeg 67x100 100x100 60x90 300x100 5',
    Upload('riduce.psp', 'foto', 'girata.jpg', 'image/jpeg', TestImage('girata.jpg')));
  { ciò che non è un'immagine: no, e nessun file lasciato a metà }
  Put(FRoot + '/finta.psp', '<%= Request.SaveImage(1, ''finta.jpg'', 100, 100) %> <%= Request.SaveImageCropped(1, ''finta.png'', 100, 100) %> '
    + '<%= Server.UploadExists(''finta.jpg'') %> <%= Server.UploadExists(''finta.png'') %>');
  AssertEquals('False False False False', Upload('finta.psp', 'foto', 'finta.jpg', 'image/jpeg', '%PDF-1.4 finto'));
  { nomi, estensioni e misure non ammessi sono errori di chi scrive la pagina }
  Put(FRoot + '/gif.psp', '<%= Server.ResizeUpload(''originale.bin'', ''a.gif'', 10, 10) %>');
  AssertTrue(Pos('Server.ResizeUpload: il nome deve finire in .jpg o .png', ErrorOf('gif.psp')) >= 0);
  Put(FRoot + '/fuori.psp', '<%= Server.ResizeUploadCropped(''originale.bin'', ''../a.jpg'', 10, 10) %>');
  AssertTrue(Pos('Server.ResizeUploadCropped: nome di file non ammesso', ErrorOf('fuori.psp')) >= 0);
  Put(FRoot + '/zero.psp', '<%= Server.ResizeUpload(''originale.bin'', ''a.jpg'', 0, 10) %>');
  AssertTrue(Pos('Server.ResizeUpload: misure non valide', ErrorOf('zero.psp')) >= 0);
  Put(FRoot + '/enorme.psp', '<%= Server.ResizeUpload(''originale.bin'', ''a.jpg'', 10, 10001) %>');
  AssertTrue(Pos('Server.ResizeUpload: misure non valide', ErrorOf('enorme.psp')) >= 0);
  Put(FRoot + '/origine.psp', '<%= Server.ResizeUpload(''../x'', ''a.jpg'', 10, 10) %>');
  AssertTrue(Pos('Server.ResizeUpload: nome di file non ammesso', ErrorOf('origine.psp')) >= 0);
  Put(FRoot + '/indice.psp', '<%= Request.SaveImage(1, ''a.jpg'', 10, 10) %>');
  AssertTrue(Pos('nessun file', ErrorOf('indice.psp')) >= 0);
end;

procedure TEngineTests.SavedFiles;
begin
  Put(FRoot + '/elenco.psp', '<%! var Numero: Integer; %><%= Server.UploadCount %>:<% for Numero := 1 to Server.UploadCount do '
    + 'Write(Server.UploadName(Numero) + '' ''); %>');
  AssertEquals('0:', Render('elenco.psp', '', ''));
  Put(FRoot + '/esiste.psp', '<%= Server.UploadExists(Request.QueryString(''nome'')) %>');
  AssertEquals('False', Render('esiste.psp', 'nome', 'nota.txt'));
  Put(FRoot + '/tipo.psp', '[<%= Server.UploadKind(Request.QueryString(''nome'')) %>] <%= Server.UploadImageWidth(Request.QueryString(''nome'')) %>x'
    + '<%= Server.UploadImageHeight(Request.QueryString(''nome'')) %>');
  AssertTrue(Pos('Server.UploadKind: il server non ha una cartella per i file caricati', ErrorOf('tipo.psp')) >= 0);
  Put(FRoot + '/toglie.psp', '<%= Server.DeleteUpload(Request.QueryString(''nome'')) %> <%= Server.UploadCount %>');
  FEngine.UploadDir := FOutside;
  Put(FOutside + '/zeta.txt', 'z');
  Put(FOutside + '/foto.jpg', TestImage('girata.jpg'));
  Put(FOutside + '/Alfa.pdf', '%PDF-1.4 finto');
  Put(FOutside + '/.nascosto', 'x');
  Put(FOutside + '/pagina.psp', 'x');
  AssertEquals('3:Alfa.pdf foto.jpg zeta.txt ', Render('elenco.psp', '', ''));
  AssertEquals('True', Render('esiste.psp', 'nome', 'zeta.txt'));
  AssertEquals('False', Render('esiste.psp', 'nome', 'manca.txt'));
  AssertEquals('False', Render('esiste.psp', 'nome', '../root/esiste.psp'));
  AssertEquals('False', Render('esiste.psp', 'nome', '.nascosto'));
  AssertEquals('False', Render('esiste.psp', 'nome', ''));
  AssertEquals('[image/jpeg] 320x480', Render('tipo.psp', 'nome', 'foto.jpg'));
  AssertEquals('[application/pdf] 0x0', Render('tipo.psp', 'nome', 'Alfa.pdf'));
  AssertEquals('[] 0x0', Render('tipo.psp', 'nome', 'zeta.txt'));
  AssertEquals('[] 0x0', Render('tipo.psp', 'nome', 'manca.txt'));
  Put(FRoot + '/fuori.psp', '<%= Server.UploadKind(''../root/tipo.psp'') %>');
  AssertTrue(Pos('Server.UploadKind: nome di file non ammesso', ErrorOf('fuori.psp')) >= 0);
  Put(FRoot + '/larga.psp', '<%= Server.UploadImageHeight(''a/b.jpg'') %>');
  AssertTrue(Pos('Server.UploadImageHeight: nome di file non ammesso', ErrorOf('larga.psp')) >= 0);
  Put(FRoot + '/indice.psp', '<%= Server.UploadName(4) %>');
  AssertTrue(Pos('Server.UploadName: nessun file con indice 4', ErrorOf('indice.psp')) >= 0);
  { cancellare: l'elenco letto prima nella stessa pagina si rifà }
  Put(FRoot + '/prima-e-dopo.psp', '<%= Server.UploadCount %> <%= Server.DeleteUpload(''zeta.txt'') %> <%= Server.UploadCount %>');
  AssertEquals('3 True 2', Render('prima-e-dopo.psp', '', ''));
  AssertEquals('False 2', Render('toglie.psp', 'nome', 'zeta.txt'));
  AssertTrue(Pos('Server.DeleteUpload: nome di file non ammesso', Render('toglie.psp', 'nome', 'foto.jpg') + ErrorOf('toglie.psp')) >= 0);
  AssertEquals('1:Alfa.pdf ', Render('elenco.psp', '', ''));
  AssertEquals('x', PspReadFile(FOutside + '/pagina.psp'));
end;

procedure TEngineTests.SendsASavedFile;
begin
  Put(FRoot + '/manda.psp', 'prima<% Response.SendFile(Request.QueryString(''nome'')); %>dopo');
  AssertTrue(Pos('Response.SendFile: il server non ha una cartella per i file caricati', ErrorOf('manda.psp')) >= 0);
  FEngine.UploadDir := FOutside;
  Put(FOutside + '/nota.txt', 'solo testo');
  Put(FOutside + '/archivio.zip', 'PK');
  Put(FOutside + '/pagina.html', '<script>');
  { la pagina finisce lì: ciò che ha scritto non parte, il corpo sarà il file }
  AssertEquals('', Render('manda.psp', 'nome', 'nota.txt'));
  AssertEquals(FOutside + '/nota.txt', FResponse.SendFilePath);
  AssertEquals('nota.txt', FResponse.SendFileName);
  AssertEquals('text/plain; charset=utf-8', FResponse.ContentType);
  AssertTrue(FResponse.SendFileInline);
  { ciò che il browser non deve aprire si scarica }
  Render('manda.psp', 'nome', 'archivio.zip');
  AssertEquals('application/octet-stream', FResponse.ContentType);
  AssertFalse(FResponse.SendFileInline);
  Render('manda.psp', 'nome', 'pagina.html');
  AssertEquals('application/octet-stream', FResponse.ContentType);
  AssertFalse(FResponse.SendFileInline);
  Put(FRoot + '/manca.psp', '<% Response.SendFile(''manca.txt''); %>');
  AssertTrue(Pos('Response.SendFile: file inesistente', ErrorOf('manca.psp')) >= 0);
  Put(FRoot + '/fuori.psp', '<% Response.SendFile(''../root/manda.psp''); %>');
  AssertTrue(Pos('Response.SendFile: nome di file non ammesso', ErrorOf('fuori.psp')) >= 0);
end;

initialization
  RegisterTest(TEngineTests);

end.
