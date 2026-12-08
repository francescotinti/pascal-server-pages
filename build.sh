#!/bin/sh
# Compila pspd, pspfcgi e i test. I prodotti vanno fuori dal progetto (default ~/.cache/psp/build/main).
#
#   ./build.sh            compila; Pascal Script deve già essere al suo posto
#   ./build.sh --fetch    prima scarica Pascal Script, se manca, al commit di pascalscript.version
#                         e applica la patch
#
#   PASCALSCRIPT_SRC  cartella Source di Pascal Script (default ~/.cache/psp/pascalscript/Source)
#   PSP_BUILD         cartella di build
#   PSP_HEAPTRC=1     heaptrc al posto di cmem, per cercare perdite (usare una PSP_BUILD a parte)
set -eu
HERE=$(cd "$(dirname "$0")" && pwd)
PS=${PASCALSCRIPT_SRC:-$HOME/.cache/psp/pascalscript/Source}
OUT=${PSP_BUILD:-$HOME/.cache/psp/build/main}

if [ "${1:-}" = "--fetch" ]; then
  . "$HERE/pascalscript.version"
  CLONE=$(dirname "$PS")
  if [ -d "$PS" ]; then
    echo "Pascal Script già presente: $PS"
  else
    git clone --quiet "$PASCALSCRIPT_REPO" "$CLONE"
    git -C "$CLONE" -c advice.detachedHead=false checkout --quiet "$PASCALSCRIPT_COMMIT"
    if [ -n "$PASCALSCRIPT_PATCH" ]; then
      git -C "$CLONE" apply "$HERE/$PASCALSCRIPT_PATCH"
    fi
    echo "Pascal Script: $CLONE al commit $PASCALSCRIPT_COMMIT"
  fi
elif [ -n "${1:-}" ]; then
  echo "Uso: ./build.sh [--fetch]" >&2
  exit 2
fi
if [ ! -f "$PS/uPSCompiler.pas" ]; then
  echo "Pascal Script non trovato in $PS: eseguire ./build.sh --fetch" >&2
  exit 1
fi

mkdir -p "$OUT"
EXTRA=
if [ "${PSP_HEAPTRC:-}" = 1 ]; then EXTRA="-gh -dPSP_HEAPTRC"; fi
for prog in "$HERE/src/pspd.pas" "$HERE/src/pspfcgi.pas" "$HERE/tests/psptests.pas" "$HERE/examples/negozio/negozio.pas" "$HERE/examples/negozio/negoziofcgi.pas" "$HERE/examples/bottega/src/bottega.pas"; do
  if ! fpc -Fu"$PS" -Fi"$PS" -Fu"$HERE/src" -Fu"$HERE/src/fpc-webp" -Fi"$HERE/src/fpc-webp" -Fu"$HERE/examples/bottega/src" -Fu"$HERE/examples/bottega/src/models" -Fu"$HERE/examples/bottega/src/dao" -Fu"$HERE/examples/bottega/src/controllers" -Fu"$HERE/examples/bottega/src/controllers/admin" -FU"$OUT" -FE"$OUT" -O2 -gl -vew $EXTRA "$prog" > "$OUT/fpc.log" 2>&1; then
    grep -E 'Error|Fatal' "$OUT/fpc.log" >&2
    exit 1
  fi
  grep -E '/(src|tests)/[a-z]+\.pas\(' "$OUT/fpc.log" || true
  grep -E '^psp[a-z]*\.pas\(.*(Warning|Note)' "$OUT/fpc.log" || true
done
echo "build: $OUT"
