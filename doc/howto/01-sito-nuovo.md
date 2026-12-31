# Come cominciare un sito nuovo

[English](../en/howto/01-new-site.md) · **Italiano**

Alla fine c'è una cartella fuori dal repository con un sito che si compila e parte: una pagina, un controller
compilato che risponde a `/hello`, e le prove dal vivo che li interrogano.

## In Spring

È ciò che si ottiene da Spring Initializr col «Hello World» del quickstart: un progetto vuoto, un
`@RestController` con `@GetMapping("/hello")` e un `@RequestParam` per il nome. La differenza principale: qui
l'indirizzo del controller non sta in un'annotazione sopra il metodo ma in un file XML, `context.xml` (il file
del sito), e accanto al controller c'è anche una pagina `.psp`, che è l'altro modo di scrivere la stessa cosa.

## I passi

1. **Preparare gli strumenti.** Nel repository, almeno una volta, `./build.sh`: scarica Blaise, PasBuild e le
   librerie sotto `~/.cache/psp` e compila il generatore (`tools/pspbeans`), che lo script del passo dopo
   pretende.

2. **Creare la cartella.** Si lancia dalla radice del repository; un secondo argomento dà al programma un nome
   diverso da quello della cartella. Da `tools/new-site.sh`, l'esempio in testa:

   ```
   tools/new-site.sh ~/siti/agenda            # il programma si chiama agenda
   ```

   Lo script copia `examples/starter` col nome scelto, mette il motore fra le dipendenze di `project.xml` e
   lascia un `build.sh` e un `README.md` suoi (quelli di `tools/new-site/`). Il nome ha lettere minuscole e
   cifre e comincia con una lettera: è anche il nome di un'unità Pascal. La prima volta, e ogni volta che il
   repository è cambiato, lo script installa il motore e la libreria delle prove nel deposito locale di
   PasBuild (`~/.pasbuild/repository`): quattro minuti. `NEW_SITE_INSTALL=no` salta quel passo.

3. **Guardare che cosa c'è nella cartella.** Ciò che lo script lascia:

   | Dove | Che cosa |
   |---|---|
   | `src/main/pascal/agenda.pas` | il programma: avvia il server |
   | `src/main/pascal/controllers/hellocontroller.pas` | il controller di `/hello` |
   | `src/main/pascal/generated/agendabeans.pas` | l'unità che registra i controller, scritta dal generatore: non si modifica a mano |
   | `context.xml` | il file del sito: quale controller risponde a quale indirizzo |
   | `www/index.psp` | una pagina: HTML con blocchi di Pascal |
   | `src/test/pascal/` | le prove dal vivo |
   | `build.sh`, `run.sh`, `project.xml` | compilare, avviare, il modulo PasBuild |

4. **Scrivere una pagina.** Nel sito nuovo è `www/index.psp`. Le dichiarazioni stanno in `<%! … %>`, il codice
   in `<% … %>`, e `<%= … %>` scrive un valore. Ciò che arriva da fuori passa da `Server.HTMLEncode`. Un file
   di `www/` risponde al suo indirizzo senza altro: `/` è `www/index.psp`. Da
   `examples/starter/www/index.psp`:

   ```
   <%! var Name: string; %><%
     Name := Request.QueryString('name');
     if Name = '' then
       Name := 'World';
   %><!DOCTYPE html>
   …
     <h1>Hello <%= Server.HTMLEncode(Name) %>!</h1>
   ```

5. **Scrivere il controller e dichiararne l'indirizzo.** Nel sito nuovo è
   `src/main/pascal/controllers/hellocontroller.pas`. Da
   `examples/starter/src/main/pascal/controllers/hellocontroller.pas`:

   ```pascal
   type
     THelloController = class(TPspController)
     protected
       procedure Get; override;
     end;

   procedure THelloController.Get;
   var
     Name: string;
   begin
     Name := QueryString('name');
     if Name = '' then
       Name := 'World';
     { testo semplice: il browser non lo legge come HTML, quindi il nome si scrive com'è }
     ContentType('text/plain; charset=utf-8');
     Write('Hello ' + Name + '!');
   end;
   ```

   L'indirizzo lo dice `context.xml`. Da `examples/starter/context.xml`:

   ```xml
   <!-- Un file vero di www/ ha la precedenza: / è www/index.psp. -->
   <controller path="/hello" class="THelloController"/>
   ```

