{ L'elenco dei prodotti dell'area riservata, sul DAO generico: nessun SQL. Una lettura sola dà la
  pagina coi prodotti e la categoria di ognuno (Fetch: la tabella delle categorie è unita), e
  l'ordine per categoria passa attraverso il legame ('Categoria.Nome'). In Hibernate: criteri con
  un alias sull'associazione e un join fetch. }
unit prodottorigadao;

interface

uses
  SysUtils, Generics.Collections, pspbean, pspdao, psporm, psptable, prodottorigamodel;

type
  TProdottoRigaDao = class(TPspEntityDao)
  protected
    function NewEntity: TPspBean; override;
    { le colonne della tabella dell'area hanno nomi loro: qui la proprietà che le ordina }
    function SortProperty(const Column: string): string; override;
  public
    { Una pagina per la tabella dell'area (che ha già letto la richiesta): tutti i prodotti, anche
      fuori vendita, ognuno con la sua categoria. Il totale va nella tabella. }
    procedure PerTabella(Tabella: TPspTable; Righe: TList<TPspBean>);
  end;

implementation

function TProdottoRigaDao.NewEntity: TPspBean;
begin
  Result := TProdottoRiga.Create();
end;

function TProdottoRigaDao.SortProperty(const Column: string): string;
begin
  if Column = 'categoria' then
    Result := 'Categoria.Nome'
  else if Column = 'prezzo' then
    Result := 'Prezzo'
  else if Column = 'giacenza' then
    Result := 'Giacenza'
  else
    Result := 'Nome';
end;

procedure TProdottoRigaDao.PerTabella(Tabella: TPspTable; Righe: TList<TPspBean>);
var
  Esempio: TPspExample;
begin
  Esempio := TPspExample.Create(nil).Fetch('Categoria');
  { dentro una categoria, per nome }
  if Tabella.SortColumn = 'categoria' then
    Esempio.OrderBy('Nome');
  FindForTable(Esempio, Tabella, Righe);
end;

end.
