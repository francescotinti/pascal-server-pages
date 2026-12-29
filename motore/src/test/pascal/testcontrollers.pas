{ Controller, intercettori e un DAO di prova per Controller.Tests. Gli scenari di tabella e modulo
  sono quelli da cui è nato tests/riferimento/tabella-modulo.txt (scritto dalla versione per Free
  Pascal, ramo fpc): se cambiano qui, quel file va rifatto e riletto. }
unit testcontrollers;

interface

uses
  SysUtils, StrUtils, Generics.Collections, pspscript, pspbean, pspdispatch, pspform, psptable, pspdao, pspjson, pspcontext, pspauth, pspoidc, psppassword, DateUtils, testbeans;

type
  EGestita = class(Exception);

  { /ctl/(azione): un'azione per ciò che un controller può fare }
  TCtlProva = class(TPspController)
  protected
    procedure Get; override;
    procedure Post; override;
  public
    function OnError(E: Exception): Boolean; override;
  end;

  TCtlSoloGet = class(TPspController)
  protected
    procedure Get; override;
  end;

  TCtlSenzaToken = class(TPspController)
  protected
    procedure Post; override;
    function PostNeedsToken: Boolean; override;
  end;

  { fa tutto da sé: qualunque metodo }
  TCtlTutto = class(TPspController)
  public
    procedure Handle; override;
  end;

  { /aiuti/(azione): tabella, modulo, DAO e JSON }
  TCtlAiuti = class(TPspController)
  private
    procedure Tabella;
    procedure Modulo;
    procedure Dati;
    procedure Date;
  public
    procedure Handle; override;
  end;

  { attorno a ogni controller: agisce solo se il parametro «guardia» lo chiede }
  TGuardiaProva = class(TPspInterceptor)
  public
    function Before(Controller: TPspController): Boolean; override;
    procedure After(Controller: TPspController); override;
  end;

  { solo a /zona e sotto }
  TGuardiaZona = class(TPspInterceptor)
  public
    function Before(Controller: TPspController): Boolean; override;
  end;

  TDaoProva = class(TPspDao)
  private
    FPrimo, FSecondo: string;
    procedure InserisciDue;
    procedure InserisciERompi;
    procedure SqlSbagliato;
    procedure UnoEAltriDue;
    procedure UnoEUnoRottoTaciuto;
  public
    procedure Prepara;
    function Inserisci(const Nome: string; PrezzoCent: Int): Int;
    function Leggi(Id: Int; Articolo: TArticolo): Int;
    function LeggiDate(Scadenza: TScadenza): Int;
    function Conta: Int;
    procedure DueInsieme(const Primo, Secondo: string);
    procedure UnoPoiErrore(const Nome: string);
    { una transazione che ne contiene un'altra: tre righe insieme }
    procedure Annidate;
    { quella interna fallisce e chi sta fuori ferma l'errore: non resta nulla }
    procedure AnnidataRottaTaciuta;
    procedure Guasto;
  end;

  { ---- le transazioni dichiarate: [Transactional] su un DAO, e su un servizio che lo usa. La
    transazione la apre la sottoclasse scritta dal generatore, che il file del sito crea ---- }
  TDaoDichiarato = class(TPspDao)
  public
    procedure Prepara;
    function Inserisci(const Nome: string): Int;
    function Conta: Int;
    [Transactional]
    procedure DueDichiarate(const Primo, Secondo: string); virtual;
    { una riga, poi un errore del sito }
    [Transactional]
    procedure UnoPoiGuasto(const Nome: string); virtual;
    [Transactional]
    function UnoEConta(const Nome: string): Int; virtual;
    { di sola lettura: leggere va, scrivere no }
    [Transactional('read-only')]
    function ContaInLettura: Int; virtual;
    [Transactional('read-only')]
    procedure ScriveInLettura(const Nome: string); virtual;
    { la base detta per nome }
    [Transactional('db=prova')]
    procedure UnoSullaBase(const Nome: string); virtual;
    [Transactional('read-only, db=manca')]
    procedure SuUnaBaseCheManca; virtual;
    { una transazione sua, che non dipende da quella di chi chiama }
    [Transactional('requires-new')]
    procedure UnoAParte(const Nome: string); virtual;
  end;

  TServizioDichiarato = class(TPspService)
  private
    FDao: TDaoDichiarato;
  protected
    [Transactional]
    function Dentro: Boolean; virtual;
  public
    { una riga del servizio e due del DAO: la transazione del DAO si unisce a questa }
    [Transactional]
    procedure TreInsieme(const Primo, Secondo, Terzo: string); virtual;
    { il lavoro del DAO fallisce e il servizio ferma l'errore: non resta nulla lo stesso }
    [Transactional]
    procedure TaceIlGuasto(const Nome: string); virtual;
    { una riga a parte, poi un errore: la transazione del servizio si annulla, la riga resta }
    [Transactional]
    procedure UnoAParteEGuasto(const Nome: string); virtual;
    function Aperta: Boolean;
  published
    property Dao: TDaoDichiarato read FDao write FDao;
  end;

  TCtlDichiarato = class(TPspController)
  private
    FDao: TDaoDichiarato;
    FServizio: TServizioDichiarato;
  protected
    procedure Get; override;
  published
    property Dao: TDaoDichiarato read FDao write FDao;
    property Servizio: TServizioDichiarato read FServizio write FServizio;
  end;

  { oggetti dentro oggetti e liste di oggetti: li riempie il corpo JSON, li scrive PspJsonOf }
  TRigaDiProva = class(TPspRequestData)
  private
    FProdotto, FQuanti: Int;
  published
    property Prodotto: Int read FProdotto write FProdotto;
    property Quanti: Int read FQuanti write FQuanti;
  end;

  TIndirizzoDiProva = class(TPspRequestData)
  private
    FVia, FCitta: string;
  published
    property Via: string read FVia write FVia;
    property Citta: string read FCitta write FCitta;
  end;

  TOrdineDiProva = class(TPspRequestData)
  private
    FCliente: string;
    FIndirizzo: TIndirizzoDiProva;
    FRighe: TList<TRigaDiProva>;
    FArchiviate: TList<TRigaDiProva>;
  published
    property Cliente: string read FCliente write FCliente;
    property Indirizzo: TIndirizzoDiProva read FIndirizzo write FIndirizzo;
    property Righe: TList<TRigaDiProva> read FRighe write FRighe;
    { senza write: la richiesta non la tocca }
    property Archiviate: TList<TRigaDiProva> read FArchiviate;
  end;

  { un oggetto intero come argomento di un'azione: le proprietà si riempiono dai campi }
  TDatiDiProva = class(TPspRequestData)
  private
    FNome, FRuolo: string;
    FQuanti: Int;
    FAttivo: Boolean;
    FPrezzo: Float64;
  public
    constructor Create; override;
  published
    property Nome: string read FNome write FNome;
    property Quanti: Int read FQuanti write FQuanti;
    property Attivo: Boolean read FAttivo write FAttivo;
    property Prezzo: Float64 read FPrezzo write FPrezzo;
    { senza write: la richiesta non la può riempire }
    property Ruolo: string read FRuolo;
  end;

  { le date in un oggetto riempito dalla richiesta }
  TDateDiProva = class(TPspRequestData)
  private
    FNascita: TDate;
    FSveglia: TTime;
    FQuando: TDateTime;
  published
    property Nascita: TDate read FNascita write FNascita;
    property Sveglia: TTime read FSveglia write FSveglia;
    property Quando: TDateTime read FQuando write FQuando;
  end;

  { azioni: più metodi published in una classe, legati agli indirizzi con AddAction }
  TCtlAzioni = class(TPspController)
  published
    procedure Elenco;
    { i parametri si riempiono dalla richiesta, per nome }
    procedure Scheda(Id: Int);
    procedure Salva(Id: Int; const Campo: string);
    procedure Togli(Id: Int);
    procedure Cerca(const Testo: string; Pagina: Int; Solo: Boolean; Prezzo: Float64);
    procedure Registra(Id: Int; Dati: TDatiDiProva);
    { ciò che arriva: un campo che nel JSON è una lista, e il corpo com'è }
    procedure Corpo(const Righe: string);
    { le risposte di un'API: 201, 204, 409, 422 }
    procedure Esiti(const Quale: string);
    { un ordine con indirizzo e righe, ricevuto e restituito in JSON; e una pagina di un elenco }
    procedure Ordina(Dati: TOrdineDiProva);
    procedure Pagina(Numero: Int);
    procedure Prenota(Giorno: TDate; Alle: TTime; Entro: TDateTime; Dati: TDateDiProva);
  end;

  { un controllo prima di ogni azione, come il ruolo in un'area riservata; e una risposta sua a
    un argomento sbagliato }
  TCtlAzioniChiuse = class(TCtlAzioni)
  protected
    procedure BadRequest(const Detail: string); override;
  public
    procedure Handle; override;
  end;

  { errori e 404 di tutto il sito; l'errore lo gestisce solo se la richiesta lo chiede, così
    le altre prove vedono il comportamento senza }
  TErroriDiProva = class(TPspErrorHandler)
  public
    procedure Missing; override;
    function Failed(Controller: TPspController; E: Exception): Boolean; override;
    procedure NotAllowed(const Allowed: string); override;
    function PageFailed(const Detail: string): Boolean; override;
    procedure Forbidden(const Detail: string); override;
  end;

  { un dispatcher del sito: scrive il nome del controller prima di invocarlo, e a un'eccezione
    che il controller non gestisce risponde lui }
  TDispatcherDiProva = class(TPspDispatcher)
  protected
    procedure Invoke(Controller: TPspController; Context: TPspBeanContext); override;
    function Failed(Controller: TPspController; Context: TPspBeanContext; E: Exception): Boolean; override;
  end;

  { ---- per il file del sito (pspcontext): un servizio con dei valori, uno che lo estende, uno che
    vive una richiesta e tiene un DAO, e chi li riceve nelle sue proprietà published ---- }
  TContatoreProva = class(TPspService)
  private
    FNome: string;
    FPasso, FTotale: Int;
    FAttivo: Boolean;
    FPeso: Float64;
  public
    function Prossimo: Int; virtual;
  published
    property Nome: string read FNome write FNome;
    property Passo: Int read FPasso write FPasso;
    property Attivo: Boolean read FAttivo write FAttivo;
    property Peso: Float64 read FPeso write FPeso;
  end;

  TContatoreDoppio = class(TContatoreProva)
  public
    function Prossimo: Int; override;
  end;

  TArchivioProva = class;

  { tiene un archivio, che a sua volta può tenere un contatore: serve a provare un giro }
  TContatoreLegato = class(TContatoreProva)
  private
    FArchivio: TArchivioProva;
  published
    property Archivio: TArchivioProva read FArchivio write FArchivio;
  end;

  TArchivioProva = class(TPspService)
  private
    FDao: TDaoProva;
    FContatore: TContatoreProva;
  public
    { chi lo chiede in questa richiesta: prova che il servizio vede la richiesta }
    function Chi: string;
  published
    property Dao: TDaoProva read FDao write FDao;
    property Contatore: TContatoreProva read FContatore write FContatore;
  end;

  { un controllo dello stato di salute: dice ciò che il file del sito gli ha scritto }
  THealthProbe = class(TPspHealthCheck)
  private
    FProblem: string;
  public
    function Check: string; override;
  published
    property Problem: string read FProblem write FProblem;
  end;

  { un lavoro in sottofondo: a ogni giro scrive una riga col DAO che riceve; Mode gli fa fare altro }
  TJobProbe = class(TPspJob)
  private
    FDao: TDaoProva;
    FMode: string;
  public
    procedure Run; override;
  published
    property Dao: TDaoProva read FDao write FDao;
    property Mode: string read FMode write FMode;
  end;

  { /iniettato: scrive ciò che ha ricevuto }
  TCtlIniettato = class(TPspController)
  private
    FDao: TDaoProva;
    FContatore: TContatoreProva;
    FArchivio: TArchivioProva;
  protected
    procedure Get; override;
  published
    property Dao: TDaoProva read FDao write FDao;
    property Contatore: TContatoreProva read FContatore write FContatore;
    property Archivio: TArchivioProva read FArchivio write FArchivio;
  end;

  { solo a /iniettato: anche un intercettore riceve i suoi oggetti }
  TGuardiaIniettata = class(TPspInterceptor)
  private
    FContatore: TContatoreProva;
    FArchivio: TArchivioProva;
  public
    function Before(Controller: TPspController): Boolean; override;
  published
    property Contatore: TContatoreProva read FContatore write FContatore;
    property Archivio: TArchivioProva read FArchivio write FArchivio;
  end;

  { un'API dichiarata nel file del sito, con la sua guardia: chi chiama porta un token }
  TCtlApi = class(TPspController)
  published
    procedure Crea(Dati: TRigaDiProva);
    procedure Stato;
  end;

  TGuardiaApi = class(TPspInterceptor)
  public
    function Before(Controller: TPspController): Boolean; override;
  end;

  { un fornitore OpenID che non esce dal programma: il documento è fisso, e il codice dice chi torna }
  TFornitoreFinto = class(TPspOidcClient)
  protected
    function Fetch(const Method, Address, Body, Authorization: string; out Status: Int; out Answer: string): Boolean; override;
  public
    function Redeem(const Code, Verifier, Nonce: string): TPspOidcClaims; override;
  end;

  { chi è entrato (pspauth): gli utenti sono due, fissi; la versione di ada si cambia da fuori }
  TAccessoProva = class(TPspAuth)
  protected
    function FindExternal(Claims: TPspOidcClaims; Account: TPspUser): Boolean; override;
    function FindByName(const Name: string; Account: TPspUser): Boolean; override;
    function FindById(const Id: string; Account: TPspUser): Boolean; override;
    procedure Entered(Account: TPspUser); override;
    procedure Refused(const Name: string; TooMany: Boolean); override;
    procedure Left(Account: TPspUser); override;
    function TokenBase: string; override;
    procedure TokenIssued(Account: TPspUser; Token: TPspToken); override;
    procedure TokenRevoked(Account: TPspUser; const Id: string); override;
    function SecondFactorRequired(Account: TPspUser): Boolean; override;
    procedure TotpChanged(const UserId: string; Active: Boolean); override;
  public
    constructor Create; override;
  end;

  TCtlAccesso = class(TPspController)
  private
    FAccesso: TAccessoProva;
  published
    property Accesso: TAccessoProva read FAccesso write FAccesso;
    procedure Entra(const Nome, Parola: string);
    { il secondo fattore: il codice dopo la parola, l'attivazione, lo stato, e ciò che serve ai test }
    procedure DaiCodice(const Codice: string);
    procedure Avvia;
    procedure Indirizzo;
    procedure Conferma(const Codice: string);
    procedure Fattore;
    procedure Spegni(const Chi: string);
    procedure Riserva;
    procedure Ricontrolla(const Codice: string);
    procedure Riparti;
    procedure Rientra;
    procedure Attesa;
    { da un fornitore esterno: la partenza, il ritorno, una partenza di molto tempo fa }
    procedure Parti;
    procedure DalFornitore(const Codice, Stato: string);
    procedure PartenzaVecchia;
    procedure Chi;
    procedure Esci;
    { la parola cambia da dentro: la versione cresce e la sessione resta }
    procedure Tieni;
    { dove voleva andare chi non era entrato }
    { il modulo che non si invia due volte }
    procedure Modulo;
    procedure Invio;
    { i valori monouso }
    procedure Monouso(const Scopo, Carico: string; Minuti: Int);
    procedure Guarda(const Scopo, Valore: string);
    procedure Usa(const Scopo, Valore: string);
    procedure Lascia(const Scopo, Carico: string);
    procedure Invecchia;
    { toglie i token revocati e scaduti: quanti }
    procedure Pulisci;
    procedure Ricorda(const Dove: string);
    procedure Torna;
    { i token: la tabella, uno nuovo, l'elenco, la revoca, e uno fatto scadere a mano }
    procedure Prepara;
    procedure Gettone(const Nome, Ambito: string; Giorni: Int);
    procedure Gettoni;
    procedure Revoca(const Quale: string);
    procedure Scade(const Quale: string);
  end;

var
  { la versione dell'utente ada: cambiarla è cambiarle la parola d'ordine }
  VersioneDiAda: Int = 1;
  { ciò che TAccessoProva ha saputo dai suoi tre avvisi }
  AvvisiDiAccesso: string = '';
  { il secondo fattore di TAccessoProva: acceso, e obbligatorio per chi ha il ruolo Amministratore }
  SecondoFattoreAcceso: Boolean = False;
  SecondoFattoreObbligatorio: Boolean = False;
  { che cosa ha ricevuto l'ultimo scambio col fornitore finto: quanto sono lunghi Verifier e Nonce }
  UltimoGiro: string = '';

const
  { il file del sito dei test: lo legge RegisterTestControllers }
  TestContext = '<?xml version="1.0" encoding="UTF-8"?>' + #10
    + '<beans>' + #10
    + '  <!-- uno per tutto il server, coi suoi valori -->' + #10
    + '  <bean id="contatore" class="TContatoreProva" scope="singleton">' + #10
    + '    <property name="Nome" value="conta &amp; somma"/>' + #10
    + '    <property name="passo" value="10"/>' + #10
    + '    <property name="Attivo" value="true"/>' + #10
    + '    <property name="Peso" value="2.5"/>' + #10
    + '  </bean>' + #10
    + '  <bean id="dao" class="TDaoProva"/>' + #10
    + '  <bean id="archivio" class="TArchivioProva" autowire="byType"/>' + #10
    + '  <job-queue db="prova"/>' + #10
    + '  <job id="queued" class="TJobProbe" queue="true"><property name="Dao" ref="dao"/></job>' + #10
    + '  <bean class="TCtlIniettato">' + #10
    + '    <property name="Dao" ref="dao"/>' + #10
    + '    <property name="Contatore" ref="contatore"/>' + #10
    + '    <property name="Archivio" ref="archivio"/>' + #10
    + '  </bean>' + #10
    + '  <bean class="TGuardiaIniettata" autowire="byType"/>' + #10
    + '  <bean id="accesso" class="TAccessoProva"/>' + #10
    + '  <bean class="TCtlAccesso" autowire="byType"/>' + #10
    + '  <action method="GET" path="/accesso/entra" class="TCtlAccesso" action="Entra"/>' + #10
    + '  <action method="GET" path="/accesso/chi" class="TCtlAccesso" action="Chi"/>' + #10
    + '  <action method="GET" path="/accesso/codice" class="TCtlAccesso" action="DaiCodice"/>' + #10
    + '  <action method="GET" path="/accesso/avvia" class="TCtlAccesso" action="Avvia"/>' + #10
    + '  <action method="GET" path="/accesso/indirizzo" class="TCtlAccesso" action="Indirizzo"/>' + #10
    + '  <action method="GET" path="/accesso/conferma" class="TCtlAccesso" action="Conferma"/>' + #10
    + '  <action method="GET" path="/accesso/fattore" class="TCtlAccesso" action="Fattore"/>' + #10
    + '  <action method="GET" path="/accesso/spegni" class="TCtlAccesso" action="Spegni"/>' + #10
    + '  <action method="GET" path="/accesso/riserva" class="TCtlAccesso" action="Riserva"/>' + #10
    + '  <action method="GET" path="/accesso/ricontrolla" class="TCtlAccesso" action="Ricontrolla"/>' + #10
    + '  <action method="GET" path="/accesso/riparti" class="TCtlAccesso" action="Riparti"/>' + #10
    + '  <action method="GET" path="/accesso/rientra" class="TCtlAccesso" action="Rientra"/>' + #10
    + '  <action method="GET" path="/accesso/attesa" class="TCtlAccesso" action="Attesa"/>' + #10
    + '  <action method="GET" path="/accesso/esci" class="TCtlAccesso" action="Esci"/>' + #10
    + '  <action method="GET" path="/accesso/tieni" class="TCtlAccesso" action="Tieni"/>' + #10
    + '  <action method="GET" path="/accesso/ricorda" class="TCtlAccesso" action="Ricorda"/>' + #10
    + '  <action method="GET" path="/accesso/pulisci" class="TCtlAccesso" action="Pulisci"/>' + #10
    + '  <action method="GET" path="/accesso/modulo" class="TCtlAccesso" action="Modulo"/>' + #10
    + '  <action method="POST" path="/accesso/invio" class="TCtlAccesso" action="Invio"/>' + #10
    + '  <action method="GET" path="/accesso/monouso" class="TCtlAccesso" action="Monouso"/>' + #10
    + '  <action method="GET" path="/accesso/guarda" class="TCtlAccesso" action="Guarda"/>' + #10
    + '  <action method="GET" path="/accesso/usa" class="TCtlAccesso" action="Usa"/>' + #10
    + '  <action method="GET" path="/accesso/lascia" class="TCtlAccesso" action="Lascia"/>' + #10
    + '  <action method="GET" path="/accesso/invecchia" class="TCtlAccesso" action="Invecchia"/>' + #10
    + '  <action method="GET" path="/accesso/torna" class="TCtlAccesso" action="Torna"/>' + #10
    + '  <!-- sotto /riservata serve essere entrati; due zone vogliono un ruolo; una resta aperta -->' + #10
    + '  <protect path="/riservata" login="/accesso/chi" except="/riservata/aperta"/>' + #10
    + '  <protect path="/riservata/capi/" role="capo, Amministratore"/>' + #10
    + '  <protect path="/riservata/ordini" role="ordini"/>' + #10
    + '  <controller path="/riservata/{dove}" class="TCtlTutto"/>' + #10
    + '  <protect path="/api/chiusa"/>' + #10
    + '  <action method="GET" path="/accesso/prepara" class="TCtlAccesso" action="Prepara"/>' + #10
    + '  <action method="GET" path="/accesso/parti" class="TCtlAccesso" action="Parti"/>' + #10
    + '  <action method="GET" path="/accesso/dal-fornitore" class="TCtlAccesso" action="DalFornitore"/>' + #10
    + '  <action method="GET" path="/accesso/partenza-vecchia" class="TCtlAccesso" action="PartenzaVecchia"/>' + #10
    + '  <action method="GET" path="/accesso/gettone" class="TCtlAccesso" action="Gettone"/>' + #10
    + '  <action method="GET" path="/accesso/gettoni" class="TCtlAccesso" action="Gettoni"/>' + #10
    + '  <action method="GET" path="/accesso/revoca" class="TCtlAccesso" action="Revoca"/>' + #10
    + '  <action method="GET" path="/accesso/scade" class="TCtlAccesso" action="Scade"/>' + #10
    + '  <!-- un servizio per i programmi: leggere è libero, togliere vuole un token, scrivere un token con l''ambito -->' + #10
    + '  <protect path="/servizio/chi" methods="delete"/>' + #10
    + '  <protect path="/servizio/scrivi" scope="scrittura, tutto"/>' + #10
    + '  <action method="GET" path="/servizio/chi" class="TCtlAccesso" action="Chi" api="true"/>' + #10
    + '  <action method="DELETE" path="/servizio/chi" class="TCtlAccesso" action="Chi" api="true"/>' + #10
    + '  <action method="POST" path="/servizio/scrivi" class="TCtlAccesso" action="Chi" api="true"/>' + #10
    + '  <action method="GET" path="/api/chiusa" class="TCtlApi" action="Stato" api="true"/>' + #10
    + '  <!-- le transazioni dichiarate: gli oggetti li crea il file, quindi sono le sottoclassi del generatore -->' + #10
    + '  <bean id="declaredDao" class="TDaoDichiarato"/>' + #10
    + '  <bean id="declaredService" class="TServizioDichiarato" autowire="byType"/>' + #10
    + '  <bean class="TCtlDichiarato" autowire="byType"/>' + #10
    + '  <controller path="/dichiarate" class="TCtlDichiarato"/>' + #10
    + '  <interceptor path="/iniettato" class="TGuardiaIniettata"/>' + #10
    + '  <controller path="/iniettato" class="TCtlIniettato"/>' + #10
    + '  <interceptor path="/api" class="TGuardiaApi"/>' + #10
    + '  <action method="POST" path="/api/cose" class="TCtlApi" action="Crea" api="true"/>' + #10
    + '  <action method="GET" path="/api/stato" class="TCtlApi" action="Stato" api="true"/>' + #10
    + '  <cors path="/api" origin="https://app.example.it, https://altra.example.it" max-age="60"/>' + #10
    + '</beans>' + #10;

procedure RegisterTestControllers;

implementation

const
  BASE = 'prova';

function SiNo(Value: Boolean): string;
begin
  if Value then
    Result := 'si'
  else
    Result := 'no';
end;

{ come WriteLn di un booleano in Free Pascal }
function Maiuscolo(Value: Boolean): string;
begin
  if Value then
    Result := 'TRUE'
  else
    Result := 'FALSE';
end;

{ ---------- TCtlProva ---------- }

procedure TCtlProva.Get;
var
  Azione: string;
begin
  Azione := QueryString('azione');
  case Azione of
    'vista':
      begin
        TArticolo(Bean('ArticoloDiProva')).Nome := 'dal controller';
        SetSession('visto', PspText('in sessione'));
        View('mostra');
      end;
    'radice':
      begin
        TArticolo(Bean('ArticoloDiProva')).Nome := 'per la radice';
        View('/vista-radice.psp');
      end;
    'sotto': View('sotto/dentro');
    'rimanda':
      begin
        Write('da buttare');
        Redirect('/altrove?x=1');
      end;
    'sempre': RedirectPermanent('/nuovo');
    'scrive':
      begin
        ContentType('text/plain; charset=utf-8');
        Write('scritto dal ');
        Write('controller');
      end;
    'prima':
      begin
        Write('prima|');
        View('mostra');
      end;
    'stato':
      begin
        Status(201, 'Created');
        Header('X-Prova', 'si');
        Write('creato');
      end;
    'nontrovata':
      begin
        NotFound();
        Write('non trovata');
      end;
    'errore': raise Exception.Create('guasto del controller');
    'gestito': raise EGestita.Create('previsto');
    'manca': View('non-esiste');
    'nome': View('../segreta');
    'oggetto': Bean('Nessuno');
    'rotta': View('rotta');
    'flash':
      begin
        Flash('avviso', 'salvato');
        Redirect('/ctl/leggeflash');
      end;
    'leggeflash': Write('[' + FlashValue('avviso') + ']');
    'token': Write(CsrfToken());
    'rinnova':
      begin
        SetSession('chi', PspText('ada'));
        RenewSession();
        Write('ok');
      end;
    'chi': Write('[' + SessionText('chi') + ']');
    'dev': Write(SiNo(DevMode()) + '|' + SiNo(HasView()));
    'limite':
      if RateLimit('prova-ctl', 2, 60) then
        Write('si')
      else
        Write('no:' + IntToStr(RateRetryAfter('prova-ctl')));
    'azzera':
      begin
        RateClear('prova-ctl');
        Write('azzerato');
      end;
    'posta':
      if not MailEnabled() then
        Write('no')
      else if SendMail('cliente@example.org', 'Prova', 'Testo della prova') then
        Write('spedita')
      else
        Write('non spedita');
    'postaricca':
      begin
        { ciò che si prepara vale per il SendMail dopo }
        MailHtml('<p>Testo <b>della</b> prova</p>');
        MailReplyTo('assistenza@example.org');
        MailCc('copia@example.org');
        MailBcc('archivio@example.org');
        MailAttach('righe.csv', '', 'a;b');
        MailAttachUpload('salvato.txt');
        if SendMail('cliente@example.org', 'Ricca dal controller', 'Testo della prova') then
          Write('spedita')
        else
          Write('non spedita');
      end;
    'postasbagliata': MailCc('non un indirizzo');
    'gettone': Write(RandomToken() + '|' + TokenHash('abc'));
    'pubblico': Write('[' + PublicUrl() + ']');
    'file':
      Write(IntToStr(FileCount()) + '|' + FileField(1) + '|' + FileName(1) + '|' + FileType(1) + '|'
        + IntToStr(FileSize(1)) + '|' + FileKind(1) + '|' + SiNo(SaveFile(1, 'salvato.txt')) + '|'
        + SiNo(SaveFile(1, 'salvato.txt')) + '|' + SiNo(UploadExists('salvato.txt')));
    'manda': SendFile('salvato.txt');
    'togli': Write(SiNo(DeleteUpload('salvato.txt')) + '|' + SiNo(DeleteUpload('salvato.txt')));
  else
    Write('azione sconosciuta');
  end;
end;

procedure TCtlProva.Post;
begin
  Write('post: ' + Form('campo'));
end;

function TCtlProva.OnError(E: Exception): Boolean;
begin
  Result := E is EGestita;
  if Result then
  begin
    Status(500, 'Internal Server Error');
    ContentType('text/plain; charset=utf-8');
    Write('gestito: ' + E.Message);
  end;
end;

procedure TCtlSoloGet.Get;
begin
  Write('solo get');
end;

procedure TCtlSenzaToken.Post;
begin
  Write('post senza token: ' + Form('campo'));
end;

function TCtlSenzaToken.PostNeedsToken: Boolean;
begin
  Result := False;
end;

procedure TCtlTutto.Handle;
begin
  { una risposta con la sua versione: a chi l'ha già basta un 304 }
  if (QueryString('versione') <> '') and NotModified(QueryString('versione')) then
    Exit;
  Write('tutto: ' + ServerVariable('REQUEST_METHOD') + ' ' + QueryString('dove'));
end;

{ ---------- TCtlAiuti ---------- }

{ Lo scenario «Tabella» del programma di riferimento: tre righe di testo. }
procedure TCtlAiuti.Tabella;
var
  Elenco: TPspTable;
  Riga, Righe, Totale: Int;
begin
  Totale := StrToIntDef(QueryString('totale'), 0);
  Righe := StrToIntDef(QueryString('righe'), 0);
  Elenco := TPspTable(Bean('TabellaDiProva'));
  Elenco.Setup('/listino?c=cucina&x="1"', 10);
  Elenco.AddColumn('nome', 'Nome <b>', True);
  Elenco.AddColumn('prezzo', 'Prezzo', True, 'numero');
  Elenco.AddColumn('note', 'Note', False);
  Elenco.ReadRequest('nome');
  Elenco.Total := Totale;
  Elenco.Caption := 'Listino & co';
  for Riga := 1 to Righe do
  begin
    Elenco.AddRow();
    Elenco.SetCell(Riga - 1, 'nome', 'Tè <' + IntToStr(Riga) + '>');
    Elenco.SetCellHtml(Riga - 1, 'prezzo', '<b>' + IntToStr(Riga) + '</b>');
  end;
  if QueryString('vista') <> '' then
  begin
    View('tabella');
    Exit;
  end;
  Write('[' + QueryString('o') + '|' + QueryString('d') + '|' + QueryString('p') + '|' + IntToStr(Totale) + '] '
    + Elenco.SortColumn + ' ' + Maiuscolo(Elenco.Descending) + ' ' + IntToStr(Elenco.Page) + ' '
    + IntToStr(Elenco.Pages) + ' ' + IntToStr(Elenco.Offset) + ' ' + IntToStr(Elenco.RowCount) + #10);
  Write(Elenco.Render() + #10);
  Write(Elenco.Cell(0, 'nome') + '|' + Elenco.Cell(9, 'nome') + '|' + Elenco.Cell(0, 'manca') + #10);
end;

{ Lo scenario del modulo nel programma di riferimento: due righe di testo. }
procedure TCtlAiuti.Modulo;
var
  Scheda: TPspForm;
  Articolo: TArticolo;
begin
  Scheda := TPspForm(Bean('ModuloDiProva'));
  { il blocco del campo in una vista: prima il modulo vuoto, poi quello con gli errori }
  if QueryString('blocco') <> '' then
  begin
    Articolo := TArticolo.Create();
    if IsPost() then
      Scheda.Validate(Articolo)
    else
      Scheda.Prepare(Articolo);
    View('blocco');
    Exit;
  end;
  { le regole dichiarate nella classe: dalla richiesta entrano solo i campi che nominano }
  if QueryString('regole') <> '' then
  begin
    Articolo := TArticolo.Create();
    if Scheda.Validate(Articolo) then
      Write('True ' + IntToStr(Articolo.Id) + ' [' + Articolo.Nome + '] ' + IntToStr(Articolo.PrezzoCent) + ' '
        + Maiuscolo(Articolo.Attivo) + ' ' + IntToStr(Articolo.Grande) + ' [' + Scheda.Value('id') + ']')
    else
      Write('False ' + IntToStr(Scheda.ErrorCount) + ' ' + Scheda.ErrorLine(1) + '|' + Scheda.ErrorLine(2) + ' ['
        + Articolo.Nome + ']');
    Exit;
  end;
  Scheda.Bind(['nome', 'id', 'prezzocent', 'attivo', 'grande', 'vuoto']);
  if QueryString('vista') <> '' then
  begin
    Scheda.Required('vuoto', 'Manca <vuoto>.');
    View('modulo');
    Exit;
  end;
  if QueryString('salva') <> '' then
  begin
    Scheda.SaveToSession('m.');
    Write('salvato');
    Exit;
  end;
  if QueryString('carica') <> '' then
  begin
    Scheda.LoadFromSession(['nome', 'id', 'mai'], 'm.');
    Write('[' + Scheda.Value('nome') + '|' + Scheda.Value('id') + '|' + Scheda.Value('mai') + ']');
    Exit;
  end;
  Scheda.SetValue('email', 'non-valida');
  Scheda.SetValue('cap', '2010');
  Scheda.SetValue('sigla', 'M1');
  Scheda.SetValue('scelta', 'blu');
  Scheda.SetValue('lungo', 'èèèèè😀');
  Scheda.Required('nome', 'manca il nome');
  Scheda.Required('vuoto', 'manca vuoto');
  Scheda.Required('vuoto', 'secondo errore');
  Scheda.Email('email', 'email no');
  Scheda.Email('vuoto', 'non conta');
  Scheda.Digits('cap', 5, 'cap no');
  Scheda.Letters('sigla', 2, 'sigla no');
  Scheda.OneOf('scelta', ['rosso', 'verde'], 'scelta no');
  Scheda.MaxLength('lungo', 6, 'lungo no');
  Scheda.MaxLength('nome', 3, 'nome ok');
  Articolo := TArticolo(Bean('ArticoloDiProva'));
  Articolo.Peso := 1.5;
  Scheda.CopyTo(Articolo, 'numero no');
  Write(Maiuscolo(Scheda.Valid()) + ' ' + IntToStr(Scheda.ErrorCount) + ' [' + Scheda.Value('nome') + '] ['
    + Scheda.Value('NOME') + '] ' + Scheda.Error('vuoto') + '|' + Scheda.Error('email') + '|' + Scheda.Error('cap')
    + '|' + Scheda.Error('sigla') + '|' + Scheda.Error('scelta') + '|' + Scheda.Error('lungo') + '|'
    + Scheda.Error('nome') + '|' + Scheda.Error('prezzocent') + '|' + Scheda.Error('grande') + '|'
    + Scheda.Error('id') + #10);
  Write(IntToStr(Articolo.Id) + ' [' + Articolo.Nome + '] ' + IntToStr(Articolo.PrezzoCent) + ' '
    + Maiuscolo(Articolo.Attivo) + ' ' + IntToStr(Articolo.Grande) + ' ' + IntToStr(Articolo.Doppio) + #10);
end;

{ Le date di Blaise in un modello: dal modulo (CopyTo), dalla base di dati (MapRow), in JSON. }
procedure TCtlAiuti.Date;
var
  Scheda: TPspForm;
  Scadenza: TScadenza;
  Archivio: TDaoProva;
begin
  Scheda := TPspForm(Bean('ModuloDiProva'));
  Scheda.Bind(['giorno', 'alle', 'quando']);
  Scadenza := TScadenza.Create();
  Scheda.CopyTo(Scadenza, 'numero no', 'data no');
  Write(IntToStr(Scheda.ErrorCount) + ' ' + Scheda.Error('giorno') + '|' + Scheda.Error('alle') + '|' + Scheda.Error('quando')
    + ' ' + PspJsonOf(Scadenza) + #10);
  Archivio := TDaoProva.Create(Db());
  Write('riga: ' + IntToStr(Archivio.LeggiDate(Scadenza)) + ' ' + PspJsonOf(Scadenza));
end;

procedure TCtlAiuti.Dati;
var
  Archivio: TDaoProva;
  Articolo: TArticolo;
  Primo, Secondo, Riempite: Int;
begin
  Archivio := TDaoProva.Create(Db());
  Archivio.Prepara();
  Primo := Archivio.Inserisci('tè', 450);
  Secondo := Archivio.Inserisci('caffè', 120);
  Write('creati ' + IntToStr(Primo) + ' ' + IntToStr(Secondo) + #10);
  Articolo := TArticolo(Bean('ArticoloDiProva'));
  Articolo.Peso := 9;
  Riempite := Archivio.Leggi(Primo, Articolo);
  Write('riga: ' + IntToStr(Riempite) + ' ' + PspJsonOf(Articolo) + #10);
  Write('manca: ' + IntToStr(Archivio.Leggi(99, Articolo)) + #10);
  { una transazione che fallisce a metà non lascia nulla }
  try
    Archivio.DueInsieme('latte', 'tè');
    Write('doppia: nessun errore' + #10);
  except
    on E: EPspDuplicateKey do
      Write('doppia: chiave doppia' + #10);
    on E: Exception do
      Write('doppia: ' + E.ClassName + ' ' + E.Message + #10);
  end;
  Write('conta: ' + IntToStr(Archivio.Conta()) + #10);
  { un errore del sito passa com'è, dopo l'annullamento }
  try
    Archivio.UnoPoiErrore('pane');
    Write('sito: nessun errore' + #10);
  except
    on E: EPspDataError do
      Write('sito: tradotto' + #10);
    on E: Exception do
      Write('sito: ' + E.Message + #10);
  end;
  Write('conta: ' + IntToStr(Archivio.Conta()) + #10);
  try
    Archivio.Guasto();
    Write('guasto: nessun errore' + #10);
  except
    on E: EPspDuplicateKey do
      Write('guasto: chiave doppia' + #10);
    on E: EPspDataError do
      Write('guasto: errore dei dati' + #10);
    on E: Exception do
      Write('guasto: ' + E.ClassName + #10);
  end;
  Archivio.DueInsieme('latte', 'pane');
  Write('conta: ' + IntToStr(Archivio.Conta()) + #10);
  { una transazione dentro un'altra si unisce a quella: tre righe, una conferma sola }
  Archivio.Annidate();
  Write('annidate: ' + IntToStr(Archivio.Conta()) + #10);
  { quella interna fallisce: anche se chi sta fuori ferma l'errore, non resta nulla }
  try
    Archivio.AnnidataRottaTaciuta();
    Write('taciuta: nessun errore' + #10);
  except
    on E: EPspDataError do
      Write('taciuta: ' + E.Message + #10);
    on E: Exception do
      Write('taciuta: ' + E.ClassName + #10);
  end;
  Write('conta: ' + IntToStr(Archivio.Conta()) + #10);
end;

procedure TCtlAiuti.Handle;
var
  Azione: string;
  Risposta: TPspJsonObject;
  Elenco: TPspJsonArray;
begin
  Azione := QueryString('azione');
  if Azione = 'tabella' then
    Tabella()
  else if Azione = 'modulo' then
    Modulo()
  else if Azione = 'dati' then
    Dati()
  else if Azione = 'date' then
    Date()
  else if Azione = 'json' then
  begin
    Risposta := TPspJsonObject.Create();
    Risposta.AddInteger('pezzi', 3);
    Risposta.AddText('avviso', 'Zoë "ok" <b>');
    Json(Risposta.Text());
  end
  else if Azione = 'jsontutto' then
  begin
    Elenco := TPspJsonArray.Create();
    Elenco.AddInteger(1);
    Elenco.AddText('due');
    Elenco.AddFloat(2.5);
    Elenco.AddBoolean(False);
    Elenco.AddNull();
    Elenco.AddObject(TPspJsonObject.Create());
    Risposta := TPspJsonObject.Create();
    Risposta.AddText('testo', 'a"b\c/d' + #9 + 'e' + #10 + 'f' + #1 + 'g è €');
    Risposta.AddBoolean('ok', True);
    Risposta.AddNull('niente');
    Risposta.AddFloat('reale', 0.1);
    Risposta.AddArray('valori', Elenco);
    Risposta.AddJson('oggetto', PspJsonOf(nil));
    Json(Risposta.Text());
  end
  else
    Write('azione sconosciuta');
end;

{ ---------- intercettori ---------- }

function TGuardiaProva.Before(Controller: TPspController): Boolean;
var
  Chiesto: string;
begin
  Result := True;
  Chiesto := QueryString('guardia');
  if Chiesto = 'ferma' then
  begin
    Status(403, 'Forbidden');
    Write('fermato');
    Result := False;
  end
  else if Chiesto = 'rimanda' then
  begin
    Redirect('/ingresso');
    Result := False;
  end
  else if Chiesto = 'dopo' then
    Write('[prima]');
end;

procedure TGuardiaProva.After(Controller: TPspController);
begin
  if QueryString('guardia') = 'dopo' then
    Write('[dopo: vista ' + SiNo(Controller.HasView()) + ']');
end;

function TGuardiaZona.Before(Controller: TPspController): Boolean;
begin
  Header('X-Zona', 'si');
  Result := True;
end;

{ ---------- TDaoProva ---------- }

procedure TDaoProva.Prepara;
begin
  Db().Prepare(BASE, 'create table if not exists articoli (id integer primary key, nome text not null unique, '
    + 'prezzo_cent integer, peso real, attivo integer, grande bigint)');
  Db().Execute();
end;

function TDaoProva.Inserisci(const Nome: string; PrezzoCent: Int): Int;
begin
  Db().Prepare(BASE, 'insert into articoli (nome, prezzo_cent, peso, attivo, grande) values (:nome, :prezzo, :peso, :attivo, :grande)');
  Db().ParamText('nome', Nome);
  Db().ParamInteger('prezzo', PrezzoCent);
  Db().ParamFloat('peso', 0.25);
  Db().ParamBoolean('attivo', True);
  { FieldInt, come nelle pagine e nella versione per Free Pascal, dà un intero a 32 bit }
  Db().ParamInteger('grande', 2000000000);
  Db().Execute();
  Result := Int(Db().LastId(BASE));
end;

function TDaoProva.Leggi(Id: Int; Articolo: TArticolo): Int;
begin
  { una colonna senza proprietà, una proprietà di sola lettura, una colonna NULL: tutte saltate }
  Db().Prepare(BASE, 'select id, nome, prezzo_cent, peso, attivo, grande, nome as sconosciuta, id as doppio, '
    + 'null as testo_nullo from articoli where id = :id');
  Db().ParamInteger('id', Id);
  if Db().EOF() then
    Exit(-1);
  Result := MapRow(Articolo);
end;

function TDaoProva.LeggiDate(Scadenza: TScadenza): Int;
begin
  Db().Prepare(BASE, 'select :giorno as giorno, :alle as alle, :quando as quando, :visto as visto, null as altro');
  Db().ParamDate('giorno', MakeDate(2024, 2, 29));
  Db().ParamTime('alle', MakeTime(6, 45, 0));
  Db().ParamDateTime('quando', MakeDateTime(MakeDate(1800, 6, 15), MakeTime(23, 59, 58)));
  Db().ParamInstant('visto', MakeInstantUnix(86400));
  Result := MapRow(Scadenza);
end;

function TDaoProva.Conta: Int;
begin
  Db().Prepare(BASE, 'select count(*) as quante from articoli');
  Result := Int(Db().FieldInt('quante'));
end;

procedure TDaoProva.InserisciDue;
begin
  Inserisci(FPrimo, 1);
  Inserisci(FSecondo, 2);
end;

procedure TDaoProva.InserisciERompi;
begin
  Inserisci(FPrimo, 1);
  raise Exception.Create('errore del sito');
end;

procedure TDaoProva.SqlSbagliato;
begin
  Db().Prepare(BASE, 'select niente from nessuna_tabella');
  Db().EOF();
end;

procedure TDaoProva.DueInsieme(const Primo, Secondo: string);
begin
  FPrimo := Primo;
  FSecondo := Secondo;
  InTransaction(BASE, @InserisciDue);
end;

procedure TDaoProva.UnoPoiErrore(const Nome: string);
begin
  FPrimo := Nome;
  InTransaction(BASE, @InserisciERompi);
end;

procedure TDaoProva.UnoEAltriDue;
begin
  Inserisci('olio', 3);
  DueInsieme('sale', 'aceto');
end;

procedure TDaoProva.Annidate;
begin
  InTransaction(BASE, @UnoEAltriDue);
end;

procedure TDaoProva.UnoEUnoRottoTaciuto;
begin
  Inserisci('riso', 4);
  try
    UnoPoiErrore('farro');
  except
    on E: Exception do
      FSecondo := 'taciuto';
  end;
end;

procedure TDaoProva.AnnidataRottaTaciuta;
begin
  InTransaction(BASE, @UnoEUnoRottoTaciuto);
end;

procedure TDaoProva.Guasto;
begin
  Guarded(@SqlSbagliato);
end;

{ ---------- le transazioni dichiarate ---------- }

procedure TDaoDichiarato.Prepara;
begin
  Db().Prepare(BASE, 'create table if not exists dichiarate (id integer primary key, nome text not null unique)');
  Db().Execute();
end;

function TDaoDichiarato.Inserisci(const Nome: string): Int;
begin
  Db().Prepare(BASE, 'insert into dichiarate (nome) values (:nome)');
  Db().ParamText('nome', Nome);
  Db().Execute();
  Result := Int(Db().LastId(BASE));
end;

function TDaoDichiarato.Conta: Int;
begin
  Db().Prepare(BASE, 'select count(*) as quante from dichiarate');
  Result := Int(Db().FieldInt('quante'));
end;

procedure TDaoDichiarato.DueDichiarate(const Primo, Secondo: string);
begin
  Inserisci(Primo);
  Inserisci(Secondo);
end;

procedure TDaoDichiarato.UnoPoiGuasto(const Nome: string);
begin
  Inserisci(Nome);
  raise Exception.Create('errore del sito');
end;

function TDaoDichiarato.UnoEConta(const Nome: string): Int;
begin
  Inserisci(Nome);
  Result := Conta();
end;

function TDaoDichiarato.ContaInLettura: Int;
begin
  Result := Conta();
  if not Db().ReadOnly(BASE) then
    Result := -1;
end;

procedure TDaoDichiarato.ScriveInLettura(const Nome: string);
begin
  Inserisci(Nome);
end;

procedure TDaoDichiarato.UnoSullaBase(const Nome: string);
begin
  Inserisci(Nome);
  if not Db().InTransaction(BASE) or Db().ReadOnly(BASE) then
    raise Exception.Create('attesa una transazione che scrive');
end;

procedure TDaoDichiarato.SuUnaBaseCheManca;
begin
  Conta();
end;

procedure TDaoDichiarato.UnoAParte(const Nome: string);
begin
  Inserisci(Nome);
end;

procedure TServizioDichiarato.UnoAParteEGuasto(const Nome: string);
begin
  Dao.UnoAParte(Nome);
  if not Db().InTransaction(BASE) then
    raise Exception.Create('la transazione del servizio non è tornata');
  raise Exception.Create('errore del sito');
end;

function TServizioDichiarato.Dentro: Boolean;
begin
  Result := Db().InTransaction(BASE);
end;

function TServizioDichiarato.Aperta: Boolean;
begin
  Result := Dentro();
end;

procedure TServizioDichiarato.TreInsieme(const Primo, Secondo, Terzo: string);
begin
  Dao.Inserisci(Primo);
  Dao.DueDichiarate(Secondo, Terzo);
end;

procedure TServizioDichiarato.TaceIlGuasto(const Nome: string);
begin
  Dao.Inserisci(Nome);
  try
    Dao.UnoPoiGuasto(Nome + ' bis');
  except
    on E: Exception do
      Dao.Conta();
  end;
end;

procedure TCtlDichiarato.Get;
begin
  Dao.Prepara();
  Write('classe: ' + Dao.ClassName + ', nel sito ' + PspSiteClassName(Dao) + #10);
  Dao.DueDichiarate('latte', 'pane');
  Write('due: ' + IntToStr(Dao.Conta()) + #10);
  { la seconda riga è doppia: non resta nemmeno la prima, e l'errore è tradotto }
  try
    Dao.DueDichiarate('sale', 'latte');
    Write('doppia: nessun errore' + #10);
  except
    on E: EPspDuplicateKey do
      Write('doppia: chiave doppia' + #10);
    on E: Exception do
      Write('doppia: ' + E.ClassName + ' ' + E.Message + #10);
  end;
  Write('conta: ' + IntToStr(Dao.Conta()) + #10);
  { un errore del sito passa com'è, dopo l'annullamento }
  try
    Dao.UnoPoiGuasto('olio');
    Write('sito: nessun errore' + #10);
  except
    on E: EPspDataError do
      Write('sito: tradotto' + #10);
    on E: Exception do
      Write('sito: ' + E.Message + #10);
  end;
  Write('conta: ' + IntToStr(Dao.Conta()) + #10);
  Write('funzione: ' + IntToStr(Dao.UnoEConta('riso')) + #10);
  { il servizio apre, il DAO si unisce: tre righe, una conferma sola }
  Servizio.TreInsieme('aceto', 'burro', 'ceci');
  Write('tre: ' + IntToStr(Dao.Conta()) + #10);
  try
    Servizio.TreInsieme('dado', 'erbe', 'aceto');
    Write('tre rotte: nessun errore' + #10);
  except
    on E: EPspDuplicateKey do
      Write('tre rotte: chiave doppia' + #10);
    on E: Exception do
      Write('tre rotte: ' + E.ClassName + ' ' + E.Message + #10);
  end;
  Write('conta: ' + IntToStr(Dao.Conta()) + #10);
  try
    Servizio.TaceIlGuasto('farro');
    Write('taciuta: nessun errore' + #10);
  except
    on E: EPspDataError do
      Write('taciuta: ' + E.Message + #10);
    on E: Exception do
      Write('taciuta: ' + E.ClassName + #10);
  end;
  Write('conta: ' + IntToStr(Dao.Conta()) + #10);
  Write('dentro: ' + SiNo(Servizio.Aperta()) + ', dopo: ' + SiNo(Db().InTransaction(BASE)) + #10);
  { una transazione aperta da chi chiama: il metodo si unisce, e ad annullare è chi l'ha aperta }
  Db().BeginTransaction(BASE);
  Dao.DueDichiarate('gelato', 'hummus');
  Write('unita: ' + IntToStr(Dao.Conta()) + ' ' + SiNo(Db().InTransaction(BASE)) + #10);
  Db().Rollback(BASE);
  Write('annullata: ' + IntToStr(Dao.Conta()) + #10);
  { sola lettura: si legge, e una scrittura è rifiutata prima di arrivare alla base }
  Write('lettura: ' + IntToStr(Dao.ContaInLettura()) + #10);
  try
    Dao.ScriveInLettura('zucca');
    Write('scrive: nessun errore' + #10);
  except
    on E: EPspDataError do
      Write('scrive: ' + E.Message + #10);
    on E: Exception do
      Write('scrive: ' + E.ClassName + ' ' + E.Message + #10);
  end;
  Write('conta: ' + IntToStr(Dao.Conta()) + #10);
  { finita quella, la stessa connessione scrive di nuovo; e la base si può dire per nome }
  Dao.UnoSullaBase('zucca');
  Write('per nome: ' + IntToStr(Dao.Conta()) + #10);
  try
    Dao.SuUnaBaseCheManca();
    Write('manca: nessun errore' + #10);
  except
    on E: Exception do
      Write('manca: ' + E.Message + #10);
  end;
  { dentro una transazione che scrive, un metodo di sola lettura si unisce a quella com'è }
  Db().BeginTransaction(BASE);
  Write('unita in lettura: ' + IntToStr(Dao.ContaInLettura()) + #10);
  Dao.Inserisci('yogurt');
  Db().Commit(BASE);
  Write('alla fine: ' + IntToStr(Dao.Conta()) + #10);
  { requires-new: senza una transazione intorno è una transazione come le altre }
  Dao.UnoAParte('kiwi');
  Write('a parte: ' + IntToStr(Dao.Conta()) + #10);
  { dentro quella del servizio è un'altra: il servizio fallisce e si annulla, la riga a parte resta }
  try
    Servizio.UnoAParteEGuasto('lime');
    Write('a parte e guasto: nessun errore' + #10);
  except
    on E: Exception do
      Write('a parte e guasto: ' + E.Message + #10);
  end;
  Write('resta: ' + IntToStr(Dao.Conta()) + ', dopo: ' + SiNo(Db().InTransaction(BASE)));
end;

constructor TDatiDiProva.Create;
begin
  inherited Create();
  FQuanti := 1;
  FRuolo := 'ospite';
end;

procedure TCtlAzioni.Registra(Id: Int; Dati: TDatiDiProva);
var
  Attivo: string;
begin
  Attivo := 'no';
  if Dati.Attivo then
    Attivo := 'si';
  Write(IntToStr(Id) + '|' + Dati.Nome + '|' + IntToStr(Dati.Quanti) + '|' + Attivo + '|'
    + PspFloatText(Dati.Prezzo) + '|' + Dati.Ruolo);
end;

procedure TCtlApi.Crea(Dati: TRigaDiProva);
begin
  Created('/api/cose/' + IntToStr(Dati.Prodotto));
  Json(PspJsonOf(Dati));
end;

procedure TCtlApi.Stato;
begin
  if IsApi() then
    Json('{"ok":true}');
end;

function TGuardiaApi.Before(Controller: TPspController): Boolean;
begin
  Result := SecretMatches(BearerToken(), 'chiave-di-prova');
  if not Result then
    Unauthorized('serve un token');
end;

procedure TCtlAzioni.Ordina(Dati: TOrdineDiProva);
begin
  Json(PspJsonOf(Dati));
end;

procedure TCtlAzioni.Pagina(Numero: Int);
var
  Elenco: TPspJsonArray;
  Riga: TRigaDiProva;
  Indice: Int;
begin
  Elenco := TPspJsonArray.Create();
  for Indice := 1 to 2 do
  begin
    Riga := TRigaDiProva.Create();
    Riga.Prodotto := Numero * 10 + Indice;
    Riga.Quanti := Indice;
    Elenco.AddBean(Riga);
  end;
  Json(PspJsonPage(Elenco, Numero, 2, 5));
end;

procedure TCtlAzioni.Esiti(const Quale: string);
begin
  if Quale = 'creato' then
  begin
    Created('/azioni/9');
    Json('{"id":9}');
  end
  else if Quale = 'nulla' then
    NoContent()
  else if Quale = 'conflitto' then
    Conflict('il nome «Ada» c''è già')
  else if Quale = 'invalido' then
    Unprocessable('il nome manca')
  else if WantsJson() then
    Write('json')
  else
    Write('altro');
end;

procedure TCtlAzioni.Corpo(const Righe: string);
begin
  Write(Righe + '|' + Form('nome') + '|' + IntToStr(Length(RequestBody())));
end;

procedure TCtlAzioni.Prenota(Giorno: TDate; Alle: TTime; Entro: TDateTime; Dati: TDateDiProva);
begin
  Write(Giorno.ToString() + '|' + Alle.ToString() + '|' + Entro.ToString() + '|' + Dati.Nascita.ToString() + '|'
    + Dati.Sveglia.ToString() + '|' + Dati.Quando.ToString());
end;

procedure TCtlAzioni.Elenco;
begin
  Write('elenco');
end;

procedure TCtlAzioni.Scheda(Id: Int);
begin
  if Id = 13 then
    raise Exception.Create('azione rotta');
  Write('scheda ' + IntToStr(Id) + ' (' + ActionName() + ')');
end;

procedure TCtlAzioni.Salva(Id: Int; const Campo: string);
begin
  Write('salvato ' + IntToStr(Id) + ': ' + Campo);
end;

procedure TCtlAzioni.Togli(Id: Int);
begin
  Write('tolto ' + IntToStr(Id));
end;

procedure TCtlAzioni.Cerca(const Testo: string; Pagina: Int; Solo: Boolean; Prezzo: Float64);
var
  Risposta: string;
begin
  Risposta := Testo + '|' + IntToStr(Pagina) + '|';
  if Solo then
    Risposta := Risposta + 'si|'
  else
    Risposta := Risposta + 'no|';
  Write(Risposta + PspFloatText(Prezzo));
end;

procedure TCtlAzioniChiuse.BadRequest(const Detail: string);
begin
  Status(422, 'Unprocessable Content');
  Write('no: ' + Detail);
end;

procedure TCtlAzioniChiuse.Handle;
begin
  if QueryString('chiave') <> 'si' then
  begin
    Status(403, 'Forbidden');
    Write('chiuso');
  end
  else
    inherited Handle();
end;

procedure TErroriDiProva.NotAllowed(const Allowed: string);
begin
  Write('non ammesso, solo: ' + Allowed);
end;

function TErroriDiProva.PageFailed(const Detail: string): Boolean;
begin
  if QueryString('pagina') = 'rotta' then
    raise Exception.Create('anche la pagina d''errore è rotta');
  Result := QueryString('pagina') = 'si';
  if Result then
    Write('qualcosa non ha funzionato (' + Detail + ')');
end;

procedure TErroriDiProva.Forbidden(const Detail: string);
begin
  Write('vietato: ' + Detail);
end;

procedure TErroriDiProva.Missing;
begin
  if QueryString('vista') = 'si' then
  begin
    TArticolo(Bean('ArticoloDiProva')).Nome := 'non trovata';
    View('mostra');
  end
  else
    Write('qui non c''è nulla: ' + ServerVariable('REQUEST_METHOD'));
end;

function TErroriDiProva.Failed(Controller: TPspController; E: Exception): Boolean;
begin
  Result := QueryString('centrale') = 'si';
  if not Result then
    Exit;
  Status(503, 'Service Unavailable');
  Write('centrale: ' + Controller.ClassName + ': ' + E.Message);
end;

procedure TDispatcherDiProva.Invoke(Controller: TPspController; Context: TPspBeanContext);
begin
  Context.Emit('[' + Controller.ClassName + ']');
  inherited Invoke(Controller, Context);
end;

function TDispatcherDiProva.Failed(Controller: TPspController; Context: TPspBeanContext; E: Exception): Boolean;
begin
  Result := inherited Failed(Controller, Context, E);
  if Result then
    Exit;
  Context.SetStatus(500, 'Internal Server Error');
  Context.Emit('dal dispatcher: ' + E.Message);
  Result := True;
end;

function TContatoreProva.Prossimo: Int;
begin
  FTotale := FTotale + FPasso;
  Result := FTotale;
end;

function TContatoreDoppio.Prossimo: Int;
begin
  Result := 2 * inherited Prossimo();
end;

procedure TJobProbe.Run;
var
  Wanted: string;
begin
  FDao.Prepara();
  { per un lavoro in coda che cosa fare lo dice il testo che riceve }
  Wanted := FMode;
  if Wanted = '' then
    Wanted := Payload;
  if Wanted = 'session' then
    SessionText('visto')
  else if Wanted = 'again' then
    Enqueue('mailer', 'chiesto da un lavoro')
  else if (Wanted = 'flaky') and (Attempt < 2) then
    raise Exception.Create('la prima volta non va')
  else if Wanted = 'letter' then
  begin
    MailReplyTo('bottega@example.com');
    SendMailLater('anna@example.com', 'Dal lavoro, in coda', 'Testo');
  end
  else if Wanted = 'direct' then
  begin
    MailHtml('<p>Dal lavoro</p>');
    if not SendMail('anna@example.com', 'Dal lavoro, subito', 'Testo') then
      raise Exception.Create('la lettera non è partita');
  end
  else if Wanted = 'broken' then
  begin
    { una riga scritta in una transazione che resta aperta: a fine giro non deve restare }
    Db().BeginTransaction(BASE);
    FDao.Inserisci('lasciato a metà', 1);
    raise Exception.Create('giro rotto');
  end
  else
    FDao.Inserisci('giro ' + IntToStr(FDao.Conta() + 1), 1);
end;

function THealthProbe.Check: string;
begin
  if FProblem = 'boom' then
    raise Exception.Create('il controllo è caduto');
  Result := FProblem;
end;

function TArchivioProva.Chi: string;
begin
  Result := QueryString('chi');
end;

procedure TCtlIniettato.Get;
var
  Text: string;
begin
  Text := Contatore.Nome + '|' + IntToStr(Contatore.Prossimo());
  if Contatore.Attivo then
    Text := Text + '|attivo';
  Text := Text + '|' + IntToStr(Round(Contatore.Peso * 4));
  Dao.Prepara();
  Text := Text + '|righe ' + IntToStr(Dao.Conta());
  { lo stesso DAO per tutta la richiesta, lo stesso contatore per tutto il server }
  if Archivio.Dao = Dao then
    Text := Text + '|stesso dao';
  if Archivio.Contatore = Contatore then
    Text := Text + '|stesso contatore';
  if QueryString('accoda') <> '' then
    Enqueue('queued', QueryString('accoda'));
  if QueryString('lettera') <> '' then
  begin
    MailHtml('<p>Grazie</p>');
    MailCc('copia@example.com');
    SendMailLater(QueryString('lettera'), 'In coda dal controller', 'Grazie');
  end;
  Write(Text + '|' + Archivio.Chi());
end;

function TGuardiaIniettata.Before(Controller: TPspController): Boolean;
begin
  Result := True;
  if (Contatore <> nil) and (Archivio <> nil) and (TCtlIniettato(Controller).Archivio = Archivio) then
    Write('[guardia ' + Archivio.Chi() + ']');
end;

var
  { l'impronta di «segreta»: calcolata una volta, costa due decimi di secondo }
  ImprontaDiProva: string = '';

function UtenteDiProva(const Id: string; Account: TPspUser): Boolean;
begin
  if ImprontaDiProva = '' then
    ImprontaDiProva := PspPasswordHash('segreta');
  Result := (Id = '1') or (Id = '2');
  if not Result then
    Exit;
  Account.Id := Id;
  Account.PasswordHash := ImprontaDiProva;
  if Id = '1' then
  begin
    Account.Name := 'ada';
    Account.Roles := 'Amministratore, catalogo';
    Account.Active := True;
    Account.Version := VersioneDiAda;
  end
  else
  begin
    Account.Name := 'bea';
    Account.Roles := 'ordini';
    Account.Active := False;
    Account.Version := 1;
  end;
end;

function TFornitoreFinto.Fetch(const Method, Address, Body, Authorization: string; out Status: Int; out Answer: string): Boolean;
begin
  Status := 200;
  Answer := '{"issuer":"https://fornitore.example","authorization_endpoint":"https://fornitore.example/entra",'
    + '"token_endpoint":"https://fornitore.example/token","jwks_uri":"https://fornitore.example/chiavi"}';
  Result := True;
end;

function TFornitoreFinto.Redeem(const Code, Verifier, Nonce: string): TPspOidcClaims;
begin
  UltimoGiro := IntToStr(Length(Verifier)) + '/' + IntToStr(Length(Nonce));
  if Code = 'guasto' then
    raise EPspOidc.Create('OpenID: scambio del codice: il fornitore ha risposto 400 (invalid_grant)');
  Result := TPspOidcClaims.Create();
  Result.Issuer := Issuer;
  Result.Subject := 'soggetto-' + Code;
  Result.EmailVerified := Code <> 'non-verificato';
  if Code = 'non-verificato' then
    Result.Email := 'ada@example.com'
  else if Code = 'senza-posta' then
    Result.Email := ''
  else
    Result.Email := Code + '@example.com';
end;

var
  FornitoreFinto: TFornitoreFinto;

function FornitoreDiProva: TFornitoreFinto;
begin
  if FornitoreFinto = nil then
    FornitoreFinto := TFornitoreFinto.Create('https://fornitore.example', 'sito-di-prova', 'segreto', 'https://sito.example/accesso/torna');
  Result := FornitoreFinto;
end;

{ chi arriva da fuori è l'utente del sito con quell'indirizzo, se il fornitore l'ha verificato }
function TAccessoProva.FindExternal(Claims: TPspOidcClaims; Account: TPspUser): Boolean;
begin
  Result := False;
  if not Claims.EmailVerified then
    Exit;
  if Claims.Email = 'ada@example.com' then
    Result := UtenteDiProva('1', Account)
  else if Claims.Email = 'bea@example.com' then
    Result := UtenteDiProva('2', Account);
end;

constructor TAccessoProva.Create;
begin
  inherited Create();
  MaxPerAddress := 3;
  MaxTokenFailures := 8;
  SecondFactor := SecondoFattoreAcceso;
end;

function TAccessoProva.SecondFactorRequired(Account: TPspUser): Boolean;
begin
  Result := SecondoFattoreObbligatorio and Account.HasRole('Amministratore');
end;

procedure TAccessoProva.TotpChanged(const UserId: string; Active: Boolean);
begin
  if Active then
    AvvisiDiAccesso := AvvisiDiAccesso + '#' + UserId
  else
    AvvisiDiAccesso := AvvisiDiAccesso + '~' + UserId;
end;

function TAccessoProva.FindByName(const Name: string; Account: TPspUser): Boolean;
begin
  Result := False;
  if LowerCase(Name) = 'ada' then
    Result := UtenteDiProva('1', Account)
  else if LowerCase(Name) = 'bea' then
    Result := UtenteDiProva('2', Account);
end;

function TAccessoProva.FindById(const Id: string; Account: TPspUser): Boolean;
begin
  Result := UtenteDiProva(Id, Account);
end;

procedure TAccessoProva.Entered(Account: TPspUser);
begin
  AvvisiDiAccesso := AvvisiDiAccesso + '+' + Account.Name;
  if EnteredFrom() <> '' then
    AvvisiDiAccesso := AvvisiDiAccesso + ' da ' + EnteredFrom();
end;

procedure TAccessoProva.Refused(const Name: string; TooMany: Boolean);
begin
  if TooMany then
    AvvisiDiAccesso := AvvisiDiAccesso + '!' + Name
  else
    AvvisiDiAccesso := AvvisiDiAccesso + '?' + Name;
end;

procedure TAccessoProva.Left(Account: TPspUser);
begin
  AvvisiDiAccesso := AvvisiDiAccesso + '-' + Account.Name;
end;

function TAccessoProva.TokenBase: string;
begin
  Result := BASE;
end;

procedure TAccessoProva.TokenIssued(Account: TPspUser; Token: TPspToken);
begin
  AvvisiDiAccesso := AvvisiDiAccesso + '*' + Token.Name;
end;

procedure TAccessoProva.TokenRevoked(Account: TPspUser; const Id: string);
begin
  AvvisiDiAccesso := AvvisiDiAccesso + '/' + Account.Name;
end;

procedure TCtlAccesso.Prepara;
begin
  Db().Prepare(BASE, PspTokenTableSql);
  Db().Execute();
  Db().Prepare(BASE, PspOnceTableSql);
  Db().Execute();
  Db().Prepare(BASE, PspTotpTableSql);
  Db().Execute();
  Db().Prepare(BASE, PspTotpCodesTableSql);
  Db().Execute();
  Write('pronta');
end;

procedure TCtlAccesso.Gettone(const Nome, Ambito: string; Giorni: Int);
begin
  try
    Write(Accesso.IssueToken(Nome, Ambito, Giorni));
  except
    on E: Exception do
      Write('errore: ' + E.Message);
  end;
end;

procedure TCtlAccesso.Gettoni;
var
  Elenco: TList<TPspToken>;
  Index: Int;
  Text: string;
begin
  Elenco := Accesso.Tokens();
  Text := '';
  for Index := 0 to Elenco.Count - 1 do
  begin
    Text := Text + Elenco[Index].Name + '|' + Elenco[Index].Scope;
    if Elenco[Index].ExpiresAt = 0 then
      Text := Text + '|mai;'
    else if Elenco[Index].ExpiresAt - Elenco[Index].CreatedAt = 30 * 86400 then
      Text := Text + '|trenta giorni;'
    else
      Text := Text + '|altro;';
  end;
  Write(Text);
end;

procedure TCtlAccesso.Revoca(const Quale: string);
begin
  Write(SiNo(Accesso.RevokeToken(Quale)));
end;

procedure TCtlAccesso.Scade(const Quale: string);
begin
  Db().Prepare(BASE, 'update psp_tokens set expires_at = 1 where id = :id');
  Db().ParamText('id', Quale);
  Write(IntToStr(Db().Execute()));
end;

function EsitoDiAccesso(Accesso: TAccessoProva; Esito: TPspLoginResult): string;
begin
  Result := '';
  case Esito of
    plEntered: Result := 'entrato ' + Accesso.CurrentUser().Name;
    plRefused: Result := 'rifiutato';
    plTooMany:
      if Accesso.RetryAfter() > 0 then
        Result := 'troppi'
      else
        Result := 'troppi senza attesa';
    plSecondFactor: Result := 'codice';
    plEnroll: Result := 'attiva';
  end;
end;

function InFila(Codici: TList<String>): string;
var
  Indice: Int;
begin
  Result := '';
  for Indice := 0 to Codici.Count - 1 do
  begin
    if Indice > 0 then
      Result := Result + ' ';
    Result := Result + Codici[Indice];
  end;
end;

procedure TCtlAccesso.Entra(const Nome, Parola: string);
begin
  Write(EsitoDiAccesso(Accesso, Accesso.Login(Nome, Parola)));
end;

procedure TCtlAccesso.DaiCodice(const Codice: string);
begin
  Write(EsitoDiAccesso(Accesso, Accesso.LoginCode(Codice)));
end;

procedure TCtlAccesso.Avvia;
begin
  try
    Write(Accesso.TotpBegin());
  except
    on E: Exception do
      Write('errore: ' + E.Message);
  end;
end;

procedure TCtlAccesso.Indirizzo;
begin
  Write(Accesso.TotpUri('Sito di prova'));
end;

procedure TCtlAccesso.Conferma(const Codice: string);
var
  Codici: TList<String>;
begin
  Codici := TList<String>.Create();
  try
    if Accesso.TotpConfirm(Codice, Codici) then
      Write('attivo: ' + InFila(Codici))
    else
      Write('no');
  except
    on E: Exception do
      Write('errore: ' + E.Message);
  end;
end;

procedure TCtlAccesso.Fattore;
var
  Testo: string;
  Passo: TPspLoginResult;
begin
  Passo := Accesso.PendingStep();
  if Passo = plSecondFactor then
    Testo := 'manca il codice a ' + Accesso.PendingUser().Name
  else if Passo = plEnroll then
    Testo := 'deve attivare ' + Accesso.PendingUser().Name
  else
    Testo := 'nessuno a metà';
  if Accesso.Authenticated() then
  begin
    if Accesso.TotpActive() then
      Testo := Testo + '|attivo|'
    else
      Testo := Testo + '|spento|';
    Testo := Testo + IntToStr(Accesso.TotpCodesLeft());
  end;
  Write(Testo);
end;

procedure TCtlAccesso.Spegni(const Chi: string);
var
  Tolto: Boolean;
begin
  if Chi = '' then
    Tolto := Accesso.TotpDisable()
  else
    Tolto := Accesso.TotpDisableFor(Chi);
  if Tolto then
    Write('tolto')
  else
    Write('non c''era');
end;

procedure TCtlAccesso.Riserva;
var
  Codici: TList<String>;
begin
  Codici := TList<String>.Create();
  try
    Accesso.TotpNewCodes(Codici);
    Write(InFila(Codici));
  except
    on E: Exception do
      Write('errore: ' + E.Message);
  end;
end;

procedure TCtlAccesso.Ricontrolla(const Codice: string);
begin
  if Accesso.TotpCheck(Codice) then
    Write('giusto')
  else
    Write('sbagliato');
end;

{ come se l'ultimo codice fosse di molto tempo fa: i test non aspettano mezzo minuto }
procedure TCtlAccesso.Riparti;
begin
  Db().Prepare(BASE, 'update psp_totp set last_step = 0');
  Write(IntToStr(Db().Execute()));
end;

{ ada torna da un collegamento di recupero: senza parola, ma non senza secondo fattore }
procedure TCtlAccesso.Rientra;
var
  Ada: TPspUser;
begin
  Ada := TPspUser.Create();
  UtenteDiProva('1', Ada);
  Write(EsitoDiAccesso(Accesso, Accesso.SignInStep(Ada)));
end;

procedure TCtlAccesso.Parti;
begin
  Write(Accesso.ExternalBegin(FornitoreDiProva()));
end;

procedure TCtlAccesso.DalFornitore(const Codice, Stato: string);
begin
  Write(EsitoDiAccesso(Accesso, Accesso.LoginExternal(FornitoreDiProva(), Codice, Stato)) + '|' + Accesso.ExternalReason());
end;

{ una partenza di molto tempo fa, con lo «state» che il test conosce }
procedure TCtlAccesso.PartenzaVecchia;
begin
  SetSession(PspAuthSessionExternal, PspText('1000:stato-vecchio:nonce:verifier:impronta'));
  Write('fatto');
end;

{ una parola data molto tempo fa }
procedure TCtlAccesso.Attesa;
begin
  SetSession(PspAuthSessionPending, PspText('1000:1'));
  Write('fatto');
end;

procedure TCtlAccesso.Chi;
var
  Text: string;
begin
  if not Accesso.Authenticated() then
  begin
    Write('nessuno');
    Exit;
  end;
  Text := Accesso.CurrentUser().Name + '|' + Accesso.CurrentUser().Id;
  if Accesso.HasRole('amministratore') then
    Text := Text + '|amministratore';
  if Accesso.HasRole('CATALOGO') then
    Text := Text + '|catalogo';
  if Accesso.HasRole('ordini') or Accesso.HasRole('') or Accesso.HasRole('cata') then
    Text := Text + '|di troppo';
  if Accesso.ViaToken() then
  begin
    Text := Text + '|token';
    if Accesso.HasScope('scrittura') then
      Text := Text + '|scrittura';
  end;
  Write(Text);
end;

procedure TCtlAccesso.Modulo;
begin
  Write(OnceToken());
end;

procedure TCtlAccesso.Invio;
begin
  if OnceValid() then
    Write('accettato')
  else
    Write('già inviato');
end;

procedure TCtlAccesso.Monouso(const Scopo, Carico: string; Minuti: Int);
begin
  try
    Write(Accesso.IssueOnce(Scopo, Carico, Minuti));
  except
    on E: Exception do
      Write('errore: ' + E.Message);
  end;
end;

procedure TCtlAccesso.Guarda(const Scopo, Valore: string);
var
  Carico: string;
begin
  if Accesso.PeekOnce(Scopo, Valore, Carico) then
    Write('vale: ' + Carico)
  else
    Write('non vale' + Carico);
end;

procedure TCtlAccesso.Usa(const Scopo, Valore: string);
var
  Carico: string;
begin
  if Accesso.ConsumeOnce(Scopo, Valore, Carico) then
    Write('usato: ' + Carico)
  else
    Write('non vale' + Carico);
end;

procedure TCtlAccesso.Lascia(const Scopo, Carico: string);
begin
  Write(IntToStr(Accesso.DropOnce(Scopo, Carico)));
end;

{ tutti i valori monouso scadono adesso }
procedure TCtlAccesso.Invecchia;
begin
  Db().Prepare(BASE, 'update psp_once set expires_at = 1');
  Write(IntToStr(Db().Execute()));
end;

procedure TCtlAccesso.Pulisci;
begin
  Write(IntToStr(Accesso.PurgeTokens(0)));
end;

procedure TCtlAccesso.Ricorda(const Dove: string);
begin
  Accesso.RememberReturn(Dove);
  Write('ricordato');
end;

procedure TCtlAccesso.Torna;
begin
  Write(Accesso.ReturnAddress('/casa'));
end;

procedure TCtlAccesso.Tieni;
begin
  { prima si riconosce chi è dentro, poi la parola cambia }
  if not Accesso.Authenticated() then
  begin
    Write('fuori');
    Exit;
  end;
  VersioneDiAda := VersioneDiAda + 1;
  Accesso.KeepSession(VersioneDiAda);
  Write('tenuta');
end;

procedure TCtlAccesso.Esci;
begin
  Accesso.Logout();
  Write('uscito');
end;

procedure RegisterTestControllers;
begin
  { ciò che dichiara il file del sito; il resto qui sotto, in Pascal: le due strade stanno insieme }
  PspLoadContextText(PspBeans(), TestContext, 'test.xml');
  PspBeans().Add('ArticoloDiProva', 'TArticolo');
  PspBeans().Add('ModuloDiProva', 'TPspForm');
  PspBeans().Add('TabellaDiProva', 'TPspTable');
  PspBeans().SetErrorHandler(TErroriDiProva);
  PspBeans().AddInterceptor(TGuardiaProva);
  PspBeans().AddInterceptorFor('/zona', TGuardiaZona);
  PspBeans().AddController('/ctl/{azione}', TCtlProva);
  PspBeans().AddController('/sologet', TCtlSoloGet);
  PspBeans().AddController('/senzatoken', TCtlSenzaToken);
  PspBeans().AddController('/tutto', TCtlTutto);
  PspBeans().AddController('/zona', TCtlTutto);
  PspBeans().AddController('/zona/{dove}', TCtlTutto);
  PspBeans().AddController('/zonale', TCtlTutto);
  PspBeans().AddController('/aiuti/{azione}', TCtlAiuti);
  PspBeans().AddController('/', TCtlSoloGet);
  { le azioni: la classe per nome, il collegamento è in testactionsgen.pas }
  PspBeans().AddAction('GET', '/azioni', 'TCtlAzioni', 'Elenco');
  PspBeans().AddAction('GET', '/azioni/{id}', 'TCtlAzioni', 'Scheda');
  PspBeans().AddAction('POST', '/azioni/{id}', 'TCtlAzioni', 'Salva');
  PspBeans().AddAction('DELETE', '/azioni/{id}', 'TCtlAzioni', 'Togli');
  PspBeans().AddAction('GET', '/chiuse', 'TCtlAzioniChiuse', 'Elenco');
  PspBeans().AddAction('GET', '/chiuse/{id}', 'TCtlAzioniChiuse', 'Scheda');
  PspBeans().AddAction('GET', '/cerca/{testo}', 'TCtlAzioni', 'Cerca');
  PspBeans().AddAction('GET', '/registra/{id}', 'TCtlAzioni', 'Registra');
  PspBeans().AddAction('GET', '/registra/{id}/{nome}', 'TCtlAzioni', 'Registra');
  { le stesse azioni con gli altri metodi: il corpo è un modulo oppure JSON }
  PspBeans().AddAction('PUT', '/registra/{id}', 'TCtlAzioni', 'Registra');
  PspBeans().AddAction('PATCH', '/registra/{id}', 'TCtlAzioni', 'Registra');
  PspBeans().AddAction('POST', '/corpo', 'TCtlAzioni', 'Corpo');
  PspBeans().AddAction('GET', '/esiti/{quale}', 'TCtlAzioni', 'Esiti');
  PspBeans().AddAction('POST', '/ordina', 'TCtlAzioni', 'Ordina');
  PspBeans().AddAction('GET', '/pagina/{numero}', 'TCtlAzioni', 'Pagina');
  PspBeans().AddAction('GET', '/prenota', 'TCtlAzioni', 'Prenota');
  PspBeans().AddAction('GET', '/prenota/{giorno}', 'TCtlAzioni', 'Prenota');
  { dopo un modello con azioni: non lo scavalca, nemmeno per un metodo che quello non ha }
  PspBeans().AddController('/azioni/{resto}', TCtlTutto);
  PspBeans().ResolveBeans();
end;

end.