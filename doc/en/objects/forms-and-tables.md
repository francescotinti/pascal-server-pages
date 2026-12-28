# Forms and tables

**English** · [Italiano](../../oggetti/moduli-e-tabelle.md)

Part of [`OBJECTS.md`](../OBJECTS.md).

## Forms: `TPspForm` (unit `pspform`)

    PspBeans().Add('Modulo', 'TPspForm');

    Modulo := TPspForm(Bean('Modulo'));
    Modulo.Bind(['nome', 'email', 'cap']);              // from the submitted fields, trimmed
    Modulo.Required('nome', 'Scrivi il nome.');
    Modulo.Email('email', 'Indirizzo non valido.');
    Modulo.Digits('cap', 5, 'Il CAP ha cinque cifre.');
    if not Modulo.Valid() then begin View('modulo'); Exit; end;
    Modulo.CopyTo(Cliente);                             // published properties with the names of the fields

| Method | What it does |
|---|---|
| `Bind(campi)`, `SetValue`, `LoadFromSession(campi, prefisso)`, `SaveToSession(prefisso)` | the values |
| `Required`, `MaxLength`, `Email`, `Digits(campo, quante)`, `Letters(campo, quante)`, `OneOf(campo, ammessi)`, `Reject` | the checks: the last argument is the message, and without it the text is the engine's for that fault; a field keeps the first error; the ones on format let an empty value through |
| `CheckAs(campo, 'iban')`, `Check(campo, Validatore)` | the field given to a validator of the `validator` library, by name or as an object (below) |
| `SetLabel(campo, 'Indirizzo di posta')` | the label of the field, for the texts and for the list of the errors |
| `Valid`, `CopyTo(Oggetto)` | outcome; values into the properties (texts, integers, booleans, `TDate`, `TTime`, `TDateTime`: a badly written integer is an error of the field; so is a date that is badly written or does not exist, with the message of the third argument, `CopyTo(Oggetto, 'Scrivi un numero.', 'Scrivi una data valida.')`; an empty date field gives the zero date, year 0) |
| in views: `Modulo.Value('nome')`, `Modulo.Error('nome')`, `Modulo.ErrorCount` | to show the form again |
| in views: `Modulo.Caption('nome')`, `Modulo.ErrorCode('nome')`, `Modulo.Clean('nome')`, `Modulo.ErrorField(N)`, `Modulo.ErrorLine(N)` | the label; the code of the refusal (`required`, `email.tld`); the converted value; the errors in order, from 1: the field and the line "Label: text", for a list at the top of the form |

### Validators in forms

    Modulo.Bind(['posta', 'conto', 'nascita', 'prezzo']);
    Modulo.SetLabel('conto', 'IBAN');
    Modulo.Required('posta');
    Modulo.CheckAs('posta', 'email');                   // «Il dominio non esiste: controlla la parte dopo l'ultimo punto.»
    Modulo.CheckAs('conto', 'iban');
    Modulo.CheckAs('nascita', 'date');                  // the way the site writes dates
    Modulo.Check('prezzo', TDecimalValidator.Create('currency', ItalianNumbers(), 2, '0', '9999.99', '€'));
    if not Modulo.Valid() then begin View('modulo'); Exit; end;
    Conto := Modulo.Clean('conto');                     // «IT60X0542811101000000123456», however it was written

A validator says **why** it refuses, with a stable fault (`format`, `checkdigit`, `tld`, `min`…), and the
engine makes the text from it: first it looks for the text of that validator for that fault
(`iban.checkdigit`), then for the one of the fault alone (`checkdigit`). `ErrorCode` gives that key, which
does not change when the text does: it is what a program needs (an API, a test). The right value comes out
**converted** to a single form (`Clean`): the IBAN without spaces and in capitals, `1.234,50` as `1234.50`,
`25/12/2026` as `2026-12-25`, a telephone as `+390612345678`. `Value` stays what the person wrote, to show
again; `CopyTo` puts the converted value into the object (a date written the Italian way reaches a `TDate`
property).

| Name | What it checks |
|---|---|
| `email`, `url`, `domain`, `ip`, `ipv4`, `ipv6` | e-mail, `http` and `https` addresses, domain names, IP addresses |
| `iban`, `creditcard`, `isbn`, `issn`, `isin`, `ean13`, `ean8`, `upca` | codes with their check digit; `creditcard` accepts **any brand** (12 to 19 digits and the check digit: it finds the typing mistake, it does not say the card is of a brand the site accepts) |
| `integer`, `decimal`, `percent`, `currency` | numbers, written the way the site wants |
| `date`, `time`, `datetime` | dates and times, written the way the site wants |
| `ittaxcode`, `itvat`, `itpostcode` | Italian tax code, VAT number, postcode |
| `euvat` | VAT number of a country of the Union, with its two letters in front |
| `phone`, `itphone` | telephone with the international prefix; the second puts `+39` when it is missing |

They say that a value is **written right**, not that it exists: none opens a connection. The limits of each
are in the README of the library (for example: the VAT number of a country of the Union is checked in its shape
and check digits, not that it is registered).

