# Come usare la sessione

[English](../en/howto/07-session.md) · **Italiano**

Alla fine si leggono oggetti che la sessione segue, si cambiano come oggetti qualsiasi e la scrittura la fa
lei:
le sole colonne cambiate, coi legati se c'è la cascata, e senza sovrascrivere chi ha salvato prima.

## In Hibernate

È la `Session` di Hibernate (l'`EntityManager` di JPA): la stessa riga è lo stesso oggetto, `persist`,
`remove`, `flush`, la cascata, `@Version`. Qui si chiama `TPspEntitySession` e i metodi hanno gli stessi
nomi. La differenza principale: **non scrive mai da sola a fine richiesta**. Scrive quando si chiama `Flush`
e alla conferma di una transazione (`InTransaction`, `[Transactional]`). E non ci sono proxy: un legame si
carica quando lo si chiede (`Need`), non quando lo si tocca.

## I passi

1. **Prendere la sessione.** Un `TPspEntityDao` l'ha già: `Session()`, e i suoi metodi `Find`, `Require`,
   `Persist`, `Flush` lavorano su di lei. Chi non è un DAO generico la chiede con `PspEntitySession(Db())`
   e dice la classe per nome: `PspEntitySession(Db()).GetByText('TPaese', Paese)` in
   `examples/bottega/src/main/pascal/dao/spedizionedao.pas`.
   Nasce al primo uso, la condividono tutti i DAO della richiesta e finisce con lei: una riga letta dalla
   sessione è lo stesso oggetto che dà `Find` del suo DAO.

2. **Leggere, cambiare, chiamare `Flush`.** `Find` dà l'oggetto seguito (`nil` se la riga non c'è),
   `Require` vuole che ci sia (`EPspNotFound`). Si cambia l'oggetto e si chiama `Flush`. Da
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

   Di ogni oggetto seguito la sessione ricorda com'era quando l'ha letto: scrive una `update` per oggetto
   con le sole colonne cambiate. Un valore rimesso com'era non è un cambio; nulla di cambiato, nessuna
   istruzione. `Flush` dice quante righe ha scritto o tolto.

3. **Creare un oggetto nuovo: `Persist`.** La riga nasce subito, l'oggetto riceve la chiave e da lì è seguito.
   Da `TProdottoDao.Crea` in `examples/bottega/src/main/pascal/dao/prodottodao.pas`:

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

   `Sessione()` è un metodo di quel DAO: dà `Session()` dopo averle detto il giorno per le proprietà
   calcolate. Per togliere c'è `Remove(Oggetto)`: la riga va via al prossimo `Flush`. La bottega non lo
   usa: è descritto in [dao.md](../oggetti/dao.md), «La sessione».

4. **Scrivere anche i legati: la cascata.** `TOrdine.Mapping` dichiara `Into.Cascade('Voci', 'save')`
   (`models/ordinemodel.pas`). Chi dà alla sessione un ordine nuovo le dà anche le sue righe.
   Da `TOrdineDao.Scrivi` in `examples/bottega/src/main/pascal/dao/ordinedao.pas`:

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

   La chiave dell'ordine nelle righe (`OrdineId`) la mette la sessione. Nel file del sito la cascata si
   dichiara sul legame; con `orphans="delete"` un elemento tolto dalla lista è una riga tolta
   (`cascade="save" orphans="delete"` su `<children property="Voci" …>` in `examples/bottega/context.xml`,
   usato da `TSchedaTecnicaDao.Scrivi`).
   Una lista va caricata prima di cambiarla (`LoadChildren`, `Need`): la sessione scrive una lista solo se
   sa che cosa c'è nella base.

5. **Lasciare `Flush` alla transazione.** Alla fine di `InTransaction`, o di un metodo
   `[Transactional]`, la sessione scrive ciò che manca subito prima della conferma.
   Da `examples/bottega/src/main/pascal/dao/categoriadao.pas`:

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

   Il metodo cambia due oggetti seguiti e basta: tutte e due le righe o nessuna. Dentro una transazione
   anche una ricerca (`Query`, `QuerySome`, `QueryFirst`) scrive prima ciò che manca; fuori no. Se la
   transazione si annulla la sessione dimentica tutti i suoi oggetti: si rileggono.

