# Come scrivere un'API REST con JSON

[English](../en/howto/12-rest-api.md) · **Italiano**

Alla fine un controller risponde in JSON a `GET`, `POST`, `PUT` e `DELETE`: legge il corpo JSON della
richiesta in un oggetto, risponde con gli stati giusti (201, 204, 404, 422) e dà gli errori in JSON.

## In Spring

È un `@RestController`: `@GetMapping` e gli altri per i metodi, `@PathVariable` per i pezzi dell'indirizzo,
`@RequestBody` per il corpo, `ResponseEntity` per lo stato, `ProblemDetail` per gli errori, Jackson per
scrivere gli oggetti. Qui il controller è quello di sempre: metodo e indirizzo di ogni azione stanno nel file
del sito, con `api="true"`; il corpo JSON riempie un argomento `TPspRequestData`, e l'oggetto diventa JSON
con una chiamata esplicita (`PspJsonOf`), non perché l'azione lo restituisce.

## I passi

1. **Rispondere JSON da un controller.** `Json(Testo)` dà una risposta `application/json`; il testo lo compone
   un `TPspJsonObject` (unità `pspjson`). Da
   `examples/bottega/src/main/pascal/controllers/carrelloapicontroller.pas`:

   ```pascal
     Risposta := TPspJsonObject.Create();
     { … }
     Risposta.AddInteger('pezzi', CarrelloPezzi(TestoCarrello()));
     Risposta.AddText('avviso', Avviso);
     Json(Risposta.Text());
   ```

   Questo indirizzo (`/api/carrello`) è per il JavaScript del sito stesso: la sessione vale come per una
   pagina, e il token dei moduli lo controlla il controller, per rispondere in JSON anche quando manca.

2. **Dichiarare gli indirizzi dell'API, un'azione per metodo.** Da `examples/bottega/context.xml`:

   ```xml
   <action method="GET" path="/api/prodotti" class="TApiProdottiController" action="Elenco" api="true"/>
   <action method="POST" path="/api/prodotti" class="TApiProdottiController" action="Crea" api="true"/>
   <action method="GET" path="/api/prodotti/{id}" class="TApiProdottiController" action="Scheda" api="true"/>
   <action method="PUT" path="/api/prodotti/{id}" class="TApiProdottiController" action="Cambia" api="true"/>
   <action method="DELETE" path="/api/prodotti/{id}" class="TApiProdottiController" action="Togli" api="true"/>
   ```

   I metodi ammessi sono `GET` (vale anche per `HEAD`), `POST`, `PUT`, `PATCH`, `DELETE`. `api="true"` cambia
   tre cose: il token dei moduli non serve; un corpo da modulo (`application/x-www-form-urlencoded`,
   `multipart/form-data`, `text/plain`) è rifiutato con 415; gli errori sono sempre JSON.

3. **Dire che cosa arriva.** Il pezzo `{id}` dell'indirizzo e i campi del corpo JSON arrivano negli argomenti
   dell'azione; un argomento di una classe che deriva da `TPspRequestData` è riempito dal motore, proprietà
   per proprietà. Da `examples/bottega/src/main/pascal/controllers/apiprodotticontroller.pas`:

   ```pascal
   TProdottoDati = class(TPspRequestData)
   { … }
   published
     property Nome: string read FNome write FNome;
     { … }
     property CategoriaId: Int read FCategoriaId write FCategoriaId;
     property Prezzo: Int read FPrezzo write FPrezzo;
     { … }
   end;

   TApiProdottiController = class(TPspController)
   { … }
     procedure Elenco(Pagina: Int);
     procedure Scheda(Id: Int);
     procedure Crea(Dati: TProdottoDati);
     procedure Cambia(Id: Int; Dati: TProdottoDati);
     procedure Togli(Id: Int);
   end;
   ```

   La classe ha solo ciò che chi chiama può decidere. Un valore che non ha la forma giusta (un testo dove va
   un numero) riceve 400 prima dell'azione; un campo che manca o è `null` resta com'era.

4. **Scrivere un oggetto come JSON.** `PspJsonOf(Oggetto)` scrive le proprietà `published` di una classe
   `TPspBean`. Dallo stesso file:

   ```pascal
     Trovato := Prodotti.PerAmministrazione(Id);
     { un prodotto fuori vendita lo vede solo chi porta un token }
     if (Trovato = nil) or (not Trovato.InVendita and not Riconosciuto()) then
       Manca(Id)
     else
       Json(PspJsonOf(Trovato));
   ```

   Per un elenco a pagine, `AddBean` su un `TPspJsonArray` e `PspJsonPage`, che dà sempre la stessa forma
   (`{"items":[…],"page":2,"pageSize":20,"total":95,"pages":5}`). Dall'azione `Elenco`:

   ```pascal
     Lista := TPspJsonArray.Create();
     for Indice := 0 to Trovati.Conta - 1 do
       Lista.AddBean(Trovati.Voce(Indice));
     Json(PspJsonPage(Lista, Numero, PER_PAGINA, Prodotti.Quanti(Tutti)));
   ```

