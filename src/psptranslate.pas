unit psptranslate;

{ Traduce una pagina .psp (HTML con blocchi di Pascal) in UN solo script Pascal Script.

    <% istruzioni %>     istruzioni nude, inserite nel corpo dello script
    <%= espressione %>   Write(espressione): output così com'è, come in ASP
                         (per codificare: <%= Server.HTMLEncode(x) %>)
    <%! dichiarazioni %> var/type/const/function, portate prima del "begin"
    <!--#include file="x.inc"-->      il file, relativo a quello che lo include
    <!--#include virtual="/x.inc"-->  il file, relativo alla radice del sito
    tutto il resto       Write('...'): output così com'è

  Un file incluso è tradotto come se il suo testo fosse al posto della direttiva: può contenere
  HTML, blocchi e altre inclusioni.

  Ogni riga dello script generato ricorda da quale file, riga e colonna proviene, così gli errori
  si riportano alla pagina (o al file incluso) e non allo script tradotto. }

{$mode objfpc}{$H+}

interface

uses
  SysUtils;

const
  PspMaxIncludeDepth = 16;

type
  { Origine di una riga dello script: FileIndex è l'indice in Files (0 = la pagina);
    colonna nel file = colonna dello script + ColDelta. }
  TPspLineOrigin = record
    FileIndex: Integer;
    PageLine: Integer;
    ColDelta: Integer;
  end;
  TPspLineMap = array of TPspLineOrigin;
  TPspFileList = array of string;

  { Carica un file incluso. FromFile è il file che contiene la direttiva. Restituisce falso se il
    file non esiste o non è ammesso; FileName è il nome con cui comparirà negli errori. }
  TPspIncludeLoader = function(const FromFile, Spec: string; IsVirtual: Boolean;
    out FileName, Content: string): Boolean of object;

  TPspErrorKind = (pekTranslate, pekCompile, pekRuntime, pekLimit);

  EPspError = class(Exception)
  private
    FKind: TPspErrorKind;
    FFileName: string;
    FLine, FCol: Integer;
    FDetail: string;
  public
    constructor CreatePos(AKind: TPspErrorKind; const AFileName: string; ALine, ACol: Integer;
      const ADetail: string);
    property Kind: TPspErrorKind read FKind;
    property FileName: string read FFileName;
    property Line: Integer read FLine;
    property Col: Integer read FCol;
    property Detail: string read FDetail;
  end;

const
  PspWriteProc = 'Write';

