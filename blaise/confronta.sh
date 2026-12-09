#!/bin/bash
# Stessa pagina, stesso risultato: avvia il server per Free Pascal e quello per Blaise sulle pagine
# di tests/pagine e pretende da tutti e due lo stesso stato, le stesse intestazioni che contano
# e lo stesso corpo, byte per byte. Di una pagina che fallisce si confrontano stato, file,
# riga, colonna e tipo dell'errore (il testo del messaggio è di ciascun interprete).
# Ultima riga attesa: TUTTO OK. Con TIENI=1 la cartella di lavoro resta, per guardare le risposte.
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
mkdir -p "$LAVORO/caricati-fpc" "$LAVORO/caricati-blaise"
"$PSPD_FPC" --root="$PAGINE" --port="$PORTA_FPC" --dev --db="prova=$LAVORO/fpc.sqlite" --log="$LAVORO/registro-fpc.txt" --uploads="$LAVORO/caricati-fpc" > "$LAVORO/fpc.log" 2>&1 &
SERVER_FPC=$!
"$PSPD_BLAISE" --root="$PAGINE" --port="$PORTA_BLAISE" --dev --quiet --db="prova=$LAVORO/blaise.sqlite" --log="$LAVORO/registro-blaise.txt" --uploads="$LAVORO/caricati-blaise" > "$LAVORO/blaise.log" 2>&1 &
SERVER_BLAISE=$!
trap 'kill -TERM $SERVER_FPC $SERVER_BLAISE 2>/dev/null; wait $SERVER_FPC $SERVER_BLAISE 2>/dev/null; [ -n "${TIENI:-}" ] && echo "lavoro: $LAVORO" || rm -rf "$LAVORO"' EXIT
for porta in $PORTA_FPC $PORTA_BLAISE; do
  for tentativo in $(seq 20); do curl -s -o /dev/null "http://127.0.0.1:$porta/stile.css" && break; sleep 0.3; done
done

for server in $SERVER_FPC $SERVER_BLAISE; do
  kill -0 $server 2>/dev/null || { echo "un server non parte: le porte $PORTA_FPC e $PORTA_BLAISE sono libere?"; exit 1; }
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
    grep -i -E '^(content-type|location|x-prova|set-cookie|cache-control|allow|content-disposition):' "$LAVORO/$nome.head" | tr -d '\r' \
      | tr 'A-Z' 'a-z' | sed -E 's/ [0-9]{2}:[0-9]{2}:[0-9]{2} gmt/ ora gmt/; s/(pspsessionid|pspcsrf)=[0-9a-f]{32,}/\1=…/' | sort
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
    utf8.psp utilita.psp numeri-formati.psp divisione.psp stile.css manca.psp before.psp parti/testa.inc _riservata/segreta.psp ../psptests.pas; do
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
# l'indirizzo del visitatore: senza --trust-proxy ciò che dice X-Forwarded-For non conta
confronta indirizzo.psp
confronta indirizzo.psp -H 'X-Forwarded-For: 203.0.113.7'
confronta 'indirizzo.psp?cookie=1' -H 'X-Forwarded-Proto: https'
confronta stile.css -X DELETE

# dati: ogni server ha la sua base SQLite, vuota all'avvio (--db=prova=…)
confronta dati.psp
confronta dati.psp
confronta dati-query.psp
confronta dati-query.psp
for passo in crea conferma annulla aperta conta sbagli conta; do
  confronta "dati-transazione.psp?passo=$passo"
done
confronta errore-dati.psp
confronta errore-dati-fine.psp
confronta 'dati-transazione.psp?passo=dopo-l-errore'

# ---- file caricati: ogni server ha la sua cartella (--uploads), vuota all'avvio ----
IMMAGINI="$HERE/../tests/immagini"
printf 'solo testo\n' > "$LAVORO/nota.txt"; : > "$LAVORO/vuoto.bin"; printf '%%PDF-1.4 finto' > "$LAVORO/finto.pdf"
printf 'PK\003\004 finto' > "$LAVORO/finto.zip"; printf '<%% Write(1); %%>' > "$LAVORO/cattiva.psp"
head -c 300000 /dev/urandom > "$LAVORO/grande.bin"
confronta 'caricati.psp?salva=1&q=x' -F "allegato=@$LAVORO/nota.txt" -F testo=ciao
for immagine in dritta.jpg girata.jpg grigia.jpg progressiva.jpg trasparente.png tavolozza.gif perdita.webp senza-perdita.webp trasparente.webp animata.webp; do
  confronta 'caricati.psp?salva=1' -F "foto=@$IMMAGINI/$immagine"
done
# due file nello stesso campo e un campo ripetuto: nell'ordine d'invio
confronta caricati.psp -F "allegato=@$LAVORO/nota.txt;filename=a.txt" -F "allegato=@$LAVORO/finto.pdf" -F testo=uno -F testo=due
# nomi ostili: cartelle, barre rovesciate, punto iniziale, lettere accentate, una pagina, virgolette
confronta 'caricati.psp?salva=1' -F "allegato=@$LAVORO/nota.txt;filename=../../etc/passwd" \
  -F "b=@$LAVORO/nota.txt;filename=C:\\Users\\ada\\foto bella.JPG" -F "c=@$LAVORO/nota.txt;filename=.htaccess" \
  -F "d=@$LAVORO/nota.txt;filename=città è.txt" -F "e=@$LAVORO/cattiva.psp" -F "f=@$LAVORO/nota.txt;filename=a\"b.txt"
# un file vuoto è un file (e si salva, vuoto); un campo file senza nome è un campo; campo vuoto
confronta 'caricati.psp?salva=1' -F "allegato=@$LAVORO/vuoto.bin" -F "senza=@$LAVORO/nota.txt;filename=" -F vuoto=
# un doppione non si sovrascrive; nome scelto dalla pagina; nomi rifiutati
confronta 'caricati.psp?salva=1' -F "allegato=@$LAVORO/nota.txt"
confronta 'caricati.psp?salva=1&come=archivio.zip' -F "allegato=@$LAVORO/finto.zip"
confronta 'caricati.psp?salva=1&come=Zeta.TXT' -F "allegato=@$LAVORO/nota.txt"
confronta 'caricati.psp?salva=1&come=..%2Ffuori.txt' -F "allegato=@$LAVORO/nota.txt"
confronta 'caricati.psp?salva=1&come=pagina.psp' -F "allegato=@$LAVORO/nota.txt"
confronta 'caricati.psp?salva=1' -F "allegato=@$LAVORO/grande.bin"
# il tipo dichiarato è una bugia, quello vero viene dai byte
confronta caricati.psp -F "allegato=@$LAVORO/nota.txt;type=image/png;filename=finta.png"
confronta caricati.psp -F testo=solo
confronta caricati.psp -d testo=solo
# un file di due soli byte (un a capo), che fcl-web scarterebbe
printf '\r\n' > "$LAVORO/acapo.txt"
confronta 'caricati.psp?salva=1' -F "allegato=@$LAVORO/acapo.txt"
# corpi fatti a mano. Non interi (400): confine sbagliato, senza chiusura, testo prima del confine,
# senza confine dichiarato. Interi: parti senza intestazioni, confine fra virgolette o seguito da un
# altro parametro, nessuna parte, corpo vuoto
confronta caricati.psp -H 'Content-Type: multipart/form-data; boundary=XYZ' --data-binary $'prima\r\n--XYZ\r\nContent-Disposition: form-data; name="testo"\r\n\r\nciao\r\n--XYZ--\r\n'
confronta caricati.psp -H 'Content-Type: multipart/form-data; boundary=XYZ; charset=utf-8' --data-binary $'--XYZ\r\nContent-Disposition: form-data; name="testo"\r\n\r\nciao\r\n--XYZ\r\nContent-Disposition: form-data; name="allegato"; filename="p.txt"\r\n\r\ncorpo\r\n--XYZ--\r\n'
confronta caricati.psp -H 'Content-Type: multipart/form-data; boundary=XYZ' --data-binary $'--XYZ--\r\n'
confronta stile.css -H 'Content-Type: multipart/form-data; boundary=XYZ' --data-binary 'tronco'
confronta manca.psp -H 'Content-Type: multipart/form-data; boundary=XYZ' --data-binary 'tronco'
confronta caricati.psp -H 'Content-Type: multipart/form-data; boundary=XYZ' --data-binary $'--ABC\r\nContent-Disposition: form-data; name="testo"\r\n\r\nciao\r\n--ABC--\r\n'
confronta caricati.psp -H 'Content-Type: multipart/form-data; boundary=XYZ' --data-binary $'--XYZ\r\nContent-Disposition: form-data; name="testo"\r\n\r\nciao\r\n--XYZ\r\nContent-Disposition: form-data; name="allegato"; filename="t.txt"\r\nContent-Type: text/plain\r\n\r\ncontenuto senza fine'
confronta caricati.psp -H 'Content-Type: multipart/form-data; boundary=XYZ' --data-binary $'--XYZ\r\nContent-Type: text/plain\r\n\r\norfano\r\n--XYZ\r\nContent-Disposition: form-data; name="allegato"; filename="senza-tipo.txt"\r\n\r\ncorpo\r\n--XYZ\r\nContent-Disposition: form-data; name=testo\r\n\r\nsenza virgolette\r\n--XYZ--\r\n'
confronta caricati.psp -H 'Content-Type: multipart/form-data; boundary="X Y"' --data-binary $'--X Y\r\nContent-Disposition: form-data; name="allegato"; filename="righe.txt"\r\n\r\nuno\r\n--X\r\n\r\ndue\r\n\r\n--X Y\r\ncontent-disposition: form-data; name="testo"\r\n\r\nvalore\r\n--X Y--\r\n'
confronta caricati.psp -H 'Content-Type: multipart/form-data; boundary=XYZ' --data-binary ''
confronta caricati.psp -H 'Content-Type: multipart/form-data' --data-binary 'abc'
# ciò che è stato salvato: elenco, tipo e misure, rilettura, cancellazione
confronta caricati-elenco.psp
for nome in nota.txt dritta.jpg girata.jpg trasparente.webp archivio.zip grande.bin Zeta.TXT manca.txt; do
  confronta "caricati-manda.psp?nome=$nome"
done
confronta 'caricati-manda.psp?nome=nota.txt&prima=1'
confronta 'caricati-manda.psp?nome=..%2Fpsptests.pas'
confronta errore-manda.psp
confronta 'caricati-elenco.psp?cancella=archivio.zip'
confronta 'caricati-elenco.psp?cancella=archivio.zip'
# le due cartelle: gli stessi file, con gli stessi byte e gli stessi permessi
for nome in fpc blaise; do
  ( cd "$LAVORO/caricati-$nome" && for file in *; do echo "$(stat -c '%a %s' "$file") $(sha256sum < "$file" | cut -c1-16) $file"; done ) > "$LAVORO/cartella-$nome.txt"
done
if [ "$(wc -l < "$LAVORO/cartella-fpc.txt")" -ge 20 ] && cmp -s "$LAVORO/cartella-fpc.txt" "$LAVORO/cartella-blaise.txt" \
    && diff -r "$LAVORO/caricati-fpc" "$LAVORO/caricati-blaise" > /dev/null; then
  echo "ok   file salvati: $(wc -l < "$LAVORO/cartella-fpc.txt") file uguali byte per byte, stessi permessi"
