#!/bin/bash
# Le risposte di sempre: avvia il server sulle pagine di tests/pagine (e sulle altre radici di prova) e
# pretende da ogni richiesta ciò che è registrato in tests/attese: stato, intestazioni che contano e corpo,
# byte per byte. Di una pagina che fallisce si confrontano stato, file, riga, colonna e tipo dell'errore.
# Le attese sono nate dalle risposte della versione per Free Pascal (ramo fpc), quando i due server
# rispondevano uguale.
#   REGISTRA=1   riscrive le attese con ciò che il server risponde ora: poi si guarda «git diff tests/attese»
#   TIENI=1      la cartella di lavoro resta, per guardare le risposte
#   PSPD, NEGOZIO, SCHELETRO, BOTTEGA, REGOLE   i programmi da provare;  PORTA, PORTA_RELAY   le porte
# Ultima riga attesa: TUTTO OK.
# ordinamenti (sort, elenchi di file) uguali su ogni macchina, qualunque sia la lingua del sistema
export LC_ALL=C
HERE="$(cd "$(dirname "$0")" && pwd)"
PAGINE="$HERE/tests/pagine"
ATTESE="${ATTESE:-$HERE/tests/attese}"
PSPD="${PSPD:-$HERE/pspd/target/pspd}"
PORTA="${PORTA:-8196}"
LAVORO="$(mktemp -d "${TMPDIR:-/tmp}/psp-confronta.XXXXXX")"
[ -x "$PSPD" ] || { echo "manca $PSPD"; exit 2; }
if ss -ltn 2> /dev/null | grep -q ":$PORTA "; then echo "la porta $PORTA è occupata"; exit 2; fi
mkdir -p "$LAVORO/caricati"
"$PSPD" --root="$PAGINE" --port="$PORTA" --dev --quiet --db="prova=$LAVORO/prova.sqlite" --log="$LAVORO/registro.txt" --uploads="$LAVORO/caricati" > "$LAVORO/server.log" 2>&1 &
SERVER=$!
trap 'kill -TERM $SERVER 2>/dev/null; wait $SERVER 2>/dev/null; [ -n "${TIENI:-}" ] && echo "lavoro: $LAVORO" || rm -rf "$LAVORO"' EXIT
for tentativo in $(seq 20); do curl -s -o /dev/null "http://127.0.0.1:$PORTA/stile.css" && break; sleep 0.3; done
kill -0 $SERVER 2>/dev/null || { echo "il server non parte: la porta $PORTA è libera?"; exit 1; }
ERRORI=0
ferma() { kill -TERM $SERVER 2>/dev/null; wait $SERVER 2>/dev/null; }
# attesa NOME FILE: FILE dice ciò che è registrato in tests/attese/NOME (con REGISTRA=1 lo registra).
# Prima toglie ciò che cambia da una macchina all'altra: la cartella di lavoro e la porta.
attesa() {
  LC_ALL=C sed "s|$LAVORO|LAVORO|g; s|127\.0\.0\.1:$PORTA|127.0.0.1:PORTA|g" "$2" > "$LAVORO/ora.txt"
  if [ -n "${REGISTRA:-}" ]; then mkdir -p "$(dirname "$ATTESE/$1")" && cp "$LAVORO/ora.txt" "$ATTESE/$1"; return; fi
  cmp -s "$ATTESE/$1" "$LAVORO/ora.txt"
}
# dopo un'attesa fallita: le prime righe diverse
diverso() { diff "$ATTESE/$1" "$LAVORO/ora.txt" 2>&1 | cut -c1-300 | head -${2:-20} | sed 's/^/     /'; }
# Scrive in $LAVORO/risposta.txt ciò che si confronta della risposta del server.
chiedi() {
  local indirizzo="$1" stato
  shift
  stato=$(curl -s --path-as-is -H 'X-Chiesto: intestazione chiesta' -D "$LAVORO/risposta.head" -o "$LAVORO/risposta.body" \
    -w '%{http_code}' "$@" "http://127.0.0.1:$PORTA/$indirizzo")
  {
    echo "stato: $stato"
    # di una scadenza resta solo che c'è: giorno e ora cambiano
    grep -i -E '^(content-type|location|x-prova|set-cookie|cache-control|allow|content-disposition):' "$LAVORO/risposta.head" | tr -d '\r' \
      | tr 'A-Z' 'a-z' | sed -E 's/expires=[a-z]{3}, [0-9]{2} [a-z]{3} [0-9]{4} [0-9]{2}:[0-9]{2}:[0-9]{2} gmt/expires=quando/; s/(pspsessionid|pspcsrf)=[0-9a-f]{32,}/\1=…/' | sort
    if [ "$stato" = 500 ]; then
      grep -o -E '<pre>[^(<]*\([0-9]+,[0-9]+\): errore di [a-z]+' "$LAVORO/risposta.body" || cat "$LAVORO/risposta.body"
    else
      cat "$LAVORO/risposta.body"
    fi
  } > "$LAVORO/risposta.txt"
}
# confronta INDIRIZZO [opzioni di curl...]: la risposta contro tests/attese/GRUPPO/PAGINA.N.txt, dove N conta
# le richieste fatte a quella pagina (una richiesta nuova si aggiunge in fondo alle sue: le altre non cambiano nome)
declare -A VOLTE
GRUPPO=pagine
confronta() {
  local sigla nome
  chiedi "$@"
  sigla="$GRUPPO/$(printf '%s' "${1%%\?*}" | tr -c 'A-Za-z0-9._-' '_')"
  VOLTE[$sigla]=$(( ${VOLTE[$sigla]:-0} + 1 ))
  nome="$sigla.${VOLTE[$sigla]}.txt"
  # un errore registrato non è un successo: un 500 va bene solo dove è voluto
  if grep -q '^stato: 500' "$LAVORO/risposta.txt" && [[ "$1" != errore-* && "$1" != cookie-rifiutato.psp ]]; then
    echo "FAIL $1: 500 non voluto"; sed -n 2,4p "$LAVORO/risposta.txt" | sed 's/^/     /'; ERRORI=$((ERRORI + 1))
  elif attesa "$nome" "$LAVORO/risposta.txt"; then
    echo "ok   $1${2:+ [$2 …]} ($(head -1 "$LAVORO/risposta.txt"))"
  else
    echo "FAIL $1 (tests/attese/$nome)"; diverso "$nome"; ERRORI=$((ERRORI + 1))
  fi
}

for pagina in costrutti.psp stringhe.psp numeri.psp array.psp booleani.psp prova-try.psp date.psp date-tipi.psp include.psp \
    'oggetti.psp?nome=Ada&testo=a%20b%26c+d%C3%A8' stato.psp rimanda.psp rimanda-per-sempre.psp finisce.psp \
    errore-compilazione.psp errore-esecuzione.psp errore-incluso.psp errore-traduzione.psp \
    utf8.psp utilita.psp controlli.psp qr.psp registro.psp numeri-formati.psp divisione.psp stile.css manca.psp before.psp parti/testa.inc _riservata/segreta.psp ../psptests.pas; do
  confronta "$pagina"
done

