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
  SysUtils, CarrelloModel;

function Json(const S: string): string;
var
  I: Integer;
begin
  Result := '"';
  for I := 1 to Length(S) do
    case S[I] of
      '"': Result := Result + '\"';
      '\': Result := Result + '\\';
      #0..#31: Result := Result + '\u' + IntToHex(Ord(S[I]), 4);
      '<': Result := Result + '<';
    else
      Result := Result + S[I];
    end;
  Result := Result + '"';
end;

function TCarrelloApiController.PostNeedsToken: Boolean;
begin
  Result := False;
end;

procedure TCarrelloApiController.Post;
var
  Avviso: string;
begin
  ContentType('application/json; charset=utf-8');
  if not CsrfValid then
  begin
    Status(403, 'Forbidden');
    Write('{"errore":"token non valido"}');
    Exit;
  end;
  Avviso := Metti(Intero('id', 0), Intero('quanti', 1), True);
  Write('{"pezzi":' + IntToStr(CarrelloPezzi(TestoCarrello)) + ',"avviso":' + Json(Avviso) + '}');
end;

end.
