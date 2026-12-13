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

uses
  basedb.lock;

type
  { Il blocco è quello della libreria basedb, che ne ha bisogno per le connessioni tenute da parte:
    qui resta il nome con cui lo conosce il motore. }
  TPspLock = class(TDbLock)
  end;

implementation

end.
