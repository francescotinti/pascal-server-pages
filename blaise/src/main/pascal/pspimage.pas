{ Riduzione delle immagini caricate, con libgd: legge JPEG, PNG, GIF (primo fotogramma) e WebP
  fermo, scrive JPEG o PNG. L'immagine viene sempre decodificata e riscritta: i metadati non
  passano, e ciò che non è davvero un'immagine non si salva. L'orientamento scritto dalle
  fotocamere (EXIF) viene applicato. Non si ingrandisce mai.

  Le misure del risultato sono calcolate come in src/pspimage.pas (stesse righe, stesso ordine):
  le due versioni danno immagini con le stesse misure, lo stesso verso e lo stesso taglio. I byte
  no: lì decodifica, riduce e scrive codice di Free Pascal, qui libgd.

  Memoria: libgd decodifica l'immagine intera, 4 byte per punto. Un JPEG grande (la foto di un
  telefono) lo decodifica TurboJPEG già ridotto, con la stessa regola della versione per Free
  Pascal: in memoria non entrano mai più di PspImageMaxDecodedPixels punti. }
unit pspimage;

interface

uses
  SysUtils, StrUtils, Net.Sockets, pspgd, pspimageinfo;

const
  { come nella versione per Free Pascal: punti dichiarati dall'intestazione oltre i quali un JPEG
    non si apre }
  PspImageMaxSourcePixels = 50000000;
  { punti tenuti in memoria: PNG, GIF e WebP si decodificano interi, un JPEG più grande già ridotto }
  PspImageMaxDecodedPixels = 8000000;
  { un JPEG progressivo oltre questi punti non si apre: il decodificatore lo tiene tutto in memoria }
  PspImageMaxProgressivePixels = 8000000;
  PspImageJpegQuality = 85;
  PspImageMaxSide = 10000;

{ Riduce l'immagine in Data perché stia in MaxWidth × MaxHeight e la scrive in Output come
  TargetKind ('image/jpeg' o 'image/png'). Con Crop il risultato ha proprio quella proporzione:
  l'immagine riempie il riquadro e ciò che avanza si taglia in parti uguali; se l'originale è più
  piccolo del riquadro resta alla sua grandezza, tagliato alla stessa proporzione. Falso se Data
  non si legge come immagine o è troppo grande. }
function PspImageResize(const Data, TargetKind: string; MaxWidth, MaxHeight: Int; Crop: Boolean;
  out Output: string): Boolean;

implementation

function c_memcpy(Target, Source: Pointer; Count: Int): Pointer; external name 'memcpy';
function c_malloc(Size: UInt64): Pointer; external name 'malloc';
procedure c_free(Memory: Pointer); external name 'free';

{ libgd scrive i suoi messaggi sull'uscita degli errori: un file rotto caricato da un visitatore
  non deve riempire il registro del servizio. }
procedure QuietGdError(Priority: Int32; Format, Arguments: Pointer);
begin
end;

{ Le misure vere di un'immagine di libgd: i due interi dopo il primo puntatore di gdImageStruct
  (pixels, sx, sy: così da sempre). }
procedure SizeOfGdImage(Image: Pointer; out Width, Height: Int);
var
  Sides: array[0..1] of Int32;
begin
  c_memcpy(@Sides[0], Pointer(UInt64(Image) + 8), 8);
  Width := Sides[0];
  Height := Sides[1];
end;

{ Un JPEG intero ha il segno di fine (FF D9) dopo l'inizio dei dati dell'immagine. libgd un file
  troncato lo apre lo stesso, col fondo grigio: qui si rifiuta, come nella versione per Free
  Pascal. Si scorrono i segmenti fino all'inizio dei dati (FF DA) per non scambiare per fine quella
  di una miniatura dentro i metadati; nei dati compressi FF D9 non può comparire per caso. }
function JpegIsWhole(const Data: string; out Progressive: Boolean): Boolean;
var
  Position, Marker, Size: Int;
begin
  Result := False;
  Progressive := False;
  Position := 2;
  while True do
  begin
    if (Position + 4 > Length(Data)) or (Data[Position] <> 255) then
      Exit;
    Marker := Data[Position + 1];
    Size := Data[Position + 2] * 256 + Data[Position + 3];
    if Size < 2 then
      Exit;
    Position := Position + 2 + Size;
    { i segmenti delle dimensioni che annunciano un JPEG progressivo: FF C2, C6, CA, CE }
    if (Marker = 194) or (Marker = 198) or (Marker = 202) or (Marker = 206) then
      Progressive := True;
    if Marker = 218 then
      Break;
  end;
  while Position + 1 < Length(Data) do
  begin
    if (Data[Position] = 255) and (Data[Position + 1] = 217) then
      Exit(True);
    Position := Position + 1;
  end;
