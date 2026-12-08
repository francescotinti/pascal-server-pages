unit HomeModel;

{ La home: ultimi arrivi, offerte, una classifica per categoria. }

{$mode objfpc}{$H+}

interface

uses
  SysUtils, Contnrs, pspbean, ElencoModel;

type
  {$M+}
  IHome = interface
    ['{0C1E6B8A-1B0E-4B56-9C55-6B0D3B1F0A03}']
    function Arrivi: TElenco;
    function Offerte: TElenco;
    function Classifica(Indice: Integer): TElenco;
  end;
  {$M-}

  THome = class(TPspBean, IHome)
  private
    FArrivi, FOfferte: TElenco;
    FClassifiche: TObjectList;
    function GetClassifiche: Integer;
  public
    constructor Create; override;
    destructor Destroy; override;
    function NuovaClassifica: TElenco;
  published
    function Arrivi: TElenco;
    function Offerte: TElenco;
    function Classifica(Indice: Integer): TElenco;
    property Classifiche: Integer read GetClassifiche;
  end;

implementation

constructor THome.Create;
begin
  inherited;
  FArrivi := TElenco.Create;
  FOfferte := TElenco.Create;
  FClassifiche := TObjectList.Create(True);
end;

destructor THome.Destroy;
begin
  FArrivi.Free;
  FOfferte.Free;
  FClassifiche.Free;
  inherited;
end;

function THome.NuovaClassifica: TElenco;
begin
  Result := TElenco.Create;
  FClassifiche.Add(Result);
end;

function THome.GetClassifiche: Integer;
begin
  Result := FClassifiche.Count;
end;

function THome.Arrivi: TElenco;
begin
  Result := FArrivi;
end;

function THome.Offerte: TElenco;
begin
  Result := FOfferte;
end;

function THome.Classifica(Indice: Integer): TElenco;
begin
  if (Indice < 0) or (Indice >= FClassifiche.Count) then
    raise Exception.CreateFmt('Home.Classifica: nessuna classifica %d', [Indice]);
  Result := TElenco(FClassifiche[Indice]);
end;

end.
