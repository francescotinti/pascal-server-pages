{ I depositi delle sessioni e di Application, con un orologio finto: scadenze, tetti, token dei
  moduli, valori che tornano col loro tipo. }
unit Session.Tests;

interface

uses
  blaise.testing, SysUtils, StrUtils, Generics.Collections, DateUtils, pspscript, pspsession, pspredis, pspsessionredis;

type
  TSessionTests = class(TTestCase)
  private
    function Failure(Store: TPspSessionStore; var Id: string; const Name, Value: string): string;
  published
    procedure BornAtTheFirstWrite;
    procedure ExpiresAndIsRenewedByUse;
    procedure OwnTimeout;
    procedure CeilingKeepsTheLiving;
    procedure BytesPerSession;
    procedure RegenerateKeepsTheData;
    procedure AbandonForgets;
    procedure FormTokenOfASession;
    procedure FormTokenWithoutASession;
    procedure FormTokenForOneSubmit;
    procedure SessionsInAnotherStore;
    procedure RedisAddressesAndCommands;
    procedure SessionsInRedis;
    procedure StoredValuesKeepTheirType;
    procedure ApplicationValues;
  end;

implementation

type
  { Un deposito esterno finto: tiene i campi in memoria (una riga per campo) e conta le chiamate. }
  TMemoryBackend = class(TPspSessionBackend)
  public
    Ids, Keys, Texts: TList<String>;
    Expiries: TList<Int64>;
    Loads, Saves, FieldsWritten: Int;
    FailSave: Boolean;
    constructor Create;
    function Find(const Id, Key: string): Int;
    function TextOf(const Id, Key: string): string;
    function Load(const Id: string; NowSeconds: Int64; Keys, Texts: TList<String>): Boolean; override;
    procedure Save(const Id: string; Keys, Texts, Removed: TList<String>; ExpiresAt: Int64); override;
    procedure Remove(const Id: string); override;
    function Purge(NowSeconds: Int64): Int; override;
    function Claim(const Key: string; ExpiresAt: Int64): Boolean; override;
  end;

constructor TMemoryBackend.Create;
begin
  inherited Create();
  Ids := TList<String>.Create();
  Keys := TList<String>.Create();
  Texts := TList<String>.Create();
  Expiries := TList<Int64>.Create();
  Loads := 0;
  Saves := 0;
  FieldsWritten := 0;
  FailSave := False;
end;

function TMemoryBackend.Find(const Id, Key: string): Int;
var
  Index: Int;
begin
  Result := -1;
  for Index := 0 to Ids.Count - 1 do
    if (Ids[Index] = Id) and (Self.Keys[Index] = Key) then
      Result := Index;
end;

function TMemoryBackend.TextOf(const Id, Key: string): string;
begin
  if Find(Id, Key) >= 0 then
    Result := Self.Texts[Find(Id, Key)]
  else
    Result := '(manca)';
end;

function TMemoryBackend.Load(const Id: string; NowSeconds: Int64; Keys, Texts: TList<String>): Boolean;
var
  Index: Int;
begin
  Loads := Loads + 1;
  Result := False;
  for Index := 0 to Ids.Count - 1 do
    if (Ids[Index] = Id) and (Expiries[Index] > NowSeconds) then
    begin
      Keys.Add(Self.Keys[Index]);
      Texts.Add(Self.Texts[Index]);
      Result := True;
    end;
end;

procedure TMemoryBackend.Save(const Id: string; Keys, Texts, Removed: TList<String>; ExpiresAt: Int64);
var
  Index, Place: Int;
begin
  if FailSave then
    raise Exception.Create('deposito spento');
  Saves := Saves + 1;
  for Index := 0 to Keys.Count - 1 do
  begin
    FieldsWritten := FieldsWritten + 1;
    Place := Find(Id, Keys[Index]);
    if Place >= 0 then
      Self.Texts[Place] := Texts[Index]
    else
    begin
      Ids.Add(Id);
      Self.Keys.Add(Keys[Index]);
      Self.Texts.Add(Texts[Index]);
      Expiries.Add(ExpiresAt);
    end;
  end;
  for Index := 0 to Removed.Count - 1 do
  begin
    Place := Find(Id, Removed[Index]);
    if Place >= 0 then
    begin
      Ids.Delete(Place);
      Self.Keys.Delete(Place);
      Self.Texts.Delete(Place);
      Expiries.Delete(Place);
    end;
  end;
  for Index := 0 to Ids.Count - 1 do
    if Ids[Index] = Id then
      Expiries[Index] := ExpiresAt;
end;

procedure TMemoryBackend.Remove(const Id: string);
var
  Index: Int;
begin
  for Index := Ids.Count - 1 downto 0 do
    if Ids[Index] = Id then
    begin
      Ids.Delete(Index);
      Keys.Delete(Index);
      Texts.Delete(Index);
      Expiries.Delete(Index);
    end;
