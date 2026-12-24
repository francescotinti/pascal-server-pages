{ L'emporio (examples/emporio: un sito di sole pagine) dall'inizio alla fine di un acquisto, su una
  base nuova: catalogo, indirizzi dal nome, desideri e carrello, checkout, spedizione, pagamento, la
  conferma per posta, e la sitemap con e senza indirizzo pubblico. Il server è quello appena compilato
  (target/pspd, accanto a questo programma). }
unit emporio.livetests;

interface

uses
  blaise.testing, SysUtils, StrUtils, Generics.Collections, Encoding.Base64, Xml.Parser, pspdb,
  testclient, testclient.http, testclient.browser, testclient.site;

type
  TEmporioLiveTests = class(TLiveTestCase)
  private
    FSiteFolder, FDataFolder: string;
    FSite: TTestSite;
    FVisitor: TTestBrowser;
    FProductPage: TTestResponse;
    FOrderCode: string;
    function StartServer(const Extra: string): TTestSite;
    function Stranger: TTestBrowser;
    function Status(const Path: string): Int;
    function SendAddress(const PostCode, City, Province, Country: string): TTestResponse;
    function InsertProductWithoutAddress: Int;
    procedure DeleteProduct(Id: Int);
    procedure Catalog;
    procedure WishesAndCart;
    procedure Checkout;
    procedure AfterTheOrder;
    procedure Sitemap;
  published
    procedure APurchaseFromTheCatalogToTheConfirmation;
  end;

implementation

{ Solo minuscole, cifre e trattini: la forma di un nome negli indirizzi. }
function IsSlug(const Text: string): Boolean;
var
  Index, Value: Int;
begin
  Result := Text <> '';
  for Index := 0 to Length(Text) - 1 do
  begin
    Value := Text[Index];
    if not (((Value >= 97) and (Value <= 122)) or ((Value >= 48) and (Value <= 57)) or (Value = 45)) then
      Exit(False);
  end;
end;

{ Il testo di una lettera salvata dal server: ciò che segue le intestazioni, tolto il base64. }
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

function TEmporioLiveTests.StartServer(const Extra: string): TTestSite;
begin
  Result := Self.NewSite(ProgramFolder() + '/pspd');
  Result.Option('--root=' + FSiteFolder + '/www');
  Result.Option('--db=emporio=' + FDataFolder + '/base.sqlite');
  if Extra <> '' then
    Result.Option(Extra);
  Result.Option('--quiet');
  Result.Option('--dev');
  Self.StartSite(Result, '/stile.css');
end;

{ Un visitatore mai visto: nessun cookie. }
function TEmporioLiveTests.Stranger: TTestBrowser;
begin
  Result := Self.NewBrowser(FSite);
end;

function TEmporioLiveTests.Status(const Path: string): Int;
begin
  Result := FVisitor.Get(Path).Status;
end;

function TEmporioLiveTests.SendAddress(const PostCode, City, Province, Country: string): TTestResponse;
begin
  Result := FVisitor.Post('checkout.psp', ['nome=Ada', 'cognome=D''Amico <b>', 'email=ada@example.com',
    'telefono=021234', 'indirizzo=Via Roma 1', 'cap=' + PostCode, 'citta=' + City, 'provincia=' + Province,
    'paese=' + Country]);
end;

function TEmporioLiveTests.InsertProductWithoutAddress: Int;
var
  Registry: TPspDbRegistry;
  Session: TPspDbSession;
begin
  Registry := TPspDbRegistry.Create();
  Registry.Add('emporio', FDataFolder + '/base.sqlite');
  Session := TPspDbSession.Create(Registry);
  try
    Session.Prepare('emporio', 'insert into prodotti (categoria_id, nome, descrizione, prezzo, peso_g, giacenza, '
      + 'arrivato, colore) values (1, :nome, :descrizione, 100, 10, 1, :arrivato, :colore)');
    Session.ParamText('nome', 'Senza indirizzo');
    Session.ParamText('descrizione', 'x');
    Session.ParamText('arrivato', '2000-01-01');
    Session.ParamText('colore', '#888888');
    Session.Execute();
    Session.Prepare('emporio', 'select max(id) as ultimo from prodotti');
    Result := Int(Session.FieldInt('ultimo'));
  finally
    Session.Finish();
  end;
