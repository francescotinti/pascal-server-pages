{ I JWT (RFC 7519) in lettura: un testo in tre pezzi, «intestazione.contenuto.firma», ognuno in
  Base64 per indirizzi; i primi due sono JSON. Il motore non ne emette (i suoi token sono opachi):
  si leggono quelli che un fornitore OpenID Connect manda a dire chi è entrato (pspoidc). Il
  lavoro è della libreria authdb (authdb.jwt); qui ci sono i nomi del motore e i motivi in italiano.
  Un JWT letto non è un JWT creduto: finché PspJwtSignedRs256 non ha detto di sì con la chiave del
  fornitore, ciò che c'è scritto l'ha scritto chiunque. }
unit pspjwt;

interface

uses
  SysUtils, authdb.jwt;

const
  { oltre non si legge: un token d'identità sta in uno o due kilobyte }
  PspJwtMaxLength = JwtMaxLength;

type
  { Algorithm, KeyId, SigningInput, Signature, Claims; Text, Number, Flag, AudienceHas,
    AudienceCount: sono descritti in authdb.jwt. }
  TPspJwt = TJwt;

{ Base64 «per indirizzi» (RFC 4648, capitolo 5): «-» e «_» al posto di «+» e «/», senza i «=»
  in fondo. In lettura falso per un carattere estraneo o una lunghezza impossibile. }
function PspBase64UrlEncode(const Bytes: string): string;
function PspBase64UrlDecode(const Text: string; out Bytes: string): Boolean;
{ Legge un JWT firmato (tre pezzi). Falso, col motivo in Problem, se non è fatto così. }
function PspJwtRead(const Token: string; out Jwt: TPspJwt; out Problem: string): Boolean;
{ Vero se la firma è RS256 ed è quella della chiave pubblica data (modulo ed esponente in byte,
  dal più significativo). Falso anche per una chiave sotto i 2048 bit. }
function PspJwtSignedRs256(Jwt: TPspJwt; const Modulus, Exponent: string): Boolean;
{ Il motivo in italiano; '' per jpNone. }
function PspJwtProblemText(Problem: TJwtProblem): string;

implementation

function PspJwtProblemText(Problem: TJwtProblem): string;
begin
  case Problem of
    jpEmptyOrTooLong: Result := 'token vuoto o troppo lungo';
    jpNotThreePieces: Result := 'non è un JWT firmato (tre pezzi separati da un punto)';
    jpHeader: Result := 'l''intestazione non è JSON in Base64';
    jpPayload: Result := 'il contenuto non è JSON in Base64';
    jpSignature: Result := 'la firma non è Base64';
  else
    Result := '';
  end;
end;

function PspBase64UrlEncode(const Bytes: string): string;
begin
  Result := AuthBase64UrlEncode(Bytes);
end;

function PspBase64UrlDecode(const Text: string; out Bytes: string): Boolean;
begin
  Result := AuthBase64UrlDecode(Text, Bytes);
end;

function PspJwtRead(const Token: string; out Jwt: TPspJwt; out Problem: string): Boolean;
var
  Found: TJwtProblem;
begin
  Result := JwtRead(Token, Jwt, Found);
  Problem := PspJwtProblemText(Found);
end;

function PspJwtSignedRs256(Jwt: TPspJwt; const Modulus, Exponent: string): Boolean;
begin
  Result := JwtSignedRs256(Jwt, Modulus, Exponent);
end;

end.
