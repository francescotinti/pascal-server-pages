unit NotaDao;

{ L'accesso ai dati degli appunti: l'unico posto dove c'è SQL. I valori sono sempre parametri
  (:nome), mai pezzi di testo dentro l'istruzione; un apice nell'istruzione è rifiutato. }

{$mode objfpc}{$H+}

interface

uses
  SysUtils, pspdao, NotaModel, PaginaModel;

const
  { il nome della base, come è dato al server con --db=scheletro=… }
  BASE = 'scheletro';

type
  { Si crea con Create(Db): la sessione è quella della richiesta in corso. }
  TNotaDao = class(TPspDao)
  public
    { Le più recenti in alto. }
    procedure Elenco(Pagina: TPagina);
    function Trova(Id: Integer; UnaNota: TNota): Boolean;
    { Restituisce l'identificativo della nota creata. }
    function Crea(const Titolo, Testo: string): Integer;
    function Togli(Id: Integer): Boolean;
  end;

implementation

procedure TNotaDao.Elenco(Pagina: TPagina);
var
  UnaNota: TNota;
begin
  Db.Prepare(BASE, 'select id, titolo, testo, creata from note order by id desc');
  while not Db.EOF do
  begin
    UnaNota := TNota.Create;
    MapRow(UnaNota);
    Pagina.Aggiungi(UnaNota);
    Db.Next;
  end;
end;

function TNotaDao.Trova(Id: Integer; UnaNota: TNota): Boolean;
begin
  Db.Prepare(BASE, 'select id, titolo, testo, creata from note where id = :id');
  Db.Param('id', Id);
  Result := not Db.EOF;
  if Result then
    MapRow(UnaNota);
end;

function TNotaDao.Crea(const Titolo, Testo: string): Integer;
begin
  Db.Prepare(BASE, 'insert into note (titolo, testo, creata) values (:titolo, :testo, :creata)');
  Db.Param('titolo', Titolo);
  Db.Param('testo', Testo);
  Db.Param('creata', FormatDateTime('yyyy-mm-dd hh:nn', Now));
  Db.Execute;
  Result := Db.LastId(BASE);
end;

function TNotaDao.Togli(Id: Integer): Boolean;
begin
  Db.Prepare(BASE, 'delete from note where id = :id');
  Db.Param('id', Id);
  Result := Db.Execute = 1;
end;

end.
