{ Scritta da pspbeans: non modificarla a mano, si rifà a ogni build.
  Collega alle pagine le classi del sito che derivano da TPspBean (vedi pspbean.pas). }
unit scheletrobeans;

interface

implementation

uses
  SysUtils, Generics.Collections, DateUtils, pspscript, pspdate, pspdb, pspbean, notamodel, paginamodel, notadao, basecontroller, homecontroller, notacontroller;

type
  TNota_Object = class(TPspBeanObject)
  public
    function HasMember(const Member: string): Boolean; override;
    function Invoke(const Member: string; Args: TList<TPspValue>; IsAssignment: Boolean): TPspValue; override;
  end;

  TNota_Class = class(TPspBeanClass)
  public
    function TypeName: string; override;
    function NewBean: TPspBean; override;
    function Wrap(Bean: TPspBean): TPspBeanObject; override;
    function Declarations: string; override;
  end;

function TNota_Object.HasMember(const Member: string): Boolean;
begin
  Result := Pos(' ' + Member + ' ', ' id titolo testo creata ') >= 0;
end;

function TNota_Object.Invoke(const Member: string; Args: TList<TPspValue>; IsAssignment: Boolean): TPspValue;
var
  Target: TNota;
begin
  Result := PspNone();
  Target := TNota(Bean);
  case Member of
    'id':
      if IsAssignment then
      begin
        PspBeanNeedCount(Args, 1, 'TNota.Id');
        Target.Id := Int(PspBeanInteger(Args, 0, 'TNota.Id'));
      end
      else
      begin
        PspBeanNeedCount(Args, 0, 'TNota.Id');
        Result := PspInteger(Int64(Target.Id));
      end;
    'titolo':
      if IsAssignment then
      begin
        PspBeanNeedCount(Args, 1, 'TNota.Titolo');
        Target.Titolo := PspBeanText(Args, 0, 'TNota.Titolo');
      end
      else
      begin
        PspBeanNeedCount(Args, 0, 'TNota.Titolo');
        Result := PspText(Target.Titolo);
      end;
    'testo':
      if IsAssignment then
      begin
        PspBeanNeedCount(Args, 1, 'TNota.Testo');
        Target.Testo := PspBeanText(Args, 0, 'TNota.Testo');
      end
      else
      begin
        PspBeanNeedCount(Args, 0, 'TNota.Testo');
        Result := PspText(Target.Testo);
      end;
    'creata':
      if IsAssignment then
      begin
        PspBeanNeedCount(Args, 1, 'TNota.Creata');
        Target.Creata := PspToDateTime(Args[0], 'TNota.Creata');
      end
      else
      begin
        PspBeanNeedCount(Args, 0, 'TNota.Creata');
        Result := PspFromDateTime(Target.Creata);
      end;
  else
    PspBeanNoMember('TNota', Member);
  end;
end;

function TNota_Class.TypeName: string;
begin
  Result := 'TNota';
end;

function TNota_Class.NewBean: TPspBean;
begin
  Result := TNota.Create();
end;

function TNota_Class.Wrap(Bean: TPspBean): TPspBeanObject;
begin
  Result := TNota_Object.Create();
  Result.Bean := Bean;
  Result.TypeName := 'TNota';
end;

function TNota_Class.Declarations: string;
begin
  Result := ''
    + 'property Id: Int read write;' + #10
    + 'property Titolo: string read write;' + #10
    + 'property Testo: string read write;' + #10
    + 'property Creata: TDateTime read write;' + #10
    ;
end;

type
  TPagina_Object = class(TPspBeanObject)
  public
    function HasMember(const Member: string): Boolean; override;
    function Invoke(const Member: string; Args: TList<TPspValue>; IsAssignment: Boolean): TPspValue; override;
  end;

  TPagina_Class = class(TPspBeanClass)
  public
    function TypeName: string; override;
    function NewBean: TPspBean; override;
    function Wrap(Bean: TPspBean): TPspBeanObject; override;
    function Declarations: string; override;
  end;

function TPagina_Object.HasMember(const Member: string): Boolean;
begin
  Result := Pos(' ' + Member + ' ', ' nota conta titolo avviso token ') >= 0;
end;

function TPagina_Object.Invoke(const Member: string; Args: TList<TPspValue>; IsAssignment: Boolean): TPspValue;
var
  Target: TPagina;
