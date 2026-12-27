{ I prodotti: uno solo, oppure elenchi (arrivi, offerte, più venduti, una categoria a pagine).
  Le letture passano dall'ORM: la sessione delle entità e il suo linguaggio di query, sulle classi
  TProdotto (ogni prodotto) e TProdottoInVendita (ciò che il negozio mostra: un filtro fisso). Il
  prezzo in vigore oggi è una proprietà calcolata della classe; la categoria arriva con ogni
  prodotto (join fetch). Anche le scritture: un prodotto nuovo è un oggetto dato alla sessione
  (Persist), uno cambiato è un oggetto seguito che Flush scrive, le sole colonne cambiate. Restano
  SQL scritto il conto delle vendite degli ultimi trenta giorni, che parte dalle righe degli
  ordini, e la riscrittura degli indirizzi di una categoria (una update per molte righe). }
unit prodottodao;

interface

uses
  SysUtils, DateUtils, Generics.Collections, pspbean, psporm, basedao, prodottomodel, elencomodel, schedamodel;

type
  TProdottoDao = class(TBaseDao)
  private
    FSessione: TPspEntitySession;
    { La sessione delle entità della richiesta, col giorno di oggi per le proprietà calcolate. }
    function Sessione: TPspEntitySession;
    { 'from CLASSE p join fetch p.CategoriaLegata': ogni prodotto, o solo quelli in vendita. }
    function Da(AncheFuoriVendita: Boolean): string;
    procedure Raccogli(Query: TPspEntityQuery; Elenco: TElenco);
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

function TProdottoDao.Sessione: TPspEntitySession;
begin
  if FSessione = nil then
  begin
    FSessione := PspEntitySession(Db());
    { il giorno delle formule (prezzo in vigore, offerte): una volta per richiesta }
    FSessione.FormulaDate('oggi', Oggi());
  end;
  Result := FSessione;
end;

function TProdottoDao.Da(AncheFuoriVendita: Boolean): string;
begin
  if AncheFuoriVendita then
    Result := 'from TProdotto p join fetch p.CategoriaLegata '
  else
    Result := 'from TProdottoInVendita p join fetch p.CategoriaLegata ';
end;

procedure TProdottoDao.Raccogli(Query: TPspEntityQuery; Elenco: TElenco);
var
  Trovati: TList<TPspBean>;
  Indice: Int;
begin
  Trovati := TList<TPspBean>.Create();
  Query.List(Trovati);
  for Indice := 0 to Trovati.Count - 1 do
    Elenco.Aggiungi(TProdotto(Trovati[Indice]));
end;

function TProdottoDao.Trova(Id: Int; const Slug, CategoriaSlug: string): TProdotto;
begin
  if Slug = '' then
    Result := TProdotto(Sessione().CreateQuery(Da(False) + 'where p.id = :id').SetInteger('id', Id).First())
  else if CategoriaSlug = '' then
    Result := TProdotto(Sessione().CreateQuery(Da(False) + 'where p.Slug = :slug').SetText('slug', Slug).First())
  else
    Result := TProdotto(Sessione().NamedQuery('TProdottoInVendita', 'perIndirizzo')
      .SetText('slug', Slug).SetText('categoria', CategoriaSlug).First());
end;

procedure TProdottoDao.Arrivi(Elenco: TElenco; Quanti: Int);
begin
  Raccogli(Sessione().CreateQuery(Da(False) + 'order by p.Arrivato desc, p.id desc').SetMax(Quanti), Elenco);
end;

