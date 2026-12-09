{ La cartella dei file caricati (--uploads): nomi ammessi, salvataggio senza mai sovrascrivere,
  elenco, cancellazione. Le regole sono quelle di src/pspengine.pas. Una pagina non vede altro
  del disco: solo file regolari di questa cartella, chiamati con nomi innocui. }
unit pspupload;

interface

uses
  SysUtils, StrUtils, Generics.Collections, IO.Files, Net.Sockets, psppaths;

const
  PspMaxUploadNameLength = 100;
  { una cartella enorme non deve fermare la pagina }
  PspMaxListedUploads = 10000;

{ Nome con cui un file può essere salvato: lettere, cifre, punto, trattino, trattino basso; non
  comincia con un punto; non è una pagina né un file da includere. }
function PspValidUploadName(const Name: string): Boolean;
{ Il nome dato dal cliente, senza cartelle. Viene dall'utente: mai da usare com'è come nome di file. }
function PspClientFileName(const Name: string): string;
{ Il nome del cliente ridotto a un nome ammesso: i caratteri non ammessi diventano «_». Può
  risultare vuoto. }
function PspSafeUploadName(const ClientName: string): string;
{ Il percorso di un file regolare della cartella (non un collegamento); '' se non c'è. }
function PspUploadPath(const Folder, Name: string): string;
{ Crea il file: falso se un file con quel nome c'è già (non si sovrascrive mai, nemmeno un
  collegamento simbolico). Solleva un'eccezione se non si riesce a creare o a scrivere: il messaggio
  comincia con Who, il nome del metodo delle pagine che salva (PspSaveUpload: Request.SaveFile). }
function PspSaveUploadAs(const Folder, Name, Data, Who: string): Boolean;
function PspSaveUpload(const Folder, Name, Data: string): Boolean;
function PspDeleteUpload(const Folder, Name: string): Boolean;
{ I nomi dei file della cartella, in ordine di byte. }
function PspListUploads(const Folder: string): TList<String>;
{ Il tipo con cui il browser può mostrare un file invece di scaricarlo; '' per gli altri. }
function PspInlineMime(const Extension: string): string;

implementation

function c_open(Path: Pointer; Flags: Int32; Mode: Int32): Int32; external name 'open';
function c_close(Fd: Int32): Int32; external name 'close';
function c_unlink(Path: Pointer): Int32; external name 'unlink';
function _FdWrite(Fd: Int32; Buf: Pointer; Count: Int): Int; external name '_FdWrite';
function c_opendir(Path: Pointer): Pointer; external name 'opendir';
function c_readdir(Handle: Pointer): Pointer; external name 'readdir';
function c_closedir(Handle: Pointer): Int32; external name 'closedir';
function c_strlen(Text: Pointer): Int; external name 'strlen';

const
  { O_WRONLY or O_CREAT or O_EXCL or O_NOFOLLOW su Linux }
  CreateNewFlags = 131265;
  { rw-r----- }
  NewFileMode = 416;
  { dove comincia il nome in una «struct dirent» di Linux a 64 bit (glibc e musl) }
  DirentNameOffset = 19;

{ Lettere, cifre, punto, trattino, trattino basso. }
function IsNameByte(Code: Int): Boolean;
begin
  Result := ((Code >= 65) and (Code <= 90)) or ((Code >= 97) and (Code <= 122)) or ((Code >= 48) and (Code <= 57))
    or (Code = 46) or (Code = 45) or (Code = 95);
end;

function ExtensionOf(const Name: string): string;
var
  Position: Int;
begin
  Result := '';
  for Position := Length(Name) - 1 downto 0 do
    if Name[Position] = 46 then
      Exit(Copy(Name, Position, Length(Name) - Position));
end;

function PspValidUploadName(const Name: string): Boolean;
var
  Position: Int;
  Extension: string;
begin
  Result := (Name <> '') and (Length(Name) <= PspMaxUploadNameLength) and (Name[0] <> 46);
  if not Result then
    Exit;
  for Position := 0 to Length(Name) - 1 do
    if not IsNameByte(Name[Position]) then
      Exit(False);
  Extension := LowerCase(ExtensionOf(Name));
  Result := (Extension <> '.psp') and (Extension <> '.inc');
end;

function PspClientFileName(const Name: string): string;
var
  Position: Int;
begin
  Result := Name;
  for Position := Length(Name) - 1 downto 0 do
    if (Name[Position] = 47) or (Name[Position] = 92) then
      Exit(Copy(Name, Position + 1, Length(Name) - Position - 1));
end;

function PspSafeUploadName(const ClientName: string): string;
var
  Builder: TStringBuilder;
  Position: Int;
  Plain, Extension: string;
begin
  Plain := PspClientFileName(ClientName);
  Builder := TStringBuilder.Create();
  for Position := 0 to Length(Plain) - 1 do
    if IsNameByte(Plain[Position]) then
      Builder.AppendByte(Plain[Position])
    else
      Builder.AppendByte(95);
  Result := Builder.ToString();
  while (Result <> '') and (Result[0] = 46) do
    Result := Copy(Result, 1, Length(Result) - 1);
  if Length(Result) > PspMaxUploadNameLength then
  begin
    Extension := ExtensionOf(Result);
    if Length(Extension) > 10 then
      Extension := '';
    Result := Copy(Result, 0, PspMaxUploadNameLength - Length(Extension)) + Extension;
  end;
  if not PspValidUploadName(Result) then
    Result := '';
end;

