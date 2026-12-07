# Sessione in corso e successiva

Aggiornato il 2026-12-07.

## Sessione in corso (1) — 2026-12-07

Fatto (dettagli in `HISTORY.md`):
- [x] Esperimenti di fattibilità; traduttore, motore con cache, server `pspd`; oggetti in stile ASP; limiti.
- [x] Piano in cinque blocchi (A–E): robustezza, file statici, inclusioni e oggetti, messa in servizio
      dietro nginx, integrazione continua.
- [x] Upload di file (`Request.SaveFile`, `Response.SendFile`, `--uploads`).
- [x] Accesso ai dati su SQLite (oggetto `DB`, `--db`), solo query parametrizzate.
- [x] `Session`/`Application` con valori tipizzati; `global.psp`.
- [x] Deciso dall'utente: il progetto resta riservato e la licenza è rinviata; il plugin Active Mind supporta
      già i file `.psp`.

Ancora da fare in questa sessione: niente di aperto.

## Sessione successiva (2)

Per ripartire (a fine lavoro: commit e `git push`):

    ./build.sh --fetch && ~/.cache/psp/build/main/psptests --all --format=plain     # attesi 83 test verdi
    ~/.cache/psp/build/main/pspd --root=www --port=8080 --dev \
        --db=messaggi=$HOME/.cache/psp/messaggi.sqlite --uploads=$HOME/.cache/psp/uploads

Attività proposte, in ordine (da confermare con l'utente):
1. Controllare se le pull request #313 o #324 di `remobjects/pascalscript` sono entrate; in quel caso
   aggiornare `pascalscript.version`, togliere la patch, rieseguire test ed esperimenti 01 e 04.
2. Un primo sito vero scritto in PSP, per scoprire che cosa manca nell'uso reale.
3. Installazione come servizio di sistema su una macchina di prova (serve root), con nginx e HTTPS.
4. Dati: PostgreSQL o MySQL se servono; basi in sola lettura; riuso delle connessioni; interruzione delle
   query lente.
5. Cancellare ed elencare dalle pagine i file caricati (oggi si salvano e si rimandano al browser).
6. `Response.Flush`; codice all'avvio di ogni sessione.
7. Altre piattaforme (ARM64, Windows, macOS).

Da segnalare a chi mantiene il plugin Active Mind (il formato è cresciuto dopo il suo supporto ai `.psp`):
direttiva `<!--#include file|virtual-->`, oggetti `Application` e `DB`, metodi nuovi di `Request`,
`Response`, `Server`, `Session`, funzioni `Now`, `Date`, `FormatDateTime`, `ParseDateTime`, `FormatFloat`,
`Utf8Length`, `Utf8Copy`. L'elenco completo è in `MANUALE.md`.
