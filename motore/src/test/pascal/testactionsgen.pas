{ Scritta da pspbeans: non modificarla a mano, si rifà a ogni build.
  Collega alle pagine le classi del sito che derivano da TPspBean (vedi pspbean.pas). }
unit testactionsgen;

interface

implementation

uses
  SysUtils, Generics.Collections, DateUtils, pspscript, pspdate, pspdb, pspbean, testcontrollers;

type
  TDatiDiProva_Object = class(TPspBeanObject)
  public
    function HasMember(const Member: string): Boolean; override;
    function Invoke(const Member: string; Args: TList<TPspValue>; IsAssignment: Boolean): TPspValue; override;
  end;

  TDatiDiProva_Class = class(TPspBeanClass)
  public
    function TypeName: string; override;
    function NewBean: TPspBean; override;
    function Wrap(Bean: TPspBean): TPspBeanObject; override;
    function Declarations: string; override;
  end;

function TDatiDiProva_Object.HasMember(const Member: string): Boolean;
begin
  Result := Pos(' ' + Member + ' ', ' nome quanti attivo prezzo ruolo ') >= 0;
end;

function TDatiDiProva_Object.Invoke(const Member: string; Args: TList<TPspValue>; IsAssignment: Boolean): TPspValue;
var
  Target: TDatiDiProva;
begin
  Result := PspNone();
  Target := TDatiDiProva(Bean);
  case Member of
    'nome':
      if IsAssignment then
      begin
        PspBeanNeedCount(Args, 1, 'TDatiDiProva.Nome');
        Target.Nome := PspBeanText(Args, 0, 'TDatiDiProva.Nome');
      end
      else
      begin
        PspBeanNeedCount(Args, 0, 'TDatiDiProva.Nome');
        Result := PspText(Target.Nome);
      end;
    'quanti':
      if IsAssignment then
      begin
        PspBeanNeedCount(Args, 1, 'TDatiDiProva.Quanti');
        Target.Quanti := Int(PspBeanInteger(Args, 0, 'TDatiDiProva.Quanti'));
      end
      else
      begin
        PspBeanNeedCount(Args, 0, 'TDatiDiProva.Quanti');
        Result := PspInteger(Int64(Target.Quanti));
      end;
    'attivo':
      if IsAssignment then
      begin
        PspBeanNeedCount(Args, 1, 'TDatiDiProva.Attivo');
        Target.Attivo := PspBeanBoolean(Args, 0, 'TDatiDiProva.Attivo');
      end
      else
      begin
        PspBeanNeedCount(Args, 0, 'TDatiDiProva.Attivo');
        Result := PspBoolean(Target.Attivo);
      end;
    'prezzo':
      if IsAssignment then
      begin
        PspBeanNeedCount(Args, 1, 'TDatiDiProva.Prezzo');
        Target.Prezzo := PspBeanFloat(Args, 0, 'TDatiDiProva.Prezzo');
      end
      else
      begin
        PspBeanNeedCount(Args, 0, 'TDatiDiProva.Prezzo');
        Result := PspFloat(Target.Prezzo);
      end;
    'ruolo':
      begin
        PspBeanReadOnly(IsAssignment, 'TDatiDiProva.Ruolo');
        PspBeanNeedCount(Args, 0, 'TDatiDiProva.Ruolo');
        Result := PspText(Target.Ruolo);
      end;
  else
    PspBeanNoMember('TDatiDiProva', Member);
  end;
end;

function TDatiDiProva_Class.TypeName: string;
begin
  Result := 'TDatiDiProva';
end;

function TDatiDiProva_Class.NewBean: TPspBean;
begin
  Result := TDatiDiProva.Create();
end;

function TDatiDiProva_Class.Wrap(Bean: TPspBean): TPspBeanObject;
begin
  Result := TDatiDiProva_Object.Create();
  Result.Bean := Bean;
  Result.TypeName := 'TDatiDiProva';
end;

function TDatiDiProva_Class.Declarations: string;
begin
  Result := ''
    + 'property Nome: string read write;' + #10
    + 'property Quanti: Int read write;' + #10
    + 'property Attivo: Boolean read write;' + #10
    + 'property Prezzo: Float64 read write;' + #10
    + 'property Ruolo: string read;' + #10
    ;
end;

type
  TDateDiProva_Object = class(TPspBeanObject)
  public
    function HasMember(const Member: string): Boolean; override;
    function Invoke(const Member: string; Args: TList<TPspValue>; IsAssignment: Boolean): TPspValue; override;
  end;

  TDateDiProva_Class = class(TPspBeanClass)
  public
    function TypeName: string; override;
    function NewBean: TPspBean; override;
    function Wrap(Bean: TPspBean): TPspBeanObject; override;
    function Declarations: string; override;
  end;

function TDateDiProva_Object.HasMember(const Member: string): Boolean;
begin
  Result := Pos(' ' + Member + ' ', ' nascita sveglia quando ') >= 0;
end;

function TDateDiProva_Object.Invoke(const Member: string; Args: TList<TPspValue>; IsAssignment: Boolean): TPspValue;
var
  Target: TDateDiProva;
