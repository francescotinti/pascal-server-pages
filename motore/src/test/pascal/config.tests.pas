{ Sessioni su file e file di configurazione: gli stessi casi dei test della versione per Free
  Pascal (tests/psptests.pas: SessionsSurviveSaveAndLoad, SessionFileMalformedLoadsNothing,
  ConfigFileBecomesOptions), più il file scritto da quella versione, riletto qui. }
unit Config.Tests;

interface

uses
  blaise.testing, SysUtils, StrUtils, Streams, IO.Files, Generics.Collections, psppaths, pspscript, pspsession, pspconfig, pspdb, pspsessiondb;

type
  TConfigTests = class(TTestCase)
  private
    FFolder: string;
    procedure WriteText(const Name, Text: string);
    function Joined(Args: TList<String>): string;
    function ConfigFailure(const Name: string): string;
    function LoadFailure(const Content: string): string;
  protected
    procedure SetUp; override;
    procedure TearDown; override;
  published
    procedure SessionsSurviveSaveAndLoad;
    procedure TheFileOfTheOtherVersionIsRead;
    procedure ExpiredSessionsAreNeitherSavedNorLoaded;
    procedure SessionsInADatabase;
    procedure CeilingsHoldWhenLoading;
    procedure AMalformedFileLoadsNothing;
    procedure ConfigFileBecomesOptions;
    procedure ConfigFileProblems;
    procedure ArgumentsAreRead;
  end;

implementation

const
  Start = 1000000000;
  GoodId = '0123456789abcdef0123456789abcdef';

procedure TConfigTests.SetUp;
begin
  FFolder := ExcludeTrailingPathDelimiter(GetTempDir()) + '/pspconfig-' + IntToStr(GetProcessID());
  ForceDirectories(FFolder);
end;

procedure TConfigTests.TearDown;
begin
  DeleteTree(FFolder);
end;

procedure TConfigTests.WriteText(const Name, Text: string);
var
  Output: TFileOutputStream;
begin
  Output := TFileOutputStream.Create(FFolder + '/' + Name);
  try
    Output.Write(Pointer(Text), Length(Text));
  finally
    Output.Close();
  end;
end;

function TConfigTests.Joined(Args: TList<String>): string;
var
  Index: Int;
begin
  Result := '';
  for Index := 0 to Args.Count - 1 do
    Result := Result + Args[Index] + '|';
end;

function TConfigTests.ConfigFailure(const Name: string): string;
var
  Args: TList<String>;
begin
  Result := '';
  Args := TList<String>.Create();
  try
    PspReadConfig(FFolder + '/' + Name, Args);
  except
    on E: Exception do
      Result := E.Message;
  end;
  if Result = '' then
    Result := 'nessun errore: ' + Joined(Args);
end;

function TConfigTests.LoadFailure(const Content: string): string;
var
  Store: TPspSessionStore;
begin
  Result := '';
  WriteText('rotto.dat', Content);
  Store := TPspSessionStore.Create();
  Store.ClockOverride := Start;
  try
    Store.LoadFrom(FFolder + '/rotto.dat');
  except
    on E: Exception do
      Result := ReplaceAll(E.Message, FFolder + '/', '');
  end;
  AssertEquals('un file non valido non lascia nulla', 0, Store.Count());
end;

{ Le sessioni nella tabella psp_session_values (--session-store=db:NOME), su SQLite. }
procedure TConfigTests.SessionsInADatabase;
var
  Registry: TPspDbRegistry;
  Backend: TPspDbSessionBackend;
  First, Second: TPspSessionStore;
  SessionId, Token, Problem: string;
