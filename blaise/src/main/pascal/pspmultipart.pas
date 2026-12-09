{ I moduli inviati come multipart/form-data (quelli che caricano file), letti dal corpo della
  richiesta già in memoria.

  Le parti si consegnano nell'ordine in cui sono state inviate. Una parte con un nome di file è un
  file caricato anche se è vuota; senza nome di file è un campo. Il corpo deve cominciare col
  confine dichiarato in Content-Type (boundary=...) e avere la riga di chiusura (--confine--):
  altrimenti non è completo, e il server risponde 400.
  Le intestazioni di una parte si leggono come le legge fcl-web (THTTPMimeItem.Process): la
  versione per Free Pascal ha la stessa unità, e le due devono dare lo stesso risultato. }
unit pspmultipart;

interface

uses
  SysUtils, StrUtils, Generics.Collections, psphttp;

type
  TPspUpload = class
  public
    FieldName, FileName, ContentType, Data: string;
  end;

{ Vero se l'intestazione Content-Type dice multipart/form-data. }
function PspIsMultipart(const ContentType: string): Boolean;
{ Il confine dichiarato: il valore di boundary=, senza virgolette; '' se manca. }
function PspMultipartBoundary(const ContentType: string): string;
{ Vero se il corpo comincia col confine e ha la riga di chiusura. }
function PspMultipartIsComplete(const ContentType, Body: string): Boolean;
{ Aggiunge a Fields i campi (per un file: il nome dato dal cliente) e a Files i file, nell'ordine
  d'invio. Di un corpo non completo non legge nulla. }
procedure PspParseMultipart(const ContentType, Body: string; Fields: TPspPairs; Files: TList<TPspUpload>);

implementation

type
  TMimePart = class
  public
    Name, FileName, ContentType, Data: string;
  end;

  { Una riga d'intestazione di una parte, consumata una parola alla volta. }
  TWordReader = class
  public
    Rest: string;
    function Next: string;
  end;

function PspIsMultipart(const ContentType: string): Boolean;
begin
  Result := Pos('MULTIPART/FORM-DATA', UpperCase(ContentType)) >= 0;
end;

{ Dove comincia Pattern in Text a partire da Start; -1 se non c'è. }
function FindFrom(const Text, Pattern: string; Start: Int): Int;
var
  Position, Offset, Last, First: Int;
  Same: Boolean;
begin
  Result := -1;
  if Pattern = '' then
    Exit;
  Last := Length(Text) - Length(Pattern);
  First := Pattern[0];
  Position := Start;
  while Position <= Last do
  begin
    if Text[Position] = First then
    begin
      Same := True;
      Offset := 1;
      while Same and (Offset < Length(Pattern)) do
      begin
        if Text[Position + Offset] <> Pattern[Offset] then
          Same := False;
        Inc(Offset);
      end;
      if Same then
        Exit(Position);
    end;
    Inc(Position);
  end;
end;

{ La prossima parola: fino a «;», «:» o «=» fuori dalle virgolette; spazi e virgolette non ne
  fanno parte (dentro le virgolette gli spazi sì). }
function TWordReader.Next: string;
var
  Builder: TStringBuilder;
  Position, Code: Int;
  Quoted: Boolean;
begin
  Builder := TStringBuilder.Create();
  Quoted := False;
  for Position := 0 to Length(Rest) - 1 do
  begin
    Code := Rest[Position];
    if Code = 34 then
      Quoted := not Quoted
    else
    begin
      if Quoted or not ((Code = 32) or (Code = 61) or (Code = 59) or (Code = 58)) then
        Builder.AppendByte(UInt8(Code));
      if not Quoted and ((Code = 59) or (Code = 58) or (Code = 61)) then
      begin
        Rest := Copy(Rest, Position + 1, Length(Rest) - Position - 1);
        Exit(Builder.ToString());
      end;
    end;
  end;
  Rest := '';
  Result := Builder.ToString();
end;

{ Intestazioni fino alla riga vuota, poi il contenuto senza l'a capo che precede il confine. }
function ReadPart(const Text: string): TMimePart;
var
  Reader: TWordReader;
  Position, LineEnd: Int;
  Line, Header, Value: string;
begin
  Result := TMimePart.Create();
  Reader := TWordReader.Create();
  Position := 0;
  while True do
  begin
    LineEnd := FindFrom(Text, #13#10, Position);
    if LineEnd < 0 then
      Break;
    Line := Copy(Text, Position, LineEnd - Position);
    Position := LineEnd + 2;
    if Line = '' then
      Break;
    Reader.Rest := Line;
    Header := Reader.Next();
    while Header <> '' do
    begin
      Value := Reader.Next();
      { in una variabile: «case LowerCase(...) of» non rilascia il testo (Blaise 0.17.0-SNAPSHOT) }
      Header := LowerCase(Header);
      case Header of
        'name': Result.Name := Value;
        'filename': Result.FileName := Value;
        'content-type': Result.ContentType := Value;
      end;
      Header := Reader.Next();
    end;
  end;
  if Length(Text) - Position > 2 then
    Result.Data := Copy(Text, Position, Length(Text) - Position - 2)
  else
    Result.Data := '';
end;

function PspMultipartBoundary(const ContentType: string): string;
var
  Start, Finish: Int;
begin
  Result := '';
  Start := Pos('boundary=', LowerCase(ContentType));
  if Start < 0 then
    Exit;
  Start := Start + 9;
  if (Start < Length(ContentType)) and (ContentType[Start] = 34) then
  begin
    Inc(Start);
    Finish := Start;
    while (Finish < Length(ContentType)) and (ContentType[Finish] <> 34) do
      Inc(Finish);
    Result := Copy(ContentType, Start, Finish - Start);
  end
  else
  begin
    Finish := Start;
    while (Finish < Length(ContentType)) and (ContentType[Finish] <> 59) do
      Inc(Finish);
    Result := Trim(Copy(ContentType, Start, Finish - Start));
  end;
end;

function PspMultipartIsComplete(const ContentType, Body: string): Boolean;
var
  Boundary: string;
begin
  Boundary := PspMultipartBoundary(ContentType);
  Result := (Boundary <> '') and StartsStr('--' + Boundary, Body) and (FindFrom(Body, '--' + Boundary + '--', 0) >= 0);
end;

procedure PspParseMultipart(const ContentType, Body: string; Fields: TPspPairs; Files: TList<TPspUpload>);
var
  Boundary, Separator: string;
  Part: TMimePart;
  Upload: TPspUpload;
  Finish, Position, Next, Index: Int;
begin
  if not PspMultipartIsComplete(ContentType, Body) then
    Exit;
  Boundary := PspMultipartBoundary(ContentType);
  Separator := '--' + Boundary + #13#10;
  Finish := FindFrom(Body, '--' + Boundary + '--', 0);
  Position := Length(Separator);
  Index := 0;
  while Position < Finish do
  begin
    Next := FindFrom(Body, Separator, Position);
    if (Next < 0) or (Next > Finish - Length(Separator)) then
      Next := Finish;
    Part := ReadPart(Copy(Body, Position, Next - Position));
    Position := Next + Length(Separator);
    if Part.Name = '' then
      Part.Name := 'DummyFileItem' + IntToStr(Index);
    Inc(Index);
    if Part.FileName = '' then
      Fields.Add(Part.Name, Part.Data)
    else
    begin
      { un file: fra i campi resta il nome dato dal cliente; il file c'è anche se è vuoto }
      Fields.Add(Part.Name, Part.FileName);
      Upload := TPspUpload.Create();
      Upload.FieldName := Part.Name;
      Upload.FileName := Part.FileName;
      Upload.ContentType := Part.ContentType;
      Upload.Data := Part.Data;
      Files.Add(Upload);
    end;
  end;
end;

end.
