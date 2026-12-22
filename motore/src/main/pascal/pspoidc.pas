{ OpenID Connect come cliente («entra con un fornitore esterno»: Google, Microsoft, Keycloak…),
  col giro «authorization code» e PKCE (OpenID Connect Core 1.0, RFC 6749, RFC 7636):

    1. il sito manda il browser dal fornitore (AuthorizationUrl), con tre valori casuali che
       conserva nella sessione: State (per riconoscere la risposta), Nonce (finirà dentro il
       token) e Verifier (di cui il fornitore vede solo l'impronta);
    2. il fornitore, riconosciuto l'utente, rimanda il browser al sito con un codice;
    3. il sito, da server a server, cambia il codice con un token d'identità (Redeem): un JWT
       firmato dal fornitore che dice chi è l'utente.

  Il lavoro è della libreria authdb (authdb.oidc: TOidcClient, dove metodi e proprietà sono
  descritti); qui ci sono i nomi del motore e i messaggi in italiano. Del token si controlla
  tutto ciò che la norma chiede: firma RS256 con le chiavi pubblicate dal fornitore, emittente,
  destinatario, scadenza, nonce. Chi è l'utente del sito lo decide il sito
  (TPspAuth.FindExternal); qui si sa solo che cosa afferma il fornitore.

  Le richieste al fornitore vanno in HTTPS col certificato controllato (OpenSSL 3 del sistema,
  caricato alla prima richiesta); «http://» è ammesso solo con AllowHttp, per le prove. Un
  oggetto vale per tutte le richieste del sito: tiene da parte il documento del fornitore
  (un'ora) e le sue chiavi (rilette quando arriva un token firmato con una chiave nuova, al più
  una volta al minuto). }
unit pspoidc;

interface

uses
  SysUtils, authdb.jwt, authdb.oidc, pspjwt;

const
  PspOidcDocumentSeconds = OidcDocumentSeconds;
  PspOidcKeysRetrySeconds = OidcKeysRetrySeconds;
  { una risposta del fornitore più lunga non si legge }
  PspOidcMaxAnswer = OidcMaxAnswer;
  PspOidcConnectMs = OidcConnectMs;
  PspOidcReadMs = OidcReadMs;

type
  { Qualcosa non è andato col fornitore o col suo token: il messaggio è per il registro del
    sito, non per chi sta entrando. Coi campi della libreria (Fault, Request, Detail…). }
  EPspOidc = EOidc;

  { Che cosa afferma il fornitore su chi è entrato: Issuer, Subject (la chiave dell'utente
    presso quel fornitore: non cambia mai), Email (vale solo se EmailVerified), Name. }
  TPspOidcClaims = TOidcClaims;

  { Il cliente della libreria, coi messaggi d'errore in italiano. Si crea con
    Create(Issuer, ClientId, ClientSecret, RedirectUri): l'indirizzo del fornitore com'è scritto
    nei suoi token, identificativo e segreto che il fornitore ha dato al sito, l'indirizzo del
    sito a cui il fornitore rimanda (uguale a quello registrato presso di lui). }
  TPspOidcClient = class(TOidcClient)
  protected
    function ErrorText(Fault: TOidcFault; Request: TOidcRequest; const Name, Detail: string; Status: Int;
      JwtProblem: TJwtProblem): string; override;
  end;

{ L'impronta del Verifier che si manda al fornitore (PKCE, metodo S256). }
function PspPkceChallenge(const Verifier: string): string;
{ Un testo dentro un indirizzo: tutto ciò che non è lettera, cifra, «-», «.», «_», «~» diventa %XX. }
function PspOidcEncode(const Text: string): string;
{ Il testo italiano di un errore della libreria, dalle sue parti. }
function PspOidcText(Fault: TOidcFault; Request: TOidcRequest; const Name, Detail: string; Status: Int;
  JwtProblem: TJwtProblem): string;

implementation

function PspPkceChallenge(const Verifier: string): string;
begin
  Result := OidcPkceChallenge(Verifier);
end;

function PspOidcEncode(const Text: string): string;
begin
  Result := OidcEncode(Text);
end;

function PspOidcText(Fault: TOidcFault; Request: TOidcRequest; const Name, Detail: string; Status: Int;
  JwtProblem: TJwtProblem): string;
var
  What, Extra: string;
begin
  case Request of
    orDocument: What := 'documento del fornitore';
    orKeys: What := 'chiavi del fornitore';
    orExchange: What := 'scambio del codice';
  else
    What := Name;
  end;
  Extra := '';
  if Detail <> '' then
    Extra := ' (' + Detail + ')';
  case Fault of
    ofUsageClient: Result := 'OpenID: servono l''indirizzo del fornitore, l''identificativo del sito e l''indirizzo di ritorno';
    ofUsageStart: Result := 'OpenID: servono State, Nonce e un Verifier di almeno 43 caratteri';
    ofNotHttps: Result := 'OpenID: ' + What + ' non è un indirizzo https («' + Detail + '»)';
    ofNoAnswer: Result := 'OpenID: ' + What + ': nessuna risposta dal fornitore' + Extra;
    ofAnswerTooLong: Result := 'OpenID: ' + What + ': risposta troppo lunga';
    ofStatus: Result := 'OpenID: ' + What + ': il fornitore ha risposto ' + IntToStr(Status) + Extra;
    ofNotJson: Result := 'OpenID: ' + What + ': la risposta non è un oggetto JSON';
    ofWrongIssuer: Result := 'OpenID: il documento del fornitore dichiara l''emittente «' + Detail + '», atteso «' + Name + '»';
    ofNoKeyList: Result := 'OpenID: chiavi del fornitore: manca la lista «keys»';
    ofNoCode: Result := 'OpenID: il fornitore non ha dato un codice';
    ofNoIdToken: Result := 'OpenID: scambio del codice: nella risposta manca «id_token»';
    ofTokenUnreadable: Result := 'OpenID: token d''identità: ' + PspJwtProblemText(JwtProblem);
    ofAlgorithm: Result := 'OpenID: token d''identità firmato con «' + Detail + '»: si accetta solo RS256';
    ofUnknownKey: Result := 'OpenID: token d''identità: il fornitore non ha una chiave «' + Detail + '»';
    ofSignature: Result := 'OpenID: token d''identità: la firma non è del fornitore';
    ofIssuer: Result := 'OpenID: token d''identità di un altro emittente («' + Detail + '»)';
    ofAudience: Result := 'OpenID: token d''identità non destinato a questo sito';
    ofAuthorizedParty: Result := 'OpenID: token d''identità chiesto da un altro («azp»)';
    ofExpired: Result := 'OpenID: token d''identità scaduto o senza scadenza';
    ofIssuedAt: Result := 'OpenID: token d''identità senza data o con una data futura';
    ofNotYetValid: Result := 'OpenID: token d''identità non ancora valido';
    ofNonce: Result := 'OpenID: token d''identità con un «nonce» che non è il nostro';
  else
    Result := 'OpenID: token d''identità senza soggetto';
  end;
end;

function TPspOidcClient.ErrorText(Fault: TOidcFault; Request: TOidcRequest; const Name, Detail: string; Status: Int;
  JwtProblem: TJwtProblem): string;
begin
  Result := PspOidcText(Fault, Request, Name, Detail, Status, JwtProblem);
end;

end.