end;

function TMemoryBackend.Claim(const Key: string; ExpiresAt: Int64): Boolean;
begin
  Result := Find('once:' + Key, '') < 0;
  if Result then
  begin
    Ids.Add('once:' + Key);
    Keys.Add('');
    Texts.Add('');
    Expiries.Add(ExpiresAt);
  end;
end;

function TMemoryBackend.Purge(NowSeconds: Int64): Int;
var
  Index: Int;
begin
  Result := 0;
  for Index := Ids.Count - 1 downto 0 do
    if Expiries[Index] <= NowSeconds then
    begin
      Ids.Delete(Index);
      Keys.Delete(Index);
      Texts.Delete(Index);
      Expiries.Delete(Index);
      Result := Result + 1;
    end;
end;

const
  Start = 1000000000;
  GoodSeed = '0123456789abcdef0123456789abcdef';

function TSessionTests.Failure(Store: TPspSessionStore; var Id: string; const Name, Value: string): string;
begin
  Result := '';
  try
    Store.Put(Id, Name, Value);
  except
    on E: Exception do
      Result := E.Message;
  end;
end;

procedure TSessionTests.BornAtTheFirstWrite;
var
  Store: TPspSessionStore;
  Id, Other: string;
begin
  Store := TPspSessionStore.Create();
  Store.ClockOverride := Start;
  Id := '';
  AssertEquals('', Store.Get(Id, 'nome'));
  AssertFalse(Store.Touch(''));
  AssertFalse('un identificativo inventato non vale', Store.Touch('0123456789abcdef0123456789abcdef'));
  AssertEquals(0, Store.Count());
  Store.Put(Id, 'nome', 'Ada');
  AssertTrue(PspValidSeed(Id));
  AssertEquals(1, Store.Count());
  AssertEquals('Ada', Store.Get(Id, 'nome'));
  AssertEquals('', Store.Get(Id, 'Nome'));
  Store.Put(Id, 'nome', '');
  AssertEquals('', Store.Get(Id, 'nome'));
  Store.Put(Id, 'nome', 'Grace');
  AssertEquals('Grace', Store.Get(Id, 'nome'));
  AssertEquals(1, Store.Count());
  { un identificativo scelto dal visitatore non diventa una sessione: ne nasce uno nuovo }
  Other := 'ffffffffffffffffffffffffffffffff';
  Store.Put(Other, 'x', '1');
  AssertTrue(Other <> 'ffffffffffffffffffffffffffffffff');
  AssertTrue(Other <> Id);
  AssertEquals(2, Store.Count());
  AssertEquals('Session: nome non valido', Failure(Store, Id, 'a=b', 'x'));
end;

procedure TSessionTests.ExpiresAndIsRenewedByUse;
var
  Store: TPspSessionStore;
  Id: string;
begin
  Store := TPspSessionStore.Create();
  Store.ClockOverride := Start;
  Id := '';
  Store.Put(Id, 'nome', 'Ada');
  Store.ClockOverride := Start + 19 * 60000;
  AssertTrue(Store.Touch(Id));
  { l'uso l'ha rinnovata: altri 19 minuti e vale ancora }
  Store.ClockOverride := Start + 38 * 60000;
  AssertTrue(Store.Touch(Id));
  Store.ClockOverride := Start + 59 * 60000;
  AssertFalse('scaduta dopo venti minuti senza uso', Store.Touch(Id));
  AssertEquals(0, Store.Count());
  AssertEquals('', Store.Get(Id, 'nome'));
end;

procedure TSessionTests.OwnTimeout;
var
  Store: TPspSessionStore;
  Id, Fresh: string;
  Problem: string;
begin
  Store := TPspSessionStore.Create();
  Store.ClockOverride := Start;
  Id := '';
  AssertEquals(20, Store.GetTimeoutMinutes(''));
  Store.SetTimeoutMinutes(Id, 2);
  AssertTrue('nasce anche così', PspValidSeed(Id));
  AssertEquals(2, Store.GetTimeoutMinutes(Id));
  Store.ClockOverride := Start + 119000;
  AssertTrue(Store.Touch(Id));
  Store.ClockOverride := Start + 119000 + 121000;
  AssertFalse(Store.Touch(Id));
  Problem := '';
  Fresh := '';
  try
    Store.SetTimeoutMinutes(Fresh, 1441);
  except
    on E: Exception do
      Problem := E.Message;
  end;
  AssertEquals('Session.Timeout: ammessi da 1 a 1440 minuti', Problem);
  AssertEquals('', Fresh);
end;

procedure TSessionTests.CeilingKeepsTheLiving;
var
  Store: TPspSessionStore;
  First, Second, Third: string;
