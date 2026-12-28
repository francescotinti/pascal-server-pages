# Prossime attività

Aggiornato il 2026-12-28. Qui solo ciò che è aperto. Le note delle tappe finite (che cosa è stato fatto, le
scelte, ciò che non è stato provato tappa per tappa) sono in `doc/NOTE_TAPPE.md`; il racconto in
`doc/HISTORY.md`.

## Che cosa si fa dopo

Piani finiti: registri, posta, validazione, plugin di PasBuild, cliente di prova, intestazioni di sicurezza,
stato di salute e misure, lavori in sottofondo, cache HTTP e compressione, autenticazione (TOTP, OpenID
Connect), REST, migrazioni. Dell'elenco approvato dall'utente restano, ognuno da pianificare a tappe:

- **Un piccolo Hibernate in Pascal**: è l'obiettivo detto dall'utente il 2026-12-26. Tappe H1–H6
  approvate in quest'ordine (`doc/ROADMAP.md`): H1 proprietà conservate ma non mostrate, H2 la sessione,
  H3 criteri attraverso i legami (l'ordinamento per categoria dei prodotti sta qui), H4 versioni, molti a
  molti e caricamento pigro, H5 un linguaggio di query, H6 lo schema dalle classi. **Fatta H1** (le proprietà
  `public` si conservano senza mostrarle; `<id>`, `<property>`, `auto="false"`; gli utenti della
  bottega mappati in XML). **Fatta H2, la sessione** (identità, scrittura
  delle sole colonne cambiate con `Flush` e alla fine di `InTransaction`, cascata; nella bottega le
  scritture degli utenti, lo scambio delle categorie e le caratteristiche dei prodotti). **L'ORM va in una
  libreria sua** (utente, 2026-12-26: le librerie sono mattoncini riutilizzabili per i progetti in
  Blaise): è `pasbernate` (repository `francescotinti/pasbernate`, sorgenti in `~/IdeaProjects/pasbernate`;
  nome scelto dall'utente perché dica Hibernate a chi lo conosce). **Estrazione finita** (E1–E4): il motore
  usa la libreria, e una correzione all'ORM si fa lì. **Fatta H3** (dentro la libreria: a condizioni e ordine attraverso un legame,
  `'Categoria.Nome'`; b `Fetch`; c «o» con `AnyOf`, `CountBy`, `SumOf`; d l'elenco dei prodotti dell'area
  della bottega sul DAO generico). **H4 approvata** (2026-12-26) in quattro tappe, con le
  scelte proposte: la versione degli utenti resta com'è, molti a molti con le etichette dei prodotti
  nella bottega, caricamento pigro con `Need` esplicito. **Fatta H4a** (versioni: `Version`,
  `<version>`, `EPspStale`; la scheda di una categoria). **Fatta H4b** (sola lettura: `ReadOnly`,
  `mutable="false"`; Boolean come testo: `BooleanAs`). **Fatta H4c** (molti a molti:
  `ManyToMany`, `<many-to-many>`; le etichette dei prodotti nella bottega). **Fatta H4d** (`Need`: un legame
  caricato quando serve, una volta, per tutti gli oggetti della stessa ricerca). **H4 è finita.**
  **H5 approvata** (2026-12-26, quattro tappe H5a–H5d; testi fra apici ammessi come in HQL, legati
  come parametri; `join` vera sulle liste con `select distinct`; un percorso col punto è una `left
  join`). **Fatta H5a** (nella libreria: `CreateQuery`, `from`/`where`/`order by`). **Fatta H5b** (`join`, `join fetch`, liste). **Fatta H5c** (`select` di valori, aggregati, `group by`,
  `having`; `join fetch` anche su una lista). **Fatta H5d** (testi italiani, `TPspEntityDao.CreateQuery` e
  `NamedQuery`, `<query>` nel file del sito, la pagina `/etichetta/nome` della bottega). **Fatta H5e** (chiesta dall'utente il 2026-12-27: la sessione come porta alla maniera di Hibernate,
  `TPspEntitySession`: `CreateQuery` su qualunque classe, `Get`, `Persist`, `Remove`, `Flush`). **H5 è finita.**
  **H6, lo schema dalle classi**: fatta in autonomia la sola parte senza scelte, **H6a** (le istruzioni
  `create table` dalle classi, `PspSchemaScript`: scritte, mai eseguite). **Resto di H6 approvato**
  (2026-12-27): H6b e H6c, con le scelte: mai applicare da soli, una mancanza ferma l'avvio, le colonne
  in più si ignorano; **H6d (lunghezze, `unique`, `not null`, chiavi esterne nella mappatura) rimandata**.
  **Fatta H6b** (il confronto all'avvio dice tutte le mancanze insieme: tabelle, colonne, tabelle di
  mezzo). **Fatta H6c** (`--schema=NOME`: la bozza di ciò che manca, scritta e mai applicata). **H6 è finita,
  tranne H6d**, da riprendere quando un sito ne avrà bisogno.
  **I prodotti della bottega sull'ORM**: approvato il 2026-12-27 in cinque tappe, con le scelte: il
  parametro delle formule lo dà il DAO per nome; il filtro fisso con due classi sulla stessa tabella;
  `PiuVenduti` e `RiscriviIndirizzi` restano SQL scritto. **Fatta P1** (proprietà calcolate:
  `Formula`, `<formula>`). **Fatta P2** (il filtro fisso sulla classe: `Where`, `<where>`). **Fatta P3** (le letture di `TProdottoDao` e del carrello sull'ORM: `TProdotto` entità con le formule
  e il legame alla categoria, `TProdottoInVendita` col filtro; pagine uguali riga per riga; costo
  misurato e ridotto, `HISTORY.md`). **Fatta P4** (creare e salvare un prodotto passano dalla sessione: `Persist`, `Flush`; la classe del
  negozio resta di sola lettura; velocità rimisurata, uguale a P3). **Fatta P5** (la pulizia: `TProdottoRiga` e il suo DAO non ci sono più, l'elenco dell'area è di
  `TProdottoDao`; le caratteristiche le legge `TSchedaTecnicaDao`; la pagina dell'etichetta legge i
  prodotti tutti insieme). **Il piano dei prodotti è finito**: nel sito resta SQL scritto solo per il
  conto delle vendite (`PiuVenduti`) e per `RiscriviIndirizzi`.
  **Transazioni e ordini sull'ORM**: approvato il 2026-12-27 in cinque tappe (T1, T2, O1–O3), con le
  scelte: `InTransaction` dentro un'altra si unisce a quella aperta (come `REQUIRED` di Spring); le
  giacenze restano una update scritta; `paesi` (chiave di testo) resta SQL scritto; `TOrdine` è
  insieme entità e oggetto della vista. **Fatta T1** (creare e salvare un prodotto sono tutto o
  niente: riga, slug, indirizzi). **Fatta T2** (`InTransaction` annidata si unisce a quella aperta; il modulo del prodotto
  dell'area, con caratteristiche ed etichette, si salva in una transazione sola). **Fatta O1** (le letture degli
  ordini: `TOrdine` entità con le righe come legame, `TRigaOrdine`, l'elenco dell'area con
  `FindForTable`). **Fatta O2** (un ordine nuovo è un oggetto con le sue righe dato alla sessione:
  `Persist` con la cascata; `CambiaStato` cambia l'oggetto seguito; le giacenze restano una update
  scritta). **Fatta O3** (le tariffe: `TTariffa`, di sola lettura). **Il piano è finito.** Nella
  bottega restano SQL scritto: le giacenze che scendono, il conto delle vendite, la riscrittura
  degli indirizzi, i `paesi` (chiave di testo), e i DAO che non erano nel piano (foto, registro).
  Confermato dall'utente (2026-12-26):
  il `Flush` da solo prima di una ricerca vale solo dentro `InTransaction`.
- **Istruzioni preparate tenute da parte** (approvato il 2026-12-28, per il 13–15% del profilo): **fatta
  S0** (le connessioni SQLite restano fra le pagine, una per thread; `basedb`: `KeepSqlite`,
  `MaxIdleSqlite`). **Fatta S1** (nella libreria: `TDbConnection.StatementCache`, spento se non lo si chiede; solo
  SQLite). **Fatta S2** (accesa nel motore: 64 per connessione, `--statement-cache`; misure in
  `HISTORY.md`: prodotto +28% e +16% rispetto a prima del piano, quasi tutto da S0). **Fatta S3** (nuovo
  profilo: preparare è sparito; `DB.Param` non cerca più i nomi nel testo a ogni parametro). **Fatta S4**
  (MySQL e MariaDB: +25–50% su una pagina con tre letture). **Il piano è finito.** Da sapere: su
  MySQL il server ha un tetto alle istruzioni preparate di tutte le connessioni
  (`max_prepared_stmt_count`), mai raggiunto in prova; **fatta S5**, PostgreSQL (dal secondo uso un'istruzione è
  preparata sul server: +18–39%; dopo cinque esecuzioni il server può scegliere un piano generico,
  `plan_cache_mode`: non misurato se e quando costa). Dal profilo, non approvati: la descrizione delle colonne tenuta da parte (9%
  sul prodotto, ma per una colonna senza tipo dipende dalla prima riga); il controllo della data dei
  file a ogni richiesta (11% sul prodotto: è la `fstatat64` già in elenco); il conteggio dei
  riferimenti (12–13%, di Blaise). PostgreSQL fuori dal piano.
- **ORM**: fatte O1–O4 (`doc/ROADMAP.md`, «ORM»; `doc/oggetti/dao.md`). Nella bottega sono
  sul DAO generico le categorie, l'elenco degli errori, gli utenti, le caratteristiche dei prodotti (H2) e
  l'elenco dei prodotti dell'area (H3d).
- **Cliente PostgreSQL in puro Pascal** (piano del 2026-12-28, G0–G6; MySQL e MariaDB dopo, come
  piano a sé): approvata e **fatta la sola G0** (misura e prototipo, `HISTORY.md`). Esito: alla pari
  il protocollo in Pascal va quanto `libpq` (2 510 ms contro 2 520), quindi la soglia per fermarsi
  non scatta; il guadagno vero sono le istruzioni tenute preparate (quasi il doppio dei giri), che
  però si avrebbero anche con `libpq` (`PQprepare`, `PQexecPrepared`). Scelte prese: libreria
  nuova senza dipendenze (il repository non è creato: serve il nome e l'OK), i due driver convivono,
  accesso in chiaro, MD5 e SCRAM. **Deciso** (utente, 2026-12-28): tutte e due le strade insieme, le
  istruzioni preparate con `libpq` subito (fatta: S5) e il cliente in Pascal; le misure di S5 si
  rifanno col cliente nuovo. Atteso un pareggio in velocità (nota del side agent): l'unico punto in
  cui il cliente poteva dare di più erano le fibre. **Prova delle fibre fatta prima di G1**
  (`HISTORY.md`): coi 24 thread di questa macchina le letture sulle fibre vanno la metà di quelle
  che bloccano il thread; vincono solo con pochi thread e molte connessioni (uno: 27 027 giri
  contro 7 571; quattro: +10–15%, e −30% con le istruzioni preparate). Quindi il cliente in Pascal
  oggi toglierebbe `libpq` da installare e basta. **Correzione delle fibre provata su una copia di Blaise** (2026-12-28, `HISTORY.md`): con 4 thread le
  fibre vanno 2,4 volte il socket che blocca (67 700 giri contro 27 200), con 24 arrivano all'88–94%
  (72 600 contro 82 600); il nostro server, ricompilato contro la copia, serve un file statico a
  129 659 richieste al secondo invece di 79 903 (24 connessioni). Vale solo se l'autore di Blaise la
  accoglie: è nella bozza, non inviata. **G1–G6 ferme in attesa dell'utente**: la
  libreria non è cominciata, il repository non è creato.
- Argon2id; OpenAPI dal generatore; passkey; lingue (`doc/ROADMAP.md`). Per scegliere: `doc/CONFRONTO.md`.
- `testclient` in un repository suo: «più avanti quando servirà» (utente, 2026-12-24).

Modo di lavorare: un piano approvato a tappe; una tappa, il suo commit, la CI verde, poi la successiva.

## Aspettano una risposta da fuori

- Blaise, issue 280 (`segnalazione/`): risposta nostra inviata il 2026-12-19; il difetto dei metodi
  `abstract` con la ricompilazione a pezzi c'è ancora.
- Blaise, issue 292 (date): se l'autore corregge `ParseDate` e `DateAddDays`, togliere dal manuale i due
  avvisi.
- Bozza per l'autore di Blaise (`~/.cache/psp/segnalazione-scala/BOZZA.md`), riscritta il 2026-12-25 con le
  misure a `6d6f9b6a`: `TTcpConn.Read` che copia un byte alla volta, e la domanda sulle stringhe condivise
  fra thread (il punto su `WeakMutex` è caduto: corretto dalla v0.17.0). L'utente ha detto di inoltrarla se
  ancora valida; il testo è cambiato, quindi aspetta il suo OK sul testo nuovo. Lo stesso per un programma piccolo che
  riproduca l'errore di segmento di `Halt` all'arresto. Dal 2026-12-28 la bozza ha un terzo punto: le fibre
  che aspettano un socket (misure, percorso, cinque correzioni come proposta; allegati in `fibre/`):
  anche questo aspetta l'OK sul testo.

## Da decidere dall'utente

### Server e motore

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

### Cache HTTP

- La versione di `Server.Asset` è dimensione e data del file: con più macchine servirebbe l'impronta del
  contenuto (un cambio dentro `AssetAddress`).
- Nessun sito d'esempio usa `NotModified`, `<etag>` o `<cache>`; scheletro ed emporio non usano
  `Server.Asset`; nelle pagine senza controller non c'è `Response.NotModified`.
- Decisi il 2026-12-25, restano così: `Cache-Control: no-cache` sui file; nessuna protezione da BREACH.

### Lavori in sottofondo

- Le righe fallite della coda restano finché qualcuno non le toglie da `/admin/lavori`.
- Scelte mie da confermare: 5 tentativi (8 per una lettera), attese da 30 secondi a un'ora, 32 KB al lavoro.
- Se serve: `Server.SendMailLater` nelle pagine senza controller; `DeleteUpload` da un lavoro (pulizia delle
  foto); la pulizia dei valori monouso (una funzione nuova di `authdb`).

### Sicurezza e accesso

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

### Validazione e moduli

- L'elenco dei domini di primo livello (copia del 2026-12-23): ogni quanto rifarlo, e se dalla CI.
- I formati predefiniti (date `2026-12-25`, numeri con virgola o punto): se devono diventare quelli italiani.
- Gli errori campo per campo dentro il «problema» JSON (`Unprocessable`).
- I circuiti delle carte (scritti a memoria, senza Maestro, UnionPay, Mir): da verificare prima di una cassa.
- `required` nelle caselle (il testo del rifiuto è del browser); la voce vuota in cima agli elenchi a scelta.
- Non fatto: riempire il modulo da un oggetto (l'inverso di `CopyTo`); regole che guardano due campi.
- Classe e file del sito in disaccordo: vince il file, campo per campo (scelta mia).

### Posta

- Provare il relay all'avvio, o un comando che spedisce una lettera di prova.
- Il nome del mittente (`--mail-from-name`); l'HTML nella conferma dell'ordine; le immagini in linea.
- Un oggetto `Mail` al posto di «si prepara e poi `SendMail`».

### Registri

- Il motivo di un file dei registri sbagliato esce in inglese (dare alla libreria le parti?); lo stesso per
  i testi del riassunto dell'appender SMTP.
- `--log` dietro una coda; i formati di Loki e di Elasticsearch `_bulk`; un certificato del cliente.
- La pagina dei logger e quella degli errori nello scheletro e nelle pagine senza controller.
- Che cos'altro merita una riga nella bottega (ingressi, rifiuti, posta non partita); `Log` nei passi di
  migrazione.
- `logkit` e `authdb` non hanno una CI loro.

### Dati, librerie, migrazioni

- **PostgreSQL senza `sslmode` nell'indirizzo** (trovato il 2026-12-28): `libpq` sceglie da sé
  «prefer», e se il server offre il TLS la connessione è cifrata anche sulla stessa macchina: sulle
  tre letture di prova costa il 20% (3 085 ms contro 2 520). Ora è scritto in `tecnico/dati.md`. Da
  decidere: se far valere `disable` quando l'host è locale.

- Registro PasBuild per `basedb`, `migrationsdb`, `authdb` (`pasbuild publish`): solo con l'OK dell'utente.
- `basedb`: tempo massimo di SQLite per istruzione anche nelle pagine; numeri in due copie; `pspdao` nella
  libreria; il motore pubblicato come libreria.
- Migrazioni: l'impronta di un passo compilato; il blocco fra due programmi che partono insieme; emporio e
  negozio sulle migrazioni; i file della bottega per PostgreSQL e MySQL.
- Foto della bottega: una foto nuova può prendere il numero di una tolta (`autoincrement` con una
  migrazione?).
- I README di `migrationsdb`, `authdb` e `logkit` non sono stati riletti dall'utente.
- Certificati client verso la base; basi in sola lettura.

### ORM

- **Utenti della bottega**: tutto sul DAO generico; le scritture di una o due colonne passano dalla
  sessione (H2d). `CambiaParola` legge la versione e scrive versione + 1: due cambi nello stesso istante
  darebbero lo stesso numero (prima era un `versione + 1` dentro l'SQL). Resta così (utente,
  2026-12-26): quella colonna serve a far uscire le altre sessioni, e come versione dell'ORM salirebbe
  a ogni scrittura; chiudere la gara vorrebbe una seconda colonna.
- **Proprietà `public`**: ogni proprietà `public` scrivibile di un tipo semplice è una colonna, anche
  nelle entità già scritte: chi ne aggiunge una a un'entità senza `auto="false"` deve escluderla (`Skip`)
  o l'avvio si ferma dicendo la colonna che manca. Scelta approvata dall'utente; l'alternativa era un
  segno esplicito sulla proprietà.
- Un campo `private` senza `property` non si conserva. Convertitori (H4b): solo il Boolean come due
  testi; nessun sito d'esempio lo usa (provato nei test). Altri (un elenco di valori come testo, una
  data in un formato suo) se serviranno.
- **Prodotti della bottega** (P1–P5): tutto sull'ORM, con `TProdotto` (ogni prodotto, si scrive) e
  `TProdottoInVendita` (il negozio, sola lettura). Nell'area l'ordine per prezzo segue il prezzo di
  listino, quello mostrato (confermato dall'utente il 2026-12-26).
- **Pulizia** (P5), scelte mie da confermare: nella scheda del negozio le caratteristiche vengono da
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
- **Schema dalle classi** (H6a), scelte mie da confermare: i testi sono `text` su tutte le basi (su
  MySQL una colonna `text` non può essere `unique` senza lunghezza); gli interi `bigint` fuori da
  SQLite; i Boolean `integer`; ogni colonna tranne la chiave accetta NULL; un indice per ogni colonna
  di un legame, nessuna chiave esterna. Nessun sito d'esempio lo usa: è provato nei test (tabelle
  create dalle istruzioni sulle quattro basi, poi DAO, sessione e query sopra).
- **Costo rimasto dell'ORM nel negozio** (profilo con PDR del 2026-12-28, `HISTORY.md`), fatto
  il primo candidato (i più venduti della home con una lettura sola: home da −13% a −5% con una
  connessione, da −5% a +2% con 24). Le istruzioni preparate tenute da parte sono un piano approvato («Che
  cosa si fa dopo»). Resta, non approvato: il conteggio dei riferimenti, che è di Blaise. La query dei più venduti porta i numeri dei prodotti nel testo
  (`in (3, 17, …)`): ogni insieme diverso è un testo diverso fra i 512 che la libreria tiene.
- **Connessioni SQLite tenute** (S0, 2026-12-28), da sapere e da decidere con S1: una connessione
  ferma da 30 secondi si chiude (`PspDbIdleMaxMs`, nato per i server): su un sito con poche visite
  ogni richiesta apre e prepara da capo come prima, e le misure con `ab` mostrano il caso migliore;
  da decidere se per SQLite quel tempo va allungato (di contro: un file della base sostituito resta
  invisibile per quel tempo). Dopo 3 secondi di riposo la connessione è provata con un `select 1`,
  anche su SQLite. Accettato dall'utente: `PRAGMA` e tabelle temporanee passano da una pagina
  all'altra. Le verifiche di memoria della prova del server girano con un'arena sola di `malloc`:
  con le arene predefinite il livello sale a gradini (non misurato fin dove). Non misurato: quanto
  vale S0 da sola in velocità.
- **Chiave di testo**: `paesi` non è un'entità perché nell'ORM la chiave è un intero solo. Se
  servirà, è una tappa nella libreria `pasbernate`.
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
  sito. Il nome del paese è una formula con una sottoquery su `paesi`. `Destinatario` e
  `Recapito` sono calcolati dalla classe.
- **Transazioni annidate** (T2). Confermato dall'utente (2026-12-28): un lavoro interno fallito
  segna la transazione «solo da annullare» (`MarkRollbackOnly` sulla sessione dei dati), e chi sta
  fuori riceve `EPspDataError` anche se aveva fermato l'errore (in Spring:
  `UnexpectedRollbackException`). Da ricordare: un metodo che ferma da sé un errore della sua
  transazione (`TOrdineDao.Crea` con «giacenza finita») chiamato dentro un'altra fa fallire tutto
  il lavoro esterno. Scelte mie ancora da confermare: non c'è «una transazione nuova a parte» (`REQUIRES_NEW`) né i punti di ritorno; nelle pagine
  `DB.BeginTransaction` due volte resta un errore; `DB.Commit` su una transazione segnata è
  rifiutato. Nella bottega il controller dell'area passa il suo lavoro a `TProdottoDao.Insieme`
  (non c'è uno strato di servizi). L'annullamento è provato nei test del motore, non dal sito.
- **Scritture dei prodotti** (P4, T1), da sapere: `Crea` e `Aggiorna` sono ognuna una transazione
  (T1); non c'è una prova automatica dell'annullamento (non ho un modo pulito di far fallire il
  secondo passo dal sito); `RiscriviIndirizzi` resta una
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
- **Ciò che la libreria tiene da parte** (2026-12-27), scelte mie da confermare: il piano di una
  classe si costruisce una volta per programma (prima una per DAO, quindi a ogni richiesta): una
  mappatura cambiata dopo l'uso non si vede più (`OrmMappingsChanged` nella libreria; nel motore
  le mappature si dichiarano solo all'avvio); le query scritte nel codice si leggono una volta, fino
  a 512 testi diversi; un oggetto di una classe di sola lettura non tiene la copia dei suoi valori.
  Non c'è una prova automatica che i piani condivisi reggano molti thread oltre alle prove sotto carico dei siti.
- **Filtro fisso** (P2), scelte mie da confermare: vale anche per la lettura per chiave (un prodotto
  fuori vendita è «non trovato», come in Hibernate); non vale per le scritture; un oggetto legato che
  il filtro lascia fuori si legge come nessuno, senza errore; i valori scritti nel filtro sono solo
  numeri interi, `true` e `false` (finiscono nel testo dell'istruzione: gli altri vanno in un
  parametro); un Boolean conservato come due testi (`BooleanAs`) non si può confrontare nel filtro.
  Prima stesura scartata (nota del side agent, 2026-12-27): il filtro come SQL scritto a mano, non
  controllato all'avvio; rifatto come nel piano prima del commit.
- **Proprietà calcolate** (P1), scelte mie da confermare: le colonne nella formula si scrivono
  `{alias}.colonna` (come in Hibernate); i parametri valgono per tutta la richiesta e per tutti i DAO
  (non per classe); i tipi dei parametri sono intero, testo e data (gli altri con `FormulaParam`, solo
  nella libreria); una formula non attraversa i legami (è SQL sulla sola tabella della classe, o una
  sottoquery scritta a mano dentro la formula). Il testo non è controllato all'avvio: un errore di
  SQL esce alla prima lettura. Non misurato quanto costa cercare i parametri in ogni istruzione.
- **Confronto e bozza** (H6b, H6c), scelte mie da confermare: `--schema` non applica nemmeno le
  migrazioni in attesa (guarda la base com'è: con file non ancora applicati la bozza li ripete); esce con
  1 se ha scritto istruzioni; una base senza classi conservate è un errore; la bozza sa solo ciò che
  dicono le classi (dei `prodotti` della bottega scrive sei colonne, la tabella vera ne ha di più); il
  confronto guarda i nomi, non i tipi, e fa una lettura a vuoto per tabella a ogni avvio (non misurato
  quanto costa con centinaia di classi). Non provato: una chiave che manca in una tabella che c'è
  (`add column … primary key` in SQLite non vale).
- **Sessione come porta** (H5e), scelte mie da confermare: sta accanto ai DAO, non al loro posto; la
  classe si dice per nome (`Get('TCategoria', 3)`: Blaise non dà il nome da un riferimento di classe
  senza un oggetto); le query con un nome restano della classe (`NamedQuery('TClasse', 'nome')`, non
  un nome solo per tutto il sito come in Hibernate); la transazione resta al DAO (`InTransaction`);
  non ci sono `merge`, `lock`, `saveOrUpdate` sulla sessione. La sessione non è un oggetto del
  file del sito (non si inietta: si chiede con `PspEntitySession(Db())`), e le pagine non la vedono.
  Nella libreria la vecchia `TOrmSession` (gli oggetti seguiti) ora si chiama `TOrmIdentityMap`.
- **Linguaggio di query** (H5): scostamenti da HQL scelti da me e da confermare: i nomi non
  distinguono maiuscole e minuscole; `join fetch` su una lista fa due letture (nessun doppione, pagine
  intere) invece di una; `with` non passa per altri legami; l'alias di una lista caricata con `join
  fetch` non si può usare nelle condizioni. Una query scritta nel codice si rilegge a ogni chiamata
  (quanto costa non è misurato): quelle col nome no. `Count` non vale per le query che raggruppano.
  Ciò che si sceglie senza `count` e simili deve stare nel `group by`: lo dice la base, non l'ORM.
  Non ci sono sottoquery, scritture in blocco, `select new`, più classi dopo `from`.
- **Pagina dell'etichetta** (H5d): `/etichetta/nome` non ha pagine né ordinamenti (i prodotti arrivano
  in una lettura sola, nell'ordine dei numeri: P5), non è nella mappa del sito e
  non c'è un elenco di tutte le etichette. Nessuna pagina del sito usa `CreateQuery` da una vista:
  il linguaggio è dei DAO, non delle pagine.
- **`Need`** (H4d): è una chiamata esplicita, non un proxy: chi tocca un legame senza chiederlo trova
  `nil` o una lista vuota, senza errore. Il gruppo è tutta la ricerca, senza un tetto (`@BatchSize`):
  su una ricerca di migliaia di oggetti carica per tutti. Vale nella sessione di una richiesta; nella
  bottega nessuna pagina lo usa dentro un ciclo (lì c'è `Fetch`): il caricamento a gruppi è provato
  solo nei test.
- `EmptyIsNull` vale per zero, vuoto e falso insieme: se servirà distinguerli (un vero zero da conservare
  accanto a un NULL) ci vuole altro.
- La chiave è un intero solo.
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
  sessione dei dati). Da dire nel README della libreria, o da chiudere da sé.
- `FindForTable` conta e poi legge, due istruzioni: fra le due una riga può nascere o sparire.

### Oggetti, dispatcher, REST, pagine

- Costanti delle azioni scritte dal generatore; argomenti obbligatori.
- File del sito: interfacce come tipo di una proprietà iniettata; un file che ne include altri; il negozio.
- REST: una lista di valori semplici arriva come testo JSON; `TList<String>`; `Accept` per il formato;
  versioni.
- Classi nelle pagine: metodi di classe, overload, `as`, nomi con le maiuscole nei messaggi.
- `TDuration` negli oggetti; codice all'avvio di ogni sessione.
- Codici QR: modi numerico e alfanumerico, PNG, colori.
- Idee prese da Fano Framework ancora da scegliere (`ROADMAP.md`, fase 6).

### Progetto e documenti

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
- **PostgreSQL e MySQL**: bottega e `TPspDao` (le istruzioni sono per SQLite); una base che cade sotto un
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
