unit GrazieController;

{ GET /grazie/{codice}  — l'ordine appena concluso. }

{$mode objfpc}{$H+}

interface

uses
  BaseController;

type
  TGrazieController = class(TBottegaController)
  protected
    procedure Get; override;
  end;

implementation

uses
  Variants, OrdineModel;

{ L'ordine si mostra solo alla sessione che lo ha concluso: il codice è prevedibile. }
procedure TGrazieController.Get;
var
  Codice: string;
begin
  Codice := QueryString('codice');
  if (Codice = '') or (VarToStr(GetSession('ordine')) <> Codice) or
    not Ordini.Trova(Codice, TOrdine(Bean('Ordine'))) then
  begin
    NonTrovata;
    Exit;
  end;
  Mostra('Grazie!', 'grazie');
end;

end.
