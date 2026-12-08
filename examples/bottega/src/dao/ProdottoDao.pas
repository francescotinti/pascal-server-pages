unit ProdottoDao;

{ I prodotti: uno solo, oppure elenchi (arrivi, offerte, più venduti, una categoria a pagine). }

{$mode objfpc}{$H+}

interface

uses
  SysUtils, BaseDao, ProdottoModel, ElencoModel, SchedaModel;

const
  { prezzo in vigore oggi: quello d'offerta se oggi cade nel periodo dell'offerta (parametro :oggi) }
  PREZZO_ORA = 'case when p.prezzo_offerta is not null and :oggi between p.offerta_dal and p.offerta_al then p.prezzo_offerta else p.prezzo end';

type
  TProdottoDao = class(TBaseDao)
  private
    { La riga corrente di una select fatta con SELEZIONE. }
    function Leggi(ConVenduti: Boolean): TProdotto;
    procedure Raccogli(Elenco: TElenco; ConVenduti: Boolean);
  public
    { Il prodotto col numero Id, oppure con quello slug (e, se data, in quella categoria); nil se
      non c'è. L'oggetto è di chi chiama. }
    function Trova(Id: Integer; const Slug, CategoriaSlug: string): TProdotto;
    procedure Arrivi(Elenco: TElenco; Quanti: Integer);
    procedure Offerte(Elenco: TElenco; Quanti: Integer);
    { I più venduti della categoria negli ultimi trenta giorni. }
    procedure PiuVenduti(Categoria: Integer; Elenco: TElenco; Quanti: Integer);
    { Una pagina dei prodotti della categoria. Ordine è una delle parole ammesse (novita, prezzo,
      prezzo-giu, nome): ogni altra diventa novita. }
    procedure DiCategoria(Categoria: Integer; var Ordine: string; Pagina: Integer; Elenco: TElenco);
    procedure Caratteristiche(Scheda: TScheda);
    { Nome e colore, per disegnare la foto. Falso se il prodotto non c'è. }
    function PerFoto(Id: Integer; out Nome, Colore: string): Boolean;
    { Il listino: tutti i prodotti, ordinati per una delle colonne nome, categoria, prezzo,
      giacenza (ogni altra parola diventa nome). }
    function Quanti: Integer;
    { L'id più alto: per scorrere tutti i prodotti. }
    function UltimoId: Integer;
    { Per l'amministrazione. L'indirizzo ufficiale del prodotto non cambia col nome. }
    function Aggiorna(Id: Integer; const Nome, Descrizione: string; Prezzo, Giacenza: Integer): Boolean;
    procedure Listino(const Colonna: string; Discendente: Boolean; Salta, Righe: Integer; Elenco: TElenco);
  end;

implementation

uses
  ModelBase;

const
  SELEZIONE = 'select p.id, p.nome, p.descrizione, p.prezzo, p.peso_g, p.giacenza, p.indirizzo, p.offerta_al as offerta_fino_al, ' +
    'c.nome as categoria, c.slug as categoria_slug, ' + PREZZO_ORA + ' as prezzo_attuale ';
  DA_PRODOTTI = 'from prodotti p join categorie c on c.id = p.categoria_id ';

{ Le colonne hanno il nome delle proprietà di TProdotto (peso_g → PesoG, prezzo_attuale →
  PrezzoAttuale, venduti quando c'è): le assegna MapRow. }
function TProdottoDao.Leggi(ConVenduti: Boolean): TProdotto;
begin
  Result := TProdotto.Create;
  MapRow(Result);
  if Result.Indirizzo = '' then
    Result.Indirizzo := 'prodotto/' + IntToStr(Result.Id);
end;

procedure TProdottoDao.Raccogli(Elenco: TElenco; ConVenduti: Boolean);
begin
  while not Db.EOF do
  begin
    Elenco.Aggiungi(Leggi(ConVenduti));
    Db.Next;
  end;
end;

function TProdottoDao.Trova(Id: Integer; const Slug, CategoriaSlug: string): TProdotto;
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
    Result := Leggi(False);
end;

procedure TProdottoDao.Arrivi(Elenco: TElenco; Quanti: Integer);
begin
  Db.Prepare(BASE, SELEZIONE + DA_PRODOTTI + 'order by p.arrivato desc, p.id desc limit :n');
  Db.Param('oggi', Oggi);
  Db.Param('n', Quanti);
  Raccogli(Elenco, False);
end;

procedure TProdottoDao.Offerte(Elenco: TElenco; Quanti: Integer);
begin
  Db.Prepare(BASE, SELEZIONE + DA_PRODOTTI +
    'where p.prezzo_offerta is not null and :oggi2 between p.offerta_dal and p.offerta_al ' +
    'order by (p.prezzo - p.prezzo_offerta) * 100 / p.prezzo desc, p.id limit :n');
  Db.Param('oggi', Oggi);
  Db.Param('oggi2', Oggi);
  Db.Param('n', Quanti);
  Raccogli(Elenco, False);
end;

procedure TProdottoDao.PiuVenduti(Categoria: Integer; Elenco: TElenco; Quanti: Integer);
begin
  Db.Prepare(BASE, SELEZIONE + ', sum(r.quanti) as venduti ' +
    'from ordini_righe r join ordini o on o.id = r.ordine_id join prodotti p on p.id = r.prodotto_id ' +
    'join categorie c on c.id = p.categoria_id ' +
    'where p.categoria_id = :c and o.creato >= :da group by p.id order by venduti desc, p.id limit :n');
  Db.Param('oggi', Oggi);
  Db.Param('c', Categoria);
  Db.Param('da', FormatDateTime('yyyy-mm-dd', Now - 30));
  Db.Param('n', Quanti);
  Raccogli(Elenco, True);
end;

procedure TProdottoDao.DiCategoria(Categoria: Integer; var Ordine: string; Pagina: Integer; Elenco: TElenco);
var
  Ordinamento: string;
begin
  { l'ordinamento non può essere un parametro: si sceglie fra testi scritti qui }
  if Ordine = 'prezzo' then
    Ordinamento := 'prezzo_attuale, p.id'
  else if Ordine = 'prezzo-giu' then
    Ordinamento := 'prezzo_attuale desc, p.id'
  else if Ordine = 'nome' then
    Ordinamento := 'p.nome'
  else
  begin
    Ordine := 'novita';
    Ordinamento := 'p.arrivato desc, p.id desc';
  end;
  Db.Prepare(BASE, 'select count(*) as n from prodotti where categoria_id = :c');
  Db.Param('c', Categoria);
  Elenco.ImpostaPagine(Db.FieldInt('n'), Pagina);
  Db.Prepare(BASE, SELEZIONE + DA_PRODOTTI + 'where p.categoria_id = :c order by ' + Ordinamento + ' limit :n offset :da');
  Db.Param('oggi', Oggi);
  Db.Param('c', Categoria);
  Db.Param('n', PER_PAGINA);
  Db.Param('da', (Elenco.Pagina - 1) * PER_PAGINA);
  Raccogli(Elenco, False);
end;

procedure TProdottoDao.Caratteristiche(Scheda: TScheda);
begin
  Scheda.SvuotaDati;
  Db.Prepare(BASE, 'select nome, valore from caratteristiche where prodotto_id = :p order by ordine');
  Db.Param('p', Scheda.Prodotto.Id);
  while not Db.EOF do
  begin
    Scheda.AggiungiDato(Db.Field('nome'), Db.Field('valore'));
    Db.Next;
  end;
end;

function TProdottoDao.PerFoto(Id: Integer; out Nome, Colore: string): Boolean;
begin
  Nome := '';
  Colore := '';
  Db.Prepare(BASE, 'select nome, colore from prodotti where id = :id');
  Db.Param('id', Id);
  Result := not Db.EOF;
  if Result then
  begin
    Nome := Db.Field('nome');
    Colore := Db.Field('colore');
  end;
end;

function TProdottoDao.Aggiorna(Id: Integer; const Nome, Descrizione: string; Prezzo, Giacenza: Integer): Boolean;
begin
  Db.Prepare(BASE, 'update prodotti set nome = :n, descrizione = :d, prezzo = :p, giacenza = :g where id = :id');
  Db.Param('n', Nome);
  Db.Param('d', Descrizione);
  Db.Param('p', Prezzo);
  Db.Param('g', Giacenza);
  Db.Param('id', Id);
  Result := Db.Execute = 1;
end;

function TProdottoDao.UltimoId: Integer;
begin
  Db.Prepare(BASE, 'select coalesce(max(id), 0) as n from prodotti');
  Result := Db.FieldInt('n');
end;

function TProdottoDao.Quanti: Integer;
begin
  Db.Prepare(BASE, 'select count(*) as n from prodotti');
  Result := Db.FieldInt('n');
end;

procedure TProdottoDao.Listino(const Colonna: string; Discendente: Boolean; Salta, Righe: Integer; Elenco: TElenco);
var
  Verso, Ordinamento: string;
begin
  if Discendente then
    Verso := ' desc'
  else
    Verso := '';
  { come in DiCategoria: l'ordinamento si sceglie fra testi scritti qui }
  if Colonna = 'categoria' then
    Ordinamento := 'c.nome' + Verso + ', p.nome'
  else if Colonna = 'prezzo' then
    Ordinamento := 'prezzo_attuale' + Verso
  else if Colonna = 'giacenza' then
    Ordinamento := 'p.giacenza' + Verso
  else
    Ordinamento := 'p.nome' + Verso;
  Db.Prepare(BASE, SELEZIONE + DA_PRODOTTI + 'order by ' + Ordinamento + ', p.id limit :n offset :da');
  Db.Param('oggi', Oggi);
  Db.Param('n', Righe);
  Db.Param('da', Salta);
  Raccogli(Elenco, False);
end;

end.
