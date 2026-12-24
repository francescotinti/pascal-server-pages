{ La riduzione delle immagini con libgd. Le misure attese sono quelle che dà la versione per Free
  Pascal con le stesse immagini (tests/immagini: un quadrato rosso in alto a sinistra e uno blu in
  basso a destra dicono se il verso è giusto; girata.jpg va girata di un quarto in senso orario, e
  allora il rosso sta in alto a destra e il blu in basso a sinistra). }
unit Image.Tests;

interface

uses
  blaise.testing, SysUtils, StrUtils, psppaths, pspgd, pspimageinfo, pspimage;

type
  TImageTests = class(TTestCase)
  private
    function Image(const Name: string): string;
    function Reduced(const Name, Kind: string; MaxWidth, MaxHeight: Int; Crop: Boolean): string;
    function Measured(const Data: string): string;
    function Corners(const Data: string): string;
    function TurnedCorners(const Data: string): string;
    function CornerColors(const Data: string; Turned: Boolean): string;
  published
    procedure FitsTheBoxAndNeverGrows;
    procedure CropsToTheProportionAsked;
    procedure TurnsThePhotoUpright;
    procedure KeepsTransparencyOnlyWhereThereIsSome;
    procedure APhonePhotoIsDecodedAlreadyReduced;
    procedure RefusesWhatIsNotAWholeImage;
    procedure GivesTheSameFileEveryTime;
  end;

implementation

function TImageTests.Image(const Name: string): string;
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

function TImageTests.Reduced(const Name, Kind: string; MaxWidth, MaxHeight: Int; Crop: Boolean): string;
begin
  if not PspImageResize(Image(Name), Kind, MaxWidth, MaxHeight, Crop, Result) then
    Result := '';
end;

