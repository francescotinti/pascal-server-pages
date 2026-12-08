unit ModelBase;

{ Le regole del negozio che non dipendono dalla base di dati. I prezzi sono interi in centesimi,
  IVA inclusa. }

{$mode objfpc}{$H+}

interface

uses
  SysUtils;

const
  IVA = 22;
  PER_PAGINA = 9;
  CONTRASSEGNO_CENT = 390;

const
  { le misure in cui si salva una foto caricata: nome e lato più lungo, in punti }
  TAGLIE_FOTO: array[0..2] of string = ('mini', 'media', 'grande');
  LATI_FOTO: array[0..2] of Integer = (160, 600, 1200);
  { i tipi accettati, come li riconosce il motore dal contenuto, e l'estensione dell'originale }
  TIPI_FOTO: array[0..2] of string = ('image/jpeg', 'image/png', 'image/webp');
  ESTENSIONI_FOTO: array[0..2] of string = ('.jpg', '.png', '.webp');
  { gli stati che un ordine può avere, per chi amministra }
  STATI_ORDINE: array[0..4] of string = ('pagato', 'in attesa del bonifico', 'da pagare alla consegna',
    'spedito', 'annullato');

function Html(const Testo: string): string;
{ 1234 → «12,34», per un campo da modificare. }
function EuroSemplice(Centesimi: Integer): string;
{ «12», «12,5», «12,50» o «12.50» → 1200, 1250, 1250, 1250. Falso se non è un importo. }
function EuroInCentesimi(const Testo: string; out Centesimi: Integer): Boolean;
{ Una foto caricata si salva in tre misure, sempre JPEG: il nome del file di una misura
  ('prodotto-7-media.jpg'), e la misura valida più vicina a una parola qualsiasi. }
function NomeFoto(Id: Integer; const Taglia: string): string;
function TagliaFoto(const Parola: string): string;
{ Il file caricato, tenuto così com'è per poter rifare le misure: non viene mai servito.
  L'estensione viene dal tipo vero del file ('' se non è fra quelli accettati). }
function NomeOriginale(Id: Integer; const Estensione: string): string;
function EstensioneFoto(const Tipo: string): string;
{ 1234 → «12,34 €». }
function Euro(Centesimi: Integer): string;
{ Quanto costa in più quel modo di pagamento. }
function Supplemento(const Modo: string): Integer;
{ Come si chiama per il cliente una zona di consegna (IT, IT-ISOLE, UE, MONDO). }
function NomeZona(const Zona: string): string;

implementation

function Html(const Testo: string): string;
begin
  Result := StringReplace(Testo, '&', '&amp;', [rfReplaceAll]);
  Result := StringReplace(Result, '<', '&lt;', [rfReplaceAll]);
  Result := StringReplace(Result, '>', '&gt;', [rfReplaceAll]);
  Result := StringReplace(Result, '"', '&quot;', [rfReplaceAll]);
end;

function EuroSemplice(Centesimi: Integer): string;
begin
  Result := Format('%d,%.2d', [Centesimi div 100, Centesimi mod 100]);
end;

function EuroInCentesimi(const Testo: string; out Centesimi: Integer): Boolean;
var
  Intera, Decimale: string;
  Separatore, Posizione: Integer;
begin
  Centesimi := 0;
  Separatore := Pos(',', Testo);
  if Separatore = 0 then
    Separatore := Pos('.', Testo);
  if Separatore = 0 then
  begin
    Intera := Testo;
    Decimale := '00';
  end
  else
  begin
    Intera := Copy(Testo, 1, Separatore - 1);
    Decimale := Copy(Testo, Separatore + 1, 10);
    if Length(Decimale) = 1 then
      Decimale := Decimale + '0';
  end;
  Result := (Intera <> '') and (Length(Intera) <= 6) and (Length(Decimale) = 2);
  if not Result then
    Exit;
  for Posizione := 1 to Length(Intera) do
    if not (Intera[Posizione] in ['0'..'9']) then
      Exit(False);
  for Posizione := 1 to 2 do
    if not (Decimale[Posizione] in ['0'..'9']) then
      Exit(False);
  Centesimi := StrToInt(Intera) * 100 + StrToInt(Decimale);
end;

function NomeFoto(Id: Integer; const Taglia: string): string;
begin
  Result := 'prodotto-' + IntToStr(Id) + '-' + Taglia + '.jpg';
end;

function NomeOriginale(Id: Integer; const Estensione: string): string;
begin
  Result := 'originale-prodotto-' + IntToStr(Id) + Estensione;
end;

function EstensioneFoto(const Tipo: string): string;
var
  Indice: Integer;
begin
  Result := '';
  for Indice := 0 to High(TIPI_FOTO) do
    if Tipo = TIPI_FOTO[Indice] then
      Result := ESTENSIONI_FOTO[Indice];
end;

function TagliaFoto(const Parola: string): string;
var
  Indice: Integer;
begin
  for Indice := 0 to High(TAGLIE_FOTO) do
    if Parola = TAGLIE_FOTO[Indice] then
      Exit(Parola);
  Result := 'media';
end;

function Euro(Centesimi: Integer): string;
begin
  Result := Format('%d,%.2d €', [Centesimi div 100, Centesimi mod 100]);
end;

function Supplemento(const Modo: string): Integer;
begin
  if Modo = 'contrassegno' then
    Result := CONTRASSEGNO_CENT
  else
    Result := 0;
end;

function NomeZona(const Zona: string): string;
begin
  if Zona = 'IT' then Result := 'Italia'
  else if Zona = 'IT-ISOLE' then Result := 'Italia, isole'
  else if Zona = 'UE' then Result := 'Unione Europea'
  else Result := 'resto del mondo';
end;

end.
