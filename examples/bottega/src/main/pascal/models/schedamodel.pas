{ La pagina di un prodotto: il prodotto, le sue caratteristiche, la foto scelta. }
unit schedamodel;

interface

uses
  SysUtils, Generics.Collections, pspbean, prodottomodel;

type
  TScheda = class(TPspBean)
  private
    FProdotto: TProdotto;
    FNomi, FValori: TList<String>;
    FFoto, FQuanteFoto: Int;
    FEtichette: string;
    function GetDati: Int;
    procedure Controlla(Indice: Int);
  public
    constructor Create; override;
    procedure Imposta(NuovoProdotto: TProdotto);
    procedure SvuotaDati;
    procedure AggiungiDato(const Nome, Valore: string);
  published
    function Prodotto: TProdotto;
    function DatoNome(Indice: Int): string;
    function DatoValore(Indice: Int): string;
    property Dati: Int read GetDati;
    { la foto mostrata in grande (da 1) e quante ce ne sono: le caricate, o le quattro disegnate }
    property Foto: Int read FFoto write FFoto;
    property QuanteFoto: Int read FQuanteFoto write FQuanteFoto;
    { le etichette del prodotto, separate da virgole; vuoto se non ne ha }
    property Etichette: string read FEtichette write FEtichette;
  end;

implementation

constructor TScheda.Create;
begin
  inherited Create();
  FNomi := TList<String>.Create();
  FValori := TList<String>.Create();
  FFoto := 1;
end;

procedure TScheda.Imposta(NuovoProdotto: TProdotto);
begin
  FProdotto := NuovoProdotto;
end;

function TScheda.Prodotto: TProdotto;
begin
  if FProdotto = nil then
    raise Exception.Create('Scheda.Prodotto: nessun prodotto (la pagina va mostrata da un controller)');
  Result := FProdotto;
end;

function TScheda.GetDati: Int;
begin
  Result := FNomi.Count;
end;

procedure TScheda.Controlla(Indice: Int);
begin
  if (Indice < 0) or (Indice >= FNomi.Count) then
    raise Exception.Create('Scheda: nessun dato ' + IntToStr(Indice));
end;

function TScheda.DatoNome(Indice: Int): string;
begin
  Controlla(Indice);
  Result := FNomi[Indice];
end;

function TScheda.DatoValore(Indice: Int): string;
begin
  Controlla(Indice);
  Result := FValori[Indice];
end;

procedure TScheda.SvuotaDati;
begin
  FNomi.Clear();
  FValori.Clear();
end;

{ Nella versione per Free Pascal nome e valore stanno in un testo «nome=valore»: un nome con un
  «=» dentro si divide al primo. Qui lo stesso, perché le pagine siano uguali. }
procedure TScheda.AggiungiDato(const Nome, Valore: string);
var
  Intero: string;
  Uguale: Int;
begin
  Intero := Nome + '=' + Valore;
  Uguale := Pos('=', Intero);
  FNomi.Add(Copy(Intero, 0, Uguale));
  FValori.Add(Copy(Intero, Uguale + 1, Length(Intero)));
end;

end.
