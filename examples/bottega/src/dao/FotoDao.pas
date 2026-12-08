unit FotoDao;

{ Le foto caricate dei prodotti: quali sono, in che ordine, da quale originale. Qui solo le
  righe: i file stanno nella cartella degli upload, col numero della riga nel nome. }

{$mode objfpc}{$H+}

interface

uses
  SysUtils, BaseDao;

type
  TFotoDao = class(TBaseDao)
  private
    function OrdineDi(FotoId: Integer): Integer;
    procedure ImpostaOrdine(FotoId, Ordine: Integer);
  public
    function Quante(ProdottoId: Integer): Integer;
    { Il numero della foto che il prodotto mostra in quella posizione (da 1); 0 se non c'è. }
    function AllaPosizione(ProdottoId, Posizione: Integer): Integer;
    { Il nome del file originale di quella foto; '' se la foto non esiste. }
    function Originale(FotoId: Integer): string;
    { Vero se una foto usa già quel file come originale. }
    function UsaOriginale(const Nome: string): Boolean;
    { Una foto nuova, in fondo: restituisce il suo numero. L'originale si dice dopo, perché il
      suo nome contiene quel numero. }
    function Aggiungi(ProdottoId: Integer): Integer;
    procedure ImpostaOriginale(FotoId: Integer; const Nome: string);
    procedure Togli(FotoId: Integer);
    { Scambia la foto in quella posizione con quella prima (Su) o dopo. Falso se non si può. }
    function Sposta(ProdottoId, Posizione: Integer; Su: Boolean): Boolean;
    { Il numero più alto: per scorrere tutte le foto. }
    function UltimoId: Integer;
  end;

implementation

function TFotoDao.Quante(ProdottoId: Integer): Integer;
begin
  Db.Prepare(BASE, 'select count(*) as n from foto where prodotto_id = :p');
  Db.Param('p', ProdottoId);
  Result := Db.FieldInt('n');
end;

function TFotoDao.AllaPosizione(ProdottoId, Posizione: Integer): Integer;
begin
  Result := 0;
  if Posizione < 1 then
    Exit;
  Db.Prepare(BASE, 'select id from foto where prodotto_id = :p order by ordine, id limit 1 offset :salta');
  Db.Param('p', ProdottoId);
  Db.Param('salta', Posizione - 1);
  if not Db.EOF then
    Result := Db.FieldInt('id');
end;

function TFotoDao.Originale(FotoId: Integer): string;
begin
  Result := '';
  Db.Prepare(BASE, 'select originale from foto where id = :id');
  Db.Param('id', FotoId);
  if not Db.EOF then
    Result := Db.Field('originale');
end;

function TFotoDao.UsaOriginale(const Nome: string): Boolean;
begin
  Db.Prepare(BASE, 'select count(*) as n from foto where originale = :o');
  Db.Param('o', Nome);
  Result := Db.FieldInt('n') > 0;
end;

function TFotoDao.Aggiungi(ProdottoId: Integer): Integer;
var
  Ordine: Integer;
begin
  Db.Prepare(BASE, 'select coalesce(max(ordine), 0) + 1 as n from foto where prodotto_id = :p');
  Db.Param('p', ProdottoId);
  Ordine := Db.FieldInt('n');
  Db.Prepare(BASE, 'insert into foto (prodotto_id, ordine, originale) values (:p, :o, :vuoto)');
  Db.Param('p', ProdottoId);
  Db.Param('o', Ordine);
  Db.Param('vuoto', '');
  Db.Execute;
  Result := Db.LastId(BASE);
end;

procedure TFotoDao.ImpostaOriginale(FotoId: Integer; const Nome: string);
begin
  Db.Prepare(BASE, 'update foto set originale = :o where id = :id');
  Db.Param('o', Nome);
  Db.Param('id', FotoId);
  Db.Execute;
end;

procedure TFotoDao.Togli(FotoId: Integer);
begin
  Db.Prepare(BASE, 'delete from foto where id = :id');
  Db.Param('id', FotoId);
  Db.Execute;
end;

function TFotoDao.OrdineDi(FotoId: Integer): Integer;
begin
  Db.Prepare(BASE, 'select ordine from foto where id = :id');
  Db.Param('id', FotoId);
  Result := Db.FieldInt('ordine');
end;

procedure TFotoDao.ImpostaOrdine(FotoId, Ordine: Integer);
begin
  Db.Prepare(BASE, 'update foto set ordine = :o where id = :id');
  Db.Param('o', Ordine);
  Db.Param('id', FotoId);
  Db.Execute;
end;

function TFotoDao.Sposta(ProdottoId, Posizione: Integer; Su: Boolean): Boolean;
var
  Questa, Vicina, OrdineQuesta, OrdineVicina: Integer;
begin
  Questa := AllaPosizione(ProdottoId, Posizione);
  if Su then
    Vicina := AllaPosizione(ProdottoId, Posizione - 1)
  else
    Vicina := AllaPosizione(ProdottoId, Posizione + 1);
  Result := (Questa > 0) and (Vicina > 0);
  if not Result then
    Exit;
  OrdineQuesta := OrdineDi(Questa);
  OrdineVicina := OrdineDi(Vicina);
  ImpostaOrdine(Questa, OrdineVicina);
  ImpostaOrdine(Vicina, OrdineQuesta);
end;

function TFotoDao.UltimoId: Integer;
begin
  Db.Prepare(BASE, 'select coalesce(max(id), 0) as n from foto');
  Result := Db.FieldInt('n');
end;

end.
