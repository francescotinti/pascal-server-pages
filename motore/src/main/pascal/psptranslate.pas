{ Traduce una pagina .psp (HTML con blocchi di Pascal) in un solo testo Pascal. È il porting di
  src/psptranslate.pas: stesso formato delle pagine, stesso testo prodotto.

    <% istruzioni %>     istruzioni nude, inserite nel corpo
    <%= espressione %>   Write(espressione): output così com'è
    <%! dichiarazioni %> var/type/const/function, portate prima del "begin"
    <!--#include file="x.inc"-->      il file, relativo a quello che lo include
    <!--#include virtual="/x.inc"-->  il file, relativo alla radice del sito
    tutto il resto       Write('...'): output così com'è

  Ogni riga del testo prodotto ricorda da quale file, riga e colonna proviene.

  Differenze dal sorgente per Free Pascal, dovute al dialetto: le stringhe sono byte contati da
  0 (righe e colonne della pagina restano contate da 1, come le vede chi scrive); chi carica i
  file inclusi è un'interfaccia e non un puntatore a metodo; il risultato è un oggetto. }
unit psptranslate;

interface

uses
  SysUtils, StrUtils, Generics.Collections;

const
  PspMaxIncludeDepth = 16;
  PspWriteProc = 'Write';

type
  { Carica un file incluso. FromFile è il file che contiene la direttiva. Falso se il file non
    esiste o non è ammesso; FileName è il nome con cui comparirà negli errori. }
  IPspIncludeLoader = interface
    function LoadInclude(const FromFile, Spec: string; IsVirtual: Boolean;
      out FileName, Content: string): Boolean;
  end;

  TPspErrorKind = (pekTranslate, pekCompile, pekRuntime, pekLimit);

  EPspError = class(Exception)
  public
    Kind: TPspErrorKind;
    FileName: string;
    Line, Col: Int;
    Detail: string;
    constructor CreatePos(AKind: TPspErrorKind; const AFileName: string; ALine, ACol: Int;
      const ADetail: string);
  end;

  { Origine di una riga del testo prodotto: FileIndex è l'indice in Files (0 = la pagina);
    colonna nel file = colonna del testo + ColDelta. }
  TPspLineOrigin = record
    FileIndex: Int;
    PageLine: Int;
    ColDelta: Int;
  end;

  { Il risultato di una traduzione. }
  TPspTranslation = class
  public
    Script: string;
    Files: TList<String>;
    Map: TList<TPspLineOrigin>;
    constructor Create;
    { Riporta una posizione del testo prodotto (riga e colonna da 1) alla pagina. }
    procedure MapPosition(ScriptRow, ScriptCol: Int; out FileIndex, PageLine, PageCol: Int);
  end;

{ Traduce Source risolvendo le inclusioni con Loader (nil: una direttiva #include resta testo).
  MainFile è il nome della pagina (Files[0]). Prelude, se non è vuoto, è un file tradotto prima
  della pagina (indirizzo dalla radice, come in #include virtual). Solleva EPspError. }
function PspTranslatePage(const Source, MainFile, Prelude: string; Loader: IPspIncludeLoader): TPspTranslation;
{ Senza inclusioni e senza nome. }
function PspTranslateText(const Source: string): TPspTranslation;

function PspHtmlEncode(const S: string): string;

implementation

const
  MaxLiteralChunk = 200;
  NewLine = 10;
  Quote = 39;

function KindName(AKind: TPspErrorKind): string;
begin
  case AKind of
    pekTranslate: Result := 'traduzione';
    pekCompile: Result := 'compilazione';
    pekRuntime: Result := 'esecuzione';
  else
    Result := 'limite';
  end;
end;

constructor EPspError.CreatePos(AKind: TPspErrorKind; const AFileName: string; ALine, ACol: Int;
  const ADetail: string);
begin
  if ALine > 0 then
    inherited Create(AFileName + '(' + IntToStr(ALine) + ',' + IntToStr(ACol) + '): errore di ' +
      KindName(AKind) + ': ' + ADetail)
  else
    inherited Create(AFileName + ': errore di ' + KindName(AKind) + ': ' + ADetail);
  Kind := AKind;
  FileName := AFileName;
  Line := ALine;
  Col := ACol;
  Detail := ADetail;
end;

constructor TPspTranslation.Create;
begin
  inherited Create();
  Files := TList<String>.Create();
  Map := TList<TPspLineOrigin>.Create();
end;

procedure TPspTranslation.MapPosition(ScriptRow, ScriptCol: Int; out FileIndex, PageLine, PageCol: Int);
begin
  FileIndex := 0;
  if (ScriptRow < 1) or (ScriptRow > Map.Count) then
  begin
    PageLine := 0;
    PageCol := 0;
    Exit;
  end;
  FileIndex := Map[ScriptRow - 1].FileIndex;
  PageLine := Map[ScriptRow - 1].PageLine;
  PageCol := ScriptCol + Map[ScriptRow - 1].ColDelta;
  if PageCol < 1 then
    PageCol := 1;
end;

function PspHtmlEncode(const S: string): string;
var
  Builder: TStringBuilder;
  Position: Int;
begin
  Builder := TStringBuilder.Create();
  for Position := 0 to Length(S) - 1 do
    case S[Position] of
      38: Builder.Append('&amp;');
      60: Builder.Append('&lt;');
      62: Builder.Append('&gt;');
      34: Builder.Append('&quot;');
      39: Builder.Append('&#39;');
    else
      Builder.AppendByte(S[Position]);
    end;
  Result := Builder.ToString();
end;

type
  { Le righe prodotte, ciascuna con la sua origine. }
  TLineList = class
  public
    Lines: TList<String>;
    Origins: TList<TPspLineOrigin>;
    constructor Create;
    procedure AddLine(const S: string; AFile, APageLine, AColDelta: Int);
  end;

  TTranslator = class
  public
    Decl, Body: TLineList;
    Files: TList<String>;
    Loader: IPspIncludeLoader;
    { file in corso di traduzione, dal più esterno: serve a riconoscere i cicli }
    Stack: TList<String>;
    constructor Create;
    function AddFile(const Name: string): Int;
    procedure Fail(AFile, ALine, ACol: Int; const Msg: string);
    procedure Translate(const Source: string; AFile: Int);
  end;

  { Una direttiva <!--#include ...--> letta dal testo. }
  TIncludeDirective = record
    Found: Boolean;       { è una direttiva scritta bene }
    Malformed: Boolean;   { comincia come una direttiva ma non è scritta bene }
    Spec: string;
    IsVirtual: Boolean;
    EndPos: Int;          { il primo byte dopo la direttiva }
  end;

constructor TLineList.Create;
begin
  inherited Create();
  Lines := TList<String>.Create();
  Origins := TList<TPspLineOrigin>.Create();
end;

procedure TLineList.AddLine(const S: string; AFile, APageLine, AColDelta: Int);
var
  Origin: TPspLineOrigin;
begin
  Origin.FileIndex := AFile;
  Origin.PageLine := APageLine;
  Origin.ColDelta := AColDelta;
  Lines.Add(S);
  Origins.Add(Origin);
end;

{ Letterale Pascal per S: caratteri stampabili fra apici, gli altri come #nn. }
function PascalLiteral(const S: string): string;
var
  Builder: TStringBuilder;
  Position: Int;
  InQuote: Boolean;
begin
  Builder := TStringBuilder.Create();
  InQuote := False;
  for Position := 0 to Length(S) - 1 do
    if (S[Position] < 32) or (S[Position] = 127) then
    begin
      if InQuote then
      begin
        Builder.AppendByte(Quote);
        InQuote := False;
      end;
      Builder.Append('#' + IntToStr(S[Position]));
    end
    else
    begin
      if not InQuote then
      begin
        Builder.AppendByte(Quote);
        InQuote := True;
      end;
      if S[Position] = Quote then
        Builder.AppendByte(Quote);
      Builder.AppendByte(S[Position]);
    end;
  if InQuote then
    Builder.AppendByte(Quote);
  if Builder.Length = 0 then
    Builder.Append('''''');
  Result := Builder.ToString();
end;

{ Testo HTML: un Write per riga della pagina, spezzando le righe molto lunghe. }
procedure EmitText(Body: TLineList; const Text: string; AFile, StartLine: Int);
var
  Position, Start, Line, Len, ChunkEnd: Int;
begin
  Len := Length(Text);
  Position := 0;
  Line := StartLine;
  while Position < Len do
  begin
    Start := Position;
    while (Position < Len) and (Text[Position] <> NewLine) and (Position - Start < MaxLiteralChunk) do
      Inc(Position);
    { non spezzare a metà una sequenza UTF-8 }
    while (Position < Len) and (Position > Start) and (Text[Position] <> NewLine) and
      ((Text[Position] and $C0) = $80) do
      Inc(Position);
    ChunkEnd := Position;
    if (Position < Len) and (Text[Position] = NewLine) then
      Inc(ChunkEnd);
    Body.AddLine(PspWriteProc + '(' + PascalLiteral(Copy(Text, Start, ChunkEnd - Start)) + ');', AFile, Line, 0);
    if (Position < Len) and (Text[Position] = NewLine) then
      Inc(Line);
    Position := ChunkEnd;
  end;
end;

{ Codice di un blocco: riga per riga, così righe e colonne restano quelle della pagina.
  Prefix va davanti alla prima riga (serve a <%= %>). StartCol è la colonna, da 1, del primo
  carattere del codice. }
procedure EmitCode(Target: TLineList; const Code, Prefix: string; AFile, StartLine, StartCol: Int);
var
  Position, Start, Line, Len: Int;
  First: Boolean;
  Piece: string;
begin
  Len := Length(Code);
  Position := 0;
  Line := StartLine;
  First := True;
  repeat
    Start := Position;
    while (Position < Len) and (Code[Position] <> NewLine) do
      Inc(Position);
    Piece := Copy(Code, Start, Position - Start);
    if (Piece <> '') and (Piece[Length(Piece) - 1] = 13) then
      Piece := Copy(Piece, 0, Length(Piece) - 1);
    if First then
      Target.AddLine(Prefix + Piece, AFile, Line, StartCol - 1 - Length(Prefix))
    else
      Target.AddLine(Piece, AFile, Line, 0);
    First := False;
    Inc(Position);
    Inc(Line);
  until Position > Len;
end;

function IsSpace(Value: UInt8): Boolean;
begin
  Result := (Value = 32) or (Value = 9) or (Value = 10) or (Value = 13);
end;

function IsNameByte(Value: UInt8): Boolean;
begin
  Result := ((Value >= 65) and (Value <= 90)) or ((Value >= 97) and (Value <= 122)) or
    ((Value >= 48) and (Value <= 57)) or (Value = 95);
end;

procedure SkipSpaces(const Source: string; var Position: Int);
begin
  while (Position < Length(Source)) and IsSpace(Source[Position]) do
    Inc(Position);
end;

{ Se in Position c'è la parola (senza badare alle maiuscole) la salta. }
function TakeWord(const Source: string; var Position: Int; const Wanted: string): Boolean;
begin
  Result := LowerCase(Copy(Source, Position, Length(Wanted))) = Wanted;
  if Result then
    Inc(Position, Length(Wanted));
end;

{ Se in StartPos comincia una direttiva <!--#include ...-->, ne estrae i dati. }
function ParseInclude(const Source: string; StartPos: Int): TIncludeDirective;
var
  Len, Position, Start: Int;
begin
  Result.Found := False;
  Result.Malformed := False;
  Result.Spec := '';
  Result.IsVirtual := False;
  Result.EndPos := StartPos;
  Len := Length(Source);
  if Copy(Source, StartPos, 4) <> '<!--' then
    Exit;
  Position := StartPos + 4;
  SkipSpaces(Source, Position);
  if not TakeWord(Source, Position, '#include') then
    Exit;
  { "#includere" non è la direttiva }
  if (Position < Len) and IsNameByte(Source[Position]) then
    Exit;
  { da qui in poi è una direttiva: se non è completa è un errore, non testo }
  Result.Malformed := True;
  SkipSpaces(Source, Position);
  if TakeWord(Source, Position, 'virtual') then
    Result.IsVirtual := True
  else if not TakeWord(Source, Position, 'file') then
    Exit;
  SkipSpaces(Source, Position);
  if (Position >= Len) or (Source[Position] <> 61) then
    Exit;
  Inc(Position);
  SkipSpaces(Source, Position);
  if (Position >= Len) or (Source[Position] <> 34) then
    Exit;
  Inc(Position);
  Start := Position;
  while (Position < Len) and (Source[Position] <> 34) and (Source[Position] <> NewLine) do
    Inc(Position);
  if (Position >= Len) or (Source[Position] <> 34) then
    Exit;
  Result.Spec := Copy(Source, Start, Position - Start);
  Inc(Position);
  SkipSpaces(Source, Position);
  if Copy(Source, Position, 3) <> '-->' then
    Exit;
  if Result.Spec = '' then
    Exit;
  Result.EndPos := Position + 3;
  Result.Malformed := False;
  Result.Found := True;
end;

{ Dove comincia Sub (due byte) da From in poi; -1 se non c'è. }
function FindPair(const Source, Sub: string; From: Int): Int;
var
  Position: Int;
begin
  for Position := From to Length(Source) - 2 do
    if (Source[Position] = Sub[0]) and (Source[Position + 1] = Sub[1]) then
      Exit(Position);
  Result := -1;
end;

constructor TTranslator.Create;
begin
  inherited Create();
  Decl := TLineList.Create();
  Body := TLineList.Create();
  Files := TList<String>.Create();
  Stack := TList<String>.Create();
end;

function TTranslator.AddFile(const Name: string): Int;
begin
  Result := Files.Count;
  Files.Add(Name);
end;

procedure TTranslator.Fail(AFile, ALine, ACol: Int; const Msg: string);
begin
  raise EPspError.CreatePos(pekTranslate, Files[AFile], ALine, ACol, Msg);
end;

procedure TTranslator.Translate(const Source: string; AFile: Int);
var
  Len, Position, OpenPos, ClosePos, CodeStart, Block, Comment, Index: Int;
  Line, Col, OpenLine, OpenCol, EndLine, EndCol, Child: Int;
  Kind: UInt8;
  Code, IncName, IncContent: string;
  IsInclude: Boolean;
  Directive: TIncludeDirective;

  procedure Advance(UpTo: Int);
  begin
    while Position < UpTo do
    begin
      if Source[Position] = NewLine then
      begin
        Inc(Line);
        Col := 1;
      end
      else
        Inc(Col);
      Inc(Position);
    end;
  end;

begin
  Len := Length(Source);
  Position := 0;
  Line := 1;
  Col := 1;
  while Position < Len do
  begin
    { il prossimo punto in cui il testo HTML si interrompe: un blocco o una direttiva di inclusione }
    IsInclude := False;
    Block := FindPair(Source, '<%', Position);
    if Block < 0 then
      Block := Len;
    OpenPos := Block;
    if Loader <> nil then
    begin
      Comment := Position;
      while True do
      begin
        Comment := FindPair(Source, '<!', Comment);
        if (Comment < 0) or (Comment > Block) then
          Break;
        Directive := ParseInclude(Source, Comment);
        if Directive.Found or Directive.Malformed then
        begin
          IsInclude := True;
          OpenPos := Comment;
          Break;
        end;
        Inc(Comment, 2);
      end;
    end;
    if OpenPos > Position then
    begin
      EmitText(Body, Copy(Source, Position, OpenPos - Position), AFile, Line);
      Advance(OpenPos);
    end;
    if Position >= Len then
      Break;
    OpenLine := Line;
    OpenCol := Col;

    if IsInclude then
    begin
      if not Directive.Found then
        Fail(AFile, OpenLine, OpenCol,
          'direttiva di inclusione non valida: attesa <!--#include file="..."--> o virtual="..."');
      if Stack.Count >= PspMaxIncludeDepth then
        Fail(AFile, OpenLine, OpenCol, 'inclusioni annidate oltre il massimo');
      if not Loader.LoadInclude(Files[AFile], Directive.Spec, Directive.IsVirtual, IncName, IncContent) then
        Fail(AFile, OpenLine, OpenCol, 'file incluso non trovato o non ammesso: ' + Directive.Spec);
      for Index := 0 to Stack.Count - 1 do
        if Stack[Index] = IncName then
          Fail(AFile, OpenLine, OpenCol, 'inclusione ciclica: ' + Directive.Spec);
      Child := AddFile(IncName);
      Stack.Add(IncName);
      Index := Directive.EndPos;
      Translate(IncContent, Child);
      Stack.Delete(Stack.Count - 1);
      Advance(Index);
      Continue;
    end;

    CodeStart := OpenPos + 2;
    Kind := 32;
    if (CodeStart < Len) and ((Source[CodeStart] = 61) or (Source[CodeStart] = 33)) then
    begin
      Kind := Source[CodeStart];
      Inc(CodeStart);
    end;
    ClosePos := FindPair(Source, '%>', CodeStart);
    if ClosePos < 0 then
      Fail(AFile, OpenLine, OpenCol, 'blocco <% non chiuso da %>');
    Advance(CodeStart);
    Code := Copy(Source, CodeStart, ClosePos - CodeStart);
    Advance(ClosePos);
    EndLine := Line;
    EndCol := Col;
    if Kind = 61 then
    begin
      if Trim(Code) = '' then
        Fail(AFile, OpenLine, OpenCol, 'espressione vuota in <%= %>');
      EmitCode(Body, Code, PspWriteProc + '(', AFile, OpenLine, OpenCol + 3);
      Body.AddLine(');', AFile, EndLine, EndCol - 1);
    end
    else if Kind = 33 then
      EmitCode(Decl, Code, '', AFile, OpenLine, OpenCol + 3)
    else
      EmitCode(Body, Code, '', AFile, OpenLine, OpenCol + 2);
    Advance(ClosePos + 2);
  end;
end;

function PspTranslatePage(const Source, MainFile, Prelude: string; Loader: IPspIncludeLoader): TPspTranslation;
var
  Translator: TTranslator;
  Builder: TStringBuilder;
  Index, LastLine, Child: Int;
  IncName, IncContent: string;
  Origin: TPspLineOrigin;
begin
  Translator := TTranslator.Create();
  Translator.Loader := Loader;
  Translator.AddFile(MainFile);
  Translator.Stack.Add(MainFile);
  if Prelude <> '' then
  begin
    if (Loader = nil) or not Loader.LoadInclude(MainFile, Prelude, True, IncName, IncContent) then
      Translator.Fail(0, 1, 1, 'codice comune non trovato o non ammesso: ' + Prelude);
    Child := Translator.AddFile(IncName);
    Translator.Stack.Add(IncName);
    Translator.Translate(IncContent, Child);
    Translator.Stack.Delete(Translator.Stack.Count - 1);
  end;
  Translator.Translate(Source, 0);

  LastLine := 1;
  for Index := 0 to Length(Source) - 1 do
    if Source[Index] = NewLine then
      Inc(LastLine);
  Result := TPspTranslation.Create();
  Builder := TStringBuilder.Create();
  for Index := 0 to Translator.Decl.Lines.Count - 1 do
  begin
    Builder.Append(Translator.Decl.Lines[Index]);
    Builder.AppendByte(NewLine);
    Result.Map.Add(Translator.Decl.Origins[Index]);
  end;
  Builder.Append('begin');
  Builder.AppendByte(NewLine);
  Origin.FileIndex := 0;
  Origin.PageLine := 1;
  Origin.ColDelta := 0;
  Result.Map.Add(Origin);
  for Index := 0 to Translator.Body.Lines.Count - 1 do
  begin
    Builder.Append(Translator.Body.Lines[Index]);
    Builder.AppendByte(NewLine);
    Result.Map.Add(Translator.Body.Origins[Index]);
  end;
  Builder.Append('end.');
  Builder.AppendByte(NewLine);
  Origin.PageLine := LastLine;
  Result.Map.Add(Origin);
  Result.Script := Builder.ToString();
  for Index := 0 to Translator.Files.Count - 1 do
    Result.Files.Add(Translator.Files[Index]);
end;

function PspTranslateText(const Source: string): TPspTranslation;
begin
  Result := PspTranslatePage(Source, '', '', nil);
end;

end.
