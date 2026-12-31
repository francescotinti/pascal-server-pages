# Come dichiarare oggetti del sito e iniettarli

[English](../en/howto/04-beans-and-injection.md) · **Italiano**

Alla fine le viste trovano gli oggetti del sito per nome, e controller, intercettori e servizi ricevono i DAO
e i servizi di cui hanno bisogno senza crearli: chi tiene chi lo dice un file solo, `context.xml`.

## In Spring

È l'`applicationContext.xml`: `<bean id class>`, `<property name ref>`, `autowire="byType"`, e
l'`@Autowired` su una proprietà. Le differenze principali: la durata di un oggetto, se non si scrive altro, è
la richiesta (`scope="request"`) e non `singleton`; chi riceve lo dichiara con una proprietà `published`
scrivibile, e il file conosce solo le proprietà; le classi sono compilate nel programma, e come crearle e
riempirle per nome lo scrive un generatore durante la build, perché Blaise non conserva abbastanza per farlo
mentre il programma gira.

## I passi

1. **Scrivere una classe che le viste vedono.** La classe deriva da `TPspBean` (unità `pspbean`). Le viste
   vedono i metodi e le proprietà della sezione `published`, anche ereditati, e nient'altro. Da
   `examples/scheletro/src/main/pascal/models/notamodel.pas`:

   ```pascal
   type
     TNota = class(TPspBean)
     { … }
     published
       property Id: Int read FId write FId;
       property Titolo: string read FTitolo write FTitolo;
       property Testo: string read FTesto write FTesto;
       property Creata: TDateTime read FCreata write FCreata;
     end;
   ```

2. **Darle un nome nel file del sito.** `<object>` dà una variabile alle viste, e lo stesso oggetto al
   controller con `Bean('Nota')`; è creato a ogni esecuzione di pagina, anche se la pagina non lo usa, quindi
   il costruttore dev'essere leggero. `<class>` registra una classe che un altro oggetto restituisce (qui
   `Pagina.Nota(Indice)`), e va prima di chi la nomina. Da `examples/scheletro/context.xml`:

   ```xml
   <class name="TNota"/>
   <object name="Pagina" class="TPagina"/>
   <object name="Nota" class="TNota"/>
   ```

3. **Lasciar fare al generatore.** Il collegamento fra le classi e il loro nome lo scrive `tools/pspbeans`,
   che legge la sezione `published` e scrive un'unità Pascal. Nel repository lo fa `./build.sh` a ogni build,
   prima di compilare (il goal `generate`; che cosa riceve ogni sito è in `pasbuild-plugins.properties`:
   modelli, DAO, controller, servizi). Il file scritto sta in `src/main/pascal/generated/`, non si modifica a
   mano, e se cambia va nel commit. Il programma lo nomina nella sua `uses` (`scheletrobeans` in
   `examples/scheletro/src/main/pascal/scheletro.pas`). Da `doc/OGGETTI.md`, la chiamata:

   ```
   tools/pspbeans/target/pspbeans --unit=negoziobeans --output=…/generated/negoziobeans.pas carrello.pas
   ```

4. **Dichiarare un DAO e chi lo riceve.** Il DAO è una classe che deriva da `TPspDao` (`TNotaDao` in
   `examples/scheletro/src/main/pascal/dao/notadao.pas`). Chi lo vuole lo dice con una proprietà `published`
   scrivibile. Da `examples/scheletro/src/main/pascal/controllers/basecontroller.pas`:

   ```pascal
   published
     { Il DAO degli appunti: lo dichiara context.xml e lo mette qui il motore prima di chiamare il
       controller (l'@Autowired di Spring). }
     property Note: TNotaDao read FNote write FNote;
   ```

   Il file del sito li collega. Da `examples/scheletro/context.xml`:

   ```xml
   <bean id="note" class="TNotaDao"/>
   …
   <bean class="THomeController">
     <property name="Note" ref="note"/>
   </bean>
   ```

   `<bean id class>` dichiara un DAO o un servizio. `<bean class>` senza `id` dice come riempire un
   controller, un intercettore o la classe degli errori. Una proprietà riceve anche un valore scritto:
   `<property name value>`, per `string`, interi, `Boolean` e `Float64`.

