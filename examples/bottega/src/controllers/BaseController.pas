unit BaseController;

{ Ciò che fanno tutti i controller della bottega: avere i DAO a portata di mano, preparare la
  testata di ogni vista, leggere un numero dalla richiesta, mettere un prodotto nel carrello. }

{$mode objfpc}{$H+}

interface

uses
  SysUtils, pspbean, SitoModel, CategoriaDao, ProdottoDao, CarrelloDao, SpedizioneDao, OrdineDao, FotoDao, RegistroDao;

type
  { Ciò che fanno tutti: DAO, titolo e vista, errori della base. }
  TBottegaController = class(TPspController)
  private
    FCategorie: TCategoriaDao;
    FProdotti: TProdottoDao;
    FCarrelli: TCarrelloDao;
    FSpedizioni: TSpedizioneDao;
    FOrdini: TOrdineDao;
    FFotografie: TFotoDao;
    FRegistro: TRegistroDao;
  protected
    { I DAO, creati al primo uso sulla base di dati di questa richiesta. }
    function Categorie: TCategoriaDao;
    function Prodotti: TProdottoDao;
    function Carrelli: TCarrelloDao;
    function Spedizioni: TSpedizioneDao;
    function Ordini: TOrdineDao;
    function Fotografie: TFotoDao;
    function Registro: TRegistroDao;
    { Una riga nel registro dell'area riservata, a nome di chi è entrato: Azione è gruppo.fatto
      (prodotto.creato), Oggetto ciò su cui (il nome del prodotto), Dettaglio il resto. Mai una
      parola d'ordine. RegistraTentativo è per quando nessuno è entrato: il nome è quello provato. }
    procedure Registra(const Azione, Oggetto, Dettaglio: string);
    procedure RegistraTentativo(const NomeTentato, Azione, Dettaglio: string);
    function Sito: TSito;
    function TestoCarrello: string;
    procedure Mostra(const Titolo, Vista: string);
    procedure NonTrovata;
    function Intero(const Nome: string; Predefinito: Integer): Integer;
    { Mette nel carrello al più la giacenza; restituisce un avviso da mostrare, o ''. }
    function Metti(Id, Quanti: Integer; Somma: Boolean): string;
    { Una foto caricata dall'amministrazione: il file della foto che il prodotto mostra in quella
      posizione (da 1), in una delle misure (mini, media, grande); '' se non c'è. }
    function FotoCaricata(ProdottoId, Posizione: Integer; const Taglia: string): string;
    { Riscrive le tre misure di una foto dal suo originale: falso se l'originale manca o non si
      legge, e allora le misure di prima restano. }
    function RifaiFoto(FotoId: Integer): Boolean;
    { Toglie una foto: le misure, l'originale e la riga. }
    procedure TogliFoto(FotoId: Integer);
  public
    destructor Destroy; override;
    function OnError(E: Exception): Boolean; override;
  end;

implementation

uses
  Variants, db, pspdao, ModelBase, ProdottoModel, CarrelloModel, UtenteModel;

destructor TBottegaController.Destroy;
begin
  FCategorie.Free;
  FProdotti.Free;
  FCarrelli.Free;
  FSpedizioni.Free;
  FOrdini.Free;
  FFotografie.Free;
  FRegistro.Free;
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

function TBottegaController.Fotografie: TFotoDao;
begin
  if FFotografie = nil then
    FFotografie := TFotoDao.Create(Db);
  Result := FFotografie;
end;

function TBottegaController.Registro: TRegistroDao;
begin
  if FRegistro = nil then
    FRegistro := TRegistroDao.Create(Db);
  Result := FRegistro;
end;

procedure TBottegaController.Registra(const Azione, Oggetto, Dettaglio: string);
var
  Chi: TUtente;
begin
  Chi := TUtente(Bean('Utente'));
  Registro.Scrivi(Chi.Id, Chi.Nome, Azione, Oggetto, Dettaglio, ServerVariable('REMOTE_ADDR'));
end;

procedure TBottegaController.RegistraTentativo(const NomeTentato, Azione, Dettaglio: string);
begin
  Registro.Scrivi(0, NomeTentato, Azione, '', Dettaglio, ServerVariable('REMOTE_ADDR'));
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

function TBottegaController.FotoCaricata(ProdottoId, Posizione: Integer; const Taglia: string): string;
var
  FotoId: Integer;
begin
  Result := '';
  FotoId := Fotografie.AllaPosizione(ProdottoId, Posizione);
  if FotoId = 0 then
    Exit;
  Result := NomeFoto(FotoId, TagliaFoto(Taglia));
  if not UploadExists(Result) then
    Result := '';
end;

function TBottegaController.RifaiFoto(FotoId: Integer): Boolean;
const
  PROVA = 'prova-foto.jpg';
var
  Originale, Nome: string;
  Indice: Integer;
begin
  Originale := Fotografie.Originale(FotoId);
  if (Originale = '') or not UploadExists(Originale) then
    Exit(False);
  { prima una prova: se l'originale non si legge, le misure di prima restano dove sono }
  DeleteUpload(PROVA);
  Result := ResizeUpload(Originale, PROVA, LATI_FOTO[0], LATI_FOTO[0]);
  DeleteUpload(PROVA);
  if not Result then
    Exit;
  for Indice := 0 to High(TAGLIE_FOTO) do
  begin
    Nome := NomeFoto(FotoId, TAGLIE_FOTO[Indice]);
    DeleteUpload(Nome);
    if QUADRATE_FOTO[Indice] then
      Result := ResizeUploadCropped(Originale, Nome, LATI_FOTO[Indice], LATI_FOTO[Indice]) and Result
    else
      Result := ResizeUpload(Originale, Nome, LATI_FOTO[Indice], LATI_FOTO[Indice]) and Result;
  end;
end;

procedure TBottegaController.TogliFoto(FotoId: Integer);
var
  Originale: string;
  Indice: Integer;
begin
  Originale := Fotografie.Originale(FotoId);
  for Indice := 0 to High(TAGLIE_FOTO) do
    DeleteUpload(NomeFoto(FotoId, TAGLIE_FOTO[Indice]));
  if Originale <> '' then
    DeleteUpload(Originale);
  Fotografie.Togli(FotoId);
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
