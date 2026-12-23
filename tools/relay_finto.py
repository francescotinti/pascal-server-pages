#!/usr/bin/env python3
"""Un relay SMTP finto per le prove: relay_finto.py PORTA CARTELLA [opzioni].

Salva ogni lettera accettata in CARTELLA (001.eml, 002.eml, …) con la busta in due righe
X-Envelope-…; il saluto e la risposta a EHLO sono su più righe, come fanno i server veri.
Il destinatario decide il comportamento:
  rifiutato…@…   550 al comando RCPT
  muto…@…        dopo RCPT non risponde più (la connessione resta aperta)
  pieno…@…       452 alla fine del messaggio
Opzioni:
  --tls=CERTIFICATO,CHIAVE        TLS dall'inizio (come sulla porta 465)
  --starttls=CERTIFICATO,CHIAVE   offre STARTTLS (come sulla 587)
  --tls12                         col TLS, non oltre la versione 1.2
  --auth=UTENTE:PAROLA            offre AUTH PLAIN e LOGIN, e senza ingresso rifiuta MAIL (530);
                                  l'ingresso è offerto solo sotto TLS
  --auth-clear                    offre AUTH anche in chiaro (per provare che il cliente non la usa)
Una lettera arrivata sotto TLS ha in più la riga X-Envelope-Tls, una arrivata dopo un ingresso
la riga X-Envelope-User.
Solo libreria standard: serve anche nella CI. Contro un server vero la posta è stata provata
a mano con aiosmtpd (doc/FONTI.md)."""
import base64
import os
import socket
import ssl
import sys
import threading
import time

cartella = sys.argv[2]
os.makedirs(cartella, exist_ok=True)
numero = 0
blocco = threading.Lock()
opzioni = {}
for argomento in sys.argv[3:]:
    nome, _, valore = argomento.lstrip('-').partition('=')
    opzioni[nome] = valore
credenziali = opzioni.get('auth', '')
contesto = None
if 'tls' in opzioni or 'starttls' in opzioni:
    certificato, chiave = (opzioni.get('tls') or opzioni.get('starttls')).split(',')
    contesto = ssl.SSLContext(ssl.PROTOCOL_TLS_SERVER)
    contesto.load_cert_chain(certificato, chiave)
    if 'tls12' in opzioni:
        contesto.maximum_version = ssl.TLSVersion.TLSv1_2


def dialogo(connessione):
    global numero
    protetta = False
    utente = b''
    try:
        if 'tls' in opzioni:
            connessione = contesto.wrap_socket(connessione, server_side=True)
            protetta = True
        filo = connessione.makefile('rwb', 0)
        filo.write(b'220-relay finto\r\n220 pronto\r\n')
        mittente, destinatari = b'', []
        while True:
            riga = filo.readline()
            if not riga:
                break
            comando = riga.strip().upper()
            if comando.startswith(b'EHLO'):
                risposta = b'250-relay finto\r\n250-SIZE 10485760\r\n'
                if 'starttls' in opzioni and not protetta:
                    risposta += b'250-STARTTLS\r\n'
                if credenziali and (protetta or 'auth-clear' in opzioni):
                    risposta += b'250-AUTH PLAIN LOGIN\r\n'
                filo.write(risposta + b'250 8BITMIME\r\n')
            elif comando == b'STARTTLS' and 'starttls' in opzioni and not protetta:
                filo.write(b'220 2.0.0 Pronto per il TLS\r\n')
                connessione = contesto.wrap_socket(connessione, server_side=True)
                filo = connessione.makefile('rwb', 0)
                protetta = True
            elif comando.startswith(b'AUTH') and credenziali:
                parti = riga.strip().split()
                if parti[1].upper() == b'PLAIN':
                    dati = base64.b64decode(parti[2]).split(b'\0')
                    nome, parola = dati[1], dati[2]
                else:
                    filo.write(b'334 VXNlcm5hbWU6\r\n')
                    nome = base64.b64decode(filo.readline().strip())
                    filo.write(b'334 UGFzc3dvcmQ6\r\n')
                    parola = base64.b64decode(filo.readline().strip())
                if (nome + b':' + parola).decode(errors='replace') == credenziali:
                    utente = nome
                    filo.write(b'235 2.7.0 Entrato\r\n')
                else:
                    filo.write(b'535 5.7.8 Credenziali non valide\r\n')
            elif comando.startswith(b'MAIL FROM:'):
                if credenziali and not utente:
                    filo.write(b'530 5.7.0 Prima bisogna entrare\r\n')
                    continue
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
                    if protetta:
                        uscita.write(b'X-Envelope-Tls: ' + connessione.version().encode() + b'\r\n')
                    if utente:
                        uscita.write(b'X-Envelope-User: ' + utente + b'\r\n')
                    uscita.write(b''.join(righe))
                os.rename(nome + '.tmp', nome)
                filo.write(b'250 2.0.0 Ok: accettata\r\n')
            elif comando == b'QUIT':
                filo.write(b'221 2.0.0 Bye\r\n')
                break
            else:
                filo.write(b'502 5.5.2 comando non riconosciuto\r\n')
    except (OSError, ValueError, IndexError):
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
