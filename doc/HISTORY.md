# Cronologia

Gli aggiornamenti eseguiti, dal più recente. Lo stato attuale è in `TECNICO.md`.

Le voci prima del 25 dicembre 2026 sono nella cartella `storia/`, un file per periodo:

- [`storia/2026-12-22_24.md`](storia/2026-12-22_24.md) — dal 22 al 24 dicembre 2026
- [`storia/2026-12-18_21.md`](storia/2026-12-18_21.md) — dal 18 al 21 dicembre 2026
- [`storia/2026-12-09_13.md`](storia/2026-12-09_13.md) — dal 9 al 13 dicembre 2026
- [`storia/2026-12-07_08.md`](storia/2026-12-07_08.md) — il 7 e l'8 dicembre 2026, e la nota di avvio

## 2027-01-01 — Anche i criteri del DAO sono una inner join

Confermato dall'utente («si grazie») dopo il percorso col punto del linguaggio di query. Codice di agenti con Opus
5.6; i test della libreria rifatti qui.

- **Nella libreria** (`pasbernate` `5b54413`, 63 test, erano 62): `WhereText('Author.Name', …)` e gli altri
  `Where…`, `AnyOf`, `OrderBy`, `DefaultOrder`, `CountBy`, `SumOf` attraversano un legame con una join
  interna, con lo stesso codice del linguaggio di query (`JoinedTable`): la regola è una sola. Per tenere le
  righe senza legame: `LeftJoin('Author')` sull'esempio, come `JoinType.LEFT` nei criteri di Hibernate.
  `Fetch` da solo non toglie righe (in JPA `fetch` è interna: scostamento tenuto); `Fetch` più un ordine sullo
  stesso legame sì, perché la join è una.
