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
begin
  Note.Elenco(Pagina());
  Mostra('Appunti', 'home');
end;

procedure THomeController.Get;
begin
  { il modulo vuoto: le regole servono solo a disegnare le caselle }
  TPspForm(Bean('Modulo')).PrepareAs('note');
  MostraElenco();
end;

procedure THomeController.Post;
var
  Modulo: TPspForm;
  Id: Int;
begin
  Modulo := TPspForm(Bean('Modulo'));
  { le regole sono nel file del sito (context.xml, le regole di nome note): prende dalla richiesta
    i campi che nominano e li controlla }
  if not Modulo.ValidateAs('note') then
  begin
    { la stessa pagina, con ciò che era stato scritto e gli errori accanto ai campi }
    MostraElenco();
    Exit;
  end;
  Id := Note.Crea(Trim(Modulo.Value('titolo')), Modulo.Value('testo'));
  { dopo un POST riuscito si reindirizza: ricaricare la pagina non ripete l'invio }
  Flash('avviso', 'Appunto salvato.');
  Redirect('/nota/' + IntToStr(Id));
end;

end.
