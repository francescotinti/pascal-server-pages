# Pascal Server Pages

[English](README.md) · **Italiano**

Pagine web dinamiche scritte come HTML con blocchi di Pascal incorporati (`<% … %>`), eseguite sul server.
L'analogo, in Pascal, delle vecchie ASP. Il progetto è scritto per il compilatore
[Blaise](https://github.com/graemeg/blaise) e si compila e si prova con
[PasBuild](https://github.com/graemeg/PasBuild).

```
<%! var I: Integer; %>
<ul>
<% for I := 1 to 3 do begin %>
  <li>Riga <%= I %> — <%= Server.HTMLEncode(Request.QueryString('nome')) %></li>
<% end; %>
</ul>
```

## Che cosa c'è

- **Pagine `.psp`** con gli oggetti delle ASP: `Request`, `Response`, `Server`, `Session`, `Application`;
  inclusione di file, codice all'avvio del sito (`global.psp`) e comune a ogni pagina (`before.psp`); classi
  dichiarate nelle pagine (`type T = class`, con ereditarietà e proprietà); date e ore coi tipi di Blaise
  (`TDate`, `TTime`, `TDateTime`, `TDuration`, `TInstant`).
- **Dati**: SQLite, PostgreSQL, MySQL/MariaDB con l'oggetto `DB`, sopra la libreria
  [`basedb`](https://github.com/francescotinti/basedb); valori solo come parametri, transazioni, più
  istruzioni aperte insieme.
- **Indirizzi puliti**: `Server.Route('/prodotto/{id}', '/prodotto.psp')`, indirizzi fatti col nome
  (`UrlSlug`), reindirizzamenti permanenti.
- **Moduli sicuri** (token contro le richieste contraffatte), caricamento di file con riduzione delle
  immagini, posta in uscita.
- **Oggetti e controller Pascal compilati** nel programma del sito: le pagine possono fare tutto da sole
  («Model 1») oppure limitarsi a mostrare ciò che un controller ha preparato («Model 2», come servlet e JSP),
  con un dispatcher e più azioni per controller.
- **Un server HTTP**, `pspd`, da mettere dietro nginx.
- **Limiti per pagina** (istruzioni eseguite, chiamate annidate, dimensione dell'output); lo script non vede
  file, processi o rete se non attraverso le funzioni che il programma gli dà.

Stato: funzionante, con 323 test automatici, le prove dal vivo dei siti d'esempio e oltre 500 risposte
registrate confrontate a ogni modifica. Provato su Linux x86-64. **Nessun uso in produzione finora.**

## Com'è fatto

Un progetto PasBuild a moduli (`project.xml` nella radice è l'aggregatore):

| Modulo | Che cosa |
|---|---|
| [`motore/`](motore) | la libreria: traduzione delle pagine, interprete, HTTP, dati, oggetti del sito; coi test |
| [`pspd/`](pspd) | il server delle pagine |
| [`tools/pspbeans/`](tools/pspbeans) | il generatore che registra gli oggetti di un sito |
| [`examples/negozio`](examples/negozio) | un server con oggetti propri |
| [`examples/starter`](examples/starter) | un sito vuoto: una pagina e un controller; `tools/new-site.sh CARTELLA` ne fa uno proprio |
| [`examples/scheletro`](examples/scheletro) | un sito piccolo con controller, viste, un DAO e un modulo |
| [`examples/bottega`](examples/bottega) | un sito completo: negozio e area riservata |

[`examples/emporio`](examples/emporio) è lo stesso negozio fatto di sole pagine: lo esegue `pspd` così com'è.

| | `examples/emporio` | `examples/bottega` |
|---|---|---|
| Modello | «Model 1»: solo pagine | «Model 2»: controller, oggetti e viste |
| Chi legge la richiesta e la base | ogni pagina | i controller e i DAO, che riempiono i model (`src/main/pascal/`) |
| Che cosa fanno le pagine | tutto | mostrano gli oggetti ricevuti (`views/`) |
| Programma | `pspd` | un programma proprio (`target/bottega`) |

## Compilare e provare

Servono `git`, `curl`, un compilatore C per collegare, e i file di sviluppo di SQLite, libgd e TurboJPEG
(`sqlite-devel gd-devel turbojpeg-devel`, oppure `libsqlite3-dev libgd-dev libturbojpeg0-dev`). Per PostgreSQL
e MySQL/MariaDB bastano, solo dove si usano, le librerie client (`libpq5`, `libmariadb3`).
`toolchain.sh` scarica sotto `~/.cache/psp` Blaise, PasBuild, `basedb`, `migrationsdb`, `pasbernate`, `authdb`, `logkit`, `validator` e `mailkit` alle versioni di `toolchain.version`.

    ./build.sh                 # strumenti, generatore, tutti i moduli e i test: attesi «OK (323 tests)»
    ./build.sh compile -m pspd # un modulo solo, con le sue dipendenze
    pspd/target/pspd --root=www --port=8080 --dev
    examples/emporio/avvia.sh 8090 --dev      # http://127.0.0.1:8090/
    examples/bottega/avvia.sh 8091 --dev      # http://127.0.0.1:8091/
    ./build.sh livetest        # il server dal vivo e le prove dei siti: ogni parte finisce con «TUTTO OK»
    ./build.sh snapshot        # le risposte di sempre (tests/attese): ultima riga «TUTTO OK»

I programmi stanno nella `target/` di ogni modulo. Per metterlo dietro nginx come servizio:
[`deploy/`](deploy/) (`psp.ini`, `psp.service`, `nginx.conf`). Davanti al server va sempre un proxy con i
suoi tempi massimi: `pspd` chiude le connessioni che tacciono solo se avviato con `--read-timeout`.

## La versione per Free Pascal

Il progetto è nato su Free Pascal, con l'interprete Pascal Script. Quella versione sta sul ramo
[`fpc`](https://github.com/francescotinti/pascal-server-pages/tree/fpc), con la sua documentazione, e riceve
solo correzioni. Le risposte registrate in `tests/attese` vengono da lì: la versione attuale risponde
allo stesso modo sulle stesse pagine.

## Documentazione

- [`doc/howto/`](doc/howto/README.md) — le guide «come si fa», una per compito (controller, intercettore, oggetti, viste, entità e DAO, sessione, query, transazioni, validazione, migrazioni, REST, prove dal vivo), ognuna col corrispondente in Spring o Hibernate
- [`doc/MANUALE.md`](doc/MANUALE.md) — come si scrive una pagina `.psp`
- [`doc/OGGETTI.md`](doc/OGGETTI.md) — oggetti, controller e dispatcher del sito (per argomento in `doc/oggetti/`)
- [`doc/TECNICO.md`](doc/TECNICO.md) — riferimento tecnico: stato, opzioni, limiti noti, sicurezza (per argomento in `doc/tecnico/`)
- [`doc/BLAISE.md`](doc/BLAISE.md) — come si scrive per Blaise
- [`doc/ESTRAZIONE_DB.md`](doc/ESTRAZIONE_DB.md) — la libreria dei dati `basedb`
- [`doc/ROADMAP.md`](doc/ROADMAP.md) — piano del progetto
- [`doc/FONTI.md`](doc/FONTI.md) — fonti: collegamenti, a che cosa servono, quanto sono utili
- [`doc/HISTORY.md`](doc/HISTORY.md) — cronologia, misure e motivi delle scelte
- [`doc/NEXT_SESSION.md`](doc/NEXT_SESSION.md) — prossime attività
- [`doc/DA_DECIDERE.md`](doc/DA_DECIDERE.md) — scelte aperte e cose non provate

## Licenza

[MIT](LICENSE) — © 2026 Francesco Tinti e Active Mind Srl. Si può usare, modificare e ridistribuire, anche in
programmi chiusi o commerciali, conservando la nota di copyright.

La licenza copre questo repository. Ciò su cui poggia ha le sue: Blaise, PasBuild, SQLite, libgd, TurboJPEG e
le librerie client delle basi di dati.
