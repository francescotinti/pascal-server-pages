unit pspmultipart;

{ I moduli inviati come multipart/form-data (quelli che caricano file), riletti dal corpo della
  richiesta per sapere ciò che fcl-web non dice o dice male.

  fcl-web (httpdefs.pp: FormSplit, CreateUploadFiles) consegna le parti dall'ultima alla prima,
  scarta i file vuoti e quelli di due soli byte (un a capo), prende come confine tutto ciò che segue
  il primo «=» di Content-Type e, se manca la riga di chiusura, non legge nulla senza dirlo. Qui
  le parti si elencano nell'ordine d'invio; una parte con un nome di file è un file anche se è
  vuota; il corpo deve cominciare col confine dichiarato (boundary=...) e avere la riga di chiusura
  (--confine--), altrimenti non è completo e il server risponde 400.
  Le intestazioni di una parte si leggono come le legge fcl-web (THTTPMimeItem.Process), così i
  nomi sono gli stessi dei suoi file temporanei. La versione per Blaise ha la stessa unità. }

{$mode objfpc}{$H+}

interface

uses
  SysUtils, StrUtils;

type
  { Una parte del corpo: il contenuto sta in Body da DataStart (da 1) per DataLength byte. }
  TPspPart = record
    Name, FileName, ContentType: string;
    DataStart, DataLength: Integer;
  end;
  TPspParts = array of TPspPart;

{ Vero se l'intestazione Content-Type dice multipart/form-data. }
function PspIsMultipart(const ContentType: string): Boolean;
{ Il confine dichiarato: il valore di boundary=, senza virgolette; '' se manca. }
function PspMultipartBoundary(const ContentType: string): string;
{ Vero se il corpo comincia col confine e ha la riga di chiusura. }
function PspMultipartIsComplete(const ContentType, Body: string): Boolean;
{ Le parti nell'ordine d'invio; nessuna se il corpo non è completo. }
function PspMultipartParts(const ContentType, Body: string): TPspParts;

implementation

function PspIsMultipart(const ContentType: string): Boolean;
begin
  Result := Pos('MULTIPART/FORM-DATA', UpperCase(ContentType)) > 0;
end;

function PspMultipartBoundary(const ContentType: string): string;
var
  Start, Finish: Integer;
begin
  Result := '';
  Start := Pos('boundary=', LowerCase(ContentType));
  if Start = 0 then
    Exit;
  Start := Start + 9;
  if (Start <= Length(ContentType)) and (ContentType[Start] = '"') then
  begin
    Inc(Start);
    Finish := Start;
    while (Finish <= Length(ContentType)) and (ContentType[Finish] <> '"') do
      Inc(Finish);
    Result := Copy(ContentType, Start, Finish - Start);
  end
  else
  begin
    Finish := Start;
    while (Finish <= Length(ContentType)) and (ContentType[Finish] <> ';') do
      Inc(Finish);
    Result := Trim(Copy(ContentType, Start, Finish - Start));
  end;
end;

function PspMultipartIsComplete(const ContentType, Body: string): Boolean;
var
  Boundary: string;
begin
  Boundary := PspMultipartBoundary(ContentType);
  Result := (Boundary <> '') and (Copy(Body, 1, Length(Boundary) + 2) = '--' + Boundary) and
    (Pos('--' + Boundary + '--', Body) > 0);
end;

{ La prossima parola di una riga d'intestazione, tolta dalla riga: fino a «;», «:» o «=» fuori
  dalle virgolette; spazi e virgolette non ne fanno parte (dentro le virgolette gli spazi sì). }
function NextWord(var Line: string): string;
var
  Position: Integer;
  Quoted: Boolean;
  Letter: Char;
begin
  Result := '';
  Quoted := False;
  for Position := 1 to Length(Line) do
  begin
    Letter := Line[Position];
    if Letter = '"' then
      Quoted := not Quoted
    else
    begin
      if Quoted or not (Letter in [' ', '=', ';', ':']) then
        Result := Result + Letter;
      if not Quoted and (Letter in [';', ':', '=']) then
      begin
        Delete(Line, 1, Position);
        Exit;
      end;
    end;
  end;
  Line := '';
end;

{ Una parte che occupa Body da Start per Count byte: intestazioni fino alla riga vuota, poi il
  contenuto senza l'a capo che precede il confine. }
function ReadPart(const Body: string; Start, Count: Integer): TPspPart;
var
  Position, LineEnd, Finish: Integer;
  Line, Header, Value: string;
begin
  Result.Name := '';
  Result.FileName := '';
  Result.ContentType := '';
  Finish := Start + Count;
  Position := Start;
  repeat
    LineEnd := PosEx(#13#10, Body, Position);
    if (LineEnd = 0) or (LineEnd + 2 > Finish) then
      Break;
    Line := Copy(Body, Position, LineEnd - Position);
    Position := LineEnd + 2;
    if Line = '' then
      Break;
    Header := NextWord(Line);
    while Header <> '' do
    begin
      Value := NextWord(Line);
      case LowerCase(Header) of
        'name': Result.Name := Value;
        'filename': Result.FileName := Value;
        'content-type': Result.ContentType := Value;
      end;
      Header := NextWord(Line);
    end;
  until False;
  Result.DataStart := Position;
  Result.DataLength := Finish - Position - 2;
  if Result.DataLength < 0 then
    Result.DataLength := 0;
end;

function PspMultipartParts(const ContentType, Body: string): TPspParts;
var
  Boundary, Separator: string;
  Finish, Position, Next, Count: Integer;
begin
  Result := nil;
  if not PspMultipartIsComplete(ContentType, Body) then
    Exit;
  Boundary := PspMultipartBoundary(ContentType);
  Separator := '--' + Boundary + #13#10;
  Finish := Pos('--' + Boundary + '--', Body);
  Position := Length(Separator) + 1;
  Count := 0;
  while Position < Finish do
  begin
    Next := PosEx(Separator, Body, Position);
    if (Next = 0) or (Next > Finish - Length(Separator)) then
      Next := Finish;
    SetLength(Result, Count + 1);
    Result[Count] := ReadPart(Body, Position, Next - Position);
    if Result[Count].Name = '' then
      Result[Count].Name := 'DummyFileItem' + IntToStr(Count);
    Inc(Count);
    Position := Next + Length(Separator);
  end;
end;

end.
