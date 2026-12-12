{ Ogni indirizzo che nessun altro controller prende: 404, con qualunque metodo. }
unit nontrovatacontroller;

interface

uses
  basecontroller;

type
  TNonTrovataController = class(TOfficinaController)
  public
    procedure Handle; override;
  end;

implementation

procedure TNonTrovataController.Handle;
begin
  NonTrovata();
end;

end.
