# How to change the schema with migrations

**English** · [Italiano](../../howto/11-migrazioni.md)

At the end the schema of the database lives in numbered files next to the site: at start the program applies
the ones the database does not have yet, and a change of schema is a new file at the end of the queue.

## In Spring and Hibernate

This is Flyway: scripts with the version in the name, applied once and in order, a table that remembers
which ones and with which checksum. Here the table is `psp_migrations`, the files are called
`001_description.sql`, and the site program itself applies them, at start, before the first request. The
comparison between classes and tables is Hibernate's `hbm2ddl.auto=validate`; there is no `update`: what is
missing is written as a draft (`--schema`) and becomes a migration by hand.

## The steps

1. **Say where the folder is.** In the site file, one line per database. From
   `examples/scheletro/context.xml`:

   ```xml
   <!-- Lo schema della base: i file SQL numerati della cartella migrazioni/, accanto a questo file.
        All'avvio il programma applica quelli che la base non ha ancora, in ordine. -->
   <migrations db="scheletro" path="migrazioni"/>
   ```

   `db` is the name of a database given with `--db` (in `examples/scheletro/avvia.sh`:
   `--db=scheletro="$DBFILE"`); `path` starts from the folder of the site file. Alternatively, on the command
   line: `--migrations=NAME=FOLDER`. The same database declared in both places stops the start.

2. **Write the first file.** The name is a number, an underscore or a hyphen, a description, `.sql`; what
   counts is the number. From `examples/scheletro/migrazioni/001_note.sql`:

   ```sql
   create table if not exists note (
     id integer primary key,
     titolo text not null,
     testo text,
     creata text
   );
   ```

   Each file runs in a transaction of its own, together with the row that marks it as applied: `BEGIN` and
   `COMMIT` are not written in the file. Statements are separated by a semicolon.

3. **For a change, add a file at the end.** An applied file is never touched again: its checksum is kept.
   From `examples/bottega/migrazioni/016_versione_categorie.sql`:

   ```sql
   alter table categorie add column versione integer not null default 0;
   ```

4. **Run a file only if needed.** For a database born before the migrations, a comment at the top states
   the question: the statements run only if it gives 0, and in both cases the file counts as applied. From
   `examples/bottega/migrazioni/007_in_vendita.sql`:

   ```sql
   -- run-if-zero: select count(*) from pragma_table_info('prodotti') where name = 'in_vendita'
   -- Un prodotto non si cancella: si toglie dalla vendita. Quelli che c'erano sono tutti in vendita.
   alter table prodotti add column in_vendita integer;
   update prodotti set in_vendita = 1;
   ```

5. **For data SQL cannot compute, a `.psp` migration.** It lives in the same folder and in the same
   numbering; the page interpreter runs it, with `DB` and the functions of the pages, inside the transaction
   of the migration. From `examples/bottega/migrazioni/010_indirizzi_riempiti.psp` (`UrlSlug` is a function
   of the pages):

   ```
   <%!
   { … }
   const
     BASE = 'bottega';
   var
     SlugProdotto: string;
     Query: TPspQuery;
   %><%
     DB.Prepare(BASE, 'select p.id, p.nome, c.slug as cat from prodotti p join categorie c on c.id = p.categoria_id where p.slug is null order by p.id');
     while not DB.EOF do
     begin
       SlugProdotto := UrlSlug(DB.Field('nome'));
       { … }
       Query := DB.Query(BASE, 'update prodotti set slug = :s, indirizzo = :i where id = :id');
       Query.Param('s', SlugProdotto); Query.Param('i', DB.Field('cat') + '/' + SlugProdotto); Query.Param('id', DB.FieldInt('id'));
       Query.Execute;
       DB.Next;
     end;
   %>
   ```

   A compiled step is registered in the program instead, before the server starts, with a number no file
   uses. From `examples/bottega/src/main/pascal/bottega.pas`:

   ```pascal
   PspAddMigrationStep('bottega', 11, '011 token', TPspTokenTableStep.Create());
   ```

   A compiled step can also stop with a message of its own. That is useful before a file that adds constraints to
   tables with rows: in the bottega step 018 (`examples/bottega/src/main/pascal/constraintcheck.pas`) looks at the
   rows that are there and, if any is wrong, raises an exception that names them; file `019_vincoli.sql` comes after.

