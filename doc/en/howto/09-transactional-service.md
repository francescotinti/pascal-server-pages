# How to write a service with declared transactions

**English** · [Italiano](../../howto/09-servizio-transazionale.md)

At the end there is a service that calls several DAOs inside a single transaction, declared on the method:
if something fails halfway, nothing stays written.

## In Spring

It is the `@Service` with a `@Transactional` method; the options correspond to `readOnly` and to the
propagations `REQUIRED` (the default) and `REQUIRES_NEW`. The main difference: Blaise has no proxies. The
generator writes a subclass that overrides every method carrying the attribute, and that subclass is what
the site file creates. Two things follow: the object must be created by the site file, never by hand; and
a call from inside the same object goes through the transaction (in Spring it would bypass the proxy).

## The steps

1. **Write the service.** It derives from `TPspService`; it receives the DAOs in `published` properties;
   the `[Transactional]` attribute goes before a `virtual` method, `public` or `protected`.
   From `examples/bottega/src/main/pascal/services/productservice.pas`:

   ```pascal
     TProductService = class(TPspService)
     private
       FProducts: TProdottoDao;
       FSheets: TSchedaTecnicaDao;
       procedure WriteSheet(ProductId: Int; Draft: TProductDraft);
     public
       { Un prodotto nuovo, fuori vendita: restituisce il suo numero. }
       [Transactional('db=bottega')]
       function CreateProduct(Draft: TProductDraft): Int; virtual;
       { … }
     published
       { i DAO: li mette qui il motore (context.xml) }
       property Products: TProdottoDao read FProducts write FProducts;
       property Sheets: TSchedaTecnicaDao read FSheets write FSheets;
     end;
   …
   function TProductService.CreateProduct(Draft: TProductDraft): Int;
   begin
     Result := FProducts.Crea(Draft.Name, Draft.Description, Draft.Slug, Draft.Colour, Draft.CategoryId,
       Draft.PriceCents, Draft.Stock, Draft.WeightGrams);
     WriteSheet(Result, Draft);
   end;
   ```

   The method is written with its own parameters and opens or closes nothing. The DAO methods called
   inside (`TProdottoDao.Crea` has `[Transactional]` itself) join the open transaction: commit and
   rollback belong to the outer one.

2. **Declare it in the site file.** One per request; with `default-autowire="byType"` it receives the DAOs
   by type.
   From `examples/bottega/context.xml`:

   ```xml
     <bean id="productService" class="TProductService"/>
   ```

   The service's unit must be given to the generator with the others: the generator writes the subclass.

3. **Have it delivered.** Whoever uses it has a `published` property of its type and calls the method.
   From `examples/bottega/src/main/pascal/controllers/admin/adminprodotticontroller.pas`:

   ```pascal
       property ProductService: TProductService read FProductService write FProductService;
   …
     { il prodotto, le sue caratteristiche e le sue etichette: tutto o niente (il servizio) }
     Id := ProductService.CreateProduct(Bozza(Centesimi, Giacenza, PesoG, CategoriaId));
   ```

4. **Look at what the generator writes.** The class `TProductService_Transactional` overrides the method and
   calls it inside the transaction. From `examples/bottega/src/main/pascal/generated/bottegabeans.pas`,
   written by `build.sh`, not by hand:

   ```pascal
     try
       Scope_ := PspTransactionEnter(Self.Db(), '', 'TProductService.CreateProduct', 'db=bottega');
       Result := inherited CreateProduct(Draft);
       PspTransactionLeave(Scope_);
     except
       on Error_: Exception do
       begin
         PspTransactionFail(Scope_, Error_);
         raise;
       end;
     end;
   ```

   It opens, runs, commits; on an exception it rolls back and re-raises. A database error comes out as
   `EPspDataError` or `EPspDuplicateKey`, a site error passes as it is. Before the commit the generic DAO
   writes what has changed in the tracked objects. If a method called inside fails, the transaction is no
   longer committed even if the outer code catches the exception.

