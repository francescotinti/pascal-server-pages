#!/bin/bash
# Prova l'emporio dall'inizio alla fine di un acquisto, su una base nuova. Esce con 0 se tutto torna.
# Uso: prova.sh            PSPD=/percorso/pspd per provare un altro programma, PORTA=N per un'altra porta.
HERE="$(cd "$(dirname "$0")" && pwd)"
PSPD="${PSPD:-$HOME/.cache/psp/build/main/pspd}"
PORTA="${PORTA:-8899}"
DIR="$HOME/.cache/psp/emporio/prova-$$"
U="http://127.0.0.1:$PORTA"
mkdir -p "$DIR"
mkdir -p "$DIR/posta"
"$PSPD" --root="$HERE/www" --port="$PORTA" --db=emporio="$DIR/base.sqlite" --mail="dir:$DIR/posta" --mail-from=ordini@emporio.example --quiet --dev &
SERVER=$!
trap 'kill -TERM $SERVER 2>/dev/null; wait $SERVER 2>/dev/null; rm -rf "$DIR"' EXIT
for i in 1 2 3 4 5 6 7 8 9 10; do curl -s -o /dev/null "$U/stile.css" && break; sleep 0.5; done

ERRORI=0
J="$DIR/biscotti"; J2="$DIR/biscotti2"
ok() { if eval "$2"; then echo "ok   $1"; else echo "FAIL $1"; ERRORI=$((ERRORI + 1)); fi; }
pagina() { curl -s -b "$J" -c "$J" "$U/$1"; }
stato() { curl -s -o /dev/null -w '%{http_code}' -b "$J" -c "$J" "$U/$1"; }
conta() { grep -o "$1" | wc -l; }
# invia un modulo: invia PAGINA campo=valore ...   (il token si aggiunge da sé)
invia() { local p="$1"; shift; local a=(); for c in "$@"; do a+=(--data-urlencode "$c"); done
  curl -s -o "$DIR/risposta" -w '%{http_code} %{redirect_url}' -b "$J" -c "$J" --data-urlencode "token=$TOKEN" "${a[@]}" "$U/$p"; }

