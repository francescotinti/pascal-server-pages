# How to use the session

**English** · [Italiano](../../howto/07-sessione.md)

At the end the objects read are tracked by the session and changed like any object, and the session does the
writing: only the changed columns, with the linked objects if there is a cascade, and without overwriting
whoever saved before.

## In Hibernate

It is Hibernate's `Session` (JPA's `EntityManager`): the same row is the same object, `persist`, `remove`,
`flush`, cascade, `@Version`. Here it is called `TPspEntitySession` and the methods have the same names.
The main difference: **it never writes by itself at the end of the request**. It writes on a call to
`Flush` and at the commit of a transaction (`InTransaction`, `[Transactional]`). And there are no proxies:
a link is loaded when asked for (`Need`), not when touched.

## The steps

1. **Get the session.** A `TPspEntityDao` already has it: `Session()`, and its methods `Find`, `Require`,
   `Persist`, `Flush` work on it. Code that is not a generic DAO asks for it with `PspEntitySession(Db())`
   and names the class: `PspEntitySession(Db()).GetByText('TPaese', Paese)` in
   `examples/bottega/src/main/pascal/dao/spedizionedao.pas`.
   It is born at first use, shared by all the DAOs of the request, and ends with it: a row read from the
   session is the same object that `Find` of its DAO returns.

2. **Read, change, call `Flush`.** `Find` returns the tracked object (`nil` if the row is not there),
   `Require` wants it to be there (`EPspNotFound`). The object is changed and `Flush` is called. From
   `TUtenteDao.Aggiorna` in `examples/bottega/src/main/pascal/dao/utentedao.pas`:

   ```pascal
     Utente := TUtente(Find(Id));
     Result := Utente <> nil;
     if not Result then
       Exit;
     Utente.Ruolo := Ruolo;
     Utente.Attivo := Attivo;
     { si scrivono le colonne cambiate: se il ruolo è quello di prima, solo «attivo» }
     Flush();
   ```

   For every tracked object the session remembers how it was when read: it writes one `update` per object
   with only the changed columns. A value put back as it was is not a change; nothing changed, no
   statement. `Flush` returns how many rows it wrote or removed.

3. **Create a new object: `Persist`.** The row is born at once, the object receives the key and from there
   on it is tracked. From `TProdottoDao.Crea` in `examples/bottega/src/main/pascal/dao/prodottodao.pas`:

   ```pascal
     Nuovo := TProdotto.Create();
     Nuovo.CategoriaId := CategoriaId;
     { … }
     Result := Int(Sessione().Persist(Nuovo));
     { … }
     { l'oggetto è seguito: basta cambiarlo, e Flush scrive la sola colonna cambiata }
     Nuovo.Slug := Slug;
     Sessione().Flush();
   ```

   `Sessione()` is a method of that DAO: it returns `Session()` after telling it the day for the computed
   properties. To delete there is `Remove(Object)`: the row goes away at the next `Flush`. The bottega does
   not use it: it is described in [dao.md](../objects/dao.md), "The session".

4. **Write the linked objects too: cascade.** `TOrdine.Mapping` declares `Into.Cascade('Voci', 'save')`
   (`models/ordinemodel.pas`). Whoever gives the session a new order gives it its rows too.
   From `TOrdineDao.Scrivi` in `examples/bottega/src/main/pascal/dao/ordinedao.pas`:

   ```pascal
     Ordine.Voci := TList<TRigaOrdine>.Create();
     for Indice := 0 to Carrello.Conta - 1 do
     begin
       Voce := TRigaOrdine.Create();
       Voce.ProdottoId := Carrello.Riga(Indice).Id;
       { … }
       Ordine.Voci.Add(Voce);
     end;
     IdOrdine := Int(Session().Persist(Ordine));
   ```

   The session puts the order's key into the rows (`OrdineId`). In the site file the cascade is declared
   on the link; with `orphans="delete"` an element removed from the list is a row removed
   (`cascade="save" orphans="delete"` on `<children property="Voci" …>` in `examples/bottega/context.xml`,
   used by `TSchedaTecnicaDao.Scrivi`).
   A list must be loaded before changing it (`LoadChildren`, `Need`): the session writes a list only if it
   knows what is in the database.

