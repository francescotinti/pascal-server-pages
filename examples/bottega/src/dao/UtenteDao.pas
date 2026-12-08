unit UtenteDao;

{ Gli utenti dell'area riservata. Della parola d'ordine qui passa solo l'impronta. }

{$mode objfpc}{$H+}

interface

uses
  SysUtils, Contnrs, BaseDao, UtenteModel;

type
  TUtenteDao = class(TBaseDao)
  private
    FNuovoNome, FNuovaImpronta, FNuovoRuolo, FNuovaEmail: string;
    FQuale: Integer;
    procedure Inserisci;
    procedure ScriviEmail;
    procedure LeggiRiga(Utente: TUtente);
  public
    function Quanti: Integer;
    function AmministratoriAttivi: Integer;
    function PerNome(const Nome: string; Utente: TUtente): Boolean;
    function PerId(Id: Integer; Utente: TUtente): Boolean;
    function PerEmail(const Email: string; Utente: TUtente): Boolean;
    { L'indirizzo di posta ('' lo toglie). Falso se è già di un altro utente. }
    function ImpostaEmail(Id: Integer; const Email: string): Boolean;
    { Tutti, in ordine di nome: la lista è di chi chiama. }
    function Elenco: TObjectList;
    { Solleva EPspDuplicateKey (pspdao) se il nome c'è già. }
    procedure Crea(const Nome, Impronta, Ruolo: string);
    function Aggiorna(Id: Integer; const Ruolo: string; Attivo: Boolean): Boolean;
    { Cambia anche la versione: le sessioni aperte con la parola di prima non valgono più. }
    function CambiaParola(Id: Integer; const Impronta: string): Boolean;
    procedure SegnaAccesso(Id: Integer);
  end;

implementation

uses
  pspdao;

const
  COLONNE = 'id, nome, impronta, ruolo, attivo, creato, ultimo_accesso, email, versione';

function Adesso: string;
begin
  Result := FormatDateTime('yyyy-mm-dd hh:nn', Now);
end;

procedure TUtenteDao.LeggiRiga(Utente: TUtente);
begin
  Utente.Id := Db.FieldInt('id');
  Utente.Nome := Db.Field('nome');
  Utente.Impronta := Db.Field('impronta');
  Utente.Ruolo := Db.Field('ruolo');
  Utente.Attivo := Db.FieldInt('attivo') = 1;
  Utente.Creato := Db.Field('creato');
  Utente.UltimoAccesso := Db.Field('ultimo_accesso');
  Utente.Email := Db.Field('email');
  Utente.Versione := Db.FieldInt('versione');
end;

function TUtenteDao.Quanti: Integer;
begin
  Db.Prepare(BASE, 'select count(*) as n from utenti');
  Result := Db.FieldInt('n');
end;

function TUtenteDao.AmministratoriAttivi: Integer;
begin
  Db.Prepare(BASE, 'select count(*) as n from utenti where ruolo = :r and attivo = 1');
  Db.Param('r', 'amministratore');
  Result := Db.FieldInt('n');
end;

function TUtenteDao.PerNome(const Nome: string; Utente: TUtente): Boolean;
begin
  Db.Prepare(BASE, 'select ' + COLONNE + ' from utenti where nome = :n');
  Db.Param('n', Nome);
  Result := not Db.EOF;
  if Result then
    LeggiRiga(Utente);
end;

function TUtenteDao.PerId(Id: Integer; Utente: TUtente): Boolean;
begin
  Db.Prepare(BASE, 'select ' + COLONNE + ' from utenti where id = :id');
  Db.Param('id', Id);
  Result := not Db.EOF;
  if Result then
    LeggiRiga(Utente);
end;

function TUtenteDao.PerEmail(const Email: string; Utente: TUtente): Boolean;
begin
  Result := False;
  if Email = '' then
    Exit;
  Db.Prepare(BASE, 'select ' + COLONNE + ' from utenti where email = :e');
  Db.Param('e', Email);
  Result := not Db.EOF;
  if Result then
    LeggiRiga(Utente);
end;

procedure TUtenteDao.ScriviEmail;
begin
  Db.Prepare(BASE, 'update utenti set email = :e where id = :id');
  { senza indirizzo la colonna resta vuota davvero: l'unicità non vale fra i vuoti }
  if FNuovaEmail = '' then
    Db.ParamNull('e')
  else
    Db.Param('e', FNuovaEmail);
  Db.Param('id', FQuale);
  Db.Execute;
end;

function TUtenteDao.ImpostaEmail(Id: Integer; const Email: string): Boolean;
begin
  FQuale := Id;
  FNuovaEmail := Email;
  Result := True;
  try
    Guarded(@ScriviEmail);
  except
    on EPspDuplicateKey do
      Result := False;
  end;
end;

function TUtenteDao.Elenco: TObjectList;
var
  Utente: TUtente;
begin
  Result := TObjectList.Create(True);
  try
    Db.Prepare(BASE, 'select ' + COLONNE + ' from utenti order by nome');
    while not Db.EOF do
    begin
      Utente := TUtente.Create;
      Result.Add(Utente);
      LeggiRiga(Utente);
      Db.Next;
    end;
  except
    Result.Free;
    raise;
  end;
end;

procedure TUtenteDao.Inserisci;
begin
  Db.Prepare(BASE, 'insert into utenti (nome, impronta, ruolo, attivo, creato) values (:n, :i, :r, 1, :c)');
  Db.Param('n', FNuovoNome);
  Db.Param('i', FNuovaImpronta);
  Db.Param('r', FNuovoRuolo);
  Db.Param('c', Adesso);
  Db.Execute;
end;

procedure TUtenteDao.Crea(const Nome, Impronta, Ruolo: string);
begin
  FNuovoNome := Nome;
  FNuovaImpronta := Impronta;
  FNuovoRuolo := Ruolo;
  { Guarded traduce l'errore della base: un nome doppio diventa EPspDuplicateKey }
  Guarded(@Inserisci);
end;

function TUtenteDao.Aggiorna(Id: Integer; const Ruolo: string; Attivo: Boolean): Boolean;
begin
  Db.Prepare(BASE, 'update utenti set ruolo = :r, attivo = :a where id = :id');
  Db.Param('r', Ruolo);
  Db.Param('a', Ord(Attivo));
  Db.Param('id', Id);
  Result := Db.Execute = 1;
end;

function TUtenteDao.CambiaParola(Id: Integer; const Impronta: string): Boolean;
begin
  Db.Prepare(BASE, 'update utenti set impronta = :i, versione = coalesce(versione, 0) + 1 where id = :id');
  Db.Param('i', Impronta);
  Db.Param('id', Id);
  Result := Db.Execute = 1;
end;

procedure TUtenteDao.SegnaAccesso(Id: Integer);
begin
  Db.Prepare(BASE, 'update utenti set ultimo_accesso = :t where id = :id');
  Db.Param('t', Adesso);
  Db.Param('id', Id);
  Db.Execute;
end;

end.
