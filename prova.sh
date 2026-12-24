#!/bin/bash
# Avvia il server sul sito d'esempio (www/) e controlla ciò che fa: file statici,
# divieti, pagine eseguite dall'interprete, errori con la loro posizione, limiti, moduli, sessioni, dati, e il
# protocollo HTTP a mano (protocollo.py: richieste malformate, in pezzi, in fila).
# Ultima riga attesa: TUTTO OK.
HERE="$(cd "$(dirname "$0")" && pwd)"
PSPD="${PSPD:-$HERE/pspd/target/pspd}"
PORTA="${PORTA:-8196}"
# la base dei messaggi: fuori dal sito, nuova a ogni prova
DATI="$(mktemp -d "${TMPDIR:-/tmp}/psp-prova.XXXXXX")"
mkdir -p "$DATI/caricati"
"$PSPD" --root="$HERE/www" --port="$PORTA" --dev --quiet --db="messaggi=$DATI/messaggi.sqlite" --uploads="$DATI/caricati" &
SERVER=$!
U="http://127.0.0.1:$PORTA"; ERRORI=0
for tentativo in 1 2 3 4 5 6 7 8 9 10; do curl -s -o /dev/null "$U/stile.css" && break; sleep 0.3; done
kill -0 $SERVER 2>/dev/null || { echo "il server non parte: la porta $PORTA è occupata?"; exit 1; }
ok() { if eval "$2"; then echo "ok   $1"; else echo "FAIL $1"; ERRORI=$((ERRORI + 1)); fi; }
stato() { curl -s -o /dev/null -w '%{http_code}' --path-as-is "$U/$1"; }

ok "file statico: identico all originale, col suo tipo" 'curl -s "$U/stile.css" | cmp -s - "$HERE/www/stile.css" && curl -s -o /dev/null -D - "$U/stile.css" | grep -qi "content-type: text/css; charset=utf-8"'
ok "ciò che non si serve: inclusi, codice d avvio, nascosti, fuori dalla radice" '[ "$(stato parti/testa.inc)" = 404 ] && [ "$(stato global.psp)" = 404 ] && [ "$(stato .env)" = 404 ] && [ "$(stato ../README.md)" = 404 ] && [ "$(stato manca.css)" = 404 ]'
ok "un file non accetta POST" '[ "$(curl -s -o /dev/null -w "%{http_code}" -d a=1 "$U/stile.css")" = 405 ]'
ok "la pagina d esempio è eseguita: record, array, ciclo, numeri reali" '[ "$(stato index.psp)" = 200 ] && curl -s "$U/index.psp" | grep -q "<td>3</td><td>Cornetto</td><td>1.5</td>" && curl -s "$U/index.psp" | grep -q "Totale: 5.2 — sopra i 5 euro"'
ok "la cartella dà la sua index.psp" 'curl -s "$U/" | grep -q "Pascal Server Pages — è così"'
ok "il testo fuori dal codice è protetto dove serve" 'curl -s "$U/index.psp" | grep -q "Tè &lt;verde&gt; &amp; limone"'
ok "indirizzo che non c è: la 404.psp del sito, con inclusioni e data" '[ "$(stato non-esiste.psp)" = 404 ] && curl -s "$U/non-esiste.psp" | grep -q "<code>/non-esiste.psp</code>" && curl -s "$U/non-esiste.psp" | grep -q -E "Pagina generata il [0-9]{2}/[0-9]{2}/[0-9]{4} alle [0-9:]{8}"'
ok "errore di compilazione: 500 con file, riga e colonna" '[ "$(stato prove/errore-compilazione.psp)" = 500 ] && curl -s "$U/prove/errore-compilazione.psp" | grep -q "prove/errore-compilazione.psp(2,12): errore di compilazione"'
ok "errore di esecuzione: 500 con file, riga e colonna" 'curl -s "$U/prove/errore-esecuzione.psp" | grep -q "prove/errore-esecuzione.psp(5,6): errore di esecuzione"'
ok "ciclo infinito: fermato dal limite, e il server continua" 'curl -s "$U/prove/ciclo-infinito.psp" | grep -q "errore di limite" && [ "$(stato index.psp)" = 200 ]'
ok "testo che raddoppia senza fine: fermato alla lunghezza, e il server continua" 'curl -s "$U/prove/troppo-testo.psp" | grep -q "errore di limite: testo troppo lungo (limite 8388608 byte)" && [ "$(stato index.psp)" = 200 ]'
ok "un limite che il server non applica ferma l avvio (--time-limit, --memory-limit, --max-fields, --no-cache)" '( for OPZIONE in --time-limit=5000 --memory-limit=64 --max-fields=1000 --no-cache; do "$PSPD" --root="$HERE/www" --port=$((PORTA + 7)) $OPZIONE 2>&1 | grep -q "Opzione non riconosciuta: $OPZIONE" || exit 1; done )'
# il file del sito (--context): ciò che dichiara lo vedono le pagine; uno sbagliato ferma l'avvio dicendo dove
"$PSPD" --root="$HERE/tests/pagine-contesto" --context="$HERE/tests/contesto/sito.xml" --port=$((PORTA + 7)) --quiet &
CONTESTO=$!
for tentativo in 1 2 3 4 5 6 7 8 9 10; do curl -s -o /dev/null "http://127.0.0.1:$((PORTA + 7))/modulo.psp" && break; sleep 0.3; done
ok "il file del sito (--context): la pagina vede l oggetto che il file dichiara" 'curl -s "http://127.0.0.1:$((PORTA + 7))/modulo.psp" | grep -q "^errori nel modulo: 0$"'
ok "CORS dal file del sito: all origine ammessa il permesso (e la risposta alla domanda OPTIONS), alle altre nulla" 'C="http://127.0.0.1:$((PORTA + 7))"; curl -s -o /dev/null -D - -X OPTIONS -H "Origin: https://app.example.it" -H "Access-Control-Request-Method: POST" "$C/api/cose" | tr -d "\r" | grep -c -i -x -e "HTTP/1.1 204 No Content" -e "Access-Control-Allow-Origin: https://app.example.it" -e "Access-Control-Allow-Methods: GET, POST, PUT, PATCH, DELETE" -e "Access-Control-Allow-Headers: Authorization, Content-Type" -e "Access-Control-Max-Age: 60" -e "Vary: Origin" | grep -qx 6 && curl -s -o /dev/null -D - -H "Origin: https://app.example.it" "$C/api/cose" | grep -qi "^Access-Control-Allow-Origin: https://app.example.it" && ! curl -s -o /dev/null -D - -X OPTIONS -H "Origin: https://cattivo.example.it" -H "Access-Control-Request-Method: POST" "$C/api/cose" | grep -qi "^Access-Control" && ! curl -s -o /dev/null -D - -H "Origin: https://app.example.it" "$C/modulo.psp" | grep -qi "^Access-Control"'
kill -TERM $CONTESTO 2>/dev/null; wait $CONTESTO 2>/dev/null
ok "un file del sito sbagliato ferma l avvio: file, elemento e motivo; dentro la radice non si accetta" '"$PSPD" --root="$HERE/tests/pagine-contesto" --context="$HERE/tests/contesto/sbagliato.xml" --port=$((PORTA + 7)) 2>&1 | grep -q "tests/contesto/sbagliato.xml: <controller path=\"/\" class=\"TNonEsiste\">: la classe TNonEsiste non è fra quelle descritte dal generatore" && "$PSPD" --root="$HERE/tests" --context="$HERE/tests/contesto/sito.xml" --port=$((PORTA + 7)) 2>&1 | grep -q "context: il file deve stare fuori dalla radice delle pagine" && "$PSPD" --root="$HERE/www" --context="$HERE/manca.xml" --port=$((PORTA + 7)) 2>&1 | grep -q "context: file inesistente"'
B="$(mktemp -p "$DATI")"; trap 'kill -TERM $SERVER 2>/dev/null; wait $SERVER 2>/dev/null; rm -rf "$B" "$DATI"' EXIT
token() { curl -s -b "$B" -c "$B" "$U/saluto.psp" | grep -o 'name="token" value="[0-9a-f]*"' | grep -o '[0-9a-f]\{32,\}'; }
ok "sessione: il contatore sale da una visita all altra" 'curl -s -c "$B" "$U/saluto.psp" | grep -q "Visita numero 1 " && curl -s -b "$B" -c "$B" "$U/saluto.psp" | grep -q "Visita numero 2 "'
ok "sessione: un altro visitatore riparte da uno" 'curl -s "$U/saluto.psp" | grep -q "Visita numero 1 "'
ok "modulo col token: accettato, e il nome resta in sessione" 'T="$(token)"; curl -s -b "$B" -c "$B" -d "token=$T" --data-urlencode "nome=Ada <b>" "$U/saluto.psp" | grep -q "Ciao, Ada &lt;b&gt;!" && curl -s -b "$B" "$U/saluto.psp" | grep -q "Ciao, Ada &lt;b&gt;!"'
ok "modulo senza token o col token sbagliato: 403" '[ "$(curl -s -o /dev/null -w "%{http_code}" -b "$B" -d "nome=Eva" "$U/saluto.psp")" = 403 ] && [ "$(curl -s -o /dev/null -w "%{http_code}" -b "$B" -d "token=0123456789abcdef0123456789abcdef&nome=Eva" "$U/saluto.psp")" = 403 ] && curl -s -b "$B" "$U/saluto.psp" | grep -q "Ciao, Ada"'
# file caricati: www/carica.psp li salva nella cartella di --uploads, www/file.psp li rimanda
FOTO="$HERE/tests/immagini/girata.jpg"
carica() { curl -s -b "$B" -c "$B" -F "token=$1" -F "allegato=@$2${3:+;filename=$3}" "$U/carica.psp"; }
ok "file caricato col token: salvato con gli stessi byte, permessi 640" 'T="$(token)"; carica "$T" "$FOTO" | grep -q "Salvato <a href=\"file.psp?nome=girata.jpg\">girata.jpg</a>, 3701 byte" && cmp -s "$FOTO" "$DATI/caricati/girata.jpg" && [ "$(stat -c %a "$DATI/caricati/girata.jpg")" = 640 ]'
ok "file.psp lo rimanda uguale, col suo tipo, da mostrare e non da indovinare" 'curl -s -D "$DATI/testa.txt" "$U/file.psp?nome=girata.jpg" | cmp -s - "$FOTO" && grep -qi "^content-type: image/jpeg" "$DATI/testa.txt" && grep -qi "^content-disposition: inline; filename=\"girata.jpg\"" "$DATI/testa.txt" && grep -qi "^x-content-type-options: nosniff" "$DATI/testa.txt"'
ok "lo stesso nome una seconda volta: non si sovrascrive" 'T="$(token)"; carica "$T" "$HERE/tests/immagini/dritta.jpg" girata.jpg | grep -q "Esiste già un file chiamato <code>girata.jpg</code>" && cmp -s "$FOTO" "$DATI/caricati/girata.jpg"'
ok "senza token: 403 e nessun file" '[ "$(curl -s -o /dev/null -w "%{http_code}" -b "$B" -F "allegato=@$FOTO;filename=senza-token.jpg" "$U/carica.psp")" = 403 ] && [ ! -e "$DATI/caricati/senza-token.jpg" ]'
ok "nomi ostili: una pagina non si salva, le cartelle si tolgono" 'T="$(token)"; carica "$T" "$FOTO" "../../www/entra.psp" | grep -q "Nome di file non utilizzabile" && carica "$T" "$FOTO" "../../fuori bella.JPG" | grep -q "Salvato.*fuori_bella.JPG" && [ ! -e "$HERE/www/entra.psp" ] && [ "$(ls "$DATI/caricati" | sort | tr "\n" " ")" = "fuori_bella.JPG girata.jpg " ]'
ok "file.psp: 404 per ciò che non è un file caricato" '[ "$(stato "file.psp?nome=manca.jpg")" = 404 ] && [ "$(stato "file.psp?nome=..%2Findex.psp")" = 404 ] && [ "$(stato "file.psp")" = 404 ]'
if [ -r "/proc/$SERVER/status" ]; then
  head -c 200000 /dev/urandom > "$DATI/duecento.bin"
  memoria() { grep VmRSS "/proc/$SERVER/status" | tr -s ' \t' ' ' | cut -d' ' -f2; }
  T="$(token)"
  caricamenti() { seq "$1" | xargs -P 4 -I{} curl -s -o /dev/null -b "$B" -F "token=$T" -F "allegato=@$DATI/duecento.bin;filename=grande.bin" -F "foto=@$FOTO" "$U/carica.psp"; }
  caricamenti 400; PRIMA=$(memoria); caricamenti 2000; DOPO=$(memoria)
  ok "memoria dopo 2000 caricamenti da 200 kB: non cresce (da $PRIMA a $DOPO kB)" '[ $((DOPO - PRIMA)) -lt 3000 ] && cmp -s "$DATI/duecento.bin" "$DATI/caricati/grande.bin"'
