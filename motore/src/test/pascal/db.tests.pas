{ I dati sopra SQLite, su un file in una cartella temporanea: parametri e colonne coi loro tipi,
  NULL, errori, istruzioni di DB.Query, transazioni, ciò che resta a fine pagina. I casi vengono
  da ciò che fa la versione per Free Pascal (misurato: doc/HISTORY.md). }
unit Db.Tests;

interface

uses
  blaise.testing, SysUtils, StrUtils, Generics.Collections, IO.Files, pspscript, basedb.target, basedb.postgres, basedb.mysql, pspdao, pspdb;

type
  TDbTests = class(TTestCase)
  private
    FFolder: string;
    FRegistry: TPspDbRegistry;
    FSession: TPspDbSession;
    procedure Run(const Sql: string);
    procedure Reopen;
    function Problem(const Sql: string): string;
    function IntProblem(const Column: string): string;
    function FloatProblem(const Column: string): string;
    procedure Fill;
  protected
    procedure SetUp; override;
    procedure TearDown; override;
  published
    procedure Names;
    procedure ParamNames;
    procedure DeclaredTypes;
    procedure IsoMoments;
    procedure ValuesKeepTheirType;
    procedure NullValues;
    procedure ColumnsWithoutDeclaredType;
    procedure RowsOneAfterTheOther;
    procedure ColumnNames;
    procedure ParametersByName;
    procedure RefusedStatements;
    procedure SqlErrorsComeWhenExecuting;
    procedure ExecuteAndRows;
    procedure ExtraStatements;
    procedure LastIdOfThePage;
    procedure LastIdOnAReusedConnection;
    procedure StatementsKeptBetweenPages;
    procedure Transactions;
    procedure OpenTransactionIsUndoneAtTheEnd;
    procedure ASecondConnectionInsideAPage;
    procedure UnknownDatabase;
    procedure TwoPagesOneFile;
    procedure LongStatementIsInterrupted;
    procedure Addresses;
    procedure PostgresNumbering;
    procedure PostgresServer;
    procedure MysqlMarking;
    procedure MysqlServers;
  end;

implementation

procedure TDbTests.SetUp;
begin
  FFolder := ExcludeTrailingPathDelimiter(GetTempDir()) + '/pspdb-' + IntToStr(GetProcessID());
  ForceDirectories(FFolder);
  if GetFileKind(FFolder + '/prova.sqlite', True) = fkFile then
    DeleteFile(FFolder + '/prova.sqlite');
  FRegistry := TPspDbRegistry.Create();
  FRegistry.Add('prova', FFolder + '/prova.sqlite');
  FSession := TPspDbSession.Create(FRegistry);
end;

procedure TDbTests.TearDown;
begin
  FSession.Finish();
  DeleteTree(FFolder);
end;

