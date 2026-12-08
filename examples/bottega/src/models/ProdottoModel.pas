unit ProdottoModel;

{ Un prodotto del catalogo, come lo vedono le viste. }

{$mode objfpc}{$H+}

interface

uses
  SysUtils, pspbean, pspdb;

const
  { prezzo in vigore oggi: quello d'offerta se oggi cade nel periodo dell'offerta (parametro :oggi) }
  PREZZO_ORA = 'case when p.prezzo_offerta is not null and :oggi between p.offerta_dal and p.offerta_al then p.prezzo_offerta else p.prezzo end';
  { le colonne che LeggiProdotto si aspetta, e da dove vengono }
  SELEZIONE = 'select p.id, p.nome, p.descrizione, p.prezzo, p.peso_g, p.giacenza, p.indirizzo, p.offerta_al, ' +
    'c.nome as cat, c.slug as catslug, ' + PREZZO_ORA + ' as ora ';
  DA_PRODOTTI = 'from prodotti p join categorie c on c.id = p.categoria_id ';

type
  TProdotto = class(TPspBean)
  private
    FId, FPrezzo, FOra, FGiacenza, FPesoG, FVenduti: Integer;
    FNome, FDescrizione, FIndirizzo, FCategoria, FCategoriaSlug, FOffertaFinoAl: string;
    function GetInOfferta: Boolean;
  published
    property Id: Integer read FId;
    property Nome: string read FNome;
    property Descrizione: string read FDescrizione;
    { prezzo di listino e prezzo in vigore oggi (più basso se c'è un'offerta) }
    property Prezzo: Integer read FPrezzo;
    property Ora: Integer read FOra;
    property InOfferta: Boolean read GetInOfferta;
    property OffertaFinoAl: string read FOffertaFinoAl;
    property Giacenza: Integer read FGiacenza;
    property PesoG: Integer read FPesoG;
    property Venduti: Integer read FVenduti;
    { indirizzo ufficiale della pagina del prodotto, dalla radice: giardino/cesoie-da-potatura }
    property Indirizzo: string read FIndirizzo;
    property Categoria: string read FCategoria;
    property CategoriaSlug: string read FCategoriaSlug;
  end;

{ La riga corrente di una select fatta con SELEZIONE (ConVenduti: c'è anche la colonna venduti). }
function LeggiProdotto(Db: TPspDbSession; ConVenduti: Boolean = False): TProdotto;
{ Il prodotto col numero Id, oppure con quello slug (e, se data, in quella categoria); nil se non
  c'è. L'oggetto è di chi chiama. }
function TrovaProdotto(Db: TPspDbSession; Id: Integer; const Slug, CategoriaSlug: string): TProdotto;

implementation

uses
  ModelBase;

function TProdotto.GetInOfferta: Boolean;
begin
  Result := FOra < FPrezzo;
end;

function LeggiProdotto(Db: TPspDbSession; ConVenduti: Boolean = False): TProdotto;
begin
  Result := TProdotto.Create;
  Result.FId := Db.FieldInt('id');
  Result.FNome := Db.Field('nome');
  Result.FDescrizione := Db.Field('descrizione');
  Result.FPrezzo := Db.FieldInt('prezzo');
  Result.FOra := Db.FieldInt('ora');
  Result.FGiacenza := Db.FieldInt('giacenza');
  Result.FPesoG := Db.FieldInt('peso_g');
  Result.FIndirizzo := Db.Field('indirizzo');
  if Result.FIndirizzo = '' then
    Result.FIndirizzo := 'prodotto/' + IntToStr(Result.FId);
  Result.FOffertaFinoAl := Db.Field('offerta_al');
  Result.FCategoria := Db.Field('cat');
  Result.FCategoriaSlug := Db.Field('catslug');
  if ConVenduti then
    Result.FVenduti := Db.FieldInt('venduti');
end;

function TrovaProdotto(Db: TPspDbSession; Id: Integer; const Slug, CategoriaSlug: string): TProdotto;
begin
  Result := nil;
  if Slug = '' then
  begin
    Db.Prepare(BASE, SELEZIONE + DA_PRODOTTI + 'where p.id = :id');
    Db.Param('id', Id);
  end
  else if CategoriaSlug = '' then
  begin
    Db.Prepare(BASE, SELEZIONE + DA_PRODOTTI + 'where p.slug = :s');
    Db.Param('s', Slug);
  end
  else
  begin
    Db.Prepare(BASE, SELEZIONE + DA_PRODOTTI + 'where p.slug = :s and c.slug = :c');
    Db.Param('s', Slug);
    Db.Param('c', CategoriaSlug);
  end;
  Db.Param('oggi', Oggi);
  if not Db.EOF then
    Result := LeggiProdotto(Db);
end;

end.