# --- catalogo
H="$(pagina index.psp)"
ok "home: 5 arrivi e 5 offerte" '[ "$(echo "$H" | conta "class=\"scheda\"")" = 10 ]'
ok "home: classifica di 5 prodotti per ognuna delle 4 categorie" '[ "$(echo "$H" | conta " venduti</small>")" = 20 ]'
ok "home: le offerte hanno il prezzo barrato" 'echo "$H" | grep -q "<s>34,00 €</s> <b class=\"offerta\">28,90 €</b>"'
C="$(pagina "categoria.psp?c=cucina")"
ok "categoria: 9 prodotti nella prima pagina" '[ "$(echo "$C" | conta "class=\"scheda\"")" = 9 ]'
ok "categoria: pagina 1 di 2, indietro spento, avanti acceso" 'echo "$C" | grep -q "Pagina 1 di 2" && echo "$C" | grep -q "spento\">← Indietro" && echo "$C" | grep -q "rel=\"next\""'
C="$(pagina "categoria.psp?c=cucina&p=2")"
ok "categoria: i 3 rimanenti nella seconda" '[ "$(echo "$C" | conta "class=\"scheda\"")" = 3 ] && echo "$C" | grep -q "rel=\"prev\""'
ok "categoria: una pagina oltre l'ultima porta all'ultima" 'pagina "categoria.psp?c=cucina&p=99" | grep -q "Pagina 2 di 2"'
ok "categoria: ordinamento per prezzo, il meno caro per primo" 'pagina "categoria.psp?c=cucina&o=prezzo" | grep -o "class=\"nome\">[^<]*" | head -1 | grep -q "Strofinacci"'
ok "categoria: un ordinamento inventato non rompe nulla" '[ "$(stato "categoria.psp?c=cucina&o=x;drop")" = 200 ]'
ok "categoria inesistente: 404" '[ "$(stato "categoria.psp?c=nessuna")" = 404 ]'
P="$(curl -s -L -b "$J" -c "$J" "$U/prodotto.psp?id=2")"
rinvio() { curl -s -o /dev/null -w "%{http_code} %{redirect_url}" "$U/$1"; }
UFF="$(rinvio prodotto/2 | grep -o "[a-z]*/[a-z0-9-]*$")"
ok "indirizzo dal nome: /prodotto/2 e prodotto.psp?id=2 rimandano per sempre a categoria/nome ($UFF)" 'rinvio prodotto/2 | grep -q "^301 .*/cucina/[a-z0-9-]*$" && [ "$(rinvio "prodotto.psp?id=2")" = "$(rinvio prodotto/2)" ]'
ok "indirizzo dal nome: anche /prodotto/nome rimanda, e la foto scelta si conserva" '[ "$(rinvio "prodotto/${UFF#*/}?foto=3")" = "301 $U/$UFF?foto=3" ]'
ok "indirizzo dal nome: la pagina ufficiale risponde e si dichiara tale" '[ "$(stato "$UFF")" = 200 ] && pagina "$UFF" | grep -q "<link rel=\"canonical\" href=\"/$UFF\">"'
ok "indirizzo dal nome: categoria sbagliata o nome inventato danno 404" '[ "$(stato "giardino/${UFF#*/}")" = 404 ] && [ "$(stato cucina/non-esiste)" = 404 ] && [ "$(stato prodotto/non-esiste)" = 404 ]'
ok "prodotto: foto principale e 4 miniature" '[ "$(echo "$P" | conta "data-foto=")" = 4 ] && echo "$P" | grep -q "id=\"grande\""'
ok "prodotto: 5 caratteristiche" '[ "$(echo "$P" | sed -n "/class=\"caratteristiche\"/,/<\/table>/p" | conta "<tr>")" = 5 ]'
ok "prodotto: pulsanti carrello e desideri" 'echo "$P" | grep -q "Aggiungi al carrello" && echo "$P" | grep -q "Aggiungi alla lista dei desideri"'
ok "prodotto inesistente: 404" '[ "$(stato "prodotto.psp?id=9999")" = 404 ]'
ok "indirizzi puliti: /categoria/cucina è la stessa pagina" 'pagina "categoria/cucina?p=2" | grep -q "Pagina 2 di 2" && [ "$(stato prodotto/9999)" = 404 ] && [ "$(stato categoria/nessuna)" = 404 ]'
ok "indirizzi puliti: i collegamenti li usano" 'echo "$H" | grep -q "class=\"scheda\" href=\"[a-z]*/[a-z0-9-]*\"" && echo "$H" | grep -q "href=\"categoria/cucina\"" && echo "$H" | grep -q "<base href=\"/\">"'
ok "il codice comune non è una pagina" '[ "$(stato before.psp)" = 404 ]'
sqlite3 "$DIR/base.sqlite" "insert into prodotti (categoria_id, nome, descrizione, prezzo, peso_g, giacenza, arrivato, colore) values (1, 'Senza indirizzo', 'x', 100, 10, 1, '2000-01-01', '#888888')" 2>/dev/null && NUOVO="$(sqlite3 "$DIR/base.sqlite" "select max(id) from prodotti")"
[ -n "$NUOVO" ] && ok "un prodotto inserito senza indirizzo resta raggiungibile col numero" '[ "$(stato "prodotto/$NUOVO")" = 200 ] && pagina "prodotto/$NUOVO" | grep -q "href=\"/prodotto/$NUOVO\"" && sqlite3 "$DIR/base.sqlite" "delete from prodotti where id = $NUOVO"'
ok "foto: è un SVG" 'curl -s -D - "$U/foto.psp?p=2&n=3" | grep -qi "content-type: image/svg+xml" && curl -s "$U/foto.psp?p=2&n=3" | grep -q "<polygon"'
ok "i file inclusi non sono serviti" '[ "$(stato parti/negozio.inc)" = 404 ]'

