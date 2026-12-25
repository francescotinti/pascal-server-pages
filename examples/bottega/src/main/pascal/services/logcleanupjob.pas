{ Un lavoro in sottofondo scritto dal sito: ogni notte toglie da app_logs (gli avvisi e gli errori
  dei registri finiti nella base, che si leggono in /admin/errori) le righe più vecchie, e ne
  tiene le ultime Keep. Senza, la tabella cresce finché il programma vive. Nel file del sito:
  <job id="logCleanup" class="TLogCleanupJob" at="03:40">. È lo @Scheduled di Spring: il server ne
  crea uno a ogni giro, fuori dalle richieste, coi suoi DAO (niente sessione, niente modulo). }
unit logcleanupjob;

interface

uses
  SysUtils, pspbean, applogdao;

type
  TLogCleanupJob = class(TPspJob)
  private
    FAppLogs: TAppLogDao;
    FKeep: Int;
  public
    procedure Run; override;
  published
    property AppLogs: TAppLogDao read FAppLogs write FAppLogs;
    { quante righe restano: lo dice il file del sito }
    property Keep: Int read FKeep write FKeep;
  end;

implementation

procedure TLogCleanupJob.Run;
begin
  if FKeep < 1 then
    raise Exception.Create('Keep dice quante righe restano: almeno una');
  FAppLogs.TieniLeUltime(FKeep);
end;

end.
