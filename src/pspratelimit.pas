unit pspratelimit;

{ Un contatore di tentativi per chiave, in memoria: «al più Max volte in Seconds secondi».

    if not Limiter.Hit('accesso:' + Indirizzo, 5, 300) then …troppi tentativi…
    Limiter.Clear('accesso:' + Indirizzo);        // dopo un accesso riuscito

  Finestra fissa: il conto riparte Seconds secondi dopo il primo tentativo. Vive nel processo:
  un riavvio lo azzera, e più processi dietro lo stesso proxy contano ognuno per sé. Tiene al
  più MaxKeys chiavi: oltre, toglie le scadute e poi le più vecchie, così chi inventa chiavi non
  consuma memoria (il prezzo: sotto quella pressione i conti più vecchi si perdono). }

{$mode objfpc}{$H+}

interface

uses
  SysUtils, Classes, SyncObjs, Contnrs;

type
  TPspRateLimiter = class
  private
    FLock: TCriticalSection;
    FItems: TFPHashObjectList;
    FMaxKeys: Integer;
    function NowMs: QWord;
    procedure Shrink(Now: QWord);
  public
    { Per i test: se diverso da zero è l'ora, in millisecondi, al posto dell'orologio. }
    ClockOverride: QWord;
    constructor Create;
    destructor Destroy; override;
    { Conta un tentativo. Vero se è ancora entro il limite, falso se è uno di troppo. }
    function Hit(const Key: string; Max, Seconds: Integer): Boolean;
    { Quanti secondi mancano perché quella chiave riparta da zero (0 se non è contata). }
    function RetryAfter(const Key: string): Integer;
    procedure Clear(const Key: string);
    function Count: Integer;
    property MaxKeys: Integer read FMaxKeys write FMaxKeys;
  end;

implementation

const
  MaxKeyLength = 200;

type
  TWindow = class
    Started, Length: QWord;
    Hits: Integer;
  end;

constructor TPspRateLimiter.Create;
begin
  FLock := TCriticalSection.Create;
  FItems := TFPHashObjectList.Create(True);
  FMaxKeys := 10000;
end;

destructor TPspRateLimiter.Destroy;
begin
  FItems.Free;
  FLock.Free;
  inherited;
end;

function TPspRateLimiter.NowMs: QWord;
begin
  if ClockOverride <> 0 then
    Result := ClockOverride
  else
    Result := GetTickCount64;
end;

{ Toglie le finestre scadute; se non basta, la metà più vecchia. }
procedure TPspRateLimiter.Shrink(Now: QWord);
var
  Position: Integer;
  Window: TWindow;
  Oldest: QWord;
begin
  for Position := FItems.Count - 1 downto 0 do
  begin
    Window := TWindow(FItems[Position]);
    if Now - Window.Started >= Window.Length then
      FItems.Delete(Position);
  end;
  while FItems.Count > FMaxKeys div 2 do
  begin
    { la lista conserva l'ordine d'inserimento: la più vecchia è in testa, a meno di finestre
      ripartite; si cerca comunque la più vecchia fra le prime }
    Oldest := 0;
    for Position := 1 to 15 do
      if (Position < FItems.Count) and (TWindow(FItems[Position]).Started < TWindow(FItems[Oldest]).Started) then
        Oldest := Position;
    FItems.Delete(Oldest);
  end;
end;

function TPspRateLimiter.Hit(const Key: string; Max, Seconds: Integer): Boolean;
var
  Window: TWindow;
  Now: QWord;
  Name: string;
begin
  if (Max < 1) or (Seconds < 1) then
    raise Exception.Create('RateLimit: il massimo e i secondi devono essere almeno 1');
  if Key = '' then
    raise Exception.Create('RateLimit: manca la chiave');
  Name := Copy(Key, 1, MaxKeyLength);
  Now := NowMs;
  FLock.Acquire;
  try
    Window := TWindow(FItems.Find(Name));
    if (Window <> nil) and (Now - Window.Started >= Window.Length) then
    begin
      FItems.Remove(Window);
      Window := nil;
    end;
    if Window = nil then
    begin
      if FItems.Count >= FMaxKeys then
        Shrink(Now);
      Window := TWindow.Create;
      Window.Started := Now;
      Window.Length := QWord(Seconds) * 1000;
      FItems.Add(Name, Window);
    end;
    { oltre il limite non si conta più: il numero non deve crescere senza fine }
    if Window.Hits <= Max then
      Inc(Window.Hits);
    Result := Window.Hits <= Max;
  finally
    FLock.Release;
  end;
end;

function TPspRateLimiter.RetryAfter(const Key: string): Integer;
var
  Window: TWindow;
  Now: QWord;
begin
  Result := 0;
  Now := NowMs;
  FLock.Acquire;
  try
    Window := TWindow(FItems.Find(Copy(Key, 1, MaxKeyLength)));
    if (Window <> nil) and (Now - Window.Started < Window.Length) then
      Result := (Window.Length - (Now - Window.Started) + 999) div 1000;
  finally
    FLock.Release;
  end;
end;

procedure TPspRateLimiter.Clear(const Key: string);
var
  Window: TObject;
begin
  FLock.Acquire;
  try
    Window := FItems.Find(Copy(Key, 1, MaxKeyLength));
    if Window <> nil then
      FItems.Remove(Window);
  finally
    FLock.Release;
  end;
end;

function TPspRateLimiter.Count: Integer;
begin
  FLock.Acquire;
  try
    Result := FItems.Count;
  finally
    FLock.Release;
  end;
end;

end.
