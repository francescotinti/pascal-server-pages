{ L'accesso ai dati degli appunti: l'unico posto dove c'è SQL. I valori sono sempre parametri
  (:nome), mai pezzi di testo dentro l'istruzione; un apice nell'istruzione è rifiutato. }
unit notadao;

interface

uses
  SysUtils, DateUtils, pspdao, notamodel, paginamodel;

const
  { il nome della base, come è dato al server con --db=scheletro=… }
  BASE = 'scheletro';

type
  { Si crea con Create(Db): la sessione è quella della richiesta in corso. }
  TNotaDao = class(TPspDao)
  public
    { Le più recenti in alto. }
    procedure Elenco(Pagina: TPagina);
    function Trova(Id: Int; UnaNota: TNota): Boolean;
    { Restituisce l'identificativo della nota creata. }
    function Crea(const Titolo, Testo: string): Int;
    function Togli(Id: Int): Boolean;
  end;

implementation

procedure TNotaDao.Elenco(Pagina: TPagina);
var
  UnaNota: TNota;
begin
  Db().Prepare(BASE, 'select id, titolo, testo, creata from note order by id desc');
  while not Db().EOF() do
  begin
    UnaNota := TNota.Create();
    MapRow(UnaNota);
    Pagina.Aggiungi(UnaNota);
    Db().Next();
  end;
end;

function TNotaDao.Trova(Id: Int; UnaNota: TNota): Boolean;
begin
  Db().Prepare(BASE, 'select id, titolo, testo, creata from note where id = :id');
  Db().ParamInteger('id', Id);
  Result := not Db().EOF();
  if Result then
    MapRow(UnaNota);
end;

function TNotaDao.Crea(const Titolo, Testo: string): Int;
var
  Adesso: TDateTime;
begin
  Db().Prepare(BASE, 'insert into note (titolo, testo, creata) values (:titolo, :testo, :creata)');
  Db().ParamText('titolo', Titolo);
  Db().ParamText('testo', Testo);
  { le date sono quelle di Blaise (DateUtils): MapRow le rimette nella proprietà TDateTime della nota }
  Adesso := LocalNow(SystemOffset());
  Adesso.Time.Nanosecond := 0;
  Db().ParamDateTime('creata', Adesso);
  Db().Execute();
  Result := Int(Db().LastId(BASE));
end;

function TNotaDao.Togli(Id: Int): Boolean;
begin
  Db().Prepare(BASE, 'delete from note where id = :id');
  Db().ParamInteger('id', Id);
  Result := Db().Execute() = 1;
end;

end.
