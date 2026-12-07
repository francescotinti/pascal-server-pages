# Sessione in corso e successiva

Aggiornato il 2026-12-08.

## Sessione in corso (1) — 2026-12-07

Fatto (dettagli in `HISTORY.md`):
- [x] Esperimenti di fattibilità; traduttore, motore con cache, server `pspd`; oggetti in stile ASP; limiti.
- [x] Piano in cinque blocchi (A–E): robustezza, file statici, inclusioni e oggetti, messa in servizio
      dietro nginx, integrazione continua.
- [x] Upload di file (`Request.SaveFile`, `Response.SendFile`, `--uploads`).
- [x] Accesso ai dati su SQLite (oggetto `DB`, `--db`), solo query parametrizzate.
- [x] `Session`/`Application` con valori tipizzati; `global.psp`.
- [x] `Response.Flush`; PostgreSQL e MySQL/MariaDB con riuso delle connessioni (richiesti dall'utente).
- [x] `libmysqlclient`, TLS e socket Unix verso la base (richiesti dall'utente).
- [x] Deciso dall'utente: il progetto resta riservato e la licenza è rinviata; il plugin Active Mind supporta
      già i file `.psp`.

Ancora da fare in questa sessione: niente di aperto.

## Sessione successiva (2)

Per ripartire (a fine lavoro: commit e `git push`):

    ./build.sh --fetch && ~/.cache/psp/build/main/psptests --all --format=plain     # attesi 86 test verdi
    ~/.cache/psp/build/main/pspd --root=www --port=8080 --dev \
        --db=messaggi=$HOME/.cache/psp/messaggi.sqlite --uploads=$HOME/.cache/psp/uploads

Attività proposte, in ordine (da confermare con l'utente):
1. Controllare se le pull request #313 o #324 di `remobjects/pascalscript` sono entrate; in quel caso
   aggiornare `pascalscript.version`, togliere la patch, rieseguire test ed esperimenti 01 e 04.
2. Un primo sito vero scritto in PSP, per scoprire che cosa manca nell'uso reale.
3. Installazione come servizio di sistema su una macchina di prova (serve root), con nginx e HTTPS.
4. Dati: certificati client verso la base; basi in sola
   lettura.
5. Cancellare ed elencare dalle pagine i file caricati (oggi si salvano e si rimandano al browser).
6. Codice all'avvio di ogni sessione.
7. Altre piattaforme (ARM64, Windows, macOS).
8. Ripetere la prova di carico, più lunga, sul programma attuale (upload, `Flush`, PostgreSQL/MySQL): la
   memoria nella prova di due ore è salita lentamente per un'ora e mezza prima di fermarsi.

Server di prova per i test sui motori di rete (privati, sotto `~/.cache/psp`; vanno riavviati dopo un
riavvio della macchina):

    ~/.cache/psp/pg/start.sh                      # PostgreSQL 18, 127.0.0.1:54329
    ~/.cache/psp/maria/start.sh &                 # MariaDB 11.8, 127.0.0.1:33069
    ~/.cache/psp/mysqlsrv/start.sh &              # MySQL 8.4, 127.0.0.1:33070
    export PSP_TEST_PG=postgres://psp:x@127.0.0.1:54329/psptest \
           PSP_TEST_MYSQL=mysql://psp:segreto@127.0.0.1:33069/psp \
           PSP_TEST_MYSQL8=mysql://psp:segreto@127.0.0.1:33070/psp

Varianti: in coda all'indirizzo `?socket=…` oppure `?tls=verify&ca=$HOME/.cache/psp/tls/ca.pem`; con
`PSP_LIBMYSQL=~/.cache/psp/mysqlclient/mysql-libs/usr/lib64/mysql/libmysqlclient.so.24` la libreria di Oracle.

Da segnalare a chi mantiene il plugin Active Mind (il formato è cresciuto dopo il suo supporto ai `.psp`):
direttiva `<!--#include file|virtual-->`, oggetti `Application` e `DB`, metodi nuovi di `Request`,
`Response` (ultimo: `Flush`), `Server`, `Session`, funzioni `Now`, `Date`, `FormatDateTime`, `ParseDateTime`, `FormatFloat`,
`Utf8Length`, `Utf8Copy`. L'elenco completo è in `MANUALE.md`.
