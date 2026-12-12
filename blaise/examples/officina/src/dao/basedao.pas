{ Ciò che ogni DAO ha: la sessione della base di dati su cui lavora e, da TPspDao, la riga
  corrente messa in un model (MapRow), le transazioni (InTransaction) e gli errori della base
  in una forma sola (EPspDataError). I DAO sono l'unico posto dove c'è SQL; riempiono i model e
  non sanno nulla di richieste, sessioni e viste. }
unit basedao;

interface

uses
  SysUtils, pspformat, pspdao;

const
  { il nome della base, come è dato al server con --db=officina=… }
  BASE = 'officina';

type
  { Si crea con Create(Db): la sessione è quella della richiesta in corso (il Db del
    controller), e il DAO vive quanto lei. }
  TBaseDao = class(TPspDao)
  protected
    function Oggi: string;
  end;

implementation

function TBaseDao.Oggi: string;
begin
  Result := PspFormatDateTime('yyyy-mm-dd', PspNow());
end;

end.
