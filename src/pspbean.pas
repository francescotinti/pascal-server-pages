unit pspbean;

{ Oggetti Pascal del sito resi disponibili alle pagine, senza scrivere a mano le dichiarazioni
  per l'interprete. Una riga, prima di avviare il server:

      PspBeans.Add('Carrello', TCarrello, TypeInfo(ICarrello));

  e in ogni pagina esiste la variabile Carrello, con:
  - le proprietà published della classe;
  - i metodi dichiarati nell'interfaccia (che la classe implementa, con i metodi published).

  Perché l'interfaccia: Free Pascal 3.2 conserva per i metodi di una classe solo nome e
  indirizzo; i parametri li conserva solo per i metodi di un'interfaccia compilata con $M+.
  Il compilatore garantisce che classe e interfaccia coincidano; qui si prende la firma dalla
  seconda e l'indirizzo dalla prima.

  Add: un oggetto nuovo per ogni esecuzione di pagina (anche se la pagina non lo usa: il
  costruttore dev'essere leggero), creato con Create e liberato alla fine.
  AddShared: un solo oggetto per tutto il server, usato da più thread insieme: deve
  proteggersi da sé.

  Tipi ammessi per parametri e risultati: interi, Int64, Boolean, string, Double, Variant; per le
  proprietà gli stessi meno Int64 e Variant. Un tipo diverso è un errore al momento di Add, non
  alla prima pagina. }

{$mode objfpc}{$H+}

interface

uses
  SysUtils, Classes, TypInfo, uPSCompiler, uPSRuntime, uPSUtils, pspdb;

type
  { Classe base degli oggetti del sito. Implementa IUnknown senza conteggio dei riferimenti:
    l'interfaccia serve solo a descrivere i metodi, la vita dell'oggetto la decide il server. }
  TPspBean = class(TPersistent, IUnknown)
  protected
    function QueryInterface({$ifdef FPC_HAS_CONSTREF}constref{$else}const{$endif} IID: TGUID; out Obj): HResult; {$ifdef windows}stdcall{$else}cdecl{$endif};
    function _AddRef: LongInt; {$ifdef windows}stdcall{$else}cdecl{$endif};
    function _Release: LongInt; {$ifdef windows}stdcall{$else}cdecl{$endif};
    { La sessione e i valori condivisi della pagina che sta chiamando l'oggetto, come
      Session['n'] e Application['n'] nelle pagine (stesse regole: una sessione nuova non si
      può aprire dopo Response.Flush). Fuori da una chiamata di pagina sollevano un'eccezione. }
    function GetSession(const Name: string): Variant;
    procedure SetSession(const Name: string; const Value: Variant);
    function GetApplication(const Name: string): Variant;
    procedure SetApplication(const Name: string; const Value: Variant);
    { La richiesta che la pagina sta servendo, come Request.QueryString('n'), Request.Form('n'),
      Request.Cookies('n'), Request.ServerVariables('n') nelle pagine. }
    function QueryString(const Name: string): string;
    function Form(const Name: string): string;
    function Cookie(const Name: string): string;
    function ServerVariable(const Name: string): string;
    { Le basi di dati del server, con gli stessi metodi dell'oggetto DB delle pagine (Prepare,
      Param, Execute, EOF, Next, Field, …). È una sessione a parte da quella della pagina,
      comune a tutti gli oggetti durante la stessa esecuzione: l'istruzione in corso della pagina
      non viene toccata, e le transazioni della pagina e degli oggetti sono distinte. Chiusa
      alla fine della pagina (una transazione rimasta aperta viene annullata). }
    function Db: TPspDbSession;
  public
    constructor Create; virtual;
  end;

  TPspBeanClass = class of TPspBean;

  { Ciò che il motore mette a disposizione degli oggetti mentre una pagina è in esecuzione. }
  TPspPageAccess = class
  public
    function SessionGet(const Name: string): Variant; virtual; abstract;
    procedure SessionSet(const Name: string; const Value: Variant); virtual; abstract;
    function ApplicationGet(const Name: string): Variant; virtual; abstract;
    procedure ApplicationSet(const Name: string; const Value: Variant); virtual; abstract;
    function QueryString(const Name: string): string; virtual; abstract;
    function Form(const Name: string): string; virtual; abstract;
    function Cookie(const Name: string): string; virtual; abstract;
    function ServerVariable(const Name: string): string; virtual; abstract;
    function BeanDb: TPspDbSession; virtual; abstract;
    { Per i controller. }
    function Bean(const Name: string): TObject; virtual; abstract;
    procedure SetView(const Page: string); virtual; abstract;
    procedure Redirect(const URL: string; Permanent: Boolean); virtual; abstract;
    procedure SetStatus(Code: Integer; const Text: string); virtual; abstract;
    procedure SetContentType(const Value: string); virtual; abstract;
    procedure Write(const S: string); virtual; abstract;
    function CsrfToken: string; virtual; abstract;
    function CheckCsrf(const Value: string): Boolean; virtual; abstract;
    function FlashGet(const Name: string): string; virtual; abstract;
    function HasView: Boolean; virtual; abstract;
    function DevMode: Boolean; virtual; abstract;
    procedure FlashSet(const Name, Value: string); virtual; abstract;
    function SendMail(const ToAddr, Subject, Body: string): Boolean; virtual; abstract;
    function MailEnabled: Boolean; virtual; abstract;
    function PublicUrl: string; virtual; abstract;
    function FileCount: Integer; virtual; abstract;
    function FileField(Index: Integer): string; virtual; abstract;
    function FileName(Index: Integer): string; virtual; abstract;
    function FileType(Index: Integer): string; virtual; abstract;
    function FileSize(Index: Integer): Integer; virtual; abstract;
    function SaveFile(Index: Integer; const Name: string): Boolean; virtual; abstract;
    function FileKind(Index: Integer): string; virtual; abstract;
    function FileImageWidth(Index: Integer): Integer; virtual; abstract;
    function FileImageHeight(Index: Integer): Integer; virtual; abstract;
    function SaveImage(Index: Integer; const Name: string; MaxWidth, MaxHeight: Integer): Boolean; virtual; abstract;
    function SaveImageCropped(Index: Integer; const Name: string; MaxWidth, MaxHeight: Integer): Boolean; virtual; abstract;
    function UploadKind(const Name: string): string; virtual; abstract;
    function UploadImageWidth(const Name: string): Integer; virtual; abstract;
    function UploadImageHeight(const Name: string): Integer; virtual; abstract;
    function ResizeUpload(const Source, Name: string; MaxWidth, MaxHeight: Integer): Boolean; virtual; abstract;
    function ResizeUploadCropped(const Source, Name: string; MaxWidth, MaxHeight: Integer): Boolean; virtual; abstract;
    function UploadExists(const Name: string): Boolean; virtual; abstract;
    function DeleteUpload(const Name: string): Boolean; virtual; abstract;
    procedure SendFile(const Name: string); virtual; abstract;
    procedure RenewSession; virtual; abstract;
    function RateLimit(const Key: string; Max, Seconds: Integer): Boolean; virtual; abstract;
    function RateRetryAfter(const Key: string): Integer; virtual; abstract;
    procedure RateClear(const Key: string); virtual; abstract;
    procedure SetHeader(const Name, Value: string); virtual; abstract;
  end;

  { Un controller: codice compilato che riceve la richiesta PRIMA della pagina. Legge la
    richiesta e la sessione (i metodi di TPspBean), lavora, riempie gli oggetti che la pagina
    mostrerà (Bean) e dice quale pagina li mostra (View); oppure manda il visitatore altrove
    (Redirect) o risponde da sé (Write: per esempio JSON). È il «Model 2» delle JSP: servlet e
    controller dietro, pagine come viste.
    Ne nasce uno per richiesta, e muore prima che la pagina giri: ciò che serve alla pagina va
    messo negli oggetti, non nei campi del controller. }
  TPspController = class(TPspBean)
  protected
    { L'oggetto che la pagina di questa richiesta vedrà con quel nome (registrato con
      PspBeans.Add o AddShared): il controller lo riempie, la pagina lo legge. }
    function Bean(const Name: string): TPspBean;
    { La pagina che mostra il risultato. View('prodotto') è prodotto.psp nella cartella delle
      viste (opzione --views, fuori dalla radice); View('/_viste/prodotto.psp') è una pagina
      del sito, dalla radice. Senza View né Redirect la risposta è ciò che il controller ha
      scritto con Write. }
    procedure View(const Page: string);
    procedure Redirect(const URL: string);
    procedure RedirectPermanent(const URL: string);
    procedure Status(Code: Integer; const Text: string);
    { Stato 404; poi chi chiama sceglie la vista (di solito la pagina 404 del sito). }
    procedure NotFound;
    procedure ContentType(const Value: string);
    procedure Write(const S: string);
    function IsPost: Boolean;
    { Il token dei moduli della sessione (Session.CsrfToken delle pagine) e il suo controllo
      sul campo «token» del modulo inviato. }
    function CsrfToken: string;
    function CsrfValid: Boolean;
    { La richiesta è arrivata con GET (o HEAD) oppure con POST: si riscrive quella che serve;
      l'altra risponde 405. Post viene chiamata solo se il modulo porta il token giusto
      (altrimenti 403), a meno che PostNeedsToken non dica di no. }
    procedure Get; virtual;
    procedure Post; virtual;
    function PostNeedsToken: Boolean; virtual;
    procedure MethodNotAllowed;
    { Un valore per la richiesta successiva, di solito dopo un Redirect («ordine registrato»):
      resta nella sessione finché qualcuno lo legge (FlashValue qui, Flash('nome') nelle
      pagine), poi sparisce. }
    procedure Flash(const Name, Value: string);
    function FlashValue(const Name: string): string;
    { Risposta JSON: il testo si compone con TPspJson o PspJsonOf (unità pspjson). }
    procedure Json(const Text: string);
    { Posta e file caricati, come Server.SendMail e Request.FileCount… nelle pagine (stessi
      limiti e stesse regole). FileName è il nome dato dal visitatore, già ripulito. }
    function SendMail(const ToAddr, Subject, Body: string): Boolean;
    function MailEnabled: Boolean;
    { L'indirizzo pubblico del sito (--public-url), senza barra finale; '' se non è stato dato. }
    function PublicUrl: string;
    { Un segreto casuale per un collegamento che vale una volta, e l'impronta con cui conservarlo
      nella base al posto suo: come Server.RandomToken e Server.TokenHash nelle pagine. }
    function RandomToken: string;
    function TokenHash(const Token: string): string;
    function FileCount: Integer;
    function FileField(Index: Integer): string;
    function FileName(Index: Integer): string;
    function FileType(Index: Integer): string;
    function FileSize(Index: Integer): Integer;
    function SaveFile(Index: Integer; const Name: string): Boolean;
    { Il tipo vero del file dai suoi primi byte ('image/jpeg', 'image/png', 'image/gif',
      'image/webp', 'application/pdf', 'application/zip', '' se ignoto): FileType è solo ciò che
      dichiara il browser. Le misure di un'immagine (0 se non lo è). SaveImage la salva ridotta
      perché stia in MaxWidth × MaxHeight, come .jpg o .png secondo il nome; falso se il nome
      esiste o l'immagine non si legge. }
    function FileKind(Index: Integer): string;
    function FileImageWidth(Index: Integer): Integer;
    function FileImageHeight(Index: Integer): Integer;
    function SaveImage(Index: Integer; const Name: string; MaxWidth, MaxHeight: Integer): Boolean;
    { Come SaveImage, ma il risultato ha proprio la proporzione chiesta: riempie il riquadro e
      taglia al centro ciò che avanza. }
    function SaveImageCropped(Index: Integer; const Name: string; MaxWidth, MaxHeight: Integer): Boolean;
    { Un file già nella cartella degli upload: tipo e misure, e le stesse riduzioni partendo da
      lui (Source), per rifare le misure di una foto dal suo originale. }
    function UploadKind(const Name: string): string;
    function UploadImageWidth(const Name: string): Integer;
    function UploadImageHeight(const Name: string): Integer;
    function ResizeUpload(const Source, Name: string; MaxWidth, MaxHeight: Integer): Boolean;
    function ResizeUploadCropped(const Source, Name: string; MaxWidth, MaxHeight: Integer): Boolean;
    { I file già nella cartella degli upload, come Server.UploadExists, Server.DeleteUpload e
      Response.SendFile nelle pagine. Dopo SendFile la risposta è il file: niente vista. }
    function UploadExists(const Name: string): Boolean;
    function DeleteUpload(const Name: string): Boolean;
    procedure SendFile(const Name: string);
    { Un identificativo di sessione nuovo, con gli stessi valori: da chiamare all'accesso, così
      un identificativo noto a qualcun altro prima del login non vale più (Session.Regenerate). }
    procedure RenewSession;
    { Limite ai tentativi, come Server.RateLimit nelle pagine: conta un tentativo per quella
      chiave e dice se è ancora entro «Max ogni Seconds secondi». RateRetryAfter: fra quanti
      secondi riparte; RateClear: azzera (dopo un accesso riuscito). }
    function RateLimit(const Key: string; Max, Seconds: Integer): Boolean;
    function RateRetryAfter(const Key: string): Integer;
    procedure RateClear(const Key: string);
    { Un'intestazione della risposta, come Response.AddHeader nelle pagine. }
    procedure Header(const Name, Value: string);
  public
    { Chiamata se Handle solleva un'eccezione. Vero = gestita: la risposta è quella che questo
      metodo ha preparato (Status, View, Write…). Falso (così se non la si riscrive) = errore
      500 come sempre. Scritta in una classe base vale per tutti i controller del sito. }
    function OnError(E: Exception): Boolean; virtual;
    { Vero se è stata scelta una vista e la risposta non è già decisa (Redirect): a un
      intercettore dice se vale la pena preparare ciò che le viste si aspettano. }
    function HasView: Boolean;
    { Vero se il server è avviato con --dev: lì gli errori si mostrano, non si addolciscono. }
    function DevMode: Boolean;
    { Smista su Get e Post. Chi vuole fare tutto da sé la riscrive. }
    procedure Handle; virtual;
  end;

  TPspControllerClass = class of TPspController;

  { Codice attorno a ogni controller del sito: Before prima di Handle, After dopo Handle e prima
    della vista. Ha gli stessi strumenti di un controller (Bean, Redirect, Status, sessione…).
    Before che restituisce Falso ferma tutto: la risposta è quella che ha preparato (per esempio
    un Redirect alla pagina d'ingresso). After serve a riempire ciò che ogni vista si aspetta. }
  TPspInterceptor = class(TPspController)
  public
    function Before(Controller: TPspController): Boolean; virtual;
    procedure After(Controller: TPspController); virtual;
  end;

  TPspInterceptorClass = class of TPspInterceptor;

  TPspBeanRegistry = class
  private
    FItems: TList;     { le variabili }
    FClasses: TList;   { le classi, ognuna dichiarata una volta sola }
    FUsed: Boolean;
    FCtlPatterns: TStringList;
    FCtlClasses: TList;
    FInterceptors: TList;
    FInterceptorPaths: TStringList;
    function GetCount: Integer;
    function NeedClass(AClass: TPspBeanClass; Intf: PTypeInfo): TObject;
    procedure Register(const Name: string; AClass: TPspBeanClass; Intf: PTypeInfo; Shared: TPspBean);
    procedure CheckOpen(const What: string);
    function HasClass(Info: PTypeInfo): Boolean;
  public
    constructor Create;
    destructor Destroy; override;
    { Intf può essere nil: allora le pagine vedono solo le proprietà. }
    procedure Add(const Name: string; AClass: TPspBeanClass; Intf: PTypeInfo);
    { L'oggetto diventa del registro, che lo libera alla fine del programma. }
    procedure AddShared(const Name: string; Instance: TPspBean; Intf: PTypeInfo);
    { Una classe senza variabile: serve agli oggetti che altri oggetti restituiscono o ricevono
      (function Riga(I: Integer): TRiga). Va registrata prima della classe che la nomina. Nelle
      pagine il tipo ha il nome della classe: var R: TRiga. }
    procedure AddClass(AClass: TPspBeanClass; Intf: PTypeInfo);
    { Un controller per un indirizzo: '/', '/prodotto/{id}', '/{cat}/{slug}'. I parametri fra
      graffe si leggono con QueryString. Un file vero a quell'indirizzo ha la precedenza; fra i
      modelli vince il primo registrato. Il modello è controllato quando nasce il server. }
    procedure AddController(const Pattern: string; AClass: TPspControllerClass);
    function ControllerCount: Integer;
    function ControllerPattern(Index: Integer): string;
    function ControllerClass(Index: Integer): TPspControllerClass;
    { Gli intercettori girano nell'ordine di registrazione (After in ordine inverso). }
    procedure AddInterceptor(AClass: TPspInterceptorClass);
    { Solo per gli indirizzi sotto Path: '/admin' vale per /admin e per /admin/qualunque/cosa
      (non per /administrator). }
    procedure AddInterceptorFor(const Path: string; AClass: TPspInterceptorClass);
    { '' se l'intercettore vale per ogni indirizzo. }
    function InterceptorPath(Index: Integer): string;
    function InterceptorCount: Integer;
    function InterceptorClass(Index: Integer): TPspInterceptorClass;
    { Per il motore. }
    procedure Declare(Compiler: TPSPascalCompiler);
    procedure Import(Importer: TPSRuntimeClassImporter);
    function VarName(Index: Integer): string;
    { L'oggetto condiviso, oppure uno nuovo (Owned = vero: va liberato da chi lo riceve). }
    function Instance(Index: Integer; out Owned: Boolean): TObject;
    property Count: Integer read GetCount;
  end;

{ Le dichiarazioni che le pagine vedranno per questa classe, una per riga: serve a controllare
  e a documentare. Solleva un'eccezione, che nomina metodo e parametro, se qualcosa non è
  ammesso. }
function PspBeanDeclarations(AClass: TPspBeanClass; Intf: PTypeInfo): string;

{ Per il motore: la pagina in esecuzione su questo thread (nil fuori da un'esecuzione). }
procedure PspSetCurrentPage(Access: TPspPageAccess);

{ Il registro usato da tutti i motori del programma. Va riempito prima di creare il server:
  dopo, Add solleva un'eccezione. }
function PspBeans: TPspBeanRegistry;

implementation

uses
  psppassword;

type
  TMember = class
    Name: string;       { come scritto in Pascal }
    Decl: string;       { metodo: dichiarazione per l'interprete; proprietà: tipo }
    Addr: Pointer;      { metodo: indirizzo }
    Kind: TTypeKind;    { proprietà }
    Writable: Boolean;  { proprietà }
  end;

  TClassItem = class
    BeanClass: TPspBeanClass;
    Intf: PTypeInfo;
    Methods, Props: TList;
    constructor Create;
    destructor Destroy; override;
  end;

  TItem = class
    Name: string;
    Cls: TClassItem;
    Shared: TPspBean;
    destructor Destroy; override;
  end;

var
  Registry: TPspBeanRegistry;

function PspBeans: TPspBeanRegistry;
begin
  if Registry = nil then
    Registry := TPspBeanRegistry.Create;
  Result := Registry;
end;

threadvar
  CurrentPage: TPspPageAccess;

procedure PspSetCurrentPage(Access: TPspPageAccess);
begin
  CurrentPage := Access;
end;

function NeedPage: TPspPageAccess;
begin
  Result := CurrentPage;
  if Result = nil then
    raise Exception.Create('sessione, richiesta e basi di dati sono disponibili solo mentre una pagina chiama l''oggetto');
end;

{ ---------- TPspBean ---------- }

function TPspController.Bean(const Name: string): TPspBean;
var
  O: TObject;
begin
  O := NeedPage.Bean(Name);
  if not (O is TPspBean) then
    raise Exception.Create('Controller: nessun oggetto registrato con il nome ' + Name);
  Result := TPspBean(O);
end;

procedure TPspController.View(const Page: string);
begin
  NeedPage.SetView(Page);
end;

procedure TPspController.Redirect(const URL: string);
begin
  NeedPage.Redirect(URL, False);
end;

procedure TPspController.RedirectPermanent(const URL: string);
begin
  NeedPage.Redirect(URL, True);
end;

procedure TPspController.Status(Code: Integer; const Text: string);
begin
  NeedPage.SetStatus(Code, Text);
end;

procedure TPspController.NotFound;
begin
  NeedPage.SetStatus(404, 'Not Found');
end;

procedure TPspController.ContentType(const Value: string);
begin
  NeedPage.SetContentType(Value);
end;

procedure TPspController.Write(const S: string);
begin
  NeedPage.Write(S);
end;

function TPspController.IsPost: Boolean;
begin
  Result := NeedPage.ServerVariable('REQUEST_METHOD') = 'POST';
end;

function TPspController.CsrfToken: string;
begin
  Result := NeedPage.CsrfToken;
end;

function TPspController.CsrfValid: Boolean;
begin
  Result := NeedPage.CheckCsrf(NeedPage.Form('token'));
end;

function TPspInterceptor.Before(Controller: TPspController): Boolean;
begin
  Result := True;
end;

procedure TPspInterceptor.After(Controller: TPspController);
begin
end;

procedure TPspBeanRegistry.AddInterceptor(AClass: TPspInterceptorClass);
begin
  if AClass = nil then
    raise Exception.Create('PspBeans.AddInterceptor: manca la classe');
  FInterceptors.Add(AClass);
  FInterceptorPaths.Add('');
end;

procedure TPspBeanRegistry.AddInterceptorFor(const Path: string; AClass: TPspInterceptorClass);
begin
  if (Length(Path) < 2) or (Path[1] <> '/') or (Path[Length(Path)] = '/') then
    raise Exception.Create('PspBeans.AddInterceptorFor: l''indirizzo comincia con / e non finisce con /: ' + Path);
  AddInterceptor(AClass);
  FInterceptorPaths[FInterceptorPaths.Count - 1] := Path;
end;

function TPspBeanRegistry.InterceptorPath(Index: Integer): string;
begin
  Result := FInterceptorPaths[Index];
end;

function TPspBeanRegistry.InterceptorCount: Integer;
begin
  Result := FInterceptors.Count;
end;

function TPspBeanRegistry.InterceptorClass(Index: Integer): TPspInterceptorClass;
begin
  Result := TPspInterceptorClass(FInterceptors[Index]);
end;

function TPspController.DevMode: Boolean;
begin
  Result := NeedPage.DevMode;
end;

function TPspController.HasView: Boolean;
begin
  Result := NeedPage.HasView;
end;

function TPspController.OnError(E: Exception): Boolean;
begin
  Result := False;
end;

procedure TPspController.Flash(const Name, Value: string);
begin
  NeedPage.FlashSet(Name, Value);
end;

function TPspController.FlashValue(const Name: string): string;
begin
  Result := NeedPage.FlashGet(Name);
end;

procedure TPspController.Json(const Text: string);
begin
  ContentType('application/json; charset=utf-8');
  Write(Text);
end;

function TPspController.SendMail(const ToAddr, Subject, Body: string): Boolean;
begin
  Result := NeedPage.SendMail(ToAddr, Subject, Body);
end;

function TPspController.RandomToken: string;
begin
  Result := PspRandomToken;
end;

function TPspController.TokenHash(const Token: string): string;
begin
  Result := PspTokenHash(Token);
end;

function TPspController.PublicUrl: string;
begin
  Result := NeedPage.PublicUrl;
end;

function TPspController.MailEnabled: Boolean;
begin
  Result := NeedPage.MailEnabled;
end;

function TPspController.FileCount: Integer;
begin
  Result := NeedPage.FileCount;
end;

function TPspController.FileField(Index: Integer): string;
begin
  Result := NeedPage.FileField(Index);
end;

function TPspController.FileName(Index: Integer): string;
begin
  Result := NeedPage.FileName(Index);
end;

function TPspController.FileType(Index: Integer): string;
begin
  Result := NeedPage.FileType(Index);
end;

function TPspController.FileSize(Index: Integer): Integer;
begin
  Result := NeedPage.FileSize(Index);
end;

function TPspController.FileKind(Index: Integer): string;
begin
  Result := NeedPage.FileKind(Index);
end;

function TPspController.FileImageWidth(Index: Integer): Integer;
begin
  Result := NeedPage.FileImageWidth(Index);
end;

function TPspController.FileImageHeight(Index: Integer): Integer;
begin
  Result := NeedPage.FileImageHeight(Index);
end;

function TPspController.SaveImageCropped(Index: Integer; const Name: string; MaxWidth, MaxHeight: Integer): Boolean;
begin
  Result := NeedPage.SaveImageCropped(Index, Name, MaxWidth, MaxHeight);
end;

function TPspController.UploadKind(const Name: string): string;
begin
  Result := NeedPage.UploadKind(Name);
end;

function TPspController.UploadImageWidth(const Name: string): Integer;
begin
  Result := NeedPage.UploadImageWidth(Name);
end;

function TPspController.UploadImageHeight(const Name: string): Integer;
begin
  Result := NeedPage.UploadImageHeight(Name);
end;

function TPspController.ResizeUpload(const Source, Name: string; MaxWidth, MaxHeight: Integer): Boolean;
begin
  Result := NeedPage.ResizeUpload(Source, Name, MaxWidth, MaxHeight);
end;

function TPspController.ResizeUploadCropped(const Source, Name: string; MaxWidth, MaxHeight: Integer): Boolean;
begin
  Result := NeedPage.ResizeUploadCropped(Source, Name, MaxWidth, MaxHeight);
end;

function TPspController.SaveImage(Index: Integer; const Name: string; MaxWidth, MaxHeight: Integer): Boolean;
begin
  Result := NeedPage.SaveImage(Index, Name, MaxWidth, MaxHeight);
end;

function TPspController.SaveFile(Index: Integer; const Name: string): Boolean;
begin
  Result := NeedPage.SaveFile(Index, Name);
end;

function TPspController.UploadExists(const Name: string): Boolean;
begin
  Result := NeedPage.UploadExists(Name);
end;

function TPspController.DeleteUpload(const Name: string): Boolean;
begin
  Result := NeedPage.DeleteUpload(Name);
end;

procedure TPspController.SendFile(const Name: string);
begin
  NeedPage.SendFile(Name);
end;

function TPspController.RateLimit(const Key: string; Max, Seconds: Integer): Boolean;
begin
  Result := NeedPage.RateLimit(Key, Max, Seconds);
end;

function TPspController.RateRetryAfter(const Key: string): Integer;
begin
  Result := NeedPage.RateRetryAfter(Key);
end;

procedure TPspController.RateClear(const Key: string);
begin
  NeedPage.RateClear(Key);
end;

procedure TPspController.Header(const Name, Value: string);
begin
  NeedPage.SetHeader(Name, Value);
end;

procedure TPspController.RenewSession;
begin
  NeedPage.RenewSession;
end;

procedure TPspController.MethodNotAllowed;
begin
  Status(405, 'Method Not Allowed');
  ContentType('text/plain; charset=utf-8');
  Write('Metodo non ammesso per questo indirizzo.');
end;

procedure TPspController.Get;
begin
  MethodNotAllowed;
end;

procedure TPspController.Post;
begin
  MethodNotAllowed;
end;

function TPspController.PostNeedsToken: Boolean;
begin
  Result := True;
end;

procedure TPspController.Handle;
var
  M: string;
begin
  M := NeedPage.ServerVariable('REQUEST_METHOD');
  if (M = 'GET') or (M = 'HEAD') then
    Get
  else if M = 'POST' then
  begin
    if PostNeedsToken and not CsrfValid then
    begin
      Status(403, 'Forbidden');
      ContentType('text/plain; charset=utf-8');
      Write('Modulo scaduto o non valido: torna indietro e ricarica la pagina.');
    end
    else
      Post;
  end
  else
    MethodNotAllowed;
end;

function TPspBean.QueryString(const Name: string): string;
begin
  Result := NeedPage.QueryString(Name);
end;

function TPspBean.Form(const Name: string): string;
begin
  Result := NeedPage.Form(Name);
end;

function TPspBean.Cookie(const Name: string): string;
begin
  Result := NeedPage.Cookie(Name);
end;

function TPspBean.ServerVariable(const Name: string): string;
begin
  Result := NeedPage.ServerVariable(Name);
end;

function TPspBean.Db: TPspDbSession;
begin
  Result := NeedPage.BeanDb;
end;

function TPspBean.GetSession(const Name: string): Variant;
begin
  Result := NeedPage.SessionGet(Name);
end;

procedure TPspBean.SetSession(const Name: string; const Value: Variant);
begin
  NeedPage.SessionSet(Name, Value);
end;

function TPspBean.GetApplication(const Name: string): Variant;
begin
  Result := NeedPage.ApplicationGet(Name);
end;

procedure TPspBean.SetApplication(const Name: string; const Value: Variant);
begin
  NeedPage.ApplicationSet(Name, Value);
end;

constructor TPspBean.Create;
begin
  inherited Create;
end;

function TPspBean.QueryInterface({$ifdef FPC_HAS_CONSTREF}constref{$else}const{$endif} IID: TGUID; out Obj): HResult; {$ifdef windows}stdcall{$else}cdecl{$endif};
begin
  if GetInterface(IID, Obj) then
    Result := S_OK
  else
    Result := E_NOINTERFACE;
end;

function TPspBean._AddRef: LongInt; {$ifdef windows}stdcall{$else}cdecl{$endif};
begin
  Result := -1;
end;

function TPspBean._Release: LongInt; {$ifdef windows}stdcall{$else}cdecl{$endif};
begin
  Result := -1;
end;

{ ---------- dall'RTTI alle dichiarazioni ---------- }

function ScriptType(T: PTypeInfo; const Where: string): string;
begin
  Result := '';
  case T^.Kind of
    tkInteger:
      case GetTypeData(T)^.OrdType of
        otSByte: Result := 'ShortInt';
        otUByte: Result := 'Byte';
        otSWord: Result := 'SmallInt';
        otUWord: Result := 'Word';
        otSLong: Result := 'Integer';
        otULong: Result := 'Cardinal';
      end;
    tkInt64: Result := 'Int64';
    tkBool:
      if GetTypeData(T)^.OrdType = otUByte then
        Result := 'Boolean';
    tkAString: Result := 'string';
    tkVariant: Result := 'Variant';
    tkClass:
      if PspBeans.HasClass(T) then
        Result := T^.Name
      else
        raise Exception.Create(Where + ': la classe ' + T^.Name +
          ' non è registrata; registrala prima con PspBeans.AddClass');
    tkFloat:
      if GetTypeData(T)^.FloatType = ftDouble then
        Result := 'Double'
      else
        raise Exception.Create(Where + ': i numeri reali devono essere Double (con ' + T^.Name +
          ' l''interprete passa valori sbagliati)');
  end;
  if Result = '' then
    raise Exception.Create(Where + ': tipo non ammesso (' + T^.Name +
      '); ammessi interi, Int64, Boolean, string, Double, Variant');
end;

procedure CollectMethods(AClass: TPspBeanClass; Intf: PTypeInfo; Into: TList);
var
  Table: PIntfMethodTable;
  M: PIntfMethodEntry;
  P: PVmtMethodParam;
  I, J, K: Integer;
  S, Sep, Where: string;
  Item: TMember;
  Parent: PPTypeInfo;
begin
  while Intf <> nil do
  begin
    if not (Intf^.Kind in [tkInterface, tkInterfaceRaw]) then
      raise Exception.Create(Intf^.Name + ': non è un''interfaccia');
    if Intf^.Kind = tkInterface then
    begin
      Table := PInterfaceData(GetTypeData(Intf))^.MethodTable;
      Parent := PInterfaceData(GetTypeData(Intf))^.Parent;
    end
    else
    begin
      Table := PInterfaceRawData(GetTypeData(Intf))^.MethodTable;
      Parent := PInterfaceRawData(GetTypeData(Intf))^.Parent;
    end;
    { IUnknown e le interfacce senza $M+ non descrivono i loro metodi: lì ci si ferma }
    if Table^.RTTICount = $FFFF then
    begin
      if Into.Count = 0 then
        raise Exception.Create(Intf^.Name + ': l''interfaccia non descrive i suoi metodi; va dichiarata dopo {$M+}');
      Break;
    end;
    for I := 0 to Table^.Count - 1 do
    begin
      M := Table^.Method[I];
      Where := AClass.ClassName + '.' + M^.Name;
      if M^.CC <> ccReg then
        raise Exception.Create(Where + ': convenzione di chiamata diversa da register');
      for K := 0 to Into.Count - 1 do
        if SameText(TMember(Into[K]).Name, M^.Name) then
          raise Exception.Create(Where + ': due metodi con lo stesso nome (gli overload non sono ammessi)');
      S := '';
      Sep := '';
      for J := 0 to M^.ParamCount - 1 do
      begin
        P := M^.Param[J];
        if [pfSelf, pfHidden, pfResult] * P^.Flags <> [] then
          Continue;
        if pfArray in P^.Flags then
          raise Exception.Create(Where + '(' + P^.Name + '): gli array non sono ammessi');
        S := S + Sep;
        if [pfVar, pfOut] * P^.Flags <> [] then
          S := S + 'var '
        else if pfConst in P^.Flags then
          S := S + 'const ';
        S := S + P^.Name + ': ' + ScriptType(P^.ParamType^, Where + '(' + P^.Name + ')');
        Sep := '; ';
      end;
      if S <> '' then
        S := '(' + S + ')';
      if M^.ResultType <> nil then
        S := 'function ' + M^.Name + S + ': ' + ScriptType(M^.ResultType^, Where)
      else
        S := 'procedure ' + M^.Name + S;
      Item := TMember.Create;
      Into.Add(Item);
      Item.Name := M^.Name;
      Item.Decl := S;
      Item.Addr := AClass.MethodAddress(M^.Name);
      if Item.Addr = nil then
        raise Exception.Create(Where + ': nella classe il metodo dev''essere nella sezione published');
    end;
    if Parent = nil then
      Break;
    Intf := Parent^;
  end;
end;

procedure CollectProps(AClass: TPspBeanClass; Into: TList);
var
  Props: PPropList;
  I, N: Integer;
  Item: TMember;
begin
  N := GetPropList(PTypeInfo(AClass.ClassInfo), Props);
  try
    for I := 0 to N - 1 do
    begin
      Item := TMember.Create;
      Into.Add(Item);
      Item.Name := Props^[I]^.Name;
      Item.Decl := ScriptType(Props^[I]^.PropType, AClass.ClassName + '.' + Props^[I]^.Name);
      Item.Kind := Props^[I]^.PropType^.Kind;
      { l'interprete legge e scrive da sé le proprietà published, ma non quelle Int64 (copia di
        Lazarus) né Variant (nessuna delle due): verificato, esperimento 05 }
      if Item.Kind in [tkInt64, tkVariant, tkClass] then
        raise Exception.Create(AClass.ClassName + '.' + Item.Name +
          ': una proprietà non può essere Int64, Variant né un oggetto; usa un metodo');
      Item.Writable := Props^[I]^.SetProc <> nil;
      if Props^[I]^.GetProc = nil then
        raise Exception.Create(AClass.ClassName + '.' + Item.Name + ': una proprietà di sola scrittura non è ammessa');
    end;
  finally
    if N > 0 then
      FreeMem(Props);
  end;
end;

function PspBeanDeclarations(AClass: TPspBeanClass; Intf: PTypeInfo): string;
var
  Item: TClassItem;
  I: Integer;
begin
  Result := '';
  Item := TClassItem.Create;
  try
    CollectMethods(AClass, Intf, Item.Methods);
    CollectProps(AClass, Item.Props);
    for I := 0 to Item.Methods.Count - 1 do
      Result := Result + TMember(Item.Methods[I]).Decl + LineEnding;
    for I := 0 to Item.Props.Count - 1 do
    begin
      Result := Result + 'property ' + TMember(Item.Props[I]).Name + ': ' + TMember(Item.Props[I]).Decl;
      if not TMember(Item.Props[I]).Writable then
        Result := Result + ' (sola lettura)';
      Result := Result + LineEnding;
    end;
  finally
    Item.Free;
  end;
end;

{ ---------- TClassItem, TItem ---------- }

constructor TClassItem.Create;
begin
  Methods := TList.Create;
  Props := TList.Create;
end;

destructor TClassItem.Destroy;
var
  I: Integer;
begin
  for I := 0 to Methods.Count - 1 do
    TObject(Methods[I]).Free;
  for I := 0 to Props.Count - 1 do
    TObject(Props[I]).Free;
  Methods.Free;
  Props.Free;
  inherited;
end;

destructor TItem.Destroy;
begin
  Shared.Free;
  inherited;
end;

{ ---------- TPspBeanRegistry ---------- }

constructor TPspBeanRegistry.Create;
begin
  FItems := TList.Create;
  FClasses := TList.Create;
  FCtlPatterns := TStringList.Create;
  FCtlClasses := TList.Create;
  FInterceptors := TList.Create;
  FInterceptorPaths := TStringList.Create;
end;

destructor TPspBeanRegistry.Destroy;
var
  I: Integer;
begin
  { prima gli oggetti condivisi, poi le descrizioni delle classi }
  for I := 0 to FItems.Count - 1 do
    TObject(FItems[I]).Free;
  for I := 0 to FClasses.Count - 1 do
    TObject(FClasses[I]).Free;
  FItems.Free;
  FClasses.Free;
  FCtlPatterns.Free;
  FCtlClasses.Free;
  FInterceptors.Free;
  FInterceptorPaths.Free;
  inherited;
end;

function TPspBeanRegistry.GetCount: Integer;
begin
  Result := FItems.Count;
end;

function TPspBeanRegistry.HasClass(Info: PTypeInfo): Boolean;
var
  I: Integer;
begin
  Result := True;
  for I := 0 to FClasses.Count - 1 do
    if TClassItem(FClasses[I]).BeanClass.ClassInfo = Pointer(Info) then
      Exit;
  Result := False;
end;

procedure TPspBeanRegistry.CheckOpen(const What: string);
begin
  if FUsed then
    raise Exception.Create('PspBeans: ' + What + ' va registrato prima di creare il server');
end;

function TPspBeanRegistry.NeedClass(AClass: TPspBeanClass; Intf: PTypeInfo): TObject;
const
  Reserved: array[0..5] of string = ('TPspRequest', 'TPspResponse', 'TPspServer', 'TPspSession',
    'TPspApplication', 'TPspDB');
var
  Item: TClassItem;
  I: Integer;
begin
  for I := 0 to FClasses.Count - 1 do
  begin
    Item := TClassItem(FClasses[I]);
    if Item.BeanClass = AClass then
    begin
      if Item.Intf <> Intf then
        raise Exception.Create('PspBeans: ' + AClass.ClassName + ' è già registrata con un''altra interfaccia');
      Exit(Item);
    end;
    if SameText(Item.BeanClass.ClassName, AClass.ClassName) then
      raise Exception.Create('PspBeans: due classi diverse si chiamano ' + AClass.ClassName);
  end;
  for I := 0 to High(Reserved) do
    if SameText(Reserved[I], AClass.ClassName) then
      raise Exception.Create('PspBeans: il nome ' + AClass.ClassName + ' è già di una classe delle pagine');
  Item := TClassItem.Create;
  Item.BeanClass := AClass;
  Item.Intf := Intf;
  { in elenco prima di leggerne i metodi: un metodo può restituire un oggetto della sua classe }
  FClasses.Add(Item);
  try
    CollectMethods(AClass, Intf, Item.Methods);
    CollectProps(AClass, Item.Props);
  except
    FClasses.Remove(Item);
    Item.Free;
    raise;
  end;
  Result := Item;
end;

procedure TPspBeanRegistry.Register(const Name: string; AClass: TPspBeanClass; Intf: PTypeInfo; Shared: TPspBean);
const
  Reserved: array[0..7] of string = ('request', 'response', 'server', 'session', 'application', 'db', 'write', 'result');
var
  Item: TItem;
  I: Integer;
begin
  CheckOpen(Name);
  if (Name = '') or not (Name[1] in ['A'..'Z', 'a'..'z']) or (Length(Name) > 40) then
    raise Exception.Create('PspBeans: nome non valido: ' + Name);
  for I := 1 to Length(Name) do
    if not (Name[I] in ['A'..'Z', 'a'..'z', '0'..'9', '_']) then
      raise Exception.Create('PspBeans: nome non valido: ' + Name);
  for I := 0 to High(Reserved) do
    if SameText(Reserved[I], Name) then
      raise Exception.Create('PspBeans: il nome ' + Name + ' è già di un oggetto delle pagine');
  for I := 0 to FItems.Count - 1 do
    if SameText(TItem(FItems[I]).Name, Name) then
      raise Exception.Create('PspBeans: ' + Name + ' registrato due volte');
  Item := TItem.Create;
  try
    Item.Name := Name;
    Item.Cls := TClassItem(NeedClass(AClass, Intf));
  except
    Item.Free;
    raise;
  end;
  Item.Shared := Shared;
  FItems.Add(Item);
end;

procedure TPspBeanRegistry.Add(const Name: string; AClass: TPspBeanClass; Intf: PTypeInfo);
begin
  Register(Name, AClass, Intf, nil);
end;

procedure TPspBeanRegistry.AddShared(const Name: string; Instance: TPspBean; Intf: PTypeInfo);
begin
  if Instance = nil then
    raise Exception.Create('PspBeans: ' + Name + ': oggetto mancante');
  try
    Register(Name, TPspBeanClass(Instance.ClassType), Intf, Instance);
  except
    { l'oggetto è già del registro: se la registrazione fallisce non resta a nessuno }
    Instance.Free;
    raise;
  end;
end;

procedure TPspBeanRegistry.AddClass(AClass: TPspBeanClass; Intf: PTypeInfo);
begin
  CheckOpen(AClass.ClassName);
  NeedClass(AClass, Intf);
end;

procedure TPspBeanRegistry.Declare(Compiler: TPSPascalCompiler);
var
  I, J: Integer;
  Item: TClassItem;
  C: array of TPSCompileTimeClass;
  Mode: TPSPropType;
begin
  { prima tutti i tipi, poi i membri: un metodo può nominare una classe registrata dopo }
  SetLength(C, FClasses.Count);
  for I := 0 to FClasses.Count - 1 do
    C[I] := Compiler.AddClassN(nil, tbtString(TClassItem(FClasses[I]).BeanClass.ClassName));
  for I := 0 to FClasses.Count - 1 do
  begin
    Item := TClassItem(FClasses[I]);
    for J := 0 to Item.Methods.Count - 1 do
      C[I].RegisterMethod(tbtString(TMember(Item.Methods[J]).Decl));
    for J := 0 to Item.Props.Count - 1 do
    begin
      if TMember(Item.Props[J]).Writable then
        Mode := iptRW
      else
        Mode := iptR;
      C[I].RegisterProperty(tbtString(TMember(Item.Props[J]).Name), tbtString(TMember(Item.Props[J]).Decl), Mode);
    end;
  end;
  for I := 0 to FItems.Count - 1 do
    Compiler.AddUsedVariableN(tbtString(TItem(FItems[I]).Name), tbtString(TItem(FItems[I]).Cls.BeanClass.ClassName));
end;

procedure TPspBeanRegistry.Import(Importer: TPSRuntimeClassImporter);
var
  I, J: Integer;
  Item: TClassItem;
  C: TPSRuntimeClass;
begin
  FUsed := True;
  for I := 0 to FClasses.Count - 1 do
  begin
    Item := TClassItem(FClasses[I]);
    C := Importer.Add2(Item.BeanClass, tbtString(UpperCase(Item.BeanClass.ClassName)));
    for J := 0 to Item.Methods.Count - 1 do
      C.RegisterMethod(TMember(Item.Methods[J]).Addr, tbtString(UpperCase(TMember(Item.Methods[J]).Name)));
    { le proprietà published non si registrano: l'interprete le cerca da sé nelle informazioni
      di tipo della classe. La via con le funzioni d'appoggio che ricevono il nome
      (RegisterPropertyHelperName) non è usabile: nella copia di Lazarus la scrittura passa il
      valore per riferimento, in quella di RemObjects per valore (verificato, esperimento 05). }
  end;
end;

function TPspBeanRegistry.VarName(Index: Integer): string;
begin
  Result := UpperCase(TItem(FItems[Index]).Name);
end;

procedure TPspBeanRegistry.AddController(const Pattern: string; AClass: TPspControllerClass);
begin
  CheckOpen('un controller');
  if AClass = nil then
    raise Exception.Create('PspBeans.AddController: classe mancante per ' + Pattern);
  if FCtlPatterns.IndexOf(Pattern) >= 0 then
    raise Exception.Create('PspBeans.AddController: indirizzo già registrato: ' + Pattern);
  FCtlPatterns.Add(Pattern);
  FCtlClasses.Add(AClass);
end;

function TPspBeanRegistry.ControllerCount: Integer;
begin
  Result := FCtlPatterns.Count;
end;

function TPspBeanRegistry.ControllerPattern(Index: Integer): string;
begin
  Result := FCtlPatterns[Index];
end;

function TPspBeanRegistry.ControllerClass(Index: Integer): TPspControllerClass;
begin
  Result := TPspControllerClass(FCtlClasses[Index]);
end;

function TPspBeanRegistry.Instance(Index: Integer; out Owned: Boolean): TObject;
begin
  Result := TItem(FItems[Index]).Shared;
  Owned := Result = nil;
  if Owned then
    Result := TItem(FItems[Index]).Cls.BeanClass.Create;
end;

finalization
  Registry.Free;
end.
