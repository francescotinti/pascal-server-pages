{ Le migrazioni come le vede il motore, sopra la libreria migrationsdb (che ha i suoi test: il
  taglio dell'SQL, i nomi dei file): una base SQLite vera in una cartella temporanea che cresce
  un file alla volta, i messaggi in italiano, i passi compilati, i file .psp. Con PSP_TEST_PG,
  PSP_TEST_MYSQL e PSP_TEST_MYSQL8 le stesse due migrazioni contro i server veri. }
unit Migrate.Tests;

interface

uses
  blaise.testing, SysUtils, StrUtils, Streams, Generics.Collections, IO.Files, basedb.target, basedb.connection, pspdb,
  pspengine, pspbean, migrationsdb.migrator, pspmigrate, pspauth, pspsession, pspsessiondb;

type
  { Un passo compilato di prova: aggiunge una riga, oppure fallisce dopo averla aggiunta, oppure
    chiude la transazione che non è sua. }
  TPassoDiProva = class(TPspMigrationStep)
  public
    Nome: string;
    Fallisce, Conferma: Boolean;
    procedure Run(Connection: TDbConnection); override;
  end;

  { Chi esegue i file .psp nei test: il motore delle pagine, come nel server. }
  TMotoreDiProva = class(TPspMigrationRunner)
  public
    Engine: TPspEngine;
    procedure RunFile(const FileName: string; Connection: TDbConnection); override;
  end;

  TMigrateTests = class(TTestCase)
  private
    FFolder, FBase: string;
    procedure WriteSql(const Name, Text: string);
    function Count(const Sql: string): Int;
    function ApplyAll(Log: TList<String>): Int;
    function Failure: string;
    function PageFailure: string;
    function Runner: TMotoreDiProva;
    function States: string;
    procedure OnServer(const Address, Driver: string);
  protected
    procedure SetUp; override;
    procedure TearDown; override;
  published
    procedure AppliedOnceInOrder;
    procedure AFailedFileLeavesNothing;
    procedure ChangedAndOutOfOrderAreRefused;
    procedure ConditionSkipsButRecords;
    procedure StatusDoesNotTouchTheBase;
    procedure BadFolders;
    procedure CompiledSteps;
    procedure PagesAsMigrations;
    procedure Servers;
  end;

implementation

procedure TPassoDiProva.Run(Connection: TDbConnection);
var
  Statement: TDbStatement;
begin
  Statement := Connection.Prepare('insert into cose (nome) values (:nome)');
  Statement.BindText('nome', UpperCase(Nome));
  Statement.Execute();
  if Conferma then
    Connection.Commit();
  if Fallisce then
    raise Exception.Create('il passo non ce la fa');
end;

procedure TMotoreDiProva.RunFile(const FileName: string; Connection: TDbConnection);
begin
  Engine.RenderMigration(FileName, Connection);
end;

function TMigrateTests.Runner: TMotoreDiProva;
begin
  ForceDirectories(FFolder + '/radice');
  Result := TMotoreDiProva.Create();
  Result.Engine := TPspEngine.Create(FFolder + '/radice');
  Result.Engine.Databases.Add('prova', FBase);
end;

function TMigrateTests.PageFailure: string;
var
  Migrator: TPspMigrator;
begin
  Result := '';
  Migrator := TPspMigrator.Create('prova', FBase, FFolder + '/sql');
  Migrator.ScriptRunner := Runner();
  try
    Migrator.Apply(TList<String>.Create());
  except
    on E: Exception do
      Result := E.Message;
  end;
  Migrator.Close();
end;

procedure TMigrateTests.SetUp;
begin
  PspClearMigrationSteps();
  FFolder := ExcludeTrailingPathDelimiter(GetTempDir()) + '/pspmigrate-' + IntToStr(GetProcessID());
  ForceDirectories(FFolder + '/sql');
  FBase := FFolder + '/prova.sqlite';
end;

procedure TMigrateTests.TearDown;
begin
  PspClearMigrationSteps();
  DeleteTree(FFolder);
end;

procedure TMigrateTests.WriteSql(const Name, Text: string);
var
  Output: TFileOutputStream;
begin
  Output := TFileOutputStream.Create(FFolder + '/sql/' + Name);
  try
    Output.Write(Pointer(Text), Length(Text));
  finally
    Output.Close();
  end;
end;

function TMigrateTests.Count(const Sql: string): Int;
var
  Connection: TDbConnection;
  Statement: TDbStatement;
begin
  Connection := TDbConnection.Create('prova', PspParseDbTarget('prova', FBase), 0, 2000);
  Statement := Connection.Prepare(Sql);
  Result := -1;
  if Statement.Next() then
    Result := Int(Statement.AsInteger(0));
  Statement.Close();
  Connection.Close();
end;

function TMigrateTests.ApplyAll(Log: TList<String>): Int;
var
  Migrator: TPspMigrator;
begin
  Migrator := TPspMigrator.Create('prova', FBase, FFolder + '/sql');
  try
    Result := Migrator.Apply(Log);
  finally
    Migrator.Close();
  end;
end;

function TMigrateTests.Failure: string;
begin
  Result := '';
  try
    ApplyAll(TList<String>.Create());
  except
    on E: Exception do
      Result := E.Message;
  end;
end;

function TMigrateTests.States: string;
var
  Migrator: TPspMigrator;
  Plan: TList<TMigration>;
  Index: Int;
begin
  Result := '';
  Migrator := TPspMigrator.Create('prova', FBase, FFolder + '/sql');
  Plan := Migrator.Plan(False);
  Migrator.Close();
  for Index := 0 to Plan.Count - 1 do
    Result := Result + Plan[Index].Name + '=' + PspMigrationStateText(Plan[Index].State) + ';';
end;

procedure TMigrateTests.AppliedOnceInOrder;
var
  Log: TList<String>;
begin
  { 10 viene dopo 2: conta il numero, non il nome }
  WriteSql('10_riga.sql', 'insert into cose (nome) values (''dieci; con un punto e virgola'');' + #10);
  WriteSql('2_tabella.sql', '-- la prima tabella' + #10 + 'create table cose (id integer primary key, nome text not null);' + #10
    + 'insert into cose (nome) values (''due'');' + #10);
  WriteSql('LEGGIMI.txt', 'non è una migrazione');
  Log := TList<String>.Create();
  AssertEquals(2, ApplyAll(Log));
  AssertEquals('prova: 2_tabella.sql applicata', Log[0]);
  AssertEquals('prova: 10_riga.sql applicata', Log[1]);
  AssertEquals(2, Count('select count(*) from cose'));
  AssertEquals(2, Count('select count(*) from psp_migrations'));
  AssertEquals(1, Count('select count(*) from psp_migrations where version = 10 and name = ''10_riga.sql'' and length(checksum) = 64 and applied_at like ''20%'''));
  { la seconda volta non c'è nulla da fare }
  Log := TList<String>.Create();
  AssertEquals(0, ApplyAll(Log));
  AssertEquals(0, Log.Count);
  AssertEquals(2, Count('select count(*) from cose'));
  { un file nuovo in coda: solo quello }
  WriteSql('11_colonna.sql', 'alter table cose add column peso integer not null default 0;');
  AssertEquals(1, ApplyAll(Log));
  AssertEquals(0, Count('select sum(peso) from cose'));
  AssertEquals('2_tabella.sql=applicata;10_riga.sql=applicata;11_colonna.sql=applicata;', States());
end;

procedure TMigrateTests.AFailedFileLeavesNothing;
begin
  WriteSql('1_tabella.sql', 'create table cose (id integer primary key, nome text not null);');
  WriteSql('2_rotta.sql', 'create table altre (id integer primary key);' + #10 + 'insert into cose (nome) values (''resta?'');' + #10
    + #10 + 'insert into non_esiste (x) values (1);' + #10 + 'create table mai (id integer);');
  AssertEquals('migrazione 2_rotta.sql (base prova), riga 4: no such table: non_esiste (di questa migrazione non è rimasto nulla)', Failure());
  { la prima è rimasta, della seconda nulla: né la tabella, né la riga, né il segno }
  AssertEquals(0, Count('select count(*) from cose'));
  AssertEquals(0, Count('select count(*) from sqlite_master where name in (''altre'', ''mai'')'));
  AssertEquals(1, Count('select count(*) from psp_migrations'));
  AssertEquals('1_tabella.sql=applicata;2_rotta.sql=da applicare;', States());
  { corretto il file, riparte da lì }
  WriteSql('2_rotta.sql', 'create table altre (id integer primary key);');
  AssertEquals('', Failure());
  AssertEquals(1, Count('select count(*) from sqlite_master where name = ''altre'''));
end;

procedure TMigrateTests.ChangedAndOutOfOrderAreRefused;
begin
  WriteSql('1_tabella.sql', 'create table cose (id integer primary key);');
  WriteSql('5_altra.sql', 'create table altre (id integer primary key);');
  AssertEquals('', Failure());
  { fine riga diversi non cambiano l'impronta }
  WriteSql('5_altra.sql', 'create table altre (id integer primary key);');
  WriteSql('1_tabella.sql', 'create table cose (id integer primary key, nome text);');
  AssertEquals('la migrazione 1_tabella.sql è già applicata alla base prova ma il file è cambiato: una migrazione applicata non si tocca, '
    + 'se ne aggiunge una nuova', Failure());
  AssertEquals('1_tabella.sql=applicata, ma il file è cambiato;5_altra.sql=applicata;', States());
  WriteSql('1_tabella.sql', 'create table cose (id integer primary key);');
  WriteSql('3_in_mezzo.sql', 'create table mezzo (id integer primary key);');
  AssertEquals('la migrazione 3_in_mezzo.sql ha un numero più basso di una già applicata alla base prova: le migrazioni nuove vanno in coda',
    Failure());
  AssertEquals(0, Count('select count(*) from sqlite_master where name = ''mezzo'''));
  { un file applicato e poi tolto si vede nello stato, e non ferma }
  DeleteFile(FFolder + '/sql/3_in_mezzo.sql');
  DeleteFile(FFolder + '/sql/5_altra.sql');
  AssertEquals('', Failure());
  AssertEquals('1_tabella.sql=applicata;5_altra.sql=applicata, il file non c''è più;', States());
end;

procedure TMigrateTests.ConditionSkipsButRecords;
var
  Log: TList<String>;
begin
  WriteSql('1_tabella.sql', 'create table cose (id integer primary key, peso integer);');
  { la colonna c'è già: il file non si esegue (fallirebbe), ma risulta applicato }
  WriteSql('2_peso.sql', '-- run-if-zero: select count(*) from pragma_table_info(''cose'') where name = ''peso''' + #10
    + 'alter table cose add column peso integer;');
  { questa manca: si esegue }
  WriteSql('3_nome.sql', '-- run-if-zero: select count(*) from pragma_table_info(''cose'') where name = ''nome''' + #10
    + 'alter table cose add column nome text;');
  Log := TList<String>.Create();
  AssertEquals(3, ApplyAll(Log));
  AssertEquals('prova: 2_peso.sql registrata senza eseguirla (run-if-zero: non serve)', Log[1]);
  AssertEquals('prova: 3_nome.sql applicata', Log[2]);
  AssertEquals(3, Count('select count(*) from pragma_table_info(''cose'')'));
  AssertEquals(3, Count('select count(*) from psp_migrations'));
  { una domanda sbagliata è un errore del file }
  WriteSql('4_rotta.sql', '-- run-if-zero: select count(*) from non_esiste' + #10 + 'select 1;');
  AssertEquals('migrazione 4_rotta.sql (base prova), run-if-zero:: no such table: non_esiste (di questa migrazione non è rimasto nulla)', Failure());
end;

procedure TMigrateTests.StatusDoesNotTouchTheBase;
begin
  WriteSql('1_tabella.sql', 'create table cose (id integer primary key);');
  AssertEquals('1_tabella.sql=da applicare;', States());
  AssertEquals(0, Count('select count(*) from sqlite_master'));
end;

procedure TMigrateTests.BadFolders;
begin
  WriteSql('1_tabella.sql', 'create table cose (id integer primary key);');
  WriteSql('01_doppia.sql', 'create table altre (id integer primary key);');
  AssertEquals('migrazioni di prova: due file col numero 1: 01_doppia.sql e 1_tabella.sql', Failure());
  DeleteFile(FFolder + '/sql/01_doppia.sql');
  WriteSql('tabelle.sql', 'select 1;');
  AssertEquals('migrazioni di prova: tabelle.sql: il nome di una migrazione comincia col suo numero (001_descrizione.sql)', Failure());
  AssertEquals(0, Count('select count(*) from sqlite_master'));
end;

{ I passi compilati stanno nella numerazione dei file: uno in mezzo a due file, uno che fallisce. }
procedure TMigrateTests.CompiledSteps;
var
  Buono, Rotto, Chiude: TPassoDiProva;
  Log: TList<String>;
  Message: string;
begin
  WriteSql('1_tabella.sql', 'create table cose (id integer primary key, nome text not null);');
  WriteSql('3_riga.sql', 'insert into cose (nome) values (''dopo il passo'');');
  Buono := TPassoDiProva.Create();
  Buono.Nome := 'dal codice';
  PspAddMigrationStep('Prova', 2, '002 maiuscole', Buono);
  { un passo di un'altra base non c'entra }
  PspAddMigrationStep('altra', 2, 'di un altra base', TPassoDiProva.Create());
  Log := TList<String>.Create();
  AssertEquals(3, ApplyAll(Log));
  AssertEquals('prova: 002 maiuscole applicata', Log[1]);
  AssertEquals(1, Count('select count(*) from cose where id = 1 and nome = ''DAL CODICE'''));
  AssertEquals(1, Count('select count(*) from psp_migrations where version = 2 and name = ''002 maiuscole'' and checksum = ''code'''));
  AssertEquals('1_tabella.sql=applicata;002 maiuscole=applicata;3_riga.sql=applicata;', States());
  AssertEquals(0, ApplyAll(Log));
  { un passo che fallisce dopo aver scritto: della sua riga non resta nulla, e il segno non c'è }
  Rotto := TPassoDiProva.Create();
  Rotto.Nome := 'resta?';
  Rotto.Fallisce := True;
  PspAddMigrationStep('prova', 4, '004 rotto', Rotto);
  AssertEquals('migrazione 004 rotto (base prova), nel codice: il passo non ce la fa (di questa migrazione non è rimasto nulla)', Failure());
  AssertEquals(2, Count('select count(*) from cose'));
  AssertEquals('1_tabella.sql=applicata;002 maiuscole=applicata;3_riga.sql=applicata;004 rotto=da applicare;', States());
  { corretto, riparte da lì }
  Rotto.Fallisce := False;
  AssertEquals('', Failure());
  AssertEquals(1, Count('select count(*) from cose where nome = ''RESTA?'''));
  { la transazione non è del passo }
  Chiude := TPassoDiProva.Create();
  Chiude.Nome := 'chiude';
  Chiude.Conferma := True;
  PspAddMigrationStep('prova', 5, '005 chiude', Chiude);
  AssertEquals('migrazione 005 chiude (base prova), nel codice: il passo ha chiuso la transazione: Commit e Rollback non sono suoi '
    + '(ciò che aveva già scritto può essere rimasto)', Failure());
  AssertEquals(1, Count('select count(*) from cose where nome = ''CHIUDE'''));
  AssertEquals(0, Count('select count(*) from psp_migrations where version = 5'));
  { numeri: uno per passo, e non quello di un file }
  Message := '';
  try
    PspAddMigrationStep('PROVA', 2, 'doppio', TPassoDiProva.Create());
  except
    on E: Exception do
      Message := E.Message;
  end;
  AssertEquals('PspAddMigrationStep: la base PROVA ha già un passo col numero 2: 002 maiuscole', Message);
  PspClearMigrationSteps();
  PspAddMigrationStep('prova', 3, 'come il file', TPassoDiProva.Create());
  AssertEquals('migrazioni di prova: il numero 3 è sia del file 3_riga.sql sia del passo compilato come il file', Failure());
end;

{ Un file .psp nella cartella: eseguito dall'interprete sulla connessione della migrazione. }
procedure TMigrateTests.PagesAsMigrations;
begin
  WriteSql('1_tabella.sql', 'create table cose (id integer primary key, nome text not null);' + #10
    + 'insert into cose (nome) values (''uno'');');
  { legge ciò che il file prima ha scritto, e scrive con una funzione delle pagine }
  WriteSql('2_maiuscole.psp', '<%' + #10 + '  DB.Prepare(''prova'', ''select nome from cose where id = 1'');' + #10
    + '  DB.Prepare(''prova'', ''insert into cose (nome) values (:nome)'');' + #10
    + '  DB.Param(''nome'', UpperCase(''dalla pagina''));' + #10 + '  DB.Execute;' + #10 + '%>');
  WriteSql('3_dopo.sql', 'insert into cose (nome) values (''tre'');');
  { senza chi le esegue, una pagina nella cartella ferma tutto quando tocca a lei }
  AssertEquals('migrazione 2_maiuscole.psp (base prova): qui non c''è chi esegue le migrazioni scritte come pagine '
    + '(di questa migrazione non è rimasto nulla)', Failure());
  AssertEquals('', PageFailure());
  AssertEquals(1, Count('select count(*) from cose where id = 2 and nome = ''DALLA PAGINA'''));
  AssertEquals(3, Count('select count(*) from cose'));
  AssertEquals(1, Count('select count(*) from psp_migrations where version = 2 and name = ''2_maiuscole.psp'' and length(checksum) = 64'));
  { un errore dopo aver scritto: della pagina non resta nulla, e il messaggio dice riga e colonna }
  WriteSql('4_rotta.psp', '<%' + #10 + '  DB.Prepare(''prova'', ''insert into cose (nome) values (:nome)'');' + #10
    + '  DB.Param(''nome'', ''resta?'');' + #10 + '  DB.Execute;' + #10 + '  DB.Prepare(''prova'', ''insert into non_esiste (x) values (1)'');' + #10
    + '  DB.Execute;' + #10 + '%>');
  AssertEquals('migrazione 4_rotta.psp (base prova): 4_rotta.psp(6,3): errore di esecuzione: DB: no such table: non_esiste '
    + '(di questa migrazione non è rimasto nulla)', PageFailure());
  AssertEquals(3, Count('select count(*) from cose'));
  AssertEquals(0, Count('select count(*) from psp_migrations where version = 4'));
  { la transazione è del server: la pagina non la conferma }
  WriteSql('4_rotta.psp', '<%' + #10 + '  DB.Prepare(''prova'', ''insert into cose (nome) values (:nome)'');' + #10
    + '  DB.Param(''nome'', ''resta?'');' + #10 + '  DB.Execute;' + #10 + '  DB.Commit(''prova'');' + #10 + '%>');
  AssertEquals('migrazione 4_rotta.psp (base prova): 4_rotta.psp(5,3): errore di esecuzione: DB.Commit: in una migrazione '
    + 'la transazione è del server, che la conferma se il file finisce bene e la annulla se fallisce (di questa migrazione non è rimasto nulla)',
    PageFailure());
  AssertEquals(3, Count('select count(*) from cose'));
  { corretta, si applica; e una pagina applicata e poi cambiata è rifiutata come un file SQL }
  WriteSql('4_rotta.psp', '<% DB.Prepare(''prova'', ''delete from cose where id = 1''); DB.Execute; %>');
  AssertEquals('', PageFailure());
  AssertEquals(2, Count('select count(*) from cose'));
  WriteSql('4_rotta.psp', '<% DB.Prepare(''prova'', ''delete from cose''); DB.Execute; %>');
  AssertEquals('la migrazione 4_rotta.psp è già applicata alla base prova ma il file è cambiato: una migrazione applicata non si tocca, '
    + 'se ne aggiunge una nuova', PageFailure());
end;

{ Le stesse cose contro un server: la tabella dei segni e quelle di prova si tolgono prima e dopo. }
procedure TMigrateTests.OnServer(const Address, Driver: string);
var
  Site: TPspBeanRegistry;
  Registry: TPspDbRegistry;
  Backend: TPspDbSessionBackend;
  First, Second: TPspSessionStore;
  SessionId, Token: string;
  Migrator: TPspMigrator;
  Connection: TDbConnection;
  Statement: TDbStatement;
  Log: TList<String>;
  Message: string;
  Rows: Int;
begin
  if Address = '' then
    Exit;
  Connection := TDbConnection.Create('server', PspParseDbTarget('server', Address), 0, 2000);
  Connection.Exec('drop table if exists psp_migrations');
  Connection.Exec('drop table if exists psp_prova_migra');
  WriteSql('1_tabella.sql', 'create table psp_prova_migra (id integer not null primary key, nome varchar(40) not null);' + #10
    + 'insert into psp_prova_migra (id, nome) values (1, ''uno; due'');');
  WriteSql('2_riga.sql', 'insert into psp_prova_migra (id, nome) values (2, ''due'');');
  Log := TList<String>.Create();
  { la cartella è quella dichiarata per il driver di questo server, non la riserva }
  AssertEquals(Driver, PspDbDriver('server', Address));
  Site := TPspBeanRegistry.Create();
  Site.AddMigrations('server', FFolder + '/any');
  Site.AddMigrations('server', FFolder + '/sql', Driver);
  Migrator := TPspMigrator.Create('server', Address, Site.MigrationFolderFor('server', PspDbDriver('server', Address)));
  AssertEquals(2, Migrator.Apply(Log));
  AssertEquals(0, Migrator.Apply(Log));
  { una riga che fallisce: la riga buona prima di lei non resta (è un insert, anche su MySQL) }
  WriteSql('3_rotta.sql', 'insert into psp_prova_migra (id, nome) values (3, ''tre'');' + #10
    + 'insert into psp_prova_migra (id, nome) values (1, ''doppia'');');
  Message := '';
  try
    Migrator.Apply(Log);
  except
    on E: Exception do
      Message := E.Message;
  end;
  Migrator.Close();
  AssertTrue(StartsStr('migrazione 3_rotta.sql (base server), riga 2: ', Message));
  Statement := Connection.Prepare('select count(*) from psp_prova_migra');
  Rows := -1;
  if Statement.Next() then
    Rows := Int(Statement.AsInteger(0));
  Statement.Close();
  AssertEquals(2, Rows);
  Statement := Connection.Prepare('select count(*) from psp_migrations');
  if Statement.Next() then
    Rows := Int(Statement.AsInteger(0));
  Statement.Close();
  AssertEquals(2, Rows);
  Connection.Exec('drop table psp_migrations');
  Connection.Exec('drop table psp_prova_migra');
  { la tabella dei token (pspauth): lo stesso testo sui tre server, e i secondi oltre i 32 bit }
  Connection.Exec('drop table if exists psp_tokens');
  TPspTokenTableStep.Create().Run(Connection);
  Statement := Connection.Prepare('insert into psp_tokens (id, user_id, user_version, name, token_hash, scope, created_at, '
    + 'expires_at, last_used_at, revoked) values (:id, :utente, 3, :nome, :impronta, :ambito, :nato, 0, 0, 0)');
  Statement.BindText('id', '0123456789abcdef');
  Statement.BindText('utente', '42');
  Statement.BindText('nome', 'prova è');
  Statement.BindText('impronta', DupeString('a', 64));
  Statement.BindText('ambito', 'lettura scrittura');
  Statement.BindInteger('nato', 4102444800);
  Statement.Execute();
  Statement.Close();
  Statement := Connection.Prepare('select user_id, user_version, name, created_at, revoked from psp_tokens where id = :id');
  Statement.BindText('id', '0123456789abcdef');
  Message := '';
  if Statement.Next() then
    Message := Statement.AsText(0) + '|' + IntToStr(Statement.AsInteger(1)) + '|' + Statement.AsText(2) + '|'
      + IntToStr(Statement.AsInteger(3)) + '|' + IntToStr(Statement.AsInteger(4));
  Statement.Close();
  AssertEquals('42|3|prova è|4102444800|0', Message);
  Connection.Exec('drop table psp_tokens');
  { e quella dei valori monouso }
  Connection.Exec('drop table if exists psp_once');
  TPspOnceTableStep.Create().Run(Connection);
  Statement := Connection.Prepare('insert into psp_once (token_hash, purpose, payload, expires_at) values (:impronta, :scopo, :carico, :scade)');
  Statement.BindText('impronta', DupeString('b', 64));
  Statement.BindText('scopo', 'recupero');
  Statement.BindText('carico', '42');
  Statement.BindInteger('scade', 4102444800);
  Statement.Execute();
  Statement.Close();
  Statement := Connection.Prepare('select payload, expires_at from psp_once where token_hash = :impronta and purpose = :scopo');
  Statement.BindText('impronta', DupeString('b', 64));
  Statement.BindText('scopo', 'recupero');
  Message := '';
  if Statement.Next() then
    Message := Statement.AsText(0) + '|' + IntToStr(Statement.AsInteger(1));
  Statement.Close();
  AssertEquals('42|4102444800', Message);
  Connection.Exec('drop table psp_once');
  { e le due del secondo fattore }
  Connection.Exec('drop table if exists psp_totp');
  Connection.Exec('drop table if exists psp_totp_codes');
  TPspTotpTableStep.Create().Run(Connection);
  TPspTotpTableStep.Create().Run(Connection);
  Statement := Connection.Prepare('insert into psp_totp (user_id, secret, active, last_step, created_at) values (:utente, :segreto, 0, 0, :nato)');
  Statement.BindText('utente', '42');
  Statement.BindText('segreto', DupeString('A', 32));
  Statement.BindInteger('nato', 4102444800);
  Statement.Execute();
  Statement.Close();
  Statement := Connection.Prepare('update psp_totp set active = 1, last_step = :passo where user_id = :utente and active = 0');
  Statement.BindInteger('passo', 56789012);
  Statement.BindText('utente', '42');
  AssertEquals(1, Statement.Execute());
  Statement.Close();
  Statement := Connection.Prepare('update psp_totp set last_step = :passo where user_id = :utente and last_step < :prima');
  Statement.BindInteger('passo', 56789012);
  Statement.BindText('utente', '42');
  Statement.BindInteger('prima', 56789012);
  AssertEquals(0, Statement.Execute());
  Statement.Close();
  Statement := Connection.Prepare('insert into psp_totp_codes (code_hash, user_id) values (:impronta, :utente)');
  Statement.BindText('impronta', DupeString('c', 64));
  Statement.BindText('utente', '42');
  Statement.Execute();
  Statement.Close();
  Statement := Connection.Prepare('select count(*) as quanti from psp_totp_codes where user_id = :utente');
  Statement.BindText('utente', '42');
  Message := '';
  if Statement.Next() then
    Message := IntToStr(Statement.AsInteger(0));
  Statement.Close();
  AssertEquals('1', Message);
  Connection.Exec('drop table psp_totp');
  Connection.Exec('drop table psp_totp_codes');
  Connection.Exec('drop table if exists psp_session_values');
  Connection.Close();
  { le sessioni su quel server (pspsessiondb): due depositi in memoria davanti alla stessa tabella }
  Registry := TPspDbRegistry.Create();
  Registry.Add('server', Address);
  Backend := TPspDbSessionBackend.Create(Registry, 'server');
  Backend.Prepare();
  Backend.Prepare();
  First := TPspSessionStore.Create();
  First.ClockOverride := 1000000000;
  First.Backend := Backend;
  Second := TPspSessionStore.Create();
  Second.ClockOverride := 1000000000;
  Second.Backend := TPspDbSessionBackend.Create(Registry, 'server');
  SessionId := '';
  First.Put(SessionId, 'nome', 'Zoë = 1');
  { 50 KB, che in esadecimale passano i 64 KB di «text» su MySQL }
  First.Put(SessionId, 'grande', DupeString('0123456789', 5000));
  First.Flush(SessionId);
  AssertTrue('l''altro programma la trova', Second.Touch(SessionId));
  AssertEquals('Zoë = 1', Second.Get(SessionId, 'nome'));
  AssertEquals(50000, Length(Second.Get(SessionId, 'grande')));
  { due programmi cambiano insieme valori diversi: restano tutti e due }
  First.Put(SessionId, 'nome', 'Bea');
  Second.Put(SessionId, 'città', 'Lucca');
  First.Flush(SessionId);
  Second.Flush(SessionId);
  AssertTrue('riletta', First.Touch(SessionId));
  AssertTrue('riletta', Second.Touch(SessionId));
  AssertEquals('Bea|Lucca', First.Get(SessionId, 'nome') + '|' + First.Get(SessionId, 'città'));
  AssertEquals('Bea|Lucca', Second.Get(SessionId, 'nome') + '|' + Second.Get(SessionId, 'città'));
  { lo stesso valore riscritto uguale non è un errore; il token dei moduli e la durata viaggiano }
  First.Put(SessionId, 'nome', 'Bea');
  Token := First.CsrfToken(SessionId);
  First.SetTimeoutMinutes(SessionId, 30);
  First.Flush(SessionId);
  AssertTrue('riletta', Second.Touch(SessionId));
  AssertTrue('il token dei moduli', Second.CheckCsrf(SessionId, Token));
  AssertEquals(30, Second.GetTimeoutMinutes(SessionId));
  { il token monouso fra due programmi: passa uno solo, e dal deposito sparisce }
  Token := First.OnceToken(SessionId);
  First.Flush(SessionId);
  AssertTrue('riletta', Second.Touch(SessionId));
  AssertTrue('il primo passa', First.CheckOnce(SessionId, Token));
  AssertFalse('il secondo no', Second.CheckOnce(SessionId, Token));
  First.Flush(SessionId);
  Second.Flush(SessionId);
  AssertTrue('riletta', Second.Touch(SessionId));
  AssertFalse('nemmeno dopo', Second.CheckOnce(SessionId, Token));
  { nulla è scaduto; chiusa da uno, chiusa per tutti; resta la prenotazione, finché scade }
  AssertEquals(0, Backend.Purge(1000000));
  Second.Abandon(SessionId);
  AssertFalse('chiusa', First.Touch(SessionId));
  AssertEquals(1, Backend.Purge(1000000 + 86400));
  Connection := TDbConnection.Create('server', PspParseDbTarget('server', Address), 0, 2000);
  Connection.Exec('drop table psp_session_values');
  Connection.Close();
  { il prossimo server riparte dai due file buoni }
  DeleteFile(FFolder + '/sql/3_rotta.sql');
end;

procedure TMigrateTests.Servers;
begin
  OnServer(GetEnvironmentVariable('PSP_TEST_PG'), 'postgres');
  OnServer(GetEnvironmentVariable('PSP_TEST_MYSQL'), 'mysql');
  OnServer(GetEnvironmentVariable('PSP_TEST_MYSQL8'), 'mysql');
end;

initialization
  RegisterTest(TMigrateTests);

end.