begin
  Result := PspNone();
  Target := TDateDiProva(Bean);
  case Member of
    'nascita':
      if IsAssignment then
      begin
        PspBeanNeedCount(Args, 1, 'TDateDiProva.Nascita');
        Target.Nascita := PspToDate(Args[0], 'TDateDiProva.Nascita');
      end
      else
      begin
        PspBeanNeedCount(Args, 0, 'TDateDiProva.Nascita');
        Result := PspFromDate(Target.Nascita);
      end;
    'sveglia':
      if IsAssignment then
      begin
        PspBeanNeedCount(Args, 1, 'TDateDiProva.Sveglia');
        Target.Sveglia := PspToTime(Args[0], 'TDateDiProva.Sveglia');
      end
      else
      begin
        PspBeanNeedCount(Args, 0, 'TDateDiProva.Sveglia');
        Result := PspFromTime(Target.Sveglia);
      end;
    'quando':
      if IsAssignment then
      begin
        PspBeanNeedCount(Args, 1, 'TDateDiProva.Quando');
        Target.Quando := PspToDateTime(Args[0], 'TDateDiProva.Quando');
      end
      else
      begin
        PspBeanNeedCount(Args, 0, 'TDateDiProva.Quando');
        Result := PspFromDateTime(Target.Quando);
      end;
  else
    PspBeanNoMember('TDateDiProva', Member);
  end;
end;

function TDateDiProva_Class.TypeName: string;
begin
  Result := 'TDateDiProva';
end;

function TDateDiProva_Class.NewBean: TPspBean;
begin
  Result := TDateDiProva.Create();
end;

function TDateDiProva_Class.Wrap(Bean: TPspBean): TPspBeanObject;
begin
  Result := TDateDiProva_Object.Create();
  Result.Bean := Bean;
  Result.TypeName := 'TDateDiProva';
end;

function TDateDiProva_Class.Declarations: string;
begin
  Result := ''
    + 'property Nascita: TDate read write;' + #10
    + 'property Sveglia: TTime read write;' + #10
    + 'property Quando: TDateTime read write;' + #10
    ;
end;

type
  TCtlAzioni_Actions = class(TPspActionSet)
  public
    function TypeName: string; override;
    function NewController: TPspController; override;
    function HasAction(const Action: string): Boolean; override;
    procedure Call(Controller: TPspController; const Action: string); override;
  end;

function TCtlAzioni_Actions.TypeName: string;
begin
  Result := 'TCtlAzioni';
end;

function TCtlAzioni_Actions.NewController: TPspController;
begin
  Result := TCtlAzioni.Create();
end;

function TCtlAzioni_Actions.HasAction(const Action: string): Boolean;
begin
  Result := (Pos(' ', Action) < 0) and (Pos(' ' + Action + ' ', ' elenco scheda salva togli cerca registra prenota ') >= 0);
end;

procedure TCtlAzioni_Actions.Call(Controller: TPspController; const Action: string);
var
  Target: TCtlAzioni;
begin
  Target := TCtlAzioni(Controller);
  case Action of
    'elenco':
      Target.Elenco();
    'scheda':
      Target.Scheda(Int(PspActionInteger(Controller, 'Id')));
    'salva':
      Target.Salva(Int(PspActionInteger(Controller, 'Id')), PspActionText(Controller, 'Campo'));
    'togli':
      Target.Togli(Int(PspActionInteger(Controller, 'Id')));
    'cerca':
      Target.Cerca(PspActionText(Controller, 'Testo'), Int(PspActionInteger(Controller, 'Pagina')), PspActionBoolean(Controller, 'Solo'), PspActionFloat(Controller, 'Prezzo'));
    'registra':
      Target.Registra(Int(PspActionInteger(Controller, 'Id')), TDatiDiProva(PspActionObject(Controller, TDatiDiProva.Create())));
    'prenota':
      Target.Prenota(PspActionDate(Controller, 'Giorno'), PspActionTime(Controller, 'Alle'), PspActionDateTime(Controller, 'Entro'), TDateDiProva(PspActionObject(Controller, TDateDiProva.Create())));
  else
    PspBeanNoMember('TCtlAzioni', Action);
  end;
end;

type
  TCtlAzioniChiuse_Actions = class(TPspActionSet)
  public
    function TypeName: string; override;
    function NewController: TPspController; override;
    function HasAction(const Action: string): Boolean; override;
    procedure Call(Controller: TPspController; const Action: string); override;
  end;

function TCtlAzioniChiuse_Actions.TypeName: string;
begin
  Result := 'TCtlAzioniChiuse';
end;

function TCtlAzioniChiuse_Actions.NewController: TPspController;
begin
  Result := TCtlAzioniChiuse.Create();
end;

function TCtlAzioniChiuse_Actions.HasAction(const Action: string): Boolean;
begin
  Result := (Pos(' ', Action) < 0) and (Pos(' ' + Action + ' ', ' elenco scheda salva togli cerca registra prenota ') >= 0);
end;

procedure TCtlAzioniChiuse_Actions.Call(Controller: TPspController; const Action: string);
var
  Target: TCtlAzioniChiuse;
