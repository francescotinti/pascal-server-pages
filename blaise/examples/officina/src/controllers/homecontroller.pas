{ GET /  — la home. }
unit homecontroller;

interface

uses
  basecontroller;

type
  THomeController = class(TOfficinaController)
  protected
    procedure Get; override;
  end;

implementation

uses
  categoriamodel, elencomodel, homemodel;

procedure THomeController.Get;
var
  Home: THome;
  Indice: Int;
  Categoria: TCategoria;
  Classifica: TElenco;
begin
  Home := THome(Bean('Home'));
  Categorie().Carica(Sito());
  Prodotti().Arrivi(Home.Arrivi(), 5);
  Prodotti().Offerte(Home.Offerte(), 5);
  for Indice := 0 to Sito().Categorie - 1 do
  begin
    Categoria := Sito().Categoria(Indice);
    Classifica := Home.NuovaClassifica();
    Classifica.Titolo := Categoria.Nome;
    Classifica.Indirizzo := 'categoria/' + Categoria.Slug;
    Prodotti().PiuVenduti(Categoria.Id, Classifica, 5);
  end;
  Sito().Canonico := '/';
  Mostra('Benvenuti', 'home');
end;

end.
