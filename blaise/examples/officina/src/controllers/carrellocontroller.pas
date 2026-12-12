{ GET /carrello mostra il carrello; POST /carrello lo cambia (aggiungi, cambia, togli) e
  reindirizza: ricaricare la pagina non invia di nuovo il modulo. }
unit carrellocontroller;

interface

uses
  basecontroller;

type
  TCarrelloController = class(TOfficinaController)
  protected
    procedure Get; override;
    procedure Post; override;
  end;

implementation

uses
  pspscript, carrellomodel;

procedure TCarrelloController.Get;
begin
  Carrelli().Carica(TCarrello(Bean('Carrello')), TestoCarrello());
  Mostra('Carrello', 'carrello');
end;

procedure TCarrelloController.Post;
var
  Azione, Avviso: string;
  Id: Int;
begin
  Azione := Form('azione');
  Id := Intero('id', 0);
  Avviso := '';
  if Azione = 'aggiungi' then
    Avviso := Metti(Id, Intero('quanti', 1), True)
  else if Azione = 'cambia' then
    Avviso := Metti(Id, Intero('quanti', 1), False)
  else if Azione = 'togli' then
    SetSession('carrello', PspText(CarrelloImposta(TestoCarrello(), Id, 0)));
  if Avviso <> '' then
    Flash('avviso', Avviso);
  Redirect('/carrello');
end;

end.
