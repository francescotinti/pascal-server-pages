# Come cambiare lo schema con le migrazioni

[English](../en/howto/11-migrations.md) · **Italiano**

Alla fine lo schema della base sta in file numerati accanto al sito: il programma applica all'avvio quelli che
la base non ha ancora, e un cambio dello schema è un file nuovo in coda.

## In Spring e Hibernate

È Flyway: script con la versione nel nome, applicati una volta sola e in ordine, una tabella che ricorda
quali e con quale impronta. Qui la tabella è `psp_migrations`, i file si chiamano `001_descrizione.sql`, e li
applica il programma del sito stesso, all'avvio, prima della prima richiesta. Il confronto fra classi e
tabelle è l'`hbm2ddl.auto=validate` di Hibernate; l'`update` non c'è: ciò che manca si scrive come bozza
(`--schema`) e diventa una migrazione a mano.

## I passi

1. **Dire dov'è la cartella.** Nel file del sito, una riga per base. Da `examples/scheletro/context.xml`:

   ```xml
   <!-- Lo schema della base: i file SQL numerati della cartella migrazioni/, accanto a questo file.
        All'avvio il programma applica quelli che la base non ha ancora, in ordine. -->
   <migrations db="scheletro" path="migrazioni"/>
   ```

   `db` è il nome di una base data con `--db` (in `examples/scheletro/avvia.sh`: `--db=scheletro="$DBFILE"`);
   `path` parte dalla cartella del file del sito. In alternativa, sulla riga di comando:
   `--migrations=NOME=CARTELLA`. La stessa base dichiarata in tutti e due i posti ferma l'avvio.

2. **Scrivere il primo file.** Il nome è un numero, un trattino basso o alto, una descrizione, `.sql`; conta
   il numero. Da `examples/scheletro/migrazioni/001_note.sql`:

   ```sql
   create table if not exists note (
     id integer primary key,
     titolo text not null,
     testo text,
     creata text
   );
   ```

   Ogni file gira in una transazione sua, insieme alla riga che lo segna applicato: nel file non si scrivono
   `BEGIN` e `COMMIT`. Le istruzioni si separano col punto e virgola.

3. **Per un cambio, aggiungere un file in coda.** Un file applicato non si tocca più: se ne conserva
   l'impronta. Da `examples/bottega/migrazioni/016_versione_categorie.sql`:

   ```sql
   alter table categorie add column versione integer not null default 0;
   ```

4. **Eseguire un file solo se serve.** Per una base nata prima delle migrazioni, un commento in testa dice
   la domanda: le istruzioni girano solo se dà 0, e in tutti e due i casi il file risulta applicato. Da
   `examples/bottega/migrazioni/007_in_vendita.sql`:

   ```sql
   -- run-if-zero: select count(*) from pragma_table_info('prodotti') where name = 'in_vendita'
   -- Un prodotto non si cancella: si toglie dalla vendita. Quelli che c'erano sono tutti in vendita.
   alter table prodotti add column in_vendita integer;
   update prodotti set in_vendita = 1;
   ```

5. **Per i dati che l'SQL non sa calcolare, una migrazione `.psp`.** Sta nella stessa cartella e nella stessa
   numerazione; la esegue l'interprete delle pagine, con `DB` e le funzioni delle pagine, nella transazione
   della migrazione. Da `examples/bottega/migrazioni/010_indirizzi_riempiti.psp` (`UrlSlug` è una funzione
   delle pagine):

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

   Un passo compilato si registra invece nel programma, prima di avviare il server, con un numero che nessun
   file usa. Da `examples/bottega/src/main/pascal/bottega.pas`:

   ```pascal
   PspAddMigrationStep('bottega', 11, '011 token', TPspTokenTableStep.Create());
   ```

   Un passo compilato sa anche fermarsi con un messaggio suo. È utile prima di un file che aggiunge vincoli a
   tabelle piene: nella bottega il passo 018 (`examples/bottega/src/main/pascal/constraintcheck.pas`) guarda le righe
   che ci sono e, se qualcuna non va, solleva un'eccezione che le nomina; il file `019_vincoli.sql` viene dopo.

