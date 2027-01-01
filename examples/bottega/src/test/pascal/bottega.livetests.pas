{ La bottega dal vivo, su una base nuova: il negozio (catalogo, azioni, errori in un punto solo,
  carrello, visti di recente, listino, checkout, ordine e conferma per posta), poi l'area riservata
  (accesso, secondo fattore, ordini, prodotti e foto, categorie, utenti e ruoli, registro, logger,
  errori), i riavvii (ripristino dell'amministratore, sitemap, recupero della parola, fornitore
  esterno), le migrazioni, le regole sui file della radice, l'API REST coi token e la posta attraverso
  un relay. Il programma è quello appena compilato (target/bottega, accanto a questo). È una storia
  sola: ogni parte parte da ciò che ha lasciato quella prima (il carrello, l'ordine, gli utenti).
  Servono python3 (tools/codice.py, fornitore_finto.py, relay_finto.py) e i certificati di prova di
  mailkit. }
unit bottega.livetests;

interface

uses
  blaise.testing, SysUtils, StrUtils, Generics.Collections, IO.Files, Encoding.Base64, Xml.Parser, basedb.target, basedb.connection, pspdb,
  testclient, testclient.http, testclient.browser, testclient.site, testclient.text;

type
  TBottegaLiveTests = class(TLiveTestCase)
  private
    FSiteFolder, FDataFolder: string;
    FSite: TTestSite;
    FStatusPort: Int;
    FVisitor, FOtherVisitor: TTestBrowser;
    FHome, FProductPage: TTestResponse;
    FThanksPath, FOrderCode, FToolsFolder, FTotpBase, FRefusal, FReturn, FProviderAddress, FMailOutput, FNewestLetter: string;
    FLast, FGateLast: TTestResponse;
    FProviderBrowser, FGateBrowser: TTestBrowser;
    FSeenLetters: TList<string>;
    function Go(Browser: TTestBrowser; const Path: string): string;
    function Submit(Browser: TTestBrowser; const Path: string; const Pairs: array of string): string;
    function Leave(Browser: TTestBrowser): string;
    procedure FreshToken(Browser: TTestBrowser; const Path: string);
    function TotpCodeFrom(const Database, User: string): string;
    function TotpCode(const User: string): string;
    function Enter(Browser: TTestBrowser; const Name, Password: string): string;
    function ReserveCodes(Browser: TTestBrowser): string;
    function InDatabaseFiles(const Prefix, Text: string): Boolean;
    function UploadedNames: string;
    function UploadedCount: Int;
    function Uploaded(const Name: string): string;
    function UploadPhoto(const FileName, Content, FileType, Product: string): string;
    procedure ExpectServed(const Path, Name: string);
    function PhotoType(const Path: string): string;
    function SaveProduct(const Product: string; const Changes: array of string): string;
    function CategoryOrder: string;
    procedure SiteOptions(Site: TTestSite; const Database: string);
    procedure Restart(const Variables: array of string; const PublicUrl: string);
    function Refusal(const Variables: array of string): Int;
    function Database(const Sql: string): TPspDbSession;
    function LetterCount: Int;
    function NewestLetter: string;
    function Depart: string;
    function FromProvider(const Mail, More: string): string;
    function UserCount: Int;
    function EnteredFromOutside(const User: string): Int;
    function Outside(const Path: string): string;
    function Api(const Method, Path, Token, Json: string): TTestResponse;
    function NewToken(Browser: TTestBrowser): string;
    function OrderThroughRelay(const Password, Certificates: string; RelayPort: Int): string;
    function Stranger: TTestBrowser;
    function Status(const Path: string): Int;
    function SeenRecently(Page: TTestResponse): string;
    function ShippingFor(const PostCode, City, Province, Country: string): TTestResponse;
    function FirstStock(Page: TTestResponse): string;
    procedure Catalog;
    procedure ActionsAndErrors;
    procedure Products;
    procedure WhatCannotBeAsked;
    procedure Cart;
    procedure PriceList;
    procedure Checkout;
    procedure AdminAccessAndSecondFactor;
    procedure ProductsAndPhotos;
    procedure CategoriesAndNewProducts;
    procedure ClosingTheArea;
    procedure UsersAndRoles;
    procedure AuditLog;
    procedure LoggersAndLoggedErrors;
    procedure HealthAndNumbers;
    procedure TooManyAttempts;
    procedure RestartsAndReset;
    procedure SitemapAndPublicAddress;
    procedure PasswordRecovery;
    procedure ExternalProvider;
    procedure MigrationStatus;
    procedure SchemaDraft;
    procedure DraftConstraints(const Draft: string);
    function OwnConnection(const FileName: string): TDbConnection;
    procedure RefusedRows;
    function PhotoRows(Connection: TDbConnection; ProductId: Int): Int;
    function MigrateOldDatabase(const Context: string): Int;
    procedure AnOldDatabaseWithRows;
    function InDatabase(const Sql, Table, Column: string): Boolean;
    procedure ProtectedFiles;
    procedure RestApi;
    procedure MailThroughARelay;
    procedure BackgroundJobs;
    procedure JobsPage;
    procedure MailInTheQueue;
    procedure SalesSummary;
  published
    procedure TheShopTheReservedAreaAndTheApi;
  end;

{ I registri della prova: sull'uscita solo avvisi ed errori (come con --quiet), e in un file ciò che
  scrivono gli oggetti del sito (LogInfo), con la richiesta a cui stavano rispondendo. }
function LogSettings(const Folder: string): string;
{ Il testo di una lettera salvata dal server: ciò che segue le intestazioni, tolto il base64. }
function LetterText(const Letter: string): string;

{ Prova su quella base ciò che i vincoli dello schema (migrazione 019) devono rifiutare, e ciò che deve
  ancora passare: una riga per prova, con ciò che la base ha detto («foreign key», «not null», «unique»,
  «passa»). Ogni prova è annullata: nella base non cambia nulla. Le righe sono le stesse su ogni server. }
function ConstraintAnswers(Connection: TDbConnection): string;
{ Ciò che ConstraintAnswers deve dare. }
function ExpectedConstraintAnswers: string;

implementation

const
  { la scrittura, e la risposta attesa }
  ConstraintTrials: array[0..51] of string = (
    'update prodotti set categoria_id = 900', 'foreign key',
    'update caratteristiche set prodotto_id = 900', 'foreign key',
    'update ordini_righe set ordine_id = 900', 'foreign key',
    'update ordini_righe set prodotto_id = 900', 'foreign key',
    'insert into foto (prodotto_id, ordine) values (900, 1)', 'foreign key',
    'insert into prodotti_etichette (prodotto_id, etichetta_id) values (900, 1)', 'foreign key',
    'insert into prodotti_etichette (prodotto_id, etichetta_id) values (3, 900)', 'foreign key',
    'delete from categorie where id = 1', 'foreign key',
    'delete from prodotti where id = 1', 'foreign key',
    'delete from ordini where id = 1', 'foreign key',
    'delete from etichette', 'foreign key',
    'update categorie set slug = null', 'not null',
    'update categorie set nome = null', 'not null',
    'update prodotti set nome = null', 'not null',
    'update prodotti set prezzo = null', 'not null',
    'update prodotti set giacenza = null', 'not null',
    'update prodotti set in_vendita = null', 'not null',
    'update utenti set nome = null', 'not null',
    'update utenti set impronta = null', 'not null',
    'update utenti set ruolo = null', 'not null',
    'update utenti set attivo = null', 'not null',
    'update ordini_righe set ordine_id = null', 'not null',
    'insert into tariffe (zona, codice) values (''IT'', ''standard'')', 'unique',
    'update prodotti set categoria_id = null', 'passa',
    'update prodotti set slug = null', 'passa',
    'update ordini set paese = ''XX''', 'passa');

{ Di che cosa si lamenta la base: le parole di SQLite, PostgreSQL, MySQL e MariaDB. }
function ConstraintNamed(const Message: string): string;
var
  Lower: string;
begin
  Lower := LowerCase(Message);
  if (Pos('not null constraint', Lower) >= 0) or (Pos('not-null constraint', Lower) >= 0) or (Pos('cannot be null', Lower) >= 0) then
    Result := 'not null'
  else if Pos('foreign key constraint', Lower) >= 0 then
    Result := 'foreign key'
  else if (Pos('unique constraint', Lower) >= 0) or (Pos('duplicate entry', Lower) >= 0) then
    Result := 'unique'
  else
    Result := Message;
end;

function ConstraintAnswers(Connection: TDbConnection): string;
var
  Trial: Int;
  Answer: string;
begin
  Result := '';
  Trial := 0;
  while Trial < High(ConstraintTrials) do
  begin
    Answer := 'passa';
    Connection.BeginTransaction();
    try
      Connection.Exec(ConstraintTrials[Trial]);
    except
      on E: Exception do
        Answer := ConstraintNamed(E.Message);
    end;
    Connection.Rollback();
    Result := Result + ConstraintTrials[Trial] + ': ' + Answer + #10;
    Trial := Trial + 2;
  end;
end;

function ExpectedConstraintAnswers: string;
var
  Trial: Int;
begin
  Result := '';
  Trial := 0;
  while Trial < High(ConstraintTrials) do
  begin
    Result := Result + ConstraintTrials[Trial] + ': ' + ConstraintTrials[Trial + 1] + #10;
    Trial := Trial + 2;
  end;
end;

function LogSettings(const Folder: string): string;
begin
  Result := ''
    + 'appender.console.type = Console' + #10
    + 'appender.console.target = SYSTEM_OUT' + #10
    + 'appender.console.layout.pattern = %m%n' + #10
    + 'appender.site.type = File' + #10
    + 'appender.site.fileName = ' + Folder + '/sito.log' + #10
    + 'appender.site.layout.pattern = %p %c [%X{request}] %m%n' + #10
    + '# avvisi ed errori anche nella base, tabella app_logs (migrazioni/014_app_logs.sql), dietro una coda:' + #10
    + '# li mostra /admin/errori' + #10
    + 'appender.rows.type = Database' + #10
    + 'appender.rows.connection = bottega' + #10
    + 'appender.rows.tableName = app_logs' + #10
    + 'appender.rows.columnMapping.1.name = logged_at' + #10
    + 'appender.rows.columnMapping.1.isEventTimestamp = true' + #10
    + 'appender.rows.columnMapping.2.name = level' + #10
    + 'appender.rows.columnMapping.2.pattern = %p' + #10
    + 'appender.rows.columnMapping.3.name = logger' + #10
    + 'appender.rows.columnMapping.3.pattern = %c' + #10
    + 'appender.rows.columnMapping.4.name = request' + #10
    + 'appender.rows.columnMapping.4.pattern = %X{request}' + #10
    + 'appender.rows.columnMapping.4.nullIfEmpty = true' + #10
    + 'appender.rows.columnMapping.5.name = message' + #10
    + 'appender.rows.columnMapping.5.pattern = %m' + #10
    + 'appender.rows.filter.threshold.level = warn' + #10
    + 'appender.queue.type = Async' + #10
    + 'appender.queue.appenderRef.a.ref = rows' + #10
    + 'rootLogger = warn, console, queue' + #10
    + 'logger.site.name = site' + #10
    + 'logger.site.level = info' + #10
    + 'logger.site.additivity = false' + #10
    + 'logger.site.appenderRef.a.ref = site' + #10
    + 'logger.site.appenderRef.b.ref = queue' + #10;
end;

{ Un visitatore mai visto: nessun cookie. }
function TBottegaLiveTests.Stranger: TTestBrowser;
begin
  Result := Self.NewBrowser(FSite);
end;

function TBottegaLiveTests.Status(const Path: string): Int;
begin
  Result := FVisitor.Get(Path).Status;
end;

{ Gli indirizzi delle schede sotto «Visti di recente», nell'ordine della pagina, ognuno seguito da uno spazio. }
function TBottegaLiveTests.SeenRecently(Page: TTestResponse): string;
var
  Addresses: TList<string>;
  Index: Int;
  Address: string;
begin
  Result := '';
  Addresses := AllBetween(TextFrom(Page.Body, 'class="visti"'), 'class="scheda" href="', '"');
  for Index := 0 to Addresses.Count - 1 do
  begin
    Address := Addresses[Index];
    if StartsStr('/', Address) then
      Address := Copy(Address, 1, Length(Address) - 1);
    Result := Result + Address + ' ';
  end;
end;

{ Manda i dati di chi compra a quell'indirizzo e dà la pagina della conferma, con le tariffe. }
function TBottegaLiveTests.ShippingFor(const PostCode, City, Province, Country: string): TTestResponse;
begin
  FVisitor.Post('checkout', ['nome=Anna', 'cognome=Rossi', 'email=anna@example.com', 'indirizzo=Via Roma 1',
    'cap=' + PostCode, 'citta=' + City, 'provincia=' + Province, 'paese=' + Country]);
  Result := FVisitor.Get('conferma');
end;

{ Il primo «max="N"» della pagina di un prodotto: quanti se ne possono chiedere, cioè la giacenza. }
function TBottegaLiveTests.FirstStock(Page: TTestResponse): string;
begin
  Result := 'max="' + Page.Between('max="', '"') + '"';
end;

{ Catalogo: controller che riempiono oggetti, viste che li mostrano. }
procedure TBottegaLiveTests.Catalog;
var
  Category: TTestResponse;
begin
  FHome := FVisitor.Get('/');
  Self.Check('home: 5 arrivi e 5 offerte');
  FHome.ExpectCount('class="scheda"', 10);
  Self.Check('home: classifica di 5 prodotti per ognuna delle 4 categorie');
  FHome.ExpectCount(' venduti</small>', 20);
  Self.Check('home: le offerte hanno il prezzo barrato');
  FHome.ExpectText('<s>34,00 €</s> <b class="offerta">28,90 €</b>');
  Self.Check('home: le intestazioni di sicurezza, con la politica dei contenuti solo di prova');
  FHome.ExpectHeader('Content-Security-Policy-Report-Only', 'default-src ''self''; base-uri ''self''; form-action ''self''; frame-ancestors ''none''')
    .ExpectNoHeader('Content-Security-Policy').ExpectHeader('X-Frame-Options', 'DENY');
  Category := FVisitor.Get('categoria/cucina');
  Self.Check('categoria: 9 prodotti in prima pagina');
  Category.ExpectCount('class="scheda"', 9);
  Self.Check('categoria: paginazione dal componente');
  Category.ExpectText('Pagina 1 di 2');
  Self.Check('categoria: seconda pagina con il resto');
  Self.Expect(FVisitor.Get('categoria/cucina?p=2').Count('class="scheda"') >= 1, 'la seconda pagina non ha schede');
  Self.Check('categoria: pagina oltre l ultima riportata all ultima');
  FVisitor.Get('categoria/cucina?p=99').ExpectText('Pagina 2 di 2');
  Self.Check('categoria: ordinamento sconosciuto vale novità');
  FVisitor.Get('categoria/cucina?o=boh').ExpectText('<b>novità</b>');
  Self.Check('categoria: ordinamento per prezzo conservato nelle pagine');
  FVisitor.Get('categoria/cucina?o=prezzo').ExpectText('categoria/cucina?o=prezzo&amp;p=2');
end;

procedure TBottegaLiveTests.ActionsAndErrors;
var
  Refused, Broken: TTestResponse;
  BrokenSite: TTestSite;
  ViewsCopy: string;
begin
  { azioni (AddAction): l'indirizzo di un prodotto ha solo azioni GET }
  Self.Check('azioni: metodo che l indirizzo non ha, 405 con Allow');
  Self.Stranger().Send('POST', 'prodotto/1', '', '').ExpectStatus(405);
  Self.ExpectEquals('GET, HEAD', Self.Stranger().Send('POST', 'cucina/tagliere-in-ulivo', '', '').Header('Allow'),
    'intestazione Allow');
  Self.Check('azioni: argomenti dalla richiesta (foto=2 sceglie la seconda foto; uno che non è un numero è una pagina che non c è)');
  FVisitor.Get('cucina/tagliere-in-ulivo?foto=2').ExpectText('Tagliere');
  FVisitor.Get('cucina/tagliere-in-ulivo?foto=due').ExpectStatus(404).ExpectText('Pagina non trovata');
  Self.Stranger().Get('prodotto/tagliere-in-ulivo?foto=3').ExpectRedirect(301, '/cucina/tagliere-in-ulivo?foto=3');

  { errori in un punto solo (SetErrorHandler): un indirizzo che nessuno prende, a qualunque profondità }
  Self.Check('404 centrale: pagina del sito con la testata, anche tre livelli sotto e con POST');
  FVisitor.Get('boh').ExpectStatus(404);
  FVisitor.Get('a/b/c').ExpectStatus(404).ExpectText('Pagina non trovata').ExpectText('categoria/cucina');
  Self.Stranger().Send('POST', 'a/b/c', '', '').ExpectStatus(404);
  FVisitor.Get('_viste/home.psp').ExpectStatus(404);
  Self.Check('405 centrale: la pagina del sito con la testata, stato e Allow restano');
  Refused := Self.Stranger().Send('POST', 'prodotto/1', '', '');
  Refused.ExpectText('Richiesta non ammessa').ExpectText('stile.css').ExpectStatus(405);
  Self.Expect(StartsStr('GET, HEAD', Refused.Header('Allow')), 'Allow è "' + Refused.Header('Allow') + '"');

  { una vista rotta, su un server senza --dev (con --dev si vede il dettaglio): le viste copiate, il
    listino guastato }
  ViewsCopy := FDataFolder + '/viste';
  CopyTree(FSiteFolder + '/views', ViewsCopy);
  PutFile(ViewsCopy + '/listino.psp', '<% Response.Write(NomeCheNonEsiste); %>' + #10);
  BrokenSite := Self.NewSite(ProgramFolder() + '/bottega');
  BrokenSite.Option('--root=' + FSiteFolder + '/www');
  BrokenSite.Option('--views=' + ViewsCopy);
  BrokenSite.Option('--context=' + FSiteFolder + '/context.xml');
  BrokenSite.Option('--db=bottega=' + FDataFolder + '/base.sqlite');
  BrokenSite.Option('--mail=dir:' + FDataFolder + '/posta');
  BrokenSite.Option('--uploads=' + FDataFolder + '/caricati');
  BrokenSite.Option('--quiet');
  Self.StartSite(BrokenSite, '/stile.css');
  Broken := Self.NewBrowser(BrokenSite).Get('listino');
  Self.Check('500 centrale: una vista rotta dà la pagina del sito, senza il dettaglio; il resto risponde');
  Broken.ExpectText('Qualcosa non ha funzionato').ExpectText('stile.css').ExpectStatus(500);
  Self.Expect(Pos('nomechenonesiste', LowerAscii(Broken.Body)) < 0, 'il dettaglio dell''errore è nella pagina');
  Self.Expect(Pos('nomechenonesiste', LowerAscii(BrokenSite.Output())) >= 0,
    'il dettaglio dell''errore non è nell''uscita del server: "' + BrokenSite.Output() + '"');
  Self.NewBrowser(BrokenSite).Get('/').ExpectStatus(200);
  BrokenSite.Stop();
end;

procedure TBottegaLiveTests.Products;
begin
  Self.Check('categoria inesistente: 404 con la pagina del sito');
  FVisitor.Get('categoria/boh').ExpectStatus(404).ExpectText('Pagina non trovata');
  FProductPage := FVisitor.Get('cucina/tagliere-in-ulivo');
  Self.Check('prodotto: indirizzo ufficiale');
  FProductPage.ExpectText('<h1>Tagliere in ulivo</h1>');
  Self.Check('prodotto: indirizzo ufficiale dichiarato');
  FProductPage.ExpectText('rel="canonical" href="/cucina/tagliere-in-ulivo"');
  Self.Check('prodotto: 4 miniature e caratteristiche');
  FProductPage.ExpectCount('data-foto=', 4).ExpectText('<th>Materiale</th>');
  Self.Check('prodotto: dal numero si va per sempre all indirizzo ufficiale');
  Self.Stranger().Get('prodotto/2').ExpectRedirect(301, '/cucina/tagliere-in-ulivo');
  Self.Check('prodotto: anche dal solo nome');
  Self.Stranger().Get('prodotto/tagliere-in-ulivo').ExpectRedirect(301, '/cucina/tagliere-in-ulivo');
  Self.Check('prodotto inesistente: 404');
  FVisitor.Get('prodotto/9999').ExpectStatus(404);
  FVisitor.Get('cucina/non-esiste').ExpectStatus(404);
  FVisitor.Get('boh/non-esiste').ExpectStatus(404);
  Self.Check('prodotto sotto la categoria sbagliata: rimandato a quella giusta');
  Self.Stranger().Get('giardino/tagliere-in-ulivo').ExpectRedirect(301, '/cucina/tagliere-in-ulivo');
  Self.Check('foto: SVG dal controller');
  Self.ExpectEquals('image/svg+xml', Self.Stranger().Get('foto/2/1').Header('Content-Type'), 'tipo della foto');
  Self.Stranger().Get('foto/2/3').ExpectText('<polygon');
  Self.Check('foto inesistente: 404');
  FVisitor.Get('foto/9999/1').ExpectStatus(404);
end;

procedure TBottegaLiveTests.WhatCannotBeAsked;
begin
  Self.Check('le viste non si richiedono');
  FVisitor.Get('home.psp').ExpectStatus(404);
  FVisitor.Get('views/home.psp').ExpectStatus(404);
  { com'è scritto, e come lo manda un browser che toglie i due punti }
  FVisitor.Get('/../src/views/home.psp').ExpectStatus(404);
  FVisitor.Get('/src/views/home.psp').ExpectStatus(404);
  Self.Check('nemmeno il codice comune e quello d avvio');
  FVisitor.Get('before.psp').ExpectStatus(404);
  FVisitor.Get('global.psp').ExpectStatus(404);
  Self.Check('indirizzo sconosciuto: 404 con la pagina del sito');
  FVisitor.Get('nulla').ExpectStatus(404).ExpectText('Torna alla home');
  Self.Check('i file veri si servono');
  FVisitor.Get('stile.css').ExpectStatus(200);
  FVisitor.Get('bottega.js').ExpectStatus(200);

  Self.Check('visti di recente: senza sessione non si ricorda nulla e non se ne apre una');
  FVisitor.Get('cucina/padella-in-ferro-28-cm');
  FVisitor.Get('cucina/tagliere-in-ulivo').ExpectNoText('Visti di recente');
  Self.ExpectEquals('', FVisitor.Cookie('PSPSESSIONID'), 'cookie della sessione');
end;

procedure TBottegaLiveTests.Cart;
var
  CartPage: TTestResponse;
  Cards: TList<string>;
  Third, Token: string;
  Index: Int;
begin
  Token := FProductPage.FormToken();
  Self.Check('il token dei moduli c è');
  Self.ExpectNumber(40, Length(Token), 'lunghezza del token');
  Self.Check('modulo senza token rifiutato');
  FVisitor.Post('carrello', ['azione=aggiungi', 'id=2', 'quanti=1']).ExpectStatus(403);
  FVisitor.Token := Token;
  Self.Check('aggiunta: reindirizza al carrello');
  FVisitor.Post('carrello', ['azione=aggiungi', 'id=2', 'quanti=2']).ExpectRedirect(302, '/carrello');
  Self.Check('seconda aggiunta via JSON');
  FVisitor.Post('api/carrello', ['id=1', 'quanti=1']).ExpectStatus(200).ExpectText('"pezzi":3');
  Self.Check('JSON senza token: 403');
  FVisitor.Token := '';
  FVisitor.Post('api/carrello', ['id=1']).ExpectStatus(403);
  FVisitor.Token := Token;
  Self.Check('il carrello con PUT: 405');
  Self.Stranger().Send('PUT', 'carrello', '', '').ExpectStatus(405);
  Self.Check('JSON con GET: 405');
  FVisitor.Get('api/carrello').ExpectStatus(405);
  CartPage := FVisitor.Get('carrello');
  { 2 taglieri in offerta a 28,90 + 1 padella a 59,00 = 116,80 }
  Self.Check('carrello: subtotale ricalcolato dalla base');
  CartPage.ExpectText('id="subtotale">116,80 €');
  Self.Check('carrello: IVA scorporata');
  CartPage.ExpectText('95,74 €').ExpectText('21,06 €');
  Self.Check('carrello: miniature, peso e quanto manca alla spedizione gratuita');
  CartPage.ExpectCount('<img src="foto/', 2).ExpectText('Peso del pacco: 3,7 kg')
    .ExpectText('Hai diritto alla spedizione gratuita');
  Self.Check('carrello: contatore nella testata');
  CartPage.ExpectText('<span id="pezzi">3</span>');

  { visti di recente: un oggetto di una classe delle viste, tenuto in sessione }
  Third := '';
  Cards := AllBetween(FHome.Body, 'class="scheda" href="', '"');
  for Index := 0 to Cards.Count - 1 do
    if (Third = '') and (Pos('tagliere-in-ulivo', Cards[Index]) < 0) and (Pos('padella-in-ferro-28-cm', Cards[Index]) < 0) then
    begin
      Third := Cards[Index];
      if StartsStr('/', Third) then
        Third := Copy(Third, 1, Length(Third) - 1);
    end;
  FVisitor.Get('cucina/padella-in-ferro-28-cm');
  FVisitor.Get('cucina/tagliere-in-ulivo');
  Self.Check('visti di recente: il terzo prodotto mostra i due di prima, dal più recente');
  Self.Expect(Third <> '', 'nella home non c''è un terzo prodotto');
  Self.ExpectEquals('cucina/tagliere-in-ulivo cucina/padella-in-ferro-28-cm ', Self.SeenRecently(FVisitor.Get(Third)),
    'visti di recente nella pagina di ' + Third);
  Self.Check('visti di recente: il prodotto della pagina non c è, e rivisto torna in testa senza doppioni');
  Self.ExpectEquals(Third + ' cucina/tagliere-in-ulivo ', Self.SeenRecently(FVisitor.Get('cucina/padella-in-ferro-28-cm')),
    'visti di recente nella pagina della padella');
  Self.ExpectEquals('cucina/padella-in-ferro-28-cm ' + Third + ' ', Self.SeenRecently(FVisitor.Get('cucina/tagliere-in-ulivo')),
    'visti di recente nella pagina del tagliere');

  FVisitor.Post('carrello', ['azione=cambia', 'id=2', 'quanti=1']);
  Self.Check('carrello: quantità cambiata');
  FVisitor.Get('carrello').ExpectText('id="subtotale">87,90 €');
  FVisitor.Post('carrello', ['azione=cambia', 'id=1', 'quanti=999']);
  CartPage := FVisitor.Get('carrello');
  Self.Check('carrello: più della giacenza no, con avviso');
  CartPage.ExpectText('ne restano solo 14');
  Self.Check('carrello: l avviso si mostra una volta sola');
  FVisitor.Get('carrello').ExpectNoText('class="avviso"');
  FVisitor.Post('carrello', ['azione=togli', 'id=1']);
  Self.Check('carrello: sotto la soglia dice quanto manca');
  FVisitor.Get('carrello').ExpectText('gratuito sopra 79,00 €: ti mancano <b>50,10 €</b>');
  Self.Check('carrello: riga tolta');
  FVisitor.Get('carrello').ExpectText('id="subtotale">28,90 €');
end;

{ Listino: il componente tabella del motore. }
procedure TBottegaLiveTests.PriceList;
var
  List: TTestResponse;
  Prices: TList<string>;
  Index, Euros, Highest: Int;
begin
  List := FVisitor.Get('listino');
  Self.Check('listino: 15 righe, ordinate per nome, con le pagine');
  List.ExpectCount('<tr><td>', 15).ExpectText('aria-sort="ascending"')
    .ExpectText('rel="next" href="/listino?o=nome&amp;p=2"');
  List := FVisitor.Get('listino?o=prezzo&d=giu');
  Self.Check('listino: per prezzo decrescente');
  List.ExpectText('aria-sort="descending"');
  Prices := AllMatches(List.Body, '[0-9]*,[0-9][0-9] €</td>');
  Self.Expect(Prices.Count > 0, 'nel listino non ci sono prezzi');
  Highest := 0;
  for Index := 0 to Prices.Count - 1 do
  begin
    Euros := StrToIntDef(Copy(Prices[Index], 0, Pos(',', Prices[Index])), 0);
    if Euros > Highest then
      Highest := Euros;
  end;
  if Prices.Count > 0 then
    Self.ExpectNumber(Highest, StrToIntDef(Copy(Prices[0], 0, Pos(',', Prices[0])), 0), 'gli euro del primo prezzo, che dev''essere il più alto');
  Self.Check('listino: colonna inventata vale nome, pagina oltre l ultima vuota ma servita');
  FVisitor.Get('listino?o=drop%20table').ExpectText('o=nome&amp;d=giu');
  FVisitor.Get('listino?p=99').ExpectStatus(200);
end;

procedure TBottegaLiveTests.Checkout;
var
  Refused, Rates, Order, Thanks: TTestResponse;
  StockBefore, SiteLog, Letter: string;
  Letters: TList<string>;
  Index, Waited: Int;
  ToAnna, WithCode: Boolean;
begin
  Self.Check('conferma senza dati: torna al checkout');
  FVisitor.Get('conferma').ExpectRedirect(302, '/checkout');
  Refused := FVisitor.Post('checkout', ['nome=', 'cognome=Rossi', 'email=sbagliata', 'indirizzo=Via Roma 1', 'cap=123',
    'citta=Milano', 'provincia=M', 'paese=IT']);
  Self.Check('checkout: dati sbagliati rifiutati con i messaggi');
  Refused.ExpectText('Scrivi il nome').ExpectText('cinque cifre').ExpectText('email valido').ExpectText('due lettere');
  Self.Check('checkout: i valori giusti restano nel modulo');
  Refused.ExpectText('value="Via Roma 1"');
  Self.Check('checkout: paese fuori elenco rifiutato');
  FVisitor.Post('checkout', ['nome=A', 'cognome=B', 'email=a@b.it', 'indirizzo=X', 'cap=1', 'citta=Y', 'paese=ZZ'])
    .ExpectText('Scegli un paese');
  Self.Check('checkout: l elenco degli errori in cima porta a ogni campo');
  Refused.ExpectText('class="form-errors"').ExpectText('href="#cap">CAP: ');
  Self.Check('checkout: obbligo e lunghezza delle caselle vengono dalle regole del file del sito');
  Refused.ExpectText('name="cognome" value="Rossi" maxlength="60" required');
  Self.Check('checkout: telefono scritto male rifiutato, CAP che non esiste pure');
  FVisitor.Post('checkout', ['nome=A', 'cognome=B', 'email=a@b.it', 'telefono=12', 'indirizzo=X', 'cap=99999', 'citta=Y',
    'provincia=MI', 'paese=IT']).ExpectText('col prefisso').ExpectText('cinque cifre');
  Self.Check('tariffe: Milano');
  Self.ShippingFor('20100', 'Milano', 'MI', 'IT').ExpectText('zona: Italia)');
  Self.Check('tariffe: Palermo è isole');
  Self.ShippingFor('90100', 'Palermo', 'PA', 'IT').ExpectText('8,90 €');
  Self.Check('tariffe: Francia');
  Self.ShippingFor('75001', 'Parigi', '', 'FR').ExpectText('14,90 €');
  Self.Check('tariffe: Stati Uniti senza contrassegno');
  Rates := Self.ShippingFor('10001', 'New York', '', 'US');
  Rates.ExpectText('29,90 €').ExpectNoText('contrassegno');
  Self.Check('checkout: dati giusti, si passa alla conferma');
  FVisitor.Post('checkout', ['nome=Anna', 'cognome=Rossi', 'email=anna@example.com', 'indirizzo=Via Roma 1', 'cap=20100',
    'citta=Milano', 'provincia=mi', 'paese=IT']).ExpectRedirect(302, '/conferma');
  Self.Check('conferma: contrassegno col ritiro rifiutato');
  FVisitor.Post('conferma', ['sped=ritiro', 'modo=contrassegno']).ExpectText('Scegli un modo di pagamento');
  Self.Check('conferma: spedizione inventata rifiutata');
  FVisitor.Post('conferma', ['sped=teletrasporto', 'modo=carta']).ExpectText('Scegli come ricevere');
  StockBefore := Self.FirstStock(FVisitor.Get('cucina/tagliere-in-ulivo'));
  Order := FVisitor.Post('conferma', ['sped=standard', 'modo=contrassegno']);
  FThanksPath := Order.Location();
  Self.Check('ordine creato: si va al ringraziamento');
  Order.ExpectStatus(302);
  Self.Expect(StartsStr('/grazie/BT', FThanksPath), 'il rimando è a "' + FThanksPath + '", atteso /grazie/BT…');
  Self.Check('registri: l ordine ricevuto è una riga del controller, con l identificativo della richiesta');
  Waited := 0;
  repeat
    SiteLog := FileText(FDataFolder + '/sito.log');
    if HasMatch(SiteLog, '^INFO site\.TConfermaController \[[0-9a-f]{8}-[0-9a-f]{8}\] ordine BT[A-Z0-9-]+ ricevuto: contrassegno, [a-z]+$') then
      Break;
    PauseMs(50);
    Waited := Waited + 50;
  until Waited > 2000;
  Self.Expect(Waited <= 2000, 'nel registro del sito non c''è la riga dell''ordine: "' + SiteLog + '"');
  Thanks := FVisitor.Get(FThanksPath);
  { 28,90 + 5,90 di corriere + 3,90 di contrassegno = 38,70 }
  Self.Check('grazie: totale giusto');
  Thanks.ExpectText('id="totale">38,70 €');
  Self.Check('grazie: destinatario e stato');
  Thanks.ExpectText('Anna Rossi').ExpectText('da pagare alla consegna').ExpectText('(MI), Italia');
  Self.Check('giacenza scesa di uno');
  Self.ExpectEquals('max="21"', Self.FirstStock(FVisitor.Get('cucina/tagliere-in-ulivo')), 'giacenza dopo l''ordine');
  Self.ExpectEquals('max="22"', StockBefore, 'giacenza prima dell''ordine');
  Self.Check('conferma per posta: messa in coda dal controller, spedita da chi fa girare i lavori');
  ToAnna := False;
  WithCode := False;
  Waited := 0;
  repeat
    Letters := FilesIn(FDataFolder + '/posta');
    for Index := 0 to Letters.Count - 1 do
    begin
      Letter := FileText(FDataFolder + '/posta/' + Letters[Index]);
      ToAnna := ToAnna or (Pos('To: <anna@example.com>', Letter) >= 0);
      WithCode := WithCode or (Pos('BT20', Letter) >= 0);
    end;
    if not (ToAnna and WithCode) then
      PauseMs(100);
    Waited := Waited + 100;
  until (ToAnna and WithCode) or (Waited > 5000);
  Self.Expect(ToAnna, 'nessuna lettera per anna@example.com fra le ' + IntToStr(Letters.Count) + ' della cartella');
  Self.Expect(WithCode, 'nessuna lettera col codice dell''ordine');
  Self.Check('carrello vuoto dopo l ordine');
  FVisitor.Get('carrello').ExpectText('Il carrello è vuoto');
  Self.Check('l ordine non si mostra a un altro visitatore');
  FOtherVisitor.Get(FThanksPath).ExpectStatus(404);
  Self.Check('carrello vuoto: il checkout rimanda al carrello');
  FOtherVisitor.Get('checkout').ExpectRedirect(302, '/carrello');
end;

{ L'esito di una richiesta come lo scriveva lo script: lo stato, uno spazio e il rimando se c'è
  («302 /admin/ordini», «401 »). }
function Outcome(Response: TTestResponse): string;
begin
  Result := IntToStr(Response.Status) + ' ' + Response.Location();
end;

function Words(const Text: string): TList<string>;
var
  Index, Start: Int;
begin
  Result := TList<string>.Create();
  Start := -1;
  for Index := 0 to Length(Text) do
    if (Index < Length(Text)) and (Text[Index] > 32) then
    begin
      if Start < 0 then
        Start := Index;
    end
    else if Start >= 0 then
    begin
      Result.Add(Copy(Text, Start, Index - Start));
      Start := -1;
    end;
end;

function Word(const Text: string; Position: Int): string;
var
  All: TList<string>;
begin
  Result := '';
  All := Words(Text);
  if Position < All.Count then
    Result := All[Position];
end;

function AfterLast(const Text, Mark: string): string;
var
  Index, Last: Int;
begin
  Last := -1;
  Index := Pos(Mark, Text);
  while Index >= 0 do
  begin
    Last := Index;
    Index := FindFrom(Text, Mark, Index + 1);
  end;
  if Last < 0 then
    Exit(Text);
  Result := Copy(Text, Last + Length(Mark), Length(Text));
end;

function Reversed(const Text: string): string;
var
  Index: Int;
  Builder: TStringBuilder;
begin
  Builder := TStringBuilder.Create();
  for Index := Length(Text) - 1 downto 0 do
    Builder.AppendByte(Text[Index]);
  Result := Builder.ToString();
end;

function WithoutLineEnds(const Text: string): string;
begin
  Result := ReplaceAll(ReplaceAll(Text, #13, ''), #10, '');
end;

{ Le misure di un JPEG, «larghezza x altezza», lette dal suo primo blocco SOF. }
function JpegSize(const FileName: string): string;
var
  Data: string;
  Index, Marker, Size: Int;
begin
  Result := '';
  Data := FileText(FileName);
  Index := 2;
  while Index + 9 <= Length(Data) do
  begin
    Marker := Data[Index + 1];
    Size := Data[Index + 2] * 256 + Data[Index + 3];
    if (Marker >= $C0) and (Marker <= $CF) and (Marker <> $C4) and (Marker <> $C8) and (Marker <> $CC) then
      Exit(IntToStr(Data[Index + 7] * 256 + Data[Index + 8]) + 'x' + IntToStr(Data[Index + 5] * 256 + Data[Index + 6]));
    Index := Index + 2 + Size;
  end;
end;

function LetterText(const Letter: string): string;
var
  Plain: string;
  BodyStart: Int;
begin
  Plain := ReplaceAll(Letter, #13, '');
  BodyStart := Pos(#10#10, Plain);
  if BodyStart < 0 then
    Exit('');
  Result := Base64Decode(ReplaceAll(Copy(Plain, BodyStart + 2, Length(Plain)), #10, ''));
end;

function WellFormedXml(const Text: string): Boolean;
var
  Parser: TXMLParser;
begin
  Result := True;
  try
    Parser := TXMLParser.Create(Text);
    Parser.Parse();
  except
    Result := False;
  end;
end;

{ Una riga della tabella dei logger: nome e livello in due caselle vicine. }
function Row(const Page, First, Second: string): Boolean;
begin
  Result := HasMatch(WithoutLineEnds(Page), '<td>' + First + '</td> *<td>' + Second + '</td>');
end;

function TBottegaLiveTests.Go(Browser: TTestBrowser; const Path: string): string;
begin
  Result := Outcome(Browser.Get(Path));
end;

{ Invia un modulo (il token lo aggiunge il browser); la risposta resta in FLast. }
function TBottegaLiveTests.Submit(Browser: TTestBrowser; const Path: string; const Pairs: array of string): string;
begin
  FLast := Browser.Post(Path, Pairs);
  Result := Outcome(FLast);
end;

function TBottegaLiveTests.Leave(Browser: TTestBrowser): string;
begin
  FLast := Browser.Press('admin/esci');
  Result := Outcome(FLast);
end;

procedure TBottegaLiveTests.FreshToken(Browser: TTestBrowser; const Path: string);
begin
  Browser.Token := Browser.Get(Path).FormToken();
end;

{ Il codice a tempo di un utente, come lo calcolerebbe il suo telefono (tools/codice.py legge il
  segreto dalla base). }
function TBottegaLiveTests.TotpCodeFrom(const Database, User: string): string;
var
  ExitCode: Int;
  Written: string;
begin
  Written := CommandOutput(['python3', FToolsFolder + '/codice.py', Database, User], ExitCode);
  Result := WithoutLineEnds(Written);
  Self.Expect(ExitCode = 0, 'codice.py per ' + User + ': ' + Written);
end;

function TBottegaLiveTests.TotpCode(const User: string): string;
begin
  Result := Self.TotpCodeFrom(FTotpBase, User);
end;

{ Nome e parola, poi il secondo fattore se il sito lo chiede (il codice; per un amministratore che
  non l'ha ancora, l'attivazione, che porta al profilo); l'esito dell'ultimo invio. }
function TBottegaLiveTests.Enter(Browser: TTestBrowser; const Name, Password: string): string;
begin
  Result := Self.Submit(Browser, 'admin/entra', ['nome=' + Name, 'parola=' + Password]);
  if Result = '302 /admin/attiva' then
  begin
    Browser.Get('admin/attiva');
    Result := Self.Submit(Browser, 'admin/attiva', ['codice=' + Self.TotpCode(Name)]);
  end
  else if Result = '302 /admin/codice' then
    Result := Self.Submit(Browser, 'admin/codice', ['codice=' + Self.TotpCode(Name)]);
end;

function TBottegaLiveTests.ReserveCodes(Browser: TTestBrowser): string;
begin
  Result := Browser.Get('admin/profilo').Between('<code id="codici-riserva">', '</code>');
end;

{ True se uno dei file della base (base.sqlite e quelli che SQLite le mette accanto) contiene quel testo. }
function TBottegaLiveTests.InDatabaseFiles(const Prefix, Text: string): Boolean;
var
  Names: TList<string>;
  Index: Int;
begin
  Result := False;
  Names := FilesIn(FDataFolder);
  for Index := 0 to Names.Count - 1 do
    if StartsStr(Prefix, Names[Index]) and (Pos(Text, FileText(FDataFolder + '/' + Names[Index])) >= 0) then
      Result := True;
end;

function TBottegaLiveTests.UploadedNames: string;
begin
  Result := Joined(FilesIn(FDataFolder + '/caricati'), ' ');
end;

function TBottegaLiveTests.UploadedCount: Int;
begin
  Result := FilesIn(FDataFolder + '/caricati').Count;
end;

function TBottegaLiveTests.Uploaded(const Name: string): string;
begin
  Result := FDataFolder + '/caricati/' + Name;
end;

{ Carica una foto nel modulo di un prodotto. }
function TBottegaLiveTests.UploadPhoto(const FileName, Content, FileType, Product: string): string;
begin
  FLast := FVisitor.Upload('admin/prodotti/' + Product, ['azione=foto'], 'foto', FileName, FileType, Content);
  Result := Outcome(FLast);
end;

{ Ciò che il negozio serve a quell'indirizzo è quel file dei caricati, byte per byte. }
procedure TBottegaLiveTests.ExpectServed(const Path, Name: string);
begin
  Self.Expect(Self.Stranger().Get(Path).Body = FileText(Self.Uploaded(Name)), Path + ' non serve ' + Name);
end;

function TBottegaLiveTests.PhotoType(const Path: string): string;
begin
  Result := Self.Stranger().Get(Path).Header('Content-Type');
end;

{ Salva un prodotto com'è, cambiando solo i campi dati («nome=valore»; «in_vendita=» lo toglie dalla vendita). }
function TBottegaLiveTests.SaveProduct(const Product: string; const Changes: array of string): string;
const
  Plain: array[0..4] of string = ('nome', 'prezzo', 'giacenza', 'peso', 'colore');
var
  Page: TTestResponse;
  Names, Values, Pairs: TList<string>;
  Index, Found, Equal, Start: Int;
  Name, Value, Area: string;
begin
  Page := FVisitor.Get('admin/prodotti/' + Product);
  Names := TList<string>.Create();
  Values := TList<string>.Create();
  for Index := 0 to High(Plain) do
  begin
    Names.Add(Plain[Index]);
    Values.Add(HtmlDecoded(Page.Between('name="' + Plain[Index] + '" value="', '"')));
  end;
  Names.Add('categoria');
  Values.Add(TextBetween(FirstMatch(Page.Body, '<option value="[0-9]+" selected'), 'value="', '"'));
  Area := TextFrom(Page.Body, '<textarea');
  Start := Pos('>', Area);
  Names.Add('descrizione');
  Values.Add(HtmlDecoded(Copy(Area, Start + 1, Pos('</textarea>', Area) - Start - 1)));
  if Page.Contains('name="in_vendita" value="on" checked') then
  begin
    Names.Add('in_vendita');
    Values.Add('on');
  end;
  for Index := 0 to High(Changes) do
  begin
    Equal := Pos('=', Changes[Index]);
    Name := Copy(Changes[Index], 0, Equal);
    Value := Copy(Changes[Index], Equal + 1, Length(Changes[Index]));
    Found := Names.IndexOf(Name);
    if (Name = 'in_vendita') and (Value = '') then
    begin
      if Found >= 0 then
      begin
        Names.Delete(Found);
        Values.Delete(Found);
      end;
    end
    else if Found >= 0 then
      Values[Found] := Value
    else
    begin
      Names.Add(Name);
      Values.Add(Value);
    end;
  end;
  Pairs := TList<string>.Create();
  Pairs.Add('token=' + FVisitor.Token);
  for Index := 0 to Names.Count - 1 do
    Pairs.Add(Names[Index] + '=' + Values[Index]);
  FLast := FVisitor.Send('POST', 'admin/prodotti/' + Product, 'application/x-www-form-urlencoded', FormBody(Pairs));
  Result := Outcome(FLast);
end;

{ I numeri delle categorie nell'ordine del menu dell'amministrazione, uno dopo l'altro. }
function TBottegaLiveTests.CategoryOrder: string;
var
  Links: TList<string>;
  Index: Int;
begin
  Result := '';
  Links := AllMatches(FVisitor.Get('admin/categorie').Body, 'href="admin/categorie/[0-9]*"');
  for Index := 0 to Links.Count - 1 do
    Result := Result + TextBetween(Links[Index], 'categorie/', '"');
end;

{ Amministrazione: guardia, accesso, secondo fattore (obbligatorio per gli amministratori), ordini. }
procedure TBottegaLiveTests.AdminAccessAndSecondFactor;
var
  Activation, Orders: TTestResponse;
  SessionBefore, Secret, Outcome1, Reserve, NewReserve, OneTimeCode, One: string;
begin
  FOrderCode := Copy(FThanksPath, Length('/grazie/'), Length(FThanksPath));
  Self.Check('admin senza accesso: alla pagina d ingresso');
  Self.ExpectEquals('302 /admin/entra', Self.Go(FVisitor, 'admin/ordini'), 'gli ordini senza accesso');
  Self.ExpectEquals('302 /admin/entra', Self.Go(FVisitor, 'admin/prodotti/2'), 'un prodotto senza accesso');
  Self.Check('la guardia vale solo sotto /admin');
  FVisitor.Get('administrator').ExpectStatus(404);
  FVisitor.Get('listino').ExpectStatus(200);
  Self.FreshToken(FVisitor, 'admin/entra');
  Self.Check('accesso: parola sbagliata rifiutata');
  Self.ExpectEquals('401 ', Self.Enter(FVisitor, 'prova', 'sbagliata'), 'ingresso con la parola sbagliata');
  FLast.ExpectText('Nome o parola d’ordine non validi');
  Self.Check('accesso: nome sbagliato rifiutato allo stesso modo');
  Self.ExpectEquals('401 ', Self.Enter(FVisitor, 'altro', 'parola-solo-per-la-prova'), 'ingresso col nome sbagliato');
  FLast.ExpectText('Nome o parola d’ordine non validi');
  SessionBefore := FVisitor.Cookie('PSPSESSIONID');

  { secondo fattore: data la parola giusta non è dentro, può solo attivarlo }
  Self.Check('secondo fattore: l amministratore, data la parola, è mandato ad attivarlo e intanto non entra da nessuna parte');
  Self.ExpectEquals('302 /admin/attiva', Self.Submit(FVisitor, 'admin/entra', ['nome=prova', 'parola=parola-solo-per-la-prova']), 'nome e parola');
  Self.ExpectEquals('302 /admin/entra', Self.Go(FVisitor, 'admin/ordini'), 'gli ordini prima dell''attivazione');
  Self.ExpectEquals('302 /admin/entra', Self.Go(FVisitor, 'admin/profilo'), 'il profilo prima dell''attivazione');
  Self.ExpectEquals('302 /admin/entra', Self.Go(FVisitor, 'admin/codice'), 'la pagina del codice prima dell''attivazione');
  Self.ExpectEquals('302 /admin/entra', Self.Submit(FVisitor, 'admin/codice', ['codice=000000']), 'un codice prima dell''attivazione');
  Self.ExpectEquals('302 /admin/entra', Self.Go(FVisitor, 'admin/prodotti/2'), 'un prodotto prima dell''attivazione');
  Activation := FVisitor.Get('admin/attiva');
  Secret := Activation.Between('<code id="segreto">', '</code>');
  Self.Check('attivazione: la pagina dice che è obbligatorio, mostra la chiave (32 caratteri) e il collegamento per l applicazione, e non si conserva; ricaricata, la chiave è la stessa');
  Self.ExpectNumber(32, Length(Secret), 'lunghezza della chiave');
  Activation.ExpectText('href="otpauth://totp/La%20bottega:prova?secret=' + Secret
    + '&amp;issuer=La%20bottega&amp;algorithm=SHA1&amp;digits=6&amp;period=30"');
  FVisitor.Get('admin/attiva').ExpectText('<code id="segreto">' + Secret + '</code>');
  Activation.ExpectText('è obbligatorio');
  FVisitor.Get('admin/attiva').ExpectHeader('Cache-Control', 'no-store');
  Self.Check('attivazione: la pagina porta il codice QR dell indirizzo (un disegno SVG col suo bordo), da inquadrare col telefono');
  Self.Expect(HasMatch(Activation.Body, '<div id="codice-qr" class="codice-qr"><svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 [0-9]* [0-9]*" .*aria-label="Codice QR">.*<path fill="#000" d="M4 4h7v1h-7z'),
    'nella pagina non c''è il disegno del codice QR');
  Self.Check('attivazione: un codice sbagliato è rifiutato (422) e non fa entrare');
  Self.ExpectEquals('422 ', Self.Submit(FVisitor, 'admin/attiva', ['codice=000000']), 'attivazione col codice sbagliato');
  FLast.ExpectText('Codice non valido');
  Self.ExpectEquals('302 /admin/entra', Self.Go(FVisitor, 'admin/prodotti/2'), 'un prodotto dopo il codice sbagliato');
  Outcome1 := Self.Submit(FVisitor, 'admin/attiva', ['codice=' + Self.TotpCode('prova')]);
  Reserve := Self.ReserveCodes(FVisitor);
  Self.Check('attivazione: col codice giusto è attivo e l amministratore è dentro; i dieci codici di riserva si vedono una volta sola, e nella base ci sono solo le impronte');
  Self.ExpectEquals('302 /admin/profilo', Outcome1, 'attivazione col codice giusto');
  Self.ExpectNumber(10, Words(Reserve).Count, 'codici di riserva mostrati');
  Self.ExpectEquals('', Self.ReserveCodes(FVisitor), 'codici di riserva alla seconda lettura del profilo');
  FVisitor.Get('admin/profilo').ExpectText('<b id="codici-rimasti">10</b>');
  FVisitor.Get('admin/ordini').ExpectStatus(200);
  Self.Expect(not Self.InDatabaseFiles('base.sqlite', Word(Reserve, 0)), 'un codice di riserva è nella base in chiaro');
  Self.Check('accesso: nome e parola, poi il codice; e si torna all ultimo indirizzo chiesto prima di entrare (una volta sola: poi alla pagina del ruolo)');
  Self.ExpectEquals('302 /admin/codice', Self.Submit(FVisitor, 'admin/entra', ['nome=prova', 'parola=parola-solo-per-la-prova']), 'nome e parola');
  FVisitor.Get('admin/codice').ExpectText('Codice di verifica');
  Self.ExpectEquals('302 /admin/prodotti/2', Self.Submit(FVisitor, 'admin/codice', ['codice=' + Self.TotpCode('prova')]), 'il codice, con l''indirizzo chiesto prima');
  Self.ExpectEquals('302 /admin/ordini', Self.Enter(FVisitor, 'prova', 'parola-solo-per-la-prova'), 'un secondo ingresso');
  Self.Leave(FVisitor);
  Self.FreshToken(FVisitor, 'admin/entra');
  Self.Check('codice: uno sbagliato è rifiutato (401) e non fa entrare; quello giusto sì, ma una volta sola');
  Self.ExpectEquals('302 /admin/codice', Self.Submit(FVisitor, 'admin/entra', ['nome=prova', 'parola=parola-solo-per-la-prova']), 'nome e parola');
  Self.ExpectEquals('401 ', Self.Submit(FVisitor, 'admin/codice', ['codice=000000']), 'il codice sbagliato');
  FLast.ExpectText('Codice non valido');
  Self.ExpectEquals('302 /admin/entra', Self.Go(FVisitor, 'admin/ordini'), 'gli ordini dopo il codice sbagliato');
  OneTimeCode := Self.TotpCode('prova');
  Self.ExpectEquals('302 /admin/ordini', Self.Submit(FVisitor, 'admin/codice', ['codice=' + OneTimeCode]), 'il codice giusto');
  Self.Leave(FVisitor);
  Self.FreshToken(FVisitor, 'admin/entra');
  Self.ExpectEquals('302 /admin/codice', Self.Submit(FVisitor, 'admin/entra', ['nome=prova', 'parola=parola-solo-per-la-prova']), 'nome e parola, di nuovo');
  Self.ExpectEquals('401 ', Self.Submit(FVisitor, 'admin/codice', ['codice=' + OneTimeCode]), 'lo stesso codice una seconda volta');
  Self.Check('codice di riserva: vale al posto di quello del telefono (anche scritto in maiuscolo), una volta sola');
  One := Word(Reserve, 0);
  Self.ExpectEquals('302 /admin/ordini', Self.Submit(FVisitor, 'admin/codice', ['codice=' + UpperCase(One)]), 'il codice di riserva in maiuscolo');
  FVisitor.Get('admin/profilo').ExpectText('<b id="codici-rimasti">9</b>');
  Self.Leave(FVisitor);
  Self.FreshToken(FVisitor, 'admin/entra');
  Self.ExpectEquals('302 /admin/codice', Self.Submit(FVisitor, 'admin/entra', ['nome=prova', 'parola=parola-solo-per-la-prova']), 'nome e parola');
  Self.ExpectEquals('401 ', Self.Submit(FVisitor, 'admin/codice', ['codice=' + One]), 'il codice di riserva una seconda volta');
  Self.ExpectEquals('302 /admin/ordini', Self.Submit(FVisitor, 'admin/codice', ['codice=' + Self.TotpCode('prova')]), 'il codice del telefono');
  Self.FreshToken(FVisitor, 'admin/profilo');
  Self.Check('profilo: i codici di riserva si rifanno ridando un codice del telefono');
  Self.Submit(FVisitor, 'admin/profilo/fattore', ['azione=codici', 'codice=000000']);
  FLast.ExpectText('Codice non valido');
  Self.ExpectEquals('302 /admin/profilo', Self.Submit(FVisitor, 'admin/profilo/fattore', ['azione=codici', 'codice=' + Self.TotpCode('prova')]), 'codici rifatti');
  NewReserve := Self.ReserveCodes(FVisitor);
  Self.ExpectNumber(10, Words(NewReserve).Count, 'codici di riserva nuovi');
  Self.Expect(Word(NewReserve, 1) <> Word(Reserve, 1), 'i codici di riserva nuovi sono quelli di prima');
  FVisitor.Get('admin/profilo').ExpectText('<b id="codici-rimasti">10</b>');
  Self.Check('registro: l attivazione del secondo fattore');
  FVisitor.Get('admin/registro?gruppo=accesso').ExpectText('<td>prova</td><td>accesso.fattore-attivato</td><td>prova</td>');
  Self.Check('accesso: l identificativo di sessione è stato rinnovato');
  Self.Expect(SessionBefore <> '', 'prima dell''accesso non c''era una sessione');
  Self.Expect(FVisitor.Cookie('PSPSESSIONID') <> SessionBefore, 'la sessione ha l''identificativo di prima');

  Self.FreshToken(FVisitor, 'admin/ordini');
  Orders := FVisitor.Get('admin/ordini');
  Self.Check('ordini: l ordine appena fatto è in tabella');
  Orders.ExpectText('admin/ordini/' + FOrderCode).ExpectText('Anna Rossi').ExpectText('38,70 €');
  Self.Check('ordine: dettaglio');
  FVisitor.Get('admin/ordini/' + FOrderCode).ExpectText('<option selected>da pagare alla consegna</option>');
  Self.Check('ordine: stato cambiato');
  Self.ExpectEquals('302 /admin/ordini/' + FOrderCode, Self.Submit(FVisitor, 'admin/ordini/' + FOrderCode, ['stato=spedito']), 'cambio di stato');
  FVisitor.Get('admin/ordini/' + FOrderCode).ExpectText('<option selected>spedito</option>');
  Self.Check('ordine: stato inventato rifiutato');
  Self.Submit(FVisitor, 'admin/ordini/' + FOrderCode, ['stato=regalato']);
  FVisitor.Get('admin/ordini/' + FOrderCode).ExpectText('<option selected>spedito</option>');
  Self.Check('ordine inesistente: 404');
  FVisitor.Get('admin/ordini/BT0000-99999').ExpectStatus(404);
end;


{ Prodotti e foto dall'amministrazione. }
procedure TBottegaLiveTests.ProductsAndPhotos;
var
  Images, Turned, Lossy, Straight, GoodOriginal, Script, Orphan, Total: string;
  Shop: TTestResponse;
  Index, ExitCode: Int;
begin
  Images := FSiteFolder + '/../../tests/immagini';
  Turned := FileText(Images + '/girata.jpg');
  Lossy := FileText(Images + '/perdita.webp');
  Straight := FileText(Images + '/dritta.jpg');
  Self.Check('prodotti: tabella con le azioni');
  FVisitor.Get('admin/prodotti').ExpectCount('>Modifica</a>', 20);
  { l'elenco è del DAO generico (TProdottoDao.PerTabella): l'ordine per categoria attraversa il legame,
    e la categoria di ogni riga arriva con la riga }
  Self.Check('prodotti: ordinati per categoria, attraverso il legame');
  Self.ExpectEquals('Cancelleria|Giardino',
    TextBetween(FVisitor.Get('admin/prodotti?o=categoria').Between('<tbody>', '</tr>'), '</td><td>', '</td>') + '|'
    + TextBetween(FVisitor.Get('admin/prodotti?o=categoria&d=giu').Between('<tbody>', '</tr>'), '</td><td>', '</td>'),
    'la categoria della prima riga, nei due versi');
  Self.Check('prodotti: ordinati per il prezzo che la colonna mostra');
  Self.ExpectEquals('3,50 €', TextBetween(FVisitor.Get('admin/prodotti?o=prezzo').Between('<tbody>', '</tr>'), 'class="numero">', '</td>'),
    'il prezzo più basso in cima');
  { un prodotto senza categoria (NULL: un numero che non c'è la base non lo accetta più, migrazione 019):
    l'elenco lo mostra lo stesso, con la cella vuota (TProdottoDao.PerTabella dice LeftJoin), ordinando per
    categoria viene per primo, e il totale lo conta qualunque colonna ordini }
  Self.Check('prodotti: chi non ha una categoria resta nell''elenco');
  Total := FirstMatch(FVisitor.Get('admin/prodotti?o=categoria').Body, '[0-9]+ prodotti, pagina 1 di [0-9]+');
  Self.Expect(Total <> '', 'nell''elenco non c''è il totale dei prodotti');
  Script := FDataFolder + '/senza-categoria.py';
  PutFile(Script, 'import sqlite3, sys' + #10
    + 'base = sqlite3.connect(sys.argv[1], timeout=5)' + #10
    + 'base.execute("update prodotti set categoria_id = case when categoria_id is null then 2 end where id = 20")' + #10
    + 'base.commit()' + #10
    + 'print(base.execute("select nome from prodotti where id = 20 and coalesce(categoria_id, 2) = 2").fetchone()[0])' + #10);
  Orphan := WithoutLineEnds(CommandOutput(['python3', Script, FTotpBase], ExitCode));
  Self.Expect((ExitCode = 0) and (Orphan <> ''), 'senza-categoria.py: ' + Orphan);
  Shop := FVisitor.Get('admin/prodotti?o=categoria');
  Self.ExpectEquals('<tr><td>' + Orphan + '</td><td></td>', Copy(Shop.Between('<tbody>', '</tr>'), 0, Length('<tr><td>' + Orphan + '</td><td></td>')),
    'la prima riga: il prodotto senza categoria, con la cella vuota');
  Shop.ExpectCount('>Modifica</a>', 20).ExpectText('>' + Total + '.<');
  FVisitor.Get('admin/prodotti?o=categoria&d=giu').ExpectText('>' + Total + '.<');
  FVisitor.Get('admin/prodotti?o=nome').ExpectText('>' + Total + '.<');
  FVisitor.Get('admin/prodotti?o=prezzo').ExpectText('>' + Total + '.<');
  FVisitor.Get('admin/prodotti?o=giacenza').ExpectText('>' + Total + '.<');
  { e torna com'era: le pagine del negozio lo vogliono con la sua categoria }
  CommandOutput(['python3', Script, FTotpBase], ExitCode);
  Self.ExpectEquals('Cancelleria', TextBetween(FVisitor.Get('admin/prodotti?o=categoria').Between('<tbody>', '</tr>'), '</td><td>', '</td>'),
    'dopo, la prima riga ha di nuovo una categoria');
  Self.Check('prodotto: il modulo ha i valori attuali');
  FVisitor.Get('admin/prodotti/2').ExpectText('name="prezzo" value="34,00"');
  Self.Check('prodotto: prezzo sbagliato rifiutato');
  Self.Submit(FVisitor, 'admin/prodotti/2', ['nome=Tagliere', 'prezzo=tanto', 'giacenza=5']);
  FLast.ExpectText('Scrivi un prezzo');
  Self.Check('prodotto: salvato');
  Self.ExpectEquals('302 /admin/prodotti/1', Self.SaveProduct('1', ['descrizione=Nuova descrizione', 'prezzo=€ 61,5', 'giacenza= 7 ']), 'salvataggio del prodotto 1');
  Self.Check('prodotto: il negozio mostra il prezzo nuovo');
  FVisitor.Get('cucina/padella-in-ferro-28-cm').ExpectText('61,50 €').ExpectText('Nuova descrizione');
  Self.Check('caratteristiche: il modulo le mostra una per riga');
  FVisitor.Get('admin/prodotti/1').ExpectText('name="caratteristiche"').ExpectText('Materiale: ').ExpectText(#10 + 'Provenienza: ').ExpectText(#10 + 'Garanzia: 2 anni</textarea>');
  Self.Check('caratteristiche: una cambiata, una nuova, le altre tolte: la lista la scrive la sessione');
  Self.ExpectEquals('302 /admin/prodotti/1', Self.SaveProduct('1', ['con_caratteristiche=1',
    'caratteristiche=Materiale: ferro battuto' + #13#10 + #13#10 + 'Garanzia: dieci anni']), 'salvataggio delle caratteristiche');
  FVisitor.Get('admin/prodotti/1').ExpectText('Materiale: ferro battuto' + #10 + 'Garanzia: dieci anni</textarea>');
  Self.Check('caratteristiche: il negozio mostra le nuove e non quelle tolte');
  FVisitor.Get('cucina/padella-in-ferro-28-cm').ExpectText('<th>Materiale</th><td>ferro battuto</td>')
    .ExpectText('<th>Garanzia</th><td>dieci anni</td>').ExpectNoText('<th>Provenienza</th>').ExpectNoText('2 anni').ExpectCount('<tr><th>', 2);
  Self.Check('foto: prima è quella disegnata');
  Self.ExpectEquals('image/svg+xml', Self.PhotoType('foto/1/1'), 'tipo della foto');
  Self.Check('foto: caricata (un JPEG girato dalla fotocamera, dichiarato come PNG)');
  Self.ExpectEquals('302 /admin/prodotti/1', Self.UploadPhoto('girata.jpg', Turned, 'image/png', '1'), 'caricamento');
  Self.ExpectEquals('foto-1-grande.jpg foto-1-media.jpg foto-1-mini.jpg originale-foto-1.jpg ', Self.UploadedNames(), 'file caricati');
  Self.Expect(FileText(Self.Uploaded('originale-foto-1.jpg')) = Turned, 'l''originale conservato non è il file caricato');
  Self.Check('foto: miniatura e media quadrate, grande intera; raddrizzate, mai ingrandite');
  Self.ExpectEquals('160x160 320x320 320x480', JpegSize(Self.Uploaded('foto-1-mini.jpg')) + ' ' + JpegSize(Self.Uploaded('foto-1-media.jpg'))
    + ' ' + JpegSize(Self.Uploaded('foto-1-grande.jpg')), 'misure di miniatura, media e grande');
  Self.Check('foto: i dati della fotocamera non passano');
  Self.Expect(Pos('Fotocamera di prova', Turned) >= 0, 'il file di prova non ha i dati della fotocamera');
  Self.Expect(Pos('Fotocamera di prova', FileText(Self.Uploaded('foto-1-grande.jpg'))) < 0, 'i dati della fotocamera sono nella foto grande');
  Self.Check('foto: il negozio serve la misura chiesta');
  Self.ExpectEquals('image/jpeg', Self.PhotoType('foto/1/1/mini'), 'tipo della miniatura');
  Self.ExpectServed('foto/1/1/mini', 'foto-1-mini.jpg');
  Self.ExpectServed('foto/1/1', 'foto-1-media.jpg');
  Self.ExpectServed('foto/1/1/grande', 'foto-1-grande.jpg');
  Self.ExpectServed('foto/1/1/inventata', 'foto-1-media.jpg');
  Self.Check('foto: le pagine usano la miniatura e la grande');
  FVisitor.Get('cucina/padella-in-ferro-28-cm').ExpectText('href="foto/1/1/grande"').ExpectText('src="foto/1/1/mini"');
  Self.Check('foto: con una caricata il negozio non mostra più le disegnate');
  FVisitor.Get('cucina/padella-in-ferro-28-cm').ExpectCount('data-foto=', 1);
  Self.ExpectEquals('image/jpeg', Self.PhotoType('foto/1/3/mini'), 'tipo di una posizione che non c''è');
  Self.Check('foto: una seconda (WebP) si aggiunge in fondo');
  Self.ExpectEquals('302 /admin/prodotti/1', Self.UploadPhoto('perdita.webp', Lossy, 'image/webp', '1'), 'caricamento');
  Self.ExpectEquals('300x300', JpegSize(Self.Uploaded('foto-2-media.jpg')), 'misure della media');
  Self.ExpectNumber(8, Self.UploadedCount(), 'file caricati');
  Self.Expect(FileText(Self.Uploaded('originale-foto-2.webp')) = Lossy, 'l''originale conservato non è il file caricato');
  FVisitor.Get('cucina/padella-in-ferro-28-cm').ExpectCount('data-foto=', 2);
  Self.ExpectServed('foto/1/2/mini', 'foto-2-mini.jpg');
  Self.Check('foto: l originale non lo serve nessun indirizzo');
  FVisitor.Get('caricati/originale-foto-2.webp').ExpectStatus(404);
  FVisitor.Get('originale-foto-2.webp').ExpectStatus(404);
  Self.ExpectEquals('image/jpeg', Self.PhotoType('foto/1/2/originale'), 'tipo di una misura inventata');
  Self.Check('foto: un file che non è un immagine rifiutato, anche se dichiarato tale');
  Self.UploadPhoto('context.xml', FileText(FSiteFolder + '/context.xml'), 'image/png', '2');
  FVisitor.Get('admin/prodotti/2').ExpectText('Scegli una foto JPEG, PNG o WebP');
  Self.ExpectNumber(8, Self.UploadedCount(), 'file caricati');
  Self.Check('foto: troppo piccola rifiutata');
  Self.UploadPhoto('tavolozza.gif', FileText(Images + '/tavolozza.gif'), 'image/gif', '2');
  Self.UploadPhoto('animata.webp', FileText(Images + '/animata.webp'), 'image/webp', '2');
  FVisitor.Get('admin/prodotti/2').ExpectText('troppo piccola');
  Self.ExpectNumber(8, Self.UploadedCount(), 'file caricati');
  Self.Check('foto: una rotta rifiutata, senza lasciare file né righe');
  Self.UploadPhoto('tronca.jpg', Copy(Straight, 0, 1500), 'image/jpeg', '1');
  FVisitor.Get('admin/prodotti/1').ExpectText('non si legge');
  Self.ExpectNumber(8, Self.UploadedCount(), 'file caricati');
  FVisitor.Get('cucina/padella-in-ferro-28-cm').ExpectCount('data-foto=', 2);
  Self.Check('foto: spostata, la seconda diventa la prima');
  Self.ExpectEquals('302 /admin/prodotti/1', Self.Submit(FVisitor, 'admin/prodotti/1', ['azione=foto-giu', 'posizione=1']), 'spostamento');
  Self.ExpectServed('foto/1/1/mini', 'foto-2-mini.jpg');
  Self.ExpectServed('foto/1/2/mini', 'foto-1-mini.jpg');
  FVisitor.Get('admin/prodotti/1').ExpectText('Foto spostata');
  Self.Check('foto: la prima non sale oltre');
  Self.Submit(FVisitor, 'admin/prodotti/1', ['azione=foto-su', 'posizione=1']);
  FVisitor.Get('admin/prodotti/1').ExpectNoText('Foto spostata');
  Self.ExpectServed('foto/1/1/mini', 'foto-2-mini.jpg');
  Self.Check('foto: rimessa al suo posto');
  Self.Submit(FVisitor, 'admin/prodotti/1', ['azione=foto-su', 'posizione=2']);
  Self.ExpectServed('foto/1/1/mini', 'foto-1-mini.jpg');
  Self.ExpectNumber(8, Self.UploadedCount(), 'file caricati');
  Self.Check('foto: una posizione che non c è, o di un altro prodotto, non tocca nulla');
  Self.Submit(FVisitor, 'admin/prodotti/2', ['azione=togli-foto', 'posizione=1']);
  Self.Submit(FVisitor, 'admin/prodotti/1', ['azione=togli-foto', 'posizione=9']);
  FVisitor.Get('admin/prodotti/1').ExpectText('Quella foto non c’è più');
  Self.ExpectNumber(8, Self.UploadedCount(), 'file caricati');
  Self.Check('foto: misure rifatte dagli originali');
  DeleteTree(Self.Uploaded('foto-1-mini.jpg'));
  Self.ExpectEquals('302 /admin/prodotti/1', Self.Submit(FVisitor, 'admin/prodotti/1', ['azione=rigenera']), 'misure rifatte');
  Self.ExpectEquals('160x160', JpegSize(Self.Uploaded('foto-1-mini.jpg')), 'misure della miniatura rifatta');
  FVisitor.Get('admin/prodotti/1').ExpectText('Originale: 400 × 300 punti').ExpectText('Originale: 320 × 480 punti');
  Self.Check('foto: rifatte tutte in una volta');
  DeleteTree(Self.Uploaded('foto-2-media.jpg'));
  DeleteTree(Self.Uploaded('foto-2-grande.jpg'));
  Self.ExpectEquals('302 /admin/prodotti', Self.Submit(FVisitor, 'admin/prodotti', ['azione=rigenera', 'da=1']), 'tutte le misure rifatte');
  Self.ExpectEquals('300x300 400x300', JpegSize(Self.Uploaded('foto-2-media.jpg')) + ' ' + JpegSize(Self.Uploaded('foto-2-grande.jpg')), 'misure rifatte');
  FVisitor.Get('admin/prodotti').ExpectText('Foto rifatte: 2. Originali non leggibili: 0.');
  Self.Check('foto: un originale rovinato non cancella le misure che ci sono');
  GoodOriginal := FileText(Self.Uploaded('originale-foto-2.webp'));
  PutFile(Self.Uploaded('originale-foto-2.webp'), Copy(GoodOriginal, 0, 200));
  Self.Submit(FVisitor, 'admin/prodotti/1', ['azione=rigenera']);
  FVisitor.Get('admin/prodotti/1').ExpectText('Rifatte 1 foto su 2');
  Self.ExpectEquals('300x300', JpegSize(Self.Uploaded('foto-2-media.jpg')), 'misure della media, che c''era');
  PutFile(Self.Uploaded('originale-foto-2.webp'), GoodOriginal);
  Self.Check('foto: senza foto caricate non c è il pulsante');
  FVisitor.Get('admin/prodotti/2').ExpectNoText('Rifai le misure dagli');
  Self.Check('foto: al massimo otto');
  for Index := 3 to 8 do
    Self.UploadPhoto('dritta.jpg', Straight, 'image/jpeg', '1');
  Self.ExpectNumber(32, Self.UploadedCount(), 'file caricati con otto foto');
  Self.UploadPhoto('dritta.jpg', Straight, 'image/jpeg', '1');
  FVisitor.Get('admin/prodotti/1').ExpectText('al massimo 8 foto');
  Self.ExpectNumber(32, Self.UploadedCount(), 'file caricati dopo la nona');
  Self.Check('foto: tolta una, restano le altre');
  Self.Submit(FVisitor, 'admin/prodotti/1', ['azione=togli-foto', 'posizione=1']);
  Self.ExpectNumber(28, Self.UploadedCount(), 'file caricati');
  Self.Expect(GetFileKind(Self.Uploaded('originale-foto-1.jpg')) <> fkFile, 'l''originale della foto tolta c''è ancora');
  Self.ExpectServed('foto/1/1/mini', 'foto-2-mini.jpg');
  Self.Check('foto: tolte tutte, tornano quelle disegnate');
  for Index := 1 to 7 do
    Self.Submit(FVisitor, 'admin/prodotti/1', ['azione=togli-foto', 'posizione=1']);
  Self.ExpectEquals('image/svg+xml', Self.PhotoType('foto/1/1/mini'), 'tipo della foto');
  Self.ExpectNumber(0, Self.UploadedCount(), 'file caricati');
  Shop := FVisitor.Get('cucina/padella-in-ferro-28-cm');
  Shop.ExpectCount('data-foto=', 4);
end;

{ Catalogo: categorie e prodotti creati dall'amministrazione; un prodotto non si cancella, si toglie
  dalla vendita. }
procedure TBottegaLiveTests.CategoriesAndNewProducts;
var
  Created, NewProduct, Double, DoubleNumber, Board, OpenedVersion, SavedVersion, Script, Refused, Before: string;
  ExitCode: Int;
  Kept: TTestResponse;
begin
  Self.Check('categoria: creata, in fondo al menu, con l indirizzo ricavato dal nome');
  Self.ExpectEquals('302 /admin/categorie', Self.Submit(FVisitor, 'admin/categorie', ['azione=crea', 'nome=Tessili per la casa', 'slug=', 'descrizione=Lino e cotone']), 'categoria creata');
  FVisitor.Get('categoria/tessili-per-la-casa').ExpectStatus(200);
  FVisitor.Get('/').ExpectText('categoria/tessili-per-la-casa');
  Self.Check('categoria: indirizzo doppio, riservato o malformato rifiutato');
  Self.Submit(FVisitor, 'admin/categorie', ['azione=crea', 'nome=Altra', 'slug=cucina']);
  FLast.ExpectText('ha già questo indirizzo');
  Self.Submit(FVisitor, 'admin/categorie', ['azione=crea', 'nome=Altra', 'slug=admin']);
  FLast.ExpectText('non una parola già usata');
  Self.Submit(FVisitor, 'admin/categorie', ['azione=crea', 'nome=Altra', 'slug=Con Spazi']);
  FLast.ExpectText('Da 2 a 40');
  Self.ExpectNumber(5, AllMatches(FVisitor.Get('admin/categorie').Body, 'href="admin/categorie/[0-9]').Count, 'categorie nell''elenco');
  Self.Check('prodotto: dati sbagliati nel nuovo rifiutati');
  Self.Submit(FVisitor, 'admin/prodotti/nuovo', ['nome=', 'categoria=99', 'prezzo=gratis', 'giacenza=-1', 'peso=x', 'colore=rosso']);
  FLast.ExpectText('Scrivi il nome').ExpectText('Scegli una categoria').ExpectText('Scrivi un prezzo').ExpectText('Un colore come');
  Self.ExpectEquals('43 prodotti', FirstMatch(FVisitor.Get('admin/prodotti').Body, '[0-9]* prodotti'), 'conto dei prodotti');
  Created := Self.Submit(FVisitor, 'admin/prodotti/nuovo', ['nome=Tovaglia di lino', 'categoria=5', 'descrizione=Lino lavato, 140 × 240',
    'prezzo=39', 'giacenza=4', 'peso=600', 'colore=#aabbcc']);
  NewProduct := AfterLast(Created, '/');
  Self.Check('prodotto: creato');
  Self.Expect(HasMatch(Created, '^302 /admin/prodotti/[0-9]+$'), 'l''esito della creazione è "' + Created + '"');
  FVisitor.Get('admin/prodotti/' + NewProduct).ExpectText('ancora fuori vendita');
  Self.Check('prodotto: nasce fuori vendita, il negozio non lo conosce');
  FVisitor.Get('tessili-per-la-casa/tovaglia-di-lino').ExpectStatus(404);
  FVisitor.Get('prodotto/' + NewProduct).ExpectStatus(404);
  FVisitor.Get('categoria/tessili-per-la-casa').ExpectNoText('Tovaglia');
  Self.Expect(HasMatch(FVisitor.Get('admin/prodotti?o=nome&d=giu').Body, '<td>Tovaglia di lino</td>.*<td>fuori vendita</td>'),
    'nell''elenco la tovaglia non è «fuori vendita»');
  Self.Submit(FVisitor, 'carrello', ['azione=aggiungi', 'id=' + NewProduct, 'quanti=1']);
  Self.Expect(FLast.Status <> 500, 'mettere nel carrello un prodotto fuori vendita dà 500');
  FVisitor.Get('carrello').ExpectNoText('Tovaglia');
  Self.Check('prodotto: messo in vendita, col suo indirizzo e la foto disegnata del suo colore');
  Self.ExpectEquals('302 /admin/prodotti/' + NewProduct, Self.SaveProduct(NewProduct, ['in_vendita=1']), 'messa in vendita');
  FVisitor.Get('tessili-per-la-casa/tovaglia-di-lino').ExpectText('<h1>Tovaglia di lino</h1>');
  FVisitor.Get('categoria/tessili-per-la-casa').ExpectText('Tovaglia di lino');
  Self.Stranger().Get('foto/' + NewProduct + '/1').ExpectText('fill="#aabbcc"');
  { le etichette: un legame molti a molti. Il modulo le porta come testo, il DAO cambia la lista,
    la sessione aggiunge e toglie le righe della tabella di mezzo }
  Self.Check('prodotto: le etichette del modulo arrivano alla pagina, una tolta sparisce, quelle degli altri restano');
  Self.ExpectEquals('302 /admin/prodotti/' + NewProduct, Self.SaveProduct(NewProduct, ['con_etichette=1', 'etichette=Regalo, lino , regalo']), 'etichette scritte');
  FVisitor.Get('tessili-per-la-casa/tovaglia-di-lino').ExpectText('<p class="etichette"><a href="etichetta/lino">lino</a>, <a href="etichetta/regalo">regalo</a></p>');
  FVisitor.Get('admin/prodotti/' + NewProduct).ExpectText('name="etichette" value="lino, regalo"');
  { la pagina di un'etichetta: una query con un nome (context.xml) attraverso il legame molti a molti }
  Self.Check('etichetta: la sua pagina elenca i prodotti che la portano, e solo quelli');
  FVisitor.Get('etichetta/regalo').ExpectText('<h1>Etichetta: regalo</h1>').ExpectText('Tovaglia di lino').ExpectText('2 prodotti con questa etichetta');
  FVisitor.Get('etichetta/lino').ExpectText('Tovaglia di lino').ExpectText('1 prodotti con questa etichetta');
  FVisitor.Get('etichetta/fatto%20a%20mano').ExpectText('2 prodotti con questa etichetta').ExpectNoText('Tovaglia');
  FVisitor.Get('etichetta/mai-vista').ExpectStatus(404);
  Self.SaveProduct(NewProduct, ['con_etichette=1', 'etichette=lino']);
  FVisitor.Get('etichetta/regalo').ExpectText('1 prodotti con questa etichetta').ExpectNoText('Tovaglia');
  FVisitor.Get('tessili-per-la-casa/tovaglia-di-lino').ExpectText('<p class="etichette"><a href="etichetta/lino">lino</a></p>');
  { chi salva senza quel campo non le tocca }
  Self.SaveProduct(NewProduct, ['peso=600']);
  FVisitor.Get('tessili-per-la-casa/tovaglia-di-lino').ExpectText('<p class="etichette"><a href="etichetta/lino">lino</a></p>');
  FVisitor.Get('admin/prodotti/2').ExpectText('name="etichette" value="fatto a mano, regalo"');
  { l'annullamento: il servizio (TProductService.SaveProduct, [Transactional]) scrive il prodotto, le
    caratteristiche e per ultime le etichette. Qui la base rifiuta un'etichetta (un trigger messo
    dalla prova): ciò che era già stato scritto, nome e caratteristiche, deve tornare com'era }
  Self.Check('prodotto: se il salvataggio fallisce a metà non resta scritto nulla');
  Script := FDataFolder + '/refuse_tag.py';
  PutFile(Script, 'import sqlite3, sys' + #10
    + 'base = sqlite3.connect(sys.argv[1], timeout=5)' + #10
    + 'if sys.argv[2] == "on":' + #10
    + '    base.execute("create trigger refuse_broken_tag before insert on etichette when new.nome = ''broken'' "' + #10
    + '                 "begin select raise(abort, ''tag refused by the test''); end")' + #10
    + '    base.execute("create trigger refuse_broken_row before insert on ordini_righe when new.nome = ''Tovaglia di lino'' "' + #10
    + '                 "begin select raise(abort, ''order row refused by the test''); end")' + #10
    + 'elif sys.argv[2] == "off":' + #10
    + '    base.execute("drop trigger refuse_broken_tag")' + #10
    + '    base.execute("drop trigger refuse_broken_row")' + #10
    + 'base.commit()' + #10
    + 'if sys.argv[2] == "count":' + #10
    + '    one = lambda text, *values: base.execute(text, values).fetchone()[0]' + #10
    + '    print("%s products, stock %s, %s orders, %s rows" % (one("select count(*) from prodotti where nome = ?", sys.argv[3]),' + #10
    + '          one("select coalesce(sum(giacenza), 0) from prodotti where nome = ?", sys.argv[3]),' + #10
    + '          one("select count(*) from ordini"), one("select count(*) from ordini_righe")))' + #10
    + 'else:' + #10
    + '    print(base.execute("select count(*) from sqlite_master where name like ''refuse_broken_%''").fetchone()[0])' + #10);
  Self.ExpectEquals('2', WithoutLineEnds(CommandOutput(['python3', Script, FTotpBase, 'on'], ExitCode)), 'il trigger della prova');
  Refused := Self.SaveProduct(NewProduct, ['nome=Tovaglia rovinata', 'con_caratteristiche=1', 'caratteristiche=Tessuto: lino',
    'con_etichette=1', 'etichette=lino, broken']);
  Self.ExpectEquals('500', Word(Refused, 0), 'il salvataggio con l''etichetta rifiutata');
  Self.ExpectEquals('0', WithoutLineEnds(CommandOutput(['python3', Script, FTotpBase, 'off'], ExitCode)), 'il trigger tolto');
  Kept := FVisitor.Get('admin/prodotti/' + NewProduct);
  Kept.ExpectText('name="nome" value="Tovaglia di lino"').ExpectNoText('Tovaglia rovinata').ExpectNoText('Tessuto: lino')
    .ExpectText('name="etichette" value="lino"');
  FVisitor.Get('tessili-per-la-casa/tovaglia-di-lino').ExpectText('<h1>Tovaglia di lino</h1>');
  { e dopo il sito salva come prima: la transazione fallita non ha lasciato nulla sulla connessione }
  Self.ExpectEquals('302 /admin/prodotti/' + NewProduct, Self.SaveProduct(NewProduct, ['peso=600']), 'un salvataggio dopo quello fallito');
  { lo stesso per un prodotto nuovo (TProductService.CreateProduct): la riga, il suo indirizzo e le
    etichette sono tutto o niente }
  Self.Check('prodotto: se la creazione fallisce a metà il prodotto non nasce');
  Self.ExpectEquals('0 products, stock 0', Copy(WithoutLineEnds(CommandOutput(['python3', Script, FTotpBase, 'count', 'Tovaglia fantasma'], ExitCode)), 0, 19), 'prima');
  Self.ExpectEquals('2', WithoutLineEnds(CommandOutput(['python3', Script, FTotpBase, 'on'], ExitCode)), 'i trigger della prova');
  Refused := Self.Submit(FVisitor, 'admin/prodotti/nuovo', ['nome=Tovaglia fantasma', 'categoria=5', 'prezzo=1', 'giacenza=3', 'peso=0',
    'colore=#aabbcc', 'con_etichette=1', 'etichette=lino, broken']);
  Self.ExpectEquals('500', Word(Refused, 0), 'la creazione con l''etichetta rifiutata');
  Self.ExpectEquals('0 products, stock 0', Copy(WithoutLineEnds(CommandOutput(['python3', Script, FTotpBase, 'count', 'Tovaglia fantasma'], ExitCode)), 0, 19), 'dopo');
  Self.ExpectEquals('44 prodotti', FirstMatch(FVisitor.Get('admin/prodotti').Body, '[0-9]* prodotti'), 'conto dei prodotti');
  { e per un ordine (TOrdineDao.Scrivi): prima scendono le giacenze, poi nascono l'ordine e le sue
    righe. Qui la base rifiuta la riga: la giacenza deve tornare com'era, e l'ordine non c'è }
  Self.Check('ordine: se la scrittura fallisce a metà la giacenza torna com''era e l''ordine non nasce');
  Before := WithoutLineEnds(CommandOutput(['python3', Script, FTotpBase, 'count', 'Tovaglia di lino'], ExitCode));
  Self.ExpectEquals('1 products, stock 4', Copy(Before, 0, 19), 'la tovaglia prima dell''ordine');
  Self.Submit(FVisitor, 'carrello', ['azione=aggiungi', 'id=' + NewProduct, 'quanti=2']);
  FVisitor.Post('checkout', ['nome=Anna', 'cognome=Rossi', 'email=anna@example.com', 'indirizzo=Via Roma 1', 'cap=20100',
    'citta=Milano', 'provincia=mi', 'paese=IT']).ExpectRedirect(302, '/conferma');
  FVisitor.Post('conferma', ['sped=standard', 'modo=contrassegno']).ExpectStatus(500);
  Self.ExpectEquals(Before, WithoutLineEnds(CommandOutput(['python3', Script, FTotpBase, 'count', 'Tovaglia di lino'], ExitCode)), 'giacenza, ordini e righe dopo l''ordine fallito');
  Self.ExpectEquals('0', WithoutLineEnds(CommandOutput(['python3', Script, FTotpBase, 'off'], ExitCode)), 'i trigger tolti');
  { il carrello è rimasto: lo si vuota, e il sito continua come prima }
  FVisitor.Get('carrello').ExpectText('Tovaglia di lino');
  Self.Submit(FVisitor, 'carrello', ['azione=togli', 'id=' + NewProduct]);
  FVisitor.Get('carrello').ExpectNoText('Tovaglia');
  Self.Check('prodotto: un nome già usato dà un indirizzo diverso');
  Double := Self.Submit(FVisitor, 'admin/prodotti/nuovo', ['nome=Tovaglia di lino', 'categoria=5', 'prezzo=1', 'giacenza=0', 'peso=0', 'colore=#aabbcc']);
  DoubleNumber := AfterLast(Double, '/');
  FVisitor.Get('admin/prodotti/' + DoubleNumber);
  Self.ExpectEquals('302', Word(Self.SaveProduct(DoubleNumber, ['in_vendita=1']), 0), 'messa in vendita del doppio');
  FVisitor.Get('tessili-per-la-casa/tovaglia-di-lino-' + DoubleNumber).ExpectStatus(200);
  Self.SaveProduct(DoubleNumber, ['in_vendita=']);
  Self.Check('prodotto: nel carrello, poi tolto dalla vendita sparisce anche da lì');
  Self.Submit(FVisitor, 'carrello', ['azione=aggiungi', 'id=' + NewProduct, 'quanti=1']);
  FVisitor.Get('carrello').ExpectText('Tovaglia di lino');
  Self.ExpectEquals('302 /admin/prodotti/' + NewProduct, Self.SaveProduct(NewProduct, ['in_vendita=']), 'tolta dalla vendita');
  FVisitor.Get('carrello').ExpectNoText('Tovaglia');
  FVisitor.Get('tessili-per-la-casa/tovaglia-di-lino').ExpectStatus(404);
  Self.SaveProduct(NewProduct, ['in_vendita=1']);
  Self.Check('categoria: rinominata, i prodotti cambiano indirizzo e quello vecchio rimanda');
  { il modulo porta la versione della riga letta, in un campo nascosto: la manda chi salva }
  OpenedVersion := TextBetween(FVisitor.Get('admin/categorie/5').Body, 'name="versione" value="', '"');
  Self.ExpectEquals('302 /admin/categorie/5', Self.Submit(FVisitor, 'admin/categorie/5', ['nome=Tessili', 'slug=tessili', 'descrizione=Lino e cotone',
    'versione=' + OpenedVersion]), 'categoria rinominata');
  FVisitor.Get('tessili/tovaglia-di-lino').ExpectStatus(200);
  Self.Stranger().Get('tessili-per-la-casa/tovaglia-di-lino').ExpectRedirect(301, '/tessili/tovaglia-di-lino');
  FVisitor.Get('categoria/tessili').ExpectStatus(200);
  { il blocco ottimistico: una scheda aperta prima dell'ultima scrittura porta la versione vecchia }
  Self.Check('categoria: chi salva una scheda aperta prima dell''ultima modifica è rifiutato, e nulla cambia');
  SavedVersion := TextBetween(FVisitor.Get('admin/categorie/5').Body, 'name="versione" value="', '"');
  Self.ExpectEquals(IntToStr(StrToInt(OpenedVersion) + 1), SavedVersion, 'la versione dopo il salvataggio');
  Self.Submit(FVisitor, 'admin/categorie/5', ['nome=Stoffe', 'slug=stoffe', 'descrizione=Lino e cotone', 'versione=' + OpenedVersion]);
  Self.ExpectNumber(200, FLast.Status, 'il salvataggio con la versione vecchia');
  FLast.ExpectText('Qualcun altro ha cambiato questa categoria');
  FVisitor.Get('categoria/stoffe').ExpectStatus(404);
  FVisitor.Get('categoria/tessili').ExpectText('Tessili').ExpectNoText('Stoffe');
  Self.ExpectEquals('302 /admin/categorie/5', Self.Submit(FVisitor, 'admin/categorie/5', ['nome=Tessili', 'slug=tessili', 'descrizione=Lino e cotone',
    'versione=' + SavedVersion]), 'il salvataggio con la versione giusta');
  Self.Check('prodotto: spostato in un altra categoria');
  Self.ExpectEquals('302 /admin/prodotti/' + NewProduct, Self.SaveProduct(NewProduct, ['categoria=1']), 'spostamento');
  FVisitor.Get('cucina/tovaglia-di-lino').ExpectStatus(200);
  Self.Stranger().Get('tessili/tovaglia-di-lino').ExpectRedirect(301, '/cucina/tovaglia-di-lino');
  Self.SaveProduct(NewProduct, ['categoria=5']);
  Self.Check('categoria: spostata nel menu');
  Self.ExpectEquals('302 /admin/categorie', Self.Submit(FVisitor, 'admin/categorie', ['azione=su', 'id=5']), 'categoria spostata');
  Self.ExpectEquals('12354', Self.CategoryOrder(), 'ordine delle categorie');
  Self.Submit(FVisitor, 'admin/categorie', ['azione=su', 'id=1']);
  Self.ExpectEquals('12354', Self.CategoryOrder(), 'ordine delle categorie dopo aver spinto su la prima');
  Self.Check('categoria: piena non si toglie, vuota sì');
  Self.Submit(FVisitor, 'admin/categorie/5', ['azione=togli']);
  FVisitor.Get('admin/categorie/5').ExpectText('solo quando è vuota');
  Self.Submit(FVisitor, 'admin/categorie', ['azione=crea', 'nome=Vuota', 'slug=vuota']);
  Self.ExpectEquals('302 /admin/categorie', Self.Submit(FVisitor, 'admin/categorie/6', ['azione=togli']), 'categoria vuota tolta');
  FVisitor.Get('admin/categorie/6').ExpectStatus(404);
  FVisitor.Get('categoria/vuota').ExpectStatus(404);
  Board := FVisitor.Get('cucina/tagliere-in-ulivo').Between('name="id" value="', '"');
  Self.Check('prodotto già venduto: tolto dalla vendita, l ordine resta intero');
  Self.ExpectEquals('302 /admin/prodotti/' + Board, Self.SaveProduct(Board, ['in_vendita=']), 'tagliere tolto dalla vendita');
  FVisitor.Get('cucina/tagliere-in-ulivo').ExpectStatus(404);
  FVisitor.Get('listino?o=nome&d=giu').ExpectNoText('Tagliere in ulivo');
  FVisitor.Get('listino?o=nome&d=giu&p=2').ExpectNoText('Tagliere in ulivo');
  FVisitor.Get('admin/ordini/' + FOrderCode).ExpectText('Tagliere in ulivo').ExpectText('38,70');
  Self.SaveProduct(Board, ['in_vendita=1']);
  FVisitor.Get('cucina/tagliere-in-ulivo').ExpectStatus(200);
  Self.SaveProduct(NewProduct, ['in_vendita=']);
end;

procedure TBottegaLiveTests.ClosingTheArea;
begin
  Self.Check('senza token niente modifiche');
  FVisitor.Send('POST', 'admin/ordini/' + FOrderCode, 'application/x-www-form-urlencoded', 'stato=annullato').ExpectStatus(403);
  Self.Check('un altro visitatore non entra');
  Self.ExpectEquals('302 /admin/entra', Self.Go(FOtherVisitor, 'admin/ordini'), 'gli ordini a un altro visitatore');
  Self.Check('uscita: l area torna chiusa');
  Self.ExpectEquals('302 /', Self.Leave(FVisitor), 'uscita');
  Self.ExpectEquals('302 /admin/entra', Self.Go(FVisitor, 'admin/ordini'), 'gli ordini dopo l''uscita');
end;


{ Utenti e ruoli: il primo amministratore viene dall'ambiente, gli altri li crea lui. }
procedure TBottegaLiveTests.UsersAndRoles;
begin
  Self.FreshToken(FVisitor, 'admin/entra');
  Self.Check('utenti: entra il primo amministratore');
  Self.ExpectEquals('302 /admin/ordini', Self.Enter(FVisitor, 'prova', 'parola-solo-per-la-prova'), 'ingresso');
  FVisitor.Get('admin/utenti').ExpectText('>prova</a>').ExpectText('<td>amministratore</td>');
  Self.Check('utenti: parola corta, nome non valido, ruolo inventato rifiutati');
  Self.Submit(FVisitor, 'admin/utenti/nuovo', ['nome=Mario Rossi', 'ruolo=capo', 'parola=corta']);
  FLast.ExpectText('Almeno 10 caratteri').ExpectText('lettere minuscole, cifre').ExpectText('Scegli un ruolo');
  Self.Check('utenti: creato');
  Self.ExpectEquals('302 /admin/utenti', Self.Submit(FVisitor, 'admin/utenti/nuovo', ['nome=Magazzino', 'ruolo=ordini', 'parola=parola-del-magazzino']), 'utente creato');
  FVisitor.Get('admin/utenti').ExpectText('admin/utenti/2">magazzino</a>');
  Self.Check('utenti: nome doppio rifiutato');
  Self.Submit(FVisitor, 'admin/utenti/nuovo', ['nome=magazzino', 'ruolo=catalogo', 'parola=parola-del-magazzino']);
  FLast.ExpectText('già un utente con questo nome');
  Self.Check('utenti: non ci si toglie il comando da soli');
  Self.Submit(FVisitor, 'admin/utenti/1', ['ruolo=ordini', 'attivo=1']);
  FLast.ExpectText('Non puoi cambiare il tuo ruolo');
  Self.Submit(FVisitor, 'admin/utenti/1', ['ruolo=amministratore']);
  FLast.ExpectText('Non puoi cambiare il tuo ruolo');
  Self.Check('utenti: l impronta della parola non finisce in pagina');
  FVisitor.Get('admin/utenti/2').ExpectNoText('pbkdf2');
  FVisitor.Get('admin/utenti').ExpectNoText('pbkdf2');
  Self.Check('utenti: uno che non c è: 404');
  FVisitor.Get('admin/utenti/99').ExpectStatus(404);
  Self.Check('utenti: un campo in più nella richiesta non cambia ciò che il modulo non ha (il nome)');
  Self.ExpectEquals('302 /admin/utenti', Self.Submit(FVisitor, 'admin/utenti/2', ['ruolo=ordini', 'attivo=1', 'nome=rinominato', 'id=1']), 'utente salvato');
  FVisitor.Get('admin/utenti').ExpectText('>magazzino<').ExpectNoText('rinominato');
  Self.Check('utenti: un sì o no scritto male è una pagina che non c è');
  Self.Submit(FVisitor, 'admin/utenti/2', ['ruolo=catalogo', 'attivo=forse']);
  FLast.ExpectStatus(404);
  FVisitor.Get('admin/utenti').ExpectText('>magazzino<');
  Self.Check('area riservata: nuovo ha il suo indirizzo, un numero scritto male è 404, un metodo che non c è 405');
  FVisitor.Get('admin/prodotti/nuovo').ExpectStatus(200);
  FVisitor.Get('admin/utenti/nuovo').ExpectText('Nuovo utente');
  FVisitor.Get('admin/prodotti/abc').ExpectStatus(404);
  FVisitor.Get('admin/utenti/abc').ExpectStatus(404);
  FVisitor.Send('DELETE', 'admin/utenti/nuovo', '', '').ExpectStatus(405);
  Self.FreshToken(FOtherVisitor, 'admin/entra');
  Self.Check('ruoli: chi ha «ordini» entra e vede gli ordini');
  Self.ExpectEquals('302 /admin/ordini', Self.Enter(FOtherVisitor, 'magazzino', 'parola-del-magazzino'), 'ingresso del magazzino');
  FOtherVisitor.Get('admin/ordini').ExpectStatus(200);
  Self.Check('area: /admin da solo, con o senza barra, porta chi è entrato alla pagina del suo ruolo');
  FOtherVisitor.Get('admin').ExpectRedirect(302, '/admin/ordini');
  FVisitor.Get('admin').ExpectRedirect(302, '/admin/ordini');
  FOtherVisitor.GetFollowing('admin/').ExpectStatus(200).ExpectText('Ordini');
  Self.Check('ruoli: 403 su prodotti e utenti, con una pagina');
  FOtherVisitor.Get('admin/prodotti').ExpectStatus(403).ExpectText('Accesso negato');
  FOtherVisitor.Get('admin/prodotti/1').ExpectStatus(403);
  FOtherVisitor.Get('admin/utenti').ExpectStatus(403);
  FOtherVisitor.Get('admin/utenti/nuovo').ExpectStatus(403);
  FOtherVisitor.Get('admin/categorie').ExpectStatus(403);
  Self.Check('ruoli: il menù mostra solo ciò che si può');
  FOtherVisitor.Get('admin/ordini').ExpectText('href="admin/ordini"').ExpectNoText('href="admin/prodotti"').ExpectNoText('href="admin/utenti"');
  Self.Check('ruoli: 403 anche scrivendo');
  Self.ExpectEquals('403 ', Self.Submit(FOtherVisitor, 'admin/prodotti/1', ['nome=Intruso', 'prezzo=1', 'giacenza=1']), 'scrittura di un prodotto');
  Self.ExpectEquals('403 ', Self.Submit(FOtherVisitor, 'admin/utenti/nuovo', ['nome=intruso', 'ruolo=amministratore', 'parola=parola-da-intruso']), 'creazione di un utente');
  FVisitor.Get('admin/utenti').ExpectNoText('intruso');
  Self.Check('profilo: parola attuale sbagliata, nuove diverse');
  Self.Submit(FOtherVisitor, 'admin/profilo', ['attuale=sbagliata', 'nuova=seconda-parola-lunga', 'ripeti=seconda-parola-lunga']);
  FLast.ExpectText('non è questa');
  Self.Submit(FOtherVisitor, 'admin/profilo', ['attuale=parola-del-magazzino', 'nuova=seconda-parola-lunga', 'ripeti=altra-parola-lunga']);
  FLast.ExpectText('non sono uguali');
  Self.Check('profilo: parola cambiata, si resta dentro');
  Self.ExpectEquals('302 /admin/profilo', Self.Submit(FOtherVisitor, 'admin/profilo', ['attuale=parola-del-magazzino', 'nuova=seconda-parola-lunga', 'ripeti=seconda-parola-lunga']), 'parola cambiata');
  FOtherVisitor.Get('admin/ordini').ExpectStatus(200);
  Self.Check('utenti: il ruolo cambiato vale dalla richiesta dopo');
  Self.ExpectEquals('302 /admin/utenti', Self.Submit(FVisitor, 'admin/utenti/2', ['ruolo=catalogo', 'attivo=1']), 'ruolo cambiato');
  FOtherVisitor.Get('admin/prodotti').ExpectStatus(200);
  FOtherVisitor.Get('admin/categorie').ExpectStatus(200);
  FOtherVisitor.Get('admin/ordini').ExpectStatus(403);
  Self.Check('utenti: disattivato, è fuori dalla richiesta dopo');
  Self.ExpectEquals('302 /admin/utenti', Self.Submit(FVisitor, 'admin/utenti/2', ['ruolo=catalogo']), 'utente disattivato');
  Self.ExpectEquals('302 /admin/entra', Self.Go(FOtherVisitor, 'admin/prodotti'), 'i prodotti a chi è stato disattivato');
  Self.Check('utenti: un disattivato non rientra');
  Self.ExpectEquals('401 ', Self.Enter(FOtherVisitor, 'magazzino', 'seconda-parola-lunga'), 'ingresso di un disattivato');
  FLast.ExpectText('Nome o parola d’ordine non validi');
  Self.Check('utenti: riattivato con una parola nuova: la vecchia non vale più');
  Self.ExpectEquals('302 /admin/utenti', Self.Submit(FVisitor, 'admin/utenti/2', ['ruolo=ordini', 'attivo=1', 'parola=terza-parola-lunga']), 'utente riattivato');
  Self.ExpectEquals('401 ', Self.Enter(FOtherVisitor, 'magazzino', 'seconda-parola-lunga'), 'ingresso con la parola vecchia');
  Self.ExpectEquals('302 /admin/ordini', Self.Enter(FOtherVisitor, 'magazzino', 'terza-parola-lunga'), 'ingresso con la parola nuova');
  Self.FreshToken(FOtherVisitor, 'admin/profilo');
  Self.Check('secondo fattore facoltativo: chi non comanda è entrato con la sola parola, e lo attiva dal profilo se vuole');
  FOtherVisitor.Get('admin/profilo').ExpectText('Non è attivo');
  FOtherVisitor.Get('admin/attiva').ExpectText('<code id="segreto">');
  FOtherVisitor.Get('admin/attiva').ExpectNoText('è obbligatorio');
  Self.ExpectEquals('302 /admin/profilo', Self.Submit(FOtherVisitor, 'admin/attiva', ['codice=' + Self.TotpCode('magazzino')]), 'attivazione dal profilo');
  FOtherVisitor.Get('admin/profilo').ExpectText('È <b>attivo</b>');
  Self.Leave(FOtherVisitor);
  Self.FreshToken(FOtherVisitor, 'admin/entra');
  Self.Check('secondo fattore facoltativo: da allora serve il codice anche a lui; l amministratore glielo toglie dalla scheda (telefono perso) e torna a bastare la parola');
  Self.ExpectEquals('302 /admin/codice', Self.Submit(FOtherVisitor, 'admin/entra', ['nome=magazzino', 'parola=terza-parola-lunga']), 'nome e parola del magazzino');
  Self.ExpectEquals('302 /admin/entra', Self.Go(FOtherVisitor, 'admin/ordini'), 'gli ordini prima del codice');
  FVisitor.Get('admin/utenti/2').ExpectText('name="togliFattore"');
  Self.ExpectEquals('302 /admin/utenti', Self.Submit(FVisitor, 'admin/utenti/2', ['ruolo=ordini', 'attivo=1', 'togliFattore=1']), 'secondo fattore tolto');
  FVisitor.Get('admin/utenti/2').ExpectText('Secondo fattore: non attivo');
  Self.ExpectEquals('302 /admin/ordini', Self.Submit(FOtherVisitor, 'admin/entra', ['nome=magazzino', 'parola=terza-parola-lunga']), 'ingresso con la sola parola');
  FVisitor.Get('admin/registro?gruppo=accesso').ExpectText('<td>prova</td><td>accesso.fattore-tolto</td><td>magazzino</td>');
  Self.Check('utenti: senza token niente');
  FVisitor.Send('POST', 'admin/utenti/nuovo', 'application/x-www-form-urlencoded', 'nome=furbo&ruolo=amministratore&parola=parola-del-furbo').ExpectStatus(403);
end;

{ Registro: chi ha fatto che cosa; solo l'amministratore lo legge, nessuno lo cambia. }
procedure TBottegaLiveTests.AuditLog;
var
  Products, Users, Access: TTestResponse;
begin
  Products := FVisitor.Get('admin/registro?gruppo=prodotto');
  Self.Check('registro: prodotto creato, messo e tolto dalla vendita, da chi');
  Products.ExpectText('<td>prova</td><td>prodotto.creato</td><td>Tovaglia di lino</td>')
    .ExpectText('<td>prodotto.in-vendita</td><td>Tovaglia di lino</td>')
    .ExpectText('<td>prodotto.fuori-vendita</td><td>Tagliere in ulivo</td>')
    .ExpectText('<td>prodotto.modificato</td><td>Padella in ferro 28 cm</td><td>prezzo 61,50 €, disponibili 7</td><td>127.0.0.1</td>');
  Self.Check('registro: foto, categorie, ordini');
  FVisitor.Get('admin/registro?gruppo=foto').ExpectText('<td>foto.aggiunta</td><td>Padella in ferro 28 cm</td>').ExpectText('<td>foto.tolta</td>');
  FVisitor.Get('admin/registro?gruppo=categoria').ExpectText('<td>categoria.modificata</td><td>Tessili</td><td>indirizzo da tessili-per-la-casa a tessili</td>')
    .ExpectText('<td>categoria.tolta</td><td>Vuota</td>');
  FVisitor.Get('admin/registro?gruppo=ordine').ExpectText('<td>ordine.stato</td><td>' + FOrderCode + '</td>');
  Self.Check('registro: utenti e accessi, anche quelli falliti, col nome tentato');
  Users := FVisitor.Get('admin/registro?gruppo=utente');
  Users.ExpectText('<td>prova</td><td>utente.creato</td><td>magazzino</td><td>ruolo ordini</td>')
    .ExpectText('<td>magazzino</td><td>utente.parola</td><td>magazzino</td><td>cambiata dal profilo</td>')
    .ExpectText('<td>utente.parola</td><td>magazzino</td><td>cambiata da un amministratore</td>');
  Access := FVisitor.Get('admin/registro?gruppo=accesso');
  Access.ExpectText('<td>magazzino</td><td>accesso.fallito</td>').ExpectText('<td>prova</td><td>accesso.riuscito</td>')
    .ExpectText('<td>prova</td><td>accesso.uscita</td>');
  Self.Check('registro: nessuna parola d ordine, nemmeno quelle sbagliate');
  FVisitor.Get('admin/registro?gruppo=utente').ExpectNoText('parola-').ExpectNoText('pbkdf2');
  FVisitor.Get('admin/registro?gruppo=accesso').ExpectNoText('parola-').ExpectNoText('seconda-').ExpectNoText('terza-');
  Self.Check('registro: filtro per utente; un gruppo inventato non filtra');
  FVisitor.Get('admin/registro?utente=magazzino').ExpectCount('<td>prova</td>', 0).ExpectText('<td>magazzino</td><td>accesso.riuscito</td>');
  Self.Expect(HasMatch(FVisitor.Get('admin/registro?gruppo=boh%27%20or%201=1').Body, 'pagina 1 di [2-9]'), 'un gruppo inventato filtra');
  FVisitor.Get('admin/registro?utente=nessuno%27--').ExpectCount('<tr><td>', 0);
  Self.Check('registro: a pagine, dal più recente');
  FVisitor.Get('admin/registro').ExpectText('rel="next"').ExpectCount('<tr><td>', 30);
  FVisitor.Get('admin/registro?gruppo=prodotto&utente=').ExpectNoText('gruppo=prodotto&amp;p=2');
  Self.Check('registro: solo l amministratore lo legge, nessuno lo scrive');
  FOtherVisitor.Get('admin/registro').ExpectStatus(403);
  FOtherVisitor.Get('admin/ordini').ExpectNoText('href="admin/registro"');
  FVisitor.Get('admin/ordini').ExpectText('href="admin/registro"');
  Self.Submit(FVisitor, 'admin/registro', ['azione=svuota']);
  FLast.ExpectStatus(405);
end;

{ Logger: i registri del programma, e il livello di uno cambiato mentre il server gira; poi avvisi ed
  errori dei registri finiti nella base (appender Database dietro una coda). }
procedure TBottegaLiveTests.LoggersAndLoggedErrors;
var
  Loggers, Errors: TTestResponse;
  ChangedBeforeReload: Boolean;
  Settings: string;
begin
  Self.Check('logger: l elenco, la radice per prima, col livello in vigore di ognuno (quelli del file dei registri)');
  Loggers := FVisitor.Get('admin/logger');
  Self.Expect(Row(Loggers.Body, 'root', 'warn'), 'root non è a warn');
  Self.Expect(Row(Loggers.Body, 'site', 'info'), 'site non è a info');
  Self.Expect(Row(Loggers.Body, 'psp.server', 'warn'), 'psp.server non è a warn');
  Loggers.ExpectText('<option value="" selected>da sopra</option>');
  Self.FreshToken(FVisitor, 'admin/logger');
  Self.Check('logger: il livello di una classe del sito cambiato dal vivo, e poi rimesso a quello di sopra; resta nel registro chi l ha fatto');
  Self.ExpectEquals('302 /admin/logger', Self.Submit(FVisitor, 'admin/logger', ['logger=site.TConfermaController', 'livello=debug']), 'livello cambiato');
  Loggers := FVisitor.Get('admin/logger');
  Self.Expect(Row(Loggers.Body, 'site.TConfermaController', 'debug'), 'site.TConfermaController non è a debug');
  Loggers.ExpectText('<option value="debug" selected>debug</option>').ExpectText('Livello di site.TConfermaController: debug');
  Self.ExpectEquals('302 /admin/logger', Self.Submit(FVisitor, 'admin/logger', ['logger=site.TConfermaController', 'livello=']), 'livello rimesso');
  Self.Expect(Row(FVisitor.Get('admin/logger').Body, 'site.TConfermaController', 'info'), 'site.TConfermaController non è tornato a info');
  FVisitor.Get('admin/registro?gruppo=logger').ExpectText('<td>prova</td><td>logger.livello</td><td>site.TConfermaController</td><td>debug</td>');
  Self.Check('logger: un livello inventato o un nome che non va non cambiano nulla, e lo si dice');
  Self.ExpectEquals('302 /admin/logger', Self.Submit(FVisitor, 'admin/logger', ['logger=site', 'livello=forte']), 'livello inventato');
  Loggers := FVisitor.Get('admin/logger');
  Loggers.ExpectText('Livello non cambiato: livello non valido');
  Self.Expect(Row(Loggers.Body, 'site', 'info'), 'site non è rimasto a info');
  Self.Submit(FVisitor, 'admin/logger', ['logger=si te', 'livello=debug']);
  FVisitor.Get('admin/logger').ExpectText('Livello non cambiato: nome del logger non valido');
  Self.Submit(FVisitor, 'admin/logger', ['logger=site', 'livello=error']);
  ChangedBeforeReload := Row(FVisitor.Get('admin/logger').Body, 'site', 'error');
  { una riga in più: il server rilegge il file entro cinque secondi }
  Settings := FileText(FDataFolder + '/registri.properties');
  PutFile(FDataFolder + '/registri.properties', Settings + '# one more line: the server reads the file again within five seconds' + #10);
  PauseMs(7000);
  Self.Check('logger: il cambio vale fino alla rilettura del file dei registri, che rimette ciò che dice il file');
  Self.Expect(ChangedBeforeReload, 'prima della rilettura site non era a error');
  Self.Expect(Row(FVisitor.Get('admin/logger').Body, 'site', 'info'), 'dopo la rilettura site non è a info');
  Self.Check('logger: solo l amministratore, e solo col token del modulo');
  FOtherVisitor.Get('admin/logger').ExpectStatus(403);
  Self.ExpectEquals('403 ', Self.Submit(FOtherVisitor, 'admin/logger', ['logger=site', 'livello=off']), 'cambio di livello da chi non comanda');
  FOtherVisitor.Get('admin/ordini').ExpectNoText('href="admin/logger"');
  FVisitor.Get('admin/ordini').ExpectText('href="admin/logger"');
  FVisitor.Send('POST', 'admin/logger', 'application/x-www-form-urlencoded', 'logger=site&livello=off').ExpectStatus(403);
  Self.Expect(Row(FVisitor.Get('admin/logger').Body, 'site', 'info'), 'site non è rimasto a info');
  PauseMs(1000);
  Errors := FVisitor.Get('admin/errori');
  Self.Check('errori: gli avvisi dei registri sono righe della base, dal più recente (i tre cambi di livello qui sopra), con chi li ha scritti');
  Self.Expect(HasMatch(WithoutLineEnds(Errors.Body), '<tbody><tr><td>20[0-9-]* [0-9:]*</td><td>WARN</td><td>psp.server</td><td></td><td>registri: livello di site portato a error, da prova'),
    'la prima riga non è l''ultimo cambio di livello');
  Errors.ExpectCount('<td>WARN</td>', 3).ExpectText('dal più recente: 3 righe');
  Self.Check('errori: il filtro per livello; un livello inventato non filtra');
  FVisitor.Get('admin/errori?livello=error').ExpectCount('<td>WARN</td>', 0).ExpectText('<option value="error" selected>');
  FVisitor.Get('admin/errori?livello=warn').ExpectCount('<td>WARN</td>', 3);
  FVisitor.Get('admin/errori?livello=forte').ExpectCount('<td>WARN</td>', 3);
  Self.Check('errori: solo l amministratore');
  FOtherVisitor.Get('admin/errori').ExpectStatus(403);
  FOtherVisitor.Get('admin/ordini').ExpectNoText('href="admin/errori"');
  FVisitor.Get('admin/ordini').ExpectText('href="admin/errori"');
  Self.HealthAndNumbers();
  Self.JobsPage();
  Self.SalesSummary();
  Self.Leave(FOtherVisitor);
  Self.Leave(FVisitor);
end;

{ Troppi tentativi d'accesso: dopo cinque sbagliati non si prova più, nemmeno con la parola giusta. }
procedure TBottegaLiveTests.TooManyAttempts;
var
  Index: Int;
  Stopped: TTestResponse;
begin
  Self.FreshToken(FVisitor, 'admin/entra');
  for Index := 1 to 4 do
    Self.Enter(FVisitor, 'prova', 'sbagliata-' + IntToStr(Index));
  Self.Check('il quinto tentativo sbagliato è ancora un 401');
  Self.ExpectEquals('401 ', Self.Enter(FVisitor, 'prova', 'sbagliata-5'), 'il quinto tentativo');
  Self.Check('il sesto è fermato: 429 con Retry-After');
  Self.ExpectEquals('429 ', Self.Enter(FVisitor, 'prova', 'sbagliata-6'), 'il sesto tentativo');
  FLast.ExpectText('Troppi tentativi: riprova fra 5 minuti');
  Stopped := FVisitor.Post('admin/entra', ['nome=prova', 'parola=x']);
  Self.Expect(HasMatch(Stopped.Header('Retry-After'), '^[0-9]'), 'Retry-After è "' + Stopped.Header('Retry-After') + '"');
  Self.Check('fermato anche con la parola giusta, e da un altro browser');
  Self.ExpectEquals('429 ', Self.Enter(FVisitor, 'prova', 'parola-solo-per-la-prova'), 'la parola giusta');
  Self.FreshToken(FOtherVisitor, 'admin/entra');
  FOtherVisitor.Post('admin/entra', ['nome=prova', 'parola=parola-solo-per-la-prova']).ExpectStatus(429);
  Self.Check('il negozio intanto risponde');
  FVisitor.Get('listino').ExpectStatus(200);
end;


{ Stato: i controlli dello stato di salute (quelli del server e quello del sito sulla cartella delle
  foto) e i numeri del programma, nella pagina dell'area e sulla porta di --status-port. Comincia dal
  guasto, perché gli esiti dei controlli si tengono cinque secondi. }
procedure TBottegaLiveTests.HealthAndNumbers;
var
  Watcher: TTestBrowser;
  Page, Ready: TTestResponse;
  ExitCode: Int;
  Flat: string;
begin
  Watcher := TTestBrowser.Create(FStatusPort, Self.Log());
  CommandOutput(['chmod', '555', FDataFolder + '/caricati'], ExitCode);
  Self.Check('stato: la cartella delle foto che non si lascia scrivere (il controllo scritto dal sito) porta /ready a 503 dicendo quale, e la pagina dell area lo mostra');
  Self.ExpectNumber(0, ExitCode, 'chmod 555');
  Ready := Watcher.Get('ready');
  Ready.ExpectStatus(503).ExpectText('{"name":"server","status":"ok"},{"name":"db:bottega","status":"ok"}')
    .ExpectText('{"name":"uploads","status":"fail","problem":"la cartella delle foto non si lascia scrivere"}');
  Watcher.Get('live').ExpectStatus(200);
  Page := FVisitor.Get('admin/stato');
  Page.ExpectStatus(200).ExpectHeader('Cache-Control', 'no-store').ExpectText('Un controllo non passa')
    .ExpectText('<tr><td>uploads</td><td>non passa</td><td>la cartella delle foto non si lascia scrivere</td></tr>')
    .ExpectText('<tr><td>db:bottega</td><td>ok</td><td></td></tr>');
  CommandOutput(['chmod', '755', FDataFolder + '/caricati'], ExitCode);
  PauseMs(5500);
  Self.Check('stato: rimessa la cartella i controlli passano tutti, e la pagina dà i numeri del programma (richieste per esito, lettere, memoria)');
  Self.ExpectNumber(0, ExitCode, 'chmod 755');
  Watcher.Get('ready').ExpectStatus(200).ExpectText('{"name":"uploads","status":"ok"}');
  Page := FVisitor.Get('admin/stato');
  Page.ExpectStatus(200).ExpectText('Tutti i controlli passano').ExpectText('<tr><td>server</td><td>ok</td><td></td></tr>')
    .ExpectText('<tr><td>uploads</td><td>ok</td><td></td></tr>').ExpectNoText('non passa');
  Flat := WithoutLineEnds(Page.Body);
  Self.Expect(HasMatch(Flat, '<td>Richieste servite</td><td class="numero">[1-9][0-9]{2,}</td>'), 'mancano le richieste servite');
  Self.Expect(HasMatch(Flat, '<td>— rifiutate \(4xx\)</td><td class="numero">[1-9][0-9]*</td>'), 'mancano le richieste rifiutate');
  Self.Expect(HasMatch(Flat, '<td>Lettere partite</td><td class="numero">[1-9][0-9]*</td>'), 'mancano le lettere partite');
  Self.Expect(HasMatch(Flat, '<td>Memoria del programma</td><td class="numero">[1-9][0-9]* MB</td>'), 'manca la memoria');
  Self.Expect(HasMatch(Flat, '<td>Connessioni in uso alla base bottega</td><td class="numero">1</td>'), 'la connessione di questa richiesta non è contata');
  Watcher.Get('metrics').ExpectStatus(200).ExpectText('psp_db_connections_in_use{db="bottega"} 0' + #10);
  Self.Check('stato: solo l amministratore, e la porta del sito non conosce /ready');
  FOtherVisitor.Get('admin/stato').ExpectStatus(403);
  FOtherVisitor.Get('admin/ordini').ExpectNoText('href="admin/stato"');
  FVisitor.Get('admin/ordini').ExpectText('href="admin/stato"');
  FVisitor.Get('ready').ExpectStatus(404);
end;

{ Lavori: la pagina dell'area coi lavori dichiarati e la coda. Le righe fallite le mette uno script
  nel file della base (per farne fallire una davvero servirebbe un'ora di tentativi): una si
  toglie, l'altra si rimette in coda, e chi fa girare i lavori la riprende subito. }
procedure TBottegaLiveTests.JobsPage;
var
  Watcher: TTestBrowser;
  Page: TTestResponse;
  Script, Flat, Row: string;
  ExitCode, Waited: Int;
begin
  Script := FDataFolder + '/fallite.py';
  PutFile(Script, 'import sqlite3, sys, time' + #10
    + 'base = sqlite3.connect(sys.argv[1], timeout=5)' + #10
    + 'base.execute("insert into psp_jobs (id, job, payload, state, attempts, run_after, locked_at, last_error, created_at) "' + #10
    + '             "values (?, ?, ?, 2, 3, 0, 0, ?, ?)", (sys.argv[2], sys.argv[3], sys.argv[4], sys.argv[5], int(time.time())))' + #10
    + 'base.commit()' + #10);
  Watcher := TTestBrowser.Create(FStatusPort, Self.Log());
  Self.Check('lavori: la pagina dell area elenca le tre pulizie della notte col loro orario e la coda vuota; /ready ha il controllo della coda e /metrics i giri per lavoro');
  Page := FVisitor.Get('admin/lavori');
  Page.ExpectStatus(200).ExpectHeader('Cache-Control', 'no-store').ExpectNoText('non girano');
  Flat := WithoutLineEnds(Page.Body);
  Self.Expect(HasMatch(Flat, '<td>logCleanup</td><td>alle 03:40</td><td></td><td></td><td class="numero">0</td><td class="numero">0</td><td>[0-9-]{10} 03:40</td><td></td>'), 'manca la pulizia dei registri');
  Self.Expect(HasMatch(Flat, '<td>auditCleanup</td><td>alle 03:45</td>'), 'manca la pulizia del registro dell''area');
  Self.Expect(HasMatch(Flat, '<td>tokenCleanup</td><td>alle 03:50</td>'), 'manca la pulizia dei token');
  Page.ExpectText('fallite: <b>0</b>');
  Watcher.Get('ready').ExpectStatus(200).ExpectText('{"name":"jobs","status":"ok"}');
  Watcher.Get('metrics').ExpectStatus(200).ExpectText('psp_job_runs_total{job="logCleanup"} 0' + #10)
    .ExpectText('psp_jobs_running 0' + #10).ExpectText('psp_job_queue_rows{state="failed"} 0' + #10);
  CommandOutput(['python3', Script, FTotpBase, 'riga-da-togliere', 'psp.mail', 'non una lettera', 'il relay non risponde'], ExitCode);
  Self.Check('lavori: una riga fallita si vede col suo motivo, e si toglie (nel registro dell area resta chi l ha tolta)');
  Self.ExpectNumber(0, ExitCode, 'lo script che scrive la riga');
  Page := FVisitor.Get('admin/lavori');
  Page.ExpectStatus(200).ExpectText('fallite: <b>1</b>').ExpectText('<td>psp.mail</td>').ExpectText('lettera che non si legge')
    .ExpectText('il relay non risponde').ExpectText('name="riga" value="riga-da-togliere"');
  FVisitor.Token := Page.FormToken();
  FVisitor.Post('admin/lavori', ['azione=togli', 'riga=riga-da-togliere']).ExpectStatus(302).ExpectHeader('Location', '/admin/lavori');
  Page := FVisitor.Get('admin/lavori');
  Page.ExpectText('Riga tolta dalla coda.').ExpectText('fallite: <b>0</b>').ExpectNoText('riga-da-togliere');
  FVisitor.Post('admin/lavori', ['azione=togli', 'riga=riga-da-togliere']).ExpectStatus(302);
  FVisitor.Get('admin/lavori').ExpectText('Quella riga non è più fra le fallite.');
  FVisitor.Get('admin/registro').ExpectText('lavoro.tolto').ExpectText('riga-da-togliere');
  CommandOutput(['python3', Script, FTotpBase, 'riga-da-riprovare', 'sparito', 'testo', 'errore di prima'], ExitCode);
  FVisitor.Token := FVisitor.Get('admin/lavori').FormToken();
  FVisitor.Post('admin/lavori', ['azione=riprova', 'riga=riga-da-riprovare']).ExpectStatus(302);
  Row := '';
  Waited := 0;
  while (Pos('un lavoro in coda con questo nome', Row) < 0) and (Waited < 50) do
  begin
    PauseMs(100);
    Waited := Waited + 1;
    Row := FVisitor.Get('admin/lavori').Body;
  end;
  Self.Check('lavori: una riga fallita rimessa in coda viene ripresa subito da chi fa girare i lavori (qui fallisce di nuovo, col motivo nuovo: il suo lavoro non è dichiarato)');
  Self.Expect(Pos('un lavoro in coda con questo nome', Row) >= 0, 'la riga non è stata ripresa: il motivo non è cambiato');
  Self.Expect(Pos('errore di prima', Row) < 0, 'c''è ancora il motivo di prima');
  Self.Expect(Pos('<td class="numero">1</td>', WithoutLineEnds(Row)) >= 0, 'i tentativi non sono ripartiti da capo');
  FVisitor.Get('admin/registro').ExpectText('lavoro.rimesso');
  FVisitor.Token := FVisitor.Get('admin/lavori').FormToken();
  FVisitor.Post('admin/lavori', ['azione=togli', 'riga=riga-da-riprovare']).ExpectStatus(302);
  Self.Check('lavori: solo l amministratore');
  FOtherVisitor.Get('admin/lavori').ExpectStatus(403);
  FOtherVisitor.Get('admin/ordini').ExpectNoText('href="admin/lavori"');
  FVisitor.Get('admin/ordini').ExpectText('href="admin/lavori"');
  FVisitor.Get('admin/lavori').ExpectText('fallite: <b>0</b>');
end;

{ Una riga del riepilogo: il nome, il conto e, per gli ordini, la somma. }
function SummaryRow(const Name, Figures: string): string;
begin
  Result := '<tr><td>' + Name + '</td><td class="numero">' + ReplaceAll(Figures, '|', '</td><td class="numero">') + '</td></tr>';
end;

{ Riepilogo delle vendite. Fin qui la storia ha un ordine vero solo (il tagliere, 38,70, spedito) e
  l'ordine finto dei dati dimostrativi, che ha una riga per ogni prodotto del catalogo di partenza.
  La prova ne fa un altro, da un visitatore nuovo: l'agenda, il primo dei mai venduti. }
procedure TBottegaLiveTests.SalesSummary;
var
  Page: TTestResponse;
  Buyer: TTestBrowser;
  Diary, Thanks, OrderCode, Category, Unsold: string;
  UnsoldBefore, LettersBefore, Waited: Int;
begin
  Self.Check('riepilogo: gli ordini per stato, con la somma; l''ordine dimostrativo non c''è');
  Page := FVisitor.Get('admin/riepilogo');
  Page.ExpectStatus(200).ExpectText('<h1>Riepilogo</h1>').ExpectNoText('<td>demo</td>');
  Self.ExpectEquals(SummaryRow('spedito', '1|38,70 €'), Trim(Page.Between('<tbody>', '</tbody>')), 'gli ordini per stato');

  Self.Check('riepilogo: i prodotti per categoria, una vuota con zero');
  Self.ExpectEquals('302 /admin/categorie', Self.Submit(FVisitor, 'admin/categorie', ['azione=crea', 'nome=Senza <prodotti>', 'slug=senza-prodotti']), 'categoria vuota creata');
  Page := FVisitor.Get('admin/riepilogo');
  Page.ExpectText(SummaryRow('Cucina', '12')).ExpectText(SummaryRow('Tessili', '2'))
    .ExpectText(SummaryRow('Senza &lt;prodotti&gt;', '0')).ExpectNoText('Senza <prodotti>');
  Category := FirstMatch(FVisitor.Get('admin/categorie').Body, 'admin/categorie/[0-9]+">Senza');
  Category := TextBetween(Category, 'admin/categorie/', '"');
  Self.ExpectEquals('302 /admin/categorie', Self.Submit(FVisitor, 'admin/categorie/' + Category, ['azione=togli']), 'categoria vuota tolta');
  { l'avviso «tolta» ha ancora il nome: si guarda la riga }
  FVisitor.Get('admin/riepilogo').ExpectNoText(SummaryRow('Senza &lt;prodotti&gt;', '0'));

  Self.Check('riepilogo: i mai venduti sono tutti i prodotti meno quello dell''unico ordine; se ne elencano venti, per nome');
  Page := FVisitor.Get('admin/riepilogo');
  UnsoldBefore := StrToIntDef(Page.Between('id="mai-venduti-totale">', '<'), -1);
  Self.ExpectEquals(IntToStr(UnsoldBefore + 1) + ' prodotti', FirstMatch(FVisitor.Get('admin/prodotti').Body, '[0-9]* prodotti'), 'i prodotti in tutto');
  Page.ExpectText('qui i primi 20, per nome');
  Unsold := Page.Between('<ul id="mai-venduti">', '</ul>');
  Self.ExpectNumber(20, AllBetween(Unsold, '<li>', '</li>').Count, 'prodotti elencati');
  Diary := FVisitor.Get('cancelleria/agenda-settimanale').Between('name="id" value="', '"');
  Self.Expect(StartsStr('<li><a href="admin/prodotti/' + Diary + '">Agenda settimanale</a></li>', Trim(Unsold)), 'il primo non è l''agenda: ' + Unsold);

  { l'agenda, 22,00 + 5,90 di corriere, con bonifico }
  Self.Check('riepilogo: un ordine nuovo entra nel suo stato, e il prodotto esce dai mai venduti');
  LettersBefore := Self.LetterCount();
  Buyer := Self.NewBrowser(FSite);
  Self.FreshToken(Buyer, 'cancelleria/agenda-settimanale');
  Buyer.Post('carrello', ['azione=aggiungi', 'id=' + Diary, 'quanti=1']).ExpectRedirect(302, '/carrello');
  Buyer.Post('checkout', ['nome=Bruno', 'cognome=Verdi', 'email=bruno@example.com', 'indirizzo=Via Roma 2', 'cap=20100',
    'citta=Milano', 'provincia=mi', 'paese=IT']).ExpectRedirect(302, '/conferma');
  Thanks := Buyer.Post('conferma', ['sped=standard', 'modo=bonifico']).Location();
  Self.Expect(StartsStr('/grazie/BT', Thanks), 'il rimando è a "' + Thanks + '", atteso /grazie/BT…');
  OrderCode := AfterLast(Thanks, '/');
  Page := FVisitor.Get('admin/riepilogo');
  Page.ExpectText(SummaryRow('in attesa del bonifico', '1|27,90 €')).ExpectText(SummaryRow('spedito', '1|38,70 €'))
    .ExpectText('id="mai-venduti-totale">' + IntToStr(UnsoldBefore - 1) + '<').ExpectNoText('Agenda settimanale');

  Self.Check('riepilogo: due ordini nello stesso stato si contano e si sommano');
  Self.ExpectEquals('302 /admin/ordini/' + OrderCode, Self.Submit(FVisitor, 'admin/ordini/' + OrderCode, ['stato=spedito']), 'cambio di stato');
  FVisitor.Get('admin/riepilogo').ExpectText(SummaryRow('spedito', '2|66,60 €')).ExpectNoText('in attesa del bonifico');

  Self.Check('riepilogo: lo vede chi ha gli ordini (senza i collegamenti ai prodotti), non chi ha il catalogo né chi non è entrato');
  FVisitor.Get('admin/ordini').ExpectText('href="admin/riepilogo"');
  FOtherVisitor.Get('admin/ordini').ExpectText('href="admin/riepilogo"');
  FOtherVisitor.Get('admin/riepilogo').ExpectStatus(200).ExpectText(SummaryRow('spedito', '2|66,60 €')).ExpectNoText('href="admin/prodotti');
  Self.ExpectEquals('302 /admin/utenti', Self.Submit(FVisitor, 'admin/utenti/2', ['ruolo=catalogo', 'attivo=1']), 'il magazzino passa al catalogo');
  FOtherVisitor.Get('admin/riepilogo').ExpectStatus(403).ExpectText('Accesso negato').ExpectNoText('66,60');
  FOtherVisitor.Get('admin/prodotti').ExpectStatus(200).ExpectNoText('href="admin/riepilogo"');
  Self.ExpectEquals('302 /admin/utenti', Self.Submit(FVisitor, 'admin/utenti/2', ['ruolo=ordini', 'attivo=1']), 'il magazzino torna agli ordini');
  Self.Stranger().Get('admin/riepilogo').ExpectRedirect(302, '/admin/entra');

  { la conferma dell'ordine parte dalla coda: le prove che seguono contano le lettere }
  Waited := 0;
  while (Self.LetterCount() <= LettersBefore) and (Waited < 5000) do
  begin
    PauseMs(100);
    Waited := Waited + 100;
  end;
  Self.Expect(Self.LetterCount() > LettersBefore, 'la conferma dell''ordine non è partita');
end;

procedure TBottegaLiveTests.SiteOptions(Site: TTestSite; const Database: string);
begin
  Site.Option('--root=' + FSiteFolder + '/www');
  Site.Option('--views=' + FSiteFolder + '/views');
  Site.Option('--context=' + FSiteFolder + '/context.xml');
  Site.Option('--db=bottega=' + FDataFolder + '/' + Database);
end;

procedure SetVariables(Site: TTestSite; const Variables: array of string);
var
  Index, Equal: Int;
begin
  for Index := 0 to High(Variables) do
  begin
    Equal := Pos('=', Variables[Index]);
    Site.Environment(Copy(Variables[Index], 0, Equal), Copy(Variables[Index], Equal + 1, Length(Variables[Index])));
  end;
end;

{ Ferma il server e lo riavvia sulla stessa porta e sulla stessa base, con quell'ambiente; il browser
  riparte senza cookie. }
procedure TBottegaLiveTests.Restart(const Variables: array of string; const PublicUrl: string);
var
  Port: Int;
begin
  Port := FSite.Port;
  FSite.Stop();
  FSite := Self.NewSite(ProgramFolder() + '/bottega');
  FSite.UsePort(Port);
  SetVariables(FSite, Variables);
  Self.SiteOptions(FSite, 'base.sqlite');
  FSite.Option('--mail=dir:' + FDataFolder + '/posta');
  FSite.Option('--mail-from=ordini@example.com');
  FSite.Option('--uploads=' + FDataFolder + '/caricati');
  if PublicUrl <> '' then
    FSite.Option('--public-url=' + PublicUrl);
  FSite.Option('--quiet');
  FSite.Option('--dev');
  Self.StartSite(FSite, '/stile.css');
  FVisitor.ClearCookies();
  Self.FreshToken(FVisitor, 'admin/entra');
end;

{ Un ambiente sbagliato ferma l'avvio: l'esito del programma, e in FRefusal ciò che ha scritto. }
function TBottegaLiveTests.Refusal(const Variables: array of string): Int;
var
  Site: TTestSite;
begin
  Site := Self.NewSite(ProgramFolder() + '/bottega');
  SetVariables(Site, Variables);
  Self.SiteOptions(Site, 'altra.sqlite');
  Site.Option('--quiet');
  Site.Start();
  Result := Site.WaitExit(20000);
  FRefusal := TrimRight(Site.Output());
  Site.Stop();
end;

function TBottegaLiveTests.Database(const Sql: string): TPspDbSession;
var
  Registry: TPspDbRegistry;
begin
  Registry := TPspDbRegistry.Create();
  Registry.Add('bottega', FDataFolder + '/base.sqlite');
  Result := TPspDbSession.Create(Registry);
  Result.Prepare('bottega', Sql);
end;

function TBottegaLiveTests.LetterCount: Int;
begin
  Result := FilesIn(FDataFolder + '/posta').Count;
end;

{ L'ultima lettera arrivata nella cartella della posta: quella che all'ultima lettura non c'era. }
function TBottegaLiveTests.NewestLetter: string;
var
  Names: TList<string>;
  Index: Int;
begin
  Names := FilesIn(FDataFolder + '/posta');
  for Index := 0 to Names.Count - 1 do
    if FSeenLetters.IndexOf(Names[Index]) < 0 then
    begin
      FSeenLetters.Add(Names[Index]);
      FNewestLetter := FileText(FDataFolder + '/posta/' + Names[Index]);
    end;
  Result := FNewestLetter;
end;

{ Parola dimenticata: un riavvio con BOTTEGA_ADMIN_RESET=1 ripristina l'amministratore, sulla stessa
  base; un ambiente sbagliato ferma l'avvio con una riga sola. }
procedure TBottegaLiveTests.RestartsAndReset;
var
  Images: string;
  NoContext: TTestSite;
  Gap: TDbConnection;
begin
  Images := FSiteFolder + '/../../tests/immagini';
  Self.Check('avvio: il ripristino senza nome e parola è rifiutato con una riga sola');
  Self.ExpectNumber(2, Self.Refusal(['BOTTEGA_ADMIN_RESET=1']), 'esito del programma');
  Self.ExpectEquals('bottega: BOTTEGA_ADMIN_RESET: servono anche BOTTEGA_ADMIN e BOTTEGA_ADMIN_PASSWORD', FRefusal, 'ciò che il programma ha scritto');
  Self.Check('avvio: senza il file del sito il programma non parte, e dice che cosa manca');
  NoContext := Self.NewSite(ProgramFolder() + '/bottega');
  NoContext.Option('--root=' + FSiteFolder + '/www');
  NoContext.Option('--views=' + FSiteFolder + '/views');
  NoContext.Option('--db=bottega=' + FDataFolder + '/altra.sqlite');
  NoContext.Option('--quiet');
  NoContext.Start();
  Self.Expect(NoContext.WaitExit(20000) > 0, 'senza --context il programma non è uscito con un errore');
  Self.Expect(HasMatch(NoContext.Output(), '^bottega: manca --context=FILE'), 'il programma ha scritto "' + NoContext.Output() + '"');
  NoContext.Stop();
  Self.Check('avvio: una parola troppo corta è rifiutata, e non è scritta nel messaggio');
  Self.ExpectNumber(2, Self.Refusal(['BOTTEGA_ADMIN=prova', 'BOTTEGA_ADMIN_PASSWORD=cortina']), 'esito del programma');
  Self.ExpectEquals('bottega: BOTTEGA_ADMIN_PASSWORD: almeno 10 caratteri', FRefusal, 'ciò che il programma ha scritto');
  { intanto, due file lasciati da quando ogni prodotto aveva una foto sola: si convertono alla prima
    apertura dell'elenco }
  PutFile(Self.Uploaded('originale-prodotto-3.jpg'), FileText(Images + '/girata.jpg'));
  PutFile(Self.Uploaded('prodotto-3-mini.jpg'), FileText(Images + '/dritta.jpg'));
  { e uno di un prodotto che non c'è, con un numero più basso dell'ultimo: un buco fra i numeri }
  PutFile(Self.Uploaded('originale-prodotto-800.jpg'), FileText(Images + '/girata.jpg'));
  Gap := Self.OwnConnection('base.sqlite');
  Gap.Exec('insert into prodotti (id, nome, prezzo, giacenza, in_vendita) values (801, ''Segnaposto'', 1, 0, 0)');
  Self.Restart(['BOTTEGA_ADMIN=prova', 'BOTTEGA_ADMIN_PASSWORD=altra-parola-senza-reset'], '');
  Self.Check('senza reset l ambiente non cambia la parola di chi c è già');
  Self.ExpectEquals('401 ', Self.Enter(FVisitor, 'prova', 'altra-parola-senza-reset'), 'la parola dell''ambiente');
  Self.ExpectEquals('302 /admin/ordini', Self.Enter(FVisitor, 'prova', 'parola-solo-per-la-prova'), 'la parola di prima');
  Self.Restart(['BOTTEGA_ADMIN=prova', 'BOTTEGA_ADMIN_PASSWORD=parola-dopo-il-reset', 'BOTTEGA_ADMIN_RESET=1'], '');
  Self.Check('con reset vale la parola nuova, la vecchia non più, e il secondo fattore va attivato di nuovo (anche il telefono può essere perso)');
  Self.ExpectEquals('401 ', Self.Enter(FVisitor, 'prova', 'parola-solo-per-la-prova'), 'la parola vecchia');
  Self.ExpectEquals('302 /admin/attiva', Self.Submit(FVisitor, 'admin/entra', ['nome=prova', 'parola=parola-dopo-il-reset']), 'la parola nuova');
  Self.ExpectEquals('302 /admin/profilo', Self.Enter(FVisitor, 'prova', 'parola-dopo-il-reset'), 'ingresso con l''attivazione');
  FVisitor.Get('admin/utenti').ExpectText('>magazzino</a>');
  Self.Check('foto col nome vecchio: convertite da sole, l originale resta; quella di un prodotto che non c è resta un file e basta');
  FVisitor.Get('admin/prodotti').ExpectStatus(200);
  Self.ExpectEquals('foto-1-grande.jpg foto-1-media.jpg foto-1-mini.jpg originale-prodotto-3.jpg originale-prodotto-800.jpg ', Self.UploadedNames(), 'file caricati');
  Self.ExpectNumber(0, Self.PhotoRows(Gap, 800), 'foto del prodotto che non c''è');
  DeleteFile(Self.Uploaded('originale-prodotto-800.jpg'));
  Gap.Exec('delete from prodotti where id = 801');
  Gap.Close();
  Self.ExpectEquals('160x160', JpegSize(Self.Uploaded('foto-1-mini.jpg')), 'misure della miniatura');
  Self.ExpectServed('foto/3/1/mini', 'foto-1-mini.jpg');
  FVisitor.Get('admin/prodotti');
  Self.ExpectNumber(4, Self.UploadedCount(), 'file caricati dopo una seconda apertura');
  { lo script pretendeva «foto-9-…», ma non lo controllava (contava solo i file): la tabella delle foto è
    vuota, e SQLite ridà il numero 1 }
  Self.Check('registro: anche il ripristino dall ambiente');
  FVisitor.Get('admin/registro?gruppo=accesso').ExpectText('<td>prova</td><td>accesso.ripristino</td><td>prova</td>');
  Self.Restart(['BOTTEGA_ADMIN=soccorso', 'BOTTEGA_ADMIN_PASSWORD=parola-di-soccorso', 'BOTTEGA_ADMIN_RESET=1'], '');
  Self.Check('con reset e un nome nuovo nasce un altro amministratore');
  Self.ExpectEquals('302 /admin/profilo', Self.Enter(FVisitor, 'soccorso', 'parola-di-soccorso'), 'ingresso del nuovo amministratore');
  FVisitor.Get('admin/utenti').ExpectCount('<td>amministratore</td>', 2);
end;

{ Per i motori: senza indirizzo pubblico niente sitemap; con, indirizzi assoluti. }
procedure TBottegaLiveTests.SitemapAndPublicAddress;
var
  Map, Robots: TTestResponse;
begin
  Self.Check('sitemap: senza --public-url non c è');
  FVisitor.Get('sitemap.xml').ExpectStatus(404);
  FVisitor.Get('robots.txt').ExpectNoText('Sitemap').ExpectText('Disallow: /admin');
  Self.Check('indirizzo ufficiale: senza --public-url resta un percorso');
  FVisitor.Get('cucina/tagliere-in-ulivo').ExpectText('rel="canonical" href="/cucina/tagliere-in-ulivo"');
  Self.Check('recupero: senza indirizzo pubblico non si offre');
  FVisitor.Get('admin/entra').ExpectNoText('admin/recupera');
  FVisitor.Get('admin/recupera').ExpectText('non è configurato');
  Self.Submit(FVisitor, 'admin/recupera', ['chi=prova']);
  FLast.ExpectStatus(200).ExpectText('non è configurato');
  Self.Restart(['BOTTEGA_ADMIN=prova', 'BOTTEGA_ADMIN_PASSWORD=parola-dopo-il-reset'], 'https://bottega.example');
  Map := FVisitor.Get('sitemap.xml');
  Self.Check('sitemap: home, listino, 5 categorie e 43 prodotti in vendita, tutti assoluti');
  Map.ExpectCount('<loc>https://bottega.example/', 50).ExpectCount('<loc>', 50).ExpectNoText('tovaglia')
    .ExpectText('<loc>https://bottega.example/categoria/tessili</loc>')
    .ExpectText('<loc>https://bottega.example/cucina/tagliere-in-ulivo</loc>')
    .ExpectText('<loc>https://bottega.example/categoria/cucina</loc>');
  Self.Check('sitemap: è XML ben formato');
  Self.Expect(WellFormedXml(Map.Body), 'la sitemap non è XML ben formato');
  Self.Stranger().Get('sitemap.xml').ExpectHeader('Content-Type', 'application/xml');
  Self.Check('robots: dice dov è la sitemap');
  Robots := FVisitor.Get('robots.txt');
  Self.Expect(HasMatch(Robots.Body, '^Sitemap: https://bottega.example/sitemap.xml'), 'robots.txt non dice dov''è la sitemap: "' + Robots.Body + '"');
  Self.Check('indirizzo ufficiale assoluto: prodotto, categoria, home');
  FVisitor.Get('cucina/tagliere-in-ulivo').ExpectText('rel="canonical" href="https://bottega.example/cucina/tagliere-in-ulivo"');
  FVisitor.Get('categoria/cucina').ExpectText('rel="canonical" href="https://bottega.example/categoria/cucina"');
  FVisitor.Get('/').ExpectText('rel="canonical" href="https://bottega.example/"');
end;

{ Parola dimenticata: una lettera con un collegamento che vale una volta e per mezz'ora. }
procedure TBottegaLiveTests.PasswordRecovery;
var
  LettersBefore, Index: Int;
  Ticket, Second: string;
  Expiry: TPspDbSession;
  Names: TList<string>;
begin
  Self.Check('recupero: con posta e indirizzo pubblico c è il collegamento');
  FVisitor.Get('admin/entra').ExpectText('href="admin/recupera"');
  FVisitor.Get('admin/recupera').ExpectText('Manda il collegamento');
  Self.Check('recupero: entra l amministratore');
  Self.ExpectEquals('302 /admin/ordini', Self.Enter(FVisitor, 'prova', 'parola-dopo-il-reset'), 'ingresso');
  Self.Check('profilo: indirizzo non valido o parola sbagliata rifiutati');
  Self.Submit(FVisitor, 'admin/profilo', ['azione=email', 'email=nonvalido', 'attuale=parola-dopo-il-reset']);
  FLast.ExpectText('Non è un indirizzo di posta');
  Self.Submit(FVisitor, 'admin/profilo', ['azione=email', 'email=prova@example.com', 'attuale=sbagliata']);
  FLast.ExpectText('La parola attuale non è questa');
  Self.Check('profilo: indirizzo salvato, in minuscolo');
  Self.ExpectEquals('302 /admin/profilo', Self.Submit(FVisitor, 'admin/profilo', ['azione=email', 'email=Prova@Example.com', 'attuale=parola-dopo-il-reset']), 'indirizzo salvato');
  FVisitor.Get('admin/profilo').ExpectText('value="prova@example.com"');
  Self.Check('utenti: l indirizzo di un altro è rifiutato, uno suo accettato');
  Self.Submit(FVisitor, 'admin/utenti/2', ['ruolo=ordini', 'attivo=1', 'email=prova@example.com']);
  FLast.ExpectText('già di un altro utente');
  Self.ExpectEquals('302 /admin/utenti', Self.Submit(FVisitor, 'admin/utenti/2', ['ruolo=ordini', 'attivo=1', 'email=magazzino@example.com']), 'indirizzo del magazzino');
  FVisitor.Get('admin/utenti/2').ExpectText('value="magazzino@example.com"');
  FOtherVisitor.ClearCookies();
  Self.FreshToken(FOtherVisitor, 'admin/entra');
  Self.Check('recupero: intanto lo stesso utente è dentro da un altro browser');
  Self.ExpectEquals('302 /admin/ordini', Self.Enter(FOtherVisitor, 'prova', 'parola-dopo-il-reset'), 'ingresso dall''altro browser');
  FOtherVisitor.Get('admin/ordini').ExpectStatus(200);
  Self.Leave(FVisitor);
  Self.FreshToken(FVisitor, 'admin/recupera');
  FSeenLetters := TList<string>.Create();
  Names := FilesIn(FDataFolder + '/posta');
  for Index := 0 to Names.Count - 1 do
    FSeenLetters.Add(Names[Index]);
  LettersBefore := Self.LetterCount();
  Self.Check('recupero: nome che non c è: stessa risposta, nessuna lettera');
  Self.ExpectEquals('302 /admin/entra', Self.Submit(FVisitor, 'admin/recupera', ['chi=nessuno']), 'richiesta per un nome che non c''è');
  FVisitor.Get('admin/entra').ExpectText('è partita una lettera');
  Self.ExpectNumber(LettersBefore, Self.LetterCount(), 'lettere nella cartella');
  Self.Check('recupero: utente senza indirizzo: stessa risposta, nessuna lettera');
  Self.ExpectEquals('302 /admin/entra', Self.Submit(FVisitor, 'admin/recupera', ['chi=soccorso']), 'richiesta per chi non ha un indirizzo');
  FVisitor.Get('admin/entra').ExpectText('è partita una lettera');
  Self.ExpectNumber(LettersBefore, Self.LetterCount(), 'lettere nella cartella');
  Self.Check('recupero: utente con indirizzo: stessa risposta, e la lettera parte');
  Self.ExpectEquals('302 /admin/entra', Self.Submit(FVisitor, 'admin/recupera', ['chi=Prova']), 'richiesta per chi ha un indirizzo');
  FVisitor.Get('admin/entra').ExpectText('è partita una lettera');
  Self.ExpectNumber(LettersBefore + 1, Self.LetterCount(), 'lettere nella cartella');
  Self.Expect(HasMatch(ReplaceAll(Self.NewestLetter(), #13, ''), '^To: <prova@example.com>$'), 'la lettera non è per prova@example.com');
  Ticket := AfterLast(FirstMatch(LetterText(Self.NewestLetter()), 'https://bottega.example/admin/reimposta/[0-9a-f]*'), '/');
  Self.Check('recupero: il token è di 64 cifre e nella base non c è');
  Self.ExpectNumber(64, Length(Ticket), 'lunghezza del token');
  Self.Expect(not Self.InDatabaseFiles('base.sqlite', Ticket), 'il token è nella base in chiaro');
  Self.Check('reimposta: token sbagliato o monco: 404');
  FVisitor.Get('admin/reimposta/' + Reversed(Ticket)).ExpectStatus(404);
  FVisitor.Get('admin/reimposta/abc').ExpectStatus(404).ExpectText('Chiedine un altro');
  Self.Check('reimposta: token giusto: il modulo, senza provenienza né copia');
  FVisitor.Get('admin/reimposta/' + Ticket).ExpectText('Scegli una parola nuova');
  Self.ExpectEquals('no-referrer', LowerAscii(Self.Stranger().Get('admin/reimposta/' + Ticket).Header('Referrer-Policy')), 'Referrer-Policy');
  Self.FreshToken(FVisitor, 'admin/reimposta/' + Ticket);
  Self.Check('reimposta: parola corta o non ripetuta uguale rifiutate');
  Self.Submit(FVisitor, 'admin/reimposta/' + Ticket, ['nuova=corta', 'ripeti=corta']);
  FLast.ExpectText('Almeno 10 caratteri');
  Self.Submit(FVisitor, 'admin/reimposta/' + Ticket, ['nuova=parola-recuperata-1', 'ripeti=parola-diversa-22']);
  FLast.ExpectText('non sono uguali');
  Self.Check('reimposta: parola cambiata');
  Self.ExpectEquals('302 /admin/entra', Self.Submit(FVisitor, 'admin/reimposta/' + Ticket, ['nuova=parola-recuperata-1', 'ripeti=parola-recuperata-1']), 'parola cambiata');
  Self.Check('reimposta: il collegamento vale una volta sola');
  FVisitor.Get('admin/reimposta/' + Ticket).ExpectStatus(404);
  Self.FreshToken(FVisitor, 'admin/entra');
  Self.ExpectEquals('404 ', Self.Submit(FVisitor, 'admin/reimposta/' + Ticket, ['nuova=parola-recuperata-2', 'ripeti=parola-recuperata-2']), 'il collegamento una seconda volta');
  Self.Check('reimposta: chi era dentro con la parola di prima è fuori');
  Self.ExpectEquals('302 /admin/entra', Self.Go(FOtherVisitor, 'admin/ordini'), 'gli ordini dall''altro browser');
  Self.FreshToken(FVisitor, 'admin/entra');
  Self.Check('reimposta: vale la parola nuova, la vecchia no');
  Self.ExpectEquals('401 ', Self.Enter(FVisitor, 'prova', 'parola-dopo-il-reset'), 'la parola vecchia');
  Self.ExpectEquals('302 /admin/ordini', Self.Enter(FVisitor, 'prova', 'parola-recuperata-1'), 'la parola nuova');
  Self.Check('registro: recupero chiesto e completato, senza il token');
  FVisitor.Get('admin/registro?gruppo=recupero').ExpectText('<td>prova</td><td>recupero.chiesto</td>').ExpectText('<td>prova</td><td>recupero.completato</td>');
  FVisitor.Get('admin/registro').ExpectNoText(Ticket);
  FOtherVisitor.ClearCookies();
  Self.FreshToken(FOtherVisitor, 'admin/entra');
  Self.Check('profilo: cambiando la parola si resta dentro, gli altri browser escono');
  Self.ExpectEquals('302 /admin/ordini', Self.Enter(FOtherVisitor, 'prova', 'parola-recuperata-1'), 'ingresso dall''altro browser');
  Self.ExpectEquals('302 /admin/profilo', Self.Submit(FVisitor, 'admin/profilo', ['attuale=parola-recuperata-1', 'nuova=parola-dal-profilo', 'ripeti=parola-dal-profilo']), 'parola cambiata dal profilo');
  FVisitor.Get('admin/profilo').ExpectStatus(200);
  Self.ExpectEquals('302 /admin/entra', Self.Go(FOtherVisitor, 'admin/ordini'), 'gli ordini dall''altro browser');
  Self.Check('recupero: per indirizzo di posta; un collegamento scaduto non vale');
  Self.ExpectEquals('302 /admin/entra', Self.Submit(FVisitor, 'admin/recupera', ['chi=prova@example.com']), 'richiesta per indirizzo');
  Self.ExpectNumber(LettersBefore + 2, Self.LetterCount(), 'lettere nella cartella');
  Second := FirstMatch(LetterText(Self.NewestLetter()), 'admin/reimposta/[0-9a-f]*');
  Self.Expect(Second <> '', 'nella seconda lettera non c''è il collegamento');
  FVisitor.Get(Second).ExpectStatus(200);
  Expiry := Self.Database('update psp_once set expires_at = 1');
  try
    Expiry.Execute();
  finally
    Expiry.Finish();
  end;
  FVisitor.Get(Second).ExpectStatus(404);
  Self.Check('recupero: troppe richieste: 429');
  Self.ExpectEquals('302 /admin/entra', Self.Submit(FVisitor, 'admin/recupera', ['chi=prova']), 'una richiesta ancora');
  Self.Submit(FVisitor, 'admin/recupera', ['chi=prova']);
  FLast.ExpectStatus(429).ExpectText('Troppe richieste');
end;


{ Dal sito al fornitore: l'indirizzo a cui il sito manda il browser. }
function TBottegaLiveTests.Depart: string;
begin
  Result := FVisitor.Get('admin/fornitore').Header('Location');
end;

{ Il giro intero come quell'utente del fornitore: in FReturn dove il fornitore rimanda il browser,
  il risultato è l'esito del ritorno al sito. }
function TBottegaLiveTests.FromProvider(const Mail, More: string): string;
var
  Address: string;
begin
  Address := Self.Depart() + '&come=' + Mail;
  if More <> '' then
    Address := Address + '&' + More;
  FReturn := FProviderBrowser.Get(Copy(Address, Length(FProviderAddress), Length(Address))).Location();
  FLast := FVisitor.Get(FReturn);
  Result := Outcome(FLast);
end;

function TBottegaLiveTests.UserCount: Int;
var
  Query: TPspDbSession;
begin
  Query := Self.Database('select count(*) as quanti from utenti');
  try
    Result := Int(Query.FieldInt('quanti'));
  finally
    Query.Finish();
  end;
end;

function TBottegaLiveTests.EnteredFromOutside(const User: string): Int;
var
  Query: TPspDbSession;
begin
  Query := Self.Database('select count(*) as quanti from registro where azione = :azione and utente_nome = :utente and dettaglio = :dettaglio');
  try
    Query.ParamText('azione', 'accesso.riuscito');
    Query.ParamText('utente', User);
    Query.ParamText('dettaglio', 'da ' + FProviderAddress);
    Result := Int(Query.FieldInt('quanti'));
  finally
    Query.Finish();
  end;
end;

{ Entrare con un fornitore esterno (OpenID Connect): il fornitore è finto (tools/fornitore_finto.py),
  il giro è quello vero: dal sito al fornitore, dal fornitore al sito col codice, il sito lo cambia col
  token d'identità e lo controlla. Chi arriva deve essere già un utente: lo si trova dall'indirizzo
  di posta. }
procedure TBottegaLiveTests.ExternalProvider;
var
  Provider: TTestSite;
  SiteAddress, Departure: string;
  UsersBefore: Int;
  Access, Silent: TTestResponse;
begin
  Self.Check('fornitore esterno: senza configurazione il pulsante non c è e i due indirizzi nemmeno');
  FVisitor.Get('admin/entra').ExpectNoText('admin/fornitore');
  FVisitor.Get('admin/fornitore').ExpectStatus(404);
  FVisitor.Get('admin/ritorno?code=x&state=y').ExpectStatus(404);
  Self.Check('avvio: un fornitore senza identificativo e segreto, o non in HTTPS, è rifiutato con una riga sola');
  Self.ExpectNumber(2, Self.Refusal(['BOTTEGA_OIDC_ISSUER=https://fornitore.example']), 'esito del programma');
  Self.ExpectEquals('bottega: BOTTEGA_OIDC_ISSUER: servono anche BOTTEGA_OIDC_CLIENT e BOTTEGA_OIDC_SECRET', FRefusal, 'ciò che il programma ha scritto');
  Self.ExpectNumber(2, Self.Refusal(['BOTTEGA_OIDC_ISSUER=http://127.0.0.1.altrove.example', 'BOTTEGA_OIDC_CLIENT=uno', 'BOTTEGA_OIDC_SECRET=due']), 'esito del programma');
  Self.Expect(Pos('un indirizzo https://', FRefusal) >= 0, 'il programma ha scritto "' + FRefusal + '"');
  Provider := Self.NewSite('/usr/bin/env');
  Provider.PortOption := '';
  Provider.Option('python3');
  Provider.Option(FToolsFolder + '/fornitore_finto.py');
  Provider.Option(IntToStr(Provider.Port));
  Provider.Option('--client');
  Provider.Option('bottega-di-prova');
  Provider.Option('--segreto');
  Provider.Option('segreto-della-prova');
  Self.StartSite(Provider, '/.well-known/openid-configuration');
  FProviderAddress := 'http://127.0.0.1:' + IntToStr(Provider.Port);
  FProviderBrowser := Self.NewBrowser(Provider);
  SiteAddress := 'http://127.0.0.1:' + IntToStr(FSite.Port);
  Self.Restart(['BOTTEGA_ADMIN=prova', 'BOTTEGA_ADMIN_PASSWORD=parola-dopo-il-reset', 'BOTTEGA_OIDC_ISSUER=' + FProviderAddress,
    'BOTTEGA_OIDC_CLIENT=bottega-di-prova', 'BOTTEGA_OIDC_SECRET=segreto-della-prova', 'BOTTEGA_OIDC_NAME=Fornitore di prova'], SiteAddress);
  Self.Check('fornitore esterno: configurato, il pulsante c è, col suo nome');
  FVisitor.Get('admin/entra').ExpectText('id="entra-fornitore" href="admin/fornitore">Entra con Fornitore di prova</a>');
  Departure := Self.Depart();
  Self.Check('fornitore esterno: la partenza manda dal fornitore, col ritorno a questo sito e la prova PKCE');
  Self.Expect(StartsStr(FProviderAddress + '/authorize?', Departure), 'la partenza manda a "' + Departure + '"');
  Self.Expect(Pos('client_id=bottega-di-prova', Departure) >= 0, 'nella partenza manca client_id');
  Self.Expect(Pos('redirect_uri=http%3A%2F%2F127.0.0.1%3A' + IntToStr(FSite.Port) + '%2Fadmin%2Fritorno', Departure) >= 0, 'nella partenza manca il ritorno a questo sito: "' + Departure + '"');
  Self.Expect(Pos('code_challenge_method=S256', Departure) >= 0, 'nella partenza manca la prova PKCE');
  Self.Expect(Pos('response_type=code', Departure) >= 0, 'nella partenza manca response_type=code');
  Self.Check('fornitore esterno: un utente della bottega entra, e arriva alla pagina del suo ruolo');
  Self.ExpectEquals('302 /admin/ordini', Self.FromProvider('magazzino@example.com', ''), 'ritorno dal fornitore');
  FVisitor.Get('admin/ordini').ExpectStatus(200);
  FVisitor.Get('admin/profilo').ExpectText('magazzino');
  Self.FreshToken(FVisitor, 'admin/profilo');
  Self.Leave(FVisitor);
  Self.Check('fornitore esterno: lo stesso ritorno una seconda volta non vale');
  FLast := FVisitor.Get(FReturn);
  FLast.ExpectStatus(401).ExpectText('ingresso con Fornitore di prova non è riuscito');
  Self.ExpectEquals('302 /admin/entra', Self.Go(FVisitor, 'admin/ordini'), 'gli ordini dopo il ritorno ripetuto');
  UsersBefore := Self.UserCount();
  Self.Check('fornitore esterno: chi non è un utente della bottega non entra, e non nasce');
  Self.ExpectEquals('401 ', Self.FromProvider('sconosciuta@example.com', ''), 'ritorno di chi non è un utente');
  Self.ExpectEquals('302 /admin/entra', Self.Go(FVisitor, 'admin/ordini'), 'gli ordini');
  Self.ExpectNumber(UsersBefore, Self.UserCount(), 'utenti nella base');
  Self.Check('fornitore esterno: un indirizzo che il fornitore non ha verificato non basta');
  Self.ExpectEquals('401 ', Self.FromProvider('magazzino@example.com', 'verificato=no'), 'ritorno con un indirizzo non verificato');
  Self.ExpectEquals('302 /admin/entra', Self.Go(FVisitor, 'admin/ordini'), 'gli ordini');
  Self.Check('fornitore esterno: chi dice di no al fornitore torna alla pagina d accesso, fuori');
  Self.ExpectEquals('401 ', Self.FromProvider('magazzino@example.com', 'rifiuta=1'), 'ritorno dopo il rifiuto');
  Self.Expect(Pos('error=access_denied', FReturn) >= 0, 'il fornitore ha rimandato a "' + FReturn + '"');
  FLast.ExpectText('non è riuscito');
  Self.Check('fornitore esterno: il ritorno vale solo nel browser da cui si è partiti');
  Departure := Self.Depart() + '&come=magazzino@example.com';
  FReturn := FProviderBrowser.Get(Copy(Departure, Length(FProviderAddress), Length(Departure))).Location();
  FOtherVisitor.ClearCookies();
  FOtherVisitor.Get(FReturn).ExpectStatus(401);
  FVisitor.Get(FReturn).ExpectStatus(302);
  Self.FreshToken(FVisitor, 'admin/profilo');
  Self.Leave(FVisitor);
  Self.Check('fornitore esterno: a un amministratore si chiede comunque il secondo fattore, e fino al codice non è dentro');
  Self.ExpectEquals('302 /admin/codice', Self.FromProvider('prova@example.com', ''), 'ritorno di un amministratore');
  Self.ExpectEquals('302 /admin/entra', Self.Go(FVisitor, 'admin/ordini'), 'gli ordini prima del codice');
  Self.ExpectEquals('302 /admin/codice', Self.FromProvider('prova@example.com', ''), 'un secondo ritorno');
  Self.FreshToken(FVisitor, 'admin/codice');
  Self.ExpectEquals('302 /admin/ordini', Self.Submit(FVisitor, 'admin/codice', ['codice=' + Self.TotpCode('prova')]), 'il codice');
  FVisitor.Get('admin/utenti').ExpectStatus(200);
  Self.Check('registro: ingressi e rifiuti da fuori, col motivo (che a chi entrava non si è detto); la provenienza resta anche per chi è passato dal codice del secondo fattore');
  Self.ExpectNumber(1, Self.EnteredFromOutside('prova'), 'ingressi da fuori di prova');
  Self.Expect(Self.EnteredFromOutside('magazzino') >= 1, 'nessun ingresso da fuori del magazzino nel registro');
  Access := FVisitor.Get('admin/registro?gruppo=accesso');
  Access.ExpectText('da ' + FProviderAddress).ExpectText('sconosciuta@example.com').ExpectText('dal fornitore: nessun utente del sito')
    .ExpectText('dal fornitore: il fornitore non ha dato un codice');
  FLast.ExpectNoText('nessun utente del sito');
  Provider.Stop();
  { il fornitore è spento: un programma appena partito (che non ne ha ancora letto il documento) non
    può mandare da lui }
  Self.Restart(['BOTTEGA_ADMIN=prova', 'BOTTEGA_ADMIN_PASSWORD=parola-dopo-il-reset', 'BOTTEGA_OIDC_ISSUER=' + FProviderAddress,
    'BOTTEGA_OIDC_CLIENT=bottega-di-prova', 'BOTTEGA_OIDC_SECRET=segreto-della-prova', 'BOTTEGA_OIDC_NAME=Fornitore di prova'], SiteAddress);
  Self.Check('fornitore esterno: se non risponde la pagina d accesso lo dice (502), e con nome e parola si entra lo stesso');
  Silent := FVisitor.Get('admin/fornitore');
  Silent.ExpectStatus(502).ExpectText('Fornitore di prova non risponde').ExpectText('name="parola"');
  Self.FreshToken(FVisitor, 'admin/entra');
  Self.ExpectEquals('302 /admin/ordini', Self.Enter(FVisitor, 'prova', 'parola-dal-profilo'), 'ingresso con nome e parola');
end;


{ Le migrazioni (cartella migrazioni/, dichiarata in context.xml): lo stato della base, senza toccarla. }
procedure TBottegaLiveTests.MigrationStatus;
var
  Command: TTestSite;
  Written: string;
begin
  Command := Self.NewSite(ProgramFolder() + '/bottega');
  Self.SiteOptions(Command, 'base.sqlite');
  Command.Option('--migrate-status');
  Command.Start();
  Self.Check('migrazioni: la base ha i quattordici file della cartella (dodici SQL, due .psp), i quattro passi compilati del motore (le tabelle dei token, dei valori monouso, del secondo fattore e della coda dei lavori) e quello del sito (le righe da vincolare), e il comando che lo dice esce con 0');
  Self.ExpectNumber(0, Command.WaitExit(20000), 'esito del comando');
  Written := Command.Output();
  Self.ExpectNumber(14, AllMatches(Written, '^bottega: 0[01][0-9]_.*\.(sql|psp): applicata \(20').Count, 'file applicati');
  Self.ExpectNumber(19, CountIn(Written, #10), 'righe scritte dal comando');
  Self.Expect(HasMatch(Written, '^bottega: 018 righe da vincolare: applicata \(20'), 'manca il passo delle righe da vincolare');
  Self.Expect(HasMatch(Written, '^bottega: 015 lavori: applicata \(20'), 'manca il passo della coda dei lavori');
  Self.Expect(HasMatch(Written, '^bottega: 013 secondo fattore: applicata \(20'), 'manca il passo del secondo fattore');
  Self.Expect(HasMatch(Written, '^bottega: 011 token: applicata \(20'), 'manca il passo dei token');
  Self.Expect(HasMatch(Written, '^bottega: 012 monouso: applicata \(20'), 'manca il passo dei valori monouso');
  Self.Expect(HasMatch(Written, '^bottega: 009_dati_dimostrativi.psp: applicata'), 'manca il file dei dati dimostrativi');
  Command.Stop();
end;

{ --schema=bottega: la bozza di ciò che manca nella base perché corrisponda alle classi conservate.
  Sulla base del sito non manca nulla; su una base vuota è tutto da creare, e resta da creare. }
procedure TBottegaLiveTests.SchemaDraft;
var
  Command: TTestSite;
  First, Second: string;
begin
  Self.Check('schema dalle classi: alla base del sito non manca nulla; su una base vuota il comando scrive le create table e non ne esegue nessuna (rifatto, scrive le stesse); una base senza classi è un errore');
  Command := Self.NewSite(ProgramFolder() + '/bottega');
  Self.SiteOptions(Command, 'base.sqlite');
  Command.Option('--schema=bottega');
  Command.Start();
  Self.ExpectNumber(0, Command.WaitExit(20000), 'esito sulla base del sito');
  Self.Expect(Command.Output() = '-- bottega: alle classi non manca nulla' + #10, 'scritto sulla base del sito: ' + Command.Output());
  Command.Stop();
  Command := Self.NewSite(ProgramFolder() + '/bottega');
  Self.SiteOptions(Command, 'senza-tabelle.sqlite');
  Command.Option('--schema=bottega');
  Command.Start();
  Self.ExpectNumber(1, Command.WaitExit(20000), 'esito sulla base vuota');
  First := Command.Output();
  Command.Stop();
  Self.Expect(HasMatch(First, '^create table categorie \(id integer primary key, '), 'manca la tabella delle categorie: ' + First);
  Self.Expect(HasMatch(First, '^create table prodotti_etichette \(prodotto_id integer not null, etichetta_id integer not null, primary key'), 'manca la tabella di mezzo delle etichette: ' + First);
  Self.Expect(HasMatch(First, '^create index ix_'), 'mancano gli indici: ' + First);
  Self.ExpectNumber(CountIn(First, #10), CountIn(First, ';' + #10), 'righe chiuse dal punto e virgola');
  Self.ExpectNumber(0, CountIn(First, 'alter table'), 'colonne aggiunte a tabelle che non ci sono');
  Command := Self.NewSite(ProgramFolder() + '/bottega');
  Self.SiteOptions(Command, 'senza-tabelle.sqlite');
  Command.Option('--schema=bottega');
  Command.Start();
  Self.ExpectNumber(1, Command.WaitExit(20000), 'esito sulla base vuota, la seconda volta');
  Second := Command.Output();
  Command.Stop();
  Self.Expect(First = Second, 'la seconda bozza è diversa: ' + Second);
  Command := Self.NewSite(ProgramFolder() + '/bottega');
  Self.SiteOptions(Command, 'base.sqlite');
  Command.Option('--schema=magazzino');
  Command.Start();
  Self.ExpectNumber(2, Command.WaitExit(20000), 'esito con una base che non ha classi');
  Self.Expect(Pos('--schema: nessuna classe conservata sta nella base «magazzino»', Command.Output()) >= 0, 'il motivo: ' + Command.Output());
  Command.Stop();
  Self.DraftConstraints(First);
end;

{ Vero se la domanda, un conto su una tabella e una sua colonna, trova qualcosa nella base del sito. }
function TBottegaLiveTests.InDatabase(const Sql, Table, Column: string): Boolean;
var
  Query: TPspDbSession;
begin
  Query := Self.Database(Sql);
  try
    Query.ParamText('tabella', Table);
    Query.ParamText('colonna', Column);
    Result := Query.FieldInt('quanti') > 0;
  finally
    Query.Finish();
  end;
end;

{ I vincoli che le classi dichiarano, nella bozza scritta per una base vuota; e nessuno che la base
  nata dalle migrazioni non abbia. }
procedure TBottegaLiveTests.DraftConstraints(const Draft: string);
const
  UniqueIndexes = 'select count(*) as quanti from pragma_index_list(:tabella) l join pragma_index_info(l.name) i '
    + 'where l."unique" = 1 and i.name = :colonna and (select count(*) from pragma_index_info(l.name)) = 1';
  NotNullColumns = 'select count(*) as quanti from pragma_table_info(:tabella) where "notnull" = 1 and name = :colonna';
  ForeignKeys = 'select count(*) as quanti from pragma_foreign_key_list(:tabella) k join pragma_table_info(k."table") p on p.name = k."to" '
    + 'where k."from" || char(62) || k."table" || char(62) || k."to" || char(62) || lower(p.type) = :colonna';
var
  Lines, Columns, Links: TList<string>;
  LineIndex, ColumnIndex, Declared, DeclaredLinks: Int;
  Table, Column: string;
begin
  Self.Check('schema dalle classi: i vincoli detti nel metodo Mapping (slug di categorie e prodotti, codice dell ordine, versione della categoria, la categoria di un prodotto, le righe di un ordine)');
  Self.Expect(HasMatch(Draft, '^create table categorie \(.*slug text not null unique, nome text not null'), 'slug e nome di una categoria: ' + Draft);
  Self.Expect(HasMatch(Draft, '^create table categorie \(.*versione integer not null'), 'la versione di una categoria può mancare: ' + Draft);
  Self.Expect(HasMatch(Draft, '^create table prodotti \(.*slug text unique'), 'lo slug di un prodotto non è unico: ' + Draft);
  Self.Expect(HasMatch(Draft, '^create table ordini \(.*codice text unique'), 'il codice di un ordine non è unico: ' + Draft);
  Self.Expect(HasMatch(Draft, '^create table prodotti \(.*nome text not null.*prezzo integer not null, giacenza integer not null.*in_vendita integer not null'), 'nome, prezzo, giacenza e in_vendita di un prodotto: ' + Draft);
  Self.Expect(HasMatch(Draft, '^create table prodotti \(.*constraint fk_prodotti_categoria_id foreign key \(categoria_id\) references categorie \(id\)'), 'la categoria di un prodotto non è una chiave esterna: ' + Draft);
  Self.Expect(HasMatch(Draft, '^create table ordini_righe \(.*constraint fk_ordini_righe_ordine_id foreign key \(ordine_id\) references ordini \(id\)'), 'l ordine di una riga non è una chiave esterna: ' + Draft);
  Self.Check('schema dalle classi: i vincoli detti nel file del sito (nome, posta e colonne obbligatorie di un utente, nome di un etichetta, l ordine di una riga)');
  Self.Expect(HasMatch(Draft, '^create table utenti \(.*ruolo text not null.*impronta text not null, attivo integer not null'), 'impronta, ruolo e attivo di un utente: ' + Draft);
  Self.Expect(HasMatch(Draft, '^create table ordini_righe \(.*ordine_id integer not null'), 'una riga può stare senza ordine: ' + Draft);
  Self.Expect(HasMatch(Draft, '^create table utenti \(.*nome text not null unique'), 'il nome di un utente: ' + Draft);
  Self.Expect(HasMatch(Draft, '^create table utenti \(.*email text unique'), 'la posta di un utente non è unica: ' + Draft);
  Self.Expect(HasMatch(Draft, '^create table etichette \(.*nome text not null unique'), 'il nome di un etichetta: ' + Draft);
  Self.Check('schema dalle classi: ogni unique, not null e chiave esterna della bozza c è davvero nella base nata dalle migrazioni');
  Declared := 0;
  DeclaredLinks := 0;
  Lines := AllMatches(Draft, '^create table .*');
  for LineIndex := 0 to Lines.Count - 1 do
  begin
    Table := AllBetween(Lines[LineIndex], 'create table ', ' (')[0];
    { una colonna per voce: il nome, il tipo, i vincoli }
    Columns := AllMatches(Lines[LineIndex], '[a-z_]+ (integer|text|real)( not null)?( unique)?[,)]');
    for ColumnIndex := 0 to Columns.Count - 1 do
    begin
      Column := Copy(Columns[ColumnIndex], 0, Pos(' ', Columns[ColumnIndex]));
      if Pos(' unique', Columns[ColumnIndex]) >= 0 then
      begin
        Declared := Declared + 1;
        Self.Expect(Self.InDatabase(UniqueIndexes, Table, Column), 'nella base non è unica: ' + Table + '.' + Column);
      end;
      if Pos(' not null', Columns[ColumnIndex]) >= 0 then
      begin
        Declared := Declared + 1;
        Self.Expect(Self.InDatabase(NotNullColumns, Table, Column), 'nella base può essere NULL: ' + Table + '.' + Column);
      end;
    end;
    { le chiavi esterne: nella base la stessa colonna porta alla stessa tabella, e la colonna a cui porta è intera come nella bozza }
    Links := AllMatches(Lines[LineIndex], 'foreign key \([a-z_]+\) references [a-z_]+ \([a-z_]+\)');
    for ColumnIndex := 0 to Links.Count - 1 do
    begin
      DeclaredLinks := DeclaredLinks + 1;
      Column := AllBetween(Links[ColumnIndex], 'foreign key (', ')')[0] + '>' + AllBetween(Links[ColumnIndex], 'references ', ' (')[0] + '>id>integer';
      Self.Expect(Self.InDatabase(ForeignKeys, Table, Column), 'nella base non c''è la chiave esterna ' + Table + '.' + Column);
    end;
  end;
  { sei unique e quindici not null (due della tabella di mezzo delle etichette); le chiavi esterne sono sei:
    la settima della base è delle foto, che non hanno una classe }
  Self.ExpectNumber(21, Declared, 'vincoli trovati nella bozza');
  Self.ExpectNumber(6, DeclaredLinks, 'chiavi esterne trovate nella bozza');
  Self.Check('schema dalle classi: nessuna lunghezza, che le migrazioni hanno solo su MySQL; e il paese di un ordine non è una chiave esterna');
  Self.ExpectNumber(0, CountIn(Draft, 'varchar('), 'lunghezze');
  Self.ExpectNumber(0, CountIn(Draft, 'references paesi'), 'chiavi esterne verso i paesi');
end;

{ Una connessione della prova a un file SQLite della sua cartella, con le chiavi esterne accese come
  quelle del sito. Chi la chiede la chiude. }
function TBottegaLiveTests.OwnConnection(const FileName: string): TDbConnection;
begin
  Result := TDbConnection.Create('prova', DbParseTarget('prova', FDataFolder + '/' + FileName), 20000, 10000);
end;

function TBottegaLiveTests.PhotoRows(Connection: TDbConnection; ProductId: Int): Int;
var
  Statement: TDbStatement;
begin
  Statement := Connection.Prepare('select count(*) from foto where prodotto_id = ' + IntToStr(ProductId));
  Statement.Next();
  Result := Int(Statement.AsInteger(0));
  Statement.Close();
end;

{ I vincoli della migrazione 019: a rifiutare è la base, chiunque scriva. }
procedure TBottegaLiveTests.RefusedRows;
var
  Connection: TDbConnection;
begin
  Self.Check('vincoli: la base rifiuta una riga senza il suo padre, un padre che ha figli da togliere, un valore obbligatorio che manca, una tariffa doppia; un prodotto senza categoria o senza indirizzo e un ordine di un paese sparito passano');
  Connection := Self.OwnConnection('base.sqlite');
  Self.ExpectEquals(ExpectedConstraintAnswers(), ConstraintAnswers(Connection), 'ciò che la base ha risposto');
  Connection.Close();
end;

{ Avvia il sito sulla base vecchia con quel file del sito e lo ferma: 0 se è partito, altrimenti
  l'esito con cui si è rifiutato, e in FRefusal ciò che ha scritto. }
function TBottegaLiveTests.MigrateOldDatabase(const Context: string): Int;
var
  Site: TTestSite;
begin
  Site := Self.NewSite(ProgramFolder() + '/bottega');
  Site.Option('--root=' + FSiteFolder + '/www');
  Site.Option('--views=' + FSiteFolder + '/views');
  Site.Option('--context=' + Context);
  Site.Option('--db=bottega=' + FDataFolder + '/vecchia.sqlite');
  Result := 0;
  Site.Start();
  if not Site.WaitReady('/stile.css', 20000) then
    Result := Site.WaitExit(20000);
  FRefusal := Site.Output();
  Site.Stop();
end;

{ Una base che ha già righe quando arrivano i vincoli: nasce con le migrazioni senza il file 019, le si
  mettono dentro righe che i vincoli rifiuterebbero, e poi la si apre col sito di oggi. }
procedure TBottegaLiveTests.AnOldDatabaseWithRows;
const
  { ciò che la copia delle tabelle deve lasciare com'era: quante righe, e i loro numeri }
  Kept = 'select (select count(*) || char(32) || sum(id) || char(32) || sum(prezzo) from prodotti) || char(44) || '
    + '(select count(*) || char(32) || sum(id * prodotto_id) from caratteristiche) || char(44) || '
    + '(select count(*) || char(32) || sum(id * prodotto_id + ordine_id) from ordini_righe) || char(44) || '
    + '(select count(*) || char(32) || sum(prodotto_id * etichetta_id) from prodotti_etichette) || char(44) || '
    + '(select count(*) || char(32) || sum(id * ordine) from categorie)';
  Broken = 'select group_concat(id || char(32) || coalesce(giacenza, char(45)) || char(32) || coalesce(in_vendita, char(45)) || char(32) '
    + '|| coalesce(categoria_id, char(45)), char(44)) from (select * from prodotti where id between 5 and 8 order by id)';
var
  OldContext, Before: string;
  Names: TList<string>;
  Index: Int;
  Connection: TDbConnection;

  function OneText(const Sql: string): string;
  var
    Statement: TDbStatement;
  begin
    Statement := Connection.Prepare(Sql);
    Statement.Next();
    Result := Statement.AsText(0);
    Statement.Close();
  end;

begin
  OldContext := FDataFolder + '/vecchio';
  Names := FilesIn(FSiteFolder + '/migrazioni');
  for Index := 0 to Names.Count - 1 do
    if not StartsStr('019_', Names[Index]) then
      PutFile(OldContext + '/migrazioni/' + Names[Index], FileText(FSiteFolder + '/migrazioni/' + Names[Index]));
  PutFile(OldContext + '/context.xml', FileText(FSiteFolder + '/context.xml'));
  Self.Check('vincoli: su una base con righe che li violano il sito non parte, dice quali sono e non cambia nulla');
  Self.ExpectNumber(0, Self.MigrateOldDatabase(OldContext + '/context.xml'), 'la base senza i vincoli: ' + FRefusal);
  Connection := Self.OwnConnection('vecchia.sqlite');
  Connection.Exec('delete from psp_migrations where version = 18');
  Connection.Exec('update prodotti set giacenza = null where id = 5');
  Connection.Exec('update prodotti set in_vendita = null where id = 6');
  Connection.Exec('update prodotti set categoria_id = 0 where id = 7');
  Connection.Exec('update prodotti set categoria_id = 77 where id = 8');
  Connection.Exec('update prodotti set nome = null where id = 10');
  Connection.Exec('update caratteristiche set prodotto_id = 900 + id where id <= 12');
  Connection.Exec('insert into tariffe (id, zona, codice) values (50, ''IT'', ''ritiro'')');
  Self.ExpectNumber(2, Self.MigrateOldDatabase(FSiteFolder + '/context.xml'), 'esito del programma');
  Self.Expect(Pos('bottega: migrazione 018 righe da vincolare (base bottega), nel codice: righe che i vincoli del file 019 rifiuterebbero, da sistemare a mano '
    + 'prima di riprovare: prodotti.categoria_id nomina numeri che in categorie non ci sono: 77; caratteristiche.prodotto_id nomina numeri che in '
    + 'prodotti non ci sono: 901, 902, 903, 904, 905, 906, 907, 908, 909, 910 e altri 2; prodotti.nome manca nelle righe 10; tariffe con zona e '
    + 'codice di un''altra: 50 (di questa migrazione non è rimasto nulla)', FRefusal) >= 0, 'il motivo: ' + FRefusal);
  Self.ExpectEquals('5 - 1 1,6 18 - 1,7 30 1 0,8 5 1 77', OneText(Broken), 'le righe dopo il rifiuto');
  Self.ExpectEquals('17', OneText('select max(version) from psp_migrations'), 'l''ultima migrazione applicata');
  Self.Check('vincoli: sistemate quelle righe il sito parte; un valore che mancava è 0, un legame a 0 è vuoto, e le tabelle rifatte hanno le righe e i numeri di prima');
  Connection.Exec('update prodotti set categoria_id = 1 where id = 8');
  Connection.Exec('update prodotti set nome = ''Rimesso'' where id = 10');
  Connection.Exec('update caratteristiche set prodotto_id = 1 where id <= 12');
  Connection.Exec('delete from tariffe where id = 50');
  Before := OneText(Kept);
  Connection.Close();
  Self.ExpectNumber(0, Self.MigrateOldDatabase(FSiteFolder + '/context.xml'), 'esito del programma: ' + FRefusal);
  Self.Expect(Pos('019_vincoli.sql applicata', FRefusal) >= 0, 'il file dei vincoli non è stato applicato: ' + FRefusal);
  { il programma ha rifatto le tabelle: una connessione nuova, che non abbia istruzioni preparate su quelle di prima }
  Connection := Self.OwnConnection('vecchia.sqlite');
  Self.ExpectEquals(Before, OneText(Kept), 'righe e numeri delle tabelle rifatte');
  Self.ExpectEquals('5 0 1 1,6 18 0 1,7 30 1 -,8 5 1 1', OneText(Broken), 'le righe riempite');
  Self.ExpectEquals('0', OneText('select count(*) from sqlite_master where sql like ''%nuova%'''), 'tabelle d''appoggio rimaste');
  Self.Check('vincoli: la base vecchia, migrata, rifiuta ciò che rifiuta una base nuova');
  { nella base vecchia non c'è nessun utente: senza righe nessuna update fallisce }
  Connection.Exec('insert into utenti (nome, impronta, ruolo, attivo) values (''prova'', ''x'', ''ordini'', 0)');
  Self.ExpectEquals(ExpectedConstraintAnswers(), ConstraintAnswers(Connection), 'ciò che la base ha risposto');
  Connection.Close();
end;

function TBottegaLiveTests.Outside(const Path: string): string;
begin
  FGateLast := FGateBrowser.Get(Path);
  Result := Outcome(FGateLast);
end;

{ Le regole <protect> valgono anche per i file e le pagine della radice: una copia del sito con una
  cartella riservati/ e una regola in più nel file del sito, su una base nuova. }
procedure TBottegaLiveTests.ProtectedFiles;
const
  OtherWays: array[0..8] of string = ('//riservati/nota.txt', '/riservati//nota.txt', '/riservati%2Fnota.txt', '/%72iservati/nota.txt',
    '/altro/../riservati/nota.txt', '/riservati/./nota.txt', '/riservati/sotto/index.psp', '/riservati/nota.txt?x=1', '/RISERVATI/nota.txt');
var
  Root, Context: string;
  Gate: TTestSite;
  Index: Int;
begin
  Root := FDataFolder + '/radice';
  CopyTree(FSiteFolder + '/www', Root);
  ForceDirectories(Root + '/riservati/sotto');
  PutFile(Root + '/riservati/nota.txt', 'nota riservata' + #10);
  PutFile(Root + '/riservati/pagina.psp', '<% Response.Write(''pagina riservata''); %>' + #10);
  PutFile(Root + '/riservati/sotto/index.psp', '<% Response.Write(''indice riservato''); %>' + #10);
  Context := ReplaceAll(FileText(FSiteFolder + '/context.xml'), '<migrations db="bottega" path="migrazioni"/>',
    '<migrations db="bottega" path="' + FSiteFolder + '/migrazioni"/><protect path="/riservati" login="/admin/entra"/>');
  PutFile(FDataFolder + '/cancello.xml', Context);
  Gate := Self.NewSite(ProgramFolder() + '/bottega');
  Gate.Environment('BOTTEGA_ADMIN', 'prova');
  Gate.Environment('BOTTEGA_ADMIN_PASSWORD', 'parola-solo-per-la-prova');
  Gate.Option('--root=' + Root);
  Gate.Option('--views=' + FSiteFolder + '/views');
  Gate.Option('--context=' + FDataFolder + '/cancello.xml');
  Gate.Option('--db=bottega=' + FDataFolder + '/cancello.sqlite');
  Gate.Option('--quiet');
  Self.StartSite(Gate, '/stile.css');
  FGateBrowser := Self.NewBrowser(Gate);
  Self.Check('regole: un file, una pagina e l indice di una cartella della radice sotto una regola non escono a chi non è entrato (rimando all accesso; 401 a chi parla JSON)');
  Self.ExpectEquals('302 /admin/entra', Self.Outside('/riservati/nota.txt'), 'il file');
  FGateLast.ExpectNoText('riservat');
  Self.ExpectEquals('302 /admin/entra', Self.Outside('/riservati/pagina.psp'), 'la pagina');
  FGateLast.ExpectNoText('riservat');
  Self.ExpectEquals('302 /admin/entra', Self.Outside('/riservati/sotto/'), 'l''indice');
  FGateLast.ExpectNoText('riservat');
  Self.NewBrowser(Gate).WithHeader('Accept', 'application/json').Get('/riservati/nota.txt').ExpectStatus(401);
  Self.Expect(Self.NewBrowser(Gate).Send('POST', '/riservati/nota.txt', '', '').Status <> 405, 'un POST sul file riservato dà 405');
  Self.Check('regole: lo stesso file chiesto scrivendo l indirizzo in altri modi non esce');
  for Index := 0 to High(OtherWays) do
  begin
    Self.Outside(OtherWays[Index]);
    Self.Expect(not FGateLast.Contains('riservat'), 'esce: ' + OtherWays[Index]);
  end;
  Self.Check('regole: ciò che è fuori dalla regola esce come sempre');
  Self.ExpectEquals('200 ', Self.Outside('/stile.css'), 'il foglio di stile');
  Self.ExpectEquals('200 ', Self.Outside('/'), 'la home');
  Self.FreshToken(FGateBrowser, 'admin/entra');
  FGateBrowser.Post('admin/entra', ['nome=prova', 'parola=parola-solo-per-la-prova']);
  Self.Check('regole: l amministratore che ha dato la parola ma non ha ancora attivato il secondo fattore non riceve nulla');
  Self.ExpectEquals('302 /admin/entra', Self.Outside('/riservati/nota.txt'), 'il file');
  FGateLast.ExpectNoText('riservat');
  Self.ExpectEquals('302 /admin/entra', Self.Outside('/riservati/pagina.psp'), 'la pagina');
  FGateLast.ExpectNoText('riservat');
  FGateBrowser.Get('admin/attiva');
  FGateBrowser.Post('admin/attiva', ['codice=' + Self.TotpCodeFrom(FDataFolder + '/cancello.sqlite', 'prova')]);
  Self.Check('regole: chi è entrato riceve il file, la pagina e l indice');
  Self.ExpectEquals('200 ', Self.Outside('/riservati/nota.txt'), 'il file');
  FGateLast.ExpectBody('nota riservata' + #10);
  Self.ExpectEquals('200 ', Self.Outside('/riservati/pagina.psp'), 'la pagina');
  Self.Expect(StartsStr('pagina riservata', FGateLast.Body), 'la pagina riservata dice "' + FGateLast.Body + '"');
  Self.ExpectEquals('200 ', Self.Outside('/riservati/sotto/'), 'l''indice');
  Self.Expect(StartsStr('indice riservato', FGateLast.Body), 'l''indice riservato dice "' + FGateLast.Body + '"');
  Gate.Stop();
end;

{ Una richiesta all'API: senza cookie, col token se c'è e il corpo in JSON se c'è. }
function TBottegaLiveTests.Api(const Method, Path, Token, Json: string): TTestResponse;
var
  Client: TTestBrowser;
begin
  Client := Self.Stranger();
  if Token <> '' then
    Client.WithHeader('Authorization', 'Bearer ' + Token);
  if Json <> '' then
    Result := Client.Send(Method, Path, 'application/json', Json)
  else
    Result := Client.Send(Method, Path, '', '');
end;

{ Il token appena creato, dalla pagina che lo mostra (una volta sola, dopo il rimando). }
function TBottegaLiveTests.NewToken(Browser: TTestBrowser): string;
begin
  Result := Browser.Get('admin/profilo').Between('<code id="token-nuovo">', '</code>');
end;

{ L'API REST dei prodotti (/api/prodotti): JSON, senza sessione; per scrivere un token personale, che
  un utente dell'area riservata crea dal suo profilo. Il server riparte su una base nuova, con
  l'amministratore della prova. }
procedure TBottegaLiveTests.RestApi;
var
  Port, Index: Int;
  Created, WriteToken, ReadToken, Mangled, Number, HandheldToken, LastToken, Invented: string;
  Profile, Born, Log, Stopped, Cors: TTestResponse;
begin
  Port := FSite.Port;
  FSite.Stop();
  FSite := Self.NewSite(ProgramFolder() + '/bottega');
  FSite.UsePort(Port);
  FSite.Environment('BOTTEGA_ADMIN', 'prova');
  FSite.Environment('BOTTEGA_ADMIN_PASSWORD', 'parola-solo-per-la-prova');
  Self.SiteOptions(FSite, 'api.sqlite');
  FSite.Option('--uploads=' + FDataFolder + '/caricati');
  FSite.Option('--quiet');
  Self.StartSite(FSite, '/stile.css');
  FTotpBase := FDataFolder + '/api.sqlite';
  FVisitor.ClearCookies();
  FOtherVisitor.ClearCookies();
  Self.FreshToken(FVisitor, 'admin/entra');
  Self.Enter(FVisitor, 'prova', 'parola-solo-per-la-prova');
  Self.FreshToken(FVisitor, 'admin/profilo');
  Self.Check('token: senza nome, o con un ambito inventato, rifiutato');
  Self.Submit(FVisitor, 'admin/profilo/token', ['nome=', 'ambito=scrittura', 'giorni=30']);
  FLast.ExpectText('Dai un nome al token');
  Self.Submit(FVisitor, 'admin/profilo/token', ['nome=Gestionale', 'ambito=tutto', 'giorni=30']);
  FLast.ExpectText('Scegli che cosa');
  Self.ExpectEquals('', Self.NewToken(FVisitor), 'token mostrato dopo un rifiuto');
  FVisitor.Get('admin/profilo').ExpectNoText('<td>Gestionale</td>');
  Created := Self.Submit(FVisitor, 'admin/profilo/token', ['nome=Gestionale', 'ambito=scrittura', 'giorni=30']);
  WriteToken := Self.NewToken(FVisitor);
  Self.Submit(FVisitor, 'admin/profilo/token', ['nome=Sito vetrina', 'ambito=lettura', 'giorni=0']);
  ReadToken := Self.NewToken(FVisitor);
  Self.Check('token: creato, mostrato una volta sola dopo il rimando (psp_…, 69 caratteri; ricaricando non c è più); poi in tabella col nome e ciò che può, e nella base c è solo l impronta');
  Self.ExpectEquals('302 /admin/profilo', Created, 'creazione del token');
  Self.ExpectEquals('', Self.NewToken(FVisitor), 'token mostrato ricaricando');
  Self.ExpectNumber(69, Length(WriteToken), 'lunghezza del token che scrive');
  Self.ExpectNumber(69, Length(ReadToken), 'lunghezza del token che legge');
  Self.Expect(WriteToken <> ReadToken, 'i due token sono uguali');
  Profile := FVisitor.Get('admin/profilo');
  Profile.ExpectText('<td>Gestionale</td><td>lettura scrittura</td>');
  Self.Expect(HasMatch(Profile.Body, '<td>Sito vetrina</td><td>lettura</td>.*<td>mai</td><td>mai</td>'), 'la riga di «Sito vetrina» non è quella attesa');
  Profile.ExpectNoText(Copy(WriteToken, 21, 48));
  Self.Expect(Pos(Copy(WriteToken, 21, 48), FileText(FDataFolder + '/api.sqlite')) < 0, 'il segreto del token è nella base in chiaro');
  { lo stesso token con l'ultima cifra cambiata (in una diversa di sicuro: 0 diventa 1, le altre 0) }
  if Copy(WriteToken, Length(WriteToken) - 1, 1) = '0' then
    Mangled := Copy(WriteToken, 0, Length(WriteToken) - 1) + '1'
  else
    Mangled := Copy(WriteToken, 0, Length(WriteToken) - 1) + '0';
  Invented := 'psp_0123456789abcdef_';
  Self.Check('api: l elenco a pagine di 20, e la scheda di un prodotto');
  Self.Expect(HasMatch(Self.Api('GET', 'api/prodotti?pagina=2', '', '').Body, '"page":2,"pageSize":20,"total":[0-9]*,"pages":[0-9]*\}$'), 'la seconda pagina non finisce coi conti');
  Self.Api('GET', 'api/prodotti', '', '').ExpectCount('"Id":', 20);
  Self.Expect(HasMatch(Self.Api('GET', 'api/prodotti/1', '', '').Body, '^\{"Categoria":"[^"]*","CategoriaId":[0-9]*,.*"Id":1,.*"Prezzo":[0-9]*,'), 'la scheda del prodotto 1 non è quella attesa');
  Self.Check('api: gli errori sono JSON (404, 400 per un numero che non lo è, 405, e il 404 centrale a chi lo chiede)');
  Self.Api('GET', 'api/prodotti/99999', '', '').ExpectStatus(404).ExpectBody('{"status":404,"title":"Not Found","detail":"Nessun prodotto col numero 99999."}');
  Self.Api('GET', 'api/prodotti/abc', '', '').ExpectStatus(400).ExpectText('"status":400,');
  Self.Api('PATCH', 'api/prodotti/1', WriteToken, '{}').ExpectStatus(405).ExpectText('"status":405,');
  Born := Self.Stranger().WithHeader('Accept', 'application/json').Get('api/prodotti/1/altro');
  Born.ExpectStatus(404);
  Self.Expect(StartsStr('{"status":404,', Born.Body), 'il 404 centrale non è JSON: "' + Born.Body + '"');
  Self.Check('api: scrivere senza token, con uno inventato, o con la sessione del browser: 401 con WWW-Authenticate, e nulla è scritto');
  Born := Self.Api('POST', 'api/prodotti', '', '{"nome":"x","prezzo":100,"categoriaId":1}');
  Born.ExpectStatus(401);
  Self.ExpectEquals('Unauthorized', Born.Reason, 'motivo della risposta');
  Self.ExpectEquals('Bearer', Born.Header('WWW-Authenticate'), 'WWW-Authenticate');
  Self.Api('DELETE', 'api/prodotti/1', Invented + Format('%.48d', [0]), '').ExpectStatus(401);
  Self.Api('DELETE', 'api/prodotti/1', Mangled, '').ExpectStatus(401);
  FVisitor.Send('DELETE', 'api/prodotti/1', '', '').ExpectStatus(401);
  Self.Api('GET', 'api/prodotti/1', '', '').ExpectStatus(200);
  Self.Check('api: un token di sola lettura non scrive: 403, col motivo in JSON');
  Self.Api('DELETE', 'api/prodotti/1', ReadToken, '').ExpectStatus(403).ExpectText('"status":403,').ExpectText('ambito');
  Self.Api('GET', 'api/prodotti/1', '', '').ExpectStatus(200);
  Self.Check('api: un corpo da modulo è rifiutato (415), dati che non vanno 422, un tipo sbagliato 400');
  Self.Stranger().WithHeader('Authorization', 'Bearer ' + WriteToken).Send('POST', 'api/prodotti', 'application/x-www-form-urlencoded', 'nome=x').ExpectStatus(415);
  Self.Api('POST', 'api/prodotti', WriteToken, '{"nome":"Lampada di prova","prezzo":0,"categoriaId":1}').ExpectStatus(422)
    .ExpectBody('{"status":422,"title":"Unprocessable Content","detail":"Il prezzo è in centesimi, maggiore di zero."}');
  Self.Api('POST', 'api/prodotti', WriteToken, '{"nome":"x","prezzo":100,"categoriaId":999}').ExpectStatus(422).ExpectText('La categoria 999 non esiste');
  Self.Api('POST', 'api/prodotti', WriteToken, '{"nome":"x","prezzo":"caro","categoriaId":1}').ExpectStatus(400).ExpectText('«Prezzo» non è un numero intero');
  Born := Self.Api('POST', 'api/prodotti', WriteToken, '{"nome":"Lampada di prova","descrizione":"Da tavolo","prezzo":1990,"categoriaId":1,"giacenza":4,"pesoG":800}');
  Number := '';
  if StartsStr('/api/prodotti/', Born.Header('Location')) then
    Number := AfterLast(Born.Header('Location'), '/');
  Self.Check('api: creare dà 201 con l indirizzo; nasce fuori vendita: lo vede chi porta un token, il negozio no');
  Born.ExpectStatus(201);
  Self.ExpectEquals('Created', Born.Reason, 'motivo della risposta');
  Self.Expect(Number <> '', 'la risposta non dice l''indirizzo del prodotto nato: "' + Born.Header('Location') + '"');
  Born.ExpectText('"Id":' + Number + ',"Indirizzo":"cucina/lampada-di-prova","InOfferta":false,"InVendita":false,"Nome":"Lampada di prova"');
  Self.Api('GET', 'api/prodotti/' + Number, '', '').ExpectStatus(404);
  Self.Api('GET', 'api/prodotti/' + Number, WriteToken, '').ExpectStatus(200);
  FVisitor.Get('cucina/lampada-di-prova').ExpectStatus(404);
  Self.Check('api: PUT lo riscrive e lo mette in vendita: ora c è anche nel negozio');
  Born := Self.Api('PUT', 'api/prodotti/' + Number, WriteToken, '{"nome":"Lampada cambiata","prezzo":2150,"categoriaId":1,"giacenza":4,"colore":"#AA3300","inVendita":true}');
  Born.ExpectStatus(200);
  Self.Expect(HasMatch(Born.Body, '"Colore":"#aa3300".*"InVendita":true,"Nome":"Lampada cambiata".*"Prezzo":2150,'), 'la scheda riscritta non è quella attesa: "' + Born.Body + '"');
  Self.Api('GET', 'api/prodotti/' + Number, '', '').ExpectStatus(200);
  FVisitor.Get('cucina/lampada-di-prova').ExpectText('Lampada cambiata');
  Self.Check('api: DELETE lo toglie dalla vendita (204), e un numero che non c è dà 404');
  Self.Api('DELETE', 'api/prodotti/' + Number, WriteToken, '').ExpectStatus(204);
  Self.Api('GET', 'api/prodotti/' + Number, '', '').ExpectStatus(404);
  FVisitor.Get('cucina/lampada-di-prova').ExpectStatus(404);
  Self.Api('DELETE', 'api/prodotti/99999', WriteToken, '').ExpectStatus(404);
  Self.Check('registro: le scritture dall API, a nome di chi ha il token e con l identificativo del token (mai il segreto)');
  Log := FVisitor.Get('admin/registro?gruppo=prodotto');
  Log.ExpectText('<td>prova</td><td>prodotto.creato</td><td>Lampada di prova</td><td>numero ' + Number + ', dall’API, token ' + Copy(WriteToken, 4, 16) + '</td>')
    .ExpectText('<td>prodotto.modificato</td><td>Lampada cambiata</td>').ExpectText('<td>prodotto.fuori-vendita</td><td>Lampada cambiata</td>');
  FVisitor.Get('admin/registro?gruppo=token').ExpectText('<td>prova</td><td>token.creato</td><td>Gestionale</td><td>ambiti: lettura scrittura</td>');
  FVisitor.Get('admin/registro').ExpectNoText(Copy(WriteToken, 21, 48));
  { un secondo utente, col ruolo che cambia il catalogo: il suo token scrive finché il ruolo resta }
  Self.Submit(FVisitor, 'admin/utenti/nuovo', ['nome=Magazzino', 'ruolo=catalogo', 'parola=parola-del-magazzino']);
  Self.FreshToken(FOtherVisitor, 'admin/entra');
  Self.Enter(FOtherVisitor, 'magazzino', 'parola-del-magazzino');
  Self.FreshToken(FOtherVisitor, 'admin/profilo');
  Self.Submit(FOtherVisitor, 'admin/profilo/token', ['nome=Palmare', 'ambito=scrittura', 'giorni=7']);
  HandheldToken := Self.NewToken(FOtherVisitor);
  Self.Check('ruoli: il token di chi cambia il catalogo scrive; tolto il ruolo, dalla richiesta dopo è 403, e un token che scrive non lo ottiene più');
  Self.Api('DELETE', 'api/prodotti/99999', HandheldToken, '').ExpectStatus(404);
  Self.ExpectEquals('302 /admin/utenti', Self.Submit(FVisitor, 'admin/utenti/2', ['ruolo=ordini', 'attivo=1']), 'ruolo tolto');
  Self.Api('DELETE', 'api/prodotti/99999', HandheldToken, '').ExpectStatus(403).ExpectText('"status":403,');
  Self.Submit(FOtherVisitor, 'admin/profilo/token', ['nome=Altro', 'ambito=scrittura', 'giorni=7']);
  FLast.ExpectText('può solo leggere');
  Self.ExpectEquals('', Self.NewToken(FOtherVisitor), 'token nato a chi può solo leggere');
  Self.Check('token: ognuno vede e revoca solo i suoi');
  FVisitor.Get('admin/profilo').ExpectNoText('<td>Palmare</td>');
  FOtherVisitor.Get('admin/profilo').ExpectText('<td>Palmare</td>');
  Self.ExpectEquals('302 /admin/profilo', Self.Submit(FVisitor, 'admin/profilo/token/revoca', ['id=' + Copy(HandheldToken, 4, 16)]), 'revoca del token di un altro');
  FVisitor.Get('admin/profilo').ExpectText('non c’è più');
  FOtherVisitor.Get('admin/profilo').ExpectText('<td>Palmare</td>');
  Self.Check('token: revocato, non vale più dalla richiesta dopo (il prodotto fuori vendita torna a non esistere per lui)');
  Self.Api('GET', 'api/prodotti/' + Number, ReadToken, '').ExpectStatus(200);
  Self.ExpectEquals('302 /admin/profilo', Self.Submit(FVisitor, 'admin/profilo/token/revoca', ['id=' + Copy(ReadToken, 4, 16)]), 'revoca');
  Self.Api('GET', 'api/prodotti/' + Number, ReadToken, '').ExpectStatus(404);
  FVisitor.Get('admin/profilo').ExpectNoText('<td>Sito vetrina</td>');
  FVisitor.Get('admin/registro?gruppo=token').ExpectText('<td>prova</td><td>token.revocato</td><td>' + Copy(ReadToken, 4, 16) + '</td>');
  Self.Check('token: cambiata la parola d ordine, i token di quell utente cadono; la sua sessione resta');
  Self.ExpectEquals('302 /admin/profilo', Self.Submit(FVisitor, 'admin/profilo', ['attuale=parola-solo-per-la-prova', 'nuova=parola-nuova-della-prova', 'ripeti=parola-nuova-della-prova']), 'parola cambiata');
  FVisitor.Get('admin/ordini').ExpectStatus(200);
  Self.Api('DELETE', 'api/prodotti/1', WriteToken, '').ExpectStatus(401);
  Self.Api('GET', 'api/prodotti/1', '', '').ExpectStatus(200);
  Self.Check('api: da un browser di un altro sito si può solo leggere (CORS)');
  Cors := Self.Stranger().WithHeader('Origin', 'https://altro.example.it').WithHeader('Access-Control-Request-Method', 'GET').Send('OPTIONS', 'api/prodotti', '', '');
  Cors.ExpectStatus(204);
  Self.ExpectEquals('No Content', Cors.Reason, 'motivo della risposta');
  Self.ExpectEquals('*', Cors.Header('Access-Control-Allow-Origin'), 'Access-Control-Allow-Origin');
  Self.ExpectEquals('GET', Cors.Header('Access-Control-Allow-Methods'), 'Access-Control-Allow-Methods');
  { per ultimo: dopo, da questo indirizzo i token non si guardano più per cinque minuti }
  Self.Check('api: troppi token sbagliati dallo stesso indirizzo: 429 con Retry-After, anche per uno giusto; leggere senza token resta libero');
  Self.FreshToken(FVisitor, 'admin/profilo');
  Self.Submit(FVisitor, 'admin/profilo/token', ['nome=Ultimo', 'ambito=scrittura', 'giorni=1']);
  LastToken := Self.NewToken(FVisitor);
  Self.ExpectNumber(69, Length(LastToken), 'lunghezza dell''ultimo token');
  Self.Api('DELETE', 'api/prodotti/99999', LastToken, '').ExpectStatus(404);
  for Index := 1 to 25 do
    Self.Api('DELETE', 'api/prodotti/99999', Invented + Format('%.48d', [Index]), '');
  Stopped := Self.Api('DELETE', 'api/prodotti/99999', LastToken, '');
  Stopped.ExpectStatus(429);
  Self.Expect(HasMatch(Stopped.Header('Retry-After'), '^[0-9]'), 'Retry-After è "' + Stopped.Header('Retry-After') + '"');
  Self.Api('GET', 'api/prodotti/1', '', '').ExpectStatus(200);
end;

{ Avvia una bottega che spedisce attraverso il relay con quella parola, fa un ordine, la ferma: l'esito
  dell'ordine, e in FMailOutput ciò che il programma ha scritto. }
function TBottegaLiveTests.OrderThroughRelay(const Password, Certificates: string; RelayPort: Int): string;
var
  Shop: TTestSite;
  Buyer: TTestBrowser;
  Names: TList<string>;
  Index, ExitCode, Waited, LettersBefore: Int;
begin
  LettersBefore := 0;
  if DirectoryExists(FDataFolder + '/relay') then
    LettersBefore := FilesIn(FDataFolder + '/relay').Count;
  PutFile(FDataFolder + '/posta.parola', Password + #10);
  CommandOutput(['chmod', '600', FDataFolder + '/posta.parola'], ExitCode);
  Names := FilesIn(FDataFolder);
  for Index := 0 to Names.Count - 1 do
    if StartsStr('posta.sqlite', Names[Index]) then
      DeleteTree(FDataFolder + '/' + Names[Index]);
  Shop := Self.NewSite(ProgramFolder() + '/bottega');
  Self.SiteOptions(Shop, 'posta.sqlite');
  Shop.Option('--mail=smtps://ordini@example.com@localhost:' + IntToStr(RelayPort));
  Shop.Option('--mail-ca=' + Certificates + '/ca.pem');
  Shop.Option('--mail-password-file=' + FDataFolder + '/posta.parola');
  Shop.Option('--mail-from=ordini@example.com');
  Shop.Option('--uploads=' + FDataFolder + '/caricati');
  Self.StartSite(Shop, '/stile.css');
  Buyer := Self.NewBrowser(Shop);
  Buyer.Token := Buyer.Get('cucina/tagliere-in-ulivo').FormToken();
  Buyer.Post('carrello', ['azione=aggiungi', 'id=2', 'quanti=1']);
  Buyer.Post('checkout', ['nome=Anna', 'cognome=Rossi', 'email=anna@example.com', 'indirizzo=Via Roma 1', 'cap=20100',
    'citta=Milano', 'provincia=mi', 'paese=IT']);
  Result := Outcome(Buyer.Post('conferma', ['sped=standard', 'modo=contrassegno']));
  { la lettera è nella coda: parte un attimo dopo la risposta, quindi si aspetta che arrivi al
    relay, o che il programma dica perché non è partita }
  Waited := 0;
  while (FilesIn(FDataFolder + '/relay').Count = LettersBefore) and (Pos('risposta 535', Shop.Output()) < 0) and (Waited < 80) do
  begin
    PauseMs(100);
    Waited := Waited + 1;
  end;
  Shop.Stop();
  FMailOutput := Shop.Output();
end;

{ Posta attraverso un relay col TLS e l'ingresso (come un fornitore di posta): la conferma dell'ordine
  arriva sotto TLS a nome dell'utente del relay; con la parola sbagliata l'ordine si fa lo stesso e il
  registro dice perché la lettera non è partita. Un'altra bottega, su un'altra porta e un'altra base. }
procedure TBottegaLiveTests.MailThroughARelay;
var
  Certificates, Tools, Order, Letter: string;
  Relay: TTestSite;
begin
  Certificates := GetEnvironmentVariable('MAILKIT_SRC');
  if Certificates = '' then
  begin
    Tools := GetEnvironmentVariable('PSP_TOOLS');
    if Tools = '' then
      Tools := GetEnvironmentVariable('HOME') + '/.cache/psp';
    Certificates := Tools + '/mailkit';
  end;
  Certificates := Certificates + '/src/test/tls';
  Relay := Self.NewSite('/usr/bin/env');
  Relay.PortOption := '';
  Relay.Option('python3');
  Relay.Option(FToolsFolder + '/relay_finto.py');
  Relay.Option(IntToStr(Relay.Port));
  Relay.Option(FDataFolder + '/relay');
  Relay.Option('--tls=' + Certificates + '/server.pem,' + Certificates + '/server.key');
  Relay.Option('--auth=ordini@example.com:parola-del-relay');
  Relay.Start();
  PauseMs(1000);
  Order := Self.OrderThroughRelay('parola-del-relay', Certificates, Relay.Port);
  Self.Check('posta via relay col TLS: l ordine è creato');
  Self.Expect(StartsStr('302 /grazie/BT', Order), 'l''esito dell''ordine è "' + Order + '"');
  Self.Check('posta via relay col TLS: la conferma arriva sotto TLS, a nome dell utente del relay');
  Self.ExpectNumber(1, FilesIn(FDataFolder + '/relay').Count, 'lettere arrivate al relay');
  Letter := ReplaceAll(FileText(FDataFolder + '/relay/001.eml'), #13, '');
  Self.Expect(HasMatch(Letter, '^X-Envelope-Tls: TLSv1'), 'la lettera non è arrivata sotto TLS');
  Self.Expect(HasMatch(Letter, '^X-Envelope-User: ordini@example.com'), 'la lettera non è a nome dell''utente del relay');
  Self.Expect(HasMatch(Letter, '^X-Envelope-To: anna@example.com'), 'la busta non è per anna@example.com');
  Self.Expect(HasMatch(Letter, '^To: <anna@example.com>'), 'la lettera non è per anna@example.com');
  Order := Self.OrderThroughRelay('parola-sbagliata', Certificates, Relay.Port);
  Self.Check('posta via relay, parola sbagliata: l ordine si fa lo stesso, la lettera no, e il registro dice perché (senza la parola)');
  Self.Expect(StartsStr('302 /grazie/BT', Order), 'l''esito dell''ordine è "' + Order + '"');
  Self.ExpectNumber(1, FilesIn(FDataFolder + '/relay').Count, 'lettere arrivate al relay');
  Self.Expect(HasMatch(FMailOutput, 'posta, localhost:' + IntToStr(Relay.Port) + ': utente o parola d.ordine rifiutati: risposta 535'),
    'il programma non dice perché la lettera non è partita: "' + FMailOutput + '"');
  Self.Expect(Pos('parola-sbagliata', FMailOutput) < 0, 'la parola d''ordine è in ciò che il programma ha scritto');
  Relay.Stop();
end;

{ I lavori in sottofondo: quello del sito (di notte toglie le righe vecchie dei registri finite nella
  base) con un file del sito che lo fa girare ogni secondo e tenere due righe; poi lo stesso
  programma coi lavori spenti. Le righe le scrive e le rilegge uno script, dal file della base. }
procedure TBottegaLiveTests.BackgroundJobs;
const
  Kept = 'row 3,row 4|2|0';
var
  Context, Script, Database, Rows: string;
  Jobs, Idle: TTestSite;
  ExitCode, Waited: Int;
begin
  Context := ReplaceAll(FileText(FSiteFolder + '/context.xml'), '<migrations db="bottega" path="migrazioni"/>',
    '<migrations db="bottega" path="' + FSiteFolder + '/migrazioni"/>');
  Context := ReplaceAll(Context, 'at="03:40"', 'every="1s"');
  Context := ReplaceAll(Context, 'at="03:45"', 'every="1s"');
  Context := ReplaceAll(Context, 'at="03:50"', 'every="1s"');
  Context := ReplaceAll(Context, '<property name="Keep" value="20000"/>', '<property name="Keep" value="2"/>');
  PutFile(FDataFolder + '/lavori.xml', Context);
  Script := FDataFolder + '/righe.py';
  PutFile(Script, 'import sqlite3, sys' + #10
    + 'base = sqlite3.connect(sys.argv[1], timeout=5)' + #10
    + 'if sys.argv[2] == "fill":' + #10
    + '    for number in range(5):' + #10
    + '        base.execute("insert into app_logs (level, logger, request, message) values (?, ?, ?, ?)",' + #10
    + '                     ("WARN", "test", "", "row %d" % number))' + #10
    + '        base.execute("insert into registro (quando, utente_id, utente_nome, azione, oggetto, dettaglio, indirizzo) "' + #10
    + '                     "values (?, 0, ?, ?, ?, ?, ?)", ("2026-01-01 10:00:00", "test", "prova.riga", str(number), "", ""))' + #10
    + '    base.execute("insert into psp_tokens (id, user_id, user_version, name, token_hash, scope, created_at, expires_at, "' + #10
    + '                 "last_used_at, revoked) values (?, ?, 1, ?, ?, ?, 0, 0, 0, 1)", ("revoked", "1", "test", "none", ""))' + #10
    + '    base.commit()' + #10
    + 'print(",".join(row[0] for row in base.execute("select message from app_logs order by id"))' + #10
    + '      + "|%d|%d" % (base.execute("select count(*) from registro").fetchone()[0],' + #10
    + '                    base.execute("select count(*) from psp_tokens").fetchone()[0]))' + #10);
  Database := FDataFolder + '/lavori.sqlite';
  Jobs := Self.NewSite(ProgramFolder() + '/bottega');
  Jobs.Option('--root=' + FSiteFolder + '/www');
  Jobs.Option('--views=' + FSiteFolder + '/views');
  Jobs.Option('--context=' + FDataFolder + '/lavori.xml');
  Jobs.Option('--db=bottega=' + Database);
  Self.StartSite(Jobs, '/stile.css');
  CommandOutput(['python3', Script, Database, 'fill'], ExitCode);
  Rows := '';
  Waited := 0;
  while (Rows <> Kept) and (Waited < 12) do
  begin
    PauseMs(500);
    Waited := Waited + 1;
    Rows := Trim(CommandOutput(['python3', Script, Database, 'read'], ExitCode));
  end;
  Self.Check('lavori: le pulizie del sito, fatte girare ogni secondo, tengono le ultime due righe dei registri e del registro dell area e tolgono il token revocato; il programma dice quanti lavori ha e si ferma con esito 0');
  Self.Expect(Pos('every="1s"', Context) >= 0, 'il file del sito non dichiara più il lavoro alle 03:40');
  Self.ExpectEquals(Kept, Rows, 'le righe rimaste (registri, registro dell''area, token)');
  Self.Expect(Pos('lavori in sottofondo: dichiarati 3, al più 1 insieme', Jobs.Output()) >= 0, 'il programma non dice dei lavori: ' + Jobs.Output());
  Self.Expect(Pos('fallito', Jobs.Output()) < 0, 'un lavoro è fallito: ' + Jobs.Output());
  Self.ExpectNumber(0, Jobs.Stop(), 'esito dell''arresto');
  Idle := Self.NewSite(ProgramFolder() + '/bottega');
  Idle.Option('--root=' + FSiteFolder + '/www');
  Idle.Option('--views=' + FSiteFolder + '/views');
  Idle.Option('--context=' + FDataFolder + '/lavori.xml');
  Idle.Option('--db=bottega=' + Database);
  Idle.Option('--job-workers=0');
  Self.StartSite(Idle, '/stile.css');
  CommandOutput(['python3', Script, Database, 'fill'], ExitCode);
  PauseMs(2500);
  Rows := Trim(CommandOutput(['python3', Script, Database, 'read'], ExitCode));
  Self.Check('lavori: con --job-workers=0 il sito risponde e i lavori non girano (le righe restano)');
  Self.ExpectEquals('row 3,row 4,row 0,row 1,row 2,row 3,row 4|7|1', Rows, 'le righe rimaste');
  Self.Expect(Pos('lavori in sottofondo: dichiarati 3, spenti', Idle.Output()) >= 0, 'il programma non dice che i lavori sono spenti');
  Self.NewBrowser(Idle).Get('/stile.css').ExpectStatus(200);
  Idle.Stop();
end;

{ La posta in coda: coi lavori spenti la conferma dell'ordine resta una riga di psp_jobs; un programma
  che i lavori li fa girare, sulla stessa base, la spedisce e toglie la riga. Le righe le legge uno
  script, dal file della base. }
procedure TBottegaLiveTests.MailInTheQueue;
var
  Script, Database, Folder, RowsIdle, RowsAfter, Order: string;
  Idle, Worker: TTestSite;
  Buyer: TTestBrowser;
  ExitCode, Waited, LettersIdle: Int;
begin
  Folder := FDataFolder + '/posta-coda';
  ForceDirectories(Folder);
  Database := FDataFolder + '/coda.sqlite';
  Script := FDataFolder + '/coda.py';
  PutFile(Script, 'import sqlite3, sys' + #10
    + 'base = sqlite3.connect(sys.argv[1], timeout=5)' + #10
    + 'print(",".join("%s %d" % (row[0], row[1]) for row in base.execute("select job, state from psp_jobs order by job")))' + #10);
  Idle := Self.NewSite(ProgramFolder() + '/bottega');
  Self.SiteOptions(Idle, 'coda.sqlite');
  Idle.Option('--mail=dir:' + Folder);
  Idle.Option('--mail-from=ordini@example.com');
  Idle.Option('--uploads=' + FDataFolder + '/caricati');
  Idle.Option('--job-workers=0');
  Self.StartSite(Idle, '/stile.css');
  Buyer := Self.NewBrowser(Idle);
  Buyer.Token := Buyer.Get('cucina/tagliere-in-ulivo').FormToken();
  Buyer.Post('carrello', ['azione=aggiungi', 'id=2', 'quanti=1']);
  Buyer.Post('checkout', ['nome=Anna', 'cognome=Rossi', 'email=anna@example.com', 'indirizzo=Via Roma 1', 'cap=20100',
    'citta=Milano', 'provincia=mi', 'paese=IT']);
  Order := Outcome(Buyer.Post('conferma', ['sped=standard', 'modo=contrassegno']));
  PauseMs(1500);
  RowsIdle := Trim(CommandOutput(['python3', Script, Database], ExitCode));
  LettersIdle := FilesIn(Folder).Count;
  Idle.Stop();
  Worker := Self.NewSite(ProgramFolder() + '/bottega');
  Self.SiteOptions(Worker, 'coda.sqlite');
  Worker.Option('--mail=dir:' + Folder);
  Worker.Option('--mail-from=ordini@example.com');
  Worker.Option('--uploads=' + FDataFolder + '/caricati');
  Self.StartSite(Worker, '/stile.css');
  RowsAfter := 'non letto';
  Waited := 0;
  while (RowsAfter <> '') and (Waited < 50) do
  begin
    PauseMs(100);
    Waited := Waited + 1;
    RowsAfter := Trim(CommandOutput(['python3', Script, Database], ExitCode));
  end;
  Self.Check('lavori: con --job-workers=0 la conferma dell ordine resta in coda (una riga di psp_jobs, nessuna lettera); un programma che fa girare i lavori, sulla stessa base, la spedisce e toglie la riga');
  Self.Expect(StartsStr('302 /grazie/BT', Order), 'l''esito dell''ordine è "' + Order + '"');
  Self.ExpectEquals('psp.mail 0', RowsIdle, 'le righe della coda coi lavori spenti');
  Self.ExpectNumber(0, LettersIdle, 'lettere partite coi lavori spenti');
  Self.ExpectEquals('', RowsAfter, 'le righe della coda dopo il secondo programma');
  Self.ExpectNumber(1, FilesIn(Folder).Count, 'lettere partite dal secondo programma');
  Self.Expect(Pos('To: <anna@example.com>', FileText(Folder + '/' + FilesIn(Folder)[0])) >= 0, 'la lettera non è per anna@example.com');
  Worker.Stop();
end;

procedure TBottegaLiveTests.TheShopTheReservedAreaAndTheApi;
begin
  FSiteFolder := ExtractFileDir(ProgramFolder());
  FToolsFolder := FSiteFolder + '/../../tools';
  FDataFolder := Self.NewFolder('bottega');
  FTotpBase := FDataFolder + '/base.sqlite';
  ForceDirectories(FDataFolder + '/posta');
  ForceDirectories(FDataFolder + '/caricati');
  PutFile(FDataFolder + '/registri.properties', LogSettings(FDataFolder));
  FSite := Self.NewSite(ProgramFolder() + '/bottega');
  { l'amministratore della prova: nome e parola valgono solo per questo server, su questa base }
  FSite.Environment('BOTTEGA_ADMIN', 'prova');
  FSite.Environment('BOTTEGA_ADMIN_PASSWORD', 'parola-solo-per-la-prova');
  FSite.Option('--root=' + FSiteFolder + '/www');
  FSite.Option('--views=' + FSiteFolder + '/views');
  FSite.Option('--context=' + FSiteFolder + '/context.xml');
  FSite.Option('--db=bottega=' + FDataFolder + '/base.sqlite');
  FSite.Option('--mail=dir:' + FDataFolder + '/posta');
  FSite.Option('--mail-from=ordini@example.com');
  FSite.Option('--uploads=' + FDataFolder + '/caricati');
  FSite.Option('--log-config=' + FDataFolder + '/registri.properties');
  FStatusPort := FreePort();
  FSite.Option('--status-port=' + IntToStr(FStatusPort));
  FSite.Option('--dev');
  Self.StartSite(FSite, '/stile.css');
  FVisitor := Self.NewBrowser(FSite);
  FOtherVisitor := Self.NewBrowser(FSite);

  Self.Catalog();
  Self.ActionsAndErrors();
  Self.Products();
  Self.WhatCannotBeAsked();
  Self.Cart();
  Self.PriceList();
  Self.Checkout();
  Self.AdminAccessAndSecondFactor();
  Self.ProductsAndPhotos();
  Self.CategoriesAndNewProducts();
  Self.ClosingTheArea();
  Self.UsersAndRoles();
  Self.AuditLog();
  Self.LoggersAndLoggedErrors();
  Self.TooManyAttempts();
  Self.RestartsAndReset();
  Self.SitemapAndPublicAddress();
  Self.PasswordRecovery();
  Self.ExternalProvider();
  Self.MigrationStatus();
  Self.SchemaDraft();
  Self.RefusedRows();
  Self.AnOldDatabaseWithRows();
  Self.ProtectedFiles();
  Self.RestApi();
  Self.MailThroughARelay();
  Self.BackgroundJobs();
  Self.MailInTheQueue();
  Self.Done();
end;

initialization
  SetWorkRoot(GetEnvironmentVariable('HOME') + '/.cache/psp/livetest');
  RegisterTest(TBottegaLiveTests);

end.
