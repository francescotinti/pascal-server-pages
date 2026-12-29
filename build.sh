#!/bin/sh
# Compila e prova tutto il progetto con PasBuild: il motore (con i suoi test), pspd, il generatore pspbeans
# e i siti d'esempio (negozio, scheletro, starter, bottega).
# Uso: ./build.sh [goal di PasBuild, default: test] [altre opzioni di PasBuild, per esempio -m pspd]
# Il goal può essere anche quello di un plugin (plugins/): generate, livetest, snapshot. Questo script
# aggiunge a PasBuild ciò che PasBuild non fa: prepara gli strumenti alle versioni fissate, dice dove
# stanno compilatore e librerie, genera i sorgenti prima di compilare, e alla fine controlla i programmi.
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
# Gli oggetti dei siti: PasBuild non ha un passo che generi sorgenti prima di compilare, lo fa il plugin
# «generate» (plugins/pasbuild-generate; che cosa genera è in pasbuild-plugins.properties), a ogni build.
export PASBUILD_COMPILER="$COMPILER"
# le prove dal vivo e le risposte registrate non compilano: provano ciò che c'è in target/
case "$GOAL" in livetest|snapshot) exec "$PASBUILD" "$GOAL" "$@";; esac
if [ "$GOAL" != clean ] && [ "$GOAL" != generate ]; then
  "$PASBUILD" generate --compiler "$COMPILER" > "$HERE/tools/pspbeans/generatore.log" 2>&1 || {
    tail -20 "$HERE/tools/pspbeans/generatore.log" >&2; echo "ERRORE: gli oggetti dei siti non si generano (pasbuild generate)" >&2; exit 1; }
fi
"$PASBUILD" "$GOAL" --compiler "$COMPILER" "$@"
# Un nome che nessuna libreria risolve: il programma non partirebbe. Con Blaise 0.17.0 può capitare dopo
# una ricompilazione a pezzi (una classe che lascia senza corpo un metodo «abstract» ereditato da un'altra
# unità): si rimedia rifacendo tutto.
for programma in pspd/target/pspd tools/pspbeans/target/pspbeans examples/negozio/target/negozio \
    examples/scheletro/target/scheletro examples/starter/target/starter examples/bottega/target/bottega; do
  [ -f "$programma" ] && command -v ldd > /dev/null || continue
  # solo i nomi che mancano al programma: una libreria precaricata sulla macchina può averne di suoi
  if ldd -r "$programma" 2>&1 | grep 'undefined symbol' | grep -qF "($programma)"; then
    echo "ERRORE: $programma non partirebbe: $(ldd -r "$programma" 2>&1 | grep 'undefined symbol' | grep -m1 -F "($programma)")." \
         "Rifare tutto: ./build.sh clean && ./build.sh" >&2
    exit 1
  fi
done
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
