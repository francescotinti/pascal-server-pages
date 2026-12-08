unit SchedaModel;

{ La pagina di un prodotto: il prodotto, le sue caratteristiche, la foto scelta. }

{$mode objfpc}{$H+}

interface

uses
  SysUtils, Classes, pspbean, ProdottoModel;

type
  {$M+}
  IScheda = interface
    ['{0C1E6B8A-1B0E-4B56-9C55-6B0D3B1F0A04}']
    function Prodotto: TProdotto;
    function DatoNome(Indice: Integer): string;
    function DatoValore(Indice: Integer): string;
  end;
  {$M-}

  TScheda = class(TPspBean, IScheda)
  private
    FProdotto: TProdotto;
    FDati: TStringList;
    FFoto, FQuanteFoto: Integer;
    function GetDati: Integer;
  public
    constructor Create; override;
    destructor Destroy; override;
    procedure Imposta(NuovoProdotto: TProdotto);
    procedure SvuotaDati;
    procedure AggiungiDato(const Nome, Valore: string);
  published
    function Prodotto: TProdotto;
    function DatoNome(Indice: Integer): string;
    function DatoValore(Indice: Integer): string;
    property Dati: Integer read GetDati;
    { la foto mostrata in grande (da 1) e quante ce ne sono: le caricate, o le quattro disegnate }
    property Foto: Integer read FFoto write FFoto;
    property QuanteFoto: Integer read FQuanteFoto write FQuanteFoto;
  end;

implementation

constructor TScheda.Create;
begin
  inherited;
  FDati := TStringList.Create;
  FFoto := 1;
end;

destructor TScheda.Destroy;
begin
  FDati.Free;
  FProdotto.Free;
  inherited;
end;

procedure TScheda.Imposta(NuovoProdotto: TProdotto);
begin
  FProdotto.Free;
  FProdotto := NuovoProdotto;
end;

function TScheda.Prodotto: TProdotto;
begin
  if FProdotto = nil then
    raise Exception.Create('Scheda.Prodotto: nessun prodotto (la pagina va mostrata da un controller)');
  Result := FProdotto;
end;

function TScheda.GetDati: Integer;
begin
  Result := FDati.Count;
end;

function TScheda.DatoNome(Indice: Integer): string;
begin
  Result := FDati.Names[Indice];
end;

function TScheda.DatoValore(Indice: Integer): string;
begin
  Result := FDati.ValueFromIndex[Indice];
end;

procedure TScheda.SvuotaDati;
begin
  FDati.Clear;
end;

procedure TScheda.AggiungiDato(const Nome, Valore: string);
begin
  FDati.Add(Nome + '=' + Valore);
end;

end.
