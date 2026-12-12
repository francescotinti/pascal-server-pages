{ La pagina di un prodotto: una classe, due azioni (siteconfig.pas).
  GET /(cat)/(slug): l'indirizzo ufficiale (PerIndirizzo).
  GET /prodotto/(id o nome): rimanda per sempre a quello ufficiale (PerNumero). }
unit prodottocontroller;

interface

uses
  modelbase, prodottomodel, basecontroller;

type
  TProdottoController = class(TOfficinaController)
  private
    procedure MostraScheda(Prodotto: TProdotto);
  published
    procedure PerIndirizzo;
    procedure PerNumero;
  end;

implementation

uses
  SysUtils, schedamodel;

{ /giardino/cesoie-da-potatura. }
procedure TProdottoController.PerIndirizzo;
var
  Prodotto: TProdotto;
  Destinazione: string;
begin
  Prodotto := Prodotti().Trova(0, QueryString('slug'), QueryString('cat'));
  if Prodotto <> nil then
  begin
    MostraScheda(Prodotto);
    Exit;
  end;
  { la categoria nell'indirizzo non è più la sua (prodotto spostato, categoria rinominata):
    si rimanda all'indirizzo di adesso }
  Prodotto := Prodotti().Trova(0, QueryString('slug'), '');
  if Prodotto = nil then
  begin
    NonTrovata();
    Exit;
  end;
  Destinazione := '/' + Prodotto.Indirizzo;
  RedirectPermanent(Destinazione);
end;

{ /prodotto/cesoie-da-potatura e /prodotto/24. }
procedure TProdottoController.PerNumero;
var
  Prodotto: TProdotto;
  IdOppureNome, Destinazione: string;
begin
  IdOppureNome := QueryString('id');
  if (IdOppureNome <> '') and (Length(IdOppureNome) <= 9) and (Numero(IdOppureNome, -1) > 0) then
    Prodotto := Prodotti().Trova(Numero(IdOppureNome, 0), '', '')
  else
    Prodotto := Prodotti().Trova(0, IdOppureNome, '');
  if Prodotto = nil then
  begin
    NonTrovata();
    Exit;
  end;
  { un prodotto senza categoria ha per indirizzo ufficiale proprio /prodotto/nome }
  if Copy(Prodotto.Indirizzo, 0, 9) <> 'prodotto/' then
  begin
    Destinazione := '/' + Prodotto.Indirizzo;
    if QueryString('foto') <> '' then
      Destinazione := Destinazione + '?foto=' + IntToStr(Intero('foto', 1));
    RedirectPermanent(Destinazione);
    Exit;
  end;
  MostraScheda(Prodotto);
end;

procedure TProdottoController.MostraScheda(Prodotto: TProdotto);
var
  Scheda: TScheda;
begin
  Scheda := TScheda(Bean('Scheda'));
  Scheda.Imposta(Prodotto);
  Prodotti().Caratteristiche(Scheda);
  Scheda.QuanteFoto := Fotografie().Quante(Prodotto.Id);
  if Scheda.QuanteFoto = 0 then
    Scheda.QuanteFoto := 4;
  Scheda.Foto := Intero('foto', 1);
  if (Scheda.Foto < 1) or (Scheda.Foto > Scheda.QuanteFoto) then
    Scheda.Foto := 1;
  Sito().Canonico := '/' + Prodotto.Indirizzo;
  Mostra(Prodotto.Nome, 'prodotto');
end;

end.
