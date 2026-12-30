{ Gli oggetti del sito nelle pagine (pspbean) e il generatore del loro collegamento (pspbeangen).
  Gli oggetti di prova sono in testbeans.pas; si registrano qui, all'avvio del programma di prova,
  perché dopo la prima pagina eseguita il registro non accetta più nulla. }
unit Beans.Tests;

interface

uses
  blaise.testing, SysUtils, StrUtils, Streams, IO.Files, Generics.Collections, psppaths, pspscript, pspengine,
  psptranslate, pspbean, pspbeangen, pspjson, pspform, pspdate, DateUtils, testbeans, testbeansgen;

type
  TBeanTests = class(TTestCase)
  private
    FRoot: string;
    FEngine: TPspEngine;
    FResponse: TPspPageResponse;
    { ogni pagina ha un nome suo: due con lo stesso nome e la stessa lunghezza, scritte nello
      stesso secondo, per la cache sarebbero la stessa }
    FPages: Int;
    function Page(const Source: string): string;
    function PageWith(const Source, QueryValue, FormValue, Cookies: string): string;
    function ErrorOf(const Source: string): string;
    function Generated(const Text: string): string;
    function TestFile(const Name: string): string;
  protected
    procedure SetUp; override;
    procedure TearDown; override;
  published
    procedure TheGeneratedUnitIsCurrent;
    procedure PagesUseSiteObjects;
    procedure ANewObjectForEachPageAndOneShared;
    procedure ObjectsReturnedByObjects;
    procedure ErrorsOfTheObjectAreErrorsOfThePage;
    procedure TheObjectSeesThePage;
    procedure RegistrationsAreChecked;
    procedure WhatTheGeneratorReads;
    procedure WhatTheGeneratorRefuses;
    procedure StoredButNotShown;
    procedure TransactionalMethods;
  end;

implementation

var
  GShared: TContatore;

procedure TBeanTests.SetUp;
var
  Base: string;
begin
  Base := ExcludeTrailingPathDelimiter(GetTempDir()) + '/pspbeans-' + IntToStr(GetProcessID());
  ForceDirectories(Base + '/root');
  FRoot := PspRealPath(Base + '/root');
  FEngine := TPspEngine.Create(FRoot);
  FResponse := nil;
  FPages := 0;
end;

procedure TBeanTests.TearDown;
begin
  DeleteTree(ExtractFileDir(FRoot));
end;

function TBeanTests.PageWith(const Source, QueryValue, FormValue, Cookies: string): string;
var
  Request: TPspPageRequest;
  Output: TFileOutputStream;
  Name: string;
begin
  FPages := FPages + 1;
  Name := 'pagina' + IntToStr(FPages) + '.psp';
  Output := TFileOutputStream.Create(FRoot + '/' + Name);
  if Source <> '' then
    Output.Write(Pointer(Source), Length(Source));
  Output.Close();
  Request := TPspPageRequest.Create();
  Request.Method := 'GET';
  Request.Path := '/' + Name;
  if QueryValue <> '' then
    Request.Query.Add('campo', QueryValue);
  if FormValue <> '' then
  begin
    Request.Method := 'POST';
    Request.Form.Add('campo', FormValue);
    Request.Form.Add('x', FormValue);
  end;
  if Cookies <> '' then
    Request.Cookies.Add('campo', Cookies);
  FResponse := TPspPageResponse.Create();
  FEngine.Render(FRoot + '/' + Name, Request, FResponse);
  Result := FResponse.Body;
end;

function TBeanTests.Page(const Source: string): string;
begin
  Result := PageWith(Source, '', '', '');
end;

function TBeanTests.ErrorOf(const Source: string): string;
begin
  Result := '';
  try
    Page(Source);
  except
    on E: EPspError do
      Result := E.Message;
  end;
end;

