#!/bin/bash
# Prova la bottega dall'inizio alla fine di un acquisto, su una base nuova. Esce con 0 se tutto torna.
# Uso: prova.sh        BOTTEGA=/percorso/bottega per provare un altro programma, PORTA=N per un'altra porta.
# PARTI sceglie i gruppi di verifiche oltre a negozio, accesso, ordini e limite ai tentativi, che si
# fanno sempre: prodotti (prodotti, foto e categorie dall'amministrazione), utenti (utenti, ruoli e
# registro: vuole anche prodotti), riavvii (ripristino dell'amministratore, sitemap, recupero della
# parola). Senza PARTI si fanno tutti; PARTI= nessuno (per un programma che ha solo la prima parte:
# serve mentre si porta un sito altrove; oggi nessuno la usa).
HERE="$(cd "$(dirname "$0")" && pwd)"
BOTTEGA="${BOTTEGA:-$HERE/target/bottega}"
PORTA="${PORTA:-8896}"
DIR="$HOME/.cache/psp/bottega/prova-$$"
U="http://127.0.0.1:$PORTA"
mkdir -p "$DIR/posta" "$DIR/caricati"
# i registri: sull'uscita solo avvisi ed errori (come con --quiet), e in un file ciò che scrivono gli oggetti
# del sito (LogInfo), con la richiesta a cui stavano rispondendo
cat > "$DIR/registri.properties" <<FINE
appender.console.type = Console
appender.console.target = SYSTEM_OUT
appender.console.layout.pattern = %m%n
appender.site.type = File
appender.site.fileName = $DIR/sito.log
appender.site.layout.pattern = %p %c [%X{request}] %m%n
# avvisi ed errori anche nella base, tabella app_logs (migrazioni/014_app_logs.sql), dietro una coda:
# li mostra /admin/errori
appender.rows.type = Database
appender.rows.connection = bottega
appender.rows.tableName = app_logs
appender.rows.columnMapping.1.name = logged_at
appender.rows.columnMapping.1.isEventTimestamp = true
appender.rows.columnMapping.2.name = level
appender.rows.columnMapping.2.pattern = %p
appender.rows.columnMapping.3.name = logger
appender.rows.columnMapping.3.pattern = %c
appender.rows.columnMapping.4.name = request
appender.rows.columnMapping.4.pattern = %X{request}
appender.rows.columnMapping.4.nullIfEmpty = true
appender.rows.columnMapping.5.name = message
appender.rows.columnMapping.5.pattern = %m
appender.rows.filter.threshold.level = warn
appender.queue.type = Async
appender.queue.appenderRef.a.ref = rows
rootLogger = warn, console, queue
logger.site.name = site
logger.site.level = info
logger.site.additivity = false
logger.site.appenderRef.a.ref = site
logger.site.appenderRef.b.ref = queue
FINE
# l'amministratore della prova: nome e parola valgono solo per questo server, su questa base
BOTTEGA_ADMIN=prova BOTTEGA_ADMIN_PASSWORD=parola-solo-per-la-prova "$BOTTEGA" --root="$HERE/www" --views="$HERE/views" --context="$HERE/context.xml" --port="$PORTA" --db=bottega="$DIR/base.sqlite" --mail="dir:$DIR/posta" --mail-from=ordini@example.com --uploads="$DIR/caricati" --log-config="$DIR/registri.properties" --dev &
SERVER=$!
FORNITORE=""   # il fornitore OpenID finto, quando c'è: va fermato anche lui
RELAY_POSTA=""; SERVER_POSTA=""   # il relay finto della posta e la bottega che spedisce attraverso di lui
trap 'kill -TERM $SERVER $FORNITORE $SERVER_POSTA $RELAY_POSTA 2>/dev/null; wait $SERVER 2>/dev/null; rm -rf "$DIR"' EXIT
for i in 1 2 3 4 5 6 7 8 9 10; do curl -s -o /dev/null "$U/stile.css" && break; sleep 0.5; done

ERRORI=0
PARTI="${PARTI-prodotti utenti riavvii}"
parte() { case " $PARTI " in *" $1 "*) return 0;; esac; return 1; }
J="$DIR/biscotti"; J2="$DIR/biscotti2"
ok() { if eval "$2"; then echo "ok   $1"; else echo "FAIL $1"; ERRORI=$((ERRORI + 1)); fi; }
pagina() { curl -s -b "$J" -c "$J" "$U/$1"; }
stato() { curl -s -o /dev/null -w '%{http_code}' -b "$J" -c "$J" "$U/$1"; }
conta() { grep -o "$1" | wc -l; }
# invia un modulo: invia INDIRIZZO campo=valore ...   (il token si aggiunge da sé)
invia() { local p="$1"; shift; local a=(); for c in "$@"; do a+=(--data-urlencode "$c"); done
  curl -s -o "$DIR/risposta" -w '%{http_code} %{redirect_url}' -b "$J" -c "$J" --data-urlencode "token=$TOKEN" "${a[@]}" "$U/$p"; }

# --- catalogo: controller che riempiono oggetti, viste che li mostrano
H="$(pagina "")"
ok "home: 5 arrivi e 5 offerte" '[ "$(echo "$H" | conta "class=\"scheda\"")" = 10 ]'
ok "home: classifica di 5 prodotti per ognuna delle 4 categorie" '[ "$(echo "$H" | conta " venduti</small>")" = 20 ]'
ok "home: le offerte hanno il prezzo barrato" 'echo "$H" | grep -q "<s>34,00 €</s> <b class=\"offerta\">28,90 €</b>"'
C="$(pagina categoria/cucina)"
ok "categoria: 9 prodotti in prima pagina" '[ "$(echo "$C" | conta "class=\"scheda\"")" = 9 ]'
ok "categoria: paginazione dal componente" 'echo "$C" | grep -q "Pagina 1 di 2"'
ok "categoria: seconda pagina con il resto" '[ "$(pagina "categoria/cucina?p=2" | conta "class=\"scheda\"")" -ge 1 ]'
ok "categoria: pagina oltre l ultima riportata all ultima" 'pagina "categoria/cucina?p=99" | grep -q "Pagina 2 di 2"'
ok "categoria: ordinamento sconosciuto vale novità" 'pagina "categoria/cucina?o=boh" | grep -q "<b>novità</b>"'
ok "categoria: ordinamento per prezzo conservato nelle pagine" 'pagina "categoria/cucina?o=prezzo" | grep -q "categoria/cucina?o=prezzo&amp;p=2"'
# --- azioni (AddAction): l'indirizzo di un prodotto ha solo azioni GET
ok "azioni: metodo che l indirizzo non ha, 405 con Allow" '[ "$(curl -s -o /dev/null -w "%{http_code}" -X POST "$U/prodotto/1")" = 405 ] && curl -s -o /dev/null -D - -X POST "$U/cucina/tagliere-in-ulivo" | tr -d "\r" | grep -q "^Allow: GET, HEAD\$"'
ok "azioni: argomenti dalla richiesta (foto=2 sceglie la seconda foto; uno che non è un numero è una pagina che non c è)" 'pagina "cucina/tagliere-in-ulivo?foto=2" | grep -q "Tagliere" && [ "$(stato "cucina/tagliere-in-ulivo?foto=due")" = 404 ] && pagina "cucina/tagliere-in-ulivo?foto=due" | grep -q "Pagina non trovata" && [ "$(curl -s -o /dev/null -w "%{http_code} %{redirect_url}" "$U/prodotto/tagliere-in-ulivo?foto=3")" = "301 $U/cucina/tagliere-in-ulivo?foto=3" ]'
# --- errori in un punto solo (SetErrorHandler): un indirizzo che nessuno prende, a qualunque profondità
ok "404 centrale: pagina del sito con la testata, anche tre livelli sotto e con POST" '[ "$(stato boh)" = 404 ] && [ "$(stato a/b/c)" = 404 ] && pagina a/b/c | grep -q "Pagina non trovata" && pagina a/b/c | grep -q "categoria/cucina" && [ "$(curl -s -o /dev/null -w "%{http_code}" -X POST "$U/a/b/c")" = 404 ] && [ "$(stato _viste/home.psp)" = 404 ]'
ok "405 centrale: la pagina del sito con la testata, stato e Allow restano" 'R="$(curl -s -D "$DIR/testate" -X POST "$U/prodotto/1")"; echo "$R" | grep -q "Richiesta non ammessa" && echo "$R" | grep -q "stile.css" && grep -q "^HTTP/1.1 405" "$DIR/testate" && grep -qi "^Allow: GET, HEAD" "$DIR/testate"'
# una vista rotta, su un server senza --dev (con --dev si vede il dettaglio): le viste copiate, il listino guastato
cp -r "$HERE/views" "$DIR/viste"; echo '<% Response.Write(NomeCheNonEsiste); %>' > "$DIR/viste/listino.psp"
"$BOTTEGA" --root="$HERE/www" --views="$DIR/viste" --context="$HERE/context.xml" --port="$((PORTA + 1))" --db=bottega="$DIR/base.sqlite" --mail="dir:$DIR/posta" --uploads="$DIR/caricati" --quiet > "$DIR/guasto.txt" 2>&1 &
GUASTO=$!
for i in 1 2 3 4 5 6 7 8 9 10; do curl -s -o /dev/null "http://127.0.0.1:$((PORTA + 1))/stile.css" && break; sleep 0.5; done
R="$(curl -s -w '%{http_code}' "http://127.0.0.1:$((PORTA + 1))/listino")"
ok "500 centrale: una vista rotta dà la pagina del sito, senza il dettaglio; il resto risponde" 'echo "$R" | grep -q "Qualcosa non ha funzionato" && echo "$R" | grep -q "stile.css" && echo "$R" | grep -q "500$" && ! echo "$R" | grep -qi "NomeCheNonEsiste" && grep -qi "nomechenonesiste" "$DIR/guasto.txt" && [ "$(curl -s -o /dev/null -w "%{http_code}" "http://127.0.0.1:$((PORTA + 1))/")" = 200 ]'
kill -TERM $GUASTO 2>/dev/null; wait $GUASTO 2>/dev/null
ok "categoria inesistente: 404 con la pagina del sito" '[ "$(stato categoria/boh)" = 404 ] && pagina categoria/boh | grep -q "Pagina non trovata"'
P="$(pagina cucina/tagliere-in-ulivo)"
ok "prodotto: indirizzo ufficiale" 'echo "$P" | grep -q "<h1>Tagliere in ulivo</h1>"'
ok "prodotto: indirizzo ufficiale dichiarato" 'echo "$P" | grep -q "rel=\"canonical\" href=\"/cucina/tagliere-in-ulivo\""'
ok "prodotto: 4 miniature e caratteristiche" '[ "$(echo "$P" | conta "data-foto=")" = 4 ] && echo "$P" | grep -q "<th>Materiale</th>"'
ok "prodotto: dal numero si va per sempre all indirizzo ufficiale" '[ "$(curl -s -o /dev/null -w "%{http_code} %{redirect_url}" "$U/prodotto/2")" = "301 $U/cucina/tagliere-in-ulivo" ]'
ok "prodotto: anche dal solo nome" '[ "$(curl -s -o /dev/null -w "%{http_code} %{redirect_url}" "$U/prodotto/tagliere-in-ulivo")" = "301 $U/cucina/tagliere-in-ulivo" ]'
ok "prodotto inesistente: 404" '[ "$(stato prodotto/9999)" = 404 ] && [ "$(stato cucina/non-esiste)" = 404 ] && [ "$(stato boh/non-esiste)" = 404 ]'
ok "prodotto sotto la categoria sbagliata: rimandato a quella giusta" '[ "$(curl -s -o /dev/null -w "%{http_code} %{redirect_url}" "$U/giardino/tagliere-in-ulivo")" = "301 $U/cucina/tagliere-in-ulivo" ]'
ok "foto: SVG dal controller" '[ "$(curl -s -o /dev/null -w "%{content_type}" "$U/foto/2/1")" = "image/svg+xml" ] && curl -s "$U/foto/2/3" | grep -q "<polygon"'
ok "foto inesistente: 404" '[ "$(stato foto/9999/1)" = 404 ]'

# --- ciò che non si deve poter chiedere
ok "le viste non si richiedono" '[ "$(stato home.psp)" = 404 ] && [ "$(stato views/home.psp)" = 404 ] && [ "$(stato ../src/views/home.psp)" = 404 ]'
ok "nemmeno il codice comune e quello d avvio" '[ "$(stato before.psp)" = 404 ] && [ "$(stato global.psp)" = 404 ]'
ok "indirizzo sconosciuto: 404 con la pagina del sito" '[ "$(stato nulla)" = 404 ] && pagina nulla | grep -q "Torna alla home"'
ok "i file veri si servono" '[ "$(stato stile.css)" = 200 ] && [ "$(stato bottega.js)" = 200 ]'

ok "visti di recente: senza sessione non si ricorda nulla e non se ne apre una" 'pagina cucina/padella-in-ferro-28-cm > /dev/null; ! pagina cucina/tagliere-in-ulivo | grep -q "Visti di recente" && ! grep -q PSPSESSIONID "$J"'

