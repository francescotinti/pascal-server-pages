# I DAO

[English](../en/objects/dao.md) · **Italiano**

Fa parte di [`OGGETTI.md`](../OGGETTI.md).

## DAO: `TPspDao` (unità `pspdao`)

    TProdottoDao = class(TPspDao) … end;        Dao := TProdottoDao.Create(Db());

| Nel DAO | Che cosa fa |
|---|---|
| `MapRow(Oggetto)` | la riga corrente nelle proprietà published che hanno il nome delle colonne (`peso_g` → `PesoG`); colonne senza proprietà e valori NULL si saltano. Una proprietà `TDate`, `TTime`, `TDateTime` o `TInstant` prende la colonna con `FieldDate`, `FieldTime`, `FieldDateTime`, `FieldInstant` (una colonna di data o un testo ISO; un testo che non è una data è un errore). Per i nomi diversi basta un `as` nella query. La classe dell'oggetto dev'essere fra quelle date al generatore |
| `InTransaction(Base, @Metodo)` | apre la transazione, esegue il metodo (senza parametri: ciò che gli serve sta nei campi del DAO), conferma; a un'eccezione annulla e la rilancia. Chiamata dentro un'altra (dello stesso DAO, di un altro, o dopo un `DB.BeginTransaction` della pagina) **si unisce a quella aperta**, come `REQUIRED` di Spring: conferma e annullamento sono di chi sta fuori. Se il lavoro interno fallisce, la transazione non si conferma più nemmeno se chi sta fuori ferma l'eccezione: esce `EPspDataError` e non resta nulla |
| `[Transactional]` davanti a un metodo `virtual` | il metodo intero gira in una transazione, con le stesse regole: vedi sotto |
| `Guarded(@Metodo)` | esegue senza transazione, con la stessa traduzione degli errori |
| `EPspDataError`, `EPspDuplicateKey` | gli errori della base escono da `InTransaction` e `Guarded` con questa forma, qualunque sia il motore; il secondo per un'unicità violata |

## Transazioni dichiarate: `[Transactional]`

Davanti a un metodo `virtual` di un DAO o di un servizio, `[Transactional]` dice che il metodo gira dentro
una transazione: è il `@Transactional` di Spring. Il metodo si scrive coi suoi parametri, senza copiarli
nei campi come vuole `InTransaction`:

    TOrdineDao = class(TPspDao)
    public
      [Transactional]
      function Crea(Ordine: TOrdine; Righe: TList<TRigaOrdine>): Int; virtual;
    end;

    TCassa = class(TPspService)          { un servizio che usa più DAO: una transazione sola }
    public
      [Transactional]
      procedure Incassa(IdOrdine: Int); virtual;
    published
      property Ordini: TOrdineDao …;  property Giacenze: TGiacenzaDao …;
    end;

Le regole sono quelle di `InTransaction`: apre, esegue, conferma; a un'eccezione annulla e la rilancia
(un errore della base diventa `EPspDataError` o `EPspDuplicateKey`, uno del sito passa com'è); chiamato
dentro una transazione già aperta **si unisce a quella**, e se fallisce quella non si conferma più. Il DAO
generico scrive ciò che manca prima della conferma, come alla fine di `InTransaction`. La base è quella
del DAO (per `TPspEntityDao` quella della sua classe; un altro DAO può dirla ridefinendo
`TransactionDatabase`), e per un servizio l'unica base del sito: con più basi, o nessuna, il metodo
fallisce dicendolo.

Fra parentesi, separate da una virgola, le opzioni:

| Opzione | Che cosa fa |
|---|---|
| `[Transactional('read-only')]` | la transazione è **di sola lettura**: una scrittura è rifiutata (`EPspDataError`: «la transazione aperta su … è di sola lettura») prima di arrivare alla base, e la rifiuta anche la base (`READ ONLY` su PostgreSQL, MySQL e MariaDB; `PRAGMA query_only` su SQLite). Il DAO generico lì dentro non scrive: né prima di una ricerca né alla conferma, e ciò che è cambiato negli oggetti seguiti resta da scrivere (in Hibernate: `FlushMode.MANUAL`) |
| `[Transactional('requires-new')]` | una transazione **sua**, che non si unisce a quella in corso (`REQUIRES_NEW` di Spring): quella che c'è resta da parte, il metodo lavora su un'altra connessione alla stessa base, conferma o annulla da solo, poi quella di prima riprende. Se il metodo fallisce quella di fuori non è segnata: decide chi riceve l'eccezione. Senza una transazione intorno è una transazione come le altre. Serve a ciò che deve restare anche se il resto si annulla (una riga di registro, un tentativo contato) |
| `[Transactional('db=archivio')]` | la base, per nome: serve a un servizio di un sito con più basi, o a un DAO che lavora su una base diversa dalla sua |

Chiamato dentro una transazione già aperta, un metodo di sola lettura si unisce a quella com'è (se scrive,
continua a scrivere: come in Spring); un metodo che scrive chiamato dentro una di sola lettura trova le
scritture rifiutate. Un'opzione sconosciuta è un errore alla build; una base che non c'è lo è alla
prima chiamata.

