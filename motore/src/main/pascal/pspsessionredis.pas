{ Le sessioni in Redis o Valkey (--session-store=redis://…): un hash per sessione, un campo
  per valore, e la scadenza che il server applica da sé. Come funziona davanti è scritto in
  pspsession, TPspSessionBackend. Le connessioni si tengono da parte fra una richiesta e
  l'altra; una ripresa che non risponde più (il server è stato riavviato) si rifà una volta. }
unit pspsessionredis;

interface

uses
  SysUtils, DateUtils, Generics.Collections, psplock, pspredis, pspsession;

type
  TPspRedisSessionBackend = class(TPspSessionBackend)
  private
    FTarget: TPspRedisTarget;
    FIdle: TList<TPspRedis>;
    FLock: TPspLock;
    function Take(out Reused: Boolean): TPspRedis;
    procedure Give(Link: TPspRedis);
    { Operation: 0 HGETALL, 1 scrittura dei campi, 2 DEL, 3 PING, 4 SET NX. }
    function Run(Operation: Int; const Key: string; Keys, Texts, Removed: TList<String>; Seconds: Int64): Boolean;
  public
    { davanti all'identificativo della sessione, nella chiave }
    Prefix: string;
    TimeoutMs: Int;
    { quante connessioni ferme tenere da parte }
    MaxIdle: Int;
    constructor Create(Target: TPspRedisTarget);
    { Prova che il server risponda (e che la parola d'ordine sia giusta). Si chiama all'avvio. }
    procedure Prepare;
    function IdleCount: Int;
    function Load(const Id: string; NowSeconds: Int64; Keys, Texts: TList<String>): Boolean; override;
    procedure Save(const Id: string; Keys, Texts, Removed: TList<String>; ExpiresAt: Int64); override;
    procedure Remove(const Id: string); override;
    { Le scadute le toglie il server: qui non c'è nulla da fare. }
    function Purge(NowSeconds: Int64): Int; override;
    function Claim(const Key: string; ExpiresAt: Int64): Boolean; override;
    procedure Probe; override;
  end;

implementation

constructor TPspRedisSessionBackend.Create(Target: TPspRedisTarget);
begin
  inherited Create();
  FTarget := Target;
  FIdle := TList<TPspRedis>.Create();
  FLock := TPspLock.Create();
  Prefix := 'psp:session:';
  TimeoutMs := 2000;
  MaxIdle := 8;
end;

function TPspRedisSessionBackend.Take(out Reused: Boolean): TPspRedis;
begin
  Result := nil;
  FLock.Lock();
  try
    if FIdle.Count > 0 then
    begin
      Result := FIdle[FIdle.Count - 1];
      FIdle.Delete(FIdle.Count - 1);
    end;
  finally
    FLock.Unlock();
  end;
  Reused := Result <> nil;
  if Result = nil then
    Result := TPspRedis.Create(FTarget, TimeoutMs);
end;

procedure TPspRedisSessionBackend.Give(Link: TPspRedis);
var
  Kept: Boolean;
begin
  Kept := False;
  if not Link.Failed then
  begin
    FLock.Lock();
    try
      if FIdle.Count < MaxIdle then
      begin
        FIdle.Add(Link);
        Kept := True;
      end;
    finally
      FLock.Unlock();
    end;
  end;
  if not Kept then
    Link.Close();
end;

function TPspRedisSessionBackend.IdleCount: Int;
begin
  FLock.Lock();
  try
    Result := FIdle.Count;
  finally
    FLock.Unlock();
  end;
end;

function TPspRedisSessionBackend.Run(Operation: Int; const Key: string; Keys, Texts, Removed: TList<String>; Seconds: Int64): Boolean;
var
  Link: TPspRedis;
  Reused, Done, Again: Boolean;
  Attempt: Int;
begin
  Result := False;
  Done := False;
  Attempt := 0;
  while not Done do
  begin
    Attempt := Attempt + 1;
    Link := Take(Reused);
    Again := False;
    try
      case Operation of
        0:
          begin
            { un secondo tentativo non deve trovare i campi del primo }
            Keys.Clear();
            Texts.Clear();
            Result := Link.HashAll(Key, Keys, Texts);
          end;
        1: Link.HashStore(Key, Keys, Texts, Removed, Seconds);
        2: Result := Link.Delete(Key);
        4: Result := Link.StoreIfAbsent(Key, '1', Seconds);
      else
        Link.Ping();
      end;
      Done := True;
    except
      on E: Exception do
      begin
        Link.Close();
        { una connessione ripresa che non risponde più: si riprova una volta con una nuova }
        Again := Reused and Link.Failed and (Attempt = 1);
        if not Again then
          raise;
      end;
    end;
    if Done then
      Give(Link);
  end;
end;

procedure TPspRedisSessionBackend.Prepare;
begin
  Run(3, '', nil, nil, nil, 0);
end;

procedure TPspRedisSessionBackend.Probe;
begin
  Run(3, '', nil, nil, nil, 0);
end;

function TPspRedisSessionBackend.Load(const Id: string; NowSeconds: Int64; Keys, Texts: TList<String>): Boolean;
begin
  Result := Run(0, Prefix + Id, Keys, Texts, nil, 0);
end;

procedure TPspRedisSessionBackend.Save(const Id: string; Keys, Texts, Removed: TList<String>; ExpiresAt: Int64);
var
  Seconds: Int64;
begin
  { la scadenza arriva come momento: Redis vuole quanti secondi mancano }
  Seconds := ExpiresAt - InstantNow().ToUnixMillis() div 1000;
  if Seconds < 1 then
    Run(2, Prefix + Id, nil, nil, nil, 0)
  else
    Run(1, Prefix + Id, Keys, Texts, Removed, Seconds);
end;

procedure TPspRedisSessionBackend.Remove(const Id: string);
begin
  Run(2, Prefix + Id, nil, nil, nil, 0);
end;

function TPspRedisSessionBackend.Purge(NowSeconds: Int64): Int;
begin
  Result := 0;
end;

function TPspRedisSessionBackend.Claim(const Key: string; ExpiresAt: Int64): Boolean;
var
  Seconds: Int64;
begin
  Seconds := ExpiresAt - InstantNow().ToUnixMillis() div 1000;
  if Seconds < 1 then
    Seconds := 1;
  Result := Run(4, Prefix + 'once:' + Key, nil, nil, nil, Seconds);
end;

end.
