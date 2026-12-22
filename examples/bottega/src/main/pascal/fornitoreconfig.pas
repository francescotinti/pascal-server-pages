{ «Entra con un fornitore esterno» (OpenID Connect: Google, Microsoft, Keycloak…). Il sito va
  registrato presso il fornitore, che dà un identificativo e un segreto e vuole l'indirizzo di
  ritorno (quello pubblico del sito più /admin/ritorno). I tre valori arrivano dall'ambiente del
  programma, come il primo amministratore, mai dai sorgenti:

      BOTTEGA_OIDC_ISSUER   l'indirizzo del fornitore, com'è scritto nei suoi token
      BOTTEGA_OIDC_CLIENT   l'identificativo del sito presso di lui
      BOTTEGA_OIDC_SECRET   il segreto
      BOTTEGA_OIDC_NAME     il nome sul pulsante (se manca: il nome del server del fornitore)

  Senza il primo il pulsante non c'è e i due indirizzi rispondono 404; lo stesso senza
  --public-url, perché l'indirizzo di ritorno non si può scrivere. Il fornitore va chiamato in
  HTTPS: http:// è ammesso solo verso questa macchina (127.0.0.1, localhost), per le prove.

  Chi arriva da fuori deve essere già un utente della bottega (TAccesso.FindExternal lo cerca per
  indirizzo di posta verificato): qui non nasce nessuno. }
unit fornitoreconfig;

interface

uses
  pspoidc;

procedure LoadProviderFromEnvironment;
{ Il nome da scrivere sul pulsante; '' se l'ingresso da fuori non si può offrire. }
function ProviderOffered(const PublicUrl: string): string;
function ProviderLabel: string;
{ Il cliente, uno per processo (tiene da parte il documento e le chiavi del fornitore); nil se
  l'ingresso da fuori non si può offrire. }
function ProviderClient(const PublicUrl: string): TPspOidcClient;

implementation

uses
  SysUtils, psplock;

var
  StoredIssuer, StoredClient, StoredSecret, StoredLabel: string;
  SharedClient: TPspOidcClient = nil;
  ClientLock: TPspLock;

function StartsWith(const Text, Prefix: string): Boolean;
begin
  Result := Copy(Text, 0, Length(Prefix)) = Prefix;
end;

{ Vero se l'indirizzo è http:// verso questa macchina: il nome finisce lì (non 127.0.0.1.altrove.example). }
function LocalHttp(const Address: string): Boolean;
var
  Rest, After: string;
  Name: string;
begin
  Result := False;
  if not StartsWith(Address, 'http://') then
    Exit;
  Rest := Copy(Address, 7, Length(Address) - 7);
  Name := '';
  if StartsWith(Rest, '127.0.0.1') then
    Name := '127.0.0.1'
  else if StartsWith(Rest, 'localhost') then
    Name := 'localhost';
  if Name = '' then
    Exit;
  After := Copy(Rest, Length(Name), 1);
  Result := (After = '') or (After = ':') or (After = '/');
end;

{ Il nome del server in un indirizzo: ciò che sta fra «://» e la barra o i due punti dopo. }
function HostOf(const Address: string): string;
var
  Start, Position: Int;
begin
  Start := Pos('://', Address);
  if Start < 0 then
    Exit(Address);
  Start := Start + 3;
  Position := Start;
  while (Position < Length(Address)) and (Address[Position] <> Ord('/')) and (Address[Position] <> Ord(':')) do
    Position := Position + 1;
  Result := Copy(Address, Start, Position - Start);
end;

procedure LoadProviderFromEnvironment;
begin
  ClientLock := TPspLock.Create();
  StoredIssuer := Trim(GetEnvironmentVariable('BOTTEGA_OIDC_ISSUER'));
  StoredClient := Trim(GetEnvironmentVariable('BOTTEGA_OIDC_CLIENT'));
  StoredSecret := GetEnvironmentVariable('BOTTEGA_OIDC_SECRET');
  StoredLabel := Trim(GetEnvironmentVariable('BOTTEGA_OIDC_NAME'));
  if StoredIssuer = '' then
    Exit;
  if (StoredClient = '') or (StoredSecret = '') then
    raise Exception.Create('BOTTEGA_OIDC_ISSUER: servono anche BOTTEGA_OIDC_CLIENT e BOTTEGA_OIDC_SECRET');
  if not StartsWith(StoredIssuer, 'https://') and not LocalHttp(StoredIssuer) then
    raise Exception.Create('BOTTEGA_OIDC_ISSUER: un indirizzo https:// (http:// solo verso 127.0.0.1 o localhost)');
  if StoredLabel = '' then
    StoredLabel := HostOf(StoredIssuer);
end;

function ProviderLabel: string;
begin
  Result := StoredLabel;
end;

function ProviderOffered(const PublicUrl: string): string;
begin
  if (StoredIssuer = '') or (PublicUrl = '') then
    Result := ''
  else
    Result := StoredLabel;
end;

function ProviderClient(const PublicUrl: string): TPspOidcClient;
var
  Base: string;
begin
  Result := nil;
  if ProviderOffered(PublicUrl) = '' then
    Exit;
  ClientLock.Lock();
  try
    if SharedClient = nil then
    begin
      Base := PublicUrl;
      if Copy(Base, Length(Base) - 1, 1) = '/' then
        Base := Copy(Base, 0, Length(Base) - 1);
      SharedClient := TPspOidcClient.Create(StoredIssuer, StoredClient, StoredSecret, Base + '/admin/ritorno');
      SharedClient.AllowHttp := LocalHttp(StoredIssuer);
    end;
    Result := SharedClient;
  finally
    ClientLock.Unlock();
  end;
end;

end.
