{ Paesi serviti, zone di consegna, tariffe: due entità lette con l'ORM, senza SQL scritto. Le
  tariffe (TTariffa) hanno una chiave numerica, i paesi (TPaese) il loro codice, un testo. }
unit spedizionedao;

interface

uses
  SysUtils, Generics.Collections, pspbean, psporm, basedao, carrellomodel, opzionimodel, tariffamodel, paesemodel;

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
var
  Trovato: TPaese;
begin
  Result := '';
  Trovato := nil;
  { per chiave: in Hibernate session.get(Paese.class, "IT") }
  if Paese <> '' then
    Trovato := TPaese(PspEntitySession(Db()).GetByText('TPaese', Paese));
  if Trovato <> nil then
    Result := Trovato.Zona;
  if (Result = 'IT') and (Length(Provincia) = 2) and (Pos(' ' + UpperCase(Provincia) + ' ', ISOLE) >= 0) then
    Result := 'IT-ISOLE';
end;

procedure TSpedizioneDao.Paesi(Opzioni: TOpzioni);
var
  Trovati: TList<TPspBean>;
  Indice: Int;
begin
  Trovati := TList<TPspBean>.Create();
  PspEntitySession(Db()).CreateQuery('from TPaese p order by p.Zona, p.Nome').List(Trovati);
  for Indice := 0 to Trovati.Count - 1 do
    Opzioni.Aggiungi(TPaese(Trovati[Indice]).Codice, TPaese(Trovati[Indice]).Nome, '', 0);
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
