{ Date e ore per le pagine. Come nella versione per Free Pascal una data è un numero reale: i
  giorni dal 30 dicembre 1899, con l'ora nella parte dopo la virgola.

  PspFormatDateTime capisce: d dd ddd dddd, m mm mmm mmmm, yy yyyy, h hh, n nn, s ss, z zzz,
  am/pm e a/p, «/» e «:» come separatori, testo fra virgolette o apici. I nomi di giorni e mesi
  sono in inglese, come dà Free Pascal senza impostazioni locali. Dopo un'ora, «m» e «mm» sono
  i minuti. Gli altri codici (c, t, tt, ddddd) non ci sono: danno un errore. }
unit pspformat;

interface

uses
  SysUtils, StrUtils, DateUtils;

{ Adesso, nell'ora locale del server. }
function PspNow: Float64;
{ Adesso, nell'ora universale. }
function PspNowUtc: Float64;
{ Oggi a mezzanotte. }
function PspToday: Float64;
function PspFormatDateTime(const Format: string; Moment: Float64): string;
{ Dal giorno (parte intera di una data) ad anno, mese, giorno e giorno della settimana (1 = domenica). }
procedure PspDecodeDay(Day: Int64; out Year, Month, DayOfMonth, WeekDay: Int);
{ Il contrario di FormatDateTime, come ScanDateTime di Free Pascal senza impostazioni locali:
  y, m, d, h, n, s, z (dopo un'ora «m» sono i minuti), nomi di giorni e mesi in inglese, «/» vuole
  il separatore delle date («-») e «:» quello delle ore, testo fra virgolette alla lettera, «?»
  un carattere qualsiasi. Ciò che segue la fine del formato si ignora. Solleva un'eccezione se
  il testo non corrisponde o la data non esiste. }
function PspParseDateTime(const Format, Text: string): Float64;
function PspIsDate(const Format, Text: string): Boolean;

implementation

const
  { giorni fra il 30 dicembre 1899 e il primo gennaio 1970 }
  UnixEpochDay = 25569;
  MillisPerDay = 86400000;
  ShortDays = 'SunMonTueWedThuFriSat';
  LongDays = 'Sunday Monday Tuesday Wednesday Thursday Friday Saturday';
  LongMonths = 'January February March April May June July August September October November December';

function WholeToFloat(Number: Int64): Float64;
begin
  Result := Number;
end;

function PspNow: Float64;
var
  LocalMillis: Int64;
begin
  LocalMillis := InstantNow().ToUnixMillis() + Int64(_TimeLocalOffsetSecs()) * 1000;
  Result := WholeToFloat(LocalMillis) / WholeToFloat(MillisPerDay) + WholeToFloat(UnixEpochDay);
end;

function PspNowUtc: Float64;
begin
  Result := WholeToFloat(InstantNow().ToUnixMillis()) / WholeToFloat(MillisPerDay) + WholeToFloat(UnixEpochDay);
end;

function FloorDay(Moment: Float64): Int64;
begin
  Result := Trunc(Moment);
  if WholeToFloat(Result) > Moment then
    Dec(Result);
end;

function PspToday: Float64;
begin
  Result := WholeToFloat(FloorDay(PspNow()));
end;

{ Il calendario gregoriano a ritroso da un numero di giorni (algoritmo «civil from days»). }
procedure PspDecodeDay(Day: Int64; out Year, Month, DayOfMonth, WeekDay: Int);
var
  Shifted, Era, DayOfEra, YearOfEra, DayOfYear, MonthIndex: Int64;
begin
  Shifted := Day - UnixEpochDay + 719468;
  if Shifted >= 0 then
    Era := Shifted div 146097
  else
    Era := (Shifted - 146096) div 146097;
  DayOfEra := Shifted - Era * 146097;
  YearOfEra := (DayOfEra - DayOfEra div 1460 + DayOfEra div 36524 - DayOfEra div 146096) div 365;
  DayOfYear := DayOfEra - (365 * YearOfEra + YearOfEra div 4 - YearOfEra div 100);
  MonthIndex := (5 * DayOfYear + 2) div 153;
  DayOfMonth := Int(DayOfYear - (153 * MonthIndex + 2) div 5 + 1);
  if MonthIndex < 10 then
    Month := Int(MonthIndex + 3)
  else
    Month := Int(MonthIndex - 9);
  Year := Int(YearOfEra + Era * 400);
  if Month <= 2 then
    Inc(Year);
  { il 30 dicembre 1899 era un sabato }
  WeekDay := Int(((Day mod 7) + 7 + 6) mod 7) + 1;
end;

{ ---------- ParseDateTime: scandatetime di dateutil.inc, con gli stessi passi ---------- }

type
  TDateScanner = class
  public
    Pattern, Text: string;
    PatternPos, TextPos: Int;
    Year, Month, Day: Int;
    { che cosa chiede il formato: anno (y), mese (m che non sono minuti), giorno (d) }
    YearAsked, MonthAsked, DayAsked: Boolean;
    Clock: Float64;
    procedure Fail;
    function PatternRun: Int;
    function FixedInt(MaxDigits: Int): Int;
    procedure MatchByte(Code: Int);
    function MatchName(const Names: string; Size: Int; RunLength: Int): Int;
    procedure Scan;
  end;

const
  ShortMonths = 'Jan Feb Mar Apr May Jun Jul Aug Sep Oct Nov Dec';
  ShortDayWords = 'Sun Mon Tue Wed Thu Fri Sat';

function UpperCode(Code: Int): Int;
begin
  Result := Code;
  if (Code >= 97) and (Code <= 122) then
    Result := Code - 32;
end;

procedure TDateScanner.Fail;
begin
  raise Exception.Create('ParseDateTime: «' + Text + '» non corrisponde al formato «' + Pattern + '»');
end;

{ Quanti caratteri uguali di fila ha il formato da qui. }
function TDateScanner.PatternRun: Int;
var
  Position: Int;
begin
  Position := PatternPos;
  while (Position < Length(Pattern)) and (Pattern[Position] = Pattern[PatternPos]) do
    Inc(Position);
  Result := Position - PatternPos;
end;

{ Salta i caratteri uguali del formato e legge dal testo fino a MaxDigits cifre: almeno una. }
function TDateScanner.FixedInt(MaxDigits: Int): Int;
var
  Code, Before: Int;
begin
  Result := 0;
  Before := TextPos;
  Code := Pattern[PatternPos];
  while (PatternPos < Length(Pattern)) and (Pattern[PatternPos] = Code) do
    Inc(PatternPos);
  while (MaxDigits > 0) and (TextPos < Length(Text)) and (Text[TextPos] >= 48) and (Text[TextPos] <= 57) do
  begin
    Result := Result * 10 + Text[TextPos] - 48;
    Inc(TextPos);
    Dec(MaxDigits);
  end;
  if TextPos = Before then
    Fail();
end;

procedure TDateScanner.MatchByte(Code: Int);
begin
  if (TextPos >= Length(Text)) or (Text[TextPos] <> Code) then
    Fail();
  Inc(PatternPos);
  Inc(TextPos);
end;

{ Il nome (di Size lettere, o intero se Size = 0) che comincia qui nel testo: il suo numero da 1. }
function TDateScanner.MatchName(const Names: string; Size: Int; RunLength: Int): Int;
var
  Words: TList<String>;
  Index: Int;
  Name: string;
begin
  Words := SplitChar(Names, 32);
  for Index := 0 to Words.Count - 1 do
  begin
    Name := Words[Index];
    if Size > 0 then
      Name := Copy(Name, 0, Size);
    if LowerCase(Copy(Text, TextPos, Length(Name))) = LowerCase(Name) then
    begin
      TextPos := TextPos + Length(Name);
      PatternPos := PatternPos + RunLength;
      Exit(Index + 1);
    end;
  end;
  Fail();
  Result := 0;
end;

procedure TDateScanner.Scan;
var
  Code, Upper, LastToken, ActiveQuote, RunLength, ThisYear, Unused, Pivot: Int;
  Rest: string;
begin
  LastToken := 32;
  ActiveQuote := 0;
  while (TextPos < Length(Text)) and (PatternPos < Length(Pattern)) do
  begin
    Code := Pattern[PatternPos];
    Upper := UpperCode(Code);
    if ActiveQuote <> 0 then
    begin
      if ActiveQuote = Upper then
      begin
        ActiveQuote := 0;
        Inc(PatternPos);
      end
      else
        MatchByte(Code);
      Continue;
    end;
    if (Upper = 77) and (LastToken = 72) then
    begin
      { «m» dopo un'ora: minuti }
      if PatternRun() > 2 then
        Fail();
      Clock := Clock + WholeToFloat(FixedInt(2)) / 1440.0;
    end
    else if Upper = 72 then
      Clock := Clock + WholeToFloat(FixedInt(2)) / 24.0
    else if Upper = 78 then
      Clock := Clock + WholeToFloat(FixedInt(2)) / 1440.0
    else if Upper = 83 then
      Clock := Clock + WholeToFloat(FixedInt(2)) / 86400.0
    else if Upper = 90 then
      Clock := Clock + WholeToFloat(FixedInt(3)) / 86400000.0
    else if Upper = 68 then
    begin
      DayAsked := True;
      RunLength := PatternRun();
      if RunLength <= 2 then
        Day := FixedInt(2)
      else if RunLength = 3 then
        Day := MatchName(ShortDayWords, 0, RunLength)
      else if RunLength = 4 then
        Day := MatchName(LongDays, 0, RunLength)
      else
        raise Exception.Create('ParseDateTime: «ddddd» non c''è in questa versione');
    end
    else if Upper = 89 then
    begin
      YearAsked := True;
      RunLength := PatternRun();
      if RunLength <= 2 then
      begin
        { due cifre: il secolo è quello della finestra di cinquant'anni attorno a oggi }
        Year := FixedInt(2);
        PspDecodeDay(FloorDay(PspNow()), ThisYear, Unused, Unused, Unused);
        Pivot := ThisYear - 50;
        Year := Year + (Pivot div 100) * 100;
        if Year < Pivot then
          Year := Year + 100;
      end
      else
        Year := FixedInt(RunLength);
    end
    else if Upper = 77 then
    begin
      MonthAsked := True;
      RunLength := PatternRun();
      if RunLength <= 2 then
        Month := FixedInt(2)
      else if RunLength = 3 then
        Month := MatchName(ShortMonths, 0, RunLength)
      else if RunLength = 4 then
        Month := MatchName(LongMonths, 0, RunLength)
      else
        Fail();
    end
    else if (Upper = 84) or (Upper = 67) then
      raise Exception.Create('ParseDateTime: «t» e «c» non ci sono in questa versione')
    else if Upper = 65 then
    begin
      Rest := LowerCase(Copy(Pattern, PatternPos, 5));
      if (Rest = 'am/pm') or (Copy(Rest, 0, 3) = 'a/p') or (Copy(Rest, 0, 4) = 'ampm') then
        raise Exception.Create('ParseDateTime: «am/pm» non c''è in questa versione');
      MatchByte(Code);
    end
    else if Upper = 47 then
      MatchByte(45)
    else if Upper = 58 then
    begin
      MatchByte(58);
      Upper := LastToken;
    end
    else if (Upper = 39) or (Upper = 34) then
    begin
      ActiveQuote := Upper;
      Inc(PatternPos);
    end
    else if Upper = 63 then
    begin
      Inc(PatternPos);
      Inc(TextPos);
    end
    else if Upper = 9 then
    begin
      while (TextPos < Length(Text)) and ((Text[TextPos] = 32) or (Text[TextPos] = 13) or (Text[TextPos] = 10)) do
        Inc(TextPos);
      Inc(PatternPos);
    end
    else
      MatchByte(Code);
    LastToken := Upper;
  end;
  { il formato dev'essere stato letto tutto, salvo uno spazio da saltare o una virgoletta in coda }
  if (PatternPos < Length(Pattern)) and (Pattern[Length(Pattern) - 1] <> 9) and (Pattern[Length(Pattern) - 1] <> 34) then
    Fail();
end;

function DaysOfMonth(Year, Month: Int): Int;
begin
  if Month = 2 then
  begin
    if ((Year mod 4 = 0) and (Year mod 100 <> 0)) or (Year mod 400 = 0) then
      Result := 29
    else
      Result := 28;
  end
  else if (Month = 4) or (Month = 6) or (Month = 9) or (Month = 11) then
    Result := 30
  else
    Result := 31;
end;

{ I giorni dal 30 dicembre 1899 («days from civil»). }
function EncodeDay(Year, Month, Day: Int): Int64;
var
  Shifted, Era, YearOfEra, DayOfYear, DayOfEra: Int64;
begin
  Shifted := Year;
  if Month <= 2 then
    Shifted := Shifted - 1;
  if Shifted >= 0 then
    Era := Shifted div 400
  else
    Era := (Shifted - 399) div 400;
  YearOfEra := Shifted - Era * 400;
  if Month > 2 then
    DayOfYear := (153 * (Month - 3) + 2) div 5 + Day - 1
  else
    DayOfYear := (153 * (Month + 9) + 2) div 5 + Day - 1;
  DayOfEra := YearOfEra * 365 + YearOfEra div 4 - YearOfEra div 100 + DayOfYear;
  Result := Era * 146097 + DayOfEra - 719468 + UnixEpochDay;
end;

function PspParseDateTime(const Format, Text: string): Float64;
var
  Scanner: TDateScanner;
begin
  Scanner := TDateScanner.Create();
  Scanner.Pattern := Format;
  Scanner.Text := Text;
  Scanner.PatternPos := 0;
  Scanner.TextPos := 0;
  Scanner.Year := 0;
  Scanner.Month := 0;
  Scanner.Day := 0;
  Scanner.YearAsked := False;
  Scanner.MonthAsked := False;
  Scanner.DayAsked := False;
  Scanner.Clock := 0.0;
  Scanner.Scan();
  Result := Scanner.Clock;
  { ScanDateTime di Free Pascal qui restituirebbe la sola ora (il 30 dicembre 1899) senza errore:
    «2026-00-10» passava per una data. Nei due server, quando il formato chiede anno, mese e
    giorno, è un errore. Un formato parziale («yyyy-mm») resta com'era: la data non si conta. }
  if Scanner.YearAsked and Scanner.MonthAsked and Scanner.DayAsked
    and ((Scanner.Year <= 0) or (Scanner.Month <= 0) or (Scanner.Day <= 0)) then
    raise Exception.Create('ParseDateTime: anno, mese o giorno a zero: ' + Text);
  if (Scanner.Year > 0) and (Scanner.Month > 0) and (Scanner.Day > 0) then
  begin
    if (Scanner.Year > 9999) or (Scanner.Month > 12) or (Scanner.Day > DaysOfMonth(Scanner.Year, Scanner.Month)) then
      raise Exception.Create('ParseDateTime: «' + Text + '» non è una data che esiste');
    Result := Result + WholeToFloat(EncodeDay(Scanner.Year, Scanner.Month, Scanner.Day));
  end;
end;

function PspIsDate(const Format, Text: string): Boolean;
begin
  Result := False;
  if (Text = '') or (Length(Text) > 40) then
    Exit;
  try
    PspParseDateTime(Format, Text);
    Result := True;
  except
    on E: Exception do
      Result := False;
  end;
end;

function Padded(Number, Width: Int): string;
begin
  Result := IntToStr(Number);
  while Length(Result) < Width do
    Result := '0' + Result;
end;

{ La parola numero Index (da 1) di un elenco separato da spazi. }
function WordAt(const Words: string; Index: Int): string;
var
  Parts: TList<String>;
begin
  Parts := SplitChar(Words, 32);
  Result := Parts[Index - 1];
end;

function PspFormatDateTime(const Format: string; Moment: Float64): string;
var
  Builder: TStringBuilder;
  Lower: string;
  Day, Millis: Int64;
  Year, Month, DayOfMonth, WeekDay, Hour, Minute, Second, Milli, ShownHour: Int;
  Position, Count, Code, Closing: Int;
  TwelveHours, AfterHour: Boolean;
begin
  Day := FloorDay(Moment);
  Millis := Round((Moment - WholeToFloat(Day)) * WholeToFloat(MillisPerDay));
  if Millis >= MillisPerDay then
  begin
    Inc(Day);
    Millis := 0;
  end;
  PspDecodeDay(Day, Year, Month, DayOfMonth, WeekDay);
  Hour := Int(Millis div 3600000);
  Minute := Int((Millis div 60000) mod 60);
  Second := Int((Millis div 1000) mod 60);
  Milli := Int(Millis mod 1000);
  Lower := LowerCase(Format);
  TwelveHours := (Pos('am/pm', Lower) >= 0) or (Pos('a/p', Lower) >= 0);
  ShownHour := Hour;
  if TwelveHours then
  begin
    ShownHour := Hour mod 12;
    if ShownHour = 0 then
      ShownHour := 12;
  end;
  Builder := TStringBuilder.Create();
  AfterHour := False;
  Position := 0;
  while Position < Length(Lower) do
  begin
    Code := Lower[Position];
    if (Code = 34) or (Code = 39) then
    begin
      Closing := Position + 1;
      while (Closing < Length(Lower)) and (Lower[Closing] <> Code) do
        Inc(Closing);
      Builder.Append(Copy(Format, Position + 1, Closing - Position - 1));
      Position := Closing + 1;
      Continue;
    end;
    if Copy(Lower, Position, 5) = 'am/pm' then
    begin
      { maiuscole e minuscole come sono scritte nel formato }
      if Hour < 12 then
        Builder.Append(Copy(Format, Position, 2))
      else
        Builder.Append(Copy(Format, Position + 3, 2));
      Position := Position + 5;
      Continue;
    end;
    if Copy(Lower, Position, 3) = 'a/p' then
    begin
      if Hour < 12 then
        Builder.Append(Copy(Format, Position, 1))
      else
        Builder.Append(Copy(Format, Position + 2, 1));
      Position := Position + 3;
      Continue;
    end;
    Count := 1;
    while (Position + Count < Length(Lower)) and (Lower[Position + Count] = Code) do
      Inc(Count);
    case Code of
      100:
        begin
          if Count = 1 then
            Builder.Append(IntToStr(DayOfMonth))
          else if Count = 2 then
            Builder.Append(Padded(DayOfMonth, 2))
          else if Count = 3 then
            Builder.Append(Copy(ShortDays, (WeekDay - 1) * 3, 3))
          else if Count = 4 then
            Builder.Append(WordAt(LongDays, WeekDay))
          else
            raise Exception.Create('FormatDateTime: «' + Copy(Format, Position, Count) + '» non c''è in questa versione');
          AfterHour := False;
        end;
      109:
        if AfterHour and (Count <= 2) then
        begin
          if Count = 1 then
            Builder.Append(IntToStr(Minute))
          else
            Builder.Append(Padded(Minute, 2));
        end
        else if Count = 1 then
          Builder.Append(IntToStr(Month))
        else if Count = 2 then
          Builder.Append(Padded(Month, 2))
        else if Count = 3 then
          Builder.Append(Copy(WordAt(LongMonths, Month), 0, 3))
        else
          Builder.Append(WordAt(LongMonths, Month));
      121:
        begin
          if Count <= 2 then
            Builder.Append(Padded(Year mod 100, 2))
          else
            Builder.Append(Padded(Year, 4));
          AfterHour := False;
        end;
      104:
        begin
          if Count = 1 then
            Builder.Append(IntToStr(ShownHour))
          else
            Builder.Append(Padded(ShownHour, 2));
          AfterHour := True;
        end;
      110:
        if Count = 1 then
          Builder.Append(IntToStr(Minute))
        else
          Builder.Append(Padded(Minute, 2));
      115:
        if Count = 1 then
          Builder.Append(IntToStr(Second))
        else
          Builder.Append(Padded(Second, 2));
      122:
        if Count = 1 then
          Builder.Append(IntToStr(Milli))
        else
          Builder.Append(Padded(Milli, 3));
      47: Builder.Append(DupeString('-', Count));
      99, 116:
        raise Exception.Create('FormatDateTime: «' + Copy(Format, Position, Count) + '» non c''è in questa versione');
    else
      Builder.Append(Copy(Format, Position, Count));
    end;
    Position := Position + Count;
  end;
  Result := Builder.ToString();
end;

end.
