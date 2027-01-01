{ Il server dal vivo (era prova.sh della radice): il sito d'esempio (www/) con file, divieti, pagine,
  errori, limiti, moduli, sessioni, file caricati e dati; il protocollo HTTP a mano (tools/protocollo.py);
  registri, segnali e arresto ordinato; tempi massimi; immagini; classi nelle pagine; migrazioni; e i
  siti compilati (negozio, scheletro, bottega) sotto carico, con la memoria che non deve crescere.
  Il server è quello appena compilato (target/pspd, accanto a questo programma); i siti compilati
  sono quelli di examples/*/target. }
unit server.livetests;

interface

uses
  blaise.testing, SysUtils, StrUtils, Generics.Collections, IO.Files, pspdb,
  testclient, testclient.checks, testclient.http, testclient.browser, testclient.site, testclient.text, testclient.load;

type
  { Molti visitatori insieme: ognuno lascia in Seen, al suo posto, ciò che ha visto. }
  TVisitors = class(TLoadTask)
  public
    Port, First: Int;
    { se c'è, ogni visitatore ha i suoi cookie e il suo token: è lo stesso visitatore da più thread }
    Model: TTestBrowser;
    Seen: TList<string>;
    constructor Create(OnPort, HowMany: Int; Like: TTestBrowser);
    function Visitor: TTestBrowser;
    function SeenTimes(const Value: string): Int;
    function SeenStarting(const Start: string): Int;
    function Different: Int;
  end;

  (* Giri di richieste: ogni visitatore chiede gli indirizzi dell'elenco, uno dopo l'altro. «{}» in un
    indirizzo è il numero del visitatore; «POST indirizzo corpo» invia un modulo già codificato, «ANON indirizzo» chiede senza i cookie del modello. In
    Seen lo stato dell'ultima risposta. *)
  TRounds = class(TVisitors)
  public
    Paths: TList<string>;
    procedure Run(Index: Int); override;
  end;

  { Il modulo di www/carica.psp con due file: uno grande e una foto. }
  TUploads = class(TVisitors)
  public
    Big, Photo: string;
    procedure Run(Index: Int); override;
  end;

  { tests/pagine/immagini.psp: ogni richiesta riduce la foto sei volte. }
  TReductions = class(TVisitors)
  public
    Photo: string;
    procedure Run(Index: Int); override;
  end;

  { Il negozio: ognuno aggiunge due volte al suo carrello. }
  TShoppers = class(TVisitors)
  public
    procedure Run(Index: Int); override;
  end;

  { Lo scheletro: ognuno scrive un appunto e, seguendo il rimando, vede il suo avviso e il suo titolo. }
  TWriters = class(TVisitors)
  public
    procedure Run(Index: Int); override;
  end;

  { La bottega: ognuno compra un prodotto diverso, fino alla pagina di ringraziamento. }
  TBuyers = class(TVisitors)
  public
    procedure Run(Index: Int); override;
  end;

  { La bottega: una foto su ogni prodotto, dallo stesso amministratore. }
  TPhotoUploads = class(TVisitors)
  public
    Images: string;
    procedure Run(Index: Int); override;
  end;

  { Una richiesta sola, lenta: in Seen[0] il corpo della risposta. }
  TSlowRequest = class(TVisitors)
  public
    Path: string;
    procedure Run(Index: Int); override;
  end;

  TServerLiveTests = class(TLiveTestCase)
  private
    FRepository, FProgram, FTools, FData, FWritten: string;
    function MeasuredSite(const Executable: string): TTestSite;
    function Server(const Root: string; const Options: array of string): TTestSite;
    function Refused(const Options: array of string): Int;
    function Python(const Arguments: array of string): TTestSite;
    function Status(Browser: TTestBrowser; const Path: string): Int;
    function Rounds(Site: TTestSite; Like: TTestBrowser; const Paths: array of string;
      HowMany, Parallel: Int): TRounds;
    function WaitFile(const FileName, Pattern: string; Tries, Pause: Int): Boolean;
    function WaitWritten(Site: TTestSite; const Part: string; Tries, Pause: Int): Boolean;
    procedure Reported(const Written: string; ExitCode: Int);
    procedure Many(Browser: TTestBrowser; const Path: string; Times: Int);
    function Found(const Database, FileName, Sql, First, Second: string): Int;
    function LibraryFolder(const Variable, Name: string): string;
    procedure SiteFile;
    procedure SessionsAndForms(Site: TTestSite);
    procedure UploadedFiles(Site: TTestSite);
    procedure RequestsAndBodies(Site: TTestSite);
    procedure GuestBook(Site: TTestSite);
    procedure LogConfiguration(const Pages: string);
    procedure LogStartRefusals(const Pages: string);
    procedure DatabaseAppender(const Pages: string);
    procedure SlowAndFullDisks(const Pages: string);
    procedure NetworkAppenders(const Pages: string);
    procedure TlsAppender(const Pages: string);
    procedure HttpAppender(const Pages: string);
    function SlowSite: string;
    procedure Places;
  published
    procedure TheExampleSite;
    procedure RequestLogAndOrderlyStop;
    procedure LogFiles;
    procedure ReadTimeout;
    procedure HealthAndStatus;
    procedure ResizedImages;
    procedure ClassesInPages;
    procedure Migrations;
    procedure SiteObjectsUnderLoad;
    procedure ControllersAndViewsUnderLoad;
    procedure TheShopUnderLoad;
  end;

implementation

const
  FormType = 'application/x-www-form-urlencoded';
  Line = #13#10;

function Repeated(const Text: string; Times: Int): string;
var
  Builder: TStringBuilder;
  Index: Int;
begin
  Builder := TStringBuilder.Create();
  for Index := 1 to Times do
    Builder.Append(Text);
  Result := Builder.ToString();
end;

{ Il testo ha una riga uguale a questa (la fine riga può essere anche quella di Windows). }
function HasLine(const Text, Wanted: string): Boolean;
var
  Start, Stop: Int;
  Current: string;
begin
  Result := False;
  Start := 0;
  while Start <= Length(Text) do
  begin
    Stop := FindFrom(Text, #10, Start);
    if Stop < 0 then
      Stop := Length(Text);
    Current := Copy(Text, Start, Stop - Start);
    if (Length(Current) > 0) and (Current[Length(Current) - 1] = 13) then
      Current := Copy(Current, 0, Length(Current) - 1);
    if Current = Wanted then
      Exit(True);
    Start := Stop + 1;
  end;
end;

function LineCount(const Text: string): Int;
begin
  Result := CountIn(Text, #10);
end;

{ Quante volte il modello si trova nel testo: con «^» e «$» quante righe gli somigliano. }
function MatchCount(const Text, Pattern: string): Int;
begin
  Result := AllMatches(Text, Pattern).Count;
end;

{ Quanti file della cartella hanno un nome che somiglia al modello. }
function NameCount(const Folder, Pattern: string): Int;
var
  Names: TList<string>;
  Index: Int;
begin
  Result := 0;
  Names := FilesIn(Folder);
  for Index := 0 to Names.Count - 1 do
    if HasMatch(Names[Index], Pattern) then
      Result := Result + 1;
end;

{ Il testo di tutti i file della cartella il cui nome finisce così, uno dopo l'altro. }
function AllFiles(const Folder, Ending: string): string;
var
  Names: TList<string>;
  Index: Int;
  Name: string;
begin
  Result := '';
  Names := FilesIn(Folder);
  for Index := 0 to Names.Count - 1 do
  begin
    Name := Names[Index];
    if (Length(Name) >= Length(Ending)) and (Copy(Name, Length(Name) - Length(Ending), Length(Ending)) = Ending) then
      Result := Result + FileText(Folder + '/' + Name);
  end;
end;

function Permissions(const FileName: string): string;
var
  ExitCode: Int;
begin
  Result := Trim(CommandOutput(['stat', '-c', '%a', FileName], ExitCode));
end;

{ Larghezza per altezza di un JPEG, dal suo primo blocco SOF; '' se non lo è. }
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

{ Una parte di un modulo multipart: un campo, o un file se FileName non è vuoto. }
function FormPart(const Boundary, Name, FileName, FileType, Content: string): string;
begin
  Result := '--' + Boundary + Line + 'Content-Disposition: form-data; name="' + Name + '"';
  if FileName <> '' then
    Result := Result + '; filename="' + FileName + '"' + Line + 'Content-Type: ' + FileType;
  Result := Result + Line + Line + Content + Line;
end;

{ La foto che tocca a un prodotto della bottega, a rotazione: nome del file, tipo, misure da grande. }
function PhotoOf(Product, Piece: Int): string;
begin
  if Product mod 3 = 0 then
    Result := 'dritta.jpg image/jpeg 480x320'
  else if Product mod 3 = 1 then
    Result := 'trasparente.png image/png 400x300'
  else
    Result := 'girata.jpg image/jpeg 320x480';
  while Piece > 0 do
  begin
    Result := Copy(Result, Pos(' ', Result) + 1, Length(Result));
    Piece := Piece - 1;
  end;
  if Pos(' ', Result) >= 0 then
    Result := Copy(Result, 0, Pos(' ', Result));
end;

constructor TVisitors.Create(OnPort, HowMany: Int; Like: TTestBrowser);
var
  Index: Int;
begin
  inherited Create();
  Port := OnPort;
  First := 1;
  Model := Like;
  Seen := TList<string>.Create();
  for Index := 1 to HowMany do
    Seen.Add('');
end;

function TVisitors.Visitor: TTestBrowser;
begin
  if Model <> nil then
    Result := Model.Twin()
  else
    Result := TTestBrowser.Create(Port, nil);
end;

function TVisitors.SeenTimes(const Value: string): Int;
var
  Index: Int;
begin
  Result := 0;
  for Index := 0 to Seen.Count - 1 do
    if Seen[Index] = Value then
      Result := Result + 1;
end;

function TVisitors.SeenStarting(const Start: string): Int;
var
  Index: Int;
begin
  Result := 0;
  for Index := 0 to Seen.Count - 1 do
    if StartsStr(Start, Seen[Index]) then
      Result := Result + 1;
end;

function TVisitors.Different: Int;
var
  Index, Earlier: Int;
  SeenBefore: Boolean;
begin
  Result := 0;
  for Index := 0 to Seen.Count - 1 do
  begin
    SeenBefore := False;
    for Earlier := 0 to Index - 1 do
      if Seen[Earlier] = Seen[Index] then
        SeenBefore := True;
    if not SeenBefore then
      Result := Result + 1;
  end;
end;

procedure TRounds.Run(Index: Int);
var
  Browser: TTestBrowser;
  Position, Space: Int;
  Asked, Rest: string;
  Answer: TTestResponse;
begin
  Browser := Self.Visitor();
  Answer := nil;
  for Position := 0 to Paths.Count - 1 do
  begin
    Asked := ReplaceAll(Paths[Position], '{}', IntToStr(Index + First));
    if StartsStr('POST ', Asked) then
    begin
      Rest := Copy(Asked, 5, Length(Asked));
      Space := Pos(' ', Rest);
      Answer := Browser.Send('POST', Copy(Rest, 0, Space), FormType, Copy(Rest, Space + 1, Length(Rest)));
    end
    else if StartsStr('ANON ', Asked) then
      Answer := TTestBrowser.Create(Port, nil).Get(Copy(Asked, 5, Length(Asked)))
    else
      Answer := Browser.Get(Asked);
  end;
  if Answer <> nil then
    Seen[Index] := IntToStr(Answer.Status);
end;

procedure TUploads.Run(Index: Int);
var
  Browser: TTestBrowser;
  Boundary: string;
begin
  Browser := Self.Visitor();
  Boundary := '----prova' + IntToStr(Index);
  Seen[Index] := IntToStr(Browser.Send('POST', 'carica.psp', 'multipart/form-data; boundary=' + Boundary,
    FormPart(Boundary, 'token', '', '', Browser.Token)
    + FormPart(Boundary, 'allegato', 'grande.bin', 'application/octet-stream', Big)
    + FormPart(Boundary, 'foto', 'girata.jpg', 'image/jpeg', Photo)
    + '--' + Boundary + '--' + Line).Status);
end;

procedure TReductions.Run(Index: Int);
var
  Browser: TTestBrowser;
  Answer: TTestResponse;
begin
  Browser := Self.Visitor();
  Answer := Browser.UploadFile('immagini.psp?base=giro' + IntToStr(Index + First) + '&larga=150&alta=100', 'foto', 'girata.jpg', 'image/jpeg', Photo);
  Seen[Index] := IntToStr(Answer.Status);
end;

procedure TShoppers.Run(Index: Int);
var
  Browser: TTestBrowser;
  Number: Int;
begin
  Number := Index + First;
  Browser := Self.Visitor();
  Browser.Get('oggetti.psp?azione=aggiungi&articolo=pane&quanti=' + IntToStr(Number));
  if HasLine(Browser.Get('oggetti.psp?azione=aggiungi&articolo=latte').Body, 'pezzi ' + IntToStr(Number + 1) + ' righe 2') then
    Seen[Index] := 'suo'
  else
    Seen[Index] := 'di un altro';
end;

procedure TWriters.Run(Index: Int);
var
  Browser: TTestBrowser;
  Sent, Page: TTestResponse;
  Number: string;
begin
  Number := IntToStr(Index + First);
  Browser := Self.Visitor();
  Browser.Token := Browser.Get('/').FormToken();
  Sent := Browser.Post('/', ['titolo=visitatore ' + Number]);
  Page := Browser.GetFollowing(Sent.Location());
  if Page.Contains('Appunto salvato') and Page.Contains('<h1>visitatore ' + Number + '</h1>') then
    Seen[Index] := 'suo'
  else
    Seen[Index] := 'mancato: ' + IntToStr(Sent.Status) + ' ' + Sent.Location();
end;

procedure TBuyers.Run(Index: Int);
var
  Browser: TTestBrowser;
  Sent, Page: TTestResponse;
  Number, Address: string;
begin
  Number := IntToStr(Index + First);
  Browser := Self.Visitor();
  Browser.Token := Browser.GetFollowing('prodotto/' + Number).FormToken();
  Browser.Post('carrello', ['azione=aggiungi', 'id=' + Number, 'quanti=1']);
  Browser.Post('checkout', ['nome=Cliente', 'cognome=Numero' + Number, 'email=cliente' + Number + '@example.com',
    'indirizzo=Via Roma 1', 'citta=Torino', 'paese=IT', 'cap=10121', 'provincia=TO']);
  Sent := Browser.Post('conferma', ['sped=standard', 'modo=carta']);
  Address := Sent.Location();
  Page := Browser.GetFollowing(Address);
  if Page.Contains('Cliente Numero' + Number + '<br>') and Page.Contains('cliente' + Number + '@example.com')
    and (Page.Count('<th>1 × ') = 1) and (Pos('/grazie/', Address) >= 0) then
    Seen[Index] := 'ordine ' + Copy(Address, Pos('/grazie/', Address) + 8, Length(Address))
  else
    Seen[Index] := 'mancato ' + Number;
end;

procedure TPhotoUploads.Run(Index: Int);
var
  Browser: TTestBrowser;
  Product: Int;
begin
  Product := Index + First;
  Browser := Self.Visitor();
  Seen[Index] := IntToStr(Browser.Upload('admin/prodotti/' + IntToStr(Product), ['azione=foto'], 'foto',
    PhotoOf(Product, 0), PhotoOf(Product, 1), FileText(Images + '/' + PhotoOf(Product, 0))).Status);
end;

procedure TSlowRequest.Run(Index: Int);
var
  Browser: TTestBrowser;
begin
  Browser := Self.Visitor();
  Browser.TimeoutMs := 20000;
  Seen[Index] := Browser.Get(Path).Body;
end;

{ Il server sulle pagine di una cartella, con quelle opzioni: da avviare. }
{ Un programma di cui si misura la memoria: con un'arena sola di malloc. Con un'arena per thread la
  memoria che malloc trattiene sale a gradini per milioni di richieste (misurato il 2026-12-28, anche
  col programma di prima e una base in rete), e un gradino dentro la finestra di una verifica la fa
  fallire senza che ci sia una perdita; con un'arena sola il livello è fermo e una perdita si vede. }
function TServerLiveTests.MeasuredSite(const Executable: string): TTestSite;
begin
  Result := Self.NewSite(Executable);
  Result.Environment('MALLOC_ARENA_MAX', '1');
end;

function TServerLiveTests.Server(const Root: string; const Options: array of string): TTestSite;
var
  Index: Int;
begin
  Result := Self.MeasuredSite(FProgram);
  Result.Option('--root=' + Root);
  for Index := 0 to High(Options) do
    Result.Option(Options[Index]);
end;

{ Un avvio che il server deve rifiutare (o un comando che finisce da sé): l'esito, e in FWritten ciò
  che ha scritto. }
function TServerLiveTests.Refused(const Options: array of string): Int;
var
  Site: TTestSite;
  Index: Int;
begin
  Site := Self.NewSite(FProgram);
  for Index := 0 to High(Options) do
    Site.Option(Options[Index]);
  Site.Start();
  Result := Site.WaitExit(20000);
  FWritten := Site.Output();
  Site.Stop();
end;

{ Uno strumento di prova in Python che resta acceso (un raccoglitore finto): da avviare. }
function TServerLiveTests.Python(const Arguments: array of string): TTestSite;
var
  Index: Int;
begin
  Result := Self.NewSite('/usr/bin/env');
  Result.PortOption := '';
  Result.Option('python3');
  for Index := 0 to High(Arguments) do
    Result.Option(Arguments[Index]);
end;

function TServerLiveTests.Status(Browser: TTestBrowser; const Path: string): Int;
begin
  Result := Browser.Get(Path).Status;
end;

function TServerLiveTests.Rounds(Site: TTestSite; Like: TTestBrowser; const Paths: array of string;
  HowMany, Parallel: Int): TRounds;
var
  Index: Int;
begin
  Result := TRounds.Create(Site.Port, HowMany, Like);
  Result.Paths := TList<string>.Create();
  for Index := 0 to High(Paths) do
    Result.Paths.Add(Paths[Index]);
  RunParallel(Result, HowMany, Parallel);
end;

{ Aspetta che nel file ci sia qualcosa che somiglia al modello. }
function TServerLiveTests.WaitFile(const FileName, Pattern: string; Tries, Pause: Int): Boolean;
var
  Attempt: Int;
begin
  Result := False;
  for Attempt := 1 to Tries do
  begin
    if HasMatch(FileText(FileName), Pattern) then
      Exit(True);
    PauseMs(Pause);
  end;
end;

{ Aspetta che il programma abbia scritto quel testo. }
function TServerLiveTests.WaitWritten(Site: TTestSite; const Part: string; Tries, Pause: Int): Boolean;
var
  Attempt: Int;
begin
  Result := False;
  for Attempt := 1 to Tries do
  begin
    if Pos(Part, Site.Output()) >= 0 then
      Exit(True);
    PauseMs(Pause);
  end;
end;

{ Le verifiche fatte da uno strumento in Python (protocollo.py, silenzio.py), che scrive «ok   titolo»
  o «FAIL titolo» ed esce col numero dei fallimenti: ognuna diventa una verifica di qui. }
procedure TServerLiveTests.Reported(const Written: string; ExitCode: Int);
var
  Start, Stop, Failures, Checks: Int;
  Current: string;
begin
  Failures := 0;
  Checks := 0;
  Start := 0;
  while Start < Length(Written) do
  begin
    Stop := FindFrom(Written, #10, Start);
    if Stop < 0 then
      Stop := Length(Written);
    Current := Trim(Copy(Written, Start, Stop - Start));
    if StartsStr('ok ', Current) then
    begin
      Self.Check(Trim(Copy(Current, 3, Length(Current))));
      Checks := Checks + 1;
    end
    else if StartsStr('FAIL ', Current) then
    begin
      Self.Check(Trim(Copy(Current, 5, Length(Current))));
      Self.Expect(False, 'lo dice lo strumento');
      Checks := Checks + 1;
      Failures := Failures + 1;
    end;
    Start := Stop + 1;
  end;
  if (Checks = 0) or (ExitCode <> Failures) then
  begin
    Self.Check('lo strumento in Python ha fatto le sue verifiche');
    Self.Expect(False, 'esito ' + IntToStr(ExitCode) + ', ' + IntToStr(Checks) + ' verifiche: ' + Written);
  end;
end;

procedure TServerLiveTests.Many(Browser: TTestBrowser; const Path: string; Times: Int);
var
  Turn: Int;
begin
  for Turn := 1 to Times do
    Browser.Get(Path + '?' + IntToStr(Turn));
end;

{ Il numero che dà un'istruzione «select count(*) as found …» su un file SQLite; First e Second sono i
  parametri :first e :second, se l'istruzione li ha. }
function TServerLiveTests.Found(const Database, FileName, Sql, First, Second: string): Int;
var
  Registry: TPspDbRegistry;
  Query: TPspDbSession;
begin
  Registry := TPspDbRegistry.Create();
  Registry.Add(Database, FileName);
  Query := TPspDbSession.Create(Registry);
  try
    Query.Prepare(Database, Sql);
    if First <> '' then
      Query.ParamText('first', First);
    if Second <> '' then
      Query.ParamText('second', Second);
    Result := Int(Query.FieldInt('found'));
  finally
    Query.Finish();
  end;
end;

{ La cartella di una libreria scaricata da toolchain.sh (per i suoi certificati di prova). }
function TServerLiveTests.LibraryFolder(const Variable, Name: string): string;
begin
  Result := GetEnvironmentVariable(Variable);
  if Result <> '' then
    Exit;
  Result := GetEnvironmentVariable('PSP_TOOLS');
  if Result = '' then
    Result := GetEnvironmentVariable('HOME') + '/.cache/psp';
  Result := Result + '/' + Name;
end;

procedure TServerLiveTests.Places;
begin
  FRepository := ExtractFileDir(ExtractFileDir(ProgramFolder()));
  FProgram := ProgramFolder() + '/pspd';
  FTools := FRepository + '/tools';
end;

{ Il file del sito (--context): ciò che dichiara lo vedono le pagine; uno sbagliato ferma l'avvio
  dicendo dove. }
procedure TServerLiveTests.SiteFile;
var
  Site: TTestSite;
  Browser: TTestBrowser;
  Answer, Unchanged: TTestResponse;
  Versioned: string;
begin
  Site := Self.Server(FRepository + '/tests/pagine-contesto', ['--context=' + FRepository + '/tests/contesto/sito.xml', '--quiet']);
  Self.StartSite(Site, '/modulo.psp');
  Browser := Self.NewBrowser(Site);
  Self.Check('il file del sito (--context): la pagina vede l oggetto che il file dichiara');
  Self.Expect(HasLine(Browser.Get('modulo.psp').Body, 'errori nel modulo: 0'), 'manca la riga «errori nel modulo: 0»');
  Self.Check('CORS dal file del sito: all origine ammessa il permesso (e la risposta alla domanda OPTIONS), alle altre nulla');
  Answer := Browser.WithHeader('Origin', 'https://app.example.it').WithHeader('Access-Control-Request-Method', 'POST')
    .Send('OPTIONS', 'api/cose', '', '');
  Answer.ExpectStatus(204);
  Self.ExpectEquals('No Content', Answer.Reason, 'motivo della risposta');
  Self.ExpectEquals('https://app.example.it', Answer.Header('Access-Control-Allow-Origin'), 'Access-Control-Allow-Origin');
  Self.ExpectEquals('GET, POST, PUT, PATCH, DELETE', Answer.Header('Access-Control-Allow-Methods'), 'Access-Control-Allow-Methods');
  Self.ExpectEquals('Authorization, Content-Type', Answer.Header('Access-Control-Allow-Headers'), 'Access-Control-Allow-Headers');
  Self.ExpectEquals('60', Answer.Header('Access-Control-Max-Age'), 'Access-Control-Max-Age');
  Self.ExpectEquals('Origin', Answer.Header('Vary'), 'Vary');
  Answer := Browser.WithHeader('Origin', 'https://app.example.it').Get('api/cose');
  Self.ExpectEquals('https://app.example.it', Answer.Header('Access-Control-Allow-Origin'), 'Access-Control-Allow-Origin a una GET');
  Answer := Browser.WithHeader('Origin', 'https://cattivo.example.it').WithHeader('Access-Control-Request-Method', 'POST')
    .Send('OPTIONS', 'api/cose', '', '');
  Answer.ExpectNoHeader('Access-Control-Allow-Origin').ExpectNoHeader('Access-Control-Allow-Methods')
    .ExpectNoHeader('Access-Control-Allow-Headers').ExpectNoHeader('Access-Control-Max-Age');
  Answer := Browser.WithHeader('Origin', 'https://app.example.it').Get('modulo.psp');
  Answer.ExpectNoHeader('Access-Control-Allow-Origin').ExpectNoHeader('Access-Control-Allow-Methods');
  Self.Check('intestazioni di sicurezza: ogni risposta le porta, anche un indirizzo che non c è; la pagina che ne sceglie una vince');
  Answer := Browser.Get('modulo.psp');
  Answer.ExpectStatus(200).ExpectHeader('X-Frame-Options', 'DENY').ExpectHeader('Referrer-Policy', 'strict-origin-when-cross-origin')
    .ExpectHeader('Cross-Origin-Opener-Policy', 'same-origin').ExpectHeader('X-Content-Type-Options', 'nosniff');
  Answer := Browser.Get('non-esiste.psp');
  Answer.ExpectStatus(404).ExpectHeader('X-Frame-Options', 'DENY').ExpectHeader('Referrer-Policy', 'strict-origin-when-cross-origin')
    .ExpectHeader('Cross-Origin-Opener-Policy', 'same-origin');
  Answer := Browser.Get('provenienza.psp');
  Answer.ExpectStatus(200).ExpectHeader('Referrer-Policy', 'no-referrer').ExpectHeader('X-Frame-Options', 'DENY');
  Self.ExpectEquals('1', IntToStr(Answer.HeaderCount('Referrer-Policy')), 'quante Referrer-Policy');
  Self.Check('intestazioni di sicurezza dal file del sito (security): sotto /api quelle scritte lì, e ciò che non dice resta com è nel sito');
  Answer := Browser.Get('api/cose');
  Answer.ExpectHeader('X-Frame-Options', 'SAMEORIGIN').ExpectNoHeader('Referrer-Policy')
    .ExpectHeader('Cross-Origin-Opener-Policy', 'same-origin');
  Self.Check('Content-Security-Policy dal file del sito: la politica del sito su pagine ed errori; sotto /api spenta, con quella solo di prova');
  Browser.Get('modulo.psp').ExpectStatus(200).ExpectHeader('Content-Security-Policy', 'default-src ''self''; frame-ancestors ''none''')
    .ExpectNoHeader('Content-Security-Policy-Report-Only');
  Browser.Get('non-esiste.psp').ExpectStatus(404).ExpectHeader('Content-Security-Policy', 'default-src ''self''; frame-ancestors ''none''');
  Answer := Browser.Get('api/cose');
  Answer.ExpectNoHeader('Content-Security-Policy').ExpectHeader('Content-Security-Policy-Report-Only', 'default-src ''none''');
  Self.Check('durata delle copie: dal file del sito (cache) per i file sotto il suo indirizzo, un anno per l indirizzo con la versione di adesso (Server.Asset), ogni volta per gli altri');
  Browser.Get('fisso/nota.txt').ExpectStatus(200).ExpectHeader('Cache-Control', 'max-age=3600');
  Versioned := Trim(Browser.Get('risorse.psp').Body);
  Self.Expect(HasMatch(Versioned, '^fisso/nota\.txt\?v=[0-9a-f]+-[0-9a-f]+$'), 'Server.Asset ha dato "' + Versioned + '"');
  Answer := Browser.Get(Versioned);
  Answer.ExpectStatus(200).ExpectHeader('Cache-Control', 'max-age=31536000, immutable');
  Self.ExpectEquals('1', IntToStr(Answer.HeaderCount('Cache-Control')), 'quante Cache-Control');
  Browser.WithHeader('If-None-Match', Answer.Header('ETag')).Get(Versioned).ExpectStatus(304)
    .ExpectHeader('Cache-Control', 'max-age=31536000, immutable');
  Self.ExpectEquals('max-age=3600', Browser.Get('fisso/nota.txt?v=0-0').Header('Cache-Control'), 'una versione che non è quella di adesso');
  Self.ExpectEquals('', Browser.Get('modulo.psp').Header('Cache-Control'), 'una pagina');
  Self.Check('validatore del corpo (etag nel file del sito): la pagina sotto quell indirizzo ha il suo ETag e a chi lo rimanda basta un 304; le altre no');
  Answer := Browser.Get('listino.psp');
  Answer.ExpectStatus(200).ExpectText('Listino 1 4 9').ExpectHeader('Cache-Control', 'private, no-cache');
  Self.Expect(HasMatch(Answer.Header('ETag'), '^W/"[0-9a-f]{32}"$'), 'il validatore della pagina è "' + Answer.Header('ETag') + '"');
  Unchanged := Browser.WithHeader('If-None-Match', Answer.Header('ETag')).Get('listino.psp');
  Unchanged.ExpectStatus(304).ExpectNoHeader('Content-Length').ExpectNoHeader('Content-Type').ExpectHeader('ETag', Answer.Header('ETag'));
  Self.ExpectEquals('', Unchanged.Body, 'il corpo del 304');
  Browser.WithHeader('If-None-Match', 'W/"00000000000000000000000000000000"').Get('listino.psp').ExpectStatus(200);
  Browser.WithHeader('If-None-Match', Answer.Header('ETag')).Get('listino.psp?cookie=1').ExpectStatus(200).ExpectNoHeader('ETag');
  Browser.Get('modulo.psp').ExpectStatus(200).ExpectNoHeader('ETag');
  Site.Stop();
  Self.Check('HSTS dal file del sito: solo alle richieste che il proxy fidato dichiara arrivate in HTTPS');
  Site := Self.Server(FRepository + '/tests/pagine-contesto', ['--context=' + FRepository + '/tests/contesto/hsts.xml', '--trust-proxy', '--quiet']);
  Self.StartSite(Site, '/modulo.psp');
  Browser := Self.NewBrowser(Site);
  Browser.WithHeader('X-Forwarded-Proto', 'https').Get('modulo.psp').ExpectStatus(200)
    .ExpectHeader('Strict-Transport-Security', 'max-age=600; includeSubDomains');
  Browser.WithHeader('X-Forwarded-Proto', 'https').Get('non-esiste.psp').ExpectStatus(404)
    .ExpectHeader('Strict-Transport-Security', 'max-age=600; includeSubDomains');
  Browser.WithHeader('X-Forwarded-Proto', 'http').Get('modulo.psp').ExpectStatus(200).ExpectNoHeader('Strict-Transport-Security');
  Browser.Get('modulo.psp').ExpectStatus(200).ExpectNoHeader('Strict-Transport-Security');
  Site.Stop();
  Self.Check('HSTS senza trust-proxy: l avvio è rifiutato dicendo perché; un sito che non la chiede non la manda');
  Self.Refused(['--root=' + FRepository + '/tests/pagine-contesto', '--context=' + FRepository + '/tests/contesto/hsts.xml']);
  Self.Expect(Pos('tests/contesto/hsts.xml: <security hsts>: serve --trust-proxy', FWritten) >= 0,
    'HSTS senza proxy fidato: il server ha scritto "' + FWritten + '"');
  Site := Self.Server(FRepository + '/tests/pagine-contesto', ['--context=' + FRepository + '/tests/contesto/sito.xml', '--trust-proxy', '--quiet']);
  Self.StartSite(Site, '/modulo.psp');
  Self.NewBrowser(Site).WithHeader('X-Forwarded-Proto', 'https').Get('modulo.psp').ExpectStatus(200).ExpectNoHeader('Strict-Transport-Security');
  Site.Stop();
  Self.Check('--compress: a chi accetta gzip una pagina di testo parte compressa, con Vary; a chi non lo dice, com è');
  Site := Self.Server(FRepository + '/tests/pagine', ['--compress', '--quiet']);
  Self.StartSite(Site, '/stile.css');
  Browser := Self.NewBrowser(Site);
  Answer := Browser.Get('utilita.psp');
  Answer.ExpectStatus(200).ExpectNoHeader('Content-Encoding').ExpectHeader('Vary', 'Accept-Encoding');
  Self.Expect(Length(Answer.Body) > 1024, 'la pagina in chiaro è di ' + IntToStr(Length(Answer.Body)) + ' byte');
  Unchanged := Browser.WithHeader('Accept-Encoding', 'br, gzip').Get('utilita.psp');
  Unchanged.ExpectStatus(200).ExpectHeader('Content-Encoding', 'gzip').ExpectHeader('Vary', 'Accept-Encoding');
  Self.Expect((Length(Unchanged.Body) > 2) and (Unchanged.Body[0] = 31) and (Unchanged.Body[1] = 139), 'il corpo non comincia come un gzip');
  Self.Expect(Length(Unchanged.Body) < Length(Answer.Body), 'il corpo compresso (' + IntToStr(Length(Unchanged.Body))
    + ' byte) non è più corto di quello in chiaro (' + IntToStr(Length(Answer.Body)) + ')');
  Self.ExpectEquals(IntToStr(Length(Unchanged.Body)), Unchanged.Header('Content-Length'), 'la lunghezza dichiarata');
  Browser.WithHeader('Accept-Encoding', 'gzip').Get('stile.css').ExpectStatus(200).ExpectNoHeader('Content-Encoding');
  Site.Stop();
  Self.Check('un file del sito sbagliato ferma l avvio: file, elemento e motivo; dentro la radice non si accetta');
  Self.Refused(['--root=' + FRepository + '/tests/pagine-contesto', '--context=' + FRepository + '/tests/contesto/sbagliato.xml']);
  Self.Expect(Pos('tests/contesto/sbagliato.xml: <controller path="/" class="TNonEsiste">: la classe TNonEsiste non è fra quelle descritte dal generatore', FWritten) >= 0,
    'file sbagliato: il server ha scritto "' + FWritten + '"');
  Self.Refused(['--root=' + FRepository + '/tests', '--context=' + FRepository + '/tests/contesto/sito.xml']);
  Self.Expect(Pos('context: il file deve stare fuori dalla radice delle pagine', FWritten) >= 0,
    'file dentro la radice: il server ha scritto "' + FWritten + '"');
  Self.Refused(['--root=' + FRepository + '/www', '--context=' + FRepository + '/manca.xml']);
  Self.Expect(Pos('context: file inesistente', FWritten) >= 0, 'file che manca: il server ha scritto "' + FWritten + '"');
end;

procedure TServerLiveTests.SessionsAndForms(Site: TTestSite);
var
  Browser, Other: TTestBrowser;
begin
  Browser := Self.NewBrowser(Site);
  Self.Check('sessione: il contatore sale da una visita all altra');
  Browser.Get('saluto.psp').ExpectText('Visita numero 1 ');
  Browser.Get('saluto.psp').ExpectText('Visita numero 2 ');
  Self.Check('sessione: un altro visitatore riparte da uno');
  Self.NewBrowser(Site).Get('saluto.psp').ExpectText('Visita numero 1 ');
  Self.Check('modulo col token: accettato, e il nome resta in sessione');
  Browser.Token := Browser.Get('saluto.psp').FormToken();
  Browser.Post('saluto.psp', ['nome=Ada <b>']).ExpectText('Ciao, Ada &lt;b&gt;!');
  Browser.Get('saluto.psp').ExpectText('Ciao, Ada &lt;b&gt;!');
  Self.Check('modulo senza token o col token sbagliato: 403');
  Browser.Token := '';
  Browser.Post('saluto.psp', ['nome=Eva']).ExpectStatus(403);
  Browser.Post('saluto.psp', ['token=0123456789abcdef0123456789abcdef', 'nome=Eva']).ExpectStatus(403);
  Browser.Get('saluto.psp').ExpectText('Ciao, Ada');
  Other := Self.NewBrowser(Site);
  Self.UploadedFiles(Site);
  Self.Check('il cookie di sessione è HttpOnly e SameSite=Lax');
  Self.Expect(HasMatchNoCase(Other.Get('saluto.psp').Header('Set-Cookie'), '^PSPSESSIONID=[0-9a-f]{32}; Path=/; HttpOnly; SameSite=Lax'),
    'il cookie non è quello atteso');
end;

{ File caricati: www/carica.psp li salva nella cartella di --uploads, www/file.psp li rimanda. }
procedure TServerLiveTests.UploadedFiles(Site: TTestSite);
var
  Browser: TTestBrowser;
  Photo, Other, Big, Saved: string;
  Answer: TTestResponse;
  Uploads: TUploads;
  Before, After, ExitCode: Int;
begin
  Browser := Self.NewBrowser(Site);
  Saved := FData + '/caricati';
  Photo := FileText(FRepository + '/tests/immagini/girata.jpg');
  Other := FileText(FRepository + '/tests/immagini/dritta.jpg');
  Self.Check('file caricato col token: salvato con gli stessi byte, permessi 640');
  Browser.Token := Browser.Get('saluto.psp').FormToken();
  Answer := Browser.UploadFile('carica.psp', 'allegato', 'girata.jpg', 'image/jpeg', Photo);
  Answer.ExpectText('Salvato <a href="file.psp?nome=girata.jpg">girata.jpg</a>, 3701 byte');
  Self.Expect(FileText(Saved + '/girata.jpg') = Photo, 'il file salvato non ha gli stessi byte');
  Self.ExpectEquals('640', Permissions(Saved + '/girata.jpg'), 'permessi del file salvato');
  Self.Check('file.psp lo rimanda uguale, col suo tipo, da mostrare e non da indovinare');
  Answer := Browser.Get('file.psp?nome=girata.jpg');
  Self.Expect(Answer.Body = Photo, 'il file rimandato non ha gli stessi byte');
  Answer.ExpectHeader('Content-Type', 'image/jpeg').ExpectHeader('Content-Disposition', 'inline; filename="girata.jpg"')
    .ExpectHeader('X-Content-Type-Options', 'nosniff');
  Self.Check('lo stesso nome una seconda volta: non si sovrascrive');
  Browser.Token := Browser.Get('saluto.psp').FormToken();
  Answer := Browser.UploadFile('carica.psp', 'allegato', 'girata.jpg', 'image/jpeg', Other);
  Answer.ExpectText('Esiste già un file chiamato <code>girata.jpg</code>');
  Self.Expect(FileText(Saved + '/girata.jpg') = Photo, 'il file di prima è stato cambiato');
  Self.Check('senza token: 403 e nessun file');
  Browser.Token := '';
  Answer := Browser.UploadFile('carica.psp', 'allegato', 'senza-token.jpg', 'image/jpeg', Photo);
  Answer.ExpectStatus(403);
  Self.Expect(not FileExists(Saved + '/senza-token.jpg'), 'il file senza token è stato salvato');
  Self.Check('nomi ostili: una pagina non si salva, le cartelle si tolgono');
  Browser.Token := Browser.Get('saluto.psp').FormToken();
  Answer := Browser.UploadFile('carica.psp', 'allegato', '../../www/entra.psp', 'image/jpeg', Photo);
  Answer.ExpectText('Nome di file non utilizzabile');
  Answer := Browser.UploadFile('carica.psp', 'allegato', '../../fuori bella.JPG', 'image/jpeg', Photo);
  Self.Expect(HasMatch(Answer.Body, 'Salvato.*fuori_bella.JPG'), 'il nome con la cartella non è stato salvato come fuori_bella.JPG');
  Self.Expect(not FileExists(FRepository + '/www/entra.psp'), 'una pagina è stata salvata nel sito');
  Self.ExpectEquals('fuori_bella.JPG girata.jpg ', Joined(FilesIn(Saved), ' '), 'file nella cartella dei caricati');
  Self.Check('file.psp: 404 per ciò che non è un file caricato');
  Self.ExpectNumber(404, Self.Status(Browser, 'file.psp?nome=manca.jpg'), 'un file che manca');
  Self.ExpectNumber(404, Self.Status(Browser, 'file.psp?nome=..%2Findex.psp'), 'un file fuori dalla cartella');
  Self.ExpectNumber(404, Self.Status(Browser, 'file.psp'), 'nessun nome');
  if Site.MemoryKb() >= 0 then
  begin
    CommandOutput(['sh', '-c', 'head -c 200000 /dev/urandom > "$0"', FData + '/duecento.bin'], ExitCode);
    Big := FileText(FData + '/duecento.bin');
    Browser.Token := Browser.Get('saluto.psp').FormToken();
    Uploads := TUploads.Create(Site.Port, 400, Browser);
    Uploads.Big := Big;
    Uploads.Photo := Photo;
    RunParallel(Uploads, 400, 4);
    Before := Site.MemoryKb();
    Uploads := TUploads.Create(Site.Port, 2000, Browser);
    Uploads.Big := Big;
    Uploads.Photo := Photo;
    RunParallel(Uploads, 2000, 4);
    After := Site.MemoryKb();
    Self.Check('memoria dopo 2000 caricamenti da 200 kB: non cresce (da ' + IntToStr(Before) + ' a ' + IntToStr(After) + ' kB)');
    Self.Expect(After - Before < 3000, 'la memoria è cresciuta di ' + IntToStr(After - Before) + ' kB');
    Self.ExpectNumber(2000, Uploads.SeenTimes('200'), 'caricamenti riusciti');
    Self.Expect((Length(Big) = 200000) and (FileText(Saved + '/grande.bin') = Big), 'il file grande salvato non ha gli stessi byte');
  end;
end;

procedure TServerLiveTests.RequestsAndBodies(Site: TTestSite);
var
  Browser: TTestBrowser;
  Before, After: Int;
  Crowd: TRounds;
  Answer, Unchanged: TTestResponse;
begin
  Browser := Self.NewBrowser(Site);
  Self.Check('Application sotto blocco: 300 visite insieme, nessuna persa');
  Before := StrToIntDef(Browser.Get('contatore.psp').Between('<strong>', '</strong>'), -1);
  Self.Rounds(Site, nil, ['contatore.psp'], 300, 30);
  After := StrToIntDef(Browser.Get('contatore.psp').Between('<strong>', '</strong>'), -1);
  Self.ExpectNumber(301, After - Before, 'visite contate');
  Self.Check('molte richieste insieme, file e pagine');
  Crowd := Self.Rounds(Site, nil, ['stile.css'], 200, 20);
  Self.ExpectNumber(200, Crowd.SeenTimes('200'), 'risposte 200 per il file');
  Crowd := Self.Rounds(Site, nil, ['index.psp'], 300, 30);
  Self.ExpectNumber(300, Crowd.SeenTimes('200'), 'risposte 200 per la pagina');
  Self.Check('file già avuto: a chi manda il validatore un 304 senza corpo, e il server continua');
  Answer := Browser.Get('stile.css');
  Answer.ExpectStatus(200).ExpectHeader('Cache-Control', 'no-cache');
  Self.Expect(Answer.Header('ETag') <> '', 'il file ha il suo ETag');
  Unchanged := Browser.WithHeader('If-None-Match', Answer.Header('ETag')).Get('stile.css');
  Unchanged.ExpectStatus(304).ExpectNoHeader('Content-Length').ExpectHeader('ETag', Answer.Header('ETag'));
  Self.ExpectEquals('', Unchanged.Body, 'il corpo del 304');
  Browser.WithHeader('If-Modified-Since', Answer.Header('Last-Modified')).Get('stile.css').ExpectStatus(304);
  Browser.WithHeader('If-None-Match', '"altro"').Get('stile.css').ExpectStatus(200);
  Self.ExpectNumber(200, Self.Status(Browser, 'index.psp'), 'la pagina dopo');
  Self.Check('modulo inviato: campo, query e cookie arrivano alla pagina');
  Browser := Self.NewBrowser(Site);
  Browser.SetCookie('c', 'biscotto');
  Answer := Browser.Send('POST', 'prove/vars.psp?a=q', FormType, 'b=a%26b+%C3%A8');
  Self.Expect(HasMatch(Answer.Body, '^POST\|/prove/vars\.psp\|a=q\|.*\|q\|a&amp;b è\|biscotto$'), 'la pagina ha risposto "' + ShortText(Answer.Body, 200) + '"');
  Browser := Self.NewBrowser(Site);
  Self.Check('corpo oltre --max-request: 413, e il server continua');
  Browser.Send('POST', 'prove/vars.psp', FormType, Repeated('aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa', 24000)).ExpectStatus(413);
  Self.ExpectNumber(200, Self.Status(Browser, 'index.psp'), 'la pagina dopo');
  Self.Check('corpo JSON: i campi arrivano alla pagina come quelli di un modulo');
  Answer := Browser.Send('POST', 'prove/vars.psp', 'application/json', '{"b": "a&b è", "altro": [1, 2]}');
  Self.Expect(HasMatch(Answer.Body, '^POST\|/prove/vars\.psp\|\|.*\|\|a&amp;b è\|$'), 'la pagina ha risposto "' + ShortText(Answer.Body, 200) + '"');
  Self.Check('corpo JSON che non si legge: 400 col motivo in JSON, e il server continua');
  Browser.Send('POST', 'prove/vars.psp', 'application/json', '{"b": ').ExpectStatus(400);
  Answer := Browser.Send('POST', 'prove/vars.psp', 'application/json', '[1]');
  Self.Expect(HasMatch(Answer.Body, '^\{"status":400,"title":"Bad Request","detail":"il corpo JSON dev.essere un oggetto'), 'il server ha risposto "' + ShortText(Answer.Body, 200) + '"');
  Self.ExpectNumber(200, Self.Status(Browser, 'index.psp'), 'la pagina dopo');
  Self.Check('byte che non sono UTF-8, o il carattere zero: 400 in percorso, query, modulo, JSON e cookie, e il server continua');
  Browser.Get('non-esiste/%ff').ExpectStatus(400).ExpectText('400 Richiesta non valida').ExpectText('il percorso non è testo UTF-8 valido');
  Browser.Get('prove/vars.psp?a=%C3').ExpectStatus(400);
  Browser.Get('stile.css?v=%00').ExpectStatus(400);
  Browser.Send('POST', 'prove/vars.psp', FormType, 'b=caff%E8').ExpectStatus(400);
  Answer := Browser.Send('POST', 'prove/vars.psp', 'application/json', '{"b": "a\u0000"}');
  Answer.ExpectStatus(400).ExpectHeader('Content-Type', 'application/problem+json');
  Self.Expect(StartsStr('{"status":400,"title":"Bad Request","detail":"un testo del corpo JSON non è testo UTF-8 valido', Answer.Body),
    'il server ha risposto "' + ShortText(Answer.Body, 200) + '"');
  Browser.WithHeader('Cookie', 'c=' + Chr(232)).Get('prove/vars.psp').ExpectStatus(400);
  Self.ExpectNumber(200, Self.Status(Browser, 'index.psp'), 'la pagina dopo');
  Self.Check('un modulo con file: il nome del file dev essere UTF-8, il contenuto no');
  Browser.UploadFile('prove/vars.psp', 'b', 'caff' + Chr(232) + '.jpg', 'image/jpeg', 'x').ExpectStatus(400);
  Browser.UploadFile('prove/vars.psp', 'b', 'caffè.jpg', 'image/jpeg', Chr(255) + Chr(216) + Chr(0)).ExpectStatus(200).ExpectText('|caffè.jpg|');
  Self.Check('un intestazione che non è UTF-8 non rompe la visita: la pagina la riceve ripulita');
  Browser.WithHeader('X-Prova', 'citt' + Chr(224)).Get('prove/vars.psp').ExpectStatus(200).ExpectText('|citt�|');
  Self.Check('errori a chi parla JSON: 404 e 405 come problema (application/problem+json); al browser la pagina di sempre');
  Answer := Browser.WithHeader('Accept', 'application/json').Get('non-esiste');
  Self.ExpectEquals('{"status":404,"title":"Not Found","detail":"/non-esiste"}', TrimRight(Answer.Body), 'il 404 in JSON');
  Answer.ExpectHeader('Content-Type', 'application/problem+json');
  Answer := Browser.WithHeader('Accept', 'application/json').Send('POST', 'stile.css', FormType, 'a=1');
  Self.Expect(StartsStr('{"status":405,', Answer.Body), 'il 405 in JSON: "' + ShortText(Answer.Body, 200) + '"');
  Browser.WithHeader('Accept', 'text/html').Get('non-esiste').ExpectText('<title>Pagina non trovata');
end;

{ Dati: il libro degli ospiti su SQLite. }
procedure TServerLiveTests.GuestBook(Site: TTestSite);
var
  Browser: TTestBrowser;
  Page: TTestResponse;
  Base, Token: string;
  Crowd: TRounds;
  Written: Int;
begin
  Browser := Self.NewBrowser(Site);
  Base := FData + '/messaggi.sqlite';
  Self.Check('dati: la pagina dei messaggi trova la sua base');
  Page := Browser.Get('messaggi.psp');
  Page.ExpectStatus(200).ExpectNoText('ha bisogno di una base di dati');
  Self.Expect(FileExists(Base), 'la base non c è');
  Token := Browser.Get('messaggi.psp').FormToken();
  Browser.Token := Token;
  Self.Check('dati: un messaggio inviato col token è scritto, e si rimanda alla pagina');
  Browser.Post('messaggi.psp', ['autore=Zoë', 'testo=<b>ciao</b> O''Brien']).ExpectStatus(302);
  Self.ExpectNumber(1, Self.Found('messaggi', Base, 'select count(*) as found from messaggi', '', ''), 'messaggi nella base');
  Self.Check('dati: riletto dalla base e protetto nell HTML, apice compreso');
  Self.Expect(HasMatch(ReplaceAll(Browser.Get('messaggi.psp').Body, #10, ' '), '<strong>Zoë</strong>: *&lt;b&gt;ciao&lt;/b&gt; O&#39;Brien'),
    'il messaggio non è nella pagina, protetto');
  Self.Check('dati: senza token nulla è scritto');
  Browser.Token := '';
  Browser.Post('messaggi.psp', ['autore=x', 'testo=y']).ExpectStatus(403);
  Self.ExpectNumber(1, Self.Found('messaggi', Base, 'select count(*) as found from messaggi', '', ''), 'messaggi nella base');
  { 300 scritture, 30 alla volta. Con un disco che sincronizza piano SQLite è saturo e qualche richiesta
    aspetta oltre il tempo massimo (PspDbBusyTimeoutMs): quella risponde con un errore, non scrive a
    metà. Ciò che deve valere sempre: ogni 302 ha la sua riga, nessuna riga in più, e la gran parte
    passa (misure in doc/HISTORY.md) }
  Crowd := Self.Rounds(Site, Browser, ['POST messaggi.psp token=' + Token + '&autore=folla&testo=numero+{}'], 300, 30);
  Written := Crowd.SeenTimes('302');
  Self.Check('dati: 300 messaggi insieme, ' + IntToStr(Written) + ' scritti: ogni risposta 302 ha la sua riga, le altre sono errori dichiarati');
  Self.ExpectNumber(Written + 1, Self.Found('messaggi', Base, 'select count(*) as found from messaggi', '', ''), 'messaggi nella base');
  Self.Expect(Written >= 200, 'solo ' + IntToStr(Written) + ' scritti');
  Self.ExpectNumber(300, Written + Crowd.SeenTimes('200') + Crowd.SeenTimes('500'), 'risposte 302, 200 o 500');
end;

procedure TServerLiveTests.TheExampleSite;
var
  Site: TTestSite;
  Browser: TTestBrowser;
  Page: TTestResponse;
  Before, After, ExitCode, Turn, Index: Int;
  Address, Written: string;
  Unknown: TList<string>;
begin
  Self.Places();
  { la base dei messaggi: fuori dal sito, nuova a ogni prova }
  { su un disco di memoria, come faceva lo script con /tmp: le 300 scritture insieme su un disco che
    sincronizza piano le deciderebbe il disco }
  FData := Self.NewMemoryFolder('server');
  ForceDirectories(FData + '/caricati');
  Site := Self.Server(FRepository + '/www', ['--dev', '--quiet', '--db=messaggi=' + FData + '/messaggi.sqlite', '--uploads=' + FData + '/caricati']);
  Self.StartSite(Site, '/stile.css');
  Browser := Self.NewBrowser(Site);
  Self.Check('file statico: identico all originale, col suo tipo');
  Page := Browser.Get('stile.css');
  Self.Expect(Page.Body = FileText(FRepository + '/www/stile.css'), 'il file servito non è quello del sito');
  Self.Expect(HasMatchNoCase(Page.Header('Content-Type'), '^text/css; charset=utf-8'), 'tipo del file: ' + Page.Header('Content-Type'));
  Self.Check('ciò che non si serve: inclusi, codice d avvio, nascosti, fuori dalla radice');
  Self.ExpectNumber(404, Self.Status(Browser, 'parti/testa.inc'), 'parti/testa.inc');
  Self.ExpectNumber(404, Self.Status(Browser, 'global.psp'), 'global.psp');
  Self.ExpectNumber(404, Self.Status(Browser, '.env'), '.env');
  Self.ExpectNumber(404, Self.Status(Browser, '../README.md'), '../README.md');
  Self.ExpectNumber(404, Self.Status(Browser, 'manca.css'), 'manca.css');
  Self.Check('un file non accetta POST');
  Browser.Post('stile.css', ['a=1']).ExpectStatus(405);
  Self.Check('la pagina d esempio è eseguita: record, array, ciclo, numeri reali');
  Browser.Get('index.psp').ExpectStatus(200).ExpectText('<td>3</td><td>Cornetto</td><td>1.5</td>').ExpectText('Totale: 5.2 — sopra i 5 euro');
  Self.Check('la cartella dà la sua index.psp');
  Browser.Get('/').ExpectText('Pascal Server Pages — è così');
  Self.Check('il testo fuori dal codice è protetto dove serve');
  Browser.Get('index.psp').ExpectText('Tè &lt;verde&gt; &amp; limone');
  Self.Check('indirizzo che non c è: la 404.psp del sito, con inclusioni e data');
  Page := Browser.Get('non-esiste.psp');
  Page.ExpectStatus(404).ExpectText('<code>/non-esiste.psp</code>');
  Self.Expect(HasMatch(Page.Body, 'Pagina generata il [0-9]{2}/[0-9]{2}/[0-9]{4} alle [0-9:]{8}'), 'manca la data in fondo alla pagina');
  Self.Check('errore di compilazione: 500 con file, riga e colonna');
  Browser.Get('prove/errore-compilazione.psp').ExpectStatus(500).ExpectText('prove/errore-compilazione.psp(2,12): errore di compilazione');
  Self.Check('errore di esecuzione: 500 con file, riga e colonna');
  Browser.Get('prove/errore-esecuzione.psp').ExpectText('prove/errore-esecuzione.psp(5,6): errore di esecuzione');
  Self.Check('ciclo infinito: fermato dal limite, e il server continua');
  Browser.Get('prove/ciclo-infinito.psp').ExpectText('errore di limite');
  Self.ExpectNumber(200, Self.Status(Browser, 'index.psp'), 'la pagina dopo');
  Self.Check('testo che raddoppia senza fine: fermato alla lunghezza, e il server continua');
  Browser.Get('prove/troppo-testo.psp').ExpectText('errore di limite: testo troppo lungo (limite 8388608 byte)');
  Self.ExpectNumber(200, Self.Status(Browser, 'index.psp'), 'la pagina dopo');
  Self.Check('un limite che il server non applica ferma l avvio (--time-limit, --memory-limit, --max-fields, --no-cache)');
  Unknown := TList<string>.Create();
  Unknown.Add('--time-limit=5000');
  Unknown.Add('--memory-limit=64');
  Unknown.Add('--max-fields=1000');
  Unknown.Add('--no-cache');
  for Index := 0 to Unknown.Count - 1 do
  begin
    Self.Refused(['--root=' + FRepository + '/www', Unknown[Index]]);
    Self.Expect(Pos('Opzione non riconosciuta: ' + Unknown[Index], FWritten) >= 0, Unknown[Index] + ': il server ha scritto "' + FWritten + '"');
  end;
  Self.SiteFile();
  Self.SessionsAndForms(Site);
  Self.RequestsAndBodies(Site);
  Self.GuestBook(Site);
  { la memoria: con i difetti di Blaise non aggirati (README) queste richieste ne lasciano 20 MB }
  Address := 'http://127.0.0.1:' + IntToStr(Site.Port) + '/';
  CommandOutput(['ab', '-V'], ExitCode);
  if ExitCode = 0 then
  begin
    CommandOutput(['ab', '-q', '-n', '5000', '-c', '20', Address + 'stile.css'], ExitCode);
    CommandOutput(['ab', '-q', '-n', '5000', '-c', '20', Address + 'index.psp'], ExitCode);
    CommandOutput(['ab', '-q', '-n', '5000', '-c', '20', Address + 'messaggi.psp'], ExitCode);
    Before := Site.MemoryKb();
    CommandOutput(['ab', '-q', '-n', '20000', '-c', '20', Address + 'stile.css'], ExitCode);
    CommandOutput(['ab', '-q', '-n', '20000', '-c', '20', Address + 'index.psp'], ExitCode);
    CommandOutput(['ab', '-q', '-n', '20000', '-c', '20', Address + 'messaggi.psp'], ExitCode);
    After := Site.MemoryKb();
    Self.Check('la memoria non cresce: 60000 richieste (file, pagina, pagina con dati), una connessione ciascuna');
    Self.Expect(After - Before < 1500, 'la memoria è cresciuta di ' + IntToStr(After - Before) + ' kB (da ' + IntToStr(Before) + ' a ' + IntToStr(After) + ')');
    Self.ExpectNumber(200, Self.Status(Browser, 'index.psp'), 'la pagina dopo');
  end
  else
  begin
    { una verifica saltata in silenzio cambierebbe solo il conto: meglio dire che cosa manca }
    Self.Check('la memoria non cresce: 60000 richieste (file, pagina, pagina con dati), una connessione ciascuna');
    Self.Expect(False, 'manca il programma ab (pacchetto apache2-utils o httpd-tools)');
  end;
  { il protocollo, a mano su una connessione }
  Written := CommandOutput(['python3', FTools + '/protocollo.py', IntToStr(Site.Port)], ExitCode);
  Self.Reported(Written, ExitCode);
  Self.Check('dopo le richieste malformate il server risponde ancora');
  Self.ExpectNumber(200, Self.Status(Browser, 'index.psp'), 'la pagina dopo');
  Self.Check('SIGTERM a riposo: il server esce con 0');
  Self.ExpectNumber(0, Site.Stop(), 'esito del server');
  Self.Done();
end;

{ Un sito di tre pagine: una veloce, una lenta, una che sbaglia. }
function TServerLiveTests.SlowSite: string;
begin
  Result := FData + '/lento';
  ForceDirectories(Result);
  PutFile(Result + '/index.psp', 'ciao' + #10);
  PutFile(Result + '/lenta.psp', '<%! var Giro, Somma: Integer; %><% for Giro := 1 to 3000000 do Somma := Somma + Giro mod 7; %>fine <%= Somma %>' + #10);
  PutFile(Result + '/rotta.psp', '<%! var Zero: Integer; %><% Zero := 0; Zero := 10 div Zero; %>' + #10);
end;

{ Registro delle richieste (--log) e arresto ordinato, con una richiesta lenta in corso. }
procedure TServerLiveTests.RequestLogAndOrderlyStop;
var
  Site: TTestSite;
  Browser, Late: TTestBrowser;
  Pages, LogFile, Written: string;
  Slow: TSlowRequest;
  Running: TLoadRun;
  ExitCode: Int;
begin
  Self.Places();
  FData := Self.NewFolder('registro');
  Pages := Self.SlowSite();
  LogFile := FData + '/registro.txt';
  Site := Self.Server(Pages, ['--quiet', '--log=' + LogFile]);
  Self.StartSite(Site, '/index.psp');
  Browser := Self.NewBrowser(Site);
  Browser.Get('rotta.psp');
  Browser.Post('manca.psp?x=1', ['a=1']);
  Browser.Get('manca/caff' + Chr(232));
  Written := FileText(LogFile);
  Self.Check('registro: una riga per richiesta, con indirizzo, metodo, stato e durata');
  Self.Expect(HasMatch(Written, '^[0-9-]{10}T[0-9:]{8} 127\.0\.0\.1 GET 200 [0-9]+ms /index\.psp$'), 'manca la riga di /index.psp: ' + ShortText(Written, 300));
  Self.Expect(HasMatch(Written, ' POST 404 [0-9]+ms /manca\.psp$'), 'manca la riga di /manca.psp: ' + ShortText(Written, 300));
  Self.Check('registro: un percorso che non è UTF-8 ha la sua riga da 400, coi byte ripuliti e senza un errore');
  Self.Expect(HasMatch(Written, ' GET 400 [0-9]+ms /manca/caff�$'), 'manca la riga del 400: ' + ShortText(Written, 400));
  Self.Check('registro: l errore di una pagina sta nel registro, non sull uscita');
  Self.Expect(HasMatch(Written, ' GET 500 [0-9]+ms /rotta\.psp "rotta\.psp\(1,[0-9]+\): errore di esecuzione'), 'manca la riga di /rotta.psp: ' + ShortText(Written, 300));
  Self.Expect(Pos('rotta', Site.Output()) < 0, 'l errore è anche sull uscita');
  Slow := TSlowRequest.Create(Site.Port, 1, nil);
  Slow.Path := 'lenta.psp';
  Running := StartParallel(Slow, 1, 1);
  PauseMs(300);
  Site.Signal('TERM');
  PauseMs(200);
  Self.Check('arresto ordinato: dopo SIGTERM non si accettano connessioni nuove');
  Late := Self.NewBrowser(Site);
  Late.TimeoutMs := 3000;
  Self.ExpectNumber(0, Late.Get('index.psp').Status, 'stato di una richiesta nuova (0: nessuna risposta)');
  ExitCode := Site.WaitExit(15000);
  if ExitCode < 0 then
    Site.Signal('KILL');
  Running.Wait();
  Self.Check('arresto ordinato: la richiesta in corso finisce e il programma esce con 0');
  Self.ExpectNumber(0, ExitCode, 'esito del server');
  Self.Expect(HasMatch(Slow.Seen[0], '^fine [0-9]'), 'la richiesta lenta ha avuto "' + ShortText(Slow.Seen[0], 100) + '"');
  Self.Expect(HasMatch(FileText(LogFile), ' GET 200 [0-9]*ms /lenta\.psp$'), 'la richiesta lenta non è nel registro');
  Site.Stop();
  Self.Done();
end;

(* I registri (logkit): l'identificativo di ogni richiesta, --log-config (file .properties in stile
   log4j2), la rilettura del file senza riavviare, SIGHUP che riapre i file (logrotate). *)
procedure TServerLiveTests.LogConfiguration(const Pages: string);
var
  Site: TTestSite;
  Browser: TTestBrowser;
  Settings, Requests, ServerLog, Letters, Compressed, Unpacked: string;
  Turn, Direct, ExitCode, Index: Int;
  Names: TList<string>;
  AllSound: Boolean;
begin
  Settings := FData + '/log.properties';
  PutFile(Settings, ''
    + 'property.folder = ' + FData + #10
    + 'appender.server.type = File' + #10
    + 'appender.server.fileName = ${folder}/server.log' + #10
    + 'appender.server.layout.pattern = %p %c [%X{request}] %m%n' + #10
    + 'appender.requests.type = RollingFile' + #10
    + 'appender.requests.fileName = ${folder}/richieste.json' + #10
    + 'appender.requests.layout.type = JsonLayout' + #10
    + 'appender.requests.policies.size.size = 10MB' + #10
    + 'appender.rolling.type = RollingFile' + #10
    + 'appender.rolling.fileName = ${folder}/giri.log' + #10
    + 'appender.rolling.filePattern = ${folder}/archivio/giri.%d{yyyy-MM-dd}.%i.log' + #10
    + 'appender.rolling.layout.pattern = %m%n' + #10
    + 'appender.rolling.policies.size.size = 60' + #10
    + 'appender.rolling.strategy.max = 2' + #10
    + 'appender.compressed.type = RollingFile' + #10
    + 'appender.compressed.fileName = ${folder}/compresso.log' + #10
    + 'appender.compressed.filePattern = ${folder}/compressi/giri.%i.log.gz' + #10
    + 'appender.compressed.layout.pattern = %m%n' + #10
    + 'appender.compressed.policies.size.size = 60' + #10
    + 'appender.behind.type = File' + #10
    + 'appender.behind.fileName = ${folder}/dietro.log' + #10
    + 'appender.behind.layout.pattern = %m%n' + #10
    + 'appender.queue.type = Async' + #10
    + 'appender.queue.appenderRef.a.ref = behind' + #10
    + 'appender.queue.bufferSize = 8' + #10
    + 'appender.mail.type = SMTP' + #10
    + 'appender.mail.to = guardia@example.com' + #10
    + 'appender.mail.subject = [prova] %p %c' + #10
    + 'appender.mail.burstSummarizingSeconds = 3' + #10
    + 'appender.mailqueue.type = Async' + #10
    + 'appender.mailqueue.appenderRef.a.ref = mail' + #10
    + 'rootLogger = warn, server' + #10
    + 'logger.requests.name = psp.access' + #10
    + 'logger.requests.level = info' + #10
    + 'logger.requests.additivity = false' + #10
    + 'logger.requests.appenderRef.a.ref = requests' + #10
    + 'logger.requests.appenderRef.b.ref = rolling' + #10
    + 'logger.requests.appenderRef.c.ref = queue' + #10
    + 'logger.requests.appenderRef.d.ref = compressed' + #10
    + 'logger.pages.name = psp.page' + #10
    + 'logger.pages.appenderRef.a.ref = mailqueue' + #10);
  ForceDirectories(FData + '/posta');
  ForceDirectories(FData + '/archivio');
  PutFile(FData + '/archivio/giri.appunti.log', 'non è un registro' + #10);
  Site := Self.Server(Pages, ['--log-config=' + Settings, '--mail=dir:' + FData + '/posta', '--mail-from=sito@example.com']);
  Self.StartSite(Site, '/index.psp');
  Browser := Self.NewBrowser(Site);
  Self.Check('ogni risposta porta X-Request-Id: quello di chi chiede se è innocuo, altrimenti uno nuovo');
  Self.Expect(HasMatch(Browser.Get('index.psp').Header('X-Request-Id'), '^[0-9a-f]{8}-[0-9a-f]{8}'), 'manca un identificativo nuovo');
  Self.ExpectEquals('giro-7', Browser.WithHeader('X-Request-Id', 'giro-7').Get('index.psp').Header('X-Request-Id'), 'identificativo di chi chiede');
  Self.Expect(not StartsStr('due parole', Browser.WithHeader('X-Request-Id', 'due parole').Get('index.psp').Header('X-Request-Id')),
    'un identificativo con uno spazio è stato tenuto');
  Browser.WithHeader('X-Request-Id', 'giro-8').Get('rotta.psp');
  Requests := FileText(FData + '/richieste.json');
  Self.Check('--log-config: le richieste in JSON, una riga ciascuna, coi dati e l identificativo');
  Self.Expect(HasMatch(Requests, '"logger":"psp\.access".*"context":\{"request":"giro-7","address":"127\.0\.0\.1","method":"GET","status":"200","millis":"[0-9]*","path":"/index\.psp"\}\}$'),
    'manca la riga di giro-7: ' + ShortText(Requests, 400));
  Self.Expect(HasMatch(Requests, '"request":"giro-8".*"status":"500"'), 'manca la riga di giro-8');
  ServerLog := FileText(FData + '/server.log');
  Self.Check('--log-config: l errore di una pagina su psp.page, con la richiesta a cui è toccato; sotto il livello nulla');
  Self.Expect(HasMatch(ServerLog, '^ERROR psp\.page \[giro-8\] rotta\.psp\(1,[0-9]*\): errore di esecuzione'), 'server.log: ' + ShortText(ServerLog, 300));
  Self.Expect(Pos('INFO', ServerLog) < 0, 'in server.log c è una riga INFO');
  Self.Expect(Pos('rotta', Site.Output()) < 0, 'l errore è anche sull uscita');
  for Turn := 1 to 3 do
    Browser.Get('rotta.psp');
  for Turn := 1 to 16 do
  begin
    Letters := AllFiles(FData + '/posta', '.eml');
    if HasMatch(Letters, '^Subject: \[[0-9] more\] \[prova\] ERROR psp\.page') then
      Break;
    PauseMs(500);
  end;
  Self.Check('appender SMTP: l errore di una pagina arriva per posta con l oggetto dal modello; quelli uguali subito dopo sono contati in un riassunto');
  Self.Expect(HasMatch(Letters, '^Subject: \[prova\] ERROR psp\.page'), 'manca la lettera del primo errore');
  Self.Expect(HasMatch(Letters, '^To: <guardia@example\.com>'), 'manca il destinatario');
  Self.Expect(HasMatch(Letters, '^Subject: \[[0-9] more\] \[prova\] ERROR psp\.page'), 'manca la lettera del riassunto');
  Self.Expect(FilesIn(FData + '/posta').Count <= 3, 'lettere: ' + IntToStr(FilesIn(FData + '/posta').Count));
  for Turn := 1 to 8 do
    Browser.Get('index.psp');
  Self.Check('filePattern: i file messi da parte vanno nella cartella detta, col giorno e il numero; se ne tengono due, e un file estraneo resta');
  Self.ExpectNumber(2, NameCount(FData + '/archivio', '^giri\.[0-9]{4}-[0-9]{2}-[0-9]{2}\.[0-9]+\.log$'), 'file messi da parte');
  Self.Expect(Pos('non è un registro', FileText(FData + '/archivio/giri.appunti.log')) >= 0, 'il file estraneo è stato toccato');
  Self.Expect(FileText(FData + '/giri.log') <> '', 'giri.log è vuoto');
  Self.ExpectNumber(0, NameCount(FData, '^giri\.log\.'), 'file messi da parte accanto a giri.log');
  PutFile(Settings, ReplaceAll(FileText(Settings), 'rootLogger = warn, server' + #10, 'rootLogger = info, server' + #10));
  Self.WaitFile(FData + '/server.log', 'configurazione riletta', 16, 500);
  Self.Check('il file dei registri cambiato viene riletto senza riavviare');
  Self.Expect(HasMatch(FileText(FData + '/server.log'), '^INFO psp\.server \[\] registri: configurazione riletta da '), 'manca la riga della rilettura');
  PutFile(Settings, 'rootLogger = tanto' + #10);
  Self.WaitFile(FData + '/server.log', 'resta in vigore', 16, 500);
  ServerLog := FileText(FData + '/server.log');
  Self.Check('un file dei registri sbagliato: lo si dice, resta la configurazione di prima e il server risponde');
  Self.Expect(HasMatch(ServerLog, '^ERROR psp\.server \[\] --log-config: .*log\.properties, riga 1: not a level: tanto \(resta in vigore la configurazione di prima\)$'),
    'manca la riga del rifiuto: ' + ShortText(ServerLog, 400));
  Self.ExpectNumber(200, Self.Status(Browser, 'index.psp'), 'la pagina dopo');
  Self.ExpectNumber(1, CountIn(ServerLog, 'resta in vigore'), 'righe del rifiuto');
  CommandOutput(['mv', FData + '/richieste.json', FData + '/richieste.json.vecchio'], ExitCode);
  Site.Signal('HUP');
  PauseMs(2500);
  Browser.WithHeader('X-Request-Id', 'dopo-hup').Get('index.psp');
  Self.Check('SIGHUP riapre i file dei registri (logrotate): le righe nuove nel file nuovo, il server resta su');
  Self.Expect(Site.Running(), 'il server si è fermato');
  Self.Expect(Pos('"request":"dopo-hup"', FileText(FData + '/richieste.json')) >= 0, 'la riga nuova non è nel file nuovo');
  Self.Expect(Pos('dopo-hup', FileText(FData + '/richieste.json.vecchio')) < 0, 'la riga nuova è nel file vecchio');
  Self.Check('coi registri da file il server si ferma in ordine (esito 0)');
  Self.ExpectNumber(0, Site.Stop(), 'esito del server');
  Direct := LineCount(FileText(FData + '/richieste.json')) + LineCount(FileText(FData + '/richieste.json.vecchio'));
  Self.Check('appender Async: le richieste passate dalla coda sono tante quante quelle scritte dirette, tutte sul disco all arresto');
  Self.Expect(Direct > 10, 'solo ' + IntToStr(Direct) + ' righe dirette');
  Self.ExpectNumber(Direct, LineCount(FileText(FData + '/dietro.log')), 'righe passate dalla coda');
  Self.Check('filePattern che finisce in .gz: i file messi da parte sono compressi, gzip li legge, e con quello in corso danno tutte le righe');
  Compressed := FData + '/compressi';
  Self.Expect(NameCount(Compressed, '^giri\.[0-9]+\.log\.gz$') >= 2, 'file compressi: ' + Joined(FilesIn(Compressed), ' '));
  Names := FilesIn(Compressed);
  Unpacked := AllFiles(Compressed, '.log') + FileText(FData + '/compresso.log');
  AllSound := True;
  for Index := 0 to Names.Count - 1 do
    if HasMatch(Names[Index], '\.gz$') then
    begin
      CommandOutput(['gzip', '-t', Compressed + '/' + Names[Index]], ExitCode);
      if ExitCode <> 0 then
        AllSound := False;
      Unpacked := Unpacked + CommandOutput(['zcat', Compressed + '/' + Names[Index]], ExitCode);
    end;
  Self.Expect(AllSound, 'gzip non legge uno dei file');
  Self.ExpectNumber(LineCount(FileText(FData + '/dietro.log')), LineCount(Unpacked), 'righe nei file compressi e in quello in corso');
end;

{ Avvii che il server rifiuta per come sono chiesti i registri (il file è rimasto quello sbagliato). }
procedure TServerLiveTests.LogStartRefusals(const Pages: string);
var
  Settings: string;
  ExitCode: Int;
begin
  Settings := FData + '/log.properties';
  Self.Check('un file dei registri sbagliato ferma l avvio: file, riga e motivo (esito 2)');
  Self.ExpectNumber(2, Self.Refused(['--root=' + Pages, '--log-config=' + Settings]), 'esito del server');
  Self.Expect(HasMatch(FWritten, '^pspd: --log-config: .*log\.properties, riga 1: not a level: tanto$'), 'il server ha scritto "' + FWritten + '"');
  Self.Check('--log-config non sta insieme a --log; --log-level vuole un livello');
  Self.ExpectNumber(2, Self.Refused(['--root=' + Pages, '--log-config=' + Settings, '--log=' + FData + '/altro.txt']), 'esito del server');
  Self.Expect(HasMatch(FWritten, '^pspd: --log-config non sta insieme a --log'), 'il server ha scritto "' + FWritten + '"');
  ExitCode := Self.Refused(['--root=' + Pages, '--log-level=tanto']);
  Self.Expect(ExitCode <> 0, '--log-level=tanto: esito 0');
  Self.Expect(HasMatch(FWritten, '^pspd: --log-level: atteso trace, debug'), 'il server ha scritto "' + FWritten + '"');
  PutFile(FData + '/posta.properties', 'appender.mail.type = SMTP' + #10 + 'appender.mail.to = guardia@example.com' + #10 + 'rootLogger = warn, mail' + #10);
  Self.Check('un appender SMTP senza la posta del server ferma l avvio (esito 2)');
  Self.ExpectNumber(2, Self.Refused(['--root=' + Pages, '--log-config=' + FData + '/posta.properties']), 'esito del server');
  Self.Expect(HasMatch(FWritten, '^pspd: --log-config: l.appender SMTP mail vuole la posta del server: mancano --mail e --mail-from$'), 'il server ha scritto "' + FWritten + '"');
end;

(* Appender Database: le righe in una tabella di una base di --db; la tabella è del sito (una migrazione). *)
procedure TServerLiveTests.DatabaseAppender(const Pages: string);
var
  Site: TTestSite;
  Browser: TTestBrowser;
  Settings, Base, FirstRefusal: string;
  FirstExit, SecondExit, Turn: Int;
begin
  Settings := FData + '/base.properties';
  Base := FData + '/logs.sqlite';
  PutFile(Settings, ''
    + 'appender.rows.type = Database' + #10
    + 'appender.rows.connection = logs' + #10
    + 'appender.rows.tableName = app_logs' + #10
    + 'appender.rows.columnMapping.1.name = logged_at' + #10
    + 'appender.rows.columnMapping.1.isEventTimestamp = true' + #10
    + 'appender.rows.columnMapping.2.name = request' + #10
    + 'appender.rows.columnMapping.2.pattern = %X{request}' + #10
    + 'appender.rows.columnMapping.2.nullIfEmpty = true' + #10
    + 'appender.rows.columnMapping.3.name = message' + #10
    + 'appender.rows.columnMapping.3.pattern = %m' + #10
    + 'appender.rows.bufferSize = 4' + #10
    + 'appender.queue.type = Async' + #10
    + 'appender.queue.appenderRef.a.ref = rows' + #10
    + 'rootLogger = warn, queue' + #10
    + 'logger.requests.name = psp.access' + #10
    + 'logger.requests.level = info' + #10);
  FirstExit := Self.Refused(['--root=' + Pages, '--log-config=' + Settings]);
  FirstRefusal := FWritten;
  SecondExit := Self.Refused(['--root=' + Pages, '--db=logs=' + Base, '--log-config=' + Settings]);
  Self.Check('un appender Database ferma l avvio se la sua base non è fra quelle di --db, o se la tabella non c è: non la crea lui (esito 2)');
  Self.ExpectNumber(2, FirstExit, 'esito senza la base');
  Self.Expect(HasMatch(FirstRefusal, '^pspd: --log-config: l.appender Database rows scrive nella base «logs», che non è fra quelle di --db$'), 'senza la base il server ha scritto "' + FirstRefusal + '"');
  Self.ExpectNumber(2, SecondExit, 'esito senza la tabella');
  Self.Expect(HasMatch(FWritten, '^pspd: --log-config: l.appender Database rows: la tabella app_logs della base «logs» non si legge con le colonne logged_at, request, message \(.*La tabella la dichiara il sito, con una migrazione'),
    'senza la tabella il server ha scritto "' + FWritten + '"');
  ForceDirectories(FData + '/schema');
  PutFile(FData + '/schema/001_app_logs.sql', 'create table app_logs (id integer primary key, logged_at text, request text, message text);' + #10);
  Site := Self.Server(Pages, ['--db=logs=' + Base, '--migrations=logs=' + FData + '/schema', '--log-config=' + Settings]);
  Self.StartSite(Site, '/non-esiste');
  Browser := Self.NewBrowser(Site);
  for Turn := 1 to 6 do
    Browser.WithHeader('X-Request-Id', 'riga-' + IntToStr(Turn)).Get('non-esiste-' + IntToStr(Turn));
  Site.Stop();
  Self.Check('appender Database: le richieste sono righe della tabella, a gruppi, con l identificativo e il momento; all arresto quelle che aspettavano sono scritte');
  Self.ExpectNumber(6, Self.Found('logs', Base, 'select count(*) as found from app_logs where request like :first and message like :second', 'riga-%', '%/non-esiste-%'),
    'righe delle sei richieste');
  Self.Expect(Self.Found('logs', Base, 'select count(*) as found from app_logs where logged_at like :first', '20%', '') >= 6, 'righe col momento');
end;

{ La coda all'arresto (dietro c'è una FIFO che nessuno legge per tre secondi, e SIGTERM arriva prima)
  e un disco pieno (le pagine vanno, e il server dice che le righe non si scrivono). }
procedure TServerLiveTests.SlowAndFullDisks(const Pages: string);
var
  Site, Reader: TTestSite;
  Browser: TTestBrowser;
  Pipe: string;
  ExitCode, StopCode, Full: Int;
begin
  Pipe := FData + '/lento.fifo';
  CommandOutput(['mkfifo', Pipe], ExitCode);
  Reader := Self.Python(['-c', 'import sys, time' + #10
    + 'with open(sys.argv[1], "rb") as tubo, open(sys.argv[2], "wb") as copia:' + #10
    + '    time.sleep(3)' + #10
    + '    copia.write(tubo.read())' + #10, Pipe, FData + '/letto.txt']);
  Reader.Start();
  PutFile(FData + '/lento.properties', 'appender.slow.type = File' + #10 + 'appender.slow.fileName = ' + Pipe + #10
    + 'appender.slow.layout.pattern = %m ' + Repeated('x', 150) + '%n' + #10
    + 'appender.q.type = Async' + #10 + 'appender.q.appenderRef.a.ref = slow' + #10 + 'rootLogger = info, q' + #10);
  Site := Self.Server(Pages, ['--log-config=' + FData + '/lento.properties']);
  Self.StartSite(Site, '/index.psp');
  Browser := Self.NewBrowser(Site);
  Self.Many(Browser, 'index.psp', 800);
  StopCode := Site.Stop();
  Reader.WaitExit(10000);
  Reader.Stop();
  Self.Check('appender Async: SIGTERM con la coda piena e il disco fermo: l arresto aspetta e scrive tutte le righe (esito 0)');
  Self.ExpectNumber(0, StopCode, 'esito del server');
  Self.Expect(LineCount(FileText(FData + '/letto.txt')) >= 801, 'righe arrivate: ' + IntToStr(LineCount(FileText(FData + '/letto.txt'))));
  PutFile(FData + '/pieno.properties', 'appender.full.type = File' + #10 + 'appender.full.fileName = /dev/full' + #10 + 'rootLogger = info, full' + #10);
  Site := Self.Server(Pages, ['--log-config=' + FData + '/pieno.properties']);
  Self.StartSite(Site, '/index.psp');
  Full := Self.Status(Self.NewBrowser(Site), 'index.psp');
  Self.WaitWritten(Site, 'non è riuscito', 14, 500);
  Site.Stop();
  Self.Check('un appender che non riesce a scrivere (disco pieno) non ferma le pagine, e il server lo dice sull uscita degli errori');
  Self.ExpectNumber(200, Full, 'la pagina col disco pieno');
  Self.Expect(HasMatch(Site.Output(), '^registri: l.appender full non è riuscito a scrivere [0-9]* eventi'), 'il server ha scritto "' + ShortText(Site.Output(), 300) + '"');
end;

{ Appender Socket e Syslog: le righe a un raccoglitore in rete, in TCP e in UDP; il raccoglitore si
  ferma e riparte. }
procedure TServerLiveTests.NetworkAppenders(const Pages: string);
var
  Site, Collector: TTestSite;
  Browser: TTestBrowser;
  Port, Turn, Before, Without: Int;
  Collected, Tcp, Udp, Written: string;
begin
  Port := FreePort();
  Collected := FData + '/raccolta';
  Collector := Self.Python([FTools + '/ascolta.py', IntToStr(Port), Collected]);
  Collector.Start();
  for Turn := 1 to 10 do
    if not FileExists(Collected + '.pronto') then
      PauseMs(300);
  PutFile(FData + '/rete.properties', ''
    + 'appender.tcp.type = Socket' + #10
    + 'appender.tcp.host = 127.0.0.1' + #10
    + 'appender.tcp.port = ' + IntToStr(Port) + #10
    + 'appender.tcp.reconnectionDelayMillis = 300' + #10
    + 'appender.tcp.layout.type = JsonLayout' + #10
    + 'appender.udp.type = Socket' + #10
    + 'appender.udp.host = localhost' + #10
    + 'appender.udp.port = ' + IntToStr(Port) + #10
    + 'appender.udp.protocol = UDP' + #10
    + 'appender.udp.layout.pattern = %c %m%n' + #10
    + 'appender.sys.type = Syslog' + #10
    + 'appender.sys.host = 127.0.0.1' + #10
    + 'appender.sys.port = ' + IntToStr(Port) + #10
    + 'appender.sys.protocol = UDP' + #10
    + 'appender.sys.facility = LOCAL3' + #10
    + 'appender.sys.appName = pspd' + #10
    + 'appender.sys.newLine = true' + #10
    + 'appender.queue.type = Async' + #10
    + 'appender.queue.appenderRef.a.ref = tcp' + #10
    + 'appender.queue.appenderRef.b.ref = udp' + #10
    + 'appender.queue.appenderRef.c.ref = sys' + #10
    + 'appender.direct.type = Socket' + #10
    + 'appender.direct.host = 127.0.0.1' + #10
    + 'appender.direct.port = ' + IntToStr(Port) + #10
    + 'appender.direct.filter.threshold.level = fatal' + #10
    + 'rootLogger = info, queue, direct' + #10);
  Site := Self.Server(Pages, ['--log-config=' + FData + '/rete.properties']);
  Self.StartSite(Site, '/index.psp');
  Browser := Self.NewBrowser(Site);
  Self.Many(Browser, 'index.psp', 50);
  for Turn := 1 to 10 do
    if LineCount(FileText(Collected + '.tcp')) < 51 then
      PauseMs(300);
  Tcp := FileText(Collected + '.tcp');
  Udp := FileText(Collected + '.udp');
  Self.Check('appender Socket: le righe arrivano a un raccoglitore in rete, in TCP (JSON, una per riga) e in UDP');
  Self.Expect(MatchCount(Tcp, '^\{.*"logger":"psp\.access".*"path":"/index\.psp"\}\}$') >= 51, 'righe in TCP: ' + IntToStr(MatchCount(Tcp, '^\{.*"logger":"psp\.access".*"path":"/index\.psp"\}\}$')));
  Self.Expect(HasMatch(Udp, '^psp\.access '), 'nessuna riga in UDP');
  Self.Check('appender Syslog: un messaggio RFC 5424 per richiesta, con priorità, macchina, programma, processo e il contesto come dati strutturati');
  Self.Expect(HasMatch(Udp, '^<158>1 [0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9:.]+[+-][0-9]{2}:[0-9]{2} [^ ]+ pspd [0-9]+ - \[mdc@32473 logger="psp\.access" request="[^"]+" address="127\.0\.0\.1" method="GET" status="200" millis="[0-9]+" path="/index\.psp"\] '),
    'nessun messaggio syslog come atteso: ' + ShortText(Udp, 400));
  Written := Site.Output();
  Self.Check('appender Socket senza una coda davanti: il server avvisa che le pagine aspetterebbero con lui');
  Self.Expect(HasMatch(Written, '^registri: l.appender direct scrive in rete senza una coda davanti'), 'manca l avviso: ' + ShortText(Written, 300));
  Self.Expect(Pos('appender tcp scrive in rete', Written) < 0, 'avviso anche per l appender dietro la coda');
  Collector.Stop();
  Before := LineCount(FileText(Collected + '.tcp'));
  Self.Many(Browser, 'index.psp', 5);
  Without := Self.Status(Browser, 'index.psp');
  Self.WaitWritten(Site, 'appender tcp non è riuscito', 16, 500);
  DeleteTree(Collected + '.pronto');
  Collector := Self.Python([FTools + '/ascolta.py', IntToStr(Port), Collected]);
  Collector.Start();
  for Turn := 1 to 10 do
    if not FileExists(Collected + '.pronto') then
      PauseMs(300);
  PauseMs(500);
  for Turn := 1 to 5 do
    Browser.WithHeader('X-Request-Id', 'dopo-il-fermo').Get('index.psp?' + IntToStr(Turn));
  Self.WaitFile(Collected + '.tcp', 'dopo-il-fermo', 10, 300);
  PauseMs(300);
  Tcp := FileText(Collected + '.tcp');
  Self.Check('appender Socket: col raccoglitore fermo le pagine vanno e il server dice che le righe non partono; quando riparte, le righe arrivano di nuovo');
  Self.ExpectNumber(200, Without, 'la pagina col raccoglitore fermo');
  Self.Expect(HasMatch(Site.Output(), '^registri: l.appender tcp non è riuscito a scrivere [0-9]* eventi'), 'il server non dice che le righe non partono');
  Self.ExpectNumber(5, MatchCount(Tcp, '^.*dopo-il-fermo.*$'), 'righe arrivate dopo il fermo');
  Self.Expect(LineCount(Tcp) >= Before + 5, 'righe in tutto: ' + IntToStr(LineCount(Tcp)) + ', prima ' + IntToStr(Before));
  Site.Stop();
  Collector.Stop();
end;

{ TLS verso il raccoglitore: uno fermo a TLS 1.2, col certificato di prova di logkit. }
procedure TServerLiveTests.TlsAppender(const Pages: string);
var
  Site, Collector: TTestSite;
  Browser: TTestBrowser;
  Port, Turn: Int;
  Collected, Certificates, Written, Arrived: string;
begin
  Port := FreePort();
  Collected := FData + '/tls';
  Certificates := Self.LibraryFolder('LOGKIT_SRC', 'logkit') + '/src/test/tls';
  Collector := Self.Python([FTools + '/ascolta.py', IntToStr(Port), Collected, Certificates + '/server.pem', Certificates + '/server.key', 'tls1.2']);
  Collector.Start();
  for Turn := 1 to 10 do
    if not FileExists(Collected + '.pronto') then
      PauseMs(300);
  PutFile(FData + '/tls.properties', ''
    + 'appender.secure.type = Socket' + #10
    + 'appender.secure.host = localhost' + #10
    + 'appender.secure.port = ' + IntToStr(Port) + #10
    + 'appender.secure.protocol = SSL' + #10
    + 'appender.secure.ssl.trustStore.location = ' + Certificates + '/ca.pem' + #10
    + 'appender.secure.layout.pattern = %c %m%n' + #10
    + 'appender.wary.type = Socket' + #10
    + 'appender.wary.host = localhost' + #10
    + 'appender.wary.port = ' + IntToStr(Port) + #10
    + 'appender.wary.protocol = SSL' + #10
    + 'appender.wary.layout.pattern = non deve arrivare %m%n' + #10
    + 'appender.queue.type = Async' + #10
    + 'appender.queue.appenderRef.a.ref = secure' + #10
    + 'appender.queue.appenderRef.b.ref = wary' + #10
    + 'rootLogger = info, queue' + #10);
  Site := Self.Server(Pages, ['--log-config=' + FData + '/tls.properties']);
  Self.StartSite(Site, '/index.psp');
  Browser := Self.NewBrowser(Site);
  Self.Many(Browser, 'index.psp', 5);
  for Turn := 1 to 24 do
    if (Pos('appender wary non è riuscito', Site.Output()) < 0) or (MatchCount(FileText(Collected + '.tcp'), '^psp\.access ') < 6) then
      PauseMs(500);
  Written := Site.Output();
  Arrived := FileText(Collected + '.tcp');
  Self.Check('appender Socket con TLS: le righe arrivano cifrate a un raccoglitore fermo a TLS 1.2, col certificato di chi lo ha firmato');
  Self.Expect(MatchCount(Arrived, '^psp\.access ') >= 6, 'righe arrivate: ' + IntToStr(MatchCount(Arrived, '^psp\.access ')) + '; il server ha scritto "' + ShortText(Written, 600) + '"');
  Self.Check('appender Socket con TLS: senza il certificato di chi ha firmato quello del raccoglitore nulla parte, e il server dice perché');
  Self.Expect(HasMatch(Written, '^registri: l.appender wary non è riuscito a scrivere [0-9]* eventi \(.*\): ..*'), 'il server ha scritto "' + ShortText(Written, 600) + '"');
  Self.Expect(Pos('non deve arrivare', Arrived) < 0, 'sono arrivate righe dall appender senza certificato');
  Self.Expect(Pos('appender secure non è riuscito', Written) < 0, 'anche l appender col certificato non è riuscito');
  Site.Stop();
  Collector.Stop();
  PutFile(FData + '/tls-diretto.properties', 'appender.secure.type = Socket' + #10 + 'appender.secure.host = localhost' + #10
    + 'appender.secure.port = ' + IntToStr(Port) + #10 + 'appender.secure.protocol = SSL' + #10 + 'rootLogger = info, secure' + #10);
  Self.Check('un appender TLS senza una coda davanti ferma l avvio (esito 2)');
  Self.ExpectNumber(2, Self.Refused(['--root=' + Pages, '--log-config=' + FData + '/tls-diretto.properties']), 'esito del server');
  Self.Expect(HasMatch(FWritten, '^pspd: --log-config: l.appender secure usa TLS e va messo dietro un appender Async'), 'il server ha scritto "' + FWritten + '"');
end;

{ HTTP verso il raccoglitore: le righe a gruppi, un raccoglitore che rifiuta. }
procedure TServerLiveTests.HttpAppender(const Pages: string);
var
  Site, Collector: TTestSite;
  Browser: TTestBrowser;
  Port, Turn, Refusing: Int;
  Collected, Bodies, Requests: string;
begin
  Port := FreePort();
  Collected := FData + '/web';
  Collector := Self.Python([FTools + '/raccogli_http.py', IntToStr(Port), Collected]);
  Collector.Start();
  for Turn := 1 to 10 do
    if not FileExists(Collected + '.pronto') then
      PauseMs(300);
  PutFile(FData + '/http.properties', ''
    + 'appender.web.type = Http' + #10
    + 'appender.web.url = http://127.0.0.1:' + IntToStr(Port) + '/registri?fonte=pspd' + #10
    + 'appender.web.layout.type = JsonLayout' + #10
    + 'appender.web.headers.Authorization = Bearer di-prova' + #10
    + 'appender.web.batchSize = 20' + #10
    + 'appender.web.batchMillis = 300' + #10
    + 'appender.queue.type = Async' + #10
    + 'appender.queue.appenderRef.a.ref = web' + #10
    + 'rootLogger = info, queue' + #10);
  Site := Self.Server(Pages, ['--log-config=' + FData + '/http.properties']);
  Self.StartSite(Site, '/index.psp');
  Browser := Self.NewBrowser(Site);
  Self.Many(Browser, 'index.psp', 60);
  for Turn := 1 to 12 do
    if CountIn(FileText(Collected + '.corpi'), '"logger":"psp.access"') < 61 then
      PauseMs(300);
  Bodies := FileText(Collected + '.corpi');
  Requests := FileText(Collected + '.richieste');
  Self.Check('appender Http: le righe arrivano a un raccoglitore HTTP, in JSON una per riga, con l intestazione chiesta');
  Self.Expect(MatchCount(Bodies, '^\{.*"logger":"psp\.access".*"path":"/index\.psp"\}\}$') >= 61, 'righe arrivate: ' + IntToStr(MatchCount(Bodies, '^\{.*"logger":"psp\.access".*"path":"/index\.psp"\}\}$')));
  Self.ExpectNumber(LineCount(Requests), MatchCount(Requests, '^POST /registri\?fonte=pspd tipo=application/x-ndjson autorizzazione=Bearer di-prova righe=[0-9]* stato=200$'),
    'richieste come attese');
  Self.Check('appender Http: le righe partono a gruppi (meno richieste che righe), e l ultima non aspetta le altre per sempre');
  Self.Expect(LineCount(Requests) <= 30, 'richieste: ' + IntToStr(LineCount(Requests)));
  Self.Expect(Pos(' righe=20 ', Requests) >= 0, 'nessuna richiesta di venti righe');
  PutFile(Collected + '.stato', '503' + #10);
  Refusing := Self.Status(Browser, 'index.psp');
  Self.Many(Browser, 'index.psp', 5);
  Self.WaitWritten(Site, 'appender web non è riuscito', 16, 500);
  Self.Check('appender Http: un raccoglitore che risponde 503 non ferma le pagine, e il server dice quante righe non sono state prese e perché');
  Self.ExpectNumber(200, Refusing, 'la pagina col raccoglitore che rifiuta');
  Self.Expect(HasMatch(Site.Output(), '^registri: l.appender web non è riuscito a scrivere [0-9]* eventi \(.*\): HTTP 503$'), 'il server ha scritto "' + ShortText(Site.Output(), 400) + '"');
  Site.Stop();
  Collector.Stop();
end;

procedure TServerLiveTests.LogFiles;
var
  Site: TTestSite;
  Pages, Written: string;
begin
  Self.Places();
  FData := Self.NewFolder('registri');
  Pages := Self.SlowSite();
  Self.LogConfiguration(Pages);
  Self.LogStartRefusals(Pages);
  Self.DatabaseAppender(Pages);
  Self.SlowAndFullDisks(Pages);
  Self.NetworkAppenders(Pages);
  Self.TlsAppender(Pages);
  Self.HttpAppender(Pages);
  Site := Self.Server(Pages, ['--log-level=error']);
  Self.StartSite(Site, '/index.psp');
  Self.NewBrowser(Site).Get('rotta.psp');
  Written := Site.Output();
  Self.Check('senza file dei registri tutto va sull uscita, com era: con --log-level=error solo l errore della pagina');
  Self.ExpectNumber(1, LineCount(Written), 'righe sull uscita');
  Self.Expect(HasMatch(Written, '^rotta\.psp\(1,[0-9]*\): errore di esecuzione'), 'il server ha scritto "' + ShortText(Written, 300) + '"');
  Site.Stop();
  Self.Done();
end;

{ Tempo massimo delle connessioni: con --read-timeout=1 chi tace per un secondo viene chiuso. }
procedure TServerLiveTests.ReadTimeout;
var
  Site: TTestSite;
  Pages, Written: string;
  ExitCode: Int;
begin
  Self.Places();
  FData := Self.NewFolder('silenzio');
  Pages := Self.SlowSite();
  Site := Self.Server(Pages, ['--quiet', '--read-timeout=1']);
  Self.StartSite(Site, '/index.psp');
  Written := CommandOutput(['python3', FTools + '/silenzio.py', IntToStr(Site.Port), '1'], ExitCode);
  Self.Reported(Written, ExitCode);
  Self.Check('dopo le connessioni chiuse per silenzio il server risponde ancora');
  Self.ExpectNumber(200, Self.Status(Self.NewBrowser(Site), 'index.psp'), 'la pagina dopo');
  Site.Stop();
  Self.Check('--read-timeout che non è un numero: il server non parte, esito 2');
  Self.ExpectNumber(2, Self.Refused(['--root=' + Pages, '--quiet', '--read-timeout=mai']), 'esito del server');
  Self.Done();
end;

{ Stato di salute: con --status-port una seconda porta, solo per chi sorveglia il servizio, risponde
  a /live (il programma c'è) e a /ready (può servire: i controlli, uno per uno). }
procedure TServerLiveTests.HealthAndStatus;
var
  Site, Other: TTestSite;
  Status: TTestBrowser;
  StatusPort, ExitCode: Int;
  Folder, Pages: string;
  Kept: TTestConnection;
  Answer: TTestResponse;
  Slow: TSlowRequest;
  Running: TLoadRun;
begin
  Self.Places();
  FData := Self.NewFolder('salute');
  Folder := FData + '/base';
  ForceDirectories(Folder);
  StatusPort := FreePort();
  Site := Self.Server(FRepository + '/www', ['--quiet', '--status-port=' + IntToStr(StatusPort), '--db=main=' + Folder + '/main.sqlite']);
  Self.StartSite(Site, '/index.psp');
  Status := TTestBrowser.Create(StatusPort, Self.Log());
  Self.Check('stato di salute (--status-port): /live e /ready rispondono sulla porta a parte, e la porta del sito non li conosce');
  Status.Get('live').ExpectStatus(200).ExpectBody('{"status":"ok"}').ExpectHeader('Cache-Control', 'no-store');
  Status.Get('ready').ExpectStatus(200)
    .ExpectBody('{"status":"ok","checks":[{"name":"server","status":"ok"},{"name":"db:main","status":"ok"}]}');
  Status.Get('index.psp').ExpectStatus(404);
  Status.Send('POST', 'ready', '', '').ExpectStatus(405).ExpectHeader('Allow', 'GET, HEAD');
  Self.NewBrowser(Site).Get('ready').ExpectStatus(404);
  Self.NewBrowser(Site).Get('live').ExpectStatus(404);
  Self.NewBrowser(Site).Get('index.psp').ExpectStatus(200);
  Self.Check('misure (/metrics sulla porta dello stato): le richieste del sito contate per classe e a fasce di durata, nel formato di Prometheus');
  Answer := Status.Get('metrics');
  Answer.ExpectStatus(200).ExpectHeader('Content-Type', 'text/plain; version=0.0.4')
    .ExpectText('# TYPE psp_requests_total counter' + #10).ExpectText('psp_requests_total{class="4xx"} 2' + #10)
    .ExpectText('psp_requests_total{class="5xx"} 0' + #10).ExpectText('# TYPE psp_request_duration_seconds histogram' + #10)
    .ExpectText('psp_db_connections_in_use{db="main"} 0' + #10).ExpectText('psp_stopping 0' + #10)
    .ExpectText('psp_requests_in_flight 0' + #10);
  Self.Expect(HasMatch(Answer.Body, 'psp_requests_total\{class="2xx"\} [1-9][0-9]*'), 'nessuna richiesta riuscita contata');
  Self.Expect(HasMatch(Answer.Body, 'psp_memory_resident_bytes [1-9][0-9]{6,}'), 'manca la memoria del processo');
  Self.ExpectEquals(TextBetween(Answer.Body, 'psp_request_duration_seconds_bucket{le="+Inf"} ', #10),
    TextBetween(Answer.Body, 'psp_request_duration_seconds_count ', #10), 'l ultima fascia e il conto delle durate');
  Self.NewBrowser(Site).Get('metrics').ExpectStatus(404);
  Self.Check('--status-port: la porta del sito (esito 2) o una porta occupata (esito 1) fermano l avvio');
  Other := Self.Server(FRepository + '/www', ['--quiet']);
  Other.Option('--status-port=' + IntToStr(Other.Port));
  Other.Start();
  Self.ExpectNumber(2, Other.WaitExit(20000), 'esito con la porta del sito');
  Self.Expect(Pos('--status-port', Other.Output()) >= 0, 'il motivo non nomina --status-port: ' + Other.Output());
  Other.Stop();
  Other := Self.Server(FRepository + '/www', ['--quiet', '--status-port=' + IntToStr(Site.Port)]);
  Other.Start();
  Self.ExpectNumber(1, Other.WaitExit(20000), 'esito con una porta occupata');
  Self.Expect(Pos('--status-port', Other.Output()) >= 0, 'il motivo non nomina --status-port: ' + Other.Output());
  Other.Stop();
  Site.Stop();
  Self.Check('stato di salute: una base che non si apre porta /ready a 503 e dice quale; /live resta 200');
  StatusPort := FreePort();
  Site := Self.Server(FRepository + '/www', ['--quiet', '--status-port=' + IntToStr(StatusPort), '--db=main=' + Folder + '/main.sqlite']);
  Self.StartSite(Site, '/index.psp');
  CommandOutput(['rm', '-r', Folder], ExitCode);
  Self.ExpectNumber(0, ExitCode, 'la cartella della base tolta');
  Status := TTestBrowser.Create(StatusPort, Self.Log());
  Status.Get('ready').ExpectStatus(503)
    .ExpectText('{"status":"fail","checks":[{"name":"server","status":"ok"},{"name":"db:main","status":"fail","problem":"');
  Status.Get('live').ExpectStatus(200);
  Self.NewBrowser(Site).Get('index.psp').ExpectStatus(200);
  Site.Stop();
  Self.Check('--stop-delay: dopo SIGTERM il sito serve ancora (chiudendo ogni connessione) e /ready dice 503, arresto in corso; poi esce con 0');
  Pages := Self.SlowSite();
  StatusPort := FreePort();
  Site := Self.Server(Pages, ['--quiet', '--status-port=' + IntToStr(StatusPort), '--stop-delay=2']);
  Self.StartSite(Site, '/index.psp');
  Status := TTestBrowser.Create(StatusPort, Self.Log());
  Status.Get('ready').ExpectStatus(200);
  Site.Signal('TERM');
  PauseMs(300);
  Status.Get('ready').ExpectStatus(503)
    .ExpectBody('{"status":"fail","checks":[{"name":"server","status":"fail","problem":"arresto in corso"}]}');
  Status.Get('live').ExpectStatus(200);
  Self.NewBrowser(Site).Get('index.psp').ExpectStatus(200).ExpectHeader('Connection', 'close');
  PauseMs(700);
  Self.NewBrowser(Site).Get('index.psp').ExpectStatus(200);
  ExitCode := Site.WaitExit(15000);
  if ExitCode < 0 then
    Site.Signal('KILL');
  Self.ExpectNumber(0, ExitCode, 'esito del server');
  Site.Stop();
  Self.Check('arresto: mentre le richieste in corso finiscono, una nuova su una connessione già aperta riceve 503 con Retry-After');
  Site := Self.Server(Pages, ['--quiet']);
  Self.StartSite(Site, '/index.psp');
  Kept := TTestConnection.Create(Site.Port);
  Self.Expect(Kept.Connected(), 'la connessione tenuta aperta non si è aperta');
  Slow := TSlowRequest.Create(Site.Port, 1, nil);
  Slow.Path := 'lenta.psp';
  Running := StartParallel(Slow, 1, 1);
  PauseMs(300);
  Site.Signal('TERM');
  PauseMs(200);
  Answer := Kept.Ask('GET /index.psp HTTP/1.1' + Line + 'Host: 127.0.0.1' + Line + Line, 3000);
  Kept.Close();
  Self.ExpectNumber(503, Answer.Status, 'stato della richiesta arrivata durante l arresto');
  Self.ExpectEquals('5', Answer.Header('Retry-After'), 'Retry-After');
  Self.ExpectEquals('close', Answer.Header('Connection'), 'Connection');
  ExitCode := Site.WaitExit(15000);
  if ExitCode < 0 then
    Site.Signal('KILL');
  Running.Wait();
  Self.ExpectNumber(0, ExitCode, 'esito del server');
  Self.Expect(HasMatch(Slow.Seen[0], '^fine [0-9]'), 'la richiesta lenta ha avuto "' + ShortText(Slow.Seen[0], 100) + '"');
  Site.Stop();
  Self.Check('--stop-delay che non è un numero di secondi fra 0 e 300: il server non parte, esito 2');
  Self.ExpectNumber(2, Self.Refused(['--root=' + Pages, '--quiet', '--stop-delay=301']), 'esito del server');
  Self.Done();
end;

{ Quanti testi diversi ci sono nell'elenco. }
function DistinctCount(Items: TList<string>): Int;
var
  Index, Earlier: Int;
  SeenBefore: Boolean;
begin
  Result := 0;
  for Index := 0 to Items.Count - 1 do
  begin
    SeenBefore := False;
    for Earlier := 0 to Index - 1 do
      if Items[Earlier] = Items[Index] then
        SeenBefore := True;
    if not SeenBefore then
      Result := Result + 1;
  end;
end;

{ Riduzione delle immagini (libgd): un server sulle pagine di confronto, molte riduzioni insieme, e la
  memoria che non cresce (ogni richiesta a immagini.psp riduce sei volte). }
procedure TServerLiveTests.ResizedImages;
var
  Site: TTestSite;
  Browser: TTestBrowser;
  Photo, Reduced: string;
  Answer: TTestResponse;
  Turns: TReductions;
  Before, After: Int;
begin
  Self.Places();
  FData := Self.NewFolder('immagini');
  Reduced := FData + '/ridotte';
  ForceDirectories(Reduced);
  Photo := FileText(FRepository + '/tests/immagini/girata.jpg');
  Site := Self.Server(FRepository + '/tests/pagine', ['--dev', '--quiet', '--uploads=' + Reduced]);
  Self.StartSite(Site, '/stile.css');
  Browser := Self.NewBrowser(Site);
  Self.Check('immagine ridotta e tagliata: misure giuste, girata secondo la fotocamera');
  Answer := Browser.UploadFile('immagini.psp?base=una&larga=200&alta=200', 'foto', 'girata.jpg', 'image/jpeg', Photo);
  Self.Expect(HasLine(Answer.Body, 'una-r.jpg: si [image/jpeg] 133x200'), 'la ridotta: ' + ShortText(Answer.Body, 300));
  Self.Expect(HasLine(Answer.Body, 'una-t.png: si [image/png] 200x200'), 'la tagliata: ' + ShortText(Answer.Body, 300));
  Self.ExpectEquals('640', Permissions(Reduced + '/una-r.jpg'), 'permessi del file ridotto');
  Self.Check('ciò che non è un immagine intera: no, e nessun file');
  Answer := Browser.UploadFile('immagini.psp?base=tronca&larga=50&alta=50', 'foto', 'tronca.jpg', 'image/jpeg', Copy(Photo, 0, 2000));
  Self.Expect(HasLine(Answer.Body, 'tronca-r.jpg: no'), 'la pagina ha risposto: ' + ShortText(Answer.Body, 300));
  Self.Expect(not FileExists(Reduced + '/tronca-r.jpg') and not FileExists(Reduced + '/tronca-t.png'), 'un file è stato scritto');
  if Site.MemoryKb() >= 0 then
  begin
    { il riscaldamento è lungo: la memoria sale finché ogni thread del server ha fatto la sua prima
      riduzione (misurato: ferma a 29 MB da 500 a 4000 richieste), poi non deve più crescere }
    Turns := TReductions.Create(Site.Port, 500, nil);
    Turns.Photo := Photo;
    RunParallel(Turns, 500, 4);
    Before := Site.MemoryKb();
    Turns := TReductions.Create(Site.Port, 300, nil);
    Turns.Photo := Photo;
    Turns.First := 501;
    RunParallel(Turns, 300, 4);
    After := Site.MemoryKb();
    Self.Check('memoria dopo altre 1800 riduzioni, quattro alla volta: non cresce (da ' + IntToStr(Before) + ' a ' + IntToStr(After) + ' kB)');
    Self.Expect(After - Before < 3000, 'la memoria è cresciuta di ' + IntToStr(After - Before) + ' kB');
    Self.ExpectNumber(300, Turns.SeenTimes('200'), 'riduzioni riuscite');
    Self.ExpectNumber(800, NameCount(Reduced, '^giro.*-t\.png$'), 'immagini tagliate sul disco');
    Self.Expect(Site.Running(), 'il server si è fermato');
  end;
  Site.Stop();
  Self.Done();
end;

{ Classi dichiarate nelle pagine (tests/pagine-classi): oggetti, errori con la loro riga, e la memoria
  che non cresce anche se ogni richiesta lascia mille oggetti che si tengono a due a due. }
procedure TServerLiveTests.ClassesInPages;
var
  Site: TTestSite;
  Browser, Keeper, Other: TTestBrowser;
  Page: string;
  Options: TList<string>;
  Port, Before, After: Int;
  Turns: TRounds;
begin
  Self.Places();
  FData := Self.NewFolder('classi');
  Site := Self.Server(FRepository + '/tests/pagine-classi', ['--dev', '--quiet', '--sessions=' + FData + '/classi-sessioni.dat']);
  Self.StartSite(Site, '/classi.psp');
  Port := Site.Port;
  Browser := Self.NewBrowser(Site);
  Keeper := Self.NewBrowser(Site);
  Self.Check('classi nella pagina: costruttore, metodi, oggetti in un array, lo stesso oggetto da due variabili');
  Page := Browser.Get('classi.psp?cliente=Ada&latte=2').Body;
  Self.Expect(HasLine(Page, 'cliente Ada'), 'manca «cliente Ada»');
  Self.Expect(HasLine(Page, '4 x pane = 10.00'), 'manca «4 x pane = 10.00»');
  Self.Expect(HasLine(Page, '2 x latte = 2.40'), 'manca «2 x latte = 2.40»');
  Self.Expect(HasLine(Page, 'pezzi 6 totale 12.40'), 'manca «pezzi 6 totale 12.40»');
  Self.Expect(HasLine(Page, 'stesso oggetto True, anello 500, vuoto False'), 'manca «stesso oggetto True, anello 500, vuoto False»');
  Self.Check('un oggetto mai creato: 500 con la riga della pagina, e il server continua');
  Self.Expect(HasMatch(Browser.Get('errore-nil.psp').Body, 'errore-nil\.psp\(2,4\): errore di esecuzione: l.*oggetto è nil: va creato con tconto\.Create'), 'manca l errore atteso');
  Self.ExpectNumber(200, Self.Status(Browser, 'classi.psp'), 'la pagina dopo');
  Self.Check('un membro che la classe non ha: errore di compilazione con riga e colonna');
  Browser.Get('errore-classe.psp').ExpectText('errore-classe.psp(2,34): errore di compilazione: tconto non ha il membro «manca»');
  Self.Check('un oggetto della pagina in sessione: una pagina lo mette, un altra lo ritrova con array e oggetti dentro');
  Self.Expect(HasLine(Keeper.Get('sessione-mette.psp?cliente=Ada&articolo=pane&pezzi=2').Body, 'messo: 1 righe'), 'manca «messo: 1 righe»');
  Self.Expect(HasLine(Keeper.Get('sessione-mette.psp?cliente=Ada+%3Cb%3E&articolo=latte%3B+3%3Ax&pezzi=3').Body, 'messo: 2 righe'), 'manca «messo: 2 righe»');
  Page := Keeper.Get('sessione-legge.psp').Body;
  Self.Expect(HasLine(Page, 'cliente Ada &lt;b&gt;'), 'manca «cliente Ada &lt;b&gt;»');
  Self.Expect(HasLine(Page, '2 x pane'), 'manca «2 x pane»');
  Self.Expect(HasLine(Page, '3 x latte; 3:x'), 'manca «3 x latte; 3:x»');
  Self.Expect(HasLine(Page, 'pezzi 5'), 'manca «pezzi 5»');
  Self.Check('un altro visitatore non ha quell oggetto: trova nil e ne crea uno suo');
  Other := Self.NewBrowser(Site);
  Self.Expect(HasLine(Other.Get('sessione-legge.psp').Body, 'pezzi 0'), 'manca «pezzi 0»');
  Self.Check('un oggetto della pagina in Application: è di tutti i visitatori');
  Self.Expect(HasLine(Self.NewBrowser(Site).Get('applicazione.psp?chi=uno').Body, 'visite 1, ultimo uno'), 'manca «visite 1, ultimo uno»');
  Self.Expect(HasLine(Self.NewBrowser(Site).Get('applicazione.psp?chi=due').Body, 'visite 2, ultimo due'), 'manca «visite 2, ultimo due»');
  Self.Check('un oggetto conservato letto in una variabile di un altra classe: errore con la riga');
  Keeper.Get('errore-altra-classe.psp').ExpectText('errore-altra-classe.psp(3,3): errore di esecuzione: tipo non compatibile: atteso taltra, trovato tspesa');
  Self.Check('ereditarietà: virtual e override, inherited nei costruttori e nelle funzioni, is');
  Page := Browser.Get('eredita.psp?lato=3').Body;
  Self.Expect(HasLine(Page, 'rettangolo di area 7.00'), 'manca «rettangolo di area 7.00»');
  Self.Expect(HasLine(Page, 'quadrato di area 9.00 (lato 3.0)'), 'manca «quadrato di area 9.00 (lato 3.0)»');
  Self.Expect(HasLine(Page, 'cerchio di area 3.14'), 'manca «cerchio di area 3.14»');
  Self.Expect(HasLine(Page, 'totale 19.14, rettangoli 2'), 'manca «totale 19.14, rettangoli 2»');
  Self.Check('proprietà e visibilità: lettura da un campo, scrittura da un metodo, protected ridefinito');
  Page := Browser.Get('proprieta.psp?nome=ada').Body;
  Self.Expect(HasLine(Page, 'Ada: 60.00, altri 60 False, movimenti 1'), 'manca «Ada: 60.00, altri 60 False, movimenti 1»');
  Self.Expect(HasLine(Page, 'Grande: 60.00, altri 60 True, movimenti 2'), 'manca «Grande: 60.00, altri 60 True, movimenti 2»');
  Self.Expect(HasLine(Page, 'Rinominato'), 'manca «Rinominato»');
  Self.Check('un campo private usato dalla pagina: errore di compilazione con riga e colonna');
  Browser.Get('errore-private.psp').ExpectText('errore-private.psp(3,10): errore di compilazione: fsaldo è «private» in tconto');
  Self.Check('un metodo abstract mai ridefinito: errore di esecuzione con la riga');
  Self.Expect(HasMatch(Browser.Get('errore-astratto.psp').Body, 'errore-astratto\.psp\(3,[0-9]*\): errore di esecuzione: metodo «abstract» mai ridefinito: tfigura\.area'), 'manca l errore atteso');
  Self.Check('interfacce: oggetti di classi diverse nello stesso array, is con un interfaccia, da una all altra');
  Page := Browser.Get('interfacce.psp?sconto=10').Body;
  Self.Expect(HasLine(Page, '4 x pane = 9.00 (scontabile)'), 'manca «4 x pane = 9.00 (scontabile)»');
  Self.Expect(HasLine(Page, 'espresso = 6.00'), 'manca «espresso = 6.00»');
  Self.Expect(HasLine(Page, 'totale 22.00'), 'manca «totale 22.00»');
  Self.Check('una classe senza un metodo dell interfaccia: errore di compilazione con riga e colonna');
  Self.Expect(HasMatch(Browser.Get('errore-interfaccia.psp').Body, 'errore-interfaccia\.psp\(2,21\): errore di compilazione: tarticolo non ha il metodo «importo» dell.*interfaccia ivoce'), 'manca l errore atteso');
  if Site.MemoryKb() >= 0 then
  begin
    Self.Rounds(Site, nil, ['classi.psp?cliente={}'], 2000, 8);
    Before := Site.MemoryKb();
    Turns := Self.Rounds(Site, nil, ['classi.psp?cliente={}'], 6000, 8);
    After := Site.MemoryKb();
    Self.Check('classi: la memoria non cresce in 6000 richieste, 6 milioni di oggetti (da ' + IntToStr(Before) + ' a ' + IntToStr(After) + ' kB)');
    Self.Expect(After - Before < 1500, 'la memoria è cresciuta di ' + IntToStr(After - Before) + ' kB');
    Self.ExpectNumber(6000, Turns.SeenTimes('200'), 'richieste riuscite');
    Self.Expect(Site.Running(), 'il server si è fermato');
    Self.Rounds(Site, Keeper, ['sessione-legge.psp', 'ANON applicazione.psp?chi={}'], 1000, 8);
    Before := Site.MemoryKb();
    Turns := Self.Rounds(Site, Keeper, ['sessione-legge.psp', 'ANON applicazione.psp?chi={}'], 3000, 8);
    After := Site.MemoryKb();
    Self.Check('oggetti conservati: la memoria non cresce in 8000 letture e scritture, e nessuna visita si perde (da ' + IntToStr(Before) + ' a ' + IntToStr(After) + ' kB)');
    Self.Expect(After - Before < 1500, 'la memoria è cresciuta di ' + IntToStr(After - Before) + ' kB');
    Self.Expect(Site.Running(), 'il server si è fermato');
    Self.ExpectNumber(3000, Turns.SeenTimes('200'), 'giri riusciti');
    Self.Expect(HasLine(Self.NewBrowser(Site).Get('applicazione.psp?chi=fine').Body, 'visite 4003, ultimo fine'), 'manca «visite 4003, ultimo fine»');
  end;
  Site.Stop();
  { le sessioni su file: l'oggetto conservato sopravvive al riavvio del server }
  Site := Self.Server(FRepository + '/tests/pagine-classi', ['--dev', '--quiet', '--sessions=' + FData + '/classi-sessioni.dat']);
  Site.UsePort(Port);
  Self.StartSite(Site, '/classi.psp');
  Self.Check('sessioni su file: dopo il riavvio l oggetto in sessione c è ancora');
  Page := Keeper.Get('sessione-legge.psp').Body;
  Self.Expect(HasLine(Page, 'pezzi 5'), 'manca «pezzi 5»');
  Self.Expect(HasLine(Page, '3 x latte; 3:x'), 'manca «3 x latte; 3:x»');
  Site.Stop();
  Self.Done();
end;

{ Le migrazioni (tests/migrazioni: tre file SQL numerati e uno .psp, scritto in Pascal): applicate
  all'avvio, una volta sola; lo stato senza toccare la base; un file sbagliato ferma l'avvio e di lui
  non resta nulla. }
procedure TServerLiveTests.Migrations;
var
  Site: TTestSite;
  Pages, Files, Base, DbOption, FilesOption, Written: string;
  ExitCode, Answered: Int;
begin
  Self.Places();
  FData := Self.NewFolder('migrazioni');
  Pages := FData + '/sito';
  Files := FData + '/sql';
  Base := FData + '/base.sqlite';
  ForceDirectories(Pages);
  ForceDirectories(Files);
  CommandOutput(['sh', '-c', 'cp "$0"/*.sql "$0"/*.psp "$1"/', FRepository + '/tests/migrazioni', Files], ExitCode);
  PutFile(Pages + '/index.psp', '<% DB.Prepare(''prova'', ''select (select count(*) from note) as note, quante from conti''); '
    + 'Write(''note '' + IntToStr(DB.FieldInt(''note'')) + '', contate '' + IntToStr(DB.FieldInt(''quante''))); %>' + #10);
  DbOption := '--db=prova=' + Base;
  FilesOption := '--migrations=prova=' + Files;
  Self.Check('migrazioni: lo stato di una base nuova dice che cosa manca (esce con 1) e non la tocca; --no-migrate parte senza applicarle');
  Self.ExpectNumber(1, Self.Refused(['--root=' + Pages, DbOption, FilesOption, '--migrate-status']), 'esito dello stato');
  Self.ExpectNumber(4, MatchCount(FWritten, ': da applicare$'), 'migrazioni da applicare');
  Self.Expect(FileText(Base) = '', 'la base è stata toccata');
  Site := Self.Server(Pages, [DbOption, FilesOption, '--no-migrate', '--quiet']);
  Self.StartSite(Site, '/');
  Answered := Self.Status(Self.NewBrowser(Site), '/');
  Site.Stop();
  Self.ExpectNumber(500, Answered, 'la pagina senza le migrazioni');
  Site := Self.Server(Pages, [DbOption, FilesOption]);
  Self.StartSite(Site, '/');
  Written := Site.Output();
  Self.Check('migrazioni: applicate all avvio nell ordine dei numeri, col trigger intero, i punti e virgola nei testi e una scritta in Pascal (.psp)');
  Self.Expect(HasLine(Written, 'migrazioni di prova: 001_note.sql applicata'), 'manca 001_note.sql: ' + ShortText(Written, 400));
  Self.Expect(HasLine(Written, 'migrazioni di prova: 003_colonna.sql applicata'), 'manca 003_colonna.sql');
  Self.Expect(HasLine(Written, 'migrazioni di prova: 004_da_pascal.psp applicata'), 'manca 004_da_pascal.psp');
  Self.ExpectEquals('note 4, contate 4', TrimRight(Self.NewBrowser(Site).Get('/').Body), 'la pagina dopo le migrazioni');
  Site.Stop();
  PutFile(Files + '/005_rotta.sql', 'insert into note (testo) values (''la quarta'');' + #10 + 'insert into non_esiste (x) values (1);' + #10);
  Self.Check('migrazioni: un file sbagliato ferma l avvio col file e la riga, e di lui non resta nulla; corretto, riparte da lì');
  Self.ExpectNumber(2, Self.Refused(['--root=' + Pages, DbOption, FilesOption]), 'esito col file sbagliato');
  Self.Expect(Pos('migrazione 005_rotta.sql (base prova), riga 2: no such table: non_esiste (di questa migrazione non è rimasto nulla)', FWritten) >= 0,
    'il server ha scritto "' + FWritten + '"');
  Self.Expect(Pos('applicata', FWritten) < 0, 'qualcosa è stato applicato');
  PutFile(Files + '/005_rotta.sql', 'insert into note (testo) values ("la quarta");' + #10);
  Site := Self.Server(Pages, [DbOption, FilesOption, '--quiet']);
  Self.StartSite(Site, '/');
  Self.ExpectEquals('note 5, contate 5', TrimRight(Self.NewBrowser(Site).Get('/').Body), 'la pagina dopo la correzione');
  Site.Stop();
  Self.ExpectNumber(0, Self.Refused(['--root=' + Pages, DbOption, FilesOption, '--migrate-status']), 'esito dello stato alla fine');
  Self.ExpectNumber(5, CountIn(FWritten, ': applicata (20'), 'migrazioni applicate');
  Self.Done();
end;

{ Oggetti del sito (pspbean): il programma «negozio» (examples/negozio) sulle pagine di confronto;
  molte richieste insieme e la memoria che non cresce. }
procedure TServerLiveTests.SiteObjectsUnderLoad;
var
  Site: TTestSite;
  Browser: TTestBrowser;
  Shop: string;
  Shoppers: TShoppers;
  Turns: TRounds;
  Before, After: Int;
begin
  Self.Places();
  FData := Self.NewFolder('negozio');
  Shop := FRepository + '/examples/negozio/target/negozio';
  if not FileExists(Shop) then
  begin
    Self.Check('c''è il programma negozio (' + Shop + ': ./build.sh)');
    Self.Expect(False, 'manca');
    Self.Done();
    Exit;
  end;
  Site := Self.MeasuredSite(Shop);
  Site.Option('--root=' + FRepository + '/tests/pagine-oggetti');
  Site.Option('--dev');
  Site.Option('--quiet');
  Self.StartSite(Site, '/oggetti.psp');
  Browser := Self.NewBrowser(Site);
  Self.Check('oggetti del sito: il carrello resta nella sessione, il listino è di tutti');
  Self.Expect(HasLine(Browser.Get('oggetti.psp?azione=aggiungi&articolo=pane&quanti=3').Body, '1: 3 x pane a 2.50 = 7.50'), 'manca «1: 3 x pane a 2.50 = 7.50»');
  Self.Expect(HasLine(Browser.Get('oggetti.psp?azione=aggiungi&articolo=latte').Body, 'pezzi 4 righe 2'), 'manca «pezzi 4 righe 2»');
  Self.Expect(HasLine(Self.NewBrowser(Site).Get('oggetti.psp').Body, 'pezzi 0 righe 0'), 'manca «pezzi 0 righe 0» per un altro visitatore');
  Self.Check('un errore dell oggetto: 500 con la riga della pagina, e il server continua');
  Self.Expect(HasMatch(Browser.Get('errore-oggetto.psp').Body, 'errore-oggetto\.psp\(2,4\): errore di esecuzione: .*quantità non valida'), 'manca l errore atteso');
  Self.ExpectNumber(200, Self.Status(Browser, 'oggetti.psp'), 'la pagina dopo');
  { 400 visitatori, ognuno aggiunge due volte: nessun carrello perso né mescolato }
  Shoppers := TShoppers.Create(Site.Port, 400, nil);
  RunParallel(Shoppers, 400, 20);
  Self.Check('400 visitatori insieme: a ognuno il suo carrello');
  Self.ExpectNumber(400, Shoppers.SeenTimes('suo'), 'visitatori col loro carrello');
  if Site.MemoryKb() >= 0 then
  begin
    Self.Rounds(Site, Browser, ['oggetti.psp?azione=presi'], 2000, 8);
    Before := Site.MemoryKb();
    Turns := Self.Rounds(Site, Browser, ['oggetti.psp?azione=presi'], 6000, 8);
    After := Site.MemoryKb();
    Self.Check('oggetti del sito: la memoria non cresce in 6000 richieste (da ' + IntToStr(Before) + ' a ' + IntToStr(After) + ' kB)');
    Self.Expect(After - Before < 1500, 'la memoria è cresciuta di ' + IntToStr(After - Before) + ' kB');
    Self.ExpectNumber(6000, Turns.SeenTimes('200'), 'richieste riuscite');
    Self.Expect(Site.Running(), 'il programma si è fermato');
  end;
  Site.Stop();
  Self.Done();
end;

{ Controller e viste: lo scheletro (examples/scheletro) sotto carico: a ognuno il suo avviso, e la
  memoria che non cresce. (Le sue prove sono nel suo modulo: ./build.sh livetest -m scheletro.) }
procedure TServerLiveTests.ControllersAndViewsUnderLoad;
var
  Site: TTestSite;
  Folder, Skeleton: string;
  Writers: TWriters;
  Turns: TRounds;
  Before, After: Int;
begin
  Self.Places();
  { la base su un disco di memoria, come faceva lo script con /tmp: su un disco che sincronizza piano
    SQLite si satura e qualche appunto non è scritto (doc/NEXT_SESSION.md) }
  FData := Self.NewMemoryFolder('scheletro');
  Folder := FRepository + '/examples/scheletro';
  Skeleton := Folder + '/target/scheletro';
  if not FileExists(Skeleton) then
  begin
    Self.Check('c''è il programma scheletro (' + Skeleton + ': ./build.sh)');
    Self.Expect(False, 'manca');
    Self.Done();
    Exit;
  end;
  Site := Self.MeasuredSite(Skeleton);
  Site.Option('--root=' + Folder + '/www');
  Site.Option('--views=' + Folder + '/views');
  Site.Option('--context=' + Folder + '/context.xml');
  Site.Option('--db=scheletro=' + FData + '/scheletro.sqlite');
  Site.Option('--quiet');
  Self.StartSite(Site, '/stile.css');
  { 200 visitatori insieme: ognuno scrive un appunto e, seguendo il rimando, vede il suo avviso e il suo titolo }
  Writers := TWriters.Create(Site.Port, 200, nil);
  RunParallel(Writers, 200, 16);
  Self.Check('200 visitatori insieme: a ognuno il suo appunto e il suo avviso');
  Self.ExpectNumber(200, Writers.SeenTimes('suo'), 'visitatori col loro appunto');
  Self.Check('tutti gli appunti sono in elenco');
  Self.ExpectNumber(200, MatchCount(Self.NewBrowser(Site).Get('/').Body, 'href="nota/[0-9]*">visitatore'), 'appunti in elenco');
  if Site.MemoryKb() >= 0 then
  begin
    { una vista con dati, una pagina 404 delle viste, un modulo rifiutato (403) }
    Self.Rounds(Site, nil, ['nota/7', 'nota/99999', 'POST / titolo=x'], 1500, 8);
    Before := Site.MemoryKb();
    Turns := Self.Rounds(Site, nil, ['nota/7', 'nota/99999', 'POST / titolo=x'], 3000, 8);
    After := Site.MemoryKb();
    Self.Check('controller e viste: la memoria non cresce in 9000 richieste (da ' + IntToStr(Before) + ' a ' + IntToStr(After) + ' kB)');
    Self.Expect(After - Before < 1500, 'la memoria è cresciuta di ' + IntToStr(After - Before) + ' kB');
    Self.ExpectNumber(3000, Turns.SeenTimes('403'), 'giri finiti col modulo rifiutato');
    Self.Expect(Site.Running(), 'il programma si è fermato');
  end;
  Site.Stop();
  Self.Done();
end;

{ Un sito con controller e viste: la bottega (examples/bottega) sotto carico. (Le sue prove sono nel
  suo modulo: ./build.sh livetest -m bottega.) }
procedure TServerLiveTests.TheShopUnderLoad;
var
  Site: TTestSite;
  Admin, Anyone: TTestBrowser;
  Folder, Shop, Base, Letters, Saved, Images, Code, Dritta: string;
  Buyers: TBuyers;
  Photos: TPhotoUploads;
  Turns: TRounds;
  ExitCode, Product, PhotoId, Before, After, Turn, Proven: Int;
  EachItsOwn: Boolean;
begin
  Self.Places();
  { la base su un disco di memoria, come per lo scheletro }
  FData := Self.NewMemoryFolder('bottega-carico');
  Folder := FRepository + '/examples/bottega';
  Shop := Folder + '/target/bottega';
  if not FileExists(Shop) then
  begin
    Self.Check('c''è il programma bottega (' + Shop + ': ./build.sh)');
    Self.Expect(False, 'manca');
    Self.Done();
    Exit;
  end;
  Base := FData + '/bottega.sqlite';
  Saved := FData + '/caricati';
  Images := FRepository + '/tests/immagini';
  ForceDirectories(FData + '/posta');
  ForceDirectories(Saved);
  Site := Self.MeasuredSite(Shop);
  { l'amministratore della prova: nome e parola valgono solo per questo server, su questa base }
  Site.Environment('BOTTEGA_ADMIN', 'prova');
  Site.Environment('BOTTEGA_ADMIN_PASSWORD', 'parola-solo-per-la-prova');
  Site.Option('--uploads=' + Saved);
  Site.Option('--root=' + Folder + '/www');
  Site.Option('--views=' + Folder + '/views');
  Site.Option('--context=' + Folder + '/context.xml');
  Site.Option('--db=bottega=' + Base);
  Site.Option('--mail=dir:' + FData + '/posta');
  Site.Option('--mail-from=bottega@example.com');
  Site.Option('--quiet');
  Self.StartSite(Site, '/stile.css');
  { 40 visitatori insieme, ognuno compra un prodotto diverso fino alla pagina di ringraziamento: a
    ognuno il suo ordine (il suo nome, il suo prodotto), e nessun codice dato due volte }
  Buyers := TBuyers.Create(Site.Port, 40, nil);
  RunParallel(Buyers, 40, 12);
  Self.Check('40 visitatori insieme: a ognuno il suo ordine, 40 codici diversi');
  Self.ExpectNumber(40, Buyers.SeenStarting('ordine BT'), 'ordini riusciti');
  Self.ExpectNumber(40, Buyers.Different(), 'codici diversi');
  { le conferme passano dalla coda dei lavori: partono subito dopo le risposte, una alla volta }
  Turn := 0;
  repeat
    Letters := AllFiles(FData + '/posta', '.eml');
    if DistinctCount(AllMatches(Letters, '^To: .*$')) < 40 then
      PauseMs(100);
    Turn := Turn + 1;
  until (DistinctCount(AllMatches(Letters, '^To: .*$')) >= 40) or (Turn > 150);
  Self.Check('40 conferme per posta, una per cliente (dalla coda dei lavori, in ' + IntToStr(Turn) + ' decimi)');
  Self.ExpectNumber(40, DistinctCount(AllMatches(Letters, '^To: .*$')), 'destinatari diversi');
  { area riservata: 12 foto caricate insieme su 12 prodotti diversi, tre immagini di misure diverse a
    rotazione; a ogni prodotto la sua (la misura grande dice quale), 36 file ridotti e 12 originali }
  Admin := Self.NewBrowser(Site);
  Admin.Token := Admin.Get('admin/entra').FormToken();
  Admin.Post('admin/entra', ['nome=prova', 'parola=parola-solo-per-la-prova']);
  { chi comanda deve attivare il secondo fattore prima di entrare: la chiave la mostra la pagina, il
    codice lo calcola tools/codice.py }
  Admin.Get('admin/attiva');
  Code := Trim(CommandOutput(['python3', FTools + '/codice.py', Base, 'prova'], ExitCode));
  Admin.Post('admin/attiva', ['codice=' + Code]);
  Admin.Token := Admin.Get('admin/prodotti/1').FormToken();
  Photos := TPhotoUploads.Create(Site.Port, 12, Admin);
  Photos.Images := Images;
  RunParallel(Photos, 12, 6);
  Self.Check('12 foto caricate insieme: 12 risposte 302, 36 misure e 12 originali');
  Self.ExpectNumber(12, Photos.SeenTimes('302'), 'risposte 302 (codice.py: esito ' + IntToStr(ExitCode) + ')');
  Self.ExpectNumber(36, NameCount(Saved, '^foto-[0-9]*-(mini|media|grande)\.jpg$'), 'misure sul disco');
  Self.ExpectNumber(12, NameCount(Saved, '^originale-foto-'), 'originali sul disco');
  Self.Check('12 foto caricate insieme: a ogni prodotto la sua');
  for Product := 1 to 12 do
  begin
    PhotoId := 0;
    if Self.Found('bottega', Base, 'select count(*) as found from foto where prodotto_id = :first', IntToStr(Product), '') = 1 then
      PhotoId := Self.Found('bottega', Base, 'select id as found from foto where prodotto_id = :first', IntToStr(Product), '');
    Self.ExpectEquals(PhotoOf(Product, 2), JpegSize(Saved + '/foto-' + IntToStr(PhotoId) + '-grande.jpg'), 'misure della foto del prodotto ' + IntToStr(Product));
  end;
  if Site.MemoryKb() >= 0 then
  begin
    { home, una categoria, una scheda, il listino, una foto disegnata, un modulo senza token (403) }
    Self.Rounds(Site, nil, ['/', 'categoria/cucina?p=2', 'cucina/padella-in-ferro-28-cm', 'listino?o=prezzo', 'foto/3/3', 'POST carrello azione=aggiungi'], 500, 8);
    Before := Site.MemoryKb();
    Turns := Self.Rounds(Site, nil, ['/', 'categoria/cucina?p=2', 'cucina/padella-in-ferro-28-cm', 'listino?o=prezzo', 'foto/3/3', 'POST carrello azione=aggiungi'], 1000, 8);
    After := Site.MemoryKb();
    Proven := Turns.SeenTimes('403');
    Self.Check('bottega: la memoria non cresce in 6000 richieste (da ' + IntToStr(Before) + ' a ' + IntToStr(After) + ' kB)');
    Self.Expect(After - Before < 1500, 'la memoria è cresciuta di ' + IntToStr(After - Before) + ' kB');
    Self.ExpectNumber(1000, Proven, 'giri finiti col modulo rifiutato');
    Self.Expect(Site.Running(), 'il programma si è fermato');
    { foto caricata e tolta, e le misure rifatte, tante volte: nulla resta sul disco, e in memoria non
      restano le immagini (una sola persa a giro sarebbero decine di MB; qualche MB nei primi giri è
      la base che cresce col registro, poi si ferma: misurato su 1500 giri) }
    Dritta := FileText(Images + '/dritta.jpg');
    Anyone := Self.NewBrowser(Site);
    Before := 0;
    for Turn := 1 to 190 do
    begin
      Admin.Upload('admin/prodotti/20', ['azione=foto'], 'foto', 'dritta.jpg', 'image/jpeg', Dritta);
      Admin.Post('admin/prodotti/20', ['azione=rigenera']);
      Anyone.Get('foto/20/1/grande');
      Admin.Post('admin/prodotti/20', ['azione=togli-foto', 'posizione=1']);
      if Turn = 40 then
        Before := Site.MemoryKb();
    end;
    After := Site.MemoryKb();
    Self.Check('bottega: 150 foto caricate, rifatte e tolte, le immagini non restano in memoria (da ' + IntToStr(Before) + ' a ' + IntToStr(After) + ' kB) né sul disco');
    Self.Expect(After - Before < 4000, 'la memoria è cresciuta di ' + IntToStr(After - Before) + ' kB');
    Self.Expect(Site.Running(), 'il programma si è fermato');
    Self.ExpectNumber(48, FilesIn(Saved).Count, 'file nella cartella dei caricati');
  end;
  Site.Stop();
  Self.Done();
end;

initialization
  RegisterTest(TServerLiveTests);

end.