begin
  Target := TCtlAzioniChiuse(Controller);
  case Action of
    'elenco':
      Target.Elenco();
    'scheda':
      Target.Scheda(Int(PspActionInteger(Controller, 'Id')));
    'salva':
      Target.Salva(Int(PspActionInteger(Controller, 'Id')), PspActionText(Controller, 'Campo'));
    'togli':
      Target.Togli(Int(PspActionInteger(Controller, 'Id')));
    'cerca':
      Target.Cerca(PspActionText(Controller, 'Testo'), Int(PspActionInteger(Controller, 'Pagina')), PspActionBoolean(Controller, 'Solo'), PspActionFloat(Controller, 'Prezzo'));
    'registra':
      Target.Registra(Int(PspActionInteger(Controller, 'Id')), TDatiDiProva(PspActionObject(Controller, TDatiDiProva.Create())));
    'prenota':
      Target.Prenota(PspActionDate(Controller, 'Giorno'), PspActionTime(Controller, 'Alle'), PspActionDateTime(Controller, 'Entro'), TDateDiProva(PspActionObject(Controller, TDateDiProva.Create())));
  else
    PspBeanNoMember('TCtlAzioniChiuse', Action);
  end;
end;

type
  TCtlProva_Wiring = class(TPspWiring)
  public
    function TypeName: string; override;
    function Kind: TPspWiringKind; override;
    function Lineage: string; override;
    function Properties: string; override;
    function NewObject(Session: TPspDbSession): TObject; override;
    function SetReference(Target, Value: TObject; const Name: string): Boolean; override;
    function SetValue(Target: TObject; const Name, Text: string): Boolean; override;
    function ControllerClass: TPspControllerClass; override;
  end;

function TCtlProva_Wiring.TypeName: string;
begin
  Result := 'TCtlProva';
end;

function TCtlProva_Wiring.Kind: TPspWiringKind;
begin
  Result := wkController;
end;

function TCtlProva_Wiring.Lineage: string;
begin
  Result := ' tctlprova tpspcontroller ';
end;

function TCtlProva_Wiring.Properties: string;
begin
  Result := '';
end;

function TCtlProva_Wiring.NewObject(Session: TPspDbSession): TObject;
begin
  Result := TCtlProva.Create();
end;

function TCtlProva_Wiring.SetReference(Target, Value: TObject; const Name: string): Boolean;
begin
  Result := False;
end;

function TCtlProva_Wiring.SetValue(Target: TObject; const Name, Text: string): Boolean;
begin
  Result := False;
end;

function TCtlProva_Wiring.ControllerClass: TPspControllerClass;
begin
  Result := TCtlProva;
end;

type
  TCtlSoloGet_Wiring = class(TPspWiring)
  public
    function TypeName: string; override;
    function Kind: TPspWiringKind; override;
    function Lineage: string; override;
    function Properties: string; override;
    function NewObject(Session: TPspDbSession): TObject; override;
    function SetReference(Target, Value: TObject; const Name: string): Boolean; override;
    function SetValue(Target: TObject; const Name, Text: string): Boolean; override;
    function ControllerClass: TPspControllerClass; override;
  end;

function TCtlSoloGet_Wiring.TypeName: string;
begin
  Result := 'TCtlSoloGet';
end;

function TCtlSoloGet_Wiring.Kind: TPspWiringKind;
begin
  Result := wkController;
end;

function TCtlSoloGet_Wiring.Lineage: string;
begin
  Result := ' tctlsologet tpspcontroller ';
end;

function TCtlSoloGet_Wiring.Properties: string;
begin
  Result := '';
end;

function TCtlSoloGet_Wiring.NewObject(Session: TPspDbSession): TObject;
begin
  Result := TCtlSoloGet.Create();
end;

function TCtlSoloGet_Wiring.SetReference(Target, Value: TObject; const Name: string): Boolean;
begin
  Result := False;
end;

function TCtlSoloGet_Wiring.SetValue(Target: TObject; const Name, Text: string): Boolean;
begin
  Result := False;
end;

function TCtlSoloGet_Wiring.ControllerClass: TPspControllerClass;
begin
  Result := TCtlSoloGet;
end;

type
  TCtlSenzaToken_Wiring = class(TPspWiring)
  public
    function TypeName: string; override;
    function Kind: TPspWiringKind; override;
    function Lineage: string; override;
    function Properties: string; override;
    function NewObject(Session: TPspDbSession): TObject; override;
    function SetReference(Target, Value: TObject; const Name: string): Boolean; override;
    function SetValue(Target: TObject; const Name, Text: string): Boolean; override;
    function ControllerClass: TPspControllerClass; override;
  end;

function TCtlSenzaToken_Wiring.TypeName: string;
begin
  Result := 'TCtlSenzaToken';
end;

function TCtlSenzaToken_Wiring.Kind: TPspWiringKind;
begin
  Result := wkController;
end;

function TCtlSenzaToken_Wiring.Lineage: string;
begin
  Result := ' tctlsenzatoken tpspcontroller ';
end;