end;

{ Un JPEG decodificato già ridotto: le misure del file divise per Denominator (2, 4 o 8),
  arrotondate in su. TurboJPEG scrive i punti nella forma di un BMP a 24 bit, che libgd apre.
  nil se non riesce (anche un JPEG in quadricromia: TurboJPEG non lo converte). }
function ReducedJpeg(const Data: string; Denominator: Int; var Width, Height: Int): Pointer;
var
  Handle, Buffer: Pointer;
  Header: array[0..53] of UInt8;
  ReducedWidth, ReducedHeight, Pitch, Total, Index: Int;
begin
  Result := nil;
  ReducedWidth := (Width + Denominator - 1) div Denominator;
  ReducedHeight := (Height + Denominator - 1) div Denominator;
  { ogni riga di un BMP occupa un multiplo di quattro byte }
  Pitch := ((ReducedWidth * 3 + 3) div 4) * 4;
  Total := 54 + Pitch * ReducedHeight;
  Handle := tjInitDecompress();
  if Handle = nil then
    Exit;
  Buffer := c_malloc(UInt64(Total));
  if Buffer <> nil then
  begin
    { intestazione di un BMP: «BM», lunghezza, inizio dei punti (54), poi 40 byte con misure, un
      piano, 24 bit per punto, nessuna compressione }
    for Index := 0 to 53 do
      Header[Index] := 0;
    Header[0] := 66;
    Header[1] := 77;
    Header[2] := Total and 255;
    Header[3] := (Total shr 8) and 255;
    Header[4] := (Total shr 16) and 255;
    Header[5] := (Total shr 24) and 255;
    Header[10] := 54;
    Header[14] := 40;
    Header[18] := ReducedWidth and 255;
    Header[19] := (ReducedWidth shr 8) and 255;
    Header[22] := ReducedHeight and 255;
    Header[23] := (ReducedHeight shr 8) and 255;
    Header[26] := 1;
    Header[28] := 24;
    c_memcpy(Buffer, @Header[0], 54);
    { Pointer(Data), non @Data[0]: vedi pspupload.pas }
    if tjDecompress2(Handle, Pointer(Data), UInt64(Length(Data)), Pointer(UInt64(Buffer) + 54), Int32(ReducedWidth),
        Int32(Pitch), Int32(ReducedHeight), TJPF_BGR, TJFLAG_BOTTOMUP) = 0 then
      Result := gdImageCreateFromBmpPtr(Int32(Total), Buffer);
    c_free(Buffer);
  end;
  tjDestroy(Handle);
  if Result <> nil then
  begin
    Width := ReducedWidth;
    Height := ReducedHeight;
  end;
end;

function NewCanvas(Width, Height: Int): Pointer;
begin
  Result := gdImageCreateTrueColor(Int32(Width), Int32(Height));
  if Result <> nil then
  begin
    { chi copia qui dentro porta anche la trasparenza }
    gdImageAlphaBlending(Result, 0);
    gdImageSaveAlpha(Result, 1);
  end;
end;

{ L'immagine come si vede, secondo l'orientamento EXIF (2..8). Restituisce un'immagine nuova e
  distrugge quella data; nil se manca la memoria. }
function Upright(Source: Pointer; var Width, Height: Int; Orientation: Int): Pointer;
var
  NewWidth, NewHeight, Column, Row, SourceColumn, SourceRow: Int;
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
  Result := NewCanvas(NewWidth, NewHeight);
  if Result <> nil then
    for Row := 0 to NewHeight - 1 do
      for Column := 0 to NewWidth - 1 do
      begin
        case Orientation of
          2: begin SourceColumn := Width - 1 - Column; SourceRow := Row; end;
          3: begin SourceColumn := Width - 1 - Column; SourceRow := Height - 1 - Row; end;
          4: begin SourceColumn := Column; SourceRow := Height - 1 - Row; end;
          5: begin SourceColumn := Row; SourceRow := Column; end;
          6: begin SourceColumn := Row; SourceRow := Height - 1 - Column; end;
          7: begin SourceColumn := Width - 1 - Row; SourceRow := Height - 1 - Column; end;
        else
          begin SourceColumn := Width - 1 - Row; SourceRow := Column; end;
        end;
        gdImageSetPixel(Result, Int32(Column), Int32(Row),
          gdImageGetTrueColorPixel(Source, Int32(SourceColumn), Int32(SourceRow)));
      end;
  gdImageDestroy(Source);
  Width := NewWidth;
  Height := NewHeight;
