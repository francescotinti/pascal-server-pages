{ I file caricati: lettura di un modulo multipart/form-data, nomi ammessi, cartella dei file
  salvati, tipo e misure di un'immagine. I risultati attesi sono quelli misurati sulla versione per
  Free Pascal con le stesse richieste e le stesse immagini (tests/immagini). }
unit Upload.Tests;

interface

uses
  blaise.testing, SysUtils, StrUtils, Streams, IO.Files, Generics.Collections, psppaths, psphttp,
  pspmultipart, pspupload, pspimageinfo;

type
  TUploadTests = class(TTestCase)
  private
    FFolder: string;
    FFields: TPspPairs;
    FFiles: TList<TPspUpload>;
    procedure Parse(const ContentType, Body: string);
    function Image(const Name: string): string;
    function Measured(const Name: string): string;
  protected
    procedure SetUp; override;
    procedure TearDown; override;
  published
    procedure FieldsAndFilesComeInTheOrderSent;
    procedure AnEmptyFileIsStillAFile;
    procedure IncompleteBodiesAreNotRead;
    procedure BoundaryAndHeaderForms;
    procedure BinaryContentIsKeptByteForByte;
    procedure NamesThatCanBeSaved;
    procedure ClientNamesBecomeSafe;
    procedure SavingNeverOverwrites;
    procedure ListIsSortedAndFiltered;
    procedure DeletingOnlyRegularFilesOfTheFolder;
    procedure KindComesFromTheBytes;
    procedure ImageSizesFromTheHeaders;
    procedure BrokenImagesGiveZero;
    procedure InlineTypes;
  end;

implementation

function c_symlink(Target, LinkPath: Pointer): Int32; external name 'symlink';

const
  Line = #13#10;

{ Count volte lo stesso byte. }
function Repeated(Code: Int; Count: Int): string;
var
  Builder: TStringBuilder;
  Index: Int;
begin
  Builder := TStringBuilder.Create();
  for Index := 1 to Count do
    Builder.AppendByte(UInt8(Code));
  Result := Builder.ToString();
end;

procedure TUploadTests.SetUp;
begin
  FFolder := ExcludeTrailingPathDelimiter(GetTempDir()) + '/pspupload-' + IntToStr(GetProcessID());
  ForceDirectories(FFolder + '/caricati');
  FFolder := PspRealPath(FFolder + '/caricati');
end;

procedure TUploadTests.TearDown;
begin
  DeleteTree(ExtractFileDir(FFolder));
end;

procedure TUploadTests.Parse(const ContentType, Body: string);
begin
  FFields := TPspPairs.Create();
  FFiles := TList<TPspUpload>.Create();
  PspParseMultipart(ContentType, Body, FFields, FFiles);
end;

{ Un'immagine di tests/immagini: PasBuild avvia i test da un'altra cartella, si prova da più punti. }
function TUploadTests.Image(const Name: string): string;
begin
  Result := PspReadFile('../tests/immagini/' + Name);
  if Result = '' then
    Result := PspReadFile('../../tests/immagini/' + Name);
  if Result = '' then
    Result := PspReadFile('../../../tests/immagini/' + Name);
  if Result = '' then
    Result := PspReadFile('tests/immagini/' + Name);
  AssertTrue('tests/immagini/' + Name + ' non si legge', Result <> '');
end;

function TUploadTests.Measured(const Name: string): string;
var
  Width, Height: Int;
begin
  PspImageSizeOfBytes(Image(Name), Width, Height);
  Result := PspKindOfBytes(Image(Name)) + ' ' + IntToStr(Width) + 'x' + IntToStr(Height);
end;

