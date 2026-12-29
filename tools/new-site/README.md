# @NAME@

Un sito fatto con Pascal Server Pages: pagine in `www/`, controller compilati in
`src/main/pascal/controllers/`, gli indirizzi in `context.xml`.

    ./build.sh                 # compila: target/@NAME@
    ./run.sh 8080 --dev        # http://127.0.0.1:8080/  e  /hello?name=Amy
    ./build.sh livetest        # le prove dal vivo (src/test/pascal)

Per aggiungere una pagina: un file `.psp` in `www/`. Per aggiungere un controller: un'unità in
`controllers/` e la sua riga `<controller path="…" class="…"/>` in `context.xml`, poi `./build.sh` e
riavvio (`--dev` ricarica le pagine, non il programma). Viste, oggetti per le viste, DAO, moduli e
migrazioni: `examples/scheletro` e `examples/bottega` nel repository di Pascal Server Pages, coi suoi
`doc/MANUALE.md` e `doc/OGGETTI.md`.
