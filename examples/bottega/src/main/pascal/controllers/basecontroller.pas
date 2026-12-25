{ Ciò che fanno tutti i controller della bottega: ricevere i DAO dal file del sito (context.xml), preparare la
  testata di ogni vista, leggere un numero dalla richiesta, mettere un prodotto nel carrello. }
unit basecontroller;

interface

uses
  SysUtils, pspbean, sitomodel, categoriadao, prodottodao, carrellodao, spedizionedao, ordinedao, fotodao, registrodao;

type
  { Ciò che fanno tutti: DAO, titolo e vista. }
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
  published
    { I DAO: li dichiara context.xml, uno per richiesta, e li mette qui il motore prima di chiamare
      il controller (l'@Autowired di Spring). Chi deriva da qui li ha tutti. }
    property Categorie: TCategoriaDao read FCategorie write FCategorie;
    property Prodotti: TProdottoDao read FProdotti write FProdotti;
    property Carrelli: TCarrelloDao read FCarrelli write FCarrelli;
    property Spedizioni: TSpedizioneDao read FSpedizioni write FSpedizioni;
    property Ordini: TOrdineDao read FOrdini write FOrdini;
    property Fotografie: TFotoDao read FFotografie write FFotografie;
    property Registro: TRegistroDao read FRegistro write FRegistro;
  end;

implementation

uses
  pspscript, basedb.sqlite, pspdb, pspdao, modelbase, prodottomodel, carrellomodel, utentemodel;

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
  Result := SessionText('carrello');
end;

{ Il resto della testata (categorie, pezzi nel carrello, avviso) lo mette TTestataInterceptor,
  per ogni vista: anche per quella d'errore. }
procedure TBottegaController.Mostra(const Titolo, Vista: string);
begin
  Sito().Titolo := Titolo;
  View(Vista);
end;

{ Gli errori della base di dati non si gestiscono qui: li prende TGestoreErrori, per tutti. }

procedure TBottegaController.BadRequest(const Detail: string);
begin
  NonTrovata();
end;

procedure TBottegaController.NonTrovata;
begin
  NotFound();
  Mostra('Pagina non trovata', '404');
end;

function TBottegaController.Intero(const Nome: string; Predefinito: Int): Int;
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

function TBottegaController.FotoCaricata(ProdottoId, Posizione: Int; const Taglia: string): string;
var
  FotoId: Int;
begin
  Result := '';
  FotoId := Fotografie.AllaPosizione(ProdottoId, Posizione);
  if FotoId = 0 then
    Exit;
  Result := NomeFoto(FotoId, TagliaFoto(Taglia));
  if not UploadExists(Result) then
    Result := '';
end;

function TBottegaController.RifaiFoto(FotoId: Int): Boolean;
var
  Originale, Nome, Prova: string;
  Indice: Int;
begin
  Originale := Fotografie.Originale(FotoId);
  if (Originale = '') or not UploadExists(Originale) then
    Exit(False);
  { prima una prova: se l'originale non si legge, le misure di prima restano dove sono. Il nome è
    di questa richiesta sola: con un nome fisso due foto rifatte nello stesso istante si
    cancellavano la prova a vicenda, e una era rifiutata come «non si legge» }
  Prova := 'prova-foto-' + Copy(RandomToken(), 0, 16) + '.jpg';
  Result := ResizeUpload(Originale, Prova, LATI_FOTO[0], LATI_FOTO[0]);
  DeleteUpload(Prova);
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

procedure TBottegaController.TogliFoto(FotoId: Int);
var
  Originale: string;
  Indice: Int;
begin
  Originale := Fotografie.Originale(FotoId);
  for Indice := 0 to High(TAGLIE_FOTO) do
    DeleteUpload(NomeFoto(FotoId, TAGLIE_FOTO[Indice]));
  if Originale <> '' then
    DeleteUpload(Originale);
  Fotografie.Togli(FotoId);
end;

function TBottegaController.Metti(Id, Quanti: Int; Somma: Boolean): string;
var
  Prodotto: TProdotto;
  Testo: string;
begin
  Result := '';
  Prodotto := Prodotti.Trova(Id, '', '');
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
