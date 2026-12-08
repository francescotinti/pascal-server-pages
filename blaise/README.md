# Pascal Server Pages su Blaise

La seconda versione del progetto, scritta nel dialetto di [Blaise](https://github.com/graemeg/blaise) e
compilata con [PasBuild](https://github.com/graemeg/PasBuild). Quella per Free Pascal (`../src`) resta la
versione che funziona per intero: questa è appena cominciata.

    ./build.sh            # prepara gli strumenti se mancano, poi «pasbuild test»: attesi 31 test verdi
    ./build.sh compile    # solo il programma: target/pspd
    target/pspd --root=../www --port=8080 --dev
    ./prova.sh            # il server dal vivo; ultima riga attesa: TUTTO OK

`toolchain.version` fissa le versioni (Blaise v0.16.2, PasBuild 1.11.1); `toolchain.sh` le prepara sotto
`~/.cache/psp`: Blaise viene compilato dai suoi sorgenti con il programma della release, come dice il suo
README (una ventina di secondi). Solo Linux x86_64, per ora.

La disposizione è quella che PasBuild si aspetta: `project.xml`, `src/main/pascal/` (i sorgenti),
`src/test/pascal/` (i test, con `blaise.testing`), `target/` (i prodotti, non nel repository).

## Che cosa c'è

| Unità | Dalla versione per Free Pascal | Stato |
|---|---|---|
| `psptranslate.pas` | pagina `.psp` → testo Pascal, inclusioni, posizioni degli errori | portata, 12 test; produce lo stesso testo |
| `psppaths.pas` | percorso chiesto → file da servire, con i divieti | portata, 8 test; il percorso reale è calcolato qui (Blaise non usa la libc) |
| `psppassword.pas` | impronte delle parole d'ordine, token monouso | portata, 6 test; le impronte sono intercambiabili fra le due versioni |
| `pspratelimit.pas` | limite ai tentativi | portata, 5 test |
| `pspserver.pas`, `pspd.pas` | il server | serve i file statici sul server a fibre della libreria; una pagina è tradotta ma **non eseguita** (risponde 501) |

## Che cosa manca, e perché non è un semplice adattamento

- **Eseguire le pagine.** Nella versione per Free Pascal lo fa Pascal Script, che per Blaise non esiste e
  non è realistico portare. Le strade sono due: viste compilate nel programma (il traduttore produce
  un'unità Blaise per pagina; niente interprete, ma una pagina modificata chiede una ricompilazione e non
  è più isolata da file e rete), oppure un interprete nuovo e piccolo scritto qui (pagine ricaricate al
  volo e isolate, ma è il pezzo più grosso da scrivere e mantenere). **Da decidere prima di proseguire.**
- **Moduli (POST).** Il server HTTP della libreria non legge il corpo delle richieste: va esteso o
  sostituito con uno nostro sopra `Net.Tcp`. Mancano anche cookie e intestazioni per nome.
- **Dati.** Non c'è una libreria per le basi di dati: serve un collegamento a `libsqlite3` (Blaise sa
  chiamare librerie C), poi PostgreSQL e MySQL.
- **Il resto del motore**: sessioni, oggetti delle pagine (`Request`, `Response`, `Session`, `Server`, `DB`),
  controller e viste (`pspbean`, che oggi si regge sull'RTTI di Free Pascal), posta (la libreria ha
  `Net.Smtp`), immagini (non c'è nulla di simile a fcl-image).

## Il dialetto, in pratica

Ciò che è cambiato portando le prime quattro unità:

- le stringhe sono byte contati da 0: `S[0]` è un numero (`UInt8`), `Copy(S, 0, N)`, `Pos` dà −1 se non trova;
- una chiamata senza argomenti vuole le parentesi: `Lista.Count` è una proprietà, `Oggetto.Metodo()` una chiamata;
- niente `{$mode}`, niente `Free` obbligatorio (ARC su tutte le classi), `Int` al posto di `Integer`;
- al posto dei puntatori a metodo (`of object`) un'interfaccia, senza GUID;
- liste e dizionari generici (`TList<String>`, `TOrderedDictionary<K, V>`) al posto di array dinamici e
  `TStringList`;
- nomi che mancano e si sostituiscono: `IntToHex`, `StringOfChar` (`DupeString`), `Now` (`InstantNow`),
  `ExtractFileExt`, `realpath`.
