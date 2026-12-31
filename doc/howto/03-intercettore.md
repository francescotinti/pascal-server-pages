# Come scrivere un intercettore

[English](../en/howto/03-interceptor.md) · **Italiano**

Alla fine c'è una classe che gira attorno ai controller: prima, per lasciar passare o fermare la richiesta;
dopo, per riempire ciò che ogni vista si aspetta. Vale per tutto il sito o per un pezzo (`/admin`).

## In Spring

È un `HandlerInterceptor`: `Before` è `preHandle` (restituire falso ferma la richiesta), `After` è
`postHandle` (dopo il controller, prima della vista). Lì si registra con `addInterceptors` e
`addPathPatterns`, o con `<mvc:interceptors>`; qui con `<interceptor>` nel file del sito. La differenza
principale: un intercettore qui deriva da un controller, quindi ha gli stessi strumenti (`Bean`, sessione,
`Redirect`, i DAO ricevuti dal file del sito) e nasce a ogni richiesta.

## I passi

1. **Riempire la testata dopo il controller.** La classe deriva da `TPspInterceptor` (unità `pspbean`) e
   riscrive `Before`, `After` o tutti e due. `After` gira dopo il controller e prima della vista.
   `Controller.HasView()` dice se è stata scelta una vista e non c'è un reindirizzamento: senza, il lavoro si
   salta. `Bean('Sito')` è lo stesso oggetto che le viste chiamano `Sito`. `After` gira anche dopo
   un'eccezione che `OnError` ha gestito. Da
   `examples/bottega/src/main/pascal/controllers/testatainterceptor.pas`:

   ```pascal
   type
     TTestataInterceptor = class(TPspInterceptor)
     private
       FCategorie: TCategoriaDao;
     public
       procedure After(Controller: TPspController); override;
     published
       { lo riceve dal file del sito, come i controller }
       property Categorie: TCategoriaDao read FCategorie write FCategorie;
     end;

   procedure TTestataInterceptor.After(Controller: TPspController);
   var
     Testata: TSito;
   begin
     { foto, JSON e reindirizzamenti non hanno testata: niente query per loro }
     if not Controller.HasView() then
       Exit;
     Testata := TSito(Bean('Sito'));
     if Testata.Categorie = 0 then
       Categorie.Carica(Testata);
     Testata.CarrelloPezzi := CarrelloPezzi(SessionText('carrello'));
     Testata.Token := CsrfToken();
     { si mostra una volta sola: leggerlo lo consuma }
     Testata.Avviso := FlashValue('avviso');
   end;
   ```

2. **Dichiararlo per tutto il sito.** La proprietà `Categorie` la riempie il file del sito: nella bottega da
   sola, per tipo (`default-autowire="byType"` su `<beans>`). Da `examples/bottega/context.xml`:

   ```xml
   <!-- attorno a ogni controller: prepara la testata per la vista scelta -->
   <interceptor class="TTestataInterceptor"/>
   ```

3. **Fermare la richiesta prima del controller.** Se `Before` restituisce `False` il controller non gira, e la
   risposta è quella preparata lì: un rifiuto scritto a mano (stato, tipo e testo) oppure un `Redirect`. Se
   restituisce `True` la richiesta prosegue. Da
   `examples/bottega/src/main/pascal/controllers/admin/adminguard.pas`, la guardia dell'area riservata:

   ```pascal
   function TAdminGuard.Before(Controller: TPspController): Boolean;
   { … }
       if Utenti.Quanti() = 0 then
       begin
         if not AdminEnabled() then
         begin
           NotFound();
           ContentType('text/plain; charset=utf-8');
           Write('Pagina non trovata.');
           Exit(False);
         end;
   { … }
       if not Result then
       begin
         { dopo l'ingresso torna dove voleva andare (TAdminEntraController) }
         { … }
         Redirect('/admin/entra');
       end;
   ```

