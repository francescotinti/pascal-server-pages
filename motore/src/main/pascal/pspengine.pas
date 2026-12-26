{ Il motore delle pagine: traduce la pagina (psptranslate), la fa leggere
  all'interprete (pspscript), tiene il risultato in cache finché nessuno dei file coinvolti
  cambia, e la esegue con gli oggetti Request, Response e Server della richiesta.

  Un membro che la versione per Free Pascal (ramo fpc) aveva e questa non ha dà un errore che lo
  dice chiaramente (elenco in doc/TECNICO.md). }
unit pspengine;

interface

uses
  SysUtils, StrUtils, Generics.Collections, IO.Files, psplock, psptranslate, psppaths, pspcache,
  pspscript, psppassword, pspratelimit, pspformat, pspdate, psphttp, pspsession, pspdb, pspnumber, psputil, pspvalid, pspmail, pspmultipart, pspupload, pspimageinfo, pspimage, pspbean, pspjobqueue, pspdispatch, pspqr, psplog, logkit.event, logkit.logger, basedb.connection;

const
  PspMaxIncludeBytes = 1048576;
  PspDefaultContentType = 'text/html; charset=utf-8';

type
  { Ciò che il motore deve sapere della richiesta. }
  TPspPageRequest = class
  public
    Method, Path, QueryString: string;
    { Query dall'indirizzo, Form dal corpo di un modulo inviato, Cookies dall'intestazione;
      Headers con i nomi in minuscolo. }
    Query, Form, Cookies, Headers: TPspPairs;
    { il corpo della richiesta com'è arrivato (i campi di un modulo o di un corpo JSON sono già in Form) }
    Body: string;
    constructor Create;
    function Header(const Name: string): string;
  public
    { l'indirizzo del visitatore: REMOTE_ADDR }
    RemoteAddr: string;
    { l'identificativo della richiesta (X-Request-Id): '' fuori dal server }
    RequestId: string;
    { i file caricati con un modulo multipart/form-data, in memoria fino alla fine della richiesta }
    Uploads: TList<TPspUpload>;
  end;

  { Ciò che la pagina produce. }
  TPspPageResponse = class
  public
    StatusCode: Int;
    StatusText: string;
    ContentType: string;
    HeaderNames, HeaderValues: TList<String>;
    { I cookie da mandare, ognuno già scritto come va nell'intestazione Set-Cookie. }
    CookieNames, CookieLines: TList<String>;
    Body: string;
    { Response.SendFile: il file della cartella dei caricati da mandare al posto del corpo }
    SendFilePath, SendFileName: string;
    SendFileInline: Boolean;
    { Vero se la richiesta era per un file o una pagina della radice sotto una regola <protect>,
      e le regole la lasciano passare: il server li serve, e di questa risposta non usa altro. }
    GatePassed: Boolean;
    constructor Create;
    procedure SetHeader(const Name, Value: string);
    procedure SetCookieLine(const Name, Line: string);
  end;

  TPspFileStamp = record
    Millis, Size: Int64;
  end;

  { Una pagina letta e controllata, con i file da cui dipende. }
  TPspCachedPage = class
  public
    Code: TPspCode;
    Translation: TPspTranslation;
    UsesPrelude: Boolean;
    FileNames: TList<String>;
    Stamps: TList<TPspFileStamp>;
  end;

  { Un indirizzo con parametri: un modello come /prodotto/(id fra graffe) e la pagina a cui porta. }
  TPspRoute = class
  public
    Pattern, Target: string;
    Compiled: TPspPattern;
  end;

  TPspEngine = class
  private
    FRoutes: TList<TPspRoute>;
    { trova ed esegue i controller registrati dal programma: i loro indirizzi vengono prima di
      quelli di global.psp }
    FDispatcher: TPspDispatcher;
    FViewRoot: string;
    FDevMode: Boolean;
    FRoutesOpen: Boolean;
    { la connessione della migrazione in corso (RenderMigration); nil altrimenti }
    FLentDb: TDbConnection;
    FPublicUrl: string;
    FUploadDir: string;
    FMailer: TPspMailer;
    FRoot: string;
    FLock: TPspLock;
    FPages: TOrderedDictionary<string, TPspCachedPage>;
    FRateLimiter: TPspRateLimiter;
    FSessions: TPspSessionStore;
    FApplication: TPspApplicationStore;
    FDatabases: TPspDbRegistry;
    function ShownName(const FileName: string): string;
    function IsFresh(Page: TPspCachedPage; UsesPrelude: Boolean): Boolean;
    function Load(const FileName, Base: string; Host: TPspHost): TPspCachedPage;
    function NewRoute(const Pattern, Target: string): TPspRoute;
    procedure RunPage(const FileName: string; Controller: TPspControllerEntry;
      Request: TPspPageRequest; Response: TPspPageResponse);
  public
    MaxSteps: Int64;
    MaxOutput: Int;
    { Per i test: quante volte una pagina è stata tradotta e letta (non presa dalla cache). }
    Compilations: Int;
    { quante pagine compilate sono tenute da parte (per le misure: si legge senza lucchetto) }
    CachedPages: Int;
    { Root è la radice del sito, come percorso reale; '' confina le inclusioni… a nulla. }
    constructor Create(const Root: string);
    { Esegue la pagina FileName (percorso reale) e riempie Response. Solleva EPspError. }
    procedure Render(const FileName: string; Request: TPspPageRequest; Response: TPspPageResponse);
    { Esegue un controller (pspbean), poi la vista che ha scelto, se ne ha scelta una. }
    procedure RenderController(Controller: TPspControllerEntry; Request: TPspPageRequest;
      Response: TPspPageResponse);
    { Il controller registrato per quell'indirizzo, coi parametri in Params; nil se non ce n'è. }
    function MatchController(const RawPath: string; Params: TPspPairs): TPspControllerEntry;
    { Lo stesso per un metodo HTTP: sceglie anche fra le azioni (AddAction). nil con Allowed non
      vuoto = l'indirizzo c'è ma non per quel metodo (405, e Allowed va nell'intestazione Allow). }
    function FindController(const Method, RawPath: string; Params: TPspPairs; out Allowed: string): TPspControllerEntry;
    { Il dispatcher di questo motore (pspdispatch): la classe si sceglie con PspSetDispatcher. }
    property Dispatcher: TPspDispatcher read FDispatcher;
    { La cartella delle viste dei controller (--views), fuori dalla radice: '' se non c'è. Le
      inclusioni delle viste restano lì dentro, e il before.psp che le precede è il suo. }
    property ViewRoot: string read FViewRoot write FViewRoot;
    { Vero con --dev: i controller lo chiedono con DevMode. }
    property DevMode: Boolean read FDevMode write FDevMode;
    { Esegue il codice d'avvio del sito (global.psp): solo durante questa esecuzione le pagine
      possono definire indirizzi con Server.Route. Quelli definiti prima sono dimenticati. }
    procedure RenderStartup(const FileName: string);
    { Una migrazione scritta come pagina (un file .psp nella cartella delle migrazioni): eseguita
      come il codice d'avvio, senza richiesta e senza risposta; DB, per la base di Connection, usa
      quella connessione e la sua transazione. Un errore esce come eccezione. Solo all'avvio,
      prima di servire richieste. }
    procedure RenderMigration(const FileName: string; Connection: TDbConnection);
    { Indirizzi con parametri. AddRoute solleva un'eccezione se il modello o la pagina non sono
      validi. MatchRoute: se RawPath (il percorso com'è arrivato, con i suoi %XX) corrisponde a
      un modello restituisce la pagina (indirizzo dalla radice) e i parametri, già decodificati. }
    procedure AddRoute(const Pattern, Target: string);
    function MatchRoute(const RawPath: string; out Target: string; Params: TPspPairs): Boolean;
    function RouteCount: Int;
    { L'indirizzo pubblico del sito (--public-url), per Server.PublicUrl: '' se non è stato dato.
      Solleva un'eccezione se non è nella forma di PspPublicUrl. }
    procedure SetPublicUrl(const Value: string);
    property PublicUrl: string read FPublicUrl;
    { La cartella dei file caricati (--uploads): '' se il server non ne ha una. }
    property UploadDir: string read FUploadDir write FUploadDir;
    property RoutesOpen: Boolean read FRoutesOpen;
    { La posta di Server.SendMail: si configura all'avvio (--mail, --mail-from). }
    property Mailer: TPspMailer read FMailer;
    property RateLimiter: TPspRateLimiter read FRateLimiter;
    property Sessions: TPspSessionStore read FSessions;
    property Application: TPspApplicationStore read FApplication;
    { Le basi di dati che le pagine possono usare: si riempie all'avvio (--db). }
    property Databases: TPspDbRegistry read FDatabases;
    property Root: string read FRoot;
    { Server.Asset: Name (stile.css, /img/logo.png) seguito da ?v= e dalla versione che il file ha
      adesso. Errore se non è un file che il sito serve. }
    function AssetAddress(const Name: string): string;
  end;

function PspUrlEncode(const Text: string): string;
function PspUrlDecode(const Text: string): string;
{ L'indirizzo pubblico del sito in forma normale: schema http o https, nome dell'host in
  minuscolo, porta facoltativa, niente percorso né barra finale. Solleva un'eccezione se non è
  così: finisce nelle pagine e nella posta, e non deve poter contenere altro. }
function PspPublicUrl(const Value: string): string;
{ L'indirizzo del visitatore. Senza TrustProxy è quello della connessione. Con TrustProxy è
  l'ultimo di X-Forwarded-For (quello aggiunto dal proxy più vicino: i precedenti li scrive chi
  vuole), purché abbia la forma di un indirizzo; altrimenti resta quello della connessione. }
function PspClientAddress(const Connection, ForwardedFor: string; TrustProxy: Boolean): string;
{ I controlli su un messaggio prima di spedirlo, gli stessi per una pagina, un controller e un
  lavoro in sottofondo: un'eccezione che comincia con Who se qualcosa non va. }
procedure PspCheckMail(Engine: TPspEngine; const Who, Recipient, Subject, Body: string);

implementation

{ ------------------------------------------------------------------ utilità }

function PspUrlEncode(const Text: string): string;
const
  HexDigits = '0123456789ABCDEF';
var
  Builder: TStringBuilder;
  Position, Code: Int;
begin
  Builder := TStringBuilder.Create();
  for Position := 0 to Length(Text) - 1 do
  begin
    Code := Text[Position];
    if ((Code >= 65) and (Code <= 90)) or ((Code >= 97) and (Code <= 122)) or ((Code >= 48) and (Code <= 57))
      or (Code = 45) or (Code = 95) or (Code = 46) or (Code = 126) then
      Builder.AppendByte(UInt8(Code))
    else
    begin
      Builder.AppendByte(37);
      Builder.AppendByte(HexDigits[Code div 16]);
      Builder.AppendByte(HexDigits[Code mod 16]);
    end;
  end;
  Result := Builder.ToString();
end;

function PspUrlDecode(const Text: string): string;
var
  Builder: TStringBuilder;
  Position: Int;
  Number: Int64;
begin
  Builder := TStringBuilder.Create();
  Position := 0;
  while Position < Length(Text) do
  begin
    if Text[Position] = 43 then
      Builder.AppendByte(32)
    else if (Text[Position] = 37) and (Position + 2 < Length(Text))
      and PspParseInteger('$' + Copy(Text, Position + 1, 2), Number) then
    begin
      Builder.AppendByte(UInt8(Number));
      Position := Position + 2;
    end
    else
      Builder.AppendByte(Text[Position]);
    Inc(Position);
  end;
  Result := Builder.ToString();
end;

function GetStamp(const FileName: string; out Stamp: TPspFileStamp): Boolean;
begin
  Stamp.Millis := 0;
  Stamp.Size := 0;
  Result := GetFileKind(FileName, True) = fkFile;
  if Result then
  begin
    Stamp.Millis := GetModifiedMillis(FileName);
    Stamp.Size := FileSize(FileName);
  end;
end;

procedure CheckHeaderText(const What, Text: string);
var
  Position: Int;
begin
  for Position := 0 to Length(Text) - 1 do
    if (Text[Position] = 0) or (Text[Position] = 10) or (Text[Position] = 13) then
      raise Exception.Create(What + ': caratteri di controllo non ammessi');
end;

{ Il nome di un'intestazione: lettere, cifre e pochi segni, come vuole HTTP. }
procedure CheckToken(const What, Text: string);
var
  Position, Code: Int;
  Fine: Boolean;
begin
  if Text = '' then
    raise Exception.Create(What + ': nome vuoto');
  for Position := 0 to Length(Text) - 1 do
  begin
    Code := Text[Position];
    Fine := ((Code >= 65) and (Code <= 90)) or ((Code >= 97) and (Code <= 122)) or ((Code >= 48) and (Code <= 57))
      or (Code = 45) or (Code = 95);
    if not Fine then
      raise Exception.Create(What + ': nome non valido');
  end;
end;

procedure NeedCount(Args: TList<TPspValue>; Count: Int; const What: string);
begin
  if Args.Count <> Count then
    raise Exception.Create(What + ': attesi ' + IntToStr(Count) + ' argomenti, trovati ' + IntToStr(Args.Count));
end;

function TextArg(Args: TList<TPspValue>; Index: Int; const What: string): string; forward;

{ QrCode delle pagine: il livello di correzione è «M» se non lo si dice; quattro punti per quadretto. }
function QrPage(Args: TList<TPspValue>): string;
var
  Level: TPspQrLevel;
begin
  Level := qlMedium;
  if (Args.Count = 2) and not PspQrLevelOf(TextArg(Args, 1, 'QrCode'), Level) then
    raise Exception.Create('QrCode: livello di correzione L, M, Q o H');
  try
    Result := PspQrSvg(TextArg(Args, 0, 'QrCode'), Level, 4);
  except
    on Problem: Exception do
      raise Exception.Create('QrCode: ' + Problem.Message);
  end;
end;

{ Un valore «variante» (di Session o Application) passato a un oggetto prende il tipo che serve
  e lo tiene: chi legge poi Args[Index] trova il valore già convertito. }
function TextArg(Args: TList<TPspValue>; Index: Int; const What: string): string;
begin
  if Args[Index].Loose and ((Args[Index].Kind = vkInteger) or (Args[Index].Kind = vkFloat)
    or (Args[Index].Kind = vkBoolean) or (Args[Index].Kind = vkString)) then
    Args[Index] := PspText(PspValueText(Args[Index]));
  if Args[Index].Kind <> vkString then
    raise Exception.Create(What + ': l''argomento ' + IntToStr(Index + 1) + ' dev''essere una stringa');
  Result := Args[Index].Text;
end;

function IntegerArg(Args: TList<TPspValue>; Index: Int; const What: string): Int64;
var
  Whole: Int64;
begin
  if Args[Index].Loose and PspLooseToInteger(Args[Index], Whole) then
    Args[Index] := PspInteger(Whole);
  if Args[Index].Kind <> vkInteger then
    raise Exception.Create(What + ': l''argomento ' + IntToStr(Index + 1) + ' dev''essere un intero');
  Result := Args[Index].IntValue;
end;

{ Un numero reale; un intero vale come reale, come nelle pagine. }
function FloatArg(Args: TList<TPspValue>; Index: Int; const What: string): Float64;
var
  Whole: Int64;
begin
  if Args[Index].Loose and (Args[Index].Kind <> vkFloat) and PspLooseToInteger(Args[Index], Whole) then
    Args[Index] := PspInteger(Whole);
  if Args[Index].Kind = vkFloat then
    Result := Args[Index].FloatValue
  else if Args[Index].Kind = vkInteger then
    Result := Args[Index].IntValue
  else
    raise Exception.Create(What + ': l''argomento ' + IntToStr(Index + 1) + ' dev''essere un numero');
end;

procedure NotYet(const What: string);
begin
  raise Exception.Create(What + ' non c''è ancora in questa versione');
end;

function IsOneOf(const Name: string; const Names: string): Boolean;
begin
  Result := Pos(' ' + Name + ' ', Names) >= 0;
end;

{ ------------------------------------------------------------------ richiesta e risposta }

constructor TPspPageRequest.Create;
begin
  inherited Create();
  Method := 'GET';
  Path := '/';
  QueryString := '';
  Query := TPspPairs.Create();
  Form := TPspPairs.Create();
  Cookies := TPspPairs.Create();
  Headers := TPspPairs.Create();
  Uploads := TList<TPspUpload>.Create();
end;

function TPspPageRequest.Header(const Name: string): string;
begin
  Result := Headers.First(LowerCase(Name));
end;

constructor TPspPageResponse.Create;
begin
  inherited Create();
  StatusCode := 200;
  StatusText := 'OK';
  ContentType := PspDefaultContentType;
  HeaderNames := TList<String>.Create();
  HeaderValues := TList<String>.Create();
  CookieNames := TList<String>.Create();
  CookieLines := TList<String>.Create();
  Body := '';
end;

{ Un'intestazione che c'è una volta sola: la nuova prende il posto della vecchia. }
procedure TPspPageResponse.SetHeader(const Name, Value: string);
var
  Index: Int;
begin
  for Index := 0 to HeaderNames.Count - 1 do
    if HeaderNames[Index] = Name then
    begin
      HeaderValues[Index] := Value;
      Exit;
    end;
  HeaderNames.Add(Name);
  HeaderValues.Add(Value);
end;

procedure TPspPageResponse.SetCookieLine(const Name, Line: string);
var
  Index: Int;
begin
  for Index := 0 to CookieNames.Count - 1 do
    if CookieNames[Index] = Name then
    begin
      CookieNames.Delete(Index);
      CookieLines.Delete(Index);
      Break;
    end;
  CookieNames.Add(Name);
  CookieLines.Add(Line);
end;

procedure CheckCookieValue(const Value: string);
var
  Position, Code: Int;
begin
  for Position := 0 to Length(Value) - 1 do
  begin
    Code := Value[Position];
    if (Code <= 32) or (Code = 34) or (Code = 44) or (Code = 59) or (Code = 92) or (Code = 127) then
      raise Exception.Create('cookie: valore con caratteri non ammessi (usa Server.URLEncode)');
  end;
end;

{ ------------------------------------------------------------------ oggetti delle pagine }

type
  { Una richiesta in corso: ciò che gli oggetti della pagina toccano. }
  TPageRun = class
  public
    Engine: TPspEngine;
    Request: TPspPageRequest;
    Response: TPspPageResponse;
    Execution: TPspExecution;
    { La sessione del visitatore: '' finché non ne ha una. NewSessionId, se non vuoto, è
      l'identificativo da mandargli nel cookie (nata o cambiata in questa richiesta). }
    SessionId, NewSessionId: string;
    { Il valore del cookie PSPCSRF usato in questa richiesta per chi non ha una sessione. }
    CsrfSeed: string;
    { Quante volte la pagina ha preso Application.Lock senza rilasciarlo. }
    AppLocks: Int;
    MailsSent: Int;
    { Ciò che la pagina ha preparato per il prossimo SendMail (HTML, copie, allegati): nil finché non serve. }
    MailDraft: TPspMailDraft;
    { I nomi dei file della cartella dei caricati, letti una volta per pagina: nil finché non servono. }
    UploadNames: TList<String>;
    { I messaggi «flash»: quelli arrivati dalla richiesta di prima (nil finché non si leggono) e
      quelli lasciati per la prossima. }
    FlashIn, FlashOut: TPspPairs;
    { I dati della pagina: nil finché non usa DB. }
    Db: TPspDbSession;
    { I dati degli oggetti del sito, a parte da quelli della pagina: nil finché non servono. }
    BeanDb: TPspDbSession;
    { Ciò che gli oggetti del sito vedono di questa pagina. }
    BeanContext: TPspBeanContext;
    { Per i controller: ciò che hanno scritto (va prima di ciò che scrive la vista), la vista
      scelta, e se la risposta è già decisa (Redirect, SendFile, un intercettore che ferma). }
    Early, ViewName, ControllerName: string;
    Ended: Boolean;
    Host: TPspHost;
    { Il logger della pagina (Log.Info): il suo nome, lui (nil finché non serve), quante righe ha
      già scritto questa esecuzione. }
    LogName: string;
    PageLogger: TLogger;
    LogCount: Int;
    function NeedLogger: TLogger;
    procedure LogText(Level: TLogLevel; const Text: string);
    procedure ClearOutput;
    function CsrfToken: string;
    function CheckCsrf(const Offered: string): Boolean;
    function OnceToken: string;
    function CheckOnce(const Offered: string): Boolean;
    function SendMail(const Who, Recipient, Subject, Body: string): Boolean;
    procedure SendMailLater(const Who: string; Session: TPspDbSession; const Recipient, Subject, Body: string);
    procedure MailPrepare(const Who, What, First, Second, Third: string);
    procedure RenewSession;
    function ServerVariable(const Name: string): string;
    function NeedDb: TPspDbSession;
    procedure SessionPut(const Name: string; const Value: TPspValue);
    procedure FlashLoad;
    function FlashRead(const Name: string): string;
    procedure FlashWrite(const Name, Value: string);
  end;

  TPageObject = class(TPspHostObject)
  public
    Run: TPageRun;
  end;

  TRequestObject = class(TPageObject)
  public
    function HasMember(const Member: string): Boolean; override;
    function Invoke(const Member: string; Args: TList<TPspValue>; IsAssignment: Boolean): TPspValue; override;
  end;

  TResponseObject = class(TPageObject)
  public
    function HasMember(const Member: string): Boolean; override;
    function Invoke(const Member: string; Args: TList<TPspValue>; IsAssignment: Boolean): TPspValue; override;
  end;

  { Log: ciò che la pagina scrive nei registri del server. }
  TLogObject = class(TPageObject)
  public
    function HasMember(const Member: string): Boolean; override;
    function Invoke(const Member: string; Args: TList<TPspValue>; IsAssignment: Boolean): TPspValue; override;
  end;

  TServerObject = class(TPageObject)
  public
    function HasMember(const Member: string): Boolean; override;
    function Invoke(const Member: string; Args: TList<TPspValue>; IsAssignment: Boolean): TPspValue; override;
  end;

  TFunctionsObject = class(TPageObject)
  public
    function HasMember(const Member: string): Boolean; override;
    function Invoke(const Member: string; Args: TList<TPspValue>; IsAssignment: Boolean): TPspValue; override;
  end;

  TSessionObject = class(TPageObject)
  public
    function AcceptsPageObjects: Boolean; override;
    function HasMember(const Member: string): Boolean; override;
    function Invoke(const Member: string; Args: TList<TPspValue>; IsAssignment: Boolean): TPspValue; override;
  end;

  TApplicationObject = class(TPageObject)
  public
    function AcceptsPageObjects: Boolean; override;
    function HasMember(const Member: string): Boolean; override;
    function Invoke(const Member: string; Args: TList<TPspValue>; IsAssignment: Boolean): TPspValue; override;
  end;

  TDbObject = class(TPageObject)
  public
    function HasMember(const Member: string): Boolean; override;
    function Invoke(const Member: string; Args: TList<TPspValue>; IsAssignment: Boolean): TPspValue; override;
  end;

  { Ciò che DB.Query restituisce: una variabile di tipo TPspQuery. L'istruzione è della sessione
    dei dati, che la chiude a fine pagina. }
  TQueryObject = class(TPspHostObject)
  public
    Statement: TPspDbStatement;
    function HasMember(const Member: string): Boolean; override;
    function Invoke(const Member: string; Args: TList<TPspValue>; IsAssignment: Boolean): TPspValue; override;
  end;

  { Un oggetto che la versione per Free Pascal ha e questa non ancora. }
  TMissingObject = class(TPspHostObject)
  public
    Name: string;
    function HasMember(const Member: string): Boolean; override;
    function Invoke(const Member: string; Args: TList<TPspValue>; IsAssignment: Boolean): TPspValue; override;
  end;

const
  LogMembers = ' trace debug info warn error enabled ';
  RequestMembers = ' id querystring servervariables querycount queryitem form cookies formcount formitem filecount '
    + 'filefield filename filetype filesize safefilename savefile filekind fileimagewidth fileimageheight '
    + 'saveimage saveimagecropped ';
  ResponseMembers = ' write redirect redirectpermanent addheader clear finish status contenttype cookies '
    + 'setcookie sendfile flush expires ';
  ServerMembers = ' htmlencode urlencode urldecode ratelimit rateretryafter rateclear randomtoken tokenhash '
    + 'uploadexists deleteupload uploadcount uploadname uploadkind uploadimagewidth uploadimageheight '
    + 'resizeupload resizeuploadcropped route sendmail mailenabled publicurl asset '
    + 'mailhtml mailreplyto mailcc mailbcc mailattach mailattachupload ';
  FreeFunctions = ' randomtoken passwordhash passwordcheck formatdatetime formatfloat '
    + 'utf8length utf8copy flash setflash randomnumber formatnumber formatmoney urlslug onlychars isdigits isvalid valuefault valuemessage cleanvalue isurl isiban '
    + 'isemail qrcode ';

function TRequestObject.HasMember(const Member: string): Boolean;
begin
  Result := (Member = '') or IsOneOf(Member, RequestMembers);
end;

{ Il file caricato numero Index (da 1) della richiesta. }
function UploadAt(Run: TPageRun; Index: Int64): TPspUpload;
begin
  if (Index < 1) or (Index > Run.Request.Uploads.Count) then
    raise Exception.Create('Request: nessun file caricato con indice ' + IntToStr(Index));
  Result := Run.Request.Uploads[Int(Index) - 1];
end;

{ Il percorso di un file già nella cartella dei caricati; '' se non c'è. Who è il nome della
  funzione, per gli errori. }
function ExistingUpload(Run: TPageRun; const Name, Who: string): string;
begin
  if Run.Engine.UploadDir = '' then
    raise Exception.Create(Who + ': il server non ha una cartella per i file caricati');
  if not PspValidUploadName(Name) then
    raise Exception.Create(Who + ': nome di file non ammesso');
  Result := PspUploadPath(Run.Engine.UploadDir, Name);
end;

{ Riduce l'immagine in Data e la salva nella cartella dei caricati col nome Name, come JPEG o PNG
  secondo l'estensione. Falso se il nome esiste già o se l'immagine non si legge o è troppo grande:
  in quel caso non resta nessun file. Who è il nome del metodo, per gli errori. }
function WriteImage(Run: TPageRun; const Data, Name: string; MaxWidth, MaxHeight: Int64; Crop: Boolean;
  const Who: string): Boolean;
var
  Extension, Kind, Reduced: string;
begin
  if Run.Engine.UploadDir = '' then
    raise Exception.Create(Who + ': il server non ha una cartella per i file caricati');
  if not PspValidUploadName(Name) then
    raise Exception.Create(Who + ': nome di file non ammesso');
  Extension := LowerCase(ExtractFileExt(Name));
  if (Extension = '.jpg') or (Extension = '.jpeg') then
    Kind := 'image/jpeg'
  else if Extension = '.png' then
    Kind := 'image/png'
  else
    raise Exception.Create(Who + ': il nome deve finire in .jpg o .png');
  if (MaxWidth < 1) or (MaxHeight < 1) or (MaxWidth > PspImageMaxSide) or (MaxHeight > PspImageMaxSide) then
    raise Exception.Create(Who + ': misure non valide');
  Run.UploadNames := nil;
  { un nome che c'è già (anche come collegamento) è un «no», prima ancora di aprire l'immagine }
  if GetFileKind(Run.Engine.UploadDir + '/' + Name, False) <> fkNone then
    Exit(False);
  if not PspImageResize(Data, Kind, Int(MaxWidth), Int(MaxHeight), Crop, Reduced) then
    Exit(False);
  Result := PspSaveUploadAs(Run.Engine.UploadDir, Name, Reduced, Who);
end;

function TRequestObject.Invoke(const Member: string; Args: TList<TPspValue>; IsAssignment: Boolean): TPspValue;
var
  Name, Found: string;
  Upload: TPspUpload;
  Width, Height: Int;
begin
  Result := PspNone();
  if IsAssignment then
    raise Exception.Create('Request.' + Member + ': non si può assegnare');
  case Member of
    'id':
      begin
        NeedCount(Args, 0, 'Request.Id');
        Result := PspText(Run.Request.RequestId);
      end;
    'querystring':
      begin
        NeedCount(Args, 1, 'Request.QueryString');
        Result := PspText(Run.Request.Query.First(TextArg(Args, 0, 'Request.QueryString')));
      end;
    'filecount':
      begin
        NeedCount(Args, 0, 'Request.FileCount');
        Result := PspInteger(Run.Request.Uploads.Count);
      end;
    'filefield':
      begin
        NeedCount(Args, 1, 'Request.FileField');
        Upload := UploadAt(Run, IntegerArg(Args, 0, 'Request.FileField'));
        Result := PspText(Upload.FieldName);
      end;
    'filename':
      begin
        NeedCount(Args, 1, 'Request.FileName');
        Upload := UploadAt(Run, IntegerArg(Args, 0, 'Request.FileName'));
        Result := PspText(PspClientFileName(Upload.FileName));
      end;
    'filetype':
      begin
        NeedCount(Args, 1, 'Request.FileType');
        Upload := UploadAt(Run, IntegerArg(Args, 0, 'Request.FileType'));
        Result := PspText(Upload.ContentType);
      end;
    'filesize':
      begin
        NeedCount(Args, 1, 'Request.FileSize');
        Upload := UploadAt(Run, IntegerArg(Args, 0, 'Request.FileSize'));
        Result := PspInteger(Length(Upload.Data));
      end;
    'safefilename':
      begin
        NeedCount(Args, 1, 'Request.SafeFileName');
        Upload := UploadAt(Run, IntegerArg(Args, 0, 'Request.SafeFileName'));
        Result := PspText(PspSafeUploadName(Upload.FileName));
      end;
    'filekind':
      begin
        { il tipo vero, dai primi byte: FileType è solo ciò che dichiara chi carica }
        NeedCount(Args, 1, 'Request.FileKind');
        Upload := UploadAt(Run, IntegerArg(Args, 0, 'Request.FileKind'));
        Result := PspText(PspKindOfBytes(Upload.Data));
      end;
    'fileimagewidth', 'fileimageheight':
      begin
        NeedCount(Args, 1, 'Request.FileImageWidth');
        Upload := UploadAt(Run, IntegerArg(Args, 0, 'Request.FileImageWidth'));
        PspImageSizeOfBytes(Upload.Data, Width, Height);
        if Member = 'fileimagewidth' then
          Result := PspInteger(Width)
        else
          Result := PspInteger(Height);
      end;
    'saveimage', 'saveimagecropped':
      begin
        { l'immagine ridotta perché stia nelle misure (mai ingrandita); «cropped» taglia al centro
          per avere proprio quella proporzione }
        if Member = 'saveimage' then
          Name := 'Request.SaveImage'
        else
          Name := 'Request.SaveImageCropped';
        NeedCount(Args, 4, Name);
        Upload := UploadAt(Run, IntegerArg(Args, 0, Name));
        Result := PspBoolean(WriteImage(Run, Upload.Data, TextArg(Args, 1, Name), IntegerArg(Args, 2, Name),
          IntegerArg(Args, 3, Name), Member = 'saveimagecropped', Name));
      end;
    'savefile':
      begin
        { falso se il nome c'è già: non si sovrascrive mai }
        NeedCount(Args, 2, 'Request.SaveFile');
        Upload := UploadAt(Run, IntegerArg(Args, 0, 'Request.SaveFile'));
        if Run.Engine.UploadDir = '' then
          raise Exception.Create('Request.SaveFile: il server non ha una cartella per i file caricati');
        if not PspValidUploadName(TextArg(Args, 1, 'Request.SaveFile')) then
          raise Exception.Create('Request.SaveFile: nome di file non ammesso');
        Result := PspBoolean(PspSaveUpload(Run.Engine.UploadDir, Args[1].Text, Upload.Data));
        Run.UploadNames := nil;
      end;
    'form':
      begin
        NeedCount(Args, 1, 'Request.Form');
        Result := PspText(Run.Request.Form.First(TextArg(Args, 0, 'Request.Form')));
      end;
    'cookies':
      begin
        NeedCount(Args, 1, 'Request.Cookies');
        Result := PspText(Run.Request.Cookies.First(TextArg(Args, 0, 'Request.Cookies')));
      end;
    '':
      begin
        { Request['nome']: prima l'indirizzo, poi il modulo }
        NeedCount(Args, 1, 'Request');
        Found := Run.Request.Query.First(TextArg(Args, 0, 'Request'));
        if Found = '' then
          Found := Run.Request.Form.First(Args[0].Text);
        Result := PspText(Found);
      end;
    'querycount':
      begin
        NeedCount(Args, 1, 'Request.QueryCount');
        Result := PspInteger(Run.Request.Query.CountOf(TextArg(Args, 0, 'Request.QueryCount')));
      end;
    'queryitem':
      begin
        NeedCount(Args, 2, 'Request.QueryItem');
        Result := PspText(Run.Request.Query.Item(TextArg(Args, 0, 'Request.QueryItem'),
          Int(IntegerArg(Args, 1, 'Request.QueryItem'))));
      end;
    'formcount':
      begin
        NeedCount(Args, 1, 'Request.FormCount');
        Result := PspInteger(Run.Request.Form.CountOf(TextArg(Args, 0, 'Request.FormCount')));
      end;
    'formitem':
      begin
        NeedCount(Args, 2, 'Request.FormItem');
        Result := PspText(Run.Request.Form.Item(TextArg(Args, 0, 'Request.FormItem'),
          Int(IntegerArg(Args, 1, 'Request.FormItem'))));
      end;
    'servervariables':
      begin
        NeedCount(Args, 1, 'Request.ServerVariables');
        Result := PspText(Run.ServerVariable(TextArg(Args, 0, 'Request.ServerVariables')));
      end;
  else
    NotYet('Request.' + Member);
  end;
end;

function TResponseObject.HasMember(const Member: string): Boolean;
begin
  Result := IsOneOf(Member, ResponseMembers);
end;

function TResponseObject.Invoke(const Member: string; Args: TList<TPspValue>; IsAssignment: Boolean): TPspValue;
var
  Text, Line: string;
  Space: Int;
  Code, Days: Int64;
begin
  Result := PspNone();
  case Member of
    'setcookie':
      begin
        NeedCount(Args, 4, 'Response.SetCookie');
        CheckToken('Response.SetCookie', TextArg(Args, 0, 'Response.SetCookie'));
        CheckCookieValue(TextArg(Args, 1, 'Response.SetCookie'));
        Days := IntegerArg(Args, 2, 'Response.SetCookie');
        if (Days < 0) or (Days > 3650) then
          raise Exception.Create('Response.SetCookie: giorni fra 0 e 3650');
        if Args[3].Kind <> vkBoolean then
          raise Exception.Create('Response.SetCookie: l''argomento 4 dev''essere un booleano');
        Line := Args[0].Text + '=' + Args[1].Text + '; Path=/';
        if Days > 0 then
          Line := Line + '; Expires=' + PspFormatDateTime('ddd", "dd mmm yyyy hh":"nn":"ss" GMT"', PspNowUtc() + Days);
        if Args[3].IntValue <> 0 then
          Line := Line + '; HttpOnly';
        Run.Response.SetCookieLine(Args[0].Text, Line + '; SameSite=Lax');
      end;
    'cookies':
      begin
        if not IsAssignment then
          raise Exception.Create('Response.Cookies si può solo assegnare: per leggere usa Request.Cookies');
        NeedCount(Args, 2, 'Response.Cookies');
        CheckToken('Response.Cookies', TextArg(Args, 0, 'Response.Cookies'));
        CheckCookieValue(TextArg(Args, 1, 'Response.Cookies'));
        Run.Response.SetCookieLine(Args[0].Text, Args[0].Text + '=' + Args[1].Text + '; Path=/');
      end;
    'expires':
      begin
        if not IsAssignment then
          raise Exception.Create('Response.Expires si può solo assegnare');
        if IntegerArg(Args, 0, 'Response.Expires') <= 0 then
          Run.Response.SetHeader('Cache-Control', 'no-store')
        else
          Run.Response.SetHeader('Cache-Control', 'max-age=' + IntToStr(Args[0].IntValue * 60));
      end;
    'write':
      begin
        NeedCount(Args, 1, 'Response.Write');
        Run.Execution.Emit(PspValueText(Args[0]));
      end;
    'redirect', 'redirectpermanent':
      begin
        NeedCount(Args, 1, 'Response.Redirect');
        Text := TextArg(Args, 0, 'Response.Redirect');
        CheckHeaderText('Response.Redirect', Text);
        if Member = 'redirect' then
        begin
          Run.Response.StatusCode := 302;
          Run.Response.StatusText := 'Found';
        end
        else
        begin
          Run.Response.StatusCode := 301;
          Run.Response.StatusText := 'Moved Permanently';
        end;
        Run.Response.SetHeader('Location', Text);
        Run.ClearOutput();
        Run.Execution.Stop();
      end;
    'addheader':
      begin
        NeedCount(Args, 2, 'Response.AddHeader');
        CheckToken('Response.AddHeader', TextArg(Args, 0, 'Response.AddHeader'));
        CheckHeaderText('Response.AddHeader', TextArg(Args, 1, 'Response.AddHeader'));
        Run.Response.HeaderNames.Add(Args[0].Text);
        Run.Response.HeaderValues.Add(Args[1].Text);
      end;
    'clear':
      begin
        NeedCount(Args, 0, 'Response.Clear');
        Run.ClearOutput();
      end;
    'finish':
      begin
        NeedCount(Args, 0, 'Response.Finish');
        Run.Execution.Stop();
      end;
    'sendfile':
      begin
        { manda un file della cartella dei caricati e termina la pagina: chi può averlo lo decide
          la pagina, prima di chiamarla }
        NeedCount(Args, 1, 'Response.SendFile');
        Text := TextArg(Args, 0, 'Response.SendFile');
        Run.Response.SendFilePath := ExistingUpload(Run, Text, 'Response.SendFile');
        if Run.Response.SendFilePath = '' then
          raise Exception.Create('Response.SendFile: file inesistente');
        Run.Response.ContentType := PspInlineMime(LowerCase(ExtractFileExt(Text)));
        Run.Response.SendFileInline := Run.Response.ContentType <> '';
        if Run.Response.ContentType = '' then
          Run.Response.ContentType := 'application/octet-stream';
        Run.Response.SendFileName := Text;
        Run.ClearOutput();
        Run.Execution.Stop();
      end;
    'status':
      if IsAssignment then
      begin
        Text := Trim(TextArg(Args, 0, 'Response.Status'));
        CheckHeaderText('Response.Status', Text);
        Space := Pos(' ', Text);
        if Space < 0 then
          Space := Length(Text);
        Code := 0;
        if not PspParseInteger(Copy(Text, 0, Space), Code) or (Code < 100) or (Code > 599) then
          raise Exception.Create('Response.Status: codice non valido');
        Run.Response.StatusCode := Int(Code);
        Run.Response.StatusText := Trim(Copy(Text, Space + 1, Length(Text)));
      end
      else
        Result := PspText(Trim(IntToStr(Run.Response.StatusCode) + ' ' + Run.Response.StatusText));
    'contenttype':
      if IsAssignment then
      begin
        Text := TextArg(Args, 0, 'Response.ContentType');
        CheckHeaderText('Response.ContentType', Text);
        Run.Response.ContentType := Text;
      end
      else
        Result := PspText(Run.Response.ContentType);
  else
    NotYet('Response.' + Member);
  end;
end;

{ ------------------------------------------------------------------ registri }

function TPageRun.NeedLogger: TLogger;
begin
  if PageLogger = nil then
  begin
    if LogName = '' then
      PageLogger := GetLogger('page')
    else
      PageLogger := GetLogger(LogName);
  end;
  Result := PageLogger;
end;

{ Una riga della pagina nei registri, con la richiesta a cui appartiene. Oltre PspLogMaxPerPage
  righe la pagina non scrive più (lo si dice una volta); un testo lungo è tagliato. }
procedure TPageRun.LogText(Level: TLogLevel; const Text: string);
var
  Logger: TLogger;
  Keys, Values: TList<String>;
  Line: string;
begin
  Logger := NeedLogger();
  if not Logger.IsEnabled(Level) then
    Exit;
  LogCount := LogCount + 1;
  if LogCount > PspLogMaxPerPage + 1 then
    Exit;
  Line := Text;
  if Length(Line) > PspLogMaxText then
    Line := Copy(Line, 0, PspLogMaxText) + '… (' + IntToStr(Length(Text)) + ' byte)';
  if LogCount = PspLogMaxPerPage + 1 then
  begin
    Level := llWarn;
    Line := 'la pagina ha già scritto ' + IntToStr(PspLogMaxPerPage) + ' righe nei registri: le altre di questa richiesta sono scartate';
  end;
  Keys := TList<String>.Create();
  Values := TList<String>.Create();
  Keys.Add('request');
  Values.Add(Request.RequestId);
  Keys.Add('path');
  Values.Add(Request.Path);
  Logger.LogWith(Level, Line, nil, Keys, Values);
end;

function TLogObject.HasMember(const Member: string): Boolean;
begin
  Result := IsOneOf(Member, LogMembers);
end;

function TLogObject.Invoke(const Member: string; Args: TList<TPspValue>; IsAssignment: Boolean): TPspValue;
var
  Level: TLogLevel;
begin
  Result := PspNone();
  if IsAssignment then
    raise Exception.Create('Log.' + Member + ': non si può assegnare');
  case Member of
    'trace':
      begin
        NeedCount(Args, 1, 'Log.Trace');
        Run.LogText(llTrace, TextArg(Args, 0, 'Log.Trace'));
      end;
    'debug':
      begin
        NeedCount(Args, 1, 'Log.Debug');
        Run.LogText(llDebug, TextArg(Args, 0, 'Log.Debug'));
      end;
    'info':
      begin
        NeedCount(Args, 1, 'Log.Info');
        Run.LogText(llInfo, TextArg(Args, 0, 'Log.Info'));
      end;
    'warn':
      begin
        NeedCount(Args, 1, 'Log.Warn');
        Run.LogText(llWarn, TextArg(Args, 0, 'Log.Warn'));
      end;
    'error':
      begin
        NeedCount(Args, 1, 'Log.Error');
        Run.LogText(llError, TextArg(Args, 0, 'Log.Error'));
      end;
    'enabled':
      begin
        NeedCount(Args, 1, 'Log.Enabled');
        if not LogParseLevel(TextArg(Args, 0, 'Log.Enabled'), Level) or (Level = llOff) or (Level = llFatal) then
          raise Exception.Create('Log.Enabled: atteso trace, debug, info, warn oppure error; trovato "' + TextArg(Args, 0, 'Log.Enabled') + '"');
        Result := PspBoolean(Run.NeedLogger().IsEnabled(Level));
      end;
  end;
end;

{ Il nome di un metodo della posta come lo scrive chi fa la pagina, per i messaggi d'errore. }
function MailMethodName(const Member: string): string;
begin
  case Member of
    'mailhtml': Result := 'Server.MailHtml';
    'mailreplyto': Result := 'Server.MailReplyTo';
    'mailcc': Result := 'Server.MailCc';
    'mailbcc': Result := 'Server.MailBcc';
    'mailattachupload': Result := 'Server.MailAttachUpload';
  else
    Result := 'Server.MailAttach';
  end;
end;

function TServerObject.HasMember(const Member: string): Boolean;
begin
  Result := IsOneOf(Member, ServerMembers);
end;

function TServerObject.Invoke(const Member: string; Args: TList<TPspValue>; IsAssignment: Boolean): TPspValue;
var
  Recipient, Subject, Body, Problem, Path: string;
  Position, Width, Height: Int;
  Number: Int64;
begin
  Result := PspNone();
  if IsAssignment then
    raise Exception.Create('Server.' + Member + ': non si può assegnare');
  case Member of
    'htmlencode':
      begin
        NeedCount(Args, 1, 'Server.HTMLEncode');
        Result := PspText(PspHtmlEncode(TextArg(Args, 0, 'Server.HTMLEncode')));
      end;
    'urlencode':
      begin
        NeedCount(Args, 1, 'Server.URLEncode');
        Result := PspText(PspUrlEncode(TextArg(Args, 0, 'Server.URLEncode')));
      end;
    'urldecode':
      begin
        NeedCount(Args, 1, 'Server.URLDecode');
        Result := PspText(PspUrlDecode(TextArg(Args, 0, 'Server.URLDecode')));
      end;
    'ratelimit':
      begin
        NeedCount(Args, 3, 'Server.RateLimit');
        Result := PspBoolean(Run.Engine.RateLimiter.Hit(TextArg(Args, 0, 'Server.RateLimit'),
          Int(IntegerArg(Args, 1, 'Server.RateLimit')), Int(IntegerArg(Args, 2, 'Server.RateLimit'))));
      end;
    'rateretryafter':
      begin
        NeedCount(Args, 1, 'Server.RateRetryAfter');
        Result := PspInteger(Run.Engine.RateLimiter.RetryAfter(TextArg(Args, 0, 'Server.RateRetryAfter')));
      end;
    'rateclear':
      begin
        NeedCount(Args, 1, 'Server.RateClear');
        Run.Engine.RateLimiter.Clear(TextArg(Args, 0, 'Server.RateClear'));
      end;
    'randomtoken':
      begin
        NeedCount(Args, 0, 'Server.RandomToken');
        Result := PspText(PspRandomToken());
      end;
    'tokenhash':
      begin
        NeedCount(Args, 1, 'Server.TokenHash');
        Result := PspText(PspTokenHash(TextArg(Args, 0, 'Server.TokenHash')));
      end;
    'route':
      begin
        { solo nel codice d'avvio, così l'elenco degli indirizzi non cambia mentre il server risponde }
        NeedCount(Args, 2, 'Server.Route');
        if not Run.Engine.RoutesOpen then
          raise Exception.Create('Server.Route: gli indirizzi si definiscono solo in ' + PspGlobalPage);
        Run.Engine.AddRoute(TextArg(Args, 0, 'Server.Route'), TextArg(Args, 1, 'Server.Route'));
      end;
    'mailenabled':
      begin
        { una pagina può fare a meno della conferma via email dove la posta non c'è (in sviluppo) }
        NeedCount(Args, 0, 'Server.MailEnabled');
        Result := PspBoolean(Run.Engine.Mailer.Configured());
      end;
    'sendmail':
      begin
        { un messaggio di solo testo a un destinatario; gli usi sbagliati sono errori della pagina }
        NeedCount(Args, 3, 'Server.SendMail');
        Recipient := TextArg(Args, 0, 'Server.SendMail');
        Subject := TextArg(Args, 1, 'Server.SendMail');
        Body := TextArg(Args, 2, 'Server.SendMail');
        Result := PspBoolean(Run.SendMail('Server.SendMail', Recipient, Subject, Body));
      end;
    'mailhtml', 'mailreplyto', 'mailcc', 'mailbcc', 'mailattachupload':
      begin
        { preparano il prossimo Server.SendMail della pagina: una versione HTML, a chi rispondere,
          una copia, una copia nascosta, un file della cartella dei caricati come allegato }
        NeedCount(Args, 1, MailMethodName(Member));
        Run.MailPrepare(MailMethodName(Member), Member, TextArg(Args, 0, MailMethodName(Member)), '', '');
        Result := PspBoolean(True);
      end;
    'mailattach':
      begin
        { un allegato fatto dalla pagina: nome, tipo ('' = dall'estensione), contenuto }
        NeedCount(Args, 3, 'Server.MailAttach');
        Run.MailPrepare('Server.MailAttach', Member, TextArg(Args, 0, 'Server.MailAttach'), TextArg(Args, 1, 'Server.MailAttach'),
          TextArg(Args, 2, 'Server.MailAttach'));
        Result := PspBoolean(True);
      end;
    'resizeupload', 'resizeuploadcropped':
      begin
        { le stesse due riduzioni partendo da un file già salvato: falso anche se quel file non c'è }
        if Member = 'resizeupload' then
          Subject := 'Server.ResizeUpload'
        else
          Subject := 'Server.ResizeUploadCropped';
        NeedCount(Args, 4, Subject);
        Path := ExistingUpload(Run, TextArg(Args, 0, Subject), Subject);
        Result := PspBoolean((Path <> '') and WriteImage(Run, PspReadFile(Path), TextArg(Args, 1, Subject),
          IntegerArg(Args, 2, Subject), IntegerArg(Args, 3, Subject), Member = 'resizeuploadcropped', Subject));
      end;
    'uploadexists':
      begin
        NeedCount(Args, 1, 'Server.UploadExists');
        Result := PspBoolean(PspUploadPath(Run.Engine.UploadDir, TextArg(Args, 0, 'Server.UploadExists')) <> '');
      end;
    'uploadkind':
      begin
        NeedCount(Args, 1, 'Server.UploadKind');
        Path := ExistingUpload(Run, TextArg(Args, 0, 'Server.UploadKind'), 'Server.UploadKind');
        if Path = '' then
          Result := PspText('')
        else
          Result := PspText(PspFileKind(Path));
      end;
    'uploadimagewidth', 'uploadimageheight':
      begin
        NeedCount(Args, 1, 'Server.UploadImageWidth');
        if Member = 'uploadimagewidth' then
          Path := ExistingUpload(Run, TextArg(Args, 0, 'Server.UploadImageWidth'), 'Server.UploadImageWidth')
        else
          Path := ExistingUpload(Run, TextArg(Args, 0, 'Server.UploadImageHeight'), 'Server.UploadImageHeight');
        Width := 0;
        Height := 0;
        if Path <> '' then
          PspImageSize(Path, Width, Height);
        if Member = 'uploadimagewidth' then
          Result := PspInteger(Width)
        else
          Result := PspInteger(Height);
      end;
    'deleteupload':
      begin
        { falso se non c'era; come per SendFile, è la pagina a decidere chi può farlo }
        NeedCount(Args, 1, 'Server.DeleteUpload');
        Path := ExistingUpload(Run, TextArg(Args, 0, 'Server.DeleteUpload'), 'Server.DeleteUpload');
        Result := PspBoolean((Path <> '') and PspDeleteUpload(Run.Engine.UploadDir, Args[0].Text));
        Run.UploadNames := nil;
      end;
    'uploadcount':
      begin
        NeedCount(Args, 0, 'Server.UploadCount');
        if Run.UploadNames = nil then
          Run.UploadNames := PspListUploads(Run.Engine.UploadDir);
        Result := PspInteger(Run.UploadNames.Count);
      end;
    'uploadname':
      begin
        { da 1, come i file della richiesta }
        NeedCount(Args, 1, 'Server.UploadName');
        Number := IntegerArg(Args, 0, 'Server.UploadName');
        if Run.UploadNames = nil then
          Run.UploadNames := PspListUploads(Run.Engine.UploadDir);
        if (Number < 1) or (Number > Run.UploadNames.Count) then
          raise Exception.Create('Server.UploadName: nessun file con indice ' + IntToStr(Number));
        Result := PspText(Run.UploadNames[Int(Number) - 1]);
      end;
    'publicurl':
      begin
        NeedCount(Args, 0, 'Server.PublicUrl');
        Result := PspText(Run.Engine.PublicUrl);
      end;
    'asset':
      begin
        { l'indirizzo di un file del sito con la sua versione: finché il file non cambia il browser
          lo tiene senza richiederlo, e quando cambia l'indirizzo è un altro }
        NeedCount(Args, 1, 'Server.Asset');
        Result := PspText(Run.Engine.AssetAddress(TextArg(Args, 0, 'Server.Asset')));
      end;
  else
    NotYet('Server.' + Member);
  end;
end;

{ Quanti caratteri (non byte) ha un testo UTF-8: si contano i byte che non sono di continuazione. }
function PspUtf8Length(const Text: string): Int;
var
  Position: Int;
begin
  Result := 0;
  for Position := 0 to Length(Text) - 1 do
    if (Text[Position] and $C0) <> $80 then
      Inc(Result);
end;

{ Count caratteri di Text dal carattere First (da 1, come nelle pagine). }
function PspUtf8Copy(const Text: string; First, Count: Int64): string;
var
  Position, StartByte: Int;
  Seen: Int64;
begin
  Result := '';
  if (First < 1) or (Count < 1) then
    Exit;
  Seen := 0;
  StartByte := -1;
  for Position := 0 to Length(Text) - 1 do
    if (Text[Position] and $C0) <> $80 then
    begin
      Inc(Seen);
      if Seen = First then
        StartByte := Position;
      if (StartByte >= 0) and (Seen - First = Count) then
      begin
        Result := Copy(Text, StartByte, Position - StartByte);
        Exit;
      end;
    end;
  if StartByte >= 0 then
    Result := Copy(Text, StartByte, Length(Text) - StartByte);
end;

function TFunctionsObject.HasMember(const Member: string): Boolean;
begin
  Result := IsOneOf(Member, FreeFunctions) or PspDateHas(Member);
end;

function TFunctionsObject.Invoke(const Member: string; Args: TList<TPspValue>; IsAssignment: Boolean): TPspValue;
begin
  Result := PspNone();
  case Member of
    'randomtoken':
      begin
        NeedCount(Args, 0, 'RandomToken');
        Result := PspText(PspRandomToken());
      end;
    'passwordhash':
      begin
        NeedCount(Args, 1, 'PasswordHash');
        Result := PspText(PspPasswordHash(TextArg(Args, 0, 'PasswordHash')));
      end;
    'formatdatetime':
      begin
        NeedCount(Args, 2, 'FormatDateTime');
        Result := PspText(PspDateFormat(TextArg(Args, 0, 'FormatDateTime'), Args[1]));
      end;
    'formatnumber':
      begin
        NeedCount(Args, 4, 'FormatNumber');
        Result := PspText(PspFormatNumber(FloatArg(Args, 0, 'FormatNumber'), IntegerArg(Args, 1, 'FormatNumber'),
          TextArg(Args, 2, 'FormatNumber'), TextArg(Args, 3, 'FormatNumber')));
      end;
    'formatmoney':
      begin
        NeedCount(Args, 3, 'FormatMoney');
        Result := PspText(PspFormatMoney(IntegerArg(Args, 0, 'FormatMoney'), TextArg(Args, 1, 'FormatMoney'),
          TextArg(Args, 2, 'FormatMoney')));
      end;
    'formatfloat':
      begin
        NeedCount(Args, 2, 'FormatFloat');
        Result := PspText(PspFormatFloat(TextArg(Args, 0, 'FormatFloat'), FloatArg(Args, 1, 'FormatFloat')));
      end;
    'urlslug':
      begin
        NeedCount(Args, 1, 'UrlSlug');
        Result := PspText(PspUrlSlug(TextArg(Args, 0, 'UrlSlug')));
      end;
    'onlychars':
      begin
        NeedCount(Args, 2, 'OnlyChars');
        Result := PspBoolean(PspOnlyChars(TextArg(Args, 0, 'OnlyChars'), TextArg(Args, 1, 'OnlyChars')));
      end;
    'isdigits':
      begin
        NeedCount(Args, 1, 'IsDigits');
        Result := PspBoolean(PspIsDigits(TextArg(Args, 0, 'IsDigits')));
      end;
    'isemail':
      begin
        NeedCount(Args, 1, 'IsEmail');
        Result := PspBoolean(PspIsEmail(TextArg(Args, 0, 'IsEmail')));
      end;
    { i controlli della libreria validator, per nome: IsValid('iban', Testo) }
    'isvalid':
      begin
        NeedCount(Args, 2, 'IsValid');
        Result := PspBoolean(PspValueFault(TextArg(Args, 0, 'IsValid'), TextArg(Args, 1, 'IsValid')) = '');
      end;
    'valuefault':
      begin
        NeedCount(Args, 2, 'ValueFault');
        Result := PspText(PspValueFault(TextArg(Args, 0, 'ValueFault'), TextArg(Args, 1, 'ValueFault')));
      end;
    'valuemessage':
      begin
        NeedCount(Args, 2, 'ValueMessage');
        Result := PspText(PspValueMessage(TextArg(Args, 0, 'ValueMessage'), TextArg(Args, 1, 'ValueMessage')));
      end;
    'cleanvalue':
      begin
        NeedCount(Args, 2, 'CleanValue');
        Result := PspText(PspCleanValue(TextArg(Args, 0, 'CleanValue'), TextArg(Args, 1, 'CleanValue')));
      end;
    'isurl':
      begin
        NeedCount(Args, 1, 'IsUrl');
        Result := PspBoolean(PspValueFault('url', TextArg(Args, 0, 'IsUrl')) = '');
      end;
    'isiban':
      begin
        NeedCount(Args, 1, 'IsIban');
        Result := PspBoolean(PspValueFault('iban', TextArg(Args, 0, 'IsIban')) = '');
      end;
    'qrcode':
      begin
        { QrCode(testo) o QrCode(testo, livello): il disegno SVG, da scrivere nella pagina com'è }
        if (Args.Count < 1) or (Args.Count > 2) then
          raise Exception.Create('QrCode: attesi 1 o 2 argomenti, trovati ' + IntToStr(Args.Count));
        Result := PspText(QrPage(Args));
      end;
    'randomnumber':
      begin
        NeedCount(Args, 1, 'RandomNumber');
        Result := PspInteger(PspRandomNumber(IntegerArg(Args, 0, 'RandomNumber')));
      end;
    'utf8length':
      begin
        NeedCount(Args, 1, 'Utf8Length');
        Result := PspInteger(PspUtf8Length(TextArg(Args, 0, 'Utf8Length')));
      end;
    'utf8copy':
      begin
        NeedCount(Args, 3, 'Utf8Copy');
        Result := PspText(PspUtf8Copy(TextArg(Args, 0, 'Utf8Copy'), IntegerArg(Args, 1, 'Utf8Copy'),
          IntegerArg(Args, 2, 'Utf8Copy')));
      end;
    'flash':
      begin
        NeedCount(Args, 1, 'Flash');
        Result := PspText(Run.FlashRead(TextArg(Args, 0, 'Flash')));
      end;
    'setflash':
      begin
        NeedCount(Args, 2, 'SetFlash');
        Run.FlashWrite(TextArg(Args, 0, 'SetFlash'), TextArg(Args, 1, 'SetFlash'));
      end;
    'passwordcheck':
      begin
        NeedCount(Args, 2, 'PasswordCheck');
        Result := PspBoolean(PspPasswordCheck(TextArg(Args, 0, 'PasswordCheck'), TextArg(Args, 1, 'PasswordCheck')));
      end;
  else
    if PspDateHas(Member) then
      Result := PspDateInvoke(Member, Args)
    else
      NotYet(Member);
  end;
end;

{ ------------------------------------------------------------------ sessione e Application }

const
  { il valore di sessione che porta i «flash» da una richiesta alla successiva: coppie
    nome=valore separate da #1 }
  FlashKey = 'psp.flash';
  SessionMembers = ' value sessionid csrftoken timeout abandon regenerate checkcsrf oncetoken checkonce ';
  ApplicationMembers = ' contents lock unlock ';

{ Request.ServerVariables: le poche che ci sono; '' per le altre. }
function TPageRun.ServerVariable(const Name: string): string;
var
  Wanted: string;
begin
  Wanted := UpperCase(Name);
  if Wanted = 'REQUEST_METHOD' then
    Result := Request.Method
  else if Wanted = 'QUERY_STRING' then
    Result := Request.QueryString
  else if (Wanted = 'PATH_INFO') or (Wanted = 'URL') then
    Result := Request.Path
  else if Wanted = 'REMOTE_ADDR' then
    Result := Request.RemoteAddr
  else if Copy(Wanted, 0, 5) = 'HTTP_' then
    Result := Request.Header(ReplaceAll(Copy(Wanted, 5, Length(Wanted) - 5), '_', '-'))
  else
    Result := '';
end;

procedure TPageRun.ClearOutput;
begin
  Early := '';
  if Execution <> nil then
    Execution.Output.Clear();
end;

{ Il token dei moduli di questo visitatore. Chi non ha una sessione non ne apre una per questo:
  una pagina pubblica con un modulo, visitata da chiunque, esaurirebbe il tetto delle sessioni.
  Riceve la firma di un valore casuale tenuto nel cookie PSPCSRF: un altro sito non può né
  leggere il cookie né calcolare la firma. }
function TPageRun.CsrfToken: string;
var
  Seed: string;
begin
  if SessionId <> '' then
    Exit(Engine.Sessions.CsrfToken(SessionId));
  if CsrfSeed = '' then
  begin
    Seed := Request.Cookies.First(PspCsrfCookie);
    if not PspValidSeed(Seed) then
    begin
      Seed := PspNewSessionId();
      Response.SetCookieLine(PspCsrfCookie, PspCsrfCookie + '=' + Seed + '; Path=/; HttpOnly; SameSite=Lax');
    end;
    CsrfSeed := Seed;
  end;
  Result := Engine.Sessions.CookieToken(CsrfSeed);
end;

{ Vale il token della sessione, e vale quello legato al cookie: un modulo può essere stato
  mostrato prima che la sessione nascesse e inviato dopo. }
function TPageRun.CheckCsrf(const Offered: string): Boolean;
var
  Seed: string;
begin
  if Engine.Sessions.CheckCsrf(SessionId, Offered) then
    Exit(True);
  if Offered = '' then
    Exit(False);
  Seed := CsrfSeed;
  if Seed = '' then
    Seed := Request.Cookies.First(PspCsrfCookie);
  Result := Engine.Sessions.CheckCookieToken(Seed, Offered);
end;

{ Il token di un modulo che vale per un invio solo: apre la sessione, se manca. }
function TPageRun.OnceToken: string;
var
  Before: string;
begin
  Before := SessionId;
  Result := Engine.Sessions.OnceToken(SessionId);
  if SessionId <> Before then
    NewSessionId := SessionId;
end;

function TPageRun.CheckOnce(const Offered: string): Boolean;
begin
  Result := Engine.Sessions.CheckOnce(SessionId, Offered);
end;

procedure TPageRun.RenewSession;
var
  Before: string;
begin
  Before := SessionId;
  Engine.Sessions.Regenerate(SessionId);
  if SessionId <> Before then
    NewSessionId := SessionId;
end;

{ Un messaggio di solo testo a un destinatario; gli usi sbagliati sono errori di chi chiama (Who). }
procedure PspCheckMail(Engine: TPspEngine; const Who, Recipient, Subject, Body: string);
var
  Position: Int;
begin
  if not Engine.Mailer.Configured() then
    raise Exception.Create(Who + ': posta non configurata (opzioni --mail e --mail-from del server)');
  if not PspIsEmail(Recipient) then
    raise Exception.Create(Who + ': indirizzo del destinatario non valido');
  if (Subject = '') or (Length(Subject) > PspMailMaxSubject) then
    raise Exception.Create(Who + ': oggetto vuoto o più lungo di ' + IntToStr(PspMailMaxSubject) + ' byte');
  for Position := 0 to Length(Subject) - 1 do
    if Subject[Position] < 32 then
      raise Exception.Create(Who + ': l''oggetto non può contenere a capo o caratteri di controllo');
  if Length(Body) > PspMailMaxBody then
    raise Exception.Create(Who + ': testo oltre ' + IntToStr(PspMailMaxBody div 1024) + ' KB');
end;

function TPageRun.SendMail(const Who, Recipient, Subject, Body: string): Boolean;
var
  Problem: string;
  Draft: TPspMailDraft;
begin
  PspCheckMail(Engine, Who, Recipient, Subject, Body);
  if MailsSent >= PspMailMaxPerPage then
    raise Exception.Create(Who + ': al più ' + IntToStr(PspMailMaxPerPage) + ' messaggi per pagina');
  MailsSent := MailsSent + 1;
  Problem := '';
  Draft := MailDraft;
  { ciò che è stato preparato vale per un messaggio solo, riuscito o no }
  MailDraft := nil;
  Result := Engine.Mailer.SendWith(Recipient, Subject, Body, Draft, Problem);
  if Problem <> '' then
    GetLogger(PspLogMail).Warn(Problem);
end;

{ La lettera nella coda dei lavori invece che al relay: gli stessi controlli e lo stesso tetto. }
procedure TPageRun.SendMailLater(const Who: string; Session: TPspDbSession; const Recipient, Subject, Body: string);
var
  Draft: TPspMailDraft;
begin
  PspCheckMail(Engine, Who, Recipient, Subject, Body);
  if MailsSent >= PspMailMaxPerPage then
    raise Exception.Create(Who + ': al più ' + IntToStr(PspMailMaxPerPage) + ' messaggi per pagina');
  Draft := MailDraft;
  MailDraft := nil;
  PspMailEnqueue(Session, PspBeans().JobQueueDb(), Who, Recipient, Subject, Body, Draft, PspJobNowSeconds());
  MailsSent := MailsSent + 1;
end;

{ Prepara il prossimo messaggio. What: mailhtml, mailreplyto, mailcc, mailbcc, mailattach (nome,
  tipo, contenuto), mailattachupload (un file della cartella dei caricati). }
procedure TPageRun.MailPrepare(const Who, What, First, Second, Third: string);
var
  Refusal, Path: string;
begin
  if not Engine.Mailer.Configured() then
    raise Exception.Create(Who + ': posta non configurata (opzioni --mail e --mail-from del server)');
  if MailDraft = nil then
    MailDraft := TPspMailDraft.Create();
  Refusal := '';
  try
    case What of
      'mailhtml': MailDraft.SetHtml(First);
      'mailreplyto': MailDraft.SetReplyTo(First);
      'mailcc': MailDraft.AddCc(First);
      'mailbcc': MailDraft.AddBcc(First);
      'mailattach': MailDraft.Attach(First, Second, Third);
      'mailattachupload':
        begin
          Path := ExistingUpload(Self, First, Who);
          if Path = '' then
            Refusal := 'il file ' + First + ' non c''è fra i caricati'
          else
            MailDraft.Attach(First, '', PspReadFile(Path));
        end;
    end;
  except
    on E: Exception do
      Refusal := E.Message;
  end;
  if Refusal <> '' then
  begin
    { ExistingUpload mette già il nome di chi chiama }
    if Pos(Who + ': ', Refusal) = 0 then
      raise Exception.Create(Refusal);
    raise Exception.Create(Who + ': ' + Refusal);
  end;
end;

{ ---------- oggetti del sito (pspbean) ---------- }

type
  { Ciò che un oggetto del sito vede della pagina che lo chiama. Run torna nil a fine pagina. }
  TEngineBeanContext = class(TPspBeanContext)
  public
    Run: TPageRun;
    function NeedRun: TPageRun;
    function GetSession(const Name: string): TPspValue; override;
    procedure SetSession(const Name: string; const Value: TPspValue); override;
    function GetApplication(const Name: string): TPspValue; override;
    procedure SetApplication(const Name: string; const Value: TPspValue); override;
    function QueryString(const Name: string): string; override;
    function Form(const Name: string): string; override;
    function Cookie(const Name: string): string; override;
    function ServerVariable(const Name: string): string; override;
    function Db: TPspDbSession; override;
    function Bean(const Name: string): TPspBean; override;
    procedure SetView(const Page: string); override;
    procedure Redirect(const Url: string; Permanent: Boolean); override;
    procedure SetStatus(Code: Int; const Text: string); override;
    procedure SetContentType(const Value: string); override;
    procedure Emit(const Text: string); override;
    function CsrfToken: string; override;
    function CheckCsrf(const Value: string): Boolean; override;
    function OnceToken: string; override;
    function CheckOnce(const Value: string): Boolean; override;
    function RequestBody: string; override;
    function FlashGet(const Name: string): string; override;
    procedure FlashSet(const Name, Value: string); override;
    function HasView: Boolean; override;
    function DevMode: Boolean; override;
    procedure Enqueue(const Job, Payload: string; DelaySeconds: Int); override;
    function IsEnded: Boolean; override;
    procedure EndNow; override;
    procedure PassGate; override;
    procedure SetHandlerName(const Name: string); override;
    function QueryStringAnyCase(const Name: string): string; override;
    function FormAnyCase(const Name: string): string; override;
    function SendMail(const Recipient, Subject, Body: string): Boolean; override;
    procedure SendMailLater(const Recipient, Subject, Body: string); override;
    procedure MailPrepare(const Who, What, First, Second, Third: string); override;
    function MailEnabled: Boolean; override;
    function PublicUrl: string; override;
    function RequestId: string; override;
    function FileCount: Int; override;
    function FileField(Index: Int): string; override;
    function FileName(Index: Int): string; override;
    function FileType(Index: Int): string; override;
    function FileSize(Index: Int): Int; override;
    function SaveFile(Index: Int; const Name: string): Boolean; override;
    function FileKind(Index: Int): string; override;
    function FileImageWidth(Index: Int): Int; override;
    function FileImageHeight(Index: Int): Int; override;
    function SaveImage(Index: Int; const Name: string; MaxWidth, MaxHeight: Int; Crop: Boolean): Boolean; override;
    function UploadKind(const Name: string): string; override;
    function UploadImageWidth(const Name: string): Int; override;
    function UploadImageHeight(const Name: string): Int; override;
    function ResizeUpload(const Source, Name: string; MaxWidth, MaxHeight: Int; Crop: Boolean): Boolean; override;
    function UploadExists(const Name: string): Boolean; override;
    function DeleteUpload(const Name: string): Boolean; override;
    procedure SendFile(const Name: string); override;
    procedure RenewSession; override;
    function RateLimit(const Key: string; Max, Seconds: Int): Boolean; override;
    function RateRetryAfter(const Key: string): Int; override;
    function RateOver(const Key: string; Max: Int): Boolean; override;
    procedure RateClear(const Key: string); override;
    procedure SetHeader(const Name, Value: string); override;
  end;

function TEngineBeanContext.NeedRun: TPageRun;
begin
  if Run = nil then
    raise Exception.Create('la pagina a cui questo oggetto rispondeva è finita');
  Result := Run;
end;

{ Un oggetto compilato del sito non conosce le classi delle pagine: non può leggere un loro oggetto. }
function ForBean(const Value: TPspValue; const Name: string): TPspValue;
begin
  if Value.Kind = vkSnapshot then
    raise Exception.Create('«' + Name + '» tiene un oggetto di una classe delle pagine: lo legge solo una pagina');
  Result := PspLoose(Value);
end;

function TEngineBeanContext.GetSession(const Name: string): TPspValue;
begin
  Result := ForBean(PspDecodeStored(NeedRun().Engine.Sessions.Get(NeedRun().SessionId, Name)), Name);
end;

procedure TEngineBeanContext.SetSession(const Name: string; const Value: TPspValue);
begin
  NeedRun().SessionPut(Name, Value);
end;

function TEngineBeanContext.GetApplication(const Name: string): TPspValue;
begin
  Result := ForBean(PspDecodeStored(NeedRun().Engine.Application.Get(Name)), Name);
end;

procedure TEngineBeanContext.SetApplication(const Name: string; const Value: TPspValue);
begin
  NeedRun().Engine.Application.Put(Name, PspEncodeStored(Value));
end;

function TEngineBeanContext.QueryString(const Name: string): string;
begin
  Result := NeedRun().Request.Query.First(Name);
end;

function TEngineBeanContext.Form(const Name: string): string;
begin
  Result := NeedRun().Request.Form.First(Name);
end;

function TEngineBeanContext.Cookie(const Name: string): string;
begin
  Result := NeedRun().Request.Cookies.First(Name);
end;

function TEngineBeanContext.ServerVariable(const Name: string): string;
begin
  Result := NeedRun().ServerVariable(Name);
end;

function TEngineBeanContext.Db: TPspDbSession;
begin
  if NeedRun().BeanDb = nil then
    Run.BeanDb := TPspDbSession.Create(Run.Engine.Databases);
    if Run.Engine.FLentDb <> nil then
      Run.BeanDb.Lend(Run.Engine.FLentDb);
  Result := Run.BeanDb;
end;

{ ---- ciò che serve ai controller ---- }

function TEngineBeanContext.Bean(const Name: string): TPspBean;
var
  Found: TPspHostObject;
begin
  Result := nil;
  if NeedRun().Host = nil then
    Exit;
  Found := Run.Host.Find(LowerCase(Name));
  if (Found <> nil) and (Found is TPspBeanObject) then
    Result := TPspBeanObject(Found).Bean;
end;

procedure TEngineBeanContext.SetView(const Page: string);
const
  ViewChars = 'abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789_-/';
begin
  if Page = '' then
    raise Exception.Create('Controller.View: manca il nome della vista');
  { '/cartella/pagina.psp' è una pagina del sito; 'carrello' o 'ordine/grazie' è il nome di una
    vista nella cartella delle viste }
  if Page[0] <> 47 then
    if not PspOnlyChars(Page, ViewChars) or (Pos('//', Page) >= 0) or (Page[Length(Page) - 1] = 47) then
      raise Exception.Create('Controller.View: nome di vista non valido: ' + Page);
  NeedRun().ViewName := Page;
end;

procedure TEngineBeanContext.Redirect(const Url: string; Permanent: Boolean);
begin
  CheckHeaderText('Controller.Redirect', Url);
  if Permanent then
  begin
    NeedRun().Response.StatusCode := 301;
    Run.Response.StatusText := 'Moved Permanently';
  end
  else
  begin
    NeedRun().Response.StatusCode := 302;
    Run.Response.StatusText := 'Found';
  end;
  Run.Response.SetHeader('Location', Url);
  Run.ClearOutput();
  Run.ViewName := '';
  Run.Ended := True;
end;

procedure TEngineBeanContext.SetStatus(Code: Int; const Text: string);
begin
  if (Code < 100) or (Code > 599) then
    raise Exception.Create('Controller.Status: codice non valido');
  CheckHeaderText('Controller.Status', Text);
  NeedRun().Response.StatusCode := Code;
  Run.Response.StatusText := Text;
end;

procedure TEngineBeanContext.SetContentType(const Value: string);
begin
  CheckHeaderText('Controller.ContentType', Value);
  NeedRun().Response.ContentType := Value;
end;

procedure TEngineBeanContext.Emit(const Text: string);
begin
  if Length(NeedRun().Early) + Length(Text) > Run.Engine.MaxOutput then
    raise EPspError.CreatePos(pekLimit, Run.ControllerName, 0, 0,
      'la pagina produce troppo testo (limite ' + IntToStr(Run.Engine.MaxOutput) + ' byte)');
  Run.Early := Run.Early + Text;
end;

function TEngineBeanContext.CsrfToken: string;
begin
  Result := NeedRun().CsrfToken();
end;

function TEngineBeanContext.RequestBody: string;
begin
  Result := NeedRun().Request.Body;
end;

function TEngineBeanContext.CheckCsrf(const Value: string): Boolean;
begin
  Result := NeedRun().CheckCsrf(Value);
end;

function TEngineBeanContext.OnceToken: string;
begin
  Result := NeedRun().OnceToken();
end;

function TEngineBeanContext.CheckOnce(const Value: string): Boolean;
begin
  Result := NeedRun().CheckOnce(Value);
end;

function TEngineBeanContext.FlashGet(const Name: string): string;
begin
  Result := NeedRun().FlashRead(Name);
end;

procedure TEngineBeanContext.FlashSet(const Name, Value: string);
begin
  NeedRun().FlashWrite(Name, Value);
end;

function TEngineBeanContext.HasView: Boolean;
begin
  Result := (NeedRun().ViewName <> '') and not Run.Ended;
end;

{ Con --dev: una richiesta che finisce con oggetti seguiti cambiati e non scritti lo dice nei
  registri (chi ha dimenticato Flush o InTransaction perderebbe il cambio in silenzio). }
procedure WarnUnwritten(Db: TPspDbSession);
var
  Left: string;
begin
  if (Db = nil) or (Db.Attachment = nil) then
    Exit;
  Left := Db.Attachment.Unwritten();
  if Left <> '' then
    GetLogger('psp.orm').Warn('la richiesta finisce con cambi non scritti (manca Flush o InTransaction): ' + Left);
end;

function TEngineBeanContext.DevMode: Boolean;
begin
  Result := NeedRun().Engine.DevMode;
end;

{ Sulla sessione dei dati degli oggetti di questa richiesta: dentro una loro transazione aperta
  sulla base della coda, il lavoro esiste solo se la transazione è confermata. }
procedure TEngineBeanContext.Enqueue(const Job, Payload: string; DelaySeconds: Int);
begin
  NeedRun();
  PspEnqueueFor(PspBeans(), Db(), Job, Payload, DelaySeconds, PspJobNowSeconds());
end;

{ Il primo valore il cui nome è Name, senza distinguere maiuscole e minuscole; '' se non c'è. }
function FirstAnyCase(Pairs: TPspPairs; const Name: string): string;
var
  Index: Int;
  Wanted: string;
begin
  Result := '';
  Wanted := LowerCase(Name);
  for Index := 0 to Pairs.Names.Count - 1 do
    if LowerCase(Pairs.Names[Index]) = Wanted then
      Exit(Pairs.Values[Index]);
end;

function TEngineBeanContext.QueryStringAnyCase(const Name: string): string;
begin
  Result := FirstAnyCase(NeedRun().Request.Query, Name);
end;

function TEngineBeanContext.FormAnyCase(const Name: string): string;
begin
  Result := FirstAnyCase(NeedRun().Request.Form, Name);
end;

function TEngineBeanContext.IsEnded: Boolean;
begin
  Result := NeedRun().Ended;
end;

procedure TEngineBeanContext.EndNow;
begin
  NeedRun().Ended := True;
end;

procedure TEngineBeanContext.PassGate;
begin
  NeedRun().Response.GatePassed := True;
  NeedRun().Ended := True;
end;

procedure TEngineBeanContext.SetHandlerName(const Name: string);
begin
  NeedRun().ControllerName := Name;
end;

function TEngineBeanContext.SendMail(const Recipient, Subject, Body: string): Boolean;
begin
  Result := NeedRun().SendMail('Controller.SendMail', Recipient, Subject, Body);
end;

procedure TEngineBeanContext.SendMailLater(const Recipient, Subject, Body: string);
begin
  NeedRun().SendMailLater('Controller.SendMailLater', Db(), Recipient, Subject, Body);
end;

procedure TEngineBeanContext.MailPrepare(const Who, What, First, Second, Third: string);
begin
  NeedRun().MailPrepare(Who, What, First, Second, Third);
end;

function TEngineBeanContext.MailEnabled: Boolean;
begin
  Result := NeedRun().Engine.Mailer.Configured();
end;

function TEngineBeanContext.PublicUrl: string;
begin
  Result := NeedRun().Engine.PublicUrl;
end;

function TEngineBeanContext.RequestId: string;
begin
  Result := NeedRun().Request.RequestId;
end;

function TEngineBeanContext.FileCount: Int;
begin
  Result := NeedRun().Request.Uploads.Count;
end;

function TEngineBeanContext.FileField(Index: Int): string;
begin
  Result := UploadAt(NeedRun(), Index).FieldName;
end;

{ il nome dato dal visitatore, già ripulito: ciò che Request.SafeFileName dà alle pagine }
function TEngineBeanContext.FileName(Index: Int): string;
begin
  Result := PspSafeUploadName(UploadAt(NeedRun(), Index).FileName);
end;

function TEngineBeanContext.FileType(Index: Int): string;
begin
  Result := UploadAt(NeedRun(), Index).ContentType;
end;

function TEngineBeanContext.FileSize(Index: Int): Int;
begin
  Result := Length(UploadAt(NeedRun(), Index).Data);
end;

function TEngineBeanContext.SaveFile(Index: Int; const Name: string): Boolean;
var
  Upload: TPspUpload;
begin
  Upload := UploadAt(NeedRun(), Index);
  if Run.Engine.UploadDir = '' then
    raise Exception.Create('Controller.SaveFile: il server non ha una cartella per i file caricati');
  if not PspValidUploadName(Name) then
    raise Exception.Create('Controller.SaveFile: nome di file non ammesso');
  Result := PspSaveUpload(Run.Engine.UploadDir, Name, Upload.Data);
  Run.UploadNames := nil;
end;

function TEngineBeanContext.FileKind(Index: Int): string;
begin
  Result := PspKindOfBytes(UploadAt(NeedRun(), Index).Data);
end;

function TEngineBeanContext.FileImageWidth(Index: Int): Int;
var
  Height: Int;
begin
  Result := 0;
  Height := 0;
  PspImageSizeOfBytes(UploadAt(NeedRun(), Index).Data, Result, Height);
end;

function TEngineBeanContext.FileImageHeight(Index: Int): Int;
var
  Width: Int;
begin
  Result := 0;
  Width := 0;
  PspImageSizeOfBytes(UploadAt(NeedRun(), Index).Data, Width, Result);
end;

function TEngineBeanContext.SaveImage(Index: Int; const Name: string; MaxWidth, MaxHeight: Int; Crop: Boolean): Boolean;
begin
  Result := WriteImage(NeedRun(), UploadAt(Run, Index).Data, Name, MaxWidth, MaxHeight, Crop, 'Controller.SaveImage');
end;

function TEngineBeanContext.UploadKind(const Name: string): string;
var
  Path: string;
begin
  Path := ExistingUpload(NeedRun(), Name, 'Controller.UploadKind');
  if Path = '' then
    Result := ''
  else
    Result := PspFileKind(Path);
end;

function TEngineBeanContext.UploadImageWidth(const Name: string): Int;
var
  Path: string;
  Height: Int;
begin
  Result := 0;
  Height := 0;
  Path := ExistingUpload(NeedRun(), Name, 'Controller.UploadImageWidth');
  if Path <> '' then
    PspImageSize(Path, Result, Height);
end;

function TEngineBeanContext.UploadImageHeight(const Name: string): Int;
var
  Path: string;
  Width: Int;
begin
  Result := 0;
  Width := 0;
  Path := ExistingUpload(NeedRun(), Name, 'Controller.UploadImageHeight');
  if Path <> '' then
    PspImageSize(Path, Width, Result);
end;

function TEngineBeanContext.ResizeUpload(const Source, Name: string; MaxWidth, MaxHeight: Int; Crop: Boolean): Boolean;
var
  Path: string;
begin
  Path := ExistingUpload(NeedRun(), Source, 'Controller.ResizeUpload');
  Result := (Path <> '') and WriteImage(Run, PspReadFile(Path), Name, MaxWidth, MaxHeight, Crop, 'Controller.ResizeUpload');
end;

function TEngineBeanContext.UploadExists(const Name: string): Boolean;
begin
  Result := PspUploadPath(NeedRun().Engine.UploadDir, Name) <> '';
end;

function TEngineBeanContext.DeleteUpload(const Name: string): Boolean;
var
  Path: string;
begin
  Path := ExistingUpload(NeedRun(), Name, 'Controller.DeleteUpload');
  Result := (Path <> '') and PspDeleteUpload(Run.Engine.UploadDir, Name);
  Run.UploadNames := nil;
end;

{ La risposta diventa il file: niente vista. }
procedure TEngineBeanContext.SendFile(const Name: string);
begin
  NeedRun().Response.SendFilePath := ExistingUpload(Run, Name, 'Controller.SendFile');
  if Run.Response.SendFilePath = '' then
    raise Exception.Create('Controller.SendFile: file inesistente');
  Run.Response.ContentType := PspInlineMime(LowerCase(ExtractFileExt(Name)));
  Run.Response.SendFileInline := Run.Response.ContentType <> '';
  if Run.Response.ContentType = '' then
    Run.Response.ContentType := 'application/octet-stream';
  Run.Response.SendFileName := Name;
  Run.ClearOutput();
  Run.ViewName := '';
  Run.Ended := True;
end;

procedure TEngineBeanContext.RenewSession;
begin
  NeedRun().RenewSession();
end;

function TEngineBeanContext.RateLimit(const Key: string; Max, Seconds: Int): Boolean;
begin
  Result := NeedRun().Engine.RateLimiter.Hit(Key, Max, Seconds);
end;

function TEngineBeanContext.RateRetryAfter(const Key: string): Int;
begin
  Result := Int(NeedRun().Engine.RateLimiter.RetryAfter(Key));
end;

function TEngineBeanContext.RateOver(const Key: string; Max: Int): Boolean;
begin
  Result := NeedRun().Engine.RateLimiter.Over(Key, Max);
end;

procedure TEngineBeanContext.RateClear(const Key: string);
begin
  NeedRun().Engine.RateLimiter.Clear(Key);
end;

procedure TEngineBeanContext.SetHeader(const Name, Value: string);
begin
  CheckToken('Controller.Header', Name);
  CheckHeaderText('Controller.Header', Value);
  NeedRun().Response.HeaderNames.Add(Name);
  Run.Response.HeaderValues.Add(Value);
end;

procedure TPageRun.SessionPut(const Name: string; const Value: TPspValue);
var
  Before: string;
begin
  Before := SessionId;
  Engine.Sessions.Put(SessionId, Name, PspEncodeStored(Value));
  if SessionId <> Before then
    NewSessionId := SessionId;
end;

{ Prende i valori lasciati dalla richiesta precedente e li toglie dalla sessione: chi li legge
  li consuma. Senza sessione non c'è nulla da leggere (e non se ne apre una). }
procedure TPageRun.FlashLoad;
var
  Stored: string;
  Parts: TList<String>;
  Index, Equals: Int;
begin
  if FlashIn <> nil then
    Exit;
  FlashIn := TPspPairs.Create();
  if SessionId = '' then
    Exit;
  Stored := PspValueText(PspDecodeStored(Engine.Sessions.Get(SessionId, FlashKey)));
  if Stored = '' then
    Exit;
  Parts := SplitChar(Stored, 1);
  for Index := 0 to Parts.Count - 1 do
  begin
    Equals := Pos('=', Parts[Index]);
    if Equals >= 0 then
      FlashIn.Add(Copy(Parts[Index], 0, Equals), Copy(Parts[Index], Equals + 1, Length(Parts[Index]) - Equals - 1));
  end;
  SessionPut(FlashKey, PspText(''));
end;

function TPageRun.FlashRead(const Name: string): string;
begin
  FlashLoad();
  Result := FlashIn.First(Name);
end;

procedure TPageRun.FlashWrite(const Name, Value: string);
var
  Index: Int;
  Joined, Clean: string;
begin
  if (Name = '') or (Pos('=', Name) >= 0) or (Pos(Chr(1), Name) >= 0) then
    raise Exception.Create('Flash: nome non valido');
  { prima si ritirano quelli in arrivo: scrivere non deve cancellarli né mescolarli ai nuovi }
  FlashLoad();
  if FlashOut = nil then
    FlashOut := TPspPairs.Create();
  for Index := 0 to FlashOut.Names.Count - 1 do
    if FlashOut.Names[Index] = Name then
    begin
      FlashOut.Names.Delete(Index);
      FlashOut.Values.Delete(Index);
      Break;
    end;
  Clean := ReplaceAll(ReplaceAll(Value, Chr(1), ' '), Chr(0), ' ');
  FlashOut.Add(Name, Clean);
  Joined := '';
  for Index := 0 to FlashOut.Names.Count - 1 do
  begin
    if Index > 0 then
      Joined := Joined + Chr(1);
    Joined := Joined + FlashOut.Names[Index] + '=' + FlashOut.Values[Index];
  end;
  SessionPut(FlashKey, PspText(Joined));
end;

{ Session e Application conservano anche gli oggetti delle classi delle pagine: l'interprete
  glieli dà serializzati (vkSnapshot) e PspEncodeStored li scrive come ogni altro valore. }
function TSessionObject.AcceptsPageObjects: Boolean;
begin
  Result := True;
end;

function TApplicationObject.AcceptsPageObjects: Boolean;
begin
  Result := True;
end;

function TSessionObject.HasMember(const Member: string): Boolean;
begin
  Result := (Member = '') or IsOneOf(Member, SessionMembers);
end;

function TSessionObject.Invoke(const Member: string; Args: TList<TPspValue>; IsAssignment: Boolean): TPspValue;
var
  Before, Seed, Offered: string;
begin
  Result := PspNone();
  case Member of
    '', 'value':
      if IsAssignment then
      begin
        NeedCount(Args, 2, 'Session');
        Run.SessionPut(TextArg(Args, 0, 'Session'), Args[1]);
      end
      else
      begin
        NeedCount(Args, 1, 'Session');
        Result := PspLoose(PspDecodeStored(Run.Engine.Sessions.Get(Run.SessionId, TextArg(Args, 0, 'Session'))));
      end;
    'sessionid':
      begin
        NeedCount(Args, 0, 'Session.SessionID');
        Result := PspText(Run.SessionId);
      end;
    'timeout':
      if IsAssignment then
      begin
        NeedCount(Args, 1, 'Session.Timeout');
        Before := Run.SessionId;
        Run.Engine.Sessions.SetTimeoutMinutes(Run.SessionId, Int(IntegerArg(Args, 0, 'Session.Timeout')));
        if Run.SessionId <> Before then
          Run.NewSessionId := Run.SessionId;
      end
      else
      begin
        NeedCount(Args, 0, 'Session.Timeout');
        Result := PspInteger(Run.Engine.Sessions.GetTimeoutMinutes(Run.SessionId));
      end;
    'csrftoken':
      begin
        NeedCount(Args, 0, 'Session.CsrfToken');
        Result := PspText(Run.CsrfToken());
      end;
    'checkcsrf':
      begin
        { Vale il token della sessione, e vale quello legato al cookie: un modulo può essere
          stato mostrato prima che la sessione nascesse e inviato dopo. }
        NeedCount(Args, 1, 'Session.CheckCsrf');
        Result := PspBoolean(Run.CheckCsrf(TextArg(Args, 0, 'Session.CheckCsrf')));
      end;
    'oncetoken':
      begin
        NeedCount(Args, 0, 'Session.OnceToken');
        Result := PspText(Run.OnceToken());
      end;
    'checkonce':
      begin
        NeedCount(Args, 1, 'Session.CheckOnce');
        Result := PspBoolean(Run.CheckOnce(TextArg(Args, 0, 'Session.CheckOnce')));
      end;
    'regenerate':
      begin
        NeedCount(Args, 0, 'Session.Regenerate');
        Run.RenewSession();
      end;
    'abandon':
      begin
        NeedCount(Args, 0, 'Session.Abandon');
        Run.Engine.Sessions.Abandon(Run.SessionId);
        Run.SessionId := '';
        Run.NewSessionId := '';
      end;
  else
    NotYet('Session.' + Member);
  end;
end;

function TApplicationObject.HasMember(const Member: string): Boolean;
begin
  Result := (Member = '') or IsOneOf(Member, ApplicationMembers);
end;

function TApplicationObject.Invoke(const Member: string; Args: TList<TPspValue>; IsAssignment: Boolean): TPspValue;
begin
  Result := PspNone();
  case Member of
    '', 'contents':
      if IsAssignment then
      begin
        NeedCount(Args, 2, 'Application');
        Run.Engine.Application.Put(TextArg(Args, 0, 'Application'), PspEncodeStored(Args[1]));
      end
      else
      begin
        NeedCount(Args, 1, 'Application');
        Result := PspLoose(PspDecodeStored(Run.Engine.Application.Get(TextArg(Args, 0, 'Application'))));
      end;
    'lock':
      begin
        { il blocco della libreria non è rientrante: il secondo Lock della stessa pagina conta soltanto }
        NeedCount(Args, 0, 'Application.Lock');
        if Run.AppLocks = 0 then
          Run.Engine.Application.UserLock();
        Inc(Run.AppLocks);
      end;
    'unlock':
      begin
        NeedCount(Args, 0, 'Application.Unlock');
        if Run.AppLocks > 0 then
        begin
          Dec(Run.AppLocks);
          if Run.AppLocks = 0 then
            Run.Engine.Application.UserUnlock();
        end;
      end;
  else
    NotYet('Application.' + Member);
  end;
end;

{ ---------- DB e TPspQuery ---------- }

const
  StatementMembers = ' param paramnull execute eof next field fieldisnull fieldint fieldfloat fielddate fieldtime fielddatetime fieldinstant '
    + 'fieldcount fieldname ';
  DbOnlyMembers = ' prepare query lastid begintransaction commit rollback ';

function TPageRun.NeedDb: TPspDbSession;
begin
  if Db = nil then
  begin
    Db := TPspDbSession.Create(Engine.Databases);
    if Engine.FLentDb <> nil then
      Db.Lend(Engine.FLentDb);
  end;
  Result := Db;
end;

{ I membri che DB e un'istruzione di DB.Query hanno in comune. What è il nome con cui la pagina
  ha chiamato l'oggetto, per i messaggi. }
function InvokeStatement(Statement: TPspDbStatement; const Member, What: string; Args: TList<TPspValue>): TPspValue;
begin
  Result := PspNone();
  case Member of
    'param':
      begin
        NeedCount(Args, 2, What + '.Param');
        Statement.Param(TextArg(Args, 0, What + '.Param'), Args[1]);
      end;
    'paramnull':
      begin
        NeedCount(Args, 1, What + '.ParamNull');
        Statement.ParamNull(TextArg(Args, 0, What + '.ParamNull'));
      end;
    'execute':
      begin
        NeedCount(Args, 0, What + '.Execute');
        Result := PspInteger(Statement.Execute());
      end;
    'eof':
      begin
        NeedCount(Args, 0, What + '.EOF');
        Result := PspBoolean(Statement.EOF());
      end;
    'next':
      begin
        NeedCount(Args, 0, What + '.Next');
        Statement.Next();
      end;
    'field':
      begin
        NeedCount(Args, 1, What + '.Field');
        Result := PspText(Statement.Field(TextArg(Args, 0, What + '.Field')));
      end;
    'fieldisnull':
      begin
        NeedCount(Args, 1, What + '.FieldIsNull');
        Result := PspBoolean(Statement.FieldIsNull(TextArg(Args, 0, What + '.FieldIsNull')));
      end;
    'fieldint':
      begin
        NeedCount(Args, 1, What + '.FieldInt');
        Result := PspInteger(Statement.FieldInt(TextArg(Args, 0, What + '.FieldInt')));
      end;
    'fieldfloat':
      begin
        NeedCount(Args, 1, What + '.FieldFloat');
        Result := PspFloat(Statement.FieldFloat(TextArg(Args, 0, What + '.FieldFloat')));
      end;
    'fielddate':
      begin
        NeedCount(Args, 1, What + '.FieldDate');
        Result := PspFromDate(Statement.FieldMoment(TextArg(Args, 0, What + '.FieldDate'), What + '.FieldDate', False).Date);
      end;
    'fieldtime':
      begin
        NeedCount(Args, 1, What + '.FieldTime');
        Result := PspFromTime(Statement.FieldMoment(TextArg(Args, 0, What + '.FieldTime'), What + '.FieldTime', True).Time);
      end;
    'fielddatetime':
      begin
        NeedCount(Args, 1, What + '.FieldDateTime');
        Result := PspFromDateTime(Statement.FieldMoment(TextArg(Args, 0, What + '.FieldDateTime'), What + '.FieldDateTime', False));
      end;
    'fieldinstant':
      begin
        NeedCount(Args, 1, What + '.FieldInstant');
        Result := PspFromInstant(Statement.FieldInstant(TextArg(Args, 0, What + '.FieldInstant'), What + '.FieldInstant'));
      end;
    'fieldcount':
      begin
        NeedCount(Args, 0, What + '.FieldCount');
        Result := PspInteger(Statement.FieldCount());
      end;
    'fieldname':
      begin
        NeedCount(Args, 1, What + '.FieldName');
        Result := PspText(Statement.FieldName(Int(IntegerArg(Args, 0, What + '.FieldName'))));
      end;
  end;
end;

function TDbObject.HasMember(const Member: string): Boolean;
begin
  Result := IsOneOf(Member, StatementMembers) or IsOneOf(Member, DbOnlyMembers);
end;

function TDbObject.Invoke(const Member: string; Args: TList<TPspValue>; IsAssignment: Boolean): TPspValue;
var
  Session: TPspDbSession;
  Query: TQueryObject;
begin
  Result := PspNone();
  if IsAssignment then
    raise Exception.Create('DB.' + Member + ' non si assegna');
  Session := Run.NeedDb();
  case Member of
    'prepare':
      begin
        NeedCount(Args, 2, 'DB.Prepare');
        Session.Main.Prepare(TextArg(Args, 0, 'DB.Prepare'), TextArg(Args, 1, 'DB.Prepare'));
      end;
    'query':
      begin
        NeedCount(Args, 2, 'DB.Query');
        Query := TQueryObject.Create();
        Query.Statement := Session.Query(TextArg(Args, 0, 'DB.Query'), TextArg(Args, 1, 'DB.Query'));
        Result := PspObject(Query);
      end;
    'lastid':
      begin
        NeedCount(Args, 1, 'DB.LastId');
        Result := PspInteger(Session.LastId(TextArg(Args, 0, 'DB.LastId')));
      end;
    'begintransaction':
      begin
        NeedCount(Args, 1, 'DB.BeginTransaction');
        Session.BeginTransaction(TextArg(Args, 0, 'DB.BeginTransaction'));
      end;
    'commit':
      begin
        NeedCount(Args, 1, 'DB.Commit');
        Session.Commit(TextArg(Args, 0, 'DB.Commit'));
      end;
    'rollback':
      begin
        NeedCount(Args, 1, 'DB.Rollback');
        Session.Rollback(TextArg(Args, 0, 'DB.Rollback'));
      end;
  else
    Result := InvokeStatement(Session.Main, Member, 'DB', Args);
  end;
end;

function TQueryObject.HasMember(const Member: string): Boolean;
begin
  Result := IsOneOf(Member, StatementMembers) or (Member = 'close');
end;

function TQueryObject.Invoke(const Member: string; Args: TList<TPspValue>; IsAssignment: Boolean): TPspValue;
begin
  Result := PspNone();
  if IsAssignment then
    raise Exception.Create('TPspQuery.' + Member + ' non si assegna');
  if Member = 'close' then
  begin
    NeedCount(Args, 0, 'TPspQuery.Close');
    Statement.Close();
  end
  else
    Result := InvokeStatement(Statement, Member, 'TPspQuery', Args);
end;

function TMissingObject.HasMember(const Member: string): Boolean;
begin
  Result := True;
end;

function TMissingObject.Invoke(const Member: string; Args: TList<TPspValue>; IsAssignment: Boolean): TPspValue;
begin
  Result := PspNone();
  NotYet(Name);
end;

function BuildHost(Run: TPageRun): TPspHost;
var
  Request: TRequestObject;
  Response: TResponseObject;
  Server: TServerObject;
  Logs: TLogObject;
  Functions: TFunctionsObject;
  Session: TSessionObject;
  Application: TApplicationObject;
  Data: TDbObject;
  Context: TEngineBeanContext;
  Variable: TPspBeanVariable;
  Bean: TPspBean;
  Index: Int;
begin
  Result := TPspHost.Create();
  Request := TRequestObject.Create();
  Request.Run := Run;
  Result.AddObject('Request', Request);
  Response := TResponseObject.Create();
  Response.Run := Run;
  Result.AddObject('Response', Response);
  Server := TServerObject.Create();
  Server.Run := Run;
  Result.AddObject('Server', Server);
  Logs := TLogObject.Create();
  Logs.Run := Run;
  Result.AddObject('Log', Logs);
  Functions := TFunctionsObject.Create();
  Functions.Run := Run;
  Result.Functions := Functions;
  Session := TSessionObject.Create();
  Session.Run := Run;
  Result.AddObject('Session', Session);
  Application := TApplicationObject.Create();
  Application.Run := Run;
  Result.AddObject('Application', Application);
  Data := TDbObject.Create();
  Data.Run := Run;
  Result.AddObject('DB', Data);
  Result.AddTypeName('TPspQuery');
  PspDateRegister(Result);
  { gli oggetti del sito: uno nuovo per pagina, oppure quello condiviso da tutto il server }
  PspBeans().Seal();
  Context := TEngineBeanContext.Create();
  Context.Run := Run;
  Run.BeanContext := Context;
  Run.Host := Result;
  for Index := 0 to PspBeans().VariableCount() - 1 do
  begin
    Variable := PspBeans().VariableAt(Index);
    if Variable.Shared <> nil then
      Bean := Variable.Shared
    else
    begin
      Bean := Variable.BeanClass.NewBean();
      Bean.Context := Context;
    end;
    Result.AddObject(Variable.Name, Variable.BeanClass.Wrap(Bean));
  end;
  for Index := 0 to PspBeans().TypeNameCount() - 1 do
    Result.AddTypeName(PspBeans().TypeNameAt(Index));
end;

{ Scioglie i riferimenti circolari fra la richiesta e i suoi oggetti, che il conteggio dei
  riferimenti da solo non libererebbe mai. }
procedure ReleaseHost(Run: TPageRun; Host: TPspHost);
var
  Found: TPspHostObject;
begin
  Run.Execution := nil;
  Run.Host := nil;
  { gli oggetti del sito che sopravvivono alla pagina non la vedono più }
  if Run.BeanContext <> nil then
  begin
    TEngineBeanContext(Run.BeanContext).Run := nil;
    Run.BeanContext := nil;
  end;
  Found := Host.Find('request');
  if Found <> nil then
    TPageObject(Found).Run := nil;
  Found := Host.Find('response');
  if Found <> nil then
    TPageObject(Found).Run := nil;
  Found := Host.Find('server');
  if Found <> nil then
    TPageObject(Found).Run := nil;
  Found := Host.Find('session');
  if Found <> nil then
    TPageObject(Found).Run := nil;
  Found := Host.Find('application');
  if Found <> nil then
    TPageObject(Found).Run := nil;
  Found := Host.Find('db');
  if Found <> nil then
    TPageObject(Found).Run := nil;
  if Host.Functions <> nil then
    TPageObject(Host.Functions).Run := nil;
end;

{ ------------------------------------------------------------------ inclusioni }

type
  TIncludeLoader = class(IPspIncludeLoader)
  public
    Root: string;
    FileNames: TList<String>;
    Stamps: TList<TPspFileStamp>;
    constructor Create(const ARoot: string);
    function LoadInclude(const FromFile, Spec: string; IsVirtual: Boolean; out FileName, Content: string): Boolean;
  end;

constructor TIncludeLoader.Create(const ARoot: string);
begin
  inherited Create();
  Root := ARoot;
  FileNames := TList<String>.Create();
  Stamps := TList<TPspFileStamp>.Create();
end;

function TIncludeLoader.LoadInclude(const FromFile, Spec: string; IsVirtual: Boolean;
  out FileName, Content: string): Boolean;
var
  Candidate: string;
  Stamp: TPspFileStamp;
begin
  Result := False;
  FileName := '';
  Content := '';
  if (Root = '') or (Pos(Chr(0), Spec) >= 0) then
    Exit;
  if IsVirtual then
    Candidate := Root + '/' + Spec
  else if (Spec <> '') and (Spec[0] = 47) then
    Exit
  else
    Candidate := ExtractFileDir(FromFile) + '/' + Spec;
  { come per le richieste: conta il percorso reale, che deve restare sotto la radice }
  FileName := PspRealPath(Candidate);
  if (FileName = '') or not PspIsUnder(Root, FileName) then
    Exit;
  if not GetStamp(FileName, Stamp) or (Stamp.Size > PspMaxIncludeBytes) then
    Exit;
  Content := PspReadFile(FileName);
  FileNames.Add(FileName);
  Stamps.Add(Stamp);
  Result := True;
end;

{ ------------------------------------------------------------------ motore }

constructor TPspEngine.Create(const Root: string);
var
  Index: Int;
begin
  inherited Create();
  FRoot := Root;
  FLock := TPspLock.Create();
  FPages := TOrderedDictionary<string, TPspCachedPage>.Create();
  FRateLimiter := TPspRateLimiter.Create();
  FSessions := TPspSessionStore.Create();
  FApplication := TPspApplicationStore.Create();
  FDatabases := TPspDbRegistry.Create();
  FRoutes := TList<TPspRoute>.Create();
  FViewRoot := '';
  FDevMode := False;
  { i controller registrati dal programma: un modello sbagliato ferma il server all'avvio }
  FDispatcher := PspNewDispatcher();
  FRoutesOpen := False;
  FPublicUrl := '';
  FMailer := TPspMailer.Create();
  MaxSteps := PspDefaultMaxSteps;
  MaxOutput := PspDefaultMaxOutput;
  Compilations := 0;
  CachedPages := 0;
end;

{ ---------- indirizzo pubblico e indirizzi con parametri ---------- }

const
  PspMaxRoutes = 200;
  HostChars = 'abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789.-';

function PspClientAddress(const Connection, ForwardedFor: string; TrustProxy: Boolean): string;
var
  Position: Int;
  Last: string;
begin
  Result := Connection;
  if not TrustProxy then
    Exit;
  Position := Length(ForwardedFor) - 1;
  while (Position >= 0) and (ForwardedFor[Position] <> 44) do
    Dec(Position);
  Last := Trim(Copy(ForwardedFor, Position + 1, Length(ForwardedFor) - Position - 1));
  if (Last = '') or (Length(Last) > 45) or not PspOnlyChars(Last, '0123456789abcdefABCDEF.:') then
    Exit;
  Result := Last;
end;

function PspPublicUrl(const Value: string): string;
var
  Whole, Rest, HostName, Port: string;
  Colon: Int;
begin
  Whole := Trim(Value);
  while (Whole <> '') and (Whole[Length(Whole) - 1] = 47) do
    Whole := Copy(Whole, 0, Length(Whole) - 1);
  if LowerCase(Copy(Whole, 0, 8)) = 'https://' then
    Rest := Copy(Whole, 8, Length(Whole) - 8)
  else if LowerCase(Copy(Whole, 0, 7)) = 'http://' then
    Rest := Copy(Whole, 7, Length(Whole) - 7)
  else
    raise Exception.Create('indirizzo pubblico: deve cominciare con http:// o https://');
  Port := '';
  Colon := Pos(':', Rest);
  if Colon >= 0 then
  begin
    HostName := Copy(Rest, 0, Colon);
    Port := Copy(Rest, Colon + 1, Length(Rest) - Colon - 1);
    if (Port = '') or (Length(Port) > 5) then
      raise Exception.Create('indirizzo pubblico: porta non valida');
    if not PspIsDigits(Port) then
      raise Exception.Create('indirizzo pubblico: solo schema, host e porta (niente percorso)');
    if (StrToInt(Port) < 1) or (StrToInt(Port) > 65535) then
      raise Exception.Create('indirizzo pubblico: porta non valida');
  end
  else
    HostName := Rest;
  if (HostName <> '') and not PspOnlyChars(HostName, HostChars) then
    raise Exception.Create('indirizzo pubblico: solo schema, host e porta (niente percorso)');
  if (HostName = '') or (Length(HostName) > 253) or (HostName[0] = 46) or (HostName[0] = 45)
    or (HostName[Length(HostName) - 1] = 46) or (HostName[Length(HostName) - 1] = 45) then
    raise Exception.Create('indirizzo pubblico: nome dell''host non valido');
  Result := LowerCase(Copy(Whole, 0, Length(Whole) - Length(Rest))) + LowerCase(HostName);
  if Port <> '' then
    Result := Result + ':' + Port;
end;

function TPspEngine.AssetAddress(const Name: string): string;
var
  Path, Full, Mime: string;
  Size, Millis: Int64;
begin
  if (Name = '') or (Pos('?', Name) >= 0) or (Pos('#', Name) >= 0) then
    raise Exception.Create('Server.Asset: il nome di un file del sito, senza «?» né «#»');
  Path := Name;
  if Path[0] <> 47 then
    Path := '/' + Path;
  Full := '';
  if (FRoot = '') or (PspResolve(FRoot, Path, Full, Mime) <> pkStatic) then
    raise Exception.Create('Server.Asset: non è un file che il sito serve: ' + Name);
  Size := FileSize(Full);
  Millis := GetModifiedMillis(Full);
  if (Size < 0) or (Millis < 0) then
    raise Exception.Create('Server.Asset: non è un file che il sito serve: ' + Name);
  Result := Name + '?v=' + PspFileVersion(Size, Millis);
end;

procedure TPspEngine.SetPublicUrl(const Value: string);
begin
  if Value = '' then
    FPublicUrl := ''
  else
    FPublicUrl := PspPublicUrl(Value);
end;


{ Controlla il modello (pspdispatch) e ne fa un indirizzo che porta a una pagina. }
function TPspEngine.NewRoute(const Pattern, Target: string): TPspRoute;
var
  Compiled: TPspPattern;
  Index: Int;
  Full, Mime: string;
begin
  Compiled := PspNewPattern(Pattern, False);
  for Index := 0 to FRoutes.Count - 1 do
    if FRoutes[Index].Pattern = Pattern then
      raise Exception.Create('Server.Route: indirizzo già definito: ' + Pattern);
  if FDispatcher.HasPattern(Pattern) then
    raise Exception.Create('Server.Route: indirizzo già definito: ' + Pattern);
  { la pagina deve esistere ed essere una pagina del sito: si scopre all'avvio, non al primo
    visitatore }
  if (FRoot <> '') and (PspResolve(FRoot, Target, Full, Mime) <> pkPage) then
    raise Exception.Create('Server.Route: ' + Pattern + ' porta a una pagina che non esiste: ' + Target);
  if (FRoot = '') and ((Target = '') or (Target[0] <> 47)) then
    raise Exception.Create('Server.Route: la pagina si indica dalla radice del sito: ' + Target);
  Result := TPspRoute.Create();
  Result.Pattern := Pattern;
  Result.Target := Target;
  Result.Compiled := Compiled;
end;

procedure TPspEngine.AddRoute(const Pattern, Target: string);
begin
  if FRoutes.Count >= PspMaxRoutes then
    raise Exception.Create('Server.Route: troppi indirizzi (al più ' + IntToStr(PspMaxRoutes) + ')');
  FRoutes.Add(NewRoute(Pattern, Target));
end;

{ Il primo indirizzo di global.psp che corrisponde a RawPath (il percorso com'è arrivato): i suoi
  parametri, già decodificati, finiscono in Params. }
function TPspEngine.MatchRoute(const RawPath: string; out Target: string; Params: TPspPairs): Boolean;
var
  PathSegments: TList<String>;
  Index: Int;
begin
  Target := '';
  Result := False;
  if (FRoutes.Count = 0) or (RawPath = '') or (RawPath[0] <> 47) then
    Exit;
  PathSegments := PspSplitPath(RawPath);
  for Index := 0 to FRoutes.Count - 1 do
    if FRoutes[Index].Compiled.Matches(PathSegments, Params) then
    begin
      Target := FRoutes[Index].Target;
      Exit(True);
    end;
end;

function TPspEngine.MatchController(const RawPath: string; Params: TPspPairs): TPspControllerEntry;
var
  Allowed: string;
begin
  Result := FDispatcher.Find('GET', RawPath, Params, Allowed);
end;

function TPspEngine.FindController(const Method, RawPath: string; Params: TPspPairs; out Allowed: string): TPspControllerEntry;
begin
  Result := FDispatcher.Find(Method, RawPath, Params, Allowed);
end;


function TPspEngine.RouteCount: Int;
begin
  Result := FRoutes.Count;
end;

procedure TPspEngine.RenderStartup(const FileName: string);
begin
  FRoutes.Clear();
  FRoutesOpen := True;
  try
    Render(FileName, TPspPageRequest.Create(), TPspPageResponse.Create());
  finally
    FRoutesOpen := False;
  end;
end;

procedure TPspEngine.RenderMigration(const FileName: string; Connection: TDbConnection);
begin
  FLentDb := Connection;
  try
    Render(FileName, TPspPageRequest.Create(), TPspPageResponse.Create());
  finally
    FLentDb := nil;
  end;
end;

{ Il nome di un file come compare negli errori: dalla radice del sito, senza il percorso del disco. }
function TPspEngine.ShownName(const FileName: string): string;
begin
  if (FRoot <> '') and PspIsUnder(FRoot, FileName) then
    Result := Copy(FileName, Length(FRoot) + 1, Length(FileName) - Length(FRoot) - 1)
  else
    Result := FileName;
end;

function TPspEngine.IsFresh(Page: TPspCachedPage; UsesPrelude: Boolean): Boolean;
var
  Index: Int;
  Stamp: TPspFileStamp;
begin
  Result := False;
  { before.psp comparsa o sparita dopo la lettura: fra i file della pagina non risulta }
  if Page.UsesPrelude <> UsesPrelude then
    Exit;
  for Index := 0 to Page.FileNames.Count - 1 do
  begin
    if not GetStamp(Page.FileNames[Index], Stamp) then
      Exit;
    if (Stamp.Millis <> Page.Stamps[Index].Millis) or (Stamp.Size <> Page.Stamps[Index].Size) then
      Exit;
  end;
  Result := True;
end;

{ Base è la radice per inclusioni e before.psp: quella del sito, o la cartella delle viste. }
function TPspEngine.Load(const FileName, Base: string; Host: TPspHost): TPspCachedPage;
var
  UsesPrelude: Boolean;
  Prelude, Problem: string;
  Loader: TIncludeLoader;
  Fresh: TPspCachedPage;
  Stamp: TPspFileStamp;
  ProblemRow, ProblemCol, FileIndex, PageLine, PageCol: Int;
begin
  { before.psp della radice va in testa a ogni pagina del sito, tranne il codice d'avvio e sé stessa }
  UsesPrelude := (Base <> '') and (FileName <> Base + '/' + PspGlobalPage)
    and (FileName <> Base + '/' + PspBeforePage) and (GetFileKind(Base + '/' + PspBeforePage, True) = fkFile);
  Result := nil;
  if FPages.TryGetValue(FileName, Result) and IsFresh(Result, UsesPrelude) then
    Exit;
  Prelude := '';
  if UsesPrelude then
    Prelude := '/' + PspBeforePage;
  if not GetStamp(FileName, Stamp) then
    raise EPspError.CreatePos(pekTranslate, ShownName(FileName), 0, 0, 'pagina non trovata');
  Loader := TIncludeLoader.Create(Base);
  Fresh := TPspCachedPage.Create();
  Fresh.UsesPrelude := UsesPrelude;
  Fresh.Translation := PspTranslatePage(PspReadFile(FileName), FileName, Prelude, Loader);
  Problem := '';
  ProblemRow := 0;
  ProblemCol := 0;
  try
    Fresh.Code := PspCompile(Fresh.Translation.Script, Host);
  except
    on E: EPspScriptError do
    begin
      Problem := E.Message;
      ProblemRow := E.Row;
      ProblemCol := E.Col;
    end;
  end;
  if Problem <> '' then
  begin
    Fresh.Translation.MapPosition(ProblemRow, ProblemCol, FileIndex, PageLine, PageCol);
    raise EPspError.CreatePos(pekCompile, ShownName(Fresh.Translation.Files[FileIndex]), PageLine, PageCol, Problem);
  end;
  Fresh.FileNames := Loader.FileNames;
  Fresh.Stamps := Loader.Stamps;
  Fresh.FileNames.Add(FileName);
  Fresh.Stamps.Add(Stamp);
  Inc(Compilations);
  if FPages.ContainsKey(FileName) then
    FPages.Remove(FileName);
  FPages.Add(FileName, Fresh);
  CachedPages := FPages.Count;
  Result := Fresh;
end;

procedure TPspEngine.Render(const FileName: string; Request: TPspPageRequest; Response: TPspPageResponse);
begin
  RunPage(FileName, nil, Request, Response);
end;

procedure TPspEngine.RenderController(Controller: TPspControllerEntry; Request: TPspPageRequest;
  Response: TPspPageResponse);
begin
  if Controller = nil then
    raise Exception.Create('RenderController: manca il controller');
  RunPage('', Controller, Request, Response);
end;

{ Il controller con i suoi intercettori: lo esegue il dispatcher (pspdispatch). Un'eccezione che
  nessuno ha gestito diventa un errore che nomina il controller. }
procedure RunController(Run: TPageRun; Registered: TPspControllerEntry);
begin
  try
    Run.Engine.Dispatcher.Dispatch(Registered, Run.BeanContext, Run.Request.Path);
  except
    on E: EPspError do
      raise;
    on E: Exception do
      raise EPspError.CreatePos(pekRuntime, Run.ControllerName, 0, 0, E.Message);
  end;
end;


procedure TPspEngine.RunPage(const FileName: string; Controller: TPspControllerEntry;
  Request: TPspPageRequest; Response: TPspPageResponse);
var
  PageFile, Base: string;
  RunsPage: Boolean;
  Run: TPageRun;
  Host: TPspHost;
  Page: TPspCachedPage;
  Execution: TPspExecution;
  Problem: string;
  ProblemKind: TPspErrorKind;
  ProblemRow, ProblemCol, FileIndex, PageLine, PageCol: Int;
  SessionFlushed: Boolean;
begin
  SessionFlushed := False;
  Run := TPageRun.Create();
  Run.Engine := Self;
  Run.Request := Request;
  Run.Response := Response;
  Run.AppLocks := 0;
  Run.MailsSent := 0;
  Run.MailDraft := nil;
  Run.LogName := '';
  Run.PageLogger := nil;
  Run.LogCount := 0;
  Run.Db := nil;
  Run.BeanDb := nil;
  Run.BeanContext := nil;
  Run.Host := nil;
  Run.Early := '';
  Run.ViewName := '';
  Run.ControllerName := '';
  Run.Ended := False;
  Run.NewSessionId := '';
  Run.CsrfSeed := '';
  { il cookie porta un identificativo: vale solo se il deposito lo conosce e non è scaduto }
  Run.SessionId := Request.Cookies.First(PspSessionCookie);
  if not FSessions.Touch(Run.SessionId) then
    Run.SessionId := '';
  Host := BuildHost(Run);
  try
    PageFile := FileName;
    Base := FRoot;
    RunsPage := True;
    if Controller <> nil then
    begin
      { stessa sessione, stessa base dati e stessi oggetti che poi vedrà la vista }
      RunController(Run, Controller);
      RunsPage := not Run.Ended and (Run.ViewName <> '');
      if RunsPage then
      begin
        if Run.ViewName[0] = 47 then
          PageFile := PspRealPath(Base + Run.ViewName)
        else
        begin
          Base := FViewRoot;
          if Base = '' then
            raise EPspError.CreatePos(pekRuntime, Run.ControllerName, 0, 0,
              'nessuna cartella delle viste (opzione --views): ' + Run.ViewName);
          PageFile := PspRealPath(Base + '/' + Run.ViewName + '.psp');
        end;
        if (Base = '') or (PageFile = '') or not PspIsUnder(Base, PageFile) or (ExtractFileExt(PageFile) <> '.psp') then
          raise EPspError.CreatePos(pekRuntime, Run.ControllerName, 0, 0,
            'la vista non esiste o non è una pagina del sito: ' + Run.ViewName);
      end;
    end;
    if not RunsPage then
      Response.Body := Run.Early
    else
    begin
    FLock.Lock();
    try
      Page := Load(PageFile, Base, Host);
    finally
      FLock.Unlock();
    end;
    { il logger della pagina prende il nome dal suo percorso: page.… nella radice, view.… fra le viste }
    if Base = FRoot then
      Run.LogName := PspPageLogName('page', Copy(PageFile, Length(Base), Length(PageFile) - Length(Base)))
    else
      Run.LogName := PspPageLogName('view', Copy(PageFile, Length(Base), Length(PageFile) - Length(Base)));
    Run.PageLogger := nil;
    Execution := TPspExecution.Create(Page.Code, Host);
    Execution.MaxSteps := MaxSteps;
    Execution.MaxOutput := MaxOutput;
    Run.Execution := Execution;
    Problem := '';
    ProblemKind := pekRuntime;
    ProblemRow := 0;
    ProblemCol := 0;
    try
      Execution.Run();
    except
      on E: EPspScriptError do
      begin
        Problem := E.Message;
        ProblemRow := E.Row;
        ProblemCol := E.Col;
        if E.Kind = sekLimit then
          ProblemKind := pekLimit;
      end;
    end;
    if Problem <> '' then
    begin
      Page.Translation.MapPosition(ProblemRow, ProblemCol, FileIndex, PageLine, PageCol);
      raise EPspError.CreatePos(ProblemKind, ShownName(Page.Translation.Files[FileIndex]), PageLine, PageCol, Problem);
    end;
    Response.Body := Run.Early + Execution.Output.ToString();
    end;
    if Run.NewSessionId <> '' then
      Response.SetCookieLine(PspSessionCookie, PspSessionCookie + '=' + Run.NewSessionId
        + '; Path=/; HttpOnly; SameSite=Lax');
    { con un deposito esterno delle sessioni: ciò che la richiesta ha cambiato si scrive lì
      prima di rispondere (se non riesce, la richiesta fallisce: non si risponde «fatto») }
    SessionFlushed := True;
    FSessions.Flush(Run.SessionId);
  finally
    { una pagina finita con un errore: ciò che aveva già scritto in sessione resta, come in
      memoria; se nemmeno questo riesce, resta da scrivere alla prossima richiesta }
    if not SessionFlushed then
      try
        FSessions.Flush(Run.SessionId);
      except
        on E: Exception do
          SessionFlushed := False;
      end;
    { una pagina che finisce (o viene fermata) con Application.Lock preso non blocca le altre }
    if Run.AppLocks > 0 then
    begin
      Run.AppLocks := 0;
      FApplication.UserUnlock();
    end;
    { le istruzioni si chiudono, una transazione rimasta aperta si annulla, le connessioni si chiudono }
    if Run.Db <> nil then
    begin
      if FDevMode then
        WarnUnwritten(Run.Db);
      Run.Db.Finish();
      Run.Db := nil;
    end;
    if Run.BeanDb <> nil then
    begin
      if FDevMode then
        WarnUnwritten(Run.BeanDb);
      Run.BeanDb.Finish();
      Run.BeanDb := nil;
    end;
    ReleaseHost(Run, Host);
  end;
end;

end.
