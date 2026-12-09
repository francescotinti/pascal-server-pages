#!/bin/bash
# Prestazioni dei due siti d'esempio (emporio, bottega) sui due server (Free Pascal, Blaise): le
# stesse pagine, una prova breve ripetuta e una prova lunga con la memoria misurata lungo la strada.
# I risultati commentati stanno in doc/PRESTAZIONI.md.
#
# Uso: tests/prestazioni.sh [CARTELLA_DEI_RISULTATI]
#   DURATA=600      secondi della prova lunga, per ogni server
#   INSIEME=16      connessioni insieme
#   PORTA=8197      porta usata (un server alla volta; dev'essere libera)
#   SOLO="emporio-blaise ..."   solo alcune delle quattro prove
# Ogni server parte da solo, senza --dev, con una base SQLite nuova in una cartella sua. Servono ab e curl,
# e i programmi compilati: ./build.sh, blaise/build.sh compile, blaise/examples/bottega/build.sh.
set -u
QUI="$(cd "$(dirname "$0")/.." && pwd)"
DURATA="${DURATA:-600}"
INSIEME="${INSIEME:-16}"
PORTA="${PORTA:-8197}"
FETTA=20
RISULTATI="${1:-$HOME/.cache/psp/prestazioni/$(date +%Y%m%d-%H%M%S)}"
mkdir -p "$RISULTATI"
INDIRIZZO="http://127.0.0.1:$PORTA"

if ss -ltn | grep -q ":$PORTA "; then
  echo "la porta $PORTA è occupata" >&2
  exit 2
fi

memoria() { grep VmRSS "/proc/$1/status" | tr -s ' \t' ' ' | cut -d' ' -f2; }

# una misura con ab: stampa «richieste_al_secondo metà_ms 99%_ms non_2xx»
misura() {
  ab -q "$@" 2>&1 | awk '/Requests per second/ {veloce = $4} /Non-2xx/ {errori = $3} /^ +50%/ {meta = $2} /^ +99%/ {coda = $2}
    END {printf "%.0f %s %s %d\n", veloce, meta, coda, errori}'
}

# un visitatore che scrive nella sua sessione finché esiste il file «scrive»: mette nel carrello e toglie
scrittore() {
  local carrello="$1" biscotti="$2/biscotti" token fatte=0 riuscite=0 esito
  token="$(curl -s -b "$biscotti" -c "$biscotti" "$INDIRIZZO/cancelleria/quaderno-cucito-a-mano" \
    | grep -o 'name="token" value="[0-9a-f]*"' | head -1 | cut -d'"' -f4)"
  while [ -e "$2/scrive" ]; do
    for azione in "azione=aggiungi&id=2&quanti=1" "azione=togli&id=2"; do
      esito="$(curl -s -o /dev/null -w '%{http_code}' -b "$biscotti" -c "$biscotti" -d "token=$token&$azione" "$INDIRIZZO/$carrello")"
      fatte=$((fatte + 1))
      [ "$esito" = 302 ] && riuscite=$((riuscite + 1))
    done
    sleep 0.05
  done
  echo "$fatte $riuscite" > "$2/scritture.txt"
}

prova() {
  local nome="$1" carrello="$2" cartella="$RISULTATI/$1"
  shift 2
  mkdir -p "$cartella"
  "$@" --port="$PORTA" --quiet > "$cartella/server.log" 2>&1 &
  local server=$!
  for tentativo in $(seq 50); do curl -s -o /dev/null "$INDIRIZZO/" && break; sleep 0.2; done
  if ! kill -0 "$server" 2>/dev/null; then
    echo "$nome: il server non parte" >&2
    head -3 "$cartella/server.log" >&2
    return
  fi
  local pagine=("" "cancelleria/quaderno-cucito-a-mano" "casa/vaso-in-ceramica" "$carrello")
  echo "$(memoria "$server")" > "$cartella/memoria-avvio.txt"

  # prova breve: tre giri da 5000 richieste per pagina, dopo uno di riscaldamento
  : > "$cartella/breve.tsv"
  for pagina in "${pagine[@]}"; do
    misura -n 2000 -c "$INSIEME" "$INDIRIZZO/$pagina" > /dev/null
    for giro in 1 2 3; do
      echo "/$pagina $(misura -n 5000 -c "$INSIEME" "$INDIRIZZO/$pagina")" >> "$cartella/breve.tsv"
    done
  done

  # prova lunga: le quattro pagine a rotazione, a fette, con un visitatore che scrive nella sua sessione
  : > "$cartella/lunga.tsv"
  touch "$cartella/scrive"
  scrittore "$carrello" "$cartella" &
  local chi_scrive=$! inizio=$SECONDS fetta=0
  while [ $((SECONDS - inizio)) -lt "$DURATA" ]; do
    local pagina="${pagine[$((fetta % 4))]}"
    echo "$((SECONDS - inizio)) /$pagina $(misura -t "$FETTA" -n 100000000 -c "$INSIEME" "$INDIRIZZO/$pagina") $(memoria "$server")" >> "$cartella/lunga.tsv"
    fetta=$((fetta + 1))
  done
  rm -f "$cartella/scrive"
  wait "$chi_scrive"
  echo "$(memoria "$server") $(ls "/proc/$server/task" | wc -l)" > "$cartella/memoria-fine.txt"
  kill -TERM "$server"
  wait "$server" 2>/dev/null
  echo "$nome: fatto"
}

FPC="${PSP_BUILD:-$HOME/.cache/psp/build/main}"
BOTTEGA_BLAISE="$HOME/.cache/psp/build/blaise-bottega/bottega"
EMPORIO="$QUI/examples/emporio"
BOTTEGA="$QUI/examples/bottega"
for nome in ${SOLO:-emporio-fpc emporio-blaise bottega-fpc bottega-blaise}; do
  dati="$RISULTATI/$nome/dati"
  mkdir -p "$dati/caricati"
  case "$nome" in
    emporio-fpc) prova "$nome" carrello.psp "$FPC/pspd" --root="$EMPORIO/www" --db=emporio="$dati/base.sqlite" ;;
    emporio-blaise) prova "$nome" carrello.psp "$QUI/blaise/target/pspd" --root="$EMPORIO/www" --db=emporio="$dati/base.sqlite" ;;
    bottega-fpc) prova "$nome" carrello "$FPC/bottega" --root="$BOTTEGA/www" --views="$BOTTEGA/src/views" --db=bottega="$dati/base.sqlite" --uploads="$dati/caricati" ;;
    bottega-blaise) prova "$nome" carrello "$BOTTEGA_BLAISE" --root="$BOTTEGA/www" --views="$BOTTEGA/src/views" --db=bottega="$dati/base.sqlite" --uploads="$dati/caricati" ;;
    *) echo "prova sconosciuta: $nome" >&2 ;;
  esac
done
echo "risultati: $RISULTATI"
