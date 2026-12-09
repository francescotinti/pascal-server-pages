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
    { file di opzioni scritti per la libreria MySQL (nome base=percorso), cancellati alla fine }
    FOptionFiles: TStringList;
    function GetCount: Integer;
    function GetIdleCount: Integer;
    { Connessioni a PostgreSQL e MySQL tenute aperte fra una pagina e l'altra: aprirne una
      costa millisecondi (su PostgreSQL un processo nuovo sul server). Take restituisce nil se
      non ce n'è una pronta; Give la riprende o la chiude. }
    function MysqlOptionFile(const Name: string): string;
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

  { Cifratura della connessione: quella che la libreria fa da sé; obbligatoria senza controllo
    di chi risponde; obbligatoria controllando certificato e nome del server. }
  TPspDbTls = (dtDefault, dtRequire, dtVerify);

  { Dove sta una base di dati: per SQLite solo Database (il file). }
  TPspDbTarget = record
    Kind: TPspDbKind;
    Host, User, Password, Database: string;
    Port: Integer;
    { ?socket=…: socket Unix al posto della rete (PostgreSQL: la cartella; MySQL: il file) }
    Socket: string;
    { ?tls=require oppure ?tls=verify&ca=FILE }
    Tls: TPspDbTls;
    CaFile: string;
  end;

  TPspDbSession = class;

  { Un'istruzione preparata e, per una select, le sue righe. Le pagine ne hanno sempre una
    (quella di DB.Prepare) e possono averne altre con DB.Query, per interrogare la base mentre
    scorrono le righe di un'altra select. Appartiene alla sessione, che la libera. }
  TPspDbStatement = class
  private
    FSession: TPspDbSession;
    FQuery: TObject;
    FQueryConn: TObject;
    FOpened: Boolean;
    function NeedQuery: TObject;
    procedure NeedOpen;
    procedure CloseQuery;
  public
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
    { Chiude le righe e libera il posto: DB.Query potrà riusare questo oggetto. }
    procedure Close;
  end;

  TPspDbSession = class
  private
    FRegistry: TPspDbRegistry;
    FConns: TList;
    FMain: TPspDbStatement;
    FExtra: TList;
    function NeedConn(const Name: string): TObject;
    { Vero se sulla connessione C c'è un'istruzione aperta diversa da Skip. }
    function OthersOpen(C: TObject; Skip: TPspDbStatement): Boolean;
    procedure CloseAllOn(C: TObject);
  public
    constructor Create(ARegistry: TPspDbRegistry);
    destructor Destroy; override;
    { L'istruzione principale: i metodi qui sotto sono i suoi. }
    procedure Prepare(const Conn, SQL: string);
    procedure Param(const Name: string; const V: Variant);
    procedure ParamNull(const Name: string);
    function Execute: Integer;
    function EOF: Boolean;
    procedure Next;
    function Field(const Name: string): string;
    function FieldIsNull(const Name: string): Boolean;
    function FieldInt(const Name: string): Integer;
    function FieldFloat(const Name: string): Double;
    function FieldCount: Integer;
    function FieldName(Index: Integer): string;
    { Un'altra istruzione, indipendente da quella principale: al più PspMaxOpenStatements
      aperte insieme. Resta della sessione: chi la riceve non la libera. }
    function Query(const Conn, SQL: string): TPspDbStatement;
    { L'identificativo generato dall'ultimo insert fatto su questa connessione. }
    function LastId(const Conn: string): Integer;
    procedure BeginTransaction(const Conn: string);
    procedure Commit(const Conn: string);
    procedure Rollback(const Conn: string);
  end;

const
  PspMaxOpenStatements = 32;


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
  {$ifdef unix}BaseUnix,{$endif} dynlibs, ctypes, SyncObjs, db, sqldb, sqlite3conn, pqconnection, postgres3dyn,
  mysql80conn, mysql80dyn, sqlite3dyn;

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
    { SQLite: istante (GetTickCount64) oltre il quale un'istruzione in corso viene interrotta }
    Deadline: QWord;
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
  Scheme, Rest, Auth, HostPort, Opts, Opt, Key, Val: string;
  P: Integer;
begin
  Result.Kind := dkSqlite;
  Result.Host := '';
  Result.User := '';
  Result.Password := '';
  Result.Port := 0;
  Result.Socket := '';
  Result.Tls := dtDefault;
  Result.CaFile := '';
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
  Rest := Copy(Rest, P + 1, MaxInt);
  { opzioni dopo il nome della base: ?socket=…&tls=…&ca=… }
  P := Pos('?', Rest);
  if P > 0 then
  begin
    Opts := Copy(Rest, P + 1, MaxInt) + '&';
    Rest := Copy(Rest, 1, P - 1);
    while Opts <> '' do
    begin
      Opt := Copy(Opts, 1, Pos('&', Opts) - 1);
      Delete(Opts, 1, Pos('&', Opts));
      if Opt = '' then
        Continue;
      Key := LowerCase(Copy(Opt, 1, Pos('=', Opt) - 1));
      Val := PercentDecode(Copy(Opt, Pos('=', Opt) + 1, MaxInt));
      if (Key = 'socket') and (Val <> '') and (Val[1] = '/') then
        Result.Socket := Val
      else if (Key = 'tls') and (LowerCase(Val) = 'require') then
        Result.Tls := dtRequire
      else if (Key = 'tls') and (LowerCase(Val) = 'verify') then
        Result.Tls := dtVerify
      else if (Key = 'ca') and (Val <> '') and (Val[1] = '/') then
        Result.CaFile := Val
      else
        raise Exception.Create('indirizzo della base ' + Name + ': opzione non riconosciuta "' + Opt +
          '" (ammesse socket=/percorso, tls=require, tls=verify, ca=/file)');
    end;
    { righe che finirebbero in un file di opzioni: niente a-capo }
    if (Pos(#10, Result.Socket + Result.CaFile) > 0) or (Pos(#13, Result.Socket + Result.CaFile) > 0) then
      raise Exception.Create('indirizzo della base ' + Name + ': percorso non valido');
    if (Result.Tls = dtVerify) and (Result.CaFile = '') then
      raise Exception.Create('indirizzo della base ' + Name + ': tls=verify vuole anche ca=/file con il certificato dell''autorità');
    if (Result.CaFile <> '') and (Result.Tls <> dtVerify) then
      raise Exception.Create('indirizzo della base ' + Name + ': ca= serve solo con tls=verify');
  end;
  Result.Database := PercentDecode(Rest);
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
  if (Result.User = '') or (Result.Host = '') or (Result.Database = '') then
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

{ La libreria MySQL caricata è quella di MariaDB? Le due capiscono opzioni diverse. }
function MysqlLibIsMariaDb: Boolean;
begin
  Result := GetProcedureAddress(MysqlLibraryHandle, 'mariadb_get_infov') <> nil;
end;

{ Socket e cifratura per MySQL passano da un file di opzioni: è l'unico modo che vale sia per
  la libreria di Oracle sia per quella di MariaDB (i numeri delle opzioni di mysql_options sono
  diversi fra le due, e il connettore di FPC non passa il socket alla connessione). Il file non
  contiene segreti, solo percorsi. Restituisce '' se non serve. }
function WriteMysqlOptionFile(const T: TPspDbTarget): string;
var
  Text, Rnd: string;
  Buf: array[0..7] of Byte;
  F: TFileStream;
  I: Integer;
  {$ifdef unix}
  Fd: cint;
  {$endif}
begin
  Result := '';
  Text := '';
  if T.Socket <> '' then
    Text := Text + 'socket=' + T.Socket + LineEnding;
  if MysqlLibIsMariaDb then
  begin
    case T.Tls of
      dtRequire: Text := Text + 'ssl-enforce=1' + LineEnding + 'ssl-verify-server-cert=0' + LineEnding;
      dtVerify: Text := Text + 'ssl-enforce=1' + LineEnding + 'ssl-ca=' + T.CaFile + LineEnding +
        'ssl-verify-server-cert=1' + LineEnding;
    end;
  end
  else
  begin
    case T.Tls of
      dtRequire: Text := Text + 'ssl-mode=REQUIRED' + LineEnding;
      dtVerify: Text := Text + 'ssl-mode=VERIFY_IDENTITY' + LineEnding + 'ssl-ca=' + T.CaFile + LineEnding;
    end;
  end;
  if Text = '' then
    Exit;
  Text := '[psp]' + LineEnding + Text;
  F := TFileStream.Create('/dev/urandom', fmOpenRead or fmShareDenyNone);
  try
    F.ReadBuffer(Buf, SizeOf(Buf));
  finally
    F.Free;
  end;
  Rnd := '';
  for I := 0 to High(Buf) do
    Rnd := Rnd + IntToHex(Buf[I], 2);
  Result := IncludeTrailingPathDelimiter(GetTempDir(False)) + 'psp-db-' + LowerCase(Rnd) + '.cnf';
  {$ifdef unix}
  Fd := fpOpen(Result, O_WRONLY or O_CREAT or O_EXCL, &600);
  if Fd < 0 then
    raise Exception.Create('DB: non riesco a scrivere il file di opzioni ' + Result);
  fpWrite(Fd, Text[1], Length(Text));
  fpClose(Fd);
  {$endif}
end;

{ ---------- TPspDbRegistry ---------- }

constructor TPspDbRegistry.Create;
begin
  FNames := TStringList.Create;
  FPaths := TStringList.Create;
  FIdle := TList.Create;
  FIdleLock := TCriticalSection.Create;
  FOptionFiles := TStringList.Create;
  MaxIdle := 8;
end;

{ Il file di opzioni di una base MySQL, scritto la prima volta che serve (la libreria dev'essere
  già caricata: da lei dipende che cosa scriverci). }
function TPspDbRegistry.MysqlOptionFile(const Name: string): string;
var
  Path: string;
  I: Integer;
begin
  ClientLibsLock.Acquire;
  try
    I := FOptionFiles.IndexOfName(LowerCase(Name));
    if I >= 0 then
      Exit(FOptionFiles.ValueFromIndex[I]);
    Find(Name, Path);
    Result := WriteMysqlOptionFile(PspParseDbTarget(Name, Path));
    if Result = '' then
      FOptionFiles.Add(LowerCase(Name) + '=')
    else
      FOptionFiles.Add(LowerCase(Name) + '=' + Result);
  finally
    ClientLibsLock.Release;
  end;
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
  for I := 0 to FOptionFiles.Count - 1 do
    if FOptionFiles.ValueFromIndex[I] <> '' then
      DeleteFile(FOptionFiles.ValueFromIndex[I]);
  FOptionFiles.Free;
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
  { SQLite, dopo certi errori (un'istruzione interrotta mentre scriveva, disco pieno), annulla da
    sé l'intera transazione; SQLdb la crede ancora aperta e il suo Rollback fallirebbe con
    "no transaction is active", anche alla chiusura della connessione. Si riapre una transazione
    vuota, così i due tornano d'accordo e l'annullamento che segue riesce. }
  try
    if (C.Kind = dkSqlite) and C.Transaction.Active and (sqlite3_get_autocommit(C.Connection.Handle) <> 0) then
      sqlite3_exec(C.Connection.Handle, 'BEGIN', nil, nil, nil);
  except
  end;
  if C.Unproven and (Registry <> nil) then
    Registry.DropIdle(C.Name);
  C.Unproven := False;
end;

{ Tetto di durata di un'istruzione, fatto rispettare dal server della base. Una connessione
  riusata tiene quello che aveva: si riscrive solo se è cambiato. }
{ SQLite non ha un tempo massimo per istruzione: lo si ottiene facendosi richiamare ogni tanto
  mentre lavora, e rispondendo "basta" passata la scadenza. Gira nel thread della richiesta, dentro
  la chiamata a SQLite: legge solo un campo della connessione. }
function SqliteProgress(User: Pointer): cint; cdecl;
begin
  Result := Ord(GetTickCount64 > TConn(User).Deadline);
end;

procedure ApplyTimeout(C: TConn; Ms: Integer);
begin
  if C.Kind = dkSqlite then
  begin
    { la scadenza si rinnova a ogni pagina che prende la connessione: il tempo è quello della
      pagina, contato dal suo primo uso di questa base. Ogni 1000 passi della macchina di SQLite
      (pochi microsecondi) costa un confronto. }
    C.Deadline := GetTickCount64 + QWord(Ms);
    if C.TimeoutMs = 0 then
      sqlite3_progress_handler(C.Connection.Handle, 1000, @SqliteProgress, C);
    C.TimeoutMs := Ms;
    Exit;
  end;
  if C.TimeoutMs = Ms then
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
  FExtra := TList.Create;
  FMain := TPspDbStatement.Create;
  FMain.FSession := Self;
end;

destructor TPspDbSession.Destroy;
var
  I: Integer;
begin
  { prima le istruzioni, poi le connessioni su cui lavorano }
  for I := 0 to FExtra.Count - 1 do
  begin
    try
      TPspDbStatement(FExtra[I]).FQuery.Free;
    except
    end;
    TObject(FExtra[I]).Free;
  end;
  FExtra.Free;
  try
    FMain.FQuery.Free;
  except
  end;
  FMain.Free;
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
  OptFile, Msg: string;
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
    OptFile := '';
    if T.Kind = dkMysql then
      OptFile := FRegistry.MysqlOptionFile(Name);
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
            case T.Tls of
              dtRequire: C.Connection.Params.Add('sslmode=require');
              dtVerify:
                begin
                  C.Connection.Params.Add('sslmode=verify-full');
                  C.Connection.Params.Add('sslrootcert=' + T.CaFile);
                end;
            end;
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
            if OptFile <> '' then
            begin
              C.Connection.Params.Add('MYSQL_READ_DEFAULT_FILE=' + OptFile);
              C.Connection.Params.Add('MYSQL_READ_DEFAULT_GROUP=psp');
            end;
          end;
      else
        C.Connection := TSQLite3Connection.Create(nil);
      end;
      C.Transaction := TSQLTransaction.Create(nil);
      C.Connection.DatabaseName := T.Database;
      if T.Kind <> dkSqlite then
      begin
        C.Connection.HostName := T.Host;
        { socket Unix: per PostgreSQL l'host è la cartella del socket; per MySQL il percorso sta
          nel file di opzioni e l'host dev'essere localhost perché la libreria lo usi }
        if T.Socket <> '' then
        begin
          if T.Kind = dkPostgres then
            C.Connection.HostName := T.Socket
          else
            C.Connection.HostName := 'localhost';
        end;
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
        begin
          Msg := E.Message;
          { il connettore MySQL di FPC dice solo "Server connect failed.": almeno il codice }
          if (T.Kind = dkMysql) and (E is ESQLDatabaseError) and (ESQLDatabaseError(E).ErrorCode <> 0) then
            Msg := Msg + ' (errore MySQL ' + IntToStr(ESQLDatabaseError(E).ErrorCode) + ')';
          if T.Password <> '' then
            Msg := StringReplace(Msg, T.Password, '***', [rfReplaceAll]);
          raise Exception.Create('DB ' + Name + ': ' + Msg);
        end;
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
          { Difetto di SQLdb aggirato: ExecuteDirect apre una transazione, e dentro una
            transazione SQLite ignora «PRAGMA foreign_keys» senza dire nulla (le chiavi esterne
            restavano spente). Si chiude la transazione e si parla a SQLite direttamente. }
          if C.Transaction.Active then
            C.Transaction.Commit;
          if sqlite3_exec(C.Connection.Handle, 'PRAGMA foreign_keys = ON', nil, nil, nil) <> SQLITE_OK then
            raise Exception.Create('DB ' + Name + ': non si accendono le chiavi esterne');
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

procedure TPspDbStatement.CloseQuery;
var
  C: TConn;
begin
  if FQuery = nil then
    Exit;
  C := TConn(FQueryConn);
  FreeAndNil(FQuery);
  FQueryConn := nil;
  FOpened := False;
  { una select lascia aperta una transazione di lettura: si chiude, se non è della pagina e se
    nessun'altra istruzione sta ancora leggendo da questa connessione (confermare la
    transazione chiuderebbe anche le sue righe) }
  if (C <> nil) and (not C.Explicit) and C.Transaction.Active and not FSession.OthersOpen(C, Self) then
    C.Transaction.Commit;
end;

procedure TPspDbStatement.Prepare(const Conn, SQL: string);
var
  C: TConn;
  Q: TSQLQuery;
begin
  if Pos('''', SQL) > 0 then
    raise Exception.Create('DB: l''istruzione contiene un apice: i valori vanno passati con :nome e DB.Param');
  if Trim(SQL) = '' then
    raise Exception.Create('DB: istruzione vuota');
  CloseQuery;
  C := TConn(FSession.NeedConn(Conn));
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

function TPspDbStatement.NeedQuery: TObject;
begin
  if FQuery = nil then
    raise Exception.Create('DB: nessuna istruzione preparata (manca DB.Prepare)');
  Result := FQuery;
end;

procedure TPspDbStatement.Param(const Name: string; const V: Variant);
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

procedure TPspDbStatement.ParamNull(const Name: string);
begin
  Param(Name, Null);
end;

function TPspDbStatement.Execute: Integer;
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
    begin
      { con un'altra select aperta sulla stessa connessione la conferma deve lasciarla aperta }
      if FSession.OthersOpen(C, Self) then
        C.Transaction.CommitRetaining
      else
        C.Transaction.Commit;
    end;
  except
    MarkFailed(FSession.FRegistry, C);
    try
      if (not C.Explicit) and C.Transaction.Active then
      begin
        if FSession.OthersOpen(C, Self) then
          C.Transaction.RollbackRetaining
        else
          C.Transaction.Rollback;
      end;
    except
    end;
    CloseQuery;
    raise;
  end;
  CloseQuery;
end;

procedure TPspDbStatement.NeedOpen;
begin
  NeedQuery;
  if not FOpened then
  begin
    try
      TSQLQuery(FQuery).Open;
    except
      MarkFailed(FSession.FRegistry, TConn(FQueryConn));
      raise;
    end;
    TConn(FQueryConn).Unproven := False;
    FOpened := True;
  end;
end;

function TPspDbStatement.EOF: Boolean;
begin
  NeedOpen;
  Result := TSQLQuery(FQuery).EOF;
end;

procedure TPspDbStatement.Next;
begin
  NeedOpen;
  try
    TSQLQuery(FQuery).Next;
  except
    MarkFailed(FSession.FRegistry, TConn(FQueryConn));
    raise;
  end;
end;

function TPspDbStatement.Field(const Name: string): string;
begin
  NeedOpen;
  Result := TSQLQuery(FQuery).FieldByName(Name).AsString;
end;

function TPspDbStatement.FieldIsNull(const Name: string): Boolean;
begin
  NeedOpen;
  Result := TSQLQuery(FQuery).FieldByName(Name).IsNull;
end;

function TPspDbStatement.FieldInt(const Name: string): Integer;
begin
  NeedOpen;
  Result := TSQLQuery(FQuery).FieldByName(Name).AsInteger;
end;

function TPspDbStatement.FieldFloat(const Name: string): Double;
begin
  NeedOpen;
  Result := TSQLQuery(FQuery).FieldByName(Name).AsFloat;
end;

function TPspDbStatement.FieldCount: Integer;
begin
  NeedOpen;
  Result := TSQLQuery(FQuery).FieldCount;
end;

{ Da 1, come gli altri indici visti dalle pagine. }
function TPspDbStatement.FieldName(Index: Integer): string;
begin
  NeedOpen;
  if (Index < 1) or (Index > TSQLQuery(FQuery).FieldCount) then
    raise Exception.CreateFmt('DB.FieldName: nessuna colonna con indice %d', [Index]);
  Result := TSQLQuery(FQuery).Fields[Index - 1].FieldName;
end;

procedure TPspDbStatement.Close;
begin
  CloseQuery;
end;

{ ---------- la sessione: istruzione principale, istruzioni in più, transazioni ---------- }

procedure TPspDbSession.Prepare(const Conn, SQL: string);
begin
  FMain.Prepare(Conn, SQL);
end;

procedure TPspDbSession.Param(const Name: string; const V: Variant);
begin
  FMain.Param(Name, V);
end;

procedure TPspDbSession.ParamNull(const Name: string);
begin
  FMain.ParamNull(Name);
end;

function TPspDbSession.Execute: Integer;
begin
  Result := FMain.Execute;
end;

function TPspDbSession.EOF: Boolean;
begin
  Result := FMain.EOF;
end;

procedure TPspDbSession.Next;
begin
  FMain.Next;
end;

function TPspDbSession.Field(const Name: string): string;
begin
  Result := FMain.Field(Name);
end;

function TPspDbSession.FieldIsNull(const Name: string): Boolean;
begin
  Result := FMain.FieldIsNull(Name);
end;

function TPspDbSession.FieldInt(const Name: string): Integer;
begin
  Result := FMain.FieldInt(Name);
end;

function TPspDbSession.FieldFloat(const Name: string): Double;
begin
  Result := FMain.FieldFloat(Name);
end;

function TPspDbSession.FieldCount: Integer;
begin
  Result := FMain.FieldCount;
end;

function TPspDbSession.FieldName(Index: Integer): string;
begin
  Result := FMain.FieldName(Index);
end;

function TPspDbSession.OthersOpen(C: TObject; Skip: TPspDbStatement): Boolean;
var
  I: Integer;
begin
  Result := (FMain <> Skip) and (FMain.FQuery <> nil) and (FMain.FQueryConn = C);
  for I := 0 to FExtra.Count - 1 do
    if (FExtra[I] <> Pointer(Skip)) and (TPspDbStatement(FExtra[I]).FQuery <> nil) and
      (TPspDbStatement(FExtra[I]).FQueryConn = C) then
      Result := True;
end;

procedure TPspDbSession.CloseAllOn(C: TObject);
var
  I: Integer;
begin
  for I := 0 to FExtra.Count - 1 do
    if TPspDbStatement(FExtra[I]).FQueryConn = C then
      TPspDbStatement(FExtra[I]).CloseQuery;
  if FMain.FQueryConn = C then
    FMain.CloseQuery;
end;

{ Un oggetto chiuso viene riusato: una pagina che apre e chiude un'istruzione a ogni giro di un
  ciclo non ne accumula. }
function TPspDbSession.Query(const Conn, SQL: string): TPspDbStatement;
var
  I: Integer;
begin
  Result := nil;
  for I := 0 to FExtra.Count - 1 do
    if TPspDbStatement(FExtra[I]).FQuery = nil then
    begin
      Result := TPspDbStatement(FExtra[I]);
      Break;
    end;
  if Result = nil then
  begin
    if FExtra.Count >= PspMaxOpenStatements then
      raise Exception.CreateFmt('DB.Query: troppe istruzioni aperte insieme (al più %d): chiudi con Close quelle finite',
        [PspMaxOpenStatements]);
    Result := TPspDbStatement.Create;
    Result.FSession := Self;
    FExtra.Add(Result);
  end;
  Result.Prepare(Conn, SQL);
end;

function TPspDbSession.LastId(const Conn: string): Integer;
var
  C: TConn;
  Q: TSQLQuery;
  V: Int64;
begin
  C := TConn(NeedConn(Conn));
  V := 0;
  Q := TSQLQuery.Create(nil);
  try
    Q.DataBase := C.Connection;
    Q.Transaction := C.Transaction;
    case C.Kind of
      dkPostgres: Q.SQL.Text := 'select lastval() as id';
      dkMysql: Q.SQL.Text := 'select last_insert_id() as id';
    else
      Q.SQL.Text := 'select last_insert_rowid() as id';
    end;
    try
      Q.Open;
      V := Q.Fields[0].AsLargeInt;
      Q.Close;
    except
      { PostgreSQL: errore se in questa connessione nessun insert ha ancora generato un id; la
        transazione implicita resta guasta e va annullata }
      try
        if (not C.Explicit) and C.Transaction.Active and not OthersOpen(C, nil) then
          C.Transaction.Rollback;
      except
      end;
      raise Exception.Create('DB.LastId: su ' + Conn + ' nessun identificativo generato da un insert di questa pagina');
    end;
  finally
    Q.Free;
  end;
  if (not C.Explicit) and C.Transaction.Active and not OthersOpen(C, nil) then
    C.Transaction.Commit;
  if (V < 0) or (V > High(Integer)) then
    raise Exception.Create('DB.LastId: identificativo oltre i 32 bit, non rappresentabile in una pagina');
  Result := V;
end;

procedure TPspDbSession.BeginTransaction(const Conn: string);
var
  C: TConn;
begin
  C := TConn(NeedConn(Conn));
  if C.Explicit then
    raise Exception.Create('DB.BeginTransaction: transazione già aperta su ' + Conn);
  CloseAllOn(C);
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
  { le istruzioni si chiudono finché la transazione è ancora della pagina: vedi Rollback }
  CloseAllOn(C);
  C.Explicit := False;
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
  { Prima si chiudono le istruzioni, poi la transazione smette d'essere della pagina. Al
    contrario, chiudere una select ancora aperta confermava la transazione (CloseQuery lo fa
    per quelle che non sono della pagina) e l'annullamento non annullava più nulla. }
  CloseAllOn(C);
  C.Explicit := False;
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
