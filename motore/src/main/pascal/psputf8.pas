(* I byte di una richiesta che diventano testo: sono UTF-8 valido, e senza il carattere zero?

   Una pagina, un controller e le basi di dati ricevono solo testo buono: ciò che non lo è viene
   rifiutato prima (400, in pspserver). SQLite accetta qualunque byte, PostgreSQL rifiuta anche una
   ricerca con byte che non sono UTF-8 o col carattere zero, MySQL e MariaDB rifiutano la scrittura:
   senza questo controllo chiunque, da fuori, provoca un errore della base.

   Valido come lo intende la RFC 3629: niente sequenze troncate, byte di continuazione spaiati, forme
   più lunghe del necessario, surrogati (U+D800–U+DFFF), numeri oltre U+10FFFF. Gli altri caratteri di
   controllo passano: in un campo di testo ci sono a capo e tabulazioni, e le basi li accettano tutti.

   Le tre domande (PspIsClean…) si fanno a ogni richiesta: un passaggio solo sui byte, senza copie.
   Nessuna dipendenza dal motore. *)
unit psputf8;

interface

uses
  SysUtils, StrUtils;

{ Il testo com'è: un campo di un modulo con file, un cookie, un'intestazione. }
function PspIsCleanText(const Text: string): Boolean;
(* Un testo ancora coi suoi %XX (percorso, query string, corpo di un modulo): com'è una volta
  decodificato. Un % che non è un codice vale per quello che è, come in PspPercentDecode. Separatori
  compresi: «&» e «=» sono caratteri interi, una sequenza non li può scavalcare. *)
function PspIsCleanEncoded(const Text: string): Boolean;
(* Un corpo JSON: i suoi byte, e ciò che diventano le sequenze \uXXXX dei suoi testi, a qualunque
  livello. Non dice se il JSON è scritto bene: lo dice chi lo legge. *)
function PspIsCleanJson(const Body: string): Boolean;
{ Il testo con U+FFFD al posto di ogni byte che non va: per ciò che si ripulisce invece di rifiutare. }
function PspCleanedText(const Text: string): string;
{ Il valore di una cifra esadecimale, -1 se il byte non lo è. }
function PspHexDigitValue(Code: Int): Int;

implementation

function PspHexDigitValue(Code: Int): Int;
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

