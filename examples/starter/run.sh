#!/bin/sh
# Avvia il sito compilato. Uso: run.sh [PORTA] [altre opzioni, per esempio --dev]
HERE="$(cd "$(dirname "$0")" && pwd)"
PORT="${1:-8080}"
[ $# -gt 0 ] && shift
exec "$HERE/target/starter" --root="$HERE/www" --context="$HERE/context.xml" --port="$PORT" "$@"
