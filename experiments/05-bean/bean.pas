program bean;

{ Esperimento 5: una classe Pascal resa disponibile allo script senza scrivere a mano le firme.
  - le firme dei metodi vengono dall'RTTI di un'interfaccia ($M+) che la classe implementa;
  - gli indirizzi dei metodi dalla tabella dei metodi published della classe (MethodAddress);
  - le proprietà published dall'RTTI della classe: a tempo di esecuzione l'interprete le trova
    da sé (GetPropInfo). Provate e scartate: le funzioni d'appoggio con il nome
    (RegisterPropertyHelperName), che in scrittura ricevono il valore per riferimento nella copia
    di Lazarus e per valore in quella di RemObjects; proprietà Int64 (falliscono nella copia di
    Lazarus) e Variant (falliscono in entrambe).
  Con un numero come argomento esegue una sola prova.
  Esce con 0 solo se ogni output è quello atteso. }

{$mode objfpc}{$H+}

uses
  SysUtils, Classes, Variants, TypInfo, uPSCompiler, uPSRuntime, uPSUtils;

type
  {$M+}
  ICarrello = interface
    ['{6E1B4E6C-0D0B-4E0A-9C55-0A51D0B0C0A1}']
    procedure Aggiungi(const Nome: string; Prezzo: Double);
    function Conta: Integer;
    function Riga(I: Integer): string;
    function Sconto(Percento: Double; Arrotonda: Boolean): Double;
    procedure Leggi(var Nome: string; out N: Integer);
  end;
  {$M-}

  { Senza conteggio dei riferimenti: l'interfaccia serve solo per l'RTTI. }
  TBean = class(TPersistent, IUnknown)
  protected
    function QueryInterface({$ifdef FPC_HAS_CONSTREF}constref{$else}const{$endif} IID: TGUID; out Obj): HResult; {$ifdef windows}stdcall{$else}cdecl{$endif};
    function _AddRef: LongInt; {$ifdef windows}stdcall{$else}cdecl{$endif};
    function _Release: LongInt; {$ifdef windows}stdcall{$else}cdecl{$endif};
  end;

  TCarrello = class(TBean, ICarrello)
  private
    FNomi: TStringList;
    FTotale: Double;
    FCliente: string;
    FAperto: Boolean;
    FMassimo: Integer;
  public
    constructor Create;
    destructor Destroy; override;
  published
    procedure Aggiungi(const Nome: string; Prezzo: Double);
    function Conta: Integer;
    function Riga(I: Integer): string;
    function Sconto(Percento: Double; Arrotonda: Boolean): Double;
    procedure Leggi(var Nome: string; out N: Integer);
    property Totale: Double read FTotale;
    property Cliente: string read FCliente write FCliente;
    property Aperto: Boolean read FAperto write FAperto;
    property Massimo: Integer read FMassimo write FMassimo;
  end;

function TBean.QueryInterface({$ifdef FPC_HAS_CONSTREF}constref{$else}const{$endif} IID: TGUID; out Obj): HResult; {$ifdef windows}stdcall{$else}cdecl{$endif};
begin
  if GetInterface(IID, Obj) then Result := S_OK else Result := E_NOINTERFACE;
end;
function TBean._AddRef: LongInt; {$ifdef windows}stdcall{$else}cdecl{$endif}; begin Result := -1; end;
function TBean._Release: LongInt; {$ifdef windows}stdcall{$else}cdecl{$endif}; begin Result := -1; end;

constructor TCarrello.Create; begin FNomi := TStringList.Create; FAperto := True; end;
destructor TCarrello.Destroy; begin FNomi.Free; inherited; end;
procedure TCarrello.Aggiungi(const Nome: string; Prezzo: Double); begin FNomi.Add(Nome); FTotale := FTotale + Prezzo; end;
function TCarrello.Conta: Integer; begin Result := FNomi.Count; end;
function TCarrello.Riga(I: Integer): string; begin Result := FNomi[I]; end;
function TCarrello.Sconto(Percento: Double; Arrotonda: Boolean): Double;
begin Result := FTotale * (100 - Percento) / 100; if Arrotonda then Result := Round(Result); end;
procedure TCarrello.Leggi(var Nome: string; out N: Integer); begin Nome := Nome + '!'; N := FNomi.Count; end;

