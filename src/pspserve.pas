unit pspserve;

{ Ciò che i due programmi server (pspd, pspfcgi) hanno in comune: lettura delle opzioni da file
  di configurazione e riga di comando, sessioni su file, arresto ordinato su SIGTERM/SIGINT. }

{$mode objfpc}{$H+}

interface

uses
  SysUtils, Classes, pspengine, pspweb;

const
  PspOptionsHelp =
    '[--config=FILE] [--root=CARTELLA] [--port=N] [--dev] [--no-cache] [--quiet] ' +
    '[--time-limit=MS] [--memory-limit=MB] [--max-request=KB] [--max-fields=N] ' +
    '[--max-sessions=N] [--trust-proxy] [--log=FILE] [--sessions=FILE] [--uploads=CARTELLA] [--views=CARTELLA] ' +
    '[--mail=smtp://HOST[:PORTA]|dir:CARTELLA] [--mail-from=INDIRIZZO] [--public-url=https://HOST] ' +
    '[--db=NOME=FILE | --db=NOME=postgres://utente:parola@host:porta/base | --db=NOME=mysql://… ...]';

type
  TPspStopProc = procedure of object;

  TPspServer = class
  private
    FHandler: TPspWebHandler;
    FPort: Integer;
    FSessionFile: string;
    FWatcher: TThread;
    FOnStop: TPspStopProc;
    FStopped: Boolean;
    procedure Apply(Args: TStrings);
    procedure SaveSessions;
  public
    { Legge le opzioni e crea il gestore. Solleva un'eccezione con un messaggio per l'utente se
      un'opzione è sbagliata o la radice non esiste. }
    constructor Create(Args: TStrings; DefaultPort: Integer);
    destructor Destroy; override;
    { Carica le sessioni, installa i segnali e avvia il thread di sorveglianza. AOnStop è
      chiamata da quel thread, a richieste finite e sessioni salvate, quando arriva SIGTERM. }
    procedure Start(AOnStop: TPspStopProc);
    { Da chiamare quando il ciclo del server è finito: ferma la sorveglianza, salva le sessioni. }
    procedure Finish;
    property Handler: TPspWebHandler read FHandler;
    property Port: Integer read FPort;
    property SessionFile: string read FSessionFile;
  end;

{ Le opzioni della riga di comando, precedute da quelle del file indicato con --config:
  le prime vincono. }
function PspCollectArgs: TStringList;

{ Opzioni di un file di configurazione, sezione [psp], come argomenti: "port=8080" diventa
  "--port=8080"; "dev=1" diventa "--dev", "dev=0" non produce nulla. }
procedure PspReadConfig(const FileName: string; Args: TStrings);

implementation

uses
  {$ifdef unix}BaseUnix,{$endif} IniFiles, psppaths, pspdb, pspmail;

const
  Flags: array[0..4] of string = ('dev', 'no-cache', 'quiet', 'trust-proxy', 'help');
  SaveEverySecs = 30;
  DrainSecs = 10;

var
  TermRequested: Boolean = False;

{$if defined(linux) and not defined(PSP_HEAPTRC)}
function mallopt(Param, Value: cint): cint; cdecl; external 'c' name 'mallopt';

{ La libc alza da sé, fino a 32 MB, la soglia sotto cui un blocco liberato resta nel processo
  invece di tornare al sistema. Una pagina che sfora il tetto di memoria lascia così decine di MB
  trattenuti, in ciascuna delle arene dei thread (misurato: 387 MB dopo 30 minuti con una
  pagina-bomba ogni 20 secondi; 9 MB con la soglia fissa). Soglia fissa a 1 MB: i blocchi grandi
  tornano subito al sistema. }
procedure TuneAllocator;
const
  M_MMAP_THRESHOLD = -3;
begin
  mallopt(M_MMAP_THRESHOLD, 1024 * 1024);
end;
{$else}
procedure TuneAllocator;
begin
end;
{$endif}

{$ifdef unix}
procedure OnSignal(Sig: cint); cdecl;
begin
  TermRequested := True;
end;

procedure InstallSignals;
var
  Act: SigActionRec;
begin
  FillChar(Act, SizeOf(Act), 0);
  Act.sa_handler := SigActionHandler(@OnSignal);
  { SA_RESTART: il segnale non deve interrompere la accept del server. Senza, il ciclo di fcl-web
    prende l'errore per un guasto, riapre il socket e non si ferma più (visto dal vivo). }
  Act.sa_flags := SA_RESTART;
  fpSigAction(SIGTERM, @Act, nil);
  fpSigAction(SIGINT, @Act, nil);
end;
{$else}
procedure InstallSignals;
begin
end;
{$endif}

function IsFlag(const Name: string): Boolean;
var
  I: Integer;
begin
  for I := 0 to High(Flags) do
    if Flags[I] = Name then
      Exit(True);
  Result := False;
end;

procedure PspReadConfig(const FileName: string; Args: TStrings);
var
  Ini: TMemIniFile;
  Keys: TStringList;
  I: Integer;
  Key, Value: string;
  Warned: Boolean;
  {$ifdef unix}
  Info: BaseUnix.Stat;
  {$endif}
begin
  Warned := False;
  if not FileExists(FileName) then
    raise Exception.Create('File di configurazione inesistente: ' + FileName);
  Ini := TMemIniFile.Create(FileName);
  Keys := TStringList.Create;
  try
    { [db]: nome = file oppure nome = postgres://… o mysql://…, una riga per base di dati }
    Ini.ReadSection('db', Keys);
    for I := 0 to Keys.Count - 1 do
    begin
      Value := Trim(Ini.ReadString('db', Keys[I], ''));
      Args.Add('--db=' + Trim(Keys[I]) + '=' + Value);
      {$ifdef unix}
      { una parola d'ordine in un file che altri utenti possono leggere: lo si dice, una volta }
      if PspDbIsUrl(Value) and (PspParseDbTarget(Trim(Keys[I]), Value).Password <> '') and
         (Pos(':', Copy(Value, Pos('://', Value) + 3, LastDelimiter('@', Value) - Pos('://', Value) - 3)) > 0) and
         (fpStat(FileName, Info) = 0) and ((Info.st_mode and &077) <> 0) and not Warned then
      begin
        Warned := True;
        WriteLn(StdErr, 'attenzione: ', FileName, ' contiene la parola d''ordine di una base di dati ed è leggibile da altri utenti (chmod 600)');
      end;
      {$endif}
    end;
    Ini.ReadSection('psp', Keys);
    for I := 0 to Keys.Count - 1 do
    begin
      Key := LowerCase(Trim(Keys[I]));
      Value := Trim(Ini.ReadString('psp', Keys[I], ''));
      if Key = 'config' then
        raise Exception.Create('Configurazione: "config" non è ammessa dentro il file');
      if IsFlag(Key) then
      begin
        Value := LowerCase(Value);
        if (Value = '1') or (Value = 'true') or (Value = 'yes') or (Value = 'on') or (Value = 'si') then
          Args.Add('--' + Key)
        else if not ((Value = '0') or (Value = 'false') or (Value = 'no') or (Value = 'off')) then
          raise Exception.CreateFmt('Configurazione: %s vuole 1 o 0, trovato "%s"', [Key, Value]);
      end
      else
        Args.Add('--' + Key + '=' + Value);
    end;
  finally
    Keys.Free;
    Ini.Free;
  end;
end;

function PspCollectArgs: TStringList;
var
  I: Integer;
  A: string;
begin
  Result := TStringList.Create;
  try
    for I := 1 to ParamCount do
      if Copy(ParamStr(I), 1, 9) = '--config=' then
        PspReadConfig(Copy(ParamStr(I), 10, MaxInt), Result);
    for I := 1 to ParamCount do
      if Copy(ParamStr(I), 1, 9) <> '--config=' then
      begin
        Result.Add(ParamStr(I));
        { la riga di comando di un processo la legge chiunque sulla macchina (ps) }
        A := ParamStr(I);
        if (Copy(A, 1, 5) = '--db=') and PspDbIsUrl(A) and
           (Pos(':', Copy(A, Pos('://', A) + 3, LastDelimiter('@', A) - Pos('://', A) - 3)) > 0) then
          WriteLn(StdErr, 'attenzione: la parola d''ordine di una base di dati è sulla riga di comando, visibile agli altri ',
            'utenti della macchina: va nel file di configurazione (permessi 600) o in PSP_DB_<NOME>_PASSWORD');
      end;
  except
    Result.Free;
    raise;
  end;
end;

function SplitArg(const Arg: string; out Name, Value: string): Boolean;
var
  P: Integer;
begin
  Result := Copy(Arg, 1, 2) = '--';
  if not Result then
    Exit;
  P := Pos('=', Arg);
  if P = 0 then
  begin
    Name := Copy(Arg, 3, MaxInt);
    Value := '';
    Result := IsFlag(Name);
  end
  else
  begin
    Name := Copy(Arg, 3, P - 3);
    Value := Copy(Arg, P + 1, MaxInt);
    Result := not IsFlag(Name);
  end;
end;

function Number(const Name, Value: string; Min, Max: Int64): Int64;
begin
  if not TryStrToInt64(Value, Result) or (Result < Min) or (Result > Max) then
    raise Exception.CreateFmt('--%s: atteso un numero fra %d e %d, trovato "%s"', [Name, Min, Max, Value]);
end;

{ ---------- sorveglianza ---------- }

type
  TWatcher = class(TThread)
  public
    Server: TPspServer;
    procedure Execute; override;
  end;

procedure TWatcher.Execute;
var
  Ticks, Waited: Integer;
begin
  Ticks := 0;
  while not Terminated do
  begin
    Sleep(100);
    if TermRequested then
    begin
      { nuove richieste rifiutate con 503; quelle in corso hanno tempo di finire }
      Server.FHandler.Stopping := True;
      Waited := 0;
      while (Server.FHandler.ActiveRequests > 0) and (Waited < DrainSecs * 10) do
      begin
        Sleep(100);
        Inc(Waited);
      end;
      Server.SaveSessions;
      Server.FStopped := True;
      if Assigned(Server.FOnStop) then
        Server.FOnStop();
      Exit;
    end;
    Inc(Ticks);
    if Ticks >= SaveEverySecs * 10 then
    begin
      Ticks := 0;
      Server.SaveSessions;
    end;
  end;
end;

{ ---------- TPspServer ---------- }

constructor TPspServer.Create(Args: TStrings; DefaultPort: Integer);
var
  I: Integer;
  Name, Value, Root: string;
begin
  TuneAllocator;
  FPort := DefaultPort;
  Root := GetCurrentDir;
  for I := 0 to Args.Count - 1 do
    if SplitArg(Args[I], Name, Value) and (Name = 'root') then
      Root := Value;
  FHandler := TPspWebHandler.Create(Root);
  Apply(Args);
end;

destructor TPspServer.Destroy;
begin
  if FWatcher <> nil then
  begin
    FWatcher.Terminate;
    FWatcher.WaitFor;
    FWatcher.Free;
  end;
  FHandler.Free;
  inherited;
end;

procedure TPspServer.Apply(Args: TStrings);
var
  I: Integer;
  Name, Value, Dir: string;
begin
  for I := 0 to Args.Count - 1 do
  begin
    if not SplitArg(Args[I], Name, Value) then
      raise Exception.Create('Opzione non riconosciuta: ' + Args[I]);
    if Name = 'root' then
      Continue
    else if Name = 'port' then
      FPort := Number(Name, Value, 1, 65535)
    else if Name = 'time-limit' then
      FHandler.Engine.TimeLimitMs := Number(Name, Value, 1, 3600 * 1000)
    else if Name = 'memory-limit' then
      FHandler.Engine.MemoryLimit := PtrInt(Number(Name, Value, 1, 1024 * 1024)) * 1024 * 1024
    else if Name = 'max-request' then
      FHandler.MaxRequestBytes := Number(Name, Value, 1, 1024 * 1024 * 1024) * 1024
    else if Name = 'max-fields' then
      FHandler.MaxFields := Number(Name, Value, 1, 1000 * 1000)
    else if Name = 'max-sessions' then
      FHandler.Engine.MaxSessions := Number(Name, Value, 1, 10 * 1000 * 1000)
    else if Name = 'log' then
      FHandler.OpenLog(Value)
    else if Name = 'sessions' then
      FSessionFile := Value
    else if Name = 'mail' then
      { --mail=smtp://host[:porta] oppure --mail=dir:/cartella: dove va la posta di Server.SendMail }
      FHandler.Engine.Mailer.SetTarget(Value)
    else if Name = 'mail-from' then
    begin
      if not PspIsEmail(Value) then
        raise Exception.Create('--mail-from: atteso un indirizzo, trovato "' + Value + '"');
      FHandler.Engine.Mailer.From := Value;
    end
    else if Name = 'public-url' then
    begin
      { l'indirizzo con cui il sito è raggiunto da fuori: per Server.PublicUrl }
      try
        FHandler.Engine.PublicUrl := Value;
      except
        on Error: Exception do
          raise Exception.Create('--public-url: ' + Error.Message + ' (trovato "' + Value + '")');
      end;
    end
    else if Name = 'db' then
    begin
      { --db=nome=file: una base SQLite che le pagine possono usare con quel nome. Il file sta
        fuori dalla radice, come tutto ciò che non dev'essere servito.
        --db=nome=postgres://utente:parola@host:porta/base (o mysql://…): un server di basi di
        dati. }
      if Pos('=', Value) < 2 then
        raise Exception.Create('--db: atteso NOME=FILE oppure NOME=postgres://… o mysql://…');
      if PspDbIsUrl(Copy(Value, Pos('=', Value) + 1, MaxInt)) then
        FHandler.Engine.Databases.Add(Copy(Value, 1, Pos('=', Value) - 1), Copy(Value, Pos('=', Value) + 1, MaxInt))
      else
      begin
        Dir := ExcludeTrailingPathDelimiter(PspRealPath(ExtractFilePath(ExpandFileName(
          Copy(Value, Pos('=', Value) + 1, MaxInt)))));
        if (Dir = '') or not DirectoryExists(Dir) then
          raise Exception.Create('--db: la cartella del file non esiste: ' + Copy(Value, Pos('=', Value) + 1, MaxInt));
        if PspIsUnder(FHandler.Root, Dir) then
          raise Exception.Create('--db: il file deve stare fuori dalla radice delle pagine');
        FHandler.Engine.Databases.Add(Copy(Value, 1, Pos('=', Value) - 1),
          Dir + '/' + ExtractFileName(Copy(Value, Pos('=', Value) + 1, MaxInt)));
      end;
    end
    else if Name = 'views' then
    begin
      Dir := ExcludeTrailingPathDelimiter(PspRealPath(Value));
      if (Dir = '') or not DirectoryExists(Dir) then
        raise Exception.Create('--views: cartella inesistente: ' + Value);
      if PspIsUnder(FHandler.Root, Dir) or (Dir = FHandler.Root) then
        raise Exception.Create('--views: la cartella deve stare fuori dalla radice delle pagine');
      FHandler.Engine.ViewRoot := Dir;
    end
    else if Name = 'uploads' then
    begin
      { fuori dalla radice: un file caricato non deve poter essere eseguito né servito }
      Dir := ExcludeTrailingPathDelimiter(PspRealPath(Value));
      if (Dir = '') or not DirectoryExists(Dir) then
        raise Exception.Create('--uploads: cartella inesistente: ' + Value);
      if (Dir = FHandler.Root) or PspIsUnder(FHandler.Root, Dir) or PspIsUnder(Dir, FHandler.Root) then
        raise Exception.Create('--uploads: la cartella deve stare fuori dalla radice delle pagine');
      FHandler.Engine.UploadDir := Dir;
    end
    else if Name = 'trust-proxy' then
      FHandler.TrustProxy := True
    else if Name = 'no-cache' then
      FHandler.Engine.CacheEnabled := False
    else if Name = 'dev' then
    begin
      FHandler.DevMode := True;
      FHandler.Engine.DevMode := True;
    end
    else if Name = 'quiet' then
      FHandler.Quiet := True
    else
      raise Exception.Create('Opzione non riconosciuta: ' + Args[I]);
  end;
end;

procedure TPspServer.SaveSessions;
begin
  if FSessionFile = '' then
    Exit;
  try
    FHandler.Engine.SaveSessions(FSessionFile);
  except
    on E: Exception do
      WriteLn(StdErr, E.Message);
  end;
end;

procedure TPspServer.Start(AOnStop: TPspStopProc);
var
  N: Integer;
begin
  FOnStop := AOnStop;
  if (FSessionFile <> '') and FileExists(FSessionFile) then
    try
      N := FHandler.Engine.LoadSessions(FSessionFile);
      if not FHandler.Quiet then
        WriteLn(StdErr, 'sessioni caricate: ', N);
    except
      { un file rovinato non deve impedire l'avvio: si parte senza sessioni }
      on E: Exception do
        WriteLn(StdErr, E.Message, ' (si parte senza sessioni)');
    end;
  { Codice d'avvio del sito: tipicamente riempie Application e crea le tabelle. Se fallisce il
    server non parte: un sito avviato a metà è peggio di un sito fermo. }
  if FileExists(FHandler.Root + '/' + PspGlobalPage) then
    try
      FHandler.Engine.RenderStartup(FHandler.Root + '/' + PspGlobalPage);
    except
      on E: Exception do
      begin
        WriteLn(StdErr, PspGlobalPage, ' è fallita, il server non parte: ', E.Message);
        Halt(1);
      end;
    end;
  InstallSignals;
  FWatcher := TWatcher.Create(True);
  TWatcher(FWatcher).Server := Self;
  FWatcher.Start;
end;

procedure TPspServer.Finish;
begin
  if FWatcher <> nil then
  begin
    FWatcher.Terminate;
    FWatcher.WaitFor;
    FreeAndNil(FWatcher);
  end;
  if not FStopped then
    SaveSessions;
end;

end.