# --- desideri e carrello
TOKEN="$(echo "$P" | grep -o 'name="token" value="[a-f0-9]*' | head -1 | grep -o '[a-f0-9]*$')"
ok "senza token il modulo è rifiutato" '[ "$(curl -s -o /dev/null -w "%{http_code}" -b "$J" -d "azione=aggiungi&id=1&quanti=1" "$U/carrello.psp")" = 403 ]'
invia desideri.psp azione=aggiungi id=5 > /dev/null
ok "desideri: il prodotto è in lista e contato nella testata" 'pagina desideri.psp | grep -q "Mortaio in marmo" && pagina index.psp | grep -q "Desideri (1)"'
invia desideri.psp azione=togli id=5 > /dev/null
ok "desideri: tolto" 'pagina desideri.psp | grep -q "La lista è vuota"'
invia carrello.psp azione=aggiungi id=1 quanti=1 > /dev/null
invia carrello.psp azione=aggiungi id=1 quanti=1 > /dev/null
invia carrello.psp azione=aggiungi id=2 quanti=3 > /dev/null
invia carrello.psp azione=cambia id=2 quanti=1 > /dev/null
invia carrello.psp azione=aggiungi id=9999 quanti=1 > /dev/null
K="$(pagina carrello.psp)"
ok "carrello: 3 pezzi nella testata" 'echo "$K" | grep -q "Carrello (3)"'
ok "carrello: totale 146,90 con imponibile 120,41 e IVA 26,49" 'echo "$K" | grep -q ">146,90 €<" && echo "$K" | grep -q ">120,41 €<" && echo "$K" | grep -q ">26,49 €<"'
ok "carrello: indicazioni sulla spedizione" 'echo "$K" | grep -q "4,7 kg" && echo "$K" | grep -q "spedizione gratuita"'
invia carrello.psp azione=aggiungi id=5 quanti=50 > /dev/null
ok "carrello: mai più della giacenza (6)" 'pagina carrello.psp | grep -q "ne restano solo 6"'
invia carrello.psp azione=togli id=5 > /dev/null

# --- checkout
ok "checkout: dati sbagliati rifiutati, con i messaggi" 'invia checkout.psp nome= cognome=Rossi email=sbagliata indirizzo="Via Roma 1" cap=12 citta=Milano provincia=M paese=IT > /dev/null; grep -q "4 da correggere" "$DIR/risposta" && grep -q "cinque cifre" "$DIR/risposta"'
dati() { invia checkout.psp nome=Ada cognome="D'Amico <b>" email=ada@example.com telefono=021234 indirizzo="Via Roma 1" cap="$1" citta="$2" provincia="$3" paese="$4"; }
ok "spedizione: senza dati si torna al checkout" 'curl -s -o /dev/null -w "%{redirect_url}" -b "$J2" -c "$J2" "$U/spedizione.psp" | grep -q "carrello.psp"'
ok "checkout: dati giusti accettati" 'dati 20100 Milano MI IT | grep -q "^302 .*spedizione.psp"'
S="$(pagina spedizione.psp)"
ok "spedizione Milano: corriere gratis, espresso 15,90, ritiro in negozio" 'echo "$S" | grep -q "Corriere</b> — gratis" && echo "$S" | grep -q "Corriere espresso</b> — 15,90 €" && echo "$S" | grep -q "Ritiro in negozio"'
ok "spedizione: il testo dell'utente è codificato" 'echo "$S" | grep -q "D&#39;Amico &lt;b&gt;" || echo "$S" | grep -q "D&apos;Amico &lt;b&gt;"'
dati 90100 Palermo PA IT > /dev/null; S="$(pagina spedizione.psp)"
ok "spedizione Palermo: tariffe delle isole" 'echo "$S" | grep -q "Italia, isole" && echo "$S" | grep -q "Corriere espresso</b> — 21,90 €" && ! echo "$S" | grep -q "Ritiro in negozio"'
dati 75001 Parigi "" FR > /dev/null; S="$(pagina spedizione.psp)"
ok "spedizione Francia: corriere europeo 22,90" 'echo "$S" | grep -q "Unione Europea" && echo "$S" | grep -q "Corriere europeo</b> — 22,90 €"'
dati 10001 "New York" NY US > /dev/null; S="$(pagina spedizione.psp)"
ok "spedizione Stati Uniti: internazionale 49,90" 'echo "$S" | grep -q "resto del mondo" && echo "$S" | grep -q "49,90 €"'
dati 20100 Milano MI IT > /dev/null
ok "pagamento: senza spedizione scelta si torna indietro" 'curl -s -o /dev/null -w "%{redirect_url}" -b "$J" "$U/pagamento.psp" | grep -q "spedizione.psp"'
ok "spedizione: un metodo inventato è rifiutato" 'invia spedizione.psp sped=gratis-per-me | grep -q "^200"'
ok "spedizione: espresso scelto" 'invia spedizione.psp sped=espresso | grep -q "^302 .*pagamento.psp"'
G="$(pagina pagamento.psp)"
ok "pagamento: totale 162,80 e tre modi di pagare" 'echo "$G" | grep -q ">162,80 €<" && [ "$(echo "$G" | conta "name=\"modo\"")" = 3 ]'
ok "pagamento: un modo inventato è rifiutato" 'invia pagamento.psp modo=gratis | grep -q "^200"'
R="$(invia pagamento.psp modo=contrassegno)"
ok "pagamento: ordine creato" 'echo "$R" | grep -q "^302 .*grazie.psp?o=EM"'
CODICE="$(echo "$R" | grep -o 'EM[0-9]*-[0-9]*')"
T="$(pagina "grazie.psp?o=$CODICE")"
ok "grazie: ordine $CODICE con totale 166,70 (merce, espresso, contrassegno)" 'echo "$T" | grep -q "$CODICE" && echo "$T" | grep -q ">166,70 €<" && echo "$T" | grep -q "2 × Padella in ferro" && echo "$T" | grep -q "da pagare alla consegna"'
ok "conferma per posta: un messaggio per ada@example.com con il codice dell'ordine" '[ "$(ls "$DIR/posta" | wc -l)" = 1 ] && grep -q "^To: <ada@example.com>" "$DIR"/posta/*.eml && tr -d "\r" < "$DIR"/posta/*.eml | sed "1,/^$/d" | base64 -d | grep -q "ordine $CODICE" && tr -d "\r" < "$DIR"/posta/*.eml | sed "1,/^$/d" | base64 -d | grep -q "Totale: 166,70"'
ok "grazie: un altro visitatore non vede l'ordine" '[ "$(curl -s -o /dev/null -w "%{http_code}" "$U/grazie.psp?o=$CODICE")" = 404 ]'
ok "dopo l'ordine il carrello è vuoto" 'pagina carrello.psp | grep -q "Il carrello è vuoto"'
ok "la giacenza è scesa: della padella ne restano 12" 'invia carrello.psp azione=aggiungi id=1 quanti=50 > /dev/null; pagina carrello.psp | grep -q "ne restano solo 12"'
ok "la vendita entra in classifica" 'pagina index.psp | grep -q "Padella in ferro 28 cm<br><small>59,00 € · 10 venduti"'
ok "pagina inesistente: 404 con la testata del sito" '[ "$(stato nessuna.psp)" = 404 ] && pagina nessuna.psp | grep -q "Pagina non trovata"'

