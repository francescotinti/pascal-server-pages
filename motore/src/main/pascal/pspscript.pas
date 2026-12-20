{ L'interprete del Pascal delle pagine, per la versione Blaise (nella versione per Free Pascal
  lo fa Pascal Script). Legge il testo prodotto da psptranslate, costruisce un albero una volta
  sola (PspCompile) e lo esegue quante volte si vuole (TPspExecution): l'albero non cambia
  durante l'esecuzione, perciò può essere tenuto in cache e usato da più richieste insieme.

  Che cosa capisce: sezioni var e const, procedure e funzioni (parametri per valore, const, var;
  variabili locali; Result; forward), if, while, repeat, for, case, try..except, try..finally,
  Exit, Break, Continue; interi a 64 bit, reali, stringhe, booleani, array dinamici, record
  e classi con campi, metodi, costruttori, ereditarietà, proprietà e visibilità (sezione type). Le classi ci sono solo qui: Pascal
  Script non le ha, e una pagina che le usa non gira sulla versione per Free Pascal.

  Le pagine vedono il Pascal classico, non il dialetto di Blaise: stringhe contate da 1, Pos dà 0
  se non trova. Come in Pascal Script, «and» e «or» valutano sempre tutti e due gli operandi.

  Lo script non vede file, processi o rete: solo le funzioni predefinite qui sotto e gli oggetti
  che l'ospite registra uno per uno (TPspHost). }
unit pspscript;

interface

uses
  SysUtils, StrUtils, Generics.Collections, pspnumber;