# moduli inviati, cookie, metodi
confronta 'modulo.psp?nome=query&colore=rosso&colore=verde'
confronta 'modulo.psp?nome=query&colore=rosso&colore=verde' -d 'nome=Ada+Lovelace&citta=Londra&scelta=uno&scelta=due&scelta=tre&testo=a%26b%3Dc+%C3%A8+%3Cb%3E'
confronta modulo.psp -d 'scelta=sola&vuoto=&senzauguale'
confronta modulo.psp -d ''
# un corpo JSON: i suoi campi dove stanno quelli di un modulo; uno che non si legge è un 400
confronta modulo.psp -H 'Content-Type: application/json' -d '{"nome": "Ada \"Lovelace\"", "citta": "Londra", "scelta": ["uno", "due"], "testo": "a&b=c è <b>", "vuoto": null, "quanti": 3, "si": true}'
confronta modulo.psp -H 'Content-Type: application/json; charset=utf-8' -d '{"nome": '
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
confronta date-dati.psp
confronta errore-dati.psp
confronta errore-dati-fine.psp
confronta 'dati-transazione.psp?passo=dopo-l-errore'

# ---- file caricati: ogni server ha la sua cartella (--uploads), vuota all'avvio ----
IMMAGINI="$HERE/tests/immagini"
printf 'solo testo\n' > "$LAVORO/nota.txt"; : > "$LAVORO/vuoto.bin"; printf '%%PDF-1.4 finto' > "$LAVORO/finto.pdf"
printf 'PK\003\004 finto' > "$LAVORO/finto.zip"; printf '<%% Write(1); %%>' > "$LAVORO/cattiva.psp"
# (300 000 byte sempre uguali: la sua impronta è nelle attese)
seq 1 60000 | head -c 300000 > "$LAVORO/grande.bin"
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
# la cartella: i file salvati, con i loro byte e i loro permessi
( cd "$LAVORO/caricati" && for file in *; do echo "$(stat -c '%a %s' "$file") $(sha256sum < "$file" | cut -c1-16) $file"; done ) > "$LAVORO/cartella.txt"
if [ "$(wc -l < "$LAVORO/cartella.txt")" -ge 20 ] && attesa caricati/cartella.txt "$LAVORO/cartella.txt"; then
  echo "ok   file salvati: $(wc -l < "$LAVORO/cartella.txt") file, byte e permessi di sempre"
else
  echo "FAIL file salvati"; diverso caricati/cartella.txt 12; ERRORI=$((ERRORI + 1))
fi

# ---- riduzione delle immagini: le risposte, e dei file ridotti nome, tipo e misure (i byte dipendono
# dalla versione di libgd) ----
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
# (file: «JPEG image data, …, precision 8, 200x150, components 3»; l'ultima misura è quella dell'immagine)
( cd "$LAVORO/caricati" && for file in $(ls | grep -E -- '-[rtde]\.(jpg|jpeg|png)$'); do
    echo "$file $(file -b "$file" | cut -d' ' -f1) $(file -b "$file" | grep -o '[0-9]\+ *x *[0-9]\+' | tail -1 | tr -d ' ')"; done ) > "$LAVORO/ridotte.txt"
if [ "$(wc -l < "$LAVORO/ridotte.txt")" -ge 60 ] && attesa caricati/ridotte.txt "$LAVORO/ridotte.txt"; then
  echo "ok   immagini ridotte: $(wc -l < "$LAVORO/ridotte.txt") file con i nomi, il tipo e le misure di sempre"
else
  echo "FAIL immagini ridotte ($(wc -l < "$LAVORO/ridotte.txt") file)"; diverso caricati/ridotte.txt 12; ERRORI=$((ERRORI + 1))
fi

