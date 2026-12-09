{ Il corpo del server HTTP per Blaise, come procedura: pspd lo chiama così com'è, un sito con
  oggetti propri (pspbean) lo chiama dopo averli registrati (examples/negozio). Il nostro strato
  HTTP (psphttp) sta sopra le fibre e le connessioni TCP della libreria: una fibra per connessione.

      PROGRAMMA --root=CARTELLA [--port=8080] [--max-request=KB] [--max-sessions=N] [--dev]

  Ascolta solo su 127.0.0.1, come la versione per Free Pascal: davanti va un proxy. }
unit pspdmain;

interface

{ Legge le opzioni, avvia il server e non torna finché non viene fermato. ProgramName è il nome
  mostrato nei messaggi. }
procedure PspRunHttpServer(const ProgramName: string);

implementation

uses
  SysUtils, StrUtils, IO.Files, async.fibers, psphttp, psppaths, pspdb, pspserver, psputil, pspstdbeans;

var
  GServer: TPspHttpListener;
  GHandler: TPspHandler;
  GConnections: TPspHttpConnections;

procedure ServerFiber(Arg: Pointer);
begin
  GServer.Serve();
end;

{ Il valore di --nome=valore fra gli argomenti; Default se non c'è. }
function Option(const Name, Default: string): string;
var
  Index: Int;
  Prefix: string;
begin
  Result := Default;
  Prefix := '--' + Name + '=';
  for Index := 1 to ParamCount() do
    if StartsStr(Prefix, ParamStr(Index)) then
      Result := Copy(ParamStr(Index), Length(Prefix), Length(ParamStr(Index)) - Length(Prefix));
end;

function Flag(const Name: string): Boolean;
var
  Index: Int;
begin
  Result := False;
  for Index := 1 to ParamCount() do
    if ParamStr(Index) = '--' + Name then
      Result := True;
end;

{ Le basi di dati: ogni --db=NOME=FILE, con gli stessi controlli della versione per Free Pascal.
  Il file può non esserci ancora (SQLite lo crea), la sua cartella sì, e fuori dalla radice delle
  pagine, come tutto ciò che non dev'essere servito. }
procedure AddDatabases;
var
  Index, Equal: Int;
  Value, Name, Target, Folder: string;
begin
  for Index := 1 to ParamCount() do
  begin
    if not StartsStr('--db=', ParamStr(Index)) then
      Continue;
    Value := Copy(ParamStr(Index), 5, Length(ParamStr(Index)) - 5);
    Equal := Pos('=', Value);
    if Equal < 1 then
      raise Exception.Create('--db: atteso NOME=FILE');
    Name := Copy(Value, 0, Equal);
    Target := Copy(Value, Equal + 1, Length(Value) - Equal - 1);
    if PspDbIsUrl(Target) then
    begin
      { il registro lo rifiuta dicendo che cosa manca }
      GHandler.Engine.Databases.Add(Name, Target);
      Continue;
    end;
    Folder := ExtractFileDir(Target);
    if Folder = '' then
      Folder := '.';
    Folder := PspRealPath(Folder);
    if (Folder = '') or (GetFileKind(Folder, True) <> fkDirectory) then
      raise Exception.Create('--db: la cartella del file non esiste: ' + Target);
    if PspIsUnder(GHandler.Root, Folder) then
      raise Exception.Create('--db: il file deve stare fuori dalla radice delle pagine');
    GHandler.Engine.Databases.Add(Name, Folder + '/' + ExtractFileName(Target));
  end;
end;

procedure PspRunHttpServer(const ProgramName: string);
var
  Root, Uploads, Views: string;
  Port, MaxBodyKb, MaxSessions, Threads: Int;
begin
  Root := Option('root', '');
  Port := StrToIntDef(Option('port', '8080'), 0);
  if (Root = '') or (Port < 1) or (Port > 65535) then
  begin
    WriteLn('Uso: ' + ProgramName + ' --root=CARTELLA [--port=8080] [--max-request=KB] [--max-sessions=N] [--threads=N] [--db=NOME=FILE ...] [--public-url=https://HOST] [--mail=dir:CARTELLA] [--mail-from=INDIRIZZO] [--trust-proxy] [--log=FILE] [--uploads=CARTELLA] [--views=CARTELLA] [--dev]');
    Halt(2);
  end;
  try
    GHandler := TPspHandler.Create(Root, Flag('dev'));
    GHandler.TrustProxy := Flag('trust-proxy');
    if Option('log', '') <> '' then
      GHandler.OpenLog(Option('log', ''));
    AddDatabases();
    { la cartella dei file caricati: fuori dalla radice, perché un file caricato non dev'essere
      né eseguito né servito }
    if Option('uploads', '') <> '' then
    begin
      Uploads := PspRealPath(Option('uploads', ''));
      if (Uploads = '') or (GetFileKind(Uploads, True) <> fkDirectory) then
        raise Exception.Create('--uploads: cartella inesistente: ' + Option('uploads', ''));
      if (Uploads = GHandler.Root) or PspIsUnder(GHandler.Root, Uploads) or PspIsUnder(Uploads, GHandler.Root) then
        raise Exception.Create('--uploads: la cartella deve stare fuori dalla radice delle pagine');
      GHandler.Engine.UploadDir := Uploads;
    end;
    { le viste dei controller: fuori dalla radice, così nessuno le chiede direttamente }
    if Option('views', '') <> '' then
    begin
      Views := PspRealPath(Option('views', ''));
      if (Views = '') or (GetFileKind(Views, True) <> fkDirectory) then
        raise Exception.Create('--views: cartella inesistente: ' + Option('views', ''));
      if (Views = GHandler.Root) or PspIsUnder(GHandler.Root, Views) then
        raise Exception.Create('--views: la cartella deve stare fuori dalla radice delle pagine');
      GHandler.Engine.ViewRoot := Views;
    end;
    { dove va la posta di Server.SendMail, e chi la manda }
    if Option('mail', '') <> '' then
      GHandler.Engine.Mailer.SetTarget(Option('mail', ''));
    if Option('mail-from', '') <> '' then
    begin
      if not PspIsEmail(Option('mail-from', '')) then
        raise Exception.Create('--mail-from: atteso un indirizzo, trovato "' + Option('mail-from', '') + '"');
      GHandler.Engine.Mailer.From := Option('mail-from', '');
    end;
    { l'indirizzo con cui il sito è raggiunto da fuori: per Server.PublicUrl }
    try
      GHandler.Engine.SetPublicUrl(Option('public-url', ''));
    except
      on E: Exception do
        raise Exception.Create('--public-url: ' + E.Message + ' (trovato "' + Option('public-url', '') + '")');
    end;
  except
    on E: Exception do
    begin
      WriteLn(ProgramName + ': ' + E.Message);
      Halt(2);
    end;
  end;
  GConnections := TPspHttpConnections.Create(GHandler);
  { gli stessi nomi e limiti della versione per Free Pascal }
  MaxBodyKb := StrToIntDef(Option('max-request', '1024'), 0);
  if (MaxBodyKb < 1) or (MaxBodyKb > 1048576) then
  begin
    WriteLn(ProgramName + ': --max-request fra 1 e 1048576 (KB)');
    Halt(2);
  end;
  MaxSessions := StrToIntDef(Option('max-sessions', '10000'), 0);
  if (MaxSessions < 1) or (MaxSessions > 10000000) then
  begin
    WriteLn(ProgramName + ': --max-sessions fra 1 e 10000000');
    Halt(2);
  end;
  { quanti thread eseguono le fibre: 0 = uno per processore }
  Threads := StrToIntDef(Option('threads', '0'), -1);
  if (Threads < 0) or (Threads > 1024) then
  begin
    WriteLn(ProgramName + ': --threads fra 0 (uno per processore) e 1024');
    Halt(2);
  end;
  GHandler.Engine.Sessions.MaxSessions := MaxSessions;
  GConnections.MaxBodyBytes := MaxBodyKb * 1024;
  { Codice d'avvio del sito: tipicamente riempie Application, crea le tabelle, definisce gli
    indirizzi. Se fallisce il server non parte: un sito avviato a metà è peggio di un sito fermo. }
  if GetFileKind(GHandler.Root + '/' + PspGlobalPage, True) = fkFile then
    try
      GHandler.Engine.RenderStartup(GHandler.Root + '/' + PspGlobalPage);
    except
      on E: Exception do
      begin
        WriteLn(PspGlobalPage + ' è fallita, il server non parte: ' + ReplaceAll(E.Message, GHandler.Root + '/', ''));
        Halt(1);
      end;
    end;
  GServer := TPspHttpListener.Create(GConnections);
  GServer.StackBytes := PspPageStackBytes;
  if not GServer.Start(Port) then
  begin
    WriteLn(ProgramName + ': la porta ' + IntToStr(Port) + ' non è disponibile');
    Halt(1);
  end;
  if not Flag('quiet') then
    WriteLn(ProgramName + ' (Blaise): http://127.0.0.1:' + IntToStr(Port) + '/  radice ' + GHandler.Root);
  PspInstallStopSignals();
  SpawnFiber(@ServerFiber, nil);
  RunSchedulerMC(Threads);
end;

end.
