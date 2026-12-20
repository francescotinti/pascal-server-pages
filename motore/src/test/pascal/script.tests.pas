{ L'interprete delle pagine: un caso per costrutto, per errore e per limite. }
unit Script.Tests;

interface

uses
  blaise.testing, SysUtils, Generics.Collections, pspscript;

type
  { Un oggetto dell'ospite per le prove: ricorda un testo e sa raddoppiare un numero. }
  TFakeObject = class(TPspHostObject)
  public
    Stored: string;
    Calls: Int;
    { Keep tiene il valore così com'è; con Accepts riceve anche gli oggetti delle pagine, serializzati }
    Accepts: Boolean;
    Kept: TPspValue;
    function AcceptsPageObjects: Boolean; override;
    function HasMember(const Member: string): Boolean; override;
    function Invoke(const Member: string; Args: TList<TPspValue>; IsAssignment: Boolean): TPspValue; override;
  end;

  TScriptTests = class(TTestCase)
  private
    FFake: TFakeObject;
    function NewHost: TPspHost;
    function Run(const Source: string): string;
    function ErrorOf(const Source: string): string;
    function AccountClass: string;
    function AnimalClasses: string;
    function ShapeInterfaces: string;
    function RunWith(Host: TPspHost; const Source: string): string;
    function ProblemWith(Host: TPspHost; const Source: string): string;
  published
    procedure WritesValues;
    procedure Arithmetic;
    procedure RealNumbers;
    procedure Strings;
    procedure Comparisons;
    procedure BooleansEvaluateBothSides;
    procedure IfWhileRepeatFor;
    procedure BreakContinueExit;
    procedure CaseStatement;
    procedure ProceduresAndFunctions;
    procedure ParametersByReference;
    procedure RecursionAndForward;
    procedure Constants;
    procedure DynamicArrays;
    procedure Records;
    procedure Classes;
    procedure ClassErrors;
    procedure ClassInheritance;
    procedure ClassInheritanceErrors;
    procedure Interfaces;
    procedure InterfaceErrors;
    procedure ClassPropertiesAndVisibility;
    procedure ClassObjectsEndWithThePage;
    procedure ClassObjectsAreStored;
    procedure TryExceptAndFinally;
    procedure Comments;
    procedure HostObjects;
    procedure HostFunctionsAndObjectValues;
    procedure CodeRunsManyTimes;
    procedure CompileErrors;
    procedure RuntimeErrors;
    procedure TypeErrors;
    procedure Limits;
    procedure StopEndsThePage;
    procedure NumberParsing;
  end;

implementation

function TFakeObject.HasMember(const Member: string): Boolean;
begin
  Result := (Member = 'double') or (Member = 'stored') or (Member = 'fail') or (Member = '')
    or (Member = 'self') or (Member = 'answer') or (Member = 'keep');
end;

function TFakeObject.AcceptsPageObjects: Boolean;
begin
  Result := Accepts;
end;

function TFakeObject.Invoke(const Member: string; Args: TList<TPspValue>; IsAssignment: Boolean): TPspValue;
begin
  Inc(Calls);
  Result := PspNone();
  case Member of
    'double', 'answer':
      if Member = 'answer' then
        Result := PspInteger(42)
      else
        Result := PspInteger(Args[0].IntValue * 2);
    'stored':
      if IsAssignment then
        Stored := Args[0].Text
      else
        Result := PspText(Stored);
    '':
      if IsAssignment then
        Stored := Args[0].Text + '=' + Args[1].Text
      else
        Result := PspText('[' + Args[0].Text + ']');
    'self': Result := PspObject(Self);
    'keep':
      if IsAssignment then
        Kept := Args[0]
      else
        Result := Kept;
    'fail': raise Exception.Create('rifiutato dall''ospite');
  end;
end;

function TScriptTests.NewHost: TPspHost;
begin
  FFake := TFakeObject.Create();
  Result := TPspHost.Create();
  Result.AddObject('Fake', FFake);
  Result.AddTypeName('TFake');
  Result.Functions := FFake;
end;

function TScriptTests.Run(const Source: string): string;
var
  Host: TPspHost;
  Execution: TPspExecution;
begin
  Host := NewHost();
  Execution := TPspExecution.Create(PspCompile(Source, Host), Host);
  Execution.Run();
  Result := Execution.Output.ToString();
end;

{ 'C riga:colonna messaggio' (C compilazione, R esecuzione, L limite), oppure '' se non c'è errore. }
function TScriptTests.ErrorOf(const Source: string): string;
var
  Host: TPspHost;
  Execution: TPspExecution;
  Letter: string;
begin
  Result := '';
  Host := NewHost();
  try
    Execution := TPspExecution.Create(PspCompile(Source, Host), Host);
    Execution.MaxSteps := 100000;
    Execution.MaxOutput := 1000;
    Execution.MaxText := 1000;
    Execution.MaxCallDepth := 50;
    Execution.Run();
  except
    on E: EPspScriptError do
    begin
      case E.Kind of
        sekCompile: Letter := 'C';
        sekRuntime: Letter := 'R';
      else
        Letter := 'L';
      end;
      Result := Letter + ' ' + IntToStr(E.Row) + ':' + IntToStr(E.Col) + ' ' + E.Message;
    end;
  end;
end;

procedure TScriptTests.WritesValues;
begin
  AssertEquals('ciao 7 True False 2.5', Run('begin Write(''ciao ''); Write(7); Write('' ''); Write(True); '
    + 'Write('' ''); Write(1 > 2); Write('' ''); Write(2.5) end.'));
  AssertEquals('', Run('begin end.'));
  AssertEquals('a''b' + Chr(13) + Chr(10) + 'A', Run('begin Write(''a''''b''#13#10#$41) end.'));
end;

procedure TScriptTests.Arithmetic;
begin
  AssertEquals('14', Run('begin Write(2 + 3 * 4) end.'));
  AssertEquals('20', Run('begin Write((2 + 3) * 4) end.'));
  AssertEquals('3 1 -3 -1', Run('begin Write(7 div 2); Write('' ''); Write(7 mod 2); Write('' ''); '
    + 'Write(-7 div 2); Write('' ''); Write(-7 mod 2) end.'));
  AssertEquals('-5', Run('begin Write(-2 - 3) end.'));
  AssertEquals('6', Run('begin Write(2 * - -3) end.'));
  AssertEquals('255 16 4 6 1', Run('begin Write($FF); Write('' ''); Write(1 shl 4); Write('' ''); '
    + 'Write(16 shr 2); Write('' ''); Write(7 and 6); Write('' ''); Write(3 xor 2) end.'));
  AssertEquals('9000000000', Run('begin Write(3000000000 * 3) end.'));
end;

procedure TScriptTests.RealNumbers;
begin
  { come in Pascal Script: «/» fra due interi è la divisione intera }
  AssertEquals('3 -3 3.5 3.5 2', Run('var Intero: Integer; begin Write(7 / 2); Write('' ''); Write(-7 / 2); Write('' ''); Write(7 / 2.0); Write('' '');'
    + ' Write(7.0 / 2); Intero := 5 / 2; Write('' '' + IntToStr(Intero)) end.'));
  AssertTrue(Pos('divisione per zero', ErrorOf('var Zero: Integer; begin Write(7 / Zero) end.')) >= 0);
  AssertEquals('bcdef|ab|abcdef|XYabcdef|abXYcdef|abcdefXY', Run('var Testo: string; begin Testo := ''abcdef''; Delete(Testo, 1, 1); Write(Testo + ''|'');'
    + ' Testo := ''abcdef''; Delete(Testo, 3, 10); Write(Testo + ''|''); Testo := ''abcdef''; Delete(Testo, 0, 2); Delete(Testo, 7, 1); Write(Testo + ''|'');'
    + ' Testo := ''abcdef''; Insert(''XY'', Testo, 0); Write(Testo + ''|''); Testo := ''abcdef''; Insert(''XY'', Testo, 3); Write(Testo + ''|'');'
    + ' Testo := ''abcdef''; Insert(''XY'', Testo, 20); Write(Testo) end.'));
  AssertEquals('1E25 123456789.123457 0.00005', Run('begin Write(1e25); Write('' ''); Write(123456789.12345678); Write('' ''); Write(0.00005) end.'));
  AssertEquals('2', Run('begin Write(4 / 2) end.'));
  AssertEquals('0.3', Run('begin Write(0.1 + 0.2) end.'));
  AssertEquals('0.333333333333333', Run('begin Write(1.0 / 3) end.'));
  AssertEquals('1250', Run('begin Write(1.25e3) end.'));
  AssertEquals('1E20', Run('begin Write(1e20) end.'));
  AssertEquals('3 4 2 4 -2', Run('begin Write(Trunc(3.9)); Write('' ''); Write(Round(3.6)); Write('' ''); '
    + 'Write(Round(2.5)); Write('' ''); Write(Round(3.5)); Write('' ''); Write(Trunc(-2.7)) end.'));
  AssertEquals('2.5 7', Run('var Prezzo: Double; begin Prezzo := 2; Prezzo := Prezzo + 0.5; Write(Prezzo); '
    + 'Write('' ''); Write(Abs(-7)) end.'));
  AssertEquals('3.25|4.5', Run('begin Write(FloatToStr(3.25)); Write(''|''); Write(StrToFloat(''4.5'')) end.'));
end;

procedure TScriptTests.Strings;
begin
  AssertEquals('abcdef', Run('begin Write(''abc'' + ''def'') end.'));
  AssertEquals('bcd|def||abc', Run('begin Write(Copy(''abcdef'', 2, 3)); Write(''|''); Write(Copy(''abcdef'', 4, 100)); '
    + 'Write(''|''); Write(Copy(''abc'', 9, 2)); Write(''|''); Write(Copy(''abc'', 0, 3)) end.'));
  AssertEquals('3 0 1 0', Run('begin Write(Pos(''cd'', ''abcdef'')); Write('' ''); Write(Pos(''x'', ''abc'')); '
    + 'Write('' ''); Write(Pos(''a'', ''abc'')); Write('' ''); Write(Pos('''', ''abc'')) end.'));
  AssertEquals('6 x ABC abc', Run('begin Write(Length(''abcdef'')); Write('' ''); Write(Trim(''  x '')); '
    + 'Write('' ''); Write(UpperCase(''aBc'')); Write('' ''); Write(LowerCase(''AbC'')) end.'));
  AssertEquals('b aXc 65 A', Run('var Testo: string; begin Testo := ''abc''; Write(Testo[2]); Testo[2] := ''X''; '
    + 'Write('' '' + Testo + '' ''); Write(Ord(''A'')); Write('' '' + Chr(65)) end.'));
  AssertEquals('12 -4 9 7', Run('begin Write(StrToInt(''12'')); Write('' ''); Write(StrToInt(''-4'')); Write('' ''); '
    + 'Write(StrToIntDef(''x'', 9)); Write('' ''); Write(StrToIntDef(''7'', 9)) end.'));
  AssertEquals('ab|2', Run('var Testo: string; begin Testo := ''abcd''; SetLength(Testo, 2); Write(Testo + ''|''); '
    + 'Write(Length(Testo)) end.'));
  AssertEquals('x', Run('var Lettera: Char; begin Lettera := ''x''; Write(Lettera) end.'));
end;

procedure TScriptTests.Comparisons;
begin
  AssertEquals('TrueTrueFalseTrueTrueTrue', Run('begin Write(1 < 2); Write(2 <= 2); Write(3 = 4); Write(3 <> 4); '
    + 'Write(2.5 > 2); Write(2 >= 2.0) end.'));
  AssertEquals('TrueTrueFalseTrue', Run('begin Write(''a'' < ''b''); Write(''B'' < ''a''); Write(''a'' = ''A''); '
    + 'Write(''abc'' > ''ab'') end.'));
  AssertEquals('TrueFalse', Run('begin Write(True <> False); Write((1 = 1) = (1 = 2)) end.'));
end;

procedure TScriptTests.BooleansEvaluateBothSides;
begin
  AssertEquals('FalseTrueTrueFalse', Run('begin Write(True and False); Write(True or False); Write(not False); '
    + 'Write(True xor True) end.'));
  { come in Pascal Script: il secondo operando è valutato anche quando non servirebbe }
  AssertEquals('ssFalse|ssTrue', Run('function Segna(Esito: Boolean): Boolean; begin Write(''s''); Result := Esito end; '
    + 'begin Write(Segna(False) and Segna(True)); Write(''|''); Write(Segna(True) or Segna(False)) end.'));
end;

procedure TScriptTests.IfWhileRepeatFor;
begin
  AssertEquals('si no', Run('begin if 1 < 2 then Write(''si'') else Write(''mai''); Write('' ''); '
    + 'if 1 > 2 then Write(''mai'') else Write(''no'') end.'));
  AssertEquals('123', Run('var Giro: Integer; begin Giro := 1; while Giro <= 3 do begin Write(Giro); Inc(Giro) end end.'));
  AssertEquals('321', Run('var Giro: Integer; begin Giro := 3; repeat Write(Giro); Dec(Giro) until Giro = 0 end.'));
  AssertEquals('1234|4321|', Run('var Giro: Integer; begin for Giro := 1 to 4 do Write(Giro); Write(''|''); '
    + 'for Giro := 4 downto 1 do Write(Giro); Write(''|''); for Giro := 5 to 4 do Write(''mai'') end.'));
  AssertEquals('10 8', Run('var Somma, Giro: Integer; begin Somma := 0; for Giro := 1 to 4 do Inc(Somma, Giro); '
    + 'Write(Somma); Dec(Somma, 2); Write('' ''); Write(Somma) end.'));
end;

procedure TScriptTests.BreakContinueExit;
begin
  AssertEquals('1245', Run('var Giro: Integer; begin for Giro := 1 to 9 do begin if Giro = 3 then Continue; '
    + 'if Giro = 6 then Break; Write(Giro) end end.'));
  AssertEquals('ab', Run('var Giro: Integer; begin Giro := 0; while True do begin Inc(Giro); if Giro > 2 then Break; '
    + 'Write(Chr(96 + Giro)) end end.'));
  AssertEquals('prima', Run('begin Write(''prima''); Exit; Write(''dopo'') end.'));
  AssertEquals('1 dentro fuori', Run('function Primo: Integer; begin Result := 1; Exit; Result := 2 end; '
    + 'procedure Meta; begin Write('' dentro''); Exit; Write('' mai'') end; begin Write(Primo); Meta; Write('' fuori'') end.'));
  { Break ferma solo il ciclo più interno }
  AssertEquals('1a2a', Run('var Fuori, Dentro: Integer; begin for Fuori := 1 to 2 do begin Write(Fuori); '
    + 'for Dentro := 1 to 5 do begin if Dentro = 2 then Break; Write(''a'') end end end.'));
end;

procedure TScriptTests.CaseStatement;
begin
  AssertEquals('uno pochi pochi molti altro ', Run('procedure Di(Numero: Integer); begin case Numero of 1: Write(''uno ''); '
    + '2, 3: Write(''pochi ''); 4..9: Write(''molti '') else Write(''altro '') end end; '
    + 'begin Di(1); Di(2); Di(3); Di(7); Di(10) end.'));
  AssertEquals('rosso?', Run('procedure Di(Nome: string); begin case Nome of ''r'': Write(''rosso''); ''v'': Write(''verde''); '
    + 'else Write(''?''); end end; begin Di(''r''); Di(''x'') end.'));
  AssertEquals('', Run('begin case 5 of 1: Write(''mai''); end end.'));
end;

procedure TScriptTests.ProceduresAndFunctions;
begin
  AssertEquals('7 ciao, Ada!', Run('function Somma(Primo, Secondo: Integer): Integer; begin Result := Primo + Secondo end; '
    + 'procedure Saluta(const Nome: string); begin Write('' ciao, '' + Nome + ''!'') end; '
    + 'begin Write(Somma(3, 4)); Saluta(''Ada'') end.'));
  { variabili locali: ogni chiamata ha le sue, e non toccano le globali con lo stesso nome }
  AssertEquals('10 5', Run('var Conto: Integer; function Doppio(Numero: Integer): Integer; var Conto: Integer; '
    + 'begin Conto := Numero * 2; Result := Conto end; begin Conto := 5; Write(Doppio(Conto)); Write('' ''); Write(Conto) end.'));
  { il nome della funzione al posto di Result }
  AssertEquals('9', Run('function Nove: Integer; begin Nove := 9 end; begin Write(Nove) end.'));
  AssertEquals('0||False', Run('function Numero: Integer; begin end; function Testo: string; begin end; '
    + 'function Esito: Boolean; begin end; begin Write(Numero); Write(''|''); Write(Testo); Write(''|''); Write(Esito) end.'));
  AssertEquals('2.5', Run('function Meta(Numero: Double): Double; begin Result := Numero / 2 end; begin Write(Meta(5)) end.'));
end;

procedure TScriptTests.ParametersByReference;
begin
  AssertEquals('2 1', Run('procedure Scambia(var Primo, Secondo: Integer); var Appoggio: Integer; '
    + 'begin Appoggio := Primo; Primo := Secondo; Secondo := Appoggio end; '
    + 'var Sinistra, Destra: Integer; begin Sinistra := 1; Destra := 2; Scambia(Sinistra, Destra); '
    + 'Write(Sinistra); Write('' ''); Write(Destra) end.'));
  AssertEquals('5', Run('procedure Lascia(Numero: Integer); begin Numero := 99 end; var Valore: Integer; '
    + 'begin Valore := 5; Lascia(Valore); Write(Valore) end.'));
  AssertEquals('ab!', Run('procedure Esclama(var Testo: string); begin Testo := Testo + ''!'' end; var Frase: string; '
    + 'begin Frase := ''ab''; Esclama(Frase); Write(Frase) end.'));
end;

procedure TScriptTests.RecursionAndForward;
begin
  AssertEquals('3628800', Run('function Fattoriale(Numero: Integer): Integer; begin if Numero <= 1 then Result := 1 '
    + 'else Result := Numero * Fattoriale(Numero - 1) end; begin Write(Fattoriale(10)) end.'));
  AssertEquals('TrueFalse', Run('function Dispari(Numero: Integer): Boolean; forward; '
    + 'function Pari(Numero: Integer): Boolean; begin if Numero = 0 then Result := True else Result := Dispari(Numero - 1) end; '
    + 'function Dispari(Numero: Integer): Boolean; begin if Numero = 0 then Result := False else Result := Pari(Numero - 1) end; '
    + 'begin Write(Pari(10)); Write(Pari(7)) end.'));
end;

procedure TScriptTests.Constants;
begin
  AssertEquals('22% IVA 44', Run('const Aliquota = 22; Nome = ''IVA''; Doppia: Integer = 44; '
    + 'begin Write(Aliquota); Write(''% '' + Nome + '' ''); Write(Doppia) end.'));
end;

procedure TScriptTests.DynamicArrays;
begin
  AssertEquals('3 2 0|10 20 30 ', Run('var Numeri: array of Integer; Giro: Integer; begin SetLength(Numeri, 3); '
    + 'Write(Length(Numeri)); Write('' ''); Write(High(Numeri)); Write('' ''); Write(Low(Numeri)); Write(''|''); '
    + 'for Giro := 0 to High(Numeri) do Numeri[Giro] := (Giro + 1) * 10; '
    + 'for Giro := 0 to High(Numeri) do begin Write(Numeri[Giro]); Write('' '') end end.'));
  AssertEquals('a,b,,', Run('var Nomi: array of string; Giro: Integer; begin SetLength(Nomi, 2); Nomi[0] := ''a''; '
    + 'Nomi[1] := ''b''; SetLength(Nomi, 4); for Giro := 0 to 3 do begin Write(Nomi[Giro]); if Giro < 3 then Write('','') end end.'));
  AssertEquals('0 -1', Run('var Vuoto: array of Integer; begin Write(Length(Vuoto)); Write('' ''); Write(High(Vuoto)) end.'));
  { ogni chiamata ha il suo array locale }
  AssertEquals('1 1', Run('function Conta: Integer; var Locale: array of Integer; begin SetLength(Locale, Length(Locale) + 1); '
    + 'Result := Length(Locale) end; begin Write(Conta); Write('' ''); Write(Conta) end.'));
  AssertEquals('7', Run('var Griglia: array of array of Integer; begin SetLength(Griglia, 2); SetLength(Griglia[1], 3); '
    + 'Griglia[1][2] := 7; Write(Griglia[1][2]) end.'));
end;

procedure TScriptTests.Records;
begin
  AssertEquals('Ada 36|0', Run('type TPersona = record Nome: string; Anni: Integer; end; var Una, Vuota: TPersona; '
    + 'begin Una.Nome := ''Ada''; Una.Anni := 36; Write(Una.Nome + '' ''); Write(Una.Anni); Write(''|'' + Vuota.Nome); '
    + 'Write(Vuota.Anni) end.'));
  { assegnare un record lo copia }
  AssertEquals('1 2', Run('type TPunto = record X, Y: Integer end; var Primo, Secondo: TPunto; begin Primo.X := 1; '
    + 'Secondo := Primo; Secondo.X := 2; Write(Primo.X); Write('' ''); Write(Secondo.X) end.'));
  AssertEquals('Caffè=1.2 Tè=2.5 ', Run('type TVoce = record Nome: string; Prezzo: Double; end; var Voci: array of TVoce; '
    + 'Giro: Integer; procedure Aggiungi(const Nome: string; Prezzo: Double); begin SetLength(Voci, Length(Voci) + 1); '
    + 'Voci[Length(Voci) - 1].Nome := Nome; Voci[Length(Voci) - 1].Prezzo := Prezzo end; '
    + 'begin Aggiungi(''Caffè'', 1.2); Aggiungi(''Tè'', 2.5); for Giro := 0 to High(Voci) do begin '
    + 'Write(Voci[Giro].Nome + ''=''); Write(Voci[Giro].Prezzo); Write('' '') end end.'));
  { record dentro record, per parametro e come risultato }
  AssertEquals('3 4 7|0', Run('type TPunto = record X, Y: Integer end; TLinea = record Da, A: TPunto end; '
    + 'function Punto(X, Y: Integer): TPunto; begin Result.X := X; Result.Y := Y end; '
    + 'procedure Azzera(Dato: TPunto); begin Dato.X := 0 end; '
    + 'procedure AzzeraDavvero(var Dato: TPunto); begin Dato.X := 0 end; '
    + 'var Linea: TLinea; begin Linea.A := Punto(3, 4); Write(Linea.A.X); Write('' ''); Write(Linea.A.Y); '
    + 'Write('' ''); Write(Punto(7, 8).X); Azzera(Linea.A); AzzeraDavvero(Linea.A); Write(''|''); Write(Linea.A.X) end.'));
  AssertEquals('5', Run('type TNumero = Integer; var Conto: TNumero; begin Conto := 5; Write(Conto) end.'));
  AssertEquals('C 1:70 il record non ha il campo «z»', ErrorOf('type TPunto = record X, Y: Integer end; var Dato: TPunto; begin Dato.Z := 1 end.'));
  AssertEquals('R', Copy(ErrorOf('type TUno = record X: Integer end; TDue = record X: Integer end; var Primo: TUno; '
    + 'Secondo: TDue; begin Primo := Secondo end.'), 0, 1));
end;

{ Una classe con costruttore, procedura e funzioni, per più prove. }
function TScriptTests.AccountClass: string;
begin
  Result := 'type TConto = class Saldo: Integer; Nome: string; constructor Create(const Chi: string); '
    + 'procedure Versa(Quanto: Integer); function Doppio: Integer; function Descrizione: string; end; '
    + 'constructor TConto.Create(const Chi: string); begin Nome := Chi; Saldo := 10 end; '
    + 'procedure TConto.Versa(Quanto: Integer); begin Saldo := Saldo + Quanto; Self.Saldo := Self.Saldo + 1 end; '
    + 'function TConto.Doppio: Integer; begin Result := Saldo * 2 end; '
    + 'function TConto.Descrizione: string; begin Descrizione := Nome + '':'' + IntToStr(Doppio) end; ';
end;

procedure TScriptTests.Classes;
begin
  { campi, costruttore con argomenti, metodi, Self, un membro usato per nome dentro un metodo }
  AssertEquals('Ada 16 32 Ada:32', Run(AccountClass() + 'var Conto: TConto; begin Conto := TConto.Create(''Ada''); '
    + 'Conto.Versa(5); Write(Conto.Nome + '' ''); Write(Conto.Saldo); Write('' ''); Write(Conto.Doppio); '
    + 'Write('' '' + Conto.Descrizione) end.'));
  { assegnare un oggetto non lo copia; = e <> dicono se è lo stesso; nil }
  AssertEquals('7TrueFalseTrueFalseTrueTrue', Run(AccountClass() + 'var Primo, Secondo, Terzo: TConto; begin '
    + 'Primo := TConto.Create(''A''); Secondo := Primo; Secondo.Saldo := 7; Write(Primo.Saldo); Write(Primo = Secondo); '
    + 'Terzo := TConto.Create(''A''); Write(Primo = Terzo); Write(Primo <> Terzo); Write(Terzo = nil); Terzo := nil; '
    + 'Write(Terzo = nil); Write(nil <> Primo) end.'));
  { senza costruttore vale Create; un campo del tipo della classe stessa }
  AssertEquals('1321', Run('type TNodo = class Valore: Integer; Prossimo: TNodo; end; var Testa, Nuovo: TNodo; '
    + 'Giro: Integer; begin for Giro := 1 to 3 do begin Nuovo := TNodo.Create; Nuovo.Valore := Giro; '
    + 'Nuovo.Prossimo := Testa; Testa := Nuovo end; Write(Testa.Prossimo.Prossimo.Valore); '
    + 'while Testa <> nil do begin Write(Testa.Valore); Testa := Testa.Prossimo end end.'));
  { oggetti in un array, in un record, per parametro, come risultato; un parametro var di un metodo; Free }
  AssertEquals('True1126149911611', Run('type TPunto = class X, Y: Integer; procedure Sposta(Passo: Integer); '
    + 'procedure Leggi(var Dove: Integer); end; TCoppia = record Primo, Secondo: TPunto end; '
    + 'procedure TPunto.Sposta(Passo: Integer); begin X := X + Passo; Y := Y + Passo end; '
    + 'procedure TPunto.Leggi(var Dove: Integer); begin Dove := X end; '
    + 'function Nuovo(X, Y: Integer): TPunto; begin Result := TPunto.Create(); Result.X := X; Result.Y := Y end; '
    + 'procedure Raddoppia(Punto: TPunto); begin Punto.X := Punto.X * 2 end; '
    + 'var Punti: array of TPunto; Coppia, Copia: TCoppia; Giro, Letto: Integer; '
    + 'begin SetLength(Punti, 2); Write(Punti[0] = nil); Punti[0] := Nuovo(1, 2); Punti[1] := Nuovo(3, 4); '
    + 'for Giro := 0 to 1 do Punti[Giro].Sposta(10); Raddoppia(Punti[1]); Write(Punti[0].X); Write(Punti[1].X); '
    + 'Write(Punti[1].Y); Coppia.Primo := Punti[0]; Copia := Coppia; Copia.Primo.Y := 99; Write(Punti[0].Y); '
    + 'Punti[0].Leggi(Letto); Write(Letto); Write(Nuovo(5, 6).Y); Punti[0].Free; Write(Punti[0].X) end.'));
  { due classi che si citano («class;»); un campo nasconde la variabile globale con lo stesso nome }
  AssertEquals('Ugo', Run('type TFiglio = class; TPadre = class Figlio: TFiglio; Nome: string; end; '
    + 'TFiglio = class Padre: TPadre; function NomeDelPadre: string; end; '
    + 'function TFiglio.NomeDelPadre: string; begin Result := Padre.Nome end; '
    + 'var Padre: TPadre; begin Padre := TPadre.Create; Padre.Nome := ''Ugo''; Padre.Figlio := TFiglio.Create; '
    + 'Padre.Figlio.Padre := Padre; Write(Padre.Figlio.NomeDelPadre) end.'));
  { un metodo ne chiama un altro; una variabile locale nasconde il campo, Self lo ritrova }
  AssertEquals('12 105', Run('type TCalcolo = class Base: Integer; function Piu(Quanto: Integer): Integer; '
    + 'function Due: Integer; function Ombra: Integer; end; '
    + 'function TCalcolo.Piu(Quanto: Integer): Integer; begin Result := Base + Quanto end; '
    + 'function TCalcolo.Due: Integer; begin Result := Piu(1) + Self.Piu(1) end; '
    + 'function TCalcolo.Ombra: Integer; var Base: Integer; begin Base := 100; Result := Base + Self.Base end; '
    + 'var Calcolo: TCalcolo; begin Calcolo := TCalcolo.Create; Calcolo.Base := 5; Write(Calcolo.Due); Write('' ''); '
    + 'Write(Calcolo.Ombra) end.'));
  { gli oggetti del programma restano quelli di prima, anche dentro un oggetto della pagina }
  AssertEquals('8102', Run('type TConta = class Volte: Integer; Ospite: TFake; end; var Conta: TConta; Altro: TFake; '
    + 'begin Conta := TConta.Create; Conta.Ospite := Fake.Self; Altro := Conta.Ospite; Write(Altro.Double(4)); '
    + 'Write(Conta.Ospite.Double(5)); Write(Fake.Double(Conta.Volte + 1)) end.'));
end;

procedure TScriptTests.ClassErrors;
begin
  AssertEquals('C 1:61 tuno non ha il membro «manca»', ErrorOf('type TUno = class X: Integer; end; var Uno: TUno; '
    + 'begin Uno.Manca := 1 end.'));
  AssertEquals('C 1:127 fa: attesi 1 argomenti, trovati 0', ErrorOf('type TUno = class procedure Fa(Quanto: Integer); end; '
    + 'procedure TUno.Fa(Quanto: Integer); begin end; var Uno: TUno; begin Uno.Fa end.'));
  AssertEquals('C 1:29 metodo dichiarato nella classe ma mai scritto: tuno.fa', ErrorOf('type TUno = class procedure Fa; end; '
    + 'begin end.'));
  AssertEquals('C 1:65 l''intestazione di tuno.fa è diversa da quella dichiarata nella classe', ErrorOf('type TUno = class '
    + 'procedure Fa(Quanto: Integer); end; procedure TUno.Fa(Quanto: string); begin end; begin end.'));
  AssertEquals('C 1:125 un costruttore si chiama sul tipo: tuno.create', ErrorOf('type TUno = class constructor Create; end; '
    + 'constructor TUno.Create; begin end; var Uno: TUno; begin Uno := TUno.Create; Uno.Create end.'));
  AssertEquals('C 1:119 fa è una procedura: non dà un valore', ErrorOf('type TUno = class procedure Fa; end; '
    + 'procedure TUno.Fa; begin end; var Uno: TUno; begin Uno := TUno.Create; Write(Uno.Fa) end.'));
  AssertEquals('C 1:24 identificatore doppio: tuno', ErrorOf('type TUno = class end; TUno = class end; begin end.'));
  AssertEquals('C 1:6 identificatore doppio: tfake', ErrorOf('type TFake = class end; begin end.'));
  AssertEquals('C 1:1 classe annunciata con «class;» ma mai dichiarata: tuno', ErrorOf('type TUno = class; begin end.'));
  AssertEquals('C 1:40 membro doppio: x', ErrorOf('type TUno = class X: Integer; X: string; end; begin end.'));
  AssertEquals('C 1:11 tmanca non è una classe', ErrorOf('procedure TManca.Fa; begin end; begin end.'));
  AssertEquals('C 1:30 tuno non ha il costruttore «crea»', ErrorOf('type TUno = class end; begin TUno.Crea end.'));
  AssertEquals('C 1:19 i distruttori non ci sono: un oggetto dura fino alla fine della pagina', ErrorOf('type TUno = class '
    + 'destructor Destroy; end; begin end.'));
  { errori che si vedono solo eseguendo }
  AssertEquals('R 1:57 l''oggetto è nil: va creato con tuno.Create', ErrorOf('type TUno = class X: Integer; end; '
    + 'var Uno: TUno; begin Write(Uno.X) end.'));
  AssertEquals('R 1:89 l''oggetto è nil: va creato con tuno.Create', ErrorOf('type TUno = class procedure Fa; end; '
    + 'procedure TUno.Fa; begin end; var Uno: TUno; begin Uno.Fa end.'));
  AssertEquals('R 1:63 tipo non compatibile: atteso tuno, trovato tdue', ErrorOf('type TUno = class end; TDue = class end; '
    + 'var Uno: TUno; begin Uno := TDue.Create end.'));
  AssertEquals('R 1:45 tipo non compatibile: atteso tuno, trovato intero', ErrorOf('type TUno = class end; var Uno: TUno; '
    + 'begin Uno := 5 end.'));
  AssertEquals('R 1:30 un oggetto di una classe della pagina non si può dare a un oggetto del server',
    ErrorOf('type TUno = class end; begin Fake.Double(TUno.Create) end.'));
  AssertEquals('R 1:30 un oggetto di una classe della pagina non si può dare a un oggetto del server',
    ErrorOf('type TUno = class end; begin Fake.Stored := TUno.Create end.'));
end;

{ Tre classi in fila: un metodo virtual ridefinito due volte, uno non virtual nascosto, un costruttore. }
function TScriptTests.AnimalClasses: string;
begin
  Result := 'type TAnimale = class Nome: string; constructor Create(const Chi: string); '
    + 'function Verso: string; virtual; function Specie: string; function Frase: string; end; '
    + 'TCane = class(TAnimale) Trucchi: Integer; constructor Create(const Chi: string; Quanti: Integer); '
    + 'function Verso: string; override; function Specie: string; end; '
    + 'TCucciolo = class(TCane) function Verso: string; override; end; '
    + 'constructor TAnimale.Create(const Chi: string); begin Nome := Chi end; '
    + 'function TAnimale.Verso: string; begin Result := ''...'' end; '
    + 'function TAnimale.Specie: string; begin Result := ''animale'' end; '
    + 'function TAnimale.Frase: string; begin Result := Nome + '' fa '' + Verso end; '
    + 'constructor TCane.Create(const Chi: string; Quanti: Integer); begin inherited Create(Chi); Trucchi := Quanti end; '
    + 'function TCane.Verso: string; begin Result := ''bau'' end; '
    + 'function TCane.Specie: string; begin Result := ''cane'' end; '
    + 'function TCucciolo.Verso: string; begin Result := inherited Verso + '' piano'' end; ';
end;

procedure TScriptTests.ClassInheritance;
begin
  { campi e metodi della base; il metodo virtual è quello della classe dell'oggetto, anche chiamato dalla base }
  AssertEquals('Rex fa bau|3|Rex fa bau|Tom fa ...', Run(AnimalClasses() + 'var Cane: TCane; Animale: TAnimale; begin '
    + 'Cane := TCane.Create(''Rex'', 3); Write(Cane.Frase + ''|''); Write(Cane.Trucchi); Animale := Cane; '
    + 'Write(''|'' + Animale.Frase); Animale := TAnimale.Create(''Tom''); Write(''|'' + Animale.Frase) end.'));
  { un metodo non virtual segue il tipo della variabile; inherited in una funzione; tre gradini }
  AssertEquals('cane animale|Lea fa bau piano|2', Run(AnimalClasses() + 'var Cane: TCane; Animale: TAnimale; '
    + 'Cucciolo: TCucciolo; begin Cane := TCane.Create(''Rex'', 3); Animale := Cane; '
    + 'Write(Cane.Specie + '' '' + Animale.Specie); Cucciolo := TCucciolo.Create(''Lea'', 2); Animale := Cucciolo; '
    + 'Write(''|'' + Animale.Frase + ''|''); Write(Cucciolo.Trucchi) end.'));
  { is; da una variabile della base a una della classe derivata, se l'oggetto lo è davvero }
  AssertEquals('TrueTrueFalseFalseFalse3', Run(AnimalClasses() + 'var Cane: TCane; Animale, Nessuno: TAnimale; begin '
    + 'Animale := TCane.Create(''Rex'', 3); Write(Animale is TCane); Write(Animale is TAnimale); '
    + 'Write(Animale is TCucciolo); Write(Nessuno is TAnimale); Write(nil is TCane); Cane := Animale; '
    + 'Write(Cane.Trucchi) end.'));
  { oggetti di classi diverse nello stesso array; un parametro del tipo della base }
  AssertEquals('...baubau piano', Run(AnimalClasses() + 'var Tutti: array of TAnimale; Giro: Integer; '
    + 'procedure Scrivi(Animale: TAnimale); begin Write(Animale.Verso) end; begin SetLength(Tutti, 3); '
    + 'Tutti[0] := TAnimale.Create(''A''); Tutti[1] := TCane.Create(''B'', 0); Tutti[2] := TCucciolo.Create(''C'', 0); '
    + 'for Giro := 0 to 2 do Scrivi(Tutti[Giro]) end.'));
  { inherited da solo: stesso metodo, stessi argomenti; senza un metodo nella base non fa nulla;
    abstract; class(Base); senza corpo }
  AssertEquals('base 5 derivata 5|tondo|7', Run('type TBase = class constructor Create; procedure Dice(Numero: Integer); virtual; '
    + 'function Forma: string; virtual; abstract; end; '
    + 'TDerivata = class(TBase) Valore: Integer; constructor Create; procedure Dice(Numero: Integer); override; '
    + 'function Forma: string; override; end; TUguale = class(TDerivata); '
    + 'constructor TBase.Create; begin inherited end; '
    + 'procedure TBase.Dice(Numero: Integer); begin Write(''base ''); Write(Numero) end; '
    + 'constructor TDerivata.Create; begin inherited; Valore := 7 end; '
    + 'procedure TDerivata.Dice(Numero: Integer); begin inherited; Write('' derivata ''); Write(Numero) end; '
    + 'function TDerivata.Forma: string; begin Result := ''tondo'' end; '
    + 'var Base: TBase; Uguale: TUguale; begin Base := TDerivata.Create; Base.Dice(5); Write(''|'' + Base.Forma + ''|''); '
    + 'Uguale := TUguale.Create; Write(Uguale.Valore) end.'));
end;

procedure TScriptTests.ClassInheritanceErrors;
begin
  AssertEquals('C 1:19 tmanca non è una classe', ErrorOf('type TUno = class(TManca) end; begin end.'));
  AssertEquals('C 1:19 la classe tuno non è ancora dichiarata per intero', ErrorOf('type TUno = class(TUno) end; begin end.'));
  AssertEquals('C 1:53 niente da ridefinire: la classe base non ha il metodo «fa»', ErrorOf('type TUno = class end; '
    + 'TDue = class(TUno) procedure Fa; override; end; begin end.'));
  AssertEquals('C 1:67 fa non è «virtual» nella classe base', ErrorOf('type TUno = class procedure Fa; end; '
    + 'TDue = class(TUno) procedure Fa; override; end; begin end.'));
  AssertEquals('C 1:76 l''intestazione di tdue.fa è diversa da quella del metodo che ridefinisce', ErrorOf('type TUno = class '
    + 'procedure Fa; virtual; end; TDue = class(TUno) procedure Fa(Quanto: Integer); override; end; begin end.'));
  AssertEquals('C 1:65 membro doppio: x', ErrorOf('type TUno = class X: Integer; end; TDue = class(TUno) X: Integer; end; '
    + 'begin end.'));
  AssertEquals('C 1:7 «inherited» vale solo dentro un metodo', ErrorOf('begin inherited end.'));
  AssertEquals('C 1:63 la classe base non ha il metodo «manca»', ErrorOf('type TUno = class procedure Fa; end; '
    + 'procedure TUno.Fa; begin inherited Manca end; begin end.'));
  AssertEquals('C 1:112 tdue non ha il membro «solo»', ErrorOf('type TUno = class end; TDue = class(TUno) end; '
    + 'TTre = class(TUno) Solo: Integer; end; var Due: TDue; begin Due.Solo := 1 end.'));
  AssertEquals('C 1:41 «is» vuole il nome di una classe della pagina', ErrorOf('var Numero: Integer; begin Write(Numero is Integer) end.'));
  AssertEquals('R 1:100 tipo non compatibile: atteso tdue, trovato tuno', ErrorOf('type TUno = class end; TDue = class(TUno) end; '
    + 'var Uno: TUno; Due: TDue; begin Uno := TUno.Create; Due := Uno end.'));
  AssertEquals('R 1:98 metodo «abstract» mai ridefinito: tuno.fa', ErrorOf('type TUno = class procedure Fa; virtual; abstract; end; '
    + 'var Uno: TUno; begin Uno := TUno.Create; Uno.Fa end.'));
end;

{ Interfacce dichiarate nella pagina: una classe le realizza, una variabile di quel tipo tiene un oggetto
  di una qualunque di quelle classi. }
function TScriptTests.ShapeInterfaces: string;
begin
  Result := 'type IForma = interface function Area: Integer; function Nome: string; end; IColorata = '
    + 'interface(IForma) procedure Tingi(const Colore: string); end; TQuadro = class(IForma) Lato: '
    + 'Integer; constructor Create(Quanto: Integer); function Area: Integer; function Nome: string; '
    + 'end; TTondo = class(TQuadro, IColorata) Tinta: string; function Nome: string; procedure '
    + 'Tingi(const Colore: string); end; TCornice = class Dentro: IForma; end; constructor '
    + 'TQuadro.Create(Quanto: Integer); begin Lato := Quanto end; function TQuadro.Area: Integer; begin '
    + 'Result := Lato * Lato end; function TQuadro.Nome: string; begin Result := ''quadro'' end; '
    + 'function TTondo.Nome: string; begin Result := ''tondo '' + Tinta end; procedure '
    + 'TTondo.Tingi(const Colore: string); begin Tinta := Colore end; ';
end;

procedure TScriptTests.Interfaces;
var
  Host: TPspHost;
begin
  { una variabile del tipo dell'interfaccia tiene un oggetto di una classe che la realizza }
  AssertEquals('quadro9', Run(ShapeInterfaces() +
    'var Forma: IForma; begin Forma := TQuadro.Create(3); Write(Forma.Nome); Write(Forma.Area) end.'));
  { is con un'interfaccia: vale anche quella estesa e quella della classe base }
  AssertEquals('TrueTrueTrueTrueFalseFalse', Run(ShapeInterfaces() +
    'var Forma: IForma; Quadro: TQuadro; begin Quadro := TTondo.Create(1); Forma := Quadro; '
    + 'Write(Forma is IColorata); Write(Forma is TTondo); Write(Quadro is IForma); Write(Quadro is '
    + 'IColorata); Forma := TQuadro.Create(1); Write(Forma is IColorata); Write(nil is IForma) end.'));
  { in un array e in un parametro; da un'interfaccia a quella che estende; vale il metodo della classe dell'oggetto }
  AssertEquals('quadro;tondo blu;tondo blu', Run(ShapeInterfaces() +
    'var Forme: array of IForma; Colorata: IColorata; Giro: Integer; procedure Scrivi(Forma: IForma); '
    + 'begin Write(Forma.Nome + '';'') end; begin SetLength(Forme, 2); Forme[0] := TQuadro.Create(2); '
    + 'Colorata := TTondo.Create(1); Colorata.Tingi(''blu''); Forme[1] := Colorata; for Giro := 0 to 1 '
    + 'do Scrivi(Forme[Giro]); Write(Colorata.Nome) end.'));
  { un campo del tipo dell'interfaccia parte da nil; da un'interfaccia a una classe se l'oggetto lo è }
  AssertEquals('TrueFalsequadro2', Run(ShapeInterfaces() +
    'var Cornice: TCornice; Quadro: TQuadro; begin Cornice := TCornice.Create; Write(Cornice.Dentro = '
    + 'nil); Cornice.Dentro := TQuadro.Create(2); Write(Cornice.Dentro = nil); '
    + 'Write(Cornice.Dentro.Nome); Quadro := Cornice.Dentro; Write(Quadro.Lato) end.'));
  { un metodo «abstract» basta alla classe, lo scrive chi la estende }
  AssertEquals('fatto', Run(
    'type IUno = interface procedure Fa; end; TBase = class(IUno) procedure Fa; virtual; abstract; '
    + 'end; TVera = class(TBase) procedure Fa; override; end; procedure TVera.Fa; begin '
    + 'Write(''fatto'') end; var Uno: IUno; begin Uno := TVera.Create; Uno.Fa end.'));
  { un oggetto conservato con dentro un campo del tipo dell'interfaccia torna con la sua classe }
  Host := NewHost();
  FFake.Accepts := True;
  AssertEquals('', RunWith(Host, ShapeInterfaces() +
    'var Cornice: TCornice; begin Cornice := TCornice.Create; Cornice.Dentro := TTondo.Create(4); '
    + 'Fake.Keep := Cornice end.'));
  AssertEquals('tondo |True|16', RunWith(Host, ShapeInterfaces() +
    'var Letta: TCornice; begin Letta := Fake.Keep; Write(Letta.Dentro.Nome + ''|''); '
    + 'Write(Letta.Dentro is IColorata); Write(''|''); Write(Letta.Dentro.Area) end.'));
end;

procedure TScriptTests.InterfaceErrors;
begin
  AssertEquals('C 1:55 tdue non ha il metodo «fa» dell''interfaccia iuno',
    ErrorOf('type IUno = interface procedure Fa; end; TDue = class(IUno) end; begin end.'));
  AssertEquals('C 1:55 il metodo «fa» di tdue ha un''intestazione diversa da quella dell''interfaccia iuno',
    ErrorOf('type IUno = interface procedure Fa; end; TDue = class(IUno) procedure Fa(Quanto: Integer); end; '
    + 'procedure TDue.Fa(Quanto: Integer); begin end; begin end.'));
  AssertEquals('C 1:55 il metodo «fa» di tdue dev''essere «public»: lo chiede l''interfaccia iuno',
    ErrorOf('type IUno = interface procedure Fa; end; TDue = class(IUno) private procedure Fa; end; procedure '
    + 'TDue.Fa; begin end; begin end.'));
  AssertEquals('C 1:23 un''interfaccia dichiara solo procedure e funzioni',
    ErrorOf('type IUno = interface Campo: Integer; end; begin end.'));
  AssertEquals('C 1:70 iuno è un''interfaccia: gli oggetti si creano da una classe che la realizza',
    ErrorOf('type IUno = interface procedure Fa; end; var Uno: IUno; begin Uno := IUno.Create end.'));
  AssertEquals('C 1:52 iuno è un''interfaccia: i suoi metodi si scrivono nelle classi che la realizzano',
    ErrorOf('type IUno = interface procedure Fa; end; procedure IUno.Fa; begin end; begin end.'));
  AssertEquals('C 1:65 tuno non è un''interfaccia: la classe da estendere è una sola e va per prima',
    ErrorOf('type TUno = class end; IDue = interface end; TTre = class(IDue, TUno) end; begin end.'));
  AssertEquals('C 1:41 tuno non è un''interfaccia',
    ErrorOf('type TUno = class end; IDue = interface(TUno) end; begin end.'));
  AssertEquals('C 1:42 identificatore doppio: iuno',
    ErrorOf('type IUno = interface procedure Fa; end; IUno = interface end; begin end.'));
  AssertEquals('C 1:171 iuno non ha il membro «campo»',
    ErrorOf('type IUno = interface procedure Fa; end; TDue = class(IUno) Campo: Integer; procedure Fa; end; '
    + 'procedure TDue.Fa; begin end; var Uno: IUno; begin Uno := TDue.Create; Uno.Campo := 1 end.'));
  AssertEquals('R 1:81 tipo non compatibile: atteso iuno, trovato tdue',
    ErrorOf('type IUno = interface procedure Fa; end; TDue = class end; var Uno: IUno; begin Uno := '
    + 'TDue.Create end.'));
  AssertEquals('R 1:63 l''oggetto è nil: va creato con iuno.Create',
    ErrorOf('type IUno = interface procedure Fa; end; var Uno: IUno; begin Uno.Fa end.'));
end;

procedure TScriptTests.ClassPropertiesAndVisibility;
var
  Termometro: string;
begin
  { una proprietà sopra un campo, una sopra due metodi, una di sola lettura; private e protected }
  Termometro := 'type TTermometro = class private FGradi: Double; FLetture: Integer; '
    + 'function LeggiFahrenheit: Double; procedure ScriviFahrenheit(Valore: Double); '
    + 'protected function Etichetta: string; virtual; '
    + 'public property Gradi: Double read FGradi write FGradi; '
    + 'property Fahrenheit: Double read LeggiFahrenheit write ScriviFahrenheit; '
    + 'property Letture: Integer read FLetture; function Testo: string; end; '
    + 'TPreciso = class(TTermometro) protected function Etichetta: string; override; end; '
    + 'function TTermometro.LeggiFahrenheit: Double; begin Inc(FLetture); Result := FGradi * 9 / 5 + 32 end; '
    + 'procedure TTermometro.ScriviFahrenheit(Valore: Double); begin FGradi := (Valore - 32) * 5 / 9 end; '
    + 'function TTermometro.Etichetta: string; begin Result := ''gradi'' end; '
    + 'function TTermometro.Testo: string; begin Result := Etichetta + '' '' + FloatToStr(Gradi) end; '
    + 'function TPreciso.Etichetta: string; begin Result := inherited Etichetta + '' esatti'' end; ';
  AssertEquals('100 212 0 2|gradi esatti 0', Run(Termometro + 'var Uno: TTermometro; begin Uno := TTermometro.Create; '
    + 'Uno.Gradi := 100; Write(Uno.Gradi); Write('' ''); Write(Uno.Fahrenheit); Uno.Fahrenheit := 32; Write('' ''); '
    + 'Write(Uno.Gradi); Write('' ''); Write(Uno.Fahrenheit - 30 + Uno.Letture - 2); Uno := TPreciso.Create; '
    + 'Write(''|'' + Uno.Testo) end.'));
  { una proprietà passata a un parametro var e a Inc: letta, poi riscritta col suo metodo }
  AssertEquals('8 9', Run('type TConta = class private FValore: Integer; procedure Metti(Nuovo: Integer); '
    + 'public property Valore: Integer read FValore write Metti; end; '
    + 'procedure TConta.Metti(Nuovo: Integer); begin FValore := Nuovo + 1 end; '
    + 'procedure Cinque(var Numero: Integer); begin Numero := 5 end; '
    + 'var Conta: TConta; begin Conta := TConta.Create; Cinque(Conta.Valore); Inc(Conta.Valore); Write(Conta.Valore); '
    + 'Conta.Valore := Conta.Valore; Write('' ''); Write(Conta.Valore) end.'));
  AssertEquals('C 1:988 fgradi è «private» in ttermometro', ErrorOf(Termometro + 'var Uno: TTermometro; begin '
    + 'Uno := TTermometro.Create; Uno.FGradi := 1 end.'));
  AssertEquals('C 1:994 etichetta è «protected» in ttermometro', ErrorOf(Termometro + 'var Uno: TTermometro; begin '
    + 'Uno := TTermometro.Create; Write(Uno.Etichetta) end.'));
  AssertEquals('C 1:1008 fgradi è «private» in ttermometro', ErrorOf(Termometro + 'type TAltro = class(TTermometro) '
    + 'procedure Fa; end; procedure TAltro.Fa; begin FGradi := 1 end; begin end.'));
  AssertEquals('C 1:988 qui non si può assegnare un valore', ErrorOf(Termometro + 'var Uno: TTermometro; begin '
    + 'Uno := TTermometro.Create; Uno.Letture := 1 end.'));
  AssertEquals('C 1:49 manca non è un campo né un metodo della classe', ErrorOf('type TUno = class '
    + 'property Valore: Integer read Manca; end; begin end.'));
  AssertEquals('C 1:65 il campo ftesto non ha il tipo della proprietà', ErrorOf('type TUno = class FTesto: string; '
    + 'property Valore: Integer read FTesto; end; begin end.'));
  AssertEquals('C 1:28 la proprietà valore vuole «read» o «write»', ErrorOf('type TUno = class '
    + 'property Valore: Integer; end; begin end.'));
end;

{ Gli oggetti non passano da un'esecuzione all'altra, e il loro numero ha un tetto. }
procedure TScriptTests.ClassObjectsEndWithThePage;
var
  Host: TPspHost;
  Code: TPspCode;
  First, Second: TPspExecution;
  Problem: string;
begin
  Host := NewHost();
  Code := PspCompile('type TConto = class Giri: Integer; Altro: TConto; end; var Conto: TConto; Giro: Integer; '
    + 'begin for Giro := 1 to 20 do begin Conto := TConto.Create; Conto.Altro := Conto end; Inc(Conto.Giri); '
    + 'Write(Conto.Giri) end.', Host);
  First := TPspExecution.Create(Code, Host);
  First.Run();
  Second := TPspExecution.Create(Code, Host);
  Second.Run();
  AssertEquals('1', First.Output.ToString());
  AssertEquals('ogni esecuzione ha i suoi oggetti', '1', Second.Output.ToString());
  Second := TPspExecution.Create(Code, Host);
  Second.MaxObjects := 10;
  Problem := '';
  try
    Second.Run();
  except
    on E: EPspScriptError do
      if E.Kind = sekLimit then
        Problem := E.Message;
  end;
  AssertEquals('troppi oggetti creati (limite 10)', Problem);
end;

function TScriptTests.RunWith(Host: TPspHost; const Source: string): string;
var
  Execution: TPspExecution;
begin
  Execution := TPspExecution.Create(PspCompile(Source, Host), Host);
  Execution.Run();
  Result := Execution.Output.ToString();
end;

function TScriptTests.ProblemWith(Host: TPspHost; const Source: string): string;
begin
  Result := '';
  try
    RunWith(Host, Source);
  except
    on E: EPspScriptError do
      Result := E.Message;
  end;
end;

{ Un oggetto dato a chi lo conserva (Session, Application: qui Fake.Keep) si serializza, e chi
  lo rilegge, anche un'altra pagina, ne riceve uno nuovo della classe che ha lo stesso nome. }
procedure TScriptTests.ClassObjectsAreStored;
var
  Host: TPspHost;
  Cart, Animals: string;
begin
  Host := NewHost();
  FFake.Accepts := True;
  Cart := 'type TRiga = class Nome: string; Quanti: Integer; end; '
    + 'TCarrello = class Righe: array of TRiga; Totale: Double; Aperto: Boolean; Capo: TRiga; function Conta: Integer; end; '
    + 'function TCarrello.Conta: Integer; begin Result := Length(Righe) end; ';
  AssertEquals('', RunWith(Host, Cart + 'var Carrello: TCarrello; begin Carrello := TCarrello.Create; '
    + 'SetLength(Carrello.Righe, 2); Carrello.Righe[0] := TRiga.Create; Carrello.Righe[0].Nome := ''pane; 3:x''; '
    + 'Carrello.Righe[0].Quanti := 3; Carrello.Totale := 7.5; Carrello.Aperto := True; Fake.Keep := Carrello; '
    + 'Carrello.Totale := 99 end.'));
  { un'altra pagina: campi, array, oggetti dentro l'oggetto, nil; la modifica fatta dopo non c'è }
  AssertEquals('2|pane; 3:x|3|True|True|True|True', RunWith(Host, Cart + 'var Letto: TCarrello; begin Letto := Fake.Keep; '
    + 'Write(Letto.Conta); Write(''|''); Write(Letto.Righe[0].Nome); Write(''|''); Write(Letto.Righe[0].Quanti); Write(''|''); '
    + 'Write(Letto.Righe[1] = nil); Write(''|''); Write(Letto.Totale = 7.5); Write(''|''); Write(Letto.Aperto); Write(''|''); '
    + 'Write(Letto.Capo = nil) end.'));
  { ogni lettura dà un oggetto nuovo }
  AssertEquals('False', RunWith(Host, Cart + 'var Primo, Secondo: TCarrello; begin Primo := Fake.Keep; Secondo := Fake.Keep; '
    + 'Write(Primo = Secondo) end.'));
  { la classe è cambiata: un campo nuovo parte dal valore iniziale, uno sparito si ignora, uno che ha cambiato tipo pure }
  AssertEquals('pane; 3:x|0||1', RunWith(Host, 'type TRiga = class Nome: string; Prezzo: Integer; Quanti: string; end; '
    + 'TCarrello = class Righe: array of TRiga; Aperto: Integer; end; var Letto: TCarrello; begin Letto := Fake.Keep; '
    + 'Write(Letto.Righe[0].Nome); Write(''|''); Write(Letto.Righe[0].Prezzo); Write(''|''); Write(Letto.Righe[0].Quanti); '
    + 'Write(''|''); Write(Letto.Aperto + 1) end.'));
  { la pagina non dichiara la classe, o la variabile è di un'altra }
  AssertEquals('l''oggetto conservato è di una classe che questa pagina non dichiara: tcarrello (va dichiarata dove la vedono '
    + 'tutte le pagine che lo usano: before.psp o un file incluso)', ProblemWith(Host, 'begin Write(Fake.Keep = nil) end.'));
  AssertEquals('tipo non compatibile: atteso triga, trovato tcarrello', ProblemWith(Host, Cart + 'var Riga: TRiga; '
    + 'begin Riga := Fake.Keep end.'));
  AssertEquals('tipo non compatibile: atteso stringa, trovato oggetto della pagina', ProblemWith(Host, Cart + 'var Testo: string; '
    + 'begin Testo := Fake.Keep end.'));
  { si conserva la classe vera dell'oggetto: i metodi ridefiniti e «is» valgono ancora }
  Animals := AnimalClasses();
  AssertEquals('', RunWith(Host, Animals + 'var Animale: TAnimale; begin Animale := TCane.Create(''Fido'', 2); Fake.Keep := Animale end.'));
  AssertEquals('True Fido fa bau', RunWith(Host, Animals + 'var Animale: TAnimale; begin Animale := Fake.Keep; '
    + 'Write(Animale is TCane); Write('' ''); Write(Animale.Frase) end.'));
  { un oggetto conservato non è un testo }
  AssertEquals('Write non sa scrivere: oggetto della pagina', ProblemWith(Host, Animals + 'begin Write(Fake.Keep) end.'));
  { nil si conserva e torna nil }
  AssertEquals('True', RunWith(Host, Cart + 'var Vuoto, Letto: TRiga; begin Fake.Keep := Vuoto; Letto := Fake.Keep; '
    + 'Write(Letto = nil) end.'));
  { ciò che non si può conservare }
  AssertEquals('non si può conservare il campo «altro» di tuno: contiene sé stesso, o troppi oggetti uno dentro l''altro',
    ProblemWith(Host, 'type TUno = class Altro: TUno; end; var Uno: TUno; begin Uno := TUno.Create; Uno.Altro := Uno; '
    + 'Fake.Keep := Uno end.'));
  AssertEquals('non si può conservare il campo «cosa» di tuno: tiene un oggetto del server',
    ProblemWith(Host, 'type TUno = class Cosa: TFake; end; var Uno: TUno; begin Uno := TUno.Create; Uno.Cosa := Fake.Self; '
    + 'Fake.Keep := Uno end.'));
  { un testo guasto (un file di sessioni rovinato) è un errore della pagina, non una caduta }
  FFake.Kept.Text := 'o5:triga9:4:nome';
  AssertEquals('l''oggetto conservato non si legge: il testo è guasto', ProblemWith(Host, Cart + 'var Riga: TRiga; '
    + 'begin Riga := Fake.Keep end.'));
  FFake.Kept.Text := 'x';
  AssertEquals('l''oggetto conservato non si legge: il testo è guasto', ProblemWith(Host, Cart + 'var Riga: TRiga; '
    + 'begin Riga := Fake.Keep end.'));
end;

procedure TScriptTests.TryExceptAndFinally;
begin
  AssertEquals('prima preso dopo', Run('begin Write(''prima ''); try Write(StrToInt(''x'')); Write(''mai'') except Write(''preso'') end; '
    + 'Write('' dopo'') end.'));
  AssertEquals('bene', Run('begin try Write(''bene'') except Write(''mai'') end end.'));
  AssertEquals('corpo fine', Run('begin try Write(''corpo'') finally Write('' fine'') end end.'));
  { finally gira anche uscendo con Exit, e dopo un errore preso più fuori }
  AssertEquals('a fine b', Run('procedure Prova; begin try Write(''a''); Exit; Write(''mai'') finally Write('' fine'') end end; '
    + 'begin Prova; Write('' b'') end.'));
  AssertEquals('fine preso', Run('begin try try Write(1 div 0) finally Write(''fine'') end except Write('' preso'') end end.'));
  { un errore dentro una funzione chiamata: dopo «except» le variabili locali sono quelle giuste }
  AssertEquals('5', Run('function Rompe(Numero: Integer): Integer; begin Result := Numero div 0 end; '
    + 'function Prova: Integer; var Locale: Integer; begin Locale := 5; try Locale := Rompe(1) except end; Result := Locale end; '
    + 'begin Write(Prova) end.'));
  AssertEquals('ospite', Run('begin try Fake.Fail except Write(''ospite'') end end.'));
end;

procedure TScriptTests.Comments;
begin
  AssertEquals('123', Run('{ uno } begin Write(1); (* due' + Chr(10) + 'righe *) Write(2); // fine riga' + Chr(10) + 'Write(3) end.'));
end;

procedure TScriptTests.HostObjects;
begin
  AssertEquals('14 42', Run('begin Write(Fake.Double(7)); Write('' ''); Write(Fake.Answer) end.'));
  AssertEquals('messo', Run('begin Fake.Stored := ''messo''; Write(Fake.Stored) end.'));
  AssertEquals('messo', FFake.Stored);
  AssertEquals('[chiave]', Run('begin Write(Fake[''chiave'']) end.'));
  Run('begin Fake[''nome''] := ''valore'' end.');
  AssertEquals('nome=valore', FFake.Stored);
  { maiuscole e minuscole non contano, nemmeno per gli oggetti }
  AssertEquals('6', Run('BEGIN WRITE(fake.DOUBLE(3)) END.'));
end;

procedure TScriptTests.HostFunctionsAndObjectValues;
begin
  AssertEquals('8', Run('begin Write(Double(4)) end.'));
  AssertEquals('10', Run('var Altro: TFake; begin Altro := Fake.Self; Write(Altro.Double(5)) end.'));
end;

procedure TScriptTests.CodeRunsManyTimes;
var
  Host: TPspHost;
  Code: TPspCode;
  First, Second: TPspExecution;
begin
  Host := NewHost();
  Code := PspCompile('var Conto: Integer; Nomi: array of string; begin Inc(Conto); SetLength(Nomi, Length(Nomi) + 1); '
    + 'Write(Conto); Write(Length(Nomi)) end.', Host);
  First := TPspExecution.Create(Code, Host);
  First.Run();
  Second := TPspExecution.Create(Code, Host);
  Second.Run();
  AssertEquals('11', First.Output.ToString());
  AssertEquals('ogni esecuzione parte da zero', '11', Second.Output.ToString());
end;

procedure TScriptTests.CompileErrors;
begin
  AssertEquals('C 1:7 identificatore sconosciuto: manca', ErrorOf('begin Manca := 1 end.'));
  AssertEquals('C 2:3 identificatore sconosciuto: scrivi', ErrorOf('begin' + Chr(10) + '  Scrivi(1)' + Chr(10) + 'end.'));
  AssertEquals('C 1:25 identificatore doppio: conto', ErrorOf('var Conto: Integer; var Conto: string; begin end.'));
  AssertEquals('C 1:5 identificatore doppio: fake', ErrorOf('var Fake: Integer; begin end.'));
  AssertEquals('C 1:12 tipo sconosciuto: tmistero', ErrorOf('var Conto: TMistero; begin end.'));
  AssertEquals('C 1:16 atteso «;» oppure «end», trovato «write»', ErrorOf('begin Write(1) Write(2) end.'));
  AssertEquals('C 1:15 atteso «then», trovato «write»', ErrorOf('begin if True Write(1) end.'));
  AssertEquals('C 1:13 stringa non chiusa', ErrorOf('begin Write(''aperta) end.'));
  AssertEquals('C 1:7 commento non chiuso', ErrorOf('begin { aperto end.'));
  AssertEquals('C 1:7 copy: numero di argomenti sbagliato', ErrorOf('begin Copy(''a'', 1) end.'));
  AssertEquals('C 1:74 somma: attesi 2 argomenti, trovati 1', ErrorOf('function Somma(Primo, Secondo: Integer): '
    + 'Integer; begin end; begin Write(Somma(1)) end.'));
  AssertEquals('C 1:7 Break: «break» fuori da un ciclo', 'C 1:7 Break: ' + Copy(ErrorOf('begin Break end.'), 6, 100));
  AssertEquals('C 1:7 fake non ha il membro «manca»', ErrorOf('begin Fake.Manca end.'));
  AssertEquals('C 1:42 scrive è una procedura: non dà un valore', ErrorOf('procedure Scrive; begin end; begin Write(Scrive) end.'));
  AssertEquals('C 1:24 qui non si può assegnare un valore', ErrorOf('const Fisso = 1; begin Fisso := 2 end.'));
  AssertEquals('C 1:62 passa: l''argomento 1 dev''essere una variabile', ErrorOf('procedure Passa(var Numero: Integer); '
    + 'begin end; begin Passa(5) end.'));
  AssertEquals('C 1:10 atteso «.», trovato la fine del testo', ErrorOf('begin end'));
  AssertEquals('C 1:1 atteso «begin», trovato «write»', ErrorOf('Write(1)'));
  AssertEquals('C 1:10 dichiarata «forward» ma mai scritta: dopo', ErrorOf('function Dopo: Integer; forward; begin end.'));
  AssertEquals('C 1:15 carattere inatteso', ErrorOf('begin Write(1 ? 2) end.'));
end;

procedure TScriptTests.RuntimeErrors;
begin
  { la posizione è l'inizio dell'istruzione, anche dopo il ritorno da una funzione }
  AssertEquals('R 1:63 divisione per zero', ErrorOf('function Uno: Integer; begin Result := 1 end; begin Write(1); Write(Uno div 0) end.'));
  AssertEquals('R 1:7 divisione per zero', ErrorOf('begin Write(1 div 0) end.'));
  AssertEquals('R 1:7 divisione per zero', ErrorOf('begin Write(1 / 0) end.'));
  AssertEquals('R 2:3 «12x» non è un numero intero', ErrorOf('begin' + Chr(10) + '  Write(StrToInt(''12x''))' + Chr(10) + 'end.'));
  AssertEquals('R 1:59 indice 3 fuori dall''array (lungo 2)', ErrorOf('var Numeri: array of Integer; begin SetLength(Numeri, 2); '
    + 'Write(Numeri[3]) end.'));
  AssertEquals('R 1:42 posizione 5 fuori dalla stringa (lunga 3)', ErrorOf('var Testo: string; begin Testo := ''abc''; '
    + 'Write(Testo[5]) end.'));
  AssertEquals('R 1:7 rifiutato dall''ospite', ErrorOf('begin Fake.Fail end.'));
end;

procedure TScriptTests.TypeErrors;
begin
  AssertEquals('R 1:27 tipo non compatibile: atteso intero, trovato stringa', ErrorOf('var Conto: Integer; begin Conto := ''testo'' end.'));
  AssertEquals('R 1:27 tipo non compatibile: atteso intero, trovato reale', ErrorOf('var Conto: Integer; begin Conto := 1.5 end.'));
  AssertEquals('R 1:26 tipo non compatibile: atteso stringa, trovato intero', ErrorOf('var Testo: string; begin Testo := 5 end.'));
  AssertEquals('R 1:7 non si possono sommare stringa e intero', ErrorOf('begin Write(''a'' + 1) end.'));
  AssertEquals('R 1:7 atteso un booleano, trovato intero', ErrorOf('begin if 1 then Write(1) end.'));
  AssertEquals('R 1:52 tipo non compatibile: atteso intero, trovato stringa', ErrorOf('procedure Vuole(Numero: Integer); begin end; '
    + 'begin Vuole(''testo'') end.'));
  AssertEquals('R 1:7 atteso un intero, trovato stringa', ErrorOf('begin IntToStr(''a'') end.'));
end;

procedure TScriptTests.Limits;
begin
  AssertEquals('L', Copy(ErrorOf('begin while True do begin end end.'), 0, 1));
  AssertEquals('L', Copy(ErrorOf('var Giro: Integer; begin for Giro := 1 to 500 do Write(''0123456789'') end.'), 0, 1));
  AssertEquals('L', Copy(ErrorOf('procedure Senza; begin Senza end; begin Senza end.'), 0, 1));
  { un testo che raddoppia è fermato alla lunghezza, molto prima delle istruzioni }
  AssertEquals('L 1:63 testo troppo lungo (limite 1000 byte)',
    ErrorOf('var Testo: string; begin Testo := ''0123456789''; while True do Testo := Testo + Testo end.'));
  AssertEquals('un testo sotto il limite si compone', '',
    ErrorOf('var Testo: string; Giro: Integer; begin Testo := ''''; for Giro := 1 to 99 do Testo := Testo + ''0123456789'' end.'));
  { «except» non prende il superamento di un limite }
  AssertEquals('L', Copy(ErrorOf('begin try while True do begin end except Write(''preso'') end end.'), 0, 1));
end;

procedure TScriptTests.StopEndsThePage;
var
  Host: TPspHost;
  Execution: TPspExecution;
begin
  Host := NewHost();
  Execution := TPspExecution.Create(PspCompile('var Giro: Integer; begin for Giro := 1 to 5 do begin Write(Giro); '
    + 'if Giro = 2 then Fake.Double(Giro) end end.', Host), Host);
  Execution.MaxSteps := 14;
  try
    Execution.Run();
  except
    on E: EPspScriptError do
      Execution.Stop();
  end;
  AssertTrue(Execution.Stopped());
  Execution.Emit('ignorato');
  AssertEquals('12', Copy(Execution.Output.ToString(), 0, 2));
end;

procedure TScriptTests.NumberParsing;
var
  Whole: Int64;
  Real: Float64;
begin
  AssertTrue(PspParseInteger('  42', Whole));
  AssertEquals(42, Int(Whole));
  AssertTrue(PspParseInteger('$1F', Whole));
  AssertEquals(31, Int(Whole));
  AssertFalse(PspParseInteger('', Whole));
  AssertFalse(PspParseInteger('4 ', Whole));
  AssertFalse(PspParseInteger('99999999999999999999', Whole));
  AssertTrue(PspParseFloat('-2.5e1', Real));
  AssertEquals('-25', PspFloatText(Real));
  AssertFalse(PspParseFloat('.', Real));
  AssertFalse(PspParseFloat('1e', Real));
  AssertEquals('1.5E-7', PspFloatText(0.00000015));
end;

initialization
  RegisterTest(TScriptTests);

end.
