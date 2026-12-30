{ Un servizio del sito: salva un prodotto dell'area riservata con le sue caratteristiche e le sue
  etichette, tutto o niente. È lo @Service di Spring con un metodo @Transactional che chiama più
  DAO: la transazione la apre e la chiude il motore attorno al metodo, e quelle dei DAO chiamati
  dentro (Crea, Aggiorna, Scrivi, ScriviEtichette hanno la loro) si uniscono a questa. Un'eccezione
  annulla tutto ed esce a chi ha chiamato. Nel file del sito: <bean id="productService"
  class="TProductService"/>; i DAO arrivano per tipo, e chi ha una proprietà TProductService lo
  riceve allo stesso modo. Va creato dal file del sito: fatto a mano non avrebbe la transazione. }
unit productservice;

interface

uses
  pspbean, pspdao, prodottodao, schedatecnicadao;

type
  { Ciò che il modulo del prodotto porta, già controllato e convertito. }
  TProductDraft = class
  public
    Name, Description, Slug, Colour: string;
    CategoryId, PriceCents, Stock, WeightGrams: Int;
    OnSale: Boolean;
    { le caratteristiche e le etichette si riscrivono solo se il modulo le portava }
    WithFeatures, WithTags: Boolean;
    Features, Tags: string;
  end;

  TProductService = class(TPspService)
  private
    FProducts: TProdottoDao;
    FSheets: TSchedaTecnicaDao;
    procedure WriteSheet(ProductId: Int; Draft: TProductDraft);
  public
    { Un prodotto nuovo, fuori vendita: restituisce il suo numero. }
    [Transactional('db=bottega')]
    function CreateProduct(Draft: TProductDraft): Int; virtual;
    { Le modifiche a un prodotto che c'è. }
    [Transactional('db=bottega')]
    procedure SaveProduct(ProductId: Int; Draft: TProductDraft); virtual;
  published
    { i DAO: li mette qui il motore (context.xml) }
    property Products: TProdottoDao read FProducts write FProducts;
    property Sheets: TSchedaTecnicaDao read FSheets write FSheets;
  end;

implementation

function TProductService.CreateProduct(Draft: TProductDraft): Int;
begin
  Result := FProducts.Crea(Draft.Name, Draft.Description, Draft.Slug, Draft.Colour, Draft.CategoryId,
    Draft.PriceCents, Draft.Stock, Draft.WeightGrams);
  WriteSheet(Result, Draft);
end;

procedure TProductService.SaveProduct(ProductId: Int; Draft: TProductDraft);
begin
  FProducts.Aggiorna(ProductId, Draft.Name, Draft.Description, Draft.Colour, Draft.CategoryId,
    Draft.PriceCents, Draft.Stock, Draft.WeightGrams, Draft.OnSale);
  WriteSheet(ProductId, Draft);
end;

procedure TProductService.WriteSheet(ProductId: Int; Draft: TProductDraft);
begin
  if Draft.WithFeatures then
    FSheets.Scrivi(ProductId, Draft.Features);
  if Draft.WithTags then
    FSheets.ScriviEtichette(ProductId, Draft.Tags);
end;

end.