# ---- scambi di più richieste: sessioni, token dei moduli, messaggi «flash», Application ----
# Il visitatore ha il suo barattolo di cookie. Identificativi e token cambiano a ogni avvio: nel
# confronto il loro valore è sostituito, restano nome e attributi del cookie.
# passo PORTA INDIRIZZO [opzioni di curl...]: una richiesta col barattolo, e ciò che si confronta.
passo() {
  local porta="$1" indirizzo="$2" stato
  shift 2
  stato=$(curl -s -b "$LAVORO/barattolo-$porta" -c "$LAVORO/barattolo-$porta" -D "$LAVORO/passo.head" \
    -o "$LAVORO/passo.body" -w '%{http_code}' "$@" "http://127.0.0.1:$porta/$indirizzo")
  echo "--- $indirizzo ${*:+[$# opzioni]} stato: $stato"
  grep -i '^set-cookie:' "$LAVORO/passo.head" | tr -d '\r' | sed -E 's/^[^:]*: //; s/=[0-9a-f]{32,}/=…/; s/[Ee]xpires=[A-Za-z]{3}, [0-9]{2} [A-Za-z]{3} [0-9]{4} [0-9]{2}:[0-9]{2}:[0-9]{2} GMT/expires=quando/' | sort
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
# Un token monouso dei moduli (apre la sessione; non si confronta: si usa).
monouso_di() { curl -s -b "$LAVORO/barattolo-$1" -c "$LAVORO/barattolo-$1" "http://127.0.0.1:$1/monouso.psp?mostra=1" | tr -d '\n'; }
scambio_monouso() {
  local primo secondo
  passo "$1" 'monouso.psp' -d 'once=0123456789abcdef0123456789abcdef'
  primo=$(monouso_di "$1")
  secondo=$(monouso_di "$1")
  echo "token monouso: ${#primo} caratteri"
  passo "$1" 'monouso.psp' -d "once=$primo"
  passo "$1" 'monouso.psp' -d "once=$primo"
  passo "$1" 'monouso.psp' -d "once=${secondo%?}x"
  passo "$1" 'monouso.psp' -d "once=$secondo"
  passo "$1" 'monouso.psp' -d "once=$secondo"
  passo "$1" 'monouso.psp' -d 'once='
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
for scambio in sessione token monouso flash applicazione; do
  rm -f "$LAVORO/barattolo-$PORTA"
  "scambio_$scambio" "$PORTA" > "$LAVORO/scambio.txt" 2>&1
  # un 500 va bene solo dove è voluto: le pagine sessione-errore con un caso
  if grep 'stato: 500' "$LAVORO/scambio.txt" | grep -q -v 'sessione-errore.psp?caso=[a-z]* *stato: 500'; then
    echo "FAIL scambio $scambio: 500 non voluto"; grep -A2 'stato: 500' "$LAVORO/scambio.txt" | head -6 | sed 's/^/     /'
    ERRORI=$((ERRORI + 1))
  elif attesa "scambi/$scambio.txt" "$LAVORO/scambio.txt"; then
    echo "ok   scambio $scambio ($(grep -c '^--- ' "$LAVORO/scambio.txt") richieste)"
  else
    echo "FAIL scambio $scambio"; diverso "scambi/$scambio.txt" 30; ERRORI=$((ERRORI + 1))
  fi
  # MOSTRA=1 fa vedere ciò che si è confrontato
  if [ -n "${MOSTRA:-}" ]; then cat "$LAVORO/scambio.txt"; fi
done

# ---- codice d'avvio e indirizzi con parametri: un'altra radice, con la sua global.psp ----
ferma

# il registro delle richieste (--log): le righe di sempre, tolti l'ora, i millisecondi e il testo
# dell'errore (restano file, riga e colonna)
sed -E 's/^[0-9-]{10}T[0-9:]{8} //; s/ [0-9]+ms / /; s/( "[^"(]*\([0-9]+,[0-9]+\): errore di [a-z]+).*$/\1/' "$LAVORO/registro.txt" > "$LAVORO/righe.txt"
if [ "$(wc -l < "$LAVORO/righe.txt")" -gt 50 ] && attesa registro.txt "$LAVORO/righe.txt"; then
  echo "ok   registro: $(wc -l < "$LAVORO/righe.txt") righe, quelle di sempre"
else
  echo "FAIL registro delle richieste ($(wc -l < "$LAVORO/righe.txt") righe)"; diverso registro.txt 12; ERRORI=$((ERRORI + 1))
fi
AVVIO="$HERE/tests/pagine-avvio"
GRUPPO=avvio
mkdir -p "$LAVORO/posta"
"$PSPD" --root="$AVVIO" --port="$PORTA" --dev --quiet --trust-proxy --public-url=https://Sito.Example:8443/ --mail="dir:$LAVORO/posta" --mail-from=sito@example.com > "$LAVORO/server.log" 2>&1 &
SERVER=$!
for tentativo in $(seq 20); do curl -s -o /dev/null "http://127.0.0.1:$PORTA/index.psp" && break; sleep 0.3; done
kill -0 $SERVER 2>/dev/null || { echo "FAIL il server non parte sulla radice con global.psp"; cat "$LAVORO/server.log"; ERRORI=$((ERRORI + 1)); }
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
for messaggio in "$LAVORO/posta"/*.eml; do
  [ -f "$messaggio" ] && grep -v -E '^(Date|Message-ID): ' "$messaggio" | od -c -A n | tr -d '\n' && echo
done | sort > "$LAVORO/posta.txt"
ls -A "$LAVORO/posta" | grep -c -v '\.eml$' >> "$LAVORO/posta.txt"
if [ "$(grep -c . "$LAVORO/posta.txt")" = 6 ] && attesa avvio/posta-cartella.txt "$LAVORO/posta.txt"; then
  echo "ok   posta: i 5 messaggi di sempre nella cartella"
else
  echo "FAIL posta: messaggi diversi (o non cinque)"; diverso avvio/posta-cartella.txt 8; ERRORI=$((ERRORI + 1))
fi
# posta con HTML, copie e allegati: ciò che la pagina prepara prima di SendMail (nella cartella le copie
# nascoste sono una riga Bcc in testa al file)
confronta posta-ricca.psp
for oggetto in 'Ricca: ' 'Dopo la ricca' 'Due versioni'; do
  for messaggio in "$LAVORO/posta"/*.eml; do
    python3 "$HERE/tools/leggi_lettera.py" "$messaggio" > "$LAVORO/lettera-letta.txt"
    grep -q "^Subject: $oggetto" "$LAVORO/lettera-letta.txt" && cat "$LAVORO/lettera-letta.txt" && echo
  done
done > "$LAVORO/posta-ricca.txt"
if [ "$(grep -c '^Subject: ' "$LAVORO/posta-ricca.txt")" = 3 ] && attesa avvio/posta-ricca-cartella.txt "$LAVORO/posta-ricca.txt"; then
  echo "ok   posta: HTML, a chi rispondere, copie e allegati nel messaggio; il messaggio dopo ne è senza"
else
  echo "FAIL posta: il messaggio con HTML, copie e allegati è diverso"; diverso avvio/posta-ricca-cartella.txt 12; ERRORI=$((ERRORI + 1))
fi

# Un sito che non si avvia bene non parte.
# non_parte DESCRIZIONE RADICE [opzioni...]
non_parte() {
  local descrizione="$1" radice="$2" esito
  shift 2
  timeout 5 "$PSPD" --root="$radice" --port="$PORTA" "$@" > "$LAVORO/non-parte.log" 2>&1
  esito=$?
  if [ $esito = 0 ] || [ $esito = 124 ]; then
    echo "FAIL $descrizione: il server è partito (esito $esito)"; ERRORI=$((ERRORI + 1)); return
  fi
  echo "ok   non parte: $descrizione"
}
ferma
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
non_parte "mittente della posta che non è un indirizzo" "$AVVIO" --mail="dir:$LAVORO/posta" --mail-from=nessuno

# ---- oggetti del sito: il programma «negozio» (un oggetto per pagina, uno condiviso, uno restituito
# da un metodo) sulle pagine di tests/pagine-oggetti ----
NEGOZIO="${NEGOZIO:-$HERE/examples/negozio/target/negozio}"
if [ -x "$NEGOZIO" ]; then
  "$NEGOZIO" --root="$HERE/tests/pagine-oggetti" --port="$PORTA" --dev --quiet > "$LAVORO/server.log" 2>&1 &
  SERVER=$!
  for tentativo in $(seq 20); do curl -s -o /dev/null "http://127.0.0.1:$PORTA/oggetti.psp" && break; sleep 0.3; done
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
  scambio_oggetti "$PORTA" > "$LAVORO/oggetti.txt"
  if grep -q 'pezzi 10 righe 3' "$LAVORO/oggetti.txt" && grep -q 'totale .* CHF' "$LAVORO/oggetti.txt" \
      && grep -q 'errore di esecuzione' "$LAVORO/oggetti.txt" && attesa oggetti.txt "$LAVORO/oggetti.txt"; then
    echo "ok   scambio oggetti del sito ($(grep -c '^--- ' "$LAVORO/oggetti.txt") richieste)"
  else
    echo "FAIL scambio oggetti del sito"; diverso oggetti.txt; ERRORI=$((ERRORI + 1))
    [ "${MOSTRA:-}" = 1 ] && cat "$LAVORO/oggetti.txt"
  fi
  ferma
else
  echo "FAIL manca il programma negozio ($NEGOZIO: ./build.sh)"; ERRORI=$((ERRORI + 1))
fi

# ---- controller e viste: il programma «scheletro» con la sua radice, le sue viste e una base nuova ----
SCHELETRO="${SCHELETRO:-$HERE/examples/scheletro/target/scheletro}"
SITO="${SITO_SCHELETRO:-$HERE/examples/scheletro}"
if [ -x "$SCHELETRO" ]; then
  "$SCHELETRO" --root="$SITO/www" --views="$SITO/views" --context="$SITO/context.xml" --port="$PORTA" --dev --quiet --db="scheletro=$LAVORO/scheletro.sqlite" > "$LAVORO/server.log" 2>&1 &
  SERVER=$!
  for tentativo in $(seq 20); do curl -s -o /dev/null "http://127.0.0.1:$PORTA/stile.css" && break; sleep 0.3; done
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
  scambio_scheletro "$PORTA" > "$LAVORO/scheletro.txt"
  if grep -q 'Appunto salvato' "$LAVORO/scheletro.txt" && grep -q 'Appunto tolto' "$LAVORO/scheletro.txt" \
      && grep -q 'stato: 403' "$LAVORO/scheletro.txt" && grep -q 'stato: 405' "$LAVORO/scheletro.txt" \
      && grep -q 'Scrivi un titolo' "$LAVORO/scheletro.txt" && ! grep -q 'stato: 500' "$LAVORO/scheletro.txt" \
      && attesa scheletro.txt "$LAVORO/scheletro.txt"; then
    echo "ok   scambio controller e viste ($(grep -c '^--- ' "$LAVORO/scheletro.txt") richieste)"
  else
    echo "FAIL scambio controller e viste"; diverso scheletro.txt 30; ERRORI=$((ERRORI + 1))
    [ "${MOSTRA:-}" = 1 ] && cat "$LAVORO/scheletro.txt"
  fi
  ferma
else
  echo "FAIL manca il programma scheletro ($SCHELETRO: ./build.sh)"; ERRORI=$((ERRORI + 1))
fi

# ---- un sito intero con controller e viste: la «bottega» (examples/bottega) dall'home all'area riservata,
# oltre 400 richieste: pagine, lettere e righe della base di sempre. Le attese sono un'istantanea del sito
# (non vengono dalla versione Free Pascal, che aveva altre viste): dopo un cambio voluto, REGISTRA=1. ----
BOTTEGA="${BOTTEGA:-$HERE/examples/bottega/target/bottega}"
if [ -x "$BOTTEGA" ] && declare -F giro > /dev/null; then
  SITO="$HERE/examples/bottega"
  mkdir -p "$LAVORO/bottega-posta" "$LAVORO/bottega-caricati"
  # l'amministratore del confronto: nome e parola valgono solo per questo server
  export BOTTEGA_ADMIN=confronto BOTTEGA_ADMIN_PASSWORD=parola-solo-per-il-confronto
  "$BOTTEGA" --root="$SITO/www" --views="$SITO/views" --context="$SITO/context.xml" --port="$PORTA" --db="bottega=$LAVORO/bottega.sqlite" \
    --mail="dir:$LAVORO/bottega-posta" --mail-from=bottega@example.com --uploads="$LAVORO/bottega-caricati" --public-url=https://bottega.example --quiet > "$LAVORO/server.log" 2>&1 &
  SERVER=$!
  unset BOTTEGA_ADMIN BOTTEGA_ADMIN_PASSWORD
  for tentativo in $(seq 40); do curl -s -o /dev/null "http://127.0.0.1:$PORTA/stile.css" && break; sleep 0.3; done
  # il token dei moduli com'è scritto in una pagina
  gettone_da() { curl -s -b "$LAVORO/barattolo-$1" -c "$LAVORO/barattolo-$1" "http://127.0.0.1:$1/$2" | grep -o 'name="token" value="[0-9a-f]*"' | head -1 | cut -d'"' -f4; }
  # invio PORTA INDIRIZZO campo=valore…: un modulo col token in vigore
  invio() { local porta="$1" indirizzo="$2" campi=() campo; shift 2
    for campo in "$@"; do campi+=(--data-urlencode "$campo"); done
    giro "$porta" "$indirizzo" --data-urlencode "token=$GETTONE" "${campi[@]}"; }
  # carica PORTA PRODOTTO FILE TIPO: una foto dal modulo del prodotto
  carica() { giro "$1" "admin/prodotti/$2" -F "token=$GETTONE" -F azione=foto -F "foto=@$3;type=$4"; }
  # i file caricati con le loro misure: i byte dipendono dalla versione di libgd, larghezza e altezza no
  misure() { local file; for file in "$LAVORO/bottega-caricati"/*; do
      [ -f "$file" ] && echo "file $(basename "$file") $(file -b "$file" | grep -o '[0-9]\+ *x *[0-9]\+' | tail -1 | tr -d ' ')"; done; }
  # lettere: le lettere scritte dal server, col corpo decodificato, senza data e identificativo
  lettere() { python3 - "$LAVORO/bottega-posta" <<'PYTHON'
import email, glob, sys
for percorso in sorted(glob.glob(sys.argv[1] + '/*.eml')):
    lettera = email.message_from_binary_file(open(percorso, 'rb'))
    testate = ['%s: %s' % voce for voce in lettera.items() if voce[0].lower() not in ('date', 'message-id')]
    print('|'.join(testate + lettera.get_payload(decode=True).decode('utf-8').split('\n')))
PYTHON
  }
  scambio_bottega() {
    local porta="$1" indirizzo codice immagini="$HERE/tests/immagini" segreto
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
    # il secondo fattore, obbligatorio per chi comanda: data la parola non è dentro, può solo attivarlo
    # (la chiave e i codici di riserva cambiano ogni volta: li toglie senza_giorno)
    for indirizzo in 'admin/ordini' 'admin/codice' 'admin/attiva'; do giro "$porta" "$indirizzo"; done
    invio "$porta" admin/attiva codice=000000
    invio "$porta" admin/attiva codice="$(python3 "$HERE/tools/codice.py" "$LAVORO/bottega.sqlite" confronto)"
    giro "$porta" 'admin/profilo'
    giro "$porta" 'admin/attiva'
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
    misure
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
    misure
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
    segreto="$(lettere | grep -o 'admin/reimposta/[0-9a-f]\{64\}' | tail -1 | cut -d/ -f3)"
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
  scambio_bottega "$PORTA" > "$LAVORO/bottega.txt"
  ferma
  # ciò che cambia da una volta all'altra: il token del collegamento per la parola nuova, e il giorno
  # (date scritte per esteso o in cifre, l'anno nel codice degli ordini)
  senza_giorno() { sed -E 's/(aria-label="Codice QR">.*<path fill="#000" d=")[^"]*/\1DISEGNO/; s/(<code id="segreto">)[A-Z2-7]{32}/\1CHIAVE/; s/secret=[A-Z2-7]{32}/secret=CHIAVE/; s/(<code id="codici-riserva">)[^<]*/\1CODICI/; s/[0-9a-f]{64}/COLLEGAMENTO/g; s/BT[0-9]{4}-/BTANNO-/g; s/bt[0-9]{4}-/btanno-/g; s/[0-9]{4}-[0-9]{2}-[0-9]{2}/DATA/g; s/[0-9]{1,2}\/[0-9]{1,2}\/[0-9]{4}/DATA/g; s/[0-9]{1,2} (gennaio|febbraio|marzo|aprile|maggio|giugno|luglio|agosto|settembre|ottobre|novembre|dicembre) [0-9]{4}/DATA/g'; }
  senza_giorno < "$LAVORO/bottega.txt" > "$LAVORO/bottega.pulito"
  lettere | tr -d '\r' | senza_giorno | sort > "$LAVORO/bottega-posta.txt"
  # le righe di ogni tabella, tolto ciò che cambia da una volta all'altra: date, impronte
  python3 - "$LAVORO/bottega.sqlite" <<'PYTHON' | senza_giorno > "$LAVORO/bottega-base.txt"
import sqlite3, sys
base = sqlite3.connect(sys.argv[1])
cambia = ('creato', 'quando', 'ultimo_accesso', 'scade', 'impronta', 'arrivato', 'offerta_dal', 'offerta_al', 'applied_at', 'token_hash', 'expires_at', 'created_at', 'last_used_at', 'secret', 'last_step', 'code_hash')
for (tabella,) in base.execute("select name from sqlite_master where type = 'table' order by name").fetchall():
    colonne = [riga[1] for riga in base.execute('pragma table_info(%s)' % tabella)]
    for riga in base.execute('select * from %s order by 1' % tabella):
        print(tabella, [(colonna, '…' if colonna in cambia and valore else valore) for colonna, valore in zip(colonne, riga)])
PYTHON
  if grep -q 'stato: 301' "$LAVORO/bottega.txt" && grep -q 'stato: 403' "$LAVORO/bottega.txt" && grep -q 'stato: 401' "$LAVORO/bottega.txt" \
      && grep -q 'stato: 405' "$LAVORO/bottega.txt" && grep -q 'location: /grazie/bt' "$LAVORO/bottega.txt" \
      && grep -q 'ne restano solo' "$LAVORO/bottega.txt" && grep -q 'Il CAP italiano ha cinque cifre' "$LAVORO/bottega.txt" \
      && grep -q 'altro visitatore: 404' "$LAVORO/bottega.txt" \
      && grep -q 'stato: 429\|Foto aggiunta' "$LAVORO/bottega.txt" && grep -q 'file foto-9-grande.jpg 1200x900' "$LAVORO/bottega.txt" \
      && grep -q '<loc>https://bottega.example/in-cucina/padella-in-ferro-28-cm</loc>' "$LAVORO/bottega.txt" \
      && grep -q 'Parola d’ordine cambiata: ora puoi entrare' "$LAVORO/bottega.txt" \
      && ! grep -q 'stato: 50' "$LAVORO/bottega.pulito" && attesa bottega/scambio.txt "$LAVORO/bottega.pulito"; then
    echo "ok   scambio bottega: catalogo, carrello, ordine, tutta l'area riservata ($(grep -c '^--- ' "$LAVORO/bottega.pulito") richieste)"
  else
    echo "FAIL scambio bottega"; diverso bottega/scambio.txt 40; grep -n 'stato: 50' "$LAVORO/bottega.pulito" | head -5; ERRORI=$((ERRORI + 1))
  fi
  if [ "$(grep -c 'Subject' "$LAVORO/bottega-posta.txt")" = 2 ] && grep -q COLLEGAMENTO "$LAVORO/bottega-posta.txt" \
      && attesa bottega/lettere.txt "$LAVORO/bottega-posta.txt"; then
    echo "ok   bottega: le due lettere di sempre (conferma d'ordine, collegamento per la parola nuova)"
  else
    echo "FAIL bottega: lettere diverse (o non due)"; diverso bottega/lettere.txt 6; ERRORI=$((ERRORI + 1))
  fi
  if [ "$(grep -c . "$LAVORO/bottega-base.txt")" -ge 150 ] && grep -q "^registro .*foto.aggiunta" "$LAVORO/bottega-base.txt" \
      && attesa bottega/base.txt "$LAVORO/bottega-base.txt"; then
    echo "ok   bottega: alla fine la base ha le righe di sempre ($(grep -c . "$LAVORO/bottega-base.txt"), tolte date e impronte)"
  else
    echo "FAIL bottega: la base è diversa"; diverso bottega/base.txt 12; ERRORI=$((ERRORI + 1))
  fi
else
  echo "FAIL manca il programma bottega ($BOTTEGA: ./build.sh)"; ERRORI=$((ERRORI + 1))
fi

# ---- file di configurazione e sessioni su file: il server le ritrova dopo il riavvio ----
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
passaggio() { # passaggio NOME: una sessione scritta, il server fermato e riavviato, la sessione riletta
  local gettone prima dopo
  rm -f "$LAVORO/conf/sessioni.dat" "$LAVORO/conf/barattolo"
  avvia_conf "$PSPD" "$PORTA"
  gettone="$(curl -s -c "$LAVORO/conf/barattolo" "http://127.0.0.1:$PORTA/s.psp?metti=Zo%C3%AB%20%3D%201" > /dev/null; curl -s -b "$LAVORO/conf/barattolo" -c "$LAVORO/conf/barattolo" "http://127.0.0.1:$PORTA/t.psp" | tr -d '\n')"
  prima="$(curl -s -b "$LAVORO/conf/barattolo" "http://127.0.0.1:$PORTA/s.psp?t=$gettone")"
  ferma_conf
  avvia_conf "$PSPD" "$PORTA"
  dopo="$(curl -s -b "$LAVORO/conf/barattolo" "http://127.0.0.1:$PORTA/s.psp?t=$gettone")"
  ferma_conf
  if [ "$prima" = "$dopo" ] && echo "$dopo" | grep -q 'nome=Zoë = 1 conta=8 prezzo=25 si=vero vuoto=\[\] durata=30 pubblico=https://conf.example token=vale' \
      && [ "$(stat -c %a "$LAVORO/conf/sessioni.dat")" = 600 ]; then
    echo "ok   sessioni su file: $1"
  else
    echo "FAIL sessioni su file: $1"; echo "  prima: $prima"; echo "  dopo:  $dopo"; ERRORI=$((ERRORI + 1))
  fi; }
passaggio "il server le ritrova dopo il riavvio"
# sessioni in una base di dati (session-store = db:NOME): due programmi sulla stessa base vedono la stessa
# sessione, e dopo il riavvio c'è ancora
PORTA_DUE="${PORTA_DUE:-8194}"
prova_deposito() { # prova_deposito DOVE VALORE: il valore di session-store
printf '[psp]\nRoot = %s\nquiet = si\npublic-url = https://conf.example\nsession-store = %s\n\n[db]\nprova = %s\n' \
  "$LAVORO/conf/www" "$2" "$LAVORO/conf/deposito.sqlite" > "$LAVORO/conf/deposito.ini"
avvia_deposito() { "$PSPD" --config="$LAVORO/conf/deposito.ini" --port="$1" > "$LAVORO/conf/uscita-$1.txt" 2>&1 &
  for tentativo in $(seq 40); do curl -s -o /dev/null "http://127.0.0.1:$1/t.psp" && break; sleep 0.2; done; }
rm -f "$LAVORO/conf/deposito.sqlite" "$LAVORO/conf/barattolo"
avvia_deposito "$PORTA"; UNO=$!
avvia_deposito "$PORTA_DUE"; DUE=$!
gettone="$(curl -s -c "$LAVORO/conf/barattolo" "http://127.0.0.1:$PORTA/s.psp?metti=Zo%C3%AB%20%3D%201" > /dev/null; curl -s -b "$LAVORO/conf/barattolo" -c "$LAVORO/conf/barattolo" "http://127.0.0.1:$PORTA/t.psp" | tr -d '\n')"
prima="$(curl -s -b "$LAVORO/conf/barattolo" "http://127.0.0.1:$PORTA/s.psp?t=$gettone")"
altro="$(curl -s -b "$LAVORO/conf/barattolo" "http://127.0.0.1:$PORTA_DUE/s.psp?t=$gettone")"
kill -TERM $UNO $DUE 2>/dev/null; wait $UNO $DUE 2>/dev/null
avvia_deposito "$PORTA"; UNO=$!
dopo="$(curl -s -b "$LAVORO/conf/barattolo" "http://127.0.0.1:$PORTA/s.psp?t=$gettone")"
kill -TERM $UNO 2>/dev/null; wait $UNO 2>/dev/null
if [ "$prima" = "$altro" ] && [ "$prima" = "$dopo" ] && echo "$dopo" | grep -q 'nome=Zoë = 1 conta=8 prezzo=25 si=vero vuoto=\[\] durata=30 pubblico=https://conf.example token=vale'; then
  echo "ok   sessioni in $1: due programmi vedono la stessa, e dopo il riavvio c'è ancora"
else
  echo "FAIL sessioni in $1"; echo "  prima: $prima"; echo "  altro: $altro"; echo "  dopo:  $dopo"; cat "$LAVORO/conf/uscita-$PORTA.txt"; ERRORI=$((ERRORI + 1))
fi
}
prova_deposito "una base di dati" "db:prova"
# (la parola d'ordine di Redis sta nell'indirizzo di prova)
if [ -n "${PSP_TEST_REDIS:-}" ]; then prova_deposito "Redis" "$PSP_TEST_REDIS"; fi
rifiuto_deposito="$(timeout 5 "$PSPD" --root="$LAVORO/conf/www" --session-store=db:prova --sessions="$LAVORO/conf/x.dat" 2>&1 | head -1; timeout 5 "$PSPD" --root="$LAVORO/conf/www" --session-store=memcached 2>&1 | head -1; timeout 5 "$PSPD" --root="$LAVORO/conf/www" --port="$PORTA" --quiet --session-store=db:manca 2>&1 | head -1; timeout 5 "$PSPD" --root="$LAVORO/conf/www" --session-store=rediss://host 2>&1 | head -1; timeout 5 "$PSPD" --root="$LAVORO/conf/www" --port="$PORTA" --quiet --session-store=redis://127.0.0.1:1 2>&1 | head -1)"
if [ "$rifiuto_deposito" = "pspd: --session-store e --sessions non stanno insieme (le sessioni sono già nel deposito)
pspd: --session-store=db:NOME (una base di --db) oppure redis://[:PAROLA@]HOST[:PORTA][/NUMERO]
pspd: --session-store: sessioni: la base «manca» non è fra quelle di --db
pspd: --session-store: Redis con TLS (rediss://) non c'è: la connessione va tenuta su una rete fidata
pspd: --session-store: Redis: connessione non riuscita a 127.0.0.1:1" ]; then
  echo "ok   --session-store sbagliata: i cinque rifiuti"
else
  echo "FAIL --session-store sbagliata"; echo "$rifiuto_deposito"; ERRORI=$((ERRORI + 1))
fi
# opzioni e file sbagliati: il messaggio (prima riga, tolto il nome del programma) e l'esito
printf '[psp]\ndev = forse\n' > "$LAVORO/conf/rotto.ini"
printf '[psp]\nconfig = altro.ini\n' > "$LAVORO/conf/annidato.ini"
rifiuto() { timeout 5 "$PSPD" "$@" > "$LAVORO/conf/rifiuto.txt" 2>&1; echo "esito $?: $(head -1 "$LAVORO/conf/rifiuto.txt" | sed 's/^pspd: //')"; }
for caso in "--root=$LAVORO/conf/www --boh=1" "--root=$LAVORO/conf/www --dev=1" "--root=$LAVORO/conf/www --port" "--config=$LAVORO/conf/rotto.ini" \
    "--config=$LAVORO/conf/annidato.ini" "--config=$LAVORO/conf/manca.ini" "--root=$LAVORO/conf/www --port=99999"; do
  rifiuto $caso; done > "$LAVORO/conf/rifiuti-tutti.txt"
# (il messaggio dell'ultimo caso, la porta fuori misura, non è fra quelli registrati: conta l'esito)
head -6 "$LAVORO/conf/rifiuti-tutti.txt" > "$LAVORO/conf/rifiuti.txt"
if [ "$(grep -c '^esito 2: ' "$LAVORO/conf/rifiuti.txt")" = 6 ] && attesa conf/rifiuti.txt "$LAVORO/conf/rifiuti.txt" \
    && [ "$(tail -1 "$LAVORO/conf/rifiuti-tutti.txt" | cut -c1-8)" = "esito 2:" ]; then
  echo "ok   opzioni e file di configurazione sbagliati: i messaggi e l'esito di sempre (7 casi)"
else
  echo "FAIL opzioni sbagliate"; diverso conf/rifiuti.txt 10; tail -1 "$LAVORO/conf/rifiuti-tutti.txt"; ERRORI=$((ERRORI + 1))
fi

# ---- posta verso un relay SMTP: la lettera e gli esiti (relay che rifiuta, che tace, che non c'è) ----
PORTA_RELAY="${PORTA_RELAY:-8195}"
mkdir -p "$LAVORO/relay/www"
cat > "$LAVORO/relay/www/posta.psp" <<'PAGINA'
<% if Server.SendMail(Request.QueryString('a'), 'Città: prova n. 1 — è arrivata?', 'Buongiorno,' + #13#10 + '.questa riga comincia con un punto' + #13#10 + '.' + #13#10 + 'Totale: 166,70 €') then Write('inviata') else Write('non inviata'); %>
PAGINA
# una lettera con copie e un allegato preso dalla cartella dei caricati: la busta porta anche la copia nascosta
mkdir -p "$LAVORO/relay/caricati"
printf '%%PDF-1.4 finto\n\000\001\002' > "$LAVORO/relay/caricati/listino.pdf"
cat > "$LAVORO/relay/www/ricca.psp" <<'PAGINA'
<% Server.MailCc('copia@example.com'); Server.MailBcc('archivio@example.com'); Server.MailReplyTo('assistenza@example.com');
   Server.MailHtml('<p>Ecco il <b>listino</b>.</p>'); Server.MailAttachUpload('listino.pdf');
   if Server.SendMail('ada@example.com', 'Il listino', 'Ecco il listino.') then Write('inviata') else Write('non inviata'); %>
PAGINA
python3 "$HERE/tools/relay_finto.py" "$PORTA_RELAY" "$LAVORO/relay/lettere" & RELAY=$!
for tentativo in $(seq 40); do (exec 3<>"/dev/tcp/127.0.0.1/$PORTA_RELAY") 2>/dev/null && break; sleep 0.1; done
"$PSPD" --root="$LAVORO/relay/www" --port="$PORTA" --quiet --mail="smtp://127.0.0.1:$PORTA_RELAY" --mail-from=sito@example.com --uploads="$LAVORO/relay/caricati" > "$LAVORO/relay/uscita.txt" 2>&1 & SERVER=$!
for tentativo in $(seq 40); do curl -s -o /dev/null "http://127.0.0.1:$PORTA/manca" && break; sleep 0.2; done
for destinatario in ada@example.com rifiutato@example.com pieno@example.com muto@example.com; do
  inizio=$(date +%s); risposta="$(curl -s "http://127.0.0.1:$PORTA/posta.psp?a=$destinatario")"; fine=$(date +%s)
  echo "$destinatario: $risposta$([ $((fine - inizio)) -gt 9 ] && echo ' TROPPO LENTA')"
done > "$LAVORO/relay/esiti.txt"
RICCA="$(curl -s "http://127.0.0.1:$PORTA/ricca.psp")"
ferma
# ciò che il server dice a chi guarda il registro, senza il nome del programma
grep -o 'posta, .*' "$LAVORO/relay/uscita.txt" >> "$LAVORO/relay/esiti.txt"
# e a relay spento
"$PSPD" --root="$LAVORO/relay/www" --port="$PORTA" --quiet --mail="smtp://127.0.0.1:1" --mail-from=sito@example.com > /dev/null 2>&1 & SERVER=$!
for tentativo in $(seq 40); do curl -s -o /dev/null "http://127.0.0.1:$PORTA/manca" && break; sleep 0.2; done
echo "relay spento: $(curl -s "http://127.0.0.1:$PORTA/posta.psp?a=ada@example.com")" >> "$LAVORO/relay/esiti.txt"
ferma
kill $RELAY 2>/dev/null; wait $RELAY 2>/dev/null
LETTERA="$LAVORO/relay/lettere/001.eml"
[ -f "$LETTERA" ] && sed -E 's/^(Date|Message-ID): .*/\1: …/' "$LETTERA" | sed "s/:$PORTA_RELAY/:RELAY/g" > "$LETTERA.senza-data"
if [ "$(ls "$LAVORO"/relay/lettere/*.eml 2>/dev/null | wc -l)" = 2 ] && attesa relay/lettera.txt "$LETTERA.senza-data" \
    && grep -q '^X-Envelope-From: sito@example.com' "$LETTERA" && grep -q '^X-Envelope-To: ada@example.com' "$LETTERA" \
    && [ "$(python3 -c 'import email,sys; print(email.message_from_binary_file(open(sys.argv[1],"rb")).get_payload(decode=True).decode().splitlines()[1])' "$LETTERA")" = ".questa riga comincia con un punto" ]; then
  echo "ok   posta via relay: la lettera di sempre (busta, intestazioni, corpo)"
else
  echo "FAIL posta via relay: lettera diversa o mancante"; diverso relay/lettera.txt 6; ERRORI=$((ERRORI + 1))
fi
{ echo "pagina: $RICCA"; python3 "$HERE/tools/leggi_lettera.py" "$LAVORO/relay/lettere/002.eml" 2>&1; } > "$LAVORO/relay/ricca.txt"
if attesa relay/ricca.txt "$LAVORO/relay/ricca.txt" && grep -q '^X-Envelope-To: ada@example.com,copia@example.com,archivio@example.com$' "$LAVORO/relay/ricca.txt" \
    && ! grep -q -i '^Bcc:' "$LAVORO/relay/lettere/002.eml" && grep -q 'application/pdf «listino.pdf» 18 byte' "$LAVORO/relay/ricca.txt"; then
  echo "ok   posta via relay: copie nella busta (la nascosta solo lì), a chi rispondere, HTML e un allegato dai file caricati"
else
  echo "FAIL posta via relay: la lettera con copie e allegato è diversa"; diverso relay/ricca.txt 12; cat "$LAVORO/relay/ricca.txt" | cut -c1-200; ERRORI=$((ERRORI + 1))
fi
sed "s/:$PORTA_RELAY/:RELAY/g" "$LAVORO/relay/esiti.txt" > "$LAVORO/relay/esiti-puliti.txt"
if attesa relay/esiti.txt "$LAVORO/relay/esiti-puliti.txt" && [ "$(grep -c ': non inviata$' "$LAVORO/relay/esiti.txt")" = 4 ] \
    && [ "$(grep -c '^posta, ' "$LAVORO/relay/esiti.txt")" = 3 ] && grep -q '^ada@example.com: inviata$' "$LAVORO/relay/esiti.txt"; then
  echo "ok   posta via relay: rifiuto, casella piena, relay che tace (entro il tempo massimo) e relay spento, esiti e registro di sempre"
else
  echo "FAIL posta via relay: esiti diversi"; diverso relay/esiti.txt 8; cut -c1-160 "$LAVORO/relay/esiti.txt"; ERRORI=$((ERRORI + 1))
fi
# ---- posta con TLS: dall'inizio (smtps) e dopo STARTTLS, col certificato di prova della libreria mailkit ----
CERTIFICATI_POSTA="${MAILKIT_SRC:-${PSP_TOOLS:-$HOME/.cache/psp}/mailkit}/src/test/tls"
# posta_tls NOME "OPZIONI DEL RELAY" SCHEMA [opzioni di pspd…]: una pagina spedisce una lettera; in
# $LAVORO/relay/$ESITI_POSTA vanno l'esito, quante lettere ha il relay, sotto quale TLS e con quale utente, e
# ciò che dice il registro. UTENTE_POSTA va davanti all'host (utente@), AMBIENTE_POSTA nell'ambiente del server.
ESITI_POSTA=tls.txt; UTENTE_POSTA=""; AMBIENTE_POSTA=""
posta_tls() {
  local nome="$1" relay="$2" schema="$3"
  shift 3
  rm -rf "$LAVORO/relay/tls-lettere"
  python3 "$HERE/tools/relay_finto.py" "$PORTA_RELAY" "$LAVORO/relay/tls-lettere" $relay & RELAY=$!
  for tentativo in $(seq 40); do (exec 3<>"/dev/tcp/127.0.0.1/$PORTA_RELAY") 2>/dev/null && break; sleep 0.1; done
  env $AMBIENTE_POSTA "$PSPD" --root="$LAVORO/relay/www" --port="$PORTA" --quiet --mail="$schema://${UTENTE_POSTA}localhost:$PORTA_RELAY" --mail-from=sito@example.com "$@" > "$LAVORO/relay/tls-uscita.txt" 2>&1 & SERVER=$!
  for tentativo in $(seq 40); do curl -s -o /dev/null "http://127.0.0.1:$PORTA/manca" && break; sleep 0.2; done
  {
    echo "$nome: $(curl -s "http://127.0.0.1:$PORTA/posta.psp?a=ada@example.com"), lettere $(ls "$LAVORO/relay/tls-lettere" | wc -l) $(grep -h '^X-Envelope-\(Tls\|User\)' "$LAVORO"/relay/tls-lettere/*.eml 2>/dev/null | tr -d '\r' | tr '\n' ' ')" | sed 's/ *$//'
    # il motivo di un TLS non riuscito lo scrive la libreria del TLS, e cambia da una macchina all'altra
    grep -o 'posta, .*' "$LAVORO/relay/tls-uscita.txt" | sed 's/TLS non riuscito: .*/TLS non riuscito: …/'
    grep -o 'attenzione: .*posta.*' "$LAVORO/relay/tls-uscita.txt"
    # la parola d'ordine di prova non deve comparire in nulla di ciò che il server scrive
    grep -q 'segret' "$LAVORO/relay/tls-uscita.txt" && echo "LA PAROLA D'ORDINE È NELL'USCITA DEL SERVER"
  } >> "$LAVORO/relay/$ESITI_POSTA"
  ferma
  kill $RELAY 2>/dev/null; wait $RELAY 2>/dev/null
}
: > "$LAVORO/relay/tls.txt"
if [ -f "$CERTIFICATI_POSTA/server.pem" ]; then
  COPPIA="$CERTIFICATI_POSTA/server.pem,$CERTIFICATI_POSTA/server.key"
  posta_tls "smtps" "--tls=$COPPIA" smtps --mail-ca="$CERTIFICATI_POSTA/ca.pem"
  posta_tls "smtps, relay fermo al TLS 1.2" "--tls=$COPPIA --tls12" smtps --mail-ca="$CERTIFICATI_POSTA/ca.pem"
  posta_tls "starttls" "--starttls=$COPPIA" smtp+starttls --mail-ca="$CERTIFICATI_POSTA/ca.pem"
  posta_tls "smtps, certificato di cui nessuno risponde" "--tls=$COPPIA" smtps
  posta_tls "smtps, certificato firmato da un altro" "--tls=$COPPIA" smtps --mail-ca="$CERTIFICATI_POSTA/other-ca.pem"
  posta_tls "starttls, relay che non lo offre" "" smtp+starttls --mail-ca="$CERTIFICATI_POSTA/ca.pem"
  posta_tls "in chiaro verso un relay col TLS dall'inizio" "--tls=$COPPIA" smtp
  sed "s/:$PORTA_RELAY/:RELAY/g" "$LAVORO/relay/tls.txt" > "$LAVORO/relay/tls-pulito.txt"
  if attesa relay/tls.txt "$LAVORO/relay/tls-pulito.txt" && [ "$(grep -c ': inviata, lettere 1 X-Envelope-Tls: TLSv1' "$LAVORO/relay/tls.txt")" = 3 ] \
      && [ "$(grep -c ': non inviata, lettere 0$' "$LAVORO/relay/tls.txt")" = 4 ]; then
    echo "ok   posta con TLS: smtps e STARTTLS consegnano sotto TLS; certificato non fidato, STARTTLS non offerto e relay sbagliato no"
  else
    echo "FAIL posta con TLS: esiti diversi"; diverso relay/tls.txt 12; cut -c1-200 "$LAVORO/relay/tls.txt"; ERRORI=$((ERRORI + 1))
  fi
  # ---- posta con utente e parola d'ordine: da un file, dall'ambiente, nell'indirizzo ----
  ESITI_POSTA=auth.txt
  : > "$LAVORO/relay/auth.txt"
  CONTO="--auth=sito@example.com:segreta:1"
  printf 'segreta:1\n' > "$LAVORO/relay/parola.txt"; chmod 600 "$LAVORO/relay/parola.txt"
  printf 'segretasbagliata\n' > "$LAVORO/relay/sbagliata.txt"; chmod 644 "$LAVORO/relay/sbagliata.txt"
  UTENTE_POSTA="sito%40example.com@"
  posta_tls "smtps, parola da un file" "--tls=$COPPIA $CONTO" smtps --mail-ca="$CERTIFICATI_POSTA/ca.pem" --mail-password-file="$LAVORO/relay/parola.txt"
  AMBIENTE_POSTA="PSP_MAIL_PASSWORD=segreta:1"
  posta_tls "starttls, parola dall'ambiente" "--starttls=$COPPIA $CONTO" smtp+starttls --mail-ca="$CERTIFICATI_POSTA/ca.pem"
  AMBIENTE_POSTA=""
  posta_tls "parola sbagliata, in un file che altri leggono" "--tls=$COPPIA $CONTO" smtps --mail-ca="$CERTIFICATI_POSTA/ca.pem" --mail-password-file="$LAVORO/relay/sbagliata.txt"
  posta_tls "relay che non offre l'ingresso" "--tls=$COPPIA" smtps --mail-ca="$CERTIFICATI_POSTA/ca.pem" --mail-password-file="$LAVORO/relay/parola.txt"
  UTENTE_POSTA="sito%40example.com:segreta%3A1@"
  posta_tls "smtps, parola nell'indirizzo" "--tls=$COPPIA $CONTO" smtps --mail-ca="$CERTIFICATI_POSTA/ca.pem"
  UTENTE_POSTA=""
  posta_tls "relay che vuole l'ingresso, server senza utente" "--tls=$COPPIA $CONTO" smtps --mail-ca="$CERTIFICATI_POSTA/ca.pem"
  ESITI_POSTA=tls.txt
  sed -e "s/:$PORTA_RELAY/:RELAY/g" -e "s#$LAVORO#LAVORO#g" "$LAVORO/relay/auth.txt" > "$LAVORO/relay/auth-pulito.txt"
  if attesa relay/auth.txt "$LAVORO/relay/auth-pulito.txt" && [ "$(grep -c ': inviata, lettere 1 X-Envelope-Tls: TLSv1.3 X-Envelope-User: sito@example.com' "$LAVORO/relay/auth.txt")" = 3 ] \
      && [ "$(grep -c ': non inviata, lettere 0$' "$LAVORO/relay/auth.txt")" = 3 ] && ! grep -q "NELL'USCITA" "$LAVORO/relay/auth.txt"; then
    echo "ok   posta con utente e parola d'ordine: da file, ambiente e indirizzo entra; parola sbagliata, ingresso non offerto o mancante no"
  else
    echo "FAIL posta con utente e parola d'ordine: esiti diversi"; diverso relay/auth.txt 12; cut -c1-200 "$LAVORO/relay/auth.txt"; ERRORI=$((ERRORI + 1))
  fi
else
  echo "FAIL posta con TLS: mancano i certificati di prova in $CERTIFICATI_POSTA"; ERRORI=$((ERRORI + 1))
fi
non_parte "utente del relay senza parola d'ordine" "$LAVORO/relay/www" --mail=smtps://utente@host --mail-from=sito@example.com
non_parte "parola d'ordine del relay senza utente" "$LAVORO/relay/www" --mail=smtps://host --mail-password-file="$LAVORO/relay/parola.txt" --mail-from=sito@example.com
non_parte "parola d'ordine del relay in un file che non c'è" "$LAVORO/relay/www" --mail=smtps://utente@host --mail-password-file="$LAVORO/manca.txt" --mail-from=sito@example.com
non_parte "--mail-ca con un relay in chiaro" "$LAVORO/relay/www" --mail=smtp://host --mail-ca="$CERTIFICATI_POSTA/ca.pem" --mail-from=sito@example.com
non_parte "--mail-ca con un file che non c'è" "$LAVORO/relay/www" --mail=smtps://host --mail-ca="$LAVORO/manca.pem" --mail-from=sito@example.com
non_parte "relay in chiaro con utente e parola d'ordine" "$LAVORO/relay/www" --mail=smtp://utente:parola@host --mail-from=sito@example.com
non_parte "relay con una porta che non è una porta" "$LAVORO/relay/www" --mail=smtp://host:70000 --mail-from=sito@example.com

# ---- PostgreSQL, MySQL e MariaDB: le pagine di tests/pagine-pg e tests/pagine-mysql, per ogni server di prova
# indicato da PSP_TEST_PG, PSP_TEST_MYSQL (MariaDB) e PSP_TEST_MYSQL8 (indirizzi come per --db; la base viene
# sporcata con le tabelle psp_confronto_… e psp_casi_…). Ogni server ha le sue attese. ----
for variabile in PSP_TEST_PG PSP_TEST_MYSQL PSP_TEST_MYSQL8; do
  indirizzo="${!variabile:-}"
  case $variabile in
    PSP_TEST_PG) GRUPPO=pg; nome=pg; radice="$HERE/tests/pagine-pg";;
    PSP_TEST_MYSQL) GRUPPO=mariadb; nome=my; radice="$HERE/tests/pagine-mysql";;
    *) GRUPPO=mysql8; nome=my; radice="$HERE/tests/pagine-mysql";;
  esac
  if [ -z "$indirizzo" ]; then
    echo "---- $GRUPPO: saltato ($variabile non impostata)"
    continue
  fi
  "$PSPD" --root="$radice" --port="$PORTA" --dev --quiet --db="$nome=$indirizzo" > "$LAVORO/server.log" 2>&1 & SERVER=$!
  for tentativo in $(seq 40); do curl -s -o /dev/null "http://127.0.0.1:$PORTA/manca" && break; sleep 0.2; done
  # due volte: la seconda sulle connessioni tenute da parte
  for giro in 1 2; do
    confronta 'tipi.psp?lato=b'
    confronta 'casi.psp?lato=b'
    confronta 'dopo.psp?lato=b'
  done
  confronta 'errore-sql.psp?lato=b'
  confronta 'errore-lenta.psp?lato=b'
  confronta 'dopo.psp?lato=b'
  ferma
done
non_parte "indirizzo di PostgreSQL senza utente" "$HERE/tests/pagine-pg" --db=pg=postgres://host/base
non_parte "indirizzo di PostgreSQL con un'opzione sconosciuta" "$HERE/tests/pagine-pg" --db="pg=postgres://ada@host/base?boh=1"

# ---- le regole della bottega (prezzi, carrello nella sessione, numeri, pagine): l'uscita del programma
# «regole» del sito, con ingressi fissati ----
# (il programma delle regole è il «test» del modulo bottega: PasBuild lo chiama TestRunner)
REGOLE="${REGOLE:-$HERE/examples/bottega/target/TestRunner}"
if [ -x "$REGOLE" ] && "$REGOLE" > "$LAVORO/regole.txt" && [ "$(grep -c . "$LAVORO/regole.txt")" -ge 80 ] && attesa regole.txt "$LAVORO/regole.txt"; then
  echo "ok   regole della bottega: le $(grep -c . "$LAVORO/regole.txt") righe di sempre"
else
  echo "FAIL regole della bottega diverse (o manca il programma $REGOLE)"; diverso regole.txt 10; ERRORI=$((ERRORI + 1))
fi

if [ -n "${REGISTRA:-}" ]; then echo "REGISTRATE in $ATTESE"; fi
if [ $ERRORI = 0 ]; then echo "TUTTO OK"; else echo "$ERRORI DIFFERENZE"; fi
exit $ERRORI
