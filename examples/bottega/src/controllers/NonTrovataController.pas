unit NonTrovataController;

{ Ogni indirizzo che nessun altro controller prende: 404, con qualunque metodo. }

{$mode objfpc}{$H+}

interface

uses
  BaseController;

type
  TNonTrovataController = class(TBottegaController)
  public
    procedure Handle; override;
  end;

implementation

procedure TNonTrovataController.Handle;
begin
  NonTrovata;
end;

end.
