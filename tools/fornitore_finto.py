#!/usr/bin/env python3
"""Un fornitore OpenID Connect finto, per le prove (mai su una rete vera).

    fornitore_finto.py PORTA [--client ID] [--segreto TESTO] [--nel-corpo]
        risponde su http://127.0.0.1:PORTA (che è anche il suo emittente): documento,
        chiavi, /authorize e /token. /authorize non chiede nulla a nessuno: rimanda subito
        al sito col codice, come l'utente detto da «come=» nell'indirizzo (un indirizzo di
        posta; con «verificato=no» il fornitore dice di non averlo verificato, con
        «rifiuta=1» risponde error=access_denied). Ogni codice vale una volta.
        /cambia-chiave fa nascere una chiave nuova (il «kid» cambia).
    fornitore_finto.py --vettori
        stampa una chiave pubblica e i token d'identità firmati che usa
        motore/src/test/pascal/oidc.tests.pas, come costanti Pascal.

La chiave RSA nasce a ogni avvio e le firme le fa openssl: niente di ciò che c'è qui è un
segreto da custodire."""
import base64, hashlib, hmac, json, os, subprocess, sys, tempfile, time, urllib.parse
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer


def b64(dati):
    if isinstance(dati, str):
        dati = dati.encode()
    return base64.urlsafe_b64encode(dati).rstrip(b'=').decode()


class Chiave:
    """Una chiave RSA di 2048 bit in un file temporaneo; firma con openssl."""

    def __init__(self, nome):
        self.nome = nome
        self.cartella = tempfile.mkdtemp(prefix='fornitore-finto-')
        self.file = os.path.join(self.cartella, 'chiave.pem')
        subprocess.run(['openssl', 'genrsa', '-out', self.file, '2048'], check=True, capture_output=True)
        modulo = subprocess.run(['openssl', 'rsa', '-in', self.file, '-noout', '-modulus'], check=True,
                                capture_output=True, text=True).stdout.strip().split('=')[1]
        self.modulo = bytes.fromhex(modulo)

    def jwk(self):
        return {'kty': 'RSA', 'use': 'sig', 'alg': 'RS256', 'kid': self.nome, 'n': b64(self.modulo), 'e': 'AQAB'}

    def firma(self, testo):
        return subprocess.run(['openssl', 'dgst', '-sha256', '-sign', self.file], input=testo.encode(), check=True,
                              capture_output=True).stdout

    def token(self, contenuto, intestazione=None):
        testa = {'alg': 'RS256', 'typ': 'JWT', 'kid': self.nome}
        testa.update(intestazione or {})
        firmato = b64(json.dumps(testa, separators=(',', ':'))) + '.' + b64(json.dumps(contenuto, separators=(',', ':')))
        return firmato + '.' + b64(self.firma(firmato))