5. **Consegnare per tipo, senza elencare.** Da `examples/bottega/context.xml`:

   ```xml
   <beans default-autowire="byType">
   …
     <bean id="categorie" class="TCategoriaDao"/>
     <bean id="prodotti" class="TProdottoDao"/>
   ```

   Con `default-autowire="byType"` ogni proprietà `published` non nominata riceve da sola l'unico oggetto
   dichiarato del suo tipo. La classe base dei controller della bottega dichiara le sue proprietà una volta, e
   chi ne deriva le ha tutte. Da `examples/bottega/src/main/pascal/controllers/basecontroller.pas`:

   ```pascal
   property Categorie: TCategoriaDao read FCategorie write FCategorie;
   property Prodotti: TProdottoDao read FProdotti write FProdotti;
   ```

6. **Dichiarare un servizio e sceglierne la durata.** Un servizio deriva da `TPspService` e riceve i DAO allo
   stesso modo. Da `examples/bottega/src/main/pascal/services/productservice.pas`:

   ```pascal
   TProductService = class(TPspService)
   { … }
   public
     [Transactional('db=bottega')]
     function CreateProduct(Draft: TProductDraft): Int; virtual;
   { … }
   published
     property Products: TProdottoDao read FProducts write FProducts;
     property Sheets: TSchedaTecnicaDao read FSheets write FSheets;
   end;
   ```

   Nel file del sito, da `examples/bottega/context.xml`:

   ```xml
   <bean id="productService" class="TProductService"/>
   …
   <bean id="uploads" class="TUploadFolderCheck" scope="singleton" autowire="no"/>
   ```

   Senza `scope` l'oggetto è uno per richiesta: lo stesso per tutti quelli che lo ricevono in quella
   richiesta, creato solo se qualcuno lo chiede. `scope="singleton"` è uno per tutto il server, creato
   all'avvio, e vale solo per un servizio: è condiviso da richieste che corrono insieme, non ha `Db()` né
   sessione, e non può tenere un oggetto di una richiesta.

## Provarlo

    ./build.sh compile -m scheletro
    examples/scheletro/avvia.sh 8080 --dev

Il file del sito è controllato tutto all'avvio: se il programma parte, ogni classe nominata esiste e ogni
proprietà di tipo oggetto ha ricevuto qualcosa. Per vedere il controllo: cambiare `ref="note"` in un nome che
non c'è e riavviare; il programma si ferma dicendo il file, l'elemento e il motivo.

    ./build.sh livetest -m scheletro       # ultima riga attesa: ALL OK (10 checks)

## Errori tipici

- `… la proprietà «Note» (TNotaDao) resta vuota: serve <property name="Note" ref="…"/> oppure
  autowire="byType"`: una proprietà di tipo oggetto che nessuno riempie ferma l'avvio (in Blaise usare un
  `nil` non è un'eccezione: cade il programma).
- `… resta vuota: nessun oggetto dichiarato è un TNotaDao (manca un <bean id="…" class="TNotaDao"/>)`: con
  `byType`, nessun candidato.
- `… ci sono più oggetti del tipo … (a, b): va scelto con <property name="…" ref="…"/>`: con `byType`, più
  candidati.
- `la classe … non è fra quelle descritte dal generatore`: l'unità della classe non è fra quelle date a
  `pspbeans`, o il nome è sbagliato.
- Un DAO o un servizio con metodi `[Transactional]` creato a mano (`TClasse.Create`) non ha la transazione, e
  in un'unità letta dal generatore è un errore alla build: si chiede al file del sito.

## Per saperne di più

- [../OGGETTI.md](../OGGETTI.md): le classi per le pagine, il generatore, i tipi ammessi, la durata.
- [../oggetti/file-del-sito.md](../oggetti/file-del-sito.md): tutti gli elementi del file, `scope`,
  `autowire`, i controlli dello stato di salute, i lavori in sottofondo.
- [../oggetti/dao.md](../oggetti/dao.md): `TPspDao`, il DAO generico, le transazioni dichiarate.
- [../oggetti/bottega.md](../oggetti/bottega.md): come è organizzato un sito intero, col confronto con Spring MVC.
- [09-servizio-transazionale.md](09-servizio-transazionale.md): un servizio con le transazioni dichiarate.
- [06-entita-e-dao.md](06-entita-e-dao.md): entità e DAO.