function TCtlSenzaToken_Wiring.Properties: string;
begin
  Result := '';
end;

function TCtlSenzaToken_Wiring.NewObject(Session: TPspDbSession): TObject;
begin
  Result := TCtlSenzaToken.Create();
end;

function TCtlSenzaToken_Wiring.SetReference(Target, Value: TObject; const Name: string): Boolean;
begin
  Result := False;
end;

function TCtlSenzaToken_Wiring.SetValue(Target: TObject; const Name, Text: string): Boolean;
begin
  Result := False;
end;

function TCtlSenzaToken_Wiring.ControllerClass: TPspControllerClass;
begin
  Result := TCtlSenzaToken;
end;

type
  TCtlTutto_Wiring = class(TPspWiring)
  public
    function TypeName: string; override;
    function Kind: TPspWiringKind; override;
    function Lineage: string; override;
    function Properties: string; override;
    function NewObject(Session: TPspDbSession): TObject; override;
    function SetReference(Target, Value: TObject; const Name: string): Boolean; override;
    function SetValue(Target: TObject; const Name, Text: string): Boolean; override;
    function ControllerClass: TPspControllerClass; override;
  end;

function TCtlTutto_Wiring.TypeName: string;
begin
  Result := 'TCtlTutto';
end;

function TCtlTutto_Wiring.Kind: TPspWiringKind;
begin
  Result := wkController;
end;

function TCtlTutto_Wiring.Lineage: string;
begin
  Result := ' tctltutto tpspcontroller ';
end;

function TCtlTutto_Wiring.Properties: string;
begin
  Result := '';
end;

function TCtlTutto_Wiring.NewObject(Session: TPspDbSession): TObject;
begin
  Result := TCtlTutto.Create();
end;

function TCtlTutto_Wiring.SetReference(Target, Value: TObject; const Name: string): Boolean;
begin
  Result := False;
end;

function TCtlTutto_Wiring.SetValue(Target: TObject; const Name, Text: string): Boolean;
begin
  Result := False;
end;

function TCtlTutto_Wiring.ControllerClass: TPspControllerClass;
begin
  Result := TCtlTutto;
end;

type
  TCtlAiuti_Wiring = class(TPspWiring)
  public
    function TypeName: string; override;
    function Kind: TPspWiringKind; override;
    function Lineage: string; override;
    function Properties: string; override;
    function NewObject(Session: TPspDbSession): TObject; override;
    function SetReference(Target, Value: TObject; const Name: string): Boolean; override;
    function SetValue(Target: TObject; const Name, Text: string): Boolean; override;
    function ControllerClass: TPspControllerClass; override;
  end;

function TCtlAiuti_Wiring.TypeName: string;
begin
  Result := 'TCtlAiuti';
end;

function TCtlAiuti_Wiring.Kind: TPspWiringKind;
begin
  Result := wkController;
end;

function TCtlAiuti_Wiring.Lineage: string;
begin
  Result := ' tctlaiuti tpspcontroller ';
end;

function TCtlAiuti_Wiring.Properties: string;
begin
  Result := '';
end;

function TCtlAiuti_Wiring.NewObject(Session: TPspDbSession): TObject;
begin
  Result := TCtlAiuti.Create();
end;

function TCtlAiuti_Wiring.SetReference(Target, Value: TObject; const Name: string): Boolean;
begin
  Result := False;
end;

function TCtlAiuti_Wiring.SetValue(Target: TObject; const Name, Text: string): Boolean;
begin
  Result := False;
end;

function TCtlAiuti_Wiring.ControllerClass: TPspControllerClass;
begin
  Result := TCtlAiuti;
end;

type
  TGuardiaProva_Wiring = class(TPspWiring)
  public
    function TypeName: string; override;
    function Kind: TPspWiringKind; override;
    function Lineage: string; override;
    function Properties: string; override;
    function NewObject(Session: TPspDbSession): TObject; override;
    function SetReference(Target, Value: TObject; const Name: string): Boolean; override;
    function SetValue(Target: TObject; const Name, Text: string): Boolean; override;
    function InterceptorClass: TPspInterceptorClass; override;
  end;

function TGuardiaProva_Wiring.TypeName: string;
begin
  Result := 'TGuardiaProva';
end;

function TGuardiaProva_Wiring.Kind: TPspWiringKind;
begin
  Result := wkInterceptor;
end;

function TGuardiaProva_Wiring.Lineage: string;
begin
  Result := ' tguardiaprova tpspinterceptor ';
end;

function TGuardiaProva_Wiring.Properties: string;
begin
  Result := '';
end;

function TGuardiaProva_Wiring.NewObject(Session: TPspDbSession): TObject;
begin
  Result := TGuardiaProva.Create();
end;

function TGuardiaProva_Wiring.SetReference(Target, Value: TObject; const Name: string): Boolean;
begin
  Result := False;
end;

function TGuardiaProva_Wiring.SetValue(Target: TObject; const Name, Text: string): Boolean;
begin
  Result := False;
end;

function TGuardiaProva_Wiring.InterceptorClass: TPspInterceptorClass;
begin
  Result := TGuardiaProva;