begin
  Store := TPspSessionStore.Create();
  Store.ClockOverride := Start;
  Store.MaxSessions := 2;
  First := '';
  Second := '';
  Third := '';
  Store.Put(First, 'x', '1');
  Store.ClockOverride := Start + 10 * 60000;
  Store.Put(Second, 'x', '2');
  Store.ClockOverride := Start + 15 * 60000;
  AssertEquals('troppe sessioni aperte', Failure(Store, Third, 'x', '3'));
  AssertEquals('', Third);
  AssertTrue('le vive restano', Store.Touch(Second));
  { la prima scade: al tetto le scadute lasciano il posto }
  Store.ClockOverride := Start + 21 * 60000;
  AssertEquals('', Failure(Store, Third, 'x', '3'));
  AssertEquals(2, Store.Count());
  AssertFalse(Store.Touch(First));
  AssertEquals('3', Store.Get(Third, 'x'));
end;

procedure TSessionTests.BytesPerSession;
var
  Store: TPspSessionStore;
  Id: string;
begin
  Store := TPspSessionStore.Create();
  Store.ClockOverride := Start;
  Store.MaxSessionBytes := 100;
  Id := '';
  Store.Put(Id, 'a', DupeString('x', 60));
  AssertEquals('Session: troppi dati in sessione', Failure(Store, Id, 'b', DupeString('y', 60)));
  AssertEquals('', Store.Get(Id, 'b'));
  { sostituire un valore libera il posto del vecchio }
  AssertEquals('', Failure(Store, Id, 'a', DupeString('z', 90)));
  AssertEquals('Session: troppi dati in sessione', Failure(Store, Id, 'a', DupeString('w', 99)));
  AssertEquals('il valore di prima resta', DupeString('z', 90), Store.Get(Id, 'a'));
  AssertEquals('', Failure(Store, Id, 'a', ''));
  AssertEquals('', Failure(Store, Id, 'b', DupeString('y', 60)));
end;

{ Il token che vale per un invio solo (OnceToken, CheckOnce). }
procedure TSessionTests.FormTokenForOneSubmit;
var
  Store: TPspSessionStore;
  Id, First, Second, Last: string;
  Index: Int;
