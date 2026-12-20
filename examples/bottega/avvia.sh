#!/bin/sh
# Avvia la bottega con il programma compilato da «./build.sh» nella radice del repository (examples/bottega/target/bottega). Uso: avvia.sh [PORTA] [altre opzioni]
# Area /admin: la prima volta l'ambiente deve dare BOTTEGA_ADMIN (nome) e BOTTEGA_ADMIN_PASSWORD (almeno 10
# caratteri): con quelli nasce il primo amministratore, che poi crea gli altri utenti da /admin/utenti; dopo
# le due variabili non servono più. Parola dimenticata: un avvio con BOTTEGA_ADMIN_RESET=1 e le due variabili
# ricrea quell'amministratore con quella parola (poi va tolta). Le foto caricate vanno in PSP_BOTTEGA_UPLOADS.
# PSP_PUBLIC_URL (https://negozio.example) dice al sito come si chiama da fuori: indirizzi ufficiali, sitemap.
# La base SQLite sta fuori dal sito; PSP_BOTTEGA_DB sceglie un altro file, BOTTEGA un altro programma.
HERE="$(cd "$(dirname "$0")" && pwd)"
BOTTEGA="${BOTTEGA:-$HERE/target/bottega}"
DBFILE="${PSP_BOTTEGA_DB:-$HOME/.cache/psp/bottega/bottega.sqlite}"
PORT="${1:-8080}"
[ $# -gt 0 ] && shift
UPLOADS="${PSP_BOTTEGA_UPLOADS:-$HOME/.cache/psp/bottega/caricati}"
mkdir -p "$(dirname "$DBFILE")" "$UPLOADS"
exec "$BOTTEGA" --root="$HERE/www" --views="$HERE/views" --context="$HERE/context.xml" --port="$PORT" --db=bottega="$DBFILE" --uploads="$UPLOADS" ${PSP_PUBLIC_URL:+--public-url="$PSP_PUBLIC_URL"} "$@"