end;

type
  TGuardiaZona_Wiring = class(TPspWiring)
  public
    function TypeName: string; override;
    function Kind: TPspWiringKind; override;
    function Lineage: string; override;
    function Properties: string; override;
    function NewObject(Session: TPspDbSession): TObject; override;
    function SetReference(Target, Value: TObject; const Name: string): Boolean; override;
    function SetValue(Target: TObject; const Name, Text: string): Boolean; override;
    function InterceptorClass: TPspInterceptorClass; override;
  end;

function TGuardiaZona_Wiring.TypeName: string;
begin
  Result := 'TGuardiaZona';
end;

function TGuardiaZona_Wiring.Kind: TPspWiringKind;
begin
  Result := wkInterceptor;
end;

function TGuardiaZona_Wiring.Lineage: string;
begin
  Result := ' tguardiazona tpspinterceptor ';
end;

function TGuardiaZona_Wiring.Properties: string;
begin
  Result := '';
end;

function TGuardiaZona_Wiring.NewObject(Session: TPspDbSession): TObject;
begin
  Result := TGuardiaZona.Create();
end;

function TGuardiaZona_Wiring.SetReference(Target, Value: TObject; const Name: string): Boolean;
begin
  Result := False;
end;

function TGuardiaZona_Wiring.SetValue(Target: TObject; const Name, Text: string): Boolean;
begin
  Result := False;
end;

function TGuardiaZona_Wiring.InterceptorClass: TPspInterceptorClass;
begin
  Result := TGuardiaZona;
end;

type
  TDaoProva_Wiring = class(TPspWiring)
  public
    function TypeName: string; override;
    function Kind: TPspWiringKind; override;
    function Lineage: string; override;
    function Properties: string; override;
    function NewObject(Session: TPspDbSession): TObject; override;
    function SetReference(Target, Value: TObject; const Name: string): Boolean; override;
    function SetValue(Target: TObject; const Name, Text: string): Boolean; override;
  end;

function TDaoProva_Wiring.TypeName: string;
begin
  Result := 'TDaoProva';
end;

function TDaoProva_Wiring.Kind: TPspWiringKind;
begin
  Result := wkDao;
end;

function TDaoProva_Wiring.Lineage: string;
begin
  Result := ' tdaoprova tpspdao ';
end;

function TDaoProva_Wiring.Properties: string;
begin
  Result := '';
end;

function TDaoProva_Wiring.NewObject(Session: TPspDbSession): TObject;
begin
  Result := TDaoProva.Create(Session);
end;

function TDaoProva_Wiring.SetReference(Target, Value: TObject; const Name: string): Boolean;
begin
  Result := False;
end;

function TDaoProva_Wiring.SetValue(Target: TObject; const Name, Text: string): Boolean;
begin
  Result := False;
end;

type
  TCtlAzioni_Wiring = class(TPspWiring)
  public
    function TypeName: string; override;
    function Kind: TPspWiringKind; override;
    function Lineage: string; override;
    function Properties: string; override;
    function NewObject(Session: TPspDbSession): TObject; override;
    function SetReference(Target, Value: TObject; const Name: string): Boolean; override;
    function SetValue(Target: TObject; const Name, Text: string): Boolean; override;
    function ControllerClass: TPspControllerClass; override;
  end;

function TCtlAzioni_Wiring.TypeName: string;
begin
  Result := 'TCtlAzioni';
end;

function TCtlAzioni_Wiring.Kind: TPspWiringKind;
begin
  Result := wkController;
end;

function TCtlAzioni_Wiring.Lineage: string;
begin
  Result := ' tctlazioni tpspcontroller ';
end;

function TCtlAzioni_Wiring.Properties: string;
begin
  Result := '';
end;

function TCtlAzioni_Wiring.NewObject(Session: TPspDbSession): TObject;
begin
  Result := TCtlAzioni.Create();
end;

function TCtlAzioni_Wiring.SetReference(Target, Value: TObject; const Name: string): Boolean;
begin
  Result := False;
end;

function TCtlAzioni_Wiring.SetValue(Target: TObject; const Name, Text: string): Boolean;
begin
  Result := False;
end;

function TCtlAzioni_Wiring.ControllerClass: TPspControllerClass;
begin
  Result := TCtlAzioni;
end;

type
  TCtlAzioniChiuse_Wiring = class(TPspWiring)
  public
    function TypeName: string; override;
    function Kind: TPspWiringKind; override;
    function Lineage: string; override;
    function Properties: string; override;
    function NewObject(Session: TPspDbSession): TObject; override;
    function SetReference(Target, Value: TObject; const Name: string): Boolean; override;
    function SetValue(Target: TObject; const Name, Text: string): Boolean; override;
    function ControllerClass: TPspControllerClass; override;
  end;

function TCtlAzioniChiuse_Wiring.TypeName: string;
begin
  Result := 'TCtlAzioniChiuse';
end;

function TCtlAzioniChiuse_Wiring.Kind: TPspWiringKind;
begin
  Result := wkController;
end;

