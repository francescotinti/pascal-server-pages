#!/usr/bin/env python3
"""Un raccoglitore di registri finto che parla HTTP, per provare l'appender Http: ascolta su 127.0.0.1
alla PORTA data, aggiunge a FILE.richieste una riga per richiesta (metodo, percorso, tipo del corpo,
autorizzazione, quante righe portava) e a FILE.corpi i corpi, così come sono. Risponde 200, oppure col
numero scritto in FILE.stato se quel file c'è (per provare un raccoglitore che rifiuta). Quando è pronto
crea FILE.pronto. Uso: raccogli_http.py PORTA FILE. Si ferma con SIGTERM."""
import os
import sys
import threading
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer

PORTA = int(sys.argv[1])
FILE = sys.argv[2]
scrittura = threading.Lock()


class Raccolta(BaseHTTPRequestHandler):
    protocol_version = "HTTP/1.1"

    def ricevi(self):
        corpo = self.rfile.read(int(self.headers.get("Content-Length", "0")))
        stato = 200
        if os.path.exists(FILE + ".stato"):
            with open(FILE + ".stato") as scelto:
                stato = int(scelto.read().strip() or "200")
        with scrittura:
            with open(FILE + ".richieste", "a") as elenco:
                elenco.write("%s %s tipo=%s autorizzazione=%s righe=%d stato=%d\n" % (
                    self.command, self.path, self.headers.get("Content-Type", ""),
                    self.headers.get("Authorization", ""), corpo.count(b"\n"), stato))
            with open(FILE + ".corpi", "ab") as corpi:
                corpi.write(corpo)
        risposta = b"ok\n"
        self.send_response(stato)
        self.send_header("Content-Length", str(len(risposta)))
        self.end_headers()
        self.wfile.write(risposta)

    do_POST = ricevi
    do_PUT = ricevi

    def log_message(self, *argomenti):
        pass


servizio = ThreadingHTTPServer(("127.0.0.1", PORTA), Raccolta)
open(FILE + ".pronto", "w").close()
servizio.serve_forever()
