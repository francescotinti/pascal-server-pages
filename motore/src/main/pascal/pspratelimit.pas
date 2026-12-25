{ Un contatore di tentativi per chiave, in memoria: «al più Max volte in Seconds secondi».
  Porting di src/pspratelimit.pas, stesso comportamento.

    if not Limiter.Hit('accesso:' + Indirizzo, 5, 300) then …troppi tentativi…
    Limiter.Clear('accesso:' + Indirizzo);        // dopo un accesso riuscito

  Finestra fissa: il conto riparte Seconds secondi dopo il primo tentativo. Vive nel processo.
  Tiene al più MaxKeys chiavi: oltre, toglie le scadute e poi le più vecchie. }
unit pspratelimit;

interface

uses
  SysUtils, Generics.Collections, DateUtils, psplock, pspmetrics;

type
  TPspRateWindow = class
  public
    Started, Span: Int64;
    Hits: Int;
  end;

  TPspRateLimiter = class
  private
    FLock: TPspLock;
    FItems: TOrderedDictionary<string, TPspRateWindow>;
    FMaxKeys: Int;
    function NowMs: Int64;
    procedure Shrink(Now: Int64);
  public
    { Per i test: se diverso da zero è l'ora, in millisecondi, al posto dell'orologio. }
    ClockOverride: Int64;
    constructor Create;
    { Conta un tentativo. Vero se è ancora entro il limite, falso se è uno di troppo. }
    function Hit(const Key: string; Max, Seconds: Int): Boolean;
    { Quanti secondi mancano perché quella chiave riparta da zero (0 se non è contata). }
    function RetryAfter(const Key: string): Int;
    { Vero se quella chiave ha già contato almeno Max tentativi e il suo tempo non è passato: non
      conta nulla. Per chi conta solo i tentativi falliti e vuole sapere, prima di provare, se è
      già oltre. }
    function Over(const Key: string; Max: Int): Boolean;
    procedure Clear(const Key: string);
    function Count: Int;
    property MaxKeys: Int read FMaxKeys write FMaxKeys;
  end;

implementation

const
  MaxKeyLength = 200;

constructor TPspRateLimiter.Create;
begin
  inherited Create();
  FLock := TPspLock.Create();
  FItems := TOrderedDictionary<string, TPspRateWindow>.Create();
  FMaxKeys := 10000;
end;

function TPspRateLimiter.NowMs: Int64;
begin
  if ClockOverride <> 0 then
    Result := ClockOverride
  else
    Result := InstantNow().ToUnixMillis();
end;

{ Toglie le finestre scadute; se non basta, le più vecchie fino a metà del massimo. }
procedure TPspRateLimiter.Shrink(Now: Int64);
var
  Position, Oldest: Int;
  Window: TPspRateWindow;
begin
  for Position := FItems.Count - 1 downto 0 do
  begin
    Window := FItems.Values[Position];
    if Now - Window.Started >= Window.Span then
      FItems.Remove(FItems.Keys[Position]);
  end;
  while FItems.Count > FMaxKeys div 2 do
  begin
    { il dizionario conserva l'ordine d'inserimento: la più vecchia è fra le prime }
    Oldest := 0;
    for Position := 1 to 15 do
      if (Position < FItems.Count) and (FItems.Values[Position].Started < FItems.Values[Oldest].Started) then
        Oldest := Position;
    FItems.Remove(FItems.Keys[Oldest]);
  end;
end;

function TPspRateLimiter.Hit(const Key: string; Max, Seconds: Int): Boolean;
var
  Window: TPspRateWindow;
  Now: Int64;
  Name: string;
begin
  if (Max < 1) or (Seconds < 1) then
    raise Exception.Create('RateLimit: il massimo e i secondi devono essere almeno 1');
  if Key = '' then
    raise Exception.Create('RateLimit: manca la chiave');
  Name := Copy(Key, 0, MaxKeyLength);
  Now := NowMs();
  FLock.Lock();
  try
    Window := nil;
    if FItems.TryGetValue(Name, Window) and (Now - Window.Started >= Window.Span) then
    begin
      FItems.Remove(Name);
      Window := nil;
    end;
    if Window = nil then
    begin
      if FItems.Count >= FMaxKeys then
        Shrink(Now);
      Window := TPspRateWindow.Create();
      Window.Started := Now;
      Window.Span := Int64(Seconds) * 1000;
      Window.Hits := 0;
      FItems.Add(Name, Window);
    end;
    { oltre il limite non si conta più: il numero non deve crescere senza fine }
    if Window.Hits <= Max then
      Inc(Window.Hits);
    Result := Window.Hits <= Max;
  finally
    FLock.Unlock();
  end;
  if not Result then
    PspCountRateRefusal();
end;

function TPspRateLimiter.RetryAfter(const Key: string): Int;
var
  Window: TPspRateWindow;
  Now: Int64;
begin
  Result := 0;
  Now := NowMs();
  FLock.Lock();
  try
    Window := nil;
    if FItems.TryGetValue(Copy(Key, 0, MaxKeyLength), Window) and (Now - Window.Started < Window.Span) then
      Result := Int((Window.Span - (Now - Window.Started) + 999) div 1000);
  finally
    FLock.Unlock();
  end;
end;

function TPspRateLimiter.Over(const Key: string; Max: Int): Boolean;
var
  Window: TPspRateWindow;
  Now: Int64;
begin
  Result := False;
  Now := NowMs();
  FLock.Lock();
  try
    Window := nil;
    if FItems.TryGetValue(Copy(Key, 0, MaxKeyLength), Window) and (Now - Window.Started < Window.Span) then
      Result := Window.Hits >= Max;
  finally
    FLock.Unlock();
  end;
end;

procedure TPspRateLimiter.Clear(const Key: string);
begin
  FLock.Lock();
  try
    FItems.Remove(Copy(Key, 0, MaxKeyLength));
  finally
    FLock.Unlock();
  end;
end;

function TPspRateLimiter.Count: Int;
begin
  FLock.Lock();
  try
    Result := FItems.Count;
  finally
    FLock.Unlock();
  end;
end;

end.