{ Un byte in più. Pending: quanti byte di continuazione mancano; Lowest e Highest: fra quali valori deve
  stare il prossimo (per il primo dipende da chi lo precede: è lì che si vedono le forme troppo lunghe,
  i surrogati e i numeri oltre U+10FFFF). Falso se il byte non può stare dov'è. }
function AcceptByte(Code: Int; var Pending, Lowest, Highest: Int): Boolean;
begin
  Result := True;
  if Pending > 0 then
  begin
    if (Code < Lowest) or (Code > Highest) then
      Exit(False);
    Pending := Pending - 1;
    Lowest := 128;
    Highest := 191;
    Exit;
  end;
  if Code < 128 then
    Exit(Code > 0);
  { 192 e 193 darebbero solo forme troppo lunghe; da 245 in su si esce da Unicode }
  if (Code < 194) or (Code > 244) then
    Exit(False);
  Lowest := 128;
  Highest := 191;
  if Code < 224 then
    Pending := 1
  else if Code < 240 then
  begin
    Pending := 2;
    if Code = 224 then
      Lowest := 160
    else if Code = 237 then
      Highest := 159;
  end
  else
  begin
    Pending := 3;
    if Code = 240 then
      Lowest := 144
    else if Code = 244 then
      Highest := 143;
  end;
end;

function PspIsCleanText(const Text: string): Boolean;
var
  Start: PChar;
  Position, Count, Code, Pending, Lowest, Highest: Int;
begin
  Start := PChar(Text);
  Count := Length(Text);
  Pending := 0;
  Lowest := 128;
  Highest := 191;
  Position := 0;
  while Position < Count do
  begin
    Code := Byte(Start[Position]);
    { quasi tutti i byte sono ASCII: la strada corta }
    if (Pending > 0) or (Code > 127) or (Code = 0) then
      if not AcceptByte(Code, Pending, Lowest, Highest) then
        Exit(False);
    Position := Position + 1;
  end;
  Result := Pending = 0;
end;

function PspIsCleanEncoded(const Text: string): Boolean;
var
  Start: PChar;
  Position, Count, Code, High, Low, Pending, Lowest, Highest: Int;
begin
  Start := PChar(Text);
  Count := Length(Text);
  Pending := 0;
  Lowest := 128;
  Highest := 191;
  Position := 0;
  while Position < Count do
  begin
    Code := Byte(Start[Position]);
    if (Code = 37) and (Position + 2 < Count) then
    begin
      High := PspHexDigitValue(Byte(Start[Position + 1]));
      Low := PspHexDigitValue(Byte(Start[Position + 2]));
      if (High >= 0) and (Low >= 0) then
      begin
        Code := High * 16 + Low;
        Position := Position + 2;
      end;
    end;
    if (Pending > 0) or (Code > 127) or (Code = 0) then
      if not AcceptByte(Code, Pending, Lowest, Highest) then
        Exit(False);
    Position := Position + 1;
  end;
  Result := Pending = 0;
end;

(* Il numero di una sequenza \uXXXX che comincia in Position; -1 se lì non ce n'è una. *)
function EscapedUnit(Start: PChar; Position, Count: Int): Int;
var
  Offset, Digit: Int;
begin
  Result := -1;
  if (Position + 5 >= Count) or (Byte(Start[Position]) <> 92) or (Byte(Start[Position + 1]) <> 117) then
    Exit;
  Result := 0;
  for Offset := 2 to 5 do
  begin
    Digit := PspHexDigitValue(Byte(Start[Position + Offset]));
    if Digit < 0 then
      Exit(-1);
    Result := Result * 16 + Digit;
  end;
end;

function PspIsCleanJson(const Body: string): Boolean;
var
  Start: PChar;
  Position, Count, Code, CodeUnit, Second, Pending, Lowest, Highest: Int;
begin
  Start := PChar(Body);
  Count := Length(Body);
  Pending := 0;
  Lowest := 128;
  Highest := 191;
  Position := 0;
  while Position < Count do
  begin
    Code := Byte(Start[Position]);
    if (Pending > 0) or (Code > 127) or (Code = 0) then
    begin
      if not AcceptByte(Code, Pending, Lowest, Highest) then
        Exit(False);
    end
    else if Code = 92 then
    begin
      CodeUnit := EscapedUnit(Start, Position, Count);
      if CodeUnit >= 0 then
      begin
        { il carattere zero, o la seconda metà di una coppia senza la prima }
        if (CodeUnit = 0) or ((CodeUnit >= 56320) and (CodeUnit <= 57343)) then
          Exit(False);
        Position := Position + 5;
        if (CodeUnit >= 55296) and (CodeUnit <= 56319) then
        begin
          { la prima metà (U+D800–U+DBFF) vuole subito la seconda (U+DC00–U+DFFF) }
          Second := EscapedUnit(Start, Position + 1, Count);
          if (Second < 56320) or (Second > 57343) then
            Exit(False);
          Position := Position + 6;
        end;
      end
      { una barra rovescia scritta con due: la seconda non comincia una sequenza }
      else if (Position + 1 < Count) and (Byte(Start[Position + 1]) = 92) then
        Position := Position + 1;
    end;
    Position := Position + 1;
  end;
  Result := Pending = 0;
end;

{ Quanti byte occupa il carattere che comincia in Position; 0 se lì non ne comincia uno valido. }
function CharacterLength(const Text: string; Position: Int): Int;
var
  Pending, Lowest, Highest, Current: Int;
begin
  Pending := 0;
  Lowest := 128;
  Highest := 191;
  Current := Position;
  repeat
    if Current >= Length(Text) then
      Exit(0);
    if not AcceptByte(Text[Current], Pending, Lowest, Highest) then
      Exit(0);
    Current := Current + 1;
  until Pending = 0;
  Result := Current - Position;
end;

function PspCleanedText(const Text: string): string;
var
  Builder: TStringBuilder;
  Position, Count, Offset: Int;
begin
  if PspIsCleanText(Text) then
    Exit(Text);
  Builder := TStringBuilder.Create();
  Position := 0;
  while Position < Length(Text) do
  begin
    Count := CharacterLength(Text, Position);
    if Count = 0 then
    begin
      { U+FFFD }
      Builder.AppendByte(239);
      Builder.AppendByte(191);
      Builder.AppendByte(189);
      Count := 1;
    end
    else
      for Offset := 0 to Count - 1 do
        Builder.AppendByte(Text[Position + Offset]);
    Position := Position + Count;
  end;
  Result := Builder.ToString();
end;

end.
