unit pspjson;

{ JSON per le risposte dei controller, sopra fpjson (la libreria JSON di Free Pascal: nessuna
  dipendenza in più).

    Json(PspJsonOf(Carrello));                                   // le proprietà published
    Json(PspJsonText(TJSONObject.Create(['pezzi', 3, 'avviso', 'Ne restano 2'])));

  Per comporre a mano si usano le classi di fpjson (TJSONObject, TJSONArray); per leggere JSON,
  GetJSON della stessa libreria. }

{$mode objfpc}{$H+}

interface

uses
  SysUtils, fpjson, fpjsonrtti;

{ Il testo JSON, senza spazi, di un valore fpjson. Se FreeData è vero (così se non si dice
  nulla) il valore viene liberato: si può scrivere tutto in una riga. }
function PspJsonText(Data: TJSONData; FreeData: Boolean = True): string;
{ {"Nome":"…","Prezzo":5900,…}: le proprietà published dell'oggetto. }
function PspJsonOf(Source: TObject): string;

implementation

function PspJsonText(Data: TJSONData; FreeData: Boolean): string;
begin
  try
    Result := Data.FormatJSON([foSingleLineArray, foSingleLineObject, foSkipWhiteSpace]);
  finally
    if FreeData then
      Data.Free;
  end;
end;

function PspJsonOf(Source: TObject): string;
var
  Streamer: TJSONStreamer;
begin
  if Source = nil then
    Exit('null');
  Streamer := TJSONStreamer.Create(nil);
  try
    Result := PspJsonText(Streamer.ObjectToJSON(Source));
  finally
    Streamer.Free;
  end;
end;

end.