def vettori():
    adesso = 1800000000
    prima, seconda = Chiave('chiave-1'), Chiave('chiave-2')
    base = {'iss': 'https://fornitore.example', 'aud': 'sito-di-prova', 'sub': 'utente-42', 'email': 'ada@example.com',
            'email_verified': True, 'name': 'Ada Lovelace', 'nonce': 'nonce-di-prova', 'iat': adesso - 100, 'exp': adesso + 3600}

    def con(**cambi):
        nuovo = dict(base)
        for nome, valore in cambi.items():
            if valore is None:
                nuovo.pop(nome, None)
            else:
                nuovo[nome] = valore
        return nuovo

    buono = prima.token(base)
    pezzi = buono.split('.')
    senza_firma = b64('{"alg":"none"}') + '.' + pezzi[1] + '.AA'
    testa_hs = b64('{"alg":"HS256","kid":"chiave-1"}')
    con_segreto = testa_hs + '.' + pezzi[1] + '.' + b64(hmac.new(prima.modulo, (testa_hs + '.' + pezzi[1]).encode(), hashlib.sha256).digest())
    casi = [
        ('Buono', buono),
        ('DueDestinatari', prima.token(con(aud=['altro-sito', 'sito-di-prova'], azp='sito-di-prova'))),
        ('DueDestinatariSenzaAzp', prima.token(con(aud=['altro-sito', 'sito-di-prova']))),
        ('AzpDiUnAltro', prima.token(con(azp='altro-sito'))),
        ('AltroDestinatario', prima.token(con(aud='altro-sito'))),
        ('AltroEmittente', prima.token(con(iss='https://altro.example'))),
        ('Scaduto', prima.token(con(exp=adesso - 1000))),
        ('SenzaScadenza', prima.token(con(exp=None))),
        ('DataFutura', prima.token(con(iat=adesso + 1000))),
        ('NonAncoraValido', prima.token(con(nbf=adesso + 1000))),
        ('AltroNonce', prima.token(con(nonce='un-altro'))),
        ('SenzaSoggetto', prima.token(con(sub=None))),
        ('NonVerificato', prima.token(con(email_verified=False, name=None))),
        ('VerificatoComeTesto', prima.token(con(email_verified='true'))),
        ('SenzaFirma', senza_firma),
        ('ConSegreto', con_segreto),
        ('ContenutoCambiato', pezzi[0] + '.' + b64(json.dumps(con(email='mallory@example.com'), separators=(',', ':'))) + '.' + pezzi[2]),
        ('FirmaDiUnAltro', seconda.token(base, {'kid': 'chiave-1'})),
        ('ChiaveNuova', seconda.token(base)),
    ]
    # un token senza «kid»: intestazione scritta a mano
    testa = b64('{"alg":"RS256"}')
    casi.append(('SenzaNomeDiChiave', testa + '.' + pezzi[1] + '.' + b64(prima.firma(testa + '.' + pezzi[1]))))

    def costante(nome, testo):
        righe = [testo[inizio:inizio + 100] for inizio in range(0, len(testo), 100)]
        print('  %s = %s;' % (nome, "\n    + ".join("'%s'" % riga for riga in righe)))

    print('  { scritte da tools/fornitore_finto.py --vettori: chiavi nate e buttate lì, firme di openssl }')
    print('  VettoriAdesso = %d;' % adesso)
    costante('ChiaveUnoN', b64(prima.modulo))
    costante('ChiaveDueN', b64(seconda.modulo))
    for nome, testo in casi:
        costante('Token' + nome, testo)


