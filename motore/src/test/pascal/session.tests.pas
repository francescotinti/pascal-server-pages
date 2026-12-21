{ I depositi delle sessioni e di Application, con un orologio finto: scadenze, tetti, token dei
  moduli, valori che tornano col loro tipo. }
unit Session.Tests;

interface

uses
  blaise.testing, SysUtils, StrUtils, pspscript, pspsession;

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
    procedure StoredValuesKeepTheirType;
    procedure ApplicationValues;
  end;

implementation

const
  Start = 1000000000;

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
  AssertEquals('', Store.Get(Id, PspOnceKey));
  { se ne tengono PspOnceKept: mostrato un modulo in più, il più vecchio non vale più }
  First := Store.OnceToken(Id);
  Last := '';
  for Index := 1 to PspOnceKept do
    Last := Store.OnceToken(Id);
  AssertEquals(PspOnceKept * 32, Length(Store.Get(Id, PspOnceKey)));
  AssertFalse('il più vecchio', Store.CheckOnce(Id, First));
  AssertTrue('l''ultimo', Store.CheckOnce(Id, Last));
  { segue i dati sotto l'identificativo nuovo }
  Last := Store.OnceToken(Id);
  Store.Regenerate(Id);
  AssertTrue('dopo il rinnovo', Store.CheckOnce(Id, Last));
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
