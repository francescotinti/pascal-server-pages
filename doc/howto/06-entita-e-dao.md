# Come mappare un'entità e darle un DAO

[English](../en/howto/06-entity-and-dao.md) · **Italiano**

Alla fine c'è una classe Pascal che sta in una tabella e un DAO che la trova, la elenca, la salva e la
aggiorna senza SQL scritto. Gli esempi sono della bottega (`examples/bottega`), il sito completo. Lo
scheletro fa il passo prima dell'ORM: un `TPspDao` con l'SQL scritto e `MapRow`, che copia la riga nelle
proprietà con lo stesso nome (`examples/scheletro/src/main/pascal/dao/notadao.pas`).

## In Hibernate

In Hibernate una classe diventa un'entità con `@Entity`, `@Table`, `@Id` e `@Column`, i legami con
`@ManyToOne` e `@OneToMany`, e il DAO è un repository (o il DAO di base scritto sopra la `Session`). Qui
il disegno è lo stesso, con due differenze. Blaise non ha riflessione né annotazioni sulle classi: come
la classe sta nella tabella lo dice un metodo, `Mapping`, oppure l'elemento `<entity>` del file del sito
(come un file `hbm.xml`). E un legame non si carica mai da solo: lo carica il DAO quando glielo si chiede.

## I passi

1. **Scrivere la classe col metodo `Mapping`.** Deriva da `TPspBean`; `Into.Table` dice la tabella, e senza
   la classe non è un'entità.
   Da `examples/bottega/src/main/pascal/models/categoriamodel.pas`:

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

   La regola dei nomi: ogni proprietà scrivibile è una colonna, `PrezzoCent` è `prezzo_cent`, la chiave è
   `Id`. Una proprietà `published` è una colonna e si vede nelle pagine; una `public` (qui `Versione`) è
   una colonna e basta. Una proprietà di sola lettura è calcolata e non ha colonna.

2. **Dire la base nel file del sito, o tutta la mappatura.** Le due dichiarazioni si sommano: prima la
   classe, poi il file del sito, che dove dice altro vince.
   Da `examples/bottega/context.xml`:

   ```xml
     <entity class="TCategoria" db="bottega"/>
     …
     <entity class="TPaese" table="paesi" db="bottega" key="Codice" mutable="false"/>
   ```

   `TPaese` (`models/paesemodel.pas`) non ha un metodo `Mapping`: tabella, chiave di testo (`key`) e sola
   lettura (`mutable="false"`) sono tutte qui. Con una chiave di testo i metodi del DAO che prendono una
   chiave hanno il gemello `…ByText`.

3. **Dichiarare nomi diversi, NULL, proprietà senza colonna.** Si dicono solo le eccezioni alla regola.
   Da `examples/bottega/src/main/pascal/models/prodottomodel.pas`:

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

   È un pezzo di `TProdotto.Mapping`, che più sotto dichiara anche il legame con la categoria
   (`Into.Reference('CategoriaLegata', 'CategoriaId')`). `Column` dà un altro nome alla colonna;
   `EmptyIsNull` scrive NULL per zero e testo vuoto (una proprietà di Pascal non è mai «nulla»); `Skip`
   toglie una proprietà dalla tabella. Nel file del sito sono `<column>` e `<skip>`.

4. **Scrivere il DAO.** Deriva da `TPspEntityDao` e dice solo come si crea un oggetto della sua classe; qui
   anche l'ordine delle ricerche che non ne chiedono uno. `NewEntity` è una riga:
   `Result := TCategoria.Create();`.
   Da `examples/bottega/src/main/pascal/dao/categoriadao.pas`:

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

5. **Dichiararlo nel file del sito e farselo consegnare.** Un `<bean>` per DAO, uno per richiesta; in
   `examples/bottega/context.xml` è `<bean id="categorie" class="TCategoriaDao"/>`.
   Chi lo usa ha una proprietà `published` del suo tipo; con `default-autowire="byType"` la riempie il
   motore: la proprietà `Categorie` di `examples/bottega/src/main/pascal/controllers/basecontroller.pas`.

