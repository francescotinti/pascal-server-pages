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
    function Categoria(I: Integer): TCategoria;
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
    procedure CaricaCategorie;
    function TrovaCategoria(const Slug: string): TCategoria;
  published
    function Categoria(I: Integer): TCategoria;
    property Categorie: Integer read GetCategorie;
    property Titolo: string read FTitolo write FTitolo;
    property Canonico: string read FCanonico write FCanonico;
    property Token: string read FToken write FToken;
    property Avviso: string read FAvviso write FAvviso;
    property CarrelloPezzi: Integer read FCarrelloPezzi write FCarrelloPezzi;
  end;

implementation

uses
  ModelBase;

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

function TSito.Categoria(I: Integer): TCategoria;
begin
  if (I < 0) or (I >= FCategorie.Count) then
    raise Exception.CreateFmt('Sito.Categoria: nessuna categoria %d', [I]);
  Result := TCategoria(FCategorie[I]);
end;

function TSito.TrovaCategoria(const Slug: string): TCategoria;
var
  I: Integer;
begin
  Result := nil;
  for I := 0 to FCategorie.Count - 1 do
    if TCategoria(FCategorie[I]).Slug = Slug then
      Result := TCategoria(FCategorie[I]);
end;

procedure TSito.CaricaCategorie;
begin
  FCategorie.Clear;
  Db.Prepare(BASE, 'select id, slug, nome, descrizione from categorie order by ordine');
  while not Db.EOF do
  begin
    FCategorie.Add(LeggiCategoria(Db));
    Db.Next;
  end;
end;

end.
