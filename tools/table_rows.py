#!/usr/bin/env python3
"""Le righe di ogni tabella di una base SQLite, una per riga, tolto ciò che cambia da una volta
all'altra (date, impronte, segreti: al loro posto «…»). Per le risposte registrate della bottega
(pspd/src/test/pascal/server.snapshots.pas).

Uso: python3 tools/table_rows.py BASE.sqlite
"""
import sqlite3
import sys

database = sqlite3.connect(sys.argv[1])
changing = ('creato', 'quando', 'ultimo_accesso', 'scade', 'impronta', 'arrivato', 'offerta_dal', 'offerta_al',
            'applied_at', 'token_hash', 'expires_at', 'created_at', 'last_used_at', 'secret', 'last_step', 'code_hash')
for (table,) in database.execute("select name from sqlite_master where type = 'table' order by name").fetchall():
    columns = [row[1] for row in database.execute('pragma table_info(%s)' % table)]
    for row in database.execute('select * from %s order by 1' % table):
        print(table, [(column, '…' if column in changing and value else value) for column, value in zip(columns, row)])
