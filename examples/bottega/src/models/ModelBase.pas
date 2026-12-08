unit ModelBase;

{ Ciò che i modelli hanno in comune: il nome della base, le costanti del negozio, due funzioni.
  I prezzi sono interi in centesimi, IVA inclusa. }

{$mode objfpc}{$H+}

interface

uses
  SysUtils, pspdb;

const
  BASE = 'bottega';
  IVA = 22;
  PER_PAGINA = 9;
  CONTRASSEGNO_CENT = 390;

function Oggi: string;
function Html(const S: string): string;
{ Zona di consegna: dal paese, e per l'Italia dalla provincia (le isole hanno tariffe proprie).
  '' se il paese non è servito. }
function ZonaDi(Db: TPspDbSession; const Paese, Provincia: string): string;

implementation

const
  ISOLE = ' AG CL CT EN ME PA RG SR TP CA NU OR SS SU ';

function Oggi: string;
begin
  Result := FormatDateTime('yyyy-mm-dd', Now);
end;

function Html(const S: string): string;
begin
  Result := StringReplace(S, '&', '&amp;', [rfReplaceAll]);
  Result := StringReplace(Result, '<', '&lt;', [rfReplaceAll]);
  Result := StringReplace(Result, '>', '&gt;', [rfReplaceAll]);
  Result := StringReplace(Result, '"', '&quot;', [rfReplaceAll]);
end;

function ZonaDi(Db: TPspDbSession; const Paese, Provincia: string): string;
begin
  Result := '';
  Db.Prepare(BASE, 'select zona from paesi where codice = :c');
  Db.Param('c', Paese);
  if not Db.EOF then
    Result := Db.Field('zona');
  if (Result = 'IT') and (Length(Provincia) = 2) and (Pos(' ' + UpperCase(Provincia) + ' ', ISOLE) > 0) then
    Result := 'IT-ISOLE';
end;

end.
