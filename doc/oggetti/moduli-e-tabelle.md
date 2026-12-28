# Moduli e tabelle

[English](../en/objects/forms-and-tables.md) · **Italiano**

Fa parte di [`OGGETTI.md`](../OGGETTI.md).

## Moduli: `TPspForm` (unità `pspform`)

    PspBeans().Add('Modulo', 'TPspForm');

    Modulo := TPspForm(Bean('Modulo'));
    Modulo.Bind(['nome', 'email', 'cap']);              // dai campi inviati, senza spazi attorno
    Modulo.Required('nome', 'Scrivi il nome.');
    Modulo.Email('email', 'Indirizzo non valido.');
    Modulo.Digits('cap', 5, 'Il CAP ha cinque cifre.');
    if not Modulo.Valid() then begin View('modulo'); Exit; end;
    Modulo.CopyTo(Cliente);                             // proprietà published con il nome dei campi

| Metodo | Che cosa fa |
|---|---|
| `Bind(campi)`, `SetValue`, `LoadFromSession(campi, prefisso)`, `SaveToSession(prefisso)` | i valori |
| `Required`, `MaxLength`, `Email`, `Digits(campo, quante)`, `Letters(campo, quante)`, `OneOf(campo, ammessi)`, `Reject` | i controlli: l'ultimo argomento è il messaggio, e se manca il testo è quello del motore per quel motivo; un campo tiene il primo errore; quelli sul formato lasciano passare il vuoto |
| `CheckAs(campo, 'iban')`, `Check(campo, Validatore)` | il campo passato a un validatore della libreria `validator`, per nome o come oggetto (qui sotto) |
| `SetLabel(campo, 'Indirizzo di posta')` | l'etichetta del campo, per i testi e per l'elenco degli errori |
| `Valid`, `CopyTo(Oggetto)` | esito; valori nelle proprietà (testi, interi, booleani, `TDate`, `TTime`, `TDateTime`: un intero scritto male è un errore del campo; lo è anche una data scritta male o che non esiste, col messaggio del terzo argomento, `CopyTo(Oggetto, 'Scrivi un numero.', 'Scrivi una data valida.')`; un campo di data vuoto dà la data zero, anno 0) |
| nelle viste: `Modulo.Value('nome')`, `Modulo.Error('nome')`, `Modulo.ErrorCount` | per rimostrare il modulo |
| nelle viste: `Modulo.Caption('nome')`, `Modulo.ErrorCode('nome')`, `Modulo.Clean('nome')`, `Modulo.ErrorField(N)`, `Modulo.ErrorLine(N)` | l'etichetta; il codice del rifiuto (`required`, `email.tld`); il valore convertito; gli errori in ordine, da 1: il campo e la riga «Etichetta: testo», per un elenco in cima al modulo |

### I validatori nei moduli

    Modulo.Bind(['posta', 'conto', 'nascita', 'prezzo']);
    Modulo.SetLabel('conto', 'IBAN');
    Modulo.Required('posta');
    Modulo.CheckAs('posta', 'email');                   // «Il dominio non esiste: controlla la parte dopo l'ultimo punto.»
    Modulo.CheckAs('conto', 'iban');
    Modulo.CheckAs('nascita', 'date');                  // come il sito scrive le date
    Modulo.Check('prezzo', TDecimalValidator.Create('currency', ItalianNumbers(), 2, '0', '9999.99', '€'));
    if not Modulo.Valid() then begin View('modulo'); Exit; end;
    Conto := Modulo.Clean('conto');                     // «IT60X0542811101000000123456», comunque sia stato scritto

