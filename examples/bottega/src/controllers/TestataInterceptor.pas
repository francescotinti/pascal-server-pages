unit TestataInterceptor;

{ Attorno a ogni controller: se è stata scelta una vista, riempie ciò che la testata di ogni
  pagina mostra (categorie, pezzi nel carrello, token dei moduli, avviso lasciato dalla
  richiesta precedente). Come un HandlerInterceptor di Spring con postHandle. }

{$mode objfpc}{$H+}

interface

uses
  pspbean;

type
  TTestataInterceptor = class(TPspInterceptor)
  public
    procedure After(Controller: TPspController); override;
  end;

implementation

uses
  Variants, SitoModel, CategoriaDao, CarrelloModel;

procedure TTestataInterceptor.After(Controller: TPspController);
var
  Testata: TSito;
  Categorie: TCategoriaDao;
begin
  { foto, JSON e reindirizzamenti non hanno testata: niente query per loro }
  if not Controller.HasView then
    Exit;
  Testata := TSito(Bean('Sito'));
  if Testata.Categorie = 0 then
  begin
    Categorie := TCategoriaDao.Create(Db);
    try
      Categorie.Carica(Testata);
    finally
      Categorie.Free;
    end;
  end;
  Testata.CarrelloPezzi := CarrelloPezzi(VarToStr(GetSession('carrello')));
  Testata.Token := CsrfToken;
  { si mostra una volta sola: leggerlo lo consuma }
  Testata.Avviso := FlashValue('avviso');
end;

end.