else
  echo "FAIL file salvati"; diff "$LAVORO/cartella-fpc.txt" "$LAVORO/cartella-blaise.txt" | head -12; ERRORI=$((ERRORI + 1))
fi

# ---- riduzione delle immagini: stesse risposte, stesse misure; i byte no (lì codice di Free
# Pascal, qui libgd), perciò dei file ridotti si confrontano tipo, misure, trasparenza e punti ----
for caso in "dritta.jpg 200 200" "girata.jpg 200 200" "girata.jpg 100 300" "trasparente.png 150 150" \
    "tavolozza.gif 90 120" "perdita.webp 1000 1000" "trasparente.webp 64 64" "senza-perdita.webp 7 300" \
    "animata.webp 100 100" "grigia.jpg 480 320" "progressiva.jpg 1 1" \
    "grande.jpg 1600 1600" "grande.jpg 200 300" "progressiva-grande.jpg 300 300" "cmyk.jpg 200 200"; do
  set -- $caso
  confronta "immagini.psp?base=${1%.*}$2&larga=$2&alta=$3" -F "foto=@$IMMAGINI/$1"
done
confronta 'immagini.psp?base=testo&larga=100&alta=100' -F "foto=@$LAVORO/nota.txt"
head -c 3000 "$IMMAGINI/dritta.jpg" > "$LAVORO/tronca.jpg"
confronta 'immagini.psp?base=tronca&larga=100&alta=100' -F "foto=@$LAVORO/tronca.jpg"
confronta 'immagini.psp?base=niente&larga=100&alta=100'
ridotti() { ( cd "$LAVORO/caricati-$1" && ls | grep -E -- '-[rtde]\.(jpg|jpeg|png)$' ); }
if [ "$(ridotti fpc | wc -l)" -ge 60 ] && [ "$(ridotti fpc)" = "$(ridotti blaise)" ]; then
  echo "ok   immagini ridotte: $(ridotti fpc | wc -l) file con gli stessi nomi"
else
  echo "FAIL immagini ridotte: nomi diversi ($(ridotti fpc | wc -l) e $(ridotti blaise | wc -l))"; ERRORI=$((ERRORI + 1))
fi
# ImageMagick 7 ha il comando magick, il 6 (Ubuntu) i comandi identify e compare
if command -v magick > /dev/null; then GUARDA="magick identify"; PARAGONA="magick compare"
elif command -v identify > /dev/null && command -v compare > /dev/null; then GUARDA=identify; PARAGONA=compare
else GUARDA=""; fi
if [ -n "$GUARDA" ]; then
  SBAGLIATE=0
  PEGGIORE=0
  for file in $(ridotti fpc); do
    forma_fpc="$($GUARDA -format '%m %wx%h %[channels] %[opaque]' "$LAVORO/caricati-fpc/$file" 2>&1)"
    forma_blaise="$($GUARDA -format '%m %wx%h %[channels] %[opaque]' "$LAVORO/caricati-blaise/$file" 2>&1)"
    # lo scarto medio fra i punti, da 0 a 1
    scarto="$($PARAGONA -metric RMSE "$LAVORO/caricati-fpc/$file" "$LAVORO/caricati-blaise/$file" null: 2>&1 | sed -n 's/.*(\(.*\)).*/\1/p')"
    if [ "$forma_fpc" != "$forma_blaise" ] || [ -z "$scarto" ] || ! awk -v s="$scarto" 'BEGIN { exit !(s + 0 < 0.02) }'; then
      echo "FAIL $file: [$forma_fpc] [$forma_blaise] scarto [$scarto]"; SBAGLIATE=$((SBAGLIATE + 1))
    fi
    PEGGIORE="$(awk -v s="$scarto" -v p="$PEGGIORE" 'BEGIN { if (s + 0 > p + 0) print s + 0; else print p + 0 }')"
  done
  if [ $SBAGLIATE = 0 ]; then
    echo "ok   immagini ridotte: stesso tipo, misure e trasparenza; scarto massimo fra i punti $PEGGIORE (tetto 0.02)"
  else
    ERRORI=$((ERRORI + SBAGLIATE))
  fi
else
  echo "nota: manca ImageMagick: i punti delle immagini ridotte non sono stati confrontati"
fi

# ---- scambi di più richieste: sessioni, token dei moduli, messaggi «flash», Application ----
# Ogni server ha il suo barattolo di cookie. Identificativi e token cambiano a ogni avvio: nel
# confronto il loro valore è sostituito, restano nome e attributi del cookie.
# passo PORTA INDIRIZZO [opzioni di curl...]: una richiesta col barattolo, e ciò che si confronta.
passo() {
  local porta="$1" indirizzo="$2" stato
  shift 2
  stato=$(curl -s -b "$LAVORO/barattolo-$porta" -c "$LAVORO/barattolo-$porta" -D "$LAVORO/passo.head" \
    -o "$LAVORO/passo.body" -w '%{http_code}' "$@" "http://127.0.0.1:$porta/$indirizzo")
  echo "--- $indirizzo ${*:+[$# opzioni]} stato: $stato"
  grep -i '^set-cookie:' "$LAVORO/passo.head" | tr -d '\r' | sed -E 's/^[^:]*: //; s/=[0-9a-f]{32,}/=…/' | sort
  if [ "$stato" = 500 ]; then
    grep -o -E '<pre>[^(<]*\([0-9]+,[0-9]+\): errore di [a-z]+' "$LAVORO/passo.body" || cat "$LAVORO/passo.body"
  else
    cat "$LAVORO/passo.body"
  fi
}
# Il token dei moduli che un server dà a questo visitatore (non si confronta: si usa).
token_di() { curl -s -b "$LAVORO/barattolo-$1" -c "$LAVORO/barattolo-$1" "http://127.0.0.1:$1/token.psp?mostra=1${2:+&$2}" | tr -d '\n'; }

scambio_sessione() {
  passo "$1" 'sessione.psp'
  passo "$1" 'sessione.psp?azione=conta'
  passo "$1" 'sessione.psp?azione=conta'
  passo "$1" 'sessione.psp?azione=semina'
  passo "$1" 'sessione.psp?azione=tipi'
  for caso in intero somma vuoto booleano confronto nessuno; do passo "$1" "sessione-errore.psp?caso=$caso"; done
  passo "$1" 'sessione.psp?azione=rinnova'
  passo "$1" 'sessione.psp?azione=durata'
  passo "$1" 'sessione.psp?azione=conta'
  passo "$1" 'sessione.psp?azione=esci'
  passo "$1" 'sessione.psp'
  passo "$1" 'sessione.psp?azione=rinnova'
  passo "$1" 'sessione.psp' -H 'Cookie: PSPSESSIONID=0123456789abcdef0123456789abcdef'
}
scambio_token() {
  local senza con
  passo "$1" 'token.psp'
  senza=$(token_di "$1")
  echo "token senza sessione: ${#senza} caratteri"
  passo "$1" 'token.psp' -d "token=$senza"
  passo "$1" 'token.psp' -d "token=${senza%?}x"
  passo "$1" 'token.psp' -d 'token='
  con=$(token_di "$1" 'apri=1')
  echo "token della sessione: ${#con} caratteri"
  passo "$1" 'token.psp' -d "token=$con"
  passo "$1" 'token.psp' -d "token=$senza"
  passo "$1" 'token.psp' -d "token=${con%?}x"
  passo "$1" 'sessione.psp?azione=rinnova'
  passo "$1" 'token.psp' -d "token=$con"
  passo "$1" 'sessione.psp?azione=esci'
  passo "$1" 'token.psp' -d "token=$con"
}
scambio_flash() {
  passo "$1" 'flash.psp'
  passo "$1" 'flash.psp?lascia=fatto+due+volte'
  passo "$1" 'flash.psp'
  passo "$1" 'flash.psp'
}
scambio_applicazione() {
  passo "$1" 'applicazione.psp'
  passo "$1" 'applicazione.psp'
  rm -f "$LAVORO/barattolo-$1"
  passo "$1" 'applicazione.psp'
}
for scambio in sessione token flash applicazione; do
  for porta in $PORTA_FPC $PORTA_BLAISE; do
    rm -f "$LAVORO/barattolo-$porta"
    "scambio_$scambio" "$porta" > "$LAVORO/scambio-$porta.txt" 2>&1
  done
  # un 500 va bene solo dove è voluto: le pagine sessione-errore con un caso
  if grep 'stato: 500' "$LAVORO/scambio-$PORTA_FPC.txt" | grep -q -v 'sessione-errore.psp?caso=[a-z]* *stato: 500'; then
    echo "FAIL scambio $scambio: 500 non voluto"; grep -A2 'stato: 500' "$LAVORO/scambio-$PORTA_FPC.txt" | head -6 | sed 's/^/     /'
    ERRORI=$((ERRORI + 1))
  elif cmp -s "$LAVORO/scambio-$PORTA_FPC.txt" "$LAVORO/scambio-$PORTA_BLAISE.txt"; then
    echo "ok   scambio $scambio ($(grep -c '^--- ' "$LAVORO/scambio-$PORTA_FPC.txt") richieste)"
  else
    echo "FAIL scambio $scambio"
    diff "$LAVORO/scambio-$PORTA_FPC.txt" "$LAVORO/scambio-$PORTA_BLAISE.txt" | head -30 | sed 's/^/     /'
    ERRORI=$((ERRORI + 1))
  fi
  # MOSTRA=1 blaise/confronta.sh fa vedere ciò che si è confrontato
  if [ -n "$MOSTRA" ]; then cat "$LAVORO/scambio-$PORTA_FPC.txt"; fi
done

# ---- codice d'avvio e indirizzi con parametri: un'altra radice, con la sua global.psp ----
kill -TERM $SERVER_FPC $SERVER_BLAISE 2>/dev/null; wait $SERVER_FPC $SERVER_BLAISE 2>/dev/null

# il registro delle richieste (--log): le stesse righe, tolti l'ora, i millisecondi e il testo
# dell'errore (che è di ciascun interprete; restano file, riga e colonna)
for nome in fpc blaise; do
  sed -E 's/^[0-9-]{10}T[0-9:]{8} //; s/ [0-9]+ms / /; s/( "[^"(]*\([0-9]+,[0-9]+\): errore di [a-z]+).*$/\1/' "$LAVORO/registro-$nome.txt" > "$LAVORO/righe-$nome.txt"
done
if [ "$(wc -l < "$LAVORO/righe-fpc.txt")" -gt 50 ] && cmp -s "$LAVORO/righe-fpc.txt" "$LAVORO/righe-blaise.txt"; then
  echo "ok   registro: $(wc -l < "$LAVORO/righe-fpc.txt") righe uguali"
else
  echo "FAIL registro delle richieste ($(wc -l < "$LAVORO/righe-fpc.txt") e $(wc -l < "$LAVORO/righe-blaise.txt") righe)"; diff "$LAVORO/righe-fpc.txt" "$LAVORO/righe-blaise.txt" | head -12; ERRORI=$((ERRORI + 1))