- **Cambiato insieme**: i percorsi dei criteri possono avere più passi (`'Author.Country.Name'`, prima
  rifiutati: il codice `path-too-deep` non c'è più); `'Author.Id'` non fa join; i conti seguono l'elenco,
  ordine compreso, e `CountSorted` è il totale di `FindSorted`. Otto attese dei test della libreria cambiate.
- **Nel motore e nella bottega** (QM4): `FindForTable` prende il totale con lo stesso ordine dell'elenco (`CountSorted`); il testo di `path-too-deep` tolto, quello di `group-only-criteria` nomina `LeftJoin`. Un solo uso dei criteri nei siti attraversa un legame: l'elenco dei prodotti dell'area della bottega (`TProdottoDao.PerTabella`), che ora dice `LeftJoin('CategoriaLegata')` perché chi non ha una categoria resti. La verifica «chi non ha una categoria resta nell'elenco» guarda anche il totale, per categoria nei due versi, nome, prezzo e giacenza; senza `LeftJoin` fallisce proprio lei (provato dall'agente). Sei attese cambiate nei test del motore, col comportamento di prima tenuto provato con `LeftJoin`. Non provati nel motore: un percorso di più passi (le classi di prova non hanno due legami in fila), `DefaultOrder` attraverso un legame; il prodotto senza categoria nell'elenco è provato dal vivo solo su SQLite.
- **Giro qui**: 325 test; prove dal vivo 214, 10, 5, 683; risposte registrate 235, `tests/attese` invariato. Nessun rilancio.

## 2027-01-01 — Il percorso col punto è una inner join; le liste lunghe in basedb

Due richieste dell'utente dopo L1–L5. Codice di agenti con Opus 5.6; i test delle due librerie rifatti qui.

- **Liste lunghe** (`basedb` `89686e6`, 36 test, erano 33). L'ipotesi su `ParamIndex` era giusta ma incompleta:
  sui server c'erano due ricerche lineari per nome (una anche nella traduzione del testo); su SQLite ogni
  ricerca richiedeva i nomi a `sqlite3_bind_parameter_name`, che ripercorre la sua lista dall'inizio: costo
  cubico. Ora ogni driver tiene una mappa dal nome al numero. Una lista di 5 000 valori attraverso l'ORM: SQLite
  da 29,5 s a 65 ms, i tre server da 0,7 s a circa 30 ms; con 3 parametri i tempi non peggiorano (SQLite con la
  cache da 1,94 a 0,91 µs a istruzione). Misure dell'agente, a sezioni con l'orologio. Resta di SQLite la
  preparazione di un testo con migliaia di nomi (24 ms a 5 000). Trovato e non toccato: su SQLite `:Name` e
  `:name` nella stessa istruzione sono due parametri, e il secondo resta NULL senza errore.
- **Percorso col punto** (`pasbernate` `2b8e9f1`, 62 test, erano 61): nel linguaggio di query
  `p.Categoria.Nome` è ora una join implicita, cioè una `inner join`, come in HQL (guida 7.4.18, §3.2.7:
  «Implicit joins are always treated as inner joins»). Le righe senza l'oggetto legato spariscono, anche se il
  percorso è solo nell'ordine o in un ramo di un `or`; `select b.Author` non dà più nil; in `update` e
  `delete` le righe senza legame non si toccano. Non fanno join, e la riga resta: `b.Author.id`, `b.Author is
  null`, `b.Author = :a` (la guida non lo dice: è ciò che fanno i sorgenti di Hibernate, letti e non eseguiti).
  Per tenere le righe: `left join b.Author a`, e `a.Name`. Diciotto attese dei test della libreria sono
  cambiate, elencate nel resoconto dell'agente.
- **I criteri del DAO restano `left join`** (`WhereText('Categoria.Nome', …)`, `OrderBy`, ricerca per
  esempio): scelta mia, non chiesta all'utente prima di far partire il lavoro (nota del side agent): l'elenco
  dell'area della bottega ordina per categoria e perderebbe i prodotti senza categoria. In Hibernate anche i
  criteri usano la join interna. Da decidere (`DA_DECIDERE.md`).
- **Nel motore** (QM3): i due commit nuovi in `toolchain.version`; ogni query dei siti riletta: nella bottega le due col percorso (`perIndirizzo`, l'ordine per categoria del listino) hanno già `join fetch`, che era interna anche prima, quindi nessuna pagina cambia; negli altri siti non ci sono query dell'ORM. Nei test del motore è cambiata una sola attesa (`select a.Reparto`: una riga, non due con nil); verifiche nuove per la riga che sparisce e per quella che resta (`a.Reparto.id`, `left join`, criteri del DAO). Una lista di 2 000 numeri su SQLite attraverso il motore: 11 ms la prima volta, 1–2 ms le successive (un `Count`).
- **Trovato nella bottega, c'era già** (letto nel codice, non provato, non corretto): un prodotto senza categoria compare in `/admin/prodotti`, ma la sua scheda non si apre (`PerAmministrazione` usa `join fetch`, interna), e il totale del listino lo conta senza mostrarlo. In `DA_DECIDERE.md`.
- **Giro qui**: 325 test; prove dal vivo 214, 10, 5, 683; risposte registrate 235, `tests/attese` invariato. Al primo giro la prova del server è fallita in `HealthAndStatus` («--status-port fra 1 e 65535, e non la porta del sito»): `FreePort` aveva dato la stessa porta due volte di seguito, alla porta di stato e al sito; rilanciata è passata. È una prova instabile, non la modifica (in `DA_DECIDERE.md`).

## 2027-01-01 — Il linguaggio di query verso HQL (L1–L5)

Chiesto dall'utente: «rendere il più possibile il linguaggio di query simile a Hibernate». Prima il confronto
punto per punto con la guida di HQL 7.4.18 (letta dalla rete il 2027-01-01; 150 voci: 37 c'erano, 88 mancavano),
in `~/.cache/psp/hql/confronto-hql.md`, col piano L1–L7; poi cinque tappe nella libreria e due nel motore.
Codice di agenti con Opus 5.6; i test della libreria rifatti qui a ogni tappa sulle quattro basi.

- **L1** (`pasbernate` `9d78ff3`, 42 test): lista come parametro (`in :ids`, `SetIntegers`, `SetTexts`),
  `SetNull`; `on` come `with`; un Boolean come condizione, `is [not] true/false`; commenti; alias senza
  `as`; `select` in fondo; `+x`, `%`, `||`; `like … escape`, `ilike`; `nulls first/last`; `order by` per
  posizione; `limit` e `offset` nel testo. Corretto: `join fetch` di un oggetto con una condizione lasciava
  vuoto un legame che c'è (ora è rifiutata).
- **L2** (`b5dee72`, 46): `case`, `nullif`, `ifnull`, le funzioni su testi, numeri e date, `cast`,
  `extract`, `local date` e le altre (dall'orologio del programma); le funzioni sono una tabella
  (`pasbernate.functions`). Corretto: lo stesso valore in `select` e `group by` diventava due parametri, e
  PostgreSQL e MySQL 8 rifiutavano. **`/` fra due interi è intera su tutte le basi** (MariaDB e MySQL davano
  1,5 per 3/2).
- **L3** (`daef646`, 49): oggetti nella `select` (`Row.AsObject`, seguiti dalla sessione), `select b.Author`,
  più classi nel `from`, `cross join`, `join TClasse x on …`, `right join`, `group by`, `order by` e
  `count(distinct)` su un oggetto, `Count` per le query di oggetti. Corretto: `Need` riempiva una lista più
  volte quando una join dava lo stesso oggetto su più righe.
- **L4** (`879de16`, 55): `update`, `update versioned`, `delete` con `Execute`; i valori si leggono dalle
  righe com'erano, su ogni base; in una transazione la sessione scrive prima e dopo dimentica gli oggetti della
  tabella. Corretto: una `left join` molti a molti con condizione dava una riga in più. **Ora rifiutata**:
  `select distinct a … order by` qualcosa che ha più valori per oggetto (`List` dava più righe di `Count`).
- **L5** (`d556b40`, 61): `union`, `intersect`, `except`; `order by` e `limit` in una sottoquery;
  `max(elements(…))`, `all`/`any(elements(…))`; `from a.Books b` in una sottoquery; tuple; `is distinct
  from`; la condizione di una join attraverso un altro legame; `group by` per posizione; `fetch first`.
- **Nel motore** (QM1, QM2): `TPspEntityQuery` ha `SetIntegers`, `SetTexts`, `SetNull`, `Execute` (rifiutata
  in sola lettura come `Save`); una query con nome può essere un `update` o un `delete`; i testi italiani dei
  messaggi nuovi, e un test che pretende un testo italiano per ogni codice della libreria.
- **Nella bottega**: `ConQuestiNumeri` usa una lista come parametro; le giacenze che scendono,
  `RiscriviIndirizzi`, `TCategoriaDao.Togli` e la pulizia degli errori sono ora nel linguaggio di query. Resta
  SQL scritto `PiuVenduti` (il linguaggio non confronta una data con ora con una data), registro e foto (senza
  entità). Le pagine non cambiano.
- **Scostamenti da HQL rimasti, scelte mie da confermare** (`DA_DECIDERE.md`): il percorso col punto resta una
  `left join` (in HQL è `inner`); i nomi non distinguono le maiuscole; fuori `select new`, `full join`,
  `insert`, tabelle derivate e CTE (L6), funzioni finestra (L7), `intersect all` ed `except all`.
- **Da sapere**: una lista lunga costa cara su SQLite (1 000 valori 0,3 s, 5 000 circa 30 s) perché `basedb`
  cerca ogni parametro per nome: la correzione sarebbe in `basedb`. In un `update` MySQL e MariaDB contano le
  righe cambiate, non quelle trovate.
- **Giro qui**: 325 test, prove dal vivo 214, 10, 5, 683, risposte registrate 235, `tests/attese` invariato.
- **Non provato**: la velocità dopo le tappe (nessuna misura); due ordini insieme sull'ultimo pezzo con la
  giacenza scritta nel linguaggio di query; il lavoro di pulizia degli errori della bottega in una prova dal vivo.

## 2027-01-01 — I byte non UTF-8 in una richiesta: 400 dal motore

Deciso dall'utente («la gestione dei byte non UTF-8»). Codice di un agente con Opus 5.6, riletto qui.

- **La regola**: un percorso, un parametro, un campo di modulo, un cookie o un testo di un corpo JSON che non è
  UTF-8 valido (RFC 3629: sequenze troncate, forme troppo lunghe, surrogati, oltre U+10FFFF) o contiene il
  carattere zero riceve **400** prima di file, pagine, controller e basi. Vale per tutti i siti.
- **Dove**: `psputf8.pas` (nuova, senza dipendenze dal motore: un passaggio sui byte, senza copie), chiamata
  da `pspserver.pas`. Percorso, query string e corpo di un modulo si guardano ancora coi loro `%XX`; in un
  modulo con file si guardano nomi, valori e nomi dei file, non il contenuto; in un JSON anche ciò che
  diventano le sequenze di escape (lo zero, i surrogati spaiati), pure quando il JSON sta in un campo di modulo.
- **Le intestazioni** non si rifiutano: i byte sbagliati diventano U+FFFD (uno `User-Agent` strano non deve
  fermare una visita). I cookie sì, 400: scelta da confermare (`DA_DECIDERE.md`). Degli altri caratteri di
  controllo nessuno è rifiutato. Un corpo di un altro tipo (`RequestBody`) arriva com'è.
- **I tre casi trovati con la bottega** (`/cucina/%ff`, nome `%ff` in `/admin/entra`, lo zero nel JSON) danno
  400 uguale sui quattro motori, e nel giro non resta una riga `ERROR` nei registri.
- **Velocità** (agente, `ab -k -c 24`, senza `--dev`, mediane coi due programmi alternati): file statico
  24 442 → 24 352 richieste al secondo con un thread, pagina 11 961 → 11 848; al più −1,5%, dentro la
  differenza fra i giri (la macchina non era ferma). Le verifiche di memoria passano senza ritocchi.
- **Conti**: test del motore 323 (erano 316); prova del server 157 (erano 153), quindi 214; bottega 130 per
  server (erano 126), quindi 683 coi tre.
- **Giro qui**: 323 test, prove dal vivo 214, 10, 5, 683, risposte registrate 235, `tests/attese` invariato.
- **Non provato**: il costo su corpi grandi (1 MB); gli altri caratteri di controllo scritti nelle quattro
  basi; la porta di `--status-port` non fa il controllo (indirizzi fissi).

## 2027-01-01 — I vincoli nello schema della bottega (migrazioni 018 e 019)

Chiesto dall'utente dopo H6d («aggiungere i vincoli che mancano nelle migrazioni»; con lo stesso messaggio ha
confermato l'attributo `driver` di `<migrations>`, chiesto la gestione dei byte non UTF-8 e un linguaggio di
query il più possibile vicino a HQL: tappe a seguire). Codice di un agente con Opus 5.6, riletto qui.

- **Che cosa c'è ora**, sulle quattro basi: sette chiavi esterne senza `on delete` (`prodotti.categoria_id`,
  `caratteristiche.prodotto_id`, `foto.prodotto_id`, `ordini_righe.ordine_id` e `prodotto_id`, le due di
  `prodotti_etichette`); `not null` su slug e nome delle categorie, nome, prezzo, giacenza e `in_vendita`
  dei prodotti, nome, impronta, ruolo e attivo degli utenti, `ordini_righe.ordine_id`; `unique` su
  `tariffe (zona, codice)`. Non `ordini.paese`: un paese può sparire e l'ordine resta.
- **Reggono senza cambiare il sito** perché la bottega non cancella mai prodotti né ordini, toglie una
  categoria solo se è vuota (il rifiuto c'era già) e controlla già i campi. Un prodotto può ancora stare
  senza categoria e senza slug (NULL).
- **Passo compilato 018** (`constraintcheck.pas`), prima del file: su una base piena mette 0 dove giacenza,
  `in_vendita` e `attivo` sono NULL (le classi leggono già così), NULL dove un legame è 0; per il resto
  (un padre che non c'è, un nome che manca, due tariffe uguali) ferma l'avvio dicendo quali righe, senza
  cancellare nulla.
- **File 019** nelle tre cartelle: SQLite rifà le tabelle (prima i padri, poi i figli: dentro una migrazione
  il `PRAGMA foreign_keys` non si può spegnere); PostgreSQL e MySQL con `alter table`; su MySQL zona e
  codice delle tariffe diventano `varchar(40)`.
- **La mappatura** dichiara gli stessi vincoli (`NotNull`, `ForeignKey` nelle classi, `not-null` e
  `foreign-key` in `context.xml`): ora la bottega mostra anche le chiavi esterne. `TRigaOrdine` ha il
  legame `Prodotto`, mai caricato, perché la chiave si possa dire. Non si possono dire l'`unique` su due
  colonne e la chiave delle foto (senza classe).
- **Provato dall'agente**: base vuota e coi dati dimostrativi; una base vecchia con righe sbagliate sui
  quattro motori (rifiutata senza toccare nulla; sistemate le righe, passa); una copia della base del browser
  dell'utente (nessuna riga viola i vincoli; righe uguali dopo). La base vera si migrerà al prossimo avvio.
- **Prove**: la bottega è 293 verifiche (erano 289), 126 per server (erano 125): 671 coi tre. Nelle attese
  cambia solo `bottega/base.txt` (le righe 18 e 19 di `psp_migrations`).
- **Giro qui**: 316 test, prove dal vivo 210, 10, 5, 671, risposte registrate 235.
- **Non provato**: due richieste in gara (una categoria tolta mentre nasce un suo prodotto: ora rifiuta la
  base, con un errore generico); il tempo del 019 su una base SQLite grande (copia le tabelle intere).
- **Trovato**: su PostgreSQL e MySQL la bozza di `--schema` scrive gli interi `bigint`, le migrazioni della
  bottega hanno `integer`: una tabella presa dalla bozza va corretta prima di legarla a una esistente.

## 2027-01-01 — H6d, D3: la bottega dichiara i suoi vincoli

Terza tappa (codice di un agente con Opus 5.6, riletto qui). La mappatura della bottega ripete i vincoli che
le tre cartelle di migrazioni hanno tutte: nel metodo `Mapping` lo slug unico di `TCategoria` e `TProdotto`,
la versione `not null` di `TCategoria`, il codice unico di `TOrdine`; in `context.xml` nome e posta unici di
`TUtente`, il nome `not null` e unico di `TEtichetta`. Servono solo alla bozza di `--schema=bottega`: lo
schema vero resta nelle migrazioni, nessuna toccata.

- **Nessuna lunghezza, nessuna chiave esterna**: la regola è dichiarare solo ciò che è vero sui tre server.
  I `varchar(n)` sono solo di MySQL (li vuole per un testo con un indice), e nessuna cartella crea chiavi
  esterne. Quindi `Length` e `ForeignKey` nella bottega non si vedono: sono provati nei test del motore.
- **La prova** (`SchemaDraft`, 4 verifiche in più: la bottega è 289, 664 coi tre server): i vincoli sono
  nella bozza su una base vuota, e ogni `unique` e `not null` della bozza (10, coi due della tabella di
  mezzo) c'è davvero nella base SQLite nata dalle migrazioni. Sugli altri tre server la corrispondenza è
  stata letta nei file SQL, non provata in automatico.
- **Bozza contro migrazioni** (SQLite; il confronto è in `~/.cache/psp/h6d/bozza-bottega.txt`): sette tabelle
  uguali; a `categorie` manca il `default 0` della versione; a `prodotti` le colonne `prezzo_offerta` e
  `offerta_dal`, usate solo dalle formule (un sito nato dalla sola bozza non leggerebbe i prodotti); ad
  `app_logs` l'indice `(level, id)`; `foto`, `registro`, `recuperi` non hanno una classe.
- **Trovato, da decidere** (`DA_DECIDERE.md`): i vincoli che le migrazioni non hanno (chiavi esterne,
  diversi `not null`); su MySQL la bozza scrive `default charset=utf8mb4` senza `collate`, quindi un
  `unique` lì non distingue «Regalo» da «regalo» come fanno le tabelle della bottega.
- **Giro qui**: 316 test, prove dal vivo 210, 10, 5, 664, risposte registrate 235, `tests/attese` invariato.

## 2027-01-01 — H6d: lunghezze e vincoli nella mappatura (libreria e motore)

Chiesta dall'utente («procedi con H6d»); piano in tre tappe D1–D3 scritto qui, con le scelte mie segnate in
`DA_DECIDERE.md`. Codice di agenti con Opus 5.6, riletto e riprovato qui.

- **D1, nella libreria** (`pasbernate` `a7907fa`, 39 test, erano 30): `TOrmMapping` ha `Length`, `NotNull`,
  `Unique`, `ForeignKey` (su un legame `Reference`, `Children` o `ManyToMany`). Li usa solo lo schema scritto
  dalle classi (`OrmSchemaScript`, `OrmSchemaDraft`): `varchar(n)`, `not null`, `unique`, chiavi esterne
  `fk_tabella_colonna`. Chi non dichiara nulla ha lo script di prima (confrontato su 6 classi e 3 dialetti).
  Le tabelle escono in un ordine in cui quella riferita c'è già; in un cerchio PostgreSQL e MySQL ricevono
  un `alter table … add constraint` dopo le tabelle, SQLite tutto nel `create table`. Su MySQL un testo
  `unique` senza lunghezza è `varchar(190)`. SQLite scrive `varchar(n)` ma non conta i caratteri.
- **La bozza** (`--schema`): una colonna aggiunta porta chiave esterna e `unique` (su SQLite un indice
  unico a parte); `not null` no, perché le righe che ci sono non hanno un valore: esce un commento `-- …`
  (in inglese) con l'istruzione da eseguire dopo.
- **Una cosa cambiata anche per chi non dichiara nulla**: nella bozza, su MySQL, la colonna che manca e che
  lega a una chiave di testo esce `varchar(190)` e non `text`, come già nel `create table` (MySQL 8
  rifiutava l'indice scritto subito dopo, errore 1170).
- **D2, nel motore**: `PASBERNATE_COMMIT` nuovo; nel file del sito `length`, `not-null`, `unique` su
  `<property>` (i primi due anche su `<id>`), `foreign-key` su `<reference>`, `<children>`,
  `<many-to-many>`: i nomi dei file hbm. `false` è come non scriverlo. I cinque messaggi nuovi in italiano
  (`TPspOrmTexts`). Test del motore 316 (erano 313): lo script, i rifiuti, e sulle quattro basi la base che
  rifiuta davvero doppione, NULL, legame inesistente e cancellazione di una riga puntata.
- **Non è un controllo**: l'ORM non verifica nulla prima di scrivere, rifiuta la base; il confronto
  all'avvio guarda ancora solo i nomi.
- **Giro qui**: 316 test, prove dal vivo 210, 10, 5, 660, risposte registrate 235. Al primo giro la prova sotto carico dello scheletro ha perso un appunto su 200 («200 visitatori insieme», 2 verifiche su 210); rilanciata due volte è passata. Lo scheletro non usa nulla di ciò che è cambiato: è un difetto della prova o del sito sotto carico, già visto su btrfs, da tenere d'occhio.
- **Non provato**: nomi `fk_…` oltre 63 caratteri; una bozza con chiave esterna verso una chiave `integer`
  su MySQL (la colonna nuova è `bigint`); `--schema` dal programma con una classe coi vincoli (provato
  `PspSchemaDraft`, ciò che l'opzione stampa); le righe su Hibernate dei documenti vengono da ciò che si sa,
  la guida non è stata riaperta. Da sapere: il programma `pasbernate-descriptors` già compilato nella copia
  di lavoro della libreria è del 26 dicembre e salta le enumerazioni (l'agente ne ha compilato uno nuovo
  sotto `~/.cache/psp/h6d`).

## 2027-01-01 — La prova della bottega sui tre server

Terza tappa (codice di un agente con Opus 5.6, riletto qui). `bottega.servertests.pas`, una suite a sé nel
`TestRunner` della bottega: con `PSP_TEST_PG`, `PSP_TEST_MYSQL`, `PSP_TEST_MYSQL8` rifà lo stesso giro del
sito prima su SQLite e poi su ogni server dato, e confronta ogni risposta con quella di SQLite (tolti porta,
token, identificativi e momenti); ogni passo pretende anche un esito suo, così due risposte sbagliate allo
stesso modo non passano. Nessuna attesa registrata nuova.

- **Il giro** (125 verifiche per server): negozio e due ordini con le lettere, ingresso col secondo fattore
  (il segreto dalla pagina `/admin/attiva`, il codice da `psptotp`: senza python), ordini, riepilogo,
  prodotti, categorie, utenti, parola dimenticata, API, registro, tre scritture rifiutate a metà (sui server
  con vincoli `check`: su MySQL un trigger vuole un amministratore), riavvio sulla stessa base.
- **La base**: la prova crea `bottega_livetest` su ogni server e la cancella (anche all'inizio, se è
  rimasta); su PostgreSQL con `template0` e `C.UTF-8`. Su MariaDB e MySQL l'utente delle prove deve avere
  il permesso su `bottega\_%`: senza, la prova fallisce dicendo il comando. Due giri insieme sullo stesso
  server si disturbano.
- **I conti**: `tools/livetest.sh` accetta `N+M` (M in più per ogni server dato): la bottega è `285+125`,
  cioè 285 senza server, 410 con uno, 660 con tre. Nella CI il passo delle prove dal vivo riceve ora le
  variabili dei server, dopo un passo nuovo che dà il permesso sui due MySQL.
- **Esito**: nessuna differenza vera fra i server; sito e motore non sono cambiati. Giro intero qui: 313 test,
  prove dal vivo 210, 10, 5, 660, risposte registrate 235. La prova fallisce quando deve: con PostgreSQL
  ordinato in `it_IT.UTF-8` quattro passi diversi (gli elenchi per nome), col permesso mancante il comando giusto.
- **Non provato**: con due server soli (535, calcolato); un giro a cavallo della mezzanotte; fuori dalla
  prova restano foto caricate, lavori di pulizia, compere insieme (provate a mano nella tappa 2).
- Un incidente da sapere: l'agente ha tolto i suoi file temporanei con `rm -f ~/.cache/psp/tappa3*` senza
  guardare prima; le cartelle `tappa2`–`tappa5` ci sono ancora, ma un file (non una cartella) con quel
  nome, se c'era, è andato.

## 2027-01-01 — La bottega su PostgreSQL, MySQL e MariaDB

Seconda tappa (codice di un agente con Opus 5.6, riletto qui). La bottega ha ora tre cartelle di
migrazioni, ognuna con lo schema intero: `migrazioni` (SQLite, non toccata), `migrazioni-postgres`,
`migrazioni-mysql` (una sola per MySQL 8.4 e MariaDB 11.8), dichiarate in `context.xml` con `driver`.

- **Tipi**: le chiavi si numerano nel modo del server; i giorni (`offerta_dal`, `offerta_al`, `arrivato`)
  sono `date`; i momenti nell'ora del posto (`ordini.creato`, `utenti.creato`, `ultimo_accesso`,
  `registro.quando`) `timestamp` su PostgreSQL e `datetime` su MySQL; `app_logs.logged_at` è in ora
  universale (`timestamptz`, `datetime(3)`). Su MySQL i testi con un indice sono `varchar` e le tabelle
  `utf8mb4_bin`, perché maiuscole e accenti contino come su SQLite. Gli importi degli ordini hanno
  `default 0` (l'ordine dimostrativo aveva il totale nullo, e su PostgreSQL finiva in fondo).
- **Era questo l'errore su PostgreSQL** («date >= text»): le date dell'offerta erano colonne `text`.
- **Correzioni al sito**, perché lo stesso codice vada sui quattro: l'indirizzo dei prodotti si compone con
  `replace` (su MySQL `||` è un «o» e avrebbe scritto 1 senza errore); le pulizie di registro ed errori
  prendono il massimo da una tabella derivata (MySQL non lascia leggere la tabella da cui cancella); la fine
  dell'offerta è letta come data (`OfferEnd`; `OffertaFinoAl` resta il testo di prima, di sola lettura);
  lo sconto delle offerte è una divisione intera anche su MySQL; il registro taglia i testi lunghi senza
  spezzare un carattere; `global.psp` e la migrazione 009 di PostgreSQL passano date e non testi.
- **Provato a mano dall'agente**: un giro di 166 risposte uguale su SQLite, PostgreSQL 18, MariaDB 11.8 e
  MySQL 8.4 (negozio, ordine con la lettera, API, area col secondo fattore, prodotti, categorie, registro,
  lavori), più 14 compere insieme su 5 pezzi e le scritture rifiutate a metà: stesso esito sui quattro.
  Qui: giro intero coi tre server e Redis, 313 test, prove dal vivo 210, 10, 5, 285, risposte registrate
  235 (al primo giro è caduta `errore-lenta.psp` su MySQL 8, il difetto noto; al secondo no).
  `tests/attese` non è cambiato: su SQLite il sito fa ciò che faceva.
- **Trovato, da decidere** (`DA_DECIDERE.md`): una richiesta con byte che non sono UTF-8 (`/cucina/%ff`,
  un nome `%ff` all'ingresso, un carattere zero nel JSON) su SQLite dà 404, 401, 201; su PostgreSQL e in
  parte su MySQL 503, con una riga d'errore nei registri che chiunque può provocare. È del motore, non
  corretto.
- **Da sapere**: `avvia.sh` scrive il suo `--db` e non serve per un altro server (i documenti danno il
  comando diretto); ogni cambio dello schema va scritto in tre cartelle; su MySQL un avvio interrotto a
  metà di una migrazione lascia le tabelle create. Manca ancora una prova automatica sui tre server (tappa 3).

## 2027-01-01 — Una cartella di migrazioni per server: l'attributo `driver` di `<migrations>`

Prima di tre tappe chieste dall'utente (le migrazioni della bottega per PostgreSQL e MySQL; il codice è di un
agente con Opus 5.6, riletto qui). Una base aveva una sola cartella di migrazioni, e i file SQL non sono gli
stessi su tutti i server. Ora `<migrations db="…" driver="postgres" path="…"/>` dice per quale server vale
una cartella (`sqlite`, `postgres`, `mysql`, che vale anche per MariaDB): vince quella del server della
base, altrimenti quella senza `driver`; se ci sono solo cartelle per altri server l'avvio si ferma e lo
dice. Se ne applica sempre una sola. È l'equivalente delle cartelle `{vendor}` di Flyway in Spring Boot;
il segnaposto nel percorso è stato scartato perché avrebbe spostato i file SQLite già applicati. **Scelta
mia, da confermare** (`DA_DECIDERE.md`).

- **Nel codice**: `PspDbDriver`, `PspValidDbDriver` (`pspdb.pas`); `AddMigrations` col driver e
  `MigrationFolderFor` (`pspbean.pas`); `RunMigrations` (`pspdmain.pas`) ora decide tutte le cartelle
  prima di applicarne una: «dichiarate due volte» esce prima che una base sia toccata (prima usciva dopo
  aver applicato quelle del file del sito).
- **Prove**: un test nuovo (313): la lettura del file del sito (accettato, doppione, driver sconosciuto) e
  la scelta della cartella, anche sui tre server veri. Giro intero coi tre server e Redis: 313 test, prove
  dal vivo 210, 10, 5, 285, risposte registrate 235.
- **Non provato in automatico**: i messaggi composti in `pspdmain.pas` (la base che non è fra quelle di
  `--db`, il doppione con `--migrations`): provati a mano dall'agente con `pspd`. Una base già migrata
  con la cartella di riserva che passa a quella del suo driver: ci si aspetta «il file è cambiato», non provato.

## 2027-01-01 — Il riepilogo delle vendite provato su PostgreSQL, MariaDB e MySQL

Chiesto dall'utente. La bottega nasce per SQLite e le sue migrazioni non vanno sugli altri server, quindi
la prova è stata fatta su **una copia adattata, fuori dal repository** (`~/.cache/psp/prova-motori`): vale
per la pagina `/admin/riepilogo` e le sue quattro query, non dice che la bottega del repository giri lì.

- **Come**: il programma compilato della bottega, avviato quattro volte con `--db=bottega=` su SQLite
  (riferimento), PostgreSQL 18, MariaDB 11.8 e MySQL 8.4, ognuno su una base nuova; le migrazioni copiate e
  cambiate con `sed`. Nelle quattro basi gli stessi dati messi con SQL (cinque ordini: due spediti, uno in
  attesa del bonifico, uno annullato, uno senza codice; sei righe; una categoria vuota col nome
  `Vuota <b>`), poi la pagina letta con `curl` da un utente col ruolo `ordini`.
- **Esito**: 200 su tutti e quattro, e **il testo della pagina è identico** a quello di SQLite: tre stati
  con conti e somme giusti (l'ordine senza codice e quello dimostrativo fuori), le cinque categorie con la
  vuota a zero, 39 mai venduti su 43 e gli stessi primi venti nello stesso ordine.
- **Che cosa è servito cambiare nelle migrazioni** (è una prima bozza dei file per gli altri server, scelta
  ancora aperta in `DA_DECIDERE.md`): tolte le righe `run-if-zero` (`pragma_table_info`); `id integer
  primary key` diventa `generated by default as identity` su PostgreSQL e `auto_increment` su MySQL; su
  MySQL e MariaDB `varchar(190)` al posto di `text` dove c'è `unique`, una chiave o un indice (`slug`,
  `email`, `level`…); su MySQL 8 `create index` senza `if not exists`. Le due migrazioni `.psp` e i
  passi del motore (token, monouso, secondo fattore, lavori) sono passati senza cambi.
- **Visto di passaggio**: su MariaDB e MySQL rispondono anche la home, il listino, la scheda di un prodotto,
  l'etichetta, `/api/prodotti` e l'elenco degli ordini (una richiesta ciascuno, nient'altro provato). Su
  PostgreSQL le pagine coi prodotti danno 500 («operator does not exist: date >= text»: le date
  dell'offerta sono colonne `text` confrontate con un parametro di tipo data; lì servirebbero colonne
  `date`). Il primo amministratore nasce alla prima richiesta, non all'avvio.
- **Non provato**: le prove dal vivo della bottega su quei server (leggono la base SQLite con `python3`);
  un ordine fatto dal sito; più di una richiesta per pagina.

## 2026-12-31 — Il riepilogo delle vendite nella bottega: `group by`, sottoquery e sola lettura in un sito

Finora `group by`, le sottoquery e `[Transactional('read-only')]` erano provati solo dai test del motore, e
le guide lo dicevano. Ora li usa una pagina dell'area della bottega, `/admin/riepilogo` (approvata
dall'utente; codice scritto da un agente con Opus 5.6, riletto qui): gli ordini per stato con conto e somma,
i prodotti di ogni categoria (una sottoquery fra i valori di `select`: le categorie vuote restano, con
zero), i prodotti mai venduti (`not exists` su una sottoquery correlata con un `in` dentro; contati, e i
primi venti per nome).

- **Come è fatto**: `TSummaryService.ReadSales` (`services/summaryservice.pas`), un metodo
  `[Transactional('read-only, db=bottega')]` con quattro letture sulla sessione delle entità; riempie
  `TSalesSummary` (`models/salessummarymodel.pas`), un oggetto di vista senza tabella;
  `TAdminSummaryController` lo passa alla vista. Lo vede il ruolo `ordini` (zona `riepilogo` in
  `RuoloPuo`) e l'amministratore; i nomi dei mai venduti sono collegamenti solo per chi può aprire i
  prodotti. Al menu dell'area, con una voce in più, è servito `flex-wrap` (il pulsante «Esci» usciva
  dal riquadro).
- **Scelte dell'agente, da confermare** (`DA_DECIDERE.md`): l'ordine dimostrativo non conta in nessuna
  delle parti; gli annullati contano; i fuori vendita sono compresi.
- **Un difetto di Blaise** (`tecnico/blaise-difetti.md`, non segnalato): `TStatoOrdine.NameOf` chiesto
  dal servizio fermava la compilazione, perché lo chiede già un'altra unità che il servizio non usa.
  Riprodotto con tre unità minime (`~/.cache/psp/prova-enumname`), rieseguito qui: stesso errore. Nella
  query c'è il testo della colonna, `'demo'`.
- **Prove**: sei verifiche nuove nella prova della bottega (285): i numeri delle tre parti, una categoria
  vuota col nome da proteggere, un ordine nuovo che entra nel suo stato e toglie il prodotto dai mai
  venduti, due ordini nello stesso stato, i tre casi dei permessi. Giro intero coi tre server delle basi e
  Redis: 312 test, prove dal vivo 210, 10, 5, 285, risposte registrate 235 (`scambio.txt` riscritto: la
  voce nuova nel menu di ogni pagina dell'area, 71 righe aggiunte e nessun'altra differenza).
- **Non provato**: la pagina su PostgreSQL e MySQL (la bottega gira su SQLite); la velocità con molti
  ordini (`ordini_righe.prodotto_id` non ha un indice).
- Le guide 08 e 09 (`doc/howto/`) citano ora il codice del sito al posto dei test del motore, dove c'è.
- Da sapere: `./build.sh compile -m bottega` non rifà il `TestRunner` del sito: dopo aver cambiato la
  prova, `./build.sh test-compile -m bottega`.

## 2026-12-31 — `all` e `any` su SQLite: stesse righe anche sotto un `not`

Da una nota del side agent: la riscrittura di A1 per SQLite (`exists`, `not exists`) dava vero o falso,
mai «non si sa»; sotto un `not`, con un NULL fra le righe della sottoquery, SQLite teneva righe che gli
altri server scartano, e nessun test lo copriva. La bottega gira su SQLite: una differenza fra sviluppo
e produzione. Corretto nella libreria (`pasbernate`): sotto un `not` SQLite riceve una forma a tre
valori (`select case when max(… is false) = 1 then 0 when max(… is null) = 1 then null else 1 end`);
fuori dal `not` restano le due forme di prima, che si fermano alla prima riga e dove la differenza non
si può vedere. Il test nuovo (autori senza data di nascita) gira sui quattro server; con la riscrittura
di prima falliva su SQLite (4 righe invece di 2). La forma a tre valori legge tutte le righe della
sottoquery: il suo costo non è misurato.

## 2026-12-31 — D: tredici how-to

`doc/howto/` (indice in `README.md`), con la traduzione in `doc/en/howto/`: sito nuovo, controller,
intercettore, oggetti e iniezione, vista, entità e DAO, sessione, query, servizio con `[Transactional]`,
validazione, migrazioni, API REST, prove dal vivo. Ognuna: che cosa si ottiene, il corrispondente in Spring
o Hibernate, i passi col codice, come provarlo, gli errori tipici, il riferimento.

- **Il codice è copiato dai siti che girano** (starter, scheletro, bottega), col file accanto a ogni
  blocco. Dove nessun sito ha l'esempio la guida lo dice e prende dai test del motore: `group by` e
  `having`, le sottoquery, `'read-only'` e `'requires-new'`. `Remove`, `Delete(Chiave)` e
  `InTransaction` nei siti non hanno un uso: le guide rimandano al riferimento.
- **Come sono state scritte**: tre agenti in parallelo, un gruppo di guide ciascuno, con la regola di non
  inventare nomi e di dichiarare ciò che non avevano verificato; poi rilette tutte, coi messaggi d'errore
  citati cercati nei sorgenti. Eseguiti davvero: tutta la guida 01 (`new-site.sh`, il `build.sh` del sito nuovo, le sue prove:
  «ALL OK (5 checks)») e, della 11, `--migrate-status` e `--schema` su una base vuota; i comandi di
  «Provarlo» delle altre sono quelli del repository (`compile`, `livetest`, `avvia.sh`) ma **non sono stati
  rieseguiti guida per guida**; i confronti con Spring e Hibernate sono a memoria, senza versioni.
- **Scrivendole sono venuti fuori documenti vecchi**, corretti: `prove.md` diceva 265 verifiche della
  bottega (279); `dao.md` dava ancora per mancanti sessione, caricamento pigro, linguaggio di query e
  schema dalle classi; `dao-mappatura-e-query.md` usava `ocEqual` (il nome per un sito è `pcEqual`) e
  metteva `elements()` e `member of` fra ciò che non c'è; `CLAUDE.md` diceva che il file del sito rifiuta
  ogni `path` con la barra in fondo (lo fa solo per `<interceptor>`); il commento di `tools/livetest.sh`.
- Restano, non toccati: il commento in testa a `examples/bottega/views/before.psp` («A differenza della
  bottega…», resto di un altro sito); `minimumVersion` 0.16.2 nei `project.xml` mentre serve un Blaise
  dopo la v0.17.0; il commento di `SortProperty` in `psporm.pas` che dice `'Categoria.Nome'`.

## 2026-12-31 — M: quanto costano le sottoquery

Misurate nella libreria (`pasbernate` `055e9ab`), non sulla base della bottega come diceva il piano:
con 24 prodotti e 4 categorie ogni forma costa uguale e non si vede nulla. Il programma è nei test
della libreria (`PASBERNATE_BENCH=1 ./build.sh`): 300 autori e 6 000 libri, un indice sulla colonna
del legame, statistiche aggiornate, 64 istruzioni tenute preparate, ogni query in un'unità di lavoro
sua; tempo per query, mediana di tre giri, basi sulla stessa macchina.

  | **Gli autori con un libro lungo (150 su 300)** | SQLite | PostgreSQL | MariaDB | MySQL |
  |---|---|---|---|---|
  | `in (select …)` | 1,7 ms | 1,9 ms | 2,2 ms | 2,4 ms |
  | `exists` | 1,7 ms | 1,9 ms | 2,1 ms | 2,4 ms |
  | `= any` | 1,5 ms | 1,8 ms | 2,3 ms | 2,4 ms |
  | `join` e `distinct` | 1,7 ms | 1,9 ms | 2,4 ms | 2,7 ms |
  | `in (select …)`, due valori invece degli oggetti | 350 µs | 550 µs | 760 µs | 930 µs |
  | SQL scritto, due colonne | 190 µs | 310 µs | 590 µs | 680 µs |

  | **Gli autori senza libri (50)** | SQLite | PostgreSQL | MariaDB | MySQL |
  |---|---|---|---|---|
  | `not exists` | 510 µs | 770 µs | 890 µs | 910 µs |
  | `is empty` | 500 µs | 770 µs | 910 µs | 920 µs |
  | `size() = 0` | 600 µs | 1,2 ms | 1,3 ms | 1,4 ms |
  | `not in (select …)` | 490 µs | 1,1 ms | 1,3 ms | 1,3 ms |
  | `<> all` | 490 µs | 1,1 ms | 1,3 ms | 1,3 ms |
  | SQL scritto | 60 µs | 180 µs | 320 µs | 310 µs |

  | **Il libro più lungo di ogni autore (250 su 6 000, sottoquery correlata)** | SQLite | PostgreSQL | MariaDB | MySQL |
  |---|---|---|---|---|
  | `= (select max(…))` | 8,6 ms | 13 ms | 4,4 ms | 71 ms |
  | `>= all` | 4,4 ms | 7,2 ms | 27 ms | 39 ms |
  | SQL scritto | 7,4 ms | 11 ms | 2,8 ms | 70 ms |

  | **Quanti libri ha ogni autore (300 righe)** | SQLite | PostgreSQL | MariaDB | MySQL |
  |---|---|---|---|---|
  | sottoquery nel `select` | 530 µs | 1,1 ms | 1,2 ms | 1,4 ms |
  | `left join` e `group by` | 670 µs | 1,3 ms | 1,2 ms | 1,7 ms |
  | SQL scritto | 250 µs | 740 µs | 850 µs | 940 µs |

  | **Una query che non trova righe: il costo prima delle righe** | SQLite | PostgreSQL | MariaDB | MySQL |
  |---|---|---|---|---|
  | senza sottoquery | 15 µs | 86 µs | 78 µs | 97 µs |
  | con una `exists` | 25 µs | 119 µs | 125 µs | 139 µs |
  | con tre sottoquery | 39 µs | 173 µs | 155 µs | 185 µs |
  | SQL scritto | 6 µs | 30 µs | 46 µs | 79 µs |

- **Le forme della stessa domanda costano uguale**: `in`, `exists`, `= any` e la join con `distinct`
  stanno entro un decimo l'una dall'altra. Si sceglie quella che si legge meglio.
- **Trovato misurando**: `<> all` costava trenta volte `not in` su SQLite (16 ms contro 0,5) e su
  PostgreSQL (19 contro 1,1). Sono la stessa cosa per definizione, come `= any` e `in`: ora la
  libreria manda `in` e `not in`, e la riscrittura con `exists` di A1 resta per gli altri confronti.
- **Il tempo va negli oggetti, non nella query**: la stessa sottoquery letta come due valori costa
  un quinto di quella letta come oggetti, e sta vicino all'SQL scritto a mano.
- `size() = 0` conta tutti gli elementi per confrontarli con zero: `is empty` e `not exists` si
  fermano al primo (su un server costa la metà in più).
- **Una sottoquery correlata gira una volta per ogni riga della query di fuori** (qui 6 000 volte).
  Costa quanto in SQL scritto a mano; quale forma vince dipende dalla base: `>= all` va il doppio su
  SQLite e PostgreSQL, e sei volte più piano su MariaDB.
- **Le statistiche delle tabelle contano più della forma**: appena caricate le 6 000 righe, prima di
  `analyze`, la stessa query correlata su MySQL impiegava 2,9 secondi invece di 71 ms, e su MariaDB
  88 ms invece di 4,4.
- Ogni sottoquery aggiunge 10–15 µs su SQLite e 30–60 µs su un server (tradurla, e un'istruzione più
  lunga da pianificare per la base). Il testo di una query si legge una volta e si tiene: richiederla
  costa circa un microsecondo.
- Non misurato: più connessioni insieme, tabelle oltre le 6 000 righe, una base su un'altra macchina.

## 2026-12-31 — A2: oggetti confrontati come oggetti, `member of`, `elements()`

Seconda tappa (`pasbernate` `2beae14`, 30 test sui quattro server).

- **Un oggetto dove un confronto vuole un valore è la sua chiave**: `p.Categoria = c`, `c in (select
  p.Categoria from …)`, `p.Categoria = :categoria`, `p.Categoria is null`. Per un oggetto legato è la
  colonna del legame, senza join. Vale solo con `=`, `<>`, `in`, `is null` e come valore di una
  sottoquery: altrove (`upper(c)`, `p.Categoria > 1`, `select p.Categoria`) resta il rifiuto di prima.
  Due oggetti di tabelle diverse sono rifiutati («TArticoloLegato e TReparto non vanno insieme»).
- **`x member of a.Lista`**, `not member of`, e `x in elements(a.Lista)`: la stessa `exists` di `is
  empty`, con in più la chiave dell'elemento; liste e molti a molti. `exists elements(a.Lista)` è `is
  not empty`.
- Scelte mie: `select p.Categoria` resta rifiutata (in HQL dà l'oggetto: qui gli oggetti legati si
  leggono con `join fetch`); niente `max(elements(…))` né `indices()`; un parametro confrontato con un
  oggetto è la chiave (`SetInteger`, `SetText`), non c'è un `SetObject`.
- Cambia un rifiuto: `a.id in (select b from TBook b)` prima era rifiutata, ora confronta le chiavi.

## 2026-12-31 — A1: `all`, `any`, `some`, `every`; la sottoquery fra i valori di `select`

Prima tappa del piano «sottoquery come in HQL» (`pasbernate` `b524ce9`, 30 test sui quattro server).

- Dopo un confronto, `all`, `every`, `any`, `some` e una sottoquery fra parentesi: `p.Prezzo >= all
  (select …)`, `:prezzo = any (select …)`. Il lettore ne fa un nodo suo (`hnQuantified`), ammesso solo lì.
- PostgreSQL, MySQL e MariaDB ricevono `all` e `any` come sono. **SQLite non li ha**: lì diventano
  `exists (select 1 from (sottoquery) where x > v)` e `not exists (… where (x > v) is not true)`. Le
  righe sono le stesse; cambia solo sotto un `not` quando la sottoquery dà un NULL (in SQL `all` è
  allora «non si sa», qui è falso). La sottoquery dentro la tabella derivata nomina la query di
  fuori, e SQLite lo accetta: provato.
- La sottoquery fra i valori di `select` funzionava già: ora è provata e dichiarata.
- Nel motore nessun testo nuovo (i rifiuti sono quelli delle sottoquery); verifiche nel test dei legami.

## 2026-12-30 — Blaise al commit 742b5a5 (v0.18.0-SNAPSHOT), e le librerie ricompilate

Chiesto dall'utente prima del piano che segue: i sorgenti di Blaise aggiornati (255 commit, da
`93fd0238` a `742b5a52`), il compilatore rifatto, le sette librerie e il progetto ricompilati e provati.
Prima in una cartella a parte (`PSP_TOOLS=~/.cache/psp-prova`), poi con gli strumenti di lavoro.

- **Che cosa ha chiesto il compilatore nuovo.** L'unità di un tipo va nominata nella `uses` di chi lo
  usa: mancava `Generics.Collections` in `authdb.password` e in `pspformat.pas`. Due nomi della libreria
  di base presi con `external name` sono cambiati (`_WouldBlock`, `_Interrupted`): `logkit` e `mailkit`
  compilavano e non partivano («undefined symbol»). Nient'altro.
- **Le librerie**: `authdb` `40a93af`, `logkit` `1cc08ae`, `mailkit` `593a3a3`; le altre quattro senza
  modifiche. Test: basedb 33, migrationsdb 15, pasbernate 30, authdb 20 (coi tre server), logkit 79,
  validator 71, mailkit 28. `logkit` e `mailkit` corrette non partono più col Blaise di prima: i loro
  README dicono la versione che serve, e qui compilatore e librerie cambiano nello stesso commit.
- **Un test di `logkit` che falliva a caso**, non per il compilatore: fra due file con la stessa ora di
  modifica al millisecondo quello da tenere era scelto per nome, e dal 26 dicembre il nome fatto con
  l'orologio vinceva su quelli degli eventi del test. Col compilatore vecchio lo stesso giorno: passa
  due volte, fallisce la terza. Ora il test aspetta tre millisecondi fra un giorno e l'altro.
- **Il progetto**: 312 test, prove dal vivo 210, 10, 5, 279, risposte registrate 234, in tutte e due le
  cartelle. I programmi di `segnalazione/` (tranne `deadline_crash`): memoria uguale a due lunghezze.
- `BLAISE_BRIDGE` ora è il commit di prima: il compilatore nuovo è stato fatto passando da lì; non
  provato se il programma della release lo compila da solo.
- **Il rimedio per i nomi delle enumerazioni è tolto** (il difetto è corretto in questo commit): il
  generatore degli oggetti e quello dei descrittori (`pasbernate` `9a95136`) non rifiutano più un'unità
  col punto nel nome, e un test per parte chiede i nomi da un'unità così.
- **Velocità, programma di prima contro nuovo** (bottega senza `--dev`, base in `/dev/shm`, `ab -k`,
  tre giri a turno, mediane, richieste al secondo; `~/.cache/psp/misure-blaise`):

  | Pagina | 1 connessione | 24 connessioni |
  |---|---|---|
  | home | 399 → 395 | 3 611 → 3 559 |
  | categoria | 1 039 → 1 018 | 8 963 → 8 906 |
  | prodotto | 1 265 → 1 262 | 12 003 → 12 000 |
  | `stile.css` | 11 094 → 12 492 | 58 307 → 58 245 |

  Le pagine sono uguali entro il 2%, che è il rumore fra un giro e l'altro; il file statico con una
  connessione va il 13% in più (tre giri su tre). Memoria a fine giro uguale (39 MB).
- **`deadline_crash`** col compilatore nuovo: 500 000 richieste con la scadenza di due secondi, nessuna
  fallita, il programma resta in piedi.
- Da sapere: due build con strumenti diversi non vanno lanciate insieme. Il deposito locale di PasBuild
  è uno solo e i due Blaise si presentano con la stessa versione: la build di confronto ha preso la
  `logkit` dell'altra («undefined symbol»).

Lo stesso giorno l'utente ha approvato il piano che viene dopo: sottoquery come in HQL (A1, A2; A3,
le sottoquery nel `from`, resta fuori finché un sito non la chiede), la misura dei costi (M), gli
how-to (D). I nomi senza distinzione fra maiuscole e minuscole restano, come scostamento voluto.

## 2026-12-30 — Piano Q: le sottoquery nel linguaggio di query

Chieste dall'utente rispondendo alle domande di F3. Due tappe.

- **Q1, nella libreria** (`pasbernate` `f3d0df0`, 30 test): una query fra parentesi dentro una
  condizione. `x [not] in (select …)`, `[not] exists (…)`, e una sottoquery come valore in un
  confronto (`= (select max(…) …)`). Dentro si nominano gli alias delle query di fuori (correlata);
  valgono join, percorsi col punto, `group by`, `having`, parametri e altre sottoquery; non
  `join fetch` né `order by`. Il lettore legge una query dentro l'altra (`ParseQuery`), il
  traduttore tiene per ogni sottoquery le sue tabelle e, a parte, quelle di fuori; gli alias
  dell'SQL hanno un contatore solo, così l'SQL delle query di prima è uguale. Provata su SQLite,
  PostgreSQL, MariaDB e MySQL. Nel README anche la riga sul `Close` di `TOrmBasedb` (domanda 15).
- **Q2, nel motore**: commit nuovo in `toolchain.version`, sei testi italiani, verifiche nel test
  dei legami (anche in `having` e in `with`), `dao-mappatura-e-query.md` e la traduzione.
- Scelte mie: solo nelle condizioni (non in `select`, `from`, `order by`); niente `all`, `any`,
  `some`; gli oggetti si confrontano per chiave; rifiutate in un filtro fisso. Non misurato quanto
  costano; nessun sito d'esempio le usa ancora.

## 2026-12-30 — Le quindici risposte, e il difetto delle enumerazioni già corretto in Blaise

- L'utente ha risposto **sì a tutte e quindici** le domande di F3, con un'eccezione: le sottoquery
  nel linguaggio di query si fanno comunque (piano Q). La tabella è tolta da `DA_DECIDERE.md` e le
  voci dicono «confermate».
- Preparando la bozza per l'autore di Blaise sul difetto dei nomi delle enumerazioni, la prova è
  stata rifatta: sul nostro commit (`6d6f9b6`) il difetto c'è, sul ramo principale di oggi
  (`742b5a5`, compilato in `~/.cache/psp-prova-enum` senza toccare gli strumenti di lavoro) **non
  c'è più**. Niente segnalazione; il rimedio (nomi solo da unità senza punto) si toglie quando si
  aggiorna Blaise.
- Nota del side agent, accolta: per nome, il testo mostrato di un valore enumerato è anche ciò che
  sta nella tabella; cambiarlo senza una migrazione rende illeggibili le righe vecchie e ferma
  l'elenco intero. Scritto sulla classe `TStatoOrdine` e in `dao-mappatura-e-query.md`.

## 2026-12-30 — Tappa F3: le scelte dell'ORM da confermare, in quindici domande

Nessun codice. In cima alla sezione «ORM» di `DA_DECIDERE.md` una tabella: una riga per ogni
«scelta mia da confermare», con la risposta consigliata (quasi sempre «sì, resta com'è»). Tolte
dalla sezione le voci superate dalle tappe K e C (la chiave solo intera, i convertitori che
mancavano, `REQUIRES_NEW` che non c'era) e aggiunte le scelte nuove: le enumerazioni nelle pagine,
le condizioni coi valori della colonna, lo stato `demo`, le chiavi di testo su MySQL.
**Il piano K, C, F è finito.**

## 2026-12-30 — Tappa F2: l'annullamento di `[Transactional]` sui tre server delle basi

Un test nuovo del motore (`DeclaredTransactionsOnTheServers`, 312 test): con `PSP_TEST_PG`,
`PSP_TEST_MYSQL`, `PSP_TEST_MYSQL8` l'oggetto creato come lo crea il file del sito prova, su ogni
server: due righe confermate; una riga e poi un errore del sito; una riga e poi un errore della base
(chiave doppia); la scrittura rifiutata in sola lettura; `'requires-new'` che conferma per conto suo
dopo che chi chiama ha già scritto e poi annulla (il caso che su SQLite non si può provare, perché chi
scrive tiene il file). Passato al primo giro sui tre server: nessun difetto trovato.

## 2026-12-30 — Tappa F1: l'annullamento provato dal sito anche per il prodotto nuovo e per l'ordine

Due verifiche nuove nella prova della bottega (279), con la tecnica di quella che c'era: un trigger
messo dalla prova fa rifiutare alla base una scrittura a metà del lavoro.

- `TProductService.CreateProduct`: la base rifiuta un'etichetta; il prodotto non nasce (nessuna riga
  con quel nome, il conto dell'area resta 44).
- `TOrdineDao.Scrivi`: la base rifiuta la riga dell'ordine, dopo che la giacenza è già scesa; la
  conferma risponde 500, giacenza, ordini e righe sono quelli di prima, il carrello è rimasto.

Tutte e due sono passate al primo giro: nessun difetto trovato.

## 2026-12-30 — Tappa C3: lo stato degli ordini della bottega è un'enumerazione

`TStatoOrdine` (`models/ordinemodel.pas`) coi nomi da mostrare uguali ai testi di prima: la colonna
`stato` non cambia, nessuna migrazione, pagine uguali (277 verifiche, risposte registrate invariate).
`TOrdine.Stato` è del tipo; `TOrdineDao.Scrivi` e `CambiaStato` usano i valori; il controller
dell'area riconosce il testo della richiesta con `TryFromName` e costruisce la tendina dai valori;
`STATI_ORDINE` non c'è più.

- **Trovato dalla prova**: nella tabella c'è un sesto stato, `demo`, quello dell'ordine finto dei
  dati dimostrativi (migrazione 009). Con la stringa passava inosservato; con l'enumerazione la
  lettura si ferma (««demo» non è un valore di TStatoOrdine»). È diventato un valore,
  `soDimostrativo`, che l'area non offre e non accetta: le pagine restano quelle di prima.
- Da sapere per chi fa lo stesso passo in un sito suo: prima di rendere enumerata una colonna di
  testo, `select distinct` su quella colonna.

## 2026-12-30 — Tappa C2: le enumerazioni nel generatore e nel motore

Una classe del sito può avere proprietà di un tipo enumerato dichiarato nelle sue unità
(`TNome = (uno, due)`, o `TNome = enum uno = ('Uno') … end` coi nomi da mostrare).

- **Generatore** (`pspbeangen.pas`): la prima lettura delle unità segna i tipi enumerati; una proprietà
  (mostrata o solo conservata), un parametro o un risultato di quel tipo sono ammessi. Per ogni tipo
  usato l'unità generata ha due funzioni, `PspEnumValue_TNome` e `PspEnumOf_TNome`: sono le sole a
  chiederne i nomi a Blaise, e l'unità generata non ha punti nel nome (con un punto il generatore
  rifiuta, per il difetto di Blaise trovato in C0). Gli argomenti delle azioni restano rifiutati: una
  tappa a sé, se servirà.
- **Per le pagine un valore enumerato è un testo**, il suo nome: la dichiarazione che il registro
  riceve dice `string`, e viste, JSON, moduli e tabelle non hanno avuto bisogno di modifiche. In
  assegnazione vale il nome senza badare alle maiuscole, `''` è il primo valore, un numero è ammesso
  (serve a chi conserva per numero); il resto è «… non è un valore di TNome».
- **Verso l'ORM**: il valore letto porta accanto al nome il suo numero (`PspEnumValue`), la classe
  dice quali proprietà sono enumerate (`Enums`), e `psporm.pas` le dà alla libreria come `okEnum`:
  per nome se non si dice nulla, `EnumByNumber` nel `Mapping`, `<property enum="name|number">` nel
  file del sito.
- Prove: `EnumeratedProperties` (nome e numero nella tabella, update delle sole colonne cambiate,
  condizioni e query coi valori della colonna, testo sconosciuto, NULL, file del sito) su SQLite e
  sui tre server; generatore: ammesso in una classe, rifiutato in un'azione e con un'unità col punto.
  311 test; prove dal vivo e risposte registrate uguali.
- Scelta mia: per le pagine il nome e basta (niente oggetto col numero o con l'elenco dei valori);
  l'elenco dei valori per una tendina lo dà oggi la classe con un suo metodo.

## 2026-12-30 — Tappa C1: convertitori ed enumerazioni nella libreria

- **Nella libreria** (`pasbernate` `3b149e5`, 29 test sulle quattro basi): `Into.Convert('Proprietà',
  Convertitore)` con `TOrmConverter` (il tipo della colonna, `ToColumn`, `ToProperty`: l'`AttributeConverter`
  di JPA), e il tipo `okEnum` per una proprietà enumerata, conservata per nome (predefinito) o per
  numero (`Into.EnumByNumber`). Com'era nel disegno di C0: dove il piano incontra una proprietà
  convertita tiene la proprietà «come la vede la tabella», e `OrmLoad`/`OrmStore` passano dal
  convertitore. Nel resto della libreria è cambiata una sola cosa: nella ricerca per esempio
  un'enumerazione al primo valore non conta.
- **Il generatore dei descrittori** riconosce i tipi enumerati delle unità che legge (`TNome = (…)`,
  `TNome = enum … end`) e scrive il codice: nome e numero insieme in lettura; in scrittura un testo
  (cercato senza badare alle maiuscole) o un numero, rifiutati con `enum-unknown` se non sono un
  valore; NULL è il primo valore.
- **Un difetto di Blaise trovato qui**: i nomi di un'enumerazione chiesti da un'unità col punto nel
  nome (`shelf.orm`) non compilano alla seconda chiamata e con una sola danno valori sbagliati e un
  errore di segmento; senza punto vanno. È in `doc/tecnico/blaise-difetti.md`, i programmi che lo
  riproducono in `~/.cache/psp/segnalazione-enum`; non segnalato (serve l'OK dell'utente). Rimedio:
  il generatore rifiuta un nome d'unità col punto quando c'è una proprietà enumerata, e l'unità di
  prova dei descrittori si chiama ora `shelfdescriptors`.
- **Nel motore**: i testi italiani dei cinque messaggi nuovi. Le enumerazioni nelle classi dei siti
  arrivano con C2.
- **Prove**: 310 test coi tre server, prove dal vivo 210 / 10 / 5 / 277, risposte registrate 234.

## 2026-12-30 — Tappa C0: lettura per enumerazioni e convertitori

- **Che cosa dà Blaise** (ADR-0143 del compilatore, provato con un programma in
  `~/.cache/psp/prova-c0`): ogni enumerazione ha `TTipo.NameOf(Valore)`, `TTipo.TryFromName(Testo,
  Valore)` e `TTipo.FromName(Testo)`, scritti dal compilatore senza RTTI; la ricerca non bada alle
  maiuscole; un numero che non è di nessun membro ha nome `''`. La forma `enum … end` dà a un
  membro un nome da mostrare (`osPaid = ('pagato')`): è proprio «il nome nel programma, il testo di
  oggi nella base» scelto per lo stato degli ordini. Una proprietà `published` di tipo enumerato
  compila e si usa da un'altra unità.
- **Disegno nella libreria** (C1). Il descrittore dichiara la proprietà di un tipo nuovo, `okEnum`,
  e ne dà insieme nome e numero; in scrittura riceve l'uno o l'altro. Un **convertitore**
  (`TOrmConverter`: il tipo della colonna, `ToColumn`, `ToProperty`) sta fra la proprietà e la
  colonna: dove il piano della classe incontra una proprietà convertita mette al suo posto una
  proprietà «di colonna» col tipo della colonna, e tutte le letture e scritture passano già da due
  sole funzioni (`OrmLoad`, `OrmStore`). Così il resto della libreria (condizioni, `Flush`,
  linguaggio di query, schema) vede una colonna di testo o un intero qualunque e non cambia. I due
  pronti: enumerazione per nome (predefinito) e per numero. Conseguenza: condizioni e query si
  scrivono nei termini della colonna (`o.Stato = 'pagato'`), come oggi nella bottega.
- **Nel motore** (C2): il generatore degli oggetti non conosce i tipi enumerati (li rifiuta come
  «tipo non ammesso»): deve leggere le dichiarazioni `TNome = (…)` e `TNome = enum … end` delle unità
  che gli si danno, e una proprietà così nelle viste e nel JSON è il suo nome.
- **Limiti noti prima di cominciare**: in una ricerca per esempio un'enumerazione al primo valore
  (numero 0) vale «non detta», come lo zero e il testo vuoto; una colonna NULL si legge come il
  primo valore; un testo della base che non è il nome di nessun membro è un errore dichiarato.

## 2026-12-30 — Tappa K4: i paesi della bottega sull'ORM

- **`TPaese`** (`models/paesemodel.pas`): codice, nome, zona; nel file del sito
  `<entity class="TPaese" table="paesi" db="bottega" key="Codice" mutable="false"/>`. Nessuna
  migrazione: la tabella è quella di prima.
- **`TSpedizioneDao`** non ha più SQL scritto: la zona di un paese è `GetByText('TPaese', Codice)`
  dalla sessione (in Hibernate `session.get(Paese.class, "IT")`), l'elenco per il modulo è una query
  (`from TPaese p order by p.Zona, p.Nome`).
- **Il nome del paese di un ordine** non è più una formula con una sottoquery: `TOrdine` ha il
  legame `Nazione` (`Reference('Nazione', 'Paese')`: la colonna `paese` contiene la chiave di
  testo), caricato insieme alle righe da chi legge un ordine intero (`left join fetch o.Voci left
  join fetch o.Nazione`). Se quel paese non c'è più si mostra il codice, come prima. L'elenco
  degli ordini dell'area non mostra il recapito e non carica il legame: prima calcolava la
  sottoquery per ogni riga.
- **Prove**: la bottega 277 verifiche (fra cui «(MI), Italia» nella pagina di ringraziamento e la
  zona nel calcolo della spedizione), risposte registrate 234 senza differenze. La velocità di
  queste pagine non è stata misurata (il carrello e il checkout non erano fra le pagine misurate a K1).
- **Resta SQL scritto nella bottega**: le giacenze che scendono, il conto delle vendite, la
  riscrittura degli indirizzi, e i DAO che non erano nei piani (foto, registro).

## 2026-12-30 — Tappa K3: la chiave di testo nel motore

- **Nel motore**: `TPspEntityDao` ha `GetByText`, `LoadByText`, `ExistsByText`, `DeleteByText`,
  `FindByText`, `RequireByText`; `TPspEntitySession` ha `GetByText` e `RequireByText`. Sono passaggi
  alla libreria, come gli altri. Il file del sito non è cambiato: `<id name="…"/>` e `key="…"`
  nominavano già una proprietà, che ora può essere un testo. I testi italiani dei messaggi nuovi
  erano entrati con K1 e K2.
- **Prove**: un test nuovo, `KeysOfText` (310), su SQLite e sui tre server: la riga, i rifiuti in
  italiano, la sessione, `Flush`, la porta `TPspEntitySession`, il linguaggio di query; nel test del
  file del sito una classe con `<id>` di testo.
- **Documenti**: `doc/oggetti/dao.md` («Una chiave di testo») e la traduzione.

## 2026-12-30 — Tappa K2: i legami con una chiave di testo

- **Nella libreria** (`pasbernate` `d7846b1`): la colonna di un `Reference`, quella per cui passa
  una lista e la tabella di mezzo di un `ManyToMany` possono contenere una chiave di testo.
  `LoadReference`, `LoadChildren`, `Fetch`, `Need`, le `join` del linguaggio di query, la cascata e
  gli orfani vanno come con un numero: il lavoro era quasi tutto fatto da K1 (le chiavi già testo
  dentro), qui sono caduti i controlli che volevano un intero.
- **Controlli nuovi**: la colonna di un legame e la chiave a cui punta devono essere dello stesso
  tipo (`link-kind`, `link-kind-of`); `link-not-integer` e `link-not-integer-of` sono diventati
  `link-not-key` e `link-not-key-of`. Il tipo dell'altra classe si vede solo guardando i legami
  fino in fondo (`PspCheckLinks`, all'avvio): la classe da sola, con un legame di testo verso una
  chiave intera, sta in piedi (prima era rifiutata subito perché un legame di testo non esisteva).
- **Cascata**: un oggetto legato con la chiave di testo ha la chiave prima di avere la riga, quindi
  «ha la chiave» non dice più «è già nella base». Se la sessione non lo segue, si chiede alla tabella
  (una lettura) e lo si inserisce se manca. Con le chiavi intere la domanda non si fa.
- **Schema**: una colonna che contiene una chiave di testo è `text` (`varchar(190)` su MySQL, dove
  ha un indice), anche nella tabella di mezzo.
- **Prove**: libreria 28 test sulle quattro basi (il nuovo, `TextKeyLinks`: città con chiave intera
  legate a un paese con chiave di testo, nei due versi e con la tabella di mezzo).

## 2026-12-30 — Tappa K1: la chiave di testo nella libreria

- **Nella libreria** (`pasbernate` `706df3c`): dentro, la chiave è un testo (le cifre di un numero o
  il testo stesso, `''` per «nessuna»); quattro funzioni fanno il passaggio (`OrmKeyText`,
  `OrmKeyValue`, `OrmKeyOf`, `BindKey`) e il tipo della proprietà chiave dice come legarla ai
  parametri. Fuori, i metodi con l'intero sono quelli di prima; per una chiave di testo ci sono
  `GetByText`, `LoadByText`, `ExistsByText`, `DeleteByText`, `FindByText`, `RequireByText`, e i due
  della sessione. Ogni tipo rifiuta la classe dell'altro, col nome del metodo giusto. `Save` e
  `Persist` rifiutano una chiave di testo vuota e restituiscono 0. Lo schema scrive `text primary
  key` (`varchar(190)` su MySQL). L'errore `key-not-integer` è diventato `key-kind`; nuovi
  `key-missing`, `key-is-text`, `key-is-integer`, coi testi italiani in `TPspOrmTexts`.
- **La domanda dell'utente a metà tappa** («ma la lettura di interi come testo?») e la nota del side
  agent: il percorso nuovo vale anche per le chiavi intere, che la bottega usa ovunque. Dalla base
  i numeri si leggono e si legano ancora come interi; cambia come la sessione li tiene. Misura
  anticipata da K4 a qui: la bottega compilata con la libreria di prima e con la nuova, stessa base,
  senza `--dev`, tre giri a turno, `ab -k` (richieste al secondo, mediane):

  | Pagina | Connessioni | Prima | Dopo | |
  |---|---|---|---|---|
  | scheda di un prodotto | 1 | 1 339 | 1 319 | −1,5% |
  | scheda di un prodotto | 8 | 7 101 | 7 154 | +0,7% |
  | categoria | 1 | 1 034 | 1 029 | −0,5% |
  | categoria | 8 | 5 382 | 5 324 | −1,1% |
  | pagina iniziale | 1 | 392 | 396 | +1,0% |
  | pagina iniziale | 8 | 2 109 | 2 098 | −0,5% |
  | pagina di un'etichetta | 1 | 1 917 | 1 883 | −1,8% |
  | pagina di un'etichetta | 8 | 9 987 | 10 040 | +0,5% |

  Nei due versi e dentro l'oscillazione fra un giro e l'altro: nessun costo che si veda. Sono pagine
  di lettura: le scritture (`Flush`, i salvataggi dall'area) non sono state misurate.
- **Prove**: libreria 27 test su SQLite, PostgreSQL, MariaDB e MySQL (il test nuovo, `TextKeys`: riga,
  errori, sessione, `Flush` della sola colonna cambiata, linguaggio di query, schema).
- **Da sapere**: su MySQL e MariaDB i testi si confrontano senza badare alle maiuscole, nella
  sessione sì: `'IT'` e `'it'` sono una riga lì e due oggetti qui. `SaveOrUpdate` con una chiave di
  testo prova sempre prima l'aggiornamento (dalla chiave non si capisce se la riga è nuova). I
  legami verso una classe con chiave di testo sono la tappa K2.

## 2026-12-30 — Piano nuovo, e tappa K0: lettura per le chiavi di testo

- **Il piano** (approvato dall'utente): chiavi di testo (K0–K4), enumerazioni e convertitori (C0–C3),
  e in fondo la chiusura di ciò che TX4 aveva lasciato aperto (F1–F3). Tappe e scelte in `ROADMAP.md`.
- **Che cosa c'è oggi nella libreria**: la chiave è un `Int64` in circa centocinquanta punti di
  `pasbernate.core.pas`: i metodi pubblici (`Get`, `Find`, `Require`, `Exists`, `Delete`,
  `Persist` che la restituisce), l'oggetto seguito (`TOrmTracked.Key`), le liste conosciute e i gruppi
  di `Need` (`TList<Int64>`), le letture dei legami (`ReadRelated`, `ReadThrough`), i parametri
  `:k` delle scritture, il tipo di `p.Legame.id` nel linguaggio di query. Il piano rifiuta una chiave
  che non sia un intero (`key-not-integer`) e un legame la cui colonna non lo sia; lo schema scrive la
  chiave come colonna riempita dalla base. La mappa degli oggetti li cerca già per nome di classe più
  chiave scritta come testo.
- **Disegno scelto**: dentro la libreria la chiave è un testo canonico (il numero scritto in cifre, o
  il testo stesso; `''` vuol dire «nessuna», al posto dello zero), e il tipo della proprietà chiave
  dice come legarla ai parametri. Così c'è un solo percorso per i due tipi, senza liste di record.
  Fuori, i metodi con l'intero restano uguali e si aggiungono quelli `…ByText`; chiamare quelli del
  tipo sbagliato è un errore col suo messaggio. Una chiave di testo la dà chi crea l'oggetto: vuota,
  `Persist` la rifiuta. Costo: contenuto, si procede. Da misurare a K4: se scrivere e rileggere i
  numeri come testo pesa sulle pagine del negozio.

## 2026-12-30 — La prova dell'annullamento nella bottega

- **Chiesta dall'utente** dopo TX4, che l'aveva lasciata fra le cose non provate. Nella prova della
  bottega (`CategoriesAndNewProducts`) una verifica nuova: uno script mette nella base di prova un
  trigger che rifiuta l'etichetta «broken»; il modulo del prodotto è salvato con un nome nuovo, una
  caratteristica nuova e quell'etichetta. `TProductService.SaveProduct` scrive prodotto e
  caratteristiche, poi la base rifiuta l'etichetta: la risposta è 500, e dopo il prodotto ha il nome
  di prima, nessuna caratteristica e le etichette di prima; un salvataggio successivo riesce. Il
  sito non è cambiato: il guasto lo dà la base, non un interruttore nel codice.
- **Controprova**: tolto `[Transactional]` da `SaveProduct` e ricompilato, la verifica fallisce (il
  nome resta quello nuovo e la caratteristica c'è: ogni DAO aveva confermato per conto suo).
  Rimesso l'attributo, passa. Il conto della bottega è 277.
- **Non provato**: l'annullamento di `CreateProduct` e quello dell'ordine (`TOrdineDao.Scrivi`) dal
  sito; sugli altri tre server delle basi (la prova della bottega gira su SQLite).

## 2026-12-30 — Tappa TX4: la bottega con le transazioni dichiarate

- **I quattro DAO**: `TCategoriaDao.Scambia(Prima, Seconda)`, `TOrdineDao.Scrivi(Carrello, Dati, …)`,
  `TProdottoDao.Crea` e `Aggiorna`, `TSchedaTecnicaDao.Scrivi` e `ScriviEtichette` portano
  `[Transactional]` e sono `virtual`. I campi d'appoggio (`FPrima`, `FCarrello`, `FInScrittura`,
  `FNomi`…) e i metodi senza parametri che `InTransaction` chiamava non ci sono più: ciò che il
  metodo deve scrivere gli arriva come parametro. Nella bottega non resta nessuna `InTransaction`.
- **Chiamata dalla stessa classe**: `Sposta` chiama `Scambia`, `TOrdineDao.Crea` chiama `Scrivi` (e ferma
  «giacenza finita» dopo che la transazione è stata annullata). In Spring una chiamata così scavalca
  il proxy; qui la transazione è nella sottoclasse scritta dal generatore, e vale.
- **Il servizio**: `TProductService` (`services/productservice.pas`, nomi in inglese come gli altri
  servizi), con `CreateProduct` e `SaveProduct` `[Transactional('db=bottega')]`: prodotto,
  caratteristiche ed etichette, tutto o niente; le transazioni dei DAO si uniscono alla sua. Riceve
  i DAO per tipo, e il controller dell'area riceve lui. `TProdottoDao.Insieme` e i tre metodi
  d'appoggio del controller non ci sono più; il modulo arriva al servizio come `TProductDraft`.
  La base è detta per nome (`db=bottega`): un servizio non ha una base sua, e senza l'opzione
  varrebbe «l'unica base del sito».
- **Prove**: giro completo coi tre server delle basi (309 test), prove dal vivo 210, 10, 5 e 276,
  risposte registrate 234: le attese non sono cambiate. **Non provato**: l'annullamento dentro il
  sito (non c'è una verifica che faccia fallire il salvataggio a metà: lo provano i test del motore,
  `DeclaredTransactions`).

## 2026-12-30 — Tappa TX3: `requires-new`

- **La lettura prima di cominciare** (il piano chiedeva di fermarsi se costava troppo): `pspdb` teneva
  una connessione per nome di base, ma nulla impediva di tenerne due; il segno «solo da annullare»
  era per nome e andava messo da parte con la connessione; e la libreria dell'ORM cerca i suoi
  oggetti nella sessione a ogni uso (`OrmIdentityMapOf(Db())`), quindi cambiare `Attachment` basta
  a darle oggetti nuovi. Costo contenuto: fatta.
- **Come**: `TPspDbSession.Suspend(Base)` toglie dalla sessione la connessione con la sua transazione
  aperta, il suo segno e chi segue gli oggetti; la richiesta successiva di quella base prende
  un'altra connessione dal deposito (o ne apre una). `Resume` rimette tutto com'era e rende la seconda
  al deposito. Una messa da parte e mai ripresa torna al deposito a fine pagina. In `pspdao`
  `PspTransactionBegin` con `RequiresNew` fa `Suspend` solo se una transazione c'è; `Leave` e `Fail`
  riprendono dopo la conferma o l'annullamento. Se il metodo fallisce, la transazione di fuori non è
  segnata (non ci si era uniti): decide chi riceve l'eccezione.
- **SQLite**: le due transazioni sono due clienti dello stesso file, e chi ha scritto lo tiene fino
  alla fine. Provato: se quella di fuori non ha ancora toccato la base, quella nuova scrive e
  conferma; se ha già scritto, quella nuova aspetta i due secondi di `PspDbBusyTimeoutMs` ed è
  rifiutata. È un limite di SQLite (col giornale di sempre; non provato con WAL), scritto in
  `doc/oggetti/dao.md`. Una base in memoria è rifiutata subito, con un messaggio suo (scritto, non provato: le basi di prova sono file).
- **Server**: PostgreSQL, MariaDB e MySQL scrivono da tutte e due le transazioni; annullata quella di
  fuori resta la riga di quella nuova (test `ASecondConnectionInsideAPage`).
- **Prove**: 309 test (uno nuovo in `db.tests`; il controller delle transazioni dichiarate e
  `FlushOnOneBase` allargati: gli oggetti seguiti fuori non sono scritti dalla transazione nuova).
  Non provato: due `requires-new` una dentro l'altra; il tempo che una seconda connessione costa a
  una pagina che la usa spesso.

## 2026-12-29 — Tappa TX2: sola lettura e base per nome

- **Che cosa**: `[Transactional('read-only')]` e `[Transactional('db=nome')]`, anche insieme, separate
  da una virgola. Le legge `PspTransactionEnter` a ogni chiamata e le controlla il generatore alla build
  (un'opzione sconosciuta è un errore con file, classe e metodo).
- **Sola lettura, due difese**: `TPspDbStatement.Execute` rifiuta la scrittura prima che arrivi alla
  base, con lo stesso testo per ogni motore; e la base la rifiuterebbe comunque. Per la seconda la
  libreria `basedb` ha `TDbConnection.BeginReadOnly` (commit `d30e7c0`, 33 test): `BEGIN READ ONLY` su
  PostgreSQL, `START TRANSACTION READ ONLY` su MySQL e MariaDB, e su SQLite, che non ha una
  transazione così, `PRAGMA query_only`, tolto alla fine della transazione anche quando è il deposito
  delle connessioni ad annullarne una lasciata aperta (le connessioni restano fra le pagine: senza,
  la pagina dopo non potrebbe scrivere).
- **Il DAO generico** lì dentro non scrive: `TPspDbSession.Commit` non chiama chi segue gli oggetti, e
  `TPspOrmDatabase.InTransaction` risponde no alla libreria, che così non scrive prima di una ricerca.
  Ciò che è cambiato resta da scrivere, come con `FlushMode.MANUAL` di Hibernate; un `Flush` chiesto lì
  dentro è rifiutato.
- **Unirsi**: un metodo di sola lettura chiamato dentro una transazione che scrive si unisce a quella
  com'è (scelta di Spring); non è un errore.
- **Non esposto alle pagine**: `BeginReadOnly` e `ReadOnly` sono di `TPspDbSession`, non dell'oggetto `DB`
  delle pagine.
- **Prove**: i due test di TX1 allargati (il controller di prova: lettura, scrittura rifiutata, la
  connessione che dopo scrive di nuovo, base per nome, base che manca, unione a una transazione che
  scrive), e `FlushOnOneBase` coi tre server per il DAO generico. Non misurato il costo di leggere le
  opzioni a ogni chiamata (qualche operazione sul testo).

## 2026-12-29 — Tappa TX1: `[Transactional]` sui metodi di DAO e servizi

- **Perché**: dal confronto con Spring, la prima cosa che chi viene da lì cerca. Con `InTransaction` il
  lavoro è un metodo senza parametri, e ciò che gli serve va copiato prima nei campi del DAO.
- **Come**: Blaise accetta gli attributi ma non ha proxy né riflessione, quindi la transazione la apre
  una sottoclasse scritta dal generatore. `pspbeangen` legge `[Transactional]` davanti a un metodo
  `virtual` di una classe che deriva da `TPspDao` o `TPspService`, ne ricopia l'intestazione com'è
  (qualunque tipo, anche `var` e `out`: per questo l'unità generata prende anche le unità della `uses`
  di quella della classe) e scrive `TClasse_Transactional`, che il collegamento per il file del sito
  crea al posto di `TClasse`. Le mosse sono tre funzioni nuove di `pspdao` (`PspTransactionBegin`,
  `Leave`, `Fail`, più `PspTransactionEnter` che sceglie la base), e `InTransaction` è riscritta sopra
  le stesse: un comportamento solo, non due da tenere uguali.
- **La base**: quella del DAO (`TransactionDatabase`: per `TPspEntityDao` la base della sua classe), e
  per un servizio l'unica del sito (`TPspDbSession.OnlyDatabase`); con più basi il metodo fallisce
  dicendolo. La base nominata nell'attributo è di TX2.
- **L'oggetto creato a mano** (nota del side agent): `TClasse.Create` dà la classe originale, e il
  metodo girerebbe senza transazione. Scelta: il generatore rifiuta un sito che lo fa, per la classe e
  per chi ne deriva, in tutte le unità che legge (cerca `TClasse.Create` anche nella parte
  `implementation`). Non vede il programma né i test del sito: lì resta la regola scritta
  (`doc/oggetti/dao.md`). Un test del motore mostra tutti e due i casi: creato a mano la riga scritta
  prima dell'errore resta, creato dal collegamento no.
- **Il nome della classe**: l'oggetto è `TClasse_Transactional`, e tre punti del motore cercavano per
  `ClassName` (la descrizione per le pagine, il piano del file del sito, il logger `site.…`): ora
  passano da `PspSiteClassName`, che toglie il suffisso.
- **Scelte piccole**: l'attributo si eredita (chi deriva ha la sua sottoclasse, anche se ridefinisce il
  metodo senza ripeterlo); due metodi con l'attributo e lo stesso nome, `overload`, i valori
  predefiniti e un metodo `private` sono rifiutati; un'opzione fra parentesi oggi è sempre un errore.
  A differenza di Spring una chiamata dall'interno dello stesso oggetto passa dalla transazione.
- **Prove**: 308 test (due nuovi: `TransactionalMethods` sul testo del generatore e i suoi rifiuti,
  `DeclaredTransactions` su un DAO, un servizio che lo usa e un controller, col file del sito dei
  test). Non provato: il DAO generico con l'attributo dentro un sito (lo farà la bottega in TX4).

## 2026-12-29 — Tappa V: il progetto vuoto (`examples/starter`, `tools/new-site.sh`)

- **Perché**: dal confronto, rifare il quickstart di Spring col controller chiedeva sette passi e un
  esempio da svuotare. L'utente ha chiesto un progetto vuoto pronto all'uso, con una pagina e un
  controller hello, insieme al piano delle transazioni dichiarate (V, TX1–TX4, approvato).
- **`examples/starter`**: `www/index.psp` (saluta, con `?name=`), `THelloController` su `/hello` (testo
  semplice, come il quickstart), `context.xml` con l'indirizzo e la politica dei contenuti, `run.sh`, le
  prove dal vivo (5 verifiche). Senza base di dati né migrazioni: un sito parte anche senza `--db`
  (provato qui per la prima volta). Nomi in inglese.
- **`tools/new-site.sh CARTELLA [NOME]`**: copia lo starter col nome scelto (programma, unità generata,
  prove), mette il motore e `testclient` fra le dipendenze, lascia un `build.sh` che chiama generatore
  e PasBuild e un README; installa il motore nel deposito locale di PasBuild solo se il repository è
  cambiato dall'ultima volta (un file di stato sotto `~/.cache/psp`). Rifiuta una cartella non vuota e
  un nome che non può essere un'unità Pascal.
- **Provato fuori dal repository** (`~/.cache/psp/quickstart`): `new-site.sh` 221 secondi la prima volta
  (l'installazione), 0,02 la seconda; `./build.sh` 40 secondi; «Hello World!» e «Hello Amy!» dalla
  pagina e dal controller; `./build.sh livetest` nel sito nuovo: ALL OK (5 checks). Il quickstart
  passa da sette passi a tre.
- **Errore mio per strada**: la prima stesura dello script aveva i testi del `build.sh` e del README
  dentro lo script, con le fughe di tre linguaggi una dentro l'altra, e non partiva; ora sono due file
  a parte (`tools/new-site/`) con segnaposto.
- **Conti**: le prove dal vivo sono quattro righe (210, 10, 5, 276).

## 2026-12-29 — Il confronto con Hibernate e Spring Framework

- **Perché**: G1–G6 aspettano la risposta alla issue 300 (utente, 2026-12-29). Nel frattempo l'utente
  vuole l'attenzione sui due progetti a cui ci siamo ispirati: prima un confronto verificato, poi le tappe.
- **Che cosa**: `doc/CONFRONTO_HIBERNATE_SPRING.md`. Gli indici dei due riferimenti scaricati e letti
  per intero (Hibernate ORM User Guide 7.4.18, 915 voci; Spring Framework 7.1.1, 462), e per ogni voce
  «c'è, in parte, manca, non serve», cercando nel codice di `pasbernate` e del motore. Dei capitoli è
  stato letto l'indice, non il testo: è scritto.
- **Ciò che la prima lettura a memoria aveva sbagliato**, corretto dalla ricerca nel codice: le pagine
  nelle query ci sono (`SetFirst`, `SetMax`), `DeleteOrphans` c'è, la durata degli oggetti iniettati
  (`request`, `singleton`) e `autowire` ci sono, CORS c'è.
- **Il quickstart di Spring rifatto** fuori dal repository (`~/.cache/psp/quickstart`): con le sole
  pagine due passi (un file, `pspd`); col controller compilato sette, seguendo il README dello
  scheletro, che è andato al primo colpo (installare il motore 3 minuti e 40, compilare 42 secondi).
  Il primo tentativo con la pagina è fallito: `var` dentro `<% %>`.
- **Che cosa ne esce**: nove candidati in ordine, in fondo al documento; in cima le transazioni
  dichiarate sui servizi, le chiavi non intere, H6d. La scelta è dell'utente.

## 2026-12-29 — La nota sulle fibre inviata all'autore di Blaise (issue 300)

- **Che cosa**: con l'OK dell'utente («se la bozza è aggiornata con tutti i dati dei test odierni, manda
  pure») la bozza è diventata la issue 300 di `graemeg/blaise`: `TTcpConn.Read`, la domanda sulle
  stringhe condivise, le fibre che aspettano un socket. Programmi (`scale.pas`, `reads.pas`,
  `pingpong.pas`, `pgproto.pas`) e i due diff in due commenti, dentro `<details>`.
- **Controlli prima dell'invio**: i numeri di macOS riletti contro l'esito del giro; corretta una frase
  («20–27% su TCP e nulla sulla socketpair» era impreciso: 19–27% di tempo in meno su TCP, sulla
  socketpair fra l'11% in più e l'8% in meno); rimisurati su Linux i thread che bloccano (4 coppie su 8
  thread: 0,77–0,78 s, tre volte); sul `master` di oggi (`bb3a18f0`, 148 commit dopo `6d6f9b6a`)
  `net.tcp.pas`, `BytesToString` e le quattro unità dei diff sono uguali (le misure non sono rifatte
  lì, ed è scritto); i diff rifatti con intestazioni senza percorsi di questa macchina e riapplicati
  agli originali (danno i file provati, byte per byte).
- **Errore mio**: il primo invio non è partito, perché gli apici rovesciati del titolo sono stati letti
  dalla shell; nulla era stato creato (controllato prima di riprovare).

## 2026-12-29 — Le correzioni alle fibre provate su macOS (kqueue)

- **Perché**: nella bozza per l'autore di Blaise il reattore di kqueue era «non provato». L'utente ha un Mac
  mini (arm64, 10 processori): uno script (`~/.cache/psp/mac-fibre/prova-fibre.sh`, provato prima qui su
  Linux) scarica Blaise, lo compila al commit `6d6f9b6a`, fa girare gli 87 test delle unità asincrone con le
  unità originali e con quelle corrette, e misura con `pingpong`, un programma nuovo senza base di dati:
  coppie di fibre che si parlano su una `socketpair` o su TCP locale (anche con thread che bloccano, per
  confronto).
- **Linux, il costo in processore** (nota del side agent: con 24 thread le fibre corrette finiscono in un
  quinto del tempo ma usano il doppio del processore, quasi tutto nel sistema): non è un ciclo a vuoto. 12
  coppie su 24 thread, stesso lavoro: thread che bloccano 0,31 s e 4,1 s di sistema; fibre corrette 1,04 s
  e 8,4; fibre di oggi 4,74 s e 3,0. Metà di quel tempo lo pagano anche i thread che dormono; il resto sono
  le due chiamate in più per attesa. Contate con `strace` (scompattato senza root), le chiamate della
  versione corretta sono meno di quelle di oggi. Su TCP le correzioni tengono: 24 coppie su 24 thread da
  5,1 a 0,98 s.
- **macOS, primo esito**: le stesse correzioni peggiorano. 24 coppie su 10 thread: 4,87 → 8,5 s, sistema da
  3,2 a 66 s; con un thread solo 4,37 → 3,96. I test passano uguali con e senza (87 su 87 una volta alzato
  il tetto dei file aperti: con i 256 di macOS uno fallisce anche senza correzioni).
- **Dove va il tempo** (`sample` di macOS, tre secondi): oggi i thread dormono; con le correzioni nessuno
  dorme e i campioni passano per la registrazione e la rimozione dei filtri (`Add` 2 478, `Remove` 2 587),
  non per l'attesa (255): il reattore kqueue fa quattro `kevent` per attesa.
- **Variante con una sola `kevent` per attesa** (`patch-kevent1/`: il filtro si registra `EV_ONESHOT`, il
  sistema lo toglie quando consegna l'evento; scritta qui senza poterla eseguire, compilata per macOS da
  Linux, provata sul Mac: 87 test, tre giri su tre). Secondi, oggi | corrette | corrette con una `kevent`:
  24 coppie su 10 thread, socketpair 4,87 | 8,5 | 5,4; TCP 6,65 | 9,1 | 5,4; 24 su 4, socketpair 4,55 | 8,3
  | 4,73; TCP 6,67 | 7,0 | 4,88; 4 su 8, socketpair 4,98 | 7,65 | 4,56; TCP 7,4 | 7,2 | 5,75.
- **Esito**: su macOS, con la variante, le correzioni pareggiano sulla socketpair e guadagnano il 20–27%
  su TCP, con sei volte il tempo di sistema (TCP, 10 thread: 6,5 → 41 s). Lontano da Linux (da quattro a
  cinque volte più veloce): lì svegliare un thread costa molto di più (thread che bloccano, 4 coppie su 8
  thread: 2,3 s contro 0,77 su Linux).
- **Errori miei nello script**: il primo `sample` ha misurato la shell e non il programma (`$!` dopo una
  sottoshell: la regola di `CLAUDE.md` sui server di prova); nel modo TCP più fibre aspettavano lo stesso
  socket in ascolto e il programma non finiva (il reattore tiene un solo in attesa per descrittore: ora
  accetta una fibra sola).
- **Bozza per l'autore** (`~/.cache/psp/segnalazione-scala/BOZZA.md`): aggiornata con il costo in
  processore, il TCP, macOS e la variante (`fibre/kqueue-oneshot.diff`, `fibre/pingpong.pas`, i quattro
  `esito-macos-*.txt`). Non inviata. Nel repository non cambia nulla oltre ai documenti.

## 2026-12-28 — La cartella dei documenti divisa per argomento

- **Perché** (utente): `TECNICO.md`, `OGGETTI.md`, le loro traduzioni e `HISTORY.md` erano diventati troppo
  grandi. Piano approvato in quattro tappe (D1–D4), con le scelte: `TECNICO.md` e `OGGETTI.md` restano
  come indici (le menzioni nel codice continuano a valere) e il testo va in una cartella per argomento;
  nomi italiani in `doc/`, inglesi in `doc/en/`, uno a uno; `HISTORY.md` tiene il periodo in corso;
  `MANUALE.md` resta intero; le scelte aperte escono da `NEXT_SESSION.md`.
- **Come**: il testo si sposta senza riscriverlo (cambia solo il livello dei titoli). Uno script controlla
  che ogni riga del file di prima stia in uno e un solo file di dopo, nelle due lingue, e che ogni
  collegamento relativo porti a un file che c'è.
- **D1, `OGGETTI.md`** (1 987 righe): resta l'indice (232 righe: la classe, il generatore, i tipi, il
  programma) e otto file in `doc/oggetti/`: `programma.md`, `controller.md`, `moduli-e-tabelle.md`,
  `dao.md`, `dao-mappatura-e-query.md`, `file-del-sito.md`, `autenticazione.md`, `bottega.md`; lo stesso
  in `doc/en/objects/`. Il DAO generico (567 righe) è in due file.
- **D2, `TECNICO.md`** (1 844 righe): resta l'indice (299 righe: struttura e comandi, unità del motore,
  opzioni del server, formato delle pagine, oggetti, sicurezza) e dieci file in `doc/tecnico/`:
  `interprete.md`, `http.md`, `stato-e-lavori.md`, `registri.md`, `sessioni-e-file.md`, `posta.md`,
  `dati.md`, `prove.md`, `blaise-difetti.md`, `non-verificato.md`; lo stesso in `doc/en/technical/`. I
  conti delle verifiche e le opzioni restano nell'indice.
- **D3, `HISTORY.md`** (5 619 righe): tiene le voci dal 25 dicembre; le altre sono in `doc/storia/`, quattro
  file per periodo (`2026-12-22_24.md`, `2026-12-18_21.md`, `2026-12-09_13.md`, `2026-12-07_08.md`), ognuno
  dal più recente. Chi cita «`HISTORY.md`, 2026-12-18» trova in cima a `HISTORY.md` dove guardare.
- **D4, `NEXT_SESSION.md`** (447 righe, 39 KB caricati a ogni sessione): tiene «Che cosa si fa dopo» e
  «Aspettano una risposta da fuori» (129 righe, 12 KB). Le scelte aperte, «Non provato» e l'elenco per Active
  Mind sono in `DA_DECIDERE.md`, che non si carica da solo (`CLAUDE.md` dice quando aprirlo). Le ultime
  due sezioni non erano nel piano: le ho messe lì perché nessuna delle due serve a ogni sessione.
  Aggiornati `CLAUDE.md`, i due README e i rimandi nei documenti. Lasciati com'erano i commenti nel codice
  che citano `doc/HISTORY.md` con una data di prima del 25.
- **Totale**: i quattro file grossi (5 619, 1 987, 1 844 e 447 righe) sono ora 1 577, 232, 299 e 129; il
  file più lungo della cartella, a parte la cronologia, è `NOTE_TAPPE.md` (1 088, archivio).

## 2026-12-28 — Le fibre di Blaise: dove va il tempo, e una correzione provata su una copia

- **Richiesta** (utente): prima di decidere su G1–G6, vedere se le fibre si possono correggere perché il
  Pascal vada più forte; se sì, aggiornare la bozza per l'autore di Blaise con i numeri del confronto.
- **Che cosa ho trovato** leggendo `async.io.pas`, `async.fibers.pas`, `async.reactor.epoll.pas` (commit
  `6d6f9b6a`): ogni attesa di un socket fa due `epoll_ctl` (ADD e DEL); un solo thread per volta aspetta
  nel reattore; ogni fibra pronta passa dalla coda globale (un lucchetto), sveglia sempre il thread 0
  (`futex`, che dorma o no) e scrive nell'`eventfd`, che fa tornare a vuoto la prossima `epoll_wait`;
  `GTaskMtx` preso due volte a giro; un thread senza lavoro guarda due volte la coda di tutti gli altri.
- **Correzioni**, su una copia delle unità (`~/.cache/psp/g0/patch`; gli strumenti di lavoro non sono
  toccati): 1 si sveglia un thread che dorme davvero; 2 un reattore per thread, e la prima fibra pronta
  resta sul thread che l'ha trovata; 3 una `epoll_ctl` per attesa (il descrittore resta registrato,
  `EPOLLONESHOT`); 4 nessun lucchetto a ogni giro; 5 due sole code guardate a giro da chi non ha lavoro.
- **Misura** (prototipo `pgproto`, giri di tre letture al secondo, mediana di tre; fibre, thread |
  `libpq` | Pascal che blocca | Pascal sulle fibre oggi | corrette):

  | fibre, thread | `libpq` | Pascal che blocca | fibre oggi | fibre corrette |
  |---|---|---|---|---|
  | 8, 24 | 46 110 | 46 852 | 25 417 | 42 667 |
  | 24, 24 | 79 602 | 82 616 | 37 008 | 72 617 |
  | 96, 24 | 82 333 | 83 045 | 52 117 | 78 303 |
  | 24, 4 | 26 505 | 27 242 | 28 219 | 67 701 |
  | 96, 4 | 26 403 | 26 172 | 30 113 | 67 133 |
  | 24, 1 | 7 638 | 7 903 | 27 149 | 30 534 |

  Con le istruzioni preparate (blocca | oggi | corrette): 8/24 90 652, 34 006, 76 923; 24/24 151 899,
  41 703, 119 701; 96/24 145 455, 56 206, 104 121; 24/4 51 064, 32 922, 83 333; 96/4 48 290, 35 582,
  74 766; 24/1 14 423, 29 091, 35 714. A tappe, 24 fibre su 24 thread: 37 000 oggi, 54 800 con la sola 1,
  62 500 con 1–3, 72 600 con tutte.
- **Esito**: con 4 thread le fibre corrette vanno 2,4 volte il socket che blocca; con 24 thread si
  avvicinano (88–94%, 72–85% con le istruzioni preparate) ma non lo superano: restano una `epoll_ctl` e
  una `epoll_wait` per ogni `recv`.
- **Il nostro server** gira sullo stesso scheduler: `pspd` ricompilato contro la copia
  (`~/.cache/psp/g0/pspd-fib`), richieste al secondo con `ab -k`, oggi → corretto, a 8, 24 e 96
  connessioni. File statico, 24 thread: 59 613 → 96 385, 79 903 → 129 659, 103 466 → 126 480; pagina
  `index.psp`: 35 240 → 46 239, 48 745 → 68 525, 78 531 → 77 009. Con `--threads=4`: file 35 522 →
  92 515, 44 511 → 93 019, 59 090 → 93 423; pagina 30 247 → 45 216, 35 318 → 44 852, 39 401 → 43 838.
  La pagina con tre letture su PostgreSQL (`libpq`, che blocca) non cambia: 24 thread 27 989 → 28 253 a
  24 connessioni; 4 thread 14 342 → 15 077.
- **Verifiche**: i test di Blaise per quelle unità (87, otto unità di prova) passano contro la copia,
  cinque giri su cinque; al primo giro ne falliva uno (`TestModify_ToWritable`: una mia svista in
  `Modify`, corretta). Le 210 verifiche dal vivo del server passano col `pspd` ricompilato (poi ho
  rimesso il programma di prima, e tolto da `memory-checks.log` le otto righe di quel giro: non erano
  del programma del progetto).
- **Non fatto**: il reattore di kqueue; la tabella dei descrittori (8 MB di indirizzi per reattore, tetto a
  1 048 576); l'equità fra le fibre; i timer; una prova di ore. È una proposta, non una patch pronta (nota
  del side agent): finché Blaise non cambia, nel repository non entra nulla.
- **Bozza per l'autore** (`~/.cache/psp/segnalazione-scala/BOZZA.md`): aggiunto il punto 3 con le tabelle,
  il percorso trovato, le cinque correzioni, ciò che è provato e ciò che no; allegati in `fibre/` il
  prototipo e la differenza (`fibers-proposal.diff`). Non inviata.

## 2026-12-28 — Cliente PostgreSQL in puro Pascal: la prova delle fibre, prima di G1

- **Perché prima** (nota del side agent): con S5 fatta, il cliente in Pascal può dare velocità solo
  se non tiene fermo un thread mentre aspetta la base. Era G5: l'ho anticipata col prototipo
  (`~/.cache/psp/g0/pgproto.pas`, modo `conc`), prima di scrivere la libreria.
- **Prova**: N fibre nello scheduler a più thread di Blaise (`RunSchedulerMC`, quello del server),
  ognuna con la sua connessione e i suoi giri di tre letture; il filo è un socket che blocca (la
  fibra tiene fermo il thread, come oggi con `libpq`) oppure le primitive delle fibre
  (`FiberRecvT`, `FiberSendT`: la fibra si ferma e il thread serve le altre). Giri al secondo,
  mediana di tre, somme controllate:

  | fibre, thread | `libpq` | Pascal che blocca | Pascal sulle fibre | blocca, preparate | fibre, preparate |
  |---|---|---|---|---|---|
  | 8, 24 | 45 134 | 46 852 | 25 580 | 91 691 | 33 898 |
  | 24, 24 | 81 494 | 82 759 | 36 117 | 151 899 | 43 282 |
  | 96, 24 | 84 211 | 85 409 | 52 922 | 142 433 | 58 968 |
  | 24, 4 | 26 446 | 27 042 | 29 179 | 51 502 | 33 520 |
  | 96, 4 | 25 668 | 26 087 | 30 284 | 48 338 | 35 372 |

- **Esito**: coi 24 thread di questa macchina le fibre vanno la metà del socket che blocca, e con
  le istruzioni preparate un terzo; consumano anche più CPU (2,5 s contro 1,7 s). Con 4 thread
  vincono del 10–15% senza istruzioni preparate e perdono del 30% con. Con un thread solo e 24
  connessioni vincono di molto (27 027 contro 7 571): un thread che ne serve tante è il loro caso.
  Una fibra sola su un thread: 6 906 contro 7 582.
- **Lettura**: il costo è nel fermare e riprendere una fibra fra più thread, non nel protocollo
  (`libpq` e Pascal che blocca sono pari in ogni riga). È lo stesso segno della prova del
  2026-12-18 coi pezzi del server di Blaise (15–25% più piano).
- **Non misurato**: dentro `pspd` vero; una base in rete, dove l'attesa è più lunga e fermare un
  thread costa di più.

## 2026-12-28 — Istruzioni preparate tenute da parte, tappa S5: PostgreSQL

- **Perché adesso**: G0 ha mostrato che su PostgreSQL il guadagno sta qui e non nel cliente; l'utente
  ha chiesto di farla subito con `libpq` e di portare avanti in parallelo il cliente in Pascal, per
  rifare poi le stesse misure.
- **Libreria `basedb`** (commit `e0223a4`, 32 test): `TPgStatement.Reset`. La prima volta
  un'istruzione parte intera, come prima; quando la connessione la riprende dalla cache, la prepara
  sul server con un nome suo (`PQprepare`) e da lì la lega ed esegue (`PQexecPrepared`). Così
  un'istruzione usata una volta non costa un giro di rete in più. Firme delle funzioni rilette sulla
  documentazione di libpq (versione 19, 2026-12-28).
- **Tipi dei parametri**: PostgreSQL li fissa quando prepara. Il driver ricorda con quali tipi ha
  preparato e, se un uso ne porta altri (un numero, poi un nullo), rilascia e riprepara.
- **Tabella cambiata**: provato che serve. Dopo un `alter table` una `select *` preparata risponde
  «cached plan must not change result type» (stato 0A000): il driver riprepara una volta. Dentro una
  transazione l'errore l'ha già annullata, e lo si vede.
- **Rilascio**: un'istruzione che esce dalla cache è tolta anche dal server (`DEALLOCATE` col nome
  nostro, un numero: nessun valore nel testo); il test conta le righe di `pg_prepared_statements`.
- **Da ricordare**: una connessione su cui un'istruzione fallisce non tiene più nulla (era già
  così: quella connessione non torna nel deposito).
- **Misura** (`pspd`, pagina con tre letture, spenta → accesa, richieste al secondo con 1, 8 e 24
  connessioni, mediana di tre): 3 061 → 4 258 (+39%), 15 692 → 19 763 (+26%), 23 868 → 28 056
  (+18%). In chiaro (`PGSSLMODE=disable`): 3 421 → 4 735, 17 255 → 21 746, 27 066 → 30 906. Sono i
  numeri da rifare quando il cliente in Pascal sarà sotto `basedb`.
- **Verifiche**: libreria 32 test coi tre server; 306 test del motore, prove dal vivo 210, 10 e
  276, 234 risposte registrate, senza `BASEDB_SRC`.

## 2026-12-28 — Cliente PostgreSQL in puro Pascal, tappa G0: misura e prototipo

- **Il piano** (approvata la sola G0, con uscita: fermarsi se il prototipo è oltre il 10% più lento di
  `libpq`): un cliente del protocollo di PostgreSQL scritto in Pascal, in una libreria nuova, accanto
  al driver di oggi. Nessun codice nel repository: il prototipo è in `~/.cache/psp/g0/pgproto.pas`.
- **Prototipo**: avvio senza parola d'ordine, poi le tre letture di una pagina di prova col
  protocollo esteso (Parse, Bind, Describe, Execute, Sync in un invio, come `PQexecParams`), su tre
  fili: socket che blocca, `TTcpConn` di Blaise, le primitive delle fibre (`FiberRecvT`,
  `FiberSendT`) col nostro buffer. Formati dei messaggi riletti sulla documentazione di PostgreSQL
  (pagine della versione 19, lette il 2026-12-28). Stesse risposte di `libpq` in tutti i modi.
- **Misura** (un programma, una connessione, 20 000 giri di tre letture, mediana di cinque, in
  millisecondi; server sulla stessa macchina): `libpq` chiamata direttamente, in chiaro 2 520;
  Pascal su socket che blocca 2 510; Pascal sulle primitive delle fibre 2 557 (fuori da uno
  scheduler: aspetta con `poll`); Pascal su `TTcpConn` 2 614. **Alla pari è un pareggio**: il
  tempo è quasi tutto del server. CPU del cliente: 0,14 s `libpq`, 0,21 s Pascal.
- **Due confronti sbagliati corretti per strada**. Il primo numero dava il Pascal avanti del 30%:
  `libpq` senza `sslmode` sceglie da sé «prefer» e col server di prova cifra in TLS (3 409 ms
  passando da `basedb`, 3 085 diretta), mentre il prototipo parlava in chiaro. E il modo `libpq`
  passava da `basedb`, il prototipo no (nota del side agent): lo strato di `basedb` vale 250 ms su
  2 774, il 9%, e un driver nuovo lo pagherà uguale.
- **Dove sta il guadagno**: le istruzioni tenute preparate sul server (Parse una volta sola): 1 312
  ms contro 2 510, quasi il doppio dei giri. È ciò che oggi su PostgreSQL manca. Con `libpq` si
  avrebbe lo stesso con `PQprepare` e `PQexecPrepared`, senza scrivere un cliente: non misurato.
- **Profilo con PDR** della pagina con tre letture su PostgreSQL (`pspd` con `--debug-opdf`, 79
  campioni utili su 120): il 63% del tempo della pagina è dentro `PQexecParams`, cioè quasi tutto
  attesa del server; interprete e strati nostri il resto.
- **Non misurato**: le fibre dentro lo scheduler del server con molte connessioni (è G5); il TLS
  scritto in Blaise; l'accesso con parola d'ordine.

## 2026-12-28 — Istruzioni preparate tenute da parte, tappa S4: MySQL e MariaDB

- **Libreria `basedb`** (commit `ee3caf6`, 31 test): `TMyStatement.Reset` lascia l'istruzione
  preparata sul server e libera righe, caselle e valori legati; l'uso dopo lega ed esegue senza
  `mysql_stmt_prepare`. Sempre e solo `mysql_stmt_*`: nessun valore nel testo.
- **Tabella cambiata fra due usi** (il rischio detto nel piano): provato. Dopo un `alter table` una
  `select *` tenuta da parte è rifiutata dalla libreria cliente con l'errore 2057 (il risultato ha
  altre colonne), su MariaDB e su MySQL 8; il server può anche chiedere di riprepararla (1615). In
  tutti e due i casi il driver la riprepara da sé, una volta. Il 2057 arriva solo per un'istruzione
  che legge righe, quindi rieseguirla non scrive due volte.
- **Una sorpresa**: `mysql_stmt_free_result` letto come esito dava «fallito» anche quando andava
  bene (l'esito è un byte); come nel resto del driver, non lo si guarda.
- **Misura** (`pspd`, pagina con tre letture, lo stesso programma con `--statement-cache=0` e
  senza, richieste al secondo con 1, 8 e 24 connessioni, un giro, mediana di tre): MariaDB 2 715 →
  3 934 (+45%), 13 962 → 18 226 (+31%), 24 941 → 31 291 (+25%); MySQL 8 2 441 → 3 698 (+52%),
  13 271 → 17 600 (+33%), 23 098 → 30 408 (+32%). Molto più che su SQLite: qui preparare era un giro
  di rete.
- **Il tetto del server** (`max_prepared_stmt_count`, 16 382): un programma tiene 64 istruzioni
  per connessione aperta, quindi qualche centinaio; scritto in `TECNICO.md` che cosa fare con molti
  programmi sullo stesso server. Non provato: arrivare davvero al tetto.
- **Verifiche**: libreria 31 test coi tre server; 306 test del motore, prove dal vivo 210, 10 e 276,
  234 risposte registrate, senza `BASEDB_SRC`. **Il piano S0–S4 è finito.**

## 2026-12-28 — Istruzioni preparate tenute da parte, tappa S3: nuovo profilo con PDR

- **Come**: la bottega di `e3f83f3` compilata con `--debug-opdf` (868 secondi), 150 campioni per
  pagina sotto `ab -c 1`; utili 75 (home) e 91 (prodotto): le percentuali valgono a cinque punti.
- **Preparare è sparito**: 0 campioni su 75 e 0 su 91 (era il 13–15%); nessuno nemmeno
  nell'aprire la connessione.
- **Che cosa resta, prodotto**: il controller 44% (`Trova` 26%), la vista 21%, i passi di SQLite
  14%, `_ClassRelease` 13%, il controllo della data dei file (`GetFileKind`) 11%, la descrizione
  delle colonne (`DescribeColumns`) 9%, i nomi dei parametri cercati nel testo 8%. **Home**: il
  controller 63% (`PiuVenduti` 35%, `Offerte` 13%, `Arrivi` 11%), `_ClassRelease` 12%,
  `DB.Param` 11%, i nomi dei parametri 7%.
- **I nomi dei parametri**: `DB.Param` li cercava nel testo dell'istruzione a ogni parametro, e poi
  non usava il risultato, perché lo chiede all'istruzione preparata. Ora li cerca solo se
  l'istruzione non si è lasciata preparare. Più semplice di quanto diceva il piano (tenerli con
  l'istruzione messa da parte): la libreria non cambia.
- **Misura** (un giro, come in S2, S2 → S3): home 376 → 399 e 3 445 → 3 577; categoria 1 042 → 1 061
  e 8 867 → 8 924; prodotto 1 277 → 1 314 e 12 002 → 12 432. Il rumore fra due giri dello stesso
  programma con 24 connessioni è stato del 3%.
- **Non fatto**: la descrizione delle colonne tenuta da parte. Vale il 9% sul prodotto e il 3% sulla
  home (dentro il margine), e per una colonna senza tipo dichiarato dipende dal valore della prima
  riga: tenerla da parte cambierebbe quel comportamento.
- **Verifiche**: 306 test, prove dal vivo 210, 10 e 276, 234 risposte registrate.

## 2026-12-28 — Istruzioni preparate tenute da parte, tappa S2: accese nel motore e misurate

- **Motore**: ogni connessione tiene preparate le ultime 64 istruzioni chiuse
  (`TPspDbRegistry.StatementCache`; opzione nuova `--statement-cache=N`, da 0, nessuna, a 4 096).
  Test nuovo (`StatementsKeptBetweenPages`: la pagina dopo ritrova l'istruzione, senza il valore
  legato prima; con 0 non si tiene nulla): 306 test.
- **Misura** (bottega senza `--dev`, base in `/dev/shm`, `ab -k`, mediana di tre, richieste al
  secondo con una connessione e con 24; programmi in `~/.cache/psp/misure-s2`). Tre programmi: prima
  del piano (`a8a2b1f`, un giro solo), con le connessioni tenute (S0, due giri), con le istruzioni
  tenute (S2, due giri):

  | Pagina | 1 connessione | 24 connessioni |
  |---|---|---|
  | home | 341 → 360 → 378 (+11%) | 3 380 → 3 496 → 3 519 (+4%) |
  | categoria | 863 → 1 002 → 1 054 (+22%) | 8 479 → 9 149 → 9 248 (+9%) |
  | prodotto | 1 015 → 1 188 → 1 295 (+28%) | 10 952 → 12 147 → 12 686 (+16%) |

  Il grosso viene da S0, non dalla cache: una connessione SQLite nuova rilegge lo schema alla prima
  istruzione, e nel profilo quel tempo stava sotto «preparare». La cache da sola aggiunge dal 5 al 9%
  con una connessione e dall'1 al 4% con 24: sopra la soglia del 3% detta nel piano con una
  connessione e sul prodotto, sotto su home e categoria con 24. Resta accesa.
- **Pagina con SQL scritto** (`www/messaggi.psp`, tre istruzioni corte, S0 → S2): 5 950 → 6 040 con
  una connessione, 43 300 → 43 800 con 24 (+1%): lì preparare costava già poco.
- **Non misurato**: il caso con visite rade (una connessione ferma da 30 secondi si chiude: la
  richiesta dopo apre e prepara da capo); la memoria per connessione delle 64 istruzioni tenute, se
  non attraverso le verifiche di memoria delle prove, che passano.

## 2026-12-28 — Istruzioni preparate tenute da parte, tappa S1: la cache nella libreria

- **Libreria `basedb`** (commit `cc8af7a`, 30 test): `TDbConnection.StatementCache`, quante
  istruzioni chiuse la connessione tiene preparate, per testo (0 se non lo si chiede: nessuna).
  `Close` di un'istruzione la riporta a zero senza valori legati (`TDbDriverStatement.Reset`: su
  SQLite `sqlite3_reset` e `sqlite3_clear_bindings`) e la mette da parte; `Prepare` dello stesso
  testo la riprende. Oltre il tetto esce la meno usata di recente; un'istruzione fallita non si tiene;
  alla chiusura della connessione, o se è segnata guasta, si lasciano tutte. Due aperte insieme con lo
  stesso testo sono due istruzioni. Sui driver che non sanno riportare a zero (PostgreSQL, MySQL) non
  si tiene nulla.
- **Test nuovo** (`StatementsKeptPrepared`): riuso, valori legati che non restano dalla volta
  prima, due aperte insieme, tetto, righe cambiate contate a ogni `Execute`, cambio di schema fra due
  usi (`select *` vede la colonna nuova), errore, chiusura.
- **Nel motore non cambia nulla**: la cache è spenta finché S2 non la accende. Qui solo il commit
  fissato.
- **Verifiche**: libreria 30 test coi tre server; 305 test del motore, prove dal vivo 210, 10 e 276,
  234 risposte registrate, senza `BASEDB_SRC`.

## 2026-12-28 — Istruzioni preparate tenute da parte, tappa S0: le connessioni SQLite restano fra le pagine

Piano approvato dall'utente (S1–S4: le istruzioni preparate tenute per connessione, in `basedb`; SQLite
poi MySQL; PostgreSQL fuori). Prima di scrivere si è visto che la premessa era sbagliata per SQLite: le
connessioni si chiudevano a fine pagina, e una cache per connessione sarebbe morta con la richiesta.
Aggiunta, con l'OK dell'utente, la tappa S0.

- **Perché non si tenevano**: nessun motivo scritto. Il riuso nacque per i due motori di rete, dove
  aprire costa (PostgreSQL da 410 a 10 500 richieste al secondo); SQLite restò fuori perché aprire un
  file costa poco.
- **Libreria `basedb`** (commit `e032bea`, 29 test): `TDbPool.KeepSqlite` (spento se non lo si
  chiede) e `MaxIdleSqlite`, un tetto a parte; una base in memoria non si tiene mai; una connessione
  ripresa fa ripartire il tempo massimo contato dall'apertura e dimentica le righe cambiate da chi
  l'aveva prima (`ForgetChanges`).
- **Motore**: il pool tiene le connessioni SQLite, una per thread del server (`pspdmain.pas`).
- **Stato ereditato dalla pagina di prima** (nota del side agent: non era fra i rischi detti
  all'utente). Due casi trovati dalle prove e corretti: `DB.LastId` dava l'identificativo della pagina
  precedente (ora la sessione dei dati ricorda su quali connessioni la pagina ha scritto: vale per le
  tre basi, e chiude il difetto aperto su PostgreSQL; test nuovo sui tre server,
  `LastIdOnAReusedConnection`); `DB.Execute` su una `create table` riportava le righe cambiate
  dalla pagina di prima (`sqlite3_changes` non si azzera). Una prima correzione di questo secondo
  caso cambiava anche un comportamento vecchio dentro la stessa pagina (`Execute` su una `select`
  dopo una `update`): se n'è accorta una risposta registrata, ed è stata ristretta alle connessioni
  riprese. Non corretti, accettati dall'utente: `PRAGMA` e tabelle temporanee restano per chi arriva
  dopo, come sui server.
- **La verifica di memoria del server falliva** (60 000 richieste a 20 insieme, soglia 1 500 kB):
  tre volte su tre col pool di 8 (+2 136, +1 704, +3 156 kB), 3 su 20 col tetto per thread, 0 su 20
  senza la modifica. Misure a blocchi (programmi in `~/.cache/psp/misure-s0`): senza, 26,6 MB fermi;
  col pool di 8, da 22 a 30,9 MB in 3,6 milioni di richieste, ancora in salita; con 1 o 8 richieste
  insieme, ferma; col tetto, fra 20,6 e 24,7 MB, a gradini; con `--threads=4` ferma (20,5 MB).
- **La causa** (chiesta dall'utente prima di decidere): non è una perdita. Col tracciatore
  precaricato la memoria viva delle librerie C è identica al byte a 180 000 e a 900 000 richieste
  (SQLite col tetto: 3 132 808 byte in 2 788 blocchi; PostgreSQL col programma di prima: 1 692 958 in
  11 221) mentre il programma cresce; `pmap` ai due momenti mette la crescita in una ventina di
  arene di `malloc`, 50–260 kB l'una. E c'era già senza S0 sulle basi in rete, mai guardata perché
  la verifica usa solo SQLite: PostgreSQL da 33,5 a 43,3 MB in 1,8 milioni di richieste (con
  un'arena sola ferma a 34,0; con quattro a 35,7), MariaDB da 25,9 a 28,5.
- **La verifica cambia** (deciso dall'utente): i programmi di cui la prova del server misura la
  memoria partono con `MALLOC_ARENA_MAX=1` (`MeasuredSite`). Così: 20 giri su 20 col tetto e 20 su
  20 senza.
- **Non misurato**: quanto vale S0 da sola in velocità (il guadagno atteso viene con S1); a quante
  richieste si ferma la memoria con le arene predefinite; MySQL 8 sotto carico.

## 2026-12-28 — I più venduti della home con una lettura sola

- **Dal profilo con PDR** (voce sotto): la home chiamava `PiuVenduti` una volta per categoria, e
  ogni volta una query dell'ORM leggeva i prodotti. Ora `TProdottoDao.PiuVenduti` riceve tutte
  le categorie e i loro elenchi: conta le vendite una categoria alla volta (SQL, come prima) e
  legge i prodotti di tutte in una query sola. Tre query in meno a ogni home.
- **Misura** (richieste al secondo senza `--dev`, SQL scritto → ORM; mediana di tre): home con
  una connessione 355→337 (−5%; prima della modifica −13%), con 24 connessioni 3 297→3 373
  (+2%; prima −5%). Categoria e prodotto come prima (−3% e +1%; −10% e −8%).
- **Verifiche**: 276 verifiche della bottega, 207 risposte registrate (senza i server delle basi:
  è cambiato solo il sito), pagine identiche.

## 2026-12-28 — Profilo con PDR dopo il piano dei prodotti e degli ordini: home e prodotto

- **Come**: la bottega di `248cb25` compilata con `--debug-opdf` (877 secondi), 150 campioni per
  pagina sotto `ab -c 1`; utili 84 (home) e 91 (prodotto): le percentuali valgono a cinque punti.
  Il tempo dentro il codice C (SQLite, libc) esce come «sconosciuto», 54% e 58%: si attribuisce
  solo a chi lo chiama.
- **Home**: il controller 69%, la vista 18%. `PiuVenduti` da solo 42%: la home lo chiama una volta
  per categoria (quattro), e ogni volta, dopo il conto in SQL (7% in tutto), legge i prodotti con
  una query dell'ORM (`ConQuestiNumeri`, 35%). `Arrivi` 15%, `Offerte` 8%.
- **Prodotto**: il controller 44% (`Trova` 32%, caratteristiche, etichette e foto 12%), la vista 29%,
  il controllo della data del file della vista 5%.
- **Comune alle due**: preparare l'istruzione nella base costa il 13–15% (ogni richiesta prepara
  da capo ogni istruzione: `basedb` non tiene le istruzioni preparate, e quelle dell'ORM sono
  lunghe, con le tre formule); il conteggio dei riferimenti di Blaise (`_ClassRelease`) il 12–15%.
- **Non fatto**: nessuna correzione; i candidati sono in `NEXT_SESSION.md`.

## 2026-12-28 — Transazioni e ordini sull'ORM, tappa O3: le tariffe (piano finito)

- **`TTariffa`**: entità di sola lettura sulla tabella `tariffe` (`mutable="false"` nel file del
  sito). Le leggono con una query `TSpedizioneDao` (le tariffe di una zona) e `TCarrelloDao` (la
  soglia della spedizione gratuita, a ogni pagina).
- **`paesi`** resta SQL scritto, come deciso: la chiave è il codice, un testo.
- **Velocità** (richieste al secondo senza `--dev`, SQL scritto → ORM; 1 e 24 connessioni), uguale
  a dopo P5: home 357→312 (−13%) e 3 356→3 195 (−5%); categoria 893→855 (−4%) e 8 417→8 485
  (pari); prodotto 1 137→1 018 (−10%) e 11 935→10 820 (−9%).
- **Verifiche**: 304 e 22 test, 210, 10 e 276 verifiche, 234 risposte registrate, nessuna attesa cambiata.

## 2026-12-27 — Transazioni e ordini sull'ORM, tappa O2: le scritture degli ordini

- **Creare un ordine**: dentro la transazione di sempre, un `TOrdine` con la lista delle sue
  `TRigaOrdine` va alla sessione (`Persist`); la cascata (`Cascade('Voci', 'save')`) scrive le
  righe con il numero dell'ordine, e il codice `BT2026-00042`, messo dopo aver avuto il numero, è
  la sola colonna che la conferma aggiorna. Tre istruzioni SQL scritte in meno.
- **Giacenze**: restano `update … where giacenza >= quanti`, come deciso: una sola istruzione che
  non lascia vendere due volte l'ultimo pezzo.
- **Stato**: `CambiaStato` legge l'ordine, cambia la proprietà, `Flush`.
- **Verifiche**: 276 verifiche e 234 risposte registrate senza cambi; fra queste le righe della
  base a fine scambio, cioè ordini e righe scritti dall'ORM sono uguali, colonna per colonna, a
  quelli che scriveva l'SQL.

## 2026-12-27 — Transazioni e ordini sull'ORM, tappa O1: le letture degli ordini

- **`TOrdine` è un'entità**: tabella `ordini`, le righe come legame (`Children('Voci', 'OrdineId')`,
  classe nuova `TRigaOrdine` su `ordini_righe`), il nome del paese una formula con una sottoquery
  su `paesi`. Nome, cognome e indirizzo sono conservati e non mostrati; `Destinatario` e
  `Recapito`, che le viste mostrano, li compone la classe (prima il DAO).
- **Letture**: `Trova` è una query con `left join fetch` delle righe; l'elenco dell'area è
  `FindForTable` (conta, ordina, pagina), come per i prodotti. `Crea` e `CambiaStato` sono
  ancora SQL scritto (O2).
- **Alla vista** l'ordine arriva in un contenitore, `TRicevuta`: il motore crea gli oggetti delle
  viste, e un oggetto letto dall'ORM non può prenderne il posto. Era previsto nel piano.
- **Due inciampi**: `TOrdine` come tipo in una vista vuole `<class name="TOrdine"/>` nel file del
  sito («tipo sconosciuto»); l'assegnazione su una riga sua aggiungeva una riga vuota alla pagina
  (le risposte registrate l'hanno vista: tre righe in `scambio.txt`), ora sta sulla riga della
  dichiarazione.
- **Verifiche**: 276 verifiche della bottega, 234 risposte registrate, nessuna attesa cambiata.

## 2026-12-27 — Transazioni e ordini sull'ORM, tappa T2: una transazione dentro un'altra

- **Nel motore**: `TPspDao.InTransaction` chiamata con una transazione già aperta su quella base
  non ne apre un'altra (prima: errore «transazione già aperta»): esegue il lavoro dentro quella, e
  a confermare è chi sta fuori. È la propagazione `REQUIRED` di Spring.
- **Un lavoro interno che fallisce**: la sessione dei dati segna la transazione «solo da
  annullare» (`MarkRollbackOnly`, `RollbackOnly`). Se chi sta fuori ferma l'eccezione e prosegue,
  alla fine non si conferma: annullamento e `EPspDataError`. Senza, mezzo lavoro interno sarebbe
  rimasto scritto.
- **Nella bottega**: salvare o creare un prodotto dall'area scriveva in tre transazioni (prodotto,
  caratteristiche, etichette). Ora il controller passa il lavoro a `TProdottoDao.Insieme` e i tre
  DAO scrivono in una sola.
- **Test**: due casi nuovi in `/aiuti/dati` (tre righe da due transazioni annidate; quella interna
  fallita e taciuta non lascia nulla). 304 e 22 test, 210, 10 e 276 verifiche, 234 risposte registrate.

## 2026-12-27 — Transazioni e ordini sull'ORM, tappa T1: i prodotti si scrivono tutto o niente

- **Piano approvato** (T1, T2, O1–O3) con quattro scelte: propagazione delle transazioni nel
  motore, giacenze come update scritta, `paesi` SQL scritto, `TOrdine` classe unica.
- **T1**: `TProdottoDao.Crea` e `Aggiorna` passano da `InTransaction`. L'oggetto si prepara fuori
  (in memoria), dentro la transazione stanno `Persist`, lo slug, `Flush` e `RiscriviIndirizzi`.
- **Non provato**: l'annullamento a metà (dal sito non c'è un modo pulito di far fallire il
  secondo passo). 276 verifiche della bottega e 207 risposte registrate, uguali.

## 2026-12-27 — I prodotti sull'ORM, tappa P5: la pulizia (piano finito)

- **Una classe in meno**: `TProdottoRiga` e `TProdottoRigaDao` (la riga dell'elenco dell'area, dalla
  H3d) non ci sono più. `TProdottoDao` ora deriva dal DAO generico: l'elenco dell'area è il suo
  `PerTabella` (`FindForTable` con `Fetch('CategoriaLegata')`, ordine per categoria attraverso il
  legame), sulla stessa `TProdotto` che l'area legge e scrive.
- **Caratteristiche**: l'ultima lettura in SQL di `TProdottoDao` passa a `TSchedaTecnicaDao`. Prima
  stesura: la lista del legame (`Need`), e la pagina del prodotto scendeva da −9% a −15% rispetto
  all'SQL scritto (oggetti seguiti e copie dei valori per righe che la pagina mostra e basta).
  Seconda: una query con un nome che dà solo nome e valore (una proiezione): −10% e −9%.
- **Etichetta**: `/etichetta/nome` leggeva un prodotto alla volta; ora `ConNumeri` li legge insieme.
- **Misura finale** (richieste al secondo senza `--dev`, SQL scritto → ORM; 1 e 24 connessioni):
  home 356→313 (−12%) e 3 367→3 220 (−4%); categoria 900→862 (−4%) e 8 473→8 468 (pari);
  prodotto 1 146→1 026 (−10%) e 11 829→10 712 (−9%).
- **Che cosa resta SQL scritto nei prodotti**: il conto delle vendite di `PiuVenduti` e
  `RiscriviIndirizzi`, come nel piano.
- **Verifiche**: 304 e 22 test, 210, 10 e 276 verifiche, 234 risposte registrate, nessuna attesa cambiata.

## 2026-12-27 — I prodotti sull'ORM, tappa P4: le scritture

- **Che cosa cambia**: `TProdottoDao.Crea` dà alla sessione un oggetto nuovo (`Persist`), poi gli
  mette lo slug e `Flush` scrive quella sola colonna; `Aggiorna` prende l'oggetto della riga
  (`Get`), lo cambia, e `Flush` scrive le colonne che non sono più quelle lette. Lo slug unico
  resta logica del DAO (una `Count` col linguaggio di query); `RiscriviIndirizzi` resta SQL.
- **Due classi, due mestieri**: `TProdotto` si scrive; `TProdottoInVendita` dichiara `ReadOnly`,
  così le pagine del negozio non pagano la copia dei valori (nota del side agent). Misura dopo P4
  uguale a P3: home 356→310 e 3 359→3 212, categoria 897→866 e 8 419→8 473, prodotto 1 152→1 049
  e 11 945→11 075.
- **Un difetto trovato dalle prove, tipico della sessione**: il controller dell'area decideva
  «tolto dalla vendita» confrontando, dopo il salvataggio, il prodotto che aveva in mano col
  modulo. Con la sessione quell'oggetto è lo stesso che il DAO cambia, e il confronto diceva
  sempre «uguale»: il registro scriveva «modificato». Il controller ora ricorda com'era prima.
- **Colonne**: `Indirizzo` delle viste è calcolato (di sola lettura: `prodotto/NUMERO` finché non
  c'è uno slug) e la colonna vera è `IndirizzoScritto`; slug, indirizzo e fine dell'offerta vuoti
  si scrivono NULL (`EmptyIsNull`), come li lasciava l'SQL di prima.
- **Verifiche**: 276 verifiche della bottega, 210 e 10, risposte registrate 234, senza toccare
  un'attesa.

## 2026-12-27 — I prodotti sull'ORM, tappa P3: le letture del negozio

- **Che cosa cambia nella bottega**: `TProdotto` è un'entità (`Mapping`: tabella, le formule
  `PrezzoAttuale`, `Promozione`, `Sconto`, il legame `CategoriaLegata`); `TProdottoInVendita` è la
  stessa tabella col filtro `InVendita = true`. `TProdottoDao` legge con la sessione delle entità e
  il linguaggio di query (`join fetch` della categoria, `order by` sulle formule, `Count`); la
  pagina del prodotto usa una query col nome (`perIndirizzo`, nel file del sito); il carrello
  legge con `Get('TProdottoInVendita', …)`. Restano SQL: le scritture (P4), `RiscriviIndirizzi`,
  il conto delle vendite di `PiuVenduti`, `Caratteristiche` (P5).
- **Le pagine non cambiano**: 276 verifiche della bottega e 234 risposte registrate senza toccare
  un'attesa.
- **Col debugger giusto**: l'utente ha fatto notare che per i programmi Blaise si usa PDR
  (`graemeg/opdebugger`), non `gdb`. Rifatto il profilo con `pdr` (0.7.0-SNAPSHOT, compilato dai
  sorgenti in `~/IdeaProjects/opdebugger`): si attacca al processo, sceglie il thread che lavora
  e dà la pila con file e riga. Ha mostrato ciò che `gdb` non diceva, cioè *quale riga*: ogni
  colonna letta dall'ORM cercava il nome due volte scorrendo l'elenco delle colonne (e ogni
  confronto è un riferimento preso e lasciato), e gli interi passavano da un testo. Rimedi nel
  motore: `pspdb` trova la colonna con un dizionario, `ReadWhole` dà un intero in una lettura.
- **Da sapere su `--debug-opdf`**: compilare la bottega con tutto (motore, librerie) dai sorgenti
  dura quattordici minuti, quasi tutti dopo le unità; il programma chiede due nomi che non
  esistono (`Json_Types_TJSONData_GetJSONType`, `Xml_Types_TXMLNode_GetNodeType`: metodi
  `abstract` della libreria di Blaise) e parte solo precaricando una libreria che li definisce
  vuoti; le pile che finiscono nel codice C (SQLite, la memoria) `pdr` non le risale: su 150
  campioni 68 utili.
- **Misura finale** (richieste al secondo senza `--dev`, mediana di tre, SQL scritto → ORM; 1 e 24
  connessioni): home 357→308 e 3 362→3 227; categoria 900→864 e 8 366→8 389; prodotto 1 131→1 033
  e 11 828→10 963.

## 2026-12-27 — Il costo dell'ORM, cercato prima di decidere su P3

- **Perché**: P3 (le letture dei prodotti della bottega sull'ORM) dava le stesse pagine ma dal 27 al
  61% di richieste al secondo in meno; il piano diceva di fermarsi, e l'utente ha chiesto di cercare
  il costo nella libreria prima di decidere. P3 resta fuori dal repository.
- **Come si è cercato**: qui non c'è `perf`; un campionatore fatto con `gdb` (`gdb -p PID -batch -ex
  "thread apply all bt"` un centinaio di volte sotto `ab -c 1`, poi il conto delle funzioni nelle
  pile) basta a dire dove va il tempo.
- **Che cosa si è trovato**, in ordine di peso:
  1. un errore mio nel DAO riscritto, non dell'ORM: `PiuVenduti` leggeva un prodotto alla volta
     (il 63% del tempo della home). Ora una lettura sola (`where p.id in (…)`);
  2. il piano di una classe (mappatura letta e controllata, filtro tradotto) si rifaceva per ogni
     DAO, cioè a ogni richiesta: ora la libreria lo tiene, dietro un lucchetto, finché le mappature
     dichiarate non cambiano;
  3. `pspdb` minuscolizzava tutti i nomi delle colonne a ogni lettura di una colonna per nome
     (motore; vale anche per le pagine);
  4. l'ORM leggeva e scriveva ogni proprietà con `PspBeanGet`/`PspBeanSet`, che cercano la classe
     e rifanno il nome in minuscolo ogni volta (motore: ora `TPspOrmClass` usa ciò che ha già);
  5. ogni oggetto seguito teneva una copia in testo dei suoi valori anche se la classe è di sola
     lettura; una query scritta nel codice si rileggeva a ogni chiamata e si traduceva due volte
     (una per controllarla).
- **Una perdita di memoria, nella libreria da H4d**: ogni oggetto venuto da una ricerca teneva
  l'elenco degli oggetti della stessa ricerca, sé compreso: un ciclo di riferimenti, mai liberato.
  L'ha trovata la verifica di memoria della bottega sotto carico (da 67 a 119 MB in 6000
  richieste), che non è stata ritarata: il programma di P3 senza rimedi perdeva 76 kB a richiesta,
  quello di prima zero. Ora l'elenco tiene le chiavi (`pasbernate` `503cd32`), e la memoria resta ferma.
- **Misure** (richieste al secondo senza `--dev`, mediana di tre, prima → P3, con 1 e 24 connessioni):
  all'inizio home 355→138 e 3 339→1 610, categoria 890→473 e 8 377→5 665, prodotto 1 121→707 e
  11 956→8 729; alla fine home 352→291 e 3 322→3 044, categoria 884→803 e 8 290→7 851, prodotto
  1 116→1 040 e 11 940→11 012.
- **Verifiche**: libreria 26 test sulle quattro basi; 304 + 22 test, prove dal vivo 210 / 10 / 276,
  risposte registrate 234 (con P3 nella cartella di lavoro).

## 2026-12-27 — I prodotti sull'ORM, tappa P2: il filtro fisso sulla classe

- **Che cosa fa**: `Into.Where('InVendita = true')`, `<where>` nel file del sito: una condizione
  che ogni lettura della classe porta con sé (`pasbernate` `8414bc9`, 26 test sulle quattro basi).
  Per chiave, nelle ricerche e nei conti, nel linguaggio di query, nelle `join` (dentro la
  condizione della `join`: una `left join` dà nessuno), nelle liste dei legati, in `size()`.
- **Uno scostamento fermato in tempo**: la prima stesura prendeva il filtro come SQL scritto a mano,
  come le formule, perché riusava il loro meccanismo. Il piano approvato diceva linguaggio di query
  e controllo all'avvio; una nota del side agent l'ha fatto notare prima del commit, ed è stato
  rifatto come nel piano.
- **Come**: quando nasce il piano della classe il filtro si legge come la condizione di una query
  («from TClasse where …») e si traduce una volta in SQL con le colonne scritte `{alias}.colonna`;
  da lì si applica come una formula. I valori non hanno un'istruzione loro a cui legarsi, quindi
  nel filtro vanno scritti solo quelli che non possono essere altro che numeri (interi, vero e
  falso); gli altri sono parametri della richiesta.
- **Le scritture non lo vedono**: `Update` chiede se la riga c'è senza il filtro (`RowThere`),
  altrimenti aggiornare una riga che la classe non trova direbbe «non c'è».

## 2026-12-27 — I prodotti sull'ORM, tappa P1: le proprietà calcolate

- **Il piano** (approvato dall'utente): portare `TProdottoDao` della bottega, 320 righe di SQL, sull'ORM
  in cinque tappe. Alla libreria mancavano due cose: una proprietà calcolata (il prezzo in vigore
  oggi è un `case when` che sta in ogni lettura pubblica) e un filtro fisso sulla classe.
- **Nella libreria** (`pasbernate` `63cbc5d`, 25 test sulle quattro basi): `Into.Formula(proprietà,
  SQL)`. La colonna calcolata sta nel piano come le altre, con la sua formula: ogni lettura la
  seleziona come `(formula) as nome`, criteri e ordinamenti usano l'espressione, le scritture la
  saltano, lo schema non la vede.
- **I parametri**: nella formula `:oggi` diventa `:formula_oggi` quando il piano nasce; ogni
  istruzione dell'ORM passa da un solo punto (`PrepareSql`) che dà a ogni comparsa un nome suo
  (`:formula_0`, `:formula_1`…) e lega il valore dato alla richiesta. Un nome suo per comparsa
  perché lo stesso nome due volte in un'istruzione non è cosa che tutte le basi accettino (nel DAO
  scritto a mano c'erano già `:oggi` e `:oggi2`).
- **Nel motore**: `<formula property="…">SQL</formula>` nel file del sito; `FormulaInteger`,
  `FormulaText`, `FormulaDate` sui DAO e sulla sessione; i due testi italiani.
- **Cosa da sapere**: un commento `{ … }` che cita `{alias}` si chiude lì: per quei commenti `(* … *)`.

## 2026-12-27 — Hibernate, tappa H6c: `--schema`, la bozza di ciò che manca

- **Che cosa fa**: `sito --schema=NOME` scrive le istruzioni che porterebbero la base alle classi
  conservate (`OrmSchemaDraft` della libreria, `PspSchemaDraft` nel motore): tabelle che mancano,
  colonne che mancano (`alter table … add column`), indici dei legami; poi esce (0 se non manca
  nulla, 1 se ha scritto, 2 per un errore). Non avvia il server e non tocca la base.
- **Scelta**: con `--schema` nemmeno le migrazioni si applicano. L'alternativa (applicarle e poi
  dire che cosa manca ancora) avrebbe fatto di un comando che «scrive e basta» uno che cambia la base.
- **Sulla bottega**, base vuota: dieci istruzioni (sette tabelle, tre indici). I `prodotti` escono
  con le sei colonne che le classi mappano: il resto della tabella lo conosce solo l'SQL di
  `TProdottoDao`. È il limite detto in `TECNICO.md`: la bozza è un punto di partenza.
- **Prova**: una verifica nuova nella bottega (276): nulla manca sulla base del sito; su una base
  vuota le `create table`, uguali la seconda volta (quindi non applicate); una base senza classi.
- **Non in `deploy/psp.ini`**: è un comando, come `--migrate-status`, non una voce del servizio.

## 2026-12-27 — Hibernate, tappa H6b: il confronto fra classi e base all'avvio

- **Approvato dall'utente** il resto di H6: H6b e H6c con le scelte raccomandate (mai applicare da
  soli, una mancanza ferma l'avvio, le colonne in più nella base si ignorano); H6d rimandata.
- **Com'era**: l'avvio provava ogni classe con una sola lettura a vuoto e si fermava alla prima che
  non andava, con le parole della base («non corrisponde alla classe (colonne attese: …)»).
- **Nella libreria** (`pasbernate` `5e77688`, 24 test): `OrmSchemaGaps` dice ogni tabella, colonna
  e tabella di mezzo che manca. Una domanda che non legge righe per tabella (`where 1 = 0`), e una
  per colonna solo se quella con tutte le colonne fallisce: niente cataloghi, uguale sulle quattro
  basi. `OrmSchemaDraft` (serve alla H6c) scrive le istruzioni per ciò che manca.
- **Nel motore**: `PspMappingProblem` usa il confronto e dice tutte le mancanze, una per riga, in
  italiano; di una tabella che non risponde aggiunge il motivo della base (può non essere «non c'è»:
  un permesso). `PspEntityNames`, `PspSchemaDraft`.
- **Limiti**: guarda i nomi, non i tipi; le tabelle scritte a mano (senza una classe) non le vede.

## 2026-12-27 — Hibernate, tappa H6a: le `create table` dalle classi

- **Perché solo questa parte**: l'utente ha detto di procedere in autonomia con le altre fasi del
  piano. Di H6 è stata fatta la parte che non chiede scelte sue (scrivere le istruzioni); come
  usarle nel motore accanto alle migrazioni resta un piano da fargli leggere (`NEXT_SESSION.md`).
- **Nella libreria** (`pasbernate` `873d6cd`, 24 test): unità nuova `pasbernate.schema`,
  `OrmSchemaScript(classi, dialetto)`: una tabella per tabella mappata (due classi sulla stessa
  tabella: una sola, con le colonne di tutte e due; due tipi diversi per la stessa colonna: errore),
  la tabella di mezzo dei molti a molti con le due colonne come chiave, un indice per ogni colonna
  di un legame. I tipi per SQLite, PostgreSQL e MySQL sono nella tabella di `OGGETTI.md`.
- **La prova**: su ognuna delle quattro basi le tabelle di prova si buttano e si rifanno dalle
  istruzioni; poi DAO, sessione, `join fetch`, date, numeri e il molti a molti ci lavorano sopra.
- **Nel motore**: `PspSchemaScript(Db, base, classi)`, nel dialetto di quella base; i testi
  italiani dei due errori. Non esegue nulla e nessun sito lo usa ancora.
- **Cosa da sapere**: un commento `{ … }` con una graffa dentro si chiude lì anche nell'intestazione
  di un'unità («Expected 'unit'»).

## 2026-12-27 — Hibernate, tappa H5e: la sessione come porta

- **Chiesta dall'utente** dopo H5d: «introdurre la Sessione come su Hibernate e fare in modo che
  HQL possa essere eseguito dalla Sessione», da fare in autonomia. Piano mio, non riletto da lui.
- **Nella libreria** (`pasbernate` `a1df06f`, 23 test sulle quattro basi): `TOrmSession` è ora la
  porta: `CreateQuery` (la classe è quella dopo `from`), `NamedQuery`, `Get`, `Require`,
  `Persist`, `Remove`, `Refresh`, `Evict`, `Contains`, `Need`, `Flush`, `Clear`. Dietro ha un
  DAO per classe, creato quando serve (`DaoOf`), e la mappa degli oggetti seguiti, la stessa dei
  DAO. **Rinominata**: ciò che si chiamava `TOrmSession` (la mappa) è `TOrmIdentityMap`,
  `OrmSessionOf` è `OrmIdentityMapOf`.
- **Perché la sessione non tiene gli oggetti**: la mappa sta attaccata alla sessione dei dati; se
  la porta tenesse anche la base si formerebbe un giro di riferimenti (in Blaise non si libera).
  Così la porta è leggera e se ne può creare una quando serve.
- **Nel motore**: `TPspEntitySession` (prima un altro nome della mappa) è la porta, con oggetti
  `TPspBean`; `PspEntitySession(Db())` la dà a chiunque abbia la sessione dei dati,
  `TPspEntityDao.Session()` a un DAO. Testi italiani dei due errori nuovi.
- **Nella bottega**: `TEtichettaController` cerca l'etichetta dalla sessione.

## 2026-12-27 — Hibernate, tappe H5c e H5d: valori e aggregati, il linguaggio nel motore e nella bottega

- **H5c, nella libreria** (`pasbernate` `2518070`, 22 test sulle quattro basi): `select` di
  proprietà ed espressioni con `as`, `count(*)`, `count(alias)`, `count(distinct …)`, `sum`, `min`,
  `max`, `avg`, `group by`, `having`; le righe sono `TOrmRow` (`Rows`, `FirstRow`). Un aggregato
  in `where` è rifiutato con la colonna. `List` su una query di valori e `Rows` su una di oggetti
  sono errori che dicono che cosa usare.
- **`join fetch` su una lista** (nota dell'utente dopo H5b: l'avevo rifiutato per scelta mia, e in
  HQL è l'uso più comune): ora funziona. La lista si legge subito dopo le righe, una volta per
  tutti gli oggetti trovati (la strada di `Need`): due letture invece di una, ma ogni oggetto una
  volta sola e pagine intere; senza `left` restano solo gli oggetti che hanno elementi.
- **Query con un nome** (nella libreria, perché servono a chiunque la usi): `Mapping.NamedQuery`,
  `Dao.NamedQuery`. Il testo si legge col piano della classe e si controlla dove si controllano i
  legami, senza toccare la base: un errore ferma l'avvio col nome della query.
- **H5d, nel motore**: i testi italiani di tutti gli errori del linguaggio (`TPspOrmTexts`);
  `TPspEntityDao.CreateQuery` e `NamedQuery`, che danno un `TPspEntityQuery` (liste di `TPspBean`,
  righe `TPspRow`); `<query name="…">testo</query>` dentro `<entity>` nel file del sito.
- **Nella bottega**: la pagina `/etichetta/nome`, i prodotti che portano un'etichetta
  (`TEtichettaController`, vista `etichetta.psp`), letti con la query `conEtichetta` di
  `context.xml`; nella pagina del prodotto le etichette sono collegamenti. Una verifica nuova: 275.
- **Diverso dal piano**: nel repository il commit di H5c (solo il numero della libreria) è insieme
  a quello di H5d, per non rifare due volte il giro delle prove; le query con un nome stanno nella
  libreria e non nel motore.
- **CI**: il giro di H5b è stato interrotto dal tetto di 25 minuti del lavoro (un giro ne dura
  ormai 23 e mezzo; quello ha compilato tre minuti più piano): tetto portato a 40 minuti, giro rilanciato.
- **Prove**: registrando le risposte è uscito anche il caso instabile noto di MySQL 8
  (`errore-lenta`, «interrotta: 0»): quell'attesa è stata rimessa com'era, non registrata.

## 2026-12-26 — Hibernate, tappa H5b: `join`, `join fetch`, le liste

- **Nella libreria** (`pasbernate` `e967e75`): `[inner|left] join x.Legame alias`, anche su una
  lista e su un molti a molti (una riga per elemento, come in HQL: per non avere doppioni
  `select distinct a from TAuthor a join a.Books b where b.Pages > 10`); `with` per una condizione
  in più sulla `join`; `join fetch` per avere l'oggetto legato nella stessa lettura; `is [not]
  empty` e `size()` su una lista. Con `distinct` il conto è `count(distinct chiave)` e ciò che
  ordina va fra le colonne scelte (lo vogliono PostgreSQL e MySQL). 21 test, sulle quattro basi.
- **Limiti, detti da un errore**: `with` non può passare per altri legami; `right` e `full join`
  non ci sono. A questo commit `join fetch` vale solo per un oggetto legato: su una lista era una
  scelta mia non confermata (in HQL è l'uso più comune), segnalata dall'utente; è fatta nel commit
  successivo della libreria e arriva nel motore con H5c.
- Nel motore cambia solo il commit della libreria.
- **Prove**: al primo giro è caduta la verifica di memoria dei caricamenti (+3 032 kB, soglia
  3 000): è quella instabile nota (`NEXT_SESSION.md`); rifatta, passa. Non ritarata.

## 2026-12-26 — Hibernate, tappa H5a: il linguaggio di query, il nucleo

- **Il piano** (approvato): quattro tappe. Confrontato col capitolo «HQL» della guida di Hibernate,
  letto dal sorgente della 3.6.10 su GitHub (il sito non rispondeva) e con la sintesi della 3.3 data
  dall'utente. Scelte: `from` obbligatorio, alias facoltativo, `id` come chiave, testi fra apici
  ammessi come in HQL (legati come parametri, non arrivano nell'SQL), `join` vera sulle liste.
- **Nella libreria** (`pasbernate` `8cda9fd`): unità nuova `pasbernate.hql` (l'analizzatore: testo →
  albero, senza sapere nulla di classi e basi) e `TOrmHql` nel nucleo (albero → SQL col piano
  della classe). `Dao.CreateQuery('from TBook b where b.Author.Name = :name order by b.Title')`,
  `SetText`/`SetInteger`/…, `SetFirst`, `SetMax`, `List`, `First`, `Count`. Confronti, `like`,
  `in`, `between`, `is null`, `and`/`or`/`not`, parentesi, `+ - * /`, `lower`, `upper`, `trim`,
  `length`, `coalesce`. Un percorso attraversa quanti legami vuole; `b.Author.id` non fa `join`.
  Nomi e tipi si controllano in `CreateQuery`, prima di toccare la base, e l'errore dice la colonna.
  20 test, sulle quattro basi.
- **Dove ci scostiamo da HQL, apposta**: i nomi non distinguono le maiuscole; il percorso col punto
  è una `left join` (in HQL interna: un libro senza autore sparirebbe da un elenco ordinato per
  autore); solo parametri per nome.
- **Cosa da sapere**: in Blaise `ClassName` è un metodo di ogni oggetto: un campo con quel nome
  compila e dà il nome della classe (il campo si chiama `EntityName`). Un carattere di una stringa è
  un `Byte`: `Char` non esiste.
- **Diverso dal piano**: l'albero di una query scritta nel codice si rifà a ogni `CreateQuery` (un
  deposito comune fra thread vorrebbe un lucchetto); si riusa quello delle query con un nome (H5d).
  Quanto costa rifarlo non è misurato.
- Nel motore per ora cambia solo il commit della libreria: `CreateQuery` arriva alle pagine con H5d.

## 2026-12-26 — Hibernate, tappa H4d: `Need`, il legame caricato quando serve

- **Nella libreria** (`pasbernate` `0e21065`): `Dao.Need(Oggetto, 'Legame')`. Blaise non ha proxy,
  quindi il caricamento pigro di Hibernate (il legame arriva quando lo si tocca) qui è una
  chiamata. Carica solo se manca; se l'oggetto viene da una ricerca, carica con una lettura sola
  per tutti gli oggetti di quella ricerca che non l'hanno (ogni oggetto seguito ricorda con chi
  è arrivato: `TOrmTracked.Batch`); la sessione ricorda che cosa ha caricato (`Needed`), così un
  legame trovato vuoto non si rilegge. Vale per oggetto legato, lista di figli, molti a molti.
  19 test, sulle quattro basi.
- **Nel motore**: `TPspEntityDao.Need`; la prova sta in `LinkedRows` (304 test).
- **Nella bottega**: `TSchedaTecnicaDao` aveva «se la lista è vuota, caricala», che rileggeva una
  lista vuota a ogni chiamata: ora è `Need`. Nessuna differenza nelle risposte registrate.
- **Limiti detti**: nessun tetto al gruppo; nessuna pagina della bottega lo usa in un ciclo.
- Con questa H4 è finita (versioni, sola lettura e Boolean come testo, molti a molti, `Need`).

## 2026-12-26 — Hibernate, tappa H4c: molti a molti

- **Nella libreria** (`pasbernate` `5082385`): `Mapping.ManyToMany('Tags', 'book_tags', 'book_id', 'tag_id')`.
  La tabella di mezzo non ha una classe. `LoadChildren` e `LoadChildrenOf` leggono la lista con una
  `join` (ogni riga porta accanto la chiave del suo padrone); per un oggetto seguito con la lista
  nota, `Flush` confronta le chiavi di prima e di adesso e scrive una `insert` per chi è entrato, una
  `delete` per chi è uscito. Gli elementi non si scrivono mai: dichiarare una cascata lì è un
  errore, e un elemento senza riga pure. `Remove` del padrone toglie le sue righe di mezzo. 18 test,
  sulle quattro basi.
- **Nel motore**: `<many-to-many property through own other [order]>` dentro `<entity>`, i tre testi
  italiani; la prova sta in `InTheSiteFile` (304 test).
- **Nella bottega, le etichette dei prodotti**: migrazione `017_etichette.sql` (due tabelle, due
  etichette di prova), `TEtichetta`, la lista `TSchedaTecnica.Etichette`, `TEtichettaDao.ConNome`
  (quella con quel nome, o una nuova). Il modulo del prodotto le porta come testo separato da
  virgole; `ScriviEtichette` dentro una transazione svuota la lista e la riempie: nessun SQL, le
  righe di mezzo le scrive la sessione. La pagina del prodotto le mostra. Una verifica nuova (274):
  scritte, tolta una, lasciate stare da chi salva senza quel campo, intatte quelle degli altri
  prodotti. Risposte registrate: solo aggiunte (tabelle, migrazione, il campo, le etichette del
  prodotto 1), lette riga per riga.
- **Scelte mie**: la tabella di mezzo ha solo le due colonne; il legame si dichiara da un lato; le
  etichette come testo e non come caselle (meno pagina, stessa dimostrazione).

## 2026-12-26 — Hibernate, tappa H4b: sola lettura e Boolean come testo

- **Sola lettura** (`pasbernate` `4d4e452`): `Mapping.ReadOnly()`, nel file del sito `mutable="false"` (il
  nome di Hibernate). `Save`, `Update`, `Delete`, `Persist` e `Remove` sono rifiutati («TConto si legge
  soltanto: Update è rifiutato»), e la sessione non considera cambiato un oggetto di quella classe:
  come Hibernate, che ignora in silenzio i cambi a un'entità immutabile. Nella bottega la dichiara
  `TProdottoRiga`, che ha poche colonne della tabella dei prodotti.
- **Boolean come testo**: `Mapping.BooleanAs('Attivo', 'S', 'N')`, nel file `<property name="Attivo"
  true="S" false="N"/>`. La conversione sta in tre punti soli della libreria (il valore legato a un
  parametro, la lettura di una colonna, la condizione di una ricerca), quindi vale per scritture,
  letture, `Fetch`, criteri, oggetto d'esempio, `CountBy` e sessione. Un testo che non è nessuno
  dei due si legge falso. Del «convertitore» generale del piano ho fatto questo caso solo: è
  quello nominato, e un elenco chiuso più lungo senza un uso sarebbe stato a memoria.
- **Prove**: libreria 17 test sulle quattro basi; nel motore dentro `InTheSiteFile` e
  `StoredButNotShown` (304 + 22 sulle tre basi), prove dal vivo 210, 10, 273, risposte registrate 234
  senza differenze. Nessun sito d'esempio usa il Boolean come testo.

## 2026-12-26 — Hibernate, tappa H4a: le versioni (blocco ottimistico)

Il piano di H4 è approvato (quattro tappe: versioni; sola lettura e convertitori; molti a molti;
caricamento pigro), con le scelte proposte. Questa è la prima.

- **Nella libreria** (`pasbernate` `d8a1d4c`): `Mapping.Version('Proprietà')` nomina una colonna intera.
  `Update`, `Flush` e `Remove` scrivono `… where chiave = :k and versione = :letta` e portano la
  versione alla successiva; se nessuna riga cambia e la riga c'è, è l'errore nuovo della porta
  (`Stale`: `EOrmStale`, qui `EPspStale`). Con una versione il «zero righe» di MySQL per valori
  uguali non può più capitare. 16 test, sulle quattro basi.
- **Quale versione vale** (nota arrivata a tappa in corso, accolta): la prima stesura chiedeva sempre
  il numero che sta nell'oggetto, anche per un oggetto seguito. Hibernate lì ignora ciò che si scrive
  a mano e usa la versione letta: ora è così anche da noi (la sessione la ricorda in
  `TOrmTracked.ReadVersion`). Un oggetto staccato porta la sua, ed è quello che serve al modulo web.
- **Nel motore**: `EPspStale`, i due testi italiani, `<version name [column]>` dentro `<entity>`. La
  prova sta in `StoredButNotShown` (i conti dei test non cambiano: 304), sulle quattro basi.
- **Nella bottega**: migrazione `016_versione_categorie.sql`, `TCategoria.Versione` (conservata, non
  mostrata), la versione in un campo nascosto della scheda, `Aggiorna` la rimette nell'oggetto, il
  controller trasforma `EPspStale` in «Qualcun altro ha cambiato questa categoria…». Una verifica
  nuova (273). Le risposte registrate: colonna e migrazione in `base.txt`, campo nascosto e la
  risposta al salvataggio vecchio in `scambio.txt` (lette riga per riga).
- **Scelte**: `Delete(chiave)` non chiede la versione (non ha un oggetto); la versione degli utenti
  resta fuori (serve a far uscire le sessioni).
- **Un'attesa sbagliata mia**: «200» contro «200 » (`Submit` aggiunge lo spazio della destinazione):
  il sito rispondeva giusto.

## 2026-12-26 — `basedb`: le colonne per nome, e `Fetch` rimisurato

L'ipotesi della voce qui sotto era giusta, e il rimedio è piccolo (chiesto dall'utente).

- **Il difetto**: `TDbStatement.ColumnIndex` rifaceva il minuscolo di ogni nome di colonna del
  risultato a ogni ricerca, e leggere un valore per nome cerca due volte (è NULL? quanto vale?).
- **Il rimedio** (`basedb` `1d2eb2d`): i nomi stanno in un dizionario riempito alla prima ricerca
  dell'istruzione; chi scrive il nome già in minuscolo non paga nemmeno una copia. Di due colonne con
  lo stesso nome vale la prima, come prima.
- **`Fetch` rimisurato** (stesso programma, stesse basi sulla stessa macchina; microsecondi a pagina
  di 20 righe, prime cinque pagine: solo righe / `Fetch` / poi `LoadReferences`; fra parentesi prima
  del rimedio):

  | | solo righe | `Fetch` | poi `LoadReferences` |
  |---|---|---|---|
  | SQLite | 78 (244) | 148 (507) | 215 (412) |
  | PostgreSQL | 174 (309) | 318 (640) | 380 (543) |
  | MariaDB | 174 (231) | 301 (436) | 423 (496) |
  | MySQL 8 | 568 (624) | 679 (830) | 782 (913) |

  Ora `Fetch` vince nelle prime pagine su tutte e quattro (dal 13 al 31%). In pagine lontane perde
  ancora (SQLite 294 contro 236, PostgreSQL 987 contro 670): l'unione si fa anche per le righe
  saltate, e questo non dipende da noi. Su 2 000 righe: SQLite 10,5 ms contro 13,7 (prima 45 contro
  29), sui server 14–16 contro 13–14: pari.
- **Il sito**: quasi nulla. Bottega, programma di prima contro nuovo (`ab -k -c 8 -n 8000`, tre giri
  alternati, mediana, basi in `/dev/shm`, senza `--dev`, nessuna risposta non 2xx): home 1 954 →
  1 974 richieste al secondo, categoria 5 000 → 5 093, prodotto 7 548 → 7 637, listino 4 288 → 4 348
  (1–2%). Il guadagno è di chi legge molte righe per nome: l'ORM usato da solo.
- **Verifiche**: `basedb` 28 test, `migrationsdb` 15, `authdb` 20, `pasbernate` 15, tutti coi tre
  server; qui, senza `BASEDB_SRC`, 304 + 22 sulle tre basi, prove dal vivo 210, 10, 272, risposte
  registrate 234.

## 2026-12-26 — Dopo H3: la velocità di `Fetch`, il prodotto senza categoria, lo storico della memoria

Quattro cose chieste dall'utente dopo H3.

- **Ordine per prezzo nell'area**: confermato quello sul prezzo di listino.
- **Storico delle verifiche di memoria**: `tools/livetest.sh` scrive ogni riga «(da N a M kB)» delle
  prove, passata o fallita, in `~/.cache/psp/memory-checks.log` (data, commit con `+` se ci sono
  modifiche non registrate, esito, crescita, memoria di partenza, titolo; `PSP_MEMORY_LOG` cambia il
  file, vuota lo spegne). Scrivo tutte le misure e non solo le cadute: una verifica che cade una
  volta su quaranta si giudica dalla distribuzione. Il file parte coi sei giri di oggi (una caduta:
  +3 020 kB).
- **Un prodotto senza categoria** nell'elenco dell'area: provato dal vivo (`bottega.livetests.pas`,
  la bottega sale a **272** verifiche). Resta nell'elenco con la cella vuota, il conto delle pagine
  non cambia, e ordinando per categoria viene per primo. Con l'SQL di prima (`join`) spariva.
- **Velocità di `Fetch`**, misurata nella libreria (programma `~/.cache/psp/misura-fetch/fetchbench.pas`:
  2 000 riviste, 200 editori, una su dieci senza editore; 2 000 pagine di 20 righe, tre giri, basi
  sulla stessa macchina; il programma stampa righe lette e righe con l'editore, uguali nei due modi).
  Microsecondi a pagina, prime cinque pagine: solo le righe / `Fetch` / ricerca e poi `LoadReferences`:

  | | solo righe | `Fetch` | poi `LoadReferences` |
  |---|---|---|---|
  | SQLite (in memoria) | 244 | 507 | 412 |
  | PostgreSQL | 309 | 640 | 543 |
  | MariaDB | 231 | 436 | 496 |
  | MySQL 8 | 624 | 830 | 913 |

  Con pagine prese in tutta la tabella (`offset` fino a 2 000) `Fetch` perde ovunque (SQLite 641
  contro 436, PostgreSQL 1 295 contro 993, MariaDB 960 contro 765, MySQL 1 289 contro 934): l'unione
  si fa anche per le righe saltate. Su tutta la tabella (2 000 righe) `Fetch` 45 ms contro 28–30 su
  SQLite e PostgreSQL, 27 contro 19 su MariaDB e MySQL: `LoadReferences` legge ogni editore una
  volta sola (200 righe), `Fetch` lo rilegge per ogni rivista. Con l'ordine attraverso il legame
  (l'unione c'è comunque) su PostgreSQL 997 contro 848; sulle altre basi le prime pagine erano le
  righe senza editore e non dicono nulla.
- **Che cosa ne viene**: `Fetch` non è una scorciatoia di velocità con la base in casa; vale una
  lettura coerente in una sola istruzione e un viaggio in meno, che conta solo se il viaggio costa
  (non provato: una base in rete). `OGGETTI.md` e il README della libreria ora lo dicono. Nella
  bottega l'elenco dei prodotti tiene `Fetch`: venti righe, differenza di un decimo di millisecondo.
- **Trovato misurando**: (1) `basedb` trova una colonna per nome rifacendo il minuscolo di ogni nome
  a ogni lettura (`TDbStatement.ColumnIndex`): è l'ipotesi sul costo di `Fetch`, non verificata;
  (2) `TOrmBasedb` senza `Close` lascia aperte le istruzioni preparate: il programma di misura si è
  fermato su MySQL a 16 382 (difetto del programma, ma è una trappola per chi usa la libreria da
  sola). Tutti e due in `NEXT_SESSION.md`; nessuno toccato.

## 2026-12-26 — Hibernate, tappa H3d: l'elenco dei prodotti dell'area sul DAO generico

Chiude H3. Era la O5 rimandata: l'elenco dell'area si ordina anche per categoria, e senza criteri
attraverso i legami non poteva stare sul DAO generico.

- **Bottega**: `TProdottoRiga` (`models/prodottorigamodel.pas`) è la riga della tabella `prodotti`
  con poche colonne e `Reference('Categoria', 'CategoriaId')`; `TProdottoRigaDao` non ha SQL:
  `Fetch('Categoria')` e `FindForTable`. Una lettura per il conto e una per la pagina, con la
  categoria di ogni riga. `TAdminProdottiController.Elenco` usa lui; `TProdotto` e `TProdottoDao`
  restano per il negozio (prezzo in vigore calcolato, più venduti) e per scrivere.
- **Motore**: `TPspEntityDao.SortProperty(Colonna)`, da ridefinire: quale proprietà ordina le righe
  quando chi guarda sceglie una colonna della tabella. Così l'indirizzo resta `?o=categoria` e il DAO
  dice `'Categoria.Nome'`.
- **Una differenza voluta nelle risposte registrate** (`tests/attese/bottega/scambio.txt`, una riga:
  la pagina dell'elenco ordinata per prezzo). Prima l'ordine seguiva il prezzo in vigore (con
  l'offerta) mentre la colonna mostra il prezzo di listino: i prezzi apparivano fuori ordine (39, 29,
  29, 34, 28…). Ora segue il prezzo mostrato (33, 32, 29, 29, 28…). Letta riga per riga: stesse
  colonne, stesso formato, cambia solo l'ordine. Da confermare dall'utente (`NEXT_SESSION.md`).
- **Verifiche**: 304 + 22 sulle tre basi; prove dal vivo 210, 10 e **271** (due nuove: l'ordine per
  categoria nei due versi, il prezzo più basso in cima; nella seconda avevo scritto io un'attesa
  sbagliata, 9,00 € invece di 3,50 €: controllato nei dati dimostrativi, 350 è il minimo); risposte
  registrate 234 dopo la nuova registrazione.
- Non provato: l'elenco con un prodotto senza categoria (la `left join` lo mostra con la cella
  vuota; prima, con la `join`, spariva); la velocità dell'elenco.

## 2026-12-26 — Hibernate, tappa H3c: «o» e proiezioni

Nella libreria (`pasbernate` `b099143`), poi qui col commit fissato.

- **«o»**: `Esempio.AnyOf(TPspExample.Create(nil).WhereText(…).WhereText(…))`: un gruppo di
  alternative fra parentesi, che è una condizione in più fra le altre (`(a or b) and c`). È la
  `disjunction` di Hibernate. Il gruppo porta solo criteri (anche attraverso un legame) e il suo
  `IgnoreCase`; un gruppo vuoto non aggiunge nulla (come fa Hibernate: serve ai moduli di ricerca che
  lo riempiono secondo ciò che arriva); un gruppo con esempio, ordine, `Fetch` o altri gruppi è rifiutato.
- **Proiezioni**: `CountBy(Esempio, 'Categoria.Nome', Conti)` (un `group by`: valore, quante righe;
  le righe senza valore per prime su ogni base, perché PostgreSQL e MySQL non sono d'accordo su dove
  mettere i NULL), `SumOf` (intero) e `SumFloatOf`. Nel DAO dei siti sono metodi di
  `TPspEntityDao`; `TPspCount` è la riga di un conto.
- **Verifiche**: libreria 15 test su SQLite e sui tre server (le somme tornano come decimali su
  MySQL e PostgreSQL: lette bene); qui 304 + 22 sulle tre basi, prove dal vivo 210, 10, 269, risposte
  registrate 234.
- Non fatto: minimo, massimo, media; gruppi dentro i gruppi; `TPspCount` non è un oggetto delle
  viste (un controller ne fa ciò che la vista deve vedere).

## 2026-12-26 — Hibernate, tappa H3b: `Fetch`

Nella libreria (`pasbernate` `ebbef6c`), poi qui col commit fissato.

- **Che cosa c'è**: `TPspExample.Create(nil).Fetch('Categoria')`: la tabella dell'oggetto legato è unita
  e le sue colonne sono lette nella stessa istruzione (`t1.nome as t1_nome`); ogni riga trovata ha il
  suo legato. È il «join fetch» di Hibernate: una lettura invece di due (`LoadReferences` ne faceva
  una seconda con `in`). Criteri, ordine e `Fetch` sullo stesso legame usano una sola unione.
- **Scelte**: fra oggetti staccati ognuno riceve un legato suo; nella sessione (`Query`) lo stesso
  oggetto per lo stesso legato, quello che la sessione già gestisce. Un oggetto che la sessione aveva
  già e a cui nel frattempo è stato cambiato il legame tiene ciò che ha. `FindFirst` porta il legato
  nell'oggetto dato. Una lista non si legge così (le righe si moltiplicherebbero e le pagine
  salterebbero): resta `LoadChildrenOf`, e `Fetch('Lista')` è rifiutato.
- **Verifiche**: libreria 15 test su SQLite e sui tre server; qui 304 + 22 sulle tre basi (prova in
  `orm.tests.pas`), prove dal vivo 210, 10, 269, risposte registrate 234.
- Non provato: che l'istruzione sia davvero una sola non lo conta nessun test (lo dice il codice: non
  c'è una seconda lettura); la velocità rispetto a `LoadReferences`.

## 2026-12-26 — Hibernate, tappa H3a: criteri e ordine attraverso un legame

La prima tappa fatta dentro la libreria (`pasbernate` `667ffbb`), poi portata qui col commit fissato.

- **Che cosa c'è**: in un criterio o nell'ordine il nome può essere `Legame.Proprietà`
  (`WhereText('Categoria.Nome', pcEqual, 'Tè')`, `OrderBy('Categoria.Nome')`). La tabella dell'oggetto
  legato (`Reference`) è unita con una `left join` e le colonne prendono un alias (`t0`, `t1`). È
  l'alias su un'associazione dei criteri di Hibernate, a un livello.
- **Scelte**: `left join`, così chi non ha il legato resta nell'elenco (e `WhereNull('Categoria.Nome')`
  lo trova); un legame solo (`A.B.C` rifiutato con un messaggio suo); non attraverso una lista (darebbe
  righe doppie). Una ricerca che non nomina legami scrive l'istruzione di sempre, senza alias: per chi
  c'era già non cambia nulla. Valgono conti, pagine, `Query` della sessione e l'ordine dato da fuori
  (`FindSorted`, quindi le intestazioni di una tabella).
- **Trovato strada facendo**: nella libreria la parola «ordinamento» dei messaggi era rimasta fissa in
  italiano; ora viene dai testi (`word-order`), e qui resta «ordinamento».
- **Verifiche**: libreria 15 test su SQLite e sui tre server; qui 304 + 22 sulle tre basi (una prova
  nuova in `orm.tests.pas`, coi tre messaggi nuovi in italiano), prove dal vivo e risposte registrate
  uguali. Al primo giro è caduta la verifica di memoria dei caricamenti (+3 020 kB contro 3 000): è
  quella che cade una volta su quaranta (`NEXT_SESSION.md`), i caricamenti non passano dall'ORM; al
  secondo giro 210 su 210. Soglia non toccata.
- Non misurata la velocità: le ricerche senza legami compongono lo stesso SQL di prima.

## 2026-12-26 — ORM in una libreria, tappa E4: il motore sopra `pasbernate`

L'estrazione è finita: nel motore non c'è più una copia dell'ORM.

- **Tolti** `ormcore.pas` e `ormmeta.pas`. `psporm.pas` usa `pasbernate.core`, `.meta`, `.faults`;
  `pspmapping.pas` è diventato lo strato dei nomi (`TPspMapping` è `TOrmMapping`) e porta i testi
  italiani dei messaggi della libreria (`TPspOrmTexts`, dato a `OrmUseTexts` all'avvio dell'unità): i
  siti leggono gli stessi messaggi di prima, parola per parola (lo dicono i test, non toccati).
- **Strumenti**: `PASBERNATE_REPO` e `PASBERNATE_COMMIT` in `toolchain.version`, il blocco in
  `toolchain.sh` (dopo `basedb`; `PASBERNATE_SRC` per lavorarci), la dipendenza nei sei `project.xml`.
  Le librerie sono sette.
- **Verifiche**, senza `PASBERNATE_SRC` (cioè con la libreria scaricata al commit fissato): 304 + 22
  test sulle tre basi, prove dal vivo 210, 10 e 269, risposte registrate 234; i 14 test della libreria
  sui tre server.
- Non misurata di nuovo la velocità: il codice che gira è quello di E1 (misurato uguale a prima), più
  la composizione dei messaggi, che avviene solo negli errori.
- Da qui una correzione all'ORM si fa nella libreria: push, `PASBERNATE_COMMIT` nuovo, le tre prove
  senza `PASBERNATE_SRC`. Un messaggio nuovo della libreria va aggiunto a `TPspOrmTexts`.

## 2026-12-26 — ORM in una libreria, tappa E3: il generatore dei descrittori

Tutto nel repository `pasbernate` (commit `f16d15e`); qui cambiano solo i documenti.

- **`pasbernate.generator`**: legge le unità di un programma, trova nella parte `interface` le classi
  che hanno un metodo `Mapping` (è l'`@Entity` della libreria; con `--all` tutte) e scrive un'unità coi
  loro descrittori, che si registrano da soli all'avvio (`OrmClasses()`, l'elenco predefinito: chi non
  ha un registro suo non deve scrivere altro). Diventano proprietà i campi e le proprietà delle
  sezioni `public` e `published`, ereditati compresi; un membro di un tipo che non sta in una colonna
  è lasciato fuori; una proprietà senza `write` è calcolata.
- **Il programma** è `tools/descriptors` (`pasbernate-descriptors --unit=… --output=… file…`); **il
  plugin** è lo stesso `pasbuild-generate` di questo progetto, copiato là: non aveva nulla di nostro
  dentro, ed è fatto per questo.
- `TOrmEntityDao.CreateFor(Database, 'TAutore')`: un DAO per una classe descritta senza scrivere la
  sua classe.
- **Test**: 14. Ciò che il generatore scrive da `shelf.pas` è il file che sta nel repository (provato
  che il confronto morde: cambiando una riga del file il test fallisce), e con quei descrittori si
  scrive e si rilegge su SQLite con la cascata.
- Non provato: i quattro test nuovi sui tre server (usano SQLite); il generatore su sorgenti veri
  diversi da quelli dei test. Il generatore del motore (`pspbeangen`) resta il suo: descrive le classi
  anche alle pagine, e a E4 passerà alla libreria i suoi descrittori.

## 2026-12-26 — ORM in una libreria, tappa E2: nasce `pasbernate`

Il nome l'ha scelto l'utente: `pasbernate`, perché chi conosce Hibernate capisca dal nome (come
NHibernate). Repository pubblico `francescotinti/pasbernate`, sorgenti in `~/IdeaProjects/pasbernate`.

- **Che cosa c'è**: `pasbernate.core` (da `ormcore`; il DAO si chiama `TOrmDao`), `pasbernate.meta`
  (da `ormmeta`), `pasbernate.mapping` (da `pspmapping`: `TOrmMapping`, `OrmDeclareMapping`),
  `pasbernate.faults` e `pasbernate.basedb`, nuove. Commenti tradotti in inglese da un aiutante; che il
  codice fosse rimasto identico è stato controllato togliendo i commenti e confrontando.
- **Errori con codice e parti**: i 43 messaggi italiani sono diventati `OrmFault('key-not-writable',
  [Classe, Chiave])`; il testo inglese lo compone la libreria, e chi la ospita può dare i suoi testi
  (`OrmUseTexts`). I testi italiani, ricavati dagli originali con lo stesso codice, sono in
  `tools/pasbernate-italiano.json`: serviranno a E4 perché i siti leggano gli stessi messaggi di oggi.
- **`TOrmBasedb`**: la porta verso la base sopra le connessioni di `basedb`, per chi non ha una
  sessione dei dati sua: un'istruzione alla volta, date mai assegnate come NULL, `Transact` (la sessione
  scrive prima della conferma e dimentica dopo un annullamento), errori `EOrmData`,
  `EOrmDuplicateKey`, `EOrmNotFound`.
- **Test**: 10, con due classi descritte a mano (autori e libri): piano, errori, CRUD, ricerca per
  esempio, legami, sessione, cascata; su SQLite e, con `PASBERNATE_TEST_PG`, `…_MYSQL`, `…_MYSQL8`,
  sui tre server (provato che girano davvero: con un indirizzo sbagliato il test fallisce).
- **README**: una tabella «in Hibernate → qui» in cima, e ciò che manca detto chiaro.
- Non fatto qui: il generatore dei descrittori (E3) e il motore sopra la libreria (E4): fino ad
  allora il motore usa ancora `ormcore.pas`, e le due copie vanno tenute uguali.
- Da sapere: in Blaise `Testo + Modello[Indice]` non compila («Left operand of '+' must be numeric»):
  `Copy(Modello, Indice, 1)`.

## 2026-12-26 — ORM in una libreria, tappa E1: il nucleo separato dal motore

L'utente vuole l'ORM in una libreria sua, come le altre («mattoncini» per i progetti in Blaise), prima di
H3; il nome è da scegliere fra `ormdb` e `pasbernate`. E1 è la parte che si fa qui dentro: dividere
`psporm.pas` senza cambiare nulla per i siti.

- **`ormcore.pas`**: tutto l'ORM (piano, ricerca per esempio, sessione, cascata), che ora non nomina
  più `pspbean`, `pspscript`, `pspdb`, `pspdao`, `psptable`. Usa solo `pspmapping` e `ormmeta`.
- **`ormmeta.pas`**, il confine: `TOrmClass` (il descrittore di una classe: Blaise non ha riflessione,
  quindi qualcuno deve dire quali proprietà ci sono e come si leggono), `TOrmDatabase` (la porta verso
  la base: un'istruzione, i parametri, la riga corrente, gli errori nella forma di chi ospita),
  `TOrmValue` (un valore col suo tipo, al posto di quello dell'interprete).
- **`psporm.pas`** resta, sottile: `TPspOrmClass` descrive al nucleo le classi del generatore (creata
  una volta per classe, tenuta in `TPspBeanClass.Persistence`), `TPspOrmDatabase` è la sessione dei
  dati della richiesta, `TPspEntityDao` passa ogni metodo al DAO del nucleo. I nomi di sempre
  (`TPspExample`, `TPspEntityPlan`, `EPspMapping`, `pcEqual`…) sono alias di quelli del nucleo:
  Blaise li accetta (provato con un programma a parte: alias di classe, di enumerazione, di eccezione
  in `on E:`, costanti che rinominano i valori di un'enumerazione).
- `FindForTable` resta nel motore (conosce `TPspTable`): il nucleo offre `FindSorted`.
- Siti e test non cambiano di una riga: 304 test sulle tre basi, prove dal vivo e risposte registrate
  uguali.
- **Velocità** (stessa misura di H2d, programma di prima e di adesso a giri alternati): home 1 928 e
  1 933 richieste al secondo, categoria 5 038 e 5 001, pagina di un prodotto 7 527 e 7 588. Ogni
  proprietà letta o scritta passa da una conversione in più (dal valore dell'interprete a quello del
  nucleo): non si vede.
- Da sapere: in Blaise `FOwner.ClassName` su un campo `[Unretained]` di una classe dichiarata in
  avanti non compila («Type 'FOwner' has no field 'ClassName'»): `TObject(FOwner).ClassName`.

## 2026-12-26 — Hibernate, tappa H2d: la bottega scrive dalla sessione

- **Utenti**: `CambiaParola`, `SegnaAccesso`, `Aggiorna`, `ImpostaEmail` prendono l'utente con `Find`,
  cambiano la proprietà e chiamano `Flush`: in `TUtenteDao` non c'è più SQL. Un indirizzo di posta già
  di un altro: `Flush` solleva `EPspDuplicateKey` e l'oggetto col valore rifiutato esce dalla sessione
  (`Evict`). La versione ora è «letta + 1» e non più `versione + 1` nell'SQL: lo chiuderà H4.
- **Categorie**: `Sposta` scambia l'ordine di due oggetti seguiti dentro `InTransaction`; scrive la
  sessione alla conferma.
- **Caratteristiche di un prodotto**, l'esempio di cascata: la tabella c'era già (la pagina del prodotto
  la mostra), ma dall'area non si cambiava. `TSchedaTecnica` (il prodotto visto come padrone della
  lista `Voci`, `public`) e `TCaratteristica` sono dichiarate nel file del sito con
  `cascade="save" orphans="delete"`; `TSchedaTecnicaDao.Scrivi` cambia la lista dentro una
  transazione e non contiene SQL. Nel modulo del prodotto una casella, una caratteristica per riga
  («Materiale: ferro»); un campo nascosto dice che il modulo le portava, così chi salva senza quel
  campo (le API, le prove) non le cancella. Tre verifiche nuove nella prova della bottega (269).
- **Velocità** (`ab -k -c 8`, senza `--dev`, basi in `/dev/shm`, sei giri da 8 000 richieste): la home
  1 967 richieste al secondo prima di H2 (`a22a346`), 1 903 col motore di H2c e il sito di prima,
  1 924 adesso; la pagina di un prodotto 7 685 e 7 749, la categoria 5 034 e 5 018. Tre build, differenze
  entro il 3% e non in fila: non attribuibili alla sessione (una pagina che non la usa esegue in più
  un confronto con `nil` a fine richiesta). Non misurato con 1 e 4 thread.
- **Non provato**: l'avviso con `--dev` per i cambi non scritti a fine richiesta non ha una prova
  automatica (nessun sito d'esempio ne lascia).

## 2026-12-26 — Hibernate, tappa H2c: la cascata

- **`cascade` e `orphans`** su `Children` e `Reference`, nella classe (`Into.Cascade`,
  `Into.DeleteOrphans`) e nel file del sito (attributi di `<children>` e `<reference>`). All'inizio di
  ogni `Flush`, e subito in `Persist`, la sessione passa i legami con cascata dei suoi oggetti: gli
  elementi di una lista ricevono la chiave dell'oggetto, i nuovi nascono, gli staccati si riscrivono;
  con `orphans="delete"` le righe degli elementi tolti vanno via; con `all` togliere l'oggetto toglie
  le righe della lista con una sola istruzione. Un `Reference` dà la sua chiave al legame.
- **Liste note.** Una lista si scrive solo se la sessione sa che cosa c'è nella base (caricata con
  `LoadChildren` su un oggetto seguito, o di un oggetto nato con `Persist`): altrimenti una lista
  vuota perché mai caricata sembrerebbe svuotata, e con gli orfani cancellerebbe tutto.
- **Scelte**: per un `Reference` la cascata è solo `save`; `orphans` vuole `cascade`.
- **Oggetti e liste `public`** (rimandati da H1): il generatore li descrive come legami «hidden»
  (`PspBeanPersistentNested`); pagine, JSON e richieste continuano a vedere solo quelli published.
  Solo fra oggetti semplici: le proprietà `public` che iniettano DAO e servizi restano fuori.
  `Save` è diventato una funzione dell'unità (`InsertRow`) che la sessione usa per le altre classi.
- **Verifiche**: 304 test coi tre server (nuovo `CascadeReachesTheLinked`), `testbeansgen.pas` rifatto.

## 2026-12-26 — Hibernate, tappa H2b: la sessione scrive ciò che cambia

- **Com'era e com'è.** Di ogni oggetto seguito la sessione tiene il valore di ogni colonna, come testo,
  preso alla lettura (`TPspTracked.Snapshot`). `Flush` confronta e scrive una `update` per oggetto con
  le sole colonne cambiate; poi toglie le righe segnate da `Remove`, dall'ultima seguita. `Persist`
  scrive subito (è `Save`) e da lì segue l'oggetto.
- **Quando.** `Flush()` e la fine di `InTransaction`: `TPspDbSession.Commit` avvisa ciò che ha
  attaccato (`TPspDbAttachment.BeforeCommit`, classe nuova in `pspdb.pas`: lo strato dei dati non
  conosce l'ORM), `Rollback` lo avvisa dopo (`AfterRollback`: la sessione dimentica tutto). Mai a fine
  richiesta: con `--dev` il motore scrive un avviso (logger `psp.orm`) se restano cambi non scritti.
- **Prima di una ricerca**, solo dentro una transazione (la nota dell'agente a lato: fuori, una ricerca
  dopo un modulo rifiutato scriverebbe i valori rifiutati). `TPspDbSession.InTransaction(Conn)` è nuova.
- **MySQL** dice zero righe toccate anche quando i valori sono gli stessi: per dire «la riga non c'è
  più» `Flush` la cerca con una seconda lettura, solo in quel caso.
- **Verifiche**: 303 test coi tre server (nuovo `FlushWritesWhatChanged`). L'avviso con `--dev` non ha
  ancora una prova sua: la avrà con la bottega (H2d).

## 2026-12-26 — Hibernate, tappa H2a: la sessione, identità

Piano H2 (la sessione) approvato in quattro parti, con quattro scelte: la porta è il DAO; si scrive con
`Flush()` e alla fine di `InTransaction`, mai a fine richiesta (un modulo rifiutato non deve finire
nella base); `Flush` da solo prima di una ricerca; i metodi di oggi restano. Una nota dell'agente a
lato ha fatto vedere che le scelte 2 e 3 si contraddicevano (una ricerca dopo un modulo rifiutato
avrebbe scritto i valori rifiutati): il `Flush` prima di una ricerca varrà solo dentro
`InTransaction`, come in Hibernate. Da confermare dall'utente.

- **`TPspEntitySession`** (`psporm.pas`): gli oggetti seguiti, uno per classe e chiave. Sta attaccata
  alla sessione dei dati (`TPspDbSession.Attachment`, campo nuovo, lasciato andare da `Finish`): i DAO
  di una richiesta la condividono, e non passa ad altre.
- **Nel DAO**: `Find`, `Require`, `Query`, `QuerySome`, `QueryFirst`, `Refresh`, `Evict`,
  `Contains`, `Clear`. Una ricerca non rilegge una riga già seguita. `Refresh` legge in un oggetto
  nuovo e riporta colonna per colonna, così una colonna NULL non lascia il valore di prima.
- **I legati** di un oggetto seguito sono gli oggetti della sessione (lo stesso reparto per tutti i suoi
  articoli); fra oggetti staccati resta una copia per ciascuno, come prima.
- **Verifiche**: 302 test coi tre server (nuovo `TheSameRowIsTheSameObject`), prove dal vivo e risposte
  registrate.

## 2026-12-26 — Hibernate, tappa H1c: gli utenti della bottega mappati in XML

- **`TUtente`** è un'entità senza cambiare una riga della classe (solo il commento): impronta, attivo,
  date e versione erano già proprietà `public`. La mappatura sta tutta in `context.xml`, alla maniera
  di un file hbm: `<entity class="TUtente" table="utenti" db="bottega" auto="false">` con `<id>` e nove
  `<property>` (`Email` e `Versione` con `empty-null`: l'unicità della posta non vale fra i vuoti). `Permesso`, che decide la
  guardia, non è elencata e non è una colonna.
- **`TUtenteDao`** deriva da `TPspEntityDao`: `PerId`, `PerNome`, `PerEmail`, `Elenco`, `Quanti`,
  `AmministratoriAttivi`, `Crea` senza SQL. `PerNome` e `PerEmail` usano un criterio e non un esempio
  (un nome vuoto deve trovare nessuno, non tutti). Si legge in un oggetto nuovo e si riporta in quello
  di chi chiama: `Get` lascia com'è una proprietà la cui colonna è NULL, e l'oggetto di chi chiama può
  essere già pieno (la posta tolta sarebbe rimasta).
- **Restano SQL scritto** `CambiaParola`, `SegnaAccesso`, `Aggiorna`, `ImpostaEmail`: scritture di una
  o due colonne; un `Update` della riga intera da un oggetto letto prima potrebbe rimettere un'impronta
  vecchia. Lo risolvono la sessione (H2) e le versioni (H4).
- **Le risposte registrate hanno fermato una differenza**: la riga di un utente nuovo nasceva con
  `versione` 0 invece che NULL (`tests/attese/bottega/base.txt`). Non voluta: `Versione` ha
  `empty-null="true"` come `Email`, e la riga nasce uguale a prima (`ultimo_accesso` NULL perché una
  data mai assegnata si scrive NULL).
- **La verifica di memoria dei caricamenti è fallita ancora una volta** nel giro di controllo (da 37 532
  a 42 068 kB: +4 536, soglia 3 000). Non ritarata; misurata su venti giri per parte. Col programma di
  H1: 388, 1404, 8, 8, 2032, 772, 12, 2424, 12, 1040, 1400, 400, 392, 20, 1992, 772, 8, 12, 12, 392. Col
  programma di prima di H1 (`c12c7fc`, in una cartella a parte): 16, 1408, 768, 12, 384, 8, 24, 4, 12,
  780, 780, 780, 408, 1012, 20, 1168, 8, 4, 400, 1016. Stessa mediana (circa 400), coda un po' più lunga
  nei venti di adesso ma dentro ciò che si era già visto il 2026-12-25 (fino a 2 024, una volta 3 416).
  H1 non tocca i caricamenti. Resta una decisione dell'utente (`NEXT_SESSION.md`).
- **Verifiche**: 301 test coi tre server, prove dal vivo 210, 10, 266 senza cambiare un'attesa, risposte
  registrate 234.

## 2026-12-26 — Hibernate, tappa H1b: l'ORM usa le proprietà conservate; `<id>`, `<property>`, `auto="false"`

- **`psporm`** costruisce il piano di una classe dalle published più quelle della sezione `public`
  (`PspBeanPersistent`) e le legge e scrive con `PspBeanLoad`/`PspBeanStore`: `Get`, `Save`, `Update`,
  esempio, criteri e ordine valgono per tutte e due. **`MapRow`** (`pspdao`) riempie anche loro.
- **Alla maniera dei file hbm** (domanda dell'utente: «non potremmo mappare attraverso XML le colonne
  di ogni entità?»): l'XML c'era già da O1 (`<entity>`, `<column>`); ora ha anche i nomi di Hibernate,
  `<id name column>` e `<property name column empty-null>`, e `auto="false"`: sono colonne solo la
  chiave e le proprietà elencate. Nel metodo `Mapping`: `OnlyListed()`, e `Column('Nome')` senza il
  nome della colonna per elencare. Ciò che l'XML non può fare è l'accesso al campo: Hibernate usa la
  riflessione, qui serve il codice del generatore (H1a).
- Messaggi cambiati: «non ha una proprietà «X» da conservare», «la chiave … non è una proprietà
  scrivibile» (non più «published»).
- **Verifiche**: 301 test coi tre server (nuovo `StoredButNotShown` in `orm.tests.pas`: salva, rilegge,
  cambia, cerca per esempio, per criterio, ordina, `MapRow`, solo l'elencato; e il file del sito),
  prove dal vivo 210, 10, 266, risposte registrate 234.

## 2026-12-26 — Hibernate, tappa H1a: proprietà conservate ma non mostrate, generatore e motore

L'utente ha detto l'obiettivo: un piccolo Hibernate in Pascal. Tappe H1–H6 approvate; H1 in tre parti.

- **Il problema**: il generatore teneva solo la sezione `published`, e pagine, JSON, moduli e ORM
  leggevano lo stesso elenco: «conservare» e «mostrare» erano la stessa cosa (`TUtente` non poteva
  essere un'entità senza pubblicare l'impronta della parola d'ordine).
- **Il generatore** legge anche le proprietà della sezione `public` degli oggetti del sito: quelle con
  `read` e `write` e un tipo che sta in una colonna (numeri, testo, Boolean, date). Le altre forme
  (sola lettura, liste, indici, tipi sconosciuti) si saltano senza errore. Per le classi che ne hanno
  scrive tre metodi in più (`Stored`, `StoredGet`, `StoredSet`): un canale a parte.
- **`pspbean.pas`**: `PspBeanPersistent`, `PspBeanPersistentProperty`, `PspBeanLoad`, `PspBeanStore`,
  per chi conserva. `PspBeanProperties`, `PspBeanGet` e `PspBeanSet` non cambiano: pagine, `PspJsonOf`,
  `TPspForm.CopyTo`, corpo JSON delle richieste e argomenti delle azioni non vedono nulla di nuovo.
- Blaise non ha riflessione: ciò che Hibernate fa a runtime (`access="field"`) qui lo scrive il
  generatore. La descrizione può stare in XML; l'accesso dev'essere codice compilato.
- **Verifiche**: 300 test (uno nuovo, `StoredButNotShown`: elenco, lettura e scrittura per nome, JSON,
  modulo, pagina), prove dal vivo 210, 10, 266, risposte registrate 234. `pspstdbeans.pas` non cambia;
  cambia `bottegabeans.pas` (le classi della bottega con proprietà `public`).

## 2026-12-26 — ORM, tappa O4: la bottega, a metà

- **Sul DAO generico**: `TCategoriaDao` (da `TPspEntityDao`: `Carica`, `Trova`, `Crea`, `Aggiorna` senza
  SQL; restano scritti «togli solo se è vuota» e lo scambio di posto) e `TAppLogDao` (la pagina di
  `/admin/errori` è una ricerca per esempio con `FindForTable`; classe nuova `TAppLog`). `TCategoria` ha
  una proprietà in più, `Ordine`. La tabella la dice la classe, la base il file del sito (`<entity class
  db>`): i due modi insieme.
- **Il generatore** riconosce `TPspEntityDao` come DAO (un `<bean>` del file del sito); ciò che scrive per
  i test non cambia.
- **Non spostati**, contro il piano approvato (che nominava categorie, utenti e prodotti): `TUtenteDao`,
  perché l'impronta della parola d'ordine in `TUtente` apposta non è published e il DAO generico vede solo
  le proprietà published (pubblicarla la darebbe alle viste e a `PspJsonOf`); `TProdottoDao`, perché
  `TProdotto` è un modello per le viste (prezzo in vigore, nome della categoria da un'unione) e l'elenco
  dell'area si ordina per categoria. Le strade sono in `NEXT_SESSION.md`: decide l'utente.
- **Il controllo all'avvio provato dal vivo**: con `<column property="Nome" name="titolo"/>` la bottega non
  parte (uscita 2): «TCategoria: la tabella categorie della base «bottega» non corrisponde alla classe
  (colonne attese: id, ordine, slug, titolo, descrizione): DB: no such column: titolo».
- **Verifiche**: 299 test (coi tre server), prove dal vivo 210, 10, 266 senza cambiare un'attesa, risposte
  registrate 234.

## 2026-12-26 — ORM, tappa O3: associazioni

- **Dichiarate nella mappatura** (`pspmapping.pas`): `Reference(Proprietà, Legame)` per un oggetto legato
  (molti a uno), `Children(Proprietà, Legame, Ordine)` per una lista (uno a molti); nel file del sito
  `<reference>` e `<children>` dentro `<entity>`. Le proprietà sono quelle che il generatore già descrive
  come oggetto o lista (`TPspNestedProperty`): nulla di nuovo nel generatore.
- **Caricate solo su richiesta** (`psporm.pas`): `LoadReference`, `LoadChildren`, e per un elenco intero
  `LoadReferences`, `LoadChildrenOf` con una lettura sola (`in (…)` a 200 chiavi per volta), invece di
  una per riga. Ogni oggetto riceve una copia sua del legato; una lista già piena non si ricarica.
- **Controlli**: la proprietà dev'essere un oggetto o una lista scrivibile, il legame una colonna intera
  (della classe per `Reference`, dell'altra per `Children`), l'altra classe deve avere una tabella.
  Ciò che riguarda l'altra classe si guarda dopo (`PspCheckLinks`: due classi possono nominarsi a
  vicenda), al primo caricamento e all'avvio del server.
- **Test**: `LinkedRows` (anche 450 chiavi, tre letture) e `LinksThatDoNotStand`; classi di prova
  `TArticoloLegato` e `TReparto`. 299 test, anche sui tre server.

## 2026-12-25 — ORM, tappa O2: ricerca per esempio, ordinamento, pagine

- **`TPspExample`** (`psporm.pas`): un oggetto della classe coi valori cercati; `Contains`, `StartsWith`,
  `IgnoreCase`, `Exclude`, i criteri aggiunti (`WhereInteger`, `WhereText`, `WhereFloat`, `WhereBoolean`,
  `WhereDate`, `WhereDateTime`, `WhereNull`, `WhereNotNull`, con `TPspCompare`), `OrderBy`,
  `OrderByDescending`. Zero, vuoto, falso e data mai assegnata non filtrano (scelta approvata); con la
  chiave nell'esempio conta solo quella (come in bshd5).
- **Nel DAO**: `FindFiltered`, `FindSome` (salta e prendi), `FindFirst`, `CountFiltered`, `FindForTable`
  (totale, ordine scelto da chi guarda e pagina di una `TPspTable`), `DefaultOrder` da ridefinire. In
  fondo a ogni ordine va la chiave, perché le pagine non si scambino le righe.
- **«Contiene» senza `like`**: `%` e `_` nel testo cercato sarebbero jolly, e la clausola `escape` non
  accetta ovunque un parametro (e un apice nell'SQL il motore lo rifiuta). Ogni base ha la sua funzione:
  `instr` (SQLite), `strpos` (PostgreSQL), `locate` (MySQL); la base si riconosce da `Connection().Kind`.
- **MySQL non bada a maiuscole** di suo: un'attesa del test («orzo» non trova «Orzo») era vera solo sulle
  altre due basi. Corretta l'attesa, detto nei documenti.
- **`TPspTable.Choose(Colonna, Decrescente, Pagina)`**: ordinamento e pagina senza leggere la richiesta
  (un'API, un lavoro; serviva al test).
- **Test**: `RowsByExample` in `orm.tests.pas`. 297 test, anche sui tre server.
- **Una verifica di memoria fallita una volta** nelle prove del server («memoria dopo 2000 caricamenti da
  200 kB»: da 38 860 a 42 276 kB, +3 416 contro una soglia di 3 000). Non ritarata: misurata venti giri col
  programma di questa tappa e venti con quello di O1 (`c428b80`, in una cartella a parte). O2: 208, 404,
  16, 20, 1224, 4, 388, 20, 4, 20, 12, 204, 1556, −380, 800, 8, 16, 28, 768, 2024. O1: 792, 400, 24, 784,
  396, 1788, 20, 8, 1980, 12, 16, 12, 408, 788, 416, 1016, 16, 12, 8, 8. Stessa distribuzione, con una
  coda che arriva a 2 000: il fallimento è quella coda, non questa tappa (che i caricamenti non li
  tocca). Al secondo giro le prove passano. Se la soglia è stretta lo decide l'utente.

## 2026-12-25 — ORM, tappa O1: mappatura e operazioni per chiave

Piano O1–O4 approvato dall'utente con quattro scelte: nel motore e non in una libreria nuova; la mappatura
dichiarata nei due modi delle regole (classe o file del sito); nell'esempio di ricerca zero e vuoto vogliono
dire «non filtrare»; forma a DAO come in openutils-bshd5 (letto prima di pianificare: se ne prendono le
idee, non il codice), non active record.

- **`pspmapping.pas`** (senza dipendenze dal motore): `TPspMapping` (`Table`, `Database`, `Key`, `Column`,
  `Skip`, `EmptyIsNull`), il registro delle dichiarazioni del file del sito, `PspColumnName`
  (`PrezzoCent` → `prezzo_cent`, `IVAEstera` → `iva_estera`), `PspIsSqlName`.
- **`psporm.pas`**: `TPspEntityDao` (da `TPspDao`) con `Get`, `Load`, `Exists`, `Count`, `FindAll`, `Save`,
  `Update`, `SaveOrUpdate`, `Delete`; `PspEntityPlan` controlla la dichiarazione (`EPspMapping`);
  `PspMappingProblem` la prova contro la base, e `pspdmain.pas` lo chiama all'avvio dopo le migrazioni.
- **`TPspBean.Mapping`** (virtuale, vuoto) e l'elemento **`<entity>`** del file del sito, con `<column>` e
  `<skip>`; il file vince sulla classe, cosa per cosa.
- **NULL** (nota di un agente a lato, accolta in questa tappa): una colonna NULL si legge zero o vuoto, e
  `Update` l'avrebbe riscritta così; `EmptyIsNull` per proprietà fa scrivere NULL per zero, vuoto e falso.
  Serve alla bottega in O4 (`prodotti.prezzo_offerta`).
- **Interi a 64 bit**: `MapRow` leggeva gli interi con `FieldInt`, che come nelle pagine dà 32 bit: un
  `Int64` di 5 000 000 000 tornava 705 032 704. `FillProperty` (nuovo, usato da `MapRow` e dal DAO
  generico) legge il numero intero.
- **MySQL** conta zero righe se `update` non cambia nulla: `Update` allora guarda se la riga c'è.
- **Test**: `orm.tests.pas` (4 test: nomi, dichiarazioni che non stanno in piedi, righe per chiave, file
  del sito); classe di prova `TConsegna` (date, colonna col nome suo, proprietà esclusa). 296 test, anche
  su PostgreSQL, MariaDB e MySQL 8.
- **Non provato**: il controllo all'avvio dentro un server acceso (nessun sito ha ancora un'entità: arriva
  con la bottega in O4); è provata la funzione che il server chiama.

## 2026-12-25 — Blaise al ramo principale di oggi

- **Fissato** `6d6f9b6a` (90 commit dopo la v0.17.0; costanti, confronti fra interi con e senza segno,
  chiusure dei generici). Il programma della release basta a compilarlo: nessun `BLAISE_BRIDGE`.
- **Nessuna riga cambiata** nel progetto né nelle sei librerie. Passano: 292 test (anche coi tre server
  delle basi), prove dal vivo 210, 10, 266, risposte registrate 207 e 234 (un giro su tre con
  `errore-lenta.psp` di MySQL 8 fallita: il difetto noto di MySQL); `basedb` 28, `migrationsdb` 15,
  `authdb` 20, `validator` 71, `mailkit` 28; i programmi di `segnalazione/` non riproducono nulla
  (`deadline_crash` non rifatto).
- **`logkit` fallisce un test su 79** (`TestOtherFilesAreLeftAlone`: manca `app.log.2026-12-25`), cinque
  giri su sei. **Non è Blaise**: fallisce uguale col programma della release 0.17.0. Il test usa le date dal
  22 al 26 dicembre 2026 e oggi è il 25: la causa non è stata cercata (`NEXT_SESSION.md`).
- **Un errore mio**: la prova doveva restare in `~/.cache/psp-prova`, ma un `./build.sh clean` senza
  `PSP_TOOLS`, dopo aver cambiato `toolchain.version`, ha rifatto anche il compilatore di lavoro. Il
  confronto col vecchio si è fatto col programma della release scaricato. Annotato in `CLAUDE.md`.
- **Velocità non misurata** col compilatore nuovo.
- **La bozza per l'autore** (`~/.cache/psp/segnalazione-scala/BOZZA.md`) riscritta con le misure di oggi:
  il lucchetto a ogni oggetto liberato non c'è più dalla v0.17.0 (49 ns con un thread, 64 con sedici:
  prima 47 e 860), e con lui la dipendenza dalla posizione di `WeakMutex`; restano `TTcpConn.Read`
  (97 µs per 20 KB contro 0,3: `reads.pas`) e la domanda sulle stringhe condivise (13 ns con un thread,
  816 con sedici). Non inviata.

## 2026-12-25 — NEXT_SESSION.md accorciato

- `NEXT_SESSION.md` era arrivato a 1 090 righe, importate in ogni sessione da `CLAUDE.md`: ora tiene solo
  ciò che è aperto (che cosa si fa dopo, ciò che aspetta l'utente o una risposta da fuori, ciò che non è
  stato provato, l'elenco per Active Mind).
- Le note delle tappe finite sono passate, com'erano, in `doc/NOTE_TAPPE.md` (archivio, non si aggiorna).
- `CLAUDE.md`: due regole completate (bandiera nuova, elemento nuovo del file del sito), il comando dei
  soli test del motore.

## 2026-12-25 — Bottega: /admin da solo porta alla pagina del ruolo

- **Segnalato dall'utente**: entrato come amministratore, `/admin/` dava «Pagina non trovata».
  `/admin` non ha mai avuto una pagina (chi non era entrato veniva mandato all'accesso, chi era
  entrato riceveva il 404); non viene dalle tappe della cache.
- **Rimedio, nella bottega**: `TAdminCasaController` su `/admin` rimanda alla pagina del ruolo
  (`CasaDelRuolo`); `TAdminGuard` porta `/admin/` a `/admin`, perché per il dispatcher un
  indirizzo con la barra in fondo è un altro indirizzo (vale per ogni sito: non cambiato nel motore).
- **Provato**: una verifica nuova nella prova della bottega (266); l'attesa `scambio.txt` riscritta
  (`/admin`: da 404 a 302 verso `/admin/prodotti`).

## 2026-12-25 — Cache HTTP, tappa C4: compressione

- **nginx**: `deploy/nginx.conf` comprime (gzip, da 1 KB, `gzip_vary`); il commento dice di BREACH
  e di non accendere anche quella del server. Non provato con un nginx vero.
- **Server**: `--compress` (`pspserver.pas`, `CompressBody`): risposte 200 di testo oltre 1 KB, per
  chi manda `Accept-Encoding: gzip` (`PspAcceptsGzip`, `PspCompressibleType` in `pspcache.pas`);
  `Vary: Accept-Encoding`; il validatore di un file diventa debole. Un file si comprime una volta
  (64 copie in memoria, fino a 1 MB), una pagina a ogni richiesta. Gzip è quello di Blaise
  (`Compression.Gzip`), già usato da `logkit`.
- **Misure** (4 thread, `ab -k -c 16 -n 40000`, tre giri, con e senza l'opzione sullo stesso
  programma): foglio di stile di 8 KB 33 900 → 38 400 al secondo; pagina veloce di 5,7 KB
  (379 byte compressa) 14 200 → 9 900 (−30%); pagina lenta di 5 KB 240 → 236.
- **Un errore mio durante la tappa**: la prima verifica dal vivo usava una pagina di 444 byte,
  sotto la soglia; la prova l'ha detto («394 byte non è più corto di 394»).
- **Provato**: un test nuovo (292), una verifica nella prova del server (153, quindi 210).
- Il piano C1–C4 è finito.

## 2026-12-25 — Cache HTTP, tappa C3: pagine e controller già avuti

- **Controller**: `NotModified(Versione)` (`pspbean.pas`): la risposta parte con un `ETag` debole,
  impronta della versione; se chi chiede ce l'ha già, 304 e il controller esce prima del lavoro
  (lo `stale?` di Rails, `checkNotModified` di Spring).
- **File del sito**: `<etag path="/listino"/>` (`AddBodyETag`): le pagine e i controller sotto
  quell'indirizzo rispondono con l'impronta del corpo; il server confronta dopo che la pagina è
  girata. Non per le risposte con un cookie nuovo, né se c'è già un validatore.
- **Server**: un 304 deciso da una pagina o da un controller parte senza corpo né tipo; le risposte
  con un validatore e senza `Cache-Control` ricevono `private, no-cache`.
- **Rispetto al piano**: `NotModified` prende un testo, non anche una data; nessun sito d'esempio
  usa le due cose.
- **Provato**: un test nuovo (291) sul controller e sul registro, le attese del file del sito; una
  verifica nuova nella prova del server (152, quindi 209) con una pagina sotto `<etag>`.

## 2026-12-25 — Cache HTTP, tappa C2: durate dal file del sito e indirizzi con la versione

- **File del sito**: `<cache path="/foto" max-age="3600" [immutable="true"]/>` (`AddCache`, `FindCache` in
  `pspbean.pas`): la durata delle copie dei file serviti a quell'indirizzo e sotto, file della radice
  e file di `SendFile`; vince l'indirizzo più lungo; `max-age="0"` è «richiedi ogni volta».
- **`Server.Asset('stile.css')`**: l'indirizzo con la versione del file (`stile.css?v=16-18bcfe56800`:
  dimensione e data, cioè l'`ETag` senza virgolette). Chiesto con la versione che ha adesso, il file
  parte con `max-age=31536000, immutable`; con un'altra versione no. Così stile e script si tengono
  un anno senza regole da scrivere, e cambiano indirizzo quando cambiano.
- **Rispetto al piano**: la versione non è un'impronta del contenuto (non si legge il file a ogni
  pagina, non serve memoria condivisa fra le richieste); `<cache>` non vale per le pagine.
- **Bottega**: `testa.inc` e `piede.inc` chiamano `Server.Asset`. Le risposte registrate tolgono la
  versione prima del confronto (`?v=VERSIONE`), perché viene dalla data dei file.
- **Provato**: due test nuovi (290), le attese del file del sito nei test dei controller; una verifica
  nuova nella prova del server (151, quindi 208) su `tests/contesto/sito.xml`; una pagina nuova,
  `tests/pagine/risorse.psp`, fra le risposte registrate (207, 235 coi server delle basi e Redis).

## 2026-12-25 — Cache HTTP, tappa C1: validatori e 304 per i file

Piano approvato dall'utente il 2026-12-25 (C1–C4: file, durate dal file del sito, pagine e
controller, compressione).

- **Nel motore**: `pspcache.pas`, senza dipendenze (date di HTTP scritte e lette, `ETag` di un file da
  dimensione e ultima modifica, confronto con `If-None-Match` e `If-Modified-Since`). `pspserver`
  mette i validatori su ogni file statico e su ogni file di `Response.SendFile`, e a chi li rimanda
  risponde 304 senza leggere il file; `psphttp` non scrive `Content-Length` in un 304.
- **Scostamento dalla scelta approvata**, da confermare: il piano diceva «senza `<cache>` nessun
  `Cache-Control`: come oggi, più il 304». Le due metà non stanno insieme: con `Last-Modified` e senza
  `Cache-Control` un browser tiene la copia per un tempo che sceglie lui (di solito un decimo dell'età
  del file) senza chiedere, e uno stile cambiato resterebbe vecchio. Per restare «come oggi» i file
  partono con `Cache-Control: no-cache` (tieni la copia, chiedi ogni volta). Una pagina che ha
  già deciso (`Response.Expires`) non viene toccata.
- **Nota del side agent accolta**: nella prima stesura i file sotto `<protect>` e quelli di
  `SendFile` avevano `private, no-cache`, che avrebbe impedito a un proxy di tenere le foto pubbliche
  della bottega. `private` non serve: regole e pagina girano a ogni richiesta, prima del 304.
- **Provato**: cinque test nuovi (`cache.tests.pas`: 288 in tutto), con le date andata e ritorno e
  il server su un file che cambia; una verifica nuova nella prova del server (150, quindi 207): il
  304 su una connessione vera. Le risposte registrate dei file statici hanno una riga in più
  (`cache-control: no-cache`).
- **Non provato**: un browser vero e nginx davanti (che il 304 passi com'è); il guadagno sotto
  carico (un 304 risparmia la lettura del file, costa due `stat`: non misurato).
- **Confronto con gli altri**, chiesto dall'utente: `doc/CONFRONTO.md`, dieci punti contro Spring Boot,
  Rails, Django, Laravel, ASP.NET Core e Phoenix, da una ricerca sulle loro pagine ufficiali (le fonti
  sono lì, coi segni di ciò che è stato letto e di ciò che no).
- **In passata**: tolta da «Che cosa manca» di `TECNICO.md` la riga sulla posta senza TLS (c'è dal
  2026-12-23); in `ROADMAP.md` l'ORM non è più «se servirà»: si farà (utente, 2026-12-25).

## 2026-12-25 — Lavori in sottofondo, tappa L4: la bottega, le misure, lo stato

Il piano dei lavori in sottofondo è finito.

- **Nel motore**: le righe fallite della coda si elencano, si rimettono in coda (tentativi da capo) e
  si tolgono (`PspJobList`, `PspJobRequeue`, `PspJobDiscard` in `pspjobqueue.pas`; per i siti
  `PspQueuedJobs`, `PspQueueCount`, `PspRequeueJob`, `PspDiscardJob` in `pspjobs.pas`, sulla sessione
  della richiesta); `PspJobSummary` dice che cosa porta una riga (di una lettera destinatario e
  oggetto); `PspJobs()` è chi fa girare i lavori, con `Snapshot()` per chi li mostra.
- **Misure** (`/metrics`): `psp_jobs_running`, `psp_job_runs_total{job}`, `psp_job_failures_total{job}`,
  `psp_job_queue_rows{state}`. Le righe della coda le riconta ogni 5 secondi chi fa girare i lavori
  (due `count` nella sessione che già apre per guardare la coda): chi raccoglie le misure non tocca la base.
- **`/ready`**: controllo `jobs`, che non passa solo se la coda non si lascia leggere. Scelta: una
  riga fallita non rende il programma «non pronto» (toglierlo dal bilanciatore non la sistemerebbe, e
  fermerebbe il sito per una lettera non partita); l'allarme va sulla misura delle righe fallite.
- **Bottega**: due lavori nuovi, alle 03:45 il registro dell'area (ultime ventimila righe: prima lo
  faceva `Scrivi`, ogni duecento righe, dentro la richiesta) e alle 03:50 i token dell'API revocati o
  scaduti da trenta giorni (`PurgeTokens`, con `TAccesso` consegnato al lavoro come a un controller);
  `/admin/lavori` (solo amministratori, voce nel menu): lavori dichiarati con ultimo e prossimo giro,
  conti della coda, righe fallite coi pulsanti «Riprova» e «Togli», che lasciano una riga nel registro
  dell'area (gruppo `lavoro`).
- **Non fatto, rispetto al piano**: la pulizia dei valori monouso. `authdb` toglie già gli scaduti a
  ogni valore nuovo, e non ha un'istruzione per farlo da fuori: un lavoro avrebbe chiesto una versione
  nuova della libreria per togliere righe che spariscono comunque al primo recupero di parola.
- **Provato**: il test del motore sulle quattro basi (elenco, rimessa in coda, scarto, misure,
  istantanea); la bottega, 265 verifiche (4 nuove: la pagina, una riga fallita tolta, una rimessa in
  coda e ripresa subito da chi fa girare i lavori, solo l'amministratore; la prova delle pulizie ora
  fa girare ogni secondo tutte e tre, e guarda registri, registro dell'area e token). Le righe fallite
  della prova le scrive uno script nel file della base: farne fallire una davvero chiede un'ora di tentativi.
- Nei documenti il conto delle verifiche della bottega era rimasto a 260 dopo L3 (261 solo in
  `pasbuild-plugins.properties`): ora 265 ovunque.

## 2026-12-25 — Lavori in sottofondo, tappa L3: posta in coda e più programmi

- **`SendMailLater`** nei controller e nei lavori: la lettera è una riga della coda col nome `psp.mail`
  (del motore; un sito non lo può dichiarare né chiedere con `Enqueue`), scritta in un testo solo
  (`PspMailPack`: ogni parte con la sua lunghezza davanti) con HTML, risposta e copie. Chi fa girare i
  lavori la spedisce col `TPspMailer` di sempre; otto tentativi (30 secondi, poi il doppio: poco più di
  un'ora), poi resta fra le fallite.
- **Niente allegati in coda**: la riga sta in 32 KB (su MySQL `text` ne tiene 64). Chi li vuole scrive
  un lavoro in coda che li costruisce e chiama `SendMail`: per questo il contesto dei lavori ora sa
  preparare un messaggio (`MailHtml`, copie, allegati), cosa che in L1 non faceva. In L1 i documenti
  dicevano «`SendMail` da un lavoro», ma `TPspJob` non aveva il metodo: ora c'è.
- **Un lavoro a orario in un programma solo**: tabella `psp_job_runs` (lavoro, ultimo giro). Chi sta per
  fare un giro legge la riga e la cambia solo se è ancora quella letta (confronta e scambia), e solo se
  l'ultimo giro è più vecchio dell'intervallo (mezza giornata per `at`). Ne viene anche ciò che in L1
  era rimasto da decidere: un programma riavviato sa dell'ultimo giro. Vale per i siti con
  `<job-queue>`; gli altri restano com'erano.
- `TPspJobTableStep` crea ora anche `psp_job_runs`: un passo cambiato a un'ora dalla pubblicazione,
  quando nessun sito lo usava; l'avvio controlla che le due tabelle ci siano.
- **Bottega**: migrazione 015, `<job-queue db="bottega"/>`, conferma dell'ordine con `SendMailLater`.
  Le prove che fermavano il sito subito dopo l'ordine ora aspettano la lettera (prima era partita
  prima della risposta). Una verifica nuova (261): coi lavori spenti l'ordine lascia una riga e nessuna
  lettera; un secondo programma sulla stessa base la spedisce e toglie la riga.
- **Provato**: il test del motore esteso (283, sulle quattro basi); bottega 261 al primo giro; nelle
  risposte registrate cambia una riga sola (la migrazione 015 in `base.txt`), e le lettere sono le
  stesse di prima.
- **Un 503 che la coda ha fatto emergere**: la prova sotto carico della bottega, dopo 40 ordini, entra
  nell'area riservata mentre le 40 lettere partono (80 scritture in 0,3 secondi). Tre giri su sei
  `GET /admin/attiva` rispondeva 503 «database is locked», subito e non dopo i 2 secondi d'attesa.
  Causa: il DAO cerca l'utente (una riga) e l'istruzione resta sulla sua riga, quindi la connessione
  tiene il blocco di lettura di SQLite; il deposito del secondo fattore scrive poi sulla stessa
  connessione, e SQLite rifiuta all'istante chi vuole passare da lettura a scrittura mentre un altro
  aspetta di scrivere (aspettare sarebbe uno stallo). Provato chiudendo a forza la lettura: 0 su 6.
  Rimedio tenuto: `TPspDbStatement` (`pspdb.pas`) copiata una riga chiede subito quella dopo
  (`StepAhead`); se non c'è, l'istruzione è finita e il blocco è libero. Nessun cambio per chi scrive
  pagine. Dopo: 0 giri su 30 con la coda che si svuota durante l'ingresso e i caricamenti.
- **E un difetto della bottega venuto a galla col rimedio**: con la lettura avanti un caricamento su
  dodici ogni tanto era rifiutato («La foto non si legge»: 3 giri su 36; senza la lettura avanti 0 su
  24). `RifaiFoto` usava un nome fisso per il file di prova (`prova-foto.jpg`): due richieste insieme
  se lo cancellavano. Finché le richieste restavano in fila sul blocco di SQLite non capitava. Nome
  della richiesta, come già in `AggiungiFoto`: 0 su 40.
- La prova sotto carico ora aspetta le 40 lettere (arrivano in tre decimi di secondo).
- Inciampi: `Packed` è una parola riservata di Blaise (variabile rinominata); il testo di una lettera
  con HTML esce codificato, quindi nei test si cerca l'intestazione, non il testo.

## 2026-12-25 — Lavori in sottofondo, tappa L2: la coda

- **Lavori in coda**: `<job id class queue="true" [attempts]>` e `<job-queue db>` nel file del sito;
  `Enqueue` e `EnqueueLater` negli oggetti del sito (`TPspBean`) e nei lavori stessi. La coda è la tabella
  `psp_jobs` (`pspjobqueue.pas`, unità nuova; passo compilato `TPspJobTableStep`).
- **Scelte fatte scrivendo**: l'identificativo della riga è un testo casuale e i momenti sono secondi
  dal 1970, così tabella e istruzioni sono le stesse sulle quattro basi; la riga riuscita si cancella
  (restano solo le fallite: la tabella non cresce); il fallimento aspetta 30 secondi e poi raddoppia,
  fino a un'ora; `attempts` 5 se non si scrive.
- **`Enqueue` scrive con la sessione di chi chiama**: dentro una transazione il lavoro nasce con lei.
  È ciò che serve alla conferma dell'ordine (l'ordine e la sua lettera insieme).
- **Una riga la prende uno solo** (l'aggiornamento che la segna «in corso» vale solo se è ancora
  pronta): è già la metà di L3 (più programmi sulla stessa coda). Una riga abbandonata torna pronta dopo
  5 minuti: perciò un lavoro in coda deve durare meno, e può girare due volte.
- **Provato**: un test nuovo nel motore (283), su SQLite e, con le variabili, su PostgreSQL, MariaDB e
  MySQL 8 (controllato che li tocchi davvero: con un indirizzo sbagliato fallisce); passa al primo giro
  su tutte e quattro.
- Non provato dal vivo: le fibre del server sulla coda (due righe in `pspdmain`); arriva con la posta
  in coda della bottega (L3).

## 2026-12-25 — Lavori in sottofondo, tappa L1: i lavori a orario

Piano approvato dall'utente il 2026-12-25 (L1 lavori a orario, L2 coda nella base, L3 posta in coda e più
programmi, L4 bottega), con le quattro scelte proposte: coda nella base, orari semplici (`every`, `at`),
giri persi non recuperati, consegna «almeno una volta».

- **`<job id class every|at>`** nel file del sito e **`TPspJob`** (`pspbean`): una classe del sito col
  metodo `Run`, che il server fa girare da sé (`pspjobs.pas`, unità nuova). A ogni giro un oggetto nuovo
  con una sessione sua sulla base e DAO e servizi iniettati: era il rischio scritto nel piano («un oggetto
  del sito coi suoi DAO fuori da una richiesta: visto nel codice, non provato»), ed è andato al primo
  colpo, perché il registro crea già gli oggetti di una richiesta da un contesto (`ObtainBean`): al lavoro
  si dà un contesto suo (`TPspJobContext`), dove ciò che è di una richiesta è un errore che lo dice.
- **`--job-workers=N`** (1; 0 li spegne; al più 16): le fibre che li fanno girare. Lo stesso lavoro mai
  due volte insieme; un lavoro in ritardo riparte una volta, non recupera.
- **Arresto**: dal segnale non ne partono altri; quello in corso si aspetta con le richieste, negli stessi
  10 secondi (`TPspStopHook.StillBusy`, nuovo). Nel piano avevo scritto che `TimeoutStopSec` andava
  rivisto: così non serve.
- **Nota del side agent accolta**: un lavoro `every` contava un intervallo intero dall'avvio, e gli orari
  sono in memoria: uno da «ogni giorno» in un programma che riparte ogni giorno non sarebbe girato mai,
  senza che nessuno lo dicesse. Ora il primo giro è al più un minuto dopo l'avvio (`PspJobFirstDue`).
  Il rovescio: un programma riavviato spesso fa quel lavoro più spesso del suo intervallo.
- **Posta dai lavori**: `SendMail` c'è (solo testo); i controlli sul messaggio sono usciti da
  `TPageRun.SendMail` in `PspCheckMail`, comune a pagine, controller e lavori.
- **Nella bottega** (anticipato da L4, per avere una verifica dal vivo): `TLogCleanupJob`
  (`services/logcleanupjob.pas`), alle 03:40 tiene le ultime ventimila righe di `app_logs`. Era un
  «da decidere» dei registri (la tabella cresceva senza tetto).
- **Provato**: un test nuovo nel motore (282: gli orari con l'ora data dal test, anche con l'ora della
  macchina avanti e indietro rispetto a UTC; un giro col DAO; uno che cade con una transazione aperta,
  la cui riga non resta; dodici rifiuti del file del sito); due verifiche nuove nella bottega (260): il
  suo lavoro, con un file del sito che lo fa girare ogni secondo e tenere due righe, e lo stesso
  programma con `--job-workers=0`, dove le righe restano.
- Non provato dal vivo: un lavoro in corso all'arresto; più lavori insieme; un lavoro `at` aspettato
  fino alla sua ora; il cambio dell'ora legale.

## 2026-12-25 — Stato di salute e misure, tappa M4: la bottega

- **`/admin/stato`** nella bottega (`adminstatocontroller.pas`, solo amministratori, `no-store`): i
  controlli dello stato di salute, uno per riga con ciò che non va, e i numeri del programma (richieste
  per esito, tempo medio, in corso, connessioni, sessioni, basi, pagine compilate, lettere, rifiuti,
  memoria). Li legge da `PspStatus()`, che ora c'è sempre: la porta di `--status-port` resta a richiesta.
- **Un controllo scritto dal sito**: `TUploadFolderCheck` (`services/uploadfoldercheck.pas`, dichiarato
  `singleton` in `context.xml`): la cartella delle foto deve lasciarsi scrivere. `TPspHealthCheck` dà
  per questo `UploadFolder()` e `FolderWritable()`. La cartella `services/` è nuova: aggiunta al
  comando del generatore in `pasbuild-plugins.properties`.
- **Provato dal vivo** (tre verifiche nuove nella prova della bottega, 258): tolta la scrittura alla
  cartella, `/ready` dà 503 col nome `uploads` e la pagina lo mostra; rimessa, dopo i 5 secondi degli
  esiti tenuti da parte, tutto passa. Era il punto «non provato» di M1 (un controllo del sito dal vivo).
- **`deploy/prometheus.yml`**: un esempio per chi raccoglie le misure. Scritto, non eseguito.
- **Risposte registrate**: `tests/attese/bottega/scambio.txt` rifatta coi tre server delle basi accesi;
  la differenza è la voce «Stato» nel menu dell'area (60 righe) e la riga vuota che lascia a chi non
  è amministratore (10).
- **`MANUALE.md` non è cambiato**, a differenza del piano: chi scrive pagine non vede nulla di nuovo
  (stato e misure sono del programma e dei controller); la parte per chi scrive un sito è in
  `OGGETTI.md`.
- Non fatto: la pagina vista in un browser (provata sulle risposte).

## 2026-12-25 — Stato di salute e misure, tappa M3: le misure

- **`GET /metrics`** sulla porta dello stato, nel formato di testo di Prometheus (`pspmetrics.pas`, senza
  dipendenze dal motore): richieste per classe di esito, durate a fasce, richieste in corso, connessioni
  aperte, sessioni, connessioni alle basi in uso (per base) e ferme, pagine compilate, posta partita e
  no, rifiuti del limite dei tentativi, righe dei registri scartate, tempo dall'avvio, memoria.
- **I due rischi del piano**: la memoria si legge (`/proc/self/statm` con `fopen` della libreria C: le
  funzioni dei file di Blaise lo leggono vuoto); i conti sono somme atomiche (`_AtomicAddInt64` della
  libreria di Blaise, dichiarata `external`), senza lucchetti.
- **Misurato** contro il programma di prima (commit di M2 in un albero di lavoro sotto
  `~/.cache/psp/misure-m3`): `ab -k -n 40000 -c 64`, 1 e 4 thread, `index.psp` e `stile.css`, due
  serie da tre. Un thread: pagina 12 340 contro 12 380 al secondo, file 30 040 contro 30 290; quattro
  thread: pagina 38 350 contro 39 040, file 67 030 contro 66 050. Nessuna differenza fuori dal rumore.
- **Rispetto al piano**: le connessioni ferme sono un numero solo, non per base (il deposito di `basedb`
  dà il totale); in più ci sono le compilazioni e `psp_stopping`. Le risposte date dallo strato HTTP
  (400, 413, il 503 dell'arresto) si contano; le richieste alla porta dello stato no.
- **Formato**: letto col parser di riferimento (`prometheus_client` per Python, in un ambiente sotto
  `~/.cache/psp/prom`): 16 famiglie, nessun errore. Cercato il 2026-12-25: tipo del contenuto, fasce
  con `le`, `+Inf` uguale al conto (la pagina di prometheus.io non letta direttamente).
- **Verifiche**: un test nuovo nel motore (281), una verifica nella prova del server (149, quindi 206
  con l'emporio); le verifiche di memoria della prova del server passano senza ritarature.

## 2026-12-25 — Stato di salute e misure, tappa M2: l'arresto col 503

- **Che cosa succedeva prima** (letto nel codice, non misurato): dopo SIGTERM una richiesta
  arrivata su una connessione già aperta veniva servita finché altre erano in corso, e troncata se
  arrivava all'uscita.
- **Ora**: dal segnale `/ready` dice 503 e ogni risposta chiude la sua connessione; passata l'attesa
  di `--stop-delay` (0 se non si scrive) non si ascolta più, e una richiesta nuova su una connessione
  aperta riceve `503` con `Retry-After: 5` e `Connection: close`; quelle in corso finiscono.
- **Difetto trovato dalla prova**: il passaggio all'arresto era affidato alla fibra che lo conduce, e
  con una pagina lenta in corso quella si svegliava tardi: per quel tempo si accettavano ancora
  connessioni (la verifica «dopo SIGTERM non si accettano connessioni nuove» falliva). Ora
  `PspDraining` lo decide da sé, dal segnale e dall'ora, senza aspettare quella fibra.
- **Nota del side agent accolta**: nginx gratuito non interroga `/ready`. Cercato il 2026-12-25: i
  controlli attivi sono solo di NGINX Plus; con un solo server nel gruppo `max_fails` non conta; una
  richiesta non idempotente già inviata non viene riproposta (dalla 1.9.13). Nei documenti
  (`TECNICO.md`, «Chi legge `/ready`, e l'arresto»; `deploy/`): l'attesa serve solo a chi interroga
  da sé; con nginx gratuito contano due programmi e `proxy_next_upstream … http_503`.
- **`testclient`**: `TTestConnection`, una connessione tenuta aperta (22 test suoi).
- **Verifiche**: tre nuove nella prova del server (148, quindi 205 con l'emporio).

## 2026-12-25 — Stato di salute e misure, tappa M1: la porta dello stato di salute

- **`--status-port=PORTA`**: una seconda porta su 127.0.0.1 (`pspstatus.pas`) con `GET /live` (200
  finché il programma risponde) e `GET /ready` (200 o 503, in JSON controllo per controllo). Scelta
  dell'utente: una porta a parte e non un indirizzo riservato su quella del sito, perché dietro nginx
  ogni richiesta arriva da 127.0.0.1 e basterebbe una riga del proxy dimenticata per esporla.
- **I controlli**: il server (arresto in corso), ogni base di `--db` (`PspDbProbe`: una connessione e
  un'istruzione che legge; su SQLite il catalogo, perché `select 1` non tocca il file), le sessioni
  in Redis (`PING`), e quelli del sito: classi da `TPspHealthCheck`, dichiarate `singleton` nel
  file del sito (il generatore le tratta come servizi, come `TPspAuth`). Esiti tenuti 5 secondi.
- **Il secondo ascoltatore**: `TPspHttpListener.Auxiliary`. Era il rischio del piano (`psphttp` ne
  apriva uno solo): regge senza altro che una bandiera, perché ogni ascoltatore ha già la sua coda e
  le sue fibre; quello ausiliario non conduce l'arresto e risponde finché il programma esce.
- **Il controllo «avvio finito» del piano non c'è**: migrazioni e codice d'avvio vengono prima
  dell'ascolto, quindi quando la porta risponde l'avvio è finito.
- **Verifiche**: un test nuovo nel motore (280), tre verifiche nella prova del server (145, quindi
  202 con l'emporio). A mano: Valkey fermato sotto un server acceso, `/ready` passa a 503 con
  «Redis: connessione non riuscita» entro i 5 secondi, `/live` resta 200.
- **Nota del side agent accolta per M2**: nginx gratuito non interroga da sé `/ready`; i documenti
  diranno chi può leggerlo e quando l'attesa prima dell'arresto serve (da verificare con una ricerca).