{ Traduce Source senza inclusioni: una direttiva #include resta testo. }
procedure PspTranslatePage(const Source: string; out Script: string; out Map: TPspLineMap); overload;

{ Traduce Source risolvendo le inclusioni con Loader. MainFile è il nome della pagina (Files[0]).
  Solleva EPspError (pekTranslate), con il nome del file in cui si trova l'errore. }
procedure PspTranslatePage(const Source, MainFile: string; Loader: TPspIncludeLoader;
  out Script: string; out Map: TPspLineMap; out Files: TPspFileList); overload;

{ Come sopra, ma prima della pagina traduce il file Prelude (indirizzo dalla radice, come in
  #include virtual): dichiarazioni e codice comuni a tutte le pagine del sito. Le posizioni
  della pagina restano le sue. }
procedure PspTranslatePage(const Source, MainFile, Prelude: string; Loader: TPspIncludeLoader;
  out Script: string; out Map: TPspLineMap; out Files: TPspFileList); overload;

{ Riporta una posizione dello script (1-based) alla pagina. }
procedure PspMapPosition(const Map: TPspLineMap; ScriptRow, ScriptCol: Integer;
  out PageLine, PageCol: Integer); overload;
procedure PspMapPosition(const Map: TPspLineMap; ScriptRow, ScriptCol: Integer;
  out FileIndex, PageLine, PageCol: Integer); overload;

function PspHtmlEncode(const S: string): string;

implementation

const
  MaxLiteralChunk = 200;
  KindNames: array[TPspErrorKind] of string = ('traduzione', 'compilazione', 'esecuzione', 'limite');

constructor EPspError.CreatePos(AKind: TPspErrorKind; const AFileName: string; ALine, ACol: Integer;
  const ADetail: string);
begin
  FKind := AKind;
  FFileName := AFileName;
  FLine := ALine;
  FCol := ACol;
  FDetail := ADetail;
  if ALine > 0 then
    inherited CreateFmt('%s(%d,%d): errore di %s: %s', [AFileName, ALine, ACol, KindNames[AKind], ADetail])
  else
    inherited CreateFmt('%s: errore di %s: %s', [AFileName, KindNames[AKind], ADetail]);
end;

function PspHtmlEncode(const S: string): string;
var
  I: Integer;
begin
  Result := '';
  for I := 1 to Length(S) do
    case S[I] of
      '&': Result := Result + '&amp;';
      '<': Result := Result + '&lt;';
      '>': Result := Result + '&gt;';
      '"': Result := Result + '&quot;';
      '''': Result := Result + '&#39;';
    else
      Result := Result + S[I];
    end;
end;

type
  TLineList = record
    Lines: array of string;
    Origins: TPspLineMap;
    Count: Integer;
  end;

procedure AddLine(var L: TLineList; const S: string; AFile, APageLine, AColDelta: Integer);
begin
  if L.Count = Length(L.Lines) then
  begin
    SetLength(L.Lines, L.Count * 2 + 16);
    SetLength(L.Origins, L.Count * 2 + 16);
  end;
  L.Lines[L.Count] := S;
  L.Origins[L.Count].FileIndex := AFile;
  L.Origins[L.Count].PageLine := APageLine;
  L.Origins[L.Count].ColDelta := AColDelta;
  Inc(L.Count);
end;

{ Letterale Pascal per S: caratteri stampabili fra apici, gli altri come #nn. }
function PascalLiteral(const S: string): string;
var
  I: Integer;
  InQuote: Boolean;
begin
  Result := '';
  InQuote := False;
  for I := 1 to Length(S) do
    if (S[I] < ' ') or (S[I] = #127) then
    begin
      if InQuote then
      begin
        Result := Result + '''';
        InQuote := False;
      end;
      Result := Result + '#' + IntToStr(Ord(S[I]));
    end
    else
    begin
      if not InQuote then
      begin
        Result := Result + '''';
        InQuote := True;
      end;
      if S[I] = '''' then
        Result := Result + ''''''
      else
        Result := Result + S[I];
    end;
  if InQuote then
    Result := Result + '''';
  if Result = '' then
    Result := '''''';
end;

{ Testo HTML: un Write per riga della pagina, spezzando le righe molto lunghe. }
procedure EmitText(var Body: TLineList; const Text: string; AFile, StartLine: Integer);
var
  P, Start, Line, Len, ChunkEnd: Integer;
begin
  Len := Length(Text);
  P := 1;
  Line := StartLine;
  while P <= Len do
  begin
    Start := P;
    while (P <= Len) and (Text[P] <> #10) and (P - Start < MaxLiteralChunk) do
      Inc(P);
    { non spezzare a metà una sequenza UTF-8 }
    while (P <= Len) and (P > Start) and (Text[P] <> #10) and ((Ord(Text[P]) and $C0) = $80) do
      Inc(P);
    ChunkEnd := P;
    if (P <= Len) and (Text[P] = #10) then
      Inc(ChunkEnd);
    AddLine(Body, PspWriteProc + '(' + PascalLiteral(Copy(Text, Start, ChunkEnd - Start)) + ');',
      AFile, Line, 0);
    if (P <= Len) and (Text[P] = #10) then
      Inc(Line);
    P := ChunkEnd;
  end;
end;

{ Codice di un blocco: riga per riga, così righe e colonne restano quelle della pagina.
  Prefix va davanti alla prima riga (serve a <%= %>). }
procedure EmitCode(var L: TLineList; const Code, Prefix: string; AFile, StartLine, StartCol: Integer);
var
  P, Start, Line, Len: Integer;
  First: Boolean;
  S: string;
begin
  Len := Length(Code);
  P := 1;
  Line := StartLine;
  First := True;
  repeat
    Start := P;
    while (P <= Len) and (Code[P] <> #10) do
      Inc(P);
    S := Copy(Code, Start, P - Start);
    if (S <> '') and (S[Length(S)] = #13) then
      SetLength(S, Length(S) - 1);
    if First then
      AddLine(L, Prefix + S, AFile, Line, StartCol - 1 - Length(Prefix))
    else
      AddLine(L, S, AFile, Line, 0);
    First := False;
    Inc(P);
    Inc(Line);
  until P > Len;
end;

type
  TTranslator = class
    Decl, Body: TLineList;
    Files: TPspFileList;
    Loader: TPspIncludeLoader;
    { file in corso di traduzione, dal più esterno: serve a riconoscere i cicli }
    Stack: array of string;
    function AddFile(const Name: string): Integer;
    procedure Fail(AFile, ALine, ACol: Integer; const Msg: string);
    procedure Translate(const Source: string; AFile: Integer);
  end;

function TTranslator.AddFile(const Name: string): Integer;
begin
  Result := Length(Files);
  SetLength(Files, Result + 1);
  Files[Result] := Name;
end;

procedure TTranslator.Fail(AFile, ALine, ACol: Integer; const Msg: string);
begin
  raise EPspError.CreatePos(pekTranslate, Files[AFile], ALine, ACol, Msg);
end;

{ Se in P comincia una direttiva <!--#include ...-->, ne estrae i dati.
  Malformed: comincia come una direttiva ma non è scritta bene. }
function ParseInclude(const Source: string; P: Integer; out Spec: string; out IsVirtual: Boolean;
  out EndPos: Integer; out Malformed: Boolean): Boolean;
var
  Len, Q, Start: Integer;

  procedure SkipSpaces;
  begin
    while (Q <= Len) and (Source[Q] in [' ', #9, #10, #13]) do
      Inc(Q);
  end;

  function Word(const W: string): Boolean;
  begin
    Result := LowerCase(Copy(Source, Q, Length(W))) = W;
    if Result then
      Inc(Q, Length(W));
  end;

begin
  Result := False;
  Malformed := False;
  Spec := '';
  IsVirtual := False;
  EndPos := P;
  Len := Length(Source);
  if Copy(Source, P, 4) <> '<!--' then
    Exit;
  Q := P + 4;
  SkipSpaces;
  if not Word('#include') then
    Exit;
  { "#includere" non è la direttiva }
  if (Q <= Len) and (Source[Q] in ['A'..'Z', 'a'..'z', '0'..'9', '_']) then
    Exit;
  { da qui in poi è una direttiva: se non è completa è un errore, non testo }
  Malformed := True;
  SkipSpaces;
  if Word('virtual') then
    IsVirtual := True
  else if not Word('file') then
    Exit;
  SkipSpaces;
  if (Q > Len) or (Source[Q] <> '=') then
    Exit;
  Inc(Q);
  SkipSpaces;
  if (Q > Len) or (Source[Q] <> '"') then
    Exit;
  Inc(Q);
  Start := Q;
  while (Q <= Len) and not (Source[Q] in ['"', #10]) do
    Inc(Q);
  if (Q > Len) or (Source[Q] <> '"') then
    Exit;
  Spec := Copy(Source, Start, Q - Start);
  Inc(Q);
  SkipSpaces;
  if Copy(Source, Q, 3) <> '-->' then
    Exit;
  if Spec = '' then
    Exit;
  EndPos := Q + 3;
  Malformed := False;
  Result := True;
end;

procedure TTranslator.Translate(const Source: string; AFile: Integer);
var
  Len, P, OpenPos, ClosePos, CodeStart, IncEnd, I: Integer;
  Line, Col, OpenLine, OpenCol, EndLine, EndCol, Child: Integer;
  Kind: Char;
  Code, Spec, IncName, IncContent: string;
  IsInclude, IsVirtual, Malformed: Boolean;

  procedure Advance(UpTo: Integer);
  begin
    while P < UpTo do
    begin
      if Source[P] = #10 then
      begin
        Inc(Line);
        Col := 1;
      end
      else
        Inc(Col);
      Inc(P);
    end;
  end;

  function FindFrom(const Sub: string; From: Integer): Integer;
  var
    K: Integer;
  begin
    for K := From to Len - Length(Sub) + 1 do
      if (Source[K] = Sub[1]) and (Source[K + 1] = Sub[2]) then
        Exit(K);
    Result := 0;
  end;

  { Prossimo punto in cui il testo HTML si interrompe: un blocco <% o una direttiva di inclusione. }
  function NextMarker(From: Integer): Integer;
  var
    Blk, Cmt, E: Integer;
    S: string;
    V, M: Boolean;
  begin
    IsInclude := False;
    Blk := FindFrom('<%', From);
    if Blk = 0 then
      Blk := Len + 1;
    Result := Blk;
    if Loader = nil then
      Exit;
    Cmt := From;
    repeat
      Cmt := FindFrom('<!', Cmt);
      if (Cmt = 0) or (Cmt > Blk) then
        Exit;
      if ParseInclude(Source, Cmt, S, V, E, M) or M then
      begin
        IsInclude := True;
        Exit(Cmt);
      end;
      Inc(Cmt, 2);
    until False;
  end;

begin
  Len := Length(Source);
  P := 1;
  Line := 1;
  Col := 1;
  while P <= Len do
  begin
    OpenPos := NextMarker(P);
    if OpenPos > P then
    begin
      EmitText(Body, Copy(Source, P, OpenPos - P), AFile, Line);
      Advance(OpenPos);
    end;
    if P > Len then
      Break;
    OpenLine := Line;
    OpenCol := Col;

    if IsInclude then
    begin
      if not ParseInclude(Source, OpenPos, Spec, IsVirtual, IncEnd, Malformed) then
        Fail(AFile, OpenLine, OpenCol,
          'direttiva di inclusione non valida: attesa <!--#include file="..."--> o virtual="..."');
      if Length(Stack) >= PspMaxIncludeDepth then
        Fail(AFile, OpenLine, OpenCol, 'inclusioni annidate oltre il massimo');
      if not Loader(Files[AFile], Spec, IsVirtual, IncName, IncContent) then
        Fail(AFile, OpenLine, OpenCol, 'file incluso non trovato o non ammesso: ' + Spec);
      for I := 0 to High(Stack) do
        if Stack[I] = IncName then
          Fail(AFile, OpenLine, OpenCol, 'inclusione ciclica: ' + Spec);
      Child := AddFile(IncName);
      SetLength(Stack, Length(Stack) + 1);
      Stack[High(Stack)] := IncName;
      Translate(IncContent, Child);
      SetLength(Stack, Length(Stack) - 1);
      Advance(IncEnd);
      Continue;
    end;

    CodeStart := OpenPos + 2;
    Kind := ' ';
    if (CodeStart <= Len) and (Source[CodeStart] in ['=', '!']) then
    begin
      Kind := Source[CodeStart];
      Inc(CodeStart);
    end;
    ClosePos := FindFrom('%>', CodeStart);
    if ClosePos = 0 then
      Fail(AFile, OpenLine, OpenCol, 'blocco <% non chiuso da %>');
    Advance(CodeStart);
    Code := Copy(Source, CodeStart, ClosePos - CodeStart);
    Advance(ClosePos);
    EndLine := Line;
    EndCol := Col;
    case Kind of
      '=':
        begin
          if Trim(Code) = '' then
            Fail(AFile, OpenLine, OpenCol, 'espressione vuota in <%= %>');
          EmitCode(Body, Code, PspWriteProc + '(', AFile, OpenLine, OpenCol + 3);
          AddLine(Body, ');', AFile, EndLine, EndCol - 1);
        end;
      '!':
        EmitCode(Decl, Code, '', AFile, OpenLine, OpenCol + 3);
    else
      EmitCode(Body, Code, '', AFile, OpenLine, OpenCol + 2);
    end;
    Advance(ClosePos + 2);
  end;
end;

procedure PspTranslatePage(const Source, MainFile: string; Loader: TPspIncludeLoader;
  out Script: string; out Map: TPspLineMap; out Files: TPspFileList);
begin
  PspTranslatePage(Source, MainFile, '', Loader, Script, Map, Files);
end;

procedure PspTranslatePage(const Source, MainFile, Prelude: string; Loader: TPspIncludeLoader;
  out Script: string; out Map: TPspLineMap; out Files: TPspFileList);
var
  T: TTranslator;
  I, N, LastLine, Child: Integer;
  IncName, IncContent: string;
begin
  T := TTranslator.Create;
  try
    T.Loader := Loader;
    T.AddFile(MainFile);
    SetLength(T.Stack, 1);
    T.Stack[0] := MainFile;
    if Prelude <> '' then
    begin
      if not Loader(MainFile, Prelude, True, IncName, IncContent) then
        T.Fail(0, 1, 1, 'codice comune non trovato o non ammesso: ' + Prelude);
      Child := T.AddFile(IncName);
      SetLength(T.Stack, 2);
      T.Stack[1] := IncName;
      T.Translate(IncContent, Child);
      SetLength(T.Stack, 1);
    end;
    T.Translate(Source, 0);

    LastLine := 1;
    for I := 1 to Length(Source) do
      if Source[I] = #10 then
        Inc(LastLine);
    N := T.Decl.Count + T.Body.Count + 2;
    SetLength(Map, N);
    Script := '';
    for I := 0 to T.Decl.Count - 1 do
    begin
      Script := Script + T.Decl.Lines[I] + #10;
      Map[I] := T.Decl.Origins[I];
    end;
    Script := Script + 'begin'#10;
    Map[T.Decl.Count].FileIndex := 0;
    Map[T.Decl.Count].PageLine := 1;
    Map[T.Decl.Count].ColDelta := 0;
    for I := 0 to T.Body.Count - 1 do
    begin
      Script := Script + T.Body.Lines[I] + #10;
      Map[T.Decl.Count + 1 + I] := T.Body.Origins[I];
    end;
    Script := Script + 'end.'#10;
    Map[N - 1].FileIndex := 0;
    Map[N - 1].PageLine := LastLine;
    Map[N - 1].ColDelta := 0;
    Files := T.Files;
  finally
    T.Free;
  end;
end;

procedure PspTranslatePage(const Source: string; out Script: string; out Map: TPspLineMap);
var
  Files: TPspFileList;
begin
  PspTranslatePage(Source, '', nil, Script, Map, Files);
end;

procedure PspMapPosition(const Map: TPspLineMap; ScriptRow, ScriptCol: Integer;
  out FileIndex, PageLine, PageCol: Integer);
begin
  FileIndex := 0;
  if (ScriptRow < 1) or (ScriptRow > Length(Map)) then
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

procedure PspMapPosition(const Map: TPspLineMap; ScriptRow, ScriptCol: Integer;
  out PageLine, PageCol: Integer);
var
  FileIndex: Integer;
begin
  PspMapPosition(Map, ScriptRow, ScriptCol, FileIndex, PageLine, PageCol);
end;

end.
