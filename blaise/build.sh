#!/bin/sh
# Compila e prova la versione per Blaise con PasBuild. Uso: ./build.sh [goal di PasBuild, default: test]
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
"$TOOLS/pasbuild/bin/pasbuild" "${1:-test}" --compiler "$TOOLS/blaise/src/compiler/target/blaise"
for programma in target/pspd target/TestRunner; do
  if [ -f "$programma" ] && command -v readelf > /dev/null \
     && readelf -d "$programma" | grep -q 'libsqlite3\.so\]'; then
    echo "ERRORE: $programma chiede libsqlite3.so senza versione: manca il pacchetto di sviluppo di SQLite" \
         "(sqlite-devel, libsqlite3-dev) o sta in una cartella che build.sh non conosce (LIBRARY_PATH)" >&2
    exit 1
  fi
  # lo stesso per libgd (la riduzione delle immagini): il nome vero è libgd.so.3
  if [ -f "$programma" ] && command -v readelf > /dev/null \
     && readelf -d "$programma" | grep -q 'libgd\.so\]'; then
    echo "ERRORE: $programma chiede libgd.so senza versione: manca il pacchetto di sviluppo di libgd" \
         "(gd-devel, libgd-dev) o sta in una cartella che build.sh non conosce (LIBRARY_PATH)" >&2
    exit 1
  fi
done
