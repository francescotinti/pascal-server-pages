{ Il passo 018 delle migrazioni: prima che il file 019 metta alle tabelle le chiavi esterne, i not
  null e l'unique delle tariffe, guarda se le righe che ci sono già li rispettano. Su una base nuova
  non trova nulla; su una base piena:

  - riempie ciò che si può riempire senza cambiare nulla per chi usa il sito, perché le classi
    leggono già così un NULL: una giacenza, un «in vendita» e un «attivo» mancanti diventano 0. Al
    contrario un legame con 0, che non è il numero di nessuna riga, diventa NULL («nessuno»);
  - per tutto il resto (una riga il cui padre non c'è più, un nome che manca, due tariffe uguali) si
    ferma dicendo quali righe sono: che cosa farne lo decide chi ha la base. Non cancella niente.

  È un passo compilato e non un file perché l'SQL non sa fermarsi con un messaggio suo, e perché vale
  uguale sui tre server. Sta da solo prima del file dei vincoli anche per MySQL e MariaDB, dove
  «alter table» si conferma da sé: se qualcosa non va, lo si scopre quando lo schema è ancora intero. }
unit constraintcheck;

interface

uses
  SysUtils, Generics.Collections, basedb.connection, pspmigrate;

type
  TConstraintCheckStep = class(TPspMigrationStep)
  private
    FProblems: TList<String>;
    { Tutti i numeri che la domanda trova sono un guaio: What dice quale, e che numeri sono. }
    procedure Refuse(Connection: TDbConnection; const What, Query: string);
    { Una colonna di legame: 0 diventa NULL se la colonna può restare vuota, e ogni altro numero
      dev'essere quello di una riga del padre. }
    procedure CheckLink(Connection: TDbConnection; const Table, Column, Parent: string; MayBeEmpty: Boolean);
    procedure CheckFilled(Connection: TDbConnection; const Table, Column: string);
  public
    procedure Run(Connection: TDbConnection); override;
  end;

implementation

const
  { quanti numeri scrivere per ogni guaio }
  MaxNamed = 10;

procedure TConstraintCheckStep.Refuse(Connection: TDbConnection; const What, Query: string);
var
  Statement: TDbStatement;
  Found: Int;
  Named: string;
begin
  Found := 0;
  Named := '';
  Statement := Connection.Prepare(Query);
  while Statement.Next() do
  begin
    Found := Found + 1;
    if Found > MaxNamed then
      Continue;
    if Found > 1 then
      Named := Named + ', ';
    Named := Named + Statement.AsText(0);
  end;
  Statement.Close();
  if Found = 0 then
    Exit;
  if Found > MaxNamed then
    Named := Named + ' e altri ' + IntToStr(Found - MaxNamed);
  FProblems.Add(What + ' ' + Named);
end;

procedure TConstraintCheckStep.CheckLink(Connection: TDbConnection; const Table, Column, Parent: string; MayBeEmpty: Boolean);
begin
  if MayBeEmpty then
    Connection.Exec('update ' + Table + ' set ' + Column + ' = null where ' + Column + ' = 0');
  Self.Refuse(Connection, Table + '.' + Column + ' nomina numeri che in ' + Parent + ' non ci sono:',
    'select distinct child.' + Column + ' from ' + Table + ' child left join ' + Parent + ' parent on parent.id = child.' + Column
    + ' where child.' + Column + ' is not null and parent.id is null order by 1');
end;

procedure TConstraintCheckStep.CheckFilled(Connection: TDbConnection; const Table, Column: string);
begin
  Self.Refuse(Connection, Table + '.' + Column + ' manca nelle righe', 'select id from ' + Table + ' where ' + Column + ' is null order by id');
end;

procedure TConstraintCheckStep.Run(Connection: TDbConnection);
var
  Text: string;
  Index: Int;
begin
  FProblems := TList<String>.Create();
  Connection.Exec('update prodotti set giacenza = 0 where giacenza is null');
  Connection.Exec('update prodotti set in_vendita = 0 where in_vendita is null');
  Connection.Exec('update utenti set attivo = 0 where attivo is null');
  Self.CheckLink(Connection, 'prodotti', 'categoria_id', 'categorie', True);
  Self.CheckLink(Connection, 'caratteristiche', 'prodotto_id', 'prodotti', True);
  Self.CheckLink(Connection, 'foto', 'prodotto_id', 'prodotti', True);
  Self.CheckLink(Connection, 'ordini_righe', 'prodotto_id', 'prodotti', True);
  Self.CheckLink(Connection, 'ordini_righe', 'ordine_id', 'ordini', False);
  Self.CheckLink(Connection, 'prodotti_etichette', 'prodotto_id', 'prodotti', False);
  Self.CheckLink(Connection, 'prodotti_etichette', 'etichetta_id', 'etichette', False);
  Self.CheckFilled(Connection, 'categorie', 'slug');
  Self.CheckFilled(Connection, 'categorie', 'nome');
  Self.CheckFilled(Connection, 'prodotti', 'nome');
  Self.CheckFilled(Connection, 'prodotti', 'prezzo');
  Self.CheckFilled(Connection, 'utenti', 'nome');
  Self.CheckFilled(Connection, 'utenti', 'impronta');
  Self.CheckFilled(Connection, 'utenti', 'ruolo');
  Self.CheckFilled(Connection, 'ordini_righe', 'ordine_id');
  Self.Refuse(Connection, 'tariffe con zona e codice di un''altra:',
    'select max(id) from tariffe where zona is not null and codice is not null group by zona, codice having count(*) > 1 order by 1');
  if FProblems.Count = 0 then
    Exit;
  Text := 'righe che i vincoli del file 019 rifiuterebbero, da sistemare a mano prima di riprovare: ';
  for Index := 0 to FProblems.Count - 1 do
  begin
    if Index > 0 then
      Text := Text + '; ';
    Text := Text + FProblems[Index];
  end;
  raise Exception.Create(Text);
end;

end.
