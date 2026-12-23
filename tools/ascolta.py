#!/usr/bin/env python3
"""Un raccoglitore di registri finto, per provare gli appender di rete: ascolta su 127.0.0.1 alla
PORTA data, in TCP e in UDP, e aggiunge ciò che arriva a FILE.tcp e a FILE.udp, così com'è. Quando
è pronto crea FILE.pronto. Uso: ascolta.py PORTA FILE [CERTIFICATO CHIAVE [tls1.2]]. Col certificato le
connessioni TCP sono TLS (e ciò che arriva va in FILE.tcp già in chiaro); con tls1.2 il raccoglitore non
parla TLS 1.3, come uno di qualche anno fa. Si ferma con SIGTERM."""
import socket
import ssl
import sys
import threading

PORTA = int(sys.argv[1])
FILE = sys.argv[2]
scrittura = threading.Lock()
cifratura = None
if len(sys.argv) > 4:
    cifratura = ssl.SSLContext(ssl.PROTOCOL_TLS_SERVER)
    cifratura.load_cert_chain(sys.argv[3], sys.argv[4])
    if len(sys.argv) > 5 and sys.argv[5] == "tls1.2":
        cifratura.maximum_version = ssl.TLSVersion.TLSv1_2


def aggiungi(nome, dati):
    with scrittura:
        with open(nome, "ab") as uscita:
            uscita.write(dati)


def connessione(canale):
    try:
        if cifratura is not None:
            # chi non si fida del certificato se ne va qui: non è un errore del raccoglitore
            canale = cifratura.wrap_socket(canale, server_side=True)
        with canale:
            while True:
                dati = canale.recv(65536)
                if not dati:
                    return
                aggiungi(FILE + ".tcp", dati)
    except (OSError, ssl.SSLError):
        return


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
