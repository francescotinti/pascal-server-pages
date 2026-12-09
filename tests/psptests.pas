program psptests;

{ Test del traduttore e del motore .psp (fpcunit). Esce con codice diverso da 0 se un test fallisce. }

{$mode objfpc}{$H+}

uses
  { cmem per primo: con il gestore di memoria predefinito di FPC un blocco ancora vivo trattiene
    l'intero pezzo di heap del thread che l'ha allocato (misurato: 128 KB per sessione). }
  {$ifdef unix}cmem, cthreads,{$endif}
  pspmemlimit, SysUtils, Classes, sockets, ssockets, base64, pspmail, {$ifdef unix}BaseUnix,{$endif} fpcunit, testregistry, consoletestrunner, psptranslate, pspengine,
  psppaths, pspserve, pspdb, pspbean, pspform, psptable, pspjson, pspdao, psppassword, pspimage, pspmultipart, FPImage, FPReadJPEG, FPReadPNG, fpjson, TypInfo, Contnrs;

type
  TTranslateTest = class(TTestCase)
  published
    procedure HtmlOnly;
    procedure QuotesAndControlChars;
    procedure UnterminatedBlock;
    procedure EmptyExpression;
  end;

  TPathsTest = class(TTestCase)
  private
    FRoot, FOutside: string;
    procedure Put(const Rel, Content: string);
    function Kind(const PathInfo: string): TPspPathKind;
  protected
    procedure SetUp; override;
    procedure TearDown; override;
  published
    procedure PagesAndStatics;
    procedure DirectoryServesIndex;
    procedure UnknownExtensionsAreNotServed;
    procedure HiddenFilesAreNotServed;
    procedure TraversalIsRefused;
    procedure SymlinksOutsideRootAreRefused;
    procedure GlobalPageIsNeverServed;
  end;

  TEngineTest = class(TTestCase)
  private
    FEngine: TPspEngine;
    FDir: string;
    function Render(const Source: string): string;
    procedure ExpectError(const Source: string; AKind: TPspErrorKind; ALine, ACol: Integer);
    procedure WritePage(const Name, Source: string);
  protected
    procedure SetUp; override;
    procedure TearDown; override;
  published
    procedure PlainHtmlPassesThrough;
    procedure StatementsAndLoop;
    procedure ExpressionIsRawLikeAsp;
    procedure WriteIsRaw;
    procedure ExpressionAcceptsNumbers;
    procedure VariablesSurviveAcrossBlocks;
    procedure DeclarationBlockWithFunction;
    procedure IfElseAcrossBlocks;
    procedure Utf8PassesThrough;
    procedure LongLineIsNotCorrupted;
    procedure CommentAtEndOfExpression;
    procedure CompileErrorPositionInCodeBlock;
    procedure CompileErrorPositionInExpression;
    procedure CompileErrorPositionInDeclaration;
    procedure CompileErrorOnLaterLineOfBlock;
    procedure RuntimeErrorPosition;
    procedure HostFunctionsAreNotVisible;
    procedure CacheCompilesOnce;
    procedure CacheRecompilesWhenFileChanges;
    procedure NoCacheCompilesEveryTime;
    procedure MissingFile;
    procedure ErrorNamesTheFile;
    procedure ConcurrentRenders;
    procedure RequestObject;
    procedure ResponseObject;
    procedure ResponseRejectsHeaderInjection;
    procedure RedirectEndsThePage;
    procedure FinishEndsThePageKeepingOutput;
    procedure SessionSurvivesAcrossRequests;
    procedure UnknownSessionIdIsNotAdopted;
    procedure SessionAbandon;
    procedure TimeLimitStopsInfiniteLoop;
    procedure TimeLimitCannotBeCaughtByScript;
    procedure MemoryLimitStopsRunawayAllocation;
    procedure OutputLimit;
    procedure EngineStillWorksAfterLimits;
    procedure LimitErrorsCarryPosition;
    procedure SessionCountIsCapped;
    procedure SessionSizeIsCapped;
    procedure CsrfToken;
    procedure NewUtilityFunctions;
    procedure DbSeveralStatements;
    procedure DbLastId;
    procedure DbSlowSqliteQueryIsInterrupted;
    procedure BeforePageIsPrepended;
    procedure RoutesWithParameters;
    procedure MailToDirectoryAndSmtp;
    procedure SessionRegenerate;
    procedure CacheSizeIsCapped;
    procedure ConcurrentCompileWithoutLock;
    procedure IncludeFile;
    procedure IncludeNestedAndVirtual;
    procedure IncludeErrorsNameTheIncludedFile;
    procedure IncludeChangeRecompilesThePage;
    procedure IncludeCycleAndDepth;
    procedure IncludeOutsideRootIsRefused;
    procedure IncludeMalformedAndComments;
    procedure RepeatedValues;
    procedure CookieOptionsAndExpires;
    procedure UrlDecode;
    procedure SessionTimeout;
    procedure ApplicationValues;
    procedure ApplicationLockUnderThreads;
    procedure ApplicationLockReleasedWhenPageDies;
    procedure DateAndNumberUtilities;
    procedure Utf8Utilities;
    procedure SessionsSurviveSaveAndLoad;
    procedure SessionFileMalformedLoadsNothing;
    procedure ConfigFileBecomesOptions;
    procedure ServerOptionsAreValidated;
    procedure UploadIsDescribedAndSaved;
    procedure UploadNamesAreConfined;
    procedure MultipartPartsInTheOrderSent;
    procedure UploadKeptInMemory;
    procedure DbInsertAndSelect;
    procedure DbValuesAreNeverSql;
    procedure DbTransactions;
    procedure DbMisuseIsAnError;
    procedure DbUnderThreads;
    procedure SessionAndApplicationKeepTypes;
    procedure SendFileOnlyFromUploads;
    procedure FlushSendsPiecesAndFreezesHeaders;
    procedure DbTargets;
    procedure DbServers;
    procedure BeanDeclarationsComeFromTypeInfo;
    procedure BeanMethodsAndProperties;
    procedure BeanScopesAndSession;
    procedure BeanMistakesAreCaughtAtRegistration;
    procedure BeanObjectsFromObjects;
    procedure BeanSeesRequestAndDb;
    procedure ControllerThenView;
    procedure ControllerMethodsAndViewFolder;
    procedure ControllerAdditions;
    procedure Images;
  end;

{ TTranslateTest }

procedure TTranslateTest.HtmlOnly;
var
  Script: string;
  Map: TPspLineMap;
