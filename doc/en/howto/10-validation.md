# How to validate a form with declared rules

**English** · [Italiano](../../howto/10-validazione.md)

At the end a form has its rules written once: the controller applies them with one line, the view derives
the input boxes from them, and after a wrong submission the page comes back with the values that were
written and the refusal next to each field.

## In Spring

This is Bean Validation: `@NotNull`, `@Size`, `@Email` on the fields of the class, `@Valid` and
`BindingResult` in the controller, `<form:errors>` in the JSP. Here there are no annotations on fields: the
rules live in the `Rules` method of the class or in `<rules>` in the site file. The `BindingResult` is the
`Modulo` object (`TPspForm`): it holds the written values and the refusals, and it also writes the input
boxes in the view.

## The steps

1. **Declare the form among the objects of the views.** It is a class of the engine; the name is the one
   the view finds it by. From `examples/scheletro/context.xml`:

   ```xml
   <object name="Modulo" class="TPspForm"/>
   ```

2. **Write the rules in the site file, with a name.** This suits a form that does not fill an object.
   Again from `examples/scheletro/context.xml`:

   ```xml
   <rules name="note">
     <field name="titolo" label="Titolo" required="true" required-message="Scrivi un titolo." max-length="100" message="Al massimo 100 caratteri."/>
     <field name="testo" label="Testo" max-length="5000" message="Al massimo 5000 caratteri."/>
   </rules>
   ```

   `label` is the label of the box, `required-message` and `message` the texts of the refusals (without them
   the engine's text for that fault is used). The file changes without recompiling: a restart is enough.

3. **Apply them in the controller.** `PrepareAs` makes the rules known to a form not yet submitted,
   `ValidateAs` takes from the request the fields the rules name and checks them. From
   `examples/scheletro/src/main/pascal/controllers/homecontroller.pas`:

   ```pascal
   procedure THomeController.Get;
   begin
     { il modulo vuoto: le regole servono solo a disegnare le caselle }
     TPspForm(Bean('Modulo')).PrepareAs('note');
     MostraElenco();
   end;

   procedure THomeController.Post;
   { … }
     Modulo := TPspForm(Bean('Modulo'));
     if not Modulo.ValidateAs('note') then
     begin
       MostraElenco();
       Exit;
     end;
     Id := Note.Crea(Trim(Modulo.Value('titolo')), Modulo.Value('testo'));
     { … }
     Redirect('/nota/' + IntToStr(Id));
   end;
   ```

4. **Let the form write the boxes.** Label, box, value to show again and error are one block; `required`
   and `maxlength` come from the rules. The list of all refusals at the top of the form is
   `Modulo.ErrorBox` (`examples/bottega/views/checkout.psp`). From `examples/scheletro/views/home.psp`:

   ```
   <form method="post" action="/">
     <% CampoToken; %>
     <%= Modulo.Input('titolo') %>
     <%= Modulo.TextArea('testo', 5) %>
   </form>
   ```

5. **Or declare the rules in the class.** When the form fills an object, the rules live in its `Rules`
   method. From `examples/bottega/src/main/pascal/controllers/admin/adminprodotticontroller.pas`:

   ```pascal
   procedure TDatiProdotto.Rules(Into: TPspRuleSet);
   begin
     Into.SetLabel('nome', 'Nome');
     Into.Required('nome', 'Scrivi il nome.');
     { … }
     Into.Range('prezzo', 'currency', '0.01', '999999.99', PREZZO_SBAGLIATO);
     { … }
     Into.Pattern('colore', '#[0-9a-fA-F]{6}', 'Un colore come #a0522d.');
     { … }
     Into.Accept('in_vendita');
   end;
   ```

   In the controller the line is `Campi.Validate(Dati)` (same file, function `Controlla`). The site file can
   change these rules field by field with `<rules class="TClasse">`: for the fields it names, it wins.

6. **Use the validators by name.** `type` in the site file (`CheckAs` in Pascal) hands the field to a
   validator of the engine. From `examples/bottega/context.xml`, the `checkout` rules:

   ```xml
   <field name="email" label="Email" required="true" required-message="Scrivi un indirizzo email valido: serve per la conferma." max-length="120" type="email" message="Scrivi un indirizzo email valido: serve per la conferma."/>
   <field name="telefono" label="Telefono (facoltativo)" max-length="30" type="itphone" message="Scrivi il numero col prefisso, per esempio 02 1234567."/>
   ```

   The list of names (`email`, `iban`, `date`, `currency`, `ittaxcode`…) and the formats of the site
   (`<formats>`: how numbers, dates and amounts are written; `<message>`: the text of a refusal) are
   described in [../objects/forms-and-tables.md](../objects/forms-and-tables.md), "Validators in forms": no
   example site declares `<formats>`.

7. **Leave in the controller what looks at two fields or at the database.** After the rules come the checks
   that depend on something else, and `Reject` marks a field as wrong. From
   `examples/bottega/src/main/pascal/controllers/checkoutcontroller.pas`:

   ```pascal
   Dati.ValidateAs('checkout');
   if Spedizioni.ZonaDi(Dati.Value('paese'), '') = '' then
     Dati.Reject('paese', 'Scegli un paese dall’elenco.')
   else if Dati.Value('paese') = 'IT' then
   begin
     Dati.Required('cap', 'Il CAP italiano ha cinque cifre.');
     Dati.CheckAs('cap', 'itpostcode', 'Il CAP italiano ha cinque cifre.');
     { … }
   end
   { … }
   if not Dati.Valid() then
   { … }
   ```

## Trying it

    ./build.sh compile -m scheletro
    examples/scheletro/avvia.sh 8080 --dev

At `http://127.0.0.1:8080/` submit the form without a title: the page comes back with "Scrivi un titolo."
next to the box and the text that was written is still there. The live test checks the same thing (check
"titolo mancante: rifiutato, il testo resta nel modulo"):

    ./build.sh livetest -m scheletro        # expected last line: ALL OK (10 checks)

## Typical errors

- A field the rules do not name **is not read** from the request: a field without checks must be named all
  the same, with `Into.Accept('campo')` or `<field name="…"/>`.
- The site file is checked at start, and a mistake stops the program saying which one. For example:
  «la classe TMaiVista non è fra quelle descritte dal generatore», «la classe TArticolo non ha una proprietà
  published scrivibile con questo nome», «regole: non c'è un controllo di nome "…" (ci sono: …)».
- The result of `Modulo.Input` is written as it is, with `<%= … %>`, **without** `Html()` around it: it is
  already escaped.
- Changing `date` or `time` in `<formats>` without saying `datetime` gives "date, space, time".
- The `email` validator refuses a domain that does not exist or is reserved for tests (`.test`,
  `.example`): test scripts use `example.com`.

## To learn more

- [05-view.md](05-view.md): how to write a view.
- [../objects/forms-and-tables.md](../objects/forms-and-tables.md): `TPspForm`, the validators, the rules,
  the field block in views.
- [../objects/site-file.md](../objects/site-file.md): `<rules>`, `<formats>`, `<message>`.
- [../technical/sessions-and-files.md](../technical/sessions-and-files.md): "Checks on values", the
  `validator` library and the engine's layer.
