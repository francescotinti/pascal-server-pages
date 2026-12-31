# Come provare il sito dal vivo

[English](../en/howto/13-live-tests.md) · **Italiano**

Alla fine il sito ha un programma di prove che avvia il programma compilato su una porta libera, gli chiede
in HTTP ciò che chiederebbe un visitatore (con cookie e moduli) e dice atteso e ottenuto, verifica per verifica.

## In Spring

È un test d'integrazione con `TestRestTemplate` su una porta a caso (`@SpringBootTest` con
`webEnvironment = RANDOM_PORT`), più che `MockMvc`: niente è simulato, il programma provato è quello che andrà
in produzione. La differenza: non c'è un contesto caricato dentro il test; il sito è un altro processo, e
la prova lo vede solo da fuori (risposte HTTP, ciò che scrive, la sua base).

## I passi

1. **Dare al modulo del sito la libreria e il programma dei test.** `testclient` è un modulo del repository;
   il programma dei test si chiama sempre `TestRunner`. Da `examples/starter/project.xml`:

   ```xml
   <moduleDependencies>
     <module>../../motore</module>
     <module>../../testclient</module>
   </moduleDependencies>

   <test>
     <framework>blaise</framework>
     <testSource>testrunner.pas</testSource>
   </test>
   ```

2. **Scrivere il programma dei test.** Elenca le unità delle prove e finisce con `Halt(RunLiveTests())`. Da
   `examples/starter/src/test/pascal/testrunner.pas`:

   ```pascal
   program TestRunner;
   uses
     blaise.testing,
     testclient,
     starter.livetests;
   begin
     Halt(RunLiveTests());
   end.
   ```

3. **Scrivere la prova: avviare il sito, aprire le verifiche, chiudere con `Done`.** La classe deriva da
   `TLiveTestCase` (unità `testclient`), che è un `TTestCase` di `blaise.testing`. Da
   `examples/starter/src/test/pascal/starter.livetests.pas`:

   ```pascal
   procedure TStarterLiveTests.ThePageAndTheController;
   { … }
     SiteFolder := ExtractFileDir(ProgramFolder());
     Site := Self.NewSite(ProgramFolder() + '/starter');
     Site.Option('--root=' + SiteFolder + '/www');
     Site.Option('--context=' + SiteFolder + '/context.xml');
     Site.Option('--quiet');
     Self.StartSite(Site, '/');
     Browser := Self.NewBrowser(Site);
     Self.Check('la pagina: saluta il mondo');
     Browser.Get('/').ExpectStatus(200).ExpectText('<h1>Hello World!</h1>');
   { … }
     Self.Done();
   end;
   initialization
     SetWorkRoot(GetEnvironmentVariable('HOME') + '/.cache/psp/starter');
     RegisterTest(TStarterLiveTests);
   ```

   `NewSite` prende il programma compilato (`ProgramFolder()` è `target/`, dove sta anche `TestRunner`),
   `Option` aggiunge un'opzione della riga di comando, `StartSite` lo avvia su una porta libera e aspetta che
   risponda all'indirizzo dato. `Check('titolo')` apre una verifica: un'attesa mancata la fa fallire, ma le
   verifiche dopo girano lo stesso. Il sito viene fermato e le cartelle di lavoro tolte quando il metodo
   finisce, comunque finisca.

4. **Usare il browser di prova per cookie e moduli.** `TTestBrowser` tiene i cookie; `Post` invia un modulo
   (coppie `campo=valore`), `Press` un modulo senza campi; i rimandi non si seguono se non lo si chiede. La
   base è un file nuovo in una cartella di lavoro. Da
   `examples/scheletro/src/test/pascal/scheletro.livetests.pas`:

   ```pascal
     Site.Option('--db=scheletro=' + Self.NewFolder('base') + '/base.sqlite');
   { … }
     Page := Browser.Get('/').ExpectText('Ancora nessun appunto');
   { … }
     Self.Check('modulo senza token: 403');
     Browser.Post('/', ['titolo=Intruso']).ExpectStatus(403);
     Browser.Token := Page.FormToken();
   { … }
     Self.Check('appunto salvato: si va alla sua pagina');
     Browser.Post('/', ['titolo=Latte & <pane>', 'testo=Domani mattina']).ExpectRedirect(302, '/nota/1');
   { … }
     Self.Check('appunto tolto');
     Browser.Press('/nota/1').ExpectRedirect(302, '/');
   ```

   Le attese si scrivono in catena sulla risposta (`TTestResponse`): `ExpectStatus`, `ExpectText`,
   `ExpectNoText`, `ExpectCount`, `ExpectBody`, `ExpectHeader`, `ExpectNoHeader`, `ExpectRedirect`. Cercano
   testo: non c'è lettura dell'HTML né JavaScript.

