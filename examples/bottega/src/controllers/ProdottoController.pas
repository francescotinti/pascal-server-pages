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
  P: TProdotto;
  S: TScheda;
  Chi, Verso: string;
  Ufficiale: Boolean;
begin
  Ufficiale := QueryString('cat') <> '';
  if Ufficiale then
    P := Prodotti.Trova(0, QueryString('slug'), QueryString('cat'))
  else
  begin
    Chi := QueryString('id');
    if (Chi <> '') and (Length(Chi) <= 9) and (StrToIntDef(Chi, -1) > 0) then
      P := Prodotti.Trova(StrToInt(Chi), '', '')
    else
      P := Prodotti.Trova(0, Chi, '');
  end;
  if P = nil then
  begin
    NonTrovata;
    Exit;
  end;
  if (not Ufficiale) and (Copy(P.Indirizzo, 1, 9) <> 'prodotto/') then
  begin
    Verso := '/' + P.Indirizzo;
    if QueryString('foto') <> '' then
      Verso := Verso + '?foto=' + IntToStr(Intero('foto', 1));
    P.Free;
    RedirectPermanent(Verso);
    Exit;
  end;
  S := TScheda(Bean('Scheda'));
  S.Imposta(P);
  Prodotti.Caratteristiche(S);
  S.Foto := Intero('foto', 1);
  if (S.Foto < 1) or (S.Foto > 4) then
    S.Foto := 1;
  Sito.Canonico := '/' + P.Indirizzo;
  Mostra(P.Nome, 'prodotto');
end;

end.
