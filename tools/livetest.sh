#!/bin/sh
# Lancia le prove dal vivo scritte in Pascal (modulo testclient) di un sito e pretende che siano girate
# davvero: l'ultima riga dev'essere «ALL OK (N checks)» con le N verifiche attese. Senza questo
# controllo un programma di prova che le salta (manca LIVETEST=1) uscirebbe con 0, verde senza aver
# provato nulla; e una verifica tolta per sbaglio non si noterebbe.
# Uso: tools/livetest.sh PROGRAMMA VERIFICHE [opzioni del programma]
#   tools/livetest.sh examples/scheletro/target/TestRunner 9
#   tools/livetest.sh pspd/target/TestRunner 57 --suite TEmporioLiveTests     (una classe sola)
set -u
PROGRAM=${1:?manca il programma delle prove (un TestRunner)}
CHECKS=${2:?manca il numero di verifiche attese}
shift 2
[ -x "$PROGRAM" ] || { echo "manca $PROGRAM: prima ./build.sh" >&2; exit 2; }
OUTPUT=$(cd "$(dirname "$PROGRAM")" && LIVETEST=1 "./$(basename "$PROGRAM")" "$@" 2>&1)
STATUS=$?
printf '%s\n' "$OUTPUT"
LAST=$(printf '%s\n' "$OUTPUT" | tail -n 1)
if [ "$STATUS" != 0 ]; then exit "$STATUS"; fi
if [ "$LAST" != "ALL OK ($CHECKS checks)" ]; then
  echo "ERRORE: attesa l'ultima riga «ALL OK ($CHECKS checks)», trovata «$LAST»" >&2
  exit 1
fi
