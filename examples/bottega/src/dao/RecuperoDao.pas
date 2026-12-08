unit RecuperoDao;

{ I collegamenti monouso per scegliere una parola nuova. Nella base c'è solo l'impronta del
  token: chi la legge non può usare un collegamento ancora valido. }

{$mode objfpc}{$H+}

interface

uses
  SysUtils, BaseDao;

const
  { quanto vale un collegamento }
  MINUTI_VALIDI = 30;

type
  TRecuperoDao = class(TBaseDao)
  public
    { Un collegamento nuovo per quell'utente; quelli scaduti, di chiunque, si tolgono qui. }
    procedure Crea(UtenteId: Integer; const Impronta: string);
    { L'utente di un collegamento ancora buono (non usato, non scaduto); 0 se non ce n'è. }
    function UtenteDi(const Impronta: string): Integer;
    { Dopo l'uso: nessun collegamento di quell'utente vale più. }
    procedure Consuma(UtenteId: Integer);
  end;

implementation

const
  FORMATO = 'yyyy-mm-dd hh:nn:ss';

procedure TRecuperoDao.Crea(UtenteId: Integer; const Impronta: string);
begin
  Db.Prepare(BASE, 'delete from recuperi where scade < :adesso');
  Db.Param('adesso', FormatDateTime(FORMATO, Now));
  Db.Execute;
  Db.Prepare(BASE, 'insert into recuperi (utente_id, impronta, scade, usato) values (:u, :i, :s, 0)');
  Db.Param('u', UtenteId);
  Db.Param('i', Impronta);
  Db.Param('s', FormatDateTime(FORMATO, Now + MINUTI_VALIDI / (24 * 60)));
  Db.Execute;
end;

function TRecuperoDao.UtenteDi(const Impronta: string): Integer;
begin
  Result := 0;
  Db.Prepare(BASE, 'select utente_id from recuperi where impronta = :i and usato = 0 and scade >= :adesso');
  Db.Param('i', Impronta);
  Db.Param('adesso', FormatDateTime(FORMATO, Now));
  if not Db.EOF then
    Result := Db.FieldInt('utente_id');
end;

procedure TRecuperoDao.Consuma(UtenteId: Integer);
begin
  Db.Prepare(BASE, 'update recuperi set usato = 1 where utente_id = :u');
  Db.Param('u', UtenteId);
  Db.Execute;
end;

end.
