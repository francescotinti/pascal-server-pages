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
  Parti: TStringList;
  I, Id, Q: Integer;
  R: TRiga;
begin
  Carrello.Svuota;
  Parti := TStringList.Create;
  try
    Parti.Delimiter := ';';
    Parti.StrictDelimiter := True;
    Parti.DelimitedText := Testo;
    for I := 0 to Parti.Count - 1 do
    begin
      Id := StrToIntDef(Parti.Names[I], 0);
      Q := StrToIntDef(Parti.ValueFromIndex[I], 0);
      if (Id <= 0) or (Q <= 0) then
        Continue;
      Db.Prepare(BASE, 'select p.nome, p.indirizzo, p.peso_g, p.giacenza, ' + PREZZO_ORA + ' as ora from prodotti p where p.id = :id');
      Db.Param('oggi', Oggi);
      Db.Param('id', Id);
      if Db.EOF then
        Continue;
      R := TRiga.Create;
      R.Id := Id;
      R.Quanti := Q;
      R.Nome := Db.Field('nome');
      R.Indirizzo := Db.Field('indirizzo');
      if R.Indirizzo = '' then
        R.Indirizzo := 'prodotto/' + IntToStr(Id);
      R.Prezzo := Db.FieldInt('ora');
      R.Giacenza := Db.FieldInt('giacenza');
      Carrello.Aggiungi(R, Db.FieldInt('peso_g'));
    end;
  finally
    Parti.Free;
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
