unit BaseController;

{ Ciò che ogni controller del sito ha in comune. }

{$mode objfpc}{$H+}

interface

uses
  pspbean, PaginaModel;

type
  TSiteController = class(TPspController)
  protected
    function Pagina: TPagina;
    { Sceglie la vista e prepara ciò che la testata mostra. }
    procedure Mostra(const Titolo, Vista: string);
    procedure NonTrovata;
  end;

implementation

function TSiteController.Pagina: TPagina;
begin
  Result := TPagina(Bean('Pagina'));
end;

procedure TSiteController.Mostra(const Titolo, Vista: string);
begin
  Pagina.Titolo := Titolo;
  Pagina.Token := CsrfToken;
  { si mostra una volta sola: leggerlo lo consuma }
  Pagina.Avviso := FlashValue('avviso');
  View(Vista);
end;

procedure TSiteController.NonTrovata;
begin
  NotFound;
  Mostra('Pagina non trovata', '404');
end;

end.
