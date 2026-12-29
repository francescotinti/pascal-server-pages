# Starter

Un sito vuoto da cui partire: una pagina (`www/index.psp`) e un controller compilato (`/hello`), senza
base di dati. È il «Hello World» del quickstart di Spring, nei due modi in cui qui si scrive un sito.

    ../../build.sh compile -m starter      # dalla radice del repository
    ./run.sh 8080 --dev                    # http://127.0.0.1:8080/  e  /hello?name=Amy
    ../../build.sh livetest -m starter     # le prove dal vivo; ultima riga attesa: ALL OK (5 checks)

## Un sito proprio, fuori da questo repository

    tools/new-site.sh ~/siti/agenda        # dalla radice del repository
    cd ~/siti/agenda
    ./build.sh                             # compila: target/agenda (quaranta secondi)
    ./run.sh 8080 --dev

`new-site.sh` copia questa cartella col nome scelto (programma, unità generata, prove), mette il motore fra
le dipendenze di `project.xml` e lascia un `build.sh` che chiama il generatore e PasBuild
(`./build.sh livetest` fa le prove). La prima volta, e ogni volta che il repository è cambiato, installa il
motore nel deposito locale di PasBuild (quattro minuti). Servono gli strumenti del repository già pronti
(`./build.sh` almeno una volta): Blaise, PasBuild e le librerie sotto `~/.cache/psp`.

## Che cosa c'è

| Dove | Che cosa |
|---|---|
| `src/main/pascal/starter.pas` | il programma: avvia il server |
| `src/main/pascal/controllers/hellocontroller.pas` | il controller di `/hello` |
| `src/main/pascal/generated/` | l'unità che registra i controller, scritta dal generatore: non si modifica a mano |
| `context.xml` | il file del sito: quale controller risponde a quale indirizzo |
| `www/index.psp` | una pagina: HTML con blocchi di Pascal |
| `src/test/pascal/` | le prove dal vivo |

Da ricordare: in una pagina le dichiarazioni vanno in `<%! var … %>`, non dentro `<% %>`; ciò che arriva
da fuori si scrive con `Server.HTMLEncode`. Per viste, oggetti, DAO, moduli e migrazioni l'esempio è
`examples/scheletro`; un sito completo è `examples/bottega`.
