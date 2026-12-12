{ Paesi serviti, zone di consegna, tariffe. }
unit spedizionedao;

interface

uses
  SysUtils, basedao, carrellomodel, opzionimodel;

type
  TSpedizioneDao = class(TBaseDao)
  public
    { Zona di consegna: dal paese, e per l'Italia dalla provincia (le isole hanno tariffe
      proprie). '' se il paese non è servito. }
    function ZonaDi(const Paese, Provincia: string): string;
    procedure Paesi(Opzioni: TOpzioni);
    { Le tariffe della zona col costo già calcolato per questo carrello: base, più un tanto per
      ogni chilo oltre il primo, gratis sopra una soglia di spesa. }
    procedure Tariffe(const Zona: string; Carrello: TCarrello; Opzioni: TOpzioni);
  end;

implementation

const
  ISOLE = ' AG CL CT EN ME PA RG SR TP CA NU OR SS SU ';

function TSpedizioneDao.ZonaDi(const Paese, Provincia: string): string;
begin
  Result := '';
  Db().Prepare(BASE, 'select zona from paesi where codice = :c');
  Db().ParamText('c', Paese);
  if not Db().EOF() then
    Result := Db().Field('zona');
  if (Result = 'IT') and (Length(Provincia) = 2) and (Pos(' ' + UpperCase(Provincia) + ' ', ISOLE) >= 0) then
    Result := 'IT-ISOLE';
end;

procedure TSpedizioneDao.Paesi(Opzioni: TOpzioni);
begin
  Db().Prepare(BASE, 'select codice, nome from paesi order by zona, nome');
  while not Db().EOF() do
  begin
    Opzioni.Aggiungi(Db().Field('codice'), Db().Field('nome'), '', 0);
    Db().Next();
  end;
end;

procedure TSpedizioneDao.Tariffe(const Zona: string; Carrello: TCarrello; Opzioni: TOpzioni);
var
  Chili, Costo: Int;
begin
  Chili := (Carrello.PesoG + 999) div 1000;
  Db().Prepare(BASE, 'select codice, nome, descrizione, base_cent, kg_cent, gratis_da_cent from tariffe where zona = :z order by base_cent');
  Db().ParamText('z', Zona);
  while not Db().EOF() do
  begin
    Costo := Int(Db().FieldInt('base_cent'));
    if Chili > 1 then
      Inc(Costo, (Chili - 1) * Int(Db().FieldInt('kg_cent')));
    if (Int(Db().FieldInt('gratis_da_cent')) > 0) and (Carrello.Subtotale >= Int(Db().FieldInt('gratis_da_cent'))) then
      Costo := 0;
    Opzioni.Aggiungi(Db().Field('codice'), Db().Field('nome'), Db().Field('descrizione'), Costo);
    Db().Next();
  end;
end;

end.
