# How to write an interceptor

**English** · [Italiano](../../howto/03-intercettore.md)

At the end there is a class that runs around the controllers: before, to let the request through or stop it;
after, to fill what every view expects. It holds for the whole site or for one part of it (`/admin`).

## In Spring

It is a `HandlerInterceptor`: `Before` is `preHandle` (returning false stops the request), `After` is
`postHandle` (after the controller, before the view). There it is registered with `addInterceptors` and
`addPathPatterns`, or with `<mvc:interceptors>`; here with `<interceptor>` in the site file. The main
difference: an interceptor here derives from a controller, so it has the same tools (`Bean`, session,
`Redirect`, the DAOs received from the site file) and is born at every request.

## The steps

1. **Fill the header after the controller.** The class derives from `TPspInterceptor` (unit `pspbean`) and
   overrides `Before`, `After` or both. `After` runs after the controller and before the view.
   `Controller.HasView()` says whether a view has been chosen and there is no redirect: without one, the work
   is skipped. `Bean('Sito')` is the same object the views call `Sito`. `After` also runs after an exception
   that `OnError` has handled. From `examples/bottega/src/main/pascal/controllers/testatainterceptor.pas`:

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

2. **Declare it for the whole site.** The property `Categorie` is filled by the site file: in the bottega on
   its own, by type (`default-autowire="byType"` on `<beans>`). From `examples/bottega/context.xml`:

   ```xml
   <!-- attorno a ogni controller: prepara la testata per la vista scelta -->
   <interceptor class="TTestataInterceptor"/>
   ```

3. **Stop the request before the controller.** If `Before` returns `False` the controller does not run, and
   the response is the one prepared there: a refusal written by hand (status, type and text) or a `Redirect`.
   If it returns `True` the request goes on. From
   `examples/bottega/src/main/pascal/controllers/admin/adminguard.pas`, the guard of the reserved area:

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

4. **Limit it to one part of the site.** With `path` the interceptor runs for `/admin` and for everything
   below it (`/admin/ordini/7`), not for `/administrator`. `<bean class="…">` without `id` says how to fill
   it; here property by property, because `autowire="no"` turns off filling by type. From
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

5. **Redirect the address with a trailing slash.** For the dispatcher `/admin/` is a different address from
   `/admin`, and no controller serves it. The guard redirects it. Again from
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

   `Before` runs in the order of registration, `After` in reverse order. Interceptors also run around the
   error class of the site (`<error-handler>`): the 404 page has the header of the others, and under a
   protected address the guard goes first.

## Trying it

    ./build.sh compile -m bottega
    examples/bottega/avvia.sh 8091 --dev

`http://127.0.0.1:8091/listino` has the categories and the cart count at the top: `TTestataInterceptor` put
them there, not the controller of the price list. `http://127.0.0.1:8091/admin/ordini` is stopped by the
guard: without users and without the first administrator in the environment (`BOTTEGA_ADMIN`,
`BOTTEGA_ADMIN_PASSWORD`, described at the top of `examples/bottega/avvia.sh`) it answers 404 with «Pagina non
trovata.»; with the area turned on it redirects to `/admin/entra`.

    ./build.sh livetest -m bottega         # expected last line: ALL OK (285 checks)

## Typical errors

- A `path` ending with a slash stops the start-up: `PspBeans.AddInterceptorFor: l'indirizzo comincia con / e
  non finisce con /: …`.
- A property of an object type left empty stops the start-up: `… la proprietà «Utenti» (TUtenteDao) resta
  vuota: serve <property name="Utenti" ref="…"/> oppure autowire="byType"`. With `autowire="no"` all of
  them must be written.
- A controller under `/admin` that does not derive from `TAdminController` still asks for the login (the
  guard), but does not look at the role: the comment at the top of
  `examples/bottega/src/main/pascal/controllers/admin/admincontroller.pas` says so.

## To learn more

- [../objects/controllers.md](../objects/controllers.md): the section on interceptors, code around every
  controller.
- [../objects/program.md](../objects/program.md): the dispatcher step by step, API addresses, the error class
  of the site.
- [../objects/site-file.md](../objects/site-file.md): `<interceptor>`, `<bean class>` without `id`,
  `<protect>`.
- [../objects/authentication.md](../objects/authentication.md): who is logged in (`TPspAuth`), `<protect>`
  rules instead of a guard written by hand.
- [02-controller.md](02-controller.md): controllers; [12-rest-api.md](12-rest-api.md): REST APIs.
