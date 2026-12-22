{ Impronte delle parole d'ordine e token monouso: il lavoro è della libreria authdb
  (authdb.password); qui ci sono i nomi del motore e i messaggi in italiano.

  PBKDF2-HMAC-SHA1, 600000 giri, sale di 16 byte: pbkdf2-sha1$giri$sale$impronta (lo stesso
  formato della versione per Free Pascal: un'impronta scritta da una si controlla con l'altra). }
unit psppassword;

interface

uses
  SysUtils, authdb.password;

const
  { Circa due decimi di secondo su un processore del 2020: è il prezzo di ogni tentativo. }
  PspPasswordRounds = PasswordRounds;
  { Oltre non si calcola nulla: una «parola» di un megabyte sarebbe solo lavoro regalato. }
  PspPasswordMaxLength = PasswordMaxLength;

function PspPasswordHash(const Password: string): string;
{ Falso anche se l'impronta è scritta male o chiede un numero di giri fuori misura. }
function PspPasswordCheck(const Password, Stored: string): Boolean;
{ PBKDF2-HMAC-SHA1: i primi 20 byte, come stringa di byte. }
function PspPbkdf2Sha1(const Password, Salt: string; Rounds: Int): string;
{ HMAC-SHA1 (RFC 2104): 20 byte, come stringa di byte. }
function PspHmacSha1(const Key, Data: string): string;
{ Un segreto casuale per un collegamento che vale una volta: 32 byte dal sistema, 64 cifre
  esadecimali. }
function PspRandomToken: string;
{ L'impronta con cui conservare un token: SHA-256 in esadecimale. Non per le parole d'ordine. }
function PspTokenHash(const Token: string): string;
{ Byte in cifre esadecimali minuscole, e ritorno. }
function PspToHex(const Bytes: string): string;
function PspFromHex(const Text: string; out Bytes: string): Boolean;
{ Il testo italiano di un errore della libreria. }
function PspPasswordText(Problem: EPassword): string;

implementation

function PspPasswordText(Problem: EPassword): string;
begin
  case Problem.Fault of
    pfEmpty: Result := 'PasswordHash: parola d''ordine vuota';
    pfTooLong: Result := 'PasswordHash: parola d''ordine oltre ' + IntToStr(PspPasswordMaxLength) + ' byte';
    pfRounds: Result := 'PBKDF2: almeno un giro';
  else
    Result := 'nessuna sorgente di numeri casuali';
  end;
end;

function PspPasswordHash(const Password: string): string;
begin
  Result := '';
  try
    Result := PasswordHash(Password);
  except
    on Problem: EPassword do
      raise Exception.Create(PspPasswordText(Problem));
  end;
end;

function PspPasswordCheck(const Password, Stored: string): Boolean;
begin
  Result := PasswordCheck(Password, Stored);
end;

function PspPbkdf2Sha1(const Password, Salt: string; Rounds: Int): string;
begin
  Result := '';
  try
    Result := AuthPbkdf2Sha1(Password, Salt, Rounds);
  except
    on Problem: EPassword do
      raise Exception.Create(PspPasswordText(Problem));
  end;
end;

function PspHmacSha1(const Key, Data: string): string;
begin
  Result := AuthHmacSha1(Key, Data);
end;

function PspRandomToken: string;
begin
  Result := '';
  try
    Result := AuthRandomToken();
  except
    on Problem: EPassword do
      raise Exception.Create(PspPasswordText(Problem));
  end;
end;

function PspTokenHash(const Token: string): string;
begin
  Result := AuthTokenHash(Token);
end;

function PspToHex(const Bytes: string): string;
begin
  Result := AuthToHex(Bytes);
end;

function PspFromHex(const Text: string; out Bytes: string): Boolean;
begin
  Result := AuthFromHex(Text, Bytes);
end;

end.
