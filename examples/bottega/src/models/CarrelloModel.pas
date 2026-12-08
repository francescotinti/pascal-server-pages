unit CarrelloModel;

{ Il carrello del visitatore. Nella sessione stanno solo numeri di prodotto e quantità
  ("3=1;17=2;"): prezzi e giacenze li rilegge CarrelloDao a ogni richiesta. }

{$mode objfpc}{$H+}

interface

uses
  SysUtils, Classes, Contnrs, pspbean, RigaModel;

type
  {$M+}
  ICarrello = interface
    ['{0C1E6B8A-1B0E-4B56-9C55-6B0D3B1F0A05}']
    function Riga(Indice: Integer): TRiga;
  end;
  {$M-}

  { Il carrello del visitatore con prezzi e giacenze riletti dalla base: nella sessione stanno
    solo numeri di prodotto e quantità ("3=1;17=2;"). }
  TCarrello = class(TPspBean, ICarrello)
  private
    FRighe: TObjectList;
    FSubtotale, FPesoG, FSogliaGratis: Integer;
    function GetConta: Integer;
    function GetPezzi: Integer;
    function GetPesoChili: string;
    function GetSpedizioneGratis: Boolean;
    function GetMancaAllaGratuita: Integer;
    function GetImponibile: Integer;
    function GetImposta: Integer;
  public
    constructor Create; override;
    destructor Destroy; override;
    procedure Svuota;
    { Una riga in più, col peso di un pezzo: subtotale e peso del pacco si aggiornano. }
    procedure Aggiungi(NuovaRiga: TRiga; PesoUnitarioG: Integer);
  published
    function Riga(Indice: Integer): TRiga;
    property Conta: Integer read GetConta;
    property Pezzi: Integer read GetPezzi;
    property Subtotale: Integer read FSubtotale;
    property Imponibile: Integer read GetImponibile;
    property Imposta: Integer read GetImposta;
    property PesoG: Integer read FPesoG;
    { il peso del pacco in chili, con la virgola: 1,9 }
    property PesoChili: string read GetPesoChili;
    { la spesa oltre la quale il corriere in Italia è gratuito (0 = mai) e quanto manca }
    property SogliaGratis: Integer read FSogliaGratis write FSogliaGratis;
    property SpedizioneGratis: Boolean read GetSpedizioneGratis;
    property MancaAllaGratuita: Integer read GetMancaAllaGratuita;
  end;

{ Il testo tenuto nella sessione. Quanti = 0 toglie il prodotto. }
function CarrelloQuanti(const Testo: string; Id: Integer): Integer;
function CarrelloImposta(const Testo: string; Id, Quanti: Integer): string;
function CarrelloPezzi(const Testo: string): Integer;

implementation

uses
  ModelBase;

constructor TCarrello.Create;
begin
  inherited;
  FRighe := TObjectList.Create(True);
end;

destructor TCarrello.Destroy;
begin
  FRighe.Free;
  inherited;
end;

function TCarrello.GetConta: Integer;
begin
  Result := FRighe.Count;
end;

function TCarrello.GetPezzi: Integer;
var
  Indice: Integer;
begin
  Result := 0;
  for Indice := 0 to FRighe.Count - 1 do
    Inc(Result, TRiga(FRighe[Indice]).Quanti);
end;

{ L'IVA è già nei prezzi: la si scorpora per mostrarla. }
function TCarrello.GetImponibile: Integer;
begin
  Result := Round(FSubtotale * 100 / (100 + IVA));
end;

function TCarrello.GetImposta: Integer;
begin
  Result := FSubtotale - GetImponibile;
end;

function TCarrello.GetPesoChili: string;
var
  Etti: Integer;
begin
  Etti := (FPesoG + 50) div 100;
  Result := IntToStr(Etti div 10) + ',' + IntToStr(Etti mod 10);
end;

function TCarrello.GetSpedizioneGratis: Boolean;
begin
  Result := (FSogliaGratis > 0) and (FSubtotale >= FSogliaGratis);
end;

function TCarrello.GetMancaAllaGratuita: Integer;
begin
  if (FSogliaGratis > 0) and (FSubtotale < FSogliaGratis) then
    Result := FSogliaGratis - FSubtotale
  else
    Result := 0;
end;

function TCarrello.Riga(Indice: Integer): TRiga;
begin
  if (Indice < 0) or (Indice >= FRighe.Count) then
    raise Exception.CreateFmt('Carrello.Riga: nessuna riga %d', [Indice]);
  Result := TRiga(FRighe[Indice]);
end;

function CarrelloQuanti(const Testo: string; Id: Integer): Integer;
var
  Voci: TStringList;
begin
  Voci := TStringList.Create;
  try
    Voci.Delimiter := ';';
    Voci.StrictDelimiter := True;
    Voci.DelimitedText := Testo;
    Result := StrToIntDef(Voci.Values[IntToStr(Id)], 0);
  finally
    Voci.Free;
  end;
end;

function CarrelloImposta(const Testo: string; Id, Quanti: Integer): string;
var
  Voci: TStringList;
  Indice: Integer;
begin
  Voci := TStringList.Create;
  try
    Voci.Delimiter := ';';
    Voci.StrictDelimiter := True;
    Voci.DelimitedText := Testo;
    for Indice := Voci.Count - 1 downto 0 do
      if (Voci[Indice] = '') or (Voci.Names[Indice] = IntToStr(Id)) then
        Voci.Delete(Indice);
    if Quanti > 0 then
      Voci.Add(IntToStr(Id) + '=' + IntToStr(Quanti));
    Result := '';
    for Indice := 0 to Voci.Count - 1 do
      Result := Result + Voci[Indice] + ';';
  finally
    Voci.Free;
  end;
end;

function CarrelloPezzi(const Testo: string): Integer;
var
  Voci: TStringList;
  Indice: Integer;
begin
  Result := 0;
  Voci := TStringList.Create;
  try
    Voci.Delimiter := ';';
    Voci.StrictDelimiter := True;
    Voci.DelimitedText := Testo;
    for Indice := 0 to Voci.Count - 1 do
      Inc(Result, StrToIntDef(Voci.ValueFromIndex[Indice], 0));
  finally
    Voci.Free;
  end;
end;

procedure TCarrello.Svuota;
begin
  FRighe.Clear;
  FSubtotale := 0;
  FPesoG := 0;
end;

procedure TCarrello.Aggiungi(NuovaRiga: TRiga; PesoUnitarioG: Integer);
begin
  FRighe.Add(NuovaRiga);
  Inc(FSubtotale, NuovaRiga.Importo);
  Inc(FPesoG, NuovaRiga.Quanti * PesoUnitarioG);
end;

end.
