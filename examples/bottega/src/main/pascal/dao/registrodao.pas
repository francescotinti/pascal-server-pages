{ Il registro dell'area riservata: chi ha fatto che cosa, e quando. Le righe si scrivono e si
  leggono soltanto; oltre RIGHE_TENUTE le più vecchie si tolgono. Mai una parola d'ordine qui. }
unit registrodao;

interface

uses
  SysUtils, pspformat, basedao;

const
  RIGHE_TENUTE = 20000;

type
  TRegistroDao = class(TBaseDao)
  private
    procedure Filtra(const Utente, Gruppo: string);
  public
    { UtenteId è 0 quando nessuno è entrato (un accesso fallito: UtenteNome è il nome tentato). }
    procedure Scrivi(UtenteId: Int; const UtenteNome, Azione, Oggetto, Dettaglio, Indirizzo: string);
    { Utente e Gruppo restringono l'elenco se non sono vuoti: il nome esatto, e la prima parte
      dell'azione ('prodotto' per prodotto.creato, prodotto.modificato…). }
    function Quante(const Utente, Gruppo: string): Int;
    { Prepara una pagina, dalle più recenti; le righe si leggono poi una alla volta con Prossima. }
    procedure Elenco(const Utente, Gruppo: string; Salta, Righe: Int);
    function Prossima(var Quando, UtenteNome, Azione, Oggetto, Dettaglio, Indirizzo: string): Boolean;
  end;

implementation

procedure TRegistroDao.Scrivi(UtenteId: Int; const UtenteNome, Azione, Oggetto, Dettaglio, Indirizzo: string);
var
  Ultima: Int;
begin
  Db().Prepare(BASE, 'insert into registro (quando, utente_id, utente_nome, azione, oggetto, dettaglio, indirizzo) ' +
    'values (:q, :u, :n, :a, :o, :d, :i)');
  Db().ParamText('q', PspFormatDateTime('yyyy-mm-dd hh:nn:ss', PspNow()));
  Db().ParamInteger('u', UtenteId);
  { ciò che arriva da fuori (un nome tentato) non deve poter riempire la base }
  Db().ParamText('n', Copy(UtenteNome, 0, 40));
  Db().ParamText('a', Azione);
  Db().ParamText('o', Copy(Oggetto, 0, 120));
  Db().ParamText('d', Copy(Dettaglio, 0, 300));
  Db().ParamText('i', Copy(Indirizzo, 0, 45));
  Db().Execute();
  { ogni tanto, via le righe oltre il tetto }
  Ultima := Int(Db().LastId(BASE));
  if (Ultima > RIGHE_TENUTE) and (Ultima mod 200 = 0) then
  begin
    Db().Prepare(BASE, 'delete from registro where id <= :fino');
    Db().ParamInteger('fino', Ultima - RIGHE_TENUTE);
    Db().Execute();
  end;
end;

{ I parametri del filtro, per un'istruzione che ha :utente, :ogni_utente, :gruppo, :ogni_gruppo. }
procedure TRegistroDao.Filtra(const Utente, Gruppo: string);
begin
  Db().ParamText('utente', Utente);
  Db().ParamInteger('ogni_utente', Ord(Utente = ''));
  Db().ParamText('gruppo', Gruppo + '.%');
  Db().ParamInteger('ogni_gruppo', Ord(Gruppo = ''));
end;

function TRegistroDao.Quante(const Utente, Gruppo: string): Int;
begin
  Db().Prepare(BASE, 'select count(*) as n from registro ' +
    'where (:ogni_utente = 1 or utente_nome = :utente) and (:ogni_gruppo = 1 or azione like :gruppo)');
  Filtra(Utente, Gruppo);
  Result := Int(Db().FieldInt('n'));
end;

procedure TRegistroDao.Elenco(const Utente, Gruppo: string; Salta, Righe: Int);
begin
  Db().Prepare(BASE, 'select quando, utente_nome, azione, oggetto, dettaglio, indirizzo from registro ' +
    'where (:ogni_utente = 1 or utente_nome = :utente) and (:ogni_gruppo = 1 or azione like :gruppo) ' +
    'order by id desc limit :n offset :da');
  Filtra(Utente, Gruppo);
  Db().ParamInteger('n', Righe);
  Db().ParamInteger('da', Salta);
end;

function TRegistroDao.Prossima(var Quando, UtenteNome, Azione, Oggetto, Dettaglio, Indirizzo: string): Boolean;
begin
  Result := not Db().EOF();
  if not Result then
    Exit;
  Quando := Db().Field('quando');
  UtenteNome := Db().Field('utente_nome');
  Azione := Db().Field('azione');
  Oggetto := Db().Field('oggetto');
  Dettaglio := Db().Field('dettaglio');
  Indirizzo := Db().Field('indirizzo');
  Db().Next();
end;

end.
