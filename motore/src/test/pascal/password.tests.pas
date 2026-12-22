{ Gli stessi vettori dei test per Free Pascal (tests/psptests.pas): RFC 6070 per PBKDF2,
  FIPS 180-4 per SHA-256, e un'impronta scritta dalla versione per Free Pascal. }
unit Password.Tests;

interface

uses
  blaise.testing, SysUtils, StrUtils, psppassword, psptotp;

type
  TPasswordTests = class(TTestCase)
  published
    procedure TestPbkdf2Rfc6070;
    procedure TestTimeCodes;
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

{ psptotp: HMAC-SHA1 (RFC 2202), Base32 (RFC 4648), HOTP (RFC 4226) e TOTP (RFC 6238). }
procedure TPasswordTests.TestTimeCodes;
var
  Bytes, Secret, Code: string;
  Step: Int64;
begin
  AssertEquals('b617318655057264e28bc0b6fb378c8ef146be00', PspToHex(PspHmacSha1(DupeString(Chr(11), 20), 'Hi There')));
  AssertEquals('effcdf6ae5eb2fa2d27416d5f184df9c259a7c79', PspToHex(PspHmacSha1('Jefe', 'what do ya want for nothing?')));
  { una chiave più lunga di un blocco }
  AssertEquals('aa4ae5e15272d00e95705637ce8a3b55ed402112',
    PspToHex(PspHmacSha1(DupeString(Chr(170), 80), 'Test Using Larger Than Block-Size Key - Hash Key First')));
  AssertEquals('', PspBase32Encode(''));
  AssertEquals('MY', PspBase32Encode('f'));
  AssertEquals('MZXQ', PspBase32Encode('fo'));
  AssertEquals('MZXW6', PspBase32Encode('foo'));
  AssertEquals('MZXW6YQ', PspBase32Encode('foob'));
  AssertEquals('MZXW6YTB', PspBase32Encode('fooba'));
  AssertEquals('MZXW6YTBOI', PspBase32Encode('foobar'));
  AssertTrue('si rilegge', PspBase32Decode('MZXW6YTBOI', Bytes));
  AssertEquals('foobar', Bytes);
  AssertTrue('minuscole, spazi, trattini e riempimento', PspBase32Decode('mzxw 6ytb-oi======', Bytes));
  AssertEquals('foobar', Bytes);
  AssertFalse('una cifra che non c''è', PspBase32Decode('MZXW1', Bytes));
  AssertFalse('vuoto', PspBase32Decode(' ', Bytes));
  { i codici della RFC 4226, appendice D }
  Secret := '12345678901234567890';
  AssertEquals('755224', PspHotpCode(Secret, 0));
  AssertEquals('287082', PspHotpCode(Secret, 1));
  AssertEquals('359152', PspHotpCode(Secret, 2));
  AssertEquals('520489', PspHotpCode(Secret, 9));
  { e quelli della RFC 6238, appendice B (lì a otto cifre: qui le ultime sei) }
  AssertEquals('287082', PspTotpCode(Secret, 59));
  AssertEquals('081804', PspTotpCode(Secret, 1111111109));
  AssertEquals('050471', PspTotpCode(Secret, 1111111111));
  AssertEquals('005924', PspTotpCode(Secret, 1234567890));
  AssertEquals('279037', PspTotpCode(Secret, 2000000000));
  AssertEquals('353130', PspTotpCode(Secret, 20000000000));
  { vale il codice del momento, del passo prima e di quello dopo; non oltre }
  AssertTrue('il suo momento', PspTotpMatch(Secret, '005924', 1234567890, Step));
  AssertEquals(41152263, Int(Step));
  AssertTrue('mezzo minuto dopo', PspTotpMatch(Secret, '005924', 1234567890 + 30, Step));
  AssertEquals(41152263, Int(Step));
  AssertTrue('mezzo minuto prima', PspTotpMatch(Secret, '005924', 1234567890 - 30, Step));
  AssertFalse('un minuto dopo', PspTotpMatch(Secret, '005924', 1234567890 + 60, Step));
  AssertFalse('un minuto prima', PspTotpMatch(Secret, '005924', 1234567890 - 60, Step));
  AssertFalse('cinque cifre', PspTotpMatch(Secret, '05924', 1234567890, Step));
  AssertFalse('un altro', PspTotpMatch(Secret, '005925', 1234567890, Step));
  AssertFalse('senza segreto', PspTotpMatch('', '005924', 1234567890, Step));
  { un segreto nuovo: 160 bit, ogni volta diverso }
  Secret := PspTotpNewSecret();
  AssertEquals(32, Length(Secret));
  AssertTrue('si legge', PspBase32Decode(Secret, Bytes));
  AssertEquals(20, Length(Bytes));
  AssertTrue('diverso', Secret <> PspTotpNewSecret());
  AssertEquals('otpauth://totp/La%20bottega:ada%40example.org?secret=MZXW6YTBOI&issuer=La%20bottega&algorithm=SHA1&digits=6&period=30',
    PspTotpUri('La bottega', 'ada@example.org', 'MZXW6YTBOI'));
  Code := PspBackupCode();
  AssertEquals(11, Length(Code));
  AssertEquals('-', Copy(Code, 5, 1));
  AssertTrue('diverso', Code <> PspBackupCode());
  AssertEquals('abcde23456', PspCleanCode(' ABCDE-23456 '));
  AssertEquals('', PspCleanCode(DupeString('1', 65)));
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
