#!/usr/bin/env python3
"""Primo passo per portare un'unità di examples/bottega (Free Pascal) nel dialetto di Blaise.

    blaise/tools/traduci.py examples/bottega/src/dao/RecuperoDao.pas blaise/examples/bottega/src/dao/recuperodao.pas

Fa solo la parte ripetitiva: nome dell'unità e delle unità del sito in minuscolo, commento
d'apertura prima di «unit», Integer -> Int, out -> var, Db -> Db(), parentesi alle chiamate senza
argomenti dei nomi elencati in SENZA, Db.Param -> ParamText o ParamInteger (a intuito: il
compilatore segnala quelli sbagliati), FormatDateTime/Now -> PspFormatDateTime/PspNow(),
Copy(X, 1, N) -> Copy(X, 0, N), LineEnding -> #10, StrToIntDef -> Numero (modelbase: va nelle
uses), Inc(X) -> X := X + 1, via i try/finally con soli Free. Non sovrascrive una destinazione
che esiste già.

Resta a mano, e il compilatore NON lo segnala sempre:
- stringhe contate da 0: Pos(...) > 0 -> >= 0, Copy e indici, insiemi di caratteri
  (-> PspOnlyChars, PspIsDigits);
- Format con %.2d o %.5d: Blaise ignora la precisione (-> ConZeri, EuroSemplice di modelbase);
- Format con %d e %s -> concatenazione con IntToStr (quello di Blaise c'è, ma meglio non fidarsi);
- TObjectList -> TList<T>, TStringList -> TList<String>; via i distruttori;
- GetTickCount64 -> InstantNow().ToUnixMillis() (DateUtils); una variabile globale condivisa fra
  richieste va dietro un TPspLock creato all'avvio (adminconfig.pas);
- VarToStr(GetSession(x)) -> SessionText(x); SetSession(x, PspText(...));
- fpjson -> TPspJsonObject; EDatabaseError -> EPspDbError, ESqlite; InterlockedExchange -> TPspLock;
- una proprietà senza argomenti con un nome dell'elenco SENZA (Sito().Categorie) riceve parentesi
  che non vuole; un metodo proprio chiamato come istruzione (MostraElenco;) le vuole e non le riceve;
- graffe dentro un commento (un indirizzo con parametri) lo chiudono: -> parentesi tonde;
- i modelli: via le interfacce con M+, published resta; vanno dati al generatore.
Poi: blaise/examples/bottega/build.sh, e blaise/confronta.sh per vedere se le risposte sono uguali."""
import re, sys, os
if len(sys.argv) != 3:
    sys.exit(__doc__)
src, dst = sys.argv[1], sys.argv[2]
if os.path.exists(dst):
    sys.exit('%s esiste già: non lo sovrascrivo (le correzioni a mano andrebbero perse)' % dst)
s = open(src).read()
UNITA = ['ModelBase','ProdottoModel','CategoriaModel','RigaModel','ElencoModel','SitoModel','HomeModel','SchedaModel',
 'CarrelloModel','OpzioniModel','OrdineModel','UtenteModel','BaseDao','CategoriaDao','ProdottoDao','FotoDao','CarrelloDao',
 'SpedizioneDao','OrdineDao','UtenteDao','RegistroDao','RecuperoDao','BaseController','TestataInterceptor','HomeController',
 'CategoriaController','ProdottoController','ListinoController','FotoController','CarrelloController','CarrelloApiController',
 'CheckoutController','ConfermaController','GrazieController','NonTrovataController','SitemapController','AdminGuard',
 'AdminController','AdminAccessController','AdminOrdiniController','AdminConfig','BottegaConfig']
s = re.sub(r'\{\$mode objfpc\}\{\$H\+\}\n\n?', '', s)
# il commento d'apertura prima di «unit»
m = re.match(r'unit (\w+);\n\n(\{.*?\})\n\n', s, re.S)
if m:
    s = m.group(2) + '\nunit ' + m.group(1).lower() + ';\n\n' + s[m.end():]
for u in UNITA:
    s = re.sub(r'\b%s\b' % u, u.lower(), s)
