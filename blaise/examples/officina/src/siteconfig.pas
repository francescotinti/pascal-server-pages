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
  fotocontroller, sitemapcontroller, gestoreerrori;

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
  { errori dei controller e indirizzi che non ci sono, per tutto il sito, in una classe sola }
  PspBeans().SetErrorHandler(TGestoreErrori);
  { solo sotto /admin: chi non è entrato va alla pagina d'accesso; il ruolo lo guarda poi
    TAdminController, da cui derivano i controller di quell'area }
  PspBeans().AddInterceptorFor('/admin', TAdminGuard);
  PspBeans().AddController('/', THomeController);
  PspBeans().AddController('/categoria/{c}', TCategoriaController);
  { più azioni in una classe: metodo, indirizzo, classe (per nome: il collegamento lo scrive il
    generatore, come per gli oggetti) e azione, cioè un suo metodo published }
  PspBeans().AddAction('GET', '/prodotto/{id}', 'TProdottoController', 'PerNumero');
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
  PspBeans().AddAction('GET', '/admin/ordini', 'TAdminOrdiniController', 'Elenco');
  PspBeans().AddAction('GET', '/admin/ordini/{codice}', 'TAdminOrdiniController', 'Scheda');
  PspBeans().AddAction('POST', '/admin/ordini/{codice}', 'TAdminOrdiniController', 'CambiaStato');
  PspBeans().AddAction('GET', '/admin/prodotti', 'TAdminProdottiController', 'Elenco');
  PspBeans().AddAction('POST', '/admin/prodotti', 'TAdminProdottiController', 'Rigenera');
  { «nuovo» prima di (id): fra i modelli vince il primo registrato che corrisponde }
  PspBeans().AddAction('GET', '/admin/prodotti/nuovo', 'TAdminProdottiController', 'Nuovo');
  PspBeans().AddAction('POST', '/admin/prodotti/nuovo', 'TAdminProdottiController', 'Crea');
  PspBeans().AddAction('GET', '/admin/prodotti/{id}', 'TAdminProdottiController', 'Scheda');
  PspBeans().AddAction('POST', '/admin/prodotti/{id}', 'TAdminProdottiController', 'Cambia');
  PspBeans().AddAction('GET', '/admin/categorie', 'TAdminCategorieController', 'Elenco');
  PspBeans().AddAction('POST', '/admin/categorie', 'TAdminCategorieController', 'CreaOSposta');
  PspBeans().AddAction('GET', '/admin/categorie/{id}', 'TAdminCategorieController', 'Scheda');
  PspBeans().AddAction('POST', '/admin/categorie/{id}', 'TAdminCategorieController', 'SalvaOTogli');
  PspBeans().AddController('/admin/registro', TAdminRegistroController);
  PspBeans().AddAction('GET', '/admin/utenti', 'TAdminUtentiController', 'Elenco');
  PspBeans().AddAction('GET', '/admin/utenti/nuovo', 'TAdminUtentiController', 'Nuovo');
  PspBeans().AddAction('POST', '/admin/utenti/nuovo', 'TAdminUtentiController', 'Crea');
  PspBeans().AddAction('GET', '/admin/utenti/{id}', 'TAdminUtentiController', 'Scheda');
  PspBeans().AddAction('POST', '/admin/utenti/{id}', 'TAdminUtentiController', 'Modifica');
  PspBeans().AddAction('GET', '/admin/profilo', 'TAdminProfiloController', 'Vedi');
  PspBeans().AddAction('POST', '/admin/profilo', 'TAdminProfiloController', 'Cambia');
  PspBeans().AddAction('GET', '/{cat}/{slug}', 'TProdottoController', 'PerIndirizzo');end;

end.