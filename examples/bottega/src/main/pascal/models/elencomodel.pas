{ Un elenco di prodotti, con ciò che serve a mostrarlo a pagine. È il componente riusabile del
  sito: Paginazione produce i collegamenti «indietro, 1 2 3, avanti», come farebbe una libreria
  di tag. }
unit elencomodel;

interface

uses
  SysUtils, Generics.Collections, pspbean, prodottomodel;

type
  TElenco = class(TPspBean)
  private
    FVoci: TList<TProdotto>;
    FTitolo, FIndirizzo, FDescrizione, FOrdine: string;
    FTotale, FPagina, FPagine: Int;
    function GetConta: Int;
  public
    constructor Create; override;
    procedure Aggiungi(Prodotto: TProdotto);
    { Quanti prodotti ci sono in tutto e quale pagina è stata chiesta: da qui Pagina e Pagine. }
    procedure ImpostaPagine(ATotale, APagina: Int);
  published
    function Voce(Indice: Int): TProdotto;
    function Paginazione(const Indirizzo: string): string;
    property Conta: Int read GetConta;
    property Titolo: string read FTitolo write FTitolo;
    property Descrizione: string read FDescrizione write FDescrizione;
    { l'indirizzo dell'elenco, senza parametri, e l'ordinamento in vigore }
    property Indirizzo: string read FIndirizzo write FIndirizzo;
    property Ordine: string read FOrdine write FOrdine;
    property Totale: Int read FTotale;
    property Pagina: Int read FPagina;
    property Pagine: Int read FPagine;
  end;

implementation

uses
  modelbase;

constructor TElenco.Create;
begin
  inherited Create();
  FVoci := TList<TProdotto>.Create();
  FPagina := 1;
  FPagine := 1;
end;

procedure TElenco.Aggiungi(Prodotto: TProdotto);
begin
  FVoci.Add(Prodotto);
end;

procedure TElenco.ImpostaPagine(ATotale, APagina: Int);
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

function TElenco.GetConta: Int;
begin
  Result := FVoci.Count;
end;

function TElenco.Voce(Indice: Int): TProdotto;
begin
  if (Indice < 0) or (Indice >= FVoci.Count) then
    raise Exception.Create('Elenco.Voce: nessuna voce ' + IntToStr(Indice));
  Result := FVoci[Indice];
end;

{ Indirizzo è quello dell'elenco, già con i suoi parametri; qui si aggiunge solo la pagina. }
function TElenco.Paginazione(const Indirizzo: string): string;
var
  Indice: Int;
  Separatore: string;

  function Verso(NumeroPagina: Int): string;
  begin
    Result := Html(Indirizzo + Separatore + 'p=' + IntToStr(NumeroPagina));
  end;

begin
  if Pos('?', Indirizzo) >= 0 then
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