s = re.sub(r'\bInteger\b', 'Int', s)
s = re.sub(r'\bout (\w+(?:, \w+)*: )', r'var \1', s)
s = re.sub(r'\bDb\.', 'Db().', s)
s = re.sub(r'\bFormatDateTime\(', 'PspFormatDateTime(', s)
s = re.sub(r'\bNow\b', 'PspNow()', s)
s = re.sub(r'\bInt\(?Db\(\)\.', 'Db().', s)
s = re.sub(r"Db\(\)\.(FieldInt\('[^']*'\)|LastId\(BASE\))", r'Int(Db().\1)', s)
# chiamate senza argomenti: le parentesi
SENZA = ['EOF','Next','Execute','Create','Oggi','Svuota','SvuotaDati','NotFound','CsrfToken','CsrfValid','MailEnabled',
 'PublicUrl','RandomToken','RenewSession','HasView','DevMode','IsPost','FileCount','MethodNotAllowed','Text','Valid',
 'AddRow','Render','AdminEnabled','AdminName','AdminHash','AdminResetDue','ImprontaFinta','Prodotto','Arrivi','Offerte',
 'NuovaClassifica','NonTrovata','Sito','Categorie','Prodotti','Fotografie','Carrelli','Spedizioni','Ordini','Registro',
 'Utenti','Chi','Modulo','Tabella','Vietato']
for n in SENZA:
    righe = []
    for riga in s.split('\n'):
        if not re.match(r'\s*(procedure|function|constructor|destructor|property|unit|uses)\b', riga) and not riga.lstrip().startswith(('{', "'")):
            riga = re.sub(r'(?<![\w\'])((?:\w+(?:\(\))?\.)*)%s\b(?!\s*[\(:\']|\s*=\s*class|\s*:=)(?=\s*(?:[;\).,\]+\-<>=]|then\b|do\b|else\b|and\b|or\b|$))' % n,
                          lambda mm: mm.group(0) + '()', riga)
        righe.append(riga)
    s = '\n'.join(righe)
# una variabile locale o un parametro con uno di quei nomi non è una chiamata
for n in SENZA:
    if re.search(r'^\s*(?:(?:procedure|function) [\w.]+\((?:.*; )?(?:const |var )?)?(?:\w+, )*%s(?:, \w+)*: \w' % n, s, re.M) \
            and not re.search(r'^\s*function (?:\w+\.)?%s\b' % n, s, re.M):
        s = re.sub(r'\b%s\(\)' % n, n, s)
# try … finally con soli Free: resta il corpo (l'ARC rilascia da sé)
def senza_try(testo):
    righe = testo.split('\n')
    while True:
        fatto = False
        for inizio, riga in enumerate(righe):
            trovato = re.match(r'^(\s*)try\s*$', riga)
            if not trovato:
                continue
            rientro = trovato.group(1)
            if rientro + 'finally' not in righe[inizio + 1:]:
                continue
            mezzo = righe.index(rientro + 'finally', inizio + 1)
            if rientro + 'end;' not in righe[mezzo + 1:]:
                continue
            fine = righe.index(rientro + 'end;', mezzo + 1)
            if any(altra.strip() and not altra.startswith(rientro + ' ') for altra in righe[inizio + 1:mezzo]) \
                    or not all(re.match(r'^\s*[\w().]+\.Free;$', altra) for altra in righe[mezzo + 1:fine]):
                continue
            righe = righe[:inizio] + [altra[2:] if altra.startswith('  ') else altra for altra in righe[inizio + 1:mezzo]] + righe[fine + 1:]
            fatto = True
            break
        if not fatto:
            return '\n'.join(righe)
s = senza_try(s)
s = re.sub(r'\bLineEnding\b', '#10', s)
s = re.sub(r'\bStrToIntDef\(', 'Numero(', s)
s = re.sub(r'\bInc\((\w+)\)', r'\1 := \1 + 1', s)
# i parametri: testo se l'espressione sembra un testo, altrimenti intero (il compilatore dice il resto)
def param(mm):
    nome, espr = mm.group(1), mm.group(2)
    testo = espr.startswith("'") or re.search(r"Oggi|Nome|Slug|Descrizione|Colore|Codice|Stato|Testo|Email|Impronta|Ruolo|Azione|Chi\b|Dettaglio|Token|Paese|Zona|Form\(|PspFormatDateTime|Destinatario|Recapito|Spedizione\b|Pagamento\b|Taglia|Estensione|Prefisso|\+ '|Quando|Note\b|Gruppo|Autore|Oggetto|Scade|Ora\b|Da\b|Data", espr)
    if re.match(r"Ord\(", espr): testo = False
    return "Db().%s('%s', %s);" % ('ParamText' if testo else 'ParamInteger', nome, espr)
s = re.sub(r"Db\(\)\.Param\('(\w+)', (.*)\);", param, s)
s = re.sub(r'\bCopy\(([\w\(\)\']+), 1, ', r'Copy(\1, 0, ', s)
if 'PspFormatDateTime' in s or 'PspNow' in s:
    s = re.sub(r'(uses\n  SysUtils,)', r'\1 pspformat,', s, count=1)
s = re.sub(r'Exception\.CreateFmt\((.*) %d\', \[(\w+)\]\)', r"Exception.Create(\1 ' + IntToStr(\2))", s)
os.makedirs(os.path.dirname(dst), exist_ok=True)
open(dst, 'w').write(s)
