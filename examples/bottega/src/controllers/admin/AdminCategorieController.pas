unit AdminCategorieController;

{ GET /admin/categorie: l'elenco, nell'ordine del menu, col modulo per crearne una; POST crea o
  sposta. GET /admin/categorie/{id}: il modulo di una categoria; POST la salva o la toglie. }

{$mode objfpc}{$H+}

interface

uses
  pspform, BaseController, AdminController;

type
  TAdminCategorieController = class(TAdminController)
  private
    procedure MostraElenco;
  protected
    procedure Get; override;
    procedure Post; override;
  end;

  TAdminCategoriaController = class(TAdminController)
  protected
    procedure Get; override;
    procedure Post; override;
  end;

implementation

uses
  SysUtils, pspengine, ModelBase, CategoriaModel;

const
  SLUG_SBAGLIATO = 'Da 2 a 40 fra minuscole, cifre e trattini; non una parola già usata dal sito (admin, carrello…).';
  SLUG_DOPPIO = 'Un’altra categoria ha già questo indirizzo.';

{ Nome, slug e descrizione dal modulo, controllati. Uno slug lasciato vuoto viene dal nome. }
function Controlla(Dati: TPspForm): Boolean;
begin
  Dati.Bind(['nome', 'slug', 'descrizione']);
  Dati.Required('nome', 'Scrivi il nome.');
  Dati.MaxLength('nome', 60, 'Al massimo 60 caratteri.');
  Dati.MaxLength('descrizione', 300, 'Al massimo 300 caratteri.');
  if Dati.Value('slug') = '' then
    Dati.SetValue('slug', PspUrlSlug(Dati.Value('nome')));
  if not SlugCategoriaValido(Dati.Value('slug')) then
    Dati.Reject('slug', SLUG_SBAGLIATO);
  Result := Dati.Valid;
end;

procedure TAdminCategorieController.MostraElenco;
var
  Dati: TPspForm;
  Indice: Integer;
begin
  Dati := TPspForm(Bean('Modulo'));
  Categorie.Carica(Sito);
  { quanti prodotti ha ognuna: una categoria piena non si toglie }
  for Indice := 0 to Sito.Categorie - 1 do
    Dati.SetValue('prodotti-' + IntToStr(Sito.Categoria(Indice).Id), IntToStr(Prodotti.DellaCategoria(Sito.Categoria(Indice).Id)));
  Mostra('Categorie', 'admin/categorie');
end;

procedure TAdminCategorieController.Get;
begin
  MostraElenco;
end;

procedure TAdminCategorieController.Post;
var
  Dati: TPspForm;
  Azione: string;
  Id: Integer;
begin
  Dati := TPspForm(Bean('Modulo'));
  Azione := Form('azione');
  if (Azione = 'su') or (Azione = 'giu') then
  begin
    Id := 0;
    if Length(Form('id')) <= 9 then
      Id := StrToIntDef(Form('id'), 0);
    if Categorie.Sposta(Id, Azione = 'su') then
      Registra('categoria.spostata', IntToStr(Id), Azione);
    Redirect('/admin/categorie');
    Exit;
  end;
  if Controlla(Dati) and (Categorie.Crea(Dati.Value('nome'), Dati.Value('slug'), Dati.Value('descrizione')) = 0) then
    Dati.Reject('slug', SLUG_DOPPIO);
  if not Dati.Valid then
  begin
    MostraElenco;
    Exit;
  end;
  Registra('categoria.creata', Dati.Value('nome'), '/categoria/' + Dati.Value('slug'));
  Flash('avviso', 'Categoria creata: è in fondo al menu.');
  Redirect('/admin/categorie');
end;

procedure TAdminCategoriaController.Get;
var
  Dati: TPspForm;
  Categoria: TCategoria;
begin
  Dati := TPspForm(Bean('Modulo'));
  Categoria := TCategoria.Create;
  try
    if not Categorie.Trova(Intero('id', 0), Categoria) then
    begin
      NonTrovata;
      Exit;
    end;
    Dati.SetValue('id', IntToStr(Categoria.Id));
    Dati.SetValue('nome', Categoria.Nome);
    Dati.SetValue('slug', Categoria.Slug);
    Dati.SetValue('descrizione', Categoria.Descrizione);
    Dati.SetValue('prodotti', IntToStr(Prodotti.DellaCategoria(Categoria.Id)));
    Mostra('Categoria ' + Categoria.Nome, 'admin/categoria');
  finally
    Categoria.Free;
  end;
end;

procedure TAdminCategoriaController.Post;
var
  Dati: TPspForm;
  Categoria: TCategoria;
  SlugDiPrima: string;
begin
  Dati := TPspForm(Bean('Modulo'));
  Categoria := TCategoria.Create;
  try
    if not Categorie.Trova(Intero('id', 0), Categoria) then
    begin
      NonTrovata;
      Exit;
    end;
    if Form('azione') = 'togli' then
    begin
      if Categorie.Togli(Categoria.Id) then
      begin
        Registra('categoria.tolta', Categoria.Nome, '');
        Flash('avviso', 'Categoria «' + Categoria.Nome + '» tolta.');
        Redirect('/admin/categorie');
      end
      else
      begin
        Flash('avviso', 'Una categoria si toglie solo quando è vuota: sposta prima i suoi prodotti.');
        Redirect('/admin/categorie/' + IntToStr(Categoria.Id));
      end;
      Exit;
    end;
    SlugDiPrima := Categoria.Slug;
    if Controlla(Dati) and not Categorie.Aggiorna(Categoria.Id, Dati.Value('nome'), Dati.Value('slug'), Dati.Value('descrizione')) then
      Dati.Reject('slug', SLUG_DOPPIO);
    if not Dati.Valid then
    begin
      Dati.SetValue('id', IntToStr(Categoria.Id));
      Dati.SetValue('prodotti', IntToStr(Prodotti.DellaCategoria(Categoria.Id)));
      Mostra('Categoria ' + Categoria.Nome, 'admin/categoria');
      Exit;
    end;
    if Dati.Value('slug') <> SlugDiPrima then
      { gli indirizzi ufficiali dei suoi prodotti cominciano con lo slug: quelli vecchi rimandano ai nuovi }
      Prodotti.RiscriviIndirizzi(Categoria.Id);
    if Dati.Value('slug') <> SlugDiPrima then
      Registra('categoria.modificata', Dati.Value('nome'), 'indirizzo da ' + SlugDiPrima + ' a ' + Dati.Value('slug'))
    else
      Registra('categoria.modificata', Dati.Value('nome'), '');
    Flash('avviso', 'Categoria salvata.');
    Redirect('/admin/categorie/' + IntToStr(Categoria.Id));
  finally
    Categoria.Free;
  end;
end;

end.
