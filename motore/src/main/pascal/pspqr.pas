{ Codici QR (ISO/IEC 18004, modello 2): un testo diventa una griglia di quadretti che la fotocamera
  di un telefono legge. Serve al secondo fattore (l'indirizzo «otpauth://» da inquadrare) e a
  qualsiasi pagina voglia dare un indirizzo a un telefono. Il testo si scrive a byte (com'è, in
  UTF-8), nella versione più piccola che lo contiene (da 1 a 40: da 21 a 177 quadretti per lato),
  col livello di correzione chiesto; la maschera è quella che la norma giudica più leggibile.
  Non ci sono i modi numerico, alfanumerico e kanji (darebbero codici un po' più piccoli per
  testi di sole cifre o maiuscole) né i codici divisi in più parti. }
unit pspqr;

interface

uses
  SysUtils, StrUtils, Generics.Collections;

type
  { quanto del codice può mancare o essere sporco: circa il 7, il 15, il 25 e il 30 per cento }
  TPspQrLevel = (qlLow, qlMedium, qlQuartile, qlHigh);

const
  { i quadretti chiari che la norma vuole intorno al codice }
  PspQrBorder = 4;

{ Il livello da una lettera, «L», «M», «Q» o «H» (anche minuscola); falso per ogni altro testo. }
function PspQrLevelOf(const Letter: string; out Level: TPspQrLevel): Boolean;
{ Quanti byte di testo stanno al più in un codice di quel livello (versione 40). }
function PspQrMaxBytes(Level: TPspQrLevel): Int;
{ La griglia: Size quadretti per lato, e nel risultato Size * Size caratteri, riga per riga
  dall'alto, «1» scuro e «0» chiaro (senza il bordo). Errore se il testo è vuoto o troppo lungo. }
function PspQrMatrix(const Text: string; Level: TPspQrLevel; out Size: Int): string;
{ Il codice come disegno SVG, bordo compreso: nero su bianco, ModulePixels punti per quadretto
  (larghezza e altezza del disegno; in una pagina lo si ridimensiona col CSS). }
function PspQrSvg(const Text: string; Level: TPspQrLevel; ModulePixels: Int): string;

implementation

const
  { per livello e per versione (due cifre l'una): i byte di correzione di ogni blocco, e i blocchi }
  EccPerBlock: string = '07101520261820243018202426302224283028282828303026283030303030303030303030303030'
    + '10162618241618222226302222242428282626262628282828282828282828282828282828282828'
    + '13221826182418222024282624203024282826302830303030283030303030303030303030303030'
    + '17282216222826262428242822242430282826283024303030303030303030303030303030303030';
  BlockCount: string = '01010101010202020204040404040606060607080809091012121213141516171819192021222425'
    + '01010102020404040505050809091010111314161717182021232526282931333537384043454749'
    + '01010202040406060808081012161217161821202323252729343435384043454851535659626568'
    + '01010204040405060808111116161816192125252534303235374042454851545760636670747781';
  MinVersion = 1;
  MaxVersion = 40;

type
  TQrGrid = class
  private
    FVersion, FSize: Int;
    FLevel: TPspQrLevel;
    { un numero per quadretto, riga per riga: 1 scuro, 0 chiaro }
    FModules: TList<Int>;
    { 1 dove il quadretto è del disegno fisso (mirini, binari, formato): lì i dati non vanno }
    FFixed: TList<Int>;
    procedure SetFixed(Column, Row: Int; Dark: Boolean);
    procedure DrawFinder(CenterColumn, CenterRow: Int);
    procedure DrawAlignment(CenterColumn, CenterRow: Int);
    procedure DrawFixedPatterns;
    procedure DrawFormat(Mask: Int);
    procedure DrawVersion;
    procedure DrawCodewords(Codewords: TList<Int>);
    procedure ApplyMask(Mask: Int);
    function RunPenalty(Horizontal: Boolean): Int;
    function Penalty: Int;
  public
    constructor Create(Version: Int; Level: TPspQrLevel);
    function Dark(Column, Row: Int): Boolean;
    procedure Fill(Codewords: TList<Int>);
    function Text: string;
    property Size: Int read FSize;
  end;

function LevelIndex(Level: TPspQrLevel): Int;
begin
  case Level of
    qlLow: Result := 0;
    qlMedium: Result := 1;
    qlQuartile: Result := 2;
  else
    Result := 3;
  end;
end;

function TableValue(const Table: string; Level: TPspQrLevel; Version: Int): Int;
begin
  Result := StrToInt(Copy(Table, (LevelIndex(Level) * MaxVersion + Version - 1) * 2, 2));
end;

function PspQrLevelOf(const Letter: string; out Level: TPspQrLevel): Boolean;
begin
  Result := True;
  Level := qlMedium;
  case UpperCase(Letter) of
    'L': Level := qlLow;
    'M': Level := qlMedium;
    'Q': Level := qlQuartile;
    'H': Level := qlHigh;
  else
    Result := False;
  end;
end;

{ I quadretti che restano ai dati e alla correzione, tolto il disegno fisso. }
function RawModules(Version: Int): Int;
var
  Alignments: Int;
begin
  Result := (16 * Version + 128) * Version + 64;
  if Version >= 2 then
  begin
    Alignments := Version div 7 + 2;
    Result := Result - ((25 * Alignments - 10) * Alignments - 55);
    if Version >= 7 then
      Result := Result - 36;
  end;
end;

function DataCodewords(Version: Int; Level: TPspQrLevel): Int;
begin
  Result := RawModules(Version) div 8 - TableValue(EccPerBlock, Level, Version) * TableValue(BlockCount, Level, Version);
end;

{ I bit che dicono la lunghezza del testo: 8 fino alla versione 9, poi 16. }
function LengthBits(Version: Int): Int;
begin
  if Version <= 9 then
    Result := 8
  else
    Result := 16;
end;

function PspQrMaxBytes(Level: TPspQrLevel): Int;
begin
  Result := (DataCodewords(MaxVersion, Level) * 8 - 4 - LengthBits(MaxVersion)) div 8;
end;

{ Aritmetica del campo di 256 elementi su cui lavora la correzione (polinomio x^8+x^4+x^3+x^2+1). }
function FieldMultiply(Left, Right: Int): Int;
var
  Bit: Int;
begin
  Result := 0;
  for Bit := 7 downto 0 do
  begin
    Result := (Result shl 1) xor ((Result shr 7) * $11D);
    if ((Right shr Bit) and 1) = 1 then
      Result := Result xor Left;
  end;
end;

{ Il polinomio per cui si divide: (x - 1)(x - 2)(x - 4)… con Degree fattori. }
function Divisor(Degree: Int): TList<Int>;
var
  Outer, Inner, Root: Int;
begin
  Result := TList<Int>.Create();
  for Outer := 1 to Degree - 1 do
    Result.Add(0);
  Result.Add(1);
  Root := 1;
  for Outer := 0 to Degree - 1 do
  begin
    for Inner := 0 to Degree - 1 do
    begin
      Result[Inner] := FieldMultiply(Result[Inner], Root);
      if Inner + 1 < Degree then
        Result[Inner] := Result[Inner] xor Result[Inner + 1];
    end;
    Root := FieldMultiply(Root, 2);
  end;
end;

{ I byte di correzione di un blocco: il resto della divisione dei suoi dati per Generator. }
function Remainder(Data, Generator: TList<Int>; First, Count: Int): TList<Int>;
var
  Position, Inner, Factor, Degree: Int;
begin
  Degree := Generator.Count;
  Result := TList<Int>.Create();
  for Inner := 1 to Degree do
    Result.Add(0);
  for Position := First to First + Count - 1 do
  begin
    Factor := Data[Position] xor Result[0];
    for Inner := 0 to Degree - 2 do
      Result[Inner] := Result[Inner + 1];
    Result[Degree - 1] := 0;
    for Inner := 0 to Degree - 1 do
      Result[Inner] := Result[Inner] xor FieldMultiply(Generator[Inner], Factor);
  end;
end;

{ I dati divisi in blocchi, a ognuno la sua correzione, poi tutto mescolato: il primo byte di
  ogni blocco, il secondo di ogni blocco… così una macchia rovina poco di ogni blocco. Gli
  ultimi blocchi hanno un byte di dati in più dei primi. }
function WithCorrection(Data: TList<Int>; Version: Int; Level: TPspQrLevel): TList<Int>;
var
  Blocks, EccLength, RawCodewords, ShortBlocks, ShortLength, Block, First, DataLength, Position: Int;
  Generator, Ecc, One: TList<Int>;
  All: TList<TList<Int>>;
begin
  Blocks := TableValue(BlockCount, Level, Version);
  EccLength := TableValue(EccPerBlock, Level, Version);
  RawCodewords := RawModules(Version) div 8;
  ShortBlocks := Blocks - RawCodewords mod Blocks;
  ShortLength := RawCodewords div Blocks;
  Generator := Divisor(EccLength);
  All := TList<TList<Int>>.Create();
  First := 0;
  for Block := 0 to Blocks - 1 do
  begin
    DataLength := ShortLength - EccLength;
    if Block >= ShortBlocks then
      DataLength := DataLength + 1;
    One := TList<Int>.Create();
    for Position := First to First + DataLength - 1 do
      One.Add(Data[Position]);
    { un posto vuoto nei blocchi corti, perché i byte di correzione stiano tutti alla stessa altezza }
    if Block < ShortBlocks then
      One.Add(0);
    Ecc := Remainder(Data, Generator, First, DataLength);
    for Position := 0 to EccLength - 1 do
      One.Add(Ecc[Position]);
    All.Add(One);
    First := First + DataLength;
  end;
  Result := TList<Int>.Create();
  for Position := 0 to ShortLength do
    for Block := 0 to Blocks - 1 do
      if (Position <> ShortLength - EccLength) or (Block >= ShortBlocks) then
        Result.Add(All[Block][Position]);
end;

constructor TQrGrid.Create(Version: Int; Level: TPspQrLevel);
var
  Position: Int;
begin
  FVersion := Version;
  FLevel := Level;
  FSize := Version * 4 + 17;
  FModules := TList<Int>.Create();
  FFixed := TList<Int>.Create();
  for Position := 1 to FSize * FSize do
  begin
    FModules.Add(0);
    FFixed.Add(0);
  end;
end;

function TQrGrid.Dark(Column, Row: Int): Boolean;
begin
  Result := FModules[Row * FSize + Column] = 1;
end;

procedure TQrGrid.SetFixed(Column, Row: Int; Dark: Boolean);
begin
  if Dark then
    FModules[Row * FSize + Column] := 1
  else
    FModules[Row * FSize + Column] := 0;
  FFixed[Row * FSize + Column] := 1;
end;

function Farthest(Left, Right: Int): Int;
begin
  Result := Abs(Left);
  if Abs(Right) > Result then
    Result := Abs(Right);
end;

{ Un mirino d'angolo: quadrato pieno di 3, anello chiaro, anello scuro, e intorno una riga chiara. }
procedure TQrGrid.DrawFinder(CenterColumn, CenterRow: Int);
var
  StepColumn, StepRow, Column, Row, Distance: Int;
begin
  for StepRow := -4 to 4 do
    for StepColumn := -4 to 4 do
    begin
      Column := CenterColumn + StepColumn;
      Row := CenterRow + StepRow;
      if (Column >= 0) and (Column < FSize) and (Row >= 0) and (Row < FSize) then
      begin
        Distance := Farthest(StepColumn, StepRow);
        SetFixed(Column, Row, (Distance <> 2) and (Distance <> 4));
      end;
    end;
end;

{ Un mirino piccolo d'allineamento: un punto, un anello chiaro, un anello scuro. }
procedure TQrGrid.DrawAlignment(CenterColumn, CenterRow: Int);
var
  StepColumn, StepRow: Int;
begin
  for StepRow := -2 to 2 do
    for StepColumn := -2 to 2 do
      SetFixed(CenterColumn + StepColumn, CenterRow + StepRow, Farthest(StepColumn, StepRow) <> 1);
end;

procedure TQrGrid.DrawFixedPatterns;
var
  Position, Count, Step, Place, Outer, Inner: Int;
  Places: TList<Int>;
begin
  { i due binari a quadretti alterni }
  for Position := 0 to FSize - 1 do
  begin
    SetFixed(6, Position, Position mod 2 = 0);
    SetFixed(Position, 6, Position mod 2 = 0);
  end;
  DrawFinder(3, 3);
  DrawFinder(FSize - 4, 3);
  DrawFinder(3, FSize - 4);
  { i mirini d'allineamento: a intervalli uguali fra 6 e il lato meno 7, tranne dove ci sono i grandi }
  if FVersion >= 2 then
  begin
    Count := FVersion div 7 + 2;
    if FVersion = 32 then
      Step := 26
    else
      Step := (FVersion * 4 + Count * 2 + 1) div (Count * 2 - 2) * 2;
    Places := TList<Int>.Create();
    for Position := 0 to Count - 1 do
      Places.Add(6);
    Place := FSize - 7;
    for Position := Count - 1 downto 1 do
    begin
      Places[Position] := Place;
      Place := Place - Step;
    end;
    for Outer := 0 to Count - 1 do
      for Inner := 0 to Count - 1 do
        if not (((Outer = 0) and (Inner = 0)) or ((Outer = 0) and (Inner = Count - 1)) or ((Outer = Count - 1) and (Inner = 0))) then
          DrawAlignment(Places[Outer], Places[Inner]);
  end;
  { il posto del formato si prenota adesso; i bit veri arrivano con la maschera scelta }
  DrawFormat(0);
  DrawVersion();
end;

{ Livello e maschera, 15 bit con la loro correzione (BCH), scritti due volte accanto ai mirini. }
procedure TQrGrid.DrawFormat(Mask: Int);
var
  Data, Rest, Bits, Position, LevelBits: Int;
begin
  case FLevel of
    qlLow: LevelBits := 1;
    qlMedium: LevelBits := 0;
    qlQuartile: LevelBits := 3;
  else
    LevelBits := 2;
  end;
  Data := (LevelBits shl 3) or Mask;
  Rest := Data;
  for Position := 1 to 10 do
    Rest := (Rest shl 1) xor ((Rest shr 9) * $537);
  Bits := ((Data shl 10) or Rest) xor $5412;
  for Position := 0 to 5 do
    SetFixed(8, Position, ((Bits shr Position) and 1) = 1);
  SetFixed(8, 7, ((Bits shr 6) and 1) = 1);
  SetFixed(8, 8, ((Bits shr 7) and 1) = 1);
  SetFixed(7, 8, ((Bits shr 8) and 1) = 1);
  for Position := 9 to 14 do
    SetFixed(14 - Position, 8, ((Bits shr Position) and 1) = 1);
  for Position := 0 to 7 do
    SetFixed(FSize - 1 - Position, 8, ((Bits shr Position) and 1) = 1);
  for Position := 8 to 14 do
    SetFixed(8, FSize - 15 + Position, ((Bits shr Position) and 1) = 1);
  { il quadretto sempre scuro }
  SetFixed(8, FSize - 8, True);
end;

{ Dalla versione 7 il numero della versione, 18 bit con la loro correzione, in due blocchi 3 × 6. }
procedure TQrGrid.DrawVersion;
var
  Rest, Bits, Position, Long, Short: Int;
begin
  if FVersion < 7 then
    Exit;
  Rest := FVersion;
  for Position := 1 to 12 do
    Rest := (Rest shl 1) xor ((Rest shr 11) * $1F25);
  Bits := (FVersion shl 12) or Rest;
  for Position := 0 to 17 do
  begin
    Long := FSize - 11 + Position mod 3;
    Short := Position div 3;
    SetFixed(Long, Short, ((Bits shr Position) and 1) = 1);
    SetFixed(Short, Long, ((Bits shr Position) and 1) = 1);
  end;
end;

{ I bit dei dati, a zigzag: due colonne alla volta da destra, una volta in su e una in giù,
  saltando il disegno fisso (e la colonna del binario verticale). }
procedure TQrGrid.DrawCodewords(Codewords: TList<Int>);
var
  Next, Total, Right, Vertical, Side, Column, Row: Int;
begin
  Next := 0;
  Total := Codewords.Count * 8;
  Right := FSize - 1;
  while Right >= 1 do
  begin
    if Right = 6 then
      Right := 5;
    for Vertical := 0 to FSize - 1 do
      for Side := 0 to 1 do
      begin
        Column := Right - Side;
        if ((Right + 1) and 2) = 0 then
          Row := FSize - 1 - Vertical
        else
          Row := Vertical;
        if (FFixed[Row * FSize + Column] = 0) and (Next < Total) then
        begin
          FModules[Row * FSize + Column] := (Codewords[Next shr 3] shr (7 - (Next and 7))) and 1;
          Next := Next + 1;
        end;
      end;
    Right := Right - 2;
  end;
end;

{ Una delle otto maschere: rovescia i quadretti dei dati secondo una regola di riga e colonna,
  perché non restino grandi zone uguali o disegni che somigliano ai mirini. Applicata due volte
  si annulla. }
procedure TQrGrid.ApplyMask(Mask: Int);
var
  Column, Row: Int;
  Flip: Boolean;
begin
  for Row := 0 to FSize - 1 do
    for Column := 0 to FSize - 1 do
      if FFixed[Row * FSize + Column] = 0 then
      begin
        case Mask of
          0: Flip := (Column + Row) mod 2 = 0;
          1: Flip := Row mod 2 = 0;
          2: Flip := Column mod 3 = 0;
          3: Flip := (Column + Row) mod 3 = 0;
          4: Flip := (Column div 3 + Row div 2) mod 2 = 0;
          5: Flip := (Column * Row) mod 2 + (Column * Row) mod 3 = 0;
          6: Flip := ((Column * Row) mod 2 + (Column * Row) mod 3) mod 2 = 0;
        else
          Flip := ((Column + Row) mod 2 + (Column * Row) mod 3) mod 2 = 0;
        end;
        if Flip then
          FModules[Row * FSize + Column] := 1 - FModules[Row * FSize + Column];
      end;
end;

{ Le due regole che guardano una riga (o una colonna) per volta: file di cinque o più quadretti
  uguali (3 punti, più uno per ogni quadretto oltre il quinto) e il disegno 1-1-3-1-1 di un mirino
  con quattro chiari da una parte (40 punti). }
function TQrGrid.RunPenalty(Horizontal: Boolean): Int;
var
  Outer, Inner, Run, Colour, Now, Window: Int;
begin
  Result := 0;
  for Outer := 0 to FSize - 1 do
  begin
    Run := 0;
    Colour := -1;
    Window := 0;
    for Inner := 0 to FSize - 1 do
    begin
      if Horizontal then
        Now := FModules[Outer * FSize + Inner]
      else
        Now := FModules[Inner * FSize + Outer];
      if Now = Colour then
      begin
        Run := Run + 1;
        if Run = 5 then
          Result := Result + 3
        else if Run > 5 then
          Result := Result + 1;
      end
      else
      begin
        Colour := Now;
        Run := 1;
      end;
      { gli ultimi undici quadretti, un bit l'uno: 10111010000 oppure 00001011101 }
      Window := ((Window shl 1) or Now) and $7FF;
      if (Inner >= 10) and ((Window = $5D0) or (Window = $05D)) then
        Result := Result + 40;
    end;
  end;
end;

{ Quanto è brutta la griglia per la norma: più punti, meno leggibile. }
function TQrGrid.Penalty: Int;
var
  Column, Row, Colour, DarkCount, Total: Int;
begin
  Result := RunPenalty(True) + RunPenalty(False);
  DarkCount := 0;
  for Row := 0 to FSize - 1 do
    for Column := 0 to FSize - 1 do
    begin
      Colour := FModules[Row * FSize + Column];
      DarkCount := DarkCount + Colour;
      { quadrati 2 × 2 di un colore solo: 3 punti }
      if (Row < FSize - 1) and (Column < FSize - 1) and (FModules[Row * FSize + Column + 1] = Colour)
        and (FModules[(Row + 1) * FSize + Column] = Colour) and (FModules[(Row + 1) * FSize + Column + 1] = Colour) then
        Result := Result + 3;
    end;
  { scuri e chiari lontani dalla metà: 10 punti ogni 5 per cento }
  Total := FSize * FSize;
  Result := Result + ((Abs(DarkCount * 20 - Total * 10) + Total - 1) div Total - 1) * 10;
end;

procedure TQrGrid.Fill(Codewords: TList<Int>);
var
  Mask, Best, BestPenalty, Now: Int;
begin
  DrawFixedPatterns();
  DrawCodewords(Codewords);
  Best := 0;
  BestPenalty := -1;
  for Mask := 0 to 7 do
  begin
    ApplyMask(Mask);
    DrawFormat(Mask);
    Now := Penalty();
    if (BestPenalty < 0) or (Now < BestPenalty) then
    begin
      Best := Mask;
      BestPenalty := Now;
    end;
    ApplyMask(Mask);
  end;
  ApplyMask(Best);
  DrawFormat(Best);
end;

function TQrGrid.Text: string;
var
  Builder: TStringBuilder;
  Position: Int;
begin
  Builder := TStringBuilder.Create();
  for Position := 0 to FSize * FSize - 1 do
    if FModules[Position] = 1 then
      Builder.Append('1')
    else
      Builder.Append('0');
  Result := Builder.ToString();
end;

function GridOf(const Text: string; Level: TPspQrLevel): TQrGrid;
var
  Version, Needed, Capacity, Position, Bit, Value, Filler: Int;
  Bits, Data: TList<Int>;
begin
  if Text = '' then
    raise Exception.Create('codice QR: testo vuoto');
  if Length(Text) > PspQrMaxBytes(Level) then
    raise Exception.Create('codice QR: testo di ' + IntToStr(Length(Text)) + ' byte, al più '
      + IntToStr(PspQrMaxBytes(Level)) + ' con questo livello di correzione');
  { la versione più piccola che contiene modo (4 bit), lunghezza e byte }
  Version := MinVersion;
  Needed := 4 + LengthBits(Version) + Length(Text) * 8;
  while Needed > DataCodewords(Version, Level) * 8 do
  begin
    Version := Version + 1;
    Needed := 4 + LengthBits(Version) + Length(Text) * 8;
  end;
  Capacity := DataCodewords(Version, Level) * 8;
  Bits := TList<Int>.Create();
  { modo «a byte»: 0100 }
  Bits.Add(0);
  Bits.Add(1);
  Bits.Add(0);
  Bits.Add(0);
  for Bit := LengthBits(Version) - 1 downto 0 do
    Bits.Add((Length(Text) shr Bit) and 1);
  for Position := 0 to Length(Text) - 1 do
    for Bit := 7 downto 0 do
      Bits.Add((Text[Position] shr Bit) and 1);
  { la chiusura (fino a quattro zeri), poi zeri fino al byte intero }
  Filler := 0;
  while (Bits.Count < Capacity) and (Filler < 4) do
  begin
    Bits.Add(0);
    Filler := Filler + 1;
  end;
  while Bits.Count mod 8 <> 0 do
    Bits.Add(0);
  Data := TList<Int>.Create();
  Position := 0;
  while Position < Bits.Count do
  begin
    Value := 0;
    for Bit := 0 to 7 do
      Value := (Value shl 1) or Bits[Position + Bit];
    Data.Add(Value);
    Position := Position + 8;
  end;
  { i due byte di riempimento della norma, alternati }
  Filler := $EC;
  while Data.Count < Capacity div 8 do
  begin
    Data.Add(Filler);
    Filler := Filler xor ($EC xor $11);
  end;
  Result := TQrGrid.Create(Version, Level);
  Result.Fill(WithCorrection(Data, Version, Level));
end;

function PspQrMatrix(const Text: string; Level: TPspQrLevel; out Size: Int): string;
var
  Grid: TQrGrid;
begin
  Grid := GridOf(Text, Level);
  Size := Grid.Size;
  Result := Grid.Text();
end;

function PspQrSvg(const Text: string; Level: TPspQrLevel; ModulePixels: Int): string;
var
  Grid: TQrGrid;
  Builder: TStringBuilder;
  Column, Row, Start, Side: Int;
begin
  if (ModulePixels < 1) or (ModulePixels > 64) then
    raise Exception.Create('codice QR: da 1 a 64 punti per quadretto');
  Grid := GridOf(Text, Level);
  Side := Grid.Size + PspQrBorder * 2;
  Builder := TStringBuilder.Create();
  Builder.Append('<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 ' + IntToStr(Side) + ' ' + IntToStr(Side)
    + '" width="' + IntToStr(Side * ModulePixels) + '" height="' + IntToStr(Side * ModulePixels)
    + '" shape-rendering="crispEdges" role="img" aria-label="Codice QR">'
    + '<rect width="100%" height="100%" fill="#fff"/><path fill="#000" d="');
  { ogni fila di quadretti scuri vicini è un rettangolo solo }
  for Row := 0 to Grid.Size - 1 do
  begin
    Column := 0;
    while Column < Grid.Size do
      if Grid.Dark(Column, Row) then
      begin
        Start := Column;
        while (Column < Grid.Size) and Grid.Dark(Column, Row) do
          Column := Column + 1;
        Builder.Append('M' + IntToStr(Start + PspQrBorder) + ' ' + IntToStr(Row + PspQrBorder) + 'h' + IntToStr(Column - Start)
          + 'v1h-' + IntToStr(Column - Start) + 'z');
      end
      else
        Column := Column + 1;
  end;
  Builder.Append('"/></svg>');
  Result := Builder.ToString();
end;

end.