# --- carrello
TOKEN="$(echo "$P" | grep -o 'name="token" value="[0-9a-f]*"' | head -1 | cut -d'"' -f4)"
ok "il token dei moduli c è" '[ ${#TOKEN} = 40 ]'
ok "modulo senza token rifiutato" '[ "$(curl -s -o /dev/null -w "%{http_code}" -b "$J" -c "$J" -d azione=aggiungi -d id=2 -d quanti=1 "$U/carrello")" = 403 ]'
ok "aggiunta: reindirizza al carrello" '[ "$(invia carrello azione=aggiungi id=2 quanti=2)" = "302 $U/carrello" ]'
ok "seconda aggiunta via JSON" '[ "$(invia api/carrello id=1 quanti=1 | cut -d" " -f1)" = 200 ] && grep -q "\"pezzi\":3" "$DIR/risposta"'
ok "JSON senza token: 403" '[ "$(curl -s -o /dev/null -w "%{http_code}" -b "$J" -d id=1 "$U/api/carrello")" = 403 ]'
ok "il carrello con PUT: 405" '[ "$(curl -s -o /dev/null -w "%{http_code}" -X PUT "$U/carrello")" = 405 ]'
ok "JSON con GET: 405" '[ "$(stato api/carrello)" = 405 ]'
K="$(pagina carrello)"
# 2 taglieri in offerta a 28,90 + 1 padella a 59,00 = 116,80
ok "carrello: subtotale ricalcolato dalla base" 'echo "$K" | grep -q "id=\"subtotale\">116,80 €"'
ok "carrello: IVA scorporata" 'echo "$K" | grep -q "95,74 €" && echo "$K" | grep -q "21,06 €"'
ok "carrello: miniature, peso e quanto manca alla spedizione gratuita" '[ "$(echo "$K" | conta "<img src=\"foto/")" = 2 ] && echo "$K" | grep -q "Peso del pacco: 3,7 kg" && echo "$K" | grep -q "Hai diritto alla spedizione gratuita"'
ok "carrello: contatore nella testata" 'echo "$K" | grep -q "<span id=\"pezzi\">3</span>"'
# --- visti di recente: un oggetto di una classe delle viste, tenuto in sessione
TERZO="$(echo "$H" | grep -o 'class="scheda" href="[^"]*"' | cut -d'"' -f4 | sed 's|^/||' | grep -v 'tagliere-in-ulivo\|padella-in-ferro-28-cm' | head -1)"
visti() { sed -n '/class="visti"/,$p' | grep -o 'class="scheda" href="[^"]*"' | cut -d'"' -f4 | sed 's|^/||' | tr '\n' ' '; }
pagina cucina/padella-in-ferro-28-cm > /dev/null; pagina cucina/tagliere-in-ulivo > /dev/null
ok "visti di recente: il terzo prodotto mostra i due di prima, dal più recente" '[ -n "$TERZO" ] && [ "$(pagina "$TERZO" | visti)" = "cucina/tagliere-in-ulivo cucina/padella-in-ferro-28-cm " ]'
ok "visti di recente: il prodotto della pagina non c è, e rivisto torna in testa senza doppioni" '[ "$(pagina cucina/padella-in-ferro-28-cm | visti)" = "$TERZO cucina/tagliere-in-ulivo " ] && [ "$(pagina cucina/tagliere-in-ulivo | visti)" = "cucina/padella-in-ferro-28-cm $TERZO " ]'
invia carrello azione=cambia id=2 quanti=1 > /dev/null
ok "carrello: quantità cambiata" 'pagina carrello | grep -q "id=\"subtotale\">87,90 €"'
invia carrello azione=cambia id=1 quanti=999 > /dev/null
K="$(pagina carrello)"
ok "carrello: più della giacenza no, con avviso" 'echo "$K" | grep -q "ne restano solo 14"'
ok "carrello: l avviso si mostra una volta sola" '! pagina carrello | grep -q "class=\"avviso\""'
invia carrello azione=togli id=1 > /dev/null
ok "carrello: sotto la soglia dice quanto manca" 'pagina carrello | grep -q "gratuito sopra 79,00 €: ti mancano <b>50,10 €</b>"'
ok "carrello: riga tolta" 'pagina carrello | grep -q "id=\"subtotale\">28,90 €"'

# --- listino: il componente tabella del motore
L="$(pagina listino)"
ok "listino: 15 righe, ordinate per nome, con le pagine" '[ "$(echo "$L" | conta "<tr><td>")" = 15 ] && echo "$L" | grep -q "aria-sort=\"ascending\"" && echo "$L" | grep -q "rel=\"next\" href=\"/listino?o=nome&amp;p=2\""'
L="$(pagina "listino?o=prezzo&d=giu")"
ok "listino: per prezzo decrescente" 'echo "$L" | grep -q "aria-sort=\"descending\"" && [ "$(echo "$L" | grep -o "[0-9]*,[0-9][0-9] €</td>" | head -1)" = "$(echo "$L" | grep -o "[0-9]*,[0-9][0-9] €</td>" | sort -t, -k1,1nr | head -1)" ]'
ok "listino: colonna inventata vale nome, pagina oltre l ultima vuota ma servita" 'pagina "listino?o=drop%20table" | grep -q "o=nome&amp;d=giu" && [ "$(stato "listino?p=99")" = 200 ]'

# --- checkout
ok "conferma senza dati: torna al checkout" '[ "$(curl -s -o /dev/null -w "%{http_code} %{redirect_url}" -b "$J" -c "$J" "$U/conferma")" = "302 $U/checkout" ]'
invia checkout nome= cognome=Rossi email=sbagliata indirizzo="Via Roma 1" cap=123 citta=Milano provincia=M paese=IT > /dev/null
R="$(cat "$DIR/risposta")"
ok "checkout: dati sbagliati rifiutati con i messaggi" 'echo "$R" | grep -q "Scrivi il nome" && echo "$R" | grep -q "cinque cifre" && echo "$R" | grep -q "email valido" && echo "$R" | grep -q "due lettere"'
ok "checkout: i valori giusti restano nel modulo" 'echo "$R" | grep -q "value=\"Via Roma 1\""'
ok "checkout: paese fuori elenco rifiutato" 'invia checkout nome=A cognome=B email=a@b.it indirizzo=X cap=1 citta=Y paese=ZZ > /dev/null; grep -q "Scegli un paese" "$DIR/risposta"'
ok "checkout: l elenco degli errori in cima porta a ogni campo" 'echo "$R" | grep -q "class=\"form-errors\"" && echo "$R" | grep -q "href=\"#cap\">CAP: "'
ok "checkout: obbligo e lunghezza delle caselle vengono dalle regole del file del sito" 'echo "$R" | grep -q "name=\"cognome\" value=\"Rossi\" maxlength=\"60\" required"'
ok "checkout: telefono scritto male rifiutato, CAP che non esiste pure" 'invia checkout nome=A cognome=B email=a@b.it telefono=12 indirizzo=X cap=99999 citta=Y provincia=MI paese=IT > /dev/null; grep -q "col prefisso" "$DIR/risposta" && grep -q "cinque cifre" "$DIR/risposta"'
tariffe() { invia checkout nome=Anna cognome=Rossi email=anna@example.com indirizzo="Via Roma 1" cap="$1" citta="$2" provincia="$3" paese="$4" > /dev/null; pagina conferma; }
ok "tariffe: Milano" 'tariffe 20100 Milano MI IT | grep -q "zona: Italia)"'
ok "tariffe: Palermo è isole" 'tariffe 90100 Palermo PA IT | grep -q "8,90 €"'
ok "tariffe: Francia" 'tariffe 75001 Parigi "" FR | grep -q "14,90 €"'
ok "tariffe: Stati Uniti senza contrassegno" 'T="$(tariffe 10001 "New York" "" US)"; echo "$T" | grep -q "29,90 €" && ! echo "$T" | grep -q contrassegno'
ok "checkout: dati giusti, si passa alla conferma" '[ "$(invia checkout nome=Anna cognome=Rossi email=anna@example.com indirizzo="Via Roma 1" cap=20100 citta=Milano provincia=mi paese=IT)" = "302 $U/conferma" ]'
ok "conferma: contrassegno col ritiro rifiutato" 'invia conferma sped=ritiro modo=contrassegno > /dev/null; grep -q "Scegli un modo di pagamento" "$DIR/risposta"'
ok "conferma: spedizione inventata rifiutata" 'invia conferma sped=teletrasporto modo=carta > /dev/null; grep -q "Scegli come ricevere" "$DIR/risposta"'
PRIMA="$(pagina cucina/tagliere-in-ulivo | grep -o 'max="[0-9]*"' | head -1)"
ESITO="$(invia conferma sped=standard modo=contrassegno)"
ok "ordine creato: si va al ringraziamento" 'echo "$ESITO" | grep -q "^302 $U/grazie/BT"'
ok "registri: l ordine ricevuto è una riga del controller, con l identificativo della richiesta" 'grep -q -E "^INFO site\.TConfermaController \[[0-9a-f]{8}-[0-9a-f]{8}\] ordine BT[A-Z0-9-]+ ricevuto: contrassegno, [a-z]+$" "$DIR/sito.log"'
G="$(pagina "${ESITO#302 $U/}")"
# 28,90 + 5,90 di corriere + 3,90 di contrassegno = 38,70
ok "grazie: totale giusto" 'echo "$G" | grep -q "id=\"totale\">38,70 €"'
ok "grazie: destinatario e stato" 'echo "$G" | grep -q "Anna Rossi" && echo "$G" | grep -q "da pagare alla consegna" && echo "$G" | grep -q "(MI), Italia"'
ok "giacenza scesa di uno" '[ "$(pagina cucina/tagliere-in-ulivo | grep -o "max=\"[0-9]*\"" | head -1)" = "max=\"21\"" ] && [ "$PRIMA" = "max=\"22\"" ]'
ok "conferma per posta spedita dal controller" 'grep -lq "To: <anna@example.com>" "$DIR"/posta/*.eml && grep -q "BT20" "$DIR"/posta/*.eml'
ok "carrello vuoto dopo l ordine" 'pagina carrello | grep -q "Il carrello è vuoto"'
ok "l ordine non si mostra a un altro visitatore" '[ "$(curl -s -o /dev/null -w "%{http_code}" -b "$J2" -c "$J2" "$U/${ESITO#302 $U/}")" = 404 ]'
ok "carrello vuoto: il checkout rimanda al carrello" '[ "$(curl -s -o /dev/null -w "%{http_code} %{redirect_url}" -b "$J2" -c "$J2" "$U/checkout")" = "302 $U/carrello" ]'

# --- amministrazione: guardia, accesso, ordini, prodotti, foto
CODICE="${ESITO#302 $U/grazie/}"
nuovotoken() { TOKEN="$(pagina "$1" | grep -o 'name="token" value="[0-9a-f]*"' | head -1 | cut -d'"' -f4)"; }
vai() { curl -s -o /dev/null -w "%{http_code} %{redirect_url}" -b "$J" -c "$J" "$U/$1"; }
# il codice a tempo di un utente, come lo calcolerebbe il suo telefono (tools/codice.py legge il segreto dalla base)
BASE_PROVA="$DIR/base.sqlite"
codice() { python3 "$HERE/../../tools/codice.py" "$BASE_PROVA" "$1"; }
# entra NOME PAROLA: nome e parola, poi il secondo fattore se il sito lo chiede (il codice; per un amministratore
# che non l'ha ancora, l'attivazione, che porta al profilo); stampa l'esito dell'ultimo invio
entra() { local esito; esito="$(invia admin/entra nome="$1" parola="$2")"
  case "$esito" in
    "302 $U/admin/attiva") pagina admin/attiva > /dev/null; esito="$(invia admin/attiva codice="$(codice "$1")")";;
    "302 $U/admin/codice") esito="$(invia admin/codice codice="$(codice "$1")")";;
  esac; echo "$esito"; }
riserva() { sed -n 's/.*<code id="codici-riserva">\([a-z2-7 -]*\)<\/code>.*/\1/p'; }
ok "admin senza accesso: alla pagina d ingresso" '[ "$(curl -s -o /dev/null -w "%{http_code} %{redirect_url}" -b "$J" -c "$J" "$U/admin/ordini")" = "302 $U/admin/entra" ] && [ "$(curl -s -o /dev/null -w "%{http_code} %{redirect_url}" -b "$J" -c "$J" "$U/admin/prodotti/2")" = "302 $U/admin/entra" ]'
ok "la guardia vale solo sotto /admin" '[ "$(stato administrator)" = 404 ] && [ "$(stato listino)" = 200 ]'
nuovotoken admin/entra
ok "accesso: parola sbagliata rifiutata" '[ "$(entra prova sbagliata)" = "401 " ] && grep -q "Nome o parola d’ordine non validi" "$DIR/risposta"'
ok "accesso: nome sbagliato rifiutato allo stesso modo" '[ "$(entra altro parola-solo-per-la-prova)" = "401 " ] && grep -q "Nome o parola d’ordine non validi" "$DIR/risposta"'
PRIMA_S="$(grep PSPSESSIONID "$J" | awk "{print \$7}")"
# --- secondo fattore: obbligatorio per gli amministratori. Data la parola giusta non è dentro: può solo attivarlo
ok "secondo fattore: l amministratore, data la parola, è mandato ad attivarlo e intanto non entra da nessuna parte" '[ "$(invia admin/entra nome=prova parola=parola-solo-per-la-prova)" = "302 $U/admin/attiva" ] && [ "$(vai admin/ordini)" = "302 $U/admin/entra" ] && [ "$(vai admin/profilo)" = "302 $U/admin/entra" ] && [ "$(vai admin/codice)" = "302 $U/admin/entra" ] && [ "$(invia admin/codice codice=000000)" = "302 $U/admin/entra" ] && [ "$(vai admin/prodotti/2)" = "302 $U/admin/entra" ]'
A="$(pagina admin/attiva)"; SEGRETO="$(echo "$A" | sed -n 's/.*<code id="segreto">\([A-Z2-7]*\)<\/code>.*/\1/p')"
ok "attivazione: la pagina dice che è obbligatorio, mostra la chiave (32 caratteri) e il collegamento per l applicazione, e non si conserva; ricaricata, la chiave è la stessa" '[ "${#SEGRETO}" = 32 ] && echo "$A" | grep -q "href=\"otpauth://totp/La%20bottega:prova?secret=$SEGRETO&amp;issuer=La%20bottega&amp;algorithm=SHA1&amp;digits=6&amp;period=30\"" && pagina admin/attiva | grep -q "<code id=\"segreto\">$SEGRETO</code>" && echo "$A" | grep -q "è obbligatorio" && curl -s -o /dev/null -D - -b "$J" "$U/admin/attiva" | tr -d "\r" | grep -qi "^cache-control: no-store"'
ok "attivazione: la pagina porta il codice QR dell indirizzo (un disegno SVG col suo bordo), da inquadrare col telefono" 'echo "$A" | grep -q "<div id=\"codice-qr\" class=\"codice-qr\"><svg xmlns=\"http://www.w3.org/2000/svg\" viewBox=\"0 0 [0-9]* [0-9]*\" .*aria-label=\"Codice QR\">.*<path fill=\"#000\" d=\"M4 4h7v1h-7z"'
ok "attivazione: un codice sbagliato è rifiutato (422) e non fa entrare" '[ "$(invia admin/attiva codice=000000)" = "422 " ] && grep -q "Codice non valido" "$DIR/risposta" && [ "$(vai admin/prodotti/2)" = "302 $U/admin/entra" ]'
ESITO="$(invia admin/attiva codice="$(codice prova)")"; RISERVA="$(pagina admin/profilo | riserva)"
ok "attivazione: col codice giusto è attivo e l amministratore è dentro; i dieci codici di riserva si vedono una volta sola, e nella base ci sono solo le impronte" '[ "$ESITO" = "302 $U/admin/profilo" ] && [ "$(echo "$RISERVA" | wc -w)" = 10 ] && [ -z "$(pagina admin/profilo | riserva)" ] && pagina admin/profilo | grep -q "<b id=\"codici-rimasti\">10</b>" && [ "$(stato admin/ordini)" = 200 ] && ! grep -a -q "$(echo "$RISERVA" | cut -d" " -f1)" "$DIR"/base.sqlite*'
ok "accesso: nome e parola, poi il codice; e si torna all ultimo indirizzo chiesto prima di entrare (una volta sola: poi alla pagina del ruolo)" '[ "$(invia admin/entra nome=prova parola=parola-solo-per-la-prova)" = "302 $U/admin/codice" ] && pagina admin/codice | grep -q "Codice di verifica" && [ "$(invia admin/codice codice="$(codice prova)")" = "302 $U/admin/prodotti/2" ] && [ "$(entra prova parola-solo-per-la-prova)" = "302 $U/admin/ordini" ]'
invia admin/esci > /dev/null; nuovotoken admin/entra
ok "codice: uno sbagliato è rifiutato (401) e non fa entrare; quello giusto sì, ma una volta sola" '[ "$(invia admin/entra nome=prova parola=parola-solo-per-la-prova)" = "302 $U/admin/codice" ] && [ "$(invia admin/codice codice=000000)" = "401 " ] && grep -q "Codice non valido" "$DIR/risposta" && [ "$(vai admin/ordini)" = "302 $U/admin/entra" ] && C="$(codice prova)" && [ "$(invia admin/codice codice="$C")" = "302 $U/admin/ordini" ] && invia admin/esci > /dev/null && nuovotoken admin/entra && [ "$(invia admin/entra nome=prova parola=parola-solo-per-la-prova)" = "302 $U/admin/codice" ] && [ "$(invia admin/codice codice="$C")" = "401 " ]'
ok "codice di riserva: vale al posto di quello del telefono (anche scritto in maiuscolo), una volta sola" 'UNO="$(echo "$RISERVA" | cut -d" " -f1)"; [ "$(invia admin/codice codice="$(echo "$UNO" | tr a-z A-Z)")" = "302 $U/admin/ordini" ] && pagina admin/profilo | grep -q "<b id=\"codici-rimasti\">9</b>" && invia admin/esci > /dev/null && nuovotoken admin/entra && [ "$(invia admin/entra nome=prova parola=parola-solo-per-la-prova)" = "302 $U/admin/codice" ] && [ "$(invia admin/codice codice="$UNO")" = "401 " ] && [ "$(invia admin/codice codice="$(codice prova)")" = "302 $U/admin/ordini" ]'
nuovotoken admin/profilo
ok "profilo: i codici di riserva si rifanno ridando un codice del telefono" 'invia admin/profilo/fattore azione=codici codice=000000 > /dev/null; grep -q "Codice non valido" "$DIR/risposta" && [ "$(invia admin/profilo/fattore azione=codici codice="$(codice prova)")" = "302 $U/admin/profilo" ] && NUOVI="$(pagina admin/profilo | riserva)" && [ "$(echo "$NUOVI" | wc -w)" = 10 ] && [ "$(echo "$NUOVI" | cut -d" " -f2)" != "$(echo "$RISERVA" | cut -d" " -f2)" ] && pagina admin/profilo | grep -q "<b id=\"codici-rimasti\">10</b>"'
ok "registro: l attivazione del secondo fattore" 'pagina "admin/registro?gruppo=accesso" | grep -q "<td>prova</td><td>accesso.fattore-attivato</td><td>prova</td>"'
ok "accesso: l identificativo di sessione è stato rinnovato" '[ -n "$PRIMA_S" ] && [ "$(grep PSPSESSIONID "$J" | awk "{print \$7}")" != "$PRIMA_S" ]'
nuovotoken admin/ordini
O="$(pagina admin/ordini)"
ok "ordini: l ordine appena fatto è in tabella" 'echo "$O" | grep -q "admin/ordini/$CODICE" && echo "$O" | grep -q "Anna Rossi" && echo "$O" | grep -q "38,70 €"'
ok "ordine: dettaglio" 'pagina "admin/ordini/$CODICE" | grep -q "<option selected>da pagare alla consegna</option>"'
ok "ordine: stato cambiato" '[ "$(invia "admin/ordini/$CODICE" stato=spedito)" = "302 $U/admin/ordini/$CODICE" ] && pagina "admin/ordini/$CODICE" | grep -q "<option selected>spedito</option>"'
ok "ordine: stato inventato rifiutato" 'invia "admin/ordini/$CODICE" stato=regalato > /dev/null; pagina "admin/ordini/$CODICE" | grep -q "<option selected>spedito</option>"'
ok "ordine inesistente: 404" '[ "$(stato admin/ordini/BT0000-99999)" = 404 ]'
if parte prodotti; then
ok "prodotti: tabella con le azioni" '[ "$(pagina admin/prodotti | conta ">Modifica</a>")" = 20 ]'
ok "prodotto: il modulo ha i valori attuali" 'pagina admin/prodotti/2 | grep -q "name=\"prezzo\" value=\"34,00\""'
ok "prodotto: prezzo sbagliato rifiutato" 'invia admin/prodotti/2 nome=Tagliere prezzo=tanto giacenza=5 > /dev/null; grep -q "Scrivi un prezzo" "$DIR/risposta"'
# salva un prodotto com'è, cambiando solo i campi dati: salva ID campo=valore ...
salva() { local id="$1"; shift; local campi; mapfile -t campi < <(pagina "admin/prodotti/$id" | python3 -c 'import sys, re, html
pagina = sys.stdin.read()
campi = {}
for nome in ("nome", "prezzo", "giacenza", "peso", "colore"):
    campi[nome] = html.unescape(re.search(r"name=\"%s\" value=\"([^\"]*)\"" % nome, pagina).group(1))
campi["categoria"] = re.search(r"<option value=\"(\d+)\" selected", pagina).group(1)
campi["descrizione"] = html.unescape(re.search(r"<textarea[^>]*>(.*?)</textarea>", pagina, re.S).group(1))
if re.search(r"name=\"in_vendita\" value=\"on\" checked", pagina): campi["in_vendita"] = "on"
for dato in sys.argv[1:]:
    nome, valore = dato.split("=", 1)
    if nome == "in_vendita" and valore == "": campi.pop(nome, None)
    else: campi[nome] = valore
for nome in campi: print(nome + "=" + campi[nome])' "$@"); invia "admin/prodotti/$id" "${campi[@]}"; }
ok "prodotto: salvato" '[ "$(salva 1 descrizione="Nuova descrizione" prezzo="€ 61,5" giacenza=" 7 ")" = "302 $U/admin/prodotti/1" ]'
ok "prodotto: il negozio mostra il prezzo nuovo" 'pagina cucina/padella-in-ferro-28-cm | grep -q "61,50 €" && pagina cucina/padella-in-ferro-28-cm | grep -q "Nuova descrizione"'
IMMAGINI="$HERE/../../tests/immagini"
misure() { python3 -c "import struct,sys;d=open(sys.argv[1],'rb').read();i=2
while i<len(d):
    m=d[i+1];n=struct.unpack('>H',d[i+2:i+4])[0]
    if 0xC0<=m<=0xCF and m not in(0xC4,0xC8,0xCC):h,w=struct.unpack('>HH',d[i+5:i+9]);print('%dx%d'%(w,h));break
    i+=2+n" "$1"; }
carica() { curl -s -o /dev/null -w "%{http_code} %{redirect_url}" -b "$J" -c "$J" --form-string "token=$TOKEN" --form-string azione=foto -F "foto=@$1;type=$2" "$U/admin/prodotti/$3"; }
ok "foto: prima è quella disegnata" '[ "$(curl -s -o /dev/null -w "%{content_type}" "$U/foto/1/1")" = "image/svg+xml" ]'
ok "foto: caricata (un JPEG girato dalla fotocamera, dichiarato come PNG)" '[ "$(carica "$IMMAGINI/girata.jpg" image/png 1)" = "302 $U/admin/prodotti/1" ] && [ "$(ls "$DIR/caricati" | tr "\n" " ")" = "foto-1-grande.jpg foto-1-media.jpg foto-1-mini.jpg originale-foto-1.jpg " ] && cmp -s "$IMMAGINI/girata.jpg" "$DIR/caricati/originale-foto-1.jpg"'
ok "foto: miniatura e media quadrate, grande intera; raddrizzate, mai ingrandite" '[ "$(misure "$DIR/caricati/foto-1-mini.jpg") $(misure "$DIR/caricati/foto-1-media.jpg") $(misure "$DIR/caricati/foto-1-grande.jpg")" = "160x160 320x320 320x480" ]'
ok "foto: i dati della fotocamera non passano" 'grep -q "Fotocamera di prova" "$IMMAGINI/girata.jpg" && ! grep -q "Fotocamera di prova" "$DIR/caricati/foto-1-grande.jpg"'
ok "foto: il negozio serve la misura chiesta" '[ "$(curl -s -o "$DIR/servita" -w "%{content_type}" "$U/foto/1/1/mini")" = "image/jpeg" ] && cmp -s "$DIR/servita" "$DIR/caricati/foto-1-mini.jpg" && curl -s "$U/foto/1/1" | cmp -s - "$DIR/caricati/foto-1-media.jpg" && curl -s "$U/foto/1/1/grande" | cmp -s - "$DIR/caricati/foto-1-grande.jpg" && curl -s "$U/foto/1/1/inventata" | cmp -s - "$DIR/caricati/foto-1-media.jpg"'
ok "foto: le pagine usano la miniatura e la grande" 'pagina cucina/padella-in-ferro-28-cm | grep -q "href=\"foto/1/1/grande\"" && pagina cucina/padella-in-ferro-28-cm | grep -q "src=\"foto/1/1/mini\""'
ok "foto: con una caricata il negozio non mostra più le disegnate" '[ "$(pagina cucina/padella-in-ferro-28-cm | conta "data-foto=")" = 1 ] && [ "$(curl -s -o /dev/null -w "%{content_type}" "$U/foto/1/3/mini")" = "image/jpeg" ]'
ok "foto: una seconda (WebP) si aggiunge in fondo" '[ "$(carica "$IMMAGINI/perdita.webp" image/webp 1)" = "302 $U/admin/prodotti/1" ] && [ "$(misure "$DIR/caricati/foto-2-media.jpg")" = "300x300" ] && [ "$(ls "$DIR/caricati" | wc -l)" = 8 ] && cmp -s "$IMMAGINI/perdita.webp" "$DIR/caricati/originale-foto-2.webp" && [ "$(pagina cucina/padella-in-ferro-28-cm | conta "data-foto=")" = 2 ] && curl -s "$U/foto/1/2/mini" | cmp -s - "$DIR/caricati/foto-2-mini.jpg"'
ok "foto: l originale non lo serve nessun indirizzo" '[ "$(stato caricati/originale-foto-2.webp)" = 404 ] && [ "$(stato originale-foto-2.webp)" = 404 ] && [ "$(curl -s -o /dev/null -w "%{content_type}" "$U/foto/1/2/originale")" = "image/jpeg" ]'
ok "foto: un file che non è un immagine rifiutato, anche se dichiarato tale" 'carica "$HERE/prova.sh" image/png 2 > /dev/null; pagina admin/prodotti/2 | grep -q "Scegli una foto JPEG, PNG o WebP" && [ "$(ls "$DIR/caricati" | wc -l)" = 8 ]'
ok "foto: troppo piccola rifiutata" 'carica "$IMMAGINI/tavolozza.gif" image/gif 2 > /dev/null; carica "$IMMAGINI/animata.webp" image/webp 2 > /dev/null; pagina admin/prodotti/2 | grep -q "troppo piccola" && [ "$(ls "$DIR/caricati" | wc -l)" = 8 ]'
head -c 1500 "$IMMAGINI/dritta.jpg" > "$DIR/tronca.jpg"
ok "foto: una rotta rifiutata, senza lasciare file né righe" 'carica "$DIR/tronca.jpg" image/jpeg 1 > /dev/null; pagina admin/prodotti/1 | grep -q "non si legge" && [ "$(ls "$DIR/caricati" | wc -l)" = 8 ] && [ "$(pagina cucina/padella-in-ferro-28-cm | conta "data-foto=")" = 2 ]'
ok "foto: spostata, la seconda diventa la prima" '[ "$(invia admin/prodotti/1 azione=foto-giu posizione=1)" = "302 $U/admin/prodotti/1" ] && curl -s "$U/foto/1/1/mini" | cmp -s - "$DIR/caricati/foto-2-mini.jpg" && curl -s "$U/foto/1/2/mini" | cmp -s - "$DIR/caricati/foto-1-mini.jpg" && pagina admin/prodotti/1 | grep -q "Foto spostata"'
ok "foto: la prima non sale oltre" 'invia admin/prodotti/1 azione=foto-su posizione=1 > /dev/null; ! pagina admin/prodotti/1 | grep -q "Foto spostata" && curl -s "$U/foto/1/1/mini" | cmp -s - "$DIR/caricati/foto-2-mini.jpg"'
ok "foto: rimessa al suo posto" 'invia admin/prodotti/1 azione=foto-su posizione=2 > /dev/null; curl -s "$U/foto/1/1/mini" | cmp -s - "$DIR/caricati/foto-1-mini.jpg" && [ "$(ls "$DIR/caricati" | wc -l)" = 8 ]'
ok "foto: una posizione che non c è, o di un altro prodotto, non tocca nulla" 'invia admin/prodotti/2 azione=togli-foto posizione=1 > /dev/null; invia admin/prodotti/1 azione=togli-foto posizione=9 > /dev/null; pagina admin/prodotti/1 | grep -q "Quella foto non c’è più" && [ "$(ls "$DIR/caricati" | wc -l)" = 8 ]'
ok "foto: misure rifatte dagli originali" 'rm "$DIR/caricati/foto-1-mini.jpg"; [ "$(invia admin/prodotti/1 azione=rigenera)" = "302 $U/admin/prodotti/1" ] && [ "$(misure "$DIR/caricati/foto-1-mini.jpg")" = "160x160" ] && pagina admin/prodotti/1 | grep -q "Originale: 400 × 300 punti" && pagina admin/prodotti/1 | grep -q "Originale: 320 × 480 punti"'
ok "foto: rifatte tutte in una volta" 'rm "$DIR/caricati/foto-2-media.jpg" "$DIR/caricati/foto-2-grande.jpg"; [ "$(invia admin/prodotti azione=rigenera da=1)" = "302 $U/admin/prodotti" ] && [ "$(misure "$DIR/caricati/foto-2-media.jpg") $(misure "$DIR/caricati/foto-2-grande.jpg")" = "300x300 400x300" ] && pagina admin/prodotti | grep -q "Foto rifatte: 2. Originali non leggibili: 0."'
ok "foto: un originale rovinato non cancella le misure che ci sono" 'cp "$DIR/caricati/originale-foto-2.webp" "$DIR/buono.webp"; head -c 200 "$DIR/buono.webp" > "$DIR/caricati/originale-foto-2.webp"; invia admin/prodotti/1 azione=rigenera > /dev/null; pagina admin/prodotti/1 | grep -q "Rifatte 1 foto su 2" && [ "$(misure "$DIR/caricati/foto-2-media.jpg")" = "300x300" ]; cp "$DIR/buono.webp" "$DIR/caricati/originale-foto-2.webp"'
ok "foto: senza foto caricate non c è il pulsante" '! pagina admin/prodotti/2 | grep -q "Rifai le misure dagli"'
ok "foto: al massimo otto" 'for n in 3 4 5 6 7 8; do carica "$IMMAGINI/dritta.jpg" image/jpeg 1 > /dev/null; done; [ "$(ls "$DIR/caricati" | wc -l)" = 32 ] && carica "$IMMAGINI/dritta.jpg" image/jpeg 1 > /dev/null; pagina admin/prodotti/1 | grep -q "al massimo 8 foto" && [ "$(ls "$DIR/caricati" | wc -l)" = 32 ]'
ok "foto: tolta una, restano le altre" 'invia admin/prodotti/1 azione=togli-foto posizione=1 > /dev/null; [ "$(ls "$DIR/caricati" | wc -l)" = 28 ] && [ ! -e "$DIR/caricati/originale-foto-1.jpg" ] && curl -s "$U/foto/1/1/mini" | cmp -s - "$DIR/caricati/foto-2-mini.jpg"'
ok "foto: tolte tutte, tornano quelle disegnate" 'for n in 1 2 3 4 5 6 7; do invia admin/prodotti/1 azione=togli-foto posizione=1 > /dev/null; done; [ "$(curl -s -o /dev/null -w "%{content_type}" "$U/foto/1/1/mini")" = "image/svg+xml" ] && [ -z "$(ls "$DIR/caricati")" ] && [ "$(pagina cucina/padella-in-ferro-28-cm | conta "data-foto=")" = 4 ]'

# --- catalogo: categorie e prodotti creati dall'amministrazione; un prodotto non si cancella, si toglie dalla vendita
ok "categoria: creata, in fondo al menu, con l indirizzo ricavato dal nome" '[ "$(invia admin/categorie azione=crea nome="Tessili per la casa" slug= descrizione="Lino e cotone")" = "302 $U/admin/categorie" ] && [ "$(stato categoria/tessili-per-la-casa)" = 200 ] && pagina "" | grep -q "categoria/tessili-per-la-casa"'
ok "categoria: indirizzo doppio, riservato o malformato rifiutato" 'invia admin/categorie azione=crea nome=Altra slug=cucina > /dev/null; grep -q "ha già questo indirizzo" "$DIR/risposta" && invia admin/categorie azione=crea nome=Altra slug=admin > /dev/null; grep -q "non una parola già usata" "$DIR/risposta" && invia admin/categorie azione=crea nome=Altra slug="Con Spazi" > /dev/null; grep -q "Da 2 a 40" "$DIR/risposta" && [ "$(pagina admin/categorie | conta "href=\"admin/categorie/[0-9]")" = 5 ]'
ok "prodotto: dati sbagliati nel nuovo rifiutati" 'invia admin/prodotti/nuovo nome= categoria=99 prezzo=gratis giacenza=-1 peso=x colore=rosso > /dev/null; grep -q "Scrivi il nome" "$DIR/risposta" && grep -q "Scegli una categoria" "$DIR/risposta" && grep -q "Scrivi un prezzo" "$DIR/risposta" && grep -q "Un colore come" "$DIR/risposta" && [ "$(pagina admin/prodotti | grep -o "[0-9]* prodotti" | head -1)" = "43 prodotti" ]'
ESITO="$(invia admin/prodotti/nuovo nome="Tovaglia di lino" categoria=5 descrizione="Lino lavato, 140 × 240" prezzo=39 giacenza=4 peso=600 colore=#aabbcc)"
NP="${ESITO##*/}"
ok "prodotto: creato" 'echo "$ESITO" | grep -q "^302 $U/admin/prodotti/[0-9]*$" && pagina "admin/prodotti/$NP" | grep -q "ancora fuori vendita"'
ok "prodotto: nasce fuori vendita, il negozio non lo conosce" '[ "$(stato tessili-per-la-casa/tovaglia-di-lino)" = 404 ] && [ "$(stato "prodotto/$NP")" = 404 ] && ! pagina categoria/tessili-per-la-casa | grep -q "Tovaglia" && pagina "admin/prodotti?o=nome&d=giu" | grep -q "<td>Tovaglia di lino</td>.*<td>fuori vendita</td>" && [ "$(invia carrello azione=aggiungi id="$NP" quanti=1 | cut -d" " -f1)" != 500 ] && ! pagina carrello | grep -q "Tovaglia"'
ok "prodotto: messo in vendita, col suo indirizzo e la foto disegnata del suo colore" '[ "$(salva "$NP" in_vendita=1)" = "302 $U/admin/prodotti/$NP" ] && pagina tessili-per-la-casa/tovaglia-di-lino | grep -q "<h1>Tovaglia di lino</h1>" && pagina categoria/tessili-per-la-casa | grep -q "Tovaglia di lino" && curl -s "$U/foto/$NP/1" | grep -q "fill=\"#aabbcc\""'
ok "prodotto: un nome già usato dà un indirizzo diverso" 'D="$(invia admin/prodotti/nuovo nome="Tovaglia di lino" categoria=5 prezzo=1 giacenza=0 peso=0 colore=#aabbcc)"; pagina "admin/prodotti/${D##*/}" > /dev/null; [ "$(salva "${D##*/}" in_vendita=1 | cut -d" " -f1)" = 302 ] && [ "$(stato "tessili-per-la-casa/tovaglia-di-lino-${D##*/}")" = 200 ] && salva "${D##*/}" in_vendita= > /dev/null'
ok "prodotto: nel carrello, poi tolto dalla vendita sparisce anche da lì" 'invia carrello azione=aggiungi id="$NP" quanti=1 > /dev/null; pagina carrello | grep -q "Tovaglia di lino" && [ "$(salva "$NP" in_vendita=)" = "302 $U/admin/prodotti/$NP" ] && ! pagina carrello | grep -q "Tovaglia" && [ "$(stato tessili-per-la-casa/tovaglia-di-lino)" = 404 ]; salva "$NP" in_vendita=1 > /dev/null'
ok "categoria: rinominata, i prodotti cambiano indirizzo e quello vecchio rimanda" '[ "$(invia admin/categorie/5 nome=Tessili slug=tessili descrizione="Lino e cotone")" = "302 $U/admin/categorie/5" ] && [ "$(stato tessili/tovaglia-di-lino)" = 200 ] && [ "$(curl -s -o /dev/null -w "%{http_code} %{redirect_url}" "$U/tessili-per-la-casa/tovaglia-di-lino")" = "301 $U/tessili/tovaglia-di-lino" ] && [ "$(stato categoria/tessili)" = 200 ]'
ok "prodotto: spostato in un altra categoria" '[ "$(salva "$NP" categoria=1)" = "302 $U/admin/prodotti/$NP" ] && [ "$(stato cucina/tovaglia-di-lino)" = 200 ] && [ "$(curl -s -o /dev/null -w "%{http_code} %{redirect_url}" "$U/tessili/tovaglia-di-lino")" = "301 $U/cucina/tovaglia-di-lino" ]; salva "$NP" categoria=5 > /dev/null'
ok "categoria: spostata nel menu" '[ "$(invia admin/categorie azione=su id=5)" = "302 $U/admin/categorie" ] && [ "$(pagina admin/categorie | grep -o "href=\"admin/categorie/[0-9]*\"" | tr -d "\n" | grep -o "[0-9]*" | tr -d "\n")" = "12354" ] && invia admin/categorie azione=su id=1 > /dev/null; [ "$(pagina admin/categorie | grep -o "href=\"admin/categorie/[0-9]*\"" | grep -o "[0-9]*" | tr -d "\n")" = "12354" ]'
ok "categoria: piena non si toglie, vuota sì" 'invia admin/categorie/5 azione=togli > /dev/null; pagina admin/categorie/5 | grep -q "solo quando è vuota" && invia admin/categorie azione=crea nome=Vuota slug=vuota > /dev/null; [ "$(invia admin/categorie/6 azione=togli)" = "302 $U/admin/categorie" ] && [ "$(stato admin/categorie/6)" = 404 ] && [ "$(stato categoria/vuota)" = 404 ]'
TAGLIERE="$(pagina cucina/tagliere-in-ulivo | grep -o 'name="id" value="[0-9]*"' | head -1 | cut -d'"' -f4)"
ok "prodotto già venduto: tolto dalla vendita, l ordine resta intero" '[ "$(salva "$TAGLIERE" in_vendita=)" = "302 $U/admin/prodotti/$TAGLIERE" ] && [ "$(stato cucina/tagliere-in-ulivo)" = 404 ] && ! pagina "listino?o=nome&d=giu" | grep -q "Tagliere in ulivo" && ! pagina "listino?o=nome&d=giu&p=2" | grep -q "Tagliere in ulivo" && pagina "admin/ordini/$CODICE" | grep -q "Tagliere in ulivo" && pagina "admin/ordini/$CODICE" | grep -q "38,70"; salva "$TAGLIERE" in_vendita=1 > /dev/null; [ "$(stato cucina/tagliere-in-ulivo)" = 200 ]'
salva "$NP" in_vendita= > /dev/null
fi
ok "senza token niente modifiche" '[ "$(curl -s -o /dev/null -w "%{http_code}" -b "$J" -c "$J" -d stato=annullato "$U/admin/ordini/$CODICE")" = 403 ]'
ok "un altro visitatore non entra" '[ "$(curl -s -o /dev/null -w "%{http_code} %{redirect_url}" -b "$J2" -c "$J2" "$U/admin/ordini")" = "302 $U/admin/entra" ]'
ok "uscita: l area torna chiusa" '[ "$(invia admin/esci)" = "302 $U/" ] && [ "$(curl -s -o /dev/null -w "%{http_code} %{redirect_url}" -b "$J" -c "$J" "$U/admin/ordini")" = "302 $U/admin/entra" ]'

if parte utenti; then
# --- utenti e ruoli: il primo amministratore viene dall'ambiente, gli altri li crea lui
come() { local J="$1" TOKEN="$TOKEN2"; shift; "$@"; }     # la stessa cosa, dall'altro browser
vai() { curl -s -o /dev/null -w "%{http_code} %{redirect_url}" -b "$J" -c "$J" "$U/$1"; }
nuovotoken admin/entra
ok "utenti: entra il primo amministratore" '[ "$(entra prova parola-solo-per-la-prova)" = "302 $U/admin/ordini" ] && pagina admin/utenti | grep -q ">prova</a>" && pagina admin/utenti | grep -q "<td>amministratore</td>"'
ok "utenti: parola corta, nome non valido, ruolo inventato rifiutati" 'invia admin/utenti/nuovo nome="Mario Rossi" ruolo=capo parola=corta > /dev/null; grep -q "Almeno 10 caratteri" "$DIR/risposta" && grep -q "lettere minuscole, cifre" "$DIR/risposta" && grep -q "Scegli un ruolo" "$DIR/risposta"'
ok "utenti: creato" '[ "$(invia admin/utenti/nuovo nome=Magazzino ruolo=ordini parola=parola-del-magazzino)" = "302 $U/admin/utenti" ] && pagina admin/utenti | grep -q "admin/utenti/2\">magazzino</a>"'
ok "utenti: nome doppio rifiutato" 'invia admin/utenti/nuovo nome=magazzino ruolo=catalogo parola=parola-del-magazzino > /dev/null; grep -q "già un utente con questo nome" "$DIR/risposta"'
ok "utenti: non ci si toglie il comando da soli" 'invia admin/utenti/1 ruolo=ordini attivo=1 > /dev/null; grep -q "Non puoi cambiare il tuo ruolo" "$DIR/risposta" && invia admin/utenti/1 ruolo=amministratore > /dev/null; grep -q "Non puoi cambiare il tuo ruolo" "$DIR/risposta"'
ok "utenti: l impronta della parola non finisce in pagina" '! pagina admin/utenti/2 | grep -q "pbkdf2" && ! pagina admin/utenti | grep -q "pbkdf2"'
ok "utenti: uno che non c è: 404" '[ "$(stato admin/utenti/99)" = 404 ]'
ok "utenti: un campo in più nella richiesta non cambia ciò che il modulo non ha (il nome)" '[ "$(invia admin/utenti/2 ruolo=ordini attivo=1 nome=rinominato id=1)" = "302 $U/admin/utenti" ] && pagina admin/utenti | grep -q ">magazzino<" && ! pagina admin/utenti | grep -q rinominato'
ok "utenti: un sì o no scritto male è una pagina che non c è" '[ "$(invia admin/utenti/2 ruolo=catalogo attivo=forse | cut -d" " -f1)" = 404 ] && pagina admin/utenti | grep -q ">magazzino<"'
ok "area riservata: nuovo ha il suo indirizzo, un numero scritto male è 404, un metodo che non c è 405" '[ "$(stato admin/prodotti/nuovo)" = 200 ] && pagina admin/utenti/nuovo | grep -q "Nuovo utente" && [ "$(stato admin/prodotti/abc)" = 404 ] && [ "$(stato admin/utenti/abc)" = 404 ] && [ "$(curl -s -o /dev/null -w "%{http_code}" -b "$J" -X DELETE "$U/admin/utenti/nuovo")" = 405 ]'
TOKEN2="$(curl -s -b "$J2" -c "$J2" "$U/admin/entra" | grep -o 'name="token" value="[0-9a-f]*"' | head -1 | cut -d'"' -f4)"
ok "ruoli: chi ha «ordini» entra e vede gli ordini" '[ "$(come "$J2" entra magazzino parola-del-magazzino)" = "302 $U/admin/ordini" ] && [ "$(come "$J2" stato admin/ordini)" = 200 ]'
ok "ruoli: 403 su prodotti e utenti, con una pagina" '[ "$(come "$J2" stato admin/prodotti)" = 403 ] && [ "$(come "$J2" stato admin/prodotti/1)" = 403 ] && [ "$(come "$J2" stato admin/utenti)" = 403 ] && [ "$(come "$J2" stato admin/utenti/nuovo)" = 403 ] && [ "$(come "$J2" stato admin/categorie)" = 403 ] && come "$J2" pagina admin/prodotti | grep -q "Accesso negato"'
ok "ruoli: il menù mostra solo ciò che si può" 'come "$J2" pagina admin/ordini | grep -q "href=\"admin/ordini\"" && ! come "$J2" pagina admin/ordini | grep -q "href=\"admin/prodotti\"" && ! come "$J2" pagina admin/ordini | grep -q "href=\"admin/utenti\""'
ok "ruoli: 403 anche scrivendo" '[ "$(come "$J2" invia admin/prodotti/1 nome=Intruso prezzo=1 giacenza=1)" = "403 " ] && [ "$(come "$J2" invia admin/utenti/nuovo nome=intruso ruolo=amministratore parola=parola-da-intruso)" = "403 " ] && ! pagina admin/utenti | grep -q intruso'
ok "profilo: parola attuale sbagliata, nuove diverse" 'come "$J2" invia admin/profilo attuale=sbagliata nuova=seconda-parola-lunga ripeti=seconda-parola-lunga > /dev/null; grep -q "non è questa" "$DIR/risposta" && come "$J2" invia admin/profilo attuale=parola-del-magazzino nuova=seconda-parola-lunga ripeti=altra-parola-lunga > /dev/null; grep -q "non sono uguali" "$DIR/risposta"'
ok "profilo: parola cambiata, si resta dentro" '[ "$(come "$J2" invia admin/profilo attuale=parola-del-magazzino nuova=seconda-parola-lunga ripeti=seconda-parola-lunga)" = "302 $U/admin/profilo" ] && [ "$(come "$J2" stato admin/ordini)" = 200 ]'
ok "utenti: il ruolo cambiato vale dalla richiesta dopo" '[ "$(invia admin/utenti/2 ruolo=catalogo attivo=1)" = "302 $U/admin/utenti" ] && [ "$(come "$J2" stato admin/prodotti)" = 200 ] && [ "$(come "$J2" stato admin/categorie)" = 200 ] && [ "$(come "$J2" stato admin/ordini)" = 403 ]'
ok "utenti: disattivato, è fuori dalla richiesta dopo" '[ "$(invia admin/utenti/2 ruolo=catalogo)" = "302 $U/admin/utenti" ] && [ "$(come "$J2" vai admin/prodotti)" = "302 $U/admin/entra" ]'
ok "utenti: un disattivato non rientra" '[ "$(come "$J2" entra magazzino seconda-parola-lunga)" = "401 " ] && grep -q "Nome o parola d’ordine non validi" "$DIR/risposta"'
ok "utenti: riattivato con una parola nuova: la vecchia non vale più" '[ "$(invia admin/utenti/2 ruolo=ordini attivo=1 parola=terza-parola-lunga)" = "302 $U/admin/utenti" ] && [ "$(come "$J2" entra magazzino seconda-parola-lunga)" = "401 " ] && [ "$(come "$J2" entra magazzino terza-parola-lunga)" = "302 $U/admin/ordini" ]'
TOKEN2="$(curl -s -b "$J2" -c "$J2" "$U/admin/profilo" | grep -o 'name="token" value="[0-9a-f]*"' | head -1 | cut -d'"' -f4)"
ok "secondo fattore facoltativo: chi non comanda è entrato con la sola parola, e lo attiva dal profilo se vuole" 'come "$J2" pagina admin/profilo | grep -q "Non è attivo" && come "$J2" pagina admin/attiva | grep -q "<code id=\"segreto\">" && ! come "$J2" pagina admin/attiva | grep -q "è obbligatorio" && [ "$(come "$J2" invia admin/attiva codice="$(codice magazzino)")" = "302 $U/admin/profilo" ] && come "$J2" pagina admin/profilo | grep -q "È <b>attivo</b>"'
come "$J2" invia admin/esci > /dev/null
TOKEN2="$(curl -s -b "$J2" -c "$J2" "$U/admin/entra" | grep -o 'name="token" value="[0-9a-f]*"' | head -1 | cut -d'"' -f4)"
ok "secondo fattore facoltativo: da allora serve il codice anche a lui; l amministratore glielo toglie dalla scheda (telefono perso) e torna a bastare la parola" '[ "$(come "$J2" invia admin/entra nome=magazzino parola=terza-parola-lunga)" = "302 $U/admin/codice" ] && [ "$(come "$J2" vai admin/ordini)" = "302 $U/admin/entra" ] && pagina admin/utenti/2 | grep -q "name=\"togliFattore\"" && [ "$(invia admin/utenti/2 ruolo=ordini attivo=1 togliFattore=1)" = "302 $U/admin/utenti" ] && pagina admin/utenti/2 | grep -q "Secondo fattore: non attivo" && [ "$(come "$J2" invia admin/entra nome=magazzino parola=terza-parola-lunga)" = "302 $U/admin/ordini" ] && pagina "admin/registro?gruppo=accesso" | grep -q "<td>prova</td><td>accesso.fattore-tolto</td><td>magazzino</td>"'
ok "utenti: senza token niente" '[ "$(curl -s -o /dev/null -w "%{http_code}" -b "$J" -c "$J" -d nome=furbo -d ruolo=amministratore -d parola=parola-del-furbo "$U/admin/utenti/nuovo")" = 403 ]'

# --- registro: chi ha fatto che cosa; solo l'amministratore lo legge, nessuno lo cambia
R="$(pagina "admin/registro?gruppo=prodotto")"
ok "registro: prodotto creato, messo e tolto dalla vendita, da chi" 'echo "$R" | grep -q "<td>prova</td><td>prodotto.creato</td><td>Tovaglia di lino</td>" && echo "$R" | grep -q "<td>prodotto.in-vendita</td><td>Tovaglia di lino</td>" && echo "$R" | grep -q "<td>prodotto.fuori-vendita</td><td>Tagliere in ulivo</td>" && echo "$R" | grep -q "<td>prodotto.modificato</td><td>Padella in ferro 28 cm</td><td>prezzo 61,50 €, disponibili 7</td><td>127.0.0.1</td>"'
ok "registro: foto, categorie, ordini" 'pagina "admin/registro?gruppo=foto" | grep -q "<td>foto.aggiunta</td><td>Padella in ferro 28 cm</td>" && pagina "admin/registro?gruppo=foto" | grep -q "<td>foto.tolta</td>" && pagina "admin/registro?gruppo=categoria" | grep -q "<td>categoria.modificata</td><td>Tessili</td><td>indirizzo da tessili-per-la-casa a tessili</td>" && pagina "admin/registro?gruppo=categoria" | grep -q "<td>categoria.tolta</td><td>Vuota</td>" && pagina "admin/registro?gruppo=ordine" | grep -q "<td>ordine.stato</td><td>$CODICE</td>"'
ok "registro: utenti e accessi, anche quelli falliti, col nome tentato" 'pagina "admin/registro?gruppo=utente" | grep -q "<td>prova</td><td>utente.creato</td><td>magazzino</td><td>ruolo ordini</td>" && pagina "admin/registro?gruppo=utente" | grep -q "<td>magazzino</td><td>utente.parola</td><td>magazzino</td><td>cambiata dal profilo</td>" && pagina "admin/registro?gruppo=utente" | grep -q "<td>utente.parola</td><td>magazzino</td><td>cambiata da un amministratore</td>" && pagina "admin/registro?gruppo=accesso" | grep -q "<td>magazzino</td><td>accesso.fallito</td>" && pagina "admin/registro?gruppo=accesso" | grep -q "<td>prova</td><td>accesso.riuscito</td>" && pagina "admin/registro?gruppo=accesso" | grep -q "<td>prova</td><td>accesso.uscita</td>"'
ok "registro: nessuna parola d ordine, nemmeno quelle sbagliate" '! pagina "admin/registro?gruppo=utente" | grep -q "parola-\|pbkdf2" && ! pagina "admin/registro?gruppo=accesso" | grep -q "parola-\|seconda-\|terza-"'
ok "registro: filtro per utente; un gruppo inventato non filtra" '[ "$(pagina "admin/registro?utente=magazzino" | conta "<td>prova</td>")" = 0 ] && pagina "admin/registro?utente=magazzino" | grep -q "<td>magazzino</td><td>accesso.riuscito</td>" && pagina "admin/registro?gruppo=boh%27%20or%201=1" | grep -q "pagina 1 di [2-9]" && [ "$(pagina "admin/registro?utente=nessuno%27--" | conta "<tr><td>")" = 0 ]'
ok "registro: a pagine, dal più recente" 'pagina admin/registro | grep -q "rel=\"next\"" && [ "$(pagina admin/registro | conta "<tr><td>")" = 30 ] && [ "$(pagina "admin/registro?gruppo=prodotto&utente=" | grep -o "gruppo=prodotto&amp;p=2" | head -1)" = "" ]'
ok "registro: solo l amministratore lo legge, nessuno lo scrive" '[ "$(come "$J2" stato admin/registro)" = 403 ] && ! come "$J2" pagina admin/ordini | grep -q "href=\"admin/registro\"" && pagina admin/ordini | grep -q "href=\"admin/registro\"" && [ "$(invia admin/registro azione=svuota | cut -d" " -f1)" = 405 ]'

# --- logger: i registri del programma, e il livello di uno cambiato mentre il server gira
riga() { tr -d '\n' | grep -q "<td>$1</td> *<td>$2</td>"; }
ok "logger: l elenco, la radice per prima, col livello in vigore di ognuno (quelli del file dei registri)" 'L="$(pagina admin/logger)"; echo "$L" | riga root warn && echo "$L" | riga site info && echo "$L" | riga psp.server warn && echo "$L" | grep -q "<option value=\"\" selected>da sopra</option>"'
nuovotoken admin/logger
ok "logger: il livello di una classe del sito cambiato dal vivo, e poi rimesso a quello di sopra; resta nel registro chi l ha fatto" '[ "$(invia admin/logger logger=site.TConfermaController livello=debug)" = "302 $U/admin/logger" ] && L="$(pagina admin/logger)" && echo "$L" | riga site.TConfermaController debug && echo "$L" | grep -q "<option value=\"debug\" selected>debug</option>" && echo "$L" | grep -q "Livello di site.TConfermaController: debug" && [ "$(invia admin/logger logger=site.TConfermaController livello=)" = "302 $U/admin/logger" ] && pagina admin/logger | riga site.TConfermaController info && pagina "admin/registro?gruppo=logger" | grep -q "<td>prova</td><td>logger.livello</td><td>site.TConfermaController</td><td>debug</td>"'
ok "logger: un livello inventato o un nome che non va non cambiano nulla, e lo si dice" '[ "$(invia admin/logger logger=site livello=forte)" = "302 $U/admin/logger" ] && L="$(pagina admin/logger)" && echo "$L" | grep -q "Livello non cambiato: livello non valido" && echo "$L" | riga site info && invia admin/logger "logger=si te" livello=debug > /dev/null && pagina admin/logger | grep -q "Livello non cambiato: nome del logger non valido"'
invia admin/logger logger=site livello=error > /dev/null; PRIMA_RILETTURA="$(pagina admin/logger | riga site error && echo cambiato)"
echo "# una riga in più: il server rilegge il file entro cinque secondi" >> "$DIR/registri.properties"; sleep 7
ok "logger: il cambio vale fino alla rilettura del file dei registri, che rimette ciò che dice il file" '[ "$PRIMA_RILETTURA" = cambiato ] && pagina admin/logger | riga site info'
ok "logger: solo l amministratore, e solo col token del modulo" '[ "$(come "$J2" stato admin/logger)" = 403 ] && [ "$(come "$J2" invia admin/logger logger=site livello=off)" = "403 " ] && ! come "$J2" pagina admin/ordini | grep -q "href=\"admin/logger\"" && pagina admin/ordini | grep -q "href=\"admin/logger\"" && [ "$(curl -s -o /dev/null -w "%{http_code}" -b "$J" -c "$J" -d logger=site -d livello=off "$U/admin/logger")" = 403 ] && pagina admin/logger | riga site info'
# --- errori: avvisi ed errori dei registri finiti nella base (appender Database dietro una coda)
sleep 1; pagina admin/errori > "$DIR/errori.html"
ok "errori: gli avvisi dei registri sono righe della base, dal più recente (i tre cambi di livello qui sopra), con chi li ha scritti" 'tr -d "\n" < "$DIR/errori.html" | grep -q "<tbody><tr><td>20[0-9-]* [0-9:]*</td><td>WARN</td><td>psp.server</td><td></td><td>registri: livello di site portato a error, da prova" && [ "$(conta "<td>WARN</td>" < "$DIR/errori.html")" = 3 ] && grep -q "dal più recente: 3 righe" "$DIR/errori.html"'
ok "errori: il filtro per livello; un livello inventato non filtra" '[ "$(pagina "admin/errori?livello=error" | conta "<td>WARN</td>")" = 0 ] && pagina "admin/errori?livello=error" | grep -q "<option value=\"error\" selected>" && [ "$(pagina "admin/errori?livello=warn" | conta "<td>WARN</td>")" = 3 ] && [ "$(pagina "admin/errori?livello=forte" | conta "<td>WARN</td>")" = 3 ]'
ok "errori: solo l amministratore" '[ "$(come "$J2" stato admin/errori)" = 403 ] && ! come "$J2" pagina admin/ordini | grep -q "href=\"admin/errori\"" && pagina admin/ordini | grep -q "href=\"admin/errori\""'
come "$J2" invia admin/esci > /dev/null
invia admin/esci > /dev/null
fi

# --- troppi tentativi d'accesso: dopo cinque sbagliati non si prova più, nemmeno con la parola giusta
nuovotoken admin/entra
for n in 1 2 3 4; do entra prova sbagliata-$n > /dev/null; done
ok "il quinto tentativo sbagliato è ancora un 401" '[ "$(entra prova sbagliata-5)" = "401 " ]'
ok "il sesto è fermato: 429 con Retry-After" '[ "$(entra prova sbagliata-6)" = "429 " ] && grep -q "Troppi tentativi: riprova fra 5 minuti" "$DIR/risposta" && curl -s -o /dev/null -D - -b "$J" -c "$J" --data-urlencode "token=$TOKEN" -d nome=prova -d parola=x "$U/admin/entra" | grep -qi "^Retry-After: [0-9]"'
ok "fermato anche con la parola giusta, e da un altro browser" '[ "$(entra prova parola-solo-per-la-prova)" = "429 " ] && [ "$(curl -s -o /dev/null -w "%{http_code}" -b "$J2" -c "$J2" --data-urlencode "token=$(curl -s -b "$J2" -c "$J2" "$U/admin/entra" | grep -o "name=\"token\" value=\"[0-9a-f]*\"" | head -1 | cut -d\" -f4)" -d nome=prova -d parola=parola-solo-per-la-prova "$U/admin/entra")" = 429 ]'
ok "il negozio intanto risponde" '[ "$(stato listino)" = 200 ]'

if parte riavvii; then
# --- parola dimenticata: un riavvio con BOTTEGA_ADMIN_RESET=1 ripristina l'amministratore, sulla stessa base
riavvia() { kill -TERM $SERVER 2>/dev/null; wait $SERVER 2>/dev/null; local PUBBLICO=""; for c in "$@"; do case "$c" in PUBBLICO=*) PUBBLICO="${c#PUBBLICO=}";; esac; done
  env "$@" "$BOTTEGA" --root="$HERE/www" --views="$HERE/views" --context="$HERE/context.xml" --port="$PORTA" --db=bottega="$DIR/base.sqlite" --mail="dir:$DIR/posta" --mail-from=ordini@example.com --uploads="$DIR/caricati" ${PUBBLICO:+--public-url="$PUBBLICO"} --quiet --dev 2>/dev/null &
  SERVER=$!
  for i in 1 2 3 4 5 6 7 8 9 10; do curl -s -o /dev/null "$U/stile.css" && break; sleep 0.5; done; rm -f "$J"; nuovotoken admin/entra; }
# un ambiente sbagliato ferma l'avvio: una riga sola che dice perché, esito 2, e la parola non compare
rifiuto() { env "$@" "$BOTTEGA" --root="$HERE/www" --views="$HERE/views" --context="$HERE/context.xml" --port="$((PORTA + 1))" --db=bottega="$DIR/altra.sqlite" --quiet > "$DIR/rifiuto.txt" 2>&1; echo $?; }
ok "avvio: il ripristino senza nome e parola è rifiutato con una riga sola" '[ "$(rifiuto BOTTEGA_ADMIN_RESET=1)" = 2 ] && [ "$(cat "$DIR/rifiuto.txt")" = "bottega: BOTTEGA_ADMIN_RESET: servono anche BOTTEGA_ADMIN e BOTTEGA_ADMIN_PASSWORD" ]'
ok "avvio: senza il file del sito il programma non parte, e dice che cosa manca" '"$BOTTEGA" --root="$HERE/www" --views="$HERE/views" --port="$((PORTA + 1))" --db=bottega="$DIR/altra.sqlite" --quiet 2>&1 | grep -q "^bottega: manca --context=FILE"'
ok "avvio: una parola troppo corta è rifiutata, e non è scritta nel messaggio" '[ "$(rifiuto BOTTEGA_ADMIN=prova BOTTEGA_ADMIN_PASSWORD=cortina)" = 2 ] && [ "$(cat "$DIR/rifiuto.txt")" = "bottega: BOTTEGA_ADMIN_PASSWORD: almeno 10 caratteri" ]'
# intanto, due file lasciati da quando ogni prodotto aveva una foto sola: si convertono alla prima apertura dell'elenco
cp "$IMMAGINI/girata.jpg" "$DIR/caricati/originale-prodotto-3.jpg"; cp "$IMMAGINI/dritta.jpg" "$DIR/caricati/prodotto-3-mini.jpg"
riavvia BOTTEGA_ADMIN=prova BOTTEGA_ADMIN_PASSWORD=altra-parola-senza-reset
ok "senza reset l ambiente non cambia la parola di chi c è già" '[ "$(entra prova altra-parola-senza-reset)" = "401 " ] && [ "$(entra prova parola-solo-per-la-prova)" = "302 $U/admin/ordini" ]'
riavvia BOTTEGA_ADMIN=prova BOTTEGA_ADMIN_PASSWORD=parola-dopo-il-reset BOTTEGA_ADMIN_RESET=1
ok "con reset vale la parola nuova, la vecchia non più, e il secondo fattore va attivato di nuovo (anche il telefono può essere perso)" '[ "$(entra prova parola-solo-per-la-prova)" = "401 " ] && [ "$(invia admin/entra nome=prova parola=parola-dopo-il-reset)" = "302 $U/admin/attiva" ] && [ "$(entra prova parola-dopo-il-reset)" = "302 $U/admin/profilo" ] && pagina admin/utenti | grep -q ">magazzino</a>"'
ok "foto col nome vecchio: convertite da sole, l originale resta" 'pagina admin/prodotti > /dev/null; [ "$(ls "$DIR/caricati" | tr "\n" " ")" = "foto-9-grande.jpg foto-9-media.jpg foto-9-mini.jpg originale-prodotto-3.jpg " ] && [ "$(misure "$DIR/caricati/foto-9-mini.jpg")" = "160x160" ] && curl -s "$U/foto/3/1/mini" | cmp -s - "$DIR/caricati/foto-9-mini.jpg" && pagina admin/prodotti > /dev/null; [ "$(ls "$DIR/caricati" | wc -l)" = 4 ]'
ok "registro: anche il ripristino dall ambiente" 'pagina "admin/registro?gruppo=accesso" | grep -q "<td>prova</td><td>accesso.ripristino</td><td>prova</td>"'
riavvia BOTTEGA_ADMIN=soccorso BOTTEGA_ADMIN_PASSWORD=parola-di-soccorso BOTTEGA_ADMIN_RESET=1
ok "con reset e un nome nuovo nasce un altro amministratore" '[ "$(entra soccorso parola-di-soccorso)" = "302 $U/admin/profilo" ] && [ "$(pagina admin/utenti | grep -o "<td>amministratore</td>" | wc -l)" = 2 ]'

# --- per i motori: senza indirizzo pubblico niente sitemap; con, indirizzi assoluti
ok "sitemap: senza --public-url non c è" '[ "$(stato sitemap.xml)" = 404 ] && ! pagina robots.txt | grep -q Sitemap && pagina robots.txt | grep -q "Disallow: /admin"'
ok "indirizzo ufficiale: senza --public-url resta un percorso" 'pagina cucina/tagliere-in-ulivo | grep -q "rel=\"canonical\" href=\"/cucina/tagliere-in-ulivo\""'
ok "recupero: senza indirizzo pubblico non si offre" '! pagina admin/entra | grep -q "admin/recupera" && pagina admin/recupera | grep -q "non è configurato" && [ "$(invia admin/recupera chi=prova | cut -d" " -f1)" = 200 ] && grep -q "non è configurato" "$DIR/risposta"'
riavvia BOTTEGA_ADMIN=prova BOTTEGA_ADMIN_PASSWORD=parola-dopo-il-reset PUBBLICO=https://bottega.example
S="$(pagina sitemap.xml)"
ok "sitemap: home, listino, 5 categorie e 43 prodotti in vendita, tutti assoluti" '[ "$(echo "$S" | conta "<loc>https://bottega.example/")" = 50 ] && [ "$(echo "$S" | conta "<loc>")" = 50 ] && ! echo "$S" | grep -q tovaglia && echo "$S" | grep -q "<loc>https://bottega.example/categoria/tessili</loc>" && echo "$S" | grep -q "<loc>https://bottega.example/cucina/tagliere-in-ulivo</loc>" && echo "$S" | grep -q "<loc>https://bottega.example/categoria/cucina</loc>"'
ok "sitemap: è XML ben formato" 'echo "$S" | python3 -c "import sys, xml.dom.minidom; xml.dom.minidom.parseString(sys.stdin.read())" && curl -s -o /dev/null -D - "$U/sitemap.xml" | grep -qi "content-type: application/xml"'
ok "robots: dice dov è la sitemap" 'pagina robots.txt | grep -q "^Sitemap: https://bottega.example/sitemap.xml"'
ok "indirizzo ufficiale assoluto: prodotto, categoria, home" 'pagina cucina/tagliere-in-ulivo | grep -q "rel=\"canonical\" href=\"https://bottega.example/cucina/tagliere-in-ulivo\"" && pagina categoria/cucina | grep -q "rel=\"canonical\" href=\"https://bottega.example/categoria/cucina\"" && pagina "" | grep -q "rel=\"canonical\" href=\"https://bottega.example/\""'

# --- parola dimenticata: una lettera con un collegamento che vale una volta e per mezz'ora
lettera() { python3 -c 'import sys, glob, os, email
ultima = max(glob.glob(sys.argv[1] + "/*"), key=os.path.getmtime)
messaggio = email.message_from_file(open(ultima))
print(messaggio["To"]); print(messaggio.get_payload(decode=True).decode())' "$DIR/posta"; }
lettere() { ls "$DIR/posta" | wc -l; }
scadi() { python3 -c 'import sqlite3, sys
base = sqlite3.connect(sys.argv[1]); base.execute("update psp_once set expires_at = 1"); base.commit()' "$DIR/base.sqlite"; }
ok "recupero: con posta e indirizzo pubblico c è il collegamento" 'pagina admin/entra | grep -q "href=\"admin/recupera\"" && pagina admin/recupera | grep -q "Manda il collegamento"'
ok "recupero: entra l amministratore" '[ "$(entra prova parola-dopo-il-reset)" = "302 $U/admin/ordini" ]'
ok "profilo: indirizzo non valido o parola sbagliata rifiutati" 'invia admin/profilo azione=email email=nonvalido attuale=parola-dopo-il-reset > /dev/null; grep -q "Non è un indirizzo di posta" "$DIR/risposta" && invia admin/profilo azione=email email=prova@example.com attuale=sbagliata > /dev/null; grep -q "La parola attuale non è questa" "$DIR/risposta"'
ok "profilo: indirizzo salvato, in minuscolo" '[ "$(invia admin/profilo azione=email email=Prova@Example.com attuale=parola-dopo-il-reset)" = "302 $U/admin/profilo" ] && pagina admin/profilo | grep -q "value=\"prova@example.com\""'
ok "utenti: l indirizzo di un altro è rifiutato, uno suo accettato" 'invia admin/utenti/2 ruolo=ordini attivo=1 email=prova@example.com > /dev/null; grep -q "già di un altro utente" "$DIR/risposta" && [ "$(invia admin/utenti/2 ruolo=ordini attivo=1 email=magazzino@example.com)" = "302 $U/admin/utenti" ] && pagina admin/utenti/2 | grep -q "value=\"magazzino@example.com\""'
rm -f "$J2"; TOKEN2="$(curl -s -b "$J2" -c "$J2" "$U/admin/entra" | grep -o 'name="token" value="[0-9a-f]*"' | head -1 | cut -d'"' -f4)"
ok "recupero: intanto lo stesso utente è dentro da un altro browser" '[ "$(come "$J2" entra prova parola-dopo-il-reset)" = "302 $U/admin/ordini" ] && [ "$(come "$J2" stato admin/ordini)" = 200 ]'
invia admin/esci > /dev/null; nuovotoken admin/recupera
PRIMA="$(lettere)"
ok "recupero: nome che non c è: stessa risposta, nessuna lettera" '[ "$(invia admin/recupera chi=nessuno)" = "302 $U/admin/entra" ] && pagina admin/entra | grep -q "è partita una lettera" && [ "$(lettere)" = "$PRIMA" ]'
ok "recupero: utente senza indirizzo: stessa risposta, nessuna lettera" '[ "$(invia admin/recupera chi=soccorso)" = "302 $U/admin/entra" ] && pagina admin/entra | grep -q "è partita una lettera" && [ "$(lettere)" = "$PRIMA" ]'
ok "recupero: utente con indirizzo: stessa risposta, e la lettera parte" '[ "$(invia admin/recupera chi=Prova)" = "302 $U/admin/entra" ] && pagina admin/entra | grep -q "è partita una lettera" && [ "$(lettere)" = "$((PRIMA + 1))" ] && [ "$(lettera | head -1)" = "<prova@example.com>" ]'
GETTONE="$(lettera | grep -o "https://bottega.example/admin/reimposta/[0-9a-f]*" | cut -d/ -f6)"
ok "recupero: il token è di 64 cifre e nella base non c è" '[ ${#GETTONE} = 64 ] && ! grep -a -q "$GETTONE" "$DIR"/base.sqlite*'
ok "reimposta: token sbagliato o monco: 404" '[ "$(stato "admin/reimposta/$(echo "$GETTONE" | rev)")" = 404 ] && [ "$(stato admin/reimposta/abc)" = 404 ] && pagina admin/reimposta/abc | grep -q "Chiedine un altro"'
ok "reimposta: token giusto: il modulo, senza provenienza né copia" 'pagina "admin/reimposta/$GETTONE" | grep -q "Scegli una parola nuova" && curl -s -o /dev/null -D - "$U/admin/reimposta/$GETTONE" | tr -d "\r" | grep -qi "^referrer-policy: no-referrer$"'
nuovotoken "admin/reimposta/$GETTONE"
ok "reimposta: parola corta o non ripetuta uguale rifiutate" 'invia "admin/reimposta/$GETTONE" nuova=corta ripeti=corta > /dev/null; grep -q "Almeno 10 caratteri" "$DIR/risposta" && invia "admin/reimposta/$GETTONE" nuova=parola-recuperata-1 ripeti=parola-diversa-22 > /dev/null; grep -q "non sono uguali" "$DIR/risposta"'
ok "reimposta: parola cambiata" '[ "$(invia "admin/reimposta/$GETTONE" nuova=parola-recuperata-1 ripeti=parola-recuperata-1)" = "302 $U/admin/entra" ]'
ok "reimposta: il collegamento vale una volta sola" '[ "$(stato "admin/reimposta/$GETTONE")" = 404 ] && nuovotoken admin/entra && [ "$(invia "admin/reimposta/$GETTONE" nuova=parola-recuperata-2 ripeti=parola-recuperata-2)" = "404 " ]'
ok "reimposta: chi era dentro con la parola di prima è fuori" '[ "$(come "$J2" vai admin/ordini)" = "302 $U/admin/entra" ]'
nuovotoken admin/entra
ok "reimposta: vale la parola nuova, la vecchia no" '[ "$(entra prova parola-dopo-il-reset)" = "401 " ] && [ "$(entra prova parola-recuperata-1)" = "302 $U/admin/ordini" ]'
ok "registro: recupero chiesto e completato, senza il token" 'R="$(pagina "admin/registro?gruppo=recupero")"; echo "$R" | grep -q "<td>prova</td><td>recupero.chiesto</td>" && echo "$R" | grep -q "<td>prova</td><td>recupero.completato</td>" && ! pagina admin/registro | grep -q "$GETTONE"'
rm -f "$J2"; TOKEN2="$(curl -s -b "$J2" -c "$J2" "$U/admin/entra" | grep -o 'name="token" value="[0-9a-f]*"' | head -1 | cut -d'"' -f4)"
ok "profilo: cambiando la parola si resta dentro, gli altri browser escono" '[ "$(come "$J2" entra prova parola-recuperata-1)" = "302 $U/admin/ordini" ] && [ "$(invia admin/profilo attuale=parola-recuperata-1 nuova=parola-dal-profilo ripeti=parola-dal-profilo)" = "302 $U/admin/profilo" ] && [ "$(stato admin/profilo)" = 200 ] && [ "$(come "$J2" vai admin/ordini)" = "302 $U/admin/entra" ]'
ok "recupero: per indirizzo di posta; un collegamento scaduto non vale" '[ "$(invia admin/recupera chi=prova@example.com)" = "302 $U/admin/entra" ] && [ "$(lettere)" = "$((PRIMA + 2))" ] && SECONDO="$(lettera | grep -o "admin/reimposta/[0-9a-f]*")" && [ "$(stato "$SECONDO")" = 200 ] && scadi && [ "$(stato "$SECONDO")" = 404 ]'
ok "recupero: troppe richieste: 429" '[ "$(invia admin/recupera chi=prova)" = "302 $U/admin/entra" ] && [ "$(invia admin/recupera chi=prova | cut -d" " -f1)" = 429 ] && grep -q "Troppe richieste" "$DIR/risposta"'

# --- entrare con un fornitore esterno (OpenID Connect): il fornitore è finto (tools/fornitore_finto.py), il
# giro è quello vero: dal sito al fornitore, dal fornitore al sito col codice, il sito lo cambia col token
# d'identità e lo controlla. Chi arriva deve essere già un utente: lo si trova dall'indirizzo di posta.
ok "fornitore esterno: senza configurazione il pulsante non c è e i due indirizzi nemmeno" '! pagina admin/entra | grep -q "admin/fornitore" && [ "$(stato admin/fornitore)" = 404 ] && [ "$(stato "admin/ritorno?code=x&state=y")" = 404 ]'
ok "avvio: un fornitore senza identificativo e segreto, o non in HTTPS, è rifiutato con una riga sola" '[ "$(rifiuto BOTTEGA_OIDC_ISSUER=https://fornitore.example)" = 2 ] && [ "$(cat "$DIR/rifiuto.txt")" = "bottega: BOTTEGA_OIDC_ISSUER: servono anche BOTTEGA_OIDC_CLIENT e BOTTEGA_OIDC_SECRET" ] && [ "$(rifiuto BOTTEGA_OIDC_ISSUER=http://127.0.0.1.altrove.example BOTTEGA_OIDC_CLIENT=uno BOTTEGA_OIDC_SECRET=due)" = 2 ] && grep -q "un indirizzo https://" "$DIR/rifiuto.txt"'
F="http://127.0.0.1:$((PORTA + 2))"
python3 "$HERE/../../tools/fornitore_finto.py" "$((PORTA + 2))" --client bottega-di-prova --segreto segreto-della-prova > "$DIR/fornitore.txt" 2>&1 &
FORNITORE=$!
for i in 1 2 3 4 5 6 7 8 9 10; do curl -s -o /dev/null "$F/.well-known/openid-configuration" && break; sleep 0.5; done
riavvia BOTTEGA_ADMIN=prova BOTTEGA_ADMIN_PASSWORD=parola-dopo-il-reset PUBBLICO="$U" BOTTEGA_OIDC_ISSUER="$F" BOTTEGA_OIDC_CLIENT=bottega-di-prova BOTTEGA_OIDC_SECRET=segreto-della-prova BOTTEGA_OIDC_NAME="Fornitore di prova"
# parti: dal sito al fornitore (stampa l'indirizzo a cui il sito manda il browser)
parti() { curl -s -o /dev/null -w '%{redirect_url}' -b "$J" -c "$J" "$U/admin/fornitore"; }
# torna INDIRIZZO: dove il fornitore rimanda il browser che gli arriva con quell'indirizzo
torna() { curl -s -o /dev/null -w '%{redirect_url}' "$1"; }
# dal_fornitore POSTA [ALTRO]: il giro intero come quell'utente del fornitore; stampa l'esito del ritorno al sito
dal_fornitore() { torna "$(parti)&come=$1${2:+&$2}" > "$DIR/ritorno"; curl -s -o "$DIR/risposta" -w '%{http_code} %{redirect_url}' -b "$J" -c "$J" "$(cat "$DIR/ritorno")"; }
quanti_utenti() { python3 -c 'import sqlite3, sys
print(sqlite3.connect(sys.argv[1]).execute("select count(*) from utenti").fetchone()[0])' "$DIR/base.sqlite"; }
ok "fornitore esterno: configurato, il pulsante c è, col suo nome" 'pagina admin/entra | grep -q "id=\"entra-fornitore\" href=\"admin/fornitore\">Entra con Fornitore di prova</a>"'
P="$(parti)"
ok "fornitore esterno: la partenza manda dal fornitore, col ritorno a questo sito e la prova PKCE" 'case "$P" in "$F/authorize?"*) true;; *) false;; esac && echo "$P" | grep -q "client_id=bottega-di-prova" && echo "$P" | grep -q "redirect_uri=http%3A%2F%2F127.0.0.1%3A$PORTA%2Fadmin%2Fritorno" && echo "$P" | grep -q "code_challenge_method=S256" && echo "$P" | grep -q "response_type=code"'
ok "fornitore esterno: un utente della bottega entra, e arriva alla pagina del suo ruolo" '[ "$(dal_fornitore magazzino@example.com)" = "302 $U/admin/ordini" ] && [ "$(stato admin/ordini)" = 200 ] && pagina admin/profilo | grep -q "magazzino"'
nuovotoken admin/profilo; invia admin/esci > /dev/null
ok "fornitore esterno: lo stesso ritorno una seconda volta non vale" '[ "$(curl -s -o "$DIR/risposta" -w "%{http_code}" -b "$J" -c "$J" "$(cat "$DIR/ritorno")")" = 401 ] && grep -q "ingresso con Fornitore di prova non è riuscito" "$DIR/risposta" && [ "$(vai admin/ordini)" = "302 $U/admin/entra" ]'
PRIMA="$(quanti_utenti)"
ok "fornitore esterno: chi non è un utente della bottega non entra, e non nasce" '[ "$(dal_fornitore sconosciuta@example.com)" = "401 " ] && [ "$(vai admin/ordini)" = "302 $U/admin/entra" ] && [ "$(quanti_utenti)" = "$PRIMA" ]'
ok "fornitore esterno: un indirizzo che il fornitore non ha verificato non basta" '[ "$(dal_fornitore magazzino@example.com verificato=no)" = "401 " ] && [ "$(vai admin/ordini)" = "302 $U/admin/entra" ]'
ok "fornitore esterno: chi dice di no al fornitore torna alla pagina d accesso, fuori" '[ "$(dal_fornitore magazzino@example.com rifiuta=1)" = "401 " ] && grep -q "error=access_denied" "$DIR/ritorno" && grep -q "non è riuscito" "$DIR/risposta"'
ok "fornitore esterno: il ritorno vale solo nel browser da cui si è partiti" 'torna "$(parti)&come=magazzino@example.com" > "$DIR/ritorno"; rm -f "$J2"; [ "$(curl -s -o /dev/null -w "%{http_code}" -b "$J2" -c "$J2" "$(cat "$DIR/ritorno")")" = 401 ] && [ "$(curl -s -o /dev/null -w "%{http_code}" -b "$J" -c "$J" "$(cat "$DIR/ritorno")")" = 302 ]'
nuovotoken admin/profilo; invia admin/esci > /dev/null
ok "fornitore esterno: a un amministratore si chiede comunque il secondo fattore, e fino al codice non è dentro" '[ "$(dal_fornitore prova@example.com)" = "302 $U/admin/codice" ] && [ "$(vai admin/ordini)" = "302 $U/admin/entra" ] && [ "$(dal_fornitore prova@example.com)" = "302 $U/admin/codice" ] && nuovotoken admin/codice && [ "$(invia admin/codice codice="$(codice prova)")" = "302 $U/admin/ordini" ] && [ "$(stato admin/utenti)" = 200 ]'
da_fuori() { python3 -c 'import sqlite3, sys
print(sqlite3.connect(sys.argv[1]).execute("select count(*) from registro where azione = ? and utente_nome = ? and dettaglio = ?", ("accesso.riuscito", sys.argv[2], "da " + sys.argv[3])).fetchone()[0])' "$DIR/base.sqlite" "$1" "$F"; }
ok "registro: ingressi e rifiuti da fuori, col motivo (che a chi entrava non si è detto); la provenienza resta anche per chi è passato dal codice del secondo fattore" '[ "$(da_fuori prova)" = 1 ] && [ "$(da_fuori magazzino)" -ge 1 ] && R="$(pagina "admin/registro?gruppo=accesso")"; echo "$R" | grep -q "da $F" && echo "$R" | grep -q "sconosciuta@example.com" && echo "$R" | grep -q "dal fornitore: nessun utente del sito" && echo "$R" | grep -q "dal fornitore: il fornitore non ha dato un codice" && ! grep -q "nessun utente del sito" "$DIR/risposta"'
kill $FORNITORE 2>/dev/null; wait $FORNITORE 2>/dev/null; FORNITORE=""
# il fornitore è spento: un programma appena partito (che non ne ha ancora letto il documento) non può mandare da lui
riavvia BOTTEGA_ADMIN=prova BOTTEGA_ADMIN_PASSWORD=parola-dopo-il-reset PUBBLICO="$U" BOTTEGA_OIDC_ISSUER="$F" BOTTEGA_OIDC_CLIENT=bottega-di-prova BOTTEGA_OIDC_SECRET=segreto-della-prova BOTTEGA_OIDC_NAME="Fornitore di prova"
ok "fornitore esterno: se non risponde la pagina d accesso lo dice (502), e con nome e parola si entra lo stesso" '[ "$(curl -s -o "$DIR/risposta" -w "%{http_code}" -b "$J" -c "$J" "$U/admin/fornitore")" = 502 ] && grep -q "Fornitore di prova non risponde" "$DIR/risposta" && grep -q "name=\"parola\"" "$DIR/risposta" && nuovotoken admin/entra && [ "$(entra prova parola-dal-profilo)" = "302 $U/admin/ordini" ]'

fi

# ---- le migrazioni (cartella migrazioni/, dichiarata in context.xml): lo stato della base, senza toccarla
ok "migrazioni: la base ha gli undici file della cartella (nove SQL, due .psp) e i tre passi compilati del motore (le tabelle dei token, dei valori monouso e del secondo fattore), e il comando che lo dice esce con 0" 'S="$("$BOTTEGA" --root="$HERE/www" --views="$HERE/views" --context="$HERE/context.xml" --port="$((PORTA + 1))" --db=bottega="$DIR/base.sqlite" --migrate-status)" && [ "$(echo "$S" | grep -c "^bottega: 0[01][0-9]_.*\.\(sql\|psp\): applicata (20")" = 11 ] && [ "$(echo "$S" | wc -l)" = 14 ] && echo "$S" | grep -q "^bottega: 013 secondo fattore: applicata (20" && echo "$S" | grep -q "^bottega: 011 token: applicata (20" && echo "$S" | grep -q "^bottega: 012 monouso: applicata (20" && echo "$S" | grep -q "^bottega: 009_dati_dimostrativi.psp: applicata"'
# ---- le regole <protect> valgono anche per i file e le pagine della radice: una copia del sito con una
# cartella riservati/ e una regola in più nel file del sito, su una base nuova
cp -r "$HERE/www" "$DIR/radice"; mkdir -p "$DIR/radice/riservati/sotto"
echo "nota riservata" > "$DIR/radice/riservati/nota.txt"; printf '%s\n' "<% Response.Write('pagina riservata'); %>" > "$DIR/radice/riservati/pagina.psp"
printf '%s\n' "<% Response.Write('indice riservato'); %>" > "$DIR/radice/riservati/sotto/index.psp"
sed -e 's|<migrations db="bottega" path="migrazioni"/>|<migrations db="bottega" path="'"$HERE"'/migrazioni"/><protect path="/riservati" login="/admin/entra"/>|' "$HERE/context.xml" > "$DIR/cancello.xml"
BOTTEGA_ADMIN=prova BOTTEGA_ADMIN_PASSWORD=parola-solo-per-la-prova "$BOTTEGA" --root="$DIR/radice" --views="$HERE/views" --context="$DIR/cancello.xml" --port="$((PORTA + 1))" --db=bottega="$DIR/cancello.sqlite" --quiet &
CANCELLO=$!; V="http://127.0.0.1:$((PORTA + 1))"; JC="$DIR/biscotti-cancello"
for i in 1 2 3 4 5 6 7 8 9 10; do curl -s -o /dev/null "$V/stile.css" && break; sleep 0.5; done
fuori() { curl -s --path-as-is -o "$DIR/cancello.txt" -w '%{http_code} %{redirect_url}' -b "$JC" -c "$JC" "$V$1"; }
ok "regole: un file, una pagina e l indice di una cartella della radice sotto una regola non escono a chi non è entrato (rimando all accesso; 401 a chi parla JSON)" '[ "$(fuori /riservati/nota.txt)" = "302 $V/admin/entra" ] && [ "$(fuori /riservati/pagina.psp)" = "302 $V/admin/entra" ] && [ "$(fuori /riservati/sotto/)" = "302 $V/admin/entra" ] && ! grep -q "riservat" "$DIR/cancello.txt" && [ "$(curl -s -o /dev/null -w "%{http_code}" -H "Accept: application/json" "$V/riservati/nota.txt")" = 401 ] && [ "$(curl -s -o /dev/null -w "%{http_code}" -X POST "$V/riservati/nota.txt")" != 405 ]'
ok "regole: lo stesso file chiesto scrivendo l indirizzo in altri modi non esce" 'for indirizzo in //riservati/nota.txt /riservati//nota.txt /riservati%2Fnota.txt /%72iservati/nota.txt /altro/../riservati/nota.txt /riservati/./nota.txt /riservati/sotto/index.psp "/riservati/nota.txt?x=1" /RISERVATI/nota.txt; do fuori "$indirizzo" > /dev/null; if grep -q "riservat" "$DIR/cancello.txt"; then echo "     esce: $indirizzo"; false; fi || exit 1; done'
ok "regole: ciò che è fuori dalla regola esce come sempre" '[ "$(fuori /stile.css)" = "200 " ] && [ "$(fuori /)" = "200 " ]'
TC="$(curl -s -b "$JC" -c "$JC" "$V/admin/entra" | grep -o 'name="token" value="[0-9a-f]*"' | head -1 | cut -d'"' -f4)"
curl -s -o /dev/null -b "$JC" -c "$JC" --data-urlencode "token=$TC" --data-urlencode nome=prova --data-urlencode parola=parola-solo-per-la-prova "$V/admin/entra"
ok "regole: l amministratore che ha dato la parola ma non ha ancora attivato il secondo fattore non riceve nulla" '[ "$(fuori /riservati/nota.txt)" = "302 $V/admin/entra" ] && [ "$(fuori /riservati/pagina.psp)" = "302 $V/admin/entra" ] && ! grep -q "riservat" "$DIR/cancello.txt"'
curl -s -o /dev/null -b "$JC" -c "$JC" "$V/admin/attiva"
curl -s -o /dev/null -b "$JC" -c "$JC" --data-urlencode "token=$TC" --data-urlencode codice="$(python3 "$HERE/../../tools/codice.py" "$DIR/cancello.sqlite" prova)" "$V/admin/attiva"
ok "regole: chi è entrato riceve il file, la pagina e l indice" '[ "$(fuori /riservati/nota.txt)" = "200 " ] && grep -qx "nota riservata" "$DIR/cancello.txt" && [ "$(fuori /riservati/pagina.psp)" = "200 " ] && grep -q "^pagina riservata" "$DIR/cancello.txt" && [ "$(fuori /riservati/sotto/)" = "200 " ] && grep -q "^indice riservato" "$DIR/cancello.txt"'
kill -TERM $CANCELLO 2>/dev/null; wait $CANCELLO 2>/dev/null

# ---- l'API REST dei prodotti (/api/prodotti): JSON, senza sessione; per scrivere un token personale,
# che un utente dell'area riservata crea dal suo profilo. Il server riparte su una base nuova, con
# l'amministratore della prova.
kill -TERM $SERVER 2>/dev/null; wait $SERVER 2>/dev/null
BOTTEGA_ADMIN=prova BOTTEGA_ADMIN_PASSWORD=parola-solo-per-la-prova "$BOTTEGA" --root="$HERE/www" --views="$HERE/views" --context="$HERE/context.xml" --port="$PORTA" --db=bottega="$DIR/api.sqlite" --uploads="$DIR/caricati" --quiet &
SERVER=$!
for i in 1 2 3 4 5 6 7 8 9 10; do curl -s -o /dev/null "$U/stile.css" && break; sleep 0.5; done
BASE_PROVA="$DIR/api.sqlite"
rm -f "$J" "$J2"; nuovotoken admin/entra; entra prova parola-solo-per-la-prova > /dev/null; nuovotoken admin/profilo
# il token appena creato, dalla pagina che lo mostra (una volta sola)
# (dopo il rimando: la pagina del profilo lo mostra una volta, e ricaricata non più)
gettone() { curl -s -b "$J" -c "$J" "$U/admin/profilo" | sed -n 's/.*<code id="token-nuovo">\(psp_[0-9a-f_]*\)<\/code>.*/\1/p'; }
ok "token: senza nome, o con un ambito inventato, rifiutato" 'invia admin/profilo/token nome= ambito=scrittura giorni=30 > /dev/null; grep -q "Dai un nome al token" "$DIR/risposta" && invia admin/profilo/token nome=Gestionale ambito=tutto giorni=30 > /dev/null; grep -q "Scegli che cosa" "$DIR/risposta" && [ -z "$(gettone)" ] && ! pagina admin/profilo | grep -q "<td>Gestionale</td>"'
ESITO="$(invia admin/profilo/token nome=Gestionale ambito=scrittura giorni=30)"; SCRIVE="$(gettone)"
invia admin/profilo/token nome="Sito vetrina" ambito=lettura giorni=0 > /dev/null; LEGGE="$(gettone)"
ok "token: creato, mostrato una volta sola dopo il rimando (psp_…, 69 caratteri; ricaricando non c è più); poi in tabella col nome e ciò che può, e nella base c è solo l impronta" '[ "$ESITO" = "302 $U/admin/profilo" ] && [ -z "$(gettone)" ] && [ "${#SCRIVE}" = 69 ] && [ "${#LEGGE}" = 69 ] && [ "$SCRIVE" != "$LEGGE" ] && P="$(pagina admin/profilo)" && echo "$P" | grep -q "<td>Gestionale</td><td>lettura scrittura</td>" && echo "$P" | grep -q "<td>Sito vetrina</td><td>lettura</td>.*<td>mai</td><td>mai</td>" && ! echo "$P" | grep -q "${SCRIVE:21}" && ! grep -a -q "${SCRIVE:21}" "$DIR/api.sqlite"'
K="Authorization: Bearer $SCRIVE"; JS="Content-Type: application/json"
# lo stesso token con l'ultima cifra cambiata (in una diversa di sicuro: 0 diventa 1, le altre 0)
if [ "${SCRIVE: -1}" = 0 ]; then STORPIATO="${SCRIVE%?}1"; else STORPIATO="${SCRIVE%?}0"; fi
api() { curl -s -w ' %{http_code}' "$@"; }
ok "api: l elenco a pagine di 20, e la scheda di un prodotto" 'curl -s "$U/api/prodotti?pagina=2" | grep -q "\"page\":2,\"pageSize\":20,\"total\":[0-9]*,\"pages\":[0-9]*}$" && [ "$(curl -s "$U/api/prodotti" | conta "\"Id\":")" = 20 ] && curl -s "$U/api/prodotti/1" | grep -q "^{\"Categoria\":\"[^\"]*\",\"CategoriaId\":[0-9]*,.*\"Id\":1,.*\"Prezzo\":[0-9]*,"'
ok "api: gli errori sono JSON (404, 400 per un numero che non lo è, 405, e il 404 centrale a chi lo chiede)" '[ "$(api "$U/api/prodotti/99999")" = "{\"status\":404,\"title\":\"Not Found\",\"detail\":\"Nessun prodotto col numero 99999.\"} 404" ] && api "$U/api/prodotti/abc" | grep -q "\"status\":400,.* 400$" && api -X PATCH -H "$K" -H "$JS" -d "{}" "$U/api/prodotti/1" | grep -q "\"status\":405,.* 405$" && api -H "Accept: application/json" "$U/api/prodotti/1/altro" | grep -q "^{\"status\":404,.* 404$"'
ok "api: scrivere senza token, con uno inventato, o con la sessione del browser: 401 con WWW-Authenticate, e nulla è scritto" 'curl -s -D - -H "$JS" -d "{\"nome\":\"x\",\"prezzo\":100,\"categoriaId\":1}" "$U/api/prodotti" | tr -d "\r" | grep -c -x -e "HTTP/1.1 401 Unauthorized" -e "WWW-Authenticate: Bearer" | grep -qx 2 && api -H "Authorization: Bearer psp_0123456789abcdef_$(printf "%048d" 0)" -X DELETE "$U/api/prodotti/1" | grep -q " 401$" && api -H "Authorization: Bearer $STORPIATO" -X DELETE "$U/api/prodotti/1" | grep -q " 401$" && api -b "$J" -X DELETE "$U/api/prodotti/1" | grep -q " 401$" && [ "$(curl -s -o /dev/null -w "%{http_code}" "$U/api/prodotti/1")" = 200 ]'
ok "api: un token di sola lettura non scrive: 403, col motivo in JSON" 'api -H "Authorization: Bearer $LEGGE" -X DELETE "$U/api/prodotti/1" | grep -q "\"status\":403,.*ambito.* 403$" && [ "$(curl -s -o /dev/null -w "%{http_code}" "$U/api/prodotti/1")" = 200 ]'
ok "api: un corpo da modulo è rifiutato (415), dati che non vanno 422, un tipo sbagliato 400" 'api -H "$K" -d "nome=x" "$U/api/prodotti" | grep -q " 415$" && [ "$(api -H "$K" -H "$JS" -d "{\"nome\":\"Lampada di prova\",\"prezzo\":0,\"categoriaId\":1}" "$U/api/prodotti")" = "{\"status\":422,\"title\":\"Unprocessable Content\",\"detail\":\"Il prezzo è in centesimi, maggiore di zero.\"} 422" ] && api -H "$K" -H "$JS" -d "{\"nome\":\"x\",\"prezzo\":100,\"categoriaId\":999}" "$U/api/prodotti" | grep -q "La categoria 999 non esiste.* 422$" && api -H "$K" -H "$JS" -d "{\"nome\":\"x\",\"prezzo\":\"caro\",\"categoriaId\":1}" "$U/api/prodotti" | grep -q "«Prezzo» non è un numero intero.* 400$"'
NATO="$(curl -s -D - -H "$K" -H "$JS" -d '{"nome":"Lampada di prova","descrizione":"Da tavolo","prezzo":1990,"categoriaId":1,"giacenza":4,"pesoG":800}' "$U/api/prodotti" | tr -d '\r')"
NUMERO="$(echo "$NATO" | grep -i '^Location: /api/prodotti/' | grep -o '[0-9]*$')"
ok "api: creare dà 201 con l indirizzo; nasce fuori vendita: lo vede chi porta un token, il negozio no" 'echo "$NATO" | grep -q "^HTTP/1.1 201 Created" && [ -n "$NUMERO" ] && echo "$NATO" | grep -q "\"Id\":$NUMERO,\"Indirizzo\":\"cucina/lampada-di-prova\",\"InOfferta\":false,\"InVendita\":false,\"Nome\":\"Lampada di prova\"" && [ "$(curl -s -o /dev/null -w "%{http_code}" "$U/api/prodotti/$NUMERO")" = 404 ] && [ "$(curl -s -o /dev/null -w "%{http_code}" -H "$K" "$U/api/prodotti/$NUMERO")" = 200 ] && [ "$(stato cucina/lampada-di-prova)" = 404 ]'
ok "api: PUT lo riscrive e lo mette in vendita: ora c è anche nel negozio" 'api -X PUT -H "$K" -H "$JS" -d "{\"nome\":\"Lampada cambiata\",\"prezzo\":2150,\"categoriaId\":1,\"giacenza\":4,\"colore\":\"#AA3300\",\"inVendita\":true}" "$U/api/prodotti/$NUMERO" | grep -q "\"Colore\":\"#aa3300\".*\"InVendita\":true,\"Nome\":\"Lampada cambiata\".*\"Prezzo\":2150,.* 200$" && [ "$(curl -s -o /dev/null -w "%{http_code}" "$U/api/prodotti/$NUMERO")" = 200 ] && pagina cucina/lampada-di-prova | grep -q "Lampada cambiata"'
ok "api: DELETE lo toglie dalla vendita (204), e un numero che non c è dà 404" '[ "$(curl -s -o /dev/null -w "%{http_code}" -X DELETE -H "$K" "$U/api/prodotti/$NUMERO")" = 204 ] && [ "$(curl -s -o /dev/null -w "%{http_code}" "$U/api/prodotti/$NUMERO")" = 404 ] && [ "$(stato cucina/lampada-di-prova)" = 404 ] && [ "$(curl -s -o /dev/null -w "%{http_code}" -X DELETE -H "$K" "$U/api/prodotti/99999")" = 404 ]'
ok "registro: le scritture dall API, a nome di chi ha il token e con l identificativo del token (mai il segreto)" 'R="$(pagina "admin/registro?gruppo=prodotto")"; echo "$R" | grep -q "<td>prova</td><td>prodotto.creato</td><td>Lampada di prova</td><td>numero $NUMERO, dall’API, token ${SCRIVE:4:16}</td>" && echo "$R" | grep -q "<td>prodotto.modificato</td><td>Lampada cambiata</td>" && echo "$R" | grep -q "<td>prodotto.fuori-vendita</td><td>Lampada cambiata</td>" && pagina "admin/registro?gruppo=token" | grep -q "<td>prova</td><td>token.creato</td><td>Gestionale</td><td>ambiti: lettura scrittura</td>" && ! pagina admin/registro | grep -q "${SCRIVE:21}"'
# un secondo utente, col ruolo che cambia il catalogo: il suo token scrive finché il ruolo resta
invia admin/utenti/nuovo nome=Magazzino ruolo=catalogo parola=parola-del-magazzino > /dev/null
TOKEN2="$(curl -s -b "$J2" -c "$J2" "$U/admin/entra" | grep -o 'name="token" value="[0-9a-f]*"' | head -1 | cut -d'"' -f4)"
come "$J2" entra magazzino parola-del-magazzino > /dev/null
TOKEN2="$(curl -s -b "$J2" -c "$J2" "$U/admin/profilo" | grep -o 'name="token" value="[0-9a-f]*"' | head -1 | cut -d'"' -f4)"
come "$J2" invia admin/profilo/token nome=Palmare ambito=scrittura giorni=7 > /dev/null; PALMARE="$(come "$J2" gettone)"
ok "ruoli: il token di chi cambia il catalogo scrive; tolto il ruolo, dalla richiesta dopo è 403, e un token che scrive non lo ottiene più" 'api -H "Authorization: Bearer $PALMARE" -X DELETE "$U/api/prodotti/99999" | grep -q " 404$" && [ "$(invia admin/utenti/2 ruolo=ordini attivo=1)" = "302 $U/admin/utenti" ] && api -H "Authorization: Bearer $PALMARE" -X DELETE "$U/api/prodotti/99999" | grep -q "\"status\":403,.* 403$" && come "$J2" invia admin/profilo/token nome=Altro ambito=scrittura giorni=7 > /dev/null; grep -q "può solo leggere" "$DIR/risposta" && [ -z "$(come "$J2" gettone)" ]'
ok "token: ognuno vede e revoca solo i suoi" '! pagina admin/profilo | grep -q "<td>Palmare</td>" && come "$J2" pagina admin/profilo | grep -q "<td>Palmare</td>" && [ "$(invia admin/profilo/token/revoca id="${PALMARE:4:16}")" = "302 $U/admin/profilo" ] && pagina admin/profilo | grep -q "non c’è più" && come "$J2" pagina admin/profilo | grep -q "<td>Palmare</td>"'
ok "token: revocato, non vale più dalla richiesta dopo (il prodotto fuori vendita torna a non esistere per lui)" '[ "$(curl -s -o /dev/null -w "%{http_code}" -H "Authorization: Bearer $LEGGE" "$U/api/prodotti/$NUMERO")" = 200 ] && [ "$(invia admin/profilo/token/revoca id="${LEGGE:4:16}")" = "302 $U/admin/profilo" ] && [ "$(curl -s -o /dev/null -w "%{http_code}" -H "Authorization: Bearer $LEGGE" "$U/api/prodotti/$NUMERO")" = 404 ] && ! pagina admin/profilo | grep -q "<td>Sito vetrina</td>" && pagina "admin/registro?gruppo=token" | grep -q "<td>prova</td><td>token.revocato</td><td>${LEGGE:4:16}</td>"'
ok "token: cambiata la parola d ordine, i token di quell utente cadono; la sua sessione resta" '[ "$(invia admin/profilo attuale=parola-solo-per-la-prova nuova=parola-nuova-della-prova ripeti=parola-nuova-della-prova)" = "302 $U/admin/profilo" ] && [ "$(stato admin/ordini)" = 200 ] && api -H "$K" -X DELETE "$U/api/prodotti/1" | grep -q " 401$" && [ "$(curl -s -o /dev/null -w "%{http_code}" "$U/api/prodotti/1")" = 200 ]'
ok "api: da un browser di un altro sito si può solo leggere (CORS)" 'curl -s -o /dev/null -D - -X OPTIONS -H "Origin: https://altro.example.it" -H "Access-Control-Request-Method: GET" "$U/api/prodotti" | tr -d "\r" | grep -c -x -e "HTTP/1.1 204 No Content" -e "Access-Control-Allow-Origin: \*" -e "Access-Control-Allow-Methods: GET" | grep -qx 3'
# per ultimo: dopo, da questo indirizzo i token non si guardano più per cinque minuti
ok "api: troppi token sbagliati dallo stesso indirizzo: 429 con Retry-After, anche per uno giusto; leggere senza token resta libero" 'nuovotoken admin/profilo; invia admin/profilo/token nome=Ultimo ambito=scrittura giorni=1 > /dev/null; ULTIMO="$(gettone)"; [ "${#ULTIMO}" = 69 ] && api -H "Authorization: Bearer $ULTIMO" -X DELETE "$U/api/prodotti/99999" | grep -q " 404$" && for n in $(seq 1 25); do curl -s -o /dev/null -H "Authorization: Bearer psp_0123456789abcdef_$(printf "%048d" "$n")" -X DELETE "$U/api/prodotti/99999"; done; curl -s -D - -o /dev/null -H "Authorization: Bearer $ULTIMO" -X DELETE "$U/api/prodotti/99999" | tr -d "\r" | grep -c -e "^HTTP/1.1 429 " -e "^Retry-After: [0-9]" | grep -qx 2 && [ "$(curl -s -o /dev/null -w "%{http_code}" "$U/api/prodotti/1")" = 200 ]'

# --- posta attraverso un relay col TLS e l'ingresso (come un fornitore di posta): la conferma dell'ordine
# arriva sotto TLS a nome dell'utente del relay; con la parola sbagliata l'ordine si fa lo stesso e il
# registro dice perché la lettera non è partita. Un'altra bottega, su un'altra porta e un'altra base.
CERTIFICATI_POSTA="${MAILKIT_SRC:-${PSP_TOOLS:-$HOME/.cache/psp}/mailkit}/src/test/tls"
PORTA_RELAY=$((PORTA + 3))
U="http://127.0.0.1:$((PORTA + 2))"; J="$DIR/biscotti-posta"
python3 "$HERE/../../tools/relay_finto.py" "$PORTA_RELAY" "$DIR/relay" --tls="$CERTIFICATI_POSTA/server.pem,$CERTIFICATI_POSTA/server.key" --auth=ordini@example.com:parola-del-relay &
RELAY_POSTA=$!
# ordine_via_relay PAROLA: avvia la bottega con quella parola per il relay, fa un ordine, la ferma; in ESITO la risposta
ordine_via_relay() {
  printf '%s\n' "$1" > "$DIR/posta.parola"; chmod 600 "$DIR/posta.parola"
  rm -f "$J" "$DIR"/posta.sqlite*
  "$BOTTEGA" --root="$HERE/www" --views="$HERE/views" --context="$HERE/context.xml" --port="$((PORTA + 2))" --db=bottega="$DIR/posta.sqlite" --mail="smtps://ordini@example.com@localhost:$PORTA_RELAY" --mail-ca="$CERTIFICATI_POSTA/ca.pem" --mail-password-file="$DIR/posta.parola" --mail-from=ordini@example.com --uploads="$DIR/caricati" > "$DIR/posta-uscita.txt" 2>&1 &
  SERVER_POSTA=$!
  for i in 1 2 3 4 5 6 7 8 9 10 11 12 13 14 15 16 17 18 19 20; do curl -s -o /dev/null "$U/stile.css" && break; sleep 0.5; done
  TOKEN="$(pagina cucina/tagliere-in-ulivo | grep -o 'name="token" value="[0-9a-f]*"' | head -1 | cut -d'"' -f4)"
  invia carrello azione=aggiungi id=2 quanti=1 > /dev/null
  invia checkout nome=Anna cognome=Rossi email=anna@example.com indirizzo="Via Roma 1" cap=20100 citta=Milano provincia=mi paese=IT > /dev/null
  ESITO="$(invia conferma sped=standard modo=contrassegno)"
  kill -TERM $SERVER_POSTA 2>/dev/null; wait $SERVER_POSTA 2>/dev/null; SERVER_POSTA=""
}
ordine_via_relay parola-del-relay
ok "posta via relay col TLS: l ordine è creato" 'echo "$ESITO" | grep -q "^302 $U/grazie/BT"'
ok "posta via relay col TLS: la conferma arriva sotto TLS, a nome dell utente del relay" '[ "$(ls "$DIR/relay" | wc -l)" = 1 ] && grep -q "^X-Envelope-Tls: TLSv1" "$DIR/relay/001.eml" && grep -q "^X-Envelope-User: ordini@example.com" "$DIR/relay/001.eml" && grep -q "^X-Envelope-To: anna@example.com" "$DIR/relay/001.eml" && grep -q "^To: <anna@example.com>" "$DIR/relay/001.eml"'
ordine_via_relay parola-sbagliata
ok "posta via relay, parola sbagliata: l ordine si fa lo stesso, la lettera no, e il registro dice perché (senza la parola)" 'echo "$ESITO" | grep -q "^302 $U/grazie/BT" && [ "$(ls "$DIR/relay" | wc -l)" = 1 ] && grep -q "posta, localhost:$PORTA_RELAY: utente o parola d.ordine rifiutati: risposta 535" "$DIR/posta-uscita.txt" && ! grep -q "parola-sbagliata" "$DIR/posta-uscita.txt"'
kill $RELAY_POSTA 2>/dev/null; RELAY_POSTA=""

if [ $ERRORI = 0 ]; then echo "TUTTO OK"; else echo "$ERRORI ERRORI"; fi
exit $ERRORI
