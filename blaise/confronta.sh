#!/bin/bash
# Stessa pagina, stesso risultato: avvia il server per Free Pascal e quello per Blaise sulle pagine
# di tests/pagine e pretende da tutti e due lo stesso stato, le stesse intestazioni che contano
# e lo stesso corpo, byte per byte. Di una pagina che fallisce si confrontano stato, file,
# riga, colonna e tipo dell'errore (il testo del messaggio è di ciascun interprete).
# Ultima riga attesa: TUTTO OK.
HERE="$(cd "$(dirname "$0")" && pwd)"
PAGINE="$HERE/../tests/pagine"
PSPD_FPC="${PSPD:-$HOME/.cache/psp/build/main/pspd}"
PSPD_BLAISE="${PSPD_BLAISE:-$HERE/target/pspd}"
PORTA_FPC="${PORTA_FPC:-8197}"
PORTA_BLAISE="${PORTA_BLAISE:-8196}"
LAVORO="$(mktemp -d "${TMPDIR:-/tmp}/psp-confronta.XXXXXX")"
for programma in "$PSPD_FPC" "$PSPD_BLAISE"; do
  [ -x "$programma" ] || { echo "manca $programma"; exit 2; }
done
"$PSPD_FPC" --root="$PAGINE" --port="$PORTA_FPC" --dev > "$LAVORO/fpc.log" 2>&1 &
SERVER_FPC=$!
"$PSPD_BLAISE" --root="$PAGINE" --port="$PORTA_BLAISE" --dev --quiet > "$LAVORO/blaise.log" 2>&1 &
SERVER_BLAISE=$!
trap 'kill -TERM $SERVER_FPC $SERVER_BLAISE 2>/dev/null; wait $SERVER_FPC $SERVER_BLAISE 2>/dev/null; rm -rf "$LAVORO"' EXIT
for porta in $PORTA_FPC $PORTA_BLAISE; do
  for tentativo in $(seq 20); do curl -s -o /dev/null "http://127.0.0.1:$porta/stile.css" && break; sleep 0.3; done
done

ERRORI=0
# Scrive in $LAVORO/$1.txt ciò che si confronta della risposta di un server.
chiedi() {
  local nome="$1" porta="$2" indirizzo="$3" stato
  shift 3
  stato=$(curl -s --path-as-is -H 'X-Chiesto: intestazione chiesta' -D "$LAVORO/$nome.head" -o "$LAVORO/$nome.body" \
    -w '%{http_code}' "$@" "http://127.0.0.1:$porta/$indirizzo")
  {
    echo "stato: $stato"
    # di una scadenza si confronta il giorno: i secondi cambiano fra una richiesta e l'altra
    grep -i -E '^(content-type|location|x-prova|set-cookie|cache-control|allow):' "$LAVORO/$nome.head" | tr -d '\r' \
      | tr 'A-Z' 'a-z' | sed -E 's/ [0-9]{2}:[0-9]{2}:[0-9]{2} gmt/ ora gmt/' | sort
    if [ "$stato" = 500 ]; then
      grep -o -E '<pre>[^(<]*\([0-9]+,[0-9]+\): errore di [a-z]+' "$LAVORO/$nome.body" || cat "$LAVORO/$nome.body"
    else
      cat "$LAVORO/$nome.body"
    fi
  } > "$LAVORO/$nome.txt"
}
# confronta INDIRIZZO [opzioni di curl...]
confronta() {
  chiedi fpc "$PORTA_FPC" "$@"
  chiedi blaise "$PORTA_BLAISE" "$@"
  # due errori uguali non sono un successo: un 500 va bene solo dove è voluto
  if grep -q '^stato: 500' "$LAVORO/fpc.txt" && [[ "$1" != errore-* && "$1" != cookie-rifiutato.psp ]]; then
    echo "FAIL $1: 500 non voluto"; sed -n 2,4p "$LAVORO/fpc.txt" | sed 's/^/     /'; ERRORI=$((ERRORI + 1))
  elif cmp -s "$LAVORO/fpc.txt" "$LAVORO/blaise.txt"; then
    echo "ok   $1${2:+ [$2 …]} ($(head -1 "$LAVORO/fpc.txt"))"
  else
    echo "FAIL $1"
    diff "$LAVORO/fpc.txt" "$LAVORO/blaise.txt" | head -20 | sed 's/^/     /'
    ERRORI=$((ERRORI + 1))
  fi
}

for pagina in costrutti.psp stringhe.psp numeri.psp array.psp booleani.psp prova-try.psp date.psp include.psp \
    'oggetti.psp?nome=Ada&testo=a%20b%26c+d%C3%A8' stato.psp rimanda.psp rimanda-per-sempre.psp finisce.psp \
    errore-compilazione.psp errore-esecuzione.psp errore-incluso.psp errore-traduzione.psp \
    stile.css manca.psp before.psp parti/testa.inc _riservata/segreta.psp ../psptests.pas; do
  confronta "$pagina"
done

# moduli inviati, cookie, metodi
confronta 'modulo.psp?nome=query&colore=rosso&colore=verde'
confronta 'modulo.psp?nome=query&colore=rosso&colore=verde' -d 'nome=Ada+Lovelace&citta=Londra&scelta=uno&scelta=due&scelta=tre&testo=a%26b%3Dc+%C3%A8+%3Cb%3E'
confronta modulo.psp -d 'scelta=sola&vuoto=&senzauguale'
confronta modulo.psp -d ''
confronta cookie.psp
confronta cookie.psp -H 'Cookie: gusto=limone; altro=x=y'
confronta cookie-rifiutato.psp
confronta senza-cache.psp
confronta stile.css -d 'a=1'
confronta costrutti.psp -X DELETE
confronta stile.css -X DELETE

if [ $ERRORI = 0 ]; then echo "TUTTO OK"; else echo "$ERRORI DIFFERENZE"; fi
exit $ERRORI