Con `requires-new` le due transazioni sono **due clienti della base**, e si aspettano a vicenda come
due richieste diverse:

- su **SQLite** chi ha scritto tiene il file fino alla fine della sua transazione: se quella di fuori
  ha già scritto, quella nuova non può scrivere (aspetta due secondi, poi è rifiutata). Funziona se
  quella di fuori non ha ancora toccato la base, o se quella nuova legge soltanto. Una base SQLite in
  memoria ha una connessione sola: lì `requires-new` dentro una transazione è un errore;
- su PostgreSQL, MySQL e MariaDB scrivono tutte e due, purché non le stesse righe (chi arriva dopo
  aspetta chi le tiene: quanto, non è stato misurato);
- il DAO generico dentro la transazione nuova ha **oggetti suoi**: quelli seguiti fuori non li vede e
  non li scrive, e quelli letti dentro non sono seguiti fuori (in Hibernate: una sessione nuova).

**Come funziona, e che cosa ne segue.** Blaise non ha proxy: il generatore scrive una sottoclasse
(`TOrdineDao_Transactional`) che ridefinisce ogni metodo con l'attributo e lo chiama dentro la
transazione, ed è lei che il file del sito crea per `<bean class="TOrdineDao">`. Quindi:

- **vale solo per l'oggetto che crea il file del sito** (consegnato in una proprietà `published`). Creato a mano (`TOrdineDao.Create(Db())`) l'oggetto è la classe com'è scritta e
  il metodo girerebbe senza transazione: per questo **il generatore rifiuta** un sito che crea a mano una
  classe con metodi `[Transactional]` (o una sua derivata), in una qualunque delle unità che legge. Ciò
  che il generatore non legge (il programma, i test del sito) non è controllato: lì la regola è scritta
  soltanto qui;
- a differenza di Spring, **una chiamata dall'interno dello stesso oggetto passa dalla transazione** (il
  metodo è `virtual`: non c'è un proxy da scavalcare);
- chi deriva dalla classe eredita l'attributo, anche ridefinendo il metodo senza ripeterlo;
- il nome della classe dell'oggetto (`ClassName`) è quello della sottoclasse; `PspSiteClassName(Oggetto)`
  dà quello scritto nel sito (registri, messaggi e ricerche del motore usano questo).

Sono errori alla build, con file, classe e metodo: un metodo non `virtual`, `private`, `overload`, con
un parametro che ha un valore predefinito; l'attributo su una classe che non è un DAO né un servizio
(un controller, un oggetto per le pagine) o davanti a qualcosa che non è un metodo; un'opzione che non è
fra quelle della tabella. I parametri possono essere di qualunque tipo e anche `var` e `out`:
l'intestazione è ricopiata com'è, e l'unità generata usa le stesse unità di quella della classe.
`InTransaction` resta, per chi vuole la transazione su un pezzo solo di un metodo.

## Il DAO generico: `TPspEntityDao` (unità `psporm`, `pspmapping`)