class Fornitore(BaseHTTPRequestHandler):
    protocol_version = 'HTTP/1.1'
    chiave = None
    numero = 1
    codici = {}
    client = 'sito-di-prova'
    segreto = 'segreto-di-prova'
    nel_corpo = False

    def log_message(self, formato, *argomenti):
        sys.stderr.write('fornitore: ' + formato % argomenti + '\n')

    def emittente(self):
        return 'http://127.0.0.1:%d' % self.server.server_address[1]

    def manda(self, stato, corpo, tipo='application/json', altre=None):
        if not isinstance(corpo, bytes):
            corpo = (json.dumps(corpo) if not isinstance(corpo, str) else corpo).encode()
        self.send_response(stato)
        self.send_header('Content-Type', tipo)
        self.send_header('Content-Length', str(len(corpo)))
        self.send_header('Connection', 'close')
        for nome, valore in (altre or {}).items():
            self.send_header(nome, valore)
        self.end_headers()
        self.wfile.write(corpo)
        self.close_connection = True

    def do_GET(self):
        indirizzo = urllib.parse.urlsplit(self.path)
        campi = dict(urllib.parse.parse_qsl(indirizzo.query))
        if indirizzo.path == '/.well-known/openid-configuration':
            metodi = ['client_secret_post'] if Fornitore.nel_corpo else ['client_secret_basic', 'client_secret_post']
            self.manda(200, {'issuer': self.emittente(), 'authorization_endpoint': self.emittente() + '/authorize',
                             'token_endpoint': self.emittente() + '/token', 'jwks_uri': self.emittente() + '/chiavi',
                             'response_types_supported': ['code'], 'subject_types_supported': ['public'],
                             'id_token_signing_alg_values_supported': ['RS256'],
                             'token_endpoint_auth_methods_supported': metodi})
        elif indirizzo.path == '/chiavi':
            self.manda(200, {'keys': [Fornitore.chiave.jwk()]})
        elif indirizzo.path == '/cambia-chiave':
            Fornitore.numero += 1
            Fornitore.chiave = Chiave('chiave-%d' % Fornitore.numero)
            self.manda(200, {'kid': Fornitore.chiave.nome})
        elif indirizzo.path == '/authorize':
            ritorno = campi.get('redirect_uri', '')
            giusto = (campi.get('response_type') == 'code' and campi.get('client_id') == Fornitore.client and ritorno
                      and 'openid' in campi.get('scope', '').split() and campi.get('state') and campi.get('nonce')
                      and campi.get('code_challenge') and campi.get('code_challenge_method') == 'S256')
            if not giusto:
                self.manda(400, {'error': 'invalid_request', 'error_description': 'richiesta di accesso incompleta'})
                return
            unione = '&' if '?' in ritorno else '?'
            if campi.get('rifiuta'):
                self.manda(302, '', 'text/plain', {'Location': ritorno + unione + urllib.parse.urlencode(
                    {'error': 'access_denied', 'state': campi['state']})})
                return
            codice = b64(os.urandom(24))
            Fornitore.codici[codice] = {'nonce': campi['nonce'], 'sfida': campi['code_challenge'], 'ritorno': ritorno,
                                        'posta': campi.get('come', 'nessuno@example.com'),
                                        'verificato': campi.get('verificato', 'si') != 'no'}
            self.manda(302, '', 'text/plain', {'Location': ritorno + unione + urllib.parse.urlencode(
                {'code': codice, 'state': campi['state']})})
        else:
            self.manda(404, {'error': 'not_found'})

    def do_POST(self):
        corpo = self.rfile.read(int(self.headers.get('Content-Length', '0'))).decode()
        campi = dict(urllib.parse.parse_qsl(corpo))
        if urllib.parse.urlsplit(self.path).path != '/token':
            self.manda(404, {'error': 'not_found'})
            return
        client, segreto = campi.get('client_id'), campi.get('client_secret')
        intestazione = self.headers.get('Authorization', '')
        if intestazione.startswith('Basic '):
            if Fornitore.nel_corpo:
                self.manda(401, {'error': 'invalid_client', 'error_description': 'il segreto va nel corpo'})
                return
            client, _, segreto = base64.b64decode(intestazione[6:]).decode().partition(':')
            client, segreto = urllib.parse.unquote(client), urllib.parse.unquote(segreto)
        if client != Fornitore.client or segreto != Fornitore.segreto:
            self.manda(401, {'error': 'invalid_client', 'error_description': 'identificativo o segreto sbagliati'})
            return
        dato = Fornitore.codici.pop(campi.get('code', ''), None)
        sfida = b64(hashlib.sha256(campi.get('code_verifier', '').encode()).digest())
        if (campi.get('grant_type') != 'authorization_code' or dato is None or dato['ritorno'] != campi.get('redirect_uri')
                or dato['sfida'] != sfida):
            self.manda(400, {'error': 'invalid_grant', 'error_description': 'codice non valido o già usato'})
            return
        adesso = int(time.time())
        contenuto = {'iss': self.emittente(), 'aud': Fornitore.client, 'sub': 'finto-' + hashlib.sha256(dato['posta'].encode()).hexdigest()[:16],
                     'email': dato['posta'], 'email_verified': dato['verificato'], 'name': dato['posta'].split('@')[0],
                     'nonce': dato['nonce'], 'iat': adesso, 'exp': adesso + 300}
        self.manda(200, {'access_token': b64(os.urandom(16)), 'token_type': 'Bearer', 'expires_in': 300,
                         'id_token': Fornitore.chiave.token(contenuto)}, altre={'Cache-Control': 'no-store'})


def main():
    argomenti = sys.argv[1:]
    if argomenti[:1] == ['--vettori']:
        vettori()
        return
    if not argomenti or not argomenti[0].isdigit():
        sys.exit(__doc__)
    porta = int(argomenti[0])
    resto = argomenti[1:]
    while resto:
        voce = resto.pop(0)
        if voce == '--client':
            Fornitore.client = resto.pop(0)
        elif voce == '--segreto':
            Fornitore.segreto = resto.pop(0)
        elif voce == '--nel-corpo':
            Fornitore.nel_corpo = True
        else:
            sys.exit(__doc__)
    Fornitore.chiave = Chiave('chiave-1')
    servitore = ThreadingHTTPServer(('127.0.0.1', porta), Fornitore)
    sys.stderr.write('fornitore finto: http://127.0.0.1:%d\n' % porta)
    try:
        servitore.serve_forever()
    except KeyboardInterrupt:
        pass


if __name__ == '__main__':
    main()
