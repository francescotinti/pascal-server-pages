# How to write queries

**English** · [Italiano](../../howto/08-query.md)

At the end there are three ways to search: with an example object and criteria, with the query language
(classes and properties, not tables and columns), and with queries declared by name in the site file.

## In Hibernate

They are the Criteria with query by example (`Example`), the HQL of `session.createQuery` and the named
queries (`@NamedQuery`, `<query>` in hbm files). The main differences: letter case does not matter, not
even in class and property names; a dotted path (`p.Categoria.Nome`) is a `left join`, so a row without
the linked object does not disappear; parameters are by name only (`:nome`), and even a quoted text
written in the query reaches the database as a parameter.

## The steps

1. **Search by example.** An object of the class is filled with what is being looked for: the properties that
   have a value become conditions. Zero, empty text and false mean "does not count".
   From `examples/bottega/src/main/pascal/dao/applogdao.pas`:

   ```pascal
     { un esempio: le righe che hanno questo livello; vuoto vuol dire «tutte» }
     Cercato := TAppLog.Create();
     Cercato.Level := Livello;
     FindForTable(TPspExample.Create(Cercato), Tabella, Righe);
   ```

   `FindForTable` returns the page a `TPspTable` is showing, ordered by the column the viewer chose, and
   writes the total into the table. Without a table: `FindFiltered`, `FindSome`, `FindFirst`,
   `CountFiltered`. On the example: `Contains()`, `StartsWith()`, `IgnoreCase()`, `Exclude`.

2. **Add criteria and order.** `TPspExample.Create(nil)` is an example without an object: only the
   criteria count.
   From `TOrdineDao.PerTabella` in `examples/bottega/src/main/pascal/dao/ordinedao.pas`:

   ```pascal
     { un ordine senza codice non è mai stato concluso }
     FindForTable(TPspExample.Create(nil).WhereNotNull('Codice').OrderBy('Id'), Tabella, Righe);
   ```

   The criteria are `WhereInteger`, `WhereText`, `WhereFloat`, `WhereDate`, `WhereDateTime` with a
   comparison (`pcEqual`, `pcLess`…), `WhereBoolean`, `WhereNull`, `WhereNotNull`, and `AnyOf` for "or". In
   `dao/schedatecnicadao.pas`: `QueryFirst(TPspExample.Create(nil).WhereText('Nome', pcEqual, Nome))`. A
   name `'Link.Property'` goes through a linked object, and `Fetch('CategoriaLegata')` brings it in the
   same read (`TProdottoDao.PerTabella` in `dao/prodottodao.pas`).

3. **Use the query language when the example is not enough.** The form is `[select …] from Class [alias]
   [join …] [where …] [group by …] [having …] [order by …]`. `CreateQuery` belongs to the DAO (the class is
   its own) and to the session (any class); values are given with `SetText`, `SetInteger`, `SetFloat`,
   `SetBoolean`, `SetDate`….
   From `TProdottoDao.DiCategoria` in `dao/prodottodao.pas`:

   ```pascal
     Elenco.ImpostaPagine(Int(Sessione().CreateQuery('from TProdottoInVendita p where p.CategoriaId = :categoria')
       .SetInteger('categoria', Categoria).Count()), Pagina);
     Raccogli(Sessione().CreateQuery(Da(False) + 'where p.CategoriaId = :categoria order by ' + Ordinamento)
       .SetInteger('categoria', Categoria).SetFirst((Elenco.Pagina - 1) * PER_PAGINA).SetMax(PER_PAGINA), Elenco);
   ```

   `Count` counts, `List(List)` fills a list, `First` returns the first (`nil` if there is none); `SetFirst`
   and `SetMax` make the pages. The objects read are tracked by the session. `Da(False)` is a method of
   that DAO returning `'from TProdottoInVendita p join fetch p.CategoriaLegata '`.

4. **Bring the linked objects in the same read: `join fetch`.** On a linked object it is a single read; on
   a list the list arrives with a second read, one for all the objects found.
   From `TOrdineDao.Trova` in `examples/bottega/src/main/pascal/dao/ordinedao.pas`:

   ```pascal
     Result := TOrdine(Session().CreateQuery('from TOrdine o left join fetch o.Voci left join fetch o.Nazione where o.Codice = :codice')
       .SetText('codice', Codice).First());
   ```

5. **Name the queries that are needed often.** In the site file, inside `<entity>`; in code
   `Into.NamedQuery` in the `Mapping` method. The text is checked at startup, with the classes. From
   `examples/bottega/context.xml`:

   ```xml
       <query name="conEtichetta">select s.id from TSchedaTecnica s join s.Etichette e where e.Nome = :nome order by s.id</query>
   ```

   It is used with `Dao.NamedQuery('name')`, or from the session naming the class:
   `Sessione().NamedQuery('TProdottoInVendita', 'perIndirizzo')` in `dao/prodottodao.pas`. This query
   selects values instead of objects, so it is read with `Rows`: each row is a `TPspRow` (`AsText`,
   `AsInteger`…, by position from 0): `NamedQuery('conEtichetta').SetText('nome', Nome).Rows(Righe);` in
   `TSchedaTecnicaDao.ConEtichetta` (`dao/schedatecnicadao.pas`).

