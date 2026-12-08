unit BottegaConfig;

{ La configurazione del sito: quali oggetti vedono le viste, e quale controller risponde a
  quale indirizzo. È l'unico posto dove i pezzi si conoscono fra loro. }

{$mode objfpc}{$H+}

interface

procedure RegisterModels;
procedure RegisterControllers;

implementation

uses
  pspbean,
  ProdottoModel, CategoriaModel, RigaModel, ElencoModel, SitoModel, HomeModel, SchedaModel,
  CarrelloModel, OpzioniModel, ModuloModel, OrdineModel,
  HomeController, CategoriaController, ProdottoController, CarrelloController,
  CarrelloApiController, CheckoutController, ConfermaController, GrazieController,
  FotoController, NonTrovataController;

{ Il nome è quello con cui le viste trovano l'oggetto. Le classi che altri oggetti
  restituiscono (AddClass) vanno registrate prima di chi le nomina. }
procedure RegisterModels;
begin
  PspBeans.AddClass(TProdotto, nil);
  PspBeans.AddClass(TCategoria, nil);
  PspBeans.AddClass(TRiga, nil);
  PspBeans.AddClass(TElenco, TypeInfo(IElenco));
  PspBeans.Add('Sito', TSito, TypeInfo(ISito));
  PspBeans.Add('Home', THome, TypeInfo(IHome));
  PspBeans.Add('Elenco', TElenco, TypeInfo(IElenco));
  PspBeans.Add('Scheda', TScheda, TypeInfo(IScheda));
  PspBeans.Add('Carrello', TCarrello, TypeInfo(ICarrello));
  PspBeans.Add('Modulo', TModulo, TypeInfo(IModulo));
  PspBeans.Add('Paesi', TOpzioni, TypeInfo(IOpzioni));
  PspBeans.Add('Tariffe', TOpzioni, TypeInfo(IOpzioni));
  PspBeans.Add('Pagamenti', TOpzioni, TypeInfo(IOpzioni));
  PspBeans.Add('Ordine', TOrdine, TypeInfo(IOrdine));
end;

{ L'ordine conta: fra i modelli vince il primo, e /{cat}/{slug} prende ogni indirizzo di due
  pezzi rimasto. I file veri di www/ (stile.css, bottega.js) hanno comunque la precedenza. }
procedure RegisterControllers;
begin
  PspBeans.AddController('/', THomeController);
  PspBeans.AddController('/categoria/{c}', TCategoriaController);
  PspBeans.AddController('/prodotto/{id}', TProdottoController);
  PspBeans.AddController('/carrello', TCarrelloController);
  PspBeans.AddController('/api/carrello', TCarrelloApiController);
  PspBeans.AddController('/checkout', TCheckoutController);
  PspBeans.AddController('/conferma', TConfermaController);
  PspBeans.AddController('/grazie/{codice}', TGrazieController);
  PspBeans.AddController('/foto/{id}/{n}', TFotoController);
  PspBeans.AddController('/{cat}/{slug}', TProdottoController);
  PspBeans.AddController('/{altro}', TNonTrovataController);
end;

end.
