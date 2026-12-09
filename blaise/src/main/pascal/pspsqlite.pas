{ Il collegamento a libsqlite3: le poche funzioni che servono, e due classi che trasformano i
  codici d'errore in eccezioni col messaggio di SQLite.

  Il compilatore aggiunge la libreria al programma da solo (external 'sqlite3'); la cerca col
  nome senza versione (libsqlite3.so), che arriva col pacchetto di sviluppo di SQLite.

  Un testo passa a SQLite come puntatore ai suoi byte più la lunghezza, e SQLite se ne fa una
  copia (SQLITE_TRANSIENT); un testo che torna si copia subito in una stringa nostra. }
unit pspsqlite;

interface

uses
  SysUtils, StrUtils, DateUtils, Net.Sockets, pspdbdriver;

const
  { i tipi con cui SQLite conserva un valore }
  SqliteInteger = 1;
  SqliteFloat = 2;
  SqliteText = 3;
  SqliteBlob = 4;
  SqliteNull = 5;

type
  ESqlite = class(Exception);

  TSqliteConnection = class(TPspDriverConnection)
  private
    FHandle: Pointer;
    { quando scade l'istruzione in corso, in millisecondi dall'epoca; 0 = mai }
    FDeadlineMs: Int64;
    FWatching: Boolean;
  public
    { Apre il file, creandolo se manca. }
    constructor Create(const FileName: string);
    destructor Destroy; override;
    procedure Close; override;
    { Una o più istruzioni senza parametri e senza righe da leggere. }
    procedure Exec(const Sql: string); override;
    function Prepare(const Sql: string): TPspDriverStatement; override;
    { Il messaggio dell'ultimo errore su questa connessione. }
    function ErrorText: string;
    function Changes: Int; override;
    function LastRowId: Int64; override;
    procedure SetBusyTimeout(Milliseconds: Int);
    { Da ora le istruzioni hanno questo tempo: oltre, SQLite le interrompe. }
    procedure SetDeadline(Milliseconds: Int64);
    property Handle: Pointer read FHandle;
  end;

  TSqliteStatement = class(TPspDriverStatement)
  private
    FConnection: TSqliteConnection;
    FHandle: Pointer;
    procedure Check(Code: Int32);
  public
    { Prepara la prima istruzione del testo; un errore di SQL è una ESqlite. }
    constructor Create(Connection: TSqliteConnection; const Sql: string);
    destructor Destroy; override;
    procedure Finalize; override;
    { La posizione del parametro :Name, senza badare a maiuscole e minuscole; 0 se non c'è. }
    function ParamIndex(const Name: string): Int; override;
    procedure BindText(Index: Int; const Value: string); override;
    procedure BindInteger(Index: Int; Value: Int64); override;
    procedure BindFloat(Index: Int; Value: Float64); override;
    procedure BindBoolean(Index: Int; Value: Boolean); override;
    procedure BindNull(Index: Int); override;
    { Un passo: vero se c'è una riga da leggere, falso se l'istruzione è finita. }
    function Step: Boolean; override;
    function ColumnCount: Int; override;
    function ColumnName(Column: Int): string; override;
    { Il tipo dichiarato nella tabella, '' per un'espressione. }
    function ColumnDeclaredType(Column: Int): string; override;
    { Il tipo del valore nella riga corrente: SqliteInteger … SqliteNull. }
    function ColumnType(Column: Int): Int; override;
    function ColumnText(Column: Int): string; override;
    function ColumnInteger(Column: Int): Int64; override;
    function ColumnFloat(Column: Int): Float64; override;
  end;

implementation

type
  TProgressCallback = function(User: Pointer): Int32; cdecl;

const
  SqliteOk = 0;
  SqliteRow = 100;
  SqliteDone = 101;
  SqliteOpenReadWrite = 2;
  SqliteOpenCreate = 4;
  { ogni quanti passi della macchina di SQLite si guarda l'orologio }
  ProgressSteps = 1000;

function sqlite3_open_v2(FileName: Pointer; out Handle: Pointer; Flags: Int32; Vfs: Pointer): Int32; cdecl; external 'sqlite3' name 'sqlite3_open_v2';
function sqlite3_close_v2(Handle: Pointer): Int32; cdecl; external 'sqlite3' name 'sqlite3_close_v2';
function sqlite3_exec(Handle: Pointer; Sql: Pointer; Callback: Pointer; User: Pointer; ErrorMessage: Pointer): Int32; cdecl; external 'sqlite3' name 'sqlite3_exec';
function sqlite3_errmsg(Handle: Pointer): Pointer; cdecl; external 'sqlite3' name 'sqlite3_errmsg';
function sqlite3_changes(Handle: Pointer): Int32; cdecl; external 'sqlite3' name 'sqlite3_changes';
function sqlite3_last_insert_rowid(Handle: Pointer): Int64; cdecl; external 'sqlite3' name 'sqlite3_last_insert_rowid';
function sqlite3_busy_timeout(Handle: Pointer; Milliseconds: Int32): Int32; cdecl; external 'sqlite3' name 'sqlite3_busy_timeout';
procedure sqlite3_progress_handler(Handle: Pointer; Steps: Int32; Callback: TProgressCallback; User: Pointer); cdecl; external 'sqlite3' name 'sqlite3_progress_handler';
function sqlite3_prepare_v2(Handle: Pointer; Sql: Pointer; Bytes: Int32; out Statement: Pointer; Tail: Pointer): Int32; cdecl; external 'sqlite3' name 'sqlite3_prepare_v2';
function sqlite3_finalize(Statement: Pointer): Int32; cdecl; external 'sqlite3' name 'sqlite3_finalize';
function sqlite3_step(Statement: Pointer): Int32; cdecl; external 'sqlite3' name 'sqlite3_step';
function sqlite3_bind_parameter_count(Statement: Pointer): Int32; cdecl; external 'sqlite3' name 'sqlite3_bind_parameter_count';
function sqlite3_bind_parameter_name(Statement: Pointer; Index: Int32): Pointer; cdecl; external 'sqlite3' name 'sqlite3_bind_parameter_name';
function sqlite3_bind_text(Statement: Pointer; Index: Int32; Text: Pointer; Bytes: Int32; Release: Pointer): Int32; cdecl; external 'sqlite3' name 'sqlite3_bind_text';
function sqlite3_bind_int64(Statement: Pointer; Index: Int32; Value: Int64): Int32; cdecl; external 'sqlite3' name 'sqlite3_bind_int64';
function sqlite3_bind_double(Statement: Pointer; Index: Int32; Value: Float64): Int32; cdecl; external 'sqlite3' name 'sqlite3_bind_double';
function sqlite3_bind_null(Statement: Pointer; Index: Int32): Int32; cdecl; external 'sqlite3' name 'sqlite3_bind_null';
function sqlite3_column_count(Statement: Pointer): Int32; cdecl; external 'sqlite3' name 'sqlite3_column_count';
function sqlite3_column_name(Statement: Pointer; Column: Int32): Pointer; cdecl; external 'sqlite3' name 'sqlite3_column_name';
function sqlite3_column_decltype(Statement: Pointer; Column: Int32): Pointer; cdecl; external 'sqlite3' name 'sqlite3_column_decltype';
function sqlite3_column_type(Statement: Pointer; Column: Int32): Int32; cdecl; external 'sqlite3' name 'sqlite3_column_type';
function sqlite3_column_text(Statement: Pointer; Column: Int32): Pointer; cdecl; external 'sqlite3' name 'sqlite3_column_text';
function sqlite3_column_bytes(Statement: Pointer; Column: Int32): Int32; cdecl; external 'sqlite3' name 'sqlite3_column_bytes';
function sqlite3_column_int64(Statement: Pointer; Column: Int32): Int64; cdecl; external 'sqlite3' name 'sqlite3_column_int64';
function sqlite3_column_double(Statement: Pointer; Column: Int32): Float64; cdecl; external 'sqlite3' name 'sqlite3_column_double';
function strlen(Text: Pointer): Int64; cdecl; external name 'strlen';

{ Un testo del C (che finisce con uno zero) in una stringa nostra; '' se il puntatore è nullo. }
function FromC(Text: Pointer): string;
begin
  if Text = nil then
    Exit('');
  Result := BytesToString(Text, Int(strlen(Text)));
end;

{ Chiamata da SQLite ogni ProgressSteps passi: un valore diverso da zero interrompe l'istruzione. }
function DeadlinePassed(User: Pointer): Int32; cdecl;
var
  Connection: TSqliteConnection;
begin
  Connection := TSqliteConnection(User);
  if (Connection.FDeadlineMs > 0) and (InstantNow().ToUnixMillis() > Connection.FDeadlineMs) then
    Result := 1
  else
    Result := 0;
end;

{ ---------- TSqliteConnection ---------- }

constructor TSqliteConnection.Create(const FileName: string);
var
  Code: Int32;
  Problem: string;
begin
  inherited Create();
  FHandle := nil;
  FDeadlineMs := 0;
  FWatching := False;
  if FileName = '' then
    raise ESqlite.Create('nome del file vuoto');
  Code := sqlite3_open_v2(Pointer(FileName), FHandle, SqliteOpenReadWrite or SqliteOpenCreate, nil);
  if Code <> SqliteOk then
  begin
    { anche quando fallisce SQLite può dare una connessione, da cui leggere il messaggio e da chiudere }
    Problem := 'non si apre';
    if FHandle <> nil then
    begin
      Problem := FromC(sqlite3_errmsg(FHandle));
      sqlite3_close_v2(FHandle);
      FHandle := nil;
    end;
    raise ESqlite.Create(Problem);
  end;
end;

destructor TSqliteConnection.Destroy;
begin
  Close();
  inherited Destroy();
end;

procedure TSqliteConnection.Close;
begin
  if FHandle = nil then
    Exit;
  sqlite3_close_v2(FHandle);
  FHandle := nil;
end;

function TSqliteConnection.ErrorText: string;
begin
  if FHandle = nil then
    Exit('connessione chiusa');
  Result := FromC(sqlite3_errmsg(FHandle));
end;

procedure TSqliteConnection.Exec(const Sql: string);
begin
  if FHandle = nil then
    raise ESqlite.Create('connessione chiusa');
  if Sql = '' then
    Exit;
  if sqlite3_exec(FHandle, Pointer(Sql), nil, nil, nil) <> SqliteOk then
    raise ESqlite.Create(ErrorText());
end;

function TSqliteConnection.Prepare(const Sql: string): TPspDriverStatement;
begin
  Result := TSqliteStatement.Create(Self, Sql);
end;

function TSqliteConnection.Changes: Int;
begin
  Result := sqlite3_changes(FHandle);
end;

function TSqliteConnection.LastRowId: Int64;
begin
  Result := sqlite3_last_insert_rowid(FHandle);
end;

procedure TSqliteConnection.SetBusyTimeout(Milliseconds: Int);
begin
  sqlite3_busy_timeout(FHandle, Int32(Milliseconds));
end;

procedure TSqliteConnection.SetDeadline(Milliseconds: Int64);
begin
  FDeadlineMs := InstantNow().ToUnixMillis() + Milliseconds;
  if not FWatching then
  begin
    { la connessione vive più a lungo delle sue istruzioni: il puntatore nudo resta valido }
    sqlite3_progress_handler(FHandle, ProgressSteps, @DeadlinePassed, Pointer(Self));
    FWatching := True;
  end;
end;

{ ---------- TSqliteStatement ---------- }

constructor TSqliteStatement.Create(Connection: TSqliteConnection; const Sql: string);
begin
  inherited Create();
  FConnection := Connection;
  FHandle := nil;
  if Connection.Handle = nil then
    raise ESqlite.Create('connessione chiusa');
  if Sql = '' then
    raise ESqlite.Create('istruzione vuota');
  Check(sqlite3_prepare_v2(Connection.Handle, Pointer(Sql), Int32(Length(Sql)), FHandle, nil));
  if FHandle = nil then
    raise ESqlite.Create('istruzione vuota');
end;

destructor TSqliteStatement.Destroy;
begin
  Finalize();
  inherited Destroy();
end;

procedure TSqliteStatement.Finalize;
begin
  if FHandle = nil then
    Exit;
  { se la connessione è già chiusa, SQLite ha tenuto in vita l'istruzione (close_v2): si libera qui }
  sqlite3_finalize(FHandle);
  FHandle := nil;
end;

procedure TSqliteStatement.Check(Code: Int32);
begin
  if Code <> SqliteOk then
    raise ESqlite.Create(FConnection.ErrorText());
end;

function TSqliteStatement.ParamIndex(const Name: string): Int;
var
  Index: Int;
  Wanted: string;
begin
  Result := 0;
  Wanted := ':' + LowerCase(Name);
  for Index := 1 to sqlite3_bind_parameter_count(FHandle) do
    if LowerCase(FromC(sqlite3_bind_parameter_name(FHandle, Int32(Index)))) = Wanted then
      Exit(Index);
end;

procedure TSqliteStatement.BindText(Index: Int; const Value: string);
var
  Empty: string;
begin
  if Value = '' then
  begin
    { un testo vuoto non ha byte a cui puntare: se ne dà uno qualsiasi, con lunghezza zero }
    Empty := ' ';
    Check(sqlite3_bind_text(FHandle, Int32(Index), Pointer(Empty), 0, Pointer(-1)));
  end
  else
    Check(sqlite3_bind_text(FHandle, Int32(Index), Pointer(Value), Int32(Length(Value)), Pointer(-1)));
end;

procedure TSqliteStatement.BindInteger(Index: Int; Value: Int64);
begin
  Check(sqlite3_bind_int64(FHandle, Int32(Index), Value));
end;

procedure TSqliteStatement.BindFloat(Index: Int; Value: Float64);
begin
  Check(sqlite3_bind_double(FHandle, Int32(Index), Value));
end;

procedure TSqliteStatement.BindBoolean(Index: Int; Value: Boolean);
begin
  if Value then
    BindInteger(Index, 1)
  else
    BindInteger(Index, 0);
end;

procedure TSqliteStatement.BindNull(Index: Int);
begin
  Check(sqlite3_bind_null(FHandle, Int32(Index)));
end;

function TSqliteStatement.Step: Boolean;
var
  Code: Int32;
begin
  Code := sqlite3_step(FHandle);
  if Code = SqliteRow then
    Exit(True);
  if Code <> SqliteDone then
    raise ESqlite.Create(FConnection.ErrorText());
  Result := False;
end;

function TSqliteStatement.ColumnCount: Int;
begin
  Result := sqlite3_column_count(FHandle);
end;

function TSqliteStatement.ColumnName(Column: Int): string;
begin
  Result := FromC(sqlite3_column_name(FHandle, Int32(Column)));
end;

function TSqliteStatement.ColumnDeclaredType(Column: Int): string;
begin
  Result := FromC(sqlite3_column_decltype(FHandle, Int32(Column)));
end;

function TSqliteStatement.ColumnType(Column: Int): Int;
begin
  Result := sqlite3_column_type(FHandle, Int32(Column));
end;

function TSqliteStatement.ColumnText(Column: Int): string;
var
  Text: Pointer;
  Bytes: Int32;
begin
  Text := sqlite3_column_text(FHandle, Int32(Column));
  Bytes := sqlite3_column_bytes(FHandle, Int32(Column));
  if (Text = nil) or (Bytes <= 0) then
    Exit('');
  Result := BytesToString(Text, Int(Bytes));
end;

function TSqliteStatement.ColumnInteger(Column: Int): Int64;
begin
  Result := sqlite3_column_int64(FHandle, Int32(Column));
end;

function TSqliteStatement.ColumnFloat(Column: Int): Float64;
begin
  Result := sqlite3_column_double(FHandle, Int32(Column));
end;

end.
