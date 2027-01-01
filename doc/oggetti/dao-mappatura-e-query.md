# Il DAO generico: mappatura, ricerche, query, schema

[English](../en/objects/dao-mapping-and-queries.md) · **Italiano**

Fa parte di [`OGGETTI.md`](../OGGETTI.md).

## Conservare senza mostrare: le proprietà `public`

Una proprietà `published` è una colonna **e** si vede nelle pagine, nel JSON, nei moduli. Una proprietà
della sezione `public` con `read` e `write` è una colonna e basta: la legge e la scrive solo chi conserva
l'oggetto (il DAO generico, `MapRow`). È il posto dell'impronta di una parola d'ordine, di un numero di
versione, di una data di servizio. In Hibernate è un campo privato persistente con `@JsonIgnore`; qui la
divisione la fa la sezione in cui la proprietà è dichiarata.

    TConto = class(TPspBean)
    public
      procedure Mapping(Into: TPspMapping); override;
      property Impronta: string read FImpronta write FImpronta;   // conservata, mai mostrata
    published
      property Id: Int read FId write FId;                        // conservata e mostrata
      property Titolare: string read FTitolare write FTitolare;
    end;

Per la tabella le due specie sono uguali: stessa regola dei nomi, stesse dichiarazioni, e valgono
nell'esempio, nei criteri (`WhereText('Impronta', …)`) e nell'ordine. Non le vedono le pagine,
`PspJsonOf`, `TPspForm.CopyTo`, il corpo JSON di una richiesta, gli argomenti delle azioni. Tipi: quelli
delle colonne (interi, `Boolean`, `string`, `Float64`, le date); una proprietà `public` di sola lettura,
con indice, o di un altro tipo non è conservata e non dà errore. Serve una `property`: un campo
`private` da solo non si conserva (Blaise non ha riflessione: l'accesso lo scrive il generatore, che
legge le dichiarazioni).

**Solo ciò che è elencato.** Di suo ogni proprietà scrivibile è una colonna (la regola di JPA). Con
`Into.OnlyListed()`, o `auto="false"` nel file del sito, vale la regola dei file `hbm.xml` di
Hibernate: sono colonne solo la chiave e le proprietà elencate, e una proprietà aggiunta domani alla
classe non diventa una colonna da sola. Nel file del sito l'elenco si scrive coi nomi di Hibernate:

    <entity class="TConto" table="conti" db="bottega" auto="false">
      <id name="Id" column="id"/>
      <property name="Titolare"/>
      <property name="Impronta" column="hash"/>
      <property name="Scadenza" empty-null="true"/>
    </entity>

| Nel metodo `Mapping` | Nel file del sito | Che cosa dice |
|---|---|---|
| `OnlyListed()` | `auto="false"` | sono colonne solo la chiave e le proprietà elencate |
| `Key('Id')` e `Column('Id', 'id')` | `<id name="Id" [column="id"]/>` | la chiave e la sua colonna |
| `Version('Versione')` | `<version name="Versione" [column="versione"]/>` | la proprietà che conta le scritture della riga (il blocco ottimistico) |
| `ReadOnly()` | `mutable="false"` su `<entity>` | la classe si legge soltanto: `Save`, `Update`, `Delete`, `Persist`, `Remove` sono rifiutati (`EPspMapping`) e la sessione non scrive ciò che cambia in un suo oggetto. Per una classe che mostra una parte di una tabella (nella bottega `TProdottoInVendita`, i prodotti come li vede il negozio) o una vista |
| `BooleanAs('Attivo', 'S', 'N')` | `<property name="Attivo" true="S" false="N"/>` | un Boolean conservato come due testi: scritto, letto, cercato (`WhereBoolean`, l'oggetto d'esempio) e contato come Boolean; un testo che non è nessuno dei due si legge falso |
| `Column('Titolare')`, `Column('Impronta', 'hash')` | `<property name="Impronta" [column="hash"] [empty-null="true"]/>` | elenca una proprietà; senza `column` la colonna ha il nome della regola |

`<property>` e `<column>` dicono la stessa cosa (cambia chi si chiama `name`): il primo è per chi viene
da Hibernate, ed è il solo che ha anche `true`/`false`, `enum` e ciò che serve allo schema (`length`,
`not-null`, `unique`: più sotto, «Lunghezze e vincoli»).

## Enumerazioni e convertitori

