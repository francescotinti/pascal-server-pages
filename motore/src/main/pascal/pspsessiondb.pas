{ Le sessioni in una base di dati (--session-store=db:NOME): la tabella psp_sessions, una riga
  per sessione col suo testo e la scadenza. Più programmi sulla stessa base vedono le stesse
  sessioni, e un riavvio non le perde. Come funziona davanti (lettura a inizio richiesta,
  scrittura a fine richiesta se è cambiata) è scritto in pspsession, TPspSessionBackend. }
unit pspsessiondb;

interface

uses
  SysUtils, basedb.target, pspdb, pspsession;

type
  TPspDbSessionBackend = class(TPspSessionBackend)
  private
    FRegistry: TPspDbRegistry;
    FBase: string;
  public
    { Base è il nome di una base dichiarata con --db. }
    constructor Create(Registry: TPspDbRegistry; const Base: string);
    { Crea la tabella se manca: le sessioni sono del server, non dello schema del sito (come
      psp_migrations), e non passano per le migrazioni. Si chiama all'avvio. }
    procedure Prepare;
    function Load(const Id: string; NowSeconds: Int64; out Text: string): Boolean; override;
    procedure Save(const Id, Text: string; ExpiresAt: Int64); override;
    procedure Remove(const Id: string); override;
    function Purge(NowSeconds: Int64): Int; override;
    { Una riga con quella chiave: l'inserimento riesce una volta sola (chiave primaria). }
    function Claim(const Key: string; ExpiresAt: Int64): Boolean; override;
  end;

{ L'istruzione che crea la tabella: il testo di una sessione può passare i 64 KB, che su MySQL
  sono il tetto di «text». }
function PspSessionTableSql(Kind: TDbKind): string;

implementation

function PspSessionTableSql(Kind: TDbKind): string;
var
  TextType: string;
begin
  if Kind = dkMysql then
    TextType := 'mediumtext'
  else
    TextType := 'text';
  Result := 'create table if not exists psp_sessions (id varchar(32) not null primary key, data ' + TextType
    + ' not null, expires_at bigint not null)';
end;

constructor TPspDbSessionBackend.Create(Registry: TPspDbRegistry; const Base: string);
begin
  inherited Create();
  FRegistry := Registry;
  FBase := Base;
end;

procedure TPspDbSessionBackend.Prepare;
var
  Session: TPspDbSession;
  Path: string;
begin
  if not FRegistry.Find(FBase, Path) then
    raise Exception.Create('sessioni: la base «' + FBase + '» non è fra quelle di --db');
  Session := TPspDbSession.Create(FRegistry);
  try
    Session.Prepare(FBase, PspSessionTableSql(PspParseDbTarget(FBase, Path).Kind));
    Session.Execute();
  finally
    Session.Finish();
  end;
end;

function TPspDbSessionBackend.Load(const Id: string; NowSeconds: Int64; out Text: string): Boolean;
var
  Session: TPspDbSession;
begin
  Text := '';
  Session := TPspDbSession.Create(FRegistry);
  try
    Session.Prepare(FBase, 'select data from psp_sessions where id = :id and expires_at > :adesso');
    Session.ParamText('id', Id);
    Session.ParamInteger('adesso', NowSeconds);
    Result := not Session.EOF();
    if Result then
      Text := Session.Field('data');
  finally
    Session.Finish();
  end;
end;

procedure TPspDbSessionBackend.Save(const Id, Text: string; ExpiresAt: Int64);
var
  Session: TPspDbSession;
  Inserted: Boolean;
begin
  Session := TPspDbSession.Create(FRegistry);
  try
    Session.Prepare(FBase, 'update psp_sessions set data = :dati, expires_at = :scade where id = :id');
    Session.ParamText('dati', Text);
    Session.ParamInteger('scade', ExpiresAt);
    Session.ParamText('id', Id);
    { nessuna riga cambiata: la sessione è nuova, oppure (MySQL) c'è già tale e quale; se un
      altro programma l'ha appena inserita, l'inserimento fallisce e si riscrive sopra }
    Inserted := Session.Execute() > 0;
    if not Inserted then
    begin
    Inserted := True;
    try
      Session.Prepare(FBase, 'insert into psp_sessions (id, data, expires_at) values (:id, :dati, :scade)');
      Session.ParamText('id', Id);
      Session.ParamText('dati', Text);
      Session.ParamInteger('scade', ExpiresAt);
      Session.Execute();
    except
      on E: Exception do
        Inserted := False;
    end;
    end;
    if not Inserted then
    begin
      Session.Prepare(FBase, 'update psp_sessions set data = :dati, expires_at = :scade where id = :id');
      Session.ParamText('dati', Text);
      Session.ParamInteger('scade', ExpiresAt);
      Session.ParamText('id', Id);
      Session.Execute();
    end;
  finally
    Session.Finish();
  end;
end;

procedure TPspDbSessionBackend.Remove(const Id: string);
var
  Session: TPspDbSession;
begin
  Session := TPspDbSession.Create(FRegistry);
  try
    Session.Prepare(FBase, 'delete from psp_sessions where id = :id');
    Session.ParamText('id', Id);
    Session.Execute();
  finally
    Session.Finish();
  end;
end;

function TPspDbSessionBackend.Purge(NowSeconds: Int64): Int;
var
  Session: TPspDbSession;
begin
  Session := TPspDbSession.Create(FRegistry);
  try
    Session.Prepare(FBase, 'delete from psp_sessions where expires_at <= :adesso');
    Session.ParamInteger('adesso', NowSeconds);
    Result := Session.Execute();
  finally
    Session.Finish();
  end;
end;

function TPspDbSessionBackend.Claim(const Key: string; ExpiresAt: Int64): Boolean;
var
  Session: TPspDbSession;
  Problem: string;
begin
  Session := TPspDbSession.Create(FRegistry);
  try
    Problem := '';
    try
      Session.Prepare(FBase, 'insert into psp_sessions (id, data, expires_at) values (:id, :dati, :scade)');
      Session.ParamText('id', Key);
      Session.ParamText('dati', 'once');
      Session.ParamInteger('scade', ExpiresAt);
      Session.Execute();
    except
      on E: Exception do
        Problem := E.Message;
    end;
    Result := Problem = '';
    if not Result then
    begin
      { rifiutato perché c'è già, oppure la base non risponde: nel secondo caso l'errore esce }
      Session.Prepare(FBase, 'select id from psp_sessions where id = :id');
      Session.ParamText('id', Key);
      if Session.EOF() then
        raise Exception.Create(Problem);
    end;
  finally
    Session.Finish();
  end;
end;

end.
