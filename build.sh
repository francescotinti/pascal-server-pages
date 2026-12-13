#!/bin/sh
# Compila e prova tutto il progetto con PasBuild: il motore (con i suoi test), pspd, il generatore pspbeans
# e i siti d'esempio (negozio, scheletro, bottega).
# Uso: ./build.sh [goal di PasBuild, default: test] [altre opzioni di PasBuild, per esempio -m pspd]
# I prodotti stanno nella target/ di ogni modulo: pspd/target/pspd, motore/target/TestRunner.
set -eu
HERE=$(cd "$(dirname "$0")" && pwd)
TOOLS=${PSP_TOOLS:-$HOME/.cache/psp}
"$HERE/toolchain.sh" > /dev/null
cd "$HERE"
# Dove sta libsqlite3: Blaise di suo cerca solo in /lib e /usr/lib. Se non la trova scrive nel
# programma il nome senza versione (libsqlite3.so), che esiste solo col pacchetto di sviluppo: il
# server non partirebbe su una macchina normale. Con la cartella giusta legge il nome vero
# (libsqlite3.so.0).
export LIBRARY_PATH="/usr/lib64:/usr/lib/x86_64-linux-gnu${LIBRARY_PATH:+:$LIBRARY_PATH}"
GOAL=${1:-test}
[ $# -gt 0 ] && shift
PASBUILD="$TOOLS/pasbuild/bin/pasbuild"
COMPILER="$TOOLS/blaise/src/compiler/target/blaise"
# Gli oggetti dei siti: il generatore legge la sezione published delle classi e scrive l'unità che le registra
# (src/main/pascal/generated/, nel repository: così «pasbuild compile» funziona anche da solo). PasBuild non ha
# un passo che generi sorgenti prima di compilare: lo si fa qui, a ogni build. Se un file generato cambia,
# va nel commit insieme alla classe che l'ha fatto cambiare.
if [ "$GOAL" != clean ]; then
  "$PASBUILD" compile -m pspbeans --compiler "$COMPILER" > "$HERE/tools/pspbeans/generatore.log" 2>&1 || {
    tail -15 "$HERE/tools/pspbeans/generatore.log" >&2; echo "ERRORE: il generatore pspbeans non si compila" >&2; exit 1; }
  genera() { # genera SITO UNITÀ FILE...
    sito="$HERE/examples/$1"; unita="$2"; shift 2
    mkdir -p "$sito/src/main/pascal/generated"
    "$HERE/tools/pspbeans/target/pspbeans" --unit="$unita" --output="$sito/src/main/pascal/generated/$unita.pas" "$@"
  }
  genera negozio negoziobeans "$HERE/examples/negozio/src/main/pascal/carrello.pas"
  genera scheletro scheletrobeans "$HERE"/examples/scheletro/src/main/pascal/models/*.pas
  genera bottega bottegabeans "$HERE"/examples/bottega/src/main/pascal/models/*.pas \
    "$HERE"/examples/bottega/src/main/pascal/controllers/*.pas "$HERE"/examples/bottega/src/main/pascal/controllers/admin/*.pas
fi
"$PASBUILD" "$GOAL" --compiler "$COMPILER" "$@"
for programma in pspd/target/pspd motore/target/TestRunner examples/bottega/target/bottega; do
  [ -f "$programma" ] && command -v readelf > /dev/null || continue
  # sqlite3: i dati; gd e turbojpeg: la riduzione delle immagini. I nomi veri hanno la versione
  # (libsqlite3.so.0, libgd.so.3, libturbojpeg.so.0)
  for libreria in sqlite3:sqlite-devel,libsqlite3-dev gd:gd-devel,libgd-dev turbojpeg:turbojpeg-devel,libturbojpeg0-dev; do
    if readelf -d "$programma" | grep -q "lib${libreria%%:*}\\.so\\]"; then
      echo "ERRORE: $programma chiede lib${libreria%%:*}.so senza versione: manca il pacchetto di sviluppo" \
           "(${libreria#*:}) o sta in una cartella che build.sh non conosce (LIBRARY_PATH)" >&2
      exit 1
    fi
  done
done
