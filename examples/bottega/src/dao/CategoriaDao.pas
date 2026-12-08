unit CategoriaDao;

{ Le categorie del catalogo. }

{$mode objfpc}{$H+}

interface

uses
  BaseDao, CategoriaModel, SitoModel;

type
  TCategoriaDao = class(TBaseDao)
  public
    { Tutte le categorie, nell'ordine del menu. }
    procedure Carica(Sito: TSito);
  end;

implementation

procedure TCategoriaDao.Carica(Sito: TSito);
var
  Categoria: TCategoria;
begin
  Sito.Svuota;
  Db.Prepare(BASE, 'select id, slug, nome, descrizione from categorie order by ordine');
  while not Db.EOF do
  begin
    Categoria := TCategoria.Create;
    Categoria.Id := Db.FieldInt('id');
    Categoria.Slug := Db.Field('slug');
    Categoria.Nome := Db.Field('nome');
    Categoria.Descrizione := Db.Field('descrizione');
    Sito.Aggiungi(Categoria);
    Db.Next;
  end;
end;

end.
