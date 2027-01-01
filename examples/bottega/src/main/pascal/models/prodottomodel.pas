{ Un prodotto del catalogo, come lo vedono le viste. È anche una riga della tabella prodotti: lo dice
  Mapping, e lo legge e lo scrive l'ORM (prodottodao). Due classi sulla stessa tabella: TProdotto è
  ogni prodotto (l'area riservata, l'API con un token: si scrive), TProdottoInVendita solo ciò che
  il negozio mostra (si legge e basta).
  In quale base sta la tabella lo dice il file del sito (<entity class="TProdotto" db="bottega"/>). }
unit prodottomodel;

interface

uses
  SysUtils, DateUtils, pspbean, pspmapping, categoriamodel;

const
  (* Le proprietà calcolate (in Hibernate: @Formula): la base le calcola a ogni lettura. Le colonne
     della tabella si scrivono {alias}.colonna; :oggi è il giorno, dato una volta per richiesta dal
     DAO (FormulaDate). *)
  { c'è un'offerta in vigore oggi }
  IN_OFFERTA_OGGI = '{alias}.prezzo_offerta is not null and :oggi between {alias}.offerta_dal and {alias}.offerta_al';
  { il prezzo in vigore oggi: quello d'offerta se oggi cade nel periodo dell'offerta }
  PREZZO_ORA = 'case when ' + IN_OFFERTA_OGGI + ' then {alias}.prezzo_offerta else {alias}.prezzo end';
  PROMOZIONE_ORA = 'case when ' + IN_OFFERTA_OGGI + ' then 1 else 0 end';
  { quanto toglie l'offerta: la differenza dal prezzo di listino, cento volte }
  DISCOUNT_TIMES_HUNDRED = '({alias}.prezzo - {alias}.prezzo_offerta) * 100';
  { lo sconto dell'offerta, in centesimi di prezzo: per mettere in fila le offerte. Tolto il resto,
    la divisione è esatta: il numero è intero su ogni server (MySQL e MariaDB dividono due interi
    coi decimali, e due offerte alla pari cambierebbero ordine) }
  SCONTO_OFFERTA = '(' + DISCOUNT_TIMES_HUNDRED + ' - ' + DISCOUNT_TIMES_HUNDRED + ' % {alias}.prezzo) / {alias}.prezzo';

type
  TProdotto = class(TPspBean)
  private
    FId, FPrezzo, FPrezzoAttuale, FGiacenza, FPesoG, FVenduti, FCategoriaId, FSconto: Int;
    FNome, FDescrizione, FIndirizzo, FColore, FSlug: string;
    FInVendita, FPromozione: Boolean;
    FArrivato, FOfferEnd: TDate;
    FCategoriaLegata: TCategoria;
    function GetInOfferta: Boolean;
    function GetOffertaFinoAl: string;
    function GetIndirizzo: string;
    function GetCategoria: string;
    function GetCategoriaSlug: string;
  public
    procedure Mapping(Into: TPspMapping); override;
    { conservate o calcolate, mai mostrate alle viste né al JSON: servono a cercare e a ordinare }
    property Slug: string read FSlug write FSlug;
    property Arrivato: TDate read FArrivato write FArrivato;
    { l'ultimo giorno dell'offerta; la data zero (anno 0) se non c'è: nella riga è NULL }
    property OfferEnd: TDate read FOfferEnd write FOfferEnd;
    property Promozione: Boolean read FPromozione write FPromozione;
    property Sconto: Int read FSconto write FSconto;
    { l'indirizzo com'è nella riga: vuoto finché il prodotto non ha uno slug (Indirizzo, quello che
      vedono le viste, in quel caso dà prodotto/NUMERO) }
    property IndirizzoScritto: string read FIndirizzo write FIndirizzo;
    { la categoria del prodotto, come oggetto legato: la riempie la lettura (join fetch) }
    property CategoriaLegata: TCategoria read FCategoriaLegata write FCategoriaLegata;
  published
    property Id: Int read FId write FId;
    property Nome: string read FNome write FNome;
    property Descrizione: string read FDescrizione write FDescrizione;
    { prezzo di listino e prezzo in vigore oggi (più basso se c'è un'offerta) }
    property Prezzo: Int read FPrezzo write FPrezzo;
    property PrezzoAttuale: Int read FPrezzoAttuale write FPrezzoAttuale;
    property InOfferta: Boolean read GetInOfferta;
    { l'ultimo giorno dell'offerta come lo mostrano le viste e il JSON, «2026-12-31»; '' se non c'è }
    property OffertaFinoAl: string read GetOffertaFinoAl;
    property Giacenza: Int read FGiacenza write FGiacenza;
    property PesoG: Int read FPesoG write FPesoG;
    { quanti ne sono usciti negli ultimi trenta giorni: solo nell'elenco dei più venduti }
    property Venduti: Int read FVenduti write FVenduti;
    { indirizzo ufficiale della pagina del prodotto, dalla radice: giardino/cesoie-da-potatura;
      finché la riga non ne ha uno, prodotto/NUMERO }
    property Indirizzo: string read GetIndirizzo;
    { nome e slug della categoria: quelli dell'oggetto legato }
    property Categoria: string read GetCategoria;
    property CategoriaSlug: string read GetCategoriaSlug;
    property CategoriaId: Int read FCategoriaId write FCategoriaId;
    { il colore con cui si disegna la foto quando non ce n'è una caricata: #rrggbb }
    property Colore: string read FColore write FColore;
    { fuori vendita il prodotto resta nella base (gli ordini fatti lo nominano) ma il negozio non lo mostra }
    property InVendita: Boolean read FInVendita write FInVendita;
  end;

  { Ciò che il negozio mostra: la stessa tabella, con un filtro fisso (in Hibernate: @Where). Un
    prodotto fuori vendita per questa classe non c'è: né per numero, né negli elenchi, né nei conti. }
  TProdottoInVendita = class(TProdotto)
  public
    procedure Mapping(Into: TPspMapping); override;
  end;

implementation

procedure TProdotto.Mapping(Into: TPspMapping);
begin
  Into.Table('prodotti');
  { poche colonne hanno un nome diverso dalla proprietà }
  Into.Column('OfferEnd', 'offerta_al');
  Into.Column('IndirizzoScritto', 'indirizzo');
  { ciò che un prodotto nuovo non ha ancora resta NULL nella riga, non un testo vuoto }
  Into.EmptyIsNull('IndirizzoScritto');
  Into.EmptyIsNull('Slug');
  { i vincoli della tabella (migrazioni 008 e 019), detti qui per la bozza di --schema: due prodotti
    non hanno lo stesso slug (un prodotto appena nato non ne ha ancora: NULL), e queste quattro
    colonne hanno sempre un valore }
  Into.Unique('Slug');
  Into.NotNull('Nome');
  Into.NotNull('Prezzo');
  Into.NotNull('Giacenza');
  Into.NotNull('InVendita');
  { non è una colonna: la riempie chi conta le vendite }
  Into.Skip('Venduti');
  Into.Formula('PrezzoAttuale', PREZZO_ORA);
  Into.Formula('Promozione', PROMOZIONE_ORA);
  Into.Formula('Sconto', SCONTO_OFFERTA);
  { il legame: la colonna categoria_id porta alla riga della categoria }
  Into.Reference('CategoriaLegata', 'CategoriaId');
  { ed è una chiave esterna: una categoria che ha prodotti la base non la lascia togliere }
  Into.ForeignKey('CategoriaLegata');
end;

procedure TProdottoInVendita.Mapping(Into: TPspMapping);
begin
  inherited Mapping(Into);
  Into.Where('InVendita = true');
  { il negozio legge e basta: a scrivere un prodotto è l'area, con TProdotto. Di una classe di sola
    lettura la sessione non tiene la copia dei valori: le pagine del negozio non la pagano }
  Into.ReadOnly();
end;

function TProdotto.GetInOfferta: Boolean;
begin
  Result := FPrezzoAttuale < FPrezzo;
end;

function TProdotto.GetOffertaFinoAl: string;
begin
  Result := '';
  if FOfferEnd.Year > 0 then
    Result := FOfferEnd.ToString();
end;

function TProdotto.GetIndirizzo: string;
begin
  Result := FIndirizzo;
  if Result = '' then
    Result := 'prodotto/' + IntToStr(FId);
end;

function TProdotto.GetCategoria: string;
begin
  Result := '';
  if FCategoriaLegata <> nil then
    Result := FCategoriaLegata.Nome;
end;

function TProdotto.GetCategoriaSlug: string;
begin
  Result := '';
  if FCategoriaLegata <> nil then
    Result := FCategoriaLegata.Slug;
end;

end.
