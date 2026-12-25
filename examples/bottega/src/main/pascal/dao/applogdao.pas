{ Le righe dei registri del programma finite nella base (tabella app_logs): le scrive l'appender
  Database dei registri, da una connessione sua; qui si leggono, dalle più recenti, e si tolgono
  le più vecchie. }
unit applogdao;

interface

uses
  SysUtils, DateUtils, basedao;

type
  TAppLogDao = class(TBaseDao)
  public
    { Livello restringe l'elenco se non è vuoto: WARN, ERROR, FATAL. }
    function Quante(const Livello: string): Int;
    { Prepara una pagina; le righe si leggono poi una alla volta con Prossima. }
    procedure Elenco(const Livello: string; Salta, Righe: Int);
    { Quando è nell'ora del posto: «2026-12-23 18:05:09». }
    function Prossima(var Quando, Livello, Logger, Richiesta, Messaggio: string): Boolean;
    { Toglie le righe più vecchie: restano al più le ultime Righe (lo chiama il lavoro notturno,
      TLogCleanupJob). }
    procedure TieniLeUltime(Righe: Int);
  end;

implementation

function TAppLogDao.Quante(const Livello: string): Int;
begin
  Db().Prepare(BASE, 'select count(*) as n from app_logs where (:ogni_livello = 1 or level = :livello)');
  Db().ParamText('livello', Livello);
  Db().ParamInteger('ogni_livello', Ord(Livello = ''));
  Result := Int(Db().FieldInt('n'));
end;

procedure TAppLogDao.Elenco(const Livello: string; Salta, Righe: Int);
begin
  Db().Prepare(BASE, 'select logged_at, level, logger, request, message from app_logs ' +
    'where (:ogni_livello = 1 or level = :livello) order by id desc limit :n offset :da');
  Db().ParamText('livello', Livello);
  Db().ParamInteger('ogni_livello', Ord(Livello = ''));
  Db().ParamInteger('n', Righe);
  Db().ParamInteger('da', Salta);
end;

procedure TAppLogDao.TieniLeUltime(Righe: Int);
begin
  Db().Prepare(BASE, 'delete from app_logs where id <= (select max(id) from app_logs) - :righe');
  Db().ParamInteger('righe', Righe);
  Db().Execute();
end;

function TAppLogDao.Prossima(var Quando, Livello, Logger, Richiesta, Messaggio: string): Boolean;
var
  Momento: TDateTime;
begin
  Result := not Db().EOF();
  if not Result then
    Exit;
  Quando := '';
  if not Db().FieldIsNull('logged_at') and (Db().Field('logged_at') <> '') then
  begin
    Momento := Db().FieldInstant('logged_at').ToLocalDateTime(SystemOffset());
    Momento.Time.Nanosecond := 0;
    Quando := Momento.Date.ToString() + ' ' + Momento.Time.ToString();
  end;
  Livello := Db().Field('level');
  Logger := Db().Field('logger');
  Richiesta := Db().Field('request');
  Messaggio := Db().Field('message');
  Db().Next();
end;

end.