const
  PspDefaultMaxSteps = 20000000;
  PspDefaultMaxOutput = 8388608;
  { quanto può essere lungo un testo nato da una concatenazione: senza, un testo che raddoppia
    in un ciclo prende gigabyte prima che il limite delle istruzioni lo fermi }
  PspDefaultMaxText = 8388608;
  PspDefaultMaxCallDepth = 200;
  PspDefaultMaxNesting = 1200;
  { quanti oggetti una pagina può creare con Classe.Create }
  PspDefaultMaxObjects = 1000000;
  { quanti oggetti uno dentro l'altro si possono conservare in Session o Application }
  PspMaxStoredDepth = 32;
  PspBrokenStored = 'l''oggetto conservato non si legge: il testo è guasto';
  { chi può usare un membro di una classe della pagina: tutti, la classe e chi la estende, la sola classe }
  PspPublic = 0;
  PspProtected = 1;
  PspPrivate = 2;

type
  TPspScriptErrorKind = (sekCompile, sekRuntime, sekLimit);

  { Row e Col sono la posizione nel testo dello script, da 1; 0 se non c'è. }
  EPspScriptError = class(Exception)
  public
    Kind: TPspScriptErrorKind;
    Row, Col: Int;
    constructor CreateAt(AKind: TPspScriptErrorKind; ARow, ACol: Int; const Msg: string);
  end;

  TPspValueKind = (vkNone, vkInteger, vkFloat, vkString, vkBoolean, vkObject, vkArray, vkRecord, vkInstance, vkSnapshot);

  { Un valore dello script. Un booleano sta in IntValue (0 o 1); un oggetto dell'ospite, un
    array, un record o un oggetto di una classe della pagina (vkInstance; nil se Ref è nil) in Ref.
    vkSnapshot è un oggetto della pagina serializzato, col testo in Text: esiste solo fra
    l'interprete e gli oggetti dell'ospite che lo conservano (Session, Application). }
  TPspValue = record
    Kind: TPspValueKind;
    IntValue: Int64;
    FloatValue: Float64;
    Text: string;
    Ref: TObject;
    { Un valore «variante», come quelli di Session e Application: porta il suo tipo vero e si
      converte da solo dove ne serve un altro (PspLoose). Solo l'ospite ne crea. }
    Loose: Boolean;
  end;

  { Un oggetto che l'ospite offre alle pagine. Member arriva in minuscolo; '' è la proprietà
    predefinita (Oggetto['chiave']). In un'assegnazione (Oggetto.Membro := Valore) IsAssignment
    è vero e il valore è l'ultimo degli argomenti. Un errore si segnala con una Exception. }
  TPspHostObject = class
  public
    { Da ridefinire tutti e due. Non sono «abstract» per un difetto di Blaise (0.17.0-SNAPSHOT, e23fa5c0): una
      classe di un'altra unità che non li ridefinisce (TPageObject, TPspBeanObject), ricompilata da sola,
      chiede al collegamento il nome del metodo senza corpo, e il programma non parte. }
    function HasMember(const Member: string): Boolean; virtual;
    function Invoke(const Member: string; Args: TList<TPspValue>; IsAssignment: Boolean): TPspValue; virtual;
    { Ciò che conta quando una pagina confronta due oggetti con = o <>: di solito l'oggetto stesso. }
    function Identity: TObject; virtual;
    { Vero per chi conserva gli oggetti delle classi delle pagine: li riceve serializzati
      (vkSnapshot) e così li restituisce. Gli altri non ne ricevono mai. }
    function AcceptsPageObjects: Boolean; virtual;
  end;

  { Ciò che lo script può vedere oltre alle funzioni predefinite. }
  TPspHost = class
  private
    FNames: TList<String>;
    FObjects: TList<TPspHostObject>;
    FTypeNames: TList<String>;
    FRecordNames: TList<String>;
    FRecordTypes: TList<TPspType>;
  public
    { Funzioni libere dell'ospite (un nome senza oggetto davanti); può mancare. }
    Functions: TPspHostObject;
    constructor Create;
    procedure AddObject(const Name: string; Instance: TPspHostObject);
    { Un nome di tipo che le pagine possono usare per le variabili che tengono un oggetto. }
    procedure AddTypeName(const Name: string);
    function Find(const Name: string): TPspHostObject;
    function IsTypeName(const Name: string): Boolean;
    { Un record che l'ospite dà alle pagine come tipo già dichiarato (le date). Il tipo è uno solo per
      tutto il programma e non cambia più: lo vedono insieme tutte le richieste. Un suo membro che non
      è un campo è una funzione dell'ospite di nome «tipo.membro», che riceve il record per primo. }
    procedure AddRecordType(const Name: string; RecordType: TPspType);
    function RecordType(const Name: string): TPspType;
  end;

  TPspTypeKind = (tyInteger, tyFloat, tyString, tyChar, tyBoolean, tyArray, tyObject, tyRecord, tyClass);

  TPspProperty = class;

  TPspType = class
  public
    Kind: TPspTypeKind;
    Element: TPspType;
    { per un record e per una classe }
    FieldNames: TList<String>;
    FieldTypes: TList<TPspType>;
    { solo per una classe dichiarata nella pagina: il nome, e per ogni metodo (costruttori
      compresi) il nome e la sua procedura, come indice in TPspCode.Routines. Complete è falso
      finché c'è solo «T = class;». }
    Title: string;
    MethodNames: TList<String>;
    MethodRoutines: TList<Int>;
    Complete: Boolean;
    { la classe estesa, nil se non ce n'è: campi e metodi della base stanno in testa agli
      elenchi, alle stesse posizioni, e un metodo ridefinito (override) prende il posto del suo }
    Parent: TPspType;
    { per ogni campo chi può usarlo (PspPublic, PspProtected, PspPrivate) e la classe che lo dichiara }
    FieldVisibility: TList<Int>;
    FieldOwners: TList<TPspType>;
    Properties: TList<TPspProperty>;
    { Un'interfaccia dichiarata nella pagina è una classe di soli metodi senza corpo (IsInterface),
      che non si crea. Per una classe, Interfaces elenca quelle che dichiara di realizzare, comprese
      quelle della classe che estende; nil se non ce ne sono. }
    IsInterface: Boolean;
    Interfaces: TList<TPspType>;
  end;

  { Una proprietà di una classe della pagina: si legge e si scrive passando per un campo
    (posizione fra i campi) o per un metodo (posizione fra i metodi); -1 dove non c'è. }
  TPspProperty = class
  public
    Name: string;
    ValueType: TPspType;
    ReadField, ReadMethod, WriteField, WriteMethod: Int;
    Visibility: Int;
    OwnerClass: TPspType;
  end;

  TPspArray = class
  public
    Items: array of TPspValue;
    ElementType: TPspType;
  end;

  TPspRecord = class
  public
    Fields: array of TPspValue;
    RecordType: TPspType;
  end;

  { Un oggetto di una classe dichiarata nella pagina. A differenza di un record non si copia:
    due variabili possono tenere lo stesso oggetto. }
  TPspInstance = class
  public
    Fields: array of TPspValue;
    InstanceType: TPspType;
  end;

  TPspNodeKind = (nkConst, nkGlobal, nkLocal, nkIndex, nkField, nkUnary, nkBinary, nkCallRoutine,
    nkCallBuiltin, nkHostCall, nkHostFunction, nkHostObject, nkBlock, nkAssign, nkIf, nkWhile, nkRepeat, nkFor,
    nkCase, nkCaseArm, nkRange, nkTryExcept, nkTryFinally, nkExit, nkBreak, nkContinue,
    nkCallStatement, nkEmpty, nkMember, nkCallMethod, nkNew, nkCallInherited, nkIs, nkProperty);

  TPspOperation = (opAdd, opSubtract, opMultiply, opDivide, opIntDivide, opModulo, opAnd, opOr,
    opXor, opShiftLeft, opShiftRight, opEqual, opNotEqual, opLess, opLessEqual, opGreater,
    opGreaterEqual, opNegate, opNot);

  { Un nodo dell'albero. Il significato di First..Fourth e Items dipende da Kind. }
  TPspNode = class
  public
    Kind: TPspNodeKind;
    Row, Col: Int;
    First, Second, Third, Fourth: TPspNode;
    Items: TList<TPspNode>;
    Value: TPspValue;
    Slot: Int;
    Name: string;
    Operation: TPspOperation;
    Descending: Boolean;
    ReadOnly: Boolean;
    { in nkCallMethod: la chiamata passa per una variabile il cui tipo è un'interfaccia, e il metodo
      si cerca per nome (Name) nella classe dell'oggetto invece che per posizione }
    ByName: Boolean;
    ValueType: TPspType;
  end;

  TPspRoutine = class
  public
    Name: string;
    HasResult: Boolean;
    ParamCount: Int;
    { Un tipo per casella: la 0 è Result, poi i parametri, poi le variabili locali. }
    SlotTypes: TList<TPspType>;
    ByReference: TList<Boolean>;
    Body: TPspNode;
    Row, Col: Int;
    { Un metodo di una classe della pagina: la casella 1 è Self e conta fra i parametri. }
    IsMethod, IsConstructor, IsVirtual, IsAbstract: Boolean;
    OwnerClass: TPspType;
    Visibility: Int;
  end;

  { Uno script letto e controllato, pronto da eseguire. }
  TPspCode = class
  public
    GlobalTypes: TList<TPspType>;
    { le classi dichiarate nella pagina: servono per ricostruire un oggetto conservato }
    Classes: TList<TPspType>;
    Routines: TList<TPspRoutine>;
    HostNames: TList<String>;
    Initialisers: TPspNode;
    Main: TPspNode;
  end;

  TPspFrame = class
  public
    Slots: array of TPspValue;
  end;

  TPspSignal = (sgNone, sgBreak, sgContinue, sgExit, sgStop);

  { Un'esecuzione di uno script: tiene variabili e output, e si usa una volta sola. }
  TPspExecution = class
  private
    FCode: TPspCode;
    FHost: TPspHost;
    FHostObjects: TList<TPspHostObject>;
    FGlobals: array of TPspValue;
    FFrame: TPspFrame;
    FSignal: TPspSignal;
    FSteps: Int64;
    FCallDepth, FNesting: Int;
    FRow, FCol: Int;
    { gli oggetti creati dalla pagina: alla fine si svuotano, perché due che si tengono a
      vicenda non verrebbero mai rilasciati }
    FInstances: TList<TPspInstance>;
    procedure Fail(Node: TPspNode; const Msg: string);
    procedure Limit(const Msg: string);
    function DefaultValue(Wanted: TPspType): TPspValue;
    function Coerce(const Value: TPspValue; Wanted: TPspType; Node: TPspNode): TPspValue;
    function NewInstanceOf(ClassType: TPspType): TPspInstance;
    function Pack(const Value: TPspValue; const Where: string; Depth: Int; Node: TPspNode): string;
    function UnpackUntil(const Stored: string; var Position: Int; Terminator: Int; Node: TPspNode): string;
    function UnpackCount(const Stored: string; var Position: Int; Node: TPspNode): Int;
    function UnpackText(const Stored: string; var Position: Int; Node: TPspNode): string;
    function Unpack(const Stored: string; var Position: Int; Wanted: TPspType; Node: TPspNode): TPspValue;
    function LooseNumber(const Value: TPspValue; Node: TPspNode): TPspValue;
    function NumberOf(Node: TPspNode): TPspValue;
    procedure Harmonise(var Left, Right: TPspValue; Node: TPspNode);
    function Truth(Node: TPspNode): Boolean;
    function IntegerOf(Node: TPspNode): Int64;
    function TextOf(Node: TPspNode): string;
    function Compare(const Left, Right: TPspValue; Node: TPspNode): Int;
    function Evaluate(Node: TPspNode): TPspValue;
    function EvaluateNode(Node: TPspNode): TPspValue;
    function EvaluateBinary(Node: TPspNode): TPspValue;
    function EvaluateUnary(Node: TPspNode): TPspValue;
    function EvaluateIndex(Node: TPspNode): TPspValue;
    function RecordOf(Node: TPspNode): TPspRecord;
    function CopyRecord(Source: TPspRecord): TPspValue;
    function InstanceOf(Node: TPspNode): TPspInstance;
    function NewInstance(Node: TPspNode): TPspValue;
    procedure ReleaseInstances;
    function CallRoutine(Node: TPspNode): TPspValue;
    function CallBuiltin(Node: TPspNode): TPspValue;
    function CallHost(Node: TPspNode; Assigned: Boolean; const NewValue: TPspValue): TPspValue;
    procedure Store(Target: TPspNode; const Value: TPspValue);
    procedure Execute(Node: TPspNode);
    procedure ExecuteNode(Node: TPspNode);
    procedure ExecuteFor(Node: TPspNode);
    procedure ExecuteCase(Node: TPspNode);
    procedure ExecuteTryExcept(Node: TPspNode);
    function LoopEnds: Boolean;
    procedure Tick(Node: TPspNode);
  public
    Output: TStringBuilder;
    MaxSteps: Int64;
    MaxOutput, MaxText, MaxCallDepth, MaxNesting, MaxObjects: Int;
    constructor Create(ACode: TPspCode; AHost: TPspHost);
    procedure Run;
    { Aggiunge testo all'output (lo fa Write; può farlo anche l'ospite). }
    procedure Emit(const Text: string);
    { Ferma lo script senza errore: ciò che resta non viene eseguito. }
    procedure Stop;
    function Stopped: Boolean;
    property Steps: Int64 read FSteps;
  end;

{ Legge e controlla lo script. Host dice quali oggetti e funzioni esistono (i loro membri sono
  controllati qui); può essere un altro, con gli stessi nomi, da quello usato per eseguire. }
function PspCompile(const Source: string; Host: TPspHost): TPspCode;

function PspNone: TPspValue;
function PspInteger(Number: Int64): TPspValue;
function PspFloat(Number: Float64): TPspValue;
function PspText(const Text: string): TPspValue;
function PspBoolean(Flag: Boolean): TPspValue;
function PspObject(Instance: TObject): TPspValue;
{ Lo stesso valore, segnato come «variante»: vedi TPspValue.Loose. }
function PspLoose(const Value: TPspValue): TPspValue;
{ Un valore «variante» nel tipo che serve; Falso se non si può convertire. Un reale diventa intero
  arrotondando al pari, un booleano vale -1 o 0, un testo dev'essere scritto come un numero. }
function PspLooseToInteger(const Value: TPspValue; out Number: Int64): Boolean;
function PspLooseToFloat(const Value: TPspValue; out Number: Float64): Boolean;
function PspLooseToBoolean(const Value: TPspValue; out Flag: Boolean): Boolean;

{ Il testo di un valore come lo scrive Write. }
function PspValueText(const Value: TPspValue): string;
function PspFloatText(Number: Float64): string;
function PspParseInteger(const Text: string; out Number: Int64): Boolean;
function PspParseFloat(const Text: string; out Number: Float64): Boolean;

implementation

{ ------------------------------------------------------------------ valori }

constructor EPspScriptError.CreateAt(AKind: TPspScriptErrorKind; ARow, ACol: Int; const Msg: string);
begin
  inherited Create(Msg);
  Kind := AKind;
  Row := ARow;
  Col := ACol;
end;

function PspNone: TPspValue;
begin
  Result.Kind := vkNone;
  Result.IntValue := 0;
  Result.FloatValue := 0.0;
  Result.Text := '';
  Result.Ref := nil;
  Result.Loose := False;
end;

function PspLoose(const Value: TPspValue): TPspValue;
begin
  Result := Value;
  Result.Loose := True;
end;

function PspInteger(Number: Int64): TPspValue;
begin
  Result := PspNone();
  Result.Kind := vkInteger;
  Result.IntValue := Number;
end;

function PspFloat(Number: Float64): TPspValue;
begin
  Result := PspNone();
  Result.Kind := vkFloat;
  Result.FloatValue := Number;
end;

function PspText(const Text: string): TPspValue;
begin
  Result := PspNone();
  Result.Kind := vkString;
  Result.Text := Text;
end;

function PspBoolean(Flag: Boolean): TPspValue;
begin
  Result := PspNone();
  Result.Kind := vkBoolean;
  if Flag then
    Result.IntValue := 1;
end;

function PspObject(Instance: TObject): TPspValue;
begin
  Result := PspNone();
  Result.Kind := vkObject;
  Result.Ref := Instance;
end;

function IntegerToFloat(Number: Int64): Float64;
begin
  Result := Number;
end;

function IsDigitCode(Code: Int): Boolean;
begin
  Result := (Code >= 48) and (Code <= 57);
end;

function IsLetterCode(Code: Int): Boolean;
begin
  Result := ((Code >= 65) and (Code <= 90)) or ((Code >= 97) and (Code <= 122)) or (Code = 95);
end;

function HexDigitValue(Code: Int): Int;
begin
  if IsDigitCode(Code) then
    Result := Code - 48
  else if (Code >= 65) and (Code <= 70) then
    Result := Code - 55
  else if (Code >= 97) and (Code <= 102) then
    Result := Code - 87
  else
    Result := -1;
end;

function ByteAt(const Text: string; Position: Int): Int;
begin
  if (Position < 0) or (Position >= Length(Text)) then
    Result := 0
  else
    Result := Text[Position];
end;

function PspParseInteger(const Text: string; out Number: Int64): Boolean;
var
  Position, Digits, Digit: Int;
  Negative: Boolean;
begin
  Result := False;
  Number := 0;
  Position := 0;
  while ByteAt(Text, Position) = 32 do
    Inc(Position);
  Negative := ByteAt(Text, Position) = 45;
  if Negative or (ByteAt(Text, Position) = 43) then
    Inc(Position);
  Digits := 0;
  if ByteAt(Text, Position) = 36 then
  begin
    Inc(Position);
    while HexDigitValue(ByteAt(Text, Position)) >= 0 do
    begin
      Digit := HexDigitValue(ByteAt(Text, Position));
      Number := Number * 16 + Digit;
      Inc(Position);
      Inc(Digits);
    end;
    if Digits > 15 then
      Exit;
  end
  else
  begin
    while IsDigitCode(ByteAt(Text, Position)) do
    begin
      Number := Number * 10 + (ByteAt(Text, Position) - 48);
      Inc(Position);
      Inc(Digits);
      if Digits > 18 then
        Exit;
    end;
  end;
  if (Digits = 0) or (Position <> Length(Text)) then
    Exit;
  if Negative then
    Number := -Number;
  Result := True;
end;

function PspParseFloat(const Text: string; out Number: Float64): Boolean;
var
  Position, Digits, Kept, Exponent, Written, Count: Int;
  Negative, NegativeExponent, AfterDot: Boolean;
  Whole: Int64;
  Mantissa, Scale: Float64;
begin
  Result := False;
  Number := 0.0;
  Position := 0;
  while ByteAt(Text, Position) = 32 do
    Inc(Position);
  Negative := ByteAt(Text, Position) = 45;
  if Negative or (ByteAt(Text, Position) = 43) then
    Inc(Position);
  { le prime 18 cifre stanno esatte in un intero; le altre spostano solo l'esponente }
  Whole := 0;
  Digits := 0;
  Kept := 0;
  Exponent := 0;
  AfterDot := False;
  while IsDigitCode(ByteAt(Text, Position)) or ((ByteAt(Text, Position) = 46) and not AfterDot) do
  begin
    if ByteAt(Text, Position) = 46 then
      AfterDot := True
    else
    begin
      Inc(Digits);
      if Kept < 18 then
      begin
        Whole := Whole * 10 + (ByteAt(Text, Position) - 48);
        if Whole > 0 then
          Inc(Kept);
        if AfterDot then
          Dec(Exponent);
      end
      else if not AfterDot then
        Inc(Exponent);
    end;
    Inc(Position);
  end;
  if Digits = 0 then
    Exit;
  if (ByteAt(Text, Position) = 69) or (ByteAt(Text, Position) = 101) then
  begin
    Inc(Position);
    NegativeExponent := ByteAt(Text, Position) = 45;
    if NegativeExponent or (ByteAt(Text, Position) = 43) then
      Inc(Position);
    Written := 0;
    Count := 0;
    while IsDigitCode(ByteAt(Text, Position)) do
    begin
      if Written < 10000 then
        Written := Written * 10 + (ByteAt(Text, Position) - 48);
      Inc(Position);
      Inc(Count);
    end;
    if Count = 0 then
      Exit;
    if NegativeExponent then
      Exponent := Exponent - Written
    else
      Exponent := Exponent + Written;
  end;
  if Position <> Length(Text) then
    Exit;
  if (Exponent > 400) or (Exponent < -400) then
    Exit;
  { gli zeri in coda dopo la virgola si tolgono da interi: 9007199254740993.0 è quel numero
    intero, senza una divisione in più che arrotonderebbe due volte }
  while (Exponent < 0) and (Whole <> 0) and (Whole mod 10 = 0) do
  begin
    Whole := Whole div 10;
    Inc(Exponent);
  end;
  Mantissa := Whole;
  { 10^22 è l'ultima potenza di dieci esatta in un reale. Con al più 15 cifre e un esponente
    fino a 22 l'arrotondamento è uno solo, quindi il numero è quello giusto; ciò che avanza
    dell'esponente passa alla mantissa finché resta un intero esatto (1e25 = 1000 × 10^22).
    Oltre (più di 15 cifre, esponenti molto grandi o molto piccoli) si scala a pezzi e
    l'ultima cifra del numero letto può differire da quella di Free Pascal. }
  while (Exponent > 22) and (Mantissa < 900000000000000.0) do
  begin
    Mantissa := Mantissa * 10.0;
    Dec(Exponent);
  end;
  while Exponent > 22 do
  begin
    Mantissa := Mantissa * 1e22;
    Exponent := Exponent - 22;
  end;
  while Exponent < -22 do
  begin
    Mantissa := Mantissa / 1e22;
    Exponent := Exponent + 22;
  end;
  Scale := 1.0;
  for Count := 1 to Abs(Exponent) do
    Scale := Scale * 10.0;
  if Exponent < 0 then
    Number := Mantissa / Scale
  else
    Number := Mantissa * Scale;
  if Negative then
    Number := -Number;
  Result := True;
end;

{ Come FloatToStr di Free Pascal, cifra per cifra: quindici cifre significative, esponente con la E
  maiuscola, senza segno più e senza zeri davanti (1.5E-7, 1E20). Le regole stanno in pspnumber. }
function PspFloatText(Number: Float64): string;
begin
  Result := PspGeneralText(Number);
end;

function PspValueText(const Value: TPspValue): string;
begin
  case Value.Kind of
    vkInteger: Result := IntToStr(Value.IntValue);
    vkFloat: Result := PspFloatText(Value.FloatValue);
    vkString: Result := Value.Text;
    vkBoolean:
      if Value.IntValue <> 0 then
        Result := 'True'
      else
        Result := 'False';
  else
    Result := '';
  end;
end;

function PspLooseToFloat(const Value: TPspValue; out Number: Float64): Boolean;
var
  Whole: Int64;
begin
  Result := True;
  Number := 0.0;
  case Value.Kind of
    vkInteger: Number := IntegerToFloat(Value.IntValue);
    vkFloat: Number := Value.FloatValue;
    vkBoolean:
      if Value.IntValue <> 0 then
        Number := -1.0;
    vkString:
      if PspParseInteger(Value.Text, Whole) then
        Number := IntegerToFloat(Whole)
      else
        Result := PspParseFloat(Value.Text, Number);
  else
    Result := False;
  end;
end;

function PspLooseToInteger(const Value: TPspValue; out Number: Int64): Boolean;
var
  Real: Float64;
begin
  Result := True;
  Number := 0;
  case Value.Kind of
    vkInteger: Number := Value.IntValue;
    vkFloat: Number := Round(Value.FloatValue);
    vkBoolean:
      if Value.IntValue <> 0 then
        Number := -1;
    vkString:
      if not PspParseInteger(Value.Text, Number) then
      begin
        Result := PspParseFloat(Value.Text, Real);
        if Result then
          Number := Round(Real);
      end;
  else
    Result := False;
  end;
end;

function PspLooseToBoolean(const Value: TPspValue; out Flag: Boolean): Boolean;
begin
  Result := True;
  Flag := False;
  case Value.Kind of
    vkBoolean, vkInteger: Flag := Value.IntValue <> 0;
    vkFloat: Flag := Value.FloatValue <> 0.0;
  else
    Result := False;
  end;
end;

function KindName(Kind: TPspValueKind): string;
begin
  case Kind of
    vkInteger: Result := 'intero';
    vkFloat: Result := 'reale';
    vkString: Result := 'stringa';
    vkBoolean: Result := 'booleano';
    vkObject: Result := 'oggetto';
    vkArray: Result := 'array';
    vkRecord: Result := 'record';
    vkInstance: Result := 'oggetto della pagina';
    vkSnapshot: Result := 'oggetto conservato';
  else
    Result := 'nessun valore';
  end;
end;

function TypeName(Wanted: TPspType): string;
begin
  case Wanted.Kind of
    tyInteger: Result := 'intero';
    tyFloat: Result := 'reale';
    tyString: Result := 'stringa';
    tyChar: Result := 'carattere';
    tyBoolean: Result := 'booleano';
    tyArray: Result := 'array';
    tyRecord:
      if Wanted.Title <> '' then
        Result := Wanted.Title
      else
        Result := 'record';
    tyClass: Result := Wanted.Title;
  else
    Result := 'oggetto';
  end;
end;

{ La posizione di un campo o di un metodo in una classe, -1 se non c'è. Un metodo si cerca
  dall'ultimo. }
function ClassFieldIndex(OwnerClass: TPspType; const Name: string): Int;
var
  Index: Int;
begin
  Result := -1;
  for Index := 0 to OwnerClass.FieldNames.Count - 1 do
    if OwnerClass.FieldNames[Index] = Name then
      Result := Index;
end;

function ClassMethodIndex(OwnerClass: TPspType; const Name: string): Int;
var
  Index: Int;
begin
  Result := -1;
  for Index := 0 to OwnerClass.MethodNames.Count - 1 do
    if OwnerClass.MethodNames[Index] = Name then
      Result := Index;
end;

{ Due tipi scritti in due punti sono lo stesso tipo: serve a confrontare l'intestazione di un
  metodo con quella dichiarata nella classe. }
function SameType(Left, Right: TPspType): Boolean;
begin
  if (Left = nil) or (Right = nil) then
    Exit((Left = nil) and (Right = nil));
  if Left = Right then
    Exit(True);
  if Left.Kind <> Right.Kind then
    Exit(False);
  case Left.Kind of
    tyArray: Result := SameType(Left.Element, Right.Element);
    tyRecord, tyClass: Result := False;
  else
    Result := True;
  end;
end;

{ Candidate è Wanted oppure una classe che la estende, anche di più gradini. Se Wanted è
  un'interfaccia: Candidate è quell'interfaccia, una che la estende, o una classe che la realizza
  (le interfacce della classe base sono già nell'elenco di chi la estende). }
function DescendsFrom(Candidate, Wanted: TPspType): Boolean;
var
  Index: Int;
  Step: TPspType;
begin
  Result := False;
  if (Candidate <> nil) and (Wanted <> nil) and Wanted.IsInterface and (Candidate.Interfaces <> nil) then
    for Index := 0 to Candidate.Interfaces.Count - 1 do
    begin
      Step := Candidate.Interfaces[Index];
      while Step <> nil do
      begin
        if Step = Wanted then
          Exit(True);
        Step := Step.Parent;
      end;
    end;
  while Candidate <> nil do
  begin
    if Candidate = Wanted then
      Exit(True);
    Candidate := Candidate.Parent;
  end;
end;

{ Stessi parametri e stesso risultato, Self a parte: ciò che «override» chiede. }
function SameSignature(Left, Right: TPspRoutine): Boolean;
var
  Index: Int;
begin
  Result := (Left.HasResult = Right.HasResult) and (Left.ParamCount = Right.ParamCount)
    and SameType(Left.SlotTypes[0], Right.SlotTypes[0]);
  if Result then
    for Index := 2 to Left.ParamCount do
      if not SameType(Left.SlotTypes[Index], Right.SlotTypes[Index])
        or (Left.ByReference[Index - 1] <> Right.ByReference[Index - 1]) then
        Result := False;
end;

function ClassPropertyIndex(OwnerClass: TPspType; const Name: string): Int;
var
  Index: Int;
begin
  Result := -1;
  for Index := 0 to OwnerClass.Properties.Count - 1 do
    if OwnerClass.Properties[Index].Name = Name then
      Result := Index;
end;

function HasName(Names: TList<String>; const Name: string): Boolean;
var
  Index: Int;
begin
  Result := False;
  for Index := 0 to Names.Count - 1 do
    if Names[Index] = Name then
      Result := True;
end;

{ ------------------------------------------------------------------ ospite }

function TPspHostObject.HasMember(const Member: string): Boolean;
begin
  raise Exception.Create('TPspHostObject.HasMember va ridefinito');
end;

function TPspHostObject.Invoke(const Member: string; Args: TList<TPspValue>; IsAssignment: Boolean): TPspValue;
begin
  raise Exception.Create('TPspHostObject.Invoke va ridefinito');
end;

function TPspHostObject.Identity: TObject;
begin
  Result := Self;
end;

function TPspHostObject.AcceptsPageObjects: Boolean;
begin
  Result := False;
end;

constructor TPspHost.Create;
begin
  inherited Create();
  FNames := TList<String>.Create();
  FObjects := TList<TPspHostObject>.Create();
  FTypeNames := TList<String>.Create();
  FRecordNames := TList<String>.Create();
  FRecordTypes := TList<TPspType>.Create();
  Functions := nil;
end;

procedure TPspHost.AddObject(const Name: string; Instance: TPspHostObject);
begin
  FNames.Add(LowerCase(Name));
  FObjects.Add(Instance);
end;

procedure TPspHost.AddTypeName(const Name: string);
begin
  FTypeNames.Add(LowerCase(Name));
end;

procedure TPspHost.AddRecordType(const Name: string; RecordType: TPspType);
begin
  FRecordNames.Add(LowerCase(Name));
  FRecordTypes.Add(RecordType);
end;

function TPspHost.RecordType(const Name: string): TPspType;
var
  Index: Int;
begin
  Result := nil;
  for Index := 0 to FRecordNames.Count - 1 do
    if FRecordNames[Index] = Name then
      Exit(FRecordTypes[Index]);
end;

function TPspHost.Find(const Name: string): TPspHostObject;
var
  Index: Int;
begin
  Result := nil;
  for Index := 0 to FNames.Count - 1 do
    if FNames[Index] = Name then
      Exit(FObjects[Index]);
end;

function TPspHost.IsTypeName(const Name: string): Boolean;
var
  Index: Int;
begin
  Result := False;
  for Index := 0 to FTypeNames.Count - 1 do
    if FTypeNames[Index] = Name then
      Exit(True);
end;

{ ------------------------------------------------------------------ funzioni predefinite }

type
  TPspBuiltin = (bfWrite, bfIntToStr, bfStrToInt, bfStrToIntDef, bfFloatToStr, bfStrToFloat,
    bfLength, bfCopy, bfPos, bfTrim, bfUpperCase, bfLowerCase, bfInc, bfDec, bfChr, bfOrd, bfAbs,
    bfRound, bfTrunc, bfSetLength, bfHigh, bfLow, bfDelete, bfInsert);

function FindBuiltin(const Name: string; out Builtin: TPspBuiltin; out MinArgs, MaxArgs: Int): Boolean;
begin
  Result := True;
  MinArgs := 1;
  MaxArgs := 1;
  Builtin := bfWrite;
  case Name of
    'write': Builtin := bfWrite;
    'inttostr': Builtin := bfIntToStr;
    'strtoint': Builtin := bfStrToInt;
    'strtointdef':
      begin
        Builtin := bfStrToIntDef;
        MinArgs := 2;
        MaxArgs := 2;
      end;
    'floattostr': Builtin := bfFloatToStr;
    'strtofloat': Builtin := bfStrToFloat;
    'length': Builtin := bfLength;
    'copy':
      begin
        Builtin := bfCopy;
        MinArgs := 3;
        MaxArgs := 3;
      end;
    'pos':
      begin
        Builtin := bfPos;
        MinArgs := 2;
        MaxArgs := 2;
      end;
    'trim': Builtin := bfTrim;
    'uppercase': Builtin := bfUpperCase;
    'lowercase': Builtin := bfLowerCase;
    'inc':
      begin
        Builtin := bfInc;
        MaxArgs := 2;
      end;
    'dec':
      begin
        Builtin := bfDec;
        MaxArgs := 2;
      end;
    'chr': Builtin := bfChr;
    'ord': Builtin := bfOrd;
    'abs': Builtin := bfAbs;
    'round': Builtin := bfRound;
    'trunc': Builtin := bfTrunc;
    'setlength':
      begin
        Builtin := bfSetLength;
        MinArgs := 2;
        MaxArgs := 2;
      end;
    'delete':
      begin
        Builtin := bfDelete;
        MinArgs := 3;
        MaxArgs := 3;
      end;
    'insert':
      begin
        Builtin := bfInsert;
        MinArgs := 3;
        MaxArgs := 3;
      end;
    'high': Builtin := bfHigh;
    'low': Builtin := bfLow;
  else
    Result := False;
  end;
end;

{ ------------------------------------------------------------------ lettura }

const
  MaxSourceNesting = 150;

type
  TTokenKind = (tokIdentifier, tokInteger, tokFloat, tokString, tokSymbol, tokEnd);

  TToken = record
    Kind: TTokenKind;
    { identificatore in minuscolo, simbolo, oppure il contenuto di una stringa }
    Text: string;
    IntValue: Int64;
    FloatValue: Float64;
    Row, Col: Int;
  end;

  TSymbolKind = (skGlobal, skLocal, skRoutine);

  TSymbol = class
  public
    Kind: TSymbolKind;
    Slot: Int;
    ValueType: TPspType;
    ReadOnly: Boolean;
  end;

  TCompiler = class
  private
    FSource: string;
    FLength, FPosition, FRow, FLineStart: Int;
    FToken: TToken;
    FHost: TPspHost;
    FCode: TPspCode;
    FGlobalSymbols, FLocalSymbols: TOrderedDictionary<string, TSymbol>;
    FTypes: TOrderedDictionary<string, TPspType>;
    FRoutine: TPspRoutine;
    FRoutineName: string;
    { la classe del metodo che si sta leggendo, nil fuori da un metodo }
    FClass: TPspType;
    FClasses: TList<TPspType>;
    { i membri dichiarati dalla classe che si sta leggendo, senza quelli presi dalla base }
    FOwnMembers: TList<String>;
    { la sezione della classe che si sta leggendo: private, protected o public }
    FVisibility: Int;
    FNesting, FLoopDepth: Int;
    procedure Fail(Row, Col: Int; const Msg: string);
    procedure FailHere(const Msg: string);
    function Peek(Offset: Int): Int;
    procedure SkipBlanks;
    procedure LexNumber;
    procedure LexString;
    procedure Advance;
    function IsSymbol(const Text: string): Boolean;
    function IsWord(const Text: string): Boolean;
    procedure ExpectSymbol(const Text: string);
    procedure ExpectWord(const Text: string);
    function TakeName(const What: string): string;
    function NewNode(Kind: TPspNodeKind): TPspNode;
    function FindSymbol(const Name: string): TSymbol;
    procedure Declare(const Name: string; Symbol: TSymbol; Row, Col: Int);
    function DeclareVariable(const Name: string; ValueType: TPspType; Row, Col: Int): TSymbol;
    function HostIndex(const Name: string): Int;
    function ParseType: TPspType;
    procedure ParseTypeSection;
    procedure ParseClass(const Name: string; Row, Col: Int);
    procedure ParseInterface(const Name: string; Row, Col: Int);
    procedure CheckImplements(OwnerClass, Wanted: TPspType; Row, Col: Int);
    procedure ParseMethodDeclaration(OwnerClass: TPspType);
    procedure ParseProperty(OwnerClass: TPspType);
    procedure CheckVisible(Visibility: Int; OwnerClass: TPspType; const Member: string; Row, Col: Int);
    function AccessorNode(Holder: TPspNode; FieldIndex, MethodIndex: Int; const Member: string;
      ValueType: TPspType; Row, Col: Int): TPspNode;
    procedure ParseVarSection;
    procedure ParseConstSection;
    procedure ParseSignature(Routine: TPspRoutine; IsFunction: Boolean; OwnerClass: TPspType; Row, Col: Int);
    procedure ParseRoutine;
    function MemberAccess(Holder: TPspNode; const Member: string; Row, Col: Int): TPspNode;
    function ParseInherited(AsStatement: Boolean): TPspNode;
    procedure ParseArguments(Node: TPspNode);
    function IsAssignable(Node: TPspNode): Boolean;
    function ParseDesignator(AsStatement: Boolean): TPspNode;
    function ParseFactor: TPspNode;
    function ParseTerm: TPspNode;
    function ParseSimple: TPspNode;
    function ParseExpression: TPspNode;
    function ParseStatementList: TPspNode;
    function ParseCompound: TPspNode;
    function ParseStatement: TPspNode;
    function ParseCase: TPspNode;
    function ParseTry: TPspNode;
    function ParseFor: TPspNode;
  public
    constructor Create(const Source: string; Host: TPspHost);
    function Compile: TPspCode;
  end;

function IsReserved(const Name: string): Boolean;
begin
  case Name of
    'and', 'array', 'begin', 'case', 'const', 'div', 'do', 'downto', 'else', 'end', 'except',
    'finally', 'for', 'function', 'if', 'mod', 'not', 'of', 'or', 'procedure', 'repeat', 'shl',
    'shr', 'then', 'to', 'try', 'type', 'until', 'var', 'while', 'xor', 'forward', 'exit',
    'break', 'continue', 'true', 'false', 'on', 'raise', 'with', 'in', 'record', 'out', 'nil',
    'class', 'constructor', 'destructor', 'inherited', 'is', 'interface':
      Result := True;
  else
    Result := False;
  end;
end;

constructor TCompiler.Create(const Source: string; Host: TPspHost);
begin
  inherited Create();
  FSource := Source;
  FLength := Length(Source);
  FPosition := 0;
  FRow := 1;
  FLineStart := 0;
  FHost := Host;
  FCode := TPspCode.Create();
  FCode.GlobalTypes := TList<TPspType>.Create();
  FCode.Routines := TList<TPspRoutine>.Create();
  FCode.HostNames := TList<String>.Create();
  FGlobalSymbols := TOrderedDictionary<string, TSymbol>.Create();
  FTypes := TOrderedDictionary<string, TPspType>.Create();
  FLocalSymbols := nil;
  FRoutine := nil;
  FRoutineName := '';
  FClass := nil;
  FClasses := TList<TPspType>.Create();
  FCode.Classes := FClasses;
  FOwnMembers := TList<String>.Create();
  FVisibility := PspPublic;
  FNesting := 0;
  FLoopDepth := 0;
end;

procedure TCompiler.Fail(Row, Col: Int; const Msg: string);
begin
  raise EPspScriptError.CreateAt(sekCompile, Row, Col, Msg);
end;

procedure TCompiler.FailHere(const Msg: string);
begin
  Fail(FToken.Row, FToken.Col, Msg);
end;

function TCompiler.Peek(Offset: Int): Int;
begin
  Result := ByteAt(FSource, FPosition + Offset);
end;

procedure TCompiler.SkipBlanks;
var
  Code, StartRow, StartCol: Int;
  Closed: Boolean;
begin
  while FPosition < FLength do
  begin
    Code := Peek(0);
    if Code = 10 then
    begin
      Inc(FRow);
      Inc(FPosition);
      FLineStart := FPosition;
    end
    else if Code <= 32 then
      Inc(FPosition)
    else if (Code = 123) or ((Code = 40) and (Peek(1) = 42)) then
    begin
      StartRow := FRow;
      StartCol := FPosition - FLineStart + 1;
      Closed := False;
      if Code = 40 then
        FPosition := FPosition + 2
      else
        Inc(FPosition);
      while (FPosition < FLength) and not Closed do
      begin
        if (Code = 123) and (Peek(0) = 125) then
        begin
          Closed := True;
          Inc(FPosition);
        end
        else if (Code = 40) and (Peek(0) = 42) and (Peek(1) = 41) then
        begin
          Closed := True;
          FPosition := FPosition + 2;
        end
        else
        begin
          if Peek(0) = 10 then
          begin
            Inc(FRow);
            FLineStart := FPosition + 1;
          end;
          Inc(FPosition);
        end;
      end;
      if not Closed then
        Fail(StartRow, StartCol, 'commento non chiuso');
    end
    else if (Code = 47) and (Peek(1) = 47) then
    begin
      while (FPosition < FLength) and (Peek(0) <> 10) do
        Inc(FPosition);
    end
    else
      Break;
  end;
end;

procedure TCompiler.LexNumber;
var
  Start, Digits: Int;
  IsFloat: Boolean;
  Lexeme: string;
begin
  Start := FPosition;
  if Peek(0) = 36 then
  begin
    Inc(FPosition);
    Digits := 0;
    while HexDigitValue(Peek(0)) >= 0 do
    begin
      Inc(FPosition);
      Inc(Digits);
    end;
    FToken.Kind := tokInteger;
    if not PspParseInteger(Copy(FSource, Start, FPosition - Start), FToken.IntValue) then
      FailHere('numero esadecimale non valido');
    Exit;
  end;
  while IsDigitCode(Peek(0)) do
    Inc(FPosition);
  IsFloat := False;
  if (Peek(0) = 46) and IsDigitCode(Peek(1)) then
  begin
    IsFloat := True;
    Inc(FPosition);
    while IsDigitCode(Peek(0)) do
      Inc(FPosition);
  end;
  if ((Peek(0) = 69) or (Peek(0) = 101)) and (IsDigitCode(Peek(1))
    or (((Peek(1) = 43) or (Peek(1) = 45)) and IsDigitCode(Peek(2)))) then
  begin
    IsFloat := True;
    FPosition := FPosition + 2;
    while IsDigitCode(Peek(0)) do
      Inc(FPosition);
  end;
  Lexeme := Copy(FSource, Start, FPosition - Start);
  if IsFloat then
  begin
    FToken.Kind := tokFloat;
    if not PspParseFloat(Lexeme, FToken.FloatValue) then
      FailHere('numero non valido');
  end
  else
  begin
    FToken.Kind := tokInteger;
    if not PspParseInteger(Lexeme, FToken.IntValue) then
      FailHere('numero troppo grande');
  end;
end;

procedure TCompiler.LexString;
var
  Builder: TStringBuilder;
  Code, Digits: Int;
  Number: Int64;
  Start: Int;
  Open: Boolean;
begin
  Builder := TStringBuilder.Create();
  while True do
  begin
    Code := Peek(0);
    if Code = 39 then
    begin
      Inc(FPosition);
      Open := True;
      while Open do
      begin
        if (FPosition >= FLength) or (Peek(0) = 10) then
          FailHere('stringa non chiusa');
        if Peek(0) = 39 then
        begin
          if Peek(1) = 39 then
          begin
            Builder.AppendByte(39);
            FPosition := FPosition + 2;
          end
          else
          begin
            Inc(FPosition);
            Open := False;
          end;
        end
        else
        begin
          Builder.AppendByte(UInt8(Peek(0)));
          Inc(FPosition);
        end;
      end;
    end
    else if Code = 35 then
    begin
      Inc(FPosition);
      Start := FPosition;
      Digits := 0;
      if Peek(0) = 36 then
        Inc(FPosition);
      while HexDigitValue(Peek(0)) >= 0 do
      begin
        Inc(FPosition);
        Inc(Digits);
      end;
      Number := 0;
      if (Digits = 0) or not PspParseInteger(Copy(FSource, Start, FPosition - Start), Number)
        or (Number > 255) then
        FailHere('carattere # non valido');
      Builder.AppendByte(UInt8(Number));
    end
    else
      Break;
  end;
  FToken.Kind := tokString;
  FToken.Text := Builder.ToString();
end;

procedure TCompiler.Advance;
var
  Code, Start: Int;
  Pair: string;
begin
  SkipBlanks();
  FToken.Row := FRow;
  FToken.Col := FPosition - FLineStart + 1;
  FToken.Text := '';
  FToken.IntValue := 0;
  FToken.FloatValue := 0.0;
  if FPosition >= FLength then
  begin
    FToken.Kind := tokEnd;
    Exit;
  end;
  Code := Peek(0);
  if IsLetterCode(Code) then
  begin
    Start := FPosition;
    while IsLetterCode(Peek(0)) or IsDigitCode(Peek(0)) do
      Inc(FPosition);
    FToken.Kind := tokIdentifier;
    FToken.Text := LowerCase(Copy(FSource, Start, FPosition - Start));
    Exit;
  end;
  if IsDigitCode(Code) or (Code = 36) then
  begin
    LexNumber();
    Exit;
  end;
  if (Code = 39) or (Code = 35) then
  begin
    LexString();
    Exit;
  end;
  FToken.Kind := tokSymbol;
  Pair := Copy(FSource, FPosition, 2);
  if (Pair = ':=') or (Pair = '<=') or (Pair = '>=') or (Pair = '<>') or (Pair = '..') then
  begin
    FToken.Text := Pair;
    FPosition := FPosition + 2;
  end
  else if Pos(Chr(Code), '+-*/=<>()[],;:.') >= 0 then
  begin
    FToken.Text := Chr(Code);
    Inc(FPosition);
  end
  else
    FailHere('carattere inatteso');
end;

function TCompiler.IsSymbol(const Text: string): Boolean;
begin
  Result := (FToken.Kind = tokSymbol) and (FToken.Text = Text);
end;

function TCompiler.IsWord(const Text: string): Boolean;
begin
  Result := (FToken.Kind = tokIdentifier) and (FToken.Text = Text);
end;

function TokenText(const Token: TToken): string;
begin
  case Token.Kind of
    tokIdentifier, tokSymbol: Result := '«' + Token.Text + '»';
    tokInteger, tokFloat: Result := 'un numero';
    tokString: Result := 'una stringa';
  else
    Result := 'la fine del testo';
  end;
end;

procedure TCompiler.ExpectSymbol(const Text: string);
begin
  if not IsSymbol(Text) then
    FailHere('atteso «' + Text + '», trovato ' + TokenText(FToken));
  Advance();
end;

procedure TCompiler.ExpectWord(const Text: string);
begin
  if not IsWord(Text) then
    FailHere('atteso «' + Text + '», trovato ' + TokenText(FToken));
  Advance();
end;

function TCompiler.TakeName(const What: string): string;
begin
  if (FToken.Kind <> tokIdentifier) or IsReserved(FToken.Text) then
    FailHere('atteso ' + What + ', trovato ' + TokenText(FToken));
  Result := FToken.Text;
  Advance();
end;

function TCompiler.NewNode(Kind: TPspNodeKind): TPspNode;
begin
  Result := TPspNode.Create();
  Result.Kind := Kind;
  Result.Row := FToken.Row;
  Result.Col := FToken.Col;
  Result.Value := PspNone();
  Result.Slot := -1;
  Result.Name := '';
  Result.Items := nil;
  Result.ByName := False;
end;

function TCompiler.FindSymbol(const Name: string): TSymbol;
begin
  Result := nil;
  if (FLocalSymbols <> nil) and FLocalSymbols.TryGetValue(Name, Result) then
    Exit;
  Result := nil;
  if not FGlobalSymbols.TryGetValue(Name, Result) then
    Result := nil;
end;

procedure TCompiler.Declare(const Name: string; Symbol: TSymbol; Row, Col: Int);
begin
  if FLocalSymbols <> nil then
  begin
    if FLocalSymbols.ContainsKey(Name) then
      Fail(Row, Col, 'identificatore doppio: ' + Name);
    FLocalSymbols.Add(Name, Symbol);
    Exit;
  end;
  if FGlobalSymbols.ContainsKey(Name) or (FHost.Find(Name) <> nil) then
    Fail(Row, Col, 'identificatore doppio: ' + Name);
  FGlobalSymbols.Add(Name, Symbol);
end;

function TCompiler.DeclareVariable(const Name: string; ValueType: TPspType; Row, Col: Int): TSymbol;
begin
  Result := TSymbol.Create();
  Result.ValueType := ValueType;
  Result.ReadOnly := False;
  if FRoutine <> nil then
  begin
    Result.Kind := skLocal;
    Result.Slot := FRoutine.SlotTypes.Count;
    FRoutine.SlotTypes.Add(ValueType);
  end
  else
  begin
    Result.Kind := skGlobal;
    Result.Slot := FCode.GlobalTypes.Count;
    FCode.GlobalTypes.Add(ValueType);
  end;
  Declare(Name, Result, Row, Col);
end;

function TCompiler.HostIndex(const Name: string): Int;
var
  Index: Int;
begin
  for Index := 0 to FCode.HostNames.Count - 1 do
    if FCode.HostNames[Index] = Name then
      Exit(Index);
  FCode.HostNames.Add(Name);
  Result := FCode.HostNames.Count - 1;
end;

function TCompiler.ParseType: TPspType;
var
  Name: string;
  Names: TList<String>;
  FieldType: TPspType;
  Index, Earlier: Int;
begin
  if (FToken.Kind = tokIdentifier) and FTypes.TryGetValue(FToken.Text, Result) then
  begin
    Advance();
    Exit;
  end;
  Result := TPspType.Create();
  Result.Element := nil;
  if IsWord('record') then
  begin
    Advance();
    Result.Kind := tyRecord;
    Result.FieldNames := TList<String>.Create();
    Result.FieldTypes := TList<TPspType>.Create();
    while not IsWord('end') do
    begin
      Names := TList<String>.Create();
      repeat
        if Names.Count > 0 then
          Advance();
        Names.Add(TakeName('il nome di un campo'));
      until not IsSymbol(',');
      ExpectSymbol(':');
      FieldType := ParseType();
      for Index := 0 to Names.Count - 1 do
      begin
        for Earlier := 0 to Result.FieldNames.Count - 1 do
          if Result.FieldNames[Earlier] = Names[Index] then
            FailHere('campo doppio: ' + Names[Index]);
        Result.FieldNames.Add(Names[Index]);
        Result.FieldTypes.Add(FieldType);
      end;
      if IsSymbol(';') then
        Advance()
      else if not IsWord('end') then
        FailHere('atteso «;» oppure «end», trovato ' + TokenText(FToken));
    end;
    Advance();
    Exit;
  end;
  if IsWord('array') then
  begin
    Advance();
    if IsSymbol('[') then
      FailHere('gli array di lunghezza fissa non ci sono ancora in questa versione: usa «array of» e SetLength');
    ExpectWord('of');
    Result.Kind := tyArray;
    Result.Element := ParseType();
    Exit;
  end;
  if FToken.Kind <> tokIdentifier then
    FailHere('atteso un tipo, trovato ' + TokenText(FToken));
  Name := FToken.Text;
  case Name of
    'integer', 'longint', 'int64', 'byte', 'word', 'cardinal', 'smallint', 'shortint', 'longword':
      Result.Kind := tyInteger;
    'double', 'extended', 'single', 'real', 'currency':
      Result.Kind := tyFloat;
    'string', 'ansistring', 'widestring', 'unicodestring':
      Result.Kind := tyString;
    'char', 'ansichar':
      Result.Kind := tyChar;
    'boolean':
      Result.Kind := tyBoolean;
  else
    if FHost.RecordType(Name) <> nil then
      Result := FHost.RecordType(Name)
    else if FHost.IsTypeName(Name) then
      Result.Kind := tyObject
    else
      FailHere('tipo sconosciuto: ' + Name);
  end;
  Advance();
end;

procedure TCompiler.ParseTypeSection;
var
  Name: string;
  Row, Col: Int;
  Declared: TPspType;
begin
  if FRoutine <> nil then
    FailHere('i tipi si dichiarano fuori dalle procedure');
  ExpectWord('type');
  repeat
    Row := FToken.Row;
    Col := FToken.Col;
    Name := TakeName('il nome di un tipo');
    ExpectSymbol('=');
    if IsWord('class') then
      ParseClass(Name, Row, Col)
    else if IsWord('interface') then
      ParseInterface(Name, Row, Col)
    else
    begin
      Declared := ParseType();
      ExpectSymbol(';');
      if FTypes.ContainsKey(Name) or FGlobalSymbols.ContainsKey(Name) or (FHost.Find(Name) <> nil)
        or (FHost.RecordType(Name) <> nil) then
        Fail(Row, Col, 'identificatore doppio: ' + Name);
      FTypes.Add(Name, Declared);
    end;
  until (FToken.Kind <> tokIdentifier) or IsReserved(FToken.Text);
end;

{ «Nome = class … end;» oppure «Nome = class;», che promette la classe a chi la nomina prima
  (un campo del suo stesso tipo, due classi che si citano). I metodi qui hanno solo
  l'intestazione: il corpo si scrive dopo, con «procedure Nome.Metodo». }
procedure TCompiler.ParseClass(const Name: string; Row, Col: Int);
var
  Declared, FieldType, BaseClass: TPspType;
  Names: TList<String>;
  BaseName: string;
  Index, BaseRow, BaseCol, Position: Int;
  OwnInterfaces: TList<TPspType>;
  InterfaceRows, InterfaceCols: TList<Int>;
begin
  Advance();
  Declared := nil;
  OwnInterfaces := TList<TPspType>.Create();
  InterfaceRows := TList<Int>.Create();
  InterfaceCols := TList<Int>.Create();
  if FTypes.TryGetValue(Name, Declared) then
  begin
    if (Declared.Kind <> tyClass) or Declared.Complete or Declared.IsInterface then
      Fail(Row, Col, 'identificatore doppio: ' + Name);
  end
  else
  begin
    { nemmeno il nome di una classe del programma (modelli, oggetti del sito): resterebbe nascosta }
    if FGlobalSymbols.ContainsKey(Name) or (FHost.Find(Name) <> nil) or FHost.IsTypeName(Name)
      or (FHost.RecordType(Name) <> nil) then
      Fail(Row, Col, 'identificatore doppio: ' + Name);
    Declared := TPspType.Create();
    Declared.Kind := tyClass;
    Declared.Element := nil;
    Declared.Title := Name;
    Declared.FieldNames := TList<String>.Create();
    Declared.FieldTypes := TList<TPspType>.Create();
    Declared.MethodNames := TList<String>.Create();
    Declared.MethodRoutines := TList<Int>.Create();
    Declared.Complete := False;
    Declared.Parent := nil;
    Declared.FieldVisibility := TList<Int>.Create();
    Declared.FieldOwners := TList<TPspType>.Create();
    Declared.Properties := TList<TPspProperty>.Create();
    Declared.IsInterface := False;
    Declared.Interfaces := nil;
    FTypes.Add(Name, Declared);
    FClasses.Add(Declared);
  end;
  if IsSymbol(';') then
  begin
    Advance();
    Exit;
  end;
  FOwnMembers := TList<String>.Create();
  FVisibility := PspPublic;
  if IsSymbol('(') then
  begin
    { class(Base, Interfaccia, …): campi e metodi della base passano alla nuova classe, alle stesse
      posizioni; la base può mancare, le interfacce sono quelle che la classe promette di realizzare }
    Advance();
    BaseClass := nil;
    Position := 0;
    repeat
      if Position > 0 then
        Advance();
      BaseRow := FToken.Row;
      BaseCol := FToken.Col;
      BaseName := TakeName('il nome della classe da estendere o di un''interfaccia');
      FieldType := nil;
      if not FTypes.TryGetValue(BaseName, FieldType) then
        FieldType := nil;
      if (FieldType <> nil) and FieldType.IsInterface then
      begin
        OwnInterfaces.Add(FieldType);
        InterfaceRows.Add(BaseRow);
        InterfaceCols.Add(BaseCol);
      end
      else if Position > 0 then
        Fail(BaseRow, BaseCol, BaseName + ' non è un''interfaccia: la classe da estendere è una sola e va per prima')
      else
      begin
        if (FieldType = nil) or (FieldType.Kind <> tyClass) then
          Fail(BaseRow, BaseCol, BaseName + ' non è una classe');
        if not FieldType.Complete then
          Fail(BaseRow, BaseCol, 'la classe ' + BaseName + ' non è ancora dichiarata per intero');
        BaseClass := FieldType;
      end;
      Position := Position + 1;
    until not IsSymbol(',');
    ExpectSymbol(')');
    if (BaseClass <> nil) and (BaseClass.Interfaces <> nil) then
    begin
      Declared.Interfaces := TList<TPspType>.Create();
      for Index := 0 to BaseClass.Interfaces.Count - 1 do
        Declared.Interfaces.Add(BaseClass.Interfaces[Index]);
    end;
    if OwnInterfaces.Count > 0 then
    begin
      if Declared.Interfaces = nil then
        Declared.Interfaces := TList<TPspType>.Create();
      for Index := 0 to OwnInterfaces.Count - 1 do
        Declared.Interfaces.Add(OwnInterfaces[Index]);
    end;
  end;
  if BaseClass <> nil then
  begin
    Declared.Parent := BaseClass;
    for Index := 0 to BaseClass.FieldNames.Count - 1 do
    begin
      Declared.FieldNames.Add(BaseClass.FieldNames[Index]);
      Declared.FieldTypes.Add(BaseClass.FieldTypes[Index]);
      Declared.FieldVisibility.Add(BaseClass.FieldVisibility[Index]);
      Declared.FieldOwners.Add(BaseClass.FieldOwners[Index]);
    end;
    for Index := 0 to BaseClass.Properties.Count - 1 do
      Declared.Properties.Add(BaseClass.Properties[Index]);
    for Index := 0 to BaseClass.MethodNames.Count - 1 do
    begin
      Declared.MethodNames.Add(BaseClass.MethodNames[Index]);
      Declared.MethodRoutines.Add(BaseClass.MethodRoutines[Index]);
    end;
    if IsSymbol(';') then
    begin
      { «T = class(Base);»: uguale alla base, con un altro nome }
      Advance();
      for Index := 0 to OwnInterfaces.Count - 1 do
        CheckImplements(Declared, OwnInterfaces[Index], InterfaceRows[Index], InterfaceCols[Index]);
      Declared.Complete := True;
      Exit;
    end;
  end;
  while not IsWord('end') do
  begin
    if IsWord('procedure') or IsWord('function') or IsWord('constructor') then
      ParseMethodDeclaration(Declared)
    else if IsWord('destructor') then
      FailHere('i distruttori non ci sono: un oggetto dura fino alla fine della pagina')
    else if IsWord('strict') then
      Advance()
    else if IsWord('private') then
    begin
      FVisibility := PspPrivate;
      Advance();
    end
    else if IsWord('protected') then
    begin
      FVisibility := PspProtected;
      Advance();
    end
    else if IsWord('public') or IsWord('published') then
    begin
      FVisibility := PspPublic;
      Advance();
    end
    else if IsWord('property') then
      ParseProperty(Declared)
    else
    begin
      Names := TList<String>.Create();
      repeat
        if Names.Count > 0 then
          Advance();
        Names.Add(TakeName('il nome di un campo'));
      until not IsSymbol(',');
      ExpectSymbol(':');
      FieldType := ParseType();
      for Index := 0 to Names.Count - 1 do
      begin
        if (ClassFieldIndex(Declared, Names[Index]) >= 0) or (ClassMethodIndex(Declared, Names[Index]) >= 0)
          or (ClassPropertyIndex(Declared, Names[Index]) >= 0) then
          FailHere('membro doppio: ' + Names[Index]);
        FOwnMembers.Add(Names[Index]);
        Declared.FieldNames.Add(Names[Index]);
        Declared.FieldTypes.Add(FieldType);
        Declared.FieldVisibility.Add(FVisibility);
        Declared.FieldOwners.Add(Declared);
      end;
      if IsSymbol(';') then
        Advance()
      else if not IsWord('end') then
        FailHere('atteso «;» oppure «end», trovato ' + TokenText(FToken));
    end;
  end;
  Advance();
  ExpectSymbol(';');
  for Index := 0 to OwnInterfaces.Count - 1 do
    CheckImplements(Declared, OwnInterfaces[Index], InterfaceRows[Index], InterfaceCols[Index]);
  Declared.Complete := True;
end;

{ La classe ha ogni metodo dell'interfaccia, pubblico e con la stessa intestazione: suo o ereditato,
  anche «abstract». Row e Col sono dove la classe nomina l'interfaccia. }
procedure TCompiler.CheckImplements(OwnerClass, Wanted: TPspType; Row, Col: Int);
var
  Index, Found: Int;
  Asked, Given: TPspRoutine;
begin
  for Index := 0 to Wanted.MethodNames.Count - 1 do
  begin
    Asked := FCode.Routines[Wanted.MethodRoutines[Index]];
    Found := ClassMethodIndex(OwnerClass, Wanted.MethodNames[Index]);
    if Found < 0 then
      Fail(Row, Col, OwnerClass.Title + ' non ha il metodo «' + Wanted.MethodNames[Index] + '» dell''interfaccia '
        + Wanted.Title);
    Given := FCode.Routines[OwnerClass.MethodRoutines[Found]];
    if Given.IsConstructor or not SameSignature(Asked, Given) then
      Fail(Row, Col, 'il metodo «' + Wanted.MethodNames[Index] + '» di ' + OwnerClass.Title
        + ' ha un''intestazione diversa da quella dell''interfaccia ' + Wanted.Title);
    if Given.Visibility <> PspPublic then
      Fail(Row, Col, 'il metodo «' + Wanted.MethodNames[Index] + '» di ' + OwnerClass.Title
        + ' dev''essere «public»: lo chiede l''interfaccia ' + Wanted.Title);
  end;
end;

{ «Nome = interface … end;» oppure «Nome = interface(Base) … end;»: solo intestazioni di procedure e
  funzioni. Una classe la realizza nominandola dopo «class(»; una variabile di quel tipo tiene un
  oggetto di una qualunque classe che la realizza. }
procedure TCompiler.ParseInterface(const Name: string; Row, Col: Int);
var
  Declared, BaseType: TPspType;
  BaseName: string;
  Index, BaseRow, BaseCol: Int;
  Routine: TPspRoutine;
begin
  Advance();
  if FTypes.ContainsKey(Name) or FGlobalSymbols.ContainsKey(Name) or (FHost.Find(Name) <> nil)
    or FHost.IsTypeName(Name) or (FHost.RecordType(Name) <> nil) then
    Fail(Row, Col, 'identificatore doppio: ' + Name);
  Declared := TPspType.Create();
  Declared.Kind := tyClass;
  Declared.Element := nil;
  Declared.Title := Name;
  Declared.FieldNames := TList<String>.Create();
  Declared.FieldTypes := TList<TPspType>.Create();
  Declared.MethodNames := TList<String>.Create();
  Declared.MethodRoutines := TList<Int>.Create();
  Declared.Complete := False;
  Declared.Parent := nil;
  Declared.FieldVisibility := TList<Int>.Create();
  Declared.FieldOwners := TList<TPspType>.Create();
  Declared.Properties := TList<TPspProperty>.Create();
  Declared.IsInterface := True;
  Declared.Interfaces := nil;
  FTypes.Add(Name, Declared);
  FOwnMembers := TList<String>.Create();
  FVisibility := PspPublic;
  if IsSymbol('(') then
  begin
    Advance();
    BaseRow := FToken.Row;
    BaseCol := FToken.Col;
    BaseName := TakeName('il nome dell''interfaccia da estendere');
    BaseType := nil;
    if not FTypes.TryGetValue(BaseName, BaseType) then
      BaseType := nil;
    if (BaseType = nil) or not BaseType.IsInterface or not BaseType.Complete then
      Fail(BaseRow, BaseCol, BaseName + ' non è un''interfaccia');
    ExpectSymbol(')');
    Declared.Parent := BaseType;
    for Index := 0 to BaseType.MethodNames.Count - 1 do
    begin
      Declared.MethodNames.Add(BaseType.MethodNames[Index]);
      Declared.MethodRoutines.Add(BaseType.MethodRoutines[Index]);
    end;
  end;
  while not IsWord('end') do
  begin
    if not (IsWord('procedure') or IsWord('function')) then
      FailHere('un''interfaccia dichiara solo procedure e funzioni');
    Index := FCode.Routines.Count;
    ParseMethodDeclaration(Declared);
    { senza corpo, e la procedura vera è quella della classe dell'oggetto }
    Routine := FCode.Routines[Index];
    Routine.IsVirtual := True;
    Routine.IsAbstract := True;
  end;
  Advance();
  ExpectSymbol(';');
  Declared.Complete := True;
end;

{ L'intestazione di un metodo dentro la classe, con «virtual;», «override;» e «abstract;». Un
  metodo con il nome di uno della base lo nasconde (vale il tipo della variabile); con
  «override» ne prende il posto, e allora vale la classe dell'oggetto. }
procedure TCompiler.ParseMethodDeclaration(OwnerClass: TPspType);
var
  IsFunction, IsConstructor, IsOverride: Boolean;
  Name: string;
  Row, Col, InheritedIndex, NewIndex: Int;
  Routine, BaseRoutine: TPspRoutine;
begin
  IsFunction := IsWord('function');
  IsConstructor := IsWord('constructor');
  Advance();
  Row := FToken.Row;
  Col := FToken.Col;
  Name := TakeName('il nome di un metodo');
  InheritedIndex := ClassMethodIndex(OwnerClass, Name);
  if (ClassFieldIndex(OwnerClass, Name) >= 0) or (ClassPropertyIndex(OwnerClass, Name) >= 0)
    or HasName(FOwnMembers, Name) then
    Fail(Row, Col, 'membro doppio: ' + Name);
  Routine := TPspRoutine.Create();
  Routine.Visibility := FVisibility;
  Routine.Name := OwnerClass.Title + '.' + Name;
  Routine.Row := Row;
  Routine.Col := Col;
  Routine.Body := nil;
  Routine.IsMethod := True;
  Routine.IsConstructor := IsConstructor;
  Routine.OwnerClass := OwnerClass;
  Routine.IsVirtual := False;
  Routine.IsAbstract := False;
  ParseSignature(Routine, IsFunction, OwnerClass, Row, Col);
  FLocalSymbols := nil;
  FRoutine := nil;
  IsOverride := False;
  while IsWord('virtual') or IsWord('override') or IsWord('abstract') do
  begin
    if IsConstructor then
      FailHere('un costruttore non può essere «' + FToken.Text + '»');
    if IsWord('virtual') then
      Routine.IsVirtual := True
    else if IsWord('override') then
      IsOverride := True
    else
      Routine.IsAbstract := True;
    Advance();
    ExpectSymbol(';');
  end;
  if Routine.IsAbstract and not (Routine.IsVirtual or IsOverride) then
    Fail(Row, Col, 'un metodo «abstract» dev''essere anche «virtual»');
  FOwnMembers.Add(Name);
  NewIndex := FCode.Routines.Count;
  FCode.Routines.Add(Routine);
  if IsOverride then
  begin
    if InheritedIndex < 0 then
      Fail(Row, Col, 'niente da ridefinire: la classe base non ha il metodo «' + Name + '»');
    BaseRoutine := FCode.Routines[OwnerClass.MethodRoutines[InheritedIndex]];
    if BaseRoutine.IsConstructor or not BaseRoutine.IsVirtual then
      Fail(Row, Col, Name + ' non è «virtual» nella classe base');
    if not SameSignature(BaseRoutine, Routine) then
      Fail(Row, Col, 'l''intestazione di ' + Routine.Name + ' è diversa da quella del metodo che ridefinisce');
    Routine.IsVirtual := True;
    OwnerClass.MethodRoutines[InheritedIndex] := NewIndex;
  end
  else
  begin
    OwnerClass.MethodNames.Add(Name);
    OwnerClass.MethodRoutines.Add(NewIndex);
  end;
end;

procedure TCompiler.ParseVarSection;
var
  Names: TList<String>;
  Rows, Cols: TList<Int>;
  ValueType: TPspType;
  Index: Int;
begin
  ExpectWord('var');
  repeat
    Names := TList<String>.Create();
    Rows := TList<Int>.Create();
    Cols := TList<Int>.Create();
    repeat
      if Names.Count > 0 then
        Advance();
      Rows.Add(FToken.Row);
      Cols.Add(FToken.Col);
      Names.Add(TakeName('il nome di una variabile'));
    until not IsSymbol(',');
    ExpectSymbol(':');
    ValueType := ParseType();
    ExpectSymbol(';');
    for Index := 0 to Names.Count - 1 do
      DeclareVariable(Names[Index], ValueType, Rows[Index], Cols[Index]);
  until (FToken.Kind <> tokIdentifier) or IsReserved(FToken.Text);
end;

procedure TCompiler.ParseConstSection;
var
  Name: string;
  Row, Col: Int;
  ValueType: TPspType;
  Symbol: TSymbol;
  Assignment, Target: TPspNode;
begin
  if FRoutine <> nil then
    FailHere('le costanti dentro una procedura non ci sono ancora in questa versione');
  ExpectWord('const');
  repeat
    Row := FToken.Row;
    Col := FToken.Col;
    Name := TakeName('il nome di una costante');
    ValueType := nil;
    if IsSymbol(':') then
    begin
      Advance();
      ValueType := ParseType();
    end;
    ExpectSymbol('=');
    Assignment := NewNode(nkAssign);
    Assignment.Second := ParseExpression();
    ExpectSymbol(';');
    Symbol := DeclareVariable(Name, ValueType, Row, Col);
    Symbol.ReadOnly := True;
    Target := NewNode(nkGlobal);
    Target.Row := Row;
    Target.Col := Col;
    Target.Slot := Symbol.Slot;
    Target.ValueType := ValueType;
    Assignment.First := Target;
    FCode.Initialisers.Items.Add(Assignment);
  until (FToken.Kind <> tokIdentifier) or IsReserved(FToken.Text);
end;

{ «property Nome: Tipo read Chi write Chi;» dove Chi è un campo del tipo della proprietà, una
  funzione senza parametri (read) o una procedura con un parametro (write). }
procedure TCompiler.ParseProperty(OwnerClass: TPspType);
var
  Row, Col, AccessorRow, AccessorCol, Index: Int;
  Name, Accessor: string;
  IsRead: Boolean;
  Declared: TPspProperty;
  Routine: TPspRoutine;
begin
  Advance();
  Row := FToken.Row;
  Col := FToken.Col;
  Name := TakeName('il nome di una proprietà');
  if (ClassFieldIndex(OwnerClass, Name) >= 0) or (ClassMethodIndex(OwnerClass, Name) >= 0)
    or HasName(FOwnMembers, Name) then
    Fail(Row, Col, 'membro doppio: ' + Name);
  if IsSymbol('[') then
    FailHere('le proprietà con un indice non ci sono in questa versione');
  ExpectSymbol(':');
  Declared := TPspProperty.Create();
  Declared.Name := Name;
  Declared.ValueType := ParseType();
  Declared.ReadField := -1;
  Declared.ReadMethod := -1;
  Declared.WriteField := -1;
  Declared.WriteMethod := -1;
  Declared.Visibility := FVisibility;
  Declared.OwnerClass := OwnerClass;
  while IsWord('read') or IsWord('write') do
  begin
    IsRead := IsWord('read');
    Advance();
    AccessorRow := FToken.Row;
    AccessorCol := FToken.Col;
    Accessor := TakeName('il nome di un campo o di un metodo');
    Index := ClassFieldIndex(OwnerClass, Accessor);
    if Index >= 0 then
    begin
      if not SameType(OwnerClass.FieldTypes[Index], Declared.ValueType) then
        Fail(AccessorRow, AccessorCol, 'il campo ' + Accessor + ' non ha il tipo della proprietà');
      if IsRead then
        Declared.ReadField := Index
      else
        Declared.WriteField := Index;
    end
    else
    begin
      Index := ClassMethodIndex(OwnerClass, Accessor);
      if Index < 0 then
        Fail(AccessorRow, AccessorCol, Accessor + ' non è un campo né un metodo della classe');
      Routine := FCode.Routines[OwnerClass.MethodRoutines[Index]];
      if IsRead then
      begin
        if Routine.IsConstructor or not Routine.HasResult or (Routine.ParamCount <> 1)
          or not SameType(Routine.SlotTypes[0], Declared.ValueType) then
          Fail(AccessorRow, AccessorCol, Accessor + ' dev''essere una funzione senza parametri che dà il tipo della proprietà');
        Declared.ReadMethod := Index;
      end
      else
      begin
        if Routine.IsConstructor or Routine.HasResult or (Routine.ParamCount <> 2) or Routine.ByReference[1]
          or not SameType(Routine.SlotTypes[2], Declared.ValueType) then
          Fail(AccessorRow, AccessorCol, Accessor + ' dev''essere una procedura con un solo parametro del tipo della proprietà');
        Declared.WriteMethod := Index;
      end;
    end;
  end;
  if (Declared.ReadField < 0) and (Declared.ReadMethod < 0) and (Declared.WriteField < 0)
    and (Declared.WriteMethod < 0) then
    Fail(Row, Col, 'la proprietà ' + Name + ' vuole «read» o «write»');
  ExpectSymbol(';');
  FOwnMembers.Add(Name);
  OwnerClass.Properties.Add(Declared);
end;

{ Un membro private si usa solo nei metodi della sua classe, uno protected anche in quelli delle
  classi che la estendono. }
procedure TCompiler.CheckVisible(Visibility: Int; OwnerClass: TPspType; const Member: string; Row, Col: Int);
begin
  if Visibility = PspPublic then
    Exit;
  if (Visibility = PspPrivate) and (FClass <> OwnerClass) then
    Fail(Row, Col, Member + ' è «private» in ' + OwnerClass.Title);
  if (Visibility = PspProtected) and ((FClass = nil) or not DescendsFrom(FClass, OwnerClass)) then
    Fail(Row, Col, Member + ' è «protected» in ' + OwnerClass.Title);
end;

{ Il nodo con cui una proprietà legge o scrive: il campo, o la chiamata del metodo (senza
  argomenti: chi scrive aggiunge il valore all'esecuzione); nil se non c'è né l'uno né l'altro. }
function TCompiler.AccessorNode(Holder: TPspNode; FieldIndex, MethodIndex: Int; const Member: string;
  ValueType: TPspType; Row, Col: Int): TPspNode;
begin
  Result := nil;
  if FieldIndex >= 0 then
  begin
    Result := NewNode(nkMember);
    Result.Slot := FieldIndex;
  end
  else if MethodIndex >= 0 then
  begin
    Result := NewNode(nkCallMethod);
    Result.Slot := MethodIndex;
    Result.Items := TList<TPspNode>.Create();
  end;
  if Result = nil then
    Exit;
  Result.Row := Row;
  Result.Col := Col;
  Result.First := Holder;
  Result.Name := Member;
  Result.ValueType := ValueType;
end;

{ L'intestazione di una procedura dopo il nome: parametri, tipo del risultato e «;». Lascia
  aperte le variabili locali (FRoutine, FLocalSymbols): le chiude chi chiama. Per un metodo la
  casella 1 è Self. }
procedure TCompiler.ParseSignature(Routine: TPspRoutine; IsFunction: Boolean; OwnerClass: TPspType; Row, Col: Int);
var
  ByReference, Constant: Boolean;
  Index, FirstOfGroup: Int;
  Parameter: TSymbol;
  ValueType: TPspType;
  Names: TList<String>;
begin
  Routine.HasResult := IsFunction;
  Routine.SlotTypes := TList<TPspType>.Create();
  Routine.SlotTypes.Add(nil);
  Routine.ByReference := TList<Boolean>.Create();
  FRoutine := Routine;
  FLocalSymbols := TOrderedDictionary<string, TSymbol>.Create();
  if OwnerClass <> nil then
  begin
    Parameter := DeclareVariable('self', OwnerClass, Row, Col);
    Parameter.ReadOnly := True;
    Routine.ByReference.Add(False);
  end;
  if IsSymbol('(') then
  begin
    Advance();
    while not IsSymbol(')') do
    begin
      ByReference := IsWord('var') or IsWord('out');
      Constant := IsWord('const');
      if ByReference or Constant then
        Advance();
      Names := TList<String>.Create();
      FirstOfGroup := FToken.Row;
      repeat
        if Names.Count > 0 then
          Advance();
        Names.Add(TakeName('il nome di un parametro'));
      until not IsSymbol(',');
      ExpectSymbol(':');
      ValueType := ParseType();
      for Index := 0 to Names.Count - 1 do
      begin
        Parameter := DeclareVariable(Names[Index], ValueType, FirstOfGroup, 1);
        Parameter.ReadOnly := Constant;
        Routine.ByReference.Add(ByReference);
      end;
      if IsSymbol(';') then
        Advance()
      else if not IsSymbol(')') then
        FailHere('atteso «;» oppure «)», trovato ' + TokenText(FToken));
    end;
    Advance();
  end;
  Routine.ParamCount := Routine.ByReference.Count;
  if IsFunction then
  begin
    ExpectSymbol(':');
    ValueType := ParseType();
    Routine.SlotTypes[0] := ValueType;
    Parameter := TSymbol.Create();
    Parameter.Kind := skLocal;
    Parameter.Slot := 0;
    Parameter.ValueType := ValueType;
    Parameter.ReadOnly := False;
    Declare('result', Parameter, Row, Col);
  end;
  ExpectSymbol(';');
end;

procedure TCompiler.ParseRoutine;
var
  IsFunction, IsConstructor, Completing, Same: Boolean;
  Name, MethodName: string;
  Row, Col, Index, MethodIndex: Int;
  Symbol, Existing: TSymbol;
  Routine: TPspRoutine;
  OwnerClass: TPspType;
  DeclaredTypes: TList<TPspType>;
  DeclaredByReference: TList<Boolean>;
begin
  if FRoutine <> nil then
    FailHere('una procedura dentro un''altra non è ammessa');
  IsFunction := IsWord('function');
  IsConstructor := IsWord('constructor');
  Advance();
  Row := FToken.Row;
  Col := FToken.Col;
  Name := TakeName('il nome della procedura');
  OwnerClass := nil;
  MethodName := '';
  DeclaredTypes := nil;
  DeclaredByReference := nil;
  Completing := False;
  Routine := nil;
  if IsSymbol('.') then
  begin
    { il corpo di un metodo: «procedure Classe.Metodo» }
    if not FTypes.TryGetValue(Name, OwnerClass) then
      OwnerClass := nil;
    if (OwnerClass = nil) or (OwnerClass.Kind <> tyClass) then
      Fail(Row, Col, Name + ' non è una classe');
    if OwnerClass.IsInterface then
      Fail(Row, Col, Name + ' è un''interfaccia: i suoi metodi si scrivono nelle classi che la realizzano');
    Advance();
    MethodName := TakeName('il nome di un metodo');
    MethodIndex := ClassMethodIndex(OwnerClass, MethodName);
    if MethodIndex < 0 then
      Fail(Row, Col, Name + ' non dichiara il metodo «' + MethodName + '»');
    Routine := FCode.Routines[OwnerClass.MethodRoutines[MethodIndex]];
    if Routine.OwnerClass <> OwnerClass then
      Fail(Row, Col, Name + ' non dichiara il metodo «' + MethodName + '»');
    if Routine.Body <> nil then
      Fail(Row, Col, 'metodo già scritto: ' + Routine.Name);
    if Routine.IsAbstract then
      Fail(Row, Col, Routine.Name + ' è «abstract»: non ha un corpo');
    if (IsConstructor <> Routine.IsConstructor) or (IsFunction <> Routine.HasResult) then
      Fail(Row, Col, 'l''intestazione di ' + Routine.Name + ' è diversa da quella dichiarata nella classe');
    DeclaredTypes := Routine.SlotTypes;
    DeclaredByReference := Routine.ByReference;
  end
  else
  begin
    if IsConstructor then
      Fail(Row, Col, 'un costruttore appartiene a una classe: constructor Classe.' + Name);
    Existing := nil;
    Completing := FGlobalSymbols.TryGetValue(Name, Existing) and (Existing.Kind = skRoutine)
      and (FCode.Routines[Existing.Slot].Body = nil);
    if Completing then
      Routine := FCode.Routines[Existing.Slot]
    else
    begin
      Routine := TPspRoutine.Create();
      Symbol := TSymbol.Create();
      Symbol.Kind := skRoutine;
      Symbol.Slot := FCode.Routines.Count;
      Symbol.ValueType := nil;
      Declare(Name, Symbol, Row, Col);
      FCode.Routines.Add(Routine);
    end;
    Routine.Name := Name;
    Routine.IsMethod := False;
    Routine.IsConstructor := False;
    Routine.IsVirtual := False;
    Routine.IsAbstract := False;
    Routine.OwnerClass := nil;
    Routine.Visibility := PspPublic;
  end;
  Routine.Row := Row;
  Routine.Col := Col;
  Routine.Body := nil;
  ParseSignature(Routine, IsFunction, OwnerClass, Row, Col);
  if OwnerClass <> nil then
  begin
    FClass := OwnerClass;
    FRoutineName := MethodName;
    Same := (DeclaredTypes.Count = Routine.SlotTypes.Count)
      and (DeclaredByReference.Count = Routine.ByReference.Count);
    if Same then
      for Index := 0 to DeclaredTypes.Count - 1 do
        if not SameType(DeclaredTypes[Index], Routine.SlotTypes[Index]) then
          Same := False;
    if Same then
      for Index := 0 to DeclaredByReference.Count - 1 do
        if DeclaredByReference[Index] <> Routine.ByReference[Index] then
          Same := False;
    if not Same then
      Fail(Row, Col, 'l''intestazione di ' + Routine.Name + ' è diversa da quella dichiarata nella classe');
  end
  else
    FRoutineName := Name;
  if IsWord('forward') then
  begin
    if Completing or (OwnerClass <> nil) then
      FailHere('procedura già dichiarata: ' + Routine.Name);
    Advance();
    ExpectSymbol(';');
  end
  else
  begin
    while IsWord('var') or IsWord('const') or IsWord('procedure') or IsWord('function') do
    begin
      if IsWord('var') then
        ParseVarSection()
      else if IsWord('const') then
        ParseConstSection()
      else
        FailHere('una procedura dentro un''altra non è ammessa');
    end;
    Routine.Body := ParseCompound();
    ExpectSymbol(';');
  end;
  FLocalSymbols := nil;
  FRoutine := nil;
  FRoutineName := '';
  FClass := nil;
end;

procedure TCompiler.ParseArguments(Node: TPspNode);
var
  Closing: string;
begin
  Node.Items := TList<TPspNode>.Create();
  if not (IsSymbol('(') or IsSymbol('[')) then
    Exit;
  if IsSymbol('(') then
    Closing := ')'
  else
    Closing := ']';
  Advance();
  if IsSymbol(Closing) then
  begin
    Advance();
    Exit;
  end;
  repeat
    if Node.Items.Count > 0 then
      Advance();
    Node.Items.Add(ParseExpression());
  until not IsSymbol(',');
  ExpectSymbol(Closing);
end;

function TCompiler.IsAssignable(Node: TPspNode): Boolean;
begin
  case Node.Kind of
    nkGlobal, nkLocal: Result := not Node.ReadOnly;
    nkIndex, nkField: Result := IsAssignable(Node.First);
    nkHostCall: Result := True;
    { un campo di un oggetto si assegna sempre: è l'oggetto che cambia, non la variabile che lo tiene }
    nkMember: Result := True;
    { una proprietà si assegna se ha «write» }
    nkProperty: Result := Node.Third <> nil;
  else
    Result := False;
  end;
end;

{ Holder.Member, dove Holder è un oggetto di una classe della pagina e il nome del membro è già
  stato letto: un campo, oppure la chiamata di un metodo con i suoi argomenti. In nkCallMethod
  First è l'oggetto, Slot la posizione del metodo nella classe (-1: Free, che non fa nulla). }
function TCompiler.MemberAccess(Holder: TPspNode; const Member: string; Row, Col: Int): TPspNode;
var
  OwnerClass: TPspType;
  FieldIndex, MethodIndex, Index: Int;
  Routine: TPspRoutine;
  Found: TPspProperty;
begin
  OwnerClass := Holder.ValueType;
  FieldIndex := ClassFieldIndex(OwnerClass, Member);
  if (FieldIndex < 0) and (ClassPropertyIndex(OwnerClass, Member) >= 0) then
  begin
    { in nkProperty Second legge e Third scrive (nil dove la proprietà non lo permette) }
    Found := OwnerClass.Properties[ClassPropertyIndex(OwnerClass, Member)];
    CheckVisible(Found.Visibility, Found.OwnerClass, Member, Row, Col);
    Result := NewNode(nkProperty);
    Result.Row := Row;
    Result.Col := Col;
    Result.Name := Member;
    Result.First := Holder;
    Result.ValueType := Found.ValueType;
    Result.Second := AccessorNode(Holder, Found.ReadField, Found.ReadMethod, Member, Found.ValueType, Row, Col);
    Result.Third := AccessorNode(Holder, Found.WriteField, Found.WriteMethod, Member, nil, Row, Col);
    if (Result.Third <> nil) and (Result.Third.Kind = nkMember) then
      Result.Third.ValueType := Found.ValueType;
    Exit;
  end;
  if FieldIndex >= 0 then
  begin
    CheckVisible(OwnerClass.FieldVisibility[FieldIndex], OwnerClass.FieldOwners[FieldIndex], Member, Row, Col);
    Result := NewNode(nkMember);
    Result.Row := Row;
    Result.Col := Col;
    Result.First := Holder;
    Result.Slot := FieldIndex;
    Result.ValueType := OwnerClass.FieldTypes[FieldIndex];
    Exit;
  end;
  MethodIndex := ClassMethodIndex(OwnerClass, Member);
  if (MethodIndex < 0) and (Member <> 'free') then
    Fail(Row, Col, OwnerClass.Title + ' non ha il membro «' + Member + '»');
  Result := NewNode(nkCallMethod);
  Result.Row := Row;
  Result.Col := Col;
  Result.First := Holder;
  Result.Name := Member;
  Result.Slot := MethodIndex;
  Result.ByName := OwnerClass.IsInterface;
  Result.ValueType := nil;
  if IsSymbol('(') then
    ParseArguments(Result)
  else
    Result.Items := TList<TPspNode>.Create();
  if MethodIndex < 0 then
  begin
    { Free è accettato per abitudine: l'oggetto dura comunque fino alla fine della pagina }
    if Result.Items.Count <> 0 then
      Fail(Row, Col, 'free: numero di argomenti sbagliato');
    Exit;
  end;
  Routine := FCode.Routines[OwnerClass.MethodRoutines[MethodIndex]];
  if Routine.IsConstructor then
    Fail(Row, Col, 'un costruttore si chiama sul tipo: ' + OwnerClass.Title + '.' + Member);
  CheckVisible(Routine.Visibility, Routine.OwnerClass, Member, Row, Col);
  Result.ValueType := Routine.SlotTypes[0];
  if Result.Items.Count <> Routine.ParamCount - 1 then
    Fail(Row, Col, Member + ': attesi ' + IntToStr(Routine.ParamCount - 1) + ' argomenti, trovati '
      + IntToStr(Result.Items.Count));
  for Index := 0 to Result.Items.Count - 1 do
    if Routine.ByReference[Index + 1] and not IsAssignable(Result.Items[Index]) then
      Fail(Result.Items[Index].Row, Result.Items[Index].Col, Member + ': l''argomento '
        + IntToStr(Index + 1) + ' dev''essere una variabile');
end;

{ «inherited Metodo(…)» chiama il metodo della classe base sullo stesso oggetto; «inherited» da
  solo chiama quello con il nome del metodo in corso e gli stessi argomenti. Come in Delphi, se
  la base non ha quel metodo «inherited» da solo (o «inherited Create») non fa nulla. In
  nkCallInherited Slot è la procedura (-1: nulla da chiamare). }
function TCompiler.ParseInherited(AsStatement: Boolean): TPspNode;
var
  Row, Col, Index, MethodIndex: Int;
  Name: string;
  Bare: Boolean;
  Routine: TPspRoutine;
  SelfNode, Passed: TPspNode;
begin
  Row := FToken.Row;
  Col := FToken.Col;
  Advance();
  if FClass = nil then
    Fail(Row, Col, '«inherited» vale solo dentro un metodo');
  Bare := not ((FToken.Kind = tokIdentifier) and not IsReserved(FToken.Text));
  if Bare then
    Name := FRoutineName
  else
  begin
    Name := FToken.Text;
    Advance();
  end;
  MethodIndex := -1;
  if FClass.Parent <> nil then
    MethodIndex := ClassMethodIndex(FClass.Parent, Name);
  SelfNode := NewNode(nkLocal);
  SelfNode.Row := Row;
  SelfNode.Col := Col;
  SelfNode.Slot := 1;
  SelfNode.ValueType := FClass;
  SelfNode.ReadOnly := True;
  Result := NewNode(nkCallInherited);
  Result.Row := Row;
  Result.Col := Col;
  Result.Name := Name;
  Result.First := SelfNode;
  Result.ValueType := nil;
  Result.Slot := -1;
  if Bare then
  begin
    Result.Items := TList<TPspNode>.Create();
    for Index := 2 to FRoutine.ParamCount do
    begin
      Passed := NewNode(nkLocal);
      Passed.Row := Row;
      Passed.Col := Col;
      Passed.Slot := Index;
      Passed.ValueType := FRoutine.SlotTypes[Index];
      Result.Items.Add(Passed);
    end;
  end
  else if IsSymbol('(') then
    ParseArguments(Result)
  else
    Result.Items := TList<TPspNode>.Create();
  if MethodIndex < 0 then
  begin
    if not (Bare or ((Name = 'create') and (Result.Items.Count = 0))) then
      Fail(Row, Col, 'la classe base non ha il metodo «' + Name + '»');
    if not AsStatement then
      Fail(Row, Col, 'la classe base non ha il metodo «' + Name + '»: non c''è un valore');
    Exit;
  end;
  Routine := FCode.Routines[FClass.Parent.MethodRoutines[MethodIndex]];
  if Routine.IsConstructor and not FRoutine.IsConstructor then
    Fail(Row, Col, 'il costruttore della classe base si chiama solo da un costruttore');
  Result.Slot := FClass.Parent.MethodRoutines[MethodIndex];
  Result.ValueType := Routine.SlotTypes[0];
  if Result.Items.Count <> Routine.ParamCount - 1 then
    Fail(Row, Col, 'inherited ' + Name + ': attesi ' + IntToStr(Routine.ParamCount - 1) + ' argomenti, trovati '
      + IntToStr(Result.Items.Count));
  for Index := 0 to Result.Items.Count - 1 do
    if Routine.ByReference[Index + 1] and not IsAssignable(Result.Items[Index]) then
      Fail(Result.Items[Index].Row, Result.Items[Index].Col, Name + ': l''argomento '
        + IntToStr(Index + 1) + ' dev''essere una variabile');
  if not AsStatement and (Result.ValueType = nil) then
    Fail(Row, Col, Name + ' è una procedura: non dà un valore');
end;

function TCompiler.ParseDesignator(AsStatement: Boolean): TPspNode;
var
  Name, Member: string;
  Row, Col, MinArgs, MaxArgs, Index, FieldIndex, MethodIndex: Int;
  ClassType: TPspType;
  SelfNode: TPspNode;
  Symbol: TSymbol;
  Builtin: TPspBuiltin;
  Routine: TPspRoutine;
  Outer: TPspNode;
  HostObject: TPspHostObject;
begin
  Row := FToken.Row;
  Col := FToken.Col;
  if (FToken.Kind <> tokIdentifier) or IsReserved(FToken.Text) then
    FailHere('atteso un nome, trovato ' + TokenText(FToken));
  Name := FToken.Text;
  Advance();
  Symbol := FindSymbol(Name);
  HostObject := nil;
  if Symbol = nil then
    HostObject := FHost.Find(Name);
  ClassType := nil;
  if (Symbol = nil) and (HostObject = nil) then
    if not (FTypes.TryGetValue(Name, ClassType) and (ClassType.Kind = tyClass)) then
      ClassType := nil;
  if (FClass <> nil) and not FLocalSymbols.ContainsKey(Name)
    and ((ClassFieldIndex(FClass, Name) >= 0) or (ClassMethodIndex(FClass, Name) >= 0)
    or (ClassPropertyIndex(FClass, Name) >= 0)) then
  begin
    { dentro un metodo un membro della classe si usa per nome, e nasconde una variabile globale }
    if (Name = FRoutineName) and FRoutine.HasResult and IsSymbol(':=') then
    begin
      Result := NewNode(nkLocal);
      Result.Slot := 0;
      Result.ValueType := FRoutine.SlotTypes[0];
    end
    else
    begin
      SelfNode := NewNode(nkLocal);
      SelfNode.Row := Row;
      SelfNode.Col := Col;
      SelfNode.Slot := 1;
      SelfNode.ValueType := FClass;
      SelfNode.ReadOnly := True;
      Result := MemberAccess(SelfNode, Name, Row, Col);
    end;
  end
  else if ClassType <> nil then
  begin
    { Classe.Create(…): un oggetto nuovo. Senza un costruttore dichiarato vale Create senza argomenti. }
    if ClassType.IsInterface then
      Fail(Row, Col, Name + ' è un''interfaccia: gli oggetti si creano da una classe che la realizza');
    ExpectSymbol('.');
    Member := TakeName('il nome del costruttore');
    MethodIndex := ClassMethodIndex(ClassType, Member);
    if (MethodIndex < 0) and (Member <> 'create') then
      Fail(Row, Col, Name + ' non ha il costruttore «' + Member + '»');
    Result := NewNode(nkNew);
    Result.Name := Member;
    Result.ValueType := ClassType;
    Result.Slot := -1;
    if IsSymbol('(') then
      ParseArguments(Result)
    else
      Result.Items := TList<TPspNode>.Create();
    if MethodIndex < 0 then
    begin
      if Result.Items.Count <> 0 then
        Fail(Row, Col, Name + '.create: attesi 0 argomenti, trovati ' + IntToStr(Result.Items.Count));
    end
    else
    begin
      Routine := FCode.Routines[ClassType.MethodRoutines[MethodIndex]];
      if not Routine.IsConstructor then
        Fail(Row, Col, Member + ' non è un costruttore: si chiama su un oggetto, non su ' + Name);
      CheckVisible(Routine.Visibility, Routine.OwnerClass, Member, Row, Col);
      Result.Slot := ClassType.MethodRoutines[MethodIndex];
      if Result.Items.Count <> Routine.ParamCount - 1 then
        Fail(Row, Col, Name + '.' + Member + ': attesi ' + IntToStr(Routine.ParamCount - 1)
          + ' argomenti, trovati ' + IntToStr(Result.Items.Count));
      for Index := 0 to Result.Items.Count - 1 do
        if Routine.ByReference[Index + 1] and not IsAssignable(Result.Items[Index]) then
          Fail(Result.Items[Index].Row, Result.Items[Index].Col, Member + ': l''argomento '
            + IntToStr(Index + 1) + ' dev''essere una variabile');
    end;
  end
  else if (Symbol <> nil) and (Symbol.Kind = skRoutine) and (FRoutine <> nil) and (Name = FRoutineName)
    and FRoutine.HasResult and IsSymbol(':=') then
  begin
    { Nome := valore dentro la funzione Nome: è Result }
    Result := NewNode(nkLocal);
    Result.Slot := 0;
    Result.ValueType := FRoutine.SlotTypes[0];
  end
  else if (Symbol <> nil) and (Symbol.Kind = skRoutine) then
  begin
    Routine := FCode.Routines[Symbol.Slot];
    Result := NewNode(nkCallRoutine);
    Result.Slot := Symbol.Slot;
    Result.ValueType := Routine.SlotTypes[0];
    ParseArguments(Result);
    if Result.Items.Count <> Routine.ParamCount then
      Fail(Row, Col, Name + ': attesi ' + IntToStr(Routine.ParamCount) + ' argomenti, trovati '
        + IntToStr(Result.Items.Count));
    for Index := 0 to Routine.ParamCount - 1 do
      if Routine.ByReference[Index] and not IsAssignable(Result.Items[Index]) then
        Fail(Result.Items[Index].Row, Result.Items[Index].Col, Name + ': l''argomento '
          + IntToStr(Index + 1) + ' dev''essere una variabile');
    if not AsStatement and not Routine.HasResult then
      Fail(Row, Col, Name + ' è una procedura: non dà un valore');
  end
  else if Symbol <> nil then
  begin
    if Symbol.Kind = skLocal then
      Result := NewNode(nkLocal)
    else
      Result := NewNode(nkGlobal);
    Result.Slot := Symbol.Slot;
    Result.ValueType := Symbol.ValueType;
    Result.ReadOnly := Symbol.ReadOnly;
  end
  else if HostObject <> nil then
  begin
    Member := '';
    if IsSymbol('.') then
    begin
      Advance();
      if FToken.Kind <> tokIdentifier then
        FailHere('atteso il nome di un membro di ' + Name);
      Member := FToken.Text;
      Advance();
    end
    else if not IsSymbol('[') then
    begin
      { il nome da solo è l'oggetto stesso: lo si passa a un metodo che ne vuole uno }
      Result := NewNode(nkHostObject);
      Result.Slot := HostIndex(Name);
      Exit;
    end;
    if not HostObject.HasMember(Member) then
      Fail(Row, Col, Name + ' non ha il membro «' + Member + '»');
    Result := NewNode(nkHostCall);
    Result.Slot := HostIndex(Name);
    Result.Name := Member;
    ParseArguments(Result);
  end
  else if FindBuiltin(Name, Builtin, MinArgs, MaxArgs) then
  begin
    Result := NewNode(nkCallBuiltin);
    Result.Slot := Ord(Builtin);
    ParseArguments(Result);
    if (Result.Items.Count < MinArgs) or (Result.Items.Count > MaxArgs) then
      Fail(Row, Col, Name + ': numero di argomenti sbagliato');
    if (Builtin = bfInc) or (Builtin = bfDec) or (Builtin = bfSetLength) then
      { una proprietà di un oggetto (Session['n']) si assegna ma non è una variabile }
      if not IsAssignable(Result.Items[0]) or (Result.Items[0].Kind = nkHostCall) then
        Fail(Row, Col, Name + ': il primo argomento dev''essere una variabile');
    if Builtin = bfDelete then
      if not IsAssignable(Result.Items[0]) or (Result.Items[0].Kind = nkHostCall) then
        Fail(Row, Col, Name + ': il primo argomento dev''essere una variabile');
    if Builtin = bfInsert then
      if not IsAssignable(Result.Items[1]) or (Result.Items[1].Kind = nkHostCall) then
        Fail(Row, Col, Name + ': il secondo argomento dev''essere una variabile');
  end
  else if (FHost.Functions <> nil) and FHost.Functions.HasMember(Name) then
  begin
    Result := NewNode(nkHostFunction);
    Result.Name := Name;
    ParseArguments(Result);
  end
  else
  begin
    Fail(Row, Col, 'identificatore sconosciuto: ' + Name);
    Result := nil;
  end;
  Result.Row := Row;
  Result.Col := Col;
  while IsSymbol('[') or IsSymbol('.') do
  begin
    if IsSymbol('[') then
    begin
      { la posizione è quella del nome, come la dà Pascal Script }
      Outer := NewNode(nkIndex);
      Outer.Row := Result.Row;
      Outer.Col := Result.Col;
      Advance();
      Outer.First := Result;
      Outer.Second := ParseExpression();
      ExpectSymbol(']');
      if (Result.ValueType <> nil) and (Result.ValueType.Kind = tyArray) then
        Outer.ValueType := Result.ValueType.Element;
    end
    else if (Result.ValueType <> nil) and (Result.ValueType.Kind = tyClass) then
    begin
      Advance();
      if FToken.Kind <> tokIdentifier then
        FailHere('atteso il nome di un membro');
      Member := FToken.Text;
      FieldIndex := FToken.Row;
      MethodIndex := FToken.Col;
      Advance();
      Outer := MemberAccess(Result, Member, FieldIndex, MethodIndex);
    end
    else if (Result.ValueType <> nil) and (Result.ValueType.Kind = tyRecord) then
    begin
      Advance();
      if FToken.Kind <> tokIdentifier then
        FailHere('atteso il nome di un campo');
      FieldIndex := -1;
      for Index := 0 to Result.ValueType.FieldNames.Count - 1 do
        if Result.ValueType.FieldNames[Index] = FToken.Text then
          FieldIndex := Index;
      if (FieldIndex < 0) and (Result.ValueType.Title <> '') and (FHost.Functions <> nil)
        and FHost.Functions.HasMember(Result.ValueType.Title + '.' + FToken.Text) then
      begin
        { un metodo di un record dell'ospite (Data.ToString): lo esegue CallHost }
        Outer := NewNode(nkHostCall);
        Outer.First := Result;
        Outer.Name := FToken.Text;
        Advance();
        ParseArguments(Outer);
      end
      else
      begin
        if FieldIndex < 0 then
          FailHere('il record non ha il campo «' + FToken.Text + '»');
        Outer := NewNode(nkField);
        Outer.First := Result;
        Outer.Slot := FieldIndex;
        Outer.ValueType := Result.ValueType.FieldTypes[FieldIndex];
        Advance();
      end;
    end
    else
    begin
      Advance();
      if FToken.Kind <> tokIdentifier then
        FailHere('atteso il nome di un membro');
      Outer := NewNode(nkHostCall);
      Outer.First := Result;
      Outer.Name := FToken.Text;
      Advance();
      ParseArguments(Outer);
    end;
    Result := Outer;
  end;
  if not AsStatement and (Result.Kind = nkCallMethod) and (Result.ValueType = nil) then
    Fail(Result.Row, Result.Col, Result.Name + ' è una procedura: non dà un valore');
end;

function TCompiler.ParseFactor: TPspNode;
begin
  Inc(FNesting);
  if FNesting > MaxSourceNesting then
    FailHere('espressione troppo annidata');
  if FToken.Kind = tokInteger then
  begin
    Result := NewNode(nkConst);
    Result.Value := PspInteger(FToken.IntValue);
    Advance();
  end
  else if FToken.Kind = tokFloat then
  begin
    Result := NewNode(nkConst);
    Result.Value := PspFloat(FToken.FloatValue);
    Advance();
  end
  else if FToken.Kind = tokString then
  begin
    Result := NewNode(nkConst);
    Result.Value := PspText(FToken.Text);
    Advance();
  end
  else if IsSymbol('(') then
  begin
    Advance();
    Result := ParseExpression();
    ExpectSymbol(')');
  end
  else if IsWord('not') then
  begin
    Result := NewNode(nkUnary);
    Result.Operation := opNot;
    Advance();
    Result.First := ParseFactor();
  end
  else if IsSymbol('-') then
  begin
    Result := NewNode(nkUnary);
    Result.Operation := opNegate;
    Advance();
    Result.First := ParseFactor();
  end
  else if IsSymbol('+') then
  begin
    Advance();
    Result := ParseFactor();
  end
  else if IsWord('true') or IsWord('false') then
  begin
    Result := NewNode(nkConst);
    Result.Value := PspBoolean(IsWord('true'));
    Advance();
  end
  else if IsWord('nil') then
  begin
    { nessun oggetto: ciò che un metodo dell'ospite può restituire al posto di un oggetto }
    Result := NewNode(nkConst);
    Result.Value := PspObject(nil);
    Advance();
  end
  else if IsSymbol('[') then
  begin
    FailHere('gli insiemi non ci sono in questa versione');
    Result := nil;
  end
  else if IsWord('inherited') then
    Result := ParseInherited(False)
  else if (FToken.Kind = tokIdentifier) and not IsReserved(FToken.Text) then
    Result := ParseDesignator(False)
  else
  begin
    FailHere('attesa un''espressione, trovato ' + TokenText(FToken));
    Result := nil;
  end;
  Dec(FNesting);
end;

function TCompiler.ParseTerm: TPspNode;
var
  Outer: TPspNode;
  Found: Boolean;
  Operation: TPspOperation;
begin
  Result := ParseFactor();
  while True do
  begin
    Found := True;
    Operation := opMultiply;
    if IsSymbol('*') then
      Operation := opMultiply
    else if IsSymbol('/') then
      Operation := opDivide
    else if IsWord('div') then
      Operation := opIntDivide
    else if IsWord('mod') then
      Operation := opModulo
    else if IsWord('and') then
      Operation := opAnd
    else if IsWord('shl') then
      Operation := opShiftLeft
    else if IsWord('shr') then
      Operation := opShiftRight
    else
      Found := False;
    if not Found then
      Break;
    Outer := NewNode(nkBinary);
    Outer.Operation := Operation;
    Advance();
    Outer.First := Result;
    Outer.Second := ParseFactor();
    Result := Outer;
  end;
end;

function TCompiler.ParseSimple: TPspNode;
var
  Outer: TPspNode;
  Found: Boolean;
  Operation: TPspOperation;
begin
  Result := ParseTerm();
  while True do
  begin
    Found := True;
    Operation := opAdd;
    if IsSymbol('+') then
      Operation := opAdd
    else if IsSymbol('-') then
      Operation := opSubtract
    else if IsWord('or') then
      Operation := opOr
    else if IsWord('xor') then
      Operation := opXor
    else
      Found := False;
    if not Found then
      Break;
    Outer := NewNode(nkBinary);
    Outer.Operation := Operation;
    Advance();
    Outer.First := Result;
    Outer.Second := ParseTerm();
    Result := Outer;
  end;
end;

function TCompiler.ParseExpression: TPspNode;
var
  Outer: TPspNode;
  Found: Boolean;
  Operation: TPspOperation;
begin
  Inc(FNesting);
  if FNesting > MaxSourceNesting then
    FailHere('espressione troppo annidata');
  Result := ParseSimple();
  while True do
  begin
    if IsWord('is') then
    begin
      { Oggetto is Classe: vero se l'oggetto è di quella classe o di una che la estende }
      Outer := NewNode(nkIs);
      Advance();
      Outer.First := Result;
      Outer.ValueType := ParseType();
      if Outer.ValueType.Kind <> tyClass then
        Fail(Outer.Row, Outer.Col, '«is» vuole il nome di una classe della pagina');
      Result := Outer;
      Continue;
    end;
    Found := True;
    Operation := opEqual;
    if IsSymbol('=') then
      Operation := opEqual
    else if IsSymbol('<>') then
      Operation := opNotEqual
    else if IsSymbol('<') then
      Operation := opLess
    else if IsSymbol('<=') then
      Operation := opLessEqual
    else if IsSymbol('>') then
      Operation := opGreater
    else if IsSymbol('>=') then
      Operation := opGreaterEqual
    else
      Found := False;
    if not Found then
      Break;
    Outer := NewNode(nkBinary);
    Outer.Operation := Operation;
    Advance();
    Outer.First := Result;
    Outer.Second := ParseSimple();
    Result := Outer;
  end;
  Dec(FNesting);
end;

function TCompiler.ParseStatementList: TPspNode;
begin
  Result := NewNode(nkBlock);
  Result.Items := TList<TPspNode>.Create();
  while True do
  begin
    Result.Items.Add(ParseStatement());
    if IsSymbol(';') then
      Advance()
    else
      Break;
  end;
end;

function TCompiler.ParseCompound: TPspNode;
begin
  ExpectWord('begin');
  Result := ParseStatementList();
  if not IsWord('end') then
    FailHere('atteso «;» oppure «end», trovato ' + TokenText(FToken));
  Advance();
end;

function TCompiler.ParseFor: TPspNode;
begin
  Result := NewNode(nkFor);
  Advance();
  Result.First := ParseDesignator(False);
  if not ((Result.First.Kind = nkGlobal) or (Result.First.Kind = nkLocal)) or Result.First.ReadOnly then
    Fail(Result.First.Row, Result.First.Col, 'il contatore di un «for» dev''essere una variabile');
  ExpectSymbol(':=');
  Result.Second := ParseExpression();
  if IsWord('downto') then
    Result.Descending := True
  else if not IsWord('to') then
    FailHere('atteso «to» oppure «downto», trovato ' + TokenText(FToken));
  Advance();
  Result.Third := ParseExpression();
  ExpectWord('do');
  Inc(FLoopDepth);
  Result.Fourth := ParseStatement();
  Dec(FLoopDepth);
end;

function TCompiler.ParseCase: TPspNode;
var
  Arm, Mark, Range: TPspNode;
begin
  Result := NewNode(nkCase);
  Result.Items := TList<TPspNode>.Create();
  Advance();
  Result.First := ParseExpression();
  ExpectWord('of');
  while not (IsWord('end') or IsWord('else')) do
  begin
    Arm := NewNode(nkCaseArm);
    Arm.Items := TList<TPspNode>.Create();
    repeat
      if Arm.Items.Count > 0 then
        Advance();
      Mark := ParseExpression();
      if IsSymbol('..') then
      begin
        Range := NewNode(nkRange);
        Advance();
        Range.First := Mark;
        Range.Second := ParseExpression();
        Mark := Range;
      end;
      Arm.Items.Add(Mark);
    until not IsSymbol(',');
    ExpectSymbol(':');
    Arm.First := ParseStatement();
    Result.Items.Add(Arm);
    if IsSymbol(';') then
      Advance()
    else if not (IsWord('end') or IsWord('else')) then
      FailHere('atteso «;» oppure «end», trovato ' + TokenText(FToken));
  end;
  if IsWord('else') then
  begin
    Advance();
    Result.Second := ParseStatementList();
  end;
  ExpectWord('end');
end;

function TCompiler.ParseTry: TPspNode;
begin
  Result := NewNode(nkTryExcept);
  Advance();
  Result.First := ParseStatementList();
  if IsWord('finally') then
    Result.Kind := nkTryFinally
  else if not IsWord('except') then
    FailHere('atteso «except» oppure «finally», trovato ' + TokenText(FToken));
  Advance();
  if IsWord('on') then
    FailHere('«on … do» non c''è in questa versione: scrivi le istruzioni subito dopo «except»');
  Result.Second := ParseStatementList();
  ExpectWord('end');
end;

function TCompiler.ParseStatement: TPspNode;
var
  Target: TPspNode;
  StartRow, StartCol: Int;
begin
  Inc(FNesting);
  if FNesting > MaxSourceNesting then
    FailHere('istruzioni troppo annidate');
  if IsWord('begin') then
    Result := ParseCompound()
  else if IsWord('if') then
  begin
    Result := NewNode(nkIf);
    Advance();
    Result.First := ParseExpression();
    ExpectWord('then');
    Result.Second := ParseStatement();
    if IsWord('else') then
    begin
      Advance();
      Result.Third := ParseStatement();
    end;
  end
  else if IsWord('while') then
  begin
    Result := NewNode(nkWhile);
    Advance();
    Result.First := ParseExpression();
    ExpectWord('do');
    Inc(FLoopDepth);
    Result.Second := ParseStatement();
    Dec(FLoopDepth);
  end
  else if IsWord('repeat') then
  begin
    Result := NewNode(nkRepeat);
    Advance();
    Inc(FLoopDepth);
    Result.First := ParseStatementList();
    Dec(FLoopDepth);
    ExpectWord('until');
    Result.Second := ParseExpression();
  end
  else if IsWord('for') then
    Result := ParseFor()
  else if IsWord('case') then
    Result := ParseCase()
  else if IsWord('try') then
    Result := ParseTry()
  else if IsWord('exit') then
  begin
    Result := NewNode(nkExit);
    Advance();
  end
  else if IsWord('break') or IsWord('continue') then
  begin
    if FLoopDepth = 0 then
      FailHere('«' + FToken.Text + '» fuori da un ciclo');
    if IsWord('break') then
      Result := NewNode(nkBreak)
    else
      Result := NewNode(nkContinue);
    Advance();
  end
  else if IsWord('raise') or IsWord('with') or IsWord('type') then
  begin
    FailHere('«' + FToken.Text + '» non c''è in questa versione');
    Result := nil;
  end
  else if IsWord('inherited') then
  begin
    Target := ParseInherited(True);
    Result := NewNode(nkCallStatement);
    Result.Row := Target.Row;
    Result.Col := Target.Col;
    Result.First := Target;
  end
  else if (FToken.Kind = tokIdentifier) and not IsReserved(FToken.Text) then
  begin
    StartRow := FToken.Row;
    StartCol := FToken.Col;
    Target := ParseDesignator(True);
    { Oggetto.Campo e Oggetto.Metodo portano la posizione del membro: l'errore d'esecuzione
      dell'istruzione va invece al suo inizio }
    if (Target.Kind <> nkMember) and (Target.Kind <> nkCallMethod) and (Target.Kind <> nkProperty) then
    begin
      StartRow := Target.Row;
      StartCol := Target.Col;
    end;
    if IsSymbol(':=') then
    begin
      if not IsAssignable(Target) then
        Fail(Target.Row, Target.Col, 'qui non si può assegnare un valore');
      Result := NewNode(nkAssign);
      Result.Row := StartRow;
      Result.Col := StartCol;
      Advance();
      Result.First := Target;
      Result.Second := ParseExpression();
    end
    else
    begin
      if not ((Target.Kind = nkCallRoutine) or (Target.Kind = nkCallBuiltin)
        or (Target.Kind = nkHostCall) or (Target.Kind = nkHostFunction)
        or (Target.Kind = nkCallMethod) or (Target.Kind = nkNew)) then
        FailHere('atteso «:=», trovato ' + TokenText(FToken));
      Result := NewNode(nkCallStatement);
      Result.Row := StartRow;
      Result.Col := StartCol;
      Result.First := Target;
    end;
  end
  else
    Result := NewNode(nkEmpty);
  Dec(FNesting);
end;

function TCompiler.Compile: TPspCode;
var
  Index: Int;
begin
  Advance();
  FCode.Initialisers := NewNode(nkBlock);
  FCode.Initialisers.Items := TList<TPspNode>.Create();
  while not IsWord('begin') do
  begin
    if IsWord('var') then
      ParseVarSection()
    else if IsWord('const') then
      ParseConstSection()
    else if IsWord('procedure') or IsWord('function') or IsWord('constructor') then
      ParseRoutine()
    else if IsWord('type') then
      ParseTypeSection()
    else
      FailHere('atteso «begin», trovato ' + TokenText(FToken));
  end;
  FCode.Main := ParseCompound();
  ExpectSymbol('.');
  if FToken.Kind <> tokEnd then
    FailHere('testo dopo la fine del programma');
  for Index := 0 to FClasses.Count - 1 do
    if not FClasses[Index].Complete then
      Fail(1, 1, 'classe annunciata con «class;» ma mai dichiarata: ' + FClasses[Index].Title);
  for Index := 0 to FCode.Routines.Count - 1 do
    if (FCode.Routines[Index].Body = nil) and not FCode.Routines[Index].IsAbstract then
    begin
      if FCode.Routines[Index].IsMethod then
        Fail(FCode.Routines[Index].Row, FCode.Routines[Index].Col,
          'metodo dichiarato nella classe ma mai scritto: ' + FCode.Routines[Index].Name);
      Fail(FCode.Routines[Index].Row, FCode.Routines[Index].Col,
        'dichiarata «forward» ma mai scritta: ' + FCode.Routines[Index].Name);
    end;
  Result := FCode;
end;

function PspCompile(const Source: string; Host: TPspHost): TPspCode;
var
  Compiler: TCompiler;
begin
  Compiler := TCompiler.Create(Source, Host);
  Result := Compiler.Compile();
end;

{ ------------------------------------------------------------------ esecuzione }

constructor TPspExecution.Create(ACode: TPspCode; AHost: TPspHost);
begin
  inherited Create();
  FCode := ACode;
  FHost := AHost;
  FHostObjects := TList<TPspHostObject>.Create();
  FFrame := nil;
  FSignal := sgNone;
  FSteps := 0;
  FCallDepth := 0;
  FNesting := 0;
  FRow := 0;
  FCol := 0;
  Output := TStringBuilder.Create();
  MaxSteps := PspDefaultMaxSteps;
  MaxOutput := PspDefaultMaxOutput;
  MaxText := PspDefaultMaxText;
  MaxCallDepth := PspDefaultMaxCallDepth;
  MaxNesting := PspDefaultMaxNesting;
  MaxObjects := PspDefaultMaxObjects;
  FInstances := TList<TPspInstance>.Create();
end;

{ La posizione di un errore d'esecuzione è l'inizio dell'istruzione in corso, come in Pascal
  Script: così le due versioni indicano lo stesso punto della pagina. }
procedure TPspExecution.Fail(Node: TPspNode; const Msg: string);
begin
  if (FRow = 0) and (Node <> nil) then
    raise EPspScriptError.CreateAt(sekRuntime, Node.Row, Node.Col, Msg);
  raise EPspScriptError.CreateAt(sekRuntime, FRow, FCol, Msg);
end;

procedure TPspExecution.Limit(const Msg: string);
begin
  raise EPspScriptError.CreateAt(sekLimit, FRow, FCol, Msg);
end;

procedure TPspExecution.Emit(const Text: string);
begin
  if FSignal = sgStop then
    Exit;
  if Output.Length + Length(Text) > MaxOutput then
    Limit('la pagina produce troppo testo (limite ' + IntToStr(MaxOutput) + ' byte)');
  Output.Append(Text);
end;

procedure TPspExecution.Stop;
begin
  FSignal := sgStop;
end;

function TPspExecution.Stopped: Boolean;
begin
  Result := FSignal = sgStop;
end;

procedure TPspExecution.Tick(Node: TPspNode);
begin
  Inc(FSteps);
  FRow := Node.Row;
  FCol := Node.Col;
  if FSteps > MaxSteps then
    Limit('la pagina esegue troppe istruzioni (limite ' + IntToStr(MaxSteps) + ')');
end;

function TPspExecution.DefaultValue(Wanted: TPspType): TPspValue;
var
  Fresh: TPspArray;
  Blank: TPspRecord;
  Index: Int;
begin
  if Wanted = nil then
    Exit(PspNone());
  case Wanted.Kind of
    tyRecord:
      begin
        Blank := TPspRecord.Create();
        Blank.RecordType := Wanted;
        SetLength(Blank.Fields, Wanted.FieldTypes.Count);
        for Index := 0 to Wanted.FieldTypes.Count - 1 do
          Blank.Fields[Index] := DefaultValue(Wanted.FieldTypes[Index]);
        Result := PspNone();
        Result.Kind := vkRecord;
        Result.Ref := Blank;
      end;
    tyInteger: Result := PspInteger(0);
    tyFloat: Result := PspFloat(0.0);
    tyString: Result := PspText('');
    tyChar: Result := PspText(Chr(0));
    tyBoolean: Result := PspBoolean(False);
    tyClass:
      begin
        { nil: l'oggetto nasce con Classe.Create }
        Result := PspNone();
        Result.Kind := vkInstance;
      end;
    tyArray:
      begin
        Fresh := TPspArray.Create();
        Fresh.ElementType := Wanted.Element;
        SetLength(Fresh.Items, 0);
        Result := PspNone();
        Result.Kind := vkArray;
        Result.Ref := Fresh;
      end;
  else
    Result := PspObject(nil);
  end;
end;

function TPspExecution.Coerce(const Value: TPspValue; Wanted: TPspType; Node: TPspNode): TPspValue;
var
  Fits, Flag: Boolean;
  Whole: Int64;
  Real: Float64;
begin
  if Wanted = nil then
    Exit(Value);
  if Value.Loose then
  begin
    { un valore «variante» prende il tipo della variabile, se si può }
    Fits := True;
    Result := PspNone();
    case Wanted.Kind of
      tyInteger:
        begin
          Fits := PspLooseToInteger(Value, Whole);
          Result := PspInteger(Whole);
        end;
      tyFloat:
        begin
          Fits := PspLooseToFloat(Value, Real);
          Result := PspFloat(Real);
        end;
      tyString: Result := PspText(PspValueText(Value));
      tyChar:
        begin
          Result := PspText(PspValueText(Value));
          Fits := Length(Result.Text) = 1;
        end;
      tyBoolean:
        begin
          Fits := PspLooseToBoolean(Value, Flag);
          Result := PspBoolean(Flag);
        end;
      tyClass:
        begin
          { una chiave di Session o Application mai scritta: nessun oggetto }
          Fits := (Value.Kind = vkString) and (Value.Text = '');
          Result := DefaultValue(Wanted);
        end;
    else
      Fits := False;
    end;
    if not Fits then
      Fail(Node, 'tipo non compatibile: atteso ' + TypeName(Wanted) + ', trovato ' + KindName(Value.Kind)
        + ' «' + PspValueText(Value) + '»');
    Exit;
  end;
  Fits := False;
  case Wanted.Kind of
    tyInteger: Fits := Value.Kind = vkInteger;
    tyFloat:
      begin
        if Value.Kind = vkInteger then
          Exit(PspFloat(IntegerToFloat(Value.IntValue)));
        Fits := Value.Kind = vkFloat;
      end;
    tyString: Fits := Value.Kind = vkString;
    tyChar: Fits := (Value.Kind = vkString) and (Length(Value.Text) = 1);
    tyBoolean: Fits := Value.Kind = vkBoolean;
    tyArray: Fits := Value.Kind = vkArray;
    tyObject: Fits := Value.Kind = vkObject;
    tyRecord:
      { un record si copia: due variabili non condividono mai i campi }
      if (Value.Kind = vkRecord) and (TPspRecord(Value.Ref).RecordType = Wanted) then
        Exit(CopyRecord(TPspRecord(Value.Ref)));
    tyClass:
      begin
        { un oggetto non si copia: passa il riferimento. nil va bene per ogni classe }
        if (Value.Kind = vkObject) and (Value.Ref = nil) then
          Exit(DefaultValue(Wanted));
        if Value.Kind = vkInstance then
        begin
          if (Value.Ref = nil) or DescendsFrom(TPspInstance(Value.Ref).InstanceType, Wanted) then
            Exit(Value);
          Fail(Node, 'tipo non compatibile: atteso ' + TypeName(Wanted) + ', trovato '
            + TypeName(TPspInstance(Value.Ref).InstanceType));
        end;
      end;
  end;
  if not Fits then
    Fail(Node, 'tipo non compatibile: atteso ' + TypeName(Wanted) + ', trovato ' + KindName(Value.Kind));
  Result := Value;
end;

function TPspExecution.Truth(Node: TPspNode): Boolean;
var
  Value: TPspValue;
begin
  Value := Evaluate(Node);
  if Value.Loose and PspLooseToBoolean(Value, Result) then
    Exit;
  if Value.Kind <> vkBoolean then
    Fail(Node, 'atteso un booleano, trovato ' + KindName(Value.Kind));
  Result := Value.IntValue <> 0;
end;

function TPspExecution.IntegerOf(Node: TPspNode): Int64;
var
  Value: TPspValue;
begin
  Value := Evaluate(Node);
  if Value.Loose and PspLooseToInteger(Value, Result) then
    Exit;
  if Value.Kind <> vkInteger then
    Fail(Node, 'atteso un intero, trovato ' + KindName(Value.Kind));
  Result := Value.IntValue;
end;

function TPspExecution.TextOf(Node: TPspNode): string;
var
  Value: TPspValue;
begin
  Value := Evaluate(Node);
  if Value.Loose and (Value.Kind <> vkObject) and (Value.Kind <> vkArray) and (Value.Kind <> vkRecord) then
    Exit(PspValueText(Value));
  if Value.Kind <> vkString then
    Fail(Node, 'attesa una stringa, trovato ' + KindName(Value.Kind));
  Result := Value.Text;
end;

function IsNumber(const Value: TPspValue): Boolean;
begin
  Result := (Value.Kind = vkInteger) or (Value.Kind = vkFloat);
end;

function AsFloat(const Value: TPspValue): Float64;
begin
  if Value.Kind = vkInteger then
    Result := IntegerToFloat(Value.IntValue)
  else
    Result := Value.FloatValue;
end;

{ Un valore «variante» come numero: un testo dev'essere scritto come un numero, un booleano
  vale -1 o 0. Il risultato è intero se può. }
function TPspExecution.LooseNumber(const Value: TPspValue; Node: TPspNode): TPspValue;
var
  Whole: Int64;
  Real: Float64;
begin
  Result := Value;
  if IsNumber(Value) then
    Exit;
  if (Value.Kind = vkString) and PspParseInteger(Value.Text, Whole) then
    Result := PspInteger(Whole)
  else if Value.Kind = vkBoolean then
  begin
    PspLooseToInteger(Value, Whole);
    Result := PspInteger(Whole);
  end
  else if (Value.Kind = vkString) and PspParseFloat(Value.Text, Real) then
    Result := PspFloat(Real)
  else
    Fail(Node, 'qui serve un numero, trovato ' + KindName(Value.Kind) + ' «' + PspValueText(Value) + '»');
  Result.Loose := True;
end;

{ Il valore di un'espressione che dev'essere un numero; un «variante» viene convertito. }
function TPspExecution.NumberOf(Node: TPspNode): TPspValue;
begin
  Result := Evaluate(Node);
  if Result.Loose then
    Result := LooseNumber(Result, Node);
end;

{ Prima di un'operazione fra due valori di cui almeno uno «variante»: li porta a tipi che
  stanno insieme, come fa un Variant. Due testi restano testi per «+» e per i confronti; un
  testo accanto a un numero dev'essere un numero; un booleano accanto a un numero vale -1 o 0. }
procedure TPspExecution.Harmonise(var Left, Right: TPspValue; Node: TPspNode);
var
  KeepsText, KeepsBooleans: Boolean;
begin
  KeepsText := (Node.Operation = opAdd) or (Node.Operation = opEqual) or (Node.Operation = opNotEqual)
    or (Node.Operation = opLess) or (Node.Operation = opLessEqual) or (Node.Operation = opGreater)
    or (Node.Operation = opGreaterEqual);
  KeepsBooleans := (KeepsText and (Node.Operation <> opAdd)) or (Node.Operation = opAnd)
    or (Node.Operation = opOr) or (Node.Operation = opXor);
  if (Left.Kind = vkString) and (Right.Kind = vkString) and KeepsText then
    Exit;
  if (Left.Kind = vkBoolean) and (Right.Kind = vkBoolean) and KeepsBooleans then
    Exit;
  Left := LooseNumber(Left, Node.First);
  Right := LooseNumber(Right, Node.Second);
end;

{ -1, 0 o 1: numeri fra loro, stringhe fra loro (byte per byte), booleani fra loro. }
function TPspExecution.Compare(const Left, Right: TPspValue; Node: TPspNode): Int;
var
  LeftNumber, RightNumber: Float64;
begin
  Result := 0;
  if (Left.Kind = vkInteger) and (Right.Kind = vkInteger) then
  begin
    if Left.IntValue < Right.IntValue then
      Result := -1
    else if Left.IntValue > Right.IntValue then
      Result := 1;
  end
  else if IsNumber(Left) and IsNumber(Right) then
  begin
    LeftNumber := AsFloat(Left);
    RightNumber := AsFloat(Right);
    if LeftNumber < RightNumber then
      Result := -1
    else if LeftNumber > RightNumber then
      Result := 1;
  end
  else if (Left.Kind = vkString) and (Right.Kind = vkString) then
  begin
    if Left.Text < Right.Text then
      Result := -1
    else if Left.Text > Right.Text then
      Result := 1;
  end
  else if (Left.Kind = vkObject) and (Right.Kind = vkObject) then
  begin
    { due oggetti sono uguali se sono lo stesso (o tutti e due nil): ha senso solo con = e <> }
    if (Left.Ref = nil) or (Right.Ref = nil) then
    begin
      if Left.Ref <> Right.Ref then
        Result := 1;
    end
    else if TPspHostObject(Left.Ref).Identity() <> TPspHostObject(Right.Ref).Identity() then
      Result := 1;
  end
  else if ((Left.Kind = vkInstance) or ((Left.Kind = vkObject) and (Left.Ref = nil)))
    and ((Right.Kind = vkInstance) or ((Right.Kind = vkObject) and (Right.Ref = nil))) then
  begin
    { due oggetti della pagina sono uguali se sono lo stesso; con nil si confrontano tutti }
    if Left.Ref <> Right.Ref then
      Result := 1;
  end
  else if (Left.Kind = vkBoolean) and (Right.Kind = vkBoolean) then
  begin
    if Left.IntValue < Right.IntValue then
      Result := -1
    else if Left.IntValue > Right.IntValue then
      Result := 1;
  end
  else
    Fail(Node, 'confronto fra ' + KindName(Left.Kind) + ' e ' + KindName(Right.Kind));
end;

function TPspExecution.EvaluateBinary(Node: TPspNode): TPspValue;
var
  Left, Right: TPspValue;
  BothIntegers, BothBooleans, Variant: Boolean;
  Order: Int;
begin
  Left := Evaluate(Node.First);
  Right := Evaluate(Node.Second);
  Variant := Left.Loose or Right.Loose;
  if Variant then
    Harmonise(Left, Right, Node);
  BothIntegers := (Left.Kind = vkInteger) and (Right.Kind = vkInteger);
  BothBooleans := (Left.Kind = vkBoolean) and (Right.Kind = vkBoolean);
  Result := PspNone();
  case Node.Operation of
    opAdd:
      if BothIntegers then
        Result := PspInteger(Left.IntValue + Right.IntValue)
      else if (Left.Kind = vkString) and (Right.Kind = vkString) then
      begin
        { le lunghezze si sommano a 64 bit: due testi al limite non devono fare il giro }
        if Int64(Length(Left.Text)) + Int64(Length(Right.Text)) > Int64(MaxText) then
          Limit('testo troppo lungo (limite ' + IntToStr(MaxText) + ' byte)');
        Result := PspText(Left.Text + Right.Text);
      end
      else if IsNumber(Left) and IsNumber(Right) then
        Result := PspFloat(AsFloat(Left) + AsFloat(Right))
      else
        Fail(Node, 'non si possono sommare ' + KindName(Left.Kind) + ' e ' + KindName(Right.Kind));
    opSubtract, opMultiply:
      begin
        if not (IsNumber(Left) and IsNumber(Right)) then
          Fail(Node, 'operazione fra ' + KindName(Left.Kind) + ' e ' + KindName(Right.Kind));
        if BothIntegers then
        begin
          if Node.Operation = opSubtract then
            Result := PspInteger(Left.IntValue - Right.IntValue)
          else
            Result := PspInteger(Left.IntValue * Right.IntValue);
        end
        else if Node.Operation = opSubtract then
          Result := PspFloat(AsFloat(Left) - AsFloat(Right))
        else
          Result := PspFloat(AsFloat(Left) * AsFloat(Right));
      end;
    opDivide:
      begin
        if not (IsNumber(Left) and IsNumber(Right)) then
          Fail(Node, 'divisione fra ' + KindName(Left.Kind) + ' e ' + KindName(Right.Kind));
        if AsFloat(Right) = 0.0 then
          Fail(Node, 'divisione per zero');
        { come in Pascal Script: fra due interi «/» è la divisione intera (5 / 2 = 2) }
        if BothIntegers then
          Result := PspInteger(Left.IntValue div Right.IntValue)
        else
          Result := PspFloat(AsFloat(Left) / AsFloat(Right));
      end;
    opIntDivide, opModulo, opShiftLeft, opShiftRight:
      begin
        if not BothIntegers then
          Fail(Node, 'servono due interi, trovati ' + KindName(Left.Kind) + ' e ' + KindName(Right.Kind));
        if Node.Operation = opShiftLeft then
          Result := PspInteger(Left.IntValue shl Right.IntValue)
        else if Node.Operation = opShiftRight then
          Result := PspInteger(Left.IntValue shr Right.IntValue)
        else
        begin
          if Right.IntValue = 0 then
            Fail(Node, 'divisione per zero');
          if Node.Operation = opIntDivide then
            Result := PspInteger(Left.IntValue div Right.IntValue)
          else
            Result := PspInteger(Left.IntValue mod Right.IntValue);
        end;
      end;
    opAnd, opOr, opXor:
      if BothBooleans then
      begin
        if Node.Operation = opAnd then
          Result := PspBoolean((Left.IntValue <> 0) and (Right.IntValue <> 0))
        else if Node.Operation = opOr then
          Result := PspBoolean((Left.IntValue <> 0) or (Right.IntValue <> 0))
        else
          Result := PspBoolean(Left.IntValue <> Right.IntValue);
      end
      else if BothIntegers then
      begin
        if Node.Operation = opAnd then
          Result := PspInteger(Left.IntValue and Right.IntValue)
        else if Node.Operation = opOr then
          Result := PspInteger(Left.IntValue or Right.IntValue)
        else
          Result := PspInteger(Left.IntValue xor Right.IntValue);
      end
      else
        Fail(Node, 'servono due booleani o due interi, trovati ' + KindName(Left.Kind) + ' e '
          + KindName(Right.Kind));
  else
    begin
      Order := Compare(Left, Right, Node);
      case Node.Operation of
        opEqual: Result := PspBoolean(Order = 0);
        opNotEqual: Result := PspBoolean(Order <> 0);
        opLess: Result := PspBoolean(Order < 0);
        opLessEqual: Result := PspBoolean(Order <= 0);
        opGreater: Result := PspBoolean(Order > 0);
      else
        Result := PspBoolean(Order >= 0);
      end;
    end;
  end;
  { il risultato di un'operazione su un «variante» lo è ancora: «Session['n'] + 1» si può
    scrivere, assegnare a un intero o sommare ancora }
  Result.Loose := Variant;
end;

function TPspExecution.EvaluateUnary(Node: TPspNode): TPspValue;
var
  Operand: TPspValue;
  Variant: Boolean;
begin
  Operand := Evaluate(Node.First);
  Variant := Operand.Loose;
  if Variant and ((Node.Operation <> opNot) or (Operand.Kind <> vkBoolean)) then
    Operand := LooseNumber(Operand, Node.First);
  Result := PspNone();
  if Node.Operation = opNot then
  begin
    if Operand.Kind = vkBoolean then
      Result := PspBoolean(Operand.IntValue = 0)
    else if Operand.Kind = vkInteger then
      Result := PspInteger(not Operand.IntValue)
    else
      Fail(Node, '«not» vuole un booleano o un intero, trovato ' + KindName(Operand.Kind));
  end
  else if Operand.Kind = vkInteger then
    Result := PspInteger(-Operand.IntValue)
  else if Operand.Kind = vkFloat then
    Result := PspFloat(-Operand.FloatValue)
  else
    Fail(Node, 'il segno meno vuole un numero, trovato ' + KindName(Operand.Kind));
  Result.Loose := Variant;
end;

function TPspExecution.EvaluateIndex(Node: TPspNode): TPspValue;
var
  Base: TPspValue;
  Position: Int64;
  Elements: TPspArray;
begin
  Base := Evaluate(Node.First);
  Position := IntegerOf(Node.Second);
  Result := PspNone();
  if Base.Kind = vkString then
  begin
    if (Position < 1) or (Position > Length(Base.Text)) then
      Fail(Node, 'posizione ' + IntToStr(Position) + ' fuori dalla stringa (lunga '
        + IntToStr(Length(Base.Text)) + ')');
    Result := PspText(Copy(Base.Text, Int(Position) - 1, 1));
  end
  else if Base.Kind = vkArray then
  begin
    Elements := TPspArray(Base.Ref);
    if (Position < 0) or (Position >= Length(Elements.Items)) then
      Fail(Node, 'indice ' + IntToStr(Position) + ' fuori dall''array (lungo '
        + IntToStr(Length(Elements.Items)) + ')');
    Result := Elements.Items[Int(Position)];
  end
  else
    Fail(Node, 'le parentesi quadre vogliono una stringa o un array, trovato ' + KindName(Base.Kind));
end;

function TPspExecution.RecordOf(Node: TPspNode): TPspRecord;
var
  Holder: TPspValue;
begin
  Holder := Evaluate(Node);
  if Holder.Kind <> vkRecord then
    Fail(Node, 'atteso un record, trovato ' + KindName(Holder.Kind));
  Result := TPspRecord(Holder.Ref);
end;

function TPspExecution.CopyRecord(Source: TPspRecord): TPspValue;
var
  Copied: TPspRecord;
  Index: Int;
begin
  Copied := TPspRecord.Create();
  Copied.RecordType := Source.RecordType;
  SetLength(Copied.Fields, Length(Source.Fields));
  for Index := 0 to Length(Source.Fields) - 1 do
    if Source.Fields[Index].Kind = vkRecord then
      Copied.Fields[Index] := CopyRecord(TPspRecord(Source.Fields[Index].Ref))
    else
      Copied.Fields[Index] := Source.Fields[Index];
  Result := PspNone();
  Result.Kind := vkRecord;
  Result.Ref := Copied;
end;

function TPspExecution.InstanceOf(Node: TPspNode): TPspInstance;
var
  Holder: TPspValue;
begin
  Holder := Evaluate(Node);
  if Holder.Kind <> vkInstance then
    Fail(Node, 'atteso un oggetto, trovato ' + KindName(Holder.Kind));
  if Holder.Ref = nil then
    Fail(Node, 'l''oggetto è nil: va creato con ' + TypeName(Node.ValueType) + '.Create');
  Result := TPspInstance(Holder.Ref);
end;

function TPspExecution.NewInstanceOf(ClassType: TPspType): TPspInstance;
var
  Index: Int;
begin
  if FInstances.Count >= MaxObjects then
    Limit('troppi oggetti creati (limite ' + IntToStr(MaxObjects) + ')');
  Result := TPspInstance.Create();
  Result.InstanceType := ClassType;
  SetLength(Result.Fields, ClassType.FieldTypes.Count);
  for Index := 0 to ClassType.FieldTypes.Count - 1 do
    Result.Fields[Index] := DefaultValue(ClassType.FieldTypes[Index]);
  FInstances.Add(Result);
end;

function TPspExecution.NewInstance(Node: TPspNode): TPspValue;
begin
  Result := PspNone();
  Result.Kind := vkInstance;
  Result.Ref := NewInstanceOf(Node.ValueType);
end;
{ ------------------------------------------------------------------ oggetti conservati }

{ Un oggetto di una classe della pagina diventa un testo (serializzazione) quando lo si dà a
  Session o Application, e torna oggetto (deserializzazione) quando lo si rilegge, anche da
  un'altra pagina: basta che dichiari una classe con lo stesso nome. Si salvano il nome della
  classe e, campo per campo, nome e valore; i metodi no. Forma:
    n            nil, nessun valore        i123;  f1.5;  b0  b1
    s5:testo     (lunghezza in byte)       a2:VV  array di due valori
    r1:4:nomeV   record: nome e valore     o5:tuno1:4:nomeV  oggetto: classe, poi i campi }
function TPspExecution.Pack(const Value: TPspValue; const Where: string; Depth: Int; Node: TPspNode): string;
var
  Index: Int;
  Held: TPspInstance;
  Elements: TPspArray;
  Fields: TPspRecord;
begin
  Result := 'n';
  if Depth > PspMaxStoredDepth then
    Fail(Node, 'non si può conservare ' + Where + ': contiene sé stesso, o troppi oggetti uno dentro l''altro');
  case Value.Kind of
    vkNone: Result := 'n';
    vkInteger: Result := 'i' + IntToStr(Value.IntValue) + ';';
    vkFloat: Result := 'f' + PspFloatText(Value.FloatValue) + ';';
    vkBoolean:
      begin
        if Value.IntValue <> 0 then
          Result := 'b1'
        else
          Result := 'b0';
      end;
    vkString: Result := 's' + IntToStr(Length(Value.Text)) + ':' + Value.Text;
    vkInstance:
      begin
        if Value.Ref <> nil then
        begin
          Held := TPspInstance(Value.Ref);
          Result := 'o' + IntToStr(Length(Held.InstanceType.Title)) + ':' + Held.InstanceType.Title
            + IntToStr(Held.InstanceType.FieldNames.Count) + ':';
          for Index := 0 to Held.InstanceType.FieldNames.Count - 1 do
            Result := Result + IntToStr(Length(Held.InstanceType.FieldNames[Index])) + ':' + Held.InstanceType.FieldNames[Index]
              + Pack(Held.Fields[Index], 'il campo «' + Held.InstanceType.FieldNames[Index] + '» di ' + Held.InstanceType.Title,
                Depth + 1, Node);
        end;
      end;
    vkArray:
      begin
        Elements := TPspArray(Value.Ref);
        Result := 'a' + IntToStr(Length(Elements.Items)) + ':';
        for Index := 0 to Length(Elements.Items) - 1 do
          Result := Result + Pack(Elements.Items[Index], Where, Depth + 1, Node);
      end;
    vkRecord:
      begin
        Fields := TPspRecord(Value.Ref);
        Result := 'r' + IntToStr(Fields.RecordType.FieldNames.Count) + ':';
        for Index := 0 to Fields.RecordType.FieldNames.Count - 1 do
          Result := Result + IntToStr(Length(Fields.RecordType.FieldNames[Index])) + ':' + Fields.RecordType.FieldNames[Index]
            + Pack(Fields.Fields[Index], Where, Depth + 1, Node);
      end;
  else
    if Value.Ref <> nil then
      Fail(Node, 'non si può conservare ' + Where + ': tiene un oggetto del server');
  end;
end;

{ Il testo fino al carattere Terminator, che si salta. }
function TPspExecution.UnpackUntil(const Stored: string; var Position: Int; Terminator: Int; Node: TPspNode): string;
var
  Start: Int;
begin
  Start := Position;
  while (Position < Length(Stored)) and (Stored[Position] <> Terminator) do
    Inc(Position);
  if Position >= Length(Stored) then
    Fail(Node, PspBrokenStored);
  Result := Copy(Stored, Start, Position - Start);
  Inc(Position);
end;

function TPspExecution.UnpackCount(const Stored: string; var Position: Int; Node: TPspNode): Int;
var
  Whole: Int64;
begin
  Whole := -1;
  if not PspParseInteger(UnpackUntil(Stored, Position, 58, Node), Whole) then
    Whole := -1;
  if (Whole < 0) or (Whole > Length(Stored)) then
    Fail(Node, PspBrokenStored);
  Result := Int(Whole);
end;

function TPspExecution.UnpackText(const Stored: string; var Position: Int; Node: TPspNode): string;
var
  Count: Int;
begin
  Count := UnpackCount(Stored, Position, Node);
  if Position + Count > Length(Stored) then
    Fail(Node, PspBrokenStored);
  Result := Copy(Stored, Position, Count);
  Position := Position + Count;
end;

{ Il valore che comincia a Position, col tipo Wanted (nil: quello che c'è). Ciò che non entra
  più nel tipo di oggi (un campo che ha cambiato tipo) si legge e si lascia al valore iniziale. }
function TPspExecution.Unpack(const Stored: string; var Position: Int; Wanted: TPspType; Node: TPspNode): TPspValue;
var
  Tag, Count, Index, Slot, Search: Int;
  Name: string;
  Whole: Int64;
  Real: Float64;
  Found: TPspType;
  Fresh: TPspInstance;
  Elements: TPspArray;
  Blank: TPspRecord;
begin
  Result := DefaultValue(Wanted);
  if Position >= Length(Stored) then
    Fail(Node, PspBrokenStored);
  Tag := Stored[Position];
  Inc(Position);
  case Tag of
    110: Tag := 110;
    105:
      begin
        Whole := 0;
        if not PspParseInteger(UnpackUntil(Stored, Position, 59, Node), Whole) then
          Fail(Node, PspBrokenStored);
        if (Wanted = nil) or (Wanted.Kind = tyInteger) then
          Result := PspInteger(Whole)
        else if Wanted.Kind = tyFloat then
          Result := PspFloat(IntegerToFloat(Whole));
      end;
    102:
      begin
        Real := 0.0;
        if not PspParseFloat(UnpackUntil(Stored, Position, 59, Node), Real) then
          Fail(Node, PspBrokenStored);
        if (Wanted = nil) or (Wanted.Kind = tyFloat) then
          Result := PspFloat(Real);
      end;
    98:
      begin
        if Position >= Length(Stored) then
          Fail(Node, PspBrokenStored);
        if (Wanted = nil) or (Wanted.Kind = tyBoolean) then
          Result := PspBoolean(Stored[Position] = 49);
        Inc(Position);
      end;
    115:
      begin
        Name := UnpackText(Stored, Position, Node);
        if (Wanted = nil) or (Wanted.Kind = tyString) or ((Wanted.Kind = tyChar) and (Length(Name) = 1)) then
          Result := PspText(Name);
      end;
    97:
      begin
        Count := UnpackCount(Stored, Position, Node);
        if (Wanted <> nil) and (Wanted.Kind = tyArray) then
        begin
          Elements := TPspArray.Create();
          Elements.ElementType := Wanted.Element;
          SetLength(Elements.Items, Count);
          for Index := 0 to Count - 1 do
            Elements.Items[Index] := Unpack(Stored, Position, Wanted.Element, Node);
          Result := PspNone();
          Result.Kind := vkArray;
          Result.Ref := Elements;
        end
        else
          for Index := 0 to Count - 1 do
            Unpack(Stored, Position, nil, Node);
      end;
    114:
      begin
        Count := UnpackCount(Stored, Position, Node);
        Blank := nil;
        if (Wanted <> nil) and (Wanted.Kind = tyRecord) then
          Blank := TPspRecord(Result.Ref);
        for Index := 0 to Count - 1 do
        begin
          Name := UnpackText(Stored, Position, Node);
          Slot := -1;
          if Blank <> nil then
            for Search := 0 to Wanted.FieldNames.Count - 1 do
              if Wanted.FieldNames[Search] = Name then
                Slot := Search;
          if Slot >= 0 then
            Blank.Fields[Slot] := Unpack(Stored, Position, Wanted.FieldTypes[Slot], Node)
          else
            Unpack(Stored, Position, nil, Node);
        end;
      end;
    111:
      begin
        Name := UnpackText(Stored, Position, Node);
        Count := UnpackCount(Stored, Position, Node);
        Found := nil;
        for Search := 0 to FCode.Classes.Count - 1 do
          if FCode.Classes[Search].Title = Name then
            Found := FCode.Classes[Search];
        if Found = nil then
          Fail(Node, 'l''oggetto conservato è di una classe che questa pagina non dichiara: ' + Name
            + ' (va dichiarata dove la vedono tutte le pagine che lo usano: before.psp o un file incluso)');
        Fresh := NewInstanceOf(Found);
        for Index := 0 to Count - 1 do
        begin
          Name := UnpackText(Stored, Position, Node);
          Slot := ClassFieldIndex(Found, Name);
          if Slot >= 0 then
            Fresh.Fields[Slot] := Unpack(Stored, Position, Found.FieldTypes[Slot], Node)
          else
            Unpack(Stored, Position, nil, Node);
        end;
        if (Wanted = nil) or ((Wanted.Kind = tyClass) and DescendsFrom(Found, Wanted)) then
        begin
          Result := PspNone();
          Result.Kind := vkInstance;
          Result.Ref := Fresh;
        end;
      end;
  else
    Fail(Node, PspBrokenStored);
  end;
end;


{ Alla fine della pagina: senza i campi, due oggetti che si tenevano a vicenda si rilasciano. }
procedure TPspExecution.ReleaseInstances;
var
  Index: Int;
begin
  for Index := 0 to FInstances.Count - 1 do
    SetLength(FInstances[Index].Fields, 0);
  FInstances.Clear();
end;

{ Una procedura dello script, un metodo (nkCallMethod: l'oggetto è in First, la procedura è
  quella della classe dell'oggetto) o un costruttore (nkNew: l'oggetto nasce qui ed è il
  risultato). Per metodi e costruttori la casella 1 è Self e gli argomenti scalano di uno. }
function TPspExecution.CallRoutine(Node: TPspNode): TPspValue;
var
  Routine: TPspRoutine;
  Fresh, Saved: TPspFrame;
  Index, Offset, SavedRow, SavedCol: Int;
  Receiver: TPspValue;
  Target: TPspInstance;
begin
  Offset := 0;
  Receiver := PspNone();
  if (Node.Kind = nkCallMethod) or (Node.Kind = nkCallInherited) then
  begin
    if (FSignal = sgStop) or (Node.Slot < 0) then
      Exit(DefaultValue(Node.ValueType));
    Target := InstanceOf(Node.First);
    { un metodo si prende dalla classe dell'oggetto, non da quella della variabile: così vale
      quello ridefinito; «inherited» invece dice già quale procedura vuole }
    if (Node.Kind = nkCallMethod) and Node.ByName then
    begin
      { attraverso un'interfaccia: il metodo è quello con quel nome nella classe dell'oggetto }
      Index := ClassMethodIndex(Target.InstanceType, Node.Name);
      if Index < 0 then
        Fail(Node, Target.InstanceType.Title + ' non ha il metodo «' + Node.Name + '»');
      Routine := FCode.Routines[Target.InstanceType.MethodRoutines[Index]];
    end
    else if Node.Kind = nkCallMethod then
      Routine := FCode.Routines[Target.InstanceType.MethodRoutines[Node.Slot]]
    else
      Routine := FCode.Routines[Node.Slot];
    Receiver.Kind := vkInstance;
    Receiver.Ref := Target;
    Offset := 1;
  end
  else if Node.Kind = nkNew then
  begin
    if FSignal = sgStop then
      Exit(DefaultValue(Node.ValueType));
    Receiver := NewInstance(Node);
    if Node.Slot < 0 then
      Exit(Receiver);
    Routine := FCode.Routines[Node.Slot];
    Offset := 1;
  end
  else
    Routine := FCode.Routines[Node.Slot];
  if FSignal = sgStop then
    Exit(DefaultValue(Routine.SlotTypes[0]));
  if Routine.Body = nil then
    Fail(Node, 'metodo «abstract» mai ridefinito: ' + Routine.Name);
  if FCallDepth >= MaxCallDepth then
    Limit('troppe chiamate una dentro l''altra (limite ' + IntToStr(MaxCallDepth) + ')');
  Fresh := TPspFrame.Create();
  SetLength(Fresh.Slots, Routine.SlotTypes.Count);
  for Index := 0 to Routine.SlotTypes.Count - 1 do
    Fresh.Slots[Index] := DefaultValue(Routine.SlotTypes[Index]);
  if Offset = 1 then
    Fresh.Slots[1] := Receiver;
  for Index := Offset to Routine.ParamCount - 1 do
    Fresh.Slots[Index + 1] := Coerce(Evaluate(Node.Items[Index - Offset]), Routine.SlotTypes[Index + 1],
      Node.Items[Index - Offset]);
  Saved := FFrame;
  SavedRow := FRow;
  SavedCol := FCol;
  FFrame := Fresh;
  Inc(FCallDepth);
  Execute(Routine.Body);
  if FSignal = sgExit then
    FSignal := sgNone;
  FFrame := Saved;
  FRow := SavedRow;
  FCol := SavedCol;
  Dec(FCallDepth);
  for Index := Offset to Routine.ParamCount - 1 do
    if Routine.ByReference[Index] then
      Store(Node.Items[Index - Offset], Fresh.Slots[Index + 1]);
  if Node.Kind = nkNew then
    Result := Receiver
  else
    Result := Fresh.Slots[0];
end;

function TrimBlanks(const Text: string): string;
var
  First, Last: Int;
begin
  First := 0;
  Last := Length(Text) - 1;
  while (First <= Last) and (Text[First] <= 32) do
    Inc(First);
  while (Last >= First) and (Text[Last] <= 32) do
    Dec(Last);
  Result := Copy(Text, First, Last - First + 1);
end;

function TPspExecution.CallBuiltin(Node: TPspNode): TPspValue;
var
  Builtin: TPspBuiltin;
  Value, Second: TPspValue;
  Number, Amount: Int64;
  RealNumber: Float64;
  Text, Wanted: string;
  Elements: TPspArray;
  Before, Index: Int;
begin
  Builtin := TPspBuiltin(Node.Slot);
  Result := PspNone();
  case Builtin of
    bfWrite:
      begin
        Value := Evaluate(Node.Items[0]);
        if not (IsNumber(Value) or (Value.Kind = vkString) or (Value.Kind = vkBoolean)) then
          Fail(Node, 'Write non sa scrivere: ' + KindName(Value.Kind));
        Emit(PspValueText(Value));
      end;
    bfIntToStr: Result := PspText(IntToStr(IntegerOf(Node.Items[0])));
    bfStrToInt:
      begin
        Text := TextOf(Node.Items[0]);
        if not PspParseInteger(Text, Number) then
          Fail(Node, '«' + Text + '» non è un numero intero');
        Result := PspInteger(Number);
      end;
    bfStrToIntDef:
      begin
        Text := TextOf(Node.Items[0]);
        Amount := IntegerOf(Node.Items[1]);
        if PspParseInteger(Text, Number) then
          Result := PspInteger(Number)
        else
          Result := PspInteger(Amount);
      end;
    bfFloatToStr:
      begin
        Value := NumberOf(Node.Items[0]);
        if not IsNumber(Value) then
          Fail(Node, 'FloatToStr vuole un numero, trovato ' + KindName(Value.Kind));
        Result := PspText(PspFloatText(AsFloat(Value)));
      end;
    bfStrToFloat:
      begin
        Text := TextOf(Node.Items[0]);
        if not PspParseFloat(Text, RealNumber) then
          Fail(Node, '«' + Text + '» non è un numero');
        Result := PspFloat(RealNumber);
      end;
    bfLength:
      begin
        Value := Evaluate(Node.Items[0]);
        if Value.Loose and (IsNumber(Value) or (Value.Kind = vkBoolean)) then
          Value := PspText(PspValueText(Value));
        if Value.Kind = vkString then
          Result := PspInteger(Length(Value.Text))
        else if Value.Kind = vkArray then
          Result := PspInteger(Length(TPspArray(Value.Ref).Items))
        else
          Fail(Node, 'Length vuole una stringa o un array, trovato ' + KindName(Value.Kind));
      end;
    bfCopy:
      begin
        Text := TextOf(Node.Items[0]);
        Number := IntegerOf(Node.Items[1]);
        Amount := IntegerOf(Node.Items[2]);
        if Number < 1 then
          Number := 1;
        if (Amount <= 0) or (Number > Length(Text)) then
          Result := PspText('')
        else
        begin
          if Amount > Length(Text) then
            Amount := Length(Text);
          Result := PspText(Copy(Text, Int(Number) - 1, Int(Amount)));
        end;
      end;
    bfPos:
      begin
        Wanted := TextOf(Node.Items[0]);
        Text := TextOf(Node.Items[1]);
        if Wanted = '' then
          Result := PspInteger(0)
        else
          Result := PspInteger(Pos(Wanted, Text) + 1);
      end;
    bfTrim: Result := PspText(TrimBlanks(TextOf(Node.Items[0])));
    bfUpperCase: Result := PspText(UpperCase(TextOf(Node.Items[0])));
    bfLowerCase: Result := PspText(LowerCase(TextOf(Node.Items[0])));
    bfInc, bfDec:
      begin
        Number := IntegerOf(Node.Items[0]);
        Amount := 1;
        if Node.Items.Count > 1 then
          Amount := IntegerOf(Node.Items[1]);
        if Builtin = bfInc then
          Store(Node.Items[0], PspInteger(Number + Amount))
        else
          Store(Node.Items[0], PspInteger(Number - Amount));
      end;
    bfChr:
      begin
        Number := IntegerOf(Node.Items[0]);
        if (Number < 0) or (Number > 255) then
          Fail(Node, 'Chr vuole un numero fra 0 e 255');
        Result := PspText(Chr(Int(Number)));
      end;
    bfOrd:
      begin
        Value := Evaluate(Node.Items[0]);
        if (Value.Kind = vkString) and (Length(Value.Text) = 1) then
          Result := PspInteger(Value.Text[0])
        else if (Value.Kind = vkInteger) or (Value.Kind = vkBoolean) then
          Result := PspInteger(Value.IntValue)
        else
          Fail(Node, 'Ord vuole un carattere');
      end;
    bfAbs:
      begin
        Value := NumberOf(Node.Items[0]);
        if Value.Kind = vkInteger then
          Result := PspInteger(Abs(Value.IntValue))
        else if Value.Kind = vkFloat then
          Result := PspFloat(Abs(Value.FloatValue))
        else
          Fail(Node, 'Abs vuole un numero, trovato ' + KindName(Value.Kind));
      end;
    bfRound, bfTrunc:
      begin
        Value := NumberOf(Node.Items[0]);
        if not IsNumber(Value) then
          Fail(Node, 'atteso un numero, trovato ' + KindName(Value.Kind));
        if Value.Kind = vkInteger then
          Result := PspInteger(Value.IntValue)
        else if Builtin = bfRound then
          Result := PspInteger(Round(Value.FloatValue))
        else
          Result := PspInteger(Trunc(Value.FloatValue));
      end;
    bfSetLength:
      begin
        Value := Evaluate(Node.Items[0]);
        Amount := IntegerOf(Node.Items[1]);
        if (Amount < 0) or (Amount > MaxOutput) then
          Fail(Node, 'SetLength: lunghezza non valida: ' + IntToStr(Amount));
        if Value.Kind = vkString then
        begin
          if Amount <= Length(Value.Text) then
            Store(Node.Items[0], PspText(Copy(Value.Text, 0, Int(Amount))))
          else
            Store(Node.Items[0], PspText(Value.Text + DupeString(Chr(0), Int(Amount) - Length(Value.Text))));
        end
        else if Value.Kind = vkArray then
        begin
          Elements := TPspArray(Value.Ref);
          Before := Length(Elements.Items);
          SetLength(Elements.Items, Int(Amount));
          for Index := Before to Int(Amount) - 1 do
            Elements.Items[Index] := DefaultValue(Elements.ElementType);
        end
        else
          Fail(Node, 'SetLength vuole una stringa o un array, trovato ' + KindName(Value.Kind));
      end;
    bfDelete:
      begin
        { Delete(Testo, Da, Quanti): Da conta da 1; fuori dal testo non fa nulla }
        Text := TextOf(Node.Items[0]);
        Number := IntegerOf(Node.Items[1]);
        Amount := IntegerOf(Node.Items[2]);
        if (Number >= 1) and (Number <= Length(Text)) and (Amount > 0) then
        begin
          if Amount > Length(Text) - Number + 1 then
            Amount := Length(Text) - Number + 1;
          Store(Node.Items[0], PspText(Copy(Text, 0, Int(Number) - 1)
            + Copy(Text, Int(Number + Amount) - 1, Length(Text) - Int(Number + Amount) + 1)));
        end;
      end;
    bfInsert:
      begin
        { Insert(Pezzo, Testo, Da): prima dell'inizio va in testa, oltre la fine va in coda }
        Wanted := TextOf(Node.Items[0]);
        Text := TextOf(Node.Items[1]);
        Number := IntegerOf(Node.Items[2]);
        if Number < 1 then
          Number := 1;
        if Number > Length(Text) + 1 then
          Number := Length(Text) + 1;
        if Length(Text) + Length(Wanted) > MaxOutput then
          Fail(Node, 'Insert: testo troppo lungo');
        Store(Node.Items[1], PspText(Copy(Text, 0, Int(Number) - 1) + Wanted
          + Copy(Text, Int(Number) - 1, Length(Text) - Int(Number) + 1)));
      end;
    bfHigh, bfLow:
      begin
        Second := Evaluate(Node.Items[0]);
        if Second.Kind <> vkArray then
          Fail(Node, 'atteso un array, trovato ' + KindName(Second.Kind));
        if Builtin = bfHigh then
          Result := PspInteger(Length(TPspArray(Second.Ref).Items) - 1)
        else
          Result := PspInteger(0);
      end;
  end;
end;

function TPspExecution.CallHost(Node: TPspNode; Assigned: Boolean; const NewValue: TPspValue): TPspValue;
var
  Target: TPspHostObject;
  Holder: TPspValue;
  Args: TList<TPspValue>;
  Index, Position: Int;
  Problem, MemberName: string;
  Wrapped: TPspValue;
  HeldRecord: TPspRecord;
begin
  Target := nil;
  MemberName := Node.Name;
  Args := TList<TPspValue>.Create();
  if Node.Kind = nkHostFunction then
    Target := FHost.Functions
  else if Node.First <> nil then
  begin
    Holder := Evaluate(Node.First);
    if Holder.Kind = vkRecord then
    begin
      { un record dell'ospite (una data): il membro è un campo, cercato per nome perché il tipo qui
        si conosce solo eseguendo, oppure una funzione dell'ospite che riceve il record per primo }
      HeldRecord := TPspRecord(Holder.Ref);
      if Assigned then
        Fail(Node, 'il membro «' + Node.Name + '» si assegna solo al campo di una variabile');
      if Node.Items.Count = 0 then
        for Index := 0 to HeldRecord.RecordType.FieldNames.Count - 1 do
          if HeldRecord.RecordType.FieldNames[Index] = Node.Name then
            Exit(HeldRecord.Fields[Index]);
      MemberName := HeldRecord.RecordType.Title + '.' + Node.Name;
      if (HeldRecord.RecordType.Title = '') or (FHost.Functions = nil) or not FHost.Functions.HasMember(MemberName) then
        Fail(Node, 'il record non ha il membro «' + Node.Name + '»');
      Target := FHost.Functions;
      Args.Add(Holder);
    end
    else
    begin
      if (Holder.Kind <> vkObject) or (Holder.Ref = nil) then
        Fail(Node, 'il punto vuole un oggetto, trovato ' + KindName(Holder.Kind));
      Target := TPspHostObject(Holder.Ref);
    end;
  end
  else
    Target := FHostObjects[Node.Slot];
  if Target = nil then
    Fail(Node, 'oggetto non disponibile');
  for Index := 0 to Node.Items.Count - 1 do
    Args.Add(Evaluate(Node.Items[Index]));
  if Assigned then
    Args.Add(NewValue);
  { l'ospite non conosce le classi della pagina: Session, Application e gli oggetti del sito
    tengono numeri, testi e oggetti loro }
  for Index := 0 to Args.Count - 1 do
    if Args[Index].Kind = vkInstance then
    begin
      if not Target.AcceptsPageObjects() then
        Fail(Node, 'un oggetto di una classe della pagina non si può dare a un oggetto del server');
      { chi li conserva (Session, Application) lo riceve serializzato }
      Wrapped := PspNone();
      Wrapped.Kind := vkSnapshot;
      Wrapped.Text := Pack(Args[Index], 'l''oggetto', 0, Node);
      Args[Index] := Wrapped;
    end;
  Problem := '';
  Result := PspNone();
  try
    Result := Target.Invoke(MemberName, Args, Assigned);
  except
    on E: EPspScriptError do
      raise;
    on E: Exception do
      Problem := E.Message;
  end;
  if Problem <> '' then
    Fail(Node, Problem);
  if Result.Kind = vkSnapshot then
  begin
    { un oggetto conservato torna oggetto, della classe che questa pagina dichiara con quel nome }
    Wrapped := Result;
    Position := 0;
    Result := Unpack(Wrapped.Text, Position, nil, Node);
    if Result.Kind <> vkInstance then
    begin
      Result := PspNone();
      Result.Kind := vkInstance;
    end;
  end;
end;

procedure TPspExecution.Store(Target: TPspNode; const Value: TPspValue);
var
  Given, Setter: TPspNode;
  Base: TPspValue;
  Position: Int64;
  Elements: TPspArray;
begin
  case Target.Kind of
    nkGlobal: FGlobals[Target.Slot] := Coerce(Value, Target.ValueType, Target);
    nkLocal: FFrame.Slots[Target.Slot] := Coerce(Value, Target.ValueType, Target);
    nkIndex:
      begin
        Base := Evaluate(Target.First);
        Position := IntegerOf(Target.Second);
        if Base.Kind = vkArray then
        begin
          Elements := TPspArray(Base.Ref);
          if (Position < 0) or (Position >= Length(Elements.Items)) then
            Fail(Target, 'indice ' + IntToStr(Position) + ' fuori dall''array (lungo '
              + IntToStr(Length(Elements.Items)) + ')');
          Elements.Items[Int(Position)] := Coerce(Value, Elements.ElementType, Target);
        end
        else if Base.Kind = vkString then
        begin
          if (Position < 1) or (Position > Length(Base.Text)) then
            Fail(Target, 'posizione ' + IntToStr(Position) + ' fuori dalla stringa (lunga '
              + IntToStr(Length(Base.Text)) + ')');
          if (Value.Kind <> vkString) or (Length(Value.Text) <> 1) then
            Fail(Target, 'in una posizione di una stringa va un carattere');
          Store(Target.First, PspText(Copy(Base.Text, 0, Int(Position) - 1) + Value.Text
            + Copy(Base.Text, Int(Position), Length(Base.Text) - Int(Position))));
        end
        else
          Fail(Target, 'le parentesi quadre vogliono una stringa o un array, trovato ' + KindName(Base.Kind));
      end;
    nkField: RecordOf(Target.First).Fields[Target.Slot] := Coerce(Value, Target.ValueType, Target);
    nkMember: InstanceOf(Target.First).Fields[Target.Slot] := Coerce(Value, Target.ValueType, Target);
    nkProperty:
      if Target.Third = nil then
        Fail(Target, 'la proprietà ' + Target.Name + ' non si scrive')
      else if Target.Third.Kind = nkMember then
        Store(Target.Third, Value)
      else
      begin
        { il metodo che scrive riceve il valore come unico argomento. L'albero è di tutte le
          richieste insieme e non si tocca: la chiamata si costruisce qui }
        Given := TPspNode.Create();
        Given.Kind := nkConst;
        Given.Row := Target.Row;
        Given.Col := Target.Col;
        Given.Value := Value;
        Given.Slot := -1;
        Given.Items := nil;
        Setter := TPspNode.Create();
        Setter.Kind := nkCallMethod;
        Setter.Row := Target.Row;
        Setter.Col := Target.Col;
        Setter.First := Target.Third.First;
        Setter.Slot := Target.Third.Slot;
        Setter.Name := Target.Name;
        Setter.Value := PspNone();
        Setter.ValueType := nil;
        Setter.Items := TList<TPspNode>.Create();
        Setter.Items.Add(Given);
        CallRoutine(Setter);
      end;
    nkHostCall: CallHost(Target, True, Value);
  else
    Fail(Target, 'qui non si può assegnare un valore');
  end;
end;

function TPspExecution.Evaluate(Node: TPspNode): TPspValue;
begin
  Inc(FNesting);
  if FNesting > MaxNesting then
    Limit('espressione o chiamate troppo annidate');
  Result := EvaluateNode(Node);
  Dec(FNesting);
end;

function TPspExecution.EvaluateNode(Node: TPspNode): TPspValue;
begin
  case Node.Kind of
    nkConst: Result := Node.Value;
    nkGlobal: Result := FGlobals[Node.Slot];
    nkLocal: Result := FFrame.Slots[Node.Slot];
    nkIndex: Result := EvaluateIndex(Node);
    nkField: Result := RecordOf(Node.First).Fields[Node.Slot];
    nkUnary: Result := EvaluateUnary(Node);
    nkBinary: Result := EvaluateBinary(Node);
    nkMember: Result := InstanceOf(Node.First).Fields[Node.Slot];
    nkProperty:
      begin
        if Node.Second = nil then
          Fail(Node, 'la proprietà ' + Node.Name + ' non si legge');
        Result := Evaluate(Node.Second);
      end;
    nkCallRoutine, nkCallMethod, nkNew, nkCallInherited: Result := CallRoutine(Node);
    nkIs:
      begin
        Result := Evaluate(Node.First);
        if (Result.Kind <> vkInstance) and not ((Result.Kind = vkObject) and (Result.Ref = nil)) then
          Fail(Node, '«is» vuole un oggetto di una classe della pagina, trovato ' + KindName(Result.Kind));
        Result := PspBoolean((Result.Kind = vkInstance) and (Result.Ref <> nil)
          and DescendsFrom(TPspInstance(Result.Ref).InstanceType, Node.ValueType));
      end;
    nkCallBuiltin: Result := CallBuiltin(Node);
    nkHostCall, nkHostFunction: Result := CallHost(Node, False, PspNone());
    nkHostObject: Result := PspObject(FHostObjects[Node.Slot]);
  else
    begin
      Fail(Node, 'qui serve un valore');
      Result := PspNone();
    end;
  end;
end;

{ Dopo il corpo di un ciclo: vero se il ciclo deve finire. }
function TPspExecution.LoopEnds: Boolean;
begin
  Result := False;
  if FSignal = sgBreak then
  begin
    FSignal := sgNone;
    Result := True;
  end
  else if FSignal = sgContinue then
    FSignal := sgNone
  else if FSignal <> sgNone then
    Result := True;
end;

procedure TPspExecution.ExecuteFor(Node: TPspNode);
var
  Current, Last: Int64;
begin
  Current := IntegerOf(Node.Second);
  Last := IntegerOf(Node.Third);
  while (Node.Descending and (Current >= Last)) or (not Node.Descending and (Current <= Last)) do
  begin
    Tick(Node);
    Store(Node.First, PspInteger(Current));
    Execute(Node.Fourth);
    if LoopEnds() then
      Break;
    if Node.Descending then
      Dec(Current)
    else
      Inc(Current);
  end;
end;

{ Il selettore di un «case», se è un «variante» scritto come testo, davanti a un'etichetta
  numerica: il testo letto come numero. Altrimenti l'etichetta così com'è. }
function LikeSelector(var Selector: TPspValue; const Mark: TPspValue): TPspValue;
var
  Whole: Int64;
begin
  Result := Mark;
  if Selector.Loose and (Selector.Kind = vkString) and (Mark.Kind = vkInteger)
    and PspParseInteger(Selector.Text, Whole) then
    Selector := PspInteger(Whole);
end;

procedure TPspExecution.ExecuteCase(Node: TPspNode);
var
  Selector: TPspValue;
  Arm, Mark: TPspNode;
  ArmIndex, MarkIndex: Int;
  Matches: Boolean;
begin
  Selector := Evaluate(Node.First);
  { un selettore «variante» si confronta come ciò che è: un testo che è un numero, con i numeri }
  if Selector.Loose and (Selector.Kind = vkBoolean) then
    Selector := LooseNumber(Selector, Node.First);
  for ArmIndex := 0 to Node.Items.Count - 1 do
  begin
    Arm := Node.Items[ArmIndex];
    for MarkIndex := 0 to Arm.Items.Count - 1 do
    begin
      Mark := Arm.Items[MarkIndex];
      if Mark.Kind = nkRange then
        Matches := (Compare(Selector, LikeSelector(Selector, Evaluate(Mark.First)), Mark) >= 0)
          and (Compare(Selector, LikeSelector(Selector, Evaluate(Mark.Second)), Mark) <= 0)
      else
        Matches := Compare(Selector, LikeSelector(Selector, Evaluate(Mark)), Mark) = 0;
      if Matches then
      begin
        Execute(Arm.First);
        Exit;
      end;
    end;
  end;
  Execute(Node.Second);
end;

{ «except» prende gli errori dello script e dell'ospite, non il superamento di un limite. }
procedure TPspExecution.ExecuteTryExcept(Node: TPspNode);
var
  SavedFrame: TPspFrame;
  SavedDepth, SavedNesting: Int;
  Caught: Boolean;
begin
  SavedFrame := FFrame;
  SavedDepth := FCallDepth;
  SavedNesting := FNesting;
  Caught := False;
  try
    Execute(Node.First);
  except
    on E: EPspScriptError do
    begin
      if E.Kind <> sekRuntime then
        raise;
      Caught := True;
    end;
  end;
  if Caught then
  begin
    FFrame := SavedFrame;
    FCallDepth := SavedDepth;
    FNesting := SavedNesting;
    FSignal := sgNone;
    Execute(Node.Second);
  end;
end;

procedure TPspExecution.Execute(Node: TPspNode);
begin
  if (Node = nil) or (FSignal <> sgNone) then
    Exit;
  Inc(FNesting);
  if FNesting > MaxNesting then
    Limit('istruzioni o chiamate troppo annidate');
  Tick(Node);
  ExecuteNode(Node);
  Dec(FNesting);
end;

procedure TPspExecution.ExecuteNode(Node: TPspNode);
var
  Index: Int;
  Pending: TPspSignal;
  SavedFrame: TPspFrame;
  SavedDepth, SavedNesting: Int;
begin
  case Node.Kind of
    nkBlock:
      for Index := 0 to Node.Items.Count - 1 do
      begin
        Execute(Node.Items[Index]);
        if FSignal <> sgNone then
          Break;
      end;
    nkAssign: Store(Node.First, Evaluate(Node.Second));
    nkCallStatement: Evaluate(Node.First);
    nkIf:
      if Truth(Node.First) then
        Execute(Node.Second)
      else
        Execute(Node.Third);
    nkWhile:
      while Truth(Node.First) do
      begin
        Tick(Node);
        Execute(Node.Second);
        if LoopEnds() then
          Break;
      end;
    nkRepeat:
      while True do
      begin
        Tick(Node);
        Execute(Node.First);
        if LoopEnds() then
          Break;
        if Truth(Node.Second) then
          Break;
      end;
    nkFor: ExecuteFor(Node);
    nkCase: ExecuteCase(Node);
    nkTryExcept: ExecuteTryExcept(Node);
    nkTryFinally:
      begin
        SavedFrame := FFrame;
        SavedDepth := FCallDepth;
        SavedNesting := FNesting;
        try
          Execute(Node.First);
        finally
          FFrame := SavedFrame;
          FCallDepth := SavedDepth;
          FNesting := SavedNesting;
          Pending := FSignal;
          if Pending <> sgStop then
          begin
            FSignal := sgNone;
            Execute(Node.Second);
            if FSignal = sgNone then
              FSignal := Pending;
          end;
        end;
      end;
    nkExit: FSignal := sgExit;
    nkBreak: FSignal := sgBreak;
    nkContinue: FSignal := sgContinue;
  end;
end;

procedure TPspExecution.Run;
var
  Index: Int;
  Found: TPspHostObject;
begin
  SetLength(FGlobals, FCode.GlobalTypes.Count);
  for Index := 0 to FCode.GlobalTypes.Count - 1 do
    FGlobals[Index] := DefaultValue(FCode.GlobalTypes[Index]);
  FHostObjects.Clear();
  for Index := 0 to FCode.HostNames.Count - 1 do
  begin
    Found := FHost.Find(FCode.HostNames[Index]);
    if Found = nil then
      raise EPspScriptError.CreateAt(sekRuntime, 0, 0, 'oggetto non disponibile: ' + FCode.HostNames[Index]);
    FHostObjects.Add(Found);
  end;
  try
    Execute(FCode.Initialisers);
    Execute(FCode.Main);
  finally
    ReleaseInstances();
  end;
  if FSignal = sgExit then
    FSignal := sgNone;
end;

end.