begin
  Registry := TPspDbRegistry.Create();
  Registry.Add('prova', FFolder + '/deposito.sqlite');
  Backend := TPspDbSessionBackend.Create(Registry, 'prova');
  Backend.Prepare();
  Backend.Prepare();
  First := TPspSessionStore.Create();
  First.ClockOverride := 1000000000;
  First.Backend := Backend;
  Second := TPspSessionStore.Create();
  Second.ClockOverride := 1000000000;
  Second.Backend := TPspDbSessionBackend.Create(Registry, 'prova');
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
  { una base che non c'è }
  Problem := '';
  try
    TPspDbSessionBackend.Create(Registry, 'manca').Prepare();
  except
    on E: Exception do
      Problem := E.Message;
  end;
  AssertEquals('sessioni: la base «manca» non è fra quelle di --db', Problem);
end;

procedure TConfigTests.SessionsSurviveSaveAndLoad;
var
  Store, Other: TPspSessionStore;
  Id, Second, Token, FileName, Saved: string;
begin
  FileName := FFolder + '/sessioni.dat';
  Store := TPspSessionStore.Create();
  Store.ClockOverride := Start * 1000;
  Id := '';
  Store.Put(Id, 'nome', 'Zoë = "x"' + #10 + 'riga due');
  Store.Put(Id, 'vuoto', '');
  Store.Put(Id, 'conta', PspEncodeStored(PspInteger(7)));
  Store.SetTimeoutMinutes(Id, 7);
  Token := Store.CsrfToken(Id);
  Second := '';
  Store.Put(Second, 'a', 'b');
  Store.SaveTo(FileName);
  Store.SaveTo(FileName);
  AssertTrue('niente file temporaneo rimasto', GetFileKind(FileName + '.tmp', False) = fkNone);
  AssertEquals('permessi 600', 384, GetPermissions(FileName) and 511);
  Saved := PspReadFile(FileName);
  AssertEquals('PSPSESSIONS 1' + #10
    + 'S ' + Id + ' 1000000000 420 ' + Token + ' 3' + #10
    + '6e6f6d65 5a6fc3ab203d202278220a726967612064756' + '5' + #10
    + '76756f746f -' + #10
    + '636f6e7461 016937' + #10
    + 'S ' + Second + ' 1000000000 0 - 1' + #10
    + '61 62' + #10, Saved);
  Other := TPspSessionStore.Create();
  Other.ClockOverride := Start * 1000 + 60000;
  AssertEquals(2, Other.LoadFrom(FileName));
  AssertEquals(2, Other.Count());
  AssertEquals('Zoë = "x"' + #10 + 'riga due', Other.Get(Id, 'nome'));
  AssertEquals('', Other.Get(Id, 'vuoto'));
  AssertEquals(7, Int(PspDecodeStored(Other.Get(Id, 'conta')).IntValue));
  AssertEquals(7, Other.GetTimeoutMinutes(Id));
  AssertTrue('il token dei moduli vale ancora', Other.CheckCsrf(Id, Token));
  AssertEquals('b', Other.Get(Second, 'a'));
  AssertEquals('caricare due volte non duplica', 0, Other.LoadFrom(FileName));
  AssertEquals(2, Other.Count());
  { i byte contati al caricamento sono quelli di chi ha scritto: il tetto vale ancora }
  Other.MaxSessionBytes := Length('nome') + Length('Zoë = "x"' + #10 + 'riga due') + 1 + Length('vuoto') + 1 + Length('conta') + 3 + 1 + 4;
  Other.Put(Id, 'x', '12');
  try
    Other.Put(Id, 'y', '1');
    Fail('oltre il tetto dei byte');
  except
    on E: Exception do
      AssertEquals('Session: troppi dati in sessione', E.Message);
  end;
  { su un file che non si può scrivere }
  try
    Store.SaveTo(FFolder + '/manca/sessioni.dat');
    Fail('cartella inesistente');
  except
    on E: Exception do
      AssertEquals('sessioni: impossibile scrivere ' + FFolder + '/manca/sessioni.dat.tmp', E.Message);
  end;
end;

{ Un file scritto dalla versione per Free Pascal (copiato da un server vero): due sessioni, una
  con token e scadenza propria, valori col loro tipo, righe chiuse da LF. }
procedure TConfigTests.TheFileOfTheOtherVersionIsRead;
var
  Store: TPspSessionStore;
  Id: string;
begin
  Id := 'dbb33a4faacd95b440f8eb3d0cab225f';
  WriteText('fpc.dat', 'PSPSESSIONS 1' + #10
    + 'S ' + Id + ' 1796838491 0 - 5' + #10
    + '6e6f6d65 5a6fc3ab203d2031' + #10
    + '636f6e7461 016937' + #10
    + '7072657a7a6f 016631322e35' + #10
    + '7369 016231' + #10
    + '76756f746f -' + #10
    + 'S ' + GoodId + ' 1796838400 600 ' + Id + ' 0' + #10);
  Store := TPspSessionStore.Create();
  Store.ClockOverride := Int64(1796838491) * 1000 + 5000;
  AssertEquals(2, Store.LoadFrom(FFolder + '/fpc.dat'));
  AssertEquals('Zoë = 1', Store.Get(Id, 'nome'));
  AssertEquals(7, Int(PspDecodeStored(Store.Get(Id, 'conta')).IntValue));
  AssertTrue(PspDecodeStored(Store.Get(Id, 'prezzo')).FloatValue = 12.5);
  AssertTrue(PspDecodeStored(Store.Get(Id, 'si')).IntValue <> 0);
  AssertEquals(10, Store.GetTimeoutMinutes(GoodId));
  AssertTrue(Store.CheckCsrf(GoodId, Id));
  { righe chiuse da CR LF: lo stesso }
  WriteText('crlf.dat', 'PSPSESSIONS 1' + #13#10 + 'S ' + GoodId + ' 1796838400 0 - 1' + #13#10 + '61 62' + #13#10);
  Store := TPspSessionStore.Create();
  Store.ClockOverride := Int64(1796838491) * 1000;
  AssertEquals(1, Store.LoadFrom(FFolder + '/crlf.dat'));
  AssertEquals('b', Store.Get(GoodId, 'a'));
end;

procedure TConfigTests.ExpiredSessionsAreNeitherSavedNorLoaded;
var
  Store, Other: TPspSessionStore;
  Old, Fresh, FileName: string;
begin
  FileName := FFolder + '/sessioni.dat';
  Store := TPspSessionStore.Create();
  Store.ClockOverride := Start * 1000;
  Old := '';
  Store.Put(Old, 'a', 'vecchia');
  Store.ClockOverride := Start * 1000 + 19 * 60000;
  Fresh := '';
  Store.Put(Fresh, 'a', 'nuova');
  { la prima è scaduta (20 minuti), la seconda no }
  Store.ClockOverride := Start * 1000 + 21 * 60000;
  Store.SaveTo(FileName);
  AssertTrue('la scaduta non è nel file', Pos(Old, PspReadFile(FileName)) < 0);
  AssertTrue(Pos(Fresh, PspReadFile(FileName)) >= 0);
  { chi rilegge più tardi non adotta ciò che nel frattempo è scaduto }
  Other := TPspSessionStore.Create();
  Other.ClockOverride := Start * 1000 + 38 * 60000;
  AssertEquals(1, Other.LoadFrom(FileName));
  Other := TPspSessionStore.Create();
  Other.ClockOverride := Start * 1000 + 40 * 60000;
  AssertEquals(0, Other.LoadFrom(FileName));
  AssertEquals(0, Other.Count());
end;

procedure TConfigTests.CeilingsHoldWhenLoading;
var
  Store, Other: TPspSessionStore;
  First, Second, Third, FileName: string;
begin
  FileName := FFolder + '/sessioni.dat';
  Store := TPspSessionStore.Create();
  Store.ClockOverride := Start * 1000;
  First := '';
  Store.Put(First, 'a', 'uno');
  Second := '';
  Store.Put(Second, 'a', DupeString('x', 500));
  Third := '';
  Store.Put(Third, 'a', 'tre');
  Store.SaveTo(FileName);
  { una sessione più grande del tetto si salta; le altre entrano }
  Other := TPspSessionStore.Create();
  Other.ClockOverride := Start * 1000;
  Other.MaxSessionBytes := 100;
  AssertEquals(2, Other.LoadFrom(FileName));
  AssertEquals('', Other.Get(Second, 'a'));
  AssertEquals('tre', Other.Get(Third, 'a'));
  { il tetto al numero di sessioni: entrano le prime }
  Other := TPspSessionStore.Create();
  Other.ClockOverride := Start * 1000;
  Other.MaxSessions := 2;
  AssertEquals(2, Other.LoadFrom(FileName));
  AssertEquals('uno', Other.Get(First, 'a'));
  AssertEquals('', Other.Get(Third, 'a'));
end;

procedure TConfigTests.AMalformedFileLoadsNothing;
begin
  AssertEquals('sessioni: intestazione non riconosciuta in rotto.dat', LoadFailure(''));
  AssertEquals('sessioni: intestazione non riconosciuta in rotto.dat', LoadFailure('altro' + #10));
  AssertEquals('sessioni: riga 2 non valida in rotto.dat', LoadFailure('PSPSESSIONS 1' + #10 + 'S corto 1 0 - 0' + #10));
  AssertEquals('sessioni: file troncato alla riga 2 in rotto.dat',
    LoadFailure('PSPSESSIONS 1' + #10 + 'S ' + GoodId + ' 99999999999 0 - 2' + #10 + '61 62' + #10));
  AssertEquals('sessioni: riga 3 non valida in rotto.dat',
    LoadFailure('PSPSESSIONS 1' + #10 + 'S ' + GoodId + ' 99999999999 0 - 1' + #10 + '6 62' + #10));
  AssertEquals('sessioni: riga 3 non valida in rotto.dat',
    LoadFailure('PSPSESSIONS 1' + #10 + 'S ' + GoodId + ' 99999999999 0 - 1' + #10 + 'zz 62' + #10));
  AssertEquals('sessioni: riga 3 non valida in rotto.dat',
    LoadFailure('PSPSESSIONS 1' + #10 + 'S ' + GoodId + ' 99999999999 0 - 1' + #10 + '6162' + #10));
  { una sessione buona seguita da una rotta: non si carica nemmeno la buona }
  AssertEquals('sessioni: riga 3 non valida in rotto.dat',
    LoadFailure('PSPSESSIONS 1' + #10 + 'S ' + GoodId + ' 99999999999 0 - 0' + #10 + 'S ../etc 1 0 - 0' + #10));
  { numeri che non sono numeri, pezzi in più, un token che non è un token }
  AssertEquals('sessioni: riga 2 non valida in rotto.dat', LoadFailure('PSPSESSIONS 1' + #10 + 'S ' + GoodId + ' ieri 0 - 0' + #10));
  AssertEquals('sessioni: riga 2 non valida in rotto.dat', LoadFailure('PSPSESSIONS 1' + #10 + 'S ' + GoodId + ' 1 0 - 0 9' + #10));
  AssertEquals('sessioni: riga 2 non valida in rotto.dat', LoadFailure('PSPSESSIONS 1' + #10 + 'S ' + GoodId + ' 1 0 token 0' + #10));
  AssertEquals('sessioni: file troncato alla riga 2 in rotto.dat', LoadFailure('PSPSESSIONS 1' + #10 + 'S ' + GoodId + ' 1 0 - -1' + #10));
end;

procedure TConfigTests.ConfigFileBecomesOptions;
var
  Args: TList<String>;
begin
  WriteText('psp.ini', '; commento' + #10 + '[altro]' + #10 + 'port = 1' + #10 + '[psp]' + #10 + 'Port = 8123' + #10 + 'dev = 1' + #10
    + 'quiet = no' + #10 + 'trust-proxy = true' + #10 + 'log = /var/log/x y.log' + #10);
  Args := TList<String>.Create();
  PspReadConfig(FFolder + '/psp.ini', Args);
  AssertEquals('--port=8123|--dev|--trust-proxy|--log=/var/log/x y.log|', Joined(Args));
  { le basi di dati prima del resto, una riga per base; righe vuote, CR LF, sezioni in maiuscolo }
  WriteText('basi.ini', '[PSP]' + #13#10 + 'root=/srv/sito' + #13#10 + #13#10 + '  [db]  ' + #13#10 + 'negozio = /var/lib/psp/negozio.sqlite'
    + #13#10 + 'Altra=dati.sqlite' + #13#10 + '[psp]' + #13#10 + 'public-url = https://sito.example/?a=b' + #13#10 + 'dev=SI');
  Args := TList<String>.Create();
  Args.Add('--prima');
  PspReadConfig(FFolder + '/basi.ini', Args);
  AssertEquals('--prima|--db=negozio=/var/lib/psp/negozio.sqlite|--db=Altra=dati.sqlite|--root=/srv/sito|--public-url=https://sito.example/?a=b|--dev|',
    Joined(Args));
  { di una voce ripetuta vale la prima; fuori da ogni sezione non vale nulla }
  WriteText('doppia.ini', 'port = 1' + #10 + '[psp]' + #10 + 'port = 8001' + #10 + 'PORT = 8002' + #10 + 'dev = 0' + #10 + 'dev = 1' + #10);
  Args := TList<String>.Create();
  PspReadConfig(FFolder + '/doppia.ini', Args);
  AssertEquals('--port=8001|', Joined(Args));
  { le migrazioni: una riga per base, come [db]; le due bandiere }
  WriteText('migra.ini', '[db]' + #10 + 'negozio = /var/lib/psp/negozio.sqlite' + #10 + '[migrations]' + #10
    + 'negozio = /srv/sito/migrazioni' + #10 + '[psp]' + #10 + 'no-migrate = 1' + #10 + 'migrate-status = 0' + #10);
  Args := TList<String>.Create();
  PspReadConfig(FFolder + '/migra.ini', Args);
  AssertEquals('--db=negozio=/var/lib/psp/negozio.sqlite|--migrations=negozio=/srv/sito/migrazioni|--no-migrate|', Joined(Args));
end;

procedure TConfigTests.ConfigFileProblems;
begin
  WriteText('rotto.ini', '[psp]' + #10 + 'dev = forse' + #10);
  AssertEquals('Configurazione: dev vuole 1 o 0, trovato "forse"', ConfigFailure('rotto.ini'));
  AssertEquals('File di configurazione inesistente: ' + FFolder + '/manca.ini', ConfigFailure('manca.ini'));
  WriteText('annidato.ini', '[psp]' + #10 + 'config = altro.ini' + #10);
  AssertEquals('Configurazione: "config" non è ammessa dentro il file', ConfigFailure('annidato.ini'));
  { una cartella non è un file }
  AssertEquals('File di configurazione inesistente: ' + FFolder + '/.', ConfigFailure('.'));
end;

procedure TConfigTests.ArgumentsAreRead;
var
  Args: TList<String>;
begin
  Args := TList<String>.Create();
  Args.Add('--port=8001');
  Args.Add('--dev');
  Args.Add('--port=8002');
  Args.Add('--log=');
  Args.Add('--public-url=https://sito.example/?a=b');
  AssertEquals('vince l''ultima', '8002', PspArgValue(Args, 'port', '8080'));
  AssertEquals('8080', PspArgValue(Args, 'por', '8080'));
  AssertEquals('', PspArgValue(Args, 'log', 'x'));
  AssertEquals('https://sito.example/?a=b', PspArgValue(Args, 'public-url', ''));
  AssertTrue(PspArgFlag(Args, 'dev'));
  AssertFalse(PspArgFlag(Args, 'port'));
  AssertFalse(PspArgFlag(Args, 'de'));
  AssertEquals('port', PspArgName('--port=8001'));
  AssertEquals('dev', PspArgName('--dev'));
  AssertEquals('', PspArgName('-dev'));
  AssertEquals('', PspArgName('dev'));
  AssertTrue(PspIsFlagName('trust-proxy'));
  AssertTrue(PspIsFlagName('compress'));
  AssertFalse(PspIsFlagName('port'));
  AssertTrue(PspUrlHasPassword('postgres://utente:parola@host/base'));
  AssertTrue(PspUrlHasPassword('--db=x=mysql://u:p@h:3306/b'));
  AssertFalse(PspUrlHasPassword('postgres://utente@host:5432/base'));
  AssertFalse(PspUrlHasPassword('postgres://host:5432/base'));
  AssertFalse(PspUrlHasPassword('/var/lib/a:b@c.sqlite'));
end;

initialization
  RegisterTest(TConfigTests);

end.
