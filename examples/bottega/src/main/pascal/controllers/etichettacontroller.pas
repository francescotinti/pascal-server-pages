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
  SysUtils, Generics.Collections, psporm, prodottomodel, elencomodel, schedatecnicamodel;

procedure TEtichettaController.Get;
var
  Nome: string;
  Etichetta: TEtichetta;
  Numeri: TList<Int>;
  Elenco: TElenco;
begin
  Nome := LowerCase(Trim(QueryString('nome')));
  { la sessione delle entità (la Session di Hibernate): una query su una classe qualsiasi, senza
    passare dal suo DAO. Il valore entra come parametro }
  Etichetta := TEtichetta(SchedeTecniche.Session().CreateQuery('from TEtichetta e where e.Nome = :nome').SetText('nome', Nome).First());
  if Etichetta = nil then
  begin
    NonTrovata();
    Exit;
  end;
  Numeri := SchedeTecniche.ConEtichetta(Etichetta.Nome);
  Elenco := TElenco(Bean('Elenco'));
  { i prodotti come li mostra il negozio (col prezzo di oggi), tutti in una lettura; uno fuori
    vendita non c'è }
  Prodotti.ConNumeri(Numeri, Elenco);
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
