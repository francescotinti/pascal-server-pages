{ Le categorie del catalogo. Leggere, creare e cambiare una categoria sono le operazioni del DAO
  generico (TPspEntityDao: nessun SQL qui); togliere solo se è vuota è un delete del linguaggio di query,
  e resta scritto a mano trovare la vicina nel menu. Scambiare il posto
  con la vicina passa dalla sessione: due oggetti seguiti, cambiati dentro una transazione. }
unit categoriadao;

interface

uses
  SysUtils, Generics.Collections, pspbean, pspdao, psporm, categoriamodel, sitomodel;

type
  TCategoriaDao = class(TPspEntityDao)
  private
    function Vicina(Ordine: Int; Prima: Boolean; var VicinaId, VicinaOrdine: Int): Boolean;
  protected
    function NewEntity: TPspBean; override;
    { nell'ordine del menu }
    procedure DefaultOrder(Into: TPspExample); override;
    { Due oggetti seguiti si scambiano il posto: tutte e due le righe o nessuna. La transazione la
      apre e la chiude il motore attorno al metodo (in Spring: @Transactional); a differenza di
      Spring vale anche quando a chiamarlo è un altro metodo della stessa classe, come Sposta. }
    [Transactional]
    procedure Scambia(Prima, Seconda: TCategoria); virtual;
  public
    { Tutte le categorie, nell'ordine del menu. }
    procedure Carica(Sito: TSito);
    { Riempie Categoria; falso se non c'è. }
    function Trova(Id: Int; Categoria: TCategoria): Boolean;
    { In fondo al menu. Restituisce il numero, o 0 se lo slug è già di un'altra. }
    function Crea(const Nome, Slug, Descrizione: string): Int;
    { Falso se lo slug è già di un'altra. Versione è quella che chi salva aveva letto: se la riga
      nel frattempo è stata scritta da un altro, EPspStale e nulla è cambiato. }
    function Aggiorna(Id, Versione: Int; const Nome, Slug, Descrizione: string): Boolean;
    { Una categoria si toglie solo se è vuota: falso se ha ancora prodotti (o non c'è). }
    function Togli(Id: Int): Boolean;
    { La sposta di un posto nel menu. Falso se è già la prima o l'ultima. }
    function Sposta(Id: Int; Su: Boolean): Boolean;
  end;

implementation

function TCategoriaDao.NewEntity: TPspBean;
begin
  Result := TCategoria.Create();
end;

procedure TCategoriaDao.DefaultOrder(Into: TPspExample);
begin
  Into.OrderBy('Ordine');
end;

procedure TCategoriaDao.Carica(Sito: TSito);
var
  Trovate: TList<TPspBean>;
  Indice: Int;
begin
  Sito.Svuota();
  Trovate := TList<TPspBean>.Create();
  FindFiltered(nil, Trovate);
  for Indice := 0 to Trovate.Count - 1 do
    Sito.Aggiungi(TCategoria(Trovate[Indice]));
end;

function TCategoriaDao.Trova(Id: Int; Categoria: TCategoria): Boolean;
begin
  Result := Get(Id, Categoria);
end;

function TCategoriaDao.Crea(const Nome, Slug, Descrizione: string): Int;
var
  Ultima, Nuova: TCategoria;
begin
  Nuova := TCategoria.Create();
  Nuova.Nome := Nome;
  Nuova.Slug := Slug;
  Nuova.Descrizione := Descrizione;
  { in fondo: un posto dopo quella che oggi è l'ultima }
  Ultima := TCategoria.Create();
  FindFirst(TPspExample.Create(nil).OrderByDescending('Ordine'), Ultima);
  Nuova.Ordine := Ultima.Ordine + 1;
  try
    { uno slug doppio è un EPspDuplicateKey, qualunque sia la base }
    Result := Int(Save(Nuova));
  except
    on EPspDuplicateKey do
      Result := 0;
  end;
end;

function TCategoriaDao.Aggiorna(Id, Versione: Int; const Nome, Slug, Descrizione: string): Boolean;
var
  Categoria: TCategoria;
begin
  Result := True;
  Categoria := TCategoria.Create();
  if not Get(Id, Categoria) then
    Exit;
  Categoria.Nome := Nome;
  Categoria.Slug := Slug;
  Categoria.Descrizione := Descrizione;
  { la versione del modulo, non quella appena letta: è lei che dice che cosa aveva visto chi salva }
  Categoria.Versione := Versione;
  try
    Update(Categoria);
  except
    on EPspDuplicateKey do
      Result := False;
  end;
end;

function TCategoriaDao.Togli(Id: Int): Boolean;
begin
  { solo se è vuota, in una istruzione sola: fra il guardare e il togliere non entra nessuno }
  Result := CreateQuery('delete from TCategoria c where c.id = :id and not exists (from TProdotto p where p.CategoriaId = :id)')
    .SetInteger('id', Id).Execute() = 1;
end;

function TCategoriaDao.Vicina(Ordine: Int; Prima: Boolean; var VicinaId, VicinaOrdine: Int): Boolean;
begin
  VicinaId := 0;
  VicinaOrdine := 0;
  if Prima then
    Db().Prepare(Plan().Database, 'select id, ordine from categorie where ordine < :o order by ordine desc, id desc limit 1')
  else
    Db().Prepare(Plan().Database, 'select id, ordine from categorie where ordine > :o order by ordine, id limit 1');
  Db().ParamInteger('o', Ordine);
  Result := not Db().EOF();
  if Result then
  begin
    VicinaId := Int(Db().FieldInt('id'));
    VicinaOrdine := Int(Db().FieldInt('ordine'));
  end;
end;

function TCategoriaDao.Sposta(Id: Int; Su: Boolean): Boolean;
var
  Categoria, Seconda: TCategoria;
  VicinaId, VicinaOrdine: Int;
begin
  Result := False;
  Categoria := TCategoria(Find(Id));
  if Categoria = nil then
    Exit;
  if not Vicina(Categoria.Ordine, Su, VicinaId, VicinaOrdine) then
    Exit;
  Seconda := TCategoria(Find(VicinaId));
  if Seconda = nil then
    Exit;
  { due oggetti seguiti si scambiano il posto: alla fine della transazione la sessione scrive,
    di ognuno, la sola colonna cambiata; tutte e due o nessuna }
  Scambia(Categoria, Seconda);
  Result := True;
end;

procedure TCategoriaDao.Scambia(Prima, Seconda: TCategoria);
var
  Tenuto: Int;
begin
  Tenuto := Prima.Ordine;
  Prima.Ordine := Seconda.Ordine;
  Seconda.Ordine := Tenuto;
end;

end.
