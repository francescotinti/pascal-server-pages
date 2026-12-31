# Difetti di Blaise e come sono aggirati

[English](../en/technical/blaise-defects.md) · **Italiano**

Fa parte di [`TECNICO.md`](../TECNICO.md).

Trovati con la v0.16.2 e segnalati a chi mantiene Blaise (`segnalazione/`: `SEGNALAZIONE.md`, in inglese, con
i programmi che li riproducono; https://github.com/graemeg/blaise/issues/280). Il 2026-12-18 l'autore li ha
dati per corretti tutti e nove. Con la v0.17.0 (riprovati il 2026-12-23) e col commit fissato ora (`742b5a5`, il 2026-12-30) i programmi di `segnalazione/` non li
riproducono più: memoria ferma a due lunghezze, `@Result` compila, `deadline_crash` regge 500 000 richieste
con le scadenze. I rimedi per le perdite di memoria sono stati tolti, ciascuno con la sua misura
(`HISTORY.md`); gli altri sono ancora nel codice, e la lista dice quali. Gli ultimi due difetti della lista
sono nuovi, e non sono segnalati. Le regole per chi scrive codice sono in `BLAISE.md`.

- **Tempi massimi che facevano cadere il programma**: ogni attesa con scadenza (`ReadTimeoutMs`,
  `WriteTimeoutMs`, e il ciclo di accettazione di `TTcpServer`) avviava una fibra d'appoggio, e sotto carico
  su più processori il programma moriva lì (`segnalazione/deadline_crash.pas`). Corretto: i tempi massimi
  sono tornati in `psphttp` come opzione (`--read-timeout`; `PspDefaultReadTimeoutMs` resta 0), provati con
  1,7 milioni di richieste. Tenerli sempre accesi è da decidere: costano 2-3 MB e un assestamento lungo. Il ciclo di accettazione resta il nostro (`TPspHttpListener`): con `TTcpServer.Serve`
  il server regge ma le pagine vanno più piano (`HISTORY.md`, 2026-12-18); da decidere.
- **Funzioni del compilatore che non rilasciavano il testo restituito** (`ReadFile`, `DoubleToStr`,
  `ParamStr`, `GetCurrentDir`, `GetEnvironmentVariable`): corrette, rimedio tolto. `PspReadFile`
  (`psppaths.pas`) ora chiama `ReadFile` (il nome resta: lo usa tutto il motore); i file statici vanno da 79 000 a
  116 000 richieste al secondo e la memoria resta ferma. Non toccati: `DbEnvironment` della libreria `basedb`
  (legge l'ambiente con `getenv`: è un altro progetto) e i numeri reali, che `pspnumber` scrive cifra per
  cifra per avere quelle di Free Pascal, non per il difetto.
- **Memoria per ogni fibra creata**: 154 byte che non tornavano. Corretto (`segnalazione/fiber_leak`: 100 000
  fibre, memoria ferma). Le fibre delle connessioni si riusano ancora: costa meno che crearle.
- **Attesa di un'altra fibra** (`TFiberWaitGroup`) e **`TFiberMutex`**: con la pagina in una fibra
  figlia attesa dalla fibra della connessione, e i depositi protetti da `TFiberMutex`, sotto carico il
  server era caduto e una volta aveva smesso di accettare connessioni. Corretti secondo l'autore; rimessi
  in una copia il 2026-12-18 reggono 8 milioni di richieste, ma le pagine vanno dal 15 al 25% più piano
  (`HISTORY.md`). **Il rimedio resta** (`TPspLock` sul mutex di sistema, la pagina nella fibra della
  connessione, `PulseFiber` che ogni 20 ms risveglia il ciclo di accettazione) finché non si decide. Per
  aspettare altre fibre: `FiberSleep(1)`, non `FiberYield()` né `FiberSleep(0)`.
- **`@Testo[i]` su un parametro `const`**: se il testo ha un altro proprietario viene rilasciato una
  volta di troppo. Per passare un testo a una funzione C: `Pointer(Testo)`.
- **`case Funzione(...) of` su un testo** non rilasciava il valore: corretto, rimedio tolto (`pspmultipart.pas`).
- **`@Result` in una funzione piccola** chiamata più volte da un'altra routine ferma il compilatore
  («register promotion: address taken of promoted register»): il valore passa per una variabile locale. Lo
  stesso con l'indirizzo di un parametro o di una variabile locale.
- **`ListDirectory`** perdeva memoria a ogni chiamata: corretta, rimedio tolto. La cartella dei file caricati
  si legge con lei (`PspListUploads` in `pspupload.pas`): via le dichiarazioni di libc e la posizione del nome
  nella `struct dirent`, che valeva solo per Linux a 64 bit.
- **`THttpFiberServer`** (non lo usiamo): con la v0.16.2 mandava intestazioni e corpo in due invii, con 40 ms
  di attesa sulle connessioni persistenti; rispondeva `keep-alive` a HTTP/1.0; non leggeva il corpo delle
  richieste; la memoria cresceva a ogni connessione. **Corretti tutti e quattro**, misurato il 2026-12-19 col
  commit fissato (`e23fa5c0`) e col ramo principale (`41d4d504`): 0,025 ms a richiesta su una connessione
  tenuta; a HTTP/1.0 risponde `Connection: close` e chiude (`keep-alive` solo se chiesto); il corpo arriva
  al gestore (provati 19 byte, 100 000 byte, due `POST` sulla stessa connessione); memoria ferma fra 6,2 e
  6,8 MB in 600 000 connessioni. Lo stesso con l'esempio dell'autore aggiornato (`1df5a4f`). Programma e
  misure in `~/.cache/psp/prova-http-41d4d504`.
- **Ricompilazione a pezzi e metodi `abstract`** (nuovo: c'è da `22dca1fc`; con `c8999ceb` il programma
  partiva lo stesso). Una classe che non ridefinisce un metodo `abstract` ereditato da una classe di un'altra
  unità, quando la sua unità viene ricompilata e quella della classe base no, chiede al collegamento il nome
  del metodo senza corpo: il programma non parte («symbol lookup error: undefined symbol»). Una build da zero
  va bene. Capitava con `TPageObject` e `TPspBeanObject`, che lasciano a chi deriva `HasMember` e `Invoke`
  di `TPspHostObject`: per questo quei due metodi hanno un corpo che solleva un'eccezione invece di
  `abstract`, e `build.sh` controlla che a nessun programma manchi un nome (se capita: `./build.sh clean`
  e poi `./build.sh`). Provato cambiando l'interfaccia di otto unità, una alla volta: 200 test ogni volta.
  Il programma minimo (quattro file) è stato inviato all'autore il 2026-12-19, nella risposta alla issue 280;
  **c'è ancora** col ramo principale di quel giorno (`41d4d504`).
- **Blocchi di memoria sopra i 2 KB** (non segnalato): sopra i 2048 byte (`LARGE_THRESHOLD` in
  `runtime.mem.pas`) ogni blocco o testo è una zona sua presa con `mmap`. C'è una cache per thread, ma manca
  il colpo in due casi: guarda solo l'ultimo blocco liberato, e se è più piccolo di quello chiesto lo butta
  (`munmap`) e ne prende uno nuovo; e un blocco liberato da un thread diverso da quello che l'ha preso (una
  fibra che si è spostata) non entra in cache. In più `TTcpConn.Read` prende un blocco a ogni lettura e lo
  ricopia un byte alla volta (`BytesToString`). Rimedio nostro in `psphttp`: il lettore delle richieste
  (`POST` di 20 KB da 15 500 a 62 000 al secondo). **Sulle pagine pesa poco**: una `mmap` e una `munmap` per
  richiesta sopra i 2 KB di HTML, il 2-4% del tempo.
- **Conteggio dei riferimenti fra thread** (non segnalato): sotto carico le pagine passano il tempo in
  `_AtomicAddInt32` e `_AtomicSubInt32` (testi e oggetti condivisi fra le richieste, a cominciare dall'albero
  compilato) e, per gli oggetti, nel blocco di `_WeakZeroSlots`. Una pagina di 30 KB fa 1 345 richieste al
  secondo con un thread e 5 990 con 24; la pagina iniziale della bottega 443 con uno e 3 320 con 24.
  **Con molti thread la velocità dipende da dove il linker mette `WeakMutex`**: lo stesso sorgente fa 3 340 o
  2 370 al secondo secondo che l'indirizzo (`nm PROGRAMMA | grep " V WeakMutex"`) modulo 64 dia 48 oppure no, e
  la posizione cambia a ogni modifica del programma. Con 1 e 4 thread non conta. Due misure si confrontano
  solo a parità di posizione. **Misurato con Blaise di prima della v0.17.0**: da quella versione `WeakMutex`
  non c'è più (una tabella a strisce, e chi non ha riferimenti deboli non prende nessun lucchetto: creare e
  liberare un oggetto costa 49 ns con un thread e 64 con sedici, il 2026-12-25); la differenza fra due build
  non è stata rimisurata.
