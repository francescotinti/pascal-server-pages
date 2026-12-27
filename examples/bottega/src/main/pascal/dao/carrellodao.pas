{ Il carrello riletto dalla base: dal testo tenuto nella sessione ("3=1;17=2;") alle righe con
  nomi, prezzi di oggi e giacenze. }
unit carrellodao;

interface

uses
  modelbase, SysUtils, Generics.Collections, psporm, basedao, carrellomodel, rigamodel;

type
  TCarrelloDao = class(TBaseDao)
  public
    { I prodotti spariti dal catalogo si saltano. }
    procedure Carica(Carrello: TCarrello; const Testo: string);
  end;

implementation

uses
  prodottomodel, tariffamodel;

procedure TCarrelloDao.Carica(Carrello: TCarrello; const Testo: string);
var
  Voci: TList<String>;
  Indice, Id, Quantita: Int;
  Riga: TRiga;
  Sessione: TPspEntitySession;
  Prodotto: TProdotto;
  Standard: TTariffa;
begin
  { i prodotti li legge l'ORM: per la classe del negozio uno fuori vendita non c'è, e il prezzo
    di oggi è la sua proprietà calcolata }
  Sessione := PspEntitySession(Db());
  Sessione.FormulaDate('oggi', Oggi());
  Carrello.Svuota();
  Voci := CarrelloVoci(Testo);
  begin
    for Indice := 0 to Voci.Count - 1 do
    begin
      Id := Numero(VoceNome(Voci[Indice]), 0);
      Quantita := Numero(VoceValore(Voci[Indice]), 0);
      if (Id <= 0) or (Quantita <= 0) then
        Continue;
      Prodotto := TProdotto(Sessione.Get('TProdottoInVendita', Id));
      if Prodotto = nil then
        Continue;
      Riga := TRiga.Create();
      Riga.Id := Id;
      Riga.Quanti := Quantita;
      Riga.Nome := Prodotto.Nome;
      Riga.Indirizzo := Prodotto.Indirizzo;
      Riga.Prezzo := Prodotto.PrezzoAttuale;
      Riga.Giacenza := Prodotto.Giacenza;
      Carrello.Aggiungi(Riga, Prodotto.PesoG);
    end;
  end;
  { la spesa oltre la quale il corriere in Italia è gratuito }
  Carrello.SogliaGratis := 0;
  Standard := TTariffa(Sessione.CreateQuery('from TTariffa t where t.Zona = :zona and t.Codice = :codice')
    .SetText('zona', 'IT').SetText('codice', 'standard').First());
  if Standard <> nil then
    Carrello.SogliaGratis := Standard.GratisDaCent;
end;

end.
