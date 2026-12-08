unit FotoController;

{ GET /foto/{id}/{n}  — la foto di un prodotto: risponde un'immagine, senza vista. }

{$mode objfpc}{$H+}

interface

uses
  BaseController;

type
  TFotoController = class(TBottegaController)
  protected
    procedure Get; override;
  end;

implementation

uses
  SysUtils;

{ Le foto dei prodotti sono disegnate qui, come SVG, dal nome e dal colore del prodotto: il sito
  dimostrativo non porta con sé file di immagini. }
procedure TFotoController.Get;
var
  Id, NumeroFoto, Indice, Seme, Caricate: Integer;
  Nome, Colore, Punti: string;
begin
  Id := StrToIntDef(QueryString('id'), 0);
  NumeroFoto := StrToIntDef(QueryString('n'), 1);
  { le foto caricate dall'amministrazione, se ce ne sono, prendono il posto di quelle disegnate }
  Caricate := Fotografie.Quante(Id);
  if Caricate > 0 then
  begin
    if (NumeroFoto < 1) or (NumeroFoto > Caricate) then
      NumeroFoto := 1;
    if FotoCaricata(Id, NumeroFoto, QueryString('taglia')) <> '' then
    begin
      SendFile(FotoCaricata(Id, NumeroFoto, QueryString('taglia')));
      Exit;
    end;
  end;
  if (NumeroFoto < 1) or (NumeroFoto > 4) then
    NumeroFoto := 1;
  if not Prodotti.PerFoto(Id, Nome, Colore) then
  begin
    NotFound;
    ContentType('text/plain; charset=utf-8');
    Write('Nessuna foto.');
    Exit;
  end;
  { il colore viene dalla base, ma finisce in un attributo: solo #rrggbb }
  if (Length(Colore) <> 7) or (Colore[1] <> '#') then
    Colore := '#888888';
  for Indice := 2 to 7 do
    if not (Colore[Indice] in ['0'..'9', 'a'..'f', 'A'..'F']) then
      Colore := '#888888';
  ContentType('image/svg+xml');
  Write('<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 600 600" width="600" height="600">');
  Write('<rect width="600" height="600" fill="#f4f1ea"/>');
  Seme := Id * 7 + NumeroFoto * 13;
  case NumeroFoto of
    1: Write('<circle cx="300" cy="280" r="170" fill="' + Colore + '"/>');
    2: Write('<rect x="130" y="110" width="340" height="340" rx="36" fill="' + Colore + '" transform="rotate(' + IntToStr(Seme mod 20 - 10) + ' 300 280)"/>');
    3:
      begin
        Punti := '';
        for Indice := 0 to 5 do
          Punti := Punti + IntToStr(300 + Round(180 * Cos(Indice * Pi / 3 + Seme))) + ',' + IntToStr(280 + Round(180 * Sin(Indice * Pi / 3 + Seme))) + ' ';
        Write('<polygon points="' + Trim(Punti) + '" fill="' + Colore + '"/>');
      end;
  else
    for Indice := 0 to 2 do
      Write('<circle cx="' + IntToStr(180 + Indice * 120) + '" cy="' + IntToStr(220 + ((Seme + Indice * 37) mod 120)) + '" r="80" fill="' + Colore + '" opacity="0.7"/>');
  end;
  Nome := StringReplace(StringReplace(StringReplace(Nome, '&', '&amp;', [rfReplaceAll]), '<', '&lt;', [rfReplaceAll]), '>', '&gt;', [rfReplaceAll]);
  Write('<text x="300" y="540" text-anchor="middle" font-family="Georgia, serif" font-size="30" fill="#333">' + Nome + '</text>');
  Write('</svg>');
end;

end.
