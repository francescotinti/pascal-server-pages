{ Il limite ai tentativi, con un orologio finto: gli stessi casi della versione per Free Pascal. }
unit RateLimit.Tests;

interface

uses
  blaise.testing, SysUtils, pspratelimit;

type
  TRateLimitTests = class(TTestCase)
  published
    procedure CountsWithinTheWindow;
    procedure WindowRestartsAfterItsLength;
    procedure ClearAndSeparateKeys;
    procedure InventedKeysDoNotGrowWithoutBound;
    procedure BadArguments;
  end;

implementation

procedure TRateLimitTests.CountsWithinTheWindow;
var
  Limiter: TPspRateLimiter;
begin
  Limiter := TPspRateLimiter.Create();
  Limiter.ClockOverride := 1000000;
  AssertTrue(Limiter.Hit('prova', 3, 10));
  AssertTrue(Limiter.Hit('prova', 3, 10));
  AssertTrue(Limiter.Hit('prova', 3, 10));
  AssertFalse('il quarto è di troppo', Limiter.Hit('prova', 3, 10));
  Limiter.ClockOverride := 1004000;
  AssertFalse(Limiter.Hit('prova', 3, 10));
  AssertEquals(6, Limiter.RetryAfter('prova'));
  AssertEquals(0, Limiter.RetryAfter('mai vista'));
end;

procedure TRateLimitTests.WindowRestartsAfterItsLength;
var
  Limiter: TPspRateLimiter;
begin
  Limiter := TPspRateLimiter.Create();
  Limiter.ClockOverride := 1000000;
  AssertTrue(Limiter.Hit('prova', 1, 10));
  AssertFalse(Limiter.Hit('prova', 1, 10));
  Limiter.ClockOverride := 1010000;
  AssertEquals(0, Limiter.RetryAfter('prova'));
  AssertTrue('finestra nuova', Limiter.Hit('prova', 1, 10));
  AssertEquals(10, Limiter.RetryAfter('prova'));
end;

procedure TRateLimitTests.ClearAndSeparateKeys;
var
  Limiter: TPspRateLimiter;
begin
  Limiter := TPspRateLimiter.Create();
  AssertTrue(Limiter.Hit('una', 1, 60));
  AssertTrue('ogni chiave conta per sé', Limiter.Hit('altra', 1, 60));
  AssertFalse(Limiter.Hit('una', 1, 60));
  Limiter.Clear('una');
  AssertTrue(Limiter.Hit('una', 1, 60));
  Limiter.Clear('mai vista');
  AssertEquals(2, Limiter.Count());
end;

procedure TRateLimitTests.InventedKeysDoNotGrowWithoutBound;
var
  Limiter: TPspRateLimiter;
  Index: Int;
begin
  Limiter := TPspRateLimiter.Create();
  Limiter.MaxKeys := 50;
  for Index := 1 to 500 do
    Limiter.Hit('inventata-' + IntToStr(Index), 5, 60);
  AssertTrue(IntToStr(Limiter.Count()), Limiter.Count() <= 50);
end;

procedure TRateLimitTests.BadArguments;
var
  Limiter: TPspRateLimiter;
  Raised: Int;
begin
  Limiter := TPspRateLimiter.Create();
  Raised := 0;
  try Limiter.Hit('', 1, 1); except on E: Exception do Inc(Raised); end;
  try Limiter.Hit('x', 0, 1); except on E: Exception do Inc(Raised); end;
  try Limiter.Hit('x', 1, 0); except on E: Exception do Inc(Raised); end;
  AssertEquals(3, Raised);
end;

initialization
  RegisterTest(TRateLimitTests);

end.
