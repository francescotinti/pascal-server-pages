unit RegistroDao;

{ Il registro dell'area riservata: chi ha fatto che cosa, e quando. Le righe si scrivono e si
  leggono soltanto; oltre RIGHE_TENUTE le più vecchie si tolgono. Mai una parola d'ordine qui. }

{$mode objfpc}{$H+}

interface

uses
  SysUtils, BaseDao;

const
  RIGHE_TENUTE = 20000;

type
  TRegistroDao = class(TBaseDao)
  private
    procedure Filtra(const Utente, Gruppo: string);
  public
    { UtenteId è 0 quando nessuno è entrato (un accesso fallito: UtenteNome è il nome tentato). }
    procedure Scrivi(UtenteId: Integer; const UtenteNome, Azione, Oggetto, Dettaglio, Indirizzo: string);
    { Utente e Gruppo restringono l'elenco se non sono vuoti: il nome esatto, e la prima parte
      dell'azione ('prodotto' per prodotto.creato, prodotto.modificato…). }
    function Quante(const Utente, Gruppo: string): Integer;
    { Prepara una pagina, dalle più recenti; le righe si leggono poi una alla volta con Prossima. }
    procedure Elenco(const Utente, Gruppo: string; Salta, Righe: Integer);
    function Prossima(out Quando, UtenteNome, Azione, Oggetto, Dettaglio, Indirizzo: string): Boolean;
  end;

implementation

procedure TRegistroDao.Scrivi(UtenteId: Integer; const UtenteNome, Azione, Oggetto, Dettaglio, Indirizzo: string);
var
  Ultima: Integer;
begin
  Db.Prepare(BASE, 'insert into registro (quando, utente_id, utente_nome, azione, oggetto, dettaglio, indirizzo) ' +
    'values (:q, :u, :n, :a, :o, :d, :i)');
  Db.Param('q', FormatDateTime('yyyy-mm-dd hh:nn:ss', Now));
  Db.Param('u', UtenteId);
  { ciò che arriva da fuori (un nome tentato) non deve poter riempire la base }
  Db.Param('n', Copy(UtenteNome, 1, 40));
  Db.Param('a', Azione);
  Db.Param('o', Copy(Oggetto, 1, 120));
  Db.Param('d', Copy(Dettaglio, 1, 300));
  Db.Param('i', Copy(Indirizzo, 1, 45));
  Db.Execute;
  { ogni tanto, via le righe oltre il tetto }
  Ultima := Db.LastId(BASE);
  if (Ultima > RIGHE_TENUTE) and (Ultima mod 200 = 0) then
  begin
    Db.Prepare(BASE, 'delete from registro where id <= :fino');
    Db.Param('fino', Ultima - RIGHE_TENUTE);
    Db.Execute;
  end;
end;

{ I parametri del filtro, per un'istruzione che ha :utente, :ogni_utente, :gruppo, :ogni_gruppo. }
procedure TRegistroDao.Filtra(const Utente, Gruppo: string);
begin
  Db.Param('utente', Utente);
  Db.Param('ogni_utente', Ord(Utente = ''));
  Db.Param('gruppo', Gruppo + '.%');
  Db.Param('ogni_gruppo', Ord(Gruppo = ''));
end;

function TRegistroDao.Quante(const Utente, Gruppo: string): Integer;
begin
  Db.Prepare(BASE, 'select count(*) as n from registro ' +
    'where (:ogni_utente = 1 or utente_nome = :utente) and (:ogni_gruppo = 1 or azione like :gruppo)');
  Filtra(Utente, Gruppo);
  Result := Db.FieldInt('n');
end;

procedure TRegistroDao.Elenco(const Utente, Gruppo: string; Salta, Righe: Integer);
begin
  Db.Prepare(BASE, 'select quando, utente_nome, azione, oggetto, dettaglio, indirizzo from registro ' +
    'where (:ogni_utente = 1 or utente_nome = :utente) and (:ogni_gruppo = 1 or azione like :gruppo) ' +
    'order by id desc limit :n offset :da');
  Filtra(Utente, Gruppo);
  Db.Param('n', Righe);
  Db.Param('da', Salta);
end;

function TRegistroDao.Prossima(out Quando, UtenteNome, Azione, Oggetto, Dettaglio, Indirizzo: string): Boolean;
begin
  Result := not Db.EOF;
  if not Result then
    Exit;
  Quando := Db.Field('quando');
  UtenteNome := Db.Field('utente_nome');
  Azione := Db.Field('azione');
  Oggetto := Db.Field('oggetto');
  Dettaglio := Db.Field('dettaglio');
  Indirizzo := Db.Field('indirizzo');
  Db.Next;
end;

end.
