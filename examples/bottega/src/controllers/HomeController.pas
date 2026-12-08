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
  Sito.CaricaCategorie;
  H.Arrivi.CaricaArrivi(5);
  H.Offerte.CaricaOfferte(5);
  for I := 0 to Sito.Categorie - 1 do
  begin
    C := Sito.Categoria(I);
    E := H.NuovaClassifica;
    E.Titolo := C.Nome;
    E.Indirizzo := 'categoria/' + C.Slug;
    E.CaricaPiuVenduti(C.Id, 5);
  end;
  Mostra('Benvenuti', 'home');
end;

end.
