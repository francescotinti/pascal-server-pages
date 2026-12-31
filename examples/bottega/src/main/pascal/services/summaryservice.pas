{ Il riepilogo delle vendite dell'area riservata (/admin/riepilogo): tre letture su classi diverse
  (ordini, categorie, prodotti), scritte nel linguaggio di query dell'ORM e fatte dalla sessione
  delle entità. Stanno in un metodo solo, in una transazione di sola lettura: i tre conti vedono la
  base nello stesso momento, e una scrittura lì dentro sarebbe rifiutata. In Spring è uno @Service
  con @Transactional(readOnly = true). Nel file del sito: <bean id="summaryService"
  class="TSummaryService"/>; va creato da lì, perché fatto a mano non avrebbe la transazione. }
unit summaryservice;

interface

uses
  pspbean, salessummarymodel;

type
  TSummaryService = class(TPspService)
  public
    { Riempie il riepilogo, che deve arrivare vuoto. }
    [Transactional('read-only, db=bottega')]
    procedure ReadSales(Summary: TSalesSummary); virtual;
  end;

implementation

uses
  Generics.Collections, psporm;

const
  UNSOLD_SHOWN = 20;
  { gli ordini veri: uno senza codice non è mai stato concluso (come in TOrdineDao.PerTabella), e
    quello dei dati dimostrativi non l'ha fatto nessuno. 'demo' è ciò che sta nella colonna, il nome
    di soDimostrativo: scritto così e non con TStatoOrdine.NameOf, che chiamato da questa unità
    ferma il compilatore («No matching overload for '__enumname…'»: lo chiama già
    adminordinicontroller, che questa unità non usa) }
  REAL_ORDERS = 'o.Codice is not null and o.Stato <> ''demo''';
  { i prodotti che non stanno in nessuna riga di un ordine vero }
  UNSOLD = 'from TProdotto p where not exists (from TRigaOrdine r where r.ProdottoId = p.id '
    + 'and r.OrdineId in (select o.id from TOrdine o where ' + REAL_ORDERS + '))';

procedure TSummaryService.ReadSales(Summary: TSalesSummary);
var
  Entities: TPspEntitySession;
  Found: TList<TPspRow>;
  Position: Int;
begin
  Entities := PspEntitySession(Db());

  Found := TList<TPspRow>.Create();
  Entities.CreateQuery('select o.Stato, count(o), sum(o.TotaleCent) from TOrdine o where ' + REAL_ORDERS
    + ' group by o.Stato order by o.Stato').Rows(Found);
  for Position := 0 to Found.Count - 1 do
    Summary.AddStatus(Found[Position].AsText(0), Int(Found[Position].AsInteger(1)), Int(Found[Position].AsInteger(2)));

  { una sottoquery per il conto, e non una join con group by: una categoria vuota resta, con zero }
  Found := TList<TPspRow>.Create();
  Entities.CreateQuery('select c.Nome, (select count(*) from TProdotto p where p.CategoriaId = c.id) '
    + 'from TCategoria c order by c.Ordine, c.id').Rows(Found);
  for Position := 0 to Found.Count - 1 do
    Summary.AddCategory(Found[Position].AsText(0), Int(Found[Position].AsInteger(1)));

  { quanti sono in tutto, e i primi per nome: due valori, senza leggere i prodotti interi }
  Summary.UnsoldTotal := Int(Entities.CreateQuery(UNSOLD).Count());
  Found := TList<TPspRow>.Create();
  Entities.CreateQuery('select p.id, p.Nome ' + UNSOLD + ' order by p.Nome, p.id').SetMax(UNSOLD_SHOWN).Rows(Found);
  for Position := 0 to Found.Count - 1 do
    Summary.AddUnsold(Int(Found[Position].AsInteger(0)), Found[Position].AsText(1));
end;

end.