- **Statistiche di memoria di SQLite: spente** dalla libreria `basedb` all'avvio del programma
  (`sqlite3_config(SQLITE_CONFIG_MEMSTATUS, 0)`). Accese, ogni blocco che SQLite prende o lascia passa per un
  solo mutex, ed è lì che i thread facevano la coda: la pagina iniziale della bottega con 24 thread è passata
  da 1 030 a 1 680 richieste al secondo (con 4 da 1 160 a 1 220, con uno uguale). `sqlite3_memory_used`
  risponde 0 e un tetto morbido di memoria non ha effetto: il motore non li usa.
- **La classe di un oggetto del sito si trova senza costruire testi** (`TPspBeanRegistry.FindClass`): due
  dizionari riempiti all'avvio, per nome com'è scritto e per nome in minuscolo, poi solo letti. Prima ogni
  ricerca metteva in minuscolo il nome di ogni classe registrata, e ogni testo nuovo è memoria presa e
  lasciata: la pagina iniziale della bottega è passata da 350 a 443 richieste al secondo con un thread, da
  1 218 a 1 646 con 4, da 1 783 a 3 322 con 24.
- Dentro un programma Blaise `/proc/self/status` si legge vuoto: la memoria si misura da fuori
  (`/usr/bin/time -f %M`, o `/proc/PID/status` col PID del programma). Gli oggetti di Blaise non passano per
  `malloc`: un tracciatore precaricato vede solo le librerie C.

