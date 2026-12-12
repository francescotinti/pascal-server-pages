{ Scritta da pspbeans: non modificarla a mano, si rifà a ogni build.
  Collega alle pagine le classi del sito che derivano da TPspBean (vedi pspbean.pas). }
unit testactionsgen;

interface

implementation

uses
  SysUtils, Generics.Collections, pspscript, pspbean, testcontrollers;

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
  Result := (Pos(' ', Action) < 0) and (Pos(' ' + Action + ' ', ' elenco scheda salva togli cerca ') >= 0);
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
  Result := (Pos(' ', Action) < 0) and (Pos(' ' + Action + ' ', ' elenco scheda salva togli cerca ') >= 0);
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
  else
    PspBeanNoMember('TCtlAzioniChiuse', Action);
  end;
end;

initialization
  PspBeans().ProvideActions(TCtlAzioni_Actions.Create());
  PspBeans().ProvideActions(TCtlAzioniChiuse_Actions.Create());

end.
