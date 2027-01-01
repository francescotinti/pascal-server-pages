# Prossime attività

Aggiornato il 2027-01-01. Qui solo ciò che è aperto. Le note delle tappe finite (che cosa è stato fatto, le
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
  tranne H6d**, ripresa il 2027-01-01 («procedi con H6d»), tappe D1–D3: **fatta D1** (nella libreria: `Length`,
  `NotNull`, `Unique`, `ForeignKey` nella mappatura; schema e bozza li scrivono). **Fatta D2** (nel motore:
  gli attributi del file del sito, i testi italiani). **Fatta D3** (la bottega dichiara i vincoli che le tre
  cartelle di migrazioni hanno tutte; la prova confronta la bozza con la base: 289 verifiche). **H6 è finita.**
  Scelte mie da confermare e cose trovate in `DA_DECIDERE.md`.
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
  degli indirizzi, e i DAO che non erano nel piano (foto, registro); i `paesi` sono sull'ORM da K4.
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
  accoglie: è nella issue 300 di `graemeg/blaise`, inviata il 2026-12-29. **Provata anche su macOS** (2026-12-29, Mac mini dell'utente): lì
  le stesse correzioni peggiorano; con una sola `kevent` per attesa pareggiano sulla socketpair e
  guadagnano il 20–27% su TCP, con sei volte il tempo di sistema. **G1–G6 ferme finché l'autore di Blaise non risponde alla
  issue 300** (utente, 2026-12-29): la libreria non è cominciata, il repository non è creato.
- **Verso Hibernate e Spring** (utente, 2026-12-29): fatto il confronto capitolo per capitolo
  (`doc/CONFRONTO_HIBERNATE_SPRING.md`), con nove candidati in ordine in fondo. **Approvate** (2026-12-29)
  le transazioni dichiarate sui servizi e il progetto vuoto, tappe V e TX1–TX4 (`doc/ROADMAP.md`), con le
  scelte: solo l'attributo `[Transactional]`, `requires-new` come seconda propagazione, niente
  attributo sulle azioni, `InTransaction` resta. **Fatta V** (`examples/starter`, `tools/new-site.sh`).
  **Fatta TX1** (`[Transactional]` sui metodi `virtual` di DAO e servizi: la sottoclasse la scrive il
  generatore e la crea il file del sito; stesse regole di `InTransaction`; un sito che crea a mano una
  classe con metodi così è rifiutato alla build). **Fatta TX2** (`'read-only'`: la scrittura è rifiutata dal motore e dalla base, il DAO generico
  non scrive; `'db=nome'`; `basedb` ha `BeginReadOnly`). **Fatta TX3** (`'requires-new'`: la transazione in corso resta da parte, il metodo ne apre una sua su
  un'altra connessione; `TPspDbSession.Suspend`, `Resume`; su SQLite vale solo se quella di fuori non
  ha ancora scritto, perché chi scrive tiene il file). **Fatta TX4** (la bottega: `TOrdineDao`, `TProdottoDao`, `TCategoriaDao`,
  `TSchedaTecnicaDao` con l'attributo, senza campi d'appoggio; `TProductService` salva il prodotto
  dell'area con caratteristiche ed etichette; pagine uguali). **Il piano è finito.** Da sapere: il
  controllo degli oggetti creati a mano vede solo le unità date al generatore, non il programma né
  i test del sito; l'annullamento è provato anche dal sito (la prova della bottega fa rifiutare alla base una scrittura
  a metà del salvataggio di un prodotto, della sua creazione e di un ordine: 285 verifiche). Gli altri candidati non sono approvati.
- **Chiavi di testo, enumerazioni e convertitori** (approvato il 2026-12-30; tappe K0–K4, C0–C3,
  F1–F3 in `doc/ROADMAP.md`, con le scelte). **Fatta K0** (lettura e disegno: dentro la libreria la
  chiave diventa un testo canonico, `''` per «nessuna»; fuori restano i metodi con l'intero e si
  aggiungono quelli `…ByText`). **Fatta K1** (nella libreria: una classe con chiave di testo si legge, si scrive ed è
  seguita dalla sessione; `GetByText`, `FindByText`, `RequireByText`…; la velocità delle pagine
  del negozio, che usano chiavi intere, è misurata uguale a prima). **Fatta K2** (i legami da e verso
  una classe con chiave di testo: oggetto legato, lista, molti a molti, `Fetch`, `Need`, `join`, cascata).
  **Fatta K3** (nel motore: `TPspEntityDao` e `TPspEntitySession` coi metodi `…ByText`; `<id>` e `key`
  del file del sito accettano una proprietà di testo; `doc/oggetti/dao.md`). **Fatta K4** (la bottega: `TPaese` entità con la chiave `Codice`, `TSpedizioneDao` senza SQL scritto,
  il nome del paese di un ordine dal legame `TOrdine.Nazione`; pagine uguali). **Le chiavi di testo sono
  finite. Fatta C0** (lettura: Blaise dà già i nomi delle enumerazioni, `TTipo.NameOf` e `TryFromName`, e i
  nomi da mostrare con `enum … end`; il disegno è in `HISTORY.md`). **Fatta C1** (nella libreria: `Convert` e
  `TOrmConverter`, le enumerazioni per nome o per numero, il generatore dei descrittori; le condizioni su una
  proprietà convertita si scrivono coi valori della colonna). **Fatta C2** (generatore e motore: una proprietà di un tipo enumerato in una classe del sito è, per pagine, JSON e moduli, il nome del valore; nella tabella nome o numero, `<property enum="name|number">`; gli argomenti delle azioni restano rifiutati). **Fatta C3** (lo stato degli ordini della bottega è `TStatoOrdine`; nella tabella i testi di prima, più `demo`, lo stato dell'ordine finto dei dati dimostrativi, che l'area non offre). **Enumerazioni e convertitori sono finiti. Fatta F1** (l'annullamento provato dal sito anche per `CreateProduct` e per l'ordine). **Fatta F2** (l'annullamento di `[Transactional]` sui tre server, nei test del motore: 312). **Fatta F3** (quindici domande con la risposta consigliata; l'utente ha risposto sì a tutte il 2026-12-30, tranne le sottoquery, fatte lo stesso giorno: piano Q, nella libreria e nel motore; nessun sito d'esempio le usa ancora). **Il piano è finito.** (Il difetto di Blaise sui nomi chiesti da un'unità col punto è corretto nel commit fissato dal 2026-12-30, e il rimedio è tolto.) Da sapere: con la cascata un oggetto legato con chiave di testo costa
  una lettura in più (ha la chiave prima di avere la riga: si chiede alla tabella); su MySQL e MariaDB `'IT'` e `'it'` sono la stessa riga, per la sessione due oggetti.
- **Sottoquery come in HQL, costi, how-to** (approvato il 2026-12-30: A1, A2, M, D in quest'ordine;
  `doc/ROADMAP.md`). **Fatta A1** (`all`, `any`, `some`, `every`; la sottoquery fra i valori di `select`). **Fatta A2** (oggetti confrontati per chiave, `member of`, `elements()`). **Fatta M** (la misura: nella libreria, su 6 000 righe e quattro basi; `HISTORY.md`). **Fatta D** (tredici how-to in `doc/howto/`, con la traduzione). **Il piano è finito.** **Fatto dopo** (2026-12-31, approvato dall'utente): il primo uso in un sito, il riepilogo delle vendite della bottega (`/admin/riepilogo`, `TSummaryService`: `group by`, sottoquery, sola lettura). Da decidere dall'utente: le scelte mie di A2 e quelle del riepilogo (`doc/DA_DECIDERE.md`). Prima, chiesto dall'utente: Blaise al commit `742b5a5` e le
  librerie ricompilate (fatto).
- **La bottega su PostgreSQL e MySQL** (chiesto dall'utente il 2027-01-01, tre tappe): **fatta la 1** (l'attributo
  `driver` di `<migrations>`: una cartella per server; scelta mia da confermare, `DA_DECIDERE.md`). **Fatta la 2** (`migrazioni-postgres`, `migrazioni-mysql`, date vere, il
  sito corretto dove l'SQL era solo di SQLite: pagine uguali sui quattro, provate a mano). **Fatta la 3**
  (`bottega.servertests.pas`: lo stesso giro sui tre server confrontato con SQLite, 125 verifiche per server). **Il
  piano è finito.** L'attributo `driver` è confermato dall'utente (2027-01-01).
- **Dopo H6d** (utente, 2027-01-01): **fatti i vincoli nello schema della bottega** (migrazioni 018 e 019 nelle tre
  cartelle: chiavi esterne, `not null`, `unique` delle tariffe; la mappatura li dichiara; 293 verifiche, 126 per
  server). **Fatta U**: una richiesta con testo non UTF-8 o col carattere zero riceve 400 dal motore (`psputf8.pas`;
  323 test, 214 e 683 verifiche). **Fatta Q fino a L5**: il
  linguaggio di query verso HQL (confronto con la guida 7.4.18 e piano L1–L7 in `~/.cache/psp/hql/confronto-hql.md`):
  liste come parametro e piccola sintassi (L1), `case` e funzioni (L2), oggetti nella `select` e più classi (L3),
  `update` e `delete` (L4), insiemi, tuple e sottoquery complete (L5); nel motore e nella bottega. Restano, da
  decidere dall'utente (`DA_DECIDERE.md`): il percorso col punto come `inner join`, L6 (tabelle derivate, CTE),
  L7 (funzioni finestra), il cookie non UTF-8. **Fatti dopo** (utente, 2027-01-01): le liste lunghe in `basedb`
  (una mappa dei nomi: 5 000 valori da 29,5 s a 65 ms su SQLite) e il percorso col punto come `inner join` nel
  linguaggio di query, e poi anche nei criteri del DAO (`LeftJoin` per tenere le righe senza legame).
- Argon2id; OpenAPI dal generatore; passkey; lingue (`doc/ROADMAP.md`). Per scegliere: `doc/CONFRONTO.md`.
- `testclient` in un repository suo: «più avanti quando servirà» (utente, 2026-12-24).

Modo di lavorare: un piano approvato a tappe; una tappa, il suo commit, la CI verde, poi la successiva.

## Aspettano una risposta da fuori

- Blaise, issue 280 (`segnalazione/`): risposta nostra inviata il 2026-12-19; il difetto dei metodi
  `abstract` con la ricompilazione a pezzi c'è ancora.
- Blaise, issue 292 (date): se l'autore corregge `ParseDate` e `DateAddDays`, togliere dal manuale i due
  avvisi.
- Blaise, issue 300 (inviata il 2026-12-29 con l'OK dell'utente; testo e allegati in
  `~/.cache/psp/segnalazione-scala/`): `TTcpConn.Read` che copia un byte alla volta, la domanda sulle
  stringhe condivise fra thread, e le fibre che aspettano un socket (misure su Linux e macOS, i due diff
  come proposta). Se l'autore accoglie le correzioni alle fibre: riprovare con la sua versione e rifare
  le misure del cliente PostgreSQL. Niente altro lì senza l'OK dell'utente.
- Blaise, i nomi di un'enumerazione chiesti da due unità (`doc/tecnico/blaise-difetti.md`, 2026-12-31): il
  programma che lo riproduce c'è (`~/.cache/psp/prova-enumname`); da inviare solo con l'OK dell'utente.
- Un programma piccolo che riproduca l'errore di segmento di `Halt` all'arresto: non scritto; da
  inviare solo con l'OK dell'utente.

## Scelte aperte, cose non provate, elenco per Active Mind

Sono in [`DA_DECIDERE.md`](DA_DECIDERE.md), che non si carica a ogni sessione: va aperto quando si sceglie che
cosa fare dopo, quando l'utente risponde a una scelta aperta, e per aggiungere una scelta nuova o una voce
all'elenco per Active Mind.
