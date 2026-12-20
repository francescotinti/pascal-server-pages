{ Errori e pagine che non ci sono, per tutta la bottega, in un punto solo: la classe che
  context.xml consegna con <error-handler> (il @ControllerAdvice di Spring).
  Gli intercettori le girano attorno come a un controller: la testata delle sue pagine la
  prepara TTestataInterceptor, e sotto /admin passa prima la guardia. }
unit gestoreerrori;

interface

uses
  SysUtils, pspbean;

type
  TGestoreErrori = class(TPspErrorHandler)
  private
    procedure Mostra(const Titolo, Vista: string);
  public
    { Nessun file e nessun controller a quell'indirizzo, a qualunque profondità: lo stato è già 404. }
    procedure Missing; override;
    { Un errore della base di dati, in qualunque controller: una pagina garbata e 503, invece
      dell'errore 500 del server. Il dettaglio va nel registro, non al visitatore. In sviluppo
      (--dev) no: chi sta scrivendo un DAO deve vedere l'errore della sua query nel browser. }
    function Failed(Controller: TPspController; E: Exception): Boolean; override;
    { L'indirizzo c'è, ma non per quel metodo (POST su una scheda che si può solo leggere):
      stato 405 e intestazione Allow li ha già messi il dispatcher. }
    procedure NotAllowed(const Allowed: string); override;
    { Una vista o un controller falliti senza che nessuno gestisse l'errore: la pagina del sito
      invece del 500 nudo. Il dettaglio l'ha già scritto il server nel registro. }
    function PageFailed(const Detail: string): Boolean; override;
  end;

implementation

uses
  pspscript, basedb.sqlite, pspdb, pspdao, sitomodel;

procedure TGestoreErrori.Mostra(const Titolo, Vista: string);
begin
  TSito(Bean('Sito')).Titolo := Titolo;
  View(Vista);
end;

{ A chi parla JSON (un programma che chiama /api) il motivo in JSON, non la pagina del sito. }
procedure TGestoreErrori.Missing;
begin
  if WantsJson() then
    Fail(404, 'Nessuna pagina a questo indirizzo.')
  else
    Mostra('Pagina non trovata', '404');
end;

procedure TGestoreErrori.NotAllowed(const Allowed: string);
begin
  if WantsJson() then
    Fail(405, 'Metodo non ammesso per questo indirizzo: ' + Allowed + '.')
  else
    Mostra('Richiesta non ammessa', '405');
end;

function TGestoreErrori.PageFailed(const Detail: string): Boolean;
begin
  if WantsJson() then
    Fail(500, 'Qualcosa non ha funzionato.')
  else
    Mostra('Qualcosa non ha funzionato', '500');
  Result := True;
end;

function TGestoreErrori.Failed(Controller: TPspController; E: Exception): Boolean;
begin
  Result := (not DevMode()) and ((E is EPspDataError) or (E is EPspDbError) or (E is ESqlite));
  if not Result then
    Exit;
  WriteLn(StdErr, Controller.ClassName + ': ' + E.Message);
  if WantsJson() or Controller.IsApi() then
    Fail(503, 'Riprova fra poco.')
  else
  begin
    Status(503, 'Service Unavailable');
    Mostra('Riprova fra poco', 'errore');
  end;
end;

end.