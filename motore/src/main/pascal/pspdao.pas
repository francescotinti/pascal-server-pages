{ La base da cui derivano le classi che parlano con la base di dati (DAO): l'unico posto del sito
  dove c'è SQL. Stessi membri della versione per Free Pascal (src/pspdao.pas).

      TNotaDao = class(TPspDao)
        function Trova(Id: Int; UnaNota: TNota): Boolean;
      ...
      Db().Prepare(BASE, 'select id, titolo from note where id = :id');
      Db().ParamInteger('id', Id);
      Result := not Db().EOF();
      if Result then
        MapRow(UnaNota);

  Si crea con Create(Db) dentro un controller: la sessione è quella della richiesta in corso. }
unit pspdao;

interface

uses
  SysUtils, StrUtils, Generics.Collections, pspscript, basedb.sqlite, basedb.postgres, basedb.mysql, basedb.connection, DateUtils, pspdate, pspdb, pspbean;

type
  EPspDataError = class(Exception);
  { Una riga con quella chiave c'è già (vincolo di unicità o chiave primaria). }
  EPspDuplicateKey = class(EPspDataError);

  TPspDaoWork = procedure of object;

  TPspDao = class
  private
    FDb: TPspDbSession;
  protected
    { La riga corrente dell'istruzione principale (Db.Prepare) dentro Target. Una colonna senza
      proprietà, o una proprietà senza colonna, si salta (prezzo_cent trova PrezzoCent); una
      colonna NULL lascia la proprietà com'è. Restituisce quante proprietà ha riempito. La
      classe di Target dev'essere fra quelle date al generatore. }
    function MapRow(Target: TPspBean): Int;
    { Esegue Work dentro una transazione sulla base Conn. Le eccezioni di Work passano così come
      sono dopo l'annullamento; quelle della base diventano EPspDataError. }
    procedure InTransaction(const Conn: string; Work: TPspDaoWork);
    { Esegue Work senza transazione, con la stessa traduzione degli errori. }
    procedure Guarded(Work: TPspDaoWork);
  public
    constructor Create(Session: TPspDbSession); virtual;
    { la sessione dei dati della richiesta in corso }
    function Db: TPspDbSession;
  end;

{ Vero se il messaggio dell'errore è quello di un'unicità violata. }
function PspIsDuplicateKey(const Message: string): Boolean;

implementation

function PspIsDuplicateKey(const Message: string): Boolean;
var
  Lower: string;
begin
  Lower := LowerCase(Message);
  Result := (Pos('unique constraint', Lower) >= 0) or (Pos('duplicate key', Lower) >= 0)
    or (Pos('duplicate entry', Lower) >= 0) or (Pos('primary key must be unique', Lower) >= 0);
end;

{ Le eccezioni del sito passano; quelle della base prendono una forma sola. Vero se E è stata
  tradotta (e allora ne è partita un'altra). }
procedure Translate(E: Exception);
begin
  if E is EPspDataError then
    Exit;
  if (E is EPspDbError) or (E is EDbError) or (E is ESqlite) or (E is EPostgres) or (E is EMysql) then
  begin
    { prima il codice del motore (PostgreSQL 23505, MySQL 1062), poi il testo (SQLite) }
    if (PspDbSqlState(E.Message) = '23505') or (PspDbMysqlCode(E.Message) = 1062) or PspIsDuplicateKey(E.Message) then
      raise EPspDuplicateKey.Create(E.Message)
    else
      raise EPspDataError.Create(E.Message);
  end;
end;

constructor TPspDao.Create(Session: TPspDbSession);
begin
  if Session = nil then
    raise EPspDataError.Create('TPspDao: manca la sessione della base di dati');
  FDb := Session;
end;

function TPspDao.Db: TPspDbSession;
begin
  Result := FDb;
end;

function TPspDao.MapRow(Target: TPspBean): Int;
var
  Column: Int;
  Name: string;
  Found: TPspBeanProperty;
begin
  Result := 0;
  { le colonne si contano da 1 }
  for Column := 1 to FDb.FieldCount() do
  begin
    Name := FDb.FieldName(Column);
    Found := PspBeanProperty(Target, Name);
    if Found = nil then
      Found := PspBeanProperty(Target, ReplaceAll(Name, '_', ''));
    if (Found = nil) or not Found.Writable or FDb.FieldIsNull(Name) then
      Continue;
    case Found.Kind of
      propInteger: PspBeanSet(Target, Found.Name, PspInteger(FDb.FieldInt(Name)));
      propBoolean: PspBeanSet(Target, Found.Name, PspBoolean(FDb.FieldInt(Name) <> 0));
      propFloat: PspBeanSet(Target, Found.Name, PspFloat(FDb.FieldFloat(Name)));
      propText: PspBeanSet(Target, Found.Name, PspText(FDb.Field(Name)));
      propDate: PspBeanSet(Target, Found.Name, PspFromDate(FDb.FieldDate(Name)));
      propTime: PspBeanSet(Target, Found.Name, PspFromTime(FDb.FieldTime(Name)));
      propDateTime: PspBeanSet(Target, Found.Name, PspFromDateTime(FDb.FieldDateTime(Name)));
      propInstant: PspBeanSet(Target, Found.Name, PspFromInstant(FDb.FieldInstant(Name)));
    else
      Continue;
    end;
    Result := Result + 1;
  end;
end;

procedure TPspDao.InTransaction(const Conn: string; Work: TPspDaoWork);
begin
  try
    FDb.BeginTransaction(Conn);
    try
      Work();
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
    Work();
  except
    on E: Exception do
    begin
      Translate(E);
      raise;
    end;
  end;
end;

end.