procedure TUploadTests.FieldsAndFilesComeInTheOrderSent;
begin
  Parse('multipart/form-data; boundary=XYZ',
    '--XYZ' + Line + 'Content-Disposition: form-data; name="allegato"; filename="a.txt"' + Line
    + 'Content-Type: text/plain' + Line + Line + 'primo' + Line
    + '--XYZ' + Line + 'Content-Disposition: form-data; name="allegato"; filename="b.pdf"' + Line
    + 'Content-Type: application/pdf' + Line + Line + '%PDF-1.4' + Line
    + '--XYZ' + Line + 'Content-Disposition: form-data; name="testo"' + Line + Line + 'uno' + Line
    + '--XYZ' + Line + 'Content-Disposition: form-data; name="testo"' + Line + Line + 'due' + Line
    + '--XYZ--' + Line);
  AssertEquals(2, FFiles.Count);
  AssertEquals('allegato', FFiles[0].FieldName);
  AssertEquals('a.txt', FFiles[0].FileName);
  AssertEquals('text/plain', FFiles[0].ContentType);
  AssertEquals('primo', FFiles[0].Data);
  AssertEquals('b.pdf', FFiles[1].FileName);
  AssertEquals('application/pdf', FFiles[1].ContentType);
  AssertEquals('%PDF-1.4', FFiles[1].Data);
  { di un campo ripetuto il primo valore è il primo inviato, come in un modulo normale }
  AssertEquals('uno', FFields.First('testo'));
  AssertEquals(2, FFields.CountOf('testo'));
  AssertEquals('due', FFields.Item('testo', 2));
  { di un file, fra i campi resta il nome dato dal cliente }
  AssertEquals('a.txt', FFields.First('allegato'));
end;

procedure TUploadTests.AnEmptyFileIsStillAFile;
begin
  Parse('multipart/form-data; boundary=XYZ',
    '--XYZ' + Line + 'Content-Disposition: form-data; name="allegato"; filename="vuoto.bin"' + Line
    + 'Content-Type: application/octet-stream' + Line + Line + Line
    + '--XYZ' + Line + 'Content-Disposition: form-data; name="senza"; filename=""' + Line + Line + 'testo' + Line
    + '--XYZ' + Line + 'Content-Disposition: form-data; name="vuoto"' + Line + Line + Line
    + '--XYZ--' + Line);
  { un file di zero byte con un nome è un file caricato }
  AssertEquals(1, FFiles.Count);
  AssertEquals('vuoto.bin', FFiles[0].FileName);
  AssertEquals(0, Length(FFiles[0].Data));
  AssertEquals('vuoto.bin', FFields.First('allegato'));
  { senza nome di file (il campo lasciato vuoto dal browser) è un campo qualunque }
  AssertEquals('testo', FFields.First('senza'));
  AssertEquals('', FFields.First('vuoto'));
  AssertEquals(1, FFields.CountOf('vuoto'));
end;

procedure TUploadTests.IncompleteBodiesAreNotRead;
begin
  Parse('multipart/form-data; boundary=XYZ',
    '--XYZ' + Line + 'Content-Disposition: form-data; name="testo"' + Line + Line + 'ciao' + Line
    + '--XYZ' + Line + 'Content-Disposition: form-data; name="allegato"; filename="t.txt"' + Line + Line + 'tronco');
  AssertEquals(0, FFiles.Count);
  AssertEquals(0, FFields.Names.Count);
  AssertFalse(PspMultipartIsComplete('multipart/form-data; boundary=XYZ', '--XYZ' + Line + 'senza fine'));
  AssertTrue(PspMultipartIsComplete('multipart/form-data; boundary=XYZ', '--XYZ--' + Line));
  { deve cominciare col confine: niente testo prima }
  AssertFalse(PspMultipartIsComplete('multipart/form-data; boundary=XYZ', 'prima' + Line + '--XYZ--' + Line));
  AssertFalse(PspMultipartIsComplete('multipart/form-data', '--XYZ--'));
  AssertFalse(PspMultipartIsComplete('multipart/form-data; boundary=', '----'));
  { un confine che non è quello dichiarato }
  Parse('multipart/form-data; boundary=XYZ',
    '--ABC' + Line + 'Content-Disposition: form-data; name="testo"' + Line + Line + 'ciao' + Line + '--ABC--' + Line);
  AssertEquals(0, FFields.Names.Count);
  Parse('multipart/form-data', 'abc');
  AssertEquals(0, FFields.Names.Count);
  Parse('multipart/form-data; boundary=XYZ', '');
  AssertEquals(0, FFields.Names.Count);