Per le operazioni di sempre su una tabella l'SQL non si scrive: una classe dice in quale tabella sta, e il suo
DAO eredita trova, elenca, salva, aggiorna, togli. È il DAO di base che in Spring si costruisce sopra
Hibernate (un DAO per entità); qui la mappatura la fa il motore.

    TCategoria = class(TPspBean)
    public
      procedure Mapping(Into: TPspMapping); override;
    published
      property Id: Int …; property Nome: string …; property PrezzoCent: Int …;
    end;

    procedure TCategoria.Mapping(Into: TPspMapping);
    begin
      Into.Table('categorie');
      Into.Database('bottega');          // il nome della base, uno di quelli di --db
    end;

    TCategoriaDao = class(TPspEntityDao)
    protected
      function NewEntity: TPspBean; override;      // Result := TCategoria.Create();
    end;

La regola dei nomi è quella di `MapRow` al contrario: ogni proprietà scrivibile (published, o `public`: più sotto) è una colonna,
`PrezzoCent` è `prezzo_cent`; la chiave è `Id`. Una proprietà di sola lettura è calcolata e non ha colonna.

| Nel metodo `Mapping` | Nel file del sito | Che cosa dice |
|---|---|---|
| `Table('categorie')` | `<entity class="TCategoria" table="categorie">` | la tabella; senza, la classe non è un'entità |
| `Database('bottega')` | `db="bottega"` | la base di dati |
| `Key('Codice')` | `key="Codice"` | la proprietà che fa da chiave, un intero o un testo (sotto, «Una chiave di testo»); senza, `Id` |
| `Column('Nome', 'titolo')` | `<column property="Nome" name="titolo"/>` | una colonna che non ha il nome della regola |
| `EmptyIsNull('Sconto')` | `<column property="Sconto" empty-null="true"/>` | zero, testo vuoto e falso si scrivono NULL |
| `Skip('Nota')` | `<skip property="Nota"/>` | una proprietà che nella tabella non c'è |

Le due dichiarazioni si sommano come le regole dei moduli: prima la classe, poi il file del sito, che dove
dice altro vince (si cambia una tabella senza ricompilare).

| Nel DAO | Che cosa fa |
|---|---|
| `Get(Chiave, Oggetto)` | riempie l'oggetto con la riga; falso, e l'oggetto resta com'è, se non c'è |
| `Load(Chiave, Oggetto)` | come `Get`, ma la riga deve esserci: altrimenti `EPspNotFound` |
| `Exists(Chiave)`, `Count()` | se c'è; quante sono |
| `FindAll(Lista)` | tutte, in ordine di chiave, aggiunte a una `TList<TPspBean>` |
| `Save(Oggetto)` | una riga nuova; con la chiave a zero la sceglie la base e l'oggetto la riceve; restituisce la chiave |
| `Update(Oggetto)` | scrive tutte le colonne della riga con quella chiave; falso se la riga non c'è |
| `SaveOrUpdate(Oggetto)` | `Save` se la chiave è zero o la riga manca, altrimenti `Update` |
| `Delete(Chiave)` | falso se la riga non c'era |

**Una chiave di testo.** La chiave può essere una proprietà `string`: un codice che dà il programma
(la sigla di un paese), mai la base; in Hibernate è un identificatore assegnato. Si dichiara come
ogni chiave (`Key('Codice')`, `<id name="Codice"/>`), e i metodi che prendono una chiave hanno il
gemello col nome `…ByText`:

    Paese := TPaese(Paesi.FindByText('IT'));      // seguito dalla sessione; nil se non c'è
    Paesi.GetByText('FR', Altro);                 // staccato, come Get

| Con un intero | Con un testo |
|---|---|
| `Get`, `Load`, `Exists`, `Delete` | `GetByText`, `LoadByText`, `ExistsByText`, `DeleteByText` |
| `Find`, `Require` | `FindByText`, `RequireByText` |
| `Get('TClasse', 3)`, `Require` della sessione | `GetByText('TClasse', 'IT')`, `RequireByText` |

