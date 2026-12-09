{ I dati per le pagine: l'oggetto DB e le istruzioni di DB.Query, sopra SQLite.

  Fa ciò che nella versione per Free Pascal fa src/pspdb.pas, con le stesse regole e gli stessi
  messaggi dove la pagina li vede; là sotto c'è SQLdb, qui pspsqlite. Di SQLdb si copia anche il
  modo di scegliere il tipo di una colonna, perché decide che cosa leggono Field, FieldInt e
  FieldFloat: conta il tipo dichiarato nella tabella (INT…, REAL, BOOLEAN, DATE…), e solo per
  le colonne senza tipo, come le espressioni, il valore della prima riga.

  Solo SQLite: PostgreSQL e MySQL non ci sono ancora. Una connessione si apre alla prima
  istruzione della pagina e si chiude alla fine, come là per SQLite. }
unit pspdb;

interface

uses
  SysUtils, StrUtils, Generics.Collections, pspscript, pspformat, pspsqlite;

const
  PspMaxOpenStatements = 32;
  { quanto aspetta chi trova la base occupata da un'altra richiesta }
  PspDbBusyTimeoutMs = 2000;
  { il tempo di un'istruzione, contato dal primo uso della base nella pagina }
  PspDefaultStatementTimeoutMs = 5000;

type
  { Le basi che le pagine possono usare: nome → file. Si riempie all'avvio e poi si legge soltanto. }
  TPspDbRegistry = class
  private
    FNames: TList<String>;
    FPaths: TList<String>;
  public
    StatementTimeoutMs: Int;
    constructor Create;
    { Un nome non valido, già usato, o un indirizzo che non è un file sono eccezioni. }
    procedure Add(const Name, Path: string);
    function Find(const Name: string; out Path: string): Boolean;
    function Count: Int;
  end;

  { Come SQLdb classifica una colonna. }
  TPspFieldKind = (fkInteger, fkLargeInt, fkFloat, fkBoolean, fkDateTime, fkDate, fkTime, fkText);

  TPspDbConn = class
  public
    Name: string;
    Sqlite: TSqliteConnection;
    { la pagina ha aperto una transazione con BeginTransaction }
    Explicit: Boolean;
  end;

  TPspDbSession = class;

  { Un errore che viene dalla base (SQL sbagliato, vincolo violato, base irraggiungibile), non
    dall'uso sbagliato di DB: i DAO lo distinguono dagli errori del sito (pspdao). }
  EPspDbError = class(Exception);

  { Un'istruzione preparata e, per una select, le sue righe. }
  TPspDbStatement = class
  private
    [Unretained] FSession: TPspDbSession;
    FConn: TPspDbConn;
    FSql: string;
    FStatement: TSqliteStatement;
    { un errore di SQL si scopre preparando, ma la pagina lo riceve quando esegue, come con SQLdb }
    FPrepareError: string;
    FPrepared, FOpened, FAtEnd: Boolean;
    FNames: TList<String>;
    FKinds: TList<TPspFieldKind>;
    { la riga corrente; dopo l'ultima restano i suoi valori }
    FNulls: TList<Boolean>;
    FTexts: TList<String>;
    FIntegers: TList<Int64>;
    FFloats: TList<Float64>;
    procedure NeedQuery;
    procedure NeedOpen;
    procedure CloseQuery;
    procedure RaisePrepareError;
    procedure DescribeColumns;
    procedure LoadRow;
    function ColumnOf(const Name: string): Int;
  public
    constructor Create;
    procedure Prepare(const Conn, Sql: string);
    procedure Param(const Name: string; const Value: TPspValue);
    procedure ParamNull(const Name: string);
    { Esegue un'istruzione che non restituisce righe; restituisce le righe toccate. }
    function Execute: Int;
    { Le righe di una select: la prima chiamata la esegue. }
    function EOF: Boolean;
    procedure Next;
    function Field(const Name: string): string;
    function FieldIsNull(const Name: string): Boolean;
    function FieldInt(const Name: string): Int64;
    function FieldFloat(const Name: string): Float64;
    function FieldCount: Int;
    { Da 1, come gli altri indici visti dalle pagine. }
    function FieldName(Index: Int): string;
    procedure Close;
    function IsOpen: Boolean;
  end;

  { I dati di una pagina: l'istruzione di DB.Prepare, quelle di DB.Query, le connessioni. }
  TPspDbSession = class
  private
    FRegistry: TPspDbRegistry;
    FConns: TList<TPspDbConn>;
    FMain: TPspDbStatement;
    FExtra: TList<TPspDbStatement>;
    function NeedConn(const Name: string): TPspDbConn;
    procedure CloseAllOn(Conn: TPspDbConn);
  public
    constructor Create(Registry: TPspDbRegistry);
    { A fine pagina: chiude le istruzioni, annulla le transazioni rimaste aperte, chiude le
      connessioni. Dopo, la sessione non si usa più. }
    procedure Finish;
    property Main: TPspDbStatement read FMain;
    { L'istruzione principale, come DB.Prepare, DB.Param… nelle pagine: per i DAO. }
    procedure Prepare(const Conn, Sql: string);
    procedure ParamText(const Name, Value: string);
    procedure ParamInteger(const Name: string; Value: Int64);
    procedure ParamFloat(const Name: string; Value: Float64);
    procedure ParamBoolean(const Name: string; Value: Boolean);
    procedure ParamNull(const Name: string);
    function Execute: Int;
    function EOF: Boolean;
    procedure Next;
    function Field(const Name: string): string;
    function FieldIsNull(const Name: string): Boolean;
    function FieldInt(const Name: string): Int64;
    function FieldFloat(const Name: string): Float64;
    function FieldCount: Int;
    function FieldName(Index: Int): string;
    { Un'altra istruzione, indipendente da quella principale: al più PspMaxOpenStatements
      aperte insieme. Un oggetto chiuso con Close viene riusato. }
    function Query(const Conn, Sql: string): TPspDbStatement;
    { L'identificativo generato dall'ultimo insert fatto dalla pagina su questa base. }
    function LastId(const Conn: string): Int64;
    procedure BeginTransaction(const Conn: string);
    procedure Commit(const Conn: string);
    procedure Rollback(const Conn: string);
  end;

{ Nome di una base di dati: lettere, cifre, trattino basso; al più 32. }
function PspValidDbName(const Name: string): Boolean;
{ Vero per postgres://… e mysql://…: indirizzi di un server, non file. }
function PspDbIsUrl(const Target: string): Boolean;
{ Il tipo che SQLdb dà a una colonna dichiarata così; Known è falso se non lo riconosce (allora
  conta il valore della prima riga). }
function PspFieldKindOf(const DeclaredType: string; out Known: Boolean): TPspFieldKind;
{ I nomi dei parametri :nome di un'istruzione, in minuscolo. }
function PspSqlParamNames(const Sql: string): TList<String>;
{ Un testo 'AAAA-MM-GG', 'AAAA-MM-GG hh:mm[:ss]' o 'hh:mm[:ss]' come data delle pagine (giorni dal
  30 dicembre 1899); falso se non è scritto così. }
function PspParseIsoMoment(const Text: string; out Moment: Float64): Boolean;

implementation

const
  Apostrophe = 39;
  Colon = 58;
  { giorni fra il 30 dicembre 1899 e il primo gennaio 1970 }
  UnixEpochDay = 25569;

function IntegerToFloat(Number: Int64): Float64;
begin
  Result := Number;
end;

function PspValidDbName(const Name: string): Boolean;
var
  Position, Code: Int;
begin
  Result := (Name <> '') and (Length(Name) <= 32);
  if not Result then
    Exit;
  for Position := 0 to Length(Name) - 1 do
  begin
    Code := Name[Position];
    if not (((Code >= 65) and (Code <= 90)) or ((Code >= 97) and (Code <= 122))
      or ((Code >= 48) and (Code <= 57)) or (Code = 95)) then
      Exit(False);
  end;
end;

function PspDbIsUrl(const Target: string): Boolean;
var
  Lower: string;
begin
  Lower := LowerCase(Target);
  Result := StartsStr('postgres://', Lower) or StartsStr('postgresql://', Lower) or StartsStr('mysql://', Lower);
end;

function IsNameByte(Code: Int): Boolean;
begin
  Result := ((Code >= 65) and (Code <= 90)) or ((Code >= 97) and (Code <= 122))
    or ((Code >= 48) and (Code <= 57)) or (Code = 95);
end;

function PspSqlParamNames(const Sql: string): TList<String>;
var
  Position, Start: Int;
begin
  Result := TList<String>.Create();
  Position := 0;
  while Position < Length(Sql) do
  begin
    if (Sql[Position] = Colon) and (Position + 1 < Length(Sql)) and IsNameByte(Sql[Position + 1])
      and ((Position = 0) or (Sql[Position - 1] <> Colon)) then
    begin
      Start := Position + 1;
      Position := Start;
      while (Position < Length(Sql)) and IsNameByte(Sql[Position]) do
        Position := Position + 1;
      Result.Add(LowerCase(Copy(Sql, Start, Position - Start)));
    end
    else
      Position := Position + 1;
  end;
end;

{ L'elenco di SQLdb (sqlite3conn.pp, FieldMap), nello stesso ordine: vale il primo nome con cui
  il tipo dichiarato comincia. Ciò che là è testo, memo o binario qui è fkText. }
function PspFieldKindOf(const DeclaredType: string; out Known: Boolean): TPspFieldKind;
var
  Upper, Inside: string;
  Open, Close, Comma, Precision, Scale: Int;
begin
  Known := True;
  Result := fkText;
  Upper := UpperCase(DeclaredType);
  if StartsStr('INT', Upper) then
    Exit(fkInteger);
  if StartsStr('LARGEINT', Upper) or StartsStr('BIGINT', Upper) then
    Exit(fkLargeInt);
  if StartsStr('SMALLINT', Upper) or StartsStr('TINYINT', Upper) or StartsStr('WORD', Upper) then
    Exit(fkInteger);
  if StartsStr('BOOLEAN', Upper) then
    Exit(fkBoolean);
  if StartsStr('REAL', Upper) or StartsStr('FLOAT', Upper) or StartsStr('DOUBLE', Upper) then
    Exit(fkFloat);
  if StartsStr('TIMESTAMP', Upper) or StartsStr('DATETIME', Upper) then
    Exit(fkDateTime);
  if StartsStr('DATE', Upper) then
    Exit(fkDate);
  if StartsStr('TIME', Upper) then
    Exit(fkTime);
  if StartsStr('CURRENCY', Upper) or StartsStr('MONEY', Upper) then
    Exit(fkFloat);
  if StartsStr('VARCHAR', Upper) or StartsStr('CHAR', Upper) then
    Exit(fkText);
  if StartsStr('NUMERIC', Upper) or StartsStr('DECIMAL', Upper) then
  begin
    { senza cifre dopo la virgola, e fino a 18 cifre, per SQLdb è un intero grande }
    Precision := 18;
    Scale := 0;
    Open := Pos('(', Upper);
    Close := Pos(')', Upper);
    if (Open >= 0) and (Close > Open) then
    begin
      Inside := Copy(Upper, Open + 1, Close - Open - 1);
      Comma := Pos(',', Inside);
      if Comma < 0 then
        Precision := StrToIntDef(Trim(Inside), Precision)
      else
      begin
        Precision := StrToIntDef(Trim(Copy(Inside, 0, Comma)), Precision);
        Scale := StrToIntDef(Trim(Copy(Inside, Comma + 1, Length(Inside) - Comma - 1)), Scale);
      end;
    end;
    if (Precision <= 18) and (Scale = 0) then
      Exit(fkLargeInt);
    Exit(fkFloat);
  end;
  if StartsStr('TEXT', Upper) or StartsStr('CLOB', Upper) or StartsStr('BLOB', Upper) or StartsStr('NCHAR', Upper)
    or StartsStr('NVARCHAR', Upper) or StartsStr('NCLOB', Upper) or StartsStr('VARBINARY', Upper)
    or StartsStr('BINARY', Upper) then
    Exit(fkText);
  Known := False;
end;

function DigitsAt(const Text: string; Start, Count: Int; out Number: Int): Boolean;
var
  Position: Int;
begin
  Number := 0;
  if Start + Count > Length(Text) then
    Exit(False);
  for Position := Start to Start + Count - 1 do
  begin
    if (Text[Position] < 48) or (Text[Position] > 57) then
      Exit(False);
    Number := Number * 10 + (Text[Position] - 48);
  end;
  Result := True;
end;

{ I giorni dal primo gennaio 1970 a una data del calendario gregoriano. }
function DaysFromCivil(Year, Month, Day: Int): Int64;
var
  Shifted, Era, YearOfEra, DayOfYear, DayOfEra: Int64;
begin
  Shifted := Year;
  if Month <= 2 then
    Shifted := Shifted - 1;
  if Shifted >= 0 then
    Era := Shifted div 400
  else
    Era := (Shifted - 399) div 400;
  YearOfEra := Shifted - Era * 400;
  if Month > 2 then
    DayOfYear := (153 * (Month - 3) + 2) div 5 + Day - 1
  else
    DayOfYear := (153 * (Month + 9) + 2) div 5 + Day - 1;
  DayOfEra := YearOfEra * 365 + YearOfEra div 4 - YearOfEra div 100 + DayOfYear;
  Result := Era * 146097 + DayOfEra - 719468;
end;

function ParseClock(const Text: string; Start: Int; out Fraction: Float64): Boolean;
var
  Hour, Minute, Second: Int;
begin
  Fraction := 0.0;
  Second := 0;
  if not DigitsAt(Text, Start, 2, Hour) or (Start + 2 >= Length(Text)) or (Text[Start + 2] <> Colon)
    or not DigitsAt(Text, Start + 3, 2, Minute) then
    Exit(False);
  if (Start + 5 < Length(Text)) and (Text[Start + 5] = Colon) then
    if not DigitsAt(Text, Start + 6, 2, Second) then
      Exit(False);
  if (Hour > 23) or (Minute > 59) or (Second > 59) then
    Exit(False);
  Fraction := IntegerToFloat(Hour * 3600 + Minute * 60 + Second) / 86400.0;
  Result := True;
end;

function PspParseIsoMoment(const Text: string; out Moment: Float64): Boolean;
var
  Year, Month, Day: Int;
  Fraction: Float64;
begin
  Moment := 0.0;
  if (Length(Text) >= 10) and (Text[4] = 45) and (Text[7] = 45) then
  begin
    if not DigitsAt(Text, 0, 4, Year) or not DigitsAt(Text, 5, 2, Month) or not DigitsAt(Text, 8, 2, Day) then
      Exit(False);
    if (Month < 1) or (Month > 12) or (Day < 1) or (Day > 31) then
      Exit(False);
    Moment := IntegerToFloat(DaysFromCivil(Year, Month, Day) + UnixEpochDay);
    { dopo la data, uno spazio o una T e poi l'ora }
    if Length(Text) > 11 then
    begin
      if not ParseClock(Text, 11, Fraction) then
        Exit(False);
      Moment := Moment + Fraction;
    end;
    Exit(True);
  end;
  Result := ParseClock(Text, 0, Moment);
end;

{ Un intero a 64 bit ridotto a 32, come quando Free Pascal lo assegna a un Integer. }
function WrapTo32(Number: Int64): Int64;
begin
  Result := Number and $FFFFFFFF;
  if Result >= $80000000 then
    Result := Result - $100000000;
end;

{ ---------- TPspDbRegistry ---------- }

constructor TPspDbRegistry.Create;
begin
  inherited Create();
  FNames := TList<String>.Create();
  FPaths := TList<String>.Create();
  StatementTimeoutMs := PspDefaultStatementTimeoutMs;
end;

procedure TPspDbRegistry.Add(const Name, Path: string);
var
  Existing: string;
begin
  if not PspValidDbName(Name) then
    raise Exception.Create('nome di base di dati non valido: ' + Name);
  if Find(Name, Existing) then
    raise Exception.Create('base di dati definita due volte: ' + Name);
  if PspDbIsUrl(Path) then
    raise Exception.Create('base di dati ' + Name + ': PostgreSQL e MySQL non ci sono ancora in questa versione, solo un file SQLite');
  if Path = '' then
    raise Exception.Create('base di dati ' + Name + ': manca il file');
  FNames.Add(LowerCase(Name));
  FPaths.Add(Path);
end;

function TPspDbRegistry.Find(const Name: string; out Path: string): Boolean;
var
  Index: Int;
  Wanted: string;
begin
  Path := '';
  Wanted := LowerCase(Name);
  for Index := 0 to FNames.Count - 1 do
    if FNames[Index] = Wanted then
    begin
      Path := FPaths[Index];
      Exit(True);
    end;
  Result := False;
end;

function TPspDbRegistry.Count: Int;
begin
  Result := FNames.Count;
end;

{ ---------- TPspDbStatement ---------- }

constructor TPspDbStatement.Create;
begin
  inherited Create();
  FSession := nil;
  FConn := nil;
  FStatement := nil;
  FPrepared := False;
  FOpened := False;
  FAtEnd := False;
  FNames := TList<String>.Create();
  FKinds := TList<TPspFieldKind>.Create();
  FNulls := TList<Boolean>.Create();
  FTexts := TList<String>.Create();
  FIntegers := TList<Int64>.Create();
  FFloats := TList<Float64>.Create();
end;

function TPspDbStatement.IsOpen: Boolean;
begin
  Result := FPrepared;
end;

procedure TPspDbStatement.CloseQuery;
begin
  if FStatement <> nil then
  begin
    FStatement.Finalize();
    FStatement := nil;
  end;
  FConn := nil;
  FSql := '';
  FPrepareError := '';
  FPrepared := False;
  FOpened := False;
  FAtEnd := False;
  FNames.Clear();
  FKinds.Clear();
  FNulls.Clear();
  FTexts.Clear();
  FIntegers.Clear();
  FFloats.Clear();
end;

procedure TPspDbStatement.Close;
begin
  CloseQuery();
end;

procedure TPspDbStatement.Prepare(const Conn, Sql: string);
var
  Position: Int;
begin
  for Position := 0 to Length(Sql) - 1 do
    if Sql[Position] = Apostrophe then
      raise Exception.Create('DB: l''istruzione contiene un apice: i valori vanno passati con :nome e DB.Param');
  if Trim(Sql) = '' then
    raise Exception.Create('DB: istruzione vuota');
  CloseQuery();
  FConn := FSession.NeedConn(Conn);
  FSql := Sql;
  FPrepared := True;
  try
    FStatement := TSqliteStatement.Create(FConn.Sqlite, Sql);
  except
    on E: Exception do
    begin
      FStatement := nil;
      FPrepareError := E.Message;
    end;
  end;
end;

procedure TPspDbStatement.NeedQuery;
begin
  if not FPrepared then
    raise Exception.Create('DB: nessuna istruzione preparata (manca DB.Prepare)');
end;

procedure TPspDbStatement.RaisePrepareError;
var
  Problem: string;
begin
  if FStatement <> nil then
    Exit;
  Problem := FPrepareError;
  raise EPspDbError.Create('DB: ' + Problem);
end;

procedure TPspDbStatement.Param(const Name: string; const Value: TPspValue);
var
  Names: TList<String>;
  Index: Int;
  Found: Boolean;
  Wanted: string;
begin
  NeedQuery();
  if FOpened then
    raise Exception.Create('DB.Param: l''istruzione è già stata eseguita');
  Wanted := LowerCase(Name);
  Found := False;
  Names := PspSqlParamNames(FSql);
  for Index := 0 to Names.Count - 1 do
    if Names[Index] = Wanted then
      Found := True;
  if FStatement <> nil then
  begin
    Index := FStatement.ParamIndex(Name);
    Found := Index > 0;
  end;
  if not Found then
    raise Exception.Create('DB.Param: l''istruzione non ha un parametro :' + Name);
  { un'istruzione sbagliata darà il suo errore quando la si esegue }
  if FStatement = nil then
    Exit;
  case Value.Kind of
    vkNone: FStatement.BindNull(Index);
    vkBoolean:
      if Value.IntValue <> 0 then
        FStatement.BindInteger(Index, 1)
      else
        FStatement.BindInteger(Index, 0);
    vkInteger: FStatement.BindInteger(Index, Value.IntValue);
    vkFloat: FStatement.BindFloat(Index, Value.FloatValue);
    vkString: FStatement.BindText(Index, Value.Text);
  else
    raise Exception.Create('DB.Param: il valore di :' + Name + ' dev''essere un testo, un numero o un booleano');
  end;
end;

procedure TPspDbStatement.ParamNull(const Name: string);
begin
  Param(Name, PspNone());
end;

function TPspDbStatement.Execute: Int;
var
  Conn: TPspDbConn;
begin
  NeedQuery();
  if FOpened then
    raise Exception.Create('DB.Execute: l''istruzione è già stata eseguita');
  Conn := FConn;
  try
    RaisePrepareError();
    FStatement.Step();
    Result := Conn.Sqlite.Changes();
  except
    on E: Exception do
    begin
      CloseQuery();
      raise EPspDbError.Create(E.Message);
    end;
  end;
  CloseQuery();
end;

{ Nomi e tipi delle colonne. Va chiamata dopo il primo passo: per una colonna senza tipo
  dichiarato conta il valore della prima riga, come fa SQLdb. }
procedure TPspDbStatement.DescribeColumns;
var
  Column: Int;
  Kind: TPspFieldKind;
  Known: Boolean;
begin
  for Column := 0 to FStatement.ColumnCount() - 1 do
  begin
    FNames.Add(FStatement.ColumnName(Column));
    Kind := PspFieldKindOf(FStatement.ColumnDeclaredType(Column), Known);
    if not Known then
      case FStatement.ColumnType(Column) of
        SqliteInteger: Kind := fkLargeInt;
        SqliteFloat: Kind := fkFloat;
      else
        Kind := fkText;
      end;
    FKinds.Add(Kind);
    FNulls.Add(True);
    FTexts.Add('');
    FIntegers.Add(0);
    FFloats.Add(0.0);
  end;
end;

procedure TPspDbStatement.LoadRow;
var
  Column: Int;
  Moment: Float64;
begin
  for Column := 0 to FNames.Count - 1 do
  begin
    FNulls.SetItem(Column, FStatement.ColumnType(Column) = SqliteNull);
    FTexts.SetItem(Column, '');
    FIntegers.SetItem(Column, 0);
    FFloats.SetItem(Column, 0.0);
    if FNulls[Column] then
      Continue;
    case FKinds[Column] of
      { SQLdb legge un INT con la funzione a 32 bit di SQLite }
      fkInteger: FIntegers.SetItem(Column, WrapTo32(FStatement.ColumnInteger(Column)));
      fkLargeInt: FIntegers.SetItem(Column, FStatement.ColumnInteger(Column));
      fkBoolean:
        if FStatement.ColumnInteger(Column) <> 0 then
          FIntegers.SetItem(Column, 1);
      fkFloat: FFloats.SetItem(Column, FStatement.ColumnFloat(Column));
      fkDateTime, fkDate, fkTime:
        begin
          if PspParseIsoMoment(FStatement.ColumnText(Column), Moment) then
            FFloats.SetItem(Column, Moment);
        end;
    else
      FTexts.SetItem(Column, FStatement.ColumnText(Column));
    end;
  end;
end;

procedure TPspDbStatement.NeedOpen;
var
  HasRow: Boolean;
begin
  NeedQuery();
  if FOpened then
    Exit;
  RaisePrepareError();
  HasRow := FStatement.Step();
  { un'istruzione senza colonne è stata eseguita lo stesso, ma non ha righe da scorrere }
  if FStatement.ColumnCount() = 0 then
    raise Exception.Create('DB: l''istruzione non restituisce righe (per insert, update e delete c''è DB.Execute)');
  DescribeColumns();
  if HasRow then
    LoadRow();
  FAtEnd := not HasRow;
  FOpened := True;
end;

function TPspDbStatement.EOF: Boolean;
begin
  NeedOpen();
  Result := FAtEnd;
end;

procedure TPspDbStatement.Next;
begin
  NeedOpen();
  if FAtEnd then
    Exit;
  if FStatement.Step() then
    LoadRow()
  else
    FAtEnd := True;
end;

function TPspDbStatement.ColumnOf(const Name: string): Int;
var
  Column: Int;
  Wanted: string;
begin
  Wanted := LowerCase(Name);
  for Column := 0 to FNames.Count - 1 do
    if LowerCase(FNames[Column]) = Wanted then
      Exit(Column);
  raise Exception.Create('DB: il risultato non ha una colonna «' + Name + '»');
end;

function TPspDbStatement.Field(const Name: string): string;
var
  Column: Int;
  Moment: Float64;
begin
  NeedOpen();
  Column := ColumnOf(Name);
  Result := '';
  if FNulls[Column] then
    Exit;
  case FKinds[Column] of
    fkInteger, fkLargeInt: Result := IntToStr(FIntegers[Column]);
    fkFloat: Result := PspFloatText(FFloats[Column]);
    fkBoolean:
      if FIntegers[Column] <> 0 then
        Result := 'True'
      else
        Result := 'False';
    { come DateTimeToStr, DateToStr e TimeToStr di Free Pascal senza impostazioni locali }
    fkDateTime:
      begin
        Moment := FFloats[Column];
        Result := PspFormatDateTime('d-m-yy', Moment);
        if Moment <> IntegerToFloat(Trunc(Moment)) then
          Result := Result + ' ' + PspFormatDateTime('hh:nn:ss', Moment);
      end;
    fkDate: Result := PspFormatDateTime('d-m-yy', FFloats[Column]);
    fkTime: Result := PspFormatDateTime('hh:nn:ss', FFloats[Column]);
  else
    Result := FTexts[Column];
  end;
end;

function TPspDbStatement.FieldIsNull(const Name: string): Boolean;
begin
  NeedOpen();
  Result := FNulls[ColumnOf(Name)];
end;

function TPspDbStatement.FieldInt(const Name: string): Int64;
var
  Column: Int;
  Number: Int64;
  Real: Float64;
begin
  NeedOpen();
  Column := ColumnOf(Name);
  Result := 0;
  case FKinds[Column] of
    fkInteger, fkLargeInt, fkBoolean: Result := WrapTo32(FIntegers[Column]);
    fkFloat:
      begin
        Real := FFloats[Column];
        if (Real > 9.2e18) or (Real < -9.2e18) then
          raise Exception.Create('DB.FieldInt: il valore di «' + Name + '» è troppo grande per un intero');
        Result := WrapTo32(Round(Real));
      end;
    fkDateTime, fkDate, fkTime:
      raise Exception.Create('DB.FieldInt: «' + Name + '» è una data, non un intero');
  else
    begin
      if not PspParseInteger(FTexts[Column], Number) or (Number > 2147483647) or (Number < -2147483648) then
        raise Exception.Create('DB.FieldInt: il valore di «' + Name + '» non è un intero');
      Result := Number;
    end;
  end;
end;

function TPspDbStatement.FieldFloat(const Name: string): Float64;
var
  Column: Int;
  Whole: Int64;
begin
  NeedOpen();
  Column := ColumnOf(Name);
  Result := 0.0;
  case FKinds[Column] of
    fkInteger, fkLargeInt: Result := IntegerToFloat(FIntegers[Column]);
    fkFloat, fkDateTime, fkDate, fkTime: Result := FFloats[Column];
    fkBoolean:
      raise Exception.Create('DB.FieldFloat: «' + Name + '» è un booleano, non un numero');
  else
    begin
      if PspParseInteger(FTexts[Column], Whole) then
        Result := IntegerToFloat(Whole)
      else if not PspParseFloat(FTexts[Column], Result) then
        raise Exception.Create('DB.FieldFloat: il valore di «' + Name + '» non è un numero');
    end;
  end;
end;

function TPspDbStatement.FieldCount: Int;
begin
  NeedOpen();
  Result := FNames.Count;
end;

function TPspDbStatement.FieldName(Index: Int): string;
begin
  NeedOpen();
  if (Index < 1) or (Index > FNames.Count) then
    raise Exception.Create('DB.FieldName: nessuna colonna con indice ' + IntToStr(Index));
  Result := FNames[Index - 1];
end;

{ ---------- TPspDbSession ---------- }

constructor TPspDbSession.Create(Registry: TPspDbRegistry);
begin
  inherited Create();
  FRegistry := Registry;
  FConns := TList<TPspDbConn>.Create();
  FExtra := TList<TPspDbStatement>.Create();
  FMain := TPspDbStatement.Create();
  FMain.FSession := Self;
end;

procedure TPspDbSession.Finish;
var
  Index: Int;
  Conn: TPspDbConn;
begin
  for Index := 0 to FExtra.Count - 1 do
    FExtra[Index].CloseQuery();
  FMain.CloseQuery();
  for Index := 0 to FConns.Count - 1 do
  begin
    Conn := FConns[Index];
    if Conn.Explicit then
    begin
      { una transazione aperta e non confermata si annulla, anche dopo un errore della pagina }
      try
        Conn.Sqlite.Exec('ROLLBACK');
      except
        on E: Exception do
          Conn.Explicit := False;
      end;
      Conn.Explicit := False;
    end;
    Conn.Sqlite.Close();
  end;
  FConns.Clear();
end;

function TPspDbSession.NeedConn(const Name: string): TPspDbConn;
var
  Index: Int;
  Path, Wanted: string;
begin
  Wanted := LowerCase(Name);
  for Index := 0 to FConns.Count - 1 do
    if FConns[Index].Name = Wanted then
      Exit(FConns[Index]);
  if (FRegistry = nil) or not FRegistry.Find(Name, Path) then
    raise Exception.Create('DB: base di dati non definita nella configurazione del server: ' + Name);
  Result := TPspDbConn.Create();
  Result.Name := Wanted;
  Result.Explicit := False;
  try
    Result.Sqlite := TSqliteConnection.Create(Path);
  except
    on E: Exception do
      raise EPspDbError.Create('DB ' + Name + ': ' + E.Message);
  end;
  try
    { chi trova la base occupata da un'altra richiesta aspetta un po' invece di fallire subito;
      le chiavi esterne in SQLite sono spente se non lo si chiede }
    Result.Sqlite.SetBusyTimeout(PspDbBusyTimeoutMs);
    Result.Sqlite.Exec('PRAGMA foreign_keys = ON');
    Result.Sqlite.SetDeadline(FRegistry.StatementTimeoutMs);
  except
    on E: Exception do
    begin
      Result.Sqlite.Close();
      raise EPspDbError.Create('DB ' + Name + ': ' + E.Message);
    end;
  end;
  FConns.Add(Result);
end;

procedure TPspDbSession.CloseAllOn(Conn: TPspDbConn);
var
  Index: Int;
begin
  for Index := 0 to FExtra.Count - 1 do
    if FExtra[Index].FConn = Conn then
      FExtra[Index].CloseQuery();
  if FMain.FConn = Conn then
    FMain.CloseQuery();
end;

function TPspDbSession.Query(const Conn, Sql: string): TPspDbStatement;
var
  Index: Int;
begin
  Result := nil;
  for Index := 0 to FExtra.Count - 1 do
    if (Result = nil) and not FExtra[Index].IsOpen() then
      Result := FExtra[Index];
  if Result = nil then
  begin
    if FExtra.Count >= PspMaxOpenStatements then
      raise Exception.Create('DB.Query: troppe istruzioni aperte insieme (al più ' + IntToStr(PspMaxOpenStatements)
        + '): chiudi con Close quelle finite');
    Result := TPspDbStatement.Create();
    Result.FSession := Self;
    FExtra.Add(Result);
  end;
  Result.Prepare(Conn, Sql);
end;

function TPspDbSession.LastId(const Conn: string): Int64;
begin
  Result := NeedConn(Conn).Sqlite.LastRowId();
  if (Result < 0) or (Result > 2147483647) then
    raise Exception.Create('DB.LastId: identificativo oltre i 32 bit, non rappresentabile in una pagina');
end;

procedure TPspDbSession.Prepare(const Conn, Sql: string);
begin
  FMain.Prepare(Conn, Sql);
end;

procedure TPspDbSession.ParamText(const Name, Value: string);
begin
  FMain.Param(Name, PspText(Value));
end;

procedure TPspDbSession.ParamInteger(const Name: string; Value: Int64);
begin
  FMain.Param(Name, PspInteger(Value));
end;

procedure TPspDbSession.ParamFloat(const Name: string; Value: Float64);
begin
  FMain.Param(Name, PspFloat(Value));
end;

procedure TPspDbSession.ParamBoolean(const Name: string; Value: Boolean);
begin
  FMain.Param(Name, PspBoolean(Value));
end;

procedure TPspDbSession.ParamNull(const Name: string);
begin
  FMain.ParamNull(Name);
end;

function TPspDbSession.Execute: Int;
begin
  Result := FMain.Execute();
end;

function TPspDbSession.EOF: Boolean;
begin
  Result := FMain.EOF();
end;

procedure TPspDbSession.Next;
begin
  FMain.Next();
end;

function TPspDbSession.Field(const Name: string): string;
begin
  Result := FMain.Field(Name);
end;

function TPspDbSession.FieldIsNull(const Name: string): Boolean;
begin
  Result := FMain.FieldIsNull(Name);
end;

function TPspDbSession.FieldInt(const Name: string): Int64;
begin
  Result := FMain.FieldInt(Name);
end;

function TPspDbSession.FieldFloat(const Name: string): Float64;
begin
  Result := FMain.FieldFloat(Name);
end;

function TPspDbSession.FieldCount: Int;
begin
  Result := FMain.FieldCount();
end;

function TPspDbSession.FieldName(Index: Int): string;
begin
  Result := FMain.FieldName(Index);
end;

procedure TPspDbSession.BeginTransaction(const Conn: string);
var
  Target: TPspDbConn;
begin
  Target := NeedConn(Conn);
  if Target.Explicit then
    raise Exception.Create('DB.BeginTransaction: transazione già aperta su ' + Conn);
  CloseAllOn(Target);
  Target.Sqlite.Exec('BEGIN');
  Target.Explicit := True;
end;

procedure TPspDbSession.Commit(const Conn: string);
var
  Target: TPspDbConn;
begin
  Target := NeedConn(Conn);
  if not Target.Explicit then
    raise Exception.Create('DB.Commit: nessuna transazione aperta su ' + Conn);
  Target.Explicit := False;
  CloseAllOn(Target);
  Target.Sqlite.Exec('COMMIT');
end;

procedure TPspDbSession.Rollback(const Conn: string);
var
  Target: TPspDbConn;
begin
  Target := NeedConn(Conn);
  if not Target.Explicit then
    raise Exception.Create('DB.Rollback: nessuna transazione aperta su ' + Conn);
  Target.Explicit := False;
  CloseAllOn(Target);
  Target.Sqlite.Exec('ROLLBACK');
end;

end.
