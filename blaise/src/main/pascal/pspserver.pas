{ Il gestore delle richieste: dal percorso al file, con le regole di psppaths. Per ora serve i
  file statici; una pagina .psp è riconosciuta e tradotta, ma non ancora eseguita (manca la
  scelta su come eseguire il Pascal delle pagine in Blaise: vedi blaise/README.md). }
unit pspserver;

interface

uses
  SysUtils, Net.Http.Server, psppaths, psptranslate, pspscript;

type
  TPspHandler = class(IRequestHandler)
  private
    FRoot: string;
    FDev: Boolean;
  public
    { Root è la radice del sito: dev'esistere. Dev mostra il Pascal tradotto di una pagina. }
    constructor Create(const Root: string; Dev: Boolean);
    procedure Handle(ARequest: THttpRequest; AResponse: THttpResponse);
    property Root: string read FRoot;
  end;

implementation

constructor TPspHandler.Create(const Root: string; Dev: Boolean);
begin
  inherited Create();
  FRoot := PspRealPath(Root);
  if FRoot = '' then
    raise Exception.Create('la radice non esiste: ' + Root);
  FDev := Dev;
end;

procedure TPspHandler.Handle(ARequest: THttpRequest; AResponse: THttpResponse);
var
  Full, Mime: string;
  Kind: TPspPathKind;
  Translation: TPspTranslation;
begin
  AResponse.AddHeader('X-Content-Type-Options', 'nosniff');
  if (ARequest.Method <> 'GET') and (ARequest.Method <> 'HEAD') then
  begin
    AResponse.AddHeader('Allow', 'GET, HEAD');
    AResponse.SetText(405, 'text/plain; charset=utf-8', 'Metodo non ammesso.');
    Exit;
  end;
  Kind := PspResolve(FRoot, ARequest.Path, Full, Mime);
  if Kind = pkStatic then
  begin
    AResponse.SetText(200, Mime, ReadFile(Full));
    Exit;
  end;
  if Kind = pkPage then
  begin
    { la pagina si traduce già come nella versione per Free Pascal; eseguirla è il passo che manca }
    try
      Translation := PspTranslateText(ReadFile(Full));
    except
      on E: EPspError do
      begin
        AResponse.SetText(500, 'text/plain; charset=utf-8', 'Errore nella pagina: ' + E.Message);
        Exit;
      end;
    end;
    if FDev then
      AResponse.SetText(501, 'text/plain; charset=utf-8',
        'Pagina riconosciuta e tradotta, non ancora eseguita in questa versione.' + #10 + #10 + Translation.Script)
    else
      AResponse.SetText(501, 'text/plain; charset=utf-8', 'Le pagine non sono ancora eseguite in questa versione.');
    Exit;
  end;
  AResponse.SetText(404, 'text/plain; charset=utf-8', 'Pagina non trovata.');
end;

end.
