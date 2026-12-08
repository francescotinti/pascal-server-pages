unit CarrelloDao;

{ Il carrello riletto dalla base: dal testo tenuto nella sessione ("3=1;17=2;") alle righe con
  nomi, prezzi di oggi e giacenze. }

{$mode objfpc}{$H+}

interface

uses
  SysUtils, Classes, BaseDao, CarrelloModel, RigaModel;

type
  TCarrelloDao = class(TBaseDao)
  public
    { I prodotti spariti dal catalogo si saltano. }
    procedure Carica(Carrello: TCarrello; const Testo: string);
  end;

implementation

uses
  ProdottoDao;

procedure TCarrelloDao.Carica(Carrello: TCarrello; const Testo: string);
var
  Voci: TStringList;
  Indice, Id, Quantita: Integer;
  Riga: TRiga;
begin
  Carrello.Svuota;
  Voci := TStringList.Create;
  try
    Voci.Delimiter := ';';
    Voci.StrictDelimiter := True;
    Voci.DelimitedText := Testo;
    for Indice := 0 to Voci.Count - 1 do
    begin
      Id := StrToIntDef(Voci.Names[Indice], 0);
      Quantita := StrToIntDef(Voci.ValueFromIndex[Indice], 0);
      if (Id <= 0) or (Quantita <= 0) then
        Continue;
      Db.Prepare(BASE, 'select p.nome, p.indirizzo, p.peso_g, p.giacenza, ' + PREZZO_ORA + ' as ora from prodotti p where p.id = :id and p.in_vendita = 1');
      Db.Param('oggi', Oggi);
      Db.Param('id', Id);
      if Db.EOF then
        Continue;
      Riga := TRiga.Create;
      Riga.Id := Id;
      Riga.Quanti := Quantita;
      Riga.Nome := Db.Field('nome');
      Riga.Indirizzo := Db.Field('indirizzo');
      if Riga.Indirizzo = '' then
        Riga.Indirizzo := 'prodotto/' + IntToStr(Id);
      Riga.Prezzo := Db.FieldInt('ora');
      Riga.Giacenza := Db.FieldInt('giacenza');
      Carrello.Aggiungi(Riga, Db.FieldInt('peso_g'));
    end;
  finally
    Voci.Free;
  end;
  { la spesa oltre la quale il corriere in Italia è gratuito }
  Carrello.SogliaGratis := 0;
  Db.Prepare(BASE, 'select gratis_da_cent from tariffe where zona = :z and codice = :c');
  Db.Param('z', 'IT');
  Db.Param('c', 'standard');
  if not Db.EOF then
    Carrello.SogliaGratis := Db.FieldInt('gratis_da_cent');
end;

end.
