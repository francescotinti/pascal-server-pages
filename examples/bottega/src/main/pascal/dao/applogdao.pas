{ Le righe dei registri del programma finite nella base (tabella app_logs): le scrive l'appender
  Database dei registri, da una connessione sua; qui si leggono, dalle più recenti, e si tolgono
  le più vecchie. L'elenco a pagine è una ricerca per esempio del DAO generico. }
unit applogdao;

interface

uses
  SysUtils, Generics.Collections, pspbean, psporm, psptable, applogmodel;

type
  TAppLogDao = class(TPspEntityDao)
  protected
    function NewEntity: TPspBean; override;
    { dalla più recente }
    procedure DefaultOrder(Into: TPspExample); override;
  public
    { La pagina che la tabella sta mostrando, aggiunta a Righe; il totale va nella tabella.
      Livello restringe l'elenco se non è vuoto: WARN, ERROR, FATAL. }
    procedure Pagina(const Livello: string; Tabella: TPspTable; Righe: TList<TPspBean>);
    { Toglie le righe più vecchie: restano al più le ultime Righe (lo chiama il lavoro notturno,
      TLogCleanupJob). }
    procedure TieniLeUltime(Righe: Int);
  end;

implementation

function TAppLogDao.NewEntity: TPspBean;
begin
  Result := TAppLog.Create();
end;

procedure TAppLogDao.DefaultOrder(Into: TPspExample);
begin
  Into.OrderByDescending('Id');
end;

procedure TAppLogDao.Pagina(const Livello: string; Tabella: TPspTable; Righe: TList<TPspBean>);
var
  Cercato: TAppLog;
begin
  { un esempio: le righe che hanno questo livello; vuoto vuol dire «tutte» }
  Cercato := TAppLog.Create();
  Cercato.Level := Livello;
  FindForTable(TPspExample.Create(Cercato), Tabella, Righe);
end;

procedure TAppLogDao.TieniLeUltime(Righe: Int);
begin
  { il massimo in una tabella derivata: MySQL non lascia leggere, in una sottoquery, la tabella da cui si cancella }
  Db().Prepare(Plan().Database, 'delete from app_logs where id <= (select last_id from (select max(id) as last_id from app_logs) as latest) - :righe');
  Db().ParamInteger('righe', Righe);
  Db().Execute();
end;

end.