5. **Rispondere con lo stato giusto.** `Created(Indirizzo)` è 201 con `Location`, `NoContent` 204,
   `Conflict` 409, `Unprocessable` 422, `Fail(Stato, 'motivo')` ogni altro errore. Dall'azione
   `Crea` e dai metodi `Manca` e `Validi` dello stesso file:

   ```pascal
     Registra('prodotto.creato', Dati.Nome, 'numero ' + IntToStr(Id));
     Created('/api/prodotti/' + IntToStr(Id));
     Json(PspJsonOf(Prodotti.PerAmministrazione(Id)));
     { … }
     Fail(404, 'Nessun prodotto col numero ' + IntToStr(Id) + '.');
     { … }
       Unprocessable('Il prezzo è in centesimi, maggiore di zero.');
   ```

   L'errore esce come «problema» (`application/problem+json`), per esempio
   `{"status":404,"title":"Not Found","detail":"Nessun prodotto col numero 99999."}` (è il corpo atteso dalla
   prova `RestApi` in `examples/bottega/src/test/pascal/bottega.livetests.pas`). Lo stesso vale per ciò che
   risponde il motore: argomento sbagliato (400), metodo non ammesso (405), indirizzo che non c'è (404).

6. **Dire chi può chiamarla.** Un indirizzo `api="true"` non è più protetto dal token dei moduli: senza una
   regola o un intercettore è aperto a chiunque. Da `examples/bottega/context.xml`:

   ```xml
   <protect path="/api/prodotti" methods="POST, PUT, DELETE" role="amministratore, catalogo" scope="scrittura"/>
   <cors path="/api/prodotti" origin="*" methods="GET" headers="Content-Type"/>
   ```

   Qui leggere è libero e per scrivere serve un token personale (`Authorization: Bearer psp_…`) con l'ambito
   `scrittura`, di un utente con uno di quei ruoli: 401 senza token, 403 se mancano l'ambito o il ruolo. Lo
   applica il motore prima del controller. `<cors>` serve solo a chi chiama da un browser di un altro sito.

## Provarlo

    ./build.sh compile -m bottega
    examples/bottega/avvia.sh 8091 --dev

Leggere è libero: `http://127.0.0.1:8091/api/prodotti/1` risponde il JSON del prodotto 1
(`{"Categoria":…,"CategoriaId":…,…,"Id":1,…`). Per scrivere serve un token, che un utente dell'area riservata
crea da `/admin/profilo` (l'area vuole `BOTTEGA_ADMIN` e `BOTTEGA_ADMIN_PASSWORD` al primo avvio, come dice
`examples/bottega/avvia.sh`). La chiamata è quella di `doc/oggetti/programma.md`:

    curl -H 'Authorization: Bearer psp_…' -H 'Content-Type: application/json' \
         -d '{"nome":"Lampada","prezzo":1990,"categoriaId":1}' http://127.0.0.1:8091/api/prodotti

La risposta attesa è 201 con `Location: /api/prodotti/N`. Tutto il giro (token, 401, 403, 415, 422, 201,
`PUT`, `DELETE`, registro) lo fa la prova della bottega:

    ./build.sh livetest -m bottega          # ultima riga attesa: ALL OK (285 checks)

## Errori tipici

- Un indirizzo `api="true"` senza `<protect>` né un intercettore è aperto a chiunque.
- Un tipo sbagliato nel JSON (`"prezzo":"caro"`): 400, col campo nel motivo («Prezzo» non è un numero
  intero). I dati di forma giusta ma che non vanno bene sono del controller: `Unprocessable`, 422.
- Un metodo senza azione su un indirizzo che ne ha (`PATCH /api/prodotti/1`): 405 con `Allow`.
- L'argomento che riceve il corpo deriva da `TPspRequestData`: passare il modello che si salva nella base
  (una classe `TPspBean` con `Id`, `Ruolo`…) ferma la build con un messaggio che dice perché.

## Per saperne di più

- [02-controller.md](02-controller.md): il controller e le sue azioni, da cui parte questa guida.
- [../oggetti/programma.md](../oggetti/programma.md): «Più azioni per controller» (corpo JSON, `api="true"`,
  oggetti annidati e liste, risposte di un'API, errori in JSON, CORS) e gli argomenti delle azioni.
- [../oggetti/controller.md](../oggetti/controller.md): `Json`, `Status`, `ContentType` e gli altri metodi.
- [../oggetti/file-del-sito.md](../oggetti/file-del-sito.md): `<action>`, `<protect>`, `<cors>`.
- [../oggetti/autenticazione.md](../oggetti/autenticazione.md): i token personali e i loro ambiti.
