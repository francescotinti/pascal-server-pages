# Come validare un modulo con le regole dichiarate

[English](../en/howto/10-validation.md) · **Italiano**

Alla fine un modulo ha le sue regole scritte una volta sola: il controller le applica con una riga, la vista
ne ricava le caselle, e dopo un invio sbagliato la pagina torna coi valori scritti e il rifiuto accanto a
ogni campo.

## In Spring

È la Bean Validation: `@NotNull`, `@Size`, `@Email` sui campi della classe, `@Valid` e `BindingResult` nel
controller, `<form:errors>` nella JSP. Qui le annotazioni sui campi non ci sono: le regole stanno nel metodo
`Rules` della classe oppure in `<rules>` del file del sito. Il `BindingResult` è l'oggetto `Modulo`
(`TPspForm`): tiene i valori scritti e i rifiuti, e in più scrive lui le caselle nella vista.

## I passi

1. **Dichiarare il modulo fra gli oggetti delle viste.** È una classe del motore; il nome è quello con cui la
   vista lo trova. Da `examples/scheletro/context.xml`:

   ```xml
   <object name="Modulo" class="TPspForm"/>
   ```

2. **Scrivere le regole nel file del sito, con un nome.** Va bene per un modulo che non riempie un oggetto.
   Sempre da `examples/scheletro/context.xml`:

   ```xml
   <rules name="note">
     <field name="titolo" label="Titolo" required="true" required-message="Scrivi un titolo." max-length="100" message="Al massimo 100 caratteri."/>
     <field name="testo" label="Testo" max-length="5000" message="Al massimo 5000 caratteri."/>
   </rules>
   ```

   `label` è l'etichetta della casella, `required-message` e `message` i testi dei rifiuti (se mancano vale il
   testo del motore per quel motivo). Il file si cambia senza ricompilare: basta riavviare.

3. **Applicarle nel controller.** `PrepareAs` fa conoscere le regole al modulo non ancora inviato,
   `ValidateAs` prende dalla richiesta i campi che le regole nominano e li controlla. Da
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

4. **Far scrivere le caselle al modulo.** Etichetta, casella, valore da rimostrare ed errore sono un blocco
   solo; `required` e `maxlength` vengono dalle regole. L'elenco di tutti i rifiuti in cima al modulo è
   `Modulo.ErrorBox` (`examples/bottega/views/checkout.psp`). Da `examples/scheletro/views/home.psp`:

   ```
   <form method="post" action="/">
     <% CampoToken; %>
     <%= Modulo.Input('titolo') %>
     <%= Modulo.TextArea('testo', 5) %>
   </form>
   ```

5. **Oppure dichiarare le regole nella classe.** Quando il modulo riempie un oggetto, le regole stanno nel
   suo metodo `Rules`. Da `examples/bottega/src/main/pascal/controllers/admin/adminprodotticontroller.pas`:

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

   Nel controller la riga è `Campi.Validate(Dati)` (stesso file, funzione `Controlla`). Il file del sito può
   cambiare queste regole campo per campo con `<rules class="TClasse">`: per i campi che nomina vince lui.

6. **Usare i validatori per nome.** `type` nel file del sito (`CheckAs` in Pascal) passa il campo a un
   validatore del motore. Da `examples/bottega/context.xml`, le regole `checkout`:

   ```xml
   <field name="email" label="Email" required="true" required-message="Scrivi un indirizzo email valido: serve per la conferma." max-length="120" type="email" message="Scrivi un indirizzo email valido: serve per la conferma."/>
   <field name="telefono" label="Telefono (facoltativo)" max-length="30" type="itphone" message="Scrivi il numero col prefisso, per esempio 02 1234567."/>
   ```

   L'elenco dei nomi (`email`, `iban`, `date`, `currency`, `ittaxcode`…) e i formati del sito (`<formats>`:
   come si scrivono numeri, date e importi; `<message>`: il testo di un rifiuto) sono descritti in
   [../oggetti/moduli-e-tabelle.md](../oggetti/moduli-e-tabelle.md), «I validatori nei moduli»: nessun sito
   d'esempio dichiara `<formats>`.

7. **Lasciare nel controller ciò che guarda due campi o la base.** Dopo le regole si aggiungono i controlli
   che dipendono da altro, e `Reject` segna un campo come sbagliato. Da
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

## Provarlo

    ./build.sh compile -m scheletro
    examples/scheletro/avvia.sh 8080 --dev

All'indirizzo `http://127.0.0.1:8080/` si invia il modulo senza titolo: la pagina torna con «Scrivi un
titolo.» accanto alla casella e il testo scritto è ancora lì. La stessa cosa la controlla la prova dal vivo
(verifica «titolo mancante: rifiutato, il testo resta nel modulo»):

    ./build.sh livetest -m scheletro        # ultima riga attesa: ALL OK (10 checks)

## Errori tipici

- Un campo che le regole non nominano **non viene letto** dalla richiesta: un campo senza controlli va
  nominato lo stesso, con `Into.Accept('campo')` o `<field name="…"/>`.
- Il file del sito è controllato all'avvio, e un errore ferma il programma dicendo quale. Per esempio:
  «la classe TMaiVista non è fra quelle descritte dal generatore», «la classe TArticolo non ha una proprietà
  published scrivibile con questo nome», «regole: non c'è un controllo di nome "…" (ci sono: …)».
- Il risultato di `Modulo.Input` si scrive com'è, con `<%= … %>`, **senza** `Html()` attorno: è già protetto.
- Chi cambia `date` o `time` in `<formats>` senza dire `datetime` ottiene «data, spazio, ora».
- Il validatore `email` rifiuta un dominio che non esiste o riservato alle prove (`.test`, `.example`): negli
  script di prova si usa `example.com`.

## Per saperne di più

- [05-vista.md](05-vista.md): come si scrive una vista.
- [../oggetti/moduli-e-tabelle.md](../oggetti/moduli-e-tabelle.md): `TPspForm`, i validatori, le regole, il
  blocco del campo nelle viste.
- [../oggetti/file-del-sito.md](../oggetti/file-del-sito.md): `<rules>`, `<formats>`, `<message>`.
- [../tecnico/sessioni-e-file.md](../tecnico/sessioni-e-file.md): «Controlli sui valori», la libreria
  `validator` e lo strato del motore.