fi
ok "il cookie di sessione è HttpOnly e SameSite=Lax" 'curl -s -o /dev/null -D - "$U/saluto.psp" | grep -i "^set-cookie: PSPSESSIONID=[0-9a-f]\{32\}; Path=/; HttpOnly; SameSite=Lax" > /dev/null'
ok "Application sotto blocco: 300 visite insieme, nessuna persa" 'PRIMA=$(curl -s "$U/contatore.psp" | grep -o "<strong>[0-9]*</strong>" | grep -o "[0-9]*"); seq 300 | xargs -P 30 -I{} curl -s -o /dev/null "$U/contatore.psp"; DOPO=$(curl -s "$U/contatore.psp" | grep -o "<strong>[0-9]*</strong>" | grep -o "[0-9]*"); [ "$((DOPO - PRIMA))" = 301 ]'
ok "molte richieste insieme, file e pagine" 'seq 200 | xargs -P 20 -I{} curl -s -o /dev/null -w "%{http_code}\n" "$U/stile.css" | sort | uniq -c | grep -q "200 200" && seq 300 | xargs -P 30 -I{} curl -s -o /dev/null -w "%{http_code}\n" "$U/index.psp" | sort | uniq -c | grep -q "300 200"'
ok "modulo inviato: campo, query e cookie arrivano alla pagina" 'curl -s -d "b=a%26b+%C3%A8" -b "c=biscotto" "$U/prove/vars.psp?a=q" | grep -q "^POST|/prove/vars.psp|a=q|.*|q|a&amp;b è|biscotto$"'
ok "corpo oltre --max-request: 413, e il server continua" '[ "$(head -c 1200000 /dev/zero | tr "\\0" a | curl -s -o /dev/null -w "%{http_code}" -H "Expect:" --data-binary @- "$U/prove/vars.psp")" = 413 ] && [ "$(stato index.psp)" = 200 ]'
ok "corpo JSON: i campi arrivano alla pagina come quelli di un modulo" 'curl -s -H "Content-Type: application/json" -d "{\"b\": \"a&b è\", \"altro\": [1, 2]}" "$U/prove/vars.psp" | grep -q "^POST|/prove/vars.psp||.*||a&amp;b è|$"'
ok "corpo JSON che non si legge: 400 col motivo in JSON, e il server continua" '[ "$(curl -s -o /dev/null -w "%{http_code}" -H "Content-Type: application/json" -d "{\"b\": " "$U/prove/vars.psp")" = 400 ] && curl -s -H "Content-Type: application/json" -d "[1]" "$U/prove/vars.psp" | grep -q "^{\"status\":400,\"title\":\"Bad Request\",\"detail\":\"il corpo JSON dev.essere un oggetto" && [ "$(stato index.psp)" = 200 ]'
ok "errori a chi parla JSON: 404 e 405 come problema (application/problem+json); al browser la pagina di sempre" '[ "$(curl -s -H "Accept: application/json" "$U/non-esiste")" = "{\"status\":404,\"title\":\"Not Found\",\"detail\":\"/non-esiste\"}" ] && curl -s -o /dev/null -D - -H "Accept: application/json" "$U/non-esiste" | grep -qi "content-type: application/problem+json" && curl -s -H "Accept: application/json" -d a=1 "$U/stile.css" | grep -q "^{\"status\":405," && curl -s -H "Accept: text/html" "$U/non-esiste" | grep -q "<title>Pagina non trovata"'

# dati: il libro degli ospiti su SQLite
M="$(mktemp -p "$DATI")"
gettone() { curl -s -b "$M" -c "$M" "$U/messaggi.psp" | grep -o 'name="token" value="[0-9a-f]*"' | grep -o '[0-9a-f]\{32,\}'; }
quanti() { python3 -c 'import sqlite3, sys; print(sqlite3.connect(sys.argv[1]).execute("select count(*) from messaggi").fetchone()[0])' "$DATI/messaggi.sqlite"; }
ok "dati: la pagina dei messaggi trova la sua base" '[ "$(stato messaggi.psp)" = 200 ] && ! curl -s "$U/messaggi.psp" | grep -q "ha bisogno di una base di dati" && [ -f "$DATI/messaggi.sqlite" ]'
T="$(gettone)"
ok "dati: un messaggio inviato col token è scritto, e si rimanda alla pagina" '[ "$(curl -s -o /dev/null -w "%{http_code}" -b "$M" -c "$M" --data-urlencode "token=$T" --data-urlencode "autore=Zoë" --data-urlencode "testo=<b>ciao</b> O'"'"'Brien" "$U/messaggi.psp")" = 302 ] && [ "$(quanti)" = 1 ]'
ok "dati: riletto dalla base e protetto nell HTML, apice compreso" 'curl -s -b "$M" "$U/messaggi.psp" | tr "\n" " " | grep -q "<strong>Zoë</strong>: *&lt;b&gt;ciao&lt;/b&gt; O&#39;Brien"'
ok "dati: senza token nulla è scritto" '[ "$(curl -s -o /dev/null -w "%{http_code}" -b "$M" -d "autore=x&testo=y" "$U/messaggi.psp")" = 403 ] && [ "$(quanti)" = 1 ]'
# 300 scritture, 30 alla volta. Con un disco che sincronizza piano SQLite è saturo e qualche richiesta aspetta
# oltre il tempo massimo (PspDbBusyTimeoutMs): quella risponde con un errore, non scrive a metà. Ciò che deve
# valere sempre: ogni 302 ha la sua riga, nessuna riga in più, e la gran parte passa (misure in doc/HISTORY.md)
seq 300 | xargs -P 30 -I{} curl -s -o /dev/null -w '%{http_code}\n' -b "$M" --data-urlencode "token=$T" -d "autore=folla&testo=numero+{}" "$U/messaggi.psp" > "$DATI/folla.txt"
SCRITTI=$(grep -c '^302$' "$DATI/folla.txt")
ok "dati: 300 messaggi insieme, $SCRITTI scritti: ogni risposta 302 ha la sua riga, le altre sono errori dichiarati" '[ "$(quanti)" = $((SCRITTI + 1)) ] && [ "$SCRITTI" -ge 200 ] && [ "$(grep -c -v "^302$\|^200$\|^500$" "$DATI/folla.txt")" = 0 ]'
rm -f "$M"

# la memoria: con i difetti di Blaise non aggirati (README) queste richieste ne lasciano 20 MB
if command -v ab > /dev/null; then
  residente() { awk '/VmRSS/{print $2}' /proc/$SERVER/status; }
  for pagina in stile.css index.psp messaggi.psp; do ab -q -n 5000 -c 20 "$U/$pagina" > /dev/null 2>&1; done
  PRIMA=$(residente)
  for pagina in stile.css index.psp messaggi.psp; do ab -q -n 20000 -c 20 "$U/$pagina" > /dev/null 2>&1; done
  ok "la memoria non cresce: 60000 richieste (file, pagina, pagina con dati), una connessione ciascuna" '[ "$(( $(residente) - PRIMA ))" -lt 1500 ] && [ "$(stato index.psp)" = 200 ]'
else
  echo "salto la prova di memoria: manca ab"
fi

# il protocollo, a mano su una connessione
python3 "$HERE/tools/protocollo.py" "$PORTA"; ERRORI=$((ERRORI + $?))
ok "dopo le richieste malformate il server risponde ancora" '[ "$(stato index.psp)" = 200 ]'

# registro delle richieste e arresto ordinato, su un sito di due pagine con una pagina lenta
kill -TERM $SERVER 2>/dev/null; wait $SERVER 2>/dev/null
ESITO=$?; ok "SIGTERM a riposo: il server esce con 0" '[ $ESITO = 0 ]'
mkdir -p "$DATI/lento"
echo 'ciao' > "$DATI/lento/index.psp"
echo '<%! var Giro, Somma: Integer; %><% for Giro := 1 to 3000000 do Somma := Somma + Giro mod 7; %>fine <%= Somma %>' > "$DATI/lento/lenta.psp"
echo '<%! var Zero: Integer; %><% Zero := 0; Zero := 10 div Zero; %>' > "$DATI/lento/rotta.psp"
"$PSPD" --root="$DATI/lento" --port="$PORTA" --quiet --log="$DATI/registro.txt" > "$DATI/uscita.txt" 2>&1 &
SERVER=$!
for tentativo in 1 2 3 4 5 6 7 8 9 10; do curl -s -o /dev/null "$U/index.psp" && break; sleep 0.3; done
curl -s -o /dev/null "$U/rotta.psp"; curl -s -o /dev/null -d 'a=1' "$U/manca.psp?x=1"
ok "registro: una riga per richiesta, con indirizzo, metodo, stato e durata" 'grep -q -E "^[0-9-]{10}T[0-9:]{8} 127\.0\.0\.1 GET 200 [0-9]+ms /index\.psp$" "$DATI/registro.txt" && grep -q -E " POST 404 [0-9]+ms /manca\.psp$" "$DATI/registro.txt"'
ok "registro: l errore di una pagina sta nel registro, non sull uscita" 'grep -q -E " GET 500 [0-9]+ms /rotta\.psp \"rotta\.psp\(1,[0-9]+\): errore di esecuzione" "$DATI/registro.txt" && ! grep -q rotta "$DATI/uscita.txt"'
(curl -s -m 20 "$U/lenta.psp" > "$DATI/lenta.txt") &
RICHIESTA=$!
sleep 0.3
kill -TERM $SERVER
sleep 0.2
ok "arresto ordinato: dopo SIGTERM non si accettano connessioni nuove" '[ "$(curl -s -m 3 -o /dev/null -w "%{http_code}" "$U/index.psp")" = 000 ]'
( sleep 15; kill -9 $SERVER 2>/dev/null ) &
GUARDIA=$!
wait $SERVER; ESITO=$?
kill $GUARDIA 2>/dev/null
wait $RICHIESTA
ok "arresto ordinato: la richiesta in corso finisce e il programma esce con 0" '[ $ESITO = 0 ] && grep -q "^fine [0-9]" "$DATI/lenta.txt" && grep -q " GET 200 [0-9]*ms /lenta.psp$" "$DATI/registro.txt"'

