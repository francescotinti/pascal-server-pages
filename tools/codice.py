#!/usr/bin/env python3
"""Il codice a tempo (TOTP, RFC 6238) di un utente, per gli script di prova: fa ciò che farebbe
l'applicazione sul telefono, leggendo il segreto dalla base SQLite del sito (tabella psp_totp).
Azzera anche l'ultimo passo usato: un codice vale una volta, e le prove non aspettano mezzo
minuto fra un ingresso e l'altro.

Uso: codice.py BASE UTENTE     UTENTE è il nome nella tabella «utenti», se la base ne ha una;
                               altrimenti la chiave dell'utente com'è in psp_totp."""
import base64
import hashlib
import hmac
import sqlite3
import struct
import sys
import time

base = sqlite3.connect(sys.argv[1], timeout=10)
chi = sys.argv[2]
try:
    riga = base.execute("select id from utenti where nome = ?", (chi.strip().lower(),)).fetchone()
    if riga:
        chi = str(riga[0])
except sqlite3.OperationalError:
    pass
riga = base.execute("select secret from psp_totp where user_id = ?", (chi,)).fetchone()
if riga is None:
    sys.exit("codice.py: nessun segreto per " + sys.argv[2])
base.execute("update psp_totp set last_step = 0 where user_id = ?", (chi,))
base.commit()
impronta = hmac.new(base64.b32decode(riga[0]), struct.pack(">Q", int(time.time()) // 30), hashlib.sha1).digest()
inizio = impronta[19] & 15
print("%06d" % ((struct.unpack(">I", impronta[inizio:inizio + 4])[0] & 0x7FFFFFFF) % 1000000))
