{ Le risposte di sempre (era confronta.sh): il server sulle pagine di tests/pagine e sulle altre radici
  di prova, e i siti compilati; di ogni richiesta si pretende ciò che è registrato in tests/attese:
  stato, intestazioni che contano e corpo, byte per byte. Di una pagina che fallisce si confrontano
  stato, file, riga, colonna e tipo dell'errore. Le attese sono nate dalle risposte della versione per
  Free Pascal (ramo fpc), quando i due server rispondevano uguale.
  Le richieste sono scritte come le scriveva lo script, con le opzioni di curl (testclient.curl): ciò
  che il server riceve è rimasto quello, e i titoli delle verifiche pure.
    SNAPSHOT=1          queste prove ci sono solo così (./build.sh snapshot)
    SNAPSHOT_RECORD=1   riscrive le attese con ciò che il server risponde ora (./build.sh snapshot -p record):
                        poi si legge «git diff tests/attese»
    LIVETEST_KEEP=1     le cartelle di lavoro restano, per guardare le risposte }
unit server.snapshots;

interface

uses
  blaise.testing, SysUtils, StrUtils, Generics.Collections, IO.Files,
  testclient, testclient.checks, testclient.http, testclient.browser, testclient.site, testclient.text,
  testclient.curl, testclient.snapshot;

type
  TSnapshotTests = class(TLiveTestCase)
  private
    FRepository, FProgram, FTools, FWork, FGroup, FToken: string;
    FSnapshots: TSnapshots;
    { quante richieste ha già avuto ogni pagina: il numero è nel nome della sua attesa }
    FAsked: TList<string>;
    FTimes: TList<Int>;
    FSite: TTestSite;
    { chi chiede senza cookie, e il visitatore col suo barattolo }
    FPlain, FVisitor: TTestBrowser;
    { ciò che uno scambio di più richieste ha dato finora }
    FStory: TStringBuilder;
    FLast: TTestResponse;
    FRelayPort: Int;
    FMailResults: string;
    procedure Open(const Name: string);
    function Server(const Root: string; const Options: array of string): TTestSite;
    procedure Serve(Site: TTestSite; const ReadyPath: string);
    procedure Matches(const Name, Text: string);
    function Asked(const Address: string; Request: TCurlRequest): string;
    procedure Judge(const Address, FirstOption: string; Request: TCurlRequest);
    procedure Compare(const Address: string);
    procedure CompareSent(const Address: string; const Options: array of string);
    procedure CompareEach(const Addresses: array of string);
    procedure NewStory;
    procedure Say(const Text: string);
    function Story: string;
    procedure StepWith(const Address: string; Request: TCurlRequest);
    procedure Step(const Address: string);
    procedure StepSent(const Address: string; const Options: array of string);
    function Shown(const Address: string): string;
    procedure SessionStory;
    procedure TokenStory;
    procedure OnceStory;
    procedure FlashStory;
    procedure ApplicationStory;
    function Tool(const Arguments: array of string): string;
    procedure NotStarting(const Description, Root: string; const Options: array of string);
    procedure TurnWith(const Address: string; Request: TCurlRequest);
    procedure Turn(const Address: string);
    procedure TurnSent(const Address: string; const Options: array of string);
    procedure TurnEach(const Addresses: array of string);
    procedure TurnEachUnseen(const Addresses: array of string);
    function TokenOf(const Address: string): string;
    procedure Submit(const Address: string; const Fields: array of string);
    procedure Press(const Address: string);
    procedure Upload(Product: Int; const FileName, FileType: string);
    procedure Sizes;
    function Letters: string;
    procedure NotStartingPlain(const Description, Root: string);
    function Answered(Browser: TTestBrowser; const Address: string): string;
    function FirstWritten(const Options: array of string; out ExitCode: Int): string;
    function Configured(const IniFile: string; Port: Int): TTestSite;
    procedure SharedSessions(const Where, Store: string);
    function Refusal(const Options: string): string;
    function LibraryFolder(const Variable, Name: string): string;
    function Relay(const Folder, Options: string): TTestSite;
    procedure MailOverTls(const Name, RelayOptions, Scheme, User, Password: string; const Options: array of string);
  published
    procedure PagesOfAlways;
    procedure StartCodeAndRoutes;
    procedure SiteObjects;
    procedure ControllersAndViews;
    procedure TheShop;
    procedure ConfigurationAndSessions;
    procedure MailThroughARelay;
    procedure DatabaseServers;
    procedure ShopRules;
  end;

implementation

{ Il corpo che si confronta: di un errore del server solo dove e di che tipo (il testo cambia). }
function BodyShown(Response: TTestResponse): string;
var
  Found: TList<string>;
