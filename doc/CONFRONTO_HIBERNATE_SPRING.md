# Confronto con Hibernate e Spring Framework

Dove siamo rispetto ai due progetti a cui ci siamo ispirati, capitolo per capitolo dei loro riferimenti.
Serve a scegliere le tappe successive. Fatto il 2026-12-29; si aggiorna quando una voce cambia.

- **Hibernate ORM User Guide, 7.4.18.Final**: indice letto il 2026-12-29 da
  `https://docs.hibernate.org/orm/current/userguide/html_single/Hibernate_User_Guide.html` (915 voci). Dei
  capitoli è stato letto l'indice, non il testo: ciò che una voce contiene è detto a memoria dove non è ovvio
  dal titolo. Nella cartella dei documenti c'è anche una 8.0 (2026-09-23), non guardata.
- **Spring Framework Reference, 7.1.1**: indice letto il 2026-12-29 da
  `https://docs.spring.io/spring-framework/reference/index.html` (462 voci). Lo stesso limite.
- **Spring Quickstart** (`https://spring.io/quickstart`): letto e rifatto da noi, più sotto.
- **Il nostro lato**: cercato nel codice di `pasbernate` (commit `503cd32`) e del motore, e nei loro
  documenti. «Manca» vuol dire che la ricerca non ha trovato nulla (le parole cercate sono fra parentesi
  quando non sono ovvie).

Segni: **c'è** · **in parte** · **manca** · **non serve** (è di Java, o lo fa un altro pezzo).

## Hibernate

