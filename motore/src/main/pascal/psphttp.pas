{ Lo strato HTTP della versione Blaise, sopra Net.Tcp: legge la richiesta intera (intestazioni e
  corpo, con i loro limiti), chiama il gestore e manda la risposta in un solo invio.

  Sostituisce il server HTTP della libreria, che non legge il corpo, risponde in due invii (40 ms
  di attesa sulle connessioni persistenti) e tiene aperta una connessione HTTP/1.0.

  Che cosa accetta: HTTP/1.0 e 1.1, corpo con Content-Length. Transfer-Encoding non è accettato
  (501): davanti c'è un proxy che manda la lunghezza. Una richiesta malformata riceve il suo
  codice d'errore e la connessione si chiude. }
unit psphttp;

interface

uses
  SysUtils, StrUtils, Generics.Collections, DateUtils, async.fibers, async.io, Net.Sockets, Net.Tcp, psplock, pspmetrics;

const
  PspMaxHeadBytes = 65536;
  PspMaxTargetBytes = 8192;
  PspMaxHeaders = 100;
  PspDefaultMaxBodyBytes = 1048576;
  { Il blocco in cui si leggono le richieste di una connessione; raddoppia se le intestazioni non ci stanno. }
  PspReadBufferBytes = 4096;
  { Dopo un rifiuto (400, 413, 414, 431…): per quanto si aspetta che il cliente smetta di mandare, prima di
    chiudere; i byte buttati sono al più il doppio di MaxBodyBytes. }
  PspRefusalLingerMs = 2000;
  { Ogni quanto si riprova l'accettazione senza che nessuno l'abbia svegliata: vedi PulseFiber. }
  PspAcceptPulseMs = 20;
  { Quante fibre ferme si tengono pronte per le prossime connessioni: vedi WorkerFiber. }
  PspMaxIdleFibers = 256;
  { quanto si aspettano le richieste in corso prima di chiudere, all'arresto }
  PspDrainSeconds = 10;
  { Il Retry-After del 503 dato a chi arriva mentre il programma si ferma: il tempo di un riavvio. }
  PspStopRetryAfterSeconds = 5;
  { Risposte di NextConnection quando non c'è una connessione da servire. }
  PspWaitForConnection = -1;
  PspLeavePool = -2;
  { Quanto può tacere una connessione, in lettura o in scrittura, prima di essere chiusa; zero: nessun
    tempo massimo. Lo imposta --read-timeout. Fino a Blaise e23fa5c0 i tempi massimi della libreria
    facevano cadere il programma sotto carico; ora reggono, ma con loro la memoria di ogni server sale di
    2-3 MB nelle prime diecimila richieste prima di fermarsi (doc/HISTORY.md, 2026-12-18), e le verifiche
    di memoria della prova del server (server.livetests.pas) sono tarate senza: per questo il valore predefinito resta zero. }
  PspDefaultReadTimeoutMs = 0;

type
  { Coppie nome e valore nell'ordine in cui arrivano; un nome può ripetersi. }
  TPspPairs = class
  public
    Names, Values: TList<String>;
    constructor Create;
    procedure Add(const Name, Value: string);
    { Il primo valore con quel nome, '' se non c'è. }
    function First(const Name: string): string;
    function CountOf(const Name: string): Int;
    { L'Index-esimo valore con quel nome, contando da 1; '' se non c'è. }
    function Item(const Name: string; Index: Int): string;
  end;

  TPspHttpRequest = class
  public
    Method, Target, Path, QueryString, Version: string;
    { il percorso com'è arrivato, con i suoi %XX: per gli indirizzi con parametri }
    RawPath: string;
    { l'indirizzo da cui arriva la connessione (dietro un proxy è quello del proxy) }
    RemoteAddress: string;
    { l'identificativo della richiesta (da X-Request-Id o nuovo): nei registri e nella risposta }
    RequestId: string;
    { nomi delle intestazioni in minuscolo }
    Headers: TPspPairs;
    Body: string;
    constructor Create;
    function Header(const Name: string): string;
  end;

  TPspHttpResponse = class
  public
    Status: Int;
    StatusText: string;
    ContentType: string;
    Headers: TPspPairs;
    Body: string;
    constructor Create;
    procedure SetText(AStatus: Int; const AContentType, ABody: string);
    { Un'intestazione in più. Un nome o un valore con un a capo viene scartato: chi chiama non
      può spezzare la risposta. }
    procedure AddHeader(const Name, Value: string);
  end;

  IPspHttpHandler = interface
    procedure Handle(Request: TPspHttpRequest; Response: TPspHttpResponse);
  end;

  { Una connessione: richieste una dopo l'altra finché il cliente chiude o chiede di chiudere. }
  TPspHttpConnections = class(IConnHandler)
  private
    FApp: IPspHttpHandler;
    FActive, FOpen: Int;
    FActiveLock: TPspLock;
    procedure CountActive(Change: Int);
    procedure CountOpen(Change: Int);
  public
    MaxBodyBytes: Int;
    ReadTimeoutMs: Int64;
    { Le connessioni della porta dello stato di salute: servite anche mentre il programma si ferma. }
    Auxiliary: Boolean;
    constructor Create(App: IPspHttpHandler);
    procedure Handle(AConn: TTcpConn);
    { Come Handle, sapendo da dove arriva la connessione. }
    procedure HandleFrom(AConn: TTcpConn; const RemoteAddress: string);
    { Quante richieste sono in corso (lette le intestazioni, risposta non ancora scritta). }
    function ActiveRequests: Int;
    { Quante connessioni sono aperte, ferme o con una richiesta in corso. }
    function OpenConnections: Int;
  end;

  { Ascolta su 127.0.0.1 e dà ogni connessione a una fibra sua. Al posto di TTcpServer della
    libreria, che fino a Blaise e23fa5c0 cadeva sotto carico; ora regge, ma le pagine vanno più piano
    (doc/HISTORY.md, 2026-12-18). }
  TPspHttpListener = class
  private
    FListenFd: Int;
    FConnections: TPspHttpConnections;
    FAcceptTask: TFiberTask;
    { le connessioni accettate che aspettano una fibra, e le fibre che aspettano una connessione }
    FQueueLock: TPspLock;
    FPending: TList<Int>;
    FIdle: TList<TFiberTask>;
    procedure Dispatch(Fd: Int);
    function NextConnection(Me: TFiberTask): Int;
  public
    { Lo stack di ogni fibra di connessione; 0 = quello della libreria (64 KB). }
    StackBytes: Int64;
    { Un secondo ascoltatore accanto a quello del sito (la porta di --status-port): non conduce
      l'arresto, e continua a rispondere mentre l'altro aspetta le richieste in corso, perché chi
      lo interroga veda che il programma si sta fermando. }
    Auxiliary: Boolean;
    constructor Create(Connections: TPspHttpConnections);
    { Falso se la porta non è disponibile. }
    function Start(Port: Int): Boolean;
    { Il ciclo di accettazione: va chiamato da dentro una fibra e non torna. Quando arriva un
      segnale d'arresto (PspInstallStopSignals) si smette di accettare, si aspettano le richieste
      in corso fino a PspDrainSeconds e il programma finisce con esito 0. }
    procedure Serve;
  end;

  { Ciò che il programma vuole fare all'arresto ordinato, finite le richieste in corso e prima
    di uscire (salvare le sessioni): una classe derivata, messa in PspStopHook. }
  TPspStopHook = class
  public
    procedure BeforeExit; virtual;
    { Vero finché il programma ha ancora da finire qualcosa che non è una richiesta (un lavoro in
      sottofondo): l'arresto lo aspetta insieme alle richieste, entro PspDrainSeconds. }
    function StillBusy: Boolean; virtual;
  end;

var
  PspStopHook: TPspStopHook;
  { Per quanti secondi, dopo il segnale d'arresto, si serve ancora tutto (--stop-delay): il tempo
    perché chi interroga /ready smetta di mandare richieste. Zero: ci si ferma subito. }
  PspStopDelaySeconds: Int;

{ Arresto ordinato: SIGTERM e SIGINT alzano una bandiera che il ciclo di accettazione guarda.
  Poi, passata l'attesa di PspStopDelaySeconds, non si accettano connessioni e le richieste nuove
  sulle connessioni già aperte ricevono 503 (PspDraining), finché quelle in corso finiscono. }
procedure PspInstallStopSignals;
function PspStopRequested: Boolean;
function PspDraining: Boolean;

{ Legge riga di richiesta e intestazioni (Head arriva senza la riga vuota finale). 0 se va bene,
  altrimenti il codice HTTP con cui rifiutare. ContentLength è -1 se non c'è corpo dichiarato. }
function PspParseHead(const Head: string; Request: TPspHttpRequest; out ContentLength: Int64): Int;
{ Toglie i %XX; con PlusIsSpace un + diventa uno spazio. Falso se un %XX è malformato. }
function PspPercentDecode(const Text: string; PlusIsSpace: Boolean; out Decoded: string): Boolean;
{ nome=valore&nome=valore, come in una query string o in un modulo inviato. }
procedure PspParsePairs(const Raw: string; Pairs: TPspPairs);
{ L'intestazione Cookie: nome=valore; nome=valore. }
procedure PspParseCookies(const Header: string; Pairs: TPspPairs);
function PspStatusText(Status: Int): string;
{ La risposta com'è sul filo. Senza WithBody (HEAD) la lunghezza resta quella vera. }
function PspBuildResponse(Response: TPspHttpResponse; KeepAlive, WithBody: Boolean): string;
{ Vero se dopo questa richiesta la connessione resta aperta. }
function PspKeepsAlive(Request: TPspHttpRequest): Boolean;

implementation

constructor TPspPairs.Create;
begin
  inherited Create();
  Names := TList<String>.Create();
  Values := TList<String>.Create();
end;

procedure TPspPairs.Add(const Name, Value: string);
begin
  Names.Add(Name);
  Values.Add(Value);
end;

function TPspPairs.First(const Name: string): string;
begin
  Result := Item(Name, 1);
end;

function TPspPairs.CountOf(const Name: string): Int;
var
  Index: Int;
begin
  Result := 0;
  for Index := 0 to Names.Count - 1 do
    if Names[Index] = Name then
      Inc(Result);
end;

function TPspPairs.Item(const Name: string; Index: Int): string;
var
  Position, Seen: Int;
begin
  Result := '';
  Seen := 0;
  for Position := 0 to Names.Count - 1 do
    if Names[Position] = Name then
    begin
      Inc(Seen);
      if Seen = Index then
        Exit(Values[Position]);
    end;
end;

constructor TPspHttpRequest.Create;
begin
  inherited Create();
  Method := 'GET';
  Target := '/';
  Path := '/';
  QueryString := '';
  Version := '1.1';
  Headers := TPspPairs.Create();
  Body := '';
end;

function TPspHttpRequest.Header(const Name: string): string;
begin
  Result := Headers.First(LowerCase(Name));
end;

constructor TPspHttpResponse.Create;
begin
  inherited Create();
  Status := 200;
  StatusText := '';
  ContentType := 'text/html; charset=utf-8';
  Headers := TPspPairs.Create();
  Body := '';
end;

procedure TPspHttpResponse.SetText(AStatus: Int; const AContentType, ABody: string);
begin
  Status := AStatus;
  StatusText := '';
  ContentType := AContentType;
  Body := ABody;
end;

function HasLineBreak(const Text: string): Boolean;
var
  Position: Int;
begin
  Result := False;
  for Position := 0 to Length(Text) - 1 do
    if (Text[Position] = 13) or (Text[Position] = 10) or (Text[Position] = 0) then
      Exit(True);
end;

procedure TPspHttpResponse.AddHeader(const Name, Value: string);
begin
  if (Name = '') or HasLineBreak(Name) or HasLineBreak(Value) or (Pos(':', Name) >= 0) then
    Exit;
  Headers.Add(Name, Value);
end;

function PspStatusText(Status: Int): string;
begin
  case Status of
    200: Result := 'OK';
    201: Result := 'Created';
    204: Result := 'No Content';
    301: Result := 'Moved Permanently';
    302: Result := 'Found';
    303: Result := 'See Other';
    304: Result := 'Not Modified';
    400: Result := 'Bad Request';
    401: Result := 'Unauthorized';
    403: Result := 'Forbidden';
    404: Result := 'Not Found';
    405: Result := 'Method Not Allowed';
    408: Result := 'Request Timeout';
    411: Result := 'Length Required';
    413: Result := 'Payload Too Large';
    414: Result := 'URI Too Long';
    429: Result := 'Too Many Requests';
    431: Result := 'Request Header Fields Too Large';
    500: Result := 'Internal Server Error';
    501: Result := 'Not Implemented';
    503: Result := 'Service Unavailable';
    505: Result := 'HTTP Version Not Supported';
  else
    Result := 'Status';
  end;
end;

function HexValue(Code: Int): Int;
begin
  if (Code >= 48) and (Code <= 57) then
    Result := Code - 48
  else if (Code >= 65) and (Code <= 70) then
    Result := Code - 55
  else if (Code >= 97) and (Code <= 102) then
    Result := Code - 87
  else
    Result := -1;
end;

function PspPercentDecode(const Text: string; PlusIsSpace: Boolean; out Decoded: string): Boolean;
var
  Builder: TStringBuilder;
  Position, High, Low: Int;
begin
  Result := True;
  Builder := TStringBuilder.Create();
  Position := 0;
  while Position < Length(Text) do
  begin
    if (Text[Position] = 43) and PlusIsSpace then
      Builder.AppendByte(32)
    else if Text[Position] = 37 then
    begin
      High := -1;
      Low := -1;
      if Position + 2 < Length(Text) then
      begin
        High := HexValue(Text[Position + 1]);
        Low := HexValue(Text[Position + 2]);
      end;
      if (High < 0) or (Low < 0) then
      begin
        { un % che non è un codice resta com'è, ma lo si fa sapere }
        Result := False;
        Builder.AppendByte(37);
      end
      else
      begin
        Builder.AppendByte(UInt8(High * 16 + Low));
        Position := Position + 2;
      end;
    end
    else
      Builder.AppendByte(Text[Position]);
    Inc(Position);
  end;
  Decoded := Builder.ToString();
end;

procedure PspParsePairs(const Raw: string; Pairs: TPspPairs);
var
  Parts: TList<String>;
  Index, Equals: Int;
  Name, Value: string;
begin
  if Raw = '' then
    Exit;
  Parts := SplitChar(Raw, 38);
  for Index := 0 to Parts.Count - 1 do
  begin
    if Parts[Index] = '' then
      Continue;
    Equals := Pos('=', Parts[Index]);
    if Equals < 0 then
    begin
      PspPercentDecode(Parts[Index], True, Name);
      Value := '';
    end
    else
    begin
      PspPercentDecode(Copy(Parts[Index], 0, Equals), True, Name);
      PspPercentDecode(Copy(Parts[Index], Equals + 1, Length(Parts[Index]) - Equals - 1), True, Value);
    end;
    Pairs.Add(Name, Value);
  end;
end;

procedure PspParseCookies(const Header: string; Pairs: TPspPairs);
var
  Parts: TList<String>;
  Index, Equals: Int;
  Part: string;
begin
  if Header = '' then
    Exit;
  Parts := SplitChar(Header, 59);
  for Index := 0 to Parts.Count - 1 do
  begin
    Part := Trim(Parts[Index]);
    Equals := Pos('=', Part);
    if Equals > 0 then
      Pairs.Add(Copy(Part, 0, Equals), Copy(Part, Equals + 1, Length(Part) - Equals - 1));
  end;
end;

function IsTokenText(const Text: string): Boolean;
var
  Position, Code: Int;
begin
  Result := Text <> '';
  for Position := 0 to Length(Text) - 1 do
  begin
    Code := Text[Position];
    if (Code <= 32) or (Code >= 127) or (Pos(Chr(Code), '()<>@,;:\"/[]?={}') >= 0) then
      Exit(False);
  end;
end;

function PspParseHead(const Head: string; Request: TPspHttpRequest; out ContentLength: Int64): Int;
var
  Lines, Words: TList<String>;
  Line, Name, Value, Lengths: string;
  Index, Colon, Mark, Position: Int;
  Number: Int64;
begin
  ContentLength := -1;
  Lines := SplitChar(Head, 10);
  for Index := 0 to Lines.Count - 1 do
  begin
    Line := Lines[Index];
    if (Length(Line) > 0) and (Line[Length(Line) - 1] = 13) then
      Lines[Index] := Copy(Line, 0, Length(Line) - 1);
  end;
  if (Lines.Count = 0) or (Lines[0] = '') then
    Exit(400);
  Words := SplitChar(Lines[0], 32);
  if Words.Count <> 3 then
    Exit(400);
  Request.Method := Words[0];
  for Position := 0 to Length(Request.Method) - 1 do
    if (Request.Method[Position] < 65) or (Request.Method[Position] > 90) then
      Exit(400);
  if Request.Method = '' then
    Exit(400);
  if Words[2] = 'HTTP/1.1' then
    Request.Version := '1.1'
  else if Words[2] = 'HTTP/1.0' then
    Request.Version := '1.0'
  else if Copy(Words[2], 0, 5) = 'HTTP/' then
    Exit(505)
  else
    Exit(400);
  Request.Target := Words[1];
  if Length(Request.Target) > PspMaxTargetBytes then
    Exit(414);
  if (Request.Target = '') or (Request.Target[0] <> 47) then
    Exit(400);
  for Position := 0 to Length(Request.Target) - 1 do
    if (Request.Target[Position] <= 32) or (Request.Target[Position] = 127) then
      Exit(400);
  Mark := Pos('?', Request.Target);
  if Mark < 0 then
  begin
    Line := Request.Target;
    Request.QueryString := '';
  end
  else
  begin
    Line := Copy(Request.Target, 0, Mark);
    Request.QueryString := Copy(Request.Target, Mark + 1, Length(Request.Target) - Mark - 1);
  end;
  Request.RawPath := Line;
  if not PspPercentDecode(Line, False, Request.Path) or (Pos(Chr(0), Request.Path) >= 0) then
    Exit(400);
  if Lines.Count - 1 > PspMaxHeaders then
    Exit(431);
  Lengths := '';
  for Index := 1 to Lines.Count - 1 do
  begin
    Line := Lines[Index];
    if Line = '' then
      Continue;
    Colon := Pos(':', Line);
    if Colon <= 0 then
      Exit(400);
    Name := Copy(Line, 0, Colon);
    { niente spazi nel nome né righe di continuazione: sono il modo classico di confondere due server }
    if not IsTokenText(Name) then
      Exit(400);
    Name := LowerCase(Name);
    Value := Trim(Copy(Line, Colon + 1, Length(Line) - Colon - 1));
    for Position := 0 to Length(Value) - 1 do
      if (Value[Position] < 32) and (Value[Position] <> 9) then
        Exit(400);
    Request.Headers.Add(Name, Value);
    if Name = 'transfer-encoding' then
      Exit(501);
    if Name = 'content-length' then
    begin
      if (Lengths <> '') and (Lengths <> Value) then
        Exit(400);
      Lengths := Value;
      if (Value = '') or (Length(Value) > 15) then
        Exit(400);
      Number := 0;
      for Position := 0 to Length(Value) - 1 do
      begin
        if (Value[Position] < 48) or (Value[Position] > 57) then
          Exit(400);
        Number := Number * 10 + (Value[Position] - 48);
      end;
      ContentLength := Number;
    end;
  end;
  Result := 0;
end;

function PspKeepsAlive(Request: TPspHttpRequest): Boolean;
var
  Wanted: string;
begin
  Wanted := LowerCase(Request.Header('connection'));
  if Request.Version = '1.0' then
    Result := Pos('keep-alive', Wanted) >= 0
  else
    Result := Pos('close', Wanted) < 0;
end;

function PspBuildResponse(Response: TPspHttpResponse; KeepAlive, WithBody: Boolean): string;
var
  Builder: TStringBuilder;
  Reason: string;
  Index: Int;
begin
  Reason := Response.StatusText;
  if Reason = '' then
    Reason := PspStatusText(Response.Status);
  Builder := TStringBuilder.Create();
  Builder.Append('HTTP/1.1 ' + IntToStr(Response.Status) + ' ' + Reason + #13#10);
  if Response.ContentType <> '' then
    Builder.Append('Content-Type: ' + Response.ContentType + #13#10);
  { un 304 non ha corpo, e la sua lunghezza direbbe a una cache che la copia tenuta è vuota }
  if Response.Status <> 304 then
    Builder.Append('Content-Length: ' + IntToStr(Length(Response.Body)) + #13#10);
  if KeepAlive then
    Builder.Append('Connection: keep-alive' + #13#10)
  else
    Builder.Append('Connection: close' + #13#10);
  for Index := 0 to Response.Headers.Names.Count - 1 do
    Builder.Append(Response.Headers.Names[Index] + ': ' + Response.Headers.Values[Index] + #13#10);
  Builder.Append(#13#10);
  if WithBody and (Response.Status <> 304) then
    Builder.Append(Response.Body);
  Result := Builder.ToString();
end;

constructor TPspHttpConnections.Create(App: IPspHttpHandler);
begin
  inherited Create();
  FActive := 0;
  FOpen := 0;
  FActiveLock := TPspLock.Create();
  FApp := App;
  MaxBodyBytes := PspDefaultMaxBodyBytes;
  ReadTimeoutMs := PspDefaultReadTimeoutMs;
  Auxiliary := False;
end;

function memmove(Target, Source: Pointer; Count: Int64): Pointer; external name 'memmove';
function shutdown(Fd, How: Int32): Int32; external name 'shutdown';
function c_fflush(Stream: Pointer): Int32; external name 'fflush';
procedure c_exit_at_once(Code: Int32); external name '_exit';

type
  { Legge le richieste di una connessione in un blocco suo, che resta per tutta la connessione: ciò che
    arriva oltre la fine di una richiesta è l'inizio della successiva. Al posto di Read e ReadFull della
    libreria, che a ogni lettura prendono un blocco di memoria e lo ricopiano un byte alla volta: sopra i
    2 KB ogni blocco è una chiamata al sistema, e con molti thread è lì che ci si mette in fila. }
  TPspRequestReader = class
  private
    FFd: Int;
    FTimeoutMs: Int64;
    FBuffer: string;
    { quanti byte di FBuffer sono arrivati e non ancora usati }
    FFilled: Int;
    function Receive(Target: PChar; Room: Int): Int;
    procedure Consume(Count: Int);
  public
    constructor Create(Fd: Int; TimeoutMs: Int64);
    { Fino alla riga vuota. 0 se va bene, -1 se il cliente ha chiuso senza mandare nulla, altrimenti il
      codice HTTP con cui rifiutare. }
    function ReadHead(out Head: string): Int;
    { Il corpo, Count byte: falso se il cliente chiude prima. Ciò che non è già arrivato si legge
      direttamente nel testo del corpo. }
    function ReadBody(Count: Int; out Body: string): Boolean;
    { Legge e butta ciò che il cliente sta ancora mandando, fino a MaxBytes byte e per MaxMs millisecondi
      in tutto: vedi il rifiuto in HandleFrom. }
    procedure Discard(MaxBytes, MaxMs: Int64);
  end;

constructor TPspRequestReader.Create(Fd: Int; TimeoutMs: Int64);
begin
  FFd := Fd;
  FTimeoutMs := TimeoutMs;
  FBuffer := '';
  FFilled := 0;
end;

{ Quanti byte sono arrivati; zero o meno: il cliente ha chiuso, un errore, o il tempo massimo. }
function TPspRequestReader.Receive(Target: PChar; Room: Int): Int;
begin
  Result := Int(FiberRecvT(FFd, Target, Int64(Room), FTimeoutMs));
end;

{ Toglie dall'inizio del blocco i byte usati. }
procedure TPspRequestReader.Consume(Count: Int);
var
  Start: PChar;
begin
  if Count < FFilled then
  begin
    Start := PChar(FBuffer);
    memmove(Start, Start + Count, Int64(FFilled - Count));
  end;
  FFilled := FFilled - Count;
end;

function TPspRequestReader.ReadHead(out Head: string): Int;
var
  Start: PChar;
  Position, Received: Int;
  SomethingArrived: Boolean;
begin
  Head := '';
  if FBuffer = '' then
    SetLength(FBuffer, PspReadBufferBytes);
  Position := 0;
  SomethingArrived := FFilled > 0;
  while True do
  begin
    Start := PChar(FBuffer);
    while Position + 3 < FFilled do
    begin
      if (Byte(Start[Position]) = 13) and (Byte(Start[Position + 1]) = 10)
        and (Byte(Start[Position + 2]) = 13) and (Byte(Start[Position + 3]) = 10) then
      begin
        { il tetto vale anche se la fine è arrivata nella stessa lettura che lo supera }
        if Position > PspMaxHeadBytes then
          Exit(431);
        Head := Copy(FBuffer, 0, Position);
        Consume(Position + 4);
        Exit(0);
      end;
      Position := Position + 1;
    end;
    if FFilled > PspMaxHeadBytes then
      Exit(431);
    if FFilled = Length(FBuffer) then
    begin
      SetLength(FBuffer, Length(FBuffer) * 2);
      Start := PChar(FBuffer);
    end;
    Received := Receive(Start + FFilled, Length(FBuffer) - FFilled);
    if Received <= 0 then
    begin
      if SomethingArrived then
        Exit(400);
      Exit(-1);
    end;
    SomethingArrived := True;
    FFilled := FFilled + Received;
  end;
end;

procedure TPspRequestReader.Discard(MaxBytes, MaxMs: Int64);
var
  Deadline, RemainingMs, Total, Received: Int64;
begin
  if FBuffer = '' then
    SetLength(FBuffer, PspReadBufferBytes);
  Deadline := MonotonicNowNs() + MaxMs * 1000000;
  Total := 0;
  while Total <= MaxBytes do
  begin
    RemainingMs := (Deadline - MonotonicNowNs()) div 1000000;
    if RemainingMs <= 0 then
      Break;
    Received := FiberRecvT(FFd, PChar(FBuffer), Int64(Length(FBuffer)), RemainingMs);
    if Received <= 0 then
      Break;
    Total := Total + Received;
  end;
end;

function TPspRequestReader.ReadBody(Count: Int; out Body: string): Boolean;
var
  Text: string;
  Start: PChar;
  Got, Received: Int;
begin
  Body := '';
  if Count <= FFilled then
  begin
    Body := Copy(FBuffer, 0, Count);
    Consume(Count);
    Exit(True);
  end;
  SetLength(Text, Count);
  Start := PChar(Text);
  Got := FFilled;
  if Got > 0 then
    memmove(Start, PChar(FBuffer), Int64(Got));
  FFilled := 0;
  while Got < Count do
  begin
    Received := Receive(Start + Got, Count - Got);
    if Received <= 0 then
      Exit(False);
    Got := Got + Received;
  end;
  Body := Text;
  Result := True;
end;

procedure TPspHttpConnections.CountActive(Change: Int);
begin
  FActiveLock.Lock();
  FActive := FActive + Change;
  FActiveLock.Unlock();
end;

function TPspHttpConnections.ActiveRequests: Int;
begin
  FActiveLock.Lock();
  Result := FActive;
  FActiveLock.Unlock();
end;

procedure TPspHttpConnections.CountOpen(Change: Int);
begin
  FActiveLock.Lock();
  FOpen := FOpen + Change;
  FActiveLock.Unlock();
end;

function TPspHttpConnections.OpenConnections: Int;
begin
  FActiveLock.Lock();
  Result := FOpen;
  FActiveLock.Unlock();
end;

procedure TPspHttpConnections.Handle(AConn: TTcpConn);
begin
  HandleFrom(AConn, '');
end;

procedure TPspHttpConnections.HandleFrom(AConn: TTcpConn; const RemoteAddress: string);
var
  Head, Body: string;
  Reader: TPspRequestReader;
  Request: TPspHttpRequest;
  Response: TPspHttpResponse;
  Refusal: Int;
  ContentLength, StartedMs: Int64;
  KeepAlive: Boolean;
begin
  AConn.ReadTimeoutMs := ReadTimeoutMs;
  AConn.WriteTimeoutMs := ReadTimeoutMs;
  Reader := TPspRequestReader.Create(AConn.Fd, ReadTimeoutMs);
  KeepAlive := True;
  CountOpen(1);
  try
  while KeepAlive do
  begin
    Refusal := Reader.ReadHead(Head);
    if Refusal < 0 then
      Break;
    { le misure (pspmetrics) contano le richieste del sito, non quelle della porta dello stato:
      dalle intestazioni lette alla risposta scritta }
    StartedMs := InstantNow().ToUnixMillis();
    Request := TPspHttpRequest.Create();
    Request.RemoteAddress := RemoteAddress;
    Response := TPspHttpResponse.Create();
    ContentLength := -1;
    if Refusal = 0 then
      Refusal := PspParseHead(Head, Request, ContentLength);
    if (Refusal = 0) and (ContentLength > MaxBodyBytes) then
      Refusal := 413;
    if (Refusal = 0) and (ContentLength > 0) then
    begin
      if not Reader.ReadBody(Int(ContentLength), Body) then
        Refusal := 400;
      Request.Body := Body;
    end;
    if Refusal <> 0 then
    begin
      Response.SetText(Refusal, 'text/plain; charset=utf-8', IntToStr(Refusal) + ' ' + PspStatusText(Refusal));
      AConn.Write(PspBuildResponse(Response, False, True));
      if not Auxiliary then
        PspCountRequest(Refusal, InstantNow().ToUnixMillis() - StartedMs);
      { Chiudere subito, con dati del cliente non ancora letti, fa troncare la connessione dal sistema e
        il cliente può non vedere il rifiuto: si chiude solo la scrittura e si butta ciò che arriva
        ancora, con un tetto di tempo e uno di byte perché non sia un modo per tenerci occupati. }
      shutdown(Int32(AConn.Fd), 1);
      Reader.Discard(Int64(MaxBodyBytes) * 2, PspRefusalLingerMs);
      Break;
    end;
    if PspDraining() and not Auxiliary then
    begin
      { il programma si sta fermando: questa richiesta non comincia. Chi l'ha mandata sa che non è
        stata eseguita e può riproporla (a un altro programma, o a questo quando riparte). }
      Response.SetText(503, 'text/plain; charset=utf-8', '503 Service Unavailable');
      Response.AddHeader('Retry-After', IntToStr(PspStopRetryAfterSeconds));
      AConn.Write(PspBuildResponse(Response, False, Request.Method <> 'HEAD'));
      PspCountRequest(503, InstantNow().ToUnixMillis() - StartedMs);
      Break;
    end;
    { dal segnale d'arresto ogni risposta chiude la sua connessione: quelle che il proxy tiene
      aperte finiscono con una risposta intera, non troncate all'uscita }
    KeepAlive := PspKeepsAlive(Request) and not PspStopRequested();
    CountActive(1);
    try
      try
        FApp.Handle(Request, Response);
      except
        on E: Exception do
        begin
          Response := TPspHttpResponse.Create();
          Response.SetText(500, 'text/plain; charset=utf-8', '500 Internal Server Error');
          KeepAlive := False;
        end;
      end;
      if not AConn.Write(PspBuildResponse(Response, KeepAlive, Request.Method <> 'HEAD')) then
        KeepAlive := False;
      if not Auxiliary then
        PspCountRequest(Response.Status, InstantNow().ToUnixMillis() - StartedMs);
    finally
      CountActive(-1);
    end;
  end;
  finally
    CountOpen(-1);
  end;
end;

function c_close(Fd: Int32): Int32; external name 'close';
function c_signal(Number: Int32; Handler: Pointer): Pointer; external name 'signal';

var
  GStopSignal: Int32;
  GDraining: Int32;
  { quando il segnale d'arresto è stato visto la prima volta (il gestore del segnale non può
    leggere l'ora): da lì si conta l'attesa di PspStopDelaySeconds }
  GStopSeenMs: Int64;

{ Gira dentro il gestore del segnale: può solo scrivere la bandiera. }
procedure OnStopSignal(Number: Int32);
begin
  GStopSignal := 1;
end;

procedure TPspStopHook.BeforeExit;
begin
end;

function TPspStopHook.StillBusy: Boolean;
begin
  Result := False;
end;

procedure PspInstallStopSignals;
begin
  GStopSignal := 0;
  GDraining := 0;
  GStopSeenMs := 0;
  c_signal(15, Pointer(@OnStopSignal));
  c_signal(2, Pointer(@OnStopSignal));
end;

function PspStopRequested: Boolean;
begin
  Result := GStopSignal <> 0;
end;

{ Non dipende dalla fibra che conduce l'arresto: con una pagina che tiene occupato il suo thread
  quella può svegliarsi tardi, e intanto non si deve accettare altro. Senza attesa vale dal segnale;
  con l'attesa, dal momento in cui qualcuno (una richiesta, il ciclo d'accettazione) ha visto il
  segnale: due thread possono scriverlo insieme, a un millisecondo di distanza, e non importa. }
function PspDraining: Boolean;
var
  NowMs: Int64;
begin
  if GDraining <> 0 then
    Exit(True);
  if GStopSignal = 0 then
    Exit(False);
  if PspStopDelaySeconds <= 0 then
    Exit(True);
  NowMs := InstantNow().ToUnixMillis();
  if GStopSeenMs = 0 then
    GStopSeenMs := NowMs;
  Result := NowMs - GStopSeenMs >= Int64(PspStopDelaySeconds) * 1000;
end;

function getpeername(Fd: Int32; Address, AddressLength: Pointer): Int32; external name 'getpeername';

{ L'indirizzo IPv4 dall'altra parte di una connessione (si ascolta solo su IPv4); '' se non si sa. }
function PeerAddress(Fd: Int): string;
var
  Address: array[0..31] of UInt8;
  AddressLength: array[0..0] of UInt32;
begin
  Result := '';
  AddressLength[0] := 32;
  if getpeername(Int32(Fd), @Address[0], @AddressLength[0]) <> 0 then
    Exit;
  { struct sockaddr_in: famiglia (2 byte), porta (2), indirizzo (4) }
  if AddressLength[0] < 8 then
    Exit;
  Result := IntToStr(Address[4]) + '.' + IntToStr(Address[5]) + '.' + IntToStr(Address[6]) + '.' + IntToStr(Address[7]);
end;

{ Una fibra serve una connessione dopo l'altra, e fra l'una e l'altra aspetta ferma. Le fibre si
  riusano perché la libreria (Blaise 0.17.0-SNAPSHOT) trattiene circa 170 byte per ogni fibra creata:
  con una fibra nuova per connessione la memoria crescerebbe senza fine. Se ne creano di nuove
  solo quando tutte sono occupate.
  Riceve l'ascoltatore come puntatore nudo: vive quanto il programma. }
procedure WorkerFiber(Arg: Pointer);
var
  Listener: TPspHttpListener;
  Me: TFiberTask;
  Fd: Int;
  Conn: TTcpConn;
begin
  Listener := TPspHttpListener(Arg);
  Me := CurrentFiberTask();
  while True do
  begin
    Fd := Listener.NextConnection(Me);
    if Fd = PspLeavePool then
      Break;
    if Fd = PspWaitForConnection then
    begin
      { un risveglio arrivato fra NextConnection e qui non si perde: la libreria se lo segna e
        non ferma la fibra; uno di troppo fa solo un altro giro }
      FiberParkCurrent();
      Continue;
    end;
    Conn := TTcpConn.Create(Fd);
    try
      try
        Listener.FConnections.HandleFrom(Conn, PeerAddress(Fd));
      except
        { un errore su una connessione non deve togliere la fibra alle prossime }
        on E: Exception do
          Conn.Close();
      end;
    finally
      Conn.Close();
    end;
    Conn := nil;
  end;
end;

constructor TPspHttpListener.Create(Connections: TPspHttpConnections);
begin
  inherited Create();
  FConnections := Connections;
  FListenFd := -1;
  FAcceptTask := nil;
  StackBytes := 0;
  Auxiliary := False;
  FQueueLock := TPspLock.Create();
  FPending := TList<Int>.Create();
  FIdle := TList<TFiberTask>.Create();
end;

function TPspHttpListener.Start(Port: Int): Boolean;
begin
  FListenFd := TcpListen(INADDR_LOOPBACK, UInt16(Port), 128);
  Result := FListenFd >= 0;
  if Result then
    SetNonBlocking(FListenFd);
end;

{ Affida una connessione accettata: a una fibra ferma se c'è, altrimenti a una nuova. }
procedure TPspHttpListener.Dispatch(Fd: Int);
var
  Waiting: TFiberTask;
begin
  Waiting := nil;
  FQueueLock.Lock();
  try
    FPending.Add(Fd);
    if FIdle.Count > 0 then
    begin
      Waiting := FIdle[FIdle.Count - 1];
      FIdle.Delete(FIdle.Count - 1);
    end;
  finally
    FQueueLock.Unlock();
  end;
  if Waiting <> nil then
    FiberResume(Waiting)
  else
    SpawnFiber(@WorkerFiber, Pointer(Self), StackBytes);
end;

{ La prossima connessione per la fibra Me; se non ce n'è, la segna fra le ferme
  (PspWaitForConnection) o, se di ferme ce ne sono già abbastanza, la congeda (PspLeavePool). }
function TPspHttpListener.NextConnection(Me: TFiberTask): Int;
var
  Place: Int;
begin
  FQueueLock.Lock();
  try
    Place := FIdle.IndexOf(Me);
    if FPending.Count > 0 then
    begin
      Result := FPending[0];
      FPending.Delete(0);
      if Place >= 0 then
        FIdle.Delete(Place);
    end
    else if Place >= 0 then
      Result := PspWaitForConnection
    else if FIdle.Count >= PspMaxIdleFibers then
      Result := PspLeavePool
    else
    begin
      FIdle.Add(Me);
      Result := PspWaitForConnection;
    end;
  finally
    FQueueLock.Unlock();
  end;
end;

{ Ogni tanto riprova l'accettazione anche se nessuno l'ha svegliata. Serve perché nella
  libreria (Blaise 0.17.0-SNAPSHOT) può capitare che tutti i thread dormano e nessuno interroghi più
  epoll: le connessioni restano in coda finché qualcosa non sveglia lo scheduler. Un risveglio
  in più è innocuo: il ciclo di accettazione riprova e, se non c'è nulla, torna ad aspettare. }
procedure PulseFiber(Arg: Pointer);
var
  Listener: TPspHttpListener;
  Waited: Int;
begin
  Listener := TPspHttpListener(Arg);
  { l'ascoltatore ausiliario gira finché il programma esce: l'arresto lo conduce quello del sito }
  while Listener.Auxiliary or not PspStopRequested() do
  begin
    FiberSleep(PspAcceptPulseMs);
    FiberResume(Listener.FAcceptTask);
  end;
  { Arresto ordinato. Per PspStopDelaySeconds si serve ancora tutto (intanto /ready dice che ci si
    sta fermando). Poi si smette d'ascoltare (chi arriva ora viene rifiutato dal sistema e il proxy
    lo manda altrove), si aspettano le richieste in corso, e il programma finisce con esito 0. }
  while not PspDraining() do
  begin
    FiberSleep(PspAcceptPulseMs);
    FiberResume(Listener.FAcceptTask);
  end;
  GDraining := 1;
  shutdown(Int32(Listener.FListenFd), 2);
  Waited := 0;
  while ((Listener.FConnections.ActiveRequests() > 0) or ((PspStopHook <> nil) and PspStopHook.StillBusy()))
    and (Waited < PspDrainSeconds * 20) do
  begin
    FiberSleep(50);
    Inc(Waited);
  end;
  if PspStopHook <> nil then
    PspStopHook.BeforeExit();
  { Non Halt: Halt rilascia le variabili globali del programma e poi fa liberare a questo thread
    la sua memoria, mentre gli altri thread dello scheduler girano ancora e le usano (il reattore):
    una volta ogni tanto il programma finiva con un errore di segmento invece che con 0. Ciò che
    andava salvato è salvato qui sopra: si esce subito, senza smontare nulla. }
  c_fflush(nil);
  c_exit_at_once(0);
end;

procedure TPspHttpListener.Serve;
var
  Fd, Failures: Int;
begin
  Failures := 0;
  FAcceptTask := CurrentFiberTask();
  { l'ascoltatore vive quanto il programma: il puntatore nudo resta valido }
  SpawnFiber(@PulseFiber, Pointer(Self));
  while True do
  begin
    Fd := FiberAccept(FListenFd);
    if PspDraining() and not Auxiliary then
    begin
      { arresto in corso (lo conduce PulseFiber): ciò che arriva adesso non si serve }
      if Fd >= 0 then
        c_close(Int32(Fd));
      FiberSleep(50);
      Continue;
    end;
    if Fd < 0 then
    begin
      { connessione caduta prima d'essere accettata, o descrittori finiti: si riprova, con una
        pausa se insiste, per non girare a vuoto }
      Inc(Failures);
      if Failures > 10 then
        FiberSleep(50);
      Continue;
    end;
    Failures := 0;
    Dispatch(Fd);
  end;
end;

end.
