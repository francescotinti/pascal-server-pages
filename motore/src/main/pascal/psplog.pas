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
  logkit.async, logkit.mail, logkit.socket, logkit.http, logkit.database, logkit.config, psplock, psputil, pspmail;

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
{ Quante righe le code degli appender Async hanno scartato finora (blocking = false). }
function PspLogDiscarded: Int64;
{ Prima che il programma finisca: scrive ciò che aspetta in una coda (appender Async) e chiude
  i file. Ciò che si scrive dopo va dritto ai file, senza coda. }
procedure PspLogShutdown;
{ La posta degli appender SMTP dei registri parte con la posta del server (--mail, --mail-from):
  il programma lo dice una volta, quando la conosce. }
procedure PspLogUseMailer(Mailer: TPspMailer);
{ '' se la posta dei registri è a posto, oppure che cosa manca: un appender SMTP vuole --mail
  e --mail-from, e destinatari che siano indirizzi. }
function PspLogMailProblem: string;
type
  { Un logger come lo vede chi amministra: il livello suo (vuoto se lo prende da sopra), quello
    in vigore, e dove scrive (i nomi dei suoi appender, separati da virgole; vuoto se scrive
    solo dove scrivono quelli sopra di lui). }
  TPspLoggerInfo = class
  public
    Name, OwnLevel, Level, Appenders: string;
    Additive: Boolean;
  end;

{ I logger che il programma ha creato finora, la radice («root») per prima, poi per nome. }
function PspLogLoggers: TList<TPspLoggerInfo>;
{ Cambia il livello di un logger mentre il server gira: trace, debug, info, warn, error, fatal,
  off; vuoto per tornare a prenderlo da sopra. Un nome che non c'è ancora viene creato (una
  pagina che non ha ancora scritto, una cartella: page.admin). Vale finché il programma gira e
  fino alla prossima rilettura del file dei registri, che rimette ciò che dice il file. Who
  finisce nella riga che psp.server scrive del cambio. Falso, con Problem, se nome o livello
  non vanno. }
