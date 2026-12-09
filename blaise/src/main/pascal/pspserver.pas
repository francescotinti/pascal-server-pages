{ Il gestore delle richieste: dal percorso al file con le regole di psppaths, poi il file statico
  così com'è oppure la pagina eseguita dal motore (pspengine).

  Una pagina gira in una fibra sua, con uno stack più grande di quello delle fibre del server
  (64 KB): l'interprete visita un albero e ha bisogno di spazio in proporzione a quanto sono
  annidate espressioni e chiamate. }
unit pspserver;

interface

uses
  SysUtils, StrUtils, Generics.Collections, IO.Files, async.fibers, async.sync, psppaths,
  psptranslate, pspengine, psphttp;

const
  { Stack della fibra che esegue una pagina: basta ai limiti di annidamento dell'interprete. }
  PspPageStackBytes = 4194304;

type
  TPspHandler = class(IPspHttpHandler)
  private
    FRoot: string;
    FDev: Boolean;
    FEngine: TPspEngine;
    function RenderPage(const Full: string; ARequest: TPspHttpRequest; BaseStatus: Int;
      AResponse: TPspHttpResponse; out Problem: string): Boolean;
    procedure SendError(AResponse: TPspHttpResponse; Status: Int; const Title, Detail: string);
    function ErrorPage(Status: Int; const Failed: string; ARequest: TPspHttpRequest;
      AResponse: TPspHttpResponse): Boolean;
  public
    { Root è la radice del sito: dev'esistere. Dev mostra il dettaglio degli errori delle pagine. }
    constructor Create(const Root: string; Dev: Boolean);
    procedure Handle(Request: TPspHttpRequest; Response: TPspHttpResponse);
    property Root: string read FRoot;
    property Engine: TPspEngine read FEngine;
  end;

implementation

type
  { Una pagina da eseguire nella sua fibra, e come è andata. }
  TPageJob = class
  public
    Engine: TPspEngine;
    FileName: string;
    Request: TPspPageRequest;
    Response: TPspPageResponse;
    Failed: Boolean;
    Problem: string;
    Finished: TFiberWaitGroup;
  end;

procedure PageFiber(Arg: Pointer);
var
  Job: TPageJob;
begin
  Job := TPageJob(Arg);
  try
    Job.Engine.Render(Job.FileName, Job.Request, Job.Response);
  except
    on E: Exception do
    begin
      Job.Failed := True;
      Job.Problem := E.Message;
    end;
  end;
  Job.Finished.Done();
end;

constructor TPspHandler.Create(const Root: string; Dev: Boolean);
begin
  inherited Create();
  FRoot := PspRealPath(Root);
  if FRoot = '' then
    raise Exception.Create('la radice non esiste: ' + Root);
  FDev := Dev;
  FEngine := TPspEngine.Create(FRoot);
end;

procedure TPspHandler.SendError(AResponse: TPspHttpResponse; Status: Int; const Title, Detail: string);
begin
  AResponse.SetText(Status, 'text/html; charset=utf-8', '<!DOCTYPE html><meta charset="utf-8"><title>'
    + PspHtmlEncode(Title) + '</title><h1>' + PspHtmlEncode(Title) + '</h1><pre>' + PspHtmlEncode(Detail) + '</pre>');
end;

{ Esegue la pagina e, se va bene, riempie la risposta; altrimenti Problem dice perché. }
function TPspHandler.RenderPage(const Full: string; ARequest: TPspHttpRequest; BaseStatus: Int;
  AResponse: TPspHttpResponse; out Problem: string): Boolean;
var
  Job: TPageJob;
  Index: Int;
begin
  Job := TPageJob.Create();
  Job.Engine := FEngine;
  Job.FileName := Full;
  Job.Request := TPspPageRequest.Create();
  Job.Request.Method := ARequest.Method;
  Job.Request.Path := ARequest.Path;
  Job.Request.QueryString := ARequest.QueryString;
  Job.Request.Headers := ARequest.Headers;
  PspParsePairs(ARequest.QueryString, Job.Request.Query);
  PspParseCookies(ARequest.Header('cookie'), Job.Request.Cookies);
  { un modulo inviato nel modo solito; i file caricati (multipart) non ci sono ancora }
  if StartsStr('application/x-www-form-urlencoded', LowerCase(ARequest.Header('content-type'))) then
    PspParsePairs(ARequest.Body, Job.Request.Form);
  Job.Response := TPspPageResponse.Create();
  Job.Response.StatusCode := BaseStatus;
  Job.Response.StatusText := PspStatusText(BaseStatus);
  Job.Failed := False;
  Job.Problem := '';
  Job.Finished := TFiberWaitGroup.Create();
  Job.Finished.Add(1);
  SpawnFiber(@PageFiber, Pointer(Job), PspPageStackBytes);
  Job.Finished.Wait();
  { negli errori i file si chiamano dalla radice del sito, non col percorso del disco }
  Problem := ReplaceAll(Job.Problem, FRoot + '/', '');
  Result := not Job.Failed;
  if not Result then
    Exit;
  AResponse.SetText(Job.Response.StatusCode, Job.Response.ContentType, Job.Response.Body);
  AResponse.StatusText := Job.Response.StatusText;
  for Index := 0 to Job.Response.HeaderNames.Count - 1 do
    AResponse.AddHeader(Job.Response.HeaderNames[Index], Job.Response.HeaderValues[Index]);
  for Index := 0 to Job.Response.CookieLines.Count - 1 do
    AResponse.AddHeader('Set-Cookie', Job.Response.CookieLines[Index]);
end;

{ La pagina d'errore del sito (<radice>/404.psp o 500.psp), se c'è e non è quella che ha fallito. }
function TPspHandler.ErrorPage(Status: Int; const Failed: string; ARequest: TPspHttpRequest;
  AResponse: TPspHttpResponse): Boolean;
var
  Page, Problem: string;
begin
  Page := FRoot + '/' + IntToStr(Status) + '.psp';
  Result := (Page <> Failed) and (GetFileKind(Page, True) = fkFile)
    and RenderPage(Page, ARequest, Status, AResponse, Problem);
end;

procedure TPspHandler.Handle(Request: TPspHttpRequest; Response: TPspHttpResponse);
var
  Full, Mime, Problem: string;
  Kind: TPspPathKind;
begin
  Response.AddHeader('X-Content-Type-Options', 'nosniff');
  Kind := PspResolve(FRoot, Request.Path, Full, Mime);
  if Kind = pkStatic then
  begin
    { un file si legge soltanto; una pagina riceve ogni metodo e decide lei (REQUEST_METHOD) }
    if (Request.Method <> 'GET') and (Request.Method <> 'HEAD') then
    begin
      Response.AddHeader('Allow', 'GET, HEAD');
      SendError(Response, 405, '405 Metodo non ammesso', '');
    end
    else
      Response.SetText(200, Mime, ReadFile(Full));
  end
  else if Kind = pkPage then
  begin
    if RenderPage(Full, Request, 200, Response, Problem) then
      Exit;
    { in sviluppo si mostra sempre il dettaglio; altrimenti la pagina d'errore del sito }
    if FDev then
      SendError(Response, 500, '500 Errore nella pagina', Problem)
    else
    begin
      WriteLn('pspd: ' + Problem);
      if not ErrorPage(500, Full, Request, Response) then
        SendError(Response, 500, '500 Errore nella pagina', '');
    end;
  end
  else if not ErrorPage(404, '', Request, Response) then
    SendError(Response, 404, '404 Pagina non trovata', Request.Path);
end;

end.