fi
AVVIO="$HERE/../tests/pagine-avvio"
mkdir -p "$LAVORO/posta-fpc" "$LAVORO/posta-blaise"
"$PSPD_FPC" --root="$AVVIO" --port="$PORTA_FPC" --dev --trust-proxy --public-url=https://Sito.Example:8443/ --mail="dir:$LAVORO/posta-fpc" --mail-from=sito@example.com > "$LAVORO/fpc.log" 2>&1 &
SERVER_FPC=$!
"$PSPD_BLAISE" --root="$AVVIO" --port="$PORTA_BLAISE" --dev --quiet --trust-proxy --public-url=https://Sito.Example:8443/ --mail="dir:$LAVORO/posta-blaise" --mail-from=sito@example.com > "$LAVORO/blaise.log" 2>&1 &
SERVER_BLAISE=$!
for porta in $PORTA_FPC $PORTA_BLAISE; do
  for tentativo in $(seq 20); do curl -s -o /dev/null "http://127.0.0.1:$porta/index.psp" && break; sleep 0.3; done
done
for server in $SERVER_FPC $SERVER_BLAISE; do
  kill -0 $server 2>/dev/null || { echo "FAIL un server non parte sulla radice con global.psp"; cat "$LAVORO/fpc.log" "$LAVORO/blaise.log"; ERRORI=$((ERRORI + 1)); }
done
# (un %XX sbagliato o un %00 nel percorso: 404 da Free Pascal, 400 dallo strato HTTP di Blaise)
for indirizzo in index.psp prodotto/42 'prodotto/caff%C3%A8' 'prodotto/a%2Fb' 'prodotto/a+b%20c' 'prodotto/42?id=7&altro=x&ID=8' \
    'prodotto.psp?id=5' prodotto/ prodotto 'prodotto/%0A' 'prodotto/%7Bid%7D' PRODOTTO/42 prodotto/42/ prodotto/42/extra \
    blog/2026/ciao-mondo blog/2026 blog//ciao fisso/indirizzo fisso/altro sitemap.xml global.psp errore-rotta.psp; do
  confronta "$indirizzo"
done
confronta prodotto/42 -d 'id=dal-modulo'

# con --trust-proxy: l'ultimo indirizzo di X-Forwarded-For, se ha la forma di un indirizzo; cookie Secure
confronta indirizzo.psp
confronta indirizzo.psp -H 'X-Forwarded-For: 203.0.113.7'
confronta indirizzo.psp -H 'X-Forwarded-For: 198.51.100.1, 203.0.113.7 '
confronta indirizzo.psp -H 'X-Forwarded-For: 2001:db8::1'
confronta indirizzo.psp -H 'X-Forwarded-For: 203.0.113.7, non-un-indirizzo'
confronta indirizzo.psp -H 'X-Forwarded-For: 203.0.113.7,'
confronta indirizzo.psp -H 'X-Forwarded-For: <script>'
confronta 'indirizzo.psp?cookie=1' -H 'X-Forwarded-Proto: https'
confronta 'indirizzo.psp?cookie=1' -H 'X-Forwarded-Proto: HTTPS'
confronta 'indirizzo.psp?cookie=1' -H 'X-Forwarded-Proto: http'
confronta 'indirizzo.psp?cookie=1'

