{ GET /grazie/(codice)  — l'ordine appena concluso. }
unit graziecontroller;

interface

uses
  basecontroller;

type
  TGrazieController = class(TOfficinaController)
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
begin
  Codice := QueryString('codice');
  if (Codice = '') or (SessionText('ordine') <> Codice) or
    not Ordini().Trova(Codice, TOrdine(Bean('Ordine'))) then
  begin
    NonTrovata();
    Exit;
  end;
  Mostra('Grazie!', 'grazie');
end;

end.
