{ I moduli inviati come multipart/form-data (quelli che caricano file), letti dal corpo della
  richiesta già in memoria.

  È lo stesso procedimento di fcl-web (httpdefs.pp: FormSplit, THTTPMimeItem.Process,
  CreateUploadFiles), comprese tre scelte sue che le pagine vedono:
    - le parti si consegnano dall'ultima alla prima: il file 1 è l'ultimo inviato, e di un campo
      ripetuto Request.Form dà l'ultimo valore;
    - un file di zero byte non è un file caricato (resta il suo nome fra i campi);
    - se manca la riga di chiusura (--confine--) non si legge nulla.
  L'ordine sta in PspParseMultipart, in un punto solo. }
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
{ Aggiunge a Fields i campi (per un file: il nome dato dal cliente) e a Files i file. }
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
      { in una variabile: «case LowerCase(...) of» non rilascia il testo (Blaise 0.16.2) }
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

procedure PspParseMultipart(const ContentType, Body: string; Fields: TPspPairs; Files: TList<TPspUpload>);
var
  Boundary, Separator: string;
  Parts: TList<TMimePart>;
  Part: TMimePart;
  Upload: TPspUpload;
  Equal, Finish, Position, Next, Index: Int;
begin
  { il confine è ciò che segue il primo «=» dell'intestazione, senza le virgolette se ci sono }
  Equal := Pos('=', ContentType);
  Boundary := Copy(ContentType, Equal + 1, Length(ContentType) - Equal - 1);
  if (Boundary <> '') and (Boundary[0] = 34) then
    Boundary := Copy(Boundary, 1, Length(Boundary) - 2);
  Separator := '--' + Boundary + #13#10;
  { senza la riga di chiusura non c'è nulla da leggere }
  Finish := FindFrom(Body, '--' + Boundary + '--', 0);
  if Finish < 0 then
    Exit;
  Parts := TList<TMimePart>.Create();
  { il primo confine si salta contandone i byte, senza guardarlo }
  Position := Length(Separator);
  while Position < Finish do
  begin
    Next := FindFrom(Body, Separator, Position);
    if (Next < 0) or (Next > Finish - Length(Separator)) then
      Next := Finish;
    Parts.Add(ReadPart(Copy(Body, Position, Next - Position)));
    Position := Next + Length(Separator);
  end;
  { dall'ultima parte alla prima: l'ordine di fcl-web }
  for Index := Parts.Count - 1 downto 0 do
  begin
    Part := Parts[Index];
    if Part.Name = '' then
      Part.Name := 'DummyFileItem' + IntToStr(Index);
    if Part.FileName = '' then
      Fields.Add(Part.Name, Part.Data)
    else
    begin
      Fields.Add(Part.Name, Part.FileName);
      if (Part.Data <> '') and (Part.Data <> #13#10) then
      begin
        Upload := TPspUpload.Create();
        Upload.FieldName := Part.Name;
        Upload.FileName := Part.FileName;
        Upload.ContentType := Part.ContentType;
        Upload.Data := Part.Data;
        Files.Add(Upload);
      end;
    end;
  end;
end;

end.
