# Come scrivere un servizio con le transazioni dichiarate

[English](../en/howto/09-transactional-service.md) · **Italiano**

Alla fine c'è un servizio che chiama più DAO dentro una transazione sola, dichiarata sul metodo: se
qualcosa fallisce a metà non resta scritto nulla.

## In Spring

È lo `@Service` con un metodo `@Transactional`; le opzioni corrispondono a `readOnly` e alle propagazioni
`REQUIRED` (quella di sempre) e `REQUIRES_NEW`. La differenza principale: Blaise non ha proxy. Il
generatore scrive una sottoclasse che ridefinisce ogni metodo con l'attributo, ed è lei che il file del
sito crea. Ne seguono due cose: l'oggetto va creato dal file del sito, mai a mano; e una chiamata
dall'interno dello stesso oggetto passa dalla transazione (in Spring scavalcherebbe il proxy).

## I passi

1. **Scrivere il servizio.** Deriva da `TPspService`; riceve i DAO in proprietà `published`; l'attributo
   `[Transactional]` va davanti a un metodo `virtual`, `public` o `protected`.
   Da `examples/bottega/src/main/pascal/services/productservice.pas`:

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

   Il metodo si scrive coi suoi parametri e non apre né chiude nulla. I metodi dei DAO chiamati dentro
   (`TProdottoDao.Crea` ha a sua volta `[Transactional]`) si uniscono alla transazione aperta: conferma e
   annullamento sono di chi sta fuori.

2. **Dichiararlo nel file del sito.** Uno per richiesta; con `default-autowire="byType"` riceve i DAO per
   tipo.
   Da `examples/bottega/context.xml`:

   ```xml
     <bean id="productService" class="TProductService"/>
   ```

   L'unità del servizio va data al generatore insieme alle altre: è lui che scrive la sottoclasse.

3. **Farselo consegnare.** Chi lo usa ha una proprietà `published` del suo tipo e chiama il metodo.
   Da `examples/bottega/src/main/pascal/controllers/admin/adminprodotticontroller.pas`:

   ```pascal
       property ProductService: TProductService read FProductService write FProductService;
   …
     { il prodotto, le sue caratteristiche e le sue etichette: tutto o niente (il servizio) }
     Id := ProductService.CreateProduct(Bozza(Centesimi, Giacenza, PesoG, CategoriaId));
   ```

4. **Guardare che cosa scrive il generatore.** La classe `TProductService_Transactional` ridefinisce il
   metodo e lo chiama dentro la transazione. Da
   `examples/bottega/src/main/pascal/generated/bottegabeans.pas`, scritto da `build.sh`, non a mano:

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

   Apre, esegue, conferma; a un'eccezione annulla e la rilancia. Un errore della base esce come
   `EPspDataError` o `EPspDuplicateKey`, uno del sito passa com'è. Prima della conferma il DAO generico
   scrive ciò che è cambiato negli oggetti seguiti. Se un metodo chiamato dentro fallisce, la transazione
   non si conferma più nemmeno se chi sta fuori ferma l'eccezione.

5. **Fare lo stesso su un DAO.** L'attributo vale anche per i metodi di un DAO. Un'eccezione del sito annulla
   la transazione ed esce a chi ha chiamato, che può fermarla **fuori** dal metodo
   `TOrdineDao.Crea` chiama `Scrivi`, che ha `[Transactional]`.
   Da `examples/bottega/src/main/pascal/dao/ordinedao.pas`:

   ```pascal
     try
       { tutto o niente: se Scrivi solleva un'eccezione, la sua transazione è annullata e l'eccezione arriva qui }
       Result := Scrivi(Carrello, Dati, Spedizione, SpedizioneCent, Modo);
     except
       on E: EGiacenzaFinita do
         Result := '';
     end;
   ```

   La base è quella del DAO (per un `TPspEntityDao` quella della sua classe); per un servizio l'unica base
   del sito, oppure quella detta con `'db=nome'`, come fa `TProductService`.

6. **Scegliere le opzioni.** Fra parentesi, separate da una virgola: `'read-only'`, `'requires-new'`,
   `'db=nome'`. Nella bottega `TProductService` usa `'db=bottega'` e `TSummaryService` (il riepilogo delle vendite,
   `services/summaryservice.pas`) è di sola lettura: `[Transactional('read-only, db=bottega')]` su
   `procedure ReadSales(Summary: TSalesSummary); virtual;`. `'requires-new'` è solo nei test del motore. Da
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

   Con `'read-only'` una scrittura è rifiutata (`EPspDataError`) e il DAO generico non scrive. Con
   `'requires-new'` il metodo ha una transazione sua su un'altra connessione, che conferma o annulla da
   sola: serve a ciò che deve restare anche se il resto si annulla (una riga di registro).

7. **Chiudere in una transazione solo un pezzo di un metodo: `InTransaction`.** `InTransaction(Base,
   @Metodo)` di `TPspDao` apre la transazione attorno a un metodo senza parametri, con le stesse regole
   (anche lei si unisce a quella aperta). I siti d'esempio oggi usano l'attributo: `InTransaction` è
   descritta in [dao.md](../oggetti/dao.md).

## Provarlo

    ./build.sh compile -m bottega
    ./build.sh livetest -m bottega

Attesa la riga «ALL OK (293 checks)». La prova (`examples/bottega/src/test/pascal/bottega.livetests.pas`,
«prodotto: se il salvataggio fallisce a metà non resta scritto nulla») fa rifiutare alla base una scrittura
a metà di `SaveProduct` e pretende che nome e caratteristiche tornino com'erano.

## Errori tipici

- Creare l'oggetto a mano ferma la build: «…: TClasse.Create: la classe ha metodi [Transactional], e la
  transazione la apre solo l'oggetto che crea il file del sito (<bean>): creato a mano girerebbe senza.
  Fattelo consegnare in una proprietà published». Il controllo vede solo le unità date al generatore: nel
  programma e nei test del sito `TClasse.Create` dà la classe senza transazione, e nessuno avvisa.
- «un metodo [Transactional] dev'essere virtual: la transazione la apre una sottoclasse che lo ridefinisce».
- «[Transactional] vale per i metodi di un DAO o di un servizio (una classe che deriva da TPspDao o da
  TPspService)»: non su un controller né su un oggetto per le pagine.
- Con `'requires-new'` su SQLite, se la transazione di fuori ha già scritto quella nuova non può scrivere:
  chi ha scritto tiene il file fino alla fine. Su una base SQLite in memoria è un errore.
- `ClassName` dell'oggetto è quello della sottoclasse: il nome scritto nel sito è `PspSiteClassName(Oggetto)`.

## Per saperne di più

- [../oggetti/dao.md](../oggetti/dao.md): «Transazioni dichiarate», le opzioni, `InTransaction`.
- [../oggetti/file-del-sito.md](../oggetti/file-del-sito.md): `<bean>`, `scope`, chi riceve che cosa.
- [06-entita-e-dao.md](06-entita-e-dao.md), [07-sessione.md](07-sessione.md): DAO e oggetti seguiti.
