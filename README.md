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

Stato: prototipo funzionante (traduttore, cache, oggetti `Request`/`Response`/`Server`/`Session`/`Application`, inclusione di file, limiti di
tempo e memoria, server di sviluppo). Non ancora adatto alla produzione.

## Compilare e provare

Servono Free Pascal 3.2.x e i sorgenti di [Pascal Script](https://github.com/remobjects/pascalscript) al
commit `20c4c18` con `patches/0001-fpc-3.2-x86_64-build.patch` applicata, in
`~/.cache/psp/pascalscript` (o altrove, indicando `PASCALSCRIPT_SRC`).

    ./build.sh
    ~/.cache/psp/build/main/psptests --all --format=plain
    ~/.cache/psp/build/main/pspd --root=www --port=8080 --dev

## Documentazione

- [`doc/MANUALE.md`](doc/MANUALE.md) — come si scrive una pagina `.psp`
- [`doc/pascalscript.md`](doc/pascalscript.md) — stato, formato delle pagine, oggetti disponibili, sicurezza
- [`doc/ROADMAP.md`](doc/ROADMAP.md) — piano del progetto
- [`doc/HISTORY.md`](doc/HISTORY.md) — cronologia
- [`doc/NEXT_SESSION.md`](doc/NEXT_SESSION.md) — attività correnti

## Riconoscimenti

Questo progetto usa Pascal Script di RemObjects Software (https://github.com/remobjects/pascalscript).
