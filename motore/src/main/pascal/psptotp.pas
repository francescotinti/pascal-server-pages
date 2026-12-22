{ I codici a tempo del secondo fattore (TOTP, RFC 6238, sopra HOTP, RFC 4226): sei cifre che
  cambiano ogni trenta secondi, calcolate da un segreto che conoscono solo il sito e
  l'applicazione sul telefono (Google Authenticator, Aegis, FreeOTP, 1Password…). Qui c'è solo
  il calcolo; chi li chiede e dove sta il segreto è in pspauth. SHA-1, sei cifre e trenta
  secondi sono ciò che tutte le applicazioni capiscono. }
unit psptotp;

interface

uses
  SysUtils, StrUtils, psppassword;

const
  PspTotpStepSeconds = 30;
  PspTotpDigits = 6;
  { quanti byte ha un segreto nuovo: i 160 bit che la RFC consiglia }
  PspTotpSecretBytes = 20;

{ Base32 (RFC 4648), com'è scritto il segreto per le applicazioni: lettere maiuscole e cifre da
  2 a 7, senza riempimento. In lettura maiuscole e minuscole non contano, spazi, trattini e
  «=» si saltano; falso per ogni altro carattere o per un testo vuoto. }
function PspBase32Encode(const Bytes: string): string;
function PspBase32Decode(const Text: string; out Bytes: string): Boolean;
{ Il codice di un contatore (HOTP) e quello di un momento, in secondi dal 1970 (TOTP). Secret
  sono i byte del segreto, non il suo testo in Base32. }
