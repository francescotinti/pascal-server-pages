{ Il riepilogo delle vendite che la pagina /admin/riepilogo mostra: gli ordini per stato, i prodotti
  per categoria, i prodotti mai venduti. Sono oggetti per la vista, senza una tabella: li riempie
  TSummaryService coi valori delle sue query. Alle viste arriva come «SalesSummary». }
unit salessummarymodel;

interface

uses
  SysUtils, Generics.Collections, pspbean;

type
  { Gli ordini che sono in uno stato: quanti, e la somma dei loro totali in centesimi. }
  TStatusTotal = class(TPspBean)
  private
    FStatus: string;
    FOrders, FTotalCents: Int;
  published
    property Status: string read FStatus write FStatus;
    property Orders: Int read FOrders write FOrders;
    property TotalCents: Int read FTotalCents write FTotalCents;
  end;

  { Una categoria e quanti prodotti ha, anche fuori vendita; zero se è vuota. }
  TCategoryTotal = class(TPspBean)
  private
    FName: string;
    FProducts: Int;
  published
    property Name: string read FName write FName;
    property Products: Int read FProducts write FProducts;
  end;

  { Un prodotto che nessuno ha mai ordinato. }
  TUnsoldProduct = class(TPspBean)
  private
    FId: Int;
    FName: string;
  published
    property Id: Int read FId write FId;
    property Name: string read FName write FName;
  end;

  TSalesSummary = class(TPspBean)
  private
    FStatuses: TList<TStatusTotal>;
    FCategories: TList<TCategoryTotal>;
    FUnsold: TList<TUnsoldProduct>;
    FUnsoldTotal: Int;
    function GetStatusCount: Int;
    function GetCategoryCount: Int;
    function GetUnsoldCount: Int;
  public
    constructor Create; override;
    procedure AddStatus(const StatusName: string; OrderCount, Cents: Int);
    procedure AddCategory(const CategoryName: string; ProductCount: Int);
    procedure AddUnsold(ProductId: Int; const ProductName: string);
  published
    { le righe di ogni parte si contano da 0 }
    function StatusAt(Position: Int): TStatusTotal;
    function CategoryAt(Position: Int): TCategoryTotal;
    function UnsoldAt(Position: Int): TUnsoldProduct;
    property StatusCount: Int read GetStatusCount;
    property CategoryCount: Int read GetCategoryCount;
    { quanti prodotti mai venduti sono elencati, e quanti sono in tutto }
    property UnsoldCount: Int read GetUnsoldCount;
    property UnsoldTotal: Int read FUnsoldTotal write FUnsoldTotal;
  end;

implementation

constructor TSalesSummary.Create;
begin
  inherited Create();
  FStatuses := TList<TStatusTotal>.Create();
  FCategories := TList<TCategoryTotal>.Create();
  FUnsold := TList<TUnsoldProduct>.Create();
end;

procedure TSalesSummary.AddStatus(const StatusName: string; OrderCount, Cents: Int);
var
  Added: TStatusTotal;
begin
  Added := TStatusTotal.Create();
  Added.Status := StatusName;
  Added.Orders := OrderCount;
  Added.TotalCents := Cents;
  FStatuses.Add(Added);
end;

procedure TSalesSummary.AddCategory(const CategoryName: string; ProductCount: Int);
var
  Added: TCategoryTotal;
begin
  Added := TCategoryTotal.Create();
  Added.Name := CategoryName;
  Added.Products := ProductCount;
  FCategories.Add(Added);
end;

procedure TSalesSummary.AddUnsold(ProductId: Int; const ProductName: string);
var
  Added: TUnsoldProduct;
begin
  Added := TUnsoldProduct.Create();
  Added.Id := ProductId;
  Added.Name := ProductName;
  FUnsold.Add(Added);
end;

function TSalesSummary.GetStatusCount: Int;
begin
  Result := FStatuses.Count;
end;

function TSalesSummary.GetCategoryCount: Int;
begin
  Result := FCategories.Count;
end;

function TSalesSummary.GetUnsoldCount: Int;
begin
  Result := FUnsold.Count;
end;

function TSalesSummary.StatusAt(Position: Int): TStatusTotal;
begin
  if (Position < 0) or (Position >= FStatuses.Count) then
    raise Exception.Create('SalesSummary: nessuno stato ' + IntToStr(Position));
  Result := FStatuses[Position];
end;

function TSalesSummary.CategoryAt(Position: Int): TCategoryTotal;
begin
  if (Position < 0) or (Position >= FCategories.Count) then
    raise Exception.Create('SalesSummary: nessuna categoria ' + IntToStr(Position));
  Result := FCategories[Position];
end;

function TSalesSummary.UnsoldAt(Position: Int): TUnsoldProduct;
begin
  if (Position < 0) or (Position >= FUnsold.Count) then
    raise Exception.Create('SalesSummary: nessun prodotto mai venduto ' + IntToStr(Position));
  Result := FUnsold[Position];
end;

end.
