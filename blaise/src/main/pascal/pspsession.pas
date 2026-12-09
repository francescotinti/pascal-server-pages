{ I depositi in memoria della versione Blaise: le sessioni dei visitatori (con il token dei
  moduli) e i valori di Application, condivisi fra tutte le richieste. Stesse regole e stessi
  messaggi della versione per Free Pascal (src/pspengine.pas).

  I depositi tengono testi. Un intero, un reale o un booleano è salvato con un prefisso (#1 e una
  lettera) e torna alla pagina col suo tipo: PspEncodeStored e PspDecodeStored. }
unit pspsession;

interface

uses
  SysUtils, StrUtils, Generics.Collections, DateUtils, psplock, Security.Crypto, pspscript, psppassword;

const
  PspSessionCookie = 'PSPSESSIONID';
  { Cookie del token dei moduli per chi non ha una sessione. }
  PspCsrfCookie = 'PSPCSRF';

type
  TPspSessionData = class
  public
    Values: TOrderedDictionary<string, string>;
    LastUsedMs: Int64;
    Bytes: Int;
    Csrf: string;
    { 0 = quella del deposito }
    TimeoutSecs: Int;
    constructor Create;
  end;

  TPspSessionStore = class
  private
    FItems: TOrderedDictionary<string, TPspSessionData>;
    FLock: TPspLock;
    FLastPurgeMs: Int64;
    FCsrfSecret: string;
    function NowMs: Int64;
    function IsExpired(Data: TPspSessionData): Boolean;
    procedure Purge(Force: Boolean);
    { Sotto blocco. Dà la sessione, creandola (con un identificativo nuovo) se manca. }
    function Need(var Id: string): TPspSessionData;
    function Find(const Id: string): TPspSessionData;
  public
    TimeoutSecs: Int;
    MaxSessions: Int;
    MaxSessionBytes: Int;
    { Per i test: se diverso da zero è l'ora, in millisecondi. }
    ClockOverride: Int64;
    constructor Create;
    function Count: Int;
    { Vero se l'identificativo esiste e non è scaduto; ne rinnova la scadenza. }
    function Touch(const Id: string): Boolean;
    function Get(const Id, Name: string): string;
    { Con Id vuoto crea la sessione e ne dà l'identificativo. }
    procedure Put(var Id: string; const Name, Value: string);
    procedure Abandon(const Id: string);
    { Stessi dati sotto un identificativo nuovo; il vecchio smette di valere. }
    procedure Regenerate(var Id: string);
    function GetTimeoutMinutes(const Id: string): Int;
    procedure SetTimeoutMinutes(var Id: string; Minutes: Int);
    { Il token dei moduli della sessione; crea sessione e token se mancano. }
    function CsrfToken(var Id: string): string;
    function CheckCsrf(const Id, Value: string): Boolean;
    { Il token per chi non ha una sessione: la firma, con un segreto del processo, del valore
      casuale che il visitatore porta nel cookie PSPCSRF. Non occupa memoria sul server. }
    function CookieToken(const Seed: string): string;
    function CheckCookieToken(const Seed, Value: string): Boolean;
  end;

  TPspApplicationStore = class
  private
    FValues: TOrderedDictionary<string, string>;
    FLock: TPspLock;
    FUserLock: TPspLock;
    FBytes: Int;
  public
    MaxBytes: Int;
    constructor Create;
    function Get(const Name: string): string;
    procedure Put(const Name, Value: string);
    { Application.Lock e Unlock. Non rientrante: chi chiama tiene il conto (vedi il motore).
      Chi aspetta ferma il suo thread finché la pagina che lo tiene non lo rilascia. }
    procedure UserLock;
    procedure UserUnlock;
  end;

{ Identificativo casuale: 128 bit dal sistema, 32 cifre esadecimali minuscole. }
function PspNewSessionId: string;
{ Vero per 32 cifre esadecimali minuscole. }
function PspValidSeed(const Text: string): Boolean;
function PspEncodeStored(const Value: TPspValue): string;
function PspDecodeStored(const Stored: string): TPspValue;

implementation

function PspNewSessionId: string;
begin
  Result := Copy(PspRandomToken(), 0, 32);
end;

function PspValidSeed(const Text: string): Boolean;
var
  Position, Code: Int;
begin
  Result := Length(Text) = 32;
  if Result then
    for Position := 0 to 31 do
    begin
      Code := Text[Position];
      if not (((Code >= 48) and (Code <= 57)) or ((Code >= 97) and (Code <= 102))) then
        Result := False;
    end;
end;

{ Confronto a tempo costante: il tempo non dice quanti caratteri iniziali coincidono. }
function SameSecret(const Expected, Value: string): Boolean;
var
  Position, Difference: Int;
begin
  Result := False;
  if (Expected = '') or (Length(Expected) <> Length(Value)) then
    Exit;
  Difference := 0;
  for Position := 0 to Length(Expected) - 1 do
    Difference := Difference or (Expected[Position] xor Value[Position]);
  Result := Difference = 0;
end;

function PspEncodeStored(const Value: TPspValue): string;
begin
  case Value.Kind of
    vkBoolean:
      if Value.IntValue <> 0 then
        Result := Chr(1) + 'b1'
      else
        Result := Chr(1) + 'b0';
    vkInteger: Result := Chr(1) + 'i' + IntToStr(Value.IntValue);
    vkFloat: Result := Chr(1) + 'f' + PspFloatText(Value.FloatValue);
    vkString:
      if (Value.Text <> '') and (Value.Text[0] = 1) then
        Result := Chr(1) + 's' + Value.Text
      else
        Result := Value.Text;
  else
    raise Exception.Create('si possono conservare solo testi, numeri e booleani');
  end;
end;

function PspDecodeStored(const Stored: string): TPspValue;
var
  Body: string;
  Whole: Int64;
  Real: Float64;
begin
  if (Length(Stored) < 2) or (Stored[0] <> 1) then
    Exit(PspText(Stored));
  Body := Copy(Stored, 2, Length(Stored) - 2);
  case Stored[1] of
    98: Result := PspBoolean(Body = '1');
    105:
      begin
        if not PspParseInteger(Body, Whole) then
          Whole := 0;
        Result := PspInteger(Whole);
      end;
    102:
      begin
        if not PspParseFloat(Body, Real) then
          Real := 0.0;
        Result := PspFloat(Real);
      end;
    115: Result := PspText(Body);
  else
    Result := PspText(Stored);
  end;
end;

{ ------------------------------------------------------------------ sessioni }

constructor TPspSessionData.Create;
begin
  inherited Create();
  Values := TOrderedDictionary<string, string>.Create();
  LastUsedMs := 0;
  Bytes := 0;
  Csrf := '';
  TimeoutSecs := 0;
end;

constructor TPspSessionStore.Create;
begin
  inherited Create();
  FItems := TOrderedDictionary<string, TPspSessionData>.Create();
  FLock := TPspLock.Create();
  { vale finché vive il processo: dopo un riavvio i moduli aperti da chi non ha una sessione
    vanno ricaricati }
  FCsrfSecret := PspRandomToken();
  TimeoutSecs := 20 * 60;
  MaxSessions := 10000;
  MaxSessionBytes := 64 * 1024;
  ClockOverride := 0;
  FLastPurgeMs := 0;
end;

function TPspSessionStore.NowMs: Int64;
begin
  if ClockOverride <> 0 then
    Result := ClockOverride
  else
    Result := InstantNow().ToUnixMillis();
end;

function TPspSessionStore.IsExpired(Data: TPspSessionData): Boolean;
var
  Limit: Int64;
begin
  Limit := Data.TimeoutSecs;
  if Limit <= 0 then
    Limit := TimeoutSecs;
  Result := NowMs() - Data.LastUsedMs > Limit * 1000;
end;

function TPspSessionStore.Find(const Id: string): TPspSessionData;
begin
  Result := nil;
  if (Id = '') or not FItems.TryGetValue(Id, Result) then
    Result := nil;
end;

{ Chiamata sotto blocco. Al più una passata al minuto, a meno di Force. }
procedure TPspSessionStore.Purge(Force: Boolean);
var
  Index: Int;
  Expired: TList<String>;
begin
  if (not Force) and (NowMs() - FLastPurgeMs < 60000) then
    Exit;
  FLastPurgeMs := NowMs();
  Expired := TList<String>.Create();
  for Index := 0 to FItems.Count - 1 do
    if IsExpired(FItems.Values[Index]) then
      Expired.Add(FItems.Keys[Index]);
  for Index := 0 to Expired.Count - 1 do
    FItems.Remove(Expired[Index]);
end;

function TPspSessionStore.Need(var Id: string): TPspSessionData;
begin
  Result := Find(Id);
  if Result <> nil then
    Exit;
  Purge(False);
  { Al tetto si tolgono le scadute; le sessioni vive non si scartano mai: chi inonda il server
    non deve poter disconnettere gli altri. }
  if (MaxSessions > 0) and (FItems.Count >= MaxSessions) then
  begin
    { al più una passata forzata al secondo: sotto inondazione il rifiuto deve costare poco }
    if NowMs() - FLastPurgeMs >= 1000 then
      Purge(True);
    if FItems.Count >= MaxSessions then
      raise Exception.Create('troppe sessioni aperte');
  end;
  Id := PspNewSessionId();
  Result := TPspSessionData.Create();
  Result.LastUsedMs := NowMs();
  FItems.Add(Id, Result);
end;

function TPspSessionStore.Count: Int;
begin
  FLock.Lock();
  try
    Result := FItems.Count;
  finally
    FLock.Unlock();
  end;
end;

function TPspSessionStore.Touch(const Id: string): Boolean;
var
  Data: TPspSessionData;
begin
  Result := False;
  if Id = '' then
    Exit;
  FLock.Lock();
  try
    Data := Find(Id);
    if Data <> nil then
    begin
      if IsExpired(Data) then
        FItems.Remove(Id)
      else
      begin
        Data.LastUsedMs := NowMs();
        Result := True;
      end;
    end;
  finally
    FLock.Unlock();
  end;
end;

function TPspSessionStore.Get(const Id, Name: string): string;
var
  Data: TPspSessionData;
begin
  Result := '';
  if Id = '' then
    Exit;
  FLock.Lock();
  try
    Data := Find(Id);
    if (Data = nil) or not Data.Values.TryGetValue(Name, Result) then
      Result := '';
  finally
    FLock.Unlock();
  end;
end;

procedure TPspSessionStore.Put(var Id: string; const Name, Value: string);
var
  Data: TPspSessionData;
  Old: string;
  NewBytes: Int;
  Had: Boolean;
begin
  if Pos('=', Name) >= 0 then
    raise Exception.Create('Session: nome non valido');
  FLock.Lock();
  try
    Data := Need(Id);
    Old := '';
    Had := Data.Values.TryGetValue(Name, Old);
    NewBytes := Data.Bytes + Length(Name) + Length(Value) + 1;
    if Had then
      NewBytes := NewBytes - (Length(Name) + Length(Old) + 1);
    if (MaxSessionBytes > 0) and (NewBytes > MaxSessionBytes) then
      raise Exception.Create('Session: troppi dati in sessione');
    if Had then
      Data.Values.Remove(Name);
    Data.Bytes := NewBytes;
    Data.Values.Add(Name, Value);
  finally
    FLock.Unlock();
  end;
end;

procedure TPspSessionStore.Abandon(const Id: string);
begin
  if Id = '' then
    Exit;
  FLock.Lock();
  try
    if FItems.ContainsKey(Id) then
      FItems.Remove(Id);
  finally
    FLock.Unlock();
  end;
end;

procedure TPspSessionStore.Regenerate(var Id: string);
var
  Data: TPspSessionData;
begin
  if Id = '' then
    Exit;
  FLock.Lock();
  try
    Data := Find(Id);
    if Data <> nil then
    begin
      { gli stessi dati cambiano chiave: nessuno li tiene con il vecchio identificativo }
      FItems.Remove(Id);
      Id := PspNewSessionId();
      FItems.Add(Id, Data);
    end;
  finally
    FLock.Unlock();
  end;
end;

function TPspSessionStore.GetTimeoutMinutes(const Id: string): Int;
var
  Data: TPspSessionData;
begin
  FLock.Lock();
  try
    Result := TimeoutSecs div 60;
    Data := Find(Id);
    if (Data <> nil) and (Data.TimeoutSecs > 0) then
      Result := Data.TimeoutSecs div 60;
  finally
    FLock.Unlock();
  end;
end;

procedure TPspSessionStore.SetTimeoutMinutes(var Id: string; Minutes: Int);
begin
  { al più un giorno: una sessione non deve poter restare in memoria a tempo indeterminato }
  if (Minutes < 1) or (Minutes > 24 * 60) then
    raise Exception.Create('Session.Timeout: ammessi da 1 a 1440 minuti');
  FLock.Lock();
  try
    Need(Id).TimeoutSecs := Minutes * 60;
  finally
    FLock.Unlock();
  end;
end;

function TPspSessionStore.CsrfToken(var Id: string): string;
var
  Data: TPspSessionData;
begin
  FLock.Lock();
  try
    Data := Need(Id);
    if Data.Csrf = '' then
      Data.Csrf := PspNewSessionId();
    Result := Data.Csrf;
  finally
    FLock.Unlock();
  end;
end;

function TPspSessionStore.CheckCsrf(const Id, Value: string): Boolean;
var
  Data: TPspSessionData;
  Expected: string;
begin
  Result := False;
  if (Id = '') or (Value = '') then
    Exit;
  Expected := '';
  FLock.Lock();
  try
    Data := Find(Id);
    if Data <> nil then
      Expected := Data.Csrf;
  finally
    FLock.Unlock();
  end;
  Result := SameSecret(Expected, Value);
end;

function TPspSessionStore.CookieToken(const Seed: string): string;
begin
  { 40 cifre, come l'HMAC-SHA1 dell'altra versione: i due token non devono coincidere (ogni
    processo ha il suo segreto), solo avere la stessa forma }
  Result := Copy(HmacSha256Hex(FCsrfSecret, Seed), 0, 40);
end;

function TPspSessionStore.CheckCookieToken(const Seed, Value: string): Boolean;
begin
  Result := PspValidSeed(Seed) and SameSecret(CookieToken(Seed), Value);
end;

{ ------------------------------------------------------------------ Application }

constructor TPspApplicationStore.Create;
begin
  inherited Create();
  FValues := TOrderedDictionary<string, string>.Create();
  FLock := TPspLock.Create();
  FUserLock := TPspLock.Create();
  FBytes := 0;
  MaxBytes := 1024 * 1024;
end;

function TPspApplicationStore.Get(const Name: string): string;
begin
  FLock.Lock();
  try
    Result := '';
    if not FValues.TryGetValue(Name, Result) then
      Result := '';
  finally
    FLock.Unlock();
  end;
end;

procedure TPspApplicationStore.Put(const Name, Value: string);
var
  Old: string;
  NewBytes: Int;
  Had: Boolean;
begin
  if (Name = '') or (Pos('=', Name) >= 0) then
    raise Exception.Create('Application: nome non valido');
  FLock.Lock();
  try
    Old := '';
    Had := FValues.TryGetValue(Name, Old);
    NewBytes := FBytes + Length(Name) + Length(Value) + 1;
    if Had then
      NewBytes := NewBytes - (Length(Name) + Length(Old) + 1);
    if (MaxBytes > 0) and (NewBytes > MaxBytes) then
      raise Exception.Create('Application: troppi dati');
    FBytes := NewBytes;
    if Had then
      FValues.Remove(Name);
    FValues.Add(Name, Value);
  finally
    FLock.Unlock();
  end;
end;

procedure TPspApplicationStore.UserLock;
begin
  FUserLock.Lock();
end;

procedure TPspApplicationStore.UserUnlock;
begin
  FUserLock.Unlock();
end;

end.
