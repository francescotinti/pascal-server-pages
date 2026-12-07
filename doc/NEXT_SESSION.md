# Sessione in corso e successiva

Aggiornato il 2026-12-07.

## Sessione in corso (1) — 2026-12-07

Fatto (dettagli in `HISTORY.md`):
- [x] Esperimenti di fattibilità: Pascal Script con FPC, perdite di memoria, server fcl-web minimo.
- [x] Traduttore, motore con cache, server `pspd`; oggetti in stile ASP; limiti di tempo, memoria e output.
- [x] `<%= %>` senza codifica, come in ASP.
- [x] Documentazione in `doc/`; progetto su GitHub (privato):
      https://github.com/francescotinti/pascal-server-pages
- [x] Sorgente di Pascal Script: clone con patch. Pull request #324 provata, non adottata finché non entra.
- [x] Piano in cinque blocchi, tutto fatto:
  - [x] **A** robustezza e sicurezza;
  - [x] **B** file statici;
  - [x] **C** inclusioni, `Application`, completamento degli oggetti, `doc/MANUALE.md`;
  - [x] **D** configurazione, sessioni su file, arresto ordinato, pagine d'errore, FastCGI, `deploy/`,
        `heaptrc`, verifica di durata;
  - [x] **E** `build.sh --fetch`, integrazione continua.

Ancora da fare in questa sessione: niente di aperto.

## Sessione successiva (2)

Per ripartire (a fine lavoro: commit e `git push`):

    ./build.sh --fetch && ~/.cache/psp/build/main/psptests --all --format=plain     # attesi 73 test verdi
    ~/.cache/psp/build/main/pspd --root=www --port=8080 --dev

Attività proposte, in ordine (da confermare con l'utente):
1. Controllare se le pull request #313 o #324 di `remobjects/pascalscript` sono entrate; in quel caso
   aggiornare `pascalscript.version`, togliere la patch, rieseguire test ed esperimenti 01 e 04.
2. Upload di file (`multipart/form-data`) con limiti e cartella di destinazione controllata.
3. Accesso ai dati (fase 5): SQLdb con sole query parametrizzate e connessioni definite nella configurazione.
4. Resti della fase 3: valori di sessione non stringa, `Response.Flush`, equivalente di `global.asa`,
   direttive `<%@ … %>`.
5. Installazione vera come servizio di sistema su una macchina di prova, e carico di più ore.

Decisioni da chiedere all'utente:
- Licenza del progetto, e se il repository deve diventare pubblico (oggi è privato).
- Quale delle attività 2–4 viene prima: dipende dal primo sito che si vuole fare con PSP.
