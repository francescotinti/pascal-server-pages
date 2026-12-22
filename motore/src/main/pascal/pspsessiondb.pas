{ Le sessioni in una base di dati (--session-store=db:NOME): la tabella psp_session_values, una
  riga per ogni valore di ogni sessione. Più programmi sulla stessa base vedono le stesse
  sessioni, e un riavvio non le perde. Come funziona davanti (lettura a inizio richiesta,
  scrittura a fine richiesta di ciò che è cambiato) è scritto in pspsession, alla classe
  del deposito esterno.
  Una riga: id della sessione, name (l'impronta della chiave del campo: lunghezza fissa,
  qualunque nome abbia il valore), data (chiave e testo in esadecimale, separati da uno
  spazio: nessun byte può dare fastidio alla base), expires_at (la stessa su tutte le righe
  della sessione). }
unit pspsessiondb;

interface

uses
  SysUtils, StrUtils, Generics.Collections, basedb.target, psppassword, pspdb, pspsession;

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
    function Load(const Id: string; NowSeconds: Int64; Keys, Texts: TList<String>): Boolean; override;
    { In una transazione: i campi dati si riscrivono (via la riga, poi di nuovo), quelli tolti
      si tolgono, la scadenza si sposta su tutte le righe. }
    procedure Save(const Id: string; Keys, Texts, Removed: TList<String>; ExpiresAt: Int64); override;
    procedure Remove(const Id: string); override;
    function Purge(NowSeconds: Int64): Int; override;
    { Una riga con quella chiave: l'inserimento riesce una volta sola (chiave primaria). }
    function Claim(const Key: string; ExpiresAt: Int64): Boolean; override;
  end;

{ L'istruzione che crea la tabella: un valore può passare i 64 KB, che su MySQL sono il tetto
  di «text». }
function PspSessionTableSql(Kind: TDbKind): string;

implementation

const
  ClaimName = 'once';
  HexDigits = '0123456789abcdef';

{ In esadecimale e ritorno, in un passaggio solo (un valore può essere di decine di KB). }
function HexOf(const Text: string): string;
var
  Builder: TStringBuilder;
  Position, Code: Int;
begin
  Builder := TStringBuilder.Create();
  for Position := 0 to Length(Text) - 1 do
  begin
    Code := Text[Position];
    Builder.Append(Copy(HexDigits, Code shr 4, 1));
    Builder.Append(Copy(HexDigits, Code and 15, 1));
  end;
  Result := Builder.ToString();
end;

function HexDigitValue(Code: Int): Int;
begin
  if (Code >= 48) and (Code <= 57) then
    Result := Code - 48
  else if (Code >= 97) and (Code <= 102) then
    Result := Code - 87
  else
    Result := -1;
end;

function FromHexText(const Text: string; out Bytes: string): Boolean;
var
  Builder: TStringBuilder;
  Position, High, Low: Int;
begin
  Bytes := '';
  Result := Length(Text) mod 2 = 0;
  if not Result then
    Exit;
  Builder := TStringBuilder.Create();
  Position := 0;
  while Result and (Position < Length(Text)) do
  begin
    High := HexDigitValue(Text[Position]);
    Low := HexDigitValue(Text[Position + 1]);
    if (High < 0) or (Low < 0) then
      Result := False
    else
      Builder.Append(Chr(High * 16 + Low));
    Position := Position + 2;
  end;
  if Result then
    Bytes := Builder.ToString();
end;

function PspSessionTableSql(Kind: TDbKind): string;
var
  TextType: string;
begin
  if Kind = dkMysql then
    TextType := 'mediumtext'
  else
    TextType := 'text';
  Result := 'create table if not exists psp_session_values (id varchar(32) not null, name varchar(64) not null, data '
    + TextType + ' not null, expires_at bigint not null, primary key (id, name))';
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

function TPspDbSessionBackend.Load(const Id: string; NowSeconds: Int64; Keys, Texts: TList<String>): Boolean;
var
  Session: TPspDbSession;
  Row, Key, Text, Rest: string;
  Space: Int;
  Good: Boolean;
begin
  Session := TPspDbSession.Create(FRegistry);
  try
    Session.Prepare(FBase, 'select data from psp_session_values where id = :id and expires_at > :adesso');
    Session.ParamText('id', Id);
    Session.ParamInteger('adesso', NowSeconds);
    while not Session.EOF() do
    begin
      Row := Session.Field('data');
      Space := Pos(' ', Row);
      { una riga che non si legge (una prenotazione, o un guasto) si salta }
      if Space > 0 then
      begin
        Key := '';
        Text := '';
        Rest := Copy(Row, Space + 1, Length(Row) - Space - 1);
        Good := FromHexText(Copy(Row, 0, Space), Key) and FromHexText(Rest, Text);
        if Good then
        begin
          Keys.Add(Key);
          Texts.Add(Text);
        end;
      end;
      Session.Next();
    end;
    Result := Keys.Count > 0;
  finally
    Session.Finish();
  end;
end;

procedure TPspDbSessionBackend.Save(const Id: string; Keys, Texts, Removed: TList<String>; ExpiresAt: Int64);
var
  Session: TPspDbSession;
  Index: Int;
begin
  Session := TPspDbSession.Create(FRegistry);
  try
    { se qualcosa va storto Finish annulla la transazione rimasta aperta }
    Session.BeginTransaction(FBase);
    for Index := 0 to Keys.Count - 1 do
    begin
      Session.Prepare(FBase, 'delete from psp_session_values where id = :id and name = :nome');
      Session.ParamText('id', Id);
      Session.ParamText('nome', PspTokenHash(Keys[Index]));
      Session.Execute();
      Session.Prepare(FBase, 'insert into psp_session_values (id, name, data, expires_at) values (:id, :nome, :dati, :scade)');
      Session.ParamText('id', Id);
      Session.ParamText('nome', PspTokenHash(Keys[Index]));
      Session.ParamText('dati', HexOf(Keys[Index]) + ' ' + HexOf(Texts[Index]));
      Session.ParamInteger('scade', ExpiresAt);
      Session.Execute();
    end;
    for Index := 0 to Removed.Count - 1 do
    begin
      Session.Prepare(FBase, 'delete from psp_session_values where id = :id and name = :nome');
      Session.ParamText('id', Id);
      Session.ParamText('nome', PspTokenHash(Removed[Index]));
      Session.Execute();
    end;
    Session.Prepare(FBase, 'update psp_session_values set expires_at = :scade where id = :id');
    Session.ParamInteger('scade', ExpiresAt);
    Session.ParamText('id', Id);
    Session.Execute();
    Session.Commit(FBase);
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
    Session.Prepare(FBase, 'delete from psp_session_values where id = :id');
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
    Session.Prepare(FBase, 'delete from psp_session_values where expires_at <= :adesso');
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
      Session.Prepare(FBase, 'insert into psp_session_values (id, name, data, expires_at) values (:id, :nome, :dati, :scade)');
      Session.ParamText('id', Key);
      Session.ParamText('nome', ClaimName);
      Session.ParamText('dati', ClaimName);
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
      Session.Prepare(FBase, 'select id from psp_session_values where id = :id and name = :nome');
      Session.ParamText('id', Key);
      Session.ParamText('nome', ClaimName);
      if Session.EOF() then
        raise Exception.Create(Problem);
    end;
  finally
    Session.Finish();
  end;
end;

end.
