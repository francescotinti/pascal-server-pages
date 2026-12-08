unit BaseController;

{ Ciò che fanno tutti i controller della bottega: avere i DAO a portata di mano, preparare la
  testata di ogni vista, leggere un numero dalla richiesta, mettere un prodotto nel carrello. }

{$mode objfpc}{$H+}

interface

uses
  SysUtils, pspbean, SitoModel, CategoriaDao, ProdottoDao, CarrelloDao, SpedizioneDao, OrdineDao;

type
  { Ciò che fanno tutti: DAO, titolo e vista, errori della base. }
  TBottegaController = class(TPspController)
  private
    FCategorie: TCategoriaDao;
    FProdotti: TProdottoDao;
    FCarrelli: TCarrelloDao;
    FSpedizioni: TSpedizioneDao;
    FOrdini: TOrdineDao;
  protected
    { I DAO, creati al primo uso sulla base di dati di questa richiesta. }
    function Categorie: TCategoriaDao;
    function Prodotti: TProdottoDao;
    function Carrelli: TCarrelloDao;
    function Spedizioni: TSpedizioneDao;
    function Ordini: TOrdineDao;
    function Sito: TSito;
    function TestoCarrello: string;
    procedure Mostra(const Titolo, Vista: string);
    procedure NonTrovata;
    function Intero(const Nome: string; Predefinito: Integer): Integer;
    { Mette nel carrello al più la giacenza; restituisce un avviso da mostrare, o ''. }
    function Metti(Id, Quanti: Integer; Somma: Boolean): string;
    { La foto caricata dall'amministrazione per quel prodotto, in una delle sue misure (mini,
      media, grande): il nome del file ('' se non c'è, e allora vale quella disegnata), e
      toglierla, in tutte le misure e con l'originale. }
    function FotoCaricata(Id: Integer; const Taglia: string): string;
    function TogliFoto(Id: Integer): Boolean;
    { L'originale tenuto per quel prodotto ('' se non c'è), e le tre misure rifatte da lì: falso
      se l'originale manca o non si legge, e allora le misure di prima restano. }
    function OriginaleFoto(Id: Integer): string;
    function RifaiFoto(Id: Integer): Boolean;
  public
    destructor Destroy; override;
    function OnError(E: Exception): Boolean; override;
  end;

implementation

uses
  Variants, db, pspdao, ModelBase, ProdottoModel, CarrelloModel;

destructor TBottegaController.Destroy;
begin
  FCategorie.Free;
  FProdotti.Free;
  FCarrelli.Free;
  FSpedizioni.Free;
  FOrdini.Free;
  inherited;
end;

function TBottegaController.Categorie: TCategoriaDao;
begin
  if FCategorie = nil then
    FCategorie := TCategoriaDao.Create(Db);
  Result := FCategorie;
end;

function TBottegaController.Prodotti: TProdottoDao;
begin
  if FProdotti = nil then
    FProdotti := TProdottoDao.Create(Db);
  Result := FProdotti;
end;

function TBottegaController.Carrelli: TCarrelloDao;
begin
  if FCarrelli = nil then
    FCarrelli := TCarrelloDao.Create(Db);
  Result := FCarrelli;
end;

function TBottegaController.Spedizioni: TSpedizioneDao;
begin
  if FSpedizioni = nil then
    FSpedizioni := TSpedizioneDao.Create(Db);
  Result := FSpedizioni;
end;

function TBottegaController.Ordini: TOrdineDao;
begin
  if FOrdini = nil then
    FOrdini := TOrdineDao.Create(Db);
  Result := FOrdini;
end;

function TBottegaController.Sito: TSito;
begin
  Result := TSito(Bean('Sito'));
end;

function TBottegaController.TestoCarrello: string;
begin
  Result := VarToStr(GetSession('carrello'));
end;

{ Il resto della testata (categorie, pezzi nel carrello, avviso) lo mette TTestataInterceptor,
  per ogni vista: anche per quella d'errore. }
procedure TBottegaController.Mostra(const Titolo, Vista: string);
begin
  Sito.Titolo := Titolo;
  View(Vista);
end;

{ Un errore della base di dati, in qualunque controller: una pagina garbata e 503, invece
  dell'errore 500 del server. Il dettaglio va nel registro, non al visitatore. In sviluppo
  (--dev) no: chi sta scrivendo un DAO deve vedere l'errore della sua query nel browser. }
function TBottegaController.OnError(E: Exception): Boolean;
begin
  Result := (not DevMode) and ((E is EPspDataError) or (E is EDatabaseError));
  if not Result then
    Exit;
  WriteLn(StdErr, ClassName, ': ', E.Message);
  Status(503, 'Service Unavailable');
  Mostra('Riprova fra poco', 'errore');
end;

procedure TBottegaController.NonTrovata;
begin
  NotFound;
  Mostra('Pagina non trovata', '404');
end;

function TBottegaController.Intero(const Nome: string; Predefinito: Integer): Integer;
var
  Valore: string;
begin
  Valore := Form(Nome);
  if Valore = '' then
    Valore := QueryString(Nome);
  if Length(Valore) > 9 then
    Result := Predefinito
  else
    Result := StrToIntDef(Valore, Predefinito);
end;

function TBottegaController.FotoCaricata(Id: Integer; const Taglia: string): string;
begin
  Result := NomeFoto(Id, TagliaFoto(Taglia));
  if not UploadExists(Result) then
    Result := '';
end;

function TBottegaController.OriginaleFoto(Id: Integer): string;
var
  Indice: Integer;
begin
  Result := '';
  for Indice := 0 to High(ESTENSIONI_FOTO) do
    if UploadExists(NomeOriginale(Id, ESTENSIONI_FOTO[Indice])) then
      Result := NomeOriginale(Id, ESTENSIONI_FOTO[Indice]);
end;

function TBottegaController.RifaiFoto(Id: Integer): Boolean;
const
  PROVA = 'prova-foto.jpg';
var
  Originale, Nome: string;
  Indice: Integer;
begin
  Originale := OriginaleFoto(Id);
  if Originale = '' then
    Exit(False);
  { prima una prova: se l'originale non si legge, le misure di prima restano dove sono }
  DeleteUpload(PROVA);
  Result := ResizeUpload(Originale, PROVA, LATI_FOTO[0], LATI_FOTO[0]);
  DeleteUpload(PROVA);
  if not Result then
    Exit;
  for Indice := 0 to High(TAGLIE_FOTO) do
  begin
    Nome := NomeFoto(Id, TAGLIE_FOTO[Indice]);
    DeleteUpload(Nome);
    if QUADRATE_FOTO[Indice] then
      Result := ResizeUploadCropped(Originale, Nome, LATI_FOTO[Indice], LATI_FOTO[Indice]) and Result
    else
      Result := ResizeUpload(Originale, Nome, LATI_FOTO[Indice], LATI_FOTO[Indice]) and Result;
  end;
end;

function TBottegaController.TogliFoto(Id: Integer): Boolean;
var
  Indice: Integer;
begin
  Result := False;
  for Indice := 0 to High(TAGLIE_FOTO) do
    Result := DeleteUpload(NomeFoto(Id, TAGLIE_FOTO[Indice])) or Result;
  for Indice := 0 to High(ESTENSIONI_FOTO) do
    Result := DeleteUpload(NomeOriginale(Id, ESTENSIONI_FOTO[Indice])) or Result;
end;

function TBottegaController.Metti(Id, Quanti: Integer; Somma: Boolean): string;
var
  Prodotto: TProdotto;
  Testo: string;
begin
  Result := '';
  Prodotto := Prodotti.Trova(Id, '', '');
  if Prodotto = nil then
    Exit('Quel prodotto non è più in catalogo.');
  try
    Testo := TestoCarrello;
    if Somma then
      Inc(Quanti, CarrelloQuanti(Testo, Id));
    if Quanti > Prodotto.Giacenza then
    begin
      Quanti := Prodotto.Giacenza;
      Result := Format('Di «%s» ne restano solo %d.', [Prodotto.Nome, Prodotto.Giacenza]);
    end;
    if Quanti < 0 then
      Quanti := 0;
    SetSession('carrello', CarrelloImposta(Testo, Id, Quanti));
  finally
    Prodotto.Free;
  end;
end;

end.
