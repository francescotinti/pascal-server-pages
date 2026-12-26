{ Una riga della tabella prodotti come la vede l'elenco dell'area riservata: poche colonne e la
  categoria come oggetto legato. Non è TProdotto, che è ciò che vedono le viste del negozio (col
  prezzo in vigore oggi, calcolato): questa è la riga e basta, e la legge il DAO generico
  (prodottorigadao). Serve solo a leggere: le altre colonne della tabella qui non ci sono, e a
  scrivere un prodotto resta TProdottoDao. }
unit prodottorigamodel;

interface

uses
  pspbean, pspmapping, categoriamodel;

type
  TProdottoRiga = class(TPspBean)
  private
    FId, FPrezzo, FGiacenza, FCategoriaId: Int;
    FNome: string;
    FInVendita: Boolean;
    FCategoria: TCategoria;
  public
    procedure Mapping(Into: TPspMapping); override;
  published
    property Id: Int read FId write FId;
    property Nome: string read FNome write FNome;
    { il prezzo di listino, in centesimi }
    property Prezzo: Int read FPrezzo write FPrezzo;
    property Giacenza: Int read FGiacenza write FGiacenza;
    property InVendita: Boolean read FInVendita write FInVendita;
    property CategoriaId: Int read FCategoriaId write FCategoriaId;
    { la categoria del prodotto: la riempie chi la chiede (Fetch('Categoria')) }
    property Categoria: TCategoria read FCategoria write FCategoria;
  end;

implementation

procedure TProdottoRiga.Mapping(Into: TPspMapping);
begin
  Into.Table('prodotti');
  { poche colonne della tabella: una riga così non si scrive (un Save la lascerebbe a metà) }
  Into.ReadOnly();
  { il legame: la colonna categoria_id porta alla riga della categoria }
  Into.Reference('Categoria', 'CategoriaId');
end;

end.
