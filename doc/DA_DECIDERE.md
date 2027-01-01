# Da decidere dall'utente

Le scelte aperte, ciò che non è stato provato e l'elenco per chi mantiene il plugin Active Mind. Ciò che si fa
dopo e ciò che aspetta una risposta da fuori sono in [`NEXT_SESSION.md`](NEXT_SESSION.md).

## Server e motore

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
- Decisi il 2026-12-25, restano così: `Cache-Control: no-cache` sui file; nessuna protezione da BREACH.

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
- **Byte che non sono UTF-8 in una richiesta** (trovato il 2027-01-01 con la bottega): SQLite li accetta; PostgreSQL
  li rifiuta anche in una ricerca (`/cucina/%ff`: 503 invece di 404) e con loro il carattere zero (in un corpo
  JSON: 503 invece di 201), MySQL e MariaDB quando si scrivono (nome `%ff` in `/admin/entra`: 503 invece di 401).
  Ogni volta è una riga d'errore nei registri, che chiunque può provocare. Da decidere: se il motore debba
  rispondere 400 a un indirizzo o a un modulo che non è UTF-8, per tutti i siti, o lasciare com'è.
- Foto della bottega: una foto nuova può prendere il numero di una tolta (`autoincrement` con una
  migrazione?).
- I README di `migrationsdb`, `authdb` e `logkit` non sono stati riletti dall'utente.
- Certificati client verso la base; basi in sola lettura.
- **L'attributo `driver` di `<migrations>`** (scelta dell'assistente, 2027-01-01, da confermare): una cartella
  di migrazioni per server, `<migrations db="…" driver="postgres" path="…"/>`, e quella senza `driver` come
  riserva. Scartato: un segnaposto `{vendor}` nel percorso, come quello di Spring Boot per Flyway, che avrebbe spostato i file
  SQLite già applicati.

## ORM

- **Utenti della bottega**: tutto sul DAO generico; le scritture di una o due colonne passano dalla
  sessione (H2d). `CambiaParola` legge la versione e scrive versione + 1: due cambi nello stesso istante
  darebbero lo stesso numero (prima era un `versione + 1` dentro l'SQL). Resta così (utente,
  2026-12-26): quella colonna serve a far uscire le altre sessioni, e come versione dell'ORM salirebbe
  a ogni scrittura; chiudere la gara vorrebbe una seconda colonna.
- **Proprietà `public`**: ogni proprietà `public` scrivibile di un tipo semplice è una colonna, anche
  nelle entità già scritte: chi ne aggiunge una a un'entità senza `auto="false"` deve escluderla (`Skip`)
  o l'avvio si ferma dicendo la colonna che manca. Scelta approvata dall'utente; l'alternativa era un
  segno esplicito sulla proprietà.