begin
  if Response.Status <> 500 then
    Exit(Response.Body);
  Found := AllMatches(Response.Body, '<pre>[^(<\n]*\([0-9]+,[0-9]+\): errore di [a-z]+');
  if Found.Count = 0 then
    Exit(Response.Body);
  { (ognuno seguito dal suo a capo, come le righe di grep) }
  Result := Joined(Found, #10);
end;

{ Lo stato come lo scriveva curl: tre cifre, 000 senza risposta. }
function StatusShown(Response: TTestResponse): string;
begin
  if Response.Status = 0 then
    Result := '000'
  else
    Result := IntToStr(Response.Status);
end;

{ Le intestazioni che contano, una per riga: «nome: valore», in minuscolo se Lower. Wanted: i nomi,
  in minuscolo, separati da spazi. }
function HeaderLines(Response: TTestResponse; const Wanted: string; Lower, WithName: Boolean): string;
var
  Builder: TStringBuilder;
  Index: Int;
  Name, Value: string;
begin
  Builder := TStringBuilder.Create();
  for Index := 0 to Response.HeaderNames.Count - 1 do
  begin
    Name := LowerAscii(Response.HeaderNames[Index]);
    if Pos(' ' + Name + ' ', ' ' + Wanted + ' ') < 0 then
      Continue;
    Value := Response.HeaderValues[Index];
    if Lower then
      Value := LowerAscii(Value);
    if WithName then
      Builder.Append(Name + ': ');
    Builder.Append(Value + #10);
  end;
  Result := Builder.ToString();
end;

{ Il nome di un'attesa da un indirizzo: ciò che non è lettera, cifra, punto, trattino diventa «_». }
function SafeName(const Address: string): string;
var
  Builder: TStringBuilder;
  Index, Code: Int;
begin
  Builder := TStringBuilder.Create();
  for Index := 0 to Length(Address) - 1 do
  begin
    Code := Address[Index];
    if Code = 63 then
      Break;
    if ((Code >= 48) and (Code <= 57)) or ((Code >= 65) and (Code <= 90)) or ((Code >= 97) and (Code <= 122))
        or (Code = 46) or (Code = 95) or (Code = 45) then
      Builder.Append(Copy(Address, Index, 1))
    else
      Builder.Append('_');
  end;
  Result := Builder.ToString();
end;

function FirstLine(const Text: string): string;
var
  Stop: Int;
begin
  Stop := Pos(#10, Text);
  if Stop < 0 then
    Stop := Length(Text);
  Result := Copy(Text, 0, Stop);
end;

function WithoutLineEnds(const Text: string): string;
begin
  Result := ReplaceAll(Text, #10, '');
end;

function WithoutLast(const Text: string): string;
begin
  Result := Copy(Text, 0, Length(Text) - 1);
end;

function MatchCount(const Text, Pattern: string): Int;
begin
  Result := AllMatches(Text, Pattern).Count;
end;

{ I nomi dei file di una cartella in ordine di byte, senza quelli che cominciano con un punto: «*». }
function Listed(const Folder: string): TList<string>;
var
  Names: TList<string>;
  Index: Int;
  Text: string;
begin
  Names := FilesIn(Folder);
  Text := '';
  for Index := 0 to Names.Count - 1 do
    if not StartsStr('.', Names[Index]) then
      Text := Text + Names[Index] + #10;
  Result := LinesOf(SortedLines(Text));
end;

function Permissions(const FileName: string): string;
var
  ExitCode: Int;
begin
  Result := Trim(CommandOutput(['stat', '-c', '%a', FileName], ExitCode));
end;

{ I primi sedici caratteri dell'impronta SHA-256 di un file. }
function Fingerprint(const FileName: string): string;
var
  ExitCode: Int;
begin
  Result := Copy(CommandOutput(['sha256sum', FileName], ExitCode), 0, 16);
end;

{ Di un'immagine il tipo e le misure, come «JPEG 200x133» o «PNG 64x64»; '' se non è né l'uno né l'altro. }
function PictureShown(const FileName: string): string;
var
  Data: string;
  Index, Marker, Size: Int;
begin
  Result := '';
  Data := FileText(FileName);
  if (Length(Data) > 24) and (Data[0] = $89) and (Data[1] = 80) and (Data[2] = 78) and (Data[3] = 71) then
    Exit('PNG ' + IntToStr(((Data[16] * 256 + Data[17]) * 256 + Data[18]) * 256 + Data[19]) + 'x'
      + IntToStr(((Data[20] * 256 + Data[21]) * 256 + Data[22]) * 256 + Data[23]));
  if (Length(Data) < 4) or (Data[0] <> $FF) or (Data[1] <> $D8) then
    Exit;
  Index := 2;
  while Index + 9 <= Length(Data) do
  begin
    Marker := Data[Index + 1];
    Size := Data[Index + 2] * 256 + Data[Index + 3];
    if (Marker >= $C0) and (Marker <= $CF) and (Marker <> $C4) and (Marker <> $C8) and (Marker <> $CC) then
      Exit('JPEG ' + IntToStr(Data[Index + 7] * 256 + Data[Index + 8]) + 'x' + IntToStr(Data[Index + 5] * 256 + Data[Index + 6]));
    Index := Index + 2 + Size;
  end;
end;

{ Le misure di un'immagine come le diceva il programma «file», da cui vengono le attese: di un JPEG,
  di un PNG e di un WebP con perdita o con la trasparenza; di un WebP senza perdita niente. }
function PictureSize(const FileName: string): string;
var
  Data, Shown, Kind: string;
begin
  Result := '';
  Shown := PictureShown(FileName);
  if Shown <> '' then
    Exit(Copy(Shown, Pos(' ', Shown) + 1, Length(Shown)));
  Data := FileText(FileName);
  if (Length(Data) < 30) or (Copy(Data, 0, 4) <> 'RIFF') or (Copy(Data, 8, 4) <> 'WEBP') then
    Exit;
  Kind := Copy(Data, 12, 4);
  if Kind = 'VP8 ' then
    Result := IntToStr((Data[26] + Data[27] * 256) and $3FFF) + 'x' + IntToStr((Data[28] + Data[29] * 256) and $3FFF)
  else if Kind = 'VP8X' then
    Result := IntToStr(Data[24] + Data[25] * 256 + Data[26] * 65536 + 1) + 'x'
      + IntToStr(Data[27] + Data[28] * 256 + Data[29] * 65536 + 1);
end;

function Repeated(const Text: string; Times: Int): string;
var
  Index: Int;
begin
  Result := '';
  for Index := 1 to Times do
    Result := Result + Text;
end;

{ I numeri da 1 in su, uno per riga, tagliati a Size byte: sempre gli stessi. }
function CountingBytes(Size: Int): string;
var
  Builder: TStringBuilder;
  Number: Int;
begin
  Builder := TStringBuilder.Create();
  Number := 1;
  while Builder.Length < Size do
  begin
    Builder.Append(IntToStr(Number) + #10);
    Number := Number + 1;
  end;
  Result := Copy(Builder.ToString(), 0, Size);
end;

procedure TSnapshotTests.Open(const Name: string);
begin
  FRepository := ExtractFileDir(ExtractFileDir(ProgramFolder()));
  FProgram := ProgramFolder() + '/pspd';
  FTools := FRepository + '/tools';
  FWork := Self.NewFolder(Name);
  FSnapshots := TSnapshots.Create(FRepository + '/tests/attese', GetEnvironmentVariable('SNAPSHOT_RECORD') = '1');
  FSnapshots.Replace(FWork, 'LAVORO');
  FAsked := TList<string>.Create();
  FTimes := TList<Int>.Create();
  FGroup := 'pagine';
  FToken := '';
  FStory := TStringBuilder.Create();
end;

function TSnapshotTests.Server(const Root: string; const Options: array of string): TTestSite;
var
  Index: Int;
begin
  Result := Self.NewSite(FProgram);
  Result.Option('--root=' + Root);
  for Index := 0 to High(Options) do
    Result.Option(Options[Index]);
end;

{ Avvia il sito: da qui le richieste vanno a lui, e la sua porta nelle attese è «PORTA». }
procedure TSnapshotTests.Serve(Site: TTestSite; const ReadyPath: string);
begin
  Self.StartSite(Site, ReadyPath);
  FSite := Site;
  FSnapshots.Replace('127.0.0.1:' + IntToStr(Site.Port), '127.0.0.1:PORTA');
  FPlain := TTestBrowser.Create(Site.Port, nil);
  FVisitor := TTestBrowser.Create(Site.Port, nil);
end;

{ La verifica aperta regge se il testo è quello registrato sotto quel nome. }
procedure TSnapshotTests.Matches(const Name, Text: string);
begin
  if not FSnapshots.Matches(Name, Text) then
    Self.Expect(False, 'tests/attese/' + FSnapshots.Difference());
end;

{ Ciò che si confronta della risposta a una richiesta senza cookie. }
function TSnapshotTests.Asked(const Address: string; Request: TCurlRequest): string;
var
  Response: TTestResponse;
  Lines: string;
begin
  FPlain.ClearCookies();
  Request.Headers.Add('X-Chiesto: intestazione chiesta');
  Response := CurlSend(FPlain, Address, Request);
  FLast := Response;
  { di una scadenza resta solo che c'è: giorno e ora cambiano }
  Lines := HeaderLines(Response, 'content-type location x-prova set-cookie cache-control allow content-disposition', True, True);
  Lines := ReplacedOnceALine(Lines, 'expires=[a-z]{3}, [0-9]{2} [a-z]{3} [0-9]{4} [0-9]{2}:[0-9]{2}:[0-9]{2} gmt', 'expires=quando');
  Lines := ReplacedOnceALine(Lines, '(pspsessionid|pspcsrf)=[0-9a-f]{32,}', '$1=…');
  Result := 'stato: ' + StatusShown(Response) + #10 + SortedLines(Lines) + BodyShown(Response);
end;

(* La risposta contro tests/attese/GRUPPO/PAGINA.N.txt, dove N conta le richieste fatte a quella pagina
  (una richiesta nuova si aggiunge in fondo alle sue: le altre non cambiano nome). *)
procedure TSnapshotTests.Judge(const Address, FirstOption: string; Request: TCurlRequest);
var
  Text, Name, Title: string;
  Index, Times: Int;
begin
  Text := Self.Asked(Address, Request);
  Name := FGroup + '/' + SafeName(Address);
  Times := 1;
  Index := FAsked.IndexOf(Name);
  if Index < 0 then
  begin
    FAsked.Add(Name);
    FTimes.Add(1);
  end
  else
  begin
    Times := FTimes[Index] + 1;
    FTimes[Index] := Times;
  end;
  Name := Name + '.' + IntToStr(Times) + '.txt';
  Title := Address;
  if FirstOption <> '' then
    Title := Title + ' [' + FirstOption + ' …]';
  Self.Check(Title + ' (' + FirstLine(Text) + ')');
  { un errore registrato non è un successo: un 500 va bene solo dove è voluto }
  if StartsStr('stato: 500', Text) and not StartsStr('errore-', Address) and (Address <> 'cookie-rifiutato.psp') then
    Self.Expect(False, '500 non voluto: ' + ShortText(Copy(Text, Length(FirstLine(Text)) + 1, 300), 300))
  else
    Self.Matches(Name, Text);
end;

procedure TSnapshotTests.Compare(const Address: string);
begin
  Self.Judge(Address, '', TCurlRequest.Create());
end;

procedure TSnapshotTests.CompareSent(const Address: string; const Options: array of string);
begin
  Self.Judge(Address, Options[0], ParseCurl(Options));
end;

procedure TSnapshotTests.CompareEach(const Addresses: array of string);
var
  Index: Int;
begin
  for Index := 0 to High(Addresses) do
    Self.Compare(Addresses[Index]);
end;

procedure TSnapshotTests.NewStory;
begin
  FStory := TStringBuilder.Create();
  FVisitor.ClearCookies();
end;

procedure TSnapshotTests.Say(const Text: string);
begin
  FStory.Append(Text + #10);
end;

function TSnapshotTests.Story: string;
begin
  Result := FStory.ToString();
end;

{ Una richiesta del visitatore col suo barattolo di cookie, e ciò che se ne confronta: identificativi
  e token cambiano a ogni avvio, del cookie restano nome e attributi. }
procedure TSnapshotTests.StepWith(const Address: string; Request: TCurlRequest);
var
  Response: TTestResponse;
  Title, Cookies: string;
begin
  Response := CurlSend(FVisitor, Address, Request);
  FLast := Response;
  Title := '--- ' + Address + ' ';
  if Request.OptionCount > 0 then
    Title := Title + '[' + IntToStr(Request.OptionCount) + ' opzioni]';
  Self.Say(Title + ' stato: ' + StatusShown(Response));
  Cookies := HeaderLines(Response, 'set-cookie', False, False);
  Cookies := ReplacedOnceALine(Cookies, '=[0-9a-f]{32,}', '=…');
  Cookies := ReplacedOnceALine(Cookies, '[Ee]xpires=[A-Za-z]{3}, [0-9]{2} [A-Za-z]{3} [0-9]{4} [0-9]{2}:[0-9]{2}:[0-9]{2} GMT', 'expires=quando');
  FStory.Append(SortedLines(Cookies));
  FStory.Append(BodyShown(Response));
end;

procedure TSnapshotTests.Step(const Address: string);
begin
  Self.StepWith(Address, TCurlRequest.Create());
end;

procedure TSnapshotTests.StepSent(const Address: string; const Options: array of string);
begin
  Self.StepWith(Address, ParseCurl(Options));
end;

{ Ciò che una pagina mostra al visitatore, senza gli a capo (un token: non si confronta, si usa). }
function TSnapshotTests.Shown(const Address: string): string;
begin
  Result := WithoutLineEnds(CurlSend(FVisitor, Address, TCurlRequest.Create()).Body);
end;

procedure TSnapshotTests.SessionStory;
const
  Cases: array[0..5] of string = ('intero', 'somma', 'vuoto', 'booleano', 'confronto', 'nessuno');
var
  Index: Int;
begin
  Self.Step('sessione.psp');
  Self.Step('sessione.psp?azione=conta');
  Self.Step('sessione.psp?azione=conta');
  Self.Step('sessione.psp?azione=semina');
  Self.Step('sessione.psp?azione=tipi');
  for Index := 0 to 5 do
    Self.Step('sessione-errore.psp?caso=' + Cases[Index]);
  Self.Step('sessione.psp?azione=rinnova');
  Self.Step('sessione.psp?azione=durata');
  Self.Step('sessione.psp?azione=conta');
  Self.Step('sessione.psp?azione=esci');
  Self.Step('sessione.psp');
  Self.Step('sessione.psp?azione=rinnova');
  Self.StepSent('sessione.psp', ['-H', 'Cookie: PSPSESSIONID=0123456789abcdef0123456789abcdef']);
end;

procedure TSnapshotTests.TokenStory;
var
  Without, Within: string;
begin
  Self.Step('token.psp');
  Without := Self.Shown('token.psp?mostra=1');
  Self.Say('token senza sessione: ' + IntToStr(Length(Without)) + ' caratteri');
  Self.StepSent('token.psp', ['-d', 'token=' + Without]);
  Self.StepSent('token.psp', ['-d', 'token=' + WithoutLast(Without) + 'x']);
  Self.StepSent('token.psp', ['-d', 'token=']);
  Within := Self.Shown('token.psp?mostra=1&apri=1');
  Self.Say('token della sessione: ' + IntToStr(Length(Within)) + ' caratteri');
  Self.StepSent('token.psp', ['-d', 'token=' + Within]);
  Self.StepSent('token.psp', ['-d', 'token=' + Without]);
  Self.StepSent('token.psp', ['-d', 'token=' + WithoutLast(Within) + 'x']);
  Self.Step('sessione.psp?azione=rinnova');
  Self.StepSent('token.psp', ['-d', 'token=' + Within]);
  Self.Step('sessione.psp?azione=esci');
  Self.StepSent('token.psp', ['-d', 'token=' + Within]);
end;

{ Il token monouso dei moduli: vale un invio solo. }
procedure TSnapshotTests.OnceStory;
var
  First, Second: string;
begin
  Self.StepSent('monouso.psp', ['-d', 'once=0123456789abcdef0123456789abcdef']);
  First := Self.Shown('monouso.psp?mostra=1');
  Second := Self.Shown('monouso.psp?mostra=1');
  Self.Say('token monouso: ' + IntToStr(Length(First)) + ' caratteri');
  Self.StepSent('monouso.psp', ['-d', 'once=' + First]);
  Self.StepSent('monouso.psp', ['-d', 'once=' + First]);
  Self.StepSent('monouso.psp', ['-d', 'once=' + WithoutLast(Second) + 'x']);
  Self.StepSent('monouso.psp', ['-d', 'once=' + Second]);
  Self.StepSent('monouso.psp', ['-d', 'once=' + Second]);
  Self.StepSent('monouso.psp', ['-d', 'once=']);
end;

procedure TSnapshotTests.FlashStory;
begin
  Self.Step('flash.psp');
  Self.Step('flash.psp?lascia=fatto+due+volte');
  Self.Step('flash.psp');
  Self.Step('flash.psp');
end;

procedure TSnapshotTests.ApplicationStory;
begin
  Self.Step('applicazione.psp');
  Self.Step('applicazione.psp');
  FVisitor.ClearCookies();
  Self.Step('applicazione.psp');
end;

procedure TSnapshotTests.PagesOfAlways;
const
  Photos: array[0..9] of string = ('dritta.jpg', 'girata.jpg', 'grigia.jpg', 'progressiva.jpg', 'trasparente.png',
    'tavolozza.gif', 'perdita.webp', 'senza-perdita.webp', 'trasparente.webp', 'animata.webp');
  Saved: array[0..7] of string = ('nota.txt', 'dritta.jpg', 'girata.jpg', 'trasparente.webp', 'archivio.zip',
    'grande.bin', 'Zeta.TXT', 'manca.txt');
  Steps: array[0..6] of string = ('crea', 'conferma', 'annulla', 'aperta', 'conta', 'sbagli', 'conta');
  { file, larghezza, altezza }
  Reductions: array[0..14] of string = ('dritta.jpg 200 200', 'girata.jpg 200 200', 'girata.jpg 100 300',
    'trasparente.png 150 150', 'tavolozza.gif 90 120', 'perdita.webp 1000 1000', 'trasparente.webp 64 64',
    'senza-perdita.webp 7 300', 'animata.webp 100 100', 'grigia.jpg 480 320', 'progressiva.jpg 1 1',
    'grande.jpg 1600 1600', 'grande.jpg 200 300', 'progressiva-grande.jpg 300 300', 'cmyk.jpg 200 200');
  Stories: array[0..4] of string = ('sessione', 'token', 'monouso', 'flash', 'applicazione');
var
  Site: TTestSite;
  Images, Name, Text, Current, Wide, High, Unwanted: string;
  Index, Row: Int;
  Names, Words, Lines: TList<string>;
begin
  Self.Open('pagine');
  ForceDirectories(FWork + '/caricati');
  Site := Self.Server(FRepository + '/tests/pagine', ['--dev', '--quiet', '--db=prova=' + FWork + '/prova.sqlite',
    '--log=' + FWork + '/registro.txt', '--uploads=' + FWork + '/caricati']);
  Self.Serve(Site, '/stile.css');
  Self.CompareEach(['costrutti.psp', 'stringhe.psp', 'numeri.psp', 'array.psp', 'booleani.psp', 'prova-try.psp', 'date.psp',
    'date-tipi.psp', 'include.psp', 'oggetti.psp?nome=Ada&testo=a%20b%26c+d%C3%A8', 'stato.psp', 'rimanda.psp',
    'rimanda-per-sempre.psp', 'finisce.psp', 'errore-compilazione.psp', 'errore-esecuzione.psp', 'errore-incluso.psp',
    'errore-traduzione.psp', 'utf8.psp', 'utilita.psp', 'controlli.psp', 'qr.psp', 'registro.psp', 'numeri-formati.psp',
    'divisione.psp', 'risorse.psp', 'stile.css', 'manca.psp', 'before.psp', 'parti/testa.inc', '_riservata/segreta.psp', '../psptests.pas']);

  { moduli inviati, cookie, metodi }
  Self.Compare('modulo.psp?nome=query&colore=rosso&colore=verde');
  Self.CompareSent('modulo.psp?nome=query&colore=rosso&colore=verde', ['-d',
    'nome=Ada+Lovelace&citta=Londra&scelta=uno&scelta=due&scelta=tre&testo=a%26b%3Dc+%C3%A8+%3Cb%3E']);
  Self.CompareSent('modulo.psp', ['-d', 'scelta=sola&vuoto=&senzauguale']);
  Self.CompareSent('modulo.psp', ['-d', '']);
  { un corpo JSON: i suoi campi dove stanno quelli di un modulo; uno che non si legge è un 400 }
  Self.CompareSent('modulo.psp', ['-H', 'Content-Type: application/json', '-d',
    '{"nome": "Ada \"Lovelace\"", "citta": "Londra", "scelta": ["uno", "due"], "testo": "a&b=c è <b>", "vuoto": null, "quanti": 3, "si": true}']);
  Self.CompareSent('modulo.psp', ['-H', 'Content-Type: application/json; charset=utf-8', '-d', '{"nome": ']);
  Self.Compare('cookie.psp');
  Self.CompareSent('cookie.psp', ['-H', 'Cookie: gusto=limone; altro=x=y']);
  Self.Compare('cookie-rifiutato.psp');
  Self.Compare('senza-cache.psp');
  Self.CompareSent('stile.css', ['-d', 'a=1']);
  Self.CompareSent('costrutti.psp', ['-X', 'DELETE']);
  { l'indirizzo del visitatore: senza --trust-proxy ciò che dice X-Forwarded-For non conta }
  Self.Compare('indirizzo.psp');
  Self.CompareSent('indirizzo.psp', ['-H', 'X-Forwarded-For: 203.0.113.7']);
  Self.CompareSent('indirizzo.psp?cookie=1', ['-H', 'X-Forwarded-Proto: https']);
  Self.CompareSent('stile.css', ['-X', 'DELETE']);
  { dati: ogni server ha la sua base SQLite, vuota all'avvio (--db=prova=…) }
  Self.Compare('dati.psp');
  Self.Compare('dati.psp');
  Self.Compare('dati-query.psp');
  Self.Compare('dati-query.psp');
  for Index := 0 to 6 do
    Self.Compare('dati-transazione.psp?passo=' + Steps[Index]);
  Self.Compare('date-dati.psp');
  Self.Compare('errore-dati.psp');
  Self.Compare('errore-dati-fine.psp');
  Self.Compare('dati-transazione.psp?passo=dopo-l-errore');

  { ---- file caricati: ogni server ha la sua cartella (--uploads), vuota all'avvio ---- }
  Images := FRepository + '/tests/immagini';
  PutFile(FWork + '/nota.txt', 'solo testo' + #10);
  PutFile(FWork + '/vuoto.bin', '');
  PutFile(FWork + '/finto.pdf', '%PDF-1.4 finto');
  PutFile(FWork + '/finto.zip', 'PK' + #3#4 + ' finto');
  PutFile(FWork + '/cattiva.psp', '<% Write(1); %>');
  { (300 000 byte sempre uguali: la sua impronta è nelle attese) }
  PutFile(FWork + '/grande.bin', CountingBytes(300000));
  PutFile(FWork + '/acapo.txt', #13#10);
  Self.CompareSent('caricati.psp?salva=1&q=x', ['-F', 'allegato=@' + FWork + '/nota.txt', '-F', 'testo=ciao']);
  for Index := 0 to 9 do
    Self.CompareSent('caricati.psp?salva=1', ['-F', 'foto=@' + Images + '/' + Photos[Index]]);
  { due file nello stesso campo e un campo ripetuto: nell'ordine d'invio }
  Self.CompareSent('caricati.psp', ['-F', 'allegato=@' + FWork + '/nota.txt;filename=a.txt', '-F',
    'allegato=@' + FWork + '/finto.pdf', '-F', 'testo=uno', '-F', 'testo=due']);
  { nomi ostili: cartelle, barre rovesciate, punto iniziale, lettere accentate, una pagina, virgolette }
  Self.CompareSent('caricati.psp?salva=1', ['-F', 'allegato=@' + FWork + '/nota.txt;filename=../../etc/passwd', '-F',
    'b=@' + FWork + '/nota.txt;filename=C:\Users\ada\foto bella.JPG', '-F',
    'c=@' + FWork + '/nota.txt;filename=.htaccess', '-F', 'd=@' + FWork + '/nota.txt;filename=città è.txt', '-F',
    'e=@' + FWork + '/cattiva.psp', '-F', 'f=@' + FWork + '/nota.txt;filename=a"b.txt']);
  { un file vuoto è un file (e si salva, vuoto); un campo file senza nome è un campo; campo vuoto }
  Self.CompareSent('caricati.psp?salva=1', ['-F', 'allegato=@' + FWork + '/vuoto.bin', '-F',
    'senza=@' + FWork + '/nota.txt;filename=', '-F', 'vuoto=']);
  { un doppione non si sovrascrive; nome scelto dalla pagina; nomi rifiutati }
  Self.CompareSent('caricati.psp?salva=1', ['-F', 'allegato=@' + FWork + '/nota.txt']);
  Self.CompareSent('caricati.psp?salva=1&come=archivio.zip', ['-F', 'allegato=@' + FWork + '/finto.zip']);
  Self.CompareSent('caricati.psp?salva=1&come=Zeta.TXT', ['-F', 'allegato=@' + FWork + '/nota.txt']);
  Self.CompareSent('caricati.psp?salva=1&come=..%2Ffuori.txt', ['-F', 'allegato=@' + FWork + '/nota.txt']);
  Self.CompareSent('caricati.psp?salva=1&come=pagina.psp', ['-F', 'allegato=@' + FWork + '/nota.txt']);
  Self.CompareSent('caricati.psp?salva=1', ['-F', 'allegato=@' + FWork + '/grande.bin']);
  { il tipo dichiarato è una bugia, quello vero viene dai byte }
  Self.CompareSent('caricati.psp', ['-F', 'allegato=@' + FWork + '/nota.txt;type=image/png;filename=finta.png']);
  Self.CompareSent('caricati.psp', ['-F', 'testo=solo']);
  Self.CompareSent('caricati.psp', ['-d', 'testo=solo']);
  { un file di due soli byte (un a capo), che fcl-web scarterebbe }
  Self.CompareSent('caricati.psp?salva=1', ['-F', 'allegato=@' + FWork + '/acapo.txt']);
  { corpi fatti a mano. Non interi (400): confine sbagliato, senza chiusura, testo prima del confine,
    senza confine dichiarato. Interi: parti senza intestazioni, confine fra virgolette o seguito da un
    altro parametro, nessuna parte, corpo vuoto }
  Self.CompareSent('caricati.psp', ['-H', 'Content-Type: multipart/form-data; boundary=XYZ', '--data-binary',
    'prima'#13#10'--XYZ'#13#10'Content-Disposition: form-data; name="testo"'#13#10#13#10'ciao'#13#10'--XYZ--'#13#10]);
  Self.CompareSent('caricati.psp', ['-H', 'Content-Type: multipart/form-data; boundary=XYZ; charset=utf-8',
    '--data-binary',
    '--XYZ'#13#10'Content-Disposition: form-data; name="testo"'#13#10#13#10'ciao'#13#10'--XYZ'#13#10'Content-Disposition: form-data; name="allegato"; filename="p.txt"'#13#10#13#10'corpo'#13#10'--XYZ--'#13#10]);
  Self.CompareSent('caricati.psp', ['-H', 'Content-Type: multipart/form-data; boundary=XYZ', '--data-binary',
    '--XYZ--'#13#10]);
  Self.CompareSent('stile.css', ['-H', 'Content-Type: multipart/form-data; boundary=XYZ', '--data-binary', 'tronco']);
  Self.CompareSent('manca.psp', ['-H', 'Content-Type: multipart/form-data; boundary=XYZ', '--data-binary', 'tronco']);
  Self.CompareSent('caricati.psp', ['-H', 'Content-Type: multipart/form-data; boundary=XYZ', '--data-binary',
    '--ABC'#13#10'Content-Disposition: form-data; name="testo"'#13#10#13#10'ciao'#13#10'--ABC--'#13#10]);
  Self.CompareSent('caricati.psp', ['-H', 'Content-Type: multipart/form-data; boundary=XYZ', '--data-binary',
    '--XYZ'#13#10'Content-Disposition: form-data; name="testo"'#13#10#13#10'ciao'#13#10'--XYZ'#13#10'Content-Disposition: form-data; name="allegato"; filename="t.txt"'#13#10'Content-Type: text/plain'#13#10#13#10'contenuto senza fine']);
  Self.CompareSent('caricati.psp', ['-H', 'Content-Type: multipart/form-data; boundary=XYZ', '--data-binary',
    '--XYZ'#13#10'Content-Type: text/plain'#13#10#13#10'orfano'#13#10'--XYZ'#13#10'Content-Disposition: form-data; name="allegato"; filename="senza-tipo.txt"'#13#10#13#10'corpo'#13#10'--XYZ'#13#10'Content-Disposition: form-data; name=testo'#13#10#13#10'senza virgolette'#13#10'--XYZ--'#13#10]);
  Self.CompareSent('caricati.psp', ['-H', 'Content-Type: multipart/form-data; boundary="X Y"', '--data-binary',
    '--X Y'#13#10'Content-Disposition: form-data; name="allegato"; filename="righe.txt"'#13#10#13#10'uno'#13#10'--X'#13#10#13#10'due'#13#10#13#10'--X Y'#13#10'content-disposition: form-data; name="testo"'#13#10#13#10'valore'#13#10'--X Y--'#13#10]);
  Self.CompareSent('caricati.psp', ['-H', 'Content-Type: multipart/form-data; boundary=XYZ', '--data-binary', '']);
  Self.CompareSent('caricati.psp', ['-H', 'Content-Type: multipart/form-data', '--data-binary', 'abc']);
  { ciò che è stato salvato: elenco, tipo e misure, rilettura, cancellazione }
  Self.Compare('caricati-elenco.psp');
  for Index := 0 to 7 do
    Self.Compare('caricati-manda.psp?nome=' + Saved[Index]);
  Self.Compare('caricati-manda.psp?nome=nota.txt&prima=1');
  Self.Compare('caricati-manda.psp?nome=..%2Fpsptests.pas');
  Self.Compare('errore-manda.psp');
  Self.Compare('caricati-elenco.psp?cancella=archivio.zip');
  Self.Compare('caricati-elenco.psp?cancella=archivio.zip');
  { la cartella: i file salvati, con i loro byte e i loro permessi }
  Names := Listed(FWork + '/caricati');
  Text := '';
  for Index := 0 to Names.Count - 1 do
  begin
    Current := FWork + '/caricati/' + Names[Index];
    Text := Text + Permissions(Current) + ' ' + IntToStr(Length(FileText(Current))) + ' ' + Fingerprint(Current) + ' '
      + Names[Index] + #10;
  end;
  Self.Check('file salvati: ' + IntToStr(Names.Count) + ' file, byte e permessi di sempre');
  Self.Expect(Names.Count >= 20, 'i file sono ' + IntToStr(Names.Count) + ', attesi almeno 20');
  Self.Matches('caricati/cartella.txt', Text);

  { ---- riduzione delle immagini: le risposte, e dei file ridotti nome, tipo e misure (i byte dipendono
    dalla versione di libgd) ---- }
  for Index := 0 to 14 do
  begin
    Words := LinesOf(ReplaceAll(Reductions[Index], ' ', #10));
    Name := Words[0];
    Wide := Words[1];
    High := Words[2];
    Self.CompareSent('immagini.psp?base=' + Copy(Name, 0, Pos('.', Name)) + Wide + '&larga=' + Wide + '&alta=' + High,
      ['-F', 'foto=@' + Images + '/' + Name]);
  end;
  Self.CompareSent('immagini.psp?base=testo&larga=100&alta=100', ['-F', 'foto=@' + FWork + '/nota.txt']);
  PutFile(FWork + '/tronca.jpg', Copy(FileText(Images + '/dritta.jpg'), 0, 3000));
  Self.CompareSent('immagini.psp?base=tronca&larga=100&alta=100', ['-F', 'foto=@' + FWork + '/tronca.jpg']);
  Self.Compare('immagini.psp?base=niente&larga=100&alta=100');
  Names := Listed(FWork + '/caricati');
  Text := '';
  Row := 0;
  for Index := 0 to Names.Count - 1 do
    if HasMatch(Names[Index], '-[rtde]\.(jpg|jpeg|png)$') then
    begin
      Text := Text + Names[Index] + ' ' + PictureShown(FWork + '/caricati/' + Names[Index]) + #10;
      Row := Row + 1;
    end;
  Self.Check('immagini ridotte: ' + IntToStr(Row) + ' file con i nomi, il tipo e le misure di sempre');
  Self.Expect(Row >= 60, 'i file ridotti sono ' + IntToStr(Row) + ', attesi almeno 60');
  Self.Matches('caricati/ridotte.txt', Text);

  { ---- scambi di più richieste: sessioni, token dei moduli, messaggi «flash», Application ---- }
  for Index := 0 to 4 do
  begin
    Self.NewStory();
    case Index of
      0: Self.SessionStory();
      1: Self.TokenStory();
      2: Self.OnceStory();
      3: Self.FlashStory();
    else
      Self.ApplicationStory();
    end;
    Text := Self.Story();
    { un 500 va bene solo dove è voluto: le pagine sessione-errore con un caso }
    Unwanted := '';
    Lines := LinesOf(Text);
    for Row := 0 to Lines.Count - 1 do
      if (Pos('stato: 500', Lines[Row]) >= 0) and not HasMatch(Lines[Row], 'sessione-errore\.psp\?caso=[a-z]* *stato: 500') then
        Unwanted := Unwanted + Lines[Row] + ' ';
    Self.Check('scambio ' + Stories[Index] + ' (' + IntToStr(MatchCount(Text, '^--- ')) + ' richieste)');
    if Unwanted <> '' then
      Self.Expect(False, '500 non voluto: ' + Unwanted)
    else
      Self.Matches('scambi/' + Stories[Index] + '.txt', Text);
  end;
  Site.Stop();

  { il registro delle richieste (--log): le righe di sempre, tolti l'ora, i millisecondi e il testo
    dell'errore (restano file, riga e colonna) }
  Text := FileText(FWork + '/registro.txt');
  Text := ReplacedOnceALine(Text, '^[0-9-]{10}T[0-9:]{8} ', '');
  Text := ReplacedOnceALine(Text, ' [0-9]+ms ', ' ');
  Text := ReplacedOnceALine(Text, '( "[^"(]*\([0-9]+,[0-9]+\): errore di [a-z]+).*$', '$1');
  Row := LinesOf(Text).Count;
  Self.Check('registro: ' + IntToStr(Row) + ' righe, quelle di sempre');
  Self.Expect(Row > 50, 'le righe del registro sono ' + IntToStr(Row) + ', attese più di 50');
  Self.Matches('registro.txt', Text);
  Self.Done();
end;

{ Uno strumento di tools/ in Python: ciò che scrive. }
function TSnapshotTests.Tool(const Arguments: array of string): string;
var
  ExitCode, Index: Int;
  Command: TList<string>;
begin
  Command := TList<string>.Create();
  Command.Add('python3');
  Command.Add(FTools + '/' + Arguments[0]);
  for Index := 1 to High(Arguments) do
    Command.Add(Arguments[Index]);
  Result := CommandOutputOf(Command, ExitCode);
end;

{ Un sito che non si avvia bene non parte: l'avvio deve finire da sé, e non con 0. }
procedure TSnapshotTests.NotStarting(const Description, Root: string; const Options: array of string);
var
  Site: TTestSite;
  ExitCode: Int;
begin
  Site := Self.Server(Root, Options);
  Site.Start();
  ExitCode := Site.WaitExit(5000);
  Site.Stop();
  Self.Check('non parte: ' + Description);
  Self.Expect(ExitCode > 0, 'il server è partito (esito ' + IntToStr(ExitCode) + ')');
end;

(* Una richiesta del visitatore a un sito con controller e viste: stato, intestazioni che contano e
  corpo, senza ciò che cambia da una volta all'altra (token dei moduli, ora in cui una cosa è stata
  scritta). Con «-o» fra le opzioni il corpo non si confronta: per HEAD e per i file. *)
procedure TSnapshotTests.TurnWith(const Address: string; Request: TCurlRequest);
var
  Response: TTestResponse;
  Title, Lines, Body: string;
begin
  Response := CurlSend(FVisitor, Address, Request);
  FLast := Response;
  Title := '--- /' + Address + ' ';
  if Request.OptionCount > 0 then
    Title := Title + '[' + IntToStr(Request.OptionCount) + ' opzioni]';
  Self.Say(Title + ' stato: ' + StatusShown(Response));
  Lines := HeaderLines(Response, 'content-type location allow set-cookie', True, True);
  FStory.Append(SortedLines(ReplacedOnceALine(Lines, '=[0-9a-f]{32,}', '=…')));
  if Request.BodyWanted then
  begin
    Body := Replaced(Response.Body, 'value="[0-9a-f]{32,}"', 'value="…"');
    FStory.Append(Replaced(Body, '[0-9]{4}-[0-9]{2}-[0-9]{2} [0-9]{2}:[0-9]{2}(:[0-9]{2})?', 'DATA ORA'));
  end;
  FStory.Append(#10);
end;

procedure TSnapshotTests.Turn(const Address: string);
begin
  Self.TurnWith(Address, TCurlRequest.Create());
end;

procedure TSnapshotTests.TurnSent(const Address: string; const Options: array of string);
begin
  Self.TurnWith(Address, ParseCurl(Options));
end;

procedure TSnapshotTests.TurnEach(const Addresses: array of string);
var
  Index: Int;
begin
  for Index := 0 to High(Addresses) do
    Self.Turn(Addresses[Index]);
end;

procedure TSnapshotTests.TurnEachUnseen(const Addresses: array of string);
var
  Index: Int;
begin
  for Index := 0 to High(Addresses) do
    Self.TurnSent(Addresses[Index], ['-o', '/dev/null']);
end;

{ Il token dei moduli com'è scritto in una pagina. }
function TSnapshotTests.TokenOf(const Address: string): string;
var
  Field: string;
begin
  Field := FirstMatch(CurlSend(FVisitor, Address, TCurlRequest.Create()).Body, 'name="token" value="[0-9a-f]*"');
  Result := TextBetween(Field, 'value="', '"');
end;

{ Un modulo col token in vigore: campi «nome=valore». }
procedure TSnapshotTests.Submit(const Address: string; const Fields: array of string);
var
  Options: TList<string>;
  Index: Int;
begin
  Options := TList<string>.Create();
  Options.Add('--data-urlencode');
  Options.Add('token=' + FToken);
  for Index := 0 to High(Fields) do
  begin
    Options.Add('--data-urlencode');
    Options.Add(Fields[Index]);
  end;
  Self.TurnWith(Address, ParseCurlList(Options));
end;

{ Un modulo col solo token. }
procedure TSnapshotTests.Press(const Address: string);
begin
  Self.TurnSent(Address, ['--data-urlencode', 'token=' + FToken]);
end;

{ Una foto dal modulo del prodotto della bottega. }
procedure TSnapshotTests.Upload(Product: Int; const FileName, FileType: string);
begin
  Self.TurnSent('admin/prodotti/' + IntToStr(Product), ['-F', 'token=' + FToken, '-F', 'azione=foto', '-F',
    'foto=@' + FileName + ';type=' + FileType]);
end;

{ I file caricati nella bottega con le loro misure: i byte dipendono dalla versione di libgd,
  larghezza e altezza no. }
procedure TSnapshotTests.Sizes;
var
  Names: TList<string>;
  Index: Int;
begin
  Names := Listed(FWork + '/bottega-caricati');
  for Index := 0 to Names.Count - 1 do
    Self.Say('file ' + Names[Index] + ' ' + PictureSize(FWork + '/bottega-caricati/' + Names[Index]));
end;

{ Le lettere scritte dalla bottega, una per riga (tools/folder_letters.py). }
function TSnapshotTests.Letters: string;
begin
  Result := Self.Tool(['folder_letters.py', FWork + '/bottega-posta']);
end;

{ Lo scambio di un visitatore col negozio (oggetti del sito nelle pagine). }
procedure TSnapshotTests.SiteObjects;
var
  Site: TTestSite;
  Text: string;
begin
  Self.Open('oggetti');
  Site := Self.NewSite(FRepository + '/examples/negozio/target/negozio');
  Site.Option('--root=' + FRepository + '/tests/pagine-oggetti');
  Site.Option('--dev');
  Site.Option('--quiet');
  Self.Serve(Site, '/oggetti.psp');
  Self.NewStory();
  Self.Step('oggetti.psp');
  Self.Step('oggetti.psp?azione=aggiungi&articolo=pane&quanti=3');
  Self.Step('oggetti.psp?azione=aggiungi&articolo=caff%C3%A8&quanti=2');
  Self.Step('oggetti.psp?azione=aggiungi&articolo=pane');
  Self.StepSent('oggetti.psp?azione=modulo', ['-d', 'articolo=latte', '-d', 'quanti=4']);
  Self.StepSent('oggetti.psp?azione=modulo', ['-d', 'articolo=finto']);
  Self.Step('oggetti.psp?azione=presi');
  Self.Step('oggetti.psp?azione=prezzo&articolo=pane');
  Self.Step('oggetti.psp?azione=valuta&valore=CHF');
  Self.Step('errore-oggetto.psp');
  Self.Step('oggetti.psp');
  Self.Step('oggetti.psp?azione=svuota');
  { un altro visitatore: carrello vuoto, ma il listino condiviso è quello cambiato }
  FVisitor.ClearCookies();
  Self.Step('oggetti.psp');
  Text := Self.Story();
  Site.Stop();
  Self.Check('scambio oggetti del sito (' + IntToStr(MatchCount(Text, '^--- ')) + ' richieste)');
  Self.Expect(Pos('pezzi 10 righe 3', Text) >= 0, 'manca «pezzi 10 righe 3»');
  Self.Expect(HasMatch(Text, 'totale .* CHF'), 'manca un totale in CHF');
  Self.Expect(Pos('errore di esecuzione', Text) >= 0, 'manca l''errore di esecuzione voluto');
  Self.Matches('oggetti.txt', Text);
  Self.Done();
end;

{ Controller e viste: lo scheletro con la sua radice, le sue viste e una base nuova. }
procedure TSnapshotTests.ControllersAndViews;
var
  Site: TTestSite;
  Folder, Text: string;
begin
  Self.Open('scheletro');
  Folder := FRepository + '/examples/scheletro';
  Site := Self.NewSite(Folder + '/target/scheletro');
  Site.Option('--root=' + Folder + '/www');
  Site.Option('--views=' + Folder + '/views');
  Site.Option('--context=' + Folder + '/context.xml');
  Site.Option('--dev');
  Site.Option('--quiet');
  Site.Option('--db=scheletro=' + FWork + '/scheletro.sqlite');
  Self.Serve(Site, '/stile.css');
  Self.NewStory();
  Self.Turn('');
  Self.TurnSent('', ['-d', 'titolo=Intruso']);
  FToken := Self.TokenOf('');
  Self.Submit('', ['titolo=', 'testo=da non perdere <b>']);
  Self.Submit('', ['titolo=Latte & <pane>', 'testo=Domani mattina']);
  Self.Submit('', ['titolo=  Secondo  ', 'testo=']);
  Self.Turn('nota/1');
  Self.Turn('nota/1');
  Self.Turn('nota/1?id=2');
  Self.Turn('');
  Self.Turn('nota/99');
  Self.Turn('nota/abc');
  Self.Turn('nota/1/altro');
  Self.Turn('nota');
  Self.Turn('home.psp');
  Self.Turn('before.psp');
  Self.Turn('parti/testa.inc');
  Self.TurnSent('stile.css', ['-o', '/dev/null']);
  Self.TurnSent('', ['-X', 'PUT']);
  Self.TurnSent('nota/1', ['-X', 'DELETE']);
  Self.TurnSent('', ['-I', '-o', '/dev/null']);
  Self.TurnSent('nota/1', ['-d', 'token=sbagliato']);
  Self.Press('nota/1');
  Self.Press('nota/1');
  Self.Turn('');
  Self.Turn('');
  Text := Self.Story();
  Site.Stop();
  Self.Check('scambio controller e viste (' + IntToStr(MatchCount(Text, '^--- ')) + ' richieste)');
  Self.Expect(Pos('Appunto salvato', Text) >= 0, 'manca «Appunto salvato»');
  Self.Expect(Pos('Appunto tolto', Text) >= 0, 'manca «Appunto tolto»');
  Self.Expect(Pos('stato: 403', Text) >= 0, 'manca un 403');
  Self.Expect(Pos('stato: 405', Text) >= 0, 'manca un 405');
  Self.Expect(Pos('Scrivi un titolo', Text) >= 0, 'manca «Scrivi un titolo»');
  Self.Expect(Pos('stato: 500', Text) < 0, 'c''è un 500');
  Self.Matches('scheletro.txt', Text);
  Self.Done();
end;

{ Ciò che nella bottega cambia da una volta all'altra: il disegno del codice QR, la chiave e i codici
  del secondo fattore, il token del collegamento per la parola nuova, e il giorno (date scritte per
  esteso o in cifre, l'anno nel codice degli ordini). }
function WithoutTheDay(const Text: string): string;
begin
  Result := ReplacedOnceALine(Text, '(aria-label="Codice QR">.*<path fill="#000" d=")[^"]*', '$1DISEGNO');
  Result := ReplacedOnceALine(Result, '(<code id="segreto">)[A-Z2-7]{32}', '$1CHIAVE');
  Result := ReplacedOnceALine(Result, 'secret=[A-Z2-7]{32}', 'secret=CHIAVE');
  Result := ReplacedOnceALine(Result, '(<code id="codici-riserva">)[^<]*', '$1CODICI');
  Result := Replaced(Result, '[0-9a-f]{64}', 'COLLEGAMENTO');
  Result := Replaced(Result, 'BT[0-9]{4}-', 'BTANNO-');
  Result := Replaced(Result, 'bt[0-9]{4}-', 'btanno-');
  Result := Replaced(Result, '[0-9]{4}-[0-9]{2}-[0-9]{2}', 'DATA');
  Result := Replaced(Result, '[0-9]{1,2}/[0-9]{1,2}/[0-9]{4}', 'DATA');
  Result := Replaced(Result, '[0-9]{1,2} (gennaio|febbraio|marzo|aprile|maggio|giugno|luglio|agosto|settembre|ottobre|novembre|dicembre) [0-9]{4}', 'DATA');
end;

{ Un sito intero con controller e viste: la bottega dall'home all'area riservata, oltre 400
  richieste: pagine, lettere e righe della base di sempre. Le attese sono un'istantanea del sito (non
  vengono dalla versione Free Pascal, che aveva altre viste): dopo un cambio voluto si registrano. }
procedure TSnapshotTests.TheShop;
var
  Site: TTestSite;
  Folder, Images, Code, Secret, LongSecret, Text, Clean, Mail, Rows: string;
  Found: TList<string>;
begin
  Self.Open('bottega');
  Folder := FRepository + '/examples/bottega';
  Images := FRepository + '/tests/immagini';
  LongSecret := Repeated('a', 64);
  ForceDirectories(FWork + '/bottega-posta');
  ForceDirectories(FWork + '/bottega-caricati');
  Site := Self.NewSite(Folder + '/target/bottega');
  { l'amministratore del confronto: nome e parola valgono solo per questo server }
  Site.Environment('BOTTEGA_ADMIN', 'confronto');
  Site.Environment('BOTTEGA_ADMIN_PASSWORD', 'parola-solo-per-il-confronto');
  Site.Option('--root=' + Folder + '/www');
  Site.Option('--views=' + Folder + '/views');
  Site.Option('--context=' + Folder + '/context.xml');
  Site.Option('--db=bottega=' + FWork + '/bottega.sqlite');
  Site.Option('--mail=dir:' + FWork + '/bottega-posta');
  Site.Option('--mail-from=bottega@example.com');
  Site.Option('--uploads=' + FWork + '/bottega-caricati');
  Site.Option('--public-url=https://bottega.example');
  Site.Option('--quiet');
  Self.Serve(Site, '/stile.css');
  Self.NewStory();
  { catalogo: home, categorie a pagine e ordinate, schede coi tre indirizzi, listino, foto disegnate }
  Self.TurnEach(['', 'categoria/cucina', 'categoria/cucina?o=prezzo&p=2', 'categoria/cucina?o=prezzo-giu',
    'categoria/giardino?o=nome', 'categoria/cucina?o=boh&p=99', 'categoria/cucina?p=-3', 'categoria/nessuna',
    'cucina/padella-in-ferro-28-cm', 'cucina/padella-in-ferro-28-cm?foto=3', 'cucina/padella-in-ferro-28-cm?foto=77',
    'prodotto/1', 'prodotto/1?foto=2', 'prodotto/padella-in-ferro-28-cm', 'prodotto/99999', 'prodotto/0',
    'prodotto/-4', 'prodotto/%2B5', 'prodotto/%241F', 'prodotto/%205', 'prodotto/12345678901',
    'giardino/padella-in-ferro-28-cm', 'cucina/nessuno', 'listino', 'listino?o=prezzo&d=giu&p=2',
    'listino?o=categoria', 'listino?o=giacenza&d=giu', 'listino?o=boh&p=99', 'foto/1/1', 'foto/1/2', 'foto/1/3',
    'foto/1/4', 'foto/1/9', 'foto/7/3', 'foto/23/3', 'foto/41/4', 'foto/1/1/mini', 'foto/99999/1', 'foto/abc/1',
    'global.psp', 'home.psp', 'before.psp', 'parti/testa.inc', 'boh', 'uno/due/tre', 'sitemap.xml', 'robots.txt']);
  Self.TurnSent('stile.css', ['-o', '/dev/null']);
  Self.TurnSent('bottega.js', ['-o', '/dev/null']);
  Self.TurnSent('', ['-X', 'PUT']);
  Self.TurnSent('carrello', ['-X', 'DELETE']);
  Self.TurnSent('', ['-I', '-o', '/dev/null']);
  Self.TurnSent('boh', ['-X', 'POST']);
  { carrello: dal modulo e da JavaScript }
  Self.Turn('carrello');
  Self.TurnSent('carrello', ['-d', 'azione=aggiungi', '-d', 'id=1']);
  Self.TurnSent('api/carrello', ['-d', 'id=1']);
  FToken := Self.TokenOf('cucina/padella-in-ferro-28-cm');
  Self.Submit('carrello', ['azione=aggiungi', 'id=1', 'quanti=2']);
  Self.Submit('carrello', ['azione=aggiungi', 'id=3', 'quanti=999']);
  Self.Turn('carrello');
  Self.Turn('carrello');
  Self.Submit('carrello', ['azione=cambia', 'id=1', 'quanti=1']);
  Self.Submit('carrello', ['azione=cambia', 'id=3', 'quanti=-2']);
  Self.Submit('carrello', ['azione=aggiungi', 'id=99999']);
  Self.Turn('carrello');
  Self.Submit('carrello', ['azione=togli', 'id=1']);
  Self.Submit('carrello', ['azione=boh', 'id=1']);
  Self.Submit('api/carrello', ['id=2', 'quanti=3']);
  Self.Submit('api/carrello', ['id=2']);
  Self.Submit('api/carrello', ['id=abc', 'quanti=1']);
  Self.Submit('api/carrello', ['id=5', 'quanti=100000']);
  Self.Turn('carrello');
  Self.Turn('');
  { i dati del cliente: sbagliati, poi giusti }
  Self.Turn('conferma');
  Self.Turn('checkout');
  Self.Press('checkout');
  Self.Submit('checkout', ['nome=Anna', 'cognome=Bianchi', 'email=non-valida', 'indirizzo=Via Roma 1',
    'citta=Torino', 'paese=IT', 'cap=1012', 'provincia=t']);
  Self.Submit('checkout', ['nome=Anna', 'cognome=Bianchi', 'email=anna@example.com', 'indirizzo=Via Roma 1',
    'citta=Torino', 'paese=XX', 'cap=10121']);
  Self.Submit('checkout', ['nome=Anna', 'cognome=Bianchi', 'email=anna@example.com', 'indirizzo=Via Roma 1',
    'citta=Parigi', 'paese=FR', 'cap=75001-ABCDEFGH']);
  Self.Submit('checkout', ['nome=Anna <b>', 'cognome=Bianchi & "figli"', 'email=anna@example.com',
    'telefono=011 555', 'indirizzo=Via Roma 1', 'citta=Palermo', 'paese=IT', 'cap=90100', 'provincia=pa',
    'note=Suonare due volte']);
  Self.Turn('checkout');
  Self.Turn('conferma');
  Self.Press('conferma');
  Self.Submit('conferma', ['sped=inventata', 'modo=carta']);
  Self.Submit('conferma', ['sped=ritiro', 'modo=contrassegno']);
  Self.Submit('conferma', ['sped=standard', 'modo=contrassegno']);
  Code := Copy(FLast.Header('Location'), Pos('/grazie/', FLast.Header('Location')) + 8, 100);
  Self.Turn('grazie/' + Code);
  Self.Turn('grazie/BT0000-00000');
  Self.Turn('carrello');
  Self.Turn('checkout');
  Self.Turn('conferma');
  Self.Turn('listino?o=giacenza');
  { un altro visitatore non vede quell'ordine }
  Self.Say('altro visitatore: ' + StatusShown(CurlSend(FPlain, 'grazie/' + Code, TCurlRequest.Create())));
  { area riservata: guardia, accesso, ordini }
  Self.TurnEach(['admin', 'admin/ordini', 'admin/prodotti/2', 'admin/boh', 'administrator', 'admin/entra',
    'admin/recupera', 'admin/reimposta/abc', 'admin/reimposta/' + LongSecret, 'admin/utenti',
    'admin/registro', 'admin/profilo']);
  FToken := Self.TokenOf('admin/entra');
  Self.Submit('admin/entra', ['nome=confronto', 'parola=sbagliata']);
  Self.Submit('admin/entra', ['nome=nessuno', 'parola=parola-solo-per-il-confronto']);
  Self.Submit('admin/entra', ['nome= Confronto ', 'parola=parola-solo-per-il-confronto']);
  { il secondo fattore, obbligatorio per chi comanda: data la parola non è dentro, può solo attivarlo }
  { (la chiave e i codici di riserva cambiano ogni volta: li toglie senza_giorno) }
  Self.TurnEach(['admin/ordini', 'admin/codice', 'admin/attiva']);
  Self.Submit('admin/attiva', ['codice=000000']);
  Self.Submit('admin/attiva', ['codice=' + Trim(Self.Tool(['codice.py', FWork + '/bottega.sqlite', 'confronto']))]);
  Self.Turn('admin/profilo');
  Self.Turn('admin/attiva');
  FToken := Self.TokenOf('admin/ordini');
  Self.TurnEach(['admin/entra', 'admin/ordini', 'admin/ordini?o=totale&d=giu', 'admin/ordini?o=codice',
    'admin/ordini?o=stato&p=9', 'admin/ordini/' + Code, 'admin/ordini/BT0000-99999']);
  Self.TurnSent('admin/ordini/' + Code, ['-d', 'stato=annullato']);
  Self.Submit('admin/ordini/' + Code, ['stato=spedito']);
  Self.Submit('admin/ordini/' + Code, ['stato=regalato']);
  Self.Submit('admin/ordini/BT0000-99999', ['stato=spedito']);
  Self.Turn('admin/ordini/' + Code);
  Self.TurnSent('admin/ordini', ['-X', 'PUT']);
  { prodotti: tabella, modulo, dati sbagliati, creazione, modifica, fuori vendita }
  Self.TurnEach(['admin/prodotti', 'admin/prodotti?o=prezzo&d=giu&p=2', 'admin/prodotti?o=boh&p=99',
    'admin/prodotti?continua=7', 'admin/prodotti/nuovo', 'admin/prodotti/1', 'admin/prodotti/99999',
    'admin/prodotti/abc', 'admin/prodotti/%201']);
  Self.TurnSent('admin/prodotti/1', ['-d', 'nome=Senza-token']);
  Self.Submit('admin/prodotti/nuovo', ['nome=']);
  Self.Submit('admin/prodotti/nuovo', ['nome=', 'categoria=99', 'prezzo=gratis', 'giacenza=-1', 'peso=x',
    'colore=rosso']);
  Self.Submit('admin/prodotti/nuovo', ['nome=Brocca <di> vetro & "sughero"', 'descrizione=Un litro.', 'categoria=1',
    'prezzo=18,5', 'giacenza=7', 'peso=640', 'colore=#A0C0E0']);
  Self.Submit('admin/prodotti/nuovo', ['nome=Padella in ferro 28 cm', 'categoria=2', 'prezzo=12.00', 'giacenza=0100',
    'peso=0', 'colore=#123456']);
  Self.Submit('admin/prodotti/nuovo', ['nome=Senza prezzo', 'categoria=1', 'prezzo=0', 'giacenza=123456',
    'peso=1234567', 'colore=#12345']);
  Self.Turn('admin/prodotti/41');
  Self.Turn('prodotto/41');
  Self.Submit('admin/prodotti/41', ['nome=Brocca di vetro', 'descrizione=Un litro abbondante.', 'categoria=1',
    'prezzo=19', 'giacenza=6', 'peso=650', 'colore=#a0c0e0', 'in_vendita=1']);
  Self.Submit('admin/prodotti/41', ['nome=Brocca di vetro', 'categoria=1', 'prezzo=19,90', 'giacenza=6', 'peso=650',
    'colore=#a0c0e0', 'in_vendita=1']);
  Self.Submit('admin/prodotti/2', ['nome=Tagliere in ulivo', 'categoria=1', 'prezzo=34', 'giacenza=22', 'peso=900',
    'colore=#b08552']);
  Self.Submit('admin/prodotti/99999', ['nome=Nessuno', 'categoria=1', 'prezzo=1', 'giacenza=1', 'peso=1',
    'colore=#000000']);
  Self.TurnEach(['prodotto/41', 'cucina/brocca-di-vetro-sughero', 'prodotto/2', 'categoria/cucina?o=nome',
    'admin/prodotti?o=giacenza']);
  { foto: caricate (JPEG, PNG, WebP), rifiutate, spostate, rifatte, tolte; dei file contano nomi e misure }
  Self.Upload(1, Images + '/dritta.jpg', 'image/jpeg');
  Self.Upload(1, Images + '/girata.jpg', 'image/jpeg');
  Self.Upload(1, Images + '/trasparente.png', 'image/png');
  Self.Upload(1, Images + '/perdita.webp', 'image/webp');
  Self.Upload(1, Images + '/senza-perdita.webp', 'image/jpeg');
  Self.Upload(1, Images + '/tavolozza.gif', 'image/gif');
  Self.Upload(1, Images + '/animata.webp', 'image/webp');
  Self.Upload(1, Images + '/genera.py', 'image/jpeg');
  Self.Upload(41, Images + '/cmyk.jpg', 'image/jpeg');
  Self.Upload(41, Images + '/grigia.jpg', 'image/jpeg');
  Self.Upload(41, Images + '/progressiva.jpg', 'image/jpeg');
  Self.Upload(41, Images + '/grande.jpg', 'image/jpeg');
  Self.Upload(99999, Images + '/dritta.jpg', 'image/jpeg');
  Self.TurnSent('admin/prodotti/1', ['-F', 'azione=foto', '-F', 'foto=@' + Images + '/dritta.jpg;type=image/jpeg']);
  Self.Sizes();
  Self.TurnEach(['admin/prodotti/1', 'admin/prodotti/41', 'prodotto/1', 'prodotto/1?foto=2',
    'cucina/padella-in-ferro-28-cm?foto=9']);
  Self.TurnEachUnseen(['foto/1/1', 'foto/1/2', 'foto/1/2/mini', 'foto/1/2/grande', 'foto/1/2/boh', 'foto/1/9',
    'foto/41/1', 'foto/41/1/media']);
  Self.Submit('admin/prodotti/1', ['azione=foto-su', 'posizione=2']);
  Self.Submit('admin/prodotti/1', ['azione=foto-giu', 'posizione=1']);
  Self.Submit('admin/prodotti/1', ['azione=foto-su', 'posizione=1']);
  Self.Submit('admin/prodotti/1', ['azione=foto-giu', 'posizione=77']);
  Self.Submit('admin/prodotti/1', ['azione=togli-foto', 'posizione=2']);
  Self.Submit('admin/prodotti/1', ['azione=togli-foto', 'posizione=9']);
  Self.Submit('admin/prodotti/1', ['azione=togli-foto', 'posizione=abc']);
  Self.Submit('admin/prodotti/1', ['azione=rigenera']);
  Self.Submit('admin/prodotti/2', ['azione=rigenera']);
  Self.Submit('admin/prodotti', ['azione=rigenera', 'da=1']);
  Self.Submit('admin/prodotti', ['azione=rigenera', 'da=-5']);
  Self.Submit('admin/prodotti', ['azione=boh']);
  Self.Turn('admin/prodotti');
  Self.Turn('admin/prodotti/1');
  Self.Sizes();
  { categorie: create, slug doppio o riservato, spostate, salvate, tolte }
  Self.TurnEach(['admin/categorie', 'admin/categorie/1', 'admin/categorie/99', 'admin/categorie/abc']);
  Self.Submit('admin/categorie', ['azione=crea', 'nome=']);
  Self.Submit('admin/categorie', ['azione=crea', 'nome=Tessili & Co.', 'descrizione=Lino e cotone.']);
  Self.Submit('admin/categorie', ['azione=crea', 'nome=Altra', 'slug=admin']);
  Self.Submit('admin/categorie', ['azione=crea', 'nome=Altra', 'slug=cucina']);
  Self.Submit('admin/categorie', ['azione=crea', 'nome=Vuota', 'slug=vuota']);
  Self.Submit('admin/categorie', ['azione=crea', 'nome=Storta', 'slug=Con Spazi']);
  Self.Submit('admin/categorie', ['azione=su', 'id=5']);
  Self.Submit('admin/categorie', ['azione=su', 'id=1']);
  Self.Submit('admin/categorie', ['azione=giu', 'id=1']);
  Self.Submit('admin/categorie', ['azione=giu', 'id=99']);
  Self.Submit('admin/categorie', ['azione=su', 'id=12345678901']);
  { ogni salvataggio manda la versione che il modulo aveva (una mossa nel menu la fa salire) }
  Self.Submit('admin/categorie/5', ['nome=Tessili', 'slug=tessili', 'descrizione=', 'versione=1']);
  Self.Submit('admin/categorie/5', ['nome=Tessili', 'slug=giardino', 'versione=2']);
  Self.Submit('admin/categorie/5', ['nome=Stoffe', 'slug=stoffe', 'versione=1']);
  Self.Submit('admin/categorie/1', ['nome=Cucina', 'slug=in-cucina', 'descrizione=Pentole e utensili.', 'versione=1']);
  Self.Submit('admin/categorie/1', ['azione=togli']);
  Self.Submit('admin/categorie/6', ['azione=togli']);
  Self.Submit('admin/categorie/99', ['azione=togli']);
  Self.TurnEach(['admin/categorie', 'admin/categorie/5', '', 'categoria/tessili', 'categoria/in-cucina',
    'categoria/cucina', 'cucina/padella-in-ferro-28-cm', 'in-cucina/padella-in-ferro-28-cm', 'prodotto/1',
    'sitemap.xml']);
  { utenti e ruoli }
  Self.TurnEach(['admin/utenti', 'admin/utenti/nuovo', 'admin/utenti/1', 'admin/utenti/99', 'admin/utenti/abc',
    'admin/profilo']);
  Self.Submit('admin/utenti/nuovo', ['nome=']);
  Self.Submit('admin/utenti/nuovo', ['nome=ab', 'ruolo=boh', 'parola=corta', 'email=nonvalido']);
  Self.Submit('admin/utenti/nuovo', ['nome=Magazzino', 'ruolo=catalogo', 'parola=parola-del-magazzino',
    'email=Magazzino@Example.com']);
  Self.Submit('admin/utenti/nuovo', ['nome=magazzino', 'ruolo=ordini', 'parola=parola-del-magazzino']);
  Self.Submit('admin/utenti/nuovo', ['nome=spedizioni', 'ruolo=ordini', 'parola=parola-delle-spedizioni',
    'email=magazzino@example.com']);
  Self.Submit('admin/utenti/1', ['ruolo=ordini', 'attivo=1']);
  Self.Submit('admin/utenti/1', ['ruolo=amministratore']);
  Self.Submit('admin/utenti/3', ['ruolo=catalogo', 'attivo=1', 'email=magazzino@example.com']);
  Self.Submit('admin/utenti/3', ['ruolo=catalogo', 'email=spedizioni@example.com', 'parola=corta']);
  Self.Submit('admin/utenti/3', ['ruolo=catalogo', 'attivo=1', 'email=spedizioni@example.com',
    'parola=parola-nuova-delle-spedizioni']);
  Self.Submit('admin/utenti/99', ['ruolo=ordini', 'attivo=1']);
  Self.Submit('admin/profilo', ['attuale=sbagliata', 'nuova=parola-nuova-lunga', 'ripeti=parola-nuova-lunga']);
  Self.Submit('admin/profilo', ['attuale=parola-solo-per-il-confronto', 'nuova=corta', 'ripeti=corta']);
  Self.Submit('admin/profilo', ['attuale=parola-solo-per-il-confronto', 'nuova=parola-nuova-lunga',
    'ripeti=parola-diversa-lunga']);
  Self.Submit('admin/profilo', ['azione=email', 'email=nonvalido', 'attuale=parola-solo-per-il-confronto']);
  Self.Submit('admin/profilo', ['azione=email', 'email=Magazzino@example.com', 'attuale=parola-solo-per-il-confronto']);
  Self.Submit('admin/profilo', ['azione=email', 'email=Confronto@Example.com', 'attuale=parola-solo-per-il-confronto']);
  Self.Submit('admin/profilo', ['attuale=parola-solo-per-il-confronto', 'nuova=parola-nuova-lunga',
    'ripeti=parola-nuova-lunga']);
  Self.TurnEach(['admin/utenti', 'admin/utenti/2', 'admin/profilo', 'admin/ordini']);
  { registro: filtri e pagine }
  Self.TurnEach(['admin/registro', 'admin/registro?p=2', 'admin/registro?gruppo=foto',
    'admin/registro?utente=Confronto&gruppo=prodotto', 'admin/registro?utente=nessuno',
    'admin/registro?gruppo=boh&p=99', 'admin/registro?utente=a%20b%26c&gruppo=utente']);
  Self.Submit('admin/registro', ['azione=svuota']);
  Self.Press('admin/esci');
  { un altro ruolo: il catalogo sì, ordini utenti e registro no }
  FToken := Self.TokenOf('admin/entra');
  Self.Submit('admin/entra', ['nome=magazzino', 'parola=parola-del-magazzino']);
  FToken := Self.TokenOf('admin/prodotti');
  Self.TurnEach(['admin', 'admin/prodotti', 'admin/categorie', 'admin/ordini', 'admin/utenti', 'admin/utenti/1',
    'admin/registro', 'admin/profilo']);
  Self.Submit('admin/utenti/nuovo', ['nome=intruso', 'ruolo=amministratore', 'parola=parola-da-intruso']);
  Self.Submit('admin/ordini/' + Code, ['stato=annullato']);
  Self.Press('admin/esci');
  { parola dimenticata: la lettera, il collegamento, una volta sola }
  Self.Turn('admin/recupera');
  FToken := Self.TokenOf('admin/recupera');
  Self.Submit('admin/recupera', ['chi=']);
  Self.Submit('admin/recupera', ['chi=nessuno']);
  Self.Submit('admin/recupera', ['chi=spedizioni@example.com']);
  Found := AllMatches(Self.Letters(), 'admin/reimposta/[0-9a-f]{64}');
  Secret := '';
  if Found.Count > 0 then
    Secret := Copy(Found[Found.Count - 1], 16, 64);
  Self.Turn('admin/reimposta/' + Secret);
  FToken := Self.TokenOf('admin/reimposta/' + Secret);
  Self.Submit('admin/reimposta/' + Secret, ['nuova=corta', 'ripeti=corta']);
  Self.Submit('admin/reimposta/' + Secret, ['nuova=parola-recuperata-1', 'ripeti=parola-recuperata-2']);
  Self.Submit('admin/reimposta/' + Secret, ['nuova=parola-recuperata-1', 'ripeti=parola-recuperata-1']);
  Self.Turn('admin/reimposta/' + Secret);
  Self.Submit('admin/reimposta/' + Secret, ['nuova=parola-recuperata-3', 'ripeti=parola-recuperata-3']);
  Self.Turn('admin/entra');
  FToken := Self.TokenOf('admin/entra');
  Self.Submit('admin/entra', ['nome=spedizioni', 'parola=parola-nuova-delle-spedizioni']);
  Self.Submit('admin/entra', ['nome=spedizioni', 'parola=parola-recuperata-1']);
  Self.Turn('admin/prodotti');
  FToken := Self.TokenOf('admin/profilo');
  Self.Press('admin/esci');
  Self.Turn('admin/ordini');
  Self.Turn('');
  Text := Self.Story();
  Site.Stop();
  { la versione di stile e script nei loro indirizzi (Server.Asset) viene dalla data dei file }
  Clean := Replaced(WithoutTheDay(Text), '\?v=[0-9a-f]+-[0-9a-f]+', '?v=VERSIONE');
  Mail := SortedLines(WithoutTheDay(ReplaceAll(Self.Letters(), #13, '')));
  { le righe di ogni tabella, tolto ciò che cambia da una volta all'altra: date, impronte }
  Rows := WithoutTheDay(Self.Tool(['table_rows.py', FWork + '/bottega.sqlite']));
  Self.Check('scambio bottega: catalogo, carrello, ordine, tutta l''area riservata (' + IntToStr(MatchCount(Clean, '^--- '))
    + ' richieste)');
  Self.Expect(Pos('stato: 301', Text) >= 0, 'manca un 301');
  Self.Expect(Pos('stato: 403', Text) >= 0, 'manca un 403');
  Self.Expect(Pos('stato: 401', Text) >= 0, 'manca un 401');
  Self.Expect(Pos('stato: 405', Text) >= 0, 'manca un 405');
  Self.Expect(Pos('location: /grazie/bt', Text) >= 0, 'manca il rimando alla pagina di ringraziamento');
  Self.Expect(Pos('ne restano solo', Text) >= 0, 'manca «ne restano solo»');
  Self.Expect(Pos('Il CAP italiano ha cinque cifre', Text) >= 0, 'manca il rifiuto del CAP');
  Self.Expect(Pos('altro visitatore: 404', Text) >= 0, 'un altro visitatore vede l''ordine');
  Self.Expect((Pos('stato: 429', Text) >= 0) or (Pos('Foto aggiunta', Text) >= 0), 'manca «Foto aggiunta»');
  Self.Expect(Pos('file foto-9-grande.jpg 1200x900', Text) >= 0, 'manca il file foto-9-grande.jpg di 1200x900');
  Self.Expect(Pos('<loc>https://bottega.example/in-cucina/padella-in-ferro-28-cm</loc>', Text) >= 0,
    'nella sitemap manca il prodotto sotto la categoria rinominata');
  Self.Expect(Pos('Parola d’ordine cambiata: ora puoi entrare', Text) >= 0, 'manca «Parola d’ordine cambiata»');
  Self.Expect(Pos('stato: 50', Clean) < 0, 'c''è un errore del server: ' + FirstMatch(Clean, '^.*stato: 50.*$'));
  Self.Matches('bottega/scambio.txt', Clean);
  Self.Check('bottega: le due lettere di sempre (conferma d''ordine, collegamento per la parola nuova)');
  Self.ExpectNumber(2, MatchCount(Mail, '^.*Subject.*$'), 'righe con un oggetto');
  Self.Expect(Pos('COLLEGAMENTO', Mail) >= 0, 'manca il collegamento per la parola nuova');
  Self.Matches('bottega/lettere.txt', Mail);
  Self.Check('bottega: alla fine la base ha le righe di sempre (' + IntToStr(MatchCount(Rows, '^.+$'))
    + ', tolte date e impronte)');
  Self.Expect(MatchCount(Rows, '^.+$') >= 150, 'le righe sono ' + IntToStr(MatchCount(Rows, '^.+$')) + ', attese almeno 150');
  Self.Expect(HasMatch(Rows, '^registro .*foto.aggiunta'), 'nel registro manca una foto aggiunta');
  Self.Matches('bottega/base.txt', Rows);
  Self.Done();
end;

procedure TSnapshotTests.NotStartingPlain(const Description, Root: string);
var
  Site: TTestSite;
  ExitCode: Int;
begin
  Site := Self.NewSite(FProgram);
  Site.Option('--root=' + Root);
  Site.Start();
  ExitCode := Site.WaitExit(5000);
  Site.Stop();
  Self.Check('non parte: ' + Description);
  Self.Expect(ExitCode > 0, 'il server è partito (esito ' + IntToStr(ExitCode) + ')');
end;

{ I byte di un testo come li scrive «od -c -A n», tutti su una riga: da lì vengono le attese della
  posta scritta in una cartella. }
function OctalDump(const Text: string): string;
const
  Digits = '01234567';
var
  Builder: TStringBuilder;
  Index, Code, Start: Int;
  Block, Previous: string;
  Starred: Boolean;
begin
  Builder := TStringBuilder.Create();
  Previous := '';
  Starred := False;
  Start := 0;
  while Start < Length(Text) do
  begin
    Block := Copy(Text, Start, 16);
    Start := Start + 16;
    { una riga uguale a quella prima è un asterisco, una volta sola }
    if (Length(Block) = 16) and (Block = Previous) then
    begin
      if not Starred then
        Builder.Append('*');
      Starred := True;
      Continue;
    end;
    Starred := False;
    Previous := Block;
    for Index := 0 to Length(Block) - 1 do
    begin
      Code := Block[Index];
      case Code of
        0: Builder.Append('  \0');
        7: Builder.Append('  \a');
        8: Builder.Append('  \b');
        9: Builder.Append('  \t');
        10: Builder.Append('  \n');
        11: Builder.Append('  \v');
        12: Builder.Append('  \f');
        13: Builder.Append('  \r');
      else
        if (Code >= 32) and (Code <= 126) then
          Builder.Append('   ' + Copy(Block, Index, 1))
        else
          Builder.Append(' ' + Copy(Digits, Code div 64, 1) + Copy(Digits, (Code div 8) mod 8, 1) + Copy(Digits, Code mod 8, 1));
      end;
    end;
  end;
  Result := Builder.ToString();
end;

{ Il testo senza le righe che cominciano in uno di quei modi: «grep -v». }
function WithoutLinesStarting(const Text, First, Second: string): string;
var
  Lines: TList<string>;
  Index: Int;
begin
  Result := '';
  Lines := LinesOf(Text);
  for Index := 0 to Lines.Count - 1 do
    if not StartsStr(First, Lines[Index]) and not StartsStr(Second, Lines[Index]) then
      Result := Result + Lines[Index] + #10;
end;

function HasLineStarting(const Text, Start: string): Boolean;
begin
  Result := StartsStr(Start, Text) or (Pos(#10 + Start, Text) >= 0);
end;

function WithoutLastLineEnds(const Text: string): string;
begin
  Result := Text;
  while EndsStr(#10, Result) do
    Result := Copy(Result, 0, Length(Result) - 1);
end;

{ I nomi dei file di una cartella che finiscono così, in ordine. }
function Ending(const Folder, Tail: string): TList<string>;
var
  Names: TList<string>;
  Index: Int;
begin
  Result := TList<string>.Create();
  Names := Listed(Folder);
  for Index := 0 to Names.Count - 1 do
    if EndsStr(Tail, Names[Index]) then
      Result.Add(Names[Index]);
end;

{ Codice d'avvio e indirizzi con parametri: un'altra radice, con la sua global.psp; la posta scritta
  in una cartella; i siti che non devono partire. }
procedure TSnapshotTests.StartCodeAndRoutes;
const
  Subjects: array[0..2] of string = ('Ricca: ', 'Dopo la ricca', 'Due versioni');
var
  Site: TTestSite;
  Start, Text, Read: string;
  Names: TList<string>;
  Index, Row: Int;
begin
  Self.Open('avvio');
  FGroup := 'avvio';
  Start := FRepository + '/tests/pagine-avvio';
  ForceDirectories(FWork + '/posta');
  Site := Self.Server(Start, ['--dev', '--quiet', '--trust-proxy', '--public-url=https://Sito.Example:8443/',
    '--mail=dir:' + FWork + '/posta', '--mail-from=sito@example.com']);
  Self.Serve(Site, '/index.psp');
  Self.CompareEach(['index.psp', 'prodotto/42', 'prodotto/caff%C3%A8', 'prodotto/a%2Fb', 'prodotto/a+b%20c',
    'prodotto/42?id=7&altro=x&ID=8', 'prodotto.psp?id=5', 'prodotto/', 'prodotto', 'prodotto/%0A',
    'prodotto/%7Bid%7D', 'PRODOTTO/42', 'prodotto/42/', 'prodotto/42/extra', 'blog/2026/ciao-mondo', 'blog/2026',
    'blog//ciao', 'fisso/indirizzo', 'fisso/altro', 'sitemap.xml', 'global.psp', 'errore-rotta.psp']);
  Self.CompareSent('prodotto/42', ['-d', 'id=dal-modulo']);

  { con --trust-proxy: l'ultimo indirizzo di X-Forwarded-For, se ha la forma di un indirizzo; cookie Secure }
  Self.Compare('indirizzo.psp');
  Self.CompareSent('indirizzo.psp', ['-H', 'X-Forwarded-For: 203.0.113.7']);
  Self.CompareSent('indirizzo.psp', ['-H', 'X-Forwarded-For: 198.51.100.1, 203.0.113.7 ']);
  Self.CompareSent('indirizzo.psp', ['-H', 'X-Forwarded-For: 2001:db8::1']);
  Self.CompareSent('indirizzo.psp', ['-H', 'X-Forwarded-For: 203.0.113.7, non-un-indirizzo']);
  Self.CompareSent('indirizzo.psp', ['-H', 'X-Forwarded-For: 203.0.113.7,']);
  Self.CompareSent('indirizzo.psp', ['-H', 'X-Forwarded-For: <script>']);
  Self.CompareSent('indirizzo.psp?cookie=1', ['-H', 'X-Forwarded-Proto: https']);
  Self.CompareSent('indirizzo.psp?cookie=1', ['-H', 'X-Forwarded-Proto: HTTPS']);
  Self.CompareSent('indirizzo.psp?cookie=1', ['-H', 'X-Forwarded-Proto: http']);
  Self.Compare('indirizzo.psp?cookie=1');

  { posta su cartella: gli stessi messaggi, tolte data e identificativo (un messaggio per riga, ordinati) }
  Self.Compare('posta.psp');
  Names := Ending(FWork + '/posta', '.eml');
  Text := '';
  for Index := 0 to Names.Count - 1 do
    Text := Text + OctalDump(WithoutLinesStarting(FileText(FWork + '/posta/' + Names[Index]), 'Date: ', 'Message-ID: ')) + #10;
  Text := SortedLines(Text) + IntToStr(FilesIn(FWork + '/posta').Count - Names.Count) + #10;
  Self.Check('posta: i 5 messaggi di sempre nella cartella');
  Self.ExpectNumber(6, MatchCount(Text, '^.+$'), 'righe (una per messaggio, e il conto degli altri file)');
  Self.Matches('avvio/posta-cartella.txt', Text);
  { posta con HTML, copie e allegati: ciò che la pagina prepara prima di SendMail (nella cartella le
    copie nascoste sono una riga Bcc in testa al file) }
  Self.Compare('posta-ricca.psp');
  Names := Ending(FWork + '/posta', '.eml');
  Text := '';
  for Row := 0 to 2 do
    for Index := 0 to Names.Count - 1 do
    begin
      Read := Self.Tool(['leggi_lettera.py', FWork + '/posta/' + Names[Index]]);
      if HasLineStarting(Read, 'Subject: ' + Subjects[Row]) then
        Text := Text + Read + #10;
    end;
  Self.Check('posta: HTML, a chi rispondere, copie e allegati nel messaggio; il messaggio dopo ne è senza');
  Self.ExpectNumber(3, MatchCount(Text, '^Subject: '), 'messaggi con quegli oggetti');
  Self.Matches('avvio/posta-ricca-cartella.txt', Text);
  Site.Stop();

  PutFile(FWork + '/rotta/global.psp', '<% Server.Route(''/a/{id}'', ''/manca.psp''); %>' + #10);
  PutFile(FWork + '/errore/global.psp', '<%! var Zero: Integer; %><% Zero := 0; Zero := 10 div Zero; %>');
  PutFile(FWork + '/doppia/global.psp', '<% Server.Route(''/a/{id}'', ''/p.psp''); Server.Route(''/a/{id}'', ''/p.psp''); %>' + #10);
  PutFile(FWork + '/doppia/p.psp', 'pagina' + #10);
  Self.NotStartingPlain('indirizzo verso una pagina che non esiste', FWork + '/rotta');
  Self.NotStartingPlain('global.psp con un errore', FWork + '/errore');
  Self.NotStartingPlain('indirizzo definito due volte', FWork + '/doppia');
  Self.NotStarting('indirizzo pubblico con un percorso', Start, ['--public-url=https://sito.example/negozio']);
  Self.NotStarting('indirizzo pubblico senza schema', Start, ['--public-url=sito.example']);
  Self.NotStarting('posta in una cartella che non esiste', Start, ['--mail=dir:' + FWork + '/manca']);
  Self.NotStarting('mittente della posta che non è un indirizzo', Start, ['--mail=dir:' + FWork + '/posta',
    '--mail-from=nessuno']);
  Self.Done();
end;

{ Ciò che una pagina risponde al visitatore (il corpo, senza gli a capo in fondo). }
function TSnapshotTests.Answered(Browser: TTestBrowser; const Address: string): string;
begin
  Result := WithoutLastLineEnds(CurlSend(Browser, Address, TCurlRequest.Create()).Body);
end;

{ La prima riga di ciò che il server scrive con quelle opzioni, quando l'avvio finisce da sé. }
function TSnapshotTests.FirstWritten(const Options: array of string; out ExitCode: Int): string;
var
  Site: TTestSite;
  Index: Int;
begin
  Site := Self.NewSite(FProgram);
  Site.PortOption := '';
  for Index := 0 to High(Options) do
    Site.Option(Options[Index]);
  Site.Start();
  ExitCode := Site.WaitExit(5000);
  { (124 è l'esito di «timeout», che lo script usava) }
  if ExitCode < 0 then
    ExitCode := 124;
  Site.Stop();
  Result := FirstLine(Site.Output());
end;

{ Il server col file di configurazione, sulla porta data (0: una libera). }
function TSnapshotTests.Configured(const IniFile: string; Port: Int): TTestSite;
begin
  Result := Self.NewSite(FProgram);
  Result.Option('--config=' + IniFile);
  if Port > 0 then
    Result.UsePort(Port);
  Self.StartSite(Result, '/t.psp');
end;

(* Sessioni in un deposito (session-store = db:NOME oppure redis://…): due programmi sullo stesso
  deposito vedono la stessa sessione, e dopo il riavvio c'è ancora. *)
procedure TSnapshotTests.SharedSessions(const Where, Store: string);
const
  Wanted = 'nome=Zoë = 1 conta=8 prezzo=25 si=vero vuoto=[] durata=30 pubblico=https://conf.example token=vale';
var
  One, Two: TTestSite;
  First, Other: TTestBrowser;
  Token, Before, Elsewhere, After: string;
begin
  PutFile(FWork + '/conf/deposito.ini', '[psp]' + #10 + 'Root = ' + FWork + '/conf/www' + #10 + 'quiet = si' + #10
    + 'public-url = https://conf.example' + #10 + 'session-store = ' + Store + #10 + #10 + '[db]' + #10 + 'prova = '
    + FWork + '/conf/deposito.sqlite' + #10);
  if FileExists(FWork + '/conf/deposito.sqlite') then
    DeleteTree(FWork + '/conf/deposito.sqlite');
  One := Self.Configured(FWork + '/conf/deposito.ini', 0);
  Two := Self.Configured(FWork + '/conf/deposito.ini', 0);
  First := TTestBrowser.Create(One.Port, nil);
  Self.Answered(First, 's.psp?metti=Zo%C3%AB%20%3D%201');
  Token := Self.Answered(First, 't.psp');
  Before := Self.Answered(First, 's.psp?t=' + Token);
  Other := TTestBrowser.Create(Two.Port, nil);
  Other.SetCookie('PSPSESSIONID', First.Cookie('PSPSESSIONID'));
  Other.SetCookie('PSPCSRF', First.Cookie('PSPCSRF'));
  Elsewhere := Self.Answered(Other, 's.psp?t=' + Token);
  One.Stop();
  Two.Stop();
  One := Self.Configured(FWork + '/conf/deposito.ini', One.Port);
  After := Self.Answered(First, 's.psp?t=' + Token);
  One.Stop();
  Self.Check('sessioni in ' + Where + ': due programmi vedono la stessa, e dopo il riavvio c''è ancora');
  Self.ExpectEquals(Before, Elsewhere, 'la pagina vista dal secondo programma');
  Self.ExpectEquals(Before, After, 'la pagina dopo il riavvio');
  Self.Expect(Pos(Wanted, After) >= 0, 'dopo il riavvio la pagina dice «' + ShortText(After, 300) + '»');
end;

{ File di configurazione e sessioni su file: il server le ritrova dopo il riavvio; le sessioni in un
  deposito; le opzioni sbagliate. }
procedure TSnapshotTests.ConfigurationAndSessions;
const
  Wanted = 'nome=Zoë = 1 conta=8 prezzo=25 si=vero vuoto=[] durata=30 pubblico=https://conf.example token=vale';
var
  Site: TTestSite;
  Browser: TTestBrowser;
  Pages, Token, Before, After, Text, All: string;
  ExitCode, Index, Port: Int;
  Cases: TList<string>;
begin
  Self.Open('conf');
  Pages := FWork + '/conf/www';
  PutFile(Pages + '/s.psp', '<% if Request.QueryString(''metti'') <> '''' then begin Session[''nome''] :='
    + ' Request.QueryString(''metti''); Session[''conta''] := 7; Session[''prezzo''] := 12.5; Session[''si'']'
    + ' := True; Session[''vuoto''] := ''''; Session.Timeout := 30; end; %>'#10'nome=<%= Session[''nome''] %>'
    + ' conta=<%= Session[''conta''] + 1 %> prezzo=<%= Session[''prezzo''] * 2 %> si=<% if Session[''si'']'
    + ' then Write(''vero''); %> vuoto=[<%= Session[''vuoto''] %>] durata=<%= Session.Timeout %>'
    + ' pubblico=<%= Server.PublicUrl %> token=<% if Session.CheckCsrf(Request.QueryString(''t'')) then'
    + ' Write(''vale''); %>'#10);
  PutFile(Pages + '/t.psp', '<%= Session.CsrfToken %>' + #10);
  { (la porta del file è sbagliata apposta: vince quella della riga di comando) }
  PutFile(FWork + '/conf/psp.ini', '; il sito di prova' + #10 + '[psp]' + #10 + 'Root = ' + Pages + #10 + 'port = 1' + #10
    + 'quiet = si' + #10 + 'dev = 0' + #10 + 'public-url = https://conf.example' + #10 + 'sessions = ' + FWork
    + '/conf/sessioni.dat' + #10 + #10 + '[db]' + #10 + 'prova = ' + FWork + '/conf/prova.sqlite' + #10);
  { una sessione scritta, il server fermato e riavviato, la sessione riletta }
  Site := Self.Configured(FWork + '/conf/psp.ini', 0);
  Browser := TTestBrowser.Create(Site.Port, nil);
  Self.Answered(Browser, 's.psp?metti=Zo%C3%AB%20%3D%201');
  Token := Self.Answered(Browser, 't.psp');
  Before := Self.Answered(Browser, 's.psp?t=' + Token);
  Site.Stop();
  Site := Self.Configured(FWork + '/conf/psp.ini', Site.Port);
  After := Self.Answered(Browser, 's.psp?t=' + Token);
  Site.Stop();
  Self.Check('sessioni su file: il server le ritrova dopo il riavvio');
  Self.ExpectEquals(Before, After, 'la pagina dopo il riavvio');
  Self.Expect(Pos(Wanted, After) >= 0, 'dopo il riavvio la pagina dice «' + ShortText(After, 300) + '»');
  Self.ExpectEquals('600', Permissions(FWork + '/conf/sessioni.dat'), 'permessi del file delle sessioni');
  Self.SharedSessions('una base di dati', 'db:prova');
  { (la parola d'ordine di Redis sta nell'indirizzo di prova) }
  if GetEnvironmentVariable('PSP_TEST_REDIS') <> '' then
    Self.SharedSessions('Redis', GetEnvironmentVariable('PSP_TEST_REDIS'));
  Port := FreePort();
  Text := Self.FirstWritten(['--root=' + Pages, '--session-store=db:prova', '--sessions=' + FWork + '/conf/x.dat'], ExitCode) + #10
    + Self.FirstWritten(['--root=' + Pages, '--session-store=memcached'], ExitCode) + #10
    + Self.FirstWritten(['--root=' + Pages, '--port=' + IntToStr(Port), '--quiet', '--session-store=db:manca'], ExitCode) + #10
    + Self.FirstWritten(['--root=' + Pages, '--session-store=rediss://host'], ExitCode) + #10
    + Self.FirstWritten(['--root=' + Pages, '--port=' + IntToStr(Port), '--quiet', '--session-store=redis://127.0.0.1:1'], ExitCode);
  Self.Check('--session-store sbagliata: i cinque rifiuti');
  Self.ExpectEquals('pspd: --session-store e --sessions non stanno insieme (le sessioni sono già nel deposito)' + #10
    + 'pspd: --session-store=db:NOME (una base di --db) oppure redis://[:PAROLA@]HOST[:PORTA][/NUMERO]' + #10
    + 'pspd: --session-store: sessioni: la base «manca» non è fra quelle di --db' + #10
    + 'pspd: --session-store: Redis con TLS (rediss://) non c''è: la connessione va tenuta su una rete fidata' + #10
    + 'pspd: --session-store: Redis: connessione non riuscita a 127.0.0.1:1', Text, 'i cinque rifiuti');
  { opzioni e file sbagliati: il messaggio (prima riga, tolto il nome del programma) e l'esito }
  PutFile(FWork + '/conf/rotto.ini', '[psp]' + #10 + 'dev = forse' + #10);
  PutFile(FWork + '/conf/annidato.ini', '[psp]' + #10 + 'config = altro.ini' + #10);
  Cases := TList<string>.Create();
  Cases.Add('--root=' + Pages + ' --boh=1');
  Cases.Add('--root=' + Pages + ' --dev=1');
  Cases.Add('--root=' + Pages + ' --port');
  Cases.Add('--config=' + FWork + '/conf/rotto.ini');
  Cases.Add('--config=' + FWork + '/conf/annidato.ini');
  Cases.Add('--config=' + FWork + '/conf/manca.ini');
  Cases.Add('--root=' + Pages + ' --port=99999');
  All := '';
  Text := '';
  for Index := 0 to Cases.Count - 1 do
  begin
    All := Self.Refusal(Cases[Index]);
    { (il messaggio dell'ultimo caso, la porta fuori misura, non è fra quelli registrati: conta l'esito) }
    if Index < 6 then
      Text := Text + All + #10;
  end;
  Self.Check('opzioni e file di configurazione sbagliati: i messaggi e l''esito di sempre (7 casi)');
  Self.ExpectNumber(6, MatchCount(Text, '^esito 2: '), 'casi finiti con l''esito 2');
  Self.Matches('conf/rifiuti.txt', Text);
  Self.Expect(StartsStr('esito 2:', All), 'la porta fuori misura: ' + All);
  Self.Done();
end;

{ «esito N: messaggio» di un avvio rifiutato; le opzioni sono separate da spazi. }
function TSnapshotTests.Refusal(const Options: string): string;
var
  Words: TList<string>;
  Site: TTestSite;
  Index, ExitCode: Int;
  Message: string;
begin
  Words := LinesOf(ReplaceAll(Options, ' ', #10));
  Site := Self.NewSite(FProgram);
  Site.PortOption := '';
  for Index := 0 to Words.Count - 1 do
    Site.Option(Words[Index]);
  Site.Start();
  ExitCode := Site.WaitExit(5000);
  if ExitCode < 0 then
    ExitCode := 124;
  Site.Stop();
  Message := FirstLine(Site.Output());
  if StartsStr('pspd: ', Message) then
    Message := Copy(Message, 6, Length(Message));
  Result := 'esito ' + IntToStr(ExitCode) + ': ' + Message;
end;

function TSnapshotTests.LibraryFolder(const Variable, Name: string): string;
begin
  Result := GetEnvironmentVariable(Variable);
  if Result <> '' then
    Exit;
  Result := GetEnvironmentVariable('PSP_TOOLS');
  if Result = '' then
    Result := GetEnvironmentVariable('HOME') + '/.cache/psp';
  Result := Result + '/' + Name;
end;

{ Il relay finto (tools/relay_finto.py) su FRelayPort, con le sue opzioni separate da spazi; le
  lettere vanno nella cartella. }
function TSnapshotTests.Relay(const Folder, Options: string): TTestSite;
var
  Words: TList<string>;
  Index: Int;
begin
  Result := Self.NewSite('/usr/bin/env');
  Result.PortOption := '';
  Result.Option('python3');
  Result.Option(FTools + '/relay_finto.py');
  Result.Option(IntToStr(FRelayPort));
  Result.Option(Folder);
  Words := LinesOf(ReplaceAll(Options, ' ', #10));
  for Index := 0 to Words.Count - 1 do
    if Words[Index] <> '' then
      Result.Option(Words[Index]);
  Result.Start();
  if not WaitPort(FRelayPort, 4000) then
    Self.Fail('il relay finto non parte: ' + ShortText(Result.Output(), 300));
end;

{ I secondi dell'orologio, per dire se una risposta è arrivata troppo tardi. }
function Seconds: Int;
var
  ExitCode: Int;
begin
  Result := StrToIntDef(Trim(CommandOutput(['date', '+%s'], ExitCode)), 0);
end;

(* Una pagina spedisce una lettera attraverso un relay col TLS: in FMailResults vanno l'esito, quante
  lettere ha il relay, sotto quale TLS e con quale utente, e ciò che dice il registro. User va davanti
  all'host (utente@), Password nell'ambiente del server (PSP_MAIL_PASSWORD) se non è vuota. *)
procedure TSnapshotTests.MailOverTls(const Name, RelayOptions, Scheme, User, Password: string;
  const Options: array of string);
var
  Mailer, Site: TTestSite;
  Browser: TTestBrowser;
  Folder, Line, Written, Letter: string;
  Names, Found, Lines: TList<string>;
  Index, Row: Int;
begin
  Folder := FWork + '/relay/tls-lettere';
  if DirectoryExists(Folder) then
    DeleteTree(Folder);
  Mailer := Self.Relay(Folder, RelayOptions);
  Site := Self.Server(FWork + '/relay/www', ['--quiet', '--mail=' + Scheme + '://' + User + 'localhost:' + IntToStr(FRelayPort),
    '--mail-from=sito@example.com']);
  for Index := 0 to High(Options) do
    Site.Option(Options[Index]);
  if Password <> '' then
    Site.Environment('PSP_MAIL_PASSWORD', Password);
  Self.StartSite(Site, '/manca');
  Browser := TTestBrowser.Create(Site.Port, nil);
  Line := Name + ': ' + Self.Answered(Browser, 'posta.psp?a=ada@example.com') + ', lettere ';
  Names := Listed(Folder);
  Line := Line + IntToStr(Names.Count) + ' ';
  for Index := 0 to Names.Count - 1 do
    if EndsStr('.eml', Names[Index]) then
    begin
      Letter := ReplaceAll(FileText(Folder + '/' + Names[Index]), #13, '');
      Lines := LinesOf(Letter);
      for Row := 0 to Lines.Count - 1 do
        if StartsStr('X-Envelope-Tls', Lines[Row]) or StartsStr('X-Envelope-User', Lines[Row]) then
          Line := Line + Lines[Row] + ' ';
    end;
  FMailResults := FMailResults + TrimRight(Line) + #10;
  Written := Site.Output();
  { il motivo di un TLS non riuscito lo scrive la libreria del TLS, e cambia da una macchina all'altra }
  Found := AllMatches(Written, 'posta, .*');
  for Index := 0 to Found.Count - 1 do
    FMailResults := FMailResults + Replaced(Found[Index], 'TLS non riuscito: .*', 'TLS non riuscito: …') + #10;
  Found := AllMatches(Written, 'attenzione: .*posta.*');
  for Index := 0 to Found.Count - 1 do
    FMailResults := FMailResults + Found[Index] + #10;
  { la parola d'ordine di prova non deve comparire in nulla di ciò che il server scrive }
  if Pos('segret', Written) >= 0 then
    FMailResults := FMailResults + 'LA PAROLA D''ORDINE È NELL''USCITA DEL SERVER' + #10;
  Site.Stop();
  Mailer.Stop();
end;

{ Posta verso un relay SMTP: la lettera e gli esiti (relay che rifiuta, che tace, che non c'è); poi
  col TLS e con utente e parola d'ordine, coi certificati di prova della libreria mailkit. }
procedure TSnapshotTests.MailThroughARelay;
const
  Recipients: array[0..3] of string = ('ada@example.com', 'rifiutato@example.com', 'pieno@example.com', 'muto@example.com');
  Account = ' --auth=sito@example.com:segreta:1';
var
  Mailer, Site: TTestSite;
  Browser: TTestBrowser;
  Pages, Results, Answer, Rich, Letter, Text, Certificates, Pair, Authority, Second: string;
  Found: TList<string>;
  Index, Started, ExitCode: Int;
begin
  Self.Open('relay');
  Pages := FWork + '/relay/www';
  FRelayPort := FreePort();
  FSnapshots.Replace(':' + IntToStr(FRelayPort), ':RELAY');
  PutFile(Pages + '/posta.psp', '<% if Server.SendMail(Request.QueryString(''a''), ''Città: prova n. 1 — è arrivata?'','
    + ' ''Buongiorno,'' + #13#10 + ''.questa riga comincia con un punto'' + #13#10 + ''.'' + #13#10 +'
    + ' ''Totale: 166,70 €'') then Write(''inviata'') else Write(''non inviata''); %>'#10);
  { una lettera con copie e un allegato preso dalla cartella dei caricati: la busta porta anche la
    copia nascosta }
  PutFile(FWork + '/relay/caricati/listino.pdf', '%PDF-1.4 finto' + #10#0#1#2);
  PutFile(Pages + '/ricca.psp', '<% Server.MailCc(''copia@example.com''); Server.MailBcc(''archivio@example.com'');'
    + ' Server.MailReplyTo(''assistenza@example.com'');'#10'   Server.MailHtml(''<p>Ecco il'
    + ' <b>listino</b>.</p>''); Server.MailAttachUpload(''listino.pdf'');'#10'   if'
    + ' Server.SendMail(''ada@example.com'', ''Il listino'', ''Ecco il listino.'') then Write(''inviata'')'
    + ' else Write(''non inviata''); %>'#10);
  Mailer := Self.Relay(FWork + '/relay/lettere', '');
  Site := Self.Server(Pages, ['--quiet', '--mail=smtp://127.0.0.1:' + IntToStr(FRelayPort), '--mail-from=sito@example.com',
    '--uploads=' + FWork + '/relay/caricati']);
  Self.StartSite(Site, '/manca');
  Browser := TTestBrowser.Create(Site.Port, nil);
  Results := '';
  for Index := 0 to 3 do
  begin
    Started := Seconds();
    Answer := Self.Answered(Browser, 'posta.psp?a=' + Recipients[Index]);
    if Seconds() - Started > 9 then
      Answer := Answer + ' TROPPO LENTA';
    Results := Results + Recipients[Index] + ': ' + Answer + #10;
  end;
  Rich := Self.Answered(Browser, 'ricca.psp');
  Site.Stop();
  { ciò che il server dice a chi guarda il registro, senza il nome del programma }
  Found := AllMatches(Site.Output(), 'posta, .*');
  for Index := 0 to Found.Count - 1 do
    Results := Results + Found[Index] + #10;
  { e a relay spento }
  Site := Self.Server(Pages, ['--quiet', '--mail=smtp://127.0.0.1:1', '--mail-from=sito@example.com']);
  Self.StartSite(Site, '/manca');
  Browser := TTestBrowser.Create(Site.Port, nil);
  Results := Results + 'relay spento: ' + Self.Answered(Browser, 'posta.psp?a=ada@example.com') + #10;
  Site.Stop();
  Mailer.Stop();
  Letter := FileText(FWork + '/relay/lettere/001.eml');
  Self.Check('posta via relay: la lettera di sempre (busta, intestazioni, corpo)');
  Self.ExpectNumber(2, Ending(FWork + '/relay/lettere', '.eml').Count, 'lettere arrivate al relay');
  Self.Matches('relay/lettera.txt', ReplacedOnceALine(Letter, '^(Date|Message-ID): .*', '$1: …'));
  Self.Expect(HasLineStarting(Letter, 'X-Envelope-From: sito@example.com'), 'manca il mittente della busta');
  Self.Expect(HasLineStarting(Letter, 'X-Envelope-To: ada@example.com'), 'manca il destinatario della busta');
  Second := Trim(CommandOutput(['python3', '-c',
    'import email,sys; print(email.message_from_binary_file(open(sys.argv[1],"rb")).get_payload(decode=True).decode().splitlines()[1])',
    FWork + '/relay/lettere/001.eml'], ExitCode));
  Self.ExpectEquals('.questa riga comincia con un punto', Second, 'la seconda riga del corpo');
  Text := 'pagina: ' + Rich + #10 + Self.Tool(['leggi_lettera.py', FWork + '/relay/lettere/002.eml']);
  Self.Check('posta via relay: copie nella busta (la nascosta solo lì), a chi rispondere, HTML e un allegato dai file caricati');
  Self.Matches('relay/ricca.txt', Text);
  Self.Expect(HasMatch(Text, '^X-Envelope-To: ada@example\.com,copia@example\.com,archivio@example\.com$'),
    'la busta non ha i tre destinatari');
  Self.Expect(not HasMatchNoCase(FileText(FWork + '/relay/lettere/002.eml'), '^Bcc:'), 'la copia nascosta è nella lettera');
  Self.Expect(Pos('application/pdf «listino.pdf» 18 byte', Text) >= 0, 'manca l''allegato di 18 byte');
  Self.Check('posta via relay: rifiuto, casella piena, relay che tace (entro il tempo massimo) e relay spento, esiti e registro di sempre');
  Self.Matches('relay/esiti.txt', Results);
  Self.ExpectNumber(4, MatchCount(Results, ': non inviata$'), 'lettere non inviate');
  Self.ExpectNumber(3, MatchCount(Results, '^posta, '), 'righe del registro sulla posta');
  Self.Expect(HasMatch(Results, '^ada@example\.com: inviata$'), 'la prima lettera non è partita');

  { ---- posta con TLS: dall'inizio (smtps) e dopo STARTTLS ---- }
  Certificates := Self.LibraryFolder('MAILKIT_SRC', 'mailkit') + '/src/test/tls';
  if GetFileKind(Certificates + '/server.pem') <> fkFile then
  begin
    Self.Check('posta con TLS: i certificati di prova');
    Self.Expect(False, 'mancano i certificati di prova in ' + Certificates);
  end
  else
  begin
    Pair := Certificates + '/server.pem,' + Certificates + '/server.key';
    Authority := '--mail-ca=' + Certificates + '/ca.pem';
    FMailResults := '';
    Self.MailOverTls('smtps', '--tls=' + Pair, 'smtps', '', '', [Authority]);
    Self.MailOverTls('smtps, relay fermo al TLS 1.2', '--tls=' + Pair + ' --tls12', 'smtps', '', '', [Authority]);
    Self.MailOverTls('starttls', '--starttls=' + Pair, 'smtp+starttls', '', '', [Authority]);
    Self.MailOverTls('smtps, certificato di cui nessuno risponde', '--tls=' + Pair, 'smtps', '', '', ['--quiet']);
    Self.MailOverTls('smtps, certificato firmato da un altro', '--tls=' + Pair, 'smtps', '', '',
      ['--mail-ca=' + Certificates + '/other-ca.pem']);
    Self.MailOverTls('starttls, relay che non lo offre', '', 'smtp+starttls', '', '', [Authority]);
    Self.MailOverTls('in chiaro verso un relay col TLS dall''inizio', '--tls=' + Pair, 'smtp', '', '', ['--quiet']);
    Self.Check('posta con TLS: smtps e STARTTLS consegnano sotto TLS; certificato non fidato, STARTTLS non offerto e relay sbagliato no');
    Self.Matches('relay/tls.txt', FMailResults);
    Self.ExpectNumber(3, MatchCount(FMailResults, ': inviata, lettere 1 X-Envelope-Tls: TLSv1'), 'lettere consegnate sotto TLS');
    Self.ExpectNumber(4, MatchCount(FMailResults, ': non inviata, lettere 0$'), 'lettere non consegnate');
    { ---- posta con utente e parola d'ordine: da un file, dall'ambiente, nell'indirizzo ---- }
    FMailResults := '';
    PutFile(FWork + '/relay/parola.txt', 'segreta:1' + #10);
    CommandOutput(['chmod', '600', FWork + '/relay/parola.txt'], ExitCode);
    PutFile(FWork + '/relay/sbagliata.txt', 'segretasbagliata' + #10);
    CommandOutput(['chmod', '644', FWork + '/relay/sbagliata.txt'], ExitCode);
    Self.MailOverTls('smtps, parola da un file', '--tls=' + Pair + Account, 'smtps', 'sito%40example.com@', '',
      [Authority, '--mail-password-file=' + FWork + '/relay/parola.txt']);
    Self.MailOverTls('starttls, parola dall''ambiente', '--starttls=' + Pair + Account, 'smtp+starttls', 'sito%40example.com@',
      'segreta:1', [Authority]);
    Self.MailOverTls('parola sbagliata, in un file che altri leggono', '--tls=' + Pair + Account, 'smtps', 'sito%40example.com@', '',
      [Authority, '--mail-password-file=' + FWork + '/relay/sbagliata.txt']);
    Self.MailOverTls('relay che non offre l''ingresso', '--tls=' + Pair, 'smtps', 'sito%40example.com@', '',
      [Authority, '--mail-password-file=' + FWork + '/relay/parola.txt']);
    Self.MailOverTls('smtps, parola nell''indirizzo', '--tls=' + Pair + Account, 'smtps', 'sito%40example.com:segreta%3A1@', '',
      [Authority]);
    Self.MailOverTls('relay che vuole l''ingresso, server senza utente', '--tls=' + Pair + Account, 'smtps', '', '', [Authority]);
    Self.Check('posta con utente e parola d''ordine: da file, ambiente e indirizzo entra; parola sbagliata, ingresso non offerto o mancante no');
    Self.Matches('relay/auth.txt', FMailResults);
    Self.ExpectNumber(3, MatchCount(FMailResults, ': inviata, lettere 1 X-Envelope-Tls: TLSv1\.3 X-Envelope-User: sito@example\.com'),
      'lettere consegnate a nome dell''utente');
    Self.ExpectNumber(3, MatchCount(FMailResults, ': non inviata, lettere 0$'), 'lettere non consegnate');
    Self.Expect(Pos('NELL''USCITA', FMailResults) < 0, 'la parola d''ordine è nell''uscita del server');
  end;
  Self.NotStarting('utente del relay senza parola d''ordine', FWork + '/relay/www', ['--mail=smtps://utente@host',
    '--mail-from=sito@example.com']);
  Self.NotStarting('parola d''ordine del relay senza utente', FWork + '/relay/www', ['--mail=smtps://host',
    '--mail-password-file=' + FWork + '/relay/parola.txt', '--mail-from=sito@example.com']);
  Self.NotStarting('parola d''ordine del relay in un file che non c''è', FWork + '/relay/www', ['--mail=smtps://utente@host',
    '--mail-password-file=' + FWork + '/manca.txt', '--mail-from=sito@example.com']);
  Self.NotStarting('--mail-ca con un relay in chiaro', FWork + '/relay/www', ['--mail=smtp://host',
    '--mail-ca=' + Certificates + '/ca.pem', '--mail-from=sito@example.com']);
  Self.NotStarting('--mail-ca con un file che non c''è', FWork + '/relay/www', ['--mail=smtps://host',
    '--mail-ca=' + FWork + '/manca.pem', '--mail-from=sito@example.com']);
  Self.NotStarting('relay in chiaro con utente e parola d''ordine', FWork + '/relay/www', ['--mail=smtp://utente:parola@host',
    '--mail-from=sito@example.com']);
  Self.NotStarting('relay con una porta che non è una porta', FWork + '/relay/www', ['--mail=smtp://host:70000',
    '--mail-from=sito@example.com']);
  Self.Done();
end;

(* PostgreSQL, MySQL e MariaDB: le pagine di tests/pagine-pg e tests/pagine-mysql, per ogni server di
  prova indicato da PSP_TEST_PG, PSP_TEST_MYSQL (MariaDB) e PSP_TEST_MYSQL8 (indirizzi come per --db;
  la base viene sporcata con le tabelle psp_confronto_… e psp_casi_…). Ogni server ha le sue attese. *)
procedure TSnapshotTests.DatabaseServers;
const
  Variables: array[0..2] of string = ('PSP_TEST_PG', 'PSP_TEST_MYSQL', 'PSP_TEST_MYSQL8');
  Groups: array[0..2] of string = ('pg', 'mariadb', 'mysql8');
var
  Site: TTestSite;
  Index, Round: Int;
  Address, Name, Root: string;
begin
  Self.Open('basi');
  for Index := 0 to 2 do
  begin
    FGroup := Groups[Index];
    Address := GetEnvironmentVariable(Variables[Index]);
    if Address = '' then
    begin
      WriteLn('---- ' + FGroup + ': saltato (' + Variables[Index] + ' non impostata)');
      Continue;
    end;
    Name := 'my';
    Root := FRepository + '/tests/pagine-mysql';
    if Index = 0 then
    begin
      Name := 'pg';
      Root := FRepository + '/tests/pagine-pg';
    end;
    Site := Self.Server(Root, ['--dev', '--quiet', '--db=' + Name + '=' + Address]);
    Self.Serve(Site, '/manca');
    { due volte: la seconda sulle connessioni tenute da parte }
    for Round := 1 to 2 do
    begin
      Self.Compare('tipi.psp?lato=b');
      Self.Compare('casi.psp?lato=b');
      Self.Compare('dopo.psp?lato=b');
    end;
    Self.Compare('errore-sql.psp?lato=b');
    Self.Compare('errore-lenta.psp?lato=b');
    Self.Compare('dopo.psp?lato=b');
    Site.Stop();
  end;
  Self.NotStarting('indirizzo di PostgreSQL senza utente', FRepository + '/tests/pagine-pg', ['--db=pg=postgres://host/base']);
  Self.NotStarting('indirizzo di PostgreSQL con un''opzione sconosciuta', FRepository + '/tests/pagine-pg', ['--db=pg=postgres://ada@host/base?boh=1']);
  Self.Done();
end;

{ Le regole della bottega (prezzi, carrello nella sessione, numeri, pagine): l'uscita del programma
  dei test del sito, che senza LIVETEST stampa le regole con ingressi fissati. }
procedure TSnapshotTests.ShopRules;
var
  Text: string;
  ExitCode, Rows: Int;
begin
  Self.Open('regole');
  Text := CommandOutput(['env', '-u', 'LIVETEST', '-u', 'SNAPSHOT', FRepository + '/examples/bottega/target/TestRunner'], ExitCode);
  Rows := MatchCount(Text, '^.+$');
  Self.Check('regole della bottega: le ' + IntToStr(Rows) + ' righe di sempre');
  Self.ExpectNumber(0, ExitCode, 'esito del programma delle regole');
  Self.Expect(Rows >= 80, 'le righe sono ' + IntToStr(Rows) + ', attese almeno 80');
  Self.Matches('regole.txt', Text);
  Self.Done();
end;

initialization
  if GetEnvironmentVariable('SNAPSHOT') = '1' then
    RegisterTest(TSnapshotTests);

end.