end;

procedure TEmporioLiveTests.DeleteProduct(Id: Int);
var
  Registry: TPspDbRegistry;
  Session: TPspDbSession;
begin
  Registry := TPspDbRegistry.Create();
  Registry.Add('emporio', FDataFolder + '/base.sqlite');
  Session := TPspDbSession.Create(Registry);
  try
    Session.Prepare('emporio', 'delete from prodotti where id = :id');
    Session.ParamInteger('id', Id);
    Self.ExpectNumber(1, Session.Execute(), 'righe tolte dalla tabella dei prodotti');
  finally
    Session.Finish();
  end;
end;

procedure TEmporioLiveTests.Catalog;
var
  Home, Category, Redirect: TTestResponse;
  Official, OfficialName, CardAddress: string;
  Slash, NewProduct: Int;
begin
  Home := FVisitor.Get('index.psp');
  Self.Check('home: 5 arrivi e 5 offerte');
  Home.ExpectCount('class="scheda"', 10);
  Self.Check('home: classifica di 5 prodotti per ognuna delle 4 categorie');
  Home.ExpectCount(' venduti</small>', 20);
  Self.Check('home: le offerte hanno il prezzo barrato');
  Home.ExpectText('<s>34,00 €</s> <b class="offerta">28,90 €</b>');

  Category := FVisitor.Get('categoria.psp?c=cucina');
  Self.Check('categoria: 9 prodotti nella prima pagina');
  Category.ExpectCount('class="scheda"', 9);
  Self.Check('categoria: pagina 1 di 2, indietro spento, avanti acceso');
  Category.ExpectText('Pagina 1 di 2').ExpectText('spento">← Indietro').ExpectText('rel="next"');
  Category := FVisitor.Get('categoria.psp?c=cucina&p=2');
  Self.Check('categoria: i 3 rimanenti nella seconda');
  Category.ExpectCount('class="scheda"', 3).ExpectText('rel="prev"');
  Self.Check('categoria: una pagina oltre l''ultima porta all''ultima');
  FVisitor.Get('categoria.psp?c=cucina&p=99').ExpectText('Pagina 2 di 2');
  Self.Check('categoria: ordinamento per prezzo, il meno caro per primo');
  Category := FVisitor.Get('categoria.psp?c=cucina&o=prezzo');
  Self.Expect(Pos('Strofinacci', Category.Between('class="nome">', '<')) >= 0,
    'il primo nome dell''elenco è "' + Category.Between('class="nome">', '<') + '", atteso Strofinacci');
  Self.Check('categoria: un ordinamento inventato non rompe nulla');
  FVisitor.Get('categoria.psp?c=cucina&o=x;drop').ExpectStatus(200);
  Self.Check('categoria inesistente: 404');
  FVisitor.Get('categoria.psp?c=nessuna').ExpectStatus(404);

  FProductPage := FVisitor.GetFollowing('prodotto.psp?id=2');
  Redirect := Self.Stranger().Get('prodotto/2');
  Official := Copy(Redirect.Location(), 1, Length(Redirect.Location()));
  Slash := Pos('/', Official);
  OfficialName := Copy(Official, Slash + 1, Length(Official));
  Self.Check('indirizzo dal nome: /prodotto/2 e prodotto.psp?id=2 rimandano per sempre a categoria/nome ('
    + Official + ')');
  Redirect.ExpectStatus(301);
  Self.Expect(StartsStr('cucina/', Official) and IsSlug(OfficialName),
    'atteso un rimando a /cucina/nome, trovato "' + Redirect.Location() + '"');
  Self.Stranger().Get('prodotto.psp?id=2').ExpectRedirect(301, '/' + Official);
  Self.Check('indirizzo dal nome: anche /prodotto/nome rimanda, e la foto scelta si conserva');
  Self.Stranger().Get('prodotto/' + OfficialName + '?foto=3').ExpectRedirect(301, '/' + Official + '?foto=3');
  Self.Check('indirizzo dal nome: la pagina ufficiale risponde e si dichiara tale');
  FVisitor.Get(Official).ExpectStatus(200).ExpectText('<link rel="canonical" href="/' + Official + '">');
  Self.Check('indirizzo dal nome: categoria sbagliata o nome inventato danno 404');
  FVisitor.Get('giardino/' + OfficialName).ExpectStatus(404);
  FVisitor.Get('cucina/non-esiste').ExpectStatus(404);
  FVisitor.Get('prodotto/non-esiste').ExpectStatus(404);

  Self.Check('prodotto: foto principale e 4 miniature');
  FProductPage.ExpectCount('data-foto=', 4).ExpectText('id="grande"');
  Self.Check('prodotto: 5 caratteristiche');
  Self.ExpectNumber(5, CountIn(FProductPage.Between('class="caratteristiche"', '</table>'), '<tr>'),
    'righe della tabella delle caratteristiche');
  Self.Check('prodotto: pulsanti carrello e desideri');
  FProductPage.ExpectText('Aggiungi al carrello').ExpectText('Aggiungi alla lista dei desideri');
  Self.Check('prodotto inesistente: 404');
  FVisitor.Get('prodotto.psp?id=9999').ExpectStatus(404);
  Self.Check('indirizzi puliti: /categoria/cucina è la stessa pagina');
  FVisitor.Get('categoria/cucina?p=2').ExpectText('Pagina 2 di 2');
  FVisitor.Get('prodotto/9999').ExpectStatus(404);
  FVisitor.Get('categoria/nessuna').ExpectStatus(404);
  Self.Check('indirizzi puliti: i collegamenti li usano');
  CardAddress := Home.Between('class="scheda" href="', '"');
  Slash := Pos('/', CardAddress);
  Self.Expect((Slash > 0) and IsSlug(Copy(CardAddress, Slash + 1, Length(CardAddress))),
    'il collegamento di una scheda è "' + CardAddress + '", atteso categoria/nome');
  Home.ExpectText('href="categoria/cucina"').ExpectText('<base href="/">');
  Self.Check('il codice comune non è una pagina');
  FVisitor.Get('before.psp').ExpectStatus(404);

  NewProduct := Self.InsertProductWithoutAddress();
  Self.Check('un prodotto inserito senza indirizzo resta raggiungibile col numero');
  FVisitor.Get('prodotto/' + IntToStr(NewProduct)).ExpectStatus(200)
    .ExpectText('href="/prodotto/' + IntToStr(NewProduct) + '"');
  Self.DeleteProduct(NewProduct);

  Self.Check('foto: è un SVG');
  Self.Stranger().Get('foto.psp?p=2&n=3').ExpectHeader('Content-Type', 'image/svg+xml').ExpectText('<polygon');
  Self.Check('i file inclusi non sono serviti');
  FVisitor.Get('parti/negozio.inc').ExpectStatus(404);