5. **Leave `Flush` to the transaction.** At the end of `InTransaction`, or of a
   `[Transactional]` method, the session writes what is pending right before the commit.
   From `examples/bottega/src/main/pascal/dao/categoriadao.pas`:

   ```pascal
       [Transactional]
       procedure Scambia(Prima, Seconda: TCategoria); virtual;
   …
   procedure TCategoriaDao.Scambia(Prima, Seconda: TCategoria);
   var
     Tenuto: Int;
   begin
     Tenuto := Prima.Ordine;
     Prima.Ordine := Seconda.Ordine;
     Seconda.Ordine := Tenuto;
   end;
   ```

   The method changes two tracked objects and nothing else: both rows or neither. Inside a transaction a
   search (`Query`, `QuerySome`, `QueryFirst`) also writes what is pending first; outside it does not. If
   the transaction is rolled back the session forgets all its objects: they are read again.

6. **Declare the version: optimistic locking.** The class declares an integer property that counts the writes
   (`Into.Version('Versione')` in `models/categoriamodel.pas`). Every write asks the database that the row
   still has the version that was read; if someone else has written, `EPspStale` is raised and nothing
   has changed. With a web form the version read travels in a hidden field and goes back into the object
   before `Update`.
   From `TCategoriaDao.Aggiorna` in `dao/categoriadao.pas`:

   ```pascal
     { la versione del modulo, non quella appena letta: è lei che dice che cosa aveva visto chi salva }
     Categoria.Versione := Versione;
     try
       Update(Categoria);
     { … }
   ```

   The controller catches the exception (`on EPspStale do`) and rejects the form with `Dati.Reject('nome',
   SCHEDA_VECCHIA)`: `examples/bottega/src/main/pascal/controllers/admin/admincategoriecontroller.pas`.
   For a tracked object the version the session read is the one that counts: a number written by hand
   into the property is ignored.

7. **Tell the session after hand-written SQL.** It does not go through it. After a written statement that
   changes tracked rows: `Refresh`, `Evict`, or `Clear()`. With an `update` of the query
   language there is no need: the session forgets by itself the objects of that table
   (`TProdottoDao.RiscriviIndirizzi`, [08-queries.md](08-queries.md)).

## Trying it

    ./build.sh compile -m bottega
    ./build.sh livetest -m bottega

Expected line "ALL OK (293 checks)": the test (`examples/bottega/src/test/pascal/bottega.livetests.pas`)
saves a category with the old version and demands the refusal. By hand: `examples/bottega/avvia.sh 8091
--dev` (the `/admin` area wants `BOTTEGA_ADMIN` and `BOTTEGA_ADMIN_PASSWORD` at the first start, as
`avvia.sh` says), open a category's form in two windows and save in both: the second answers
«Qualcun altro ha cambiato questa categoria dopo che hai aperto la scheda: riaprila e rifai la modifica.»

## Typical errors

- `Flush` forgotten outside a transaction: the change is lost. With `--dev` the server says so in the logs
  (logger `psp.orm`): «la richiesta finisce con cambi non scritti (manca Flush o InTransaction): …».
- `Find` can return `nil`, and in Blaise using a `nil` crashes the program: check it, or call `Require`.
- A class with a version: whoever saves from a form sends the version read (hidden field), in test scripts
  too; without it the save is refused as a stale form.
- A search does not re-read what the session already tracks: a tracked row comes back as it is in the
  object, even if it has changed in the database. To re-read it: `Refresh`.
- Outside a transaction `Flush` writes one object at a time: if the third fails the first two are written.
  All or nothing needs a transaction.

## To learn more

- [../objects/dao.md](../objects/dao.md): "The session", when it writes, version, many-to-many, `Need`,
  cascade.
- [../objects/dao-mapping-and-queries.md](../objects/dao-mapping-and-queries.md): "The session as the door".
- [06-entity-and-dao.md](06-entity-and-dao.md), [08-queries.md](08-queries.md),
  [09-transactional-service.md](09-transactional-service.md).
