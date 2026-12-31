# Come scrivere un controller

[English](../en/howto/02-controller.md) · **Italiano**

Alla fine c'è una classe compilata nel programma che risponde a un indirizzo: legge la richiesta, riempie un
oggetto e sceglie la vista che lo mostra; oppure una classe con più azioni, una per indirizzo e metodo.

## In Spring

È un `@Controller` coi metodi `@GetMapping` e `@PostMapping`, `@PathVariable` e `@RequestParam` per gli
argomenti, il `Model` e il nome della vista come risultato. Le differenze principali: l'indirizzo non sta in
un'annotazione ma nel file del sito (`<controller>`, `<action>` in `context.xml`); un controller nasce e muore
con la richiesta, quindi non tiene stato; gli argomenti di un'azione si legano per nome, senza annotazioni.

## I passi

1. **Scrivere una classe con `Get`.** La classe deriva da `TPspController` (unità `pspbean`) e riscrive `Get`,
   `Post` o tutti e due: quella non riscritta risponde 405. `QueryString`, `Form` e `Cookie` leggono la
   richiesta. Senza una vista il corpo della risposta è ciò che scrive `Write`. Da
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

2. **Dichiarare l'indirizzo nel file del sito.** La classe si indica per nome: il collegamento lo scrive il
   generatore, che `build.sh` chiama prima di compilare sulle unità dei controller. `{id}` è un pezzo
   dell'indirizzo, e si legge come un parametro qualunque. Da `examples/scheletro/context.xml`:

   ```xml
   <!-- Gli indirizzi: fra i modelli vince il primo; un file vero di www/ ha comunque la precedenza. -->
   <controller path="/" class="THomeController"/>
   <controller path="/nota/{id}" class="TNotaController"/>
   ```

3. **Leggere il parametro, riempire l'oggetto, scegliere la vista.** Da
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

   `Bean('Nota')` dà l'oggetto che il file del sito dichiara con quel nome
   (`<object name="Nota" class="TNota"/>`): è lo stesso che la vista chiamerà `Nota`. `Note` è il DAO,
   ricevuto dal file del sito ([04-oggetti-e-iniezione.md](04-oggetti-e-iniezione.md)). `IdChiesto` legge
   `QueryString('id')` e lo converte. `Mostra` è della classe base del sito. Da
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

   `View('nota')` sceglie `nota.psp` nella cartella delle viste (`--views`). `NonTrovata`, nello stesso file,
   chiama `NotFound()`, che mette lo stato 404, e mostra la vista `404`.

4. **Rispondere a un modulo inviato con `Post`.** `Post` è chiamata solo se il modulo porta il campo `token`
   giusto, altrimenti la risposta è 403. Dopo un POST riuscito si reindirizza; `Flash` lascia un valore per la
   richiesta successiva, che `FlashValue` legge e consuma. Sempre da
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

5. **Mettere più azioni in una classe.** Da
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

   Le sue righe, da `examples/bottega/context.xml`:

   ```xml
   <action method="GET" path="/admin/categorie" class="TAdminCategorieController" action="Elenco"/>
   <action method="POST" path="/admin/categorie" class="TAdminCategorieController" action="CreaOSposta"/>
   <action method="GET" path="/admin/categorie/{id}" class="TAdminCategorieController" action="Scheda"/>
   <action method="POST" path="/admin/categorie/{id}" class="TAdminCategorieController" action="SalvaOTogli"/>
   ```

   Un'azione è una procedura `published`. I suoi argomenti li riempie il motore dalla richiesta, per nome:
   prima dall'indirizzo (`Id` da `{id}`), altrimenti dal modulo (`Azione` dal campo `azione`), altrimenti da
   ciò che segue il `?`. Maiuscole e minuscole nel nome non contano. Un argomento che manca vale `0`, `False`
   o `''`; uno che c'è ma non ha la forma del tipo ferma l'azione con `BadRequest` (400). Un metodo diverso da
   GET e HEAD vuole il token dei moduli, come `Post`.

## Provarlo

    ./build.sh compile -m scheletro
    examples/scheletro/avvia.sh 8080 --dev

`http://127.0.0.1:8080/` mostra l'elenco degli appunti e il modulo per scriverne uno; salvato uno, il
server rimanda alla sua pagina (`/nota/1` su una base nuova). Un numero che non c'è (`/nota/999`) dà la pagina
«Pagina non trovata» con stato 404.

    ./build.sh livetest -m scheletro       # ultima riga attesa: ALL OK (10 checks)

Per le azioni: `./build.sh compile -m bottega` e `./build.sh livetest -m bottega` (`ALL OK (279 checks)`).

## Errori tipici

- Un nome di classe sbagliato nel file del sito ferma l'avvio:
  `sito.xml: <controller path="/" class="THomController">: la classe THomController non è fra quelle descritte
  dal generatore …`. Vale anche per una classe la cui unità non è fra quelle date al generatore.
- Una funzione nella sezione `published` di un controller ferma la build: `nella sezione published di un
  controller stanno le azioni, che sono procedure, e le proprietà che il file del sito riempie`.
- Un modulo inviato senza il campo `token`: 403, e `Post` non è chiamata.
- Fra i modelli vince il primo registrato che corrisponde: nella bottega `/admin/prodotti/nuovo` sta prima di
  `/admin/prodotti/{id}`. Se quel modello non ha un'azione per il metodo della richiesta la risposta è 405 con
  l'intestazione `Allow`: un modello registrato dopo non la scavalca.
- `QueryString` e `Form` distinguono maiuscole e minuscole nel nome del campo; solo gli argomenti delle azioni
  no.

## Per saperne di più

- [../oggetti/controller.md](../oggetti/controller.md): tutti i metodi di un controller e le regole.
- [../oggetti/programma.md](../oggetti/programma.md): il dispatcher, le azioni, gli argomenti legati, il corpo
  JSON, la classe degli errori del sito.
- [../oggetti/file-del-sito.md](../oggetti/file-del-sito.md): `<controller>`, `<action>` e gli altri elementi.
- [05-vista.md](05-vista.md): la vista che il controller sceglie; [12-api-rest.md](12-api-rest.md): le API REST.