function TCtlAzioniChiuse_Wiring.Lineage: string;
begin
  Result := ' tctlazionichiuse tctlazioni tpspcontroller ';
end;

function TCtlAzioniChiuse_Wiring.Properties: string;
begin
  Result := '';
end;

function TCtlAzioniChiuse_Wiring.NewObject(Session: TPspDbSession): TObject;
begin
  Result := TCtlAzioniChiuse.Create();
end;

function TCtlAzioniChiuse_Wiring.SetReference(Target, Value: TObject; const Name: string): Boolean;
begin
  Result := False;
end;

function TCtlAzioniChiuse_Wiring.SetValue(Target: TObject; const Name, Text: string): Boolean;
begin
  Result := False;
end;

function TCtlAzioniChiuse_Wiring.ControllerClass: TPspControllerClass;
begin
  Result := TCtlAzioniChiuse;
end;

type
  TErroriDiProva_Wiring = class(TPspWiring)
  public
    function TypeName: string; override;
    function Kind: TPspWiringKind; override;
    function Lineage: string; override;
    function Properties: string; override;
    function NewObject(Session: TPspDbSession): TObject; override;
    function SetReference(Target, Value: TObject; const Name: string): Boolean; override;
    function SetValue(Target: TObject; const Name, Text: string): Boolean; override;
    function ErrorHandlerClass: TPspErrorHandlerClass; override;
  end;

function TErroriDiProva_Wiring.TypeName: string;
begin
  Result := 'TErroriDiProva';
end;

function TErroriDiProva_Wiring.Kind: TPspWiringKind;
begin
  Result := wkErrorHandler;
end;

function TErroriDiProva_Wiring.Lineage: string;
begin
  Result := ' terroridiprova tpsperrorhandler ';
end;

function TErroriDiProva_Wiring.Properties: string;
begin
  Result := '';
end;

function TErroriDiProva_Wiring.NewObject(Session: TPspDbSession): TObject;
begin
  Result := TErroriDiProva.Create();
end;

function TErroriDiProva_Wiring.SetReference(Target, Value: TObject; const Name: string): Boolean;
begin
  Result := False;
end;

function TErroriDiProva_Wiring.SetValue(Target: TObject; const Name, Text: string): Boolean;
begin
  Result := False;
end;

function TErroriDiProva_Wiring.ErrorHandlerClass: TPspErrorHandlerClass;
begin
  Result := TErroriDiProva;
end;

type
  TContatoreProva_Wiring = class(TPspWiring)
  public
    function TypeName: string; override;
    function Kind: TPspWiringKind; override;
    function Lineage: string; override;
    function Properties: string; override;
    function NewObject(Session: TPspDbSession): TObject; override;
    function SetReference(Target, Value: TObject; const Name: string): Boolean; override;
    function SetValue(Target: TObject; const Name, Text: string): Boolean; override;
  end;

function TContatoreProva_Wiring.TypeName: string;
begin
  Result := 'TContatoreProva';
end;

function TContatoreProva_Wiring.Kind: TPspWiringKind;
begin
  Result := wkService;
end;

function TContatoreProva_Wiring.Lineage: string;
begin
  Result := ' tcontatoreprova tpspservice ';
end;

function TContatoreProva_Wiring.Properties: string;
begin
  Result := 'Nome=text' + #10 + 'Passo=integer' + #10 + 'Attivo=boolean' + #10 + 'Peso=float' + #10 + '';
end;

function TContatoreProva_Wiring.NewObject(Session: TPspDbSession): TObject;
begin
  Result := TContatoreProva.Create();
end;

function TContatoreProva_Wiring.SetReference(Target, Value: TObject; const Name: string): Boolean;
begin
  Result := False;
end;

function TContatoreProva_Wiring.SetValue(Target: TObject; const Name, Text: string): Boolean;
begin
  Result := True;
  case Name of
    'nome': TContatoreProva(Target).Nome := Text;
    'passo': TContatoreProva(Target).Passo := Int(PspWiringInteger(Text));
    'attivo': TContatoreProva(Target).Attivo := PspWiringBoolean(Text);
    'peso': TContatoreProva(Target).Peso := PspWiringFloat(Text);
  else
    Result := False;
  end;
end;

type
  TContatoreDoppio_Wiring = class(TPspWiring)
  public
    function TypeName: string; override;
    function Kind: TPspWiringKind; override;
    function Lineage: string; override;
    function Properties: string; override;
    function NewObject(Session: TPspDbSession): TObject; override;
    function SetReference(Target, Value: TObject; const Name: string): Boolean; override;
    function SetValue(Target: TObject; const Name, Text: string): Boolean; override;
  end;

function TContatoreDoppio_Wiring.TypeName: string;
begin
  Result := 'TContatoreDoppio';
end;

function TContatoreDoppio_Wiring.Kind: TPspWiringKind;
begin
  Result := wkService;
end;

function TContatoreDoppio_Wiring.Lineage: string;
begin
  Result := ' tcontatoredoppio tcontatoreprova tpspservice ';
end;

function TContatoreDoppio_Wiring.Properties: string;
begin
  Result := 'Nome=text' + #10 + 'Passo=integer' + #10 + 'Attivo=boolean' + #10 + 'Peso=float' + #10 + '';
