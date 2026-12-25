{ Un controllo dello stato di salute scritto dal sito: la cartella delle foto caricate (--uploads)
  deve lasciarsi scrivere, altrimenti il catalogo si vede ma nessuno carica più una foto. Lo
  interrogano GET /ready sulla porta di --status-port e la pagina /admin/stato. Nel file del sito:
  <bean id="uploads" class="TUploadFolderCheck" scope="singleton"/>. È l'HealthIndicator di
  Spring: vive fuori dalle richieste, quindi niente sessione, niente Db, niente DAO. }
unit uploadfoldercheck;

interface

uses
  pspbean;

type
  TUploadFolderCheck = class(TPspHealthCheck)
  public
    function Check: string; override;
  end;

implementation

function TUploadFolderCheck.Check: string;
begin
  Result := '';
  { un server avviato senza --uploads non carica foto: non c'è nulla da controllare }
  if UploadFolder() = '' then
    Exit;
  if not FolderWritable(UploadFolder()) then
    Result := 'la cartella delle foto non si lascia scrivere';
end;

end.