6. **Read values, aggregates, `group by`.** `select` accepts properties, expressions, `count`, `sum`, `min`,
   `max`, `avg`; `FirstRow` returns the first row: `CreateQuery('select max(p.id) from TProdotto
   p').FirstRow().AsInteger(0)` in `dao/prodottodao.pas`. With `group by`, from
   `TSummaryService.ReadSales` (`examples/bottega/src/main/pascal/services/summaryservice.pas`: the sales
   summary of the reserved area, the orders by status; `REAL_ORDERS` is the "real orders" condition):

   ```pascal
     Entities.CreateQuery('select o.Stato, count(o), sum(o.TotaleCent) from TOrdine o where ' + REAL_ORDERS
       + ' group by o.Stato order by o.Stato').Rows(Found);
   ```

   No site has a `having`: the example is in the engine's tests. From `motore/src/test/pascal/orm.tests.pas`, where a
   `TReparto` has the list `Articoli` of `TArticoloLegato`:

   ```pascal
     Departments_.CreateQuery('select r.Nome from TReparto r left join r.Articoli a group by r.Nome '
       + 'having count(a) >= (select count(*) from TReparto x where x.id = 1)').Rows(Found);
   ```

7. **Write a subquery.** A query in parentheses inside a condition (`where`, `having`, `with`) or among the
   values of `select`. In the bottega the sales summary uses them (`services/summaryservice.pas`): one among
   the values of `select`, which also counts the empty categories, and a `not exists` with an `in` inside:

   ```pascal
     Entities.CreateQuery('select c.Nome, (select count(*) from TProdotto p where p.CategoriaId = c.id) '
       + 'from TCategoria c order by c.Ordine, c.id').Rows(Found);
     { … }
     UNSOLD = 'from TProdotto p where not exists (from TRigaOrdine r where r.ProdottoId = p.id '
       + 'and r.OrdineId in (select o.id from TOrdine o where ' + REAL_ORDERS + '))';
   ```

   The other forms are in the engine's tests. From `motore/src/test/pascal/orm.tests.pas`, shortened:

   ```pascal
     { ---- sottoquery: in, exists, un valore; dentro si nominano gli alias di fuori ---- }
     …
       Int(Departments_.CreateQuery('from TReparto r where exists (from TArticoloLegato a where a.Reparto.id = r.id)').Count()));
     …
       Int(Departments_.CreateQuery('from TReparto r where r.id in (select a.Reparto.id from TArticoloLegato a where a.Posto >= :posto)').SetInteger('posto', 2).Count()));
     AssertTrue(Linked.CreateQuery('from TArticoloLegato a where a.Posto = (select max(x.Posto) from TArticoloLegato x)').Count() >= 1);
     …
       Int(Linked.CreateQuery('from TArticoloLegato a where a.Posto >= all (select x.Posto from TArticoloLegato x)').Count()));
     …
     { oggetti confrontati come oggetti, per chiave; member of ed elements() }
     …
       Int(Departments_.CreateQuery('from TReparto r where r in (select a.Reparto from TArticoloLegato a)').Count()));
     …
       Int(Linked.CreateQuery('from TArticoloLegato a where exists (from TReparto r where a member of r.Articoli and r.id = 1)').Count()));
     …
       Int(Departments_.CreateQuery('from TReparto r where exists elements(r.Articoli)').Count()));
   ```

   In order: `exists`, `in`, a single value compared like a column, `all` (there is `any` too; `every`
   means `all`, `some` means `any`), two objects compared by key, `member of`, `elements()`. Inside, the
   aliases of the outer queries can be named; `join fetch` and `order by` are not allowed. SQLite has no
   `all` and `any`: there the query becomes an `exists`.

   **What they cost** (measurements in [dao-mapping-and-queries.md](../objects/dao-mapping-and-queries.md)):
   the forms of the same question (`in`, `exists`, `= any`, a join with `distinct`) cost the same; prefer
   `is empty` and `not exists` to `size() = 0`; reading two values instead of the objects costs a fifth; a
   correlated subquery runs once for each outer row, so it wants the index on the link column and
   up-to-date statistics.

## Trying it

    ./build.sh compile -m bottega
    examples/bottega/avvia.sh 8091 --dev

Open `http://127.0.0.1:8091/etichetta/NAME` with the name of a tag some product carries: it is the
`conEtichetta` query (a name never seen gives 404). `group by` and subqueries can be seen at `/admin/riepilogo` (it needs a user of the reserved area); every form is exercised by the engine's tests:
`./build.sh test -m psp`, expected line "OK (312 tests)". The site's tests: `./build.sh livetest -m bottega`.

## Typical errors

- Names and types are checked in `CreateQuery`, before touching the database, and the error (`EPspMapping`)
  gives the column of the text: «query, colonna 30: la classe TArticoloLegato non ha una proprietà «Colore»».
- «query, colonna 32: una sottoquery usata come valore sceglie un valore solo («select x from …»)»: after
  `in` or a comparison the subquery selects one value, not two.
- A named query that does not hold together stops the startup, giving its name. In the site file a
  "less than" is written `&lt;`.
- A class with computed properties (`Formula`) wants the parameter values before the read:
  «formula: il parametro «…» non ha un valore (si dà una volta per richiesta: FormulaInteger, FormulaText,
  FormulaDate)». In the bottega `TProdottoDao.Sessione` does it.
- On an enumerated property, conditions and queries are written with the column values: `o.Stato = 'spedito'`.

## To learn more

- [../objects/dao-mapping-and-queries.md](../objects/dao-mapping-and-queries.md): "Query by example", "The
  query language" (also what is missing compared to HQL), "The session as the door".
- [../objects/forms-and-tables.md](../objects/forms-and-tables.md): `TPspTable`, for `FindForTable`.
- [06-entity-and-dao.md](06-entity-and-dao.md), [07-session.md](07-session.md).
