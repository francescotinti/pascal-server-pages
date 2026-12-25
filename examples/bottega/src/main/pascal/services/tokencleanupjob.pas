{ Un lavoro in sottofondo: ogni notte toglie i token personali dell'API revocati, e quelli scaduti
  da più di Days giorni (PurgeTokens del motore, che finora girava solo quando qualcuno creava un
  token). Riceve TAccesso come un controller: fuori da una richiesta non c'è nessuno «entrato», ma
  la tabella dei token si lascia pulire. Nel file del sito:
  <job id="tokenCleanup" class="TTokenCleanupJob" at="03:50">. }
unit tokencleanupjob;

interface

uses
  SysUtils, pspbean, accessoadmin;

type
  TTokenCleanupJob = class(TPspJob)
  private
    FAccesso: TAccesso;
    FDays: Int;
  public
    procedure Run; override;
  published
    property Accesso: TAccesso read FAccesso write FAccesso;
    { da quanti giorni dev'essere scaduto un token per essere tolto }
    property Days: Int read FDays write FDays;
  end;

implementation

procedure TTokenCleanupJob.Run;
begin
  FAccesso.PurgeTokens(FDays);
end;

end.