Ogni tipo di chiave rifiuta i metodi dell'altro, col nome di quello giusto. `Save` e `Persist`
rifiutano una chiave vuota e restituiscono 0 (non c'è un numero da dare). Tutto il resto è uguale:
ricerche per esempio, oggetti seguiti, `Flush`, legami nei due versi (la colonna del legame è un
testo, e dev'essere dello stesso tipo della chiave a cui punta), linguaggio di query, schema
(`text primary key`; su MySQL `varchar(190)`). Da sapere: `SaveOrUpdate` prova sempre prima
l'aggiornamento (dalla chiave non si capisce se la riga è nuova); con la cascata un oggetto legato
con chiave di testo costa una lettura (ha la chiave prima di avere la riga); MySQL e MariaDB
confrontano i testi senza badare alle maiuscole, la sessione sì: `'IT'` e `'it'` sono una riga lì e
due oggetti qui.

Da sapere:

- **NULL.** Una proprietà di Pascal non è mai «nulla»: una colonna NULL si legge zero o testo vuoto, e
  `Update` la riscriverebbe così. Dove il NULL conta (un prezzo d'offerta che non c'è) si dichiara
  `EmptyIsNull`. Le date non ne hanno bisogno: una data mai assegnata parte sempre come NULL.
- **Nessuna magia nei metodi di questa tabella.** Due `Get` danno due oggetti staccati; ciò che cambia in
  un oggetto arriva alla base solo con `Update`; nulla si carica da solo. Chi vuole lo stesso oggetto
  per la stessa riga usa la sessione («La sessione», più sotto). Gli errori sono quelli di `TPspDao` (`EPspDuplicateKey` per un valore
  unico già preso), e `InTransaction` vale come per ogni DAO.
- **I nomi non sono valori.** Tabella e colonne entrano nel testo dell'SQL, quindi sono accettati solo
  nomi semplici (lettere, cifre, trattini bassi); i valori sono sempre parametri.
- **All'avvio** il server prova ogni classe con una tabella contro la base vera, dopo le migrazioni
  (in Hibernate: `hbm2ddl.auto=validate`): una tabella, una colonna o la tabella di mezzo di un molti a
  molti che manca ferma l'avvio, invece di un errore al primo visitatore. Le mancanze sono dette tutte
  insieme, una per riga: «TProdotto: nella tabella prodotti della base «bottega» manca la colonna
  giacenza». Guarda i nomi, non i tipi; ciò che la base ha in più non lo riguarda. (`--no-migrate` e
  `--migrate-status` saltano il controllo.)
- Un DAO generico può avere anche metodi suoi con l'SQL scritto a mano: resta un `TPspDao`.
- Non ci sono ancora chiavi composte ed ereditarietà (`doc/ROADMAP.md`).

### La sessione: la stessa riga è lo stesso oggetto

Accanto ai metodi di sempre, che danno oggetti staccati, il DAO ne ha altri che danno oggetti **seguiti
dalla sessione delle entità**: è la `Session` di Hibernate. Dentro una richiesta la stessa riga è lo
stesso oggetto, da qualunque DAO la si chieda.

    Utente := TUtente(Utenti.Require(Id));
    Stesso := TUtente(Utenti.Find(Id));          // Stesso = Utente: non si rilegge la riga

| Hibernate | Nel DAO | Che cosa fa |
|---|---|---|
| `session.get` | `Find(Chiave)` | l'oggetto seguito di quella riga; `nil` se la riga non c'è |
| `session.load` | `Require(Chiave)` | come `Find`, ma la riga deve esserci: `EPspNotFound` |
| `criteria.list()` | `Query(Esempio, Lista)`, `QuerySome(Esempio, DaSaltare, Quante, Lista)`, `QueryFirst(Esempio)` | come `FindFiltered`, `FindSome`, `FindFirst`, ma con oggetti seguiti; `QueryFirst` dà `nil` se non ce n'è |
| `session.refresh` | `Refresh(Oggetto)` | rilegge dalla base un oggetto seguito; falso se la riga non c'è più (e l'oggetto non è più seguito) |
| `session.evict` | `Evict(Oggetto)` | la sessione non lo segue più |
| `session.contains` | `Contains(Oggetto)` | se è l'oggetto che la sessione segue per la sua riga |
| `session.clear` | `Clear()` | la sessione dimentica tutto, di ogni classe |
| `session.flush` | `Flush()` | scrive ciò che è cambiato negli oggetti seguiti, di ogni classe: una `update` per oggetto, con le sole colonne cambiate; dice quante righe ha scritto o tolto |
| `session.persist` | `Persist(Oggetto)` | una riga nuova, subito (come `Save`: l'oggetto riceve la chiave); da lì l'oggetto è seguito |
| `session.remove` | `Remove(Oggetto)` | un oggetto seguito da togliere: la riga va via al prossimo `Flush`; da subito `Find` non lo dà più |

Da sapere:

- **Quanto vive.** La sessione sta attaccata alla sessione dei dati della richiesta (o del giro di un
  lavoro in sottofondo): nasce al primo uso, la condividono tutti i DAO di quella richiesta, e finisce
  con lei. Non passa mai a un'altra richiesta: un servizio `singleton` non tiene oggetti seguiti.
- **Una ricerca non rilegge ciò che la sessione segue già**: una riga già seguita torna col suo oggetto
  com'è adesso, anche se nella base è cambiata. Per rileggerla: `Refresh`.
- **`Find` può dare `nil`**, e in Blaise usare un `nil` fa cadere il programma: si controlla, oppure si
  chiama `Require`.
- **I legati.** `LoadReference` e `LoadChildren` su un oggetto seguito gli danno gli oggetti che la
  sessione segue: dieci prodotti della stessa categoria ricevono lo stesso oggetto `TCategoria`, lo
  stesso che darebbe `Categorie.Find`. Su oggetti staccati resta una copia per ciascuno.
- **L'SQL scritto a mano non passa dalla sessione**: dopo un'istruzione scritta che cambia una riga
  seguita, `Refresh` o `Evict`. Un `update` o un `delete` del linguaggio di query invece fa dimenticare da
  solo gli oggetti di quella tabella (`dao-mappatura-e-query.md`).
- I due modi convivono: `Get`, `Load`, `FindFiltered`, `Save`, `Update` non toccano la sessione.

**Scrivere ciò che cambia.** Di ogni oggetto seguito la sessione ricorda com'era quando l'ha letto. Si
cambia l'oggetto, e la scrittura la fa la sessione:

    Utente := TUtente(Utenti.Require(Id));
    Utente.Ruolo := 'gestore';
    Utenti.Flush();                 // update utenti set ruolo = :… where id = :…

- **Quando si scrive.** Solo in due momenti: quando si chiama `Flush()`, e alla fine di
  `InTransaction`, subito prima della conferma (se il lavoro solleva un'eccezione non si scrive nulla).
  **Mai da soli a fine richiesta**: un controller che copia un modulo in un oggetto seguito e poi lo
  rifiuta non ha scritto niente. Chi dimentica `Flush` perde il cambio: con `--dev` il server lo dice
  nei registri (logger `psp.orm`: «la richiesta finisce con cambi non scritti…», con classe, chiave e
  proprietà).
- **Solo le colonne cambiate.** Se cambia il ruolo si scrive il ruolo: una colonna che un altro ha
  cambiato nel frattempo resta com'è. Un valore rimesso com'era non è un cambio. Nulla di cambiato,
  nessuna istruzione.
- **Dentro `InTransaction` una ricerca scrive prima ciò che manca** (`Query`, `QuerySome`,
  `QueryFirst`): così trova ciò che è appena cambiato, come in Hibernate. Fuori da una transazione no:
  lì si scrive solo con `Flush`.
- **Se la transazione si annulla** la sessione dimentica tutti i suoi oggetti: ciò che dicono non è più
  ciò che la base ha. Si rileggono.
- **Fuori da una transazione** `Flush` scrive un oggetto alla volta: se il terzo fallisce i primi due
  sono scritti. Per tutto o niente: `InTransaction`.
- **L'ordine**: prima le righe cambiate, nell'ordine in cui gli oggetti sono stati seguiti, poi le righe
  da togliere, dall'ultima seguita alla prima. `Persist` scrive subito.
- **Una riga sparita** mentre l'oggetto cambiava: `Flush` solleva `EPspNotFound`. La chiave di un
  oggetto seguito non si cambia (`EPspMapping`).
- **Due richieste sulla stessa riga**: vince l'ultima che scrive, colonna per colonna, a meno che la
  classe dichiari una versione (qui sotto).

**La versione: il blocco ottimistico.** Una classe può dichiarare una proprietà intera che conta le
scritture della riga: è il `@Version` di Hibernate.

    Into.Version('Versione');            { nel metodo Mapping; nel file del sito: <version name="Versione"/> }

Ogni scrittura della riga (`Update`, `Flush`, `Remove`) chiede alla base che la riga abbia ancora la
versione letta (`… where id = :k and versione = :letta`) e la porta alla successiva. Se nel frattempo
un altro ha scritto, nessuna riga cambia e la scrittura solleva `EPspStale`: nulla è stato scritto.

- **Un oggetto staccato** (`Get`, `Load`, poi `Update`) porta la sua versione: vale quella che sta
  nell'oggetto. È il modo del modulo web: la versione letta va in un campo nascosto, torna con
  l'invio, la si rimette nell'oggetto prima di `Update`; chi salva una scheda aperta prima
  dell'ultima modifica è rifiutato. Nella bottega: la scheda di una categoria
  (`TCategoriaDao.Aggiorna`, `admincategoriecontroller`).
- **Un oggetto seguito** (`Find`, `Require`, `Query`, poi `Flush`) ha la versione che la sessione ha
  letto: un numero scritto a mano nella proprietà è ignorato e sovrascritto alla prossima scrittura,
  come in Hibernate.
- `Remove` chiede la versione; una riga già sparita non è un errore. `Delete(chiave)`, che non ha un
  oggetto, non la chiede.
- Una riga che non c'è resta `False` per `Update` ed `EPspNotFound` per `Flush`: `EPspStale` vuol dire
  che c'è, con un'altra versione.
- Una riga nuova nasce con la versione che l'oggetto ha (zero); la colonna è intera, mai NULL.

**Molti a molti.** Una lista di oggetti di un'altra classe, quando chi va con chi sta nelle righe di una
tabella di mezzo che non ha una classe: è il `many-to-many` di Hibernate.

    Into.ManyToMany('Etichette', 'prodotti_etichette', 'prodotto_id', 'etichetta_id', 'Nome');

    <many-to-many property="Etichette" through="prodotti_etichette" own="prodotto_id" other="etichetta_id" order="Nome"/>

`through` è la tabella di mezzo, `own` la sua colonna con la chiave di questa classe, `other` quella con
la chiave dell'altra, `order` (se serve) la proprietà dell'altra classe che ordina la lista.

- **Leggere**: `LoadChildren(Oggetto, 'Etichette')`, o `LoadChildrenOf` per una lista di oggetti in una
  lettura sola. Con oggetti seguiti la stessa etichetta è lo stesso oggetto in tutte le liste.
- **Scrivere**: per un oggetto seguito la cui lista la sessione conosce (caricata con `LoadChildren`, o
  di un oggetto appena creato con `Persist`), `Flush` e la fine di `InTransaction` aggiungono una riga
  alla tabella di mezzo per ogni elemento entrato nella lista e ne tolgono una per ogni elemento
  uscito. Una lista mai caricata non si tocca.
- **Gli elementi non si scrivono mai** (qui non c'è cascata, e dichiararla è un errore): un elemento
  che non ha ancora una riga va salvato prima (`Persist`), altrimenti `Flush` lo rifiuta.
- Togliere l'oggetto (`Remove`) toglie le sue righe di mezzo, non gli elementi; togliere un elemento
  non toglie le righe che lo nominano.
- Criteri, ordine e `Fetch` non attraversano una lista. Attraversano uno o più oggetti legati (`'Categoria.Nome'`) con
  una `inner join`, come il linguaggio di query: chi non ha il legato sparisce, a meno che l'esempio dica
  `LeftJoin('Categoria')`. `Fetch` da solo non toglie righe ([dao-mappatura-e-query.md](dao-mappatura-e-query.md), «I legami e le `join`»).

Nella bottega: le etichette di un prodotto (`TSchedaTecnica.Etichette`, `TSchedaTecnicaDao.ScriviEtichette`:
il DAO cambia la lista e nient'altro).

**Caricare un legame quando serve: `Need`.** Hibernate carica un legame pigro nel momento in cui il
programma lo tocca, con un oggetto finto al posto di quello vero (il proxy). Blaise non ha proxy:
il programma lo dice.

    Prodotti.Query(nil, Elenco);                  { oggetti seguiti, nessun legame caricato }
    for Indice := 0 to Elenco.Count - 1 do
    begin
      Prodotti.Need(Elenco[Indice], 'Categoria'); { una lettura al primo giro, nessuna dopo }
      …
    end;

- Il legame si carica solo se non c'è già: `Need` dà per quanti oggetti ha caricato, 0 se non
  c'era nulla da fare.
- Gli oggetti arrivati dalla stessa ricerca (`Query`, `QuerySome`) si caricano insieme, con una
  lettura sola: chiesto dentro un ciclo non costa una lettura per oggetto (il `@BatchSize` di
  Hibernate, senza il numero).
- La sessione ricorda che cosa `Need` ha caricato: un legame trovato vuoto non si rilegge nella
  stessa richiesta. Una lista caricata con `LoadChildren`, o riempita dal programma, vale come presente.
- Vale per un oggetto legato, una lista di figli e una lista molti a molti; solo per oggetti
  seguiti (per gli altri restano `LoadReference` e `LoadChildren`).

Nella bottega: `TSchedaTecnicaDao` carica così le caratteristiche e le etichette di un prodotto.

**La cascata: scrivere anche i legati.** Un legame dichiarato con `cascade` dice che ciò che la sessione
scrive di un oggetto lo scrive anche dei suoi legati. È il `cascade` di Hibernate.

| Nella classe (`Mapping`) | Nel file del sito | Che cosa fa |
|---|---|---|
| `Into.Cascade('Righe', 'save')` | `<children … cascade="save"/>` | gli elementi della lista ricevono la chiave dell'oggetto; quelli nuovi nascono, quelli cambiati si scrivono |
| `Into.Cascade('Righe', 'all')` | `<children … cascade="all"/>` | in più: tolto l'oggetto (`Remove`) vanno via le righe della lista, tutte, anche mai caricate |
| `Into.DeleteOrphans('Righe')` | `<children … cascade="…" orphans="delete"/>` | un elemento tolto dalla lista è una riga da togliere |
| `Into.Cascade('Categoria', 'save')` | `<reference … cascade="save"/>` | l'oggetto legato che non ha ancora una riga nasce, e la sua chiave va nel legame (`CategoriaId`) |

    Ordine := TOrdine.Create();
    Ordine.Righe := TList<TRiga>.Create();
    Ordine.Righe.Add(Riga);                 // Riga.OrdineId lo mette la sessione
    Ordini.Persist(Ordine);                 // nasce l'ordine, e nascono le righe

    Ordine := TOrdine(Ordini.Require(Id));
    Ordini.LoadChildren(Ordine, 'Righe');
    Ordine.Righe.Delete(0);                 // con orphans="delete": la riga va via
    Ordine.Righe[0].Quanti := 3;
    Ordini.Flush();

- **Una lista va caricata prima di cambiarla** (`LoadChildren`): la sessione scrive una lista solo se sa
  che cosa c'è nella base, cioè se l'ha caricata lei o se l'oggetto è nato con `Persist`. Una lista
  vuota perché mai caricata non è una lista svuotata: non va via nulla.
- **Un oggetto staccato messo in una lista** (letto con `Get`, o arrivato da un modulo con la sua
  chiave) si riscrive intero e da lì è seguito. Con la chiave a zero è una riga nuova.
- **`Reference`**: l'oggetto legato dà la sua chiave al legame a ogni `Flush` (cambiare
  `Prodotto.Categoria` cambia `CategoriaId`); se è `nil` il legame resta com'è. Per un `Reference`
  la cascata è solo `save`: togliere una riga non toglie quella a cui punta.
- Senza `cascade` nulla cambia: i legati si scrivono ognuno col suo DAO.

**Legami che le pagine non vedono.** Un oggetto o una lista di oggetti del sito nella sezione `public`
(invece che `published`) si dichiara come legame allo stesso modo: lo vede chi conserva l'oggetto, non
le pagine, `PspJsonOf`, i moduli, il JSON delle richieste. Vale fra oggetti semplici (non per le
proprietà con cui il file del sito inietta DAO e servizi).
