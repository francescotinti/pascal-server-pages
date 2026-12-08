unit pspmail;

{ Posta in uscita per le pagine (Server.SendMail).

  Lo script non vede la rete: dà destinatario, oggetto e testo, e il server consegna a UNA
  destinazione scelta da chi lo avvia:
    smtp://host[:porta]   un relay SMTP senza autenticazione né TLS: quello della macchina
                          (Postfix, msmtpd…), che pensa lui a code, ritentativi e credenziali;
    dir:/percorso         un file .eml per messaggio in quella cartella (sviluppo, prove, oppure
                          una coda svuotata da un altro programma).
  Niente parola d'ordine qui dentro, quindi niente da proteggere nella configurazione.

  Contro l'iniezione di intestazioni: destinatario e mittente sono indirizzi semplici già
  controllati da chi chiama, l'oggetto non può contenere caratteri di controllo ed è codificato,
  il corpo viaggia in base64. }

{$mode objfpc}{$H+}

interface

uses
  SysUtils, Classes;

const
  PspMailMaxBody = 256 * 1024;
  PspMailMaxSubject = 200;

type
  TPspMailKind = (mkNone, mkSmtp, mkDir);

  TPspMailer = class
  private
    FKind: TPspMailKind;
    FHost: string;
    FPort: Word;
    FDir: string;
    FFrom: string;
    FTimeoutMs: Integer;
    function SendSmtp(const ToAddr, Msg: string; out Err: string): Boolean;
    function SendDir(const Msg: string; out Err: string): Boolean;
  public
    constructor Create;
    { 'smtp://host[:porta]' oppure 'dir:/percorso'. Solleva un'eccezione se non è valida. }
    procedure SetTarget(const Target: string);
    function Configured: Boolean;
    { Il messaggio completo (intestazioni e corpo), righe chiuse da CR LF. }
    function Compose(const ToAddr, Subject, Body: string): string;
    { Falso se la consegna non riesce: Err dice perché (per il registro, non per il visitatore). }
    function Send(const ToAddr, Subject, Body: string; out Err: string): Boolean;
    property Kind: TPspMailKind read FKind;
    property From: string read FFrom write FFrom;
    property TimeoutMs: Integer read FTimeoutMs write FTimeoutMs;
  end;

{ Forma di un indirizzo: una chiocciola, caratteri ammessi, dominio con un punto. }
function PspIsEmail(const S: string): Boolean;

implementation

uses
  base64, ssockets, DateUtils;

function OnlyChars(const S, Allowed: string): Boolean;
var
  I: Integer;
begin
  Result := S <> '';
  for I := 1 to Length(S) do
    if Pos(S[I], Allowed) = 0 then
      Exit(False);
end;

function PspIsEmail(const S: string): Boolean;
const
  Letters = 'abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ';
  Digits = '0123456789';
var
  A, I, Start: Integer;
  Local, Domain, Lab: string;
begin
  Result := False;
  A := Pos('@', S);
  if (A < 2) or (Length(S) > 254) then
    Exit;
  Local := Copy(S, 1, A - 1);
  Domain := Copy(S, A + 1, Length(S));
  if (Length(Local) > 64) or not OnlyChars(Local, Letters + Digits + '._%+-') then
    Exit;
  if (Local[1] = '.') or (Local[Length(Local)] = '.') or (Pos('..', Local) > 0) then
    Exit;
  if (Domain = '') or (Pos('.', Domain) = 0) then
    Exit;
  Domain := Domain + '.';
  Start := 1;
  Lab := '';
  for I := 1 to Length(Domain) do
    if Domain[I] = '.' then
    begin
      Lab := Copy(Domain, Start, I - Start);
      if (Lab = '') or (Length(Lab) > 63) or not OnlyChars(Lab, Letters + Digits + '-') or
        (Lab[1] = '-') or (Lab[Length(Lab)] = '-') then
        Exit;
      Start := I + 1;
    end;
  { l'ultima etichetta: almeno due lettere }
  Result := (Length(Lab) >= 2) and OnlyChars(Lab, Letters);
end;

function RandomHex(Bytes: Integer): string;
var
  F: TFileStream;
  B: array[0..31] of Byte;
  I: Integer;
begin
  Result := '';
  F := TFileStream.Create('/dev/urandom', fmOpenRead or fmShareDenyNone);
  try
    F.ReadBuffer(B, Bytes);
  finally
    F.Free;
  end;
  for I := 0 to Bytes - 1 do
    Result := Result + LowerCase(IntToHex(B[I], 2));
end;

{ Base64 a righe di 76 caratteri. }
function WrappedBase64(const S: string): string;
var
  E: string;
  I: Integer;
begin
  E := EncodeStringBase64(S);
  Result := '';
  I := 1;
  while I <= Length(E) do
  begin
    Result := Result + Copy(E, I, 76) + #13#10;
    Inc(I, 76);
  end;
end;

function IsAscii(const S: string): Boolean;
var
  I: Integer;
begin
  Result := True;
  for I := 1 to Length(S) do
    if (S[I] < ' ') or (S[I] > '~') then
      Exit(False);
end;

{ Oggetto: così com'è se è ASCII, altrimenti parole codificate (RFC 2047) di al più 45 byte,
  spezzate fra un carattere UTF-8 e l'altro. }
function EncodeSubject(const S: string): string;
var
  I, Start: Integer;
begin
  if IsAscii(S) then
    Exit(S);
  Result := '';
  Start := 1;
  I := 1;
  while I <= Length(S) do
  begin
    Inc(I);
    while (I <= Length(S)) and ((Ord(S[I]) and $C0) = $80) do
      Inc(I);
    if (I - Start >= 42) or (I > Length(S)) then
    begin
      if Result <> '' then
        Result := Result + #13#10' ';
      Result := Result + '=?UTF-8?B?' + EncodeStringBase64(Copy(S, Start, I - Start)) + '?=';
      Start := I;
    end;
  end;
end;

function Rfc2822Date(const T: TDateTime): string;
const
  Days: array[1..7] of string = ('Sun', 'Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat');
  Months: array[1..12] of string = ('Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec');
var
  Y, M, D, H, N, S, Ms: Word;
begin
  DecodeDateTime(T, Y, M, D, H, N, S, Ms);
  Result := Format('%s, %d %s %d %.2d:%.2d:%.2d +0000', [Days[DayOfWeek(T)], D, Months[M], Y, H, N, S]);
end;

constructor TPspMailer.Create;
begin
  FTimeoutMs := 5000;
end;

function TPspMailer.Configured: Boolean;
begin
  Result := (FKind <> mkNone) and (FFrom <> '');
end;

procedure TPspMailer.SetTarget(const Target: string);
var
  Rest: string;
  P, N: Integer;
begin
  if Copy(Target, 1, 7) = 'smtp://' then
  begin
    Rest := Copy(Target, 8, MaxInt);
    if (Rest = '') or (Pos('@', Rest) > 0) or (Pos('/', Rest) > 0) then
      raise Exception.Create('--mail: atteso smtp://host[:porta], senza utente né parola d''ordine (si usa il relay della macchina)');
    FPort := 25;
    P := LastDelimiter(':', Rest);
    if P > 0 then
    begin
      if not TryStrToInt(Copy(Rest, P + 1, MaxInt), N) or (N < 1) or (N > 65535) then
        raise Exception.Create('--mail: porta non valida in ' + Target);
      FPort := N;
      Rest := Copy(Rest, 1, P - 1);
    end;
    if not OnlyChars(Rest, 'abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789.-') then
      raise Exception.Create('--mail: nome dell''host non valido in ' + Target);
    FHost := Rest;
    FKind := mkSmtp;
  end
  else if Copy(Target, 1, 4) = 'dir:' then
  begin
    Rest := ExcludeTrailingPathDelimiter(ExpandFileName(Copy(Target, 5, MaxInt)));
    if not DirectoryExists(Rest) then
      raise Exception.Create('--mail: la cartella non esiste: ' + Rest);
    FDir := Rest;
    FKind := mkDir;
  end
  else
    raise Exception.Create('--mail: atteso smtp://host[:porta] oppure dir:/percorso');
end;

function TPspMailer.Compose(const ToAddr, Subject, Body: string): string;
var
  Domain: string;
begin
  Domain := Copy(FFrom, Pos('@', FFrom) + 1, MaxInt);
  Result :=
    'Date: ' + Rfc2822Date(LocalTimeToUniversal(Now)) + #13#10 +
    'From: <' + FFrom + '>'#13#10 +
    'To: <' + ToAddr + '>'#13#10 +
    'Subject: ' + EncodeSubject(Subject) + #13#10 +
    'Message-ID: <' + RandomHex(16) + '@' + Domain + '>'#13#10 +
    'MIME-Version: 1.0'#13#10 +
    'Content-Type: text/plain; charset=utf-8'#13#10 +
    'Content-Transfer-Encoding: base64'#13#10 +
    #13#10 +
    WrappedBase64(Body);
end;

function TPspMailer.SendDir(const Msg: string; out Err: string): Boolean;
var
  Name: string;
  F: TFileStream;
begin
  Result := False;
  Err := '';
  Name := FormatDateTime('yyyymmdd-hhnnss', Now) + '-' + RandomHex(8);
  try
    { prima con un nome provvisorio: chi svuota la cartella non vede file a metà }
    F := TFileStream.Create(FDir + '/.' + Name + '.tmp', fmCreate);
    try
      F.WriteBuffer(Msg[1], Length(Msg));
    finally
      F.Free;
    end;
    if not RenameFile(FDir + '/.' + Name + '.tmp', FDir + '/' + Name + '.eml') then
      raise Exception.Create('impossibile rinominare il file');
    Result := True;
  except
    on E: Exception do
      Err := 'posta, cartella ' + FDir + ': ' + E.Message;
  end;
end;

function TPspMailer.SendSmtp(const ToAddr, Msg: string; out Err: string): Boolean;
var
  S: TInetSocket;
  Pending: string;

  { Una risposta del server, anche su più righe ("250-…" seguita da "250 …"): il suo codice. }
  function Reply: Integer;
  var
    Buf: array[0..1023] of Char;
    N, P: Integer;
    Line: string;
  begin
    Result := 0;
    repeat
      P := Pos(#10, Pending);
      while P = 0 do
      begin
        N := S.Read(Buf, SizeOf(Buf));
        if N <= 0 then
          raise Exception.Create('il server ha chiuso o non risponde');
        Pending := Pending + Copy(Buf, 1, N);
        if Length(Pending) > 16384 then
          raise Exception.Create('risposta troppo lunga');
        P := Pos(#10, Pending);
      end;
      Line := Copy(Pending, 1, P - 1);
      Delete(Pending, 1, P);
      Result := StrToIntDef(Copy(Line, 1, 3), 0);
    until (Length(Line) < 4) or (Line[4] <> '-');
  end;

  procedure Put(const Data: string);
  begin
    if S.Write(Data[1], Length(Data)) <> Length(Data) then
      raise Exception.Create('invio interrotto');
  end;

  procedure Expect(const Command: string; Code: Integer; const What: string);
  var
    Got: Integer;
  begin
    if Command <> '' then
      Put(Command + #13#10);
    Got := Reply;
    if Got <> Code then
      raise Exception.CreateFmt('%s: risposta %d invece di %d', [What, Got, Code]);
  end;

begin
  Result := False;
  Err := '';
  Pending := '';
  try
    S := TInetSocket.Create(FHost, FPort, FTimeoutMs);
    try
      S.IOTimeout := FTimeoutMs;
      Expect('', 220, 'saluto');
      Expect('EHLO localhost', 250, 'EHLO');
      Expect('MAIL FROM:<' + FFrom + '>', 250, 'MAIL FROM');
      Expect('RCPT TO:<' + ToAddr + '>', 250, 'RCPT TO');
      Expect('DATA', 354, 'DATA');
      { nessuna riga del messaggio comincia con un punto: intestazioni fisse e corpo in base64 }
      Put(Msg);
      Expect('.', 250, 'fine del messaggio');
      try
        Put('QUIT'#13#10);
      except
        { il messaggio è già stato accettato }
      end;
      Result := True;
    finally
      S.Free;
    end;
  except
    on E: Exception do
      Err := Format('posta, %s:%d: %s', [FHost, FPort, E.Message]);
  end;
end;

function TPspMailer.Send(const ToAddr, Subject, Body: string; out Err: string): Boolean;
var
  Msg: string;
begin
  Msg := Compose(ToAddr, Subject, Body);
  case FKind of
    mkSmtp: Result := SendSmtp(ToAddr, Msg, Err);
    mkDir: Result := SendDir(Msg, Err);
  else
    begin
      Result := False;
      Err := 'posta non configurata';
    end;
  end;
end;

end.
