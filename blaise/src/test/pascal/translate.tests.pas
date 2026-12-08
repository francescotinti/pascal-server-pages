{ I test del traduttore delle pagine: i quattro della versione per Free Pascal
  (tests/psptests.pas, TTranslateTest) più blocchi, inclusioni e posizioni. }
unit Translate.Tests;

interface

uses
  blaise.testing, SysUtils, psptranslate;

type
  { File inclusi finti: «parte.inc», «ciclo.inc» che include se stesso, «testa.inc» come prelude. }
  TFakeLoader = class(IPspIncludeLoader)
  public
    function LoadInclude(const FromFile, Spec: string; IsVirtual: Boolean;
      out FileName, Content: string): Boolean;
  end;

  TTranslateTests = class(TTestCase)
  published
    procedure HtmlOnly;
    procedure QuotesAndControlChars;
    procedure UnterminatedBlock;
    procedure EmptyExpression;
    procedure CodeExpressionAndDeclarationBlocks;
    procedure PositionsGoBackToThePage;
    procedure IncludeIsTranslatedInPlace;
    procedure IncludeWithoutLoaderStaysText;
    procedure MissingMalformedAndCyclicIncludes;
    procedure PreludeComesFirst;
    procedure LongLinesAreSplitOnCharacterBoundaries;
    procedure HtmlEncode;
  end;

implementation

function TFakeLoader.LoadInclude(const FromFile, Spec: string; IsVirtual: Boolean;
  out FileName, Content: string): Boolean;
begin
  FileName := Spec;
  Content := '';
  Result := True;
  if Spec = 'parte.inc' then
    Content := '<b><%= Nome %></b>'
  else if Spec = 'ciclo.inc' then
    Content := 'x<!--#include file="ciclo.inc"-->'
  else if Spec = '/testa.inc' then
    Content := '<%! var Comune: string; %><% Comune := ''c''; %>'
  else
    Result := False;
end;

procedure TTranslateTests.HtmlOnly;
var
  Translation: TPspTranslation;
