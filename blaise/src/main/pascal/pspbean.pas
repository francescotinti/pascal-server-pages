{ Oggetti del sito nelle pagine, per la versione Blaise: classi scritte in Blaise dentro il
  programma server, che le pagine usano come variabili già pronte (doc/OGGETTI.md).

  Nella versione per Free Pascal il server ricava metodi e proprietà di una classe dalle sue
  informazioni di tipo. Blaise conserva solo nome e indirizzo dei metodi published, senza
  parametri né proprietà: qui il collegamento lo scrive un generatore (pspbeangen.pas, programma
  tools/pspbeans.pas) leggendo la sezione published delle classi, e lo consegna a questa unità
  come una TPspBeanClass per classe. Chi scrive il sito registra per nome:

      PspBeans.AddClass('TRiga');
      PspBeans.Add('Carrello', 'TCarrello');
      PspBeans.AddShared('Listino', 'TListino', IlListino);

  Niente variabili per fibra in Blaise: un oggetto condiviso (AddShared) non vede la pagina che
  lo chiama (GetSession, Form e gli altri lì sollevano un'eccezione), uno «per pagina» sì. }
unit pspbean;

interface

uses
  SysUtils, StrUtils, Generics.Collections, pspscript, pspdb;

type
  { Ciò che un oggetto vede della pagina che lo sta chiamando. Lo realizza il motore. }
  TPspBeanContext = class
  public
    function GetSession(const Name: string): TPspValue; virtual; abstract;
    procedure SetSession(const Name: string; const Value: TPspValue); virtual; abstract;
    function GetApplication(const Name: string): TPspValue; virtual; abstract;
    procedure SetApplication(const Name: string; const Value: TPspValue); virtual; abstract;
    function QueryString(const Name: string): string; virtual; abstract;
    function Form(const Name: string): string; virtual; abstract;
    function Cookie(const Name: string): string; virtual; abstract;
    function ServerVariable(const Name: string): string; virtual; abstract;
    { Una sessione dati a parte da quella della pagina, comune agli oggetti della stessa esecuzione. }
    function Db: TPspDbSession; virtual; abstract;
  end;

  { La classe da cui derivano gli oggetti del sito. I metodi qui sotto sono ciò che l'oggetto può
    chiedere alla pagina dentro un suo metodo chiamato da lei. }
  TPspBean = class
  private
    [Unretained] FContext: TPspBeanContext;
    function NeedContext: TPspBeanContext;
  protected
    function GetSession(const Name: string): TPspValue;
    { il valore di sessione come testo ('' se non c'è) }
    function SessionText(const Name: string): string;
    procedure SetSession(const Name: string; const Value: TPspValue);
    function GetApplication(const Name: string): TPspValue;
    procedure SetApplication(const Name: string; const Value: TPspValue);
    function QueryString(const Name: string): string;
    function Form(const Name: string): string;
    function Cookie(const Name: string): string;
    function ServerVariable(const Name: string): string;
    function Db: TPspDbSession;
  public
    constructor Create; virtual;
    { Per il motore e per il codice generato: la pagina di chi chiama; nil fuori da una pagina. }
    property Context: TPspBeanContext read FContext write FContext;
  end;

  { Ciò che la pagina tiene in mano: l'oggetto del sito con il collegamento ai suoi membri. Una
    sottoclasse per classe, scritta dal generatore. }
  TPspBeanObject = class(TPspHostObject)
  public
    Bean: TPspBean;
    { il nome della classe Pascal, per i messaggi e per i tipi delle variabili delle pagine }
    TypeName: string;
    { due variabili delle pagine sono uguali se tengono lo stesso oggetto del sito }
    function Identity: TObject; override;
  end;

  { Una classe di oggetti del sito, come la descrive il generatore. }
  TPspBeanClass = class
  public
    function TypeName: string; virtual; abstract;
    { un oggetto nuovo, col costruttore senza parametri }
    function NewBean: TPspBean; virtual; abstract;
    function Wrap(Bean: TPspBean): TPspBeanObject; virtual; abstract;
    { le dichiarazioni che le pagine vedono, una per riga }
    function Declarations: string; virtual; abstract;
  end;

  TPspBeanVariable = class
  public
    Name: string;
    BeanClass: TPspBeanClass;
    { nil per un oggetto «per pagina» }
    Shared: TPspBean;
  end;

  TPspBeanRegistry = class
  private
    FClasses: TList<TPspBeanClass>;
    FTypeNames: TList<String>;
    FVariables: TList<TPspBeanVariable>;
    FSealed: Boolean;
    procedure CheckOpen(const What: string);
    procedure CheckVariableName(const Name, What: string);
  public
    constructor Create;
    { La chiama l'unità generata, per ogni classe. }
    procedure Provide(BeanClass: TPspBeanClass);
    function FindClass(const TypeName: string): TPspBeanClass;
    { Una classe che le pagine incontrano solo come risultato di un metodo. }
    procedure AddClass(const TypeName: string);
    { Una variabile delle pagine: un oggetto nuovo a ogni esecuzione di pagina. }
    procedure Add(const Name, TypeName: string);
    { Una variabile delle pagine: lo stesso oggetto per tutto il server. }
    procedure AddShared(const Name, TypeName: string; Instance: TPspBean);
    { Dopo: nessun'altra registrazione (la chiama il server quando parte). }
    procedure Seal;
    function TypeNameCount: Int;
    function TypeNameAt(Index: Int): string;
    function VariableCount: Int;
    function VariableAt(Index: Int): TPspBeanVariable;
    { Le dichiarazioni di una classe: utile per controllare e per documentare. }
    function Declarations(const TypeName: string): string;
  end;

{ Il registro degli oggetti del sito, unico per il programma. }
function PspBeans: TPspBeanRegistry;

{ ---- per il codice generato: argomenti e risultati dei membri ---- }

procedure PspBeanNeedCount(Args: TList<TPspValue>; Count: Int; const What: string);
function PspBeanText(Args: TList<TPspValue>; Index: Int; const What: string): string;
function PspBeanInteger(Args: TList<TPspValue>; Index: Int; const What: string): Int64;
function PspBeanFloat(Args: TList<TPspValue>; Index: Int; const What: string): Float64;
function PspBeanBoolean(Args: TList<TPspValue>; Index: Int; const What: string): Boolean;
{ Un oggetto di una classe registrata passato da una pagina; nil se la pagina passa nil. }
function PspBeanInstance(Args: TList<TPspValue>; Index: Int; const TypeName, What: string): TPspBean;
{ L'oggetto restituito da un metodo, pronto per la pagina; nil resta nil. Prende la pagina di chi
  lo ha restituito. }
function PspBeanResult(Owner, Returned: TPspBean; const TypeName: string): TPspValue;
procedure PspBeanReadOnly(IsAssignment: Boolean; const What: string);
procedure PspBeanNoMember(const TypeName, Member: string);

implementation

var
  GBeans: TPspBeanRegistry;

function PspBeans: TPspBeanRegistry;
begin
  if GBeans = nil then
    GBeans := TPspBeanRegistry.Create();
  Result := GBeans;
end;

{ ---------- TPspBean ---------- }

constructor TPspBean.Create;
begin
end;

function TPspBean.NeedContext: TPspBeanContext;
begin
  if FContext = nil then
    raise Exception.Create('questo oggetto non sta rispondendo a una pagina: sessione, modulo e dati non sono disponibili');
  Result := FContext;
end;

function TPspBean.GetSession(const Name: string): TPspValue;
begin
  Result := NeedContext().GetSession(Name);
end;

function TPspBean.SessionText(const Name: string): string;
var
  Value: TPspValue;
begin
  Value := NeedContext().GetSession(Name);
  if Value.Kind = vkNone then
    Result := ''
  else
    Result := PspValueText(Value);
end;

procedure TPspBean.SetSession(const Name: string; const Value: TPspValue);
begin
  NeedContext().SetSession(Name, Value);
end;

function TPspBean.GetApplication(const Name: string): TPspValue;
begin
  Result := NeedContext().GetApplication(Name);
end;

procedure TPspBean.SetApplication(const Name: string; const Value: TPspValue);
begin
  NeedContext().SetApplication(Name, Value);
end;

function TPspBean.QueryString(const Name: string): string;
begin
  Result := NeedContext().QueryString(Name);
end;

function TPspBean.Form(const Name: string): string;
begin
  Result := NeedContext().Form(Name);
end;

function TPspBean.Cookie(const Name: string): string;
begin
  Result := NeedContext().Cookie(Name);
end;

function TPspBean.ServerVariable(const Name: string): string;
begin
  Result := NeedContext().ServerVariable(Name);
end;

function TPspBean.Db: TPspDbSession;
begin
  Result := NeedContext().Db();
end;

function TPspBeanObject.Identity: TObject;
begin
  Result := Bean;
end;

{ ---------- TPspBeanRegistry ---------- }

const
  { i nomi che le pagine hanno già }
  TakenNames = ' request response server session application db ';

constructor TPspBeanRegistry.Create;
begin
  FClasses := TList<TPspBeanClass>.Create();
  FTypeNames := TList<String>.Create();
  FVariables := TList<TPspBeanVariable>.Create();
  FSealed := False;
end;

procedure TPspBeanRegistry.CheckOpen(const What: string);
begin
  if FSealed then
    raise Exception.Create(What + ': gli oggetti si registrano prima di avviare il server');
end;

procedure TPspBeanRegistry.Provide(BeanClass: TPspBeanClass);
begin
  if FindClass(BeanClass.TypeName()) <> nil then
    raise Exception.Create('pspbean: la classe ' + BeanClass.TypeName() + ' è descritta due volte');
  FClasses.Add(BeanClass);
end;

function TPspBeanRegistry.FindClass(const TypeName: string): TPspBeanClass;
var
  Index: Int;
  Wanted: string;
begin
  Result := nil;
  Wanted := LowerCase(TypeName);
  for Index := 0 to FClasses.Count - 1 do
    if LowerCase(FClasses[Index].TypeName()) = Wanted then
      Exit(FClasses[Index]);
end;

procedure TPspBeanRegistry.AddClass(const TypeName: string);
var
  Found: TPspBeanClass;
  Index: Int;
begin
  CheckOpen('PspBeans.AddClass');
  Found := FindClass(TypeName);
  if Found = nil then
    raise Exception.Create('pspbean: la classe ' + TypeName + ' non è fra quelle descritte dal generatore '
      + '(deriva da TPspBean? la sua unità è fra quelle date a pspbeans?)');
  for Index := 0 to FTypeNames.Count - 1 do
    if LowerCase(FTypeNames[Index]) = LowerCase(TypeName) then
      Exit;
  FTypeNames.Add(Found.TypeName());
end;

procedure TPspBeanRegistry.CheckVariableName(const Name, What: string);
var
  Index, Code: Int;
  Lower: string;
begin
  Lower := LowerCase(Name);
  if Name = '' then
    raise Exception.Create(What + ': manca il nome della variabile');
  for Index := 0 to Length(Name) - 1 do
  begin
    Code := Name[Index];
    if not (((Code >= 65) and (Code <= 90)) or ((Code >= 97) and (Code <= 122)) or (Code = 95)
        or ((Index > 0) and (Code >= 48) and (Code <= 57))) then
      raise Exception.Create(What + ': «' + Name + '» non è un nome di variabile');
  end;
  if Pos(' ' + Lower + ' ', TakenNames) >= 0 then
    raise Exception.Create(What + ': il nome «' + Name + '» è già di un oggetto delle pagine');
  for Index := 0 to FVariables.Count - 1 do
    if LowerCase(FVariables[Index].Name) = Lower then
      raise Exception.Create(What + ': il nome «' + Name + '» è già registrato');
end;

procedure TPspBeanRegistry.Add(const Name, TypeName: string);
var
  Variable: TPspBeanVariable;
begin
  CheckOpen('PspBeans.Add');
  CheckVariableName(Name, 'PspBeans.Add');
  AddClass(TypeName);
  Variable := TPspBeanVariable.Create();
  Variable.Name := Name;
  Variable.BeanClass := FindClass(TypeName);
  Variable.Shared := nil;
  FVariables.Add(Variable);
end;

procedure TPspBeanRegistry.AddShared(const Name, TypeName: string; Instance: TPspBean);
var
  Variable: TPspBeanVariable;
begin
  CheckOpen('PspBeans.AddShared');
  CheckVariableName(Name, 'PspBeans.AddShared');
  if Instance = nil then
    raise Exception.Create('PspBeans.AddShared: manca l''oggetto di «' + Name + '»');
  AddClass(TypeName);
  Variable := TPspBeanVariable.Create();
  Variable.Name := Name;
  Variable.BeanClass := FindClass(TypeName);
  Variable.Shared := Instance;
  FVariables.Add(Variable);
end;

procedure TPspBeanRegistry.Seal;
begin
  FSealed := True;
end;

function TPspBeanRegistry.TypeNameCount: Int;
begin
  Result := FTypeNames.Count;
end;

function TPspBeanRegistry.TypeNameAt(Index: Int): string;
begin
  Result := FTypeNames[Index];
end;

function TPspBeanRegistry.VariableCount: Int;
begin
  Result := FVariables.Count;
end;

function TPspBeanRegistry.VariableAt(Index: Int): TPspBeanVariable;
begin
  Result := FVariables[Index];
end;

function TPspBeanRegistry.Declarations(const TypeName: string): string;
var
  Found: TPspBeanClass;
begin
  Found := FindClass(TypeName);
  if Found = nil then
    raise Exception.Create('pspbean: la classe ' + TypeName + ' non è fra quelle descritte dal generatore');
  Result := Found.Declarations();
end;

{ ---------- per il codice generato ---------- }

procedure PspBeanNeedCount(Args: TList<TPspValue>; Count: Int; const What: string);
begin
  if Args.Count <> Count then
    raise Exception.Create(What + ': attesi ' + IntToStr(Count) + ' argomenti, trovati ' + IntToStr(Args.Count));
end;

function PspBeanText(Args: TList<TPspValue>; Index: Int; const What: string): string;
begin
  if Args[Index].Loose and ((Args[Index].Kind = vkInteger) or (Args[Index].Kind = vkFloat)
    or (Args[Index].Kind = vkBoolean) or (Args[Index].Kind = vkString)) then
    Exit(PspValueText(Args[Index]));
  if Args[Index].Kind <> vkString then
    raise Exception.Create(What + ': l''argomento ' + IntToStr(Index + 1) + ' dev''essere una stringa');
  Result := Args[Index].Text;
end;

function PspBeanInteger(Args: TList<TPspValue>; Index: Int; const What: string): Int64;
begin
  if Args[Index].Loose and PspLooseToInteger(Args[Index], Result) then
    Exit;
  if Args[Index].Kind <> vkInteger then
    raise Exception.Create(What + ': l''argomento ' + IntToStr(Index + 1) + ' dev''essere un intero');
  Result := Args[Index].IntValue;
end;

function PspBeanFloat(Args: TList<TPspValue>; Index: Int; const What: string): Float64;
begin
  if Args[Index].Loose and PspLooseToFloat(Args[Index], Result) then
    Exit;
  if Args[Index].Kind = vkFloat then
    Result := Args[Index].FloatValue
  else if Args[Index].Kind = vkInteger then
    Result := Args[Index].IntValue
  else
    raise Exception.Create(What + ': l''argomento ' + IntToStr(Index + 1) + ' dev''essere un numero');
end;

function PspBeanBoolean(Args: TList<TPspValue>; Index: Int; const What: string): Boolean;
begin
  if Args[Index].Loose and PspLooseToBoolean(Args[Index], Result) then
    Exit;
  if Args[Index].Kind <> vkBoolean then
    raise Exception.Create(What + ': l''argomento ' + IntToStr(Index + 1) + ' dev''essere un booleano');
  Result := Args[Index].IntValue <> 0;
end;

function PspBeanInstance(Args: TList<TPspValue>; Index: Int; const TypeName, What: string): TPspBean;
var
  Holder: TPspBeanObject;
begin
  if Args[Index].Kind <> vkObject then
    raise Exception.Create(What + ': l''argomento ' + IntToStr(Index + 1) + ' dev''essere un oggetto ' + TypeName);
  if Args[Index].Ref = nil then
    Exit(nil);
  if not (Args[Index].Ref is TPspBeanObject) then
    raise Exception.Create(What + ': l''argomento ' + IntToStr(Index + 1) + ' dev''essere un oggetto ' + TypeName);
  Holder := TPspBeanObject(Args[Index].Ref);
  if LowerCase(Holder.TypeName) <> LowerCase(TypeName) then
    raise Exception.Create(What + ': l''argomento ' + IntToStr(Index + 1) + ' dev''essere un oggetto ' + TypeName
      + ', non ' + Holder.TypeName);
  Result := Holder.Bean;
end;

function PspBeanResult(Owner, Returned: TPspBean; const TypeName: string): TPspValue;
var
  Found: TPspBeanClass;
begin
  if Returned = nil then
    Exit(PspObject(nil));
  Found := PspBeans().FindClass(TypeName);
  if Found = nil then
    raise Exception.Create('pspbean: la classe ' + TypeName + ' non è fra quelle descritte dal generatore');
  if (Returned.Context = nil) and (Owner <> nil) then
    Returned.Context := Owner.Context;
  Result := PspObject(Found.Wrap(Returned));
end;

procedure PspBeanReadOnly(IsAssignment: Boolean; const What: string);
begin
  if IsAssignment then
    raise Exception.Create(What + ' non si assegna');
end;

procedure PspBeanNoMember(const TypeName, Member: string);
begin
  raise Exception.Create(TypeName + ' non ha un membro «' + Member + '»');
end;

end.
