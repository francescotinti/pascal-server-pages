{ La cache condizionale di HTTP (RFC 9110, capitolo 13): i validatori di un file (ETag,
  Last-Modified) e il confronto con ciò che il cliente dice di avere già (If-None-Match,
  If-Modified-Since). Senza dipendenze dal motore: chi serve un file chiede qui se basta un 304. }
unit pspcache;

interface

uses
  SysUtils, StrUtils;

const
  { Un file chiesto con la sua versione nell'indirizzo (Server.Asset) non cambia più a quell'indirizzo:
    si tiene un anno, senza richiederlo. }
  PspVersionedCacheControl = 'max-age=31536000, immutable';

{ Una data come la vuole HTTP: «Sun, 06 Nov 1994 08:49:37 GMT». Prima del 1970 dà il 1970. }
function PspHttpDate(UnixSeconds: Int64): string;
{ Legge una data scritta in quel modo (il solo che un cliente di oggi manda). Falso per ogni altra
  forma e per una data che non esiste: chi chiama fa come se l'intestazione non ci fosse. }
function PspParseHttpDate(const Text: string; out UnixSeconds: Int64): Boolean;
{ Il validatore di un file, dalla dimensione e dal momento dell'ultima modifica: cambia quando
  cambia il file, resta uguale fra due programmi che servono la stessa cartella. }
function PspFileETag(Size, ModifiedMillis: Int64): string;
{ Lo stesso senza virgolette: la versione di un file, per l'indirizzo che Server.Asset gli dà
  (stile.css?v=VERSIONE). }
function PspFileVersion(Size, ModifiedMillis: Int64): string;
{ Vero se ETag è fra quelli di If-None-Match («*» li vale tutti; il prefisso W/ non conta). }
function PspETagListed(const IfNoneMatch, ETag: string): Boolean;
{ Vero se chi chiede accetta una risposta compressa con gzip (Accept-Encoding: gzip, non «gzip;q=0»).
  L'asterisco non basta: si comprime solo per chi lo dice per nome. }
function PspAcceptsGzip(const AcceptEncoding: string): Boolean;
{ Vero se un contenuto di quel tipo si accorcia comprimendolo: testi, JSON, XML, script, SVG. Le
  immagini, i video e i PDF sono già compressi. }
function PspCompressibleType(const ContentType: string): Boolean;
{ Vero se il cliente ha già la copia giusta, e la risposta può essere un 304 senza corpo. Solo
  per GET e HEAD; If-None-Match, quando c'è, decide da solo (If-Modified-Since non si guarda). }
function PspNotModified(const Method, IfNoneMatch, IfModifiedSince, ETag: string; ModifiedMillis: Int64): Boolean;

implementation

const
  DayNames = 'SunMonTueWedThuFriSat';
  MonthNames = 'JanFebMarAprMayJunJulAugSepOctNovDec';
  SecondsInDay = 86400;

function TwoDigits(Value: Int64): string;
begin
  Result := IntToStr(Value);
  if Length(Result) < 2 then
    Result := '0' + Result;
end;

{ I giorni dal primo gennaio 1970 di una data del calendario gregoriano. }
function DaysOfDate(Year, Month, Day: Int64): Int64;
var
  Era, YearOfEra, DayOfYear, DayOfEra, ShiftedMonth: Int64;
begin
  if Month <= 2 then
    Year := Year - 1;
  Era := Year div 400;
  YearOfEra := Year - Era * 400;
  if Month > 2 then
    ShiftedMonth := Month - 3
  else
    ShiftedMonth := Month + 9;
  DayOfYear := (153 * ShiftedMonth + 2) div 5 + Day - 1;
  DayOfEra := YearOfEra * 365 + YearOfEra div 4 - YearOfEra div 100 + DayOfYear;
  Result := Era * 146097 + DayOfEra - 719468;
end;

function PspHttpDate(UnixSeconds: Int64): string;
var
  Days, Rest, Era, DayOfEra, YearOfEra, Year, DayOfYear, ShiftedMonth, Month, Day, WeekDay: Int64;
begin
  if UnixSeconds < 0 then
    UnixSeconds := 0;
  Days := UnixSeconds div SecondsInDay;
  Rest := UnixSeconds - Days * SecondsInDay;
  { il primo gennaio 1970 era un giovedì }
  WeekDay := (Days + 4) mod 7;
  Days := Days + 719468;
  Era := Days div 146097;
  DayOfEra := Days - Era * 146097;
  YearOfEra := (DayOfEra - DayOfEra div 1460 + DayOfEra div 36524 - DayOfEra div 146096) div 365;
  Year := YearOfEra + Era * 400;
  DayOfYear := DayOfEra - (365 * YearOfEra + YearOfEra div 4 - YearOfEra div 100);
  ShiftedMonth := (5 * DayOfYear + 2) div 153;
  Day := DayOfYear - (153 * ShiftedMonth + 2) div 5 + 1;
  if ShiftedMonth < 10 then
    Month := ShiftedMonth + 3
  else
    Month := ShiftedMonth - 9;
  if Month <= 2 then
    Year := Year + 1;
  Result := Copy(DayNames, Int(WeekDay) * 3, 3) + ', ' + TwoDigits(Day) + ' ' + Copy(MonthNames, Int(Month - 1) * 3, 3)
    + ' ' + IntToStr(Year) + ' ' + TwoDigits(Rest div 3600) + ':' + TwoDigits((Rest mod 3600) div 60) + ':'
    + TwoDigits(Rest mod 60) + ' GMT';
end;

{ Il numero scritto con sole cifre in Count byte da Start; -1 se c'è altro. }
function DigitsAt(const Text: string; Start, Count: Int): Int64;
var
  Position, Code: Int;
begin
  Result := 0;
  for Position := Start to Start + Count - 1 do
  begin
    Code := Text[Position];
    if (Code < 48) or (Code > 57) then
      Exit(-1);
    Result := Result * 10 + (Code - 48);
  end;
end;

function DaysInMonth(Year, Month: Int64): Int64;
begin
  case Month of
    4, 6, 9, 11: Result := 30;
    2:
      if ((Year mod 4 = 0) and (Year mod 100 <> 0)) or (Year mod 400 = 0) then
        Result := 29
      else
        Result := 28;
  else
    Result := 31;
  end;
end;

function PspParseHttpDate(const Text: string; out UnixSeconds: Int64): Boolean;
var
  Day, Month, Year, Hours, Minutes, Seconds: Int64;
  MonthIndex: Int;
begin
  UnixSeconds := 0;
  Result := False;
  { «Sun, 06 Nov 1994 08:49:37 GMT»: ventinove byte, ognuno al suo posto }
  if Length(Text) <> 29 then
    Exit;
  if (Text[3] <> 44) or (Text[4] <> 32) or (Text[7] <> 32) or (Text[11] <> 32) or (Text[16] <> 32)
    or (Text[19] <> 58) or (Text[22] <> 58) or (Copy(Text, 25, 4) <> ' GMT') then
    Exit;
  Day := DigitsAt(Text, 5, 2);
  Year := DigitsAt(Text, 12, 4);
  Hours := DigitsAt(Text, 17, 2);
  Minutes := DigitsAt(Text, 20, 2);
  Seconds := DigitsAt(Text, 23, 2);
  Month := 0;
  for MonthIndex := 0 to 11 do
    if Copy(MonthNames, MonthIndex * 3, 3) = Copy(Text, 8, 3) then
      Month := MonthIndex + 1;
  if (Month = 0) or (Year < 1970) or (Day < 1) or (Day > DaysInMonth(Year, Month)) then
    Exit;
  { 60 secondi: il secondo intercalare, che qui vale come il successivo }
  if (Hours < 0) or (Hours > 23) or (Minutes < 0) or (Minutes > 59) or (Seconds < 0) or (Seconds > 60) then
    Exit;
  UnixSeconds := DaysOfDate(Year, Month, Day) * SecondsInDay + Hours * 3600 + Minutes * 60 + Seconds;
  Result := True;
end;

function LowerHex(Value: Int64): string;
const
  HexDigits = '0123456789abcdef';
begin
  if Value <= 0 then
    Exit('0');
  Result := '';
  while Value > 0 do
  begin
    Result := Copy(HexDigits, Int(Value mod 16), 1) + Result;
    Value := Value div 16;
  end;
end;

function PspFileVersion(Size, ModifiedMillis: Int64): string;
begin
  Result := LowerHex(Size) + '-' + LowerHex(ModifiedMillis);
end;

function PspFileETag(Size, ModifiedMillis: Int64): string;
begin
  Result := '"' + PspFileVersion(Size, ModifiedMillis) + '"';
end;

function WithoutWeakMark(const Tag: string): string;
begin
  if StartsStr('W/', Tag) then
    Result := Copy(Tag, 2, Length(Tag))
  else
    Result := Tag;
end;

function PspETagListed(const IfNoneMatch, ETag: string): Boolean;
var
  Wanted, Rest, Candidate: string;
  Comma: Int;
begin
  Result := False;
  Rest := Trim(IfNoneMatch);
  if Rest = '' then
    Exit;
  if Rest = '*' then
    Exit(True);
  Wanted := WithoutWeakMark(ETag);
  while Rest <> '' do
  begin
    Comma := Pos(',', Rest);
    if Comma < 0 then
    begin
      Candidate := Rest;
      Rest := '';
    end
    else
    begin
      Candidate := Copy(Rest, 0, Comma);
      Rest := Copy(Rest, Comma + 1, Length(Rest));
    end;
    if WithoutWeakMark(Trim(Candidate)) = Wanted then
      Exit(True);
  end;
end;

function PspAcceptsGzip(const AcceptEncoding: string): Boolean;
var
  Rest, Item, Name, Weight: string;
  Comma, Semicolon: Int;
begin
  Result := False;
  Rest := LowerCase(AcceptEncoding);
  while Rest <> '' do
  begin
    Comma := Pos(',', Rest);
    if Comma < 0 then
    begin
      Item := Rest;
      Rest := '';
    end
    else
    begin
      Item := Copy(Rest, 0, Comma);
      Rest := Copy(Rest, Comma + 1, Length(Rest));
    end;
    Weight := '';
    Semicolon := Pos(';', Item);
    if Semicolon < 0 then
      Name := Trim(Item)
    else
    begin
      Name := Trim(Copy(Item, 0, Semicolon));
      Weight := ReplaceAll(Trim(Copy(Item, Semicolon + 1, Length(Item))), ' ', '');
    end;
    if (Name = 'gzip') or (Name = 'x-gzip') then
      { q=0, q=0.0, q=0.000: rifiutato per nome }
      Exit(not ((Weight = 'q=0') or (Weight = 'q=0.') or (Weight = 'q=0.0') or (Weight = 'q=0.00') or (Weight = 'q=0.000')));
  end;
end;

function PspCompressibleType(const ContentType: string): Boolean;
var
  Kind: string;
  Semicolon: Int;
begin
  Kind := LowerCase(ContentType);
  Semicolon := Pos(';', Kind);
  if Semicolon >= 0 then
    Kind := Copy(Kind, 0, Semicolon);
  Kind := Trim(Kind);
  Result := StartsStr('text/', Kind) or (Kind = 'application/json') or (Kind = 'application/javascript')
    or (Kind = 'application/xml') or (Kind = 'image/svg+xml') or EndsStr('+json', Kind) or EndsStr('+xml', Kind);
end;

function PspNotModified(const Method, IfNoneMatch, IfModifiedSince, ETag: string; ModifiedMillis: Int64): Boolean;
var
  Since: Int64;
begin
  Result := False;
  if (Method <> 'GET') and (Method <> 'HEAD') then
    Exit;
  if Trim(IfNoneMatch) <> '' then
    Exit(PspETagListed(IfNoneMatch, ETag));
  if PspParseHttpDate(Trim(IfModifiedSince), Since) then
    Result := (ModifiedMillis div 1000) <= Since;
end;

end.
