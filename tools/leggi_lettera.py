#!/usr/bin/env python3
"""Il riassunto di una lettera salvata (un file .eml), per le prove: leggi_lettera.py FILE.

Stampa la busta (le righe X-Envelope-… di relay_finto.py), le intestazioni che contano, con
l'oggetto decodificato, e una riga per parte: tipo, nome del file, quanti byte, e il testo se
è un testo. Non stampa ciò che cambia a ogni invio (data, identificativo, confini)."""
import email
import email.policy
import sys

with open(sys.argv[1], 'rb') as ingresso:
    lettera = email.message_from_binary_file(ingresso, policy=email.policy.default)
for nome in ('X-Envelope-From', 'X-Envelope-To', 'X-Envelope-Tls', 'X-Envelope-User', 'Bcc', 'From', 'To', 'Cc', 'Reply-To', 'Subject'):
    if lettera[nome] is not None:
        print('%s: %s' % (nome, lettera[nome]))
for parte in lettera.walk():
    if parte.is_multipart():
        print('%s' % parte.get_content_type())
        continue
    contenuto = parte.get_payload(decode=True)
    riga = '  %s' % parte.get_content_type()
    if parte.get_filename():
        riga += ' «%s»' % parte.get_filename()
    riga += ' %d byte' % len(contenuto)
    if parte.get_content_maintype() == 'text':
        riga += ': ' + contenuto.decode('utf-8', 'replace').replace('\r\n', '⏎').replace('\n', '⏎')
    else:
        riga += ': ' + contenuto[:16].hex()
    print(riga)
