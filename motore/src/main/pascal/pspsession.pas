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
  { I token monouso dei moduli sono valori della sessione: questo nome, un punto e il token
    (il valore dice quando è nato). Se ne tengono tanti: mostrato un modulo in più, il più
    vecchio non vale più. }
  PspOnceKey = 'psp.once';
  { Con un deposito esterno una sessione è fatta di campi: «v:» più il nome per i valori, e
    questi tre. }
  PspSessionValueField = 'v:';
  PspSessionCsrfField = 'm:csrf';
  PspSessionTimeoutField = 'm:timeout';
  PspSessionSavedField = 'm:saved';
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
    { Solo con un deposito esterno (Backend): ciò che non è ancora scritto lì. AllDirty: tutta
      (è nuova, o ha un identificativo nuovo: nel deposito non c'è); Changed e Removed: i nomi
      dei valori scritti e tolti; CsrfDirty e TimeoutDirty: il token dei moduli e la durata.
      SavedMs: quando è stata scritta l'ultima volta. }
    AllDirty, CsrfDirty, TimeoutDirty: Boolean;
    Changed, Removed: TList<String>;
    SavedMs: Int64;
    constructor Create;
  end;

  { Un deposito delle sessioni fuori dal processo (una base di dati, Redis): più programmi
    dietro lo stesso indirizzo vedono le stesse sessioni, e un riavvio non le perde. Il
    deposito in memoria resta davanti: all'inizio di una richiesta la sessione si rilegge da
    qui (Touch), alla fine si scrive ciò che è cambiato (Flush).
    Una sessione è un insieme di campi (chiave e testo, byte qualunque): uno per valore, più
    quelli del motore. Si scrivono solo i campi cambiati e si tolgono solo quelli tolti: due
    programmi che cambiano insieme valori diversi della stessa sessione non si disturbano;
    sullo stesso valore vince l'ultimo che scrive. }
  TPspSessionBackend = class
  public
    { I campi della sessione, se c'è e non è scaduta (le due liste vanno di pari passo). }
    function Load(const Id: string; NowSeconds: Int64; Keys, Texts: TList<String>): Boolean; virtual; abstract;
    { Scrive i campi dati (nuovi o cambiati), toglie quelli di Removed, e sposta la scadenza
      di tutta la sessione: tutto insieme o niente. }
    procedure Save(const Id: string; Keys, Texts, Removed: TList<String>; ExpiresAt: Int64); virtual; abstract;
    procedure Remove(const Id: string); virtual; abstract;
    { Toglie le scadute: quante righe o chiavi (0 se il deposito le toglie da sé). }
    function Purge(NowSeconds: Int64): Int; virtual; abstract;
    { Vero per il primo che chiede quella chiave, falso per tutti gli altri fino alla scadenza:
      un'operazione sola del deposito, così vale anche fra programmi diversi (Session.CheckOnce). }
    function Claim(const Key: string; ExpiresAt: Int64): Boolean; virtual; abstract;
    { Prova che il deposito risponde (per lo stato di salute): un'eccezione se no. Un deposito che
      sta in una base di --db non fa nulla: quella base ha già la sua prova. }
    procedure Probe; virtual;
  end;

  TPspSessionStore = class
  private
    FItems: TOrderedDictionary<string, TPspSessionData>;
    FLock: TPspLock;
    FLastPurgeMs: Int64;
    FCsrfSecret: string;
    FLastBackendPurgeMs: Int64;
    { Una sessione dai campi di un deposito esterno; nil se non sono i campi di una sessione. }
    function FromFields(Keys, Texts: TList<String>): TPspSessionData;
    { Sotto blocco. Toglie un valore, tenendo il conto dei byte. }
    procedure Erase(Data: TPspSessionData; const Name: string);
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

function ListHas(List: TList<String>; const Name: string): Boolean;
var
  Index: Int;
begin
  Result := False;
  for Index := 0 to List.Count - 1 do
    if List[Index] = Name then
      Result := True;
end;

procedure ListDrop(List: TList<String>; const Name: string);
var
  Index: Int;
begin
  for Index := List.Count - 1 downto 0 do
    if List[Index] = Name then
      List.Delete(Index);
end;

procedure Recount(Data: TPspSessionData);
var
  Index: Int;
begin
  Data.Bytes := 0;
  for Index := 0 to Data.Values.Count - 1 do
    Data.Bytes := Data.Bytes + Length(Data.Values.Keys[Index]) + Length(Data.Values.Values[Index]) + 1;
end;

function Unsaved(Data: TPspSessionData): Boolean;
begin
  Result := Data.AllDirty or Data.CsrfDirty or Data.TimeoutDirty or (Data.Changed.Count > 0) or (Data.Removed.Count > 0);
end;

constructor TPspSessionData.Create;
begin
  inherited Create();
  Values := TOrderedDictionary<string, string>.Create();
  LastUsedMs := 0;
  Bytes := 0;
  Csrf := '';
  TimeoutSecs := 0;
  AllDirty := False;
  CsrfDirty := False;
  TimeoutDirty := False;
  Changed := TList<String>.Create();
  Removed := TList<String>.Create();
  SavedMs := 0;
end;

procedure TPspSessionBackend.Probe;
begin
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
  Result.AllDirty := Backend <> nil;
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
  Keys, Texts: TList<String>;
  KeepLocal: Boolean;
  Index: Int;
  Name, Value: string;
begin
  Result := False;
  if Id = '' then
    Exit;
  if Backend <> nil then
  begin
    if not PspValidSeed(Id) then
      Exit;
    { una sessione che nel deposito non c'è ancora (nuova, o appena rinominata) è quella in memoria }
    FLock.Lock();
    try
      Data := Find(Id);
      KeepLocal := (Data <> nil) and Data.AllDirty;
    finally
      FLock.Unlock();
    end;
    if not KeepLocal then
    begin
      { la lettura sta fuori dal blocco: non deve fermare le altre richieste }
      Keys := TList<String>.Create();
      Texts := TList<String>.Create();
      Fresh := nil;
      if Backend.Load(Id, NowMs() div 1000, Keys, Texts) then
        Fresh := FromFields(Keys, Texts);
      FLock.Lock();
      try
        Data := Find(Id);
        if (Data = nil) or not Data.AllDirty then
        begin
          if (Data <> nil) and (Fresh <> nil) then
          begin
            { ciò che questo programma ha cambiato e non ha ancora scritto resta sopra ciò che
              si rilegge, e resta da scrivere }
            for Index := 0 to Data.Changed.Count - 1 do
            begin
              Name := Data.Changed[Index];
              Value := '';
              if Data.Values.TryGetValue(Name, Value) then
              begin
                if Fresh.Values.ContainsKey(Name) then
                  Fresh.Values.Remove(Name);
                Fresh.Values.Add(Name, Value);
              end;
            end;
            for Index := 0 to Data.Removed.Count - 1 do
              if Fresh.Values.ContainsKey(Data.Removed[Index]) then
                Fresh.Values.Remove(Data.Removed[Index]);
            if Data.CsrfDirty then
              Fresh.Csrf := Data.Csrf;
            if Data.TimeoutDirty then
              Fresh.TimeoutSecs := Data.TimeoutSecs;
            Fresh.Changed := Data.Changed;
            Fresh.Removed := Data.Removed;
            Fresh.CsrfDirty := Data.CsrfDirty;
            Fresh.TimeoutDirty := Data.TimeoutDirty;
            Recount(Fresh);
          end;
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
  if Backend <> nil then
  begin
    ListDrop(Data.Removed, Name);
    if not ListHas(Data.Changed, Name) then
      Data.Changed.Add(Name);
  end;
end;

procedure TPspSessionStore.Erase(Data: TPspSessionData; const Name: string);
var
  Old: string;
begin
  Old := '';
  if not Data.Values.TryGetValue(Name, Old) then
    Exit;
  Data.Values.Remove(Name);
  Data.Bytes := Data.Bytes - (Length(Name) + Length(Old) + 1);
  if Backend <> nil then
  begin
    ListDrop(Data.Changed, Name);
    if not ListHas(Data.Removed, Name) then
      Data.Removed.Add(Name);
  end;
end;

function TPspSessionStore.OnceToken(var Id: string): string;
var
  Data: TPspSessionData;
  Index, Count, Oldest: Int;
  Age, OldestAge: Int64;
  Prefix, Name: string;
begin
  Result := PspNewSessionId();
  Prefix := PspOnceKey + '.';
  FLock.Lock();
  try
    Data := Need(Id);
    { al tetto esce il più vecchio (a pari età, il primo) }
    repeat
      Count := 0;
      Oldest := -1;
      OldestAge := 0;
      for Index := 0 to Data.Values.Count - 1 do
        if StartsStr(Prefix, Data.Values.Keys[Index]) then
        begin
          Count := Count + 1;
          if not PspParseInteger(Data.Values.Values[Index], Age) then
            Age := 0;
          if (Oldest < 0) or (Age < OldestAge) then
          begin
            Oldest := Index;
            OldestAge := Age;
          end;
        end;
      if Count >= PspOnceKept then
      begin
        Name := Data.Values.Keys[Oldest];
        Erase(Data, Name);
      end;
    until Count <= PspOnceKept;
    Replace(Data, Prefix + Result, IntToStr(NowMs()));
  finally
    FLock.Unlock();
  end;
end;

function TPspSessionStore.CheckOnce(const Id, Value: string): Boolean;
var
  Data: TPspSessionData;
begin
  Result := False;
  if (Id = '') or not PspValidSeed(Value) then
    Exit;
  FLock.Lock();
  try
    Data := Find(Id);
    if (Data <> nil) and Data.Values.ContainsKey(PspOnceKey + '.' + Value) then
    begin
      { tolto sotto blocco: di due richieste insieme lo trova una sola }
      Erase(Data, PspOnceKey + '.' + Value);
      Result := True;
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
      Data.AllDirty := Backend <> nil;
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
  Keys, Texts, Removed, WasChanged, WasRemoved: TList<String>;
  ExpiresAt, Limit, Renew: Int64;
  Wanted, PurgeNow, WasAll, WasCsrf, WasTimeout: Boolean;
  Index: Int;
  Value: string;
begin
  if (Backend = nil) or (Id = '') then
    Exit;
  Wanted := False;
  PurgeNow := False;
  WasAll := False;
  WasCsrf := False;
  WasTimeout := False;
  ExpiresAt := 0;
  Keys := TList<String>.Create();
  Texts := TList<String>.Create();
  Removed := TList<String>.Create();
  WasChanged := Removed;
  WasRemoved := Removed;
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
      if Unsaved(Data) or (NowMs() - Data.SavedMs >= Renew) then
      begin
        WasAll := Data.AllDirty;
        WasCsrf := Data.CsrfDirty;
        WasTimeout := Data.TimeoutDirty;
        WasChanged := Data.Changed;
        WasRemoved := Data.Removed;
        if WasAll then
        begin
          for Index := 0 to Data.Values.Count - 1 do
          begin
            Keys.Add(PspSessionValueField + Data.Values.Keys[Index]);
            Texts.Add(Data.Values.Values[Index]);
          end;
        end
        else
        begin
          for Index := 0 to WasChanged.Count - 1 do
          begin
            Value := '';
            if Data.Values.TryGetValue(WasChanged[Index], Value) then
            begin
              Keys.Add(PspSessionValueField + WasChanged[Index]);
              Texts.Add(Value);
            end;
          end;
          for Index := 0 to WasRemoved.Count - 1 do
            Removed.Add(PspSessionValueField + WasRemoved[Index]);
        end;
        if (WasAll or WasCsrf) and (Data.Csrf <> '') then
        begin
          Keys.Add(PspSessionCsrfField);
          Texts.Add(Data.Csrf);
        end;
        if WasAll or WasTimeout then
        begin
          Keys.Add(PspSessionTimeoutField);
          Texts.Add(IntToStr(Data.TimeoutSecs));
        end;
        Data.SavedMs := NowMs();
        Keys.Add(PspSessionSavedField);
        Texts.Add(IntToStr(Data.SavedMs div 1000));
        ExpiresAt := NowMs() div 1000 + Limit;
        Data.AllDirty := False;
        Data.CsrfDirty := False;
        Data.TimeoutDirty := False;
        Data.Changed := TList<String>.Create();
        Data.Removed := TList<String>.Create();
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
      Backend.Save(Id, Keys, Texts, Removed, ExpiresAt);
    except
      on E: Exception do
      begin
        { non scritta: tutto ciò che era da scrivere lo è ancora }
        FLock.Lock();
        try
          Data := Find(Id);
          if Data <> nil then
          begin
            Data.AllDirty := Data.AllDirty or WasAll;
            Data.CsrfDirty := Data.CsrfDirty or WasCsrf;
            Data.TimeoutDirty := Data.TimeoutDirty or WasTimeout;
            for Index := 0 to WasChanged.Count - 1 do
              if not ListHas(Data.Changed, WasChanged[Index]) and not ListHas(Data.Removed, WasChanged[Index]) then
                Data.Changed.Add(WasChanged[Index]);
            for Index := 0 to WasRemoved.Count - 1 do
              if not ListHas(Data.Removed, WasRemoved[Index]) and not ListHas(Data.Changed, WasRemoved[Index]) then
                Data.Removed.Add(WasRemoved[Index]);
          end;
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
    Data.TimeoutDirty := Backend <> nil;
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
      Data.CsrfDirty := Backend <> nil;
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

function TPspSessionStore.FromFields(Keys, Texts: TList<String>): TPspSessionData;
var
  Index: Int;
  Key, Name: string;
  Number: Int64;
  HasSaved: Boolean;
begin
  Result := TPspSessionData.Create();
  HasSaved := False;
  for Index := 0 to Keys.Count - 1 do
  begin
    Key := Keys[Index];
    if Copy(Key, 0, Length(PspSessionValueField)) = PspSessionValueField then
    begin
      Name := Copy(Key, Length(PspSessionValueField), Length(Key) - Length(PspSessionValueField));
      if (Name <> '') and not Result.Values.ContainsKey(Name) then
        Result.Values.Add(Name, Texts[Index]);
    end
    else if Key = PspSessionCsrfField then
    begin
      if PspValidSeed(Texts[Index]) then
        Result.Csrf := Texts[Index];
    end
    else if Key = PspSessionTimeoutField then
    begin
      if PspParseInteger(Texts[Index], Number) and (Number >= 0) and (Number <= 86400) then
        Result.TimeoutSecs := Int(Number);
    end
    else if Key = PspSessionSavedField then
    begin
      if PspParseInteger(Texts[Index], Number) and (Number >= 0) then
      begin
        Result.SavedMs := Number * 1000;
        HasSaved := True;
      end;
    end;
  end;
  { senza il campo che ogni scrittura mette non è una sessione (è, per dire, una prenotazione) }
  if HasSaved then
    Recount(Result)
  else
    Result := nil;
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
