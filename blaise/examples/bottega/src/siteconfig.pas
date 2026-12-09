{ La configurazione del sito: quali oggetti vedono le viste, e quale controller risponde a
  quale indirizzo. È l'unico posto dove i pezzi si conoscono fra loro. Gli indirizzi
  dell'area riservata che qui mancano (prodotti, categorie, utenti, registro, recupero della
  parola) e /sitemap.xml, /robots.txt non sono ancora portati: rispondono 404. }
unit siteconfig;

interface

procedure RegisterModels;
procedure RegisterControllers;

implementation

uses
  pspbean,
  testatainterceptor, listinocontroller,
  adminguard, adminaccesscontroller, adminordinicontroller,
  homecontroller, categoriacontroller, prodottocontroller, carrellocontroller,
  carrelloapicontroller, checkoutcontroller, confermacontroller, graziecontroller,
  fotocontroller, nontrovatacontroller;

{ Il nome è quello con cui le viste trovano l'oggetto; la classe si indica per nome (il suo
  collegamento lo scrive il generatore, in bottegabeans). Le classi che altri oggetti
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
  pezzi rimasto. I file veri di www/ (stile.css, bottega.js) hanno comunque la precedenza. }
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
  PspBeans().AddController('/admin/entra', TAdminEntraController);
  PspBeans().AddController('/admin/esci', TAdminEsciController);
  PspBeans().AddController('/admin/ordini', TAdminOrdiniController);
  PspBeans().AddController('/admin/ordini/{codice}', TAdminOrdineController);
  { non ancora portati: 404, ma dietro la guardia come gli altri indirizzi dell'area riservata
    (quelli di due pezzi, come /admin/prodotti, li prende già l'indirizzo qui sotto) }
  PspBeans().AddController('/admin/prodotti/{id}', TNonTrovataController);
  PspBeans().AddController('/admin/categorie/{id}', TNonTrovataController);
  PspBeans().AddController('/admin/utenti/{id}', TNonTrovataController);
  PspBeans().AddController('/admin/reimposta/{token}', TNonTrovataController);
  PspBeans().AddController('/{cat}/{slug}', TProdottoController);
  PspBeans().AddController('/{altro}', TNonTrovataController);
end;

end.
