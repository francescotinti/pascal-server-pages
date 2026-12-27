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
      colonna NULL lascia la proprietà com'è. Riempie anche le proprietà della sezione public
      (conservate, non mostrate). Restituisce quante proprietà ha riempito. La
      classe di Target dev'essere fra quelle date al generatore. }
    function MapRow(Target: TPspBean): Int;
    { La colonna Column della riga corrente dentro la proprietà Found di Target, secondo il suo
      tipo. Falso, e la proprietà resta com'è, se la colonna è NULL o il tipo non si conserva. }
    function FillProperty(Target: TPspBean; Found: TPspBeanProperty; const Column: string): Boolean;
    { Esegue Work dentro una transazione sulla base Conn. Le eccezioni di Work passano così come
      sono dopo l'annullamento; quelle della base diventano EPspDataError. Chiamata dentro
      un'altra si unisce a quella aperta: conferma e annullamento sono di chi sta fuori, e un
      lavoro interno fallito annulla tutto (EPspDataError, se chi sta fuori aveva fermato l'errore). }
    procedure InTransaction(const Conn: string; Work: TPspDaoWork);
    { Esegue Work senza transazione, con la stessa traduzione degli errori. }
    procedure Guarded(Work: TPspDaoWork);
  public
    constructor Create(Session: TPspDbSession); virtual;
    { la sessione dei dati della richiesta in corso }
    function Db: TPspDbSession;
  end;

{ Se E viene dalla base di dati ne solleva un'altra, EPspDataError (EPspDuplicateKey per una chiave
  o un valore unico già presenti); le eccezioni del sito restano come sono, e chi chiama rilancia. }
procedure PspTranslateDataError(E: Exception);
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
procedure PspTranslateDataError(E: Exception);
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
    { anche le proprietà della sezione public: chi legge una riga in un oggetto lo riempie tutto }
    Found := PspBeanPersistentProperty(Target, Name);
    if Found = nil then
      Found := PspBeanPersistentProperty(Target, ReplaceAll(Name, '_', ''));
    if (Found = nil) or not Found.Writable then
      Continue;
    if FillProperty(Target, Found, Name) then
      Result := Result + 1;
  end;
end;

function TPspDao.FillProperty(Target: TPspBean; Found: TPspBeanProperty; const Column: string): Boolean;
var
  Whole: Int64;
begin
  Result := False;
  if FDb.FieldIsNull(Column) then
    Exit;
  case Found.Kind of
    propInteger:
      begin
        { FieldInt, come nelle pagine, dà un intero a 32 bit: una proprietà Int64 lo vuole intero.
          Ciò che non è scritto come un intero (un numero con la virgola, un testo) resta a FieldInt,
          che arrotonda o dice che cosa non va }
        if not PspParseInteger(FDb.Field(Column), Whole) then
          Whole := FDb.FieldInt(Column);
        PspBeanStore(Target, Found, PspInteger(Whole));
      end;
    propBoolean: PspBeanStore(Target, Found, PspBoolean(FDb.FieldInt(Column) <> 0));
    propFloat: PspBeanStore(Target, Found, PspFloat(FDb.FieldFloat(Column)));
    propText: PspBeanStore(Target, Found, PspText(FDb.Field(Column)));
    propDate: PspBeanStore(Target, Found, PspFromDate(FDb.FieldDate(Column)));
    propTime: PspBeanStore(Target, Found, PspFromTime(FDb.FieldTime(Column)));
    propDateTime: PspBeanStore(Target, Found, PspFromDateTime(FDb.FieldDateTime(Column)));
    propInstant: PspBeanStore(Target, Found, PspFromInstant(FDb.FieldInstant(Column)));
  else
    Exit;
  end;
  Result := True;
end;

procedure TPspDao.InTransaction(const Conn: string; Work: TPspDaoWork);
begin
  { una transazione c'è già (un altro InTransaction, di questo DAO o di un altro, o la pagina): il
    lavoro si unisce a quella, e a confermare o annullare è chi l'ha aperta (in Spring: REQUIRED).
    Se fallisce, quella transazione non si conferma più, nemmeno se chi sta fuori ferma l'eccezione }
  if FDb.InTransaction(Conn) then
  begin
    try
      Work();
    except
      on E: Exception do
      begin
        FDb.MarkRollbackOnly(Conn);
        PspTranslateDataError(E);
        raise;
      end;
    end;
    Exit;
  end;
  try
    FDb.BeginTransaction(Conn);
    try
      Work();
      if FDb.RollbackOnly(Conn) then
        raise EPspDataError.Create('InTransaction: un lavoro dentro la transazione è fallito, e la transazione è annullata');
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
      PspTranslateDataError(E);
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
      PspTranslateDataError(E);
      raise;
    end;
  end;
end;

end.
