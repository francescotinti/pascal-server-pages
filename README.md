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

Stato: funzionante e provato dietro nginx (traduttore, cache, oggetti `Request`/`Response`/`Server`/
`Session`/`Application`, inclusione di file, file statici, limiti di tempo e memoria, sessioni su file,
arresto ordinato, upload di file, dati su SQLite, PostgreSQL e MySQL/MariaDB). Nessun uso in produzione finora.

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
- [`doc/OGGETTI.md`](doc/OGGETTI.md) — classi Pascal rese disponibili alle pagine
- [`examples/emporio`](examples/emporio) — un negozio completo scritto solo in pagine `.psp`: `avvia.sh` lo
  avvia, `prova.sh` esegue un acquisto di prova («Model 1»: ogni pagina fa tutto)
- [`examples/bottega`](examples/bottega) — lo stesso negozio con controller e oggetti compilati e le pagine
  come sole viste («Model 2»): stessi `avvia.sh` e `prova.sh`
- [`doc/pascalscript.md`](doc/pascalscript.md) — riferimento tecnico: stato, opzioni, oggetti, limiti noti, sicurezza
- [`doc/ROADMAP.md`](doc/ROADMAP.md) — piano del progetto
- [`doc/FONTI.md`](doc/FONTI.md) — fonti: collegamenti, a che cosa servono, quanto sono utili
- [`doc/HISTORY.md`](doc/HISTORY.md) — cronologia, misure e motivi delle scelte
- [`doc/NEXT_SESSION.md`](doc/NEXT_SESSION.md) — prossime attività

## Riconoscimenti

Questo progetto usa Pascal Script di RemObjects Software (https://github.com/remobjects/pascalscript).
