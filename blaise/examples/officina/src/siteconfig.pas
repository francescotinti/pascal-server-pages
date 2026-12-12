{ La configurazione del sito: quali oggetti vedono le viste, e quale controller risponde a
  quale indirizzo. È l'unico posto dove i pezzi si conoscono fra loro. }
unit siteconfig;

interface

procedure RegisterModels;
procedure RegisterControllers;

implementation

uses
  pspbean,
  testatainterceptor, listinocontroller,
  adminguard, adminaccesscontroller, adminrecuperocontroller, adminordinicontroller, adminprodotticontroller,
  admincategoriecontroller, adminregistrocontroller, adminutenticontroller,
  homecontroller, categoriacontroller, prodottocontroller, carrellocontroller,
  carrelloapicontroller, checkoutcontroller, confermacontroller, graziecontroller,
  fotocontroller, sitemapcontroller, nontrovatacontroller;

{ Il nome è quello con cui le viste trovano l'oggetto; la classe si indica per nome (il suo
  collegamento lo scrive il generatore, in officinabeans). Le classi che altri oggetti
  restituiscono (AddClass) vanno registrate prima di chi le nomina. }
procedure RegisterModels;
begin
  PspBeans().AddClass('TProdotto');
  PspBeans().AddClass('TCategoria');
  PspBeans().AddClass('TRiga');
  PspBeans().AddClass('TElenco');
  PspBeans().Add('Sito', 'TSito');
  PspBeans().Add('Home', 'THome');
  PspBeans().Add('Elenco', 'TElenco');
  PspBeans().Add('Scheda', 'TScheda');
  PspBeans().Add('Carrello', 'TCarrello');
  { il modulo e la tabella sono quelli del motore: pspform, psptable }
  PspBeans().Add('Modulo', 'TPspForm');
  PspBeans().Add('Tabella', 'TPspTable');
  PspBeans().Add('Paesi', 'TOpzioni');
  PspBeans().Add('Tariffe', 'TOpzioni');
  PspBeans().Add('Pagamenti', 'TOpzioni');
  PspBeans().Add('Ordine', 'TOrdine');
  { chi è entrato nell'area riservata (lo riempie la guardia) e i ruoli fra cui scegliere }
  PspBeans().Add('Utente', 'TUtente');
  PspBeans().Add('Ruoli', 'TOpzioni');
end;

{ L'ordine conta: fra i modelli vince il primo, e /(cat)/(slug) prende ogni indirizzo di due
  pezzi rimasto. I file veri di www/ (stile.css, officina.js) hanno comunque la precedenza. }
procedure RegisterControllers;
begin
  { attorno a ogni controller: prepara la testata per la vista scelta }
  PspBeans().AddInterceptor(TTestataInterceptor);
  { solo sotto /admin: chi non è entrato va alla pagina d'accesso; il ruolo lo guarda poi
    TAdminController, da cui derivano i controller di quell'area }
  PspBeans().AddInterceptorFor('/admin', TAdminGuard);
  PspBeans().AddController('/', THomeController);
  PspBeans().AddController('/categoria/{c}', TCategoriaController);
  PspBeans().AddController('/prodotto/{id}', TProdottoController);
  PspBeans().AddController('/carrello', TCarrelloController);
  PspBeans().AddController('/api/carrello', TCarrelloApiController);
  PspBeans().AddController('/listino', TListinoController);
  PspBeans().AddController('/checkout', TCheckoutController);
  PspBeans().AddController('/conferma', TConfermaController);
  PspBeans().AddController('/grazie/{codice}', TGrazieController);
  PspBeans().AddController('/foto/{id}/{n}', TFotoController);
  PspBeans().AddController('/foto/{id}/{n}/{taglia}', TFotoController);
  PspBeans().AddController('/sitemap.xml', TSitemapController);
  PspBeans().AddController('/robots.txt', TRobotsController);
  PspBeans().AddController('/admin/entra', TAdminEntraController);
  PspBeans().AddController('/admin/esci', TAdminEsciController);
  PspBeans().AddController('/admin/recupera', TAdminRecuperaController);
  PspBeans().AddController('/admin/reimposta/{token}', TAdminReimpostaController);
  PspBeans().AddController('/admin/ordini', TAdminOrdiniController);
  PspBeans().AddController('/admin/ordini/{codice}', TAdminOrdineController);
  PspBeans().AddController('/admin/prodotti', TAdminProdottiController);
  PspBeans().AddController('/admin/prodotti/{id}', TAdminProdottoController);
  PspBeans().AddController('/admin/categorie', TAdminCategorieController);
  PspBeans().AddController('/admin/categorie/{id}', TAdminCategoriaController);
  PspBeans().AddController('/admin/registro', TAdminRegistroController);
  PspBeans().AddController('/admin/utenti', TAdminUtentiController);
  PspBeans().AddController('/admin/utenti/{id}', TAdminUtenteController);
  PspBeans().AddController('/admin/profilo', TAdminProfiloController);
  PspBeans().AddController('/{cat}/{slug}', TProdottoController);
  PspBeans().AddController('/{altro}', TNonTrovataController);
end;

end.
