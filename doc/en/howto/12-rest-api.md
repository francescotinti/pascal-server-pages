# How to write a REST API with JSON

**English** · [Italiano](../../howto/12-api-rest.md)

At the end a controller answers `GET`, `POST`, `PUT` and `DELETE` in JSON: it reads the JSON body of the
request into an object, answers with the right status codes (201, 204, 404, 422) and gives errors in JSON.

## In Spring

This is a `@RestController`: `@GetMapping` and the others for the methods, `@PathVariable` for the pieces
of the address, `@RequestBody` for the body, `ResponseEntity` for the status, `ProblemDetail` for errors,
Jackson to write objects. Here the controller is the usual one: method and address of each action are in the
site file, with `api="true"`; the JSON body fills a `TPspRequestData` argument, and the object becomes JSON
through an explicit call (`PspJsonOf`), not because the action returns it.

## The steps

1. **Answer JSON from a controller.** `Json(Text)` gives an `application/json` response; the text is composed
   by a `TPspJsonObject` (unit `pspjson`). From
   `examples/bottega/src/main/pascal/controllers/carrelloapicontroller.pas`:

   ```pascal
     Risposta := TPspJsonObject.Create();
     { … }
     Risposta.AddInteger('pezzi', CarrelloPezzi(TestoCarrello()));
     Risposta.AddText('avviso', Avviso);
     Json(Risposta.Text());
   ```

   This address (`/api/carrello`) is for the JavaScript of the site itself: the session applies as for a
   page, and the form token is checked by the controller, to answer in JSON even when it is missing.

2. **Declare the addresses of the API, one action per method.** From `examples/bottega/context.xml`:

   ```xml
   <action method="GET" path="/api/prodotti" class="TApiProdottiController" action="Elenco" api="true"/>
   <action method="POST" path="/api/prodotti" class="TApiProdottiController" action="Crea" api="true"/>
   <action method="GET" path="/api/prodotti/{id}" class="TApiProdottiController" action="Scheda" api="true"/>
   <action method="PUT" path="/api/prodotti/{id}" class="TApiProdottiController" action="Cambia" api="true"/>
   <action method="DELETE" path="/api/prodotti/{id}" class="TApiProdottiController" action="Togli" api="true"/>
   ```

   The methods allowed are `GET` (also for `HEAD`), `POST`, `PUT`, `PATCH`, `DELETE`. `api="true"` changes
   three things: the form token is not needed; a form body (`application/x-www-form-urlencoded`,
   `multipart/form-data`, `text/plain`) is refused with 415; errors are always JSON.

3. **Say what comes in.** The `{id}` piece of the address and the fields of the JSON body arrive in the
   arguments of the action; an argument of a class that derives from `TPspRequestData` is filled by the
   engine, property by property. From
   `examples/bottega/src/main/pascal/controllers/apiprodotticontroller.pas`:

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

   The class has only what the caller may decide. A value that does not have the right shape (a text where
   a number goes) gets 400 before the action; a field that is missing or `null` stays as it was.

4. **Write an object as JSON.** `PspJsonOf(Object)` writes the `published` properties of a `TPspBean`
   class. From the same file:

   ```pascal
     Trovato := Prodotti.PerAmministrazione(Id);
     { un prodotto fuori vendita lo vede solo chi porta un token }
     if (Trovato = nil) or (not Trovato.InVendita and not Riconosciuto()) then
       Manca(Id)
     else
       Json(PspJsonOf(Trovato));
   ```

   For a paged list, `AddBean` on a `TPspJsonArray` and `PspJsonPage`, which always gives the same shape
   (`{"items":[…],"page":2,"pageSize":20,"total":95,"pages":5}`). From the `Elenco` action:

   ```pascal
     Lista := TPspJsonArray.Create();
     for Indice := 0 to Trovati.Conta - 1 do
       Lista.AddBean(Trovati.Voce(Indice));
     Json(PspJsonPage(Lista, Numero, PER_PAGINA, Prodotti.Quanti(Tutti)));
   ```

