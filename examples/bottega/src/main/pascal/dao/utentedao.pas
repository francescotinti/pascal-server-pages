{ Gli utenti dell'area riservata. Della parola d'ordine qui passa solo l'impronta.

  Leggere, contare, elencare e creare sono le operazioni del DAO generico (TPspEntityDao): come
  TUtente sta nella tabella utenti lo dice il file del sito, colonna per colonna (<entity
  class="TUtente" … auto="false">, alla maniera di un file hbm di Hibernate). L'impronta, la
  versione e le date sono proprietà della sezione public di TUtente: conservate, mai mostrate.

  Le scritture di una o due colonne (la parola, il ruolo, la posta, l'ultimo accesso) passano dalla
  sessione: si prende l'utente con Find, si cambia la proprietà e Flush scrive quella colonna
  sola. Non c'è SQL in questo DAO. Riscrivere la riga intera (Update) da un oggetto letto prima
  potrebbe invece rimettere un'impronta vecchia sopra una appena cambiata. }
unit utentedao;

interface

uses
  SysUtils, Generics.Collections, DateUtils, pspbean, pspdao, psporm, utentemodel;

type
  TUtenteDao = class(TPspEntityDao)
  private
    { Il primo che somiglia all'esempio, dentro Utente; se non c'è, Utente resta com'è. }
    function Primo(Esempio: TPspExample; Utente: TUtente): Boolean;
    { Ciò che sta nella tabella, da una riga letta a un oggetto che può avere già dell'altro
      (Permesso, che decide la guardia). Una colonna vuota svuota la proprietà. }
    procedure Riporta(Letto, Utente: TUtente);
  protected
    function NewEntity: TPspBean; override;
    { in ordine di nome }
    procedure DefaultOrder(Into: TPspExample); override;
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

{ Senza frazioni di secondo: nella base resta «2026-12-19 18:05:09». }
function Adesso: TDateTime;
begin
  Result := LocalNow(SystemOffset());
  Result.Time.Nanosecond := 0;
end;

function TUtenteDao.NewEntity: TPspBean;
begin
  Result := TUtente.Create();
end;

procedure TUtenteDao.DefaultOrder(Into: TPspExample);
begin
  Into.OrderBy('Nome');
end;

procedure TUtenteDao.Riporta(Letto, Utente: TUtente);
begin
  Utente.Id := Letto.Id;
  Utente.Nome := Letto.Nome;
  Utente.Impronta := Letto.Impronta;
  Utente.Ruolo := Letto.Ruolo;
  Utente.Attivo := Letto.Attivo;
  Utente.Creato := Letto.Creato;
  Utente.UltimoAccesso := Letto.UltimoAccesso;
  Utente.Email := Letto.Email;
  Utente.Versione := Letto.Versione;
end;

function TUtenteDao.Primo(Esempio: TPspExample; Utente: TUtente): Boolean;
var
  Letto: TUtente;
begin
  Letto := TUtente.Create();
  Result := FindFirst(Esempio, Letto);
  if Result then
    Riporta(Letto, Utente);
end;

function TUtenteDao.Quanti: Int;
begin
  Result := Int(Count());
end;

function TUtenteDao.AmministratoriAttivi: Int;
begin
  Result := Int(CountFiltered(TPspExample.Create(nil).WhereText('Ruolo', pcEqual, 'amministratore').WhereBoolean('Attivo', True)));
end;

function TUtenteDao.PerNome(const Nome: string; Utente: TUtente): Boolean;
begin
  { un criterio e non un esempio: un nome vuoto deve trovare nessuno, non «tutti» }
  Result := Primo(TPspExample.Create(nil).WhereText('Nome', pcEqual, Nome), Utente);
end;

function TUtenteDao.PerId(Id: Int; Utente: TUtente): Boolean;
var
  Letto: TUtente;
begin
  Letto := TUtente.Create();
  Result := Get(Id, Letto);
  if Result then
    Riporta(Letto, Utente);
end;

function TUtenteDao.PerEmail(const Email: string; Utente: TUtente): Boolean;
begin
  Result := False;
  if Email = '' then
    Exit;
  Result := Primo(TPspExample.Create(nil).WhereText('Email', pcEqual, Email), Utente);
end;

function TUtenteDao.ImpostaEmail(Id: Int; const Email: string): Boolean;
var
  Utente: TUtente;
begin
  Result := True;
  Utente := TUtente(Find(Id));
  if Utente = nil then
    Exit;
  { senza indirizzo la colonna resta vuota davvero (empty-null nel file del sito): l'unicità non
    vale fra i vuoti }
  Utente.Email := Email;
  try
    Flush();
  except
    on EPspDuplicateKey do
    begin
      { l'indirizzo è di un altro: l'oggetto col valore rifiutato non deve restare seguito }
      Evict(Utente);
      Result := False;
    end;
  end;
end;

function TUtenteDao.Elenco: TList<TUtente>;
var
  Trovati: TList<TPspBean>;
  Indice: Int;
begin
  Result := TList<TUtente>.Create();
  Trovati := TList<TPspBean>.Create();
  FindFiltered(nil, Trovati);
  for Indice := 0 to Trovati.Count - 1 do
    Result.Add(TUtente(Trovati[Indice]));
end;

procedure TUtenteDao.Crea(const Nome, Impronta, Ruolo: string);
var
  Nuovo: TUtente;
begin
  Nuovo := TUtente.Create();
  Nuovo.Nome := Nome;
  Nuovo.Impronta := Impronta;
  Nuovo.Ruolo := Ruolo;
  Nuovo.Attivo := True;
  Nuovo.Creato := Adesso();
  { un nome doppio è un EPspDuplicateKey; la posta e l'ultimo accesso nascono vuoti (NULL) }
  Save(Nuovo);
end;

function TUtenteDao.Aggiorna(Id: Int; const Ruolo: string; Attivo: Boolean): Boolean;
var
  Utente: TUtente;
begin
  Utente := TUtente(Find(Id));
  Result := Utente <> nil;
  if not Result then
    Exit;
  Utente.Ruolo := Ruolo;
  Utente.Attivo := Attivo;
  { si scrivono le colonne cambiate: se il ruolo è quello di prima, solo «attivo» }
  Flush();
end;

function TUtenteDao.CambiaParola(Id: Int; const Impronta: string): Boolean;
var
  Utente: TUtente;
begin
  Utente := TUtente(Find(Id));
  Result := Utente <> nil;
  if not Result then
    Exit;
  Utente.Impronta := Impronta;
  { una versione mai scritta (NULL) si legge zero }
  Utente.Versione := Utente.Versione + 1;
  Flush();
end;

procedure TUtenteDao.SegnaAccesso(Id: Int);
var
  Utente: TUtente;
begin
  Utente := TUtente(Find(Id));
  if Utente = nil then
    Exit;
  Utente.UltimoAccesso := Adesso();
  Flush();
end;

end.