# posta su cartella: gli stessi messaggi, tolte data e identificativo (un messaggio per riga, ordinati)
confronta posta.psp
for nome in fpc blaise; do
  for messaggio in "$LAVORO/posta-$nome"/*.eml; do
    [ -f "$messaggio" ] && grep -v -E '^(Date|Message-ID): ' "$messaggio" | od -c -A n | tr -d '\n' && echo
  done | sort > "$LAVORO/posta-$nome.txt"
  ls -A "$LAVORO/posta-$nome" | grep -c -v '\.eml$' >> "$LAVORO/posta-$nome.txt"
done
if [ "$(grep -c . "$LAVORO/posta-fpc.txt")" = 6 ] && cmp -s "$LAVORO/posta-fpc.txt" "$LAVORO/posta-blaise.txt"; then
  echo "ok   posta: 5 messaggi uguali nelle due cartelle"
else
  echo "FAIL posta: messaggi diversi (o non cinque)"; diff "$LAVORO/posta-fpc.txt" "$LAVORO/posta-blaise.txt" | cut -c1-300 | head -8
  ERRORI=$((ERRORI + 1))
fi

# Un sito che non si avvia bene non parte: stessa scelta per i due server.
# non_parte DESCRIZIONE RADICE [opzioni...]
non_parte() {
  local descrizione="$1" radice="$2" programma esito
  shift 2
  for programma in "$PSPD_FPC" "$PSPD_BLAISE"; do
    timeout 5 "$programma" --root="$radice" --port="$PORTA_FPC" "$@" > "$LAVORO/non-parte.log" 2>&1
    esito=$?
    if [ $esito = 0 ] || [ $esito = 124 ]; then
      echo "FAIL $descrizione: $(basename "$(dirname "$programma")")/pspd è partito (esito $esito)"; ERRORI=$((ERRORI + 1)); return
    fi
  done
  echo "ok   non parte: $descrizione"
}
kill -TERM $SERVER_FPC $SERVER_BLAISE 2>/dev/null; wait $SERVER_FPC $SERVER_BLAISE 2>/dev/null
mkdir -p "$LAVORO/rotta" "$LAVORO/errore" "$LAVORO/doppia"
echo "<% Server.Route('/a/{id}', '/manca.psp'); %>" > "$LAVORO/rotta/global.psp"
printf '<%%! var Zero: Integer; %%><%% Zero := 0; Zero := 10 div Zero; %%>' > "$LAVORO/errore/global.psp"
echo "<% Server.Route('/a/{id}', '/p.psp'); Server.Route('/a/{id}', '/p.psp'); %>" > "$LAVORO/doppia/global.psp"
echo "pagina" > "$LAVORO/doppia/p.psp"
non_parte "indirizzo verso una pagina che non esiste" "$LAVORO/rotta"
non_parte "global.psp con un errore" "$LAVORO/errore"
non_parte "indirizzo definito due volte" "$LAVORO/doppia"
non_parte "indirizzo pubblico con un percorso" "$AVVIO" --public-url=https://sito.example/negozio
non_parte "indirizzo pubblico senza schema" "$AVVIO" --public-url=sito.example
non_parte "posta in una cartella che non esiste" "$AVVIO" --mail="dir:$LAVORO/manca"
non_parte "mittente della posta che non è un indirizzo" "$AVVIO" --mail="dir:$LAVORO/posta-fpc" --mail-from=nessuno

# ---- oggetti del sito: i due programmi «negozio» (examples/negozio e blaise/examples/negozio:
# un oggetto per pagina, uno condiviso, uno restituito da un metodo) sulle stesse pagine ----
NEGOZIO_FPC="${NEGOZIO:-$HOME/.cache/psp/build/main/negozio}"
NEGOZIO_BLAISE="${NEGOZIO_BLAISE:-$HOME/.cache/psp/build/blaise-negozio/negozio}"
if [ -x "$NEGOZIO_FPC" ] && [ -x "$NEGOZIO_BLAISE" ]; then
  kill -TERM $SERVER_FPC $SERVER_BLAISE 2>/dev/null; wait $SERVER_FPC $SERVER_BLAISE 2>/dev/null
  OGGETTI="$HERE/../tests/pagine-oggetti"
  "$NEGOZIO_FPC" --root="$OGGETTI" --port="$PORTA_FPC" --dev > "$LAVORO/fpc.log" 2>&1 &
  SERVER_FPC=$!
  "$NEGOZIO_BLAISE" --root="$OGGETTI" --port="$PORTA_BLAISE" --dev --quiet > "$LAVORO/blaise.log" 2>&1 &
  SERVER_BLAISE=$!
  for porta in $PORTA_FPC $PORTA_BLAISE; do
    for tentativo in $(seq 20); do curl -s -o /dev/null "http://127.0.0.1:$porta/oggetti.psp" && break; sleep 0.3; done
  done
  scambio_oggetti() {
    rm -f "$LAVORO/barattolo-$1"
    passo "$1" 'oggetti.psp'
    passo "$1" 'oggetti.psp?azione=aggiungi&articolo=pane&quanti=3'
    passo "$1" 'oggetti.psp?azione=aggiungi&articolo=caff%C3%A8&quanti=2'
    passo "$1" 'oggetti.psp?azione=aggiungi&articolo=pane'
    passo "$1" 'oggetti.psp?azione=modulo' -d articolo=latte -d quanti=4
    passo "$1" 'oggetti.psp?azione=modulo' -d articolo=finto
    passo "$1" 'oggetti.psp?azione=presi'
    passo "$1" 'oggetti.psp?azione=prezzo&articolo=pane'
    passo "$1" 'oggetti.psp?azione=valuta&valore=CHF'
    passo "$1" 'errore-oggetto.psp'
    passo "$1" 'oggetti.psp'
    passo "$1" 'oggetti.psp?azione=svuota'
    # un altro visitatore: carrello vuoto, ma il listino condiviso è quello cambiato
    rm -f "$LAVORO/barattolo-$1"
    passo "$1" 'oggetti.psp'
  }
  scambio_oggetti "$PORTA_FPC" > "$LAVORO/oggetti-fpc.txt"
  scambio_oggetti "$PORTA_BLAISE" > "$LAVORO/oggetti-blaise.txt"
  if grep -q 'pezzi 10 righe 3' "$LAVORO/oggetti-fpc.txt" && grep -q 'totale .* CHF' "$LAVORO/oggetti-fpc.txt" \
      && grep -q 'errore di esecuzione' "$LAVORO/oggetti-fpc.txt" && cmp -s "$LAVORO/oggetti-fpc.txt" "$LAVORO/oggetti-blaise.txt"; then
    echo "ok   scambio oggetti del sito ($(grep -c '^--- ' "$LAVORO/oggetti-fpc.txt") richieste)"
  else
    echo "FAIL scambio oggetti del sito"; diff "$LAVORO/oggetti-fpc.txt" "$LAVORO/oggetti-blaise.txt" | head -20; ERRORI=$((ERRORI + 1))
    [ "${MOSTRA:-}" = 1 ] && cat "$LAVORO/oggetti-fpc.txt"
  fi
else
  echo "FAIL manca un programma negozio ($NEGOZIO_FPC: ./build.sh; $NEGOZIO_BLAISE: blaise/examples/negozio/build.sh)"; ERRORI=$((ERRORI + 1))
fi

# ---- controller e viste: i due programmi «scheletro» (examples/scheletro e blaise/examples/scheletro)
# con la stessa radice e le stesse viste, ognuno con la sua base ----
SCHELETRO_FPC="${SCHELETRO:-$HOME/.cache/psp/build/scheletro/scheletro}"
SCHELETRO_BLAISE="${SCHELETRO_BLAISE:-$HOME/.cache/psp/build/blaise-scheletro/scheletro}"
if [ -x "$SCHELETRO_FPC" ] && [ -x "$SCHELETRO_BLAISE" ]; then
  kill -TERM $SERVER_FPC $SERVER_BLAISE 2>/dev/null; wait $SERVER_FPC $SERVER_BLAISE 2>/dev/null
  SITO="$HERE/../examples/scheletro"
  "$SCHELETRO_FPC" --root="$SITO/www" --views="$SITO/src/views" --port="$PORTA_FPC" --dev --db="scheletro=$LAVORO/scheletro-fpc.sqlite" > "$LAVORO/fpc.log" 2>&1 &
  SERVER_FPC=$!
  "$SCHELETRO_BLAISE" --root="$SITO/www" --views="$SITO/src/views" --port="$PORTA_BLAISE" --dev --quiet --db="scheletro=$LAVORO/scheletro-blaise.sqlite" > "$LAVORO/blaise.log" 2>&1 &
  SERVER_BLAISE=$!
  for porta in $PORTA_FPC $PORTA_BLAISE; do
    for tentativo in $(seq 20); do curl -s -o /dev/null "http://127.0.0.1:$porta/stile.css" && break; sleep 0.3; done
  done
  # giro PORTA INDIRIZZO [opzioni di curl]: stato, intestazioni che contano e corpo, senza ciò che
  # cambia da una volta all'altra (token dei moduli, ora in cui l'appunto è stato scritto)
  giro() {
    local porta="$1" indirizzo="$2" stato
    shift 2
    rm -f "$LAVORO/giro.body"
    # (le opzioni di chi chiama vengono prima: di due -o curl usa la prima)
    stato=$(curl -s -b "$LAVORO/barattolo-$porta" -c "$LAVORO/barattolo-$porta" -D "$LAVORO/giro.head" \
      "$@" -o "$LAVORO/giro.body" -w '%{http_code}' "http://127.0.0.1:$porta/$indirizzo")
    echo "--- /$indirizzo ${*:+[$# opzioni]} stato: $stato"
    grep -i -E '^(content-type|location|allow|set-cookie):' "$LAVORO/giro.head" | tr -d '\r' | tr 'A-Z' 'a-z' \
      | sed -E 's/=[0-9a-f]{32,}/=…/' | sort
    # (con -o /dev/null il corpo non si confronta: per HEAD e per i file)
    [ -f "$LAVORO/giro.body" ] && sed -E 's/value="[0-9a-f]{32,}"/value="…"/g; s/[0-9]{4}-[0-9]{2}-[0-9]{2} [0-9]{2}:[0-9]{2}(:[0-9]{2})?/DATA ORA/g' "$LAVORO/giro.body"
    echo
    return 0
  }
  gettone() { curl -s -b "$LAVORO/barattolo-$1" -c "$LAVORO/barattolo-$1" "http://127.0.0.1:$1/" | grep -o 'name="token" value="[0-9a-f]*"' | head -1 | cut -d'"' -f4; }
  scambio_scheletro() {
    local gettone
    rm -f "$LAVORO/barattolo-$1"
    giro "$1" ''
    giro "$1" '' -d titolo=Intruso
    gettone="$(gettone "$1")"
    giro "$1" '' --data-urlencode "token=$gettone" --data-urlencode 'titolo=' --data-urlencode 'testo=da non perdere <b>'
    giro "$1" '' --data-urlencode "token=$gettone" --data-urlencode 'titolo=Latte & <pane>' --data-urlencode 'testo=Domani mattina'
    giro "$1" '' --data-urlencode "token=$gettone" --data-urlencode 'titolo=  Secondo  ' --data-urlencode 'testo='
    giro "$1" 'nota/1'
    giro "$1" 'nota/1'
    giro "$1" 'nota/1?id=2'
    giro "$1" ''
    giro "$1" 'nota/99'
    giro "$1" 'nota/abc'
    giro "$1" 'nota/1/altro'
    giro "$1" 'nota'
    giro "$1" 'home.psp'
    giro "$1" 'before.psp'
    giro "$1" 'parti/testa.inc'
    giro "$1" 'stile.css' -o /dev/null
    giro "$1" '' -X PUT
    giro "$1" 'nota/1' -X DELETE
    giro "$1" '' -I -o /dev/null
    giro "$1" 'nota/1' -d 'token=sbagliato'
    giro "$1" 'nota/1' --data-urlencode "token=$gettone"
    giro "$1" 'nota/1' --data-urlencode "token=$gettone"
    giro "$1" ''
    giro "$1" ''
  }
  scambio_scheletro "$PORTA_FPC" > "$LAVORO/scheletro-fpc.txt"
  scambio_scheletro "$PORTA_BLAISE" > "$LAVORO/scheletro-blaise.txt"
  if grep -q 'Appunto salvato' "$LAVORO/scheletro-fpc.txt" && grep -q 'Appunto tolto' "$LAVORO/scheletro-fpc.txt" \
      && grep -q 'stato: 403' "$LAVORO/scheletro-fpc.txt" && grep -q 'stato: 405' "$LAVORO/scheletro-fpc.txt" \
      && grep -q 'Scrivi un titolo' "$LAVORO/scheletro-fpc.txt" && ! grep -q 'stato: 500' "$LAVORO/scheletro-fpc.txt" \
      && cmp -s "$LAVORO/scheletro-fpc.txt" "$LAVORO/scheletro-blaise.txt"; then
    echo "ok   scambio controller e viste ($(grep -c '^--- ' "$LAVORO/scheletro-fpc.txt") richieste)"
  else
    echo "FAIL scambio controller e viste"; diff "$LAVORO/scheletro-fpc.txt" "$LAVORO/scheletro-blaise.txt" | head -30; ERRORI=$((ERRORI + 1))
    [ "${MOSTRA:-}" = 1 ] && cat "$LAVORO/scheletro-fpc.txt"
  fi
else
  echo "FAIL manca un programma scheletro ($SCHELETRO_FPC: examples/scheletro/build.sh; $SCHELETRO_BLAISE: blaise/examples/scheletro/build.sh)"; ERRORI=$((ERRORI + 1))
fi

# ---- un sito intero con controller e viste: i due programmi «bottega» (examples/bottega e
# blaise/examples/bottega) sulle stesse viste e la stessa global.psp ----
BOTTEGA_FPC="${BOTTEGA:-$(dirname "$PSPD_FPC")/bottega}"
BOTTEGA_BLAISE="${BOTTEGA_BLAISE:-$HOME/.cache/psp/build/blaise-bottega/bottega}"
if [ -x "$BOTTEGA_FPC" ] && [ -x "$BOTTEGA_BLAISE" ] && declare -F giro > /dev/null; then
  kill -TERM $SERVER_FPC $SERVER_BLAISE 2>/dev/null; wait $SERVER_FPC $SERVER_BLAISE 2>/dev/null
  SITO="$HERE/../examples/bottega"
  mkdir -p "$LAVORO/bottega-posta-fpc" "$LAVORO/bottega-posta-blaise" "$LAVORO/bottega-caricati-fpc" "$LAVORO/bottega-caricati-blaise"
  # l'amministratore del confronto: nome e parola valgono solo per questi due server
  export BOTTEGA_ADMIN=confronto BOTTEGA_ADMIN_PASSWORD=parola-solo-per-il-confronto
  "$BOTTEGA_FPC" --root="$SITO/www" --views="$SITO/src/views" --port="$PORTA_FPC" --db="bottega=$LAVORO/bottega-fpc.sqlite" \
    --mail="dir:$LAVORO/bottega-posta-fpc" --mail-from=bottega@example.com --uploads="$LAVORO/bottega-caricati-fpc" --public-url=https://bottega.example --quiet > "$LAVORO/fpc.log" 2>&1 &
  SERVER_FPC=$!
  "$BOTTEGA_BLAISE" --root="$SITO/www" --views="$SITO/src/views" --port="$PORTA_BLAISE" --db="bottega=$LAVORO/bottega-blaise.sqlite" \
    --mail="dir:$LAVORO/bottega-posta-blaise" --mail-from=bottega@example.com --uploads="$LAVORO/bottega-caricati-blaise" --public-url=https://bottega.example --quiet > "$LAVORO/blaise.log" 2>&1 &
  SERVER_BLAISE=$!
  unset BOTTEGA_ADMIN BOTTEGA_ADMIN_PASSWORD
  for porta in $PORTA_FPC $PORTA_BLAISE; do
    for tentativo in $(seq 40); do curl -s -o /dev/null "http://127.0.0.1:$porta/stile.css" && break; sleep 0.3; done
  done
  # il token dei moduli com'è scritto in una pagina
  gettone_da() { curl -s -b "$LAVORO/barattolo-$1" -c "$LAVORO/barattolo-$1" "http://127.0.0.1:$1/$2" | grep -o 'name="token" value="[0-9a-f]*"' | head -1 | cut -d'"' -f4; }
  # invio PORTA INDIRIZZO campo=valore…: un modulo col token in vigore
  invio() { local porta="$1" indirizzo="$2" campi=() campo; shift 2
    for campo in "$@"; do campi+=(--data-urlencode "$campo"); done
    giro "$porta" "$indirizzo" --data-urlencode "token=$GETTONE" "${campi[@]}"; }
  # carica PORTA PRODOTTO FILE TIPO: una foto dal modulo del prodotto
  carica() { giro "$1" "admin/prodotti/$2" -F "token=$GETTONE" -F azione=foto -F "foto=@$3;type=$4"; }
  # i file caricati con le loro misure: i byte cambiano da una libreria all'altra, larghezza e altezza no
  misure() { local file; for file in "$LAVORO/bottega-caricati-$1"/*; do
      [ -f "$file" ] && echo "file $(basename "$file") $(file -b "$file" | grep -o '[0-9]\+ *x *[0-9]\+' | tail -1 | tr -d ' ')"; done; }
  # lettere NOME: le lettere scritte da quel server, col corpo decodificato, senza data e identificativo
  lettere() { python3 - "$LAVORO/bottega-posta-$1" <<'PYTHON'
import email, glob, sys
for percorso in sorted(glob.glob(sys.argv[1] + '/*.eml')):
    lettera = email.message_from_binary_file(open(percorso, 'rb'))
    testate = ['%s: %s' % voce for voce in lettera.items() if voce[0].lower() not in ('date', 'message-id')]
    print('|'.join(testate + lettera.get_payload(decode=True).decode('utf-8').split('\n')))
PYTHON
  }
  scambio_bottega() {
    local porta="$1" nome="$2" indirizzo codice immagini="$HERE/../tests/immagini" segreto
    rm -f "$LAVORO/barattolo-$porta"
    # catalogo: home, categorie a pagine e ordinate, schede coi tre indirizzi, listino, foto disegnate
    for indirizzo in '' 'categoria/cucina' 'categoria/cucina?o=prezzo&p=2' 'categoria/cucina?o=prezzo-giu' 'categoria/giardino?o=nome' \
        'categoria/cucina?o=boh&p=99' 'categoria/cucina?p=-3' 'categoria/nessuna' 'cucina/padella-in-ferro-28-cm' \
        'cucina/padella-in-ferro-28-cm?foto=3' 'cucina/padella-in-ferro-28-cm?foto=77' 'prodotto/1' 'prodotto/1?foto=2' \
        'prodotto/padella-in-ferro-28-cm' 'prodotto/99999' 'prodotto/0' 'prodotto/-4' 'prodotto/%2B5' 'prodotto/%241F' 'prodotto/%205' \
        'prodotto/12345678901' 'giardino/padella-in-ferro-28-cm' 'cucina/nessuno' 'listino' 'listino?o=prezzo&d=giu&p=2' \
        'listino?o=categoria' 'listino?o=giacenza&d=giu' 'listino?o=boh&p=99' 'foto/1/1' 'foto/1/2' 'foto/1/3' 'foto/1/4' 'foto/1/9' \
        'foto/7/3' 'foto/23/3' 'foto/41/4' 'foto/1/1/mini' 'foto/99999/1' 'foto/abc/1' 'global.psp' 'home.psp' 'before.psp' \
        'parti/testa.inc' 'boh' 'uno/due/tre' 'sitemap.xml' 'robots.txt'; do
      giro "$porta" "$indirizzo"
    done
    giro "$porta" 'stile.css' -o /dev/null
    giro "$porta" 'bottega.js' -o /dev/null
    giro "$porta" '' -X PUT
    giro "$porta" 'carrello' -X DELETE
    giro "$porta" '' -I -o /dev/null
    giro "$porta" 'boh' -X POST
    # carrello: dal modulo e da JavaScript
    giro "$porta" 'carrello'
    giro "$porta" 'carrello' -d azione=aggiungi -d id=1
    giro "$porta" 'api/carrello' -d id=1
    GETTONE="$(gettone_da "$porta" cucina/padella-in-ferro-28-cm)"
    invio "$porta" carrello azione=aggiungi id=1 quanti=2
    invio "$porta" carrello azione=aggiungi id=3 quanti=999
    giro "$porta" 'carrello'
    giro "$porta" 'carrello'
    invio "$porta" carrello azione=cambia id=1 quanti=1
    invio "$porta" carrello azione=cambia id=3 quanti=-2
    invio "$porta" carrello azione=aggiungi id=99999
    giro "$porta" 'carrello'
    invio "$porta" carrello azione=togli id=1
    invio "$porta" carrello azione=boh id=1
    invio "$porta" api/carrello id=2 quanti=3
    invio "$porta" api/carrello id=2
    invio "$porta" api/carrello id=abc quanti=1
    invio "$porta" api/carrello id=5 quanti=100000
    giro "$porta" 'carrello'
    giro "$porta" ''
    # i dati del cliente: sbagliati, poi giusti
    giro "$porta" 'conferma'
    giro "$porta" 'checkout'
    invio "$porta" checkout
    invio "$porta" checkout nome=Anna cognome=Bianchi email=non-valida indirizzo='Via Roma 1' citta=Torino paese=IT cap=1012 provincia=t
    invio "$porta" checkout nome=Anna cognome=Bianchi email=anna@example.com indirizzo='Via Roma 1' citta=Torino paese=XX cap=10121
    invio "$porta" checkout nome=Anna cognome=Bianchi email=anna@example.com indirizzo='Via Roma 1' citta=Parigi paese=FR cap=75001-ABCDEFGH
    invio "$porta" checkout nome='Anna <b>' cognome='Bianchi & "figli"' email=anna@example.com telefono='011 555' indirizzo='Via Roma 1' \
      citta=Palermo paese=IT cap=90100 provincia=pa note='Suonare due volte'
    giro "$porta" 'checkout'
    giro "$porta" 'conferma'
    invio "$porta" conferma
    invio "$porta" conferma sped=inventata modo=carta
    invio "$porta" conferma sped=ritiro modo=contrassegno
    invio "$porta" conferma sped=standard modo=contrassegno
    codice="$(grep -i '^location:' "$LAVORO/giro.head" | tr -d '\r' | sed 's|.*/grazie/||')"
    giro "$porta" "grazie/$codice"
    giro "$porta" 'grazie/BT0000-00000'
    giro "$porta" 'carrello'
    giro "$porta" 'checkout'
    giro "$porta" 'conferma'
    giro "$porta" 'listino?o=giacenza'
    # un altro visitatore non vede quell'ordine
    curl -s -o /dev/null -w "altro visitatore: %{http_code}\n" "http://127.0.0.1:$porta/grazie/$codice"
    # area riservata: guardia, accesso, ordini
    for indirizzo in 'admin' 'admin/ordini' 'admin/prodotti/2' 'admin/boh' 'administrator' 'admin/entra' 'admin/recupera' \
        'admin/reimposta/abc' "admin/reimposta/$(printf 'a%.0s' $(seq 64))" 'admin/utenti' 'admin/registro' 'admin/profilo'; do giro "$porta" "$indirizzo"; done
    GETTONE="$(gettone_da "$porta" admin/entra)"
    invio "$porta" admin/entra nome=confronto parola=sbagliata
    invio "$porta" admin/entra nome=nessuno parola=parola-solo-per-il-confronto
    invio "$porta" admin/entra nome=' Confronto ' parola=parola-solo-per-il-confronto
    GETTONE="$(gettone_da "$porta" admin/ordini)"
    for indirizzo in 'admin/entra' 'admin/ordini' 'admin/ordini?o=totale&d=giu' 'admin/ordini?o=codice' 'admin/ordini?o=stato&p=9' \
        "admin/ordini/$codice" 'admin/ordini/BT0000-99999'; do giro "$porta" "$indirizzo"; done
    giro "$porta" "admin/ordini/$codice" -d stato=annullato
    invio "$porta" "admin/ordini/$codice" stato=spedito
    invio "$porta" "admin/ordini/$codice" stato=regalato
    invio "$porta" 'admin/ordini/BT0000-99999' stato=spedito
    giro "$porta" "admin/ordini/$codice"
    giro "$porta" 'admin/ordini' -X PUT
    # prodotti: tabella, modulo, dati sbagliati, creazione, modifica, fuori vendita
    for indirizzo in 'admin/prodotti' 'admin/prodotti?o=prezzo&d=giu&p=2' 'admin/prodotti?o=boh&p=99' 'admin/prodotti?continua=7' \
        'admin/prodotti/nuovo' 'admin/prodotti/1' 'admin/prodotti/99999' 'admin/prodotti/abc' 'admin/prodotti/%201'; do giro "$porta" "$indirizzo"; done
    giro "$porta" 'admin/prodotti/1' -d nome=Senza-token
    invio "$porta" admin/prodotti/nuovo nome=
    invio "$porta" admin/prodotti/nuovo nome= categoria=99 prezzo=gratis giacenza=-1 peso=x colore=rosso
    invio "$porta" admin/prodotti/nuovo nome='Brocca <di> vetro & "sughero"' descrizione='Un litro.' categoria=1 prezzo=18,5 giacenza=7 peso=640 colore='#A0C0E0'
    invio "$porta" admin/prodotti/nuovo nome='Padella in ferro 28 cm' categoria=2 prezzo=12.00 giacenza=0100 peso=0 colore='#123456'
    invio "$porta" admin/prodotti/nuovo nome='Senza prezzo' categoria=1 prezzo=0 giacenza=123456 peso=1234567 colore='#12345'
    giro "$porta" 'admin/prodotti/41'
    giro "$porta" 'prodotto/41'
    invio "$porta" admin/prodotti/41 nome='Brocca di vetro' descrizione='Un litro abbondante.' categoria=1 prezzo=19 giacenza=6 peso=650 colore='#a0c0e0' in_vendita=1
    invio "$porta" admin/prodotti/41 nome='Brocca di vetro' categoria=1 prezzo=19,90 giacenza=6 peso=650 colore='#a0c0e0' in_vendita=1
    invio "$porta" admin/prodotti/2 nome='Tagliere in ulivo' categoria=1 prezzo=34 giacenza=22 peso=900 colore='#b08552'
    invio "$porta" admin/prodotti/99999 nome=Nessuno categoria=1 prezzo=1 giacenza=1 peso=1 colore='#000000'
    for indirizzo in 'prodotto/41' 'cucina/brocca-di-vetro-sughero' 'prodotto/2' 'categoria/cucina?o=nome' 'admin/prodotti?o=giacenza'; do giro "$porta" "$indirizzo"; done
    # foto: caricate (JPEG, PNG, WebP), rifiutate, spostate, rifatte, tolte; dei file contano nomi e misure
    carica "$porta" 1 "$immagini/dritta.jpg" image/jpeg
    carica "$porta" 1 "$immagini/girata.jpg" image/jpeg
    carica "$porta" 1 "$immagini/trasparente.png" image/png
    carica "$porta" 1 "$immagini/perdita.webp" image/webp
    carica "$porta" 1 "$immagini/senza-perdita.webp" image/jpeg
    carica "$porta" 1 "$immagini/tavolozza.gif" image/gif
    carica "$porta" 1 "$immagini/animata.webp" image/webp
    carica "$porta" 1 "$immagini/genera.py" image/jpeg
    carica "$porta" 41 "$immagini/cmyk.jpg" image/jpeg
    carica "$porta" 41 "$immagini/grigia.jpg" image/jpeg
    carica "$porta" 41 "$immagini/progressiva.jpg" image/jpeg
    carica "$porta" 41 "$immagini/grande.jpg" image/jpeg
    carica "$porta" 99999 "$immagini/dritta.jpg" image/jpeg
    giro "$porta" 'admin/prodotti/1' -F azione=foto -F "foto=@$immagini/dritta.jpg;type=image/jpeg"
    misure "$nome"
    for indirizzo in 'admin/prodotti/1' 'admin/prodotti/41' 'prodotto/1' 'prodotto/1?foto=2' 'cucina/padella-in-ferro-28-cm?foto=9'; do giro "$porta" "$indirizzo"; done
    for indirizzo in 'foto/1/1' 'foto/1/2' 'foto/1/2/mini' 'foto/1/2/grande' 'foto/1/2/boh' 'foto/1/9' 'foto/41/1' 'foto/41/1/media'; do giro "$porta" "$indirizzo" -o /dev/null; done
    invio "$porta" admin/prodotti/1 azione=foto-su posizione=2
    invio "$porta" admin/prodotti/1 azione=foto-giu posizione=1
    invio "$porta" admin/prodotti/1 azione=foto-su posizione=1
    invio "$porta" admin/prodotti/1 azione=foto-giu posizione=77
    invio "$porta" admin/prodotti/1 azione=togli-foto posizione=2
    invio "$porta" admin/prodotti/1 azione=togli-foto posizione=9
    invio "$porta" admin/prodotti/1 azione=togli-foto posizione=abc
    invio "$porta" admin/prodotti/1 azione=rigenera
    invio "$porta" admin/prodotti/2 azione=rigenera
    invio "$porta" admin/prodotti azione=rigenera da=1
    invio "$porta" admin/prodotti azione=rigenera da=-5
    invio "$porta" admin/prodotti azione=boh
    giro "$porta" 'admin/prodotti'
    giro "$porta" 'admin/prodotti/1'
    misure "$nome"
    # categorie: create, slug doppio o riservato, spostate, salvate, tolte
    for indirizzo in 'admin/categorie' 'admin/categorie/1' 'admin/categorie/99' 'admin/categorie/abc'; do giro "$porta" "$indirizzo"; done
    invio "$porta" admin/categorie azione=crea nome=
    invio "$porta" admin/categorie azione=crea nome='Tessili & Co.' descrizione='Lino e cotone.'
    invio "$porta" admin/categorie azione=crea nome=Altra slug=admin
    invio "$porta" admin/categorie azione=crea nome=Altra slug=cucina
    invio "$porta" admin/categorie azione=crea nome=Vuota slug=vuota
    invio "$porta" admin/categorie azione=crea nome=Storta slug='Con Spazi'
    invio "$porta" admin/categorie azione=su id=5
    invio "$porta" admin/categorie azione=su id=1
    invio "$porta" admin/categorie azione=giu id=1
    invio "$porta" admin/categorie azione=giu id=99
    invio "$porta" admin/categorie azione=su id=12345678901
    invio "$porta" admin/categorie/5 nome=Tessili slug=tessili descrizione=
    invio "$porta" admin/categorie/5 nome=Tessili slug=giardino
    invio "$porta" admin/categorie/1 nome=Cucina slug=in-cucina descrizione='Pentole e utensili.'
    invio "$porta" admin/categorie/1 azione=togli
    invio "$porta" admin/categorie/6 azione=togli
    invio "$porta" admin/categorie/99 azione=togli
    for indirizzo in 'admin/categorie' 'admin/categorie/5' '' 'categoria/tessili' 'categoria/in-cucina' 'categoria/cucina' \
        'cucina/padella-in-ferro-28-cm' 'in-cucina/padella-in-ferro-28-cm' 'prodotto/1' 'sitemap.xml'; do giro "$porta" "$indirizzo"; done
    # utenti e ruoli
    for indirizzo in 'admin/utenti' 'admin/utenti/nuovo' 'admin/utenti/1' 'admin/utenti/99' 'admin/utenti/abc' 'admin/profilo'; do giro "$porta" "$indirizzo"; done
    invio "$porta" admin/utenti/nuovo nome=
    invio "$porta" admin/utenti/nuovo nome=ab ruolo=boh parola=corta email=nonvalido
    invio "$porta" admin/utenti/nuovo nome=Magazzino ruolo=catalogo parola=parola-del-magazzino email=Magazzino@Example.com
    invio "$porta" admin/utenti/nuovo nome=magazzino ruolo=ordini parola=parola-del-magazzino
    invio "$porta" admin/utenti/nuovo nome=spedizioni ruolo=ordini parola=parola-delle-spedizioni email=magazzino@example.com
    invio "$porta" admin/utenti/1 ruolo=ordini attivo=1
    invio "$porta" admin/utenti/1 ruolo=amministratore
    invio "$porta" admin/utenti/3 ruolo=catalogo attivo=1 email=magazzino@example.com
    invio "$porta" admin/utenti/3 ruolo=catalogo email=spedizioni@example.com parola=corta
    invio "$porta" admin/utenti/3 ruolo=catalogo attivo=1 email=spedizioni@example.com parola=parola-nuova-delle-spedizioni
    invio "$porta" admin/utenti/99 ruolo=ordini attivo=1
    invio "$porta" admin/profilo attuale=sbagliata nuova=parola-nuova-lunga ripeti=parola-nuova-lunga
    invio "$porta" admin/profilo attuale=parola-solo-per-il-confronto nuova=corta ripeti=corta
    invio "$porta" admin/profilo attuale=parola-solo-per-il-confronto nuova=parola-nuova-lunga ripeti=parola-diversa-lunga
    invio "$porta" admin/profilo azione=email email=nonvalido attuale=parola-solo-per-il-confronto
    invio "$porta" admin/profilo azione=email email=Magazzino@example.com attuale=parola-solo-per-il-confronto
    invio "$porta" admin/profilo azione=email email=Confronto@Example.com attuale=parola-solo-per-il-confronto
    invio "$porta" admin/profilo attuale=parola-solo-per-il-confronto nuova=parola-nuova-lunga ripeti=parola-nuova-lunga
    for indirizzo in 'admin/utenti' 'admin/utenti/2' 'admin/profilo' 'admin/ordini'; do giro "$porta" "$indirizzo"; done
    # registro: filtri e pagine
    for indirizzo in 'admin/registro' 'admin/registro?p=2' 'admin/registro?gruppo=foto' 'admin/registro?utente=Confronto&gruppo=prodotto' \
        'admin/registro?utente=nessuno' 'admin/registro?gruppo=boh&p=99' 'admin/registro?utente=a%20b%26c&gruppo=utente'; do giro "$porta" "$indirizzo"; done
    invio "$porta" admin/registro azione=svuota
    invio "$porta" admin/esci
    # un altro ruolo: il catalogo sì, ordini utenti e registro no
    GETTONE="$(gettone_da "$porta" admin/entra)"
    invio "$porta" admin/entra nome=magazzino parola=parola-del-magazzino
    GETTONE="$(gettone_da "$porta" admin/prodotti)"
    for indirizzo in 'admin' 'admin/prodotti' 'admin/categorie' 'admin/ordini' 'admin/utenti' 'admin/utenti/1' 'admin/registro' 'admin/profilo'; do giro "$porta" "$indirizzo"; done
    invio "$porta" admin/utenti/nuovo nome=intruso ruolo=amministratore parola=parola-da-intruso
    invio "$porta" "admin/ordini/$codice" stato=annullato
    invio "$porta" admin/esci
    # parola dimenticata: la lettera, il collegamento, una volta sola
    giro "$porta" 'admin/recupera'
    GETTONE="$(gettone_da "$porta" admin/recupera)"
    invio "$porta" admin/recupera chi=
    invio "$porta" admin/recupera chi=nessuno
    invio "$porta" admin/recupera chi=spedizioni@example.com
    segreto="$(lettere "$nome" | grep -o 'admin/reimposta/[0-9a-f]\{64\}' | tail -1 | cut -d/ -f3)"
    giro "$porta" "admin/reimposta/$segreto"
    GETTONE="$(gettone_da "$porta" "admin/reimposta/$segreto")"
    invio "$porta" "admin/reimposta/$segreto" nuova=corta ripeti=corta
    invio "$porta" "admin/reimposta/$segreto" nuova=parola-recuperata-1 ripeti=parola-recuperata-2
    invio "$porta" "admin/reimposta/$segreto" nuova=parola-recuperata-1 ripeti=parola-recuperata-1
    giro "$porta" "admin/reimposta/$segreto"
    invio "$porta" "admin/reimposta/$segreto" nuova=parola-recuperata-3 ripeti=parola-recuperata-3
    giro "$porta" 'admin/entra'
    GETTONE="$(gettone_da "$porta" admin/entra)"
    invio "$porta" admin/entra nome=spedizioni parola=parola-nuova-delle-spedizioni
    invio "$porta" admin/entra nome=spedizioni parola=parola-recuperata-1
    giro "$porta" 'admin/prodotti'
    GETTONE="$(gettone_da "$porta" admin/profilo)"
    invio "$porta" admin/esci
    giro "$porta" 'admin/ordini'
    giro "$porta" ''
  }
  scambio_bottega "$PORTA_FPC" fpc > "$LAVORO/bottega-fpc.txt"
  scambio_bottega "$PORTA_BLAISE" blaise > "$LAVORO/bottega-blaise.txt"
  kill -TERM $SERVER_FPC $SERVER_BLAISE 2>/dev/null; wait $SERVER_FPC $SERVER_BLAISE 2>/dev/null
  for nome in fpc blaise; do
    # il token del collegamento per la parola nuova cambia ogni volta
    sed -E 's/[0-9a-f]{64}/COLLEGAMENTO/g' "$LAVORO/bottega-$nome.txt" > "$LAVORO/bottega-$nome.pulito"
    lettere "$nome" | tr -d '\r' | sed -E 's/[0-9a-f]{64}/COLLEGAMENTO/g' | sort > "$LAVORO/bottega-posta-$nome.txt"
    # le righe di ogni tabella, tolto ciò che cambia da una volta all'altra: date, impronte
    python3 - "$LAVORO/bottega-$nome.sqlite" > "$LAVORO/bottega-base-$nome.txt" <<'PYTHON'
