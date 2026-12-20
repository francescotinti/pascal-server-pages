{ Oggetti del sito nelle pagine, per la versione Blaise: classi scritte in Blaise dentro il
  programma server, che le pagine usano come variabili già pronte (doc/OGGETTI.md).

  Nella versione per Free Pascal il server ricava metodi e proprietà di una classe dalle sue
  informazioni di tipo. Blaise conserva solo nome e indirizzo dei metodi published, senza
  parametri né proprietà: qui il collegamento lo scrive un generatore (pspbeangen.pas, programma
  tools/pspbeans.pas) leggendo la sezione published delle classi, e lo consegna a questa unità
  come una TPspBeanClass per classe. Chi scrive il sito registra per nome:

      PspBeans.AddClass('TRiga');
      PspBeans.Add('Carrello', 'TCarrello');
      PspBeans.AddShared('Listino', 'TListino', IlListino);

  Niente variabili per fibra in Blaise: un oggetto condiviso (AddShared) non vede la pagina che
  lo chiama (GetSession, Form e gli altri lì sollevano un'eccezione), uno «per pagina» sì. }
unit pspbean;

interface

uses
  SysUtils, StrUtils, Generics.Collections, DateUtils, pspscript, pspdate, pspdb, psppassword, psputil;

type
  TPspBean = class;

  { Ciò che un oggetto vede della pagina che lo sta chiamando. Lo realizza il motore. }
  TPspBeanContext = class
  public
    function GetSession(const Name: string): TPspValue; virtual; abstract;
    procedure SetSession(const Name: string; const Value: TPspValue); virtual; abstract;
    function GetApplication(const Name: string): TPspValue; virtual; abstract;
    procedure SetApplication(const Name: string; const Value: TPspValue); virtual; abstract;
    function QueryString(const Name: string): string; virtual; abstract;
    function Form(const Name: string): string; virtual; abstract;
    function Cookie(const Name: string): string; virtual; abstract;
    function ServerVariable(const Name: string): string; virtual; abstract;
    { Una sessione dati a parte da quella della pagina, comune agli oggetti della stessa esecuzione. }
    function Db: TPspDbSession; virtual; abstract;
    { ---- per i controller ---- }
    function Bean(const Name: string): TPspBean; virtual; abstract;
    procedure SetView(const Page: string); virtual; abstract;
    procedure Redirect(const Url: string; Permanent: Boolean); virtual; abstract;
    procedure SetStatus(Code: Int; const Text: string); virtual; abstract;
    procedure SetContentType(const Value: string); virtual; abstract;
    procedure Emit(const Text: string); virtual; abstract;
    function CsrfToken: string; virtual; abstract;
    function CheckCsrf(const Value: string): Boolean; virtual; abstract;
    function FlashGet(const Name: string): string; virtual; abstract;
    procedure FlashSet(const Name, Value: string); virtual; abstract;
    function HasView: Boolean; virtual; abstract;
    function DevMode: Boolean; virtual; abstract;
    function SendMail(const Recipient, Subject, Body: string): Boolean; virtual; abstract;
    function MailEnabled: Boolean; virtual; abstract;
    function PublicUrl: string; virtual; abstract;
    function FileCount: Int; virtual; abstract;
    function FileField(Index: Int): string; virtual; abstract;
    function FileName(Index: Int): string; virtual; abstract;
    function FileType(Index: Int): string; virtual; abstract;
    function FileSize(Index: Int): Int; virtual; abstract;
    function SaveFile(Index: Int; const Name: string): Boolean; virtual; abstract;
    function FileKind(Index: Int): string; virtual; abstract;
    function FileImageWidth(Index: Int): Int; virtual; abstract;
    function FileImageHeight(Index: Int): Int; virtual; abstract;
    function SaveImage(Index: Int; const Name: string; MaxWidth, MaxHeight: Int; Crop: Boolean): Boolean; virtual; abstract;
    function UploadKind(const Name: string): string; virtual; abstract;
    function UploadImageWidth(const Name: string): Int; virtual; abstract;
    function UploadImageHeight(const Name: string): Int; virtual; abstract;
    function ResizeUpload(const Source, Name: string; MaxWidth, MaxHeight: Int; Crop: Boolean): Boolean; virtual; abstract;
    function UploadExists(const Name: string): Boolean; virtual; abstract;
    function DeleteUpload(const Name: string): Boolean; virtual; abstract;
    procedure SendFile(const Name: string); virtual; abstract;
    procedure RenewSession; virtual; abstract;
    function RateLimit(const Key: string; Max, Seconds: Int): Boolean; virtual; abstract;
    function RateRetryAfter(const Key: string): Int; virtual; abstract;
    procedure RateClear(const Key: string); virtual; abstract;
    procedure SetHeader(const Name, Value: string); virtual; abstract;
    { ---- per il dispatcher (pspdispatch) ---- }
    { Vero se la risposta è già decisa (Redirect, SendFile): il controller non va più chiamato. }
    function IsEnded: Boolean; virtual; abstract;
    { Un intercettore ha detto di no: la risposta è quella che ha preparato, senza vista. }
    procedure EndNow; virtual; abstract;
    { Il nome con cui gli errori di questa richiesta indicano il controller. }
    procedure SetHandlerName(const Name: string); virtual; abstract;
    { Come QueryString e Form, ma senza distinguere maiuscole e minuscole nel nome: il primo che
      corrisponde. Servono agli argomenti delle azioni, che portano nomi Pascal. }
    function QueryStringAnyCase(const Name: string): string; virtual; abstract;
    function FormAnyCase(const Name: string): string; virtual; abstract;
  end;

  { La classe da cui derivano gli oggetti del sito. I metodi qui sotto sono ciò che l'oggetto può
    chiedere alla pagina dentro un suo metodo chiamato da lei. }
  TPspBean = class
  private
    [Unretained] FContext: TPspBeanContext;
    function NeedContext: TPspBeanContext;
  protected
    function GetSession(const Name: string): TPspValue;
    { il valore di sessione come testo ('' se non c'è) }
    function SessionText(const Name: string): string;
    procedure SetSession(const Name: string; const Value: TPspValue);
    function GetApplication(const Name: string): TPspValue;
    procedure SetApplication(const Name: string; const Value: TPspValue);
    function QueryString(const Name: string): string;
    function Form(const Name: string): string;
    function Cookie(const Name: string): string;
    function ServerVariable(const Name: string): string;
    function Db: TPspDbSession;
  public
    constructor Create; virtual;
    { Per il motore e per il codice generato: la pagina di chi chiama; nil fuori da una pagina. }
    property Context: TPspBeanContext read FContext write FContext;
  end;

  { Ciò che la pagina tiene in mano: l'oggetto del sito con il collegamento ai suoi membri. Una
    sottoclasse per classe, scritta dal generatore. }
  TPspBeanObject = class(TPspHostObject)
  public
    Bean: TPspBean;
    { il nome della classe Pascal, per i messaggi e per i tipi delle variabili delle pagine }
    TypeName: string;
    { due variabili delle pagine sono uguali se tengono lo stesso oggetto del sito }
    function Identity: TObject; override;
  end;

  TPspController = class;

  { Un argomento di un'azione c'è nella richiesta ma non ha la forma del suo tipo: 400. }
  EPspBadArgument = class(Exception);

  { Le azioni di una classe di controller: i suoi metodi published, chiamati per nome. Una
    sottoclasse per classe, scritta dal generatore (solo su Blaise). }
  TPspActionSet = class
  public
    function TypeName: string; virtual; abstract;
    function NewController: TPspController; virtual; abstract;
    { il nome dell'azione, qui e in Call, è in minuscolo }
    function HasAction(const Action: string): Boolean; virtual; abstract;
    procedure Call(Controller: TPspController; const Action: string); virtual; abstract;
  end;

  { Un controller: codice compilato che riceve la richiesta PRIMA della pagina. Legge la
    richiesta e la sessione (i metodi di TPspBean), lavora, riempie gli oggetti che la pagina
    mostrerà (Bean) e dice quale pagina li mostra (View); oppure manda il visitatore altrove
    (Redirect) o risponde da sé (Write: per esempio JSON).
    Ne nasce uno per richiesta, e finisce prima che la pagina giri: ciò che serve alla pagina va
    messo negli oggetti, non nei campi del controller. Stessi membri della versione per Free
    Pascal (doc/OGGETTI.md). }
  TPspController = class(TPspBean)
  private
    { l'azione di questa richiesta, se l'indirizzo è registrato con AddAction }
    FActions: TPspActionSet;
    FAction, FPattern: string;
  protected
    { Un argomento dell'azione non ha la forma del suo tipo (un numero che non è un numero):
      l'azione non viene chiamata. Di suo risponde 400 con una riga di testo; chi vuole la pagina
      del sito la riscrive. Detail nomina il parametro, non ripete il valore. }
    procedure BadRequest(const Detail: string); virtual;
    { L'oggetto che la pagina di questa richiesta vedrà con quel nome (PspBeans.Add o AddShared). }
    function Bean(const Name: string): TPspBean;
    { View('prodotto') è prodotto.psp nella cartella delle viste (--views, fuori dalla radice);
      View('/_viste/prodotto.psp') è una pagina del sito, dalla radice. }
    procedure View(const Page: string);
    procedure Redirect(const Url: string);
    procedure RedirectPermanent(const Url: string);
    procedure Status(Code: Int; const Text: string);
    procedure NotFound;
    procedure ContentType(const Value: string);
    procedure Write(const Text: string);
    function IsPost: Boolean;
    function CsrfToken: string;
    function CsrfValid: Boolean;
    { GET (o HEAD) oppure POST: si riscrive quella che serve; l'altra risponde 405. Post viene
      chiamata solo se il modulo porta il token giusto (altrimenti 403), a meno che
      PostNeedsToken non dica di no. }
    procedure Get; virtual;
    procedure Post; virtual;
    function PostNeedsToken: Boolean; virtual;
    procedure MethodNotAllowed;
    procedure Flash(const Name, Value: string);
    function FlashValue(const Name: string): string;
    procedure Json(const Text: string);
    function SendMail(const Recipient, Subject, Body: string): Boolean;
    function MailEnabled: Boolean;
    function PublicUrl: string;
    function RandomToken: string;
    function TokenHash(const Token: string): string;
    function FileCount: Int;
    function FileField(Index: Int): string;
    function FileName(Index: Int): string;
    function FileType(Index: Int): string;
    function FileSize(Index: Int): Int;
    function SaveFile(Index: Int; const Name: string): Boolean;
    function FileKind(Index: Int): string;
    function FileImageWidth(Index: Int): Int;
    function FileImageHeight(Index: Int): Int;
    function SaveImage(Index: Int; const Name: string; MaxWidth, MaxHeight: Int): Boolean;
    function SaveImageCropped(Index: Int; const Name: string; MaxWidth, MaxHeight: Int): Boolean;
    function UploadKind(const Name: string): string;
    function UploadImageWidth(const Name: string): Int;
    function UploadImageHeight(const Name: string): Int;
    function ResizeUpload(const Source, Name: string; MaxWidth, MaxHeight: Int): Boolean;
    function ResizeUploadCropped(const Source, Name: string; MaxWidth, MaxHeight: Int): Boolean;
    function UploadExists(const Name: string): Boolean;
    function DeleteUpload(const Name: string): Boolean;
    procedure SendFile(const Name: string);
    procedure RenewSession;
    function RateLimit(const Key: string; Max, Seconds: Int): Boolean;
    function RateRetryAfter(const Key: string): Int;
    procedure RateClear(const Key: string);
    procedure Header(const Name, Value: string);
  public
    { Chiamata se Handle solleva un'eccezione. Vero = gestita: la risposta è quella che questo
      metodo ha preparato. Falso (così se non la si riscrive) = errore 500 come sempre. }
    function OnError(E: Exception): Boolean; virtual;
    function HasView: Boolean;
    function DevMode: Boolean;
    { Smista su Get e Post; se l'indirizzo è registrato con AddAction chiama quell'azione (per un
      metodo che non è GET o HEAD solo col token giusto, come Post). Chi vuole fare tutto da sé la
      riscrive; chi vuole solo un controllo prima (un ruolo) lo fa e poi chiama inherited Handle(). }
    procedure Handle; virtual;
    { Per il dispatcher: l'azione che Handle chiamerà. }
    procedure BindAction(Actions: TPspActionSet; const Action, Pattern: string);
    { Il testo che la richiesta dà per un parametro dell'azione: dall'indirizzo se il modello ha
      quel nome fra graffe, altrimenti dal modulo, altrimenti da dopo il «?»; '' se non c'è. Nel
      nome maiuscole e minuscole non contano (PrezzoCent legge prezzocent, PrezzoCent, PREZZOCENT). }
    function Argument(const Name: string): string;
    { Il nome dell'azione di questa richiesta, com'è registrato; '' se non ce n'è. }
    function ActionName: string;
  end;

  TPspControllerClass = class of TPspController;

  { Codice attorno a ogni controller del sito: Before prima di Handle, After dopo Handle e prima
    della vista. Before che restituisce Falso ferma tutto: la risposta è quella che ha preparato. }
  TPspInterceptor = class(TPspController)
  public
    function Before(Controller: TPspController): Boolean; virtual;
    procedure After(Controller: TPspController); virtual;
  end;

  TPspInterceptorClass = class of TPspInterceptor;

  { I dati di una richiesta come oggetto: la base delle classi che un'azione può avere come
    argomento (solo su Blaise). Derivare da qui è dichiarare che ogni proprietà published
    scrivibile può essere decisa da chi invia la richiesta, anche se il modulo non la mostra:
    ci vanno solo quei campi, mai il modello che si salva nella base di dati. Il generatore
    rifiuta come argomento una classe che non deriva da questa. }
  TPspRequestData = class(TPspBean)
  end;

  { Per che cosa il dispatcher chiama la classe degli errori del sito. }
  TPspErrorCase = (pecNone, pecMissing, pecNotAllowed, pecPageFailed);

  { Errori e 404 di tutto il sito in un punto solo (solo su Blaise): la classe si consegna con
    PspBeans().SetErrorHandler. Ha gli strumenti di un controller (Bean, View, Status…) e gli
    intercettori le girano attorno: la pagina d'errore ha la stessa testata delle altre.
    È il @ControllerAdvice di Spring. }
  TPspErrorHandler = class(TPspController)
  private
    FErrorCase: TPspErrorCase;
    FDetail: string;
  public
    { per il dispatcher: quale dei casi qui sotto, e il suo testo }
    procedure Prepare(ErrorCase: TPspErrorCase; const Detail: string);
    { Nessun file, nessun controller e nessuna pagina a quell'indirizzo, a qualunque profondità.
      Lo stato è già 404: qui si sceglie la vista. Di suo scrive una riga di testo. }
    procedure Missing; virtual;
    { Un controller ha sollevato un'eccezione che il suo OnError non ha gestito. Vero = gestita:
      la risposta è quella preparata qui. Falso (così di suo) = errore 500 come sempre. }
    function Failed(Controller: TPspController; E: Exception): Boolean; virtual;
    { L'indirizzo ha azioni (AddAction), ma non per il metodo della richiesta. Lo stato è già 405
      e l'intestazione Allow c'è già: Allowed è il suo testo («GET, HEAD»). Di suo scrive una riga. }
    procedure NotAllowed(const Allowed: string); virtual;
    { Una pagina, una vista o un controller sono falliti e nessuno ha gestito l'errore: il server
      sta per rispondere 500. Lo stato è già 500; Detail è l'errore (per il registro: al visitatore
      non va mostrato). Vero = la risposta è quella preparata qui. Falso (così di suo) = 500.psp o
      la pagina nuda del server, come sempre. Con --dev non è chiamata: si vede il dettaglio. }
    function PageFailed(const Detail: string): Boolean; virtual;
    { per il dispatcher: chiama Missing, NotAllowed o PageFailed }
    procedure Handle; override;
  end;

  TPspErrorHandlerClass = class of TPspErrorHandler;

  TPspControllerEntry = class
  public
    Pattern: string;
    ControllerClass: TPspControllerClass;
    { Solo per AddAction: il metodo HTTP ('' = qualunque, così con AddController), il nome
      dell'azione e chi la sa chiamare (nil con AddController). }
    Method, Action: string;
    Actions: TPspActionSet;
    { Diverso da pecNone per le voci che il dispatcher crea da sé (nessun indirizzo corrisponde,
      metodo non ammesso, pagina fallita): il «controller» è la classe degli errori del sito, e
      Detail il testo che le passa. }
    ErrorCase: TPspErrorCase;
    Detail: string;
  end;

  TPspInterceptorEntry = class
  public
    { '' = ovunque; altrimenti solo a quell'indirizzo e sotto }
    Path: string;
    InterceptorClass: TPspInterceptorClass;
  end;

  { propDate, propTime, propDateTime, propInstant: le date di Blaise (TDate, TTime, TDateTime, TInstant) }
  TPspPropertyKind = (propText, propInteger, propBoolean, propFloat, propDate, propTime, propDateTime, propInstant,
    propOther);

  { Una proprietà published di una classe del sito, per chi le riempie per nome (modulo, DAO, JSON). }
  TPspBeanProperty = class
  public
    Name, LowerName: string;
    Kind: TPspPropertyKind;
    Writable: Boolean;
  end;

  { Una classe di oggetti del sito, come la descrive il generatore. }
  TPspBeanClass = class
  public
    { ricavate dalle dichiarazioni quando la classe viene consegnata al registro }
    Properties: TList<TPspBeanProperty>;
    function TypeName: string; virtual; abstract;
    { un oggetto nuovo, col costruttore senza parametri }
    function NewBean: TPspBean; virtual; abstract;
    function Wrap(Bean: TPspBean): TPspBeanObject; virtual; abstract;
    { le dichiarazioni che le pagine vedono, una per riga }
    function Declarations: string; virtual; abstract;
  end;

  TPspBeanVariable = class
  public
    Name: string;
    BeanClass: TPspBeanClass;
    { nil per un oggetto «per pagina» }
    Shared: TPspBean;
  end;

  TPspBeanRegistry = class
  private
    FClasses: TList<TPspBeanClass>;
    { le stesse classi per nome: come è scritto e tutto in minuscolo. Ogni richiesta cerca qui la
      classe dei suoi oggetti, da più thread insieme: dopo l'avvio si leggono soltanto. }
    FClassByName: TDictionary<string, TPspBeanClass>;
    FClassByLowerName: TDictionary<string, TPspBeanClass>;
    FTypeNames: TList<String>;
    FVariables: TList<TPspBeanVariable>;
    FControllers: TList<TPspControllerEntry>;
    FInterceptors: TList<TPspInterceptorEntry>;
    FActionSets: TList<TPspActionSet>;
    { un riferimento a classe non può essere nil: il segno che c'è sta a parte }
    FErrorHandler: TPspErrorHandlerClass;
    FHasErrorHandler: Boolean;
    FSealed: Boolean;
    procedure CheckOpen(const What: string);
    procedure CheckVariableName(const Name, What: string);
  public
    constructor Create;
    { La chiama l'unità generata, per ogni classe. }
    procedure Provide(BeanClass: TPspBeanClass);
    function FindClass(const TypeName: string): TPspBeanClass;
    { Una classe che le pagine incontrano solo come risultato di un metodo. }
    procedure AddClass(const TypeName: string);
    { Una variabile delle pagine: un oggetto nuovo a ogni esecuzione di pagina. }
    procedure Add(const Name, TypeName: string);
    { Una variabile delle pagine: lo stesso oggetto per tutto il server. }
    procedure AddShared(const Name, TypeName: string; Instance: TPspBean);
    { Un controller per gli indirizzi di quel modello ('/', '/nota/(id fra graffe)'): fra i modelli vince il
      primo registrato; un file vero della radice ha comunque la precedenza. }
    procedure AddController(const Pattern: string; ControllerClass: TPspControllerClass);
    { La chiama l'unità generata, per ogni classe di controller che ha metodi published. }
    procedure ProvideActions(Actions: TPspActionSet);
    function FindActions(const TypeName: string): TPspActionSet;
    { Un'azione, cioè un metodo published di un controller, per quel metodo HTTP (GET, POST, PUT,
      PATCH, DELETE; GET vale anche per HEAD) a quel modello d'indirizzo. La classe si indica per
      nome, come gli oggetti delle pagine. Più azioni possono avere lo stesso modello con metodi
      diversi; fra modelli diversi vince il primo registrato, e se il suo metodo non è quello della
      richiesta la risposta è 405. }
    procedure AddAction(const Method, Pattern, TypeName, Action: string);
    { La classe che risponde ai 404 e agli errori dei controller di tutto il sito: una sola. }
    procedure SetErrorHandler(HandlerClass: TPspErrorHandlerClass);
    function HasErrorHandler: Boolean;
    { Uno nuovo per la richiesta; solo se HasErrorHandler. }
    function NewErrorHandler: TPspErrorHandler;
    { Un intercettore per tutti i controller, o solo per quelli a un indirizzo e sotto ('/admin'). }
    procedure AddInterceptor(InterceptorClass: TPspInterceptorClass);
    procedure AddInterceptorFor(const Path: string; InterceptorClass: TPspInterceptorClass);
    function ControllerCount: Int;
    function ControllerAt(Index: Int): TPspControllerEntry;
    function InterceptorCount: Int;
    function InterceptorAt(Index: Int): TPspInterceptorEntry;
    { Dopo: nessun'altra registrazione (la chiama il server quando parte). }
    procedure Seal;
    function TypeNameCount: Int;
    function TypeNameAt(Index: Int): string;
    function VariableCount: Int;
    function VariableAt(Index: Int): TPspBeanVariable;
    { Le dichiarazioni di una classe: utile per controllare e per documentare. }
    function Declarations(const TypeName: string): string;
  end;

{ Il registro degli oggetti del sito, unico per il programma. }
function PspBeans: TPspBeanRegistry;

{ ---- proprietà per nome: la classe dell'oggetto dev'essere fra quelle date al generatore ---- }

{ Le proprietà published di un oggetto del sito, nell'ordine in cui sono dichiarate. }
function PspBeanProperties(Bean: TPspBean): TList<TPspBeanProperty>;
{ Quella con quel nome (senza badare a maiuscole); nil se non c'è. }
function PspBeanProperty(Bean: TPspBean; const Name: string): TPspBeanProperty;
function PspBeanGet(Bean: TPspBean; const Name: string): TPspValue;
procedure PspBeanSet(Bean: TPspBean; const Name: string; const Value: TPspValue);

{ ---- per il codice generato: argomenti e risultati dei membri ---- }

procedure PspBeanNeedCount(Args: TList<TPspValue>; Count: Int; const What: string);
function PspBeanText(Args: TList<TPspValue>; Index: Int; const What: string): string;
function PspBeanInteger(Args: TList<TPspValue>; Index: Int; const What: string): Int64;
function PspBeanFloat(Args: TList<TPspValue>; Index: Int; const What: string): Float64;
function PspBeanBoolean(Args: TList<TPspValue>; Index: Int; const What: string): Boolean;
{ Un oggetto di una classe registrata passato da una pagina; nil se la pagina passa nil. }
function PspBeanInstance(Args: TList<TPspValue>; Index: Int; const TypeName, What: string): TPspBean;
{ L'oggetto restituito da un metodo, pronto per la pagina; nil resta nil. Prende la pagina di chi
  lo ha restituito. }
function PspBeanResult(Owner, Returned: TPspBean; const TypeName: string): TPspValue;
procedure PspBeanReadOnly(IsAssignment: Boolean; const What: string);
procedure PspBeanNoMember(const TypeName, Member: string);
{ Per il codice generato: l'argomento Name di un'azione, dalla richiesta (TPspController.Argument).
  Se manca o è vuoto: '', 0, False. Se c'è ma non ha la forma del tipo: EPspBadArgument.
  Interi: cifre, con un meno davanti se serve, al più 18. Reali: il punto o la virgola.
  Boolean: 1, true, on, si, sì, yes; 0, false, off, no. }
function PspActionText(Controller: TPspController; const Name: string): string;
function PspActionInteger(Controller: TPspController; const Name: string): Int64;
function PspActionFloat(Controller: TPspController; const Name: string): Float64;
function PspActionBoolean(Controller: TPspController; const Name: string): Boolean;
{ Una data «2026-12-19», un'ora «18:05» o «18:05:00», una data e ora «2026-12-19T18:05»: ciò che manca
  o è vuoto vale la data zero (anno 0), ciò che non è una data che esiste è un EPspBadArgument. }
function PspActionDate(Controller: TPspController; const Name: string): TDate;
function PspActionTime(Controller: TPspController; const Name: string): TTime;
function PspActionDateTime(Controller: TPspController; const Name: string): TDateTime;
{ Un oggetto intero come argomento (il @ModelAttribute di Spring): riempie Target, appena creato,
  e lo restituisce. Ogni proprietà published scrivibile di tipo testo, intero, Boolean o reale
  prende il campo che ha il suo nome, cercato come gli altri argomenti (indirizzo, modulo,
  query; maiuscole e minuscole non contano). Se il campo manca o è vuoto la proprietà resta
  come l'ha lasciata il costruttore; se non ha la forma del tipo: EPspBadArgument. Gli interi
  stanno in 32 bit. Una proprietà senza write la richiesta non la tocca. }
function PspActionObject(Controller: TPspController; Target: TPspBean): TPspBean;

implementation

var
  GBeans: TPspBeanRegistry;

function PspBeans: TPspBeanRegistry;
begin
  if GBeans = nil then
    GBeans := TPspBeanRegistry.Create();
  Result := GBeans;
end;

{ ---------- TPspBean ---------- }

constructor TPspBean.Create;
begin
end;

function TPspBean.NeedContext: TPspBeanContext;
begin
  if FContext = nil then
    raise Exception.Create('questo oggetto non sta rispondendo a una pagina: sessione, modulo e dati non sono disponibili');
  Result := FContext;
end;

function TPspBean.GetSession(const Name: string): TPspValue;
begin
  Result := NeedContext().GetSession(Name);
end;

function TPspBean.SessionText(const Name: string): string;
var
  Value: TPspValue;
begin
  Value := NeedContext().GetSession(Name);
  if Value.Kind = vkNone then
    Result := ''
  else
    Result := PspValueText(Value);
end;

procedure TPspBean.SetSession(const Name: string; const Value: TPspValue);
begin
  NeedContext().SetSession(Name, Value);
end;

function TPspBean.GetApplication(const Name: string): TPspValue;
begin
  Result := NeedContext().GetApplication(Name);
end;

procedure TPspBean.SetApplication(const Name: string; const Value: TPspValue);
begin
  NeedContext().SetApplication(Name, Value);
end;

function TPspBean.QueryString(const Name: string): string;
begin
  Result := NeedContext().QueryString(Name);
end;

function TPspBean.Form(const Name: string): string;
begin
  Result := NeedContext().Form(Name);
end;

function TPspBean.Cookie(const Name: string): string;
begin
  Result := NeedContext().Cookie(Name);
end;

function TPspBean.ServerVariable(const Name: string): string;
begin
  Result := NeedContext().ServerVariable(Name);
end;

function TPspBean.Db: TPspDbSession;
begin
  Result := NeedContext().Db();
end;

{ ---------- TPspController ---------- }

function TPspController.Bean(const Name: string): TPspBean;
begin
  Result := NeedContext().Bean(Name);
  if Result = nil then
    raise Exception.Create('Controller.Bean: nessun oggetto registrato col nome «' + Name + '»');
end;

procedure TPspController.View(const Page: string);
begin
  NeedContext().SetView(Page);
end;

procedure TPspController.Redirect(const Url: string);
begin
  NeedContext().Redirect(Url, False);
end;

procedure TPspController.RedirectPermanent(const Url: string);
begin
  NeedContext().Redirect(Url, True);
end;

procedure TPspController.Status(Code: Int; const Text: string);
begin
  NeedContext().SetStatus(Code, Text);
end;

procedure TPspController.NotFound;
begin
  NeedContext().SetStatus(404, 'Not Found');
end;

procedure TPspController.ContentType(const Value: string);
begin
  NeedContext().SetContentType(Value);
end;

procedure TPspController.Write(const Text: string);
begin
  NeedContext().Emit(Text);
end;

function TPspController.IsPost: Boolean;
begin
  Result := NeedContext().ServerVariable('REQUEST_METHOD') = 'POST';
end;

function TPspController.CsrfToken: string;
begin
  Result := NeedContext().CsrfToken();
end;

function TPspController.CsrfValid: Boolean;
begin
  Result := NeedContext().CheckCsrf(NeedContext().Form('token'));
end;

procedure TPspController.MethodNotAllowed;
begin
  NeedContext().SetStatus(405, 'Method Not Allowed');
  NeedContext().SetContentType('text/plain; charset=utf-8');
  NeedContext().Emit('Metodo non ammesso per questo indirizzo.');
end;

procedure TPspController.Get;
begin
  MethodNotAllowed();
end;

procedure TPspController.Post;
begin
  MethodNotAllowed();
end;

function TPspController.PostNeedsToken: Boolean;
begin
  Result := True;
end;

procedure TPspController.Handle;
var
  Method: string;
  Reads: Boolean;
begin
  Method := NeedContext().ServerVariable('REQUEST_METHOD');
  Reads := (Method = 'GET') or (Method = 'HEAD');
  if (FActions = nil) and not Reads and (Method <> 'POST') then
    MethodNotAllowed()
  else if (not Reads) and PostNeedsToken() and not CsrfValid() then
  begin
    NeedContext().SetStatus(403, 'Forbidden');
    NeedContext().SetContentType('text/plain; charset=utf-8');
    NeedContext().Emit('Modulo scaduto o non valido: torna indietro e ricarica la pagina.');
  end
  else if FActions <> nil then
  begin
    { gli argomenti si leggono prima di chiamare l'azione: uno sbagliato la salta }
    try
      FActions.Call(Self, LowerCase(FAction));
    except
      on E: EPspBadArgument do
        BadRequest(E.Message);
    end;
  end
  else if Reads then
    Get()
  else
    Post();
end;

procedure TPspController.BindAction(Actions: TPspActionSet; const Action, Pattern: string);
begin
  FActions := Actions;
  FAction := Action;
  FPattern := Pattern;
end;

function TPspController.Argument(const Name: string): string;
begin
  { in Pascal Id e id sono lo stesso nome: lo sono anche qui, per il modello e per i campi.
    I parametri dell'indirizzo il server li mette fra quelli della query, davanti agli altri. }
  if Pos('{' + LowerCase(Name) + '}', LowerCase(FPattern)) >= 0 then
    Exit(NeedContext().QueryStringAnyCase(Name));
  Result := NeedContext().FormAnyCase(Name);
  if Result = '' then
    Result := NeedContext().QueryStringAnyCase(Name);
end;

procedure TPspController.BadRequest(const Detail: string);
begin
  NeedContext().SetStatus(400, 'Bad Request');
  NeedContext().SetContentType('text/plain; charset=utf-8');
  NeedContext().Emit('Richiesta non valida: ' + Detail + '.');
end;

function TPspController.ActionName: string;
begin
  Result := FAction;
end;

procedure TPspController.Flash(const Name, Value: string);
begin
  NeedContext().FlashSet(Name, Value);
end;

function TPspController.FlashValue(const Name: string): string;
begin
  Result := NeedContext().FlashGet(Name);
end;

procedure TPspController.Json(const Text: string);
begin
  NeedContext().SetContentType('application/json; charset=utf-8');
  NeedContext().Emit(Text);
end;

function TPspController.SendMail(const Recipient, Subject, Body: string): Boolean;
begin
  Result := NeedContext().SendMail(Recipient, Subject, Body);
end;

function TPspController.MailEnabled: Boolean;
begin
  Result := NeedContext().MailEnabled();
end;

function TPspController.PublicUrl: string;
begin
  Result := NeedContext().PublicUrl();
end;

function TPspController.RandomToken: string;
begin
  Result := PspRandomToken();
end;

function TPspController.TokenHash(const Token: string): string;
begin
  Result := PspTokenHash(Token);
end;

function TPspController.FileCount: Int;
begin
  Result := NeedContext().FileCount();
end;

function TPspController.FileField(Index: Int): string;
begin
  Result := NeedContext().FileField(Index);
end;

function TPspController.FileName(Index: Int): string;
begin
  Result := NeedContext().FileName(Index);
end;

function TPspController.FileType(Index: Int): string;
begin
  Result := NeedContext().FileType(Index);
end;

function TPspController.FileSize(Index: Int): Int;
begin
  Result := NeedContext().FileSize(Index);
end;

function TPspController.SaveFile(Index: Int; const Name: string): Boolean;
begin
  Result := NeedContext().SaveFile(Index, Name);
end;

function TPspController.FileKind(Index: Int): string;
begin
  Result := NeedContext().FileKind(Index);
end;

function TPspController.FileImageWidth(Index: Int): Int;
begin
  Result := NeedContext().FileImageWidth(Index);
end;

function TPspController.FileImageHeight(Index: Int): Int;
begin
  Result := NeedContext().FileImageHeight(Index);
end;

function TPspController.SaveImage(Index: Int; const Name: string; MaxWidth, MaxHeight: Int): Boolean;
begin
  Result := NeedContext().SaveImage(Index, Name, MaxWidth, MaxHeight, False);
end;

function TPspController.SaveImageCropped(Index: Int; const Name: string; MaxWidth, MaxHeight: Int): Boolean;
begin
  Result := NeedContext().SaveImage(Index, Name, MaxWidth, MaxHeight, True);
end;

function TPspController.UploadKind(const Name: string): string;
begin
  Result := NeedContext().UploadKind(Name);
end;

function TPspController.UploadImageWidth(const Name: string): Int;
begin
  Result := NeedContext().UploadImageWidth(Name);
end;

function TPspController.UploadImageHeight(const Name: string): Int;
begin
  Result := NeedContext().UploadImageHeight(Name);
end;

function TPspController.ResizeUpload(const Source, Name: string; MaxWidth, MaxHeight: Int): Boolean;
begin
  Result := NeedContext().ResizeUpload(Source, Name, MaxWidth, MaxHeight, False);
end;

function TPspController.ResizeUploadCropped(const Source, Name: string; MaxWidth, MaxHeight: Int): Boolean;
begin
  Result := NeedContext().ResizeUpload(Source, Name, MaxWidth, MaxHeight, True);
end;

function TPspController.UploadExists(const Name: string): Boolean;
begin
  Result := NeedContext().UploadExists(Name);
end;

function TPspController.DeleteUpload(const Name: string): Boolean;
begin
  Result := NeedContext().DeleteUpload(Name);
end;

procedure TPspController.SendFile(const Name: string);
begin
  NeedContext().SendFile(Name);
end;

procedure TPspController.RenewSession;
begin
  NeedContext().RenewSession();
end;

function TPspController.RateLimit(const Key: string; Max, Seconds: Int): Boolean;
begin
  Result := NeedContext().RateLimit(Key, Max, Seconds);
end;

function TPspController.RateRetryAfter(const Key: string): Int;
begin
  Result := NeedContext().RateRetryAfter(Key);
end;

procedure TPspController.RateClear(const Key: string);
begin
  NeedContext().RateClear(Key);
end;

procedure TPspController.Header(const Name, Value: string);
begin
  NeedContext().SetHeader(Name, Value);
end;

function TPspController.OnError(E: Exception): Boolean;
begin
  Result := False;
end;

function TPspController.HasView: Boolean;
begin
  Result := NeedContext().HasView();
end;

function TPspController.DevMode: Boolean;
begin
  Result := NeedContext().DevMode();
end;

procedure TPspErrorHandler.Missing;
begin
  NeedContext().SetContentType('text/plain; charset=utf-8');
  NeedContext().Emit('Pagina non trovata.');
end;

function TPspErrorHandler.Failed(Controller: TPspController; E: Exception): Boolean;
begin
  Result := False;
end;

procedure TPspErrorHandler.NotAllowed(const Allowed: string);
begin
  NeedContext().SetContentType('text/plain; charset=utf-8');
  NeedContext().Emit('Metodo non ammesso.');
end;

function TPspErrorHandler.PageFailed(const Detail: string): Boolean;
begin
  Result := False;
end;

procedure TPspErrorHandler.Prepare(ErrorCase: TPspErrorCase; const Detail: string);
begin
  FErrorCase := ErrorCase;
  FDetail := Detail;
end;

procedure TPspErrorHandler.Handle;
begin
  if FErrorCase = pecNotAllowed then
    NotAllowed(FDetail)
  else if FErrorCase = pecPageFailed then
  begin
    { non gestita: il server prosegue con la sua pagina d'errore }
    if not PageFailed(FDetail) then
      raise Exception.Create(FDetail);
  end
  else
    Missing();
end;

function TPspInterceptor.Before(Controller: TPspController): Boolean;
begin
  Result := True;
end;

procedure TPspInterceptor.After(Controller: TPspController);
begin
end;

{ ---------- proprietà per nome ---------- }

function KindOfPropertyType(const TypeName: string): TPspPropertyKind;
var
  Lower: string;
begin
  Lower := ' ' + LowerCase(TypeName) + ' ';
  if Pos(Lower, ' int integer int64 int32 int16 int8 uint8 uint16 uint32 byte word cardinal longint smallint shortint ') >= 0 then
    Result := propInteger
  else if Lower = ' boolean ' then
    Result := propBoolean
  else if Lower = ' string ' then
    Result := propText
  else if (Lower = ' double ') or (Lower = ' float64 ') then
    Result := propFloat
  else if Lower = ' tdate ' then
    Result := propDate
  else if Lower = ' ttime ' then
    Result := propTime
  else if Lower = ' tdatetime ' then
    Result := propDateTime
  else if Lower = ' tinstant ' then
    Result := propInstant
  else
    Result := propOther;
end;

{ Dalle righe «property Nome: Tipo read [write];» delle dichiarazioni scritte dal generatore. }
function PropertiesOf(const Declarations: string): TList<TPspBeanProperty>;
var
  Lines, Words: TList<String>;
  Index, Colon: Int;
  Line, Rest: string;
  Found: TPspBeanProperty;
begin
  Result := TList<TPspBeanProperty>.Create();
  Lines := SplitChar(Declarations, 10);
  for Index := 0 to Lines.Count - 1 do
  begin
    Line := Lines[Index];
    if Copy(Line, 0, 9) <> 'property ' then
      Continue;
    Colon := Pos(':', Line);
    if Colon < 0 then
      Continue;
    Found := TPspBeanProperty.Create();
    Found.Name := Trim(Copy(Line, 9, Colon - 9));
    Found.LowerName := LowerCase(Found.Name);
    Rest := Trim(Copy(Line, Colon + 1, Length(Line) - Colon - 1));
    Words := SplitChar(ReplaceAll(Rest, ';', ''), 32);
    Found.Kind := propOther;
    if Words.Count > 0 then
      Found.Kind := KindOfPropertyType(Words[0]);
    Found.Writable := Pos(' write', Rest) >= 0;
    Result.Add(Found);
  end;
end;

function ClassOfBean(Bean: TPspBean; const What: string): TPspBeanClass;
begin
  if Bean = nil then
    raise Exception.Create(What + ': manca l''oggetto');
  Result := PspBeans().FindClass(Bean.ClassName);
  if Result = nil then
    raise Exception.Create(What + ': la classe ' + Bean.ClassName + ' non è fra quelle descritte dal generatore '
      + '(la sua unità è fra quelle date a pspbeans?)');
end;

function PspBeanProperties(Bean: TPspBean): TList<TPspBeanProperty>;
begin
  Result := ClassOfBean(Bean, 'pspbean').Properties;
end;

function PspBeanProperty(Bean: TPspBean; const Name: string): TPspBeanProperty;
var
  Properties: TList<TPspBeanProperty>;
  Index: Int;
  Wanted: string;
begin
  Result := nil;
  Properties := PspBeanProperties(Bean);
  Wanted := LowerCase(Name);
  for Index := 0 to Properties.Count - 1 do
    if Properties[Index].LowerName = Wanted then
      Exit(Properties[Index]);
end;

function PspBeanGet(Bean: TPspBean; const Name: string): TPspValue;
begin
  Result := ClassOfBean(Bean, 'pspbean').Wrap(Bean).Invoke(LowerCase(Name), TList<TPspValue>.Create(), False);
end;

procedure PspBeanSet(Bean: TPspBean; const Name: string; const Value: TPspValue);
var
  Args: TList<TPspValue>;
begin
  Args := TList<TPspValue>.Create();
  Args.Add(Value);
  ClassOfBean(Bean, 'pspbean').Wrap(Bean).Invoke(LowerCase(Name), Args, True);
end;

function TPspBeanObject.Identity: TObject;
begin
  Result := Bean;
end;

{ ---------- TPspBeanRegistry ---------- }

const
  { i nomi che le pagine hanno già }
  TakenNames = ' request response server session application db ';

constructor TPspBeanRegistry.Create;
begin
  FClasses := TList<TPspBeanClass>.Create();
  FClassByName := TDictionary<string, TPspBeanClass>.Create();
  FClassByLowerName := TDictionary<string, TPspBeanClass>.Create();
  FTypeNames := TList<String>.Create();
  FVariables := TList<TPspBeanVariable>.Create();
  FControllers := TList<TPspControllerEntry>.Create();
  FInterceptors := TList<TPspInterceptorEntry>.Create();
  FActionSets := TList<TPspActionSet>.Create();
  FHasErrorHandler := False;
  FSealed := False;
end;

procedure TPspBeanRegistry.CheckOpen(const What: string);
begin
  if FSealed then
    raise Exception.Create(What + ': gli oggetti si registrano prima di avviare il server');
end;

procedure TPspBeanRegistry.Provide(BeanClass: TPspBeanClass);
begin
  if FindClass(BeanClass.TypeName()) <> nil then
    raise Exception.Create('pspbean: la classe ' + BeanClass.TypeName() + ' è descritta due volte');
  BeanClass.Properties := PropertiesOf(BeanClass.Declarations());
  FClasses.Add(BeanClass);
  FClassByName.Add(BeanClass.TypeName(), BeanClass);
  FClassByLowerName.Add(LowerCase(BeanClass.TypeName()), BeanClass);
end;

{ Maiuscole e minuscole non contano. Il nome scritto com'è nella classe (il caso di ogni richiesta:
  è il ClassName dell'oggetto) si trova senza costruire nessun testo. }
function TPspBeanRegistry.FindClass(const TypeName: string): TPspBeanClass;
begin
  Result := nil;
  if FClassByName.TryGetValue(TypeName, Result) then
    Exit;
  Result := nil;
  if not FClassByLowerName.TryGetValue(LowerCase(TypeName), Result) then
    Result := nil;
end;

procedure TPspBeanRegistry.AddClass(const TypeName: string);
var
  Found: TPspBeanClass;
  Index: Int;
begin
  CheckOpen('PspBeans.AddClass');
  Found := FindClass(TypeName);
  if Found = nil then
    raise Exception.Create('pspbean: la classe ' + TypeName + ' non è fra quelle descritte dal generatore '
      + '(deriva da TPspBean? la sua unità è fra quelle date a pspbeans?)');
  for Index := 0 to FTypeNames.Count - 1 do
    if LowerCase(FTypeNames[Index]) = LowerCase(TypeName) then
      Exit;
  FTypeNames.Add(Found.TypeName());
end;

procedure TPspBeanRegistry.AddController(const Pattern: string; ControllerClass: TPspControllerClass);
var
  Index: Int;
  Entry: TPspControllerEntry;
begin
  CheckOpen('PspBeans.AddController');
  for Index := 0 to FControllers.Count - 1 do
    if FControllers[Index].Pattern = Pattern then
      raise Exception.Create('PspBeans.AddController: indirizzo già registrato: ' + Pattern);
  Entry := TPspControllerEntry.Create();
  Entry.Pattern := Pattern;
  Entry.ControllerClass := ControllerClass;
  FControllers.Add(Entry);
end;

procedure TPspBeanRegistry.ProvideActions(Actions: TPspActionSet);
begin
  if FindActions(Actions.TypeName()) <> nil then
    raise Exception.Create('pspbean: le azioni di ' + Actions.TypeName() + ' sono descritte due volte');
  FActionSets.Add(Actions);
end;

function TPspBeanRegistry.FindActions(const TypeName: string): TPspActionSet;
var
  Index: Int;
  Wanted: string;
begin
  Result := nil;
  Wanted := LowerCase(TypeName);
  for Index := 0 to FActionSets.Count - 1 do
    if LowerCase(FActionSets[Index].TypeName()) = Wanted then
      Exit(FActionSets[Index]);
end;

procedure TPspBeanRegistry.AddAction(const Method, Pattern, TypeName, Action: string);
var
  Index: Int;
  Entry: TPspControllerEntry;
  Found: TPspActionSet;
begin
  CheckOpen('PspBeans.AddAction');
  if (Pos(' ', Method) >= 0) or (Pos(' ' + Method + ' ', ' GET POST PUT PATCH DELETE ') < 0) then
    raise Exception.Create('PspBeans.AddAction: metodo non ammesso (GET, POST, PUT, PATCH, DELETE): ' + Method);
  Found := FindActions(TypeName);
  if Found = nil then
    raise Exception.Create('PspBeans.AddAction: la classe ' + TypeName + ' non ha azioni descritte dal generatore '
      + '(deriva da TPspController? ha metodi published? la sua unità è fra quelle date a pspbeans?)');
  if not Found.HasAction(LowerCase(Action)) then
    raise Exception.Create('PspBeans.AddAction: ' + Found.TypeName() + ' non ha un''azione «' + Action
      + '» (un metodo published)');
  for Index := 0 to FControllers.Count - 1 do
    if (FControllers[Index].Pattern = Pattern)
      and ((FControllers[Index].Actions = nil) or (FControllers[Index].Method = Method)) then
      raise Exception.Create('PspBeans.AddAction: indirizzo già registrato: ' + Method + ' ' + Pattern);
  Entry := TPspControllerEntry.Create();
  Entry.Pattern := Pattern;
  Entry.Method := Method;
  Entry.Action := Action;
  Entry.Actions := Found;
  FControllers.Add(Entry);
end;

procedure TPspBeanRegistry.SetErrorHandler(HandlerClass: TPspErrorHandlerClass);
begin
  CheckOpen('PspBeans.SetErrorHandler');
  if FHasErrorHandler then
    raise Exception.Create('PspBeans.SetErrorHandler: la classe degli errori del sito è già stata scelta');
  FErrorHandler := HandlerClass;
  FHasErrorHandler := True;
end;

function TPspBeanRegistry.HasErrorHandler: Boolean;
begin
  Result := FHasErrorHandler;
end;

function TPspBeanRegistry.NewErrorHandler: TPspErrorHandler;
begin
  if not FHasErrorHandler then
    raise Exception.Create('pspbean: nessuna classe degli errori (PspBeans.SetErrorHandler)');
  Result := FErrorHandler.Create();
end;

procedure TPspBeanRegistry.AddInterceptor(InterceptorClass: TPspInterceptorClass);
var
  Entry: TPspInterceptorEntry;
begin
  Entry := TPspInterceptorEntry.Create();
  Entry.Path := '';
  Entry.InterceptorClass := InterceptorClass;
  FInterceptors.Add(Entry);
end;

procedure TPspBeanRegistry.AddInterceptorFor(const Path: string; InterceptorClass: TPspInterceptorClass);
var
  Entry: TPspInterceptorEntry;
begin
  if (Length(Path) < 2) or (Path[0] <> 47) or (Path[Length(Path) - 1] = 47) then
    raise Exception.Create('PspBeans.AddInterceptorFor: l''indirizzo comincia con / e non finisce con /: ' + Path);
  Entry := TPspInterceptorEntry.Create();
  Entry.Path := Path;
  Entry.InterceptorClass := InterceptorClass;
  FInterceptors.Add(Entry);
end;

function TPspBeanRegistry.ControllerCount: Int;
begin
  Result := FControllers.Count;
end;

function TPspBeanRegistry.ControllerAt(Index: Int): TPspControllerEntry;
begin
  Result := FControllers[Index];
end;

function TPspBeanRegistry.InterceptorCount: Int;
begin
  Result := FInterceptors.Count;
end;

function TPspBeanRegistry.InterceptorAt(Index: Int): TPspInterceptorEntry;
begin
  Result := FInterceptors[Index];
end;

procedure TPspBeanRegistry.CheckVariableName(const Name, What: string);
var
  Index, Code: Int;
  Lower: string;
begin
  Lower := LowerCase(Name);
  if Name = '' then
    raise Exception.Create(What + ': manca il nome della variabile');
  for Index := 0 to Length(Name) - 1 do
  begin
    Code := Name[Index];
    if not (((Code >= 65) and (Code <= 90)) or ((Code >= 97) and (Code <= 122)) or (Code = 95)
        or ((Index > 0) and (Code >= 48) and (Code <= 57))) then
      raise Exception.Create(What + ': «' + Name + '» non è un nome di variabile');
  end;
  if Pos(' ' + Lower + ' ', TakenNames) >= 0 then
    raise Exception.Create(What + ': il nome «' + Name + '» è già di un oggetto delle pagine');
  for Index := 0 to FVariables.Count - 1 do
    if LowerCase(FVariables[Index].Name) = Lower then
      raise Exception.Create(What + ': il nome «' + Name + '» è già registrato');
end;

procedure TPspBeanRegistry.Add(const Name, TypeName: string);
var
  Variable: TPspBeanVariable;
begin
  CheckOpen('PspBeans.Add');
  CheckVariableName(Name, 'PspBeans.Add');
  AddClass(TypeName);
  Variable := TPspBeanVariable.Create();
  Variable.Name := Name;
  Variable.BeanClass := FindClass(TypeName);
  Variable.Shared := nil;
  FVariables.Add(Variable);
end;

procedure TPspBeanRegistry.AddShared(const Name, TypeName: string; Instance: TPspBean);
var
  Variable: TPspBeanVariable;
begin
  CheckOpen('PspBeans.AddShared');
  CheckVariableName(Name, 'PspBeans.AddShared');
  if Instance = nil then
    raise Exception.Create('PspBeans.AddShared: manca l''oggetto di «' + Name + '»');
  AddClass(TypeName);
  Variable := TPspBeanVariable.Create();
  Variable.Name := Name;
  Variable.BeanClass := FindClass(TypeName);
  Variable.Shared := Instance;
  FVariables.Add(Variable);
end;

procedure TPspBeanRegistry.Seal;
begin
  FSealed := True;
end;

function TPspBeanRegistry.TypeNameCount: Int;
begin
  Result := FTypeNames.Count;
end;

function TPspBeanRegistry.TypeNameAt(Index: Int): string;
begin
  Result := FTypeNames[Index];
end;

function TPspBeanRegistry.VariableCount: Int;
begin
  Result := FVariables.Count;
end;

function TPspBeanRegistry.VariableAt(Index: Int): TPspBeanVariable;
begin
  Result := FVariables[Index];
end;

function TPspBeanRegistry.Declarations(const TypeName: string): string;
var
  Found: TPspBeanClass;
begin
  Found := FindClass(TypeName);
  if Found = nil then
    raise Exception.Create('pspbean: la classe ' + TypeName + ' non è fra quelle descritte dal generatore');
  Result := Found.Declarations();
end;

{ ---------- per il codice generato ---------- }

procedure PspBeanNeedCount(Args: TList<TPspValue>; Count: Int; const What: string);
begin
  if Args.Count <> Count then
    raise Exception.Create(What + ': attesi ' + IntToStr(Count) + ' argomenti, trovati ' + IntToStr(Args.Count));
end;

function PspBeanText(Args: TList<TPspValue>; Index: Int; const What: string): string;
begin
  if Args[Index].Loose and ((Args[Index].Kind = vkInteger) or (Args[Index].Kind = vkFloat)
    or (Args[Index].Kind = vkBoolean) or (Args[Index].Kind = vkString)) then
    Exit(PspValueText(Args[Index]));
  if Args[Index].Kind <> vkString then
    raise Exception.Create(What + ': l''argomento ' + IntToStr(Index + 1) + ' dev''essere una stringa');
  Result := Args[Index].Text;
end;

function PspBeanInteger(Args: TList<TPspValue>; Index: Int; const What: string): Int64;
begin
  if Args[Index].Loose and PspLooseToInteger(Args[Index], Result) then
    Exit;
  if Args[Index].Kind <> vkInteger then
    raise Exception.Create(What + ': l''argomento ' + IntToStr(Index + 1) + ' dev''essere un intero');
  Result := Args[Index].IntValue;
end;

function PspBeanFloat(Args: TList<TPspValue>; Index: Int; const What: string): Float64;
begin
  if Args[Index].Loose and PspLooseToFloat(Args[Index], Result) then
    Exit;
  if Args[Index].Kind = vkFloat then
    Result := Args[Index].FloatValue
  else if Args[Index].Kind = vkInteger then
    Result := Args[Index].IntValue
  else
    raise Exception.Create(What + ': l''argomento ' + IntToStr(Index + 1) + ' dev''essere un numero');
end;

function PspBeanBoolean(Args: TList<TPspValue>; Index: Int; const What: string): Boolean;
begin
  if Args[Index].Loose and PspLooseToBoolean(Args[Index], Result) then
    Exit;
  if Args[Index].Kind <> vkBoolean then
    raise Exception.Create(What + ': l''argomento ' + IntToStr(Index + 1) + ' dev''essere un booleano');
  Result := Args[Index].IntValue <> 0;
end;

function PspBeanInstance(Args: TList<TPspValue>; Index: Int; const TypeName, What: string): TPspBean;
var
  Holder: TPspBeanObject;
begin
  if Args[Index].Kind <> vkObject then
    raise Exception.Create(What + ': l''argomento ' + IntToStr(Index + 1) + ' dev''essere un oggetto ' + TypeName);
  if Args[Index].Ref = nil then
    Exit(nil);
  if not (Args[Index].Ref is TPspBeanObject) then
    raise Exception.Create(What + ': l''argomento ' + IntToStr(Index + 1) + ' dev''essere un oggetto ' + TypeName);
  Holder := TPspBeanObject(Args[Index].Ref);
  if LowerCase(Holder.TypeName) <> LowerCase(TypeName) then
    raise Exception.Create(What + ': l''argomento ' + IntToStr(Index + 1) + ' dev''essere un oggetto ' + TypeName
      + ', non ' + Holder.TypeName);
  Result := Holder.Bean;
end;

function PspBeanResult(Owner, Returned: TPspBean; const TypeName: string): TPspValue;
var
  Found: TPspBeanClass;
begin
  if Returned = nil then
    Exit(PspObject(nil));
  Found := PspBeans().FindClass(TypeName);
  if Found = nil then
    raise Exception.Create('pspbean: la classe ' + TypeName + ' non è fra quelle descritte dal generatore');
  if (Returned.Context = nil) and (Owner <> nil) then
    Returned.Context := Owner.Context;
  Result := PspObject(Found.Wrap(Returned));
end;

procedure PspBeanReadOnly(IsAssignment: Boolean; const What: string);
begin
  if IsAssignment then
    raise Exception.Create(What + ' non si assegna');
end;

procedure PspBeanNoMember(const TypeName, Member: string);
begin
  raise Exception.Create(TypeName + ' non ha un membro «' + Member + '»');
end;

function PspActionText(Controller: TPspController; const Name: string): string;
begin
  Result := Controller.Argument(Name);
end;

function PspActionInteger(Controller: TPspController; const Name: string): Int64;
var
  Text: string;
  Index, Start: Int;
begin
  Result := 0;
  Text := Controller.Argument(Name);
  if Text = '' then
    Exit;
  Start := 0;
  if Text[0] = 45 then
    Start := 1;
  if (Length(Text) = Start) or (Length(Text) - Start > 18) then
    raise EPspBadArgument.Create('il parametro «' + Name + '» non è un numero intero');
  for Index := Start to Length(Text) - 1 do
  begin
    if (Text[Index] < 48) or (Text[Index] > 57) then
      raise EPspBadArgument.Create('il parametro «' + Name + '» non è un numero intero');
    Result := Result * 10 + (Text[Index] - 48);
  end;
  if Start = 1 then
    Result := -Result;
end;

function PspActionFloat(Controller: TPspController; const Name: string): Float64;
var
  Text: string;
  Number: Float64;
begin
  Result := 0;
  Text := Controller.Argument(Name);
  if Text = '' then
    Exit;
  { in una variabile sua: l'indirizzo di Result ferma il compilatore }
  Number := 0;
  if not PspParseFloat(Text, Number) and not PspParseFloat(ReplaceAll(Text, ',', '.'), Number) then
    raise EPspBadArgument.Create('il parametro «' + Name + '» non è un numero');
  Result := Number;
end;

function PspActionDate(Controller: TPspController; const Name: string): TDate;
var
  Text: string;
  Found: TDate;
begin
  Text := Controller.Argument(Name);
  { in una variabile sua: l'indirizzo di Result ferma il compilatore }
  if not PspParseDateText(Text, Found) and (Text <> '') then
    raise EPspBadArgument.Create('il parametro «' + Name + '» non è una data (AAAA-MM-GG)');
  Result := Found;
end;

function PspActionTime(Controller: TPspController; const Name: string): TTime;
var
  Text: string;
  Found: TTime;
begin
  Text := Controller.Argument(Name);
  if not PspParseTimeText(Text, Found) and (Text <> '') then
    raise EPspBadArgument.Create('il parametro «' + Name + '» non è un''ora (HH:MM)');
  Result := Found;
end;

function PspActionDateTime(Controller: TPspController; const Name: string): TDateTime;
var
  Text: string;
  Found: TDateTime;
begin
  Text := Controller.Argument(Name);
  if not PspParseDateTimeText(Text, Found) and (Text <> '') then
    raise EPspBadArgument.Create('il parametro «' + Name + '» non è una data con l''ora (AAAA-MM-GGTHH:MM)');
  Result := Found;
end;

function PspActionObject(Controller: TPspController; Target: TPspBean): TPspBean;
var
  Properties: TList<TPspBeanProperty>;
  Found: TPspBeanProperty;
  Index: Int;
  Number: Int64;
begin
  Result := Target;
  Target.Context := Controller.Context;
  Properties := PspBeanProperties(Target);
  for Index := 0 to Properties.Count - 1 do
  begin
    Found := Properties[Index];
    if not Found.Writable or (Controller.Argument(Found.Name) = '') then
      Continue;
    if Found.Kind = propText then
      PspBeanSet(Target, Found.Name, PspText(Controller.Argument(Found.Name)))
    else if Found.Kind = propInteger then
    begin
      Number := PspActionInteger(Controller, Found.Name);
      { la proprietà può essere un Int: oltre i 32 bit il valore si troncherebbe in silenzio }
      if (Number < -2147483648) or (Number > 2147483647) then
        raise EPspBadArgument.Create('il parametro «' + Found.Name + '» non è un numero intero');
      PspBeanSet(Target, Found.Name, PspInteger(Number));
    end
    else if Found.Kind = propBoolean then
      PspBeanSet(Target, Found.Name, PspBoolean(PspActionBoolean(Controller, Found.Name)))
    else if Found.Kind = propFloat then
      PspBeanSet(Target, Found.Name, PspFloat(PspActionFloat(Controller, Found.Name)))
    else if Found.Kind = propDate then
      PspBeanSet(Target, Found.Name, PspFromDate(PspActionDate(Controller, Found.Name)))
    else if Found.Kind = propTime then
      PspBeanSet(Target, Found.Name, PspFromTime(PspActionTime(Controller, Found.Name)))
    else if Found.Kind = propDateTime then
      PspBeanSet(Target, Found.Name, PspFromDateTime(PspActionDateTime(Controller, Found.Name)));
  end;
end;

function PspActionBoolean(Controller: TPspController; const Name: string): Boolean;
var
  Text: string;
begin
  Text := LowerCase(Controller.Argument(Name));
  if Text = '' then
    Exit(False);
  { uno spazio dentro farebbe corrispondere due parole dell'elenco }
  if Pos(' ', Text) >= 0 then
    raise EPspBadArgument.Create('il parametro «' + Name + '» non è un sì o un no');
  Text := ' ' + Text + ' ';
  if Pos(Text, ' 1 true on si sì yes ') >= 0 then
    Exit(True);
  if Pos(Text, ' 0 false off no ') >= 0 then
    Exit(False);
  raise EPspBadArgument.Create('il parametro «' + Name + '» non è un sì o un no');
end;

end.
