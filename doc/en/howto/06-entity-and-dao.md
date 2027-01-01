# How to map an entity and give it a DAO

**English** · [Italiano](../../howto/06-entita-e-dao.md)

At the end there is a Pascal class that lives in a table and a DAO that finds it, lists it, saves it and
updates it with no hand-written SQL. The examples come from the bottega (`examples/bottega`), the complete
site. The scheletro does the step before the ORM: a `TPspDao` with hand-written SQL and `MapRow`, which
copies the row into the properties with the same name (`examples/scheletro/src/main/pascal/dao/notadao.pas`).

## In Hibernate

In Hibernate a class becomes an entity with `@Entity`, `@Table`, `@Id` and `@Column`, the associations with
`@ManyToOne` and `@OneToMany`, and the DAO is a repository (or the base DAO written on top of the
`Session`). The design here is the same, with two differences. Blaise has no reflection and no annotations
on classes: how the class sits in the table is said by a method, `Mapping`, or by the `<entity>` element of
the site file (like an `hbm.xml` file). And an association is never loaded by itself: the DAO loads it
when asked.

## The steps

1. **Write the class with the `Mapping` method.** It derives from `TPspBean`; `Into.Table` names the table,
   and without it the class is not an entity.
   From `examples/bottega/src/main/pascal/models/categoriamodel.pas`:

   ```pascal
     TCategoria = class(TPspBean)
     { … }
     public
       procedure Mapping(Into: TPspMapping); override;
       { … }
       property Versione: Int read FVersione write FVersione;
     published
       property Id: Int read FId write FId;
       { … }
       property Nome: string read FNome write FNome;
       property Descrizione: string read FDescrizione write FDescrizione;
     end;
   …
   procedure TCategoria.Mapping(Into: TPspMapping);
   begin
     { le colonne hanno il nome delle proprietà: non c'è altro da dire }
     Into.Table('categorie');
     { … }
   end;
   ```

   The naming rule: every writable property is a column, `PrezzoCent` is `prezzo_cent`, the key is `Id`. A
   `published` property is a column and is visible to the pages; a `public` one (here `Versione`) is a
   column and nothing else. A read-only property is computed and has no column.

2. **Name the database in the site file, or the whole mapping.** The two declarations add up: first the
   class, then the site file, which wins where it says otherwise.
   From `examples/bottega/context.xml`:

   ```xml
     <entity class="TCategoria" db="bottega"/>
     …
     <entity class="TPaese" table="paesi" db="bottega" key="Codice" mutable="false"/>
   ```

   `TPaese` (`models/paesemodel.pas`) has no `Mapping` method: table, text key (`key`) and read-only
   (`mutable="false"`) are all here. With a text key the DAO methods that take a key have a `…ByText` twin.

3. **Declare different names, NULL, properties without a column.** Only the exceptions to the rule are stated.
   From `examples/bottega/src/main/pascal/models/prodottomodel.pas`:

   ```pascal
     Into.Table('prodotti');
     { poche colonne hanno un nome diverso dalla proprietà }
     Into.Column('OfferEnd', 'offerta_al');
     { … }
     Into.EmptyIsNull('Slug');
     { … }
     { non è una colonna: la riempie chi conta le vendite }
     Into.Skip('Venduti');
   ```

   It is a piece of `TProdotto.Mapping`, which further down also declares the link to the category
   (`Into.Reference('CategoriaLegata', 'CategoriaId')`). `Column` gives the column another name;
   `EmptyIsNull` writes NULL for zero and empty text (a Pascal property is never "null"); `Skip` takes a
   property out of the table. In the site file they are `<column>` and `<skip>`.

4. **Write the DAO.** It derives from `TPspEntityDao` and only says how an object of its class is created;
   here also the order of the searches that do not ask for one. `NewEntity` is one line:
   `Result := TCategoria.Create();`.
   From `examples/bottega/src/main/pascal/dao/categoriadao.pas`:

   ```pascal
     TCategoriaDao = class(TPspEntityDao)
     { … }
     protected
       function NewEntity: TPspBean; override;
       { nell'ordine del menu }
       procedure DefaultOrder(Into: TPspExample); override;
     { … }
     end;
   ```

