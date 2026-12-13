{ /nota/(id) : un appunto (GET); il suo modulo lo toglie (POST). }
unit notacontroller;

interface

uses
  SysUtils, pspbean, pspscript, basecontroller, notamodel, notadao;

type
  TNotaController = class(TSiteController)
  protected
    function IdChiesto: Int;
    procedure Get; override;
    procedure Post; override;
  end;

implementation

{ Il parametro (id) dell'indirizzo si legge come un parametro qualunque; 0 se non è un numero. }
function TNotaController.IdChiesto: Int;
var
  Numero: Int64;
begin
  Numero := 0;
  if not PspParseInteger(QueryString('id'), Numero) or (Numero < 0) or (Numero > 2147483647) then
    Numero := 0;
  Result := Int(Numero);
end;

procedure TNotaController.Get;
var
  Note: TNotaDao;
  UnaNota: TNota;
begin
  Note := TNotaDao.Create(Db());
  { la vista troverà l'oggetto col nome «Nota» }
  UnaNota := TNota(Bean('Nota'));
  if Note.Trova(IdChiesto(), UnaNota) then
    Mostra(UnaNota.Titolo, 'nota')
  else
    NonTrovata();
end;

procedure TNotaController.Post;
var
  Note: TNotaDao;
begin
  Note := TNotaDao.Create(Db());
  if not Note.Togli(IdChiesto()) then
  begin
    NonTrovata();
    Exit;
  end;
  Flash('avviso', 'Appunto tolto.');
  Redirect('/');
end;

end.
