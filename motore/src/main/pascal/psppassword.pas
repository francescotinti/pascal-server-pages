{ Impronte delle parole d'ordine e token monouso: lo stesso formato della versione per Free
  Pascal (src/psppassword.pas), così un'impronta scritta da una si controlla con l'altra.

  PBKDF2-HMAC-SHA1, 600000 giri, sale di 16 byte: pbkdf2-sha1$giri$sale$impronta.
  In Blaise una stringa è una sequenza di byte contata da 0. }
unit psppassword;

interface

uses
  SysUtils, StrUtils, Security.Crypto;

const
  { Circa due decimi di secondo su un processore del 2020: è il prezzo di ogni tentativo. }
  PspPasswordRounds = 600000;
  { Oltre non si calcola nulla: una «parola» di un megabyte sarebbe solo lavoro regalato. }
  PspPasswordMaxLength = 1024;

function PspPasswordHash(const Password: string): string;
{ Falso anche se l'impronta è scritta male o chiede un numero di giri fuori misura. }
function PspPasswordCheck(const Password, Stored: string): Boolean;
{ PBKDF2-HMAC-SHA1: i primi 20 byte, come stringa di byte. Pubblica per i test (RFC 6070). }
function PspPbkdf2Sha1(const Password, Salt: string; Rounds: Int): string;
{ HMAC-SHA1 (RFC 2104): 20 byte, come stringa di byte. Serve ai codici a tempo (psptotp). }
function PspHmacSha1(const Key, Data: string): string;
{ Un segreto casuale per un collegamento che vale una volta: 32 byte dal sistema, 64 cifre
  esadecimali. }
function PspRandomToken: string;
{ L'impronta con cui conservare un token: SHA-256 in esadecimale. Non per le parole d'ordine. }
function PspTokenHash(const Token: string): string;
{ Byte in cifre esadecimali minuscole, e ritorno. }
function PspToHex(const Bytes: string): string;
function PspFromHex(const Text: string; out Bytes: string): Boolean;

implementation

const
  BlockSize = 64;
  DigestSize = 20;
  MaxRounds = 5000000;
  HexDigits = '0123456789abcdef';

type
  { Lo stato di SHA-1 dopo un numero intero di blocchi: copiarlo costa cinque parole, e ogni
    giro di PBKDF2 riparte da due stati già calcolati invece di rifare quattro blocchi. }
  TSha1State = record
    Words: array[0..4] of UInt32;
  end;
  TSha1Block = array[0..63] of UInt8;

function RotateLeft(Value: UInt32; Bits: Int): UInt32;
begin
  Result := (Value shl Bits) or (Value shr (32 - Bits));
end;

procedure Sha1Start(var State: TSha1State);
begin
  State.Words[0] := $67452301;
  State.Words[1] := $EFCDAB89;
  State.Words[2] := $98BADCFE;
  State.Words[3] := $10325476;
  State.Words[4] := $C3D2E1F0;
end;

procedure Sha1Compress(var State: TSha1State; const Block: TSha1Block);
var
  Schedule: array[0..79] of UInt32;
  WordA, WordB, WordC, WordD, WordE, Mixed, Step: UInt32;
  Position: Int;
begin
  for Position := 0 to 15 do
    Schedule[Position] := (UInt32(Block[4 * Position]) shl 24) or (UInt32(Block[4 * Position + 1]) shl 16) or
      (UInt32(Block[4 * Position + 2]) shl 8) or UInt32(Block[4 * Position + 3]);
  for Position := 16 to 79 do
    Schedule[Position] := RotateLeft(Schedule[Position - 3] xor Schedule[Position - 8] xor
      Schedule[Position - 14] xor Schedule[Position - 16], 1);
  WordA := State.Words[0];
  WordB := State.Words[1];
  WordC := State.Words[2];
  WordD := State.Words[3];
  WordE := State.Words[4];
  for Position := 0 to 79 do
  begin
    if Position < 20 then
      Mixed := ((WordB and WordC) or ((not WordB) and WordD)) + $5A827999
    else if Position < 40 then
      Mixed := (WordB xor WordC xor WordD) + $6ED9EBA1
    else if Position < 60 then
      Mixed := ((WordB and WordC) or (WordB and WordD) or (WordC and WordD)) + $8F1BBCDC
    else
      Mixed := (WordB xor WordC xor WordD) + $CA62C1D6;
    Step := RotateLeft(WordA, 5) + Mixed + WordE + Schedule[Position];
    WordE := WordD;
    WordD := WordC;
    WordC := RotateLeft(WordB, 30);
    WordB := WordA;
    WordA := Step;
  end;
  State.Words[0] := State.Words[0] + WordA;
  State.Words[1] := State.Words[1] + WordB;
  State.Words[2] := State.Words[2] + WordC;
  State.Words[3] := State.Words[3] + WordD;
  State.Words[4] := State.Words[4] + WordE;
end;

{ Il blocco finale di un messaggio fatto di un blocco già assorbito più i 20 byte di State:
  quei 20 byte, il bit a uno, zeri, e la lunghezza (64 + 20 byte = 672 bit). }
procedure DigestBlock(const Digest: TSha1State; var Block: TSha1Block);
var
  Position: Int;
begin
  for Position := 0 to 4 do
  begin
    Block[4 * Position] := UInt8(Digest.Words[Position] shr 24);
    Block[4 * Position + 1] := UInt8((Digest.Words[Position] shr 16) and $FF);
    Block[4 * Position + 2] := UInt8((Digest.Words[Position] shr 8) and $FF);
    Block[4 * Position + 3] := UInt8(Digest.Words[Position] and $FF);
  end;
  Block[20] := $80;
  for Position := 21 to 61 do
    Block[Position] := 0;
  Block[62] := $02;
  Block[63] := $A0;
end;

function PspPbkdf2Sha1(const Password, Salt: string; Rounds: Int): string;
var
  Key: string;
  Pad, Block: TSha1Block;
  Inner, Outer, Work, Total: TSha1State;
  First: string;
  Round, Position: Int;
begin
  if Rounds < 1 then
    raise Exception.Create('PBKDF2: almeno un giro');
  { la chiave di HMAC: la parola, o la sua impronta se è più lunga di un blocco }
  if Length(Password) > BlockSize then
    Key := Sha1(Password)
  else
    Key := Password;
  for Position := 0 to BlockSize - 1 do
    if Position < Length(Key) then
      Pad[Position] := Key[Position] xor $36
    else
      Pad[Position] := $36;
  Sha1Start(Inner);
  Sha1Compress(Inner, Pad);
  for Position := 0 to BlockSize - 1 do
    if Position < Length(Key) then
      Pad[Position] := Key[Position] xor $5C
    else
      Pad[Position] := $5C;
  Sha1Start(Outer);
  Sha1Compress(Outer, Pad);
  { primo giro: HMAC(sale + numero del blocco, qui sempre 1); il sale ha lunghezza libera,
    perciò questo solo passa dalla libreria }
  Key := '';
  for Position := 0 to BlockSize - 1 do
    if Position < Length(Password) then
      Key := Key + Chr(Password[Position])
    else
      Key := Key + Chr(0);
  if Length(Password) > BlockSize then
    Key := Sha1(Password) + DupeString(Chr(0), BlockSize - DigestSize);
  First := '';
  for Position := 0 to BlockSize - 1 do
    First := First + Chr(Key[Position] xor $36);
  First := Sha1(First + Salt + Chr(0) + Chr(0) + Chr(0) + Chr(1));
  for Position := 0 to 4 do
    Work.Words[Position] := (UInt32(First[4 * Position]) shl 24) or (UInt32(First[4 * Position + 1]) shl 16) or
      (UInt32(First[4 * Position + 2]) shl 8) or UInt32(First[4 * Position + 3]);
  DigestBlock(Work, Block);
  Work := Outer;
  Sha1Compress(Work, Block);
  Total := Work;
  for Round := 2 to Rounds do
  begin
    DigestBlock(Work, Block);
    Work := Inner;
    Sha1Compress(Work, Block);
    DigestBlock(Work, Block);
    Work := Outer;
    Sha1Compress(Work, Block);
    for Position := 0 to 4 do
      Total.Words[Position] := Total.Words[Position] xor Work.Words[Position];
  end;
  Result := '';
  for Position := 0 to 4 do
    Result := Result + Chr(Total.Words[Position] shr 24) + Chr((Total.Words[Position] shr 16) and $FF) +
      Chr((Total.Words[Position] shr 8) and $FF) + Chr(Total.Words[Position] and $FF);
end;

function PspHmacSha1(const Key, Data: string): string;
var
  Short: string;
  Inner, Outer: TStringBuilder;
  Position, Code: Int;
begin
  if Length(Key) > BlockSize then
    Short := Sha1(Key)
  else
    Short := Key;
  Inner := TStringBuilder.Create();
  Outer := TStringBuilder.Create();
  for Position := 0 to BlockSize - 1 do
  begin
    Code := 0;
    if Position < Length(Short) then
      Code := Short[Position];
    Inner.Append(Chr(Code xor $36));
    Outer.Append(Chr(Code xor $5C));
  end;
  Result := Sha1(Outer.ToString() + Sha1(Inner.ToString() + Data));
end;

function PspToHex(const Bytes: string): string;
var
  Position: Int;
begin
  Result := '';
  for Position := 0 to Length(Bytes) - 1 do
    Result := Result + Chr(HexDigits[Bytes[Position] shr 4]) + Chr(HexDigits[Bytes[Position] and 15]);
end;

function HexValue(Digit: UInt8): Int;
begin
  if (Digit >= 48) and (Digit <= 57) then
    Result := Digit - 48
  else if (Digit >= 97) and (Digit <= 102) then
    Result := Digit - 87
  else if (Digit >= 65) and (Digit <= 70) then
    Result := Digit - 55
  else
    Result := -1;
end;

function PspFromHex(const Text: string; out Bytes: string): Boolean;
var
  Position, High4, Low4: Int;
begin
  Bytes := '';
  Result := (Length(Text) mod 2 = 0) and (Text <> '');
  if not Result then
    Exit;
  for Position := 0 to Length(Text) div 2 - 1 do
  begin
    High4 := HexValue(Text[2 * Position]);
    Low4 := HexValue(Text[2 * Position + 1]);
    if (High4 < 0) or (Low4 < 0) then
      Exit(False);
    Bytes := Bytes + Chr(High4 * 16 + Low4);
  end;
end;

function RandomBytes(Count: Int): string;
var
  Buffer: array[0..63] of UInt8;
  Position: Int;
begin
  if (Count > 64) or not SecureRandomBytes(@Buffer[0], Count) then
    raise Exception.Create('nessuna sorgente di numeri casuali');
  Result := '';
  for Position := 0 to Count - 1 do
    Result := Result + Chr(Buffer[Position]);
end;

function PspRandomToken: string;
begin
  Result := PspToHex(RandomBytes(32));
end;

function PspTokenHash(const Token: string): string;
begin
  Result := Sha256Hex(Token);
end;

function PspPasswordHash(const Password: string): string;
var
  Salt: string;
begin
  if Password = '' then
    raise Exception.Create('PasswordHash: parola d''ordine vuota');
  if Length(Password) > PspPasswordMaxLength then
    raise Exception.Create('PasswordHash: parola d''ordine oltre ' + IntToStr(PspPasswordMaxLength) + ' byte');
  Salt := RandomBytes(16);
  Result := 'pbkdf2-sha1$' + IntToStr(PspPasswordRounds) + '$' + PspToHex(Salt) + '$' +
    PspToHex(PspPbkdf2Sha1(Password, Salt, PspPasswordRounds));
end;

function PspPasswordCheck(const Password, Stored: string): Boolean;
var
  Parts: TList<String>;
  Salt, Expected: string;
  Rounds: Int;
begin
  Result := False;
  if (Password = '') or (Length(Password) > PspPasswordMaxLength) or (Length(Stored) > 200) then
    Exit;
  Parts := SplitChar(Stored, 36);
  if (Parts.Count <> 4) or (Parts[0] <> 'pbkdf2-sha1') then
    Exit;
  Rounds := StrToIntDef(Parts[1], 0);
  if (Rounds < 1) or (Rounds > MaxRounds) or not PspFromHex(Parts[2], Salt) or
    not PspFromHex(Parts[3], Expected) or (Length(Expected) <> DigestSize) then
    Exit;
  { confronto a tempo costante: non si esce al primo byte diverso }
  Result := ConstantTimeEqual(PspPbkdf2Sha1(Password, Salt, Rounds), Expected);
end;

end.
