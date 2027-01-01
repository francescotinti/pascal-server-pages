# The generic DAO: mapping, searches, queries, schema

**English** · [Italiano](../../oggetti/dao-mappatura-e-query.md)

Part of [`OBJECTS.md`](../OBJECTS.md).

## Stored but not shown: the `public` properties

A `published` property is a column **and** is seen by pages, JSON and forms. A property of the `public`
section with `read` and `write` is a column and nothing else: only who stores the object reads and
writes it (the generic DAO, `MapRow`). It is the place for the hash of a password, a version number, a
housekeeping date. In Hibernate it is a persistent private field with `@JsonIgnore`; here the section
the property is declared in makes the split.

    TConto = class(TPspBean)
    public
      procedure Mapping(Into: TPspMapping); override;
      property Impronta: string read FImpronta write FImpronta;   // stored, never shown
    published
      property Id: Int read FId write FId;                        // stored and shown
      property Titolare: string read FTitolare write FTitolare;
    end;

For the table the two kinds are the same: same naming rule, same declarations, and they count in the
example, in the criteria (`WhereText('Impronta', …)`) and in the order. They are not seen by pages,
`PspJsonOf`, `TPspForm.CopyTo`, the JSON body of a request, the arguments of the actions. Types: those
of the columns (integers, `Boolean`, `string`, `Float64`, the dates); a `public` property that is
read-only, indexed, or of another type is not stored and gives no error. A `property` is needed: a
`private` field alone is not stored (Blaise has no reflection: the access is written by the generator,
which reads the declarations).

**Only what is listed.** By default every writable property is a column (the JPA rule). With
`Into.OnlyListed()`, or `auto="false"` in the site file, the rule of Hibernate's `hbm.xml` files
holds: only the key and the listed properties are columns, and a property added tomorrow to the class
does not become a column by itself. In the site file the list is written with Hibernate's names:

    <entity class="TConto" table="conti" db="bottega" auto="false">
      <id name="Id" column="id"/>
      <property name="Titolare"/>
      <property name="Impronta" column="hash"/>
      <property name="Scadenza" empty-null="true"/>
    </entity>

| In the `Mapping` method | In the site file | What it says |
|---|---|---|
| `OnlyListed()` | `auto="false"` | only the key and the listed properties are columns |
| `Key('Id')` and `Column('Id', 'id')` | `<id name="Id" [column="id"]/>` | the key and its column |
| `Version('Versione')` | `<version name="Versione" [column="versione"]/>` | the property that counts the writes of the row (optimistic locking) |
| `ReadOnly()` | `mutable="false"` on `<entity>` | the class is only read: `Save`, `Update`, `Delete`, `Persist`, `Remove` are refused (`EPspMapping`) and the session does not write what changes in one of its objects. For a class that shows a part of a table (in the bottega `TProdottoInVendita`, the products as the shop sees them) or a view |
| `BooleanAs('Attivo', 'S', 'N')` | `<property name="Attivo" true="S" false="N"/>` | a Boolean stored as two texts: written, read, searched (`WhereBoolean`, the sample object) and counted as a Boolean; a text that is neither reads as false |
| `Column('Titolare')`, `Column('Impronta', 'hash')` | `<property name="Impronta" [column="hash"] [empty-null="true"]/>` | lists a property; without `column` the column has the name of the rule |

`<property>` and `<column>` say the same thing (what is called `name` changes): the first is for who
comes from Hibernate, and is the only one that also has `true`/`false`, `enum` and what the schema needs
(`length`, `not-null`, `unique`: below, "Lengths and constraints").

## Enumerations and converters

A property may be of an **enumerated type** declared in a unit of the site (`TNome = (uno, due)` or,
with display names, `TNome = enum uno = ('Uno'), due = ('Due') end`). For pages, JSON, forms and
tables it is the **name** of its value, a text: it is read like that and assigned like that
(whatever the case; a name that is not there is an error that says class and property). The same
holds for the result and the parameters of methods, not for the arguments of actions.

    TStatoOrdine = enum
      soPagato = ('pagato'),
      soSpedito = ('spedito')
    end;
    …
    property Stato: TStatoOrdine read FStato write FStato;      // in the view: <%= Ordine.Stato %> → pagato

In the table the generic DAO stores the name, in a text column; the number of the value, in an
integer column, if asked:

| In the `Mapping` method | In the site file | What it says |
|---|---|---|
| (nothing), `EnumByName('Stato')` | `<property name="Stato" enum="name"/>` | the name of the value (JPA's `@Enumerated(STRING)`) |
| `EnumByNumber('Urgenza')` | `<property name="Urgenza" enum="number"/>` | its number (`ORDINAL`): changing the order of the values changes the meaning of the rows |
| `Convert('PesoG', TGrammiInChili.Create())` | — | a converter between the property and a column of another type (`AttributeConverter`): a class that derives from `TOrmConverter` (unit `pasbernate.meta` of the library) |

To know:

- **Conditions and queries are written with the values of the column**: `WhereText('Stato', pcEqual,
  'spedito')`, `o.Stato = 'spedito'`, `WhereInteger('Urgenza', pcEqual, 2)`. The schema
  (`PspSchemaScript`) has the type of the column.
- **By name, the display name is also the stored value** (in JPA with `STRING` the database holds the
  constant's name and the label is free; here they are the same thing). Rewording the text of a value,
  or removing a value, leaves rows in the table that match nothing, and a single one stops the read of
  the whole list: do it only together with a migration that updates the rows. Before making an
  existing column enumerated: `select distinct` on that column.
- A NULL column reads as the first value; in a search by example the first value does not count
  (like zero); a text of the table that is no name of the type stops the read with an error.
- The unit written by the generator asks for the names (`TNome.NameOf`, `TryFromName`); a unit of
  the site can ask for them in the same way.

## Computed properties: `Formula`

A property the database computes at every read, with no column of its own: Hibernate's `@Formula`
(`<formula>` in hbm files). It serves what today forces hand-written SQL: a price that depends on the
day, a total, a discount.

    Into.Formula('PrezzoAttuale', 'case when :oggi between {alias}.offerta_dal and {alias}.offerta_al '
      + 'then {alias}.prezzo_offerta else {alias}.prezzo end');

    <entity class="TProdotto" …>
      <formula property="PrezzoAttuale">case when :oggi between {alias}.offerta_dal and {alias}.offerta_al
        then {alias}.prezzo_offerta else {alias}.prezzo end</formula>
    </entity>

    Prodotti.FormulaDate('oggi', Oggi());        { once, for the whole request }
    Prodotti.CreateQuery('from TProdotto p where p.PrezzoAttuale < 1000 order by p.PrezzoAttuale').List(Trovati);

- **It is read with every row**, however the row is reached (`Load`, `Find`, a search, a query, a linked
  object or list), and it is used wherever a property is: criteria, orders, `SumOf`, the query language.
- **It is never written**: a value put in the object is ignored by `Save`, `Update` and the session;
  for the schema (`--schema`, the comparison at startup) it is not a column.
- **The text is SQL**, for the database of the site. The columns of the class's table are written
  `{alias}.column`: the ORM puts the right name in front, also when the class is reached through a
  `join`. An apostrophe in the text is refused by the engine as in any statement: a fixed text goes in a parameter.
- **The parameters** (`:oggi`) take the value given with `FormulaInteger`, `FormulaText`, `FormulaDate`
  on any DAO or on the session: it holds for every DAO of the same request. A read that meets a formula
  whose parameter has no value is an error that names the parameter.
- The key, the version and the column of a link cannot be formulas.

## A fixed filter on the class: `Where`

A condition every read of the class carries: Hibernate's `@Where` (`where="…"` on `<class>` in hbm
files).

    Into.Where('InVendita = true');

    <entity class="TProdotto" …>
      <where>InVendita = true and PrezzoAttuale &gt;= :minimo</where>
    </entity>

- **The rows it leaves out do not exist for the class**, however they are reached: by key (`Load`,
  `Find`, `Exists`: "not found"), in searches, counts and queries, as a linked object (it reads as
  none), as an item of a list, in `size()` and `is empty`.
- **It does not touch what is written**: a row the class will not find can be saved and updated.
- **Two classes on the same table**, one with the filter and one without, see the part and the whole:
  the shop and the administration.
- **It is written in the query language**, on the properties of the class alone (computed ones too;
  not through links), and **it is checked at startup**: a name that does not exist stops the server
  with the text and the column. A value is a whole number, `true` or `false`; anything else is a
  parameter (`:minimo`), given once per request like those of the formulas (`FormulaInteger('minimo', …)`).

## Query by example: `TPspExample`

Fill an object of the class with what you are looking for and hand it to the DAO: it is the `findFiltered`
of the base DAO of Spring with Hibernate. The properties of the example that have a value become
conditions, all to be met.

    Cercato := TProdotto.Create();
    Cercato.Nome := QueryString('q');                 // '' = does not count
    Cercato.CategoriaId := Categoria;                 // 0 = does not count
    Esempio := TPspExample.Create(Cercato).Contains().IgnoreCase().OrderBy('Nome');
    Prodotti.FindForTable(Esempio, Tabella, Trovati);   // the page the table is showing

**Zero, empty text, false and a date never assigned mean "this property does not count"**: Pascal has no
"null" to say it. To look for exactly zero or false add a criterion. Times (`TTime`) and instants never act
as an example. If the example has the key, only the key counts.

| On the example | What it does |
|---|---|
| `Contains()`, `StartsWith()` | the texts of the example are looked for inside the column, or at its start, instead of equal. The signs `%` and `_` are letters like the others |
| `IgnoreCase()` | texts are compared ignoring case. Without it the database decides: MySQL ignores case by itself, SQLite and PostgreSQL do not. In SQLite `lower` only knows unaccented letters |
| `Exclude('Prezzo')` | a property of the example that must not act as a condition |
| `WhereInteger`, `WhereText`, `WhereFloat`, `WhereDate`, `WhereDateTime` `(Property, Compare, Value)` | one more criterion; the comparison is `pcEqual`, `pcNotEqual`, `pcLess`, `pcLessOrEqual`, `pcGreater`, `pcGreaterOrEqual`, and for texts `pcContains`, `pcStartsWith` |
| `WhereBoolean(Property, Value)`, `WhereNull(Property)`, `WhereNotNull(Property)` | yes or no; NULL column or not |
| `OrderBy('Nome')`, `OrderByDescending('Prezzo')` | the order; more calls, more sort keys. The key of the table always goes last, so that pages do not swap rows |
| `'Categoria.Nome'` in place of a property | in a criterion (`WhereText('Categoria.Nome', pcEqual, 'Tè')`) or in the order (`OrderBy('Categoria.Nome')`): the property of a linked object (`Reference`), several steps too (`'Categoria.Reparto.Nome'`), not through a list. The linked table is joined with an `inner join`, as in Hibernate and in the query language: a row with no linked object disappears, even if the name is only in the order or in a group of `AnyOf`. `'Categoria.Id'`, and `'Categoria'` alone (the key: `WhereNull('Categoria')`, which finds NULL and not zero: `EmptyIsNull`), look at the column of the link and drop nothing. The whole rule: ["Links and `join`"](#links-and-join) |
| `LeftJoin('Categoria')` | the rows with no such linked object stay, and what it would have is NULL: `LeftJoin('Categoria').WhereNull('Categoria.Nome')` finds them. It holds for every name of the example that goes through the link (criteria, groups, order, `CountBy`, `SumOf`), wherever it is written. It goes on the example, not on the group given to `AnyOf`. By itself it reads nothing: to have the object too, `LeftJoin('Categoria').Fetch('Categoria')`. It is Hibernate's `JoinType.LEFT` |
| `Fetch('Categoria')` | each row found comes with its linked object (`Reference`), read in the same statement: Hibernate's "join fetch", in place of `LoadReferences` after the search. Measured on 2026-12-26 with the database on the same machine: on the first pages of a list it is 15 to 30% quicker than the two reads; on far pages (a large `offset`) it is slower, because the join is done for the skipped rows too; on a whole list the two ways are about the same. A row with no linked object stays, with the property empty; but with a criterion or an order through the same link there is one join, the inner one: `Fetch('Categoria').OrderBy('Categoria.Nome')` drops the rows without it (`LeftJoin('Categoria')` is needed too). With `FindFiltered` each row has an object of its own; with `Query` (the session) the rows of the same linked object receive the same object. A list (`Children`) is not read this way: `LoadChildrenOf` |
| `AnyOf(TPspExample.Create(nil).WhereText(…).WhereText(…))` | "or": one of the criteria of the group is enough; the whole group is one more condition, in "and" with the others (`(a or b) and c`). More groups, more conditions. The group carries criteria only (through a link too) and its own `IgnoreCase`; an empty one adds nothing. Hibernate's `disjunction` |

`TPspExample.Create(nil)` is an example without an object: only the criteria count. The methods return the
example, to write them in a row.

| In the DAO | What it does |
|---|---|
| `FindFiltered(Example, List)` | the rows that resemble the example, in its order (`nil`: all) |
| `FindSome(Example, ToSkip, HowMany, List)` | the same, in pieces |
| `FindFirst(Example, Object)` | the first one into the object; false, and the object stays as it is, if there is none |
| `CountFiltered(Example)` | how many rows `FindFiltered` gives for the same example: an order through a link, without `LeftJoin`, drops rows from the count too |
| `CountBy(Example, 'Categoria.Nome', Counts)` | how many rows for each value of a property (through a link too), without reading them: `Counts` is a `TList<TPspCount>`, each entry with `Text()` (the value as text), `Count` and `IsNull` (the rows with no value: they come first). It is a `group by`. Through a link a row with no linked object is not counted, unless there is `LeftJoin('Categoria')` |
| `SumOf(Example, 'PrezzoCent')`, `SumFloatOf(Example, 'Peso')` | the sum of an integer property, or of any number; zero when there is no row |
| `FindForTable(Example, Table, List)` | a page for a `TPspTable` that has already read the request (`ReadRequest`): writes `Total` into the table, orders by the column chosen by the viewer (the name of the table column is that of a property: `AddColumn('nome', …)`) and then as the example says, takes the rows of the page. The total is that of the rows the list gives in that order (in the library `CountSorted`, the count of `FindSorted`): if the column goes through a link, a row with no linked object is neither in the list nor in the total, unless there is `LeftJoin` |
| `DefaultOrder(Into)` (to override) | the order of a search that does not ask for one: `Into.OrderBy('Nome')`; without it, the key. Through a link it drops rows as well: `Into.LeftJoin('Categoria').OrderBy('Categoria.Nome')` does not (there `LeftJoin` holds for that order only, not for the criteria of who searches) |
| `SortProperty(Column)` (to override) | for `FindForTable`: the property that orders the rows when the viewer picks that column of the table. Without it, the name of the column is that of the property; override it when the column shows something else, for instance a linked object: `'categoria'` becomes `'CategoriaLegata.Nome'` (in the bottega: `TProdottoDao`, with `LeftJoin('CategoriaLegata')` on the example so that the products with no category stay) |

A property name the class does not have, or a criterion with a value of another type, is a mistake of the
writer (`EPspMapping`) reported at the first search. Property names never enter the SQL: they become the
name of the declared column, or they are refused.

## Associations: a linked object, a list of linked objects

A published property that is another object of the site, or a `TList` of them, can be a link between two
tables. The mapping only says how the link is made; **the DAO loads it, when asked**: reading a product
does not read its category (in Hibernate it would be a `@ManyToOne` that never loads by itself, neither
at once nor on first use).

    TProdotto = class(TPspBean) …
      property CategoriaId: Int …;                       // the column categoria_id
      property Categoria: TCategoria …;                  // the linked object
      property Caratteristiche: TList<TCaratteristica> …;
    end;

    procedure TProdotto.Mapping(Into: TPspMapping);
    begin
      Into.Table('prodotti');
      Into.Database('bottega');
      Into.Reference('Categoria', 'CategoriaId');                    // many to one
      Into.Children('Caratteristiche', 'ProdottoId', 'Ordine');      // one to many, in that order
    end;

    Prodotti.Load(Id, Prodotto);
    Prodotti.LoadReference(Prodotto, 'Categoria');
    Prodotti.LoadChildren(Prodotto, 'Caratteristiche');

| In the mapping | In the site file | What it says |
|---|---|---|
| `Reference('Categoria', 'CategoriaId')` | `<reference property="Categoria" by="CategoriaId"/>` | many to one: the object is the row of the other class whose key is in `CategoriaId` of this one |
| `Children('Righe', 'OrdineId', 'Riga')` | `<children property="Righe" by="OrdineId" order="Riga"/>` | one to many: the list is the rows of the other class that have the key of this one in `OrdineId`; the order (optional) is a property of the other class, then its key |

| In the DAO | What it does |
|---|---|
| `LoadReference(Object, 'Categoria')` | fills the property; false, and the property stays empty, if the link is zero or the row does not exist |
| `LoadReferences(List, 'Categoria')` | the same for a whole list **with a single read**, not one per row (the "N+1 problem"); every object receives a copy of its own |
| `LoadChildren(Object, 'Righe')` | fills the list, which must be empty; returns how many |
| `LoadChildrenOf(List, 'Righe')` | the same for a whole list, with a single read |

Worth knowing: the other class must have its own table (its `Mapping`); the two properties (object or list)
need `write`; saving an object does not save its linked ones (each with its DAO, inside `InTransaction` if
they must go together); a linked object appears in `PspJsonOf` like every object property. Criteria and
order cross a linked object with the name `Link.Property` (`'Categoria.Nome'`, above); the sample object does not. At startup the links are checked
with the classes.

## The query language: `CreateQuery`

For the searches an example cannot express there is a language in the manner of HQL, Hibernate's
language: it speaks of **classes and properties**, not tables and columns, and the ORM writes the SQL
for the database in use. Whoever knows HQL can start from the table "In HQL and here", at the end of this
section.

    Prodotti.CreateQuery('from TProdotto p where p.CategoriaLegata.Nome = :nome and p.Prezzo < :tetto order by p.Nome')
      .SetText('nome', 'Giardino').SetInteger('tetto', 5000).SetMax(20).List(Trovati);

### The form, the values, the reading

- **The form**: `[select …] from Class [alias] [join …] [where …] [group by …] [having …] [order by …]
  [limit …] [offset …]`; `select` can also be at the end, before `order by`. From the DAO the (first)
  class is its own, from the session any class. The words of the language are English; case does not
  matter, not even in the names of classes and properties. `/* a comment */` can be wherever a space can.
- **Values** enter as named parameters (`:nome`), with `SetText`, `SetInteger`, `SetFloat`,
  `SetBoolean`, `SetDate`, `SetTime`, `SetDateTime`, `SetInstant`. A quoted text or a number written
  in the query is accepted, and is bound as a parameter too: a value never reaches the SQL.
- **A list as a parameter**, only after `in`: `p.id in :numeri`, with `SetIntegers` (a `TList<Int>`) or
  `SetTexts` (a `TList<String>`); the values are copied. With an empty list `in` finds nothing and
  `not in` finds everything. Each value is a parameter of the statement, so every length is another
  statement (and takes a place among those kept prepared): fine for a page of numbers; for hundreds of
  values better a subquery, or the list in pieces (on SQLite, measured by the library on 2027-01-01, 100
  values cost 1 ms, 1,000 cost 0.3 s).
- **No value**: `SetNull('nome')`. No comparison finds it, `:nome is null` does: it is the optional
  condition `(:nome is null or p.Nome = :nome)`.
- **Reading**: `List(Into)`, `First` (nil if none), `Count`; for pages `SetFirst` and `SetMax`, or
  `limit 10 offset 20` in the text, or `offset 20 rows fetch next 10 rows only` (the former win, if both are there). `Count` ignores order and
  pages. The objects are followed by the session, like those of `Query`.

### Conditions and functions

- `= <> != < <= > >=`, `[not] in (…)`, `[not] between … and …`, `is [not] null`, `and`, `or`, `not`,
  parentheses.
- **`is [not] distinct from`**: like `<>` and `=`, but NULL is a value like the others and the answer is always true
  or false: `p.CategoriaId is distinct from :categoria` finds the products with no category too.
- **Several values together** (a tuple): `(p.CategoriaId, p.Prezzo) = (3, 500)`, also with `<>`, `<`, `<=`, `>`, `>=` (the
  first that differ decide) and `is [not] distinct from`; `(…) in ((1, 10), (3, 40))`; with a subquery that selects
  as many, `(p.CategoriaId, p.Prezzo) in (select x.CategoriaId, max(x.Prezzo) from TProdotto x group by
  x.CategoriaId)`: the dearest product of each category. With `any` only `=`, with `all` only `<>`. A tuple is not
  a value: it does not go in `select`, nor before `is null`.
- **A Boolean is a condition by itself**: `where p.InVendita and not p.Promozione`; `is [not] true` and
  `is [not] false` answer for a row with no value too.
- **Texts**: `[not] like`, with `escape '!'` to look for a `%` or a `_`; `like` looks at letter case as the
  database does (PostgreSQL tells them apart, the others do not), `ilike` never looks at it. `||` joins two
  texts on every database.
- **Numbers**: `+ - * /`, `%` the remainder of whole numbers. **Between two whole numbers `/` gives a whole number
  on every database**, cutting the decimals: `3 / 2` is 1 on MySQL and MariaDB too (which by themselves
  would give 1.5). To have them: `p.Prezzo / 100.0`.
- **`case`** in its two forms, wherever a value can be: `case when p.Giacenza = 0 then 'finito' else 'c''è'
  end`, `case p.Giacenza when 0 then … else … end`.
- **The functions** (positions in a text count from 1; names and types are checked before touching the database):

| Functions | To know |
|---|---|
| `lower`, `upper`, `length`, `concat`, `substring(t, start, length)`, `left`, `right`, `locate(pattern, t)`, `position(pattern in t)`, `replace`, `trim([leading \| trailing \| both] ['x'] from t)`, `pad(t with 10 leading '0')`, `repeat` | on SQLite `lower` and `upper` know only the letters without an accent |
| `coalesce`, `ifnull`, `nullif`, `least`, `greatest` | `least` and `greatest` give NULL if one of the values is |
| `abs`, `sign`, `mod`, `sqrt`, `power`, `floor`, `ceiling`, `round(n [, places])` | a half goes away from zero |
| `cast(x as Type)`, `str(x)` | `String`, `Integer`, `Double`, `Date`, `Time`, `DateTime`; to a whole number the decimals are cut |
| `year`, `month`, `day`, `hour`, `minute`, `second`, `extract(year from d)` | whole numbers; of an instant, in universal time |
| `local date`, `local time`, `local datetime`, `instant`, `current_date`… | the clock of the program, sent as a value: the same moment for the whole query, on every database |
| `size(s.Etichette)` | how many items a list has |

  A date and a date with time are not compared with each other: give a parameter of the same type, or
  `cast(o.Creato as Date)`. Where the databases still give different results (a division by zero, a text
  that is not a number in `cast`…) the README of the library says so.

### Links and `join`

> **Change of behaviour, 2027-01-01: a dotted path is an `inner join`, as in Hibernate.** The rule is one, for the
> query language and for the criteria of the DAO. Before it was a `left join`, and a product with no category stayed
> among the results; now it vanishes, wherever the path is written.
>
> In a criterion already written look for `Where…('Categoria.Nome', …)` (`WhereNull` too, and inside `AnyOf`),
> `OrderBy('Categoria.Nome')`, the order of `DefaultOrder`, a column of `SortProperty`, `CountBy`, `SumOf`. **To keep the
> rows**: `LeftJoin('Categoria')` on the example.
>
> In a query already written look for these forms:
>
> - `p.Categoria.Nome is null`: it no longer finds who has no category (`p.Categoria is null` does);
> - a path in a branch of an `or`, inside `not`, `<>`, `not in`, `coalesce`, `case`, or in
>   `(:nome is null or p.Categoria.Nome = :nome)`: the row is lost even if the other branch is true;
> - `order by p.Categoria.Nome`, even alone; `group by` and `count(*)` in a query that names a path;
> - `select p.Categoria`, `select p.Categoria.Nome`: no row, where there was `nil` before;
> - `left join [fetch] p.Categoria` with `p.Categoria.Nome` elsewhere: the path is a second join, and the row is lost;
> - `update` and `delete` with a path in `set` or in `where`: those rows are not touched.
>
> **To keep the rows** in a query write the join and use its alias: `from TProdotto p left join p.Categoria c where
> c.Nome = :nome or p.Giacenza = 0 order by c.Nome`.

- **A dotted path** crosses a linked object, more than one too (`p.Categoria.Nome`). It is an **`inner join`**
  ("Implicit joins are always treated as inner joins", HQL guide 7.4.18, §3.2.7): every object crossed must be
  there, and several paths on the same link are a single join.
- **These make no join, and the row stays**: the key (`p.Categoria.id`), `p.Categoria is null`, `p.Categoria =
  :categoria`, `order by p.Categoria`, `count(p.Categoria)`. They look at the column of the link, not at the table of the category.
- **The criteria of the DAO follow the same rule**: `WhereText('Categoria.Nome', …)`, `OrderBy('Categoria.Nome')`, `AnyOf`,
  `CountBy`, `SumOf` drop the rows with no linked object; `LeftJoin('Categoria')` keeps them, as the written `left join` does
  here. `LeftJoin('Categoria.Reparto')` keeps who has no category and who has a category with no department. `Fetch` by
  itself drops no row (in Hibernate `root.fetch` is an inner one, unless it is told `JoinType.LEFT`), and the
  object of the example never joins: only its columns count.
- **`join` written out**: `[inner|left|right] join p.Link alias [with|on condition]`, on a linked object, a
  list, a many-to-many; the condition can go through other links (`left join r.Articoli a with
  a.Reparto.Nome = :nome`). On a list it gives a row per item: to avoid duplicates `select distinct s from
  TSchedaTecnica s join s.Etichette e where e.Nome like 'r%'`. With `select distinct` the order is by
  what each object has only once: `order by e.Nome` is refused there (a sheet has several tags); write
  `select s … group by s order by min(e.Nome)`. Without a join: `s.Etichette is empty`, `is not empty`,
  `size(s.Etichette) >= 2`.
- **Several classes with no link**: `from TProdotto p, TCategoria c where p.Categoria = c`, `cross join`, and
  `join TClass x on condition`. They are in the same database, and the fixed filter of each one applies.
- **`join fetch`**: `from TProdotto p join fetch p.CategoriaLegata` brings the category in the same
  read. On a list (`from TSchedaTecnica s left join fetch s.Voci`) the list arrives with a second
  read, one for all the objects found: each object appears once and pages are whole. It is for a
  query that gives the objects of its class, and takes no condition: it would leave empty a link that is there.
- **Objects compared as objects**, that is by key: `p.Categoria = c`, `p.Categoria = :categoria` (the
  parameter is the key: `SetInteger`, `SetText`), `c in (select p.Categoria from TProdotto p)`,
  `p.Categoria is null`; two objects of different tables are refused. `e member of p.Etichette` and `e in
  elements(p.Etichette)` say that the object (or the key given as a parameter) is one of the list;
  `exists elements(p.Etichette)` is `p.Etichette is not empty`. `max(elements(p.Etichette))` and `min(…)` are the highest
  and the lowest key of the list; `:numero >= all(elements(p.Etichette))` and `any(elements(…))` compare with the keys
  of all.

### Subqueries

A query between parentheses inside a condition (`where`, `having`, `with`) or among the values of `select`,
about any class of the same database.

- Its rows: `c.id in (select p.Categoria.id from TProdotto p where p.Prezzo > 5000)`, `not in`. Whether
  there are any: `exists (from TProdotto p where p.Categoria.id = c.id)`, `not exists`. One value, compared
  like a column: `p.Prezzo = (select max(x.Prezzo) from TProdotto x where x.Categoria.id =
  p.Categoria.id)`. Among the values: `select c.Nome, (select count(*) from TProdotto p where p.Categoria.id
  = c.id) from TCategoria c`.
- Every row or some row: `p.Prezzo >= all (select x.Prezzo from TProdotto x)`, `:prezzo = any (select …)`;
  `every` is `all`, `some` is `any`. SQLite does not have them: there the query becomes an `exists` around the
  subquery, with the same rows (also under a `not` with a NULL in the subquery: tested on the four databases).
- Inside, the aliases of the queries around it can be named (a name used twice belongs to the nearest), and
  joins, `group by`, `having`, parameters and other subqueries are allowed; `join fetch` is not.
  Used as a value it selects exactly one value.
- **With its own order and limit**: `p.id in (select x.id from TProdotto x order by x.Prezzo desc limit 2)`, with
  `offset` too. An order with no limit is not written (but the objects its paths cross must be there). On MySQL and MariaDB a subquery with a limit
  after `in`, `all` or `any` cannot name the query around it: the error says so; on the other databases it can, and
  `exists` and `= (select … limit 1)` can everywhere.
- **From a link of the query around it**, a list or an object: `select c.Nome, (select sum(p.Giacenza) from c.Prodotti p)
  from TCategoria c`.
- **What they cost** (measured on 2026-12-31 on 300 and 6 000 rows, four databases; the table is in
  `HISTORY.md` and in the README of the library): the forms of the same question (`in`, `exists`, `= any`, a
  join with `distinct`) cost the same, choose the one that reads best; `is empty` and `not exists` rather
  than `size() = 0`; reading two values instead of the objects costs a fifth; a correlated subquery runs
  once for each row around it, so it wants the index on the column of the link and up-to-date statistics
  (`analyze` after a big load: on MySQL the measured difference is from 2.9 seconds to 71 ms). Each
  subquery adds 10–60 µs to the query.

### Several queries together: `union`, `intersect`, `except`

    Prodotti.CreateQuery('select p.Nome as nome from TProdotto p where p.Prezzo > :tetto '
      + 'union select c.Nome from TCategoria c order by nome limit 20').SetInteger('tetto', 5000).Rows(Righe);

- `union` gives each row once, `union all` all of them, `intersect` those in common, `except` those of the first that are
  not in the second. They select as many values as the first, each of the same type (whole numbers and numbers with
  decimals go together), **or objects of the same class**: `from TProdotto p where … union from TProdotto p where …` gives
  the objects of the session, with `List`, and `Count` counts them.
- `order by`, `limit` and `offset` at the end are those of the whole. It is ordered by what the **first** query selects:
  a name given with `as`, a position, the property written there; for objects one of their own properties, not through a
  link. A query with its own order or limit goes between parentheses: `(from TProdotto p order by p.Prezzo limit 3) union (…)`.
- `union` and `except` are read from left to right; `intersect` next to them wants parentheses, because the databases
  do not all read it in the same way. `intersect all` and `except all` are refused: SQLite does not have them.
- They work as subqueries too; not with `join fetch` (`Need` in its place), nor in a fixed filter.
- `union` keeps as one the texts the database finds equal: on MySQL and MariaDB `'Roma'` and `'roma'`.

### Values and objects in `select`

With a `select` of properties, expressions, `count(*)`, `count(alias)`, `count(distinct …)`, `sum`, `min`,
`max`, `avg`, and `group by`, `having`, a query gives rows of values:

    Righe := TList<TPspRow>.Create();
    Categorie.CreateQuery('select c.Nome, count(p) as quanti from TCategoria c left join c.Prodotti p '
      + 'group by c.Nome having count(p) > 0 order by quanti desc').Rows(Righe);
    … Righe[0].AsText(0), Righe[0].AsInteger(Righe[0].IndexOf('quanti'))

- A row is a `TPspRow`: `AsText`, `AsInteger`, `AsFloat`, `AsBoolean`, `IsNull`, by position (from 0) or with
  the name given with `as` (`IndexOf`). `FirstRow` gives the first, nil if there is none.
- **Objects too**, alone or beside the values: an alias or a link.

      Query := Categorie.CreateQuery('select c, count(p) from TCategoria c left join c.Prodotti p group by c');
      Query.Rows(Righe);
      … TCategoria(Righe[0].AsObject(0)).Nome, Righe[0].AsInteger(1)

  They are the objects of the session, the same ones the DAOs give. **With a `left join` that finds
  nothing `AsObject` is `nil`** (`select p, c from TProdotto p left join p.CategoriaLegata c`, a product with no category):
  check it. `select p.CategoriaLegata` is an `inner join` instead: who has no category gives no row. If a single object is
  selected (`select p.CategoriaLegata from TProdotto p`) `List` and `First` give it too, one per row. `group by c` groups by the object,
  `group by 1` by the first thing selected (the position, from 1; not a count or a sum).
- **The order**: properties, expressions, a name given with `as`, the position (`order by 2 desc`, from 1); the
  key always goes last when the query gives objects of its class. `nulls first` and `nulls last` say where the
  rows with no value go; without them the database decides (last on PostgreSQL, first on the others).
- `Count` is for the queries that give objects, alone or with values beside them, not for those of values only.

### Changing many rows: `update` and `delete`

A single statement for all the rows a condition finds, without reading them: it is Hibernate's
`executeUpdate`. `Execute` says how many rows it changed.

    Sessione().CreateQuery('update TProdotto p set p.Giacenza = p.Giacenza - :quanti where p.id = :id and p.Giacenza >= :quanti')
      .SetInteger('quanti', 2).SetInteger('id', Numero).Execute()
    Registri.CreateQuery('delete from TAppLog l where l.id <= (select max(latest.id) from TAppLog latest) - :righe')…

- `update [versioned] Class [alias] set property = value, … [where …]`, `delete [from] Class [alias] [where
  …]`. To the right of `=` and in `where` goes all that goes in a query, subqueries on the same table
  included; not `join`, `order by`, `limit`. What changes is a property of the class or a linked object (by
  key, or `null`); not the key, not a computed property.
- A dotted path, in `set` or in `where`, works as in a read: the rows with no linked object are not touched
  (`delete from TProdotto p where p.Categoria.Nome is null` does not delete the products with no category).
- The values are all read from the rows as they were before, on every database: `set a.X = a.Y, a.Y = a.X`
  exchanges them.
- **It is a write like the others**: in a `[Transactional('read-only')]` method it is refused with the same
  error as `Save`; a read-only class (`ReadOnly`, `mutable="false"`) refuses it; the rows outside the fixed
  filter of the class are not touched.
- **No cascade**: it touches neither linked rows nor middle tables. The version of the row goes up only with
  `update versioned`. `EmptyIsNull` does not apply here: `''` and `0` are written as they are, NULL is `null` or
  `SetNull`.
- **The objects already read.** In a transaction `Execute` first writes what is pending (`Flush`); afterwards
  the session forgets the objects of that table, of whatever class: whoever reads them again finds them as
  the row is now, and those held in a variable stay old and are not written any more. Outside a transaction,
  if one of those objects has a change not yet written it is an error, not a loss.
- The number is the one the database gives: in an `update` MySQL and MariaDB do not count the rows that
  already had those values.

### Named queries, errors

- **Named queries**: a query that is needed often is declared with the class, like Hibernate's named
  queries, and used with `Dao.NamedQuery('name')`:

      Into.NamedQuery('conEtichetta', 'select s.id from TSchedaTecnica s join s.Etichette e where e.Nome = :nome');

      <query name="conEtichetta">select s.id from TSchedaTecnica s join s.Etichette e where e.Nome = :nome</query>

  The text is checked at startup, with the classes: a query that does not hold stops the program saying
  its name, not the page that would one day use it. In the site file a "less than" is written `&lt;`.
  **It can also be an `update` or a `delete`**, run with `Execute`: the same check at startup applies, and it
  is never run by itself.
- **Errors**: names and types are checked in `CreateQuery`, before touching the database, and the
  error says the column of the text: «query, colonna 30: la classe TArticolo non ha una proprietà «Colore»».
- A query written in the code is read once per text (the first 512 different texts of the program are kept):
  another reason not to compose values into the text.

### In HQL and here

Compared with the guide to HQL 7.4.18 (read on 2027-01-01).

| In HQL | Here |
|---|---|
| the names of classes, attributes and aliases are case-sensitive | they are not: Pascal's rules apply |
| `setParameter`, `setParameterList` | `SetText`, `SetInteger`…; `SetIntegers`, `SetTexts` (whole numbers and texts only); `SetNull` |
| parameters by name and by position (`?1`) | by name only |
| `getResultList`, `executeUpdate` | `List` for objects, `Rows` for rows of values; `Execute` |
| `/` between whole numbers depends on the database, unless `portable_integer_division` | whole on every database |
| after `update` and `delete` the objects in memory stay as they were, and it is up to the programmer | the session forgets those of the table touched |
| `join fetch` of a list: a single read | two reads (one for the list of all the objects), without `with`; the alias of a list fetched this way cannot be used |
| a value of an enumeration is written with its name | the value of the column is written, in quotes: `o.Stato = 'spedito'` |
| `elements()`, `indices()` | `elements()` only after `in`, `exists`, `all`, `any`, and alone inside `max()` and `min()`; no `indices()` |
| `union`, `intersect`, `except`, each with `all` too | `union all` yes; `intersect all` and `except all` no; `intersect` next to the other two wants parentheses |
| tuples, `(a, b) = (1, 2)`, also compared with an embedded object | compared with as many values or with the rows of a subquery; there are no embedded objects |
| `fetch first 10 rows only`, also with a percentage or `with ties` | only a number of rows, `only` |

**What is missing**: `select new` (`TPspRow` in its place), `full join`, `insert` (`Persist` in its place),
`intersect all` and `except all`, subqueries in `from` (derived tables, `lateral`) and `with` before the query (CTE), window
functions (`over`), polymorphic queries (the mapping has no inheritance). For those there is still SQL written in a DAO.

In the bottega: the page `/etichetta/name` uses the query `conEtichetta` declared in `context.xml`
(`TSchedaTecnicaDao.ConEtichetta`, `TEtichettaController`); the stock that goes down with an order
(`TOrdineDao.Scrivi`), the addresses of the products of a category (`TProdottoDao.RiscriviIndirizzi`), the
category removed only when it is empty (`TCategoriaDao.Togli`) and the cleaning of the logs
(`TAppLogDao.TieniLeUltime`) are `update` and `delete` of the language. `TProdottoDao.ConQuestiNumeri` uses a list
as a parameter.

## The session as the door: `TPspEntitySession`

In Hibernate you work from the `Session`: one door for every class. Here it stands beside the DAOs:
whoever has the data session of the request asks for it with `PspEntitySession(Db())` (a controller,
a service, a hand-written DAO); a `TPspEntityDao` already has it, `Session()`.

    Sessione := PspEntitySession(Db());
    Sessione.CreateQuery('from TEtichetta e where e.Nome = :nome').SetText('nome', Nome).First();
    Categoria := TCategoria(Sessione.Get('TCategoria', 3));
    Categoria.Nome := 'Giardino e orto';
    Sessione.Persist(Nuova);
    Sessione.Remove(Vecchia);
    Sessione.Flush();

| Hibernate | In the session | What it does |
|---|---|---|
| `session.createQuery(hql)` | `CreateQuery(Text)` | a query on any class: the one after `from` |
| `session.getNamedQuery(name)` | `NamedQuery('TClass', 'name')` | a query declared with a name: names belong to the class |
| `session.get(Class.class, 3)` | `Get('TClass', 3)` | the followed object of that row; `nil` if it is not there. The class is given by name |
| `session.load` | `Require('TClass', 3)` | like `Get`, but the row must be there: `EPspNotFound` (it reads at once: there are no proxies) |
| `persist`, `remove`, `refresh`, `evict`, `contains`, `flush`, `clear` | the same names | as in the DAO, but for an object of any class |
| `Hibernate.initialize(…)` | `Need(Object, 'Link')` | the link loaded when needed |
| `session.beginTransaction()` | the DAO's `InTransaction` | the transaction stays with the data session |

The session and the DAOs work on the same followed objects: a row read by the session is the same
object its DAO's `Find` gives, and the other way round. The session does not replace the DAOs: the
searches of one class sit well in its DAO (by example, paged, for a `TPspTable`); the session is for
code that works on several classes, or that has no DAO for that class. Writing follows the rules of
the DAOs: `Flush` when asked and at the end of `InTransaction`, never by itself at the end of a request.

In the bottega: `TEtichettaController` looks the tag up from the session, with no method in its DAO.

## The schema from the classes: `PspSchemaScript`

From the mapped classes the ORM can write the statements that create their tables: it is Hibernate's
`SchemaExport` (`hbm2ddl`).

    Classi := TList<String>.Create();
    Classi.Add('TCategoria');
    Classi.Add('TProdotto');
    Istruzioni := PspSchemaScript(Db(), 'bottega', Classi);    { in the dialect of that database }

It gives a `create table` per table (two classes on the same table: one table with the columns of
both), the table in the middle of every many-to-many, an index for every column of a link. **It only
writes them**: it does not touch the database. They serve a test database, or as the draft of a
migration file; the schema of a site stays in its migrations.

| | SQLite | PostgreSQL | MySQL, MariaDB |
|---|---|---|---|
| the key | `integer primary key` | `bigserial primary key` | `bigint auto_increment primary key` |
| integer | `integer` | `bigint` | `bigint` |
| Boolean | `integer` | `integer` | `integer` |
| number | `real` | `double precision` | `double` |
| text, Boolean as text | `text` | `text` | `text` |
| … with `Length('Nome', 80)` | `varchar(80)` | `varchar(80)` | `varchar(80)` |
| date, time | `text` | `date`, `time` | `date`, `time` |
| date with time | `text` | `timestamp` | `datetime(3)` |
| instant | `text` | `timestamp with time zone` | `datetime(3)` |

On MySQL a text that is a key, a link or `unique`, and has no length, is `varchar(190)`. Where the
mapping says nothing else, every column but the key accepts NULL, as in Hibernate. The mapping knows no
defaults, no indexes of your own, no `unique` over several columns, no precision of numbers: the
statements have none, and they are added by hand where needed. There is no update of an existing schema (`hbm2ddl.auto=update`): the comparison
with the database is done at startup (above, "At startup"), and it stops the server without changing
anything.

For a database that is already there, there is the **draft of what is missing**: `site --schema=bottega`
writes the `create table` of the missing tables and the `alter table … add column` of the missing
columns, and exits. It is the text of the next migration file, to read and correct: the server neither
applies nor saves it (`TECHNICAL.md`, "Migrations"). From code: `PspSchemaDraft(Db(), PspBeans(), 'bottega')`.

### Lengths and constraints

    procedure TTessera.Mapping(Into: TPspMapping);
    begin
      Into.Table('tessere');
      Into.Database('bottega');
      Into.Length('Codice', 12);               { varchar(12) }
      Into.EmptyIsNull('Codice');              { an empty code is NULL… }
      Into.NotNull('Codice');                  { …and the database refuses it }
      Into.Unique('Codice');
      Into.Reference('Reparto', 'RepartoId');
      Into.EmptyIsNull('RepartoId');           { no department is NULL, not the department 0 }
      Into.ForeignKey('Reparto');
    end;

    <entity class="TTessera" table="tessere" db="bottega">
      <property name="Codice" length="12" empty-null="true" not-null="true" unique="true"/>
      <property name="RepartoId" empty-null="true"/>
      <reference property="Reparto" by="RepartoId" foreign-key="true"/>
    </entity>

    create table tessere (id bigserial primary key, codice varchar(12) not null unique, reparto_id bigint,
      constraint fk_tessere_reparto_id foreign key (reparto_id) references reparti (id))

| In the `Mapping` method | In the site file | In Hibernate |
|---|---|---|
| `Length('Codice', 12)` | `length="12"` on `<property>`, `<id>` | `@Column(length = 12)` |
| `NotNull('Codice')` | `not-null="true"` on `<property>`, `<id>` | `@Column(nullable = false)` |
| `Unique('Codice')` | `unique="true"` on `<property>` | `@Column(unique = true)` |
| `ForeignKey('Reparto')` | `foreign-key="true"` on `<reference>`, `<children>`, `<many-to-many>` | `@JoinColumn(foreignKey = @ForeignKey(…))`: there the foreign key is always created, and the annotation names it or takes it away; here it is there only if asked for |

**They count only for the schema written from the classes** (`PspSchemaScript`, `--schema`). The ORM does not
check a value before writing it: the database refuses it, if its tables have the constraint, with
`EPspDuplicateKey` for a duplicate and `EPspDataError` for the rest. What is said to whoever fills in a form
stays in the rules (`Rules`, `<rules>`). The comparison at startup still looks at names only: a constraint
the database lacks is not a gap, and `--schema` does not write it for a column that is already there.

- **`Length`**: only for a text column (a string, an enumeration by name, a `BooleanAs`, a converter that
  gives a text). SQLite accepts `varchar(12)` but **does not count the characters**: there the length is only
  written down.
- **`NotNull`**: an empty text and a zero are not NULL, unless `EmptyIsNull` says so: with both, the database
  refuses what is left empty. A date never assigned is always written as NULL. On a text key it serves
  SQLite, the only database that accepts NULL in a key that is not an integer.
- **`Unique`**: two NULLs never clash, two empty texts do (`EmptyIsNull`). The column has the index of the
  constraint and no other. The key is already unique: `<id>` does not have the attribute.
- **`ForeignKey`** names a link. For `Reference` the column is in this table; for `Children` in that of the
  items, and it is the same foreign key as their `Reference` (said on one side, on the other or on both, it
  is written once); for `ManyToMany` they are the two columns of the table in the middle. A link that may be
  missing wants `EmptyIsNull`: a zero would point to the row 0. The two classes are in the same database.
  There is no `on delete`: the database refuses to remove a row another one points to.
- **In the site file** `false` is the same as not writing the attribute: it does not take away a `NotNull` or
  `Unique` said by the class. A link written again in the file starts over instead, as for the cascade:
  without `foreign-key="true"` the foreign key said by the class is gone.
- `<version>` and the old form `<column>` do not have these attributes: for the version use
  `NotNull('Versione')` in the `Mapping` method.

The statements put a table after those its foreign keys point to. If tables point to each other in a circle,
on PostgreSQL and MySQL the foreign keys that close it come afterwards, with `alter table … add constraint`.
In the draft (`--schema`) an added column carries its foreign key and its `unique` (on SQLite a separate
`create unique index`); not `not null`, because the rows already there have no value: the column is born
without it, and a comment in front of the statement says what to run once every row has one:

    -- tessere.codice is «not null» in the mapping: once every row has a value: alter table tessere alter column codice set not null
    alter table tessere add column codice varchar(12) unique;

On SQLite the comment says that the table must be made again: there is no other way.

In the bottega: `TCategoria`, `TProdotto` and `TOrdine` in the `Mapping` method, `TUtente`, `TRigaOrdine`,
`TSchedaTecnica` and `TEtichetta` in `context.xml` ([`bottega.md`](bottega.md), "Lengths and constraints").