end;

procedure TEmporioLiveTests.WishesAndCart;
var
  Cart: TTestResponse;
begin
  Self.Check('senza token il modulo è rifiutato');
  FVisitor.Post('carrello.psp', ['azione=aggiungi', 'id=1', 'quanti=1']).ExpectStatus(403);

  { da qui i moduli partono col token letto dalla pagina del prodotto }
  FVisitor.Token := FProductPage.FormToken();

  FVisitor.Post('desideri.psp', ['azione=aggiungi', 'id=5']);
  Self.Check('desideri: il prodotto è in lista e contato nella testata');
  FVisitor.Get('desideri.psp').ExpectText('Mortaio in marmo');
  FVisitor.Get('index.psp').ExpectText('Desideri (1)');
  FVisitor.Post('desideri.psp', ['azione=togli', 'id=5']);
  Self.Check('desideri: tolto');
  FVisitor.Get('desideri.psp').ExpectText('La lista è vuota');

  FVisitor.Post('carrello.psp', ['azione=aggiungi', 'id=1', 'quanti=1']);
  FVisitor.Post('carrello.psp', ['azione=aggiungi', 'id=1', 'quanti=1']);
  FVisitor.Post('carrello.psp', ['azione=aggiungi', 'id=2', 'quanti=3']);
  FVisitor.Post('carrello.psp', ['azione=cambia', 'id=2', 'quanti=1']);
  FVisitor.Post('carrello.psp', ['azione=aggiungi', 'id=9999', 'quanti=1']);
  Cart := FVisitor.Get('carrello.psp');
  Self.Check('carrello: 3 pezzi nella testata');
  Cart.ExpectText('Carrello (3)');
  Self.Check('carrello: totale 146,90 con imponibile 120,41 e IVA 26,49');
  Cart.ExpectText('>146,90 €<').ExpectText('>120,41 €<').ExpectText('>26,49 €<');
  Self.Check('carrello: indicazioni sulla spedizione');
  Cart.ExpectText('4,7 kg').ExpectText('spedizione gratuita');
  FVisitor.Post('carrello.psp', ['azione=aggiungi', 'id=5', 'quanti=50']);
  Self.Check('carrello: mai più della giacenza (6)');
  FVisitor.Get('carrello.psp').ExpectText('ne restano solo 6');
  FVisitor.Post('carrello.psp', ['azione=togli', 'id=5']);