procedure TProdottoDao.Offerte(Elenco: TElenco; Quanti: Int);
begin
  { Promozione e Sconto sono proprietà calcolate: l'offerta in vigore oggi, e quanto toglie }
  Raccogli(Sessione().CreateQuery(Da(False) + 'where p.Promozione = true order by p.Sconto desc, p.id').SetMax(Quanti), Elenco);
end;

procedure TProdottoDao.PiuVenduti(Categoria: Int; Elenco: TElenco; Quanti: Int);
var
  Numeri, Venduti: TList<Int>;
  Trovati: TList<TPspBean>;
  Indice, Altro: Int;
  Elencati: string;
  Prodotto: TProdotto;
begin
  { le vendite si contano dalle righe degli ordini, che non sono classi dell'ORM: qui resta l'SQL,
    e dà solo i numeri dei prodotti; i prodotti li legge l'ORM come ogni altro }
  Numeri := TList<Int>.Create();
  Venduti := TList<Int>.Create();
  Db().Prepare(BASE, 'select p.id as prodotto, sum(r.quanti) as venduti ' +
    'from ordini_righe r join ordini o on o.id = r.ordine_id join prodotti p on p.id = r.prodotto_id ' +
    'join categorie c on c.id = p.categoria_id ' +
    'where p.in_vendita = 1 and p.categoria_id = :c and o.creato >= :da group by p.id order by venduti desc, p.id limit :n');
  Db().ParamInteger('c', Categoria);
  Db().ParamDate('da', DateAddDays(Oggi(), -30));
  Db().ParamInteger('n', Quanti);
  while not Db().EOF() do
  begin
    Numeri.Add(Int(Db().FieldInt('prodotto')));
    Venduti.Add(Int(Db().FieldInt('venduti')));
    Db().Next();
  end;
  if Numeri.Count = 0 then
    Exit;
  { una lettura sola per tutti: i numeri vengono dalla base, e nella query sono valori come gli altri }
  Elencati := '';
  for Indice := 0 to Numeri.Count - 1 do
  begin
    if Indice > 0 then
      Elencati := Elencati + ', ';
    Elencati := Elencati + IntToStr(Numeri[Indice]);
  end;
  Trovati := TList<TPspBean>.Create();
  Sessione().CreateQuery(Da(False) + 'where p.id in (' + Elencati + ')').List(Trovati);
  { nell'ordine delle vendite }
  for Indice := 0 to Numeri.Count - 1 do
    for Altro := 0 to Trovati.Count - 1 do
    begin
      Prodotto := TProdotto(Trovati[Altro]);
      if Prodotto.Id <> Numeri[Indice] then
        Continue;
      Prodotto.Venduti := Venduti[Indice];
      Elenco.Aggiungi(Prodotto);
    end;
end;

procedure TProdottoDao.DiCategoria(Categoria: Int; var Ordine: string; Pagina: Int; Elenco: TElenco);
var
  Ordinamento: string;
begin
  { l'ordinamento si sceglie fra testi scritti qui: proprietà, non colonne }
  if Ordine = 'prezzo' then
    Ordinamento := 'p.PrezzoAttuale, p.id'
  else if Ordine = 'prezzo-giu' then
    Ordinamento := 'p.PrezzoAttuale desc, p.id'
  else if Ordine = 'nome' then
    Ordinamento := 'p.Nome'
  else
  begin
    Ordine := 'novita';
    Ordinamento := 'p.Arrivato desc, p.id desc';
  end;
  Elenco.ImpostaPagine(Int(Sessione().CreateQuery('from TProdottoInVendita p where p.CategoriaId = :categoria')
    .SetInteger('categoria', Categoria).Count()), Pagina);
  Raccogli(Sessione().CreateQuery(Da(False) + 'where p.CategoriaId = :categoria order by ' + Ordinamento)
    .SetInteger('categoria', Categoria).SetFirst((Elenco.Pagina - 1) * PER_PAGINA).SetMax(PER_PAGINA), Elenco);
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
var
  Prodotto: TProdotto;
begin
  Nome := '';
  Colore := '';
  Prodotto := TProdotto(Sessione().Get('TProdotto', Id));
  Result := Prodotto <> nil;
  if Result then
  begin
    Nome := Prodotto.Nome;
    Colore := Prodotto.Colore;
  end;
end;

function TProdottoDao.PerAmministrazione(Id: Int): TProdotto;
begin
  Result := TProdotto(Sessione().CreateQuery(Da(True) + 'where p.id = :id').SetInteger('id', Id).First());
end;

function TProdottoDao.Crea(const Nome, Descrizione, SlugProposto, Colore: string; CategoriaId, Prezzo, Giacenza, PesoG: Int): Int;
var
  Nuovo: TProdotto;
  Slug: string;
begin
  { un oggetto nuovo diventa una riga (in Hibernate: session.persist): fuori vendita, arrivato oggi }
  Nuovo := TProdotto.Create();
  Nuovo.CategoriaId := CategoriaId;
  Nuovo.Nome := Nome;
  Nuovo.Descrizione := Descrizione;
  Nuovo.Prezzo := Prezzo;
  Nuovo.PesoG := PesoG;
  Nuovo.Giacenza := Giacenza;
  Nuovo.Arrivato := Oggi();
  Nuovo.Colore := Colore;
  Nuovo.InVendita := False;
  Result := Int(Sessione().Persist(Nuovo));
  { lo slug è unico: se il nome ne dà uno già preso, o nessuno, entra il numero del prodotto }
  Slug := SlugProposto;
  if Slug = '' then
    Slug := 'prodotto-' + IntToStr(Result)
  else if Sessione().CreateQuery('from TProdotto p where p.Slug = :slug').SetText('slug', Slug).Count() > 0 then
    Slug := Slug + '-' + IntToStr(Result);
  { l'oggetto è seguito: basta cambiarlo, e Flush scrive la sola colonna cambiata }
  Nuovo.Slug := Slug;
  Sessione().Flush();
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
  { scritto con l'SQL, alle spalle della sessione: ciò che aveva letto non vale più }
  Sessione().Clear();
end;

function TProdottoDao.Aggiorna(Id: Int; const Nome, Descrizione, Colore: string; CategoriaId, Prezzo, Giacenza, PesoG: Int; InVendita: Boolean): Boolean;
var
  Prodotto: TProdotto;
begin
  { l'oggetto di quella riga, lo stesso che la richiesta ha già letto; si cambia, e Flush scrive
    le sole colonne che non sono più quelle lette }
  Prodotto := TProdotto(Sessione().Get('TProdotto', Id));
  Result := Prodotto <> nil;
  if not Result then
    Exit;
  Prodotto.Nome := Nome;
  Prodotto.Descrizione := Descrizione;
  Prodotto.Colore := Colore;
  Prodotto.CategoriaId := CategoriaId;
  Prodotto.Prezzo := Prezzo;
  Prodotto.Giacenza := Giacenza;
  Prodotto.PesoG := PesoG;
  Prodotto.InVendita := InVendita;
  Sessione().Flush();
  { l'indirizzo ufficiale comincia con la categoria: se è cambiata, cambia anche lui }
  RiscriviIndirizzi(CategoriaId);
end;

function TProdottoDao.DellaCategoria(CategoriaId: Int): Int;
begin
  Result := Int(Sessione().CreateQuery('from TProdotto p where p.CategoriaId = :categoria').SetInteger('categoria', CategoriaId).Count());
end;

function TProdottoDao.UltimoId: Int;
begin
  Result := Int(Sessione().CreateQuery('select max(p.id) from TProdotto p').FirstRow().AsInteger(0));
end;

function TProdottoDao.Quanti(AncheFuoriVendita: Boolean = False): Int;
begin
  if AncheFuoriVendita then
    Result := Int(Sessione().CreateQuery('from TProdotto p').Count())
  else
    Result := Int(Sessione().CreateQuery('from TProdottoInVendita p').Count());
end;

procedure TProdottoDao.Listino(const Colonna: string; Discendente: Boolean; Salta, Righe: Int; Elenco: TElenco;
  AncheFuoriVendita: Boolean = False);
var
  Verso, Ordinamento: string;
begin
  if Discendente then
    Verso := ' desc'
  else
    Verso := '';
  { come in DiCategoria: l'ordinamento si sceglie fra testi scritti qui; per categoria passa dal legame }
  if Colonna = 'categoria' then
    Ordinamento := 'p.CategoriaLegata.Nome' + Verso + ', p.Nome'
  else if Colonna = 'prezzo' then
    Ordinamento := 'p.PrezzoAttuale' + Verso
  else if Colonna = 'giacenza' then
    Ordinamento := 'p.Giacenza' + Verso
  else
    Ordinamento := 'p.Nome' + Verso;
  Raccogli(Sessione().CreateQuery(Da(AncheFuoriVendita) + 'order by ' + Ordinamento + ', p.id').SetFirst(Salta).SetMax(Righe), Elenco);
end;

end.