begin
  PspTranslatePage('<p>ciao</p>', Script, Map);
  AssertEquals('begin'#10'Write(''<p>ciao</p>'');'#10'end.'#10, Script);
  AssertEquals(3, Length(Map));
end;

procedure TTranslateTest.QuotesAndControlChars;
var
  Script: string;
  Map: TPspLineMap;
begin
  PspTranslatePage('l''a'#9'b'#13#10'c', Script, Map);
  AssertEquals('begin'#10'Write(''l''''a''#9''b''#13#10);'#10'Write(''c'');'#10'end.'#10, Script);
  AssertEquals(1, Map[1].PageLine);
  AssertEquals(2, Map[2].PageLine);
end;

procedure TTranslateTest.UnterminatedBlock;
var
  Script: string;
  Map: TPspLineMap;
begin
  try
    PspTranslatePage('<p>'#10'  <% x := 1;', Script, Map);
    Fail('atteso EPspError');
  except
    on E: EPspError do
    begin
      AssertEquals(2, E.Line);
      AssertEquals(3, E.Col);
      AssertTrue(E.Kind = pekTranslate);
    end;
  end;
end;

procedure TTranslateTest.EmptyExpression;
var
  Script: string;
  Map: TPspLineMap;
begin
  try
    PspTranslatePage('a<%=  %>b', Script, Map);
    Fail('atteso EPspError');
  except
    on E: EPspError do
      AssertEquals(2, E.Col);
  end;
end;

{ TPathsTest }

procedure RemoveTree(const Dir: string);
var
  Rec: TSearchRec;
  P: string;
begin
  if FindFirst(Dir + '/*', faAnyFile, Rec) = 0 then
  begin
    repeat
      if (Rec.Name <> '.') and (Rec.Name <> '..') then
      begin
        P := Dir + '/' + Rec.Name;
        if ((Rec.Attr and faDirectory) <> 0) and ((Rec.Attr and faSymLink) = 0) then
          RemoveTree(P)
        else
          DeleteFile(P);
      end;
    until FindNext(Rec) <> 0;
    FindClose(Rec);
  end;
  RemoveDir(Dir);
end;

procedure TPathsTest.Put(const Rel, Content: string);
var
  F: TFileStream;
begin
  ForceDirectories(ExtractFileDir(Rel));
  F := TFileStream.Create(Rel, fmCreate);
  try
    if Content <> '' then
      F.WriteBuffer(Content[1], Length(Content));
  finally
    F.Free;
  end;
end;

procedure TPathsTest.SetUp;
var
  Base: string;
begin
  Base := IncludeTrailingPathDelimiter(GetTempDir(False)) + 'psppaths-' + IntToStr(GetProcessID);
  ForceDirectories(Base + '/root');
  ForceDirectories(Base + '/outside');
  FRoot := PspRealPath(Base + '/root');
  FOutside := PspRealPath(Base + '/outside');
  Put(FRoot + '/index.psp', 'x');
  Put(FRoot + '/a.psp', 'x');
  Put(FRoot + '/stile.css', 'x');
  Put(FRoot + '/img/Logo.PNG', 'x');
  Put(FRoot + '/sub/index.psp', 'x');
  Put(FRoot + '/vuota/leggimi.txt', 'x');
  Put(FRoot + '/parte.inc', 'x');
  Put(FRoot + '/sorgente.pas', 'x');
  Put(FRoot + '/dati.sqlite', 'x');
  Put(FRoot + '/senzaestensione', 'x');
  Put(FRoot + '/.env', 'x');
  Put(FRoot + '/.git/config', 'x');
  Put(FRoot + '/sub/.nascosto.css', 'x');
  Put(FOutside + '/segreto.css', 'x');
  Put(FOutside + '/pagina.psp', 'x');
  Put(FOutside + '/.cartella/f.css', 'x');
  {$ifdef unix}
  fpSymlink(PChar(FOutside + '/segreto.css'), PChar(FRoot + '/link.css'));
  fpSymlink(PChar(FOutside + '/pagina.psp'), PChar(FRoot + '/link.psp'));
  fpSymlink(PChar(FOutside), PChar(FRoot + '/fuori'));
  fpSymlink(PChar(FRoot + '/stile.css'), PChar(FRoot + '/dentro.css'));
  fpSymlink(PChar(FRoot + '/.env'), PChar(FRoot + '/env.txt'));
  {$endif}
end;

procedure TPathsTest.TearDown;
begin
  RemoveTree(ExtractFileDir(FRoot));
end;

function TPathsTest.Kind(const PathInfo: string): TPspPathKind;
var
  Full, Mime: string;
begin
  Result := PspResolve(FRoot, PathInfo, Full, Mime);
  if Result <> pkNone then
    AssertTrue(PathInfo + ' -> ' + Full, PspIsUnder(FRoot, Full));
end;

procedure TPathsTest.PagesAndStatics;
var
  Full, Mime: string;
begin
  AssertTrue(Kind('/a.psp') = pkPage);
  AssertTrue(PspResolve(FRoot, '/stile.css', Full, Mime) = pkStatic);
  AssertEquals('text/css; charset=utf-8', Mime);
  AssertEquals(FRoot + '/stile.css', Full);
  AssertTrue(PspResolve(FRoot, '/img/Logo.PNG', Full, Mime) = pkStatic);
  AssertEquals('image/png', Mime);
  AssertTrue(Kind('/manca.psp') = pkNone);
  AssertTrue(Kind('/manca.css') = pkNone);
  AssertTrue(Kind('a.psp') = pkNone);
  AssertTrue(Kind('') = pkNone);
end;

procedure TPathsTest.DirectoryServesIndex;
var
  Full, Mime: string;
begin
  AssertTrue(PspResolve(FRoot, '/', Full, Mime) = pkPage);
  AssertEquals(FRoot + '/index.psp', Full);
  AssertTrue(PspResolve(FRoot, '/sub', Full, Mime) = pkPage);
  AssertEquals(FRoot + '/sub/index.psp', Full);
  AssertTrue(Kind('/sub/') = pkPage);
  AssertTrue('cartella senza index.psp: niente elenco', Kind('/vuota/') = pkNone);
  AssertTrue(Kind('/vuota/leggimi.txt') = pkStatic);
end;

procedure TPathsTest.UnknownExtensionsAreNotServed;
begin
  AssertTrue(Kind('/parte.inc') = pkNone);
  AssertTrue(Kind('/sorgente.pas') = pkNone);
  AssertTrue(Kind('/dati.sqlite') = pkNone);
  AssertTrue(Kind('/senzaestensione') = pkNone);
  AssertTrue('una pagina con estensione maiuscola non è né pagina né statico', Kind('/a.PSP') = pkNone);
end;

procedure TPathsTest.HiddenFilesAreNotServed;
begin
  AssertTrue(Kind('/.env') = pkNone);
  AssertTrue(Kind('/.git/config') = pkNone);
  AssertTrue(Kind('/sub/.nascosto.css') = pkNone);
  AssertTrue('collegamento interno verso un file nascosto', Kind('/env.txt') = pkNone);
end;

procedure TPathsTest.TraversalIsRefused;
begin
  AssertTrue(Kind('/../outside/segreto.css') = pkNone);
  AssertTrue(Kind('/sub/../../outside/segreto.css') = pkNone);
  AssertTrue(Kind('/sub/../stile.css') = pkNone);
  AssertTrue(Kind('/./stile.css') = pkNone);
  AssertTrue(Kind('/stile.css'#0'.psp') = pkNone);
  AssertTrue(Kind('/sub\..\stile.css') = pkNone);
  AssertTrue(Kind('//etc/passwd') = pkNone);
end;

procedure TPathsTest.SymlinksOutsideRootAreRefused;
begin
  AssertTrue(Kind('/link.css') = pkNone);
  AssertTrue(Kind('/link.psp') = pkNone);
  AssertTrue(Kind('/fuori/segreto.css') = pkNone);
  AssertTrue(Kind('/fuori/pagina.psp') = pkNone);
  AssertTrue('collegamento che resta dentro la radice', Kind('/dentro.css') = pkStatic);
end;

{ TEngineTest }

procedure TEngineTest.SetUp;
begin
  FEngine := TPspEngine.Create;
  FDir := IncludeTrailingPathDelimiter(GetTempDir(False)) + 'psptests-' + IntToStr(GetProcessID);
  ForceDirectories(FDir);
  FDir := PspRealPath(FDir);
  FEngine.IncludeRoot := FDir;
end;

procedure TEngineTest.TearDown;
begin
  FEngine.Free;
  RemoveTree(FDir);
end;

function TEngineTest.Render(const Source: string): string;
begin
  Result := FEngine.RenderSource(Source, 'test.psp');
end;

procedure TEngineTest.WritePage(const Name, Source: string);
var
  F: TFileStream;
begin
  ForceDirectories(ExtractFileDir(FDir + '/' + Name));
  F := TFileStream.Create(FDir + '/' + Name, fmCreate);
  try
    if Source <> '' then
      F.WriteBuffer(Source[1], Length(Source));
  finally
    F.Free;
  end;
end;

procedure TEngineTest.ExpectError(const Source: string; AKind: TPspErrorKind; ALine, ACol: Integer);
begin
  try
    Render(Source);
    Fail('atteso EPspError');
  except
    on E: EPspError do
    begin
      AssertTrue('tipo di errore: ' + E.Message, E.Kind = AKind);
      if ALine >= 0 then
      begin
        AssertEquals('riga: ' + E.Message, ALine, E.Line);
        AssertEquals('colonna: ' + E.Message, ACol, E.Col);
      end;
    end;
  end;
end;

procedure TEngineTest.PlainHtmlPassesThrough;
const
  Html = '<!DOCTYPE html>'#10'<p class="x">l''apostrofo & il resto</p>'#13#10#9'fine'#10;
begin
  AssertEquals(Html, Render(Html));
  AssertEquals('', Render(''));
end;

procedure TEngineTest.StatementsAndLoop;
begin
  AssertEquals('<li>1</li><li>2</li><li>3</li>',
    Render('<%! var i: Integer; %><% for i := 1 to 3 do begin %><li><%= i %></li><% end; %>'));
end;

procedure TEngineTest.ExpressionIsRawLikeAsp;
begin
  AssertEquals('<b> & "x"', Render('<%= ''<b> & "x"'' %>'));
  AssertEquals('&lt;b&gt; &amp; &quot;x&quot; &#39;y&#39;',
    Render('<%= Server.HTMLEncode(''<b> & "x" ''''y'''''') %>'));
  AssertEquals('a%20b%26c%3D%C3%A8', Render('<%= Server.URLEncode(''a b&c=è'') %>'));
end;

procedure TEngineTest.WriteIsRaw;
begin
  AssertEquals('<b>x</b>', Render('<% Write(''<b>x</b>''); %>'));
end;

procedure TEngineTest.ExpressionAcceptsNumbers;
begin
  AssertEquals('7|True', Render('<%= 3 + 4 %>|<%= 1 < 2 %>'));
  AssertEquals('2.5|2.5|1.25|0.1', Render('<%! var d: Double; e: Extended; s: Single; %><% d := 2.5; e := 5; s := 1.25; %><%= d %>|<%= e / 2 %>|<%= s %>|<%= 0.1 %>'));
  { Particolarità di Pascal Script: "/" fra due interi fa la divisione intera. }
  AssertEquals('2.5|2|2|2.5', Render('<%! var i: Integer; d: Double; %><% i := 5; %><%= 5.0 / 2 %>|<%= 5 / 2 %>|<%= i / 2 %>|<% d := i; %><%= d / 2 %>'));
end;

procedure TEngineTest.VariablesSurviveAcrossBlocks;
begin
  AssertEquals('a-b-42', Render('<%! var n: Integer; %><% n := 41; %>a-<% n := n + 1; %>b-<%= n %>'));
end;

procedure TEngineTest.DeclarationBlockWithFunction;
begin
  AssertEquals('25',
    Render('<%!'#10'function Sq(x: Integer): Integer;'#10'begin'#10'  Result := x * x;'#10'end;'#10'%><%= Sq(5) %>'));
end;

procedure TEngineTest.IfElseAcrossBlocks;
const
  Page = '<%! var n: Integer; %><% n := @; if n > 5 then begin %>alto<% end else begin %>basso<% end; %>';
begin
  AssertEquals('alto', Render(StringReplace(Page, '@', '9', [])));
  AssertEquals('basso', Render(StringReplace(Page, '@', '1', [])));
end;

procedure TEngineTest.Utf8PassesThrough;
begin
  AssertEquals('perché € 日本 — caffè', Render('perché € 日本 — <%= ''caffè'' %>'));
end;

procedure TEngineTest.LongLineIsNotCorrupted;
var
  S: string;
  I: Integer;
begin
  S := '';
  for I := 1 to 400 do
    S := S + 'àè€x''';
  AssertEquals(S + '!', Render(S + '<%= ''!'' %>'));
end;

procedure TEngineTest.CommentAtEndOfExpression;
begin
  AssertEquals('3', Render('<%= 1 + 2 // somma %>'));
end;

procedure TEngineTest.CompileErrorPositionInCodeBlock;
begin
  { riga 2: "<p><% foo := 1; %>" — "foo" comincia alla colonna 7 }
  ExpectError('<p>uno</p>'#10'<p><% foo := 1; %></p>', pekCompile, 2, 7);
end;

procedure TEngineTest.CompileErrorPositionInExpression;
begin
  { riga 3: "  <%= nope %>" — "nope" comincia alla colonna 7 }
  ExpectError('a'#10'b'#10'  <%= nope %>', pekCompile, 3, 7);
end;

procedure TEngineTest.CompileErrorPositionInDeclaration;
begin
  { riga 2 del blocco di dichiarazioni: tipo sconosciuto alla colonna 8 }
  ExpectError('<%!'#10'var x: Nope;'#10'%>ciao', pekCompile, 2, 8);
end;

procedure TEngineTest.CompileErrorOnLaterLineOfBlock;
begin
  ExpectError('<h1>t</h1>'#10'<%'#10'  Write(''a'');'#10'    bar(1);'#10'%>', pekCompile, 4, 5);
end;

procedure TEngineTest.RuntimeErrorPosition;
begin
  { l'assegnazione fuori dai limiti è alla riga 5, colonna 6 }
  ExpectError('<%! var A: array of Integer; %>'#10'<p>prima</p>'#10'<%'#10'  SetLength(A, 2);'#10'     A[5] := 1;'#10'%>',
    pekRuntime, 5, 6);
end;

procedure TEngineTest.HostFunctionsAreNotVisible;
begin
  ExpectError('<% DeleteFile(''/etc/passwd''); %>', pekCompile, 1, 4);
  ExpectError('<% Halt; %>', pekCompile, 1, 4);
  ExpectError('<%! var f: TFileStream; %>', pekCompile, 1, 12);
end;

procedure TEngineTest.CacheCompilesOnce;
var
  I: Integer;
begin
  WritePage('a.psp', '<%= 1 + 1 %>');
  for I := 1 to 5 do
    AssertEquals('2', FEngine.Render(FDir + '/a.psp'));
  AssertEquals(1, FEngine.CompileCount);
end;

procedure TEngineTest.CacheRecompilesWhenFileChanges;
begin
  WritePage('a.psp', '<%= 1 + 1 %>');
  AssertEquals('2', FEngine.Render(FDir + '/a.psp'));
  { stessa dimensione, contenuto diverso: basta la data di modifica al nanosecondo }
  WritePage('a.psp', '<%= 1 + 2 %>');
  AssertEquals('3', FEngine.Render(FDir + '/a.psp'));
  AssertEquals(2, FEngine.CompileCount);
  AssertEquals('3', FEngine.Render(FDir + '/a.psp'));
  AssertEquals(2, FEngine.CompileCount);
end;

procedure TEngineTest.NoCacheCompilesEveryTime;
begin
  FEngine.CacheEnabled := False;
  WritePage('a.psp', 'x');
  FEngine.Render(FDir + '/a.psp');
  FEngine.Render(FDir + '/a.psp');
  AssertEquals(2, FEngine.CompileCount);
end;

procedure TEngineTest.MissingFile;
begin
  try
    FEngine.Render(FDir + '/manca.psp');
    Fail('attesa eccezione');
  except
    on E: EFOpenError do ;
  end;
end;

procedure TEngineTest.ErrorNamesTheFile;
begin
  WritePage('rotta.psp', 'a'#10'<% zzz; %>');
  try
    FEngine.Render(FDir + '/rotta.psp');
    Fail('atteso EPspError');
  except
    on E: EPspError do
    begin
      AssertEquals(FDir + '/rotta.psp', E.FileName);
      AssertEquals(FDir + '/rotta.psp(2,4): errore di compilazione: Unknown identifier ''zzz''', E.Message);
    end;
  end;
end;

type
  TRenderThread = class(TThread)
  public
    Engine: TPspEngine;
    FileName, Expected: string;
    Failures: Integer;
    FirstError: string;
    procedure Execute; override;
  end;

procedure TRenderThread.Execute;
var
  I: Integer;
  S: string;
begin
  for I := 1 to 300 do
    try
      S := Engine.Render(FileName);
      if S <> Expected then
      begin
        Inc(Failures);
        if FirstError = '' then
          FirstError := 'output diverso: ' + Copy(S, 1, 80);
      end;
    except
      on E: Exception do
      begin
        Inc(Failures);
        if FirstError = '' then
          FirstError := E.ClassName + ': ' + E.Message;
      end;
    end;
end;

procedure TEngineTest.ConcurrentRenders;
const
  Page = '<%%! var i, t: Integer; s: string; %%><%% t := 0; s := ''''; for i := 1 to 200 do begin t := t + i * %d; s := s + ''x''; end; %%><%%= t %%>:<%%= Length(s) %%>';
var
  Threads: array[0..7] of TRenderThread;
  I: Integer;
begin
  for I := 0 to High(Threads) do
  begin
    WritePage(Format('t%d.psp', [I mod 4]), Format(Page, [I mod 4 + 1]));
    Threads[I] := TRenderThread.Create(True);
    Threads[I].Engine := FEngine;
    Threads[I].FileName := Format('%s/t%d.psp', [FDir, I mod 4]);
    Threads[I].Expected := Format('%d:200', [20100 * (I mod 4 + 1)]);
  end;
  for I := 0 to High(Threads) do
    Threads[I].Start;
  for I := 0 to High(Threads) do
  begin
    Threads[I].WaitFor;
    AssertEquals('thread ' + IntToStr(I) + ': ' + Threads[I].FirstError, 0, Threads[I].Failures);
    Threads[I].Free;
  end;
end;

procedure TEngineTest.RequestObject;
var
  Req: TPspRequest;
  Resp: TPspResponse;
begin
  Req := TPspRequest.Create;
  Resp := TPspResponse.Create;
  try
    Req.Method := 'POST';
    Req.QueryStringRaw := 'a=1&n=x';
    Req.RemoteAddr := '127.0.0.1';
    Req.Query.Add('a=1');
    Req.Query.Add('n=<x>');
    Req.Form.Add('f=modulo');
    Req.Cookies.Add('c=biscotto');
    Req.Headers.Add('User-Agent=prova/1.0');
    FEngine.RenderSource(
      '<%= Request.QueryString(''a'') %>|<%= Request.QueryString(''manca'') %>|<%= Request.Form(''f'') %>|' +
      '<%= Request.Cookies(''c'') %>|<%= Request[''a''] %>|<%= Request[''f''] %>|' +
      '<%= Request.ServerVariables(''REQUEST_METHOD'') %>|<%= Request.ServerVariables(''QUERY_STRING'') %>|' +
      '<%= Request.ServerVariables(''HTTP_USER_AGENT'') %>|<%= Request.ServerVariables(''REMOTE_ADDR'') %>|' +
      '<%= Server.HTMLEncode(Request.QueryString(''n'')) %>',
      'test.psp', Req, Resp);
    AssertEquals('1||modulo|biscotto|1|modulo|POST|a=1&n=x|prova/1.0|127.0.0.1|&lt;x&gt;', Resp.Body);
  finally
    Req.Free;
    Resp.Free;
  end;
end;

procedure TEngineTest.ResponseObject;
var
  Req: TPspRequest;
  Resp: TPspResponse;
begin
  Req := TPspRequest.Create;
  Resp := TPspResponse.Create;
  try
    FEngine.RenderSource(
      'scartato<% Response.Clear; Response.Status := ''404 Not Found''; Response.ContentType := ''text/plain''; ' +
      'Response.AddHeader(''X-Prova'', ''a=b''); Response.Cookies[''gusto''] := ''menta''; ' +
      'Response.Write(''corpo ''); Response.Write(7); %>[<%= Response.Status %>]',
      'test.psp', Req, Resp);
    AssertEquals('corpo 7[404 Not Found]', Resp.Body);
    AssertEquals(404, Resp.StatusCode);
    AssertEquals('Not Found', Resp.StatusText);
    AssertEquals('text/plain', Resp.ContentType);
    AssertEquals('a=b', Resp.Headers.Values['X-Prova']);
    AssertEquals('menta', Resp.Cookies.Values['gusto']);
    AssertEquals('', Resp.NewSessionId);
  finally
    Req.Free;
    Resp.Free;
  end;
end;

procedure TEngineTest.ResponseRejectsHeaderInjection;
begin
  ExpectError('<% Response.AddHeader(''X-A'', ''v'' + #13#10 + ''Set-Cookie: x=1''); %>', pekRuntime, 1, 4);
  ExpectError('<% Response.Redirect(''/a'' + #10 + ''X: y''); %>', pekRuntime, 1, 4);
  ExpectError('<% Response.Cookies[''a b''] := ''v''; %>', pekRuntime, 1, 4);
  ExpectError('<% Response.Cookies[''a''] := ''v; Path=/x''; %>', pekRuntime, 1, 4);
  ExpectError('<% Response.Status := ''abc''; %>', pekRuntime, 1, 4);
end;

procedure TEngineTest.RedirectEndsThePage;
var
  Req: TPspRequest;
  Resp: TPspResponse;
begin
  Req := TPspRequest.Create;
  Resp := TPspResponse.Create;
  try
    FEngine.RenderSource('prima<% Response.Redirect(''/altra.psp?x=1''); Response.AddHeader(''X-Dopo'', ''1''); %>dopo',
      'test.psp', Req, Resp);
    AssertEquals('', Resp.Body);
    AssertEquals(302, Resp.StatusCode);
    AssertEquals('/altra.psp?x=1', Resp.Headers.Values['Location']);
    AssertEquals('', Resp.Headers.Values['X-Dopo']);
  finally
    Req.Free;
    Resp.Free;
  end;
  { il reindirizzamento permanente: stesso comportamento, stato 301 }
  Req := TPspRequest.Create;
  Resp := TPspResponse.Create;
  try
    FEngine.RenderSource('prima<% Response.RedirectPermanent(''/nuovo''); %>dopo', 'test.psp', Req, Resp);
    AssertEquals('', Resp.Body);
    AssertEquals(301, Resp.StatusCode);
    AssertEquals('Moved Permanently', Resp.StatusText);
    AssertEquals('/nuovo', Resp.Headers.Values['Location']);
  finally
    Req.Free;
    Resp.Free;
  end;
  ExpectError('<% Response.RedirectPermanent(''/a'' + #10 + ''X: y''); %>', pekRuntime, 1, 4);
end;

procedure TEngineTest.FinishEndsThePageKeepingOutput;
begin
  AssertEquals('prima-dentro', Render('prima-<% Write(''dentro''); Response.Finish; Write(''mai''); %>dopo'));
end;

procedure TEngineTest.SessionSurvivesAcrossRequests;
const
  Page = '<% if Session[''n''] = '''' then Session[''n''] := ''1'' else Session[''n''] := IntToStr(StrToInt(Session[''n'']) + 1); %><%= Session[''n''] %>';
var
  Req: TPspRequest;
  Resp: TPspResponse;
  Id: string;
begin
  Req := TPspRequest.Create;
  Resp := TPspResponse.Create;
  try
    FEngine.RenderSource(Page, 'test.psp', Req, Resp);
    AssertEquals('1', Resp.Body);
    Id := Resp.NewSessionId;
    AssertEquals(32, Length(Id));
  finally
    Req.Free;
    Resp.Free;
  end;
  Req := TPspRequest.Create;
  Resp := TPspResponse.Create;
  try
    Req.Cookies.Add(PspSessionCookie + '=' + Id);
    FEngine.RenderSource(Page + '|<%= Session.SessionID %>', 'test.psp', Req, Resp);
    AssertEquals('2|' + Id, Resp.Body);
    AssertEquals('sessione esistente: nessun nuovo cookie', '', Resp.NewSessionId);
  finally
    Req.Free;
    Resp.Free;
  end;
  { chi non presenta il cookie non vede nulla }
  AssertEquals('[]', Render('[<%= Session[''n''] %>]'));
end;

procedure TEngineTest.UnknownSessionIdIsNotAdopted;
var
  Req: TPspRequest;
  Resp: TPspResponse;
begin
  Req := TPspRequest.Create;
  Resp := TPspResponse.Create;
  try
    Req.Cookies.Add(PspSessionCookie + '=sceltodallattaccante');
    FEngine.RenderSource('<% Session[''u''] := ''x''; %>', 'test.psp', Req, Resp);
    AssertTrue(Resp.NewSessionId <> '');
    AssertTrue(Resp.NewSessionId <> 'sceltodallattaccante');
  finally
    Req.Free;
    Resp.Free;
  end;
end;

procedure TEngineTest.SessionAbandon;
var
  Req: TPspRequest;
  Resp: TPspResponse;
  Id: string;
begin
  Req := TPspRequest.Create;
  Resp := TPspResponse.Create;
  try
    FEngine.RenderSource('<% Session[''u''] := ''bob''; %>', 'test.psp', Req, Resp);
    Id := Resp.NewSessionId;
  finally
    Req.Free;
    Resp.Free;
  end;
  Req := TPspRequest.Create;
  Resp := TPspResponse.Create;
  try
    Req.Cookies.Add(PspSessionCookie + '=' + Id);
    FEngine.RenderSource('<%= Session[''u''] %><% Session.Abandon; %>[<%= Session[''u''] %>]', 'test.psp', Req, Resp);
    AssertEquals('bob[]', Resp.Body);
  finally
    Req.Free;
    Resp.Free;
  end;
  Req := TPspRequest.Create;
  Resp := TPspResponse.Create;
  try
    Req.Cookies.Add(PspSessionCookie + '=' + Id);
    FEngine.RenderSource('[<%= Session[''u''] %>]', 'test.psp', Req, Resp);
    AssertEquals('[]', Resp.Body);
  finally
    Req.Free;
    Resp.Free;
  end;
end;

procedure TEngineTest.TimeLimitStopsInfiniteLoop;
var
  T: QWord;
begin
  FEngine.TimeLimitMs := 200;
  T := GetTickCount64;
  ExpectError('<%! var i: Integer; %>a<% while True do i := i + 1; %>b', pekLimit, -1, -1);
  T := GetTickCount64 - T;
  AssertTrue('fermato in ' + IntToStr(T) + ' ms', (T >= 150) and (T < 2000));
end;

procedure TEngineTest.TimeLimitCannotBeCaughtByScript;
begin
  FEngine.TimeLimitMs := 200;
  ExpectError('<%! var i: Integer; %><% while True do begin try while True do i := i + 1; except end; end; %>',
    pekLimit, -1, -1);
  ExpectError('<%! var i: Integer; %><% while True do begin try while True do i := i + 1; finally i := 0; end; end; %>',
    pekLimit, -1, -1);
end;

procedure TEngineTest.MemoryLimitStopsRunawayAllocation;
begin
  FEngine.MemoryLimit := 8 * 1024 * 1024;
  FEngine.TimeLimitMs := 10000;
  { raddoppia una stringa: senza tetto arriverebbe a gigabyte in una trentina di giri }
  ExpectError('<%! var s: string; %><% s := ''0123456789abcdef''; while True do s := s + s; %>', pekLimit, -1, -1);
  { anche se lo script cattura l'eccezione }
  ExpectError('<%! var s: string; %><% s := ''0123456789abcdef''; while True do begin try s := s + s; except end; end; %>',
    pekLimit, -1, -1);
  { una sola chiamata a una funzione predefinita }
  ExpectError('<%! var s: string; %><% s := StringOfChar(''x'', 500000000); %>', pekLimit, -1, -1);
  ExpectError('<%! var a: array of Integer; %><% SetLength(a, 100000000); %>', pekLimit, -1, -1);
end;

procedure TEngineTest.OutputLimit;
begin
  FEngine.MaxOutputBytes := 10000;
  ExpectError('<% while True do Write(''0123456789''); %>', pekLimit, -1, -1);
  ExpectError('<% while True do begin try Response.Write(''0123456789''); except end; end; %>', pekLimit, -1, -1);
end;

procedure TEngineTest.EngineStillWorksAfterLimits;
var
  I: Integer;
begin
  FEngine.MemoryLimit := 8 * 1024 * 1024;
  FEngine.TimeLimitMs := 100;
  for I := 1 to 20 do
  begin
    ExpectError('<%! var s: string; %><% s := ''0123456789abcdef''; while True do s := s + s; %>', pekLimit, -1, -1);
    ExpectError('<% while True do ; %>', pekLimit, -1, -1);
    AssertEquals('ok 3', Render('ok <%= 1 + 2 %>'));
  end;
end;

procedure TEngineTest.LimitErrorsCarryPosition;
begin
  FEngine.TimeLimitMs := 150;
  { il ciclo è alla riga 3, colonne 3..30 }
  try
    Render('<%! var i: Integer; %>'#10'<p>x</p>'#10'<% while True do i := i + 1; %>');
    Fail('atteso EPspError');
  except
    on E: EPspError do
    begin
      AssertTrue(E.Kind = pekLimit);
      AssertEquals('riga: ' + E.Message, 3, E.Line);
      AssertTrue('colonna: ' + E.Message, (E.Col >= 3) and (E.Col <= 30));
    end;
  end;
  FEngine.TimeLimitMs := 5000;
  FEngine.MemoryLimit := 8 * 1024 * 1024;
  ExpectError('<%! var s: string; %>'#10#10'<% s := StringOfChar(''x'', 500000000); %>', pekLimit, 3, 4);
  FEngine.MaxOutputBytes := 1000;
  ExpectError('a'#10'<% while True do Write(''0123456789''); %>', pekLimit, 2, 18);
end;

procedure TEngineTest.SessionCountIsCapped;
var
  I: Integer;
begin
  FEngine.MaxSessions := 50;
  for I := 1 to 50 do
    Render('<% Session[''a''] := ''1''; %>');
  AssertEquals(50, FEngine.SessionCount);
  ExpectError('<% Session[''a''] := ''1''; %>', pekRuntime, 1, 4);
  AssertEquals(50, FEngine.SessionCount);
  { le scadute liberano posto }
  FEngine.SessionTimeoutSecs := 0;
  Sleep(1100);
  AssertEquals('ok', Render('<% Session[''a''] := ''1''; %>ok'));
  AssertEquals(1, FEngine.SessionCount);
end;

procedure TEngineTest.SessionSizeIsCapped;
begin
  FEngine.MaxSessionBytes := 1000;
  AssertEquals('ok', Render('<% Session[''a''] := StringOfChar(''x'', 900); Session[''a''] := StringOfChar(''y'', 900); %>ok'));
  ExpectError('<% Session[''a''] := StringOfChar(''x'', 900); Session[''b''] := StringOfChar(''x'', 200); %>',
    pekRuntime, 1, 44);
  ExpectError('<% Session[''a=b''] := ''x''; %>', pekRuntime, 1, 4);
end;

procedure TEngineTest.CsrfToken;
var
  Req: TPspRequest;
  Resp: TPspResponse;
  Id, Token, Seed, CookieToken: string;
begin
  { con una sessione: il token è della sessione }
  Req := TPspRequest.Create;
  Resp := TPspResponse.Create;
  try
    FEngine.RenderSource('<% Session[''x''] := 1; %><%= Session.CsrfToken %>|<%= Session.CsrfToken %>', 'test.psp', Req, Resp);
    Id := Resp.NewSessionId;
    Token := Copy(Resp.Body, 1, 32);
    AssertEquals('stesso token nella stessa sessione', Token + '|' + Token, Resp.Body);
    AssertEquals(32, Length(Id));
    AssertTrue('token diverso dall''identificativo di sessione', Token <> Id);
    AssertEquals('nessun cookie del token', -1, Resp.Cookies.IndexOfName(PspCsrfCookie));
  finally
    Req.Free;
    Resp.Free;
  end;
  Req := TPspRequest.Create;
  Resp := TPspResponse.Create;
  try
    Req.Cookies.Add(PspSessionCookie + '=' + Id);
    Req.Form.Add('t=' + Token);
    FEngine.RenderSource(
      '<% if Session.CheckCsrf(Request.Form(''t'')) then Write(''si'') else Write(''no''); %>|' +
      '<% if Session.CheckCsrf(''sbagliato'') then Write(''si'') else Write(''no''); %>|' +
      '<% if Session.CheckCsrf('''') then Write(''si'') else Write(''no''); %>',
      'test.psp', Req, Resp);
    AssertEquals('si|no|no', Resp.Body);
  finally
    Req.Free;
    Resp.Free;
  end;
  { senza sessione e senza cookie nessun token è valido }
  AssertEquals('no', Render('<% if Session.CheckCsrf(''' + Token + ''') then Write(''si'') else Write(''no''); %>'));

  { senza sessione: chiedere il token NON ne apre una; il token è legato a un cookie }
  Req := TPspRequest.Create;
  Resp := TPspResponse.Create;
  try
    FEngine.RenderSource('<%= Session.CsrfToken %>|<%= Session.CsrfToken %>', 'test.psp', Req, Resp);
    AssertEquals('nessuna sessione aperta', '', Resp.NewSessionId);
    CookieToken := Copy(Resp.Body, 1, Pos('|', Resp.Body) - 1);
    AssertEquals('stesso token nella stessa pagina', CookieToken + '|' + CookieToken, Resp.Body);
    AssertEquals(40, Length(CookieToken));
    Seed := Resp.Cookies.Values[PspCsrfCookie];
    AssertEquals('cookie con il valore casuale', 32, Length(Seed));
    AssertEquals('un cookie solo', 1, Resp.Cookies.Count);
    AssertEquals('nascosto a JavaScript', '0,1', Resp.CookieOptions.Values[PspCsrfCookie]);
    AssertTrue('il token non è il valore del cookie', Pos(Seed, CookieToken) = 0);
  finally
    Req.Free;
    Resp.Free;
  end;
  { alla pagina dopo: stesso cookie, stesso token, nessun cookie nuovo, e il token vale }
  Req := TPspRequest.Create;
  Resp := TPspResponse.Create;
  try
    Req.Cookies.Add(PspCsrfCookie + '=' + Seed);
    Req.Form.Add('t=' + CookieToken);
    FEngine.RenderSource('<%= Session.CsrfToken %>|' +
      '<% if Session.CheckCsrf(Request.Form(''t'')) then Write(''si'') else Write(''no''); %>|' +
      '<% if Session.CheckCsrf(''' + Seed + ''') then Write(''si'') else Write(''no''); %>',
      'test.psp', Req, Resp);
    AssertEquals(CookieToken + '|si|no', Resp.Body);
    AssertEquals('nessun cookie nuovo', 0, Resp.Cookies.Count);
    AssertEquals('ancora nessuna sessione', '', Resp.NewSessionId);
  finally
    Req.Free;
    Resp.Free;
  end;
  { con un altro cookie, con un cookie scritto male o senza cookie quel token non vale }
  Req := TPspRequest.Create;
  Resp := TPspResponse.Create;
  try
    Req.Cookies.Add(PspCsrfCookie + '=' + StringOfChar('a', 32));
    FEngine.RenderSource('<% if Session.CheckCsrf(''' + CookieToken + ''') then Write(''si'') else Write(''no''); %>', 'test.psp', Req, Resp);
    AssertEquals('no', Resp.Body);
  finally
    Req.Free;
    Resp.Free;
  end;
  Req := TPspRequest.Create;
  Resp := TPspResponse.Create;
  try
    Req.Cookies.Add(PspCsrfCookie + '=x');
    FEngine.RenderSource('<%= Session.CsrfToken %>', 'test.psp', Req, Resp);
    AssertEquals('un cookie non valido viene sostituito', 32, Length(Resp.Cookies.Values[PspCsrfCookie]));
  finally
    Req.Free;
    Resp.Free;
  end;
  AssertEquals('no', Render('<% if Session.CheckCsrf(''' + CookieToken + ''') then Write(''si'') else Write(''no''); %>'));
  { un modulo mostrato prima che la sessione nascesse resta valido dopo }
  Req := TPspRequest.Create;
  Resp := TPspResponse.Create;
  try
    Req.Cookies.Add(PspCsrfCookie + '=' + Seed);
    Req.Cookies.Add(PspSessionCookie + '=' + Id);
    FEngine.RenderSource('<% if Session.CheckCsrf(''' + CookieToken + ''') then Write(''si'') else Write(''no''); %>|' +
      '<% if Session.CheckCsrf(''' + Token + ''') then Write(''si'') else Write(''no''); %>|<%= Session.CsrfToken %>', 'test.psp', Req, Resp);
    AssertEquals('si|si|' + Token, Resp.Body);
  finally
    Req.Free;
    Resp.Free;
  end;
end;

procedure TEngineTest.SessionRegenerate;
var
  Req: TPspRequest;
  Resp: TPspResponse;
  OldId, NewId: string;
begin
  Req := TPspRequest.Create;
  Resp := TPspResponse.Create;
  try
    FEngine.RenderSource('<% Session[''u''] := ''bob''; %>', 'test.psp', Req, Resp);
    OldId := Resp.NewSessionId;
  finally
    Req.Free;
    Resp.Free;
  end;
  Req := TPspRequest.Create;
  Resp := TPspResponse.Create;
  try
    Req.Cookies.Add(PspSessionCookie + '=' + OldId);
    FEngine.RenderSource('<% Session.Regenerate; %><%= Session[''u''] %>', 'test.psp', Req, Resp);
    AssertEquals('bob', Resp.Body);
    NewId := Resp.NewSessionId;
    AssertTrue((NewId <> '') and (NewId <> OldId));
    AssertEquals(1, FEngine.SessionCount);
  finally
    Req.Free;
    Resp.Free;
  end;
  Req := TPspRequest.Create;
  Resp := TPspResponse.Create;
  try
    Req.Cookies.Add(PspSessionCookie + '=' + OldId);
    FEngine.RenderSource('[<%= Session[''u''] %>]', 'test.psp', Req, Resp);
    AssertEquals('il vecchio identificativo non vale più', '[]', Resp.Body);
  finally
    Req.Free;
    Resp.Free;
  end;
end;

procedure TEngineTest.CacheSizeIsCapped;
var
  I: Integer;
begin
  FEngine.MaxCachedPages := 5;
  for I := 1 to 12 do
  begin
    WritePage(Format('c%d.psp', [I]), IntToStr(I));
    AssertEquals(IntToStr(I), FEngine.Render(Format('%s/c%d.psp', [FDir, I])));
    AssertTrue('pagine in cache: ' + IntToStr(FEngine.CachedPages), FEngine.CachedPages <= 5);
  end;
  AssertEquals('3', FEngine.Render(FDir + '/c3.psp'));
end;

type
  TCompileThread = class(TThread)
  public
    Engine: TPspEngine;
    Seed, Failures: Integer;
    FirstError: string;
    procedure Execute; override;
  end;

procedure TCompileThread.Execute;
var
  I: Integer;
  S, Expected: string;
begin
  for I := 1 to 150 do
    try
      Expected := IntToStr((Seed + I) * 3) + '-' + IntToStr(Seed);
      S := Engine.RenderSource(
        Format('<%%! var a, b: Integer; function F(x: Integer): Integer; begin Result := x * 3; end; %%>' +
               '<%% a := %d; b := %d; %%><%%= F(a) %%>-<%%= b %%>', [Seed + I, Seed]), 'c.psp');
      if S <> Expected then
      begin
        Inc(Failures);
        if FirstError = '' then
          FirstError := 'atteso ' + Expected + ', ottenuto ' + Copy(S, 1, 60);
      end;
    except
      on E: Exception do
      begin
        Inc(Failures);
        if FirstError = '' then
          FirstError := E.ClassName + ': ' + E.Message;
      end;
    end;
end;

procedure TEngineTest.ConcurrentCompileWithoutLock;
var
  Threads: array[0..7] of TCompileThread;
  I: Integer;
begin
  FEngine.SerializeCompile := False;
  for I := 0 to High(Threads) do
  begin
    Threads[I] := TCompileThread.Create(True);
    Threads[I].Engine := FEngine;
    Threads[I].Seed := (I + 1) * 1000;
  end;
  for I := 0 to High(Threads) do
    Threads[I].Start;
  for I := 0 to High(Threads) do
  begin
    Threads[I].WaitFor;
    AssertEquals('thread ' + IntToStr(I) + ': ' + Threads[I].FirstError, 0, Threads[I].Failures);
    Threads[I].Free;
  end;
end;

procedure TEngineTest.IncludeFile;
begin
  WritePage('testa.inc', '<%! var Titolo: string; %><% Titolo := ''Ciao''; %><h1><%= Titolo %></h1>'#10);
  WritePage('p.psp', 'A'#10'<!--#include file="testa.inc"-->B <%= Titolo %>!');
  AssertEquals('A'#10'<h1>Ciao</h1>'#10'B Ciao!', FEngine.Render(FDir + '/p.psp'));
  { spazi e maiuscole nella direttiva, come li accetta ASP }
  WritePage('q.psp', '<!-- #INCLUDE FILE = "testa.inc" -->fine');
  AssertEquals('<h1>Ciao</h1>'#10'fine', FEngine.Render(FDir + '/q.psp'));
end;

procedure TEngineTest.IncludeNestedAndVirtual;
begin
  WritePage('parti/a.inc', '[a<!--#include file="b.inc"-->]');
  WritePage('parti/b.inc', 'b<!--#include virtual="/comune/c.inc"-->');
  WritePage('comune/c.inc', 'c');
  WritePage('sub/p.psp', '<!--#include file="../parti/a.inc"-->|<!--#include virtual="comune/c.inc"-->');
  AssertEquals('[abc]|c', FEngine.Render(FDir + '/sub/p.psp'));
end;

procedure TEngineTest.IncludeErrorsNameTheIncludedFile;
begin
  WritePage('rotta.inc', 'riga uno'#10'<% nonEsiste := 1; %>');
  WritePage('p.psp', 'x'#10'y'#10'<!--#include file="rotta.inc"-->');
  try
    FEngine.Render(FDir + '/p.psp');
    Fail('atteso EPspError');
  except
    on E: EPspError do
    begin
      AssertTrue(E.Kind = pekCompile);
      AssertEquals(FDir + '/rotta.inc', E.FileName);
      AssertEquals(2, E.Line);
      AssertEquals(4, E.Col);
    end;
  end;
  WritePage('esplode.inc', '<%! var A: array of Integer; %>'#10'<% SetLength(A, 1);'#10'  A[9] := 1; %>');
  WritePage('r.psp', 'prima'#10'<!--#include file="esplode.inc"-->'#10'<% A[0] := 2; %>dopo');
  try
    FEngine.Render(FDir + '/r.psp');
    Fail('atteso EPspError');
  except
    on E: EPspError do
    begin
      AssertTrue(E.Kind = pekRuntime);
      AssertEquals(FDir + '/esplode.inc', E.FileName);
      AssertEquals(3, E.Line);
      AssertEquals(3, E.Col);
    end;
  end;
  { e un errore nella pagina, dopo l'inclusione, resta attribuito alla pagina con la riga giusta }
  WritePage('ok.inc', 'uno'#10'due'#10'tre'#10);
  WritePage('s.psp', '<!--#include file="ok.inc"-->'#10'<% zzz; %>');
  try
    FEngine.Render(FDir + '/s.psp');
    Fail('atteso EPspError');
  except
    on E: EPspError do
    begin
      AssertEquals(FDir + '/s.psp', E.FileName);
      AssertEquals(2, E.Line);
      AssertEquals(4, E.Col);
    end;
  end;
end;

procedure TEngineTest.IncludeChangeRecompilesThePage;
begin
  WritePage('v.inc', 'uno');
  WritePage('p.psp', '[<!--#include file="v.inc"-->]');
  AssertEquals('[uno]', FEngine.Render(FDir + '/p.psp'));
  AssertEquals('[uno]', FEngine.Render(FDir + '/p.psp'));
  AssertEquals(1, FEngine.CompileCount);
  WritePage('v.inc', 'due');
  AssertEquals('[due]', FEngine.Render(FDir + '/p.psp'));
  AssertEquals(2, FEngine.CompileCount);
  DeleteFile(FDir + '/v.inc');
  try
    FEngine.Render(FDir + '/p.psp');
    Fail('atteso EPspError');
  except
    on E: EPspError do
    begin
      AssertTrue(E.Kind = pekTranslate);
      AssertEquals(FDir + '/p.psp', E.FileName);
      AssertEquals(1, E.Line);
      AssertEquals(2, E.Col);
    end;
  end;
end;

procedure TEngineTest.IncludeCycleAndDepth;
var
  I: Integer;
begin
  WritePage('a.inc', 'a<!--#include file="b.inc"-->');
  WritePage('b.inc', 'b<!--#include file="a.inc"-->');
  WritePage('p.psp', '<!--#include file="a.inc"-->');
  try
    FEngine.Render(FDir + '/p.psp');
    Fail('atteso EPspError');
  except
    on E: EPspError do
    begin
      AssertTrue(E.Kind = pekTranslate);
      AssertEquals(FDir + '/b.inc', E.FileName);
    end;
  end;
  WritePage('se.psp', 'x<!--#include file="se.psp"-->');
  try
    FEngine.Render(FDir + '/se.psp');
    Fail('atteso EPspError');
  except
    on E: EPspError do
      AssertTrue(E.Kind = pekTranslate);
  end;
  { una catena lunga ma senza cicli si ferma al massimo di profondità }
  for I := 1 to 30 do
    WritePage(Format('d%d.inc', [I]), Format('%d<!--#include file="d%d.inc"-->', [I, I + 1]));
  WritePage('d31.inc', 'fine');
  WritePage('deep.psp', '<!--#include file="d1.inc"-->');
  try
    FEngine.Render(FDir + '/deep.psp');
    Fail('atteso EPspError');
  except
    on E: EPspError do
      AssertTrue(E.Kind = pekTranslate);
  end;
  { lo stesso file incluso due volte, senza ciclo, è lecito }
  WritePage('due.inc', 'x');
  WritePage('due.psp', '<!--#include file="due.inc"--><!--#include file="due.inc"-->');
  AssertEquals('xx', FEngine.Render(FDir + '/due.psp'));
end;

procedure TEngineTest.IncludeOutsideRootIsRefused;

  procedure Refused(const Directive: string);
  begin
    WritePage('sito/p.psp', 'a'#10'  ' + Directive);
    try
      FEngine.Render(FDir + '/sito/p.psp');
      Fail('atteso EPspError per ' + Directive);
    except
      on E: EPspError do
      begin
        AssertTrue(Directive, E.Kind = pekTranslate);
        AssertEquals(2, E.Line);
        AssertEquals(3, E.Col);
      end;
    end;
  end;

begin
  WritePage('segreto.inc', 'SEGRETO');
  WritePage('sito/dentro.inc', 'ok');
  FEngine.IncludeRoot := FDir + '/sito';
  WritePage('sito/buona.psp', '<!--#include file="dentro.inc"-->');
  AssertEquals('ok', FEngine.Render(FDir + '/sito/buona.psp'));
  Refused('<!--#include file="../segreto.inc"-->');
  Refused('<!--#include virtual="/../segreto.inc"-->');
  Refused('<!--#include file="/etc/passwd"-->');
  Refused('<!--#include virtual="/etc/passwd"-->');
  Refused('<!--#include file="manca.inc"-->');
  Refused('<!--#include file="."-->');
  {$ifdef unix}
  fpSymlink(PChar(FDir + '/segreto.inc'), PChar(FDir + '/sito/link.inc'));
  Refused('<!--#include file="link.inc"-->');
  {$endif}
end;

procedure TEngineTest.IncludeMalformedAndComments;
begin
  WritePage('c.psp', '<!-- un commento --><!--[if IE]>x<![endif]--><!DOCTYPE html><!-- #includere no -->');
  AssertEquals('<!-- un commento --><!--[if IE]>x<![endif]--><!DOCTYPE html><!-- #includere no -->',
    FEngine.Render(FDir + '/c.psp'));
  WritePage('m.psp', 'a<!--#include "x.inc"-->');
  try
    FEngine.Render(FDir + '/m.psp');
    Fail('atteso EPspError');
  except
    on E: EPspError do
    begin
      AssertTrue(E.Kind = pekTranslate);
      AssertEquals(2, E.Col);
    end;
  end;
  { dentro un blocco di codice la direttiva non è una direttiva }
  WritePage('k.psp', '<% Write(''<!--#include file="x.inc"-->''); %>');
  AssertEquals('<!--#include file="x.inc"-->', FEngine.Render(FDir + '/k.psp'));
end;

procedure TEngineTest.RepeatedValues;
var
  Req: TPspRequest;
  Resp: TPspResponse;
begin
  Req := TPspRequest.Create;
  Resp := TPspResponse.Create;
  try
    Req.Query.Add('c=rosso');
    Req.Query.Add('x=1');
    Req.Query.Add('c=verde');
    Req.Form.Add('f=a');
    Req.Form.Add('f=b');
    Req.Form.Add('f=c');
    FEngine.RenderSource(
      '<%! var i: Integer; %><%= Request.QueryCount(''c'') %>:<% for i := 1 to Request.QueryCount(''c'') do Write(Request.QueryItem(''c'', i) + '',''); %>' +
      '|<%= Request.QueryString(''c'') %>|<%= Request.QueryCount(''manca'') %>|[<%= Request.QueryItem(''c'', 9) %>]' +
      '|<%= Request.FormCount(''f'') %>:<%= Request.FormItem(''f'', 3) %>',
      'test.psp', Req, Resp);
    AssertEquals('2:rosso,verde,|rosso|0|[]|3:c', Resp.Body);
  finally
    Req.Free;
    Resp.Free;
  end;
end;

procedure TEngineTest.CookieOptionsAndExpires;
var
  Req: TPspRequest;
  Resp: TPspResponse;
begin
  Req := TPspRequest.Create;
  Resp := TPspResponse.Create;
  try
    FEngine.RenderSource(
      '<% Response.SetCookie(''tema'', ''scuro'', 30, True); Response.SetCookie(''vista'', ''1'', 0, False); ' +
      'Response.Expires := 10; %>', 'test.psp', Req, Resp);
    AssertEquals('scuro', Resp.Cookies.Values['tema']);
    AssertEquals('30,1', Resp.CookieOptions.Values['tema']);
    AssertEquals('0,0', Resp.CookieOptions.Values['vista']);
    AssertEquals('max-age=600', Resp.Headers.Values['Cache-Control']);
  finally
    Req.Free;
    Resp.Free;
  end;
  Req := TPspRequest.Create;
  Resp := TPspResponse.Create;
  try
    FEngine.RenderSource('<% Response.Expires := 0; %>', 'test.psp', Req, Resp);
    AssertEquals('no-store', Resp.Headers.Values['Cache-Control']);
  finally
    Req.Free;
    Resp.Free;
  end;
  ExpectError('<% Response.SetCookie(''a'', ''v; Domain=x'', 1, True); %>', pekRuntime, 1, 4);
  ExpectError('<% Response.SetCookie(''a'', ''v'', -1, True); %>', pekRuntime, 1, 4);
end;

procedure TEngineTest.UrlDecode;
begin
  AssertEquals('a b&c=è|100%|x',
    Render('<%= Server.URLDecode(''a+b%26c%3D%C3%A8'') %>|<%= Server.URLDecode(''100%'') %>|<%= Server.URLDecode(Server.URLEncode(''x'')) %>'));
end;

procedure TEngineTest.SessionTimeout;
var
  Req: TPspRequest;
  Resp: TPspResponse;
  Id: string;
begin
  AssertEquals('20', Render('<%= Session.Timeout %>'));
  Req := TPspRequest.Create;
  Resp := TPspResponse.Create;
  try
    FEngine.RenderSource('<% Session.Timeout := 5; %><%= Session.Timeout %>', 'test.psp', Req, Resp);
    AssertEquals('5', Resp.Body);
    Id := Resp.NewSessionId;
    AssertTrue(Id <> '');
  finally
    Req.Free;
    Resp.Free;
  end;
  { la scadenza breve del server non tocca una sessione che ne ha chiesta una più lunga }
  FEngine.SessionTimeoutSecs := 1;
  Sleep(1200);
  Req := TPspRequest.Create;
  Resp := TPspResponse.Create;
  try
    Req.Cookies.Add(PspSessionCookie + '=' + Id);
    FEngine.RenderSource('<%= Session.Timeout %>', 'test.psp', Req, Resp);
    AssertEquals('5', Resp.Body);
  finally
    Req.Free;
    Resp.Free;
  end;
  ExpectError('<% Session.Timeout := 0; %>', pekRuntime, 1, 4);
  ExpectError('<% Session.Timeout := 100000; %>', pekRuntime, 1, 4);
end;

procedure TEngineTest.ApplicationValues;
begin
  AssertEquals('[]', Render('[<%= Application[''visite''] %>]'));
  AssertEquals('1', Render('<% Application[''visite''] := ''1''; %><%= Application[''visite''] %>'));
  { resta fra una richiesta e l'altra, senza cookie }
  AssertEquals('1', Render('<%= Application[''visite''] %>'));
  ExpectError('<% Application[''a=b''] := ''x''; %>', pekRuntime, 1, 4);
  ExpectError('<% Application[''grande''] := StringOfChar(''x'', 2000000); %>', pekRuntime, 1, 4);
end;

type
  TCounterThread = class(TThread)
  public
    Engine: TPspEngine;
    Failures: Integer;
    procedure Execute; override;
  end;

procedure TCounterThread.Execute;
var
  I: Integer;
begin
  for I := 1 to 250 do
    try
      Engine.RenderSource(
        '<% Application.Lock; Application[''n''] := IntToStr(StrToIntDef(Application[''n''], 0) + 1); Application.Unlock; %>',
        'c.psp');
    except
      Inc(Failures);
    end;
end;

procedure TEngineTest.ApplicationLockUnderThreads;
var
  Threads: array[0..7] of TCounterThread;
  I: Integer;
begin
  for I := 0 to High(Threads) do
  begin
    Threads[I] := TCounterThread.Create(True);
    Threads[I].Engine := FEngine;
  end;
  for I := 0 to High(Threads) do
    Threads[I].Start;
  for I := 0 to High(Threads) do
  begin
    Threads[I].WaitFor;
    AssertEquals(0, Threads[I].Failures);
    Threads[I].Free;
  end;
  { 8 thread x 250 incrementi: con il blocco nessun aggiornamento va perso }
  AssertEquals('2000', Render('<%= Application[''n''] %>'));
end;

procedure TEngineTest.ApplicationLockReleasedWhenPageDies;
var
  T: QWord;
begin
  FEngine.TimeLimitMs := 200;
  { pagina che prende il blocco e non lo rilascia: per errore, per limite di tempo, o uscendo }
  ExpectError('<%! var a: array of Integer; %><% Application.Lock; a[3] := 1; %>', pekRuntime, -1, -1);
  ExpectError('<% Application.Lock; while True do ; %>', pekLimit, -1, -1);
  Render('<% Application.Lock; Application.Lock; %>');
  T := GetTickCount64;
  AssertEquals('ok', Render('<% Application.Lock; Application.Unlock; Application.Unlock; %>ok'));
  AssertTrue('il blocco era libero', GetTickCount64 - T < 150);
end;

procedure TEngineTest.DateAndNumberUtilities;
var
  S: string;
begin
  AssertEquals('2026-12-07 14:05',
    Render('<%= FormatDateTime(''yyyy-mm-dd hh:nn'', ParseDateTime(''yyyy-mm-dd hh:nn'', ''2026-12-07 14:05'')) %>'));
  { aritmetica sulle date: un giorno è 1.0 }
  AssertEquals('2027-01-01',
    Render('<%= FormatDateTime(''yyyy-mm-dd'', ParseDateTime(''yyyy-mm-dd'', ''2026-12-25'') + 7) %>'));
  AssertEquals('1234.50|0.3|007',
    Render('<%= FormatFloat(''0.00'', 1234.5) %>|<%= FormatFloat(''0.#'', 0.25 + 0.05) %>|<%= FormatFloat(''000'', 7) %>'));
  S := Render('<%= FormatDateTime(''yyyy-mm-dd'', Now) %>|<%= FormatDateTime(''yyyy-mm-dd'', Date) %>|<% if Now >= Date then Write(''ok''); %>');
  AssertEquals(FormatDateTime('yyyy-mm-dd', Now) + '|' + FormatDateTime('yyyy-mm-dd', Now) + '|ok', S);
  ExpectError('<%= ParseDateTime(''yyyy-mm-dd'', ''non una data'') %>', pekRuntime, -1, -1);
  { mese, giorno o anno a zero: ScanDateTime li lascerebbe passare come «nessuna data» }
  ExpectError('<%= ParseDateTime(''yyyy-mm-dd'', ''2026-00-10'') %>', pekRuntime, -1, -1);
  ExpectError('<%= ParseDateTime(''yyyy-mm-dd'', ''2026-12-00'') %>', pekRuntime, -1, -1);
  ExpectError('<%= ParseDateTime(''yyyy-mm-dd'', ''0000-01-01'') %>', pekRuntime, -1, -1);
  { un formato parziale resta com'era: il testo deve corrispondere, la data non si conta }
  AssertEquals('zero', 'no no si si si si no 1899-12-30 08:30',
    Render('<%! procedure Dice(Valore: Boolean); begin if Valore then Write(''si '') else Write(''no ''); end; %>' +
      '<% Dice(IsDate(''yyyy-mm-dd'', ''2026-00-10'')); Dice(IsDate(''yyyy-mm-dd'', ''2026-12-00'')); Dice(IsDate(''hh:nn'', ''08:30''));' +
      ' Dice(IsDate(''yyyy-mm-dd'', ''1899-12-30'')); Dice(IsDate(''yyyy-mm'', ''2026-12'')); Dice(IsDate(''mm-yy'', ''12-28'')); Dice(IsDate(''mm-yy'', ''dicembre'')); %><%= FormatDateTime(''yyyy-mm-dd hh:nn'', ParseDateTime(''hh:nn'', ''08:30'')) %>'));
end;

procedure TEngineTest.Utf8Utilities;
begin
  AssertEquals('5|10|3', Render('<%= Utf8Length(''caffè'') %>|<%= Length(''caffè €'') + 0 %>|<%= Utf8Length(''日本語'') %>'));
  AssertEquals('è €|日本|語||caffè',
    Render('<%= Utf8Copy(''caffè €'', 5, 3) %>|<%= Utf8Copy(''日本語'', 1, 2) %>|<%= Utf8Copy(''日本語'', 3, 10) %>|<%= Utf8Copy(''abc'', 9, 2) %>|<%= Utf8Copy(''caffè'', 1, 5) %>'));
end;

procedure TEngineTest.SessionsSurviveSaveAndLoad;
var
  Req: TPspRequest;
  Resp: TPspResponse;
  Id, Token, FileName: string;
  Other: TPspEngine;
  Info: TSearchRec;
  Saved: TStringList;
begin
  FileName := FDir + '/sessioni.dat';
  Req := TPspRequest.Create;
  Resp := TPspResponse.Create;
  try
    FEngine.RenderSource(
      '<% Session[''nome''] := ''Zoë = "x"''#10''riga due''; Session[''vuoto''] := ''''; Session.Timeout := 7; %><%= Session.CsrfToken %>',
      'test.psp', Req, Resp);
    Id := Resp.NewSessionId;
    Token := Resp.Body;
  finally
    Req.Free;
    Resp.Free;
  end;
  FEngine.SaveSessions(FileName);
  FEngine.SaveSessions(FileName);
  AssertFalse('niente file temporaneo rimasto', FileExists(FileName + '.tmp'));
  { l'ultimo uso è scritto in secondi Unix veri (UTC), non in ora locale: lo stesso file lo
    rilegge la versione per Blaise, e vale a cavallo del cambio dell'ora }
  Saved := TStringList.Create;
  try
    Saved.LoadFromFile(FileName);
    {$ifdef unix}
    AssertTrue('ora Unix dell''ultimo uso: ' + Saved[1], Abs(StrToInt64(Copy(Saved[1], 36, 10)) - fpTime) <= 5);
    {$endif}
  finally
    Saved.Free;
  end;
  {$ifdef unix}
  AssertEquals(0, FindFirst(FileName, faAnyFile, Info));
  AssertEquals('permessi 0600', &600, Info.Mode and &777);
  FindClose(Info);
  {$endif}
  Other := TPspEngine.Create;
  try
    AssertEquals(1, Other.LoadSessions(FileName));
    AssertEquals(1, Other.SessionCount);
    Req := TPspRequest.Create;
    Resp := TPspResponse.Create;
    try
      Req.Cookies.Add(PspSessionCookie + '=' + Id);
      Req.Form.Add('t=' + Token);
      Other.RenderSource(
        '<%= Session[''nome''] %>|<%= Session.Timeout %>|<% if Session.CheckCsrf(Request.Form(''t'')) then Write(''csrf ok''); %>|<%= Session.SessionID %>',
        'test.psp', Req, Resp);
      AssertEquals('Zoë = "x"'#10'riga due|7|csrf ok|' + Id, Resp.Body);
      AssertEquals('nessun nuovo cookie', '', Resp.NewSessionId);
    finally
      Req.Free;
      Resp.Free;
    end;
    { caricare due volte non duplica }
    AssertEquals(0, Other.LoadSessions(FileName));
  finally
    Other.Free;
  end;
  { una sessione scaduta non viene né salvata né caricata }
  Other := TPspEngine.Create;
  try
    Other.SessionTimeoutSecs := 1;
    Other.RenderSource('<% Session[''a''] := ''b''; %>', 'test.psp');
    Sleep(1200);
    Other.SaveSessions(FileName);
    AssertEquals(0, FEngine.LoadSessions(FileName));
  finally
    Other.Free;
  end;
end;

procedure TEngineTest.SessionFileMalformedLoadsNothing;

  procedure Bad(const Content: string);
  var
    Raised: Boolean;
  begin
    WritePage('s.dat', Content);
    Raised := False;
    try
      FEngine.LoadSessions(FDir + '/s.dat');
    except
      Raised := True;
    end;
    AssertTrue('atteso un errore per: ' + Content, Raised);
    AssertEquals(0, FEngine.SessionCount);
  end;

const
  GoodId = '0123456789abcdef0123456789abcdef';
begin
  Bad('');
  Bad('altro'#10);
  Bad('PSPSESSIONS 1'#10'S corto 1 0 - 0'#10);
  Bad('PSPSESSIONS 1'#10'S ' + GoodId + ' 99999999999 0 - 2'#10'61 62'#10);
  Bad('PSPSESSIONS 1'#10'S ' + GoodId + ' 99999999999 0 - 1'#10'6 62'#10);
  Bad('PSPSESSIONS 1'#10'S ' + GoodId + ' 99999999999 0 - 1'#10'zz 62'#10);
  { una sessione buona seguita da una rotta: non si carica nemmeno la buona }
  Bad('PSPSESSIONS 1'#10'S ' + GoodId + ' 99999999999 0 - 0'#10'S ../etc 1 0 - 0'#10);
end;

procedure TEngineTest.ConfigFileBecomesOptions;
var
  Args: TStringList;
  Raised: Boolean;
begin
  WritePage('psp.ini', '; commento'#10'[altro]'#10'port = 1'#10'[psp]'#10'Port = 8123'#10'dev = 1'#10 +
    'quiet = no'#10'trust-proxy = true'#10'log = /var/log/x y.log'#10);
  Args := TStringList.Create;
  try
    PspReadConfig(FDir + '/psp.ini', Args);
    AssertEquals('--port=8123'#10'--dev'#10'--trust-proxy'#10'--log=/var/log/x y.log'#10, Args.Text);
    Args.Clear;
    WritePage('rotto.ini', '[psp]'#10'dev = forse'#10);
    Raised := False;
    try
      PspReadConfig(FDir + '/rotto.ini', Args);
    except
      Raised := True;
    end;
    AssertTrue('valore non booleano rifiutato', Raised);
    Raised := False;
    try
      PspReadConfig(FDir + '/manca.ini', Args);
    except
      Raised := True;
    end;
    AssertTrue('file mancante rifiutato', Raised);
  finally
    Args.Free;
  end;
end;

procedure TEngineTest.ServerOptionsAreValidated;

  function Build(const Options: array of string; out Port: Integer): Boolean;
  var
    Args: TStringList;
    Server: TPspServer;
    I: Integer;
  begin
    Result := True;
    Port := 0;
    Args := TStringList.Create;
    try
      Args.Add('--root=' + FDir);
      for I := 0 to High(Options) do
        Args.Add(Options[I]);
      try
        Server := TPspServer.Create(Args, 8080);
        try
          Port := Server.Port;
          if Server.Handler.Engine.TimeLimitMs = 1234 then
            Port := -Port;
        finally
          Server.Free;
        end;
      except
        Result := False;
      end;
    finally
      Args.Free;
    end;
  end;

var
  Port: Integer;
begin
  AssertTrue(Build([], Port));
  AssertEquals(8080, Port);
  { l'opzione che viene dopo (la riga di comando dopo il file) prevale }
  AssertTrue(Build(['--port=1', '--time-limit=1234', '--port=9001'], Port));
  AssertEquals(-9001, Port);
  AssertFalse(Build(['--port=abc'], Port));
  AssertFalse(Build(['--port=70000'], Port));
  AssertFalse(Build(['--sconosciuta=1'], Port));
  AssertFalse(Build(['--dev=1'], Port));
  AssertFalse(Build(['--port'], Port));
  AssertFalse(Build(['file.txt'], Port));
  AssertFalse(Build(['--root=/non/esiste'], Port));
end;

function ReadWholeFile(const FileName: string): string;
var
  F: TFileStream;
begin
  F := TFileStream.Create(FileName, fmOpenRead or fmShareDenyNone);
  try
    SetLength(Result, F.Size);
    if F.Size > 0 then
      F.ReadBuffer(Result[1], F.Size);
  finally
    F.Free;
  end;
end;

procedure TEngineTest.UploadIsDescribedAndSaved;
var
  Req: TPspRequest;
  Resp: TPspResponse;
  Info: TSearchRec;
begin
  WritePage('tmp/CGI001', 'contenuto'#0'binario'#255);
  ForceDirectories(FDir + '/caricati');
  FEngine.UploadDir := FDir + '/caricati';
  Req := TPspRequest.Create;
  Resp := TPspResponse.Create;
  try
    Req.AddUpload('allegato', 'C:\Documenti\relazione finale (1).PDF', 'application/pdf',
      FDir + '/tmp/CGI001', 18);
    FEngine.RenderSource(
      '<%= Request.FileCount %>|<%= Request.FileField(1) %>|<%= Request.FileName(1) %>|<%= Request.FileType(1) %>|' +
      '<%= Request.FileSize(1) %>|<%= Request.SafeFileName(1) %>|' +
      '<%= Request.SaveFile(1, Request.SafeFileName(1)) %>|<%= Request.SaveFile(1, Request.SafeFileName(1)) %>',
      'test.psp', Req, Resp);
    AssertEquals('1|allegato|relazione finale (1).PDF|application/pdf|18|relazione_finale__1_.PDF|True|False',
      Resp.Body);
  finally
    Req.Free;
    Resp.Free;
  end;
  AssertEquals('contenuto'#0'binario'#255, ReadWholeFile(FDir + '/caricati/relazione_finale__1_.PDF'));
  {$ifdef unix}
  AssertEquals(0, FindFirst(FDir + '/caricati/relazione_finale__1_.PDF', faAnyFile, Info));
  AssertEquals('non eseguibile', 0, Info.Mode and &111);
  FindClose(Info);
  {$endif}
  AssertEquals('0', Render('<%= Request.FileCount %>'));
  ExpectError('<%= Request.FileName(1) %>', pekRuntime, -1, -1);
end;

{ Il corpo di un modulo con file, riletto: parti nell'ordine d'invio, file vuoti compresi, e un
  corpo non intero riconosciuto (il server risponde 400). }
procedure TEngineTest.MultipartPartsInTheOrderSent;
const
  Line = #13#10;
  Kind = 'multipart/form-data; boundary=XYZ';
var
  Parts: TPspParts;
  Body: string;

  function DataOf(Index: Integer): string;
  begin
    Result := Copy(Body, Parts[Index].DataStart, Parts[Index].DataLength);
  end;

begin
  Body := '--XYZ' + Line + 'Content-Disposition: form-data; name="allegato"; filename="a b.txt"' + Line +
    'Content-Type: text/plain' + Line + Line + 'primo' + Line +
    '--XYZ' + Line + 'Content-Disposition: form-data; name="vuoto"; filename="vuoto.bin"' + Line + Line + Line +
    '--XYZ' + Line + 'content-disposition: form-data; name=testo' + Line + Line + 'uno' + Line + '--XY' + Line + Line +
    '--XYZ' + Line + 'Content-Type: text/plain' + Line + Line + 'orfano' + Line +
    '--XYZ--' + Line;
  Parts := PspMultipartParts(Kind, Body);
  AssertEquals(4, Length(Parts));
  AssertEquals('allegato|a b.txt|text/plain|primo',
    Parts[0].Name + '|' + Parts[0].FileName + '|' + Parts[0].ContentType + '|' + DataOf(0));
  AssertEquals('vuoto|vuoto.bin|0', Parts[1].Name + '|' + Parts[1].FileName + '|' + IntToStr(Parts[1].DataLength));
  { nel contenuto conta solo il confine intero }
  AssertEquals('testo||uno' + Line + '--XY' + Line, Parts[2].Name + '|' + Parts[2].FileName + '|' + DataOf(2));
  AssertEquals('DummyFileItem3|orfano', Parts[3].Name + '|' + DataOf(3));
  AssertTrue(PspIsMultipart('Multipart/Form-Data; boundary=x'));
  AssertFalse(PspIsMultipart('application/x-www-form-urlencoded'));
  AssertEquals('un confine', PspMultipartBoundary('multipart/form-data; BOUNDARY="un confine"; charset=utf-8'));
  AssertEquals('a=b', PspMultipartBoundary('multipart/form-data; charset=utf-8; boundary=a=b ; altro=1'));
  AssertEquals('', PspMultipartBoundary('multipart/form-data'));
  AssertEquals(1, Length(PspMultipartParts('multipart/form-data; boundary=XYZ; charset=utf-8',
    '--XYZ' + Line + 'Content-Disposition: form-data; name="t"' + Line + Line + 'x' + Line + '--XYZ--')));
  { non intero: senza chiusura, confine diverso, testo prima del confine, confine non dichiarato }
  AssertTrue(PspMultipartIsComplete(Kind, Body));
  AssertTrue(PspMultipartIsComplete(Kind, '--XYZ--' + Line));
  AssertEquals(0, Length(PspMultipartParts(Kind, '--XYZ--' + Line)));
  AssertFalse(PspMultipartIsComplete(Kind, Copy(Body, 1, Length(Body) - 9)));
  AssertEquals(0, Length(PspMultipartParts(Kind, Copy(Body, 1, Length(Body) - 9))));
  AssertFalse(PspMultipartIsComplete('multipart/form-data; boundary=ABC', Body));
  AssertFalse(PspMultipartIsComplete(Kind, 'prima' + Line + Body));
  AssertFalse(PspMultipartIsComplete('multipart/form-data', Body));
  AssertFalse(PspMultipartIsComplete('multipart/form-data; boundary=', '----'));
  AssertFalse(PspMultipartIsComplete(Kind, ''));
end;

{ Un file caricato che non ha un file temporaneo (vuoto, per esempio) vive in memoria e si usa
  come gli altri. }
procedure TEngineTest.UploadKeptInMemory;
var
  Req: TPspRequest;
  Resp: TPspResponse;
  Photo: string;
begin
  ForceDirectories(FDir + '/caricati');
  FEngine.UploadDir := FDir + '/caricati';
  Photo := ReadWholeFile('tests/immagini/girata.jpg');
  AssertTrue('tests/immagini/girata.jpg non si legge', Photo <> '');
  Req := TPspRequest.Create;
  Resp := TPspResponse.Create;
  try
    Req.AddUploadData('a', 'vuoto.bin', 'application/octet-stream', '');
    Req.AddUploadData('b', 'foto.jpg', 'image/jpeg', Photo);
    FEngine.RenderSource(
      '<%= Request.FileCount %>|<%= Request.FileSize(1) %>|[<%= Request.FileKind(1) %>]|<%= Request.FileImageWidth(1) %>|' +
      '<%= Request.SaveFile(1, ''vuoto.bin'') %>|<%= Request.SaveFile(1, ''vuoto.bin'') %>|<%= Request.SaveImage(1, ''vuota.jpg'', 10, 10) %>|' +
      '<%= Request.FileSize(2) %>|<%= Request.FileKind(2) %>|<%= Request.FileImageWidth(2) %>x<%= Request.FileImageHeight(2) %>|' +
      '<%= Request.SaveFile(2, ''foto.jpg'') %>|<%= Request.SaveImage(2, ''piccola.jpg'', 100, 100) %>|' +
      '<%= Server.UploadImageWidth(''piccola.jpg'') %>x<%= Server.UploadImageHeight(''piccola.jpg'') %>',
      'test.psp', Req, Resp);
    AssertEquals('2|0|[]|0|True|False|False|' + IntToStr(Length(Photo)) + '|image/jpeg|320x480|True|True|67x100', Resp.Body);
  finally
    Req.Free;
    Resp.Free;
  end;
  AssertTrue(FileExists(FDir + '/caricati/vuoto.bin'));
  AssertEquals('', ReadWholeFile(FDir + '/caricati/vuoto.bin'));
  AssertFalse('un''immagine non leggibile non lascia file', FileExists(FDir + '/caricati/vuota.jpg'));
  AssertTrue(ReadWholeFile(FDir + '/caricati/foto.jpg') = Photo);
end;

procedure TEngineTest.UploadNamesAreConfined;

  procedure Refused(const Name: string);
  var
    Req: TPspRequest;
    Resp: TPspResponse;
    Raised: Boolean;
  begin
    Req := TPspRequest.Create;
    Resp := TPspResponse.Create;
    Raised := False;
    try
      Req.AddUpload('f', 'x.txt', 'text/plain', FDir + '/tmp/CGI002', 3);
      Req.Query.Add('n=' + Name);
      try
        FEngine.RenderSource('<% Request.SaveFile(1, Request.QueryString(''n'')); %>', 'test.psp', Req, Resp);
      except
        on E: EPspError do
          Raised := E.Kind = pekRuntime;
      end;
    finally
      Req.Free;
      Resp.Free;
    end;
    AssertTrue('nome da rifiutare: ' + Name, Raised);
  end;

var
  Req: TPspRequest;
  Resp: TPspResponse;
  Rec: TSearchRec;
  Found: Integer;
begin
  WritePage('tmp/CGI002', 'abc');
  ForceDirectories(FDir + '/caricati');
  { senza cartella configurata non si salva nulla }
  Refused('buono.txt');
  FEngine.UploadDir := FDir + '/caricati';
  Refused('');
  Refused('../fuori.txt');
  Refused('sotto/dentro.txt');
  Refused('/etc/cron.d/x');
  Refused('.htaccess');
  Refused('pagina.psp');
  Refused('Pagina.PSP');
  Refused('parte.inc');
  Refused('nome con spazi.txt');
  Refused('a'#0'.txt');
  Refused('è.txt');
  Refused(StringOfChar('a', 101));
  {$ifdef unix}
  { un collegamento simbolico già presente con quel nome non viene seguito }
  fpSymlink(PChar(FDir + '/bersaglio.txt'), PChar(FDir + '/caricati/link.txt'));
  Req := TPspRequest.Create;
  Resp := TPspResponse.Create;
  try
    Req.AddUpload('f', 'x.txt', 'text/plain', FDir + '/tmp/CGI002', 3);
    FEngine.RenderSource('<%= Request.SaveFile(1, ''link.txt'') %>', 'test.psp', Req, Resp);
    AssertEquals('False', Resp.Body);
  finally
    Req.Free;
    Resp.Free;
  end;
  AssertFalse(FileExists(FDir + '/bersaglio.txt'));
  {$endif}
  { nella cartella non è stato creato nulla oltre al collegamento }
  Found := 0;
  if FindFirst(FDir + '/caricati/*', faAnyFile, Rec) = 0 then
  begin
    repeat
      if (Rec.Name <> '.') and (Rec.Name <> '..') and (Rec.Name <> 'link.txt') then
        Inc(Found);
    until FindNext(Rec) <> 0;
    FindClose(Rec);
  end;
  AssertEquals(0, Found);
  { nomi di client ostili diventano nomi innocui, o vuoti }
  Req := TPspRequest.Create;
  Resp := TPspResponse.Create;
  try
    Req.AddUpload('f', '../../etc/passwd', '', '', 0);
    Req.AddUpload('f', '...', '', '', 0);
    Req.AddUpload('f', 'shell.psp', '', '', 0);
    Req.AddUpload('f', StringOfChar('x', 300) + '.jpeg', '', '', 0);
    FEngine.RenderSource(
      '<%= Request.SafeFileName(1) %>|<%= Request.SafeFileName(2) %>|<%= Request.SafeFileName(3) %>|<%= Length(Request.SafeFileName(4)) %>|<%= Copy(Request.SafeFileName(4), 96, 5) %>',
      'test.psp', Req, Resp);
    AssertEquals('passwd|||100|.jpeg', Resp.Body);
  finally
    Req.Free;
    Resp.Free;
  end;
end;

const
  DbSetup = '<% DB.Prepare(''prova'', ''create table if not exists persone (id integer primary key, nome text not null, eta integer, peso real)''); DB.Execute; %>';

procedure TEngineTest.DbInsertAndSelect;
begin
  FEngine.Databases.Add('prova', FDir + '/prova.sqlite');
  Render(DbSetup);
  AssertEquals('1|1|1',
    Render('<%! var n: Integer; %><% DB.Prepare(''prova'', ''insert into persone (nome, eta, peso) values (:nome, :eta, :peso)''); ' +
      'DB.Param(''nome'', ''Zoë''); DB.Param(''eta'', 41); DB.Param(''peso'', 61.5); n := DB.Execute; Write(n); ' +
      'DB.Prepare(''prova'', ''insert into persone (nome, eta, peso) values (:nome, :eta, :peso)''); ' +
      'DB.Param(''nome'', ''Ugo''); DB.ParamNull(''eta''); DB.Param(''peso'', 80); %>|<%= DB.Execute %>' +
      '<% DB.Prepare(''prova'', ''update persone set eta = eta + 1 where nome = :n''); DB.Param(''n'', ''Zoë''); %>|<%= DB.Execute %>'));
  { i dati restano fra una richiesta e l'altra }
  AssertEquals('Ugo,[null],80;Zoë,42,61.5;|3|nome',
    Render('<% DB.Prepare(''prova'', ''select nome, eta, peso from persone where peso > :min order by nome''); DB.Param(''min'', 10); ' +
      'while not DB.EOF do begin Write(DB.Field(''nome'') + '',''); ' +
      'if DB.FieldIsNull(''eta'') then Write(''[null]'') else Write(DB.FieldInt(''eta'')); ' +
      'Write('','' + FormatFloat(''0.#'', DB.FieldFloat(''peso'')) + '';''); DB.Next; end; %>|<%= DB.FieldCount %>|<%= DB.FieldName(1) %>'));
  { una select senza righe; e due istruzioni di fila sulla stessa connessione }
  AssertEquals('vuota|2',
    Render('<% DB.Prepare(''prova'', ''select nome from persone where eta > :e''); DB.Param(''e'', 200); if DB.EOF then Write(''vuota''); ' +
      'DB.Prepare(''prova'', ''select count(*) as n from persone''); %>|<%= DB.FieldInt(''n'') %>'));
end;

procedure TEngineTest.DbValuesAreNeverSql;
var
  Req: TPspRequest;
  Resp: TPspResponse;
begin
  FEngine.Databases.Add('prova', FDir + '/prova.sqlite');
  Render(DbSetup);
  { un valore ostile passato come parametro è solo un valore }
  Req := TPspRequest.Create;
  Resp := TPspResponse.Create;
  try
    Req.Form.Add('nome=x''); drop table persone; --');
    FEngine.RenderSource(
      '<% DB.Prepare(''prova'', ''insert into persone (nome) values (:n)''); DB.Param(''n'', Request.Form(''nome'')); DB.Execute; ' +
      'DB.Prepare(''prova'', ''select nome from persone''); %><%= DB.Field(''nome'') %>', 'test.psp', Req, Resp);
    AssertEquals('x''); drop table persone; --', Resp.Body);
  finally
    Req.Free;
    Resp.Free;
  end;
  { testo UTF-8 di ogni lunghezza di sequenza, andata e ritorno, e confronto fatto da SQLite }
  Req := TPspRequest.Create;
  Resp := TPspResponse.Create;
  try
    Req.Form.Add('nome=è € 日本 😀');
    FEngine.RenderSource(
      '<% DB.Prepare(''prova'', ''insert into persone (nome) values (:n)''); DB.Param(''n'', Request.Form(''nome'')); DB.Execute; ' +
      'DB.Prepare(''prova'', ''select nome, length(nome) as l from persone where nome = :n''); DB.Param(''n'', Request.Form(''nome'')); %>' +
      '<%= DB.Field(''nome'') %>|<%= DB.FieldInt(''l'') %>', 'test.psp', Req, Resp);
    AssertEquals('è € 日本 😀|8', Resp.Body);
  finally
    Req.Free;
    Resp.Free;
  end;
  { e incollarlo nel testo dell'istruzione non è possibile: un apice nell'SQL è rifiutato }
  ExpectError('<% DB.Prepare(''prova'', ''select * from persone where nome = '''''' + Request.QueryString(''n'') + ''''''''); %>',
    pekRuntime, 1, 4);
  ExpectError('<% DB.Prepare(''prova'', ''select ''''x''''''); %>', pekRuntime, 1, 4);
  AssertEquals('2', Render('<% DB.Prepare(''prova'', ''select count(*) as n from persone''); %><%= DB.FieldInt(''n'') %>'));
end;

procedure TEngineTest.DbTransactions;
begin
  FEngine.Databases.Add('prova', FDir + '/prova.sqlite');
  Render(DbSetup);
  Render('<% DB.BeginTransaction(''prova''); DB.Prepare(''prova'', ''insert into persone (nome) values (:n)''); DB.Param(''n'', ''a''); DB.Execute; ' +
    'DB.Prepare(''prova'', ''insert into persone (nome) values (:n)''); DB.Param(''n'', ''b''); DB.Execute; DB.Commit(''prova''); %>');
  Render('<% DB.BeginTransaction(''prova''); DB.Prepare(''prova'', ''delete from persone''); DB.Execute; DB.Rollback(''prova''); %>');
  { annullare con una select ancora aperta: annulla lo stesso (una volta confermava) }
  Render('<% DB.BeginTransaction(''prova''); DB.Prepare(''prova'', ''delete from persone''); DB.Execute; ' +
    'DB.Prepare(''prova'', ''select count(*) as n from persone''); DB.EOF; DB.Rollback(''prova''); %>');
  AssertEquals('annullata con una select aperta', '2',
    Render('<% DB.Prepare(''prova'', ''select count(*) as n from persone''); %><%= DB.FieldInt(''n'') %>'));
  { le chiavi esterne sono accese: SQLite di suo le tiene spente }
  AssertEquals('1', Render('<% DB.Prepare(''prova'', ''PRAGMA foreign_keys''); %><%= DB.Field(''foreign_keys'') %>'));
  Render('<% DB.Prepare(''prova'', ''create table figli (id integer primary key, persona_id integer references persone(id))''); DB.Execute; %>');
  ExpectError('<% DB.Prepare(''prova'', ''insert into figli (persona_id) values (:p)''); DB.Param(''p'', 9999); DB.Execute; %>', pekRuntime, -1, -1);
  AssertEquals('0', Render('<% DB.Prepare(''prova'', ''select count(*) as n from figli''); %><%= DB.FieldInt(''n'') %>'));
  { pagina che muore a metà transazione: tutto annullato, e la base non resta bloccata }
  ExpectError('<%! var a: array of Integer; %><% DB.BeginTransaction(''prova''); DB.Prepare(''prova'', ''delete from persone''); DB.Execute; a[5] := 1; %>',
    pekRuntime, -1, -1);
  { pagina che finisce senza Commit: annullato }
  Render('<% DB.BeginTransaction(''prova''); DB.Prepare(''prova'', ''insert into persone (nome) values (:n)''); DB.Param(''n'', ''c''); DB.Execute; %>');
  { istruzione che fallisce fuori transazione: errore, nulla scritto (nome è not null) }
  ExpectError('<% DB.Prepare(''prova'', ''insert into persone (nome) values (:n)''); DB.ParamNull(''n''); DB.Execute; %>', pekRuntime, -1, -1);
  AssertEquals('2', Render('<% DB.Prepare(''prova'', ''select count(*) as n from persone''); %><%= DB.FieldInt(''n'') %>'));
end;

procedure TEngineTest.NewUtilityFunctions;
var
  A, B: string;
  I: Integer;
begin
  A := Render('<%= RandomToken %>');
  B := Render('<%= RandomToken %>');
  AssertEquals(32, Length(A));
  AssertTrue('due valori diversi', A <> B);
  for I := 1 to 32 do
    AssertTrue(A[I] in ['0'..'9', 'a'..'f']);
  AssertEquals('ok', Render('<%! var i, n: Integer; visti: array[0..5] of Boolean; %><% for i := 1 to 400 do begin n := RandomNumber(6); ' +
    'if (n < 0) or (n > 5) then Write(''fuori''); visti[n] := True; end; ' +
    'for i := 0 to 5 do if not visti[i] then Write(''manca''); Write(''ok''); %>'));
  AssertEquals('0', Render('<%= RandomNumber(1) %>'));
  ExpectError('<% Write(RandomNumber(0)); %>', pekRuntime, -1, -1);
  AssertEquals('1.234,50|1234.5|0,00|-12,35|1 000 000|-1|0,1',
    Render('<%= FormatNumber(1234.5, 2, '','', ''.'') %>|<%= FormatNumber(1234.5, 1, ''.'', '''') %>|<%= FormatNumber(-0.001, 2, '','', ''.'') %>|' +
      '<%= FormatNumber(-12.345, 2, '','', ''.'') %>|<%= FormatNumber(1000000, 0, '','', '' '') %>|<%= FormatNumber(-1, 0, '','', ''.'') %>|<%= FormatNumber(0.1, 1, '','', ''.'') %>'));
  ExpectError('<% Write(FormatNumber(1, 11, ''.'', '''')); %>', pekRuntime, -1, -1);
  AssertEquals('28,90|1.234.567,05|0,07|-12,30|1234.00',
    Render('<%= FormatMoney(2890, '','', ''.'') %>|<%= FormatMoney(123456705, '','', ''.'') %>|<%= FormatMoney(7, '','', ''.'') %>|' +
      '<%= FormatMoney(-1230, '','', ''.'') %>|<%= FormatMoney(123400, ''.'', '''') %>'));
  AssertEquals('si|no|no|si|no',
    Render('<%! procedure B(v: Boolean); begin if v then Write(''si'') else Write(''no''); end; %>' +
      '<% B(IsDigits(''00123'')); %>|<% B(IsDigits(''12a'')); %>|<% B(IsDigits('''')); %>|<% B(OnlyChars(''AB-12'', ''AB12-'')); %>|<% B(OnlyChars(''AB 12'', ''AB12-'')); %>'));
  AssertEquals('si|si|no|no|no|no|no|no|no|no',
    Render('<%! procedure B(v: Boolean); begin if v then Write(''si'') else Write(''no''); end; %>' +
      '<% B(IsEmail(''anna@example.com'')); %>|<% B(IsEmail(''a.b+c@sub.example.co.uk'')); %>|<% B(IsEmail(''anna'')); %>|<% B(IsEmail(''anna@example'')); %>|' +
      '<% B(IsEmail(''@example.com'')); %>|<% B(IsEmail(''a b@example.com'')); %>|<% B(IsEmail(''a@b@example.com'')); %>|<% B(IsEmail(''a@example.c'')); %>|' +
      '<% B(IsEmail(''a@-x.com'')); %>|<% B(IsEmail(''a@example.com'' + Chr(10) + ''Bcc: x@y.it'')); %>'));
  AssertEquals('lampada-da-tavolo-in-ottone|caffe-te-100|strasse-ouvre-lodz|a-b||x',
    Render('<%= UrlSlug(''Lampada da tavolo in ottone'') %>|<%= UrlSlug(''  Caffè & Tè — 100% '') %>|<%= UrlSlug(''Straße ŒUVRE Łódź'') %>|' +
      '<%= UrlSlug(''a/../b'') %>|<%= UrlSlug(''日本 !?'') %>|<%= UrlSlug(''--x--'') %>'));
  AssertEquals(80, Length(Render('<%= UrlSlug(StringOfChar(''a'', 300)) %>')));
  { la stessa funzione, per i programmi compilati }
  AssertEquals('caffe-te-100', PspUrlSlug('  Caffè & Tè — 100% '));
  AssertEquals('', PspUrlSlug('日本 !?'));
  AssertEquals('si|no|no|no',
    Render('<%! procedure B(v: Boolean); begin if v then Write(''si'') else Write(''no''); end; %>' +
      '<% B(IsDate(''yyyy-mm-dd'', ''2026-02-28'')); %>|<% B(IsDate(''yyyy-mm-dd'', ''2026-02-30'')); %>|<% B(IsDate(''yyyy-mm-dd'', ''ieri'')); %>|<% B(IsDate(''yyyy-mm-dd'', '''')); %>'));
end;

procedure TEngineTest.DbSeveralStatements;
const
  Fill = '<%! var i: Integer; %><% for i := 1 to 3 do begin DB.Prepare(''prova'', ''insert into persone (nome) values (:n)''); DB.Param(''n'', ''p'' + IntToStr(i)); DB.Execute; end; %>';
begin
  FEngine.Databases.Add('prova', FDir + '/prova.sqlite');
  Render(DbSetup);
  Render(Fill);
  { una select dentro il ciclo di un'altra, e una terza dentro la seconda }
  AssertEquals('p1:3:p3;p2:3:p3;p3:3:p3;',
    Render('<%! var q, r: TPspQuery; %><% DB.Prepare(''prova'', ''select id, nome from persone order by id''); ' +
      'while not DB.EOF do begin ' +
      'q := DB.Query(''prova'', ''select count(*) as c from persone where id <> :i or id = :j''); q.Param(''i'', DB.FieldInt(''id'')); q.Param(''j'', DB.FieldInt(''id'')); ' +
      'r := DB.Query(''prova'', ''select nome from persone order by id desc''); ' +
      'Write(DB.Field(''nome'') + '':'' + q.Field(''c'') + '':'' + r.Field(''nome'') + '';''); r.Close; q.Close; DB.Next; end; %>'));
  { scrivere dentro il ciclo di una select: la select continua, e la scrittura resta }
  AssertEquals('p1,p2,p3,',
    Render('<%! var q: TPspQuery; %><% DB.Prepare(''prova'', ''select id, nome from persone order by id''); ' +
      'while not DB.EOF do begin Write(DB.Field(''nome'') + '',''); ' +
      'q := DB.Query(''prova'', ''update persone set nome = :n where id = :i''); q.Param(''n'', ''x'' + DB.Field(''id'')); q.Param(''i'', DB.FieldInt(''id'')); q.Execute; DB.Next; end; %>'));
  AssertEquals('x1,x2,x3,', Render('<% DB.Prepare(''prova'', ''select nome from persone order by id''); while not DB.EOF do begin Write(DB.Field(''nome'') + '',''); DB.Next; end; %>'));
  { i nomi e il numero delle colonne, i nulli, i numeri }
  AssertEquals('3 a b 7 1.5 si',
    Render('<%! var q: TPspQuery; %><% q := DB.Query(''prova'', ''select 7 as a, 1.5 as b, null as c''); Write(q.FieldCount); Write('' '' + q.FieldName(1) + '' '' + q.FieldName(2)); ' +
      'Write('' ''); Write(q.FieldInt(''a'')); Write('' ''); Write(FormatNumber(q.FieldFloat(''b''), 1, ''.'', '''')); if q.FieldIsNull(''c'') then Write('' si''); %>'));
  { un ciclo che apre e chiude non accumula; senza Close il tetto ferma la pagina }
  AssertEquals('ok', Render('<%! var i: Integer; q: TPspQuery; %><% for i := 1 to 200 do begin q := DB.Query(''prova'', ''select 1 as u''); if q.Field(''u'') <> ''1'' then Write(''?''); q.Close; end; Write(''ok''); %>'));
  ExpectError('<%! var i: Integer; q: TPspQuery; %><% for i := 1 to 40 do begin q := DB.Query(''prova'', ''select 1 as u''); q.EOF; end; %>', pekRuntime, -1, -1);
  { stesse regole di DB.Prepare: niente apici, base definita }
  ExpectError('<% DB.Query(''prova'', ''select * from persone where nome = ''''a''''''); %>', pekRuntime, -1, -1);
  ExpectError('<% DB.Query(''altra'', ''select 1''); %>', pekRuntime, -1, -1);
  { dentro una transazione: annullando spariscono anche le scritture delle istruzioni in più }
  Render('<%! var q: TPspQuery; %><% DB.BeginTransaction(''prova''); q := DB.Query(''prova'', ''delete from persone''); q.Execute; DB.Rollback(''prova''); %>');
  AssertEquals('3', Render('<% DB.Prepare(''prova'', ''select count(*) as n from persone''); %><%= DB.FieldInt(''n'') %>'));
  { un'istruzione fallita dentro un ciclo: errore della pagina, la base non resta bloccata }
  ExpectError('<%! var q: TPspQuery; %><% DB.Prepare(''prova'', ''select id from persone''); DB.EOF; q := DB.Query(''prova'', ''insert into persone (nome) values (:n)''); q.ParamNull(''n''); q.Execute; %>', pekRuntime, -1, -1);
  AssertEquals('3', Render('<% DB.Prepare(''prova'', ''select count(*) as n from persone''); %><%= DB.FieldInt(''n'') %>'));
end;

procedure TEngineTest.DbLastId;
begin
  FEngine.Databases.Add('prova', FDir + '/prova.sqlite');
  Render(DbSetup);
  AssertEquals('1|2|2',
    Render('<% DB.Prepare(''prova'', ''insert into persone (nome) values (:n)''); DB.Param(''n'', ''a''); DB.Execute; %><%= DB.LastId(''prova'') %>|' +
      '<% DB.BeginTransaction(''prova''); DB.Prepare(''prova'', ''insert into persone (nome) values (:n)''); DB.Param(''n'', ''b''); DB.Execute; %><%= DB.LastId(''prova'') %>' +
      '<% DB.Commit(''prova''); %>|<%= DB.LastId(''prova'') %>'));
  { in mezzo alle righe di una select non la disturba }
  { vale per gli insert della stessa pagina: un'altra pagina può avere un'altra connessione }
  AssertEquals('a3b3c3', Render('<% DB.Prepare(''prova'', ''insert into persone (nome) values (:n)''); DB.Param(''n'', ''c''); DB.Execute; DB.Prepare(''prova'', ''select nome from persone order by id''); while not DB.EOF do begin Write(DB.Field(''nome'')); Write(DB.LastId(''prova'')); DB.Next; end; %>') );
  ExpectError('<% Write(DB.LastId(''altra'')); %>', pekRuntime, -1, -1);
end;

procedure TEngineTest.BeforePageIsPrepended;
var
  Req: TPspRequest;
  Resp: TPspResponse;
begin
  FEngine.IncludeRoot := FDir + '/sito';
  WritePage('sito/b.psp', 'B');
  AssertEquals('B', FEngine.Render(FDir + '/sito/b.psp'));
  { compare before.psp: vale anche per le pagine già compilate }
  WritePage('sito/before.psp', '<%! function Doppio(n: Integer): Integer; begin Result := n * 2; end; %>' +
    '[<% if Request.QueryString(''stop'') = ''1'' then begin Write(''fermo''); Response.Finish; end; %>]');
  AssertEquals('[]B', FEngine.Render(FDir + '/sito/b.psp'));
  WritePage('sito/a.psp', 'A<%= Doppio(21) %>');
  AssertEquals('[]A42', FEngine.Render(FDir + '/sito/a.psp'));
  { il codice comune può chiudere la risposta: la pagina non gira }
  Req := TPspRequest.Create;
  Resp := TPspResponse.Create;
  try
    Req.Query.Add('stop=1');
    FEngine.Render(FDir + '/sito/a.psp', Req, Resp);
    AssertEquals('[fermo', Resp.Body);
  finally
    Req.Free;
    Resp.Free;
  end;
  { gli errori della pagina restano alla loro riga e colonna, nel loro file }
  WritePage('sito/c.psp', 'riga'#10'<% manca := 1; %>');
  try
    FEngine.Render(FDir + '/sito/c.psp');
    Fail('attesa un''eccezione');
  except
    on E: EPspError do
    begin
      AssertEquals(FDir + '/sito/c.psp', E.FileName);
      AssertEquals(2, E.Line);
      AssertEquals(4, E.Col);
    end;
  end;
  { il codice d'avvio non lo riceve, e before.psp non include se stessa }
  WritePage('sito/global.psp', 'G');
  AssertEquals('G', FEngine.Render(FDir + '/sito/global.psp'));
  AssertEquals('[]', FEngine.Render(FDir + '/sito/before.psp'));
  { una modifica a before.psp ricompila le pagine; un suo errore è un errore di ogni pagina }
  WritePage('sito/before.psp', '<% Write(''nuovo:''); %>');
  AssertEquals('nuovo:B', FEngine.Render(FDir + '/sito/b.psp'));
  WritePage('sito/before.psp', '<% questo non compila %>');
  try
    FEngine.Render(FDir + '/sito/b.psp');
    Fail('attesa un''eccezione');
  except
    on E: EPspError do
      AssertEquals(FDir + '/sito/before.psp', E.FileName);
  end;
  { tolta, le pagine tornano come prima }
  DeleteFile(FDir + '/sito/before.psp');
  AssertEquals('B', FEngine.Render(FDir + '/sito/b.psp'));
end;

procedure TEngineTest.RoutesWithParameters;

  function Refused(const Pattern, Target: string): Boolean;
  begin
    Result := False;
    try
      FEngine.AddRoute(Pattern, Target);
    except
      on E: Exception do
        Result := True;
    end;
  end;

var
  Params: TStringList;
  Target: string;
begin
  FEngine.IncludeRoot := FDir + '/sito';
  WritePage('sito/prodotto.psp', 'p');
  WritePage('sito/sotto/scheda.psp', 's');
  WritePage('sito/global.psp', '<% Server.Route(''/prodotto/{id}'', ''/prodotto.psp''); Server.Route(''/c/{cat}/p/{n}'', ''/sotto/scheda.psp''); ' +
    'Server.Route(''/prodotto/nuovo'', ''/sotto/scheda.psp''); %>');
  FEngine.RenderStartup(FDir + '/sito/global.psp');
  AssertEquals(3, FEngine.RouteCount);
  Params := TStringList.Create;
  try
    AssertTrue(FEngine.MatchRoute('/prodotto/3', Target, Params));
    AssertEquals('/prodotto.psp', Target);
    AssertEquals('id=3', Trim(Params.Text));
    AssertTrue(FEngine.MatchRoute('/c/cucina/p/2', Target, Params));
    AssertEquals('/sotto/scheda.psp', Target);
    AssertEquals('cucina', Params.Values['cat']);
    AssertEquals('2', Params.Values['n']);
    { il primo definito vince }
    AssertTrue(FEngine.MatchRoute('/prodotto/nuovo', Target, Params));
    AssertEquals('/prodotto.psp', Target);
    AssertFalse(FEngine.MatchRoute('/prodotto', Target, Params));
    AssertFalse(FEngine.MatchRoute('/prodotto/', Target, Params));
    AssertFalse(FEngine.MatchRoute('/prodotto/3/4', Target, Params));
    AssertFalse(FEngine.MatchRoute('/Prodotto/3', Target, Params));
    AssertFalse(FEngine.MatchRoute('/', Target, Params));
    AssertFalse(FEngine.MatchRoute('', Target, Params));
    AssertFalse(FEngine.MatchRoute('/c//p/2', Target, Params));
    { i valori arrivano decodificati; una codifica sbagliata o un carattere di controllo non passano }
    AssertTrue(FEngine.MatchRoute('/prodotto/caff%C3%A8%20a+b%2Fc', Target, Params));
    AssertEquals('caffè a+b/c', Params.Values['id']);
    AssertFalse(FEngine.MatchRoute('/prodotto/a%0Ab', Target, Params));
    AssertFalse(FEngine.MatchRoute('/prodotto/a%00', Target, Params));
    AssertFalse(FEngine.MatchRoute('/prodotto/a%2', Target, Params));
    AssertFalse(FEngine.MatchRoute('/prodotto/a%zz', Target, Params));
  finally
    Params.Free;
  end;
  { fuori dal codice d'avvio gli indirizzi non si toccano }
  ExpectError('<% Server.Route(''/x/{y}'', ''/prodotto.psp''); %>', pekRuntime, -1, -1);
  AssertEquals(3, FEngine.RouteCount);
  { modelli e pagine non validi }
  AssertTrue(Refused('prodotto/{id}', '/prodotto.psp'));
  AssertTrue(Refused('/', '/prodotto.psp'));
  AssertTrue(Refused('/a//b', '/prodotto.psp'));
  AssertTrue(Refused('/a/{x}/{x}', '/prodotto.psp'));
  AssertTrue(Refused('/a/{x y}', '/prodotto.psp'));
  AssertTrue(Refused('/a/{}', '/prodotto.psp'));
  AssertTrue(Refused('/.nascosto/{x}', '/prodotto.psp'));
  AssertTrue(Refused('/a b/{x}', '/prodotto.psp'));
  AssertTrue(Refused('/prodotto/{id}', '/prodotto.psp'));
  AssertTrue(Refused('/z/{id}', '/manca.psp'));
  AssertTrue(Refused('/z/{id}', '/global.psp'));
  AssertTrue(Refused('/z/{id}', '/../prodotto.psp'));
  AssertTrue(Refused('/z/{id}', 'prodotto.psp'));
  AssertEquals(3, FEngine.RouteCount);
  { un codice d'avvio rieseguito riparte da zero }
  WritePage('sito/global.psp', '<% Server.Route(''/solo/{x}'', ''/prodotto.psp''); %>');
  FEngine.RenderStartup(FDir + '/sito/global.psp');
  AssertEquals(1, FEngine.RouteCount);
end;

type
  { Un relay SMTP finto: accetta una connessione, risponde come un server vero e tiene da parte
    ciò che riceve. RefuseRcpt: rifiuta il destinatario. }
  TFakeSmtp = class(TThread)
  public
    Listener: TInetServer;
    Port: Word;
    Received: string;
    RefuseRcpt: Boolean;
    constructor Create(ARefuse: Boolean);
    destructor Destroy; override;
    procedure Execute; override;
    procedure Connected(Sender: TObject; Data: TSocketStream);
  end;

constructor TFakeSmtp.Create(ARefuse: Boolean);
var
  Addr: TInetSockAddr;
  Len: TSockLen;
begin
  RefuseRcpt := ARefuse;
  Listener := TInetServer.Create('127.0.0.1', 0);
  Listener.ReuseAddress := True;
  Listener.MaxConnections := 1;
  Listener.OnConnect := @Connected;
  Listener.Bind;
  Listener.Listen;
  Len := SizeOf(Addr);
  fpGetSockName(Listener.Socket, @Addr, @Len);
  Port := NToHs(Addr.sin_port);
  inherited Create(False);
end;

destructor TFakeSmtp.Destroy;
begin
  inherited;
  Listener.Free;
end;

procedure TFakeSmtp.Execute;
begin
  try
    Listener.StartAccepting;
  except
  end;
end;

procedure TFakeSmtp.Connected(Sender: TObject; Data: TSocketStream);
var
  Buf: array[0..4095] of Char;
  Line, Pending: string;
  N, P: Integer;
  InData: Boolean;

  procedure Say(const S: string);
  var
    T: string;
  begin
    T := S + #13#10;
    Data.Write(T[1], Length(T));
  end;

begin
  try
    Pending := '';
    InData := False;
    Say('220 finto ESMTP');
    while True do
    begin
      P := Pos(#10, Pending);
      if P = 0 then
      begin
        N := Data.Read(Buf, SizeOf(Buf));
        if N <= 0 then
          Break;
        Pending := Pending + Copy(Buf, 1, N);
        Continue;
      end;
      Line := Copy(Pending, 1, P - 1);
      Delete(Pending, 1, P);
      if (Line <> '') and (Line[Length(Line)] = #13) then
        SetLength(Line, Length(Line) - 1);
      Received := Received + Line + #10;
      if InData then
      begin
        if Line = '.' then
        begin
          InData := False;
          Say('250 2.0.0 accettato');
        end;
      end
      else if Copy(Line, 1, 4) = 'EHLO' then
      begin
        Say('250-finto');
        Say('250-SIZE 1000000');
        Say('250 8BITMIME');
      end
      else if Copy(Line, 1, 4) = 'RCPT' then
      begin
        if RefuseRcpt then
          Say('550 5.1.1 sconosciuto')
        else
          Say('250 ok');
      end
      else if Line = 'DATA' then
      begin
        InData := True;
        Say('354 vai');
      end
      else if Line = 'QUIT' then
      begin
        Say('221 ciao');
        Break;
      end
      else
        Say('250 ok');
    end;
  finally
    Data.Free;
  end;
end;

procedure TEngineTest.MailToDirectoryAndSmtp;
const
  Page = '<% if Server.SendMail(''anna@example.com'', ''Ordine n. 7 — caffè'', ''Grazie.'' + Chr(10) + ''.punto'' + Chr(10) + ''Città: Forlì'') then Write(''si'') else Write(''no''); %>';
var
  Dir, Msg, Body64: string;
  Found: TSearchRec;
  L: TStringList;
  Smtp: TFakeSmtp;
  I: Integer;
begin
  AssertEquals('no', Render('<% if Server.MailEnabled then Write(''si'') else Write(''no''); %>'));
  { senza configurazione è un errore della pagina, non un silenzio }
  ExpectError(Page, pekRuntime, -1, -1);
  { in una cartella: un file .eml per messaggio }
  Dir := FDir + '/posta';
  ForceDirectories(Dir);
  FEngine.Mailer.SetTarget('dir:' + Dir);
  ExpectError(Page, pekRuntime, -1, -1);
  FEngine.Mailer.From := 'negozio@example.org';
  AssertEquals('si', Render('<% if Server.MailEnabled then Write(''si'') else Write(''no''); %>'));
  AssertEquals('si', Render(Page));
  AssertEquals(0, FindFirst(Dir + '/*.eml', faAnyFile, Found));
  L := TStringList.Create;
  try
    L.LoadFromFile(Dir + '/' + Found.Name);
    FindClose(Found);
    Msg := L.Text;
    AssertTrue(Pos('From: <negozio@example.org>', Msg) > 0);
    AssertTrue(Pos('To: <anna@example.com>', Msg) > 0);
    AssertTrue('oggetto codificato', Pos('Subject: =?UTF-8?B?', Msg) > 0);
    AssertTrue(Pos('caff', Msg) = 0);
    AssertTrue(Pos('Content-Transfer-Encoding: base64', Msg) > 0);
    AssertTrue(Pos('Message-ID: <', Msg) > 0);
    { il corpo, dopo la riga vuota, è il testo in base64 }
    Body64 := '';
    I := L.IndexOf('');
    AssertTrue(I > 0);
    for I := I + 1 to L.Count - 1 do
      Body64 := Body64 + L[I];
    AssertEquals('Grazie.'#10'.punto'#10'Città: Forlì', DecodeStringBase64(Body64));
  finally
    L.Free;
  end;
  { usi sbagliati: destinatario non valido o con intestazioni in coda, oggetto con a capo, troppi messaggi }
  ExpectError('<% Server.SendMail(''anna'', ''x'', ''y''); %>', pekRuntime, -1, -1);
  ExpectError('<% Server.SendMail(''anna@example.com'' + Chr(13) + Chr(10) + ''Bcc: altri@example.com'', ''x'', ''y''); %>', pekRuntime, -1, -1);
  ExpectError('<% Server.SendMail(''a@example.com, b@example.com'', ''x'', ''y''); %>', pekRuntime, -1, -1);
  ExpectError('<% Server.SendMail(''anna@example.com'', ''x'' + Chr(10) + ''Bcc: altri@example.com'', ''y''); %>', pekRuntime, -1, -1);
  ExpectError('<% Server.SendMail(''anna@example.com'', '''', ''y''); %>', pekRuntime, -1, -1);
  ExpectError('<%! var i: Integer; %><% for i := 1 to 6 do Server.SendMail(''anna@example.com'', ''x'', ''y''); %>', pekRuntime, -1, -1);
  { destinazioni non valide }
  try
    FEngine.Mailer.SetTarget('smtp://utente:parola@host');
    Fail('attesa un''eccezione');
  except
    on E: EAssertionFailedError do
      raise;
    on E: Exception do
      ;
  end;
  try
    FEngine.Mailer.SetTarget('dir:' + FDir + '/non-esiste');
    Fail('attesa un''eccezione');
  except
    on E: EAssertionFailedError do
      raise;
    on E: Exception do
      ;
  end;
  { verso un relay SMTP }
  Smtp := TFakeSmtp.Create(False);
  try
    FEngine.Mailer.SetTarget('smtp://127.0.0.1:' + IntToStr(Smtp.Port));
    AssertEquals('si', Render(Page));
    Smtp.WaitFor;
    AssertTrue(Smtp.Received, Pos('EHLO localhost'#10'MAIL FROM:<negozio@example.org>'#10'RCPT TO:<anna@example.com>'#10'DATA'#10'Date: ', Smtp.Received) = 1);
    AssertTrue(Pos(#10'.'#10'QUIT'#10, Smtp.Received) > 0);
    AssertTrue(Pos('To: <anna@example.com>', Smtp.Received) > 0);
  finally
    Smtp.Free;
  end;
  { il relay rifiuta, o non c'è: falso, la pagina continua }
  Smtp := TFakeSmtp.Create(True);
  try
    FEngine.Mailer.SetTarget('smtp://127.0.0.1:' + IntToStr(Smtp.Port));
    AssertEquals('no', Render(Page));
    I := Smtp.Port;
    Smtp.WaitFor;
  finally
    Smtp.Free;
  end;
  FEngine.Mailer.SetTarget('smtp://127.0.0.1:' + IntToStr(I));
  AssertEquals('no', Render(Page));
end;

procedure TEngineTest.DbSlowSqliteQueryIsInterrupted;
const
  Slow = 'with recursive c(x) as (select 1 union all select x + 1 from c where x < 2000000000) select count(*) as n from c';
var
  Started: QWord;
begin
  FEngine.Databases.Add('prova', FDir + '/prova.sqlite');
  Render(DbSetup);
  FEngine.TimeLimitMs := 600;
  Started := GetTickCount64;
  ExpectError('<% DB.Prepare(''prova'', ''' + Slow + '''); Write(DB.Field(''n'')); %>', pekRuntime, -1, -1);
  AssertTrue('interrotta al limite di tempo della pagina', GetTickCount64 - Started < 3000);
  { anche una scrittura lenta, e dentro una transazione: nulla resta scritto né bloccato }
  Started := GetTickCount64;
  ExpectError('<% DB.BeginTransaction(''prova''); DB.Prepare(''prova'', ''insert into persone (nome) values (:n)''); DB.Param(''n'', ''a''); DB.Execute; ' +
    'DB.Prepare(''prova'', ''insert into persone (nome, eta) with recursive c(x) as (select 1 union all select x + 1 from c where x < 2000000000) select :n, x from c''); ' +
    'DB.Param(''n'', ''b''); DB.Execute; DB.Commit(''prova''); %>', pekRuntime, -1, -1);
  AssertTrue(GetTickCount64 - Started < 3000);
  { la pagina dopo ha di nuovo tutto il suo tempo, e la base è com'era }
  FEngine.TimeLimitMs := 5000;
  AssertEquals('0', Render('<% DB.Prepare(''prova'', ''select count(*) as n from persone''); %><%= DB.FieldInt(''n'') %>'));
  AssertEquals('100000', Render('<% DB.Prepare(''prova'', ''with recursive c(x) as (select 1 union all select x + 1 from c where x < 100000) select count(*) as n from c''); %><%= DB.Field(''n'') %>'));
end;

procedure TEngineTest.DbMisuseIsAnError;
begin
  FEngine.Databases.Add('prova', FDir + '/prova.sqlite');
  Render(DbSetup);
  ExpectError('<% DB.Prepare(''altra'', ''select 1''); %>', pekRuntime, 1, 4);
  ExpectError('<% DB.Prepare(''../prova'', ''select 1''); %>', pekRuntime, 1, 4);
  ExpectError('<% DB.Prepare(''' + FDir + '/prova.sqlite'', ''select 1''); %>', pekRuntime, 1, 4);
  ExpectError('<% DB.Execute; %>', pekRuntime, 1, 4);
  ExpectError('<% if DB.EOF then ; %>', pekRuntime, -1, -1);
  ExpectError('<% DB.Prepare(''prova'', ''select 1 as x''); DB.Param(''manca'', 1); %>', pekRuntime, -1, -1);
  ExpectError('<% DB.Prepare(''prova'', ''select 1 as x''); Write(DB.Field(''y'')); %>', pekRuntime, -1, -1);
  ExpectError('<% DB.Prepare(''prova'', ''selezziona tutto''); DB.Execute; %>', pekRuntime, -1, -1);
  ExpectError('<% DB.Prepare(''prova'', ''''); %>', pekRuntime, 1, 4);
  ExpectError('<% DB.Commit(''prova''); %>', pekRuntime, 1, 4);
  ExpectError('<% DB.BeginTransaction(''prova''); DB.BeginTransaction(''prova''); %>', pekRuntime, -1, -1);
  { dopo tutti questi errori la base funziona ancora }
  AssertEquals('0', Render('<% DB.Prepare(''prova'', ''select count(*) as n from persone''); %><%= DB.FieldInt(''n'') %>'));
end;

type
  TDbThread = class(TThread)
  public
    Engine: TPspEngine;
    Failures: Integer;
    LastError: string;
    procedure Execute; override;
  end;

procedure TDbThread.Execute;
var
  I: Integer;
begin
  for I := 1 to 50 do
    try
      Engine.RenderSource(
        '<% DB.Prepare(''prova'', ''insert into persone (nome) values (:n)''); DB.Param(''n'', ''t''); DB.Execute; ' +
        'DB.Prepare(''prova'', ''select count(*) as n from persone''); Write(DB.FieldInt(''n'')); %>', 'd.psp');
    except
      on E: Exception do
      begin
        Inc(Failures);
        LastError := E.Message;
      end;
    end;
end;

procedure TEngineTest.DbUnderThreads;
var
  Threads: array[0..7] of TDbThread;
  I: Integer;
begin
  FEngine.Databases.Add('prova', FDir + '/prova.sqlite');
  Render(DbSetup);
  for I := 0 to High(Threads) do
  begin
    Threads[I] := TDbThread.Create(True);
    Threads[I].Engine := FEngine;
  end;
  for I := 0 to High(Threads) do
    Threads[I].Start;
  for I := 0 to High(Threads) do
  begin
    Threads[I].WaitFor;
    AssertEquals(Threads[I].LastError, 0, Threads[I].Failures);
    Threads[I].Free;
  end;
  AssertEquals('400', Render('<% DB.Prepare(''prova'', ''select count(*) as n from persone''); %><%= DB.FieldInt(''n'') %>'));
end;

procedure TEngineTest.SessionAndApplicationKeepTypes;
var
  Req: TPspRequest;
  Resp: TPspResponse;
  Id, FileName: string;
  Other: TPspEngine;
begin
  Req := TPspRequest.Create;
  Resp := TPspResponse.Create;
  try
    FEngine.RenderSource(
      '<% Session[''n''] := 41; Session[''n''] := Session[''n''] + 1; Session[''x''] := 2.5; Session[''ok''] := True; ' +
      'Session[''s''] := ''7''; Session[''strano''] := #1''i5''; %>', 'test.psp', Req, Resp);
    Id := Resp.NewSessionId;
  finally
    Req.Free;
    Resp.Free;
  end;
  FileName := FDir + '/tipi.dat';
  FEngine.SaveSessions(FileName);
  { i tipi sopravvivono anche al salvataggio su file e al riavvio }
  Other := TPspEngine.Create;
  try
    Other.LoadSessions(FileName);
    Req := TPspRequest.Create;
    Resp := TPspResponse.Create;
    try
      Req.Cookies.Add(PspSessionCookie + '=' + Id);
      Other.RenderSource(
        '<%= Session[''n''] + 1 %>|<%= FormatFloat(''0.00'', Session[''x''] * 2) %>|<% if Session[''ok''] then Write(''vero''); %>|' +
        '<%= Session[''s''] + ''1'' %>|<%= Length(Session[''strano'']) %>|' +
        '[<%= Session[''manca''] %>]|<% if Session[''manca''] = '''' then Write(''vuoto''); %>|<%= Server.HTMLEncode(Session[''manca'']) %>|' +
        '<%= StrToIntDef(Session[''manca''], 0) + 1 %>|<%= Server.HTMLEncode(Session[''n'']) %>',
        'test.psp', Req, Resp);
      AssertEquals('43|5.00|vero|71|3|[]|vuoto||1|42', Resp.Body);
    finally
      Req.Free;
      Resp.Free;
    end;
  finally
    Other.Free;
  end;
  AssertEquals('3|6.5',
    Render('<% Application[''visite''] := 2; Application[''visite''] := Application[''visite''] + 1; Application[''media''] := 6.5; %>' +
      '<%= Application[''visite''] %>|<%= FormatFloat(''0.0'', Application[''media'']) %>'));
end;

procedure TPathsTest.GlobalPageIsNeverServed;
var
  Full, Mime: string;
begin
  Put(FRoot + '/global.psp', 'x');
  Put(FRoot + '/sub/global.psp', 'x');
  AssertTrue(PspResolve(FRoot, '/global.psp', Full, Mime) = pkNone);
  AssertTrue(PspResolve(FRoot, '//global.psp', Full, Mime) = pkNone);
  {$ifdef unix}
  fpSymlink(PChar(FRoot + '/global.psp'), PChar(FRoot + '/altro.psp'));
  AssertTrue('nemmeno tramite collegamento', PspResolve(FRoot, '/altro.psp', Full, Mime) = pkNone);
  {$endif}
  { solo quella della radice è speciale }
  AssertTrue(PspResolve(FRoot, '/sub/global.psp', Full, Mime) = pkPage);
end;

procedure TEngineTest.SendFileOnlyFromUploads;

  procedure Send(const Name: string; out Resp: TPspResponse);
  var
    Req: TPspRequest;
  begin
    Req := TPspRequest.Create;
    Resp := TPspResponse.Create;
    try
      Req.Query.Add('f=' + Name);
      FEngine.RenderSource('prima<% Response.SendFile(Request.QueryString(''f'')); %>dopo', 'test.psp', Req, Resp);
    finally
      Req.Free;
    end;
  end;

  procedure Refused(const Name: string);
  var
    Resp: TPspResponse;
    Raised: Boolean;
  begin
    Raised := False;
    Resp := nil;
    try
      try
        Send(Name, Resp);
      except
        on E: EPspError do
          Raised := E.Kind = pekRuntime;
      end;
    finally
      Resp.Free;
    end;
    AssertTrue('da rifiutare: ' + Name, Raised);
  end;

var
  Resp: TPspResponse;
begin
  WritePage('caricati/foto.JPG', 'jpeg');
  WritePage('caricati/pagina.html', '<script>');
  WritePage('caricati/disegno.svg', '<svg>');
  WritePage('segreto.txt', 'no');
  Refused('foto.JPG');
  FEngine.UploadDir := FDir + '/caricati';
  Send('foto.JPG', Resp);
  try
    AssertEquals(FDir + '/caricati/foto.JPG', Resp.SendFilePath);
    AssertEquals('image/jpeg', Resp.ContentType);
    AssertTrue(Resp.SendFileInline);
    AssertEquals('ciò che la pagina aveva scritto non parte', '', Resp.Body);
  finally
    Resp.Free;
  end;
  { ciò che un browser eseguirebbe viene solo proposto come scaricamento }
  Send('pagina.html', Resp);
  try
    AssertEquals('application/octet-stream', Resp.ContentType);
    AssertFalse(Resp.SendFileInline);
  finally
    Resp.Free;
  end;
  Send('disegno.svg', Resp);
  try
    AssertFalse(Resp.SendFileInline);
  finally
    Resp.Free;
  end;
  Refused('manca.jpg');
  Refused('../segreto.txt');
  Refused('/etc/passwd');
  Refused('');
  {$ifdef unix}
  fpSymlink(PChar(FDir + '/segreto.txt'), PChar(FDir + '/caricati/link.txt'));
  Refused('link.txt');
  {$endif}
  AssertEquals('True|False|False|False',
    Render('<%= Server.UploadExists(''foto.JPG'') %>|<%= Server.UploadExists(''manca.jpg'') %>|<%= Server.UploadExists(''../segreto.txt'') %>|<%= Server.UploadExists(''link.txt'') %>'));
end;

type
  TFlushSink = class
    Pieces: TStringList;
    StatusAtFirst: Integer;
    constructor Create;
    destructor Destroy; override;
    procedure Receive(Response: TPspResponse; const Chunk: string);
  end;

constructor TFlushSink.Create;
begin
  Pieces := TStringList.Create;
end;

destructor TFlushSink.Destroy;
begin
  Pieces.Free;
  inherited;
end;

procedure TFlushSink.Receive(Response: TPspResponse; const Chunk: string);
begin
  if Pieces.Count = 0 then
    StatusAtFirst := Response.StatusCode;
  Pieces.Add(Chunk);
end;

procedure TEngineTest.FlushSendsPiecesAndFreezesHeaders;

  function Run(const Source: string; Sink: TFlushSink; out Body: string): Boolean;
  var
    Req: TPspRequest;
    Resp: TPspResponse;
  begin
    Result := True;
    Body := '';
    Req := TPspRequest.Create;
    Resp := TPspResponse.Create;
    try
      if Sink <> nil then
        Resp.OnFlush := @Sink.Receive;
      try
        FEngine.RenderSource(Source, 'test.psp', Req, Resp);
        Body := Resp.Body;
      except
        on E: EPspError do
          Result := False;
      end;
    finally
      Req.Free;
      Resp.Free;
    end;
  end;

var
  Sink: TFlushSink;
  Body: string;
begin
  Sink := TFlushSink.Create;
  try
    AssertTrue(Run('<% Response.Status := ''201 Created''; %>uno<% Response.Flush; %>due<% Response.Flush; Response.Flush; %>tre',
      Sink, Body));
    AssertEquals(3, Sink.Pieces.Count);
    AssertEquals('uno', Sink.Pieces[0]);
    AssertEquals('due', Sink.Pieces[1]);
    AssertEquals('', Sink.Pieces[2]);
    AssertEquals('il resto arriva alla fine', 'tre', Body);
    { il token dei moduli di chi non ha sessione vuole un cookie: dopo Flush è tardi }
    AssertFalse('token dopo Flush', Run('uno<% Response.Flush; Write(Session.CsrfToken); %>', Sink, Body));
    AssertTrue('token prima di Flush', Run('<% Write(Session.CsrfToken); Response.Flush; %>', Sink, Body));
    AssertEquals(201, Sink.StatusAtFirst);
    { dopo il primo invio intestazioni, cookie e sessione nuova non si toccano più }
    AssertFalse(Run('a<% Response.Flush; Response.Status := ''404 Not Found''; %>', Sink, Body));
    AssertFalse(Run('a<% Response.Flush; Response.AddHeader(''X-A'', ''b''); %>', Sink, Body));
    AssertFalse(Run('a<% Response.Flush; Response.Cookies[''a''] := ''b''; %>', Sink, Body));
    AssertFalse(Run('a<% Response.Flush; Response.Redirect(''/''); %>', Sink, Body));
    AssertFalse(Run('a<% Response.Flush; Response.Clear; %>', Sink, Body));
    AssertFalse(Run('a<% Response.Flush; Session[''a''] := 1; %>', Sink, Body));
    { la sessione aperta prima si può usare anche dopo }
    AssertTrue(Run('<% Session[''a''] := 1; Response.Flush; Session[''a''] := 2; %><%= Session[''a''] %>', Sink, Body));
    AssertEquals('2', Body);
    { il tetto dell'output conta anche ciò che è già partito }
    FEngine.MaxOutputBytes := 1000;
    AssertFalse(Run('<%! var i: Integer; %><% for i := 1 to 50 do begin Write(StringOfChar(''x'', 100)); Response.Flush; end; %>',
      Sink, Body));
  finally
    Sink.Free;
  end;
  { senza chi riceve, Flush non fa nulla e la pagina resta intera e modificabile }
  AssertTrue(Run('uno<% Response.Flush; Response.Status := ''404 Not Found''; %>due', nil, Body));
  AssertEquals('unodue', Body);
end;

procedure TEngineTest.DbTargets;
var
  T: TPspDbTarget;

  procedure Bad(const Target: string);
  var
    Raised: Boolean;
  begin
    Raised := False;
    try
      PspParseDbTarget('x', Target);
    except
      Raised := True;
    end;
    AssertTrue('da rifiutare: ' + Target, Raised);
  end;

begin
  T := PspParseDbTarget('x', '/var/lib/psp/dati.sqlite');
  AssertTrue(T.Kind = dkSqlite);
  AssertEquals('/var/lib/psp/dati.sqlite', T.Database);
  T := PspParseDbTarget('x', 'postgres://anna:s%40gr%3Ato@db.example:5433/negozio');
  AssertTrue(T.Kind = dkPostgres);
  AssertEquals('anna', T.User);
  AssertEquals('s@gr:to', T.Password);
  AssertEquals('db.example', T.Host);
  AssertEquals(5433, T.Port);
  AssertEquals('negozio', T.Database);
  T := PspParseDbTarget('x', 'postgresql://anna:a@b@h/d');
  AssertEquals('a@b', T.Password);
  AssertEquals('h', T.Host);
  AssertEquals(0, T.Port);
  T := PspParseDbTarget('x', 'mariadb://u:p@127.0.0.1/d');
  AssertTrue(T.Kind = dkMysql);
  T := PspParseDbTarget('x', 'mysql://u:p@127.0.0.1:3306/d');
  AssertTrue(T.Kind = dkMysql);
  Bad('oracle://u:p@h/d');
  Bad('postgres://h/d');
  Bad('postgres://u:p@h');
  Bad('postgres://u:p@h/');
  Bad('postgres://u:p@h:porta/d');
  Bad('postgres://u:p@h/d?sslmode=disable');
  T := PspParseDbTarget('x', 'postgres://u:p@localhost/d?socket=/var/run/postgresql');
  AssertEquals('/var/run/postgresql', T.Socket);
  AssertEquals('d', T.Database);
  AssertTrue(T.Tls = dtDefault);
  T := PspParseDbTarget('x', 'mysql://u:p@h:3306/d?tls=require');
  AssertTrue(T.Tls = dtRequire);
  T := PspParseDbTarget('x', 'mysql://u:p@h/d?tls=verify&ca=/etc/psp/ca.pem');
  AssertTrue(T.Tls = dtVerify);
  AssertEquals('/etc/psp/ca.pem', T.CaFile);
  Bad('mysql://u:p@h/d?tls=verify');
  Bad('mysql://u:p@h/d?tls=forse');
  Bad('mysql://u:p@h/d?ca=/etc/psp/ca.pem');
  Bad('mysql://u:p@h/d?socket=relativo');
  Bad('mysql://u:p@h/d?socket=/a%0Assl-mode=DISABLED');
  Bad('postgres://u:p@h/?tls=require');
  Bad('mysql://:p@h/d');
  { un indirizzo sbagliato si scopre quando la base viene definita }
  try
    FEngine.Databases.Add('rotta', 'postgres://h/d');
    Fail('indirizzo accettato');
  except
    on E: EAssertionFailedError do
      raise;
    on E: Exception do
      ;
  end;
end;

{ Gli stessi controlli su ogni server indicato dall'ambiente: PSP_TEST_PG, PSP_TEST_MYSQL,
  PSP_TEST_MYSQL8 (un indirizzo come per --db; la base viene sporcata con la tabella psp_prova).
  Senza variabili il test non prova nulla: SQLite è coperto dagli altri. }
procedure TEngineTest.DbServers;
const
  Vars: array[0..2] of string = ('PSP_TEST_PG', 'PSP_TEST_MYSQL', 'PSP_TEST_MYSQL8');
  Hostile = 'Zoë 日本 😀 x'', 1); drop table psp_prova; -- \'' " \';
var
  V, Base: Integer;
  Url, B, Got: string;
  Started: QWord;

  function Run(const Source, Param: string): string;
  var
    Req: TPspRequest;
    Resp: TPspResponse;
  begin
    Req := TPspRequest.Create;
    Resp := TPspResponse.Create;
    try
      Req.Query.Add('t=' + Param);
      FEngine.RenderSource(Source, 'test.psp', Req, Resp);
      Result := Resp.Body;
    finally
      Req.Free;
      Resp.Free;
    end;
  end;

  function Fails(const Source: string): Boolean;
  begin
    Result := False;
    try
      Run(Source, '');
    except
      on E: EPspError do
        Result := True;
    end;
  end;

begin
  for V := 0 to High(Vars) do
  begin
    Url := GetEnvironmentVariable(Vars[V]);
    if Url = '' then
      Continue;
    B := 'b' + IntToStr(V);
    { le connessioni rimaste dai server già provati non contano }
    Base := FEngine.Databases.IdleCount;
    FEngine.Databases.Add(B, Url);
    Run('<% DB.Prepare(''' + B + ''', ''drop table if exists psp_prova''); DB.Execute; ' +
      'DB.Prepare(''' + B + ''', ''create table psp_prova (id integer primary key, nome varchar(200), n integer, x double precision, d timestamp null)''); DB.Execute; %>', '');
    { testo UTF-8 e ostile: entra ed esce identico, e resta un valore }
    AssertEquals(Vars[V], '1',
      Run('<% DB.Prepare(''' + B + ''', ''insert into psp_prova (id, nome, n, x, d) values (:id, :nome, :n, :x, :d)''); ' +
        'DB.Param(''id'', 1); DB.Param(''nome'', Request.QueryString(''t'')); DB.Param(''n'', 41); DB.Param(''x'', 2.5); DB.ParamNull(''d''); %><%= DB.Execute %>', Hostile));
    Got := Run('<% DB.Prepare(''' + B + ''', ''select nome, char_length(nome) as lung, n, x, d from psp_prova where id = :id''); DB.Param(''id'', 1); ' +
      'Write(DB.Field(''nome'') + ''|'' + DB.Field(''lung'') + ''|'' + IntToStr(DB.FieldInt(''n'') + 1) + ''|'' + FormatFloat(''0.00'', DB.FieldFloat(''x'')) + ''|''); ' +
      'Write(DB.FieldIsNull(''d'')); Write(''|'' + DB.FieldName(1)); DB.Next; Write(''|''); Write(DB.EOF); %>', '');
    AssertEquals(Vars[V], Hostile + '|' + IntToStr(Length(UTF8Decode(Hostile)) - 1) + '|42|2.50|True|nome|True', Got);
    { la connessione resta aperta per la pagina successiva, una sola }
    AssertEquals(Vars[V] + ' riuso', Base + 1, FEngine.Databases.IdleCount);
    { transazioni: annullata, confermata, lasciata aperta (= annullata a fine pagina) }
    Run('<% DB.BeginTransaction(''' + B + '''); DB.Prepare(''' + B + ''', ''insert into psp_prova (id, nome) values (:id, :n)''); DB.Param(''id'', 2); DB.Param(''n'', ''a''); DB.Execute; DB.Rollback(''' + B + '''); ' +
      'DB.BeginTransaction(''' + B + '''); DB.Prepare(''' + B + ''', ''insert into psp_prova (id, nome) values (:id, :n)''); DB.Param(''id'', 3); DB.Param(''n'', ''b''); DB.Execute; DB.Commit(''' + B + '''); ' +
      'DB.BeginTransaction(''' + B + '''); DB.Prepare(''' + B + ''', ''insert into psp_prova (id, nome) values (:id, :n)''); DB.Param(''id'', 4); DB.Param(''n'', ''c''); DB.Execute; %>', '');
    { annullare con una select ancora aperta annulla lo stesso }
    Run('<% DB.BeginTransaction(''' + B + '''); DB.Prepare(''' + B + ''', ''insert into psp_prova (id, nome) values (:id, :n)''); DB.Param(''id'', 5); DB.Param(''n'', ''e''); DB.Execute; ' +
      'DB.Prepare(''' + B + ''', ''select count(*) as quanti from psp_prova''); DB.EOF; DB.Rollback(''' + B + '''); %>', '');
    AssertEquals(Vars[V] + ' transazioni', '1,3,',
      Run('<% DB.Prepare(''' + B + ''', ''select id from psp_prova order by id''); while not DB.EOF do begin Write(DB.Field(''id'') + '',''); DB.Next; end; %>', ''));
    AssertEquals(Vars[V] + ' riuso dopo le transazioni', Base + 1, FEngine.Databases.IdleCount);
    { un'istruzione fallita: errore della pagina, la connessione non si riusa, la successiva va }
    AssertTrue(Vars[V] + ' tabella inesistente', Fails('<% DB.Prepare(''' + B + ''', ''select * from psp_non_esiste''); Write(DB.EOF); %>'));
    AssertEquals(Vars[V] + ' scartata dopo un errore', Base, FEngine.Databases.IdleCount);
    AssertEquals(Vars[V], '2', Run('<% DB.Prepare(''' + B + ''', ''select count(*) as c from psp_prova''); %><%= DB.Field(''c'') %>', ''));
    { più istruzioni aperte insieme: una select dentro il ciclo di un'altra, e una scrittura
      dentro il ciclo (con MySQL una seconda istruzione sulla stessa connessione mentre la prima
      ha righe da leggere è il caso difficile) }
    AssertEquals(Vars[V] + ' select annidate', '1:2;3:2;',
      Run('<%! var q: TPspQuery; %><% DB.Prepare(''' + B + ''', ''select id from psp_prova order by id''); while not DB.EOF do begin ' +
        'q := DB.Query(''' + B + ''', ''select count(*) as c from psp_prova''); Write(DB.Field(''id'') + '':'' + q.Field(''c'') + '';''); q.Close; DB.Next; end; %>', ''));
    AssertEquals(Vars[V] + ' scrittura nel ciclo', '1,3,',
      Run('<%! var q: TPspQuery; %><% DB.Prepare(''' + B + ''', ''select id from psp_prova order by id''); while not DB.EOF do begin Write(DB.Field(''id'') + '',''); ' +
        'q := DB.Query(''' + B + ''', ''update psp_prova set n = :n where id = :i''); q.Param(''n'', 5); q.Param(''i'', DB.FieldInt(''id'')); q.Execute; DB.Next; end; %>', ''));
    AssertEquals(Vars[V] + ' scritture rimaste', '10', Run('<% DB.Prepare(''' + B + ''', ''select sum(n) as s from psp_prova''); %><%= DB.FieldInt(''s'') %>', ''));
    { l'identificativo generato da un insert }
    Run('<% DB.Prepare(''' + B + ''', ''drop table if exists psp_seq''); DB.Execute; %>', '');
    if V = 0 then
      Run('<% DB.Prepare(''' + B + ''', ''create table psp_seq (id serial primary key, nome varchar(20))''); DB.Execute; %>', '')
    else
      Run('<% DB.Prepare(''' + B + ''', ''create table psp_seq (id integer auto_increment primary key, nome varchar(20))''); DB.Execute; %>', '');
    AssertEquals(Vars[V] + ' ultimo id', '1|2',
      Run('<% DB.Prepare(''' + B + ''', ''insert into psp_seq (nome) values (:n)''); DB.Param(''n'', ''a''); DB.Execute; %><%= DB.LastId(''' + B + ''') %>|' +
        '<% DB.BeginTransaction(''' + B + '''); DB.Prepare(''' + B + ''', ''insert into psp_seq (nome) values (:n)''); DB.Param(''n'', ''b''); DB.Execute; Write(DB.LastId(''' + B + ''')); DB.Commit(''' + B + '''); %>', ''));
    Run('<% DB.Prepare(''' + B + ''', ''drop table psp_seq''); DB.Execute; %>', '');
    { una query lenta è interrotta dal server della base entro il limite di tempo della pagina }
    FEngine.TimeLimitMs := 700;
    Started := GetTickCount64;
    if V = 0 then
      AssertTrue(Vars[V] + ' query lenta', Fails('<% DB.Prepare(''' + B + ''', ''select pg_sleep(6)''); Write(DB.EOF); %>'))
    else
      { sleep() da sola, se interrotta, su MySQL restituisce 1 senza errore: dentro una select
        su righe vere (due: 3 secondi ciascuna) l'interruzione è un errore su MySQL e MariaDB }
      AssertTrue(Vars[V] + ' query lenta', Fails('<% DB.Prepare(''' + B + ''', ''select count(*) as c from psp_prova where sleep(3) = 0''); Write(DB.Field(''c'')); %>'));
    AssertTrue(Vars[V] + ': la query lenta non è stata interrotta', GetTickCount64 - Started < 4000);
    FEngine.TimeLimitMs := 5000;
    Run('<% DB.Prepare(''' + B + ''', ''drop table psp_prova''); DB.Execute; %>', '');
  end;
end;

{ ---------- oggetti del sito (pspbean) ---------- }

type
  TRigaP = class;

  {$M+}
  IRigaP = interface
    ['{0B0C7F4E-55C2-4B1D-A7D0-3C1E5C1A0005}']
    function Testo: string;
    function Doppia: TRigaP;
  end;

  IProva = interface
    ['{0B0C7F4E-55C2-4B1D-A7D0-3C1E5C1A0001}']
    function Saluta(const Nome: string; Volte: Integer): string;
    function Meta(X: Double): Double;
    function Nega(B: Boolean): Boolean;
    procedure Cambia(var Testo: string; out Lung: Integer);
    procedure Rompi;
    procedure Ricorda(const V: Variant);
    function Ricordato: Variant;
    function Passo: Integer;
    function Riga(N: Integer): TRigaP;
    function Nessuna: TRigaP;
    function Pesa(R: TRigaP): Integer;
    function DaRichiesta(const Nome: string): string;
    function ContaRighe(const Base: string; Minimo: Integer): Integer;
  end;

  ISenzaClasse = interface
    ['{0B0C7F4E-55C2-4B1D-A7D0-3C1E5C1A0006}']
    function Lista: TStringList;
  end;

  IConExtended = interface
    ['{0B0C7F4E-55C2-4B1D-A7D0-3C1E5C1A0002}']
    function Meta(X: Extended): Integer;
  end;

  INonPubblicato = interface
    ['{0B0C7F4E-55C2-4B1D-A7D0-3C1E5C1A0003}']
    function Nascosto: Integer;
  end;
  {$M-}

  ISenzaRtti = interface
    ['{0B0C7F4E-55C2-4B1D-A7D0-3C1E5C1A0004}']
    function Passo: Integer;
  end;

  TConInt64 = class(TPspBean)
  private
    FGrande: Int64;
  published
    property Grande: Int64 read FGrande write FGrande;
  end;

  TRigaP = class(TPspBean, IRigaP)
  private
    FNumero: Integer;
    FFiglia: TRigaP;
  public
    destructor Destroy; override;
  published
    function Testo: string;
    function Doppia: TRigaP;
    property Numero: Integer read FNumero write FNumero;
  end;

  TProva = class(TPspBean, IProva, IConExtended, INonPubblicato, ISenzaRtti)
  private
    FNome: string;
    FConto: Integer;
    FPeso: Double;
    FAttivo: Boolean;
    FRighe: TObjectList;
    function GetDoppio: Integer;
  public
    constructor Create; override;
    destructor Destroy; override;
    function Lista: TStringList;
    function Meta(X: Extended): Integer; overload;
    function Nascosto: Integer;
  published
    function Saluta(const Nome: string; Volte: Integer): string;
    function Meta(X: Double): Double; overload;
    function Nega(B: Boolean): Boolean;
    procedure Cambia(var Testo: string; out Lung: Integer);
    procedure Rompi;
    procedure Ricorda(const V: Variant);
    function Ricordato: Variant;
    function Passo: Integer;
    function Riga(N: Integer): TRigaP;
    function Nessuna: TRigaP;
    function Pesa(R: TRigaP): Integer;
    function DaRichiesta(const Nome: string): string;
    function ContaRighe(const Base: string; Minimo: Integer): Integer;
    property Nome: string read FNome write FNome;
    property Conto: Integer read FConto write FConto;
    property Peso: Double read FPeso write FPeso;
    property Attivo: Boolean read FAttivo write FAttivo;
    property Doppio: Integer read GetDoppio;
  end;

var
  ProvaCreated: Integer = 0;

constructor TProva.Create;
begin
  inherited Create;
  Inc(ProvaCreated);
  FRighe := TObjectList.Create(True);
end;

destructor TProva.Destroy;
begin
  FRighe.Free;
  inherited;
end;

destructor TRigaP.Destroy;
begin
  FFiglia.Free;
  inherited;
end;

function TRigaP.Testo: string;
begin
  Result := 'riga ' + IntToStr(FNumero);
end;

{ L'oggetto restituito resta di chi lo ha creato. }
function TRigaP.Doppia: TRigaP;
begin
  if FFiglia = nil then
  begin
    FFiglia := TRigaP.Create;
    FFiglia.FNumero := FNumero * 2;
  end;
  Result := FFiglia;
end;

function TProva.Lista: TStringList;
begin
  Result := nil;
end;

function TProva.Riga(N: Integer): TRigaP;
begin
  Result := TRigaP.Create;
  FRighe.Add(Result);
  Result.FNumero := N;
end;

function TProva.Nessuna: TRigaP;
begin
  Result := nil;
end;

function TProva.Pesa(R: TRigaP): Integer;
begin
  if R = nil then
    Result := -1
  else
    Result := R.FNumero * 10;
end;

function TProva.DaRichiesta(const Nome: string): string;
begin
  Result := QueryString(Nome) + '|' + Form(Nome) + '|' + Cookie(Nome) + '|' + ServerVariable('REQUEST_METHOD');
end;

function TProva.ContaRighe(const Base: string; Minimo: Integer): Integer;
begin
  Result := 0;
  Db.Prepare(Base, 'select n from t where n >= :m');
  Db.Param('m', Minimo);
  while not Db.EOF do
  begin
    Inc(Result);
    Db.Next;
  end;
end;

function TProva.GetDoppio: Integer; begin Result := FConto * 2; end;
function TProva.Meta(X: Extended): Integer; begin Result := Round(X / 2); end;
function TProva.Nascosto: Integer; begin Result := 1; end;
function TProva.Saluta(const Nome: string; Volte: Integer): string;
var
  I: Integer;
begin
  Result := '';
  for I := 1 to Volte do
    Result := Result + 'ciao ' + Nome + ' ';
end;
function TProva.Meta(X: Double): Double; begin Result := X / 2; end;
function TProva.Nega(B: Boolean): Boolean; begin Result := not B; end;
procedure TProva.Cambia(var Testo: string; out Lung: Integer); begin Testo := Testo + '!'; Lung := Length(Testo); end;
procedure TProva.Rompi; begin raise Exception.Create('rotto apposta'); end;
procedure TProva.Ricorda(const V: Variant); begin SetSession('ricordo', V); SetApplication('ricordo', V); end;
function TProva.Ricordato: Variant; begin Result := GetSession('ricordo'); end;
function TProva.Passo: Integer; begin Inc(FConto); Result := FConto; end;

procedure TEngineTest.BeanDeclarationsComeFromTypeInfo;
begin
  AssertEquals(
    'function Saluta(const Nome: string; Volte: Integer): string' + LineEnding +
    'function Meta(X: Double): Double' + LineEnding +
    'function Nega(B: Boolean): Boolean' + LineEnding +
    'procedure Cambia(var Testo: string; var Lung: Integer)' + LineEnding +
    'procedure Rompi' + LineEnding +
    'procedure Ricorda(const V: Variant)' + LineEnding +
    'function Ricordato: Variant' + LineEnding +
    'function Passo: Integer' + LineEnding +
    'function Riga(N: Integer): TRigaP' + LineEnding +
    'function Nessuna: TRigaP' + LineEnding +
    'function Pesa(R: TRigaP): Integer' + LineEnding +
    'function DaRichiesta(const Nome: string): string' + LineEnding +
    'function ContaRighe(const Base: string; Minimo: Integer): Integer' + LineEnding +
    'property Nome: string' + LineEnding +
    'property Conto: Integer' + LineEnding +
    'property Peso: Double' + LineEnding +
    'property Attivo: Boolean' + LineEnding +
    'property Doppio: Integer (sola lettura)' + LineEnding,
    PspBeanDeclarations(TProva, TypeInfo(IProva)));
end;

procedure TEngineTest.BeanMethodsAndProperties;
begin
  AssertEquals('ciao Zoë ciao Zoë |1.25|True|x!2',
    Render('<%! var s: string; n: Integer; %><%= Prova.Saluta(''Zoë'', 2) %>|<%= Prova.Meta(2.5) %>|<%= Prova.Nega(False) %>|' +
      '<% s := ''x''; Prova.Cambia(s, n); Write(s); Write(n); %>'));
  AssertEquals('Zoë|7|14|2.5|True',
    Render('<% Prova.Nome := ''Zoë''; Prova.Conto := 7; Prova.Peso := 2.5; Prova.Attivo := True; %>' +
      '<%= Prova.Nome %>|<%= Prova.Conto %>|<%= Prova.Doppio %>|<%= Prova.Peso %>|<%= Prova.Attivo %>'));
  { una proprietà di sola lettura non si scrive; un membro non dichiarato non esiste }
  ExpectError('<% Prova.Doppio := 1; %>', pekCompile, 1, 21);
  ExpectError('<% Prova.Nascosto; %>', pekCompile, 1, 10);
  { un'eccezione nell'oggetto è un errore della pagina, con la posizione della chiamata }
  ExpectError('uno' + LineEnding + '<% Prova.Rompi; %>', pekRuntime, 2, 4);
end;

procedure TEngineTest.BeanScopesAndSession;
var
  Req: TPspRequest;
  Resp: TPspResponse;
  Sid: string;
  Before: Integer;
begin
  { un oggetto per esecuzione di pagina, anche se la pagina non lo nomina }
  Before := ProvaCreated;
  AssertEquals('ciao', Render('ciao'));
  AssertEquals('un oggetto per pagina', Before + 1, ProvaCreated);
  Render('<%= Prova.Passo %> <%= Prova.Passo %>');
  AssertEquals('uno solo anche con due chiamate', Before + 2, ProvaCreated);
  { la pagina può prendere l'eccezione dell'oggetto }
  AssertEquals('preso', Render('<% try Prova.Rompi; Write(''no''); except Write(''preso''); end; %>'));
  { Prova: un oggetto nuovo a ogni pagina. Unica: lo stesso per tutte. }
  AssertEquals('1 2', Render('<%= Prova.Passo %> <%= Prova.Passo %>'));
  AssertEquals('1', Render('<%= Prova.Passo %>'));
  Render('<% Unica.Conto := 0; %>');
  AssertEquals('1 2', Render('<%= Unica.Passo %> <%= Unica.Passo %>'));
  AssertEquals('3', Render('<%= Unica.Passo %>'));
  { l'oggetto scrive nella sessione di chi sta guardando la pagina, e apre la sessione se manca }
  Req := TPspRequest.Create;
  Resp := TPspResponse.Create;
  try
    FEngine.RenderSource('<% Prova.Ricorda(42); %><%= Prova.Ricordato %>|<%= Session[''ricordo''] + 1 %>|<%= Application[''ricordo''] %>',
      'test.psp', Req, Resp);
    AssertEquals('42|43|42', Resp.Body);
    Sid := Resp.NewSessionId;
    AssertTrue('sessione aperta dall''oggetto', Sid <> '');
  finally
    Req.Free;
    Resp.Free;
  end;
  Req := TPspRequest.Create;
  Resp := TPspResponse.Create;
  try
    Req.Cookies.Add(PspSessionCookie + '=' + Sid);
    FEngine.RenderSource('<%= Prova.Ricordato %>', 'test.psp', Req, Resp);
    AssertEquals('42', Resp.Body);
  finally
    Req.Free;
    Resp.Free;
  end;
  { un altro visitatore non vede nulla }
  AssertEquals('', Render('<%= Prova.Ricordato %>'));
end;

procedure TEngineTest.BeanMistakesAreCaughtAtRegistration;

  procedure Bad(const What: string; Intf: PTypeInfo; const Expect: string);
  var
    Msg: string;
  begin
    Msg := '';
    try
      PspBeanDeclarations(TProva, Intf);
    except
      on E: Exception do
        Msg := E.Message;
    end;
    AssertTrue(What + ': «' + Msg + '»', Pos(Expect, Msg) > 0);
  end;

var
  Msg: string;
begin
  Bad('Extended', TypeInfo(IConExtended), 'Double');
  Bad('metodo non published', TypeInfo(INonPubblicato), 'published');
  Bad('interfaccia senza $M+', TypeInfo(ISenzaRtti), '{$M+}');
  Bad('classe non registrata', TypeInfo(ISenzaClasse), 'AddClass');
  Msg := '';
  try
    PspBeanDeclarations(TConInt64, nil);
  except
    on E: Exception do
      Msg := E.Message;
  end;
  AssertTrue(Msg, Pos('usa un metodo', Msg) > 0);
  { dopo la creazione di un motore non si registra più nulla }
  Msg := '';
  try
    PspBeans.Add('Tardi', TProva, TypeInfo(IProva));
  except
    on E: Exception do
      Msg := E.Message;
  end;
  AssertTrue(Msg, Pos('prima di creare il server', Msg) > 0);
end;

procedure TEngineTest.BeanObjectsFromObjects;
begin
  { un metodo restituisce un oggetto; la pagina lo tiene in una variabile del suo tipo }
  AssertEquals('riga 3|3|riga 6|9|90',
    Render('<%! var r: TRigaP; %><% r := Prova.Riga(3); %><%= r.Testo %>|<%= r.Numero %>|<%= r.Doppia.Testo %>|' +
      '<% r.Numero := 9; %><%= Prova.Riga(4).Numero + 5 %>|<%= Prova.Pesa(r) %>'));
  { nil si riconosce, si può passare, e usarlo è un errore della pagina, non un crash }
  AssertEquals('vuota -1', Render('<%! var r: TRigaP; %><% r := Prova.Nessuna; if r = nil then Write(''vuota''); %> <%= Prova.Pesa(r) %>'));
  ExpectError('<% Write(Prova.Nessuna.Testo); %>', pekRuntime, 1, 4);
  { le pagine non creano oggetti }
  ExpectError('<%! var r: TRigaP; %><% r := TRigaP.Create; %>', pekCompile, 1, 37);
end;

type
  { Un controller di prova: che cosa fa lo dice il parametro «fa». }
  TCtlProva = class(TPspController)
  public
    procedure Handle; override;
  end;

procedure TCtlProva.Handle;
var
  Fa: string;
  P: TProva;
begin
  Fa := QueryString('fa');
  if Fa = 'vista' then
  begin
    P := TProva(Bean('Prova'));
    P.Nome := 'da ' + QueryString('id');
    P.Conto := 7;
    SetSession('visto', 'si');
    View('/_viste/mostra.psp');
  end
  else if Fa = 'via' then
    Redirect('/altrove')
  else if Fa = 'sempre' then
    RedirectPermanent('/nuovo')
  else if Fa = 'json' then
  begin
    ContentType('application/json');
    Write('{"ok":true}');
  end
  else if Fa = 'manca' then
  begin
    NotFound;
    View('/_viste/mostra.psp');
  end
  else if Fa = 'rotto' then
    raise Exception.Create('guasto')
  else if Fa = 'nonvista' then
    View('/_viste/non-esiste.psp')
  else if Fa = 'fuori' then
    View('/../segreto.psp')
  else if Fa = 'token' then
    Write(CsrfToken)
  else if Fa = 'post' then
  begin
    if IsPost and CsrfValid then Write('si') else Write('no');
  end
  else if Fa = 'ignoto' then
    Bean('NonRegistrato');
end;

type
  { Un controller che lascia smistare a Handle: Get mostra una vista per nome, Post risponde. }
  TCtlMetodi = class(TPspController)
  protected
    procedure Get; override;
    procedure Post; override;
  end;

  TCtlSoloGet = class(TPspController)
  protected
    procedure Get; override;
  end;

procedure TCtlMetodi.Get;
begin
  TProva(Bean('Prova')).Nome := 'x';
  View(QueryString('v'));
end;

procedure TCtlMetodi.Post;
begin
  Write('post');
end;

procedure TCtlSoloGet.Get;
begin
  Write('get');
end;

procedure TEngineTest.ControllerMethodsAndViewFolder;
var
  Req: TPspRequest;
  Resp: TPspResponse;
  Token, Seed: string;

  procedure Go(Ctl: TPspControllerClass; const Method, V: string);
  begin
    FreeAndNil(Req);
    FreeAndNil(Resp);
    Req := TPspRequest.Create;
    Resp := TPspResponse.Create;
    Req.Method := Method;
    Req.Query.Add('v=' + V);
    if Token <> '' then
    begin
      Req.Cookies.Add(PspCsrfCookie + '=' + Seed);
      Req.Form.Add('token=' + Token);
    end;
    FEngine.RenderController(Ctl, Req, Resp);
  end;

  function Fails(const V, Expected: string): Boolean;
  begin
    Result := False;
    try
      Go(TCtlMetodi, 'GET', V);
    except
      on E: EPspError do
        Result := Pos(Expected, E.Detail) > 0;
    end;
  end;

begin
  Req := nil;
  Resp := nil;
  Token := '';
  FEngine.IncludeRoot := FDir + '/sito';
  WritePage('sito/before.psp', '<%! const DOVE = ''sito''; %>');
  WritePage('viste/before.psp', '<%! const DOVE = ''viste''; %>');
  WritePage('viste/mostra.psp', '<!--#include file="parti/testa.inc"-->[<%= Prova.Nome %>|<%= DOVE %>]');
  WritePage('viste/parti/testa.inc', 'T');
  WritePage('viste/ordine/fatto.psp', 'fatto');
  WritePage('segreto.psp', 'SEGRETO');
  try
    { senza cartella delle viste un nome non basta }
    AssertTrue(Fails('mostra', '--views'));
    FEngine.ViewRoot := FDir + '/viste';
    { la vista per nome: le sue inclusioni e il suo before.psp sono quelli della cartella delle viste }
    Go(TCtlMetodi, 'GET', 'mostra');
    AssertEquals('T[x|viste]', Resp.Body);
    Go(TCtlMetodi, 'HEAD', 'ordine/fatto');
    AssertEquals('fatto', Resp.Body);
    AssertTrue(Fails('non-esiste', 'la vista non esiste'));
    AssertTrue(Fails('../segreto', 'non valido'));
    AssertTrue(Fails('mostra.psp', 'non valido'));
    AssertTrue(Fails('ordine//fatto', 'non valido'));
    { Post solo con il token dei moduli }
    Go(TCtlMetodi, 'POST', '');
    AssertEquals(403, Resp.StatusCode);
    AssertTrue(Pos('post', Resp.Body) = 0);
    Go(TCtlSoloGet, 'GET', '');
    AssertEquals('get', Resp.Body);
    Seed := Resp.Cookies.Values[PspCsrfCookie];
    { il token si chiede a una pagina, come farebbe la vista }
    FreeAndNil(Req);
    FreeAndNil(Resp);
    Req := TPspRequest.Create;
    Resp := TPspResponse.Create;
    FEngine.RenderSource('<%= Session.CsrfToken %>', 'test.psp', Req, Resp);
    Token := Resp.Body;
    Seed := Resp.Cookies.Values[PspCsrfCookie];
    Go(TCtlMetodi, 'POST', '');
    AssertEquals(200, Resp.StatusCode);
    AssertEquals('post', Resp.Body);
    { il metodo che il controller non ha, e quelli che nessuno ha }
    Go(TCtlSoloGet, 'POST', '');
    AssertEquals(405, Resp.StatusCode);
    Go(TCtlMetodi, 'DELETE', '');
    AssertEquals(405, Resp.StatusCode);
  finally
    FEngine.ViewRoot := '';
    Req.Free;
    Resp.Free;
  end;
end;

type
  { Un controller per le aggiunte prese da Spring: che cosa fare lo dice ?fa=. }
  TCtlAggiunte = class(TPspController)
  protected
    procedure Get; override;
    procedure Post; override;
    function PostNeedsToken: Boolean; override;
  public
    function OnError(E: Exception): Boolean; override;
  end;

  { Attivo solo se la richiesta porta ?guardia=: «no» ferma tutto con un reindirizzamento. }
  TGuardiaProva = class(TPspInterceptor)
  public
    function Before(Controller: TPspController): Boolean; override;
    procedure After(Controller: TPspController); override;
  end;

  { Legato a /zona: fuori di lì non deve girare. }
  TGuardiaZona = class(TPspInterceptor)
  public
    function Before(Controller: TPspController): Boolean; override;
  end;

  EGestita = class(Exception);

  TDaoProva = class(TPspDao)
  private
    FNome, FBase: string;
    procedure Inserisci;
    procedure InserisciERompi;
    procedure SelezionaNulla;
  public
    constructor Create(ADb: TPspDbSession); override;
    property Base: string read FBase write FBase;
    procedure Prepara;
    function Conta: Integer;
    procedure Leggi(Target: TObject);
    { 'ok', 'doppia' (unicità violata), 'annullata' (eccezione propria: nulla scritto) }
    function Scrivi(const Nome: string; Rompi: Boolean): string;
    function TabellaCheNonCe: string;
  end;

constructor TDaoProva.Create(ADb: TPspDbSession);
begin
  inherited;
  FBase := 'prova';
end;

procedure TDaoProva.Prepara;
begin
  Db.Prepare(FBase, 'drop table if exists psp_cose');
  Db.Execute;
  Db.Prepare(FBase, 'create table psp_cose (nome varchar(50) primary key, peso_g integer)');
  Db.Execute;
end;

procedure TDaoProva.Inserisci;
begin
  Db.Prepare(FBase, 'insert into psp_cose (nome, peso_g) values (:n, :p)');
  Db.Param('n', FNome);
  Db.Param('p', 250);
  Db.Execute;
end;

procedure TDaoProva.InserisciERompi;
begin
  Inserisci;
  raise EGestita.Create('ripensamento');
end;

function TDaoProva.Conta: Integer;
begin
  Db.Prepare(FBase, 'select count(*) as n from psp_cose');
  Result := Db.FieldInt('n');
end;

procedure TDaoProva.Leggi(Target: TObject);
begin
  Db.Prepare(FBase, 'select nome, peso_g as conto, :peso as peso, 1 as attivo, 9 as senza_proprieta from psp_cose order by nome');
  Db.Param('peso', 1.5);
  MapRow(Target);
end;

function TDaoProva.Scrivi(const Nome: string; Rompi: Boolean): string;
begin
  FNome := Nome;
  Result := 'ok';
  try
    if Rompi then
      InTransaction(FBase, @InserisciERompi)
    else
      InTransaction(FBase, @Inserisci);
  except
    on E: EPspDuplicateKey do
      Result := 'doppia';
    on E: EGestita do
      Result := 'annullata';
  end;
end;

procedure TDaoProva.SelezionaNulla;
begin
  Db.Prepare(FBase, 'select * from non_esiste');
  Db.EOF;
end;

function TDaoProva.TabellaCheNonCe: string;
begin
  Result := 'nessun errore';
  try
    Guarded(@SelezionaNulla);
  except
    on E: EPspDuplicateKey do
      Result := 'doppia';
    on E: EPspDataError do
      Result := 'errore dei dati';
  end;
end;

function TGuardiaZona.Before(Controller: TPspController): Boolean;
begin
  Result := False;
  Redirect('/fuori-dalla-zona');
end;

function TGuardiaProva.Before(Controller: TPspController): Boolean;
begin
  Result := QueryString('guardia') <> 'no';
  if not Result then
    Redirect('/entra');
end;

procedure TGuardiaProva.After(Controller: TPspController);
begin
  if (QueryString('guardia') <> '') and Controller.HasView then
    TProva(Bean('Prova')).Nome := TProva(Bean('Prova')).Nome + '+dopo';
end;

function TCtlAggiunte.PostNeedsToken: Boolean;
begin
  Result := False;
end;

function TCtlAggiunte.OnError(E: Exception): Boolean;
begin
  Result := E is EGestita;
  if Result then
  begin
    Status(500, 'Internal Server Error');
    TProva(Bean('Prova')).Nome := 'gestito: ' + E.Message;
    View('mostra');
  end;
end;

procedure TCtlAggiunte.Get;
var
  Fa: string;
  Tabella: TPspTable;
  Dao: TDaoProva;
  Riga: Integer;
begin
  Fa := QueryString('fa');
  TProva(Bean('Prova')).Nome := 'x';
  if Fa = 'vista' then
    View('mostra')
  else if Fa = 'gestita' then
    raise EGestita.Create('finito')
  else if Fa = 'rotta' then
    raise Exception.Create('guasto vero')
  else if Fa = 'lascia' then
  begin
    Flash('avviso', 'salvato & "fatto"');
    Flash('altro', 'due');
    Redirect('/dopo');
  end
  else if Fa = 'caricati' then
  begin
    { i file già nella cartella: esiste, cancella, manda }
    Write(Format('%d%d', [Ord(UploadExists('salvato.txt')), Ord(UploadExists('manca.txt'))]));
    if QueryString('togli') <> '' then
      Write(Format('|%d%d', [Ord(DeleteUpload('salvato.txt')), Ord(DeleteUpload('salvato.txt'))]));
  end
  else if Fa = 'manda' then
    SendFile('salvato.txt')
  else if Fa = 'rinnova' then
  begin
    SetSession('chi', 'ada');
    RenewSession;
    Write('ok');
  end
  else if Fa = 'immagine' then
    Write(Format('%s|%dx%d|%d%d', [FileKind(1), FileImageWidth(1), FileImageHeight(1),
      Ord(SaveImage(1, 'dal-controller.jpg', 100, 100)), Ord(SaveImage(1, 'dal-controller.jpg', 100, 100))]))
  else if Fa = 'rifai' then
    Write(Format('%s|%dx%d|%d%d%d', [UploadKind('a-grande.png'), UploadImageWidth('a-grande.png'), UploadImageHeight('a-grande.png'),
      Ord(ResizeUploadCropped('a-grande.png', 'rifatta-quadra.jpg', 60, 60)), Ord(ResizeUpload('a-grande.png', 'rifatta.jpg', 60, 60)),
      Ord(SaveImageCropped(1, 'caricata-quadra.jpg', 40, 40))]))
  else if Fa = 'pubblico' then
    Write('[' + PublicUrl + ']')
  else if Fa = 'token' then
    Write(RandomToken + '|' + TokenHash('abc'))
  else if Fa = 'limite' then
  begin
    { tre tentativi ogni dieci secondi; ?azzera= ricomincia }
    if QueryString('azzera') <> '' then
      RateClear('prova');
    if RateLimit('prova', 3, 10) then Write('si') else Write('no:' + IntToStr(RateRetryAfter('prova')));
    Header('X-Prova', 'intestazione');
  end
  else if Fa = 'sviluppo' then
  begin
    if DevMode then Write('dev') else Write('servizio');
  end
  else if Fa = 'leggi' then
    Write('[' + FlashValue('avviso') + '|' + FlashValue('altro') + ']')
  else if Fa = 'json' then
  begin
    TProva(Bean('Prova')).Conto := 7;
    Json(PspJsonOf(Bean('Prova')));
  end
  else if Fa = 'jsonmano' then
    Json(PspJsonText(TJSONObject.Create(['pezzi', 3, 'avviso', 'Zoë "ok" <b>'])))
  else if Fa = 'posta' then
  begin
    if MailEnabled and SendMail('anna@example.com', 'Ordine 7', 'Grazie.') then Write('spedita') else Write('no');
  end
  else if Fa = 'file' then
  begin
    Write(Format('%d|%s|%s|%s|%d|', [FileCount, FileField(1), FileName(1), FileType(1), FileSize(1)]));
    if SaveFile(1, 'salvato.txt') then Write('salvato');
  end
  else if Fa = 'tabella' then
  begin
    Tabella := TPspTable(Bean('Tabella'));
    Tabella.Setup('/listino?c=cucina', 10);
    Tabella.AddColumn('nome', 'Nome', True);
    Tabella.AddColumn('prezzo', 'Prezzo', True, 'numero');
    Tabella.AddColumn('azioni', 'Azioni', False);
    Tabella.ReadRequest('nome');
    Tabella.Total := 45;
    Riga := Tabella.AddRow;
    Tabella.SetCell(Riga, 'nome', 'Pane & <burro>');
    Tabella.SetCellHtml(Riga, 'prezzo', '<b>3,00</b>');
    TProva(Bean('Prova')).Nome := Format('%s|%d|%d|%d', [Tabella.SortColumn, Ord(Tabella.Descending), Tabella.Offset, Tabella.PageSize]);
    View('tabella');
  end
  else if Fa = 'daoserver' then
  begin
    { gli stessi errori su un motore di rete: la base la dice ?b= }
    Dao := TDaoProva.Create(Db);
    try
      Dao.Base := QueryString('b');
      Dao.Prepara;
      Write(Dao.Scrivi('uno', False) + ',' + Dao.Scrivi('uno', False) + ',' + Dao.Scrivi('due', True) + ',');
      Write(IntToStr(Dao.Conta) + ',' + Dao.TabellaCheNonCe);
    finally
      Dao.Free;
    end;
  end
  else if Fa = 'dao' then
  begin
    Dao := TDaoProva.Create(Db);
    try
      Dao.Prepara;
      Write(Dao.Scrivi('uno', False) + ',' + Dao.Scrivi('uno', False) + ',' + Dao.Scrivi('due', True) + ',');
      Write(IntToStr(Dao.Conta) + ',' + Dao.TabellaCheNonCe + ',');
      Dao.Leggi(Bean('Prova'));
      Write(Format('%s|%d|%.1f|%d', [TProva(Bean('Prova')).Nome, TProva(Bean('Prova')).Conto,
        TProva(Bean('Prova')).Peso, Ord(TProva(Bean('Prova')).Attivo)]));
    finally
      Dao.Free;
    end;
  end;
end;

procedure TCtlAggiunte.Post;
var
  Modulo: TPspForm;
  Prova: TProva;
begin
  Modulo := TPspForm(Bean('Modulo'));
  Prova := TProva(Bean('Prova'));
  Modulo.Bind(['nome', 'email', 'cap', 'sigla', 'conto', 'attivo', 'modo']);
  Modulo.Required('nome', 'Scrivi il nome.');
  Modulo.MaxLength('nome', 5, 'Troppo lungo.');
  Modulo.Email('email', 'Email non valida.');
  Modulo.Digits('cap', 5, 'Cinque cifre.');
  Modulo.Letters('sigla', 2, 'Due lettere.');
  Modulo.OneOf('modo', ['carta', 'bonifico'], 'Scegli.');
  Modulo.CopyTo(Prova);
  if Modulo.Valid then
  begin
    Modulo.SaveToSession('m_');
    Write(Format('ok %s %d %d', [Prova.Nome, Prova.Conto, Ord(Prova.Attivo)]));
  end
  else
    View('modulo');
end;

{ Immagini caricate: tipo dal contenuto, misure, riduzione. Le immagini di prova stanno in
  tests/immagini (o nella cartella detta da PSP_TEST_IMAGES): rosso in alto a sinistra, blu in
  basso a destra, verde in mezzo. }
procedure TEngineTest.Images;
var
  Folder: string;
  Width, Height: Integer;
  Req: TPspRequest;
  Resp: TPspResponse;

  { copia l'immagine di prova fra i file temporanei, come farebbe un caricamento }
  function Uploaded(const Name: string): string;
  begin
    WritePage('tmp/' + Name, ReadWholeFile(Folder + '/' + Name));
    Result := FDir + '/tmp/' + Name;
  end;

  function SizeOf2(const Path: string): string;
  begin
    if PspImageSize(Path, Width, Height) then
      Result := Format('%dx%d', [Width, Height])
    else
      Result := 'no';
  end;

  { riduce e scrive in FDir/uscita/Name; restituisce le misure del risultato o l'errore }
  function Reduce(const Source, Name: string; MaxWidth, MaxHeight: Integer; Crop: Boolean = False): string;
  var
    Output: TFileStream;
    Kind: string;
  begin
    if ExtractFileExt(Name) = '.png' then Kind := 'image/png'
    else if ExtractFileExt(Name) = '.jpg' then Kind := 'image/jpeg'
    else Kind := 'image/gif';
    ForceDirectories(FDir + '/uscita');
    Output := TFileStream.Create(FDir + '/uscita/' + Name, fmCreate);
    try
      try
        PspImageResize(Source, Output, Kind, MaxWidth, MaxHeight, Crop);
        Result := '';
      except
        on Error: EPspImage do
          Result := 'errore';
      end;
    finally
      Output.Free;
    end;
    if Result = '' then
      Result := PspFileKind(FDir + '/uscita/' + Name) + ' ' + SizeOf2(FDir + '/uscita/' + Name);
  end;

  { il colore di un punto del risultato, a parole }
  function Colour(const Name: string; X, Y: Integer): string;
  var
    Image: TFPMemoryImage;
    Reader: TFPCustomImageReader;
    Point: TFPColor;
  begin
    Image := TFPMemoryImage.Create(0, 0);
    if ExtractFileExt(Name) = '.png' then
      Reader := TFPReaderPNG.Create
    else
      Reader := TFPReaderJPEG.Create;
    try
      Image.LoadFromFile(FDir + '/uscita/' + Name, Reader);
      Point := Image.Colors[X, Y];
    finally
      Reader.Free;
      Image.Free;
    end;
    if Point.alpha < $1000 then Result := 'vuoto'
    else if (Point.red > $B000) and (Point.green > $B000) and (Point.blue > $B000) then Result := 'bianco'
    else if (Point.red > $B000) and (Point.green < $6000) and (Point.blue < $6000) then Result := 'rosso'
    else if (Point.blue > $B000) and (Point.red < $6000) and (Point.green < $6000) then Result := 'blu'
    else if (Point.green > $7000) and (Point.red < $6000) and (Point.blue < $7000) then Result := 'verde'
    else Result := Format('altro %x %x %x', [Point.red, Point.green, Point.blue]);
  end;

begin
  Folder := GetEnvironmentVariable('PSP_TEST_IMAGES');
  if Folder = '' then
    Folder := 'tests/immagini';
  if not FileExists(Folder + '/dritta.jpg') then
    Fail('immagini di prova non trovate in ' + Folder + ': esegui dalla radice del progetto o imposta PSP_TEST_IMAGES');
  { --- il tipo, dai primi byte }
  AssertEquals('image/jpeg', PspFileKind(Folder + '/dritta.jpg'));
  AssertEquals('image/png', PspFileKind(Folder + '/trasparente.png'));
  AssertEquals('image/gif', PspFileKind(Folder + '/tavolozza.gif'));
  AssertEquals('image/webp', PspFileKind(Folder + '/perdita.webp'));
  WritePage('tmp/finta.png', '<html><script>alert(1)</script></html>');
  WritePage('tmp/doc', '%PDF-1.7'#10'resto');
  WritePage('tmp/zip', 'PK'#3#4'resto');
  WritePage('tmp/corto', 'GI');
  WritePage('tmp/vuoto', '');
  AssertEquals('', PspFileKind(FDir + '/tmp/finta.png'));
  AssertEquals('application/pdf', PspFileKind(FDir + '/tmp/doc'));
  AssertEquals('application/zip', PspFileKind(FDir + '/tmp/zip'));
  AssertEquals('', PspFileKind(FDir + '/tmp/corto'));
  AssertEquals('', PspFileKind(FDir + '/tmp/vuoto'));
  AssertEquals('', PspFileKind(FDir + '/tmp/non-esiste'));
  { --- le misure, dall'intestazione: quelle che si vedono, dopo l'orientamento }
  AssertEquals('480x320', SizeOf2(Folder + '/dritta.jpg'));
  AssertEquals('320x480', SizeOf2(Folder + '/girata.jpg'));
  AssertEquals('480x320', SizeOf2(Folder + '/progressiva.jpg'));
  AssertEquals('400x300', SizeOf2(Folder + '/perdita.webp'));
  AssertEquals('400x300', SizeOf2(Folder + '/senza-perdita.webp'));
  AssertEquals('400x300', SizeOf2(Folder + '/trasparente.webp'));
  AssertEquals('400x300', SizeOf2(Folder + '/trasparente.png'));
  AssertEquals('200x150', SizeOf2(Folder + '/tavolozza.gif'));
  AssertEquals('un WebP animato non è una foto', 'no', SizeOf2(Folder + '/animata.webp'));
  AssertEquals('no', SizeOf2(FDir + '/tmp/finta.png'));
  AssertEquals('no', SizeOf2(FDir + '/tmp/vuoto'));
  { --- riduzione: misure, colori al posto giusto }
  AssertEquals('image/jpeg 240x160', Reduce(Folder + '/dritta.jpg', 'dritta.jpg', 240, 240));
  AssertEquals('rosso verde blu', Colour('dritta.jpg', 10, 10) + ' ' + Colour('dritta.jpg', 120, 80) + ' ' + Colour('dritta.jpg', 230, 150));
  AssertEquals('basta un lato a decidere', 'image/jpeg 150x100', Reduce(Folder + '/dritta.jpg', 'bassa.jpg', 1000, 100));
  AssertEquals('mai ingrandita', 'image/jpeg 480x320', Reduce(Folder + '/dritta.jpg', 'uguale.jpg', 2000, 2000));
  AssertEquals('image/jpeg 60x40', Reduce(Folder + '/dritta.jpg', 'mini.jpg', 60, 60));
  AssertEquals('rosso blu', Colour('mini.jpg', 3, 3) + ' ' + Colour('mini.jpg', 56, 36));
  { girata dalla fotocamera: il rosso finisce in alto a destra; i dati della fotocamera non passano }
  AssertTrue(Pos('Fotocamera di prova', ReadWholeFile(Folder + '/girata.jpg')) > 0);
  AssertEquals('image/jpeg 160x240', Reduce(Folder + '/girata.jpg', 'girata.jpg', 240, 240));
  AssertEquals('rosso blu verde', Colour('girata.jpg', 150, 10) + ' ' + Colour('girata.jpg', 10, 230) + ' ' + Colour('girata.jpg', 10, 10));
  AssertEquals(0, Pos('Fotocamera di prova', ReadWholeFile(FDir + '/uscita/girata.jpg')));
  AssertEquals(0, Pos('Exif', ReadWholeFile(FDir + '/uscita/girata.jpg')));
  AssertEquals('image/jpeg 240x160', Reduce(Folder + '/progressiva.jpg', 'progressiva.jpg', 240, 240));
  AssertEquals('rosso blu', Colour('progressiva.jpg', 10, 10) + ' ' + Colour('progressiva.jpg', 230, 150));
  AssertEquals('image/jpeg 240x160', Reduce(Folder + '/grigia.jpg', 'grigia.jpg', 240, 240));
  { WebP, con e senza perdita }
  AssertEquals('image/jpeg 200x150', Reduce(Folder + '/perdita.webp', 'perdita.jpg', 200, 200));
  AssertEquals('rosso verde blu', Colour('perdita.jpg', 8, 8) + ' ' + Colour('perdita.jpg', 100, 75) + ' ' + Colour('perdita.jpg', 190, 140));
  AssertEquals('image/png 200x150', Reduce(Folder + '/senza-perdita.webp', 'senza.png', 200, 200));
  AssertEquals('rosso verde blu', Colour('senza.png', 8, 8) + ' ' + Colour('senza.png', 100, 75) + ' ' + Colour('senza.png', 190, 140));
  { trasparenza: resta in un PNG, diventa bianco in un JPEG }
  AssertEquals('image/png 200x150', Reduce(Folder + '/trasparente.png', 'trasparente.png', 200, 200));
  AssertEquals('vuoto rosso blu', Colour('trasparente.png', 10, 140) + ' ' + Colour('trasparente.png', 8, 8) + ' ' + Colour('trasparente.png', 190, 140));
  AssertEquals('image/jpeg 200x150', Reduce(Folder + '/trasparente.png', 'trasparente.jpg', 200, 200));
  AssertEquals('bianco rosso', Colour('trasparente.jpg', 10, 140) + ' ' + Colour('trasparente.jpg', 8, 8));
  AssertEquals('image/png 200x150', Reduce(Folder + '/trasparente.webp', 'trasparente2.png', 200, 200));
  AssertEquals('vuoto blu', Colour('trasparente2.png', 10, 140) + ' ' + Colour('trasparente2.png', 190, 140));
  AssertEquals('image/jpeg 100x75', Reduce(Folder + '/tavolozza.gif', 'tavolozza.jpg', 100, 100));
  AssertEquals('rosso blu', Colour('tavolozza.jpg', 4, 4) + ' ' + Colour('tavolozza.jpg', 95, 70));
  { --- ritaglio: proprio la proporzione chiesta, tagliando al centro in parti uguali }
  AssertEquals('image/jpeg 160x160', Reduce(Folder + '/dritta.jpg', 'quadra.jpg', 160, 160, True));
  AssertEquals('gli angoli restano, tagliati', 'rosso blu verde', Colour('quadra.jpg', 5, 5) + ' ' + Colour('quadra.jpg', 155, 155) + ' ' + Colour('quadra.jpg', 80, 80));
  AssertEquals('tagliata ai due lati, non da uno solo', 'verde verde', Colour('quadra.jpg', 35, 5) + ' ' + Colour('quadra.jpg', 125, 155));
  AssertEquals('image/jpeg 100x200', Reduce(Folder + '/dritta.jpg', 'alta.jpg', 100, 200, True));
  AssertEquals('qui gli angoli colorati cadono fuori', 'verde verde', Colour('alta.jpg', 5, 5) + ' ' + Colour('alta.jpg', 95, 195));
  AssertEquals('image/jpeg 300x100', Reduce(Folder + '/dritta.jpg', 'larga.jpg', 300, 100, True));
  AssertEquals('prima girata, poi ritagliata', 'image/jpeg 100x100', Reduce(Folder + '/girata.jpg', 'girata-quadra.jpg', 100, 100, True));
  AssertEquals('rosso blu', Colour('girata-quadra.jpg', 95, 4) + ' ' + Colour('girata-quadra.jpg', 5, 95));
  AssertEquals('più piccola del riquadro: non ingrandita, stessa proporzione', 'image/jpeg 320x320', Reduce(Folder + '/dritta.jpg', 'piccola-quadra.jpg', 1000, 1000, True));
  AssertEquals('image/jpeg 480x240', Reduce(Folder + '/dritta.jpg', 'piccola-larga.jpg', 2000, 1000, True));
  AssertEquals('image/png 150x150', Reduce(Folder + '/trasparente.webp', 'vuota-quadra.png', 150, 150, True));
  AssertEquals('image/jpeg 100x75', Reduce(Folder + '/perdita.webp', 'giusta.jpg', 100, 75, True));
  { --- ciò che non è un'immagine, o non si può aprire }
  AssertEquals('errore', Reduce(FDir + '/tmp/finta.png', 'no1.jpg', 100, 100));
  AssertEquals('errore', Reduce(Folder + '/animata.webp', 'no2.jpg', 100, 100));
  WritePage('tmp/tronca.jpg', Copy(ReadWholeFile(Folder + '/dritta.jpg'), 1, 1500));
  AssertEquals('JPEG finito a metà', 'errore', Reduce(FDir + '/tmp/tronca.jpg', 'no3.jpg', 100, 100));
  WritePage('tmp/tronca.webp', Copy(ReadWholeFile(Folder + '/perdita.webp'), 1, 200));
  AssertEquals('errore', Reduce(FDir + '/tmp/tronca.webp', 'no4.jpg', 100, 100));
  WritePage('tmp/tronca.png', Copy(ReadWholeFile(Folder + '/trasparente.png'), 1, 300));
  AssertEquals('errore', Reduce(FDir + '/tmp/tronca.png', 'no5.jpg', 100, 100));
  { un'intestazione che dichiara 20000 × 20000 punti: rifiutata prima di decodificare }
  WritePage('tmp/enorme.png', #$89'PNG'#13#10#26#10#0#0#0#13'IHDR'#0#0#$4E#$20#0#0#$4E#$20#8#6#0#0#0'resto');
  AssertEquals('20000x20000', SizeOf2(FDir + '/tmp/enorme.png'));
  AssertEquals('errore', Reduce(FDir + '/tmp/enorme.png', 'no6.jpg', 100, 100));
  AssertEquals('si scrive solo JPEG o PNG', 'errore', Reduce(Folder + '/dritta.jpg', 'no7.gif', 100, 100));
  AssertEquals('errore', Reduce(Folder + '/dritta.jpg', 'no8.jpg', 0, 100));
  { --- dalle pagine e dai controller }
  ForceDirectories(FDir + '/caricati');
  FEngine.UploadDir := FDir + '/caricati';
  Req := TPspRequest.Create;
  Resp := TPspResponse.Create;
  try
    { il browser dichiara PNG, il file è un JPEG girato }
    Req.AddUpload('foto', 'vacanze.png', 'image/png', Uploaded('girata.jpg'), 3701);
    FEngine.RenderSource('<%= Request.FileType(1) %>|<%= Request.FileKind(1) %>|' +
      '<%= Request.FileImageWidth(1) %>x<%= Request.FileImageHeight(1) %>|' +
      '<%= Request.SaveImage(1, ''a-mini.jpg'', 80, 80) %>|<%= Request.SaveImage(1, ''a-mini.jpg'', 80, 80) %>|' +
      '<%= Request.SaveImage(1, ''a-grande.png'', 2000, 2000) %>', 'test.psp', Req, Resp);
    AssertEquals('image/png|image/jpeg|320x480|True|False|True', Resp.Body);
    AssertEquals('53x80', SizeOf2(FDir + '/caricati/a-mini.jpg'));
    AssertEquals('image/png', PspFileKind(FDir + '/caricati/a-grande.png'));
    AssertEquals('320x480', SizeOf2(FDir + '/caricati/a-grande.png'));
    FreeAndNil(Req);
    FreeAndNil(Resp);
    { un HTML dichiarato come immagine: riconosciuto, non salvato, nessun file lasciato lì }
    Req := TPspRequest.Create;
    Resp := TPspResponse.Create;
    Req.AddUpload('foto', 'bella.png', 'image/png', FDir + '/tmp/finta.png', 38);
    FEngine.RenderSource('[<%= Request.FileKind(1) %>]|<%= Request.FileImageWidth(1) %>|' +
      '<%= Request.SaveImage(1, ''b.jpg'', 80, 80) %>', 'test.psp', Req, Resp);
    AssertEquals('[]|0|False', Resp.Body);
    AssertFalse(FileExists(FDir + '/caricati/b.jpg'));
    FreeAndNil(Req);
    FreeAndNil(Resp);
    { il nome decide il formato: solo .jpg e .png }
    Req := TPspRequest.Create;
    Resp := TPspResponse.Create;
    Req.AddUpload('foto', 'x.jpg', 'image/jpeg', Uploaded('dritta.jpg'), 3633);
    try
      FEngine.RenderSource('<% Request.SaveImage(1, ''c.webp'', 80, 80); %>', 'test.psp', Req, Resp);
      Fail('un nome .webp doveva essere rifiutato');
    except
      on Error: EPspError do
        AssertTrue(Error.Message, Pos('.jpg o .png', Error.Message) > 0);
    end;
    AssertFalse(FileExists(FDir + '/caricati/c.webp'));
    FreeAndNil(Req);
    FreeAndNil(Resp);
    Req := TPspRequest.Create;
    Resp := TPspResponse.Create;
    Req.Method := 'GET';
    Req.Query.Add('fa=immagine');
    Req.AddUpload('foto', 'x.bin', 'application/octet-stream', Uploaded('perdita.webp'), 492);
    FEngine.RenderController(TCtlAggiunte, Req, Resp);
    AssertEquals('image/webp|400x300|10', Resp.Body);
    AssertEquals('100x75', SizeOf2(FDir + '/caricati/dal-controller.jpg'));
    FreeAndNil(Req);
    FreeAndNil(Resp);
    { --- ritaglio di un file caricato; tipo, misure e riduzioni di un file già salvato }
    WritePage('caricati/nota.txt', 'non sono una foto');
    Req := TPspRequest.Create;
    Resp := TPspResponse.Create;
    Req.AddUpload('foto', 'x.jpg', 'image/jpeg', Uploaded('dritta.jpg'), 3633);
    FEngine.RenderSource('<%= Request.SaveImageCropped(1, ''q.jpg'', 50, 50) %>|' +
      '<%= Server.UploadKind(''a-grande.png'') %>|<%= Server.UploadImageWidth(''a-grande.png'') %>x<%= Server.UploadImageHeight(''a-grande.png'') %>|' +
      '<%= Server.ResizeUpload(''a-grande.png'', ''r1.jpg'', 100, 100) %>|<%= Server.ResizeUpload(''a-grande.png'', ''r1.jpg'', 100, 100) %>|' +
      '<%= Server.ResizeUploadCropped(''a-grande.png'', ''r2.jpg'', 100, 100) %>|' +
      '<%= Server.ResizeUpload(''manca.png'', ''r3.jpg'', 10, 10) %>|<%= Server.ResizeUpload(''nota.txt'', ''r4.jpg'', 10, 10) %>|' +
      '[<%= Server.UploadKind(''manca.png'') %>][<%= Server.UploadKind(''nota.txt'') %>]<%= Server.UploadImageWidth(''manca.png'') %><%= Server.UploadImageHeight(''nota.txt'') %>|' +
      '<%= Server.UploadCount %>', 'test.psp', Req, Resp);
    AssertEquals('True|image/png|320x480|True|False|True|False|False|[][]00|7', Resp.Body);
    AssertEquals('50x50', SizeOf2(FDir + '/caricati/q.jpg'));
    AssertEquals('67x100', SizeOf2(FDir + '/caricati/r1.jpg'));
    AssertEquals('100x100', SizeOf2(FDir + '/caricati/r2.jpg'));
    AssertFalse(FileExists(FDir + '/caricati/r3.jpg'));
    AssertFalse('un file che non è una foto non lascia nulla', FileExists(FDir + '/caricati/r4.jpg'));
    try
      FEngine.RenderSource('<% Server.ResizeUpload(''../tmp/dritta.jpg'', ''fuori.jpg'', 10, 10); %>', 'test.psp', Req, Resp);
      Fail('un nome fuori dalla cartella doveva essere rifiutato');
    except
      on Error: EPspError do
        AssertTrue(Error.Message, Pos('nome di file non ammesso', Error.Message) > 0);
    end;
    FreeAndNil(Req);
    FreeAndNil(Resp);
    Req := TPspRequest.Create;
    Resp := TPspResponse.Create;
    Req.Method := 'GET';
    Req.Query.Add('fa=rifai');
    Req.AddUpload('foto', 'x.jpg', 'image/jpeg', Uploaded('dritta.jpg'), 3633);
    FEngine.RenderController(TCtlAggiunte, Req, Resp);
    AssertEquals('image/png|320x480|111', Resp.Body);
    AssertEquals('60x60', SizeOf2(FDir + '/caricati/rifatta-quadra.jpg'));
    AssertEquals('40x60', SizeOf2(FDir + '/caricati/rifatta.jpg'));
    AssertEquals('40x40', SizeOf2(FDir + '/caricati/caricata-quadra.jpg'));
  finally
    Req.Free;
    Resp.Free;
  end;
end;

procedure TEngineTest.ControllerAdditions;
var
  Req: TPspRequest;
  Resp: TPspResponse;
  Sessione, Zona, Vecchia, Impronta, Gettone: string;

  function HexOf(const Bytes: string): string;
  var
    Position: Integer;
  begin
    Result := '';
    for Position := 1 to Length(Bytes) do
      Result := Result + LowerCase(IntToHex(Ord(Bytes[Position]), 2));
  end;

  procedure Go(const Method: string; const Query, Form: array of string);
  var
    Position: Integer;
  begin
    FreeAndNil(Req);
    FreeAndNil(Resp);
    Req := TPspRequest.Create;
    Resp := TPspResponse.Create;
    Req.Method := Method;
    for Position := 0 to High(Query) do
      Req.Query.Add(Query[Position]);
    for Position := 0 to High(Form) do
      Req.Form.Add(Form[Position]);
    if Sessione <> '' then
      Req.Cookies.Add(PspSessionCookie + '=' + Sessione);
    Req.PathInfo := Zona;
    FEngine.RenderController(TCtlAggiunte, Req, Resp);
    if Resp.NewSessionId <> '' then
      Sessione := Resp.NewSessionId;
  end;

  function PageWithSession(const Source: string): string;
  begin
    FreeAndNil(Req);
    FreeAndNil(Resp);
    Req := TPspRequest.Create;
    Resp := TPspResponse.Create;
    Req.Cookies.Add(PspSessionCookie + '=' + Sessione);
    FEngine.RenderSource(Source, 'test.psp', Req, Resp);
    Result := Resp.Body;
  end;

const
  ServerVars: array[0..2] of string = ('PSP_TEST_PG', 'PSP_TEST_MYSQL', 'PSP_TEST_MYSQL8');
var
  Raised: Boolean;
  Found: TSearchRec;
  Server: Integer;
begin
  Req := nil;
  Resp := nil;
  Sessione := '';
  FEngine.ViewRoot := FDir + '/viste';
  WritePage('viste/mostra.psp', '[<%= Prova.Nome %>]');
  WritePage('viste/tabella.psp', '<%= Prova.Nome %>#<%= Tabella.Render %>#<%= Tabella.Page %>/<%= Tabella.Pages %>/<%= Tabella.RowCount %>#<%= Tabella.Cell(0, ''nome'') %>');
  WritePage('viste/modulo.psp', '<%= Modulo.ErrorCount %>:<%= Modulo.Value(''nome'') %>:<%= Modulo.Error(''nome'') %>:<%= Modulo.Error(''email'') %>:' +
    '<%= Modulo.Error(''cap'') %>:<%= Modulo.Error(''sigla'') %>:<%= Modulo.Error(''conto'') %>:<%= Modulo.Error(''modo'') %>');
  try
    { --- intercettori: senza ?guardia non fanno nulla }
    Go('GET', ['fa=vista'], []);
    AssertEquals('[x]', Resp.Body);
    { After gira dopo il controller e prima della vista }
    Go('GET', ['fa=vista', 'guardia=si'], []);
    AssertEquals('[x+dopo]', Resp.Body);
    { Before che dice di no: il controller non gira, resta la risposta dell'intercettore }
    Go('GET', ['fa=vista', 'guardia=no'], []);
    AssertEquals(302, Resp.StatusCode);
    AssertEquals('/entra', Resp.Headers.Values['Location']);
    AssertEquals('', Resp.Body);
    { --- eccezioni: quella che OnError gestisce diventa la sua risposta (e After gira lo stesso) }
    Go('GET', ['fa=gestita', 'guardia=si'], []);
    AssertEquals(500, Resp.StatusCode);
    AssertEquals('[gestito: finito+dopo]', Resp.Body);
    Raised := False;
    try
      Go('GET', ['fa=rotta'], []);
    except
      on E: EPspError do
        Raised := Pos('guasto vero', E.Detail) > 0;
    end;
    AssertTrue('un''eccezione non gestita resta un errore', Raised);
    Go('GET', ['fa=sviluppo'], []);
    AssertEquals('servizio', Resp.Body);
    FEngine.DevMode := True;
    Go('GET', ['fa=sviluppo'], []);
    AssertEquals('dev', Resp.Body);
    FEngine.DevMode := False;
    { --- flash: lasciati da una richiesta, letti una volta dalla successiva }
    Go('GET', ['fa=leggi'], []);
    AssertEquals('[|]', Resp.Body);
    AssertEquals('leggere senza sessione non ne apre una', '', Sessione);
    Go('GET', ['fa=lascia'], []);
    AssertTrue(Sessione <> '');
    Go('GET', ['fa=leggi'], []);
    AssertEquals('[salvato & "fatto"|due]', Resp.Body);
    Go('GET', ['fa=leggi'], []);
    AssertEquals('[|]', Resp.Body);
    { dalle pagine: Flash e SetFlash }
    Go('GET', ['fa=lascia'], []);
    AssertEquals('salvato & "fatto"', PageWithSession('<%= Flash(''avviso'') %><% SetFlash(''dalla'', ''pagina''); %>'));
    AssertEquals('|pagina', PageWithSession('<%= Flash(''avviso'') %>|<%= Flash(''dalla'') %>'));
    AssertEquals('', PageWithSession('<%= Flash(''dalla'') %>'));
    { --- JSON }
    Go('GET', ['fa=json'], []);
    AssertEquals('application/json; charset=utf-8', Resp.ContentType);
    AssertTrue(Resp.Body, Pos('"Nome":"x"', Resp.Body) > 0);
    AssertTrue(Resp.Body, Pos('"Conto":7', Resp.Body) > 0);
    AssertTrue(Resp.Body, Pos('"Attivo":false', Resp.Body) > 0);
    Go('GET', ['fa=jsonmano'], []);
    AssertEquals('{"pezzi":3,"avviso":"Zoë \"ok\" <b>"}', Resp.Body);
    AssertEquals('null', PspJsonOf(nil));
    { --- posta dal controller }
    Go('GET', ['fa=posta'], []);
    AssertEquals('no', Resp.Body);
    ForceDirectories(FDir + '/posta');
    FEngine.Mailer.SetTarget('dir:' + FDir + '/posta');
    FEngine.Mailer.From := 'negozio@example.org';
    Go('GET', ['fa=posta'], []);
    AssertEquals('spedita', Resp.Body);
    AssertEquals(0, FindFirst(FDir + '/posta/*.eml', faAnyFile, Found));
    FindClose(Found);
    { --- file caricati dal controller }
    WritePage('tmp/CGI009', 'abc');
    ForceDirectories(FDir + '/caricati');
    FEngine.UploadDir := FDir + '/caricati';
    FreeAndNil(Req);
    FreeAndNil(Resp);
    Req := TPspRequest.Create;
    Resp := TPspResponse.Create;
    Req.Method := 'GET';
    Req.Query.Add('fa=file');
    Req.AddUpload('allegato', 'C:\Documenti\relazione (1).PDF', 'application/pdf', FDir + '/tmp/CGI009', 3);
    FEngine.RenderController(TCtlAggiunte, Req, Resp);
    AssertEquals('1|allegato|relazione__1_.PDF|application/pdf|3|salvato', Resp.Body);
    AssertTrue(FileExists(FDir + '/caricati/salvato.txt'));
    { --- file già caricati: dal controller e dalle pagine }
    Go('GET', ['fa=caricati'], []);
    AssertEquals('10', Resp.Body);
    Go('GET', ['fa=manda'], []);
    AssertEquals(FDir + '/caricati/salvato.txt', Resp.SendFilePath);
    AssertEquals('text/plain; charset=utf-8', Resp.ContentType);
    AssertEquals('1|salvato.txt', PageWithSession('<%= Server.UploadCount %>|<%= Server.UploadName(1) %>'));
    { l'ordine dell'elenco è per byte (maiuscole prima), uguale su ogni macchina qualunque sia la lingua }
    with TStringList.Create do
      try
        Text := 'x';
        SaveToFile(FDir + '/caricati/Zeta.TXT');
        SaveToFile(FDir + '/caricati/alfa.txt');
      finally
        Free;
      end;
    AssertEquals('Zeta.TXT alfa.txt salvato.txt ', PageWithSession(
      '<%! var Numero: Integer; %><% for Numero := 1 to Server.UploadCount do Write(Server.UploadName(Numero) + '' ''); %>'));
    DeleteFile(FDir + '/caricati/Zeta.TXT');
    DeleteFile(FDir + '/caricati/alfa.txt');
    Go('GET', ['fa=caricati', 'togli=1'], []);
    AssertEquals('10|10', Resp.Body);
    AssertEquals('0|0', PageWithSession('<%= Server.UploadCount %>|<% if Server.DeleteUpload(''salvato.txt'') then Write(1) else Write(0); %>'));
    AssertFalse(FileExists(FDir + '/caricati/salvato.txt'));
    { --- sessione rinnovata: identificativo nuovo, stessi valori }
    Vecchia := Sessione;
    Go('GET', ['fa=rinnova'], []);
    AssertTrue('identificativo cambiato', (Sessione <> '') and (Sessione <> Vecchia));
    AssertEquals('ada', PageWithSession('<%= Session[''chi''] %>'));
    { --- intercettore legato a un indirizzo: solo lì sotto }
    Go('GET', ['fa=vista'], []);
    AssertEquals('[x]', Resp.Body);
    Zona := '/zonale';
    Go('GET', ['fa=vista'], []);
    AssertEquals('un nome che comincia uguale non basta', '[x]', Resp.Body);
    Zona := '/zona/dentro';
    Go('GET', ['fa=vista'], []);
    AssertEquals('/fuori-dalla-zona', Resp.Headers.Values['Location']);
    Zona := '/zona';
    Go('GET', ['fa=vista'], []);
    AssertEquals(302, Resp.StatusCode);
    Zona := '';
    { --- indirizzo del visitatore dietro un proxy }
    AssertEquals('10.0.0.1', PspClientAddress('10.0.0.1', '203.0.113.7', False));
    AssertEquals('203.0.113.7', PspClientAddress('127.0.0.1', '203.0.113.7', True));
    AssertEquals('l''ultimo è quello del proxy', '2001:db8::7', PspClientAddress('127.0.0.1', '1.2.3.4, 2001:db8::7', True));
    AssertEquals('127.0.0.1', PspClientAddress('127.0.0.1', '', True));
    AssertEquals('non è un indirizzo', '127.0.0.1', PspClientAddress('127.0.0.1', '1.2.3.4, <script>', True));
    { --- indirizzo pubblico del sito: forma normale, e nient'altro che schema, host e porta }
    AssertEquals('https://negozio.example', PspPublicUrl(' HTTPS://Negozio.Example/ '));
    AssertEquals('http://127.0.0.1:8091', PspPublicUrl('http://127.0.0.1:8091'));
    for Server := 1 to 9 do
      try
        case Server of
          1: PspPublicUrl('negozio.example');
          2: PspPublicUrl('ftp://negozio.example');
          3: PspPublicUrl('https://negozio.example/negozio');
          4: PspPublicUrl('https://negozio.example:0');
          5: PspPublicUrl('https://negozio.example:99999');
          6: PspPublicUrl('https://');
          7: PspPublicUrl('https://negozio.example"><script>');
          8: PspPublicUrl('https://utente@negozio.example');
          9: PspPublicUrl('https://-negozio.example');
        end;
        Fail('indirizzo pubblico accettato: caso ' + IntToStr(Server));
      except
        on Error: EAssertionFailedError do
          raise;
        on Error: Exception do
          AssertTrue(Error.Message, Pos('indirizzo pubblico', Error.Message) = 1);
      end;
    Go('GET', ['fa=pubblico'], []);
    AssertEquals('senza opzione è vuoto', '[]', Resp.Body);
    AssertEquals('[]', PageWithSession('[<%= Server.PublicUrl %>]'));
    FEngine.PublicUrl := 'https://Negozio.example/';
    Go('GET', ['fa=pubblico'], []);
    AssertEquals('[https://negozio.example]', Resp.Body);
    AssertEquals('[https://negozio.example]', PageWithSession('[<%= Server.PublicUrl %>]'));
    FEngine.PublicUrl := '';
    { --- token monouso: 64 cifre esadecimali ogni volta diverse; l'impronta è SHA-256 (vettori di FIPS 180-4) }
    Go('GET', ['fa=token'], []);
    AssertEquals(64 + 1 + 64, Length(Resp.Body));
    AssertEquals('ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad', Copy(Resp.Body, 66, 64));
    AssertEquals('248d6a61d20638b8e5c026930c3e6039a33ce45964ff2167f6ecedd419db06c1',
      PspSha256Hex('abcdbcdecdefdefgefghfghighijhijkijkljklmklmnlmnomnopnopq'));
    AssertEquals('cdc76e5c9914fb9281a1c7e284d73e67f1809a48a497200e046d39ccc7112cd0', PspSha256Hex(StringOfChar('a', 1000000)));
    Gettone := Copy(Resp.Body, 1, 64);
    for Server := 1 to 64 do
      AssertTrue('cifra esadecimale minuscola', Gettone[Server] in ['0'..'9', 'a'..'f']);
    Go('GET', ['fa=token'], []);
    AssertTrue('due token non sono uguali', Gettone <> Copy(Resp.Body, 1, 64));
    Gettone := PageWithSession('<%= Server.RandomToken %>|<%= Server.RandomToken %>|<%= Server.TokenHash(''abc'') %>|<%= Server.TokenHash('''') %>');
    AssertEquals(64 + 1 + 64 + 1 + 64 + 1 + 64, Length(Gettone));
    AssertTrue(Copy(Gettone, 1, 64) <> Copy(Gettone, 66, 64));
    AssertEquals('ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad|e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855', Copy(Gettone, 131, 129));
    AssertEquals(PspTokenHash('abc'), Copy(Gettone, 131, 64));
    { --- limite ai tentativi: conto del server, finestra fissa, con un orologio finto }
    FEngine.RateLimiter.ClockOverride := 1000000;
    Go('GET', ['fa=limite'], []);
    AssertEquals('si', Resp.Body);
    AssertEquals('intestazione', Resp.Headers.Values['X-Prova']);
    Go('GET', ['fa=limite'], []);
    Go('GET', ['fa=limite'], []);
    AssertEquals('si', Resp.Body);
    FEngine.RateLimiter.ClockOverride := 1004000;
    Go('GET', ['fa=limite'], []);
    AssertEquals('il quarto è di troppo; mancano 6 secondi', 'no:6', Resp.Body);
    { dalle pagine è lo stesso conto; una chiave diversa conta per sé }
    AssertEquals('no|si|6', PageWithSession('<% if Server.RateLimit(''prova'', 3, 10) then Write(''si'') else Write(''no''); %>|' +
      '<% if Server.RateLimit(''altra'', 1, 10) then Write(''si'') else Write(''no''); %>|<%= Server.RateRetryAfter(''prova'') %>'));
    { scaduta la finestra si riparte }
    FEngine.RateLimiter.ClockOverride := 1010000;
    Go('GET', ['fa=limite'], []);
    AssertEquals('si', Resp.Body);
    Go('GET', ['fa=limite'], []);
    Go('GET', ['fa=limite'], []);
    Go('GET', ['fa=limite'], []);
    AssertEquals('no:10', Resp.Body);
    Go('GET', ['fa=limite', 'azzera=1'], []);
    AssertEquals('azzerato', 'si', Resp.Body);
    AssertEquals('si', PageWithSession('<% Server.RateClear(''altra''); if Server.RateLimit(''altra'', 1, 10) then Write(''si''); %>'));
    { chi inventa chiavi non fa crescere la tabella oltre il tetto }
    FEngine.RateLimiter.MaxKeys := 50;
    for Server := 1 to 500 do
      FEngine.RateLimiter.Hit('inventata-' + IntToStr(Server), 5, 60);
    AssertTrue(IntToStr(FEngine.RateLimiter.Count), FEngine.RateLimiter.Count <= 50);
    FEngine.RateLimiter.ClockOverride := 0;
    { --- parole d'ordine: vettore dell'RFC 6070, impronta e controllo dalle pagine }
    AssertEquals('4b007901b765489abead49d926f721d065a429c1', HexOf(PspPbkdf2Sha1('password', 'salt', 4096)));
    { il quarto vettore dell'RFC chiede 25 byte: qui i primi 20 }
    AssertEquals('3d2eec4fe41c849b80c8d83662c0e44a8b291a96', HexOf(PspPbkdf2Sha1('passwordPASSWORDpassword', 'saltSALTsaltSALTsaltSALTsaltSALTsalt', 4096)));
    Impronta := PageWithSession('<%= PasswordHash(''segreto ë'') %>');
    AssertTrue(Impronta, Pos('pbkdf2-sha1$' + IntToStr(PspPasswordRounds) + '$', Impronta) = 1);
    AssertTrue('sale casuale', Impronta <> PspPasswordHash('segreto ë'));
    AssertTrue(PspPasswordCheck('segreto ë', Impronta));
    AssertFalse(PspPasswordCheck('Segreto ë', Impronta));
    AssertFalse(PspPasswordCheck('segreto ë', 'pbkdf2-sha1$0$00$00'));
    AssertFalse(PspPasswordCheck('segreto ë', 'non è un''impronta'));
    AssertFalse(PspPasswordCheck('', Impronta));
    AssertEquals('si|no', PageWithSession('<%! var I: string; %><% I := PasswordHash(''abc''); if PasswordCheck(''abc'', I) then Write(''si''); %>|<% if PasswordCheck(''abd'', I) then Write(''si'') else Write(''no''); %>'));
    { --- modulo: valori, controlli, errori nella vista }
    Go('POST', [], ['nome= Ada ', 'email=ada@example.com', 'cap=20100', 'sigla=mi', 'conto=12', 'attivo=on', 'modo=carta']);
    AssertEquals('ok Ada 12 1', Resp.Body);
    AssertEquals('Ada', PageWithSession('<%= Session[''m_nome''] %>'));
    Go('POST', [], ['nome=', 'email=sbagliata', 'cap=2010x', 'sigla=m1', 'conto=dodici', 'modo=baratto']);
    AssertEquals('6::Scrivi il nome.:Email non valida.:Cinque cifre.:Due lettere.:Scrivi un numero.:Scegli.', Resp.Body);
    { i controlli sul formato lasciano passare il vuoto; resta il primo errore del campo }
    Go('POST', [], ['nome=Beatrice', 'modo=bonifico']);
    AssertEquals('1:Beatrice:Troppo lungo.:::::', Resp.Body);
    { --- tabella }
    Go('GET', ['fa=tabella'], []);
    AssertTrue(Resp.Body, Pos('nome|0|0|10#<table class="tabella">', Resp.Body) = 1);
    AssertTrue('colonna in vigore: un clic inverte', Pos('<th scope="col" aria-sort="ascending"><a href="/listino?c=cucina&amp;o=nome&amp;d=giu">Nome ▲</a></th>', Resp.Body) > 0);
    AssertTrue(Pos('<th scope="col" class="numero"><a href="/listino?c=cucina&amp;o=prezzo">Prezzo</a></th>', Resp.Body) > 0);
    AssertTrue('colonna non ordinabile senza collegamento', Pos('<th scope="col">Azioni</th>', Resp.Body) > 0);
    AssertTrue('testo protetto, HTML lasciato', Pos('<tr><td>Pane &amp; &lt;burro&gt;</td><td class="numero"><b>3,00</b></td><td></td></tr>', Resp.Body) > 0);
    AssertTrue(Pos('<a rel="next" href="/listino?c=cucina&amp;o=nome&amp;p=2">Avanti ›</a>', Resp.Body) > 0);
    AssertTrue(Pos('#1/5/1#Pane &amp; &lt;burro&gt;', Resp.Body) > 0);
    Go('GET', ['fa=tabella', 'o=prezzo', 'd=giu', 'p=3'], []);
    AssertTrue(Resp.Body, Pos('prezzo|1|20|10#', Resp.Body) = 1);
    AssertTrue(Pos('aria-sort="descending"><a href="/listino?c=cucina&amp;o=prezzo">Prezzo ▼</a>', Resp.Body) > 0);
    AssertTrue(Pos('<a class="qui" aria-current="page" href="/listino?c=cucina&amp;o=prezzo&amp;d=giu&amp;p=3">3</a>', Resp.Body) > 0);
    { ciò che arriva dal visitatore non diventa mai un nome di colonna }
    Go('GET', ['fa=tabella', 'o=azioni', 'p=-4'], []);
    AssertTrue(Resp.Body, Pos('nome|0|0|10#', Resp.Body) = 1);
    Go('GET', ['fa=tabella', 'o=nome; drop table', 'p=abc'], []);
    AssertTrue(Resp.Body, Pos('nome|0|0|10#', Resp.Body) = 1);
    { --- DAO: transazione confermata, unicità violata, annullata; riga → oggetto }
    FEngine.Databases.Add('prova', FDir + '/prova.sqlite');
    Go('GET', ['fa=dao'], []);
    AssertEquals('ok,doppia,annullata,1,errore dei dati,uno|250|1.5|1', StringReplace(Resp.Body, ',5|', '.5|', []));
    { lo stesso su PostgreSQL, MariaDB e MySQL, se i server di prova sono dati }
    for Server := 0 to High(ServerVars) do
      if GetEnvironmentVariable(ServerVars[Server]) <> '' then
      begin
        FEngine.Databases.Add('d' + IntToStr(Server), GetEnvironmentVariable(ServerVars[Server]));
        Go('GET', ['fa=daoserver', 'b=d' + IntToStr(Server)], []);
        AssertEquals(ServerVars[Server], 'ok,doppia,annullata,1,errore dei dati', Resp.Body);
      end;
    AssertTrue(PspIsDuplicateKey('Duplicate entry 7 for key nome'));
    AssertFalse(PspIsDuplicateKey('no such table: cose'));
  finally
    FEngine.ViewRoot := '';
    Req.Free;
    Resp.Free;
  end;
end;

procedure TEngineTest.ControllerThenView;
var
  Req: TPspRequest;
  Resp: TPspResponse;
  Params: TStringList;
  Target, Full, Mime, Token, Seed: string;
  Ctl: TPspControllerClass;

  procedure Go(const Fa: string);
  begin
    FreeAndNil(Req);
    FreeAndNil(Resp);
    Req := TPspRequest.Create;
    Resp := TPspResponse.Create;
    Req.Query.Add('fa=' + Fa);
    Req.Query.Add('id=5');
    FEngine.RenderController(TCtlProva, Req, Resp);
  end;

  function Fails(const Fa, Expected: string): Boolean;
  begin
    Result := False;
    try
      Go(Fa);
    except
      on E: EPspError do
        Result := (E.FileName = 'TCtlProva') and (Pos(Expected, E.Detail) > 0);
    end;
  end;

begin
  Req := nil;
  Resp := nil;
  FEngine.IncludeRoot := FDir + '/sito';
  WritePage('segreto.psp', 'SEGRETO');
  WritePage('sito/_viste/mostra.psp', '[<%= Prova.Nome %>|<%= Prova.Conto %>|<%= Session[''visto''] %>]');
  Params := TStringList.Create;
  try
    { gli indirizzi dei controller: registrati dal programma, restano dopo il codice d'avvio }
    AssertTrue(FEngine.MatchRoute('/ctl/5', Target, Ctl, Params));
    AssertTrue(Ctl = TCtlProva);
    AssertEquals('5', Params.Values['id']);
    AssertTrue('la radice', FEngine.MatchRoute('/', Target, Ctl, Params) and (Ctl = TCtlProva));
    AssertEquals(0, FEngine.RouteCount);
    WritePage('sito/global.psp', '');
    FEngine.RenderStartup(FDir + '/sito/global.psp');
    AssertTrue(FEngine.MatchRoute('/ctl/5', Target, Ctl, Params) and (Ctl = TCtlProva));
    { le viste non si richiedono: solo un controller le mostra }
    AssertTrue(PspResolve(FDir + '/sito', '/_viste/mostra.psp', Full, Mime) = pkNone);
    { il controller riempie l'oggetto e la sessione, la vista li mostra }
    Go('vista');
    AssertEquals('[da 5|7|si]', Resp.Body);
    AssertEquals(200, Resp.StatusCode);
    AssertEquals(32, Length(Resp.NewSessionId));
    Go('manca');
    AssertEquals(404, Resp.StatusCode);
    AssertEquals('[|0|]', Resp.Body);
    { senza vista: reindirizzamento, oppure ciò che il controller ha scritto }
    Go('via');
    AssertEquals(302, Resp.StatusCode);
    AssertEquals('/altrove', Resp.Headers.Values['Location']);
    AssertEquals('', Resp.Body);
    Go('sempre');
    AssertEquals(301, Resp.StatusCode);
    Go('json');
    AssertEquals('{"ok":true}', Resp.Body);
    AssertEquals('application/json', Resp.ContentType);
    { il token dei moduli è lo stesso delle pagine }
    Go('token');
    Token := Resp.Body;
    Seed := Resp.Cookies.Values[PspCsrfCookie];
    AssertEquals(40, Length(Token));
    Go('post');
    AssertEquals('no', Resp.Body);
    FreeAndNil(Req);
    FreeAndNil(Resp);
    Req := TPspRequest.Create;
    Resp := TPspResponse.Create;
    Req.Method := 'POST';
    Req.Query.Add('fa=post');
    Req.Cookies.Add(PspCsrfCookie + '=' + Seed);
    Req.Form.Add('token=' + Token);
    FEngine.RenderController(TCtlProva, Req, Resp);
    AssertEquals('si', Resp.Body);
    { errori: del controller, della vista che manca o sta fuori dal sito, di un oggetto ignoto }
    AssertTrue(Fails('rotto', 'guasto'));
    AssertTrue(Fails('nonvista', 'la vista non esiste'));
    AssertTrue(Fails('fuori', 'la vista non esiste'));
    AssertTrue(Fails('ignoto', 'NonRegistrato'));
    { un errore nella vista è della vista, con la sua riga }
    WritePage('sito/_viste/mostra.psp', 'a'#10'<% Prova.Rompi; %>');
    try
      Go('vista');
      Fail('attesa un''eccezione');
    except
      on E: EPspError do
      begin
        AssertEquals(FDir + '/sito/_viste/mostra.psp', E.FileName);
        AssertEquals(2, E.Line);
      end;
    end;
  finally
    Params.Free;
    Req.Free;
    Resp.Free;
  end;
end;

procedure TEngineTest.BeanSeesRequestAndDb;
var
  Req: TPspRequest;
  Resp: TPspResponse;
begin
  Req := TPspRequest.Create;
  Resp := TPspResponse.Create;
  try
    Req.Method := 'POST';
    Req.Query.Add('x=dalla query');
    Req.Form.Add('x=dal modulo');
    Req.Cookies.Add('x=dal cookie');
    FEngine.RenderSource('<%= Prova.DaRichiesta(''x'') %>', 'test.psp', Req, Resp);
    AssertEquals('dalla query|dal modulo|dal cookie|POST', Resp.Body);
  finally
    Req.Free;
    Resp.Free;
  end;
  { l'oggetto usa le basi di dati del server senza disturbare l'istruzione in corso della pagina }
  FEngine.Databases.Add('prova', FDir + '/prova.sqlite');
  Render('<% DB.Prepare(''prova'', ''create table t (n integer)''); DB.Execute; ' +
    'DB.Prepare(''prova'', ''insert into t values (1), (2), (3), (4)''); DB.Execute; %>');
  AssertEquals('1:4 2:3 3:2 4:1 ',
    Render('<% DB.Prepare(''prova'', ''select n from t order by n''); ' +
      'while not DB.EOF do begin Write(DB.Field(''n'')); Write('':''); Write(Prova.ContaRighe(''prova'', DB.FieldInt(''n''))); Write('' ''); DB.Next; end; %>'));
  { una base sconosciuta è un errore della pagina }
  ExpectError('<% Prova.ContaRighe(''nessuna'', 1); %>', pekRuntime, 1, 4);
end;

var
  App: TTestRunner;
begin
  DefaultFormatSettings.DecimalSeparator := '.';
  PspBeans.AddClass(TRigaP, TypeInfo(IRigaP));
  PspBeans.Add('Prova', TProva, TypeInfo(IProva));
  PspBeans.AddShared('Unica', TProva.Create, TypeInfo(IProva));
  PspBeans.AddController('/ctl/{id}', TCtlProva);
  PspBeans.AddController('/', TCtlProva);
  PspBeans.Add('Modulo', TPspForm, TypeInfo(IPspForm));
  PspBeans.Add('Tabella', TPspTable, TypeInfo(IPspTable));
  PspBeans.AddInterceptor(TGuardiaProva);
  PspBeans.AddInterceptorFor('/zona', TGuardiaZona);
  RegisterTest(TTranslateTest);
  RegisterTest(TPathsTest);
  RegisterTest(TEngineTest);
  App := TTestRunner.Create(nil);
  try
    App.Initialize;
    App.Run;
  finally
    App.Free;
  end;
end.
