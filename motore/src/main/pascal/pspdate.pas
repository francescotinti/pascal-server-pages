{ Le date nelle pagine, come in Blaise (unità DateUtils): cinque record distinti, TDate, TTime,
  TDateTime, TDuration e TInstant, più TTimeZoneOffset; numeri interi, niente date come numeri
  reali; ISO 8601 per leggere e scrivere. Campi, metodi e funzioni hanno i nomi di Blaise e fanno
  ciò che fa Blaise: qui c'è solo il passaggio fra i record di Blaise e quelli dell'interprete.
  In più, nostre: FormatDateTime(formato, valore) su TDate, TTime e TDateTime, per chi legge; e i
  controlli che in Blaise mancano (ParseDate e MakeDate accettano il 30 febbraio): IsValidDate,
  IsValidTime, IsValidDateTime su un valore, IsDate, IsTime, IsDateTime su un testo.

  I tipi sono creati una volta all'avvio del programma e non cambiano più. }
unit pspdate;

interface

uses
  SysUtils, Generics.Collections, DateUtils, pspscript, pspformat;

{ I sei tipi, coi nomi che le pagine usano. }
procedure PspDateRegister(Host: TPspHost);
{ Name in minuscolo: una funzione libera («makedate») o un metodo («tdate.tostring»). }
function PspDateHas(const Name: string): Boolean;
{ Per un metodo il record è il primo argomento. Un errore è una Exception col messaggio in italiano. }
function PspDateInvoke(const Name: string; Args: TList<TPspValue>): TPspValue;

function PspFromDate(const Value: TDate): TPspValue;
function PspFromTime(const Value: TTime): TPspValue;
function PspFromDateTime(const Value: TDateTime): TPspValue;
function PspFromInstant(const Value: TInstant): TPspValue;
function PspFromDuration(const Value: TDuration): TPspValue;
{ Veri se il valore è un record di quel tipo. }
function PspIsDateValue(const Value: TPspValue): Boolean;
function PspIsTimeValue(const Value: TPspValue): Boolean;
function PspIsDateTimeValue(const Value: TPspValue): Boolean;
function PspIsInstantValue(const Value: TPspValue): Boolean;
{ What è il nome della funzione, per il messaggio se il valore è di un altro tipo. }
function PspToDate(const Value: TPspValue; const What: string): TDate;
function PspToTime(const Value: TPspValue; const What: string): TTime;
function PspToDateTime(const Value: TPspValue; const What: string): TDateTime;
function PspToInstant(const Value: TPspValue; const What: string): TInstant;
{ FormatDateTime delle pagine: Value è un TDate, un TTime o un TDateTime. }
function PspDateFormat(const Format: string; const Value: TPspValue): string;
{ Un testo arrivato da fuori (un campo di un modulo, un indirizzo): vero se è una data che esiste, scritta
  «2026-12-19»; un'ora «18:05:00» o «18:05» (così la manda un <input type="time">); una data e ora
  «2026-12-19T18:05:00», anche con lo spazio al posto della T e senza i secondi (datetime-local). }
function PspParseDateText(const Text: string; out Value: TDate): Boolean;
function PspParseTimeText(const Text: string; out Value: TTime): Boolean;
function PspParseDateTimeText(const Text: string; out Value: TDateTime): Boolean;

implementation

const
  FreeNames = ' makedate maketime maketimenano makedatetime makedurationseconds makedurationmillis '
    + 'makedurationnanos makeinstantunix makeinstantunixmillis makeinstantutc makeinstantlocal makeoffset '
    + 'instantnow localnow systemoffset parsedate parsetime parsedatetime parseinstant parseduration '
    + 'parseoffset dateadddays dateaddmonths dateaddyears datediffdays dateequals datebefore dateafter '
    + 'durationadd durationsubtract durationnegate isleapyear daysinmonth dayofweek '
    { nostre, non di Blaise: i controlli che ParseDate e MakeDate non fanno }
    + 'isvaliddate isvalidtime isvaliddatetime isdate istime isdatetime ';
  MethodNames = ' ttimezoneoffset.hours ttimezoneoffset.minutes ttimezoneoffset.tostring '
    + 'tdate.dayofweek tdate.isleapyear tdate.daysinmonth tdate.tostring '
    + 'ttime.tostring ttime.tostringnano tdatetime.tostring '
    + 'tduration.totalseconds tduration.totalmilliseconds tduration.totalminutes tduration.totalhours '
    + 'tduration.totaldays tduration.isnegative tduration.abs tduration.tostring '
    + 'tinstant.toutcdatetime tinstant.tolocaldatetime tinstant.tounixseconds tinstant.tounixmillis '
    + 'tinstant.tostring tinstant.tostringoffset tinstant.subtract tinstant.addduration '
    + 'tinstant.subtractduration tinstant.isafter tinstant.isbefore tinstant.equals ';
  { giorni fra il 30 dicembre 1899 e il primo gennaio 1970: PspFormatDateTime conta da lì }
  UnixEpochDay = 25569;
  SecondsPerDay = 86400;

var
  WholeType, OffsetType, DateType, TimeType, DateTimeType, DurationType, InstantType: TPspType;

{ ---------- i tipi ---------- }

function NewRecordType(const Title: string): TPspType;
begin
  Result := TPspType.Create();
  Result.Kind := tyRecord;
  Result.Element := nil;
  Result.Title := Title;
  Result.FieldNames := TList<String>.Create();
  Result.FieldTypes := TList<TPspType>.Create();
end;

procedure AddField(Target: TPspType; const Name: string; FieldType: TPspType);
begin
  Target.FieldNames.Add(Name);
  Target.FieldTypes.Add(FieldType);
end;

procedure CreateTypes;
begin
  WholeType := TPspType.Create();
  WholeType.Kind := tyInteger;
  WholeType.Element := nil;
  OffsetType := NewRecordType('ttimezoneoffset');
  AddField(OffsetType, 'totalseconds', WholeType);
  DateType := NewRecordType('tdate');
  AddField(DateType, 'year', WholeType);
  AddField(DateType, 'month', WholeType);
  AddField(DateType, 'day', WholeType);
  TimeType := NewRecordType('ttime');
  AddField(TimeType, 'hour', WholeType);
  AddField(TimeType, 'minute', WholeType);
  AddField(TimeType, 'second', WholeType);
  AddField(TimeType, 'nanosecond', WholeType);
  DateTimeType := NewRecordType('tdatetime');
  AddField(DateTimeType, 'date', DateType);
  AddField(DateTimeType, 'time', TimeType);
  DurationType := NewRecordType('tduration');
  AddField(DurationType, 'nanoseconds', WholeType);
  InstantType := NewRecordType('tinstant');
  AddField(InstantType, 'nanoseconds', WholeType);
end;

procedure PspDateRegister(Host: TPspHost);
begin
  Host.AddRecordType('TTimeZoneOffset', OffsetType);
  Host.AddRecordType('TDate', DateType);
  Host.AddRecordType('TTime', TimeType);
  Host.AddRecordType('TDateTime', DateTimeType);
  Host.AddRecordType('TDuration', DurationType);
  Host.AddRecordType('TInstant', InstantType);
end;

function PspDateHas(const Name: string): Boolean;
begin
  if Pos('.', Name) >= 0 then
    Result := Pos(' ' + Name + ' ', MethodNames) >= 0
  else
    Result := Pos(' ' + Name + ' ', FreeNames) >= 0;
end;

{ ---------- dai record di Blaise ai valori delle pagine ---------- }

function NewRecordValue(RecordType: TPspType; out Held: TPspRecord): TPspValue;
begin
  Held := TPspRecord.Create();
  Held.RecordType := RecordType;
  SetLength(Held.Fields, RecordType.FieldNames.Count);
  Result := PspNone();
  Result.Kind := vkRecord;
  Result.Ref := Held;
end;

function FromOffset(const Value: TTimeZoneOffset): TPspValue;
var
  Held: TPspRecord;
begin
  Result := NewRecordValue(OffsetType, Held);
  Held.Fields[0] := PspInteger(Value.TotalSeconds);
end;

function PspFromDate(const Value: TDate): TPspValue;
var
  Held: TPspRecord;
begin
  Result := NewRecordValue(DateType, Held);
  Held.Fields[0] := PspInteger(Value.Year);
  Held.Fields[1] := PspInteger(Value.Month);
  Held.Fields[2] := PspInteger(Value.Day);
end;

function PspFromTime(const Value: TTime): TPspValue;
var
  Held: TPspRecord;
begin
  Result := NewRecordValue(TimeType, Held);
  Held.Fields[0] := PspInteger(Value.Hour);
  Held.Fields[1] := PspInteger(Value.Minute);
  Held.Fields[2] := PspInteger(Value.Second);
  Held.Fields[3] := PspInteger(Value.Nanosecond);
end;

function PspFromDateTime(const Value: TDateTime): TPspValue;
var
  Held: TPspRecord;
begin
  Result := NewRecordValue(DateTimeType, Held);
  Held.Fields[0] := PspFromDate(Value.Date);
  Held.Fields[1] := PspFromTime(Value.Time);
end;

function PspFromDuration(const Value: TDuration): TPspValue;
var
  Held: TPspRecord;
begin
  Result := NewRecordValue(DurationType, Held);
  Held.Fields[0] := PspInteger(Value.Nanoseconds);
end;

function PspFromInstant(const Value: TInstant): TPspValue;
var
  Held: TPspRecord;
begin
  Result := NewRecordValue(InstantType, Held);
  Held.Fields[0] := PspInteger(Value.Nanoseconds);
end;

{ ---------- dai valori delle pagine ai record di Blaise ---------- }

function IsRecordOf(const Value: TPspValue; RecordType: TPspType): Boolean;
begin
  Result := (Value.Kind = vkRecord) and (Value.Ref <> nil) and (TPspRecord(Value.Ref).RecordType = RecordType);
end;

function PspIsDateValue(const Value: TPspValue): Boolean;
begin
  Result := IsRecordOf(Value, DateType);
end;

function PspIsTimeValue(const Value: TPspValue): Boolean;
begin
  Result := IsRecordOf(Value, TimeType);
end;

function PspIsDateTimeValue(const Value: TPspValue): Boolean;
begin
  Result := IsRecordOf(Value, DateTimeType);
end;

function PspIsInstantValue(const Value: TPspValue): Boolean;
begin
  Result := IsRecordOf(Value, InstantType);
end;

function HeldOf(const Value: TPspValue; RecordType: TPspType; const TypeTitle, What: string): TPspRecord;
begin
  if not IsRecordOf(Value, RecordType) then
    raise Exception.Create(What + ': atteso un ' + TypeTitle);
  Result := TPspRecord(Value.Ref);
end;

{ I campi di Blaise sono interi a 32 bit, quelli delle pagine a 64. }
function SmallField(Held: TPspRecord; Index: Int; const What: string): Int;
var
  Whole: Int64;
begin
  Whole := Held.Fields[Index].IntValue;
  if (Whole < -2147483648) or (Whole > 2147483647) then
    raise Exception.Create(What + ': il campo «' + Held.RecordType.FieldNames[Index] + '» è fuori misura');
  Result := Int(Whole);
end;

function ToOffset(const Value: TPspValue; const What: string): TTimeZoneOffset;
var
  Held: TPspRecord;
begin
  Held := HeldOf(Value, OffsetType, 'TTimeZoneOffset', What);
  Result.TotalSeconds := SmallField(Held, 0, What);
end;

function PspToDate(const Value: TPspValue; const What: string): TDate;
var
  Held: TPspRecord;
begin
  Held := HeldOf(Value, DateType, 'TDate', What);
  Result.Year := SmallField(Held, 0, What);
  Result.Month := SmallField(Held, 1, What);
  Result.Day := SmallField(Held, 2, What);
end;

function PspToTime(const Value: TPspValue; const What: string): TTime;
var
  Held: TPspRecord;
begin
  Held := HeldOf(Value, TimeType, 'TTime', What);
  Result.Hour := SmallField(Held, 0, What);
  Result.Minute := SmallField(Held, 1, What);
  Result.Second := SmallField(Held, 2, What);
  Result.Nanosecond := SmallField(Held, 3, What);
end;

function PspToDateTime(const Value: TPspValue; const What: string): TDateTime;
var
  Held: TPspRecord;
begin
  Held := HeldOf(Value, DateTimeType, 'TDateTime', What);
  Result.Date := PspToDate(Held.Fields[0], What);
  Result.Time := PspToTime(Held.Fields[1], What);
end;

function ToDuration(const Value: TPspValue; const What: string): TDuration;
var
  Held: TPspRecord;
begin
  Held := HeldOf(Value, DurationType, 'TDuration', What);
  Result.Nanoseconds := Held.Fields[0].IntValue;
end;

function PspToInstant(const Value: TPspValue; const What: string): TInstant;
var
  Held: TPspRecord;
begin
  Held := HeldOf(Value, InstantType, 'TInstant', What);
  Result.Nanoseconds := Held.Fields[0].IntValue;
end;

{ ---------- gli argomenti ---------- }

procedure Need(Args: TList<TPspValue>; Count: Int; const What: string);
begin
  if Args.Count <> Count then
    raise Exception.Create(What + ': attesi ' + IntToStr(Count) + ' argomenti, trovati ' + IntToStr(Args.Count));
end;

{ Un metodo riceve il record per primo: per chi scrive la pagina gli argomenti sono uno di meno. }
procedure NeedMethod(Args: TList<TPspValue>; Count: Int; const What: string);
begin
  if Args.Count <> Count + 1 then
    raise Exception.Create(What + ': attesi ' + IntToStr(Count) + ' argomenti, trovati ' + IntToStr(Args.Count - 1));
end;

function WholeArg(Args: TList<TPspValue>; Index: Int; const What: string): Int64;
begin
  if Args[Index].Kind <> vkInteger then
    raise Exception.Create(What + ': atteso un intero');
  Result := Args[Index].IntValue;
end;

function SmallArg(Args: TList<TPspValue>; Index: Int; const What: string): Int;
var
  Whole: Int64;
begin
  Whole := WholeArg(Args, Index, What);
  if (Whole < -2147483648) or (Whole > 2147483647) then
    raise Exception.Create(What + ': numero fuori misura');
  Result := Int(Whole);
end;

function TextOf(Args: TList<TPspValue>; Index: Int; const What: string): string;
begin
  if Args[Index].Kind <> vkString then
    raise Exception.Create(What + ': attesa una stringa');
  Result := Args[Index].Text;
end;

{ ---------- FormatDateTime ---------- }

function WholeToFloat(Number: Int64): Float64;
begin
  Result := Number;
end;

{ I giorni dal 30 dicembre 1899 a una data del calendario gregoriano, contati a interi: un istante di
  Blaise tiene solo gli anni dal 1678 al 2262. }
function DayNumber(const Value: TDate): Float64;
var
  Shifted, Era, YearOfEra, DayOfYear, DayOfEra: Int64;
begin
  Shifted := Value.Year;
  if Value.Month <= 2 then
    Shifted := Shifted - 1;
  if Shifted >= 0 then
    Era := Shifted div 400
  else
    Era := (Shifted - 399) div 400;
  YearOfEra := Shifted - Era * 400;
  if Value.Month > 2 then
    DayOfYear := (153 * (Value.Month - 3) + 2) div 5 + Value.Day - 1
  else
    DayOfYear := (153 * (Value.Month + 9) + 2) div 5 + Value.Day - 1;
  DayOfEra := YearOfEra * 365 + YearOfEra div 4 - YearOfEra div 100 + DayOfYear;
  Result := WholeToFloat(Era * 146097 + DayOfEra - 719468 + UnixEpochDay);
end;

function DayPart(const Value: TTime): Float64;
begin
  Result := (WholeToFloat(Int64(Value.Hour) * 3600 + Int64(Value.Minute) * 60 + Value.Second)
    + WholeToFloat(Value.Nanosecond) / 1000000000.0) / WholeToFloat(SecondsPerDay);
end;

function PspDateFormat(const Format: string; const Value: TPspValue): string;
var
  Whole: TDateTime;
begin
  if PspIsDateValue(Value) then
    Result := PspFormatDateTime(Format, DayNumber(PspToDate(Value, 'FormatDateTime')))
  else if PspIsTimeValue(Value) then
    Result := PspFormatDateTime(Format, DayPart(PspToTime(Value, 'FormatDateTime')))
  else if PspIsDateTimeValue(Value) then
  begin
    Whole := PspToDateTime(Value, 'FormatDateTime');
    Result := PspFormatDateTime(Format, DayNumber(Whole.Date) + DayPart(Whole.Time));
  end
  else
    raise Exception.Create('FormatDateTime: il secondo argomento dev''essere un TDate, un TTime o un TDateTime');
end;

{ ---------- i controlli ---------- }

function ValidDate(const Value: TDate): Boolean;
begin
  Result := (Value.Year >= 1) and (Value.Year <= 9999) and (Value.Month >= 1) and (Value.Month <= 12)
    and (Value.Day >= 1);
  if Result then
    Result := Value.Day <= DaysInMonth(Value.Year, Value.Month);
end;

function ValidTime(const Value: TTime): Boolean;
begin
  Result := (Value.Hour >= 0) and (Value.Hour <= 23) and (Value.Minute >= 0) and (Value.Minute <= 59)
    and (Value.Second >= 0) and (Value.Second <= 59) and (Value.Nanosecond >= 0) and (Value.Nanosecond <= 999999999);
end;

{ Vero se Text è lungo Size, oppure dopo Size caratteri ha un punto e da una a nove cifre (i decimali
  dei secondi) e nient'altro: le funzioni Parse di Blaise non guardano che cosa segue. }
function ExactLength(const Text: string; Size: Int; FractionAllowed: Boolean): Boolean;
var
  Position: Int;
begin
  if Length(Text) = Size then
    Exit(True);
  Result := False;
  if not FractionAllowed or (Length(Text) < Size + 2) or (Length(Text) > Size + 10) or (Text[Size] <> 46) then
    Exit;
  for Position := Size + 1 to Length(Text) - 1 do
    if (Text[Position] < 48) or (Text[Position] > 57) then
      Exit;
  Result := True;
end;

{ Kind: 1 una data («2026-12-19»), 2 un'ora («18:05:00»), 3 tutte e due («2026-12-19T18:05:00»). }
function ValidText(const Text: string; Kind: Int): Boolean;
var
  Whole: TDateTime;
begin
  Result := False;
  try
    case Kind of
      1: Result := ExactLength(Text, 10, False) and ValidDate(ParseDate(Text));
      2: Result := ExactLength(Text, 8, True) and ValidTime(ParseTime(Text));
    else
      if ExactLength(Text, 19, True) then
      begin
        Whole := ParseDateTime(Text);
        Result := ValidDate(Whole.Date) and ValidTime(Whole.Time);
      end;
    end;
  except
    on E: EDateTimeError do
      Result := False;
  end;
end;

function PspParseDateText(const Text: string; out Value: TDate): Boolean;
begin
  Value := MakeDate(0, 0, 0);
  Result := ValidText(Text, 1);
  if Result then
    Value := ParseDate(Text);
end;

function PspParseTimeText(const Text: string; out Value: TTime): Boolean;
var
  Whole: string;
begin
  Value := MakeTime(0, 0, 0);
  Whole := Text;
  if Length(Whole) = 5 then
    Whole := Whole + ':00';
  Result := ValidText(Whole, 2);
  if Result then
    Value := ParseTime(Whole);
end;

function PspParseDateTimeText(const Text: string; out Value: TDateTime): Boolean;
var
  Whole: string;
begin
  Value := MakeDateTime(MakeDate(0, 0, 0), MakeTime(0, 0, 0));
  Whole := Text;
  if (Length(Whole) >= 16) and (Whole[10] = 32) then
    Whole := Copy(Whole, 0, 10) + 'T' + Copy(Whole, 11, Length(Whole) - 11);
  if Length(Whole) = 16 then
    Whole := Whole + ':00';
  Result := ValidText(Whole, 3);
  if Result then
    Value := ParseDateTime(Whole);
end;

{ ---------- le funzioni ---------- }

{ I messaggi di DateUtils sono in inglese: le pagine li vedono in italiano. }
function ItalianMessage(const Message: string): string;
begin
  case Message of
    'Date/time string too short': Result := 'il testo è troppo corto';
    'Expected digit in date/time string': Result := 'attesa una cifra';
    'Unexpected character in date/time string': Result := 'carattere inatteso';
    'Empty timezone offset string': Result := 'il fuso orario è vuoto';
    'Timezone offset must start with Z, +, or -': Result := 'il fuso orario comincia con Z, + oppure -';
    'Missing timezone in instant string': Result := 'manca il fuso orario';
    'Duration must start with P': Result := 'una durata comincia con P';
    'Expected digit in duration': Result := 'attesa una cifra nella durata';
    'Missing unit designator in duration': Result := 'nella durata manca l''unità';
    'Unknown time unit in duration': Result := 'unità di tempo sconosciuta nella durata';
    'Only D supported for date part of duration (use T for time units)':
      Result := 'prima della T una durata ha solo i giorni (D)';
  else
    Result := Message;
  end;
end;

function Dispatch(const Name: string; Args: TList<TPspValue>): TPspValue;
begin
  Result := PspNone();
  case Name of
    'makedate':
      begin
        Need(Args, 3, 'MakeDate');
        Result := PspFromDate(MakeDate(SmallArg(Args, 0, 'MakeDate'), SmallArg(Args, 1, 'MakeDate'),
          SmallArg(Args, 2, 'MakeDate')));
      end;
    'maketime':
      begin
        Need(Args, 3, 'MakeTime');
        Result := PspFromTime(MakeTime(SmallArg(Args, 0, 'MakeTime'), SmallArg(Args, 1, 'MakeTime'),
          SmallArg(Args, 2, 'MakeTime')));
      end;
    'maketimenano':
      begin
        Need(Args, 4, 'MakeTimeNano');
        Result := PspFromTime(MakeTimeNano(SmallArg(Args, 0, 'MakeTimeNano'), SmallArg(Args, 1, 'MakeTimeNano'),
          SmallArg(Args, 2, 'MakeTimeNano'), SmallArg(Args, 3, 'MakeTimeNano')));
      end;
    'makedatetime':
      begin
        Need(Args, 2, 'MakeDateTime');
        Result := PspFromDateTime(MakeDateTime(PspToDate(Args[0], 'MakeDateTime'), PspToTime(Args[1], 'MakeDateTime')));
      end;
    'makedurationseconds':
      begin
        Need(Args, 1, 'MakeDurationSeconds');
        Result := PspFromDuration(MakeDurationSeconds(WholeArg(Args, 0, 'MakeDurationSeconds')));
      end;
    'makedurationmillis':
      begin
        Need(Args, 1, 'MakeDurationMillis');
        Result := PspFromDuration(MakeDurationMillis(WholeArg(Args, 0, 'MakeDurationMillis')));
      end;
    'makedurationnanos':
      begin
        Need(Args, 1, 'MakeDurationNanos');
        Result := PspFromDuration(MakeDurationNanos(WholeArg(Args, 0, 'MakeDurationNanos')));
      end;
    'makeinstantunix':
      begin
        Need(Args, 1, 'MakeInstantUnix');
        Result := PspFromInstant(MakeInstantUnix(WholeArg(Args, 0, 'MakeInstantUnix')));
      end;
    'makeinstantunixmillis':
      begin
        Need(Args, 1, 'MakeInstantUnixMillis');
        Result := PspFromInstant(MakeInstantUnixMillis(WholeArg(Args, 0, 'MakeInstantUnixMillis')));
      end;
    'makeinstantutc':
      begin
        Need(Args, 2, 'MakeInstantUtc');
        Result := PspFromInstant(MakeInstantUtc(PspToDate(Args[0], 'MakeInstantUtc'), PspToTime(Args[1], 'MakeInstantUtc')));
      end;
    'makeinstantlocal':
      begin
        Need(Args, 3, 'MakeInstantLocal');
        Result := PspFromInstant(MakeInstantLocal(PspToDate(Args[0], 'MakeInstantLocal'),
          PspToTime(Args[1], 'MakeInstantLocal'), ToOffset(Args[2], 'MakeInstantLocal')));
      end;
    'makeoffset':
      begin
        Need(Args, 2, 'MakeOffset');
        Result := FromOffset(MakeOffset(SmallArg(Args, 0, 'MakeOffset'), SmallArg(Args, 1, 'MakeOffset')));
      end;
    'instantnow':
      begin
        Need(Args, 0, 'InstantNow');
        Result := PspFromInstant(InstantNow());
      end;
    'localnow':
      begin
        Need(Args, 1, 'LocalNow');
        Result := PspFromDateTime(LocalNow(ToOffset(Args[0], 'LocalNow')));
      end;
    'systemoffset':
      begin
        Need(Args, 0, 'SystemOffset');
        Result := FromOffset(SystemOffset());
      end;
    'parsedate':
      begin
        Need(Args, 1, 'ParseDate');
        Result := PspFromDate(ParseDate(TextOf(Args, 0, 'ParseDate')));
      end;
    'parsetime':
      begin
        Need(Args, 1, 'ParseTime');
        Result := PspFromTime(ParseTime(TextOf(Args, 0, 'ParseTime')));
      end;
    'parsedatetime':
      begin
        Need(Args, 1, 'ParseDateTime');
        Result := PspFromDateTime(ParseDateTime(TextOf(Args, 0, 'ParseDateTime')));
      end;
    'parseinstant':
      begin
        Need(Args, 1, 'ParseInstant');
        Result := PspFromInstant(ParseInstant(TextOf(Args, 0, 'ParseInstant')));
      end;
    'parseduration':
      begin
        Need(Args, 1, 'ParseDuration');
        Result := PspFromDuration(ParseDuration(TextOf(Args, 0, 'ParseDuration')));
      end;
    'parseoffset':
      begin
        Need(Args, 1, 'ParseOffset');
        Result := FromOffset(ParseOffset(TextOf(Args, 0, 'ParseOffset')));
      end;
    'dateadddays':
      begin
        Need(Args, 2, 'DateAddDays');
        Result := PspFromDate(DateAddDays(PspToDate(Args[0], 'DateAddDays'), SmallArg(Args, 1, 'DateAddDays')));
      end;
    'dateaddmonths':
      begin
        Need(Args, 2, 'DateAddMonths');
        Result := PspFromDate(DateAddMonths(PspToDate(Args[0], 'DateAddMonths'), SmallArg(Args, 1, 'DateAddMonths')));
      end;
    'dateaddyears':
      begin
        Need(Args, 2, 'DateAddYears');
        Result := PspFromDate(DateAddYears(PspToDate(Args[0], 'DateAddYears'), SmallArg(Args, 1, 'DateAddYears')));
      end;
    'datediffdays':
      begin
        Need(Args, 2, 'DateDiffDays');
        Result := PspInteger(DateDiffDays(PspToDate(Args[0], 'DateDiffDays'), PspToDate(Args[1], 'DateDiffDays')));
      end;
    'dateequals':
      begin
        Need(Args, 2, 'DateEquals');
        Result := PspBoolean(DateEquals(PspToDate(Args[0], 'DateEquals'), PspToDate(Args[1], 'DateEquals')));
      end;
    'datebefore':
      begin
        Need(Args, 2, 'DateBefore');
        Result := PspBoolean(DateBefore(PspToDate(Args[0], 'DateBefore'), PspToDate(Args[1], 'DateBefore')));
      end;
    'dateafter':
      begin
        Need(Args, 2, 'DateAfter');
        Result := PspBoolean(DateAfter(PspToDate(Args[0], 'DateAfter'), PspToDate(Args[1], 'DateAfter')));
      end;
    'durationadd':
      begin
        Need(Args, 2, 'DurationAdd');
        Result := PspFromDuration(DurationAdd(ToDuration(Args[0], 'DurationAdd'), ToDuration(Args[1], 'DurationAdd')));
      end;
    'durationsubtract':
      begin
        Need(Args, 2, 'DurationSubtract');
        Result := PspFromDuration(DurationSubtract(ToDuration(Args[0], 'DurationSubtract'),
          ToDuration(Args[1], 'DurationSubtract')));
      end;
    'durationnegate':
      begin
        Need(Args, 1, 'DurationNegate');
        Result := PspFromDuration(DurationNegate(ToDuration(Args[0], 'DurationNegate')));
      end;
    'isleapyear':
      begin
        Need(Args, 1, 'IsLeapYear');
        Result := PspBoolean(IsLeapYear(SmallArg(Args, 0, 'IsLeapYear')));
      end;
    'daysinmonth':
      begin
        Need(Args, 2, 'DaysInMonth');
        Result := PspInteger(DaysInMonth(SmallArg(Args, 0, 'DaysInMonth'), SmallArg(Args, 1, 'DaysInMonth')));
      end;
    'dayofweek':
      begin
        Need(Args, 1, 'DayOfWeek');
        Result := PspInteger(DayOfWeek(PspToDate(Args[0], 'DayOfWeek')));
      end;
    'isvaliddate':
      begin
        Need(Args, 1, 'IsValidDate');
        Result := PspBoolean(ValidDate(PspToDate(Args[0], 'IsValidDate')));
      end;
    'isvalidtime':
      begin
        Need(Args, 1, 'IsValidTime');
        Result := PspBoolean(ValidTime(PspToTime(Args[0], 'IsValidTime')));
      end;
    'isvaliddatetime':
      begin
        Need(Args, 1, 'IsValidDateTime');
        Result := PspBoolean(ValidDate(PspToDateTime(Args[0], 'IsValidDateTime').Date)
          and ValidTime(PspToDateTime(Args[0], 'IsValidDateTime').Time));
      end;
    'isdate':
      begin
        Need(Args, 1, 'IsDate');
        Result := PspBoolean(ValidText(TextOf(Args, 0, 'IsDate'), 1));
      end;
    'istime':
      begin
        Need(Args, 1, 'IsTime');
        Result := PspBoolean(ValidText(TextOf(Args, 0, 'IsTime'), 2));
      end;
    'isdatetime':
      begin
        Need(Args, 1, 'IsDateTime');
        Result := PspBoolean(ValidText(TextOf(Args, 0, 'IsDateTime'), 3));
      end;
    'ttimezoneoffset.hours':
      begin
        NeedMethod(Args, 0, 'TTimeZoneOffset.Hours');
        Result := PspInteger(ToOffset(Args[0], 'TTimeZoneOffset.Hours').Hours());
      end;
    'ttimezoneoffset.minutes':
      begin
        NeedMethod(Args, 0, 'TTimeZoneOffset.Minutes');
        Result := PspInteger(ToOffset(Args[0], 'TTimeZoneOffset.Minutes').Minutes());
      end;
    'ttimezoneoffset.tostring':
      begin
        NeedMethod(Args, 0, 'TTimeZoneOffset.ToString');
        Result := PspText(ToOffset(Args[0], 'TTimeZoneOffset.ToString').ToString());
      end;
    'tdate.dayofweek':
      begin
        NeedMethod(Args, 0, 'TDate.DayOfWeek');
        Result := PspInteger(PspToDate(Args[0], 'TDate.DayOfWeek').DayOfWeek());
      end;
    'tdate.isleapyear':
      begin
        NeedMethod(Args, 0, 'TDate.IsLeapYear');
        Result := PspBoolean(PspToDate(Args[0], 'TDate.IsLeapYear').IsLeapYear());
      end;
    'tdate.daysinmonth':
      begin
        NeedMethod(Args, 0, 'TDate.DaysInMonth');
        Result := PspInteger(PspToDate(Args[0], 'TDate.DaysInMonth').DaysInMonth());
      end;
    'tdate.tostring':
      begin
        NeedMethod(Args, 0, 'TDate.ToString');
        Result := PspText(PspToDate(Args[0], 'TDate.ToString').ToString());
      end;
    'ttime.tostring':
      begin
        NeedMethod(Args, 0, 'TTime.ToString');
        Result := PspText(PspToTime(Args[0], 'TTime.ToString').ToString());
      end;
    'ttime.tostringnano':
      begin
        NeedMethod(Args, 0, 'TTime.ToStringNano');
        Result := PspText(PspToTime(Args[0], 'TTime.ToStringNano').ToStringNano());
      end;
    'tdatetime.tostring':
      begin
        NeedMethod(Args, 0, 'TDateTime.ToString');
        Result := PspText(PspToDateTime(Args[0], 'TDateTime.ToString').ToString());
      end;
    'tduration.totalseconds':
      begin
        NeedMethod(Args, 0, 'TDuration.TotalSeconds');
        Result := PspInteger(ToDuration(Args[0], 'TDuration.TotalSeconds').TotalSeconds());
      end;
    'tduration.totalmilliseconds':
      begin
        NeedMethod(Args, 0, 'TDuration.TotalMilliseconds');
        Result := PspInteger(ToDuration(Args[0], 'TDuration.TotalMilliseconds').TotalMilliseconds());
      end;
    'tduration.totalminutes':
      begin
        NeedMethod(Args, 0, 'TDuration.TotalMinutes');
        Result := PspInteger(ToDuration(Args[0], 'TDuration.TotalMinutes').TotalMinutes());
      end;
    'tduration.totalhours':
      begin
        NeedMethod(Args, 0, 'TDuration.TotalHours');
        Result := PspInteger(ToDuration(Args[0], 'TDuration.TotalHours').TotalHours());
      end;
    'tduration.totaldays':
      begin
        NeedMethod(Args, 0, 'TDuration.TotalDays');
        Result := PspInteger(ToDuration(Args[0], 'TDuration.TotalDays').TotalDays());
      end;
    'tduration.isnegative':
      begin
        NeedMethod(Args, 0, 'TDuration.IsNegative');
        Result := PspBoolean(ToDuration(Args[0], 'TDuration.IsNegative').IsNegative());
      end;
    'tduration.abs':
      begin
        NeedMethod(Args, 0, 'TDuration.Abs');
        Result := PspFromDuration(ToDuration(Args[0], 'TDuration.Abs').Abs());
      end;
    'tduration.tostring':
      begin
        NeedMethod(Args, 0, 'TDuration.ToString');
        Result := PspText(ToDuration(Args[0], 'TDuration.ToString').ToString());
      end;
    'tinstant.toutcdatetime':
      begin
        NeedMethod(Args, 0, 'TInstant.ToUtcDateTime');
        Result := PspFromDateTime(PspToInstant(Args[0], 'TInstant.ToUtcDateTime').ToUtcDateTime());
      end;
    'tinstant.tolocaldatetime':
      begin
        NeedMethod(Args, 1, 'TInstant.ToLocalDateTime');
        Result := PspFromDateTime(PspToInstant(Args[0], 'TInstant.ToLocalDateTime').ToLocalDateTime(
          ToOffset(Args[1], 'TInstant.ToLocalDateTime')));
      end;
    'tinstant.tounixseconds':
      begin
        NeedMethod(Args, 0, 'TInstant.ToUnixSeconds');
        Result := PspInteger(PspToInstant(Args[0], 'TInstant.ToUnixSeconds').ToUnixSeconds());
      end;
    'tinstant.tounixmillis':
      begin
        NeedMethod(Args, 0, 'TInstant.ToUnixMillis');
        Result := PspInteger(PspToInstant(Args[0], 'TInstant.ToUnixMillis').ToUnixMillis());
      end;
    'tinstant.tostring':
      begin
        NeedMethod(Args, 0, 'TInstant.ToString');
        Result := PspText(PspToInstant(Args[0], 'TInstant.ToString').ToString());
      end;
    'tinstant.tostringoffset':
      begin
        NeedMethod(Args, 1, 'TInstant.ToStringOffset');
        Result := PspText(PspToInstant(Args[0], 'TInstant.ToStringOffset').ToStringOffset(
          ToOffset(Args[1], 'TInstant.ToStringOffset')));
      end;
    'tinstant.subtract':
      begin
        NeedMethod(Args, 1, 'TInstant.Subtract');
        Result := PspFromDuration(PspToInstant(Args[0], 'TInstant.Subtract').Subtract(
          PspToInstant(Args[1], 'TInstant.Subtract')));
      end;
    'tinstant.addduration':
      begin
        NeedMethod(Args, 1, 'TInstant.AddDuration');
        Result := PspFromInstant(PspToInstant(Args[0], 'TInstant.AddDuration').AddDuration(
          ToDuration(Args[1], 'TInstant.AddDuration')));
      end;
    'tinstant.subtractduration':
      begin
        NeedMethod(Args, 1, 'TInstant.SubtractDuration');
        Result := PspFromInstant(PspToInstant(Args[0], 'TInstant.SubtractDuration').SubtractDuration(
          ToDuration(Args[1], 'TInstant.SubtractDuration')));
      end;
    'tinstant.isafter':
      begin
        NeedMethod(Args, 1, 'TInstant.IsAfter');
        Result := PspBoolean(PspToInstant(Args[0], 'TInstant.IsAfter').IsAfter(PspToInstant(Args[1], 'TInstant.IsAfter')));
      end;
    'tinstant.isbefore':
      begin
        NeedMethod(Args, 1, 'TInstant.IsBefore');
        Result := PspBoolean(PspToInstant(Args[0], 'TInstant.IsBefore').IsBefore(PspToInstant(Args[1], 'TInstant.IsBefore')));
      end;
    'tinstant.equals':
      begin
        NeedMethod(Args, 1, 'TInstant.Equals');
        Result := PspBoolean(PspToInstant(Args[0], 'TInstant.Equals').Equals(PspToInstant(Args[1], 'TInstant.Equals')));
      end;
  else
    raise Exception.Create('funzione delle date sconosciuta: ' + Name);
  end;
end;

function PspDateInvoke(const Name: string; Args: TList<TPspValue>): TPspValue;
var
  Problem: string;
begin
  Result := PspNone();
  Problem := '';
  try
    Result := Dispatch(Name, Args);
  except
    on E: EDateTimeError do
      Problem := ItalianMessage(E.Message);
  end;
  if Problem <> '' then
    raise Exception.Create(Name + ': ' + Problem);
end;

initialization
  CreateTypes();

end.
