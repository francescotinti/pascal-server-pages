{ Le foto caricate dei prodotti: quali sono, in che ordine, da quale originale. Qui solo le
  righe: i file stanno nella cartella degli upload, col numero della riga nel nome. }
unit fotodao;

interface

uses
  SysUtils, basedao;

type
  TFotoDao = class(TBaseDao)
  private
    function OrdineDi(FotoId: Int): Int;
    procedure ImpostaOrdine(FotoId, Ordine: Int);
  public
    function Quante(ProdottoId: Int): Int;
    { Il numero della foto che il prodotto mostra in quella posizione (da 1); 0 se non c'è. }
    function AllaPosizione(ProdottoId, Posizione: Int): Int;
    { Il nome del file originale di quella foto; '' se la foto non esiste. }
    function Originale(FotoId: Int): string;
    { Vero se una foto usa già quel file come originale. }
    function UsaOriginale(const Nome: string): Boolean;
    { Una foto nuova, in fondo: restituisce il suo numero. L'originale si dice dopo, perché il
      suo nome contiene quel numero. }
    function Aggiungi(ProdottoId: Int): Int;
    procedure ImpostaOriginale(FotoId: Int; const Nome: string);
    procedure Togli(FotoId: Int);
    { Scambia la foto in quella posizione con quella prima (Su) o dopo. Falso se non si può. }
    function Sposta(ProdottoId, Posizione: Int; Su: Boolean): Boolean;
    { Il numero più alto: per scorrere tutte le foto. }
    function UltimoId: Int;
  end;

implementation

function TFotoDao.Quante(ProdottoId: Int): Int;
begin
  Db().Prepare(BASE, 'select count(*) as n from foto where prodotto_id = :p');
  Db().ParamInteger('p', ProdottoId);
  Result := Int(Db().FieldInt('n'));
end;

function TFotoDao.AllaPosizione(ProdottoId, Posizione: Int): Int;
begin
  Result := 0;
  if Posizione < 1 then
    Exit;
  Db().Prepare(BASE, 'select id from foto where prodotto_id = :p order by ordine, id limit 1 offset :salta');
  Db().ParamInteger('p', ProdottoId);
  Db().ParamInteger('salta', Posizione - 1);
  if not Db().EOF() then
    Result := Int(Db().FieldInt('id'));
end;

function TFotoDao.Originale(FotoId: Int): string;
begin
  Result := '';
  Db().Prepare(BASE, 'select originale from foto where id = :id');
  Db().ParamInteger('id', FotoId);
  if not Db().EOF() then
    Result := Db().Field('originale');
end;

function TFotoDao.UsaOriginale(const Nome: string): Boolean;
begin
  Db().Prepare(BASE, 'select count(*) as n from foto where originale = :o');
  Db().ParamText('o', Nome);
  Result := Int(Db().FieldInt('n')) > 0;
end;

function TFotoDao.Aggiungi(ProdottoId: Int): Int;
var
  Ordine: Int;
begin
  Db().Prepare(BASE, 'select coalesce(max(ordine), 0) + 1 as n from foto where prodotto_id = :p');
  Db().ParamInteger('p', ProdottoId);
  Ordine := Int(Db().FieldInt('n'));
  Db().Prepare(BASE, 'insert into foto (prodotto_id, ordine, originale) values (:p, :o, :vuoto)');
  Db().ParamInteger('p', ProdottoId);
  Db().ParamInteger('o', Ordine);
  Db().ParamText('vuoto', '');
  Db().Execute();
  Result := Int(Db().LastId(BASE));
end;

procedure TFotoDao.ImpostaOriginale(FotoId: Int; const Nome: string);
begin
  Db().Prepare(BASE, 'update foto set originale = :o where id = :id');
  Db().ParamText('o', Nome);
  Db().ParamInteger('id', FotoId);
  Db().Execute();
end;

procedure TFotoDao.Togli(FotoId: Int);
begin
  Db().Prepare(BASE, 'delete from foto where id = :id');
  Db().ParamInteger('id', FotoId);
  Db().Execute();
end;

function TFotoDao.OrdineDi(FotoId: Int): Int;
begin
  Db().Prepare(BASE, 'select ordine from foto where id = :id');
  Db().ParamInteger('id', FotoId);
  Result := Int(Db().FieldInt('ordine'));
end;

procedure TFotoDao.ImpostaOrdine(FotoId, Ordine: Int);
begin
  Db().Prepare(BASE, 'update foto set ordine = :o where id = :id');
  Db().ParamInteger('o', Ordine);
  Db().ParamInteger('id', FotoId);
  Db().Execute();
end;

function TFotoDao.Sposta(ProdottoId, Posizione: Int; Su: Boolean): Boolean;
var
  Questa, Vicina, OrdineQuesta, OrdineVicina: Int;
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

function TFotoDao.UltimoId: Int;
begin
  Db().Prepare(BASE, 'select coalesce(max(id), 0) as n from foto');
  Result := Int(Db().FieldInt('n'));
end;

end.
