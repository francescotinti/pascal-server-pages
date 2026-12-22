{ OpenID Connect come cliente («entra con un fornitore esterno»: Google, Microsoft, Keycloak…),
  col giro «authorization code» e PKCE (OpenID Connect Core 1.0, RFC 6749, RFC 7636):

    1. il sito manda il browser dal fornitore (AuthorizationUrl), con tre valori casuali che
       conserva nella sessione: State (per riconoscere la risposta), Nonce (finirà dentro il
       token) e Verifier (di cui il fornitore vede solo l'impronta);
    2. il fornitore, riconosciuto l'utente, rimanda il browser al sito con un codice;
    3. il sito, da server a server, cambia il codice con un token d'identità (Redeem): un JWT
       firmato dal fornitore che dice chi è l'utente.

  Del token si controlla tutto ciò che la norma chiede: firma RS256 con le chiavi pubblicate
  dal fornitore, emittente, destinatario, scadenza, nonce. Chi è l'utente del sito lo decide il
  sito (TPspAuth.FindExternal); qui si sa solo che cosa afferma il fornitore.

  Le richieste al fornitore vanno in HTTPS col certificato controllato (OpenSSL 3 del sistema,
  caricato alla prima richiesta); «http://» è ammesso solo con AllowHttp, per le prove. Un
  oggetto vale per tutte le richieste del sito: tiene da parte il documento del fornitore
  (un'ora) e le sue chiavi (rilette quando arriva un token firmato con una chiave nuova, al più
  una volta al minuto). }
unit pspoidc;

interface

uses
  SysUtils, StrUtils, Generics.Collections, DateUtils, Json.Types, Json.Reader, Security.Crypto,
  Encoding.Base64, Net.Http.Client, Net.Http.Client.Tls, Net.Tls.Provider, psplock, psppassword, pspjwt;

const
  PspOidcDocumentSeconds = 3600;
  PspOidcKeysRetrySeconds = 60;
  { una risposta del fornitore più lunga non si legge }
  PspOidcMaxAnswer = 1048576;
  PspOidcConnectMs = 5000;
  PspOidcReadMs = 10000;

type
  { Qualcosa non è andato col fornitore o col suo token: il messaggio è per il registro del
    sito, non per chi sta entrando. }
  EPspOidc = class(Exception);

  { Che cosa afferma il fornitore su chi è entrato. Subject è la chiave dell'utente presso quel
    fornitore (non cambia mai); l'indirizzo di posta vale solo se EmailVerified. }
  TPspOidcClaims = class
  public
    Issuer, Subject, Email, Name: string;
    EmailVerified: Boolean;
  end;

  TPspOidcClient = class
  private
    FIssuer, FClientId, FClientSecret, FRedirectUri, FScope, FTrustCaFile: string;
    FAllowHttp: Boolean;
    FLeeway: Int;
    FLock: TPspLock;
    FAuthorizationEndpoint, FTokenEndpoint, FKeysUri, FKeys: string;
    FSecretInBody: Boolean;
    FDocumentAt, FKeysAt: Int64;
    procedure NeedAddress(const Address, What: string);
    function AnswerOf(const Method, Address, Body, Authorization, What: string): TJSONObject;
    procedure LoadDocument;
    procedure LoadKeys(Force: Boolean);
    function KeyOf(const KeyId: string; out Modulus, Exponent: string): Boolean;
  protected
    { Il momento, in secondi dal 1970: da riscrivere nei test. }
    function ClockSeconds: Int64; virtual;
    { Una richiesta al fornitore: falso se non c'è stata risposta (allora Answer, se non è
      vuoto, dice perché). Da riscrivere nei test. }
    function Fetch(const Method, Address, Body, Authorization: string; out Status: Int; out Answer: string): Boolean; virtual;
  public
    { Issuer è l'indirizzo del fornitore com'è scritto nei suoi token («https://accounts.google.com»);
      ClientId e ClientSecret quelli che il fornitore ha dato al sito; RedirectUri l'indirizzo del
      sito a cui il fornitore rimanda, uguale a quello registrato presso di lui. }
    constructor Create(const Issuer, ClientId, ClientSecret, RedirectUri: string);
    { L'indirizzo a cui mandare il browser. }
    function AuthorizationUrl(const State, Nonce, Verifier: string): string;
    { Cambia il codice con il token d'identità e lo controlla; EPspOidc se qualcosa non va. }
    function Redeem(const Code, Verifier, Nonce: string): TPspOidcClaims; virtual;
    { Il controllo di un token d'identità (lo chiama Redeem). }
    function CheckIdToken(const Token, Nonce: string): TPspOidcClaims;
    property Issuer: string read FIssuer;
    property ClientId: string read FClientId;
    { che cosa si chiede di sapere: di suo «openid email profile» }
    property Scope: string read FScope write FScope;
    { ammette un fornitore in «http://»: solo per le prove }
    property AllowHttp: Boolean read FAllowHttp write FAllowHttp;
    { quanti secondi di scarto fra il nostro orologio e quello del fornitore: di suo 60 }
    property Leeway: Int read FLeeway write FLeeway;
    { un file PEM con un'autorità di certificazione in più (un fornitore interno) }
    property TrustCaFile: string read FTrustCaFile write FTrustCaFile;
  end;

{ L'impronta del Verifier che si manda al fornitore (PKCE, metodo S256). }
function PspPkceChallenge(const Verifier: string): string;
{ Un testo dentro un indirizzo: tutto ciò che non è lettera, cifra, «-», «.», «_», «~» diventa %XX. }
function PspOidcEncode(const Text: string): string;

implementation

function PspPkceChallenge(const Verifier: string): string;
begin
  Result := PspBase64UrlEncode(Sha256(Verifier));
end;

function PspOidcEncode(const Text: string): string;
const
  Digits = '0123456789ABCDEF';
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
      Builder.AppendByte(Code)
    else
      Builder.Append('%' + Copy(Digits, Code shr 4, 1) + Copy(Digits, Code and 15, 1));
  end;
  Result := Builder.ToString();
end;

function StartsWith(const Text, Head: string): Boolean;
begin
  Result := (Length(Text) >= Length(Head)) and (Copy(Text, 0, Length(Head)) = Head);
end;

function Short(const Text: string): string;
begin
  if Length(Text) > 200 then
    Result := Copy(Text, 0, 200) + '…'
  else
    Result := Text;
end;

function TextOf(Whole: TJSONObject; const Name: string): string;
var
  Found: TJSONData;
begin
  Result := '';
  Found := Whole.Find(Name);
  if (Found <> nil) and (Found.JSONType = jtString) then
    Result := Found.AsString;
end;

constructor TPspOidcClient.Create(const Issuer, ClientId, ClientSecret, RedirectUri: string);
begin
  if (Issuer = '') or (ClientId = '') or (RedirectUri = '') then
    raise EPspOidc.Create('OpenID: servono l''indirizzo del fornitore, l''identificativo del sito e l''indirizzo di ritorno');
  FIssuer := Issuer;
  FClientId := ClientId;
  FClientSecret := ClientSecret;
  FRedirectUri := RedirectUri;
  FScope := 'openid email profile';
  FLeeway := 60;
  FLock := TPspLock.Create();
end;

function TPspOidcClient.ClockSeconds: Int64;
begin
  Result := InstantNow().ToUnixMillis() div 1000;
end;

function TPspOidcClient.Fetch(const Method, Address, Body, Authorization: string; out Status: Int; out Answer: string): Boolean;
var
  Client: THttpClient;
  Headers: TList<string>;
  Response: THttpClientResponse;
begin
  Result := False;
  Status := 0;
  Answer := '';
  try
    Client := THttpClient.Create();
    { un rimando non si segue: gli indirizzi sono quelli che il fornitore dichiara }
    Client.MaxRedirects := 0;
    Client.ConnectTimeoutMs := PspOidcConnectMs;
    Client.ReadTimeoutMs := PspOidcReadMs;
    if FTrustCaFile <> '' then
      Client.TrustCaFile := FTrustCaFile;
    Headers := TList<string>.Create();
    Headers.Add('Accept: application/json');
    if Body <> '' then
      Headers.Add('Content-Type: application/x-www-form-urlencoded');
    if Authorization <> '' then
      Headers.Add('Authorization: ' + Authorization);
    Response := Client.Request(Method, Address, Headers, Body);
    if Response <> nil then
    begin
      Status := Response.Status;
      Answer := Response.Body;
      Result := True;
    end;
  except
    on Problem: Exception do
    begin
      Result := False;
      Answer := Problem.Message;
    end;
  end;
end;

procedure TPspOidcClient.NeedAddress(const Address, What: string);
begin
  if StartsWith(Address, 'https://') then
    Exit;
  if FAllowHttp and StartsWith(Address, 'http://') then
    Exit;
  raise EPspOidc.Create('OpenID: ' + What + ' non è un indirizzo https («' + Short(Address) + '»)');
end;

{ Una risposta JSON del fornitore; What la nomina nei messaggi. Uno stato diverso da 200 è un
  errore, col motivo che il fornitore dà («error», «error_description») ma non il resto. }
function TPspOidcClient.AnswerOf(const Method, Address, Body, Authorization, What: string): TJSONObject;
var
  Status: Int;
  Answer, Reason: string;
  Document: TJSONData;
begin
  NeedAddress(Address, What);
  if not Fetch(Method, Address, Body, Authorization, Status, Answer) then
  begin
    if Answer <> '' then
      Answer := ' (' + Short(Answer) + ')';
    raise EPspOidc.Create('OpenID: ' + What + ': nessuna risposta dal fornitore' + Answer);
  end;
  if Length(Answer) > PspOidcMaxAnswer then
    raise EPspOidc.Create('OpenID: ' + What + ': risposta troppo lunga');
  Document := nil;
  try
    Document := GetJSON(Answer);
  except
    on Problem: Exception do
      Document := nil;
  end;
  if (Document <> nil) and (Document.JSONType <> jtObject) then
    Document := nil;
  if Status <> 200 then
  begin
    Reason := '';
    if Document <> nil then
      Reason := Trim(TextOf(TJSONObject(Document), 'error') + ' ' + TextOf(TJSONObject(Document), 'error_description'));
    if Reason <> '' then
      Reason := ' (' + Short(Reason) + ')';
    raise EPspOidc.Create('OpenID: ' + What + ': il fornitore ha risposto ' + IntToStr(Status) + Reason);
  end;
  if Document = nil then
    raise EPspOidc.Create('OpenID: ' + What + ': la risposta non è un oggetto JSON');
  Result := TJSONObject(Document);
end;

{ Il documento in cui il fornitore dichiara i suoi indirizzi (OpenID Connect Discovery 1.0). }
procedure TPspOidcClient.LoadDocument;
var
  Fresh: Boolean;
  Base, Authorization, Token, Keys: string;
  Whole: TJSONObject;
  Methods: TJSONData;
  Index: Int;
  InBody, Basic: Boolean;
begin
  FLock.Lock();
  try
    Fresh := (FDocumentAt > 0) and (ClockSeconds() - FDocumentAt < PspOidcDocumentSeconds);
  finally
    FLock.Unlock();
  end;
  if Fresh then
    Exit;
  Base := FIssuer;
  while (Base <> '') and (Base[Length(Base) - 1] = 47) do
    Base := Copy(Base, 0, Length(Base) - 1);
  Whole := AnswerOf('GET', Base + '/.well-known/openid-configuration', '', '', 'documento del fornitore');
  { il documento deve parlare del fornitore che abbiamo chiesto, non di un altro }
  if TextOf(Whole, 'issuer') <> FIssuer then
    raise EPspOidc.Create('OpenID: il documento del fornitore dichiara l''emittente «' + Short(TextOf(Whole, 'issuer'))
      + '», atteso «' + FIssuer + '»');
  Authorization := TextOf(Whole, 'authorization_endpoint');
  Token := TextOf(Whole, 'token_endpoint');
  Keys := TextOf(Whole, 'jwks_uri');
  NeedAddress(Authorization, 'authorization_endpoint');
  NeedAddress(Token, 'token_endpoint');
  NeedAddress(Keys, 'jwks_uri');
  { come dare il segreto: nell'intestazione (ciò che la norma vuole da tutti) a meno che il
    fornitore dichiari di accettarlo solo nel corpo }
  InBody := False;
  Basic := False;
  Methods := Whole.Find('token_endpoint_auth_methods_supported');
  if (Methods <> nil) and (Methods.JSONType = jtArray) then
    for Index := 0 to Methods.Count - 1 do
      if TJSONArray(Methods).Items[Index].JSONType = jtString then
      begin
        if TJSONArray(Methods).Items[Index].AsString = 'client_secret_basic' then
          Basic := True;
        if TJSONArray(Methods).Items[Index].AsString = 'client_secret_post' then
          InBody := True;
      end;
  FLock.Lock();
  try
    FAuthorizationEndpoint := Authorization;
    FTokenEndpoint := Token;
    if FKeysUri <> Keys then
    begin
      FKeysUri := Keys;
      FKeys := '';
      FKeysAt := 0;
    end;
    FSecretInBody := InBody and not Basic;
    FDocumentAt := ClockSeconds();
  finally
    FLock.Unlock();
  end;
end;

{ Le chiavi pubbliche del fornitore (JWK Set, RFC 7517). Force: rileggerle anche se ci sono,
  ma non più di una volta al minuto (un token con un «kid» inventato non deve far partire una
  richiesta ogni volta). }
procedure TPspOidcClient.LoadKeys(Force: Boolean);
var
  Address: string;
  Have: Boolean;
  Whole: TJSONObject;
  Found: TJSONData;
begin
  LoadDocument();
  FLock.Lock();
  try
    Address := FKeysUri;
    Have := FKeys <> '';
    if Have and Force and (ClockSeconds() - FKeysAt < PspOidcKeysRetrySeconds) then
      Force := False;
  finally
    FLock.Unlock();
  end;
  if Have and not Force then
    Exit;
  Whole := AnswerOf('GET', Address, '', '', 'chiavi del fornitore');
  Found := Whole.Find('keys');
  if (Found = nil) or (Found.JSONType <> jtArray) then
    raise EPspOidc.Create('OpenID: chiavi del fornitore: manca la lista «keys»');
  FLock.Lock();
  try
    FKeys := Found.AsJSON();
    FKeysAt := ClockSeconds();
  finally
    FLock.Unlock();
  end;
end;

{ La chiave RSA per firmare con quel nome; senza nome vale solo se il fornitore ne ha una sola. }
function TPspOidcClient.KeyOf(const KeyId: string; out Modulus, Exponent: string): Boolean;
var
  Text: string;
  Document: TJSONData;
  One: TJSONObject;
  Index, Candidates: Int;
begin
  Result := False;
  Modulus := '';
  Exponent := '';
  FLock.Lock();
  try
    Text := FKeys;
  finally
    FLock.Unlock();
  end;
  if Text = '' then
    Exit;
  Document := GetJSON(Text);
  Candidates := 0;
  for Index := 0 to Document.Count - 1 do
    if TJSONArray(Document).Items[Index].JSONType = jtObject then
    begin
      One := TJSONObject(TJSONArray(Document).Items[Index]);
      if (TextOf(One, 'kty') = 'RSA') and ((TextOf(One, 'use') = '') or (TextOf(One, 'use') = 'sig'))
        and ((KeyId = '') or (TextOf(One, 'kid') = KeyId)) then
      begin
        Candidates := Candidates + 1;
        if not (PspBase64UrlDecode(TextOf(One, 'n'), Modulus) and PspBase64UrlDecode(TextOf(One, 'e'), Exponent)) then
          Candidates := Candidates + 1000;
      end;
    end;
  Result := (Candidates = 1) and (Modulus <> '') and (Exponent <> '');
end;

function TPspOidcClient.AuthorizationUrl(const State, Nonce, Verifier: string): string;
var
  Address, Joiner: string;
begin
  if (State = '') or (Nonce = '') or (Length(Verifier) < 43) then
    raise EPspOidc.Create('OpenID: servono State, Nonce e un Verifier di almeno 43 caratteri');
  LoadDocument();
  FLock.Lock();
  try
    Address := FAuthorizationEndpoint;
  finally
    FLock.Unlock();
  end;
  if Pos('?', Address) >= 0 then
    Joiner := '&'
  else
    Joiner := '?';
  Result := Address + Joiner + 'response_type=code&client_id=' + PspOidcEncode(FClientId)
    + '&redirect_uri=' + PspOidcEncode(FRedirectUri) + '&scope=' + PspOidcEncode(FScope)
    + '&state=' + PspOidcEncode(State) + '&nonce=' + PspOidcEncode(Nonce)
    + '&code_challenge=' + PspPkceChallenge(Verifier) + '&code_challenge_method=S256';
end;

function TPspOidcClient.Redeem(const Code, Verifier, Nonce: string): TPspOidcClaims;
var
  Address, Body, Authorization, Token: string;
  InBody: Boolean;
  Whole: TJSONObject;
begin
  if Code = '' then
    raise EPspOidc.Create('OpenID: il fornitore non ha dato un codice');
  LoadDocument();
  FLock.Lock();
  try
    Address := FTokenEndpoint;
    InBody := FSecretInBody;
  finally
    FLock.Unlock();
  end;
  Body := 'grant_type=authorization_code&code=' + PspOidcEncode(Code) + '&redirect_uri=' + PspOidcEncode(FRedirectUri)
    + '&code_verifier=' + PspOidcEncode(Verifier);
  Authorization := '';
  if InBody or (FClientSecret = '') then
  begin
    Body := Body + '&client_id=' + PspOidcEncode(FClientId);
    if FClientSecret <> '' then
      Body := Body + '&client_secret=' + PspOidcEncode(FClientSecret);
  end
  else
    Authorization := 'Basic ' + Base64Encode(PspOidcEncode(FClientId) + ':' + PspOidcEncode(FClientSecret));
  Whole := AnswerOf('POST', Address, Body, Authorization, 'scambio del codice');
  Token := TextOf(Whole, 'id_token');
  if Token = '' then
    raise EPspOidc.Create('OpenID: scambio del codice: nella risposta manca «id_token»');
  Result := CheckIdToken(Token, Nonce);
end;

function TPspOidcClient.CheckIdToken(const Token, Nonce: string): TPspOidcClaims;
var
  Jwt: TPspJwt;
  Problem, Modulus, Exponent: string;
  Moment, Expires, Issued, NotBefore: Int64;
begin
  if not PspJwtRead(Token, Jwt, Problem) then
    raise EPspOidc.Create('OpenID: token d''identità: ' + Problem);
  { solo RS256: «none» e le firme col segreto condiviso (HS256) non si accettano mai }
  if Jwt.Algorithm <> 'RS256' then
    raise EPspOidc.Create('OpenID: token d''identità firmato con «' + Short(Jwt.Algorithm) + '»: si accetta solo RS256');
  LoadKeys(False);
  if not KeyOf(Jwt.KeyId, Modulus, Exponent) then
  begin
    { forse il fornitore ha cambiato chiavi }
    LoadKeys(True);
    if not KeyOf(Jwt.KeyId, Modulus, Exponent) then
      raise EPspOidc.Create('OpenID: token d''identità: il fornitore non ha una chiave «' + Short(Jwt.KeyId) + '»');
  end;
  if not PspJwtSignedRs256(Jwt, Modulus, Exponent) then
    raise EPspOidc.Create('OpenID: token d''identità: la firma non è del fornitore');
  if Jwt.Text('iss') <> FIssuer then
    raise EPspOidc.Create('OpenID: token d''identità di un altro emittente («' + Short(Jwt.Text('iss')) + '»)');
  if not Jwt.AudienceHas(FClientId) then
    raise EPspOidc.Create('OpenID: token d''identità non destinato a questo sito');
  if ((Jwt.AudienceCount() > 1) or (Jwt.Text('azp') <> '')) and (Jwt.Text('azp') <> FClientId) then
    raise EPspOidc.Create('OpenID: token d''identità chiesto da un altro («azp»)');
  Moment := ClockSeconds();
  if not Jwt.Number('exp', Expires) or (Moment >= Expires + FLeeway) then
    raise EPspOidc.Create('OpenID: token d''identità scaduto o senza scadenza');
  if not Jwt.Number('iat', Issued) or (Issued > Moment + FLeeway) then
    raise EPspOidc.Create('OpenID: token d''identità senza data o con una data futura');
  if Jwt.Number('nbf', NotBefore) and (NotBefore > Moment + FLeeway) then
    raise EPspOidc.Create('OpenID: token d''identità non ancora valido');
  if (Nonce = '') or (Jwt.Text('nonce') <> Nonce) then
    raise EPspOidc.Create('OpenID: token d''identità con un «nonce» che non è il nostro');
  if (Jwt.Text('sub') = '') or (Length(Jwt.Text('sub')) > 255) then
    raise EPspOidc.Create('OpenID: token d''identità senza soggetto');
  Result := TPspOidcClaims.Create();
  Result.Issuer := FIssuer;
  Result.Subject := Jwt.Text('sub');
  Result.Email := Jwt.Text('email');
  Result.EmailVerified := Jwt.Flag('email_verified');
  Result.Name := Jwt.Text('name');
end;

initialization
  { HTTPS lo fa OpenSSL 3 del sistema: qui si dice solo che è lui; la libreria si carica alla
    prima richiesta a un fornitore, non all'avvio (chi non usa OpenID non ne ha bisogno) }
  InstallOpenSSLProvider();

end.
