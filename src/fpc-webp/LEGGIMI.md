# Decodificatori WebP di Free Pascal

Copia **non modificata** di quattro file del pacchetto `fcl-image` del ramo di sviluppo di Free Pascal
(3.3.1), che la versione 3.2 non ha:

    webpcomn.pas  fpwebpvp8l.pas  fpwebpvp8.pas  fpwebpvp8tables.inc

Origine: https://gitlab.com/freepascal.org/fpc/source — `packages/fcl-image/src/`, ultima modifica di
`fpwebpvp8.pas` al momento della copia: commit e data `f5cef6b76e9eb44a836d05503deb5a6acda49fa7 2026-10-01`.

Licenza: LGPL con l'eccezione di collegamento statico di Free Pascal (`COPYING.FPC`, qui accanto), diversa
dalla MIT del resto del progetto. Copyright del Free Pascal development team.

Li usa `src/pspimage.pas`, che legge il contenitore WebP da sé: l'unità `fpreadwebp` della 3.3.1 chiede
altre unità che la 3.2 non ha. Quando il progetto passerà a FPC 3.3 questa cartella si toglie.
Per aggiornarli: riscaricare i quattro file e rieseguire i test (`TEngineTest.Images`).
