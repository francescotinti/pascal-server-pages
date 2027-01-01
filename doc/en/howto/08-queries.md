# How to write queries

**English** · [Italiano](../../howto/08-query.md)

At the end there are three ways to search: with an example object and criteria, with the query language
(classes and properties, not tables and columns), and with queries declared by name in the site file.

## In Hibernate

They are the Criteria with query by example (`Example`), the HQL of `session.createQuery` and the named
queries (`@NamedQuery`, `<query>` in hbm files). The main differences: letter case does not matter, not
even in class and property names; parameters are by name only (`:nome`), and even a quoted text
written in the query reaches the database as a parameter. As in Hibernate, a dotted path (`p.Categoria.Nome`, and
`'Categoria.Nome'` in the criteria) is an `inner join`: a row without the linked object disappears (before 2027-01-01 it was a `left join`). The whole table, "In HQL and here", is in
[dao-mapping-and-queries.md](../objects/dao-mapping-and-queries.md).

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
   same read (`TProdottoDao.PerTabella` in `dao/prodottodao.pas`). A criterion or an order through the link
   drops the rows with no linked object, as in the query language (the next step); `LeftJoin('CategoriaLegata')` keeps
   them, and that is why in that list the products with no category stay whatever column orders it:

   ```pascal
     Esempio := TPspExample.Create(nil).LeftJoin('CategoriaLegata').Fetch('CategoriaLegata');
   ```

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

   **A list of values is a parameter**, after `in`: `SetIntegers` for numbers, `SetTexts` for texts
   (in Hibernate: `setParameterList`). From `TProdottoDao.ConQuestiNumeri`, in the same file:

   ```pascal
     Sessione().CreateQuery(Da(False) + 'where p.id in :numeri').SetIntegers('numeri', Numeri).List(Result);
   ```

   A value that is not there is `SetNull('nome')`. Conditions also have `case`, `ilike`, `||` and the functions
   on texts, numbers and dates: the list is in the document named above.

   **A dotted path drops the rows without the link**, even if it is only in the `order by` or in a branch of an
   `or`. To keep them write the join and use its alias: `from TProdotto p left join p.CategoriaLegata c
   order by c.Nome`. `p.CategoriaLegata.id` and `p.CategoriaLegata is null` drop nothing.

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
   aliases of the outer queries can be named; `join fetch` is not allowed. `order by` and `limit` are: `a.id in (select
   x.id from TArticoloLegato x order by x.Posto desc limit 2)` (on MySQL and MariaDB, after `in`, `all` and `any`, a
   subquery with a limit cannot name the outer aliases). SQLite has no `all` and `any`: there the query becomes an `exists`.

   **What they cost** (measurements in [dao-mapping-and-queries.md](../objects/dao-mapping-and-queries.md)):
   the forms of the same question (`in`, `exists`, `= any`, a join with `distinct`) cost the same; prefer
   `is empty` and `not exists` to `size() = 0`; reading two values instead of the objects costs a fifth; a
   correlated subquery runs once for each outer row, so it wants the index on the link column and
   up-to-date statistics.

8. **Change many rows without reading them: `update` and `delete`.** `Execute` runs them and says how many rows
   it changed (in Hibernate: `executeUpdate`). From `TOrdineDao.Scrivi`
   (`examples/bottega/src/main/pascal/dao/ordinedao.pas`): the stock goes down only if it is enough, in a single statement:

   ```pascal
       if Session().CreateQuery('update TProdotto p set p.Giacenza = p.Giacenza - :quanti where p.id = :id and p.Giacenza >= :quanti')
           .SetInteger('quanti', Carrello.Riga(Indice).Quanti).SetInteger('id', Carrello.Riga(Indice).Id).Execute() <> 1 then
         raise EGiacenzaFinita.Create(Carrello.Riga(Indice).Nome);
   ```

   And from `TCategoriaDao.Togli` (`dao/categoriadao.pas`), a category that goes away only if it is empty:

   ```pascal
     Result := CreateQuery('delete from TCategoria c where c.id = :id and not exists (from TProdotto p where p.CategoriaId = :id)')
       .SetInteger('id', Id).Execute() = 1;
   ```

   There is no cascade, and the version goes up only with `update versioned`. Afterwards the session forgets
   the objects of that table: whoever reads them again finds them as they are now. In a
   `[Transactional('read-only')]` method the write is refused, like `Save`. A named query can be an `update` too.

9. **Select objects beside values.** `select c, count(p) from TCategoria c left join c.Prodotti p group by c`
   gives rows where `AsObject(0)` is the category, the session's one (`nil` if the link is empty), and
   `AsInteger(1)` the count. No site has it; in the engine's tests it is in `TOrmTests.QueryLanguageOnOneBase`.

10. **Put several queries together: `union`, `intersect`, `except`.** Of values (with `Rows`) or of objects of the same
    class (with `List`); the order and the limit at the end are those of the whole, which is ordered by what the first one
    selects. No site has them. From `motore/src/test/pascal/orm.tests.pas`, shortened:

    ```pascal
      Linked.CreateQuery('select a.Nome as nome from TArticoloLegato a where a.Posto >= :posto '
        + 'union select r.Nome from TReparto r where r.id = 3 order by nome').SetInteger('posto', 2).Rows(Rows);
      …
      Linked.CreateQuery('from TArticoloLegato a where a.Posto = 3 union from TArticoloLegato a where a.Reparto.Nome = :nome order by Nome')
        .SetText('nome', 'Reparto 1').List(Found);
    ```

11. **Compare several values together (tuples).** In parentheses, with as many values or with a subquery that selects as
    many. From the same test (the comment says: of each department, the article with the highest place):

    ```pascal
      { di ogni reparto, l'articolo col posto più alto }
      Linked.CreateQuery('from TArticoloLegato a where (a.RepartoId, a.Posto) in (select x.RepartoId, max(x.Posto) '
        + 'from TArticoloLegato x where x.RepartoId > 0 group by x.RepartoId) order by a.id').List(Found);
    ```

## Trying it

    ./build.sh compile -m bottega
    examples/bottega/avvia.sh 8091 --dev

Open `http://127.0.0.1:8091/etichetta/NAME` with the name of a tag some product carries: it is the
`conEtichetta` query (a name never seen gives 404). `group by` and subqueries can be seen at `/admin/riepilogo` (it needs a user of the reserved area); every form is exercised by the engine's tests:
`./build.sh test -m psp`, expected line "OK (325 tests)". The site's tests: `./build.sh livetest -m bottega`.

## Typical errors

- Names and types are checked in `CreateQuery`, before touching the database, and the error (`EPspMapping`)
  gives the column of the text: «query, colonna 30: la classe TArticoloLegato non ha una proprietà «Colore»».
- «query, colonna 32: una sottoquery usata come valore sceglie un valore solo («select x from …»)»: after
  `in` or a comparison the subquery selects one value, not two.
- «query, colonna 29: «except all» non c'è: SQLite non lo ha»: of the three only `union` has `all`.
- «query, colonna 55: 2 valori confrontati con 3»: the two sides of a comparison between tuples have the same length.
- «con «select distinct» l'ordine è una proprietà degli oggetti scelti, o di uno a cui sono legati»: ordering by a property of a
  list has no single meaning; write `group by` with `order by min(…)`.
- «la query è un «update» o un «delete»: si esegue con Execute»: `List`, `Rows` and `Count` are for reads.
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
