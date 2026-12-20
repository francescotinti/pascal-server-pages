{ Ciò che ogni controller del sito ha in comune. }
unit basecontroller;

interface

uses
  pspbean, paginamodel, notadao;

type
  TSiteController = class(TPspController)
  private
    FNote: TNotaDao;
  protected
    function Pagina: TPagina;
    { Sceglie la vista e prepara ciò che la testata mostra. }
    procedure Mostra(const Titolo, Vista: string);
    procedure NonTrovata;
  published
    { Il DAO degli appunti: lo dichiara context.xml e lo mette qui il motore prima di chiamare il
      controller (l'@Autowired di Spring). }
    property Note: TNotaDao read FNote write FNote;
  end;

implementation

function TSiteController.Pagina: TPagina;
begin
  Result := TPagina(Bean('Pagina'));
end;

procedure TSiteController.Mostra(const Titolo, Vista: string);
begin
  Pagina().Titolo := Titolo;
  Pagina().Token := CsrfToken();
  { si mostra una volta sola: leggerlo lo consuma }
  Pagina().Avviso := FlashValue('avviso');
  View(Vista);
end;

procedure TSiteController.NonTrovata;
begin
  NotFound();
  Mostra('Pagina non trovata', '404');
end;

end.
