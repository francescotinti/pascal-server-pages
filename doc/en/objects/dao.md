# The DAOs

**English** · [Italiano](../../oggetti/dao.md)

Part of [`OBJECTS.md`](../OBJECTS.md).

## DAO: `TPspDao` (unit `pspdao`)

    TProdottoDao = class(TPspDao) … end;        Dao := TProdottoDao.Create(Db());

| In the DAO | What it does |
|---|---|
| `MapRow(Oggetto)` | the current row into the published properties that have the names of the columns (`peso_g` → `PesoG`); columns without a property and NULL values are skipped. A `TDate`, `TTime`, `TDateTime` or `TInstant` property takes the column with `FieldDate`, `FieldTime`, `FieldDateTime`, `FieldInstant` (a date column or an ISO text; a text that is not a date is an error). For different names an `as` in the query is enough. The class of the object must be among those given to the generator |
| `InTransaction(Base, @Metodo)` | opens the transaction, runs the method (without parameters: what it needs is in the fields of the DAO), commits; on an exception it rolls back and re-raises it. Called inside another one (of the same DAO, of another, or after a `DB.BeginTransaction` of the page) it **joins the open one**, like Spring's `REQUIRED`: committing and rolling back belong to the outer one. If the inner work fails, the transaction can no longer be committed even when the outer work swallows the exception: `EPspDataError` comes out and nothing is left |
| `[Transactional]` in front of a `virtual` method | the whole method runs in a transaction, with the same rules: see below |
| `Guarded(@Metodo)` | runs without a transaction, with the same translation of errors |
| `EPspDataError`, `EPspDuplicateKey` | database errors come out of `InTransaction` and `Guarded` in this form, whatever the engine; the second one for a violated uniqueness constraint |

## Declared transactions: `[Transactional]`

In front of a `virtual` method of a DAO or of a service, `[Transactional]` says that the method runs
inside a transaction: it is Spring's `@Transactional`. The method is written with its parameters, without
copying them into fields as `InTransaction` requires:

    TOrdineDao = class(TPspDao)
    public
      [Transactional]
      function Crea(Ordine: TOrdine; Righe: TList<TRigaOrdine>): Int; virtual;
    end;

    TCassa = class(TPspService)          { a service that uses several DAOs: one transaction }
    public
      [Transactional]
      procedure Incassa(IdOrdine: Int); virtual;
    published
      property Ordini: TOrdineDao …;  property Giacenze: TGiacenzaDao …;
    end;

The rules are those of `InTransaction`: it opens, runs, commits; on an exception it rolls back and
re-raises it (a database error becomes `EPspDataError` or `EPspDuplicateKey`, one of the site passes as
it is); called inside a transaction that is already open it **joins that one**, and if it fails that one
can no longer be committed. The generic DAO writes what is missing before the commit, as at the end of
`InTransaction`. The database is the DAO's (for `TPspEntityDao` the one of its class; another DAO can
name it by overriding `TransactionDatabase`), and for a service the only database of the site: with
several databases, or none, the method fails and says so.

In parentheses, separated by a comma, the options:

