unit psppaths;

{ Dal percorso di una richiesta al file sotto la radice del sito.

  Regola unica: si confronta con la radice il percorso REALE (senza "." e "..", con i collegamenti
  simbolici risolti). Ciò che non è esplicitamente ammesso non esiste:
    - le pagine .psp si eseguono, non si leggono mai come sorgente;
    - i file statici si servono solo se l'estensione è nell'elenco dei tipi MIME;
    - niente file o cartelle il cui nome comincia con "." o con "_" (né nella richiesta né nel
      percorso reale): "_viste/pagina.psp" si può includere o mostrare da un controller, non
      richiedere. }

{$mode objfpc}{$H+}

interface

uses
  SysUtils;

type
  TPspPathKind = (pkNone, pkPage, pkStatic);

{ Percorso reale; '' se il file non esiste. }
function PspRealPath(const Path: string): string;

const
  { Pagina eseguita una volta all'avvio del server, se esiste nella radice (il global.asa di ASP). }
  PspGlobalPage = 'global.psp';
  { Codice comune: se esiste nella radice è messo in testa a ogni pagina, come se ciascuna
    cominciasse con <!--#include virtual="/before.psp"-->. }
  PspBeforePage = 'before.psp';

{ Root dev'essere già un percorso reale senza barra finale. }
function PspIsUnder(const Root, Full: string): Boolean;

{ Risolve PathInfo ("/a/b.psp"). Full è il percorso reale, Mime il tipo per i file statici. }
function PspResolve(const Root, PathInfo: string; out Full, Mime: string): TPspPathKind;

{ Tipo MIME per estensione (con il punto, minuscola); '' se l'estensione non è servita. }
function PspMimeType(const Ext: string): string;

implementation

{$ifdef unix}
function c_realpath(path, resolved: PChar): PChar; cdecl; external 'c' name 'realpath';
procedure c_free(p: Pointer); cdecl; external 'c' name 'free';
{$endif}

const
  MimeTable: array[0..23, 0..1] of string = (
    ('.css', 'text/css; charset=utf-8'),
    ('.js', 'text/javascript; charset=utf-8'),
    ('.mjs', 'text/javascript; charset=utf-8'),
    ('.json', 'application/json'),
    ('.html', 'text/html; charset=utf-8'),
    ('.htm', 'text/html; charset=utf-8'),
    ('.txt', 'text/plain; charset=utf-8'),
    ('.xml', 'application/xml'),
    ('.csv', 'text/csv; charset=utf-8'),
    ('.png', 'image/png'),
    ('.jpg', 'image/jpeg'),
    ('.jpeg', 'image/jpeg'),
    ('.gif', 'image/gif'),
    ('.webp', 'image/webp'),
    ('.avif', 'image/avif'),
    ('.svg', 'image/svg+xml'),
    ('.ico', 'image/x-icon'),
    ('.woff', 'font/woff'),
    ('.woff2', 'font/woff2'),
    ('.ttf', 'font/ttf'),
    ('.pdf', 'application/pdf'),
    ('.mp4', 'video/mp4'),
    ('.webm', 'video/webm'),
    ('.mp3', 'audio/mpeg'));

function PspMimeType(const Ext: string): string;
var
  I: Integer;
begin
  for I := Low(MimeTable) to High(MimeTable) do
    if MimeTable[I, 0] = Ext then
      Exit(MimeTable[I, 1]);
  Result := '';
end;

function PspRealPath(const Path: string): string;
{$ifdef unix}
var
  P: PChar;
begin
  Result := '';
  P := c_realpath(PChar(Path), nil);
  if P <> nil then
  begin
    Result := P;
    c_free(P);
  end;
end;
{$else}
begin
  Result := ExpandFileName(Path);
  if not (FileExists(Result) or DirectoryExists(Result)) then
    Result := '';
end;
{$endif}

function PspIsUnder(const Root, Full: string): Boolean;
begin
  Result := (Full = Root) or (Copy(Full, 1, Length(Root) + 1) = Root + '/');
end;

{ Vero se un segmento del percorso comincia con un punto (file nascosti) o con un trattino basso
  (cartelle e file privati del sito: le viste dei controller, i pezzi da includere). }
function HasDotSegment(const Path: string): Boolean;
var
  I: Integer;
begin
  Result := False;
  for I := 1 to Length(Path) do
    if (Path[I] in ['.', '_']) and ((I = 1) or (Path[I - 1] = '/')) then
      Exit(True);
end;

function PspResolve(const Root, PathInfo: string; out Full, Mime: string): TPspPathKind;
var
  Ext: string;
begin
  Result := pkNone;
  Full := '';
  Mime := '';
  if (PathInfo = '') or (PathInfo[1] <> '/') or (Pos(#0, PathInfo) > 0) or (Pos('\', PathInfo) > 0) then
    Exit;
  if HasDotSegment(PathInfo) then
    Exit;
  Full := PspRealPath(Root + PathInfo);
  if (Full = '') or not PspIsUnder(Root, Full) then
    Exit;
  if DirectoryExists(Full) then
  begin
    Full := PspRealPath(Full + '/index.psp');
    if (Full = '') or not PspIsUnder(Root, Full) then
      Exit;
  end;
  { anche il percorso reale, relativo alla radice, non deve avere segmenti nascosti }
  if HasDotSegment(Copy(Full, Length(Root) + 1, MaxInt)) then
    Exit;
  if not FileExists(Full) then
    Exit;
  Ext := ExtractFileExt(Full);
  if Ext = '.psp' then
  begin
    { global.psp della radice è il codice d'avvio del sito: lo esegue il server, non un visitatore }
    if (Full <> Root + '/' + PspGlobalPage) and (Full <> Root + '/' + PspBeforePage) then
      Result := pkPage;
    Exit;
  end;
  Mime := PspMimeType(LowerCase(Ext));
  if Mime <> '' then
    Result := pkStatic;
end;

end.
