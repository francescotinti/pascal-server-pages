#!/bin/bash
# Avvia il sito su una base nuova e controlla che faccia ciò che deve. Ultima riga attesa: TUTTO OK.
HERE="$(cd "$(dirname "$0")" && pwd)"
SCHELETRO="${SCHELETRO:-$HOME/.cache/psp/build/blaise-scheletro/scheletro}"
PORTA="${PORTA:-8195}"
DIR="$HOME/.cache/psp/scheletro/prova-$$"
mkdir -p "$DIR"
"$SCHELETRO" --root="$HERE/www" --views="$HERE/src/views" --port="$PORTA" --db=scheletro="$DIR/base.sqlite" --quiet 2>/dev/null &
SERVER=$!
trap 'kill -TERM $SERVER 2>/dev/null; wait $SERVER 2>/dev/null; rm -rf "$DIR"' EXIT
U="http://127.0.0.1:$PORTA"; BISCOTTI="$DIR/biscotti"; ERRORI=0
for tentativo in 1 2 3 4 5 6 7 8 9 10; do curl -s -o /dev/null "$U/stile.css" && break; sleep 0.5; done
ok() { if eval "$2"; then echo "ok   $1"; else echo "FAIL $1"; ERRORI=$((ERRORI + 1)); fi; }
pagina() { curl -s -b "$BISCOTTI" -c "$BISCOTTI" "$U/$1"; }
stato() { curl -s -o /dev/null -w '%{http_code}' -b "$BISCOTTI" -c "$BISCOTTI" "$U/$1"; }
# invia un modulo: invia INDIRIZZO campo=valore ...   (il token si aggiunge da sé)
invia() { local percorso="$1"; shift; local campi=(); for campo in "$@"; do campi+=(--data-urlencode "$campo"); done
  curl -s -o "$DIR/risposta" -w '%{http_code} %{redirect_url}' -b "$BISCOTTI" -c "$BISCOTTI" --data-urlencode "token=$TOKEN" "${campi[@]}" "$U/$percorso"; }

ok "home: elenco vuoto" 'pagina "" | grep -q "Ancora nessun appunto"'
TOKEN="$(pagina "" | grep -o 'name="token" value="[0-9a-f]*"' | head -1 | cut -d'"' -f4)"
ok "modulo senza token: 403" '[ "$(curl -s -o /dev/null -w "%{http_code}" -b "$BISCOTTI" -c "$BISCOTTI" -d titolo=Intruso "$U/")" = 403 ]'
ok "titolo mancante: rifiutato, il testo resta nel modulo" '[ "$(invia "" titolo= testo="da non perdere" | cut -d" " -f1)" = 200 ] && grep -q "Scrivi un titolo" "$DIR/risposta" && grep -q "da non perdere" "$DIR/risposta"'
ok "appunto salvato: si va alla sua pagina" '[ "$(invia "" titolo="Latte & <pane>" testo="Domani mattina")" = "302 $U/nota/1" ]'
ok "pagina dell appunto: avviso una volta, testo protetto" 'R="$(pagina nota/1)"; echo "$R" | grep -q "Appunto salvato" && echo "$R" | grep -q "Latte &amp; &lt;pane&gt;" && echo "$R" | grep -q "Domani mattina" && ! pagina nota/1 | grep -q "Appunto salvato"'
ok "home: l appunto è in elenco" 'pagina "" | grep -q "href=\"nota/1\">Latte &amp; &lt;pane&gt;</a>"'
ok "appunto che non c è: 404 con la sua pagina" '[ "$(stato nota/99)" = 404 ] && pagina nota/99 | grep -q "Pagina non trovata"'
ok "le viste non si possono chiedere" '[ "$(stato home.psp)" = 404 ] && [ "$(stato global.psp)" = 404 ] && [ "$(stato stile.css)" = 200 ]'
ok "appunto tolto" '[ "$(invia nota/1)" = "302 $U/" ] && pagina "" | grep -q "Appunto tolto" && [ "$(stato nota/1)" = 404 ]'

if [ $ERRORI = 0 ]; then echo "TUTTO OK"; else echo "$ERRORI ERRORI"; fi
exit $ERRORI
