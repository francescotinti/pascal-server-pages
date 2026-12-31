# How to write a view with the classes of the site

**English** · [Italiano](../../howto/05-vista.md)

At the end there is a `.psp` page the browser cannot ask for on its own: a controller shows it, and inside it
finds, ready to use, the object to show, the form with its errors and the table with sorting and pages.

## In JSP and DisplayTag

It is a JSP under `WEB-INF` that receives the attributes of the `Model`; the form is what `<form:input>` and
`<form:errors>` do, the table is `<display:table>`. The main differences: the objects are Pascal variables
with their type, and an error in the view points to file and line; form and table are objects with methods
(`Modulo.Input('titolo')`, `Tabella.Render`), not tags; the columns of the table are declared by the
controller, not by the view.

## The steps

1. **Put the views outside the root.** The folder is given to the program with `--views`. `View('nota')` in a
   controller shows `views/nota.psp`. For the views, the `before.psp` and the includes that hold are those of
   the views folder, not those of the root. From `examples/scheletro/avvia.sh`:

   ```
   exec "$SCHELETRO" --root="$HERE/www" --views="$HERE/views" --context="$HERE/context.xml" --port="$PORT" --db=scheletro="$DBFILE" "$@"
   ```

2. **Write in `before.psp` what all of them need.** The server puts it at the top of every view: its
   declarations (`<%! … %>`) hold everywhere. In the same file there is `CampoToken`, which writes the hidden
   `token` field every form submitted with POST must have. From `examples/scheletro/views/before.psp`:

   ```
   <%!
   { … }
   function Html(const Testo: string): string;
   begin
     Result := Server.HTMLEncode(Testo);
   end;
   { … }
   %>
   ```

3. **Show the controller's object.** `Nota` is the object the site file declares
   (`<object name="Nota" class="TNota"/>`) and the controller has filled with `Bean('Nota')`. The view uses
   its `published` properties. What is written into the page goes through `Html(…)`; every form submitted with
   POST carries `CampoToken`. A list is a loop over a `published` method that returns an object of a
   registered class (`Pagina.Nota(IndiceNota)`, `<class name="TNota"/>`); the loop variable is declared in
   `<%! var … %>`. It can be seen in `examples/scheletro/views/home.psp`. From
   `examples/scheletro/views/nota.psp`:

   ```
   <!--#include file="parti/testa.inc"-->
   <h1><%= Html(Nota.Titolo) %></h1>
   <p class="nota">Scritto il <%= FormatDateTime('yyyy-mm-dd hh:nn', Nota.Creata) %></p>
   <p class="testo"><%= Html(Nota.Testo) %></p>
   <form method="post" action="nota/<%= Nota.Id %>">
     <% CampoToken; %>
     <p><a href="/">Torna all’elenco</a> <button>Togli</button></p>
   </form>
   <!--#include file="parti/piede.inc"-->
   ```

4. **Have the form write the boxes (`TPspForm`).** The rules of the fields, once, in the site file. From
   `examples/scheletro/context.xml`:

   ```xml
   <rules name="note">
     <field name="titolo" label="Titolo" required="true" required-message="Scrivi un titolo." max-length="100" message="Al massimo 100 caratteri."/>
     <field name="testo" label="Testo" max-length="5000" message="Al massimo 5000 caratteri."/>
   </rules>
   ```

   The controller makes them known to the form: `PrepareAs` for the empty form, `ValidateAs` for the submitted
   one. From `examples/scheletro/src/main/pascal/controllers/homecontroller.pas`:

   ```pascal
   { il modulo vuoto: le regole servono solo a disegnare le caselle }
   TPspForm(Bean('Modulo')).PrepareAs('note');
   …
   if not Modulo.ValidateAs('note') then
   ```

   The view writes the boxes. From `examples/scheletro/views/home.psp`:

   ```
   <form method="post" action="/">
     <% CampoToken; %>
     <%= Modulo.Input('titolo') %>
     <%= Modulo.TextArea('testo', 5) %>
     <p><button>Salva</button></p>
   </form>
   ```

   `Modulo.Input` writes label, box, the value to show again and the error; `required` and `maxlength` come
   from the rules. The result is already made harmless: it is written as it is, without `Html()` around it.
   For a choice list `Modulo.Select`, for the list of errors at the top `Modulo.ErrorBox`
   (`examples/bottega/views/checkout.psp`).

