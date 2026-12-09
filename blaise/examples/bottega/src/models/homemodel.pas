{ La home: ultimi arrivi, offerte, una classifica per categoria. }
unit homemodel;

interface

uses
  SysUtils, Generics.Collections, pspbean, elencomodel;

type
  THome = class(TPspBean)
  private
    FArrivi, FOfferte: TElenco;
    FClassifiche: TList<TElenco>;
    function GetClassifiche: Int;
  public
    constructor Create; override;
    function NuovaClassifica: TElenco;
  published
    function Arrivi: TElenco;
    function Offerte: TElenco;
    function Classifica(Indice: Int): TElenco;
    property Classifiche: Int read GetClassifiche;
  end;

implementation

constructor THome.Create;
begin
  inherited Create();
  FArrivi := TElenco.Create();
  FOfferte := TElenco.Create();
  FClassifiche := TList<TElenco>.Create();
end;

function THome.NuovaClassifica: TElenco;
begin
  Result := TElenco.Create();
  FClassifiche.Add(Result);
end;

function THome.GetClassifiche: Int;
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

function THome.Classifica(Indice: Int): TElenco;
begin
  if (Indice < 0) or (Indice >= FClassifiche.Count) then
    raise Exception.Create('Home.Classifica: nessuna classifica ' + IntToStr(Indice));
  Result := FClassifiche[Indice];
end;

end.
