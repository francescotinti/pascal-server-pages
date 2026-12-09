{ Posta in uscita per le pagine (Server.SendMail), versione Blaise.

  Lo script non vede la rete: dà destinatario, oggetto e testo, e il server consegna alla
  destinazione scelta da chi lo avvia: una cartella (--mail=dir:/percorso: un file .eml per
  messaggio, per sviluppo e prove, oppure una coda svuotata da un altro programma) o un relay
  SMTP (--mail=smtp://host[:porta], senza autenticazione né TLS: il relay della macchina o della
  rete interna). Messaggio e dialogo sono quelli della versione per Free Pascal (src/pspmail.pas).

  Il relay si raggiunge con un socket di libc e i suoi tempi massimi (SO_RCVTIMEO, SO_SNDTIMEO):
  quelli della libreria di Blaise fanno cadere il programma (blaise/README.md). Finché il relay
  non risponde resta fermo il thread che esegue la richiesta, al più PspMailTimeoutMs per passo,
  come nella versione per Free Pascal: le altre richieste proseguono sugli altri thread.

  Contro l'iniezione di intestazioni: destinatario e mittente sono indirizzi semplici già
  controllati da chi chiama, l'oggetto non può contenere caratteri di controllo ed è codificato,
  il corpo viaggia in base64. }
unit pspmail;

interface

uses
  SysUtils, StrUtils, Streams, IO.Files, Encoding.Base64, psppaths, psppassword, pspformat;

const
  PspMailMaxBody = 262144;
  PspMailMaxSubject = 200;
  { una pagina non è un programma per spedire posta in massa }
  PspMailMaxPerPage = 5;
  { quanto si aspetta il relay: la connessione, e poi ogni sua risposta }
  PspMailTimeoutMs = 5000;

