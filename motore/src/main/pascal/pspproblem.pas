{ Gli errori per chi parla JSON: la risposta è un «problema» (RFC 9457, application/problem+json),
  come il ProblemDetail di Spring:

      "status": 404, "title": "Not Found", "detail": "/api/prodotti/99"

  Chi vuole JSON lo dice con l'intestazione Accept; se Accept non nomina né JSON né HTML (curl
  manda «*/*») vale il tipo del corpo che ha inviato. Un browser, che chiede text/html, riceve le
  pagine di sempre. }
unit pspproblem;

interface

uses
  SysUtils, StrUtils, Json.Types;

const
  PspProblemType = 'application/problem+json; charset=utf-8';

{ Vero se il tipo è JSON (application/json, anche con charset, e i tipi che finiscono per +json). }
function PspIsJsonType(const ContentType: string): Boolean;
{ Vero se chi ha fatto la richiesta si aspetta JSON: Accept e Content-Type sono le sue intestazioni. }
function PspWantsJson(const Accept, ContentType: string): Boolean;
{ Il nome inglese di uno stato, per la riga di stato e per «title». }
function PspProblemTitle(Status: Int): string;
{ Il corpo della risposta d'errore. }
function PspProblemJson(Status: Int; const Title, Detail: string): string;

implementation

function PspIsJsonType(const ContentType: string): Boolean;
var
  Kind: string;
  Semicolon: Int;
begin
  Kind := LowerCase(ContentType);
  Semicolon := Pos(';', Kind);
  if Semicolon >= 0 then
    Kind := Copy(Kind, 0, Semicolon);
  Kind := Trim(Kind);
  Result := (Kind = 'application/json') or (StartsStr('application/', Kind) and EndsStr('+json', Kind));
end;

function PspWantsJson(const Accept, ContentType: string): Boolean;
var
  Rest, Item: string;
  Comma: Int;
  SawHtml: Boolean;
begin
  Rest := LowerCase(Accept);
  SawHtml := False;
  while Rest <> '' do
  begin
    Comma := Pos(',', Rest);
    if Comma < 0 then
    begin
      Item := Rest;
      Rest := '';
    end
    else
    begin
      Item := Copy(Rest, 0, Comma);
      Rest := Copy(Rest, Comma + 1, Length(Rest) - Comma - 1);
    end;
    Item := Trim(Item);
    if PspIsJsonType(Item) then
      Exit(True);
    if StartsStr('text/html', Item) or StartsStr('application/xhtml', Item) then
      SawHtml := True;
  end;
  Result := (not SawHtml) and PspIsJsonType(ContentType);
end;

function PspProblemTitle(Status: Int): string;
begin
  case Status of
    400: Result := 'Bad Request';
    401: Result := 'Unauthorized';
    403: Result := 'Forbidden';
    404: Result := 'Not Found';
    405: Result := 'Method Not Allowed';
    409: Result := 'Conflict';
    413: Result := 'Payload Too Large';
    415: Result := 'Unsupported Media Type';
    422: Result := 'Unprocessable Content';
    429: Result := 'Too Many Requests';
    500: Result := 'Internal Server Error';
    503: Result := 'Service Unavailable';
  else
    Result := 'Error';
  end;
end;

function PspProblemJson(Status: Int; const Title, Detail: string): string;
var
  Problem: TJSONObject;
begin
  Problem := TJSONObject.Create();
  Problem.Add('status', Int64(Status));
  Problem.Add('title', Title);
  if Detail <> '' then
    Problem.Add('detail', Detail);
  Result := Problem.AsJSON();
end;

end.