6. **Guardare a che punto è la base.** `--migrate-status` scrive una riga per file col suo stato
   («applicata» con l'ora, «da applicare», «applicata, ma il file è cambiato», «applicata, il file non c'è
   più», «fuori ordine») e esce senza toccare nulla: esito 0 se è tutto applicato, 1 se manca qualcosa. Non è
   una pagina del sito: è un comando.

7. **Dopo una proprietà o una classe nuova, farsi scrivere la bozza.** All'avvio, dopo le migrazioni, il
   server confronta ogni classe conservata con la base: una tabella o una colonna che manca ferma l'avvio.
   `--schema=NOME` scrive le `create table` e le `alter table … add column` che mancano e esce (esito 0 se
   non manca nulla, 1 se ha scritto istruzioni). Non applica nulla: il testo si legge, si corregge
   (valori predefiniti, indici a scelta, `unique` su più colonne: la mappatura non li conosce) e si salva a
   mano come file col numero successivo.
   Lunghezze e vincoli ci sono se la classe li dichiara, nel metodo `Mapping` (`Length`, `NotNull`, `Unique`,
   `ForeignKey`) o nel file del sito:

   | In Hibernate | Nel file del sito |
   |---|---|
   | `@Column(length = 80, nullable = false, unique = true)` | `<property name="Nome" length="80" not-null="true" unique="true"/>` |
   | `@JoinColumn(foreignKey = @ForeignKey(…))` | `<reference property="Categoria" by="CategoriaId" foreign-key="true"/>` |

   Hibernate crea sempre le chiavi esterne; qui sono a richiesta. Un `not null` su una colonna aggiunta a
   una tabella che c'è già esce come commento `-- …`: dice che cosa eseguire dopo aver dato un valore alle
   righe. Nessuno dei vincoli è controllato prima di scrivere: è la base che rifiuta.

   Da `examples/bottega/src/main/pascal/models/categoriamodel.pas` (il metodo `Mapping` di `TCategoria`):

   ```pascal
   Into.Unique('Slug');
   Into.NotNull('Slug');
   Into.NotNull('Nome');
   Into.NotNull('Versione');
   ```

   e da `examples/bottega/context.xml`:

   ```xml
   <entity class="TEtichetta" table="etichette" db="bottega">
     <property name="Nome" not-null="true" unique="true"/>
   </entity>
   ```

   Su una base vuota `--schema=bottega` scrive allora `slug text not null unique`, `versione integer not null` e
   `nome text not null unique`. Una chiave esterna si chiede sul legame, qui con `Into.ForeignKey('CategoriaLegata')` in
   `TProdotto.Mapping`. Si dichiara solo ciò che le migrazioni creano davvero, su ogni server: la bottega non ha
   lunghezze ([../oggetti/bottega.md](../oggetti/bottega.md), «Lunghezze e vincoli»).

   Aggiungere un vincolo a una tabella che c'è è una riga su PostgreSQL e MySQL (`alter table … add constraint …`).
   SQLite non lo sa fare: la tabella si rifà. Da `examples/bottega/migrazioni/019_vincoli.sql`:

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

