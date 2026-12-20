#!/usr/bin/env python3
"""Prove sul protocollo HTTP del server per Blaise, fatte a mano su una connessione: ciò che curl
non sa mandare (richieste malformate, in pezzi, in fila). Uso: protocollo.py PORTA.
Una riga per prova; esce con il numero di quelle fallite."""
import socket
import sys
import time

PORTA = int(sys.argv[1])
falliti = 0


def manda(pezzi, attesa=0.0, tempo=5.0):
    """Manda i pezzi uno dopo l'altro e legge finché il server chiude o tace. Dà (testo, chiuso)."""
    with socket.create_connection(("127.0.0.1", PORTA), timeout=tempo) as connessione:
        for numero, pezzo in enumerate(pezzi):
            if numero:
                time.sleep(attesa)
            connessione.sendall(pezzo)
        ricevuto, chiuso = b"", False
        connessione.settimeout(0.7)
        try:
            while True:
                parte = connessione.recv(65536)
                if not parte:
                    chiuso = True
                    break
                ricevuto += parte
        except socket.timeout:
            pass
        except ConnectionResetError:
            # il server ha chiuso mentre stavamo ancora mandando: la risposta può essersi persa
            chiuso = True
        return ricevuto.decode("utf-8", "replace"), chiuso


def prova(nome, riuscita, dettaglio=""):
    global falliti
    if riuscita:
        print("ok   " + nome)
    else:
        falliti += 1
        print("FAIL " + nome + (": " + repr(dettaglio[:300]) if dettaglio else ""))


testo, chiuso = manda([b"GET /stile.css HTTP/1.0\r\n\r\n"])
prova("HTTP/1.0 senza Connection: risposta e chiusura",
      testo.startswith("HTTP/1.1 200 ") and "Connection: close" in testo and chiuso, testo)

testo, chiuso = manda([b"GET /stile.css HTTP/1.1\r\nHost: x\r\n\r\n"])
prova("HTTP/1.1: la connessione resta aperta", "Connection: keep-alive" in testo and not chiuso, testo)

testo, chiuso = manda([b"GET /stile.css HTTP/1.1\r\nHost: x\r\nConnection: close\r\n\r\n"])
prova("Connection: close è rispettato", "Connection: close" in testo and chiuso, testo)

testo, chiuso = manda([b"GET /prove/vars.psp?a=1 HTTP/1.1\r\nHost: x\r\n\r\nGET /prove/vars.psp?a=2 HTTP/1.1\r\nHost: x\r\n\r\n"])
prova("due richieste in fila in un solo invio: due risposte, in ordine",
      testo.count("HTTP/1.1 200 ") == 2 and testo.find("|a=1|") < testo.find("|a=2|") and "|a=1|" in testo, testo)

corpo = b"b=valore+del+modulo"
testa = b"POST /prove/vars.psp?a=q HTTP/1.1\r\nHost: x\r\nContent-Type: application/x-www-form-urlencoded\r\n" \
    b"Cookie: c=biscotto\r\nContent-Length: " + str(len(corpo)).encode() + b"\r\n\r\n"
testo, chiuso = manda([testa[:20], testa[20:], corpo[:5], corpo[5:]], attesa=0.15)
prova("modulo inviato in quattro pezzi: metodo, query, campo e cookie arrivano alla pagina",
      "POST|/prove/vars.psp|a=q|" in testo and testo.rstrip().endswith("|q|valore del modulo|biscotto"), testo)

testo, chiuso = manda([testa + corpo + b"GET /stile.css HTTP/1.1\r\nHost: x\r\n\r\n"])
prova("dopo un corpo la richiesta seguente è letta dal punto giusto",
      testo.count("HTTP/1.1 200 ") == 2 and "text/css" in testo, testo)

testo, chiuso = manda([b"HEAD /stile.css HTTP/1.1\r\nHost: x\r\n\r\n"])
prova("HEAD: lunghezza vera, nessun corpo",
      "Content-Length: " in testo and "Content-Length: 0" not in testo and testo.endswith("\r\n\r\n"), testo)

for nome, richiesta, atteso in [
    ("riga di richiesta senza senso", b"ciao\r\n\r\n", "400"),
    ("versione sconosciuta", b"GET / HTTP/3.0\r\n\r\n", "505"),
    ("intestazione con uno spazio nel nome", b"GET / HTTP/1.1\r\nHost : x\r\n\r\n", "400"),
    ("due lunghezze diverse", b"POST / HTTP/1.1\r\nContent-Length: 1\r\nContent-Length: 2\r\n\r\nab", "400"),
    ("Transfer-Encoding", b"POST / HTTP/1.1\r\nTransfer-Encoding: chunked\r\n\r\n0\r\n\r\n", "501"),
    ("corpo dichiarato oltre il limite", b"POST /prove/vars.psp HTTP/1.1\r\nContent-Length: 99999999\r\n\r\n", "413"),
    ("indirizzo troppo lungo", b"GET /" + b"a" * 9000 + b" HTTP/1.1\r\n\r\n", "414"),
]:
    testo, chiuso = manda([richiesta])
    prova("rifiutata con %s e chiusa: %s" % (atteso, nome), testo.startswith("HTTP/1.1 " + atteso + " ") and chiuso, testo)

