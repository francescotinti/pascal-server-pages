unit pspdb;

{ Accesso ai dati per le pagine, sopra SQLdb. Per ora solo SQLite.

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
    function GetCount: Integer;
  public
    constructor Create;
    destructor Destroy; override;
    { Va chiamata solo all'avvio, prima di servire richieste. }
    procedure Add(const Name, Path: string);
    function Find(const Name: string; out Path: string): Boolean;
    property Count: Integer read GetCount;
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

implementation

uses
  SyncObjs, db, sqldb, sqlite3conn;

var
  { Creare, aprire e distruggere una connessione SQLdb da più thread insieme dà violazioni di
    accesso (verificato con 8 thread): queste tre operazioni avvengono una alla volta. Le
    istruzioni, ciascuna sulla propria connessione, restano in parallelo. }
  ConnLock: TCriticalSection;

const
  BusyTimeoutMs = 2000;

type
  TConn = class
    Name: string;
    Connection: TSQLite3Connection;
    Transaction: TSQLTransaction;
    { transazione aperta dalla pagina: senza, ogni Execute è confermata subito }
    Explicit: Boolean;
    destructor Destroy; override;
  end;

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

{ ---------- TPspDbRegistry ---------- }

constructor TPspDbRegistry.Create;
begin
  FNames := TStringList.Create;
  FPaths := TStringList.Create;
end;

destructor TPspDbRegistry.Destroy;
begin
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
    TObject(FConns[I]).Free;
  FConns.Free;
  inherited;
end;

function TPspDbSession.NeedConn(const Name: string): TObject;
var
  I: Integer;
  Path: string;
  C: TConn;
begin
  for I := 0 to FConns.Count - 1 do
    if TConn(FConns[I]).Name = LowerCase(Name) then
      Exit(TObject(FConns[I]));
  if (FRegistry = nil) or not FRegistry.Find(Name, Path) then
    raise Exception.Create('DB: base di dati non definita nella configurazione del server: ' + Name);
  C := TConn.Create;
  try
    C.Name := LowerCase(Name);
    ConnLock.Acquire;
    try
      C.Connection := TSQLite3Connection.Create(nil);
      C.Transaction := TSQLTransaction.Create(nil);
      C.Connection.DatabaseName := Path;
      C.Connection.Transaction := C.Transaction;
      C.Connection.Open;
    finally
      ConnLock.Release;
    end;
    { chi trova la base occupata da un'altra richiesta aspetta un po' invece di fallire subito;
      le chiavi esterne in SQLite sono spente se non lo si chiede }
    C.Connection.ExecuteDirect('PRAGMA busy_timeout = ' + IntToStr(BusyTimeoutMs));
    C.Connection.ExecuteDirect('PRAGMA foreign_keys = ON');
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
        P.DataType := ftString;
        P.Clear;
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
    if not C.Explicit then
      C.Transaction.Commit;
  except
    if (not C.Explicit) and C.Transaction.Active then
      C.Transaction.Rollback;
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
    TSQLQuery(FQuery).Open;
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
  TSQLQuery(FQuery).Next;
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

finalization
  ConnLock.Free;
end.
