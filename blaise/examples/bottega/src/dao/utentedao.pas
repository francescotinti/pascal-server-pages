{ Gli utenti dell'area riservata. Della parola d'ordine qui passa solo l'impronta. }
unit utentedao;

interface

uses
  SysUtils, Generics.Collections, pspformat, basedao, utentemodel;

type
  TUtenteDao = class(TBaseDao)
  private
    FNuovoNome, FNuovaImpronta, FNuovoRuolo, FNuovaEmail: string;
    FQuale: Int;
    procedure Inserisci;
    procedure ScriviEmail;
    procedure LeggiRiga(Utente: TUtente);
  public
    function Quanti: Int;
    function AmministratoriAttivi: Int;
    function PerNome(const Nome: string; Utente: TUtente): Boolean;
    function PerId(Id: Int; Utente: TUtente): Boolean;
    function PerEmail(const Email: string; Utente: TUtente): Boolean;
    { L'indirizzo di posta ('' lo toglie). Falso se è già di un altro utente. }
    function ImpostaEmail(Id: Int; const Email: string): Boolean;
    { Tutti, in ordine di nome: la lista è di chi chiama. }
    function Elenco: TList<TUtente>;
    { Solleva EPspDuplicateKey (pspdao) se il nome c'è già. }
    procedure Crea(const Nome, Impronta, Ruolo: string);
    function Aggiorna(Id: Int; const Ruolo: string; Attivo: Boolean): Boolean;
    { Cambia anche la versione: le sessioni aperte con la parola di prima non valgono più. }
    function CambiaParola(Id: Int; const Impronta: string): Boolean;
    procedure SegnaAccesso(Id: Int);
  end;

implementation

uses
  pspdao;

const
  COLONNE = 'id, nome, impronta, ruolo, attivo, creato, ultimo_accesso, email, versione';

function Adesso: string;
begin
  Result := PspFormatDateTime('yyyy-mm-dd hh:nn', PspNow());
end;

procedure TUtenteDao.LeggiRiga(Utente: TUtente);
begin
  Utente.Id := Int(Db().FieldInt('id'));
  Utente.Nome := Db().Field('nome');
  Utente.Impronta := Db().Field('impronta');
  Utente.Ruolo := Db().Field('ruolo');
  Utente.Attivo := Int(Db().FieldInt('attivo')) = 1;
  Utente.Creato := Db().Field('creato');
  Utente.UltimoAccesso := Db().Field('ultimo_accesso');
  Utente.Email := Db().Field('email');
  Utente.Versione := Int(Db().FieldInt('versione'));
end;

function TUtenteDao.Quanti: Int;
begin
  Db().Prepare(BASE, 'select count(*) as n from utenti');
  Result := Int(Db().FieldInt('n'));
end;

function TUtenteDao.AmministratoriAttivi: Int;
begin
  Db().Prepare(BASE, 'select count(*) as n from utenti where ruolo = :r and attivo = 1');
  Db().ParamText('r', 'amministratore');
  Result := Int(Db().FieldInt('n'));
end;

function TUtenteDao.PerNome(const Nome: string; Utente: TUtente): Boolean;
begin
  Db().Prepare(BASE, 'select ' + COLONNE + ' from utenti where nome = :n');
  Db().ParamText('n', Nome);
  Result := not Db().EOF();
  if Result then
    LeggiRiga(Utente);
end;

function TUtenteDao.PerId(Id: Int; Utente: TUtente): Boolean;
begin
  Db().Prepare(BASE, 'select ' + COLONNE + ' from utenti where id = :id');
  Db().ParamInteger('id', Id);
  Result := not Db().EOF();
  if Result then
    LeggiRiga(Utente);
end;

function TUtenteDao.PerEmail(const Email: string; Utente: TUtente): Boolean;
begin
  Result := False;
  if Email = '' then
    Exit;
  Db().Prepare(BASE, 'select ' + COLONNE + ' from utenti where email = :e');
  Db().ParamText('e', Email);
  Result := not Db().EOF();
  if Result then
    LeggiRiga(Utente);
end;

procedure TUtenteDao.ScriviEmail;
begin
  Db().Prepare(BASE, 'update utenti set email = :e where id = :id');
  { senza indirizzo la colonna resta vuota davvero: l'unicità non vale fra i vuoti }
  if FNuovaEmail = '' then
    Db().ParamNull('e')
  else
    Db().ParamText('e', FNuovaEmail);
  Db().ParamInteger('id', FQuale);
  Db().Execute();
end;

function TUtenteDao.ImpostaEmail(Id: Int; const Email: string): Boolean;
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

function TUtenteDao.Elenco: TList<TUtente>;
var
  Utente: TUtente;
begin
  Result := TList<TUtente>.Create();
  begin
    Db().Prepare(BASE, 'select ' + COLONNE + ' from utenti order by nome');
    while not Db().EOF() do
    begin
      Utente := TUtente.Create();
      Result.Add(Utente);
      LeggiRiga(Utente);
      Db().Next();
    end;
  end;
end;

procedure TUtenteDao.Inserisci;
begin
  Db().Prepare(BASE, 'insert into utenti (nome, impronta, ruolo, attivo, creato) values (:n, :i, :r, 1, :c)');
  Db().ParamText('n', FNuovoNome);
  Db().ParamText('i', FNuovaImpronta);
  Db().ParamText('r', FNuovoRuolo);
  Db().ParamText('c', Adesso());
  Db().Execute();
end;

procedure TUtenteDao.Crea(const Nome, Impronta, Ruolo: string);
begin
  FNuovoNome := Nome;
  FNuovaImpronta := Impronta;
  FNuovoRuolo := Ruolo;
  { Guarded traduce l'errore della base: un nome doppio diventa EPspDuplicateKey }
  Guarded(@Inserisci);
end;

function TUtenteDao.Aggiorna(Id: Int; const Ruolo: string; Attivo: Boolean): Boolean;
begin
  Db().Prepare(BASE, 'update utenti set ruolo = :r, attivo = :a where id = :id');
  Db().ParamText('r', Ruolo);
  Db().ParamInteger('a', Ord(Attivo));
  Db().ParamInteger('id', Id);
  Result := Db().Execute() = 1;
end;

function TUtenteDao.CambiaParola(Id: Int; const Impronta: string): Boolean;
begin
  Db().Prepare(BASE, 'update utenti set impronta = :i, versione = coalesce(versione, 0) + 1 where id = :id');
  Db().ParamText('i', Impronta);
  Db().ParamInteger('id', Id);
  Result := Db().Execute() = 1;
end;

procedure TUtenteDao.SegnaAccesso(Id: Int);
begin
  Db().Prepare(BASE, 'update utenti set ultimo_accesso = :t where id = :id');
  Db().ParamText('t', Adesso());
  Db().ParamInteger('id', Id);
  Db().Execute();
end;

end.