function PspLogSetLevel(const Name, LevelText, Who: string; out Problem: string): Boolean;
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
  { quanti eventi ogni appender non era riuscito a scrivere all'ultimo controllo, per nome }
  GFailedNames: TList<String>;
  GFailedCounts: TList<Int64>;
  GMailSender: TLogMailSender;
  GMailer: TPspMailer;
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

{ Un appender che scrive in rete senza una coda davanti fa aspettare chi serve la pagina, fino ai
  suoi tempi massimi, quando la rete o il destinatario rallentano: lo si dice, a ogni lettura del file. }
{ Un appender che scrive in rete (Socket, Syslog, Http), e se lo fa con TLS. }
function WritesToNetwork(Appender: TLogAppender; out Secure: Boolean): Boolean;
begin
  Secure := False;
  Result := True;
  if Appender is TSocketAppender then
    Secure := TSocketAppender(Appender).Tls()
  else if Appender is THttpAppender then
    Secure := THttpAppender(Appender).Tls()
  else
    Result := False;
end;

{ Il TLS dentro una fibra la fermerebbe col lucchetto dell'appender in mano: un appender TLS scritto
  direttamente da chi serve le pagine non si accetta. Il nome del primo, '' se non ce ne sono. }
function DirectTlsAppender: string;
var
  All: TList<TLogAppender>;
  Index: Int;
  Secure: Boolean;
begin
  Result := '';
  All := LogRepository().Appenders();
  for Index := 0 to All.Count - 1 do
    if WritesToNetwork(All[Index], Secure) and Secure and (Result = '') then
      Result := All[Index].Name;
end;

procedure WarnDirectNetwork;
var
  All: TList<TLogAppender>;
  Index: Int;
  Text: string;
  Secure: Boolean;
begin
  All := LogRepository().Appenders();
  for Index := 0 to All.Count - 1 do
    if WritesToNetwork(All[Index], Secure) then
    begin
      Text := 'registri: l''appender ' + All[Index].Name + ' scrive in rete senza una coda davanti: se la rete rallenta, '
        + 'le pagine aspettano con lui (mettilo dietro un appender Async)';
      if Secure then
        Text := 'registri: l''appender ' + All[Index].Name + ' usa TLS senza una coda davanti: le sue righe non partono '
          + '(mettilo dietro un appender Async)';
      GetLogger(PspLogServer).Warn(Text);
      WriteLn(StdErr, Text);
    end
    else if All[Index] is TDatabaseAppender then
    begin
      Text := 'registri: l''appender ' + All[Index].Name + ' scrive nella base di dati senza una coda davanti: ogni riga è '
        + 'una scrittura che la pagina aspetta, e se la pagina ha una transazione aperta sulla stessa base SQLite la riga '
        + 'si perde (mettilo dietro un appender Async)';
      GetLogger(PspLogServer).Warn(Text);
      WriteLn(StdErr, Text);
    end;
end;

procedure PspLogSetup(const AccessFile, ConfigFile, LevelText: string; Quiet: Boolean);
var
  Repository: TLogRepository;
  Level: TLogLevel;
  Access: TLogger;
  Loaded: TLogConfigFile;
begin
  { prima di leggere un file: è da qui che un appender SMTP prende chi spedisce }
  LogMailUse(GMailSender);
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
    if DirectTlsAppender() <> '' then
      raise Exception.Create('--log-config: l''appender ' + DirectTlsAppender() + ' usa TLS e va messo dietro un appender Async '
        + '(appender.queue.type = Async, appender.queue.appenderRef.a.ref = ' + DirectTlsAppender() + ')');
    GConfig := Loaded;
    WarnDirectNetwork();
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

type
  { Un messaggio dei registri, a ogni destinatario, con la posta del server. Non scrive nei
    registri: un errore della posta che diventa una riga che diventa una posta non finisce. }
  TPspLogMailSender = class(TLogMailSender)
  public
    function Send(const Recipients, Subject, Body: string): Boolean; override;
  end;

{ I destinatari, separati da virgole, punti e virgola o spazi. }
function MailRecipients(const Text: string): TList<String>;
var
  Clean: string;
  Pieces: TList<String>;
  Index: Int;
begin
  Result := TList<String>.Create();
  Clean := ReplaceAll(ReplaceAll(Text, ';', ','), ' ', ',');
  Pieces := SplitChar(Clean, 44);
  for Index := 0 to Pieces.Count - 1 do
    if Trim(Pieces[Index]) <> '' then
      Result.Add(Trim(Pieces[Index]));
end;

function TPspLogMailSender.Send(const Recipients, Subject, Body: string): Boolean;
var
  Everyone: TList<String>;
  Index: Int;
  Problem, Text: string;
begin
  Result := False;
  if (GMailer = nil) or not GMailer.Configured() then
    Exit;
  Text := Body;
  if Length(Text) > PspMailMaxBody then
    Text := Copy(Text, 0, PspMailMaxBody);
  Everyone := MailRecipients(Recipients);
  Result := Everyone.Count > 0;
  for Index := 0 to Everyone.Count - 1 do
  begin
    Problem := '';
    if not PspIsEmail(Everyone[Index]) or not GMailer.Send(Everyone[Index], Subject, Text, Problem) then
      Result := False;
  end;
end;

function LoggerInfo(Logger: TLogger): TPspLoggerInfo;
var
  All: TList<TLogAppender>;
  Index: Int;
begin
  Result := TPspLoggerInfo.Create();
  Result.Name := Logger.Name;
  Result.OwnLevel := '';
  if Logger.HasOwnLevel() then
    Result.OwnLevel := LowerCase(LogLevelName(Logger.Level()));
  Result.Level := LowerCase(LogLevelName(Logger.Level()));
  Result.Additive := Logger.Additive();
  Result.Appenders := '';
  All := Logger.Appenders();
  for Index := 0 to All.Count - 1 do
  begin
    if Index > 0 then
      Result.Appenders := Result.Appenders + ', ';
    Result.Appenders := Result.Appenders + All[Index].Name;
  end;
end;

function PspLogLoggers: TList<TPspLoggerInfo>;
var
  Names: TList<String>;
  Index, Position: Int;
  Name: string;
begin
  Result := TList<TPspLoggerInfo>.Create();
  Result.Add(LoggerInfo(LogRepository().Root()));
  Result[0].Name := LogRootName;
  Names := LogRepository().LoggerNames();
  { per nome: sono poche decine }
  for Index := 1 to Names.Count - 1 do
  begin
    Name := Names[Index];
    Position := Index - 1;
    while (Position >= 0) and (Names[Position] > Name) do
    begin
      Names[Position + 1] := Names[Position];
      Position := Position - 1;
    end;
    Names[Position + 1] := Name;
  end;
  for Index := 0 to Names.Count - 1 do
    Result.Add(LoggerInfo(LogRepository().GetLogger(Names[Index])));
end;

function PspLogSetLevel(const Name, LevelText, Who: string; out Problem: string): Boolean;
var
  Level: TLogLevel;
  Wanted, Text: string;
  Index, Code: Int;
  Logger: TLogger;
begin
  Result := False;
  Problem := '';
  if (Name = '') or (Length(Name) > 100) or (Name[0] = 46) or (Name[Length(Name) - 1] = 46) then
  begin
    Problem := 'nome del logger non valido';
    Exit;
  end;
  for Index := 0 to Length(Name) - 1 do
  begin
    Code := Name[Index];
    if not (((Code >= 48) and (Code <= 57)) or ((Code >= 65) and (Code <= 90)) or ((Code >= 97) and (Code <= 122))
      or (Code = 46) or (Code = 95) or (Code = 45)) then
    begin
      Problem := 'nome del logger non valido';
      Exit;
    end;
  end;
  Wanted := LowerCase(Trim(LevelText));
  Logger := LogRepository().GetLogger(Name);
  if Wanted = '' then
  begin
    if Logger = LogRepository().Root() then
    begin
      Problem := 'la radice non ha nessuno sopra da cui prendere il livello';
      Exit;
    end;
    Logger.InheritLevel();
    Text := 'registri: ' + Logger.Name + ' torna a prendere il livello da sopra (' + LowerCase(LogLevelName(Logger.Level())) + ')';
  end
  else
  begin
    if not LogParseLevel(Wanted, Level) then
    begin
      Problem := 'livello non valido: atteso trace, debug, info, warn, error, fatal oppure off';
      Exit;
    end;
    Logger.SetLevel(Level);
    Text := 'registri: livello di ' + Logger.Name + ' portato a ' + Wanted;
  end;
  if Who <> '' then
    Text := Text + ', da ' + Who;
  if GConfig <> nil then
    Text := Text + ' (fino alla prossima rilettura del file)';
  GetLogger(PspLogServer).Warn(Text);
  Result := True;
end;

procedure PspLogUseMailer(Mailer: TPspMailer);
begin
  GMailer := Mailer;
end;

function PspLogMailProblem: string;
var
  Wanted: TList<TMailAppender>;
  Everyone: TList<String>;
  Index, Position: Int;
begin
  Result := '';
  Wanted := LogMailAppenders(LogRepository());
  if Wanted.Count = 0 then
    Exit;
  if (GMailer = nil) or not GMailer.Configured() then
    Exit('--log-config: l''appender SMTP ' + Wanted[0].Name + ' vuole la posta del server: mancano --mail e --mail-from');
  for Index := 0 to Wanted.Count - 1 do
  begin
    Everyone := MailRecipients(Wanted[Index].Recipients);
    for Position := 0 to Everyone.Count - 1 do
      if not PspIsEmail(Everyone[Position]) then
        Exit('--log-config: l''appender SMTP ' + Wanted[Index].Name + ' ha un destinatario che non è un indirizzo: ' + Everyone[Position]);
  end;
end;

{ Una coda piena con blocking = false butta via le righe: lo si dice, sull'uscita degli errori
  (che non passa dalla coda) e su psp.server, ogni volta che il conto è salito. }
function PspLogDiscarded: Int64;
begin
  Result := LogAsyncDiscarded(LogRepository());
end;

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

{ Un appender che non riesce a scrivere (disco pieno, file tolto di mezzo, posta che non parte)
  conta gli eventi persi e tace. Qui lo si dice, sull'uscita degli errori soltanto: passando dai
  registri la riga finirebbe magari nello stesso appender, e sarebbe un altro evento perso. }
procedure NoteFailures(Appender: TLogAppender; Names: TList<String>; Counts: TList<Int64>);
var
  Index: Int;
  Before: Int64;
  Why: string;
begin
  Names.Add(Appender.Name);
  Counts.Add(Appender.Failures);
  Before := 0;
  for Index := 0 to GFailedNames.Count - 1 do
    if GFailedNames[Index] = Appender.Name then
      Before := GFailedCounts[Index];
  { un conto più basso di prima: l'appender è nuovo (file dei registri riletto) }
  if Appender.Failures < Before then
    Before := 0;
  if Appender.Failures > Before then
  begin
    Why := '';
    if (Appender is TSocketAppender) and (TSocketAppender(Appender).LastError <> '') then
      Why := ': ' + TSocketAppender(Appender).LastError;
    if (Appender is THttpAppender) and (THttpAppender(Appender).LastError <> '') then
      Why := ': ' + THttpAppender(Appender).LastError;
    if (Appender is TDatabaseAppender) and (TDatabaseAppender(Appender).LastError <> '') then
      Why := ': ' + TDatabaseAppender(Appender).LastError;
    WriteLn(StdErr, 'registri: l''appender ' + Appender.Name + ' non è riuscito a scrivere ' + IntToStr(Appender.Failures - Before)
      + ' eventi (disco pieno, file non scrivibile, posta che non parte, destinatario in rete o base di dati che non risponde)' + Why);
  end;
end;

procedure ReportFailures;
var
  All, Behind: TList<TLogAppender>;
  Names: TList<String>;
  Counts: TList<Int64>;
  Index, Target: Int;
begin
  Names := TList<String>.Create();
  Counts := TList<Int64>.Create();
  All := LogRepository().Appenders();
  for Index := 0 to All.Count - 1 do
  begin
    NoteFailures(All[Index], Names, Counts);
    if All[Index] is TAsyncAppender then
    begin
      Behind := TAsyncAppender(All[Index]).Targets();
      for Target := 0 to Behind.Count - 1 do
        NoteFailures(Behind[Target], Names, Counts);
    end;
  end;
  GFailedNames := Names;
  GFailedCounts := Counts;
end;

procedure PspLogShutdown;
begin
  LogRepository().CloseAll();
  ReportDiscarded();
  ReportFailures();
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
  GTicks := GTicks + 1;
  if GTicks mod PspLogReloadSeconds = 0 then
    ReportFailures();
  if GConfig = nil then
    Exit;
  { i riassunti degli errori ripetuti partono quando il loro tempo è passato }
  LogMailTick(LogRepository(), InstantNow());
  { i gruppi di righe di un appender Http senza coda partono quando hanno aspettato abbastanza
    (per quelli dietro una coda ci pensa il thread della coda) }
  LogHttpTick(LogRepository(), InstantNow());
  LogDatabaseTick(LogRepository(), InstantNow());
  if GTicks mod PspLogReloadSeconds <> 0 then
    Exit;
  try
    if GConfig.ReloadIfChanged() then
    begin
      GetLogger(PspLogServer).Info('registri: configurazione riletta da ' + GConfig.FileName);
      WarnDirectNetwork();
    end;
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
  GFailedNames := TList<String>.Create();
  GFailedCounts := TList<Int64>.Create();
  GMailSender := TPspLogMailSender.Create();
  GMailer := nil;
  GIdLock := TPspLock.Create();
  GIdCount := 0;
  { diverso a ogni avvio: due programmi, o lo stesso riavviato, non danno lo stesso identificativo }
  GIdPrefix := LowerCase(IntToHex((InstantNow().ToUnixMillis() + Int64(GetProcessID()) * 1048583) mod 4294967296, 8));

end.
