{ Il carrello riletto dalla base: dal testo tenuto nella sessione ("3=1;17=2;") alle righe con
  nomi, prezzi di oggi e giacenze. }
unit carrellodao;

interface

uses
  modelbase, SysUtils, Generics.Collections, basedao, carrellomodel, rigamodel;

type
  TCarrelloDao = class(TBaseDao)
  public
    { I prodotti spariti dal catalogo si saltano. }
    procedure Carica(Carrello: TCarrello; const Testo: string);
  end;

implementation

uses
  prodottodao;

procedure TCarrelloDao.Carica(Carrello: TCarrello; const Testo: string);
var
  Voci: TList<String>;
  Indice, Id, Quantita: Int;
  Riga: TRiga;
begin
  Carrello.Svuota();
  Voci := CarrelloVoci(Testo);
  begin
    for Indice := 0 to Voci.Count - 1 do
    begin
      Id := Numero(VoceNome(Voci[Indice]), 0);
      Quantita := Numero(VoceValore(Voci[Indice]), 0);
      if (Id <= 0) or (Quantita <= 0) then
        Continue;
      Db().Prepare(BASE, 'select p.nome, p.indirizzo, p.peso_g, p.giacenza, ' + PREZZO_ORA + ' as ora from prodotti p where p.id = :id and p.in_vendita = 1');
      Db().ParamText('oggi', Oggi());
      Db().ParamInteger('id', Id);
      if Db().EOF() then
        Continue;
      Riga := TRiga.Create();
      Riga.Id := Id;
      Riga.Quanti := Quantita;
      Riga.Nome := Db().Field('nome');
      Riga.Indirizzo := Db().Field('indirizzo');
      if Riga.Indirizzo = '' then
        Riga.Indirizzo := 'prodotto/' + IntToStr(Id);
      Riga.Prezzo := Int(Db().FieldInt('ora'));
      Riga.Giacenza := Int(Db().FieldInt('giacenza'));
      Carrello.Aggiungi(Riga, Int(Db().FieldInt('peso_g')));
    end;
  end;
  { la spesa oltre la quale il corriere in Italia è gratuito }
  Carrello.SogliaGratis := 0;
  Db().Prepare(BASE, 'select gratis_da_cent from tariffe where zona = :z and codice = :c');
  Db().ParamText('z', 'IT');
  Db().ParamText('c', 'standard');
  if not Db().EOF() then
    Carrello.SogliaGratis := Int(Db().FieldInt('gratis_da_cent'));
end;

end.
