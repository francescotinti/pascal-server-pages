# Sessione in corso e successiva

Aggiornato il 2026-12-07.

## Sessione in corso (1) — 2026-12-07

Fatto (dettagli in `HISTORY.md`):
- [x] Esperimenti di fattibilità: Pascal Script con FPC, perdite di memoria, server fcl-web minimo.
- [x] Traduttore, motore con cache, server `pspd`, 39 test.
- [x] Oggetti `Request`, `Response`, `Server`, `Session`; limiti di tempo, memoria e output.
- [x] `<%= %>` senza codifica, come in ASP.
- [x] Documentazione riorganizzata in `doc/`.
- [x] Sorgente di Pascal Script decisa: clone con patch. Patch non proposta a monte perché già presente
      nelle pull request #313 e #324 di RemObjects.
- [x] Piano completo approvato (blocchi A–E) e **blocchi A e B fatti**: tetti a sessioni, richieste e cache,
      CSRF, `Response.Finish`, posizione negli errori di limite, registro, `cmem`. 53 test. File statici e unità `pspweb`.
- [x] Provata la pull request #324 di RemObjects: funziona, non adottata finché non entra a monte.
- [x] Progetto sotto git e su GitHub (privato): https://github.com/francescotinti/pascal-server-pages

Ancora da fare in questa sessione: niente di aperto.

## Sessione successiva (2)

Per ripartire (a fine lavoro: commit e `git push`):

    ./build.sh && ~/.cache/psp/build/main/psptests --all --format=plain     # attesi 53 test verdi
    ~/.cache/psp/build/main/pspd --root=www --port=8080 --dev

Se `~/.cache/psp/pascalscript` non c'è più: clonare `https://github.com/remobjects/pascalscript`, portarsi al
commit `20c4c18` e applicare `patches/0001-fpc-3.2-x86_64-build.patch`.

Attività, in ordine (inizio della fase 2 della roadmap):
1. Tetto al numero di sessioni e alla dimensione dei dati per sessione, con test.
2. Tetto alla dimensione della richiesta e al numero di campi.
3. Protezione CSRF: token di sessione, funzione per emetterlo e verificarlo, esempio in `saluto.psp`.
4. Posizione (riga e colonna) negli errori di limite.
5. Controllare se le pull request #313 o #324 di `remobjects/pascalscript` sono entrate.
6. File statici, per poter fare una pagina d'esempio con un foglio di stile.

Decisioni da chiedere all'utente:
- Licenza del progetto, e se il repository deve diventare pubblico (oggi è privato).
- Inclusione di pagine (`<!--#include-->`): prima o dopo i file statici e FastCGI?
