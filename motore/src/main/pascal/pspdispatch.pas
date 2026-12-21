{ Il dispatcher: il pezzo che, arrivata una richiesta a cui non corrisponde un file della radice,
  trova il controller registrato per quell'indirizzo e lo esegue con i suoi intercettori. È il
  DispatcherServlet di Spring: i passi sono metodi virtuali, e un sito che vuole cambiarne uno
  deriva la classe e la consegna con PspSetDispatcher prima di avviare il server.

      trova       Find         metodo e indirizzo → il controller (PspBeans().AddController) o l'azione (AddAction)
      crea        NewController un controller nuovo per la richiesta
      protegge    Guard        le regole <protect> del file del sito: chi non è entrato, chi non ha il ruolo
                               (anche per i file e le pagine della radice: GateEntry)
      attorno     Applies      quali intercettori valgono a quell'indirizzo; Before, poi After
      invoca      Invoke       Controller.Handle (che chiama l'azione, o smista su Get e Post)
      errore      Failed       Controller.OnError, poi la classe degli errori del sito
      non c'è     MissingEntry nessun indirizzo corrisponde: la classe degli errori del sito
      non ammesso NotAllowedEntry l'indirizzo c'è, ma non per quel metodo: la stessa classe
      fallita     PageFailedEntry pagina, vista o controller falliti senza che nessuno gestisse l'errore

  Del dispatcher ce n'è uno per motore, usato da tutte le richieste insieme: nei suoi campi non
  va nulla di una richiesta. Solo su Blaise: la versione per Free Pascal non ce l'ha. }
unit pspdispatch;

interface

uses
  SysUtils, StrUtils, Generics.Collections, psptranslate, psphttp, psputil, pspproblem, pspbean, pspauth;

type
  { Un modello d'indirizzo già controllato e diviso: /prodotto/(id fra graffe). }
  TPspPattern = class
  public
    Text: string;
    Segments: TList<String>;
    { Vero se i segmenti di un percorso (PspSplitPath) corrispondono: allora, e solo allora, i
      parametri già decodificati finiscono in Params. }
    function Matches(PathSegments: TList<String>; Params: TPspPairs): Boolean;
  end;

  TPspControllerRoute = class
  public
    Pattern: TPspPattern;
    Handler: TPspControllerEntry;
  end;

  TPspDispatcher = class
  private
    FRoutes: TList<TPspControllerRoute>;
    { la voce per «nessun indirizzo corrisponde»: nil se il sito non ha una classe degli errori }
    FMissing: TPspControllerEntry;
  protected
    function NewController(Handler: TPspControllerEntry; Context: TPspBeanContext): TPspController; virtual;
    { Vero se quell'intercettore gira per una richiesta a Path: quelli legati a un indirizzo solo
      lì e sotto. }
    function Applies(Interceptor: TPspInterceptorEntry; const Path: string): Boolean; virtual;
    procedure Invoke(Controller: TPspController; Context: TPspBeanContext); virtual;
    { Le regole <protect> che coprono Path. Vero = si prosegue. Falso = la risposta è già pronta:
      a chi non è entrato un rimando alla pagina d'accesso della regola (401 se non ne ha una, o
      se chi chiama parla JSON); a chi non ha il ruolo 403, con la classe degli errori del sito
      (Forbidden) se c'è. Vale anche per gli indirizzi che non esistono sotto una regola. }
    function Guard(Handler: TPspControllerEntry; Context: TPspBeanContext; const Path: string): Boolean; virtual;
    { Un'eccezione di Invoke. Vero = gestita: la risposta è quella preparata qui. Di suo chiede
      prima al controller (OnError), poi alla classe degli errori del sito (Failed), se c'è. }
    function Failed(Controller: TPspController; Context: TPspBeanContext; E: Exception): Boolean; virtual;
  public
    { Legge i controller registrati: un modello sbagliato ferma il server all'avvio. }
    constructor Create; virtual;
    { Il controller (AddController) o l'azione (AddAction) per quel metodo e quell'indirizzo (il
      percorso com'è arrivato), coi parametri in Params; nil se non ce n'è. Fra i modelli vince il
      primo registrato che corrisponde: se ha azioni ma nessuna per quel metodo il risultato è nil
      e Allowed elenca i metodi che ha («GET, HEAD, POST»), per un 405. }
    function Find(const Method, RawPath: string; Params: TPspPairs; out Allowed: string): TPspControllerEntry; virtual;
    { Che cosa eseguire quando a un indirizzo non c'è nulla: una voce che Dispatch tratta come le
      altre (intercettori compresi) e che porta a TPspErrorHandler.Missing, con lo stato già 404.
      nil se il sito non ha consegnato una classe degli errori (PspBeans().SetErrorHandler): allora
      il 404 è quello del server. }
    function MissingEntry: TPspControllerEntry; virtual;
    { Lo stesso per il metodo che l'indirizzo non ha (Allowed è quello di Find): porta a
      TPspErrorHandler.NotAllowed, con lo stato 405 e l'intestazione Allow già messi. }
    function NotAllowedEntry(const Allowed: string): TPspControllerEntry; virtual;
    { Un file o una pagina della radice: se una regola <protect> copre l'indirizzo chiesto
      (RequestPath) o il percorso del file dentro la radice (FilePath), una voce che Dispatch
      tratta come un cancello: applica le regole e, se passano, lo segna nella risposta
      (GatePassed) senza chiamare nessun controller. nil se nessuna regola li copre: il caso di
      tutti i file di un sito senza regole, che non costa nulla. }
    function GateEntry(const RequestPath, FilePath, Method: string): TPspControllerEntry; virtual;
    { Lo stesso per una richiesta finita in errore: porta a TPspErrorHandler.PageFailed, con lo
      stato già 500. Se la classe non la gestisce, o fallisce a sua volta, l'esecuzione della voce
      solleva un'eccezione e il server risponde come ha sempre fatto. }
    function PageFailedEntry(const Detail: string): TPspControllerEntry; virtual;
    { Vero se un controller ha già quel modello: global.psp non lo può ridefinire. }
    function HasPattern(const Pattern: string): Boolean;
    { Esegue il controller con i suoi intercettori: Before nell'ordine di registrazione (il primo
      che dice di no ferma tutto, e la risposta è quella che ha preparato), poi Invoke, poi After
      al contrario. È codice compilato: i limiti delle pagine non lo fermano. }
    procedure Dispatch(Handler: TPspControllerEntry; Context: TPspBeanContext; const Path: string); virtual;
  end;

  TPspDispatcherClass = class of TPspDispatcher;

{ Controlla un modello e lo divide. RootAllowed: può essere anche solo «/» (un controller sì, un
  indirizzo di global.psp no). I messaggi sono quelli di Server.Route. }
function PspNewPattern(const Text: string; RootAllowed: Boolean): TPspPattern;
{ I segmenti di un percorso che comincia con «/»: "/a/b" → a, b; "/" → un segmento vuoto. }
function PspSplitPath(const Path: string): TList<String>;
{ La classe del dispatcher dei motori creati da qui in poi. Si chiama all'avvio, prima del server. }
procedure PspSetDispatcher(DispatcherClass: TPspDispatcherClass);
function PspNewDispatcher: TPspDispatcher;

implementation

const
  PlainChars = 'abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789-_.~';
  NameChars = 'abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789_';

var
  { un riferimento a classe non può essere nil: il segno che è stato scelto sta a parte }
  ChosenClass: TPspDispatcherClass;
  HasChosenClass: Boolean = False;

procedure PspSetDispatcher(DispatcherClass: TPspDispatcherClass);
begin
  ChosenClass := DispatcherClass;
  HasChosenClass := True;
end;

function PspNewDispatcher: TPspDispatcher;
begin
  if HasChosenClass then
    Result := ChosenClass.Create()
  else
    Result := TPspDispatcher.Create();
end;

function IsRouteParam(const Segment: string): Boolean;
begin
  Result := (Length(Segment) > 2) and (Segment[0] = 123) and (Segment[Length(Segment) - 1] = 125);
end;

function PspSplitPath(const Path: string): TList<String>;
begin
  Result := SplitChar(Copy(Path, 1, Length(Path) - 1), 47);
  if Result.Count = 0 then
    Result.Add('');
end;

function HexDigit(Code: Int): Int;
begin
  if (Code >= 48) and (Code <= 57) then
    Result := Code - 48
  else if (Code >= 65) and (Code <= 70) then
    Result := Code - 55
  else if (Code >= 97) and (Code <= 102) then
    Result := Code - 87
  else
    Result := -1;
end;

{ Decodifica i %XX di un segmento dell'indirizzo. Il «+» resta un «+»: è uno spazio solo dopo
  il «?». Falso se la codifica è sbagliata o se il risultato è vuoto o ha caratteri di controllo. }
function DecodeSegment(const Segment: string; out Value: string): Boolean;
var
  Builder: TStringBuilder;
  Position, High, Low, Code: Int;
begin
  Result := False;
  Value := '';
  Builder := TStringBuilder.Create();
  Position := 0;
  while Position < Length(Segment) do
  begin
    Code := Segment[Position];
    if Code = 37 then
    begin
      if Position + 2 >= Length(Segment) then
        Exit;
      High := HexDigit(Segment[Position + 1]);
      Low := HexDigit(Segment[Position + 2]);
      if (High < 0) or (Low < 0) then
        Exit;
      Code := High * 16 + Low;
      Position := Position + 2;
    end;
    if Code < 32 then
      Exit;
    Builder.AppendByte(UInt8(Code));
    Inc(Position);
  end;
  Value := Builder.ToString();
  Result := Value <> '';
end;

function PspNewPattern(const Text: string; RootAllowed: Boolean): TPspPattern;
var
  Segments: TList<String>;
  Index, Earlier: Int;
  Segment: string;
begin
  if (Text = '') or (Text[0] <> 47) or (Length(Text) > 200) or ((Length(Text) < 2) and not RootAllowed) then
    raise Exception.Create('Server.Route: il modello comincia con / e ha almeno un segmento: ' + Text);
  Segments := PspSplitPath(Text);
  if Text <> '/' then
    for Index := 0 to Segments.Count - 1 do
    begin
      Segment := Segments[Index];
      if IsRouteParam(Segment) then
      begin
        if not PspOnlyChars(Copy(Segment, 1, Length(Segment) - 2), NameChars) then
          raise Exception.Create('Server.Route: nome di parametro non valido in ' + Text);
        for Earlier := 0 to Index - 1 do
          if LowerCase(Segments[Earlier]) = LowerCase(Segment) then
            raise Exception.Create('Server.Route: parametro ripetuto in ' + Text);
      end
      else
      begin
        if (Segment = '') or (Segment[0] = 46) then
          raise Exception.Create('Server.Route: segmento vuoto o nascosto in ' + Text);
        if not PspOnlyChars(Segment, PlainChars) then
          raise Exception.Create('Server.Route: carattere non ammesso in ' + Text
            + ' (lettere, cifre, - _ . ~ oppure {nome})');
      end;
    end;
  Result := TPspPattern.Create();
  Result.Text := Text;
  Result.Segments := Segments;
end;

function TPspPattern.Matches(PathSegments: TList<String>; Params: TPspPairs): Boolean;
var
  Index: Int;
  Value: string;
begin
  Result := False;
  if Segments.Count <> PathSegments.Count then
    Exit;
  for Index := 0 to Segments.Count - 1 do
    if IsRouteParam(Segments[Index]) then
    begin
      if not DecodeSegment(PathSegments[Index], Value) then
        Exit;
    end
    else if Segments[Index] <> PathSegments[Index] then
      Exit;
  for Index := 0 to Segments.Count - 1 do
    if IsRouteParam(Segments[Index]) and DecodeSegment(PathSegments[Index], Value) then
      Params.Add(Copy(Segments[Index], 1, Length(Segments[Index]) - 2), Value);
  Result := True;
end;

{ ---------- TPspDispatcher ---------- }

constructor TPspDispatcher.Create;
var
  Index: Int;
  Route: TPspControllerRoute;
begin
  FRoutes := TList<TPspControllerRoute>.Create();
  for Index := 0 to PspBeans().ControllerCount() - 1 do
  begin
    Route := TPspControllerRoute.Create();
    Route.Handler := PspBeans().ControllerAt(Index);
    Route.Pattern := PspNewPattern(Route.Handler.Pattern, True);
    FRoutes.Add(Route);
  end;
  FMissing := nil;
  if PspBeans().HasErrorHandler() then
  begin
    FMissing := TPspControllerEntry.Create();
    FMissing.Pattern := '';
    FMissing.ErrorCase := pecMissing;
  end;
end;

{ Una voce per la classe degli errori, nuova a ogni richiesta: porta il testo di quella richiesta. }
function ErrorEntry(ErrorCase: TPspErrorCase; const Detail: string): TPspControllerEntry;
begin
  Result := nil;
  if not PspBeans().HasErrorHandler() then
    Exit;
  Result := TPspControllerEntry.Create();
  Result.Pattern := '';
  Result.ErrorCase := ErrorCase;
  Result.Detail := Detail;
end;

function TPspDispatcher.NotAllowedEntry(const Allowed: string): TPspControllerEntry;
begin
  Result := ErrorEntry(pecNotAllowed, Allowed);
end;

function TPspDispatcher.PageFailedEntry(const Detail: string): TPspControllerEntry;
begin
  Result := ErrorEntry(pecPageFailed, Detail);
end;

function TPspDispatcher.GateEntry(const RequestPath, FilePath, Method: string): TPspControllerEntry;
var
  Index: Int;
  Rule: TPspProtectRule;
begin
  Result := nil;
  for Index := 0 to PspBeans().ProtectionCount() - 1 do
  begin
    Rule := PspBeans().ProtectionAt(Index);
    if Rule.Covers(RequestPath, Method) or Rule.Covers(FilePath, Method) then
    begin
      Result := TPspControllerEntry.Create();
      Result.Pattern := '';
      Result.ErrorCase := pecGate;
      Result.Detail := '';
      Result.GatePath := FilePath;
      Exit;
    end;
  end;
end;

function TPspDispatcher.MissingEntry: TPspControllerEntry;
begin
  Result := FMissing;
end;

function TPspDispatcher.Find(const Method, RawPath: string; Params: TPspPairs; out Allowed: string): TPspControllerEntry;
var
  PathSegments: TList<String>;
  Index, ParamIndex: Int;
  Handler: TPspControllerEntry;
  Tried: TPspPairs;
  Chosen: string;
begin
  Result := nil;
  Allowed := '';
  if (FRoutes.Count = 0) or (RawPath = '') or (RawPath[0] <> 47) then
    Exit;
  PathSegments := PspSplitPath(RawPath);
  { il modello che ha preso l'indirizzo: da lì in poi contano solo le altre azioni dello stesso }
  Chosen := '';
  for Index := 0 to FRoutes.Count - 1 do
  begin
    if (Chosen <> '') and (FRoutes[Index].Pattern.Text <> Chosen) then
      Continue;
    Tried := TPspPairs.Create();
    if not FRoutes[Index].Pattern.Matches(PathSegments, Tried) then
      Continue;
    Handler := FRoutes[Index].Handler;
    if (Handler.Method = '') or (Handler.Method = Method) or ((Method = 'HEAD') and (Handler.Method = 'GET')) then
    begin
      for ParamIndex := 0 to Tried.Names.Count - 1 do
        Params.Add(Tried.Names[ParamIndex], Tried.Values[ParamIndex]);
      Allowed := '';
      Exit(Handler);
    end;
    Chosen := FRoutes[Index].Pattern.Text;
    if Allowed <> '' then
      Allowed := Allowed + ', ';
    Allowed := Allowed + Handler.Method;
    if Handler.Method = 'GET' then
      Allowed := Allowed + ', HEAD';
  end;
end;

function TPspDispatcher.HasPattern(const Pattern: string): Boolean;
var
  Index: Int;
begin
  Result := False;
  for Index := 0 to FRoutes.Count - 1 do
    if FRoutes[Index].Pattern.Text = Pattern then
      Exit(True);
end;

function TPspDispatcher.NewController(Handler: TPspControllerEntry; Context: TPspBeanContext): TPspController;
var
  Central: TPspErrorHandler;
begin
  if Handler.ErrorCase <> pecNone then
  begin
    Central := PspBeans().NewErrorHandler();
    Central.Prepare(Handler.ErrorCase, Handler.Detail);
    Result := Central;
    { lo stato è già quello giusto: alla classe del sito resta da scegliere la vista }
    if Handler.ErrorCase = pecNotAllowed then
    begin
      Context.SetStatus(405, 'Method Not Allowed');
      Context.SetHeader('Allow', Handler.Detail);
    end
    else if Handler.ErrorCase = pecPageFailed then
      Context.SetStatus(500, 'Internal Server Error')
    else if Handler.ErrorCase = pecForbidden then
      Context.SetStatus(403, 'Forbidden')
    else
      Context.SetStatus(404, 'Not Found');
  end
  else if Handler.Actions <> nil then
  begin
    Result := Handler.Actions.NewController();
    Result.BindAction(Handler.Actions, Handler.Action, Handler.Pattern);
  end
  else
    Result := Handler.ControllerClass.Create();
  Result.Context := Context;
  if Handler.Api then
    Result.MarkApi();
  { le proprietà che il file del sito riempie (DAO, servizi) }
  PspBeans().Inject(Result, Context);
end;

function TPspDispatcher.Applies(Interceptor: TPspInterceptorEntry; const Path: string): Boolean;
begin
  Result := (Interceptor.Path = '') or (Path = Interceptor.Path)
    or (Copy(Path, 0, Length(Interceptor.Path) + 1) = Interceptor.Path + '/');
end;

{ Una risposta d'errore senza controller: JSON a chi parla JSON, una riga di testo agli altri. }
procedure Refuse(Context: TPspBeanContext; Code: Int; const Detail: string; AsJson: Boolean);
begin
  Context.SetStatus(Code, PspProblemTitle(Code));
  if AsJson then
  begin
    Context.SetContentType(PspProblemType);
    Context.Emit(PspProblemJson(Code, PspProblemTitle(Code), Detail));
  end
  else
  begin
    Context.SetContentType('text/plain; charset=utf-8');
    Context.Emit(Detail);
  end;
  Context.EndNow();
end;

function TPspDispatcher.Guard(Handler: TPspControllerEntry; Context: TPspBeanContext; const Path: string): Boolean;
var
  Rule: TPspProtectRule;
  Auth: TPspAuth;
  Account: TPspUser;
  Index, RoleIndex: Int;
  AsJson, HasOne: Boolean;
  Central: TPspControllerEntry;
  Method: string;
begin
  Result := True;
  { la pagina del 403 e quella del 500 non si proteggono da sé }
  if (Handler.ErrorCase = pecForbidden) or (Handler.ErrorCase = pecPageFailed) then
    Exit;
  if (PspBeans().ProtectionCount() = 0) and not Handler.Api then
    Exit;
  Auth := nil;
  if Handler.Api then
  begin
    { su un'API la sessione del browser non dice chi è: lo si dice a chi tiene l'utente, anche
      per il controller che glielo chiederà }
    Auth := TPspAuth(PspBeans().AuthBean(Context));
    if Auth = nil then
      Exit;
    Auth.IgnoreSession();
  end;
  Account := nil;
  Method := Context.ServerVariable('REQUEST_METHOD');
  for Index := 0 to PspBeans().ProtectionCount() - 1 do
  begin
    Rule := PspBeans().ProtectionAt(Index);
    { un file della radice: vale la regola che copre l'indirizzo chiesto o il file sul disco }
    if not (Rule.Covers(Path, Method) or ((Handler.ErrorCase = pecGate) and Rule.Covers(Handler.GatePath, Method))) then
      Continue;
    if Account = nil then
    begin
      { c'è di sicuro: senza, le regole fermano l'avvio (ResolveBeans) }
      if Auth = nil then
        Auth := TPspAuth(PspBeans().AuthBean(Context));
      Account := Auth.CurrentUser();
    end;
    AsJson := Handler.Api or PspWantsJson(Context.ServerVariable('HTTP_ACCEPT'), Context.ServerVariable('HTTP_CONTENT_TYPE'));
    if Account.Id = '' then
    begin
      { troppi token sbagliati da quell'indirizzo: non si guardano più, per un po' }
      if Handler.Api and (Auth.TokenRetryAfter() > 0) then
      begin
        Context.SetHeader('Retry-After', IntToStr(Auth.TokenRetryAfter()));
        Refuse(Context, 429, 'Troppi token sbagliati da questo indirizzo: riprova più tardi.', True);
        Exit(False);
      end;
      if Handler.Api then
        Context.SetHeader('WWW-Authenticate', 'Bearer');
      if AsJson or (Rule.Login = '') then
        Refuse(Context, 401, 'Serve l''accesso.', AsJson)
      else
      begin
        { dopo l'ingresso il sito può riportarlo dove voleva andare (TPspAuth.ReturnAddress) }
        Method := Context.ServerVariable('QUERY_STRING');
        if Method <> '' then
          Method := '?' + Method;
        Auth.RememberReturn(Path + Method);
        Context.Redirect(Rule.Login, False);
        Context.EndNow();
      end;
      Exit(False);
    end;
    HasOne := Rule.Roles.Count = 0;
    for RoleIndex := 0 to Rule.Roles.Count - 1 do
      if Account.HasRole(Rule.Roles[RoleIndex]) then
        HasOne := True;
    if HasOne and (Rule.Scopes.Count > 0) then
    begin
      { l'ambito riguarda i token: chi è entrato con la sessione ha quelli che i suoi ruoli dicono }
      HasOne := False;
      for RoleIndex := 0 to Rule.Scopes.Count - 1 do
        if Auth.HasScope(Rule.Scopes[RoleIndex]) then
          HasOne := True;
      if not HasOne then
      begin
        Refuse(Context, 403, 'Il token non ha l''ambito richiesto.', AsJson);
        Exit(False);
      end;
    end;
    if HasOne then
      Continue;
    Central := nil;
    if not AsJson then
      Central := ErrorEntry(pecForbidden, Rule.Path);
    if Central = nil then
      Refuse(Context, 403, 'Accesso non consentito.', AsJson)
    else
      Dispatch(Central, Context, Path);
    Exit(False);
  end;
end;

procedure TPspDispatcher.Invoke(Controller: TPspController; Context: TPspBeanContext);
begin
  Controller.Handle();
end;

function TPspDispatcher.Failed(Controller: TPspController; Context: TPspBeanContext; E: Exception): Boolean;
var
  Central: TPspErrorHandler;
begin
  Result := Controller.OnError(E);
  { un errore della classe degli errori non torna a lei: sarebbe un giro senza fine }
  if Result or (Controller is TPspErrorHandler) or not PspBeans().HasErrorHandler() then
    Exit;
  Central := PspBeans().NewErrorHandler();
  Central.Context := Context;
  PspBeans().Inject(Central, Context);
  Result := Central.Failed(Controller, E);
end;

procedure TPspDispatcher.Dispatch(Handler: TPspControllerEntry; Context: TPspBeanContext; const Path: string);
var
  Controller: TPspController;
  Interceptor: TPspInterceptor;
  Around: TList<TPspInterceptor>;
  Entry: TPspInterceptorEntry;
  Index: Int;
  Proceed: Boolean;
begin
  if not Guard(Handler, Context, Path) then
    Exit;
  { un file o una pagina della radice: non c'è un controller, li serve il server }
  if Handler.ErrorCase = pecGate then
  begin
    Context.PassGate();
    Exit;
  end;
  Controller := NewController(Handler, Context);
  Context.SetHandlerName(Controller.ClassName);
  Around := TList<TPspInterceptor>.Create();
  Proceed := True;
  for Index := 0 to PspBeans().InterceptorCount() - 1 do
  begin
    Entry := PspBeans().InterceptorAt(Index);
    if not Applies(Entry, Path) then
      Continue;
    Interceptor := Entry.InterceptorClass.Create();
    Interceptor.Context := Context;
    { attorno a un'API anche l'intercettore risponde in JSON }
    if Handler.Api then
      Interceptor.MarkApi();
    PspBeans().Inject(Interceptor, Context);
    Around.Add(Interceptor);
    if not Interceptor.Before(Controller) then
    begin
      Proceed := False;
      Context.EndNow();
      Break;
    end;
  end;
  if not Proceed then
    Exit;
  { un'eccezione che Failed gestisce non salta gli After: la vista d'errore vuole la stessa
    testata delle altre. Un errore di una pagina (EPspError) non è del controller: passa. }
  try
    if not Context.IsEnded() then
      Invoke(Controller, Context);
  except
    on E: EPspError do
      raise;
    on E: Exception do
      if not Failed(Controller, Context, E) then
        raise;
  end;
  for Index := Around.Count - 1 downto 0 do
    Around[Index].After(Controller);
end;

end.