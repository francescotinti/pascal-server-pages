{ PostgreSQL per le pagine: il collegamento a libpq.

  La libreria (libpq.so.5) si carica quando serve, con dlopen: il programma non la chiede per
  partire, e chi usa solo SQLite non deve averla installata. Non serve il pacchetto di sviluppo.

  I valori viaggiano sempre come parametri (PQexecParams), mai dentro il testo dell'istruzione:
  i :nome diventano $1, $2…, e ogni valore parte col tipo che gli dà la versione per Free
  Pascal (testo, intero a 64 bit, reale, intero per un booleano, sconosciuto per un nullo).
  Il risultato arriva tutto insieme, come testo; il tipo di ogni colonna viene dal suo OID. }
unit psppg;

interface

uses
  SysUtils, StrUtils, Generics.Collections, Net.Sockets, pspscript, pspdbdriver;

type
  EPostgres = class(Exception);

  TPgConnection = class(TPspDriverConnection)
  private
    FHandle: Pointer;
    FChanges: Int;
    { il messaggio di una connessione fallita può riportare l'indirizzo: la parola d'ordine non
      deve finire in una pagina d'errore }
    FSecret: string;
    function Clean(const Message: string): string;
  public
    { Host può essere la cartella di un socket Unix. SslMode: '', 'require' o 'verify-full'
      (con CaFile). Un'eccezione se la connessione non riesce. }
    constructor Create(const Host: string; Port: Int; const User, Password, Database, SslMode, CaFile: string);
    procedure Close; override;
    procedure Exec(const Sql: string); override;
    function Prepare(const Sql: string): TPspDriverStatement; override;
    function Changes: Int; override;
    function LastRowId: Int64; override;
  end;

  TPgStatement = class(TPspDriverStatement)
  private
    FConnection: TPgConnection;
    { l'istruzione con $1, $2… al posto dei :nome }
    FSql: string;
    FNames: TList<String>;
    FValues: TList<String>;
    FNulls: TList<Boolean>;
    FTypes: TList<Int>;
    FReply: Pointer;
    FRow, FRows: Int;
    FExecuted: Boolean;
    procedure Run;
    function Oid(Column: Int): Int;
  public
    constructor Create(Connection: TPgConnection; const Sql: string);
    procedure Finalize; override;
    function ParamIndex(const Name: string): Int; override;
    procedure BindText(Index: Int; const Value: string); override;
    procedure BindInteger(Index: Int; Value: Int64); override;
    procedure BindFloat(Index: Int; Value: Float64); override;
    procedure BindBoolean(Index: Int; Value: Boolean); override;
    procedure BindNull(Index: Int); override;
    function Step: Boolean; override;
    function ColumnCount: Int; override;
    function ColumnName(Column: Int): string; override;
    function ColumnDeclaredType(Column: Int): string; override;
    function ColumnType(Column: Int): Int; override;
    function ColumnText(Column: Int): string; override;
    function ColumnInteger(Column: Int): Int64; override;
    function ColumnFloat(Column: Int): Float64; override;
    function ColumnMomentShift(Column: Int): Float64; override;
  end;

{ Carica libpq; un'eccezione che dice che cosa manca se non c'è. Va chiamata all'avvio, quando
  il programma ha ancora un filo solo. }
procedure PspPgLoad;
{ L'istruzione con $1, $2… al posto dei :nome (lo stesso nome ha lo stesso numero; «::» è un
  cambio di tipo e resta), e in Names i nomi in minuscolo nell'ordine dei numeri. }
function PspPgNumbered(const Sql: string; Names: TList<String>): string;
{ Lo stato SQL (cinque caratteri) dentro il messaggio di un errore di questo motore; '' se non c'è. }
function PspPgSqlState(const Message: string): string;

implementation

type
  TPgConnect = function(Keywords, Values: Pointer; ExpandName: Int32): Pointer; cdecl;
  TPgHandleToInt = function(Handle: Pointer): Int32; cdecl;
  TPgHandleToText = function(Handle: Pointer): Pointer; cdecl;
  TPgHandleProcedure = procedure(Handle: Pointer); cdecl;
  TPgExec = function(Handle, Command: Pointer): Pointer; cdecl;
  TPgExecParams = function(Handle, Command: Pointer; Count: Int32; Types, Values, Lengths, Formats: Pointer;
    ResultFormat: Int32): Pointer; cdecl;
  TPgErrorField = function(Reply: Pointer; Field: Int32): Pointer; cdecl;
  TPgColumnText = function(Reply: Pointer; Column: Int32): Pointer; cdecl;
  TPgColumnInt = function(Reply: Pointer; Column: Int32): Int32; cdecl;
  TPgCellText = function(Reply: Pointer; Row, Column: Int32): Pointer; cdecl;
  TPgCellInt = function(Reply: Pointer; Row, Column: Int32): Int32; cdecl;

function c_dlopen(Name: Pointer; Flags: Int32): Pointer; external name 'dlopen';
function c_dlsym(Handle, Name: Pointer): Pointer; external name 'dlsym';
function c_malloc(Size: UInt64): Pointer; external name 'malloc';
procedure c_free(Memory: Pointer); external name 'free';
function c_memset(Target: Pointer; Value: Int32; Count: UInt64): Pointer; external name 'memset';
function c_memcpy(Target, Source: Pointer; Count: UInt64): Pointer; external name 'memcpy';
function c_strlen(Text: Pointer): Int64; external name 'strlen';

const
  LibraryName = 'libpq.so.5';
  LoadNow = 2;
  ConnectionOk = 0;
  ReplyCommandOk = 1;
  ReplyRowsOk = 2;
  { PG_DIAG_SQLSTATE }
  FieldSqlState = 67;
  ConnectTimeoutSeconds = '5';
  { gli OID dei tipi di PostgreSQL che contano }
  OidBool = 16;
  OidInt8 = 20;
  OidInt2 = 21;
  OidInt4 = 23;
  OidText = 25;
  OidOid = 26;
  OidFloat4 = 700;
  OidFloat8 = 701;
  OidMoney = 790;
  OidDate = 1082;
  OidTime = 1083;
  OidTimestamp = 1114;
  OidTimestampZone = 1184;
  OidTimeZone = 1266;
  OidNumeric = 1700;
  StateMarker = ' (stato SQL ';

var
  GLoaded: Boolean;
  PQconnectdbParams: TPgConnect;
  PQstatus: TPgHandleToInt;
  PQerrorMessage: TPgHandleToText;
  PQfinish: TPgHandleProcedure;
  PQexec: TPgExec;
  PQexecParams: TPgExecParams;
  PQresultStatus: TPgHandleToInt;
  PQresultErrorMessage: TPgHandleToText;
  PQresultErrorField: TPgErrorField;
  PQclear: TPgHandleProcedure;
  PQntuples: TPgHandleToInt;
  PQnfields: TPgHandleToInt;
  PQcmdTuples: TPgHandleToText;
  PQfname: TPgColumnText;
  PQftype: TPgColumnInt;
  PQgetvalue: TPgCellText;
  PQgetlength: TPgCellInt;
  PQgetisnull: TPgCellInt;

function Symbol(Handle: Pointer; const Name: string): Pointer;
begin
  Result := c_dlsym(Handle, Pointer(Name));
  if Result = nil then
    raise EPostgres.Create('DB: la libreria client di PostgreSQL (' + LibraryName + ') non ha la funzione ' + Name);
end;

procedure PspPgLoad;
var
  Handle: Pointer;
  Name: string;
begin
  if GLoaded then
    Exit;
  Name := LibraryName;
  Handle := c_dlopen(Pointer(Name), LoadNow);
  if Handle = nil then
    raise EPostgres.Create('DB: la libreria client di PostgreSQL (' + LibraryName + ') non si carica: va installata (libpq, libpq5)');
  PQconnectdbParams := TPgConnect(Symbol(Handle, 'PQconnectdbParams'));
  PQstatus := TPgHandleToInt(Symbol(Handle, 'PQstatus'));
  PQerrorMessage := TPgHandleToText(Symbol(Handle, 'PQerrorMessage'));
  PQfinish := TPgHandleProcedure(Symbol(Handle, 'PQfinish'));
  PQexec := TPgExec(Symbol(Handle, 'PQexec'));
  PQexecParams := TPgExecParams(Symbol(Handle, 'PQexecParams'));
  PQresultStatus := TPgHandleToInt(Symbol(Handle, 'PQresultStatus'));
  PQresultErrorMessage := TPgHandleToText(Symbol(Handle, 'PQresultErrorMessage'));
  PQresultErrorField := TPgErrorField(Symbol(Handle, 'PQresultErrorField'));
  PQclear := TPgHandleProcedure(Symbol(Handle, 'PQclear'));
  PQntuples := TPgHandleToInt(Symbol(Handle, 'PQntuples'));
  PQnfields := TPgHandleToInt(Symbol(Handle, 'PQnfields'));
  PQcmdTuples := TPgHandleToText(Symbol(Handle, 'PQcmdTuples'));
  PQfname := TPgColumnText(Symbol(Handle, 'PQfname'));
  PQftype := TPgColumnInt(Symbol(Handle, 'PQftype'));
  PQgetvalue := TPgCellText(Symbol(Handle, 'PQgetvalue'));
  PQgetlength := TPgCellInt(Symbol(Handle, 'PQgetlength'));
  PQgetisnull := TPgCellInt(Symbol(Handle, 'PQgetisnull'));
  GLoaded := True;
end;

{ Un testo del C (che finisce con uno zero) in una stringa nostra; '' se il puntatore è nullo. }
function FromC(Text: Pointer): string;
begin
  if Text = nil then
    Exit('');
  Result := BytesToString(Text, Int(c_strlen(Text)));
end;

{ Una copia del testo che finisce con uno zero, da liberare con free: un puntatore che resta
  valido finché serve alla libreria, anche per un testo vuoto. }
function ToC(const Text: string): Pointer;
begin
  Result := c_malloc(UInt64(Length(Text) + 1));
  c_memset(Result, 0, UInt64(Length(Text) + 1));
  if Length(Text) > 0 then
    c_memcpy(Result, Pointer(Text), UInt64(Length(Text)));
end;

procedure PutPointer(Table: Pointer; Index: Int; Value: Pointer);
begin
  c_memcpy(Pointer(UInt64(Table) + UInt64(Index * 8)), @Value, 8);
end;

{ Il valore passa per una variabile locale: con @Result il compilatore (Blaise 0.17.0-SNAPSHOT) si ferma
  con «address taken of promoted register» compilando chi chiama. }
function GetPointer(Table: Pointer; Index: Int): Pointer;
var
  Slot: Pointer;
begin
  Slot := nil;
  c_memcpy(@Slot, Pointer(UInt64(Table) + UInt64(Index * 8)), 8);
  Result := Slot;
end;

function IsNameByte(Code: Int): Boolean;
begin
  Result := ((Code >= 65) and (Code <= 90)) or ((Code >= 97) and (Code <= 122)) or ((Code >= 48) and (Code <= 57))
    or (Code = 95);
end;

function PspPgNumbered(const Sql: string; Names: TList<String>): string;
var
  Builder: TStringBuilder;
  Position, Start, Index, Number: Int;
  Name: string;
begin
  Builder := TStringBuilder.Create();
  Position := 0;
  Start := 0;
  while Position < Length(Sql) do
  begin
    if (Sql[Position] = 58) and (Position + 1 < Length(Sql)) and IsNameByte(Sql[Position + 1])
      and ((Position = 0) or (Sql[Position - 1] <> 58)) then
    begin
      Builder.Append(Copy(Sql, Start, Position - Start));
      Start := Position + 1;
      Position := Start;
      while (Position < Length(Sql)) and IsNameByte(Sql[Position]) do
        Position := Position + 1;
      Name := LowerCase(Copy(Sql, Start, Position - Start));
      Number := 0;
      for Index := 0 to Names.Count - 1 do
        if Names[Index] = Name then
          Number := Index + 1;
      if Number = 0 then
      begin
        Names.Add(Name);
        Number := Names.Count;
      end;
      Builder.Append('$' + IntToStr(Number));
      Start := Position;
    end
    else
      Position := Position + 1;
  end;
  Builder.Append(Copy(Sql, Start, Length(Sql) - Start));
  Result := Builder.ToString();
end;

function PspPgSqlState(const Message: string): string;
var
  Position: Int;
begin
  Result := '';
  Position := Pos(StateMarker, Message);
  if (Position >= 0) and (Position + Length(StateMarker) + 5 <= Length(Message)) then
    Result := Copy(Message, Position + Length(StateMarker), 5);
end;

{ Il messaggio di un risultato fallito, su una riga, con lo stato SQL in coda. }
function ReplyProblem(Reply: Pointer; Connection: Pointer): string;
var
  State: string;
begin
  if Reply = nil then
    Exit(Trim(FromC(PQerrorMessage(Connection))));
  Result := Trim(FromC(PQresultErrorMessage(Reply)));
  if Result = '' then
    Result := Trim(FromC(PQerrorMessage(Connection)));
  State := FromC(PQresultErrorField(Reply, FieldSqlState));
  if State <> '' then
    Result := Result + StateMarker + State + ')';
end;

function ParseInteger(const Text: string): Int64;
var
  Index: Int;
  Negative: Boolean;
begin
  Result := 0;
  Negative := (Length(Text) > 0) and (Text[0] = 45);
  for Index := 0 to Length(Text) - 1 do
    if (Text[Index] >= 48) and (Text[Index] <= 57) then
      Result := Result * 10 + (Text[Index] - 48)
    else if (Index > 0) or not Negative then
      Break;
  if Negative then
    Result := -Result;
end;

{ ---------- TPgConnection ---------- }

constructor TPgConnection.Create(const Host: string; Port: Int; const User, Password, Database, SslMode, CaFile: string);
var
  Keys, Texts: TList<String>;
  Keywords, Values: Pointer;
  Index: Int;
  Problem: string;
begin
  inherited Create();
  FHandle := nil;
  FChanges := 0;
  FSecret := Password;
  PspPgLoad();
  Keys := TList<String>.Create();
  Texts := TList<String>.Create();
  Keys.Add('host'); Texts.Add(Host);
  if Port > 0 then
  begin
    Keys.Add('port'); Texts.Add(IntToStr(Port));
  end;
  Keys.Add('dbname'); Texts.Add(Database);
  Keys.Add('user'); Texts.Add(User);
  if Password <> '' then
  begin
    Keys.Add('password'); Texts.Add(Password);
  end;
  Keys.Add('client_encoding'); Texts.Add('UTF8');
  Keys.Add('connect_timeout'); Texts.Add(ConnectTimeoutSeconds);
  if SslMode <> '' then
  begin
    Keys.Add('sslmode'); Texts.Add(SslMode);
  end;
  if CaFile <> '' then
  begin
    Keys.Add('sslrootcert'); Texts.Add(CaFile);
  end;
  Keywords := c_malloc(UInt64((Keys.Count + 1) * 8));
  Values := c_malloc(UInt64((Keys.Count + 1) * 8));
  for Index := 0 to Keys.Count - 1 do
  begin
    PutPointer(Keywords, Index, ToC(Keys[Index]));
    PutPointer(Values, Index, ToC(Texts[Index]));
  end;
  PutPointer(Keywords, Keys.Count, nil);
  PutPointer(Values, Keys.Count, nil);
  FHandle := PQconnectdbParams(Keywords, Values, 0);
  for Index := 0 to Keys.Count - 1 do
  begin
    c_free(GetPointer(Keywords, Index));
    c_free(GetPointer(Values, Index));
  end;
  c_free(Keywords);
  c_free(Values);
  if FHandle = nil then
    raise EPostgres.Create('memoria esaurita aprendo la connessione');
  if PQstatus(FHandle) <> ConnectionOk then
  begin
    Problem := Clean(Trim(FromC(PQerrorMessage(FHandle))));
    PQfinish(FHandle);
    FHandle := nil;
    raise EPostgres.Create(Problem);
  end;
end;

function TPgConnection.Clean(const Message: string): string;
begin
  Result := Message;
  if FSecret <> '' then
    Result := ReplaceAll(Result, FSecret, '***');
end;

procedure TPgConnection.Close;
begin
  if FHandle <> nil then
    PQfinish(FHandle);
  FHandle := nil;
end;

procedure TPgConnection.Exec(const Sql: string);
var
  Reply, Command: Pointer;
  Status: Int32;
  Problem: string;
begin
  if FHandle = nil then
    raise EPostgres.Create('connessione chiusa');
  Command := ToC(Sql);
  Reply := PQexec(FHandle, Command);
  c_free(Command);
  Status := -1;
  if Reply <> nil then
    Status := PQresultStatus(Reply);
  if (Status <> ReplyCommandOk) and (Status <> ReplyRowsOk) then
  begin
    Problem := ReplyProblem(Reply, FHandle);
    if Reply <> nil then
      PQclear(Reply);
    raise EPostgres.Create(Problem);
  end;
  PQclear(Reply);
end;

function TPgConnection.Prepare(const Sql: string): TPspDriverStatement;
begin
  Result := TPgStatement.Create(Self, Sql);
end;

function TPgConnection.Changes: Int;
begin
  Result := FChanges;
end;

function TPgConnection.LastRowId: Int64;
var
  Statement: TPgStatement;
begin
  Statement := TPgStatement.Create(Self, 'select lastval()');
  try
    if not Statement.Step() then
      raise EPostgres.Create('nessun identificativo');
    Result := Statement.ColumnInteger(0);
  finally
    Statement.Finalize();
  end;
end;

{ ---------- TPgStatement ---------- }

constructor TPgStatement.Create(Connection: TPgConnection; const Sql: string);
var
  Index: Int;
begin
  inherited Create();
  FConnection := Connection;
  FNames := TList<String>.Create();
  FValues := TList<String>.Create();
  FNulls := TList<Boolean>.Create();
  FTypes := TList<Int>.Create();
  FSql := PspPgNumbered(Sql, FNames);
  for Index := 0 to FNames.Count - 1 do
  begin
    FValues.Add('');
    FNulls.Add(True);
    FTypes.Add(0);
  end;
  FReply := nil;
  FRow := -1;
  FRows := 0;
  FExecuted := False;
end;

procedure TPgStatement.Finalize;
begin
  if FReply <> nil then
    PQclear(FReply);
  FReply := nil;
end;

function TPgStatement.ParamIndex(const Name: string): Int;
var
  Index: Int;
  Wanted: string;
begin
  Result := 0;
  Wanted := LowerCase(Name);
  for Index := 0 to FNames.Count - 1 do
    if FNames[Index] = Wanted then
      Result := Index + 1;
end;

procedure TPgStatement.BindText(Index: Int; const Value: string);
var
  Position: Int;
begin
  for Position := 0 to Length(Value) - 1 do
    if Value[Position] = 0 then
      raise EPostgres.Create('un testo per PostgreSQL non può contenere un byte zero');
  FValues.SetItem(Index - 1, Value);
  FNulls.SetItem(Index - 1, False);
  FTypes.SetItem(Index - 1, OidText);
end;

procedure TPgStatement.BindInteger(Index: Int; Value: Int64);
begin
  FValues.SetItem(Index - 1, IntToStr(Value));
  FNulls.SetItem(Index - 1, False);
  FTypes.SetItem(Index - 1, OidInt8);
end;

procedure TPgStatement.BindFloat(Index: Int; Value: Float64);
begin
  { diciassette cifre: il numero che arriva è quello che è partito }
  FValues.SetItem(Index - 1, Format('%.17g', [Value]));
  FNulls.SetItem(Index - 1, False);
  FTypes.SetItem(Index - 1, OidFloat8);
end;

procedure TPgStatement.BindBoolean(Index: Int; Value: Boolean);
begin
  { come la versione per Free Pascal: un intero, 0 o 1 }
  if Value then
    FValues.SetItem(Index - 1, '1')
  else
    FValues.SetItem(Index - 1, '0');
  FNulls.SetItem(Index - 1, False);
  FTypes.SetItem(Index - 1, OidInt4);
end;

procedure TPgStatement.BindNull(Index: Int);
begin
  { tipo sconosciuto: si adatta alla colonna (un nullo dichiarato testo non entra in una data) }
  FValues.SetItem(Index - 1, '');
  FNulls.SetItem(Index - 1, True);
  FTypes.SetItem(Index - 1, 0);
end;

procedure TPgStatement.Run;
var
  Command, Types, Values: Pointer;
  Index, Count: Int;
  Kind, Status: Int32;
  Problem, Touched: string;
begin
  FExecuted := True;
  if FConnection.FHandle = nil then
    raise EPostgres.Create('connessione chiusa');
  Count := FNames.Count;
  Types := c_malloc(UInt64(Count * 4 + 4));
  Values := c_malloc(UInt64(Count * 8 + 8));
  for Index := 0 to Count - 1 do
  begin
    Kind := Int32(FTypes[Index]);
    c_memcpy(Pointer(UInt64(Types) + UInt64(Index * 4)), @Kind, 4);
    if FNulls[Index] then
      PutPointer(Values, Index, nil)
    else
      PutPointer(Values, Index, ToC(FValues[Index]));
  end;
  Command := ToC(FSql);
  FReply := PQexecParams(FConnection.FHandle, Command, Int32(Count), Types, Values, nil, nil, 0);
  c_free(Command);
  for Index := 0 to Count - 1 do
    if GetPointer(Values, Index) <> nil then
      c_free(GetPointer(Values, Index));
  c_free(Values);
  c_free(Types);
  Status := -1;
  if FReply <> nil then
    Status := PQresultStatus(FReply);
  if (Status <> ReplyCommandOk) and (Status <> ReplyRowsOk) then
  begin
    Problem := ReplyProblem(FReply, FConnection.FHandle);
    Finalize();
    raise EPostgres.Create(Problem);
  end;
  FRows := PQntuples(FReply);
  Touched := FromC(PQcmdTuples(FReply));
  if Touched <> '' then
    FConnection.FChanges := Int(ParseInteger(Touched))
  else
    FConnection.FChanges := 0;
end;

function TPgStatement.Step: Boolean;
begin
  if not FExecuted then
    Run();
  if FRow < FRows then
    FRow := FRow + 1;
  Result := FRow < FRows;
end;

function TPgStatement.ColumnCount: Int;
begin
  Result := 0;
  if FReply <> nil then
    Result := PQnfields(FReply);
end;

function TPgStatement.ColumnName(Column: Int): string;
begin
  Result := FromC(PQfname(FReply, Int32(Column)));
end;

function TPgStatement.Oid(Column: Int): Int;
begin
  Result := PQftype(FReply, Int32(Column));
end;

{ Il nome con cui pspdb classifica la colonna come fa SQLdb con PostgreSQL: i numeri esatti
  (numeric, money) si leggono come reali. }
function TPgStatement.ColumnDeclaredType(Column: Int): string;
begin
  case Oid(Column) of
    OidInt4, OidInt2, OidOid: Result := 'INTEGER';
    OidInt8: Result := 'BIGINT';
    OidFloat4, OidFloat8, OidNumeric, OidMoney: Result := 'FLOAT';
    OidBool: Result := 'BOOLEAN';
    OidTimestamp, OidTimestampZone: Result := 'TIMESTAMP';
    OidDate: Result := 'DATE';
    OidTime, OidTimeZone: Result := 'TIME';
  else
    Result := 'VARCHAR';
  end;
end;

function TPgStatement.ColumnType(Column: Int): Int;
begin
  if (FRow < 0) or (FRow >= FRows) or (PQgetisnull(FReply, Int32(FRow), Int32(Column)) <> 0) then
    Exit(DriverNull);
  case Oid(Column) of
    OidInt4, OidInt2, OidOid, OidInt8, OidBool: Result := DriverInteger;
    OidFloat4, OidFloat8, OidNumeric, OidMoney: Result := DriverFloat;
  else
    Result := DriverText;
  end;
end;

function TPgStatement.ColumnText(Column: Int): string;
var
  Kind: Int;
begin
  Result := '';
  if (FRow < 0) or (FRow >= FRows) then
    Exit;
  Result := BytesToString(PQgetvalue(FReply, Int32(FRow), Int32(Column)), PQgetlength(FReply, Int32(FRow), Int32(Column)));
  { di una data resta la parte che pspdb sa leggere; frazioni e fuso sono in ColumnMomentShift }
  Kind := Oid(Column);
  if ((Kind = OidTimestamp) or (Kind = OidTimestampZone)) and (Length(Result) > 19) then
    Result := Copy(Result, 0, 19)
  else if ((Kind = OidTime) or (Kind = OidTimeZone)) and (Length(Result) > 8) then
    Result := Copy(Result, 0, 8);
end;

function TPgStatement.ColumnInteger(Column: Int): Int64;
var
  Text: string;
begin
  Text := ColumnText(Column);
  if Oid(Column) = OidBool then
  begin
    if Text = 't' then
      Exit(1);
    Exit(0);
  end;
  Result := ParseInteger(Text);
end;

function TPgStatement.ColumnFloat(Column: Int): Float64;
var
  Text: string;
begin
  Text := ColumnText(Column);
  Result := 0.0;
  if (Text = 'NaN') or (Text = 'Infinity') or (Text = '-Infinity') or (Text = '') then
    Exit;
  if not PspParseFloat(Text, Result) then
    Result := 0.0;
end;

{ «2026-12-09 18:30:15.25+01»: dopo i secondi, la frazione e (per un tipo col fuso) lo
  scarto dall'ora universale. SQLdb legge il valore universale: qui lo si ritrova togliendo
  lo scarto. }
function TPgStatement.ColumnMomentShift(Column: Int): Float64;
var
  Text: string;
  Kind, Position, Digits, Hours, Minutes, Sign: Int;
  Fraction, Scale: Float64;
begin
  Result := 0.0;
  Kind := Oid(Column);
  if (Kind <> OidTimestamp) and (Kind <> OidTimestampZone) and (Kind <> OidTime) and (Kind <> OidTimeZone) then
    Exit;
  if (FRow < 0) or (FRow >= FRows) then
    Exit;
  Text := BytesToString(PQgetvalue(FReply, Int32(FRow), Int32(Column)), PQgetlength(FReply, Int32(FRow), Int32(Column)));
  if (Kind = OidTimestamp) or (Kind = OidTimestampZone) then
    Position := 19
  else
    Position := 8;
  if (Position < Length(Text)) and (Text[Position] = 46) then
  begin
    Position := Position + 1;
    Fraction := 0.0;
    Scale := 1.0;
    Digits := 0;
    while (Position < Length(Text)) and (Text[Position] >= 48) and (Text[Position] <= 57) do
    begin
      { SQLdb tiene i millisecondi }
      if Digits < 3 then
      begin
        Scale := Scale / 10.0;
        Fraction := Fraction + (Text[Position] - 48) * Scale;
      end;
      Digits := Digits + 1;
      Position := Position + 1;
    end;
    Result := Fraction / 86400.0;
  end;
  if (Kind = OidTimestampZone) and (Position < Length(Text)) and ((Text[Position] = 43) or (Text[Position] = 45)) then
  begin
    Sign := 1;
    if Text[Position] = 45 then
      Sign := -1;
    Hours := 0;
    Minutes := 0;
    if Position + 2 < Length(Text) + 0 then
      Hours := (Text[Position + 1] - 48) * 10 + (Text[Position + 2] - 48);
    if (Position + 5 < Length(Text) + 0) and (Text[Position + 3] = 58) then
      Minutes := (Text[Position + 4] - 48) * 10 + (Text[Position + 5] - 48);
    Result := Result - Sign * (Hours * 60 + Minutes) / 1440.0;
  end;
end;

end.
