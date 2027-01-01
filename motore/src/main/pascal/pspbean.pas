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
  SysUtils, StrUtils, Generics.Collections, DateUtils, pspscript, pspdate, pspdb, psppassword, pspcache, psputil, psputf8, pspproblem, psprules, pspmapping, Json.Types, Json.Reader, logkit.event, logkit.logger;

const
  { quanti livelli di oggetti dentro oggetti, e quanti elementi in una lista, accetta una richiesta }
  PspMaxNestedDepth = 8;
  PspMaxListItems = 1000;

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
    function OnceToken: string; virtual; abstract;
    function CheckOnce(const Value: string): Boolean; virtual; abstract;
    function RequestBody: string; virtual; abstract;
    function FlashGet(const Name: string): string; virtual; abstract;
    procedure FlashSet(const Name, Value: string); virtual; abstract;
    function HasView: Boolean; virtual; abstract;
    function DevMode: Boolean; virtual; abstract;
    function SendMail(const Recipient, Subject, Body: string): Boolean; virtual; abstract;
    procedure MailPrepare(const Who, What, First, Second, Third: string); virtual; abstract;
    function MailEnabled: Boolean; virtual; abstract;
    function PublicUrl: string; virtual; abstract;
    { L'identificativo della richiesta in corso (X-Request-Id); '' se non c'è. Ha un corpo, non
      è «abstract»: chi deriva questa classe altrove non è tenuto a ridefinirla. }
    function RequestId: string; virtual;
    { Vero se il programma si sta fermando; lo sa dire solo chi fa girare i lavori (pspjobs). }
    function Stopping: Boolean; virtual;
    { Mette in coda un lavoro del sito (pspjobqueue); lo sanno fare la richiesta e il lavoro. }
    procedure Enqueue(const Job, Payload: string; DelaySeconds: Int); virtual;
    { Mette in coda una lettera, con ciò che MailPrepare ha preparato (senza allegati). }
    procedure SendMailLater(const Recipient, Subject, Body: string); virtual;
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
    { vero se la chiave ha già almeno Max tentativi contati: non ne conta uno }
    function RateOver(const Key: string; Max: Int): Boolean; virtual; abstract;
    procedure RateClear(const Key: string); virtual; abstract;
    procedure SetHeader(const Name, Value: string); virtual; abstract;
    { ---- per il dispatcher (pspdispatch) ---- }
    { Vero se la risposta è già decisa (Redirect, SendFile): il controller non va più chiamato. }
    function IsEnded: Boolean; virtual; abstract;
    { Un intercettore ha detto di no: la risposta è quella che ha preparato, senza vista. }
    procedure EndNow; virtual; abstract;
    { Le regole <protect> lasciano passare la richiesta di un file o di una pagina della radice:
      il server può servirli (pspserver). }
    procedure PassGate; virtual; abstract;
    { Il nome con cui gli errori di questa richiesta indicano il controller. }
    procedure SetHandlerName(const Name: string); virtual; abstract;
    { Come QueryString e Form, ma senza distinguere maiuscole e minuscole nel nome: il primo che
      corrisponde. Servono agli argomenti delle azioni, che portano nomi Pascal. }
    function QueryStringAnyCase(const Name: string): string; virtual; abstract;
    function FormAnyCase(const Name: string): string; virtual; abstract;
  public
    { Gli oggetti del file del sito che vivono una richiesta (DAO, servizi), uno per posizione: li
      tiene il registro (TPspBeanRegistry.Inject); nil finché nessuno ne chiede uno. }
    RequestBeans: TList<TObject>;
  end;

  { La classe da cui derivano gli oggetti del sito. I metodi qui sotto sono ciò che l'oggetto può
    chiedere alla pagina dentro un suo metodo chiamato da lei. }
  TPspBean = class
  private
    [Unretained] FContext: TPspBeanContext;
    FLogger: TLogger;
    function NeedContext: TPspBeanContext;
    procedure LogAt(Level: TLogLevel; const Text: string);
  protected
    { I registri del server: il logger dell'oggetto si chiama site.NomeDellaClasse
      (site.TOrdiniController), e ogni riga porta la richiesta a cui sta rispondendo. Dove vanno
      e da quale livello lo dice la configurazione (--log-config, --log-level). }
    procedure LogTrace(const Text: string);
    procedure LogDebug(const Text: string);
    procedure LogInfo(const Text: string);
    procedure LogWarn(const Text: string);
    procedure LogError(const Text: string);
    { Vero se LogDebug scriverebbe: per non comporre un testo costoso che nessuno legge. }
    function LogIsDebug: Boolean;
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
    { Chiede un lavoro in sottofondo dichiarato in coda nel file del sito (<job id="…" class="…"
      queue="true"/>): gira dopo, fuori da questa richiesta, col testo Payload (un identificativo,
      non i dati interi). La riga va nella base con la sessione di Db(): dentro una transazione
      aperta su quella base il lavoro esiste solo se la transazione è confermata. EnqueueLater: non
      prima di DelaySeconds secondi. }
    procedure Enqueue(const Job, Payload: string);
    procedure EnqueueLater(const Job, Payload: string; DelaySeconds: Int);
  public
    constructor Create; virtual;
    { Per il motore e per il codice generato: la pagina di chi chiama; nil fuori da una pagina. }
    { Le regole dei campi di un modulo che riempie questo oggetto (psprules.pas): chi deriva la
      classe le dichiara qui, una volta; TPspForm.Validate le applica. Di suo: nessuna. Il file del
      sito può sostituirle campo per campo (<rules class="…">). }
    procedure Rules(Into: TPspRuleSet); virtual;
    { Come la classe sta in una tabella (psporm.pas): chi la vuole conservare con un DAO generico
      dice qui tabella e base, e ciò che non segue la regola dei nomi. Il file del sito (<entity>)
      può dire lo stesso, e dove dice altro vince. }
    procedure Mapping(Into: TPspMapping); virtual;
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
    FApi: Boolean;
    function SendsFormBody: Boolean;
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
    { Contro il doppio invio di un modulo: OnceToken dà un token nuovo da mettere nel campo
      «once» (apre la sessione); OnceValid è vero la prima volta che quel campo torna, e mai
      più. Non sostituisce il token dei moduli (CsrfValid): si usano tutti e due. }
    function OnceToken: string;
    function OnceValid: Boolean;
    { Il corpo della richiesta com'è arrivato. Di solito non serve: i campi di un modulo e quelli
      di un corpo JSON (Content-Type: application/json) si leggono con Form e arrivano negli
      argomenti delle azioni; un oggetto o una lista dentro il JSON arrivano come testo JSON. }
    function RequestBody: string;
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
    { Le risposte di un'API. Created: 201 con l'indirizzo di ciò che è nato (intestazione Location);
      NoContent: 204, fatto e nulla da dire. Fail: uno stato d'errore col suo motivo, in JSON
      (application/problem+json) per chi parla JSON e come riga di testo per gli altri;
      Conflict è Fail(409), Unprocessable Fail(422): i dati si leggono ma non vanno bene. }
    procedure Created(const Location: string);
    procedure NoContent;
    { La risposta ha una versione (un numero di revisione, la data dell'ultima modifica: qualsiasi
      testo che cambia quando cambia la risposta): parte col suo validatore (ETag), e se chi chiede
      ha già quella versione la risposta è un 304 senza corpo. Vero in quel caso: il controller
      esce senza fare il resto («if NotModified(Versione) then Exit;»). Solo per GET e HEAD. }
    function NotModified(const Version: string): Boolean;
    procedure Fail(Code: Int; const Detail: string);
    procedure Conflict(const Detail: string);
    procedure Unprocessable(const Detail: string);
    { Vero se chi chiama si aspetta JSON (intestazione Accept, oppure il tipo del corpo inviato);
      sempre vero per un indirizzo dichiarato API. }
    function WantsJson: Boolean;
    { Un indirizzo dichiarato API nel file del sito (api="true"): non usa il token dei moduli (chi
      chiama non è un browser con la sua sessione: si presenta a ogni richiesta), rifiuta con 415 i
      corpi che un modulo di un altro sito potrebbe inviare, e risponde agli errori in JSON.
      IsApi (pubblico) lo dice; MarkApi la chiama il dispatcher. }
    { Il token dell'intestazione «Authorization: Bearer …»; '' se non c'è. Chi è lo decide il sito,
      di solito in un intercettore: SecretMatches confronta due segreti senza che il tempo dica
      quanto si somigliano, Unauthorized risponde 401 con «WWW-Authenticate: Bearer». }
    function BearerToken: string;
    function SecretMatches(const Given, Expected: string): Boolean;
    procedure Unauthorized(const Detail: string);
    function SendMail(const Recipient, Subject, Body: string): Boolean;
    { Come SendMail, ma la lettera va nella coda dei lavori (<job-queue> nel file del sito) e la
      richiesta non aspetta il relay: parte subito dopo, e se il relay non risponde si riprova per
      un'ora abbondante. Scritta con la sessione dei dati del controller: dentro una transazione
      aperta sulla base della coda, la lettera esiste solo se la transazione è confermata. Porta
      HTML, risposta e copie preparati prima; non gli allegati. Può arrivare due volte. }
    procedure SendMailLater(const Recipient, Subject, Body: string);
    { Preparano il prossimo SendMail (valgono per un messaggio solo): una versione HTML accanto al
      testo, a chi rispondere, una copia, una copia nascosta, un allegato fatto qui (ContentType ''
      = dall'estensione del nome) o preso dalla cartella dei file caricati. Un indirizzo, un nome o
      una misura che non vanno sono errori di chi scrive il controller. }
    procedure MailHtml(const Html: string);
    procedure MailReplyTo(const Address: string);
    procedure MailCc(const Address: string);
    procedure MailBcc(const Address: string);
    procedure MailAttach(const Name, ContentType, Content: string);
    procedure MailAttachUpload(const Name: string);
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
    { la chiama il dispatcher per un indirizzo dichiarato API }
    procedure MarkApi;
    function IsApi: Boolean;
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
  TPspErrorCase = (pecNone, pecMissing, pecNotAllowed, pecPageFailed, pecForbidden, pecGate);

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
    { Una regola <protect> del file del sito chiede un ruolo che chi è entrato non ha. Lo stato è
      già 403; Detail nomina i ruoli chiesti (per il registro: al visitatore di solito non serve).
      Di suo scrive una riga di testo. }
    procedure Forbidden(const Detail: string); virtual;
    { per il dispatcher: chiama Missing, NotAllowed, PageFailed o Forbidden }
    procedure Handle; override;
  end;

  TPspErrorHandlerClass = class of TPspErrorHandler;

  { Un servizio: una classe del sito che non è né un controller né un oggetto per le pagine, e che
    il file del sito consegna a chi la chiede in una proprietà published (come i DAO, che derivano
    da TPspDao). Quando vive per una richiesta ha gli strumenti di TPspBean (sessione, richiesta,
    Db); uno «singleton» vive fuori dalle richieste e non li ha. È il @Service di Spring. }
  TPspService = class(TPspBean)
  end;

  { [Transactional] davanti a un metodo virtual di un DAO o di un servizio: il metodo gira dentro
    una transazione (il @Transactional di Spring). Blaise non ha proxy: la transazione la apre una
    sottoclasse scritta dal generatore (pspbeangen), che ridefinisce il metodo, e che il file del
    sito crea al posto della classe. Per questo vale solo per gli oggetti che il file del sito
    crea: il generatore rifiuta un sito che crea a mano (TClasse.Create) una classe con metodi
    così. Il comportamento è quello di TPspDao.InTransaction (pspdao: PspTransactionEnter). }
  TransactionalAttribute = class(TCustomAttribute)
  public
    constructor Create; overload;
    { Options, separate da virgole: 'read-only' (transazione di sola lettura), 'requires-new' (una
      transazione indipendente da quella in corso), 'db=nome' (la base). }
    constructor Create(const Options: string); overload;
  end;

  { Un controllo dello stato di salute scritto dal sito: lo interroga /ready sulla porta di
    --status-port (pspstatus), col suo id come nome. Una classe derivata, dichiarata nel file del
    sito con <bean id="…" class="…" scope="singleton"/>: vive fuori dalle richieste (niente
    sessione, richiesta, Db), e Check può essere chiamato da più richieste insieme, quindi non
    tiene stato. È l'HealthIndicator di Spring. }
  TPspHealthCheck = class(TPspService)
  protected
    { La cartella dei file caricati (--uploads); '' se il server non ne ha una. }
    function UploadFolder: string;
    { Vero se in quella cartella il programma può creare file. }
    function FolderWritable(const Folder: string): Boolean;
  public
    { '' se va bene, altrimenti che cosa non va, in una riga. }
    function Check: string; virtual;
  end;

  { Un lavoro in sottofondo scritto dal sito: una classe derivata, dichiarata nel file del sito con
    <job id="…" class="…" every="10m"/> oppure at="03:30". Il server ne crea uno a ogni giro
    (pspjobs), fuori dalle richieste: non c'è sessione né modulo, ma Db e gli oggetti iniettati
    (DAO, servizi) ci sono, nuovi a ogni giro. Un'eccezione che esce da Run è un giro fallito: va
    nei registri, e il lavoro riparte al giro dopo. È lo @Scheduled di Spring. }
  TPspJob = class(TPspService)
  public
    { Per un lavoro in coda: il testo dato a Enqueue, e che tentativo è (da 1). Per uno a orario:
      '' e 1. }
    Payload: string;
    Attempt: Int;
  protected
    { Vero se il programma si sta fermando: un lavoro lungo lo guarda fra un passo e l'altro e
      smette (all'arresto ha pochi secondi per finire). }
    function Stopping: Boolean;
    { La posta da un lavoro, come da un controller: SendMail aspetta il relay, SendMailLater mette
      la lettera in coda; MailHtml e gli altri preparano il prossimo messaggio. I file caricati
      non si raggiungono da qui (non c'è MailAttachUpload). }
    function MailEnabled: Boolean;
    function SendMail(const Recipient, Subject, Body: string): Boolean;
    procedure SendMailLater(const Recipient, Subject, Body: string);
    procedure MailHtml(const Html: string);
    procedure MailReplyTo(const Address: string);
    procedure MailCc(const Address: string);
    procedure MailBcc(const Address: string);
    procedure MailAttach(const Name, ContentType, Content: string);
  public
    procedure Run; virtual;
  end;

  TPspWiringKind = (wkController, wkInterceptor, wkErrorHandler, wkDao, wkService);

  { Le due funzioni che il generatore scrive per ogni classe e che il registro chiama a ogni
    richiesta per indirizzo, senza passare da un oggetto condiviso fra i thread: un oggetto nuovo
    (Session serve solo ai DAO), e l'oggetto Value nella proprietà che ha il posto Index. }
  TPspCreateFunction = function(Session: TPspDbSession): TObject;
  TPspAssignProcedure = procedure(Target, Value: TObject; Index: Int);

  { Ciò che serve per creare per nome un oggetto di una classe del sito e riempirne le proprietà
    published: controller, intercettori, la classe degli errori, DAO e servizi. Una sottoclasse
    per classe, scritta dal generatore. }
  TPspWiring = class
  public
    function TypeName: string; virtual; abstract;
    function Kind: TPspWiringKind; virtual; abstract;
    { la classe e quelle da cui deriva, in minuscolo fra spazi: ' tcategoriadao tbasedao tpspdao ' }
    function Lineage: string; virtual; abstract;
    { le proprietà published scrivibili, una per riga: Nome=text, =integer, =boolean, =float
      oppure Nome=object:TClasse. Il posto nella lista è l'Index di Setter. }
    function Properties: string; virtual; abstract;
    function Creator: TPspCreateFunction; virtual; abstract;
    function Setter: TPspAssignProcedure; virtual; abstract;
    { un valore scritto nel file; il nome della proprietà è in minuscolo; falso se la classe non ce l'ha }
    function SetValue(Target: TObject; const Name, Text: string): Boolean; virtual; abstract;
    { solo per la specie giusta: le altre danno la classe di base }
    function ControllerClass: TPspControllerClass; virtual;
    function InterceptorClass: TPspInterceptorClass; virtual;
    function ErrorHandlerClass: TPspErrorHandlerClass; virtual;
  end;

  { Un oggetto dichiarato nel file del sito (<bean>): di che classe è, quanto vive e con che cosa
    si riempiono le sue proprietà. Per un controller, un intercettore o la classe degli errori
    dice solo come riempirli: nascono comunque uno per richiesta. }
  TPspBeanDefinition = class
  public
    Id: string;
    Wiring: TPspWiring;
    Singleton, Autowire: Boolean;
    { come è scritto: per ogni proprietà il nome, e l'id di un altro oggetto oppure un valore }
    Names, Texts: TList<String>;
    AreReferences: TList<Boolean>;
    { dopo ResolveBeans: le proprietà da riempire (nome in minuscolo), ciascuna con l'oggetto
      (nil se è un valore) e il valore }
    PlanNames, PlanValues: TList<String>;
    PlanBeans: TList<TPspBeanDefinition>;
    { il posto di ogni proprietà fra quelle della classe }
    PlanIndexes: TList<Int>;
    { il numero fra i DAO e i servizi (-1 per gli altri), quello fra chi ha proprietà da riempire
      (-1 se non ne ha), e per un DAO o un servizio di una richiesta la posizione in RequestBeans }
    Number, Plan, Slot: Int;
    { 0 da fare, 1 in corso (chi ci torna ha trovato un giro), 2 fatto }
    State: Int;
    { Una proprietà: Reference è l'id di un altro oggetto, altrimenti Text è il valore. }
    procedure SetProperty(const Name, Text: string; IsReference: Boolean);
  end;

  { Un lavoro dichiarato (<job>): ogni quanti secondi (EverySeconds, 0 se è a orario) oppure a
    che minuto del giorno, da 0 a 1439, nell'ora della macchina (AtMinute, -1 se è a intervalli). }
  TPspJobEntry = class
  public
    Id: string;
    Definition: TPspBeanDefinition;
    EverySeconds, AtMinute: Int;
    { Un lavoro in coda (queue="true"): non ha orario, gira quando qualcuno lo chiede (Enqueue), e
      se fallisce si riprova fino a MaxAttempts volte in tutto. }
    Queued: Boolean;
    MaxAttempts: Int;
  end;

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
    { Solo per pecGate (un file o una pagina della radice sotto una regola <protect>): il percorso
      del file dentro la radice, com'è sul disco. Le regole si guardano anche su questo, perché
      lo stesso file si può chiedere scrivendo l'indirizzo in più modi. }
    GatePath: string;
    { dichiarato API nel file del sito (TPspController.IsApi) }
    Api: Boolean;
  end;

  { Chi, da un altro sito, può chiamare gli indirizzi sotto Path da un browser (CORS). }
  TPspCorsRule = class
  public
    Path, Methods, Headers: string;
    MaxAge: Int;
    { «*»: chiunque }
    Any: Boolean;
    Origins: TList<String>;
    function Allows(const Origin: string): Boolean;
  end;

  { Le intestazioni di sicurezza per gli indirizzi a Path e sotto (<security> nel file del sito): il
    valore di ognuna com'è nella risposta; vuoto, quell'intestazione non si manda. }
  TPspSecurityRule = class
  public
    Path, Frame, Referrer, Opener: string;
    { Content-Security-Policy e Content-Security-Policy-Report-Only: il motore non ne ha di sue }
    Csp, CspReportOnly: string;
    { ciò che la regola scrive di suo, prima di ereditare }
    GivenFrame, GivenReferrer, GivenOpener, GivenCsp, GivenCspReportOnly: string;
  end;

  { Per quanto il browser può tenere i file degli indirizzi a Path e sotto (<cache> nel file del
    sito): Control è il valore di Cache-Control. }
  TPspCacheRule = class
  public
    Path, Control: string;
  end;

  { Una regola <protect> del file del sito: gli indirizzi dei controller a Path e sotto vogliono
    qualcuno che è entrato (TPspAuth), e se Roles non è vuota uno di quei ruoli. }
  TPspProtectRule = class
  public
    { Login: dove mandare un browser che non è entrato ('' = risposta 401) }
    Path, Login: string;
    { i ruoli in minuscolo: ne basta uno; gli indirizzi (e ciò che sta sotto) che restano aperti }
    Roles, Open: TList<String>;
    { i metodi HTTP per cui vale (vuota = tutti; GET vale anche per HEAD), e gli ambiti fra cui un
      token deve averne uno (vuota = non importa; chi è entrato con la sessione passa comunque) }
    Methods, Scopes: TList<String>;
    function Covers(const RequestPath, Method: string): Boolean;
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
    { una proprietà di un tipo enumerato: per tutti è un testo, il nome del suo valore (Kind è
      propText); chi conserva l'oggetto può volerne il numero, che il valore letto porta con sé }
    IsEnum: Boolean;
    { vero per una proprietà della sezione public: conservata, mai mostrata. Non è fra quelle di
      PspBeanProperties: la trova solo PspBeanPersistent }
    Hidden: Boolean;
  end;

  { Una proprietà published che è un altro oggetto del sito, o una lista di oggetti (TList<TClasse>).
    Le pagine non la vedono; la scrive PspJsonOf e la riempie il corpo JSON di una richiesta. }
  TPspNestedProperty = class
  public
    Name, LowerName, TypeName: string;
    IsList, Writable: Boolean;
    { della sezione public: la vede chi conserva l'oggetto (psporm), non le pagine, il JSON, le richieste }
    Hidden: Boolean;
  end;

  { Una classe di oggetti del sito, come la descrive il generatore. }
  TPspBeanClass = class
  public
    { ricavate dalle dichiarazioni quando la classe viene consegnata al registro }
    Properties: TList<TPspBeanProperty>;
    NestedProperties: TList<TPspNestedProperty>;
    { le stesse e, dopo, quelle della sezione public (Hidden) }
    PersistentNested: TList<TPspNestedProperty>;
    { le published e, dopo, quelle della sezione public che si conservano (Hidden) }
    PersistentProperties: TList<TPspBeanProperty>;
    { la stessa classe come la vede chi la conserva in una tabella (psporm la crea alla prima
      richiesta e la tiene qui); nil finché non serve }
    Persistence: TObject;
    { le proprietà public che si conservano, scritte come le dichiarazioni; il generatore riscrive
      queste tre solo per le classi che ne hanno. Name è in minuscolo; Args ha un valore solo. }
    function Stored: string; virtual;
    function StoredGet(Bean: TPspBean; const Name: string): TPspValue; virtual;
    procedure StoredSet(Bean: TPspBean; const Name: string; Args: TList<TPspValue>); virtual;
    { le proprietà oggetto e lista, una per riga: «Nome=object:TClasse write», «Nome=list:TClasse»;
      il generatore riscrive queste sei solo per le classi che ne hanno. Name è in minuscolo. }
    function Nested: string; virtual;
    function Child(Bean: TPspBean; const Name: string): TPspBean; virtual;
    procedure SetChild(Bean: TPspBean; const Name: string; Value: TPspBean); virtual;
    function ItemCount(Bean: TPspBean; const Name: string): Int; virtual;
    function Item(Bean: TPspBean; const Name: string; Index: Int): TPspBean; virtual;
    procedure AddItem(Bean: TPspBean; const Name: string; Value: TPspBean); virtual;
    function TypeName: string; virtual; abstract;
    { un oggetto nuovo, col costruttore senza parametri }
    function NewBean: TPspBean; virtual; abstract;
    function Wrap(Bean: TPspBean): TPspBeanObject; virtual; abstract;
    { le dichiarazioni che le pagine vedono, una per riga }
    function Declarations: string; virtual; abstract;
    { i nomi, in minuscolo e fra spazi, delle proprietà di un tipo enumerato; '' se non ce ne sono }
    function Enums: string; virtual;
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
    { per il file del sito: chi sa creare e riempire ogni classe (per nome in minuscolo), gli
      oggetti dichiarati, e per ogni classe di controller, intercettore o classe degli errori
      (col nome com'è scritto) con che cosa riempirla a ogni richiesta }
    FWirings: TDictionary<string, TPspWiring>;
    FWiringList: TList<TPspWiring>;
    FDefinitions: TList<TPspBeanDefinition>;
    FHasPlans, FDefaultAutowire, FResolved: Boolean;
    FRequestSlots: Int;
    { Ciò che serve a ogni richiesta, preparato da ResolveBeans in tabelle di numeri e di indirizzi
      di funzioni, così a ogni richiesta non si passa dagli oggetti condivisi fra i thread (né dai
      loro conteggi dei riferimenti).
      Un piano è l'elenco delle proprietà da riempire di una classe: i passi da FPlanStart a
      FPlanEnd (escluso), ciascuno con il posto della proprietà e il numero dell'oggetto da metterci. }
    FPlanByClass: TDictionary<string, Int>;
    FPlanDefinitions: TList<TPspBeanDefinition>;
    FPlanStart, FPlanEnd: array of Int;
    FPlanHasValues: array of Boolean;
    FPlanSetter: array of TPspAssignProcedure;
    FStepProperty, FStepBean: array of Int;
    { per ogni DAO o servizio: la posizione in RequestBeans (-1: singleton), il suo piano (-1:
      nulla da riempire), se è un DAO, come crearlo; e gli singleton già creati }
    FBeanSlot, FBeanPlan: array of Int;
    FBeanIsDao: array of Boolean;
    FBeanCreator: array of TPspCreateFunction;
    FSingletons: TList<TObject>;
    { i controlli dello stato di salute dichiarati (classi che derivano da TPspHealthCheck) }
    FHealthChecks: TList<TPspBeanDefinition>;
    FJobs: TList<TPspJobEntry>;
    { la base della coda dei lavori (<job-queue db="…"/>); '' se il sito non ne ha una }
    FJobQueueDb: string;
    { vero mentre AddJob dichiara il suo oggetto: altrove una classe di lavoro è rifiutata }
    FDefiningJob: Boolean;
    function FindDefinition(const Id: string): TPspBeanDefinition;
    procedure PlanDefinition(Definition: TPspBeanDefinition);
    procedure VisitDefinition(Definition: TPspBeanDefinition; const Path: string);
    function ObtainBean(Number: Int; Context: TPspBeanContext): TObject;
    procedure FillPlan(Plan: Int; Target: TObject; Context: TPspBeanContext);
    FTypeNames: TList<String>;
    FVariables: TList<TPspBeanVariable>;
    FControllers: TList<TPspControllerEntry>;
    FInterceptors: TList<TPspInterceptorEntry>;
    FCors: TList<TPspCorsRule>;
    FSecurity: TList<TPspSecurityRule>;
    FDefaultSecurity: TPspSecurityRule;
    FCache: TList<TPspCacheRule>;
    FBodyETags: TList<string>;
    FHsts: string;
    FProtections: TList<TPspProtectRule>;
    { il numero, fra i DAO e i servizi, dell'oggetto che dice chi è entrato; -1 se non c'è }
    FAuthNumber: Int;
    FMigrationDbs, FMigrationDrivers, FMigrationFolders: TList<String>;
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
    { le classi descritte dal generatore, nell'ordine in cui sono state consegnate }
    function ClassCount: Int;
    function ClassAt(Index: Int): TPspBeanClass;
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
    { L'ultimo indirizzo registrato è un'API (api="true" nel file del sito). }
    procedure MarkApi;
    { CORS per gli indirizzi a Path e sotto: Origins è «*» oppure le origini ammesse separate da
      spazi (https://app.example.it); Methods e Headers ciò che si concede; MaxAge i secondi per
      cui il browser ricorda il permesso. FindCors: la prima regola che copre quell'indirizzo. }
    procedure AddCors(const Path, Origins, Methods, Headers: string; MaxAge: Int);
    function FindCors(const Path: string): TPspCorsRule;
    { Le intestazioni di sicurezza per gli indirizzi a Path e sotto. Frame: deny (se non si scrive),
      sameorigin, allow (nessuna intestazione); Referrer: una politica di Referrer-Policy
      (strict-origin-when-cross-origin se non si scrive) oppure off; Opener: same-origin (se non si
      scrive), same-origin-allow-popups, unsafe-none oppure off; Csp e CspReportOnly: la politica com'è
      nell'intestazione (il motore non ne ha una predefinita) oppure off. Ciò che una regola non dice lo
      eredita dalla regola dell'indirizzo più corto che la copre (/admin da /), e in mancanza dal
      predefinito: l'ordine in cui si scrivono non conta.
      FindSecurity: la regola dell'indirizzo più lungo che copre Path, già completa; se nessuna,
      quella predefinita (mai nil). }
    procedure AddSecurity(const Path, Frame, Referrer, Opener, Csp, CspReportOnly: string);
    function FindSecurity(const Path: string): TPspSecurityRule;
    { Strict-Transport-Security, per tutto il sito (il browser la ricorda per il nome, non per
      l'indirizzo): Seconds quanto a lungo rifiuta HTTP (0: lo dimentica), SubDomains anche per i nomi
      sotto. Il server la manda solo alle richieste arrivate in HTTPS secondo il proxy fidato.
      Hsts: il valore dell'intestazione, '' se il sito non l'ha chiesta. }
    procedure SetHsts(Seconds: Int; SubDomains: Boolean);
    function Hsts: string;
    { Per quanto si può tenere la copia dei file serviti agli indirizzi a Path e sotto (<cache> nel
      file del sito): i file della radice e quelli mandati con SendFile, non le pagine. MaxAge in
      secondi; 0 = la copia si tiene ma si richiede ogni volta (ciò che vale senza regole).
      Immutable: nel periodo il browser non la richiede nemmeno ricaricando la pagina; va bene solo
      per indirizzi il cui contenuto non cambia mai.
      FindCache: il valore di Cache-Control della regola dell'indirizzo più lungo che copre Path;
      '' se nessuna. }
    procedure AddCache(const Path: string; MaxAge: Int; Immutable: Boolean);
    function FindCache(const Path: string): string;
    { Le pagine e i controller degli indirizzi a Path e sotto rispondono col validatore del loro
      corpo (<etag> nel file del sito): a chi ha già quella risposta il server manda un 304. La
      pagina gira lo stesso: si risparmia l'invio, non il lavoro. }
    procedure AddBodyETag(const Path: string);
    function HasBodyETag(const Path: string): Boolean;
    { Gli indirizzi dei controller a Path e sotto vogliono qualcuno che è entrato (<protect> nel
      file del sito). Roles: i ruoli fra cui averne uno, separati da virgole o spazi ('' = basta
      essere entrati). Login: dove mandare un browser che non è entrato ('' = 401); quell'indirizzo
      resta aperto. Open: altri indirizzi che restano aperti, con ciò che sta sotto. Methods: i
      metodi HTTP per cui la regola vale ('' = tutti). Scopes: gli ambiti fra cui un token deve
      averne uno ('' = non importa). Serve un oggetto di una classe che deriva da TPspAuth,
      dichiarato: lo controlla ResolveBeans. }
    procedure AddProtection(const Path, Roles, Login, Open, Methods, Scopes: string);
    function ProtectionCount: Int;
    function ProtectionAt(Index: Int): TPspProtectRule;
    { L'oggetto che dice chi è entrato (una classe che deriva da TPspAuth), quello della richiesta
      di Context; nil se il sito non ne dichiara uno. }
    function AuthBean(Context: TPspBeanContext): TObject;
    { Le migrazioni di una base di dati (<migrations db="…" [driver="…"] path="…"/> nel file del
      sito): la cartella dei file SQL numerati che il server applica all'avvio (pspmigrate). Per una
      base, al più una cartella senza Driver (vale per qualunque server) e una per ogni driver
      ('sqlite', 'postgres', 'mysql'). }
    procedure AddMigrations(const Db, Folder: string; const Driver: string = '');
    function MigrationCount: Int;
    function MigrationDb(Index: Int): string;
    { '' per la cartella che vale per qualunque server }
    function MigrationDriver(Index: Int): string;
    function MigrationFolder(Index: Int): string;
    { La cartella da applicare a una base servita da quel driver: la sua, se c'è, altrimenti quella
      senza driver. Se ci sono solo cartelle per altri driver è un errore che li dice; '' se per la
      base non è dichiarato nulla. }
    function MigrationFolderFor(const Db, Driver: string): string;
    { ---- il file del sito: classi per nome, oggetti dichiarati, proprietà riempite ---- }
    { La chiama l'unità generata, per ogni controller, intercettore, classe degli errori, DAO e servizio. }
    procedure ProvideWiring(Wiring: TPspWiring);
    function FindWiring(const TypeName: string): TPspWiring;
    { Come AddController, AddInterceptor, AddInterceptorFor (Path '' = ovunque) e SetErrorHandler,
      con la classe indicata per nome. }
    procedure AddControllerByName(const Pattern, TypeName: string);
    procedure AddInterceptorByName(const Path, TypeName: string);
    procedure SetErrorHandlerByName(const TypeName: string);
    { Un oggetto dichiarato. Per un DAO o un servizio Id è il nome con cui gli altri lo chiedono e
      Scope dice quanto vive: 'request' (così se è ''), uno per richiesta, oppure 'singleton', uno
      per tutto il server (solo un servizio: un DAO lavora sulla base di dati della richiesta).
      Per un controller, un intercettore o la classe degli errori Id e Scope restano vuoti.
      Autowire: le proprietà non nominate si riempiono da sole con l'unico oggetto del loro tipo.
      Una proprietà di tipo oggetto che resta vuota è un errore di ResolveBeans. }
    function DefineBean(const Id, TypeName, Scope: string; Autowire: Boolean): TPspBeanDefinition;
    { Autowire anche per i controller, gli intercettori e la classe degli errori non dichiarati. }
    procedure SetDefaultAutowire(Value: Boolean);
    { Controlla ciò che è dichiarato (classi, proprietà, tipi, giri) e crea gli singleton: lo chiama
      il server all'avvio, una volta; un errore qui ferma l'avvio. }
    procedure ResolveBeans;
    { I controlli dello stato di salute dichiarati (oggetti di classi che derivano da
      TPspHealthCheck), dopo ResolveBeans: quanti, l'id e l'oggetto dell'Index-esimo, da 0. }
    function HealthCheckCount: Int;
    function HealthCheckId(Index: Int): string;
    function HealthCheck(Index: Int): TPspHealthCheck;
    { Un lavoro in sottofondo (<job> nel file del sito): la classe deriva da TPspJob; gira ogni
      EverySeconds secondi, oppure (EverySeconds 0) ogni giorno al minuto AtMinute. Dà l'oggetto
      dichiarato, a cui si aggiungono le proprietà come a un <bean>. }
    function AddJob(const Id, TypeName: string; EverySeconds, AtMinute: Int; Autowire: Boolean): TPspBeanDefinition;
    { Un lavoro in coda (<job … queue="true"/>): gira quando un oggetto del sito lo chiede con
      Enqueue, e se fallisce si riprova, in tutto MaxAttempts volte. }
    function AddQueuedJob(const Id, TypeName: string; MaxAttempts: Int; Autowire: Boolean): TPspBeanDefinition;
    { La base di dati della coda (<job-queue db="…"/>), con la tabella psp_jobs. Una per sito. }
    procedure SetJobQueue(const Db: string);
    function JobQueueDb: string;
    { Il posto del lavoro con quell'id fra JobAt; -1 se non c'è. }
    function FindJob(const Id: string): Int;
    function JobCount: Int;
    function JobAt(Index: Int): TPspJobEntry;
    { Un oggetto nuovo per un giro del lavoro, con le sue proprietà riempite per Context. }
    function NewJob(Index: Int; Context: TPspBeanContext): TPspJob;
    { Riempie le proprietà di un controller, un intercettore o una classe degli errori appena
      creati per la richiesta di Context. Lo chiama il dispatcher. }
    procedure Inject(Target: TObject; Context: TPspBeanContext);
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
{ Il nome della classe com'è scritta nel sito: un oggetto con metodi [Transactional] è della
  sottoclasse scritta dal generatore (TClasse_Transactional), e qui torna TClasse. }
function PspSiteClassName(Target: TObject): string;
function PspBeanProperties(Bean: TPspBean): TList<TPspBeanProperty>;
{ Quella con quel nome (senza badare a maiuscole); nil se non c'è. }
function PspBeanProperty(Bean: TPspBean; const Name: string): TPspBeanProperty;
function PspBeanGet(Bean: TPspBean; const Name: string): TPspValue;
procedure PspBeanSet(Bean: TPspBean; const Name: string; const Value: TPspValue);
{ Per chi conserva un oggetto in una tabella (pspdao, psporm), e solo per lui: le proprietà
  published e quelle della sezione public (Hidden), che pagine, JSON, moduli e richieste non vedono. }
function PspBeanPersistent(Bean: TPspBean): TList<TPspBeanProperty>;
function PspBeanPersistentProperty(Bean: TPspBean; const Name: string): TPspBeanProperty;
function PspBeanLoad(Bean: TPspBean; Found: TPspBeanProperty): TPspValue;
procedure PspBeanStore(Bean: TPspBean; Found: TPspBeanProperty; const Value: TPspValue);
{ Le proprietà oggetto e lista di un oggetto, e ciò che contengono. }
function PspBeanNested(Bean: TPspBean): TList<TPspNestedProperty>;
{ Come PspBeanNested, più gli oggetti e le liste della sezione public: per chi conserva l'oggetto. }
function PspBeanPersistentNested(Bean: TPspBean): TList<TPspNestedProperty>;
function PspBeanChild(Bean: TPspBean; Found: TPspNestedProperty): TPspBean;
function PspBeanItemCount(Bean: TPspBean; Found: TPspNestedProperty): Int;
function PspBeanItem(Bean: TPspBean; Found: TPspNestedProperty; Index: Int): TPspBean;

{ ---- per il codice generato: argomenti e risultati dei membri ---- }

procedure PspBeanNeedCount(Args: TList<TPspValue>; Count: Int; const What: string);
function PspBeanText(Args: TList<TPspValue>; Index: Int; const What: string): string;
function PspBeanInteger(Args: TList<TPspValue>; Index: Int; const What: string): Int64;
function PspBeanFloat(Args: TList<TPspValue>; Index: Int; const What: string): Float64;
{ Per il codice generato, i valori di un tipo enumerato. PspEnumValue: il valore per la pagina, un
  testo col nome, che porta accanto il numero. PspEnumGiven: ciò che arriva a una proprietà: vero
  se è un numero (in Number), altrimenti il nome è in Name. PspEnumRefused: non è un valore del tipo. }
function PspEnumValue(const Name: string; Number: Int64): TPspValue;
function PspEnumGiven(Args: TList<TPspValue>; Index: Int; const What: string; out Name: string; out Number: Int64): Boolean;
procedure PspEnumRefused(const What, Given, TypeName: string);
function PspBeanBoolean(Args: TList<TPspValue>; Index: Int; const What: string): Boolean;
{ Un oggetto di una classe registrata passato da una pagina; nil se la pagina passa nil. }
function PspBeanInstance(Args: TList<TPspValue>; Index: Int; const TypeName, What: string): TPspBean;
{ L'oggetto restituito da un metodo, pronto per la pagina; nil resta nil. Prende la pagina di chi
  lo ha restituito. }
function PspBeanResult(Owner, Returned: TPspBean; const TypeName: string): TPspValue;
procedure PspBeanReadOnly(IsAssignment: Boolean; const What: string);
procedure PspBeanNoMember(const TypeName, Member: string);
{ Per il codice generato: il valore scritto nel file del sito per una proprietà. Interi: cifre con
  un meno davanti se serve; reali: col punto; Boolean: true o false. Altro è un'eccezione. }
function PspWiringInteger(const Text: string): Int64;
function PspWiringFloat(const Text: string): Float64;
function PspWiringBoolean(const Text: string): Boolean;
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
  stanno in 32 bit. Una proprietà senza write la richiesta non la tocca.
  Una proprietà che è un altro oggetto TPspRequestData, o una lista di essi, si riempie da un campo
  che contiene JSON (l'oggetto o la lista dentro il corpo JSON della richiesta), con le stesse
  regole a ogni livello; nei messaggi il campo è nominato col suo percorso: «righe[2].quanti». }
function PspActionObject(Controller: TPspController; Target: TPspBean): TPspBean;

var
  { La cartella di --uploads, per chi vive fuori dalle richieste (i controlli dello stato di
    salute): la imposta il server prima di ascoltare. }
  PspUploadFolder: string;

implementation

function c_access(Path: Pointer; Mode: Int32): Int32; external name 'access';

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

function TPspBeanContext.RequestId: string;
begin
  Result := '';
end;

function TPspBeanContext.Stopping: Boolean;
begin
  Result := False;
end;

procedure TPspBeanContext.Enqueue(const Job, Payload: string; DelaySeconds: Int);
begin
  raise Exception.Create('Enqueue: qui non c''è una coda dei lavori');
end;

procedure TPspBeanContext.SendMailLater(const Recipient, Subject, Body: string);
begin
  raise Exception.Create('SendMailLater: qui non c''è una coda dei lavori');
end;

procedure TPspBean.Enqueue(const Job, Payload: string);
begin
  NeedContext().Enqueue(Job, Payload, 0);
end;

procedure TPspBean.EnqueueLater(const Job, Payload: string; DelaySeconds: Int);
begin
  NeedContext().Enqueue(Job, Payload, DelaySeconds);
end;

procedure TPspBean.LogAt(Level: TLogLevel; const Text: string);
var
  Keys, Values: TList<String>;
begin
  if FLogger = nil then
    FLogger := GetLogger('site.' + PspSiteClassName(Self));
  if not FLogger.IsEnabled(Level) then
    Exit;
  Keys := nil;
  Values := nil;
  if (FContext <> nil) and (FContext.RequestId() <> '') then
  begin
    Keys := TList<String>.Create();
    Values := TList<String>.Create();
    Keys.Add('request');
    Values.Add(FContext.RequestId());
  end;
  FLogger.LogWith(Level, Text, nil, Keys, Values);
end;

procedure TPspBean.LogTrace(const Text: string);
begin
  LogAt(llTrace, Text);
end;

procedure TPspBean.LogDebug(const Text: string);
begin
  LogAt(llDebug, Text);
end;

procedure TPspBean.LogInfo(const Text: string);
begin
  LogAt(llInfo, Text);
end;

procedure TPspBean.LogWarn(const Text: string);
begin
  LogAt(llWarn, Text);
end;

procedure TPspBean.LogError(const Text: string);
begin
  LogAt(llError, Text);
end;

function TPspBean.LogIsDebug: Boolean;
begin
  if FLogger = nil then
    FLogger := GetLogger('site.' + PspSiteClassName(Self));
  Result := FLogger.IsEnabled(llDebug);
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

procedure TPspBean.Rules(Into: TPspRuleSet);
begin
end;

procedure TPspBean.Mapping(Into: TPspMapping);
begin
end;

function TPspBean.Db: TPspDbSession;
begin
  Result := NeedContext().Db();
end;

constructor TransactionalAttribute.Create;
begin
end;

constructor TransactionalAttribute.Create(const Options: string);
begin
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

function TPspController.OnceToken: string;
begin
  Result := NeedContext().OnceToken();
end;

function TPspController.OnceValid: Boolean;
begin
  Result := NeedContext().CheckOnce(NeedContext().Form('once'));
end;

function TPspController.CsrfToken: string;
begin
  Result := NeedContext().CsrfToken();
end;

{ Il token sta nel campo «token» (di un modulo o del corpo JSON) oppure, per chi chiama da uno
  script senza toccare il corpo, nell'intestazione X-CSRF-Token. }
function TPspController.CsrfValid: Boolean;
var
  Offered: string;
begin
  Offered := NeedContext().Form('token');
  if Offered = '' then
    Offered := NeedContext().ServerVariable('HTTP_X_CSRF_TOKEN');
  Result := NeedContext().CheckCsrf(Offered);
end;

function TPspController.RequestBody: string;
begin
  Result := NeedContext().RequestBody();
end;

procedure TPspController.MethodNotAllowed;
begin
  Fail(405, 'Metodo non ammesso per questo indirizzo.');
end;

function TPspController.IsApi: Boolean;
begin
  Result := FApi;
end;

procedure TPspController.MarkApi;
begin
  FApi := True;
end;

function TPspController.BearerToken: string;
var
  Given: string;
begin
  Result := '';
  Given := Trim(NeedContext().ServerVariable('HTTP_AUTHORIZATION'));
  if LowerCase(Copy(Given, 0, 7)) = 'bearer ' then
    Result := Trim(Copy(Given, 7, Length(Given) - 7));
end;

function TPspController.SecretMatches(const Given, Expected: string): Boolean;
var
  Position, Difference: Int;
begin
  Result := False;
  if (Expected = '') or (Length(Given) <> Length(Expected)) then
    Exit;
  Difference := 0;
  for Position := 0 to Length(Expected) - 1 do
    Difference := Difference or (Given[Position] xor Expected[Position]);
  Result := Difference = 0;
end;

procedure TPspController.Unauthorized(const Detail: string);
begin
  NeedContext().SetHeader('WWW-Authenticate', 'Bearer');
  Fail(401, Detail);
end;

function TPspController.WantsJson: Boolean;
begin
  if FApi then
    Exit(True);
  Result := PspWantsJson(NeedContext().ServerVariable('HTTP_ACCEPT'), NeedContext().ServerVariable('HTTP_CONTENT_TYPE'));
end;

procedure TPspController.Fail(Code: Int; const Detail: string);
begin
  NeedContext().SetStatus(Code, PspProblemTitle(Code));
  if WantsJson() then
  begin
    NeedContext().SetContentType(PspProblemType);
    NeedContext().Emit(PspProblemJson(Code, PspProblemTitle(Code), Detail));
  end
  else
  begin
    NeedContext().SetContentType('text/plain; charset=utf-8');
    NeedContext().Emit(Detail);
  end;
end;

procedure TPspController.Created(const Location: string);
begin
  NeedContext().SetStatus(201, 'Created');
  if Location <> '' then
    NeedContext().SetHeader('Location', Location);
end;

function TPspController.NotModified(const Version: string): Boolean;
var
  Tag: string;
begin
  { il validatore è un'impronta della versione: qualsiasi testo va bene, e non esce com'è }
  Tag := 'W/"' + Copy(PspTokenHash(Version), 0, 32) + '"';
  NeedContext().SetHeader('ETag', Tag);
  Result := PspNotModified(NeedContext().ServerVariable('REQUEST_METHOD'),
    NeedContext().ServerVariable('HTTP_IF_NONE_MATCH'), '', Tag, 0);
  if Result then
    NeedContext().SetStatus(304, 'Not Modified');
end;

procedure TPspController.NoContent;
begin
  NeedContext().SetStatus(204, 'No Content');
end;

procedure TPspController.Conflict(const Detail: string);
begin
  Fail(409, Detail);
end;

procedure TPspController.Unprocessable(const Detail: string);
begin
  Fail(422, Detail);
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

{ I tre tipi di corpo che un modulo di un altro sito può inviare senza chiedere permesso (CORS). }
function TPspController.SendsFormBody: Boolean;
var
  Kind: string;
begin
  Kind := LowerCase(NeedContext().ServerVariable('HTTP_CONTENT_TYPE'));
  Result := StartsStr('application/x-www-form-urlencoded', Kind) or StartsStr('multipart/form-data', Kind)
    or StartsStr('text/plain', Kind);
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
  else if FApi and (not Reads) and SendsFormBody() then
    Fail(415, 'Questo indirizzo accetta JSON (Content-Type: application/json), non i campi di un modulo.')
  else if (not Reads) and (not FApi) and PostNeedsToken() and not CsrfValid() then
    Fail(403, 'Modulo scaduto o non valido: torna indietro e ricarica la pagina.')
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
  Fail(400, 'Richiesta non valida: ' + Detail + '.');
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

procedure TPspController.SendMailLater(const Recipient, Subject, Body: string);
begin
  NeedContext().SendMailLater(Recipient, Subject, Body);
end;

function TPspController.SendMail(const Recipient, Subject, Body: string): Boolean;
begin
  Result := NeedContext().SendMail(Recipient, Subject, Body);
end;

procedure TPspController.MailHtml(const Html: string);
begin
  NeedContext().MailPrepare('Controller.MailHtml', 'mailhtml', Html, '', '');
end;

procedure TPspController.MailReplyTo(const Address: string);
begin
  NeedContext().MailPrepare('Controller.MailReplyTo', 'mailreplyto', Address, '', '');
end;

procedure TPspController.MailCc(const Address: string);
begin
  NeedContext().MailPrepare('Controller.MailCc', 'mailcc', Address, '', '');
end;

procedure TPspController.MailBcc(const Address: string);
begin
  NeedContext().MailPrepare('Controller.MailBcc', 'mailbcc', Address, '', '');
end;

procedure TPspController.MailAttach(const Name, ContentType, Content: string);
begin
  NeedContext().MailPrepare('Controller.MailAttach', 'mailattach', Name, ContentType, Content);
end;

procedure TPspController.MailAttachUpload(const Name: string);
begin
  NeedContext().MailPrepare('Controller.MailAttachUpload', 'mailattachupload', Name, '', '');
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

procedure TPspErrorHandler.Forbidden(const Detail: string);
begin
  NeedContext().SetContentType('text/plain; charset=utf-8');
  NeedContext().Emit('Accesso non consentito.');
end;

procedure TPspErrorHandler.Handle;
begin
  if FErrorCase = pecNotAllowed then
    NotAllowed(FDetail)
  else if FErrorCase = pecForbidden then
    Forbidden(FDetail)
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

function TPspBeanClass.Enums: string;
begin
  Result := '';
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

function PspSiteClassName(Target: TObject): string;
var
  Suffix: string;
begin
  Result := Target.ClassName;
  Suffix := '_Transactional';
  if (Length(Result) > Length(Suffix)) and (Copy(Result, Length(Result) - Length(Suffix), Length(Suffix)) = Suffix) then
    Result := Copy(Result, 0, Length(Result) - Length(Suffix));
end;

function ClassOfBean(Bean: TPspBean; const What: string): TPspBeanClass;
begin
  if Bean = nil then
    raise Exception.Create(What + ': manca l''oggetto');
  Result := PspBeans().FindClass(Bean.ClassName);
  { un servizio con metodi [Transactional] è la sottoclasse scritta dal generatore }
  if Result = nil then
    Result := PspBeans().FindClass(PspSiteClassName(Bean));
  if Result = nil then
    raise Exception.Create(What + ': la classe ' + Bean.ClassName + ' non è fra quelle descritte dal generatore '
      + '(la sua unità è fra quelle date a pspbeans?)');
end;

function PspBeanProperties(Bean: TPspBean): TList<TPspBeanProperty>;
begin
  Result := ClassOfBean(Bean, 'pspbean').Properties;
end;

function PspBeanPersistent(Bean: TPspBean): TList<TPspBeanProperty>;
begin
  Result := ClassOfBean(Bean, 'pspbean').PersistentProperties;
end;

function PspBeanPersistentProperty(Bean: TPspBean; const Name: string): TPspBeanProperty;
var
  Properties: TList<TPspBeanProperty>;
  Wanted: string;
  Index: Int;
begin
  Result := nil;
  Properties := PspBeanPersistent(Bean);
  Wanted := LowerCase(Name);
  for Index := 0 to Properties.Count - 1 do
    if Properties[Index].LowerName = Wanted then
      Exit(Properties[Index]);
end;

function PspBeanLoad(Bean: TPspBean; Found: TPspBeanProperty): TPspValue;
begin
  if Found.Hidden then
    Result := ClassOfBean(Bean, 'pspbean').StoredGet(Bean, Found.LowerName)
  else
    Result := PspBeanGet(Bean, Found.Name);
end;

procedure PspBeanStore(Bean: TPspBean; Found: TPspBeanProperty; const Value: TPspValue);
var
  Args: TList<TPspValue>;
begin
  if not Found.Hidden then
  begin
    PspBeanSet(Bean, Found.Name, Value);
    Exit;
  end;
  Args := TList<TPspValue>.Create();
  Args.Add(Value);
  ClassOfBean(Bean, 'pspbean').StoredSet(Bean, Found.LowerName, Args);
end;

function PspBeanNested(Bean: TPspBean): TList<TPspNestedProperty>;
begin
  Result := ClassOfBean(Bean, 'pspbean').NestedProperties;
end;

function PspBeanPersistentNested(Bean: TPspBean): TList<TPspNestedProperty>;
begin
  Result := ClassOfBean(Bean, 'pspbean').PersistentNested;
end;

function PspBeanChild(Bean: TPspBean; Found: TPspNestedProperty): TPspBean;
begin
  Result := ClassOfBean(Bean, 'pspbean').Child(Bean, Found.LowerName);
end;

function PspBeanItemCount(Bean: TPspBean; Found: TPspNestedProperty): Int;
begin
  Result := ClassOfBean(Bean, 'pspbean').ItemCount(Bean, Found.LowerName);
end;

function PspBeanItem(Bean: TPspBean; Found: TPspNestedProperty; Index: Int): TPspBean;
begin
  Result := ClassOfBean(Bean, 'pspbean').Item(Bean, Found.LowerName, Index);
end;

function TPspBeanClass.Nested: string;
begin
  Result := '';
end;

function TPspBeanClass.Stored: string;
begin
  Result := '';
end;

function TPspBeanClass.StoredGet(Bean: TPspBean; const Name: string): TPspValue;
begin
  Result := PspNone();
  PspBeanNoMember(TypeName(), Name);
end;

procedure TPspBeanClass.StoredSet(Bean: TPspBean; const Name: string; Args: TList<TPspValue>);
begin
  PspBeanNoMember(TypeName(), Name);
end;

function TPspBeanClass.Child(Bean: TPspBean; const Name: string): TPspBean;
begin
  Result := nil;
end;

procedure TPspBeanClass.SetChild(Bean: TPspBean; const Name: string; Value: TPspBean);
begin
end;

function TPspBeanClass.ItemCount(Bean: TPspBean; const Name: string): Int;
begin
  Result := 0;
end;

function TPspBeanClass.Item(Bean: TPspBean; const Name: string; Index: Int): TPspBean;
begin
  Result := nil;
end;

procedure TPspBeanClass.AddItem(Bean: TPspBean; const Name: string; Value: TPspBean);
begin
end;

{ Dalle righe «Nome=object:TClasse write» e «Nome=list:TClasse» scritte dal generatore. }
function NestedOf(const Lines: string): TList<TPspNestedProperty>;
var
  Parts: TList<String>;
  Index, Equals, Colon: Int;
  Line, Rest: string;
  Found: TPspNestedProperty;
begin
  Result := TList<TPspNestedProperty>.Create();
  Parts := SplitChar(Lines, 10);
  for Index := 0 to Parts.Count - 1 do
  begin
    Line := Parts[Index];
    Equals := Pos('=', Line);
    Colon := Pos(':', Line);
    if (Equals < 0) or (Colon < Equals) then
      Continue;
    Found := TPspNestedProperty.Create();
    Found.Name := Copy(Line, 0, Equals);
    Found.LowerName := LowerCase(Found.Name);
    Found.IsList := Copy(Line, Equals + 1, Colon - Equals - 1) = 'list';
    Rest := Copy(Line, Colon + 1, Length(Line) - Colon - 1);
    Found.Hidden := EndsStr(' hidden', Rest);
    if Found.Hidden then
      Rest := Copy(Rest, 0, Length(Rest) - 7);
    Found.Writable := EndsStr(' write', Rest);
    if Found.Writable then
      Rest := Copy(Rest, 0, Length(Rest) - 6);
    Found.TypeName := Rest;
    Result.Add(Found);
  end;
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
  FCors := TList<TPspCorsRule>.Create();
  FSecurity := TList<TPspSecurityRule>.Create();
  FDefaultSecurity := TPspSecurityRule.Create();
  FCache := TList<TPspCacheRule>.Create();
  FBodyETags := TList<string>.Create();
  FDefaultSecurity.Path := '/';
  FDefaultSecurity.Frame := 'DENY';
  FDefaultSecurity.Referrer := 'strict-origin-when-cross-origin';
  FDefaultSecurity.Opener := 'same-origin';
  FProtections := TList<TPspProtectRule>.Create();
  FAuthNumber := -1;
  FMigrationDbs := TList<String>.Create();
  FMigrationDrivers := TList<String>.Create();
  FMigrationFolders := TList<String>.Create();
  FClassByName := TDictionary<string, TPspBeanClass>.Create();
  FClassByLowerName := TDictionary<string, TPspBeanClass>.Create();
  FWirings := TDictionary<string, TPspWiring>.Create();
  FWiringList := TList<TPspWiring>.Create();
  FDefinitions := TList<TPspBeanDefinition>.Create();
  FPlanByClass := TDictionary<string, Int>.Create();
  FPlanDefinitions := TList<TPspBeanDefinition>.Create();
  FSingletons := TList<TObject>.Create();
  FHealthChecks := TList<TPspBeanDefinition>.Create();
  FJobs := TList<TPspJobEntry>.Create();
  FDefiningJob := False;
  FJobQueueDb := '';
  FHasPlans := False;
  FDefaultAutowire := False;
  FResolved := False;
  FRequestSlots := 0;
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
var
  Kept: TList<TPspBeanProperty>;
  Index: Int;
begin
  if FindClass(BeanClass.TypeName()) <> nil then
    raise Exception.Create('pspbean: la classe ' + BeanClass.TypeName() + ' è descritta due volte');
  BeanClass.Properties := PropertiesOf(BeanClass.Declarations());
  BeanClass.PersistentNested := NestedOf(BeanClass.Nested());
  BeanClass.NestedProperties := TList<TPspNestedProperty>.Create();
  for Index := 0 to BeanClass.PersistentNested.Count - 1 do
    if not BeanClass.PersistentNested[Index].Hidden then
      BeanClass.NestedProperties.Add(BeanClass.PersistentNested[Index]);
  BeanClass.PersistentProperties := TList<TPspBeanProperty>.Create();
  for Index := 0 to BeanClass.Properties.Count - 1 do
    BeanClass.PersistentProperties.Add(BeanClass.Properties[Index]);
  Kept := PropertiesOf(BeanClass.Stored());
  for Index := 0 to Kept.Count - 1 do
  begin
    Kept[Index].Hidden := True;
    BeanClass.PersistentProperties.Add(Kept[Index]);
  end;
  for Index := 0 to BeanClass.PersistentProperties.Count - 1 do
    BeanClass.PersistentProperties[Index].IsEnum :=
      Pos(' ' + BeanClass.PersistentProperties[Index].LowerName + ' ', BeanClass.Enums()) >= 0;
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

function TPspBeanRegistry.ClassCount: Int;
begin
  Result := FClasses.Count;
end;

function TPspBeanRegistry.ClassAt(Index: Int): TPspBeanClass;
begin
  Result := FClasses[Index];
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

procedure TPspBeanRegistry.MarkApi;
begin
  CheckOpen('PspBeans.MarkApi');
  if FControllers.Count = 0 then
    raise Exception.Create('PspBeans.MarkApi: nessun indirizzo registrato');
  FControllers[FControllers.Count - 1].Api := True;
end;

function TPspCorsRule.Allows(const Origin: string): Boolean;
var
  Index: Int;
begin
  Result := Any;
  for Index := 0 to Origins.Count - 1 do
    if Origins[Index] = Origin then
      Result := True;
end;

procedure TPspBeanRegistry.AddCors(const Path, Origins, Methods, Headers: string; MaxAge: Int);
var
  Rule: TPspCorsRule;
  Parts: TList<String>;
  Index: Int;
  Origin: string;
begin
  CheckOpen('PspBeans.AddCors');
  if (Path = '') or (Path[0] <> 47) then
    raise Exception.Create('PspBeans.AddCors: l''indirizzo comincia con «/»: ' + Path);
  Rule := TPspCorsRule.Create();
  Rule.Path := Path;
  if (Length(Path) > 1) and EndsStr('/', Path) then
    Rule.Path := Copy(Path, 0, Length(Path) - 1);
  Rule.Methods := Methods;
  Rule.Headers := Headers;
  Rule.MaxAge := MaxAge;
  Rule.Origins := TList<String>.Create();
  Parts := SplitChar(ReplaceAll(Origins, ',', ' '), 32);
  for Index := 0 to Parts.Count - 1 do
  begin
    Origin := Trim(Parts[Index]);
    if Origin = '' then
      Continue;
    if Origin = '*' then
      Rule.Any := True
    else if (not StartsStr('https://', Origin) and not StartsStr('http://', Origin)) or EndsStr('/', Origin)
      or (Pos('/', Copy(Origin, 8, Length(Origin) - 8)) >= 0) then
      raise Exception.Create('PspBeans.AddCors: un''origine è «*» oppure schema e nome, senza barra in fondo '
        + '(https://app.example.it): ' + Origin)
    else
      Rule.Origins.Add(Origin);
  end;
  if not Rule.Any and (Rule.Origins.Count = 0) then
    raise Exception.Create('PspBeans.AddCors: manca l''origine ammessa');
  if MaxAge < 0 then
    raise Exception.Create('PspBeans.AddCors: i secondi non sono negativi');
  FCors.Add(Rule);
end;

{ Vero se Path è Base o sta sotto Base ('/admin' copre '/admin' e '/admin/ordini', non '/administrator'). }
function PathUnder(const Path, Base: string): Boolean;
begin
  Result := (Base = '/') or (Path = Base) or (Copy(Path, 0, Length(Base) + 1) = Base + '/');
end;

function TPspProtectRule.Covers(const RequestPath, Method: string): Boolean;
var
  Index: Int;
  Wanted: string;
begin
  Result := PathUnder(RequestPath, Path) and ((Login = '') or (RequestPath <> Login));
  if Result and (Methods.Count > 0) then
  begin
    Wanted := Method;
    if Wanted = 'HEAD' then
      Wanted := 'GET';
    Result := False;
    for Index := 0 to Methods.Count - 1 do
      if Methods[Index] = Wanted then
        Result := True;
  end;
  if Result then
    for Index := 0 to Open.Count - 1 do
      if PathUnder(RequestPath, Open[Index]) then
        Exit(False);
end;

{ Un indirizzo del file del sito: comincia con «/», sta su una riga, senza la barra in fondo. }
function CleanAddress(const What, Address: string): string;
begin
  if (Address = '') or (Address[0] <> 47) or (Pos(#13, Address) >= 0) or (Pos(#10, Address) >= 0)
    or (Pos(' ', Address) >= 0) or (Copy(Address, 0, 2) = '//') then
    raise Exception.Create('PspBeans.AddProtection: ' + What + ' comincia con una sola «/» e non ha spazi: ' + Address);
  Result := Address;
  if (Length(Result) > 1) and EndsStr('/', Result) then
    Result := Copy(Result, 0, Length(Result) - 1);
end;

procedure TPspBeanRegistry.AddProtection(const Path, Roles, Login, Open, Methods, Scopes: string);
var
  Rule: TPspProtectRule;
  Parts: TList<String>;
  Index: Int;
  Word: string;
begin
  CheckOpen('PspBeans.AddProtection');
  Rule := TPspProtectRule.Create();
  Rule.Path := CleanAddress('l''indirizzo', Path);
  Rule.Login := '';
  if Login <> '' then
    Rule.Login := CleanAddress('l''indirizzo d''accesso', Login);
  Rule.Roles := TList<String>.Create();
  Parts := SplitChar(ReplaceAll(Roles, ',', ' '), 32);
  for Index := 0 to Parts.Count - 1 do
    if Trim(Parts[Index]) <> '' then
      Rule.Roles.Add(LowerCase(Trim(Parts[Index])));
  Rule.Open := TList<String>.Create();
  Parts := SplitChar(ReplaceAll(Open, ',', ' '), 32);
  for Index := 0 to Parts.Count - 1 do
    if Trim(Parts[Index]) <> '' then
      Rule.Open.Add(CleanAddress('un indirizzo che resta aperto', Trim(Parts[Index])));
  Rule.Methods := TList<String>.Create();
  Parts := SplitChar(ReplaceAll(Methods, ',', ' '), 32);
  for Index := 0 to Parts.Count - 1 do
  begin
    Word := UpperCase(Trim(Parts[Index]));
    if Word = '' then
      Continue;
    if Pos(' ' + Word + ' ', ' GET POST PUT PATCH DELETE ') < 0 then
      raise Exception.Create('PspBeans.AddProtection: un metodo è GET, POST, PUT, PATCH o DELETE, non «' + Trim(Parts[Index]) + '»');
    Rule.Methods.Add(Word);
  end;
  Rule.Scopes := TList<String>.Create();
  Parts := SplitChar(ReplaceAll(Scopes, ',', ' '), 32);
  for Index := 0 to Parts.Count - 1 do
    if Trim(Parts[Index]) <> '' then
      Rule.Scopes.Add(LowerCase(Trim(Parts[Index])));
  FProtections.Add(Rule);
end;

function TPspBeanRegistry.ProtectionCount: Int;
begin
  Result := FProtections.Count;
end;

function TPspBeanRegistry.ProtectionAt(Index: Int): TPspProtectRule;
begin
  Result := FProtections[Index];
end;

function TPspBeanRegistry.AuthBean(Context: TPspBeanContext): TObject;
begin
  Result := nil;
  if FAuthNumber >= 0 then
    Result := ObtainBean(FAuthNumber, Context);
end;

procedure TPspBeanRegistry.AddMigrations(const Db, Folder: string; const Driver: string = '');
var
  Index: Int;
begin
  CheckOpen('PspBeans.AddMigrations');
  if (Db = '') or (Folder = '') then
    raise Exception.Create('PspBeans.AddMigrations: servono il nome della base di dati e la cartella');
  if (Driver <> '') and not PspValidDbDriver(Driver) then
    raise Exception.Create('PspBeans.AddMigrations: driver sconosciuto «' + Driver
      + '» (ammessi: sqlite, postgres, mysql; per MariaDB è mysql)');
  for Index := 0 to FMigrationDbs.Count - 1 do
    if (LowerCase(FMigrationDbs[Index]) = LowerCase(Db)) and (FMigrationDrivers[Index] = Driver) then
    begin
      if Driver = '' then
        raise Exception.Create('PspBeans.AddMigrations: le migrazioni della base «' + Db + '» sono già dichiarate');
      raise Exception.Create('PspBeans.AddMigrations: le migrazioni della base «' + Db + '» per il driver ' + Driver
        + ' sono già dichiarate');
    end;
  FMigrationDbs.Add(Db);
  FMigrationDrivers.Add(Driver);
  FMigrationFolders.Add(Folder);
end;

function TPspBeanRegistry.MigrationCount: Int;
begin
  Result := FMigrationDbs.Count;
end;

function TPspBeanRegistry.MigrationDb(Index: Int): string;
begin
  Result := FMigrationDbs[Index];
end;

function TPspBeanRegistry.MigrationDriver(Index: Int): string;
begin
  Result := FMigrationDrivers[Index];
end;

function TPspBeanRegistry.MigrationFolder(Index: Int): string;
begin
  Result := FMigrationFolders[Index];
end;

function TPspBeanRegistry.MigrationFolderFor(const Db, Driver: string): string;
var
  Index: Int;
  Others: string;
begin
  Result := '';
  Others := '';
  for Index := 0 to FMigrationDbs.Count - 1 do
  begin
    if LowerCase(FMigrationDbs[Index]) <> LowerCase(Db) then
      Continue;
    if FMigrationDrivers[Index] = Driver then
      Exit(FMigrationFolders[Index]);
    if FMigrationDrivers[Index] = '' then
      Result := FMigrationFolders[Index]
    else if Others = '' then
      Others := FMigrationDrivers[Index]
    else
      Others := Others + ', ' + FMigrationDrivers[Index];
  end;
  if (Result = '') and (Others <> '') then
    raise Exception.Create('<migrations>: la base «' + Db + '» usa il driver ' + Driver
      + ', ma ci sono cartelle di migrazioni solo per: ' + Others + ' (serve un elemento con driver="' + Driver
      + '", o uno senza driver)');
end;

{ Il valore di un attributo di <security> com'è nella risposta: Unset se non è scritto (si eredita). }
const
  PspSecurityUnset = #1;

function Covers(const Shorter, Longer: string): Boolean;
begin
  Result := (Shorter = '/') or (Longer = Shorter) or (Copy(Longer, 0, Length(Shorter) + 1) = Shorter + '/');
end;

{ Una Content-Security-Policy scritta nel file del sito: Unset se manca, '' se è off, altrimenti il
  testo, che va nell'intestazione com'è: su una riga, in ASCII, ogni direttiva col suo nome. }
function CspGiven(const Policy, Attribute: string): string;
var
  Parts: TList<String>;
  Directive: string;
  Index, Position: Int;
begin
  if Policy = '' then
    Exit(PspSecurityUnset);
  Result := Trim(Policy);
  if Result = 'off' then
    Exit('');
  for Position := 0 to Length(Result) - 1 do
    if (Result[Position] < 32) or (Result[Position] > 126) then
      raise Exception.Create('PspBeans.AddSecurity: ' + Attribute + ' sta su una riga, in caratteri ASCII');
  Parts := SplitChar(Result, 59);
  for Index := 0 to Parts.Count - 1 do
  begin
    Directive := Trim(Parts[Index]);
    if (Directive = '') and (Index = Parts.Count - 1) and (Index > 0) then
      Continue;
    Position := 0;
    while (Position < Length(Directive)) and (((Directive[Position] >= 97) and (Directive[Position] <= 122)) or (Directive[Position] = 45)) do
      Position := Position + 1;
    if (Position = 0) or ((Position < Length(Directive)) and (Directive[Position] <> 32)) then
      raise Exception.Create('PspBeans.AddSecurity: ' + Attribute + ': una direttiva comincia col suo nome (default-src, '
        + 'script-src…), non «' + Directive + '»');
  end;
end;

procedure TPspBeanRegistry.AddSecurity(const Path, Frame, Referrer, Opener, Csp, CspReportOnly: string);
const
  ReferrerPolicies = ' no-referrer no-referrer-when-downgrade origin origin-when-cross-origin same-origin strict-origin '
    + 'strict-origin-when-cross-origin unsafe-url ';
  OpenerPolicies = ' same-origin same-origin-allow-popups unsafe-none ';
var
  Rule, Other, Parent: TPspSecurityRule;
  Index, Inner: Int;
begin
  CheckOpen('PspBeans.AddSecurity');
  if (Path = '') or (Path[0] <> 47) then
    raise Exception.Create('PspBeans.AddSecurity: l''indirizzo comincia con «/»: ' + Path);
  Rule := TPspSecurityRule.Create();
  Rule.Path := Path;
  if (Length(Path) > 1) and EndsStr('/', Path) then
    Rule.Path := Copy(Path, 0, Length(Path) - 1);
  for Index := 0 to FSecurity.Count - 1 do
    if FSecurity[Index].Path = Rule.Path then
      raise Exception.Create('PspBeans.AddSecurity: l''indirizzo ' + Rule.Path + ' ha già la sua regola');
  case Frame of
    '': Rule.GivenFrame := PspSecurityUnset;
    'deny': Rule.GivenFrame := 'DENY';
    'sameorigin': Rule.GivenFrame := 'SAMEORIGIN';
    'allow': Rule.GivenFrame := '';
  else
    raise Exception.Create('PspBeans.AddSecurity: frame è deny, sameorigin oppure allow, non «' + Frame + '»');
  end;
  if Referrer = '' then
    Rule.GivenReferrer := PspSecurityUnset
  else if Referrer = 'off' then
    Rule.GivenReferrer := ''
  else if (Pos(' ', Referrer) < 0) and (Pos(' ' + Referrer + ' ', ReferrerPolicies) >= 0) then
    Rule.GivenReferrer := Referrer
  else
    raise Exception.Create('PspBeans.AddSecurity: referrer è off oppure una politica di Referrer-Policy '
      + '(no-referrer, same-origin, strict-origin-when-cross-origin…), non «' + Referrer + '»');
  if Opener = '' then
    Rule.GivenOpener := PspSecurityUnset
  else if Opener = 'off' then
    Rule.GivenOpener := ''
  else if (Pos(' ', Opener) < 0) and (Pos(' ' + Opener + ' ', OpenerPolicies) >= 0) then
    Rule.GivenOpener := Opener
  else
    raise Exception.Create('PspBeans.AddSecurity: opener è off, same-origin, same-origin-allow-popups oppure '
      + 'unsafe-none, non «' + Opener + '»');
  Rule.GivenCsp := CspGiven(Csp, 'csp');
  Rule.GivenCspReportOnly := CspGiven(CspReportOnly, 'csp-report-only');
  { in ordine di lunghezza dell'indirizzo: così chi eredita trova già fatto chi sta sopra, in
    qualunque ordine il file le scriva }
  Index := 0;
  while (Index < FSecurity.Count) and (Length(FSecurity[Index].Path) <= Length(Rule.Path)) do
    Index := Index + 1;
  FSecurity.Insert(Index, Rule);
  for Index := 0 to FSecurity.Count - 1 do
  begin
    Other := FSecurity[Index];
    Parent := FDefaultSecurity;
    for Inner := 0 to Index - 1 do
      if Covers(FSecurity[Inner].Path, Other.Path) then
        Parent := FSecurity[Inner];
    Other.Frame := Other.GivenFrame;
    if Other.Frame = PspSecurityUnset then
      Other.Frame := Parent.Frame;
    Other.Referrer := Other.GivenReferrer;
    if Other.Referrer = PspSecurityUnset then
      Other.Referrer := Parent.Referrer;
    Other.Opener := Other.GivenOpener;
    if Other.Opener = PspSecurityUnset then
      Other.Opener := Parent.Opener;
    Other.Csp := Other.GivenCsp;
    if Other.Csp = PspSecurityUnset then
      Other.Csp := Parent.Csp;
    Other.CspReportOnly := Other.GivenCspReportOnly;
    if Other.CspReportOnly = PspSecurityUnset then
      Other.CspReportOnly := Parent.CspReportOnly;
  end;
end;

procedure TPspBeanRegistry.SetHsts(Seconds: Int; SubDomains: Boolean);
begin
  CheckOpen('PspBeans.SetHsts');
  if Seconds < 0 then
    raise Exception.Create('PspBeans.SetHsts: i secondi non sono negativi');
  if FHsts <> '' then
    raise Exception.Create('PspBeans.SetHsts: già impostata');
  FHsts := 'max-age=' + IntToStr(Seconds);
  if SubDomains then
    FHsts := FHsts + '; includeSubDomains';
end;

function TPspBeanRegistry.Hsts: string;
begin
  Result := FHsts;
end;

procedure TPspBeanRegistry.AddCache(const Path: string; MaxAge: Int; Immutable: Boolean);
var
  Rule: TPspCacheRule;
  Index: Int;
begin
  CheckOpen('PspBeans.AddCache');
  if (Path = '') or (Path[0] <> 47) then
    raise Exception.Create('PspBeans.AddCache: l''indirizzo comincia con «/»: ' + Path);
  if MaxAge < 0 then
    raise Exception.Create('PspBeans.AddCache: i secondi non sono negativi');
  if Immutable and (MaxAge = 0) then
    raise Exception.Create('PspBeans.AddCache: immutable vuole una durata (max-age oltre 0)');
  Rule := TPspCacheRule.Create();
  Rule.Path := Path;
  if (Length(Path) > 1) and (Path[Length(Path) - 1] = 47) then
    Rule.Path := Copy(Path, 0, Length(Path) - 1);
  for Index := 0 to FCache.Count - 1 do
    if FCache[Index].Path = Rule.Path then
      raise Exception.Create('PspBeans.AddCache: l''indirizzo ' + Rule.Path + ' ha già la sua regola');
  if MaxAge = 0 then
    Rule.Control := 'no-cache'
  else
  begin
    Rule.Control := 'max-age=' + IntToStr(MaxAge);
    if Immutable then
      Rule.Control := Rule.Control + ', immutable';
  end;
  { in ordine di lunghezza: l'ultima che copre un indirizzo è la più precisa }
  Index := 0;
  while (Index < FCache.Count) and (Length(FCache[Index].Path) <= Length(Rule.Path)) do
    Inc(Index);
  FCache.Insert(Index, Rule);
end;

procedure TPspBeanRegistry.AddBodyETag(const Path: string);
var
  Clean: string;
  Index: Int;
begin
  CheckOpen('PspBeans.AddBodyETag');
  if (Path = '') or (Path[0] <> 47) then
    raise Exception.Create('PspBeans.AddBodyETag: l''indirizzo comincia con «/»: ' + Path);
  Clean := Path;
  if (Length(Path) > 1) and (Path[Length(Path) - 1] = 47) then
    Clean := Copy(Path, 0, Length(Path) - 1);
  for Index := 0 to FBodyETags.Count - 1 do
    if FBodyETags[Index] = Clean then
      raise Exception.Create('PspBeans.AddBodyETag: l''indirizzo ' + Clean + ' c''è già');
  FBodyETags.Add(Clean);
end;

function TPspBeanRegistry.HasBodyETag(const Path: string): Boolean;
var
  Index: Int;
begin
  Result := False;
  for Index := 0 to FBodyETags.Count - 1 do
    if Covers(FBodyETags[Index], Path) then
      Exit(True);
end;

function TPspBeanRegistry.FindCache(const Path: string): string;
var
  Index: Int;
begin
  Result := '';
  for Index := 0 to FCache.Count - 1 do
    if Covers(FCache[Index].Path, Path) then
      Result := FCache[Index].Control;
end;

function TPspBeanRegistry.FindSecurity(const Path: string): TPspSecurityRule;
var
  Index: Int;
begin
  { le regole sono in ordine di lunghezza: l'ultima che copre l'indirizzo è la più precisa }
  Result := FDefaultSecurity;
  for Index := 0 to FSecurity.Count - 1 do
    if Covers(FSecurity[Index].Path, Path) then
      Result := FSecurity[Index];
end;

function TPspBeanRegistry.FindCors(const Path: string): TPspCorsRule;
var
  Index: Int;
begin
  Result := nil;
  for Index := 0 to FCors.Count - 1 do
    if (FCors[Index].Path = '/') or (Path = FCors[Index].Path)
      or (Copy(Path, 0, Length(FCors[Index].Path) + 1) = FCors[Index].Path + '/') then
      Exit(FCors[Index]);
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

{ ---------- il file del sito: classi per nome, oggetti dichiarati ---------- }

function TPspHealthCheck.UploadFolder: string;
begin
  Result := PspUploadFolder;
end;

function TPspHealthCheck.FolderWritable(const Folder: string): Boolean;
var
  Path: string;
begin
  if Folder = '' then
    Exit(False);
  Path := Folder + #0;
  { 3 = W_OK + X_OK: scrivere nella cartella e attraversarla }
  Result := c_access(PChar(Path), 3) = 0;
end;

function TPspHealthCheck.Check: string;
begin
  Result := '';
end;

procedure TPspJob.Run;
begin
end;

function TPspJob.MailEnabled: Boolean;
begin
  Result := NeedContext().MailEnabled();
end;

function TPspJob.SendMail(const Recipient, Subject, Body: string): Boolean;
begin
  Result := NeedContext().SendMail(Recipient, Subject, Body);
end;

procedure TPspJob.SendMailLater(const Recipient, Subject, Body: string);
begin
  NeedContext().SendMailLater(Recipient, Subject, Body);
end;

procedure TPspJob.MailHtml(const Html: string);
begin
  NeedContext().MailPrepare('MailHtml', 'mailhtml', Html, '', '');
end;

procedure TPspJob.MailReplyTo(const Address: string);
begin
  NeedContext().MailPrepare('MailReplyTo', 'mailreplyto', Address, '', '');
end;

procedure TPspJob.MailCc(const Address: string);
begin
  NeedContext().MailPrepare('MailCc', 'mailcc', Address, '', '');
end;

procedure TPspJob.MailBcc(const Address: string);
begin
  NeedContext().MailPrepare('MailBcc', 'mailbcc', Address, '', '');
end;

procedure TPspJob.MailAttach(const Name, ContentType, Content: string);
begin
  NeedContext().MailPrepare('MailAttach', 'mailattach', Name, ContentType, Content);
end;

function TPspJob.Stopping: Boolean;
begin
  Result := (Context <> nil) and Context.Stopping();
end;

function TPspWiring.ControllerClass: TPspControllerClass;
begin
  Result := TPspController;
end;

function TPspWiring.InterceptorClass: TPspInterceptorClass;
begin
  Result := TPspInterceptor;
end;

function TPspWiring.ErrorHandlerClass: TPspErrorHandlerClass;
begin
  Result := TPspErrorHandler;
end;

procedure TPspBeanDefinition.SetProperty(const Name, Text: string; IsReference: Boolean);
begin
  Names.Add(Name);
  Texts.Add(Text);
  AreReferences.Add(IsReference);
end;

function PspWiringInteger(const Text: string): Int64;
var
  Index, Start: Int;
begin
  Result := 0;
  Start := 0;
  if (Text <> '') and (Text[0] = 45) then
    Start := 1;
  if (Length(Text) = Start) or (Length(Text) - Start > 18) then
    raise Exception.Create('«' + Text + '» non è un numero intero');
  for Index := Start to Length(Text) - 1 do
  begin
    if (Text[Index] < 48) or (Text[Index] > 57) then
      raise Exception.Create('«' + Text + '» non è un numero intero');
    Result := Result * 10 + (Text[Index] - 48);
  end;
  if Start = 1 then
    Result := -Result;
end;

function PspWiringFloat(const Text: string): Float64;
var
  Number: Float64;
begin
  { in una variabile sua: l'indirizzo di Result ferma il compilatore }
  Number := 0;
  if (Text = '') or not PspParseFloat(Text, Number) then
    raise Exception.Create('«' + Text + '» non è un numero (col punto)');
  Result := Number;
end;

function PspWiringBoolean(const Text: string): Boolean;
begin
  if Text = 'true' then
    Exit(True);
  if Text = 'false' then
    Exit(False);
  raise Exception.Create('«' + Text + '» non è true né false');
end;

const
  WiringHint = ' non è fra quelle descritte dal generatore (deriva da TPspController, TPspInterceptor, '
    + 'TPspErrorHandler, TPspDao o TPspService? la sua unità è fra quelle date a pspbeans?)';

procedure TPspBeanRegistry.ProvideWiring(Wiring: TPspWiring);
begin
  if FindWiring(Wiring.TypeName()) <> nil then
    raise Exception.Create('pspbean: la classe ' + Wiring.TypeName() + ' è descritta due volte');
  FWirings.Add(LowerCase(Wiring.TypeName()), Wiring);
  FWiringList.Add(Wiring);
end;

function TPspBeanRegistry.FindWiring(const TypeName: string): TPspWiring;
begin
  Result := nil;
  if not FWirings.TryGetValue(LowerCase(TypeName), Result) then
    Result := nil;
end;

procedure TPspBeanRegistry.AddControllerByName(const Pattern, TypeName: string);
var
  Wiring: TPspWiring;
begin
  Wiring := FindWiring(TypeName);
  if Wiring = nil then
    raise Exception.Create('la classe ' + TypeName + WiringHint);
  if Wiring.Kind() <> wkController then
    raise Exception.Create('la classe ' + Wiring.TypeName() + ' non è un controller (non deriva da TPspController)');
  AddController(Pattern, Wiring.ControllerClass());
end;

procedure TPspBeanRegistry.AddInterceptorByName(const Path, TypeName: string);
var
  Wiring: TPspWiring;
begin
  CheckOpen('PspBeans.AddInterceptor');
  Wiring := FindWiring(TypeName);
  if Wiring = nil then
    raise Exception.Create('la classe ' + TypeName + WiringHint);
  if Wiring.Kind() <> wkInterceptor then
    raise Exception.Create('la classe ' + Wiring.TypeName() + ' non è un intercettore (non deriva da TPspInterceptor)');
  if Path = '' then
    AddInterceptor(Wiring.InterceptorClass())
  else
    AddInterceptorFor(Path, Wiring.InterceptorClass());
end;

procedure TPspBeanRegistry.SetErrorHandlerByName(const TypeName: string);
var
  Wiring: TPspWiring;
begin
  Wiring := FindWiring(TypeName);
  if Wiring = nil then
    raise Exception.Create('la classe ' + TypeName + WiringHint);
  if Wiring.Kind() <> wkErrorHandler then
    raise Exception.Create('la classe ' + Wiring.TypeName() + ' non è una classe degli errori (non deriva da TPspErrorHandler)');
  SetErrorHandler(Wiring.ErrorHandlerClass());
end;

function TPspBeanRegistry.FindDefinition(const Id: string): TPspBeanDefinition;
var
  Index: Int;
  Wanted: string;
begin
  Result := nil;
  if Id = '' then
    Exit;
  Wanted := LowerCase(Id);
  for Index := 0 to FDefinitions.Count - 1 do
    if LowerCase(FDefinitions[Index].Id) = Wanted then
      Exit(FDefinitions[Index]);
end;

function TPspBeanRegistry.DefineBean(const Id, TypeName, Scope: string; Autowire: Boolean): TPspBeanDefinition;
var
  Wiring: TPspWiring;
  Index: Int;
  Lives: Boolean;
begin
  CheckOpen('PspBeans.DefineBean');
  Wiring := FindWiring(TypeName);
  if Wiring = nil then
    raise Exception.Create('la classe ' + TypeName + WiringHint);
  Lives := (Wiring.Kind() = wkDao) or (Wiring.Kind() = wkService);
  if Lives then
  begin
    if Id = '' then
      raise Exception.Create('manca l''id: è il nome con cui gli altri chiedono un ' + Wiring.TypeName());
    if FindDefinition(Id) <> nil then
      raise Exception.Create('c''è già un oggetto con id «' + Id + '»');
    if (Scope <> '') and (Scope <> 'request') and (Scope <> 'singleton') then
      raise Exception.Create('scope è request (uno per richiesta) oppure singleton (uno per tutto il server), non «'
        + Scope + '»');
    if (Scope = 'singleton') and (Pos(' tpspauth ', Wiring.Lineage()) >= 0) then
      raise Exception.Create(Wiring.TypeName() + ' dice chi è entrato in una richiesta: non può essere singleton');
    if (Scope <> 'singleton') and (Pos(' tpsphealthcheck ', Wiring.Lineage()) >= 0) then
      raise Exception.Create(Wiring.TypeName() + ' è un controllo dello stato di salute: vive fuori dalle richieste, '
        + 'va dichiarato con scope="singleton"');
    if (Pos(' tpspjob ', Wiring.Lineage()) >= 0) and not FDefiningJob then
      raise Exception.Create(Wiring.TypeName() + ' è un lavoro in sottofondo: si dichiara con <job id="…" class="…" '
        + 'every="…"/>, non con <bean>');
    if (Scope = 'singleton') and (Wiring.Kind() = wkDao) then
      raise Exception.Create(Wiring.TypeName() + ' è un DAO: lavora sulla base di dati di una richiesta, non può '
        + 'essere singleton');
  end
  else
  begin
    if (Id <> '') or (Scope <> '') then
      raise Exception.Create(Wiring.TypeName() + ' nasce a ogni richiesta e nessuno lo riceve: non ha né id né scope');
    for Index := 0 to FDefinitions.Count - 1 do
      if FDefinitions[Index].Wiring = Wiring then
        raise Exception.Create('la classe ' + Wiring.TypeName() + ' è dichiarata due volte');
  end;
  Result := TPspBeanDefinition.Create();
  Result.Id := Id;
  Result.Wiring := Wiring;
  Result.Singleton := Scope = 'singleton';
  Result.Autowire := Autowire;
  Result.Names := TList<String>.Create();
  Result.Texts := TList<String>.Create();
  Result.AreReferences := TList<Boolean>.Create();
  Result.PlanNames := TList<String>.Create();
  Result.PlanValues := TList<String>.Create();
  Result.PlanBeans := TList<TPspBeanDefinition>.Create();
  Result.PlanIndexes := TList<Int>.Create();
  Result.Number := -1;
  Result.Plan := -1;
  Result.Slot := -1;
  Result.State := 0;
  FDefinitions.Add(Result);
end;

procedure TPspBeanRegistry.SetDefaultAutowire(Value: Boolean);
begin
  CheckOpen('PspBeans.SetDefaultAutowire');
  FDefaultAutowire := Value;
end;

{ Come chiamare un oggetto dichiarato nei messaggi: il suo id, o la classe se non ne ha. }
function DefinitionTitle(Definition: TPspBeanDefinition): string;
begin
  if Definition.Id <> '' then
    Result := '«' + Definition.Id + '» (' + Definition.Wiring.TypeName() + ')'
  else
    Result := Definition.Wiring.TypeName();
end;

{ Dalle proprietà scritte nel file e da quelle della classe a ciò che va riempito: ogni nome
  esiste, un riferimento è del tipo giusto, un valore ha la forma del suo tipo. Poi, con
  Autowire, le proprietà rimaste che hanno un solo candidato. }
procedure TPspBeanRegistry.PlanDefinition(Definition: TPspBeanDefinition);
var
  Lines: TList<String>;
  PropertyNames, PropertyKinds: TList<String>;
  Line, Lower, Kind, Wanted, Title, Candidates: string;
  Index, Other, Position, Found: Int;
  Target, Candidate: TPspBeanDefinition;
  Planned: Boolean;
begin
  Title := DefinitionTitle(Definition);
  PropertyNames := TList<String>.Create();
  PropertyKinds := TList<String>.Create();
  Lines := SplitLines(Definition.Wiring.Properties());
  for Index := 0 to Lines.Count - 1 do
  begin
    Line := Lines[Index];
    Position := Pos('=', Line);
    if Position < 0 then
      Continue;
    PropertyNames.Add(Copy(Line, 0, Position));
    PropertyKinds.Add(Copy(Line, Position + 1, Length(Line) - Position - 1));
  end;
  for Index := 0 to Definition.Names.Count - 1 do
  begin
    Lower := LowerCase(Definition.Names[Index]);
    Found := -1;
    for Other := 0 to PropertyNames.Count - 1 do
      if LowerCase(PropertyNames[Other]) = Lower then
        Found := Other;
    if Found < 0 then
      raise Exception.Create(Title + ' non ha una proprietà published scrivibile «' + Definition.Names[Index] + '»');
    for Other := 0 to Definition.PlanNames.Count - 1 do
      if Definition.PlanNames[Other] = Lower then
        raise Exception.Create(Title + ': la proprietà «' + Definition.Names[Index] + '» è scritta due volte');
    Kind := PropertyKinds[Found];
    if Definition.AreReferences[Index] then
    begin
      if not StartsStr('object:', Kind) then
        raise Exception.Create(Title + ': la proprietà «' + PropertyNames[Found] + '» è un valore (' + Kind
          + '): si scrive con value, non con ref');
      Wanted := Copy(Kind, 7, Length(Kind) - 7);
      Target := FindDefinition(Definition.Texts[Index]);
      if Target = nil then
        raise Exception.Create(Title + ': la proprietà «' + PropertyNames[Found] + '» chiede «' + Definition.Texts[Index]
          + '», ma nessun oggetto ha quell''id');
      if Pos(' ' + LowerCase(Wanted) + ' ', Target.Wiring.Lineage()) < 0 then
        raise Exception.Create(Title + ': la proprietà «' + PropertyNames[Found] + '» è un ' + Wanted + ', e '
          + DefinitionTitle(Target) + ' non lo è');
      if Definition.Singleton and not Target.Singleton then
        raise Exception.Create(Title + ' è singleton e non può tenere ' + DefinitionTitle(Target)
          + ', che vive una richiesta sola');
      Definition.PlanNames.Add(Lower);
      Definition.PlanBeans.Add(Target);
      Definition.PlanValues.Add('');
      Definition.PlanIndexes.Add(Found);
    end
    else
    begin
      if StartsStr('object:', Kind) then
        raise Exception.Create(Title + ': la proprietà «' + PropertyNames[Found] + '» è un oggetto ('
          + Copy(Kind, 7, Length(Kind) - 7) + '): si scrive con ref, non con value');
      try
        if Kind = 'integer' then
          PspWiringInteger(Definition.Texts[Index])
        else if Kind = 'float' then
          PspWiringFloat(Definition.Texts[Index])
        else if Kind = 'boolean' then
          PspWiringBoolean(Definition.Texts[Index]);
      except
        on E: Exception do
          raise Exception.Create(Title + ': la proprietà «' + PropertyNames[Found] + '»: ' + E.Message);
      end;
      Definition.PlanNames.Add(Lower);
      Definition.PlanBeans.Add(nil);
      Definition.PlanValues.Add(Definition.Texts[Index]);
      Definition.PlanIndexes.Add(Found);
    end;
  end;
  { le proprietà oggetto che il file non nomina: con Autowire l'unico oggetto del loro tipo; una
    che resta vuota ferma l'avvio (alla prima richiesta sarebbe un nil usato: cade il programma) }
  for Index := 0 to PropertyNames.Count - 1 do
  begin
    Kind := PropertyKinds[Index];
    if not StartsStr('object:', Kind) then
      Continue;
    Lower := LowerCase(PropertyNames[Index]);
    Planned := False;
    for Other := 0 to Definition.PlanNames.Count - 1 do
      if Definition.PlanNames[Other] = Lower then
        Planned := True;
    if Planned then
      Continue;
    if not Definition.Autowire then
      raise Exception.Create(Title + ': la proprietà «' + PropertyNames[Index] + '» (' + Copy(Kind, 7, Length(Kind) - 7)
        + ') resta vuota: serve <property name="' + PropertyNames[Index] + '" ref="…"/> oppure autowire="byType"');
    Wanted := ' ' + LowerCase(Copy(Kind, 7, Length(Kind) - 7)) + ' ';
    Target := nil;
    Candidates := '';
    Found := 0;
    for Other := 0 to FDefinitions.Count - 1 do
    begin
      Candidate := FDefinitions[Other];
      if (Candidate.Id = '') or (Candidate = Definition) or (Pos(Wanted, Candidate.Wiring.Lineage()) < 0) then
        Continue;
      Found := Found + 1;
      Target := Candidate;
      if Candidates <> '' then
        Candidates := Candidates + ', ';
      Candidates := Candidates + Candidate.Id;
    end;
    if Found = 0 then
      raise Exception.Create(Title + ': la proprietà «' + PropertyNames[Index] + '» resta vuota: nessun oggetto dichiarato è un '
        + Copy(Kind, 7, Length(Kind) - 7) + ' (manca un <bean id="…" class="' + Copy(Kind, 7, Length(Kind) - 7) + '"/>)');
    if Found > 1 then
      raise Exception.Create(Title + ': per la proprietà «' + PropertyNames[Index] + '» ci sono più oggetti del tipo '
        + Copy(Kind, 7, Length(Kind) - 7) + ' (' + Candidates + '): va scelto con <property name="'
        + PropertyNames[Index] + '" ref="…"/>');
    if Definition.Singleton and not Target.Singleton then
      raise Exception.Create(Title + ' è singleton e non può tenere ' + DefinitionTitle(Target)
        + ', che vive una richiesta sola (proprietà «' + PropertyNames[Index] + '»)');
    Definition.PlanNames.Add(Lower);
    Definition.PlanBeans.Add(Target);
    Definition.PlanValues.Add('');
    Definition.PlanIndexes.Add(Index);
  end;
end;

{ Prima gli oggetti che questo tiene, poi lui: così uno singleton nasce con le proprietà già
  piene, e un giro (A tiene B che tiene A) si vede qui invece di non finire mai a ogni richiesta. }
procedure TPspBeanRegistry.VisitDefinition(Definition: TPspBeanDefinition; const Path: string);
var
  Index: Int;
  Here: string;
  Creator: TPspCreateFunction;
  Instance: TObject;
begin
  if Definition.State = 2 then
    Exit;
  Here := Path + DefinitionTitle(Definition);
  if Definition.State = 1 then
    raise Exception.Create('gli oggetti si tengono in giro: ' + Here);
  Definition.State := 1;
  for Index := 0 to Definition.PlanBeans.Count - 1 do
    if Definition.PlanBeans[Index] <> nil then
      VisitDefinition(Definition.PlanBeans[Index], Here + ' → ');
  if Definition.Singleton then
  begin
    Creator := FBeanCreator[Definition.Number];
    Instance := Creator(nil);
    FSingletons[Definition.Number] := Instance;
    if Definition.Plan >= 0 then
      FillPlan(Definition.Plan, Instance, nil);
  end;
  Definition.State := 2;
end;

procedure TPspBeanRegistry.ResolveBeans;
var
  Index, Other, Beans, Plans, Steps: Int;
  Wiring: TPspWiring;
  Declared: Boolean;
  Definition: TPspBeanDefinition;
  Used: string;
begin
  if FResolved then
    Exit;
  { i controller, gli intercettori e la classe degli errori in uso che il file non nomina:
    anche loro vanno guardati, perché nascono a ogni richiesta e una proprietà vuota farebbe
    cadere il programma. Una classe che nessun indirizzo usa (la base comune dei controller) no. }
  Used := ' ';
  for Index := 0 to FControllers.Count - 1 do
    if FControllers[Index].Actions <> nil then
      Used := Used + LowerCase(FControllers[Index].Actions.TypeName()) + ' '
    else
      Used := Used + LowerCase(FControllers[Index].ControllerClass.Create().ClassName) + ' ';
  for Index := 0 to FInterceptors.Count - 1 do
    Used := Used + LowerCase(FInterceptors[Index].InterceptorClass.Create().ClassName) + ' ';
  if HasErrorHandler() then
    Used := Used + LowerCase(FErrorHandler.Create().ClassName) + ' ';
    for Index := 0 to FWiringList.Count - 1 do
    begin
      Wiring := FWiringList[Index];
      if (Wiring.Kind() = wkDao) or (Wiring.Kind() = wkService)
          or (Pos(' ' + LowerCase(Wiring.TypeName()) + ' ', Used) < 0) then
        Continue;
      Declared := False;
      for Other := 0 to FDefinitions.Count - 1 do
        if FDefinitions[Other].Wiring = Wiring then
          Declared := True;
      if not Declared then
        DefineBean('', Wiring.TypeName(), '', FDefaultAutowire);
    end;
  for Index := 0 to FDefinitions.Count - 1 do
    PlanDefinition(FDefinitions[Index]);
  { i numeri: dei DAO e dei servizi, dei piani, dei passi }
  Beans := 0;
  Plans := 0;
  Steps := 0;
  for Index := 0 to FDefinitions.Count - 1 do
  begin
    Definition := FDefinitions[Index];
    if Definition.Id <> '' then
    begin
      Definition.Number := Beans;
      Beans := Beans + 1;
      if not Definition.Singleton then
      begin
        Definition.Slot := FRequestSlots;
        FRequestSlots := FRequestSlots + 1;
      end;
    end;
    if Definition.PlanNames.Count > 0 then
    begin
      Definition.Plan := Plans;
      Plans := Plans + 1;
      for Other := 0 to Definition.PlanBeans.Count - 1 do
        if Definition.PlanBeans[Other] <> nil then
          Steps := Steps + 1;
    end;
  end;
  { le tabelle }
  SetLength(FBeanSlot, Beans);
  SetLength(FBeanPlan, Beans);
  SetLength(FBeanIsDao, Beans);
  SetLength(FBeanCreator, Beans);
  SetLength(FPlanStart, Plans);
  SetLength(FPlanEnd, Plans);
  SetLength(FPlanHasValues, Plans);
  SetLength(FPlanSetter, Plans);
  SetLength(FStepProperty, Steps);
  SetLength(FStepBean, Steps);
  Steps := 0;
  for Index := 0 to FDefinitions.Count - 1 do
  begin
    Definition := FDefinitions[Index];
    if Definition.Number >= 0 then
    begin
      FBeanSlot[Definition.Number] := Definition.Slot;
      FBeanPlan[Definition.Number] := Definition.Plan;
      FBeanIsDao[Definition.Number] := Definition.Wiring.Kind() = wkDao;
      FBeanCreator[Definition.Number] := Definition.Wiring.Creator();
      FSingletons.Add(nil);
    end;
    if Definition.Plan >= 0 then
    begin
      FPlanDefinitions.Add(Definition);
      FPlanSetter[Definition.Plan] := Definition.Wiring.Setter();
      FPlanHasValues[Definition.Plan] := False;
      FPlanStart[Definition.Plan] := Steps;
      for Other := 0 to Definition.PlanBeans.Count - 1 do
        if Definition.PlanBeans[Other] <> nil then
        begin
          FStepProperty[Steps] := Definition.PlanIndexes[Other];
          FStepBean[Steps] := Definition.PlanBeans[Other].Number;
          Steps := Steps + 1;
        end
        else
          FPlanHasValues[Definition.Plan] := True;
      FPlanEnd[Definition.Plan] := Steps;
    end;
  end;
  { chi dice chi è entrato: uno solo. Senza regole <protect> può anche mancare. }
  Other := 0;
  for Index := 0 to FDefinitions.Count - 1 do
    if (FDefinitions[Index].Number >= 0) and (Pos(' tpspauth ', FDefinitions[Index].Wiring.Lineage()) >= 0) then
    begin
      FAuthNumber := FDefinitions[Index].Number;
      Other := Other + 1;
    end;
  if Other > 1 then
    raise Exception.Create('più di un oggetto dice chi è entrato (classi che derivano da TPspAuth): ne serve uno solo');
  if (FProtections.Count > 0) and (Other = 0) then
    raise Exception.Create('<protect> vuole un oggetto che dica chi è entrato: una classe che deriva da TPspAuth, '
      + 'dichiarata con <bean id="…" class="…"/>');
  { gli singleton, e i giri }
  for Index := 0 to FDefinitions.Count - 1 do
    VisitDefinition(FDefinitions[Index], '');
  { un lavoro in coda vuole la sua coda }
  for Index := 0 to FJobs.Count - 1 do
    if FJobs[Index].Queued and (FJobQueueDb = '') then
      raise Exception.Create('il lavoro «' + FJobs[Index].Id + '» è in coda (queue="true"): serve <job-queue db="…"/>, '
        + 'la base di dati con la tabella psp_jobs');
  { i controlli dello stato di salute, nell'ordine in cui sono dichiarati }
  FHealthChecks.Clear();
  for Index := 0 to FDefinitions.Count - 1 do
    if (FDefinitions[Index].Number >= 0) and (Pos(' tpsphealthcheck ', FDefinitions[Index].Wiring.Lineage()) >= 0) then
      FHealthChecks.Add(FDefinitions[Index]);
  { chi nasce a ogni richiesta (controller, intercettori, classe degli errori) trova il suo
    piano dal nome della classe }
  for Index := 0 to FDefinitions.Count - 1 do
  begin
    Definition := FDefinitions[Index];
    if (Definition.Id = '') and (Definition.Plan >= 0) then
    begin
      FPlanByClass.Add(Definition.Wiring.TypeName(), Definition.Plan);
      FHasPlans := True;
    end;
  end;
  FResolved := True;
end;

function TPspBeanRegistry.HealthCheckCount: Int;
begin
  Result := FHealthChecks.Count;
end;

function TPspBeanRegistry.HealthCheckId(Index: Int): string;
begin
  Result := FHealthChecks[Index].Id;
end;

function TPspBeanRegistry.HealthCheck(Index: Int): TPspHealthCheck;
begin
  Result := TPspHealthCheck(FSingletons[FHealthChecks[Index].Number]);
end;

function TPspBeanRegistry.AddJob(const Id, TypeName: string; EverySeconds, AtMinute: Int; Autowire: Boolean): TPspBeanDefinition;
var
  Wiring: TPspWiring;
  Entry: TPspJobEntry;
begin
  CheckOpen('PspBeans.AddJob');
  Wiring := FindWiring(TypeName);
  if Wiring = nil then
    raise Exception.Create('la classe ' + TypeName + WiringHint);
  if Pos(' tpspjob ', Wiring.Lineage()) < 0 then
    raise Exception.Create(Wiring.TypeName() + ' non è un lavoro in sottofondo: la classe deve derivare da TPspJob');
  { EverySeconds a zero e AtMinute sotto zero: un lavoro in coda (AddQueuedJob) }
  if (EverySeconds > 0) and (AtMinute >= 0) then
    raise Exception.Create('un lavoro gira a intervalli (every) oppure a un''ora del giorno (at): uno dei due');
  if (EverySeconds < 0) or (AtMinute > 1439) then
    raise Exception.Create('un lavoro gira ogni tanti secondi, o a un minuto del giorno fra 0 e 1439');
  FDefiningJob := True;
  try
    Result := DefineBean(Id, TypeName, '', Autowire);
  finally
    FDefiningJob := False;
  end;
  Entry := TPspJobEntry.Create();
  Entry.Id := Id;
  Entry.Definition := Result;
  Entry.EverySeconds := EverySeconds;
  Entry.AtMinute := AtMinute;
  Entry.Queued := (EverySeconds = 0) and (AtMinute < 0);
  Entry.MaxAttempts := 1;
  FJobs.Add(Entry);
end;

function TPspBeanRegistry.AddQueuedJob(const Id, TypeName: string; MaxAttempts: Int; Autowire: Boolean): TPspBeanDefinition;
begin
  if (MaxAttempts < 1) or (MaxAttempts > 20) then
    raise Exception.Create('i tentativi di un lavoro in coda vanno da 1 a 20');
  Result := AddJob(Id, TypeName, 0, -1, Autowire);
  FJobs[FJobs.Count - 1].MaxAttempts := MaxAttempts;
end;

procedure TPspBeanRegistry.SetJobQueue(const Db: string);
begin
  CheckOpen('PspBeans.SetJobQueue');
  if FJobQueueDb <> '' then
    raise Exception.Create('la coda dei lavori è una sola: c''è già quella nella base «' + FJobQueueDb + '»');
  if not PspValidDbName(Db) then
    raise Exception.Create('db è il nome di una base di --db, non «' + Db + '»');
  FJobQueueDb := Db;
end;

function TPspBeanRegistry.JobQueueDb: string;
begin
  Result := FJobQueueDb;
end;

function TPspBeanRegistry.FindJob(const Id: string): Int;
var
  Index: Int;
begin
  Result := -1;
  for Index := 0 to FJobs.Count - 1 do
    if FJobs[Index].Id = Id then
      Exit(Index);
end;

function TPspBeanRegistry.JobCount: Int;
begin
  Result := FJobs.Count;
end;

function TPspBeanRegistry.JobAt(Index: Int): TPspJobEntry;
begin
  Result := FJobs[Index];
end;

function TPspBeanRegistry.NewJob(Index: Int; Context: TPspBeanContext): TPspJob;
begin
  Result := TPspJob(ObtainBean(FJobs[Index].Definition.Number, Context));
end;

{ L'oggetto dichiarato col numero Number, per la richiesta di Context: lo singleton di sempre,
  oppure quello di questa richiesta, creato la prima volta che qualcuno lo chiede. }
function TPspBeanRegistry.ObtainBean(Number: Int; Context: TPspBeanContext): TObject;
var
  Index, Slot: Int;
  Creator: TPspCreateFunction;
begin
  Slot := FBeanSlot[Number];
  if Slot < 0 then
    Exit(FSingletons[Number]);
  if Context = nil then
    raise Exception.Create('pspbean: un oggetto che vive una richiesta non c''è fuori da una richiesta');
  if Context.RequestBeans = nil then
  begin
    Context.RequestBeans := TList<TObject>.Create();
    for Index := 1 to FRequestSlots do
      Context.RequestBeans.Add(nil);
  end;
  Result := Context.RequestBeans[Slot];
  if Result <> nil then
    Exit;
  Creator := FBeanCreator[Number];
  if FBeanIsDao[Number] then
    Result := Creator(Context.Db())
  else
  begin
    Result := Creator(nil);
    TPspBean(Result).Context := Context;
  end;
  Context.RequestBeans[Slot] := Result;
  if FBeanPlan[Number] >= 0 then
    FillPlan(FBeanPlan[Number], Result, Context);
end;

procedure TPspBeanRegistry.FillPlan(Plan: Int; Target: TObject; Context: TPspBeanContext);
var
  Step, Index: Int;
  Setter: TPspAssignProcedure;
  Definition: TPspBeanDefinition;
begin
  Setter := FPlanSetter[Plan];
  for Step := FPlanStart[Plan] to FPlanEnd[Plan] - 1 do
    Setter(Target, ObtainBean(FStepBean[Step], Context), FStepProperty[Step]);
  { i valori scritti nel file: di rado su ciò che nasce a ogni richiesta }
  if not FPlanHasValues[Plan] then
    Exit;
  Definition := FPlanDefinitions[Plan];
  for Index := 0 to Definition.PlanNames.Count - 1 do
    if Definition.PlanBeans[Index] = nil then
      Definition.Wiring.SetValue(Target, Definition.PlanNames[Index], Definition.PlanValues[Index]);
end;

procedure TPspBeanRegistry.Inject(Target: TObject; Context: TPspBeanContext);
var
  Plan: Int;
begin
  if not FHasPlans or (Target = nil) then
    Exit;
  Plan := -1;
  if FPlanByClass.TryGetValue(Target.ClassName, Plan) or FPlanByClass.TryGetValue(PspSiteClassName(Target), Plan) then
    FillPlan(Plan, Target, Context);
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

function PspEnumValue(const Name: string; Number: Int64): TPspValue;
begin
  Result := PspText(Name);
  Result.IntValue := Number;
end;

function PspEnumGiven(Args: TList<TPspValue>; Index: Int; const What: string; out Name: string; out Number: Int64): Boolean;
begin
  Name := '';
  Number := 0;
  Result := (Args[Index].Kind = vkInteger) and not Args[Index].Loose;
  if Result then
    Number := Args[Index].IntValue
  else
    Name := PspBeanText(Args, Index, What);
end;

procedure PspEnumRefused(const What, Given, TypeName: string);
begin
  raise Exception.Create(What + ': «' + Given + '» non è un valore di ' + TypeName);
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

{ gli stessi controlli degli argomenti di un'azione, su un testo qualunque: Name è per i messaggi }
function PspArgumentInteger(const Name, Given: string): Int64; forward;
function PspArgumentFloat(const Name, Given: string): Float64; forward;
function PspArgumentDate(const Name, Given: string): TDate; forward;
function PspArgumentTime(const Name, Given: string): TTime; forward;
function PspArgumentDateTime(const Name, Given: string): TDateTime; forward;
function PspArgumentBoolean(const Name, Given: string): Boolean; forward;

function PspActionText(Controller: TPspController; const Name: string): string;
begin
  Result := Controller.Argument(Name);
end;

function PspActionInteger(Controller: TPspController; const Name: string): Int64;
begin
  Result := PspArgumentInteger(Name, Controller.Argument(Name));
end;

function PspActionFloat(Controller: TPspController; const Name: string): Float64;
begin
  Result := PspArgumentFloat(Name, Controller.Argument(Name));
end;

function PspActionDate(Controller: TPspController; const Name: string): TDate;
begin
  Result := PspArgumentDate(Name, Controller.Argument(Name));
end;

function PspActionTime(Controller: TPspController; const Name: string): TTime;
begin
  Result := PspArgumentTime(Name, Controller.Argument(Name));
end;

function PspActionDateTime(Controller: TPspController; const Name: string): TDateTime;
begin
  Result := PspArgumentDateTime(Name, Controller.Argument(Name));
end;

function PspArgumentInteger(const Name, Given: string): Int64;
var
  Text: string;
  Index, Start: Int;
begin
  Result := 0;
  Text := Given;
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

function PspArgumentFloat(const Name, Given: string): Float64;
var
  Text: string;
  Number: Float64;
begin
  Result := 0;
  Text := Given;
  if Text = '' then
    Exit;
  { in una variabile sua: l'indirizzo di Result ferma il compilatore }
  Number := 0;
  if not PspParseFloat(Text, Number) and not PspParseFloat(ReplaceAll(Text, ',', '.'), Number) then
    raise EPspBadArgument.Create('il parametro «' + Name + '» non è un numero');
  Result := Number;
end;

function PspArgumentDate(const Name, Given: string): TDate;
var
  Text: string;
  Found: TDate;
begin
  Text := Given;
  { in una variabile sua: l'indirizzo di Result ferma il compilatore }
  if not PspParseDateText(Text, Found) and (Text <> '') then
    raise EPspBadArgument.Create('il parametro «' + Name + '» non è una data (AAAA-MM-GG)');
  Result := Found;
end;

function PspArgumentTime(const Name, Given: string): TTime;
var
  Text: string;
  Found: TTime;
begin
  Text := Given;
  if not PspParseTimeText(Text, Found) and (Text <> '') then
    raise EPspBadArgument.Create('il parametro «' + Name + '» non è un''ora (HH:MM)');
  Result := Found;
end;

function PspArgumentDateTime(const Name, Given: string): TDateTime;
var
  Text: string;
  Found: TDateTime;
begin
  Text := Given;
  if not PspParseDateTimeText(Text, Found) and (Text <> '') then
    raise EPspBadArgument.Create('il parametro «' + Name + '» non è una data con l''ora (AAAA-MM-GGTHH:MM)');
  Result := Found;
end;

function PspArgumentBoolean(const Name, Given: string): Boolean;
var
  Text: string;
begin
  Text := LowerCase(Given);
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

{ Una proprietà semplice dal testo arrivato; Shown è il nome nei messaggi. }
procedure FillProperty(Target: TPspBean; Found: TPspBeanProperty; const Shown, Given: string);
var
  Number: Int64;
begin
  if Found.Kind = propText then
    PspBeanSet(Target, Found.Name, PspText(Given))
  else if Found.Kind = propInteger then
  begin
    Number := PspArgumentInteger(Shown, Given);
    { la proprietà può essere un Int: oltre i 32 bit il valore si troncherebbe in silenzio }
    if (Number < -2147483648) or (Number > 2147483647) then
      raise EPspBadArgument.Create('il parametro «' + Shown + '» non è un numero intero');
    PspBeanSet(Target, Found.Name, PspInteger(Number));
  end
  else if Found.Kind = propBoolean then
    PspBeanSet(Target, Found.Name, PspBoolean(PspArgumentBoolean(Shown, Given)))
  else if Found.Kind = propFloat then
    PspBeanSet(Target, Found.Name, PspFloat(PspArgumentFloat(Shown, Given)))
  else if Found.Kind = propDate then
    PspBeanSet(Target, Found.Name, PspFromDate(PspArgumentDate(Shown, Given)))
  else if Found.Kind = propTime then
    PspBeanSet(Target, Found.Name, PspFromTime(PspArgumentTime(Shown, Given)))
  else if Found.Kind = propDateTime then
    PspBeanSet(Target, Found.Name, PspFromDateTime(PspArgumentDateTime(Shown, Given)));
end;

procedure FillNested(Target: TPspBean; Found: TPspNestedProperty; Node: TJSONData; const Path: string; Depth: Int); forward;

{ Le proprietà di Target dai membri di un oggetto JSON: come i campi di un modulo, a ogni livello. }
procedure FillFromJson(Target: TPspBean; Source: TJSONObject; const Path: string; Depth: Int);
var
  Properties: TList<TPspBeanProperty>;
  Nested: TList<TPspNestedProperty>;
  Index, Other: Int;
  Member: TJSONData;
  Wanted, Given: string;
begin
  Properties := PspBeanProperties(Target);
  Nested := PspBeanNested(Target);
  for Index := 0 to Source.Count - 1 do
  begin
    Member := Source.ItemsByIndex[Index];
    if Member.JSONType = jtNull then
      Continue;
    Wanted := LowerCase(Source.Names[Index]);
    for Other := 0 to Properties.Count - 1 do
      if (Properties[Other].LowerName = Wanted) and Properties[Other].Writable then
      begin
        if Member.JSONType = jtString then
          Given := Member.AsString
        else
          Given := Member.AsJSON();
        if Given <> '' then
          FillProperty(Target, Properties[Other], Path + '.' + Properties[Other].Name, Given);
      end;
    for Other := 0 to Nested.Count - 1 do
      if (Nested[Other].LowerName = Wanted) and Nested[Other].Writable then
        FillNested(Target, Nested[Other], Member, Path + '.' + Nested[Other].Name, Depth + 1);
  end;
end;

{ Un oggetto nuovo della classe di una proprietà annidata: solo classi dichiarate per le richieste. }
function NewNested(Target: TPspBean; Found: TPspNestedProperty): TPspBean;
var
  ItemClass: TPspBeanClass;
begin
  ItemClass := PspBeans().FindClass(Found.TypeName);
  if ItemClass = nil then
    raise Exception.Create('pspbean: la classe ' + Found.TypeName + ' non è fra quelle descritte dal generatore');
  Result := ItemClass.NewBean();
  if not (Result is TPspRequestData) then
    raise Exception.Create('pspbean: la classe ' + Found.TypeName + ' non deriva da TPspRequestData: una richiesta non la riempie');
  Result.Context := Target.Context;
end;

procedure FillNested(Target: TPspBean; Found: TPspNestedProperty; Node: TJSONData; const Path: string; Depth: Int);
var
  Owner: TPspBeanClass;
  Child: TPspBean;
  Items: TJSONArray;
  Index: Int;
begin
  if Depth > PspMaxNestedDepth then
    raise EPspBadArgument.Create('il parametro «' + Path + '» è annidato oltre ' + IntToStr(PspMaxNestedDepth) + ' livelli');
  Owner := ClassOfBean(Target, 'pspbean');
  if Found.IsList then
  begin
    if Node.JSONType <> jtArray then
      raise EPspBadArgument.Create('il parametro «' + Path + '» non è una lista');
    Items := TJSONArray(Node);
    if Items.Count > PspMaxListItems then
      raise EPspBadArgument.Create('il parametro «' + Path + '» ha più di ' + IntToStr(PspMaxListItems) + ' elementi');
    for Index := 0 to Items.Count - 1 do
    begin
      if Items[Index].JSONType <> jtObject then
        raise EPspBadArgument.Create('il parametro «' + Path + '[' + IntToStr(Index + 1) + ']» non è un oggetto');
      Child := NewNested(Target, Found);
      FillFromJson(Child, TJSONObject(Items[Index]), Path + '[' + IntToStr(Index + 1) + ']', Depth);
      Owner.AddItem(Target, Found.LowerName, Child);
    end;
  end
  else
  begin
    if Node.JSONType <> jtObject then
      raise EPspBadArgument.Create('il parametro «' + Path + '» non è un oggetto');
    Child := NewNested(Target, Found);
    FillFromJson(Child, TJSONObject(Node), Path, Depth);
    Owner.SetChild(Target, Found.LowerName, Child);
  end;
end;

function PspActionObject(Controller: TPspController; Target: TPspBean): TPspBean;
var
  Properties: TList<TPspBeanProperty>;
  Nested: TList<TPspNestedProperty>;
  Found: TPspBeanProperty;
  Index: Int;
  Given: string;
  Document: TJSONData;
begin
  Result := Target;
  Target.Context := Controller.Context;
  Properties := PspBeanProperties(Target);
  for Index := 0 to Properties.Count - 1 do
  begin
    Found := Properties[Index];
    if not Found.Writable or (Controller.Argument(Found.Name) = '') then
      Continue;
    FillProperty(Target, Found, Found.Name, Controller.Argument(Found.Name));
  end;
  { un oggetto o una lista: il campo porta JSON (dal corpo JSON della richiesta) }
  Nested := PspBeanNested(Target);
  for Index := 0 to Nested.Count - 1 do
  begin
    if not Nested[Index].Writable then
      Continue;
    Given := Controller.Argument(Nested[Index].Name);
    if Given = '' then
      Continue;
    { un JSON scritto dentro un campo: il server ha guardato i byte del campo, non ciò che diventano
      le sue sequenze di escape }
    if not PspIsCleanJson(Given) then
      raise EPspBadArgument.Create('il parametro «' + Nested[Index].Name + '» ha un testo che non è UTF-8 valido, o contiene il carattere zero');
    Document := nil;
    try
      Document := GetJSON(Given);
    except
      on E: Exception do
        Document := nil;
    end;
    if (Document = nil) and Nested[Index].IsList then
      raise EPspBadArgument.Create('il parametro «' + Nested[Index].Name + '» non è una lista');
    if Document = nil then
      raise EPspBadArgument.Create('il parametro «' + Nested[Index].Name + '» non è un oggetto');
    FillNested(Target, Nested[Index], Document, Nested[Index].Name, 1);
  end;
end;

function PspActionBoolean(Controller: TPspController; const Name: string): Boolean;
begin
  Result := PspArgumentBoolean(Name, Controller.Argument(Name));
end;

end.
