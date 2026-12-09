{ I dati sopra SQLite, su un file in una cartella temporanea: parametri e colonne coi loro tipi,
  NULL, errori, istruzioni di DB.Query, transazioni, ciò che resta a fine pagina. I casi vengono
  da ciò che fa la versione per Free Pascal (misurato: doc/HISTORY.md). }
unit Db.Tests;

interface

uses
  blaise.testing, SysUtils, StrUtils, Generics.Collections, IO.Files, pspscript, pspdb;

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
    procedure Transactions;
    procedure OpenTransactionIsUndoneAtTheEnd;
    procedure UnknownDatabase;
    procedure TwoPagesOneFile;
    procedure LongStatementIsInterrupted;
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
  AssertTrue('un server di basi di dati non c''è ancora', Pos('non ci sono ancora', Message) >= 0);
  AssertEquals(1, Registry.Count());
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
  AssertEquals('46365.3541666667', PspFloatText(Row.FieldFloat('quando')));
  AssertEquals('9-12-26', Row.Field('giorno'));
  AssertEquals('46365', PspFloatText(Row.FieldFloat('giorno')));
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
  AssertEquals('0', PspFloatText(Row.FieldFloat('quando')));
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
