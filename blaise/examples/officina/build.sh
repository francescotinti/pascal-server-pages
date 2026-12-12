#!/bin/bash
# Compila l'officina per Blaise: prima il generatore (tools/pspbeans), che dalla sezione
# published dei modelli (gli oggetti delle viste) e dei controller (le azioni di AddAction) scrive
# officinabeans.pas, poi il programma.
# Risultato: ~/.cache/psp/build/blaise-officina/officina (o $PSP_BUILD).
set -e
HERE="$(cd "$(dirname "$0")" && pwd)"
BLAISE_DIR="$HERE/../.."
TOOLS="${PSP_TOOLS:-$HOME/.cache/psp}"
"$BLAISE_DIR/toolchain.sh" > /dev/null
COMPILER="$TOOLS/blaise/src/compiler/target/blaise"
OUT="${PSP_BUILD:-$HOME/.cache/psp/build/blaise-officina}"
mkdir -p "$OUT/generated"
export LIBRARY_PATH="/usr/lib64:/usr/lib/x86_64-linux-gnu${LIBRARY_PATH:+:$LIBRARY_PATH}"
"$COMPILER" --source "$BLAISE_DIR/tools/pspbeans.pas" --output "$OUT/pspbeans" --unit-path "$BLAISE_DIR/src/main/pascal"
"$OUT/pspbeans" --unit=officinabeans --output="$OUT/generated/officinabeans.pas" "$HERE"/src/models/*.pas \
  "$HERE"/src/controllers/*.pas "$HERE"/src/controllers/admin/*.pas
"$COMPILER" --source "$HERE/src/officina.pas" --output "$OUT/officina" \
  --unit-path "$BLAISE_DIR/src/main/pascal" --unit-path "$HERE/src" --unit-path "$HERE/src/models" \
  --unit-path "$HERE/src/dao" --unit-path "$HERE/src/controllers" --unit-path "$HERE/src/controllers/admin" --unit-path "$OUT/generated"
echo "build: $OUT"
