{ Una categoria del catalogo. È anche una riga della tabella categorie: lo dice Mapping, e il suo DAO
  (categoriadao) eredita dal DAO generico leggere, scrivere e cercare. In quale base sta la tabella
  lo dice il file del sito (<entity class="TCategoria" db="bottega"/>). }
unit categoriamodel;

interface

uses
  pspbean, pspmapping;

type
  TCategoria = class(TPspBean)
  private
    FId, FOrdine: Int;
    FSlug, FNome, FDescrizione: string;
  public
    procedure Mapping(Into: TPspMapping); override;
  published
    property Id: Int read FId write FId;
    { il posto nel menu }
    property Ordine: Int read FOrdine write FOrdine;
    property Slug: string read FSlug write FSlug;
    property Nome: string read FNome write FNome;
    property Descrizione: string read FDescrizione write FDescrizione;
  end;

implementation

procedure TCategoria.Mapping(Into: TPspMapping);
begin
  { le colonne hanno il nome delle proprietà: non c'è altro da dire }
  Into.Table('categorie');
end;

end.
