{ Ciò che serve a ogni vista: titolo, menu delle categorie, pezzi nel carrello, token dei moduli.
  Lo riempie il controller di base. }
unit sitomodel;

interface

uses
  SysUtils, Generics.Collections, pspbean, categoriamodel;

type
  TSito = class(TPspBean)
  private
    FCategorie: TList<TCategoria>;
    FTitolo, FCanonico, FToken, FAvviso, FFornitore: string;
    FCarrelloPezzi: Int;
    function GetCategorie: Int;
  public
    constructor Create; override;
    procedure Svuota;
    procedure Aggiungi(NuovaCategoria: TCategoria);
    function TrovaCategoria(const Slug: string): TCategoria;
  published
    function Categoria(Indice: Int): TCategoria;
    property Categorie: Int read GetCategorie;
    property Titolo: string read FTitolo write FTitolo;
    property Canonico: string read FCanonico write FCanonico;
    property Token: string read FToken write FToken;
    property Avviso: string read FAvviso write FAvviso;
    { il nome del fornitore esterno con cui si può entrare (pagina d'accesso); '' se non c'è }
    property Fornitore: string read FFornitore write FFornitore;
    property CarrelloPezzi: Int read FCarrelloPezzi write FCarrelloPezzi;
  end;

implementation

constructor TSito.Create;
begin
  inherited Create();
  FCategorie := TList<TCategoria>.Create();
end;

function TSito.GetCategorie: Int;
begin
  Result := FCategorie.Count;
end;

function TSito.Categoria(Indice: Int): TCategoria;
begin
  if (Indice < 0) or (Indice >= FCategorie.Count) then
    raise Exception.Create('Sito.Categoria: nessuna categoria ' + IntToStr(Indice));
  Result := FCategorie[Indice];
end;

function TSito.TrovaCategoria(const Slug: string): TCategoria;
var
  Indice: Int;
begin
  Result := nil;
  for Indice := 0 to FCategorie.Count - 1 do
    if FCategorie[Indice].Slug = Slug then
      Result := FCategorie[Indice];
end;

procedure TSito.Svuota;
begin
  FCategorie.Clear();
end;

procedure TSito.Aggiungi(NuovaCategoria: TCategoria);
begin
  FCategorie.Add(NuovaCategoria);
end;

end.
