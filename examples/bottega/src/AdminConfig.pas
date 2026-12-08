unit AdminConfig;

{ Chi amministra la bottega. Nome e parola d'ordine arrivano dall'ambiente del programma
  (BOTTEGA_ADMIN e BOTTEGA_ADMIN_PASSWORD), mai dalla riga di comando né dai sorgenti: senza,
  l'area /admin non esiste (404). In memoria resta solo l'impronta della parola. }

{$mode objfpc}{$H+}

interface

procedure LoadAdminFromEnvironment;
function AdminEnabled: Boolean;
function AdminName: string;
{ Vero se nome e parola sono quelli giusti. Costa sempre lo stesso tempo: l'impronta si
  calcola anche quando il nome è sbagliato, così la risposta non dice quale dei due lo era. }
function AdminLogin(const Name, Password: string): Boolean;

implementation

uses
  SysUtils, psppassword;

var
  StoredName, StoredHash: string;

procedure LoadAdminFromEnvironment;
var
  Password: string;
begin
  StoredName := GetEnvironmentVariable('BOTTEGA_ADMIN');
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

function AdminLogin(const Name, Password: string): Boolean;
var
  Matches: Boolean;
begin
  if not AdminEnabled then
    Exit(False);
  Matches := PspPasswordCheck(Password, StoredHash);
  Result := Matches and (Name = StoredName);
end;

end.