| Capitolo | Voce | Da noi |
|---|---|---|
| 3. Domain Model | Tipi semplici | **in parte**: intero, numero con la virgola, testo, Boolean, data, data e ora. Ci sono le enumerazioni (per nome o per numero), i convertitori (`Convert`, come `AttributeConverter`) e `BooleanAs`. Mancano UUID, JSON, binari |
| | `@Formula` | **c'è**: `Formula`, `<formula>` |
| | Oggetti incorporati (`@Embeddable`) | **manca** |
| | Nomi di tabelle e colonne | **in parte**: `Table`, `Column`; non c'è una strategia dei nomi per tutto il sito |
| | Chiave semplice, generata dalla base | **c'è**: un intero che la base riempie (`LastId`) |
| | Chiavi composte, di testo, UUID, sequenze | **in parte**: un intero scelto dalla base o un testo dato dal programma (`TPaese` nella bottega); mancano composte, UUID, sequenze |
| | `@ManyToOne`, `@OneToMany`, `@ManyToMany` | **c'è**: `Reference`, `Children`, `ManyToMany` |
| | `@OneToOne`, `@Any`, `@JoinFormula` | **manca** (uno a uno si scrive come `Reference`) |
| | Raccolte: liste, insiemi, mappe, `@ElementCollection` | **in parte**: liste di oggetti legati; non raccolte di valori semplici né mappe |
| | Chiave naturale (`@NaturalId`) | **manca** (si cerca con una condizione) |
| | Cancellazione morbida (`@SoftDelete`) | **manca** |
| | Ereditarietà (una tabella, tabelle unite, una per classe) | **manca** |
| | `@Immutable` | **c'è**: `ReadOnly`, `mutable="false"` |
| 4. Bootstrap | Avvio e configurazione | **c'è**, in altra forma: `<entity>` nel file del sito o il metodo `Mapping` della classe |
| 5. Schema Generation | `create table` dalle classi | **c'è**: `PspSchemaScript`, mai eseguito da solo |
| | Lunghezze, vincoli, valori predefiniti, indici dichiarati | **in parte**: `Length`, `NotNull`, `Unique`, `ForeignKey` (le chiavi esterne a richiesta; Hibernate le crea sempre), e l'indice sulle colonne dei legami. Mancano valori predefiniti, indici dichiarati, `unique` su più colonne, precisione dei numeri |
| | Controllo dello schema all'avvio, bozza delle mancanze | **c'è**: H6b, `--schema` |
| 6. Persistence Context | `persist`, `remove`, `find`, `refresh`, `evict`, `contains`, `clear` | **c'è**, con gli stessi nomi |
| | Scrittura delle sole colonne cambiate | **c'è** |
| | Riferimento senza leggere la riga (`getReference`) | **manca** |
| | Più oggetti per chiave in una lettura | **in parte**: `Need` lo fa per i legami; non c'è una `FindMany(chiavi)` |
| | Filtro fisso (`@SQLRestriction`) | **c'è**: `Where`, `<where>` |
| | Filtri accesi a richiesta (`@Filter`) | **manca** |
| | Oggetti staccati e `merge` | **in parte**: `Save`, `Update`, `SaveOrUpdate` scrivono un oggetto non seguito; non c'è `merge` che lo ricongiunge a quello seguito |
| | Cascata | **in parte**: `'save'` e `'all'`, `DeleteOrphans`; non i sette tipi di Hibernate |
| 7. Flushing | AUTO, alla conferma, a mano | **c'è**: da solo prima di una ricerca dentro `InTransaction` e alla sua fine; `Flush` a mano |
| 8. Database Access | Connessioni, dialetti | **c'è**: `basedb` (SQLite, PostgreSQL, MySQL, MariaDB), connessioni tenute |
| 9. Transactions | API delle transazioni | **c'è**: `InTransaction`; annidata si unisce a quella aperta |
| | Sessione per richiesta | **c'è**: è il modo in cui lavora il motore |
| | Conversazioni lunghe | **manca** (c'è la versione nel modulo, che fa lo stesso mestiere) |
| 11. Locking | Ottimistico | **c'è**: `Version`, `EPspStale` |
| | Pessimistico (`select … for update`) | **manca** |
| 12. Fetching | Con la query (`join fetch`) | **c'è**, anche per una lista |
| | A richiesta | **in parte**: `Need` esplicito, non trasparente (Blaise non ha proxy) |
| | A gruppi (`@BatchSize`, `SUBSELECT`) | **c'è**: `Need` legge per tutti gli oggetti della stessa ricerca |
| | Grafi di entità, profili | **manca** |
| 13. Batching | Scritture a gruppi verso la base | **manca** |
| | `update`, `delete`, `insert` nel linguaggio di query | **in parte** (2027-01-01): `update`, anche `versioned`, e `delete`, con `Execute`; non `insert` |
| | `StatelessSession`, scorrimento | **manca** |
| 14. Caching | Secondo livello, cache delle query | **manca**. Si tengono solo il piano di una classe, il testo letto di una query e le istruzioni preparate |
| 15. Interceptors and Events | Intercettori, eventi, `@PrePersist` e simili | **manca** (cercato: listener, callback, interceptor, before, after) |
| 16. Query API | Query con nome | **c'è**: `NamedQuery`, `<query>` |
| | Parametri | **in parte**: per nome; non per posizione (scelta) |
| | Pagine | **c'è**: `SetFirst`, `SetMax`, `Count` |
| | Scorrere e trasmettere i risultati | **manca** |
| 17. HQL | `select`, `join`, `where`, `group by`, `having`, `order by`, `limit`, aggregati, parametri lista | **c'è** (guida di HQL 7.4.18). Un percorso col punto è una `inner join`, come in HQL (dal 2027-01-01), anche nei criteri del DAO |
| | Funzioni | **c'è** per quelle comuni (2027-01-01): testi, numeri, `cast`, parti di una data, data e ora di adesso; non le finestre (`over`), `listagg`, le aritmetiche sulle date |
| | sottoquery, `exists` | **c'è** nelle condizioni (`in`, `exists`, un valore, `all`, `any`, `some`, `every`; anche correlate, e con `order by` e `limit`) e fra i valori di `select`; non nel `from` né in `order by` |
| | `member of`, `elements()` | **c'è** (`member of`, `in elements()`, `exists elements()`, `all` e `any`, `max(elements())`; oggetti confrontati per chiave) |
| | `case` | **c'è**, nelle due forme |
| | Oggetti fra i valori di `select` | **c'è** (`AsObject`); `select new` **manca** |
| | `union`, `intersect`, `except` | **c'è** (2027-01-01), di valori e di oggetti di una classe; non `intersect all` né `except all` |
| | Tuple, `is distinct from` | **c'è** (2027-01-01): confronti con altrettanti valori o con una sottoquery |
| | Tabelle derivate, `lateral`, `with` (CTE) | **manca** |
| | `right join`, `full join`, `cross join`, più classi nel `from` | **in parte**: non `full join` |
| | Polimorfismo | **manca** (non c'è ereditarietà) |
| 18–20. Criteria | Query costruite dal codice | **in parte**: `TPspExample` (esempio più condizioni, `AnyOf`, ordine, `Fetch`, `LeftJoin`, `CountBy`, `SumOf`; un nome attraverso un legame è una join interna, come in Hibernate); non un albero di espressioni |
| 21. Native SQL | SQL scritto che torna oggetti | **in parte**: `TPspDao` e `Query`/`Search` del DAO; non con più entità per riga |
| 22–23. Spatial, Vector | | **manca** |
| 24. Multitenancy | | **manca** |
| 25. Envers | Storia delle modifiche | **manca** |
| 27. Portability | Dialetti, tipi, funzioni | **in parte**: tre dialetti per lo schema e le istruzioni; le funzioni del linguaggio di query sono scritte per ognuno |
| 28. Statistics | Conti di ciò che la sessione fa | **manca** (il server conta richieste e tempi, non le query) |
| 10, 26, 29, 30 | JNDI, CDI, strumenti di build, assistente | **non serve** |

## Spring Framework

| Sezione | Voce | Da noi |
|---|---|---|
| Core: IoC Container | Oggetti dichiarati e iniettati | **c'è**: `<bean>`, `<property ref>`, `autowire="byType"` (file del sito) |
| | Durata | **in parte**: `request` e `singleton`; non per sessione |
| | Agganci di vita (dopo l'iniezione, alla chiusura) | **manca** (cercato) |
| | Configurazione per annotazioni o dal codice | **in parte**: XML, o `PspBeans().Add` dal programma; Blaise non ha annotazioni |
| | Ambiente, profili, valori da file di proprietà | **manca** nel file del sito (le opzioni sono del server: `--…`, `psp.ini`) |
| | Eventi fra oggetti | **manca** |
| | Messaggi per lingua (`MessageSource`) | **manca** |
| Core: Validation, Data Binding | Validazione, legatura, conversione, formati | **c'è**: `validator`, `<rules>`, `<formats>`, argomenti delle azioni, corpo JSON |
| Core: SpEL | | **non serve** |
| Core: AOP | Codice attorno ai metodi | **in parte**: intercettori attorno ai controller; attorno ai servizi solo la transazione (`[Transactional]`) |
| Core: Resilience | Riprovare, limitare | **in parte**: tentativi dei lavori, `Server.RateLimit` |
| Data Access: Transactions | Dal codice | **c'è**: `InTransaction` (si unisce a quella aperta, come `REQUIRED`) |
| | Dichiarate (`@Transactional`) | **c'è**: `[Transactional]` sui metodi `virtual` di DAO e servizi (una sottoclasse scritta dal generatore, non un proxy: vale per gli oggetti creati dal file del sito) |
| | Sola lettura | **c'è**: `[Transactional('read-only')]` (rifiutata dal motore e dalla base; il DAO generico non scrive) |
| | Altre propagazioni | **in parte**: `requires-new` (su SQLite solo se la transazione di fuori non ha ancora scritto); le altre mancano |
| | Isolamento, punti di salvataggio | **manca** (cercato) |
| | Eventi legati alla transazione | **manca** |
| Data Access: DAO, JDBC | DAO, parametri per nome | **c'è**: `TPspDao`, `DB` |
| | Errori della base tradotti | **c'è**: testi italiani, `EPspStale`, chiave doppia |
| | Scritture a gruppi | **manca** |
| | Base incorporata, schema all'avvio | **c'è**: SQLite, migrazioni |
| Data Access: ORM | | **c'è**: `psporm` sopra `pasbernate` |
| Web MVC | Dispatcher, controller, azioni con argomenti | **c'è** |
| | Filtri e intercettori | **c'è** |
| | Conversione dei messaggi | **in parte**: JSON e moduli; non XML |
| | Costruire indirizzi dai nomi | **manca** (cercato) |
| | Richieste asincrone, risposta a pezzi | **manca** |
| | `Range` | **manca** |
| | CORS | **c'è**: `<cors>` |
| | Versioni delle API | **manca** |
| | Errori (RFC 9457) | **c'è**: `pspproblem`, `<error-handler>` |
| | Sicurezza web, cache HTTP | **c'è** |
| | Viste | **c'è**: le pagine `.psp` |
| | HTTP/2 | **non serve**: lo fa nginx davanti |
| Web: REST Clients | Chiamate HTTP in uscita | **manca** per il sito (c'è solo dentro il cliente OpenID Connect) |
| Web: WebSocket | | **manca** |
| Web reattivo | | **non serve** |
| Testing | Prove con HTTP vero | **c'è**: `testclient` (porta a caso), risposte registrate |
| | Prove senza server (`MockMvc`) | **manca** |
| | Sostituire un oggetto in prova, transazione annullata a fine prova | **manca** |
| Integration | Posta | **c'è**: `mailkit` |
| | Lavori e orari | **c'è**: `<job>`, `every`, `at`, coda nella base |
| | Cache dichiarata sui metodi | **manca** (ci sono i valori di `Application`) |
| | Osservabilità | **in parte**: stato di salute e misure; non le tracce |
| | JMS, JMX | **non serve** |

## Il quickstart di Spring, rifatto

Spring: cinque passi (progetto da `start.spring.io`, una classe con `@GetMapping("/hello")`, `./gradlew
bootRun`, Tomcat sulla 8080, `curl`). Rifatto il 2026-12-29 in `~/.cache/psp/quickstart`, fuori dal
repository, in due modi.

**Sole pagine** (`pspd` già compilato): due passi.

1. Un file `hello.psp` in una cartella.
2. `pspd --root=CARTELLA --port=8080`, poi `curl`: «Hello World!», con `?name=Amy` «Hello Amy!».

Due differenze: l'indirizzo è `/hello.psp` (`/hello` dà 404), e il primo tentativo è fallito: una
`var` dentro `<% %>` non compila, va in `<%! … %>`. Chi arriva da JSP lo sbaglia.

**Controller compilato** (lo scheletro, seguendo il suo README): sette passi.

1. `./build.sh install -m psp` nel repository (3 minuti e 40 secondi con `testclient`).
2. Copiare `examples/scheletro`.
3. Tre cambi in `project.xml` (versione, autore e licenza; via i moduli; il motore fra le dipendenze).
4. Un'unità col controller (`THelloController`, ventotto righe).
5. Una riga in `context.xml` (`<controller path="/hello" …>`).
6. Rifare l'unità generata (un comando lungo del generatore) e `pasbuild compile` (42 secondi).
7. `./avvia.sh`, poi `curl`: le stesse due risposte.

**Dopo la tappa V** (2026-12-29: `examples/starter` e `tools/new-site.sh`): tre passi.

1. `tools/new-site.sh ~/siti/agenda` (un attimo; quattro minuti la prima volta, per installare il motore).
2. `./build.sh` nel sito (quaranta secondi).
3. `./run.sh 8080`, poi `curl`: le stesse due risposte. Il sito nasce con la pagina, il controller
   `/hello` e le loro prove (`./build.sh livetest`).

Prima della tappa V il README dello scheletro era giusto: è andato al primo colpo. Ciò che pesa rispetto a Spring: non c'è un progetto vuoto da
scaricare (si copia un esempio che ha già appunti, DAO e migrazioni, da togliere), il generatore si chiama a
mano fuori dal repository, e servono Blaise, PasBuild e le sette librerie già installati.

## Che cosa ne esce

In ordine di quanto chi viene da Spring e Hibernate lo cerca per primo (lettura mia, da decidere):

1. **Transazioni dichiarate sui servizi**, con sola lettura e una seconda propagazione (`REQUIRES_NEW`).
   **Approvato** il 2026-12-29 (tappe TX1–TX4, `ROADMAP.md`); fatte TX1, l'attributo `[Transactional]`, TX2, sola lettura e base per nome, TX3, `requires-new`, e TX4, la bottega (i suoi DAO e un servizio): **finito**.
2. **Chiavi non intere** (di testo, poi composte): chiude `paesi`, l'ultimo SQL scritto per forza.
   **Approvate** il 2026-12-30 le chiavi di testo (tappe K0–K4, `ROADMAP.md`); le composte no.
3. ~~**H6d**: lunghezze, `unique`, `not null`, chiavi esterne nella mappatura e nello schema~~: fatto (2027-01-01).
   Restano fuori valori predefiniti, indici dichiarati, `unique` su più colonne, precisione dei numeri.
4. **Enumerazioni e convertitori** dei valori: oggi uno stato è un testo o un numero nudo.
   **Approvato** il 2026-12-30 (tappe C0–C3, `ROADMAP.md`).
5. **Oggetti incorporati** (un indirizzo dentro un ordine).
6. ~~**`update` e `delete` nel linguaggio di query**~~: fatto (2027-01-01). Restano le scritture a gruppi verso la
   base (batching) e `insert` nel linguaggio.
7. **Eventi dell'ORM** (prima e dopo salvataggio): la base per la storia delle modifiche.
8. ~~Un punto di partenza vuoto~~: fatto (tappa V). Resta che il sito nuovo vuole il repository accanto,
   per il generatore e gli strumenti.
9. **Blocco pessimistico**; **ereditarietà**; **cache di secondo livello**: più grossi, e meno urgenti per un
   sito come la bottega.