Una proprietà può essere di un **tipo enumerato** dichiarato in un'unità del sito (`TNome = (uno, due)`
oppure, coi nomi da mostrare, `TNome = enum uno = ('Uno'), due = ('Due') end`). Per le pagine, il
JSON, i moduli e le tabelle è il **nome** del suo valore, un testo: si legge così e si assegna così
(senza badare alle maiuscole; un nome che non c'è è un errore che dice classe e proprietà). Lo stesso
vale per il risultato e i parametri dei metodi, non per gli argomenti delle azioni.

    TStatoOrdine = enum
      soPagato = ('pagato'),
      soSpedito = ('spedito')
    end;
    …
    property Stato: TStatoOrdine read FStato write FStato;      // nella vista: <%= Ordine.Stato %> → pagato

Nella tabella il DAO generico conserva il nome, in una colonna di testo; il numero del valore, in una
colonna intera, se lo si chiede:

| Nel metodo `Mapping` | Nel file del sito | Che cosa dice |
|---|---|---|
| (niente), `EnumByName('Stato')` | `<property name="Stato" enum="name"/>` | il nome del valore (`@Enumerated(STRING)` di JPA) |
| `EnumByNumber('Urgenza')` | `<property name="Urgenza" enum="number"/>` | il suo numero (`ORDINAL`): cambiare l'ordine dei valori cambia il senso delle righe |
| `Convert('PesoG', TGrammiInChili.Create())` | — | un convertitore fra la proprietà e una colonna di un altro tipo (`AttributeConverter`): una classe che deriva da `TOrmConverter` (unità `pasbernate.meta` della libreria) |

Da sapere:

- **Condizioni e query si scrivono coi valori della colonna**: `WhereText('Stato', pcEqual, 'spedito')`,
  `o.Stato = 'spedito'`, `WhereInteger('Urgenza', pcEqual, 2)`. Lo schema (`PspSchemaScript`) ha il tipo
  della colonna.
- **Per nome, il nome mostrato è anche il valore conservato** (in JPA con `STRING` nella base va il
  nome della costante e l'etichetta è libera; qui sono la stessa cosa). Riscrivere il testo di un valore,
  o togliere un valore, lascia nella tabella righe che non corrispondono più a nulla, e una sola ferma
  la lettura di tutto l'elenco: si fa solo insieme a una migrazione che aggiorna le righe. Prima di
  rendere enumerata una colonna che c'è già: `select distinct` su quella colonna.
- Una colonna NULL si legge come il primo valore; in una ricerca per esempio il primo valore non conta
  (come lo zero); un testo della tabella che non è un nome del tipo ferma la lettura con un errore.
- I nomi li chiede l'unità scritta dal generatore (`TNome.NameOf`, `TryFromName`); un'unità del sito
  li può chiedere allo stesso modo.

## Proprietà calcolate: `Formula`

Una proprietà che la base calcola a ogni lettura, senza una colonna sua: la `@Formula` di Hibernate
(`<formula>` nei file hbm). Serve a ciò che oggi obbliga a scrivere l'SQL a mano: un prezzo che dipende
dal giorno, un totale, uno sconto.

    Into.Formula('PrezzoAttuale', 'case when :oggi between {alias}.offerta_dal and {alias}.offerta_al '
      + 'then {alias}.prezzo_offerta else {alias}.prezzo end');

    <entity class="TProdotto" …>
      <formula property="PrezzoAttuale">case when :oggi between {alias}.offerta_dal and {alias}.offerta_al
        then {alias}.prezzo_offerta else {alias}.prezzo end</formula>
    </entity>

    Prodotti.FormulaDate('oggi', Oggi());        { una volta, per tutta la richiesta }
    Prodotti.CreateQuery('from TProdotto p where p.PrezzoAttuale < 1000 order by p.PrezzoAttuale').List(Trovati);

- **Si legge con ogni riga**, comunque ci si arrivi (`Load`, `Find`, una ricerca, una query, un oggetto
  o una lista legati), e si usa dove si usa una proprietà: criteri, ordinamenti, `SumOf`, linguaggio di query.
- **Non si scrive mai**: un valore messo nell'oggetto è ignorato da `Save`, `Update` e dalla sessione;
  per lo schema (`--schema`, il confronto all'avvio) non è una colonna.
- **Il testo è SQL**, per la base del sito. Le colonne della tabella della classe si scrivono
  `{alias}.colonna`: l'ORM ci mette davanti il nome giusto, anche quando la classe è raggiunta con una
  `join`. Un apice nel testo è rifiutato dal motore come in ogni istruzione: un testo fisso va in un parametro.
- **I parametri** (`:oggi`) prendono il valore dato con `FormulaInteger`, `FormulaText`, `FormulaDate`
  su un DAO qualunque o sulla sessione: vale per tutti i DAO della stessa richiesta. Una lettura che
  incontra una formula senza il suo valore è un errore che dice il nome del parametro.
- La chiave, la versione e la colonna di un legame non possono essere formule.

## Un filtro fisso sulla classe: `Where`

Una condizione che ogni lettura della classe porta con sé: la `@Where` di Hibernate (`where="…"` su
`<class>` nei file hbm).

    Into.Where('InVendita = true');

    <entity class="TProdotto" …>
      <where>InVendita = true and PrezzoAttuale &gt;= :minimo</where>
    </entity>

- **Le righe che lascia fuori per la classe non ci sono**, comunque ci si arrivi: per chiave (`Load`,
  `Find`, `Exists`: «non trovato»), nelle ricerche, nei conti e nelle query, come oggetto legato (si
  legge come nessuno), come elemento di una lista, in `size()` e `is empty`.
- **Non tocca ciò che si scrive**: una riga che la classe non troverà si può salvare e aggiornare.
- **Due classi sulla stessa tabella**, una col filtro e una senza, vedono la parte e il tutto: il
  negozio e l'amministrazione.
- **Si scrive col linguaggio di query**, sulle sole proprietà della classe (anche quelle calcolate;
  non attraverso i legami), e **si controlla all'avvio**: un nome che non esiste ferma il server col
  testo e la colonna. Un valore è un numero intero, `true` o `false`; ogni altro è un parametro
  (`:minimo`), dato una volta per richiesta come quelli delle formule (`FormulaInteger('minimo', …)`).

## Cercare per esempio: `TPspExample`

Si riempie un oggetto della classe con ciò che si cerca e lo si dà al DAO: è il `findFiltered` del DAO di
base di Spring con Hibernate. Le proprietà dell'esempio che hanno un valore diventano condizioni, tutte
da soddisfare.

    Cercato := TProdotto.Create();
    Cercato.Nome := QueryString('q');                 // '' = non conta
    Cercato.CategoriaId := Categoria;                 // 0 = non conta
    Esempio := TPspExample.Create(Cercato).Contains().IgnoreCase().OrderBy('Nome');
    Prodotti.FindForTable(Esempio, Tabella, Trovati);   // la pagina che la tabella sta mostrando

**Zero, testo vuoto, falso e una data mai assegnata vogliono dire «questa proprietà non conta»**: in Pascal
non c'è un «nullo» per dirlo. Per cercare proprio lo zero o il falso si aggiunge un criterio. Le ore
(`TTime`) e gli istanti non fanno mai da esempio. Se l'esempio ha la chiave, conta solo quella.

| Sull'esempio | Che cosa fa |
|---|---|
| `Contains()`, `StartsWith()` | i testi dell'esempio si cercano dentro la colonna, o al suo inizio, invece che uguali. I segni `%` e `_` sono lettere come le altre |
| `IgnoreCase()` | i testi si confrontano senza badare a maiuscole. Senza, decide la base: MySQL di suo non ci bada, SQLite e PostgreSQL sì. In SQLite `lower` conosce solo le lettere senza accento |
| `Exclude('Prezzo')` | una proprietà dell'esempio che non deve fare da condizione |
| `WhereInteger`, `WhereText`, `WhereFloat`, `WhereDate`, `WhereDateTime` `(Proprietà, Confronto, Valore)` | un criterio in più; il confronto è `pcEqual`, `pcNotEqual`, `pcLess`, `pcLessOrEqual`, `pcGreater`, `pcGreaterOrEqual`, e per i testi `pcContains`, `pcStartsWith` |
| `WhereBoolean(Proprietà, Valore)`, `WhereNull(Proprietà)`, `WhereNotNull(Proprietà)` | sì o no; colonna NULL o no |
| `OrderBy('Nome')`, `OrderByDescending('Prezzo')` | l'ordine; più chiamate, più chiavi. In fondo va sempre la chiave della tabella, perché le pagine non si scambino le righe |
| `'Categoria.Nome'` al posto di una proprietà | in un criterio (`WhereText('Categoria.Nome', pcEqual, 'Tè')`) o nell'ordine (`OrderBy('Categoria.Nome')`): la proprietà di un oggetto legato (`Reference`), anche a più passi (`'Categoria.Reparto.Nome'`), non attraverso una lista. La tabella legata è unita con una `inner join`, come in Hibernate e nel linguaggio di query: chi non ha il legato sparisce, anche se il nome è solo nell'ordine o in un gruppo di `AnyOf`. `'Categoria.Id'` e `'Categoria'` da solo (la chiave: `WhereNull('Categoria')`, che trova NULL e non zero: `EmptyIsNull`) guardano la colonna del legame e non tolgono nulla. La regola intera: [«I legami e le `join`»](#i-legami-e-le-join) |
| `LeftJoin('Categoria')` | le righe che non hanno quel legato restano, e ciò che avrebbe è NULL: `LeftJoin('Categoria').WhereNull('Categoria.Nome')` le trova. Vale per ogni nome dell'esempio che passa per il legame (criteri, gruppi, ordine, `CountBy`, `SumOf`), in qualunque punto lo si scriva. Va sull'esempio, non sul gruppo dato ad `AnyOf`. Da solo non legge nulla: per avere anche l'oggetto `LeftJoin('Categoria').Fetch('Categoria')`. È `JoinType.LEFT` di Hibernate |
| `Fetch('Categoria')` | ogni riga trovata arriva col suo oggetto legato (`Reference`), letto nella stessa istruzione: è il «join fetch» di Hibernate, al posto di `LoadReferences` dopo la ricerca. Misurato il 2026-12-26 con la base sulla stessa macchina: nelle prime pagine di un elenco è dal 15 al 30% più rapido delle due letture; in pagine lontane (un `offset` grande) è più lento, perché l'unione si fa anche per le righe saltate; su un elenco intero i due modi si equivalgono. Chi non ha il legato resta, con la proprietà vuota; ma con un criterio o un ordine attraverso lo stesso legame la join è una, quella interna: `Fetch('Categoria').OrderBy('Categoria.Nome')` toglie chi non ce l'ha (ci vuole anche `LeftJoin('Categoria')`). Con `FindFiltered` ogni riga ha un oggetto suo; con `Query` (la sessione) le righe dello stesso legato ricevono lo stesso oggetto. Una lista (`Children`) non si legge così: `LoadChildrenOf` |
| `AnyOf(TPspExample.Create(nil).WhereText(…).WhereText(…))` | «o»: basta che valga uno dei criteri del gruppo; il gruppo intero è una condizione in più, in «e» con le altre (`(a or b) and c`). Più gruppi, più condizioni. Il gruppo porta solo criteri (anche attraverso un legame) e il suo `IgnoreCase`; vuoto non aggiunge nulla. È la `disjunction` di Hibernate |

`TPspExample.Create(nil)` è un esempio senza oggetto: valgono solo i criteri. I metodi restituiscono
l'esempio, per scriverli in fila.

| Nel DAO | Che cosa fa |
|---|---|
| `FindFiltered(Esempio, Lista)` | le righe che somigliano all'esempio, nel suo ordine (`nil`: tutte) |
| `FindSome(Esempio, DaSaltare, Quante, Lista)` | lo stesso, a pezzi |
| `FindFirst(Esempio, Oggetto)` | la prima dentro l'oggetto; falso, e l'oggetto resta com'è, se non ce n'è |
| `CountFiltered(Esempio)` | quante righe dà `FindFiltered` con lo stesso esempio: anche un ordine attraverso un legame, senza `LeftJoin`, toglie righe al conto |
| `CountBy(Esempio, 'Categoria.Nome', Conti)` | quante righe per ogni valore di una proprietà (anche attraverso un legame), senza leggerle: `Conti` è una `TList<TPspCount>`, ogni voce con `Text()` (il valore come testo), `Count` e `IsNull` (le righe che non hanno un valore: vengono per prime). È un `group by`. Attraverso un legame chi non ha il legato non è contato, a meno di `LeftJoin('Categoria')` |
| `SumOf(Esempio, 'PrezzoCent')`, `SumFloatOf(Esempio, 'Peso')` | la somma di una proprietà intera, o di un numero qualsiasi; zero se non c'è nessuna riga |
| `FindForTable(Esempio, Tabella, Lista)` | una pagina per una `TPspTable` che ha già letto la richiesta (`ReadRequest`): scrive `Total` nella tabella, ordina per la colonna scelta da chi guarda (il nome della colonna della tabella è quello di una proprietà: `AddColumn('nome', …)`) e poi come dice l'esempio, prende le righe della pagina. Il totale è quello delle righe che l'elenco dà con quell'ordine (nella libreria `CountSorted`, il conto di `FindSorted`): se la colonna passa per un legame, chi non ha il legato non è né nell'elenco né nel totale, a meno di `LeftJoin` |
| `DefaultOrder(Into)` (da ridefinire) | l'ordine di una ricerca che non ne chiede uno: `Into.OrderBy('Nome')`; senza, la chiave. Attraverso un legame toglie righe anche lui: `Into.LeftJoin('Categoria').OrderBy('Categoria.Nome')` non ne toglie (lì `LeftJoin` vale solo per quell'ordine, non per i criteri di chi cerca) |
| `SortProperty(Colonna)` (da ridefinire) | per `FindForTable`: la proprietà che ordina le righe quando chi guarda sceglie quella colonna della tabella. Senza, il nome della colonna è quello della proprietà; si ridefinisce quando la colonna mostra altro, per esempio un oggetto legato: `'categoria'` diventa `'CategoriaLegata.Nome'` (nella bottega: `TProdottoDao`, con `LeftJoin('CategoriaLegata')` sull'esempio perché i prodotti senza categoria restino) |

Un nome di proprietà che la classe non ha, o un criterio col valore di un altro tipo, è un errore di chi
scrive (`EPspMapping`) detto alla prima ricerca. I nomi delle proprietà non entrano mai nell'SQL: diventano
il nome della colonna dichiarata, oppure sono rifiutati.

## Associazioni: un oggetto legato, una lista di oggetti legati

Una proprietà published che è un altro oggetto del sito, o una `TList` di essi, può essere un legame fra
due tabelle. La mappatura dice solo com'è fatto il legame; **a caricarlo è il DAO, quando glielo si chiede**:
leggere un prodotto non legge la sua categoria (in Hibernate sarebbe un `@ManyToOne` che non si carica mai
da solo, né subito né al primo uso).

    TProdotto = class(TPspBean) …
      property CategoriaId: Int …;                       // la colonna categoria_id
      property Categoria: TCategoria …;                  // l'oggetto legato
      property Caratteristiche: TList<TCaratteristica> …;
    end;

    procedure TProdotto.Mapping(Into: TPspMapping);
    begin
      Into.Table('prodotti');
      Into.Database('bottega');
      Into.Reference('Categoria', 'CategoriaId');                    // molti a uno
      Into.Children('Caratteristiche', 'ProdottoId', 'Ordine');      // uno a molti, in quell'ordine
    end;

    Prodotti.Load(Id, Prodotto);
    Prodotti.LoadReference(Prodotto, 'Categoria');
    Prodotti.LoadChildren(Prodotto, 'Caratteristiche');

| Nella mappatura | Nel file del sito | Che cosa dice |
|---|---|---|
| `Reference('Categoria', 'CategoriaId')` | `<reference property="Categoria" by="CategoriaId"/>` | molti a uno: l'oggetto è la riga dell'altra classe la cui chiave sta in `CategoriaId` di questa |
| `Children('Righe', 'OrdineId', 'Riga')` | `<children property="Righe" by="OrdineId" order="Riga"/>` | uno a molti: la lista sono le righe dell'altra classe che in `OrdineId` hanno la chiave di questa; l'ordine (facoltativo) è una proprietà dell'altra classe, poi la sua chiave |

| Nel DAO | Che cosa fa |
|---|---|
| `LoadReference(Oggetto, 'Categoria')` | riempie la proprietà; falso, e la proprietà resta vuota, se il legame è zero o la riga non c'è |
| `LoadReferences(Lista, 'Categoria')` | lo stesso per un elenco intero **con una lettura sola**, non una per riga (il «problema N+1»); ogni oggetto riceve una copia sua |
| `LoadChildren(Oggetto, 'Righe')` | riempie la lista, che dev'essere vuota; restituisce quante |
| `LoadChildrenOf(Lista, 'Righe')` | lo stesso per un elenco intero, con una lettura sola |

Da sapere: l'altra classe deve avere la sua tabella (il suo `Mapping`); le due proprietà (oggetto o lista)
vogliono `write`; salvare un oggetto non salva i suoi legati (ognuno col suo DAO, dentro `InTransaction`
se devono andare insieme); un oggetto legato compare in `PspJsonOf` come ogni proprietà oggetto. Criteri e
ordine attraversano un oggetto legato col nome `Legame.Proprietà` (`'Categoria.Nome'`, sopra); l'oggetto d'esempio no. All'avvio i legami sono
controllati con le classi.

## Il linguaggio di query: `CreateQuery`

Per le ricerche che un esempio non sa dire c'è un linguaggio alla maniera di HQL, il linguaggio di
Hibernate: si parla di **classi e proprietà**, non di tabelle e colonne, e l'SQL lo scrive l'ORM per
la base in uso. Chi conosce HQL può cominciare dalla tabella «In HQL e qui», in fondo a questa sezione.

    Prodotti.CreateQuery('from TProdotto p where p.CategoriaLegata.Nome = :nome and p.Prezzo < :tetto order by p.Nome')
      .SetText('nome', 'Giardino').SetInteger('tetto', 5000).SetMax(20).List(Trovati);

### La forma, i valori, la lettura

- **La forma**: `[select …] from Classe [alias] [join …] [where …] [group by …] [having …] [order by …]
  [limit …] [offset …]`; `select` può stare anche in fondo, prima di `order by`. Dal DAO la (prima)
  classe è la sua, dalla sessione una qualsiasi. Le parole del linguaggio sono inglesi; maiuscole e
  minuscole non contano, nemmeno nei nomi di classi e proprietà. `/* un commento */` sta dove può stare
  uno spazio.
- **I valori** entrano come parametri per nome (`:nome`), con `SetText`, `SetInteger`, `SetFloat`,
  `SetBoolean`, `SetDate`, `SetTime`, `SetDateTime`, `SetInstant`. Un testo fra apici o un numero
  scritti nella query sono ammessi, e sono legati come parametri anche loro: nell'SQL non arriva mai
  un valore.
- **Una lista come parametro**, solo dopo `in`: `p.id in :numeri`, con `SetIntegers` (una
  `TList<Int>`) o `SetTexts` (una `TList<String>`); i valori sono copiati. Con una lista vuota `in` non
  trova nulla e `not in` trova tutto. Ogni valore è un parametro dell'istruzione, quindi ogni lunghezza è
  un'istruzione diversa (e occupa un posto fra quelle tenute preparate): va bene per una pagina di
  numeri; per centinaia di valori meglio una sottoquery, o la lista a pezzi (su SQLite, misurato dalla
  libreria il 2027-01-01, 100 valori costano 1 ms, 1 000 costano 0,3 s).
- **Nessun valore**: `SetNull('nome')`. Nessun confronto lo trova, `:nome is null` sì: è la condizione
  facoltativa `(:nome is null or p.Nome = :nome)`.
- **Leggere**: `List(Into)`, `First` (nil se non c'è), `Count`; per le pagine `SetFirst` e `SetMax`,
  oppure `limit 10 offset 20` nel testo, o `offset 20 rows fetch next 10 rows only` (valgono i primi, se ci
  sono tutti e due). `Count` non
  guarda ordine e pagine. Gli oggetti sono seguiti dalla sessione, come quelli di `Query`.

### Le condizioni e le funzioni

- `= <> != < <= > >=`, `[not] in (…)`, `[not] between … and …`, `is [not] null`, `and`, `or`, `not`,
  parentesi.
- **`is [not] distinct from`**: come `<>` e `=`, ma NULL è un valore come gli altri e la risposta è sempre vero o
  falso: `p.CategoriaId is distinct from :categoria` trova anche i prodotti senza categoria.
- **Più valori insieme** (una tupla): `(p.CategoriaId, p.Prezzo) = (3, 500)`, anche con `<>`, `<`, `<=`, `>`, `>=` (decidono i
  primi che sono diversi) e `is [not] distinct from`; `(…) in ((1, 10), (3, 40))`; con una sottoquery che ne sceglie
  altrettanti, `(p.CategoriaId, p.Prezzo) in (select x.CategoriaId, max(x.Prezzo) from TProdotto x group by
  x.CategoriaId)`: di ogni categoria, il prodotto più caro. Con `any` solo `=`, con `all` solo `<>`. Una tupla non
  è un valore: non va in `select`, né davanti a `is null`.
- **Un Boolean è una condizione da solo**: `where p.InVendita and not p.Promozione`; `is [not] true` e
  `is [not] false` rispondono anche per una riga che non ha un valore.
- **Testi**: `[not] like`, con `escape '!'` per cercare un `%` o un `_`; `like` guarda le maiuscole come fa la
  base (PostgreSQL le distingue, le altre no), `ilike` non le guarda mai. `||` unisce due testi su ogni
  base.
- **Numeri**: `+ - * /`, `%` il resto fra interi. **Fra due interi `/` dà un intero su ogni base**, tagliando i
  decimali: `3 / 2` è 1 anche su MySQL e MariaDB (che da soli darebbero 1,5). Per averli: `p.Prezzo / 100.0`.
- **`case`** nelle due forme, dovunque stia un valore: `case when p.Giacenza = 0 then 'finito' else 'c''è'
  end`, `case p.Giacenza when 0 then … else … end`.
- **Le funzioni** (le posizioni in un testo si contano da 1; nomi e tipi si controllano prima di toccare la base):

| Funzioni | Da sapere |
|---|---|
| `lower`, `upper`, `length`, `concat`, `substring(t, da, quanti)`, `left`, `right`, `locate(cercato, t)`, `position(cercato in t)`, `replace`, `trim([leading \| trailing \| both] ['x'] from t)`, `pad(t with 10 leading '0')`, `repeat` | su SQLite `lower` e `upper` conoscono solo le lettere senza accento |
| `coalesce`, `ifnull`, `nullif`, `least`, `greatest` | `least` e `greatest` danno NULL se uno dei valori lo è |
| `abs`, `sign`, `mod`, `sqrt`, `power`, `floor`, `ceiling`, `round(n [, decimali])` | mezzo si arrotonda lontano da zero |
| `cast(x as Tipo)`, `str(x)` | `String`, `Integer`, `Double`, `Date`, `Time`, `DateTime`; verso un intero i decimali si tagliano |
| `year`, `month`, `day`, `hour`, `minute`, `second`, `extract(year from d)` | numeri interi; di un istante, nell'ora universale |
| `local date`, `local time`, `local datetime`, `instant`, `current_date`… | l'orologio del programma, mandato come valore: lo stesso momento per tutta la query, su ogni base |
| `size(s.Etichette)` | quanti elementi ha una lista |

  Una data e una data con ora non si confrontano fra loro: si dà il parametro dello stesso tipo, o
  `cast(o.Creato as Date)`. Dove le basi danno ancora risultati diversi (una divisione per zero, un testo
  che non è un numero in `cast`…) lo dice il README della libreria.

### I legami e le `join`

> **Cambio di comportamento, 2027-01-01: un percorso col punto è una `inner join`, come in Hibernate.** La regola è una
> sola, per il linguaggio di query e per i criteri del DAO. Prima era una `left join`, e un prodotto senza categoria
> restava fra i risultati; ora sparisce, dovunque il percorso sia scritto.
>
> In un criterio già scritto si cercano `Where…('Categoria.Nome', …)` (anche `WhereNull` e dentro `AnyOf`),
> `OrderBy('Categoria.Nome')`, l'ordine di `DefaultOrder`, una colonna di `SortProperty`, `CountBy`, `SumOf`. **Per
> tenere le righe**: `LeftJoin('Categoria')` sull'esempio.
>
> In una query già scritta si cercano queste forme:
>
> - `p.Categoria.Nome is null`: non trova più chi non ha la categoria (`p.Categoria is null` sì);
> - un percorso in un ramo di `or`, dentro `not`, `<>`, `not in`, `coalesce`, `case`, o in
>   `(:nome is null or p.Categoria.Nome = :nome)`: la riga si perde anche se l'altro ramo è vero;
> - `order by p.Categoria.Nome`, anche da solo; `group by` e `count(*)` in una query che nomina un percorso;
> - `select p.Categoria`, `select p.Categoria.Nome`: nessuna riga, dove prima c'era `nil`;
> - `left join [fetch] p.Categoria` con `p.Categoria.Nome` altrove: il percorso è una seconda join, e la riga si perde;
> - `update` e `delete` con un percorso in `set` o in `where`: quelle righe non si toccano.
>
> **Per tenere le righe** in una query si scrive la join e si usa il suo alias: `from TProdotto p left join p.Categoria c where
> c.Nome = :nome or p.Giacenza = 0 order by c.Nome`.

- **Un percorso col punto** attraversa un oggetto legato, anche più d'uno (`p.Categoria.Nome`). È una **`inner
  join`** («Implicit joins are always treated as inner joins», guida di HQL 7.4.18, §3.2.7): ogni oggetto
  attraversato deve esserci, e più percorsi sullo stesso legame sono una join sola.
- **Non fanno join, e la riga resta**: la chiave (`p.Categoria.id`), `p.Categoria is null`, `p.Categoria =
  :categoria`, `order by p.Categoria`, `count(p.Categoria)`. Guardano la colonna del legame, non la tabella della categoria.
- **I criteri del DAO seguono la stessa regola**: `WhereText('Categoria.Nome', …)`, `OrderBy('Categoria.Nome')`, `AnyOf`,
  `CountBy`, `SumOf` tolgono le righe senza il legato; `LeftJoin('Categoria')` le tiene, come qui la `left join` scritta.
  `LeftJoin('Categoria.Reparto')` tiene chi non ha la categoria e chi ha una categoria senza reparto. `Fetch` da
  solo non toglie righe (in Hibernate `root.fetch` è interna, se non si dice `JoinType.LEFT`), e l'oggetto
  dell'esempio non fa mai join: contano solo le sue colonne.
- **`join` scritta**: `[inner|left|right] join p.Legame alias [with|on condizione]`, su un oggetto legato, una
  lista, un molti a molti; la condizione può passare per altri legami (`left join r.Articoli a with
  a.Reparto.Nome = :nome`). Su una lista dà una riga per elemento: per non avere doppioni `select distinct s
  from TSchedaTecnica s join s.Etichette e where e.Nome like 'r%'`. Con `select distinct` si ordina per ciò
  che ogni oggetto ha una volta sola: `order by e.Nome` lì è rifiutato (una scheda ha più etichette);
  si scrive `select s … group by s order by min(e.Nome)`. Senza join: `s.Etichette is empty`, `is not
  empty`, `size(s.Etichette) >= 2`.
- **Più classi senza un legame**: `from TProdotto p, TCategoria c where p.Categoria = c`, `cross join`, e
  `join TClasse x on condizione`. Stanno nella stessa base di dati, e il filtro fisso di ognuna vale.
- **`join fetch`**: `from TProdotto p join fetch p.CategoriaLegata` porta la categoria nella stessa
  lettura. Su una lista (`from TSchedaTecnica s left join fetch s.Voci`) la lista arriva con una seconda
  lettura, una sola per tutti gli oggetti trovati: ogni oggetto compare una volta e le pagine sono
  intere. Vale per una query che dà gli oggetti della sua classe, e senza condizione: lascerebbe vuoto
  un legame che c'è.
- **Oggetti confrontati come oggetti**, cioè per chiave: `p.Categoria = c`, `p.Categoria = :categoria` (il
  parametro è la chiave: `SetInteger`, `SetText`), `c in (select p.Categoria from TProdotto p)`,
  `p.Categoria is null`; due oggetti di tabelle diverse sono rifiutati. `e member of p.Etichette` ed `e in
  elements(p.Etichette)` dicono che l'oggetto (o la chiave data come parametro) è uno della lista;
  `exists elements(p.Etichette)` è `p.Etichette is not empty`. `max(elements(p.Etichette))` e `min(…)` sono la chiave
  più alta e la più bassa della lista; `:numero >= all(elements(p.Etichette))` e `any(elements(…))` confrontano con le chiavi
  di tutti.

### Le sottoquery

Una query fra parentesi dentro una condizione (`where`, `having`, `with`) o fra i valori di `select`, su
qualunque classe della stessa base.

- Le sue righe: `c.id in (select p.Categoria.id from TProdotto p where p.Prezzo > 5000)`, `not in`. Se ce
  ne sono: `exists (from TProdotto p where p.Categoria.id = c.id)`, `not exists`. Un valore solo,
  confrontato come una colonna: `p.Prezzo = (select max(x.Prezzo) from TProdotto x where x.Categoria.id =
  p.Categoria.id)`. Fra i valori: `select c.Nome, (select count(*) from TProdotto p where p.Categoria.id =
  c.id) from TCategoria c`.
- Tutte le righe o qualcuna: `p.Prezzo >= all (select x.Prezzo from TProdotto x)`, `:prezzo = any (select
  …)`; `every` vale `all`, `some` vale `any`. SQLite non li ha: lì la query diventa una `exists` attorno alla
  sottoquery, con le stesse righe (anche sotto un `not` con un NULL nella sottoquery: provato sui quattro server).
- Dentro si nominano gli alias delle query di fuori (un nome usato due volte è del più vicino) e valgono
  join, `group by`, `having`, parametri, altre sottoquery; non `join fetch`. Usata come
  valore sceglie un valore solo.
- **Col suo ordine e il suo limite**: `p.id in (select x.id from TProdotto x order by x.Prezzo desc limit 2)`, anche
  con `offset`. Un ordine senza limite non viene scritto (ma gli oggetti che i suoi percorsi attraversano devono esserci). Su MySQL e MariaDB una sottoquery con un
  limite dopo `in`, `all` o `any` non può nominare la query di fuori: l'errore lo dice; sulle altre basi sì, e `exists` e
  `= (select … limit 1)` lo possono dovunque.
- **Da un legame della query di fuori**, una lista o un oggetto: `select c.Nome, (select sum(p.Giacenza) from c.Prodotti p)
  from TCategoria c`.
- **Quanto costano** (misurato il 2026-12-31 su 300 e 6 000 righe, quattro basi; la tabella è in
  `HISTORY.md` e nel README della libreria): le forme della stessa domanda (`in`, `exists`, `= any`, una join
  con `distinct`) costano uguale, si sceglie quella che si legge meglio; `is empty` e `not exists` invece di
  `size() = 0`; leggere due valori invece degli oggetti costa un quinto; una sottoquery correlata gira una
  volta per ogni riga di fuori, quindi vuole l'indice sulla colonna del legame e le statistiche aggiornate
  (`analyze` dopo un caricamento grosso: su MySQL la differenza misurata è da 2,9 secondi a 71 ms). Ogni
  sottoquery aggiunge 10–60 µs alla query.

### Più query insieme: `union`, `intersect`, `except`

    Prodotti.CreateQuery('select p.Nome as nome from TProdotto p where p.Prezzo > :tetto '
      + 'union select c.Nome from TCategoria c order by nome limit 20').SetInteger('tetto', 5000).Rows(Righe);

- `union` dà ogni riga una volta, `union all` tutte, `intersect` quelle comuni, `except` quelle della prima che non sono
  nella seconda. Scelgono tanti valori quanti la prima, ognuno dello stesso tipo (interi e numeri con decimali vanno
  insieme), **oppure oggetti della stessa classe**: `from TProdotto p where … union from TProdotto p where …` dà gli oggetti
  della sessione, con `List`, e `Count` li conta.
- `order by`, `limit` e `offset` in fondo sono dell'insieme. Si ordina per ciò che sceglie la **prima** query: un nome
  dato con `as`, una posizione, la proprietà scritta lì; per gli oggetti una loro proprietà, non attraverso un legame.
  Una query col suo ordine o il suo limite va fra parentesi: `(from TProdotto p order by p.Prezzo limit 3) union (…)`.
- `union` ed `except` si leggono da sinistra a destra; `intersect` accanto a loro vuole le parentesi, perché le basi non
  lo leggono tutte allo stesso modo. `intersect all` ed `except all` sono rifiutati: SQLite non li ha.
- Valgono anche come sottoquery; non con `join fetch` (al suo posto `Need`), né in un filtro fisso.
- `union` tiene una volta sola i testi che la base trova uguali: su MySQL e MariaDB `'Roma'` e `'roma'`.

### Valori e oggetti in `select`

Con `select` di proprietà, espressioni, `count(*)`, `count(alias)`, `count(distinct …)`, `sum`, `min`, `max`,
`avg`, e `group by`, `having`, una query dà righe di valori:

    Righe := TList<TPspRow>.Create();
    Categorie.CreateQuery('select c.Nome, count(p) as quanti from TCategoria c left join c.Prodotti p '
      + 'group by c.Nome having count(p) > 0 order by quanti desc').Rows(Righe);
    … Righe[0].AsText(0), Righe[0].AsInteger(Righe[0].IndexOf('quanti'))

- Una riga è un `TPspRow`: `AsText`, `AsInteger`, `AsFloat`, `AsBoolean`, `IsNull`, per posizione (da 0) o col
  nome dato con `as` (`IndexOf`). `FirstRow` dà la prima, nil se non ce n'è.
- **Anche oggetti**, da soli o accanto ai valori: un alias o un legame.

      Query := Categorie.CreateQuery('select c, count(p) from TCategoria c left join c.Prodotti p group by c');
      Query.Rows(Righe);
      … TCategoria(Righe[0].AsObject(0)).Nome, Righe[0].AsInteger(1)

  Sono gli oggetti della sessione, gli stessi dei DAO. **Con una `left join` che non trova nulla
  `AsObject` è `nil`** (`select p, c from TProdotto p left join p.CategoriaLegata c`, un prodotto senza categoria): si
  controlla. `select p.CategoriaLegata` è invece una `inner join`: chi non ha la categoria non dà una riga. Se l'oggetto
  scelto è uno solo (`select p.CategoriaLegata from TProdotto p`) lo danno anche `List` e `First`, uno per riga. `group by c` raggruppa per l'oggetto,
  `group by 1` per la prima cosa scelta (la posizione, da 1; non un conto o una somma).
- **L'ordine**: proprietà, espressioni, un nome dato con `as`, la posizione (`order by 2 desc`, da 1); in fondo
  va sempre la chiave quando la query dà oggetti della sua classe. `nulls first` e `nulls last` dicono dove stanno le
  righe senza valore; senza, decide la base (in fondo su PostgreSQL, in cima sulle altre).
- `Count` vale per le query che danno oggetti, da soli o con valori accanto, non per quelle di soli valori.

### Cambiare molte righe: `update` e `delete`

Un'istruzione sola per tutte le righe che una condizione trova, senza leggerle: è `executeUpdate` di
Hibernate. `Execute` dice quante righe ha cambiato.

    Sessione().CreateQuery('update TProdotto p set p.Giacenza = p.Giacenza - :quanti where p.id = :id and p.Giacenza >= :quanti')
      .SetInteger('quanti', 2).SetInteger('id', Numero).Execute()
    Registri.CreateQuery('delete from TAppLog l where l.id <= (select max(latest.id) from TAppLog latest) - :righe')…

- `update [versioned] Classe [alias] set proprietà = valore, … [where …]`, `delete [from] Classe [alias]
  [where …]`. A destra di `=` e in `where` va tutto ciò che va in una query, sottoquery sulla stessa tabella
  comprese; non `join`, `order by`, `limit`. Si cambia una proprietà della classe o un oggetto legato (per
  chiave, o `null`); non la chiave, non una proprietà calcolata.
- Un percorso col punto, in `set` o in `where`, vale come in una lettura: le righe senza l'oggetto legato non si
  toccano (`delete from TProdotto p where p.Categoria.Nome is null` non toglie i prodotti senza categoria).
- I valori si leggono tutti dalle righe com'erano prima, su ogni base: `set a.X = a.Y, a.Y = a.X` li scambia.
- **È una scrittura come le altre**: in un metodo `[Transactional('read-only')]` è rifiutata con lo stesso
  errore di `Save`; una classe di sola lettura (`ReadOnly`, `mutable="false"`) la rifiuta; le righe fuori dal
  filtro fisso della classe non si toccano.
- **Nessuna cascata**: non tocca righe legate né tabelle di mezzo. La versione della riga sale solo con
  `update versioned`. `EmptyIsNull` qui non vale: `''` e `0` si scrivono così, NULL è `null` o `SetNull`.
- **Gli oggetti già letti.** Dentro una transazione `Execute` scrive prima ciò che manca (`Flush`); dopo, la
  sessione dimentica gli oggetti di quella tabella, di qualunque classe: chi li rilegge li trova com'è la
  riga adesso, e quelli tenuti in una variabile restano vecchi e non si scrivono più. Fuori da una
  transazione, se uno di quegli oggetti ha un cambiamento non scritto è un errore, non una perdita.
- Il numero è quello che dà la base: in un `update` MySQL e MariaDB non contano le righe che avevano già quei
  valori.

### Query con un nome, errori

- **Query con un nome**: una query che serve spesso si dichiara con la classe, come le *named query*
  di Hibernate, e si usa con `Dao.NamedQuery('nome')`:

      Into.NamedQuery('conEtichetta', 'select s.id from TSchedaTecnica s join s.Etichette e where e.Nome = :nome');

      <query name="conEtichetta">select s.id from TSchedaTecnica s join s.Etichette e where e.Nome = :nome</query>

  Il testo si controlla all'avvio, con le classi: una query che non sta in piedi ferma il programma
  dicendo il suo nome, non la pagina che un giorno la userebbe. Nel file del sito un «minore» si
  scrive `&lt;`. **Può essere anche un `update` o un `delete`**, che si esegue con `Execute`: vale lo stesso
  controllo all'avvio, e non viene mai eseguita da sola.
- **Errori**: nomi e tipi si controllano in `CreateQuery`, prima di toccare la base, e l'errore dice la
  colonna del testo: «query, colonna 30: la classe TArticolo non ha una proprietà «Colore»».
- Una query scritta nel codice si legge una volta sola per testo (i primi 512 testi diversi del programma
  restano da parte): un altro motivo per non comporre i valori dentro il testo.

### In HQL e qui

Confronto con la guida di HQL 7.4.18 (letta il 2027-01-01).

| In HQL | Qui |
|---|---|
| i nomi di classi, attributi e alias distinguono maiuscole e minuscole | no: valgono le regole del Pascal |
| `setParameter`, `setParameterList` | `SetText`, `SetInteger`…; `SetIntegers`, `SetTexts` (interi e testi soltanto); `SetNull` |
| parametri per nome e per posizione (`?1`) | solo per nome |
| `getResultList`, `executeUpdate` | `List` per gli oggetti, `Rows` per le righe di valori; `Execute` |
| `/` fra interi dipende dalla base, a meno di `portable_integer_division` | intera su ogni base |
| dopo `update` e `delete` gli oggetti in memoria restano com'erano, e ci pensa chi scrive | la sessione dimentica quelli della tabella toccata |
| `join fetch` di una lista: una lettura sola | due letture (una per la lista di tutti gli oggetti), senza `with`; l'alias di una lista caricata così non si usa |
| un valore di un'enumerazione si scrive col suo nome | si scrive il valore della colonna, fra apici: `o.Stato = 'spedito'` |
| `elements()`, `indices()` | `elements()` solo dopo `in`, `exists`, `all`, `any`, e da solo dentro `max()` e `min()`; `indices()` no |
| `union`, `intersect`, `except`, ognuno anche con `all` | `union all` sì; `intersect all` ed `except all` no; `intersect` accanto agli altri due vuole le parentesi |
| le tuple, `(a, b) = (1, 2)`, anche confrontate con un oggetto incorporato | confrontate con altrettanti valori o con le righe di una sottoquery; gli oggetti incorporati non ci sono |
| `fetch first 10 rows only`, anche con una percentuale o `with ties` | solo un numero di righe, `only` |

**Che cosa manca**: `select new` (al suo posto `TPspRow`), `full join`, `insert` (al suo posto `Persist`),
`intersect all` ed `except all`, le sottoquery nel `from` (tabelle derivate, `lateral`) e `with` davanti alla query (CTE), le
funzioni finestra (`over`), le query polimorfe (la mappatura non ha l'ereditarietà). Per quelle resta l'SQL scritto in un DAO.

Nella bottega: la pagina `/etichetta/nome` usa la query `conEtichetta` dichiarata in `context.xml`
(`TSchedaTecnicaDao.ConEtichetta`, `TEtichettaController`); le giacenze che scendono con un ordine
(`TOrdineDao.Scrivi`), gli indirizzi dei prodotti di una categoria (`TProdottoDao.RiscriviIndirizzi`), la
categoria tolta solo se è vuota (`TCategoriaDao.Togli`) e la pulizia dei registri (`TAppLogDao.TieniLeUltime`)
sono `update` e `delete` del linguaggio. `TProdottoDao.ConQuestiNumeri` usa una lista come parametro.

## La sessione come porta: `TPspEntitySession`

In Hibernate si lavora dalla `Session`: una porta sola per tutte le classi. Qui c'è accanto ai DAO:
chi ha la sessione dei dati della richiesta la chiede con `PspEntitySession(Db())` (un controller,
un servizio, un DAO scritto a mano); un `TPspEntityDao` l'ha già, `Session()`.

    Sessione := PspEntitySession(Db());
    Sessione.CreateQuery('from TEtichetta e where e.Nome = :nome').SetText('nome', Nome).First();
    Categoria := TCategoria(Sessione.Get('TCategoria', 3));
    Categoria.Nome := 'Giardino e orto';
    Sessione.Persist(Nuova);
    Sessione.Remove(Vecchia);
    Sessione.Flush();

| Hibernate | Nella sessione | Che cosa fa |
|---|---|---|
| `session.createQuery(hql)` | `CreateQuery(Testo)` | una query su una classe qualsiasi: è quella dopo `from` |
| `session.getNamedQuery(nome)` | `NamedQuery('TClasse', 'nome')` | una query dichiarata con un nome: i nomi sono della classe |
| `session.get(Classe.class, 3)` | `Get('TClasse', 3)` | l'oggetto seguito di quella riga; `nil` se non c'è. La classe si dice per nome |
| `session.load` | `Require('TClasse', 3)` | come `Get`, ma la riga deve esserci: `EPspNotFound` (legge subito: non ci sono proxy) |
| `persist`, `remove`, `refresh`, `evict`, `contains`, `flush`, `clear` | gli stessi nomi | come nel DAO, ma per un oggetto di qualunque classe |
| `Hibernate.initialize(…)` | `Need(Oggetto, 'Legame')` | il legame caricato quando serve |
| `session.beginTransaction()` | `InTransaction` del DAO | la transazione resta della sessione dei dati |

La sessione e i DAO lavorano sugli stessi oggetti seguiti: una riga letta dalla sessione è lo stesso
oggetto che dà `Find` del suo DAO, e viceversa. La sessione non sostituisce i DAO: le ricerche di una
classe stanno bene nel suo DAO (per esempio, a pagine, per una `TPspTable`); la sessione serve al
codice che lavora su più classi, o che non ha un DAO per quella classe. Quando si scrive vale ciò che
vale per i DAO: `Flush` quando lo si chiede e alla fine di `InTransaction`, mai da soli a fine richiesta.

Nella bottega: `TEtichettaController` cerca l'etichetta dalla sessione, senza un metodo nel suo DAO.

## Lo schema dalle classi: `PspSchemaScript`

Dalle classi mappate l'ORM sa scrivere le istruzioni che creano le loro tabelle: è lo `SchemaExport`
di Hibernate (`hbm2ddl`).

    Classi := TList<String>.Create();
    Classi.Add('TCategoria');
    Classi.Add('TProdotto');
    Istruzioni := PspSchemaScript(Db(), 'bottega', Classi);    { nel dialetto di quella base }

Dà una `create table` per tabella (due classi sulla stessa tabella: una tabella con le colonne di
tutte e due), la tabella di mezzo di ogni molti a molti, un indice per ogni colonna di un legame.
**Le scrive e basta**: non tocca la base. Servono a una base di prova, o come bozza del file di una
migrazione; lo schema di un sito resta nelle sue migrazioni.

| | SQLite | PostgreSQL | MySQL, MariaDB |
|---|---|---|---|
| la chiave | `integer primary key` | `bigserial primary key` | `bigint auto_increment primary key` |
| intero | `integer` | `bigint` | `bigint` |
| Boolean | `integer` | `integer` | `integer` |
| numero | `real` | `double precision` | `double` |
| testo, Boolean come testo | `text` | `text` | `text` |
| … con `Length('Nome', 80)` | `varchar(80)` | `varchar(80)` | `varchar(80)` |
| data, ora | `text` | `date`, `time` | `date`, `time` |
| data con ora | `text` | `timestamp` | `datetime(3)` |
| istante | `text` | `timestamp with time zone` | `datetime(3)` |

Su MySQL un testo che è una chiave, un legame o `unique`, e non ha una lunghezza, è `varchar(190)`. Dove
la mappatura non dice altro, ogni colonna tranne la chiave accetta NULL, come in Hibernate. La
mappatura non conosce i valori predefiniti, gli indici a scelta, un `unique` su più colonne, la
precisione dei numeri: nelle istruzioni non ci sono, e vanno aggiunti a mano dove servono. Non c'è l'aggiornamento di uno schema che
esiste (`hbm2ddl.auto=update`): il confronto con la base lo fa l'avvio (sopra, «All'avvio»), e ferma
il server senza cambiare nulla.

Per una base che esiste già c'è la **bozza di ciò che manca**: `sito --schema=bottega` scrive le
`create table` delle tabelle che mancano e le `alter table … add column` delle colonne che mancano, e
esce. È il testo del prossimo file delle migrazioni, da leggere e correggere: il server non lo applica e
non lo salva (`TECNICO.md`, «Migrazioni»). Dal codice: `PspSchemaDraft(Db(), PspBeans(), 'bottega')`.

### Lunghezze e vincoli

    procedure TTessera.Mapping(Into: TPspMapping);
    begin
      Into.Table('tessere');
      Into.Database('bottega');
      Into.Length('Codice', 12);               { varchar(12) }
      Into.EmptyIsNull('Codice');              { un codice vuoto è NULL… }
      Into.NotNull('Codice');                  { …e la base lo rifiuta }
      Into.Unique('Codice');
      Into.Reference('Reparto', 'RepartoId');
      Into.EmptyIsNull('RepartoId');           { senza reparto è NULL, non il reparto 0 }
      Into.ForeignKey('Reparto');
    end;

    <entity class="TTessera" table="tessere" db="bottega">
      <property name="Codice" length="12" empty-null="true" not-null="true" unique="true"/>
      <property name="RepartoId" empty-null="true"/>
      <reference property="Reparto" by="RepartoId" foreign-key="true"/>
    </entity>

    create table tessere (id bigserial primary key, codice varchar(12) not null unique, reparto_id bigint,
      constraint fk_tessere_reparto_id foreign key (reparto_id) references reparti (id))

| Nel metodo `Mapping` | Nel file del sito | In Hibernate |
|---|---|---|
| `Length('Codice', 12)` | `length="12"` su `<property>`, `<id>` | `@Column(length = 12)` |
| `NotNull('Codice')` | `not-null="true"` su `<property>`, `<id>` | `@Column(nullable = false)` |
| `Unique('Codice')` | `unique="true"` su `<property>` | `@Column(unique = true)` |
| `ForeignKey('Reparto')` | `foreign-key="true"` su `<reference>`, `<children>`, `<many-to-many>` | `@JoinColumn(foreignKey = @ForeignKey(…))`: lì la chiave esterna c'è sempre, e l'annotazione le dà un nome o la toglie; qui c'è solo se la si chiede |

**Valgono solo per lo schema scritto dalle classi** (`PspSchemaScript`, `--schema`). L'ORM non controlla un
valore prima di scriverlo: lo rifiuta la base, se le sue tabelle hanno il vincolo, con `EPspDuplicateKey`
per un doppione ed `EPspDataError` per il resto. Ciò che si dice a chi compila un modulo resta nelle
regole (`Rules`, `<rules>`). Il confronto all'avvio guarda sempre e solo i nomi: un vincolo che la base
non ha non è una mancanza, e `--schema` non lo scrive per una colonna che c'è già.

- **`Length`**: solo per una colonna di testo (una stringa, un'enumerazione per nome, un `BooleanAs`, un
  convertitore che dà un testo). SQLite accetta `varchar(12)` ma **non conta i caratteri**: lì la lunghezza è
  solo scritta.
- **`NotNull`**: un testo vuoto e uno zero non sono NULL, a meno di `EmptyIsNull`: con tutti e due la base
  rifiuta ciò che resta vuoto. Una data mai assegnata si scrive sempre NULL. Su una chiave di testo serve
  a SQLite, l'unica base che accetta NULL in una chiave che non è un intero.
- **`Unique`**: due NULL non si scontrano mai, due testi vuoti sì (`EmptyIsNull`). La colonna ha l'indice del
  vincolo e nessun altro. La chiave è già unica: su `<id>` l'attributo non c'è.
- **`ForeignKey`** nomina un legame. Per `Reference` la colonna sta in questa tabella; per `Children` in quella
  degli elementi, ed è la stessa chiave esterna del loro `Reference` (detta da una parte, dall'altra o da
  tutte e due, si scrive una volta); per `ManyToMany` sono le due colonne della tabella di mezzo. Un legame
  che può mancare vuole `EmptyIsNull`: uno zero punterebbe alla riga 0. Le due classi stanno nella stessa
  base. Non c'è `on delete`: la base rifiuta di togliere una riga a cui un'altra punta.
- **Nel file del sito** `false` è come non scrivere l'attributo: non toglie `NotNull` o `Unique` detti dalla classe.
  Un legame riscritto nel file riparte invece da capo, come per la cascata: senza `foreign-key="true"`
  la chiave esterna detta dalla classe non c'è più.
- `<version>` e la forma vecchia `<column>` non hanno questi attributi: per la versione si usa
  `NotNull('Versione')` nel metodo `Mapping`.

Le istruzioni mettono una tabella dopo quelle a cui le sue chiavi esterne puntano. Se le tabelle puntano in
cerchio, su PostgreSQL e MySQL le chiavi esterne che lo chiudono vengono dopo, con `alter table … add
constraint`. Nella bozza (`--schema`) una colonna aggiunta porta la sua chiave esterna e il suo `unique` (su
SQLite un `create unique index` a parte); `not null` no, perché le righe che ci sono già non hanno un
valore: la colonna nasce senza, e un commento (in inglese) davanti all'istruzione dice che cosa eseguire
quando ogni riga ne ha uno:

    -- tessere.codice is «not null» in the mapping: once every row has a value: alter table tessere alter column codice set not null
    alter table tessere add column codice varchar(12) unique;

Su SQLite il commento dice che la tabella va rifatta: non c'è un altro modo.

Nella bottega: `TCategoria`, `TProdotto` e `TOrdine` nel metodo `Mapping`, `TUtente`, `TRigaOrdine`,
`TSchedaTecnica` e `TEtichetta` in `context.xml` ([`bottega.md`](bottega.md), «Lunghezze e vincoli»).
