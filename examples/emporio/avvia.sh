#!/bin/sh
# Avvia l'emporio con il pspd compilato da ./build.sh. Uso: avvia.sh [PORTA] [altre opzioni di pspd]
# La base SQLite sta fuori dal sito; PSP_EMPORIO_DB sceglie un altro file, PSPD un altro programma.
HERE="$(cd "$(dirname "$0")" && pwd)"
PSPD="${PSPD:-$HOME/.cache/psp/build/main/pspd}"
DBFILE="${PSP_EMPORIO_DB:-$HOME/.cache/psp/emporio/emporio.sqlite}"
PORT="${1:-8080}"
[ $# -gt 0 ] && shift
mkdir -p "$(dirname "$DBFILE")"
exec "$PSPD" --root="$HERE/www" --port="$PORT" --db=emporio="$DBFILE" ${PSP_PUBLIC_URL:+--public-url="$PSP_PUBLIC_URL"} "$@"
