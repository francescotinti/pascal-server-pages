#!/usr/bin/env python3
"""Il tempo massimo delle connessioni (--read-timeout): una connessione che tace viene chiusa dal
server, prima di aver mandato qualcosa e dopo una richiesta servita. Uso: silenzio.py PORTA SECONDI,
dove SECONDI è il tempo massimo con cui il server è stato avviato. Una riga per prova; esce con il
numero di quelle fallite."""
import socket
import sys
import time

PORTA = int(sys.argv[1])
SECONDI = float(sys.argv[2])
falliti = 0


def chiusa_dopo(connessione):
    """Aspetta che il server chiuda: i secondi passati, oppure None se dopo il triplo del tempo
    massimo la connessione è ancora aperta."""
    inizio = time.monotonic()
    connessione.settimeout(SECONDI * 3 + 2)
    try:
        while connessione.recv(65536):
            pass
    except socket.timeout:
        return None
    return time.monotonic() - inizio


def prova(nome, passati):
    global falliti
    riuscita = passati is not None and SECONDI * 0.9 <= passati <= SECONDI * 2 + 1
    if not riuscita:
        falliti += 1
    quando = "ancora aperta" if passati is None else "chiusa dopo %.1f s" % passati
    print("  %s  %s (%s)" % ("ok  " if riuscita else "FAIL", nome, quando))


with socket.create_connection(("127.0.0.1", PORTA), timeout=5) as muta:
    prova("una connessione che non manda nulla viene chiusa", chiusa_dopo(muta))

with socket.create_connection(("127.0.0.1", PORTA), timeout=5) as tenuta:
    tenuta.sendall(b"GET /index.psp HTTP/1.1\r\nHost: prova\r\n\r\n")
    risposta = tenuta.recv(65536)
    if not risposta.startswith(b"HTTP/1.1 200"):
        falliti += 1
        print("  FAIL la richiesta prima del silenzio non ha avuto 200")
    prova("una connessione tenuta, dopo la risposta, viene chiusa", chiusa_dopo(tenuta))

with socket.create_connection(("127.0.0.1", PORTA), timeout=5) as a_meta:
    a_meta.sendall(b"GET /index.psp HTTP/1.1\r\nHost: pro")
    prova("una richiesta lasciata a metà viene chiusa", chiusa_dopo(a_meta))

sys.exit(falliti)
