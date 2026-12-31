# Come scrivere una vista con le classi del sito

[English](../en/howto/05-view.md) · **Italiano**

Alla fine c'è una pagina `.psp` che il browser non può chiedere da sola: la mostra un controller, e dentro
trova già pronti l'oggetto da mostrare, il modulo coi suoi errori e la tabella con ordinamento e pagine.

## In JSP e DisplayTag

È una JSP sotto `WEB-INF` che riceve gli attributi del `Model`; il modulo è ciò che fanno `<form:input>` e
`<form:errors>`, la tabella è `<display:table>`. Le differenze principali: gli oggetti sono variabili Pascal
col loro tipo, e un errore nella vista indica file e riga; modulo e tabella sono oggetti con metodi
(`Modulo.Input('titolo')`, `Tabella.Render`), non tag; le colonne della tabella le dichiara il controller,
non la vista.

## I passi

1. **Mettere le viste fuori dalla radice.** La cartella si dà al programma con `--views`. `View('nota')` in un
   controller mostra `views/nota.psp`. Per le viste valgono il `before.psp` e le inclusioni della cartella
   delle viste, non quelli della radice. Da `examples/scheletro/avvia.sh`:

   ```
   exec "$SCHELETRO" --root="$HERE/www" --views="$HERE/views" --context="$HERE/context.xml" --port="$PORT" --db=scheletro="$DBFILE" "$@"
   ```

2. **Scrivere in `before.psp` ciò che serve a tutte.** Il server lo mette in testa a ogni vista: le sue
   dichiarazioni (`<%! … %>`) valgono ovunque. Nello stesso file c'è `CampoToken`, che scrive il campo
   nascosto `token` che ogni modulo inviato con POST deve avere. Da `examples/scheletro/views/before.psp`:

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

3. **Mostrare l'oggetto del controller.** `Nota` è l'oggetto che il file del sito dichiara
   (`<object name="Nota" class="TNota"/>`) e che il controller ha riempito con `Bean('Nota')`. La vista ne usa
   le proprietà `published`. Ciò che si scrive in pagina passa da `Html(…)`; ogni modulo inviato con POST
   porta `CampoToken`. Un elenco è un ciclo su un metodo `published` che restituisce un oggetto di una classe
   registrata (`Pagina.Nota(IndiceNota)`, `<class name="TNota"/>`); la variabile del ciclo si dichiara in
   `<%! var … %>`. Lo si vede in `examples/scheletro/views/home.psp`. Da `examples/scheletro/views/nota.psp`:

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

4. **Far scrivere le caselle al modulo (`TPspForm`).** Le regole dei campi, una volta, nel file del sito. Da
   `examples/scheletro/context.xml`:

   ```xml
   <rules name="note">
     <field name="titolo" label="Titolo" required="true" required-message="Scrivi un titolo." max-length="100" message="Al massimo 100 caratteri."/>
     <field name="testo" label="Testo" max-length="5000" message="Al massimo 5000 caratteri."/>
   </rules>
   ```

   Il controller le fa conoscere al modulo: `PrepareAs` per il modulo vuoto, `ValidateAs` per quello inviato.
   Da `examples/scheletro/src/main/pascal/controllers/homecontroller.pas`:

   ```pascal
   { il modulo vuoto: le regole servono solo a disegnare le caselle }
   TPspForm(Bean('Modulo')).PrepareAs('note');
   …
   if not Modulo.ValidateAs('note') then
   ```

   La vista scrive le caselle. Da `examples/scheletro/views/home.psp`:

   ```
   <form method="post" action="/">
     <% CampoToken; %>
     <%= Modulo.Input('titolo') %>
     <%= Modulo.TextArea('testo', 5) %>
     <p><button>Salva</button></p>
   </form>
   ```

   `Modulo.Input` scrive etichetta, casella, valore da rimostrare ed errore; `required` e `maxlength` vengono
   dalle regole. Il risultato è già reso innocuo: si scrive com'è, senza `Html()` attorno. Per un elenco a
   scelta `Modulo.Select`, per l'elenco degli errori in cima `Modulo.ErrorBox`
   (`examples/bottega/views/checkout.psp`).

5. **Far scrivere la tabella a `TPspTable`.** Il controller dichiara colonne e righe. Da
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

   La vista scrive una riga. Da `examples/bottega/views/listino.psp`:

   ```
   <%= Tabella.Render %>
   ```

   `Render` dà `<table>` con le intestazioni che ordinano e i collegamenti alle pagine. `SetCell` scrive un
   testo protetto, `SetCellHtml` HTML già pronto. Modulo e tabella sono del motore: nel file del sito
   `<object name="Modulo" class="TPspForm"/>` e `<object name="Tabella" class="TPspTable"/>`.

6. **Scrivere i pezzi di pagina come classi.** Nella bottega i pezzi che tornano (un campo, la scheda di un
   prodotto) sono classi dichiarate in `examples/bottega/views/before.psp`; la vista crea l'oggetto e gli dice
   `Scrivi`, come con un tag di una libreria JSP. Da `examples/bottega/views/admin/categoria.psp`:

   ```
   <% TCampoTesto.Create('nome', 'Nome', 'text').Scrivi; %>
   ```

## Provarlo

    ./build.sh compile -m scheletro
    examples/scheletro/avvia.sh 8080 --dev

`http://127.0.0.1:8080/` mostra l'elenco e il modulo. Un titolo vuoto lo ferma già il browser (la casella ha
`required`, dalle regole); a una richiesta inviata senza browser il server risponde con la stessa pagina e
«Scrivi un titolo.», come verifica la prova dal vivo. Con `--dev` una vista modificata si ricarica senza
ricompilare.

    ./build.sh livetest -m scheletro           # ultima riga attesa: ALL OK (10 checks)
    ./build.sh compile -m bottega
    examples/bottega/avvia.sh 8091 --dev       # http://127.0.0.1:8091/listino

## Errori tipici

- In una vista un nome uguale a quello di un oggetto del sito (una variabile `Nota`, `Modulo`, `Log`) dà
  «Duplicate identifier».
- Un errore in `before.psp` è un errore di tutte le pagine, comprese quelle d'errore; e ciò che scrive fuori
  dai blocchi, anche un a capo, esce in testa a ogni pagina.
- Le dichiarazioni vanno in `<%! var … %>`, non dentro `<% %>`.
- Un modulo senza `CampoToken`: all'invio il server risponde 403.
- Il nome dato a `View` ha solo lettere, cifre, `_`, `-` e `/`, e le inclusioni di una vista restano dentro
  la cartella delle viste.

## Per saperne di più

- [../oggetti/moduli-e-tabelle.md](../oggetti/moduli-e-tabelle.md): `TPspForm` (validatori, regole, il blocco
  del campo) e `TPspTable`.
- [../MANUALE.md](../MANUALE.md): come si scrive una pagina; «Pagine come viste di un controller», «Codice
  comune a tutte le pagine», «Classi nella pagina», «Includere un file in un altro».
- [../oggetti/controller.md](../oggetti/controller.md): `View` e la cartella delle viste.
- [../OGGETTI.md](../OGGETTI.md): che cosa una vista vede di un oggetto.
- [10-validazione.md](10-validazione.md): le regole dei moduli; [02-controller.md](02-controller.md): i controller.
