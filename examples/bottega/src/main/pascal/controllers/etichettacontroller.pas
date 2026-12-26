{ GET /etichetta/(nome)  — i prodotti che portano un'etichetta («regalo», «fatto a mano»).
  Chi sono lo dice una query con un nome, dichiarata nel file del sito e scritta nel linguaggio
  dell'ORM: attraversa il legame molti a molti dal lato del prodotto, senza SQL nel sito. }
unit etichettacontroller;

interface

uses
  basecontroller, schedatecnicadao;

type
  TEtichettaController = class(TBottegaController)
  private
    FSchedeTecniche: TSchedaTecnicaDao;
  protected
    procedure Get; override;
  published
    { il DAO delle schede tecniche: lo mette qui il motore (context.xml) }
    property SchedeTecniche: TSchedaTecnicaDao read FSchedeTecniche write FSchedeTecniche;
  end;

implementation

uses
  SysUtils, Generics.Collections, prodottomodel, elencomodel;

procedure TEtichettaController.Get;
var
  Nome: string;
  Numeri: TList<Int>;
  Elenco: TElenco;
  Prodotto: TProdotto;
  Indice: Int;
begin
  Nome := LowerCase(Trim(QueryString('nome')));
  Numeri := SchedeTecniche.ConEtichetta(Nome);
  Elenco := TElenco(Bean('Elenco'));
  for Indice := 0 to Numeri.Count - 1 do
  begin
    { il prodotto come lo mostra il negozio (col prezzo di oggi); uno fuori vendita non c'è }
    Prodotto := Prodotti.Trova(Numeri[Indice], '', '');
    if Prodotto <> nil then
      Elenco.Aggiungi(Prodotto);
  end;
  if Elenco.Conta = 0 then
  begin
    NonTrovata();
    Exit;
  end;
  Elenco.ImpostaPagine(Elenco.Conta, 1);
  Elenco.Titolo := Nome;
  Sito().Canonico := '/etichetta/' + Nome;
  Mostra('Etichetta: ' + Nome, 'etichetta');
end;

end.