6. **See where the database stands.** `--migrate-status` writes one line per file with its state
   («applicata» with the time, «da applicare», «applicata, ma il file è cambiato», «applicata, il file non
   c'è più», «fuori ordine») and exits without touching anything: exit status 0 if everything is applied, 1
   if something is missing. It is not a page of the site: it is a command.

7. **After a new property or class, have the draft written.** At start, after the migrations, the server
   compares every stored class with the database: a missing table or column stops the start.
   `--schema=NAME` writes the missing `create table` and `alter table … add column` statements and exits
   (status 0 if nothing is missing, 1 if it wrote statements). It applies nothing: the text is read,
   corrected (defaults, indexes of your own, `unique` over several columns: the mapping does not know them)
   and saved by hand as the file with the next number.
   Lengths and constraints are there if the class declares them, in the `Mapping` method (`Length`, `NotNull`,
   `Unique`, `ForeignKey`) or in the site file:

   | In Hibernate | In the site file |
   |---|---|
   | `@Column(length = 80, nullable = false, unique = true)` | `<property name="Nome" length="80" not-null="true" unique="true"/>` |
   | `@JoinColumn(foreignKey = @ForeignKey(…))` | `<reference property="Categoria" by="CategoriaId" foreign-key="true"/>` |

   Hibernate always creates the foreign keys; here they are on request. A `not null` on a column added to a
   table that is already there comes out as a comment `-- …`: it says what to run after giving the rows a
   value. None of the constraints is checked before writing: it is the database that refuses.

   From `examples/bottega/src/main/pascal/models/categoriamodel.pas` (the `Mapping` method of `TCategoria`):

   ```pascal
   Into.Unique('Slug');
   Into.NotNull('Slug');
   Into.NotNull('Nome');
   Into.NotNull('Versione');
   ```

   and from `examples/bottega/context.xml`:

   ```xml
   <entity class="TEtichetta" table="etichette" db="bottega">
     <property name="Nome" not-null="true" unique="true"/>
   </entity>
   ```

   On an empty database `--schema=bottega` then writes `slug text not null unique`, `versione integer not null` and
   `nome text not null unique`. A foreign key is asked for on the link, here with `Into.ForeignKey('CategoriaLegata')` in
   `TProdotto.Mapping`. Declare only what the migrations really create, on every server: the bottega has no lengths
   ([../objects/bottega.md](../objects/bottega.md), "Lengths and constraints").

   Adding a constraint to an existing table is one line on PostgreSQL and MySQL (`alter table … add constraint …`).
   SQLite cannot do it: the table is rebuilt. From `examples/bottega/migrazioni/019_vincoli.sql`:

   ```sql
   create table foto_nuova (
     id integer primary key,
     prodotto_id integer,
     ordine integer,
     originale text,
     constraint fk_foto_prodotto_id foreign key (prodotto_id) references prodotti (id)
   );
   insert into foto_nuova (id, prodotto_id, ordine, originale) select id, prodotto_id, ordine, originale from foto;
   drop table foto;
   alter table foto_nuova rename to foto;
   create index foto_prodotto on foto (prodotto_id, ordine);
   ```

8. **A site on several servers: one folder per server.** The SQL files are not the same everywhere
   (self-numbering keys are written one way on SQLite, another on PostgreSQL, another on MySQL). The
   `driver` attribute says which server a folder is for, like `{vendor}` in the Flyway locations of Spring
   Boot. From `examples/bottega/context.xml`:

   ```xml
   <migrations db="bottega" path="migrazioni"/>
   <migrations db="bottega" driver="postgres" path="migrazioni-postgres"/>
   <migrations db="bottega" driver="mysql" path="migrazioni-mysql"/>
   ```

   The folder for the server of the database wins (the address in `--db` tells which one; `mysql` covers
   MariaDB too); if there is none, the one without `driver`. Only one is ever applied: each folder holds the
   whole schema, and a change is a new file in each of them, with the same number. The same key in the three
   folders:

   ```sql
   -- migrazioni/017_etichette.sql
   id integer primary key,
   -- migrazioni-postgres/017_etichette.sql
   id integer generated by default as identity primary key,
   -- migrazioni-mysql/017_etichette.sql
   id integer primary key auto_increment,
   ```

   The other differences of the bottega (dates, indexed texts) are in
   [../objects/bottega.md](../objects/bottega.md), "On another server".

## Trying it

    ./build.sh compile -m bottega
    examples/bottega/avvia.sh 8091 --dev

At the first start on a new database the program writes one line per applied file (not with `--quiet`); at
the second it applies nothing. The script hands the extra options to the program, so status and draft are
asked like this (neither starts the server nor touches the database):

    examples/bottega/avvia.sh 8091 --migrate-status
    examples/bottega/avvia.sh 8091 --schema=bottega

The first writes lines such as `bottega: 001_catalogo.sql: applicata (20…`; the second, if the classes
miss nothing, writes `-- bottega: alle classi non manca nulla`. The tests of the bottega check the same two
things (`MigrationStatus` and `SchemaDraft` in `examples/bottega/src/test/pascal/bottega.livetests.pas`):

    ./build.sh livetest -m bottega          # expected last line: ALL OK (293 checks)

## Typical errors

- An applied file was modified: the start stops with «la migrazione … è già applicata alla base … ma il
  file è cambiato: una migrazione applicata non si tocca, se ne aggiunge una nuova».
- A new file has a lower number than one already applied: «la migrazione … ha un numero più basso di una
  già applicata alla base …: le migrazioni nuove vanno in coda».
- Two files with the same number, a number used both by a file and by a compiled step, or a `.sql` without
  a number («il nome di una migrazione comincia col suo numero (001_descrizione.sql)») stop the start.
- On SQLite the foreign keys are on, and inside a migration they cannot be turned off (the `PRAGMA` has no effect in
  a transaction): rebuilding a table that others name fails with «FOREIGN KEY constraint failed». Rebuild the
  parents first, while nobody names them yet; if they are already named, the children must be rebuilt too.
- On MySQL and MariaDB `CREATE` and `ALTER` commit by themselves, outside the transaction of the file:
  there one schema change per file is better.
- There are only folders for other servers: «<migrations>: la base «…» usa il driver postgres, ma ci sono
  cartelle di migrazioni solo per: …».
- A compiled step has no checksum: changing it after it was applied does not run it again, with no warning.
  A correction is a new step with a new number.
- A writable `public` property added to an entity is a column: without the migration that creates it the
  start names the missing column («TProdotto: nella tabella prodotti della base «bottega» manca la colonna
  giacenza»). If it must not be in the table it is excluded from the mapping (`Skip`).

## To learn more

- [06-entity-and-dao.md](06-entity-and-dao.md): the stored classes whose tables the migrations create.
- [../technical/data.md](../technical/data.md): "Migrations", all the rules (how statements are split, two
  programs at once, the configuration file).
- [../TECHNICAL.md](../TECHNICAL.md): the options `--migrations`, `--no-migrate`, `--migrate-status`,
  `--schema`.
- [../objects/site-file.md](../objects/site-file.md): the `<migrations>` element.
- [../objects/dao.md](../objects/dao.md): the check of tables and columns at start.
- [../objects/dao-mapping-and-queries.md](../objects/dao-mapping-and-queries.md): "The schema from the
  classes".