Un validatore dice **perché** rifiuta, con un motivo stabile (`format`, `checkdigit`, `tld`, `min`…), e il
motore ne fa il testo: prima cerca quello del validatore per quel motivo (`iban.checkdigit`), poi quello del
solo motivo (`checkdigit`). `ErrorCode` dà quella chiave, che non cambia se cambia il testo: è ciò che serve a
un programma (un'API, un test). Il valore giusto esce **convertito** in una forma sola (`Clean`): l'IBAN senza
spazi e in maiuscole, `1.234,50` come `1234.50`, `25/12/2026` come `2026-12-25`, un telefono come
`+390612345678`. `Value` resta ciò che la persona ha scritto, da rimostrare; `CopyTo` mette nell'oggetto il
valore convertito (una data scritta all'italiana arriva in una proprietà `TDate`).

| Nome | Che cosa controlla |
|---|---|
| `email`, `url`, `domain`, `ip`, `ipv4`, `ipv6` | posta, indirizzi `http` e `https`, nomi di dominio, indirizzi IP |
| `iban`, `creditcard`, `isbn`, `issn`, `isin`, `ean13`, `ean8`, `upca` | codici con la loro cifra di controllo; `creditcard` accetta **qualsiasi circuito** (da 12 a 19 cifre e la cifra di controllo: trova l'errore di battitura, non dice che la carta è di un circuito che il sito accetta) |
| `integer`, `decimal`, `percent`, `currency` | numeri, scritti come vuole il sito |
| `date`, `time`, `datetime` | date e ore, scritte come vuole il sito |
| `ittaxcode`, `itvat`, `itpostcode` | codice fiscale, partita IVA, CAP |
| `euvat` | partita IVA di un paese dell'Unione, con le due lettere davanti |
| `phone`, `itphone` | telefono col prefisso internazionale; il secondo mette `+39` se manca |

Dicono che un valore è **scritto bene**, non che esiste: nessuno apre una connessione. I limiti di ognuno
sono nel README della libreria (per esempio: la partita IVA di un paese dell'Unione è controllata nella forma e nelle cifre di controllo, non che sia registrata).

**I formati del sito** si decidono una volta, nel file del sito:

    <formats numbers="italian" date="d/M/yyyy" time="H:mm" currency="€ EUR" currency-decimals="2"/>

oppure dal programma, prima di avviare il server (unità `pspvalid`):

    PspSetFormats('italian', 'd/M/yyyy', 'H:mm', 'd/M/yyyy H:mm', '€ EUR', 2);

Numeri: `italian` (`1.234,5`), `english` (`1,234.5`), `plain` (`1234.5`), `easy` (virgola o punto per i
decimali, niente migliaia). Date e ore: un modello con `d dd M MM yyyy H HH m mm s ss`. Senza questa chiamata
valgono `easy` e ciò che mandano i campi `date`, `time` e `datetime-local` di un browser (`2026-12-25`,
`18:05`, `2026-12-25T18:05`): un sito che fa scrivere le date a mano in un campo di testo sceglie il modello
italiano.

**I testi** si sostituiscono, uno per uno, con `PspSetFaultText('iban.checkdigit', '{field}: una cifra è
sbagliata.')` o per il solo motivo (`PspSetFaultText('required', 'Manca: {field}.')`); `{field}` è l'etichetta
del campo, `{min}` e `{max}` i limiti del validatore, `{pattern}` come va scritta una data (`g/m/aaaa`). I
nostri testi cominciano con l'etichetta del campo, quando ne ha una («Prezzo: il minimo è 1.»; senza
etichetta, «Il minimo è 1.»); quelli del sito la mettono dove scrivono `{field}`. L'elenco in cima al
modulo lo fa `ErrorLine`, che non ripete un'etichetta già scritta. Un controllo del sito si aggiunge con `PspAddValidator('plate', TRegexValidator.Create('plate',
'[A-Z]{2}\d{3}[A-Z]{2}', True, RegexStepLimit))` e poi si usa per nome. Nel file del sito un testo si
sostituisce con `<message key="required" text="Manca: {field}."/>`.

### Le regole dichiarate una volta

Scrivere i controlli nel controller va bene per un modulo; quando lo stesso oggetto si riempie in più
punti, le regole si dichiarano **una volta**, in uno di due posti (è l'`AnnotationValidator` di
openutils-spring, senza le annotazioni che Pascal non ha).

**Nella classe**, accanto alle proprietà (unità `psprules`):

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
      Into.Range('nascita', 'date', '1900-01-01', '');     // limiti nella forma del valore
    end;

**Nel file del sito**, che si cambia senza ricompilare:

    <rules class="TCliente">
      <field name="Nome" label="Nome" required="true" max-length="80"/>
      <field name="Posta" label="Indirizzo di posta" required="true" type="email"/>
      <field name="Nascita" type="date" min="1900-01-01" message="Controlla la data di nascita."/>
    </rules>

Nel controller resta una riga:

    Modulo := TPspForm(Bean('Modulo'));
    if not Modulo.Validate(Cliente) then begin View('cliente'); Exit; end;
    Clienti.Save(Cliente);

`Validate` prende dalla richiesta **i campi che le regole nominano** (senza spazi attorno), fa i controlli
nell'ordine in cui sono scritti e, se passano, mette i valori nell'oggetto come `CopyTo`. Un campo che le
regole non nominano non viene letto: chi invia la richiesta non decide una proprietà che il modulo non
prevede (`Into.Accept('note')`, o `<field name="Note"/>`, per un campo senza controlli). Se i due posti
dicono cose diverse **vince il file del sito, campo per campo**: i campi che nomina seguono lui (etichetta
e controlli, tutti), gli altri restano come li dichiara la classe.

| In Pascal | Nel file del sito (`<field name="…"`) | |
|---|---|---|
| `SetLabel(campo, testo)` | `label="…"` | l'etichetta |
| `Required(campo)` | `required="true"`, `required-message="…"` | obbligatorio |
| `MaxLength(campo, 80)` | `max-length="80"` | lunghezza massima |
| `Digits(campo, 5)`, `Letters(campo, 2)` | `digits="5"`, `letters="2"` | solo cifre, solo lettere, quante |
| `OneOf(campo, 'S\|M\|L')` | `one-of="S\|M\|L"` | uno dei valori |
| `CheckAs(campo, 'iban')`, `Check(campo, Validatore)` | `type="iban"` | un validatore, per nome |
| `Range(campo, 'integer', '18', '130')` | `type="integer" min="18" max="130"` | fra due limiti: `integer`, `decimal`, `percent`, `currency`, `date`, `time`, `datetime` |
| `Pattern(campo, '[A-Z]{2}\d{3}')` | `pattern="[A-Z]{2}\d{3}"` | un'espressione regolare (tutto il valore) |
| `Accept(campo)` | `<field name="…"/>` | un campo senza controlli |
| ultimo argomento | `message="…"` | il testo al posto di quello del motore |

Un modulo che non riempie un oggetto ha regole con un nome suo, solo nel file del sito:
`<rules name="contact">…</rules>` e `Modulo.ValidateAs('contact')`. All'avvio il file è controllato: una
classe che non c'è, un campo che non è una proprietà scrivibile, un tipo sconosciuto, un limite scritto male
fermano il programma dicendo quale. `<formats>` vale per tutto il file ovunque sia scritto; chi cambia
`date` o `time` senza dire `datetime` ottiene «data, spazio, ora».

### Il blocco del campo nelle viste

Etichetta, casella, valore da rimostrare ed errore sono sempre gli stessi quattro pezzi: li scrive il modulo
(sono `ou:input`, `ou:select` ed `ou:errorbox` di openutils, come metodi invece che come tag).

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

`Modulo.Input('posta')` dopo un invio sbagliato scrive:

    <div class="field field-required field-error">
      <label for="posta">Indirizzo di posta</label>
      <input type="email" id="posta" name="posta" value="ada@gmail.cmo" maxlength="120"
             required aria-invalid="true" aria-describedby="posta-error">
      <p class="field-message" id="posta-error">Il dominio non esiste: controlla la parte dopo l'ultimo punto.</p>
    </div>

(su una riga sola). Tutto ciò che viene da fuori è già reso innocuo: il risultato si scrive com'è, con
`<%= … %>`, **senza** `Html()` attorno.

| Nella vista | Che cosa scrive |
|---|---|
| `Input(campo)` | la casella; il tipo viene dal controllo del campo: `email`, `url`, `tel`; `date`, `time`, `datetime-local` solo se il sito scrive date e ore come le manda il browser, altrimenti testo; per i numeri una casella di testo con la tastiera giusta (`inputmode`) |
| `InputAs(campo, 'password')` | la casella del tipo detto; una parola d'ordine non viene rimandata indietro |
| `TextArea(campo, righe)` | il testo su più righe |
| `Select(campo)` | l'elenco a scelta: le voci date dal controller con `Modulo.AddOption(campo, valore, testo)`, o i valori ammessi dalla regola (`OneOf`, `one-of`); in cima una voce vuota, se nessuno ne ha data una |
| `Checkbox(campo)` | la spunta, con l'etichetta dopo |
| `Hidden(campo)` | il campo nascosto col suo valore |
| `ErrorBox` | l'elenco degli errori («Etichetta: testo», ognuno un collegamento al suo campo); niente se non ce ne sono |

`required` e `maxlength` vengono **dalle regole**, comunque siano state dichiarate (classe, file del sito,
controller): una regola cambiata nel file del sito cambia anche la casella. Per un modulo non ancora inviato
il controller le fa conoscere senza controllare nulla:

    procedure TClienteController.Get;
    begin
      TPspForm(Bean('Modulo')).Prepare(Cliente);          // o PrepareAs('contact')
      View('cliente');
    end;

Le classi CSS sono `field`, `field-required`, `field-error`, `field-check`, `field-message`,
`form-errors`: l'aspetto è del foglio di stile del sito. Con `required` il browser ferma l'invio di un campo
vuoto prima che arrivi al server: i controlli del server restano, perché una richiesta si può mandare anche
senza browser.

Dove guardare un esempio intero: nella bottega la cassa prende le regole dal file del sito
(`<rules name="checkout">` in `context.xml`, `checkoutcontroller.pas`, `views/checkout.psp`; il CAP secondo
il paese resta nel controller, perché guarda due campi), il modulo di un prodotto dalla classe
(`TDatiProdotto.Rules` in `adminprodotticontroller.pas`, `views/admin/prodotto.psp`), quello di un utente
dai controlli chiamati nel controller; nello scheletro gli appunti (`<rules name="note">`).

## Tabelle: `TPspTable` (unità `psptable`)

Sul modello di DisplayTag: il controller dichiara colonne e righe, la vista scrive `<%= Tabella.Render %>`
e ottiene `<table>` con intestazioni che ordinano e collegamenti alle pagine.

    PspBeans().Add('Tabella', 'TPspTable');

    Tabella.Setup('/listino', 15);                      // indirizzo e righe per pagina
    Tabella.AddColumn('nome', 'Prodotto', True);        // nome, titolo, ordinabile
    Tabella.AddColumn('prezzo', 'Prezzo', True, 'numero');   // con una classe CSS
    Tabella.ReadRequest('nome');                        // ?o=colonna&d=giu&p=3
    // senza la richiesta (un'API, un lavoro): Tabella.Choose('nome', False, 3);
    Tabella.Total := Prodotti().Quanti();
    Prodotti().Listino(Tabella.SortColumn, Tabella.Descending, Tabella.Offset, Tabella.PageSize, Elenco);
    Riga := Tabella.AddRow();
    Tabella.SetCell(Riga, 'nome', Prodotto.Nome);       // testo: esce protetto
    Tabella.SetCellHtml(Riga, 'prezzo', '<b>3,00 €</b>');

- `SortColumn` è sempre uno dei nomi dichiarati ordinabili (altrimenti quello predefinito): il DAO lo
  traduce in un pezzo di SQL scritto da lui, e nell'SQL non arriva mai testo del visitatore.
- Nelle viste anche `Tabella.Pager`, `Tabella.Cell(riga, 'colonna')`, `RowCount`, `Total`, `Page`, `Pages`,
  `Caption`, `CssClass`, `EmptyText`. Esempio: `/listino` nella bottega.