{ Come una pagina nuova: la sessione di prima finisce, ne comincia un'altra sulla stessa base. }
procedure TDbTests.Reopen;
begin
  FSession.Finish();
  FSession := TPspDbSession.Create(FRegistry);
end;

procedure TDbTests.Run(const Sql: string);
begin
  FSession.Main.Prepare('prova', Sql);
  FSession.Main.Execute();
end;

function TDbTests.Problem(const Sql: string): string;
begin
  Result := '';
  try
    FSession.Main.Prepare('prova', Sql);
  except
    on E: Exception do
      Result := E.Message;
  end;
end;

function TDbTests.IntProblem(const Column: string): string;
begin
  Result := '';
  try
    FSession.Main.FieldInt(Column);
  except
    on E: Exception do
      Result := E.Message;
  end;
end;

function TDbTests.FloatProblem(const Column: string): string;
begin
  Result := '';
  try
    FSession.Main.FieldFloat(Column);
  except
    on E: Exception do
      Result := E.Message;
  end;
end;

procedure TDbTests.Fill;
var
  Statement: TPspDbStatement;
begin
  Run('create table t (id integer primary key, testo text, intero integer, reale real, numerico numeric, '
    + 'booleano boolean, quando datetime, giorno date, senza, grande bigint, breve varchar(10), prezzo decimal(10,2))');
  Statement := FSession.Main;
  Statement.Prepare('prova', 'insert into t (testo, intero, reale, numerico, booleano, quando, giorno, senza, grande, breve, prezzo) '
    + 'values (:testo, :intero, :reale, :numerico, :booleano, :quando, :giorno, :senza, :grande, :breve, :prezzo)');
  Statement.Param('testo', PspText('Zoë <b>'));
  Statement.Param('intero', PspInteger(42));
  Statement.Param('reale', PspFloat(2.5));
  Statement.Param('numerico', PspFloat(1.75));
  Statement.Param('booleano', PspBoolean(True));
  Statement.Param('quando', PspText('2026-12-09 08:30:00'));
  Statement.Param('giorno', PspText('2026-12-09'));
  Statement.Param('senza', PspText('libero'));
  Statement.Param('grande', PspInteger(5000000000));
  Statement.Param('breve', PspText('12abc'));
  Statement.Param('prezzo', PspFloat(12.5));
  AssertEquals(1, Statement.Execute());
  Statement.Prepare('prova', 'insert into t (testo) values (:testo)');
  Statement.ParamNull('testo');
  AssertEquals(1, Statement.Execute());
end;

procedure TDbTests.Names;
var
  Registry: TPspDbRegistry;
  Path, Message: string;
begin
  AssertTrue(PspValidDbName('negozio_2'));
  AssertTrue(not PspValidDbName(''));
  AssertTrue(not PspValidDbName('con spazio'));
  AssertTrue(not PspValidDbName('a-b'));
  AssertTrue(not PspValidDbName('abcdefghijklmnopqrstuvwxyz0123456'));
  AssertTrue(PspDbIsUrl('postgres://utente@host/base'));
  AssertTrue(PspDbIsUrl('MySQL://utente@host/base'));
  AssertTrue(not PspDbIsUrl('/var/lib/psp/base.sqlite'));
  Registry := TPspDbRegistry.Create();
  Registry.Add('Negozio', '/un/file');
  AssertTrue('il nome non bada alle maiuscole', Registry.Find('NEGOZIO', Path));
  AssertEquals('/un/file', Path);
  AssertTrue(not Registry.Find('altro', Path));
  Message := '';
  try
    Registry.Add('negozio', '/un/altro');
  except
    on E: Exception do
      Message := E.Message;
  end;
  AssertEquals('base di dati definita due volte: negozio', Message);
  Message := '';
  try
    Registry.Add('remota', 'postgres://utente@host/base');
  except
    on E: Exception do
      Message := E.Message;
  end;
  { PostgreSQL c'è: l'indirizzo è accettato, se la libreria client è installata }
  AssertTrue(Message, (Message = '') or (Pos('libpq.so.5) non si carica', Message) >= 0));
  Message := '';
  try
    Registry.Add('altra', 'mysql://utente@host/base');
  except
    on E: Exception do
      Message := E.Message;
  end;
  { anche MySQL e MariaDB, se la loro libreria client è installata }
  AssertTrue(Message, (Message = '') or (Pos('libmariadb.so.3) non si carica', Message) >= 0));
  Message := '';
  try
    Registry.Add('storta', 'postgres://host/base');
  except
    on E: Exception do
      Message := E.Message;
  end;
  AssertEquals('indirizzo della base storta: manca utente@host', Message);
end;

{ Gli indirizzi postgres:// e mysql://, con le regole di src/pspdb.pas. }
procedure TDbTests.Addresses;
const
  Wrong: array[0..8] of string = ('postgres://host/base', 'postgres://utente@host', 'postgres://utente@host/',
    'postgres://utente@host:porta/base', 'postgres://utente@host:70000/base', 'postgres://utente@host/base?boh=1',
    'postgres://utente@host/base?tls=verify', 'postgres://utente@host/base?tls=require&ca=/file', 'postgres://@host/base');
  Reason: array[0..8] of string = ('manca utente@host', 'manca il nome della base', 'manca il nome della base',
    'porta non valida', 'porta non valida', 'opzione non riconosciuta "boh=1"', 'tls=verify vuole anche ca=/file',
    'ca= serve solo con tls=verify', 'atteso tipo://utente:parola@host:porta/base');
var
  Target: TDbTarget;
  Message: string;
  Index: Int;
begin
  Target := PspParseDbTarget('negozio', '/var/lib/psp/negozio.sqlite');
  AssertTrue(Target.Kind = dkSqlite);
  AssertEquals('/var/lib/psp/negozio.sqlite', Target.Database);
  Target := PspParseDbTarget('negozio', 'postgres://ada:se%40gr:eto@db.example.org:5433/negozio%20uno');
  AssertTrue(Target.Kind = dkPostgres);
  AssertEquals('ada', Target.User);
  AssertEquals('se@gr:eto', Target.Password);
  AssertEquals('db.example.org', Target.Host);
  AssertEquals(5433, Target.Port);
  AssertEquals('negozio uno', Target.Database);
  AssertTrue(Target.Tls = dtDefault);
  { l'ultima @ separa le credenziali }
  Target := PspParseDbTarget('negozio', 'PostgreSQL://ada:p@ss@host/base?socket=/run/postgresql');
  AssertEquals('p@ss', Target.Password);
  AssertEquals('host', Target.Host);
  AssertEquals(0, Target.Port);
  AssertEquals('/run/postgresql', Target.Socket);
  Target := PspParseDbTarget('negozio', 'postgres://ada:x@host/base?tls=verify&ca=/etc/ssl/ca.pem');
  AssertTrue(Target.Tls = dtVerify);
  AssertEquals('/etc/ssl/ca.pem', Target.CaFile);
  Target := PspParseDbTarget('negozio', 'postgres://ada:x@host/base?tls=require');
  AssertTrue(Target.Tls = dtRequire);
  Target := PspParseDbTarget('negozio', 'mariadb://ada:x@host/base');
  AssertTrue(Target.Kind = dkMysql);
  { senza parola nell'indirizzo: dall'ambiente, PSP_DB_<NOME>_PASSWORD (qui non c'è) }
  Target := PspParseDbTarget('senza_parola_di_prova', 'postgres://ada@host/base');
  AssertEquals('', Target.Password);
  for Index := 0 to 8 do
  begin
    Message := '';
    try
      PspParseDbTarget('negozio', Wrong[Index]);
    except
      on E: Exception do
        Message := E.Message;
    end;
    AssertTrue(Wrong[Index] + ': ' + Message, Pos(Reason[Index], Message) >= 0);
    AssertTrue(Message, StartsStr('indirizzo della base negozio: ', Message));
  end;
end;

{ I :nome diventano $1, $2…: lo stesso nome ha lo stesso numero, «::» resta un cambio di tipo. }
procedure TDbTests.PostgresNumbering;
var
  Names: TList<String>;
begin
  Names := TList<String>.Create();
  AssertEquals('select * from t where a = $1 and b = $2 or c = $1',
    PgNumbered('select * from t where a = :Primo and b = :secondo or c = :primo', Names));
  AssertEquals(2, Names.Count);
  AssertEquals('primo', Names[0]);
  AssertEquals('secondo', Names[1]);
  Names := TList<String>.Create();
  AssertEquals('select id::text, $1 from t', PgNumbered('select id::text, :x from t', Names));
  AssertEquals(1, Names.Count);
  Names := TList<String>.Create();
  AssertEquals('select 1', PgNumbered('select 1', Names));
  AssertEquals(0, Names.Count);
  AssertEquals('$1', PgNumbered(':solo', Names));
  AssertEquals('23505', PspDbSqlState('ERROR: duplicate key value violates unique constraint "t_nome_key" (stato SQL 23505)'));
  AssertEquals('', PspDbSqlState('database is locked'));
  AssertTrue(PspIsDuplicateKey('ERROR: duplicate key value violates unique constraint "t_nome_key" (stato SQL 23505)'));
end;

{ I :nome diventano «?»: ogni occorrenza il suo, con la posizione del nome a cui appartiene. }
procedure TDbTests.MysqlMarking;
var
  Names: TList<String>;
  Order: TList<Int>;
begin
  Names := TList<String>.Create();
  Order := TList<Int>.Create();
  AssertEquals('select * from t where a = ? and b = ? or c = ?',
    MysqlMarked('select * from t where a = :Primo and b = :secondo or c = :primo', Names, Order));
  AssertEquals(2, Names.Count);
  AssertEquals('primo', Names[0]);
  AssertEquals('secondo', Names[1]);
  AssertEquals(3, Order.Count);
  AssertEquals(0, Order[0]);
  AssertEquals(1, Order[1]);
  AssertEquals(0, Order[2]);
  Names := TList<String>.Create();
  Order := TList<Int>.Create();
  AssertEquals('select 1', MysqlMarked('select 1', Names, Order));
  AssertEquals(0, Order.Count);
  AssertEquals(1062, PspDbMysqlCode('Duplicate entry ''a'' for key ''nome'' (errore MySQL 1062)'));
  AssertEquals(0, PspDbMysqlCode('database is locked'));
end;

{ Con PSP_TEST_MYSQL e PSP_TEST_MYSQL8 (indirizzi come per --db; la base viene sporcata con la
  tabella psp_prova_blaise): le stesse cose contro MariaDB e MySQL veri, coi casi d'iniezione
  di TEngineTest.DbServers della versione per Free Pascal. Senza, il test non prova nulla. }
procedure TDbTests.MysqlServers;
const
  Variables: array[0..1] of string = ('PSP_TEST_MYSQL', 'PSP_TEST_MYSQL8');
  { apice, barra rovesciata prima dell'apice, virgolette, commento, più istruzioni, un byte
    che in certe codifiche «mangia» la barra: tutto deve restare un valore }
  Hostile = 'Zoë 日本 😀 x'', 1); drop table psp_prova_blaise; -- \'' " \';
  Greedy = 'a' + #92 + #39 + ' or 1=1 -- ' + #92;
var
  Address, Message, Name: string;
  Registry: TPspDbRegistry;
  Session: TPspDbSession;
  Statement: TPspDbStatement;
  Server, Index: Int;
begin
  for Server := 0 to 1 do
  begin
    Address := GetEnvironmentVariable(Variables[Server]);
    if Address = '' then
      Continue;
    Name := Variables[Server];
    Registry := TPspDbRegistry.Create();
    Registry.Add('my', Address);
    Session := TPspDbSession.Create(Registry);
    Session.Prepare('my', 'drop table if exists psp_prova_blaise');
    Session.Execute();
    Session.Prepare('my', 'create table psp_prova_blaise (id integer auto_increment primary key, nome varchar(190) not null unique, '
      + 'quanti integer, prezzo decimal(10,2), reale double, quando datetime(3)) default charset=utf8mb4');
    Session.Execute();
    Session.Prepare('my', 'insert into psp_prova_blaise (nome, quanti, prezzo, reale, quando) values (:nome, :quanti, :prezzo, :reale, :quando)');
    Session.ParamText('nome', Hostile);
    Session.ParamInteger('quanti', 42);
    Session.ParamFloat('prezzo', 166.7);
    Session.ParamFloat('reale', 0.1 + 0.2);
    Session.ParamText('quando', '2026-12-09 18:30:15.250');
    AssertEquals(Name, 1, Session.Execute());
    AssertEquals(Name, 1, Int(Session.LastId('my')));
    Session.Prepare('my', 'insert into psp_prova_blaise (nome, quanti) values (:nome, :quanti)');
    Session.ParamText('nome', Greedy);
    Session.ParamNull('quanti');
    AssertEquals(Name, 1, Session.Execute());
    { i valori ostili sono rimasti valori: due righe, la tabella c'è, e si ritrovano identici }
    Session.Prepare('my', 'select count(*) as n from psp_prova_blaise');
    AssertEquals(Name, '2', Session.Field('n'));
    Session.Prepare('my', 'select * from psp_prova_blaise where nome = :nome');
    Session.ParamText('nome', Hostile);
    AssertTrue(Name, not Session.EOF());
    AssertEquals(Name, Hostile, Session.Field('nome'));
    AssertEquals(Name, 42, Int(Session.FieldInt('quanti')));
    AssertEquals(Name, '166.7', Session.Field('prezzo'));
    AssertTrue(Name, Session.FieldFloat('reale') = 0.1 + 0.2);
    AssertEquals(Name, '9-12-26 18:30:15', Session.Field('quando'));
    AssertEquals(Name, 6, Session.FieldCount());
    Session.Next();
    AssertTrue(Name, Session.EOF());
    Session.Prepare('my', 'select id, quanti from psp_prova_blaise where nome = :nome');
    Session.ParamText('nome', Greedy);
    AssertEquals(Name, '2', Session.Field('id'));
    AssertTrue(Name, Session.FieldIsNull('quanti'));
    Session.Next();
    AssertTrue(Name + ': il valore non ha allargato la ricerca', Session.EOF());
    { un valore che prova a chiudere il testo non trova nulla, invece di trovare tutto }
    Session.Prepare('my', 'select count(*) as n from psp_prova_blaise where nome = :nome');
    Session.ParamText('nome', 'x'' or ''1''=''1');
    AssertEquals(Name, '0', Session.Field('n'));
    { un numero passato come testo ostile resta un testo confrontato con un numero }
    Session.Prepare('my', 'select count(*) as n from psp_prova_blaise where id = :id');
    Session.ParamText('id', '1 or 1=1');
    AssertEquals(Name, '1', Session.Field('n'));
    { una chiave doppia si riconosce dal numero dell'errore }
    Message := '';
    try
      Session.Prepare('my', 'insert into psp_prova_blaise (nome) values (:nome)');
      Session.ParamText('nome', Hostile);
      Session.Execute();
    except
      on E: Exception do
        Message := E.Message;
    end;
    AssertEquals(Name + ': ' + Message, 1062, PspDbMysqlCode(Message));
    { una connessione su cui un'istruzione è fallita non si tiene; una sana sì }
    Session.Finish();
    AssertEquals(Name, 0, Registry.IdleCount());
    Session := TPspDbSession.Create(Registry);
    Session.Prepare('my', 'select count(*) as n from psp_prova_blaise');
    AssertEquals(Name, '2', Session.Field('n'));
    { una transazione lasciata aperta si annulla quando la pagina finisce }
    Session.BeginTransaction('my');
    Session.Prepare('my', 'delete from psp_prova_blaise');
    AssertEquals(Name, 2, Session.Execute());
    Session.Finish();
    AssertEquals(Name, 1, Registry.IdleCount());
    Session := TPspDbSession.Create(Registry);
    Session.Prepare('my', 'select count(*) as n from psp_prova_blaise');
    AssertEquals(Name, '2', Session.Field('n'));
    { una scrittura mentre si scorrono le righe di una select sulla stessa connessione }
    Session.Prepare('my', 'select id from psp_prova_blaise order by id');
    Index := 0;
    while not Session.EOF() do
    begin
      Statement := Session.Query('my', 'update psp_prova_blaise set quanti = :quanti where id = :id');
      Statement.Param('quanti', PspInteger(5));
      Statement.Param('id', PspInteger(Session.FieldInt('id')));
      AssertEquals(Name, 1, Statement.Execute());
      Index := Index + 1;
      Session.Next();
    end;
    AssertEquals(Name, 2, Index);
    Session.Prepare('my', 'select sum(quanti) as somma from psp_prova_blaise');
    AssertEquals(Name, 10, Int(Session.FieldInt('somma')));
    Session.Prepare('my', 'drop table psp_prova_blaise');
    Session.Execute();
    Session.Finish();
  end;
  { un indirizzo che non risponde: l'errore non riporta la parola d'ordine }
  if GetEnvironmentVariable('PSP_TEST_MYSQL') = '' then
    Exit;
  Registry := TPspDbRegistry.Create();
  Registry.Add('spenta', 'mysql://ada:parola-molto-segreta@127.0.0.1:1/base');
  Session := TPspDbSession.Create(Registry);
  Message := '';
  try
    Session.Prepare('spenta', 'select 1 as uno');
  except
    on E: Exception do
      Message := E.Message;
  end;
  AssertTrue(Message, StartsStr('DB spenta: ', Message));
  AssertTrue(Message, Pos('parola-molto-segreta', Message) < 0);
  Session.Finish();
end;

{ Con PSP_TEST_PG (un indirizzo come per --db; la base viene sporcata con la tabella
  psp_prova_blaise): le stesse cose contro un server vero. Senza, il test non prova nulla: il
  confronto con la versione per Free Pascal è in server.snapshots.pas. }
procedure TDbTests.PostgresServer;
const
  Hostile = 'Zoë 日本 😀 x'', 1); drop table psp_prova_blaise; -- \'' " \';
var
  Address, Message: string;
  Registry: TPspDbRegistry;
  Session: TPspDbSession;
  Statement: TPspDbStatement;
  Index: Int;
begin
  Address := GetEnvironmentVariable('PSP_TEST_PG');
  if Address = '' then
    Exit;
  Registry := TPspDbRegistry.Create();
  Registry.Add('pg', Address);
  Session := TPspDbSession.Create(Registry);
  Session.Prepare('pg', 'drop table if exists psp_prova_blaise');
  Session.Execute();
  Session.Prepare('pg', 'create table psp_prova_blaise (id serial primary key, nome text not null unique, quanti integer, '
    + 'prezzo numeric(10,2), attivo boolean, quando timestamp)');
  Session.Execute();
  { senza un insert in questa connessione non c'è un identificativo }
  Message := '';
  try
    Session.LastId('pg');
  except
    on E: Exception do
      Message := E.Message;
  end;
  AssertEquals('DB.LastId: su pg nessun identificativo generato da un insert di questa pagina', Message);
  Session.Prepare('pg', 'insert into psp_prova_blaise (nome, quanti, prezzo, attivo, quando) '
    + 'values (:nome, :quanti, :prezzo, :attivo = 1, cast(:quando as timestamp))');
  Session.ParamText('nome', Hostile);
  Session.ParamInteger('quanti', 42);
  Session.ParamFloat('prezzo', 166.7);
  Session.ParamBoolean('attivo', True);
  Session.ParamText('quando', '2026-12-09 18:30:15.250');
  AssertEquals(1, Session.Execute());
  AssertEquals(1, Int(Session.LastId('pg')));
  { il valore ostile è rimasto un valore, e la tabella c'è ancora }
  Session.Prepare('pg', 'select * from psp_prova_blaise where nome = :nome');
  Session.ParamText('nome', Hostile);
  AssertTrue(not Session.EOF());
  AssertEquals(Hostile, Session.Field('nome'));
  AssertEquals(42, Int(Session.FieldInt('quanti')));
  AssertEquals('166.7', Session.Field('prezzo'));
  AssertEquals('True', Session.Field('attivo'));
  AssertEquals('9-12-26 18:30:15', Session.Field('quando'));
  AssertEquals(6, Session.FieldCount());
  Session.Next();
  AssertTrue(Session.EOF());
  { una chiave doppia si riconosce dallo stato SQL }
  Message := '';
  try
    Session.Prepare('pg', 'insert into psp_prova_blaise (nome) values (:nome)');
    Session.ParamText('nome', Hostile);
    Session.Execute();
  except
    on E: Exception do
      Message := E.Message;
  end;
  AssertEquals('23505', PspDbSqlState(Message));
  AssertTrue(Message, PspIsDuplicateKey(Message));
  { una connessione su cui un'istruzione è fallita non si tiene; una sana sì }
  Session.Finish();
  AssertEquals(0, Registry.IdleCount());
  Session := TPspDbSession.Create(Registry);
  Session.Prepare('pg', 'select count(*) as n from psp_prova_blaise');
  AssertEquals('1', Session.Field('n'));
  Session.Finish();
  AssertEquals(1, Registry.IdleCount());
  { la pagina dopo la riprende; se nel frattempo il server l'ha chiusa fallisce quella pagina
    sola, e le altre tenute da parte si buttano }
  Session := TPspDbSession.Create(Registry);
  Message := '';
  try
    Session.Prepare('pg', 'select pg_terminate_backend(pg_backend_pid()) as chiusa');
    Session.Field('chiusa');
  except
    on E: Exception do
      Message := E.Message;
  end;
  AssertTrue('la connessione è caduta', Message <> '');
  Session.Finish();
  AssertEquals(0, Registry.IdleCount());
  Session := TPspDbSession.Create(Registry);
  Session.Prepare('pg', 'select count(*) as n from psp_prova_blaise');
  AssertEquals('1', Session.Field('n'));
  { una transazione lasciata aperta si annulla quando la pagina finisce }
  Session.BeginTransaction('pg');
  Session.Prepare('pg', 'delete from psp_prova_blaise');
  AssertEquals(1, Session.Execute());
  Session.Finish();
  Session := TPspDbSession.Create(Registry);
  Session.Prepare('pg', 'select count(*) as n from psp_prova_blaise');
  AssertEquals('1', Session.Field('n'));
  { molte istruzioni aperte insieme sulla stessa connessione }
  for Index := 1 to 5 do
  begin
    Statement := Session.Query('pg', 'select cast(:n as integer) * 2 as doppio');
    Statement.Param('n', PspInteger(Index));
    AssertEquals(IntToStr(Index * 2), Statement.Field('doppio'));
  end;
  Session.Prepare('pg', 'drop table psp_prova_blaise');
  Session.Execute();
  Session.Finish();
  { un indirizzo che non risponde: l'errore non riporta la parola d'ordine }
  Registry := TPspDbRegistry.Create();
  Registry.Add('spenta', 'postgres://ada:parola-molto-segreta@127.0.0.1:1/base');
  Session := TPspDbSession.Create(Registry);
  Message := '';
  try
    Session.Prepare('spenta', 'select 1 as uno');
  except
    on E: Exception do
      Message := E.Message;
  end;
  AssertTrue(Message, StartsStr('DB spenta: ', Message));
  AssertTrue(Message, Pos('parola-molto-segreta', Message) < 0);
  Session.Finish();
end;

procedure TDbTests.ParamNames;
var
  Found: TList<String>;
begin
  Found := PspSqlParamNames('select a from t where b = :Uno and c in (:due_2, :uno) and d = "x:y" :: 3');
  AssertEquals(4, Found.Count);
  AssertEquals('uno', Found[0]);
  AssertEquals('due_2', Found[1]);
  AssertEquals('uno', Found[2]);
  AssertEquals('y', Found[3]);
  AssertEquals(0, PspSqlParamNames('select 1').Count);
end;

procedure TDbTests.DeclaredTypes;
var
  Known: Boolean;
begin
  AssertTrue(PspFieldKindOf('integer', Known) = fkInteger);
  AssertTrue(PspFieldKindOf('INT', Known) = fkInteger);
  AssertTrue(PspFieldKindOf('bigint', Known) = fkLargeInt);
  AssertTrue(PspFieldKindOf('smallint', Known) = fkInteger);
  AssertTrue(PspFieldKindOf('boolean', Known) = fkBoolean);
  AssertTrue(PspFieldKindOf('real', Known) = fkFloat);
  AssertTrue(PspFieldKindOf('double precision', Known) = fkFloat);
  AssertTrue(PspFieldKindOf('datetime', Known) = fkDateTime);
  AssertTrue(PspFieldKindOf('timestamp', Known) = fkDateTime);
  AssertTrue(PspFieldKindOf('date', Known) = fkDate);
  AssertTrue(PspFieldKindOf('time', Known) = fkTime);
  AssertTrue(PspFieldKindOf('varchar(20)', Known) = fkText);
  AssertTrue(PspFieldKindOf('text', Known) = fkText);
  AssertTrue('numeric senza decimali è un intero', PspFieldKindOf('numeric', Known) = fkLargeInt);
  AssertTrue(PspFieldKindOf('decimal(10,2)', Known) = fkFloat);
  AssertTrue(PspFieldKindOf('decimal(10)', Known) = fkLargeInt);
  AssertTrue(Known);
  PspFieldKindOf('', Known);
  AssertTrue('senza tipo: decide il valore', not Known);
  PspFieldKindOf('json', Known);
  AssertTrue(not Known);
end;

procedure TDbTests.IsoMoments;
var
  Moment: Float64;
begin
  AssertTrue(PspParseIsoMoment('2026-12-09', Moment));
  AssertEquals('46365', PspFloatText(Moment));
  AssertTrue(PspParseIsoMoment('2026-12-09 08:30:00', Moment));
  AssertEquals('46365.3541666667', PspFloatText(Moment));
  AssertTrue(PspParseIsoMoment('1899-12-30', Moment));
  AssertEquals('0', PspFloatText(Moment));
  AssertTrue(PspParseIsoMoment('2024-02-29T12:00', Moment));
  AssertEquals('45351.5', PspFloatText(Moment));
  AssertTrue(PspParseIsoMoment('06:00:00', Moment));
  AssertEquals('0.25', PspFloatText(Moment));
  AssertTrue(not PspParseIsoMoment('ieri', Moment));
  AssertTrue(not PspParseIsoMoment('2026-13-01', Moment));
  AssertTrue(not PspParseIsoMoment('2026-12-09 25:00', Moment));
end;

{ La riga 1 della pagina di misura: ogni colonna letta nei tre modi. }
procedure TDbTests.ValuesKeepTheirType;
var
  Row: TPspDbStatement;
begin
  Fill();
  Row := FSession.Main;
  Row.Prepare('prova', 'select * from t where id = 1');
  AssertTrue(not Row.EOF());
  AssertEquals('1', Row.Field('id'));
  AssertEquals('Zoë <b>', Row.Field('testo'));
  AssertTrue('un testo non è un intero', IntProblem('testo') <> '');
  AssertTrue('un testo non è un numero', FloatProblem('testo') <> '');
  AssertEquals('42', Row.Field('intero'));
  AssertEquals(Int64(42), Row.FieldInt('intero'));
  AssertEquals('42', PspFloatText(Row.FieldFloat('intero')));
  AssertEquals('2.5', Row.Field('reale'));
  AssertEquals('un reale si arrotonda al pari', Int64(2), Row.FieldInt('reale'));
  AssertEquals('2.5', PspFloatText(Row.FieldFloat('reale')));
  AssertEquals('numeric è letto come intero', '1', Row.Field('numerico'));
  AssertEquals('True', Row.Field('booleano'));
  AssertEquals(Int64(1), Row.FieldInt('booleano'));
  AssertTrue('un booleano non è un reale', FloatProblem('booleano') <> '');
  AssertEquals('9-12-26 08:30:00', Row.Field('quando'));
  AssertTrue('una data non è un intero', IntProblem('quando') <> '');
  AssertEquals('2026-12-09T08:30:00', Row.FieldMoment('quando', 'DB.FieldDateTime', False).ToString());
  AssertTrue('un istante: la colonna presa come ora universale', Row.FieldInstant('quando', 'DB.FieldInstant').ToUnixSeconds() = 1796805000);
  AssertEquals('9-12-26', Row.Field('giorno'));
  AssertEquals('2026-12-09', Row.FieldMoment('giorno', 'DB.FieldDate', False).Date.ToString());
  AssertEquals('libero', Row.Field('senza'));
  AssertEquals('5000000000', Row.Field('grande'));
  AssertEquals('un intero grande si tronca a 32 bit', Int64(705032704), Row.FieldInt('grande'));
  AssertEquals('5000000000', PspFloatText(Row.FieldFloat('grande')));
  AssertEquals('12abc', Row.Field('breve'));
  AssertTrue(IntProblem('breve') <> '');
  AssertEquals('12.5', Row.Field('prezzo'));
  AssertEquals(Int64(12), Row.FieldInt('prezzo'));
  AssertTrue(not Row.FieldIsNull('testo'));
end;

procedure TDbTests.NullValues;
var
  Row: TPspDbStatement;
begin
  Fill();
  Row := FSession.Main;
  Row.Prepare('prova', 'select * from t where id = 2');
  AssertTrue(Row.FieldIsNull('testo'));
  AssertEquals('', Row.Field('testo'));
  AssertTrue('un testo nullo non è un intero', IntProblem('testo') <> '');
  AssertTrue(FloatProblem('testo') <> '');
  AssertEquals('', Row.Field('intero'));
  AssertEquals(Int64(0), Row.FieldInt('intero'));
  AssertEquals('0', PspFloatText(Row.FieldFloat('reale')));
  AssertEquals('', Row.Field('booleano'));
  AssertEquals(Int64(0), Row.FieldInt('booleano'));
  AssertTrue(FloatProblem('booleano') <> '');
  AssertEquals('', Row.Field('quando'));
  AssertTrue(IntProblem('quando') <> '');
  AssertTrue(Row.FieldIsNull('quando'));
  AssertTrue(IntProblem('breve') <> '');
end;

procedure TDbTests.ColumnsWithoutDeclaredType;
var
  Row: TPspDbStatement;
begin
  Fill();
  Row := FSession.Main;
  Row.Prepare('prova', 'select count(*) as quanti, avg(intero) as media, max(testo) as massimo, 1.0/3 as terzo, 10/4 as intera, '
    + '2.0 as due, 1e20 as enorme, 0.1+0.2 as somma, :p as parametro from t');
  AssertEquals('2', Row.Field('quanti'));
  AssertEquals(Int64(2), Row.FieldInt('quanti'));
  AssertEquals('42', Row.Field('media'));
  AssertEquals('Zoë <b>', Row.Field('massimo'));
  AssertEquals('0.333333333333333', Row.Field('terzo'));
  AssertEquals(Int64(0), Row.FieldInt('terzo'));
  AssertEquals('2', Row.Field('intera'));
  AssertEquals('2', Row.Field('due'));
  AssertEquals('1E20', Row.Field('enorme'));
  AssertTrue('troppo grande per un intero', IntProblem('enorme') <> '');
  AssertEquals('0.3', Row.Field('somma'));
  AssertTrue('un parametro non dato vale NULL', Row.FieldIsNull('parametro'));
  AssertTrue(IntProblem('parametro') <> '');
end;

procedure TDbTests.RowsOneAfterTheOther;
var
  Row: TPspDbStatement;
  Seen: string;
begin
  Run('create table n (v integer)');
  Run('insert into n (v) values (1), (2), (3)');
  Row := FSession.Main;
  Row.Prepare('prova', 'select v from n order by v desc');
  Seen := '';
  while not Row.EOF() do
  begin
    Seen := Seen + Row.Field('v');
    Row.Next();
  end;
  AssertEquals('321', Seen);
  AssertEquals('dopo la fine resta l''ultima riga', '1', Row.Field('v'));
  Row.Next();
  AssertTrue(Row.EOF());
  Row.Prepare('prova', 'select v from n where v > 9');
  AssertTrue(Row.EOF());
  AssertEquals('senza righe un campo è vuoto', '', Row.Field('v'));
  AssertEquals(Int64(0), Row.FieldInt('v'));
end;

procedure TDbTests.ColumnNames;
var
  Row: TPspDbStatement;
  Message: string;
begin
  Fill();
  Row := FSession.Main;
  Row.Prepare('prova', 'select testo as Nome, intero as "Con Spazio" from t where id = 1');
  AssertEquals(2, Row.FieldCount());
  AssertEquals('Nome', Row.FieldName(1));
  AssertEquals('Con Spazio', Row.FieldName(2));
  AssertEquals('il nome di una colonna non bada alle maiuscole', 'Zoë <b>', Row.Field('NOME'));
  AssertEquals('42', Row.Field('con spazio'));
  Message := '';
  try
    Row.FieldName(0);
  except
    on E: Exception do
      Message := E.Message;
  end;
  AssertEquals('DB.FieldName: nessuna colonna con indice 0', Message);
  Message := '';
  try
    Row.Field('manca');
  except
    on E: Exception do
      Message := E.Message;
  end;
  AssertTrue(Pos('manca', Message) >= 0);
end;

procedure TDbTests.ParametersByName;
var
  Row: TPspDbStatement;
  Message: string;
begin
  Fill();
  Row := FSession.Main;
  Row.Prepare('prova', 'select id from t where id = :A or id = :a');
  Row.Param('a', PspInteger(2));
  AssertEquals('2', Row.Field('id'));
  Message := '';
  try
    Row.Param('a', PspInteger(1));
  except
    on E: Exception do
      Message := E.Message;
  end;
  AssertEquals('DB.Param: l''istruzione è già stata eseguita', Message);
  Row.Prepare('prova', 'select id from t where id = :a');
  Message := '';
  try
    Row.Param('b', PspInteger(1));
  except
    on E: Exception do
      Message := E.Message;
  end;
  AssertEquals('DB.Param: l''istruzione non ha un parametro :b', Message);
  AssertTrue('un parametro non dato vale NULL: nessuna riga', Row.EOF());
  Row.Prepare('prova', 'select :vero as vero, :falso as falso, :testo as testo, :vuoto as vuoto');
  Row.Param('vero', PspBoolean(True));
  Row.Param('falso', PspBoolean(False));
  Row.Param('testo', PspText('a''b"c'));
  Row.Param('vuoto', PspText(''));
  AssertEquals('un booleano si salva come 1', '1', Row.Field('vero'));
  AssertEquals('0', Row.Field('falso'));
  AssertEquals('un apice in un valore non è un problema', 'a''b"c', Row.Field('testo'));
  AssertEquals('', Row.Field('vuoto'));
  AssertTrue('un testo vuoto non è NULL', not Row.FieldIsNull('vuoto'));
end;

procedure TDbTests.RefusedStatements;
var
  Message: string;
begin
  AssertEquals('DB: l''istruzione contiene un apice: i valori vanno passati con :nome e DB.Param',
    Problem('select * from t where testo = ''x'''));
  AssertEquals('DB: istruzione vuota', Problem('   '));
  Message := '';
  try
    FSession.Main.Execute();
  except
    on E: Exception do
      Message := E.Message;
  end;
  AssertEquals('DB: nessuna istruzione preparata (manca DB.Prepare)', Message);
end;

procedure TDbTests.SqlErrorsComeWhenExecuting;
var
  Message: string;
begin
  AssertEquals('preparare un''istruzione sbagliata non dà errore', '', Problem('select sbagliata da'));
  Message := '';
  try
    FSession.Main.EOF();
  except
    on E: Exception do
      Message := E.Message;
  end;
  AssertTrue('l''errore arriva leggendo: ' + Message, Pos('sbagliata', Message) >= 0);
  AssertEquals('', Problem('insert into manca (a) values (:a)'));
  Message := '';
  try
    FSession.Main.Param('a', PspInteger(1));
    FSession.Main.Execute();
  except
    on E: Exception do
      Message := E.Message;
  end;
  AssertTrue('o eseguendo: ' + Message, Pos('manca', Message) >= 0);
  Message := '';
  try
    FSession.Main.Execute();
  except
    on E: Exception do
      Message := E.Message;
  end;
  AssertEquals('dopo un errore l''istruzione è chiusa', 'DB: nessuna istruzione preparata (manca DB.Prepare)', Message);
end;

procedure TDbTests.ExecuteAndRows;
var
  Row: TPspDbStatement;
  Message: string;
begin
  Run('create table n (v integer)');
  Row := FSession.Main;
  Row.Prepare('prova', 'insert into n (v) values (1), (2), (3)');
  AssertEquals(3, Row.Execute());
  Row.Prepare('prova', 'update n set v = v + 10 where v > :da');
  Row.Param('da', PspInteger(1));
  AssertEquals(2, Row.Execute());
  Row.Prepare('prova', 'update n set v = 0');
  Message := '';
  try
    Row.EOF();
  except
    on E: Exception do
      Message := E.Message;
  end;
  AssertTrue('un update non ha righe da scorrere', Pos('non restituisce righe', Message) >= 0);
  Row.Prepare('prova', 'select sum(v) as somma from n');
  AssertEquals('ma è stato eseguito', '0', Row.Field('somma'));
  Row.Prepare('prova', 'select 1 as uno; select 2 as due');
  AssertEquals('di due istruzioni vale la prima', '1', Row.Field('uno'));
end;

procedure TDbTests.ExtraStatements;
var
  Outer, Inner: TPspDbStatement;
  Kept: TList<TPspDbStatement>;
  Seen, Message: string;
  Index: Int;
begin
  Run('create table c (id integer primary key, nome text)');
  Run('create table p (id integer primary key, c_id integer)');
  Run('insert into c (nome) values (:a), (:b)');
  Run('insert into p (c_id) values (1), (1), (2)');
  Outer := FSession.Main;
  Outer.Prepare('prova', 'select id from c order by id');
  Seen := '';
  while not Outer.EOF() do
  begin
    Inner := FSession.Query('prova', 'select count(*) as n from p where c_id = :c');
    Inner.Param('c', PspInteger(Outer.FieldInt('id')));
    Seen := Seen + Outer.Field('id') + ':' + Inner.Field('n') + ' ';
    Inner.Close();
    Outer.Next();
  end;
  AssertEquals('1:2 2:1 ', Seen);
  Kept := TList<TPspDbStatement>.Create();
  for Index := 1 to PspMaxOpenStatements do
    Kept.Add(FSession.Query('prova', 'select 1 as uno'));
  Message := '';
  try
    FSession.Query('prova', 'select 1 as uno');
  except
    on E: Exception do
      Message := E.Message;
  end;
  AssertEquals('DB.Query: troppe istruzioni aperte insieme (al più 32): chiudi con Close quelle finite', Message);
  Kept[5].Close();
  AssertEquals('un posto chiuso si riusa', '7', FSession.Query('prova', 'select 7 as sette').Field('sette'));
end;

procedure TDbTests.LastIdOfThePage;
begin
  Run('create table c (id integer primary key, nome text)');
  AssertEquals('prima di un insert', Int64(0), FSession.LastId('prova'));
  Run('insert into c (nome) values (:a)');
  Run('insert into c (nome) values (:a)');
  AssertEquals(Int64(2), FSession.LastId('PROVA'));
  Reopen();
  AssertEquals('vale per gli insert della stessa pagina', Int64(0), FSession.LastId('prova'));
end;

{ Sui server la connessione di una pagina passa alla successiva: l'identificativo dell'insert di
  prima non è di questa pagina. }
procedure TDbTests.LastIdOnAReusedConnection;
const
  Variables: array[0..2] of string = ('PSP_TEST_PG', 'PSP_TEST_MYSQL', 'PSP_TEST_MYSQL8');
var
  Address, Message, Columns: string;
  Registry: TPspDbRegistry;
  Session: TPspDbSession;
  Server: Int;
begin
  for Server := 0 to 2 do
  begin
    Address := GetEnvironmentVariable(Variables[Server]);
    if Address <> '' then
    begin
      Columns := '(id integer auto_increment primary key, nome text)';
      if Server = 0 then
        Columns := '(id serial primary key, nome text)';
      Registry := TPspDbRegistry.Create();
      Registry.Add('base', Address);
      Session := TPspDbSession.Create(Registry);
      Session.Prepare('base', 'drop table if exists psp_prova_lastid');
      Session.Execute();
      Session.Prepare('base', 'create table psp_prova_lastid ' + Columns);
      Session.Execute();
      Session.Prepare('base', 'insert into psp_prova_lastid (nome) values (:nome)');
      Session.ParamText('nome', 'uno');
      Session.Execute();
      AssertEquals(Variables[Server] + ': dopo il primo insert', Int64(1), Session.LastId('base'));
      Session.Finish();
      AssertEquals(Variables[Server] + ': la connessione è tenuta da parte', 1, Registry.IdleCount());
      { un'altra pagina, la stessa connessione: prima di un suo insert non c'è un identificativo }
      Session := TPspDbSession.Create(Registry);
      Session.Prepare('base', 'select count(*) from psp_prova_lastid');
      AssertFalse(Session.EOF());
      AssertEquals(Variables[Server] + ': la connessione è stata ripresa', 0, Registry.IdleCount());
      Message := '';
      try
        Message := IntToStr(Session.LastId('base'));
      except
        on E: Exception do
          Message := E.Message;
      end;
      if Server = 0 then
        AssertEquals('DB.LastId: su base nessun identificativo generato da un insert di questa pagina', Message)
      else
        AssertEquals(Variables[Server] + ': prima di un insert di questa pagina', '0', Message);
      Session.Prepare('base', 'insert into psp_prova_lastid (nome) values (:nome)');
      Session.ParamText('nome', 'due');
      Session.Execute();
      AssertEquals(Variables[Server] + ': dopo un insert di questa pagina', Int64(2), Session.LastId('base'));
      Session.Prepare('base', 'drop table psp_prova_lastid');
      Session.Execute();
      Session.Finish();
    end;
  end;
end;

{ Un'istruzione preparata da una pagina resta alla connessione, e la pagina dopo la ritrova. }
procedure TDbTests.StatementsKeptBetweenPages;
var
  Kept: Int;
begin
  Run('create table k (id integer primary key, nome text)');
  Run('insert into k (nome) values (:a)');
  FSession.Prepare('prova', 'select nome from k where id = :id');
  FSession.ParamInteger('id', 1);
  AssertFalse(FSession.EOF());
  Reopen();
  { la stessa connessione, con le istruzioni della pagina di prima }
  Kept := FSession.Connection('prova').KeptStatements();
  AssertTrue(Kept >= 2);
  FSession.Prepare('prova', 'select nome from k where id = :id');
  AssertEquals(Kept - 1, FSession.Connection('prova').KeptStatements());
  { il valore legato dalla pagina di prima non c'è più: senza parametro, nessuna riga }
  AssertTrue(FSession.EOF());
  { con 0 non si tiene nulla }
  FSession.Finish();
  FRegistry.Pool.DropIdle('prova');
  FRegistry.StatementCache := 0;
  FSession := TPspDbSession.Create(FRegistry);
  Run('insert into k (nome) values (:a)');
  Reopen();
  AssertEquals(0, FSession.Connection('prova').KeptStatements());
end;

procedure TDbTests.Transactions;
var
  Message: string;
begin
  Run('create table n (v integer)');
  FSession.BeginTransaction('prova');
  Message := '';
  try
    FSession.BeginTransaction('prova');
  except
    on E: Exception do
      Message := E.Message;
  end;
  AssertEquals('DB.BeginTransaction: transazione già aperta su prova', Message);
  Run('insert into n (v) values (1)');
  Run('insert into n (v) values (2)');
  FSession.Rollback('prova');
  FSession.Main.Prepare('prova', 'select count(*) as n from n');
  AssertEquals('annullata: nulla resta', '0', FSession.Main.Field('n'));
  FSession.BeginTransaction('prova');
  Run('insert into n (v) values (1)');
  FSession.Commit('prova');
  FSession.Main.Prepare('prova', 'select count(*) as n from n');
  AssertEquals('confermata', '1', FSession.Main.Field('n'));
  Message := '';
  try
    FSession.Commit('prova');
  except
    on E: Exception do
      Message := E.Message;
  end;
  AssertEquals('DB.Commit: nessuna transazione aperta su prova', Message);
  Message := '';
  try
    FSession.Rollback('prova');
  except
    on E: Exception do
      Message := E.Message;
  end;
  AssertEquals('DB.Rollback: nessuna transazione aperta su prova', Message);
end;

procedure TDbTests.OpenTransactionIsUndoneAtTheEnd;
begin
  Run('create table n (v integer)');
  Run('insert into n (v) values (1)');
  FSession.BeginTransaction('prova');
  Run('insert into n (v) values (2)');
  Reopen();
  FSession.Main.Prepare('prova', 'select count(*) as n from n');
  AssertEquals('resta solo ciò che era fuori dalla transazione', '1', FSession.Main.Field('n'));
end;

{ Una seconda connessione alla stessa base dentro la stessa pagina (Suspend, Resume): la transazione
  aperta resta da parte, e quella nuova si conferma o si annulla da sola. È ciò che serve a
  [Transactional('requires-new')]. }
procedure TDbTests.ASecondConnectionInsideAPage;
const
  Variables: array[0..2] of string = ('PSP_TEST_PG', 'PSP_TEST_MYSQL', 'PSP_TEST_MYSQL8');
var
  Address, Message: string;
  Registry: TPspDbRegistry;
  Session: TPspDbSession;
  Held: TPspDbSuspended;
  Server: Int;
begin
  Run('create table n (v integer)');
  Message := '';
  try
    FSession.Suspend('prova');
  except
    on E: Exception do
      Message := E.Message;
  end;
  AssertEquals('DB.Suspend: nessuna transazione aperta su prova', Message);
  { SQLite: finché la transazione di fuori non ha toccato la base, quella nuova scrive e conferma;
    annullare quella di fuori non la tocca }
  FSession.BeginTransaction('prova');
  FSession.MarkRollbackOnly('prova');
  Held := FSession.Suspend('prova');
  AssertFalse(FSession.InTransaction('prova'));
  FSession.BeginTransaction('prova');
  AssertFalse('il segno è della transazione messa da parte', FSession.RollbackOnly('prova'));
  Run('insert into n (v) values (1)');
  FSession.Commit('prova');
  FSession.Resume(Held);
  AssertTrue(FSession.InTransaction('prova'));
  AssertTrue('e torna con lei', FSession.RollbackOnly('prova'));
  FSession.Rollback('prova');
  FSession.Main.Prepare('prova', 'select count(*) as n from n');
  AssertEquals('quella nuova è rimasta', '1', FSession.Main.Field('n'));
  { se quella di fuori ha già scritto, il file è suo fino alla fine: quella nuova aspetta (due
    secondi) ed è rifiutata; ripresa, quella di fuori va avanti }
  FSession.BeginTransaction('prova');
  Run('insert into n (v) values (2)');
  Held := FSession.Suspend('prova');
  Message := '';
  try
    Run('insert into n (v) values (3)');
  except
    on E: Exception do
      Message := E.Message;
  end;
  AssertTrue('una scrittura mentre un altro scrive: ' + Message, Message <> '');
  FSession.Resume(Held);
  FSession.Commit('prova');
  FSession.Main.Prepare('prova', 'select count(*) as n from n');
  AssertEquals('quella di fuori ha confermato', '2', FSession.Main.Field('n'));
  { messa da parte e mai ripresa (la pagina cade): a fine pagina si annulla anche lei }
  FSession.BeginTransaction('prova');
  Run('insert into n (v) values (4)');
  Held := FSession.Suspend('prova');
  Reopen();
  FSession.Main.Prepare('prova', 'select count(*) as n from n');
  AssertEquals('2', FSession.Main.Field('n'));
  AssertFalse(FSession.InTransaction('prova'));
  { sui server le due transazioni scrivono tutte e due: resta solo ciò che è stato confermato }
  for Server := 0 to 2 do
  begin
    Address := GetEnvironmentVariable(Variables[Server]);
    if Address <> '' then
    begin
      Registry := TPspDbRegistry.Create();
      Registry.Add('base', Address);
      Session := TPspDbSession.Create(Registry);
      Session.Prepare('base', 'drop table if exists psp_prova_seconda');
      Session.Execute();
      Session.Prepare('base', 'create table psp_prova_seconda (v integer)');
      Session.Execute();
      Session.BeginTransaction('base');
      Session.Prepare('base', 'insert into psp_prova_seconda (v) values (1)');
      Session.Execute();
      Held := Session.Suspend('base');
      Session.BeginTransaction('base');
      Session.Prepare('base', 'insert into psp_prova_seconda (v) values (2)');
      Session.Execute();
      Session.Commit('base');
      AssertEquals(Variables[Server] + ': due connessioni in uso', 0, Registry.IdleCount());
      Session.Resume(Held);
      AssertEquals(Variables[Server] + ': la seconda è tornata al deposito', 1, Registry.IdleCount());
      Session.Rollback('base');
      Session.Prepare('base', 'select sum(v) as somma from psp_prova_seconda');
      AssertEquals(Variables[Server] + ': resta la riga della seconda', '2', Session.Field('somma'));
      Session.Prepare('base', 'drop table psp_prova_seconda');
      Session.Execute();
      Session.Finish();
    end;
  end;
end;

procedure TDbTests.UnknownDatabase;
var
  Message: string;
begin
  Message := '';
  try
    FSession.Main.Prepare('altra', 'select 1');
  except
    on E: Exception do
      Message := E.Message;
  end;
  AssertEquals('DB: base di dati non definita nella configurazione del server: altra', Message);
end;

procedure TDbTests.TwoPagesOneFile;
var
  Other: TPspDbSession;
begin
  Run('create table n (v integer)');
  Other := TPspDbSession.Create(FRegistry);
  Other.Main.Prepare('prova', 'insert into n (v) values (:v)');
  Other.Main.Param('v', PspInteger(5));
  AssertEquals(1, Other.Main.Execute());
  FSession.Main.Prepare('prova', 'select v from n');
  AssertEquals('ciò che scrive una pagina lo vede l''altra', '5', FSession.Main.Field('v'));
  Other.Finish();
end;

procedure TDbTests.LongStatementIsInterrupted;
var
  Message: string;
begin
  FRegistry.StatementTimeoutMs := 100;
  Reopen();
  FSession.Main.Prepare('prova', 'with recursive conta(n) as (select 1 union all select n + 1 from conta) select count(*) as quanti from conta');
  Message := '';
  try
    FSession.Main.EOF();
  except
    on E: Exception do
      Message := E.Message;
  end;
  AssertTrue('interrotta: ' + Message, Pos('interrupt', Message) >= 0);
end;

initialization
  RegisterTest(TDbTests);

end.
