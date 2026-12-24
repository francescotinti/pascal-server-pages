{ La bottega dall'inizio alla fine di un acquisto, su una base nuova: catalogo, azioni, errori in un
  punto solo, carrello, visti di recente, listino, checkout, ordine e conferma per posta. Il programma
  è quello appena compilato (target/bottega, accanto a questo). È una storia sola: ogni parte parte
  da ciò che ha lasciato quella prima (il carrello, l'ordine). }
unit bottega.livetests;

interface

uses
  blaise.testing, SysUtils, StrUtils, Generics.Collections, IO.Files,
  testclient, testclient.http, testclient.browser, testclient.site, testclient.text;

type
  TBottegaLiveTests = class(TLiveTestCase)
  private
    FSiteFolder, FDataFolder: string;
    FSite: TTestSite;
    FVisitor, FOtherVisitor: TTestBrowser;
    FHome, FProductPage: TTestResponse;
    FThanksPath: string;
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
  published
    procedure APurchaseFromTheCatalogToTheConfirmation;
  end;

implementation

{ I registri della prova: sull'uscita solo avvisi ed errori (come con --quiet), e in un file ciò che
  scrivono gli oggetti del sito (LogInfo), con la richiesta a cui stavano rispondendo. }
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
  Self.Check('conferma per posta spedita dal controller');
  ToAnna := False;
  WithCode := False;
  Letters := FilesIn(FDataFolder + '/posta');
  for Index := 0 to Letters.Count - 1 do
  begin
    Letter := FileText(FDataFolder + '/posta/' + Letters[Index]);
    ToAnna := ToAnna or (Pos('To: <anna@example.com>', Letter) >= 0);
    WithCode := WithCode or (Pos('BT20', Letter) >= 0);
  end;
  Self.Expect(ToAnna, 'nessuna lettera per anna@example.com fra le ' + IntToStr(Letters.Count) + ' della cartella');
  Self.Expect(WithCode, 'nessuna lettera col codice dell''ordine');
  Self.Check('carrello vuoto dopo l ordine');
  FVisitor.Get('carrello').ExpectText('Il carrello è vuoto');
  Self.Check('l ordine non si mostra a un altro visitatore');
  FOtherVisitor.Get(FThanksPath).ExpectStatus(404);
  Self.Check('carrello vuoto: il checkout rimanda al carrello');
  FOtherVisitor.Get('checkout').ExpectRedirect(302, '/carrello');
end;

procedure TBottegaLiveTests.APurchaseFromTheCatalogToTheConfirmation;
begin
  FSiteFolder := ExtractFileDir(ProgramFolder());
  FDataFolder := Self.NewFolder('bottega');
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
  Self.Done();
end;

initialization
  SetWorkRoot(GetEnvironmentVariable('HOME') + '/.cache/psp/livetest');
  RegisterTest(TBottegaLiveTests);

end.