{ «tipo larghezza x altezza» di un'immagine in memoria; '' se non lo è. }
function TImageTests.Measured(const Data: string): string;
var
  Width, Height: Int;
begin
  if not PspImageSizeOfBytes(Data, Width, Height) then
    Exit('');
  Result := PspKindOfBytes(Data) + ' ' + IntToStr(Width) + 'x' + IntToStr(Height);
end;

{ Il colore in alto a sinistra e in basso a destra: «rosso blu» per un'immagine mai girata. }
function TImageTests.Corners(const Data: string): string;
begin
  Result := CornerColors(Data, False);
end;

{ Il colore in alto a destra e in basso a sinistra: «rosso blu» per girata.jpg messa dritta. }
function TImageTests.TurnedCorners(const Data: string): string;
begin
  Result := CornerColors(Data, True);
end;

function TImageTests.CornerColors(const Data: string; Turned: Boolean): string;
var
  Width, Height, Near, Far: Int;
  Decoded: Pointer;

  function Named(Color: Int32): string;
  var
    Red, Green, Blue: Int;
  begin
    Red := (Color shr 16) and 255;
    Green := (Color shr 8) and 255;
    Blue := Color and 255;
    if (Red > 150) and (Green < 100) and (Blue < 100) then
      Result := 'rosso'
    else if (Blue > 150) and (Red < 100) and (Green < 100) then
      Result := 'blu'
    else
      Result := 'altro';
  end;

begin
  if not PspImageSizeOfBytes(Data, Width, Height) then
    Exit('non è un''immagine');
  if PspKindOfBytes(Data) = 'image/png' then
    Decoded := gdImageCreateFromPngPtr(Int32(Length(Data)), Pointer(Data))
  else
    Decoded := gdImageCreateFromJpegPtr(Int32(Length(Data)), Pointer(Data));
  if Decoded = nil then
    Exit('non si apre');
  Near := Width div 20;
  Far := Width - 1 - Width div 20;
  if Turned then
  begin
    Near := Far;
    Far := Width div 20;
  end;
  Result := Named(gdImageGetTrueColorPixel(Decoded, Int32(Near), Int32(Height div 20))) + ' '
    + Named(gdImageGetTrueColorPixel(Decoded, Int32(Far), Int32(Height - 1 - Height div 20)));
  gdImageDestroy(Decoded);
end;

procedure TImageTests.FitsTheBoxAndNeverGrows;
begin
  AssertEquals('image/jpeg 200x133', Measured(Reduced('dritta.jpg', 'image/jpeg', 200, 200, False)));
  AssertEquals('image/png 200x133', Measured(Reduced('dritta.jpg', 'image/png', 200, 200, False)));
  AssertEquals('image/jpeg 101x67', Measured(Reduced('dritta.jpg', 'image/jpeg', 101, 200, False)));
  AssertEquals('image/jpeg 90x68', Measured(Reduced('tavolozza.gif', 'image/jpeg', 90, 120, False)));
  AssertEquals('image/jpeg 7x5', Measured(Reduced('senza-perdita.webp', 'image/jpeg', 7, 300, False)));
  AssertEquals('image/jpeg 1x1', Measured(Reduced('progressiva.jpg', 'image/jpeg', 1, 1, False)));
  AssertEquals('image/jpeg 241x161', Measured(Reduced('grigia.jpg', 'image/jpeg', 241, 320, False)));
  { più piccola del riquadro: resta com'è, ma riscritta }
  AssertEquals('image/jpeg 400x300', Measured(Reduced('perdita.webp', 'image/jpeg', 1000, 1000, False)));
  AssertEquals('image/png 480x320', Measured(Reduced('grigia.jpg', 'image/png', 10000, 10000, False)));
  AssertEquals('rosso blu', Corners(Reduced('dritta.jpg', 'image/jpeg', 200, 200, False)));
  AssertEquals('rosso blu', Corners(Reduced('dritta.jpg', 'image/png', 60, 60, False)));
end;

procedure TImageTests.CropsToTheProportionAsked;
begin
  AssertEquals('image/jpeg 200x200', Measured(Reduced('dritta.jpg', 'image/jpeg', 200, 200, True)));
  AssertEquals('image/png 100x300', Measured(Reduced('girata.jpg', 'image/png', 100, 300, True)));
  AssertEquals('image/png 300x100', Measured(Reduced('girata.jpg', 'image/png', 300, 100, True)));
  AssertEquals('image/png 120x90', Measured(Reduced('tavolozza.gif', 'image/png', 120, 90, True)));
  { l'originale è più piccolo del riquadro: non cresce, ma prende la proporzione }
  AssertEquals('image/jpeg 300x300', Measured(Reduced('perdita.webp', 'image/jpeg', 1000, 1000, True)));
  AssertEquals('image/png 213x320', Measured(Reduced('grigia.jpg', 'image/png', 320, 480, True)));
  AssertEquals('image/png 300x7', Measured(Reduced('senza-perdita.webp', 'image/png', 300, 7, True)));
  { già della proporzione giusta: nessun taglio, gli angoli restano }
  AssertEquals('rosso blu', Corners(Reduced('dritta.jpg', 'image/jpeg', 240, 160, True)));
end;

procedure TImageTests.TurnsThePhotoUpright;
begin
  { nel file è 480x320 con l'orientamento 6: si vede 320x480 }
  AssertEquals('image/jpeg 133x200', Measured(Reduced('girata.jpg', 'image/jpeg', 200, 200, False)));
  AssertEquals('image/jpeg 100x150', Measured(Reduced('girata.jpg', 'image/jpeg', 100, 300, False)));
  AssertEquals('image/png 320x480', Measured(Reduced('girata.jpg', 'image/png', 5000, 5000, False)));
  AssertEquals('rosso blu', TurnedCorners(Reduced('girata.jpg', 'image/jpeg', 200, 200, False)));
  AssertEquals('rosso blu', TurnedCorners(Reduced('girata.jpg', 'image/png', 5000, 5000, False)));
  AssertEquals('rosso blu', TurnedCorners(Reduced('girata.jpg', 'image/png', 160, 240, True)));
  { non girata due volte, né lasciata com'era }
  AssertEquals('altro altro', Corners(Reduced('girata.jpg', 'image/jpeg', 200, 200, False)));
end;

procedure TImageTests.KeepsTransparencyOnlyWhereThereIsSome;
var
  Data: string;
  Decoded: Pointer;
  Corner: Int32;
begin
  { un PNG trasparente resta trasparente: il tipo di colore (byte 25) è 6, con canale alfa }
  Data := Reduced('trasparente.png', 'image/png', 150, 150, False);
  AssertEquals('image/png 150x113', Measured(Data));
  AssertEquals(6, Int(Data[25]));
  Data := Reduced('trasparente.webp', 'image/png', 64, 64, True);
  AssertEquals('image/png 64x64', Measured(Data));
  AssertEquals(6, Int(Data[25]));
  { un'immagine opaca non prende il canale alfa: tipo 2 }
  Data := Reduced('tavolozza.gif', 'image/png', 90, 120, False);
  AssertEquals(2, Int(Data[25]));
  Data := Reduced('dritta.jpg', 'image/png', 90, 120, False);
  AssertEquals(2, Int(Data[25]));
  { in JPEG il trasparente diventa bianco, non nero }
  Data := Reduced('trasparente.png', 'image/jpeg', 150, 150, False);
  AssertEquals('image/jpeg 150x113', Measured(Data));
  Decoded := gdImageCreateFromJpegPtr(Int32(Length(Data)), Pointer(Data));
  AssertTrue(Decoded <> nil);
  { il quarto in basso a sinistra dell'originale è vuoto }
  Corner := gdImageGetTrueColorPixel(Decoded, 20, 100);
  gdImageDestroy(Decoded);
  AssertTrue('parte trasparente: atteso bianco', ((Corner shr 16) and 255 > 240) and ((Corner shr 8) and 255 > 240)
    and (Corner and 255 > 240));
end;

{ Un JPEG grande si decodifica già ridotto (TurboJPEG), come nella versione per Free Pascal: una
  foto da 50 milioni di punti passa senza occupare la memoria dell'immagine intera. }
procedure TImageTests.APhonePhotoIsDecodedAlreadyReduced;
var
  Output: string;
begin
  { 8160x6120 }
  AssertEquals('image/jpeg 1600x1200', Measured(Reduced('grande.jpg', 'image/jpeg', 1600, 1600, False)));
  AssertEquals('image/png 200x300', Measured(Reduced('grande.jpg', 'image/png', 200, 300, True)));
  AssertEquals('rosso blu', Corners(Reduced('grande.jpg', 'image/jpeg', 320, 320, False)));
  { chiesta quasi intera: in memoria ne entra un quarto per lato, e non si ingrandisce (come là) }
  AssertEquals('image/jpeg 2040x1530', Measured(Reduced('grande.jpg', 'image/jpeg', 8000, 8000, False)));
  { la riduzione a metà di una foto piccola dà lo stesso verso e le stesse misure }
  AssertEquals('rosso blu', Corners(Reduced('dritta.jpg', 'image/jpeg', 200, 200, False)));
  AssertEquals('rosso blu', TurnedCorners(Reduced('girata.jpg', 'image/jpeg', 60, 60, False)));
  { progressiva e oltre 8 milioni di punti: il decodificatore la terrebbe tutta in memoria }
  AssertFalse(PspImageResize(Image('progressiva-grande.jpg'), 'image/jpeg', 300, 300, False, Output));
  { quadricromia: TurboJPEG non la converte, la apre libgd }
  AssertEquals('image/jpeg 200x133', Measured(Reduced('cmyk.jpg', 'image/jpeg', 200, 200, False)));
  AssertEquals('rosso blu', Corners(Reduced('cmyk.jpg', 'image/png', 200, 200, False)));
end;

procedure TImageTests.RefusesWhatIsNotAWholeImage;
var
  Photo, Output: string;
  Cut: Int;
begin
  Photo := Image('dritta.jpg');
  AssertFalse(PspImageResize('', 'image/jpeg', 100, 100, False, Output));
  AssertFalse(PspImageResize('solo testo', 'image/jpeg', 100, 100, False, Output));
  AssertFalse(PspImageResize('%PDF-1.4 finto', 'image/png', 100, 100, True, Output));
  AssertEquals('', Output);
  { un WebP animato }
  AssertFalse(PspImageResize(Image('animata.webp'), 'image/jpeg', 100, 100, False, Output));
  { tagliata in ogni punto: mai un'immagine a metà, mai una caduta }
  Cut := 1;
  while Cut < Length(Photo) do
  begin
    AssertFalse('JPEG tagliato a ' + IntToStr(Cut), PspImageResize(Copy(Photo, 0, Cut), 'image/jpeg', 100, 100, False, Output));
    Cut := Cut + 97;
  end;
  Photo := Image('trasparente.png');
  Cut := 1;
  while Cut < Length(Photo) - 12 do
  begin
    AssertFalse('PNG tagliato a ' + IntToStr(Cut), PspImageResize(Copy(Photo, 0, Cut), 'image/png', 100, 100, True, Output));
    Cut := Cut + 41;
  end;
  { tipo o misure che non si possono chiedere }
  Photo := Image('dritta.jpg');
  AssertFalse(PspImageResize(Photo, 'image/gif', 100, 100, False, Output));
  AssertFalse(PspImageResize(Photo, 'image/jpeg', 0, 100, False, Output));
  AssertFalse(PspImageResize(Photo, 'image/jpeg', 100, 10001, False, Output));
  { un'intestazione che dichiara più punti del tetto: rifiutata senza decodificare }
  AssertFalse(PspImageResize(#137 + 'PNG' + #13#10#26#10 + #0#0#0#13 + 'IHDR' + #0#0#39#16 + #0#0#39#16 + #8#6#0#0#0 + 'xxxx',
    'image/png', 100, 100, False, Output));
end;

procedure TImageTests.GivesTheSameFileEveryTime;
var
  Photo, Output, First: string;
  Turn: Int;
begin
  { mille giri devono dare sempre lo stesso file (la misura della memoria è in server.livetests.pas, pspd) }
  Photo := Image('girata.jpg');
  AssertTrue(PspImageResize(Photo, 'image/jpeg', 120, 120, True, Output));
  First := Output;
  for Turn := 1 to 300 do
  begin
    AssertTrue(PspImageResize(Photo, 'image/jpeg', 120, 120, True, Output));
    AssertTrue('giro ' + IntToStr(Turn) + ': file diverso', Output = First);
  end;
  AssertEquals('image/jpeg 120x120', Measured(Output));
end;

initialization
  RegisterTest(TImageTests);

end.
