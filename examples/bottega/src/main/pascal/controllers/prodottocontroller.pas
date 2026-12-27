{ La pagina di un prodotto: una classe, due azioni (context.xml).
  GET /(cat)/(slug): l'indirizzo ufficiale (PerIndirizzo).
  GET /prodotto/(id o nome): rimanda per sempre a quello ufficiale (PerNumero). }
unit prodottocontroller;

interface

uses
  modelbase, prodottomodel, basecontroller, schedatecnicadao;

type
  TProdottoController = class(TBottegaController)
  private
    FSchedeTecniche: TSchedaTecnicaDao;
    procedure MostraScheda(Prodotto: TProdotto; Foto: Int);
  published
    { il DAO delle etichette e delle caratteristiche: lo mette qui il motore (context.xml) }
    property SchedeTecniche: TSchedaTecnicaDao read FSchedeTecniche write FSchedeTecniche;
    { gli argomenti vengono dalla richiesta, per nome: Cat e Slug dall'indirizzo, Foto da ?foto= }
    procedure PerIndirizzo(const Cat, Slug: string; Foto: Int);
    procedure PerNumero(const Id: string; Foto: Int);
  end;

implementation

uses
  SysUtils, schedamodel;

{ /giardino/cesoie-da-potatura. }
procedure TProdottoController.PerIndirizzo(const Cat, Slug: string; Foto: Int);
var
  Prodotto: TProdotto;
  Destinazione: string;
begin
  Prodotto := Prodotti.Trova(0, Slug, Cat);
  if Prodotto <> nil then
  begin
    MostraScheda(Prodotto, Foto);
    Exit;
  end;
  { la categoria nell'indirizzo non è più la sua (prodotto spostato, categoria rinominata):
    si rimanda all'indirizzo di adesso }
  Prodotto := Prodotti.Trova(0, Slug, '');
  if Prodotto = nil then
  begin
    NonTrovata();
    Exit;
  end;
  Destinazione := '/' + Prodotto.Indirizzo;
  RedirectPermanent(Destinazione);
end;

{ /prodotto/cesoie-da-potatura e /prodotto/24. }
procedure TProdottoController.PerNumero(const Id: string; Foto: Int);
var
  Prodotto: TProdotto;
  Destinazione: string;
begin
  { Id è un testo: può essere il numero del prodotto o il suo nome }
  if (Id <> '') and (Length(Id) <= 9) and (Numero(Id, -1) > 0) then
    Prodotto := Prodotti.Trova(Numero(Id, 0), '', '')
  else
    Prodotto := Prodotti.Trova(0, Id, '');
  if Prodotto = nil then
  begin
    NonTrovata();
    Exit;
  end;
  { un prodotto senza categoria ha per indirizzo ufficiale proprio /prodotto/nome }
  if Copy(Prodotto.Indirizzo, 0, 9) <> 'prodotto/' then
  begin
    Destinazione := '/' + Prodotto.Indirizzo;
    if Foto <> 0 then
      Destinazione := Destinazione + '?foto=' + IntToStr(Foto);
    RedirectPermanent(Destinazione);
    Exit;
  end;
  MostraScheda(Prodotto, Foto);
end;

procedure TProdottoController.MostraScheda(Prodotto: TProdotto; Foto: Int);
var
  Scheda: TScheda;
begin
  Scheda := TScheda(Bean('Scheda'));
  Scheda.Imposta(Prodotto);
  SchedeTecniche.Caratteristiche(Scheda);
  { le etichette vengono dal legame molti a molti della scheda tecnica }
  Scheda.ImpostaEtichette(SchedeTecniche.NomiEtichette(Prodotto.Id));
  Scheda.QuanteFoto := Fotografie.Quante(Prodotto.Id);
  if Scheda.QuanteFoto = 0 then
    Scheda.QuanteFoto := 4;
  Scheda.Foto := Foto;
  if (Scheda.Foto < 1) or (Scheda.Foto > Scheda.QuanteFoto) then
    Scheda.Foto := 1;
  Sito().Canonico := '/' + Prodotto.Indirizzo;
  Mostra(Prodotto.Nome, 'prodotto');
end;

end.