6. **Leggere il programma.** Nel sito nuovo è `src/main/pascal/agenda.pas`, lo stesso file col nome cambiato.
   `starterbeans` (nel sito nuovo `agendabeans`) è l'unità scritta dal generatore. Da
   `examples/starter/src/main/pascal/starter.pas`:

   ```pascal
   program starter;

   uses
     pspdmain, starterbeans;

   begin
     { senza il file del sito non c'è nessun indirizzo: meglio non partire }
     PspContextRequired := True;
     PspRunHttpServer('starter');
   end.
   ```

7. **Compilare e avviare.** `build.sh` rifà l'unità generata e poi chiama PasBuild. `--dev` ricarica le pagine
   modificate, non il programma: dopo aver cambiato un controller si ricompila e si riavvia. Nella cartella
   del sito, coi comandi di `tools/new-site/README.md`:

   ```
   cd ~/siti/agenda
   ./build.sh                 # compila: target/agenda
   ./run.sh 8080 --dev        # http://127.0.0.1:8080/  e  /hello?name=Amy
   ```

8. **Lanciare le prove dal vivo.** Nel sito nuovo `src/test/pascal/agenda.livetests.pas` avvia il programma
   compilato e gli chiede ciò che chiederebbe un visitatore. Nel sito nuovo si lanciano con
   `./build.sh livetest` (fra le ultime righe: `ALL OK (5 checks)`). Da `examples/starter/src/test/pascal/starter.livetests.pas`:

   ```pascal
   Self.Check('il controller: saluta il mondo, in testo semplice');
   Browser.Get('/hello').ExpectStatus(200).ExpectHeader('Content-Type', 'text/plain; charset=utf-8')
     .ExpectBody('Hello World!');
   ```

## Provarlo

Nel sito nuovo: `./run.sh 8080 --dev`, poi `http://127.0.0.1:8080/` mostra «Hello World!» in una pagina e
`http://127.0.0.1:8080/hello?name=Amy` risponde `Hello Amy!` in testo semplice.

Lo stesso sito senza uscire dal repository:

    ./build.sh compile -m starter
    examples/starter/run.sh 8080 --dev
    ./build.sh livetest -m starter         # ultima riga attesa: ALL OK (5 checks)

## Errori tipici

- `nome non valido: «…» (lettere minuscole e cifre, comincia con una lettera)`: il nome del sito è anche il
  nome di un'unità Pascal. `starter`, `psp` e `testclient` danno `nome già usato`.
- `… esiste e non è vuota: non la tocco`: lo script scrive solo in una cartella nuova o vuota.
- `manca il generatore: prima ./build.sh nel repository`: il passo 1 non è stato fatto.
- Il controller cambiato non si vede: `--dev` ricarica le pagine, non il programma. `./build.sh` e riavvio.
- Un nome di classe sbagliato in `context.xml` ferma l'avvio dicendo quale; e senza `--context` il programma
  non parte, perché mette `PspContextRequired := True`.

## Per saperne di più

- [../../examples/starter/README.md](../../examples/starter/README.md): lo starter e `new-site.sh`.
- [../../examples/scheletro/README.md](../../examples/scheletro/README.md): il passo dopo, con viste, oggetti,
  DAO, moduli e migrazioni.
- [../MANUALE.md](../MANUALE.md): come si scrivono le pagine.
- [../oggetti/controller.md](../oggetti/controller.md): i controller.
- [../oggetti/file-del-sito.md](../oggetti/file-del-sito.md): il file del sito.
- [../tecnico/prove.md](../tecnico/prove.md) e [../../testclient/README.md](../../testclient/README.md): le
  prove dal vivo.
- [02-controller.md](02-controller.md): come scrivere un controller.
- [13-prove-dal-vivo.md](13-prove-dal-vivo.md): come scrivere le prove dal vivo di un sito.
