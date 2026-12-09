{ Gli stessi casi dei test per Free Pascal (tests/psptests.pas, TPathsTest). }
unit Paths.Tests;

interface

uses
  blaise.testing, SysUtils, StrUtils, Streams, IO.Files, psppaths;

type
  TPathsTests = class(TTestCase)
  private
    FRoot, FOutside: string;
    procedure Put(const FileName: string);
    function Kind(const PathInfo: string): TPspPathKind;
  protected
    procedure SetUp; override;
    procedure TearDown; override;
  published
    procedure RealPath;
    procedure PagesAndStatics;
    procedure DirectoryServesIndex;
    procedure UnknownExtensionsAreNotServed;
    procedure HiddenFilesAreNotServed;
    procedure TraversalIsRefused;
    procedure SymlinksOutsideRootAreRefused;
    procedure GlobalPageIsNeverServed;
    procedure ReadsWholeFiles;
  end;

implementation

procedure TPathsTests.Put(const FileName: string);
var
  Output: TFileOutputStream;
  Content: string;
begin
  ForceDirectories(ExtractFileDir(FileName));
  Content := 'x';
  Output := TFileOutputStream.Create(FileName);
  Output.Write(Pointer(Content), 1);
  Output.Close();
end;

procedure TPathsTests.SetUp;
var
  Base: string;
begin
  Base := ExcludeTrailingPathDelimiter(GetTempDir()) + '/psppaths-' + IntToStr(GetProcessID());
  ForceDirectories(Base + '/root');
  ForceDirectories(Base + '/outside');
  FRoot := PspRealPath(Base + '/root');
  FOutside := PspRealPath(Base + '/outside');
  Put(FRoot + '/index.psp');
  Put(FRoot + '/a.psp');
  Put(FRoot + '/stile.css');
  Put(FRoot + '/img/Logo.PNG');
  Put(FRoot + '/sub/index.psp');
  Put(FRoot + '/vuota/leggimi.txt');
  Put(FRoot + '/parte.inc');
  Put(FRoot + '/sorgente.pas');
  Put(FRoot + '/dati.sqlite');
  Put(FRoot + '/senzaestensione');
  Put(FRoot + '/.env');
  Put(FRoot + '/.git/config');
  Put(FRoot + '/sub/.nascosto.css');
  Put(FRoot + '/_viste/pagina.psp');
  Put(FRoot + '/global.psp');
  Put(FRoot + '/before.psp');
  Put(FRoot + '/sub/global.psp');
  Put(FOutside + '/segreto.css');
  Put(FOutside + '/pagina.psp');
  CreateSymlink(FOutside + '/segreto.css', FRoot + '/link.css');
  CreateSymlink(FOutside + '/pagina.psp', FRoot + '/link.psp');
  CreateSymlink(FOutside, FRoot + '/fuori');
  CreateSymlink(FRoot + '/stile.css', FRoot + '/dentro.css');
  CreateSymlink('stile.css', FRoot + '/relativo.css');
  CreateSymlink(FRoot + '/.env', FRoot + '/env.txt');
  CreateSymlink('giro2.css', FRoot + '/giro1.css');
  CreateSymlink('giro1.css', FRoot + '/giro2.css');
end;

procedure TPathsTests.TearDown;
begin
  DeleteTree(ExtractFileDir(FRoot));
end;

function TPathsTests.Kind(const PathInfo: string): TPspPathKind;
var
  Full, Mime: string;
begin
  Result := PspResolve(FRoot, PathInfo, Full, Mime);
  if Result <> pkNone then
    AssertTrue(PathInfo + ' -> ' + Full, PspIsUnder(FRoot, Full));
end;

procedure TPathsTests.RealPath;
begin
  AssertEquals(FRoot + '/stile.css', PspRealPath(FRoot + '/sub/../stile.css'));
  AssertEquals(FRoot + '/stile.css', PspRealPath(FRoot + '/./sub//../dentro.css'));
  AssertEquals(FRoot + '/stile.css', PspRealPath(FRoot + '/relativo.css'));
  AssertEquals(FOutside + '/segreto.css', PspRealPath(FRoot + '/fuori/segreto.css'));
  AssertEquals('', PspRealPath(FRoot + '/manca'));
  AssertEquals('un file non è una cartella', '', PspRealPath(FRoot + '/stile.css/altro'));
  AssertEquals('collegamenti in cerchio', '', PspRealPath(FRoot + '/giro1.css'));
  AssertEquals('/', PspRealPath('/'));
  AssertEquals('', PspRealPath(''));
