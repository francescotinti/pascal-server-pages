unit ListinoController;

{ GET /listino: tutti i prodotti in una tabella, con intestazioni che ordinano e pagine. La
  tabella è il componente del motore (psptable): qui si dicono colonne e righe, la vista scrive
  solo Tabella.Render. }

{$mode objfpc}{$H+}

interface

uses
  BaseController;

type
  TListinoController = class(TBottegaController)
  protected
    procedure Get; override;
  end;

implementation

uses
  SysUtils, psptable, ModelBase, ProdottoModel, ElencoModel;

const
  RIGHE_PER_PAGINA = 15;

procedure TListinoController.Get;
var
  Tabella: TPspTable;
  Trovati: TElenco;
  Indice, Riga: Integer;
  Prodotto: TProdotto;
begin
  Tabella := TPspTable(Bean('Tabella'));
  Tabella.Setup('/listino', RIGHE_PER_PAGINA);
  Tabella.Caption := 'Tutti i prodotti della bottega';
  Tabella.AddColumn('nome', 'Prodotto', True);
  Tabella.AddColumn('categoria', 'Categoria', True);
  Tabella.AddColumn('prezzo', 'Prezzo', True, 'numero');
  Tabella.AddColumn('giacenza', 'Disponibili', True, 'numero');
  { colonna e pagina chieste dal visitatore, ricontrollate contro le colonne dichiarate }
  Tabella.ReadRequest('nome');
  Tabella.Total := Prodotti.Quanti;
  Trovati := TElenco(Bean('Elenco'));
  Prodotti.Listino(Tabella.SortColumn, Tabella.Descending, Tabella.Offset, Tabella.PageSize, Trovati);
  for Indice := 0 to Trovati.Conta - 1 do
  begin
    Prodotto := Trovati.Voce(Indice);
    Riga := Tabella.AddRow;
    Tabella.SetCellHtml(Riga, 'nome', '<a href="' + Html(Prodotto.Indirizzo) + '">' + Html(Prodotto.Nome) + '</a>');
    Tabella.SetCell(Riga, 'categoria', Prodotto.Categoria);
    Tabella.SetCell(Riga, 'prezzo', Euro(Prodotto.PrezzoAttuale));
    Tabella.SetCell(Riga, 'giacenza', IntToStr(Prodotto.Giacenza));
  end;
  Mostra('Listino', 'listino');
end;

end.
