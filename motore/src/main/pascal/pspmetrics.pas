{ I conti che il programma tiene di sé per chi lo sorveglia (GET /metrics sulla porta di
  --status-port, pspstatus): richieste per classe di esito, durate a fasce, posta partita e non,
  rifiuti del limite dei tentativi, tempo dall'avvio, memoria. Senza dipendenze dal motore: lo
  strato HTTP, la posta e il limite contano da qui.

  Un conto è una somma atomica (_AtomicAddInt64 della libreria di Blaise), senza lucchetti: chi
  conta non aspetta nessuno. Chi legge mentre altri contano vede numeri presi in momenti appena
  diversi (la somma delle fasce può stare di una richiesta avanti al totale di una classe). }
unit pspmetrics;

interface

uses
  SysUtils, StrUtils, DateUtils;

const
  { Le fasce delle durate: fino a 5 ms, 10, 25… e una in più per ciò che va oltre l'ultima. }
  PspDurationBounds = 11;

{ Una richiesta ha avuto la sua risposta: l'esito, e quanto è passato da quando è stata letta. }
procedure PspCountRequest(Status: Int; Millis: Int64);
{ Una lettera partita (Sent) o no. }
procedure PspCountMail(Sent: Boolean);
{ Un tentativo oltre il limite (Server.RateLimit, i limiti degli accessi). }
procedure PspCountRateRefusal;

{ Le risposte con esito della centinaia Hundreds (1 = 1xx … 5 = 5xx; il resto conta con 5xx). }
function PspRequestCount(Hundreds: Int): Int64;
{ Le risposte in tutto. }
function PspRequestTotal: Int64;
{ I millisecondi spesi in tutto a servirle. }
function PspRequestMillis: Int64;
function PspMailCount(Sent: Boolean): Int64;
function PspRateRefusalCount: Int64;
{ Da qui si conta il tempo dall'avvio: lo chiama il server quando comincia ad ascoltare. }
procedure PspMetricsStarted;
function PspUptimeSeconds: Int64;
{ La memoria che il processo tiene ora (su Linux, da /proc/self/statm); -1 dove non si sa. }
function PspResidentBytes: Int64;

type
  { Il testo delle misure nel formato di Prometheus: per ogni misura una riga HELP, una TYPE e i
    suoi valori. }
  TPspMetricsText = class
  private
    FBuilder: TStringBuilder;
  public
    constructor Create;
    { Kind: counter, gauge oppure histogram. }
    procedure Describe(const Name, Kind, Help: string);
    { Labels: '' oppure nome="valore" (più coppie separate da virgola), già scritte bene. }
    procedure Value(const Name, Labels: string; Number: Int64);
    { Un valore in millesimi, scritto in unità: 1234 → 1.234 }
    procedure Thousandths(const Name, Labels: string; Number: Int64);
    function Text: string;
  end;

{ Il valore di un'etichetta: barra rovescia, virgolette e a capo protetti. }
function PspMetricLabel(const Value: string): string;
{ Le misure contate qui: richieste, durate, posta, rifiuti, tempo dall'avvio, memoria. }
procedure PspWriteCountedMetrics(Into: TPspMetricsText);

implementation

function _AtomicAddInt64(Ptr: Pointer; Delta: Int64): Int64; external name '_AtomicAddInt64';
function c_fopen(Path, Mode: Pointer): Pointer; external name 'fopen';
function c_fread(Buffer: Pointer; Size, Count: Int64; Stream: Pointer): Int64; external name 'fread';
function c_fclose(Stream: Pointer): Int32; external name 'fclose';
function c_getpagesize: Int32; external name 'getpagesize';

const
  { i posti in GCounts }
  FirstClass = 0;      { 0..4: 1xx..5xx }
  FirstBucket = 5;     { 5..16: le undici fasce e «oltre» }
  DurationSum = 17;    { millisecondi in tutto }
  MailSent = 18;
  MailFailed = 19;
  RateRefusals = 20;
  CountSlots = 21;
  BoundsMs: array[0..10] of Int64 = (5, 10, 25, 50, 100, 250, 500, 1000, 2500, 5000, 10000);
  BoundsText: array[0..10] of string = ('0.005', '0.01', '0.025', '0.05', '0.1', '0.25', '0.5', '1', '2.5', '5', '10');

var
  GCounts: array[0..20] of Int64;
  GStartedMs: Int64;

procedure Bump(Slot: Int);
begin
  _AtomicAddInt64(@GCounts[Slot], 1);
end;

function Current(Slot: Int): Int64;
begin
  Result := _AtomicAddInt64(@GCounts[Slot], 0);
end;

procedure PspCountRequest(Status: Int; Millis: Int64);
var
  Hundreds, Bucket: Int;
begin
  Hundreds := Status div 100;
  if (Hundreds < 1) or (Hundreds > 5) then
    Hundreds := 5;
  Bump(FirstClass + Hundreds - 1);
  if Millis < 0 then
    Millis := 0;
  Bucket := 0;
  while (Bucket < PspDurationBounds) and (Millis > BoundsMs[Bucket]) do
    Bucket := Bucket + 1;
  Bump(FirstBucket + Bucket);
  _AtomicAddInt64(@GCounts[DurationSum], Millis);
end;

procedure PspCountMail(Sent: Boolean);
begin
  if Sent then
    Bump(MailSent)
  else
    Bump(MailFailed);
end;

procedure PspCountRateRefusal;
begin
  Bump(RateRefusals);
end;

function PspRequestCount(Hundreds: Int): Int64;
begin
  if (Hundreds < 1) or (Hundreds > 5) then
    Exit(0);
  Result := Current(FirstClass + Hundreds - 1);
end;

function PspRequestTotal: Int64;
var
  Hundreds: Int;
begin
  Result := 0;
  for Hundreds := 1 to 5 do
    Result := Result + PspRequestCount(Hundreds);
end;

function PspRequestMillis: Int64;
begin
  Result := Current(DurationSum);
end;

function PspMailCount(Sent: Boolean): Int64;
begin
  if Sent then
    Result := Current(MailSent)
  else
    Result := Current(MailFailed);
end;

function PspRateRefusalCount: Int64;
begin
  Result := Current(RateRefusals);
end;

procedure PspMetricsStarted;
begin
  GStartedMs := InstantNow().ToUnixMillis();
end;

function PspUptimeSeconds: Int64;
begin
  if GStartedMs = 0 then
    Exit(0);
  Result := (InstantNow().ToUnixMillis() - GStartedMs) div 1000;
  if Result < 0 then
    Result := 0;
end;

function PspResidentBytes: Int64;
var
  Path, Mode: string;
  Stream: Pointer;
  Buffer: array[0..255] of UInt8;
  Got, Position, Field: Int64;
  Pages: Int64;
begin
  Result := -1;
  { /proc/self/statm: «in tutto», poi «residente», in pagine. Con le funzioni dei file di Blaise
    un file di /proc si legge vuoto (dice di essere lungo zero): si passa dalla libreria C. }
  Path := '/proc/self/statm' + #0;
  Mode := 'r' + #0;
  Stream := c_fopen(PChar(Path), PChar(Mode));
  if Stream = nil then
    Exit;
  Got := c_fread(@Buffer[0], 1, 255, Stream);
  c_fclose(Stream);
  Position := 0;
  Field := 0;
  Pages := -1;
  while Position < Got do
  begin
    if (Buffer[Position] >= 48) and (Buffer[Position] <= 57) then
    begin
      if Field = 1 then
      begin
        if Pages < 0 then
          Pages := 0;
        Pages := Pages * 10 + (Buffer[Position] - 48);
      end;
    end
    else
    begin
      Field := Field + 1;
      if Field > 1 then
        Break;
    end;
    Position := Position + 1;
  end;
  if Pages >= 0 then
    Result := Pages * Int64(c_getpagesize());
end;

constructor TPspMetricsText.Create;
begin
  inherited Create();
  FBuilder := TStringBuilder.Create();
end;

procedure TPspMetricsText.Describe(const Name, Kind, Help: string);
begin
  FBuilder.Append('# HELP ' + Name + ' ' + Help + #10);
  FBuilder.Append('# TYPE ' + Name + ' ' + Kind + #10);
end;

procedure TPspMetricsText.Value(const Name, Labels: string; Number: Int64);
begin
  if Labels = '' then
    FBuilder.Append(Name + ' ' + IntToStr(Number) + #10)
  else
    FBuilder.Append(Name + '{' + Labels + '} ' + IntToStr(Number) + #10);
end;

procedure TPspMetricsText.Thousandths(const Name, Labels: string; Number: Int64);
var
  Rest: string;
begin
  Rest := IntToStr(Number mod 1000);
  while Length(Rest) < 3 do
    Rest := '0' + Rest;
  if Labels = '' then
    FBuilder.Append(Name + ' ' + IntToStr(Number div 1000) + '.' + Rest + #10)
  else
    FBuilder.Append(Name + '{' + Labels + '} ' + IntToStr(Number div 1000) + '.' + Rest + #10);
end;

function TPspMetricsText.Text: string;
begin
  Result := FBuilder.ToString();
end;

function PspMetricLabel(const Value: string): string;
var
  Builder: TStringBuilder;
  Index: Int;
begin
  Builder := TStringBuilder.Create();
  for Index := 0 to Length(Value) - 1 do
    case Value[Index] of
      92: Builder.Append('\\');
      34: Builder.Append('\"');
      10: Builder.Append('\n');
    else
      Builder.AppendByte(Value[Index]);
    end;
  Result := Builder.ToString();
end;

procedure PspWriteCountedMetrics(Into: TPspMetricsText);
var
  Hundreds, Bucket: Int;
  Running, Resident: Int64;
begin
  Into.Describe('psp_requests_total', 'counter', 'Requests answered by the site, by class of status.');
  for Hundreds := 1 to 5 do
    Into.Value('psp_requests_total', 'class="' + IntToStr(Hundreds) + 'xx"', PspRequestCount(Hundreds));
  Into.Describe('psp_request_duration_seconds', 'histogram', 'Time from a request read to its answer written.');
  Running := 0;
  for Bucket := 0 to PspDurationBounds - 1 do
  begin
    Running := Running + Current(FirstBucket + Bucket);
    Into.Value('psp_request_duration_seconds_bucket', 'le="' + BoundsText[Bucket] + '"', Running);
  end;
  Running := Running + Current(FirstBucket + PspDurationBounds);
  Into.Value('psp_request_duration_seconds_bucket', 'le="+Inf"', Running);
  Into.Thousandths('psp_request_duration_seconds_sum', '', Current(DurationSum));
  Into.Value('psp_request_duration_seconds_count', '', Running);
  Into.Describe('psp_mail_sent_total', 'counter', 'Letters handed to the relay or written to the folder.');
  Into.Value('psp_mail_sent_total', '', PspMailCount(True));
  Into.Describe('psp_mail_failed_total', 'counter', 'Letters that did not leave.');
  Into.Value('psp_mail_failed_total', '', PspMailCount(False));
  Into.Describe('psp_rate_limit_refusals_total', 'counter', 'Attempts beyond a rate limit.');
  Into.Value('psp_rate_limit_refusals_total', '', PspRateRefusalCount());
  Into.Describe('psp_uptime_seconds', 'gauge', 'Seconds since the server began to listen.');
  Into.Value('psp_uptime_seconds', '', PspUptimeSeconds());
  Resident := PspResidentBytes();
  if Resident >= 0 then
  begin
    Into.Describe('psp_memory_resident_bytes', 'gauge', 'Memory held by the process right now.');
    Into.Value('psp_memory_resident_bytes', '', Resident);
  end;
end;

end.
