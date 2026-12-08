#!/bin/bash
# Avvia il server per Blaise sul sito d'esempio (../www) e controlla ciò che oggi fa.
# Ultima riga attesa: TUTTO OK.
HERE="$(cd "$(dirname "$0")" && pwd)"
PSPD="${PSPD_BLAISE:-$HERE/target/pspd}"
PORTA="${PORTA:-8196}"
"$PSPD" --root="$HERE/../www" --port="$PORTA" --dev --quiet &
SERVER=$!
trap 'kill -TERM $SERVER 2>/dev/null; wait $SERVER 2>/dev/null' EXIT
U="http://127.0.0.1:$PORTA"; ERRORI=0
for tentativo in 1 2 3 4 5 6 7 8 9 10; do curl -s -o /dev/null "$U/stile.css" && break; sleep 0.3; done
ok() { if eval "$2"; then echo "ok   $1"; else echo "FAIL $1"; ERRORI=$((ERRORI + 1)); fi; }
stato() { curl -s -o /dev/null -w '%{http_code}' --path-as-is "$U/$1"; }

ok "file statico: identico all originale, col suo tipo" 'curl -s "$U/stile.css" | cmp -s - "$HERE/../www/stile.css" && curl -s -o /dev/null -D - "$U/stile.css" | grep -qi "content-type: text/css; charset=utf-8"'
ok "ciò che non si serve: inclusi, codice d avvio, nascosti, fuori dalla radice" '[ "$(stato parti/testa.inc)" = 404 ] && [ "$(stato global.psp)" = 404 ] && [ "$(stato .env)" = 404 ] && [ "$(stato ../README.md)" = 404 ] && [ "$(stato manca.css)" = 404 ]'
ok "solo GET e HEAD" '[ "$(curl -s -o /dev/null -w "%{http_code}" -d a=1 "$U/stile.css")" = 405 ]'
ok "una pagina è riconosciuta e tradotta, non ancora eseguita" '[ "$(stato saluto.psp)" = 501 ] && curl -s "$U/saluto.psp" | grep -q "^begin$" && curl -s "$U/saluto.psp" | grep -q "Write("'
ok "molte richieste insieme" 'seq 200 | xargs -P 20 -I{} curl -s -o /dev/null -w "%{http_code}\n" "$U/stile.css" | sort | uniq -c | grep -q "200 200"'

if [ $ERRORI = 0 ]; then echo "TUTTO OK"; else echo "$ERRORI ERRORI"; fi
exit $ERRORI
