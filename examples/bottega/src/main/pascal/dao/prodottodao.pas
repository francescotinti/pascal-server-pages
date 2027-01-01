{ I prodotti: uno solo, oppure elenchi (arrivi, offerte, più venduti, una categoria a pagine).
  Le letture passano dall'ORM: la sessione delle entità e il suo linguaggio di query, sulle classi
  TProdotto (ogni prodotto) e TProdottoInVendita (ciò che il negozio mostra: un filtro fisso). Il
  prezzo in vigore oggi è una proprietà calcolata della classe; la categoria arriva con ogni
  prodotto (join fetch). Anche le scritture: un prodotto nuovo è un oggetto dato alla sessione
  (Persist), uno cambiato è un oggetto seguito che Flush scrive, le sole colonne cambiate; gli
  indirizzi di una categoria li riscrive un update del linguaggio di query (una istruzione per
  molte righe). Resta SQL scritto il conto delle vendite degli ultimi trenta giorni. }
unit prodottodao;

interface

uses
  SysUtils, DateUtils, Generics.Collections, pspbean, pspdao, psporm, psptable, basedao, prodottomodel, elencomodel;

type
  { Il DAO di TProdotto: dal DAO generico prende la sessione delle entità e la pagina per una
    tabella (FindForTable); il resto sono le ricerche del sito, scritte col linguaggio di query. }
  TProdottoDao = class(TPspEntityDao)
  private
    FGiornoDato: Boolean;
    function Oggi: TDate;
    { I prodotti con quei numeri, in una lettura sola, con la categoria di ognuno. }
    function ConQuestiNumeri(Numeri: TList<Int>): TList<TPspBean>;
    { La sessione delle entità della richiesta, col giorno di oggi per le proprietà calcolate. }
    function Sessione: TPspEntitySession;
    { 'from CLASSE p join fetch p.CategoriaLegata': ogni prodotto, o solo quelli in vendita. }
    function Da(AncheFuoriVendita: Boolean): string;
    procedure Raccogli(Query: TPspEntityQuery; Elenco: TElenco);
  protected
    function NewEntity: TPspBean; override;
    { le colonne della tabella dell'area hanno nomi loro: qui la proprietà che le ordina }
    function SortProperty(const Column: string): string; override;
  public
    { Una pagina per la tabella dell'area (che ha già letto la richiesta): tutti i prodotti, anche
      fuori vendita, ognuno con la sua categoria (una lettura sola: Fetch). L'ordine per categoria
      passa attraverso il legame, e chi non ha una categoria resta (LeftJoin); per prezzo vale quello
      di listino, che la colonna mostra. Il totale va nella tabella. }
    procedure PerTabella(Tabella: TPspTable; Righe: TList<TPspBean>);
    { I prodotti in vendita con quei numeri, nell'ordine dei numeri: una lettura sola. }
    procedure ConNumeri(Numeri: TList<Int>; Elenco: TElenco);
    { Il prodotto col numero Id, oppure con quello slug (e, se data, in quella categoria); nil se
      non c'è. L'oggetto è di chi chiama. }
    function Trova(Id: Int; const Slug, CategoriaSlug: string): TProdotto;
    { Per l'amministrazione: anche se è fuori vendita. }
    function PerAmministrazione(Id: Int): TProdotto;
    { Un prodotto nuovo, fuori vendita: restituisce il suo numero. Lo slug proposto (dal nome)
      diventa unico aggiungendo il numero, se serve. Tutto o niente: la riga, il suo slug e gli
      indirizzi della categoria (la transazione è del motore: in Spring @Transactional). }
    [Transactional]
    function Crea(const Nome, Descrizione, SlugProposto, Colore: string; CategoriaId, Prezzo, Giacenza, PesoG: Int): Int; virtual;
    { Dopo che una categoria ha cambiato slug: gli indirizzi ufficiali dei suoi prodotti. }
    procedure RiscriviIndirizzi(CategoriaId: Int);
    procedure Arrivi(Elenco: TElenco; Quanti: Int);
    procedure Offerte(Elenco: TElenco; Quanti: Int);
    { I più venduti negli ultimi trenta giorni, per ogni categoria data: Elenchi[N] riceve quelli di
      Categorie[N], al più Quanti. Le vendite si contano una categoria alla volta; i prodotti di
      tutte si leggono insieme, in una lettura sola. }
    procedure PiuVenduti(Categorie: TList<Int>; Elenchi: TList<TElenco>; Quanti: Int);
    { Una pagina dei prodotti della categoria. Ordine è una delle parole ammesse (novita, prezzo,
      prezzo-giu, nome): ogni altra diventa novita. }
    procedure DiCategoria(Categoria: Int; var Ordine: string; Pagina: Int; Elenco: TElenco);
    { Nome e colore, per disegnare la foto. Falso se il prodotto non c'è. }
    function PerFoto(Id: Int; var Nome, Colore: string): Boolean;
    { Il listino: tutti i prodotti, ordinati per una delle colonne nome, categoria, prezzo,
      giacenza (ogni altra parola diventa nome). }
    function Quanti(AncheFuoriVendita: Boolean = False): Int;
    function DellaCategoria(CategoriaId: Int): Int;
    { L'id più alto: per scorrere tutti i prodotti. }
    function UltimoId: Int;
    { Per l'amministrazione. L'indirizzo ufficiale del prodotto non cambia col nome. }
    [Transactional]
    function Aggiorna(Id: Int; const Nome, Descrizione, Colore: string; CategoriaId, Prezzo, Giacenza, PesoG: Int; InVendita: Boolean): Boolean; virtual;
    procedure Listino(const Colonna: string; Discendente: Boolean; Salta, Righe: Int; Elenco: TElenco; AncheFuoriVendita: Boolean = False);
  end;

implementation

uses
  modelbase;

function TProdottoDao.NewEntity: TPspBean;
begin
  Result := TProdotto.Create();
end;

function TProdottoDao.Oggi: TDate;
begin
  Result := LocalNow(SystemOffset()).Date;
end;

function TProdottoDao.Sessione: TPspEntitySession;
begin
  Result := Session();
  if not FGiornoDato then
  begin
    { il giorno delle formule (prezzo in vigore, offerte): una volta per richiesta }
    Result.FormulaDate('oggi', Oggi());
    FGiornoDato := True;
  end;
end;

function TProdottoDao.SortProperty(const Column: string): string;
begin
  if Column = 'categoria' then
    Result := 'CategoriaLegata.Nome'
  else if Column = 'prezzo' then
    Result := 'Prezzo'
  else if Column = 'giacenza' then
    Result := 'Giacenza'
  else
    Result := 'Nome';
end;

procedure TProdottoDao.PerTabella(Tabella: TPspTable; Righe: TList<TPspBean>);
var
  Esempio: TPspExample;
begin
  { le proprietà calcolate vogliono il giorno anche qui }
  Sessione();
  { LeftJoin: un prodotto senza categoria resta nell'elenco, e nel totale, anche ordinando per categoria }
  Esempio := TPspExample.Create(nil).LeftJoin('CategoriaLegata').Fetch('CategoriaLegata');
  { dentro una categoria, per nome }
  if Tabella.SortColumn = 'categoria' then
    Esempio.OrderBy('Nome');
  FindForTable(Esempio, Tabella, Righe);
end;

function TProdottoDao.ConQuestiNumeri(Numeri: TList<Int>): TList<TPspBean>;
begin
  Result := TList<TPspBean>.Create();
  { senza numeri non c'è nulla da chiedere alla base }
  if Numeri.Count = 0 then
    Exit;
  Sessione().CreateQuery(Da(False) + 'where p.id in :numeri').SetIntegers('numeri', Numeri).List(Result);
end;

procedure TProdottoDao.ConNumeri(Numeri: TList<Int>; Elenco: TElenco);
var
  Trovati: TList<TPspBean>;
  Indice, Altro: Int;
begin
  Trovati := ConQuestiNumeri(Numeri);
  for Indice := 0 to Numeri.Count - 1 do
    for Altro := 0 to Trovati.Count - 1 do
      if TProdotto(Trovati[Altro]).Id = Numeri[Indice] then
        Elenco.Aggiungi(TProdotto(Trovati[Altro]));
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

procedure TProdottoDao.PiuVenduti(Categorie: TList<Int>; Elenchi: TList<TElenco>; Quanti: Int);
var
  Numeri, Venduti, Posto: TList<Int>;
  Trovati: TList<TPspBean>;
  Indice, Altro: Int;
  Prodotto: TProdotto;
begin
  { le vendite si contano dalle righe degli ordini con l'SQL, una categoria alla volta, e danno
    solo i numeri dei prodotti: Posto dice a quale elenco va ognuno. Non è nel linguaggio di query
    perché lì «creato», data con ora, non si confronta con una data: con la mezzanotte al suo posto
    SQLite, che confronta testi, perderebbe l'ordine dimostrativo (creato senza l'ora) l'ultimo giorno }
  Numeri := TList<Int>.Create();
  Venduti := TList<Int>.Create();
  Posto := TList<Int>.Create();
  for Indice := 0 to Categorie.Count - 1 do
  begin
    Db().Prepare(BASE, 'select p.id as prodotto, sum(r.quanti) as venduti ' +
      'from ordini_righe r join ordini o on o.id = r.ordine_id join prodotti p on p.id = r.prodotto_id ' +
      'join categorie c on c.id = p.categoria_id ' +
      'where p.in_vendita = 1 and p.categoria_id = :c and o.creato >= :da group by p.id order by venduti desc, p.id limit :n');
    Db().ParamInteger('c', Categorie[Indice]);
    Db().ParamDate('da', DateAddDays(Oggi(), -30));
    Db().ParamInteger('n', Quanti);
    while not Db().EOF() do
    begin
      Numeri.Add(Int(Db().FieldInt('prodotto')));
      Venduti.Add(Int(Db().FieldInt('venduti')));
      Posto.Add(Indice);
      Db().Next();
    end;
  end;
  { i prodotti li legge l'ORM come ogni altro: una lettura sola per tutte le categorie }
  Trovati := ConQuestiNumeri(Numeri);
  { ognuno nel suo elenco, nell'ordine delle vendite }
  for Indice := 0 to Numeri.Count - 1 do
    for Altro := 0 to Trovati.Count - 1 do
    begin
      Prodotto := TProdotto(Trovati[Altro]);
      if Prodotto.Id <> Numeri[Indice] then
        Continue;
      Prodotto.Venduti := Venduti[Indice];
      Elenchi[Posto[Indice]].Aggiungi(Prodotto);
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
  Categoria: TPspRow;
begin
  { lo slug com'è ora nella riga, non quello di un oggetto già letto }
  Categoria := Sessione().CreateQuery('select c.Slug from TCategoria c where c.id = :categoria').SetInteger('categoria', CategoriaId).FirstRow();
  if Categoria = nil then
    Exit;
  { una istruzione per tutti i prodotti (in Hibernate: executeUpdate). Il segno || unisce due testi su
    ogni server: su MySQL e MariaDB l'ORM scrive concat. Dopo, la sessione dimentica da sé i prodotti
    che aveva letto: chi li rilegge li trova con l'indirizzo nuovo }
  Sessione().CreateQuery('update TProdotto p set p.IndirizzoScritto = :cartella || p.Slug where p.CategoriaId = :categoria and p.Slug is not null')
    .SetText('cartella', Categoria.AsText(0) + '/').SetInteger('categoria', CategoriaId).Execute();
end;

function TProdottoDao.Aggiorna(Id: Int; const Nome, Descrizione, Colore: string; CategoriaId, Prezzo, Giacenza, PesoG: Int; InVendita: Boolean): Boolean;
var
  Prodotto: TProdotto;
begin
  { l'oggetto di quella riga, lo stesso che la richiesta ha già letto; si cambia, e Flush scrive
    le sole colonne che non sono più quelle lette; con gli indirizzi della categoria, tutto o niente }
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