function PspHotpCode(const Secret: string; Counter: Int64): string;
function PspTotpCode(const Secret: string; UnixSeconds: Int64): string;
{ Vero se Code è il codice di quel momento, del passo prima o di quello dopo (l'orologio del
  telefono può essere un po' avanti o indietro); Step dice di quale passo: chi lo conserva può
  rifiutare un codice già usato. Il confronto non si ferma alla prima cifra diversa. }
function PspTotpMatch(const Secret, Code: string; UnixSeconds: Int64; out Step: Int64): Boolean;
{ Un segreto nuovo, in Base32 (32 caratteri). }
function PspTotpNewSecret: string;
{ L'indirizzo «otpauth://» che le applicazioni leggono (da un codice QR o da un collegamento
  aperto sul telefono): Issuer è il nome del sito, Account quello dell'utente. }
function PspTotpUri(const Issuer, Account, Secret: string): string;
{ Un codice di riserva nuovo: dieci caratteri (50 bit) in due gruppi, «abcde-fgh23». }
function PspBackupCode: string;
{ Un codice com'è stato scritto da una persona: senza spazi e trattini, in minuscolo. }
function PspCleanCode(const Code: string): string;

implementation

const
  Alphabet = 'ABCDEFGHIJKLMNOPQRSTUVWXYZ234567';

function PspBase32Encode(const Bytes: string): string;
var
  Builder: TStringBuilder;
  Position, Buffer, Bits: Int;
begin
  Builder := TStringBuilder.Create();
  Buffer := 0;
  Bits := 0;
  for Position := 0 to Length(Bytes) - 1 do
  begin
    Buffer := ((Buffer shl 8) or Bytes[Position]) and $FFFF;
    Bits := Bits + 8;
    while Bits >= 5 do
    begin
      Builder.Append(Copy(Alphabet, (Buffer shr (Bits - 5)) and 31, 1));
      Bits := Bits - 5;
    end;
  end;
  if Bits > 0 then
    Builder.Append(Copy(Alphabet, (Buffer shl (5 - Bits)) and 31, 1));
  Result := Builder.ToString();
end;

function PspBase32Decode(const Text: string; out Bytes: string): Boolean;
var
  Builder: TStringBuilder;
  Position, Code, Value, Buffer, Bits, Seen: Int;
begin
  Bytes := '';
  Result := True;
  Builder := TStringBuilder.Create();
  Buffer := 0;
  Bits := 0;
  Seen := 0;
  for Position := 0 to Length(Text) - 1 do
  begin
    Code := Text[Position];
    Value := -1;
    if (Code >= 65) and (Code <= 90) then
      Value := Code - 65
    else if (Code >= 97) and (Code <= 122) then
      Value := Code - 97
    else if (Code >= 50) and (Code <= 55) then
      Value := Code - 24
    else if (Code <> 32) and (Code <> 45) and (Code <> 61) then
      Result := False;
    if Value >= 0 then
    begin
      Seen := Seen + 1;
      Buffer := ((Buffer shl 5) or Value) and $FFFF;
      Bits := Bits + 5;
      if Bits >= 8 then
      begin
        Builder.Append(Chr((Buffer shr (Bits - 8)) and $FF));
        Bits := Bits - 8;
      end;
    end;
  end;
  Result := Result and (Seen > 0);
  if Result then
    Bytes := Builder.ToString();
end;

function PspHotpCode(const Secret: string; Counter: Int64): string;
var
  Message, Digest: string;
  Position, Offset: Int;
  Rest, Number: Int64;
begin
  { il contatore in otto byte, dal più alto }
  Message := '';
  Rest := Counter;
  for Position := 0 to 7 do
  begin
    Message := Chr(Int(Rest and $FF)) + Message;
    Rest := Rest shr 8;
  end;
  Digest := PspHmacSha1(Secret, Message);
  { quattro byte presi dove dice l'ultimo, senza il bit del segno; poi le ultime sei cifre }
  Offset := Digest[19] and 15;
  Number := (Int64(Digest[Offset] and $7F) shl 24) or (Int64(Digest[Offset + 1]) shl 16)
    or (Int64(Digest[Offset + 2]) shl 8) or Int64(Digest[Offset + 3]);
  Result := IntToStr(Number mod 1000000);
  while Length(Result) < PspTotpDigits do
    Result := '0' + Result;
end;

function PspTotpCode(const Secret: string; UnixSeconds: Int64): string;
begin
  Result := PspHotpCode(Secret, UnixSeconds div PspTotpStepSeconds);
end;

function SameText(const Left, Right: string): Boolean;
var
  Position, Difference: Int;
begin
  Difference := Length(Left) xor Length(Right);
  for Position := 0 to Length(Left) - 1 do
    if Position < Length(Right) then
      Difference := Difference or (Left[Position] xor Right[Position]);
  Result := Difference = 0;
end;

function PspTotpMatch(const Secret, Code: string; UnixSeconds: Int64; out Step: Int64): Boolean;
var
  Now, Offset: Int64;
begin
  Step := 0;
  Result := False;
  if (Secret = '') or (Length(Code) <> PspTotpDigits) or (UnixSeconds < PspTotpStepSeconds) then
    Exit;
  Now := UnixSeconds div PspTotpStepSeconds;
  { si guardano sempre tutti e tre: il tempo della risposta non dice quale }
  for Offset := -1 to 1 do
    if SameText(PspHotpCode(Secret, Now + Offset), Code) and not Result then
    begin
      Result := True;
      Step := Now + Offset;
    end;
end;

function RandomBytes(Count: Int): string;
var
  Bytes: string;
begin
  { 32 byte dal sistema, in cifre: se ne tengono i primi }
  Bytes := '';
  if not PspFromHex(PspRandomToken(), Bytes) or (Length(Bytes) < Count) then
    raise Exception.Create('nessuna sorgente di numeri casuali');
  Result := Copy(Bytes, 0, Count);
end;

function PspTotpNewSecret: string;
begin
  Result := PspBase32Encode(RandomBytes(PspTotpSecretBytes));
end;

{ Per un indirizzo: lettere, cifre e «-._~» restano, il resto diventa %XX. }
function Escaped(const Text: string): string;
var
  Builder: TStringBuilder;
  Position, Code: Int;
begin
  Builder := TStringBuilder.Create();
  for Position := 0 to Length(Text) - 1 do
  begin
    Code := Text[Position];
    if ((Code >= 48) and (Code <= 57)) or ((Code >= 65) and (Code <= 90)) or ((Code >= 97) and (Code <= 122))
      or (Code = 45) or (Code = 46) or (Code = 95) or (Code = 126) then
      Builder.Append(Chr(Code))
    else
      Builder.Append('%' + UpperCase(PspToHex(Chr(Code))));
  end;
  Result := Builder.ToString();
end;

function PspTotpUri(const Issuer, Account, Secret: string): string;
begin
  Result := 'otpauth://totp/' + Escaped(Issuer) + ':' + Escaped(Account) + '?secret=' + Escaped(Secret)
    + '&issuer=' + Escaped(Issuer) + '&algorithm=SHA1&digits=' + IntToStr(PspTotpDigits)
    + '&period=' + IntToStr(PspTotpStepSeconds);
end;

function PspBackupCode: string;
var
  Text: string;
begin
  { sette byte fanno dodici caratteri di Base32: i primi dieci, 50 bit }
  Text := LowerCase(PspBase32Encode(RandomBytes(7)));
  Result := Copy(Text, 0, 5) + '-' + Copy(Text, 5, 5);
end;

function PspCleanCode(const Code: string): string;
var
  Position: Int;
begin
  Result := '';
  if Length(Code) > 64 then
    Exit;
  for Position := 0 to Length(Code) - 1 do
    if (Code[Position] > 32) and (Code[Position] <> 45) then
      Result := Result + Chr(Code[Position]);
  Result := LowerCase(Result);
end;

end.
