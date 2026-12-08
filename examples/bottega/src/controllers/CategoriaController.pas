unit CategoriaController;

{ GET /categoria/{c}?o=ordine&p=pagina  — i prodotti di una categoria, a pagine. }

{$mode objfpc}{$H+}

interface

uses
  BaseController;

type
  TCategoriaController = class(TBottegaController)
  protected
    procedure Get; override;
  end;

implementation

uses
  CategoriaModel, ElencoModel;

procedure TCategoriaController.Get;
var
  C: TCategoria;
  E: TElenco;
  Ordine: string;
begin
  Sito.CaricaCategorie;
  C := Sito.TrovaCategoria(QueryString('c'));
  if C = nil then
  begin
    NonTrovata;
    Exit;
  end;
  E := TElenco(Bean('Elenco'));
  Ordine := QueryString('o');
  E.CaricaCategoria(C.Id, Ordine, Intero('p', 1));
  E.Titolo := C.Nome;
  E.Descrizione := C.Descrizione;
  E.Indirizzo := 'categoria/' + C.Slug;
  E.Ordine := Ordine;
  Mostra(C.Nome, 'categoria');
end;

end.
