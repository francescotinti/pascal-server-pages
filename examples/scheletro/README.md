# Scheletro

Il punto di partenza per un sito nuovo con Pascal Server Pages: controller compilati e pagine come viste,
in un solo programma. È un quaderno di appunti: un elenco, un modulo con validazione, una pagina per appunto.

    ../../build.sh --fetch        # una volta: scarica Pascal Script e compila il motore
    ./build.sh                    # compila il sito
    ./avvia.sh 8080 --dev         # http://127.0.0.1:8080/  (--dev ricarica le viste modificate)
    ./prova.sh                    # i controlli; ultima riga attesa: TUTTO OK

Per cominciare un progetto proprio: copiare questa cartella dove si vuole e compilare con
`PSP_SRC=/percorso/di/pascalscript/src ./build.sh`.

| Dove | Che cosa |
|---|---|
| `src/scheletro.pas` | il programma: registra oggetti e controller, avvia il server |
| `src/SiteConfig.pas` | quale oggetto ha quale nome nelle viste, quale controller risponde a quale indirizzo |
| `src/models/` | gli oggetti che le viste mostrano (`TNota`, `TPagina`) |
| `src/dao/` | le istruzioni SQL, e solo lì (`TNotaDao`) |
| `src/controllers/` | un controller per indirizzo: `/` e `/nota/{id}` |
| `src/views/` | le pagine; `before.psp` vale per tutte, `parti/` sono i pezzi inclusi |
| `www/` | ciò che il browser può chiedere (`stile.css`) e `global.psp`, eseguita all'avvio (crea la tabella) |

Per aggiungere una pagina: un model in `src/models/` se serve un oggetto nuovo, i suoi metodi nel DAO, un
controller in `src/controllers/`, la vista in `src/views/`, e due righe in `SiteConfig.pas`. Poi `./build.sh` e
riavvio: `--dev` ricarica le viste, non il programma.

Da ricordare:

- un modulo inviato con POST porta il campo `token` (`CampoToken` nelle viste), altrimenti 403;
- nell'SQL i valori sono sempre parametri (`:nome`);
- in una vista un nome uguale a quello di un oggetto del sito dà «Duplicate identifier»;
- ciò che si scrive in pagina passa da `Html(…)`.

Riferimenti: `doc/OGGETTI.md` (oggetti e controller), `doc/MANUALE.md` (pagine), `examples/bottega/` (un sito
completo fatto così: carrello, area riservata, foto, posta).
