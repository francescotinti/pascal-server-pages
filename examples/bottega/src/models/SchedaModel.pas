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
    function DatoNome(I: Integer): string;
    function DatoValore(I: Integer): string;
  end;
  {$M-}

  TScheda = class(TPspBean, IScheda)
  private
    FProdotto: TProdotto;
    FDati: TStringList;
    FFoto: Integer;
    function GetDati: Integer;
  public
    constructor Create; override;
    destructor Destroy; override;
    procedure Imposta(P: TProdotto);
    procedure CaricaDati;
  published
    function Prodotto: TProdotto;
    function DatoNome(I: Integer): string;
    function DatoValore(I: Integer): string;
    property Dati: Integer read GetDati;
    property Foto: Integer read FFoto write FFoto;
  end;

implementation

uses
  ModelBase;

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

procedure TScheda.Imposta(P: TProdotto);
begin
  FProdotto.Free;
  FProdotto := P;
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

function TScheda.DatoNome(I: Integer): string;
begin
  Result := FDati.Names[I];
end;

function TScheda.DatoValore(I: Integer): string;
begin
  Result := FDati.ValueFromIndex[I];
end;

procedure TScheda.CaricaDati;
begin
  FDati.Clear;
  Db.Prepare(BASE, 'select nome, valore from caratteristiche where prodotto_id = :p order by ordine');
  Db.Param('p', Prodotto.Id);
  while not Db.EOF do
  begin
    FDati.Add(Db.Field('nome') + '=' + Db.Field('valore'));
    Db.Next;
  end;
end;

end.
