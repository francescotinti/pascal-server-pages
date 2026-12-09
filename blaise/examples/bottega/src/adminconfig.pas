{ Il primo amministratore della bottega. Nome e parola d'ordine arrivano dall'ambiente del
  programma (BOTTEGA_ADMIN e BOTTEGA_ADMIN_PASSWORD), mai dalla riga di comando né dai sorgenti.
  Servono una volta sola: quando la tabella degli utenti è vuota, la guardia dell'area riservata
  crea con questi il primo amministratore; poi gli utenti stanno nella base e l'ambiente non
  conta più. In memoria resta solo l'impronta della parola.

  Parola dimenticata: avviando una volta con BOTTEGA_ADMIN_RESET=1 (insieme alle altre due),
  quell'utente viene ricreato, o riportato ad amministratore attivo, con quella parola. Va tolta
  dopo: finché c'è, il ripristino si ripete a ogni avvio. Chi può impostare l'ambiente del
  programma può già leggere e scrivere la base: non riceve nulla in più. }
unit adminconfig;

interface

procedure LoadAdminFromEnvironment;
function AdminEnabled: Boolean;
function AdminName: string;
function AdminHash: string;
{ Vero una volta sola per processo, se l'ambiente chiede il ripristino: chi lo riceve lo esegue. }
function AdminResetDue: Boolean;
{ Un'impronta che non corrisponde a nessuna parola nota: l'accesso la controlla quando il nome
  non esiste, così la risposta impiega lo stesso tempo e non dice se il nome c'è. }
function ImprontaFinta: string;
{ Le foto col nome vecchio si cercano una volta per avvio: vero per una sola fra più richieste
  insieme, finché la ricerca è da fare. Chi non riesce a finirla la rimette. }
function PrendiRicercaFotoVecchie: Boolean;
procedure RimettiRicercaFotoVecchie;

implementation

uses
  SysUtils, psppassword, psplock;

var
  StoredName, StoredHash, DummyHash: string;
  { vero finché il ripristino chiesto dall'ambiente è da fare; lo protegge ResetLock }
  ResetPending: Boolean = False;
  ResetLock: TPspLock;
  { vero finché le foto col nome vecchio non sono state cercate; lo protegge lo stesso ResetLock }
  FotoVecchieDaCercare: Boolean = True;

procedure LoadAdminFromEnvironment;
var
  Password: string;
begin
  DummyHash := PspPasswordHash('nessuno-' + PspRandomToken());
  ResetLock := TPspLock.Create();
  StoredName := LowerCase(Trim(GetEnvironmentVariable('BOTTEGA_ADMIN')));
  Password := GetEnvironmentVariable('BOTTEGA_ADMIN_PASSWORD');
  if (GetEnvironmentVariable('BOTTEGA_ADMIN_RESET') = '1') and ((StoredName = '') or (Password = '')) then
    raise Exception.Create('BOTTEGA_ADMIN_RESET: servono anche BOTTEGA_ADMIN e BOTTEGA_ADMIN_PASSWORD');
  if (StoredName = '') or (Password = '') then
  begin
    StoredName := '';
    StoredHash := '';
    Exit;
  end;
  if Length(Password) < 10 then
    raise Exception.Create('BOTTEGA_ADMIN_PASSWORD: almeno 10 caratteri');
  StoredHash := PspPasswordHash(Password);
  if GetEnvironmentVariable('BOTTEGA_ADMIN_RESET') = '1' then
    ResetPending := True;
end;

function AdminResetDue: Boolean;
begin
  { fra più richieste insieme, una sola lo vede vero }
  ResetLock.Lock();
  Result := ResetPending;
  ResetPending := False;
  ResetLock.Unlock();
end;

function PrendiRicercaFotoVecchie: Boolean;
begin
  ResetLock.Lock();
  Result := FotoVecchieDaCercare;
  FotoVecchieDaCercare := False;
  ResetLock.Unlock();
end;

procedure RimettiRicercaFotoVecchie;
begin
  ResetLock.Lock();
  FotoVecchieDaCercare := True;
  ResetLock.Unlock();
end;

function AdminEnabled: Boolean;
begin
  Result := StoredHash <> '';
end;

function AdminName: string;
begin
  Result := StoredName;
end;

function AdminHash: string;
begin
  Result := StoredHash;
end;

function ImprontaFinta: string;
begin
  Result := DummyHash;
end;

end.
