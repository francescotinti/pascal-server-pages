# How to declare site objects and inject them

**English** · [Italiano](../../howto/04-oggetti-e-iniezione.md)

At the end the views find the objects of the site by name, and controllers, interceptors and services receive
the DAOs and services they need without creating them: who holds whom is stated in one file, `context.xml`.

## In Spring

It is the `applicationContext.xml`: `<bean id class>`, `<property name ref>`, `autowire="byType"`, and
`@Autowired` on a property. The main differences: the lifetime of an object, if nothing else is written, is
the request (`scope="request"`) and not `singleton`; the receiver declares it with a writable `published`
property, and the file only knows properties; the classes are compiled into the program, and how to create
and fill them by name is written by a generator during the build, because Blaise does not keep enough to do
it while the program runs.

## The steps

1. **Write a class the views see.** The class derives from `TPspBean` (unit `pspbean`). The views see the
   methods and properties of the `published` section, inherited ones too, and nothing else. From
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

2. **Give it a name in the site file.** `<object>` gives the views a variable, and the same object to the
   controller with `Bean('Nota')`; it is created at every page execution, even if the page does not use it, so
   the constructor must be light. `<class>` registers a class that another object returns (here
   `Pagina.Nota(Indice)`), and goes before whoever names it. From `examples/scheletro/context.xml`:

   ```xml
   <class name="TNota"/>
   <object name="Pagina" class="TPagina"/>
   <object name="Nota" class="TNota"/>
   ```

3. **Let the generator do its part.** The link between the classes and their name is written by
   `tools/pspbeans`, which reads the `published` section and writes a Pascal unit. In the repository
   `./build.sh` does it at every build, before compiling (the `generate` goal; what each site gets is in
   `pasbuild-plugins.properties`: models, DAOs, controllers, services). The written file lives in
   `src/main/pascal/generated/`, is not edited by hand, and if it changes it goes into the commit. The program
   names it in its `uses` (`scheletrobeans` in `examples/scheletro/src/main/pascal/scheletro.pas`). From
   `doc/OGGETTI.md`, the call:

   ```
   tools/pspbeans/target/pspbeans --unit=negoziobeans --output=…/generated/negoziobeans.pas carrello.pas
   ```

4. **Declare a DAO and who receives it.** The DAO is a class deriving from `TPspDao` (`TNotaDao` in
   `examples/scheletro/src/main/pascal/dao/notadao.pas`). Whoever wants it says so with a writable `published`
   property. From `examples/scheletro/src/main/pascal/controllers/basecontroller.pas`:

   ```pascal
   published
     { Il DAO degli appunti: lo dichiara context.xml e lo mette qui il motore prima di chiamare il
       controller (l'@Autowired di Spring). }
     property Note: TNotaDao read FNote write FNote;
   ```

   The site file connects them. From `examples/scheletro/context.xml`:

   ```xml
   <bean id="note" class="TNotaDao"/>
   …
   <bean class="THomeController">
     <property name="Note" ref="note"/>
   </bean>
   ```

   `<bean id class>` declares a DAO or a service. `<bean class>` without `id` says how to fill a controller,
   an interceptor or the error class. A property can also receive a written value: `<property name value>`,
   for `string`, integers, `Boolean` and `Float64`.

5. **Hand over by type, without listing.** From `examples/bottega/context.xml`:

   ```xml
   <beans default-autowire="byType">
   …
     <bean id="categorie" class="TCategoriaDao"/>
     <bean id="prodotti" class="TProdottoDao"/>
   ```

   With `default-autowire="byType"` every `published` property not named receives on its own the only declared
   object of its type. The base class of the bottega's controllers declares its properties once, and whoever
   derives from it has them all. From `examples/bottega/src/main/pascal/controllers/basecontroller.pas`:

   ```pascal
   property Categorie: TCategoriaDao read FCategorie write FCategorie;
   property Prodotti: TProdottoDao read FProdotti write FProdotti;
   ```

6. **Declare a service and choose its lifetime.** A service derives from `TPspService` and receives the DAOs
   in the same way. From `examples/bottega/src/main/pascal/services/productservice.pas`:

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

   In the site file, from `examples/bottega/context.xml`:

   ```xml
   <bean id="productService" class="TProductService"/>
   …
   <bean id="uploads" class="TUploadFolderCheck" scope="singleton" autowire="no"/>
   ```

   Without `scope` the object is one per request: the same for all those that receive it in that request,
   created only if someone asks for it. `scope="singleton"` is one for the whole server, created at start-up,
   and only holds for a service: it is shared by requests running together, has neither `Db()` nor a session,
   and cannot hold an object of a request.

## Trying it

    ./build.sh compile -m scheletro
    examples/scheletro/avvia.sh 8080 --dev

The site file is checked in full at start-up: if the program starts, every class named exists and every
property of an object type has received something. To see the check: change `ref="note"` into a name that is
not there and restart; the program stops saying the file, the element and the reason.

    ./build.sh livetest -m scheletro       # expected last line: ALL OK (10 checks)

## Typical errors

- `… la proprietà «Note» (TNotaDao) resta vuota: serve <property name="Note" ref="…"/> oppure
  autowire="byType"`: a property of an object type that nobody fills stops the start-up (in Blaise using a
  `nil` is not an exception: the program crashes).
- `… resta vuota: nessun oggetto dichiarato è un TNotaDao (manca un <bean id="…" class="TNotaDao"/>)`: with
  `byType`, no candidate.
- `… ci sono più oggetti del tipo … (a, b): va scelto con <property name="…" ref="…"/>`: with `byType`,
  several candidates.
- `la classe … non è fra quelle descritte dal generatore`: the unit of the class is not among those given to
  `pspbeans`, or the name is wrong.
- A DAO or a service with `[Transactional]` methods created by hand (`TClasse.Create`) has no transaction,
  and in a unit read by the generator it is a build error: ask the site file for it.

## To learn more

- [../OBJECTS.md](../OBJECTS.md): classes for the pages, the generator, the allowed types, the lifetime.
- [../objects/site-file.md](../objects/site-file.md): all the elements of the file, `scope`, `autowire`,
  health checks, background jobs.
- [../objects/dao.md](../objects/dao.md): `TPspDao`, the generic DAO, declared transactions.
- [../objects/bottega.md](../objects/bottega.md): how a whole site is organised, with the comparison with
  Spring MVC.
- [09-transactional-service.md](09-transactional-service.md): a service with declared transactions.
- [06-entity-and-dao.md](06-entity-and-dao.md): entities and DAOs.
