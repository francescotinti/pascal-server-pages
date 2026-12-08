unit CarrelloController;

{ GET /carrello mostra il carrello; POST /carrello lo cambia (aggiungi, cambia, togli) e
  reindirizza: ricaricare la pagina non invia di nuovo il modulo. }

{$mode objfpc}{$H+}

interface

uses
  BaseController;

type
  TCarrelloController = class(TBottegaController)
  protected
    procedure Get; override;
    procedure Post; override;
  end;

implementation

uses
  CarrelloModel;

procedure TCarrelloController.Get;
begin
  Carrelli.Carica(TCarrello(Bean('Carrello')), TestoCarrello);
  Mostra('Carrello', 'carrello');
end;

procedure TCarrelloController.Post;
var
  Azione, Avviso: string;
  Id: Integer;
begin
  Azione := Form('azione');
  Id := Intero('id', 0);
  Avviso := '';
  if Azione = 'aggiungi' then
    Avviso := Metti(Id, Intero('quanti', 1), True)
  else if Azione = 'cambia' then
    Avviso := Metti(Id, Intero('quanti', 1), False)
  else if Azione = 'togli' then
    SetSession('carrello', CarrelloImposta(TestoCarrello, Id, 0));
  if Avviso <> '' then
    SetSession('avviso', Avviso);
  Redirect('/carrello');
end;

end.
