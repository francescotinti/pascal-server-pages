unit ProdottoController;

{ GET /{cat}/{slug}, /prodotto/{id}  — la pagina di un prodotto. }

{$mode objfpc}{$H+}

interface

uses
  BaseController;

type
  TProdottoController = class(TBottegaController)
  protected
    procedure Get; override;
  end;

implementation

uses
  SysUtils, ProdottoModel, SchedaModel;

{ Tre indirizzi, un prodotto: /giardino/cesoie-da-potatura è quello ufficiale; /prodotto/nome e
  /prodotto/24 vi rimandano per sempre. }
procedure TProdottoController.Get;
var
  Prodotto: TProdotto;
  Scheda: TScheda;
  IdOppureNome, Destinazione: string;
  Ufficiale: Boolean;
begin
  Ufficiale := QueryString('cat') <> '';
  if Ufficiale then
    Prodotto := Prodotti.Trova(0, QueryString('slug'), QueryString('cat'))
  else
  begin
    IdOppureNome := QueryString('id');
    if (IdOppureNome <> '') and (Length(IdOppureNome) <= 9) and (StrToIntDef(IdOppureNome, -1) > 0) then
      Prodotto := Prodotti.Trova(StrToInt(IdOppureNome), '', '')
    else
      Prodotto := Prodotti.Trova(0, IdOppureNome, '');
  end;
  if (Prodotto = nil) and Ufficiale then
  begin
    { la categoria nell'indirizzo non è più la sua (prodotto spostato, categoria rinominata):
      si rimanda all'indirizzo di adesso }
    Prodotto := Prodotti.Trova(0, QueryString('slug'), '');
    if Prodotto <> nil then
    begin
      Destinazione := '/' + Prodotto.Indirizzo;
      Prodotto.Free;
      RedirectPermanent(Destinazione);
      Exit;
    end;
  end;
  if Prodotto = nil then
  begin
    NonTrovata;
    Exit;
  end;
  if (not Ufficiale) and (Copy(Prodotto.Indirizzo, 1, 9) <> 'prodotto/') then
  begin
    Destinazione := '/' + Prodotto.Indirizzo;
    if QueryString('foto') <> '' then
      Destinazione := Destinazione + '?foto=' + IntToStr(Intero('foto', 1));
    Prodotto.Free;
    RedirectPermanent(Destinazione);
    Exit;
  end;
  Scheda := TScheda(Bean('Scheda'));
  Scheda.Imposta(Prodotto);
  Prodotti.Caratteristiche(Scheda);
  Scheda.QuanteFoto := Fotografie.Quante(Prodotto.Id);
  if Scheda.QuanteFoto = 0 then
    Scheda.QuanteFoto := 4;
  Scheda.Foto := Intero('foto', 1);
  if (Scheda.Foto < 1) or (Scheda.Foto > Scheda.QuanteFoto) then
    Scheda.Foto := 1;
  Sito.Canonico := '/' + Prodotto.Indirizzo;
  Mostra(Prodotto.Nome, 'prodotto');
end;

end.
