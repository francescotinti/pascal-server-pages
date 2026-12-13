#!/bin/bash
# Compila l'officina per Blaise: prima il generatore (tools/pspbeans), che dalla sezione
# published dei modelli (gli oggetti delle viste) e dei controller (le azioni di AddAction) scrive
# officinabeans.pas, poi il programma.
# Risultato: ~/.cache/psp/build/blaise-officina/officina (o $PSP_BUILD).
set -e
HERE="$(cd "$(dirname "$0")" && pwd)"
RADICE="$HERE/../../.."
TOOLS="${PSP_TOOLS:-$HOME/.cache/psp}"
"$RADICE/toolchain.sh" > /dev/null
COMPILER="$TOOLS/blaise/src/compiler/target/blaise"
# i driver delle basi di dati sono nella libreria basedb, un progetto a sé: toolchain.sh la mette lì
BASEDB="${BASEDB_SRC:-$TOOLS/basedb}/src/main/pascal"
OUT="${PSP_BUILD:-$HOME/.cache/psp/build/blaise-officina}"
mkdir -p "$OUT/generated"
export LIBRARY_PATH="/usr/lib64:/usr/lib/x86_64-linux-gnu${LIBRARY_PATH:+:$LIBRARY_PATH}"
"$COMPILER" --source "$RADICE/tools/pspbeans/src/main/pascal/pspbeans.pas" --output "$OUT/pspbeans" --unit-path "$RADICE/motore/src/main/pascal" --unit-path "$BASEDB"
"$OUT/pspbeans" --unit=officinabeans --output="$OUT/generated/officinabeans.pas" "$HERE"/src/models/*.pas \
  "$HERE"/src/controllers/*.pas "$HERE"/src/controllers/admin/*.pas
"$COMPILER" --source "$HERE/src/officina.pas" --output "$OUT/officina" \
  --unit-path "$RADICE/motore/src/main/pascal" --unit-path "$BASEDB" --unit-path "$HERE/src" --unit-path "$HERE/src/models" \
  --unit-path "$HERE/src/dao" --unit-path "$HERE/src/controllers" --unit-path "$HERE/src/controllers/admin" --unit-path "$OUT/generated"
echo "build: $OUT"