begin
  Store := TPspSessionStore.Create();
  Store.ClockOverride := Start;
  Id := '';
  AssertFalse('senza sessione', Store.CheckOnce('', DupeString('a', 32)));
  First := Store.OnceToken(Id);
  AssertTrue('apre la sessione', PspValidSeed(Id));
  AssertTrue('32 cifre', PspValidSeed(First));
  Second := Store.OnceToken(Id);
  AssertTrue('ognuno è diverso', First <> Second);
  AssertFalse('vuoto', Store.CheckOnce(Id, ''));
  AssertFalse('mai dato', Store.CheckOnce(Id, DupeString('a', 32)));
  AssertFalse('di un''altra sessione', Store.CheckOnce(DupeString('b', 32), First));
  { ognuno vale una volta, in qualunque ordine }
  AssertTrue('il secondo', Store.CheckOnce(Id, Second));
  AssertFalse('il secondo, di nuovo', Store.CheckOnce(Id, Second));
  AssertTrue('il primo', Store.CheckOnce(Id, First));
  AssertFalse('il primo, di nuovo', Store.CheckOnce(Id, First));
  { se ne tengono PspOnceKept: mostrato un modulo in più, il più vecchio non vale più }
  First := Store.OnceToken(Id);
  Last := '';
  for Index := 1 to PspOnceKept do
    Last := Store.OnceToken(Id);
  AssertFalse('il più vecchio', Store.CheckOnce(Id, First));
  AssertTrue('l''ultimo', Store.CheckOnce(Id, Last));
  { segue i dati sotto l'identificativo nuovo }
  Last := Store.OnceToken(Id);
  Store.Regenerate(Id);
  AssertTrue('dopo il rinnovo', Store.CheckOnce(Id, Last));
end;

{ Due depositi in memoria (due programmi) davanti allo stesso deposito esterno. }
procedure TSessionTests.SessionsInAnotherStore;
var
  Backend: TMemoryBackend;
  First, Second: TPspSessionStore;
  Id, Old, Token, Later: string;
  Saves, Loads, Written: Int;
  Failed: Boolean;
  Keys, Texts, Removed: TList<String>;
begin
  Backend := TMemoryBackend.Create();
  First := TPspSessionStore.Create();
  First.ClockOverride := Start;
  First.Backend := Backend;
  Second := TPspSessionStore.Create();
  Second.ClockOverride := Start;
  Second.Backend := Backend;
  { scritta nel deposito a fine richiesta, non prima }
  Id := '';
  First.Put(Id, 'nome', 'Ada');
  First.Put(Id, 'città', 'Pisa');
  AssertEquals(0, Backend.Saves);
  AssertFalse('non ancora scritta', Second.Touch(Id));
  First.Flush(Id);
  AssertEquals(1, Backend.Saves);
  AssertEquals('Ada', Backend.TextOf(Id, 'v:nome'));
  AssertTrue('l''altro programma la trova', Second.Touch(Id));
  AssertEquals('Ada', Second.Get(Id, 'nome'));
  { una richiesta che legge soltanto non scrive }
  Second.Flush(Id);
  AssertEquals(1, Backend.Saves);
  { si scrive solo ciò che è cambiato: il valore, e il campo di quando }
  Written := Backend.FieldsWritten;
  Second.Put(Id, 'nome', 'Bea');
  Second.Flush(Id);
  AssertEquals(Written + 2, Backend.FieldsWritten);
  AssertEquals('Ada', First.Get(Id, 'nome'));
  AssertTrue('riletta', First.Touch(Id));
  AssertEquals('Bea', First.Get(Id, 'nome'));
  { i due programmi cambiano insieme valori diversi: restano tutti e due }
  AssertTrue('riletta', Second.Touch(Id));
  First.Put(Id, 'nome', 'Cleo');
  Second.Put(Id, 'città', 'Lucca');
  First.Flush(Id);
  Second.Flush(Id);
  AssertTrue('riletta', First.Touch(Id));
  AssertTrue('riletta', Second.Touch(Id));
  AssertEquals('Cleo|Lucca', First.Get(Id, 'nome') + '|' + First.Get(Id, 'città'));
  AssertEquals('Cleo|Lucca', Second.Get(Id, 'nome') + '|' + Second.Get(Id, 'città'));
  { sullo stesso valore vince l'ultimo che scrive }
  First.Put(Id, 'nome', 'Dora');
  Second.Put(Id, 'nome', 'Eva');
  First.Flush(Id);
  Second.Flush(Id);
  AssertTrue('riletta', First.Touch(Id));
  AssertEquals('Eva', First.Get(Id, 'nome'));
  { viaggiano anche il token dei moduli e la durata, ognuno per conto suo }
  AssertTrue('riletta', Second.Touch(Id));
  Token := First.CsrfToken(Id);
  Second.SetTimeoutMinutes(Id, 30);
  First.Flush(Id);
  Second.Flush(Id);
  AssertTrue('riletta', First.Touch(Id));
  AssertTrue('riletta', Second.Touch(Id));
  AssertTrue('il token dei moduli', Second.CheckCsrf(Id, Token));
  AssertEquals(Token, First.CsrfToken(Id));
  AssertEquals(30, First.GetTimeoutMinutes(Id));
  { una modifica non ancora scritta resta sopra ciò che si rilegge, insieme a ciò che ha
    cambiato l'altro }
  First.Put(Id, 'nome', 'Fede');
  Second.Put(Id, 'città', 'Siena');
  Second.Flush(Id);
  AssertTrue('ancora lei', First.Touch(Id));
  AssertEquals('Fede|Siena', First.Get(Id, 'nome') + '|' + First.Get(Id, 'città'));
  First.Flush(Id);
  AssertEquals('Fede', Backend.TextOf(Id, 'v:nome'));
  { il deposito non risponde: l'errore esce, e la modifica resta da scrivere }
  Backend.FailSave := True;
  First.Put(Id, 'nome', 'Gina');
  Failed := False;
  try
    First.Flush(Id);
  except
    on E: Exception do
      Failed := E.Message = 'deposito spento';
  end;
  AssertTrue('l''errore esce', Failed);
  Backend.FailSave := False;
  AssertTrue('ancora lei', First.Touch(Id));
  AssertEquals('Gina', First.Get(Id, 'nome'));
  First.Flush(Id);
  AssertTrue('riletta', Second.Touch(Id));
  AssertEquals('Gina', Second.Get(Id, 'nome'));
  { dopo un minuto anche chi legge soltanto rinfresca la scadenza scritta: un campo solo }
  Saves := Backend.Saves;
  Written := Backend.FieldsWritten;
  First.ClockOverride := Start + 61000;
  Second.ClockOverride := Start + 61000;
  AssertTrue('viva', First.Touch(Id));
  First.Flush(Id);
  AssertEquals(Saves + 1, Backend.Saves);
  AssertEquals(Written + 1, Backend.FieldsWritten);
  First.Flush(Id);
  AssertEquals(Saves + 1, Backend.Saves);
  { il token monouso di un modulo: i due programmi hanno la stessa sessione, col token dentro,
    e ricevono lo stesso invio insieme. Passa uno solo. }
  Token := First.OnceToken(Id);
  First.Flush(Id);
  AssertTrue('riletta', Second.Touch(Id));
  AssertTrue('riletta', First.Touch(Id));
  { intanto l'altro programma mostra un altro modulo: il suo token non si perde }
  Later := Second.OnceToken(Id);
  AssertTrue('il primo passa', First.CheckOnce(Id, Token));
  AssertFalse('il secondo no', Second.CheckOnce(Id, Token));
  First.Flush(Id);
  Second.Flush(Id);
  AssertEquals('(manca)', Backend.TextOf(Id, 'v:' + PspOnceKey + '.' + Token));
  AssertFalse('nemmeno dopo', First.CheckOnce(Id, Token));
  AssertTrue('riletta', First.Touch(Id));
  AssertTrue('il token dell''altro modulo vale', First.CheckOnce(Id, Later));
  First.Flush(Id);
  { identificativo nuovo: il vecchio sparisce subito anche per l'altro programma, e sotto il
    nuovo ci sono tutti i valori }
  Old := Id;
  First.Regenerate(Id);
  First.Flush(Id);
  AssertFalse('il vecchio', Second.Touch(Old));
  AssertTrue('il nuovo', Second.Touch(Id));
  AssertEquals('Gina|Siena|30', Second.Get(Id, 'nome') + '|' + Second.Get(Id, 'città') + '|' + IntToStr(Second.GetTimeoutMinutes(Id)));
  { chiusa da uno, chiusa per tutti, anche per chi aveva una modifica da scrivere }
  First.Put(Id, 'nome', 'Ines');
  Second.Abandon(Id);
  AssertFalse('chiusa', First.Touch(Id));
  AssertEquals('', First.Get(Id, 'nome'));
  Backend.Purge(Start * 10);
  AssertEquals(0, Backend.Ids.Count);
  { scaduta: il deposito non la dà più, e la pulizia la toglie }
  Id := '';
  First.Put(Id, 'nome', 'Lia');
  First.Flush(Id);
  Second.ClockOverride := Start + 61000 + 21 * 60 * 1000;
  AssertFalse('scaduta', Second.Touch(Id));
  { il valore, la durata e il campo di quando }
  AssertEquals(3, Backend.Purge((Start + 61000) div 1000 + 21 * 60));
  { campi che non sono una sessione valgono come nessuna sessione; un identificativo malfatto
    non si cerca }
  Second.ClockOverride := Start + 61000;
  Keys := TList<String>.Create();
  Texts := TList<String>.Create();
  Removed := TList<String>.Create();
  Keys.Add('v:nome');
  Texts.Add('senza il campo di quando');
  Backend.Save(GoodSeed, Keys, Texts, Removed, Start);
  AssertFalse('campi rotti', Second.Touch(GoodSeed));
  Loads := Backend.Loads;
  AssertFalse('identificativo malfatto', Second.Touch('../../etc/passwd'));
  AssertEquals(Loads, Backend.Loads);
end;

function RedisAddressProblem(const Address: string): string;
begin
  Result := '';
  try
    PspRedisParseTarget(Address);
  except
    on E: Exception do
      Result := E.Message;
  end;
end;

{ L'indirizzo di Redis e i comandi come vanno sul filo: senza un server. }
procedure TSessionTests.RedisAddressesAndCommands;
const
  Wrong = 'indirizzo di Redis non valido: atteso redis://[:PAROLA@]HOST[:PORTA][/NUMERO]';
var
  Target: TPspRedisTarget;
  Args: TList<String>;
begin
  Target := PspRedisParseTarget('redis://deposito');
  AssertEquals('deposito||' + '|6379|0', Target.Host + '|' + Target.User + '|' + Target.Password + '|' + IntToStr(Target.Port) + '|'
    + IntToStr(Target.Database));
  Target := PspRedisParseTarget('redis://:se%40gr%3Ato@127.0.0.1:63799/3');
  AssertEquals('127.0.0.1||se@gr:to|63799|3', Target.Host + '|' + Target.User + '|' + Target.Password + '|' + IntToStr(Target.Port)
    + '|' + IntToStr(Target.Database));
  Target := PspRedisParseTarget('redis://sito:parola@cache.example:7000/');
  AssertEquals('cache.example|sito|parola|7000|0', Target.Host + '|' + Target.User + '|' + Target.Password + '|'
    + IntToStr(Target.Port) + '|' + IntToStr(Target.Database));
  AssertEquals(Wrong, RedisAddressProblem('deposito:6379'));
  AssertEquals(Wrong, RedisAddressProblem('redis://'));
  AssertEquals(Wrong, RedisAddressProblem('redis://:segretissima@'));
  AssertEquals(Wrong, RedisAddressProblem('redis://:segretissima@host:99999'));
  AssertEquals(Wrong, RedisAddressProblem('redis://:segretissima@host:porta'));
  AssertEquals(Wrong, RedisAddressProblem('redis://:segretissima@host/due'));
  AssertEquals(Wrong, RedisAddressProblem('redis://:segre%2@host'));
  AssertEquals(Wrong, RedisAddressProblem('redis://:segre%zz@host'));
  AssertEquals(Wrong, RedisAddressProblem('redis://ho st'));
  AssertEquals('Redis con TLS (rediss://) non c''è: la connessione va tenuta su una rete fidata', RedisAddressProblem('rediss://host'));
  Args := TList<String>.Create();
  Args.Add('SET');
  Args.Add('chiave');
  Args.Add('è' + #13#10);
  Args.Add('');
  AssertEquals('*4' + #13#10 + '$3' + #13#10 + 'SET' + #13#10 + '$6' + #13#10 + 'chiave' + #13#10 + '$4' + #13#10 + 'è' + #13#10 + #13#10
    + '$0' + #13#10 + #13#10, PspRedisEncode(Args));
end;

{ Contro un server vero, se PSP_TEST_REDIS lo indica (redis://:PAROLA@HOST:PORTA): il cliente,
  poi due depositi in memoria davanti a quello di Redis. }
procedure TSessionTests.SessionsInRedis;
var
  Address, Text, Large, Problem, Id: string;
  Target, Other: TPspRedisTarget;
  Link: TPspRedis;
  Backend: TPspRedisSessionBackend;
  First, Second: TPspSessionStore;
  Args, Keys, Texts, Removed: TList<String>;
  Number, NowSeconds: Int64;
begin
  Address := GetEnvironmentVariable('PSP_TEST_REDIS');
  if Address = '' then
    Exit;
  Target := PspRedisParseTarget(Address);
  Link := TPspRedis.Create(Target, 2000);
  Link.Ping();
  { un valore con a capo e lettere accentate; uno vuoto; uno grande }
  Link.Store('psp:prova:chiave', 'valore è' + #13#10 + 'due righe', 0);
  AssertTrue('c''è', Link.Get('psp:prova:chiave', Text));
  AssertEquals('valore è' + #13#10 + 'due righe', Text);
  Link.Store('psp:prova:chiave', '', 0);
  AssertTrue('vuoto ma c''è', Link.Get('psp:prova:chiave', Text));
  AssertEquals('', Text);
  Large := DupeString('0123456789', 20000);
  Link.Store('psp:prova:chiave', Large, 0);
  AssertTrue('grande', Link.Get('psp:prova:chiave', Text));
  AssertTrue('torna intero', Text = Large);
  AssertTrue('tolta', Link.Delete('psp:prova:chiave'));
  AssertFalse('già tolta', Link.Delete('psp:prova:chiave'));
  AssertFalse('non c''è', Link.Get('psp:prova:chiave', Text));
  { la scadenza la tiene il server }
  Link.Store('psp:prova:chiave', 'a tempo', 100);
  Args := TList<String>.Create();
  Args.Add('TTL');
  Args.Add('psp:prova:chiave');
  AssertTrue('un numero', Link.Command(Args, Text, Number) = rrkInteger);
  AssertTrue('fra 1 e 100: ' + IntToStr(Number), (Number >= 1) and (Number <= 100));
  Link.Delete('psp:prova:chiave');
  { un rifiuto del server è un errore, e la connessione resta buona }
  Args := TList<String>.Create();
  Args.Add('NONESISTE');
  Problem := '';
  try
    Link.Command(Args, Text, Number);
  except
    on E: Exception do
      Problem := E.Message;
  end;
  AssertTrue(Problem, StartsStr('Redis: ERR', Problem));
  AssertFalse('ancora buona', Link.Failed);
  Link.Ping();
  Link.Close();
  { parola sbagliata: l'errore non la riporta }
  if Target.Password <> '' then
  begin
    Other := PspRedisParseTarget(Address);
    Other.Password := 'sbagliatissima';
    Problem := '';
    try
      TPspRedis.Create(Other, 2000);
    except
      on E: Exception do
        Problem := E.Message;
    end;
    AssertTrue(Problem, StartsStr('Redis: ', Problem) and (Pos('sbagliatissima', Problem) < 0));
  end;
  { nessuno in ascolto }
  Other := PspRedisParseTarget('redis://127.0.0.1:1');
  Problem := '';
  try
    TPspRedis.Create(Other, 2000);
  except
    on E: Exception do
      Problem := E.Message;
  end;
  AssertEquals('Redis: connessione non riuscita a 127.0.0.1:1', Problem);
  { il deposito delle sessioni }
  Backend := TPspRedisSessionBackend.Create(Target);
  Backend.Prefix := 'psp:prova:sessione:';
  Backend.Prepare();
  First := TPspSessionStore.Create();
  First.Backend := Backend;
  Second := TPspSessionStore.Create();
  Second.Backend := Backend;
  Id := '';
  First.Put(Id, 'nome', 'Zoë = 1');
  AssertFalse('non ancora scritta', Second.Touch(Id));
  First.Flush(Id);
  AssertTrue('l''altro programma la trova', Second.Touch(Id));
  AssertEquals('Zoë = 1', Second.Get(Id, 'nome'));
  Second.Put(Id, 'nome', 'Bea');
  Second.Flush(Id);
  AssertTrue('riletta', First.Touch(Id));
  AssertEquals('Bea', First.Get(Id, 'nome'));
  AssertTrue('le connessioni si riusano', Backend.IdleCount() = 1);
  { il token monouso fra due programmi: passa uno solo }
  Text := First.OnceToken(Id);
  First.Flush(Id);
  AssertTrue('riletta', Second.Touch(Id));
  AssertTrue('il primo passa', First.CheckOnce(Id, Text));
  AssertFalse('il secondo no', Second.CheckOnce(Id, Text));
  First.Flush(Id);
  Second.Flush(Id);
  Link := TPspRedis.Create(Target, 2000);
  AssertTrue('la prenotazione c''è', Link.Delete('psp:prova:sessione:once:' + Text));
  { due programmi, due valori diversi insieme: restano tutti e due }
  AssertTrue('riletta', First.Touch(Id));
  AssertTrue('riletta', Second.Touch(Id));
  First.Put(Id, 'nome', 'Cleo');
  Second.Put(Id, 'città', 'Lucca' + #13#10 + 'è');
  First.Flush(Id);
  Second.Flush(Id);
  AssertTrue('riletta', First.Touch(Id));
  AssertEquals('Cleo|Lucca' + #13#10 + 'è', First.Get(Id, 'nome') + '|' + First.Get(Id, 'città'));
  { la sessione è un hash con la sua scadenza }
  Args := TList<String>.Create();
  Args.Add('TTL');
  Args.Add('psp:prova:sessione:' + Id);
  AssertTrue('un numero', Link.Command(Args, Text, Number) = rrkInteger);
  AssertTrue('venti minuti: ' + IntToStr(Number), (Number > 1100) and (Number <= 1200));
  Link.Close();
  Second.Abandon(Id);
  AssertFalse('chiusa', First.Touch(Id));
  { una scadenza già passata toglie la chiave }
  NowSeconds := InstantNow().ToUnixMillis() div 1000;
  Keys := TList<String>.Create();
  Texts := TList<String>.Create();
  Removed := TList<String>.Create();
  Keys.Add('m:saved');
  Texts.Add(IntToStr(NowSeconds));
  Backend.Save(GoodSeed, Keys, Texts, Removed, NowSeconds + 100);
  Keys := TList<String>.Create();
  Texts := TList<String>.Create();
  AssertTrue('c''è', Backend.Load(GoodSeed, NowSeconds, Keys, Texts));
  AssertEquals('m:saved', Keys[0]);
  Backend.Save(GoodSeed, Keys, Texts, Removed, NowSeconds - 1);
  Keys := TList<String>.Create();
  Texts := TList<String>.Create();
  AssertFalse('scaduta', Backend.Load(GoodSeed, NowSeconds, Keys, Texts));
end;

procedure TSessionTests.RegenerateKeepsTheData;
var
  Store: TPspSessionStore;
  Id, Before, Token, Empty: string;
begin
  Store := TPspSessionStore.Create();
  Store.ClockOverride := Start;
  Id := '';
  Store.Put(Id, 'nome', 'Ada');
  Store.SetTimeoutMinutes(Id, 30);
  Token := Store.CsrfToken(Id);
  Before := Id;
  Store.Regenerate(Id);
  AssertTrue(Id <> Before);
  AssertTrue(PspValidSeed(Id));
  AssertFalse('il vecchio identificativo non vale più', Store.Touch(Before));
  AssertEquals('', Store.Get(Before, 'nome'));
  AssertEquals('Ada', Store.Get(Id, 'nome'));
  AssertEquals(30, Store.GetTimeoutMinutes(Id));
  AssertEquals(Token, Store.CsrfToken(Id));
  AssertEquals(1, Store.Count());
  Empty := '';
  Store.Regenerate(Empty);
  AssertEquals('senza sessione non ne nasce una', '', Empty);
  Empty := 'ffffffffffffffffffffffffffffffff';
  Store.Regenerate(Empty);
  AssertEquals('ffffffffffffffffffffffffffffffff', Empty);
  AssertEquals(1, Store.Count());
end;

procedure TSessionTests.AbandonForgets;
var
  Store: TPspSessionStore;
  Id: string;
begin
  Store := TPspSessionStore.Create();
  Store.ClockOverride := Start;
  Id := '';
  Store.Put(Id, 'nome', 'Ada');
  Store.Abandon(Id);
  AssertEquals(0, Store.Count());
  AssertFalse(Store.Touch(Id));
  AssertEquals('', Store.Get(Id, 'nome'));
  Store.Abandon(Id);
  Store.Abandon('');
end;

procedure TSessionTests.FormTokenOfASession;
var
  Store: TPspSessionStore;
  Id, Other, Token: string;
begin
  Store := TPspSessionStore.Create();
  Store.ClockOverride := Start;
  Id := '';
  Token := Store.CsrfToken(Id);
  AssertTrue('chiederlo apre la sessione', PspValidSeed(Id));
  AssertEquals(32, Length(Token));
  AssertTrue(Token <> Id);
  AssertEquals('sempre lo stesso', Token, Store.CsrfToken(Id));
  AssertTrue(Store.CheckCsrf(Id, Token));
  AssertFalse(Store.CheckCsrf(Id, ''));
  AssertFalse(Store.CheckCsrf(Id, Copy(Token, 0, 31)));
  AssertFalse(Store.CheckCsrf(Id, Copy(Token, 0, 31) + 'x'));
  AssertFalse(Store.CheckCsrf('', Token));
  Other := '';
  Store.Put(Other, 'x', '1');
  AssertFalse('una sessione senza token non ne accetta', Store.CheckCsrf(Other, ''));
  AssertFalse('né quello di un''altra', Store.CheckCsrf(Other, Token));
end;

procedure TSessionTests.FormTokenWithoutASession;
var
  Store, Another: TPspSessionStore;
  Seed, Token: string;
begin
  Store := TPspSessionStore.Create();
  Seed := PspNewSessionId();
  Token := Store.CookieToken(Seed);
  AssertEquals(40, Length(Token));
  AssertEquals(Token, Store.CookieToken(Seed));
  AssertTrue(Store.CheckCookieToken(Seed, Token));
  AssertFalse(Store.CheckCookieToken(Seed, ''));
  AssertFalse(Store.CheckCookieToken(PspNewSessionId(), Token));
  AssertFalse('un seme scritto male non si firma', Store.CheckCookieToken('corto', Store.CookieToken('corto')));
  AssertFalse(Store.CheckCookieToken(UpperCase(Seed), Store.CookieToken(UpperCase(Seed))) and (UpperCase(Seed) <> Seed));
  AssertEquals('non occupa memoria', 0, Store.Count());
  { ogni processo ha il suo segreto: il token di un altro non vale }
  Another := TPspSessionStore.Create();
  AssertFalse(Another.CheckCookieToken(Seed, Token));
  AssertFalse(PspValidSeed(''));
  AssertFalse(PspValidSeed(DupeString('g', 32)));
  AssertTrue(PspValidSeed(DupeString('0', 32)));
end;

procedure TSessionTests.StoredValuesKeepTheirType;
var
  Value: TPspValue;
  Problem: string;
begin
  Value := PspDecodeStored(PspEncodeStored(PspInteger(-42)));
  AssertTrue(Value.Kind = vkInteger);
  AssertTrue(Value.IntValue = -42);
  Value := PspDecodeStored(PspEncodeStored(PspInteger(9000000000)));
  AssertTrue(Value.IntValue = 9000000000);
  Value := PspDecodeStored(PspEncodeStored(PspFloat(2.5)));
  AssertTrue(Value.Kind = vkFloat);
  AssertTrue(Value.FloatValue = 2.5);
  Value := PspDecodeStored(PspEncodeStored(PspBoolean(True)));
  AssertTrue((Value.Kind = vkBoolean) and (Value.IntValue <> 0));
  Value := PspDecodeStored(PspEncodeStored(PspBoolean(False)));
  AssertTrue((Value.Kind = vkBoolean) and (Value.IntValue = 0));
  AssertEquals('testo', PspEncodeStored(PspText('testo')));
  AssertEquals('42', PspDecodeStored(PspEncodeStored(PspText('42'))).Text);
  AssertTrue('un testo che sembra un numero resta un testo', PspDecodeStored('42').Kind = vkString);
  AssertEquals('', PspDecodeStored('').Text);
  { un testo che comincia come un prefisso torna identico }
  Value := PspDecodeStored(PspEncodeStored(PspText(Chr(1) + 'i7')));
  AssertTrue(Value.Kind = vkString);
  AssertEquals(Chr(1) + 'i7', Value.Text);
  AssertEquals(Chr(1) + 'z', PspDecodeStored(Chr(1) + 'z').Text);
  Problem := '';
  try
    PspEncodeStored(PspNone());
  except
    on E: Exception do
      Problem := E.Message;
  end;
  AssertTrue(Problem <> '');
end;

procedure TSessionTests.ApplicationValues;
var
  Store: TPspApplicationStore;
  Problem: string;
begin
  Store := TPspApplicationStore.Create();
  AssertEquals('', Store.Get('visite'));
  Store.Put('visite', '1');
  Store.Put('visite', '2');
  AssertEquals('2', Store.Get('visite'));
  Store.MaxBytes := 50;
  Problem := '';
  try
    Store.Put('grande', DupeString('x', 60));
  except
    on E: Exception do
      Problem := E.Message;
  end;
  AssertEquals('Application: troppi dati', Problem);
  AssertEquals('', Store.Get('grande'));
  Problem := '';
  try
    Store.Put('', 'x');
  except
    on E: Exception do
      Problem := E.Message;
  end;
  AssertEquals('Application: nome non valido', Problem);
  Store.UserLock();
  Store.UserUnlock();
  Store.UserLock();
  Store.UserUnlock();
end;

initialization
  RegisterTest(TSessionTests);

end.
