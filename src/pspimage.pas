unit pspimage;

{ Immagini caricate: riconoscerle dal contenuto, misurarle, ridurle.

    PspFileKind(File)                    'image/jpeg', 'image/png', … dalla firma del file, '' se ignota
    PspImageSize(File, Larga, Alta)      dall'intestazione, senza decodificare
    PspImageResize(File, Uscita, 'image/jpeg', 1200, 1200)

  Legge JPEG, PNG, GIF (primo fotogramma) e WebP fermo; scrive JPEG o PNG. L'immagine viene sempre
  decodificata e riscritta: i metadati (posizione, apparecchio) non passano, e ciò che non è
  davvero un'immagine non si salva. L'orientamento scritto dalle fotocamere (EXIF) viene applicato.
  Non si ingrandisce mai.

  Memoria: 4 byte per punto decodificato. Un JPEG si decodifica già ridotto (1/2, 1/4, 1/8), gli
  altri formati per intero: da qui i due tetti qui sotto. }

{$mode objfpc}{$H+}

interface

uses
  SysUtils, Classes;

const
  { punti dichiarati dall'intestazione oltre i quali un JPEG non si apre }
  PspImageMaxSourcePixels = 50000000;
  { punti tenuti in memoria (PNG, GIF e WebP si decodificano interi) }
  PspImageMaxDecodedPixels = 8000000;
  { un JPEG progressivo oltre questi punti non si apre: il decodificatore lo tiene tutto in memoria
    (circa 6 byte per punto) }
  PspImageMaxProgressivePixels = 8000000;
  PspImageJpegQuality = 85;

type
  EPspImage = class(Exception);

function PspFileKind(const Path: string): string;
{ Larghezza e altezza come si vedono (già girate secondo l'orientamento). Falso se il file non è
  un'immagine riconosciuta o l'intestazione è rotta. }
function PspImageSize(const Path: string; out Width, Height: Integer): Boolean;
{ Riduce perché stia in MaxWidth × MaxHeight e scrive su Target come TargetKind ('image/jpeg' o
  'image/png'). Con Crop il risultato ha proprio quella proporzione: l'immagine riempie il
  riquadro e ciò che avanza, ai lati o sopra e sotto, si taglia in parti uguali; se l'originale è
  più piccolo del riquadro resta alla sua grandezza, tagliato alla stessa proporzione. Solleva
  EPspImage se il file non si legge come immagine o è troppo grande. }
procedure PspImageResize(const SourcePath: string; Target: TStream; const TargetKind: string;
  MaxWidth, MaxHeight: Integer; Crop: Boolean = False);
{ Le stesse tre, per un contenuto già in memoria o in un flusso (un file caricato che non ha un
  file temporaneo). }
function PspDataKind(const Data: string): string;
function PspDataImageSize(const Data: string; out Width, Height: Integer): Boolean;
procedure PspImageResizeStream(Stream: TStream; Target: TStream; const TargetKind: string;
  MaxWidth, MaxHeight: Integer; Crop: Boolean = False);

implementation

uses
  FPImage, FPReadPNG, FPReadGIF, FPWriteJPEG, FPWritePNG, JPEGLib, JdAPImin, JdAPIstd, JDataSrc, JError, JDefErr,
  jmorecfg, webpcomn, fpwebpvp8l, fpwebpvp8;

type
  { punti come $AARRGGBB, riga per riga: lo stesso formato dei decodificatori WebP }
  TPixelImage = class(TFPCustomImage)
  protected
    procedure SetInternalColor(X, Y: Integer; const Value: TFPColor); override;
    function GetInternalColor(X, Y: Integer): TFPColor; override;
    procedure SetInternalPixel(X, Y: Integer; Value: Integer); override;
    function GetInternalPixel(X, Y: Integer): Integer; override;
  public
    Data: TWebPPixels;
    procedure SetSize(AWidth, AHeight: Integer); override;
  end;

procedure TPixelImage.SetSize(AWidth, AHeight: Integer);
begin
  if (AWidth < 0) or (AHeight < 0) or (Int64(AWidth) * AHeight > PspImageMaxDecodedPixels) then
    raise EPspImage.Create('immagine troppo grande');
  SetLength(Data, AWidth * AHeight);
  inherited SetSize(AWidth, AHeight);
end;

procedure TPixelImage.SetInternalColor(X, Y: Integer; const Value: TFPColor);
begin
  Data[Y * Width + X] := (LongWord(Value.alpha shr 8) shl 24) or (LongWord(Value.red shr 8) shl 16) or
    (LongWord(Value.green shr 8) shl 8) or LongWord(Value.blue shr 8);
end;

function TPixelImage.GetInternalColor(X, Y: Integer): TFPColor;
var
  Pixel: LongWord;
begin
  Pixel := Data[Y * Width + X];
  Result.alpha := ((Pixel shr 24) and $FF) * 257;
  Result.red := ((Pixel shr 16) and $FF) * 257;
  Result.green := ((Pixel shr 8) and $FF) * 257;
  Result.blue := (Pixel and $FF) * 257;
end;

procedure TPixelImage.SetInternalPixel(X, Y: Integer; Value: Integer);
begin
  { immagini a tavolozza (GIF, PNG indicizzati): si tiene il colore, non l'indice }
  SetInternalColor(X, Y, Palette.Color[Value]);
end;

function TPixelImage.GetInternalPixel(X, Y: Integer): Integer;
begin
  Result := 0;
end;

{ --- lettura delle intestazioni }

function ReadBytes(Stream: TStream; Count: Integer): TBytes;
begin
  Result := nil;
  SetLength(Result, Count);
  SetLength(Result, Stream.Read(Result[0], Count));
end;

function HasPrefix(const Bytes: TBytes; const Prefix: string; Offset: Integer = 0): Boolean;
var
  Position: Integer;
begin
  Result := Length(Bytes) >= Offset + Length(Prefix);
  if Result then
    for Position := 1 to Length(Prefix) do
      if Bytes[Offset + Position - 1] <> Ord(Prefix[Position]) then
        Exit(False);
end;

function KindOf(const Head: TBytes): string;
begin
  if HasPrefix(Head, #$FF#$D8#$FF) then
    Result := 'image/jpeg'
  else if HasPrefix(Head, #$89'PNG'#13#10#26#10) then
    Result := 'image/png'
  else if HasPrefix(Head, 'GIF87a') or HasPrefix(Head, 'GIF89a') then
    Result := 'image/gif'
  else if HasPrefix(Head, 'RIFF') and HasPrefix(Head, 'WEBP', 8) then
    Result := 'image/webp'
  else if HasPrefix(Head, '%PDF-') then
    Result := 'application/pdf'
  else if HasPrefix(Head, 'PK'#3#4) then
    Result := 'application/zip'
  else
    Result := '';
end;

function PspFileKind(const Path: string): string;
var
  Stream: TFileStream;
begin
  Result := '';
  try
    Stream := TFileStream.Create(Path, fmOpenRead or fmShareDenyNone);
    try
      Result := KindOf(ReadBytes(Stream, 16));
    finally
      Stream.Free;
    end;
  except
    on EStreamError do
      Result := '';
  end;
end;

function PspDataKind(const Data: string): string;
var
  Stream: TStringStream;
begin
  Stream := TStringStream.Create(Data);
  try
    Result := KindOf(ReadBytes(Stream, 16));
  finally
    Stream.Free;
  end;
end;

{ L'orientamento (1..8) in un blocco TIFF, quello dei dati EXIF; 1 se non c'è o non si legge. }
function TiffOrientation(const Tiff: TBytes): Integer;
var
  BigEndian: Boolean;
  Directory, Count, Entry, Position: Integer;

  function Word16(Offset: Integer): Integer;
  begin
    if Offset + 2 > Length(Tiff) then
      Exit(0);
    if BigEndian then
      Result := Tiff[Offset] shl 8 or Tiff[Offset + 1]
    else
      Result := Tiff[Offset + 1] shl 8 or Tiff[Offset];
  end;

begin
  Result := 1;
  if Length(Tiff) < 14 then
    Exit;
  if (Tiff[0] = Ord('M')) and (Tiff[1] = Ord('M')) then
    BigEndian := True
  else if (Tiff[0] = Ord('I')) and (Tiff[1] = Ord('I')) then
    BigEndian := False
  else
    Exit;
  if BigEndian then
    Directory := Word16(4) shl 16 or Word16(6)
  else
    Directory := Word16(6) shl 16 or Word16(4);
  if (Directory < 8) or (Directory + 2 > Length(Tiff)) then
    Exit;
  Count := Word16(Directory);
  for Entry := 0 to Count - 1 do
  begin
    Position := Directory + 2 + Entry * 12;
    if Position + 12 > Length(Tiff) then
      Exit;
    if Word16(Position) = $0112 then
    begin
      Result := Word16(Position + 8);
      if (Result < 1) or (Result > 8) then
        Result := 1;
      Exit;
    end;
  end;
end;

{ Scorre i segmenti di un JPEG fino a quello con le dimensioni. }
function JpegInfo(Stream: TStream; out Width, Height, Orientation: Integer): Boolean;
var
  Head, Body: TBytes;
  Marker, Size: Integer;
begin
  Result := False;
  Orientation := 1;
  Stream.Position := 2;
  repeat
    Head := ReadBytes(Stream, 4);
    if (Length(Head) < 4) or (Head[0] <> $FF) then
      Exit;
    Marker := Head[1];
    Size := Head[2] shl 8 or Head[3];
    if Size < 2 then
      Exit;
    if (Marker >= $C0) and (Marker <= $CF) and not (Marker in [$C4, $C8, $CC]) then
    begin
      Body := ReadBytes(Stream, 5);
      if Length(Body) < 5 then
        Exit;
      Height := Body[1] shl 8 or Body[2];
      Width := Body[3] shl 8 or Body[4];
      Exit((Width > 0) and (Height > 0));
    end;
    if Marker = $DA then
      Exit;
    if Marker = $E1 then
    begin
      Body := ReadBytes(Stream, Size - 2);
      if HasPrefix(Body, 'Exif'#0#0) then
        Orientation := TiffOrientation(Copy(Body, 6, Length(Body)));
    end
    else
      Stream.Seek(Size - 2, soCurrent);
  until False;
end;

{ Le parti di un WebP che servono: il blocco dei punti, quello della trasparenza, l'orientamento. }
type
  TWebPParts = record
    Width, Height, Orientation: Integer;
    Animated: Boolean;
    Image, Alpha: TWebPChunk;
    Lossless, HasAlpha: Boolean;
  end;

function WebPInfo(Stream: TStream; out Parts: TWebPParts): Boolean;
var
  Chunks: TWebPChunks;
  Head: TBytes;
  Index: Integer;
  Info: TVP8LInfo;
begin
  Result := False;
  Parts := Default(TWebPParts);
  Parts.Orientation := 1;
  try
    Chunks := WebPReadChunks(Stream, 12, Stream.Size - 12);
  except
    on EStreamError do
      Exit;
  end;
  for Index := 0 to High(Chunks) do
  begin
    Stream.Position := Chunks[Index].Offset;
    if Chunks[Index].FourCC = WebPVP8X then
    begin
      Head := ReadBytes(Stream, 10);
      if Length(Head) < 10 then
        Exit;
      Parts.Animated := Head[0] and WebPFlagAnimation <> 0;
    end
    else if (Chunks[Index].FourCC = WebPALPH) and (Parts.Image.Size = 0) then
    begin
      Parts.Alpha := Chunks[Index];
      Parts.HasAlpha := True;
    end
    else if (Chunks[Index].FourCC = WebPEXIF) and (Chunks[Index].Size <= 65536) then
    begin
      Head := ReadBytes(Stream, Chunks[Index].Size);
      if HasPrefix(Head, 'Exif'#0#0) then
        Head := Copy(Head, 6, Length(Head));
      Parts.Orientation := TiffOrientation(Head);
    end
    else if (Parts.Image.Size = 0) and (Chunks[Index].FourCC = WebPVP8) then
    begin
      Head := ReadBytes(Stream, 16);
      if not VP8ReadInfo(@Head[0], Length(Head), Parts.Width, Parts.Height) then
        Exit;
      Parts.Image := Chunks[Index];
    end
    else if (Parts.Image.Size = 0) and (Chunks[Index].FourCC = WebPVP8L) then
    begin
      Head := ReadBytes(Stream, 16);
      if not VP8LReadInfo(@Head[0], Length(Head), Info) then
        Exit;
      Parts.Width := Info.Width;
      Parts.Height := Info.Height;
      Parts.Image := Chunks[Index];
      Parts.Lossless := True;
    end;
  end;
  Result := (Parts.Image.Size > 0) and (Parts.Width > 0) and (Parts.Height > 0);
end;

{ Tipo, dimensioni come sono nel file, orientamento. }
function ReadInfo(Stream: TStream; out Kind: string; out Width, Height, Orientation: Integer): Boolean;
var
  Head: TBytes;
  Parts: TWebPParts;
begin
  Result := False;
  Width := 0;
  Height := 0;
  Orientation := 1;
  Stream.Position := 0;
  Head := ReadBytes(Stream, 26);
  Kind := KindOf(Head);
  if Kind = 'image/png' then
  begin
    if not HasPrefix(Head, 'IHDR', 12) or (Length(Head) < 24) or (Head[16] > 0) or (Head[20] > 0) then
      Exit;
    Width := Head[17] shl 16 or Head[18] shl 8 or Head[19];
    Height := Head[21] shl 16 or Head[22] shl 8 or Head[23];
  end
  else if Kind = 'image/gif' then
  begin
    if Length(Head) < 10 then
      Exit;
    Width := Head[7] shl 8 or Head[6];
    Height := Head[9] shl 8 or Head[8];
  end
  else if Kind = 'image/jpeg' then
  begin
    if not JpegInfo(Stream, Width, Height, Orientation) then
      Exit;
  end
  else if Kind = 'image/webp' then
  begin
    if not WebPInfo(Stream, Parts) or Parts.Animated then
      Exit;
    Width := Parts.Width;
    Height := Parts.Height;
    Orientation := Parts.Orientation;
  end
  else
    Exit;
  Result := (Width > 0) and (Height > 0);
end;

function PspImageSize(const Path: string; out Width, Height: Integer): Boolean;
var
  Stream: TFileStream;
  Kind: string;
  Orientation, Swap: Integer;
begin
  Result := False;
  Width := 0;
  Height := 0;
  try
    Stream := TFileStream.Create(Path, fmOpenRead or fmShareDenyNone);
    try
      Result := ReadInfo(Stream, Kind, Width, Height, Orientation);
      if Result and (Orientation >= 5) then
      begin
        Swap := Width;
        Width := Height;
        Height := Swap;
      end;
    finally
      Stream.Free;
    end;
  except
    on EStreamError do
      Result := False;
  end;
  if not Result then
  begin
    Width := 0;
    Height := 0;
  end;
end;

function PspDataImageSize(const Data: string; out Width, Height: Integer): Boolean;
var
  Stream: TStringStream;
  Kind: string;
  Orientation, Swap: Integer;
begin
  Width := 0;
  Height := 0;
  Stream := TStringStream.Create(Data);
  try
    try
      Result := ReadInfo(Stream, Kind, Width, Height, Orientation);
    except
      on EStreamError do
        Result := False;
    end;
    if Result and (Orientation >= 5) then
    begin
      Swap := Width;
      Width := Height;
      Height := Swap;
    end;
  finally
    Stream.Free;
  end;
  if not Result then
  begin
    Width := 0;
    Height := 0;
  end;
end;

{ --- riduzione: media dei punti coperti, pesata per l'area e per la trasparenza }

type
  TSpan = record
    First, Count: Integer;
    Weights: array of Single;
  end;
  TSpans = array of TSpan;

function MakeSpans(SourceSize, TargetSize: Integer): TSpans;
var
  Index, Offset: Integer;
  From, Upto, Left, Right: Double;
begin
  Result := nil;
  SetLength(Result, TargetSize);
  for Index := 0 to TargetSize - 1 do
  begin
    From := Index * SourceSize / TargetSize;
    Upto := (Index + 1) * SourceSize / TargetSize;
    Result[Index].First := Trunc(From);
    Result[Index].Count := Trunc(Upto - 0.000001) - Result[Index].First + 1;
    if Result[Index].First + Result[Index].Count > SourceSize then
      Result[Index].Count := SourceSize - Result[Index].First;
    SetLength(Result[Index].Weights, Result[Index].Count);
    for Offset := 0 to Result[Index].Count - 1 do
    begin
      Left := Result[Index].First + Offset;
      Right := Left + 1;
      if Left < From then Left := From;
      if Right > Upto then Right := Upto;
      Result[Index].Weights[Offset] := Right - Left;
    end;
  end;
end;

function Shrink(const Source: TWebPPixels; SourceWidth, SourceHeight, TargetWidth, TargetHeight: Integer): TWebPPixels;
var
  Columns, Rows: TSpans;
  TargetX, TargetY, OffsetX, OffsetY, Row: Integer;
  Weight, Alpha, Red, Green, Blue, Total, Covered: Single;
  Pixel: LongWord;
begin
  if (SourceWidth = TargetWidth) and (SourceHeight = TargetHeight) then
    Exit(Source);
  Result := nil;
  SetLength(Result, TargetWidth * TargetHeight);
  Columns := MakeSpans(SourceWidth, TargetWidth);
  Rows := MakeSpans(SourceHeight, TargetHeight);
  for TargetY := 0 to TargetHeight - 1 do
    for TargetX := 0 to TargetWidth - 1 do
    begin
      Alpha := 0; Red := 0; Green := 0; Blue := 0; Total := 0;
      for OffsetY := 0 to Rows[TargetY].Count - 1 do
      begin
        Row := (Rows[TargetY].First + OffsetY) * SourceWidth + Columns[TargetX].First;
        for OffsetX := 0 to Columns[TargetX].Count - 1 do
        begin
          Pixel := Source[Row + OffsetX];
          Weight := Rows[TargetY].Weights[OffsetY] * Columns[TargetX].Weights[OffsetX];
          Total := Total + Weight;
          Covered := Weight * (Pixel shr 24);
          Alpha := Alpha + Covered;
          Red := Red + Covered * ((Pixel shr 16) and $FF);
          Green := Green + Covered * ((Pixel shr 8) and $FF);
          Blue := Blue + Covered * (Pixel and $FF);
        end;
      end;
      if Alpha > 0 then
        Result[TargetY * TargetWidth + TargetX] := (LongWord(Round(Alpha / Total)) shl 24) or
          (LongWord(Round(Red / Alpha)) shl 16) or (LongWord(Round(Green / Alpha)) shl 8) or LongWord(Round(Blue / Alpha))
      else
        Result[TargetY * TargetWidth + TargetX] := 0;
    end;
end;

{ Gira o specchia secondo l'orientamento EXIF (2..8). }
function Upright(const Source: TWebPPixels; var Width, Height: Integer; Orientation: Integer): TWebPPixels;
var
  NewWidth, NewHeight, X, Y, SourceX, SourceY: Integer;
begin
  if (Orientation < 2) or (Orientation > 8) then
    Exit(Source);
  if Orientation >= 5 then
  begin
    NewWidth := Height;
    NewHeight := Width;
  end
  else
  begin
    NewWidth := Width;
    NewHeight := Height;
  end;
  Result := nil;
  SetLength(Result, NewWidth * NewHeight);
  for Y := 0 to NewHeight - 1 do
    for X := 0 to NewWidth - 1 do
    begin
      case Orientation of
        2: begin SourceX := Width - 1 - X; SourceY := Y; end;
        3: begin SourceX := Width - 1 - X; SourceY := Height - 1 - Y; end;
        4: begin SourceX := X; SourceY := Height - 1 - Y; end;
        5: begin SourceX := Y; SourceY := X; end;
        6: begin SourceX := Y; SourceY := Height - 1 - X; end;
        7: begin SourceX := Width - 1 - Y; SourceY := Height - 1 - X; end;
      else
        begin SourceX := Width - 1 - Y; SourceY := X; end;
      end;
      Result[Y * NewWidth + X] := Source[SourceY * Width + SourceX];
    end;
  Width := NewWidth;
  Height := NewHeight;
end;

{ --- JPEG: direttamente col decodificatore (pasjpeg), non con TFPReaderJPEG. Quel lettore non
  riduce mentre decodifica (un JPEG da 24 milioni di punti occuperebbe 96 MB) e, secondo la
  versione di FPC, gira o non gira l'immagine da sé. }

procedure JpegFailed(Info: j_common_ptr);
begin
  raise EPspImage.Create('JPEG non leggibile');
end;

procedure JpegMessage(Info: j_common_ptr; Level: int);
begin
  { gli avvisi si lasciano passare (molte fotocamere scrivono JPEG imperfetti), tranne quello
    di un file finito prima del tempo: il decodificatore lo riempirebbe di grigio }
  if (Level < 0) and (Info^.err^.msg_code = Ord(JWRN_JPEG_EOF)) then
    raise EPspImage.Create('JPEG troncato');
end;

procedure JpegOutput(Info: j_common_ptr);
begin
end;

{ Denominator: 1, 2, 4 o 8, la riduzione fatta dal decodificatore. }
function DecodeJpeg(Stream: TStream; Denominator: Integer; out Width, Height: Integer): TWebPPixels;
var
  Info: jpeg_decompress_struct;
  Errors: jpeg_error_mgr;
  Row: array of JSAMPLE;
  RowPointer: JSAMPROW;
  Source: TStream;
  X, Components, Base: Integer;
  Target: PLongWord;
  Black: LongWord;
begin
  Result := nil;
  Source := Stream;
  FillChar(Info, SizeOf(Info), 0);
  Info.err := jpeg_std_error(Errors);
  Errors.error_exit := @JpegFailed;
  Errors.emit_message := @JpegMessage;
  Errors.output_message := @JpegOutput;
  jpeg_create_decompress(@Info);
  try
    jpeg_stdio_src(@Info, @Source);
    jpeg_read_header(@Info, True);
    Info.scale_num := 1;
    Info.scale_denom := Denominator;
    { un JPEG progressivo si tiene in memoria tutto, qualunque sia la riduzione }
    if jpeg_has_multiple_scans(@Info) and
      (Int64(Info.image_width) * Info.image_height > PspImageMaxProgressivePixels) then
      raise EPspImage.Create('immagine troppo grande');
    if Info.jpeg_color_space in [JCS_CMYK, JCS_YCCK] then
      Info.out_color_space := JCS_CMYK
    else if Info.jpeg_color_space = JCS_GRAYSCALE then
      Info.out_color_space := JCS_GRAYSCALE
    else
      Info.out_color_space := JCS_RGB;
    jpeg_start_decompress(@Info);
    Width := Info.output_width;
    Height := Info.output_height;
    Components := Info.output_components;
    if (Width < 1) or (Height < 1) or (Int64(Width) * Height > PspImageMaxDecodedPixels) or
      not (Components in [1, 3, 4]) then
      raise EPspImage.Create('JPEG non leggibile');
    SetLength(Result, Width * Height);
    Row := nil;
    SetLength(Row, Width * Components);
    RowPointer := JSAMPROW(@Row[0]);
    while Info.output_scanline < Info.output_height do
    begin
      Target := @Result[Info.output_scanline * LongWord(Width)];
      if jpeg_read_scanlines(@Info, JSAMPARRAY(@RowPointer), 1) <> 1 then
        raise EPspImage.Create('JPEG non leggibile');
      for X := 0 to Width - 1 do
      begin
        Base := X * Components;
        if Components = 1 then
          Target[X] := $FF000000 or (LongWord(Row[Base]) * $010101)
        else if Components = 3 then
          Target[X] := $FF000000 or (LongWord(Row[Base + RGB_RED]) shl 16) or
            (LongWord(Row[Base + RGB_GREEN]) shl 8) or Row[Base + RGB_BLUE]
        else
        begin
          { CMYK come lo scrive Adobe: valori rovesciati }
          Black := Row[Base + 3];
          Target[X] := $FF000000 or ((Row[Base] * Black div 255) shl 16) or
            ((Row[Base + 1] * Black div 255) shl 8) or (Row[Base + 2] * Black div 255);
        end;
      end;
    end;
    jpeg_finish_decompress(@Info);
  finally
    jpeg_destroy_decompress(@Info);
  end;
end;

function DecodeWebP(Stream: TStream; out Width, Height: Integer): TWebPPixels;
var
  Parts: TWebPParts;
  Data, AlphaData: TBytes;
  Info: TVP8LInfo;
begin
  if not WebPInfo(Stream, Parts) then
    raise EPspImage.Create('WebP non leggibile');
  if Parts.Animated then
    raise EPspImage.Create('WebP animato');
  Stream.Position := Parts.Image.Offset;
  Data := ReadBytes(Stream, Parts.Image.Size);
  if Parts.Lossless then
  begin
    Result := VP8LDecode(@Data[0], Length(Data), Info);
    Width := Info.Width;
    Height := Info.Height;
  end
  else
  begin
    Result := VP8Decode(@Data[0], Length(Data), Width, Height);
    if Parts.HasAlpha and (Parts.Alpha.Size > 0) then
    begin
      Stream.Position := Parts.Alpha.Offset;
      AlphaData := ReadBytes(Stream, Parts.Alpha.Size);
      WebPApplyAlpha(@AlphaData[0], Length(AlphaData), Width, Height, Result);
    end;
  end;
  if Length(Result) <> Width * Height then
    raise EPspImage.Create('WebP non leggibile');
end;

{ La parte centrale, di NewWidth × NewHeight punti. }
function Centre(const Source: TWebPPixels; var Width, Height: Integer; NewWidth, NewHeight: Integer): TWebPPixels;
var
  Left, Top, Y: Integer;
begin
  if (NewWidth >= Width) and (NewHeight >= Height) then
    Exit(Source);
  if NewWidth > Width then NewWidth := Width;
  if NewHeight > Height then NewHeight := Height;
  Left := (Width - NewWidth) div 2;
  Top := (Height - NewHeight) div 2;
  Result := nil;
  SetLength(Result, NewWidth * NewHeight);
  for Y := 0 to NewHeight - 1 do
    Move(Source[(Top + Y) * Width + Left], Result[Y * NewWidth], NewWidth * SizeOf(LongWord));
  Width := NewWidth;
  Height := NewHeight;
end;

procedure PspImageResize(const SourcePath: string; Target: TStream; const TargetKind: string;
  MaxWidth, MaxHeight: Integer; Crop: Boolean = False);
var
  Stream: TFileStream;
begin
  try
    Stream := TFileStream.Create(SourcePath, fmOpenRead or fmShareDenyNone);
  except
    on Error: EStreamError do
      raise EPspImage.Create('immagine non leggibile: ' + Error.Message);
  end;
  try
    PspImageResizeStream(Stream, Target, TargetKind, MaxWidth, MaxHeight, Crop);
  finally
    Stream.Free;
  end;
end;

procedure PspImageResizeStream(Stream: TStream; Target: TStream; const TargetKind: string;
  MaxWidth, MaxHeight: Integer; Crop: Boolean = False);
var
  Kind: string;
  Width, Height, Orientation, ShownWidth, ShownHeight, TargetWidth, TargetHeight, Swap, Index, Denominator,
    FinalWidth, FinalHeight: Integer;
  Image: TPixelImage;
  Reader: TFPCustomImageReader;
  Writer: TFPCustomImageWriter;
  Pixels: TWebPPixels;
  Pixel, Alpha: LongWord;
  Opaque: Boolean;
begin
  if (TargetKind <> 'image/jpeg') and (TargetKind <> 'image/png') then
    raise EPspImage.Create('si scrive solo JPEG o PNG');
  if (MaxWidth < 1) or (MaxHeight < 1) or (MaxWidth > 10000) or (MaxHeight > 10000) then
    raise EPspImage.Create('dimensioni richieste non valide');
  Image := nil;
  Reader := nil;
  Writer := nil;
  try
    try
      Stream.Position := 0;
      if not ReadInfo(Stream, Kind, Width, Height, Orientation) then
        raise EPspImage.Create('non è un''immagine riconosciuta');
      if Int64(Width) * Height > PspImageMaxSourcePixels then
        raise EPspImage.Create('immagine troppo grande');
      if (Kind <> 'image/jpeg') and (Int64(Width) * Height > PspImageMaxDecodedPixels) then
        raise EPspImage.Create('immagine troppo grande');
      { le dimensioni finali, calcolate su come l'immagine si vede }
      if Orientation >= 5 then
      begin
        ShownWidth := Height;
        ShownHeight := Width;
      end
      else
      begin
        ShownWidth := Width;
        ShownHeight := Height;
      end;
      TargetWidth := ShownWidth;
      TargetHeight := ShownHeight;
      if Crop then
      begin
        { ridotta finché il lato che avanza meno tocca il riquadro: l'altro sporge e si taglia dopo }
        if Int64(ShownWidth) * MaxHeight > Int64(ShownHeight) * MaxWidth then
        begin
          if TargetHeight > MaxHeight then
          begin
            TargetWidth := (Int64(ShownWidth) * MaxHeight + ShownHeight div 2) div ShownHeight;
            TargetHeight := MaxHeight;
          end;
        end
        else if TargetWidth > MaxWidth then
        begin
          TargetHeight := (Int64(ShownHeight) * MaxWidth + ShownWidth div 2) div ShownWidth;
          TargetWidth := MaxWidth;
        end;
      end
      else
      begin
        if TargetWidth > MaxWidth then
        begin
          TargetHeight := (Int64(TargetHeight) * MaxWidth + TargetWidth div 2) div TargetWidth;
          TargetWidth := MaxWidth;
        end;
        if TargetHeight > MaxHeight then
        begin
          TargetWidth := (Int64(ShownWidth) * MaxHeight + ShownHeight div 2) div ShownHeight;
          TargetHeight := MaxHeight;
        end;
      end;
      if TargetWidth < 1 then TargetWidth := 1;
      if TargetHeight < 1 then TargetHeight := 1;
      { prima di girarla, la riduzione lavora sulle dimensioni del file }
      if Orientation >= 5 then
      begin
        Swap := TargetWidth;
        TargetWidth := TargetHeight;
        TargetHeight := Swap;
      end;
      Stream.Position := 0;
      if Kind = 'image/webp' then
        Pixels := DecodeWebP(Stream, Width, Height)
      else if Kind = 'image/jpeg' then
      begin
        { la riduzione più forte che resta sopra le misure finali: in memoria non entra mai
          l'immagine intera }
        Denominator := 8;
        while (Denominator > 1) and ((Width div Denominator < TargetWidth) or (Height div Denominator < TargetHeight)) do
          Denominator := Denominator div 2;
        while (Denominator < 8) and (Int64(Width div Denominator) * (Height div Denominator) > PspImageMaxDecodedPixels) do
          Denominator := Denominator * 2;
        Pixels := DecodeJpeg(Stream, Denominator, Width, Height);
      end
      else
      begin
        Image := TPixelImage.Create(0, 0);
        if Kind = 'image/png' then
          Reader := TFPReaderPNG.Create
        else
          Reader := TFPReaderGIF.Create;
        Image.LoadFromStream(Stream, Reader);
        Pixels := Image.Data;
        Width := Image.Width;
        Height := Image.Height;
      end;
      if (Width < 1) or (Height < 1) or (Length(Pixels) < Width * Height) then
        raise EPspImage.Create('immagine vuota');
      if (TargetWidth > Width) or (TargetHeight > Height) then
      begin
        TargetWidth := Width;
        TargetHeight := Height;
      end;
      Pixels := Shrink(Pixels, Width, Height, TargetWidth, TargetHeight);
      Width := TargetWidth;
      Height := TargetHeight;
      Pixels := Upright(Pixels, Width, Height, Orientation);
      if Crop then
      begin
        { il rettangolo più grande con la proporzione chiesta che sta nell'immagine e nel riquadro }
        FinalWidth := Width;
        if FinalWidth > MaxWidth then FinalWidth := MaxWidth;
        FinalHeight := Height;
        if FinalHeight > MaxHeight then FinalHeight := MaxHeight;
        if Int64(FinalWidth) * MaxHeight > Int64(FinalHeight) * MaxWidth then
          FinalWidth := (Int64(FinalHeight) * MaxWidth + MaxHeight div 2) div MaxHeight
        else
          FinalHeight := (Int64(FinalWidth) * MaxHeight + MaxWidth div 2) div MaxWidth;
        if FinalWidth < 1 then FinalWidth := 1;
        if FinalHeight < 1 then FinalHeight := 1;
        Pixels := Centre(Pixels, Width, Height, FinalWidth, FinalHeight);
      end;
      Opaque := True;
      for Index := 0 to Width * Height - 1 do
        if Pixels[Index] shr 24 <> $FF then
        begin
          Opaque := False;
          Break;
        end;
      if TargetKind = 'image/jpeg' then
      begin
        { il JPEG non ha trasparenza: sopra il bianco }
        if not Opaque then
          for Index := 0 to Width * Height - 1 do
          begin
            Pixel := Pixels[Index];
            Alpha := Pixel shr 24;
            if Alpha <> $FF then
              Pixels[Index] := $FF000000 or
                ((((Pixel shr 16) and $FF) * Alpha + 255 * (255 - Alpha) + 127) div 255) shl 16 or
                ((((Pixel shr 8) and $FF) * Alpha + 255 * (255 - Alpha) + 127) div 255) shl 8 or
                (((Pixel and $FF) * Alpha + 255 * (255 - Alpha) + 127) div 255);
          end;
        Writer := TFPWriterJPEG.Create;
        TFPWriterJPEG(Writer).CompressionQuality := PspImageJpegQuality;
      end
      else
      begin
        Writer := TFPWriterPNG.Create;
        TFPWriterPNG(Writer).UseAlpha := not Opaque;
        TFPWriterPNG(Writer).WordSized := False;
      end;
      FreeAndNil(Image);
      Image := TPixelImage.Create(0, 0);
      Image.SetSize(Width, Height);
      Image.Data := Pixels;
      Image.SaveToStream(Target, Writer);
    except
      on EPspImage do
        raise;
      on EOutOfMemory do
        raise;
      on Error: Exception do
        { i lettori sollevano eccezioni di molti tipi su un file rotto: qui diventano una sola }
        raise EPspImage.Create('immagine non leggibile: ' + Error.Message);
    end;
  finally
    Writer.Free;
    Reader.Free;
    Image.Free;
  end;
end;

end.
