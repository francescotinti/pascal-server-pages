# Da decidere dall'utente

Le scelte aperte, ciò che non è stato provato e l'elenco per chi mantiene il plugin Active Mind. Ciò che si fa
dopo e ciò che aspetta una risposta da fuori sono in [`NEXT_SESSION.md`](NEXT_SESSION.md).

## Server e motore

- **Un cookie che non è UTF-8** (2027-01-01, scelta dell'assistente da confermare): il motore risponde 400 come per
  il resto della richiesta; chi ha nel browser un cookie così (di un altro programma sullo stesso dominio)
  riceve 400 a ogni pagina finché non lo cancella. L'alternativa: ignorare quel cookie e servire la pagina.
- **Barra in fondo agli indirizzi**: per il dispatcher `/admin/` non è `/admin` (404). Nella bottega lo
  rimanda `TAdminGuard`, solo per `/admin/`; farlo valere per ogni indirizzo è un cambio nel motore.
- **Arresto** (M2): servire la richiesta arrivata su una connessione aperta e chiuderla, invece del 503 (una
  riga in `psphttp.pas`).
- **Tempi massimi sempre accesi** (`PspDefaultReadTimeoutMs` a 75 000): reggono il carico, ma quattro
  verifiche di memoria su otto andrebbero misurate a regime (`HISTORY.md`, 2026-12-18).
- `TTcpServer.Serve`, `TFiberMutex`, `TFiberWaitGroup` al posto dei nostri: provati, le pagine vanno dal 15
  al 25% più piano.
- **SQLite sotto scritture continue**: WAL con `synchronous=NORMAL`, oppure una coda delle scritture nel
  processo. Dopo il rimedio del 2026-12-25 (`pspdb` legge una riga avanti) vanno rimisurate le 300 scritture
  a 30 alla volta e lo scheletro su disco.
- Prestazioni, in ordine di guadagno: il conteggio dei riferimenti fra thread (di Blaise); la `fstatat64` a
  richiesta senza `--dev`. Il guadagno di «FindClass» va rimisurato a parità di posizione di `WeakMutex`.
- Memoria per pagina: un conto complessivo oltre il tetto di 8 MB a testo. `Response.Flush` e il limite di
  tempo per pagina: «se servirà».
- **Memoria con PostgreSQL e MySQL sotto carico** (misurato il 2026-12-28, programma senza modifiche, pagina
  dei messaggi puntata sul server, 20 richieste insieme, 24 thread): PostgreSQL da 33,5 a 43,3 MB in 1,8
  milioni di richieste e saliva ancora; MariaDB da 25,9 a 28,5 MB, quasi ferma. Non è una perdita (la
  memoria viva delle librerie C resta identica al byte): è memoria che `malloc` trattiene nelle arene
  dei thread; con `MALLOC_ARENA_MAX=1` si ferma a 34,0 MB, con 4 a 35,7. Nessuna verifica automatica la
  guarda (quella del server usa solo SQLite). Da decidere: una nota per chi installa
  (`MALLOC_ARENA_MAX` nel servizio), una verifica sui server, o niente. Non misurato: a quante richieste
  si ferma con le arene predefinite; MySQL 8.
- Rimedi rimasti per i difetti di Blaise (`doc/tecnico/blaise-difetti.md`): toglierli uno alla volta misurando;
  `InstallBlaiseTlsProvider` per la posta.
- Quarto plugin `pasbuild linkcheck` per il controllo finale di `build.sh`; le build in parallelo (`-T`).

- **Verifica di memoria dei caricamenti** (`server.livetests.pas`, soglia 3 000 kB): su 40 giri misurati
  il 2026-12-25 la crescita sta quasi sempre sotto 800 kB ma arriva a 2 000, e una volta è stata 3 416
  (prova fallita, passata al giro dopo). Uguale prima e dopo l'ORM. Il 2026-12-26 è fallita di nuovo
  (+4 536 kB); altri venti giri per parte, prima e dopo H1: stessa mediana (400 kB), massimi 1 408 e
  2 424. Fallisce circa una volta su quaranta e blocca il giro di controllo. Da decidere: lasciarla
  così, alzare la soglia, o misurare a regime (`HISTORY.md`, tappe O2 e H1c). Dal 2026-12-26 ogni giro
  delle prove scrive le sue misure di memoria in `~/.cache/psp/memory-checks.log` (`tools/livetest.sh`:
  data, commit, esito, crescita): la decisione si prende su quello storico (utente, 2026-12-26).

## Cache HTTP

- La versione di `Server.Asset` è dimensione e data del file: con più macchine servirebbe l'impronta del
  contenuto (un cambio dentro `AssetAddress`).
- Nessun sito d'esempio usa `NotModified`, `<etag>` o `<cache>`; scheletro ed emporio non usano
  `Server.Asset`; nelle pagine senza controller non c'è `Response.NotModified`.

## Lavori in sottofondo

- Le righe fallite della coda restano finché qualcuno non le toglie da `/admin/lavori`.
- Scelte mie da confermare: 5 tentativi (8 per una lettera), attese da 30 secondi a un'ora, 32 KB al lavoro.
- Se serve: `Server.SendMailLater` nelle pagine senza controller; `DeleteUpload` da un lavoro (pulizia delle
  foto); la pulizia dei valori monouso (una funzione nuova di `authdb`).

## Sicurezza e accesso

- Bottega: quando la console del browser è pulita, `csp-report-only` diventa `csp` in `context.xml` (e
  l'attesa in `bottega.livetests.pas`); `www/contatto.psp` dell'utente perderebbe il suo stile in linea.
- Secondo fattore: il segreto è nella base in chiaro (cifrarlo con una chiave del server?); «ricorda questo
  dispositivo»; una colonna nell'elenco degli utenti.
- OpenID Connect: ES256; l'uscita presso il fornitore; i fornitori dichiarati nel file del sito; l'utente
  legato a emittente e `sub` invece che alla posta; un utente senza parola d'ordine; più fornitori.
- Il token dei moduli che vale un invio solo (`OnceToken`) nella conferma dell'ordine della bottega.
- Un segreto condiviso per `PSPCSRF` fra più programmi; TLS verso Redis; la tabella `recuperi` da togliere
  con una migrazione.
- L'area `/admin` della bottega resta sotto `TAdminGuard` e non sotto `<protect>`: da rivedere.
- I limiti di `TPspAuth` (`MaxPerAddress`…) si cambiano nel costruttore, non dal file del sito.

## Validazione e moduli

- L'elenco dei domini di primo livello (copia del 2026-12-23): ogni quanto rifarlo, e se dalla CI.
- I formati predefiniti (date `2026-12-25`, numeri con virgola o punto): se devono diventare quelli italiani.
- Gli errori campo per campo dentro il «problema» JSON (`Unprocessable`).
- I circuiti delle carte (scritti a memoria, senza Maestro, UnionPay, Mir): da verificare prima di una cassa.
- `required` nelle caselle (il testo del rifiuto è del browser); la voce vuota in cima agli elenchi a scelta.
- Non fatto: riempire il modulo da un oggetto (l'inverso di `CopyTo`); regole che guardano due campi.
- Classe e file del sito in disaccordo: vince il file, campo per campo (scelta mia).

## Posta

- Provare il relay all'avvio, o un comando che spedisce una lettera di prova.
- Il nome del mittente (`--mail-from-name`); l'HTML nella conferma dell'ordine; le immagini in linea.
- Un oggetto `Mail` al posto di «si prepara e poi `SendMail`».

## Registri

- Il motivo di un file dei registri sbagliato esce in inglese (dare alla libreria le parti?); lo stesso per
  i testi del riassunto dell'appender SMTP.
- `--log` dietro una coda; i formati di Loki e di Elasticsearch `_bulk`; un certificato del cliente.
- La pagina dei logger e quella degli errori nello scheletro e nelle pagine senza controller.
- Che cos'altro merita una riga nella bottega (ingressi, rifiuti, posta non partita); `Log` nei passi di
  migrazione.
- `logkit` e `authdb` non hanno una CI loro.

## Dati, librerie, migrazioni

- **PostgreSQL senza `sslmode` nell'indirizzo** (trovato il 2026-12-28): `libpq` sceglie da sé
  «prefer», e se il server offre il TLS la connessione è cifrata anche sulla stessa macchina: sulle
  tre letture di prova costa il 20% (3 085 ms contro 2 520). Ora è scritto in `tecnico/dati.md`. Da
  decidere: se far valere `disable` quando l'host è locale.

- Registro PasBuild per `basedb`, `migrationsdb`, `authdb` (`pasbuild publish`): solo con l'OK dell'utente.
- `basedb`: tempo massimo di SQLite per istruzione anche nelle pagine; numeri in due copie; `pspdao` nella
  libreria; il motore pubblicato come libreria.
- Migrazioni: l'impronta di un passo compilato; il blocco fra due programmi che partono insieme; emporio e
  negozio sulle migrazioni.
- **La bottega su PostgreSQL, MySQL e MariaDB** (2027-01-01; scelte dell'assistente, da confermare): tre
  cartelle con lo schema intero (`migrazioni`, `migrazioni-postgres`, `migrazioni-mysql`), una sola per MySQL e
  MariaDB; date in colonne `date` e `timestamp`/`datetime` con l'ora del posto, solo `app_logs.logged_at` in ora
  universale; su MySQL testi `utf8mb4_bin`, che distinguono maiuscole e accenti come SQLite. I dati di una base
  SQLite non si portano di là. Ogni cambio dello schema va scritto tre volte.
- Foto della bottega: una foto nuova può prendere il numero di una tolta (`autoincrement` con una
  migrazione?).
- I README di `migrationsdb`, `authdb` e `logkit` non sono stati riletti dall'utente.
- Certificati client verso la base; basi in sola lettura.

## ORM

- Un campo `private` senza `property` non si conserva. `Convert` si dichiara solo nel metodo `Mapping`, non nel
  file del sito. Nessun sito d'esempio usa il Boolean come due testi.
- L'avviso con `--dev` per i cambi non scritti a fine richiesta (logger `psp.orm`) non ha una prova
  automatica: nessun sito d'esempio lascia cambi non scritti.

- **Versioni** (H4a): per un oggetto seguito vale la versione letta dalla sessione, come in Hibernate
  (nota del 2026-12-26: la prima stesura faceva valere il numero nell'oggetto; corretta prima del
  commit del motore). `Delete(chiave)` non chiede la versione. Nella bottega ha la versione solo la
  categoria; chi salva una scheda vecchia vede il rifiuto e deve riaprirla (non c'è «mostrami che
  cosa è cambiato»). Uno spostamento nel menu fa salire la versione: una scheda aperta prima è
  vecchia anche se nome e indirizzo non sono cambiati.
- **Etichette della bottega** (H4c): si scrivono come testo separato da virgole nel modulo del prodotto;
  un'etichetta rimasta senza prodotti resta nella tabella (la sua pagina dà 404). Nella base del browser la migrazione 017 ha messo due etichette
  di prova sui prodotti 1 e 2.
- **Lunghezze e vincoli nella mappatura** (H6d, 2027-01-01; scelte dell'assistente, da confermare): valgono
  solo per lo schema e la bozza, l'ORM non controlla prima di scrivere (in Hibernate `nullable = false` è
  controllato anche prima); le chiavi esterne sono a richiesta (`ForeignKey`, `foreign-key="true"`), mentre
  Hibernate le crea sempre; senza `on delete`; su MySQL un testo `unique` senza lunghezza è
  `varchar(190)`; su SQLite la lunghezza è solo scritta; nella bozza `not null` su una colonna aggiunta è
  un commento in inglese; nel file del sito `false` non toglie ciò che dice la classe, `<version>` e
  `<column>` non hanno gli attributi, `<id>` non ha `unique`; un legame riscritto nel file perde la chiave
  esterna detta dalla classe (come la cascata). Fuori: valori predefiniti, indici dichiarati, `unique` su
  più colonne, precisione dei numeri. Le lunghezze della mappatura e il `max-length` delle regole dei
  moduli (`Rules`) si dichiarano in due posti, senza che l'uno sappia dell'altro.
- **Vincoli della bottega** (2027-01-01): chiesti dall'utente, messi con le migrazioni 018 e 019 e dichiarati
  nella mappatura. Scelte dell'assistente: senza `on delete`; `ordini.paese` senza chiave esterna; su una base
  piena il passo 018 riempie tre colonne con 0 e per il resto ferma l'avvio senza cancellare. Da sapere: la
  bozza di `--schema` scrive `bigint` dove le tabelle della bottega hanno `integer` (una tabella presa dalla
  bozza va corretta prima di legarla); chi rifà su SQLite una tabella nominata da altre deve rifare anche i figli.
- **La bozza su MySQL non dice l'ordinamento** (trovato il 2027-01-01): `create table … default charset=utf8mb4`
  senza `collate`; con quello predefinito del server un `unique` considera uguali «Regalo» e «regalo». Le
  tabelle della bottega sono `utf8mb4_bin`. Sarebbe una scelta nella libreria (un ordinamento dichiarato, o
  `utf8mb4_bin` sempre).
- **Costo rimasto dell'ORM nel negozio** (profilo con PDR del 2026-12-28, `HISTORY.md`): resta, non approvato,
  il conteggio dei riferimenti, che è di Blaise. La query dei più venduti porta i numeri dei prodotti nel testo
  (`in (3, 17, …)`): ogni insieme diverso è un testo diverso fra i 512 che la libreria tiene.
- **Connessioni SQLite tenute** (S0): le verifiche di memoria della prova del server girano con un'arena sola
  di `malloc`; con le arene predefinite il livello sale a gradini (non misurato fin dove). Non misurato:
  quanto vale S0 da sola in velocità.
- **Chiavi**: una colonna sola, intera o di testo (la dà sempre il programma: niente UUID); le composte no. Non
  misurata la velocità del checkout dopo K4.
- **Scritture degli ordini** (O2), da sapere: dentro la transazione la riga dell'ordine nasce con
  `Persist` (serve il numero per il codice), righe e codice si scrivono alla conferma; le giacenze
  scendono con la update scritta prima di tutto, alle spalle della sessione (il carrello legge i
  prodotti con la classe di sola lettura, quindi nessun oggetto seguito resta vecchio).
  `CambiaStato` legge e poi scrive, fuori da una transazione, e gli ordini non hanno versione: due
  cambi insieme, vince l'ultimo (prima era una update sola, stesso esito).
- **Ordini** (O1), da sapere: alla vista l'ordine arriva dentro `TRicevuta` (il contenitore
  previsto dalla scelta 4, come `TScheda` per il prodotto): le viste lo prendono con
  `Ordine := Ricevuta.Ordine`, sulla riga della dichiarazione (su una riga sua lascia un a capo
  nella pagina). Una classe usata come tipo in una vista va dichiarata con `<class>` nel file del
  sito. Il nome del paese viene dal legame `Nazione` (K4). `Destinatario` e
  `Recapito` sono calcolati dalla classe.
- **Scritture dei prodotti** (P4, T1), da sapere: `Crea` e `Aggiorna` sono ognuna una transazione
  (T1); l'annullamento del salvataggio e della creazione dall'area è provato dalla bottega (2026-12-30); `RiscriviIndirizzi` resta una
  update scritta e poi svuota la sessione (ciò che la richiesta aveva letto non è più seguito).
  L'oggetto che il controller ha in mano è quello che il DAO cambia: chi confronta «com'era» con
  «com'è» deve ricordarselo prima di salvare (`EraInVendita` in `TAdminProdottiController.Salva`).
  `Indirizzo` è ora di sola lettura (calcolato); la colonna è `IndirizzoScritto`, non mostrata.
- **Letture dei prodotti** (P3), da sapere: `PiuVenduti` è SQL scritto solo per contare le vendite
  (dà i numeri dei prodotti); i prodotti li legge poi una query dell'ORM, tutti insieme (nel piano
  restava tutto SQL: scostamento riferito all'utente, che ha detto di procedere). Costo rimasto
  rispetto all'SQL scritto (richieste al secondo senza `--dev`, 1 e 24 connessioni): home −14% e
  −4%, categoria −4% e pari, prodotto −9% e −7%. Il carrello legge i prodotti uno alla volta
  (`Get`). Programmi e base della misura in `~/.cache/psp/misure-p3` (si possono buttare).
- **Ciò che la libreria tiene da parte**: non c'è una prova automatica che i piani condivisi reggano molti
  thread, oltre alle prove sotto carico dei siti.
- **Proprietà calcolate** (P1): il testo di una formula non è controllato all'avvio (un errore di SQL esce
  alla prima lettura). Non misurato quanto costa cercare i parametri in ogni istruzione.
- **Confronto e bozza** (H6b, H6c): non misurato quanto costa la lettura a vuoto per tabella a ogni avvio con
  centinaia di classi. Non provato: una chiave che manca in una tabella che c'è (`add column … primary key`
  in SQLite non vale).
- **Linguaggio di query verso HQL** (L1–L5, 2027-01-01, chiesto dall'utente; confronto e piano in
  `~/.cache/psp/hql/confronto-hql.md`). Scelte dell'assistente, da confermare:
  - **i criteri del DAO restano `left join`** (`WhereText('Categoria.Nome', …)`, `OrderBy`, ricerca per esempio),
    mentre nel linguaggio di query il percorso col punto è dal 2027-01-01 una `inner join` come in HQL (deciso
    dall'utente). Lo stesso percorso dà quindi risultati diversi secondo come lo si scrive; in Hibernate anche i
    criteri usano la join interna. Uniformarli è una tappa nella libreria, con l'elenco dell'area della bottega da
    rivedere (ordina per categoria, e i prodotti senza categoria devono restare);
  - `/` fra due interi è intera su tutte le basi (HQL fa come la base); `like` resta come la base, con `ilike`;
    senza `nulls first/last` l'ordine dei NULL è quello della base;
  - dopo un `update` o `delete` in blocco la sessione dimentica gli oggetti di quella tabella (Hibernate li
    lascia com'erano); fuori da una transazione, con cambi non scritti, è un errore;
  - una query con nome può essere un `update` o un `delete`;
  - `SetMax` e `SetFirst` vincono su `limit` e `offset` scritti nel testo; `intersect` accanto a `union` vuole
    le parentesi.
  Fuori, da decidere se farle: tabelle derivate e CTE (L6, grande), funzioni finestra (L7); `insert … select`;
  i nomi delle enumerazioni nel testo. Non conviene: `select new`, `full join`, `lateral`, i parametri `?`.
  Un oggetto vale la sua chiave; un parametro confrontato con un oggetto è la chiave (scelte di A2).
- **Un prodotto senza categoria nella bottega** (trovato il 2027-01-01, letto nel codice e non provato): compare in
  `/admin/prodotti` ma la sua scheda non si apre, perché `TProdottoDao.Da` usa `join fetch` (interna) e
  `PerAmministrazione` dà `nil`: l'area non può ridargli una categoria. Manca da `/listino` e da
  `/api/prodotti`, ma `Quanti()` lo conta. Rimedio proposto: `left join fetch` per l'area; per il negozio
  decidere se mostrarlo o non contarlo.
- **Prova instabile: `HealthAndStatus`** (visto una volta il 2027-01-01): `FreePort` di `testclient` apre e chiude
  una porta, e due chiamate di seguito possono dare la stessa: la prova la chiede per `--status-port` e subito
  dopo il sito ne prende una sua. Rimedio proposto: tenere da parte le porte già date in quel programma. Non
  corretto.
- **SQLite, `:Name` e `:name`** (trovato il 2027-01-01 in `basedb`): nella stessa istruzione sono due parametri, e
  il secondo resta NULL senza errore; sui server sono uno solo. Non corretto.
- **Non misurato dopo L1–L5**: la velocità delle pagine della bottega; un insieme (`union`) si traduce due volte.
- **Pagina dell'etichetta** (H5d): `/etichetta/nome` non ha pagine né ordinamenti (i prodotti arrivano
  in una lettura sola, nell'ordine dei numeri: P5), non è nella mappa del sito e
  non c'è un elenco di tutte le etichette. Nessuna pagina del sito usa `CreateQuery` da una vista:
  il linguaggio è dei DAO, non delle pagine.
- **Riepilogo delle vendite** (`/admin/riepilogo`, 2026-12-31; scritto da un agente, scelte da confermare):
  l'ordine dimostrativo non conta, né fra gli ordini per stato né come vendita (ha una riga per ogni prodotto
  di partenza: contandolo i «mai venduti» sarebbero quasi nessuno); un ordine annullato conta come vendita;
  i prodotti fuori vendita sono compresi fra quelli per categoria e fra i mai venduti; lo stato è mostrato
  col testo della colonna; lo vede il ruolo `ordini` (e l'amministratore). `ordini_righe.prodotto_id` non ha
  un indice: coi dati dimostrativi la pagina risponde in un millisecondo, con molti ordini il `not exists`
  potrebbe volerlo (una migrazione nuova: non aggiunta). Su PostgreSQL, MariaDB e MySQL provata a mano il
  2027-01-01 con le migrazioni del sito: pagina identica a SQLite. La prova non tenta una
  scrittura dentro il metodo di sola lettura (il rifiuto è provato dai test del motore).
- **`Need`** (H4d): è una chiamata esplicita, non un proxy: chi tocca un legame senza chiederlo trova
  `nil` o una lista vuota, senza errore. Il gruppo è tutta la ricerca, senza un tetto (`@BatchSize`):
  su una ricerca di migliaia di oggetti carica per tutti. Vale nella sessione di una richiesta; nella
  bottega nessuna pagina lo usa dentro un ciclo (lì c'è `Fetch`): il caricamento a gruppi è provato
  solo nei test.
- `EmptyIsNull` vale per zero, vuoto e falso insieme: se servirà distinguerli (un vero zero da conservare
  accanto a un NULL) ci vuole altro.
- Ricerca per esempio: «o» solo come gruppo di criteri (`AnyOf`), senza gruppi dentro i gruppi; le
  proiezioni sono conti per valore e somme (niente minimo, massimo, media, niente due raggruppamenti); senza `IgnoreCase`
  le maiuscole contano o no secondo la base (MySQL no); in SQLite `lower` non conosce le lettere
  accentate; le ore e gli istanti non fanno da esempio. Se servirà di più: un criterio in SQL scritto.
- Associazioni: criteri e ordine attraversano un legame solo, e solo un oggetto legato (non una lista);
  l'oggetto d'esempio non attraversa i legami; `Save` e `Update` non salvano i legati
  (lo fa la sessione, con `cascade`); la cascata scrive una lista solo se è stata caricata; una lista già
  piena non si ricarica (errore); molti a molti (H4c): la tabella di mezzo ha solo le due
  colonne (una colonna in più, come una data o un ordine, vuole una classe in mezzo e due liste); gli
  elementi non si scrivono; togliere un elemento non toglie le righe che lo nominano; il legame si
  dichiara da un lato solo (dall'altro, una seconda dichiarazione sulla stessa tabella).
- **Velocità di `Fetch`** (misurata il 2026-12-26 dopo il rimedio in `basedb`, `HISTORY.md`): vince nelle
  prime pagine, perde nelle pagine lontane, pari su un elenco intero. Non provato con una base in rete.
  Nel motore le pagine leggono le colonne per nome per un'altra strada (`pspdb`): da guardare se anche
  lì c'è lo stesso costo.
- `FindForTable` conta e poi legge, due istruzioni: fra le due una riga può nascere o sparire.

## Oggetti, dispatcher, REST, pagine

- Costanti delle azioni scritte dal generatore; argomenti obbligatori.
- File del sito: interfacce come tipo di una proprietà iniettata; un file che ne include altri; il negozio.
- REST: una lista di valori semplici arriva come testo JSON; `TList<String>`; `Accept` per il formato;
  versioni.
- Classi nelle pagine: metodi di classe, overload, `as`, nomi con le maiuscole nei messaggi.
- `TDuration` negli oggetti; codice all'avvio di ogni sessione.
- Codici QR: modi numerico e alfanumerico, PNG, colori.
- Idee prese da Fano Framework ancora da scegliere (`ROADMAP.md`, fase 6).

## Progetto e documenti

- Quale base del browser tenere (`~/.cache/psp/bottega` o `officina`; `PSP_BOTTEGA_DB`).
- Le traduzioni in `doc/en/` non sono state rilette riga per riga; se tradurre altro.
- `doc/PRESTAZIONI.md` è storico: rifare le misure con uno script nuovo. `doc/tecnico/non-verificato.md` ha in fondo «Da
  verificare».
- Sul ramo `fpc` la CI parte solo per `main`.
- Il carico di negozio, scheletro e bottega sta nel modulo `pspd`: spostarlo ognuno nel suo modulo.
- Il generatore del riferimento delle API in `~/blaise-doc` non è stato rieseguito con Blaise 0.17.0 né col
  commit fissato il 2026-12-25.
- **`logkit`: un test fallisce** (`TestOtherFilesAreLeftAlone`, 5 giri su 6 il 2026-12-25, anche col
  compilatore della release 0.17.0): usa date dal 22 al 26 dicembre 2026. Da capire se è la data vera, il
  test o la libreria; da riprovare un altro giorno.
- La velocità col Blaise del 2026-12-25 non è misurata; la differenza fra due build con molti thread
  (`WeakMutex`, che non c'è più) non è rimisurata.

## Non provato

- **Un browser vero**: cache e compressione, intestazioni di sicurezza con la politica applicata, le pagine
  dell'area (stato, lavori, logger, errori), i moduli. L'estensione di Chrome non si è collegata (2026-12-25).
- **nginx vero davanti**: `deploy/nginx.conf` (gzip scritto a memoria), HSTS, l'arresto con due programmi.
  L'installazione come servizio di sistema (serve root).
- **Servizi veri**: un relay di posta su Internet, Prometheus, un raccoglitore dei registri, Redis (provato
  Valkey), altri fornitori OpenID oltre Google.
- **PostgreSQL e MySQL**: la bottega ha una prova automatica sui tre server (`bottega.servertests.pas`,
  `doc/tecnico/prove.md`: lo stesso giro di SQLite, risposta per risposta). Ne restano fuori: le foto caricate, i
  lavori di pulizia e le compere insieme sugli ultimi pezzi (provati a mano il 2027-01-01); l'ingresso con un
  fornitore esterno, i codici di riserva, la revoca di un token, «Rifai le misure» delle foto e il sito sotto
  carico (mai provati lì). Su una base PostgreSQL che non ordina i testi per byte (provato `it_IT.UTF-8`) cambia
  l'ordine degli elenchi per nome. Una base che cade sotto un
  server acceso; il server senza `libpq`, `libmariadb` o `libssl.so.3`.
- **Più programmi insieme**: la stessa coda sotto carico, orologi discordi, più macchine.
- **Sotto carico e nel tempo**: `--compress` con 24 thread, l'impronta di `<etag>` su pagine grandi, i
  registri con uno strumento più veloce di `ab`, una prova di ore, un lavoro `at` aspettato fino alla sua ora.
- **Altre piattaforme**: ARM64, Windows, macOS; una macchina senza `/dev/shm`.

## Per chi mantiene il plugin Active Mind

Da segnalare a chi mantiene il plugin Active Mind (novità del formato dopo il suo supporto ai `.psp`):
`<!--#include file|virtual-->`, oggetti `Application` e `DB`, metodi nuovi di `Request`, `Response`
(ultimo: `Flush`), `Server` (ultimi: `Asset`, `RandomToken`, `TokenHash`, `PublicUrl`, `Route`, `SendMail`, `MailEnabled`, `MailHtml`, `MailReplyTo`, `MailCc`, `MailBcc`, `MailAttach`, `MailAttachUpload`, `RateLimit`, `RateRetryAfter`, `RateClear`), `Response.RedirectPermanent`, `Session` (ultimi: `OnceToken`, `CheckOnce`), le funzioni `IsValid`, `ValueFault`, `ValueMessage`, `CleanValue`, `IsUrl`, `IsIban`, i metodi del modulo nelle viste (`Input`, `InputAs`, `TextArea`, `Select`, `Checkbox`, `Hidden`, `ErrorBox`, `Caption`, `Clean`, `ErrorCode`, `ErrorField`, `ErrorLine`), l'oggetto `Log` (`Trace`, `Debug`, `Info`, `Warn`, `Error`, `Enabled`), `Request.Id`, `DB.Query` con il tipo
`TPspQuery`, `DB.LastId`, il file `before.psp` (le sue dichiarazioni valgono in ogni pagina), le funzioni di utilità, le funzioni `Flash`, `SetFlash`, `QrCode`, `PasswordHash`, `PasswordCheck`, i metodi `Server.DeleteUpload`, `UploadCount`, `UploadName`, `Request.FileKind`, `FileImageWidth`, `FileImageHeight`, `SaveImage`, `SaveImageCropped`, `Server.ResizeUpload`, `ResizeUploadCropped`, `UploadKind`, `UploadImageWidth`, `UploadImageHeight`, e le pagine usate come viste di un controller (cartelle `_…`, oggetti riempiti dal programma), le classi dichiarate nelle pagine (`class`, `constructor`, `inherited`, `virtual`, `override`, `abstract`, `property`, `private`, `protected`, `public`, `is`, `interface` con `class(Base, IUno)`), le date coi tipi di Blaise (`TDate`, `TTime`, `TDateTime`, `TDuration`, `TInstant`, `TTimeZoneOffset`, con campi e metodi: `Data.Year`, `Data.ToString()`; le funzioni `MakeDate`, `ParseDate`, `LocalNow`, `InstantNow`, `DateAddDays` e le altre di `DateUtils`; le nostre `IsDate`, `IsTime`, `IsDateTime`, `IsValidDate`, `IsValidTime`, `IsValidDateTime`; `FormatDateTime(formato, valore)`; `DB.FieldDate`, `FieldTime`, `FieldDateTime`, `FieldInstant`; tolte `Now`, `Date`, `ParseDateTime(formato, testo)`, `IsDate(formato, testo)`), e le variabili aggiunte dal programma con `pspbean`
(dipendono dal sito: il plugin non può conoscerle dal solo `.psp`). Elenco completo in `MANUALE.md`.
