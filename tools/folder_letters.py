#!/usr/bin/env python3
"""Le lettere che un server ha scritto in una cartella (--mail=dir:CARTELLA), una per riga: le
intestazioni, tolte data e identificativo, e il corpo decodificato, separati da «|». Per le risposte
registrate della bottega (pspd/src/test/pascal/server.snapshots.pas).

Uso: python3 tools/folder_letters.py CARTELLA
"""
import email
import glob
import sys

for path in sorted(glob.glob(sys.argv[1] + '/*.eml')):
    letter = email.message_from_binary_file(open(path, 'rb'))
    headers = ['%s: %s' % item for item in letter.items() if item[0].lower() not in ('date', 'message-id')]
    print('|'.join(headers + letter.get_payload(decode=True).decode('utf-8').split('\n')))
