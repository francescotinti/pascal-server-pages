{ La pagina e il controller del sito vuoto. Il programma è quello appena compilato (target/starter,
  accanto a questo), le pagine sono quelle della cartella del sito. }
unit starter.livetests;

interface

uses
  blaise.testing, SysUtils, testclient, testclient.http, testclient.browser, testclient.site;

type
  TStarterLiveTests = class(TLiveTestCase)
  published
    procedure ThePageAndTheController;
  end;

implementation

procedure TStarterLiveTests.ThePageAndTheController;
var
  SiteFolder: string;
  Site: TTestSite;
  Browser: TTestBrowser;
begin
  SiteFolder := ExtractFileDir(ProgramFolder());
  Site := Self.NewSite(ProgramFolder() + '/starter');
  Site.Option('--root=' + SiteFolder + '/www');
  Site.Option('--context=' + SiteFolder + '/context.xml');
  Site.Option('--quiet');
  Self.StartSite(Site, '/');
  Browser := Self.NewBrowser(Site);

  Self.Check('la pagina: saluta il mondo');
  Browser.Get('/').ExpectStatus(200).ExpectText('<h1>Hello World!</h1>');

  Self.Check('la pagina: saluta chi è nominato, e ciò che arriva da fuori è protetto');
  Browser.Get('/?name=Amy').ExpectText('<h1>Hello Amy!</h1>');
  Browser.Get('/?name=%3Cb%3E').ExpectText('Hello &lt;b&gt;!').ExpectNoText('<b>!');

  Self.Check('il controller: saluta il mondo, in testo semplice');
  Browser.Get('/hello').ExpectStatus(200).ExpectHeader('Content-Type', 'text/plain; charset=utf-8')
    .ExpectBody('Hello World!');

  Self.Check('il controller: saluta chi è nominato');
  Browser.Get('/hello?name=Amy').ExpectBody('Hello Amy!');

  Self.Check('un indirizzo che non c è: 404');
  Browser.Get('/nothing').ExpectStatus(404);

  Self.Done();
end;

initialization
  SetWorkRoot(GetEnvironmentVariable('HOME') + '/.cache/psp/starter');
  RegisterTest(TStarterLiveTests);

end.
