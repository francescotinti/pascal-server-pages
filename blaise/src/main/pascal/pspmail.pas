{ Posta in uscita per le pagine (Server.SendMail), versione Blaise.

  Lo script non vede la rete: dà destinatario, oggetto e testo, e il server consegna alla
  destinazione scelta da chi lo avvia. Qui c'è solo la consegna in una cartella
  (--mail=dir:/percorso: un file .eml per messaggio, per sviluppo e prove, oppure una coda
  svuotata da un altro programma); smtp:// è rifiutato all'avvio. Il messaggio è composto come
  nella versione per Free Pascal (src/pspmail.pas).

  Contro l'iniezione di intestazioni: destinatario e mittente sono indirizzi semplici già
  controllati da chi chiama, l'oggetto non può contenere caratteri di controllo ed è codificato,
  il corpo viaggia in base64. }
unit pspmail;

interface

uses
  SysUtils, StrUtils, Streams, IO.Files, Encoding.Base64, psppaths, psppassword, pspformat;

const
  PspMailMaxBody = 262144;
  PspMailMaxSubject = 200;
  { una pagina non è un programma per spedire posta in massa }
  PspMailMaxPerPage = 5;

type
  TPspMailer = class
  private
    FFolder: string;
    FFrom: string;
  public
    constructor Create;
    { 'dir:/percorso'. Solleva un'eccezione se non è valida o se è una destinazione che questa
      versione non ha (smtp://). }
    procedure SetTarget(const Target: string);
    function Configured: Boolean;
    { Il messaggio completo (intestazioni e corpo), righe chiuse da CR LF. }
    function Compose(const ToAddress, Subject, Body: string): string;
    { Falso se la consegna non riesce: Problem dice perché (per il registro, non per il visitatore). }
    function Send(const ToAddress, Subject, Body: string; out Problem: string): Boolean;
    property From: string read FFrom write FFrom;
    property Folder: string read FFolder;
  end;

implementation

function _FsRename(const OldPath, NewPath: string): Int32; external name '_FsRename';

const
  LineEnd = #13#10;
  DayNames = 'SunMonTueWedThuFriSat';
  MonthNames = 'JanFebMarAprMayJunJulAugSepOctNovDec';

{ Base64 a righe di 76 caratteri. }
function WrappedBase64(const Text: string): string;
var
  Encoded: string;
  Builder: TStringBuilder;
  Position: Int;
begin
  Encoded := Base64Encode(Text);
  Builder := TStringBuilder.Create();
  Position := 0;
  while Position < Length(Encoded) do
  begin
    Builder.Append(Copy(Encoded, Position, 76));
    Builder.Append(LineEnd);
    Position := Position + 76;
  end;
  Result := Builder.ToString();
end;

function IsAscii(const Text: string): Boolean;
var
  Position: Int;
begin
  Result := True;
  for Position := 0 to Length(Text) - 1 do
    if (Text[Position] < 32) or (Text[Position] > 126) then
      Exit(False);
end;

{ Oggetto: così com'è se è ASCII, altrimenti parole codificate (RFC 2047) di al più 45 byte,
  spezzate fra un carattere UTF-8 e l'altro. }
function EncodeSubject(const Subject: string): string;
var
  Position, Start: Int;
begin
  if IsAscii(Subject) then
    Exit(Subject);
  Result := '';
  Start := 0;
  Position := 0;
  while Position < Length(Subject) do
  begin
    Inc(Position);
    while (Position < Length(Subject)) and ((Subject[Position] and 192) = 128) do
      Inc(Position);
    if (Position - Start >= 42) or (Position >= Length(Subject)) then
    begin
      if Result <> '' then
        Result := Result + LineEnd + ' ';
      Result := Result + '=?UTF-8?B?' + Base64Encode(Copy(Subject, Start, Position - Start)) + '?=';
      Start := Position;
    end;
  end;
end;

{ «Wed, 9 Dec 2026 08:30:15 +0000» }
function Rfc2822Date(Moment: Float64): string;
var
  Year, Month, Day, WeekDay: Int;
begin
  PspDecodeDay(Trunc(Moment), Year, Month, Day, WeekDay);
  Result := Copy(DayNames, (WeekDay - 1) * 3, 3) + ', ' + IntToStr(Day) + ' ' + Copy(MonthNames, (Month - 1) * 3, 3)
    + ' ' + IntToStr(Year) + ' ' + PspFormatDateTime('hh:nn:ss', Moment) + ' +0000';
end;

constructor TPspMailer.Create;
begin
  inherited Create();
  FFolder := '';
  FFrom := '';
end;

function TPspMailer.Configured: Boolean;
begin
  Result := (FFolder <> '') and (FFrom <> '');
end;

procedure TPspMailer.SetTarget(const Target: string);
var
  Path: string;
begin
  if Copy(Target, 0, 7) = 'smtp://' then
    raise Exception.Create('--mail: in questa versione c''è solo dir:/percorso (la consegna a un relay SMTP è nella versione per Free Pascal)');
  if Copy(Target, 0, 4) <> 'dir:' then
    raise Exception.Create('--mail: atteso dir:/percorso');
  Path := PspRealPath(Copy(Target, 4, Length(Target) - 4));
  if (Path = '') or (GetFileKind(Path, True) <> fkDirectory) then
    raise Exception.Create('--mail: la cartella non esiste: ' + Copy(Target, 4, Length(Target) - 4));
  FFolder := Path;
end;

function TPspMailer.Compose(const ToAddress, Subject, Body: string): string;
var
  Domain: string;
begin
  Domain := Copy(FFrom, Pos('@', FFrom) + 1, Length(FFrom));
  Result := 'Date: ' + Rfc2822Date(PspNowUtc()) + LineEnd
    + 'From: <' + FFrom + '>' + LineEnd
    + 'To: <' + ToAddress + '>' + LineEnd
    + 'Subject: ' + EncodeSubject(Subject) + LineEnd
    + 'Message-ID: <' + Copy(PspRandomToken(), 0, 32) + '@' + Domain + '>' + LineEnd
    + 'MIME-Version: 1.0' + LineEnd
    + 'Content-Type: text/plain; charset=utf-8' + LineEnd
    + 'Content-Transfer-Encoding: base64' + LineEnd
    + LineEnd
    + WrappedBase64(Body);
end;

function TPspMailer.Send(const ToAddress, Subject, Body: string; out Problem: string): Boolean;
var
  Message, Name: string;
  Output: TFileOutputStream;
begin
  Result := False;
  Problem := '';
  if not Configured() then
  begin
    Problem := 'posta non configurata';
    Exit;
  end;
  Message := Compose(ToAddress, Subject, Body);
  Name := PspFormatDateTime('yyyymmdd-hhnnss', PspNow()) + '-' + Copy(PspRandomToken(), 0, 16);
  try
    { prima con un nome provvisorio: chi svuota la cartella non vede file a metà }
    Output := TFileOutputStream.Create(FFolder + '/.' + Name + '.tmp');
    try
      Output.Write(Pointer(Message), Length(Message));
    finally
      Output.Close();
    end;
    if _FsRename(FFolder + '/.' + Name + '.tmp', FFolder + '/' + Name + '.eml') <> 0 then
      raise Exception.Create('impossibile rinominare il file');
    Result := True;
  except
    on E: Exception do
      Problem := 'posta, cartella ' + FFolder + ': ' + E.Message;
  end;
end;

end.
