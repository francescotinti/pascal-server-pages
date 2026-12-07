#!/bin/sh
# Compila pspd e i test. I prodotti vanno fuori dal progetto (default ~/.cache/psp/build/main).
#   PASCALSCRIPT_SRC  cartella Source di Pascal Script (clone con patches/ applicate)
#   PSP_BUILD         cartella di build
set -eu
HERE=$(cd "$(dirname "$0")" && pwd)
PS=${PASCALSCRIPT_SRC:-$HOME/.cache/psp/pascalscript/Source}
OUT=${PSP_BUILD:-$HOME/.cache/psp/build/main}
mkdir -p "$OUT"
for prog in "$HERE/src/pspd.pas" "$HERE/tests/psptests.pas"; do
  if ! fpc -Fu"$PS" -Fi"$PS" -Fu"$HERE/src" -FU"$OUT" -FE"$OUT" -O2 -gl -vew "$prog" > "$OUT/fpc.log" 2>&1; then
    grep -E 'Error|Fatal' "$OUT/fpc.log" >&2
    exit 1
  fi
  grep -E '/(src|tests)/[a-z]+\.pas\(' "$OUT/fpc.log" || true
  grep -E '^psp[a-z]*\.pas\(.*(Warning|Note)' "$OUT/fpc.log" || true
done
echo "build: $OUT"
