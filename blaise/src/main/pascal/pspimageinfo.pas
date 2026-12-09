{ Che cosa è davvero un file caricato, dai suoi byte: il tipo dalla firma e, per un'immagine, le
  misure lette dall'intestazione, senza decodificarla. Portata da src/pspimage.pas (la riduzione
  delle immagini in questa versione non c'è ancora). }
unit pspimageinfo;

interface

uses
  SysUtils, StrUtils, psppaths;

const
  { di un file già salvato si guarda al più questo inizio: le misure stanno nelle intestazioni }
  PspImageInfoMaxBytes = 33554432;

{ 'image/jpeg', 'image/png', 'image/gif', 'image/webp', 'application/pdf', 'application/zip';
  '' per tutto il resto. }
function PspKindOfBytes(const Data: string): string;
{ Larghezza e altezza come si vedono (già girate secondo l'orientamento EXIF). Falso, e zero, se
  non è un'immagine riconosciuta, se l'intestazione è rotta o se è un WebP animato. }
function PspImageSizeOfBytes(const Data: string; out Width, Height: Int): Boolean;
{ Tipo, misure come sono nel file (non girate) e orientamento EXIF (1..8). Falso come sopra. }
function PspImageInfoOfBytes(const Data: string; out Kind: string; out Width, Height, Orientation: Int): Boolean;
function PspFileKind(const Path: string): string;
function PspImageSize(const Path: string; out Width, Height: Int): Boolean;

implementation

function HasPrefix(const Data, Prefix: string; Offset: Int): Boolean;
begin
  Result := (Length(Data) >= Offset + Length(Prefix)) and (Copy(Data, Offset, Length(Prefix)) = Prefix);
end;

function PspKindOfBytes(const Data: string): string;
begin
  { i byte sopra 127 si confrontano come numeri: in un testo scritto nel sorgente sarebbero UTF-8 }
  if (Length(Data) >= 3) and (Data[0] = 255) and (Data[1] = 216) and (Data[2] = 255) then
    Result := 'image/jpeg'
  else if (Length(Data) >= 8) and (Data[0] = 137) and HasPrefix(Data, 'PNG' + #13#10#26#10, 1) then
    Result := 'image/png'
  else if HasPrefix(Data, 'GIF87a', 0) or HasPrefix(Data, 'GIF89a', 0) then
    Result := 'image/gif'
  else if HasPrefix(Data, 'RIFF', 0) and HasPrefix(Data, 'WEBP', 8) then
    Result := 'image/webp'
  else if HasPrefix(Data, '%PDF-', 0) then
    Result := 'application/pdf'
  else if HasPrefix(Data, 'PK' + #3#4, 0) then
    Result := 'application/zip'
  else
    Result := '';
end;

{ Due byte di un blocco TIFF; 0 oltre la fine. }
function TiffWord(const Tiff: string; Offset: Int; BigEndian: Boolean): Int;
begin
  if Offset + 2 > Length(Tiff) then
    Exit(0);
  if BigEndian then
    Result := Tiff[Offset] * 256 + Tiff[Offset + 1]
  else
    Result := Tiff[Offset + 1] * 256 + Tiff[Offset];
end;

{ L'orientamento (1..8) in un blocco TIFF, quello dei dati EXIF; 1 se non c'è o non si legge. }
function TiffOrientation(const Tiff: string): Int;
var
  BigEndian: Boolean;
  Directory, Count, Entry, Position: Int;
begin
  Result := 1;
  if Length(Tiff) < 14 then
    Exit;
  if (Tiff[0] = 77) and (Tiff[1] = 77) then
    BigEndian := True
  else if (Tiff[0] = 73) and (Tiff[1] = 73) then
    BigEndian := False
  else
    Exit;
  if BigEndian then
    Directory := TiffWord(Tiff, 4, BigEndian) * 65536 + TiffWord(Tiff, 6, BigEndian)
  else
    Directory := TiffWord(Tiff, 6, BigEndian) * 65536 + TiffWord(Tiff, 4, BigEndian);
  if (Directory < 8) or (Directory + 2 > Length(Tiff)) then
    Exit;
  Count := TiffWord(Tiff, Directory, BigEndian);
  for Entry := 0 to Count - 1 do
  begin
    Position := Directory + 2 + Entry * 12;
    if Position + 12 > Length(Tiff) then
      Exit;
    if TiffWord(Tiff, Position, BigEndian) = 274 then
    begin
      Result := TiffWord(Tiff, Position + 8, BigEndian);
      if (Result < 1) or (Result > 8) then
        Result := 1;
      Exit;
    end;
  end;
end;

{ Scorre i segmenti di un JPEG fino a quello con le dimensioni. }
function JpegInfo(const Data: string; out Width, Height, Orientation: Int): Boolean;
var
  Position, Marker, Size, Available: Int;
  Body: string;
begin
  Result := False;
  Width := 0;
  Height := 0;
  Orientation := 1;
  Position := 2;
  while True do
  begin
    if (Position + 4 > Length(Data)) or (Data[Position] <> 255) then
      Exit;
    Marker := Data[Position + 1];
    Size := Data[Position + 2] * 256 + Data[Position + 3];
    if Size < 2 then
      Exit;
    Position := Position + 4;
    if (Marker >= 192) and (Marker <= 207) and (Marker <> 196) and (Marker <> 200) and (Marker <> 204) then
    begin
      if Position + 5 > Length(Data) then
        Exit;
      Height := Data[Position + 1] * 256 + Data[Position + 2];
      Width := Data[Position + 3] * 256 + Data[Position + 4];
      Exit((Width > 0) and (Height > 0));
    end;
    if Marker = 218 then
      Exit;
    if Marker = 225 then
    begin
      { un segmento tagliato: si legge ciò che c'è (Copy oltre la fine del testo non è sicura) }
      Available := Size - 2;
      if Position + Available > Length(Data) then
        Available := Length(Data) - Position;
      Body := Copy(Data, Position, Available);
      if HasPrefix(Body, 'Exif' + #0#0, 0) then
        Orientation := TiffOrientation(Copy(Body, 6, Length(Body) - 6));
    end;
    Position := Position + Size - 2;
  end;
end;

function LittleEndian32(const Data: string; Offset: Int): Int64;
begin
  Result := Int64(Data[Offset]) + Int64(Data[Offset + 1]) * 256 + Int64(Data[Offset + 2]) * 65536
    + Int64(Data[Offset + 3]) * 16777216;
end;

{ I blocchi di un WebP: il primo con i punti dà le misure; uno EXIF l'orientamento. }
function WebPInfo(const Data: string; out Width, Height, Orientation: Int; out Animated: Boolean): Boolean;
var
  Position, Start: Int;
  Size, Bits: Int64;
  Code, Head: string;
  Found: Boolean;
begin
  Result := False;
  Width := 0;
  Height := 0;
  Orientation := 1;
  Animated := False;
  Found := False;
  Position := 12;
  while Position + 8 <= Length(Data) do
  begin
    Code := Copy(Data, Position, 4);
    Size := LittleEndian32(Data, Position + 4);
    Start := Position + 8;
    { un blocco che esce dal file: il file è rotto }
    if Start + Size > Length(Data) then
      Exit;
    if Code = 'VP8X' then
    begin
      if Size < 10 then
        Exit;
      Animated := (Data[Start] and 2) <> 0;
    end
    else if (Code = 'EXIF') and (Size <= 65536) then
    begin
      Head := Copy(Data, Start, Int(Size));
      if HasPrefix(Head, 'Exif' + #0#0, 0) then
        Head := Copy(Head, 6, Length(Head) - 6);
      Orientation := TiffOrientation(Head);
    end
    else if not Found and (Code = 'VP8 ') then
    begin
      if (Size < 10) or ((Data[Start] and 1) <> 0) or (Data[Start + 3] <> 157) or (Data[Start + 4] <> 1)
        or (Data[Start + 5] <> 42) then
        Exit;
      Width := (Data[Start + 6] + Data[Start + 7] * 256) and 16383;
      Height := (Data[Start + 8] + Data[Start + 9] * 256) and 16383;
      if (Width = 0) or (Height = 0) then
        Exit;
      Found := True;
    end
    else if not Found and (Code = 'VP8L') then
    begin
      if (Size < 5) or (Data[Start] <> 47) then
        Exit;
      Bits := LittleEndian32(Data, Start + 1);
      Width := Int(Bits and 16383) + 1;
      Height := Int((Bits shr 14) and 16383) + 1;
      if (Bits shr 29) <> 0 then
        Exit;
      Found := True;
    end;
    Position := Start + Int(Size) + Int(Size and 1);
  end;
  Result := Found and (Width > 0) and (Height > 0);
end;

function PspImageInfoOfBytes(const Data: string; out Kind: string; out Width, Height, Orientation: Int): Boolean;
var
  Animated: Boolean;
begin
  Result := False;
  Width := 0;
  Height := 0;
  Orientation := 1;
  Kind := PspKindOfBytes(Data);
  if Kind = 'image/png' then
  begin
    if HasPrefix(Data, 'IHDR', 12) and (Length(Data) >= 24) and (Data[16] = 0) and (Data[20] = 0) then
    begin
      Width := Data[17] * 65536 + Data[18] * 256 + Data[19];
      Height := Data[21] * 65536 + Data[22] * 256 + Data[23];
      Result := True;
    end;
  end
  else if Kind = 'image/gif' then
  begin
    if Length(Data) >= 10 then
    begin
      Width := Data[7] * 256 + Data[6];
      Height := Data[9] * 256 + Data[8];
      Result := True;
    end;
  end
  else if Kind = 'image/jpeg' then
    Result := JpegInfo(Data, Width, Height, Orientation)
  else if Kind = 'image/webp' then
    Result := WebPInfo(Data, Width, Height, Orientation, Animated) and not Animated;
  Result := Result and (Width > 0) and (Height > 0);
  if not Result then
  begin
    Width := 0;
    Height := 0;
  end;
end;

function PspImageSizeOfBytes(const Data: string; out Width, Height: Int): Boolean;
var
  Kind: string;
  Orientation, Swap: Int;
begin
  Result := PspImageInfoOfBytes(Data, Kind, Width, Height, Orientation);
  if Result and (Orientation >= 5) then
  begin
    Swap := Width;
    Width := Height;
    Height := Swap;
  end;
  if not Result then
  begin
    Width := 0;
    Height := 0;
  end;
end;

function PspFileKind(const Path: string): string;
begin
  Result := PspKindOfBytes(PspReadFilePrefix(Path, 16));
end;

function PspImageSize(const Path: string; out Width, Height: Int): Boolean;
begin
  Result := PspImageSizeOfBytes(PspReadFilePrefix(Path, PspImageInfoMaxBytes), Width, Height);
end;

end.
