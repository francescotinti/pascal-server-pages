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
    function Voce(I: Integer): TProdotto;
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
    procedure Raccogli(ConVenduti: Boolean);
    procedure ContaPagine(ATotale, APagina: Integer);
  public
    constructor Create; override;
    destructor Destroy; override;
    procedure Aggiungi(P: TProdotto);
    procedure CaricaArrivi(Quanti: Integer);
    procedure CaricaOfferte(Quanti: Integer);
    procedure CaricaPiuVenduti(Categoria, Quanti: Integer);
    { AOrdine è una delle parole ammesse (novita, prezzo, prezzo-giu, nome): ogni altra vale novita. }
    procedure CaricaCategoria(Categoria: Integer; var AOrdine: string; APagina: Integer);
  published
    function Voce(I: Integer): TProdotto;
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

procedure TElenco.Aggiungi(P: TProdotto);
begin
  FVoci.Add(P);
end;

procedure TElenco.ContaPagine(ATotale, APagina: Integer);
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

function TElenco.Voce(I: Integer): TProdotto;
begin
  if (I < 0) or (I >= FVoci.Count) then
    raise Exception.CreateFmt('Elenco.Voce: nessuna voce %d', [I]);
  Result := TProdotto(FVoci[I]);
end;

{ Indirizzo è quello dell'elenco, già con i suoi parametri; qui si aggiunge solo la pagina. }
function TElenco.Paginazione(const Indirizzo: string): string;
var
  I: Integer;
  Con: string;

  function Verso(P: Integer): string;
  begin
    Result := Html(Indirizzo + Con + 'p=' + IntToStr(P));
  end;

begin
  if Pos('?', Indirizzo) > 0 then
    Con := '&'
  else
    Con := '?';
  Result := '<nav class="pagine" aria-label="Pagine">';
  if FPagina > 1 then
    Result := Result + '<a class="bottone" rel="prev" href="' + Verso(FPagina - 1) + '">← Indietro</a> '
  else
    Result := Result + '<span class="bottone spento">← Indietro</span> ';
  for I := 1 to FPagine do
    if I = FPagina then
      Result := Result + '<a class="qui" aria-current="page" href="' + Verso(I) + '">' + IntToStr(I) + '</a> '
    else
      Result := Result + '<a href="' + Verso(I) + '">' + IntToStr(I) + '</a> ';
  if FPagina < FPagine then
    Result := Result + '<a class="bottone" rel="next" href="' + Verso(FPagina + 1) + '">Avanti →</a>'
  else
    Result := Result + '<span class="bottone spento">Avanti →</span>';
  Result := Result + ' <span class="nota">Pagina ' + IntToStr(FPagina) + ' di ' + IntToStr(FPagine) + '</span></nav>';
end;

procedure TElenco.Raccogli(ConVenduti: Boolean);
begin
  while not Db.EOF do
  begin
    Aggiungi(LeggiProdotto(Db, ConVenduti));
    Db.Next;
  end;
end;

procedure TElenco.CaricaArrivi(Quanti: Integer);
begin
  Db.Prepare(BASE, SELEZIONE + DA_PRODOTTI + 'order by p.arrivato desc, p.id desc limit :n');
  Db.Param('oggi', Oggi);
  Db.Param('n', Quanti);
  Raccogli(False);
end;

procedure TElenco.CaricaOfferte(Quanti: Integer);
begin
  Db.Prepare(BASE, SELEZIONE + DA_PRODOTTI +
    'where p.prezzo_offerta is not null and :oggi2 between p.offerta_dal and p.offerta_al ' +
    'order by (p.prezzo - p.prezzo_offerta) * 100 / p.prezzo desc, p.id limit :n');
  Db.Param('oggi', Oggi);
  Db.Param('oggi2', Oggi);
  Db.Param('n', Quanti);
  Raccogli(False);
end;

{ I più venduti della categoria negli ultimi trenta giorni. }
procedure TElenco.CaricaPiuVenduti(Categoria, Quanti: Integer);
begin
  Db.Prepare(BASE, SELEZIONE + ', sum(r.quanti) as venduti ' +
    'from ordini_righe r join ordini o on o.id = r.ordine_id join prodotti p on p.id = r.prodotto_id ' +
    'join categorie c on c.id = p.categoria_id ' +
    'where p.categoria_id = :c and o.creato >= :da group by p.id order by venduti desc, p.id limit :n');
  Db.Param('oggi', Oggi);
  Db.Param('c', Categoria);
  Db.Param('da', FormatDateTime('yyyy-mm-dd', Now - 30));
  Db.Param('n', Quanti);
  Raccogli(True);
end;

procedure TElenco.CaricaCategoria(Categoria: Integer; var AOrdine: string; APagina: Integer);
var
  Come: string;
begin
  { l'ordinamento non può essere un parametro: si sceglie fra testi scritti qui }
  if AOrdine = 'prezzo' then
    Come := 'ora, p.id'
  else if AOrdine = 'prezzo-giu' then
    Come := 'ora desc, p.id'
  else if AOrdine = 'nome' then
    Come := 'p.nome'
  else
  begin
    AOrdine := 'novita';
    Come := 'p.arrivato desc, p.id desc';
  end;
  Db.Prepare(BASE, 'select count(*) as n from prodotti where categoria_id = :c');
  Db.Param('c', Categoria);
  ContaPagine(Db.FieldInt('n'), APagina);
  Db.Prepare(BASE, SELEZIONE + DA_PRODOTTI + 'where p.categoria_id = :c order by ' + Come + ' limit :n offset :da');
  Db.Param('oggi', Oggi);
  Db.Param('c', Categoria);
  Db.Param('n', PER_PAGINA);
  Db.Param('da', (FPagina - 1) * PER_PAGINA);
  Raccogli(False);
end;

end.