end;

{ Il rettangolo centrale NewWidth × NewHeight. Come sopra: immagine nuova, quella data distrutta. }
function Centre(Source: Pointer; var Width, Height: Int; NewWidth, NewHeight: Int): Pointer;
begin
  if (NewWidth >= Width) and (NewHeight >= Height) then
    Exit(Source);
  if NewWidth > Width then
    NewWidth := Width;
  if NewHeight > Height then
    NewHeight := Height;
  Result := NewCanvas(NewWidth, NewHeight);
  if Result <> nil then
    gdImageCopy(Result, Source, 0, 0, Int32((Width - NewWidth) div 2), Int32((Height - NewHeight) div 2),
      Int32(NewWidth), Int32(NewHeight));
  gdImageDestroy(Source);
  Width := NewWidth;
  Height := NewHeight;
end;

function IsOpaque(Image: Pointer; Width, Height: Int): Boolean;
var
  Column, Row: Int;
begin
  for Row := 0 to Height - 1 do
    for Column := 0 to Width - 1 do
      if ((gdImageGetTrueColorPixel(Image, Int32(Column), Int32(Row)) shr 24) and 127) <> 0 then
        Exit(False);
  Result := True;
end;

{ Il JPEG non ha trasparenza: l'immagine sopra il bianco. Immagine nuova, quella data distrutta. }
function OverWhite(Source: Pointer; Width, Height: Int): Pointer;
begin
  Result := gdImageCreateTrueColor(Int32(Width), Int32(Height));
  if Result <> nil then
  begin
    gdImageFilledRectangle(Result, 0, 0, Int32(Width - 1), Int32(Height - 1), 16777215);
    gdImageAlphaBlending(Result, 1);
    gdImageCopy(Result, Source, 0, 0, 0, 0, Int32(Width), Int32(Height));
  end;
  gdImageDestroy(Source);
end;

function PspImageResize(const Data, TargetKind: string; MaxWidth, MaxHeight: Int; Crop: Boolean;
  out Output: string): Boolean;
var
  Kind: string;
  Width, Height, Orientation, ShownWidth, ShownHeight, TargetWidth, TargetHeight, Swap, DecodedWidth, DecodedHeight,
    FinalWidth, FinalHeight, Denominator: Int;
  Pixels: Int64;
  Source, Image, Bytes: Pointer;
  Size: array[0..0] of Int32;
  Opaque, Progressive: Boolean;
begin
  Result := False;
  Output := '';
  if (TargetKind <> 'image/jpeg') and (TargetKind <> 'image/png') then
    Exit;
  if (MaxWidth < 1) or (MaxHeight < 1) or (MaxWidth > PspImageMaxSide) or (MaxHeight > PspImageMaxSide) then
    Exit;
  { tipo, misure e orientamento dall'intestazione, prima di decodificare: i tetti si applicano qui }
  if not PspImageInfoOfBytes(Data, Kind, Width, Height, Orientation) then
    Exit;
  Pixels := Int64(Width) * Int64(Height);
  if (Kind = 'image/jpeg') and (Pixels > PspImageMaxSourcePixels) then
    Exit;
  if (Kind <> 'image/jpeg') and (Pixels > PspImageMaxDecodedPixels) then
    Exit;
  if Kind = 'image/jpeg' then
  begin
    if not JpegIsWhole(Data, Progressive) then
      Exit;
    if Progressive and (Pixels > PspImageMaxProgressivePixels) then
      Exit;
  end;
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
        TargetWidth := Int((Int64(ShownWidth) * MaxHeight + ShownHeight div 2) div ShownHeight);
        TargetHeight := MaxHeight;
      end;
    end
    else if TargetWidth > MaxWidth then
    begin
      TargetHeight := Int((Int64(ShownHeight) * MaxWidth + ShownWidth div 2) div ShownWidth);
      TargetWidth := MaxWidth;
    end;
  end
  else
  begin
    if TargetWidth > MaxWidth then
    begin
      TargetHeight := Int((Int64(TargetHeight) * MaxWidth + TargetWidth div 2) div TargetWidth);
      TargetWidth := MaxWidth;
    end;
    if TargetHeight > MaxHeight then
    begin
      TargetWidth := Int((Int64(ShownWidth) * MaxHeight + ShownHeight div 2) div ShownHeight);
      TargetHeight := MaxHeight;
    end;
  end;
  if TargetWidth < 1 then
    TargetWidth := 1;
  if TargetHeight < 1 then
    TargetHeight := 1;
  { prima di girarla, la riduzione lavora sulle dimensioni del file }
  if Orientation >= 5 then
  begin
    Swap := TargetWidth;
    TargetWidth := TargetHeight;
    TargetHeight := Swap;
  end;
  Source := nil;
  if Kind = 'image/jpeg' then
  begin
    { la riduzione più forte che resta sopra le misure finali, e quella che serve perché in memoria
      non entri mai l'immagine intera }
    Denominator := 8;
    while (Denominator > 1) and ((Width div Denominator < TargetWidth) or (Height div Denominator < TargetHeight)) do
      Denominator := Denominator div 2;
    while (Denominator < 8) and (Int64(Width div Denominator) * Int64(Height div Denominator) > PspImageMaxDecodedPixels) do
      Denominator := Denominator * 2;
    if Denominator > 1 then
      Source := ReducedJpeg(Data, Denominator, Width, Height);
    { intero, o ciò che TurboJPEG non converte (quadricromia): libgd, se l'immagine intera ci sta }
    if (Source = nil) and (Pixels <= PspImageMaxDecodedPixels) then
      Source := gdImageCreateFromJpegPtr(Int32(Length(Data)), Pointer(Data));
  end
  else if Kind = 'image/png' then
    Source := gdImageCreateFromPngPtr(Int32(Length(Data)), Pointer(Data))
  else if Kind = 'image/gif' then
    Source := gdImageCreateFromGifPtr(Int32(Length(Data)), Pointer(Data))
  else
    Source := gdImageCreateFromWebpPtr(Int32(Length(Data)), Pointer(Data));
  if Source = nil then
    Exit;
  { ciò che è stato decodificato deve avere le misure lette dall'intestazione (o quelle ridotte) }
  SizeOfGdImage(Source, DecodedWidth, DecodedHeight);
  if (DecodedWidth <> Width) or (DecodedHeight <> Height) then
  begin
    gdImageDestroy(Source);
    Exit;
  end;
  if (TargetWidth > Width) or (TargetHeight > Height) then
  begin
    TargetWidth := Width;
    TargetHeight := Height;
  end;
  { sempre una copia a colori pieni, anche senza ridurre: le immagini a tavolozza lo diventano }
  Image := NewCanvas(TargetWidth, TargetHeight);
  if Image <> nil then
    gdImageCopyResampled(Image, Source, 0, 0, 0, 0, Int32(TargetWidth), Int32(TargetHeight), Int32(Width), Int32(Height));
  gdImageDestroy(Source);
  if Image = nil then
    Exit;
  Width := TargetWidth;
  Height := TargetHeight;
  Image := Upright(Image, Width, Height, Orientation);
  if Image = nil then
    Exit;
  if Crop then
  begin
    { il rettangolo più grande con la proporzione chiesta che sta nell'immagine e nel riquadro }
    FinalWidth := Width;
    if FinalWidth > MaxWidth then
      FinalWidth := MaxWidth;
    FinalHeight := Height;
    if FinalHeight > MaxHeight then
      FinalHeight := MaxHeight;
    if Int64(FinalWidth) * MaxHeight > Int64(FinalHeight) * MaxWidth then
      FinalWidth := Int((Int64(FinalHeight) * MaxWidth + MaxHeight div 2) div MaxHeight)
    else
      FinalHeight := Int((Int64(FinalWidth) * MaxHeight + MaxWidth div 2) div MaxWidth);
    if FinalWidth < 1 then
      FinalWidth := 1;
    if FinalHeight < 1 then
      FinalHeight := 1;
    Image := Centre(Image, Width, Height, FinalWidth, FinalHeight);
    if Image = nil then
      Exit;
  end;
  { un JPEG è sempre opaco: degli altri si guarda }
  Opaque := (Kind = 'image/jpeg') or IsOpaque(Image, Width, Height);
  Size[0] := 0;
  if TargetKind = 'image/jpeg' then
  begin
    if not Opaque then
    begin
      Image := OverWhite(Image, Width, Height);
      if Image = nil then
        Exit;
    end;
    Bytes := gdImageJpegPtr(Image, @Size[0], PspImageJpegQuality);
  end
  else
  begin
    if Opaque then
      gdImageSaveAlpha(Image, 0);
    Bytes := gdImagePngPtr(Image, @Size[0]);
  end;
  gdImageDestroy(Image);
  if Bytes = nil then
    Exit;
  Output := BytesToString(Bytes, Size[0]);
  gdFree(Bytes);
  Result := Output <> '';
end;

initialization
  gdSetErrorMethod(Pointer(@QuietGdError));

end.
