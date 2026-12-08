unit SitoModel;

{ Ciò che serve a ogni vista: titolo, menu delle categorie, pezzi nel carrello, token dei moduli. }

{$mode objfpc}{$H+}

interface

uses
  SysUtils, Contnrs, pspbean, CategoriaModel;

type
  {$M+}
  ISito = interface
    ['{0C1E6B8A-1B0E-4B56-9C55-6B0D3B1F0A02}']
    function Categoria(Indice: Integer): TCategoria;
  end;
  {$M-}

  { Ciò che serve a ogni pagina: titolo, menu delle categorie, pezzi nel carrello, token dei
    moduli. Lo riempie il controller di base. }
  TSito = class(TPspBean, ISito)
  private
    FCategorie: TObjectList;
    FTitolo, FCanonico, FToken, FAvviso: string;
    FCarrelloPezzi: Integer;
    function GetCategorie: Integer;
  public
    constructor Create; override;
    destructor Destroy; override;
    procedure Svuota;
    procedure Aggiungi(NuovaCategoria: TCategoria);
    function TrovaCategoria(const Slug: string): TCategoria;
  published
    function Categoria(Indice: Integer): TCategoria;
    property Categorie: Integer read GetCategorie;
    property Titolo: string read FTitolo write FTitolo;
    property Canonico: string read FCanonico write FCanonico;
    property Token: string read FToken write FToken;
    property Avviso: string read FAvviso write FAvviso;
    property CarrelloPezzi: Integer read FCarrelloPezzi write FCarrelloPezzi;
  end;

implementation

constructor TSito.Create;
begin
  inherited;
  FCategorie := TObjectList.Create(True);
end;

destructor TSito.Destroy;
begin
  FCategorie.Free;
  inherited;
end;

function TSito.GetCategorie: Integer;
begin
  Result := FCategorie.Count;
end;

function TSito.Categoria(Indice: Integer): TCategoria;
begin
  if (Indice < 0) or (Indice >= FCategorie.Count) then
    raise Exception.CreateFmt('Sito.Categoria: nessuna categoria %d', [Indice]);
  Result := TCategoria(FCategorie[Indice]);
end;

function TSito.TrovaCategoria(const Slug: string): TCategoria;
var
  Indice: Integer;
begin
  Result := nil;
  for Indice := 0 to FCategorie.Count - 1 do
    if TCategoria(FCategorie[Indice]).Slug = Slug then
      Result := TCategoria(FCategorie[Indice]);
end;

procedure TSito.Svuota;
begin
  FCategorie.Clear;
end;

procedure TSito.Aggiungi(NuovaCategoria: TCategoria);
begin
  FCategorie.Add(NuovaCategoria);
end;

end.
