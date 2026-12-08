unit psppassword;

{ Parole d'ordine: se ne conserva un'impronta lenta e salata, mai il testo.

    Impronta := PspPasswordHash('la parola');         // da salvare nella base
    if PspPasswordCheck(Scritta, Impronta) then …     // all'accesso

  PBKDF2 con HMAC-SHA1 (RFC 8018), sale casuale di 16 byte, impronta di 20. Il risultato porta
  con sé metodo, numero di giri e sale: «pbkdf2-sha1$600000$<sale>$<impronta>», in esadecimale.
  Così i giri si possono alzare senza invalidare le impronte già salvate.

  SHA-1 perché è ciò che Free Pascal 3.2 offre (SHA-256 arriva con la 3.3; bcrypt e Argon2 non ci
  sono): dentro HMAC e PBKDF2 le sue collisioni non contano, ma il numero di giri resta sotto
  quello che si chiederebbe oggi a SHA-1. Vedi doc/pascalscript.md. }

{$mode objfpc}{$H+}

interface

uses
  SysUtils, Classes;

const
  { Circa due decimi di secondo su un processore del 2020: è il prezzo di ogni tentativo. }
  PspPasswordRounds = 600000;
  { Oltre non si calcola nulla: una «parola» di un megabyte sarebbe solo lavoro regalato. }
  PspPasswordMaxLength = 1024;

