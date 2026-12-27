{ GET /grazie/(codice)  — l'ordine appena concluso. }
unit graziecontroller;

interface

uses
  basecontroller;

type
  TGrazieController = class(TBottegaController)
  protected
    procedure Get; override;
  end;

implementation

uses
  ordinemodel;

{ L'ordine si mostra solo alla sessione che lo ha concluso: il codice è prevedibile. }
procedure TGrazieController.Get;
var
  Codice: string;
  Trovato: TOrdine;
begin
  Codice := QueryString('codice');
  Trovato := nil;
  if (Codice <> '') and (SessionText('ordine') = Codice) then
    Trovato := Ordini.Trova(Codice);
  if Trovato = nil then
  begin
    NonTrovata();
    Exit;
  end;
  TRicevuta(Bean('Ricevuta')).Imposta(Trovato);
  Mostra('Grazie!', 'grazie');
end;

end.
