#!/bin/sh
# Lancia le prove dal vivo scritte in Pascal (modulo testclient) di un sito e pretende che siano girate
# davvero: l'ultima riga dev'essere «ALL OK (N checks)» con le N verifiche attese. Senza questo
# controllo un programma di prova che le salta (manca LIVETEST=1) uscirebbe con 0, verde senza aver
# provato nulla; e una verifica tolta per sbaglio non si noterebbe.
# Uso: tools/livetest.sh PROGRAMMA VERIFICHE [opzioni del programma]
#   tools/livetest.sh examples/scheletro/target/TestRunner 10
#   tools/livetest.sh pspd/target/TestRunner 57 --suite TEmporioLiveTests     (una classe sola)
# VERIFICHE può essere «N+M»: N sempre, e M in più per ognuno dei server delle basi di dati dati
# nell'ambiente (PSP_TEST_PG, PSP_TEST_MYSQL, PSP_TEST_MYSQL8), come fa tools/snapshot.sh.
set -u
PROGRAM=${1:?manca il programma delle prove (un TestRunner)}
CHECKS=${2:?manca il numero di verifiche attese}
shift 2
case "$CHECKS" in
  *+*)
    PER_SERVER=${CHECKS#*+}
    CHECKS=${CHECKS%%+*}
    for variable in PSP_TEST_PG PSP_TEST_MYSQL PSP_TEST_MYSQL8; do
      eval "address=\${$variable:-}"
      [ -n "$address" ] && CHECKS=$((CHECKS + PER_SERVER))
    done;;
esac
[ -x "$PROGRAM" ] || { echo "manca $PROGRAM: prima ./build.sh" >&2; exit 2; }
OUTPUT=$(cd "$(dirname "$PROGRAM")" && LIVETEST=1 "./$(basename "$PROGRAM")" "$@" 2>&1)
STATUS=$?
printf '%s\n' "$OUTPUT"
# Lo storico delle verifiche di memoria: ogni riga «(da N a M kB)», passata o fallita, va in un file
# fuori dal repository con data, commit, esito e crescita. Serve a giudicare nel tempo una verifica
# che cade ogni tanto (quella dei caricamenti: una volta su quaranta). PSP_MEMORY_LOG cambia il file;
# vuota, non si scrive nulla.
MEMORY_LOG=${PSP_MEMORY_LOG-$HOME/.cache/psp/memory-checks.log}
if [ -n "$MEMORY_LOG" ] && [ -d "$(dirname "$MEMORY_LOG")" ]; then
  COMMIT=$(git -C "$(dirname "$0")/.." rev-parse --short HEAD 2>/dev/null || echo "?")
  [ -z "$(git -C "$(dirname "$0")/.." status --porcelain --untracked-files=no 2>/dev/null)" ] || COMMIT="$COMMIT+"
  printf '%s\n' "$OUTPUT" | sed -n 's/^\(ok\|FAIL\) *\(.*(da \([0-9]*\) a \([0-9]*\) kB).*\)$/\1\t\3\t\4\t\2/p' |
    while IFS="$(printf '\t')" read -r RESULT BEFORE AFTER TITLE; do
      printf '%s\t%s\t%s\t%s\t%s\t%s\n' "$(date '+%Y-%m-%d %H:%M:%S')" "$COMMIT" "$RESULT" "$((AFTER - BEFORE))" "$BEFORE" "$TITLE"
    done >> "$MEMORY_LOG"
fi
LAST=$(printf '%s\n' "$OUTPUT" | tail -n 1)
if [ "$STATUS" != 0 ]; then exit "$STATUS"; fi
if [ "$LAST" != "ALL OK ($CHECKS checks)" ]; then
  echo "ERRORE: attesa l'ultima riga «ALL OK ($CHECKS checks)», trovata «$LAST»" >&2
  exit 1
fi
