#!/bin/bash
# Compila la bottega per Blaise: prima il generatore (tools/pspbeans), che dalla sezione
# published dei modelli scrive bottegabeans.pas, poi il programma, e il programma delle regole.
# Risultato: ~/.cache/psp/build/blaise-bottega/bottega (o $PSP_BUILD).
set -e
HERE="$(cd "$(dirname "$0")" && pwd)"
RADICE="$HERE/../../.."
TOOLS="${PSP_TOOLS:-$HOME/.cache/psp}"
"$RADICE/toolchain.sh" > /dev/null
COMPILER="$TOOLS/blaise/src/compiler/target/blaise"
# i driver delle basi di dati sono nella libreria basedb, un progetto a sé: toolchain.sh la mette lì
BASEDB="${BASEDB_SRC:-$TOOLS/basedb}/src/main/pascal"
OUT="${PSP_BUILD:-$HOME/.cache/psp/build/blaise-bottega}"
mkdir -p "$OUT/generated"
export LIBRARY_PATH="/usr/lib64:/usr/lib/x86_64-linux-gnu${LIBRARY_PATH:+:$LIBRARY_PATH}"
"$COMPILER" --source "$RADICE/tools/pspbeans/src/main/pascal/pspbeans.pas" --output "$OUT/pspbeans" --unit-path "$RADICE/motore/src/main/pascal" --unit-path "$BASEDB"
"$OUT/pspbeans" --unit=bottegabeans --output="$OUT/generated/bottegabeans.pas" "$HERE"/src/models/*.pas
"$COMPILER" --source "$HERE/src/bottega.pas" --output "$OUT/bottega" \
  --unit-path "$RADICE/motore/src/main/pascal" --unit-path "$BASEDB" --unit-path "$HERE/src" --unit-path "$HERE/src/models" \
  --unit-path "$HERE/src/dao" --unit-path "$HERE/src/controllers" --unit-path "$HERE/src/controllers/admin" --unit-path "$OUT/generated"
# le regole del sito con ingressi fissati: confronta.sh vuole la stessa uscita dalla versione per Free Pascal
"$COMPILER" --source "$HERE/src/regole.pas" --output "$OUT/regole" \
  --unit-path "$RADICE/motore/src/main/pascal" --unit-path "$BASEDB" --unit-path "$HERE/src/models"
echo "build: $OUT"
