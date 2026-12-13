{ / : l'elenco degli appunti (GET) e il modulo per aggiungerne uno (POST). }
unit homecontroller;

interface

uses
  SysUtils, pspbean, pspform, basecontroller, notadao;

type
  THomeController = class(TSiteController)
  private
    procedure MostraElenco;
  protected
    procedure Get; override;
    { chiamata solo se il modulo porta il token giusto: altrimenti 403 }
    procedure Post; override;
  end;

implementation

procedure THomeController.MostraElenco;
var
  Note: TNotaDao;
begin
  Note := TNotaDao.Create(Db());
  Note.Elenco(Pagina());
  Mostra('Appunti', 'home');
end;

procedure THomeController.Get;
begin
  MostraElenco();
end;

procedure THomeController.Post;
var
  Modulo: TPspForm;
  Note: TNotaDao;
  Id: Int;
begin
  Modulo := TPspForm(Bean('Modulo'));
  Modulo.Bind(['titolo', 'testo']);
  Modulo.Required('titolo', 'Scrivi un titolo.');
  if Length(Modulo.Value('titolo')) > 100 then
    Modulo.Reject('titolo', 'Al massimo 100 caratteri.');
  if Length(Modulo.Value('testo')) > 5000 then
    Modulo.Reject('testo', 'Al massimo 5000 caratteri.');
  if not Modulo.Valid() then
  begin
    { la stessa pagina, con ciò che era stato scritto e gli errori accanto ai campi }
    MostraElenco();
    Exit;
  end;
  Note := TNotaDao.Create(Db());
  Id := Note.Crea(Trim(Modulo.Value('titolo')), Modulo.Value('testo'));
  { dopo un POST riuscito si reindirizza: ricaricare la pagina non ripete l'invio }
  Flash('avviso', 'Appunto salvato.');
  Redirect('/nota/' + IntToStr(Id));
end;

end.
