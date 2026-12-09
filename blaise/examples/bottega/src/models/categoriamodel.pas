{ Una categoria del catalogo. }
unit categoriamodel;

interface

uses
  pspbean;

type
  TCategoria = class(TPspBean)
  private
    FId: Int;
    FSlug, FNome, FDescrizione: string;
  published
    property Id: Int read FId write FId;
    property Slug: string read FSlug write FSlug;
    property Nome: string read FNome write FNome;
    property Descrizione: string read FDescrizione write FDescrizione;
  end;

implementation

end.
