{ Gli stessi vettori dei test per Free Pascal (tests/psptests.pas): RFC 6070 per PBKDF2,
  FIPS 180-4 per SHA-256, e un'impronta scritta dalla versione per Free Pascal. }
unit Password.Tests;

interface

uses
  blaise.testing, SysUtils, StrUtils, psppassword;

type
  TPasswordTests = class(TTestCase)
  published
    procedure TestPbkdf2Rfc6070;
    procedure TestHashAndCheck;
    procedure TestHashWrittenByFreePascal;
    procedure TestMalformedStoredValue;
    procedure TestTokens;
    procedure TestHex;
  end;

implementation

procedure TPasswordTests.TestPbkdf2Rfc6070;
begin
  AssertEquals('0c60c80f961f0e71f3a9b524af6012062fe037a6', PspToHex(PspPbkdf2Sha1('password', 'salt', 1)));
  AssertEquals('ea6c014dc72d6f8ccd1ed92ace1d41f0d8de8957', PspToHex(PspPbkdf2Sha1('password', 'salt', 2)));
  AssertEquals('4b007901b765489abead49d926f721d065a429c1', PspToHex(PspPbkdf2Sha1('password', 'salt', 4096)));
  { chiave più lunga di un blocco: passa dalla sua impronta }
  AssertEquals('26c5aad6369b5bf0f63761a693d30e4f3654fe13', PspToHex(PspPbkdf2Sha1(DupeString('k', 100), 'salt', 3)));
  { sale più lungo di quanto sta in un blocco insieme al contatore }
  AssertEquals('3d2eec4fe41c849b80c8d83662c0e44a8b291a96',
    PspToHex(PspPbkdf2Sha1('passwordPASSWORDpassword', 'saltSALTsaltSALTsaltSALTsaltSALTsalt', 4096)));
end;

procedure TPasswordTests.TestHashAndCheck;
var
  Stored: string;
begin
  Stored := PspPasswordHash('parola-di-prova');
  AssertTrue('formato', Copy(Stored, 0, 19) = 'pbkdf2-sha1$600000$');
  AssertTrue('giusta', PspPasswordCheck('parola-di-prova', Stored));
  AssertFalse('sbagliata', PspPasswordCheck('parola-di-prove', Stored));
  AssertTrue('sale diverso ogni volta', Stored <> PspPasswordHash('parola-di-prova'));
end;

procedure TPasswordTests.TestHashWrittenByFreePascal;
begin
  { pbkdf2-sha1 con 4096 giri, sale «salt»: il terzo vettore dell'RFC nel formato del motore }
  AssertTrue(PspPasswordCheck('password', 'pbkdf2-sha1$4096$73616c74$4b007901b765489abead49d926f721d065a429c1'));
  AssertFalse(PspPasswordCheck('passwore', 'pbkdf2-sha1$4096$73616c74$4b007901b765489abead49d926f721d065a429c1'));
end;

procedure TPasswordTests.TestMalformedStoredValue;
begin
  AssertFalse(PspPasswordCheck('x', ''));
  AssertFalse(PspPasswordCheck('x', 'pbkdf2-sha1$0$73616c74$4b007901b765489abead49d926f721d065a429c1'));
  AssertFalse(PspPasswordCheck('x', 'pbkdf2-sha1$99999999$73616c74$4b007901b765489abead49d926f721d065a429c1'));
  AssertFalse(PspPasswordCheck('x', 'pbkdf2-sha1$10$zz$4b007901b765489abead49d926f721d065a429c1'));
  AssertFalse(PspPasswordCheck('x', 'pbkdf2-sha1$10$73616c74$4b00'));
  AssertFalse(PspPasswordCheck('x', 'altro$10$73616c74$4b007901b765489abead49d926f721d065a429c1'));
  AssertFalse(PspPasswordCheck('', 'pbkdf2-sha1$4096$73616c74$4b007901b765489abead49d926f721d065a429c1'));
end;

procedure TPasswordTests.TestTokens;
var
  First, Second: string;
begin
  First := PspRandomToken();
  Second := PspRandomToken();
  AssertEquals(64, Length(First));
  AssertTrue('due token non sono uguali', First <> Second);
  AssertEquals('ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad', PspTokenHash('abc'));
  AssertEquals('e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855', PspTokenHash(''));
end;

procedure TPasswordTests.TestHex;
var
  Bytes: string;
begin
  AssertEquals('00ff41', PspToHex(Chr(0) + Chr(255) + 'A'));
  AssertTrue(PspFromHex('00FF41', Bytes));
  AssertEquals(3, Length(Bytes));
  AssertEquals(255, Int32(Bytes[1]));
  AssertFalse(PspFromHex('0', Bytes));
  AssertFalse(PspFromHex('0g', Bytes));
end;

initialization
  RegisterTest(TPasswordTests);

end.
