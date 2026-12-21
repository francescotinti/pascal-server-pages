{ I depositi in memoria della versione Blaise: le sessioni dei visitatori (con il token dei
  moduli) e i valori di Application, condivisi fra tutte le richieste. Stesse regole e stessi
  messaggi della versione per Free Pascal (src/pspengine.pas).

  I depositi tengono testi. Un intero, un reale o un booleano è salvato con un prefisso (#1 e una
  lettera) e torna alla pagina col suo tipo: PspEncodeStored e PspDecodeStored. }
unit pspsession;

interface

uses
  SysUtils, StrUtils, Generics.Collections, DateUtils, psplock, Security.Crypto, pspscript, psppassword, psppaths;

const
  PspSessionCookie = 'PSPSESSIONID';
  { Cookie del token dei moduli per chi non ha una sessione. }
  PspCsrfCookie = 'PSPCSRF';
  { Il valore della sessione coi token monouso dei moduli, uno dopo l'altro (32 cifre ciascuno),
    e quanti se ne tengono: mostrato un modulo in più, il più vecchio non vale più. }
  PspOnceKey = 'psp.once';
  PspOnceKept = 16;
  { Con un deposito esterno, per quanto resta «già usato» un token monouso: quanto può vivere
    al più una copia vecchia della sessione che lo contiene ancora. }
  PspOnceClaimSeconds = 86400;