**The formats of the site** are decided once, in the site file:

    <formats numbers="italian" date="d/M/yyyy" time="H:mm" currency="€ EUR" currency-decimals="2"/>

or from the program, before the server starts (unit `pspvalid`):

    PspSetFormats('italian', 'd/M/yyyy', 'H:mm', 'd/M/yyyy H:mm', '€ EUR', 2);

Numbers: `italian` (`1.234,5`), `english` (`1,234.5`), `plain` (`1234.5`), `easy` (comma or dot for the
decimals, no thousands). Dates and times: a pattern with `d dd M MM yyyy H HH m mm s ss`. Without this call
the formats are `easy` and what the `date`, `time` and `datetime-local` fields of a browser send
(`2026-12-25`, `18:05`, `2026-12-25T18:05`): a site where dates are typed by hand in a text field chooses
the Italian pattern.

**The texts** (Italian) are replaced, one by one, with `PspSetFaultText('iban.checkdigit', '{field}: una
cifra è sbagliata.')` or for the fault alone (`PspSetFaultText('required', 'Manca: {field}.')`); `{field}` is
the label of the field, `{min}` and `{max}` the limits of the validator, `{pattern}` how a date is to be
written (`g/m/aaaa`). Our texts begin with the label of the field, when it has one ("Prezzo: il minimo è 1.";
without a label, "Il minimo è 1."); those of the site put it where they write `{field}`. The list at the
top of the form is made by `ErrorLine`, which does not repeat a label already written. A check of the site is added with `PspAddValidator('plate',
TRegexValidator.Create('plate', '[A-Z]{2}\d{3}[A-Z]{2}', True, RegexStepLimit))` and then used by name. In the
site file a text is replaced with `<message key="required" text="Manca: {field}."/>`.

### Rules declared once

Writing the checks in the controller is fine for one form; when the same object is filled in several
places, the rules are declared **once**, in one of two places (it is the `AnnotationValidator` of
openutils-spring, without the annotations Pascal does not have).

**In the class**, next to the properties (unit `psprules`):

    TCliente = class(TPspBean)
    public
      procedure Rules(Into: TPspRuleSet); override;
    published
      property Nome: string read FNome write FNome;
      property Posta: string read FPosta write FPosta;
      property Nascita: TDate read FNascita write FNascita;
    end;

    procedure TCliente.Rules(Into: TPspRuleSet);
    begin
      Into.SetLabel('nome', 'Nome');
      Into.Required('nome');
      Into.MaxLength('nome', 80);
      Into.SetLabel('posta', 'Indirizzo di posta');
      Into.Required('posta');
      Into.CheckAs('posta', 'email');
      Into.Range('nascita', 'date', '1900-01-01', '');     // limits in the form of the value
    end;

**In the site file**, which is changed without recompiling:

    <rules class="TCliente">
      <field name="Nome" label="Nome" required="true" max-length="80"/>
      <field name="Posta" label="Indirizzo di posta" required="true" type="email"/>
      <field name="Nascita" type="date" min="1900-01-01" message="Controlla la data di nascita."/>
    </rules>

One line is left in the controller:

    Modulo := TPspForm(Bean('Modulo'));
    if not Modulo.Validate(Cliente) then begin View('cliente'); Exit; end;
    Clienti.Save(Cliente);

`Validate` takes from the request **the fields the rules name** (trimmed), runs the checks in the order
they are written and, if they pass, puts the values into the object like `CopyTo`. A field the rules do
not name is not read: whoever sends the request does not decide a property the form does not foresee
(`Into.Accept('note')`, or `<field name="Note"/>`, for a field without checks). When the two places
disagree **the site file wins, field by field**: the fields it names follow it (label and checks, all of
them), the others stay as the class declares them.

| In Pascal | In the site file (`<field name="…"`) | |
|---|---|---|
| `SetLabel(campo, testo)` | `label="…"` | the label |
| `Required(campo)` | `required="true"`, `required-message="…"` | required |
| `MaxLength(campo, 80)` | `max-length="80"` | maximum length |
| `Digits(campo, 5)`, `Letters(campo, 2)` | `digits="5"`, `letters="2"` | digits only, letters only, how many |
| `OneOf(campo, 'S\|M\|L')` | `one-of="S\|M\|L"` | one of the values |
| `CheckAs(campo, 'iban')`, `Check(campo, Validatore)` | `type="iban"` | a validator, by name |
| `Range(campo, 'integer', '18', '130')` | `type="integer" min="18" max="130"` | between two limits: `integer`, `decimal`, `percent`, `currency`, `date`, `time`, `datetime` |
| `Pattern(campo, '[A-Z]{2}\d{3}')` | `pattern="[A-Z]{2}\d{3}"` | a regular expression (the whole value) |
| `Accept(campo)` | `<field name="…"/>` | a field without checks |
| last argument | `message="…"` | the text instead of the engine's |