Il dialetto (stringhe contate da 0, `Pos` che dà −1, nomi che mancano, cose da non usare) è in `BLAISE.md`.
- **Nomi di un'enumerazione chiesti da un'unità col punto nel nome** (trovato il 2026-12-30; **corretto nel Blaise
  che usiamo ora**, `742b5a5`: i due programmi danno l'uscita giusta; non segnalato. Il rimedio è stato tolto
  (il generatore non rifiuta più un'unità col punto; due test chiedono i nomi da un'unità così);
  programmi in `~/.cache/psp/segnalazione-enum`): `TTipo.NameOf` e `TTipo.TryFromName` (ADR-0143) chiamati da
  un'unità come `dot.user`: alla seconda chiamata la compilazione si ferma («Undeclared function 'user_0'»);
  con una sola chiamata per funzione compila, ma i nomi escono sbagliati e il programma cade con un errore di
  segmento. La stessa unità senza punto (`dotuser`) dà i valori giusti. Con un Blaise più vecchio di quel commit i
  nomi si chiedono solo da unità senza punto.
- **Nomi di un'enumerazione chiesti da due unità** (trovato il 2026-12-31 col Blaise `742b5a5`, non segnalato;
  programmi in `~/.cache/psp/prova-enumname`: `shades`, `firstuser`, `seconduser`, `both`): se due unità chiedono
  `TTipo.NameOf` della stessa enumerazione e la seconda non usa la prima, la compilazione si ferma sulla seconda
  («No matching overload for '__enumname.firstuser.n0' with 1 argument(s)»). Nella bottega è successo a
  `summaryservice` (lo chiede già `adminordinicontroller`). Rimedio: il nome scritto come testo (`'demo'`), o
  una funzione sola, in un'unità che tutte usano, che chiede il nome.
- **`Halt` da dentro lo scheduler delle fibre** (trovato il 2026-12-23, non segnalato): `Halt` rilascia le
  variabili globali del programma e poi chiama `exit()`, che fa liberare al thread la sua memoria, mentre
  gli altri thread dello scheduler girano ancora e interrogano il reattore. Una volta ogni tanto il server
  finiva l'arresto ordinato con un errore di segmento (esito 139) invece che con 0: 6 arresti su 80 in
  una build, nessuno su 160 in quella di prima (dipende da come il linker dispone il programma). Rimedio:
  `psphttp` finito l'arresto (sessioni salvate, registri scritti e chiusi) esce con `_exit`, senza
  smontare nulla: 100 arresti su 100 con esito 0. Con Blaise 0.17.0 anche `Halt` ha dato 100 arresti su 100: non prova che sia corretto (dipende dalla
  disposizione), quindi il rimedio resta.
