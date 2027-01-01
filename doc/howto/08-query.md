# Come scrivere le query

[English](../en/howto/08-queries.md) · **Italiano**

Alla fine si sa cercare in tre modi: con un oggetto d'esempio e dei criteri, col linguaggio di query
(classi e proprietà, non tabelle e colonne), e con le query dichiarate con un nome nel file del sito.

## In Hibernate

Sono i Criteria con la ricerca per esempio (`Example`), l'HQL di `session.createQuery` e le *named
query* (`@NamedQuery`, `<query>` nei file hbm). Le differenze principali: maiuscole e minuscole non contano
nemmeno nei nomi di classi e proprietà; i parametri sono solo per nome (`:nome`), e anche un testo fra apici
scritto nella query arriva alla base come parametro. Come in Hibernate, un percorso col punto (`p.Categoria.Nome`, e
`'Categoria.Nome'` nei criteri) è una `inner join`: chi non ha il legato sparisce (prima del 2027-01-01 era una `left join`). La tabella intera, «In HQL e qui», è in
[dao-mappatura-e-query.md](../oggetti/dao-mappatura-e-query.md).

## I passi

1. **Cercare per esempio.** Si riempie un oggetto della classe con ciò che si cerca: le proprietà che hanno un
   valore diventano condizioni. Zero, testo vuoto e falso vogliono dire «non conta».
   Da `examples/bottega/src/main/pascal/dao/applogdao.pas`:

   ```pascal
     { un esempio: le righe che hanno questo livello; vuoto vuol dire «tutte» }
     Cercato := TAppLog.Create();
     Cercato.Level := Livello;
     FindForTable(TPspExample.Create(Cercato), Tabella, Righe);
   ```

   `FindForTable` dà la pagina che una `TPspTable` sta mostrando, ordinata per la colonna scelta da chi
   guarda, e scrive il totale nella tabella. Senza tabella: `FindFiltered`, `FindSome`, `FindFirst`,
   `CountFiltered`. Sull'esempio: `Contains()`, `StartsWith()`, `IgnoreCase()`, `Exclude`.

2. **Aggiungere criteri e ordine.** `TPspExample.Create(nil)` è un esempio senza oggetto: valgono solo i
   criteri.
   Da `TOrdineDao.PerTabella` in `examples/bottega/src/main/pascal/dao/ordinedao.pas`:

   ```pascal
     { un ordine senza codice non è mai stato concluso }
     FindForTable(TPspExample.Create(nil).WhereNotNull('Codice').OrderBy('Id'), Tabella, Righe);
   ```

   I criteri sono `WhereInteger`, `WhereText`, `WhereFloat`, `WhereDate`, `WhereDateTime` con un confronto
   (`pcEqual`, `pcLess`…), `WhereBoolean`, `WhereNull`, `WhereNotNull`, e `AnyOf` per «o». In
   `dao/schedatecnicadao.pas`: `QueryFirst(TPspExample.Create(nil).WhereText('Nome', pcEqual, Nome))`. Un
   nome `'Legame.Proprietà'` attraversa un oggetto legato, e `Fetch('CategoriaLegata')` lo porta nella
   stessa lettura (`TProdottoDao.PerTabella` in `dao/prodottodao.pas`). Un criterio o un ordine attraverso il
   legame toglie chi non ha il legato, come nel linguaggio di query (il passo dopo); `LeftJoin('CategoriaLegata')` lo
   tiene, ed è per questo che in quell'elenco i prodotti senza categoria restano qualunque colonna ordini:

   ```pascal
     Esempio := TPspExample.Create(nil).LeftJoin('CategoriaLegata').Fetch('CategoriaLegata');
   ```

