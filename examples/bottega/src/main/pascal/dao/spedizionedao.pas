{ Paesi serviti, zone di consegna, tariffe. Le tariffe sono un'entità (TTariffa) letta con l'ORM;
  i paesi restano SQL scritto: la loro chiave è il codice, un testo, e l'ORM vuole un numero. }
unit spedizionedao;

interface

uses
  SysUtils, Generics.Collections, pspbean, psporm, basedao, carrellomodel, opzionimodel, tariffamodel;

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
  Chili, Costo, Indice: Int;
  Trovate: TList<TPspBean>;
  Tariffa: TTariffa;
begin
  Chili := (Carrello.PesoG + 999) div 1000;
  Trovate := TList<TPspBean>.Create();
  PspEntitySession(Db()).CreateQuery('from TTariffa t where t.Zona = :zona order by t.BaseCent').SetText('zona', Zona).List(Trovate);
  for Indice := 0 to Trovate.Count - 1 do
  begin
    Tariffa := TTariffa(Trovate[Indice]);
    Costo := Tariffa.BaseCent;
    if Chili > 1 then
      Inc(Costo, (Chili - 1) * Tariffa.KgCent);
    if (Tariffa.GratisDaCent > 0) and (Carrello.Subtotale >= Tariffa.GratisDaCent) then
      Costo := 0;
    Opzioni.Aggiungi(Tariffa.Codice, Tariffa.Nome, Tariffa.Descrizione, Costo);
  end;
end;

end.