end;

procedure TUploadTests.BoundaryAndHeaderForms;
begin
  AssertTrue(PspIsMultipart('Multipart/Form-Data; boundary=x'));
  AssertEquals('x', PspMultipartBoundary('Multipart/Form-Data; boundary=x'));
  AssertEquals('un confine', PspMultipartBoundary('multipart/form-data; BOUNDARY="un confine"; charset=utf-8'));
  AssertEquals('a=b', PspMultipartBoundary('multipart/form-data; charset=utf-8; boundary=a=b ; altro=1'));
  AssertEquals('', PspMultipartBoundary('multipart/form-data'));
  { il confine seguito da un altro parametro }
  Parse('multipart/form-data; boundary=XYZ; charset=utf-8',
    '--XYZ' + Line + 'Content-Disposition: form-data; name="testo"' + Line + Line + 'ciao' + Line + '--XYZ--' + Line);
  AssertEquals('ciao', FFields.First('testo'));
  AssertFalse(PspIsMultipart('application/x-www-form-urlencoded'));
  { confine fra virgolette; nome senza virgolette; parte senza tipo; parte senza nome }
  Parse('multipart/form-data; boundary="un confine"',
    '--un confine' + Line + 'Content-Type: text/plain' + Line + Line + 'orfano' + Line
    + '--un confine' + Line + 'Content-Disposition: form-data; name="allegato"; filename="senza tipo.txt"' + Line + Line
    + 'corpo' + Line
    + '--un confine' + Line + 'content-disposition: form-data; name=testo' + Line + Line + 'senza virgolette' + Line
    + '--un confine--' + Line);
  AssertEquals(1, FFiles.Count);
  AssertEquals('senza tipo.txt', FFiles[0].FileName);
  AssertEquals('', FFiles[0].ContentType);
  AssertEquals('corpo', FFiles[0].Data);
  AssertEquals('senza virgolette', FFields.First('testo'));
  AssertEquals('orfano', FFields.First('DummyFileItem0'));
  { un nome con le virgolette arriva come lo manda curl, con %22 }
  Parse('multipart/form-data; boundary=XYZ',
    '--XYZ' + Line + 'Content-Disposition: form-data; name="f"; filename="a%22b; c=d.txt"' + Line + Line + 'x' + Line
    + '--XYZ--' + Line);
  AssertEquals('a%22b; c=d.txt', FFiles[0].FileName);
end;

procedure TUploadTests.BinaryContentIsKeptByteForByte;
var
  Photo, Body: string;
begin
  Photo := Image('dritta.jpg');
  { il contenuto ha dentro a capo e trattini: conta solo il confine intero }
  Body := '--XYZ' + Line + 'Content-Disposition: form-data; name="foto"; filename="dritta.jpg"' + Line
    + 'Content-Type: image/jpeg' + Line + Line + Photo + Line
    + '--XYZ' + Line + 'Content-Disposition: form-data; name="righe"; filename="righe.txt"' + Line + Line
    + 'uno' + Line + '--XY' + Line + Line + 'due' + Line + Line
    + '--XYZ--' + Line;
  Parse('multipart/form-data; boundary=XYZ', Body);
  AssertEquals(2, FFiles.Count);
  AssertEquals('uno' + Line + '--XY' + Line + Line + 'due' + Line, FFiles[1].Data);
  AssertEquals(Length(Photo), Length(FFiles[0].Data));
  AssertTrue('la foto è cambiata', FFiles[0].Data = Photo);
end;

