{ Scritta da pspbeans: non modificarla a mano, si rifà a ogni build.
  Collega alle pagine le classi del sito che derivano da TPspBean (vedi pspbean.pas). }
unit starterbeans;

interface

implementation

uses
  SysUtils, Generics.Collections, DateUtils, pspscript, pspdate, pspdb, pspbean, hellocontroller;

function THelloController_Create(Session: TPspDbSession): TObject;
begin
  Result := THelloController.Create();
end;

procedure THelloController_Assign(Target, Value: TObject; Index: Int);
begin
end;

type
  THelloController_Wiring = class(TPspWiring)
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

function THelloController_Wiring.TypeName: string;
begin
  Result := 'THelloController';
end;

function THelloController_Wiring.Kind: TPspWiringKind;
begin
  Result := wkController;
end;

function THelloController_Wiring.Lineage: string;
begin
  Result := ' thellocontroller tpspcontroller ';
end;

function THelloController_Wiring.Properties: string;
begin
  Result := '';
end;

function THelloController_Wiring.Creator: TPspCreateFunction;
begin
  Result := @THelloController_Create;
end;

function THelloController_Wiring.Setter: TPspAssignProcedure;
begin
  Result := @THelloController_Assign;
end;

function THelloController_Wiring.SetValue(Target: TObject; const Name, Text: string): Boolean;
begin
  Result := False;
end;

function THelloController_Wiring.ControllerClass: TPspControllerClass;
begin
  Result := THelloController;
end;

initialization
  PspBeans().ProvideWiring(THelloController_Wiring.Create());

end.
