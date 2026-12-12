{ I prodotti: uno solo, oppure elenchi (arrivi, offerte, più venduti, una categoria a pagine). }
unit prodottodao;

interface

uses
  SysUtils, pspformat, basedao, prodottomodel, elencomodel, schedamodel;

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
    function Trova(Id: Int; const Slug, CategoriaSlug: string): TProdotto;
    { Per l'amministrazione: anche se è fuori vendita. }
    function PerAmministrazione(Id: Int): TProdotto;
    { Un prodotto nuovo, fuori vendita: restituisce il suo numero. Lo slug proposto (dal nome)
      diventa unico aggiungendo il numero, se serve. }
    function Crea(const Nome, Descrizione, SlugProposto, Colore: string; CategoriaId, Prezzo, Giacenza, PesoG: Int): Int;
    { Dopo che una categoria ha cambiato slug: gli indirizzi ufficiali dei suoi prodotti. }
    procedure RiscriviIndirizzi(CategoriaId: Int);
    procedure Arrivi(Elenco: TElenco; Quanti: Int);
    procedure Offerte(Elenco: TElenco; Quanti: Int);
    { I più venduti della categoria negli ultimi trenta giorni. }
    procedure PiuVenduti(Categoria: Int; Elenco: TElenco; Quanti: Int);
    { Una pagina dei prodotti della categoria. Ordine è una delle parole ammesse (novita, prezzo,
      prezzo-giu, nome): ogni altra diventa novita. }
    procedure DiCategoria(Categoria: Int; var Ordine: string; Pagina: Int; Elenco: TElenco);
    procedure Caratteristiche(Scheda: TScheda);
    { Nome e colore, per disegnare la foto. Falso se il prodotto non c'è. }
    function PerFoto(Id: Int; var Nome, Colore: string): Boolean;
    { Il listino: tutti i prodotti, ordinati per una delle colonne nome, categoria, prezzo,
      giacenza (ogni altra parola diventa nome). }
    function Quanti(AncheFuoriVendita: Boolean = False): Int;
    function DellaCategoria(CategoriaId: Int): Int;
    { L'id più alto: per scorrere tutti i prodotti. }
    function UltimoId: Int;
    { Per l'amministrazione. L'indirizzo ufficiale del prodotto non cambia col nome. }
    function Aggiorna(Id: Int; const Nome, Descrizione, Colore: string; CategoriaId, Prezzo, Giacenza, PesoG: Int; InVendita: Boolean): Boolean;
    procedure Listino(const Colonna: string; Discendente: Boolean; Salta, Righe: Int; Elenco: TElenco; AncheFuoriVendita: Boolean = False);
  end;

implementation

uses
  modelbase;

const
  SELEZIONE = 'select p.id, p.nome, p.descrizione, p.prezzo, p.peso_g, p.giacenza, p.indirizzo, p.offerta_al as offerta_fino_al, ' +
    'p.categoria_id, p.colore, p.in_vendita, c.nome as categoria, c.slug as categoria_slug, ' + PREZZO_ORA + ' as prezzo_attuale ';
  DA_PRODOTTI = 'from prodotti p join categorie c on c.id = p.categoria_id ';
  { ciò che il negozio mostra: tutte le letture pubbliche lo mettono nel where }
  IN_VENDITA = 'p.in_vendita = 1 ';

{ Le colonne hanno il nome delle proprietà di TProdotto (peso_g → PesoG, prezzo_attuale →
  PrezzoAttuale, venduti quando c'è): le assegna MapRow. }
function TProdottoDao.Leggi(ConVenduti: Boolean): TProdotto;
begin
  Result := TProdotto.Create();
  MapRow(Result);
  if Result.Indirizzo = '' then
    Result.Indirizzo := 'prodotto/' + IntToStr(Result.Id);
end;

procedure TProdottoDao.Raccogli(Elenco: TElenco; ConVenduti: Boolean);
begin
  while not Db().EOF() do
  begin
    Elenco.Aggiungi(Leggi(ConVenduti));
    Db().Next();
  end;
end;

function TProdottoDao.Trova(Id: Int; const Slug, CategoriaSlug: string): TProdotto;
begin
  Result := nil;
  if Slug = '' then
  begin
    Db().Prepare(BASE, SELEZIONE + DA_PRODOTTI + 'where p.id = :id and ' + IN_VENDITA);
    Db().ParamInteger('id', Id);
  end
  else if CategoriaSlug = '' then
  begin
    Db().Prepare(BASE, SELEZIONE + DA_PRODOTTI + 'where p.slug = :s and ' + IN_VENDITA);
    Db().ParamText('s', Slug);
  end
  else
  begin
    Db().Prepare(BASE, SELEZIONE + DA_PRODOTTI + 'where p.slug = :s and c.slug = :c and ' + IN_VENDITA);
    Db().ParamText('s', Slug);
    Db().ParamText('c', CategoriaSlug);
  end;
  Db().ParamText('oggi', Oggi());
  if not Db().EOF() then
    Result := Leggi(False);
end;

procedure TProdottoDao.Arrivi(Elenco: TElenco; Quanti: Int);
begin
  Db().Prepare(BASE, SELEZIONE + DA_PRODOTTI + 'where ' + IN_VENDITA + 'order by p.arrivato desc, p.id desc limit :n');
  Db().ParamText('oggi', Oggi());
  Db().ParamInteger('n', Quanti);
  Raccogli(Elenco, False);
end;

procedure TProdottoDao.Offerte(Elenco: TElenco; Quanti: Int);
begin
  Db().Prepare(BASE, SELEZIONE + DA_PRODOTTI +
    'where ' + IN_VENDITA + 'and p.prezzo_offerta is not null and :oggi2 between p.offerta_dal and p.offerta_al ' +
    'order by (p.prezzo - p.prezzo_offerta) * 100 / p.prezzo desc, p.id limit :n');
  Db().ParamText('oggi', Oggi());
  Db().ParamText('oggi2', Oggi());
  Db().ParamInteger('n', Quanti);
  Raccogli(Elenco, False);
end;

procedure TProdottoDao.PiuVenduti(Categoria: Int; Elenco: TElenco; Quanti: Int);
begin
  Db().Prepare(BASE, SELEZIONE + ', sum(r.quanti) as venduti ' +
    'from ordini_righe r join ordini o on o.id = r.ordine_id join prodotti p on p.id = r.prodotto_id ' +
    'join categorie c on c.id = p.categoria_id ' +
    'where ' + IN_VENDITA + 'and p.categoria_id = :c and o.creato >= :da group by p.id order by venduti desc, p.id limit :n');
  Db().ParamText('oggi', Oggi());
  Db().ParamInteger('c', Categoria);
  Db().ParamText('da', PspFormatDateTime('yyyy-mm-dd', PspNow() - 30));
  Db().ParamInteger('n', Quanti);
  Raccogli(Elenco, True);
end;

procedure TProdottoDao.DiCategoria(Categoria: Int; var Ordine: string; Pagina: Int; Elenco: TElenco);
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
  Db().Prepare(BASE, 'select count(*) as n from prodotti p where p.categoria_id = :c and ' + IN_VENDITA);
  Db().ParamInteger('c', Categoria);
  Elenco.ImpostaPagine(Int(Db().FieldInt('n')), Pagina);
  Db().Prepare(BASE, SELEZIONE + DA_PRODOTTI + 'where p.categoria_id = :c and ' + IN_VENDITA + 'order by ' + Ordinamento + ' limit :n offset :da');
  Db().ParamText('oggi', Oggi());
  Db().ParamInteger('c', Categoria);
  Db().ParamInteger('n', PER_PAGINA);
  Db().ParamInteger('da', (Elenco.Pagina - 1) * PER_PAGINA);
  Raccogli(Elenco, False);
end;

procedure TProdottoDao.Caratteristiche(Scheda: TScheda);
begin
  Scheda.SvuotaDati();
  Db().Prepare(BASE, 'select nome, valore from caratteristiche where prodotto_id = :p order by ordine');
  Db().ParamInteger('p', Scheda.Prodotto().Id);
  while not Db().EOF() do
  begin
    Scheda.AggiungiDato(Db().Field('nome'), Db().Field('valore'));
    Db().Next();
  end;
end;

function TProdottoDao.PerFoto(Id: Int; var Nome, Colore: string): Boolean;
begin
  Nome := '';
  Colore := '';
  Db().Prepare(BASE, 'select nome, colore from prodotti where id = :id');
  Db().ParamInteger('id', Id);
  Result := not Db().EOF();
  if Result then
  begin
    Nome := Db().Field('nome');
    Colore := Db().Field('colore');
  end;
end;

function TProdottoDao.PerAmministrazione(Id: Int): TProdotto;
begin
  Result := nil;
  Db().Prepare(BASE, SELEZIONE + DA_PRODOTTI + 'where p.id = :id');
  Db().ParamInteger('id', Id);
  Db().ParamText('oggi', Oggi());
  if not Db().EOF() then
    Result := Leggi(False);
end;

function TProdottoDao.Crea(const Nome, Descrizione, SlugProposto, Colore: string; CategoriaId, Prezzo, Giacenza, PesoG: Int): Int;
var
  Slug: string;
begin
  Db().Prepare(BASE, 'insert into prodotti (categoria_id, nome, descrizione, prezzo, peso_g, giacenza, arrivato, colore, in_vendita) ' +
    'values (:c, :n, :d, :p, :peso, :g, :oggi, :colore, 0)');
  Db().ParamInteger('c', CategoriaId);
  Db().ParamText('n', Nome);
  Db().ParamText('d', Descrizione);
  Db().ParamInteger('p', Prezzo);
  Db().ParamInteger('peso', PesoG);
  Db().ParamInteger('g', Giacenza);
  Db().ParamText('oggi', Oggi());
  Db().ParamText('colore', Colore);
  Db().Execute();
  Result := Int(Db().LastId(BASE));
  { lo slug è unico: se il nome ne dà uno già preso, o nessuno, entra il numero del prodotto }
  Slug := SlugProposto;
  if Slug = '' then
    Slug := 'prodotto-' + IntToStr(Result)
  else
  begin
    Db().Prepare(BASE, 'select count(*) as n from prodotti where slug = :s');
    Db().ParamText('s', Slug);
    if Int(Db().FieldInt('n')) > 0 then
      Slug := Slug + '-' + IntToStr(Result);
  end;
  Db().Prepare(BASE, 'update prodotti set slug = :s where id = :id');
  Db().ParamText('s', Slug);
  Db().ParamInteger('id', Result);
  Db().Execute();
  RiscriviIndirizzi(CategoriaId);
end;

procedure TProdottoDao.RiscriviIndirizzi(CategoriaId: Int);
var
  SlugCategoria: string;
begin
  Db().Prepare(BASE, 'select slug from categorie where id = :c');
  Db().ParamInteger('c', CategoriaId);
  if Db().EOF() then
    Exit;
  SlugCategoria := Db().Field('slug');
  { niente testi fissi nell'istruzione: anche la barra arriva come parametro }
  Db().Prepare(BASE, 'update prodotti set indirizzo = :prefisso || slug where categoria_id = :id and slug is not null');
  Db().ParamText('prefisso', SlugCategoria + '/');
  Db().ParamInteger('id', CategoriaId);
  Db().Execute();
end;

function TProdottoDao.Aggiorna(Id: Int; const Nome, Descrizione, Colore: string; CategoriaId, Prezzo, Giacenza, PesoG: Int; InVendita: Boolean): Boolean;
begin
  Db().Prepare(BASE, 'update prodotti set nome = :n, descrizione = :d, colore = :colore, categoria_id = :c, prezzo = :p, ' +
    'giacenza = :g, peso_g = :peso, in_vendita = :v where id = :id');
  Db().ParamText('n', Nome);
  Db().ParamText('d', Descrizione);
  Db().ParamText('colore', Colore);
  Db().ParamInteger('c', CategoriaId);
  Db().ParamInteger('p', Prezzo);
  Db().ParamInteger('g', Giacenza);
  Db().ParamInteger('peso', PesoG);
  Db().ParamInteger('v', Ord(InVendita));
  Db().ParamInteger('id', Id);
  Result := Db().Execute() = 1;
  { l'indirizzo ufficiale comincia con la categoria: se è cambiata, cambia anche lui }
  RiscriviIndirizzi(CategoriaId);
end;

function TProdottoDao.DellaCategoria(CategoriaId: Int): Int;
begin
  Db().Prepare(BASE, 'select count(*) as n from prodotti where categoria_id = :c');
  Db().ParamInteger('c', CategoriaId);
  Result := Int(Db().FieldInt('n'));
end;

function TProdottoDao.UltimoId: Int;
begin
  Db().Prepare(BASE, 'select coalesce(max(id), 0) as n from prodotti');
  Result := Int(Db().FieldInt('n'));
end;

function TProdottoDao.Quanti(AncheFuoriVendita: Boolean = False): Int;
begin
  if AncheFuoriVendita then
    Db().Prepare(BASE, 'select count(*) as n from prodotti')
  else
    Db().Prepare(BASE, 'select count(*) as n from prodotti p where ' + IN_VENDITA);
  Result := Int(Db().FieldInt('n'));
end;

procedure TProdottoDao.Listino(const Colonna: string; Discendente: Boolean; Salta, Righe: Int; Elenco: TElenco;
  AncheFuoriVendita: Boolean = False);
var
  Verso, Ordinamento, Quali: string;
begin
  if AncheFuoriVendita then
    Quali := ''
  else
    Quali := 'where ' + IN_VENDITA;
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
  Db().Prepare(BASE, SELEZIONE + DA_PRODOTTI + Quali + 'order by ' + Ordinamento + ', p.id limit :n offset :da');
  Db().ParamText('oggi', Oggi());
  Db().ParamInteger('n', Righe);
  Db().ParamInteger('da', Salta);
  Raccogli(Elenco, False);
end;

end.
