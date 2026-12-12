{ Errori e pagine che non ci sono, per tutta l'officina, in un punto solo: la classe che
  siteconfig.pas consegna con PspBeans().SetErrorHandler (il @ControllerAdvice di Spring).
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
  end;

implementation

uses
  pspscript, pspsqlite, pspdb, pspdao, sitomodel;

procedure TGestoreErrori.Mostra(const Titolo, Vista: string);
begin
  TSito(Bean('Sito')).Titolo := Titolo;
  View(Vista);
end;

procedure TGestoreErrori.Missing;
begin
  Mostra('Pagina non trovata', '404');
end;

function TGestoreErrori.Failed(Controller: TPspController; E: Exception): Boolean;
begin
  Result := (not DevMode()) and ((E is EPspDataError) or (E is EPspDbError) or (E is ESqlite));
  if not Result then
    Exit;
  WriteLn(StdErr, Controller.ClassName + ': ' + E.Message);
  Status(503, 'Service Unavailable');
  Mostra('Riprova fra poco', 'errore');
end;

end.