4. **Limitarlo a un pezzo del sito.** Con `path` l'intercettore gira per `/admin` e per tutto ciò che sta
   sotto (`/admin/ordini/7`), non per `/administrator`. `<bean class="…">` senza `id` dice come riempirlo; qui
   proprietà per proprietà, perché `autowire="no"` spegne il riempimento per tipo. Da
   `examples/bottega/context.xml`:

   ```xml
   <bean class="TAdminGuard" autowire="no">
     <property name="Utenti" ref="utenti"/>
     <property name="Registro" ref="registro"/>
     <property name="Accesso" ref="accesso"/>
   </bean>
   …
   <interceptor path="/admin" class="TAdminGuard"/>
   ```

5. **Rimandare l'indirizzo con la barra in fondo.** Per il dispatcher `/admin/` è un altro indirizzo rispetto
   a `/admin`, e nessun controller lo serve. Lo rimanda la guardia. Sempre da
   `examples/bottega/src/main/pascal/controllers/admin/adminguard.pas`:

   ```pascal
   Percorso := ServerVariable('PATH_INFO');
   { /admin/ con la barra in fondo è per il dispatcher un altro indirizzo, che nessuno serve:
     vale /admin (TAdminCasaController) }
   if Percorso = '/admin/' then
   begin
     Redirect('/admin');
     Exit(False);
   end;
   ```

   `Before` gira nell'ordine di registrazione, `After` in ordine inverso. Gli intercettori girano anche
   attorno alla classe degli errori del sito (`<error-handler>`): la pagina del 404 ha la testata delle altre,
   e sotto un indirizzo protetto passa prima la guardia.

## Provarlo

    ./build.sh compile -m bottega
    examples/bottega/avvia.sh 8091 --dev

`http://127.0.0.1:8091/listino` ha in testa le categorie e il conto del carrello: li ha messi
`TTestataInterceptor`, non il controller del listino. `http://127.0.0.1:8091/admin/ordini` è fermato dalla
guardia: senza utenti e senza il primo amministratore nell'ambiente (`BOTTEGA_ADMIN`,
`BOTTEGA_ADMIN_PASSWORD`, descritte in testa ad `examples/bottega/avvia.sh`) risponde 404 con «Pagina non
trovata.»; con l'area accesa rimanda a `/admin/entra`.

    ./build.sh livetest -m bottega         # ultima riga attesa: ALL OK (279 checks)

## Errori tipici

- Un `path` che finisce con la barra ferma l'avvio: `PspBeans.AddInterceptorFor: l'indirizzo comincia con / e
  non finisce con /: …`.
- Una proprietà di tipo oggetto rimasta vuota ferma l'avvio: `… la proprietà «Utenti» (TUtenteDao) resta
  vuota: serve <property name="Utenti" ref="…"/> oppure autowire="byType"`. Con `autowire="no"` vanno
  scritte tutte.
- Un controller sotto `/admin` che non deriva da `TAdminController` chiede comunque l'accesso (la guardia), ma
  non guarda il ruolo: lo dice il commento in testa a
  `examples/bottega/src/main/pascal/controllers/admin/admincontroller.pas`.

## Per saperne di più

- [../oggetti/controller.md](../oggetti/controller.md): «Intercettori: codice attorno a ogni controller».
- [../oggetti/programma.md](../oggetti/programma.md): il dispatcher passo per passo, gli indirizzi API, la
  classe degli errori del sito.
- [../oggetti/file-del-sito.md](../oggetti/file-del-sito.md): `<interceptor>`, `<bean class>` senza `id`,
  `<protect>`.
- [../oggetti/autenticazione.md](../oggetti/autenticazione.md): chi è entrato (`TPspAuth`), le regole
  `<protect>` al posto di una guardia scritta a mano.
- [02-controller.md](02-controller.md): i controller; [12-api-rest.md](12-api-rest.md): le API REST.
