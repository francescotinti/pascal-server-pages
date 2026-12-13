#!/bin/bash
# Compila l'esempio «negozio» per Blaise: prima il generatore (tools/pspbeans), che dalla sezione
# published delle classi di carrello.pas scrive negoziobeans.pas, poi il programma.
# Risultato: ~/.cache/psp/build/blaise-negozio/negozio (o $PSP_BUILD).
set -e
HERE="$(cd "$(dirname "$0")" && pwd)"
RADICE="$HERE/../../.."
TOOLS="${PSP_TOOLS:-$HOME/.cache/psp}"
"$RADICE/toolchain.sh" > /dev/null
COMPILER="$TOOLS/blaise/src/compiler/target/blaise"
# i driver delle basi di dati sono nella libreria basedb, un progetto a sé: toolchain.sh la mette lì
BASEDB="${BASEDB_SRC:-$TOOLS/basedb}/src/main/pascal"
OUT="${PSP_BUILD:-$HOME/.cache/psp/build/blaise-negozio}"
mkdir -p "$OUT/generated"
export LIBRARY_PATH="/usr/lib64:/usr/lib/x86_64-linux-gnu${LIBRARY_PATH:+:$LIBRARY_PATH}"
"$COMPILER" --source "$RADICE/tools/pspbeans/src/main/pascal/pspbeans.pas" --output "$OUT/pspbeans" --unit-path "$RADICE/motore/src/main/pascal" --unit-path "$BASEDB"
"$OUT/pspbeans" --unit=negoziobeans --output="$OUT/generated/negoziobeans.pas" "$HERE/carrello.pas"
"$COMPILER" --source "$HERE/negozio.pas" --output "$OUT/negozio" \
  --unit-path "$RADICE/motore/src/main/pascal" --unit-path "$BASEDB" --unit-path "$HERE" --unit-path "$OUT/generated"
echo "build: $OUT"