A form that does not fill an object has rules with a name of their own, in the site file only:
`<rules name="contact">…</rules>` and `Modulo.ValidateAs('contact')`. At startup the file is checked: a
class that does not exist, a field that is not a writable property, an unknown type, a badly written limit
stop the program saying which. `<formats>` holds for the whole file wherever it is written; changing
`date` or `time` without saying `datetime` gives "date, space, time".

### The field block in views

Label, input, value to show again and error are always the same four pieces: the form writes them (they
are `ou:input`, `ou:select` and `ou:errorbox` of openutils, as methods instead of tags).

    <form method="post">
      <%= Modulo.ErrorBox %>
      <%= Modulo.Input('nome') %>
      <%= Modulo.Input('posta') %>
      <%= Modulo.Select('paese') %>
      <%= Modulo.TextArea('note', 4) %>
      <%= Modulo.Checkbox('privacy') %>
      <input type="hidden" name="token" value="<%= Token %>">
      <button>Invia</button>
    </form>

After a wrong submission `Modulo.Input('posta')` writes:

    <div class="field field-required field-error">
      <label for="posta">Indirizzo di posta</label>
      <input type="email" id="posta" name="posta" value="ada@gmail.cmo" maxlength="120"
             required aria-invalid="true" aria-describedby="posta-error">
      <p class="field-message" id="posta-error">Il dominio non esiste: controlla la parte dopo l'ultimo punto.</p>
    </div>

(on one line). Everything that comes from outside is already made harmless: the result is written as it
is, with `<%= … %>`, **without** `Html()` around it.

| In the view | What it writes |
|---|---|
| `Input(campo)` | the input; its type comes from the check of the field: `email`, `url`, `tel`; `date`, `time`, `datetime-local` only if the site writes dates and times the way the browser sends them, otherwise text; for numbers a text input with the right keyboard (`inputmode`) |
| `InputAs(campo, 'password')` | the input of the given type; a password is not sent back |
| `TextArea(campo, righe)` | the text on several lines |
| `Select(campo)` | the choice list: the entries given by the controller with `Modulo.AddOption(campo, valore, testo)`, or the values allowed by the rule (`OneOf`, `one-of`); an empty entry on top, if nobody gave one |
| `Checkbox(campo)` | the tick box, with the label after it |
| `Hidden(campo)` | the hidden field with its value |
| `ErrorBox` | the list of the errors ("Label: text", each a link to its field); nothing when there are none |

`required` and `maxlength` come **from the rules**, however they were declared (class, site file,
controller): a rule changed in the site file changes the input too. For a form not yet submitted the
controller makes them known without checking anything:

    procedure TClienteController.Get;
    begin
      TPspForm(Bean('Modulo')).Prepare(Cliente);          // or PrepareAs('contact')
      View('cliente');
    end;

The CSS classes are `field`, `field-required`, `field-error`, `field-check`, `field-message`,
`form-errors`: the look belongs to the style sheet of the site. With `required` the browser stops the
submission of an empty field before it reaches the server: the checks of the server stay, because a request
can be sent without a browser too.

Where to look at a whole example: in the bottega the checkout takes the rules from the site file
(`<rules name="checkout">` in `context.xml`, `checkoutcontroller.pas`, `views/checkout.psp`; the postcode
according to the country stays in the controller, because it looks at two fields), the form of a product
from the class (`TDatiProdotto.Rules` in `adminprodotticontroller.pas`, `views/admin/prodotto.psp`), that of
a user from the checks called in the controller; in the scheletro the notes (`<rules name="note">`).

## Tables: `TPspTable` (unit `psptable`)

Modelled on DisplayTag: the controller declares columns and rows, the view writes `<%= Tabella.Render %>`
and gets a `<table>` with headings that sort and links to the pages.

    PspBeans().Add('Tabella', 'TPspTable');

    Tabella.Setup('/listino', 15);                      // address and rows per page
    Tabella.AddColumn('nome', 'Prodotto', True);        // name, title, sortable
    Tabella.AddColumn('prezzo', 'Prezzo', True, 'numero');   // with a CSS class
    Tabella.ReadRequest('nome');                        // ?o=colonna&d=giu&p=3
    // without the request (an API, a job): Tabella.Choose('nome', False, 3);
    Tabella.Total := Prodotti().Quanti();
    Prodotti().Listino(Tabella.SortColumn, Tabella.Descending, Tabella.Offset, Tabella.PageSize, Elenco);
    Riga := Tabella.AddRow();
    Tabella.SetCell(Riga, 'nome', Prodotto.Nome);       // text: comes out escaped
    Tabella.SetCellHtml(Riga, 'prezzo', '<b>3,00 €</b>');

- `SortColumn` is always one of the names declared sortable (otherwise the default one): the DAO
  translates it into a piece of SQL written by the DAO itself, and no visitor text ever reaches the SQL.
- In views also `Tabella.Pager`, `Tabella.Cell(riga, 'colonna')`, `RowCount`, `Total`, `Page`, `Pages`,
  `Caption`, `CssClass`, `EmptyText`. Example: `/listino` in the bottega.
