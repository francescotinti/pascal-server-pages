{ Posta in uscita per le pagine (Server.SendMail), sopra la libreria mailkit.

  Lo script non vede la rete: dà destinatario, oggetto e testo, e il server consegna alla
  destinazione scelta da chi lo avvia (--mail):

    dir:/percorso                 una cartella: un file .eml per messaggio, per sviluppo e prove,
                                  oppure una coda svuotata da un altro programma
    smtp://host[:25]              un relay in chiaro: quello della macchina o della rete interna
    smtp+starttls://host[:587]    in chiaro, poi TLS (STARTTLS): se il relay non lo offre non parte
    smtps://host[:465]            TLS dall'inizio

  Per entrare nel relay con utente e parola d'ordine (AUTH PLAIN o LOGIN, ciò che il relay offre)
  l'utente si scrive prima dell'host: smtps://utente@host (l'host comincia dopo l'ultima @: un
  indirizzo di posta come utente si scrive com'è; %XX per %, /, ?, # e lo spazio). La parola d'ordine arriva da un file
  (--mail-password-file), dall'ambiente (PSP_MAIL_PASSWORD) o dall'indirizzo (utente:parola@host).
  Solo sotto TLS: con smtp:// un utente ferma l'avvio.

  Col TLS il certificato del relay è sempre verificato, coi certificati del sistema e con quelli
  di --mail-ca (un file PEM, per un'autorità propria); non c'è un'opzione per saltare il controllo.

  Messaggio e dialogo li fa la libreria (mailkit.message, mailkit.smtp): un cliente nuovo per ogni
  messaggio, perché le pagine spediscono da più thread insieme. Ogni attesa ha il suo tempo
  massimo (TimeoutMs): finché il relay non risponde resta ferma la richiesta che spedisce, le
  altre proseguono. I motivi di un fallimento arrivano dalla libreria come parti (EMail: Fault,
  Code, Detail): il testo italiano lo compone PspMailText, ed è per il registro, non per il
  visitatore.

  Contro l'iniezione di intestazioni: destinatario e mittente sono indirizzi semplici già
  controllati da chi chiama (e di nuovo dalla libreria), l'oggetto non può contenere caratteri
  di controllo ed è codificato, il corpo viaggia in base64. }
unit pspmail;

interface

uses
  SysUtils, StrUtils, Streams, IO.Files, mailkit.core, mailkit.message, mailkit.smtp, psppaths, psppassword, pspformat;

const
  PspMailMaxBody = 262144;
  PspMailMaxSubject = 200;
  { una pagina non è un programma per spedire posta in massa }
  PspMailMaxPerPage = 5;
  { quanto si aspetta il relay: la connessione, e poi ogni sua risposta }
  PspMailTimeoutMs = 5000;

type
  TPspMailer = class
  private
    FFolder: string;
    FFrom: string;
    FHost: string;
    FPort: Int;
    FSecurity: TMailSecurity;
    FCaFile: string;
    FUser, FPassword: string;
    FTimeoutMs: Int;
    function NewMessage(const ToAddress, Subject, Body: string): TMailMessage;
    function SendToFolder(const Message: string; out Problem: string): Boolean;
    function SendToRelay(Message: TMailMessage; out Problem: string): Boolean;
  public
    constructor Create;
    { 'smtp://host[:porta]', 'smtp+starttls://[utente[:parola]@]host…', 'smtps://…' oppure
      'dir:/percorso'. Solleva un'eccezione se non è valida; il testo non ripete mai l'utente né
      la parola d'ordine. }
    procedure SetTarget(const Target: string);
    { Un file PEM con altri certificati di cui fidarsi. Solleva un'eccezione se non si legge. }
    procedure SetCaFile(const FileName: string);
    { La parola d'ordine dell'utente scritto in --mail, quando arriva da un file o dall'ambiente. }
    procedure SetPassword(const Value: string);
    function HasPassword: Boolean;
    { '' se utente e parola d'ordine stanno insieme, altrimenti che cosa manca. }
    function AccountProblem: string;
    function Configured: Boolean;
    { Il messaggio completo (intestazioni e corpo), righe chiuse da CR LF. }
    function Compose(const ToAddress, Subject, Body: string): string;
    { Falso se la consegna non riesce: Problem dice perché (per il registro, non per il visitatore). }
    function Send(const ToAddress, Subject, Body: string; out Problem: string): Boolean;
    property From: string read FFrom write FFrom;
    property Folder: string read FFolder;
    property Host: string read FHost;
    property Port: Int read FPort;
    { 'smtp', 'smtp+starttls', 'smtps'; '' con una cartella o senza posta }
    function Scheme: string;
    property CaFile: string read FCaFile;
    property User: string read FUser;
    property TimeoutMs: Int read FTimeoutMs write FTimeoutMs;
  end;

{ Il motivo di una posta non partita, in italiano, dalle parti che dà la libreria. Place è
  'host:porta', per distinguere una connessione mai nata da una caduta a metà. }
function PspMailText(Fault: TMailFault; Code: Int; const Detail, Place: string): string;

implementation

function _FsRename(const OldPath, NewPath: string): Int32; external name '_FsRename';

function PspMailText(Fault: TMailFault; Code: Int; const Detail, Place: string): string;
var
  Said: string;
begin
  { ciò che ha risposto il relay: il codice, e il suo testo se c'è }
  Said := '';
  if Code > 0 then
  begin
    Said := ': risposta ' + IntToStr(Code);
    if Detail <> '' then
      Said := Said + ' (' + Detail + ')';
  end;
  case Fault of
    mfAddress: Result := 'indirizzo non valido';
    mfMessage: Result := 'messaggio non componibile (' + Detail + ')';
    mfConfig: Result := 'impostazioni sbagliate (' + Detail + ')';
    mfInsecure: Result := 'la parola d''ordine non si manda senza TLS';
    mfResolve: Result := 'nome dell''host non trovato';
    mfConnect:
      if Detail = Place then
        Result := 'connessione non riuscita'
      else
        Result := 'il server ha chiuso la connessione';
    mfTimeout: Result := 'il server non risponde (tempo massimo superato)';
    mfTls: Result := 'TLS non riuscito: ' + Detail;
    mfNoStartTls: Result := 'il server non offre STARTTLS' + Said;
    mfProtocol: Result := 'risposta che non è SMTP';
    mfGreeting: Result := 'saluto rifiutato' + Said;
    mfAuthUnsupported: Result := 'il server non offre un modo di entrare che conosciamo (PLAIN, LOGIN)';
    mfAuthRefused: Result := 'utente o parola d''ordine rifiutati' + Said;
    mfSender: Result := 'mittente rifiutato' + Said;
    mfRecipient:
      begin
        { il testo comincia con l'indirizzo: nel registro basta ciò che ha detto il relay }
        Said := ': risposta ' + IntToStr(Code);
        if Pos(' ', Detail) >= 0 then
          Said := Said + ' (' + Copy(Detail, Pos(' ', Detail) + 1, Length(Detail)) + ')';
        Result := 'destinatario rifiutato' + Said;
      end;
    mfTooLarge: Result := 'messaggio troppo grande per il server (' + Detail + ')';
    mfData: Result := 'messaggio rifiutato' + Said;
  else
    Result := 'errore non previsto';
  end;
end;

constructor TPspMailer.Create;
begin
  inherited Create();
  FFolder := '';
  FFrom := '';
  FHost := '';
  FPort := 25;
  FSecurity := msNone;
  FCaFile := '';
  FUser := '';
  FPassword := '';
  FTimeoutMs := PspMailTimeoutMs;
end;

function TPspMailer.Configured: Boolean;
begin
  Result := ((FFolder <> '') or (FHost <> '')) and (FFrom <> '');
end;

function TPspMailer.Scheme: string;
begin
  Result := '';
  if FHost = '' then
    Exit;
  case FSecurity of
    msStartTls: Result := 'smtp+starttls';
    msTls: Result := 'smtps';
  else
    Result := 'smtp';
  end;
end;

procedure TPspMailer.SetPassword(const Value: string);
begin
  FPassword := Value;
end;

function TPspMailer.HasPassword: Boolean;
begin
  Result := FPassword <> '';
end;

function TPspMailer.AccountProblem: string;
begin
  Result := '';
  if (FUser <> '') and (FPassword = '') then
    Result := '--mail: c''è l''utente ma manca la parola d''ordine (--mail-password-file, PSP_MAIL_PASSWORD, oppure utente:parola@host)'
  else if (FUser = '') and (FPassword <> '') then
    Result := '--mail: c''è una parola d''ordine ma manca l''utente (smtps://utente@host)';
end;

procedure TPspMailer.SetCaFile(const FileName: string);
var
  Path: string;
begin
  Path := PspRealPath(FileName);
  if (Path = '') or (GetFileKind(Path, True) <> fkFile) then
    raise Exception.Create('--mail-ca: il file non esiste: ' + FileName);
  FCaFile := Path;
end;

procedure TPspMailer.SetTarget(const Target: string);
const
  HostCharacters = 'abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789.-';
  Expected = '--mail: atteso smtp://host[:porta], smtp+starttls://[utente@]host[:porta] o smtps://[utente@]host[:porta]';
var
  Path, Rest, PortText, Shown, NewUser, NewPassword: string;
  Index, Colon, Number, Start, At: Int;
  Wanted: TMailSecurity;
  Probe: TSmtpClient;
begin
  Start := -1;
  if Copy(Target, 0, 7) = 'smtp://' then
  begin
    Start := 7;
    Wanted := msNone;
    Number := 25;
  end
  else if Copy(Target, 0, 8) = 'smtps://' then
  begin
    Start := 8;
    Wanted := msTls;
    Number := 465;
  end
  else if Copy(Target, 0, 16) = 'smtp+starttls://' then
  begin
    Start := 16;
    Wanted := msStartTls;
    Number := 587;
  end;
  if Start >= 0 then
  begin
    Rest := Copy(Target, Start, Length(Target) - Start);
    if (Rest = '') or (Pos('/', Rest) >= 0) then
      raise Exception.Create(Expected);
    { utente e parola d'ordine stanno prima dell'ultima @ }
    At := -1;
    for Index := 0 to Length(Rest) - 1 do
      if Rest[Index] = 64 then
        At := Index;
    NewUser := '';
    NewPassword := '';
    if At >= 0 then
    begin
      if Wanted = msNone then
        raise Exception.Create('--mail: utente e parola d''ordine solo sotto TLS (smtps:// o smtp+starttls://): in chiaro non si mandano');
      Rest := Copy(Rest, At + 1, Length(Rest) - At - 1);
    end;
    { da qui in poi i testi mostrano l'indirizzo senza l'utente e la parola d'ordine }
    Shown := Copy(Target, 0, Start) + Rest;
    Colon := -1;
    for Index := 0 to Length(Rest) - 1 do
      if Rest[Index] = 58 then
        Colon := Index;
    if Colon >= 0 then
    begin
      PortText := Copy(Rest, Colon + 1, Length(Rest) - Colon - 1);
      Number := 0;
      if (PortText = '') or (Length(PortText) > 5) then
        Number := -1
      else
        for Index := 0 to Length(PortText) - 1 do
          if (Number >= 0) and (PortText[Index] >= 48) and (PortText[Index] <= 57) then
            Number := Number * 10 + (PortText[Index] - 48)
          else
            Number := -1;
      if (Number < 1) or (Number > 65535) then
        raise Exception.Create('--mail: porta non valida in ' + Shown);
      Rest := Copy(Rest, 0, Colon);
    end;
    if Rest = '' then
      raise Exception.Create('--mail: nome dell''host non valido in ' + Shown);
    for Index := 0 to Length(Rest) - 1 do
      if Pos(Copy(Rest, Index, 1), HostCharacters) < 0 then
        raise Exception.Create('--mail: nome dell''host non valido in ' + Shown);
    if At >= 0 then
    begin
      { i segni scritti %XX li scioglie la libreria }
      Probe := TSmtpClient.Create();
      try
        Probe.Configure(Target);
      except
        on Refused: EMail do
          raise Exception.Create('--mail: utente o parola d''ordine scritti male in ' + Shown
            + ' (l''utente non può essere vuoto; il segno % si scrive %25)');
      end;
      NewUser := Probe.User;
      NewPassword := Probe.Password;
    end;
    FHost := Rest;
    FPort := Number;
    FSecurity := Wanted;
    FUser := NewUser;
    FPassword := NewPassword;
    FFolder := '';
    Exit;
  end;
  if Copy(Target, 0, 4) <> 'dir:' then
    raise Exception.Create('--mail: atteso smtp://host[:porta] oppure dir:/percorso');
  Path := PspRealPath(Copy(Target, 4, Length(Target) - 4));
  if (Path = '') or (GetFileKind(Path, True) <> fkDirectory) then
    raise Exception.Create('--mail: la cartella non esiste: ' + Copy(Target, 4, Length(Target) - 4));
  FFolder := Path;
  FHost := '';
  FSecurity := msNone;
  FUser := '';
  FPassword := '';
end;

function TPspMailer.NewMessage(const ToAddress, Subject, Body: string): TMailMessage;
begin
  Result := TMailMessage.Create();
  Result.From := FFrom;
  Result.AddTo(ToAddress);
  Result.Subject := Subject;
  Result.Text := Body;
end;

function TPspMailer.Compose(const ToAddress, Subject, Body: string): string;
begin
  Result := NewMessage(ToAddress, Subject, Body).Compose();
end;

function TPspMailer.Send(const ToAddress, Subject, Body: string; out Problem: string): Boolean;
var
  Message: TMailMessage;
begin
  Result := False;
  Problem := '';
  if not Configured() then
  begin
    Problem := 'posta non configurata';
    Exit;
  end;
  try
    Message := NewMessage(ToAddress, Subject, Body);
    if FHost <> '' then
      Result := SendToRelay(Message, Problem)
    else
      Result := SendToFolder(Message.Compose(), Problem);
  except
    on Refused: EMail do
      Problem := 'posta: ' + PspMailText(Refused.Fault, Refused.Code, Refused.Detail, '');
  end;
end;

function TPspMailer.SendToRelay(Message: TMailMessage; out Problem: string): Boolean;
var
  Client: TSmtpClient;
  Fault: TMailFault;
  Code: Int;
  Detail, Place: string;
begin
  Problem := '';
  { uno per messaggio: le pagine spediscono da più thread insieme }
  Client := TSmtpClient.Create();
  Client.Host := FHost;
  Client.Port := FPort;
  Client.Security := FSecurity;
  Client.CaFile := FCaFile;
  Client.User := FUser;
  Client.Password := FPassword;
  Client.ConnectTimeoutMs := FTimeoutMs;
  Client.IoTimeoutMs := FTimeoutMs;
  Result := Client.TrySend(Message, Fault, Code, Detail);
  if not Result then
  begin
    Place := FHost + ':' + IntToStr(FPort);
    Problem := 'posta, ' + Place + ': ' + PspMailText(Fault, Code, Detail, Place);
  end;
end;

function TPspMailer.SendToFolder(const Message: string; out Problem: string): Boolean;
var
  Name: string;
  Output: TFileOutputStream;
begin
  Result := False;
  Problem := '';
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
