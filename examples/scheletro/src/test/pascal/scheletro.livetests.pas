{ Il sito su una base nuova, dall'elenco vuoto all'appunto tolto. Il programma è quello appena
  compilato (target/scheletro, accanto a questo), le pagine sono quelle della cartella del sito. }
unit scheletro.livetests;

interface

uses
  blaise.testing, SysUtils, testclient, testclient.http, testclient.browser, testclient.site;

type
  TNotesLiveTests = class(TLiveTestCase)
  published
    procedure FromTheEmptyListToTheDeletedNote;
  end;

implementation

procedure TNotesLiveTests.FromTheEmptyListToTheDeletedNote;
var
  SiteFolder: string;
  Site: TTestSite;
  Browser: TTestBrowser;
  Page: TTestResponse;
begin
  SiteFolder := ExtractFileDir(ProgramFolder());
  Site := Self.NewSite(ProgramFolder() + '/scheletro');
  Site.Option('--root=' + SiteFolder + '/www');
  Site.Option('--views=' + SiteFolder + '/views');
  Site.Option('--context=' + SiteFolder + '/context.xml');
  Site.Option('--db=scheletro=' + Self.NewFolder('base') + '/base.sqlite');
  Site.Option('--quiet');
  Self.StartSite(Site, '/stile.css');
  Browser := Self.NewBrowser(Site);

  Self.Check('home: elenco vuoto');
  Page := Browser.Get('/').ExpectText('Ancora nessun appunto');

  Self.Check('home: le intestazioni di sicurezza, con la politica dei contenuti del file del sito');
  Page.ExpectHeader('Content-Security-Policy', 'default-src ''self''; base-uri ''self''; form-action ''self''; frame-ancestors ''none''')
    .ExpectHeader('X-Frame-Options', 'DENY').ExpectHeader('Referrer-Policy', 'strict-origin-when-cross-origin');

  Self.Check('modulo senza token: 403');
  Browser.Post('/', ['titolo=Intruso']).ExpectStatus(403);

  { da qui i moduli partono col token letto dalla pagina, come li manda un browser }
  Browser.Token := Page.FormToken();

  Self.Check('titolo mancante: rifiutato, il testo resta nel modulo');
  Browser.Post('/', ['titolo=', 'testo=da non perdere']).ExpectStatus(200).ExpectText('Scrivi un titolo')
    .ExpectText('da non perdere');

  Self.Check('appunto salvato: si va alla sua pagina');
  Browser.Post('/', ['titolo=Latte & <pane>', 'testo=Domani mattina']).ExpectRedirect(302, '/nota/1');

  Self.Check('pagina dell appunto: avviso una volta, testo protetto');
  Browser.Get('/nota/1').ExpectText('Appunto salvato').ExpectText('Latte &amp; &lt;pane&gt;')
    .ExpectText('Domani mattina');
  Browser.Get('/nota/1').ExpectNoText('Appunto salvato');

  Self.Check('home: l appunto è in elenco');
  Browser.Get('/').ExpectText('href="nota/1">Latte &amp; &lt;pane&gt;</a>');

  Self.Check('appunto che non c è: 404 con la sua pagina');
  Browser.Get('/nota/99').ExpectStatus(404).ExpectText('Pagina non trovata');

  Self.Check('le viste non si possono chiedere');
  Browser.Get('/home.psp').ExpectStatus(404);
  Browser.Get('/global.psp').ExpectStatus(404);
  Browser.Get('/stile.css').ExpectStatus(200);

  Self.Check('appunto tolto');
  Browser.Press('/nota/1').ExpectRedirect(302, '/');
  Browser.Get('/').ExpectText('Appunto tolto');
  Browser.Get('/nota/1').ExpectStatus(404);

  Self.Done();
end;

initialization
  SetWorkRoot(GetEnvironmentVariable('HOME') + '/.cache/psp/scheletro');
  RegisterTest(TNotesLiveTests);

end.
