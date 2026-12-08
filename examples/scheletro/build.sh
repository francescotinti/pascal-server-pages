#!/bin/sh
# Compila il sito in un solo programma. Dentro il repository di Pascal Server Pages funziona così com'è;
# copiato altrove, PSP_SRC dice dove sta la cartella src/ del motore.
#
#   PSP_SRC           cartella src/ di Pascal Server Pages (default ../../src)
#   PASCALSCRIPT_SRC  cartella Source di Pascal Script (default ~/.cache/psp/pascalscript/Source:
#                     la scarica «./build.sh --fetch» del motore)
#   PSP_BUILD         cartella dei prodotti (default ~/.cache/psp/build/scheletro)
set -eu
HERE=$(cd "$(dirname "$0")" && pwd)
PSP=${PSP_SRC:-$HERE/../../src}
PS=${PASCALSCRIPT_SRC:-$HOME/.cache/psp/pascalscript/Source}
OUT=${PSP_BUILD:-$HOME/.cache/psp/build/scheletro}
if [ ! -f "$PSP/pspdmain.pas" ]; then echo "motore non trovato in $PSP: impostare PSP_SRC" >&2; exit 1; fi
if [ ! -f "$PS/uPSCompiler.pas" ]; then echo "Pascal Script non trovato in $PS: eseguire ./build.sh --fetch del motore" >&2; exit 1; fi
mkdir -p "$OUT"
if ! fpc -Fu"$PS" -Fi"$PS" -Fu"$PSP" -Fu"$PSP/fpc-webp" -Fi"$PSP/fpc-webp" \
    -Fu"$HERE/src" -Fu"$HERE/src/models" -Fu"$HERE/src/dao" -Fu"$HERE/src/controllers" \
    -FU"$OUT" -FE"$OUT" -O2 -gl -vew "$HERE/src/scheletro.pas" > "$OUT/fpc.log" 2>&1; then
  grep -E 'Error|Fatal' "$OUT/fpc.log" >&2
  exit 1
fi
echo "build: $OUT/scheletro"
