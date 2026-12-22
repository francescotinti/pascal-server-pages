{ Un cliente di Redis (e di Valkey), il minimo che serve a tenere valori con una scadenza:
  GET, SET con EX, DEL, PING, più AUTH e SELECT all'apertura. Protocollo RESP2 su un socket di
  libc, con un tempo massimo per ogni lettura e scrittura; niente TLS.
  L'unità non dipende dal resto del motore (solo SysUtils e libc): può diventare una libreria
  a sé. Una connessione non si usa da due thread insieme: chi ne tiene più d'una le mette da
  parte per conto suo (pspsessionredis). }
unit pspredis;

interface

uses
  SysUtils, StrUtils, Generics.Collections;

const
  PspRedisDefaultPort = 6379;
  { una risposta più lunga di così chiude la connessione }
  PspRedisMaxReply = 16 * 1024 * 1024;

type
  { Un errore del dialogo o una risposta «-ERR …» del server. Il testo non porta mai la
    parola d'ordine. }
  EPspRedis = class(Exception);

  TPspRedisTarget = class
  public
    Host, User, Password: string;
    Port, Database: Int;
  end;

  TPspRedisReplyKind = (rrkStatus, rrkInteger, rrkText, rrkNil, rrkList);

  TPspRedis = class
  private
    FSocket: Int32;
    FPending: string;
    FBuffer: Pointer;
    FFailed: Boolean;
    procedure Fail(const Problem: string);
    procedure Fill;
    function ReadLine: string;
    function ReadBytes(Count: Int): string;
    procedure Put(const Data: string);
    function ReadReply(Items: TList<String>; Nested: Boolean; out Text: string; out Number: Int64): TPspRedisReplyKind;
  public
    { Apre la connessione, e si presenta (AUTH) e sceglie la base (SELECT) se l'indirizzo lo
      chiede. TimeoutMs vale per la connessione e per ogni lettura e scrittura. }
    constructor Create(Target: TPspRedisTarget; TimeoutMs: Int);
    procedure Close;
    { Un comando qualunque, coi suoi argomenti: il tipo della risposta, e il testo o il numero.
      Una risposta d'errore del server è un'eccezione (la connessione resta buona). Di una
      risposta a elenco gli elementi vanno in Items, in fila (i numeri come testo, un nullo
      come testo vuoto); con Items nil un elenco non è atteso. }
    function Command(Args: TList<String>; out Text: string; out Number: Int64): TPspRedisReplyKind;
    function Query(Args: TList<String>; Items: TList<String>): TPspRedisReplyKind;
    { Tutti i campi di un hash (HGETALL), nelle due liste di pari passo: falso se la chiave non c'è. }
    function HashAll(const Key: string; Fields, Values: TList<String>): Boolean;
    { In una transazione del server (MULTI … EXEC): scrive quei campi, toglie quelli di
      Removed, e dà alla chiave Seconds secondi di vita. }
    procedure HashStore(const Key: string; Fields, Values, Removed: TList<String>; Seconds: Int64);
    function Get(const Key: string; out Value: string): Boolean;
    { Seconds 0 = senza scadenza. }
    procedure Store(const Key, Value: string; Seconds: Int64);
    { SET … NX: scrive solo se la chiave non c'è; vero se ha scritto. }
    function StoreIfAbsent(const Key, Value: string; Seconds: Int64): Boolean;
    function Delete(const Key: string): Boolean;
    procedure Ping;
    { Vero dopo un errore del socket o del protocollo: la connessione non si usa più. }
    property Failed: Boolean read FFailed;
  end;

{ redis://[UTENTE:PAROLA@ | :PAROLA@]HOST[:PORTA][/NUMERO]; nella parola i caratteri speciali
  vanno scritti come %XX. Un indirizzo sbagliato è un'eccezione che non riporta la parola. }
function PspRedisParseTarget(const Address: string): TPspRedisTarget;
{ Il comando come va sul filo: *N, poi ogni argomento come $lunghezza e testo. }
function PspRedisEncode(Args: TList<String>): string;

implementation

function c_malloc(Size: UInt64): Pointer; external name 'malloc';
procedure c_free(Memory: Pointer); external name 'free';
function c_memset(Target: Pointer; Value: Int32; Count: UInt64): Pointer; external name 'memset';
function c_memcpy(Target, Source: Pointer; Count: UInt64): Pointer; external name 'memcpy';
function c_getaddrinfo(Host, Service, Hints: Pointer; Found: Pointer): Int32; external name 'getaddrinfo';
procedure c_freeaddrinfo(Found: Pointer); external name 'freeaddrinfo';
function c_socket(Family, Kind, Protocol: Int32): Int32; external name 'socket';
function c_setsockopt(Socket, Level, Name: Int32; Value: Pointer; Size: Int32): Int32; external name 'setsockopt';
function c_connect(Socket: Int32; Address: Pointer; Size: Int32): Int32; external name 'connect';
function c_send(Socket: Int32; Data: Pointer; Count: UInt64; Flags: Int32): Int64; external name 'send';
function c_recv(Socket: Int32; Data: Pointer; Count: UInt64; Flags: Int32): Int64; external name 'recv';
function c_close(Socket: Int32): Int32; external name 'close';

const
  { Linux: SOCK_STREAM, SOCK_CLOEXEC, SOL_SOCKET, SO_RCVTIMEO, SO_SNDTIMEO, MSG_NOSIGNAL,
    IPPROTO_TCP, TCP_NODELAY }
  SocketStream = 1;
  SocketCloseOnExec = 524288;
  LevelSocket = 1;
  OptionReceiveTimeout = 20;
  OptionSendTimeout = 21;
  SendNoSignal = 16384;
  LevelTcp = 6;
  OptionNoDelay = 1;
  ReadBufferSize = 4096;
  WrongAddress = 'indirizzo di Redis non valido: atteso redis://[:PAROLA@]HOST[:PORTA][/NUMERO]';

function ParseNumber(const Text: string; out Number: Int64): Boolean;
var
  Position, First: Int;
begin
  Number := 0;
  Result := False;
  First := 0;
  if (Text <> '') and (Text[0] = 45) then
    First := 1;
  if (Length(Text) <= First) or (Length(Text) > 18) then
    Exit;
  for Position := First to Length(Text) - 1 do
  begin
    if (Text[Position] < 48) or (Text[Position] > 57) then
      Exit;
    Number := Number * 10 + (Text[Position] - 48);
  end;
  if First = 1 then
    Number := -Number;
  Result := True;
end;

function HexDigit(Code: Int): Int;
begin
  if (Code >= 48) and (Code <= 57) then
    Result := Code - 48
  else if (Code >= 97) and (Code <= 102) then
    Result := Code - 87
  else if (Code >= 65) and (Code <= 70) then
    Result := Code - 55
  else
    Result := -1;
end;

{ %XX → il byte; un % malfatto è un indirizzo sbagliato. }
function PercentDecode(const Text: string): string;
var
  Builder: TStringBuilder;
  Position, High, Low: Int;
begin
  if Pos('%', Text) < 0 then
    Exit(Text);
  Builder := TStringBuilder.Create();
  Position := 0;
  while Position < Length(Text) do
  begin
    if Text[Position] = 37 then
    begin
      if Position + 2 > Length(Text) - 1 then
        raise EPspRedis.Create(WrongAddress);
      High := HexDigit(Text[Position + 1]);
      Low := HexDigit(Text[Position + 2]);
      if (High < 0) or (Low < 0) then
        raise EPspRedis.Create(WrongAddress);
      Builder.Append(Chr(High * 16 + Low));
      Position := Position + 3;
    end
    else
    begin
      Builder.Append(Copy(Text, Position, 1));
      Position := Position + 1;
    end;
  end;
  Result := Builder.ToString();
end;

function PspRedisParseTarget(const Address: string): TPspRedisTarget;
var
  Rest, Credentials, Place, PortText: string;
  Position, At, Colon, Slash: Int;
  Number: Int64;
begin
  if Copy(Address, 0, 9) = 'rediss://' then
    raise EPspRedis.Create('Redis con TLS (rediss://) non c''è: la connessione va tenuta su una rete fidata');
  if Copy(Address, 0, 8) <> 'redis://' then
    raise EPspRedis.Create(WrongAddress);
  Result := TPspRedisTarget.Create();
  Result.Port := PspRedisDefaultPort;
  Result.Database := 0;
  Result.User := '';
  Result.Password := '';
  Rest := Copy(Address, 8, Length(Address) - 8);
  { l'ultima chiocciola separa chi entra dal posto }
  At := -1;
  for Position := 0 to Length(Rest) - 1 do
    if Rest[Position] = 64 then
      At := Position;
  Place := Rest;
  if At >= 0 then
  begin
    Credentials := Copy(Rest, 0, At);
    Place := Copy(Rest, At + 1, Length(Rest) - At - 1);
    Colon := Pos(':', Credentials);
    if Colon < 0 then
      Result.Password := PercentDecode(Credentials)
    else
    begin
      Result.User := PercentDecode(Copy(Credentials, 0, Colon));
      Result.Password := PercentDecode(Copy(Credentials, Colon + 1, Length(Credentials) - Colon - 1));
    end;
  end;
  Slash := Pos('/', Place);
  if Slash >= 0 then
  begin
    if (Slash < Length(Place) - 1) then
    begin
      if not ParseNumber(Copy(Place, Slash + 1, Length(Place) - Slash - 1), Number) or (Number < 0) or (Number > 1023) then
        raise EPspRedis.Create(WrongAddress);
      Result.Database := Int(Number);
    end;
    Place := Copy(Place, 0, Slash);
  end;
  Colon := Pos(':', Place);
  if Colon >= 0 then
  begin
    PortText := Copy(Place, Colon + 1, Length(Place) - Colon - 1);
    if not ParseNumber(PortText, Number) or (Number < 1) or (Number > 65535) then
      raise EPspRedis.Create(WrongAddress);
    Result.Port := Int(Number);
    Place := Copy(Place, 0, Colon);
  end;
  if Place = '' then
    raise EPspRedis.Create(WrongAddress);
  for Position := 0 to Length(Place) - 1 do
    if (Place[Position] <= 32) or (Place[Position] = 127) then
      raise EPspRedis.Create(WrongAddress);
  Result.Host := Place;
end;

function PspRedisEncode(Args: TList<String>): string;
var
  Builder: TStringBuilder;
  Index: Int;
begin
  Builder := TStringBuilder.Create();
  Builder.Append('*' + IntToStr(Args.Count) + #13#10);
  for Index := 0 to Args.Count - 1 do
  begin
    Builder.Append('$' + IntToStr(Length(Args[Index])) + #13#10);
    Builder.Append(Args[Index]);
    Builder.Append(#13#10);
  end;
  Result := Builder.ToString();
end;

constructor TPspRedis.Create(Target: TPspRedisTarget; TimeoutMs: Int);
var
  Hints, Found, Entry, Address, Next, TimeValue: Pointer;
  Service, Text: string;
  Family, Kind, Protocol, Size, Wanted, Enabled: Int32;
  Seconds, Micros, Number: Int64;
  Args: TList<String>;
begin
  inherited Create();
  FSocket := -1;
  FPending := '';
  FBuffer := nil;
  FFailed := False;
  { struct addrinfo: flags, family, socktype, protocol (4 byte l'uno), addrlen a 16, addr a 24,
    next a 40 }
  Hints := c_malloc(48);
  c_memset(Hints, 0, 48);
  Wanted := SocketStream;
  c_memcpy(Pointer(UInt64(Hints) + 8), @Wanted, 4);
  Service := IntToStr(Target.Port);
  Found := nil;
  if c_getaddrinfo(Pointer(Target.Host), Pointer(Service), Hints, @Found) <> 0 then
  begin
    c_free(Hints);
    FFailed := True;
    raise EPspRedis.Create('Redis: nome dell''host non trovato: ' + Target.Host);
  end;
  c_free(Hints);
  { struct timeval: secondi e microsecondi, 8 byte l'uno }
  TimeValue := c_malloc(16);
  Seconds := TimeoutMs div 1000;
  Micros := (TimeoutMs mod 1000) * 1000;
  c_memcpy(TimeValue, @Seconds, 8);
  c_memcpy(Pointer(UInt64(TimeValue) + 8), @Micros, 8);
  Enabled := 1;
  Entry := Found;
  while (Entry <> nil) and (FSocket < 0) do
  begin
    c_memcpy(@Family, Pointer(UInt64(Entry) + 4), 4);
    c_memcpy(@Kind, Pointer(UInt64(Entry) + 8), 4);
    c_memcpy(@Protocol, Pointer(UInt64(Entry) + 12), 4);
    c_memcpy(@Size, Pointer(UInt64(Entry) + 16), 4);
    c_memcpy(@Address, Pointer(UInt64(Entry) + 24), 8);
    c_memcpy(@Next, Pointer(UInt64(Entry) + 40), 8);
    FSocket := c_socket(Family, Kind or SocketCloseOnExec, Protocol);
    if FSocket >= 0 then
    begin
      { su Linux il tempo massimo di invio vale anche per la connessione }
      c_setsockopt(FSocket, LevelSocket, OptionReceiveTimeout, TimeValue, 16);
      c_setsockopt(FSocket, LevelSocket, OptionSendTimeout, TimeValue, 16);
      { comandi piccoli, una risposta per ciascuno: niente attesa per raggrupparli }
      c_setsockopt(FSocket, LevelTcp, OptionNoDelay, @Enabled, 4);
      if c_connect(FSocket, Address, Size) <> 0 then
      begin
        c_close(FSocket);
        FSocket := -1;
      end;
    end;
    Entry := Next;
  end;
  c_free(TimeValue);
  c_freeaddrinfo(Found);
  if FSocket < 0 then
  begin
    FFailed := True;
    raise EPspRedis.Create('Redis: connessione non riuscita a ' + Target.Host + ':' + Service);
  end;
  FBuffer := c_malloc(ReadBufferSize);
  try
    if Target.Password <> '' then
    begin
      Args := TList<String>.Create();
      Args.Add('AUTH');
      if Target.User <> '' then
        Args.Add(Target.User);
      Args.Add(Target.Password);
      Command(Args, Text, Number);
    end;
    if Target.Database > 0 then
    begin
      Args := TList<String>.Create();
      Args.Add('SELECT');
      Args.Add(IntToStr(Target.Database));
      Command(Args, Text, Number);
    end;
  except
    on E: Exception do
    begin
      Close();
      FFailed := True;
      raise;
    end;
  end;
end;

procedure TPspRedis.Close;
begin
  if FSocket >= 0 then
    c_close(FSocket);
  FSocket := -1;
  if FBuffer <> nil then
    c_free(FBuffer);
  FBuffer := nil;
  FPending := '';
end;

procedure TPspRedis.Fail(const Problem: string);
begin
  FFailed := True;
  raise EPspRedis.Create('Redis: ' + Problem);
end;

procedure TPspRedis.Fill;
var
  Received: Int64;
  Before: Int;
begin
  if FSocket < 0 then
    Fail('connessione chiusa');
  Received := c_recv(FSocket, FBuffer, ReadBufferSize, 0);
  if Received <= 0 then
    Fail('il server ha chiuso o non risponde');
  Before := Length(FPending);
  if Before + Int(Received) > PspRedisMaxReply then
    Fail('risposta troppo lunga');
  SetLength(FPending, Before + Int(Received));
  c_memcpy(Pointer(UInt64(Pointer(FPending)) + UInt64(Before)), FBuffer, UInt64(Received));
end;

function TPspRedis.ReadLine: string;
var
  Position, Stop: Int;
begin
  Position := Pos(#10, FPending);
  while Position < 0 do
  begin
    Fill();
    Position := Pos(#10, FPending);
  end;
  Stop := Position;
  if (Stop > 0) and (FPending[Stop - 1] = 13) then
    Stop := Stop - 1;
  Result := Copy(FPending, 0, Stop);
  FPending := Copy(FPending, Position + 1, Length(FPending) - Position - 1);
end;

{ Count byte e il CR LF che li chiude. }
function TPspRedis.ReadBytes(Count: Int): string;
begin
  while Length(FPending) < Count + 2 do
    Fill();
  Result := Copy(FPending, 0, Count);
  FPending := Copy(FPending, Count + 2, Length(FPending) - Count - 2);
end;

procedure TPspRedis.Put(const Data: string);
var
  Sent, Written: Int64;
begin
  if FSocket < 0 then
    Fail('connessione chiusa');
  Sent := 0;
  while Sent < Length(Data) do
  begin
    Written := c_send(FSocket, Pointer(UInt64(Pointer(Data)) + UInt64(Sent)), UInt64(Length(Data) - Sent), SendNoSignal);
    if Written <= 0 then
      Fail('invio interrotto');
    Sent := Sent + Written;
  end;
end;

function TPspRedis.ReadReply(Items: TList<String>; Nested: Boolean; out Text: string; out Number: Int64): TPspRedisReplyKind;
var
  Line, Rest, ItemText: string;
  Mark, Index: Int;
  Count, ItemNumber: Int64;
  ItemKind: TPspRedisReplyKind;
begin
  Text := '';
  Number := 0;
  Result := rrkNil;
  Line := ReadLine();
  if Line = '' then
    Fail('risposta vuota');
  Mark := Line[0];
  Rest := Copy(Line, 1, Length(Line) - 1);
  if Mark = 43 then
  begin
    Result := rrkStatus;
    Text := Rest;
  end
  else if Mark = 45 then
  begin
    { dentro un elenco restano risposte da leggere: la connessione non si riusa }
    if Nested then
      FFailed := True;
    raise EPspRedis.Create('Redis: ' + Rest);
  end
  else if Mark = 58 then
  begin
    Result := rrkInteger;
    if not ParseNumber(Rest, Number) then
      Fail('numero non valido nella risposta');
  end
  else if Mark = 36 then
  begin
    if not ParseNumber(Rest, Count) or (Count < -1) or (Count > PspRedisMaxReply) then
      Fail('lunghezza non valida nella risposta');
    if Count >= 0 then
    begin
      Result := rrkText;
      Text := ReadBytes(Int(Count));
    end;
  end
  else if Mark = 42 then
  begin
    if (Items = nil) or not ParseNumber(Rest, Count) or (Count < -1) or (Count > 1000000) then
      Fail('elenco non atteso nella risposta');
    Result := rrkList;
    for Index := 1 to Int(Count) do
    begin
      ItemKind := ReadReply(Items, True, ItemText, ItemNumber);
      if ItemKind = rrkInteger then
        Items.Add(IntToStr(ItemNumber))
      else if ItemKind <> rrkList then
        Items.Add(ItemText);
    end;
  end
  else
    Fail('risposta di un tipo non previsto');
end;

function TPspRedis.Command(Args: TList<String>; out Text: string; out Number: Int64): TPspRedisReplyKind;
begin
  if FFailed then
    raise EPspRedis.Create('Redis: connessione non più valida');
  Put(PspRedisEncode(Args));
  Result := ReadReply(nil, False, Text, Number);
end;

function TPspRedis.Query(Args: TList<String>; Items: TList<String>): TPspRedisReplyKind;
var
  Text: string;
  Number: Int64;
begin
  if FFailed then
    raise EPspRedis.Create('Redis: connessione non più valida');
  Put(PspRedisEncode(Args));
  Result := ReadReply(Items, False, Text, Number);
end;

function TPspRedis.HashAll(const Key: string; Fields, Values: TList<String>): Boolean;
var
  Args, Items: TList<String>;
  Index: Int;
begin
  Args := TList<String>.Create();
  Args.Add('HGETALL');
  Args.Add(Key);
  Items := TList<String>.Create();
  if (Query(Args, Items) <> rrkList) or (Items.Count mod 2 <> 0) then
    Fail('HGETALL: risposta non prevista');
  Index := 0;
  while Index + 1 < Items.Count do
  begin
    Fields.Add(Items[Index]);
    Values.Add(Items[Index + 1]);
    Index := Index + 2;
  end;
  Result := Fields.Count > 0;
end;

procedure TPspRedis.HashStore(const Key: string; Fields, Values, Removed: TList<String>; Seconds: Int64);
var
  Args, Items: TList<String>;
  Builder: TStringBuilder;
  Index, Sent: Int;
  Text: string;
  Number: Int64;
begin
  if FFailed then
    raise EPspRedis.Create('Redis: connessione non più valida');
  if Fields.Count = 0 then
    Fail('HashStore: nessun campo da scrivere');
  { i comandi partono insieme, le risposte si leggono in fila }
  Builder := TStringBuilder.Create();
  Args := TList<String>.Create();
  Args.Add('MULTI');
  Builder.Append(PspRedisEncode(Args));
  Args := TList<String>.Create();
  Args.Add('HSET');
  Args.Add(Key);
  for Index := 0 to Fields.Count - 1 do
  begin
    Args.Add(Fields[Index]);
    Args.Add(Values[Index]);
  end;
  Builder.Append(PspRedisEncode(Args));
  Sent := 2;
  if Removed.Count > 0 then
  begin
    Args := TList<String>.Create();
    Args.Add('HDEL');
    Args.Add(Key);
    for Index := 0 to Removed.Count - 1 do
      Args.Add(Removed[Index]);
    Builder.Append(PspRedisEncode(Args));
    Sent := Sent + 1;
  end;
  Args := TList<String>.Create();
  Args.Add('EXPIRE');
  Args.Add(Key);
  Args.Add(IntToStr(Seconds));
  Builder.Append(PspRedisEncode(Args));
  Args := TList<String>.Create();
  Args.Add('EXEC');
  Builder.Append(PspRedisEncode(Args));
  Sent := Sent + 2;
  try
    Put(Builder.ToString());
    Items := TList<String>.Create();
    for Index := 1 to Sent - 1 do
      ReadReply(nil, False, Text, Number);
    if ReadReply(Items, False, Text, Number) <> rrkList then
      Fail('EXEC: transazione non eseguita');
  except
    on E: Exception do
    begin
      { a metà di una fila di risposte la connessione non si riusa }
      FFailed := True;
      raise;
    end;
  end;
end;

function TPspRedis.Get(const Key: string; out Value: string): Boolean;
var
  Args: TList<String>;
  Number: Int64;
begin
  Args := TList<String>.Create();
  Args.Add('GET');
  Args.Add(Key);
  Result := Command(Args, Value, Number) = rrkText;
  if not Result then
    Value := '';
end;

procedure TPspRedis.Store(const Key, Value: string; Seconds: Int64);
var
  Args: TList<String>;
  Text: string;
  Number: Int64;
begin
  Args := TList<String>.Create();
  Args.Add('SET');
  Args.Add(Key);
  Args.Add(Value);
  if Seconds > 0 then
  begin
    Args.Add('EX');
    Args.Add(IntToStr(Seconds));
  end;
  if (Command(Args, Text, Number) <> rrkStatus) or (Text <> 'OK') then
    Fail('SET non confermato');
end;

function TPspRedis.StoreIfAbsent(const Key, Value: string; Seconds: Int64): Boolean;
var
  Args: TList<String>;
  Text: string;
  Number: Int64;
begin
  Args := TList<String>.Create();
  Args.Add('SET');
  Args.Add(Key);
  Args.Add(Value);
  Args.Add('NX');
  if Seconds > 0 then
  begin
    Args.Add('EX');
    Args.Add(IntToStr(Seconds));
  end;
  Result := Command(Args, Text, Number) = rrkStatus;
end;

function TPspRedis.Delete(const Key: string): Boolean;
var
  Args: TList<String>;
  Text: string;
  Number: Int64;
begin
  Args := TList<String>.Create();
  Args.Add('DEL');
  Args.Add(Key);
  Command(Args, Text, Number);
  Result := Number > 0;
end;

procedure TPspRedis.Ping;
var
  Args: TList<String>;
  Text: string;
  Number: Int64;
begin
  Args := TList<String>.Create();
  Args.Add('PING');
  if (Command(Args, Text, Number) <> rrkStatus) or (Text <> 'PONG') then
    Fail('PING senza risposta');
end;

end.