type
  TPspMailer = class
  private
    FFolder: string;
    FFrom: string;
    FHost: string;
    FPort: Int;
    FTimeoutMs: Int;
    function SendToFolder(const Message: string; out Problem: string): Boolean;
    function SendToRelay(const ToAddress, Message: string; out Problem: string): Boolean;
  public
    constructor Create;
    { 'smtp://host[:porta]' oppure 'dir:/percorso'. Solleva un'eccezione se non è valida. }
    procedure SetTarget(const Target: string);
    function Configured: Boolean;
    { Il messaggio completo (intestazioni e corpo), righe chiuse da CR LF. }
    function Compose(const ToAddress, Subject, Body: string): string;
    { Falso se la consegna non riesce: Problem dice perché (per il registro, non per il visitatore). }
    function Send(const ToAddress, Subject, Body: string; out Problem: string): Boolean;
    property From: string read FFrom write FFrom;
    property Folder: string read FFolder;
    property Host: string read FHost;
    property Port: Int read FPort;
    property TimeoutMs: Int read FTimeoutMs write FTimeoutMs;
  end;

implementation

function _FsRename(const OldPath, NewPath: string): Int32; external name '_FsRename';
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
  { Linux: SOCK_STREAM, SOCK_CLOEXEC, SOL_SOCKET, SO_RCVTIMEO, SO_SNDTIMEO, MSG_NOSIGNAL }
  SocketStream = 1;
  SocketCloseOnExec = 524288;
  LevelSocket = 1;
  OptionReceiveTimeout = 20;
  OptionSendTimeout = 21;
  SendNoSignal = 16384;
  ReplyBufferSize = 1024;
  ReplyMaxLength = 16384;

type
  { Il dialogo con il relay su un socket di libc: ogni lettura e ogni scrittura ha il suo tempo
    massimo, e una connessione che non parte non aspetta oltre. }
  TSmtpTalk = class
  private
    FSocket: Int32;
    FPending: string;
    FBuffer: Pointer;
  public
    constructor Create(const Host: string; Port, TimeoutMs: Int);
    procedure Close;
    { Una risposta del server, anche su più righe («250-…» seguita da «250 …»): il suo codice. }
    function Reply: Int;
    procedure Put(const Data: string);
    procedure Expect(const Command: string; Code: Int; const What: string);
  end;

constructor TSmtpTalk.Create(const Host: string; Port, TimeoutMs: Int);
var
  Hints, Found, Entry, Address, Next, TimeValue: Pointer;
  Service: string;
  Family, Kind, Protocol, Size, Wanted: Int32;
  Seconds, Micros: Int64;
begin
  inherited Create();
  FSocket := -1;
  FPending := '';
  FBuffer := nil;
  { struct addrinfo: flags, family, socktype, protocol (4 byte l'uno), addrlen a 16, addr a 24,
    next a 40 }
  Hints := c_malloc(48);
  c_memset(Hints, 0, 48);
  Wanted := SocketStream;
  c_memcpy(Pointer(UInt64(Hints) + 8), @Wanted, 4);
  Service := IntToStr(Port);
  Found := nil;
  if c_getaddrinfo(Pointer(Host), Pointer(Service), Hints, @Found) <> 0 then
  begin
    c_free(Hints);
    raise Exception.Create('nome dell''host non trovato');
  end;
  c_free(Hints);
  { struct timeval: secondi e microsecondi, 8 byte l'uno }
  TimeValue := c_malloc(16);
  Seconds := TimeoutMs div 1000;
  Micros := (TimeoutMs mod 1000) * 1000;
  c_memcpy(TimeValue, @Seconds, 8);
  c_memcpy(Pointer(UInt64(TimeValue) + 8), @Micros, 8);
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
    raise Exception.Create('connessione non riuscita');
  FBuffer := c_malloc(ReplyBufferSize);
end;

procedure TSmtpTalk.Close;
begin
  if FSocket >= 0 then
    c_close(FSocket);
  FSocket := -1;
  if FBuffer <> nil then
    c_free(FBuffer);
  FBuffer := nil;
end;

function TSmtpTalk.Reply: Int;
var
  Received: Int64;
  Position, Index, Before: Int;
  Line: string;
  Continues: Boolean;
begin
  Result := 0;
  repeat
    Position := Pos(#10, FPending);
    while Position < 0 do
    begin
      Received := c_recv(FSocket, FBuffer, ReplyBufferSize, 0);
      if Received <= 0 then
        raise Exception.Create('il server ha chiuso o non risponde');
      Before := Length(FPending);
      SetLength(FPending, Before + Int(Received));
      c_memcpy(Pointer(UInt64(Pointer(FPending)) + UInt64(Before)), FBuffer, UInt64(Received));
      if Length(FPending) > ReplyMaxLength then
        raise Exception.Create('risposta troppo lunga');
      Position := Pos(#10, FPending);
    end;
    Line := Copy(FPending, 0, Position);
    FPending := Copy(FPending, Position + 1, Length(FPending) - Position - 1);
    Result := 0;
    if Length(Line) >= 3 then
      for Index := 0 to 2 do
        if (Line[Index] >= 48) and (Line[Index] <= 57) then
          Result := Result * 10 + (Line[Index] - 48)
        else
        begin
          Result := 0;
          Break;
        end;
    Continues := (Length(Line) >= 4) and (Line[3] = 45);
  until not Continues;
end;

procedure TSmtpTalk.Put(const Data: string);
var
  Sent, Written: Int64;
begin
  Sent := 0;
  while Sent < Length(Data) do
  begin
    Written := c_send(FSocket, Pointer(UInt64(Pointer(Data)) + UInt64(Sent)), UInt64(Length(Data) - Sent), SendNoSignal);
    if Written <= 0 then
      raise Exception.Create('invio interrotto');
    Sent := Sent + Written;
  end;
end;

procedure TSmtpTalk.Expect(const Command: string; Code: Int; const What: string);
var
  Got: Int;
begin
  if Command <> '' then
    Put(Command + #13#10);
  Got := Reply();
  if Got <> Code then
    raise Exception.Create(What + ': risposta ' + IntToStr(Got) + ' invece di ' + IntToStr(Code));
end;

const
  LineEnd = #13#10;
  DayNames = 'SunMonTueWedThuFriSat';
  MonthNames = 'JanFebMarAprMayJunJulAugSepOctNovDec';

{ Base64 a righe di 76 caratteri. }
function WrappedBase64(const Text: string): string;
var
  Encoded: string;
  Builder: TStringBuilder;
  Position: Int;
begin
  Encoded := Base64Encode(Text);
  Builder := TStringBuilder.Create();
  Position := 0;
  while Position < Length(Encoded) do
  begin
    Builder.Append(Copy(Encoded, Position, 76));
    Builder.Append(LineEnd);
    Position := Position + 76;
  end;
  Result := Builder.ToString();
end;

function IsAscii(const Text: string): Boolean;
var
  Position: Int;
begin
  Result := True;
  for Position := 0 to Length(Text) - 1 do
    if (Text[Position] < 32) or (Text[Position] > 126) then
      Exit(False);
end;

{ Oggetto: così com'è se è ASCII, altrimenti parole codificate (RFC 2047) di al più 45 byte,
  spezzate fra un carattere UTF-8 e l'altro. }
function EncodeSubject(const Subject: string): string;
var
  Position, Start: Int;
begin
  if IsAscii(Subject) then
    Exit(Subject);
  Result := '';
  Start := 0;
  Position := 0;
  while Position < Length(Subject) do
  begin
    Inc(Position);
    while (Position < Length(Subject)) and ((Subject[Position] and 192) = 128) do
      Inc(Position);
    if (Position - Start >= 42) or (Position >= Length(Subject)) then
    begin
      if Result <> '' then
        Result := Result + LineEnd + ' ';
      Result := Result + '=?UTF-8?B?' + Base64Encode(Copy(Subject, Start, Position - Start)) + '?=';
      Start := Position;
    end;
  end;
end;

{ «Wed, 9 Dec 2026 08:30:15 +0000» }
function Rfc2822Date(Moment: Float64): string;
var
  Year, Month, Day, WeekDay: Int;
begin
  PspDecodeDay(Trunc(Moment), Year, Month, Day, WeekDay);
  Result := Copy(DayNames, (WeekDay - 1) * 3, 3) + ', ' + IntToStr(Day) + ' ' + Copy(MonthNames, (Month - 1) * 3, 3)
    + ' ' + IntToStr(Year) + ' ' + PspFormatDateTime('hh:nn:ss', Moment) + ' +0000';
end;

constructor TPspMailer.Create;
begin
  inherited Create();
  FFolder := '';
  FFrom := '';
  FHost := '';
  FPort := 25;
  FTimeoutMs := PspMailTimeoutMs;
end;

function TPspMailer.Configured: Boolean;
begin
  Result := ((FFolder <> '') or (FHost <> '')) and (FFrom <> '');
end;

procedure TPspMailer.SetTarget(const Target: string);
const
  HostCharacters = 'abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789.-';
var
  Path, Rest, PortText: string;
  Index, Colon, Number: Int;
begin
  if Copy(Target, 0, 7) = 'smtp://' then
  begin
    Rest := Copy(Target, 7, Length(Target) - 7);
    if (Rest = '') or (Pos('@', Rest) >= 0) or (Pos('/', Rest) >= 0) then
      raise Exception.Create('--mail: atteso smtp://host[:porta], senza utente né parola d''ordine (si usa il relay della macchina)');
    Number := 25;
    Colon := -1;
    for Index := 0 to Length(Rest) - 1 do
      if Rest[Index] = 58 then
        Colon := Index;
    if Colon >= 0 then
    begin
      PortText := Copy(Rest, Colon + 1, Length(Rest) - Colon - 1);
      Number := 0;
      if (PortText = '') or (Length(PortText) > 5) then
        Number := -1
      else
        for Index := 0 to Length(PortText) - 1 do
          if (Number >= 0) and (PortText[Index] >= 48) and (PortText[Index] <= 57) then
            Number := Number * 10 + (PortText[Index] - 48)
          else
            Number := -1;
      if (Number < 1) or (Number > 65535) then
        raise Exception.Create('--mail: porta non valida in ' + Target);
      Rest := Copy(Rest, 0, Colon);
    end;
    if Rest = '' then
      raise Exception.Create('--mail: nome dell''host non valido in ' + Target);
    for Index := 0 to Length(Rest) - 1 do
      if Pos(Copy(Rest, Index, 1), HostCharacters) < 0 then
        raise Exception.Create('--mail: nome dell''host non valido in ' + Target);
    FHost := Rest;
    FPort := Number;
    FFolder := '';
    Exit;
  end;
  if Copy(Target, 0, 4) <> 'dir:' then
    raise Exception.Create('--mail: atteso smtp://host[:porta] oppure dir:/percorso');
  Path := PspRealPath(Copy(Target, 4, Length(Target) - 4));
  if (Path = '') or (GetFileKind(Path, True) <> fkDirectory) then
    raise Exception.Create('--mail: la cartella non esiste: ' + Copy(Target, 4, Length(Target) - 4));
  FFolder := Path;
  FHost := '';
end;

function TPspMailer.Compose(const ToAddress, Subject, Body: string): string;
var
  Domain: string;
begin
  Domain := Copy(FFrom, Pos('@', FFrom) + 1, Length(FFrom));
  Result := 'Date: ' + Rfc2822Date(PspNowUtc()) + LineEnd
    + 'From: <' + FFrom + '>' + LineEnd
    + 'To: <' + ToAddress + '>' + LineEnd
    + 'Subject: ' + EncodeSubject(Subject) + LineEnd
    + 'Message-ID: <' + Copy(PspRandomToken(), 0, 32) + '@' + Domain + '>' + LineEnd
    + 'MIME-Version: 1.0' + LineEnd
    + 'Content-Type: text/plain; charset=utf-8' + LineEnd
    + 'Content-Transfer-Encoding: base64' + LineEnd
    + LineEnd
    + WrappedBase64(Body);
end;

function TPspMailer.Send(const ToAddress, Subject, Body: string; out Problem: string): Boolean;
var
  Message: string;
begin
  Result := False;
  Problem := '';
  if not Configured() then
  begin
    Problem := 'posta non configurata';
    Exit;
  end;
  Message := Compose(ToAddress, Subject, Body);
  if FHost <> '' then
    Result := SendToRelay(ToAddress, Message, Problem)
  else
    Result := SendToFolder(Message, Problem);
end;

function TPspMailer.SendToRelay(const ToAddress, Message: string; out Problem: string): Boolean;
var
  Talk: TSmtpTalk;
begin
  Result := False;
  Problem := '';
  Talk := nil;
  try
    try
      Talk := TSmtpTalk.Create(FHost, FPort, FTimeoutMs);
      Talk.Expect('', 220, 'saluto');
      Talk.Expect('EHLO localhost', 250, 'EHLO');
      Talk.Expect('MAIL FROM:<' + FFrom + '>', 250, 'MAIL FROM');
      Talk.Expect('RCPT TO:<' + ToAddress + '>', 250, 'RCPT TO');
      Talk.Expect('DATA', 354, 'DATA');
      { nessuna riga del messaggio comincia con un punto: intestazioni fisse e corpo in base64 }
      Talk.Put(Message);
      Talk.Expect('.', 250, 'fine del messaggio');
      Result := True;
      try
        Talk.Put('QUIT'#13#10);
      except
        { il messaggio è già stato accettato }
      end;
    finally
      if Talk <> nil then
        Talk.Close();
    end;
  except
    on E: Exception do
      if not Result then
        Problem := 'posta, ' + FHost + ':' + IntToStr(FPort) + ': ' + E.Message;
  end;
end;

function TPspMailer.SendToFolder(const Message: string; out Problem: string): Boolean;
var
  Name: string;
  Output: TFileOutputStream;
begin
  Result := False;
  Problem := '';
  Name := PspFormatDateTime('yyyymmdd-hhnnss', PspNow()) + '-' + Copy(PspRandomToken(), 0, 16);
  try
    { prima con un nome provvisorio: chi svuota la cartella non vede file a metà }
    Output := TFileOutputStream.Create(FFolder + '/.' + Name + '.tmp');
    try
      Output.Write(Pointer(Message), Length(Message));
    finally
      Output.Close();
    end;
    if _FsRename(FFolder + '/.' + Name + '.tmp', FFolder + '/' + Name + '.eml') <> 0 then
      raise Exception.Create('impossibile rinominare il file');
    Result := True;
  except
    on E: Exception do
      Problem := 'posta, cartella ' + FFolder + ': ' + E.Message;
  end;
end;

end.