# --- per i motori: senza indirizzo pubblico niente sitemap; con, indirizzi assoluti
ok "sitemap: senza --public-url non c è" '[ "$(curl -s -o /dev/null -w "%{http_code}" "$U/sitemap.xml")" = 404 ] && ! curl -s "$U/robots.txt" | grep -q Sitemap && curl -s "$U/robots.txt" | grep -q "Disallow: /carrello.psp"'
kill -TERM $SERVER 2>/dev/null; wait $SERVER 2>/dev/null
"$PSPD" --root="$HERE/www" --port="$PORTA" --db=emporio="$DIR/base.sqlite" --public-url=https://emporio.example --quiet --dev &
SERVER=$!
for i in 1 2 3 4 5 6 7 8 9 10; do curl -s -o /dev/null "$U/stile.css" && break; sleep 0.5; done
S="$(curl -s "$U/sitemap.xml")"
ok "sitemap: home, 4 categorie e 43 prodotti, tutti assoluti" '[ "$(echo "$S" | grep -o "<loc>https://emporio.example/" | wc -l)" = 48 ] && [ "$(echo "$S" | head -c 5)" = "<?xml" ] && echo "$S" | grep -q "<loc>https://emporio.example/giardino/cesoie-da-potatura</loc>"'
ok "sitemap: è XML ben formato" 'echo "$S" | python3 -c "import sys, xml.dom.minidom; xml.dom.minidom.parseString(sys.stdin.read())" && curl -s -o /dev/null -D - "$U/sitemap.xml" | grep -qi "content-type: application/xml"'
ok "robots: dice dov è la sitemap" 'curl -s "$U/robots.txt" | grep -q "^Sitemap: https://emporio.example/sitemap.xml"'
ok "indirizzo ufficiale assoluto" 'curl -s "$U/giardino/cesoie-da-potatura" | grep -q "rel=\"canonical\" href=\"https://emporio.example/giardino/cesoie-da-potatura\"" && curl -s "$U/categoria/cucina" | grep -q "rel=\"canonical\" href=\"https://emporio.example/categoria/cucina\""'

if [ $ERRORI = 0 ]; then echo "TUTTO OK"; else echo "$ERRORI FALLITI"; fi
exit $((ERRORI != 0))
