unit CategoriaModel;

{ Una categoria del catalogo. }

{$mode objfpc}{$H+}

interface

uses
  pspbean;

type
  TCategoria = class(TPspBean)
  private
    FId: Integer;
    FSlug, FNome, FDescrizione: string;
  published
    property Id: Integer read FId write FId;
    property Slug: string read FSlug write FSlug;
    property Nome: string read FNome write FNome;
    property Descrizione: string read FDescrizione write FDescrizione;
  end;

implementation

end.
