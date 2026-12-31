# How to write a controller

**English** · [Italiano](../../howto/02-controller.md)

At the end there is a class compiled into the program that answers an address: it reads the request, fills an
object and chooses the view that shows it; or a class with several actions, one per address and method.

## In Spring

It is a `@Controller` with `@GetMapping` and `@PostMapping` methods, `@PathVariable` and `@RequestParam` for
the arguments, the `Model` and the view name as the result. The main differences: the address is not in an
annotation but in the site file (`<controller>`, `<action>` in `context.xml`); a controller is born and dies
with the request, so it holds no state; the arguments of an action are bound by name, without annotations.

## The steps

1. **Write a class with `Get`.** The class derives from `TPspController` (unit `pspbean`) and overrides `Get`,
   `Post` or both: the one not overridden answers 405. `QueryString`, `Form` and `Cookie` read the request.
   Without a view the body of the response is what `Write` writes. From
   `examples/starter/src/main/pascal/controllers/hellocontroller.pas`:

   ```pascal
   procedure THelloController.Get;
   var
     Name: string;
   begin
     Name := QueryString('name');
     { … }
     ContentType('text/plain; charset=utf-8');
     Write('Hello ' + Name + '!');
   end;
   ```

2. **Declare the address in the site file.** The class is given by name: the link is written by the generator,
   which `build.sh` calls before compiling, on the units of the controllers. `{id}` is one piece of the
   address, and is read like any other parameter. From `examples/scheletro/context.xml`:

   ```xml
   <!-- Gli indirizzi: fra i modelli vince il primo; un file vero di www/ ha comunque la precedenza. -->
   <controller path="/" class="THomeController"/>
   <controller path="/nota/{id}" class="TNotaController"/>
   ```

3. **Read the parameter, fill the object, choose the view.** From
   `examples/scheletro/src/main/pascal/controllers/notacontroller.pas`:

   ```pascal
   procedure TNotaController.Get;
   var
     UnaNota: TNota;
   begin
     { la vista troverà l'oggetto col nome «Nota» }
     UnaNota := TNota(Bean('Nota'));
     if Note.Trova(IdChiesto(), UnaNota) then
       Mostra(UnaNota.Titolo, 'nota')
     else
       NonTrovata();
   end;
   ```

   `Bean('Nota')` gives the object the site file declares under that name
   (`<object name="Nota" class="TNota"/>`): it is the same one the view will call `Nota`. `Note` is the DAO,
   received from the site file ([04-beans-and-injection.md](04-beans-and-injection.md)). `IdChiesto` reads
   `QueryString('id')` and converts it. `Mostra` belongs to the base class of the site. From
   `examples/scheletro/src/main/pascal/controllers/basecontroller.pas`:

   ```pascal
   procedure TSiteController.Mostra(const Titolo, Vista: string);
   begin
     Pagina().Titolo := Titolo;
     Pagina().Token := CsrfToken();
     { si mostra una volta sola: leggerlo lo consuma }
     Pagina().Avviso := FlashValue('avviso');
     View(Vista);
   end;
   ```

   `View('nota')` chooses `nota.psp` in the views folder (`--views`). `NonTrovata`, in the same file, calls
   `NotFound()`, which sets status 404, and shows the view `404`.

4. **Answer a submitted form with `Post`.** `Post` is called only if the form carries the right `token` field,
   otherwise the response is 403. After a successful POST a redirect follows; `Flash` leaves a value for the
   next request, which `FlashValue` reads and consumes. Again from
   `examples/scheletro/src/main/pascal/controllers/notacontroller.pas`:

   ```pascal
   procedure TNotaController.Post;
   begin
     if not Note.Togli(IdChiesto()) then
     begin
       NonTrovata();
       Exit;
     end;
     Flash('avviso', 'Appunto tolto.');
     Redirect('/');
   end;
   ```

5. **Put several actions in one class.** From
   `examples/bottega/src/main/pascal/controllers/admin/admincategoriecontroller.pas`:

   ```pascal
   type
     TAdminCategorieController = class(TAdminController)
     private
       procedure MostraElenco;
     published
       procedure Elenco;
       procedure CreaOSposta(const Azione: string; Id: Int);
       procedure Scheda(Id: Int);
       procedure SalvaOTogli(Id: Int; const Azione: string);
     end;
   ```

   Its lines, from `examples/bottega/context.xml`:

   ```xml
   <action method="GET" path="/admin/categorie" class="TAdminCategorieController" action="Elenco"/>
   <action method="POST" path="/admin/categorie" class="TAdminCategorieController" action="CreaOSposta"/>
   <action method="GET" path="/admin/categorie/{id}" class="TAdminCategorieController" action="Scheda"/>
   <action method="POST" path="/admin/categorie/{id}" class="TAdminCategorieController" action="SalvaOTogli"/>
   ```

   An action is a `published` procedure. Its arguments are filled by the engine from the request, by name:
   first from the address (`Id` from `{id}`), otherwise from the form (`Azione` from the field `azione`),
   otherwise from what follows the `?`. Upper and lower case in the name do not matter. A missing argument is
   `0`, `False` or `''`; one that is there but does not have the shape of its type stops the action with
   `BadRequest` (400). A method other than GET and HEAD wants the form token, like `Post`.

## Trying it

    ./build.sh compile -m scheletro
    examples/scheletro/avvia.sh 8080 --dev

`http://127.0.0.1:8080/` shows the list of notes and the form to write one; once one is saved, the
server redirects to its page (`/nota/1` on a new database). A number that is not there (`/nota/999`) gives the
page «Pagina non trovata» with status 404.

    ./build.sh livetest -m scheletro       # expected last line: ALL OK (10 checks)

For the actions: `./build.sh compile -m bottega` and `./build.sh livetest -m bottega` (`ALL OK (279 checks)`).

## Typical errors

- A wrong class name in the site file stops the start-up:
  `sito.xml: <controller path="/" class="THomController">: la classe THomController non è fra quelle descritte
  dal generatore …`. The same holds for a class whose unit is not among those given to the generator.
- A function in the `published` section of a controller stops the build: `nella sezione published di un
  controller stanno le azioni, che sono procedure, e le proprietà che il file del sito riempie`.
- A form submitted without the `token` field: 403, and `Post` is not called.
- Among the patterns the first registered one that matches wins: in the bottega `/admin/prodotti/nuovo` comes
  before `/admin/prodotti/{id}`. If that pattern has no action for the method of the request the response is
  405 with the `Allow` header: a pattern registered later does not override it.
- `QueryString` and `Form` are case-sensitive on the field name; only the arguments of actions are not.

## To learn more

- [../objects/controllers.md](../objects/controllers.md): all the methods of a controller and the rules.
- [../objects/program.md](../objects/program.md): the dispatcher, actions, bound arguments, the JSON body,
  the error class of the site.
- [../objects/site-file.md](../objects/site-file.md): `<controller>`, `<action>` and the other elements.
- [05-view.md](05-view.md): the view the controller chooses; [12-rest-api.md](12-rest-api.md): REST APIs.
