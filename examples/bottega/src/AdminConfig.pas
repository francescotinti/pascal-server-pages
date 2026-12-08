unit AdminConfig;

{ Il primo amministratore della bottega. Nome e parola d'ordine arrivano dall'ambiente del
  programma (BOTTEGA_ADMIN e BOTTEGA_ADMIN_PASSWORD), mai dalla riga di comando né dai sorgenti.
  Servono una volta sola: quando la tabella degli utenti è vuota, la guardia dell'area riservata
  crea con questi il primo amministratore; poi gli utenti stanno nella base e l'ambiente non
  conta più. In memoria resta solo l'impronta della parola. }

{$mode objfpc}{$H+}

interface

procedure LoadAdminFromEnvironment;
function AdminEnabled: Boolean;
function AdminName: string;
function AdminHash: string;
{ Un'impronta che non corrisponde a nessuna parola nota: l'accesso la controlla quando il nome
  non esiste, così la risposta impiega lo stesso tempo e non dice se il nome c'è. }
function ImprontaFinta: string;

implementation

uses
  SysUtils, psppassword;

var
  StoredName, StoredHash, DummyHash: string;

procedure LoadAdminFromEnvironment;
var
  Password: string;
begin
  DummyHash := PspPasswordHash('nessuno-' + IntToStr(Random(MaxInt)));
  StoredName := LowerCase(Trim(GetEnvironmentVariable('BOTTEGA_ADMIN')));
  Password := GetEnvironmentVariable('BOTTEGA_ADMIN_PASSWORD');
  if (StoredName = '') or (Password = '') then
  begin
    StoredName := '';
    StoredHash := '';
    Exit;
  end;
  if Length(Password) < 10 then
    raise Exception.Create('BOTTEGA_ADMIN_PASSWORD: almeno 10 caratteri');
  StoredHash := PspPasswordHash(Password);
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
