# Sessione in corso e successiva

Aggiornato il 2026-12-07.

## Sessione in corso (1) — 2026-12-07

Fatto (dettagli in `HISTORY.md`):
- [x] Esperimenti di fattibilità: Pascal Script con FPC, perdite di memoria, server fcl-web minimo.
- [x] Traduttore, motore con cache, server `pspd`.
- [x] Oggetti `Request`, `Response`, `Server`, `Session`; limiti di tempo, memoria e output.
- [x] `<%= %>` senza codifica, come in ASP.
- [x] Documentazione in `doc/`; progetto su GitHub (privato):
      https://github.com/francescotinti/pascal-server-pages
- [x] Sorgente di Pascal Script decisa: clone con patch. Provata la pull request #324: funziona, non adottata
      finché non entra a monte.
- [x] Piano completo approvato (blocchi A–E).
- [x] **Blocco A**: tetti a sessioni, richieste e cache, CSRF, `Response.Finish`, registro, `cmem`.
- [x] **Blocco B**: file statici, unità `psppaths` e `pspweb`.
- [x] **Blocco C**: inclusioni, `Application`, cookie con scadenza, `Session.Timeout`, valori ripetuti,
      funzioni di utilità, `doc/MANUALE.md`. 69 test.

In corso: blocco D (FastCGI, configurazione, pagine d'errore, arresto ordinato, sessioni su file, verifica
di durata), poi blocco E (integrazione continua).

## Sessione successiva (2)

Per ripartire (a fine lavoro: commit e `git push`):

    ./build.sh && ~/.cache/psp/build/main/psptests --all --format=plain     # attesi 69 test verdi
    ~/.cache/psp/build/main/pspd --root=www --port=8080 --dev

Se `~/.cache/psp/pascalscript` non c'è più: clonare `https://github.com/remobjects/pascalscript`, portarsi al
commit `20c4c18` e applicare `patches/0001-fpc-3.2-x86_64-build.patch`.

Attività, in ordine:
1. Blocco D del piano: `src/pspfcgi.pas` sopra `fpfcgi`; file di configurazione `.ini`; `404.psp` e
   `500.psp`; arresto su SIGTERM, `deploy/psp.service`, `deploy/nginx.conf`; sessioni su file; verifica di
   durata di 30 minuti e giro con `heaptrc`.
2. Blocco E: `build.sh --fetch`, `pascalscript.version`, workflow GitHub Actions.
3. Controllare se le pull request #313 o #324 di `remobjects/pascalscript` sono entrate.

Decisioni da chiedere all'utente:
- Licenza del progetto, e se il repository deve diventare pubblico (oggi è privato).
