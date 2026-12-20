{ Attorno a ogni controller: se è stata scelta una vista, riempie ciò che la testata di ogni
  pagina mostra (categorie, pezzi nel carrello, token dei moduli, avviso lasciato dalla
  richiesta precedente). Come un HandlerInterceptor di Spring con postHandle. }
unit testatainterceptor;

interface

uses
  pspbean, categoriadao;

type
  TTestataInterceptor = class(TPspInterceptor)
  private
    FCategorie: TCategoriaDao;
  public
    procedure After(Controller: TPspController); override;
  published
    { lo riceve dal file del sito, come i controller }
    property Categorie: TCategoriaDao read FCategorie write FCategorie;
  end;

implementation

uses
  sitomodel, carrellomodel;

procedure TTestataInterceptor.After(Controller: TPspController);
var
  Testata: TSito;
begin
  { foto, JSON e reindirizzamenti non hanno testata: niente query per loro }
  if not Controller.HasView() then
    Exit;
  Testata := TSito(Bean('Sito'));
  if Testata.Categorie = 0 then
    Categorie.Carica(Testata);
  Testata.CarrelloPezzi := CarrelloPezzi(SessionText('carrello'));
  Testata.Token := CsrfToken();
  { si mostra una volta sola: leggerlo lo consuma }
  Testata.Avviso := FlashValue('avviso');
end;

end.
