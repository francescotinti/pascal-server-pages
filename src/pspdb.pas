unit pspdb;

{ Accesso ai dati per le pagine, sopra SQLdb: SQLite (un file), PostgreSQL e MySQL/MariaDB
  (un indirizzo postgres://utente:parola@host:porta/base oppure mysql://…).

  Due regole, entrambe imposte qui e non lasciate alla pagina:
  - le basi di dati le definisce chi amministra il server (nome -> file); la pagina conosce solo
    il nome e non può aprire altro;
  - i valori entrano nelle istruzioni SQL solo come parametri (:nome). Un'istruzione che contiene
    un apice è rifiutata: così un valore non può essere incollato nel testo dell'SQL.

  TPspDbSession vive quanto l'esecuzione di una pagina: apre le connessioni al primo uso e le
  chiude alla fine, annullando una transazione rimasta aperta. }

{$mode objfpc}{$H+}

interface

uses
  SysUtils, Classes, Variants;

type
  TPspDbRegistry = class
  private
    FNames, FPaths: TStringList;
    FIdle: TList;
    FIdleLock: TObject;
    function GetCount: Integer;
    function GetIdleCount: Integer;
    { Connessioni a PostgreSQL e MySQL tenute aperte fra una pagina e l'altra: aprirne una
      costa millisecondi (su PostgreSQL un processo nuovo sul server). Take restituisce nil se
      non ce n'è una pronta; Give la riprende o la chiude. }
    function Take(const Name: string): TObject;
    procedure Give(Conn: TObject);
    procedure DropIdle(const Name: string);
  public
    constructor Create;
    destructor Destroy; override;
    { Va chiamata solo all'avvio, prima di servire richieste. }
    procedure Add(const Name, Path: string);
    function Find(const Name: string; out Path: string): Boolean;
    property Count: Integer read GetCount;
    { connessioni tenute aperte in attesa di una pagina }
    property IdleCount: Integer read GetIdleCount;
  public
    { Quante connessioni inattive tenere per ciascuna base (0 = nessun riuso). }
    MaxIdle: Integer;
    { Tetto di durata di una singola istruzione su PostgreSQL e MySQL/MariaDB, in millisecondi
      (0 = nessuno). Il server lo mette uguale al limite di tempo delle pagine. }
    StatementTimeoutMs: Integer;
  end;

  TPspDbKind = (dkSqlite, dkPostgres, dkMysql);

  { Dove sta una base di dati: per SQLite solo Database (il file). }
  TPspDbTarget = record
    Kind: TPspDbKind;
    Host, User, Password, Database: string;
    Port: Integer;
  end;

  TPspDbSession = class
  private
    FRegistry: TPspDbRegistry;
    FConns: TList;
    FQuery: TObject;
    FQueryConn: TObject;
    FOpened: Boolean;
    function NeedConn(const Name: string): TObject;
    function NeedQuery: TObject;
    procedure NeedOpen;
    procedure CloseQuery;
  public
    constructor Create(ARegistry: TPspDbRegistry);
    destructor Destroy; override;
    procedure Prepare(const Conn, SQL: string);
    procedure Param(const Name: string; const V: Variant);
    procedure ParamNull(const Name: string);
    { Esegue un'istruzione che non restituisce righe; restituisce le righe toccate. }
    function Execute: Integer;
    { Le righe di una select: la prima chiamata la esegue. }
    function EOF: Boolean;
    procedure Next;
    function Field(const Name: string): string;
    function FieldIsNull(const Name: string): Boolean;
    function FieldInt(const Name: string): Integer;
    function FieldFloat(const Name: string): Double;
    function FieldCount: Integer;
    function FieldName(Index: Integer): string;
    procedure BeginTransaction(const Conn: string);
    procedure Commit(const Conn: string);
    procedure Rollback(const Conn: string);
  end;

{ Nome di una base di dati: lettere, cifre, trattino basso. }
function PspValidDbName(const Name: string): Boolean;

{ Legge la destinazione di una base: un indirizzo postgres:// (o postgresql://), mysql:// (o
  mariadb://), altrimenti un file SQLite. Name serve per la parola d'ordine: se l'indirizzo non
  la contiene si prende dalla variabile d'ambiente PSP_DB_<NOME>_PASSWORD. Solleva un'eccezione
  se l'indirizzo è scritto male. }
function PspParseDbTarget(const Name, Target: string): TPspDbTarget;

{ Vero se la destinazione è un indirizzo di rete e non un file. }
function PspDbIsUrl(const Target: string): Boolean;

implementation

uses
  SyncObjs, db, sqldb, sqlite3conn, pqconnection, postgres3dyn, mysql80conn, mysql80dyn;

var
  { Creare, aprire e distruggere una connessione SQLdb da più thread insieme dà violazioni di
    accesso (verificato con 8 thread): queste tre operazioni avvengono una alla volta. Le
    istruzioni, ciascuna sulla propria connessione, restano in parallelo. }
  ConnLock: TCriticalSection;

const
  BusyTimeoutMs = 2000;

var
  { numeri scritti nelle istruzioni di servizio: sempre con il punto }
  StoreFormat: TFormatSettings;

type
  TConn = class
    Name: string;
    Kind: TPspDbKind;
    Connection: TSQLConnection;
    Transaction: TSQLTransaction;
    { transazione aperta dalla pagina: senza, ogni Execute è confermata subito }
    Explicit: Boolean;
    { un'istruzione è fallita: la connessione potrebbe essere rotta, non si riusa }
    Failed: Boolean;
    IdleSince: QWord;
    { tetto di durata delle istruzioni in vigore su questa connessione }
    TimeoutMs: Integer;
    { ripresa fra quelle tenute aperte e non ancora usata con successo da questa pagina }
    Unproven: Boolean;
    destructor Destroy; override;
  end;

const
  { una connessione inattiva più a lungo viene chiusa; oltre la soglia di prova viene provata
    con una select prima di darla a una pagina (il server può averla chiusa) }
  IdleMaxMs = 30000;
  IdleProbeMs = 3000;

destructor TConn.Destroy;
begin
  ConnLock.Acquire;
  try
  try
    if (Transaction <> nil) and Transaction.Active then
      Transaction.Rollback;
  except
  end;
  try
    if Connection <> nil then
      Connection.Close;
  except
  end;
  Transaction.Free;
  Connection.Free;
  finally
    ConnLock.Release;
  end;
  inherited;
end;

function PspValidDbName(const Name: string): Boolean;
var
  I: Integer;
begin
  Result := (Name <> '') and (Length(Name) <= 32);
  if Result then
    for I := 1 to Length(Name) do
      if not (Name[I] in ['A'..'Z', 'a'..'z', '0'..'9', '_']) then
        Exit(False);
end;

{ ---------- destinazioni ---------- }

function PspDbIsUrl(const Target: string): Boolean;
begin
  Result := Pos('://', Target) > 0;
end;

function PercentDecode(const S: string): string;
var
  I, V: Integer;
begin
  Result := '';
  I := 1;
  while I <= Length(S) do
  begin
    if (S[I] = '%') and (I + 2 <= Length(S)) and TryStrToInt('$' + Copy(S, I + 1, 2), V) then
    begin
      Result := Result + Chr(V);
      Inc(I, 3);
    end
    else
    begin
      Result := Result + S[I];
      Inc(I);
    end;
  end;
end;

function PspParseDbTarget(const Name, Target: string): TPspDbTarget;
var
  Scheme, Rest, Auth, HostPort: string;
  P: Integer;
begin
  Result.Kind := dkSqlite;
  Result.Host := '';
  Result.User := '';
  Result.Password := '';
  Result.Port := 0;
  Result.Database := Target;
  if not PspDbIsUrl(Target) then
    Exit;
  P := Pos('://', Target);
  Scheme := LowerCase(Copy(Target, 1, P - 1));
  Rest := Copy(Target, P + 3, MaxInt);
  if (Scheme = 'postgres') or (Scheme = 'postgresql') then
    Result.Kind := dkPostgres
  else if (Scheme = 'mysql') or (Scheme = 'mariadb') then
    Result.Kind := dkMysql
  else
    raise Exception.Create('tipo di base di dati non riconosciuto: ' + Scheme + ' (ammessi postgres e mysql)');
  { l'ultima @ separa le credenziali: una parola d'ordine può contenerne, se scritta come %40 no }
  P := LastDelimiter('@', Rest);
  if P = 0 then
    raise Exception.Create('indirizzo della base ' + Name + ': manca utente@host');
  Auth := Copy(Rest, 1, P - 1);
  Rest := Copy(Rest, P + 1, MaxInt);
  P := Pos(':', Auth);
  if P > 0 then
  begin
    Result.User := PercentDecode(Copy(Auth, 1, P - 1));
    Result.Password := PercentDecode(Copy(Auth, P + 1, MaxInt));
  end
  else
  begin
    Result.User := PercentDecode(Auth);
    Result.Password := GetEnvironmentVariable('PSP_DB_' + UpperCase(Name) + '_PASSWORD');
  end;
  P := Pos('/', Rest);
  if (P = 0) or (P = Length(Rest)) then
    raise Exception.Create('indirizzo della base ' + Name + ': manca il nome della base dopo host/');
  HostPort := Copy(Rest, 1, P - 1);
  Result.Database := PercentDecode(Copy(Rest, P + 1, MaxInt));
  P := Pos(':', HostPort);
  if P > 0 then
  begin
    Result.Host := Copy(HostPort, 1, P - 1);
    Result.Port := StrToIntDef(Copy(HostPort, P + 1, MaxInt), -1);
    if (Result.Port < 1) or (Result.Port > 65535) then
      raise Exception.Create('indirizzo della base ' + Name + ': porta non valida');
  end
  else
    Result.Host := HostPort;
  if (Result.User = '') or (Result.Host = '') or (Pos('?', Result.Database) > 0) then
    raise Exception.Create('indirizzo della base ' + Name + ': atteso tipo://utente:parola@host:porta/base');
end;

var
  ClientLibsLock: TCriticalSection;
  PgLoaded, MyLoaded: Boolean;

{ Le librerie client si caricano al primo uso, una volta sola, e non si scaricano più: chi non
  usa PostgreSQL o MySQL non ha bisogno di averle installate. I nomi provati sono quelli con il
  numero di versione, che esistono anche senza i pacchetti di sviluppo. }
procedure LoadClientLib(Kind: TPspDbKind);
const
  MyNames: array[0..5] of string = ('libmysqlclient.so.21', 'libmariadb.so.3', 'libmysqlclient.so.24',
    'libmysqlclient.so.23', 'libmysqlclient.so.22', 'libmysqlclient.so.20');
var
  I: Integer;
  Override: string;
begin
  ClientLibsLock.Acquire;
  try
    if Kind = dkPostgres then
    begin
      if PgLoaded then
        Exit;
      Override := GetEnvironmentVariable('PSP_LIBPQ');
      try
        if Override <> '' then
          InitialisePostgres3(Override)
        else
          InitialisePostgres3;
      except
        on E: Exception do
          raise Exception.Create('DB: la libreria client di PostgreSQL (libpq.so.5) non si carica: ' + E.Message);
      end;
      PgLoaded := True;
    end
    else if Kind = dkMysql then
    begin
      if MyLoaded then
        Exit;
      Override := GetEnvironmentVariable('PSP_LIBMYSQL');
      if Override <> '' then
      begin
        try
          InitialiseMysql(Override);
          MyLoaded := True;
        except
          on E: Exception do
            raise Exception.Create('DB: la libreria ' + Override + ' non si carica: ' + E.Message);
        end;
        Exit;
      end;
      for I := 0 to High(MyNames) do
      begin
        try
          InitialiseMysql(MyNames[I]);
          MyLoaded := True;
          Exit;
        except
        end;
      end;
      raise Exception.Create('DB: nessuna libreria client di MySQL o MariaDB trovata (libmysqlclient.so.21, libmariadb.so.3)');
    end;
  finally
    ClientLibsLock.Release;
  end;
end;

{ ---------- TPspDbRegistry ---------- }

constructor TPspDbRegistry.Create;
begin
  FNames := TStringList.Create;
  FPaths := TStringList.Create;
  FIdle := TList.Create;
  FIdleLock := TCriticalSection.Create;
  MaxIdle := 8;
end;

function TPspDbRegistry.GetIdleCount: Integer;
begin
  TCriticalSection(FIdleLock).Acquire;
  try
    Result := FIdle.Count;
  finally
    TCriticalSection(FIdleLock).Release;
  end;
end;

function TPspDbRegistry.Take(const Name: string): TObject;
var
  I: Integer;
  C: TConn;
  Old: TList;
  Tick: QWord;
begin
  Result := nil;
  Old := TList.Create;
  try
    repeat
      C := nil;
      Tick := GetTickCount64;
      TCriticalSection(FIdleLock).Acquire;
      try
        { le scadute escono, di qualunque base siano; poi la più recente di quella chiesta }
        for I := FIdle.Count - 1 downto 0 do
          if Tick - TConn(FIdle[I]).IdleSince > IdleMaxMs then
          begin
            Old.Add(FIdle[I]);
            FIdle.Delete(I);
          end;
        for I := FIdle.Count - 1 downto 0 do
          if TConn(FIdle[I]).Name = LowerCase(Name) then
          begin
            C := TConn(FIdle[I]);
            FIdle.Delete(I);
            Break;
          end;
      finally
        TCriticalSection(FIdleLock).Release;
      end;
      if C = nil then
        Break;
      if Tick - C.IdleSince > IdleProbeMs then
      begin
        try
          C.Connection.ExecuteDirect('select 1');
          if C.Transaction.Active then
            C.Transaction.Commit;
        except
          Old.Add(C);
          C := nil;
          Continue;
        end;
      end;
      C.Unproven := True;
      Result := C;
    until Result <> nil;
  finally
    for I := 0 to Old.Count - 1 do
      TObject(Old[I]).Free;
    Old.Free;
  end;
end;

{ Chiude le connessioni inattive di una base. Serve quando una connessione ripresa fallisce al
  primo uso: quasi sempre il server della base è stato riavviato e le altre sono morte come
  lei. Così dopo un riavvio fallisce una pagina, non una per ogni connessione tenuta. }
procedure TPspDbRegistry.DropIdle(const Name: string);
var
  I: Integer;
  Old: TList;
begin
  Old := TList.Create;
  try
    TCriticalSection(FIdleLock).Acquire;
    try
      for I := FIdle.Count - 1 downto 0 do
        if TConn(FIdle[I]).Name = LowerCase(Name) then
        begin
          Old.Add(FIdle[I]);
          FIdle.Delete(I);
        end;
    finally
      TCriticalSection(FIdleLock).Release;
    end;
    for I := 0 to Old.Count - 1 do
      TObject(Old[I]).Free;
  finally
    Old.Free;
  end;
end;

procedure TPspDbRegistry.Give(Conn: TObject);
var
  C: TConn;
  I, Same: Integer;
  Keep: Boolean;
begin
  C := TConn(Conn);
  Keep := (C.Kind <> dkSqlite) and (not C.Failed) and (MaxIdle > 0);
  if Keep then
  begin
    try
      if C.Transaction.Active then
        C.Transaction.Rollback;
      C.Explicit := False;
    except
      Keep := False;
    end;
  end;
  if Keep then
  begin
    C.IdleSince := GetTickCount64;
    TCriticalSection(FIdleLock).Acquire;
    try
      Same := 0;
      for I := 0 to FIdle.Count - 1 do
        if TConn(FIdle[I]).Name = C.Name then
          Inc(Same);
      Keep := Same < MaxIdle;
      if Keep then
        FIdle.Add(C);
    finally
      TCriticalSection(FIdleLock).Release;
    end;
  end;
  if not Keep then
    C.Free;
end;

destructor TPspDbRegistry.Destroy;
var
  I: Integer;
begin
  for I := 0 to FIdle.Count - 1 do
    TObject(FIdle[I]).Free;
  FIdle.Free;
  FIdleLock.Free;
  FNames.Free;
  FPaths.Free;
  inherited;
end;

function TPspDbRegistry.GetCount: Integer;
begin
  Result := FNames.Count;
end;

procedure TPspDbRegistry.Add(const Name, Path: string);
var
  Dummy: string;
begin
  if not PspValidDbName(Name) then
    raise Exception.Create('nome di base di dati non valido: ' + Name);
  if Find(Name, Dummy) then
    raise Exception.Create('base di dati definita due volte: ' + Name);
  { un indirizzo scritto male si scopre all'avvio, non alla prima pagina che lo usa }
  PspParseDbTarget(Name, Path);
  FNames.Add(LowerCase(Name));
  FPaths.Add(Path);
end;

function TPspDbRegistry.Find(const Name: string; out Path: string): Boolean;
var
  I: Integer;
begin
  I := FNames.IndexOf(LowerCase(Name));
  Result := I >= 0;
  if Result then
    Path := FPaths[I]
  else
    Path := '';
end;

{ ---------- TPspDbSession ---------- }

procedure MarkFailed(Registry: TPspDbRegistry; C: TConn);
begin
  C.Failed := True;
  if C.Unproven and (Registry <> nil) then
    Registry.DropIdle(C.Name);
  C.Unproven := False;
end;

{ Tetto di durata di un'istruzione, fatto rispettare dal server della base. Una connessione
  riusata tiene quello che aveva: si riscrive solo se è cambiato. }
procedure ApplyTimeout(C: TConn; Ms: Integer);
begin
  if (C.Kind = dkSqlite) or (C.TimeoutMs = Ms) then
    Exit;
  case C.Kind of
    dkPostgres:
      C.Connection.ExecuteDirect('SET statement_timeout = ' + IntToStr(Ms));
    dkMysql:
      begin
        { MariaDB: secondi, ogni istruzione. MySQL: millisecondi, solo le select. }
        try
          C.Connection.ExecuteDirect('SET SESSION max_statement_time = ' + FloatToStr(Ms / 1000, StoreFormat));
        except
          try
            C.Connection.ExecuteDirect('SET SESSION max_execution_time = ' + IntToStr(Ms));
          except
          end;
        end;
      end;
  end;
  if C.Transaction.Active then
    C.Transaction.Commit;
  C.TimeoutMs := Ms;
end;

constructor TPspDbSession.Create(ARegistry: TPspDbRegistry);
begin
  FRegistry := ARegistry;
  FConns := TList.Create;
end;

destructor TPspDbSession.Destroy;
var
  I: Integer;
begin
  try
    FQuery.Free;
  except
  end;
  for I := 0 to FConns.Count - 1 do
    if FRegistry <> nil then
      FRegistry.Give(TObject(FConns[I]))
    else
      TObject(FConns[I]).Free;
  FConns.Free;
  inherited;
end;

function TPspDbSession.NeedConn(const Name: string): TObject;
var
  I: Integer;
  Path: string;
  C: TConn;
  T: TPspDbTarget;
begin
  for I := 0 to FConns.Count - 1 do
    if TConn(FConns[I]).Name = LowerCase(Name) then
      Exit(TObject(FConns[I]));
  if (FRegistry = nil) or not FRegistry.Find(Name, Path) then
    raise Exception.Create('DB: base di dati non definita nella configurazione del server: ' + Name);
  Result := FRegistry.Take(Name);
  if Result <> nil then
  begin
    FConns.Add(Result);
    try
      ApplyTimeout(TConn(Result), FRegistry.StatementTimeoutMs);
    except
      MarkFailed(FRegistry, TConn(Result));
      raise;
    end;
    Exit;
  end;
  C := TConn.Create;
  try
    C.Name := LowerCase(Name);
    T := PspParseDbTarget(Name, Path);
    C.Kind := T.Kind;
    if T.Kind <> dkSqlite then
      LoadClientLib(T.Kind);
    ConnLock.Acquire;
    try
      case T.Kind of
        dkPostgres:
          begin
            C.Connection := TPQConnection.Create(nil);
            C.Connection.CharSet := 'UTF8';
            if T.Port > 0 then
              C.Connection.Params.Add('port=' + IntToStr(T.Port));
            C.Connection.Params.Add('connect_timeout=5');
          end;
        dkMysql:
          begin
            C.Connection := TMySQL80Connection.Create(nil);
            { la libreria può essere di MariaDB o di un'altra versione di MySQL: il connettore
              di FPC usa solo la parte dell'interfaccia comune a tutte }
            TMySQL80Connection(C.Connection).SkipLibraryVersionCheck := True;
            C.Connection.CharSet := 'utf8mb4';
            if T.Port > 0 then
              TMySQL80Connection(C.Connection).Port := T.Port;
          end;
      else
        C.Connection := TSQLite3Connection.Create(nil);
      end;
      C.Transaction := TSQLTransaction.Create(nil);
      C.Connection.DatabaseName := T.Database;
      if T.Kind <> dkSqlite then
      begin
        C.Connection.HostName := T.Host;
        C.Connection.UserName := T.User;
        C.Connection.Password := T.Password;
      end;
      C.Connection.Transaction := C.Transaction;
      try
        C.Connection.Open;
      except
        { il messaggio del connettore può riportare l'indirizzo: la parola d'ordine non deve
          finire in una pagina d'errore }
        on E: Exception do
          if (T.Password <> '') and (Pos(T.Password, E.Message) > 0) then
            raise Exception.Create(StringReplace(E.Message, T.Password, '***', [rfReplaceAll]))
          else
            raise;
      end;
    finally
      ConnLock.Release;
    end;
    case T.Kind of
      dkSqlite:
        begin
          { chi trova la base occupata da un'altra richiesta aspetta un po' invece di fallire
            subito; le chiavi esterne in SQLite sono spente se non lo si chiede }
          C.Connection.ExecuteDirect('PRAGMA busy_timeout = ' + IntToStr(BusyTimeoutMs));
          C.Connection.ExecuteDirect('PRAGMA foreign_keys = ON');
        end;
      dkPostgres:
        { gli avvisi ("la tabella non esiste, salto") finirebbero su stderr }
        C.Connection.ExecuteDirect('SET client_min_messages = warning');
      dkMysql:
        ;
    end;
    ApplyTimeout(C, FRegistry.StatementTimeoutMs);
    if C.Transaction.Active then
      C.Transaction.Commit;
  except
    C.Free;
    raise;
  end;
  FConns.Add(C);
  Result := C;
end;

procedure TPspDbSession.CloseQuery;
var
  C: TConn;
begin
  if FQuery = nil then
    Exit;
  C := TConn(FQueryConn);
  FreeAndNil(FQuery);
  FQueryConn := nil;
  FOpened := False;
  { una select lascia aperta una transazione di lettura: si chiude, se non è della pagina }
  if (C <> nil) and (not C.Explicit) and C.Transaction.Active then
    C.Transaction.Commit;
end;

procedure TPspDbSession.Prepare(const Conn, SQL: string);
var
  C: TConn;
  Q: TSQLQuery;
begin
  if Pos('''', SQL) > 0 then
    raise Exception.Create('DB: l''istruzione contiene un apice: i valori vanno passati con :nome e DB.Param');
  if Trim(SQL) = '' then
    raise Exception.Create('DB: istruzione vuota');
  CloseQuery;
  C := TConn(NeedConn(Conn));
  Q := TSQLQuery.Create(nil);
  try
    Q.DataBase := C.Connection;
    Q.Transaction := C.Transaction;
    { una riga alla volta: il risultato non viene accumulato in memoria }
    Q.UniDirectional := True;
    Q.SQL.Text := SQL;
  except
    Q.Free;
    raise;
  end;
  FQuery := Q;
  FQueryConn := C;
  FOpened := False;
end;

function TPspDbSession.NeedQuery: TObject;
begin
  if FQuery = nil then
    raise Exception.Create('DB: nessuna istruzione preparata (manca DB.Prepare)');
  Result := FQuery;
end;

procedure TPspDbSession.Param(const Name: string; const V: Variant);
var
  P: TParam;
  Text: string;
  Wide: WideString;
begin
  if FOpened then
    raise Exception.Create('DB.Param: l''istruzione è già stata eseguita');
  P := TSQLQuery(NeedQuery).Params.FindParam(Name);
  if P = nil then
    raise Exception.Create('DB.Param: l''istruzione non ha un parametro :' + Name);
  case VarType(V) and varTypeMask of
    varEmpty, varNull:
      begin
        P.Clear;
        { PostgreSQL vuole sapere il tipo di ogni parametro: un nullo dichiarato come testo
          non entra in una colonna data o numero; "sconosciuto" si adatta alla colonna }
        if TConn(FQueryConn).Kind = dkPostgres then
          P.DataType := ftUnknown
        else
          P.DataType := ftString;
      end;
    varBoolean:
      P.AsInteger := Ord(Boolean(V));
    varSmallint, varInteger, varShortInt, varByte, varWord, varLongWord, varInt64, varQWord:
      P.AsLargeInt := V;
    varSingle, varDouble, varCurrency, varDate:
      P.AsFloat := V;
  else
    begin
      { Il testo è UTF-8. Passato come stringa semplice SQLdb lo ricodifica come se fosse
        Latin-1 ("Zoë" finiva nella base come "ZoÃ«"): lo si passa come testo a 16 bit, che
        arriva a SQLite senza altre conversioni. }
      Text := VarToStr(V);
      Wide := UTF8Decode(Text);
      if (Text <> '') and (Wide = '') then
        raise Exception.Create('DB.Param: il testo non è UTF-8 valido');
      P.AsWideString := Wide;
      { PostgreSQL e MySQL: il valore resta a 16 bit ma il parametro è dichiarato testo
        semplice, così il connettore lo converte in UTF-8 e lo tratta da testo. NON lasciarlo
        ftWideString: il connettore MySQL di FPC 3.2 in quel caso lo incolla nell'istruzione
        senza apici né escape (verificato: iniezione SQL). }
      if TConn(FQueryConn).Kind <> dkSqlite then
        P.DataType := ftString;
    end;
  end;
end;

procedure TPspDbSession.ParamNull(const Name: string);
begin
  Param(Name, Null);
end;

function TPspDbSession.Execute: Integer;
var
  Q: TSQLQuery;
  C: TConn;
begin
  Q := TSQLQuery(NeedQuery);
  if FOpened then
    raise Exception.Create('DB.Execute: l''istruzione è già stata eseguita');
  C := TConn(FQueryConn);
  try
    Q.ExecSQL;
    Result := Q.RowsAffected;
    C.Unproven := False;
    if not C.Explicit then
      C.Transaction.Commit;
  except
    MarkFailed(FRegistry, C);
    try
      if (not C.Explicit) and C.Transaction.Active then
        C.Transaction.Rollback;
    except
    end;
    CloseQuery;
    raise;
  end;
  CloseQuery;
end;

procedure TPspDbSession.NeedOpen;
begin
  NeedQuery;
  if not FOpened then
  begin
    try
      TSQLQuery(FQuery).Open;
    except
      MarkFailed(FRegistry, TConn(FQueryConn));
      raise;
    end;
    TConn(FQueryConn).Unproven := False;
    FOpened := True;
  end;
end;

function TPspDbSession.EOF: Boolean;
begin
  NeedOpen;
  Result := TSQLQuery(FQuery).EOF;
end;

procedure TPspDbSession.Next;
begin
  NeedOpen;
  try
    TSQLQuery(FQuery).Next;
  except
    MarkFailed(FRegistry, TConn(FQueryConn));
    raise;
  end;
end;

function TPspDbSession.Field(const Name: string): string;
begin
  NeedOpen;
  Result := TSQLQuery(FQuery).FieldByName(Name).AsString;
end;

function TPspDbSession.FieldIsNull(const Name: string): Boolean;
begin
  NeedOpen;
  Result := TSQLQuery(FQuery).FieldByName(Name).IsNull;
end;

function TPspDbSession.FieldInt(const Name: string): Integer;
begin
  NeedOpen;
  Result := TSQLQuery(FQuery).FieldByName(Name).AsInteger;
end;

function TPspDbSession.FieldFloat(const Name: string): Double;
begin
  NeedOpen;
  Result := TSQLQuery(FQuery).FieldByName(Name).AsFloat;
end;

function TPspDbSession.FieldCount: Integer;
begin
  NeedOpen;
  Result := TSQLQuery(FQuery).FieldCount;
end;

{ Da 1, come gli altri indici visti dalle pagine. }
function TPspDbSession.FieldName(Index: Integer): string;
begin
  NeedOpen;
  if (Index < 1) or (Index > TSQLQuery(FQuery).FieldCount) then
    raise Exception.CreateFmt('DB.FieldName: nessuna colonna con indice %d', [Index]);
  Result := TSQLQuery(FQuery).Fields[Index - 1].FieldName;
end;

procedure TPspDbSession.BeginTransaction(const Conn: string);
var
  C: TConn;
begin
  C := TConn(NeedConn(Conn));
  if C.Explicit then
    raise Exception.Create('DB.BeginTransaction: transazione già aperta su ' + Conn);
  if FQueryConn = C then
    CloseQuery;
  if not C.Transaction.Active then
    C.Transaction.StartTransaction;
  C.Explicit := True;
end;

procedure TPspDbSession.Commit(const Conn: string);
var
  C: TConn;
begin
  C := TConn(NeedConn(Conn));
  if not C.Explicit then
    raise Exception.Create('DB.Commit: nessuna transazione aperta su ' + Conn);
  C.Explicit := False;
  if FQueryConn = C then
    CloseQuery;
  if C.Transaction.Active then
    C.Transaction.Commit;
end;

procedure TPspDbSession.Rollback(const Conn: string);
var
  C: TConn;
begin
  C := TConn(NeedConn(Conn));
  if not C.Explicit then
    raise Exception.Create('DB.Rollback: nessuna transazione aperta su ' + Conn);
  C.Explicit := False;
  if FQueryConn = C then
    CloseQuery;
  if C.Transaction.Active then
    C.Transaction.Rollback;
end;

initialization
  ConnLock := TCriticalSection.Create;
  ClientLibsLock := TCriticalSection.Create;
  StoreFormat := DefaultFormatSettings;
  StoreFormat.DecimalSeparator := '.';

finalization
  ClientLibsLock.Free;
  ConnLock.Free;
end.
