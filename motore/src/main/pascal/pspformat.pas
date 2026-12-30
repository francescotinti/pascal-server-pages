{ Il formato delle date per chi legge (FormatDateTime) e l'ora del server per il programma. Qui un
  momento è un numero reale: i giorni dal 30 dicembre 1899, con l'ora nella parte dopo la virgola.
  Le pagine non vedono questi numeri: hanno i tipi di pspdate.pas.

  PspFormatDateTime capisce: d dd ddd dddd, m mm mmm mmmm, yy yyyy, h hh, n nn, s ss, z zzz,
  am/pm e a/p, «/» e «:» come separatori, testo fra virgolette o apici. I nomi di giorni e mesi
  sono in inglese, come dà Free Pascal senza impostazioni locali. Dopo un'ora, «m» e «mm» sono
  i minuti. Gli altri codici (c, t, tt, ddddd) non ci sono: danno un errore. }
unit pspformat;

interface

uses
  SysUtils, StrUtils, DateUtils, Generics.Collections;

{ Adesso, nell'ora locale del server. }
function PspNow: Float64;
{ Adesso, nell'ora universale. }
function PspNowUtc: Float64;
{ Oggi a mezzanotte. }
function PspToday: Float64;
function PspFormatDateTime(const Format: string; Moment: Float64): string;
{ Dal giorno (parte intera di una data) ad anno, mese, giorno e giorno della settimana (1 = domenica). }
procedure PspDecodeDay(Day: Int64; out Year, Month, DayOfMonth, WeekDay: Int);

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
