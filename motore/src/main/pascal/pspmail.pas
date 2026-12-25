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
  SysUtils, StrUtils, Streams, IO.Files, Generics.Collections, mailkit.core, mailkit.message, mailkit.smtp, psppaths, psppassword, pspformat, psputil, pspmetrics;

const
  PspMailMaxBody = 262144;
  PspMailMaxSubject = 200;
  { una pagina non è un programma per spedire posta in massa }
  PspMailMaxPerPage = 5;
  { quanto si aspetta il relay: la connessione, e poi ogni sua risposta }
  PspMailTimeoutMs = 5000;
  { oltre al destinatario: copie e copie nascoste, insieme }
  PspMailMaxCopies = 10;
  PspMailMaxAttachments = 5;
  { tutti gli allegati di un messaggio, prima della codifica (che li allunga di un terzo) }
  PspMailMaxAttachedBytes = 10485760;
  PspMailMaxFileName = 100;

type
  { Ciò che una pagina o un controller preparano per il prossimo messaggio: una versione HTML, a
    chi rispondere, copie, allegati. Ogni metodo solleva un'eccezione, col motivo, se ciò che
    riceve non va: sono errori di chi scrive la pagina, non del visitatore. }
  TPspMailDraft = class
  private
    FReplyTo, FHtml: string;
    FCc, FBcc, FNames, FTypes, FContents: TList<String>;
    FAttachedBytes: Int;
    procedure AddCopy(List: TList<String>; const Address: string);
  public
    constructor Create;
    procedure SetHtml(const Html: string);
    procedure SetReplyTo(const Address: string);
    procedure AddCc(const Address: string);
    procedure AddBcc(const Address: string);
    { Name è il nome mostrato a chi riceve; ContentType 'tipo/sottotipo' ('' = dall'estensione
      del nome, e se non la si conosce application/octet-stream). }
    procedure Attach(const Name, ContentType, Content: string);
    { Per la coda dei lavori: gli allegati in coda non stanno; il resto si mette in fila in Parts
      (HTML, a chi rispondere, quante copie e quali, quante nascoste e quali). }
    function HasAttachments: Boolean;
    procedure Pack(Parts: TList<String>);
    { Riporta tutto nel messaggio della libreria. }
    procedure ApplyTo(Message: TMailMessage);
    { La riga Bcc per chi legge i file di una cartella; '' senza copie nascoste. }
    function BccLine: string;
  end;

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
    function NewMessage(const ToAddress, Subject, Body: string; Draft: TPspMailDraft): TMailMessage;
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
    { Lo stesso, con ciò che è stato preparato (Draft può essere nil). In una cartella le copie
      nascoste sono una riga Bcc in testa al file: lì non c'è una busta che le porti. }
    function SendWith(const ToAddress, Subject, Body: string; Draft: TPspMailDraft; out Problem: string): Boolean;
    function ComposeWith(const ToAddress, Subject, Body: string; Draft: TPspMailDraft): string;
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

{ Una lettera in un testo solo, per la coda dei lavori (senza allegati), e ripresa: Unpack dà falso
  se il testo non è una lettera scritta da Pack. Draft non è mai nil dopo un Unpack riuscito. }
function PspMailPack(const Recipient, Subject, Body: string; Draft: TPspMailDraft): string;
function PspMailUnpack(const Text: string; out Recipient, Subject, Body: string; out Draft: TPspMailDraft): Boolean;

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

{ Il tipo di un allegato dal nome del file: quello dei file statici senza il charset. }
function TypeFromName(const Name: string): string;
var
  Dot, Index, Semicolon: Int;
begin
  Result := '';
  Dot := -1;
  for Index := 0 to Length(Name) - 1 do
    if Name[Index] = 46 then
      Dot := Index;
  if Dot >= 0 then
    Result := PspMimeType(LowerCase(Copy(Name, Dot, Length(Name) - Dot)));
  Semicolon := Pos(';', Result);
  if Semicolon >= 0 then
    Result := Copy(Result, 0, Semicolon);
  if Result = '' then
    Result := 'application/octet-stream';
end;

{ 'tipo/sottotipo', con lettere, cifre e pochi segni: finisce in un'intestazione. }
function ContentTypeOk(const ContentType: string): Boolean;
var
  Index, Slashes: Int;
  Code: Byte;
begin
  Slashes := 0;
  Result := (ContentType <> '') and (Length(ContentType) <= 100);
  for Index := 0 to Length(ContentType) - 1 do
  begin
    Code := ContentType[Index];
    if Code = 47 then
      Slashes := Slashes + 1
    else if not (((Code >= 48) and (Code <= 57)) or ((Code >= 65) and (Code <= 90)) or ((Code >= 97) and (Code <= 122))
        or (Code = 45) or (Code = 46) or (Code = 43) or (Code = 95)) then
      Result := False;
  end;
  if Slashes <> 1 then
    Result := False;
  if Result and ((ContentType[0] = 47) or (ContentType[Length(ContentType) - 1] = 47)) then
    Result := False;
end;

function TPspMailDraft.HasAttachments: Boolean;
begin
  Result := FNames.Count > 0;
end;

procedure TPspMailDraft.Pack(Parts: TList<String>);
var
  Index: Int;
begin
  Parts.Add(FHtml);
  Parts.Add(FReplyTo);
  Parts.Add(IntToStr(FCc.Count));
  for Index := 0 to FCc.Count - 1 do
    Parts.Add(FCc[Index]);
  Parts.Add(IntToStr(FBcc.Count));
  for Index := 0 to FBcc.Count - 1 do
    Parts.Add(FBcc[Index]);
end;

{ Una lettera in un testo solo: ogni parte con la sua lunghezza davanti («5:ciao!»). }
function PspMailPack(const Recipient, Subject, Body: string; Draft: TPspMailDraft): string;
var
  Parts: TList<String>;
  Index: Int;
begin
  Parts := TList<String>.Create();
  Parts.Add('m1');
  Parts.Add(Recipient);
  Parts.Add(Subject);
  Parts.Add(Body);
  if Draft <> nil then
    Draft.Pack(Parts)
  else
  begin
    Parts.Add('');
    Parts.Add('');
    Parts.Add('0');
    Parts.Add('0');
  end;
  Result := '';
  for Index := 0 to Parts.Count - 1 do
    Result := Result + IntToStr(Length(Parts[Index])) + ':' + Parts[Index];
end;

function NextPart(const Text: string; var Position: Int; out Part: string): Boolean;
var
  Size: Int;
begin
  Part := '';
  Size := 0;
  Result := False;
  while Position < Length(Text) do
  begin
    if Text[Position] = 58 then
    begin
      Position := Position + 1;
      if Position + Size > Length(Text) then
        Exit;
      Part := Copy(Text, Position, Size);
      Position := Position + Size;
      Result := True;
      Exit;
    end;
    if (Text[Position] < 48) or (Text[Position] > 57) or (Size > 100000000) then
      Exit;
    Size := Size * 10 + (Text[Position] - 48);
    Position := Position + 1;
  end;
end;

{ Un numero piccolo scritto in cifre; -1 se non lo è. }
function SmallNumber(const Text: string): Int;
var
  Index: Int;
begin
  if (Text = '') or (Length(Text) > 3) then
    Exit(-1);
  Result := 0;
  for Index := 0 to Length(Text) - 1 do
  begin
    if (Text[Index] < 48) or (Text[Index] > 57) then
      Exit(-1);
    Result := Result * 10 + (Text[Index] - 48);
  end;
end;

function PspMailUnpack(const Text: string; out Recipient, Subject, Body: string; out Draft: TPspMailDraft): Boolean;
var
  Position, Copies, Index, Group: Int;
  Part, Html, ReplyTo: string;
  Built: TPspMailDraft;
begin
  Recipient := '';
  Subject := '';
  Body := '';
  Draft := nil;
  Result := False;
  Position := 0;
  if not NextPart(Text, Position, Part) or (Part <> 'm1') then
    Exit;
  if not NextPart(Text, Position, Recipient) or not NextPart(Text, Position, Subject) or not NextPart(Text, Position, Body) then
    Exit;
  if not NextPart(Text, Position, Html) or not NextPart(Text, Position, ReplyTo) then
    Exit;
  Built := TPspMailDraft.Create();
  try
    if Html <> '' then
      Built.SetHtml(Html);
    if ReplyTo <> '' then
      Built.SetReplyTo(ReplyTo);
    for Group := 1 to 2 do
    begin
      if not NextPart(Text, Position, Part) then
        Exit;
      Copies := SmallNumber(Part);
      if Copies < 0 then
        Exit;
      for Index := 1 to Copies do
      begin
        if not NextPart(Text, Position, Part) then
          Exit;
        if Group = 1 then
          Built.AddCc(Part)
        else
          Built.AddBcc(Part);
      end;
    end;
  except
    on E: Exception do
      Exit;
  end;
  if Position <> Length(Text) then
    Exit;
  Draft := Built;
  Result := True;
end;

constructor TPspMailDraft.Create;
begin
  inherited Create();
  FReplyTo := '';
  FHtml := '';
  FCc := TList<String>.Create();
  FBcc := TList<String>.Create();
  FNames := TList<String>.Create();
  FTypes := TList<String>.Create();
  FContents := TList<String>.Create();
  FAttachedBytes := 0;
end;

procedure TPspMailDraft.SetHtml(const Html: string);
begin
  if Length(Html) > PspMailMaxBody then
    raise Exception.Create('HTML oltre ' + IntToStr(PspMailMaxBody div 1024) + ' KB');
  FHtml := Html;
end;

procedure TPspMailDraft.SetReplyTo(const Address: string);
begin
  if not PspIsEmail(Address) then
    raise Exception.Create('indirizzo non valido');
  FReplyTo := Address;
end;

procedure TPspMailDraft.AddCopy(List: TList<String>; const Address: string);
begin
  if not PspIsEmail(Address) then
    raise Exception.Create('indirizzo non valido');
  if FCc.Count + FBcc.Count >= PspMailMaxCopies then
    raise Exception.Create('al più ' + IntToStr(PspMailMaxCopies) + ' copie per messaggio');
  List.Add(Address);
end;

procedure TPspMailDraft.AddCc(const Address: string);
begin
  AddCopy(FCc, Address);
end;

procedure TPspMailDraft.AddBcc(const Address: string);
begin
  AddCopy(FBcc, Address);
end;

procedure TPspMailDraft.Attach(const Name, ContentType, Content: string);
var
  Index: Int;
  Wanted: string;
begin
  if (Name = '') or (Length(Name) > PspMailMaxFileName) then
    raise Exception.Create('nome dell''allegato vuoto o più lungo di ' + IntToStr(PspMailMaxFileName) + ' byte');
  for Index := 0 to Length(Name) - 1 do
    if (Name[Index] < 32) or (Name[Index] = 127) or (Name[Index] = 47) or (Name[Index] = 92) or (Name[Index] = 34) then
      raise Exception.Create('il nome dell''allegato non può contenere barre, virgolette o caratteri di controllo');
  Wanted := ContentType;
  if Wanted = '' then
    Wanted := TypeFromName(Name);
  if not ContentTypeOk(Wanted) then
    raise Exception.Create('tipo dell''allegato non valido (atteso tipo/sottotipo, come application/pdf)');
  if FNames.Count >= PspMailMaxAttachments then
    raise Exception.Create('al più ' + IntToStr(PspMailMaxAttachments) + ' allegati per messaggio');
  if FAttachedBytes + Length(Content) > PspMailMaxAttachedBytes then
    raise Exception.Create('allegati oltre ' + IntToStr(PspMailMaxAttachedBytes div 1048576) + ' MB in tutto');
  FAttachedBytes := FAttachedBytes + Length(Content);
  FNames.Add(Name);
  FTypes.Add(Wanted);
  FContents.Add(Content);
end;

procedure TPspMailDraft.ApplyTo(Message: TMailMessage);
var
  Index: Int;
begin
  Message.ReplyTo := FReplyTo;
  Message.Html := FHtml;
  for Index := 0 to FCc.Count - 1 do
    Message.AddCc(FCc[Index]);
  for Index := 0 to FBcc.Count - 1 do
    Message.AddBcc(FBcc[Index]);
  for Index := 0 to FNames.Count - 1 do
    Message.Attach(FNames[Index], FTypes[Index], FContents[Index]);
end;

function TPspMailDraft.BccLine: string;
var
  Index: Int;
begin
  Result := '';
  for Index := 0 to FBcc.Count - 1 do
  begin
    if Index > 0 then
      Result := Result + ', ';
    Result := Result + '<' + FBcc[Index] + '>';
  end;
  if Result <> '' then
    Result := 'Bcc: ' + Result + #13#10;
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

function TPspMailer.NewMessage(const ToAddress, Subject, Body: string; Draft: TPspMailDraft): TMailMessage;
begin
  Result := TMailMessage.Create();
  Result.From := FFrom;
  Result.AddTo(ToAddress);
  Result.Subject := Subject;
  Result.Text := Body;
  if Draft <> nil then
    Draft.ApplyTo(Result);
end;

function TPspMailer.Compose(const ToAddress, Subject, Body: string): string;
begin
  Result := NewMessage(ToAddress, Subject, Body, nil).Compose();
end;

function TPspMailer.ComposeWith(const ToAddress, Subject, Body: string; Draft: TPspMailDraft): string;
begin
  Result := NewMessage(ToAddress, Subject, Body, Draft).Compose();
end;

function TPspMailer.Send(const ToAddress, Subject, Body: string; out Problem: string): Boolean;
begin
  Result := SendWith(ToAddress, Subject, Body, nil, Problem);
end;

function TPspMailer.SendWith(const ToAddress, Subject, Body: string; Draft: TPspMailDraft; out Problem: string): Boolean;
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
    Message := NewMessage(ToAddress, Subject, Body, Draft);
    if FHost <> '' then
      Result := SendToRelay(Message, Problem)
    else if Draft <> nil then
      Result := SendToFolder(Draft.BccLine() + Message.Compose(), Problem)
    else
      Result := SendToFolder(Message.Compose(), Problem);
  except
    on Refused: EMail do
      Problem := 'posta: ' + PspMailText(Refused.Fault, Refused.Code, Refused.Detail, '');
  end;
  PspCountMail(Result);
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