import sqlite3, sys
base = sqlite3.connect(sys.argv[1])
cambia = ('creato', 'quando', 'ultimo_accesso', 'scade', 'impronta')
for (tabella,) in base.execute("select name from sqlite_master where type = 'table' order by name").fetchall():
    colonne = [riga[1] for riga in base.execute('pragma table_info(%s)' % tabella)]
    for riga in base.execute('select * from %s order by 1' % tabella):
        print(tabella, [(colonna, '…' if colonna in cambia and valore else valore) for colonna, valore in zip(colonne, riga)])
PYTHON
  done
  if grep -q 'stato: 301' "$LAVORO/bottega-fpc.txt" && grep -q 'stato: 403' "$LAVORO/bottega-fpc.txt" && grep -q 'stato: 401' "$LAVORO/bottega-fpc.txt" \
      && grep -q 'stato: 405' "$LAVORO/bottega-fpc.txt" && grep -q 'location: /grazie/bt' "$LAVORO/bottega-fpc.txt" \
      && grep -q 'ne restano solo' "$LAVORO/bottega-fpc.txt" && grep -q 'Il CAP italiano ha cinque cifre' "$LAVORO/bottega-fpc.txt" \
      && grep -q '<option selected>spedito</option>' "$LAVORO/bottega-fpc.txt" && grep -q 'altro visitatore: 404' "$LAVORO/bottega-fpc.txt" \
      && grep -q 'stato: 429\|Foto aggiunta' "$LAVORO/bottega-fpc.txt" && grep -q 'file foto-9-grande.jpg 1200x900' "$LAVORO/bottega-fpc.txt" \
      && grep -q '<loc>https://bottega.example/in-cucina/padella-in-ferro-28-cm</loc>' "$LAVORO/bottega-fpc.txt" \
      && grep -q 'Parola d’ordine cambiata: ora puoi entrare' "$LAVORO/bottega-fpc.txt" \
      && ! grep -q 'stato: 50' "$LAVORO/bottega-fpc.pulito" && cmp -s "$LAVORO/bottega-fpc.pulito" "$LAVORO/bottega-blaise.pulito"; then
    echo "ok   scambio bottega: catalogo, carrello, ordine, tutta l'area riservata ($(grep -c '^--- ' "$LAVORO/bottega-fpc.pulito") richieste)"
  else
    echo "FAIL scambio bottega"; diff "$LAVORO/bottega-fpc.pulito" "$LAVORO/bottega-blaise.pulito" | cut -c1-300 | head -40; ERRORI=$((ERRORI + 1))
  fi
  if [ "$(grep -c 'Subject' "$LAVORO/bottega-posta-fpc.txt")" = 2 ] && grep -q COLLEGAMENTO "$LAVORO/bottega-posta-fpc.txt" \
      && cmp -s "$LAVORO/bottega-posta-fpc.txt" "$LAVORO/bottega-posta-blaise.txt"; then
    echo "ok   bottega: le due lettere (conferma d'ordine, collegamento per la parola nuova) sono uguali"
  else
    echo "FAIL bottega: lettere diverse (o non due)"; diff "$LAVORO/bottega-posta-fpc.txt" "$LAVORO/bottega-posta-blaise.txt" | cut -c1-400 | head -6; ERRORI=$((ERRORI + 1))
  fi
  if [ "$(grep -c . "$LAVORO/bottega-base-fpc.txt")" -ge 150 ] && grep -q "^registro .*foto.aggiunta" "$LAVORO/bottega-base-fpc.txt" \
      && cmp -s "$LAVORO/bottega-base-fpc.txt" "$LAVORO/bottega-base-blaise.txt"; then
    echo "ok   bottega: alla fine le due basi hanno le stesse righe ($(grep -c . "$LAVORO/bottega-base-fpc.txt"), tolte date e impronte)"
  else
    echo "FAIL bottega: le due basi sono diverse"; diff "$LAVORO/bottega-base-fpc.txt" "$LAVORO/bottega-base-blaise.txt" | cut -c1-300 | head -12; ERRORI=$((ERRORI + 1))
  fi
