#!/bin/sh
# Avvia il sito compilato da ./build.sh. Uso: avvia.sh [PORTA] [altre opzioni, per esempio --dev]
# La base SQLite sta fuori dal sito; SCHELETRO_DB sceglie un altro file, SCHELETRO un altro programma.
HERE="$(cd "$(dirname "$0")" && pwd)"
SCHELETRO="${SCHELETRO:-$HOME/.cache/psp/build/blaise-scheletro/scheletro}"
DBFILE="${SCHELETRO_DB:-$HOME/.cache/psp/scheletro/scheletro.sqlite}"
PORT="${1:-8080}"
[ $# -gt 0 ] && shift
mkdir -p "$(dirname "$DBFILE")"
exec "$SCHELETRO" --root="$HERE/www" --views="$HERE/src/views" --port="$PORT" --db=scheletro="$DBFILE" "$@"
