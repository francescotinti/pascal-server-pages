{ I JWT (RFC 7519) in lettura: un testo in tre pezzi, «intestazione.contenuto.firma», ognuno in
  Base64 per indirizzi; i primi due sono JSON. Il motore non ne emette (i suoi token sono opachi):
  qui si leggono quelli che un fornitore OpenID Connect manda a dire chi è entrato (pspoidc), e si
  controlla la firma RS256 (RSA con SHA-256, RFC 7518), l'unica che ogni fornitore deve saper fare.
  Un JWT letto non è un JWT creduto: finché PspJwtSignedRs256 non ha detto di sì con la chiave del
  fornitore, ciò che c'è scritto l'ha scritto chiunque. }
unit pspjwt;

interface

uses
  SysUtils, StrUtils, Json.Types, Json.Reader, Security.Crypto, Security.Rsa;

const
  { oltre non si legge: un token d'identità sta in uno o due kilobyte }
  PspJwtMaxLength = 16384;

{ Base64 «per indirizzi» (RFC 4648, capitolo 5): «-» e «_» al posto di «+» e «/», senza i «=»
  in fondo. In lettura falso per un carattere estraneo o una lunghezza impossibile. }
function PspBase64UrlEncode(const Bytes: string): string;
function PspBase64UrlDecode(const Text: string; out Bytes: string): Boolean;

type
  TPspJwt = class
  public
    { dall'intestazione: l'algoritmo della firma («RS256») e il nome della chiave («kid») }
    Algorithm, KeyId: string;
    { ciò che è stato firmato (i primi due pezzi col loro punto) e la firma, in byte }
    SigningInput, Signature: string;
    { il contenuto }
    Claims: TJSONObject;
    { Un'affermazione di testo; '' se manca o non è un testo. }
    function Text(const Name: string): string;
    { Un'affermazione numerica (i momenti sono secondi dal 1970); falso se manca o non è un numero. }
    function Number(const Name: string; out Value: Int64): Boolean;
    { Un'affermazione vero/falso: vero per true e per il testo «true». }
    function Flag(const Name: string): Boolean;
    { «aud», per chi è il token: un testo o una lista di testi. Vero se Wanted c'è. }
    function AudienceHas(const Wanted: string): Boolean;
    function AudienceCount: Int;
  end;

{ Legge un JWT firmato (tre pezzi). Falso, col motivo in Problem, se non è fatto così. }
function PspJwtRead(const Token: string; out Jwt: TPspJwt; out Problem: string): Boolean;
{ Vero se la firma è RS256 ed è quella della chiave pubblica data (modulo ed esponente in byte,
  dal più significativo). Falso anche per una chiave sotto i 2048 bit. }
function PspJwtSignedRs256(Jwt: TPspJwt; const Modulus, Exponent: string): Boolean;

implementation

const
  Alphabet = 'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-_';

function PspBase64UrlEncode(const Bytes: string): string;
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
    while Bits >= 6 do
    begin
      Builder.Append(Copy(Alphabet, (Buffer shr (Bits - 6)) and 63, 1));
      Bits := Bits - 6;
    end;
  end;
  if Bits > 0 then
    Builder.Append(Copy(Alphabet, (Buffer shl (6 - Bits)) and 63, 1));
  Result := Builder.ToString();
end;

function PspBase64UrlDecode(const Text: string; out Bytes: string): Boolean;
var
  Builder: TStringBuilder;
  Position, Code, Value, Buffer, Bits: Int;
begin
  Bytes := '';
  Result := False;
  if Length(Text) mod 4 = 1 then
    Exit;
  Builder := TStringBuilder.Create();
  Buffer := 0;
  Bits := 0;
  for Position := 0 to Length(Text) - 1 do
  begin
    Code := Text[Position];
    if (Code >= 65) and (Code <= 90) then
      Value := Code - 65
    else if (Code >= 97) and (Code <= 122) then
      Value := Code - 97 + 26
    else if (Code >= 48) and (Code <= 57) then
      Value := Code - 48 + 52
    else if Code = 45 then
      Value := 62
    else if Code = 95 then
      Value := 63
    else
      Exit;
    Buffer := ((Buffer shl 6) or Value) and $FFFF;
    Bits := Bits + 6;
    if Bits >= 8 then
    begin
      Builder.AppendByte((Buffer shr (Bits - 8)) and 255);
      Bits := Bits - 8;
    end;
  end;
  Bytes := Builder.ToString();
  Result := True;
end;

function TPspJwt.Text(const Name: string): string;
var
  Found: TJSONData;
begin
  Result := '';
  Found := Claims.Find(Name);
  if (Found <> nil) and (Found.JSONType = jtString) then
    Result := Found.AsString;
end;

function TPspJwt.Number(const Name: string; out Value: Int64): Boolean;
var
  Found: TJSONData;
begin
  Value := 0;
  Found := Claims.Find(Name);
  Result := (Found <> nil) and (Found.JSONType = jtNumber);
  if Result then
    Value := Found.AsInt64;
end;

function TPspJwt.Flag(const Name: string): Boolean;
var
  Found: TJSONData;
begin
  Result := False;
  Found := Claims.Find(Name);
  if Found = nil then
    Exit;
  if Found.JSONType = jtBoolean then
    Result := Found.AsBoolean
  else if Found.JSONType = jtString then
    Result := Found.AsString = 'true';
end;

function TPspJwt.AudienceCount: Int;
var
  Found: TJSONData;
begin
  Result := 0;
  Found := Claims.Find('aud');
  if Found = nil then
    Exit;
  if Found.JSONType = jtString then
    Result := 1
  else if Found.JSONType = jtArray then
    Result := Found.Count;
end;

function TPspJwt.AudienceHas(const Wanted: string): Boolean;
var
  Found, Item: TJSONData;
  Index: Int;
begin
  Result := False;
  Found := Claims.Find('aud');
  if (Found = nil) or (Wanted = '') then
    Exit;
  if Found.JSONType = jtString then
    Result := Found.AsString = Wanted
  else if Found.JSONType = jtArray then
    for Index := 0 to Found.Count - 1 do
    begin
      Item := TJSONArray(Found).Items[Index];
      if (Item.JSONType = jtString) and (Item.AsString = Wanted) then
        Result := True;
    end;
end;

function ObjectOf(const Piece: string; out Whole: TJSONObject): Boolean;
var
  Bytes: string;
  Document: TJSONData;
begin
  Result := False;
  Whole := nil;
  if not PspBase64UrlDecode(Piece, Bytes) then
    Exit;
  Document := nil;
  try
    Document := GetJSON(Bytes);
  except
    on Problem: Exception do
      Document := nil;
  end;
  if (Document = nil) or (Document.JSONType <> jtObject) then
    Exit;
  Whole := TJSONObject(Document);
  Result := True;
end;

function PspJwtRead(const Token: string; out Jwt: TPspJwt; out Problem: string): Boolean;
var
  First, Second, Dots, Position: Int;
  Header: TJSONObject;
  Found: TJSONData;
begin
  Result := False;
  Problem := '';
  Jwt := TPspJwt.Create();
  Jwt.Claims := TJSONObject.Create();
  if (Token = '') or (Length(Token) > PspJwtMaxLength) then
  begin
    Problem := 'token vuoto o troppo lungo';
    Exit;
  end;
  First := -1;
  Second := -1;
  Dots := 0;
  for Position := 0 to Length(Token) - 1 do
    if Token[Position] = 46 then
    begin
      Dots := Dots + 1;
      if Dots = 1 then
        First := Position
      else if Dots = 2 then
        Second := Position;
    end;
  if (Dots <> 2) or (First = 0) or (Second = First + 1) or (Second = Length(Token) - 1) then
  begin
    Problem := 'non è un JWT firmato (tre pezzi separati da un punto)';
    Exit;
  end;
  if not ObjectOf(Copy(Token, 0, First), Header) then
  begin
    Problem := 'l''intestazione non è JSON in Base64';
    Exit;
  end;
  Found := Header.Find('alg');
  if (Found <> nil) and (Found.JSONType = jtString) then
    Jwt.Algorithm := Found.AsString;
  Found := Header.Find('kid');
  if (Found <> nil) and (Found.JSONType = jtString) then
    Jwt.KeyId := Found.AsString;
  if not ObjectOf(Copy(Token, First + 1, Second - First - 1), Jwt.Claims) then
  begin
    Jwt.Claims := TJSONObject.Create();
    Problem := 'il contenuto non è JSON in Base64';
    Exit;
  end;
  if not PspBase64UrlDecode(Copy(Token, Second + 1, Length(Token) - Second - 1), Jwt.Signature) or (Jwt.Signature = '') then
  begin
    Problem := 'la firma non è Base64';
    Exit;
  end;
  Jwt.SigningInput := Copy(Token, 0, Second);
  Result := True;
end;

function PspJwtSignedRs256(Jwt: TPspJwt; const Modulus, Exponent: string): Boolean;
begin
  Result := False;
  if (Jwt = nil) or (Jwt.Algorithm <> 'RS256') or (Jwt.Signature = '') or (Jwt.SigningInput = '') then
    Exit;
  try
    Result := RsaPkcs1Verify(Modulus, Exponent, Jwt.SigningInput, Jwt.Signature, TSha256Digest);
  except
    on Problem: Exception do
      Result := False;
  end;
end;

end.
