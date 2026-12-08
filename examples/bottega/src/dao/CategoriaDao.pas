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
  C: TCategoria;
begin
  Sito.Svuota;
  Db.Prepare(BASE, 'select id, slug, nome, descrizione from categorie order by ordine');
  while not Db.EOF do
  begin
    C := TCategoria.Create;
    C.Id := Db.FieldInt('id');
    C.Slug := Db.Field('slug');
    C.Nome := Db.Field('nome');
    C.Descrizione := Db.Field('descrizione');
    Sito.Aggiungi(C);
    Db.Next;
  end;
end;

end.
