{ POST /api/carrello  — «aggiungi al carrello» per JavaScript: risponde JSON invece di una vista. }
unit carrelloapicontroller;

interface

uses
  basecontroller;

type
  TCarrelloApiController = class(TOfficinaController)
  protected
    procedure Post; override;
    { il token lo controlla Post, per rispondere in JSON anche quando manca }
    function PostNeedsToken: Boolean; override;
  end;

implementation

uses
  SysUtils, pspjson, carrellomodel;

function TCarrelloApiController.PostNeedsToken: Boolean;
begin
  Result := False;
end;

procedure TCarrelloApiController.Post;
var
  Avviso: string;
  Risposta: TPspJsonObject;
begin
  Risposta := TPspJsonObject.Create();
  if not CsrfValid() then
  begin
    Status(403, 'Forbidden');
    Risposta.AddText('errore', 'token non valido');
    Json(Risposta.Text());
    Exit;
  end;
  Avviso := Metti(Intero('id', 0), Intero('quanti', 1), True);
  Risposta.AddInteger('pezzi', CarrelloPezzi(TestoCarrello()));
  Risposta.AddText('avviso', Avviso);
  Json(Risposta.Text());
end;

end.
