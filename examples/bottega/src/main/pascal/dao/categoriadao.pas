{ Le categorie del catalogo. Leggere, creare e cambiare una categoria sono le operazioni del DAO
  generico (TPspEntityDao: nessun SQL qui); restano scritte a mano le due che dicono di più di
  «scrivi questa riga»: togliere solo se è vuota, e scambiare il posto con la vicina. }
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
  public
    { Tutte le categorie, nell'ordine del menu. }
    procedure Carica(Sito: TSito);
    { Riempie Categoria; falso se non c'è. }
    function Trova(Id: Int; Categoria: TCategoria): Boolean;
    { In fondo al menu. Restituisce il numero, o 0 se lo slug è già di un'altra. }
    function Crea(const Nome, Slug, Descrizione: string): Int;
    { Falso se lo slug è già di un'altra. }
    function Aggiorna(Id: Int; const Nome, Slug, Descrizione: string): Boolean;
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

function TCategoriaDao.Aggiorna(Id: Int; const Nome, Slug, Descrizione: string): Boolean;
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
  try
    Update(Categoria);
  except
    on EPspDuplicateKey do
      Result := False;
  end;
end;

function TCategoriaDao.Togli(Id: Int): Boolean;
begin
  Db().Prepare(Plan().Database, 'delete from categorie where id = :id and not exists (select 1 from prodotti where categoria_id = :stessa)');
  Db().ParamInteger('id', Id);
  Db().ParamInteger('stessa', Id);
  Result := Db().Execute() = 1;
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
  Categoria: TCategoria;
  VicinaId, VicinaOrdine: Int;
begin
  Result := False;
  Categoria := TCategoria.Create();
  if not Get(Id, Categoria) then
    Exit;
  if not Vicina(Categoria.Ordine, Su, VicinaId, VicinaOrdine) then
    Exit;
  { due righe si scambiano una colonna sola: qui un update mirato dice di più di «riscrivi la riga» }
  Db().Prepare(Plan().Database, 'update categorie set ordine = :o where id = :id');
  Db().ParamInteger('o', VicinaOrdine);
  Db().ParamInteger('id', Id);
  Db().Execute();
  Db().Prepare(Plan().Database, 'update categorie set ordine = :o where id = :id');
  Db().ParamInteger('o', Categoria.Ordine);
  Db().ParamInteger('id', VicinaId);
  Db().Execute();
  Result := True;
end;

end.
