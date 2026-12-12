{ Ciò che fanno tutti i controller dell'officina: avere i DAO a portata di mano, preparare la
  testata di ogni vista, leggere un numero dalla richiesta, mettere un prodotto nel carrello. }
unit basecontroller;

interface

uses
  SysUtils, pspbean, sitomodel, categoriadao, prodottodao, carrellodao, spedizionedao, ordinedao, fotodao, registrodao;

type
  { Ciò che fanno tutti: DAO, titolo e vista, errori della base. }
  TOfficinaController = class(TPspController)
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
    function Intero(const Nome: string; Predefinito: Int): Int;
    { Mette nel carrello al più la giacenza; restituisce un avviso da mostrare, o ''. }
    function Metti(Id, Quanti: Int; Somma: Boolean): string;
    { Una foto caricata dall'amministrazione: il file della foto che il prodotto mostra in quella
      posizione (da 1), in una delle misure (mini, media, grande); '' se non c'è. }
    function FotoCaricata(ProdottoId, Posizione: Int; const Taglia: string): string;
    { Riscrive le tre misure di una foto dal suo originale: falso se l'originale manca o non si
      legge, e allora le misure di prima restano. }
    function RifaiFoto(FotoId: Int): Boolean;
    { Toglie una foto: le misure, l'originale e la riga. }
    procedure TogliFoto(FotoId: Int);
    { Un argomento di un'azione che non ha la forma del suo tipo (/admin/categorie/abc, ?foto=x):
      per il visitatore è un indirizzo che non c'è, con la pagina del sito. }
    procedure BadRequest(const Detail: string); override;
  public
    function OnError(E: Exception): Boolean; override;
  end;

implementation

uses
  pspscript, pspsqlite, pspdb, pspdao, modelbase, prodottomodel, carrellomodel, utentemodel;

function TOfficinaController.Categorie: TCategoriaDao;
begin
  if FCategorie = nil then
    FCategorie := TCategoriaDao.Create(Db());
  Result := FCategorie;
end;

function TOfficinaController.Prodotti: TProdottoDao;
begin
  if FProdotti = nil then
    FProdotti := TProdottoDao.Create(Db());
  Result := FProdotti;
end;

function TOfficinaController.Carrelli: TCarrelloDao;
begin
  if FCarrelli = nil then
    FCarrelli := TCarrelloDao.Create(Db());
  Result := FCarrelli;
end;

function TOfficinaController.Spedizioni: TSpedizioneDao;
begin
  if FSpedizioni = nil then
    FSpedizioni := TSpedizioneDao.Create(Db());
  Result := FSpedizioni;
end;

function TOfficinaController.Ordini: TOrdineDao;
begin
  if FOrdini = nil then
    FOrdini := TOrdineDao.Create(Db());
  Result := FOrdini;
end;

function TOfficinaController.Fotografie: TFotoDao;
begin
  if FFotografie = nil then
    FFotografie := TFotoDao.Create(Db());
  Result := FFotografie;
end;

function TOfficinaController.Registro: TRegistroDao;
begin
  if FRegistro = nil then
    FRegistro := TRegistroDao.Create(Db());
  Result := FRegistro;
end;

procedure TOfficinaController.Registra(const Azione, Oggetto, Dettaglio: string);
var
  Chi: TUtente;
begin
  Chi := TUtente(Bean('Utente'));
  Registro().Scrivi(Chi.Id, Chi.Nome, Azione, Oggetto, Dettaglio, ServerVariable('REMOTE_ADDR'));
end;

procedure TOfficinaController.RegistraTentativo(const NomeTentato, Azione, Dettaglio: string);
begin
  Registro().Scrivi(0, NomeTentato, Azione, '', Dettaglio, ServerVariable('REMOTE_ADDR'));
end;

function TOfficinaController.Sito: TSito;
begin
  Result := TSito(Bean('Sito'));
end;

function TOfficinaController.TestoCarrello: string;
begin
  Result := SessionText('carrello');
end;

{ Il resto della testata (categorie, pezzi nel carrello, avviso) lo mette TTestataInterceptor,
  per ogni vista: anche per quella d'errore. }
procedure TOfficinaController.Mostra(const Titolo, Vista: string);
begin
  Sito().Titolo := Titolo;
  View(Vista);
end;

{ Un errore della base di dati, in qualunque controller: una pagina garbata e 503, invece
  dell'errore 500 del server. Il dettaglio va nel registro, non al visitatore. In sviluppo
  (--dev) no: chi sta scrivendo un DAO deve vedere l'errore della sua query nel browser. }
function TOfficinaController.OnError(E: Exception): Boolean;
begin
  Result := (not DevMode()) and ((E is EPspDataError) or (E is EPspDbError) or (E is ESqlite));
  if not Result then
    Exit;
  WriteLn(StdErr, Self.ClassName + ': ' + E.Message);
  Status(503, 'Service Unavailable');
  Mostra('Riprova fra poco', 'errore');
end;

procedure TOfficinaController.BadRequest(const Detail: string);
begin
  NonTrovata();
end;

procedure TOfficinaController.NonTrovata;
begin
  NotFound();
  Mostra('Pagina non trovata', '404');
end;

function TOfficinaController.Intero(const Nome: string; Predefinito: Int): Int;
var
  Valore: string;
begin
  Valore := Form(Nome);
  if Valore = '' then
    Valore := QueryString(Nome);
  if Length(Valore) > 9 then
    Result := Predefinito
  else
    Result := Numero(Valore, Predefinito);
end;

function TOfficinaController.FotoCaricata(ProdottoId, Posizione: Int; const Taglia: string): string;
var
  FotoId: Int;
begin
  Result := '';
  FotoId := Fotografie().AllaPosizione(ProdottoId, Posizione);
  if FotoId = 0 then
    Exit;
  Result := NomeFoto(FotoId, TagliaFoto(Taglia));
  if not UploadExists(Result) then
    Result := '';
end;

function TOfficinaController.RifaiFoto(FotoId: Int): Boolean;
const
  PROVA = 'prova-foto.jpg';
var
  Originale, Nome: string;
  Indice: Int;
begin
  Originale := Fotografie().Originale(FotoId);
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

procedure TOfficinaController.TogliFoto(FotoId: Int);
var
  Originale: string;
  Indice: Int;
begin
  Originale := Fotografie().Originale(FotoId);
  for Indice := 0 to High(TAGLIE_FOTO) do
    DeleteUpload(NomeFoto(FotoId, TAGLIE_FOTO[Indice]));
  if Originale <> '' then
    DeleteUpload(Originale);
  Fotografie().Togli(FotoId);
end;

function TOfficinaController.Metti(Id, Quanti: Int; Somma: Boolean): string;
var
  Prodotto: TProdotto;
  Testo: string;
begin
  Result := '';
  Prodotto := Prodotti().Trova(Id, '', '');
  if Prodotto = nil then
    Exit('Quel prodotto non è più in catalogo.');
  Testo := TestoCarrello();
  if Somma then
    Quanti := Quanti + CarrelloQuanti(Testo, Id);
  if Quanti > Prodotto.Giacenza then
  begin
    Quanti := Prodotto.Giacenza;
    Result := 'Di «' + Prodotto.Nome + '» ne restano solo ' + IntToStr(Prodotto.Giacenza) + '.';
  end;
  if Quanti < 0 then
    Quanti := 0;
  SetSession('carrello', PspText(CarrelloImposta(Testo, Id, Quanti)));
end;

end.
