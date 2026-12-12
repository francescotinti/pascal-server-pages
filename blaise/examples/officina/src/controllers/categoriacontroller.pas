{ GET /categoria/(c)?o=ordine&p=pagina  — i prodotti di una categoria, a pagine. }
unit categoriacontroller;

interface

uses
  basecontroller;

type
  TCategoriaController = class(TOfficinaController)
  protected
    procedure Get; override;
  end;

implementation

uses
  categoriamodel, elencomodel;

procedure TCategoriaController.Get;
var
  Categoria: TCategoria;
  Elenco: TElenco;
  Ordine: string;
begin
  Categorie().Carica(Sito());
  Categoria := Sito().TrovaCategoria(QueryString('c'));
  if Categoria = nil then
  begin
    NonTrovata();
    Exit;
  end;
  Elenco := TElenco(Bean('Elenco'));
  Ordine := QueryString('o');
  Prodotti().DiCategoria(Categoria.Id, Ordine, Intero('p', 1), Elenco);
  Elenco.Titolo := Categoria.Nome;
  Elenco.Descrizione := Categoria.Descrizione;
  Elenco.Indirizzo := 'categoria/' + Categoria.Slug;
  Elenco.Ordine := Ordine;
  Sito().Canonico := '/categoria/' + Categoria.Slug;
  Mostra(Categoria.Nome, 'categoria');
end;

end.