5. **Do the same on a DAO.** The attribute also works on the methods of a DAO. A site exception rolls the
   transaction back and reaches the caller, which can catch it **outside** the method
   `TOrdineDao.Crea` calls `Scrivi`, which has `[Transactional]`.
   From `examples/bottega/src/main/pascal/dao/ordinedao.pas`:

   ```pascal
     try
       { tutto o niente: se Scrivi solleva un'eccezione, la sua transazione è annullata e l'eccezione arriva qui }
       Result := Scrivi(Carrello, Dati, Spedizione, SpedizioneCent, Modo);
     except
       on E: EGiacenzaFinita do
         Result := '';
     end;
   ```

   The database is the DAO's (for a `TPspEntityDao` the one of its class); for a service the only database
   of the site, or the one named with `'db=name'`, as `TProductService` does.

6. **Choose the options.** In parentheses, separated by a comma: `'read-only'`, `'requires-new'`,
   `'db=name'`. In the bottega `TProductService` uses `'db=bottega'` and `TSummaryService` (the sales summary,
   `services/summaryservice.pas`) is read-only: `[Transactional('read-only, db=bottega')]` on
   `procedure ReadSales(Summary: TSalesSummary); virtual;`. `'requires-new'` is only in the engine's tests. From
   `motore/src/test/pascal/testcontrollers.pas`:

   ```pascal
       { di sola lettura: leggere va, scrivere no }
       [Transactional('read-only')]
       function ContaInLettura: Int; virtual;
       { … }
       { una transazione sua, che non dipende da quella di chi chiama }
       [Transactional('requires-new')]
       procedure UnoAParte(const Nome: string); virtual;
   ```

   With `'read-only'` a write is refused (`EPspDataError`) and the generic DAO does not write. With
   `'requires-new'` the method has a transaction of its own on another connection, which commits or rolls
   back by itself: it is for what must stay even if the rest is rolled back (a log row).

7. **Wrap only a piece of a method in a transaction: `InTransaction`.** `InTransaction(Database, @Method)`
   of `TPspDao` opens the transaction around a method without parameters, with the same rules (it too joins
   the open one). The example sites use the attribute today: `InTransaction` is described in
   [dao.md](../objects/dao.md).

## Trying it

    ./build.sh compile -m bottega
    ./build.sh livetest -m bottega

Expected line "ALL OK (285 checks)". The test (`examples/bottega/src/test/pascal/bottega.livetests.pas`,
«prodotto: se il salvataggio fallisce a metà non resta scritto nulla») makes the database refuse a write
halfway through `SaveProduct` and demands that name and features go back to what they were.

## Typical errors

- Creating the object by hand stops the build: «…: TClasse.Create: la classe ha metodi [Transactional], e la
  transazione la apre solo l'oggetto che crea il file del sito (<bean>): creato a mano girerebbe senza.
  Fattelo consegnare in una proprietà published». The check only sees the units given to the generator: in
  the program and in the site's tests `TClasse.Create` gives the class without a transaction, and nobody
  warns.
- «un metodo [Transactional] dev'essere virtual: la transazione la apre una sottoclasse che lo ridefinisce».
- «[Transactional] vale per i metodi di un DAO o di un servizio (una classe che deriva da TPspDao o da
  TPspService)»: not on a controller nor on an object for the pages.
- With `'requires-new'` on SQLite, if the outer transaction has already written, the new one cannot write:
  whoever wrote holds the file until the end. On an in-memory SQLite database it is an error.
- The object's `ClassName` is the subclass's: the name written in the site is `PspSiteClassName(Object)`.

## To learn more

- [../objects/dao.md](../objects/dao.md): "Declared transactions", the options, `InTransaction`.
- [../objects/site-file.md](../objects/site-file.md): `<bean>`, `scope`, who receives what.
- [06-entity-and-dao.md](06-entity-and-dao.md), [07-session.md](07-session.md): DAOs and tracked objects.
