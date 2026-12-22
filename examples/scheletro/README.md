# Scheletro

Il punto di partenza per un sito nuovo con Pascal Server Pages: controller compilati e pagine come viste,
in un solo programma. È un quaderno di appunti: un elenco, un modulo con validazione, una pagina per appunto.
È un modulo PasBuild, compilato con Blaise.

    ../../build.sh compile        # dalla radice del repository: strumenti, generatore, motore e siti
    ./avvia.sh 8080 --dev         # http://127.0.0.1:8080/  (--dev ricarica le viste modificate)
    ./prova.sh                    # i controlli; ultima riga attesa: TUTTO OK

Il programma è `target/scheletro`.

## Un progetto proprio, fuori da questo repository

1. Nel repository: `./build.sh install -m psp` mette il motore nel deposito locale di PasBuild
   (`~/.pasbuild/repository`), accanto alle librerie `basedb`, `migrationsdb` e `authdb`.
2. Copiare questa cartella dove si vuole.
3. In `project.xml`: aggiungere `<version>`, `<author>` e `<license>` (qui vengono dall'aggregatore), togliere
   `<moduleDependencies>` e dichiarare il motore fra le dipendenze:

       <dependency>
         <name>psp</name>
         <version>0.1.0</version>
       </dependency>

4. `pasbuild compile --compiler /percorso/di/blaise`, con `LIBRARY_PATH=/usr/lib64` (o la cartella dove stanno
   `libsqlite3`, `libgd` e `libturbojpeg`: Blaise di suo cerca solo in `/lib` e `/usr/lib`).

Quando cambia un oggetto in `src/main/pascal/models/`, il file `generated/scheletrobeans.pas` si rifà col
generatore del repository (`tools/pspbeans/target/pspbeans --unit=scheletrobeans
--output=src/main/pascal/generated/scheletrobeans.pas src/main/pascal/models/*.pas src/main/pascal/dao/*.pas
src/main/pascal/controllers/*.pas`); dentro il repository lo fa
`build.sh` a ogni build.

## Che cosa sta dove

| Dove | Che cosa |
|---|---|
| `project.xml` | il modulo PasBuild: programma, dipendenze |
| `context.xml` | il file del sito: quale oggetto ha quale nome nelle viste, quali DAO esistono e chi li riceve, quale controller risponde a quale indirizzo (`--context`; `doc/OGGETTI.md`, «Il file del sito») |
| `src/main/pascal/scheletro.pas` | il programma: avvia il server |
| `src/main/pascal/models/` | gli oggetti che le viste mostrano (`TNota`, `TPagina`) |
| `src/main/pascal/dao/` | le istruzioni SQL, e solo lì (`TNotaDao`) |
| `src/main/pascal/controllers/` | un controller per indirizzo: `/` e `/nota/{id}` |
| `src/main/pascal/generated/` | l'unità che registra gli oggetti, scritta dal generatore: non si modifica a mano |
| `views/` | le pagine; `before.psp` vale per tutte, `parti/` sono i pezzi inclusi |
| `www/` | ciò che il browser può chiedere (`stile.css`) |
| `migrazioni/` | lo schema della base: file SQL numerati (`001_note.sql`), applicati all'avvio una volta sola e in ordine; un cambio è un file nuovo in coda (`doc/TECNICO.md`, «Migrazioni»). `context.xml` dice dove sono |

Per aggiungere una pagina: un model in `models/` se serve un oggetto nuovo, i suoi metodi nel DAO, un
controller in `controllers/`, la vista in `views/`, e le sue righe in `context.xml` (l'indirizzo, e i DAO che riceve). Poi build e riavvio:
`--dev` ricarica le viste, non il programma.

Da ricordare:

- un modulo inviato con POST porta il campo `token` (`CampoToken` nelle viste), altrimenti 403;
- nell'SQL i valori sono sempre parametri (`:nome`);
- in una vista un nome uguale a quello di un oggetto del sito dà «Duplicate identifier»;
- ciò che si scrive in pagina passa da `Html(…)`.

Riferimenti: `doc/OGGETTI.md` (oggetti e controller), `doc/MANUALE.md` (pagine), `doc/BLAISE.md` (il dialetto),
`examples/bottega/` (un sito completo fatto così: carrello, area riservata, foto, posta).
