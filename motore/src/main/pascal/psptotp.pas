{ I codici a tempo del secondo fattore (TOTP, RFC 6238, sopra HOTP, RFC 4226): sei cifre che
  cambiano ogni trenta secondi, calcolate da un segreto che conoscono solo il sito e
  l'applicazione sul telefono. Il calcolo è della libreria authdb (authdb.totp); qui ci sono i
  nomi del motore. Chi li chiede e dove sta il segreto è in pspauth. }
unit psptotp;

interface

uses
  SysUtils, authdb.password, authdb.totp, psppassword;

const
  PspTotpStepSeconds = TotpStepSeconds;
  PspTotpDigits = TotpDigits;
  { quanti byte ha un segreto nuovo: i 160 bit che la RFC consiglia }
  PspTotpSecretBytes = TotpSecretBytes;

{ Base32 (RFC 4648), com'è scritto il segreto per le applicazioni: lettere maiuscole e cifre da
  2 a 7, senza riempimento. In lettura maiuscole e minuscole non contano, spazi, trattini e
  «=» si saltano; falso per ogni altro carattere o per un testo vuoto. }
function PspBase32Encode(const Bytes: string): string;
function PspBase32Decode(const Text: string; out Bytes: string): Boolean;
{ Il codice di un contatore (HOTP) e quello di un momento, in secondi dal 1970 (TOTP). Secret
  sono i byte del segreto, non il suo testo in Base32. }
function PspHotpCode(const Secret: string; Counter: Int64): string;
function PspTotpCode(const Secret: string; UnixSeconds: Int64): string;
{ Vero se Code è il codice di quel momento, del passo prima o di quello dopo (l'orologio del
  telefono può essere un po' avanti o indietro); Step dice di quale passo: chi lo conserva può
  rifiutare un codice già usato. Il confronto non si ferma alla prima cifra diversa. }
function PspTotpMatch(const Secret, Code: string; UnixSeconds: Int64; out Step: Int64): Boolean;
{ Un segreto nuovo, in Base32 (32 caratteri). }
function PspTotpNewSecret: string;
{ L'indirizzo «otpauth://» che le applicazioni leggono (da un codice QR o da un collegamento
  aperto sul telefono): Issuer è il nome del sito, Account quello dell'utente. }
function PspTotpUri(const Issuer, Account, Secret: string): string;
{ Un codice di riserva nuovo: dieci caratteri (50 bit) in due gruppi, «abcde-fgh23». }
function PspBackupCode: string;
{ Un codice com'è stato scritto da una persona: senza spazi e trattini, in minuscolo. }
function PspCleanCode(const Code: string): string;

implementation

function PspBase32Encode(const Bytes: string): string;
begin
  Result := AuthBase32Encode(Bytes);
end;

function PspBase32Decode(const Text: string; out Bytes: string): Boolean;
begin
  Result := AuthBase32Decode(Text, Bytes);
end;

function PspHotpCode(const Secret: string; Counter: Int64): string;
begin
  Result := HotpCode(Secret, Counter);
end;

function PspTotpCode(const Secret: string; UnixSeconds: Int64): string;
begin
  Result := TotpCode(Secret, UnixSeconds);
end;

function PspTotpMatch(const Secret, Code: string; UnixSeconds: Int64; out Step: Int64): Boolean;
begin
  Result := TotpMatch(Secret, Code, UnixSeconds, Step);
end;

function PspTotpNewSecret: string;
begin
  Result := '';
  try
    Result := TotpNewSecret();
  except
    on Problem: EPassword do
      raise Exception.Create(PspPasswordText(Problem));
  end;
end;

function PspTotpUri(const Issuer, Account, Secret: string): string;
begin
  Result := TotpUri(Issuer, Account, Secret);
end;

function PspBackupCode: string;
begin
  Result := '';
  try
    Result := TotpBackupCode();
  except
    on Problem: EPassword do
      raise Exception.Create(PspPasswordText(Problem));
  end;
end;

function PspCleanCode(const Code: string): string;
begin
  Result := TotpCleanCode(Code);
end;

end.
