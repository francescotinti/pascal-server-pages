{ Dal percorso chiesto al file da servire: porting di src/psppaths.pas, con le stesse regole.
  Un file o una cartella il cui nome comincia con «.» o «_» non si serve mai; nulla fuori dalla
  radice, nemmeno attraverso un collegamento simbolico; solo le estensioni note.

  Blaise non passa dalla libc: il percorso reale (realpath) è calcolato qui, un pezzo alla volta. }
unit psppaths;

interface

uses
  SysUtils, StrUtils, Generics.Collections, IO.Files, Net.Sockets;

type
  TPspPathKind = (pkNone, pkPage, pkStatic);

const
  { Pagina eseguita una volta all'avvio del server, se esiste nella radice. }
  PspGlobalPage = 'global.psp';
  { Codice comune: se esiste nella radice è messo in testa a ogni pagina. }
  PspBeforePage = 'before.psp';

{ Percorso reale (assoluto, senza «.», «..» né collegamenti); '' se il file non esiste. }
function PspRealPath(const Path: string): string;

{ Root dev'essere già un percorso reale senza barra finale. }
function PspIsUnder(const Root, Full: string): Boolean;

{ Risolve PathInfo ("/a/b.psp"). Full è il percorso reale, Mime il tipo per i file statici. }
{ Il contenuto di un file; '' se non si può aprire. Al posto di ReadFile del compilatore, che
  in Blaise 0.17.0-SNAPSHOT non rilascia mai il testo che restituisce: un file servito, un file perso. }
function PspReadFile(const FileName: string): string;
{ L'inizio di un file: al più MaxBytes byte. '' se non si apre. }
function PspReadFilePrefix(const FileName: string; MaxBytes: Int): string;
function PspResolve(const Root, PathInfo: string; out Full, Mime: string): TPspPathKind;

{ Tipo MIME per estensione (con il punto, minuscola); '' se l'estensione non è servita. }
function PspMimeType(const Ext: string): string;

implementation

function _FdOpenRead(Path: Pointer): Int32; external name '_FdOpenRead';
function _FdRead(Fd: Int32; Buf: Pointer; Count: Int): Int; external name '_FdRead';
function _FsClose(Fd: Int32): Int32; external name '_FsClose';

const
  ReadChunkBytes = 65536;

function PspReadFile(const FileName: string): string;
var
  Descriptor: Int32;
  Buffer: Pointer;
  Got: Int;
  Builder: TStringBuilder;
begin
  Result := '';
  Descriptor := _FdOpenRead(Pointer(FileName));
  if Descriptor < 0 then
    Exit;
  Buffer := GetMem(ReadChunkBytes);
  Builder := TStringBuilder.Create();
  try
    while True do
    begin
      Got := _FdRead(Descriptor, Buffer, ReadChunkBytes);
      if Got <= 0 then
        Break;
      Builder.Append(BytesToString(Buffer, Int32(Got)));
    end;
    Result := Builder.ToString();
  finally
    FreeMem(Buffer);
    _FsClose(Descriptor);
  end;
end;

function PspReadFilePrefix(const FileName: string; MaxBytes: Int): string;
var
  Descriptor: Int32;
  Buffer: Pointer;
  Got, Wanted, Total: Int;
  Builder: TStringBuilder;
begin
  Result := '';
  Descriptor := _FdOpenRead(Pointer(FileName));
  if Descriptor < 0 then
    Exit;
  Buffer := GetMem(ReadChunkBytes);
  Builder := TStringBuilder.Create();
  Total := 0;
  try
    while Total < MaxBytes do
    begin
      Wanted := MaxBytes - Total;
      if Wanted > ReadChunkBytes then
        Wanted := ReadChunkBytes;
      Got := _FdRead(Descriptor, Buffer, Wanted);
      if Got <= 0 then
        Break;
      Builder.Append(BytesToString(Buffer, Int32(Got)));
      Total := Total + Got;
    end;
    Result := Builder.ToString();
  finally
    FreeMem(Buffer);
    _FsClose(Descriptor);
  end;
end;

const
  Slash = 47;
  { quanti collegamenti simbolici si seguono prima di arrendersi (un ciclo) }
  MaxLinks = 40;

function PspMimeType(const Ext: string): string;
begin
  Result := '';
  if (Ext = '.css') then Result := 'text/css; charset=utf-8'
  else if (Ext = '.js') or (Ext = '.mjs') then Result := 'text/javascript; charset=utf-8'
  else if Ext = '.json' then Result := 'application/json'
  else if (Ext = '.html') or (Ext = '.htm') then Result := 'text/html; charset=utf-8'
  else if Ext = '.txt' then Result := 'text/plain; charset=utf-8'
  else if Ext = '.xml' then Result := 'application/xml'
  else if Ext = '.csv' then Result := 'text/csv; charset=utf-8'
  else if Ext = '.png' then Result := 'image/png'
  else if (Ext = '.jpg') or (Ext = '.jpeg') then Result := 'image/jpeg'
  else if Ext = '.gif' then Result := 'image/gif'
  else if Ext = '.webp' then Result := 'image/webp'
  else if Ext = '.avif' then Result := 'image/avif'
  else if Ext = '.svg' then Result := 'image/svg+xml'
  else if Ext = '.ico' then Result := 'image/x-icon'
  else if Ext = '.woff' then Result := 'font/woff'
  else if Ext = '.woff2' then Result := 'font/woff2'
  else if Ext = '.ttf' then Result := 'font/ttf'
  else if Ext = '.pdf' then Result := 'application/pdf'
  else if Ext = '.mp4' then Result := 'video/mp4'
  else if Ext = '.webm' then Result := 'video/webm'
  else if Ext = '.mp3' then Result := 'audio/mpeg';
end;

{ L'estensione dell'ultimo pezzo, col punto; '' se non ne ha. }
function ExtensionOf(const Path: string): string;
var
  Position: Int;
begin
  Result := '';
  Position := Length(Path) - 1;
  while (Position >= 0) and (Path[Position] <> Slash) do
  begin
    if Path[Position] = 46 then
      Exit(Copy(Path, Position, Length(Path) - Position));
    Dec(Position);
  end;
end;

function PspRealPath(const Path: string): string;
var
  Pending: TList<String>;
  Pieces: TList<String>;
  Resolved, Piece, Candidate, Target: string;
  Index, Links: Int;
  Kind: TFileKind;
begin
  Result := '';
  if Path = '' then
    Exit;
  if Path[0] = Slash then
    Candidate := Path
  else
    Candidate := GetCurrentDir() + '/' + Path;
  Pending := SplitChar(Candidate, Slash);
  Resolved := '';
  Links := 0;
  Index := 0;
  while Index < Pending.Count do
  begin
    Piece := Pending[Index];
    Inc(Index);
    if (Piece = '') or (Piece = '.') then
      Continue;
    if Piece = '..' then
    begin
      while (Resolved <> '') and (Resolved[Length(Resolved) - 1] <> Slash) do
        Resolved := Copy(Resolved, 0, Length(Resolved) - 1);
      if Resolved <> '' then
        Resolved := Copy(Resolved, 0, Length(Resolved) - 1);
      Continue;
    end;
    Candidate := Resolved + '/' + Piece;
    Kind := GetFileKind(Candidate, False);
    if Kind = fkNone then
      Exit('');
    if Kind <> fkSymlink then
    begin
      { un file in mezzo al percorso: ciò che segue non può esistere }
      if (Kind <> fkDirectory) and (Index < Pending.Count) then
        Exit('');
      Resolved := Candidate;
      Continue;
    end;
    Inc(Links);
    if Links > MaxLinks then
      Exit('');
    Target := ReadSymlink(Candidate);
    if Target = '' then
      Exit('');
    { la destinazione prende il posto del collegamento; ciò che restava da leggere viene dopo }
    Pieces := SplitChar(Target, Slash);
    if Target[0] = Slash then
      Resolved := '';
    while Index < Pending.Count do
    begin
      Pieces.Add(Pending[Index]);
      Inc(Index);
    end;
    Pending := Pieces;
    Index := 0;
  end;
  if Resolved = '' then
    Resolved := '/';
  Result := Resolved;
end;

function PspIsUnder(const Root, Full: string): Boolean;
begin
  Result := (Full = Root) or (Copy(Full, 0, Length(Root) + 1) = Root + '/');
end;

{ Vero se un pezzo del percorso comincia con un punto (file nascosti) o con un trattino basso
  (cartelle e file privati del sito: le viste dei controller, i pezzi da includere). }
function HasHiddenSegment(const Path: string): Boolean;
var
  Position: Int;
begin
  Result := False;
  for Position := 0 to Length(Path) - 1 do
    if ((Path[Position] = 46) or (Path[Position] = 95)) and ((Position = 0) or (Path[Position - 1] = Slash)) then
      Exit(True);
end;

function HasByte(const Text: string; Value: UInt8): Boolean;
var
  Position: Int;
begin
  Result := False;
  for Position := 0 to Length(Text) - 1 do
    if Text[Position] = Value then
      Exit(True);
end;

function PspResolve(const Root, PathInfo: string; out Full, Mime: string): TPspPathKind;
var
  Ext: string;
begin
  Result := pkNone;
  Full := '';
  Mime := '';
  if (PathInfo = '') or (PathInfo[0] <> Slash) or HasByte(PathInfo, 0) or HasByte(PathInfo, 92) then
    Exit;
  if HasHiddenSegment(PathInfo) then
    Exit;
  Full := PspRealPath(Root + PathInfo);
  if (Full = '') or not PspIsUnder(Root, Full) then
    Exit;
  if GetFileKind(Full, True) = fkDirectory then
  begin
    Full := PspRealPath(Full + '/index.psp');
    if (Full = '') or not PspIsUnder(Root, Full) then
      Exit;
  end;
  { anche il percorso reale, relativo alla radice, non deve avere pezzi nascosti }
  if HasHiddenSegment(Copy(Full, Length(Root), Length(Full) - Length(Root))) then
    Exit;
  if GetFileKind(Full, True) <> fkFile then
    Exit;
  Ext := ExtensionOf(Full);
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