end;

procedure TEmporioLiveTests.Checkout;
var
  Shipping, Payment, Order, Thanks: TTestResponse;
  Letters: TList<string>;
  Letter: string;
  Stop: Int;
begin
  Self.Check('checkout: dati sbagliati rifiutati, con i messaggi');
  FVisitor.Post('checkout.psp', ['nome=', 'cognome=Rossi', 'email=sbagliata', 'indirizzo=Via Roma 1', 'cap=12',
    'citta=Milano', 'provincia=M', 'paese=IT']).ExpectText('4 da correggere').ExpectText('cinque cifre');
  Self.Check('spedizione: senza dati si torna al checkout');
  Self.Stranger().Get('spedizione.psp').ExpectHeader('Location', 'carrello.psp');
  Self.Check('checkout: dati giusti accettati');
  Self.SendAddress('20100', 'Milano', 'MI', 'IT').ExpectStatus(302).ExpectHeader('Location', 'spedizione.psp');
  Shipping := FVisitor.Get('spedizione.psp');
  Self.Check('spedizione Milano: corriere gratis, espresso 15,90, ritiro in negozio');
  Shipping.ExpectText('Corriere</b> — gratis').ExpectText('Corriere espresso</b> — 15,90 €')
    .ExpectText('Ritiro in negozio');
  Self.Check('spedizione: il testo dell''utente è codificato');
  Self.Expect(Shipping.Contains('D&#39;Amico &lt;b&gt;') or Shipping.Contains('D&apos;Amico &lt;b&gt;'),
    'il cognome con apice e segni non è nella pagina codificato');
  Self.SendAddress('90100', 'Palermo', 'PA', 'IT');
  Shipping := FVisitor.Get('spedizione.psp');
  Self.Check('spedizione Palermo: tariffe delle isole');
  Shipping.ExpectText('Italia, isole').ExpectText('Corriere espresso</b> — 21,90 €')
    .ExpectNoText('Ritiro in negozio');
  Self.SendAddress('75001', 'Parigi', '', 'FR');
  Shipping := FVisitor.Get('spedizione.psp');
  Self.Check('spedizione Francia: corriere europeo 22,90');
  Shipping.ExpectText('Unione Europea').ExpectText('Corriere europeo</b> — 22,90 €');
  Self.SendAddress('10001', 'New York', 'NY', 'US');
  Shipping := FVisitor.Get('spedizione.psp');
  Self.Check('spedizione Stati Uniti: internazionale 49,90');
  Shipping.ExpectText('resto del mondo').ExpectText('49,90 €');
  Self.SendAddress('20100', 'Milano', 'MI', 'IT');
  Self.Check('pagamento: senza spedizione scelta si torna indietro');
  FVisitor.Get('pagamento.psp').ExpectHeader('Location', 'spedizione.psp');
  Self.Check('spedizione: un metodo inventato è rifiutato');
  FVisitor.Post('spedizione.psp', ['sped=gratis-per-me']).ExpectStatus(200);
  Self.Check('spedizione: espresso scelto');
  FVisitor.Post('spedizione.psp', ['sped=espresso']).ExpectStatus(302).ExpectHeader('Location', 'pagamento.psp');
  Payment := FVisitor.Get('pagamento.psp');
  Self.Check('pagamento: totale 162,80 e tre modi di pagare');
  Payment.ExpectText('>162,80 €<').ExpectCount('name="modo"', 3);
  Self.Check('pagamento: un modo inventato è rifiutato');
  FVisitor.Post('pagamento.psp', ['modo=gratis']).ExpectStatus(200);
  Order := FVisitor.Post('pagamento.psp', ['modo=contrassegno']);
  Self.Check('pagamento: ordine creato');
  Order.ExpectStatus(302).ExpectHeader('Location', 'grazie.psp?o=EM');
  FOrderCode := Order.Location();
  FOrderCode := Copy(FOrderCode, Pos('?o=', FOrderCode) + 3, Length(FOrderCode));
  Stop := Pos('&', FOrderCode);
  if Stop >= 0 then
    FOrderCode := Copy(FOrderCode, 0, Stop);
  Thanks := FVisitor.Get('grazie.psp?o=' + FOrderCode);
  Self.Check('grazie: ordine ' + FOrderCode + ' con totale 166,70 (merce, espresso, contrassegno)');
  Thanks.ExpectText(FOrderCode).ExpectText('>166,70 €<').ExpectText('2 × Padella in ferro')
    .ExpectText('da pagare alla consegna');
  Self.Check('conferma per posta: un messaggio per ada@example.com con il codice dell''ordine');
  Letters := FilesIn(FDataFolder + '/posta');
  Self.ExpectNumber(1, Letters.Count, 'lettere nella cartella della posta');
  if Letters.Count = 1 then
  begin
    Letter := FileText(FDataFolder + '/posta/' + Letters[0]);
    Self.Expect(StartsStr('To: <ada@example.com>', Letter) or (Pos(#10 + 'To: <ada@example.com>', Letter) >= 0),
      'la lettera non ha la riga «To: <ada@example.com>»');
    Self.Expect(Pos('ordine ' + FOrderCode, LetterText(Letter)) >= 0,
      'nel testo della lettera non c''è «ordine ' + FOrderCode + '»: "' + LetterText(Letter) + '"');
    Self.Expect(Pos('Totale: 166,70', LetterText(Letter)) >= 0, 'nel testo della lettera non c''è «Totale: 166,70»');
  end;
end;

procedure TEmporioLiveTests.AfterTheOrder;
begin
  Self.Check('grazie: un altro visitatore non vede l''ordine');
  Self.Stranger().Get('grazie.psp?o=' + FOrderCode).ExpectStatus(404);
  Self.Check('dopo l''ordine il carrello è vuoto');
  FVisitor.Get('carrello.psp').ExpectText('Il carrello è vuoto');
  Self.Check('la giacenza è scesa: della padella ne restano 12');
  FVisitor.Post('carrello.psp', ['azione=aggiungi', 'id=1', 'quanti=50']);
  FVisitor.Get('carrello.psp').ExpectText('ne restano solo 12');
  Self.Check('la vendita entra in classifica');
  FVisitor.Get('index.psp').ExpectText('Padella in ferro 28 cm<br><small>59,00 € · 10 venduti');
  Self.Check('pagina inesistente: 404 con la testata del sito');
  FVisitor.Get('nessuna.psp').ExpectStatus(404).ExpectText('Pagina non trovata');
end;

{ Per i motori di ricerca: senza indirizzo pubblico niente sitemap; con, indirizzi assoluti. }
procedure TEmporioLiveTests.Sitemap;
var
  Map, Robots: TTestResponse;
begin
  Self.Check('sitemap: senza --public-url non c è');
  Self.Stranger().Get('sitemap.xml').ExpectStatus(404);
  Self.Stranger().Get('robots.txt').ExpectNoText('Sitemap').ExpectText('Disallow: /carrello.psp');

  FSite.Stop();
  FSite := Self.StartServer('--public-url=https://emporio.example');
  Map := Self.Stranger().Get('sitemap.xml');
  Self.Check('sitemap: home, 4 categorie e 43 prodotti, tutti assoluti');
  Map.ExpectCount('<loc>https://emporio.example/', 48)
    .ExpectText('<loc>https://emporio.example/giardino/cesoie-da-potatura</loc>');
  Self.Expect(StartsStr('<?xml', Map.Body), 'la sitemap non comincia con <?xml');
  Self.Check('sitemap: è XML ben formato');
  Self.Expect(WellFormedXml(Map.Body), 'la sitemap non è XML ben formato');
  Map.ExpectHeader('Content-Type', 'application/xml');
  Self.Check('robots: dice dov è la sitemap');
  Robots := Self.Stranger().Get('robots.txt');
  Self.Expect(StartsStr('Sitemap: https://emporio.example/sitemap.xml', Robots.Body)
    or (Pos(#10 + 'Sitemap: https://emporio.example/sitemap.xml', Robots.Body) >= 0),
    'robots.txt non ha la riga della sitemap: "' + Robots.Body + '"');
  Self.Check('indirizzo ufficiale assoluto');
  Self.Stranger().Get('giardino/cesoie-da-potatura')
    .ExpectText('rel="canonical" href="https://emporio.example/giardino/cesoie-da-potatura"');
  Self.Stranger().Get('categoria/cucina')
    .ExpectText('rel="canonical" href="https://emporio.example/categoria/cucina"');
end;

procedure TEmporioLiveTests.APurchaseFromTheCatalogToTheConfirmation;
begin
  FSiteFolder := ExtractFileDir(ExtractFileDir(ProgramFolder())) + '/examples/emporio';
  FDataFolder := Self.NewFolder('emporio');
  ForceDirectories(FDataFolder + '/posta');
  FSite := Self.NewSite(ProgramFolder() + '/pspd');
  FSite.Option('--root=' + FSiteFolder + '/www');
  FSite.Option('--db=emporio=' + FDataFolder + '/base.sqlite');
  FSite.Option('--mail=dir:' + FDataFolder + '/posta');
  FSite.Option('--mail-from=ordini@example.com');
  FSite.Option('--quiet');
  FSite.Option('--dev');
  Self.StartSite(FSite, '/stile.css');
  FVisitor := Self.NewBrowser(FSite);

  Self.Catalog();
  Self.WishesAndCart();
  Self.Checkout();
  Self.AfterTheOrder();
  Self.Sitemap();
  Self.Done();
end;

initialization
  SetWorkRoot(GetEnvironmentVariable('HOME') + '/.cache/psp/livetest');
  RegisterTest(TEmporioLiveTests);

end.
