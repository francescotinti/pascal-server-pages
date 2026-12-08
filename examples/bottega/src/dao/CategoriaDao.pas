unit CategoriaDao;

{ Le categorie del catalogo. }

{$mode objfpc}{$H+}

interface

uses
  SysUtils, pspdao, BaseDao, CategoriaModel, SitoModel;

type
  TCategoriaDao = class(TBaseDao)
  private
    FId: Integer;
    FNome, FSlug, FDescrizione: string;
    procedure Inserisci;
    procedure Modifica;
    function Vicina(Ordine: Integer; Prima: Boolean; out VicinaId, VicinaOrdine: Integer): Boolean;
  public
    { Tutte le categorie, nell'ordine del menu. }
    procedure Carica(Sito: TSito);
    { Riempie Categoria; falso se non c'è. }
    function Trova(Id: Integer; Categoria: TCategoria): Boolean;
    { In fondo al menu. Restituisce il numero, o 0 se lo slug è già di un'altra. }
    function Crea(const Nome, Slug, Descrizione: string): Integer;
    { Falso se lo slug è già di un'altra. }
    function Aggiorna(Id: Integer; const Nome, Slug, Descrizione: string): Boolean;
    { Una categoria si toglie solo se è vuota: falso se ha ancora prodotti (o non c'è). }
    function Togli(Id: Integer): Boolean;
    { La sposta di un posto nel menu. Falso se è già la prima o l'ultima. }
    function Sposta(Id: Integer; Su: Boolean): Boolean;
  end;

implementation

procedure TCategoriaDao.Carica(Sito: TSito);
var
  Categoria: TCategoria;
begin
  Sito.Svuota;
  Db.Prepare(BASE, 'select id, slug, nome, descrizione from categorie order by ordine, id');
  while not Db.EOF do
  begin
    Categoria := TCategoria.Create;
    MapRow(Categoria);
    Sito.Aggiungi(Categoria);
    Db.Next;
  end;
end;

function TCategoriaDao.Trova(Id: Integer; Categoria: TCategoria): Boolean;
begin
  Db.Prepare(BASE, 'select id, slug, nome, descrizione from categorie where id = :id');
  Db.Param('id', Id);
  Result := not Db.EOF;
  if Result then
    MapRow(Categoria);
end;

procedure TCategoriaDao.Inserisci;
var
  Ordine: Integer;
begin
  Db.Prepare(BASE, 'select coalesce(max(ordine), 0) + 1 as n from categorie');
  Ordine := Db.FieldInt('n');
  Db.Prepare(BASE, 'insert into categorie (ordine, slug, nome, descrizione) values (:o, :s, :n, :d)');
  Db.Param('o', Ordine);
  Db.Param('s', FSlug);
  Db.Param('n', FNome);
  Db.Param('d', FDescrizione);
  Db.Execute;
end;

procedure TCategoriaDao.Modifica;
begin
  Db.Prepare(BASE, 'update categorie set slug = :s, nome = :n, descrizione = :d where id = :id');
  Db.Param('s', FSlug);
  Db.Param('n', FNome);
  Db.Param('d', FDescrizione);
  Db.Param('id', FId);
  Db.Execute;
end;

function TCategoriaDao.Crea(const Nome, Slug, Descrizione: string): Integer;
begin
  FNome := Nome;
  FSlug := Slug;
  FDescrizione := Descrizione;
  try
    { Guarded traduce l'errore della base: uno slug doppio diventa EPspDuplicateKey }
    Guarded(@Inserisci);
    Result := Db.LastId(BASE);
  except
    on EPspDuplicateKey do
      Result := 0;
  end;
end;

function TCategoriaDao.Aggiorna(Id: Integer; const Nome, Slug, Descrizione: string): Boolean;
begin
  FId := Id;
  FNome := Nome;
  FSlug := Slug;
  FDescrizione := Descrizione;
  Result := True;
  try
    Guarded(@Modifica);
  except
    on EPspDuplicateKey do
      Result := False;
  end;
end;

function TCategoriaDao.Togli(Id: Integer): Boolean;
begin
  Db.Prepare(BASE, 'delete from categorie where id = :id and not exists (select 1 from prodotti where categoria_id = :stessa)');
  Db.Param('id', Id);
  Db.Param('stessa', Id);
  Result := Db.Execute = 1;
end;

function TCategoriaDao.Vicina(Ordine: Integer; Prima: Boolean; out VicinaId, VicinaOrdine: Integer): Boolean;
begin
  VicinaId := 0;
  VicinaOrdine := 0;
  if Prima then
    Db.Prepare(BASE, 'select id, ordine from categorie where ordine < :o order by ordine desc, id desc limit 1')
  else
    Db.Prepare(BASE, 'select id, ordine from categorie where ordine > :o order by ordine, id limit 1');
  Db.Param('o', Ordine);
  Result := not Db.EOF;
  if Result then
  begin
    VicinaId := Db.FieldInt('id');
    VicinaOrdine := Db.FieldInt('ordine');
  end;
end;

function TCategoriaDao.Sposta(Id: Integer; Su: Boolean): Boolean;
var
  Ordine, VicinaId, VicinaOrdine: Integer;
begin
  Result := False;
  Db.Prepare(BASE, 'select ordine from categorie where id = :id');
  Db.Param('id', Id);
  if Db.EOF then
    Exit;
  Ordine := Db.FieldInt('ordine');
  if not Vicina(Ordine, Su, VicinaId, VicinaOrdine) then
    Exit;
  Db.Prepare(BASE, 'update categorie set ordine = :o where id = :id');
  Db.Param('o', VicinaOrdine);
  Db.Param('id', Id);
  Db.Execute;
  Db.Prepare(BASE, 'update categorie set ordine = :o where id = :id');
  Db.Param('o', Ordine);
  Db.Param('id', VicinaId);
  Db.Execute;
  Result := True;
end;

end.