{ Ciò che il generatore dice di un'unità: 'ok' o il motivo del rifiuto. }
function TBeanTests.Generated(const Text: string): string;
var
  Sources: TList<TPspBeanSource>;
  Source: TPspBeanSource;
  Output: string;
begin
  Sources := TList<TPspBeanSource>.Create();
  Source := TPspBeanSource.Create();
  Source.FileName := 'sito.pas';
  Source.Text := Text;
  Sources.Add(Source);
  if PspGenerateBeans(Sources, 'sitobeans', Output, Result) then
    Result := 'ok';
end;

function TBeanTests.TestFile(const Name: string): string;
begin
  Result := PspReadFile('src/test/pascal/' + Name);
  if Result = '' then
    Result := PspReadFile('../src/test/pascal/' + Name);
  if Result = '' then
    Result := PspReadFile('../../src/test/pascal/' + Name);
  if Result = '' then
    Result := PspReadFile('motore/src/test/pascal/' + Name);
  AssertTrue('src/test/pascal/' + Name + ' non si legge', Result <> '');
end;

{ testbeansgen.pas è in archivio: dev'essere ciò che il generatore scrive oggi da testbeans.pas.
  Se fallisce: tools/pspbeans --unit=testbeansgen --output=src/test/pascal/testbeansgen.pas
  src/test/pascal/testbeans.pas }
procedure TBeanTests.TheGeneratedUnitIsCurrent;
var
  Sources: TList<TPspBeanSource>;
  Source: TPspBeanSource;
  Output, Problem: string;
begin
  Sources := TList<TPspBeanSource>.Create();
  Source := TPspBeanSource.Create();
  Source.FileName := 'testbeans.pas';
  Source.Text := TestFile('testbeans.pas');
  Sources.Add(Source);
  AssertTrue(PspGenerateBeans(Sources, 'testbeansgen', Output, Problem));
  AssertEquals('', Problem);
  AssertTrue('testbeansgen.pas va rifatta col generatore', Output = TestFile('testbeansgen.pas'));
end;

procedure TBeanTests.PagesUseSiteObjects;
begin
  AssertEquals('Ciao, Ada!|1.5|2|True|5000000000|n=6|n=3',
    Page('<% PuntoDiProva.Nome := ''Ada''; PuntoDiProva.Sposta(1.5, 2); PuntoDiProva.Attivo := True; '
      + 'PuntoDiProva.Grande := 5000000000; %><%= PuntoDiProva.Saluto %>|<%= PuntoDiProva.Ascissa %>|<%= PuntoDiProva.Ordinata %>|'
      + '<%= PuntoDiProva.Attivo %>|<%= PuntoDiProva.Grande %>|<%= PuntoDiProva.Somma(1, 2, ''n='', True) %>|'
      + '<%= PuntoDiProva.Somma(1, 2, ''n='', False) %>'));
  { i nomi dei membri, come tutto in Pascal, non distinguono le maiuscole }
  AssertEquals('Ciao, !', Page('<%= puntodiprova.SALUTO %>'));
  { una proprietà con write si assegna; un intero vale dove serve un reale }
  AssertEquals('7', Page('<% PuntoDiProva.Ascissa := 7; %><%= PuntoDiProva.Ascissa %>'));
  { le date di Blaise: proprietà che si assegnano e si leggono coi loro campi e metodi, parametri, risultati }
  AssertEquals('2026-12-19|19|2026-12-20|13|2026-12-19T18:05:00|08:30:00|3600',
    Page('<% ScadenzaDiProva.Giorno := MakeDate(2026, 12, 19); ScadenzaDiProva.Alle := MakeTime(8, 30, 0); '
      + 'ScadenzaDiProva.Visto := MakeInstantUnix(0); %><%= ScadenzaDiProva.Giorno.ToString() %>|<%= ScadenzaDiProva.Giorno.Day %>|'
      + '<%= ScadenzaDiProva.Domani.ToString() %>|<%= ScadenzaDiProva.GiorniA(MakeDate(2027, 1, 1)) %>|'
      + '<%= ScadenzaDiProva.Insieme(ScadenzaDiProva.Giorno, MakeTime(18, 5, 0)).ToString() %>|<%= ScadenzaDiProva.Alle.ToString() %>|'
      + '<%= ScadenzaDiProva.UnOraDopo(ScadenzaDiProva.Visto).ToUnixSeconds() %>'));
  AssertTrue(Pos('property Giorno: TDate read write;', PspBeans().Declarations('TScadenza')) >= 0);
  AssertTrue('un testo non è una data', ErrorOf('<% ScadenzaDiProva.Giorno := ''2026-12-19''; %>') <> '');
  AssertTrue('un''ora non è una data', ErrorOf('<% ScadenzaDiProva.Giorno := MakeTime(1, 2, 3); %>') <> '');
  { le dichiarazioni che le pagine vedono }
  AssertTrue(Pos('procedure Sposta(DeltaAscissa: Float64; DeltaOrdinata: Float64);', PspBeans().Declarations('TPunto')) >= 0);
  AssertTrue(Pos('property Ordinata: Float64 read;', PspBeans().Declarations('TPunto')) >= 0);
  AssertTrue(Pos('property Nome: string read write;', PspBeans().Declarations('tpunto')) >= 0);
  AssertTrue(Pos('Segreto', PspBeans().Declarations('TPunto')) < 0);
end;

procedure TBeanTests.ANewObjectForEachPageAndOneShared;
var
  First: Int;
begin
  AssertEquals('[Ada]', Page('<% PuntoDiProva.Nome := ''Ada''; %>[<%= PuntoDiProva.Nome %>]'));
  { un'altra pagina: l'oggetto «per pagina» è nuovo }
  AssertEquals('[]', Page('[<%= PuntoDiProva.Nome %>]'));
  { quello condiviso è lo stesso, anche per un altro motore }
  First := StrToIntDef(Page('<%= ContatoreDiProva.Avanti %>'), -1);
  AssertTrue(First >= 1);
  AssertEquals(IntToStr(First + 1), Page('<%= ContatoreDiProva.Avanti %>'));
  AssertEquals(IntToStr(First + 1), Page('<%= ContatoreDiProva.Valore %>'));
  AssertEquals(First + 1, GShared.Valore);
end;

procedure TBeanTests.ObjectsReturnedByObjects;
begin
  AssertEquals('2|Ada (copia)|Ciao, Ada (copia)!|nil',
    Page('<%! var Altro: TPunto; %><% PuntoDiProva.Nome := ''Ada''; PuntoDiProva.Sposta(3, 4); Altro := PuntoDiProva.Copia; '
      + 'Altro.Sposta(1, 1); %><%= Altro.Distanza(PuntoDiProva) %>|<%= Altro.Nome %>|<%= Altro.Saluto %>|'
      + '<% Altro := PuntoDiProva.Nessuno; if Altro = nil then Write(''nil''); %>'));
  { due variabili sono uguali se tengono lo stesso oggetto }
  AssertEquals('True False True',
    Page('<%! var Uno, Due: TPunto; %><% Uno := PuntoDiProva.Copia; Due := Uno; %><%= Uno = Due %> <%= Uno = PuntoDiProva %> <%= Uno <> nil %>'));
  { un oggetto restituito vede la pagina come chi lo ha restituito }
  AssertEquals('v|||GET', PageWith('<%! var Altro: TPunto; %><% Altro := PuntoDiProva.Copia; %><%= Altro.DallaPagina(''campo'') %>',
    'v', '', ''));
  { nil passato a un metodo arriva come nil; un metodo chiamato su nil è un errore della pagina }
  AssertTrue(Pos('manca l''altro punto', ErrorOf('<%= PuntoDiProva.Distanza(PuntoDiProva.Nessuno) %>')) >= 0);
  AssertTrue(Pos('il punto vuole un oggetto', ErrorOf('<%! var Altro: TPunto; %><% Altro := PuntoDiProva.Nessuno; %><%= Altro.Nome %>')) >= 0);
  { un oggetto di un'altra classe non passa per un TPunto }
  AssertTrue(Pos('dev''essere un oggetto TPunto', ErrorOf('<%= PuntoDiProva.Distanza(ContatoreDiProva) %>')) >= 0);
end;

procedure TBeanTests.ErrorsOfTheObjectAreErrorsOfThePage;
var
  Message: string;
begin
  Message := ErrorOf('riga uno' + #10 + '<% PuntoDiProva.Fallisce(''qualcosa non va''); %>');
  AssertTrue(Message, Pos('qualcosa non va', Message) >= 0);
  AssertTrue(Message, Pos('.psp(2,', Message) >= 0);
  { la pagina può prenderlo }
  AssertEquals('preso', Page('<% try PuntoDiProva.Fallisce(''x''); except Write(''preso''); end; %>'));
  AssertTrue(Pos('TPunto.Ordinata non si assegna', ErrorOf('<% PuntoDiProva.Ordinata := 1; %>')) >= 0);
  AssertTrue(Pos('TPunto.Sposta: attesi 2 argomenti, trovati 1', ErrorOf('<% PuntoDiProva.Sposta(1); %>')) >= 0);
  AssertTrue(Pos('TPunto.Sposta: l''argomento 2 dev''essere un numero', ErrorOf('<% PuntoDiProva.Sposta(1, ''a''); %>')) >= 0);
  AssertTrue(Pos('TPunto.Somma: l''argomento 1 dev''essere un intero', ErrorOf('<%= PuntoDiProva.Somma(''a'', 2, ''n'', True) %>')) >= 0);
  AssertTrue(Pos('TPunto.Somma: l''argomento 4 dev''essere un booleano', ErrorOf('<%= PuntoDiProva.Somma(1, 2, ''n'', 3) %>')) >= 0);
  { ciò che non è published per le pagine non esiste }
  AssertTrue(ErrorOf('<%= PuntoDiProva.Segreto %>') <> '');
  AssertTrue(ErrorOf('<%= PuntoDiProva.FNome %>') <> '');
end;

procedure TBeanTests.TheObjectSeesThePage;
begin
  AssertEquals('q|||GET', PageWith('<%= PuntoDiProva.DallaPagina(''campo'') %>', 'q', '', ''));
  AssertEquals('q|f|c|POST', PageWith('<%= PuntoDiProva.DallaPagina(''campo'') %>', 'q', 'f', 'c'));
  { la sessione è quella della pagina: ciò che l'oggetto scrive, la pagina lo legge, e viceversa }
  AssertEquals('[]valore|valore|da pagina', Page('[<%= PuntoDiProva.DaSessione(''k'') %>]<% PuntoDiProva.InSessione(''k'', ''valore''); %>'
    + '<%= PuntoDiProva.DaSessione(''k'') %>|<%= Session[''k''] %>|<% Session[''j''] := ''da pagina''; %><%= PuntoDiProva.DaSessione(''j'') %>'));
  AssertEquals('aprire la sessione manda il cookie', 1, FResponse.CookieLines.Count);
  AssertTrue(Pos('PSPSESSIONID=', FResponse.CookieLines[0]) >= 0);
  { un oggetto delle classi di una pagina, messo in sessione, lo rilegge solo una pagina }
  AssertTrue(Pos('lo legge solo una pagina', ErrorOf('<%! type TUno = class end; %><% Session[''o''] := TUno.Create; %>'
    + '<%= PuntoDiProva.DaSessione(''o'') %>')) >= 0);
  { un oggetto condiviso non vede la pagina }
  AssertTrue(Pos('non sta rispondendo a una pagina', ErrorOf('<%= ContatoreDiProva.Modulo %>')) >= 0);
end;

procedure TBeanTests.RegistrationsAreChecked;
var
  Registry: TPspBeanRegistry;

  function Refused(const Name, TypeName: string): string;
  begin
    Result := '';
    try
      Registry.Add(Name, TypeName);
    except
      on E: Exception do
        Result := E.Message;
    end;
  end;

begin
  Registry := TPspBeanRegistry.Create();
  Registry.Provide(PspBeans().FindClass('TPunto'));
  { una classe si trova col nome com'è scritto e con qualunque altra grafia; una che non c'è è nil }
  AssertTrue(Registry.FindClass('TPunto') = PspBeans().FindClass('TPunto'));
  AssertTrue(Registry.FindClass('tpunto') = PspBeans().FindClass('TPunto'));
  AssertTrue(Registry.FindClass('TPUNTO') = PspBeans().FindClass('TPunto'));
  AssertTrue(Registry.FindClass('TPunt') = nil);
  AssertTrue(Registry.FindClass('') = nil);
  AssertEquals('', Refused('Punto', 'TPunto'));
  AssertEquals(1, Registry.VariableCount());
  AssertTrue(Pos('già registrato', Refused('punto', 'TPunto')) >= 0);
  AssertTrue(Pos('già di un oggetto delle pagine', Refused('Request', 'TPunto')) >= 0);
  AssertTrue(Pos('già di un oggetto delle pagine', Refused('db', 'TPunto')) >= 0);
  AssertTrue(Pos('non è un nome di variabile', Refused('un punto', 'TPunto')) >= 0);
  AssertTrue(Pos('non è un nome di variabile', Refused('1Punto', 'TPunto')) >= 0);
  AssertTrue(Pos('manca il nome', Refused('', 'TPunto')) >= 0);
  AssertTrue(Pos('la classe TManca non è fra quelle descritte dal generatore', Refused('Altro', 'TManca')) >= 0);
  Registry.Seal();
  AssertTrue(Pos('prima di avviare il server', Refused('Dopo', 'TPunto')) >= 0);
  AssertEquals(1, Registry.VariableCount());
  AssertEquals(1, Registry.TypeNameCount());
  AssertEquals('TPunto', Registry.TypeNameAt(0));
end;

const
  UnitStart = 'unit sito;' + #10 + 'interface' + #10 + 'uses pspbean;' + #10 + 'type' + #10;
  UnitEnd = 'implementation' + #10 + 'end.' + #10;

procedure TBeanTests.WhatTheGeneratorReads;
var
  Sources: TList<TPspBeanSource>;
  Source: TPspBeanSource;
  Output, Problem: string;
begin
  { commenti, attributi, sezioni, direttive, campi di tipi qualunque fuori da published }
  Sources := TList<TPspBeanSource>.Create();
  Source := TPspBeanSource.Create();
  Source.FileName := 'sito.pas';
  Source.Text := UnitStart
    + '  TAltro = class' + #10 + '  published' + #10 + '    procedure NonDelSito(var Cosa: Pointer);' + #10 + '  end;' + #10
    + '  TDopo = class;' + #10
    + '  { un commento con published dentro }' + #10
    + '  TUno = class(TPspBean) // published' + #10
    + '  private' + #10 + '    [Unretained] FAltro: TAltro;' + #10 + '    FLista: TList<String>;' + #10
    + '    procedure Interna(var Testo: string; out Numero: Int);' + #10
    + '  strict protected' + #10 + '    function Protetta: Pointer; virtual; abstract;' + #10
    + '  public' + #10 + '    constructor Create; override;' + #10 + '    property Lista: TList<String> read FLista;' + #10
    + '  published' + #10 + '    (* anche questo è un commento *)' + #10
    + '    function Fai(const Primo, Secondo: string; Terzo: Int): TDopo; virtual;' + #10
    + '    procedure Niente; virtual; abstract;' + #10
    + '    property Conto: Int read FConto write SetConto;' + #10
    + '  end;' + #10
    + '  TDopo = class(TUno)' + #10 + '  published' + #10 + '    function Fai(const Primo, Secondo: string; Terzo: Int): TDopo; override;' + #10
    + '    function Nuovo: Boolean;' + #10 + '  end;' + #10
    + UnitEnd;
  Sources.Add(Source);
  AssertTrue(PspGenerateBeans(Sources, 'sitobeans', Output, Problem));
  AssertEquals('', Problem);
  AssertTrue(Pos('unit sitobeans;', Output) >= 0);
  AssertTrue(Pos('pspbean, sito;', Output) >= 0);
  { TAltro non deriva da TPspBean: non c'è }
  AssertTrue(Pos('TAltro_Object', Output) < 0);
  AssertTrue(Pos(''' fai niente conto ''', Output) >= 0);
  { TDopo eredita Niente e Conto, e ha la sua Fai una volta sola }
  AssertTrue(Pos(''' fai nuovo niente conto ''', Output) >= 0);
  AssertTrue(Pos('Target.Fai(PspBeanText(Args, 0, ''TUno.Fai''), PspBeanText(Args, 1, ''TUno.Fai''), Int(PspBeanInteger(Args, 2, ''TUno.Fai'')))', Output) >= 0);
  AssertTrue(Pos('PspBeans().Provide(TUno_Class.Create());', Output) >= 0);
  AssertTrue(Pos('PspBeans().Provide(TDopo_Class.Create());', Output) >= 0);
end;

procedure TBeanTests.WhatTheGeneratorRefuses;
const
  Start = UnitStart + '  TUno = class(TPspBean)' + #10 + '  published' + #10;
  Finish = '  end;' + #10 + UnitEnd;
begin
  AssertEquals('ok', Generated(Start + '    function Va: Int;' + #10 + Finish));
  { un tipo enumerato dell'unità è ammesso: proprietà, parametri, risultati }
  AssertEquals('ok', Generated(UnitStart + '  TTinta = (rosso, verde);' + #10 + '  TTono = enum chiaro = (''Chiaro''), scuro end;' + #10
    + '  TUno = class(TPspBean)' + #10 + '  published' + #10 + '    function Va(Tinta: TTinta): TTono;' + #10 + '    property Tinta: TTinta read FTinta write FTinta;' + #10 + Finish));
  AssertEquals('sito.pas: TUno.Va: il tipo «Pointer» non è ammesso (interi, Boolean, string, Double, TDate, TTime, TDateTime, TInstant, tipi enumerati e classi del sito)',
    Generated(Start + '    function Va: Pointer;' + #10 + Finish));
  AssertEquals('sito.pas: TUno.Va: il tipo «TStrano» del parametro «Cosa» non è ammesso (interi, Boolean, string, Double, TDate, TTime, TDateTime, TInstant, tipi enumerati e classi del sito)',
    Generated(Start + '    procedure Va(Numero: Int; Cosa: TStrano);' + #10 + Finish));
  AssertEquals('sito.pas: TUno.Va: il parametro «Testo» è var: in questa versione i parametri passano solo per valore',
    Generated(Start + '    procedure Va(var Testo: string);' + #10 + Finish));
  AssertEquals('sito.pas: TUno.Va: il parametro «Numero» è out: in questa versione i parametri passano solo per valore',
    Generated(Start + '    procedure Va(out Numero: Int);' + #10 + Finish));
  AssertEquals('sito.pas: TUno.Va: due membri con lo stesso nome: le pagine non distinguono gli overload',
    Generated(Start + '    procedure Va(Numero: Int); overload;' + #10 + '    procedure Va(Testo: string); overload;' + #10 + Finish));
  AssertEquals('sito.pas: TUno.Va: il parametro «Numero» ha un valore predefinito: non è ammesso',
    Generated(Start + '    procedure Va(Numero: Int = 3);' + #10 + Finish));
  AssertEquals('sito.pas: TUno.Va: il tipo «TList<String>» non è ammesso (interi, Boolean, string, Double, TDate, TTime, TDateTime, TInstant, tipi enumerati e classi del sito)',
    Generated(Start + '    function Va: TList<String>;' + #10 + Finish));
  AssertEquals('sito.pas: TUno.Voce: le proprietà con indice non sono ammesse: usa un metodo',
    Generated(Start + '    property Voce[Numero: Int]: string read GetVoce;' + #10 + Finish));
  AssertEquals('sito.pas: TUno.Solo: una proprietà per le pagine deve avere «read»',
    Generated(Start + '    property Solo: string write FSolo;' + #10 + Finish));
  { una proprietà può essere un altro oggetto del sito o una lista di oggetti; non una lista d'altro }
  AssertEquals('sito.pas: TUno.Altri: una lista può contenere solo oggetti di una classe del sito (TList<TClasse>)',
    Generated(Start + '    property Altri: TList<String> read FAltri;' + #10 + Finish));
  AssertEquals('sito.pas: TUno.Mappa: il tipo «TDictionary…» non è ammesso (niente array né tipi generici, tranne TList<TClasse> per una proprietà)',
    Generated(Start + '    property Mappa: TDictionary<String, String> read FMappa;' + #10 + Finish));
  AssertEquals('sito.pas: TUno: il campo «FNome» è nella sezione published: per le pagine serve una proprietà',
    Generated(Start + '    FNome: string;' + #10 + Finish));
  AssertEquals('sito.pas: TUno: la classe non è chiusa da «end»',
    Generated(Start + '    function Va: Int;' + #10));
  AssertEquals('nessuna classe che derivi da TPspBean nella parte interface delle unità date',
    Generated(UnitStart + '  TUno = class' + #10 + '  end;' + #10 + UnitEnd));
  { una classe del sito dichiarata dopo «implementation» non si può collegare: non conta }
  AssertEquals('nessuna classe che derivi da TPspBean nella parte interface delle unità date',
    Generated('unit sito;' + #10 + 'interface' + #10 + 'implementation' + #10 + 'type' + #10 + '  TUno = class(TPspBean)' + #10 + '  end;' + #10 + 'end.'));
  AssertEquals('sito.pas: inizio: non è un''unità (manca «unit»)', Generated('program sito; begin end.'));
end;

{ Le proprietà della sezione public: conservate, mai mostrate. Le vede solo chi le chiede con
  PspBeanPersistent (pspdao, psporm). }
procedure TBeanTests.StoredButNotShown;
var
  Conto: TConto;
  Kept: TList<TPspBeanProperty>;
  Form: TPspForm;
  Names, Json, Message: string;
  Index: Int;
begin
  Conto := TConto.Create();
  { per le pagine, il JSON e i moduli la classe ha due proprietà }
  AssertEquals(2, PspBeanProperties(Conto).Count);
  AssertTrue(PspBeanProperty(Conto, 'Impronta') = nil);
  AssertTrue(Pos('Impronta', PspBeans().Declarations('TConto')) < 0);
  AssertTrue(Pos('Tentativi', PspBeans().Declarations('TConto')) < 0);
  { per chi conserva ne ha cinque: non quella di sola lettura, non la lista }
  Kept := PspBeanPersistent(Conto);
  Names := '';
  for Index := 0 to Kept.Count - 1 do
    if Kept[Index].Hidden then
      Names := Names + Kept[Index].Name + '(nascosta) '
    else
      Names := Names + Kept[Index].Name + ' ';
  AssertEquals('Id Titolare Impronta(nascosta) Tentativi(nascosta) Scadenza(nascosta) ', Names);
  AssertTrue(PspBeanPersistentProperty(Conto, 'sigla') = nil);
  AssertTrue(PspBeanPersistentProperty(Conto, 'Movimenti') = nil);
  { si leggono e si scrivono per nome, ognuna nel suo tipo }
  PspBeanStore(Conto, PspBeanPersistentProperty(Conto, 'impronta'), PspText('abc'));
  PspBeanStore(Conto, PspBeanPersistentProperty(Conto, 'Tentativi'), PspInteger(3));
  PspBeanStore(Conto, PspBeanPersistentProperty(Conto, 'Scadenza'), PspFromDate(MakeDate(2027, 1, 31)));
  PspBeanStore(Conto, PspBeanPersistentProperty(Conto, 'Titolare'), PspText('Ada'));
  Conto.Id := 7;
  AssertEquals('abc', Conto.Impronta);
  AssertEquals(3, Conto.Tentativi);
  AssertEquals('2027-01-31', Conto.Scadenza.ToString());
  AssertEquals('Ada', Conto.Titolare);
  AssertEquals('abc', PspBeanLoad(Conto, PspBeanPersistentProperty(Conto, 'Impronta')).Text);
  AssertEquals(3, Int(PspBeanLoad(Conto, PspBeanPersistentProperty(Conto, 'tentativi')).IntValue));
  AssertEquals('Ada', PspBeanLoad(Conto, PspBeanPersistentProperty(Conto, 'Titolare')).Text);
  { il JSON non le scrive }
  Json := PspJsonOf(Conto);
  AssertTrue(Json, Pos('Ada', Json) >= 0);
  AssertTrue(Json, Pos('abc', Json) < 0);
  AssertTrue(Json, Pos('mpronta', Json) < 0);
  AssertTrue(Json, Pos('entativi', Json) < 0);
  AssertTrue(Json, Pos('2027', Json) < 0);
  { un modulo non le riempie, nemmeno se un campo ne porta il nome }
  Form := TPspForm.Create();
  Form.SetValue('titolare', 'Bea');
  Form.SetValue('impronta', 'rubata');
  Form.SetValue('tentativi', '9');
  Form.CopyTo(Conto, 'numero no', 'data no');
  AssertEquals('Bea', Conto.Titolare);
  AssertEquals('abc', Conto.Impronta);
  AssertEquals(3, Conto.Tentativi);
  { una pagina non le legge e non le scrive }
  AssertEquals('Bea', Page('<% ContoDiProva.Titolare := ''Bea''; %><%= ContoDiProva.Titolare %>'));
  Message := ErrorOf('<% ContoDiProva.Impronta := ''x''; %>');
  AssertTrue(Message, Pos('impronta', LowerCase(Message)) >= 0);
  Message := ErrorOf('<%= ContoDiProva.Tentativi %>');
  AssertTrue(Message, Pos('tentativi', LowerCase(Message)) >= 0);
  { lo stesso per una lista di oggetti della sezione public: chi conserva la vede, il JSON no }
  AssertEquals(0, PspBeanNested(Conto).Count);
  AssertEquals(1, PspBeanPersistentNested(Conto).Count);
  AssertEquals('Movimenti|TArticoloLegato', PspBeanPersistentNested(Conto)[0].Name + '|' + PspBeanPersistentNested(Conto)[0].TypeName);
  AssertTrue(PspBeanPersistentNested(Conto)[0].Hidden and PspBeanPersistentNested(Conto)[0].IsList);
  Conto.Movimenti := TList<TArticoloLegato>.Create();
  Conto.Movimenti.Add(TArticoloLegato.Create());
  AssertTrue(PspJsonOf(Conto), Pos('ovimenti', PspJsonOf(Conto)) < 0);
end;

{ [Transactional]: per ogni classe che ne ha il generatore scrive la sottoclasse che apre la
  transazione, e la fa creare al file del sito. Ciò che non si può fare è un errore alla build. }
procedure TBeanTests.TransactionalMethods;
var
  Sources: TList<TPspBeanSource>;
  Source: TPspBeanSource;
  Output, Problem, Opening: string;
begin
  Sources := TList<TPspBeanSource>.Create();
  Source := TPspBeanSource.Create();
  Source.FileName := 'sito.pas';
  Source.Text := 'unit sito; interface uses SysUtils, pspdao, modelli; type '
    + 'TRiga = class(TPspBean) end; '
    + 'TOrdineDao = class(TPspDao) protected [Transactional] procedure Chiudi; virtual; '
    + 'public [Transactional] function Crea(const Cliente: string; Righe: TList<TRiga>; var Quante: Int): Int; virtual; '
    + 'procedure Leggi(Id: Int); end; '
    + 'TOrdineVeloceDao = class(TOrdineDao) public function Crea(const Cliente: string; Righe: TList<TRiga>; var Quante: Int): Int; override; end; '
    + 'TCassa = class(TPspService) published [Transactional] procedure Incassa(Id: Int); virtual; end; '
    + 'implementation end.';
  Sources.Add(Source);
  AssertTrue(PspGenerateBeans(Sources, 'sitobeans', Output, Problem));
  AssertEquals('', Problem);
  { la sottoclasse: le intestazioni ricopiate, ognuna nella sua sezione }
  AssertTrue(Pos('  TOrdineDao_Transactional = class(TOrdineDao)' + #10
    + '  protected' + #10
    + '    procedure Chiudi; override;' + #10
    + '  public' + #10
    + '    function Crea(const Cliente: string; Righe: TList<TRiga>; var Quante: Int): Int; override;' + #10
    + '  end;', Output) >= 0);
  AssertTrue(Pos('function TOrdineDao_Transactional.Crea(const Cliente: string; Righe: TList<TRiga>; var Quante: Int): Int;', Output) >= 0);
  AssertTrue(Pos('    Scope_ := PspTransactionEnter(Self.Db(), Self.TransactionDatabase(), ''TOrdineDao.Crea'', '''');' + #10
    + '    Result := inherited Crea(Cliente, Righe, Quante);' + #10
    + '    PspTransactionLeave(Scope_);', Output) >= 0);
  AssertTrue(Pos('    inherited Chiudi();', Output) >= 0);
  { il file del sito crea lei }
  AssertTrue(Pos('  Result := TOrdineDao_Transactional.Create(Session);', Output) >= 0);
  AssertTrue(Pos('  Result := TOrdineDao.Create(Session);', Output) < 0);
  { chi deriva eredita l'attributo, anche ridefinendo il metodo senza ripeterlo }
  AssertTrue(Pos('  TOrdineVeloceDao_Transactional = class(TOrdineVeloceDao)', Output) >= 0);
  AssertTrue(Pos('  Result := TOrdineVeloceDao_Transactional.Create(Session);', Output) >= 0);
  { un servizio lavora sull'unica base del sito; un metodo published resta anche un membro per le pagine }
  AssertTrue(Pos('    Scope_ := PspTransactionEnter(Self.Db(), '''', ''TCassa.Incassa'', '''');', Output) >= 0);
  AssertTrue(Pos('  Result := TCassa_Transactional.Create();', Output) >= 0);
  { le unità da cui la classe prende i tipi dei parametri, senza ripetere quelle che ci sono già }
  AssertTrue(Pos('pspdb, pspbean, sito, pspdao, modelli;', Output) >= 0);
  Opening := 'unit sito; interface type ';
  AssertEquals('sito.pas: TDaoX.Salva: un metodo [Transactional] dev''essere virtual: la transazione la apre una sottoclasse che lo ridefinisce',
    Generated(Opening + 'TDaoX = class(TPspDao) public [Transactional] procedure Salva(Id: Int); end; implementation end.'));
  AssertEquals('sito.pas: TDaoX.Salva: [Transactional] su un metodo private: la transazione la apre una sottoclasse, che non lo vede; mettilo protected o public',
    Generated(Opening + 'TDaoX = class(TPspDao) private [Transactional] procedure Salva(Id: Int); virtual; end; implementation end.'));
  AssertEquals('sito.pas: TCtlX.Salva: [Transactional] vale per i metodi di un DAO o di un servizio (una classe che deriva da TPspDao o da TPspService)',
    Generated(Opening + 'TCtlX = class(TPspController) published [Transactional] procedure Salva; virtual; end; implementation end.'));
  AssertEquals('sito.pas: [Transactional]: vale per i metodi di un DAO o di un servizio (una classe che deriva da TPspDao o da TPspService)',
    Generated(Opening + 'TDaoX = class(TPspDao) end; TAltro = class public [Transactional] procedure Salva; virtual; end; implementation end.'));
  AssertEquals('sito.pas: TDaoX.Salva: un metodo [Transactional] non può essere overload: il generatore non distingue gli overload',
    Generated(Opening + 'TDaoX = class(TPspDao) public [Transactional] procedure Salva(Id: Int); virtual; overload; end; implementation end.'));
  AssertEquals('sito.pas: TDaoX.Salva: un parametro ha un valore predefinito: in un metodo [Transactional] non è ammesso',
    Generated(Opening + 'TDaoX = class(TPspDao) public [Transactional] procedure Salva(Id: Int = 0); virtual; end; implementation end.'));
  AssertEquals('sito.pas: TDaoX.Salva: [Transactional(''read-only, sempre'')]: opzione sconosciuta «sempre»: valgono read-only, requires-new e db=nome, separate da una virgola',
    Generated(Opening + 'TDaoX = class(TPspDao) public [Transactional(''read-only, sempre'')] procedure Salva(Id: Int); virtual; end; implementation end.'));
  AssertEquals('ok',
    Generated(Opening + 'TDaoX = class(TPspDao) public [Transactional(''Read-Only, db=archivio, requires-new'')] procedure Leggi(Id: Int); virtual; end; implementation end.'));
  AssertEquals('sito.pas: TDaoX.Salva: [Transactional(''sempre'')]: opzione sconosciuta «sempre»: valgono read-only, requires-new e db=nome, separate da una virgola',
    Generated(Opening + 'TDaoX = class(TPspDao) public [Transactional(''sempre'')] procedure Salva(Id: Int); virtual; end; implementation end.'));
  AssertEquals('sito.pas: TDaoX: [Transactional] va davanti a un metodo (procedure o function), trovato «property»',
    Generated(Opening + 'TDaoX = class(TPspDao) public [Transactional] property Nome: string read FNome; end; implementation end.'));
  { creata a mano la classe non apre nessuna transazione: è un errore, non un silenzio }
  AssertEquals('sito.pas: TDaoX.Create: la classe ha metodi [Transactional], e la transazione la apre solo l''oggetto che crea il file '
    + 'del sito (<bean>): creato a mano girerebbe senza. Fattelo consegnare in una proprietà published',
    Generated(Opening + 'TDaoX = class(TPspDao) public [Transactional] procedure Salva(Id: Int); virtual; end; '
      + 'TCtlX = class(TPspController) protected procedure Get; override; end; implementation '
      + 'procedure TCtlX.Get; var Dao: TDaoX; begin Dao := TDaoX.Create(Db()); Dao.Salva(1); end; end.'));
  { anche chi la eredita }
  AssertTrue(Pos('sito.pas: TDaoFiglio.Create: la classe ha metodi [Transactional]',
    Generated(Opening + 'TDaoX = class(TPspDao) public [Transactional] procedure Salva(Id: Int); virtual; end; '
      + 'TDaoFiglio = class(TDaoX) end; implementation function Nuovo(Session: TPspDbSession): TDaoX; begin '
      + 'Result := TDaoFiglio.Create(Session); end; end.')) = 0);
end;

initialization
  GShared := TContatore.Create();
  PspBeans().Add('ContoDiProva', 'TConto');
  PspBeans().Add('PuntoDiProva', 'TPunto');
  PspBeans().Add('ScadenzaDiProva', 'TScadenza');
  PspBeans().AddShared('ContatoreDiProva', 'TContatore', GShared);
  RegisterTest(TBeanTests);

end.
