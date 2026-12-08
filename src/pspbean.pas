unit pspbean;

{ Oggetti Pascal del sito resi disponibili alle pagine, senza scrivere a mano le dichiarazioni
  per l'interprete. Una riga, prima di avviare il server:

      PspBeans.Add('Carrello', TCarrello, TypeInfo(ICarrello));

  e in ogni pagina esiste la variabile Carrello, con:
  - le proprietà published della classe;
  - i metodi dichiarati nell'interfaccia (che la classe implementa, con i metodi published).

  Perché l'interfaccia: Free Pascal 3.2 conserva per i metodi di una classe solo nome e
  indirizzo; i parametri li conserva solo per i metodi di un'interfaccia compilata con $M+.
  Il compilatore garantisce che classe e interfaccia coincidano; qui si prende la firma dalla
  seconda e l'indirizzo dalla prima.

  Add: un oggetto nuovo per ogni esecuzione di pagina (anche se la pagina non lo usa: il
  costruttore dev'essere leggero), creato con Create e liberato alla fine.
  AddShared: un solo oggetto per tutto il server, usato da più thread insieme: deve
  proteggersi da sé.

  Tipi ammessi per parametri e risultati: interi, Int64, Boolean, string, Double, Variant; per le
  proprietà gli stessi meno Int64 e Variant. Un tipo diverso è un errore al momento di Add, non
  alla prima pagina. }

{$mode objfpc}{$H+}

interface

uses
  SysUtils, Classes, TypInfo, uPSCompiler, uPSRuntime, uPSUtils;

type
  { Classe base degli oggetti del sito. Implementa IUnknown senza conteggio dei riferimenti:
    l'interfaccia serve solo a descrivere i metodi, la vita dell'oggetto la decide il server. }
  TPspBean = class(TPersistent, IUnknown)
  protected
    function QueryInterface({$ifdef FPC_HAS_CONSTREF}constref{$else}const{$endif} IID: TGUID; out Obj): HResult; {$ifdef windows}stdcall{$else}cdecl{$endif};
    function _AddRef: LongInt; {$ifdef windows}stdcall{$else}cdecl{$endif};
    function _Release: LongInt; {$ifdef windows}stdcall{$else}cdecl{$endif};
    { La sessione e i valori condivisi della pagina che sta chiamando l'oggetto, come
      Session['n'] e Application['n'] nelle pagine (stesse regole: una sessione nuova non si
      può aprire dopo Response.Flush). Fuori da una chiamata di pagina sollevano un'eccezione. }
    function GetSession(const Name: string): Variant;
    procedure SetSession(const Name: string; const Value: Variant);
    function GetApplication(const Name: string): Variant;
    procedure SetApplication(const Name: string; const Value: Variant);
  public
    constructor Create; virtual;
  end;

  TPspBeanClass = class of TPspBean;

  { Ciò che il motore mette a disposizione degli oggetti mentre una pagina è in esecuzione. }
  TPspPageAccess = class
  public
    function SessionGet(const Name: string): Variant; virtual; abstract;
    procedure SessionSet(const Name: string; const Value: Variant); virtual; abstract;
    function ApplicationGet(const Name: string): Variant; virtual; abstract;
    procedure ApplicationSet(const Name: string; const Value: Variant); virtual; abstract;
  end;

  TPspBeanRegistry = class
  private
    FItems: TList;
    FUsed: Boolean;
    function GetCount: Integer;
    function Register(const Name: string; AClass: TPspBeanClass; Intf: PTypeInfo; Shared: TPspBean): TObject;
  public
    constructor Create;
    destructor Destroy; override;
    { Intf può essere nil: allora le pagine vedono solo le proprietà. }
    procedure Add(const Name: string; AClass: TPspBeanClass; Intf: PTypeInfo);
    { L'oggetto diventa del registro, che lo libera alla fine del programma. }
    procedure AddShared(const Name: string; Instance: TPspBean; Intf: PTypeInfo);
    { Per il motore. }
    procedure Declare(Compiler: TPSPascalCompiler);
    procedure Import(Importer: TPSRuntimeClassImporter);
    function VarName(Index: Integer): string;
    { L'oggetto condiviso, oppure uno nuovo (Owned = vero: va liberato da chi lo riceve). }
    function Instance(Index: Integer; out Owned: Boolean): TObject;
    property Count: Integer read GetCount;
  end;

{ Le dichiarazioni che le pagine vedranno per questa classe, una per riga: serve a controllare
  e a documentare. Solleva un'eccezione, che nomina metodo e parametro, se qualcosa non è
  ammesso. }
function PspBeanDeclarations(AClass: TPspBeanClass; Intf: PTypeInfo): string;

{ Per il motore: la pagina in esecuzione su questo thread (nil fuori da un'esecuzione). }
procedure PspSetCurrentPage(Access: TPspPageAccess);

{ Il registro usato da tutti i motori del programma. Va riempito prima di creare il server:
  dopo, Add solleva un'eccezione. }
function PspBeans: TPspBeanRegistry;

implementation

type
  TMember = class
    Name: string;       { come scritto in Pascal }
    Decl: string;       { metodo: dichiarazione per l'interprete; proprietà: tipo }
    Addr: Pointer;      { metodo: indirizzo }
    Kind: TTypeKind;    { proprietà }
    Writable: Boolean;  { proprietà }
  end;

  TItem = class
    Name, TypeName: string;
    BeanClass: TPspBeanClass;
    Shared: TPspBean;
    Methods, Props: TList;
    constructor Create;
    destructor Destroy; override;
  end;

var
  Registry: TPspBeanRegistry;

function PspBeans: TPspBeanRegistry;
begin
  if Registry = nil then
    Registry := TPspBeanRegistry.Create;
  Result := Registry;
end;

threadvar
  CurrentPage: TPspPageAccess;

procedure PspSetCurrentPage(Access: TPspPageAccess);
begin
  CurrentPage := Access;
end;

function NeedPage: TPspPageAccess;
begin
  Result := CurrentPage;
  if Result = nil then
    raise Exception.Create('sessione e valori condivisi sono disponibili solo mentre una pagina chiama l''oggetto');
end;

{ ---------- TPspBean ---------- }

function TPspBean.GetSession(const Name: string): Variant;
begin
  Result := NeedPage.SessionGet(Name);
end;

procedure TPspBean.SetSession(const Name: string; const Value: Variant);
begin
  NeedPage.SessionSet(Name, Value);
end;

function TPspBean.GetApplication(const Name: string): Variant;
begin
  Result := NeedPage.ApplicationGet(Name);
end;

procedure TPspBean.SetApplication(const Name: string; const Value: Variant);
begin
  NeedPage.ApplicationSet(Name, Value);
end;

constructor TPspBean.Create;
begin
  inherited Create;
end;

function TPspBean.QueryInterface({$ifdef FPC_HAS_CONSTREF}constref{$else}const{$endif} IID: TGUID; out Obj): HResult; {$ifdef windows}stdcall{$else}cdecl{$endif};
begin
  if GetInterface(IID, Obj) then
    Result := S_OK
  else
    Result := E_NOINTERFACE;
end;

function TPspBean._AddRef: LongInt; {$ifdef windows}stdcall{$else}cdecl{$endif};
begin
  Result := -1;
end;

function TPspBean._Release: LongInt; {$ifdef windows}stdcall{$else}cdecl{$endif};
begin
  Result := -1;
end;

{ ---------- dall'RTTI alle dichiarazioni ---------- }

function ScriptType(T: PTypeInfo; const Where: string): string;
begin
  Result := '';
  case T^.Kind of
    tkInteger:
      case GetTypeData(T)^.OrdType of
        otSByte: Result := 'ShortInt';
        otUByte: Result := 'Byte';
        otSWord: Result := 'SmallInt';
        otUWord: Result := 'Word';
        otSLong: Result := 'Integer';
        otULong: Result := 'Cardinal';
      end;
    tkInt64: Result := 'Int64';
    tkBool:
      if GetTypeData(T)^.OrdType = otUByte then
        Result := 'Boolean';
    tkAString: Result := 'string';
    tkVariant: Result := 'Variant';
    tkFloat:
      if GetTypeData(T)^.FloatType = ftDouble then
        Result := 'Double'
      else
        raise Exception.Create(Where + ': i numeri reali devono essere Double (con ' + T^.Name +
          ' l''interprete passa valori sbagliati)');
  end;
  if Result = '' then
    raise Exception.Create(Where + ': tipo non ammesso (' + T^.Name +
      '); ammessi interi, Int64, Boolean, string, Double, Variant');
end;

procedure CollectMethods(AClass: TPspBeanClass; Intf: PTypeInfo; Into: TList);
var
  Table: PIntfMethodTable;
  M: PIntfMethodEntry;
  P: PVmtMethodParam;
  I, J, K: Integer;
  S, Sep, Where: string;
  Item: TMember;
  Parent: PPTypeInfo;
begin
  while Intf <> nil do
  begin
    if not (Intf^.Kind in [tkInterface, tkInterfaceRaw]) then
      raise Exception.Create(Intf^.Name + ': non è un''interfaccia');
    if Intf^.Kind = tkInterface then
    begin
      Table := PInterfaceData(GetTypeData(Intf))^.MethodTable;
      Parent := PInterfaceData(GetTypeData(Intf))^.Parent;
    end
    else
    begin
      Table := PInterfaceRawData(GetTypeData(Intf))^.MethodTable;
      Parent := PInterfaceRawData(GetTypeData(Intf))^.Parent;
    end;
    { IUnknown e le interfacce senza $M+ non descrivono i loro metodi: lì ci si ferma }
    if Table^.RTTICount = $FFFF then
    begin
      if Into.Count = 0 then
        raise Exception.Create(Intf^.Name + ': l''interfaccia non descrive i suoi metodi; va dichiarata dopo {$M+}');
      Break;
    end;
    for I := 0 to Table^.Count - 1 do
    begin
      M := Table^.Method[I];
      Where := AClass.ClassName + '.' + M^.Name;
      if M^.CC <> ccReg then
        raise Exception.Create(Where + ': convenzione di chiamata diversa da register');
      for K := 0 to Into.Count - 1 do
        if SameText(TMember(Into[K]).Name, M^.Name) then
          raise Exception.Create(Where + ': due metodi con lo stesso nome (gli overload non sono ammessi)');
      S := '';
      Sep := '';
      for J := 0 to M^.ParamCount - 1 do
      begin
        P := M^.Param[J];
        if [pfSelf, pfHidden, pfResult] * P^.Flags <> [] then
          Continue;
        if pfArray in P^.Flags then
          raise Exception.Create(Where + '(' + P^.Name + '): gli array non sono ammessi');
        S := S + Sep;
        if [pfVar, pfOut] * P^.Flags <> [] then
          S := S + 'var '
        else if pfConst in P^.Flags then
          S := S + 'const ';
        S := S + P^.Name + ': ' + ScriptType(P^.ParamType^, Where + '(' + P^.Name + ')');
        Sep := '; ';
      end;
      if S <> '' then
        S := '(' + S + ')';
      if M^.ResultType <> nil then
        S := 'function ' + M^.Name + S + ': ' + ScriptType(M^.ResultType^, Where)
      else
        S := 'procedure ' + M^.Name + S;
      Item := TMember.Create;
      Into.Add(Item);
      Item.Name := M^.Name;
      Item.Decl := S;
      Item.Addr := AClass.MethodAddress(M^.Name);
      if Item.Addr = nil then
        raise Exception.Create(Where + ': nella classe il metodo dev''essere nella sezione published');
    end;
    if Parent = nil then
      Break;
    Intf := Parent^;
  end;
end;

procedure CollectProps(AClass: TPspBeanClass; Into: TList);
var
  Props: PPropList;
  I, N: Integer;
  Item: TMember;
begin
  N := GetPropList(PTypeInfo(AClass.ClassInfo), Props);
  try
    for I := 0 to N - 1 do
    begin
      Item := TMember.Create;
      Into.Add(Item);
      Item.Name := Props^[I]^.Name;
      Item.Decl := ScriptType(Props^[I]^.PropType, AClass.ClassName + '.' + Props^[I]^.Name);
      Item.Kind := Props^[I]^.PropType^.Kind;
      { l'interprete legge e scrive da sé le proprietà published, ma non quelle Int64 (copia di
        Lazarus) né Variant (nessuna delle due): verificato, esperimento 05 }
      if Item.Kind in [tkInt64, tkVariant] then
        raise Exception.Create(AClass.ClassName + '.' + Item.Name +
          ': una proprietà non può essere Int64 né Variant; usa un metodo');
      Item.Writable := Props^[I]^.SetProc <> nil;
      if Props^[I]^.GetProc = nil then
        raise Exception.Create(AClass.ClassName + '.' + Item.Name + ': una proprietà di sola scrittura non è ammessa');
    end;
  finally
    if N > 0 then
      FreeMem(Props);
  end;
end;

function PspBeanDeclarations(AClass: TPspBeanClass; Intf: PTypeInfo): string;
var
  Item: TItem;
  I: Integer;
begin
  Result := '';
  Item := TItem.Create;
  try
    CollectMethods(AClass, Intf, Item.Methods);
    CollectProps(AClass, Item.Props);
    for I := 0 to Item.Methods.Count - 1 do
      Result := Result + TMember(Item.Methods[I]).Decl + LineEnding;
    for I := 0 to Item.Props.Count - 1 do
    begin
      Result := Result + 'property ' + TMember(Item.Props[I]).Name + ': ' + TMember(Item.Props[I]).Decl;
      if not TMember(Item.Props[I]).Writable then
        Result := Result + ' (sola lettura)';
      Result := Result + LineEnding;
    end;
  finally
    Item.Free;
  end;
end;

{ ---------- TItem ---------- }

constructor TItem.Create;
begin
  Methods := TList.Create;
  Props := TList.Create;
end;

destructor TItem.Destroy;
var
  I: Integer;
begin
  for I := 0 to Methods.Count - 1 do
    TObject(Methods[I]).Free;
  for I := 0 to Props.Count - 1 do
    TObject(Props[I]).Free;
  Methods.Free;
  Props.Free;
  Shared.Free;
  inherited;
end;

{ ---------- TPspBeanRegistry ---------- }

constructor TPspBeanRegistry.Create;
begin
  FItems := TList.Create;
end;

destructor TPspBeanRegistry.Destroy;
var
  I: Integer;
begin
  for I := 0 to FItems.Count - 1 do
    TObject(FItems[I]).Free;
  FItems.Free;
  inherited;
end;

function TPspBeanRegistry.GetCount: Integer;
begin
  Result := FItems.Count;
end;

function TPspBeanRegistry.Register(const Name: string; AClass: TPspBeanClass; Intf: PTypeInfo; Shared: TPspBean): TObject;
const
  Reserved: array[0..7] of string = ('request', 'response', 'server', 'session', 'application', 'db', 'write', 'result');
var
  Item: TItem;
  I: Integer;
begin
  if FUsed then
    raise Exception.Create('PspBeans: ' + Name + ' va registrato prima di creare il server');
  if (Name = '') or not (Name[1] in ['A'..'Z', 'a'..'z']) or (Length(Name) > 40) then
    raise Exception.Create('PspBeans: nome non valido: ' + Name);
  for I := 1 to Length(Name) do
    if not (Name[I] in ['A'..'Z', 'a'..'z', '0'..'9', '_']) then
      raise Exception.Create('PspBeans: nome non valido: ' + Name);
  for I := 0 to High(Reserved) do
    if SameText(Reserved[I], Name) then
      raise Exception.Create('PspBeans: il nome ' + Name + ' è già di un oggetto delle pagine');
  for I := 0 to FItems.Count - 1 do
    if SameText(TItem(FItems[I]).Name, Name) then
      raise Exception.Create('PspBeans: ' + Name + ' registrato due volte');
  Item := TItem.Create;
  try
    Item.Name := Name;
    Item.TypeName := 'TPspBean_' + Name;
    Item.BeanClass := AClass;
    if Intf <> nil then
      CollectMethods(AClass, Intf, Item.Methods);
    CollectProps(AClass, Item.Props);
  except
    Item.Free;
    raise;
  end;
  Item.Shared := Shared;
  FItems.Add(Item);
  Result := Item;
end;

procedure TPspBeanRegistry.Add(const Name: string; AClass: TPspBeanClass; Intf: PTypeInfo);
begin
  Register(Name, AClass, Intf, nil);
end;

procedure TPspBeanRegistry.AddShared(const Name: string; Instance: TPspBean; Intf: PTypeInfo);
begin
  if Instance = nil then
    raise Exception.Create('PspBeans: ' + Name + ': oggetto mancante');
  Register(Name, TPspBeanClass(Instance.ClassType), Intf, Instance);
end;

procedure TPspBeanRegistry.Declare(Compiler: TPSPascalCompiler);
var
  I, J: Integer;
  Item: TItem;
  C: TPSCompileTimeClass;
  Mode: TPSPropType;
begin
  for I := 0 to FItems.Count - 1 do
  begin
    Item := TItem(FItems[I]);
    C := Compiler.AddClassN(nil, tbtString(Item.TypeName));
    for J := 0 to Item.Methods.Count - 1 do
      C.RegisterMethod(tbtString(TMember(Item.Methods[J]).Decl));
    for J := 0 to Item.Props.Count - 1 do
    begin
      if TMember(Item.Props[J]).Writable then
        Mode := iptRW
      else
        Mode := iptR;
      C.RegisterProperty(tbtString(TMember(Item.Props[J]).Name), tbtString(TMember(Item.Props[J]).Decl), Mode);
    end;
    Compiler.AddUsedVariableN(tbtString(Item.Name), tbtString(Item.TypeName));
  end;
end;

procedure TPspBeanRegistry.Import(Importer: TPSRuntimeClassImporter);
var
  I, J: Integer;
  Item: TItem;
  C: TPSRuntimeClass;
begin
  FUsed := True;
  for I := 0 to FItems.Count - 1 do
  begin
    Item := TItem(FItems[I]);
    C := Importer.Add2(Item.BeanClass, tbtString(UpperCase(Item.TypeName)));
    for J := 0 to Item.Methods.Count - 1 do
      C.RegisterMethod(TMember(Item.Methods[J]).Addr, tbtString(UpperCase(TMember(Item.Methods[J]).Name)));
    { le proprietà published non si registrano: l'interprete le cerca da sé nelle informazioni
      di tipo della classe. La via con le funzioni d'appoggio che ricevono il nome
      (RegisterPropertyHelperName) non è usabile: nella copia di Lazarus la scrittura passa il
      valore per riferimento, in quella di RemObjects per valore (verificato, esperimento 05). }
  end;
end;

function TPspBeanRegistry.VarName(Index: Integer): string;
begin
  Result := UpperCase(TItem(FItems[Index]).Name);
end;

function TPspBeanRegistry.Instance(Index: Integer; out Owned: Boolean): TObject;
begin
  Result := TItem(FItems[Index]).Shared;
  Owned := Result = nil;
  if Owned then
    Result := TItem(FItems[Index]).BeanClass.Create;
end;

finalization
  Registry.Free;
end.
