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

  { Una transazione in corso per conto di un lavoro (InTransaction, o un metodo [Transactional]):
    su quale base, e se l'ha aperta questo lavoro (allora la conferma o l'annulla lui) o se si è
    unito a una già aperta. }
  TPspTransactionScope = class
  public
    Db: TPspDbSession;
    Conn, Who: string;
    Owner: Boolean;
    { la transazione che c'era, messa da parte per aprirne una indipendente (requires-new) }
    Held: TPspDbSuspended;
  end;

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
    { La base su cui girano i metodi [Transactional] di questo DAO; '' (l'unica base del sito) se
      non lo si ridefinisce. Il DAO generico dà quella della sua classe. }
    function TransactionDatabase: string; virtual;
  end;

{ Se E viene dalla base di dati ne solleva un'altra, EPspDataError (EPspDuplicateKey per una chiave
  o un valore unico già presenti); le eccezioni del sito restano come sono, e chi chiama rilancia. }
procedure PspTranslateDataError(E: Exception);
{ Vero se il messaggio dell'errore è quello di un'unicità violata. }
function PspIsDuplicateKey(const Message: string): Boolean;

{ Le tre mosse di un lavoro in transazione; le usano TPspDao.InTransaction e le sottoclassi che il
  generatore scrive per i metodi [Transactional]:

      Scope := nil;
      try
        Scope := PspTransactionBegin(…);
        …il lavoro…
        PspTransactionLeave(Scope);
      except
        on E: Exception do begin PspTransactionFail(Scope, E); raise; end;
      end;

  Begin: se sulla base c'è già una transazione il lavoro si unisce a quella (in Spring: REQUIRED),
  altrimenti la apre, di sola lettura se ReadOnly (chi si unisce prende quella che trova). Con
  RequiresNew non si unisce: mette da parte quella che c'è (TPspDbSession.Suspend) e ne apre una
  sua su un'altra connessione, che conferma o annulla da sola; poi quella di prima riprende. Leave: chi l'ha aperta la conferma (EPspDataError se un lavoro interno era
  fallito). Fail: chi l'ha aperta l'annulla; chi si era unito la segna da annullare, e non si
  conferma più nemmeno se chi sta fuori ferma l'eccezione. Poi un errore della base diventa
  EPspDataError (ne parte un'altra); un'eccezione del sito resta com'è, e chi chiama rilancia.
  Who è il nome per i messaggi. }
function PspTransactionBegin(Db: TPspDbSession; const Conn, Who: string; ReadOnly, RequiresNew: Boolean): TPspTransactionScope;
procedure PspTransactionLeave(Scope: TPspTransactionScope);
procedure PspTransactionFail(Scope: TPspTransactionScope; E: Exception);
{ Begin per un metodo [Transactional]: Database è la base del DAO (TransactionDatabase); '' vuol
  dire l'unica base del sito (un servizio, o un DAO che non ne dice una). Who: 'TClasse.Metodo'.
  Options: ciò che sta fra le parentesi dell'attributo, separato da virgole: 'read-only' (la
  transazione è di sola lettura), 'requires-new' (una transazione sua, indipendente da quella in
  corso), 'db=nome' (la base, al posto di Database). }
function PspTransactionEnter(Session: TPspDbSession; const Database, Who, Options: string): TPspTransactionScope;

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

function PspTransactionBegin(Db: TPspDbSession; const Conn, Who: string; ReadOnly, RequiresNew: Boolean): TPspTransactionScope;
var
  Held: TPspDbSuspended;
begin
  Result := TPspTransactionScope.Create();
  Result.Db := Db;
  Result.Conn := Conn;
  Result.Who := Who;
  Result.Held := nil;
  if RequiresNew and Db.InTransaction(Conn) then
    Result.Held := Db.Suspend(Conn);
  { una transazione c'è già (un altro lavoro, di questo oggetto o di un altro, o la pagina): il
    lavoro si unisce a quella, e a confermare o annullare è chi l'ha aperta }
  Result.Owner := not Db.InTransaction(Conn);
  if Result.Owner then
  begin
    try
      if ReadOnly then
        Db.BeginReadOnly(Conn)
      else
        Db.BeginTransaction(Conn);
    except
      { non è partita: non c'è nulla da annullare, e quella messa da parte riprende }
      Held := Result.Held;
      if Held <> nil then
        Db.Resume(Held);
      raise;
    end;
  end;
end;

{ Finita una transazione indipendente, quella messa da parte riprende (una volta sola). }
procedure Resumed(Scope: TPspTransactionScope);
var
  Held: TPspDbSuspended;
begin
  Held := Scope.Held;
  Scope.Held := nil;
  if Held <> nil then
    Scope.Db.Resume(Held);
end;

procedure PspTransactionLeave(Scope: TPspTransactionScope);
begin
  if not Scope.Owner then
    Exit;
  if Scope.Db.RollbackOnly(Scope.Conn) then
    raise EPspDataError.Create(Scope.Who + ': un lavoro dentro la transazione è fallito, e la transazione è annullata');
  Scope.Db.Commit(Scope.Conn);
  Resumed(Scope);
end;

procedure PspTransactionFail(Scope: TPspTransactionScope; E: Exception);
begin
  if (Scope <> nil) and (Scope.Db <> nil) then
  begin
    if Scope.Owner then
    begin
      try
        Scope.Db.Rollback(Scope.Conn);
      except
        { l'errore da mostrare è il primo, non quello dell'annullamento }
      end;
      Resumed(Scope);
    end
    else
      Scope.Db.MarkRollbackOnly(Scope.Conn);
  end;
  PspTranslateDataError(E);
end;

function PspTransactionEnter(Session: TPspDbSession; const Database, Who, Options: string): TPspTransactionScope;
var
  Conn, Rest, Part: string;
  Comma: Int;
  ReadOnly, RequiresNew: Boolean;
begin
  if Session = nil then
    raise EPspDataError.Create(Who + ': [Transactional]: manca la sessione della base di dati');
  Conn := Database;
  ReadOnly := False;
  RequiresNew := False;
  Rest := Options;
  while Rest <> '' do
  begin
    Comma := Pos(',', Rest);
    if Comma < 0 then
    begin
      Part := Rest;
      Rest := '';
    end
    else
    begin
      Part := Copy(Rest, 0, Comma);
      Rest := Copy(Rest, Comma + 1, Length(Rest) - Comma - 1);
    end;
    Part := LowerCase(Trim(Part));
    if Part = 'read-only' then
      ReadOnly := True
    else if Part = 'requires-new' then
      RequiresNew := True
    else if (Copy(Part, 0, 3) = 'db=') and (Length(Part) > 3) then
      Conn := Copy(Part, 3, Length(Part) - 3)
    else if Part <> '' then
      raise EPspDataError.Create(Who + ': [Transactional(''' + Options + ''')]: opzione sconosciuta «' + Part + '»');
  end;
  if Conn = '' then
    Conn := Session.OnlyDatabase();
  if Conn = '' then
    raise EPspDataError.Create(Who + ': [Transactional] non sa su quale base lavorare: il sito ne ha più d''una, o nessuna');
  Result := PspTransactionBegin(Session, Conn, Who, ReadOnly, RequiresNew);
end;

function TPspDao.TransactionDatabase: string;
begin
  Result := '';
end;

procedure TPspDao.InTransaction(const Conn: string; Work: TPspDaoWork);
var
  Scope: TPspTransactionScope;
begin
  Scope := nil;
  try
    Scope := PspTransactionBegin(FDb, Conn, 'InTransaction', False, False);
    Work();
    PspTransactionLeave(Scope);
  except
    on E: Exception do
    begin
      PspTransactionFail(Scope, E);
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