end;

procedure TPathsTests.PagesAndStatics;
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

procedure TPathsTests.DirectoryServesIndex;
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

procedure TPathsTests.UnknownExtensionsAreNotServed;
begin
  AssertTrue(Kind('/parte.inc') = pkNone);
  AssertTrue(Kind('/sorgente.pas') = pkNone);
  AssertTrue(Kind('/dati.sqlite') = pkNone);
  AssertTrue(Kind('/senzaestensione') = pkNone);
  AssertTrue('una pagina con estensione maiuscola non è né pagina né statico', Kind('/a.PSP') = pkNone);
end;

procedure TPathsTests.HiddenFilesAreNotServed;
begin
  AssertTrue(Kind('/.env') = pkNone);
  AssertTrue(Kind('/.git/config') = pkNone);
  AssertTrue(Kind('/sub/.nascosto.css') = pkNone);
  AssertTrue('cartella privata del sito', Kind('/_viste/pagina.psp') = pkNone);
  AssertTrue('collegamento interno verso un file nascosto', Kind('/env.txt') = pkNone);
end;

procedure TPathsTests.TraversalIsRefused;
begin
  AssertTrue(Kind('/../outside/segreto.css') = pkNone);
  AssertTrue(Kind('/sub/../../outside/segreto.css') = pkNone);
  AssertTrue(Kind('/sub/../stile.css') = pkNone);
  AssertTrue(Kind('/./stile.css') = pkNone);
  AssertTrue(Kind('/stile.css' + #0 + '.psp') = pkNone);
  AssertTrue(Kind('/sub\..\stile.css') = pkNone);
  AssertTrue(Kind('//etc/passwd') = pkNone);
end;

procedure TPathsTests.SymlinksOutsideRootAreRefused;
begin
  AssertTrue(Kind('/link.css') = pkNone);
  AssertTrue(Kind('/link.psp') = pkNone);
  AssertTrue(Kind('/fuori/segreto.css') = pkNone);
  AssertTrue(Kind('/fuori/pagina.psp') = pkNone);
  AssertTrue('collegamento che resta dentro la radice', Kind('/dentro.css') = pkStatic);
  AssertTrue('collegamento relativo dentro la radice', Kind('/relativo.css') = pkStatic);
  AssertTrue('collegamenti in cerchio', Kind('/giro1.css') = pkNone);
end;

procedure TPathsTests.GlobalPageIsNeverServed;
begin
  AssertTrue(Kind('/global.psp') = pkNone);
  AssertTrue(Kind('/before.psp') = pkNone);
  AssertTrue('solo quello della radice è speciale', Kind('/sub/global.psp') = pkPage);
end;

{ PspReadFile sta al posto di ReadFile del compilatore: stesso contenuto, anche oltre il pezzo
  che legge per volta e con byte qualsiasi; '' per ciò che non si apre. }
procedure TPathsTests.ReadsWholeFiles;
var
  Output: TFileOutputStream;
  Builder: TStringBuilder;
  Content, FileName: string;
  Position: Int;
begin
  Builder := TStringBuilder.Create();
  for Position := 0 to 149999 do
    Builder.AppendByte(Position mod 251);
  Content := Builder.ToString();
  FileName := FRoot + '/grande.bin';
  Output := TFileOutputStream.Create(FileName);
  Output.Write(Pointer(Content), Length(Content));
  Output.Close();
  AssertEquals(150000, Length(PspReadFile(FileName)));
  AssertTrue('stesso contenuto', PspReadFile(FileName) = Content);
  AssertEquals('x', PspReadFile(FRoot + '/stile.css'));
  AssertEquals('', PspReadFile(FRoot + '/non-esiste.css'));
  AssertEquals('', PspReadFile(FRoot + '/sub'));
end;

initialization
  RegisterTest(TPathsTests);

end.
