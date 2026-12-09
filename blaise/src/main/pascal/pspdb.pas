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
  SysUtils, StrUtils, Generics.Collections, DateUtils, Net.Sockets, psplock, pspscript, pspformat, pspdbdriver, pspsqlite, psppg, pspmysql;

const
  PspMaxOpenStatements = 32;
  { quanto aspetta chi trova la base occupata da un'altra richiesta }
  PspDbBusyTimeoutMs = 2000;
  { il tempo di un'istruzione, contato dal primo uso della base nella pagina }
  PspDefaultStatementTimeoutMs = 5000;
  { una connessione a un server tenuta da parte: oltre questo tempo si chiude, e dopo
    PspDbIdleProbeMs si prova con un «select 1» prima di ridarla a una pagina }
  PspDbIdleMaxMs = 30000;
  PspDbIdleProbeMs = 3000;

type
  TPspDbConn = class;

  { Le basi che le pagine possono usare: nome → file o indirizzo. Si riempie all'avvio e poi si
    legge soltanto; in più tiene da parte le connessioni ai server fra una pagina e l'altra. }
  TPspDbRegistry = class
  private
    FNames: TList<String>;
    FPaths: TList<String>;
    FIdle: TList<TPspDbConn>;
    FIdleLock: TPspLock;
  public
    StatementTimeoutMs: Int;
    { Quante connessioni inattive tenere per ciascuna base (0 = nessun riuso). }
    MaxIdle: Int;
    constructor Create;
    { Connessioni a PostgreSQL tenute aperte fra una pagina e l'altra: aprirne una costa
      millisecondi e un processo nuovo sul server. Take restituisce nil se non ce n'è una
      pronta; Give la riprende o la chiude; DropIdle chiude quelle di una base. }
    function Take(const Name: string): TPspDbConn;
    procedure Give(Conn: TPspDbConn);
    procedure DropIdle(const Name: string);
    function IdleCount: Int;
    { Un nome non valido, già usato, o un indirizzo che non è un file sono eccezioni. }
    procedure Add(const Name, Path: string);
    function Find(const Name: string; out Path: string): Boolean;
    function Count: Int;
  end;

  { Come SQLdb classifica una colonna. }
  TPspFieldKind = (fkInteger, fkLargeInt, fkFloat, fkBoolean, fkDateTime, fkDate, fkTime, fkText);

  TPspDbKind = (dkSqlite, dkPostgres, dkMysql);

  { Cifratura della connessione: quella che la libreria fa da sé; obbligatoria senza controllo
    di chi risponde; obbligatoria controllando certificato e nome del server. }
  TPspDbTls = (dtDefault, dtRequire, dtVerify);

  { Dove sta una base di dati: per SQLite solo Database (il file). }
  TPspDbTarget = class
  public
    Kind: TPspDbKind;
    Host, User, Password, Database: string;
    Port: Int;
    { ?socket=…: socket Unix al posto della rete (PostgreSQL: la cartella) }
    Socket: string;
    { ?tls=require oppure ?tls=verify&ca=FILE }
    Tls: TPspDbTls;
    CaFile: string;
  end;

  TPspDbConn = class
  public
    Name: string;
    Kind: TPspDbKind;
    Link: TPspDriverConnection;
    { la pagina ha aperto una transazione con BeginTransaction }
    Explicit: Boolean;
    { un'istruzione è fallita: a fine pagina la connessione si chiude invece di tenerla }
    Failed: Boolean;
    { ripresa fra quelle tenute da parte e non ancora usata con successo }
    Unproven: Boolean;
    IdleSinceMs: Int64;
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
    FStatement: TPspDriverStatement;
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
{ Legge la destinazione di una base: un indirizzo postgres:// (o postgresql://), mysql:// (o
  mariadb://), altrimenti il file di SQLite. Senza parola d'ordine nell'indirizzo la prende da
  PSP_DB_<NOME>_PASSWORD. Un indirizzo sbagliato è un'eccezione che non riporta la parola. }
function PspParseDbTarget(const Name, Target: string): TPspDbTarget;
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

function c_getenv(Name: Pointer): Pointer; external name 'getenv';
function c_strlen(Text: Pointer): Int64; external name 'strlen';

{ Una variabile d'ambiente, '' se manca. Non GetEnvironmentVariable: non rilascia il testo che
  restituisce (Blaise 0.17.0-SNAPSHOT, README), e qui si legge a ogni connessione nuova. }
function PspEnvironment(const Name: string): string;
var
  Value: Pointer;
begin
  Value := c_getenv(Pointer(Name));
  if Value = nil then
    Exit('');
  Result := BytesToString(Value, Int(c_strlen(Value)));
end;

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
  Result := StartsStr('postgres://', Lower) or StartsStr('postgresql://', Lower) or StartsStr('mysql://', Lower)
    or StartsStr('mariadb://', Lower);
end;

function HexDigit(Code: Int): Int;
begin
  if (Code >= 48) and (Code <= 57) then
    Exit(Code - 48);
  if (Code >= 65) and (Code <= 70) then
    Exit(Code - 55);
  if (Code >= 97) and (Code <= 102) then
    Exit(Code - 87);
  Result := -1;
end;

function PercentDecode(const Text: string): string;
var
  Builder: TStringBuilder;
  Position: Int;
begin
  Builder := TStringBuilder.Create();
  Position := 0;
  while Position < Length(Text) do
  begin
    if (Text[Position] = 37) and (Position + 2 < Length(Text)) and (HexDigit(Text[Position + 1]) >= 0)
      and (HexDigit(Text[Position + 2]) >= 0) then
    begin
      Builder.AppendByte(HexDigit(Text[Position + 1]) * 16 + HexDigit(Text[Position + 2]));
      Position := Position + 3;
    end
    else
    begin
      Builder.AppendByte(Text[Position]);
      Position := Position + 1;
    end;
  end;
  Result := Builder.ToString();
end;

function LastPosOf(Code: Int; const Text: string): Int;
var
  Position: Int;
begin
  Result := -1;
  for Position := 0 to Length(Text) - 1 do
    if Text[Position] = Code then
      Result := Position;
end;

function TextFrom(const Text: string; Start: Int): string;
begin
  Result := Copy(Text, Start, Length(Text) - Start);
end;

function PspParseDbTarget(const Name, Target: string): TPspDbTarget;
var
  Scheme, Rest, Auth, HostPort, Options, Option, Key, Value, PortText: string;
  Position, Index, Number: Int;
begin
  Result := TPspDbTarget.Create();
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
  Position := Pos('://', Target);
  Scheme := LowerCase(Copy(Target, 0, Position));
  Rest := TextFrom(Target, Position + 3);
  if (Scheme = 'postgres') or (Scheme = 'postgresql') then
    Result.Kind := dkPostgres
  else
    Result.Kind := dkMysql;
  { l'ultima @ separa le credenziali: una parola d'ordine può contenerne, se scritta come %40 no }
  Position := LastPosOf(64, Rest);
  if Position < 0 then
    raise Exception.Create('indirizzo della base ' + Name + ': manca utente@host');
  Auth := Copy(Rest, 0, Position);
  Rest := TextFrom(Rest, Position + 1);
  Position := Pos(':', Auth);
  if Position >= 0 then
  begin
    Result.User := PercentDecode(Copy(Auth, 0, Position));
    Result.Password := PercentDecode(TextFrom(Auth, Position + 1));
  end
  else
  begin
    Result.User := PercentDecode(Auth);
    Result.Password := PspEnvironment('PSP_DB_' + UpperCase(Name) + '_PASSWORD');
  end;
  Position := Pos('/', Rest);
  if (Position < 0) or (Position = Length(Rest) - 1) then
    raise Exception.Create('indirizzo della base ' + Name + ': manca il nome della base dopo host/');
  HostPort := Copy(Rest, 0, Position);
  Rest := TextFrom(Rest, Position + 1);
  { opzioni dopo il nome della base: ?socket=…&tls=…&ca=… }
  Position := Pos('?', Rest);
  if Position >= 0 then
  begin
    Options := TextFrom(Rest, Position + 1) + '&';
    Rest := Copy(Rest, 0, Position);
    while Options <> '' do
    begin
      Position := Pos('&', Options);
      Option := Copy(Options, 0, Position);
      Options := TextFrom(Options, Position + 1);
      if Option = '' then
        Continue;
      Position := Pos('=', Option);
      if Position < 0 then
      begin
        Key := '';
        Value := PercentDecode(Option);
      end
      else
      begin
        Key := LowerCase(Copy(Option, 0, Position));
        Value := PercentDecode(TextFrom(Option, Position + 1));
      end;
      if (Key = 'socket') and (Value <> '') and (Value[0] = 47) then
        Result.Socket := Value
      else if (Key = 'tls') and (LowerCase(Value) = 'require') then
        Result.Tls := dtRequire
      else if (Key = 'tls') and (LowerCase(Value) = 'verify') then
        Result.Tls := dtVerify
      else if (Key = 'ca') and (Value <> '') and (Value[0] = 47) then
        Result.CaFile := Value
      else
        raise Exception.Create('indirizzo della base ' + Name + ': opzione non riconosciuta "' + Option
          + '" (ammesse socket=/percorso, tls=require, tls=verify, ca=/file)');
    end;
    if (Pos(#10, Result.Socket + Result.CaFile) >= 0) or (Pos(#13, Result.Socket + Result.CaFile) >= 0) then
      raise Exception.Create('indirizzo della base ' + Name + ': percorso non valido');
    if (Result.Tls = dtVerify) and (Result.CaFile = '') then
      raise Exception.Create('indirizzo della base ' + Name + ': tls=verify vuole anche ca=/file con il certificato dell''autorità');
    if (Result.CaFile <> '') and (Result.Tls <> dtVerify) then
      raise Exception.Create('indirizzo della base ' + Name + ': ca= serve solo con tls=verify');
  end;
  Result.Database := PercentDecode(Rest);
  Position := Pos(':', HostPort);
  if Position >= 0 then
  begin
    Result.Host := Copy(HostPort, 0, Position);
    PortText := TextFrom(HostPort, Position + 1);
    Number := 0;
    if (PortText = '') or (Length(PortText) > 5) then
      Number := -1
    else
      for Index := 0 to Length(PortText) - 1 do
        if (Number >= 0) and (PortText[Index] >= 48) and (PortText[Index] <= 57) then
          Number := Number * 10 + (PortText[Index] - 48)
        else
          Number := -1;
    if (Number < 1) or (Number > 65535) then
      raise Exception.Create('indirizzo della base ' + Name + ': porta non valida');
    Result.Port := Number;
  end
  else
    Result.Host := HostPort;
  if (Result.User = '') or (Result.Host = '') or (Result.Database = '') then
    raise Exception.Create('indirizzo della base ' + Name + ': atteso tipo://utente:parola@host:porta/base');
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
  FIdle := TList<TPspDbConn>.Create();
  FIdleLock := TPspLock.Create();
  StatementTimeoutMs := PspDefaultStatementTimeoutMs;
  MaxIdle := 8;
end;

function NowMs(): Int64;
begin
  Result := InstantNow().ToUnixMillis();
end;

procedure CloseQuietly(Conn: TPspDbConn);
begin
  try
    Conn.Link.Close();
  except
    on E: Exception do
      Conn.Failed := True;
  end;
end;

function TPspDbRegistry.Take(const Name: string): TPspDbConn;
var
  Index: Int;
  Candidate: TPspDbConn;
  Old: TList<TPspDbConn>;
  Tick: Int64;
  Wanted: string;
  Alive, Searching: Boolean;
begin
  Result := nil;
  Wanted := LowerCase(Name);
  Old := TList<TPspDbConn>.Create();
  Searching := True;
  while Searching do
  begin
    Candidate := nil;
    Tick := NowMs();
    FIdleLock.Lock();
    try
      { le scadute escono, di qualunque base siano; poi la più recente di quella chiesta }
      for Index := FIdle.Count - 1 downto 0 do
        if Tick - FIdle[Index].IdleSinceMs > PspDbIdleMaxMs then
        begin
          Old.Add(FIdle[Index]);
          FIdle.Delete(Index);
        end;
      for Index := FIdle.Count - 1 downto 0 do
        if (Candidate = nil) and (FIdle[Index].Name = Wanted) then
        begin
          Candidate := FIdle[Index];
          FIdle.Delete(Index);
        end;
    finally
      FIdleLock.Unlock();
    end;
    if Candidate = nil then
      Searching := False
    else
    begin
      Alive := True;
      if Tick - Candidate.IdleSinceMs > PspDbIdleProbeMs then
        try
          Candidate.Link.Exec('select 1');
        except
          on E: Exception do
            Alive := False;
        end;
      if Alive then
      begin
        Candidate.Unproven := True;
        Result := Candidate;
        Searching := False;
      end
      else
        Old.Add(Candidate);
    end;
  end;
  for Index := 0 to Old.Count - 1 do
    CloseQuietly(Old[Index]);
end;

{ Chiude le connessioni inattive di una base. Serve quando una connessione ripresa fallisce al
  primo uso: quasi sempre il server della base è stato riavviato e le altre sono morte come
  lei. Così dopo un riavvio fallisce una pagina, non una per ogni connessione tenuta. }
procedure TPspDbRegistry.DropIdle(const Name: string);
var
  Index: Int;
  Old: TList<TPspDbConn>;
  Wanted: string;
begin
  Wanted := LowerCase(Name);
  Old := TList<TPspDbConn>.Create();
  FIdleLock.Lock();
  try
    for Index := FIdle.Count - 1 downto 0 do
      if FIdle[Index].Name = Wanted then
      begin
        Old.Add(FIdle[Index]);
        FIdle.Delete(Index);
      end;
  finally
    FIdleLock.Unlock();
  end;
  for Index := 0 to Old.Count - 1 do
    CloseQuietly(Old[Index]);
end;

procedure TPspDbRegistry.Give(Conn: TPspDbConn);
var
  Index, Same: Int;
  Keep: Boolean;
begin
  Keep := (Conn.Kind <> dkSqlite) and (not Conn.Failed) and (MaxIdle > 0);
  if Keep and Conn.Explicit then
    { una transazione aperta e non confermata si annulla, anche dopo un errore della pagina }
    try
      Conn.Link.Exec('ROLLBACK');
    except
      on E: Exception do
        Keep := False;
    end;
  Conn.Explicit := False;
  if Keep then
  begin
    Conn.IdleSinceMs := NowMs();
    FIdleLock.Lock();
    try
      Same := 0;
      for Index := 0 to FIdle.Count - 1 do
        if FIdle[Index].Name = Conn.Name then
          Same := Same + 1;
      Keep := Same < MaxIdle;
      if Keep then
        FIdle.Add(Conn);
    finally
      FIdleLock.Unlock();
    end;
  end;
  if not Keep then
    CloseQuietly(Conn);
end;

function TPspDbRegistry.IdleCount: Int;
begin
  FIdleLock.Lock();
  try
    Result := FIdle.Count;
  finally
    FIdleLock.Unlock();
  end;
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
  begin
    { un indirizzo sbagliato ferma l'avvio, non la prima pagina che usa la base }
    if PspParseDbTarget(Name, Path).Kind = dkMysql then
      PspMysqlLoad()
    else
      PspPgLoad();
  end;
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
    FStatement := FConn.Link.Prepare(Sql);
  except
    on E: Exception do
    begin
      FStatement := nil;
      FPrepareError := E.Message;
    end;
  end;
end;

{ Un'istruzione è fallita su questa connessione: a fine pagina non la si tiene. Se era stata
  appena ripresa da quelle tenute da parte, le altre della stessa base sono sospette. }
procedure MarkFailed(Registry: TPspDbRegistry; Conn: TPspDbConn);
begin
  if Conn = nil then
    Exit;
  Conn.Failed := True;
  if Conn.Unproven and (Registry <> nil) then
    Registry.DropIdle(Conn.Name);
  Conn.Unproven := False;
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
    vkBoolean: FStatement.BindBoolean(Index, Value.IntValue <> 0);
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
    Result := Conn.Link.Changes();
    Conn.Unproven := False;
  except
    on E: Exception do
    begin
      MarkFailed(FSession.FRegistry, Conn);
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
        DriverInteger: Kind := fkLargeInt;
        DriverFloat: Kind := fkFloat;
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
    FNulls.SetItem(Column, FStatement.ColumnType(Column) = DriverNull);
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
            FFloats.SetItem(Column, Moment + FStatement.ColumnMomentShift(Column));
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
  try
    HasRow := FStatement.Step();
  except
    on E: Exception do
    begin
      MarkFailed(FSession.FRegistry, FConn);
      raise EPspDbError.Create(E.Message);
    end;
  end;
  FConn.Unproven := False;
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
    if (Conn.Kind <> dkSqlite) and (FRegistry <> nil) then
    begin
      { una connessione a un server torna fra quelle tenute da parte, se è sana }
      FRegistry.Give(Conn);
      Continue;
    end;
    if Conn.Explicit then
    begin
      { una transazione aperta e non confermata si annulla, anche dopo un errore della pagina }
      try
        Conn.Link.Exec('ROLLBACK');
      except
        on E: Exception do
          Conn.Explicit := False;
      end;
      Conn.Explicit := False;
    end;
    Conn.Link.Close();
  end;
  FConns.Clear();
end;

function TPspDbSession.NeedConn(const Name: string): TPspDbConn;
var
  Index: Int;
  Path, Wanted, SslMode, Host, Seconds, Millis: string;
  TlsMode: Int;
  Limited: Boolean;
  Target: TPspDbTarget;
  Sqlite: TSqliteConnection;
begin
  Wanted := LowerCase(Name);
  for Index := 0 to FConns.Count - 1 do
    if FConns[Index].Name = Wanted then
      Exit(FConns[Index]);
  if (FRegistry = nil) or not FRegistry.Find(Name, Path) then
    raise Exception.Create('DB: base di dati non definita nella configurazione del server: ' + Name);
  Result := FRegistry.Take(Name);
  if Result <> nil then
  begin
    FConns.Add(Result);
    Exit;
  end;
  Target := PspParseDbTarget(Name, Path);
  Result := TPspDbConn.Create();
  Result.Failed := False;
  Result.Unproven := False;
  Result.IdleSinceMs := 0;
  Result.Name := Wanted;
  Result.Kind := Target.Kind;
  Result.Explicit := False;
  if Target.Kind = dkPostgres then
  begin
    SslMode := '';
    if Target.Tls = dtRequire then
      SslMode := 'require'
    else if Target.Tls = dtVerify then
      SslMode := 'verify-full';
    Host := Target.Host;
    { socket Unix: per PostgreSQL l'host è la cartella del socket }
    if Target.Socket <> '' then
      Host := Target.Socket;
    try
      Result.Link := TPgConnection.Create(Host, Target.Port, Target.User, Target.Password, Target.Database, SslMode,
        Target.CaFile);
    except
      on E: Exception do
        raise EPspDbError.Create('DB ' + Name + ': ' + E.Message);
    end;
    try
      { gli avvisi («la tabella non esiste, salto») finirebbero su stderr; il tetto di durata
        di un'istruzione lo fa rispettare il server della base }
      Result.Link.Exec('SET client_min_messages = warning');
      Result.Link.Exec('SET statement_timeout = ' + IntToStr(FRegistry.StatementTimeoutMs));
    except
      on E: Exception do
      begin
        Result.Link.Close();
        raise EPspDbError.Create('DB ' + Name + ': ' + E.Message);
      end;
    end;
    FConns.Add(Result);
    Exit;
  end;
  if Target.Kind = dkMysql then
  begin
    Host := Target.Host;
    { socket Unix: il file del socket, e l'host dev'essere localhost perché la libreria lo usi }
    if Target.Socket <> '' then
      Host := 'localhost';
    TlsMode := 0;
    if Target.Tls = dtRequire then
      TlsMode := 1
    else if Target.Tls = dtVerify then
      TlsMode := 2;
    try
      Result.Link := TMyConnection.Create(Host, Target.Port, Target.User, Target.Password, Target.Database,
        Target.Socket, TlsMode, Target.CaFile);
    except
      on E: Exception do
        raise EPspDbError.Create('DB ' + Name + ': ' + E.Message);
    end;
    { il tetto di durata di un'istruzione. MariaDB: secondi, ogni istruzione. MySQL: millisecondi,
      solo le select. Si prova il primo, poi il secondo. }
    Seconds := 'SET SESSION max_statement_time = ' + IntToStr(FRegistry.StatementTimeoutMs div 1000) + '.'
      + IntToStr((FRegistry.StatementTimeoutMs mod 1000) div 100);
    Millis := 'SET SESSION max_execution_time = ' + IntToStr(FRegistry.StatementTimeoutMs);
    Limited := False;
    try
      Result.Link.Exec(Seconds);
      Limited := True;
    except
      on E: Exception do
        Limited := False;
    end;
    if not Limited then
      try
        Result.Link.Exec(Millis);
      except
        on E: Exception do
          Limited := False;
      end;
    FConns.Add(Result);
    Exit;
  end;
  try
    Sqlite := TSqliteConnection.Create(Path);
  except
    on E: Exception do
      raise EPspDbError.Create('DB ' + Name + ': ' + E.Message);
  end;
  Result.Link := Sqlite;
  try
    { chi trova la base occupata da un'altra richiesta aspetta un po' invece di fallire subito;
      le chiavi esterne in SQLite sono spente se non lo si chiede }
    Sqlite.SetBusyTimeout(PspDbBusyTimeoutMs);
    Sqlite.Exec('PRAGMA foreign_keys = ON');
    Sqlite.SetDeadline(FRegistry.StatementTimeoutMs);
  except
    on E: Exception do
    begin
      Sqlite.Close();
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
  try
    Result := NeedConn(Conn).Link.LastRowId();
  except
    { PostgreSQL: errore se in questa connessione nessun insert ha ancora generato un id }
    on E: EPostgres do
      raise Exception.Create('DB.LastId: su ' + Conn + ' nessun identificativo generato da un insert di questa pagina');
  end;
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
  Target.Link.Exec('BEGIN');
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
  Target.Link.Exec('COMMIT');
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
  Target.Link.Exec('ROLLBACK');
end;

end.
