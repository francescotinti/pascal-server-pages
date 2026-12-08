unit pspdao;

{ La base per i DAO di un sito: l'unico strato che parla con la base di dati.

      TProdottoDao = class(TPspDao)
        function Trova(Id: Integer): TProdotto;
      end;

      Dao := TProdottoDao.Create(Db);          // nel controller: Db è quello della richiesta

  Tre aiuti:
  - MapRow(Oggetto): la riga corrente nelle proprietà published con il nome delle colonne
    (prezzo_cent → PrezzoCent), senza scrivere un'assegnazione per colonna;
  - InTransaction(Base, @Lavoro): apre la transazione, esegue, conferma; se Lavoro solleva
    un'eccezione annulla tutto e la rilancia;
  - errori con una sola forma: EPspDataError (EPspDuplicateKey se è violata un'unicità), qualunque
    sia il motore sotto. }

{$mode objfpc}{$H+}

interface

uses
  SysUtils, TypInfo, pspdb;

type
  EPspDataError = class(Exception);
  { Una riga con quella chiave c'è già (vincolo di unicità o chiave primaria). }
  EPspDuplicateKey = class(EPspDataError);

  TPspDaoWork = procedure of object;

  TPspDao = class
  private
    FDb: TPspDbSession;
  protected
    property Db: TPspDbSession read FDb;
    { La riga corrente dell'istruzione principale (Db.Prepare) dentro Target. Una colonna senza
      proprietà, o una proprietà senza colonna, si salta; una colonna NULL lascia la proprietà
      com'è. Restituisce quante proprietà ha riempito. }
    function MapRow(Target: TObject): Integer;
    { Esegue Work dentro una transazione sulla base Conn. Le eccezioni di Work passano così
      come sono dopo l'annullamento; quelle della base diventano EPspDataError. }
    procedure InTransaction(const Conn: string; Work: TPspDaoWork);
    { Esegue Work senza transazione, con la stessa traduzione degli errori. }
    procedure Guarded(Work: TPspDaoWork);
  public
    constructor Create(ADb: TPspDbSession); virtual;
  end;

{ Vero se il messaggio dell'errore è quello di un'unicità violata (SQLite, PostgreSQL, MySQL). }
function PspIsDuplicateKey(const Message: string): Boolean;

implementation

uses
  db, sqldb;

function PspIsDuplicateKey(const Message: string): Boolean;
var
  Lower: string;
begin
  Lower := LowerCase(Message);
  Result := (Pos('unique constraint', Lower) > 0) or (Pos('duplicate key', Lower) > 0) or
    (Pos('duplicate entry', Lower) > 0) or (Pos('primary key must be unique', Lower) > 0);
end;

{ Le eccezioni del sito passano; quelle della base prendono una forma sola. }
procedure Translate(E: Exception);
begin
  if E is EPspDataError then
    Exit;
  if E is EDatabaseError then
  begin
    { prima i codici del motore (PostgreSQL 23505, MySQL 1062), poi il testo (SQLite) }
    if ((E is ESQLDatabaseError) and ((ESQLDatabaseError(E).SQLState = '23505') or
      (ESQLDatabaseError(E).ErrorCode = 1062))) or PspIsDuplicateKey(E.Message) then
      raise EPspDuplicateKey.Create(E.Message)
    else
      raise EPspDataError.Create(E.Message);
  end;
end;

constructor TPspDao.Create(ADb: TPspDbSession);
begin
  inherited Create;
  if ADb = nil then
    raise EPspDataError.Create('TPspDao: manca la sessione della base di dati');
  FDb := ADb;
end;

function TPspDao.MapRow(Target: TObject): Integer;
var
  Column: Integer;
  Name: string;
  Info: PPropInfo;
begin
  Result := 0;
  { le colonne si contano da 1 }
  for Column := 1 to FDb.FieldCount do
  begin
    Name := FDb.FieldName(Column);
    Info := GetPropInfo(Target, Name);
    if Info = nil then
      Info := GetPropInfo(Target, StringReplace(Name, '_', '', [rfReplaceAll]));
    if (Info = nil) or (Info^.SetProc = nil) or FDb.FieldIsNull(Name) then
      Continue;
    case Info^.PropType^.Kind of
      tkInteger, tkInt64:
        SetOrdProp(Target, Info, FDb.FieldInt(Name));
      tkBool:
        SetOrdProp(Target, Info, Ord(FDb.FieldInt(Name) <> 0));
      tkFloat:
        SetFloatProp(Target, Info, FDb.FieldFloat(Name));
      tkSString, tkLString, tkAString:
        SetStrProp(Target, Info, FDb.Field(Name));
    else
      Continue;
    end;
    Inc(Result);
  end;
end;

procedure TPspDao.InTransaction(const Conn: string; Work: TPspDaoWork);
begin
  try
    FDb.BeginTransaction(Conn);
    try
      Work;
      FDb.Commit(Conn);
    except
      try
        FDb.Rollback(Conn);
      except
        { l'errore da mostrare è il primo, non quello dell'annullamento }
      end;
      raise;
    end;
  except
    on E: Exception do
    begin
      Translate(E);
      raise;
    end;
  end;
end;

procedure TPspDao.Guarded(Work: TPspDaoWork);
begin
  try
    Work;
  except
    on E: Exception do
    begin
      Translate(E);
      raise;
    end;
  end;
end;

end.
