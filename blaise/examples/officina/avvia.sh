#!/bin/sh
# Avvia l'officina con il programma compilato da ./build.sh. Uso: avvia.sh [PORTA] [altre opzioni]
# Area /admin: la prima volta l'ambiente deve dare OFFICINA_ADMIN (nome) e OFFICINA_ADMIN_PASSWORD (almeno 10
# caratteri): con quelli nasce il primo amministratore, che poi crea gli altri utenti da /admin/utenti; dopo
# le due variabili non servono più. Parola dimenticata: un avvio con OFFICINA_ADMIN_RESET=1 e le due variabili
# ricrea quell'amministratore con quella parola (poi va tolta). Le foto caricate vanno in PSP_OFFICINA_UPLOADS.
# PSP_PUBLIC_URL (https://negozio.example) dice al sito come si chiama da fuori: indirizzi ufficiali, sitemap.
# La base SQLite sta fuori dal sito; PSP_OFFICINA_DB sceglie un altro file, OFFICINA un altro programma.
HERE="$(cd "$(dirname "$0")" && pwd)"
OFFICINA="${OFFICINA:-$HOME/.cache/psp/build/blaise-officina/officina}"
DBFILE="${PSP_OFFICINA_DB:-$HOME/.cache/psp/officina/officina.sqlite}"
PORT="${1:-8080}"
[ $# -gt 0 ] && shift
UPLOADS="${PSP_OFFICINA_UPLOADS:-$HOME/.cache/psp/officina/caricati}"
mkdir -p "$(dirname "$DBFILE")" "$UPLOADS"
exec "$OFFICINA" --root="$HERE/www" --views="$HERE/src/views" --port="$PORT" --db=officina="$DBFILE" --uploads="$UPLOADS" ${PSP_PUBLIC_URL:+--public-url="$PSP_PUBLIC_URL"} "$@"