| Option | What it does |
|---|---|
| `[Transactional('read-only')]` | the transaction is **read-only**: a write is refused (`EPspDataError`: «la transazione aperta su … è di sola lettura») before it reaches the database, and the database refuses it too (`READ ONLY` on PostgreSQL, MySQL and MariaDB; `PRAGMA query_only` on SQLite). The generic DAO does not write in there: neither before a query nor at the commit, and what changed in the followed objects stays to be written (in Hibernate: `FlushMode.MANUAL`) |
| `[Transactional('requires-new')]` | a transaction **of its own**, which does not join the one in progress (Spring's `REQUIRES_NEW`): the existing one is set aside, the method works on another connection to the same database, commits or rolls back by itself, then the earlier one resumes. If the method fails the outer one is not marked: whoever receives the exception decides. Without a transaction around it, it is a transaction like the others. It is for what must stay even if the rest is rolled back (a log row, a counted attempt) |
| `[Transactional('db=archivio')]` | the database, by name: for a service of a site with several databases, or for a DAO that works on a database other than its own |

Called inside a transaction that is already open, a read-only method joins it as it is (if it writes, it
goes on writing: as in Spring); a writing method called inside a read-only one finds its writes refused.
An unknown option is a build error; a database that does not exist is one at the first call.

With `requires-new` the two transactions are **two clients of the database**, and they wait for each
other like two different requests:

- on **SQLite** whoever has written holds the file until the end of its transaction: if the outer one
  has already written, the new one cannot write (it waits two seconds, then it is refused). It works
  if the outer one has not touched the database yet, or if the new one only reads. An in-memory SQLite
  database has a single connection: there `requires-new` inside a transaction is an error;
- on PostgreSQL, MySQL and MariaDB both write, as long as not the same rows (the one that comes later
  waits for the one holding them: how long has not been measured);
- the generic DAO inside the new transaction has **objects of its own**: it does not see or write the
  ones followed outside, and the ones read inside are not followed outside (in Hibernate: a new
  session).

**How it works, and what follows.** Blaise has no proxies: the generator writes a subclass
(`TOrdineDao_Transactional`) that overrides every method with the attribute and calls it inside the
transaction, and that is what the site file creates for `<bean class="TOrdineDao">`. Therefore:

- **it only holds for the object the site file creates** (delivered in a `published` property). Created by hand (`TOrdineDao.Create(Db())`) the object is the class as written and
  the method would run without a transaction: this is why **the generator refuses** a site that creates
  by hand a class with `[Transactional]` methods (or one derived from it), in any of the units it reads.
  What the generator does not read (the program, the tests of the site) is not checked: there the rule
  is only written here;
- unlike Spring, **a call from inside the same object goes through the transaction** (the method is
  `virtual`: there is no proxy to bypass);
- a class that derives from it inherits the attribute, even when it overrides the method without
  repeating it;
- the class name of the object (`ClassName`) is the subclass's; `PspSiteClassName(Object)` gives the one
  written in the site (logs, messages and lookups of the engine use this).

These are build errors, with file, class and method: a method that is not `virtual`, is `private`,
`overload`, or has a parameter with a default value; the attribute on a class that is neither a DAO nor
a service (a controller, an object for the pages) or in front of something that is not a method; an
option that is not among those of the table. Parameters can be of any type, `var` and `out` too:
the heading is copied as it is, and the generated unit uses the same units as the unit of the class.
`InTransaction` stays, for a transaction around only part of a method.

## The generic DAO: `TPspEntityDao` (units `psporm`, `pspmapping`)

For the usual operations on a table no SQL is written: a class says which table it lives in, and its DAO
inherits find, list, save, update, delete. It is the base DAO that in Spring is built on top of Hibernate
(one DAO per entity); here the mapping is done by the engine.

    TCategoria = class(TPspBean)
    public
      procedure Mapping(Into: TPspMapping); override;
    published
      property Id: Int …; property Nome: string …; property PrezzoCent: Int …;
    end;

    procedure TCategoria.Mapping(Into: TPspMapping);
    begin
      Into.Table('categorie');
      Into.Database('bottega');          // the name of the database, one of those of --db
    end;

    TCategoriaDao = class(TPspEntityDao)
    protected
      function NewEntity: TPspBean; override;      // Result := TCategoria.Create();
    end;

The naming rule is the one of `MapRow` in reverse: every writable property (published, or `public`: further down) is a column,
`PrezzoCent` is `prezzo_cent`; the key is `Id`. A read-only property is computed and has no column.

| In the `Mapping` method | In the site file | What it says |
|---|---|---|
| `Table('categorie')` | `<entity class="TCategoria" table="categorie">` | the table; without it the class is not an entity |
| `Database('bottega')` | `db="bottega"` | the database |
| `Key('Codice')` | `key="Codice"` | the property that is the key, an integer or a text (below, "A text key"); without it, `Id` |
| `Column('Nome', 'titolo')` | `<column property="Nome" name="titolo"/>` | a column whose name is not the one of the rule |
| `EmptyIsNull('Sconto')` | `<column property="Sconto" empty-null="true"/>` | zero, empty text and false are written as NULL |
| `Skip('Nota')` | `<skip property="Nota"/>` | a property that is not in the table |

The two declarations add up like the rules of the forms: first the class, then the site file, which wins
where it says something else (a table is changed without recompiling).

| In the DAO | What it does |
|---|---|
| `Get(Key, Object)` | fills the object with the row; false, and the object stays as it is, if there is none |
| `Load(Key, Object)` | like `Get`, but the row must exist: otherwise `EPspNotFound` |
| `Exists(Key)`, `Count()` | whether it exists; how many there are |
| `FindAll(List)` | all of them, in key order, added to a `TList<TPspBean>` |
| `Save(Object)` | a new row; with the key at zero the database chooses it and the object receives it; returns the key |
| `Update(Object)` | writes all the columns of the row with that key; false if the row does not exist |
| `SaveOrUpdate(Object)` | `Save` if the key is zero or the row is missing, otherwise `Update` |
| `Delete(Key)` | false if the row was not there |

**A text key.** The key may be a `string` property: a code the program gives (the code of a
country), never the database; in Hibernate it is an assigned identifier. It is declared like any
key (`Key('Codice')`, `<id name="Codice"/>`), and the methods that take a key have a twin named
`…ByText`:

    Paese := TPaese(Paesi.FindByText('IT'));      // followed by the session; nil if it is not there
    Paesi.GetByText('FR', Altro);                 // detached, like Get

| With an integer | With a text |
|---|---|
| `Get`, `Load`, `Exists`, `Delete` | `GetByText`, `LoadByText`, `ExistsByText`, `DeleteByText` |
| `Find`, `Require` | `FindByText`, `RequireByText` |
| `Get('TClasse', 3)`, `Require` of the session | `GetByText('TClasse', 'IT')`, `RequireByText` |

Each kind of key refuses the methods of the other, naming the right one. `Save` and `Persist`
refuse an empty key and return 0 (there is no number to give). Everything else is the same:
searches by example, followed objects, `Flush`, links in both directions (the column of the link is
a text, and must be of the same kind as the key it points to), query language, schema
(`text primary key`; `varchar(190)` on MySQL). To know: `SaveOrUpdate` always tries the update
first (the key does not say whether the row is new); with a cascade a linked object with a text
key costs one read (it has its key before it has a row); MySQL and MariaDB compare texts without
looking at case, the session does: `'IT'` and `'it'` are one row there and two objects here.

Worth knowing:

- **NULL.** A Pascal property is never "null": a NULL column is read as zero or empty text, and `Update`
  would write it back that way. Where NULL matters (an offer price that is not there) declare
  `EmptyIsNull`. Dates do not need it: a date never assigned always goes as NULL.
- **No magic in the methods of this table.** Two `Get` give two detached objects; what changes in an
  object reaches the database only with `Update`; nothing loads by itself. Who wants the same object
  for the same row uses the session ("The session", further down). The errors are those of `TPspDao` (`EPspDuplicateKey` for a unique
  value already taken), and `InTransaction` works as for every DAO.
- **Names are not values.** Table and columns enter the text of the SQL, so only simple names are accepted
  (letters, digits, underscores); values are always parameters.
- **At startup** the server tries every class with a table against the real database, after the
  migrations (in Hibernate: `hbm2ddl.auto=validate`): a missing table, column or table in the middle of a
  many-to-many stops the startup, instead of an error for the first visitor. What is missing is said all
  together, one line each: «TProdotto: nella tabella prodotti della base «bottega» manca la colonna
  giacenza». It looks at names, not at types; what the database has in addition is not its business.
  (`--no-migrate` and `--migrate-status` skip the check.)
- A generic DAO may also have methods of its own with hand-written SQL: it is still a `TPspDao`.
- Not there yet: composite keys and inheritance (`doc/ROADMAP.md`).

### The session: the same row is the same object

Beside the usual methods, which give detached objects, the DAO has others that give objects **followed by
the entity session**: it is Hibernate's `Session`. Within a request the same row is the same object,
whichever DAO is asked.

    Utente := TUtente(Utenti.Require(Id));
    Stesso := TUtente(Utenti.Find(Id));          // Stesso = Utente: the row is not read again

| Hibernate | In the DAO | What it does |
|---|---|---|
| `session.get` | `Find(Key)` | the followed object of that row; `nil` if the row is not there |
| `session.load` | `Require(Key)` | like `Find`, but the row must be there: `EPspNotFound` |
| `criteria.list()` | `Query(Example, List)`, `QuerySome(Example, Skip, HowMany, List)`, `QueryFirst(Example)` | like `FindFiltered`, `FindSome`, `FindFirst`, but with followed objects; `QueryFirst` gives `nil` if there is none |
| `session.refresh` | `Refresh(Object)` | reads a followed object again from the database; false if the row is gone (and the object is no longer followed) |
| `session.evict` | `Evict(Object)` | the session no longer follows it |
| `session.contains` | `Contains(Object)` | whether it is the object the session follows for its row |
| `session.clear` | `Clear()` | the session forgets everything, of every class |
| `session.flush` | `Flush()` | writes what changed in the followed objects, of every class: one `update` per object, with the changed columns only; tells how many rows it wrote or removed |
| `session.persist` | `Persist(Object)` | a new row, at once (like `Save`: the object receives the key); from there the object is followed |
| `session.remove` | `Remove(Object)` | a followed object to remove: the row goes at the next `Flush`; from now `Find` no longer gives it |

To know:

- **How long it lives.** The session is attached to the data session of the request (or of one run of a
  background job): it is born at first use, all the DAOs of that request share it, and it ends with it.
  It never passes to another request: a `singleton` service does not keep followed objects.
- **A query does not read again what the session already follows**: a row already followed comes back
  with its object as it is now, even if it changed in the database. To read it again: `Refresh`.
- **`Find` can give `nil`**, and in Blaise using a `nil` crashes the program: check it, or call
  `Require`.
- **The linked ones.** `LoadReference` and `LoadChildren` on a followed object give it the objects the
  session follows: ten products of the same category receive the same `TCategoria` object, the one
  `Categorie.Find` would give. On detached objects each still gets its own copy.
- **Hand-written SQL does not go through the session**: after a written statement that changes a
  followed row, `Refresh` or `Evict`. An `update` or a `delete` of the query language instead makes the
  session forget by itself the objects of that table (`dao-mapping-and-queries.md`).
- The two ways live together: `Get`, `Load`, `FindFiltered`, `Save`, `Update` do not touch the session.

**Writing what changes.** Of every followed object the session remembers how it was when it read it. You
change the object, and the session does the writing:

    Utente := TUtente(Utenti.Require(Id));
    Utente.Ruolo := 'gestore';
    Utenti.Flush();                 // update utenti set ruolo = :… where id = :…

- **When it writes.** At two moments only: when `Flush()` is called, and at the end of
  `InTransaction`, right before the commit (if the work raises an exception nothing is written).
  **Never by itself at the end of a request**: a controller that copies a form into a followed object
  and then rejects it has written nothing. Who forgets `Flush` loses the change: with `--dev` the
  server says so in the logs (logger `psp.orm`, with class, key and properties).
- **Only the changed columns.** If the role changes the role is written: a column someone else changed
  meanwhile stays as it is. A value put back as it was is not a change. Nothing changed, no statement.
- **Inside `InTransaction` a query first writes what is missing** (`Query`, `QuerySome`,
  `QueryFirst`): so it finds what just changed, as in Hibernate. Outside a transaction it does not:
  there only `Flush` writes.
- **If the transaction is rolled back** the session forgets all its objects: what they say is no longer
  what the database has. Read them again.
- **Outside a transaction** `Flush` writes one object at a time: if the third fails the first two are
  written. For all or nothing: `InTransaction`.
- **The order**: first the changed rows, in the order the objects were followed, then the rows to
  remove, from the last followed to the first. `Persist` writes at once.
- **A row gone** while the object was changing: `Flush` raises `EPspNotFound`. The key of a followed
  object is not changed (`EPspMapping`).
- **Two requests on the same row**: the last to write wins, column by column, unless the class
  declares a version (below).

**The version: optimistic locking.** A class can declare an integer property that counts the writes
of the row: it is Hibernate's `@Version`.

    Into.Version('Versione');            { in the Mapping method; in the site file: <version name="Versione"/> }

Every write of the row (`Update`, `Flush`, `Remove`) asks the database that the row still has the
version that was read (`… where id = :k and versione = :read`) and moves it to the next. If someone
else wrote in the meantime, no row changes and the write raises `EPspStale`: nothing was written.

- **A detached object** (`Get`, `Load`, then `Update`) carries its version: the one in the object
  counts. It is the way of the web form: the version read goes into a hidden field, comes back with
  the submission, and is put back into the object before `Update`; whoever saves a form opened
  before the last change is refused. In the bottega: the form of a category
  (`TCategoriaDao.Aggiorna`, `admincategoriecontroller`).
- **A followed object** (`Find`, `Require`, `Query`, then `Flush`) has the version the session
  read: a number written by hand into the property is ignored and overwritten at the next write, as
  in Hibernate.
- `Remove` asks for the version; a row already gone is not an error. `Delete(key)`, which has no
  object, does not ask.
- A row that is not there is still `False` for `Update` and `EPspNotFound` for `Flush`: `EPspStale`
  means it is there, with another version.
- A new row starts with the version the object has (zero); the column is an integer, never NULL.

**Many to many.** A list of objects of another class, when who goes with whom is in the rows of a table
in the middle that has no class: it is Hibernate's `many-to-many`.

    Into.ManyToMany('Etichette', 'prodotti_etichette', 'prodotto_id', 'etichetta_id', 'Nome');

    <many-to-many property="Etichette" through="prodotti_etichette" own="prodotto_id" other="etichetta_id" order="Nome"/>

`through` is the table in the middle, `own` its column with the key of this class, `other` the one with
the key of the other, `order` (if needed) the property of the other class that orders the list.

- **Reading**: `LoadChildren(Object, 'Etichette')`, or `LoadChildrenOf` for a list of objects in one
  read. With followed objects the same tag is the same object in every list.
- **Writing**: for a followed object whose list the session knows (loaded with `LoadChildren`, or of
  an object just created with `Persist`), `Flush` and the end of `InTransaction` add a row to the
  table in the middle for each item that entered the list and remove one for each item that left.
  A list never loaded is not touched.
- **The items are never written** (there is no cascade here, and declaring one is an error): an item
  that has no row yet must be saved first (`Persist`), otherwise `Flush` refuses it.
- Removing the object (`Remove`) removes its rows in the middle, not the items; removing an item does
  not remove the rows that name it.
- Criteria, order and `Fetch` do not go through a list. They go through one or more linked objects (`'Categoria.Nome'`) with an
  `inner join`, like the query language: a row with no linked object vanishes, unless the example says
  `LeftJoin('Categoria')`. `Fetch` by itself drops no row ([dao-mapping-and-queries.md](dao-mapping-and-queries.md), "Links and `join`").

In the bottega: the tags of a product (`TSchedaTecnica.Etichette`, `TSchedaTecnicaDao.ScriviEtichette`:
the DAO changes the list and nothing else).

**Loading a link when it is needed: `Need`.** Hibernate loads a lazy link the moment the program
touches it, with a fake object in place of the real one (the proxy). Blaise has no proxies: the
program says it.

    Prodotti.Query(nil, Elenco);                  { followed objects, no link loaded }
    for Indice := 0 to Elenco.Count - 1 do
    begin
      Prodotti.Need(Elenco[Indice], 'Categoria'); { one read at the first turn, none after }
      …
    end;

- The link is loaded only if it is not there yet: `Need` returns for how many objects it loaded,
  0 if there was nothing to do.
- The objects that came from the same search (`Query`, `QuerySome`) are loaded together, with one
  read: asked inside a loop it does not cost a read per object (Hibernate's `@BatchSize`, without
  the number).
- The session remembers what `Need` loaded: a link found empty is not read again in the same
  request. A list loaded with `LoadChildren`, or filled by the program, counts as present.
- It works for a linked object, a list of children and a many-to-many list; only for followed
  objects (for the others there are `LoadReference` and `LoadChildren`).

In the bottega: `TSchedaTecnicaDao` loads the features and the tags of a product this way.

**Cascade: writing the linked ones too.** A link declared with `cascade` says that what the session
writes of an object it also writes of its linked ones. It is Hibernate's `cascade`.

| In the class (`Mapping`) | In the site file | What it does |
|---|---|---|
| `Into.Cascade('Righe', 'save')` | `<children … cascade="save"/>` | the items of the list receive the key of the object; new ones are born, changed ones are written |
| `Into.Cascade('Righe', 'all')` | `<children … cascade="all"/>` | in addition: when the object is removed (`Remove`) the rows of the list go, all of them, even never loaded |
| `Into.DeleteOrphans('Righe')` | `<children … cascade="…" orphans="delete"/>` | an item taken out of the list is a row to remove |
| `Into.Cascade('Categoria', 'save')` | `<reference … cascade="save"/>` | the linked object that has no row yet is born, and its key goes into the link (`CategoriaId`) |

    Ordine := TOrdine.Create();
    Ordine.Righe := TList<TRiga>.Create();
    Ordine.Righe.Add(Riga);                 // the session sets Riga.OrdineId
    Ordini.Persist(Ordine);                 // the order is born, and so are the rows

    Ordine := TOrdine(Ordini.Require(Id));
    Ordini.LoadChildren(Ordine, 'Righe');
    Ordine.Righe.Delete(0);                 // with orphans="delete": the row goes
    Ordine.Righe[0].Quanti := 3;
    Ordini.Flush();

- **A list must be loaded before changing it** (`LoadChildren`): the session writes a list only if it
  knows what is in the database, that is if it loaded it or if the object was born with `Persist`. A
  list empty because never loaded is not an emptied list: nothing goes.
- **A detached object put in a list** (read with `Get`, or come from a form with its key) is rewritten
  whole and from there is followed. With a zero key it is a new row.
- **`Reference`**: the linked object gives its key to the link at every `Flush` (changing
  `Prodotto.Categoria` changes `CategoriaId`); if it is `nil` the link stays as it is. For a
  `Reference` the cascade is only `save`: removing a row does not remove the one it points to.
- Without `cascade` nothing changes: the linked ones are written each with its own DAO.

**Links the pages do not see.** An object or a list of site objects in the `public` section (instead of
`published`) is declared as a link in the same way: who stores the object sees it, not the pages,
`PspJsonOf`, the forms, the JSON of requests. It holds between plain objects (not for the properties
through which the site file injects DAOs and services).