testo, chiuso = manda([b"POST /prove/vars.psp HTTP/1.1\r\nContent-Length: 50\r\n\r\npoco"], tempo=5.0)
prova("corpo più corto del dichiarato: nessuna risposta inventata", "200" not in testo.split("\r\n")[0], testo)

# Un rifiuto si deve poter leggere anche se il cliente sta ancora mandando: il server chiude la scrittura,
# butta ciò che arriva e chiude dopo (al più 2 secondi, al più il doppio di --max-request).
buone = 0
for giro in range(20):
    testo, chiuso = manda([b"GET / HTTP/1.1\r\n" + b"X-Lunga: " + b"a" * 70000 + b"\r\n\r\n"])
    if chiuso and testo.startswith("HTTP/1.1 431 "):
        buone += 1
prova("intestazioni oltre 64 KB: il 431 si legge, venti volte su venti (%d)" % buone, buone == 20, testo)

buone = 0
for giro in range(20):
    testo, chiuso = manda([b"POST /prove/vars.psp HTTP/1.1\r\nHost: x\r\nContent-Length: 1200000\r\n\r\n" + b"a" * 1200000])
    if chiuso and testo.startswith("HTTP/1.1 413 "):
        buone += 1
prova("corpo oltre --max-request mandato tutto: il 413 si legge, venti volte su venti (%d)" % buone, buone == 20, testo)


def dopo_il_rifiuto(pezzo, pausa, quanti):
    """Dopo una richiesta rifiutata continua a mandare; dà (risposta, secondi fino alla chiusura)."""
    inizio = time.time()
    with socket.create_connection(("127.0.0.1", PORTA), timeout=10.0) as connessione:
        connessione.sendall(b"GET / HTTP/9.9\r\n\r\n")
        risposta = connessione.recv(65536)
        try:
            for numero in range(quanti):
                connessione.sendall(pezzo)
                if pausa:
                    time.sleep(pausa)
        except (BrokenPipeError, ConnectionResetError):
            pass
        return risposta.decode("utf-8", "replace"), time.time() - inizio


testo, durata = dopo_il_rifiuto(b"x", 0.1, 80)
prova("dopo un rifiuto chi continua a mandare piano è chiuso entro il tempo (%.1f s)" % durata,
      testo.startswith("HTTP/1.1 505 ") and 1.5 < durata < 4.0, testo)
testo, durata = dopo_il_rifiuto(b"x" * 65536, 0, 200)
prova("dopo un rifiuto chi continua a mandare molto è chiuso al tetto dei byte (%.1f s)" % durata,
      testo.startswith("HTTP/1.1 505 ") and durata < 1.5, testo)

lunga = b"p" * 6000
testo, chiuso = manda([b"GET /prove/vars.psp?a=lunga HTTP/1.1\r\nHost: x\r\nX-Prova: " + lunga + b"\r\nConnection: close\r\n\r\n"])
prova("intestazione di 6000 byte, più del blocco di lettura: arriva intera",
      testo.startswith("HTTP/1.1 200 ") and ("|" + lunga.decode() + "|lunga|") in testo, testo)

cifre = "".join(str(numero) for numero in range(60000))
corpo = b"b=" + cifre.encode()
testa = b"POST /prove/vars.psp?a=q HTTP/1.1\r\nHost: x\r\nContent-Type: application/x-www-form-urlencoded\r\n" \
    b"Cookie: c=biscotto\r\nContent-Length: " + str(len(corpo)).encode() + b"\r\n\r\n"
testo, chiuso = manda([testa + corpo[:1000], corpo[1000:150000], corpo[150000:] + b"GET /stile.css HTTP/1.1\r\nHost: x\r\n\r\n"], attesa=0.1)
prova("corpo di %d kB in tre pezzi: arriva intero, e la richiesta seguente è letta dal punto giusto" % (len(corpo) // 1000),
      ("|q|" + cifre + "|biscotto") in testo and testo.count("HTTP/1.1 200 ") == 2 and "text/css" in testo, testo[:200])

# Sulla stessa connessione le risposte non devono aspettarsi l'una con l'altra (col server della
# libreria ogni richiesta dopo la prima costava 40 ms: 300 richieste, 12 secondi).
inizio = time.time()
with socket.create_connection(("127.0.0.1", PORTA), timeout=5.0) as connessione:
    buone = 0
    for numero in range(300):
        connessione.sendall(b"GET /prove/vars.psp?a=%d HTTP/1.1\r\nHost: x\r\n\r\n" % numero)
        ricevuto = b""
        while b"\r\n\r\n" not in ricevuto:
            ricevuto += connessione.recv(65536)
        testa_risposta, resto = ricevuto.split(b"\r\n\r\n", 1)
        lunghezza = int([riga.split(b":")[1] for riga in testa_risposta.split(b"\r\n") if riga.lower().startswith(b"content-length")][0])
        while len(resto) < lunghezza:
            resto += connessione.recv(65536)
        if (b"|a=%d|" % numero) in resto:
            buone += 1
durata = time.time() - inizio
prova("300 richieste su una connessione: tutte giuste, in meno di 3 secondi (%.2f s)" % durata, buone == 300 and durata < 3.0)

sys.exit(falliti)
