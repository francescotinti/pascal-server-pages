{ GET /  — la home. }
unit homecontroller;

interface

uses
  basecontroller;

type
  THomeController = class(TBottegaController)
  protected
    procedure Get; override;
  end;

implementation

uses
  Generics.Collections, categoriamodel, elencomodel, homemodel;

procedure THomeController.Get;
var
  Home: THome;
  Indice: Int;
  Categoria: TCategoria;
  Classifica: TElenco;
  Numeri: TList<Int>;
  Classifiche: TList<TElenco>;
begin
  Home := THome(Bean('Home'));
  Categorie.Carica(Sito());
  Prodotti.Arrivi(Home.Arrivi(), 5);
  Prodotti.Offerte(Home.Offerte(), 5);
  { una classifica per categoria: il DAO le riempie tutte insieme }
  Numeri := TList<Int>.Create();
  Classifiche := TList<TElenco>.Create();
  for Indice := 0 to Sito().Categorie - 1 do
  begin
    Categoria := Sito().Categoria(Indice);
    Classifica := Home.NuovaClassifica();
    Classifica.Titolo := Categoria.Nome;
    Classifica.Indirizzo := 'categoria/' + Categoria.Slug;
    Numeri.Add(Categoria.Id);
    Classifiche.Add(Classifica);
  end;
  Prodotti.PiuVenduti(Numeri, Classifiche, 5);
  Sito().Canonico := '/';
  Mostra('Benvenuti', 'home');
end;

end.