else
  echo "FAIL manca un programma bottega ($BOTTEGA_FPC: ./build.sh; $BOTTEGA_BLAISE: blaise/examples/bottega/build.sh)"; ERRORI=$((ERRORI + 1))
fi

# ---- il riferimento dei test Blaise per tabella e modulo è ancora ciò che produce la versione per Free Pascal ----
RIFERIMENTO="$HERE/../tests/riferimento"
SORGENTI_PS="${PASCALSCRIPT_SRC:-$HOME/.cache/psp/pascalscript/Source}"
mkdir -p "$LAVORO/riferimento"
if fpc -Fu"$HERE/../src" -Fu"$SORGENTI_PS" -Fi"$SORGENTI_PS" -Fu"$HERE/../src/fpc-webp" -Fi"$HERE/../src/fpc-webp" \
    -FU"$LAVORO/riferimento" -FE"$LAVORO/riferimento" "$RIFERIMENTO/tabella_modulo.pas" > "$LAVORO/riferimento/fpc.log" 2>&1 \
    && "$LAVORO/riferimento/tabella_modulo" > "$LAVORO/riferimento/uscita.txt" \
    && cmp -s "$LAVORO/riferimento/uscita.txt" "$RIFERIMENTO/tabella-modulo.txt"; then
  echo "ok   riferimento di tabella e modulo (tests/riferimento)"
