{ La bottega sui tre server delle basi di dati (PostgreSQL, MariaDB, MySQL): lo stesso giro del sito,
  passo per passo, prima su SQLite e poi sul server, e ogni risposta confrontata con quella di SQLite.
  Non ci sono attese registrate: il riferimento si rifà a ogni lancio, con lo stesso programma, e
  ogni passo dice anche l'esito che si aspetta, così due risposte sbagliate allo stesso modo non
  passano per buone.

  Un server si prova se c'è il suo indirizzo: PSP_TEST_PG, PSP_TEST_MYSQL (MariaDB), PSP_TEST_MYSQL8.
  Di quell'indirizzo si usano macchina, utente e parola, non la base: la prova ne crea una sua,
  bottega_livetest, e la cancella alla fine (e all'inizio, se un giro interrotto l'ha lasciata). Su
  MySQL e MariaDB l'utente deve poter creare le basi bottega_…: se non può, la prova fallisce
  dicendo il comando che dà il permesso. Senza nessun indirizzo la prova non è nel programma. }
unit bottega.servertests;

interface

uses
  blaise.testing, SysUtils, StrUtils, Generics.Collections, DateUtils, basedb.target, basedb.connection, psptotp,
  testclient, testclient.checks, testclient.http, testclient.browser, testclient.site, testclient.text, bottega.livetests;

