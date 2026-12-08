unit SitemapController;

{ Per i motori di ricerca: l'elenco degli indirizzi del negozio e le zone da non visitare. }

{$mode objfpc}{$H+}

interface

uses
  BaseController;

type
  { /sitemap.xml: home, listino, categorie e prodotti, con indirizzi assoluti. Esiste solo se
    chi avvia il server ha detto come si chiama il sito da fuori (--public-url). }
  TSitemapController = class(TBottegaController)
  private
    procedure Voce(const Percorso: string);
  protected
    procedure Get; override;
  end;

  { /robots.txt: le zone che non interessano ai motori e, se si può, dove sta la sitemap. }
  TRobotsController = class(TBottegaController)
  protected
    procedure Get; override;
  end;

implementation

uses
  ModelBase, ElencoModel;

const
  { ben oltre il catalogo di una bottega; una sitemap ne ammette 50 000 }
  PRODOTTI_MASSIMI = 40000;

procedure TSitemapController.Voce(const Percorso: string);
begin
  Write('<url><loc>' + Html(PublicUrl + '/' + Percorso) + '</loc></url>' + LineEnding);
end;

procedure TSitemapController.Get;
var
  Trovati: TElenco;
  Indice: Integer;
begin
  if PublicUrl = '' then
  begin
    NonTrovata;
    Exit;
  end;
  ContentType('application/xml; charset=utf-8');
  Write('<?xml version="1.0" encoding="UTF-8"?>' + LineEnding);
  Write('<urlset xmlns="http://www.sitemaps.org/schemas/sitemap/0.9">' + LineEnding);
  Voce('');
  Voce('listino');
  Categorie.Carica(Sito);
  for Indice := 0 to Sito.Categorie - 1 do
    Voce('categoria/' + Sito.Categoria(Indice).Slug);
  Trovati := TElenco(Bean('Elenco'));
  Prodotti.Listino('nome', False, 0, PRODOTTI_MASSIMI, Trovati);
  for Indice := 0 to Trovati.Conta - 1 do
    Voce(Trovati.Voce(Indice).Indirizzo);
  Write('</urlset>' + LineEnding);
end;

procedure TRobotsController.Get;
begin
  ContentType('text/plain; charset=utf-8');
  Write('User-agent: *' + LineEnding);
  Write('Disallow: /admin' + LineEnding);
  Write('Disallow: /carrello' + LineEnding);
  Write('Disallow: /checkout' + LineEnding);
  Write('Disallow: /conferma' + LineEnding);
  Write('Disallow: /grazie' + LineEnding);
  Write('Disallow: /api' + LineEnding);
  if PublicUrl <> '' then
    Write('Sitemap: ' + PublicUrl + '/sitemap.xml' + LineEnding);
end;

end.