8. **Un sito su più server: una cartella per server.** I file SQL non sono gli stessi dappertutto (le chiavi
   che si numerano da sole si scrivono in un modo su SQLite, in un altro su PostgreSQL, in un altro su
   MySQL). L'attributo `driver` dice per quale server vale una cartella, come `{vendor}` nei percorsi di
   Flyway in Spring Boot. Da `examples/bottega/context.xml`:

   ```xml
   <migrations db="bottega" path="migrazioni"/>
   <migrations db="bottega" driver="postgres" path="migrazioni-postgres"/>
   <migrations db="bottega" driver="mysql" path="migrazioni-mysql"/>
   ```

   Vince la cartella del server della base (lo dice l'indirizzo di `--db`; `mysql` vale anche per MariaDB);
   se non c'è, quella senza `driver`. Se ne applica sempre una sola: ogni cartella contiene lo schema
   intero, e un cambio è un file nuovo in ognuna, con lo stesso numero. La stessa chiave nelle tre cartelle:

   ```sql
   -- migrazioni/017_etichette.sql
   id integer primary key,
   -- migrazioni-postgres/017_etichette.sql
   id integer generated by default as identity primary key,
   -- migrazioni-mysql/017_etichette.sql
   id integer primary key auto_increment,
   ```

   Le altre differenze della bottega (date, testi con un indice) sono in
   [../oggetti/bottega.md](../oggetti/bottega.md), «Su un altro server».

## Provarlo

    ./build.sh compile -m bottega
    examples/bottega/avvia.sh 8091 --dev

Al primo avvio su una base nuova il programma scrive una riga per ogni file applicato (non con `--quiet`); al
secondo non applica nulla. Lo script passa al programma le opzioni in più, quindi stato e bozza si chiedono
così (nessuno dei due avvia il server né tocca la base):

    examples/bottega/avvia.sh 8091 --migrate-status
    examples/bottega/avvia.sh 8091 --schema=bottega

Il primo scrive righe come `bottega: 001_catalogo.sql: applicata (20…`; il secondo, se alle classi non
manca nulla, scrive `-- bottega: alle classi non manca nulla`. Le stesse due cose le controllano le prove
della bottega (`MigrationStatus` e `SchemaDraft` in `examples/bottega/src/test/pascal/bottega.livetests.pas`):

    ./build.sh livetest -m bottega          # ultima riga attesa: ALL OK (293 checks)

## Errori tipici

- Un file già applicato è stato modificato: l'avvio si ferma con «la migrazione … è già applicata alla base …
  ma il file è cambiato: una migrazione applicata non si tocca, se ne aggiunge una nuova».
- Un file nuovo ha un numero più basso di uno già applicato: «la migrazione … ha un numero più basso di una
  già applicata alla base …: le migrazioni nuove vanno in coda».
- Due file con lo stesso numero, un numero usato sia da un file sia da un passo compilato, o un `.sql` senza
  numero («il nome di una migrazione comincia col suo numero (001_descrizione.sql)») fermano l'avvio.
- Su SQLite le chiavi esterne sono accese, e dentro una migrazione non si possono spegnere (il `PRAGMA` in una
  transazione non vale): rifare una tabella che altre nominano fallisce con «FOREIGN KEY constraint failed». Si
  rifanno prima i padri, quando nessuno li nomina ancora; se sono già nominati, anche i figli vanno rifatti.
- Su MySQL e MariaDB `CREATE` e `ALTER` si confermano da sé, fuori dalla transazione del file: lì conviene
  un cambio di schema per file.
- Ci sono solo cartelle per altri server: «<migrations>: la base «…» usa il driver postgres, ma ci sono
  cartelle di migrazioni solo per: …».
- Un passo compilato non ha impronta: cambiarlo dopo l'applicazione non lo fa rieseguire, senza alcun
  avviso. Una correzione è un passo nuovo con un numero nuovo.
- Una proprietà `public` scrivibile aggiunta a un'entità è una colonna: senza la migrazione che la crea
  l'avvio dice la colonna che manca («TProdotto: nella tabella prodotti della base «bottega» manca la colonna
  giacenza»). Se non deve stare nella tabella va esclusa dalla mappatura (`Skip`).

## Per saperne di più

- [06-entita-e-dao.md](06-entita-e-dao.md): le classi conservate, di cui le migrazioni creano le tabelle.
- [../tecnico/dati.md](../tecnico/dati.md): «Migrazioni», tutte le regole (taglio delle istruzioni, due
  programmi insieme, file di configurazione).
- [../TECNICO.md](../TECNICO.md): le opzioni `--migrations`, `--no-migrate`, `--migrate-status`, `--schema`.
- [../oggetti/file-del-sito.md](../oggetti/file-del-sito.md): l'elemento `<migrations>`.
- [../oggetti/dao.md](../oggetti/dao.md): il controllo all'avvio di tabelle e colonne.
- [../oggetti/dao-mappatura-e-query.md](../oggetti/dao-mappatura-e-query.md): «Lo schema dalle classi».