end;

function TContatoreDoppio_Wiring.NewObject(Session: TPspDbSession): TObject;
begin
  Result := TContatoreDoppio.Create();
end;

function TContatoreDoppio_Wiring.SetReference(Target, Value: TObject; const Name: string): Boolean;
begin
  Result := False;
end;

function TContatoreDoppio_Wiring.SetValue(Target: TObject; const Name, Text: string): Boolean;
begin
  Result := True;
  case Name of
    'nome': TContatoreDoppio(Target).Nome := Text;
    'passo': TContatoreDoppio(Target).Passo := Int(PspWiringInteger(Text));
    'attivo': TContatoreDoppio(Target).Attivo := PspWiringBoolean(Text);
    'peso': TContatoreDoppio(Target).Peso := PspWiringFloat(Text);
  else
    Result := False;
  end;
end;

type
  TContatoreLegato_Wiring = class(TPspWiring)
  public
    function TypeName: string; override;
    function Kind: TPspWiringKind; override;
    function Lineage: string; override;
    function Properties: string; override;
    function NewObject(Session: TPspDbSession): TObject; override;
    function SetReference(Target, Value: TObject; const Name: string): Boolean; override;
    function SetValue(Target: TObject; const Name, Text: string): Boolean; override;
  end;

function TContatoreLegato_Wiring.TypeName: string;
begin
  Result := 'TContatoreLegato';
end;

function TContatoreLegato_Wiring.Kind: TPspWiringKind;
begin
  Result := wkService;
end;

function TContatoreLegato_Wiring.Lineage: string;
begin
  Result := ' tcontatorelegato tcontatoreprova tpspservice ';
end;

function TContatoreLegato_Wiring.Properties: string;
begin
  Result := 'Archivio=object:TArchivioProva' + #10 + 'Nome=text' + #10 + 'Passo=integer' + #10 + 'Attivo=boolean' + #10 + 'Peso=float' + #10 + '';
end;

function TContatoreLegato_Wiring.NewObject(Session: TPspDbSession): TObject;
begin
  Result := TContatoreLegato.Create();
end;

function TContatoreLegato_Wiring.SetReference(Target, Value: TObject; const Name: string): Boolean;
begin
  Result := True;
  case Name of
    'archivio': TContatoreLegato(Target).Archivio := TArchivioProva(Value);
  else
    Result := False;
  end;
end;

function TContatoreLegato_Wiring.SetValue(Target: TObject; const Name, Text: string): Boolean;
begin
  Result := True;
  case Name of
    'nome': TContatoreLegato(Target).Nome := Text;
    'passo': TContatoreLegato(Target).Passo := Int(PspWiringInteger(Text));
    'attivo': TContatoreLegato(Target).Attivo := PspWiringBoolean(Text);
    'peso': TContatoreLegato(Target).Peso := PspWiringFloat(Text);
  else
    Result := False;
  end;
end;

type
  TArchivioProva_Wiring = class(TPspWiring)
  public
    function TypeName: string; override;
    function Kind: TPspWiringKind; override;
    function Lineage: string; override;
    function Properties: string; override;
    function NewObject(Session: TPspDbSession): TObject; override;
    function SetReference(Target, Value: TObject; const Name: string): Boolean; override;
    function SetValue(Target: TObject; const Name, Text: string): Boolean; override;
  end;

function TArchivioProva_Wiring.TypeName: string;
begin
  Result := 'TArchivioProva';
end;

function TArchivioProva_Wiring.Kind: TPspWiringKind;
begin
  Result := wkService;
end;

function TArchivioProva_Wiring.Lineage: string;
begin
  Result := ' tarchivioprova tpspservice ';
end;

function TArchivioProva_Wiring.Properties: string;
begin
  Result := 'Dao=object:TDaoProva' + #10 + 'Contatore=object:TContatoreProva' + #10 + '';
end;

function TArchivioProva_Wiring.NewObject(Session: TPspDbSession): TObject;
begin
  Result := TArchivioProva.Create();
end;

function TArchivioProva_Wiring.SetReference(Target, Value: TObject; const Name: string): Boolean;
begin
  Result := True;
  case Name of
    'dao': TArchivioProva(Target).Dao := TDaoProva(Value);
    'contatore': TArchivioProva(Target).Contatore := TContatoreProva(Value);
  else
    Result := False;
  end;
end;

function TArchivioProva_Wiring.SetValue(Target: TObject; const Name, Text: string): Boolean;
begin
  Result := False;
end;

type
  TCtlIniettato_Wiring = class(TPspWiring)
  public
    function TypeName: string; override;
    function Kind: TPspWiringKind; override;
    function Lineage: string; override;
    function Properties: string; override;
    function NewObject(Session: TPspDbSession): TObject; override;
    function SetReference(Target, Value: TObject; const Name: string): Boolean; override;
    function SetValue(Target: TObject; const Name, Text: string): Boolean; override;
    function ControllerClass: TPspControllerClass; override;
  end;

