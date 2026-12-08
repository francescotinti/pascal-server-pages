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

function Html(const Testo: string): string;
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
