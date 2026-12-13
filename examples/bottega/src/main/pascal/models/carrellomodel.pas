{ Il carrello del visitatore con prezzi e giacenze riletti dalla base: nella sessione stanno solo
  numeri di prodotto e quantità ("3=1;17=2;"), che CarrelloDao rilegge a ogni richiesta. }
unit carrellomodel;

interface

uses
  SysUtils, StrUtils, Generics.Collections, pspbean, rigamodel;

type
  TCarrello = class(TPspBean)
  private
    FRighe: TList<TRiga>;
    FSubtotale, FPesoG, FSogliaGratis: Int;
    function GetConta: Int;
    function GetPezzi: Int;
    function GetPesoChili: string;
    function GetSpedizioneGratis: Boolean;
    function GetMancaAllaGratuita: Int;
    function GetImponibile: Int;
    function GetImposta: Int;
  public
    constructor Create; override;
    procedure Svuota;
    { Una riga in più, col peso di un pezzo: subtotale e peso del pacco si aggiornano. }
    procedure Aggiungi(NuovaRiga: TRiga; PesoUnitarioG: Int);
  published
    function Riga(Indice: Int): TRiga;
    property Conta: Int read GetConta;
    property Pezzi: Int read GetPezzi;
    property Subtotale: Int read FSubtotale;
    property Imponibile: Int read GetImponibile;
    property Imposta: Int read GetImposta;
    property PesoG: Int read FPesoG;
    { il peso del pacco in chili, con la virgola: 1,9 }
    property PesoChili: string read GetPesoChili;
    { la spesa oltre la quale il corriere in Italia è gratuito (0 = mai) e quanto manca }
    property SogliaGratis: Int read FSogliaGratis write FSogliaGratis;
    property SpedizioneGratis: Boolean read GetSpedizioneGratis;
    property MancaAllaGratuita: Int read GetMancaAllaGratuita;
  end;

{ Le voci del testo tenuto nella sessione, divise al punto e virgola: «3=1», «17=2». Un testo
  vuoto non ha voci. }
function CarrelloVoci(const Testo: string): TList<String>;
{ Il numero del prodotto di una voce (ciò che sta prima dell'uguale; '' se l'uguale manca) e la
  sua quantità (ciò che sta dopo; la voce intera se l'uguale manca). }
function VoceNome(const Voce: string): string;
function VoceValore(const Voce: string): string;
{ Il testo tenuto nella sessione. Quanti = 0 toglie il prodotto. }
function CarrelloQuanti(const Testo: string; Id: Int): Int;
function CarrelloImposta(const Testo: string; Id, Quanti: Int): string;
function CarrelloPezzi(const Testo: string): Int;

implementation

uses
  modelbase;

constructor TCarrello.Create;
begin
  inherited Create();
  FRighe := TList<TRiga>.Create();
end;

function TCarrello.GetConta: Int;
begin
  Result := FRighe.Count;
end;

function TCarrello.GetPezzi: Int;
var
  Indice: Int;
begin
  Result := 0;
  for Indice := 0 to FRighe.Count - 1 do
    Result := Result + FRighe[Indice].Quanti;
end;

{ L'IVA è già nei prezzi: la si scorpora per mostrarla. Arrotondamento al centesimo più vicino
  con aritmetica intera (una metà esatta non può capitare: 100 e 122 hanno in comune solo 2). }
function TCarrello.GetImponibile: Int;
begin
  Result := (FSubtotale * 200 + 100 + IVA) div (2 * (100 + IVA));
end;

function TCarrello.GetImposta: Int;
begin
  Result := FSubtotale - GetImponibile();
end;

function TCarrello.GetPesoChili: string;
var
  Etti: Int;
begin
  Etti := (FPesoG + 50) div 100;
  Result := IntToStr(Etti div 10) + ',' + IntToStr(Etti mod 10);
end;

function TCarrello.GetSpedizioneGratis: Boolean;
begin
  Result := (FSogliaGratis > 0) and (FSubtotale >= FSogliaGratis);
end;

function TCarrello.GetMancaAllaGratuita: Int;
begin
  if (FSogliaGratis > 0) and (FSubtotale < FSogliaGratis) then
    Result := FSogliaGratis - FSubtotale
  else
    Result := 0;
end;

function TCarrello.Riga(Indice: Int): TRiga;
begin
  if (Indice < 0) or (Indice >= FRighe.Count) then
    raise Exception.Create('Carrello.Riga: nessuna riga ' + IntToStr(Indice));
  Result := FRighe[Indice];
end;

function CarrelloVoci(const Testo: string): TList<String>;
var
  Inizio, Posizione: Int;
begin
  Result := TList<String>.Create();
  Inizio := 0;
  for Posizione := 0 to Length(Testo) - 1 do
    if Testo[Posizione] = Ord(';') then
    begin
      Result.Add(Copy(Testo, Inizio, Posizione - Inizio));
      Inizio := Posizione + 1;
    end;
  if Inizio < Length(Testo) then
    Result.Add(Copy(Testo, Inizio, Length(Testo) - Inizio));
end;

function VoceNome(const Voce: string): string;
var
  Uguale: Int;
begin
  Uguale := Pos('=', Voce);
  if Uguale < 0 then
    Result := ''
  else
    Result := Copy(Voce, 0, Uguale);
end;

function VoceValore(const Voce: string): string;
var
  Uguale: Int;
begin
  Uguale := Pos('=', Voce);
  if Uguale < 0 then
    Result := Voce
  else
    Result := Copy(Voce, Uguale + 1, Length(Voce));
end;

function CarrelloQuanti(const Testo: string; Id: Int): Int;
var
  Voci: TList<String>;
  Indice: Int;
begin
  Result := 0;
  Voci := CarrelloVoci(Testo);
  for Indice := 0 to Voci.Count - 1 do
    if (Pos('=', Voci[Indice]) >= 0) and (VoceNome(Voci[Indice]) = IntToStr(Id)) then
    begin
      Result := Numero(VoceValore(Voci[Indice]), 0);
      Exit;
    end;
end;

function CarrelloImposta(const Testo: string; Id, Quanti: Int): string;
var
  Voci: TList<String>;
  Indice: Int;
begin
  Voci := CarrelloVoci(Testo);
  Result := '';
  for Indice := 0 to Voci.Count - 1 do
    if (Voci[Indice] <> '') and (VoceNome(Voci[Indice]) <> IntToStr(Id)) then
      Result := Result + Voci[Indice] + ';';
  if Quanti > 0 then
    Result := Result + IntToStr(Id) + '=' + IntToStr(Quanti) + ';';
end;

function CarrelloPezzi(const Testo: string): Int;
var
  Voci: TList<String>;
  Indice: Int;
begin
  Result := 0;
  Voci := CarrelloVoci(Testo);
  for Indice := 0 to Voci.Count - 1 do
    Result := Result + Numero(VoceValore(Voci[Indice]), 0);
end;

procedure TCarrello.Svuota;
begin
  FRighe.Clear();
  FSubtotale := 0;
  FPesoG := 0;
end;

procedure TCarrello.Aggiungi(NuovaRiga: TRiga; PesoUnitarioG: Int);
begin
  FRighe.Add(NuovaRiga);
  FSubtotale := FSubtotale + NuovaRiga.Importo;
  FPesoG := FPesoG + NuovaRiga.Quanti * PesoUnitarioG;
end;

end.
