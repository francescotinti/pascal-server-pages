{ Scritta da pspbeans: non modificarla a mano, si rifà a ogni build.
  Collega alle pagine le classi del sito che derivano da TPspBean (vedi pspbean.pas). }
unit testactionsgen;

interface

implementation

uses
  SysUtils, Generics.Collections, DateUtils, pspscript, pspdate, pspbean, testcontrollers;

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

initialization
  PspBeans().Provide(TDatiDiProva_Class.Create());
  PspBeans().Provide(TDateDiProva_Class.Create());
  PspBeans().ProvideActions(TCtlAzioni_Actions.Create());
  PspBeans().ProvideActions(TCtlAzioniChiuse_Actions.Create());

end.