5. **Per un'API: qualunque metodo, corpo e intestazione.** `Send` manda metodo, tipo e corpo; `WithHeader`
   vale per la sola richiesta successiva. Dalla funzione `Api` di
   `examples/bottega/src/test/pascal/bottega.livetests.pas`:

   ```pascal
     Client := Self.Stranger();
     if Token <> '' then
       Client.WithHeader('Authorization', 'Bearer ' + Token);
     if Json <> '' then
       Result := Client.Send(Method, Path, 'application/json', Json)
   ```

   Nello stesso file ci sono anche un comando che esce da solo (`--migrate-status`: `Command.Start()`,
   `WaitExit`, `Output`), un riavvio sulla stessa porta (`UsePort`) e le variabili d'ambiente
   (`Environment`).

6. **Scrivere il conto delle verifiche.** Il programma delle prove gira davvero solo con `LIVETEST=1`: senza,
   dice che le ha saltate ed esce con 0. Per questo lo lancia `tools/livetest.sh PROGRAMMA N`, che mette la
   variabile e pretende l'ultima riga `ALL OK (N checks)`. Da `pasbuild-plugins.properties`:

   ```
   livetest.scheletro = tools/livetest.sh examples/scheletro/target/TestRunner 10
   livetest.starter = tools/livetest.sh examples/starter/target/TestRunner 5
   ```

   `./build.sh livetest -m starter` fa quella riga. Una verifica nuova cambia il numero lì.

7. **Le risposte registrate, in breve.** Un altro modo di provare è confrontare ogni risposta, byte per
   byte, con un file registrato: lo fa `testclient.snapshot` (`TSnapshots`: `Matches`, `Replace` per ciò che
   cambia a ogni giro). Nel repository sono le prove di `pspd/src/test/pascal/server.snapshots.pas`, con le
   attese in `tests/attese`: `./build.sh snapshot` le confronta, `./build.sh snapshot -p record` le riscrive,
   e poi si legge `git diff tests/attese` riga per riga.

## Provarlo

    ./build.sh                              # compila anche target/TestRunner
    ./build.sh livetest -m starter          # ultima riga attesa: ALL OK (5 checks)
    tools/livetest.sh examples/starter/target/TestRunner 5

`./build.sh livetest` non compila: prova ciò che è in `target/`. Ogni verifica stampa `ok   titolo` oppure
`FAIL titolo` con ciò che era atteso e ciò che è arrivato; l'ultima riga è `ALL OK (5 checks)`. Le cartelle di
lavoro stanno dove dice `SetWorkRoot` e spariscono a fine prova; `LIVETEST_KEEP=1` le lascia.

## Errori tipici

- Lanciare `target/TestRunner` da solo e leggere l'esito 0 come «passa»: senza `LIVETEST=1` le prove sono
  saltate. Si lancia con `tools/livetest.sh PROGRAMMA N`.
- Una verifica aggiunta o tolta senza cambiare il numero: «ERRORE: attesa l'ultima riga «ALL OK (N
  checks)», trovata «…»».
- Un'unità di prove nuova senza `initialization RegisterTest(TClasse);` in fondo, o senza il suo nome in
  `testrunner.pas`: il conto non cambia e nessuno avvisa.
- Un vettore aperto vuoto (`Post('/x', [])`) non compila («Expression has no value type»): per un modulo
  senza campi c'è `Press`, per un file da solo `UploadFile`.
- Cercare un'intestazione nel testo di una risposta: `Content-Type` si trova anche dentro
  `X-Content-Type-Options`. Per le intestazioni c'è `ExpectHeader`.

## Per saperne di più

- [01-sito-nuovo.md](01-sito-nuovo.md): il sito nuovo, che nasce già con le sue prove dal vivo.
- [../../testclient/README.md](../../testclient/README.md): tutte le classi della libreria (in inglese), i
  limiti, le prove sotto carico (`testclient.load`).
- [../tecnico/prove.md](../tecnico/prove.md): chi usa la libreria nel repository, i server di prova delle basi.
- [../TECNICO.md](../TECNICO.md): i comandi `livetest` e `snapshot` e i loro conti.