else
  echo "FAIL tests/riferimento/tabella-modulo.txt non è ciò che produce tabella_modulo.pas"; grep -E 'Error|Fatal' "$LAVORO/riferimento/fpc.log" | head -5
  diff "$LAVORO/riferimento/uscita.txt" "$RIFERIMENTO/tabella-modulo.txt" 2>/dev/null | head -6; ERRORI=$((ERRORI + 1))
fi

# ---- file di configurazione e sessioni su file: stesso file .ini ai due server, e le sessioni scritte dall'uno
# rilette dall'altro, nei due versi ----
kill -TERM $SERVER_FPC $SERVER_BLAISE 2>/dev/null; wait $SERVER_FPC $SERVER_BLAISE 2>/dev/null
mkdir -p "$LAVORO/conf/www"
cat > "$LAVORO/conf/www/s.psp" <<'PAGINA'
<% if Request.QueryString('metti') <> '' then begin Session['nome'] := Request.QueryString('metti'); Session['conta'] := 7; Session['prezzo'] := 12.5; Session['si'] := True; Session['vuoto'] := ''; Session.Timeout := 30; end; %>
nome=<%= Session['nome'] %> conta=<%= Session['conta'] + 1 %> prezzo=<%= Session['prezzo'] * 2 %> si=<% if Session['si'] then Write('vero'); %> vuoto=[<%= Session['vuoto'] %>] durata=<%= Session.Timeout %> pubblico=<%= Server.PublicUrl %> token=<% if Session.CheckCsrf(Request.QueryString('t')) then Write('vale'); %>
PAGINA
echo '<%= Session.CsrfToken %>' > "$LAVORO/conf/www/t.psp"
# (la porta del file è sbagliata apposta: vince quella della riga di comando)
printf '; il sito di prova\n[psp]\nRoot = %s\nport = 1\nquiet = si\ndev = 0\npublic-url = https://conf.example\nsessions = %s\n\n[db]\nprova = %s\n' \
  "$LAVORO/conf/www" "$LAVORO/conf/sessioni.dat" "$LAVORO/conf/prova.sqlite" > "$LAVORO/conf/psp.ini"
# avvia_conf PROGRAMMA PORTA: il server con quel file; ferma_conf lo ferma (e lui salva le sessioni)
avvia_conf() { "$1" --config="$LAVORO/conf/psp.ini" --port="$2" > "$LAVORO/conf/uscita.txt" 2>&1 & SERVER_CONF=$!
  for tentativo in $(seq 40); do curl -s -o /dev/null "http://127.0.0.1:$2/t.psp" && break; sleep 0.2; done; }
ferma_conf() { kill -TERM $SERVER_CONF 2>/dev/null; wait $SERVER_CONF 2>/dev/null; }
passaggio() { # passaggio CHI_SCRIVE PORTA CHI_RILEGGE PORTA NOME
  local gettone prima dopo
  rm -f "$LAVORO/conf/sessioni.dat" "$LAVORO/conf/barattolo"
  avvia_conf "$1" "$2"
  gettone="$(curl -s -c "$LAVORO/conf/barattolo" "http://127.0.0.1:$2/s.psp?metti=Zo%C3%AB%20%3D%201" > /dev/null; curl -s -b "$LAVORO/conf/barattolo" -c "$LAVORO/conf/barattolo" "http://127.0.0.1:$2/t.psp" | tr -d '\n')"
  prima="$(curl -s -b "$LAVORO/conf/barattolo" "http://127.0.0.1:$2/s.psp?t=$gettone")"
  ferma_conf
  avvia_conf "$3" "$4"
  dopo="$(curl -s -b "$LAVORO/conf/barattolo" "http://127.0.0.1:$4/s.psp?t=$gettone")"
  ferma_conf
  if [ "$prima" = "$dopo" ] && echo "$dopo" | grep -q 'nome=Zoë = 1 conta=8 prezzo=25 si=vero vuoto=\[\] durata=30 pubblico=https://conf.example token=vale' \
      && [ "$(stat -c %a "$LAVORO/conf/sessioni.dat")" = 600 ]; then
    echo "ok   sessioni su file: $5"
  else
    echo "FAIL sessioni su file: $5"; echo "  prima: $prima"; echo "  dopo:  $dopo"; ERRORI=$((ERRORI + 1))
  fi; }
passaggio "$PSPD_FPC" "$PORTA_FPC" "$PSPD_BLAISE" "$PORTA_BLAISE" "scritte dalla versione Free Pascal, rilette da Blaise (stesso --config)"
passaggio "$PSPD_BLAISE" "$PORTA_BLAISE" "$PSPD_FPC" "$PORTA_FPC" "scritte da Blaise, rilette dalla versione Free Pascal"
passaggio "$PSPD_BLAISE" "$PORTA_BLAISE" "$PSPD_BLAISE" "$PORTA_BLAISE" "Blaise le ritrova dopo il riavvio"
# opzioni e file sbagliati: stesso messaggio (prima riga, tolto il nome del programma) e stesso esito
printf '[psp]\ndev = forse\n' > "$LAVORO/conf/rotto.ini"
printf '[psp]\nconfig = altro.ini\n' > "$LAVORO/conf/annidato.ini"
rifiuto() { local nome="$1" programma="$2"; shift 2; timeout 5 "$programma" "$@" > "$LAVORO/conf/rifiuto.txt" 2>&1; echo "esito $?: $(head -1 "$LAVORO/conf/rifiuto.txt" | sed 's/^pspd: //')"; }
for caso in "--root=$LAVORO/conf/www --boh=1" "--root=$LAVORO/conf/www --dev=1" "--root=$LAVORO/conf/www --port" "--config=$LAVORO/conf/rotto.ini" \
    "--config=$LAVORO/conf/annidato.ini" "--config=$LAVORO/conf/manca.ini" "--root=$LAVORO/conf/www --port=99999"; do
  rifiuto fpc "$PSPD_FPC" $caso; done > "$LAVORO/conf/rifiuti-fpc.txt"
for caso in "--root=$LAVORO/conf/www --boh=1" "--root=$LAVORO/conf/www --dev=1" "--root=$LAVORO/conf/www --port" "--config=$LAVORO/conf/rotto.ini" \
    "--config=$LAVORO/conf/annidato.ini" "--config=$LAVORO/conf/manca.ini" "--root=$LAVORO/conf/www --port=99999"; do
  rifiuto blaise "$PSPD_BLAISE" $caso; done > "$LAVORO/conf/rifiuti-blaise.txt"
if [ "$(grep -c '^esito 2: ' "$LAVORO/conf/rifiuti-fpc.txt")" -ge 6 ] && [ "$(head -6 "$LAVORO/conf/rifiuti-fpc.txt")" = "$(head -6 "$LAVORO/conf/rifiuti-blaise.txt")" ] \
    && [ "$(tail -1 "$LAVORO/conf/rifiuti-blaise.txt" | cut -c1-8)" = "esito 2:" ]; then
  echo "ok   opzioni e file di configurazione sbagliati: stessi messaggi, stesso esito (6 casi)"
else
  echo "FAIL opzioni sbagliate: risposte diverse"; diff "$LAVORO/conf/rifiuti-fpc.txt" "$LAVORO/conf/rifiuti-blaise.txt" | cut -c1-200 | head -10; ERRORI=$((ERRORI + 1))
fi