function PspUploadPath(const Folder, Name: string): string;
begin
  Result := '';
  if (Folder = '') or not PspValidUploadName(Name) then
    Exit;
  if GetFileKind(Folder + '/' + Name, False) = fkFile then
    Result := Folder + '/' + Name;
end;

function PspSaveUpload(const Folder, Name, Data: string): Boolean;
begin
  Result := PspSaveUploadAs(Folder, Name, Data, 'Request.SaveFile');
end;

function PspSaveUploadAs(const Folder, Name, Data, Who: string): Boolean;
var
  Target, Rest: string;
  Descriptor: Int32;
  Written, Got: Int;
  Complete: Boolean;
begin
  Target := Folder + '/' + Name;
  Descriptor := c_open(Pointer(Target), CreateNewFlags, NewFileMode);
  if Descriptor < 0 then
  begin
    { c'è già qualcosa con quel nome (anche un collegamento): non è un errore, è un «no» }
    if GetFileKind(Target, False) <> fkNone then
      Exit(False);
    raise Exception.Create(Who + ': impossibile creare il file');
  end;
  Complete := False;
  try
    { Pointer(Data), non @Data[0]: prendere l'indirizzo di un byte di un testo condiviso lo
      rilascia una volta di troppo (Blaise 0.17.0-SNAPSHOT), e chi lo possiede resta con memoria liberata }
    Written := 0;
    Rest := Data;
    while Written < Length(Data) do
    begin
      Got := _FdWrite(Descriptor, Pointer(Rest), Length(Rest));
      if Got <= 0 then
        Break;
      Written := Written + Got;
      { una scrittura parziale: si riparte da ciò che manca }
      if Written < Length(Data) then
        Rest := Copy(Data, Written, Length(Data) - Written);
    end;
    Complete := Written = Length(Data);
  finally
    c_close(Descriptor);
    { un file a metà non resta }
    if not Complete then
      c_unlink(Pointer(Target));
  end;
  if not Complete then
    raise Exception.Create(Who + ': scrittura non riuscita');
  Result := True;
end;

function PspDeleteUpload(const Folder, Name: string): Boolean;
var
  Path: string;
begin
  Path := PspUploadPath(Folder, Name);
  Result := (Path <> '') and (c_unlink(Pointer(Path)) = 0);
end;

function ComesBefore(const Left, Right: string): Boolean;
var
  Position, Shorter: Int;
begin
  Shorter := Length(Left);
  if Length(Right) < Shorter then
    Shorter := Length(Right);
  for Position := 0 to Shorter - 1 do
    if Left[Position] <> Right[Position] then
      Exit(Left[Position] < Right[Position]);
  Result := Length(Left) < Length(Right);
end;

{ Ordinamento per fusione: l'elenco può avere migliaia di nomi. }
function Sorted(Names: TList<String>): TList<String>;
var
  Left, Right: TList<String>;
  Index, LeftIndex, RightIndex: Int;
begin
  if Names.Count < 2 then
    Exit(Names);
  Left := TList<String>.Create();
  Right := TList<String>.Create();
  for Index := 0 to Names.Count - 1 do
    if Index < Names.Count div 2 then
      Left.Add(Names[Index])
    else
      Right.Add(Names[Index]);
  Left := Sorted(Left);
  Right := Sorted(Right);
  Result := TList<String>.Create();
  LeftIndex := 0;
  RightIndex := 0;
  while (LeftIndex < Left.Count) or (RightIndex < Right.Count) do
    if (RightIndex >= Right.Count) or ((LeftIndex < Left.Count) and not ComesBefore(Right[RightIndex], Left[LeftIndex])) then
    begin
      Result.Add(Left[LeftIndex]);
      Inc(LeftIndex);
    end
    else
    begin
      Result.Add(Right[RightIndex]);
      Inc(RightIndex);
    end;
end;

{ La cartella si legge con opendir e readdir di libc: ListDirectory di Blaise 0.17.0-SNAPSHOT perde memoria
  a ogni chiamata, in proporzione ai file (un centinaio di byte l'uno). }
function PspListUploads(const Folder: string): TList<String>;
var
  Handle, Entry, NameStart: Pointer;
  Name: string;
begin
  Result := TList<String>.Create();
  if Folder = '' then
    Exit;
  Handle := c_opendir(Pointer(Folder));
  if Handle = nil then
    Exit;
  try
    Entry := c_readdir(Handle);
    while (Entry <> nil) and (Result.Count < PspMaxListedUploads) do
    begin
      NameStart := Pointer(UInt64(Entry) + DirentNameOffset);
      Name := BytesToString(NameStart, c_strlen(NameStart));
      { solo file regolari con un nome ammesso: niente cartelle, collegamenti, file nascosti }
      if PspUploadPath(Folder, Name) <> '' then
        Result.Add(Name);
      Entry := c_readdir(Handle);
    end;
  finally
    c_closedir(Handle);
  end;
  Result := Sorted(Result);
end;

function PspInlineMime(const Extension: string): string;
begin
  case Extension of
    '.png': Result := 'image/png';
    '.jpg', '.jpeg': Result := 'image/jpeg';
    '.gif': Result := 'image/gif';
    '.webp': Result := 'image/webp';
    '.avif': Result := 'image/avif';
    '.pdf': Result := 'application/pdf';
    '.txt': Result := 'text/plain; charset=utf-8';
    '.mp4': Result := 'video/mp4';
    '.webm': Result := 'video/webm';
    '.mp3': Result := 'audio/mpeg';
  else
    Result := '';
  end;
end;

end.