type
  TBottegaServersLiveTests = class(TLiveTestCase)
  private
    { come si chiama il server nei titoli; '' durante il giro di riferimento, che non fa verifiche }
    FServer: string;
    { l'indirizzo che la variabile dà, e quello della base della prova ('' finché non è creata) }
    FGivenAddress, FDatabaseAddress: string;
    FStep: Int;
    FSiteFolder, FDataFolder: string;
    FSite: TTestSite;
    FVisitor: TTestBrowser;
    FLast: TTestResponse;
    { passi e verifiche }
    procedure Same(const Title, Text: string);
    procedure Fact(const Title, Expected, Actual: string);
    procedure Answer(const Title, Expected: string; Response: TTestResponse);
    procedure Page(const Path: string);
    procedure Ask(const Path, Expected: string);
    procedure Submit(const Title, Expected, Path: string; const Pairs: array of string);
    procedure LocalMoment(const Title, Before, Shown: string);
    { la base }
    function OpenDatabase(const Address: string): TDbConnection;
    procedure Execute(const Address, Sql: string);
    function Value(const Sql: string): string;
    function Contents: string;
    procedure CreateDatabase;
    procedure DropDatabase;
    procedure RefuseWrites(Refusing: Boolean);
    { il sito }
    procedure StartShop;
    function Api(const Method, Path, Token, Json: string): TTestResponse;
    function Letter(const Recipient: string; TimeoutMs: Int): string;
    procedure WaitValue(const Sql, Wanted: string);
    function OrderCode(Number: Int): string;
    { il giro }
    procedure Buying;
    procedure Entering;
    procedure Orders;
    procedure ProductsOfTheArea;
    procedure Categories;
    procedure Users;
    procedure RestApi;
    procedure RefusedHalfway;
    procedure Constraints;
    procedure AfterARestart;
    procedure Tour(const Name, Database: string);
    procedure SameTourOn(const Server, Variable: string);
  protected
    procedure TearDown; override;
  published
    procedure Postgres;
    procedure MariaDb;
    procedure Mysql8;
  end;

implementation

const
  TestDatabase = 'bottega_livetest';
  Administrator = 'prova';
  AdministratorPassword = 'parola-solo-per-la-prova';

var
  { il giro su SQLite: i titoli dei passi e ciò che il sito ha risposto, nell'ordine; il giorno in
    cui è stato fatto (le pagine dipendono dal giorno: offerte, ordine dimostrativo) }
  GReferenceTitles, GReferenceTexts: TList<string>;
  GReferenceDay: string = '';

{ L'ora del posto, «AAAA-MM-GG hh:mm:ss». }
function LocalMomentNow: string;
begin
  Result := Copy(ReplaceAll(LocalNow(SystemOffset()).ToString(), 'T', ' '), 0, 19);
end;

(* Una risposta senza ciò che cambia a ogni giro, qualunque sia la base: la porta, i token dei moduli e
   dell'API, gli identificativi delle richieste, i momenti. Giorni, importi e numeri restano. *)
function Stable(const Text: string; Port: Int): string;
begin
  Result := Replaced(Text, '(name="(token|unavolta|once)" value=")[^"]+', '$1TOKEN');
  Result := Replaced(Result, '[0-9]{4}-[0-9][0-9]-[0-9][0-9] [0-9][0-9]:[0-9][0-9](:[0-9][0-9])?', 'MOMENTO');
  Result := Replaced(Result, 'psp_[0-9a-f]{16}_[0-9a-f]{48}', 'TOKEN-API');
  Result := Replaced(Result, '[0-9a-f]{8}-[0-9a-f]{8}', 'RICHIESTA');
  Result := Replaced(Result, '(token |value="|>)[0-9a-f]{16}', '$1NUMERO-DEL-TOKEN');
  Result := Replaced(Result, 'admin/reimposta/[0-9a-f]+', 'admin/reimposta/TOKEN');
  Result := ReplaceAll(Result, '127.0.0.1:' + IntToStr(Port), '127.0.0.1:PORTA');
end;

function LineAt(Lines: TList<string>; Position: Int): string;
begin
  Result := '(niente)';
  if Position < Lines.Count then
    Result := Lines[Position];
end;

{ Un pezzo di una riga, da poco prima del punto dato: le tabelle del sito sono righe di migliaia di byte. }
function Around(const Line: string; Position: Int): string;
begin
  Result := Line;
  if Position > 60 then
    Result := '…' + Copy(Line, Position - 60, Length(Line));
  Result := ShortText(Result, 300);
end;

{ La prima riga diversa fra due testi; '' se sono uguali. }
function FirstDifference(const Expected, Actual: string): string;
var
  ExpectedLines, ActualLines: TList<string>;
  ExpectedLine, ActualLine: string;
  Index, Position: Int;
begin
  Result := '';
  if Expected = Actual then
    Exit;
  ExpectedLines := LinesOf(Expected);
  ActualLines := LinesOf(Actual);
  Index := 0;
  while (Index < ExpectedLines.Count) and (Index < ActualLines.Count) and (ExpectedLines[Index] = ActualLines[Index]) do
    Index := Index + 1;
  ExpectedLine := LineAt(ExpectedLines, Index);
  ActualLine := LineAt(ActualLines, Index);
  Position := 0;
  while (Position < Length(ExpectedLine)) and (Position < Length(ActualLine)) and (ExpectedLine[Position] = ActualLine[Position]) do
    Position := Position + 1;
  Result := 'riga ' + IntToStr(Index + 1) + ': atteso (SQLite) "' + Around(ExpectedLine, Position) + '", ottenuto "' + Around(ActualLine, Position) + '"';
end;

{ ---- passi e verifiche ---- }

{ Un testo che dev'essere lo stesso su ogni base: nel giro di riferimento si annota, poi si confronta. }
procedure TBottegaServersLiveTests.Same(const Title, Text: string);
var
  Difference: string;
begin
  if FServer = '' then
  begin
    GReferenceTitles.Add(Title);
    GReferenceTexts.Add(Text);
    Exit;
  end;
  Self.Check(FServer + ': ' + Title);
  if (FStep >= GReferenceTitles.Count) or (GReferenceTitles[FStep] <> Title) then
    Self.Expect(False, 'il giro su SQLite non ha questo passo al posto ' + IntToStr(FStep + 1))
  else
  begin
    Difference := FirstDifference(GReferenceTexts[FStep], Text);
    Self.Expect(Difference = '', Difference);
  end;
  FStep := FStep + 1;
end;

{ Un valore che si sa già quale dev'essere, su ogni base. }
procedure TBottegaServersLiveTests.Fact(const Title, Expected, Actual: string);
begin
  Self.Same(Title, Actual);
  if FServer <> '' then
    Self.ExpectEquals(Expected, Actual, Title);
end;

{ Una risposta del sito: l'esito atteso («200», «302 /carrello»), e il testo di SQLite. }
procedure TBottegaServersLiveTests.Answer(const Title, Expected: string; Response: TTestResponse);
var
  Outcome: string;
begin
  FLast := Response;
  Outcome := Trim(IntToStr(Response.Status) + ' ' + Response.Location());
  Self.Same(Title, Outcome + #10 + Stable(Response.Problem + Response.Body, FSite.Port));
  if FServer <> '' then
    Self.ExpectEquals(Expected, Outcome, 'esito');
end;

procedure TBottegaServersLiveTests.Ask(const Path, Expected: string);
begin
  Self.Answer(Path, Expected, FVisitor.Get(Path));
  { il token dei moduli è quello della sessione: lo porta ogni pagina che ne ha uno }
  if FLast.FormToken() <> '' then
    FVisitor.Token := FLast.FormToken();
end;

procedure TBottegaServersLiveTests.Page(const Path: string);
begin
  Self.Ask(Path, '200');
end;

procedure TBottegaServersLiveTests.Submit(const Title, Expected, Path: string; const Pairs: array of string);
begin
  Self.Answer(Title, Expected, FVisitor.Post(Path, Pairs));
end;

{ Un momento scritto adesso e mostrato da una pagina è nell'ora del posto: sta fra Before e ora. I testi
  si confrontano come sono scritti, che per queste date è l'ordine del tempo. }
procedure TBottegaServersLiveTests.LocalMoment(const Title, Before, Shown: string);
var
  After, InOrder: string;
begin
  After := LocalMomentNow();
  Self.Same(Title, '');
  if FServer = '' then
    Exit;
  InOrder := Copy(Before, 0, Length(Shown)) + #10 + Shown + #10 + Copy(After, 0, Length(Shown)) + #10;
  Self.Expect((Length(Shown) >= 16) and (SortedLines(InOrder) = InOrder),
    'atteso un momento fra "' + Before + '" e "' + After + '", ottenuto "' + Shown + '"');
end;

{ ---- la base ---- }

function TBottegaServersLiveTests.OpenDatabase(const Address: string): TDbConnection;
begin
  Result := TDbConnection.Create('prova', DbParseTarget('prova', Address), 20000, 10000);
end;

procedure TBottegaServersLiveTests.Execute(const Address, Sql: string);
var
  Connection: TDbConnection;
begin
  Connection := Self.OpenDatabase(Address);
  try
    Connection.Exec(Sql);
  finally
    Connection.Close();
  end;
end;

{ La prima colonna della prima riga. }
function TBottegaServersLiveTests.Value(const Sql: string): string;
var
  Connection: TDbConnection;
  Statement: TDbStatement;
begin
  Result := '';
  Connection := Self.OpenDatabase(FDatabaseAddress);
  try
    Statement := Connection.Prepare(Sql);
    if Statement.Next() then
      Result := Statement.AsText(0);
    Statement.Close();
  finally
    Connection.Close();
  end;
end;

{ Aspetta, al più cinque secondi, che la base risponda quel valore: le code (lettere, registri)
  scrivono dopo la risposta. Chi chiama controlla poi ciò che gli serve. }
procedure TBottegaServersLiveTests.WaitValue(const Sql, Wanted: string);
var
  Waited: Int;
begin
  Waited := 0;
  while (Waited < 5000) and (Self.Value(Sql) <> Wanted) do
  begin
    PauseMs(100);
    Waited := Waited + 100;
  end;
end;

{ Ciò che una scrittura a metà potrebbe aver lasciato: quante righe nelle tabelle che tocca, e le giacenze. }
function TBottegaServersLiveTests.Contents: string;
const
  Tables: array[0..6] of string = ('prodotti', 'caratteristiche', 'etichette', 'prodotti_etichette', 'ordini', 'ordini_righe', 'psp_jobs');
var
  Index: Int;
begin
  Result := 'giacenze ' + Self.Value('select sum(giacenza) from prodotti');
  for Index := 0 to High(Tables) do
    Result := Result + ', ' + Tables[Index] + ' ' + Self.Value('select count(*) from ' + Tables[Index]);
end;

(* L'indirizzo dato, con la base della prova al posto della sua: «postgres://utente:parola@host:porta/BASE?opzioni». *)
function WithTestDatabase(const Address: string): string;
var
  Plain, Options: string;
  Position: Int;
begin
  Plain := Address;
  Options := '';
  Position := Pos('?', Address);
  if Position >= 0 then
  begin
    Plain := Copy(Address, 0, Position);
    Options := Copy(Address, Position, Length(Address) - Position);
  end;
  Position := Length(Plain) - 1;
  while (Position > 0) and (Plain[Position] <> 47) do
    Position := Position - 1;
  Result := Copy(Plain, 0, Position + 1) + TestDatabase + Options;
end;

procedure TBottegaServersLiveTests.DropDatabase;
begin
  if DbParseTarget('prova', FGivenAddress).Kind = dkPostgres then
    { force: chiude anche le connessioni che un sito interrotto avesse lasciato }
    Self.Execute(FGivenAddress, 'drop database if exists ' + TestDatabase + ' with (force)')
  else
    Self.Execute(FGivenAddress, 'drop database if exists ' + TestDatabase);
end;

{ La base della prova, nuova. Su PostgreSQL i testi si ordinano per byte, come su SQLite, qualunque sia
  la lingua del server: per questo il modello è template0, l'unico che la lasci cambiare. }
procedure TBottegaServersLiveTests.CreateDatabase;
var
  Connection: TDbConnection;
  Statement: TDbStatement;
  User, Permission: string;
  Split: Int;
begin
  Permission := '';
  try
    Self.DropDatabase();
    if DbParseTarget('prova', FGivenAddress).Kind = dkPostgres then
      Self.Execute(FGivenAddress, 'create database ' + TestDatabase + ' template template0 encoding ''UTF8'' locale ''C.UTF-8''')
    else
      Self.Execute(FGivenAddress, 'create database ' + TestDatabase + ' character set utf8mb4');
  except
    on Problem: EDbError do
    begin
      if Problem.SqlState = '42501' then
        Permission := 'alter role ' + DbParseTarget('prova', FGivenAddress).User + ' createdb'
      else if (Problem.NativeCode = 1044) or (Problem.NativeCode = 1227) then
      begin
        Connection := Self.OpenDatabase(FGivenAddress);
        Statement := Connection.Prepare('select current_user()');
        Statement.Next();
        User := Statement.AsText(0);
        Statement.Close();
        Connection.Close();
        Split := Pos('@', User);
        Permission := 'grant all on `bottega\_%`.* to ''' + Copy(User, 0, Split) + '''@'''
          + Copy(User, Split + 1, Length(User) - Split - 1) + '''';
      end
      else
        raise;
      Self.Fail(FServer + ': l''utente della prova non può creare la base ' + TestDatabase + ' (' + Problem.Message
        + '). Da amministratore del server: ' + Permission);
    end;
  end;
  FDatabaseAddress := WithTestDatabase(FGivenAddress);
end;

procedure TBottegaServersLiveTests.TearDown;
begin
  try
    { ferma i siti e toglie le cartelle }
    inherited TearDown();
  finally
    if (FGivenAddress <> '') and (FDatabaseAddress <> '') then
      Self.DropDatabase();
  end;
end;

{ La base rifiuta un'etichetta e la riga di un ordine, per far fallire a metà le scritture che le
  toccano per ultime. Un vincolo, non un trigger: su MySQL col registro binario acceso (è così di suo)
  un trigger lo crea solo un amministratore. SQLite non aggiunge vincoli a una tabella che c'è: lì
  è un trigger. }
procedure TBottegaServersLiveTests.RefuseWrites(Refusing: Boolean);
const
  { la parola «refuse» è anche nel messaggio d'errore di ogni base: il nome del vincolo, o il testo del trigger }
  TagName = '''broken''';
  RowName = '''Tappeto in juta''';
begin
  if DbParseTarget('prova', FDatabaseAddress).Kind = dkSqlite then
  begin
    if Refusing then
    begin
      Self.Execute(FDatabaseAddress, 'create trigger refuse_tag before insert on etichette when new.nome = ' + TagName
        + ' begin select raise(abort, ''refused by the test''); end');
      Self.Execute(FDatabaseAddress, 'create trigger refuse_row before insert on ordini_righe when new.nome = ' + RowName
        + ' begin select raise(abort, ''refused by the test''); end');
    end
    else
    begin
      Self.Execute(FDatabaseAddress, 'drop trigger refuse_tag');
      Self.Execute(FDatabaseAddress, 'drop trigger refuse_row');
    end;
  end
  else if Refusing then
  begin
    Self.Execute(FDatabaseAddress, 'alter table etichette add constraint refuse_tag check (nome <> ' + TagName + ')');
    Self.Execute(FDatabaseAddress, 'alter table ordini_righe add constraint refuse_row check (nome <> ' + RowName + ')');
  end
  else
  begin
    Self.Execute(FDatabaseAddress, 'alter table etichette drop constraint refuse_tag');
    Self.Execute(FDatabaseAddress, 'alter table ordini_righe drop constraint refuse_row');
  end;
end;

{ ---- il sito ---- }

{ Avvia la bottega sulla base di questo giro. Senza --dev: la pagina di un errore non ne porta il testo,
  che è diverso da un server all'altro. }
procedure TBottegaServersLiveTests.StartShop;
begin
  FSite := Self.NewSite(ProgramFolder() + '/bottega');
  FSite.Environment('BOTTEGA_ADMIN', Administrator);
  FSite.Environment('BOTTEGA_ADMIN_PASSWORD', AdministratorPassword);
  FSite.Option('--root=' + FSiteFolder + '/www');
  FSite.Option('--views=' + FSiteFolder + '/views');
  FSite.Option('--context=' + FSiteFolder + '/context.xml');
  FSite.Option('--db=bottega=' + FDatabaseAddress);
  FSite.Option('--mail=dir:' + FDataFolder + '/posta');
  FSite.Option('--mail-from=ordini@example.com');
  FSite.Option('--public-url=https://bottega.example');
  FSite.Option('--uploads=' + FDataFolder + '/caricati');
  FSite.Option('--log-config=' + FDataFolder + '/registri.properties');
  { non StartSite, che aspetta dieci secondi: il primo avvio crea lo schema, e una macchina lenta può metterci di più }
  FSite.Start();
  if not FSite.WaitReady('/stile.css', 60000) then
    Self.Fail('la bottega non risponde: "' + ShortText(FSite.Output(), 600) + '"');
  { nel giro di riferimento nessuna verifica è aperta: un browser senza registro }
  FVisitor := TTestBrowser.Create(FSite.Port, nil);
end;

function TBottegaServersLiveTests.Api(const Method, Path, Token, Json: string): TTestResponse;
var
  Client: TTestBrowser;
begin
  Client := TTestBrowser.Create(FSite.Port, nil);
  if Token <> '' then
    Client.WithHeader('Authorization', 'Bearer ' + Token);
  if Json <> '' then
    Result := Client.Send(Method, Path, 'application/json', Json)
  else
    Result := Client.Send(Method, Path, '', '');
end;

{ La lettera arrivata a quell'indirizzo, aspettata al più TimeoutMs (la spedisce chi fa girare i
  lavori): destinatario, oggetto e testo. }
function TBottegaServersLiveTests.Letter(const Recipient: string; TimeoutMs: Int): string;
var
  Names: TList<string>;
  Content: string;
  Index, Waited: Int;
begin
  Result := 'nessuna lettera per ' + Recipient;
  Waited := 0;
  while Waited <= TimeoutMs do
  begin
    Names := FilesIn(FDataFolder + '/posta');
    for Index := 0 to Names.Count - 1 do
    begin
      Content := ReplaceAll(FileText(FDataFolder + '/posta/' + Names[Index]), #13, '');
      if HasMatch(Content, '^To: <' + Recipient + '>$') then
        Exit('To: ' + Recipient + #10 + FirstMatch(Content, '^Subject: .*$') + #10 + LetterText(Content));
    end;
    PauseMs(100);
    Waited := Waited + 100;
  end;
end;

{ Il codice dell'ordine con quel numero: «BT2027-00002». }
function TBottegaServersLiveTests.OrderCode(Number: Int): string;
begin
  Result := 'BT' + Copy(LocalMomentNow(), 0, 4) + '-' + Format('%.5d', [Number]);
end;

{ ---- il giro ---- }

{ Il negozio da visitatore: elenchi e ordinamenti, carrello, e due ordini (uno con accenti, apici e un
  emoji nei dati; uno dall'estero, pagato con bonifico) con le loro lettere. }
procedure TBottegaServersLiveTests.Buying;
const
  Pages: array[0..18] of string = ('/', '/categoria/cucina', '/categoria/cucina?p=2', '/categoria/casa?o=prezzo',
    '/categoria/giardino?o=nome', '/listino', '/listino?o=categoria', '/listino?o=categoria&d=giu&p=2', '/listino?o=prezzo&d=giu',
    '/listino?o=giacenza&d=giu', '/cucina/tagliere-in-ulivo', '/etichetta/regalo', '/etichetta/fatto%20a%20mano',
    '/foto/2/1', '/sitemap.xml', '/api/prodotti', '/api/prodotti?pagina=3', '/api/prodotti/2', '/carrello');
var
  Index: Int;
  Diary: string;
  First: TTestBrowser;
begin
  for Index := 0 to High(Pages) do
    Self.Page(Pages[Index]);
  { un'etichetta si cerca in minuscolo; negli altri indirizzi maiuscole e minuscole contano, su ogni base }
  Self.Page('/etichetta/Regalo');
  Self.Ask('/categoria/Cucina', '404');
  Self.Ask('/cucina/Tagliere-in-ulivo', '404');
  Self.Ask('/api/prodotti/999', '404');
  { byte che non sono UTF-8: li rifiuta il motore, prima della base (PostgreSQL non li vuole nemmeno cercare) }
  Self.Ask('/cucina/%ff', '400');
  FVisitor.Token := FVisitor.Get('/cucina/tagliere-in-ulivo').FormToken();
  Self.Submit('carrello: due taglieri', '302 /carrello', '/carrello', ['azione=aggiungi', 'id=2', 'quanti=2']);
  Self.Submit('carrello: un altro prodotto, via JSON', '200', '/api/carrello', ['id=5', 'quanti=1']);
  Self.Submit('carrello: più della giacenza', '302 /carrello', '/carrello', ['azione=cambia', 'id=5', 'quanti=999']);
  Self.Page('/carrello');
  Self.Submit('checkout: dati di chi compra', '302 /conferma', '/checkout', ['nome=Anna', 'cognome=D’Àncora "è" \ %s',
    'email=anna@example.com', 'telefono=02 1234567', 'indirizzo=Via dell''Orso 1', 'cap=90100', 'citta=Palermo', 'provincia=pa',
    'paese=IT', 'note=Citofono: 🙂 à' + #10 + 'secondo piano']);
  Self.Page('/conferma');
  Self.Submit('ordine: contrassegno', '302 /grazie/' + Self.OrderCode(2), '/conferma', ['sped=standard', 'modo=contrassegno']);
  Self.Page('/grazie/' + Self.OrderCode(2));
  Self.Same('ordine: la lettera della conferma', Self.Letter('anna@example.com', 10000));
  Self.Page('/cucina/tagliere-in-ulivo');
  First := FVisitor;
  FVisitor := TTestBrowser.Create(FSite.Port, nil);
  FLast := FVisitor.Get('/cancelleria/agenda-settimanale');
  FVisitor.Token := FLast.FormToken();
  Diary := FLast.Between('name="id" value="', '"');
  FVisitor.Post('/carrello', ['azione=aggiungi', 'id=' + Diary, 'quanti=1']);
  Self.Submit('checkout: dall''estero', '302 /conferma', '/checkout', ['nome=Bruno', 'cognome=Verdi', 'email=bruno@example.com',
    'indirizzo=Rue 2', 'cap=75001', 'citta=Paris', 'provincia=', 'paese=FR']);
  Self.Submit('ordine: bonifico, corriere espresso', '302 /grazie/' + Self.OrderCode(3), '/conferma', ['sped=espresso', 'modo=bonifico']);
  Self.Page('/grazie/' + Self.OrderCode(3));
  Self.Same('ordine: la lettera col bonifico', Self.Letter('bruno@example.com', 10000));
  FVisitor := First;
end;

{ L'ingresso dell'amministratore. Il segreto del secondo fattore è nella pagina che lo fa attivare, e il
  codice lo calcola il motore (psptotp) come farebbe il telefono. Un codice vale una volta sola: per
  rientrare subito si usa quello del mezzo minuto dopo, che il sito accetta (un telefono avanti). }
procedure TBottegaServersLiveTests.Entering;
var
  Secret, CodeNow, CodeNext: string;
  Moment: Int64;
begin
  FVisitor.Token := FVisitor.Get('/admin/entra').FormToken();
  Self.Submit('ingresso: nome e parola sbagliati', '401', '/admin/entra', ['nome=Caffè', 'parola=sbagliata']);
  Self.Submit('ingresso: un nome che non è UTF-8', '400', '/admin/entra', ['nome=' + Chr(255), 'parola=sbagliata']);
  Self.Submit('ingresso: nome e parola', '302 /admin/attiva', '/admin/entra', ['nome=' + Administrator, 'parola=' + AdministratorPassword]);
  FLast := FVisitor.Get('/admin/attiva');
  FVisitor.Token := FLast.FormToken();
  Self.Fact('secondo fattore: la pagina dà una chiave di 32 caratteri', '32', IntToStr(Length(FLast.Between('<code id="segreto">', '</code>'))));
  Secret := '';
  PspBase32Decode(FLast.Between('<code id="segreto">', '</code>'), Secret);
  Moment := InstantNow().ToUnixMillis() div 1000;
  CodeNow := PspTotpCode(Secret, Moment);
  CodeNext := PspTotpCode(Secret, Moment + PspTotpStepSeconds);
  Self.Submit('secondo fattore: attivato', '302 /admin/profilo', '/admin/attiva', ['codice=' + CodeNow]);
  FVisitor.Press('/admin/esci');
  FVisitor.Token := FVisitor.Get('/admin/entra').FormToken();
  Self.Submit('ingresso: di nuovo nome e parola', '302 /admin/codice', '/admin/entra', ['nome=' + Administrator, 'parola=' + AdministratorPassword]);
  Self.Submit('secondo fattore: il codice già usato', '401', '/admin/codice', ['codice=' + CodeNow]);
  Self.Submit('secondo fattore: il codice dopo', '302 /admin/ordini', '/admin/codice', ['codice=' + CodeNext]);
end;

{ Ordini, cambio di stato, riepilogo delle vendite. }
procedure TBottegaServersLiveTests.Orders;
var
  Before, Shown: string;
begin
  Self.Page('/admin/ordini');
  Self.Page('/admin/ordini?o=totale');
  Self.Page('/admin/ordini?o=stato&d=giu');
  Self.Page('/admin/ordini?o=creato');
  Self.Page('/admin/ordini/' + Self.OrderCode(2));
  Self.Page('/admin/riepilogo');
  Self.Submit('ordine: spedito', '302 /admin/ordini/' + Self.OrderCode(2), '/admin/ordini/' + Self.OrderCode(2), ['stato=spedito']);
  Self.Page('/admin/ordini/' + Self.OrderCode(2));
  Self.Page('/admin/riepilogo');
  Before := LocalMomentNow();
  FVisitor.Post('/admin/ordini/' + Self.OrderCode(3), ['stato=annullato']);
  Shown := FirstMatch(FVisitor.Get('/admin/registro').Body, '[0-9]{4}-[0-9][0-9]-[0-9][0-9] [0-9][0-9]:[0-9][0-9](:[0-9][0-9])?');
  Self.LocalMoment('registro: il momento di una riga nuova è l''ora del posto', Before, Shown);
  Self.Page('/admin/riepilogo');
end;

{ Un prodotto cambiato con caratteristiche ed etichette, e uno nuovo. }
procedure TBottegaServersLiveTests.ProductsOfTheArea;
begin
  Self.Page('/admin/prodotti');
  Self.Page('/admin/prodotti?o=categoria&d=giu&p=2');
  Self.Page('/admin/prodotti?o=prezzo&d=giu');
  Self.Page('/admin/prodotti?o=giacenza');
  Self.Page('/admin/prodotti/2');
  Self.Submit('prodotto: cambiato, con caratteristiche ed etichette', '302 /admin/prodotti/2', '/admin/prodotti/2', ['nome=Tagliere in ulivo',
    'descrizione=Nuova: à "x" <b> '' 🙂', 'prezzo=35,50', 'giacenza=7', 'peso=900', 'colore=#B08552', 'categoria=2', 'in_vendita=on',
    'con_caratteristiche=1', 'caratteristiche=Materiale: ulivo' + #13#10 + 'Finitura: olio', 'con_etichette=1',
    'etichette=regalo, nuova, caffè, caffe']);
  Self.Page('/admin/prodotti/2');
  Self.Page('/casa/tagliere-in-ulivo');
  { due etichette che si distinguono solo per un accento sono due }
  Self.Page('/etichetta/caff%C3%A8');
  Self.Page('/etichetta/caffe');
  Self.Page('/etichetta/fatto%20a%20mano');
  Self.Submit('prodotto: nuovo, con un nome lungo e accentato', '302 /admin/prodotti/44', '/admin/prodotti/nuovo', ['nome=Vaso è ' + DupeString('à', 56),
    'descrizione=d', 'prezzo=12,50', 'giacenza=3', 'peso=100', 'colore=#112233', 'categoria=3', 'con_caratteristiche=1',
    'caratteristiche=Uno: due', 'con_etichette=1', 'etichette=regalo']);
  Self.Page('/admin/prodotti/44');
  Self.Submit('prodotto: rinominato e messo in vendita', '302 /admin/prodotti/44', '/admin/prodotti/44', ['nome=Élite e zucchero',
    'descrizione=d', 'prezzo=12,50', 'giacenza=3', 'peso=100', 'colore=#112233', 'categoria=3', 'in_vendita=on']);
  Self.Submit('prodotto: un altro con un nome già usato', '302 /admin/prodotti/45', '/admin/prodotti/nuovo', ['nome=Tagliere in ulivo',
    'descrizione=d', 'prezzo=12,50', 'giacenza=3', 'peso=100', 'colore=#112233', 'categoria=2']);
  Self.Page('/admin/prodotti/45');
  Self.Page('/');
  Self.Page('/etichetta/regalo');
  { l'iniziale accentata e le maiuscole nell'ordine per nome }
  Self.Page('/admin/prodotti?o=nome&d=giu');
  Self.Page('/listino?o=nome&d=giu');
end;

{ Categorie: nuova, scambiata di posto, cambiata con la versione, tolta; l'indirizzo che cambia cambia
  quello dei suoi prodotti. }
procedure TBottegaServersLiveTests.Categories;
var
  Version: string;
begin
  Self.Submit('categoria: nuova', '302 /admin/categorie', '/admin/categorie', ['azione=crea', 'nome=Vuota <b>', 'slug=vuota']);
  Self.Submit('categoria: indirizzo già usato', '200', '/admin/categorie', ['azione=crea', 'nome=Altra', 'slug=vuota']);
  Self.Submit('categoria: scambiata con quella prima', '302 /admin/categorie', '/admin/categorie', ['azione=su', 'id=5']);
  Self.Page('/admin/categorie');
  Self.Page('/admin/categorie/5');
  Version := FLast.Between('name="versione" value="', '"');
  Self.Submit('categoria: cambiata', '302 /admin/categorie/5', '/admin/categorie/5', ['nome=Vuota due', 'slug=vuota-due', 'descrizione=x',
    'versione=' + Version, 'azione=salva']);
  Self.Submit('categoria: cambiata da una scheda vecchia', '200', '/admin/categorie/5', ['nome=Vuota tre', 'slug=vuota-tre', 'descrizione=x',
    'versione=' + Version, 'azione=salva']);
  Version := FVisitor.Get('/admin/categorie/2').Between('name="versione" value="', '"');
  Self.Submit('categoria: indirizzo cambiato', '302 /admin/categorie/2', '/admin/categorie/2', ['nome=Casa', 'slug=in-casa', 'descrizione=y',
    'versione=' + Version, 'azione=salva']);
  Self.Page('/in-casa/tagliere-in-ulivo');
  Self.Page('/categoria/in-casa');
  Self.Submit('categoria: tolta', '302 /admin/categorie', '/admin/categorie/5', ['azione=togli']);
  Self.Submit('categoria: una piena non si toglie', '302 /admin/categorie/2', '/admin/categorie/2', ['azione=togli']);
  Self.Page('/admin/categorie/2');
  Self.Page('/admin/categorie');
end;

{ Utenti, ruoli, e la parola dimenticata (un token con la scadenza). }
procedure TBottegaServersLiveTests.Users;
var
  Ticket: string;
  Chief: TTestBrowser;
begin
  Self.Submit('utente: nuovo', '302 /admin/utenti', '/admin/utenti/nuovo', ['nome=Magazzino', 'ruolo=ordini', 'parola=parola-del-magazzino']);
  Self.Submit('utente: nome già usato', '200', '/admin/utenti/nuovo', ['nome=magazzino', 'ruolo=ordini', 'parola=parola-del-magazzino']);
  Self.Submit('utente: cambiato', '302 /admin/utenti', '/admin/utenti/2', ['ruolo=catalogo', 'attivo=1', 'email=magazzino@example.com']);
  Self.Page('/admin/utenti');
  Self.Page('/admin/utenti/2');
  Chief := FVisitor;
  FVisitor := TTestBrowser.Create(FSite.Port, nil);
  FVisitor.Token := FVisitor.Get('/admin/recupera').FormToken();
  Self.Submit('recupero: chiesto', '302 /admin/entra', '/admin/recupera', ['chi=magazzino@example.com']);
  Ticket := FirstMatch(Self.Letter('magazzino@example.com', 10000), '/admin/reimposta/[0-9a-f]+');
  FVisitor.Token := FVisitor.Get(Ticket).FormToken();
  Self.Submit('recupero: parola nuova', '302 /admin/entra', Ticket, ['nuova=parola-recuperata-1', 'ripeti=parola-recuperata-1']);
  Self.Answer('recupero: il collegamento vale una volta', '404', FVisitor.Get(Ticket));
  FVisitor.Token := FVisitor.Get('/admin/entra').FormToken();
  Self.Submit('utente: entra con la parola nuova', '302 /admin/prodotti', '/admin/entra', ['nome=magazzino', 'parola=parola-recuperata-1']);
  Self.Ask('/admin/riepilogo', '403');
  FVisitor := Chief;
end;

{ L'API: un token dal profilo, un prodotto creato, cambiato, tolto. }
procedure TBottegaServersLiveTests.RestApi;
const
  Accents = '"Nome":"Dall’API è","Descrizione":"ü 🙂","CategoriaId":3,"Giacenza":2,"PesoG":10,"InVendita":true';
var
  Token: string;
begin
  FVisitor.Token := FVisitor.Get('/admin/profilo').FormToken();
  Self.Submit('token: creato', '302 /admin/profilo', '/admin/profilo/token', ['nome=Gestionale', 'ambito=scrittura', 'giorni=30']);
  Token := FVisitor.Get('/admin/profilo').Between('<code id="token-nuovo">', '</code>');
  Self.Answer('api: creare senza token', '401', Self.Api('POST', '/api/prodotti', '', '{"Prezzo":1234,' + Accents + '}'));
  Self.Answer('api: creato', '201 /api/prodotti/46', Self.Api('POST', '/api/prodotti', Token, '{"Prezzo":1234,' + Accents + '}'));
  Self.Answer('api: cambiato', '200', Self.Api('PUT', '/api/prodotti/46', Token, '{"Prezzo":999,' + Accents + '}'));
  Self.Answer('api: un prezzo che non va', '422', Self.Api('PUT', '/api/prodotti/46', Token, '{"Prezzo":0,' + Accents + '}'));
  Self.Answer('api: un nome col carattere zero', '400', Self.Api('POST', '/api/prodotti', Token, '{"Prezzo":1234,"Nome":"a\u0000b","CategoriaId":3}'));
  Self.Answer('api: tolto dalla vendita', '204', Self.Api('DELETE', '/api/prodotti/46', Token, ''));
  Self.Answer('api: l''elenco con chi può scrivere', '200', Self.Api('GET', '/api/prodotti?pagina=3', Token, ''));
  Self.Page('/admin/profilo');
  Self.Page('/admin/registro');
  Self.Page('/admin/registro?p=2');
  Self.Page('/admin/registro?gruppo=prodotto');
  Self.Page('/admin/registro?utente=' + Administrator);
end;

{ Tre scritture che la base rifiuta a metà (503, la risposta a un errore della base): un prodotto
  salvato, uno nuovo, un ordine. Nulla deve restare. Per ultime: un inserimento annullato consuma un numero sui server e non su SQLite, e da
  lì i numeri non sarebbero più gli stessi. }
procedure TBottegaServersLiveTests.RefusedHalfway;
const
  RefusedRows = 'select count(*) from app_logs where level = ''ERROR'' and message like ''%refuse%''';
var
  Before, ProductBefore, Rug, Moment, Shown: string;
begin
  Rug := Self.Value('select id from prodotti where nome = ''Tappeto in juta''');
  { dal titolo in giù: in testata c'è quanti pezzi ha il carrello }
  ProductBefore := TextFrom(FVisitor.Get('/admin/prodotti/2').Body, '<h1>');
  Self.WaitValue('select count(*) from psp_jobs', '0');
  Before := Self.Contents();
  Self.Same('il contenuto della base prima dei rifiuti', Before);
  Moment := LocalMomentNow();
  Self.RefuseWrites(True);
  Self.Submit('rifiuto: il prodotto salvato', '503', '/admin/prodotti/2', ['nome=Cambiato', 'descrizione=x', 'prezzo=1,00', 'giacenza=99', 'peso=900',
    'colore=#B08552', 'categoria=2', 'in_vendita=on', 'con_caratteristiche=1', 'caratteristiche=A: b', 'con_etichette=1', 'etichette=broken']);
  Self.Submit('rifiuto: il prodotto nuovo', '503', '/admin/prodotti/nuovo', ['nome=Fantasma', 'descrizione=x', 'prezzo=1,00', 'giacenza=99', 'peso=900',
    'colore=#B08552', 'categoria=2', 'con_caratteristiche=1', 'caratteristiche=A: b', 'con_etichette=1', 'etichette=broken']);
  FVisitor.Post('/carrello', ['azione=aggiungi', 'id=' + Rug, 'quanti=1']);
  FVisitor.Post('/checkout', ['nome=Anna', 'cognome=Rossi', 'email=carla@example.com', 'indirizzo=Via Roma 1', 'cap=20100', 'citta=Milano',
    'provincia=mi', 'paese=IT']);
  Self.Submit('rifiuto: l''ordine', '503', '/conferma', ['sped=standard', 'modo=contrassegno']);
  Self.RefuseWrites(False);
  Self.Fact('dopo i rifiuti nella base non è rimasto nulla', Before, Self.Contents());
  Self.Fact('dopo i rifiuti il prodotto è quello di prima', '', FirstDifference(Stable(ProductBefore, FSite.Port),
    Stable(TextFrom(FVisitor.Get('/admin/prodotti/2').Body, '<h1>'), FSite.Port)));
  Self.Fact('dopo i rifiuti nessuna lettera per l''ordine', 'nessuna lettera per carla@example.com', Self.Letter('carla@example.com', 500));
  { gli errori sono finiti nella tabella dei registri, che tiene l'ora universale: la pagina mostra quella
    del posto }
  Self.WaitValue(RefusedRows, '3');
  Self.Fact('errori: i tre rifiuti sono quelli voluti dalla prova', '3', Self.Value(RefusedRows));
  { nemmeno le richieste rifiutate con 400 hanno lasciato una riga d'errore }
  Self.Fact('errori: nessun altro in tutto il giro', '3', Self.Value('select count(*) from app_logs where level = ''ERROR'''));
  Shown := FirstMatch(FVisitor.Get('/admin/errori?livello=error').Body, '[0-9]{4}-[0-9][0-9]-[0-9][0-9] [0-9][0-9]:[0-9][0-9](:[0-9][0-9])?');
  Self.LocalMoment('errori: il momento del rifiuto è l''ora del posto', Moment, Shown);
  { le connessioni dopo una transazione annullata lavorano come prima: lo stesso ordine ora passa }
  FLast := FVisitor.Post('/conferma', ['sped=standard', 'modo=contrassegno']);
  Self.Fact('dopo i rifiuti lo stesso ordine passa', '302', IntToStr(FLast.Status));
  Self.Same('dopo i rifiuti: il contenuto della base con l''ordine', Replaced(Self.Contents(), ', psp_jobs [0-9]+', ''));
end;

{ I vincoli della migrazione 019, che ogni server ha scritti a suo modo: le stesse scritture rifiutate
  per la stessa ragione, e le stesse che passano. Dopo i rifiuti del sito, perché un inserimento
  annullato consuma un numero sui server e non su SQLite. }
procedure TBottegaServersLiveTests.Constraints;
var
  Connection: TDbConnection;
  Answers: string;
begin
  Connection := Self.OpenDatabase(FDatabaseAddress);
  try
    Answers := ConstraintAnswers(Connection);
  finally
    Connection.Close();
  end;
  Self.Fact('i vincoli: che cosa la base rifiuta, e perché', ExpectedConstraintAnswers(), Answers);
end;

{ Un secondo avvio sulla stessa base: le migrazioni già applicate restano com'erano. }
procedure TBottegaServersLiveTests.AfterARestart;
begin
  Self.Fact('l''arresto del sito è pulito', '0', IntToStr(FSite.Stop()));
  Self.StartShop();
  Self.Page('/');
  Self.Page('/listino?p=3');
end;

procedure TBottegaServersLiveTests.Tour(const Name, Database: string);
begin
  FStep := 0;
  FDataFolder := Self.NewFolder('bottega-' + Name);
  ForceDirectories(FDataFolder + '/posta');
  ForceDirectories(FDataFolder + '/caricati');
  PutFile(FDataFolder + '/registri.properties', LogSettings(FDataFolder));
  FDatabaseAddress := Database;
  if Database = '' then
    FDatabaseAddress := FDataFolder + '/base.sqlite';
  Self.StartShop();
  Self.Buying();
  Self.Entering();
  Self.Orders();
  Self.ProductsOfTheArea();
  Self.Categories();
  Self.Users();
  Self.RestApi();
  Self.RefusedHalfway();
  Self.Constraints();
  Self.AfterARestart();
  FSite.Stop();
end;

procedure TBottegaServersLiveTests.SameTourOn(const Server, Variable: string);
var
  Address, Today: string;
begin
  Address := GetEnvironmentVariable(Variable);
  if Address = '' then
  begin
    WriteLn('---- bottega su ' + Server + ': saltata (' + Variable + ' non impostata)');
    Exit;
  end;
  FSiteFolder := ExtractFileDir(ProgramFolder());
  Today := Copy(LocalMomentNow(), 0, 10);
  if GReferenceDay <> Today then
  begin
    GReferenceTitles := TList<string>.Create();
    GReferenceTexts := TList<string>.Create();
    FServer := '';
    Self.Tour('sqlite', '');
    FDatabaseAddress := '';
    GReferenceDay := Today;
  end;
  FServer := Server;
  FGivenAddress := Address;
  Self.CreateDatabase();
  Self.Tour(LowerAscii(Server), FDatabaseAddress);
  Self.Done();
end;

procedure TBottegaServersLiveTests.Postgres;
begin
  Self.SameTourOn('PostgreSQL', 'PSP_TEST_PG');
end;

procedure TBottegaServersLiveTests.MariaDb;
begin
  Self.SameTourOn('MariaDB', 'PSP_TEST_MYSQL');
end;

procedure TBottegaServersLiveTests.Mysql8;
begin
  Self.SameTourOn('MySQL', 'PSP_TEST_MYSQL8');
end;

initialization
  if (GetEnvironmentVariable('PSP_TEST_PG') <> '') or (GetEnvironmentVariable('PSP_TEST_MYSQL') <> '')
    or (GetEnvironmentVariable('PSP_TEST_MYSQL8') <> '') then
    RegisterTest(TBottegaServersLiveTests);

end.
