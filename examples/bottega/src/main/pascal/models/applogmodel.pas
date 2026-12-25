{ Una riga dei registri del programma finita nella base (tabella app_logs: la scrive l'appender
  Database dei registri). Le proprietà hanno il nome delle colonne, che sono in inglese come le
  vuole l'appender; la riga non va alle viste: la legge il controller dell'elenco. }
unit applogmodel;

interface

uses
  DateUtils, pspbean, pspmapping;

type
  TAppLog = class(TPspBean)
  private
    FId: Int;
    FLoggedAt: TInstant;
    FLevel, FLogger, FRequest, FMessage: string;
  public
    procedure Mapping(Into: TPspMapping); override;
    { Quando, nell'ora del posto: «2026-12-23 18:05:09»; '' se la riga non lo dice. }
    function Quando: string;
  published
    property Id: Int read FId write FId;
    property LoggedAt: TInstant read FLoggedAt write FLoggedAt;
    property Level: string read FLevel write FLevel;
    property Logger: string read FLogger write FLogger;
    property Request: string read FRequest write FRequest;
    property Message: string read FMessage write FMessage;
  end;

implementation

procedure TAppLog.Mapping(Into: TPspMapping);
begin
  Into.Table('app_logs');
end;

function TAppLog.Quando: string;
var
  Momento: TDateTime;
begin
  Result := '';
  if FLoggedAt.ToUnixMillis() = 0 then
    Exit;
  Momento := FLoggedAt.ToLocalDateTime(SystemOffset());
  Momento.Time.Nanosecond := 0;
  Result := Momento.Date.ToString() + ' ' + Momento.Time.ToString();
end;

end.
