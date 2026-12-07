unit psptranslate;

{ Traduce una pagina .psp (HTML con blocchi di Pascal) in UN solo script Pascal Script.

    <% istruzioni %>     istruzioni nude, inserite nel corpo dello script
    <%= espressione %>   Write(espressione): output così com'è, come in ASP
                         (per codificare: <%= Server.HTMLEncode(x) %>)
    <%! dichiarazioni %> var/type/const/function, portate prima del "begin"
    tutto il resto       Write('...'): output così com'è

  Ogni riga dello script generato ricorda da quale riga e colonna della pagina proviene,
  così gli errori si riportano alla pagina e non allo script tradotto. }

{$mode objfpc}{$H+}

interface

uses
  SysUtils;

type
  { Origine di una riga dello script: colonna della pagina = colonna dello script + ColDelta. }
  TPspLineOrigin = record
    PageLine: Integer;
    ColDelta: Integer;
  end;
  TPspLineMap = array of TPspLineOrigin;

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
    property FileName: string read FFileName write FFileName;
    property Line: Integer read FLine;
    property Col: Integer read FCol;
    property Detail: string read FDetail;
  end;

const
  PspWriteProc = 'Write';

{ Traduce Source. Solleva EPspError (pekTranslate) su un blocco non chiuso. }
procedure PspTranslatePage(const Source: string; out Script: string; out Map: TPspLineMap);

{ Riporta una posizione dello script (1-based) alla pagina. }
procedure PspMapPosition(const Map: TPspLineMap; ScriptRow, ScriptCol: Integer;
  out PageLine, PageCol: Integer);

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

procedure AddLine(var L: TLineList; const S: string; APageLine, AColDelta: Integer);
begin
  if L.Count = Length(L.Lines) then
  begin
    SetLength(L.Lines, L.Count * 2 + 16);
    SetLength(L.Origins, L.Count * 2 + 16);
  end;
  L.Lines[L.Count] := S;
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
procedure EmitText(var Body: TLineList; const Text: string; StartLine: Integer);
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
    AddLine(Body, PspWriteProc + '(' + PascalLiteral(Copy(Text, Start, ChunkEnd - Start)) + ');', Line, 0);
    if (P <= Len) and (Text[P] = #10) then
      Inc(Line);
    P := ChunkEnd;
  end;
end;

{ Codice di un blocco: riga per riga, così righe e colonne restano quelle della pagina.
  Prefix va davanti alla prima riga (serve a <%= %>). }
procedure EmitCode(var L: TLineList; const Code, Prefix: string; StartLine, StartCol: Integer);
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
      AddLine(L, Prefix + S, Line, StartCol - 1 - Length(Prefix))
    else
      AddLine(L, S, Line, 0);
    First := False;
    Inc(P);
    Inc(Line);
  until P > Len;
end;

procedure PspTranslatePage(const Source: string; out Script: string; out Map: TPspLineMap);
var
  Decl, Body: TLineList;
  Len, P, OpenPos, ClosePos, CodeStart: Integer;
  Line, Col, TextLine, OpenLine, OpenCol, EndLine, EndCol: Integer;
  Kind: Char;
  Code: string;
  I, N: Integer;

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

begin
  Decl.Count := 0;
  Body.Count := 0;
  Len := Length(Source);
  P := 1;
  Line := 1;
  Col := 1;
  while P <= Len do
  begin
    OpenPos := FindFrom('<%', P);
    if OpenPos = 0 then
      OpenPos := Len + 1;
    if OpenPos > P then
    begin
      TextLine := Line;
      EmitText(Body, Copy(Source, P, OpenPos - P), TextLine);
      Advance(OpenPos);
    end;
    if P > Len then
      Break;

    OpenLine := Line;
    OpenCol := Col;
    CodeStart := OpenPos + 2;
    Kind := ' ';
    if (CodeStart <= Len) and (Source[CodeStart] in ['=', '!']) then
    begin
      Kind := Source[CodeStart];
      Inc(CodeStart);
    end;
    ClosePos := FindFrom('%>', CodeStart);
    if ClosePos = 0 then
      raise EPspError.CreatePos(pekTranslate, '', OpenLine, OpenCol, 'blocco <% non chiuso da %>');
    Advance(CodeStart);
    Code := Copy(Source, CodeStart, ClosePos - CodeStart);
    Advance(ClosePos);
    EndLine := Line;
    EndCol := Col;
    case Kind of
      '=':
        begin
          if Trim(Code) = '' then
            raise EPspError.CreatePos(pekTranslate, '', OpenLine, OpenCol, 'espressione vuota in <%= %>');
          EmitCode(Body, Code, PspWriteProc + '(', OpenLine, OpenCol + 3);
          AddLine(Body, ');', EndLine, EndCol - 1);
        end;
      '!':
        EmitCode(Decl, Code, '', OpenLine, OpenCol + 3);
    else
      EmitCode(Body, Code, '', OpenLine, OpenCol + 2);
    end;
    Advance(ClosePos + 2);
  end;

  N := Decl.Count + Body.Count + 2;
  SetLength(Map, N);
  Script := '';
  for I := 0 to Decl.Count - 1 do
  begin
    Script := Script + Decl.Lines[I] + #10;
    Map[I] := Decl.Origins[I];
  end;
  Script := Script + 'begin'#10;
  Map[Decl.Count].PageLine := 1;
  Map[Decl.Count].ColDelta := 0;
  for I := 0 to Body.Count - 1 do
  begin
    Script := Script + Body.Lines[I] + #10;
    Map[Decl.Count + 1 + I] := Body.Origins[I];
  end;
  Script := Script + 'end.'#10;
  Map[N - 1].PageLine := Line;
  Map[N - 1].ColDelta := 0;
end;

procedure PspMapPosition(const Map: TPspLineMap; ScriptRow, ScriptCol: Integer;
  out PageLine, PageCol: Integer);
begin
  if (ScriptRow < 1) or (ScriptRow > Length(Map)) then
  begin
    PageLine := 0;
    PageCol := 0;
    Exit;
  end;
  PageLine := Map[ScriptRow - 1].PageLine;
  PageCol := ScriptCol + Map[ScriptRow - 1].ColDelta;
  if PageCol < 1 then
    PageCol := 1;
end;

end.