# ---- posta verso un relay SMTP: stessa lettera, stessi esiti (relay che rifiuta, che tace, che non c'è) ----
PORTA_RELAY="${PORTA_RELAY:-8195}"
mkdir -p "$LAVORO/relay/www"
cat > "$LAVORO/relay/www/posta.psp" <<'PAGINA'
<% if Server.SendMail(Request.QueryString('a'), 'Città: prova n. 1 — è arrivata?', 'Buongiorno,' + #13#10 + '.questa riga comincia con un punto' + #13#10 + '.' + #13#10 + 'Totale: 166,70 €') then Write('inviata') else Write('non inviata'); %>
PAGINA
python3 "$HERE/tools/relay_finto.py" "$PORTA_RELAY" "$LAVORO/relay/lettere" & RELAY=$!
for tentativo in $(seq 40); do (exec 3<>"/dev/tcp/127.0.0.1/$PORTA_RELAY") 2>/dev/null && break; sleep 0.1; done
posta_relay() { # posta_relay NOME PROGRAMMA PORTA: quattro invii, esiti e tempi in relay/esiti-NOME.txt
  local inizio fine risposta
  "$2" --root="$LAVORO/relay/www" --port="$3" --quiet --mail="smtp://127.0.0.1:$PORTA_RELAY" --mail-from=sito@example.com > "$LAVORO/relay/uscita-$1.txt" 2>&1 & SERVER_RELAY=$!
  for tentativo in $(seq 40); do curl -s -o /dev/null "http://127.0.0.1:$3/manca" && break; sleep 0.2; done
  for destinatario in ada@example.com rifiutato@example.com pieno@example.com muto@example.com; do
    inizio=$(date +%s); risposta="$(curl -s "http://127.0.0.1:$3/posta.psp?a=$destinatario")"; fine=$(date +%s)
    echo "$destinatario: $risposta$([ $((fine - inizio)) -gt 9 ] && echo ' TROPPO LENTA')"
  done > "$LAVORO/relay/esiti-$1.txt"
  kill -TERM $SERVER_RELAY 2>/dev/null; wait $SERVER_RELAY 2>/dev/null
  # ciò che il server dice a chi guarda il registro, senza il nome del programma
  grep -o 'posta, .*' "$LAVORO/relay/uscita-$1.txt" >> "$LAVORO/relay/esiti-$1.txt"
  # e a relay spento
  "$2" --root="$LAVORO/relay/www" --port="$3" --quiet --mail="smtp://127.0.0.1:1" --mail-from=sito@example.com > /dev/null 2>&1 & SERVER_RELAY=$!
  for tentativo in $(seq 40); do curl -s -o /dev/null "http://127.0.0.1:$3/manca" && break; sleep 0.2; done
  echo "relay spento: $(curl -s "http://127.0.0.1:$3/posta.psp?a=ada@example.com")" >> "$LAVORO/relay/esiti-$1.txt"
  kill -TERM $SERVER_RELAY 2>/dev/null; wait $SERVER_RELAY 2>/dev/null; }
posta_relay fpc "$PSPD_FPC" "$PORTA_FPC"
posta_relay blaise "$PSPD_BLAISE" "$PORTA_BLAISE"
kill $RELAY 2>/dev/null; wait $RELAY 2>/dev/null
for lettera in "$LAVORO"/relay/lettere/*.eml; do sed -E 's/^(Date|Message-ID): .*/\1: …/' "$lettera" > "$lettera.senza-data"; done
if [ "$(ls "$LAVORO"/relay/lettere/*.eml 2>/dev/null | wc -l)" = 2 ] && cmp -s "$LAVORO/relay/lettere/001.eml.senza-data" "$LAVORO/relay/lettere/002.eml.senza-data" \
    && grep -q '^X-Envelope-From: sito@example.com' "$LAVORO/relay/lettere/002.eml" && grep -q '^X-Envelope-To: ada@example.com' "$LAVORO/relay/lettere/002.eml" \
    && [ "$(python3 -c 'import email,sys; print(email.message_from_binary_file(open(sys.argv[1],"rb")).get_payload(decode=True).decode().splitlines()[1])' "$LAVORO/relay/lettere/002.eml")" = ".questa riga comincia con un punto" ]; then
  echo "ok   posta via relay: la stessa lettera dai due server (busta, intestazioni, corpo)"
else
  echo "FAIL posta via relay: lettere diverse o mancanti"; diff "$LAVORO/relay/lettere/001.eml.senza-data" "$LAVORO/relay/lettere/002.eml.senza-data" | head -6; ERRORI=$((ERRORI + 1))
fi
if cmp -s "$LAVORO/relay/esiti-fpc.txt" "$LAVORO/relay/esiti-blaise.txt" && [ "$(grep -c ': non inviata$' "$LAVORO/relay/esiti-blaise.txt")" = 4 ] \
    && [ "$(grep -c '^posta, ' "$LAVORO/relay/esiti-blaise.txt")" = 3 ] && grep -q '^ada@example.com: inviata$' "$LAVORO/relay/esiti-blaise.txt"; then
  echo "ok   posta via relay: rifiuto, casella piena, relay che tace (entro il tempo massimo) e relay spento, stessi esiti e stesso registro"
else
  echo "FAIL posta via relay: esiti diversi"; diff "$LAVORO/relay/esiti-fpc.txt" "$LAVORO/relay/esiti-blaise.txt" | cut -c1-200 | head -8; cat "$LAVORO/relay/esiti-blaise.txt" | cut -c1-160; ERRORI=$((ERRORI + 1))
fi
non_parte "relay con utente e parola d'ordine nell'indirizzo" "$LAVORO/relay/www" --mail=smtp://utente:parola@host --mail-from=sito@example.com
non_parte "relay con una porta che non è una porta" "$LAVORO/relay/www" --mail=smtp://host:70000 --mail-from=sito@example.com

# ---- PostgreSQL: le stesse pagine sui due server, se PSP_TEST_PG dice dov'è un server di prova (un indirizzo
# come per --db; la base viene sporcata con le tabelle psp_confronto_… e psp_casi_…) ----
if [ -n "${PSP_TEST_PG:-}" ]; then
  "$PSPD_FPC" --root="$HERE/../tests/pagine-pg" --port="$PORTA_FPC" --dev --quiet --db="pg=$PSP_TEST_PG" > "$LAVORO/fpc.log" 2>&1 & SERVER_FPC=$!
  "$PSPD_BLAISE" --root="$HERE/../tests/pagine-pg" --port="$PORTA_BLAISE" --dev --quiet --db="pg=$PSP_TEST_PG" > "$LAVORO/blaise.log" 2>&1 & SERVER_BLAISE=$!
  for porta in $PORTA_FPC $PORTA_BLAISE; do
    for tentativo in $(seq 40); do curl -s -o /dev/null "http://127.0.0.1:$porta/manca" && break; sleep 0.2; done
  done
  # ogni server ha le sue tabelle (?lato=): la base è la stessa
  confronta_pg() {
    chiedi fpc "$PORTA_FPC" "$1?lato=a"
    chiedi blaise "$PORTA_BLAISE" "$1?lato=b"
    if grep -q '^stato: 500' "$LAVORO/fpc.txt" && [[ "$1" != errore-* ]]; then
      echo "FAIL PostgreSQL $1: errore inatteso"; head -3 "$LAVORO/fpc.txt" | cut -c1-300; ERRORI=$((ERRORI + 1))
    elif cmp -s "$LAVORO/fpc.txt" "$LAVORO/blaise.txt" && [ "$(wc -c < "$LAVORO/fpc.txt")" -gt 20 ]; then
      echo "ok   PostgreSQL $1"
    else
      echo "FAIL PostgreSQL $1"; diff "$LAVORO/fpc.txt" "$LAVORO/blaise.txt" | cut -c1-200 | head -12; ERRORI=$((ERRORI + 1))
    fi
  }
  # due volte: la seconda sulle connessioni tenute da parte
  for giro in 1 2; do
    confronta_pg tipi.psp
    confronta_pg casi.psp
    confronta_pg dopo.psp
  done
  confronta_pg errore-sql.psp
  confronta_pg errore-lenta.psp
  confronta_pg dopo.psp
  kill -TERM $SERVER_FPC $SERVER_BLAISE 2>/dev/null; wait $SERVER_FPC $SERVER_BLAISE 2>/dev/null
  non_parte "indirizzo di PostgreSQL senza utente" "$HERE/../tests/pagine-pg" --db=pg=postgres://host/base
  non_parte "indirizzo di PostgreSQL con un'opzione sconosciuta" "$HERE/../tests/pagine-pg" --db="pg=postgres://ada@host/base?boh=1"
else
  echo "---- PostgreSQL: saltato (PSP_TEST_PG non impostata)"
fi

# ---- MySQL e MariaDB: le stesse pagine sui due server, per ogni server di prova indicato da PSP_TEST_MYSQL e
# PSP_TEST_MYSQL8 (indirizzi come per --db; la base viene sporcata con le tabelle psp_confronto_… e psp_casi_…) ----
for variabile in PSP_TEST_MYSQL PSP_TEST_MYSQL8; do
  indirizzo="${!variabile:-}"
  if [ -z "$indirizzo" ]; then
    echo "---- MySQL: saltato ($variabile non impostata)"
    continue
  fi
  "$PSPD_FPC" --root="$HERE/../tests/pagine-mysql" --port="$PORTA_FPC" --dev --quiet --db="my=$indirizzo" > "$LAVORO/fpc.log" 2>&1 & SERVER_FPC=$!
  "$PSPD_BLAISE" --root="$HERE/../tests/pagine-mysql" --port="$PORTA_BLAISE" --dev --quiet --db="my=$indirizzo" > "$LAVORO/blaise.log" 2>&1 & SERVER_BLAISE=$!
  for porta in $PORTA_FPC $PORTA_BLAISE; do
    for tentativo in $(seq 40); do curl -s -o /dev/null "http://127.0.0.1:$porta/manca" && break; sleep 0.2; done
  done
  confronta_mysql() {
    chiedi fpc "$PORTA_FPC" "$1?lato=a"
    chiedi blaise "$PORTA_BLAISE" "$1?lato=b"
    if grep -q '^stato: 500' "$LAVORO/fpc.txt" && [[ "$1" != errore-* ]]; then
      echo "FAIL $variabile $1: errore inatteso"; head -3 "$LAVORO/fpc.txt" | cut -c1-300; ERRORI=$((ERRORI + 1))
    elif cmp -s "$LAVORO/fpc.txt" "$LAVORO/blaise.txt" && [ "$(wc -c < "$LAVORO/fpc.txt")" -gt 20 ]; then
      echo "ok   $variabile $1"
    else
      echo "FAIL $variabile $1"; diff "$LAVORO/fpc.txt" "$LAVORO/blaise.txt" | cut -c1-200 | head -12; ERRORI=$((ERRORI + 1))
    fi
  }
  # due volte: la seconda sulle connessioni tenute da parte
  for giro in 1 2; do
    confronta_mysql tipi.psp
    confronta_mysql casi.psp
    confronta_mysql dopo.psp
  done
  confronta_mysql errore-sql.psp
  confronta_mysql errore-lenta.psp
  confronta_mysql dopo.psp
  kill -TERM $SERVER_FPC $SERVER_BLAISE 2>/dev/null; wait $SERVER_FPC $SERVER_BLAISE 2>/dev/null
done

# ---- le regole della bottega (prezzi, carrello nella sessione, numeri, pagine): lo stesso programma nelle due
# versioni del sito, tests/riferimento/bottega_regole.pas e blaise/examples/bottega/src/regole.pas ----
REGOLE_BLAISE="$(dirname "$BOTTEGA_BLAISE")/regole"
mkdir -p "$LAVORO/regole"
if fpc -Fu"$HERE/../src" -Fu"$SORGENTI_PS" -Fi"$SORGENTI_PS" -Fu"$HERE/../src/fpc-webp" -Fi"$HERE/../src/fpc-webp" \
    -Fu"$HERE/../examples/bottega/src/models" -FU"$LAVORO/regole" -FE"$LAVORO/regole" "$RIFERIMENTO/bottega_regole.pas" > "$LAVORO/regole/fpc.log" 2>&1 \
    && "$LAVORO/regole/bottega_regole" > "$LAVORO/regole/fpc.txt" && [ -x "$REGOLE_BLAISE" ] && "$REGOLE_BLAISE" > "$LAVORO/regole/blaise.txt" \
    && [ "$(grep -c . "$LAVORO/regole/fpc.txt")" -ge 80 ] && cmp -s "$LAVORO/regole/fpc.txt" "$LAVORO/regole/blaise.txt"; then
  echo "ok   regole della bottega uguali nelle due versioni ($(grep -c . "$LAVORO/regole/fpc.txt") righe)"
else
  echo "FAIL regole della bottega diverse (o un programma manca: blaise/examples/bottega/build.sh)"; grep -E 'Error|Fatal' "$LAVORO/regole/fpc.log" | head -5
  diff "$LAVORO/regole/fpc.txt" "$LAVORO/regole/blaise.txt" 2>/dev/null | cut -c1-200 | head -10; ERRORI=$((ERRORI + 1))
fi

if [ $ERRORI = 0 ]; then echo "TUTTO OK"; else echo "$ERRORI DIFFERENZE"; fi
exit $ERRORI
