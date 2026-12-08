unit NotaController;

{ /nota/{id} : un appunto (GET); il suo modulo lo toglie (POST). }

{$mode objfpc}{$H+}

interface

uses
  BaseController;

type
  TNotaController = class(TSiteController)
  protected
    procedure Get; override;
    procedure Post; override;
  end;

implementation

uses
  SysUtils, NotaModel, NotaDao;

procedure TNotaController.Get;
var
  Note: TNotaDao;
  Trovata: Boolean;
begin
  Note := TNotaDao.Create(Db);
  try
    { {id} dell'indirizzo si legge come un parametro; la vista troverà l'oggetto col nome «Nota» }
    Trovata := Note.Trova(StrToIntDef(QueryString('id'), 0), TNota(Bean('Nota')));
  finally
    Note.Free;
  end;
  if Trovata then
    Mostra(TNota(Bean('Nota')).Titolo, 'nota')
  else
    NonTrovata;
end;

procedure TNotaController.Post;
var
  Note: TNotaDao;
  Tolta: Boolean;
begin
  Note := TNotaDao.Create(Db);
  try
    Tolta := Note.Togli(StrToIntDef(QueryString('id'), 0));
  finally
    Note.Free;
  end;
  if not Tolta then
  begin
    NonTrovata;
    Exit;
  end;
  Flash('avviso', 'Appunto tolto.');
  Redirect('/');
end;

end.
