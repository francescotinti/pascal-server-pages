unit CarrelloApiController;

{ POST /api/carrello  — «aggiungi al carrello» per JavaScript: risponde JSON invece di una vista. }

{$mode objfpc}{$H+}

interface

uses
  BaseController;

type
  TCarrelloApiController = class(TBottegaController)
  protected
    procedure Post; override;
    { il token lo controlla Post, per rispondere in JSON anche quando manca }
    function PostNeedsToken: Boolean; override;
  end;

implementation

uses
  SysUtils, fpjson, pspjson, CarrelloModel;

function TCarrelloApiController.PostNeedsToken: Boolean;
begin
  Result := False;
end;

procedure TCarrelloApiController.Post;
var
  Avviso: string;
begin
  if not CsrfValid then
  begin
    Status(403, 'Forbidden');
    Json(PspJsonText(TJSONObject.Create(['errore', 'token non valido'])));
    Exit;
  end;
  Avviso := Metti(Intero('id', 0), Intero('quanti', 1), True);
  Json(PspJsonText(TJSONObject.Create(['pezzi', CarrelloPezzi(TestoCarrello), 'avviso', Avviso])));
end;

end.
