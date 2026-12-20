{ Il corpo JSON di una richiesta (Content-Type: application/json) come campi: lo stesso posto dei
  campi di un modulo, così le pagine (Request.Form), i controller (Form) e gli argomenti delle
  azioni, anche gli oggetti TPspRequestData, lo leggono senza saperlo. È l'@RequestBody di Spring.

      "nome": "Ada", "quanti": 3, "attivo": true, "note": null, "righe": [1, 2]

      nome=Ada   quanti=3   attivo=true   righe=[1,2]      (note non c'è)

  Il corpo dev'essere un oggetto. Un testo passa com'è, un numero e un Boolean come sono scritti,
  null come un campo che manca; un oggetto o una lista dentro restano JSON, in forma compatta. }
unit pspjsonbody;

interface

uses
  SysUtils, StrUtils, Json.Types, Json.Reader, psphttp;

{ Vero se il tipo dichiarato dalla richiesta è JSON (application/json, anche con charset, e i
  tipi che finiscono per +json). }
function PspIsJsonType(const ContentType: string): Boolean;
{ Aggiunge a Fields i campi dell'oggetto Body. Falso, con il motivo in Problem, se Body non è
  JSON valido o non è un oggetto: allora Fields resta com'era. }
function PspJsonFields(const Body: string; Fields: TPspPairs; out Problem: string): Boolean;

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

function PspJsonFields(const Body: string; Fields: TPspPairs; out Problem: string): Boolean;
var
  Document, Member: TJSONData;
  Whole: TJSONObject;
  Index: Int;
begin
  Result := False;
  Problem := '';
  Document := nil;
  try
    Document := GetJSON(Body);
  except
    on E: Exception do
    begin
      Problem := 'il corpo non è JSON valido (' + E.Message + ')';
      Exit;
    end;
  end;
  if (Document = nil) or (Document.JSONType <> jtObject) then
  begin
    Problem := 'il corpo JSON dev''essere un oggetto: { "nome": valore, … }';
    Exit;
  end;
  Whole := TJSONObject(Document);
  for Index := 0 to Whole.Count - 1 do
  begin
    Member := Whole.ItemsByIndex[Index];
    case Member.JSONType of
      jtNull: ;
      jtString: Fields.Add(Whole.Names[Index], Member.AsString);
    else
      Fields.Add(Whole.Names[Index], Member.AsJSON());
    end;
  end;
  Result := True;
end;

end.