5. **Declare it in the site file and have it delivered.** One `<bean>` per DAO, one per request; in
   `examples/bottega/context.xml` it is `<bean id="categorie" class="TCategoriaDao"/>`.
   Whoever uses it has a `published` property of its type; with `default-autowire="byType"` the engine
   fills it: the `Categorie` property in `examples/bottega/src/main/pascal/controllers/basecontroller.pas`.

6. **Find, save, update.** The inherited methods are `Get`, `Load`, `Exists`, `Count`, `FindAll`,
   `FindFiltered`, `Save`, `Update`, `SaveOrUpdate`, `Delete`; the site's methods call them
   (`examples/bottega/src/main/pascal/dao/categoriadao.pas`). `Trova` is one line:
   `Result := Get(Id, Categoria);`. `Get` fills a detached object and returns false if the row is not
   there. `Crea` calls `Result := Int(Save(Nuova));` inside a `try` that catches `EPspDuplicateKey` (a
   duplicate slug): `Save` writes a new row and returns the key chosen by the database. `Aggiorna` uses
   `Update`, which rewrites all the columns. `Delete(Key)` has no example in the bottega (there `Togli` is a
   `delete` of the query language, because it removes a category only when it is empty): it is described in
   [dao.md](../objects/dao.md).

7. **Declare a linked object and a list.** `Reference` is the many-to-one, `Children` the one-to-many; both
   properties need `write`, and the other class needs its own table.
   From `TOrdine.Mapping` in `examples/bottega/src/main/pascal/models/ordinemodel.pas`:

   ```pascal
     Into.Table('ordini');
     { … }
     { il paese: la colonna paese contiene la sua chiave, che è un testo }
     Into.Reference('Nazione', 'Paese');
     { il legame: le righe hanno il numero dell'ordine in ordine_id, e si leggono nell'ordine in cui sono nate }
     Into.Children('Voci', 'OrdineId', 'Id');
   ```

   Reading an order does not read its rows: the reader asks for them, here with `join fetch` in the query
   language (`TOrdineDao.Trova` in `examples/bottega/src/main/pascal/dao/ordinedao.pas`; the guide
   [08-queries.md](08-queries.md) shows it).
   The other ways (`LoadReference`, `LoadChildren`, `Fetch` on the example, `Need`) are in
   [dao-mapping-and-queries.md](../objects/dao-mapping-and-queries.md), "Associations".

## Trying it

    ./build.sh compile -m bottega
    examples/bottega/avvia.sh 8091 --dev

`build.sh` also rewrites the files in `generated/`, which give the engine access to the properties. At
startup the server checks every mapped class against the database, after the migrations: if it starts,
tables and columns are there. The site's tests: `./build.sh livetest -m bottega`, expected line
"ALL OK (293 checks)".

## Typical errors

- A missing column stops the startup, with all the missing things together, one per line: «TProdotto: nella
  tabella prodotti della base «bottega» manca la colonna giacenza». It looks at names, not types.
- A writable `public` property of a simple type is a column: added to an entity without `auto="false"` it
  must be excluded with `Skip`, or the startup reports the missing column.
- A NULL column reads as zero or empty text, and `Update` would write it back that way: where NULL matters,
  declare `EmptyIsNull`.
- A `private` field alone is not stored: a `property` with `read` and `write` is needed (the access code is
  written by the generator, which reads the declarations).
- Table and column names go into the SQL text: only simple names are accepted (letters, digits,
  underscores).

## To learn more

- [../objects/dao.md](../objects/dao.md): the generic DAO, the text key, the check at startup.
- [../objects/dao-mapping-and-queries.md](../objects/dao-mapping-and-queries.md): `public` properties,
  `auto="false"`, enumerations, formulas, fixed filter, associations.
- [../objects/site-file.md](../objects/site-file.md): `<entity>` and `<bean>`.
- [07-session.md](07-session.md), [08-queries.md](08-queries.md): tracked objects and searches.
