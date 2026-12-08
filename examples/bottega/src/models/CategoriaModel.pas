unit CategoriaModel;

{ Una categoria del catalogo. }

{$mode objfpc}{$H+}

interface

uses
  pspbean, pspdb;

type
  TCategoria = class(TPspBean)
  private
    FId: Integer;
    FSlug, FNome, FDescrizione: string;
  published
    property Id: Integer read FId;
    property Slug: string read FSlug;
    property Nome: string read FNome;
    property Descrizione: string read FDescrizione;
  end;

{ La riga corrente di una select con id, slug, nome, descrizione. }
function LeggiCategoria(Db: TPspDbSession): TCategoria;

implementation

function LeggiCategoria(Db: TPspDbSession): TCategoria;
begin
  Result := TCategoria.Create;
  Result.FId := Db.FieldInt('id');
  Result.FSlug := Db.Field('slug');
  Result.FNome := Db.Field('nome');
  Result.FDescrizione := Db.Field('descrizione');
end;

end.