5. **Answer with the right status.** `Created(Address)` is 201 with `Location`, `NoContent` 204, `Conflict`
   409, `Unprocessable` 422, `Fail(Status, 'reason')` any other error. From the action `Crea` and the
   methods `Manca` and `Validi` of the same file:

   ```pascal
     Registra('prodotto.creato', Dati.Nome, 'numero ' + IntToStr(Id));
     Created('/api/prodotti/' + IntToStr(Id));
     Json(PspJsonOf(Prodotti.PerAmministrazione(Id)));
     { … }
     Fail(404, 'Nessun prodotto col numero ' + IntToStr(Id) + '.');
     { … }
       Unprocessable('Il prezzo è in centesimi, maggiore di zero.');
   ```

   The error goes out as a "problem" (`application/problem+json`), for example
   `{"status":404,"title":"Not Found","detail":"Nessun prodotto col numero 99999."}` (the body expected by
   the `RestApi` test in `examples/bottega/src/test/pascal/bottega.livetests.pas`). The same holds for what
   the engine answers: wrong argument (400), method not allowed (405), address that is not there (404).

6. **Say who may call it.** An `api="true"` address is no longer protected by the form token: without a rule
   or an interceptor it is open to anyone. From `examples/bottega/context.xml`:

   ```xml
   <protect path="/api/prodotti" methods="POST, PUT, DELETE" role="amministratore, catalogo" scope="scrittura"/>
   <cors path="/api/prodotti" origin="*" methods="GET" headers="Content-Type"/>
   ```

   Here reading is free and writing needs a personal token (`Authorization: Bearer psp_…`) with the
   `scrittura` scope, of a user with one of those roles: 401 without a token, 403 if the scope or the role
   is missing. The engine applies it before the controller. `<cors>` only matters to callers from a browser
   on another site.

## Trying it

    ./build.sh compile -m bottega
    examples/bottega/avvia.sh 8091 --dev

Reading is free: `http://127.0.0.1:8091/api/prodotti/1` answers the JSON of product 1
(`{"Categoria":…,"CategoriaId":…,…,"Id":1,…`). Writing needs a token, which a user of the reserved area
creates from `/admin/profilo` (the area wants `BOTTEGA_ADMIN` and `BOTTEGA_ADMIN_PASSWORD` at the first
start, as `examples/bottega/avvia.sh` says). The call is the one in `doc/oggetti/programma.md`:

    curl -H 'Authorization: Bearer psp_…' -H 'Content-Type: application/json' \
         -d '{"nome":"Lampada","prezzo":1990,"categoriaId":1}' http://127.0.0.1:8091/api/prodotti

The expected answer is 201 with `Location: /api/prodotti/N`. The whole round (tokens, 401, 403, 415, 422,
201, `PUT`, `DELETE`, audit log) is done by the test of the bottega:

    ./build.sh livetest -m bottega          # expected last line: ALL OK (293 checks)

## Typical errors

- An `api="true"` address with neither `<protect>` nor an interceptor is open to anyone.
- A wrong type in the JSON (`"prezzo":"caro"`): 400, with the field in the reason («Prezzo» non è un numero
  intero). Data of the right shape that is not acceptable belongs to the controller: `Unprocessable`, 422.
- A method with no action on an address that has some (`PATCH /api/prodotti/1`): 405 with `Allow`.
- The argument that receives the body derives from `TPspRequestData`: passing the model that is saved in
  the database (a `TPspBean` class with `Id`, `Ruolo`…) stops the build with a message that says why.

## To learn more

- [02-controller.md](02-controller.md): the controller and its actions, where this guide starts from.
- [../objects/program.md](../objects/program.md): "Several actions per controller" (JSON body,
  `api="true"`, nested objects and lists, the answers of an API, errors in JSON, CORS), action arguments.
- [../objects/controllers.md](../objects/controllers.md): `Json`, `Status`, `ContentType` and the others.
- [../objects/site-file.md](../objects/site-file.md): `<action>`, `<protect>`, `<cors>`.
- [../objects/authentication.md](../objects/authentication.md): personal tokens and their scopes.
