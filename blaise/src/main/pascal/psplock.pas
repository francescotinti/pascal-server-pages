{ Un blocco per i dati condivisi fra le richieste, sopra il mutex del sistema.

  Non si usa TFiberMutex della libreria: la sua attesa si fida di un solo risveglio, e un
  risveglio arrivato in ritardo da un'altra attesa (Blaise 0.17.0-SNAPSHOT ne produce: vedi il README)
  fa credere a due fibre di avere il blocco insieme. Qui chi aspetta ferma il suo thread, per il
  tempo breve di un'operazione su un dizionario.

  Regola: fra Lock e Unlock non si fa nulla che sospenda la fibra (rete, FiberSleep). Una fibra
  sospesa riparte su un altro thread, e il mutex va rilasciato dal thread che l'ha preso.
  L'esecuzione di una pagina non sospende mai. }
unit psplock;

interface

type
  TPspLock = class
  private
    { lo spazio di un pthread_mutex_t: 40 byte su Linux x86_64, qui 64 }
    FMutex: array[0..7] of Int64;
  public
    constructor Create;
    destructor Destroy; override;
    procedure Lock;
    procedure Unlock;
  end;

implementation

function pthread_mutex_init(Mutex, Attributes: Pointer): Int32; external name 'pthread_mutex_init';
function pthread_mutex_destroy(Mutex: Pointer): Int32; external name 'pthread_mutex_destroy';
function pthread_mutex_lock(Mutex: Pointer): Int32; external name 'pthread_mutex_lock';
function pthread_mutex_unlock(Mutex: Pointer): Int32; external name 'pthread_mutex_unlock';

constructor TPspLock.Create;
begin
  inherited Create();
  pthread_mutex_init(@FMutex[0], nil);
end;

destructor TPspLock.Destroy;
begin
  pthread_mutex_destroy(@FMutex[0]);
  inherited Destroy();
end;

procedure TPspLock.Lock;
begin
  pthread_mutex_lock(@FMutex[0]);
end;

procedure TPspLock.Unlock;
begin
  pthread_mutex_unlock(@FMutex[0]);
end;

end.
