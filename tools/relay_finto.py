#!/usr/bin/env python3
"""Un relay SMTP finto per le prove: relay_finto.py PORTA CARTELLA.

Salva ogni lettera accettata in CARTELLA (001.eml, 002.eml, …) con la busta in due righe
X-Envelope-…; il saluto e la risposta a EHLO sono su più righe, come fanno i server veri.
Il destinatario decide il comportamento:
  rifiutato…@…   550 al comando RCPT
  muto…@…        dopo RCPT non risponde più (la connessione resta aperta)
  pieno…@…       452 alla fine del messaggio
Solo libreria standard: serve anche nella CI. Contro un server vero la posta è stata provata
a mano con aiosmtpd (doc/FONTI.md)."""
import os
import socket
import sys
import threading
import time

cartella = sys.argv[2]
os.makedirs(cartella, exist_ok=True)
numero = 0
blocco = threading.Lock()


def dialogo(connessione):
    global numero
    filo = connessione.makefile('rwb', 0)
    filo.write(b'220-relay finto\r\n220 pronto\r\n')
    mittente, destinatari = b'', []
    try:
        while True:
            riga = filo.readline()
            if not riga:
                break
            comando = riga.strip().upper()
            if comando.startswith(b'EHLO'):
                filo.write(b'250-relay finto\r\n250-SIZE 10485760\r\n250 8BITMIME\r\n')
            elif comando.startswith(b'MAIL FROM:'):
                mittente = riga.strip()[10:].strip(b'<>')
                filo.write(b'250 2.1.0 Ok\r\n')
            elif comando.startswith(b'RCPT TO:'):
                destinatario = riga.strip()[8:].strip(b'<>')
                if destinatario.startswith(b'rifiutato'):
                    filo.write(b'550 5.1.1 destinatario sconosciuto\r\n')
                elif destinatario.startswith(b'muto'):
                    time.sleep(3600)
                else:
                    destinatari.append(destinatario)
                    filo.write(b'250 2.1.5 Ok\r\n')
            elif comando == b'DATA':
                filo.write(b'354 End data with <CR><LF>.<CR><LF>\r\n')
                righe = []
                while True:
                    riga = filo.readline()
                    if not riga or riga == b'.\r\n':
                        break
                    righe.append(riga[1:] if riga.startswith(b'.') else riga)
                if destinatari and destinatari[0].startswith(b'pieno'):
                    filo.write(b'452 4.2.2 casella piena\r\n')
                    continue
                with blocco:
                    numero += 1
                    nome = os.path.join(cartella, '%03d.eml' % numero)
                with open(nome + '.tmp', 'wb') as uscita:
                    uscita.write(b'X-Envelope-From: ' + mittente + b'\r\nX-Envelope-To: ' + b','.join(destinatari) + b'\r\n')
                    uscita.write(b''.join(righe))
                os.rename(nome + '.tmp', nome)
                filo.write(b'250 2.0.0 Ok: accettata\r\n')
            elif comando == b'QUIT':
                filo.write(b'221 2.0.0 Bye\r\n')
                break
            else:
                filo.write(b'502 5.5.2 comando non riconosciuto\r\n')
    except OSError:
        pass
    finally:
        connessione.close()


ascolto = socket.socket()
ascolto.setsockopt(socket.SOL_SOCKET, socket.SO_REUSEADDR, 1)
ascolto.bind(('127.0.0.1', int(sys.argv[1])))
ascolto.listen(16)
while True:
    connessione, _ = ascolto.accept()
    threading.Thread(target=dialogo, args=(connessione,), daemon=True).start()
