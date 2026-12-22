#!/usr/bin/env python3
"""Un raccoglitore di registri finto, per provare gli appender di rete: ascolta su 127.0.0.1 alla
PORTA data, in TCP e in UDP, e aggiunge ciò che arriva a FILE.tcp e a FILE.udp, così com'è. Quando
è pronto crea FILE.pronto. Uso: ascolta.py PORTA FILE. Si ferma con SIGTERM."""
import socket
import sys
import threading

PORTA = int(sys.argv[1])
FILE = sys.argv[2]
scrittura = threading.Lock()


def aggiungi(nome, dati):
    with scrittura:
        with open(nome, "ab") as uscita:
            uscita.write(dati)


def connessione(canale):
    with canale:
        while True:
            dati = canale.recv(65536)
            if not dati:
                return
            aggiungi(FILE + ".tcp", dati)


def datagrammi(presa):
    while True:
        dati, _ = presa.recvfrom(65536)
        aggiungi(FILE + ".udp", dati)


ascolto = socket.socket(socket.AF_INET, socket.SOCK_STREAM)
ascolto.setsockopt(socket.SOL_SOCKET, socket.SO_REUSEADDR, 1)
ascolto.bind(("127.0.0.1", PORTA))
ascolto.listen(16)
presa = socket.socket(socket.AF_INET, socket.SOCK_DGRAM)
presa.bind(("127.0.0.1", PORTA))
threading.Thread(target=datagrammi, args=(presa,), daemon=True).start()
open(FILE + ".pronto", "w").close()
while True:
    canale, _ = ascolto.accept()
    threading.Thread(target=connessione, args=(canale,), daemon=True).start()
