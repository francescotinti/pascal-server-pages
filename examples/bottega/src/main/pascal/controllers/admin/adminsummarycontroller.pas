{ GET /admin/riepilogo: il riepilogo delle vendite, per chi può vedere gli ordini (RuoloPuo in
  modelbase). Le letture le fa TSummaryService, in una transazione di sola lettura; qui si passa
  alla vista l'oggetto riempito. }
unit adminsummarycontroller;

interface

uses
  basecontroller, admincontroller, summaryservice;

type
  TAdminSummaryController = class(TAdminController)
  private
    FSummaryService: TSummaryService;
  protected
    procedure Get; override;
  published
    { il servizio: lo mette qui il motore, per tipo (context.xml) }
    property SummaryService: TSummaryService read FSummaryService write FSummaryService;
  end;

implementation

uses
  salessummarymodel;

procedure TAdminSummaryController.Get;
begin
  SummaryService.ReadSales(TSalesSummary(Bean('SalesSummary')));
  Mostra('Riepilogo', 'admin/riepilogo');
end;

end.
