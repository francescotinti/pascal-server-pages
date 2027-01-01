# Pascal Server Pages

**English** · [Italiano](README.it.md)

Dynamic web pages written as HTML with embedded blocks of Pascal (`<% … %>`), run on the server.
The Pascal counterpart of classic ASP. The project is written for the
[Blaise](https://github.com/graemeg/blaise) compiler and is built and tested with
[PasBuild](https://github.com/graemeg/PasBuild).

```
<%! var I: Integer; %>
<ul>
<% for I := 1 to 3 do begin %>
  <li>Row <%= I %> — <%= Server.HTMLEncode(Request.QueryString('name')) %></li>
<% end; %>
</ul>
```

## What's in it

- **`.psp` pages** with the ASP objects: `Request`, `Response`, `Server`, `Session`, `Application`;
  file inclusion, code run when the site starts (`global.psp`) and code shared by every page (`before.psp`);
  classes declared in the pages (`type T = class`, with inheritance and properties); dates and times with
  Blaise's types (`TDate`, `TTime`, `TDateTime`, `TDuration`, `TInstant`).
- **Data**: SQLite, PostgreSQL, MySQL/MariaDB through the `DB` object, on top of the
  [`basedb`](https://github.com/francescotinti/basedb) library; values only as parameters, transactions,
  several statements open at once.
- **Clean URLs**: `Server.Route('/prodotto/{id}', '/prodotto.psp')`, URLs built from a name (`UrlSlug`),
  permanent redirects.
- **Safe forms** (tokens against forged requests), file uploads with image resizing, outgoing mail.
- **Pascal objects and controllers compiled** into the site's program: pages can do everything themselves
  ("Model 1") or just display what a controller has prepared ("Model 2", like servlets and JSP), with a
  dispatcher and several actions per controller.
- **An HTTP server**, `pspd`, meant to sit behind nginx.
- **Per-page limits** (statements executed, nested calls, output size); the script sees no files, processes
  or network except through the functions the host program gives it.

Status: working, with 325 automated tests, live checks of the example sites and more than 500 recorded
responses compared at every change. Tested on Linux x86-64. **Not used in production so far.**

## How it is organised

A multi-module PasBuild project (`project.xml` in the root is the aggregator):

| Module | What it is |
|---|---|
| [`motore/`](motore) | the library: page translation, interpreter, HTTP, data, site objects; with the tests |
| [`pspd/`](pspd) | the page server |
| [`tools/pspbeans/`](tools/pspbeans) | the generator that registers a site's objects |
| [`examples/negozio`](examples/negozio) | a server with its own objects |
| [`examples/starter`](examples/starter) | an empty site: one page and one controller; `tools/new-site.sh FOLDER` makes your own from it |
| [`examples/scheletro`](examples/scheletro) | a small site with controllers, views, a DAO and a form |
| [`examples/bottega`](examples/bottega) | a complete site: shop and admin area |

[`examples/emporio`](examples/emporio) is the same shop made of pages only: `pspd` runs it as it is.

| | `examples/emporio` | `examples/bottega` |
|---|---|---|
| Model | "Model 1": pages only | "Model 2": controllers, objects and views |
| Who reads the request and the database | each page | controllers and DAOs, which fill the models (`src/main/pascal/`) |
| What the pages do | everything | display the objects they receive (`views/`) |
| Program | `pspd` | a program of its own (`target/bottega`) |

## Building and trying it

You need `git`, `curl`, a C compiler for linking, and the development files of SQLite, libgd and TurboJPEG
(`sqlite-devel gd-devel turbojpeg-devel`, or `libsqlite3-dev libgd-dev libturbojpeg0-dev`). For PostgreSQL
and MySQL/MariaDB the client libraries (`libpq5`, `libmariadb3`) are enough, and only where they are used.
`toolchain.sh` downloads Blaise, PasBuild, `basedb`, `migrationsdb`, `pasbernate`, `authdb`, `logkit`, `validator` and `mailkit` under `~/.cache/psp`, at the versions listed in
`toolchain.version`.

    ./build.sh                 # tools, generator, every module and the tests: expect «OK (325 tests)»
    ./build.sh compile -m pspd # a single module, with its dependencies
    pspd/target/pspd --root=www --port=8080 --dev
    examples/emporio/avvia.sh 8090 --dev      # http://127.0.0.1:8090/
    examples/bottega/avvia.sh 8091 --dev      # http://127.0.0.1:8091/
    ./build.sh livetest        # the live server and the site checks: every part ends with «TUTTO OK»
    ./build.sh snapshot        # the recorded responses (tests/attese): last line «TUTTO OK»

The programs are in each module's `target/`. To run it behind nginx as a service: [`deploy/`](deploy/)
(`psp.ini`, `psp.service`, `nginx.conf`). Always put a proxy with its own timeouts in front of the
server: `pspd` closes silent connections only when started with `--read-timeout`.

## The Free Pascal version

The project started on Free Pascal, with the Pascal Script interpreter. That version lives on the
[`fpc`](https://github.com/francescotinti/pascal-server-pages/tree/fpc) branch, with its own documentation,
and only receives fixes. The responses recorded in `tests/attese` come from it: the current version answers
the same way on the same pages.

## Documentation

The three main documents are also in English; the rest of the documentation, the comments in the code and the
messages of the scripts are in Italian.

- [`doc/en/howto/`](doc/en/howto/README.md) — how-to guides, one per task (controller, interceptor, beans, views, entities and DAOs, session, queries, transactions, validation, migrations, REST, live tests), each with its Spring or Hibernate counterpart
- [`doc/en/MANUAL.md`](doc/en/MANUAL.md) — how to write a `.psp` page
- [`doc/en/OBJECTS.md`](doc/en/OBJECTS.md) — site objects, controllers and dispatcher (by topic in `doc/en/objects/`)
- [`doc/en/TECHNICAL.md`](doc/en/TECHNICAL.md) — technical reference: status, options, known limits, security (by topic in `doc/en/technical/`)
- [`doc/BLAISE.md`](doc/BLAISE.md) (this and the following in Italian) — how to write for Blaise
- [`doc/ESTRAZIONE_DB.md`](doc/ESTRAZIONE_DB.md) — the `basedb` data library
- [`doc/ROADMAP.md`](doc/ROADMAP.md) — project plan
- [`doc/FONTI.md`](doc/FONTI.md) — sources: links, what they are for, how useful they are
- [`doc/HISTORY.md`](doc/HISTORY.md) — history, measurements and reasons behind the choices
- [`doc/NEXT_SESSION.md`](doc/NEXT_SESSION.md) — next activities
- [`doc/DA_DECIDERE.md`](doc/DA_DECIDERE.md) — open choices and things not tried

## License

[MIT](LICENSE) — © 2026 Francesco Tinti and Active Mind Srl. You may use, modify and redistribute it, also in
closed or commercial programs, as long as the copyright notice is kept.

The license covers this repository. What it builds on has its own: Blaise, PasBuild, SQLite, libgd, TurboJPEG
and the database client libraries.