function PspPasswordHash(const Password: string): string;
{ Falso anche se l'impronta è scritta male o chiede un numero di giri fuori misura. }
function PspPasswordCheck(const Password, Stored: string): Boolean;
{ PBKDF2-HMAC-SHA1: i primi 20 byte, come stringa di byte. Pubblica per i test (RFC 6070). }
function PspPbkdf2Sha1(const Password, Salt: string; Rounds: Integer): string;
{ Un segreto casuale per un collegamento che vale una volta (recupero della parola, conferma di
  un indirizzo): 32 byte dal sistema, 64 cifre esadecimali. }
function PspRandomToken: string;
{ L'impronta con cui conservare un token: nella base va questa, non il token, così chi legge la
  base non può usare i collegamenti ancora validi. SHA-256 in esadecimale (64 cifre): un calcolo
  veloce, giusto per un segreto casuale lungo. Non usarla per una parola scelta da una persona:
  per quelle c'è PspPasswordHash, che è lento apposta. }
function PspTokenHash(const Token: string): string;
{ SHA-256 (FIPS 180-4) in esadecimale minuscolo. Scritta qui perché FPC 3.2.2 non ne ha una. }
function PspSha256Hex(const Data: string): string;

implementation

uses
  sha1;

const
  BlockSize = 64;
  DigestSize = 20;
  MaxRounds = 5000000;

function PspPbkdf2Sha1(const Password, Salt: string; Rounds: Integer): string;
var
  Key, Pad: array[0..BlockSize - 1] of Byte;
  Inner, Outer, Work: TSHA1Context;
  Block, Total: TSHA1Digest;
  Round, Position: Integer;
  Tail: array[0..3] of Byte = (0, 0, 0, 1);
begin
  if Rounds < 1 then
    raise Exception.Create('PBKDF2: almeno un giro');
  { la chiave di HMAC: la parola, o la sua impronta se è più lunga di un blocco }
  FillChar(Key, SizeOf(Key), 0);
  if Length(Password) > BlockSize then
  begin
    Block := SHA1String(Password);
    Move(Block, Key, DigestSize);
  end
  else if Password <> '' then
    Move(Password[1], Key, Length(Password));
  { i due stati di partenza si calcolano una volta: ogni giro costa due blocchi, non quattro }
  for Position := 0 to BlockSize - 1 do
    Pad[Position] := Key[Position] xor $36;
  SHA1Init(Inner);
  SHA1Update(Inner, Pad, BlockSize);
  for Position := 0 to BlockSize - 1 do
    Pad[Position] := Key[Position] xor $5C;
  SHA1Init(Outer);
  SHA1Update(Outer, Pad, BlockSize);
  { primo giro: HMAC(sale + numero del blocco, qui sempre 1) }
  Work := Inner;
  if Salt <> '' then
    SHA1Update(Work, Salt[1], Length(Salt));
  SHA1Update(Work, Tail, 4);
  SHA1Final(Work, Block);
  Work := Outer;
  SHA1Update(Work, Block, DigestSize);
  SHA1Final(Work, Block);
  Total := Block;
  for Round := 2 to Rounds do
  begin
    Work := Inner;
    SHA1Update(Work, Block, DigestSize);
    SHA1Final(Work, Block);
    Work := Outer;
    SHA1Update(Work, Block, DigestSize);
    SHA1Final(Work, Block);
    for Position := 0 to DigestSize - 1 do
      Total[Position] := Total[Position] xor Block[Position];
  end;
  SetLength(Result, DigestSize);
  Move(Total, Result[1], DigestSize);
  FillChar(Key, SizeOf(Key), 0);
  FillChar(Pad, SizeOf(Pad), 0);
end;

function ToHex(const Bytes: string): string;
var
  Position: Integer;
begin
  Result := '';
  for Position := 1 to Length(Bytes) do
    Result := Result + LowerCase(IntToHex(Ord(Bytes[Position]), 2));
end;

function FromHex(const Text: string; out Bytes: string): Boolean;
var
  Position, Value: Integer;
begin
  Bytes := '';
  Result := (Length(Text) mod 2 = 0) and (Text <> '');
  if not Result then
    Exit;
  for Position := 0 to Length(Text) div 2 - 1 do
  begin
    if not TryStrToInt('$' + Copy(Text, Position * 2 + 1, 2), Value) then
      Exit(False);
    Bytes := Bytes + Chr(Value);
  end;
end;

function PspRandomToken: string;
const
  HexDigits = '0123456789abcdef';
var
  Source: TFileStream;
  Bytes: array[0..31] of Byte;
  Position: Integer;
begin
  Source := TFileStream.Create('/dev/urandom', fmOpenRead or fmShareDenyNone);
  try
    Source.ReadBuffer(Bytes, SizeOf(Bytes));
  finally
    Source.Free;
  end;
  SetLength(Result, 2 * SizeOf(Bytes));
  for Position := 0 to High(Bytes) do
  begin
    Result[2 * Position + 1] := HexDigits[Bytes[Position] shr 4 + 1];
    Result[2 * Position + 2] := HexDigits[Bytes[Position] and 15 + 1];
  end;
end;

function PspSha256Hex(const Data: string): string;
const
  RoundConstants: array[0..63] of LongWord = (
    $428a2f98, $71374491, $b5c0fbcf, $e9b5dba5, $3956c25b, $59f111f1, $923f82a4, $ab1c5ed5,
    $d807aa98, $12835b01, $243185be, $550c7dc3, $72be5d74, $80deb1fe, $9bdc06a7, $c19bf174,
    $e49b69c1, $efbe4786, $0fc19dc6, $240ca1cc, $2de92c6f, $4a7484aa, $5cb0a9dc, $76f988da,
    $983e5152, $a831c66d, $b00327c8, $bf597fc7, $c6e00bf3, $d5a79147, $06ca6351, $14292967,
    $27b70a85, $2e1b2138, $4d2c6dfc, $53380d13, $650a7354, $766a0abb, $81c2c92e, $92722c85,
    $a2bfe8a1, $a81a664b, $c24b8b70, $c76c51a3, $d192e819, $d6990624, $f40e3585, $106aa070,
    $19a4c116, $1e376c08, $2748774c, $34b0bcb5, $391c0cb3, $4ed8aa4a, $5b9cca4f, $682e6ff3,
    $748f82ee, $78a5636f, $84c87814, $8cc70208, $90befffa, $a4506ceb, $bef9a3f7, $c67178f2);
var
  State, Working: array[0..7] of LongWord;
  Schedule: array[0..63] of LongWord;
  Padded: string;
  BitLength: QWord;
  BlockStart, Step, Index: Integer;
  Small0, Small1, Big0, Big1, Choice, Majority, First, Second: LongWord;
begin
  State[0] := $6a09e667; State[1] := $bb67ae85; State[2] := $3c6ef372; State[3] := $a54ff53a;
  State[4] := $510e527f; State[5] := $9b05688c; State[6] := $1f83d9ab; State[7] := $5be0cd19;
  { il messaggio, un bit a uno, zeri fino a 56 byte nel blocco, la lunghezza in bit su 8 byte }
  Padded := Data + #$80;
  while Length(Padded) mod 64 <> 56 do
    Padded := Padded + #0;
  BitLength := QWord(Length(Data)) * 8;
  for Index := 7 downto 0 do
    Padded := Padded + Chr((BitLength shr (8 * Index)) and $FF);
{$push}{$Q-}{$R-}
  BlockStart := 1;
  while BlockStart <= Length(Padded) do
  begin
    for Step := 0 to 15 do
      Schedule[Step] := (LongWord(Ord(Padded[BlockStart + 4 * Step])) shl 24) or
        (LongWord(Ord(Padded[BlockStart + 4 * Step + 1])) shl 16) or
        (LongWord(Ord(Padded[BlockStart + 4 * Step + 2])) shl 8) or
        LongWord(Ord(Padded[BlockStart + 4 * Step + 3]));
    for Step := 16 to 63 do
    begin
      Small0 := RorDWord(Schedule[Step - 15], 7) xor RorDWord(Schedule[Step - 15], 18) xor (Schedule[Step - 15] shr 3);
      Small1 := RorDWord(Schedule[Step - 2], 17) xor RorDWord(Schedule[Step - 2], 19) xor (Schedule[Step - 2] shr 10);
      Schedule[Step] := Schedule[Step - 16] + Small0 + Schedule[Step - 7] + Small1;
    end;
    for Index := 0 to 7 do
      Working[Index] := State[Index];
    for Step := 0 to 63 do
    begin
      Big1 := RorDWord(Working[4], 6) xor RorDWord(Working[4], 11) xor RorDWord(Working[4], 25);
      Choice := (Working[4] and Working[5]) xor ((not Working[4]) and Working[6]);
      First := Working[7] + Big1 + Choice + RoundConstants[Step] + Schedule[Step];
      Big0 := RorDWord(Working[0], 2) xor RorDWord(Working[0], 13) xor RorDWord(Working[0], 22);
      Majority := (Working[0] and Working[1]) xor (Working[0] and Working[2]) xor (Working[1] and Working[2]);
      Second := Big0 + Majority;
      Working[7] := Working[6]; Working[6] := Working[5]; Working[5] := Working[4];
      Working[4] := Working[3] + First;
      Working[3] := Working[2]; Working[2] := Working[1]; Working[1] := Working[0];
      Working[0] := First + Second;
    end;
    for Index := 0 to 7 do
      State[Index] := State[Index] + Working[Index];
    Inc(BlockStart, 64);
  end;
{$pop}
  Result := '';
  for Index := 0 to 7 do
    Result := Result + LowerCase(IntToHex(State[Index], 8));
end;

function PspTokenHash(const Token: string): string;
begin
  Result := PspSha256Hex(Token);
end;

function RandomSalt: string;
var
  Source: TFileStream;
begin
  SetLength(Result, 16);
  Source := TFileStream.Create('/dev/urandom', fmOpenRead or fmShareDenyNone);
  try
    Source.ReadBuffer(Result[1], Length(Result));
  finally
    Source.Free;
  end;
end;

function PspPasswordHash(const Password: string): string;
var
  Salt: string;
begin
  if Password = '' then
    raise Exception.Create('PasswordHash: parola d''ordine vuota');
  if Length(Password) > PspPasswordMaxLength then
    raise Exception.CreateFmt('PasswordHash: parola d''ordine oltre %d byte', [PspPasswordMaxLength]);
  Salt := RandomSalt;
  Result := Format('pbkdf2-sha1$%d$%s$%s', [PspPasswordRounds, ToHex(Salt),
    ToHex(PspPbkdf2Sha1(Password, Salt, PspPasswordRounds))]);
end;

function PspPasswordCheck(const Password, Stored: string): Boolean;
var
  Parts: TStringList;
  Salt, Expected, Got: string;
  Rounds, Position: Integer;
  Difference: Byte;
begin
  Result := False;
  if (Password = '') or (Length(Password) > PspPasswordMaxLength) or (Length(Stored) > 200) then
    Exit;
  Parts := TStringList.Create;
  try
    Parts.Delimiter := '$';
    Parts.StrictDelimiter := True;
    Parts.DelimitedText := Stored;
    if (Parts.Count <> 4) or (Parts[0] <> 'pbkdf2-sha1') then
      Exit;
    Rounds := StrToIntDef(Parts[1], 0);
    if (Rounds < 1) or (Rounds > MaxRounds) or not FromHex(Parts[2], Salt) or
      not FromHex(Parts[3], Expected) or (Length(Expected) <> DigestSize) then
      Exit;
  finally
    Parts.Free;
  end;
  Got := PspPbkdf2Sha1(Password, Salt, Rounds);
  { confronto a tempo costante: non si esce al primo byte diverso }
  Difference := 0;
  for Position := 1 to DigestSize do
    Difference := Difference or (Ord(Got[Position]) xor Ord(Expected[Position]));
  Result := Difference = 0;
end;

end.