- Un campo `private` senza `property` non si conserva. Convertitori: il Boolean come due testi
  (H4b; nessun sito d'esempio lo usa), le enumerazioni per nome o per numero e `Convert` con una
  classe propria (C1, C2; nella bottega lo stato degli ordini). Le condizioni su una proprietà
  convertita si scrivono coi valori della colonna (confermato dall'utente, 2026-12-30). `Convert` si dichiara
  solo nel metodo `Mapping`, non nel file del sito.
- **Enumerazioni** (C2, C3), scelte confermate dall'utente (2026-12-30): per le pagine un valore enumerato è solo il
  suo nome (niente numero, niente elenco dei valori: la tendina degli stati la costruisce il
  controller); gli argomenti delle azioni di tipo enumerato sono rifiutati dal generatore; nella
  bottega `demo`, lo stato dell'ordine finto dei dati dimostrativi, è un valore che l'area non offre.
- **Prodotti della bottega** (P1–P5): tutto sull'ORM, con `TProdotto` (ogni prodotto, si scrive) e
  `TProdottoInVendita` (il negozio, sola lettura). Nell'area l'ordine per prezzo segue il prezzo di
  listino, quello mostrato (confermato dall'utente il 2026-12-26).
- **Pulizia** (P5), scelte confermate dall'utente (2026-12-30): nella scheda del negozio le caratteristiche vengono da
  una query con un nome che dà solo nome e valore (`diProdotto`), non dalla lista del legame: con
  la lista la pagina del prodotto perdeva altri cinque punti (da −9% a −15% rispetto all'SQL
  scritto; con la query −10%). L'area usa ancora la lista, per scriverla. L'elenco dell'area ora
  legge tutte le colonne del prodotto e le proprietà calcolate, non più le sei di `TProdottoRiga`
  (non misurato: è una pagina dell'area, venti righe).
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
- **Schema dalle classi** (H6a), scelte confermate dall'utente (2026-12-30): i testi sono `text` su tutte le basi (su
  MySQL una colonna `text` non può essere `unique` senza lunghezza); gli interi `bigint` fuori da
  SQLite; i Boolean `integer`; ogni colonna tranne la chiave accetta NULL; un indice per ogni colonna
  di un legame, nessuna chiave esterna. Nessun sito d'esempio lo usa: è provato nei test (tabelle
  create dalle istruzioni sulle quattro basi, poi DAO, sessione e query sopra). Da H6d tutto questo vale
  per chi non dichiara nulla.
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
- **Vincoli della bottega** (H6d D3, 2027-01-01): la mappatura dichiara solo ciò che le tre cartelle di migrazioni
  hanno tutte (scelta dell'assistente), quindi nessuna lunghezza e nessuna chiave esterna. Le migrazioni non
  hanno, e sarebbe da decidere se aggiungere con un file nuovo nelle tre cartelle: le chiavi esterne
  (`prodotti.categoria_id`, `caratteristiche.prodotto_id`, `ordini_righe.ordine_id` e `prodotto_id`,
  `foto.prodotto_id`, le due di `prodotti_etichette`; `ordini.paese` no, un paese può sparire); `not null` su
  slug e nome delle categorie, nome, prezzo, giacenza e `in_vendita` dei prodotti, nome, impronta, ruolo e
  attivo degli utenti; `unique` su `tariffe (zona, codice)`, che la mappatura non sa dire.
- **La bozza su MySQL non dice l'ordinamento** (trovato il 2027-01-01): `create table … default charset=utf8mb4`
  senza `collate`; con quello predefinito del server un `unique` considera uguali «Regalo» e «regalo». Le
  tabelle della bottega sono `utf8mb4_bin`. Sarebbe una scelta nella libreria (un ordinamento dichiarato, o
  `utf8mb4_bin` sempre).
- **Costo rimasto dell'ORM nel negozio** (profilo con PDR del 2026-12-28, `HISTORY.md`), fatto
  il primo candidato (i più venduti della home con una lettura sola: home da −13% a −5% con una
  connessione, da −5% a +2% con 24). Le istruzioni preparate tenute da parte sono un piano approvato («Che
  cosa si fa dopo»). Resta, non approvato: il conteggio dei riferimenti, che è di Blaise. La query dei più venduti porta i numeri dei prodotti nel testo
  (`in (3, 17, …)`): ogni insieme diverso è un testo diverso fra i 512 che la libreria tiene.
- **Connessioni SQLite tenute** (S0, 2026-12-28), da sapere: una connessione
  ferma da 30 secondi si chiude (`PspDbIdleMaxMs`, nato per i server): su un sito con poche visite
  ogni richiesta apre e prepara da capo come prima, e le misure con `ab` mostrano il caso migliore;
  per SQLite quel tempo non si allunga (utente, 2026-12-30: un file della base sostituito resterebbe
  invisibile più a lungo). Dopo 3 secondi di riposo la connessione è provata con un `select 1`,
  anche su SQLite. Accettato dall'utente: `PRAGMA` e tabelle temporanee passano da una pagina
  all'altra. Le verifiche di memoria della prova del server girano con un'arena sola di `malloc`:
  con le arene predefinite il livello sale a gradini (non misurato fin dove). Non misurato: quanto
  vale S0 da sola in velocità.
- **Chiave di testo** (K1–K4): c'è; la dà sempre il programma (niente UUID), le chiavi composte
  no. Su MySQL e MariaDB `'IT'` e `'it'` sono la stessa riga per la base e due oggetti per la
  sessione (si lascia: utente, 2026-12-30). Con la cascata un oggetto legato con chiave di
  testo costa una lettura in più. Non misurata la velocità del checkout dopo K4.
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
- **Transazioni annidate** (T2). Confermato dall'utente (2026-12-28): un lavoro interno fallito
  segna la transazione «solo da annullare» (`MarkRollbackOnly` sulla sessione dei dati), e chi sta
  fuori riceve `EPspDataError` anche se aveva fermato l'errore (in Spring:
  `UnexpectedRollbackException`). Da ricordare: un metodo che ferma da sé un errore della sua
  transazione (`TOrdineDao.Crea` con «giacenza finita») chiamato dentro un'altra fa fallire tutto
  il lavoro esterno. Scelte confermate dall'utente (2026-12-30): non ci sono i punti di ritorno; nelle pagine
  `DB.BeginTransaction` due volte resta un errore; `DB.Commit` su una transazione segnata è
  rifiutato. Nella bottega il modulo del prodotto dell'area lo salva un servizio, `TProductService`, con
  la transazione dichiarata (`[Transactional]`, TX4); «una transazione nuova a parte» c'è dal
  2026-12-30 (`'requires-new'`, TX3). L'annullamento è provato nei test del motore (anche sui tre server: F2) e dalla
  prova della bottega per il salvataggio e la creazione di un prodotto e per un ordine (F1: un trigger della prova rifiuta una scrittura).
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
- **Ciò che la libreria tiene da parte** (2026-12-27), scelte confermate dall'utente (2026-12-30): il piano di una
  classe si costruisce una volta per programma (prima una per DAO, quindi a ogni richiesta): una
  mappatura cambiata dopo l'uso non si vede più (`OrmMappingsChanged` nella libreria; nel motore
  le mappature si dichiarano solo all'avvio); le query scritte nel codice si leggono una volta, fino
  a 512 testi diversi; un oggetto di una classe di sola lettura non tiene la copia dei suoi valori.
  Non c'è una prova automatica che i piani condivisi reggano molti thread oltre alle prove sotto carico dei siti.
- **Filtro fisso** (P2), scelte confermate dall'utente (2026-12-30): vale anche per la lettura per chiave (un prodotto
  fuori vendita è «non trovato», come in Hibernate); non vale per le scritture; un oggetto legato che
  il filtro lascia fuori si legge come nessuno, senza errore; i valori scritti nel filtro sono solo
  numeri interi, `true` e `false` (finiscono nel testo dell'istruzione: gli altri vanno in un
  parametro); un Boolean conservato come due testi (`BooleanAs`) non si può confrontare nel filtro.
  Prima stesura scartata (nota del side agent, 2026-12-27): il filtro come SQL scritto a mano, non
  controllato all'avvio; rifatto come nel piano prima del commit.
- **Proprietà calcolate** (P1), scelte confermate dall'utente (2026-12-30): le colonne nella formula si scrivono
  `{alias}.colonna` (come in Hibernate); i parametri valgono per tutta la richiesta e per tutti i DAO
  (non per classe); i tipi dei parametri sono intero, testo e data (gli altri con `FormulaParam`, solo
  nella libreria); una formula non attraversa i legami (è SQL sulla sola tabella della classe, o una
  sottoquery scritta a mano dentro la formula). Il testo non è controllato all'avvio: un errore di
  SQL esce alla prima lettura. Non misurato quanto costa cercare i parametri in ogni istruzione.
- **Confronto e bozza** (H6b, H6c), scelte confermate dall'utente (2026-12-30): `--schema` non applica nemmeno le
  migrazioni in attesa (guarda la base com'è: con file non ancora applicati la bozza li ripete); esce con
  1 se ha scritto istruzioni; una base senza classi conservate è un errore; la bozza sa solo ciò che
  dicono le classi (dei `prodotti` della bottega scrive sei colonne, la tabella vera ne ha di più); il
  confronto guarda i nomi, non i tipi, e fa una lettura a vuoto per tabella a ogni avvio (non misurato
  quanto costa con centinaia di classi). Non provato: una chiave che manca in una tabella che c'è
  (`add column … primary key` in SQLite non vale).
- **Sessione come porta** (H5e), scelte confermate dall'utente (2026-12-30): sta accanto ai DAO, non al loro posto; la
  classe si dice per nome (`Get('TCategoria', 3)`: Blaise non dà il nome da un riferimento di classe
  senza un oggetto); le query con un nome restano della classe (`NamedQuery('TClasse', 'nome')`, non
  un nome solo per tutto il sito come in Hibernate); la transazione resta al DAO (`InTransaction`);
  non ci sono `merge`, `lock`, `saveOrUpdate` sulla sessione. La sessione non è un oggetto del
  file del sito (non si inietta: si chiede con `PspEntitySession(Db())`), e le pagine non la vedono.
  Nella libreria la vecchia `TOrmSession` (gli oggetti seguiti) ora si chiama `TOrmIdentityMap`.
- **Linguaggio di query** (H5): scostamenti da HQL confermati dall'utente (2026-12-30), tranne le sottoquery, fatte lo stesso giorno (piano Q): i nomi non
  distinguono maiuscole e minuscole; `join fetch` su una lista fa due letture (nessun doppione, pagine
  intere) invece di una; `with` non passa per altri legami; l'alias di una lista caricata con `join
  fetch` non si può usare nelle condizioni. Una query scritta nel codice si rilegge a ogni chiamata
  (quanto costa non è misurato): quelle col nome no. `Count` non vale per le query che raggruppano.
  Ciò che si sceglie senza `count` e simili deve stare nel `group by`: lo dice la base, non l'ORM.
  Le sottoquery ci sono dal 2026-12-30 nelle condizioni (`in`, `exists`, un valore, `all`, `any`,
  `some`, `every`) e fra i valori di `select`. Verso HQL (utente, 2026-12-30: «cerchiamo di essere
  compliant»): fatti anche il confronto fra oggetti, `member of`, `elements()` dopo `in` ed `exists` (A2); fuori
  finché un sito non le chiede le sottoquery nel `from` (A3). Scelte mie in A2, da confermare: un
  oggetto vale la sua chiave solo con `=`, `<>`, `in`, `is null` e come valore di una sottoquery;
  `select p.Categoria` resta rifiutata (in HQL dà l'oggetto); niente `max(elements(…))` né `indices()`;
  un parametro confrontato con un oggetto è la chiave, non l'oggetto. In un filtro fisso sono rifiutate. Quanto costano è misurato (`HISTORY.md`, 2026-12-31); non misurato con
  più connessioni insieme, oltre le 6 000 righe, con la base su un'altra macchina. Non ci sono scritture in blocco, `select new`, più classi dopo `from`.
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
- La chiave è una colonna sola, intera o di testo.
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
- `pasbernate` da sola (`TOrmBasedb`): chi non chiama `Close` alla fine di un'unità di lavoro lascia
  aperte le istruzioni preparate (MySQL si ferma a 16 382). Nel motore non succede (le chiude la
  sessione dei dati). Si dice nel README della libreria (utente, 2026-12-30), alla prossima tappa lì.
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
