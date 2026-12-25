#!/bin/sh
# Le risposte registrate in tests/attese (pspd/src/test/pascal/server.snapshots.pas, era confronta.sh):
# lancia quelle prove e pretende il conto delle verifiche, che dipende da quali server di prova sono
# indicati nell'ambiente: 9 in più per ognuno di PSP_TEST_PG, PSP_TEST_MYSQL e PSP_TEST_MYSQL8, una in
# più con PSP_TEST_REDIS.
# Uso: tools/snapshot.sh VERIFICHE [record]
#   tools/snapshot.sh 207            confronta (207: le verifiche senza server delle basi né Redis)
#   tools/snapshot.sh 207 record     riscrive le attese: poi si legge «git diff tests/attese»
set -u
CHECKS=${1:?manca il numero di verifiche attese senza server delle basi}
MODE=${2:-}
HERE="$(cd "$(dirname "$0")/.." && pwd)"
for variable in PSP_TEST_PG PSP_TEST_MYSQL PSP_TEST_MYSQL8; do
  eval "address=\${$variable:-}"
  [ -n "$address" ] && CHECKS=$((CHECKS + 9))
done
[ -n "${PSP_TEST_REDIS:-}" ] && CHECKS=$((CHECKS + 1))
export SNAPSHOT=1
if [ "$MODE" = record ]; then
  SNAPSHOT_RECORD=1 "$HERE/tools/livetest.sh" "$HERE/pspd/target/TestRunner" "$CHECKS" --suite TSnapshotTests || exit $?
  echo "REGISTRATE in tests/attese"
  exit 0
fi
[ -z "$MODE" ] || { echo "uso: tools/snapshot.sh VERIFICHE [record]" >&2; exit 2; }
unset SNAPSHOT_RECORD
exec "$HERE/tools/livetest.sh" "$HERE/pspd/target/TestRunner" "$CHECKS" --suite TSnapshotTests