# i registri (logkit): l'identificativo di ogni richiesta, --log-config (file .properties in stile log4j2),
# la rilettura del file senza riavviare, SIGHUP che riapre i file (logrotate)
mkdir -p "$DATI/registri"
cat > "$DATI/registri/log.properties" <<FINE
property.folder = $DATI/registri
appender.server.type = File
appender.server.fileName = \${folder}/server.log
appender.server.layout.pattern = %p %c [%X{request}] %m%n
appender.requests.type = RollingFile
appender.requests.fileName = \${folder}/richieste.json
appender.requests.layout.type = JsonLayout
appender.requests.policies.size.size = 10MB
appender.rolling.type = RollingFile
appender.rolling.fileName = \${folder}/giri.log
appender.rolling.filePattern = \${folder}/archivio/giri.%d{yyyy-MM-dd}.%i.log
appender.rolling.layout.pattern = %m%n
appender.rolling.policies.size.size = 60
appender.rolling.strategy.max = 2
appender.compressed.type = RollingFile
appender.compressed.fileName = \${folder}/compresso.log
appender.compressed.filePattern = \${folder}/compressi/giri.%i.log.gz
appender.compressed.layout.pattern = %m%n
appender.compressed.policies.size.size = 60
appender.behind.type = File
appender.behind.fileName = \${folder}/dietro.log
appender.behind.layout.pattern = %m%n
appender.queue.type = Async
appender.queue.appenderRef.a.ref = behind
appender.queue.bufferSize = 8
appender.mail.type = SMTP
appender.mail.to = guardia@example.com
appender.mail.subject = [prova] %p %c
appender.mail.burstSummarizingSeconds = 3
appender.mailqueue.type = Async
appender.mailqueue.appenderRef.a.ref = mail
rootLogger = warn, server
logger.requests.name = psp.access
logger.requests.level = info
logger.requests.additivity = false
logger.requests.appenderRef.a.ref = requests
logger.requests.appenderRef.b.ref = rolling
logger.requests.appenderRef.c.ref = queue
logger.requests.appenderRef.d.ref = compressed
logger.pages.name = psp.page
logger.pages.appenderRef.a.ref = mailqueue
FINE
mkdir -p "$DATI/registri/posta"
mkdir -p "$DATI/registri/archivio"; echo "non è un registro" > "$DATI/registri/archivio/giri.appunti.log"
"$PSPD" --root="$DATI/lento" --port="$PORTA" --log-config="$DATI/registri/log.properties" --mail="dir:$DATI/registri/posta" --mail-from=sito@example.com > "$DATI/registri/uscita.txt" 2>&1 &
SERVER=$!
for tentativo in 1 2 3 4 5 6 7 8 9 10; do curl -s -o /dev/null "$U/index.psp" && break; sleep 0.3; done
ok "ogni risposta porta X-Request-Id: quello di chi chiede se è innocuo, altrimenti uno nuovo" 'curl -s -o /dev/null -D - "$U/index.psp" | grep -q -i -E "^x-request-id: [0-9a-f]{8}-[0-9a-f]{8}" && curl -s -o /dev/null -D - -H "X-Request-Id: giro-7" "$U/index.psp" | grep -q -i "^x-request-id: giro-7" && ! curl -s -o /dev/null -D - -H "X-Request-Id: due parole" "$U/index.psp" | grep -q -i "^x-request-id: due parole"'
curl -s -o /dev/null -H "X-Request-Id: giro-8" "$U/rotta.psp"
ok "--log-config: le richieste in JSON, una riga ciascuna, coi dati e l identificativo" 'grep -q "\"logger\":\"psp.access\".*\"context\":{\"request\":\"giro-7\",\"address\":\"127.0.0.1\",\"method\":\"GET\",\"status\":\"200\",\"millis\":\"[0-9]*\",\"path\":\"/index.psp\"}}$" "$DATI/registri/richieste.json" && grep -q "\"request\":\"giro-8\".*\"status\":\"500\"" "$DATI/registri/richieste.json"'
ok "--log-config: l errore di una pagina su psp.page, con la richiesta a cui è toccato; sotto il livello nulla" 'grep -q "^ERROR psp.page \[giro-8\] rotta.psp(1,[0-9]*): errore di esecuzione" "$DATI/registri/server.log" && ! grep -q "INFO" "$DATI/registri/server.log" && ! grep -q rotta "$DATI/registri/uscita.txt"'
for giro in 1 2 3; do curl -s -o /dev/null "$U/rotta.psp"; done
for tentativo in 1 2 3 4 5 6 7 8 9 10 11 12 13 14 15 16; do grep -l -q "^Subject: \[[0-9] more\] \[prova\] ERROR psp.page" "$DATI/registri/posta"/*.eml 2>/dev/null && break; sleep 0.5; done
ok "appender SMTP: l errore di una pagina arriva per posta con l oggetto dal modello; quelli uguali subito dopo sono contati in un riassunto" 'grep -l -q "^Subject: \[prova\] ERROR psp.page" "$DATI/registri/posta"/*.eml && grep -h "^To: " "$DATI/registri/posta"/*.eml | sort -u | grep -q "^To: <guardia@example.com>" && grep -h -q "^Subject: \[[0-9] more\] \[prova\] ERROR psp.page" "$DATI/registri/posta"/*.eml && [ "$(ls "$DATI/registri/posta" | wc -l)" -le 3 ]'
for giro in 1 2 3 4 5 6 7 8; do curl -s -o /dev/null "$U/index.psp"; done
ok "filePattern: i file messi da parte vanno nella cartella detta, col giorno e il numero; se ne tengono due, e un file estraneo resta" '[ "$(ls "$DATI/registri/archivio" | grep -c -E "^giri\.[0-9]{4}-[0-9]{2}-[0-9]{2}\.[0-9]+\.log$")" = 2 ] && grep -q "non è un registro" "$DATI/registri/archivio/giri.appunti.log" && [ -s "$DATI/registri/giri.log" ] && ! ls "$DATI/registri" | grep -q "^giri\.log\."'
sed -i 's/^rootLogger = warn, server$/rootLogger = info, server/' "$DATI/registri/log.properties"
for tentativo in 1 2 3 4 5 6 7 8 9 10 11 12 13 14 15 16; do grep -q "configurazione riletta" "$DATI/registri/server.log" && break; sleep 0.5; done
ok "il file dei registri cambiato viene riletto senza riavviare" 'grep -q "^INFO psp.server \[\] registri: configurazione riletta da " "$DATI/registri/server.log"'
echo 'rootLogger = tanto' > "$DATI/registri/log.properties"
for tentativo in 1 2 3 4 5 6 7 8 9 10 11 12 13 14 15 16; do grep -q "resta in vigore" "$DATI/registri/server.log" && break; sleep 0.5; done
ok "un file dei registri sbagliato: lo si dice, resta la configurazione di prima e il server risponde" 'grep -q "^ERROR psp.server \[\] --log-config: .*log.properties, riga 1: not a level: tanto (resta in vigore la configurazione di prima)$" "$DATI/registri/server.log" && [ "$(stato index.psp)" = 200 ] && [ "$(grep -c "resta in vigore" "$DATI/registri/server.log")" = 1 ]'
mv "$DATI/registri/richieste.json" "$DATI/registri/richieste.json.vecchio"
kill -HUP $SERVER
sleep 2.5
curl -s -o /dev/null -H "X-Request-Id: dopo-hup" "$U/index.psp"
ok "SIGHUP riapre i file dei registri (logrotate): le righe nuove nel file nuovo, il server resta su" 'kill -0 $SERVER 2>/dev/null && grep -q "\"request\":\"dopo-hup\"" "$DATI/registri/richieste.json" && ! grep -q "dopo-hup" "$DATI/registri/richieste.json.vecchio"'
kill -TERM $SERVER 2>/dev/null; wait $SERVER 2>/dev/null
ESITO=$?; ok "coi registri da file il server si ferma in ordine (esito 0)" '[ $ESITO = 0 ]'
ok "appender Async: le richieste passate dalla coda sono tante quante quelle scritte dirette, tutte sul disco all arresto" '[ "$(cat "$DATI/registri/richieste.json" "$DATI/registri/richieste.json.vecchio" | wc -l)" -gt 10 ] && [ "$(wc -l < "$DATI/registri/dietro.log")" = "$(cat "$DATI/registri/richieste.json" "$DATI/registri/richieste.json.vecchio" | wc -l)" ]'
ok "filePattern che finisce in .gz: i file messi da parte sono compressi, gzip li legge, e con quello in corso danno tutte le righe" '[ "$(ls "$DATI/registri/compressi" | grep -c -E "^giri\.[0-9]+\.log\.gz$")" -ge 2 ] && gzip -t "$DATI/registri/compressi"/*.gz && [ "$( { zcat "$DATI/registri/compressi"/*.gz; cat "$DATI/registri/compressi"/*.log "$DATI/registri/compresso.log" 2>/dev/null; } | wc -l)" = "$(wc -l < "$DATI/registri/dietro.log")" ]'
"$PSPD" --root="$DATI/lento" --port="$PORTA" --log-config="$DATI/registri/log.properties" > "$DATI/registri/rifiuto.txt" 2>&1; ESITO=$?
ok "un file dei registri sbagliato ferma l avvio: file, riga e motivo (esito 2)" '[ $ESITO = 2 ] && grep -q "^pspd: --log-config: .*log.properties, riga 1: not a level: tanto$" "$DATI/registri/rifiuto.txt"'
"$PSPD" --root="$DATI/lento" --port="$PORTA" --log-config="$DATI/registri/log.properties" --log="$DATI/registri/altro.txt" > "$DATI/registri/rifiuto.txt" 2>&1; ESITO=$?
ok "--log-config non sta insieme a --log; --log-level vuole un livello" '[ $ESITO = 2 ] && grep -q "^pspd: --log-config non sta insieme a --log" "$DATI/registri/rifiuto.txt" && ! "$PSPD" --root="$DATI/lento" --port="$PORTA" --log-level=tanto > "$DATI/registri/rifiuto.txt" 2>&1 && grep -q "^pspd: --log-level: atteso trace, debug" "$DATI/registri/rifiuto.txt"'
printf 'appender.mail.type = SMTP\nappender.mail.to = guardia@example.com\nrootLogger = warn, mail\n' > "$DATI/registri/posta.properties"
"$PSPD" --root="$DATI/lento" --port="$PORTA" --log-config="$DATI/registri/posta.properties" > "$DATI/registri/rifiuto.txt" 2>&1; ESITO=$?
ok "un appender SMTP senza la posta del server ferma l avvio (esito 2)" '[ $ESITO = 2 ] && grep -q "^pspd: --log-config: l.appender SMTP mail vuole la posta del server: mancano --mail e --mail-from$" "$DATI/registri/rifiuto.txt"'
# --- appender Database: le righe in una tabella di una base di --db; la tabella è del sito (una migrazione)
printf 'appender.rows.type = Database\nappender.rows.connection = logs\nappender.rows.tableName = app_logs\nappender.rows.columnMapping.1.name = logged_at\nappender.rows.columnMapping.1.isEventTimestamp = true\nappender.rows.columnMapping.2.name = request\nappender.rows.columnMapping.2.pattern = %%X{request}\nappender.rows.columnMapping.2.nullIfEmpty = true\nappender.rows.columnMapping.3.name = message\nappender.rows.columnMapping.3.pattern = %%m\nappender.rows.bufferSize = 4\nappender.queue.type = Async\nappender.queue.appenderRef.a.ref = rows\nrootLogger = warn, queue\nlogger.requests.name = psp.access\nlogger.requests.level = info\n' > "$DATI/registri/base.properties"
"$PSPD" --root="$DATI/lento" --port="$PORTA" --log-config="$DATI/registri/base.properties" > "$DATI/registri/rifiuto.txt" 2>&1; ESITO=$?
"$PSPD" --root="$DATI/lento" --port="$PORTA" --db=logs="$DATI/registri/logs.sqlite" --log-config="$DATI/registri/base.properties" > "$DATI/registri/rifiuto2.txt" 2>&1; ESITO2=$?
ok "un appender Database ferma l avvio se la sua base non è fra quelle di --db, o se la tabella non c è: non la crea lui (esito 2)" '[ $ESITO = 2 ] && grep -q "^pspd: --log-config: l.appender Database rows scrive nella base «logs», che non è fra quelle di --db$" "$DATI/registri/rifiuto.txt" && [ $ESITO2 = 2 ] && grep -q "^pspd: --log-config: l.appender Database rows: la tabella app_logs della base «logs» non si legge con le colonne logged_at, request, message (.*La tabella la dichiara il sito, con una migrazione" "$DATI/registri/rifiuto2.txt"'
mkdir -p "$DATI/registri/schema"; echo "create table app_logs (id integer primary key, logged_at text, request text, message text);" > "$DATI/registri/schema/001_app_logs.sql"
"$PSPD" --root="$DATI/lento" --port="$PORTA" --db=logs="$DATI/registri/logs.sqlite" --migrations=logs="$DATI/registri/schema" --log-config="$DATI/registri/base.properties" > "$DATI/registri/base.txt" 2>&1 &
SERVER=$!
for i in 1 2 3 4 5 6 7 8 9 10; do curl -s -o /dev/null "$U/non-esiste" && break; sleep 0.3; done
for i in 1 2 3 4 5 6; do curl -s -o /dev/null -H "X-Request-Id: riga-$i" "$U/non-esiste-$i"; done
kill -TERM $SERVER 2>/dev/null; wait $SERVER 2>/dev/null
righe_nella_base() { python3 -c 'import sqlite3, sys
print(sqlite3.connect(sys.argv[1]).execute(sys.argv[2]).fetchone()[0])' "$DATI/registri/logs.sqlite" "$1"; }
ok "appender Database: le richieste sono righe della tabella, a gruppi, con l identificativo e il momento; all arresto quelle che aspettavano sono scritte" '[ "$(righe_nella_base "select count(*) from app_logs where request like \"riga-%\" and message like \"%/non-esiste-%\"")" = 6 ] && [ "$(righe_nella_base "select count(*) from app_logs where logged_at like \"20%\"")" -ge 6 ]'
# la coda all'arresto: dietro c'è una FIFO che nessuno legge per tre secondi, e SIGTERM arriva prima
mkfifo "$DATI/registri/lento.fifo"
python3 -c 'import sys, time
with open(sys.argv[1], "rb") as tubo, open(sys.argv[2], "wb") as copia:
    time.sleep(3)
    copia.write(tubo.read())' "$DATI/registri/lento.fifo" "$DATI/registri/letto.txt" &
LETTORE=$!
{ printf 'appender.slow.type = File\nappender.slow.fileName = %s\nappender.slow.layout.pattern = %%m ' "$DATI/registri/lento.fifo"; head -c 150 /dev/zero | tr '\0' 'x'
  printf '%%n\nappender.q.type = Async\nappender.q.appenderRef.a.ref = slow\nrootLogger = info, q\n'; } > "$DATI/registri/lento.properties"
"$PSPD" --root="$DATI/lento" --port="$PORTA" --log-config="$DATI/registri/lento.properties" > "$DATI/registri/uscita-lento.txt" 2>&1 &
SERVER=$!
for i in 1 2 3 4 5 6 7 8 9 10; do curl -s -o /dev/null "$U/index.psp" && break; sleep 0.5; done
curl -s -o /dev/null "$U/index.psp?[1-800]"
kill -TERM $SERVER 2>/dev/null; wait $SERVER 2>/dev/null; ESITO=$?; wait $LETTORE 2>/dev/null
ok "appender Async: SIGTERM con la coda piena e il disco fermo: l arresto aspetta e scrive tutte le righe (esito 0)" '[ $ESITO = 0 ] && [ "$(wc -l < "$DATI/registri/letto.txt")" -ge 801 ]'
# un disco pieno: le pagine vanno, e il server dice che le righe non si scrivono
printf 'appender.full.type = File\nappender.full.fileName = /dev/full\nrootLogger = info, full\n' > "$DATI/registri/pieno.properties"
"$PSPD" --root="$DATI/lento" --port="$PORTA" --log-config="$DATI/registri/pieno.properties" > "$DATI/registri/uscita-pieno.txt" 2>&1 &
SERVER=$!
for i in 1 2 3 4 5 6 7 8 9 10; do curl -s -o /dev/null "$U/index.psp" && break; sleep 0.5; done
PIENO="$(curl -s -o /dev/null -w '%{http_code}' "$U/index.psp")"
for i in 1 2 3 4 5 6 7 8 9 10 11 12 13 14; do grep -q "non è riuscito" "$DATI/registri/uscita-pieno.txt" && break; sleep 0.5; done
kill -TERM $SERVER 2>/dev/null; wait $SERVER 2>/dev/null
ok "un appender che non riesce a scrivere (disco pieno) non ferma le pagine, e il server lo dice sull uscita degli errori" '[ "$PIENO" = 200 ] && grep -q "^registri: l.appender full non è riuscito a scrivere [0-9]* eventi" "$DATI/registri/uscita-pieno.txt"'
# un appender Socket: le righe a un raccoglitore in rete, in TCP e in UDP; il raccoglitore si ferma e riparte
PORTA_RACCOLTA="${PORTA_RACCOLTA:-8193}"
python3 "$HERE/tools/ascolta.py" "$PORTA_RACCOLTA" "$DATI/registri/raccolta" &
RACCOLTA=$!
for i in 1 2 3 4 5 6 7 8 9 10; do [ -e "$DATI/registri/raccolta.pronto" ] && break; sleep 0.3; done
cat > "$DATI/registri/rete.properties" <<FINE
appender.tcp.type = Socket
appender.tcp.host = 127.0.0.1
appender.tcp.port = $PORTA_RACCOLTA
appender.tcp.reconnectionDelayMillis = 300
appender.tcp.layout.type = JsonLayout
appender.udp.type = Socket
appender.udp.host = localhost
appender.udp.port = $PORTA_RACCOLTA
appender.udp.protocol = UDP
appender.udp.layout.pattern = %c %m%n
appender.sys.type = Syslog
appender.sys.host = 127.0.0.1
appender.sys.port = $PORTA_RACCOLTA
appender.sys.protocol = UDP
appender.sys.facility = LOCAL3
appender.sys.appName = pspd
appender.sys.newLine = true
appender.queue.type = Async
appender.queue.appenderRef.a.ref = tcp
appender.queue.appenderRef.b.ref = udp
appender.queue.appenderRef.c.ref = sys
appender.direct.type = Socket
appender.direct.host = 127.0.0.1
appender.direct.port = $PORTA_RACCOLTA
appender.direct.filter.threshold.level = fatal
rootLogger = info, queue, direct
FINE
"$PSPD" --root="$DATI/lento" --port="$PORTA" --log-config="$DATI/registri/rete.properties" > "$DATI/registri/uscita-rete.txt" 2>&1 &
SERVER=$!
for i in 1 2 3 4 5 6 7 8 9 10; do curl -s -o /dev/null "$U/index.psp" && break; sleep 0.5; done
curl -s -o /dev/null "$U/index.psp?[1-50]"
for i in 1 2 3 4 5 6 7 8 9 10; do [ "$(wc -l < "$DATI/registri/raccolta.tcp" 2>/dev/null || echo 0)" -ge 51 ] && break; sleep 0.3; done
ok "appender Socket: le righe arrivano a un raccoglitore in rete, in TCP (JSON, una per riga) e in UDP" '[ "$(grep -c "^{.*\"logger\":\"psp.access\".*\"path\":\"/index.psp\"}}$" "$DATI/registri/raccolta.tcp")" -ge 51 ] && grep -q "^psp.access " "$DATI/registri/raccolta.udp"'
ok "appender Syslog: un messaggio RFC 5424 per richiesta, con priorità, macchina, programma, processo e il contesto come dati strutturati" 'grep -q -E "^<158>1 [0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9:.]+[+-][0-9]{2}:[0-9]{2} [^ ]+ pspd [0-9]+ - \[mdc@32473 logger=\"psp.access\" request=\"[^\"]+\" address=\"127.0.0.1\" method=\"GET\" status=\"200\" millis=\"[0-9]+\" path=\"/index.psp\"\] " "$DATI/registri/raccolta.udp"'
ok "appender Socket senza una coda davanti: il server avvisa che le pagine aspetterebbero con lui" 'grep -q "^registri: l.appender direct scrive in rete senza una coda davanti" "$DATI/registri/uscita-rete.txt" && ! grep -q "appender tcp scrive in rete" "$DATI/registri/uscita-rete.txt"'
kill $RACCOLTA 2>/dev/null; wait $RACCOLTA 2>/dev/null
PRIMA="$(wc -l < "$DATI/registri/raccolta.tcp")"
curl -s -o /dev/null "$U/index.psp?[1-5]"
SENZA="$(curl -s -o /dev/null -w '%{http_code}' "$U/index.psp")"
for i in 1 2 3 4 5 6 7 8 9 10 11 12 13 14 15 16; do grep -q "appender tcp non è riuscito" "$DATI/registri/uscita-rete.txt" && break; sleep 0.5; done
rm -f "$DATI/registri/raccolta.pronto"
python3 "$HERE/tools/ascolta.py" "$PORTA_RACCOLTA" "$DATI/registri/raccolta" &
RACCOLTA=$!
for i in 1 2 3 4 5 6 7 8 9 10; do [ -e "$DATI/registri/raccolta.pronto" ] && break; sleep 0.3; done
sleep 0.5
curl -s -o /dev/null -H "X-Request-Id: dopo-il-fermo" "$U/index.psp?[1-5]"
for i in 1 2 3 4 5 6 7 8 9 10; do grep -q "dopo-il-fermo" "$DATI/registri/raccolta.tcp" && break; sleep 0.3; done
ok "appender Socket: col raccoglitore fermo le pagine vanno e il server dice che le righe non partono; quando riparte, le righe arrivano di nuovo" '[ "$SENZA" = 200 ] && grep -q "^registri: l.appender tcp non è riuscito a scrivere [0-9]* eventi" "$DATI/registri/uscita-rete.txt" && [ "$(grep -c "dopo-il-fermo" "$DATI/registri/raccolta.tcp")" = 5 ] && [ "$(wc -l < "$DATI/registri/raccolta.tcp")" -ge "$((PRIMA + 5))" ]'
kill -TERM $SERVER 2>/dev/null; wait $SERVER 2>/dev/null
kill $RACCOLTA 2>/dev/null; wait $RACCOLTA 2>/dev/null
# TLS verso il raccoglitore: uno fermo a TLS 1.2, col certificato di prova di logkit
PORTA_TLS="${PORTA_TLS:-8192}"; PRIMA_DEL_TLS=$ERRORI
CERTIFICATI="${LOGKIT_SRC:-${PSP_TOOLS:-$HOME/.cache/psp}/logkit}/src/test/tls"
python3 "$HERE/tools/ascolta.py" "$PORTA_TLS" "$DATI/registri/tls" "$CERTIFICATI/server.pem" "$CERTIFICATI/server.key" tls1.2 &
RACCOLTA=$!
for i in 1 2 3 4 5 6 7 8 9 10; do [ -e "$DATI/registri/tls.pronto" ] && break; sleep 0.3; done
cat > "$DATI/registri/tls.properties" <<FINE
appender.secure.type = Socket
appender.secure.host = localhost
appender.secure.port = $PORTA_TLS
appender.secure.protocol = SSL
appender.secure.ssl.trustStore.location = $CERTIFICATI/ca.pem
appender.secure.layout.pattern = %c %m%n
appender.wary.type = Socket
appender.wary.host = localhost
appender.wary.port = $PORTA_TLS
appender.wary.protocol = SSL
appender.wary.layout.pattern = non deve arrivare %m%n
appender.queue.type = Async
appender.queue.appenderRef.a.ref = secure
appender.queue.appenderRef.b.ref = wary
rootLogger = info, queue
FINE
"$PSPD" --root="$DATI/lento" --port="$PORTA" --log-config="$DATI/registri/tls.properties" > "$DATI/registri/uscita-tls.txt" 2>&1 &
SERVER=$!
for i in 1 2 3 4 5 6 7 8 9 10; do curl -s -o /dev/null "$U/index.psp" && break; sleep 0.5; done
curl -s -o /dev/null "$U/index.psp?[1-5]"
for i in 1 2 3 4 5 6 7 8 9 10 11 12 13 14 15 16 17 18 19 20 21 22 23 24; do grep -q "appender wary non è riuscito" "$DATI/registri/uscita-tls.txt" && [ "$(grep -c "^psp.access " "$DATI/registri/tls.tcp" 2>/dev/null || echo 0)" -ge 6 ] && break; sleep 0.5; done
ok "appender Socket con TLS: le righe arrivano cifrate a un raccoglitore fermo a TLS 1.2, col certificato di chi lo ha firmato" '[ "$(grep -c "^psp.access " "$DATI/registri/tls.tcp")" -ge 6 ]'
ok "appender Socket con TLS: senza il certificato di chi ha firmato quello del raccoglitore nulla parte, e il server dice perché" 'grep -q "^registri: l.appender wary non è riuscito a scrivere [0-9]* eventi (.*): ..*" "$DATI/registri/uscita-tls.txt" && ! grep -q "non deve arrivare" "$DATI/registri/tls.tcp" && ! grep -q "appender secure non è riuscito" "$DATI/registri/uscita-tls.txt"'
[ "$ERRORI" = "$PRIMA_DEL_TLS" ] || { echo "  uscita del server:"; sed -n 1,12p "$DATI/registri/uscita-tls.txt"; }
kill -TERM $SERVER 2>/dev/null; wait $SERVER 2>/dev/null
kill $RACCOLTA 2>/dev/null; wait $RACCOLTA 2>/dev/null
printf 'appender.secure.type = Socket\nappender.secure.host = localhost\nappender.secure.port = %s\nappender.secure.protocol = SSL\nrootLogger = info, secure\n' "$PORTA_TLS" > "$DATI/registri/tls-diretto.properties"
"$PSPD" --root="$DATI/lento" --port="$PORTA" --log-config="$DATI/registri/tls-diretto.properties" > "$DATI/registri/rifiuto.txt" 2>&1; ESITO=$?
ok "un appender TLS senza una coda davanti ferma l avvio (esito 2)" '[ $ESITO = 2 ] && grep -q "^pspd: --log-config: l.appender secure usa TLS e va messo dietro un appender Async" "$DATI/registri/rifiuto.txt"'
# HTTP verso il raccoglitore: le righe a gruppi, un raccoglitore che rifiuta
PORTA_HTTP="${PORTA_HTTP:-8194}"
python3 "$HERE/tools/raccogli_http.py" "$PORTA_HTTP" "$DATI/registri/web" &
RACCOLTA=$!
for i in 1 2 3 4 5 6 7 8 9 10; do [ -e "$DATI/registri/web.pronto" ] && break; sleep 0.3; done
cat > "$DATI/registri/http.properties" <<FINE
appender.web.type = Http
appender.web.url = http://127.0.0.1:$PORTA_HTTP/registri?fonte=pspd
appender.web.layout.type = JsonLayout
appender.web.headers.Authorization = Bearer di-prova
appender.web.batchSize = 20
appender.web.batchMillis = 300
appender.queue.type = Async
appender.queue.appenderRef.a.ref = web
rootLogger = info, queue
FINE
"$PSPD" --root="$DATI/lento" --port="$PORTA" --log-config="$DATI/registri/http.properties" > "$DATI/registri/uscita-http.txt" 2>&1 &
SERVER=$!
for i in 1 2 3 4 5 6 7 8 9 10; do curl -s -o /dev/null "$U/index.psp" && break; sleep 0.5; done
curl -s -o /dev/null "$U/index.psp?[1-60]"
for i in 1 2 3 4 5 6 7 8 9 10 11 12; do [ "$(grep -c "\"logger\":\"psp.access\"" "$DATI/registri/web.corpi" 2>/dev/null || echo 0)" -ge 61 ] && break; sleep 0.3; done
ok "appender Http: le righe arrivano a un raccoglitore HTTP, in JSON una per riga, con l intestazione chiesta" '[ "$(grep -c "^{.*\"logger\":\"psp.access\".*\"path\":\"/index.psp\"}}$" "$DATI/registri/web.corpi")" -ge 61 ] && ! grep -v -q "^POST /registri?fonte=pspd tipo=application/x-ndjson autorizzazione=Bearer di-prova righe=[0-9]* stato=200$" "$DATI/registri/web.richieste"'
ok "appender Http: le righe partono a gruppi (meno richieste che righe), e l ultima non aspetta le altre per sempre" '[ "$(wc -l < "$DATI/registri/web.richieste")" -le 30 ] && grep -q " righe=20 " "$DATI/registri/web.richieste"'
echo 503 > "$DATI/registri/web.stato"
RIFIUTATE=$(curl -s -o /dev/null -w "%{http_code}" "$U/index.psp")
curl -s -o /dev/null "$U/index.psp?[1-5]"
for i in 1 2 3 4 5 6 7 8 9 10 11 12 13 14 15 16; do grep -q "appender web non è riuscito" "$DATI/registri/uscita-http.txt" && break; sleep 0.5; done
ok "appender Http: un raccoglitore che risponde 503 non ferma le pagine, e il server dice quante righe non sono state prese e perché" '[ "$RIFIUTATE" = 200 ] && grep -q "^registri: l.appender web non è riuscito a scrivere [0-9]* eventi (.*): HTTP 503$" "$DATI/registri/uscita-http.txt"'
kill -TERM $SERVER 2>/dev/null; wait $SERVER 2>/dev/null
kill $RACCOLTA 2>/dev/null; wait $RACCOLTA 2>/dev/null
"$PSPD" --root="$DATI/lento" --port="$PORTA" --log-level=error > "$DATI/registri/uscita.txt" 2>&1 &
SERVER=$!
for tentativo in 1 2 3 4 5 6 7 8 9 10; do curl -s -o /dev/null "$U/index.psp" && break; sleep 0.3; done
curl -s -o /dev/null "$U/rotta.psp"
ok "senza file dei registri tutto va sull uscita, com era: con --log-level=error solo l errore della pagina" '[ "$(cat "$DATI/registri/uscita.txt" | wc -l)" = 1 ] && grep -q "^rotta.psp(1,[0-9]*): errore di esecuzione" "$DATI/registri/uscita.txt"'
kill -TERM $SERVER 2>/dev/null; wait $SERVER 2>/dev/null

# tempo massimo delle connessioni: con --read-timeout=1 chi tace per un secondo viene chiuso
"$PSPD" --root="$DATI/lento" --port="$PORTA" --quiet --read-timeout=1 > /dev/null 2>&1 &
SERVER=$!
for tentativo in 1 2 3 4 5 6 7 8 9 10; do curl -s -o /dev/null "$U/index.psp" && break; sleep 0.3; done
python3 "$HERE/tools/silenzio.py" "$PORTA" 1; ERRORI=$((ERRORI + $?))
ok "dopo le connessioni chiuse per silenzio il server risponde ancora" '[ "$(stato index.psp)" = 200 ]'
kill -TERM $SERVER 2>/dev/null; wait $SERVER 2>/dev/null
"$PSPD" --root="$DATI/lento" --port="$PORTA" --quiet --read-timeout=mai > /dev/null 2>&1; ESITO=$?
ok "--read-timeout che non è un numero: il server non parte, esito 2" '[ $ESITO = 2 ]'

# riduzione delle immagini (libgd): un server a parte sulle pagine di confronto, molte riduzioni
# insieme, e la memoria che non cresce (ogni richiesta a immagini.psp riduce sei volte)
PORTA_IMMAGINI="${PORTA_IMMAGINI:-8197}"
mkdir -p "$DATI/ridotte"
"$PSPD" --root="$HERE/tests/pagine" --port="$PORTA_IMMAGINI" --dev --quiet --uploads="$DATI/ridotte" &
RIDUTTORE=$!
UI="http://127.0.0.1:$PORTA_IMMAGINI"
for tentativo in 1 2 3 4 5 6 7 8 9 10; do curl -s -o /dev/null "$UI/stile.css" && break; sleep 0.3; done
riduzioni() { seq "$1" "$2" | xargs -P 4 -I{} curl -s -o /dev/null -F "foto=@$FOTO" "$UI/immagini.psp?base=giro{}&larga=150&alta=100"; }
ok "immagine ridotta e tagliata: misure giuste, girata secondo la fotocamera" 'curl -s -F "foto=@$FOTO" "$UI/immagini.psp?base=una&larga=200&alta=200" > "$DATI/ridotta.txt"; grep -q "^una-r.jpg: si \[image/jpeg\] 133x200$" "$DATI/ridotta.txt" && grep -q "^una-t.png: si \[image/png\] 200x200$" "$DATI/ridotta.txt" && [ "$(stat -c %a "$DATI/ridotte/una-r.jpg")" = 640 ]'
ok "ciò che non è un immagine intera: no, e nessun file" 'head -c 2000 "$FOTO" > "$DATI/tronca.jpg"; curl -s -F "foto=@$DATI/tronca.jpg" "$UI/immagini.psp?base=tronca&larga=50&alta=50" | grep -q "^tronca-r.jpg: no$" && [ ! -e "$DATI/ridotte/tronca-r.jpg" ] && [ ! -e "$DATI/ridotte/tronca-t.png" ]'
if [ -r "/proc/$RIDUTTORE/status" ]; then
  memoria_riduttore() { grep VmRSS "/proc/$RIDUTTORE/status" | tr -s ' \t' ' ' | cut -d' ' -f2; }
  # il riscaldamento è lungo: la memoria sale finché ogni thread del server ha fatto la sua prima
  # riduzione (misurato: ferma a 29 MB da 500 a 4000 richieste), poi non deve più crescere
  riduzioni 1 500; PRIMA=$(memoria_riduttore); riduzioni 501 800; DOPO=$(memoria_riduttore)
  ok "memoria dopo altre 1800 riduzioni, quattro alla volta: non cresce (da $PRIMA a $DOPO kB)" '[ $((DOPO - PRIMA)) -lt 3000 ] && [ "$(ls "$DATI/ridotte" | grep -c "^giro.*-t.png$")" = 800 ] && kill -0 $RIDUTTORE'
fi
kill -TERM $RIDUTTORE 2>/dev/null; wait $RIDUTTORE 2>/dev/null

# classi dichiarate nelle pagine (tests/pagine-classi; sul ramo fpc non ci sono: non va al server per Free
# Pascal): oggetti, errori con la loro riga, e la memoria che non cresce anche se ogni richiesta
# lascia mille oggetti che si tengono a due a due
PORTA_CLASSI="${PORTA_CLASSI:-8197}"
rm -f "$DATI/classi-sessioni.dat" "$DATI/classi-cookie.txt"
"$PSPD" --root="$HERE/tests/pagine-classi" --port="$PORTA_CLASSI" --dev --quiet --sessions="$DATI/classi-sessioni.dat" &
CLASSI=$!
CC="$DATI/classi-cookie.txt"
UC="http://127.0.0.1:$PORTA_CLASSI"
for tentativo in 1 2 3 4 5 6 7 8 9 10; do curl -s -o /dev/null "$UC/classi.psp" && break; sleep 0.3; done
ok "classi nella pagina: costruttore, metodi, oggetti in un array, lo stesso oggetto da due variabili" 'curl -s "$UC/classi.psp?cliente=Ada&latte=2" > "$DATI/classi.txt"; grep -q "^cliente Ada$" "$DATI/classi.txt" && grep -q "^4 x pane = 10.00$" "$DATI/classi.txt" && grep -q "^2 x latte = 2.40$" "$DATI/classi.txt" && grep -q "^pezzi 6 totale 12.40$" "$DATI/classi.txt" && grep -q "^stesso oggetto True, anello 500, vuoto False$" "$DATI/classi.txt"'
ok "un oggetto mai creato: 500 con la riga della pagina, e il server continua" 'curl -s "$UC/errore-nil.psp" | grep -q "errore-nil.psp(2,4): errore di esecuzione: l.*oggetto è nil: va creato con tconto.Create" && [ "$(curl -s -o /dev/null -w "%{http_code}" "$UC/classi.psp")" = 200 ]'
ok "un membro che la classe non ha: errore di compilazione con riga e colonna" 'curl -s "$UC/errore-classe.psp" | grep -q "errore-classe.psp(2,34): errore di compilazione: tconto non ha il membro «manca»"'
ok "un oggetto della pagina in sessione: una pagina lo mette, un altra lo ritrova con array e oggetti dentro" 'curl -s -c "$CC" "$UC/sessione-mette.psp?cliente=Ada&articolo=pane&pezzi=2" | grep -q "^messo: 1 righe$" && curl -s -b "$CC" "$UC/sessione-mette.psp?cliente=Ada+%3Cb%3E&articolo=latte%3B+3%3Ax&pezzi=3" | grep -q "^messo: 2 righe$" && curl -s -b "$CC" "$UC/sessione-legge.psp" > "$DATI/classi-sessione.txt"; grep -q "^cliente Ada &lt;b&gt;$" "$DATI/classi-sessione.txt" && grep -q "^2 x pane$" "$DATI/classi-sessione.txt" && grep -q "^3 x latte; 3:x$" "$DATI/classi-sessione.txt" && grep -q "^pezzi 5$" "$DATI/classi-sessione.txt"'
ok "un altro visitatore non ha quell oggetto: trova nil e ne crea uno suo" 'curl -s "$UC/sessione-legge.psp" | grep -q "^pezzi 0$"'
ok "un oggetto della pagina in Application: è di tutti i visitatori" 'curl -s "$UC/applicazione.psp?chi=uno" | grep -q "^visite 1, ultimo uno$" && curl -s "$UC/applicazione.psp?chi=due" | grep -q "^visite 2, ultimo due$"'
ok "un oggetto conservato letto in una variabile di un altra classe: errore con la riga" 'curl -s -b "$CC" "$UC/errore-altra-classe.psp" | grep -q "errore-altra-classe.psp(3,3): errore di esecuzione: tipo non compatibile: atteso taltra, trovato tspesa"'
ok "ereditarietà: virtual e override, inherited nei costruttori e nelle funzioni, is" 'curl -s "$UC/eredita.psp?lato=3" > "$DATI/eredita.txt"; grep -q "^rettangolo di area 7.00$" "$DATI/eredita.txt" && grep -q "^quadrato di area 9.00 (lato 3.0)$" "$DATI/eredita.txt" && grep -q "^cerchio di area 3.14$" "$DATI/eredita.txt" && grep -q "^totale 19.14, rettangoli 2$" "$DATI/eredita.txt"'
ok "proprietà e visibilità: lettura da un campo, scrittura da un metodo, protected ridefinito" 'curl -s "$UC/proprieta.psp?nome=ada" > "$DATI/proprieta.txt"; grep -q "^Ada: 60.00, altri 60 False, movimenti 1$" "$DATI/proprieta.txt" && grep -q "^Grande: 60.00, altri 60 True, movimenti 2$" "$DATI/proprieta.txt" && grep -q "^Rinominato$" "$DATI/proprieta.txt"'
ok "un campo private usato dalla pagina: errore di compilazione con riga e colonna" 'curl -s "$UC/errore-private.psp" | grep -q "errore-private.psp(3,10): errore di compilazione: fsaldo è «private» in tconto"'
ok "un metodo abstract mai ridefinito: errore di esecuzione con la riga" 'curl -s "$UC/errore-astratto.psp" | grep -q "errore-astratto.psp(3,[0-9]*): errore di esecuzione: metodo «abstract» mai ridefinito: tfigura.area"'
ok "interfacce: oggetti di classi diverse nello stesso array, is con un interfaccia, da una all altra" 'curl -s "$UC/interfacce.psp?sconto=10" > "$DATI/interfacce.txt"; grep -q "^4 x pane = 9.00 (scontabile)$" "$DATI/interfacce.txt" && grep -q "^espresso = 6.00$" "$DATI/interfacce.txt" && grep -q "^totale 22.00$" "$DATI/interfacce.txt"'
ok "una classe senza un metodo dell interfaccia: errore di compilazione con riga e colonna" 'curl -s "$UC/errore-interfaccia.psp" | grep -q "errore-interfaccia.psp(2,21): errore di compilazione: tarticolo non ha il metodo «importo» dell.*interfaccia ivoce"'
if [ -r "/proc/$CLASSI/status" ]; then
  memoria_classi() { grep VmRSS "/proc/$CLASSI/status" | tr -s ' \t' ' ' | cut -d' ' -f2; }
  giri_classi() { seq "$1" | xargs -P 8 -I{} curl -s -o /dev/null "$UC/classi.psp?cliente={}"; }
  giri_classi 2000; PRIMA=$(memoria_classi); giri_classi 6000; DOPO=$(memoria_classi)
  ok "classi: la memoria non cresce in 6000 richieste, 6 milioni di oggetti (da $PRIMA a $DOPO kB)" '[ $((DOPO - PRIMA)) -lt 1500 ] && kill -0 $CLASSI'
  giri_conservati() { seq "$1" | xargs -P 8 -I{} sh -c "curl -s -o /dev/null -b '$CC' $UC/sessione-legge.psp; curl -s -o /dev/null '$UC/applicazione.psp?chi={}'"; }
  giri_conservati 1000; PRIMA=$(memoria_classi); giri_conservati 3000; DOPO=$(memoria_classi)
  ok "oggetti conservati: la memoria non cresce in 8000 letture e scritture, e nessuna visita si perde (da $PRIMA a $DOPO kB)" '[ $((DOPO - PRIMA)) -lt 1500 ] && kill -0 $CLASSI && curl -s "$UC/applicazione.psp?chi=fine" | grep -q "^visite 4003, ultimo fine$"'
fi
kill -TERM $CLASSI 2>/dev/null; wait $CLASSI 2>/dev/null
# le sessioni su file: l'oggetto conservato sopravvive al riavvio del server
"$PSPD" --root="$HERE/tests/pagine-classi" --port="$PORTA_CLASSI" --dev --quiet --sessions="$DATI/classi-sessioni.dat" &
CLASSI=$!
for tentativo in 1 2 3 4 5 6 7 8 9 10; do curl -s -o /dev/null "$UC/classi.psp" && break; sleep 0.3; done
ok "sessioni su file: dopo il riavvio l oggetto in sessione c è ancora" 'curl -s -b "$CC" "$UC/sessione-legge.psp" | grep -q "^pezzi 5$" && curl -s -b "$CC" "$UC/sessione-legge.psp" | grep -q "^3 x latte; 3:x$"'
kill -TERM $CLASSI 2>/dev/null; wait $CLASSI 2>/dev/null

# le migrazioni (tests/migrazioni: tre file SQL numerati e uno .psp, scritto in Pascal): applicate all'avvio, una volta sola; lo
# stato senza toccare la base; un file sbagliato ferma l'avvio e di lui non resta nulla
PORTA_MIGRA="${PORTA_MIGRA:-8194}"
UM="http://127.0.0.1:$PORTA_MIGRA"
mkdir -p "$DATI/migra/sito" "$DATI/migra/sql"
cp "$HERE"/tests/migrazioni/*.sql "$HERE"/tests/migrazioni/*.psp "$DATI/migra/sql/"
printf '%s\n' "<% DB.Prepare('prova', 'select (select count(*) from note) as note, quante from conti'); Write('note ' + IntToStr(DB.FieldInt('note')) + ', contate ' + IntToStr(DB.FieldInt('quante'))); %>" > "$DATI/migra/sito/index.psp"
# un vettore e non una funzione: avviata in sottofondo, una funzione darebbe in $! una shell e non il server
MIGRA_CMD=("$PSPD" --root="$DATI/migra/sito" --port="$PORTA_MIGRA" --db="prova=$DATI/migra/base.sqlite" --migrations="prova=$DATI/migra/sql")
ok "migrazioni: lo stato di una base nuova dice che cosa manca (esce con 1) e non la tocca; --no-migrate parte senza applicarle" '"${MIGRA_CMD[@]}" --migrate-status > "$DATI/migra/stato.txt"; [ $? = 1 ] && [ "$(grep -c ": da applicare$" "$DATI/migra/stato.txt")" = 4 ] && [ ! -s "$DATI/migra/base.sqlite" ] && { "${MIGRA_CMD[@]}" --no-migrate --quiet & SENZA=$!; for tentativo in 1 2 3 4 5 6 7 8 9 10; do curl -s -o /dev/null "$UM/" && break; sleep 0.3; done; ESITO="$(curl -s -o /dev/null -w "%{http_code}" "$UM/")"; kill -TERM $SENZA 2>/dev/null; wait $SENZA 2>/dev/null; [ "$ESITO" = 500 ]; } 2>/dev/null'
"${MIGRA_CMD[@]}" > "$DATI/migra/avvio.txt" 2>&1 &
MIGRA=$!
for tentativo in 1 2 3 4 5 6 7 8 9 10; do curl -s -o /dev/null "$UM/" && break; sleep 0.3; done
ok "migrazioni: applicate all avvio nell ordine dei numeri, col trigger intero, i punti e virgola nei testi e una scritta in Pascal (.psp)" 'grep -q "^migrazioni di prova: 001_note.sql applicata$" "$DATI/migra/avvio.txt" && grep -q "^migrazioni di prova: 003_colonna.sql applicata$" "$DATI/migra/avvio.txt" && grep -q "^migrazioni di prova: 004_da_pascal.psp applicata$" "$DATI/migra/avvio.txt" && [ "$(curl -s "$UM/")" = "note 4, contate 4" ]'
kill -TERM $MIGRA 2>/dev/null; wait $MIGRA 2>/dev/null
printf '%s\n' "insert into note (testo) values ('la quarta');" "insert into non_esiste (x) values (1);" > "$DATI/migra/sql/005_rotta.sql"
ok "migrazioni: un file sbagliato ferma l avvio col file e la riga, e di lui non resta nulla; corretto, riparte da lì" '"${MIGRA_CMD[@]}" > "$DATI/migra/rotta.txt" 2>&1; [ $? = 2 ] && grep -q "migrazione 005_rotta.sql (base prova), riga 2: no such table: non_esiste (di questa migrazione non è rimasto nulla)" "$DATI/migra/rotta.txt" && ! grep -q "applicata" "$DATI/migra/rotta.txt" && printf "%s\n" "insert into note (testo) values (\"la quarta\");" > "$DATI/migra/sql/005_rotta.sql" && { "${MIGRA_CMD[@]}" --quiet & MIGRA=$!; for tentativo in 1 2 3 4 5 6 7 8 9 10; do curl -s -o /dev/null "$UM/" && break; sleep 0.3; done; RISPOSTA="$(curl -s "$UM/")"; kill -TERM $MIGRA 2>/dev/null; wait $MIGRA 2>/dev/null; [ "$RISPOSTA" = "note 5, contate 5" ]; } && "${MIGRA_CMD[@]}" --migrate-status > "$DATI/migra/stato.txt" && [ "$(grep -c ": applicata (20" "$DATI/migra/stato.txt")" = 5 ]'

# oggetti del sito (pspbean): il programma «negozio» (examples/negozio, compilato da build.sh)
# sulle pagine di confronto; molte richieste insieme e la memoria che non cresce
NEGOZIO="${NEGOZIO:-$HERE/examples/negozio/target/negozio}"
if [ -x "$NEGOZIO" ]; then
  PORTA_NEGOZIO="${PORTA_NEGOZIO:-8197}"
  "$NEGOZIO" --root="$HERE/tests/pagine-oggetti" --port="$PORTA_NEGOZIO" --dev --quiet &
  NEGOZIANTE=$!
  UN="http://127.0.0.1:$PORTA_NEGOZIO"
  for tentativo in 1 2 3 4 5 6 7 8 9 10; do curl -s -o /dev/null "$UN/oggetti.psp" && break; sleep 0.3; done
  CN="$DATI/barattolo-negozio"
  ok "oggetti del sito: il carrello resta nella sessione, il listino è di tutti" 'curl -s -c "$CN" "$UN/oggetti.psp?azione=aggiungi&articolo=pane&quanti=3" | grep -q "^1: 3 x pane a 2.50 = 7.50$" && curl -s -b "$CN" "$UN/oggetti.psp?azione=aggiungi&articolo=latte" | grep -q "^pezzi 4 righe 2$" && curl -s "$UN/oggetti.psp" | grep -q "^pezzi 0 righe 0$"'
  ok "un errore dell oggetto: 500 con la riga della pagina, e il server continua" 'curl -s "$UN/errore-oggetto.psp" | grep -q "errore-oggetto.psp(2,4): errore di esecuzione: .*quantità non valida" && [ "$(curl -s -o /dev/null -w "%{http_code}" "$UN/oggetti.psp")" = 200 ]'
  # 400 visitatori, ognuno aggiunge due volte: nessun carrello perso né mescolato
  visitatore() { local barattolo="$DATI/v$1"; curl -s -o /dev/null -c "$barattolo" "$UN/oggetti.psp?azione=aggiungi&articolo=pane&quanti=$1"; curl -s -b "$barattolo" "$UN/oggetti.psp?azione=aggiungi&articolo=latte" | grep -c "^pezzi $(($1 + 1)) righe 2$"; rm -f "$barattolo"; }
  export -f visitatore; export DATI UN
  ok "400 visitatori insieme: a ognuno il suo carrello" '[ "$(seq 400 | xargs -P 20 -I{} bash -c "visitatore {}" | grep -c "^1$")" = 400 ]'
  if [ -r "/proc/$NEGOZIANTE/status" ]; then
    memoria_negozio() { grep VmRSS "/proc/$NEGOZIANTE/status" | tr -s ' \t' ' ' | cut -d' ' -f2; }
    giri() { seq "$1" | xargs -P 8 -I{} curl -s -o /dev/null -b "$CN" "$UN/oggetti.psp?azione=presi"; }
    giri 2000; PRIMA=$(memoria_negozio); giri 6000; DOPO=$(memoria_negozio)
    ok "oggetti del sito: la memoria non cresce in 6000 richieste (da $PRIMA a $DOPO kB)" '[ $((DOPO - PRIMA)) -lt 1500 ] && kill -0 $NEGOZIANTE'
  fi
  kill -TERM $NEGOZIANTE 2>/dev/null; wait $NEGOZIANTE 2>/dev/null
else
  ok "c'è il programma negozio ($NEGOZIO: ./build.sh)" 'false'
fi

# controller e viste: lo scheletro (examples/scheletro), con la sua prova e poi
# sotto carico (ognuno il suo avviso, la memoria che non cresce)
SCHELETRO="${SCHELETRO:-$HERE/examples/scheletro/target/scheletro}"
if [ -x "$SCHELETRO" ]; then
  SITO="$HERE/examples/scheletro"
  ok "lo scheletro (controller e viste): la sua prova" '"$HERE/tools/livetest.sh" "$SITO/target/TestRunner" 9 > "$DATI/scheletro.txt" 2>&1' || tail -20 "$DATI/scheletro.txt"
  PORTA_SCHELETRO="${PORTA_SCHELETRO:-8197}"
  "$SCHELETRO" --root="$SITO/www" --views="$SITO/views" --context="$SITO/context.xml" --port="$PORTA_SCHELETRO" --db="scheletro=$DATI/scheletro.sqlite" --quiet &
  CUSTODE=$!
  US="http://127.0.0.1:$PORTA_SCHELETRO"
  for tentativo in 1 2 3 4 5 6 7 8 9 10; do curl -s -o /dev/null "$US/stile.css" && break; sleep 0.3; done
  # 200 visitatori insieme: ognuno scrive un appunto e, seguendo il reindirizzamento, vede il suo avviso e il suo titolo
  scrive() { local barattolo="$DATI/s$1" gettone
    gettone="$(curl -s -c "$barattolo" "$US/" | grep -o 'name="token" value="[0-9a-f]*"' | head -1 | cut -d'"' -f4)"
    curl -s -L -b "$barattolo" -c "$barattolo" --data-urlencode "token=$gettone" --data-urlencode "titolo=visitatore $1" "$US/" \
      | grep -c -E "Appunto salvato|<h1>visitatore $1</h1>"; rm -f "$barattolo"; }
  export -f scrive; export DATI US
  ok "200 visitatori insieme: a ognuno il suo appunto e il suo avviso" '[ "$(seq 200 | xargs -P 16 -I{} bash -c "scrive {}" | grep -c "^2$")" = 200 ]'
  ok "tutti gli appunti sono in elenco" '[ "$(curl -s "$US/" | grep -o "href=\"nota/[0-9]*\">visitatore" | wc -l)" = 200 ]'
  if [ -r "/proc/$CUSTODE/status" ]; then
    memoria_scheletro() { grep VmRSS "/proc/$CUSTODE/status" | tr -s ' \t' ' ' | cut -d' ' -f2; }
    # una vista con dati, una pagina 404 delle viste, un modulo rifiutato (403)
    giri_scheletro() { seq "$1" | xargs -P 8 -I{} sh -c "curl -s -o /dev/null $US/nota/7; curl -s -o /dev/null $US/nota/99999; curl -s -o /dev/null -d titolo=x $US/"; }
    giri_scheletro 1500; PRIMA=$(memoria_scheletro); giri_scheletro 3000; DOPO=$(memoria_scheletro)
    ok "controller e viste: la memoria non cresce in 9000 richieste (da $PRIMA a $DOPO kB)" '[ $((DOPO - PRIMA)) -lt 1500 ] && kill -0 $CUSTODE'
  fi
  kill -TERM $CUSTODE 2>/dev/null; wait $CUSTODE 2>/dev/null
else
  ok "c'è il programma scheletro ($SCHELETRO: ./build.sh)" 'false'
fi

# un sito con controller e viste: la bottega (negozio e area riservata, viste con le classi nelle
# pagine); la sua prova, intera, poi sotto carico
BOTTEGA="${BOTTEGA:-$HERE/examples/bottega/target/bottega}"
if [ -x "$BOTTEGA" ]; then
  SITO="$HERE/examples/bottega"
  PORTA_BOTTEGA="${PORTA_BOTTEGA:-8197}"
  # (in Pascal, col modulo testclient: tools/livetest.sh pretende il conto delle verifiche)
  ok "la bottega: la sua prova, intera" '"$HERE/tools/livetest.sh" "$SITO/target/TestRunner" 254 > "$DATI/bottega.txt" 2>&1 || { tail -30 "$DATI/bottega.txt"; false; }'
  mkdir -p "$DATI/bottega-posta" "$DATI/bottega-caricati"
  # l'amministratore della prova: nome e parola valgono solo per questo server, su questa base
  export BOTTEGA_ADMIN=prova BOTTEGA_ADMIN_PASSWORD=parola-solo-per-la-prova
  "$BOTTEGA" --uploads="$DATI/bottega-caricati" --root="$SITO/www" --views="$SITO/views" --context="$SITO/context.xml" --port="$PORTA_BOTTEGA" --db="bottega=$DATI/bottega.sqlite" --mail="dir:$DATI/bottega-posta" --mail-from=bottega@example.com --quiet &
  BOTTEGAIO=$!
  unset BOTTEGA_ADMIN BOTTEGA_ADMIN_PASSWORD
  UB="http://127.0.0.1:$PORTA_BOTTEGA"
  for tentativo in $(seq 40); do curl -s -o /dev/null "$UB/stile.css" && break; sleep 0.3; done
  # 40 visitatori insieme, ognuno compra un prodotto diverso fino alla pagina di ringraziamento:
  # a ognuno il suo ordine (il suo nome, il suo prodotto), e nessun codice dato due volte
  compra() { local barattolo="$DATI/b$1" gettone pagina
    gettone="$(curl -s -c "$barattolo" "$UB/prodotto/$1" -L | grep -o 'name="token" value="[0-9a-f]*"' | head -1 | cut -d'"' -f4)"
    curl -s -o /dev/null -b "$barattolo" -c "$barattolo" --data-urlencode "token=$gettone" -d azione=aggiungi -d "id=$1" -d quanti=1 "$UB/carrello"
    curl -s -o /dev/null -b "$barattolo" -c "$barattolo" --data-urlencode "token=$gettone" -d nome=Cliente -d "cognome=Numero$1" \
      -d "email=cliente$1@example.com" --data-urlencode 'indirizzo=Via Roma 1' -d citta=Torino -d paese=IT -d cap=10121 -d provincia=TO "$UB/checkout"
    pagina="$(curl -s -L -b "$barattolo" -c "$barattolo" --data-urlencode "token=$gettone" -d sped=standard -d modo=carta -w '\nINDIRIZZO %{url_effective}\n' "$UB/conferma")"
    rm -f "$barattolo"
    if echo "$pagina" | grep -q "Cliente Numero$1<br>" && echo "$pagina" | grep -q "cliente$1@example.com" && [ "$(echo "$pagina" | grep -c "<th>1 × ")" = 1 ]; then
      echo "$pagina" | grep '^INDIRIZZO ' | sed 's|.*/grazie/|ordine |'
    else echo "mancato $1"; fi; }
  export -f compra; export DATI UB
  seq 40 | xargs -P 12 -I{} bash -c "compra {}" > "$DATI/bottega-ordini.txt"
  ok "40 visitatori insieme: a ognuno il suo ordine, 40 codici diversi" '[ "$(grep -c "^ordine BT" "$DATI/bottega-ordini.txt")" = 40 ] && [ "$(sort -u "$DATI/bottega-ordini.txt" | wc -l)" = 40 ]'
  ok "40 conferme per posta, una per cliente" '[ "$(cat "$DATI/bottega-posta"/*.eml 2>/dev/null | grep -i "^To: " | sort -u | wc -l)" = 40 ]'
  # area riservata: 12 foto caricate insieme su 12 prodotti diversi, tre immagini di misure diverse a rotazione;
  # a ogni prodotto la sua (la misura grande dice quale), 36 file ridotti e 12 originali, nessuno scambiato
  BA="$DATI/b-admin"; IMMAGINI="$HERE/tests/immagini"
  GA="$(curl -s -c "$BA" "$UB/admin/entra" | grep -o 'name="token" value="[0-9a-f]*"' | head -1 | cut -d'"' -f4)"
  curl -s -o /dev/null -b "$BA" -c "$BA" --data-urlencode "token=$GA" -d nome=prova -d parola=parola-solo-per-la-prova "$UB/admin/entra"
  # chi comanda deve attivare il secondo fattore prima di entrare: la chiave la mostra la pagina, il codice lo calcola tools/codice.py
  curl -s -o /dev/null -b "$BA" -c "$BA" "$UB/admin/attiva"
  curl -s -o /dev/null -b "$BA" -c "$BA" --data-urlencode "token=$GA" -d codice="$(python3 "$HERE/tools/codice.py" "$DATI/bottega.sqlite" prova)" "$UB/admin/attiva"
  GA="$(curl -s -b "$BA" "$UB/admin/prodotti/1" | grep -o 'name="token" value="[0-9a-f]*"' | head -1 | cut -d'"' -f4)"
  foto_di() { case $(($1 % 3)) in 0) echo "dritta.jpg image/jpeg 480x320";; 1) echo "trasparente.png image/png 400x300";; *) echo "girata.jpg image/jpeg 320x480";; esac; }
  carica_foto() { set -- "$1" $(foto_di "$1"); curl -s -o /dev/null -w '%{http_code}\n' -b "$BA" -F "token=$GA" -F azione=foto -F "foto=@$IMMAGINI/$2;type=$3" "$UB/admin/prodotti/$1"; }
  export -f carica_foto foto_di; export BA GA IMMAGINI
  seq 12 | xargs -P 6 -I{} bash -c "carica_foto {}" > "$DATI/bottega-caricamenti.txt"
  foto_giuste() { local prodotto numero attesa file
    for prodotto in $(seq 12); do
      numero="$(python3 -c 'import sqlite3, sys; riga = sqlite3.connect(sys.argv[1]).execute("select id from foto where prodotto_id = ?", (sys.argv[2],)).fetchall(); print(riga[0][0] if len(riga) == 1 else 0)' "$DATI/bottega.sqlite" "$prodotto")"
      set -- $(foto_di "$prodotto"); attesa="$3"; file="$DATI/bottega-caricati/foto-$numero-grande.jpg"
      [ -f "$file" ] && [ "$(file -b "$file" | grep -o '[0-9]\+ *x *[0-9]\+' | tail -1 | tr -d ' ')" = "$attesa" ] || return 1
    done; }
  ok "12 foto caricate insieme: 12 risposte 302, 36 misure e 12 originali" '[ "$(grep -c "^302$" "$DATI/bottega-caricamenti.txt")" = 12 ] && [ "$(ls "$DATI/bottega-caricati" | grep -c "^foto-[0-9]*-\(mini\|media\|grande\).jpg$")" = 36 ] && [ "$(ls "$DATI/bottega-caricati" | grep -c "^originale-foto-")" = 12 ]'
  ok "12 foto caricate insieme: a ogni prodotto la sua" 'foto_giuste'
  if [ -r "/proc/$BOTTEGAIO/status" ]; then
    memoria_bottega() { grep VmRSS "/proc/$BOTTEGAIO/status" | tr -s ' \t' ' ' | cut -d' ' -f2; }
    # home, una categoria, una scheda, il listino, una foto disegnata, un modulo senza token (403)
    giri_bottega() { seq "$1" | xargs -P 8 -I{} sh -c "curl -s -o /dev/null $UB/; curl -s -o /dev/null '$UB/categoria/cucina?p=2'; curl -s -o /dev/null $UB/cucina/padella-in-ferro-28-cm; curl -s -o /dev/null '$UB/listino?o=prezzo'; curl -s -o /dev/null $UB/foto/3/3; curl -s -o /dev/null -d azione=aggiungi $UB/carrello"; }
    giri_bottega 500; PRIMA=$(memoria_bottega); giri_bottega 1000; DOPO=$(memoria_bottega)
    ok "bottega: la memoria non cresce in 6000 richieste (da $PRIMA a $DOPO kB)" '[ $((DOPO - PRIMA)) -lt 1500 ] && kill -0 $BOTTEGAIO'
    # foto caricata e tolta, e le misure rifatte, tante volte: nulla resta sul disco, e in memoria non
    # restano le immagini (una sola persa a giro sarebbero decine di MB; qualche MB nei primi giri
    # è la base che cresce col registro, poi si ferma: misurato su 1500 giri)
    giri_foto() { local giro; for giro in $(seq "$1"); do
        curl -s -o /dev/null -b "$BA" -F "token=$GA" -F azione=foto -F "foto=@$IMMAGINI/dritta.jpg;type=image/jpeg" "$UB/admin/prodotti/20"
        curl -s -o /dev/null -b "$BA" --data-urlencode "token=$GA" -d azione=rigenera "$UB/admin/prodotti/20"
        curl -s -o /dev/null "$UB/foto/20/1/grande"
        curl -s -o /dev/null -b "$BA" --data-urlencode "token=$GA" -d azione=togli-foto -d posizione=1 "$UB/admin/prodotti/20"; done; }
    giri_foto 40; PRIMA=$(memoria_bottega); giri_foto 150; DOPO=$(memoria_bottega)
    ok "bottega: 150 foto caricate, rifatte e tolte, le immagini non restano in memoria (da $PRIMA a $DOPO kB) né sul disco" '[ $((DOPO - PRIMA)) -lt 4000 ] && kill -0 $BOTTEGAIO && [ "$(ls "$DATI/bottega-caricati" | wc -l)" = 48 ]'
  fi
  kill -TERM $BOTTEGAIO 2>/dev/null; wait $BOTTEGAIO 2>/dev/null
else
  ok "c'è il programma bottega ($BOTTEGA: ./build.sh)" 'false'
fi

# un sito intero: l'acquisto di prova dell'emporio (examples/emporio), global.psp, indirizzi con parametri, dati, carrello, ordine, posta, sitemap
kill -TERM $SERVER 2>/dev/null; wait $SERVER 2>/dev/null
# (in Pascal: pspd/src/test/pascal/emporio.livetests.pas, col server di pspd/target)
"$HERE/tools/livetest.sh" "$HERE/pspd/target/TestRunner" 57 --suite TEmporioLiveTests > "$DATI/emporio.txt" 2>&1; ESITO_EMPORIO=$?
ok "l'emporio: acquisto di prova completo ($(grep -c '^ok ' "$DATI/emporio.txt") verifiche)" '[ "$ESITO_EMPORIO" = 0 ]' \
  || grep -v '^ok ' "$DATI/emporio.txt" | head -20

if [ $ERRORI = 0 ]; then echo "TUTTO OK"; else echo "$ERRORI ERRORI"; fi
exit $ERRORI
