{ Un prodotto del catalogo, come lo vedono le viste. Lo riempie ProdottoDao. }
unit prodottomodel;

interface

uses
  pspbean;

type
  TProdotto = class(TPspBean)
  private
    FId, FPrezzo, FPrezzoAttuale, FGiacenza, FPesoG, FVenduti, FCategoriaId: Int;
    FNome, FDescrizione, FIndirizzo, FCategoria, FCategoriaSlug, FOffertaFinoAl, FColore: string;
    FInVendita: Boolean;
    function GetInOfferta: Boolean;
  published
    property Id: Int read FId write FId;
    property Nome: string read FNome write FNome;
    property Descrizione: string read FDescrizione write FDescrizione;
    { prezzo di listino e prezzo in vigore oggi (più basso se c'è un'offerta) }
    property Prezzo: Int read FPrezzo write FPrezzo;
    property PrezzoAttuale: Int read FPrezzoAttuale write FPrezzoAttuale;
    property InOfferta: Boolean read GetInOfferta;
    property OffertaFinoAl: string read FOffertaFinoAl write FOffertaFinoAl;
    property Giacenza: Int read FGiacenza write FGiacenza;
    property PesoG: Int read FPesoG write FPesoG;
    property Venduti: Int read FVenduti write FVenduti;
    { indirizzo ufficiale della pagina del prodotto, dalla radice: giardino/cesoie-da-potatura }
    property Indirizzo: string read FIndirizzo write FIndirizzo;
    property Categoria: string read FCategoria write FCategoria;
    property CategoriaSlug: string read FCategoriaSlug write FCategoriaSlug;
    property CategoriaId: Int read FCategoriaId write FCategoriaId;
    { il colore con cui si disegna la foto quando non ce n'è una caricata: #rrggbb }
    property Colore: string read FColore write FColore;
    { fuori vendita il prodotto resta nella base (gli ordini fatti lo nominano) ma il negozio non lo mostra }
    property InVendita: Boolean read FInVendita write FInVendita;
  end;

implementation

function TProdotto.GetInOfferta: Boolean;
begin
  Result := FPrezzoAttuale < FPrezzo;
end;

end.