begin
  Result := PspNone();
  Target := TPagina(Bean);
  case Member of
    'nota':
      begin
        PspBeanReadOnly(IsAssignment, 'TPagina.Nota');
        PspBeanNeedCount(Args, 1, 'TPagina.Nota');
        Result := PspBeanResult(Bean, Target.Nota(Int(PspBeanInteger(Args, 0, 'TPagina.Nota'))), 'TNota');
      end;
    'conta':
      begin
        PspBeanReadOnly(IsAssignment, 'TPagina.Conta');
        PspBeanNeedCount(Args, 0, 'TPagina.Conta');
        Result := PspInteger(Int64(Target.Conta));
      end;
    'titolo':
      if IsAssignment then
      begin
        PspBeanNeedCount(Args, 1, 'TPagina.Titolo');
        Target.Titolo := PspBeanText(Args, 0, 'TPagina.Titolo');
      end
      else
      begin
        PspBeanNeedCount(Args, 0, 'TPagina.Titolo');
        Result := PspText(Target.Titolo);
      end;
    'avviso':
      if IsAssignment then
      begin
        PspBeanNeedCount(Args, 1, 'TPagina.Avviso');
        Target.Avviso := PspBeanText(Args, 0, 'TPagina.Avviso');
      end
      else
      begin
        PspBeanNeedCount(Args, 0, 'TPagina.Avviso');
        Result := PspText(Target.Avviso);
      end;
    'token':
      if IsAssignment then
      begin
        PspBeanNeedCount(Args, 1, 'TPagina.Token');
        Target.Token := PspBeanText(Args, 0, 'TPagina.Token');
      end
      else
      begin
        PspBeanNeedCount(Args, 0, 'TPagina.Token');
        Result := PspText(Target.Token);
      end;
  else
    PspBeanNoMember('TPagina', Member);
  end;
end;

function TPagina_Class.TypeName: string;
begin
  Result := 'TPagina';
end;

function TPagina_Class.NewBean: TPspBean;
begin
  Result := TPagina.Create();
end;

function TPagina_Class.Wrap(Bean: TPspBean): TPspBeanObject;
begin
  Result := TPagina_Object.Create();
  Result.Bean := Bean;
  Result.TypeName := 'TPagina';
end;

function TPagina_Class.Declarations: string;
begin
  Result := ''
    + 'function Nota(Indice: Int): TNota;' + #10
    + 'property Conta: Int read;' + #10
    + 'property Titolo: string read write;' + #10
    + 'property Avviso: string read write;' + #10
    + 'property Token: string read write;' + #10
    ;
end;

function TNotaDao_Create(Session: TPspDbSession): TObject;
begin
  Result := TNotaDao.Create(Session);
end;

procedure TNotaDao_Assign(Target, Value: TObject; Index: Int);
begin
end;

type
  TNotaDao_Wiring = class(TPspWiring)
  public
    function TypeName: string; override;
    function Kind: TPspWiringKind; override;
    function Lineage: string; override;
    function Properties: string; override;
    function Creator: TPspCreateFunction; override;
    function Setter: TPspAssignProcedure; override;
    function SetValue(Target: TObject; const Name, Text: string): Boolean; override;
  end;

function TNotaDao_Wiring.TypeName: string;
begin
  Result := 'TNotaDao';
end;

function TNotaDao_Wiring.Kind: TPspWiringKind;
begin
  Result := wkDao;
end;

function TNotaDao_Wiring.Lineage: string;
begin
  Result := ' tnotadao tpspdao ';
end;

function TNotaDao_Wiring.Properties: string;
begin
  Result := '';
end;

function TNotaDao_Wiring.Creator: TPspCreateFunction;
begin
  Result := @TNotaDao_Create;
end;

function TNotaDao_Wiring.Setter: TPspAssignProcedure;
begin
  Result := @TNotaDao_Assign;
end;

function TNotaDao_Wiring.SetValue(Target: TObject; const Name, Text: string): Boolean;
begin
  Result := False;
end;

function TSiteController_Create(Session: TPspDbSession): TObject;
begin
  Result := TSiteController.Create();
end;

procedure TSiteController_Assign(Target, Value: TObject; Index: Int);
begin
  case Index of
    0: TSiteController(Target).Note := TNotaDao(Value);
  end;
end;

type
  TSiteController_Wiring = class(TPspWiring)
  public
    function TypeName: string; override;
    function Kind: TPspWiringKind; override;
    function Lineage: string; override;
    function Properties: string; override;
    function Creator: TPspCreateFunction; override;
    function Setter: TPspAssignProcedure; override;
    function SetValue(Target: TObject; const Name, Text: string): Boolean; override;
    function ControllerClass: TPspControllerClass; override;
  end;

function TSiteController_Wiring.TypeName: string;
begin
  Result := 'TSiteController';
end;

