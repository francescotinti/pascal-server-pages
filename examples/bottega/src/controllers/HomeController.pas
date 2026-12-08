unit HomeController;

{ GET /  — la home. }

{$mode objfpc}{$H+}

interface

uses
  BaseController;

type
  THomeController = class(TBottegaController)
  protected
    procedure Get; override;
  end;

implementation

uses
  CategoriaModel, ElencoModel, HomeModel;

procedure THomeController.Get;
var
  H: THome;
  I: Integer;
  C: TCategoria;
  E: TElenco;
begin
  H := THome(Bean('Home'));
  Categorie.Carica(Sito);
  Prodotti.Arrivi(H.Arrivi, 5);
  Prodotti.Offerte(H.Offerte, 5);
  for I := 0 to Sito.Categorie - 1 do
  begin
    C := Sito.Categoria(I);
    E := H.NuovaClassifica;
    E.Titolo := C.Nome;
    E.Indirizzo := 'categoria/' + C.Slug;
    Prodotti.PiuVenduti(C.Id, E, 5);
  end;
  Mostra('Benvenuti', 'home');
end;

end.
