unit ElencoModel;

{ Un elenco di prodotti, con ciò che serve a mostrarlo a pagine. }

{$mode objfpc}{$H+}

interface

uses
  SysUtils, Contnrs, pspbean, ProdottoModel;

type
  {$M+}
  IElenco = interface
    ['{0C1E6B8A-1B0E-4B56-9C55-6B0D3B1F0A01}']
    function Voce(Indice: Integer): TProdotto;
    function Paginazione(const Indirizzo: string): string;
  end;
  {$M-}

  { Un elenco di prodotti, con ciò che serve a mostrarlo a pagine. È il componente riusabile del
    sito: Paginazione produce i collegamenti «indietro, 1 2 3, avanti», come farebbe una
    libreria di tag. }
  TElenco = class(TPspBean, IElenco)
  private
    FVoci: TObjectList;
    FTitolo, FIndirizzo, FDescrizione, FOrdine: string;
    FTotale, FPagina, FPagine: Integer;
    function GetConta: Integer;
  public
    constructor Create; override;
    destructor Destroy; override;
    procedure Aggiungi(Prodotto: TProdotto);
    { Quanti prodotti ci sono in tutto e quale pagina è stata chiesta: da qui Pagina e Pagine. }
    procedure ImpostaPagine(ATotale, APagina: Integer);
  published
    function Voce(Indice: Integer): TProdotto;
    function Paginazione(const Indirizzo: string): string;
    property Conta: Integer read GetConta;
    property Titolo: string read FTitolo write FTitolo;
    property Descrizione: string read FDescrizione write FDescrizione;
    { l'indirizzo dell'elenco, senza parametri, e l'ordinamento in vigore }
    property Indirizzo: string read FIndirizzo write FIndirizzo;
    property Ordine: string read FOrdine write FOrdine;
    property Totale: Integer read FTotale;
    property Pagina: Integer read FPagina;
    property Pagine: Integer read FPagine;
  end;

implementation

uses
  ModelBase;

constructor TElenco.Create;
begin
  inherited;
  FVoci := TObjectList.Create(True);
  FPagina := 1;
  FPagine := 1;
end;

destructor TElenco.Destroy;
begin
  FVoci.Free;
  inherited;
end;

procedure TElenco.Aggiungi(Prodotto: TProdotto);
begin
  FVoci.Add(Prodotto);
end;

procedure TElenco.ImpostaPagine(ATotale, APagina: Integer);
begin
  FTotale := ATotale;
  FPagine := (ATotale + PER_PAGINA - 1) div PER_PAGINA;
  if FPagine < 1 then
    FPagine := 1;
  FPagina := APagina;
  if FPagina < 1 then
    FPagina := 1;
  if FPagina > FPagine then
    FPagina := FPagine;
end;

function TElenco.GetConta: Integer;
begin
  Result := FVoci.Count;
end;

function TElenco.Voce(Indice: Integer): TProdotto;
begin
  if (Indice < 0) or (Indice >= FVoci.Count) then
    raise Exception.CreateFmt('Elenco.Voce: nessuna voce %d', [Indice]);
  Result := TProdotto(FVoci[Indice]);
end;

{ Indirizzo è quello dell'elenco, già con i suoi parametri; qui si aggiunge solo la pagina. }
function TElenco.Paginazione(const Indirizzo: string): string;
var
  Indice: Integer;
  Separatore: string;

  function Verso(NumeroPagina: Integer): string;
  begin
    Result := Html(Indirizzo + Separatore + 'p=' + IntToStr(NumeroPagina));
  end;

begin
  if Pos('?', Indirizzo) > 0 then
    Separatore := '&'
  else
    Separatore := '?';
  Result := '<nav class="pagine" aria-label="Pagine">';
  if FPagina > 1 then
    Result := Result + '<a class="bottone" rel="prev" href="' + Verso(FPagina - 1) + '">← Indietro</a> '
  else
    Result := Result + '<span class="bottone spento">← Indietro</span> ';
  for Indice := 1 to FPagine do
    if Indice = FPagina then
      Result := Result + '<a class="qui" aria-current="page" href="' + Verso(Indice) + '">' + IntToStr(Indice) + '</a> '
    else
      Result := Result + '<a href="' + Verso(Indice) + '">' + IntToStr(Indice) + '</a> ';
  if FPagina < FPagine then
    Result := Result + '<a class="bottone" rel="next" href="' + Verso(FPagina + 1) + '">Avanti →</a>'
  else
    Result := Result + '<span class="bottone spento">Avanti →</span>';
  Result := Result + ' <span class="nota">Pagina ' + IntToStr(FPagina) + ' di ' + IntToStr(FPagine) + '</span></nav>';
end;

end.