procedure TUploadTests.NamesThatCanBeSaved;
begin
  AssertTrue(PspValidUploadName('foto-1_b.JPG'));
  AssertTrue(PspValidUploadName('passwd'));
  AssertTrue(PspValidUploadName(Repeated(97, 100)));
  AssertFalse(PspValidUploadName(Repeated(97, 101)));
  AssertFalse(PspValidUploadName(''));
  AssertFalse(PspValidUploadName('.htaccess'));
  AssertFalse(PspValidUploadName('../fuori.txt'));
  AssertFalse(PspValidUploadName('a/b.txt'));
  AssertFalse(PspValidUploadName('a b.txt'));
  AssertFalse(PspValidUploadName('città.txt'));
  AssertFalse(PspValidUploadName('pagina.psp'));
  AssertFalse(PspValidUploadName('pagina.PSP'));
  AssertFalse(PspValidUploadName('pezzo.inc'));
  AssertFalse(PspValidUploadName('a' + #0 + 'b'));
  AssertTrue(PspValidUploadName('pagina.psp.txt'));
end;

procedure TUploadTests.ClientNamesBecomeSafe;
begin
  AssertEquals('passwd', PspClientFileName('../../etc/passwd'));
  AssertEquals('foto bella.JPG', PspClientFileName('C:\Users\ada\foto bella.JPG'));
  AssertEquals('', PspClientFileName('cartella/'));
  AssertEquals('passwd', PspSafeUploadName('../../etc/passwd'));
  AssertEquals('foto_bella.JPG', PspSafeUploadName('C:\Users\ada\foto bella.JPG'));
  AssertEquals('htaccess', PspSafeUploadName('.htaccess'));
  AssertEquals('htaccess', PspSafeUploadName('...htaccess'));
  { ogni byte non ammesso diventa un trattino basso: le lettere accentate ne hanno due }
  AssertEquals('citt_____.txt', PspSafeUploadName('città è.txt'));
  AssertEquals('a_22b.txt', PspSafeUploadName('a%22b.txt'));
  AssertEquals('', PspSafeUploadName('cattiva.psp'));
  AssertEquals('', PspSafeUploadName(''));
  AssertEquals('', PspSafeUploadName('...'));
  { un nome troppo lungo si accorcia tenendo l'estensione }
  AssertEquals(Repeated(97, 96) + '.jpg', PspSafeUploadName(Repeated(97, 150) + '.jpg'));
  AssertEquals(100, Length(PspSafeUploadName(Repeated(97, 90) + '.' + Repeated(98, 40))));
end;

procedure TUploadTests.SavingNeverOverwrites;
var
  Raised: Boolean;
begin
  AssertTrue(PspSaveUpload(FFolder, 'nota.txt', 'solo testo' + #10));
  AssertEquals('solo testo' + #10, PspReadFile(FFolder + '/nota.txt'));
  AssertFalse('un nome che c''è già non si sovrascrive', PspSaveUpload(FFolder, 'nota.txt', 'altro'));
  AssertEquals('solo testo' + #10, PspReadFile(FFolder + '/nota.txt'));
  { i byte restano quelli }
  AssertTrue(PspSaveUpload(FFolder, 'foto.jpg', Image('girata.jpg')));
  AssertTrue(PspReadFile(FFolder + '/foto.jpg') = Image('girata.jpg'));
  AssertEquals(FFolder + '/foto.jpg', PspUploadPath(FFolder, 'foto.jpg'));
  AssertEquals('', PspUploadPath(FFolder, 'manca.jpg'));
  AssertEquals('', PspUploadPath(FFolder, '../caricati/foto.jpg'));
  AssertEquals('', PspUploadPath('', 'foto.jpg'));
  { un collegamento, anche verso un file che non c'è, non si segue e non si sovrascrive }
  AssertEquals(0, c_symlink(Pointer(ExtractFileDir(FFolder) + '/fuori.txt'), Pointer(FFolder + '/esca.txt')));
  AssertFalse(PspSaveUpload(FFolder, 'esca.txt', 'attraverso il collegamento'));
  AssertTrue(GetFileKind(ExtractFileDir(FFolder) + '/fuori.txt', True) = fkNone);
  AssertEquals('', PspUploadPath(FFolder, 'esca.txt'));
  { una cartella che non c'è: errore, non «no» }
  Raised := False;
  try
    PspSaveUpload(FFolder + '/manca', 'nota.txt', 'x');
  except
    on E: Exception do
      Raised := E.Message = 'Request.SaveFile: impossibile creare il file';
  end;
  AssertTrue(Raised);
end;

procedure TUploadTests.ListIsSortedAndFiltered;
var
  Names: TList<String>;
begin
  AssertEquals(0, PspListUploads(FFolder).Count);
  AssertEquals(0, PspListUploads('').Count);
  PspSaveUpload(FFolder, 'zeta.txt', 'z');
  PspSaveUpload(FFolder, 'alfa.txt', 'a');
  PspSaveUpload(FFolder, 'Beta.txt', 'b');
  PspSaveUpload(FFolder, 'alfa-2.txt', 'a');
  PspSaveUpload(FFolder, 'a_1.txt', 'a');
  { ciò che non è un file caricato non compare: cartelle, collegamenti, nomi non ammessi }
  ForceDirectories(FFolder + '/cartella');
  c_symlink(Pointer(FFolder + '/zeta.txt'), Pointer(FFolder + '/collegamento.txt'));
  Names := PspListUploads(FFolder);
  AssertEquals(5, Names.Count);
  AssertEquals('Beta.txt', Names[0]);
  AssertEquals('a_1.txt', Names[1]);
  AssertEquals('alfa-2.txt', Names[2]);
  AssertEquals('alfa.txt', Names[3]);
  AssertEquals('zeta.txt', Names[4]);
end;

procedure TUploadTests.DeletingOnlyRegularFilesOfTheFolder;
begin
  PspSaveUpload(FFolder, 'nota.txt', 'x');
  PspSaveUpload(ExtractFileDir(FFolder), 'fuori.txt', 'resta');
  AssertTrue(PspDeleteUpload(FFolder, 'nota.txt'));
  AssertFalse('non c''è più', PspDeleteUpload(FFolder, 'nota.txt'));
  AssertFalse(PspDeleteUpload(FFolder, '../fuori.txt'));
  AssertFalse(PspDeleteUpload(FFolder, ''));
  AssertEquals('resta', PspReadFile(ExtractFileDir(FFolder) + '/fuori.txt'));
  c_symlink(Pointer(ExtractFileDir(FFolder) + '/fuori.txt'), Pointer(FFolder + '/esca.txt'));
  AssertFalse('un collegamento non è un file caricato', PspDeleteUpload(FFolder, 'esca.txt'));
  AssertEquals('resta', PspReadFile(ExtractFileDir(FFolder) + '/fuori.txt'));
end;

procedure TUploadTests.KindComesFromTheBytes;
begin
  AssertEquals('image/jpeg', PspKindOfBytes(Image('dritta.jpg')));
  AssertEquals('image/png', PspKindOfBytes(Image('trasparente.png')));
  AssertEquals('image/gif', PspKindOfBytes(Image('tavolozza.gif')));
  AssertEquals('image/webp', PspKindOfBytes(Image('animata.webp')));
  AssertEquals('application/pdf', PspKindOfBytes('%PDF-1.4 finto'));
  AssertEquals('application/zip', PspKindOfBytes('PK' + #3#4 + ' finto'));
  AssertEquals('', PspKindOfBytes('solo testo'));
  AssertEquals('', PspKindOfBytes(''));
  AssertEquals('', PspKindOfBytes('RIFF1234WAVE'));
  AssertEquals('', PspKindOfBytes('GIF88a'));
  { di un file salvato }
  PspSaveUpload(FFolder, 'finta.png', Image('perdita.webp'));
  AssertEquals('image/webp', PspFileKind(FFolder + '/finta.png'));
  AssertEquals('', PspFileKind(FFolder + '/manca.png'));
end;

procedure TUploadTests.ImageSizesFromTheHeaders;
var
  Width, Height: Int;
begin
  AssertEquals('image/jpeg 480x320', Measured('dritta.jpg'));
  { girata dall'orientamento EXIF: le misure sono quelle che si vedono }
  AssertEquals('image/jpeg 320x480', Measured('girata.jpg'));
  AssertEquals('image/jpeg 480x320', Measured('grigia.jpg'));
  AssertEquals('image/jpeg 480x320', Measured('progressiva.jpg'));
  AssertEquals('image/png 400x300', Measured('trasparente.png'));
  AssertEquals('image/gif 200x150', Measured('tavolozza.gif'));
  AssertEquals('image/webp 400x300', Measured('perdita.webp'));
  AssertEquals('image/webp 400x300', Measured('senza-perdita.webp'));
  AssertEquals('image/webp 400x300', Measured('trasparente.webp'));
  { un WebP animato non è un'immagine da misurare }
  AssertEquals('image/webp 0x0', Measured('animata.webp'));
  PspSaveUpload(FFolder, 'girata.jpg', Image('girata.jpg'));
  AssertTrue(PspImageSize(FFolder + '/girata.jpg', Width, Height));
  AssertEquals(320, Width);
  AssertEquals(480, Height);
  AssertFalse(PspImageSize(FFolder + '/manca.jpg', Width, Height));
  AssertEquals(0, Width);
end;

procedure TUploadTests.BrokenImagesGiveZero;
var
  Width, Height, Cut: Int;
  Photo: string;
begin
  AssertFalse(PspImageSizeOfBytes('', Width, Height));
  AssertFalse(PspImageSizeOfBytes('solo testo', Width, Height));
  AssertFalse(PspImageSizeOfBytes('%PDF-1.4', Width, Height));
  AssertEquals('image/jpeg', PspKindOfBytes(Repeated(255, 1) + Repeated(216, 1) + Repeated(255, 1)));
  AssertFalse(PspImageSizeOfBytes(Repeated(255, 1) + Repeated(216, 1) + Repeated(255, 1), Width, Height));
  AssertFalse(PspImageSizeOfBytes('GIF89a' + #1, Width, Height));
  AssertEquals('image/png', PspKindOfBytes(Repeated(137, 1) + 'PNG' + #13#10#26#10 + 'pochi'));
  AssertFalse(PspImageSizeOfBytes(Repeated(137, 1) + 'PNG' + #13#10#26#10 + 'pochi', Width, Height));
  { un blocco che dichiara più byte di quanti ce ne sono }
  AssertFalse(PspImageSizeOfBytes('RIFF' + Repeated(255, 4) + 'WEBPVP8 ' + Repeated(255, 3) + Repeated(127, 1) + 'x', Width, Height));
  { un file tagliato in ogni punto non fa mai cadere la lettura }
  Photo := Image('girata.jpg');
  for Cut := 0 to 400 do
    PspImageSizeOfBytes(Copy(Photo, 0, Cut), Width, Height);
  Photo := Image('trasparente.webp');
  for Cut := 0 to Length(Photo) - 1 do
    PspImageSizeOfBytes(Copy(Photo, 0, Cut), Width, Height);
  AssertEquals(0, Width);
end;

procedure TUploadTests.InlineTypes;
begin
  AssertEquals('image/jpeg', PspInlineMime('.jpg'));
  AssertEquals('image/jpeg', PspInlineMime('.jpeg'));
  AssertEquals('text/plain; charset=utf-8', PspInlineMime('.txt'));
  AssertEquals('application/pdf', PspInlineMime('.pdf'));
  { ciò che un browser potrebbe eseguire si scarica soltanto }
  AssertEquals('', PspInlineMime('.html'));
  AssertEquals('', PspInlineMime('.svg'));
  AssertEquals('', PspInlineMime('.zip'));
  AssertEquals('', PspInlineMime(''));
end;

initialization
  RegisterTest(TUploadTests);

end.
