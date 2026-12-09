{ Il collegamento a libgd (pacchetti gd, libgd3) e a TurboJPEG (turbojpeg, libturbojpeg0): le poche
  funzioni che servono a leggere un'immagine dalla memoria, ridurla e riscriverla. Il compilatore aggiunge la libreria al
  programma da solo (external 'gd'). Un'immagine è un puntatore che solo libgd sa leggere: va
  sempre restituita con gdImageDestroy, e la memoria di un file scritto con gdFree. }
unit pspgd;

interface

{ Dalla memoria: nil se i byte non sono un'immagine di quel tipo. }
function gdImageCreateFromJpegPtr(Size: Int32; Data: Pointer): Pointer; external 'gd' name 'gdImageCreateFromJpegPtr';
function gdImageCreateFromPngPtr(Size: Int32; Data: Pointer): Pointer; external 'gd' name 'gdImageCreateFromPngPtr';
function gdImageCreateFromGifPtr(Size: Int32; Data: Pointer): Pointer; external 'gd' name 'gdImageCreateFromGifPtr';
{ Un BMP a 24 bit non compresso: è la forma in cui TurboJPEG ci consegna i punti. }
function gdImageCreateFromBmpPtr(Size: Int32; Data: Pointer): Pointer; external 'gd' name 'gdImageCreateFromBmpPtr';
function gdImageCreateFromWebpPtr(Size: Int32; Data: Pointer): Pointer; external 'gd' name 'gdImageCreateFromWebpPtr';
{ Un'immagine nuova, a colori pieni con trasparenza; nil se non c'è memoria. }
function gdImageCreateTrueColor(Width, Height: Int32): Pointer; external 'gd' name 'gdImageCreateTrueColor';
procedure gdImageDestroy(Image: Pointer); external 'gd' name 'gdImageDestroy';
{ Copia un rettangolo ridimensionandolo, con la media dei punti coperti. }
procedure gdImageCopyResampled(Target, Source: Pointer; TargetX, TargetY, SourceX, SourceY, TargetWidth, TargetHeight,
  SourceWidth, SourceHeight: Int32); external 'gd' name 'gdImageCopyResampled';
procedure gdImageCopy(Target, Source: Pointer; TargetX, TargetY, SourceX, SourceY, Width, Height: Int32);
  external 'gd' name 'gdImageCopy';
{ Un punto: $AARRGGBB, con la trasparenza da 0 (opaco) a 127 (trasparente). }
function gdImageGetTrueColorPixel(Image: Pointer; X, Y: Int32): Int32; external 'gd' name 'gdImageGetTrueColorPixel';
procedure gdImageSetPixel(Image: Pointer; X, Y, Color: Int32); external 'gd' name 'gdImageSetPixel';
procedure gdImageFilledRectangle(Image: Pointer; Left, Top, Right, Bottom, Color: Int32);
  external 'gd' name 'gdImageFilledRectangle';
{ Con Blending a 0 chi copia sostituisce anche la trasparenza; a 1 disegna sopra ciò che c'è. }
procedure gdImageAlphaBlending(Image: Pointer; Blending: Int32); external 'gd' name 'gdImageAlphaBlending';
{ Se il PNG scritto tiene la trasparenza. }
procedure gdImageSaveAlpha(Image: Pointer; Save: Int32); external 'gd' name 'gdImageSaveAlpha';
{ Il file in memoria: Size punta a un Int32 che riceve i byte; il risultato va reso con gdFree. }
function gdImageJpegPtr(Image: Pointer; Size: Pointer; Quality: Int32): Pointer; external 'gd' name 'gdImageJpegPtr';
function gdImagePngPtr(Image: Pointer; Size: Pointer): Pointer; external 'gd' name 'gdImagePngPtr';
procedure gdFree(Memory: Pointer); external 'gd' name 'gdFree';
{ Chi riceve i messaggi d'errore di libgd (di suo li scrive sull'uscita degli errori). }
procedure gdSetErrorMethod(Handler: Pointer); external 'gd' name 'gdSetErrorMethod';

{ TurboJPEG: decodifica un JPEG già ridotto (a metà, un quarto, un ottavo), senza tenere mai in
  memoria l'immagine intera; libgd non lo sa fare. Si usano le funzioni della versione 1.4, che ci
  sono in tutte le successive. Ogni funzione dà 0 se riesce. }
function tjInitDecompress(): Pointer; external 'turbojpeg' name 'tjInitDecompress';
function tjDestroy(Handle: Pointer): Int32; external 'turbojpeg' name 'tjDestroy';
{ I punti del JPEG in Target, che deve avere Pitch × Height byte. Width e Height sono le misure
  ridotte: quelle del file divise per 1, 2, 4 o 8, arrotondate in su. }
function tjDecompress2(Handle, Data: Pointer; Size: UInt64; Target: Pointer; Width, Pitch, Height, PixelFormat,
  Flags: Int32): Int32; external 'turbojpeg' name 'tjDecompress2';

const
  { tre byte per punto: blu, verde, rosso, come in un BMP }
  TJPF_BGR = 1;
  { dall'ultima riga alla prima, come in un BMP }
  TJFLAG_BOTTOMUP = 2;

implementation

end.