5. **Have `TPspTable` write the table.** The controller declares columns and rows. From
   `examples/bottega/src/main/pascal/controllers/listinocontroller.pas`:

   ```pascal
   Tabella := TPspTable(Bean('Tabella'));
   Tabella.Setup('/listino', RIGHE_PER_PAGINA);
   { … }
   Tabella.AddColumn('nome', 'Prodotto', True);
   { colonna e pagina chieste dal visitatore, ricontrollate contro le colonne dichiarate }
   Tabella.ReadRequest('nome');
   Tabella.Total := Prodotti.Quanti();
   { … }
       Riga := Tabella.AddRow();
       Tabella.SetCellHtml(Riga, 'nome', '<a href="' + Html(Prodotto.Indirizzo) + '">' + Html(Prodotto.Nome) + '</a>');
       Tabella.SetCell(Riga, 'categoria', Prodotto.Categoria);
   ```

   The view writes one line. From `examples/bottega/views/listino.psp`:

   ```
   <%= Tabella.Render %>
   ```

   `Render` gives a `<table>` with headers that sort and links to the pages. `SetCell` writes protected text,
   `SetCellHtml` ready-made HTML. Form and table belong to the engine: in the site file
   `<object name="Modulo" class="TPspForm"/>` and `<object name="Tabella" class="TPspTable"/>`.

6. **Write pieces of a page as classes.** In the bottega the pieces that come back (a field, the card of a
   product) are classes declared in `examples/bottega/views/before.psp`; the view creates the object and tells
   it `Scrivi`, as with a tag of a JSP library. From `examples/bottega/views/admin/categoria.psp`:

   ```
   <% TCampoTesto.Create('nome', 'Nome', 'text').Scrivi; %>
   ```

## Trying it

    ./build.sh compile -m scheletro
    examples/scheletro/avvia.sh 8080 --dev

`http://127.0.0.1:8080/` shows the list and the form. An empty title is already stopped by the browser (the
box has `required`, from the rules); to a request sent without a browser the server answers with the same
page and «Scrivi un titolo.», as the live test checks. With `--dev` a changed view is reloaded without
recompiling.

    ./build.sh livetest -m scheletro           # expected last line: ALL OK (10 checks)
    ./build.sh compile -m bottega
    examples/bottega/avvia.sh 8091 --dev       # http://127.0.0.1:8091/listino

## Typical errors

- In a view a name equal to that of an object of the site (a variable `Nota`, `Modulo`, `Log`) gives
  «Duplicate identifier».
- An error in `before.psp` is an error of all the pages, the error pages included; and what it writes outside
  the blocks, even a newline, comes out at the top of every page.
- Declarations go in `<%! var … %>`, not inside `<% %>`.
- A form without `CampoToken`: on submit the server answers 403.
- The name given to `View` has only letters, digits, `_`, `-` and `/`, and the includes of a view stay inside
  the views folder.

## To learn more

- [../objects/forms-and-tables.md](../objects/forms-and-tables.md): `TPspForm` (validators, rules, the field
  block) and `TPspTable`.
- [../MANUAL.md](../MANUAL.md): how a page is written; pages as views of a controller, code common to all
  pages, classes in the page, including a file in another.
- [../objects/controllers.md](../objects/controllers.md): `View` and the views folder.
- [../OBJECTS.md](../OBJECTS.md): what a view sees of an object.
- [10-validation.md](10-validation.md): the rules of forms; [02-controller.md](02-controller.md): controllers.
