{ I collegamenti monouso per scegliere una parola nuova. Nella base c'è solo l'impronta del
  token: chi la legge non può usare un collegamento ancora valido. }
unit recuperodao;

interface

uses
  SysUtils, pspformat, basedao;

const
  { quanto vale un collegamento }
  MINUTI_VALIDI = 30;

type
  TRecuperoDao = class(TBaseDao)
  public
    { Un collegamento nuovo per quell'utente; quelli scaduti, di chiunque, si tolgono qui. }
    procedure Crea(UtenteId: Int; const Impronta: string);
    { L'utente di un collegamento ancora buono (non usato, non scaduto); 0 se non ce n'è. }
    function UtenteDi(const Impronta: string): Int;
    { Dopo l'uso: nessun collegamento di quell'utente vale più. }
    procedure Consuma(UtenteId: Int);
  end;

implementation

const
  FORMATO = 'yyyy-mm-dd hh:nn:ss';

procedure TRecuperoDao.Crea(UtenteId: Int; const Impronta: string);
begin
  Db().Prepare(BASE, 'delete from recuperi where scade < :adesso');
  Db().ParamText('adesso', PspFormatDateTime(FORMATO, PspNow()));
  Db().Execute();
  Db().Prepare(BASE, 'insert into recuperi (utente_id, impronta, scade, usato) values (:u, :i, :s, 0)');
  Db().ParamInteger('u', UtenteId);
  Db().ParamText('i', Impronta);
  Db().ParamText('s', PspFormatDateTime(FORMATO, PspNow() + MINUTI_VALIDI / 1440.0));
  Db().Execute();
end;

function TRecuperoDao.UtenteDi(const Impronta: string): Int;
begin
  Result := 0;
  Db().Prepare(BASE, 'select utente_id from recuperi where impronta = :i and usato = 0 and scade >= :adesso');
  Db().ParamText('i', Impronta);
  Db().ParamText('adesso', PspFormatDateTime(FORMATO, PspNow()));
  if not Db().EOF() then
    Result := Int(Db().FieldInt('utente_id'));
end;

procedure TRecuperoDao.Consuma(UtenteId: Int);
begin
  Db().Prepare(BASE, 'update recuperi set usato = 1 where utente_id = :u');
  Db().ParamInteger('u', UtenteId);
  Db().Execute();
end;

end.
