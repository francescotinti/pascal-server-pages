unit CarrelloModel;

{ Il carrello del visitatore. Nella sessione stanno solo numeri di prodotto e quantità
  ("3=1;17=2;"): prezzi e giacenze si rileggono dalla base. }

{$mode objfpc}{$H+}

interface

uses
  SysUtils, Classes, Contnrs, pspbean, RigaModel;

type
  {$M+}
  ICarrello = interface
    ['{0C1E6B8A-1B0E-4B56-9C55-6B0D3B1F0A05}']
    function Riga(I: Integer): TRiga;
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
    { Rilegge dalla base le righe scritte in Testo; i prodotti spariti si saltano. }
    procedure Carica(const Testo: string);
  published
    function Riga(I: Integer): TRiga;
    property Conta: Integer read GetConta;
    property Pezzi: Integer read GetPezzi;
    property Subtotale: Integer read FSubtotale;
    property Imponibile: Integer read GetImponibile;
    property Imposta: Integer read GetImposta;
    property PesoG: Integer read FPesoG;
    { il peso del pacco in chili, con la virgola: 1,9 }
    property PesoChili: string read GetPesoChili;
    { la spesa oltre la quale il corriere in Italia è gratuito (0 = mai) e quanto manca }
    property SogliaGratis: Integer read FSogliaGratis;
    property SpedizioneGratis: Boolean read GetSpedizioneGratis;
    property MancaAllaGratuita: Integer read GetMancaAllaGratuita;
  end;

{ Il testo tenuto nella sessione. Quanti = 0 toglie il prodotto. }
function CarrelloQuanti(const Testo: string; Id: Integer): Integer;
function CarrelloImposta(const Testo: string; Id, Quanti: Integer): string;
function CarrelloPezzi(const Testo: string): Integer;

implementation

uses
  ModelBase, ProdottoModel;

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
  I: Integer;
begin
  Result := 0;
  for I := 0 to FRighe.Count - 1 do
    Inc(Result, TRiga(FRighe[I]).Quanti);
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

function TCarrello.Riga(I: Integer): TRiga;
begin
  if (I < 0) or (I >= FRighe.Count) then
    raise Exception.CreateFmt('Carrello.Riga: nessuna riga %d', [I]);
  Result := TRiga(FRighe[I]);
end;

procedure TCarrello.Carica(const Testo: string);
var
  Parti: TStringList;
  I, Id, Q: Integer;
  R: TRiga;
  Dove: string;
begin
  FRighe.Clear;
  FSubtotale := 0;
  FPesoG := 0;
  Parti := TStringList.Create;
  try
    Parti.Delimiter := ';';
    Parti.StrictDelimiter := True;
    Parti.DelimitedText := Testo;
    for I := 0 to Parti.Count - 1 do
    begin
      Id := StrToIntDef(Parti.Names[I], 0);
      Q := StrToIntDef(Parti.ValueFromIndex[I], 0);
      if (Id <= 0) or (Q <= 0) then
        Continue;
      Db.Prepare(BASE, 'select p.nome, p.indirizzo, p.peso_g, p.giacenza, ' + PREZZO_ORA + ' as ora from prodotti p where p.id = :id');
      Db.Param('oggi', Oggi);
      Db.Param('id', Id);
      if Db.EOF then
        Continue;
      Dove := Db.Field('indirizzo');
      if Dove = '' then
        Dove := 'prodotto/' + IntToStr(Id);
      R := NuovaRiga(Id, Q, Db.FieldInt('ora'), Db.FieldInt('giacenza'), Db.Field('nome'), Dove);
      FRighe.Add(R);
      Inc(FSubtotale, R.Importo);
      Inc(FPesoG, Q * Db.FieldInt('peso_g'));
    end;
  finally
    Parti.Free;
  end;
  FSogliaGratis := 0;
  Db.Prepare(BASE, 'select gratis_da_cent from tariffe where zona = :z and codice = :c');
  Db.Param('z', 'IT');
  Db.Param('c', 'standard');
  if not Db.EOF then
    FSogliaGratis := Db.FieldInt('gratis_da_cent');
end;

function CarrelloQuanti(const Testo: string; Id: Integer): Integer;
var
  L: TStringList;
begin
  L := TStringList.Create;
  try
    L.Delimiter := ';';
    L.StrictDelimiter := True;
    L.DelimitedText := Testo;
    Result := StrToIntDef(L.Values[IntToStr(Id)], 0);
  finally
    L.Free;
  end;
end;

function CarrelloImposta(const Testo: string; Id, Quanti: Integer): string;
var
  L: TStringList;
  I: Integer;
begin
  L := TStringList.Create;
  try
    L.Delimiter := ';';
    L.StrictDelimiter := True;
    L.DelimitedText := Testo;
    for I := L.Count - 1 downto 0 do
      if (L[I] = '') or (L.Names[I] = IntToStr(Id)) then
        L.Delete(I);
    if Quanti > 0 then
      L.Add(IntToStr(Id) + '=' + IntToStr(Quanti));
    Result := '';
    for I := 0 to L.Count - 1 do
      Result := Result + L[I] + ';';
  finally
    L.Free;
  end;
end;

function CarrelloPezzi(const Testo: string): Integer;
var
  L: TStringList;
  I: Integer;
begin
  Result := 0;
  L := TStringList.Create;
  try
    L.Delimiter := ';';
    L.StrictDelimiter := True;
    L.DelimitedText := Testo;
    for I := 0 to L.Count - 1 do
      Inc(Result, StrToIntDef(L.ValueFromIndex[I], 0));
  finally
    L.Free;
  end;
end;

end.
