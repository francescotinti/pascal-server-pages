(* Gli appender Database dei registri scrivono nelle basi del server (--db), con basedb.

   La libreria logkit non conosce basi di dati: dà la tabella, le colonne e le righe a un oggetto
   del programma, che è quello di questa unità. Ogni gruppo di righe è una transazione su una
   connessione sua (non quella di una pagina: una pagina che annulla la sua transazione non
   annulla le righe dei registri), presa e resa come fanno le pagine. I valori passano sempre
   come parametri; nel testo dell'istruzione entrano solo i nomi della tabella e delle colonne,
   che la libreria ha già controllato (lettere, cifre, sottolineature).

   La tabella non la crea nessuno qui: la dichiara il sito, con una migrazione. La colonna del
   momento (isEventTimestamp) si scrive come un TInstant delle pagine, e si rilegge con
   DB.FieldInstant; le altre sono testi.

   Da qui non si scrive mai nei registri: una riga che non parte che diventa una riga non finisce. *)
unit psplogdb;

interface

uses
  SysUtils, Generics.Collections, DateUtils, logkit.appender, logkit.database, logkit.logger, pspdb;

{ Le basi in cui gli appender Database scrivono: quelle di --db. }
procedure PspLogUseDatabases(Registry: TPspDbRegistry);
{ '' se ogni appender Database dei registri ha una base che c'è e una tabella con quelle colonne;
  altrimenti che cosa non va, per fermare l'avvio. }
function PspLogDatabaseProblem: string;
{ insert into TABELLA (COLONNE) values (:v0, :v1…) }
function PspLogInsertSql(const Table: string; Columns: TList<TLogColumn>): string;

implementation

type
  TPspLogRowWriter = class(TLogRowWriter)
  public
    function WriteRows(const Connection, Table: string; Columns: TList<TLogColumn>; Rows: TList<TLogRow>;
      out Problem: string): Boolean; override;
  end;

var
  GRegistry: TPspDbRegistry;
  GWriter: TPspLogRowWriter;

procedure PspLogUseDatabases(Registry: TPspDbRegistry);
begin
  GRegistry := Registry;
end;

function ColumnNames(Columns: TList<TLogColumn>): string;
var
  Index: Int;
begin
  Result := '';
  for Index := 0 to Columns.Count - 1 do
  begin
    if Index > 0 then
      Result := Result + ', ';
    Result := Result + Columns[Index].Name;
  end;
end;

function PspLogInsertSql(const Table: string; Columns: TList<TLogColumn>): string;
var
  Index: Int;
begin
  Result := 'insert into ' + Table + ' (' + ColumnNames(Columns) + ') values (';
  for Index := 0 to Columns.Count - 1 do
  begin
    if Index > 0 then
      Result := Result + ', ';
    Result := Result + ':v' + IntToStr(Index);
  end;
  Result := Result + ')';
end;

function TPspLogRowWriter.WriteRows(const Connection, Table: string; Columns: TList<TLogColumn>; Rows: TList<TLogRow>;
  out Problem: string): Boolean;
var
  Session: TPspDbSession;
  Statement, Name, Path: string;
  RowIndex, ColumnIndex: Int;
begin
  Result := False;
  Problem := '';
  if (GRegistry = nil) or not GRegistry.Find(Connection, Path) then
  begin
    Problem := 'la base «' + Connection + '» non è fra quelle di --db';
    Exit;
  end;
  Statement := PspLogInsertSql(Table, Columns);
  Session := TPspDbSession.Create(GRegistry);
  try
    try
      { tutte o nessuna; se qualcosa va storto Finish annulla la transazione rimasta aperta }
      Session.BeginTransaction(Connection);
      for RowIndex := 0 to Rows.Count - 1 do
      begin
        Session.Prepare(Connection, Statement);
        for ColumnIndex := 0 to Columns.Count - 1 do
        begin
          Name := 'v' + IntToStr(ColumnIndex);
          if Rows[RowIndex].IsNull[ColumnIndex] then
            Session.ParamNull(Name)
          else if Columns[ColumnIndex].Timestamp then
            Session.ParamInstant(Name, MakeInstantUnixMillis(StrToInt64(Rows[RowIndex].Values[ColumnIndex])))
          else
            Session.ParamText(Name, Rows[RowIndex].Values[ColumnIndex]);
        end;
        Session.Execute();
      end;
      Session.Commit(Connection);
      Result := True;
    except
      on E: Exception do
        Problem := E.Message;
    end;
  finally
    Session.Finish();
  end;
end;

function PspLogDatabaseProblem: string;
var
  Wanted: TList<TDatabaseAppender>;
  Session: TPspDbSession;
  Index: Int;
  Path, Before: string;
begin
  Result := '';
  Wanted := LogDatabaseAppenders(LogRepository());
  for Index := 0 to Wanted.Count - 1 do
  begin
    Before := '--log-config: l''appender Database ' + Wanted[Index].Name;
    if Wanted[Index].Connection = '' then
      Exit(Before + ' non dice in quale base scrive (connection = NOME, uno di quelli di --db)');
    if (GRegistry = nil) or not GRegistry.Find(Wanted[Index].Connection, Path) then
      Exit(Before + ' scrive nella base «' + Wanted[Index].Connection + '», che non è fra quelle di --db');
    { la tabella c'è, con quelle colonne? Si chiede alla base, senza leggere una riga }
    Session := TPspDbSession.Create(GRegistry);
    try
      try
        Session.Prepare(Wanted[Index].Connection, 'select ' + ColumnNames(Wanted[Index].Columns) + ' from '
          + Wanted[Index].Table + ' where 1 = 0');
        Session.EOF();
      except
        on E: Exception do
          Result := Before + ': la tabella ' + Wanted[Index].Table + ' della base «' + Wanted[Index].Connection
            + '» non si legge con le colonne ' + ColumnNames(Wanted[Index].Columns) + ' (' + E.Message
            + '). La tabella la dichiara il sito, con una migrazione: l''appender non la crea';
      end;
    finally
      Session.Finish();
    end;
    if Result <> '' then
      Exit;
  end;
  { una riga arrivata prima (la tabella nasceva con le migrazioni) può aver messo un appender in
    pausa: da qui riparte subito }
  for Index := 0 to Wanted.Count - 1 do
    Wanted[Index].Reopen();
end;

initialization
  GRegistry := nil;
  GWriter := TPspLogRowWriter.Create();
  { prima che si legga un file dei registri: è da qui che un appender Database prende chi scrive }
  LogDatabaseUse(GWriter);

end.
