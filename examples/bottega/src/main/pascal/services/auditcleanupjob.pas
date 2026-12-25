{ Un lavoro in sottofondo: ogni notte toglie dal registro dell'area riservata (chi ha fatto che cosa,
  /admin/registro) le righe più vecchie, e ne tiene le ultime Keep. Prima lo faceva chi scriveva una
  riga, ogni duecento: ora la richiesta scrive soltanto. Nel file del sito:
  <job id="auditCleanup" class="TAuditCleanupJob" at="03:45">. }
unit auditcleanupjob;

interface

uses
  SysUtils, pspbean, registrodao;

type
  TAuditCleanupJob = class(TPspJob)
  private
    FRegistro: TRegistroDao;
    FKeep: Int;
  public
    procedure Run; override;
  published
    property Registro: TRegistroDao read FRegistro write FRegistro;
    { quante righe restano: lo dice il file del sito }
    property Keep: Int read FKeep write FKeep;
  end;

implementation

procedure TAuditCleanupJob.Run;
begin
  if FKeep < 1 then
    raise Exception.Create('Keep dice quante righe restano: almeno una');
  FRegistro.TieniLeUltime(FKeep);
end;

end.