3. **Usare il linguaggio di query quando l'esempio non basta.** La forma è `[select …] from Classe [alias]
   [join …] [where …] [group by …] [having …] [order by …]`. `CreateQuery` è del DAO (la classe è la sua)
   e della sessione (una classe qualsiasi); i valori si danno con `SetText`, `SetInteger`, `SetFloat`,
   `SetBoolean`, `SetDate`….
   Da `TProdottoDao.DiCategoria` in `dao/prodottodao.pas`:

   ```pascal
     Elenco.ImpostaPagine(Int(Sessione().CreateQuery('from TProdottoInVendita p where p.CategoriaId = :categoria')
       .SetInteger('categoria', Categoria).Count()), Pagina);
     Raccogli(Sessione().CreateQuery(Da(False) + 'where p.CategoriaId = :categoria order by ' + Ordinamento)
       .SetInteger('categoria', Categoria).SetFirst((Elenco.Pagina - 1) * PER_PAGINA).SetMax(PER_PAGINA), Elenco);
   ```

   `Count` conta, `List(Lista)` riempie una lista, `First` dà il primo (`nil` se non c'è); `SetFirst` e
   `SetMax` fanno le pagine. Gli oggetti letti sono seguiti dalla sessione. `Da(False)` è un metodo di quel
   DAO che dà `'from TProdottoInVendita p join fetch p.CategoriaLegata '`.

   **Una lista di valori è un parametro**, dopo `in`: `SetIntegers` per i numeri, `SetTexts` per i testi
   (in Hibernate: `setParameterList`). Da `TProdottoDao.ConQuestiNumeri`, nello stesso file:

   ```pascal
     Sessione().CreateQuery(Da(False) + 'where p.id in :numeri').SetIntegers('numeri', Numeri).List(Result);
   ```

   Un valore che non c'è è `SetNull('nome')`. Nelle condizioni ci sono anche `case`, `ilike`, `||` e le funzioni
   sui testi, sui numeri e sulle date: l'elenco è nel documento citato sopra.

   **Un percorso col punto toglie le righe senza legame**, anche se è solo nell'`order by` o in un ramo di un
   `or`. Per tenerle si scrive la join e si usa il suo alias: `from TProdotto p left join p.CategoriaLegata c
   order by c.Nome`. `p.CategoriaLegata.id` e `p.CategoriaLegata is null` non tolgono nulla.

4. **Portare i legati nella stessa lettura: `join fetch`.** Su un oggetto legato è una lettura sola; su una
   lista la lista arriva con una seconda lettura, una per tutti gli oggetti trovati.
   Da `TOrdineDao.Trova` in `examples/bottega/src/main/pascal/dao/ordinedao.pas`:

   ```pascal
     Result := TOrdine(Session().CreateQuery('from TOrdine o left join fetch o.Voci left join fetch o.Nazione where o.Codice = :codice')
       .SetText('codice', Codice).First());
   ```

5. **Dare un nome alle query che servono spesso.** Nel file del sito, dentro `<entity>`; nel codice
   `Into.NamedQuery` nel metodo `Mapping`. Il testo si controlla all'avvio, con le classi.
   Da `examples/bottega/context.xml`:

   ```xml
       <query name="conEtichetta">select s.id from TSchedaTecnica s join s.Etichette e where e.Nome = :nome order by s.id</query>
   ```

   Si usa con `Dao.NamedQuery('nome')`, o dalla sessione dicendo la classe:
   `Sessione().NamedQuery('TProdottoInVendita', 'perIndirizzo')` in `dao/prodottodao.pas`. Questa query
   sceglie valori invece di oggetti, quindi si legge con `Rows`: ogni riga è un `TPspRow` (`AsText`,
   `AsInteger`…, per posizione da 0): `NamedQuery('conEtichetta').SetText('nome', Nome).Rows(Righe);` in
   `TSchedaTecnicaDao.ConEtichetta` (`dao/schedatecnicadao.pas`).

6. **Leggere valori, aggregati, `group by`.** `select` accetta proprietà, espressioni, `count`, `sum`, `min`,
   `max`, `avg`; `FirstRow` dà la prima riga: `CreateQuery('select max(p.id) from TProdotto
   p').FirstRow().AsInteger(0)` in `dao/prodottodao.pas`. Con `group by`, da
   `TSummaryService.ReadSales` (`examples/bottega/src/main/pascal/services/summaryservice.pas`: il riepilogo
   delle vendite dell'area, gli ordini per stato; `REAL_ORDERS` è la condizione «ordini veri»):

   ```pascal
     Entities.CreateQuery('select o.Stato, count(o), sum(o.TotaleCent) from TOrdine o where ' + REAL_ORDERS
       + ' group by o.Stato order by o.Stato').Rows(Found);
   ```

   `having` nei siti non c'è: l'esempio è nei test del motore. Da `motore/src/test/pascal/orm.tests.pas`, dove un `TReparto` ha la lista `Articoli` di `TArticoloLegato`:

   ```pascal
     Departments_.CreateQuery('select r.Nome from TReparto r left join r.Articoli a group by r.Nome '
       + 'having count(a) >= (select count(*) from TReparto x where x.id = 1)').Rows(Found);
   ```

7. **Scrivere una sottoquery.** Una query fra parentesi dentro una condizione (`where`, `having`, `with`) o
   fra i valori di `select`. Nella bottega le usa il riepilogo delle vendite (`services/summaryservice.pas`): una fra
   i valori di `select`, che conta anche le categorie vuote, e un `not exists` con dentro un `in`:

   ```pascal
     Entities.CreateQuery('select c.Nome, (select count(*) from TProdotto p where p.CategoriaId = c.id) '
       + 'from TCategoria c order by c.Ordine, c.id').Rows(Found);
     { … }
     UNSOLD = 'from TProdotto p where not exists (from TRigaOrdine r where r.ProdottoId = p.id '
       + 'and r.OrdineId in (select o.id from TOrdine o where ' + REAL_ORDERS + '))';
   ```

   Le altre forme sono nei test del motore. Da `motore/src/test/pascal/orm.tests.pas`, accorciati:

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

   Nell'ordine: `exists`, `in`, un valore solo confrontato come una colonna, `all` (c'è anche `any`;
   `every` vale `all`, `some` vale `any`), due oggetti confrontati per chiave, `member of`, `elements()`.
   Dentro si nominano gli alias di fuori; non vale `join fetch`. `order by` e `limit` sì: `a.id in (select x.id from
   TArticoloLegato x order by x.Posto desc limit 2)` (su MySQL e MariaDB, dopo `in`, `all` e `any`, una sottoquery col
   limite non nomina gli alias di fuori). SQLite non ha `all` e `any`: lì la query diventa una `exists`.

   **Quanto costano** (misure in [dao-mappatura-e-query.md](../oggetti/dao-mappatura-e-query.md)): le
   forme della stessa domanda (`in`, `exists`, `= any`, una join con `distinct`) costano uguale; meglio
   `is empty` e `not exists` di `size() = 0`; leggere due valori invece degli oggetti costa un quinto; una
   sottoquery correlata gira una volta per ogni riga di fuori, quindi vuole l'indice sulla colonna del
   legame e le statistiche aggiornate.

8. **Cambiare molte righe senza leggerle: `update` e `delete`.** `Execute` li esegue e dice quante righe ha
   cambiato (in Hibernate: `executeUpdate`). Da `TOrdineDao.Scrivi`
   (`examples/bottega/src/main/pascal/dao/ordinedao.pas`): la giacenza scende solo se basta, in una istruzione sola:

   ```pascal
       if Session().CreateQuery('update TProdotto p set p.Giacenza = p.Giacenza - :quanti where p.id = :id and p.Giacenza >= :quanti')
           .SetInteger('quanti', Carrello.Riga(Indice).Quanti).SetInteger('id', Carrello.Riga(Indice).Id).Execute() <> 1 then
         raise EGiacenzaFinita.Create(Carrello.Riga(Indice).Nome);
   ```

   E da `TCategoriaDao.Togli` (`dao/categoriadao.pas`), una categoria che va via solo se è vuota:

   ```pascal
     Result := CreateQuery('delete from TCategoria c where c.id = :id and not exists (from TProdotto p where p.CategoriaId = :id)')
       .SetInteger('id', Id).Execute() = 1;
   ```

   Non c'è cascata, e la versione sale solo con `update versioned`. Dopo, la sessione dimentica gli oggetti
   di quella tabella: chi li rilegge li trova come sono adesso. In un metodo `[Transactional('read-only')]`
   la scrittura è rifiutata, come `Save`. Anche una query con un nome può essere un `update`.

9. **Scegliere oggetti accanto ai valori.** `select c, count(p) from TCategoria c left join c.Prodotti p group by c`
   dà righe in cui `AsObject(0)` è la categoria, quella della sessione (`nil` se il legame è vuoto), e
   `AsInteger(1)` il conto. Nei siti non c'è; nei test del motore è in `TOrmTests.QueryLanguageOnOneBase`.

10. **Mettere insieme più query: `union`, `intersect`, `except`.** Di valori (con `Rows`) o di oggetti della stessa
    classe (con `List`); l'ordine e il limite in fondo sono dell'insieme, e si ordina per ciò che sceglie la prima. Nei siti
    non ci sono. Da `motore/src/test/pascal/orm.tests.pas`, accorciato:

    ```pascal
      Linked.CreateQuery('select a.Nome as nome from TArticoloLegato a where a.Posto >= :posto '
        + 'union select r.Nome from TReparto r where r.id = 3 order by nome').SetInteger('posto', 2).Rows(Rows);
      …
      Linked.CreateQuery('from TArticoloLegato a where a.Posto = 3 union from TArticoloLegato a where a.Reparto.Nome = :nome order by Nome')
        .SetText('nome', 'Reparto 1').List(Found);
    ```

11. **Confrontare più valori insieme (tuple).** Fra parentesi, con altrettanti valori o con una sottoquery che ne sceglie
    altrettanti. Dallo stesso test:

    ```pascal
      { di ogni reparto, l'articolo col posto più alto }
      Linked.CreateQuery('from TArticoloLegato a where (a.RepartoId, a.Posto) in (select x.RepartoId, max(x.Posto) '
        + 'from TArticoloLegato x where x.RepartoId > 0 group by x.RepartoId) order by a.id').List(Found);
    ```

## Provarlo

    ./build.sh compile -m bottega
    examples/bottega/avvia.sh 8091 --dev

Si apre `http://127.0.0.1:8091/etichetta/NOME` col nome di un'etichetta che un prodotto porta: è la query
`conEtichetta` (un nome mai visto dà 404). `group by` e sottoquery si vedono in `/admin/riepilogo` (serve un utente dell'area); tutte le forme le provano i
test del motore: `./build.sh test -m psp`, attesa la riga «OK (325 tests)». Le prove del sito: `./build.sh livetest -m bottega`.

## Errori tipici

- Nomi e tipi si controllano in `CreateQuery`, prima di toccare la base, e l'errore (`EPspMapping`) dice
  la colonna del testo: «query, colonna 30: la classe TArticoloLegato non ha una proprietà «Colore»».
- «query, colonna 32: una sottoquery usata come valore sceglie un valore solo («select x from …»)»: dopo
  `in` o un confronto la sottoquery sceglie un valore, non due.
- «query, colonna 29: «except all» non c'è: SQLite non lo ha»: dei tre solo `union` ha `all`.
- «query, colonna 55: 2 valori confrontati con 3»: le due parti di un confronto fra tuple sono lunghe uguali.
- «con «select distinct» l'ordine è una proprietà degli oggetti scelti, o di uno a cui sono legati»: ordinare per una proprietà di una
  lista non ha un senso solo; si scrive `group by` con `order by min(…)`.
- «la query è un «update» o un «delete»: si esegue con Execute»: `List`, `Rows` e `Count` valgono per le letture.
- Una query con un nome che non sta in piedi ferma l'avvio dicendo il suo nome. Nel file del sito un
  «minore» si scrive `&lt;`.
- Una classe con proprietà calcolate (`Formula`) vuole il valore dei parametri prima della lettura:
  «formula: il parametro «…» non ha un valore (si dà una volta per richiesta: FormulaInteger, FormulaText,
  FormulaDate)». Nella bottega lo fa `TProdottoDao.Sessione`.
- Su una proprietà enumerata condizioni e query si scrivono coi valori della colonna: `o.Stato = 'spedito'`.

## Per saperne di più

- [../oggetti/dao-mappatura-e-query.md](../oggetti/dao-mappatura-e-query.md): «Cercare per esempio», «Il
  linguaggio di query» (anche ciò che non c'è rispetto a HQL), «La sessione come porta».
- [../oggetti/moduli-e-tabelle.md](../oggetti/moduli-e-tabelle.md): `TPspTable`, per `FindForTable`.
- [06-entita-e-dao.md](06-entita-e-dao.md), [07-sessione.md](07-sessione.md).
