#!/bin/sh
# Avvia la bottega con il programma compilato da ./build.sh. Uso: avvia.sh [PORTA] [altre opzioni]
# La base SQLite sta fuori dal sito; PSP_BOTTEGA_DB sceglie un altro file, BOTTEGA un altro programma.
HERE="$(cd "$(dirname "$0")" && pwd)"
BOTTEGA="${BOTTEGA:-$HOME/.cache/psp/build/main/bottega}"
DBFILE="${PSP_BOTTEGA_DB:-$HOME/.cache/psp/bottega/bottega.sqlite}"
PORT="${1:-8080}"
[ $# -gt 0 ] && shift
mkdir -p "$(dirname "$DBFILE")"
exec "$BOTTEGA" --root="$HERE/www" --views="$HERE/src/views" --port="$PORT" --db=bottega="$DBFILE" "$@"