type
  TPspSessionData = class
  public
    Values: TOrderedDictionary<string, string>;
    LastUsedMs: Int64;
    Bytes: Int;
    Csrf: string;
    { 0 = quella del deposito }
    TimeoutSecs: Int;
    { Solo con un deposito esterno (Backend): ha modifiche non ancora scritte lì; quando è
      stata scritta l'ultima volta. }
    Dirty: Boolean;
    SavedMs: Int64;
    constructor Create;
  end;

  { Un deposito delle sessioni fuori dal processo (una base di dati, Redis): più programmi
    dietro lo stesso indirizzo vedono le stesse sessioni, e un riavvio non le perde. Il
    deposito in memoria resta davanti: all'inizio di una richiesta la sessione si rilegge da
    qui (Touch), alla fine si riscrive se è cambiata (Flush). Una sessione è un testo solo
    (cifre, lettere, spazi e a capo), scritto e letto intero: fra due programmi che la
    cambiano insieme vince l'ultimo che scrive; fa eccezione il token monouso dei moduli, che
    passa da Claim. }
  TPspSessionBackend = class
  public
    { Il testo della sessione, se c'è e non è scaduta. }
    function Load(const Id: string; NowSeconds: Int64; out Text: string): Boolean; virtual; abstract;
    procedure Save(const Id, Text: string; ExpiresAt: Int64); virtual; abstract;
    procedure Remove(const Id: string); virtual; abstract;
    { Toglie le scadute: quante. }
    function Purge(NowSeconds: Int64): Int; virtual; abstract;
    { Vero per il primo che chiede quella chiave, falso per tutti gli altri fino alla scadenza:
      un'operazione sola del deposito, così vale anche fra programmi diversi (Session.CheckOnce). }
    function Claim(const Key: string; ExpiresAt: Int64): Boolean; virtual; abstract;
  end;

  TPspSessionStore = class
  private
    FItems: TOrderedDictionary<string, TPspSessionData>;
    FLock: TPspLock;
    FLastPurgeMs: Int64;
    FCsrfSecret: string;
    FLastBackendPurgeMs: Int64;
    { Una sessione come testo per un deposito esterno, e ritorno (falso se il testo non è
      valido: la sessione vale come assente). }
    function EncodeData(Data: TPspSessionData): string;
    function DecodeData(const Text: string; Data: TPspSessionData): Boolean;
    function NowMs: Int64;
    function IsExpired(Data: TPspSessionData): Boolean;
    procedure Purge(Force: Boolean);
    { Sotto blocco. Dà la sessione, creandola (con un identificativo nuovo) se manca. }
    function Need(var Id: string): TPspSessionData;
    function Find(const Id: string): TPspSessionData;
    { Sotto blocco. Scrive un valore tenendo il conto dei byte della sessione. }
    procedure Replace(Data: TPspSessionData; const Name, Value: string);
  public
    TimeoutSecs: Int;
    MaxSessions: Int;
    MaxSessionBytes: Int;
    { Per i test: se diverso da zero è l'ora, in millisecondi. }
    ClockOverride: Int64;
    { nil = le sessioni stanno solo in memoria (e su file con SaveTo) }
    Backend: TPspSessionBackend;
    constructor Create;
    function Count: Int;
    { Vero se l'identificativo esiste e non è scaduto; ne rinnova la scadenza. }
    function Touch(const Id: string): Boolean;
    { A fine richiesta: con un deposito esterno scrive lì la sessione se è cambiata, o se la
      scadenza scritta sta invecchiando. Senza, non fa nulla. }
    procedure Flush(const Id: string);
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
    { Un token che vale per un invio solo (contro il doppio invio di un modulo): OnceToken ne
      dà uno nuovo, creando la sessione se manca; CheckOnce è vero la prima volta che lo
      riceve, anche fra due richieste insieme, e poi mai più. Sta fra i valori della sessione
      (PspOnceKey): si salva con lei. }
    function OnceToken(var Id: string): string;
    function CheckOnce(const Id, Value: string): Boolean;
    { Il token per chi non ha una sessione: la firma, con un segreto del processo, del valore
      casuale che il visitatore porta nel cookie PSPCSRF. Non occupa memoria sul server. }
    function CookieToken(const Seed: string): string;
    function CheckCookieToken(const Seed, Value: string): Boolean;
    { Sessioni su file, per sopravvivere al riavvio: lo stesso formato della versione per Free
      Pascal (un file scritto dall'una si rilegge con l'altra). Il salvataggio è atomico e il
      file è leggibile solo dal proprietario. LoadFrom dà quante sessioni ha adottato: quelle
      scadute, doppie od oltre i tetti si saltano; un file non valido solleva un'eccezione e
      non adotta nulla. }
    procedure SaveTo(const FileName: string);
    function LoadFrom(const FileName: string): Int;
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
    { un oggetto di una classe della pagina, già serializzato dall'interprete }
    vkSnapshot: Result := Chr(1) + 'o' + Value.Text;
  else
    raise Exception.Create('si possono conservare solo testi, numeri, booleani e oggetti delle classi della pagina');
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
    111:
      begin
        Result := PspNone();
        Result.Kind := vkSnapshot;
        Result.Text := Body;
      end;
  else
    Result := PspText(Stored);
  end;
end;

{ ------------------------------------------------------------------ sessioni }

function c_open(Path: Pointer; Flags: Int32; Mode: Int32): Int32; external name 'open';
function c_close(Fd: Int32): Int32; external name 'close';
function c_fsync(Fd: Int32): Int32; external name 'fsync';
function c_unlink(Path: Pointer): Int32; external name 'unlink';
function _FdWrite(Fd: Int32; Buf: Pointer; Count: Int): Int; external name '_FdWrite';
function _FsRename(const OldPath, NewPath: string): Int32; external name '_FsRename';

const
  { O_WRONLY or O_CREAT or O_TRUNC or O_NOFOLLOW }
  SessionFileFlags = 1 or 64 or 512 or 131072;
  { 600: il file contiene identificativi di sessione }
  SessionFileMode = 384;
  HexDigits = '0123456789abcdef';

constructor TPspSessionData.Create;
begin
  inherited Create();
  Values := TOrderedDictionary<string, string>.Create();
  LastUsedMs := 0;
  Bytes := 0;
  Csrf := '';
  TimeoutSecs := 0;
  Dirty := False;
  SavedMs := 0;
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
  FLastBackendPurgeMs := 0;
  Backend := nil;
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
  Result.Dirty := True;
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
  Data, Fresh: TPspSessionData;
  Text: string;
  KeepLocal: Boolean;
begin
  Result := False;
  if Id = '' then
    Exit;
  if Backend <> nil then
  begin
    if not PspValidSeed(Id) then
      Exit;
    { una copia con modifiche non ancora scritte vale più di ciò che sta nel deposito }
    FLock.Lock();
    try
      Data := Find(Id);
      KeepLocal := (Data <> nil) and Data.Dirty;
    finally
      FLock.Unlock();
    end;
    if not KeepLocal then
    begin
      { la lettura sta fuori dal blocco: non deve fermare le altre richieste }
      Text := '';
      Fresh := nil;
      if Backend.Load(Id, NowMs() div 1000, Text) then
      begin
        Fresh := TPspSessionData.Create();
        if not DecodeData(Text, Fresh) then
          Fresh := nil;
      end;
      FLock.Lock();
      try
        Data := Find(Id);
        if (Data = nil) or not Data.Dirty then
        begin
          if Data <> nil then
            FItems.Remove(Id);
          if Fresh <> nil then
          begin
            Purge(False);
            Fresh.LastUsedMs := NowMs();
            FItems.Add(Id, Fresh);
          end;
        end;
      finally
        FLock.Unlock();
      end;
    end;
  end;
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

procedure TPspSessionStore.Replace(Data: TPspSessionData; const Name, Value: string);
var
  Old: string;
  NewBytes: Int;
  Had: Boolean;
begin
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
  Data.Dirty := True;
end;

function TPspSessionStore.OnceToken(var Id: string): string;
var
  Data: TPspSessionData;
  Kept: string;
begin
  Result := PspNewSessionId();
  FLock.Lock();
  try
    Data := Need(Id);
    Kept := '';
    if not Data.Values.TryGetValue(PspOnceKey, Kept) then
      Kept := '';
    Kept := Kept + Result;
    if Length(Kept) > PspOnceKept * 32 then
      Kept := Copy(Kept, Length(Kept) - PspOnceKept * 32, PspOnceKept * 32);
    Replace(Data, PspOnceKey, Kept);
  finally
    FLock.Unlock();
  end;
end;

function TPspSessionStore.CheckOnce(const Id, Value: string): Boolean;
var
  Data: TPspSessionData;
  Kept: string;
  Start: Int;
begin
  Result := False;
  if (Id = '') or not PspValidSeed(Value) then
    Exit;
  FLock.Lock();
  try
    Data := Find(Id);
    Kept := '';
    if (Data <> nil) and Data.Values.TryGetValue(PspOnceKey, Kept) then
    begin
      Start := 0;
      while (not Result) and (Start + 32 <= Length(Kept)) do
      begin
        if Copy(Kept, Start, 32) = Value then
        begin
          { tolto sotto blocco: di due richieste insieme lo trova una sola }
          Replace(Data, PspOnceKey, Copy(Kept, 0, Start) + Copy(Kept, Start + 32, Length(Kept) - Start - 32));
          Result := True;
        end;
        Start := Start + 32;
      end;
    end;
  finally
    FLock.Unlock();
  end;
  { un altro programma può avere ancora la sua copia della sessione, col token dentro: fra
    tutti passa solo chi lo prenota per primo nel deposito comune }
  if Result and (Backend <> nil) then
    Result := Backend.Claim(Value, NowMs() div 1000 + PspOnceClaimSeconds);
end;

procedure TPspSessionStore.Put(var Id: string; const Name, Value: string);
var
  Data: TPspSessionData;
begin
  if Pos('=', Name) >= 0 then
    raise Exception.Create('Session: nome non valido');
  FLock.Lock();
  try
    Data := Need(Id);
    Replace(Data, Name, Value);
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
  if (Backend <> nil) and PspValidSeed(Id) then
    Backend.Remove(Id);
end;

procedure TPspSessionStore.Regenerate(var Id: string);
var
  Data: TPspSessionData;
  Old: string;
begin
  if Id = '' then
    Exit;
  Old := '';
  FLock.Lock();
  try
    Data := Find(Id);
    if Data <> nil then
    begin
      { gli stessi dati cambiano chiave: nessuno li tiene con il vecchio identificativo }
      Old := Id;
      FItems.Remove(Id);
      Id := PspNewSessionId();
      Data.Dirty := True;
      FItems.Add(Id, Data);
    end;
  finally
    FLock.Unlock();
  end;
  { nel deposito esterno il vecchio sparisce subito; il nuovo ci arriva a fine richiesta }
  if (Backend <> nil) and PspValidSeed(Old) then
    Backend.Remove(Old);
end;

procedure TPspSessionStore.Flush(const Id: string);
var
  Data: TPspSessionData;
  Text: string;
  ExpiresAt, Limit, Renew: Int64;
  Wanted, PurgeNow: Boolean;
begin
  if (Backend = nil) or (Id = '') then
    Exit;
  Wanted := False;
  PurgeNow := False;
  Text := '';
  ExpiresAt := 0;
  FLock.Lock();
  try
    Data := Find(Id);
    if Data <> nil then
    begin
      Limit := Data.TimeoutSecs;
      if Limit <= 0 then
        Limit := TimeoutSecs;
      { la scadenza scritta si rinfresca a un quarto della durata, al più ogni minuto: una
        sessione che legge soltanto non costa una scrittura a richiesta }
      Renew := Limit * 250;
      if Renew > 60000 then
        Renew := 60000;
      if Data.Dirty or (NowMs() - Data.SavedMs >= Renew) then
      begin
        Data.SavedMs := NowMs();
        Text := EncodeData(Data);
        ExpiresAt := NowMs() div 1000 + Limit;
        Data.Dirty := False;
        Wanted := True;
      end;
    end;
    if NowMs() - FLastBackendPurgeMs >= 60000 then
    begin
      FLastBackendPurgeMs := NowMs();
      PurgeNow := True;
    end;
  finally
    FLock.Unlock();
  end;
  if Wanted then
    try
      Backend.Save(Id, Text, ExpiresAt);
    except
      on E: Exception do
      begin
        { non scritta: resta da scrivere, e la prossima richiesta non la sostituisce }
        FLock.Lock();
        try
          Data := Find(Id);
          if Data <> nil then
            Data.Dirty := True;
        finally
          FLock.Unlock();
        end;
        raise;
      end;
    end;
  if PurgeNow then
    Backend.Purge(NowMs() div 1000);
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
var
  Data: TPspSessionData;
begin
  { al più un giorno: una sessione non deve poter restare in memoria a tempo indeterminato }
  if (Minutes < 1) or (Minutes > 24 * 60) then
    raise Exception.Create('Session.Timeout: ammessi da 1 a 1440 minuti');
  FLock.Lock();
  try
    Data := Need(Id);
    Data.TimeoutSecs := Minutes * 60;
    Data.Dirty := True;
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
    begin
      Data.Csrf := PspNewSessionId();
      Data.Dirty := True;
    end;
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


{ ---------- sessioni su file ----------

  Formato di testo, una sessione per blocco:
    PSPSESSIONS 1
    S <id> <ultimo uso, secondi Unix> <scadenza propria in secondi, 0 = del server> <csrf o -> <n>
    <nome in esadecimale> <valore in esadecimale, o ->        (n righe)
  Nomi e valori in esadecimale: nessun carattere può rompere il formato. }

function ToHex(const Text: string): string;
var
  Builder: TStringBuilder;
  Position, Code: Int;
begin
  if Text = '' then
    Exit('-');
  Builder := TStringBuilder.Create();
  for Position := 0 to Length(Text) - 1 do
  begin
    Code := Text[Position];
    Builder.Append(Copy(HexDigits, Code shr 4, 1));
    Builder.Append(Copy(HexDigits, Code and 15, 1));
  end;
  Result := Builder.ToString();
end;

function HexValue(Code: Int): Int;
begin
  if (Code >= 48) and (Code <= 57) then
    Result := Code - 48
  else if (Code >= 97) and (Code <= 102) then
    Result := Code - 87
  else if (Code >= 65) and (Code <= 70) then
    Result := Code - 55
  else
    Result := -1;
end;

function FromHex(const Text: string): string;
var
  Builder: TStringBuilder;
  Position, High, Low: Int;
begin
  if Text = '-' then
    Exit('');
  if (Text = '') or (Length(Text) mod 2 <> 0) then
    raise Exception.Create('esadecimale non valido');
  Builder := TStringBuilder.Create();
  Position := 0;
  while Position < Length(Text) do
  begin
    High := HexValue(Text[Position]);
    Low := HexValue(Text[Position + 1]);
    if (High < 0) or (Low < 0) then
      raise Exception.Create('esadecimale non valido');
    Builder.Append(Chr(High * 16 + Low));
    Position := Position + 2;
  end;
  Result := Builder.ToString();
end;

{ Le righe di un testo: chiuse da LF, con o senza CR; l'ultima può non essere chiusa. }
function LinesOf(const Text: string): TList<String>;
var
  Start, Position, Stop: Int;
begin
  Result := TList<String>.Create();
  Start := 0;
  for Position := 0 to Length(Text) - 1 do
    if Text[Position] = 10 then
    begin
      Stop := Position;
      if (Stop > Start) and (Text[Stop - 1] = 13) then
        Stop := Stop - 1;
      Result.Add(Copy(Text, Start, Stop - Start));
      Start := Position + 1;
    end;
  if Start < Length(Text) then
    Result.Add(Copy(Text, Start, Length(Text) - Start));
end;

{ I pezzi di una riga separati da uno spazio solo: due spazi di fila danno un pezzo vuoto. }
function PartsOf(const Line: string): TList<String>;
var
  Start, Position: Int;
begin
  Result := TList<String>.Create();
  Start := 0;
  for Position := 0 to Length(Line) - 1 do
    if Line[Position] = 32 then
    begin
      Result.Add(Copy(Line, Start, Position - Start));
      Start := Position + 1;
    end;
  Result.Add(Copy(Line, Start, Length(Line) - Start));
end;

{ Per un deposito esterno:
    PSPSESSION 1 <scritta, secondi Unix> <scadenza propria in secondi, 0 = del server> <csrf o -> <n>
    <nome in esadecimale> <valore in esadecimale, o ->        (n righe) }
function TPspSessionStore.EncodeData(Data: TPspSessionData): string;
var
  Builder: TStringBuilder;
  Csrf: string;
  Entry: Int;
begin
  Csrf := Data.Csrf;
  if Csrf = '' then
    Csrf := '-';
  Builder := TStringBuilder.Create();
  Builder.Append('PSPSESSION 1 ' + IntToStr(Data.SavedMs div 1000) + ' ' + IntToStr(Data.TimeoutSecs) + ' ' + Csrf + ' '
    + IntToStr(Data.Values.Count) + #10);
  for Entry := 0 to Data.Values.Count - 1 do
    Builder.Append(ToHex(Data.Values.Keys[Entry]) + ' ' + ToHex(Data.Values.Values[Entry]) + #10);
  Result := Builder.ToString();
end;

function TPspSessionStore.DecodeData(const Text: string; Data: TPspSessionData): Boolean;
var
  Lines, Parts: TList<String>;
  Saved, Timeout, Declared: Int64;
  Entry: Int;
  Name, Value: string;
begin
  Result := False;
  try
    Lines := LinesOf(Text);
    if Lines.Count = 0 then
      Exit;
    Parts := PartsOf(Lines[0]);
    if (Parts.Count <> 6) or (Parts[0] <> 'PSPSESSION') or (Parts[1] <> '1')
        or not PspParseInteger(Parts[2], Saved) or not PspParseInteger(Parts[3], Timeout)
        or not PspParseInteger(Parts[5], Declared) or (Saved < 0) or (Timeout < 0) or (Timeout > 86400)
        or ((Parts[4] <> '-') and not PspValidSeed(Parts[4])) or (Declared <> Lines.Count - 1) then
      Exit;
    Data.SavedMs := Saved * 1000;
    Data.TimeoutSecs := Int(Timeout);
    if Parts[4] <> '-' then
      Data.Csrf := Parts[4];
    for Entry := 1 to Lines.Count - 1 do
    begin
      Parts := PartsOf(Lines[Entry]);
      if Parts.Count <> 2 then
        Exit;
      Name := FromHex(Parts[0]);
      Value := FromHex(Parts[1]);
      if (Name = '') or Data.Values.ContainsKey(Name) then
        Exit;
      Data.Values.Add(Name, Value);
      Data.Bytes := Data.Bytes + Length(Name) + Length(Value) + 1;
    end;
    Result := True;
  except
    on E: Exception do
      Result := False;
  end;
end;

procedure TPspSessionStore.SaveTo(const FileName: string);
var
  Builder: TStringBuilder;
  Data: TPspSessionData;
  Text, Rest, Temporary, Csrf: string;
  Index, Entry, Written, Got: Int;
  Descriptor: Int32;
  Complete: Boolean;
begin
  Builder := TStringBuilder.Create();
  Builder.Append('PSPSESSIONS 1' + #10);
  FLock.Lock();
  try
    for Index := 0 to FItems.Count - 1 do
    begin
      Data := FItems.Values[Index];
      if IsExpired(Data) then
        Continue;
      Csrf := Data.Csrf;
      if Csrf = '' then
        Csrf := '-';
      Builder.Append('S ' + FItems.Keys[Index] + ' ' + IntToStr(Data.LastUsedMs div 1000) + ' ' + IntToStr(Data.TimeoutSecs)
        + ' ' + Csrf + ' ' + IntToStr(Data.Values.Count) + #10);
      for Entry := 0 to Data.Values.Count - 1 do
        Builder.Append(ToHex(Data.Values.Keys[Entry]) + ' ' + ToHex(Data.Values.Values[Entry]) + #10);
    end;
  finally
    FLock.Unlock();
  end;
  Text := Builder.ToString();
  Temporary := FileName + '.tmp';
  Descriptor := c_open(Pointer(Temporary), SessionFileFlags, SessionFileMode);
  if Descriptor < 0 then
    raise Exception.Create('sessioni: impossibile scrivere ' + Temporary);
  Complete := False;
  try
    Written := 0;
    Rest := Text;
    while Written < Length(Text) do
    begin
      Got := _FdWrite(Descriptor, Pointer(Rest), Length(Rest));
      if Got <= 0 then
        Break;
      Written := Written + Got;
      if Written < Length(Text) then
        Rest := Copy(Text, Written, Length(Text) - Written);
    end;
    Complete := Written = Length(Text);
    if Complete then
      c_fsync(Descriptor);
  finally
    c_close(Descriptor);
    if not Complete then
      c_unlink(Pointer(Temporary));
  end;
  if not Complete then
    raise Exception.Create('sessioni: scrittura incompleta di ' + Temporary);
  if _FsRename(Temporary, FileName) <> 0 then
    raise Exception.Create('sessioni: impossibile rinominare ' + Temporary);
end;

function TPspSessionStore.LoadFrom(const FileName: string): Int;
var
  Lines, Parts, Ids: TList<String>;
  Loaded: TList<TPspSessionData>;
  Data: TPspSessionData;
  Index, Entry, Count, Space: Int;
  Seconds, Timeout, Declared: Int64;
  Line, Name, Value: string;
begin
  Result := 0;
  Lines := LinesOf(PspReadFile(FileName));
  if (Lines.Count = 0) or (Lines[0] <> 'PSPSESSIONS 1') then
    raise Exception.Create('sessioni: intestazione non riconosciuta in ' + FileName);
  Loaded := TList<TPspSessionData>.Create();
  Ids := TList<String>.Create();
  Index := 1;
  while Index < Lines.Count do
  begin
    Parts := PartsOf(Lines[Index]);
    if (Parts.Count <> 6) or (Parts[0] <> 'S') or not PspValidSeed(Parts[1])
        or ((Parts[4] <> '-') and not PspValidSeed(Parts[4]))
        or not PspParseInteger(Parts[2], Seconds) or not PspParseInteger(Parts[3], Timeout)
        or not PspParseInteger(Parts[5], Declared) or (Timeout < 0) or (Timeout > 86400) then
      raise Exception.Create('sessioni: riga ' + IntToStr(Index + 1) + ' non valida in ' + FileName);
    if (Declared < 0) or (Index + Declared > Lines.Count - 1) then
      raise Exception.Create('sessioni: file troncato alla riga ' + IntToStr(Index + 1) + ' in ' + FileName);
    Count := Int(Declared);
    Data := TPspSessionData.Create();
    Data.LastUsedMs := Seconds * 1000;
    Data.TimeoutSecs := Int(Timeout);
    if Parts[4] <> '-' then
      Data.Csrf := Parts[4];
    for Entry := 1 to Count do
    begin
      Line := Lines[Index + Entry];
      Space := Pos(' ', Line);
      if Space < 0 then
        raise Exception.Create('sessioni: riga ' + IntToStr(Index + Entry + 1) + ' non valida in ' + FileName);
      try
        Name := FromHex(Copy(Line, 0, Space));
        Value := FromHex(Copy(Line, Space + 1, Length(Line) - Space - 1));
      except
        on Exception do
          raise Exception.Create('sessioni: riga ' + IntToStr(Index + Entry + 1) + ' non valida in ' + FileName);
      end;
      { un nome ripetuto: vale l'ultimo, come per una sessione scritta due volte }
      if Data.Values.ContainsKey(Name) then
      begin
        Data.Bytes := Data.Bytes - (Length(Name) + Length(Data.Values[Name]) + 1);
        Data.Values.Remove(Name);
      end;
      Data.Values.Add(Name, Value);
      Data.Bytes := Data.Bytes + Length(Name) + Length(Value) + 1;
    end;
    Loaded.Add(Data);
    Ids.Add(Parts[1]);
    Index := Index + Count + 1;
  end;
  { tutto il file è valido: ora si adottano le sessioni non scadute, entro i tetti }
  FLock.Lock();
  try
    for Index := 0 to Ids.Count - 1 do
    begin
      Data := Loaded[Index];
      if IsExpired(Data) or FItems.ContainsKey(Ids[Index])
          or ((MaxSessions > 0) and (FItems.Count >= MaxSessions))
          or ((MaxSessionBytes > 0) and (Data.Bytes > MaxSessionBytes)) then
        Continue;
      FItems.Add(Ids[Index], Data);
      Result := Result + 1;
    end;
  finally
    FLock.Unlock();
  end;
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