6. **Dichiarare la versione: il blocco ottimistico.** La classe dichiara una proprietà intera che conta le
   scritture (`Into.Version('Versione')` in `models/categoriamodel.pas`). Ogni scrittura chiede alla base
   che la riga abbia ancora la versione letta; se un altro ha scritto esce `EPspStale` e nulla è cambiato.
   Col modulo web la versione letta viaggia in un campo nascosto e torna nell'oggetto prima di `Update`. Da
   `TCategoriaDao.Aggiorna` in `dao/categoriadao.pas`:

   ```pascal
     { la versione del modulo, non quella appena letta: è lei che dice che cosa aveva visto chi salva }
     Categoria.Versione := Versione;
     try
       Update(Categoria);
     { … }
   ```

   Il controller ferma l'eccezione (`on EPspStale do`) e rifiuta il modulo con `Dati.Reject('nome',
   SCHEDA_VECCHIA)`: `examples/bottega/src/main/pascal/controllers/admin/admincategoriecontroller.pas`.
   Per un oggetto seguito vale la versione che la sessione ha letto: un numero scritto a mano nella
   proprietà è ignorato.

7. **Avvisare la sessione dopo l'SQL scritto a mano.** Non passa da lei. Dopo un'istruzione scritta che
   cambia righe seguite: `Refresh`, `Evict`, oppure `Clear()`. Con un `update` del linguaggio di
   query non serve: la sessione dimentica da sé gli oggetti di quella tabella (`TProdottoDao.RiscriviIndirizzi`,
   [08-query.md](08-query.md)).

## Provarlo

    ./build.sh compile -m bottega
    ./build.sh livetest -m bottega

Attesa la riga «ALL OK (293 checks)»: la prova (`examples/bottega/src/test/pascal/bottega.livetests.pas`)
salva una categoria con la versione vecchia e pretende il rifiuto. A mano: `examples/bottega/avvia.sh 8091
--dev` (l'area `/admin` vuole `BOTTEGA_ADMIN` e `BOTTEGA_ADMIN_PASSWORD` al primo avvio, come dice
`avvia.sh`), si apre la scheda di una categoria in due finestre e si salva in tutte e due: la seconda risponde
«Qualcun altro ha cambiato questa categoria dopo che hai aperto la scheda: riaprila e rifai la modifica.»

## Errori tipici

- `Flush` dimenticato fuori da una transazione: il cambio si perde. Con `--dev` il server lo dice nei
  registri (logger `psp.orm`): «la richiesta finisce con cambi non scritti (manca Flush o InTransaction): …».
- `Find` può dare `nil`, e in Blaise usare un `nil` fa cadere il programma: si controlla, o si chiama
  `Require`.
- Una classe con la versione: chi salva da un modulo manda la versione letta (campo nascosto), anche negli
  script di prova; senza, il salvataggio è rifiutato come scheda vecchia.
- Una ricerca non rilegge ciò che la sessione segue già: una riga seguita torna com'è nell'oggetto, anche
  se nella base è cambiata. Per rileggerla: `Refresh`.
- Fuori da una transazione `Flush` scrive un oggetto alla volta: se il terzo fallisce i primi due sono
  scritti. Per tutto o niente serve una transazione.

## Per saperne di più

- [../oggetti/dao.md](../oggetti/dao.md): «La sessione», quando si scrive, versione, molti a molti, `Need`,
  cascata.
- [../oggetti/dao-mappatura-e-query.md](../oggetti/dao-mappatura-e-query.md): «La sessione come porta».
- [06-entita-e-dao.md](06-entita-e-dao.md), [08-query.md](08-query.md),
  [09-servizio-transazionale.md](09-servizio-transazionale.md).