begin
  Translation := PspTranslateText('<p>ciao</p>');
  AssertEquals('begin' + #10 + 'Write(''<p>ciao</p>'');' + #10 + 'end.' + #10, Translation.Script);
  AssertEquals(3, Translation.Map.Count);
end;

procedure TTranslateTests.QuotesAndControlChars;
var
  Translation: TPspTranslation;
begin
  Translation := PspTranslateText('l''a' + #9 + 'b' + #13 + #10 + 'c');
  AssertEquals('begin' + #10 + 'Write(''l''''a''#9''b''#13#10);' + #10 + 'Write(''c'');' + #10 + 'end.' + #10,
    Translation.Script);
  AssertEquals(1, Translation.Map[1].PageLine);
  AssertEquals(2, Translation.Map[2].PageLine);
end;

procedure TTranslateTests.UnterminatedBlock;
var
  Raised: Boolean;
begin
  Raised := False;
  try
    PspTranslateText('<p>' + #10 + '  <% x := 1;');
  except
    on E: EPspError do
    begin
      Raised := True;
      AssertEquals(2, E.Line);
      AssertEquals(3, E.Col);
      AssertTrue(E.Kind = pekTranslate);
    end;
  end;
  AssertTrue('atteso EPspError', Raised);
end;

procedure TTranslateTests.EmptyExpression;
var
  Raised: Boolean;
begin
  Raised := False;
  try
    PspTranslateText('a<%=  %>b');
  except
    on E: EPspError do
    begin
      Raised := True;
      AssertEquals(2, E.Col);
    end;
  end;
  AssertTrue('atteso EPspError', Raised);
end;

procedure TTranslateTests.CodeExpressionAndDeclarationBlocks;
var
  Translation: TPspTranslation;
begin
  Translation := PspTranslateText('<%! var N: Integer; %>a<% N := 2; %>b<%= N %>c');
  AssertEquals(' var N: Integer; ' + #10 + 'begin' + #10 + 'Write(''a'');' + #10 + ' N := 2; ' + #10 +
    'Write(''b'');' + #10 + 'Write( N ' + #10 + ');' + #10 + 'Write(''c'');' + #10 + 'end.' + #10,
    Translation.Script);
end;

procedure TTranslateTests.PositionsGoBackToThePage;
var
  Translation: TPspTranslation;
  FileIndex, PageLine, PageCol: Int;
begin
  { riga 2 della pagina, il codice comincia alla colonna 6 }
  Translation := PspTranslateText('uno' + #10 + 'ab <% Sbagliato; %>');
  { riga 4 del testo prodotto (dopo begin e due Write): « Sbagliato; », la S è alla colonna 2 }
  Translation.MapPosition(4, 2, FileIndex, PageLine, PageCol);
  AssertEquals(0, FileIndex);
  AssertEquals(2, PageLine);
  AssertEquals(7, PageCol);
  { in <%= %> davanti c'è «Write(»: la colonna torna comunque a quella della pagina }
  Translation := PspTranslateText('<%= Nome %>');
  Translation.MapPosition(2, 8, FileIndex, PageLine, PageCol);
  AssertEquals(1, PageLine);
  AssertEquals(5, PageCol);
  Translation.MapPosition(99, 1, FileIndex, PageLine, PageCol);
  AssertEquals(0, PageLine);
end;

procedure TTranslateTests.IncludeIsTranslatedInPlace;
var
  Translation: TPspTranslation;
  FileIndex, PageLine, PageCol: Int;
begin
  Translation := PspTranslatePage('a<!--#include file="parte.inc"-->z', 'pagina.psp', '', TFakeLoader.Create());
  AssertEquals('begin' + #10 + 'Write(''a'');' + #10 + 'Write(''<b>'');' + #10 + 'Write( Nome ' + #10 + ');' + #10 +
    'Write(''</b>'');' + #10 + 'Write(''z'');' + #10 + 'end.' + #10, Translation.Script);
  AssertEquals(2, Translation.Files.Count);
  AssertEquals('pagina.psp', Translation.Files[0]);
  AssertEquals('parte.inc', Translation.Files[1]);
  { la riga dell'espressione viene dal file incluso }
  Translation.MapPosition(4, 8, FileIndex, PageLine, PageCol);
  AssertEquals(1, FileIndex);
  AssertEquals(1, PageLine);
end;

procedure TTranslateTests.IncludeWithoutLoaderStaysText;
var
  Translation: TPspTranslation;
begin
  Translation := PspTranslateText('<!--#include file="parte.inc"-->');
  AssertEquals('begin' + #10 + 'Write(''<!--#include file="parte.inc"-->'');' + #10 + 'end.' + #10, Translation.Script);
end;

procedure TTranslateTests.MissingMalformedAndCyclicIncludes;
var
  Messages: string;
begin
  Messages := '';
  try
    PspTranslatePage('<!--#include file="manca.inc"-->', 'p.psp', '', TFakeLoader.Create());
  except
    on E: EPspError do Messages := Messages + '[' + E.Detail + ']';
  end;
  try
    PspTranslatePage('<!--#include file=parte.inc-->', 'p.psp', '', TFakeLoader.Create());
  except
    on E: EPspError do Messages := Messages + '[' + E.Detail + ']';
  end;
  try
    PspTranslatePage('<!--#include file="ciclo.inc"-->', 'p.psp', '', TFakeLoader.Create());
  except
    on E: EPspError do Messages := Messages + '[' + E.FileName + ': ' + E.Detail + ']';
  end;
  AssertEquals('[file incluso non trovato o non ammesso: manca.inc]' +
    '[direttiva di inclusione non valida: attesa <!--#include file="..."--> o virtual="..."]' +
    '[ciclo.inc: inclusione ciclica: ciclo.inc]', Messages);
  { un commento qualsiasi, o «#includere», non è una direttiva }
  AssertEquals('begin' + #10 + 'Write(''<!-- nota --><!--#includere x-->'');' + #10 + 'end.' + #10,
    PspTranslatePage('<!-- nota --><!--#includere x-->', 'p.psp', '', TFakeLoader.Create()).Script);
end;

procedure TTranslateTests.PreludeComesFirst;
var
  Translation: TPspTranslation;
begin
  Translation := PspTranslatePage('<%= Comune %>', 'p.psp', '/testa.inc', TFakeLoader.Create());
  AssertEquals(' var Comune: string; ' + #10 + 'begin' + #10 + ' Comune := ''c''; ' + #10 + 'Write( Comune ' + #10 +
    ');' + #10 + 'end.' + #10, Translation.Script);
  AssertEquals('/testa.inc', Translation.Files[1]);
end;

procedure TTranslateTests.LongLinesAreSplitOnCharacterBoundaries;
var
  Translation: TPspTranslation;
  Source: string;
  Index: Int;
begin
  { 199 lettere e poi «è» (due byte): il taglio a 200 cadrebbe a metà del carattere }
  Source := '';
  for Index := 1 to 199 do
    Source := Source + 'a';
  Source := Source + 'è' + 'coda';
  Translation := PspTranslateText(Source);
  AssertEquals(4, Translation.Map.Count);
  AssertTrue('la è resta intera nel primo pezzo', Pos('aè'');', Translation.Script) > 0);
  AssertTrue(Pos('Write(''coda'');', Translation.Script) > 0);
end;

procedure TTranslateTests.HtmlEncode;
begin
  AssertEquals('&lt;a href=&quot;x&quot;&gt;Tom &amp; l&#39;altro è qui&lt;/a&gt;',
    PspHtmlEncode('<a href="x">Tom & l''altro è qui</a>'));
  AssertEquals('', PspHtmlEncode(''));
end;

initialization
  RegisterTest(TTranslateTests);

end.
