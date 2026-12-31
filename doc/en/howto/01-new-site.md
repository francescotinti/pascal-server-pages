# How to start a new site

**English** · [Italiano](../../howto/01-sito-nuovo.md)

At the end there is a folder outside the repository with a site that compiles and starts: one page, one
compiled controller answering `/hello`, and the live tests that query them.

## In Spring

It is what comes out of Spring Initializr with the quickstart's "Hello World": an empty project, a
`@RestController` with `@GetMapping("/hello")` and a `@RequestParam` for the name. The main difference: here
the address of the controller is not in an annotation above the method but in an XML file, `context.xml` (the
site file), and next to the controller there is also a `.psp` page, the other way of writing the same thing.

## The steps

1. **Prepare the tools.** In the repository, at least once, `./build.sh`: it downloads Blaise, PasBuild and
   the libraries under `~/.cache/psp` and compiles the generator (`tools/pspbeans`), which the script of the
   next step requires.

2. **Create the folder.** It is run from the root of the repository; a second argument gives the program a
   name different from the folder's. From `tools/new-site.sh`, the example at the top:

   ```
   tools/new-site.sh ~/siti/agenda            # the program is called agenda
   ```

   The script copies `examples/starter` under the chosen name, puts the engine among the dependencies of
   `project.xml` and leaves a `build.sh` and a `README.md` of its own (those of `tools/new-site/`). The name
   has lowercase letters and digits and starts with a letter: it is also the name of a Pascal unit. The first
   time, and every time the repository has changed, the script installs the engine and the test library in
   PasBuild's local repository (`~/.pasbuild/repository`): four minutes. `NEW_SITE_INSTALL=no` skips that
   step.

3. **Look at what is in the folder.** What the script leaves:

   | Where | What |
   |---|---|
   | `src/main/pascal/agenda.pas` | the program: it starts the server |
   | `src/main/pascal/controllers/hellocontroller.pas` | the controller of `/hello` |
   | `src/main/pascal/generated/agendabeans.pas` | the unit that registers the controllers, written by the generator: not edited by hand |
   | `context.xml` | the site file: which controller answers which address |
   | `www/index.psp` | a page: HTML with blocks of Pascal |
   | `src/test/pascal/` | the live tests |
   | `build.sh`, `run.sh`, `project.xml` | compile, start, the PasBuild module |

4. **Write a page.** In the new site it is `www/index.psp`. Declarations go in `<%! … %>`, code in `<% … %>`,
   and `<%= … %>` writes a value. What comes from outside goes through `Server.HTMLEncode`. A file of `www/`
   answers at its own address with nothing else to do: `/` is `www/index.psp`. From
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

5. **Write the controller and declare its address.** In the new site it is
   `src/main/pascal/controllers/hellocontroller.pas`. From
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

   The address is stated by `context.xml`. From `examples/starter/context.xml`:

   ```xml
   <!-- Un file vero di www/ ha la precedenza: / è www/index.psp. -->
   <controller path="/hello" class="THelloController"/>
   ```

6. **Read the program.** In the new site it is `src/main/pascal/agenda.pas`, the same file with the name
   changed. `starterbeans` (in the new site `agendabeans`) is the unit written by the generator. From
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

7. **Compile and start.** `build.sh` rewrites the generated unit and then calls PasBuild. `--dev` reloads
   changed pages, not the program: after changing a controller, a recompile and a restart are needed. In the
   folder of the site, with the commands of `tools/new-site/README.md`:

   ```
   cd ~/siti/agenda
   ./build.sh                 # compiles: target/agenda
   ./run.sh 8080 --dev        # http://127.0.0.1:8080/  and  /hello?name=Amy
   ```

8. **Run the live tests.** In the new site `src/test/pascal/agenda.livetests.pas` starts the compiled program
   and asks it what a visitor would ask. In the new site they are run with `./build.sh livetest`
   (among the last lines: `ALL OK (5 checks)`). From
   `examples/starter/src/test/pascal/starter.livetests.pas`:

   ```pascal
   Self.Check('il controller: saluta il mondo, in testo semplice');
   Browser.Get('/hello').ExpectStatus(200).ExpectHeader('Content-Type', 'text/plain; charset=utf-8')
     .ExpectBody('Hello World!');
   ```

## Trying it

In the new site: `./run.sh 8080 --dev`, then `http://127.0.0.1:8080/` shows "Hello World!" in a page and
`http://127.0.0.1:8080/hello?name=Amy` answers `Hello Amy!` in plain text.

The same site without leaving the repository:

    ./build.sh compile -m starter
    examples/starter/run.sh 8080 --dev
    ./build.sh livetest -m starter         # expected last line: ALL OK (5 checks)

## Typical errors

- `nome non valido: «…» (lettere minuscole e cifre, comincia con una lettera)`: the name of the site is also
  the name of a Pascal unit. `starter`, `psp` and `testclient` give `nome già usato`.
- `… esiste e non è vuota: non la tocco`: the script only writes into a new or empty folder.
- `manca il generatore: prima ./build.sh nel repository`: step 1 has not been done.
- The changed controller does not show: `--dev` reloads pages, not the program. `./build.sh` and restart.
- A wrong class name in `context.xml` stops the start-up saying which one; and without `--context` the
  program does not start, because it sets `PspContextRequired := True`.

## To learn more

- [../../../examples/starter/README.md](../../../examples/starter/README.md): the starter and `new-site.sh`
  (in Italian).
- [../../../examples/scheletro/README.md](../../../examples/scheletro/README.md): the next step, with views,
  objects, DAOs, forms and migrations (in Italian).
- [../MANUAL.md](../MANUAL.md): how pages are written.
- [../objects/controllers.md](../objects/controllers.md): controllers.
- [../objects/site-file.md](../objects/site-file.md): the site file.
- [../technical/testing.md](../technical/testing.md) and
  [../../../testclient/README.md](../../../testclient/README.md): the live tests.
- [02-controller.md](02-controller.md): how to write a controller.
- [13-live-tests.md](13-live-tests.md): how to write the live tests of a site.