function TSiteController_Wiring.Kind: TPspWiringKind;
begin
  Result := wkController;
end;

function TSiteController_Wiring.Lineage: string;
begin
  Result := ' tsitecontroller tpspcontroller ';
end;

function TSiteController_Wiring.Properties: string;
begin
  Result := 'Note=object:TNotaDao' + #10 + '';
end;

function TSiteController_Wiring.Creator: TPspCreateFunction;
begin
  Result := @TSiteController_Create;
end;

function TSiteController_Wiring.Setter: TPspAssignProcedure;
begin
  Result := @TSiteController_Assign;
end;

function TSiteController_Wiring.SetValue(Target: TObject; const Name, Text: string): Boolean;
begin
  Result := False;
end;

function TSiteController_Wiring.ControllerClass: TPspControllerClass;
begin
  Result := TSiteController;
end;

function THomeController_Create(Session: TPspDbSession): TObject;
begin
  Result := THomeController.Create();
end;

procedure THomeController_Assign(Target, Value: TObject; Index: Int);
begin
  case Index of
    0: THomeController(Target).Note := TNotaDao(Value);
  end;
end;

type
  THomeController_Wiring = class(TPspWiring)
  public
    function TypeName: string; override;
    function Kind: TPspWiringKind; override;
    function Lineage: string; override;
    function Properties: string; override;
    function Creator: TPspCreateFunction; override;
    function Setter: TPspAssignProcedure; override;
    function SetValue(Target: TObject; const Name, Text: string): Boolean; override;
    function ControllerClass: TPspControllerClass; override;
  end;

function THomeController_Wiring.TypeName: string;
begin
  Result := 'THomeController';
end;

function THomeController_Wiring.Kind: TPspWiringKind;
begin
  Result := wkController;
end;

function THomeController_Wiring.Lineage: string;
begin
  Result := ' thomecontroller tsitecontroller tpspcontroller ';
end;

function THomeController_Wiring.Properties: string;
begin
  Result := 'Note=object:TNotaDao' + #10 + '';
end;

function THomeController_Wiring.Creator: TPspCreateFunction;
begin
  Result := @THomeController_Create;
end;

function THomeController_Wiring.Setter: TPspAssignProcedure;
begin
  Result := @THomeController_Assign;
end;

function THomeController_Wiring.SetValue(Target: TObject; const Name, Text: string): Boolean;
begin
  Result := False;
end;

function THomeController_Wiring.ControllerClass: TPspControllerClass;
begin
  Result := THomeController;
end;

function TNotaController_Create(Session: TPspDbSession): TObject;
begin
  Result := TNotaController.Create();
end;

procedure TNotaController_Assign(Target, Value: TObject; Index: Int);
begin
  case Index of
    0: TNotaController(Target).Note := TNotaDao(Value);
  end;
end;

type
  TNotaController_Wiring = class(TPspWiring)
  public
    function TypeName: string; override;
    function Kind: TPspWiringKind; override;
    function Lineage: string; override;
    function Properties: string; override;
    function Creator: TPspCreateFunction; override;
    function Setter: TPspAssignProcedure; override;
    function SetValue(Target: TObject; const Name, Text: string): Boolean; override;
    function ControllerClass: TPspControllerClass; override;
  end;

function TNotaController_Wiring.TypeName: string;
begin
  Result := 'TNotaController';
end;

function TNotaController_Wiring.Kind: TPspWiringKind;
begin
  Result := wkController;
end;

function TNotaController_Wiring.Lineage: string;
begin
  Result := ' tnotacontroller tsitecontroller tpspcontroller ';
end;

function TNotaController_Wiring.Properties: string;
begin
  Result := 'Note=object:TNotaDao' + #10 + '';
end;

function TNotaController_Wiring.Creator: TPspCreateFunction;
begin
  Result := @TNotaController_Create;
end;

function TNotaController_Wiring.Setter: TPspAssignProcedure;
begin
  Result := @TNotaController_Assign;
end;

function TNotaController_Wiring.SetValue(Target: TObject; const Name, Text: string): Boolean;
begin
  Result := False;
end;

function TNotaController_Wiring.ControllerClass: TPspControllerClass;
begin
  Result := TNotaController;
end;

initialization
  PspBeans().Provide(TNota_Class.Create());
  PspBeans().Provide(TPagina_Class.Create());
  PspBeans().ProvideWiring(TNotaDao_Wiring.Create());
  PspBeans().ProvideWiring(TSiteController_Wiring.Create());
  PspBeans().ProvideWiring(THomeController_Wiring.Create());
  PspBeans().ProvideWiring(TNotaController_Wiring.Create());

end.
