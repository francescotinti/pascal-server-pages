{ /hello : un saluto in testo semplice. Con ?name=Amy saluta Amy. }
unit hellocontroller;

interface

uses
  pspbean;

type
  THelloController = class(TPspController)
  protected
    procedure Get; override;
  end;

implementation

procedure THelloController.Get;
var
  Name: string;
begin
  Name := QueryString('name');
  if Name = '' then
    Name := 'World';
  { testo semplice: il browser non lo legge come HTML, quindi il nome si scrive com'è }
  ContentType('text/plain; charset=utf-8');
  Write('Hello ' + Name + '!');
end;

end.
