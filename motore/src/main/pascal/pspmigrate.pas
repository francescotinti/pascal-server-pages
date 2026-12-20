{ Le migrazioni: lo schema di una base di dati cresce con file SQL numerati, tenuti in una
  cartella accanto al sito (001_tabelle.sql, 002_indici.sql…). All'avvio il programma applica
  quelli che la base non ha ancora, in ordine, ognuno nella sua transazione, e lo scrive nella
  tabella psp_migrations: la base sa da sé a che punto è.

  Accanto ai file SQL ci sono le migrazioni in Pascal: i passi compilati nel programma del sito
  (TPspMigrationStep, qui) e i file .psp eseguiti dall'interprete (pspengine).

  Le idee vengono da openutils-dbmigration (script numerati applicati all'avvio, un interruttore
  per spegnerli, l'istruzione eseguita solo se una domanda dà zero); in più qui un errore ferma
  l'avvio invece di segnare la versione come fatta, e un file già applicato non si può cambiare.

  Un file può cominciare con un commento

      -- run-if-zero: select count(*) from pragma_table_info('prodotti') where name = 'peso_g'

  e allora le sue istruzioni si eseguono solo se la domanda dà 0 (la colonna non c'è ancora); in
  tutti e due i casi il file risulta applicato. Serve per le basi nate prima delle migrazioni. }
unit pspmigrate;

interface

uses
  SysUtils, StrUtils, Generics.Collections, IO.Files, DateUtils, Security.Crypto, basedb.target, basedb.connection,
  psppaths, pspdb;

const
  PspMigrationsTable = 'psp_migrations';
  PspMigrationCondition = 'run-if-zero:';
  { il nome del file finisce nella tabella }
  PspMaxMigrationName = 200;

type
  TPspMigrationState = (pmsPending, pmsApplied, pmsChanged, pmsNoFile, pmsOutOfOrder);

  { Una migrazione scritta in Pascal e compilata nel programma del sito, per ciò che l'SQL da solo
    non sa fare (ricavare un valore con una funzione, leggere un file). Il programma la registra
    con PspAddMigrationStep prima di avviare il server; sta nella stessa numerazione dei file.
    Run lavora sulla connessione che riceve, dentro la transazione della migrazione: non la
    conferma e non la annulla; per fallire solleva un'eccezione, e di ciò che ha fatto non resta
    nulla. }
  TPspMigrationStep = class
  public
    procedure Run(Connection: TDbConnection); virtual;
  end;

  { Chi sa eseguire una migrazione scritta come pagina (un file .psp nella cartella): il server
    ne dà uno al migratore, che da solo non ha l'interprete. RunFile lavora sulla connessione e
    nella transazione che riceve, come un passo compilato. }
  TPspMigrationRunner = class
  public
    procedure RunFile(const FileName: string; Connection: TDbConnection); virtual;
  end;

  TPspMigration = class
  public
    Version: Int;
    { il nome del file, o quello dato al passo compilato }
    FileName, Checksum, AppliedAt: string;
    State: TPspMigrationState;
    { nil per un file }
    Step: TPspMigrationStep;
    { un file .psp, eseguito da ScriptRunner }
    IsScript: Boolean;
  end;

  { Le istruzioni di un file, ognuna con la riga dove comincia (per i messaggi d'errore). }
  TPspSqlScript = class
  public
    Statements: TList<String>;
    Lines: TList<Int>;
    constructor Create;
  end;

  TPspMigrator = class
  private
    FBase, FFolder: string;
    FConn: TDbConnection;
    function Files: TList<TPspMigration>;
    function ConditionHolds(const Query: string): Boolean;
    procedure ApplyOne(Migration: TPspMigration; Log: TList<String>);
  public
    { Chi esegue i file .psp; senza, un file .psp nella cartella ferma tutto. }
    ScriptRunner: TPspMigrationRunner;
    { Target è ciò che segue il nome in --db (file o indirizzo). Si collega subito. }
    constructor Create(const BaseName, Target, Folder: string);
    { I file della cartella e le righe della tabella, messi insieme, in ordine di numero.
      CreateTable: crea la tabella se manca (per applicare); senza, una base che non l'ha
      risulta con tutto da applicare e non viene toccata (per dire lo stato). }
    function Plan(CreateTable: Boolean): TList<TPspMigration>;
    { Applica ciò che manca; in Log una riga per file. Dà quanti ne ha applicati. Un file
      cambiato dopo l'applicazione, un numero fuori ordine o un errore dell'SQL sollevano
      un'eccezione: del file fallito non resta nulla. }
    function Apply(Log: TList<String>): Int;
    procedure Close;
  end;

{ Registra un passo compilato fra le migrazioni della base Db, col suo numero e un nome che lo
  descrive (finisce nella tabella e nei messaggi). Un passo non ha impronta: se il suo codice
  cambia dopo l'applicazione nessuno se ne accorge, e non viene rieseguito. }
procedure PspAddMigrationStep(const Db: string; Version: Int; const Name: string; Step: TPspMigrationStep);
{ Toglie tutti i passi registrati (per i test). }
procedure PspClearMigrationSteps;

{ Divide un file SQL nelle sue istruzioni: il punto e virgola dentro un testo fra apici, un
  commento, un blocco $$…$$ di PostgreSQL o il corpo BEGIN…END di un trigger non divide. }
function PspSplitSql(const Sql: string): TPspSqlScript;
{ Il numero con cui comincia il nome di una migrazione (007_nome.sql dà 7); -1 se il nome non
  è quello di una migrazione. }
function PspMigrationVersion(const FileName: string): Int;
{ La domanda di «-- run-if-zero:» nei commenti in testa al file; '' se non c'è. }
function PspMigrationConditionOf(const Sql: string): string;
function PspMigrationStateText(State: TPspMigrationState): string;
{ Il primo motivo per cui il piano non si può applicare; '' se va bene. }
function PspMigrationProblem(Plan: TList<TPspMigration>; const BaseName: string): string;
{ Quante sono ancora da applicare. }
function PspMigrationsPending(Plan: TList<TPspMigration>): Int;

implementation

const
  { al posto dell'impronta, per un passo compilato }
  CodeChecksum = 'codice';

var
  GStepDbs, GStepNames: TList<String>;
  GStepVersions: TList<Int>;
  GSteps: TList<TPspMigrationStep>;

procedure TPspMigrationRunner.RunFile(const FileName: string; Connection: TDbConnection);
begin
  raise Exception.Create('chi esegue le pagine non ridefinisce RunFile');
end;

procedure TPspMigrationStep.Run(Connection: TDbConnection);
begin
  raise Exception.Create('il passo non ridefinisce Run');
end;

procedure NeedStepLists;
begin
  if GSteps <> nil then
    Exit;
  GStepDbs := TList<String>.Create();
  GStepNames := TList<String>.Create();
  GStepVersions := TList<Int>.Create();
  GSteps := TList<TPspMigrationStep>.Create();
end;

procedure PspAddMigrationStep(const Db: string; Version: Int; const Name: string; Step: TPspMigrationStep);
var
  Index: Int;
begin
  NeedStepLists();
  if (Db = '') or (Name = '') or (Length(Name) > PspMaxMigrationName) or (Step = nil) then
    raise Exception.Create('PspAddMigrationStep: servono la base di dati, un nome (al più ' + IntToStr(PspMaxMigrationName)
      + ' caratteri) e il passo');
  if (Version < 1) or (Version > 999999999) then
    raise Exception.Create('PspAddMigrationStep: il numero va da 1 a 999999999, non ' + IntToStr(Version));
  for Index := 0 to GSteps.Count - 1 do
    if (GStepVersions[Index] = Version) and (LowerCase(GStepDbs[Index]) = LowerCase(Db)) then
      raise Exception.Create('PspAddMigrationStep: la base ' + Db + ' ha già un passo col numero ' + IntToStr(Version) + ': '
        + GStepNames[Index]);
  GStepDbs.Add(Db);
  GStepNames.Add(Name);
  GStepVersions.Add(Version);
  GSteps.Add(Step);
end;

procedure PspClearMigrationSteps;
begin
  GSteps := nil;
  NeedStepLists();
end;

constructor TPspSqlScript.Create;
begin
  Statements := TList<String>.Create();
  Lines := TList<Int>.Create();
end;

function IsWordByte(Code: Int): Boolean;
begin
  Result := ((Code >= 48) and (Code <= 57)) or ((Code >= 65) and (Code <= 90)) or ((Code >= 97) and (Code <= 122))
    or (Code = 95) or (Code >= 128);
end;

function FindFrom(const Needle, Text: string; From: Int): Int;
var
  Position, Offset: Int;
  Same: Boolean;
begin
  Result := -1;
  Position := From;
  while Position + Length(Needle) <= Length(Text) do
  begin
    Same := True;
    for Offset := 0 to Length(Needle) - 1 do
      if Text[Position + Offset] <> Needle[Offset] then
      begin
        Same := False;
        Break;
      end;
    if Same then
      Exit(Position);
    Inc(Position);
  end;
end;

function CountLines(const Text: string; From, Limit: Int): Int;
var
  Position: Int;
begin
  Result := 0;
  for Position := From to Limit - 1 do
    if (Position < Length(Text)) and (Text[Position] = 10) then
      Inc(Result);
end;

function PspSplitSql(const Sql: string): TPspSqlScript;
var
  Position, Size, Start, Finish, Line, StartLine, Code, Closing, WordStart, WordCount, CaseDepth: Int;
  HasContent, IsCreate, IsBlock, SawBegin: Boolean;
  Word, LastWord, Tag: string;
begin
  Result := TPspSqlScript.Create();
  Size := Length(Sql);
  Position := 0;
  Start := 0;
  Finish := 0;
  Line := 1;
  StartLine := 1;
  WordCount := 0;
  CaseDepth := 0;
  HasContent := False;
  IsCreate := False;
  IsBlock := False;
  SawBegin := False;
  LastWord := '';
  while Position < Size do
  begin
    Code := Sql[Position];
    if Code = 10 then
    begin
      Inc(Line);
      Inc(Position);
      Continue;
    end;
    if Code <= 32 then
    begin
      Inc(Position);
      Continue;
    end;
    { un commento fino a fine riga }
    if (Code = 45) and (Position + 1 < Size) and (Sql[Position + 1] = 45) then
    begin
      while (Position < Size) and (Sql[Position] <> 10) do
        Inc(Position);
      Continue;
    end;
    { un commento a blocco }
    if (Code = 47) and (Position + 1 < Size) and (Sql[Position + 1] = 42) then
    begin
      Closing := FindFrom('*/', Sql, Position + 2);
      if Closing < 0 then
        Closing := Size;
      Line := Line + CountLines(Sql, Position, Closing);
      Position := Closing + 2;
      Continue;
    end;
    { un punto e virgola senza nulla prima non è un'istruzione }
    if (Code = 59) and not HasContent then
    begin
      Inc(Position);
      Continue;
    end;
    { l'istruzione va dal primo all'ultimo segno che non è spazio o commento }
    if not HasContent then
    begin
      HasContent := True;
      StartLine := Line;
      Start := Position;
    end;
    { un testo fra apici, un nome fra virgolette o fra accenti: fino al segno uguale }
    if (Code = 39) or (Code = 34) or (Code = 96) then
    begin
      Inc(Position);
      while (Position < Size) and (Sql[Position] <> Code) do
      begin
        if Sql[Position] = 10 then
          Inc(Line);
        Inc(Position);
      end;
      Inc(Position);
      if Position > Size then
        Position := Size;
      Finish := Position;
      LastWord := '';
      Continue;
    end;
    { $$ … $$ oppure $nome$ … $nome$ (PostgreSQL): tutto il blocco è un testo }
    if Code = 36 then
    begin
      Closing := Position + 1;
      while (Closing < Size) and IsWordByte(Sql[Closing]) do
        Inc(Closing);
      if (Closing < Size) and (Sql[Closing] = 36)
        and not ((Closing > Position + 1) and (Sql[Position + 1] >= 48) and (Sql[Position + 1] <= 57)) then
      begin
        Tag := Copy(Sql, Position, Closing - Position + 1);
        Closing := FindFrom(Tag, Sql, Position + Length(Tag));
        if Closing < 0 then
          Closing := Size;
        Line := Line + CountLines(Sql, Position, Closing);
        Position := Closing + Length(Tag);
        if Position > Size then
          Position := Size;
        Finish := Position;
        LastWord := '';
        Continue;
      end;
      Inc(Position);
      Finish := Position;
      Continue;
    end;
    if IsWordByte(Code) then
    begin
      WordStart := Position;
      while (Position < Size) and IsWordByte(Sql[Position]) do
        Inc(Position);
      Word := LowerCase(Copy(Sql, WordStart, Position - WordStart));
      Inc(WordCount);
      if WordCount = 1 then
        IsCreate := Word = 'create'
      else if IsCreate and (WordCount <= 7) and ((Word = 'trigger') or (Word = 'procedure') or (Word = 'function')) then
        IsBlock := True;
      if IsBlock then
      begin
        { il corpo BEGIN … END ha i suoi punti e virgola; un CASE … END dentro non lo chiude }
        if Word = 'begin' then
          SawBegin := True
        else if (Word = 'case') and (LastWord <> 'end') and (LastWord <> 'end-case') then
          Inc(CaseDepth)
        else if (Word = 'end') and (CaseDepth > 0) then
        begin
          Dec(CaseDepth);
          Word := 'end-case';
        end;
      end;
      LastWord := Word;
      Finish := Position;
      Continue;
    end;
    if Code = 59 then
    begin
      if IsBlock and SawBegin and (LastWord <> 'end') then
      begin
        Inc(Position);
        Finish := Position;
        Continue;
      end;
      Result.Statements.Add(Copy(Sql, Start, Finish - Start));
      Result.Lines.Add(StartLine);
      Inc(Position);
      WordCount := 0;
      CaseDepth := 0;
      HasContent := False;
      IsCreate := False;
      IsBlock := False;
      SawBegin := False;
      LastWord := '';
      Continue;
    end;
    Inc(Position);
    Finish := Position;
  end;
  if HasContent then
  begin
    Result.Statements.Add(Copy(Sql, Start, Finish - Start));
    Result.Lines.Add(StartLine);
  end;
end;

function PspMigrationVersion(const FileName: string): Int;
var
  Digits: Int;
begin
  Result := -1;
  Digits := 0;
  while (Digits < Length(FileName)) and (FileName[Digits] >= 48) and (FileName[Digits] <= 57) do
    Inc(Digits);
  if (Digits < 1) or (Digits > 9) or (Length(FileName) > PspMaxMigrationName) then
    Exit;
  { numero, un trattino basso o alto, almeno un carattere, .sql }
  if Length(FileName) < Digits + 6 then
    Exit;
  if (FileName[Digits] <> 95) and (FileName[Digits] <> 45) then
    Exit;
  if (LowerCase(Copy(FileName, Length(FileName) - 4, 4)) <> '.sql') and (LowerCase(Copy(FileName, Length(FileName) - 4, 4)) <> '.psp') then
    Exit;
  Result := StrToInt(Copy(FileName, 0, Digits));
  if Result < 1 then
    Result := -1;
end;

function PspMigrationConditionOf(const Sql: string): string;
var
  Position, LineEnd: Int;
  Line: string;
begin
  Result := '';
  Position := 0;
  while Position < Length(Sql) do
  begin
    LineEnd := FindFrom(#10, Sql, Position);
    if LineEnd < 0 then
      LineEnd := Length(Sql);
    Line := Trim(Copy(Sql, Position, LineEnd - Position));
    Position := LineEnd + 1;
    if Line = '' then
      Continue;
    { solo i commenti in testa: alla prima istruzione si smette di cercare }
    if not StartsStr('--', Line) then
      Exit;
    Line := Trim(Copy(Line, 2, Length(Line) - 2));
    if StartsStr(PspMigrationCondition, LowerCase(Line)) then
    begin
      Result := Trim(Copy(Line, Length(PspMigrationCondition), Length(Line) - Length(PspMigrationCondition)));
      if (Result <> '') and (Result[Length(Result) - 1] = 59) then
        Result := Trim(Copy(Result, 0, Length(Result) - 1));
      Exit;
    end;
  end;
end;

function PspMigrationStateText(State: TPspMigrationState): string;
begin
  case State of
    pmsPending: Result := 'da applicare';
    pmsApplied: Result := 'applicata';
    pmsChanged: Result := 'applicata, ma il file è cambiato';
    pmsNoFile: Result := 'applicata, il file non c''è più';
  else
    Result := 'fuori ordine';
  end;
end;

function PspMigrationProblem(Plan: TList<TPspMigration>; const BaseName: string): string;
var
  Index: Int;
begin
  Result := '';
  for Index := 0 to Plan.Count - 1 do
  begin
    if Plan[Index].State = pmsChanged then
      Exit('la migrazione ' + Plan[Index].FileName + ' è già applicata alla base ' + BaseName
        + ' ma il file è cambiato: una migrazione applicata non si tocca, se ne aggiunge una nuova');
    if Plan[Index].State = pmsOutOfOrder then
      Exit('la migrazione ' + Plan[Index].FileName + ' ha un numero più basso di una già applicata alla base '
        + BaseName + ': le migrazioni nuove vanno in coda');
  end;
end;

function PspMigrationsPending(Plan: TList<TPspMigration>): Int;
var
  Index: Int;
begin
  Result := 0;
  for Index := 0 to Plan.Count - 1 do
    if Plan[Index].State = pmsPending then
      Inc(Result);
end;

function ChecksumOf(const Sql: string): string;
begin
  { chi apre il file su un altro sistema non deve cambiarne l'impronta }
  Result := Sha256Hex(ReplaceAll(Sql, #13#10, #10));
end;

constructor TPspMigrator.Create(const BaseName, Target, Folder: string);
begin
  FBase := BaseName;
  FFolder := Folder;
  try
    { nessun tempo massimo per istruzione: una migrazione può essere lunga }
    FConn := TDbConnection.Create(BaseName, PspParseDbTarget(BaseName, Target), 0, PspDbBusyTimeoutMs);
  except
    on E: Exception do
      raise Exception.Create('migrazioni di ' + BaseName + ': ' + PspDbText(E.Message));
  end;
end;

procedure TPspMigrator.Close;
begin
  if FConn <> nil then
    FConn.Close();
end;

function TPspMigrator.Files: TList<TPspMigration>;
var
  Entries: TList<TDirEntry>;
  Found: TList<TPspMigration>;
  Migration: TPspMigration;
  Index, Other, Lowest: Int;
  Name, Extension: string;
begin
  Found := TList<TPspMigration>.Create();
  try
    Entries := ListDirectory(FFolder);
  except
    on E: Exception do
      raise Exception.Create('migrazioni di ' + FBase + ': la cartella non si legge: ' + FFolder);
  end;
  for Index := 0 to Entries.Count - 1 do
  begin
    Name := Entries[Index].Name;
    if (Entries[Index].Kind <> fkFile) or (Length(Name) < 4) then
      Continue;
    Extension := LowerCase(Copy(Name, Length(Name) - 4, 4));
    if (Extension <> '.sql') and (Extension <> '.psp') then
      Continue;
    Migration := TPspMigration.Create();
    Migration.Version := PspMigrationVersion(Name);
    if Migration.Version < 0 then
      raise Exception.Create('migrazioni di ' + FBase + ': ' + Name
        + ': il nome di una migrazione comincia col suo numero (001_descrizione.sql)');
    Migration.IsScript := Extension = '.psp';
    if Migration.IsScript and (ScriptRunner = nil) then
      raise Exception.Create('migrazioni di ' + FBase + ': ' + Name + ': qui non c''è chi esegue le migrazioni scritte come pagine');
    Migration.FileName := Name;
    Migration.Checksum := ChecksumOf(PspReadFile(FFolder + '/' + Name));
    Migration.State := pmsPending;
    for Other := 0 to Found.Count - 1 do
      if Found[Other].Version = Migration.Version then
        raise Exception.Create('migrazioni di ' + FBase + ': due file col numero ' + IntToStr(Migration.Version) + ': '
          + Found[Other].FileName + ' e ' + Name);
    Found.Add(Migration);
  end;
  { i passi compilati di questa base, nella stessa numerazione }
  NeedStepLists();
  for Index := 0 to GSteps.Count - 1 do
  begin
    if LowerCase(GStepDbs[Index]) <> LowerCase(FBase) then
      Continue;
    for Other := 0 to Found.Count - 1 do
      if Found[Other].Version = GStepVersions[Index] then
        raise Exception.Create('migrazioni di ' + FBase + ': il numero ' + IntToStr(GStepVersions[Index]) + ' è sia del file '
          + Found[Other].FileName + ' sia del passo compilato ' + GStepNames[Index]);
    Migration := TPspMigration.Create();
    Migration.Version := GStepVersions[Index];
    Migration.FileName := GStepNames[Index];
    Migration.Checksum := CodeChecksum;
    Migration.Step := GSteps[Index];
    Migration.State := pmsPending;
    Found.Add(Migration);
  end;
  { in ordine di numero, non di nome: 2_x.sql viene prima di 10_y.sql }
  Result := TList<TPspMigration>.Create();
  while Result.Count < Found.Count do
  begin
    Lowest := -1;
    for Index := 0 to Found.Count - 1 do
      if (Found[Index].State = pmsPending) and ((Lowest < 0) or (Found[Index].Version < Found[Lowest].Version)) then
        Lowest := Index;
    Found[Lowest].State := pmsApplied;
    Result.Add(Found[Lowest]);
  end;
  for Index := 0 to Result.Count - 1 do
    Result[Index].State := pmsPending;
end;

function TPspMigrator.Plan(CreateTable: Boolean): TList<TPspMigration>;
var
  Statement: TDbStatement;
  Missing: TList<TPspMigration>;
  Migration: TPspMigration;
  Index, Version, Highest, Place: Int;
  Found, HasTable: Boolean;
begin
  Result := Files();
  Missing := TList<TPspMigration>.Create();
  Highest := 0;
  HasTable := True;
  try
    if CreateTable then
      FConn.Exec('create table if not exists ' + PspMigrationsTable + ' (version integer not null primary key, '
        + 'name varchar(' + IntToStr(PspMaxMigrationName) + ') not null, checksum varchar(64) not null, '
        + 'applied_at varchar(40) not null)');
  except
    on E: Exception do
      raise Exception.Create('migrazioni di ' + FBase + ': ' + PspDbText(E.Message));
  end;
  try
    Statement := FConn.Prepare('select version, name, checksum, applied_at from ' + PspMigrationsTable + ' order by version');
    while Statement.Next() do
    begin
      Version := Int(Statement.AsInteger(0));
      if Version > Highest then
        Highest := Version;
      Found := False;
      for Index := 0 to Result.Count - 1 do
        if Result[Index].Version = Version then
        begin
          Found := True;
          Result[Index].AppliedAt := Statement.AsText(3);
          { un passo compilato non ha impronta da confrontare }
          if (Result[Index].Step <> nil) or (Result[Index].Checksum = Statement.AsText(2)) then
            Result[Index].State := pmsApplied
          else
            Result[Index].State := pmsChanged;
        end;
      if not Found then
      begin
        Migration := TPspMigration.Create();
        Migration.Version := Version;
        Migration.FileName := Statement.AsText(1);
        Migration.Checksum := Statement.AsText(2);
        Migration.AppliedAt := Statement.AsText(3);
        Migration.State := pmsNoFile;
        Missing.Add(Migration);
      end;
    end;
    Statement.Close();
  except
    on E: Exception do
    begin
      { senza CreateTable una base che non ha la tabella non ha migrazioni applicate }
      if CreateTable then
        raise Exception.Create('migrazioni di ' + FBase + ': ' + PspDbText(E.Message));
      HasTable := False;
    end;
  end;
  if not HasTable then
    Exit;
  for Index := 0 to Result.Count - 1 do
    if (Result[Index].State = pmsPending) and (Result[Index].Version < Highest) then
      Result[Index].State := pmsOutOfOrder;
  { le righe senza file, al loro posto }
  for Index := 0 to Missing.Count - 1 do
  begin
    Place := 0;
    while (Place < Result.Count) and (Result[Place].Version < Missing[Index].Version) do
      Inc(Place);
    Result.Insert(Place, Missing[Index]);
  end;
end;

function TPspMigrator.ConditionHolds(const Query: string): Boolean;
var
  Statement: TDbStatement;
begin
  Statement := FConn.Prepare(Query);
  if not Statement.Next() then
    raise Exception.Create(PspMigrationCondition + ' la domanda non dà righe');
  Result := Statement.AsInteger(0) = 0;
  Statement.Close();
end;

procedure TPspMigrator.ApplyOne(Migration: TPspMigration; Log: TList<String>);
var
  Sql, Condition, Where, Problem: string;
  Script: TPspSqlScript;
  Statement: TDbStatement;
  Index: Int;
  Skipped, Undone, ClosedByStep: Boolean;
begin
  Condition := '';
  Script := nil;
  if Migration.Step = nil then
  begin
    Sql := PspReadFile(FFolder + '/' + Migration.FileName);
    { il file è lo stesso di cui Plan ha preso l'impronta? }
    if ChecksumOf(Sql) <> Migration.Checksum then
      raise Exception.Create('migrazione ' + Migration.FileName + ' (base ' + FBase + '): il file è cambiato mentre lo si applicava');
    if not Migration.IsScript then
    begin
      Condition := PspMigrationConditionOf(Sql);
      Script := PspSplitSql(Sql);
    end;
  end;
  Skipped := False;
  ClosedByStep := False;
  Where := '';
  try
    FConn.BeginTransaction();
    if Condition <> '' then
    begin
      Where := ', ' + PspMigrationCondition;
      Skipped := not ConditionHolds(Condition);
    end;
    if Migration.Step <> nil then
    begin
      Where := ', nel codice';
      Migration.Step.Run(FConn);
      { la transazione è della migrazione: il passo non la chiude }
      if not FConn.InTransaction then
      begin
        ClosedByStep := True;
        raise Exception.Create('il passo ha chiuso la transazione: Commit e Rollback non sono suoi');
      end;
    end
    else if Migration.IsScript then
    begin
      Where := '';
      ScriptRunner.RunFile(FFolder + '/' + Migration.FileName, FConn);
      if not FConn.InTransaction then
      begin
        ClosedByStep := True;
        raise Exception.Create('la pagina ha chiuso la transazione');
      end;
    end
    else if not Skipped then
      for Index := 0 to Script.Statements.Count - 1 do
      begin
        Where := ', riga ' + IntToStr(Script.Lines[Index]);
        FConn.Exec(Script.Statements[Index]);
      end;
    Where := ', nel registrarla';
    Statement := FConn.Prepare('insert into ' + PspMigrationsTable + ' (version, name, checksum, applied_at) '
      + 'values (:version, :name, :checksum, :applied_at)');
    Statement.BindInteger('version', Migration.Version);
    Statement.BindText('name', Migration.FileName);
    Statement.BindText('checksum', Migration.Checksum);
    Statement.BindText('applied_at', InstantNow().ToString());
    Statement.Execute();
    FConn.Commit();
  except
    on E: Exception do
    begin
      { l'errore di una pagina porta il percorso intero del file: basta il nome, che è già detto }
      Problem := ReplaceAll(PspDbText(E.Message), FFolder + '/', '');
      Undone := True;
      try
        if FConn.InTransaction then
          FConn.Rollback();
      except
        on Second: Exception do
          Undone := False;
      end;
      { MySQL conferma da sé ogni CREATE e ALTER: lì ciò che è già stato eseguito resta }
      { se la transazione l'ha chiusa il passo, non si sa che cosa è rimasto: non lo si promette }
      if ClosedByStep then
        Problem := Problem + ' (ciò che aveva già scritto può essere rimasto)'
      else if Undone and (FConn.Kind <> dkMysql) then
        Problem := Problem + ' (di questa migrazione non è rimasto nulla)'
      else if FConn.Kind = dkMysql then
        Problem := Problem + ' (su MySQL le istruzioni che cambiano lo schema, se già eseguite, restano)';
      raise Exception.Create('migrazione ' + Migration.FileName + ' (base ' + FBase + ')' + Where + ': ' + Problem);
    end;
  end;
  Migration.State := pmsApplied;
  if Skipped then
    Log.Add(FBase + ': ' + Migration.FileName + ' registrata senza eseguirla (' + PspMigrationCondition + ' non serve)')
  else
    Log.Add(FBase + ': ' + Migration.FileName + ' applicata');
end;

function TPspMigrator.Apply(Log: TList<String>): Int;
var
  Wanted: TList<TPspMigration>;
  Problem: string;
  Index: Int;
begin
  Result := 0;
  Wanted := Plan(True);
  Problem := PspMigrationProblem(Wanted, FBase);
  if Problem <> '' then
    raise Exception.Create(Problem);
  for Index := 0 to Wanted.Count - 1 do
    if Wanted[Index].State = pmsPending then
    begin
      ApplyOne(Wanted[Index], Log);
      Inc(Result);
    end;
end;

end.