function TCtlIniettato_Wiring.TypeName: string;
begin
  Result := 'TCtlIniettato';
end;

function TCtlIniettato_Wiring.Kind: TPspWiringKind;
begin
  Result := wkController;
end;

function TCtlIniettato_Wiring.Lineage: string;
begin
  Result := ' tctliniettato tpspcontroller ';
end;

function TCtlIniettato_Wiring.Properties: string;
begin
  Result := 'Dao=object:TDaoProva' + #10 + 'Contatore=object:TContatoreProva' + #10 + 'Archivio=object:TArchivioProva' + #10 + '';
end;

function TCtlIniettato_Wiring.NewObject(Session: TPspDbSession): TObject;
begin
  Result := TCtlIniettato.Create();
end;

function TCtlIniettato_Wiring.SetReference(Target, Value: TObject; const Name: string): Boolean;
begin
  Result := True;
  case Name of
    'dao': TCtlIniettato(Target).Dao := TDaoProva(Value);
    'contatore': TCtlIniettato(Target).Contatore := TContatoreProva(Value);
    'archivio': TCtlIniettato(Target).Archivio := TArchivioProva(Value);
  else
    Result := False;
  end;
end;

function TCtlIniettato_Wiring.SetValue(Target: TObject; const Name, Text: string): Boolean;
begin
  Result := False;
end;

function TCtlIniettato_Wiring.ControllerClass: TPspControllerClass;
begin
  Result := TCtlIniettato;
end;

type
  TGuardiaIniettata_Wiring = class(TPspWiring)
  public
    function TypeName: string; override;
    function Kind: TPspWiringKind; override;
    function Lineage: string; override;
    function Properties: string; override;
    function NewObject(Session: TPspDbSession): TObject; override;
    function SetReference(Target, Value: TObject; const Name: string): Boolean; override;
    function SetValue(Target: TObject; const Name, Text: string): Boolean; override;
    function InterceptorClass: TPspInterceptorClass; override;
  end;

function TGuardiaIniettata_Wiring.TypeName: string;
begin
  Result := 'TGuardiaIniettata';
end;

function TGuardiaIniettata_Wiring.Kind: TPspWiringKind;
begin
  Result := wkInterceptor;
end;

function TGuardiaIniettata_Wiring.Lineage: string;
begin
  Result := ' tguardiainiettata tpspinterceptor ';
end;

function TGuardiaIniettata_Wiring.Properties: string;
begin
  Result := 'Contatore=object:TContatoreProva' + #10 + 'Archivio=object:TArchivioProva' + #10 + '';
end;

function TGuardiaIniettata_Wiring.NewObject(Session: TPspDbSession): TObject;
begin
  Result := TGuardiaIniettata.Create();
end;

function TGuardiaIniettata_Wiring.SetReference(Target, Value: TObject; const Name: string): Boolean;
begin
  Result := True;
  case Name of
    'contatore': TGuardiaIniettata(Target).Contatore := TContatoreProva(Value);
    'archivio': TGuardiaIniettata(Target).Archivio := TArchivioProva(Value);
  else
    Result := False;
  end;
end;

function TGuardiaIniettata_Wiring.SetValue(Target: TObject; const Name, Text: string): Boolean;
begin
  Result := False;
end;

function TGuardiaIniettata_Wiring.InterceptorClass: TPspInterceptorClass;
begin
  Result := TGuardiaIniettata;
end;

initialization
  PspBeans().Provide(TDatiDiProva_Class.Create());
  PspBeans().Provide(TDateDiProva_Class.Create());
  PspBeans().ProvideActions(TCtlAzioni_Actions.Create());
  PspBeans().ProvideActions(TCtlAzioniChiuse_Actions.Create());
  PspBeans().ProvideWiring(TCtlProva_Wiring.Create());
  PspBeans().ProvideWiring(TCtlSoloGet_Wiring.Create());
  PspBeans().ProvideWiring(TCtlSenzaToken_Wiring.Create());
  PspBeans().ProvideWiring(TCtlTutto_Wiring.Create());
  PspBeans().ProvideWiring(TCtlAiuti_Wiring.Create());
  PspBeans().ProvideWiring(TGuardiaProva_Wiring.Create());
  PspBeans().ProvideWiring(TGuardiaZona_Wiring.Create());
  PspBeans().ProvideWiring(TDaoProva_Wiring.Create());
  PspBeans().ProvideWiring(TCtlAzioni_Wiring.Create());
  PspBeans().ProvideWiring(TCtlAzioniChiuse_Wiring.Create());
  PspBeans().ProvideWiring(TErroriDiProva_Wiring.Create());
  PspBeans().ProvideWiring(TContatoreProva_Wiring.Create());
  PspBeans().ProvideWiring(TContatoreDoppio_Wiring.Create());
  PspBeans().ProvideWiring(TContatoreLegato_Wiring.Create());
  PspBeans().ProvideWiring(TArchivioProva_Wiring.Create());
  PspBeans().ProvideWiring(TCtlIniettato_Wiring.Create());
  PspBeans().ProvideWiring(TGuardiaIniettata_Wiring.Create());

end.