6. **Trovare, salvare, aggiornare.** I metodi ereditati sono `Get`, `Load`, `Exists`, `Count`, `FindAll`,
   `FindFiltered`, `Save`, `Update`, `SaveOrUpdate`, `Delete`; i metodi del sito li chiamano
   (`examples/bottega/src/main/pascal/dao/categoriadao.pas`). `Trova` è una riga:
   `Result := Get(Id, Categoria);`. `Get` riempie un oggetto staccato e dà falso se la riga non c'è. `Crea`
   chiama `Result := Int(Save(Nuova));` dentro un `try` che ferma `EPspDuplicateKey` (uno slug doppio):
   `Save` scrive una riga nuova e dà la chiave scelta dalla base. `Aggiorna` usa `Update`, che riscrive
   tutte le colonne.
   `Delete(Chiave)` non ha un esempio nella bottega (lì `Togli` è un `delete` del linguaggio di query, perché toglie solo una
   categoria vuota): è descritto in [dao.md](../oggetti/dao.md).

7. **Dichiarare un oggetto legato e una lista.** `Reference` è il molti a uno, `Children` l'uno a molti; le
   due proprietà vogliono `write`, e l'altra classe la sua tabella. Da `TOrdine.Mapping` in
   `examples/bottega/src/main/pascal/models/ordinemodel.pas`:

   ```pascal
     Into.Table('ordini');
     { … }
     { il paese: la colonna paese contiene la sua chiave, che è un testo }
     Into.Reference('Nazione', 'Paese');
     { il legame: le righe hanno il numero dell'ordine in ordine_id, e si leggono nell'ordine in cui sono nate }
     Into.Children('Voci', 'OrdineId', 'Id');
   ```

   Leggere un ordine non legge le sue righe: le chiede chi legge, qui con `join fetch` nel linguaggio di
   query (`TOrdineDao.Trova` in `examples/bottega/src/main/pascal/dao/ordinedao.pas`; la guida
   [08-query.md](08-query.md) lo mostra).
   Gli altri modi (`LoadReference`, `LoadChildren`, `Fetch` sull'esempio, `Need`) sono in
   [dao-mappatura-e-query.md](../oggetti/dao-mappatura-e-query.md), «Associazioni».

## Provarlo

    ./build.sh compile -m bottega
    examples/bottega/avvia.sh 8091 --dev

`build.sh` rifà anche i file di `generated/`, che danno al motore l'accesso alle proprietà. All'avvio il
server prova ogni classe mappata contro la base, dopo le migrazioni: se parte, tabelle e colonne ci sono.
Le prove del sito: `./build.sh livetest -m bottega`, attesa la riga «ALL OK (293 checks)».

## Errori tipici

- Una colonna che manca ferma l'avvio, con tutte le mancanze insieme, una per riga: «TProdotto: nella
  tabella prodotti della base «bottega» manca la colonna giacenza». Guarda i nomi, non i tipi.
- Una proprietà `public` scrivibile di un tipo semplice è una colonna: aggiunta a un'entità senza
  `auto="false"` va esclusa con `Skip`, o l'avvio dice la colonna che manca.
- Una colonna NULL si legge zero o testo vuoto, e `Update` la riscriverebbe così: dove il NULL conta si
  dichiara `EmptyIsNull`.
- Un campo `private` da solo non si conserva: serve una `property` con `read` e `write` (l'accesso lo
  scrive il generatore, che legge le dichiarazioni).
- Tabella e colonne entrano nel testo dell'SQL: sono accettati solo nomi semplici (lettere, cifre,
  trattini bassi).

## Per saperne di più

- [../oggetti/dao.md](../oggetti/dao.md): il DAO generico, la chiave di testo, il controllo all'avvio.
- [../oggetti/dao-mappatura-e-query.md](../oggetti/dao-mappatura-e-query.md): proprietà `public`,
  `auto="false"`, enumerazioni, formule, filtro fisso, associazioni.
- [../oggetti/file-del-sito.md](../oggetti/file-del-sito.md): `<entity>` e `<bean>`.
- [07-sessione.md](07-sessione.md), [08-query.md](08-query.md): oggetti seguiti e ricerche.