{ ---------- dall'RTTI al testo delle dichiarazioni ---------- }

function ScriptType(T: PTypeInfo; const Where: string): string;
begin
  case T^.Kind of
    tkInteger: Result := 'Integer';
    tkInt64: Result := 'Int64';
    tkBool: Result := 'Boolean';
    tkAString: Result := 'string';
    tkVariant: Result := 'Variant';
    tkFloat:
      if GetTypeData(T)^.FloatType = ftDouble then Result := 'Double'
      else raise Exception.Create(Where + ': i reali devono essere Double');
  else
    raise Exception.Create(Where + ': tipo non ammesso (' + T^.Name + ')');
  end;
end;

procedure InterfaceMethods(Intf: PTypeInfo; List: TStrings);
var
  Table: PIntfMethodTable;
  M: PIntfMethodEntry;
  P: PVmtMethodParam;
  I, J: Integer;
  S, Sep: string;
begin
  Table := PInterfaceData(GetTypeData(Intf))^.MethodTable;
  if Table^.RTTICount = $FFFF then
    raise Exception.Create(Intf^.Name + ': interfaccia senza RTTI dei metodi (manca {$M+})');
  for I := 0 to Table^.Count - 1 do
  begin
    M := Table^.Method[I];
    if M^.CC <> ccReg then
      raise Exception.Create(M^.Name + ': convenzione di chiamata non register');
    S := '';
    Sep := '';
    for J := 0 to M^.ParamCount - 1 do
    begin
      P := M^.Param[J];
      if [pfSelf, pfHidden, pfResult] * P^.Flags <> [] then
        Continue;
      S := S + Sep;
      if pfVar in P^.Flags then S := S + 'var '
      else if pfOut in P^.Flags then S := S + 'var '
      else if pfConst in P^.Flags then S := S + 'const ';
      S := S + P^.Name + ': ' + ScriptType(P^.ParamType^, M^.Name + '(' + P^.Name + ')');
      Sep := '; ';
    end;
    if S <> '' then S := '(' + S + ')';
    if M^.ResultType <> nil then
      S := 'function ' + M^.Name + S + ': ' + ScriptType(M^.ResultType^, M^.Name)
    else
      S := 'procedure ' + M^.Name + S;
    List.Add(M^.Name + '=' + S);
  end;
end;

var
  Output: string;
  Methods: TStringList;
  Props: PPropList;
  PropCount: Integer;

procedure HostWrite(const V: Variant); begin Output := Output + VarToStr(V); end;

function OnUses(Sender: TPSPascalCompiler; const Name: tbtString): Boolean;
var
  C: TPSCompileTimeClass;
  I: Integer;
  Mode: TPSPropType;
begin
  Result := Name = 'SYSTEM';
  if not Result then Exit;
  Sender.AddDelphiFunction('procedure Scrivi(const V: Variant)');
  C := Sender.AddClassN(nil, 'TCarrello');
  for I := 0 to Methods.Count - 1 do
    C.RegisterMethod(tbtString(Methods.ValueFromIndex[I]));
  for I := 0 to PropCount - 1 do
  begin
    if Props^[I]^.SetProc = nil then Mode := iptR else Mode := iptRW;
    C.RegisterProperty(Props^[I]^.Name, tbtString(ScriptType(Props^[I]^.PropType, Props^[I]^.Name)), Mode);
  end;
  Sender.AddUsedVariableN('Carrello', 'TCarrello');
end;

function Run(const Script: string; Bean: TObject; out Error: string): Boolean;
var
  Compiler: TPSPascalCompiler;
  Exec: TPSExec;
  Imp: TPSRuntimeClassImporter;
  RC: TPSRuntimeClass;
  Data: tbtString;
  I: Integer;
  A: Pointer;
begin
  Result := False; Error := ''; Output := '';
  Compiler := TPSPascalCompiler.Create;
  try
    Compiler.OnUses := @OnUses;
    if not Compiler.Compile(tbtString(Script)) then
    begin
      for I := 0 to Compiler.MsgCount - 1 do Error := Error + string(Compiler.Msg[I].MessageToString) + ' ';
      Exit;
    end;
    Compiler.GetOutput(Data);
  finally
    Compiler.Free;
  end;
  Exec := TPSExec.Create;
  Imp := TPSRuntimeClassImporter.Create;
  try
    RC := Imp.Add2(Bean.ClassType, 'TCARRELLO');
    for I := 0 to Methods.Count - 1 do
    begin
      A := Bean.MethodAddress(Methods.Names[I]);
      if A = nil then raise Exception.Create(Methods.Names[I] + ': il metodo non è published nella classe');
      RC.RegisterMethod(A, tbtString(UpperCase(Methods.Names[I])));
    end;
    { le proprietà published non si registrano: l'interprete le trova da sé con GetPropInfo }
    Exec.RegisterDelphiFunction(@HostWrite, 'SCRIVI', cdRegister);
    RegisterClassLibraryRuntime(Exec, Imp);
    if not Exec.LoadData(Data) then
    begin
      Error := 'LoadData: ' + string(TIFErrorToString(Exec.ExceptionCode, Exec.ExceptionString));
      Exit;
    end;
    SetVariantToClass(Exec.GetVarNo(Exec.GetVar('CARRELLO')), Bean);
    Exec.RunScript;
    if Exec.ExceptionCode <> erNoError then
    begin
      Error := 'esecuzione: ' + string(TIFErrorToString(Exec.ExceptionCode, Exec.ExceptionString));
      Exit;
    end;
    Result := True;
  finally
    Imp.Free;
    Exec.Free;
  end;
end;

var
  Failures: Integer = 0;

procedure Check(const Name, Script, Expected: string);
var
  B: TCarrello;
  Error: string;
begin
  B := TCarrello.Create;
  try
    if not Run(Script, B, Error) then
    begin Inc(Failures); WriteLn('FAIL ', Name, ': ', Error); end
    else if Output <> Expected then
    begin Inc(Failures); WriteLn('FAIL ', Name, ': atteso "', Expected, '", ottenuto "', Output, '"'); end
    else WriteLn('ok   ', Name, ': "', Output, '"');
  finally
    B.Free;
  end;
end;

var
  I, Sel: Integer;
begin
  DefaultFormatSettings.DecimalSeparator := '.';
  Methods := TStringList.Create;
  InterfaceMethods(TypeInfo(ICarrello), Methods);
  PropCount := GetPropList(TypeInfo(TCarrello), Props);
  WriteLn('-- dichiarazioni ricavate dall''RTTI');
  for I := 0 to Methods.Count - 1 do WriteLn('   ', Methods.ValueFromIndex[I]);
  for I := 0 to PropCount - 1 do WriteLn('   property ', Props^[I]^.Name, ': ', Props^[I]^.PropType^.Name);
  Sel := StrToIntDef(ParamStr(1), 0);
  if Sel in [0, 1] then Check('metodi con stringa e Double', 'begin Carrello.Aggiungi(''pane'', 2.5); Carrello.Aggiungi(''làtte'', 1.25); Scrivi(Carrello.Conta); Scrivi(''|''); Scrivi(Carrello.Riga(1)); end.', '2|làtte');
  if Sel in [0, 2] then Check('risultato Double, parametro Boolean', 'begin Carrello.Aggiungi(''a'', 10); Scrivi(Carrello.Sconto(25, False)); Scrivi(''|''); Scrivi(Carrello.Sconto(33, True)); end.', '7.5|7');
  if Sel in [0, 3] then Check('parametri var e out', 'var s: string; n: Integer; begin Carrello.Aggiungi(''a'', 1); s := ''ciao''; Carrello.Leggi(s, n); Scrivi(s); Scrivi(n); end.', 'ciao!1');
  if Sel in [0, 4] then Check('proprietà in lettura', 'begin Carrello.Aggiungi(''a'', 1.5); Carrello.Aggiungi(''b'', 2); Scrivi(Carrello.Totale); Scrivi(''|''); Scrivi(Carrello.Aperto); end.', '3.5|True');
  if Sel in [0, 5] then Check('proprietà stringa in scrittura', 'begin Carrello.Cliente := ''Zoë''; Scrivi(Carrello.Cliente); end.', 'Zoë');
  if Sel in [0, 6] then Check('proprietà intera in scrittura', 'begin Carrello.Massimo := 7; Scrivi(Carrello.Massimo + 1); end.', '8');
  if Sel in [0, 7] then Check('proprietà booleana in scrittura', 'begin Carrello.Aperto := False; Scrivi(Carrello.Aperto); end.', 'False');
  if Sel in [0, 8] then Check('proprietà stringa in lettura', 'begin Scrivi(Carrello.Cliente); Scrivi(''.''); end.', '.');
  if Sel in [0, 12] then Check('proprietà Double in scrittura', 'begin Carrello.Aperto := True; Scrivi(Carrello.Totale + 0.5); end.', '0.5');
  if Sel in [0, 9] then Check('due chiamate senza parametri', 'begin Scrivi(Carrello.Conta); Scrivi(Carrello.Conta); end.', '00');
  if Failures = 0 then WriteLn('TUTTO OK') else WriteLn(Failures, ' FALLIMENTI');
  Halt(Ord(Failures <> 0));
end.
