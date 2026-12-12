# Pascal Server Pages

Pagine web dinamiche scritte come HTML con blocchi di Pascal incorporati (`<% … %>`), eseguite sul server da
un programma Free Pascal tramite l'interprete Pascal Script. L'analogo, in Pascal, delle vecchie ASP.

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
  inclusione di file, codice all'avvio del sito (`global.psp`) e comune a ogni pagina (`before.psp`).
- **Dati**: SQLite, PostgreSQL, MySQL/MariaDB con l'oggetto `DB`; valori solo come parametri, transazioni,
  più istruzioni aperte insieme.
- **Indirizzi puliti**: `Server.Route('/prodotto/{id}', '/prodotto.psp')`, indirizzi fatti col nome
  (`UrlSlug`), reindirizzamenti permanenti.
- **Moduli sicuri** (token contro le richieste contraffatte), caricamento di file, posta in uscita.
- **Oggetti e controller Pascal compilati** nel programma del sito: le pagine possono fare tutto da sole
  («Model 1») oppure limitarsi a mostrare ciò che un controller ha preparato («Model 2», come servlet e JSP).
- **Due server**: HTTP (`pspd`, da mettere dietro nginx) e FastCGI (`pspfcgi`).
- **Limiti per pagina** di tempo e memoria; lo script non vede file, processi o rete se non attraverso le
  funzioni che il programma gli dà.

Stato: funzionante, con 105 test automatici su due versioni dell'interprete e due siti d'esempio provati a
ogni modifica. Provato su Linux x86-64 con Free Pascal 3.2. **Nessun uso in produzione finora.**

## Due modi di scrivere un sito

| | [`examples/emporio`](examples/emporio) | [`examples/bottega`](examples/bottega) |
|---|---|---|
| Modello | «Model 1»: solo pagine | «Model 2»: controller, oggetti e viste |
| Chi legge la richiesta e la base | ogni pagina | i controller (`src/controllers/`) e i DAO (`src/dao/`), che riempiono i model (`src/models/`) |
| Che cosa fanno le pagine | tutto | mostrano gli oggetti ricevuti (`src/views/`) |
| Programma | `pspd` così com'è | un programma proprio (`src/bottega.pas`) |

È lo stesso negozio (catalogo, carrello, ordine) fatto nei due modi. In ognuno `avvia.sh` lo avvia e
`prova.sh` esegue un acquisto completo con i controlli.

    examples/emporio/avvia.sh 8090 --dev      # http://127.0.0.1:8090/
    examples/bottega/avvia.sh 8091 --dev      # http://127.0.0.1:8091/

Per cominciare un sito proprio c'è [`examples/scheletro`](examples/scheletro): il minimo con model, DAO,
controller e viste, da copiare e compilare.

In [`blaise/`](blaise) è cominciata una seconda versione, scritta per il compilatore
[Blaise](https://github.com/graemeg/blaise) e compilata con PasBuild: esegue le pagine con un interprete
suo e dà lo stesso risultato sulle pagine di confronto, moduli, cookie, sessioni, file caricati e dati
(SQLite, PostgreSQL, MySQL e MariaDB) compresi;
il sito d'esempio `examples/emporio` ci gira senza modifiche, e ci sono controller e viste
(`blaise/examples/scheletro` e la bottega intera, `blaise/examples/bottega`: stesse viste,
codice Pascal del sito riscritto nel dialetto di Blaise). Solo lì le pagine possono dichiarare classi
(`type T = class`, con ereditarietà e proprietà): il sito che le usa è `blaise/examples/officina`, una
copia della bottega che gira soltanto su Blaise. Emporio e bottega restano validi per i due compilatori.

## Compilare e provare

Servono Free Pascal 3.2.x e SQLite con i file di sviluppo (`libsqlite3-dev` o `sqlite-devel`). Per PostgreSQL e
MySQL/MariaDB bastano, solo dove si usano, le librerie client (`libpq5`, `libmariadb3` o `libmysqlclient21`). `--fetch` scarica [Pascal Script](https://github.com/remobjects/pascalscript) al
commit indicato in `pascalscript.version`, in `~/.cache/psp/pascalscript`, e applica la patch.

    ./build.sh --fetch
    ~/.cache/psp/build/main/psptests --all --format=plain
    ~/.cache/psp/build/main/pspd --root=www --port=8080 --dev

Per metterlo dietro nginx come servizio: [`deploy/`](deploy/) (`psp.ini`, `psp.service`, `nginx.conf`).

## Documentazione

- [`doc/MANUALE.md`](doc/MANUALE.md) — come si scrive una pagina `.psp`
- [`doc/OGGETTI.md`](doc/OGGETTI.md) — oggetti e controller Pascal del sito
- [`doc/pascalscript.md`](doc/pascalscript.md) — riferimento tecnico: stato, opzioni, oggetti, limiti noti, sicurezza
- [`doc/ROADMAP.md`](doc/ROADMAP.md) — piano del progetto
- [`doc/FONTI.md`](doc/FONTI.md) — fonti: collegamenti, a che cosa servono, quanto sono utili
- [`doc/HISTORY.md`](doc/HISTORY.md) — cronologia, misure e motivi delle scelte
- [`doc/NEXT_SESSION.md`](doc/NEXT_SESSION.md) — prossime attività

## Licenza

[MIT](LICENSE) — © 2026 Francesco Tinti e Active Mind Srl. Si può usare, modificare e ridistribuire, anche in
programmi chiusi o commerciali, conservando la nota di copyright.

La licenza copre questo repository. Ciò su cui poggia ha le sue: Pascal Script quella di RemObjects (vedi
sotto), Free Pascal e le sue librerie la LGPL con eccezione per il collegamento statico. Fanno eccezione alla
MIT i quattro file in `src/fpc-webp/`, copiati da Free Pascal 3.3.1 e rimasti sotto quella licenza.

## Riconoscimenti

Questo progetto usa Pascal Script di RemObjects Software (https://github.com/remobjects/pascalscript).
