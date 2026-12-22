(* I registri del server, sopra la libreria logkit (logger a gerarchia, livelli, appender: le idee
   di log4j). I nomi:

     psp.access      una riga per richiesta
     psp.page        l'errore di una pagina (file, riga, colonna, messaggio)
     psp.server      avvio, arresto, sessioni
     psp.migrations  le migrazioni applicate all'avvio
     psp.mail        la posta che non parte
     page.…          ciò che scrive una pagina con Log.Info (page.admin.ordini per /admin/ordini.psp;
                     view.… per la vista di un controller)
     site.…          ciò che scrive un oggetto del sito con LogInfo (site.TOrdiniController)

   Senza --log-config la disposizione è quella di sempre: i messaggi sull'uscita del programma,
   così come sono; con --log=FILE le richieste in quel file, una riga ciascuna, e l'errore di una
   pagina dentro la sua riga (non sull'uscita). Con --log-config=FILE decide il file, nel formato
   .properties di log4j2 (README di logkit): riletto quando cambia, senza riavviare.

   SIGHUP riapre i file dei registri: per chi li ruota da fuori (logrotate). *)
unit psplog;

interface

uses
  SysUtils, StrUtils, DateUtils, Generics.Collections, logkit.event, logkit.layout, logkit.appender, logkit.logger,
  logkit.async, logkit.config, psplock;

const
  PspLogAccess = 'psp.access';
  PspLogPage = 'psp.page';
  PspLogServer = 'psp.server';
  PspLogMigrations = 'psp.migrations';
  PspLogMail = 'psp.mail';
  { la riga di --log=FILE: l'ora del posto, poi il messaggio }
  PspAccessPattern = '%d{yyyy-MM-ddTHH:mm:ss} %m%n';
  { ogni quanti secondi si guarda se il file di --log-config è cambiato }
  PspLogReloadSeconds = 5;
  { una pagina scrive al più tante righe nei registri, ognuna al più di tanti byte: un ciclo che
    scrive senza fine non riempie il disco }
  PspLogMaxPerPage = 1000;
  PspLogMaxText = 8192;
  { un identificativo di richiesta che arriva da fuori (X-Request-Id): al più tanti caratteri }
  PspMaxRequestId = 64;

{ Dispone i registri all'avvio. AccessFile è --log, ConfigFile --log-config, LevelText
  --log-level, Quiet --quiet (solo avvisi ed errori). Un'eccezione col testo per chi avvia. }
procedure PspLogSetup(const AccessFile, ConfigFile, LevelText: string; Quiet: Boolean);
{ Vero se i registri li decide un file (--log-config). }
function PspLogFromFile: Boolean;
{ Da chiamare una volta al secondo: riapre i file dopo un SIGHUP e rilegge il file di
  configurazione se è cambiato. Se il file nuovo è sbagliato resta in vigore quello di prima,
  e lo si dice una volta sola (su psp.server e sull'uscita degli errori). }
procedure PspLogTick;
{ Prima che il programma finisca: scrive ciò che aspetta in una coda (appender Async) e chiude
  i file. Ciò che si scrive dopo va dritto ai file, senza coda. }
procedure PspLogShutdown;
{ SIGHUP: da qui in poi riapre i file dei registri invece di fermare il programma. }
procedure PspInstallReopenSignal;
{ L'identificativo di una richiesta: quello arrivato in X-Request-Id se è fatto di lettere,
  cifre, punto, trattino e trattino basso (al più PspMaxRequestId), altrimenti uno nuovo. }
function PspRequestId(const Given: string): string;
{ Il nome del logger di una pagina: Prefix (page, view), poi il percorso dentro la sua cartella
  senza .psp, coi punti al posto delle barre («/admin/ordini.psp» → «page.admin.ordini»); un punto
  dentro un nome diventa un trattino basso, perché nei logger il punto separa i livelli. }
function PspPageLogName(const Prefix, Relative: string): string;
{ Il testo di un errore del file di configurazione. }
function PspLogConfigText(const FileName: string; Problem: ELogConfig): string;

implementation

function c_signal(Number: Int32; Handler: Pointer): Pointer; external name 'signal';

var
  GConfig: TLogConfigFile;
  GReopen: Int32;
  GTicks: Int;
  GDiscarded: Int64;
  GIdLock: TPspLock;
  GIdPrefix: string;
  GIdCount: Int64;

procedure OnReopenSignal(Number: Int32);
begin
  GReopen := 1;
end;

procedure PspInstallReopenSignal;
begin
  GReopen := 0;
  c_signal(1, Pointer(@OnReopenSignal));
end;

function PspLogConfigText(const FileName: string; Problem: ELogConfig): string;
begin
  Result := '--log-config: ' + FileName;
  if Problem.Line > 0 then
    Result := Result + ', riga ' + IntToStr(Problem.Line);
  Result := Result + ': ' + Problem.Problem;
end;

function PspLogFromFile: Boolean;
begin
  Result := GConfig <> nil;
end;

procedure PspLogSetup(const AccessFile, ConfigFile, LevelText: string; Quiet: Boolean);
var
  Repository: TLogRepository;
  Level: TLogLevel;
  Access: TLogger;
  Loaded: TLogConfigFile;
begin
  Repository := LogRepository();
  if ConfigFile <> '' then
  begin
    if (AccessFile <> '') or (LevelText <> '') then
      raise Exception.Create('--log-config non sta insieme a --log e a --log-level: dove vanno le richieste e da quale livello lo dice il file');
    Loaded := TLogConfigFile.Create(Repository, ConfigFile);
    try
      Loaded.Load();
    except
      on Problem: ELogConfig do
        raise Exception.Create(PspLogConfigText(ConfigFile, Problem));
    end;
    GConfig := Loaded;
    Exit;
  end;
  Level := llInfo;
  if Quiet then
    Level := llWarn;
  if (LevelText <> '') and not LogParseLevel(LevelText, Level) then
    raise Exception.Create('--log-level: atteso trace, debug, info, warn, error, fatal oppure off; trovato "' + LevelText + '"');
  GConfig := nil;
  Repository.Reset();
  Repository.Root().SetLevel(Level);
  Repository.Root().AddAppender(TConsoleAppender.Create('console', TPatternLayout.Create('%m%n'), True));
  Access := Repository.GetLogger(PspLogAccess);
  Access.SetAdditive(False);
  if AccessFile = '' then
    Access.SetLevel(llOff)
  else
  begin
    Access.SetLevel(llInfo);
    try
      Access.AddAppender(TFileAppender.Create('access', AccessFile, TPatternLayout.Create(PspAccessPattern)));
    except
      on Problem: ELogFile do
        raise Exception.Create('--log: il file non si apre: ' + AccessFile);
    end;
    { l'errore di una pagina è già nella riga della sua richiesta }
    Repository.GetLogger(PspLogPage).SetLevel(llOff);
  end;
end;

{ Una coda piena con blocking = false butta via le righe: lo si dice, sull'uscita degli errori
  (che non passa dalla coda) e su psp.server, ogni volta che il conto è salito. }
procedure ReportDiscarded;
var
  Discarded: Int64;
  Text: string;
begin
  Discarded := LogAsyncDiscarded(LogRepository());
  if Discarded < GDiscarded then
    GDiscarded := 0;
  if Discarded = GDiscarded then
    Exit;
  Text := 'registri: ' + IntToStr(Discarded - GDiscarded) + ' righe scartate, la coda di un appender Async era piena (blocking = false)';
  GDiscarded := Discarded;
  WriteLn(StdErr, Text);
  GetLogger(PspLogServer).Warn(Text);
end;

procedure PspLogShutdown;
begin
  LogRepository().CloseAll();
  ReportDiscarded();
end;

procedure PspLogTick;
var
  Text: string;
begin
  if GReopen <> 0 then
  begin
    GReopen := 0;
    LogRepository().ReopenAll();
  end;
  if GConfig = nil then
    Exit;
  GTicks := GTicks + 1;
  if GTicks mod PspLogReloadSeconds <> 0 then
    Exit;
  try
    if GConfig.ReloadIfChanged() then
      GetLogger(PspLogServer).Info('registri: configurazione riletta da ' + GConfig.FileName);
  except
    on Problem: Exception do
    begin
      if Problem is ELogConfig then
        Text := PspLogConfigText(GConfig.FileName, ELogConfig(Problem))
      else
        Text := '--log-config: ' + GConfig.FileName + ': ' + Problem.Message;
      Text := Text + ' (resta in vigore la configurazione di prima)';
      GetLogger(PspLogServer).Error(Text);
      WriteLn(StdErr, Text);
    end;
  end;
  ReportDiscarded();
end;

function PspPageLogName(const Prefix, Relative: string): string;
var
  Builder: TStringBuilder;
  Clean: string;
  Position, Code: Int;
begin
  Clean := Relative;
  if EndsStr('.psp', Clean) then
    Clean := Copy(Clean, 0, Length(Clean) - 4);
  Builder := TStringBuilder.Create();
  Builder.Append(Prefix);
  for Position := 0 to Length(Clean) - 1 do
  begin
    Code := Clean[Position];
    if Code = 47 then
    begin
      { una barra, o più di fila, è un punto solo }
      if (Position = 0) or (Clean[Position - 1] <> 47) then
        Builder.AppendByte(46);
    end
    else if (Code = 46) or (Code < 33) or (Code = 127) then
      Builder.AppendByte(95)
    else
    begin
      if Position = 0 then
        Builder.AppendByte(46);
      Builder.AppendByte(Code);
    end;
  end;
  Result := Builder.ToString();
end;

function PspRequestId(const Given: string): string;
var
  Position, Code: Int;
  Fine: Boolean;
  Count: Int64;
begin
  Fine := (Given <> '') and (Length(Given) <= PspMaxRequestId);
  if Fine then
    for Position := 0 to Length(Given) - 1 do
    begin
      Code := Given[Position];
      if not (((Code >= 48) and (Code <= 57)) or ((Code >= 65) and (Code <= 90)) or ((Code >= 97) and (Code <= 122))
        or (Code = 45) or (Code = 46) or (Code = 95)) then
        Fine := False;
    end;
  if Fine then
    Exit(Given);
  GIdLock.Lock();
  try
    GIdCount := GIdCount + 1;
    Count := GIdCount;
  finally
    GIdLock.Unlock();
  end;
  Result := GIdPrefix + '-' + LowerCase(IntToHex(Count, 8));
end;

initialization
  GConfig := nil;
  GReopen := 0;
  GTicks := 0;
  GDiscarded := 0;
  GIdLock := TPspLock.Create();
  GIdCount := 0;
  { diverso a ogni avvio: due programmi, o lo stesso riavviato, non danno lo stesso identificativo }
  GIdPrefix := LowerCase(IntToHex((InstantNow().ToUnixMillis() + Int64(GetProcessID()) * 1048583) mod 4294967296, 8));

end.
