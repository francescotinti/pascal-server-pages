# Scrivere pagine `.psp`

Una pagina `.psp` è un file HTML con dentro del Pascal. Il server la traduce in un programma, lo compila la
prima volta e lo riesegue a ogni richiesta; se il file cambia, lo ricompila da solo.

Chi conosce le ASP classiche ritrova gli stessi oggetti (`Request`, `Response`, `Server`, `Session`,
`Application`) con la sintassi del Pascal al posto di VBScript.

## I tre tipi di blocco

```
<%! var Nome: string; I: Integer; %>          dichiarazioni: variabili, tipi, costanti, funzioni
<% Nome := Request.QueryString('nome'); %>    istruzioni
<p>Ciao <%= Server.HTMLEncode(Nome) %></p>    espressione: il suo valore finisce nella pagina
```

- Le variabili dichiarate in un blocco `<%! %>` valgono in tutta la pagina e nei file inclusi.
- `<%= x %>` accetta stringhe, numeri e booleani e li scrive **così come sono**.
- Dentro un blocco `<% %>` si scrive nella pagina con `Write(x)` o `Response.Write(x)`.

## Tipi propri: record sì, classi no

In una pagina **non si possono dichiarare classi né interfacce** (è un limite dell'interprete: `type T = class`
dà un errore di compilazione), e non si possono creare oggetti: gli unici oggetti sono quelli che il server
mette a disposizione (`Request`, `Response`, … e quelli che chi gestisce il server ha aggiunto: classi
scritte in Free Pascal, vedi `OGGETTI.md`). Per dare una forma ai dati si usano i record, con funzioni
e procedure che li ricevono:

```
<%!
  type TPunto = record X, Y: Integer; Nome: string; end;
  function Somma(const P: TPunto): Integer; begin Result := P.X + P.Y; end;
  procedure Sposta(var P: TPunto; D: Integer); begin P.X := P.X + D; end;
  var P: TPunto; Lista: array of TPunto;
%>
<% P.X := 1; P.Y := 2; Sposta(P, 10); SetLength(Lista, 1); Lista[0] := P; %>
<%= Somma(P) %>
```

Tipi e funzioni usati da più pagine si mettono in un file `.inc` e si includono.

## Quattro regole che evitano quasi tutti gli errori

1. **Ogni istruzione finisce con `;`**, anche l'ultima prima di `%>`.
2. **Un `if`, `for` o `while` che racchiude dell'HTML vuole `begin … end`:**

   ```
   <% if Voti > 5 then begin %>
     <p>Promosso</p>
   <% end else begin %>
     <p>Rimandato</p>
   <% end; %>
   ```
3. **Tutto ciò che arriva dall'utente si scrive con `Server.HTMLEncode`.** `<%= %>` non codifica nulla: scrivere
   `<%= Request.QueryString('q') %>` permette a chiunque di iniettare HTML e JavaScript nella pagina.
4. **`/` fra due interi fa la divisione intera** (`5 / 2` dà 2). Per il risultato reale serve un operando reale:
   `5.0 / 2`, oppure una variabile `Double`.

Altre cose da sapere: il primo `%>` chiude il blocco anche se si trova dentro una stringa; i numeri reali da
passare alle funzioni del server sono `Double`.

## Includere un file in un altro

```
<!--#include file="parti/testa.inc"-->       percorso relativo al file che contiene la direttiva
<!--#include virtual="/parti/piede.inc"-->   percorso relativo alla radice del sito
```

Il file incluso è trattato come se il suo testo fosse al posto della direttiva: può contenere HTML, blocchi
e altre inclusioni (fino a 16 livelli). Deve stare sotto la radice del sito. Un file `.inc` non è mai servito
direttamente al browser. Gli errori indicano il file incluso, con riga e colonna.

## Gli oggetti

In ASP si scrive `Request.QueryString("x")`; qui `Request.QueryString('x')`. Dove ASP usa le parentesi per
leggere **e scrivere** (`Session("x") = 1`), qui si usano le quadre: `Session['x'] := '1'`.

### Request — ciò che arriva

| | |
|---|---|
| `Request.QueryString('n')` | parametro dell'URL (`?n=…`) |
| `Request.Form('n')` | campo di un form inviato con POST |
| `Request['n']` | prima l'URL, poi il form |
| `Request.Cookies('n')` | cookie |
| `Request.QueryCount('n')`, `Request.QueryItem('n', i)` | parametri ripetuti (`?c=1&c=2`): quanti sono e l'i-esimo, da 1 |
| `Request.FormCount('n')`, `Request.FormItem('n', i)` | lo stesso per il form |
| `Request.ServerVariables('n')` | `REQUEST_METHOD`, `QUERY_STRING`, `URL`, `PATH_INFO`, `REMOTE_ADDR`, e ogni intestazione come `HTTP_USER_AGENT` |

Un parametro che manca vale `''`.

### Response — ciò che esce

| | |
|---|---|
| `Response.Write(x)` | scrive nella pagina |
| `Response.Redirect('altra.psp')` | manda il browser altrove e termina la pagina |
| `Response.Finish` | termina la pagina inviando ciò che è stato scritto (in ASP: `Response.End`) |
| `Response.Flush` | manda subito al browser ciò che è stato scritto finora; la pagina continua |
| `Response.Clear` | butta via ciò che è stato scritto finora |
| `Response.Status := '404 Not Found'` | codice di stato |
| `Response.ContentType := 'text/plain; charset=utf-8'` | tipo di contenuto |
| `Response.AddHeader('X-Nome', 'valore')` | intestazione |
| `Response.Expires := 10` | il browser può tenere la pagina 10 minuti; `0` = mai |
| `Response.Cookies['n'] := 'v'` | cookie che dura finché il browser resta aperto |
| `Response.SetCookie('n', 'v', 30, True)` | cookie di 30 giorni; l'ultimo parametro lo nasconde a JavaScript |

Il valore di un cookie non può contenere spazi, virgole, punti e virgola: per testo libero usare
`Server.URLEncode` e, in lettura, `Server.URLDecode`.

### Server

| | |
|---|---|
| `Server.HTMLEncode(s)` | rende innocui `<`, `>`, `&`, `"`, `'` |
| `Server.URLEncode(s)`, `Server.URLDecode(s)` | per comporre e leggere URL |

### Session — dati di un visitatore

| | |
|---|---|
| `Session['n']` | valore (stringa) in lettura e scrittura |
| `Session.Abandon` | chiude la sessione |
| `Session.Timeout := 30` | minuti di inattività prima della scadenza (default 20) |
| `Session.SessionID` | identificativo |
| `Session.CsrfToken`, `Session.CheckCsrf(v)` | protezione dei form, vedi sotto (non aprono una sessione) |
| `Session.Regenerate` | nuovo identificativo, stessi dati: da chiamare dopo un login riuscito |

La sessione nasce alla prima scrittura. I valori possono essere stringhe, interi, reali o booleani, e
tornano con il loro tipo: `Session['visite'] := Session['visite'] + 1`. Un valore mai scritto è la stringa
vuota: prima di farci dei conti va inizializzato (o letto con `StrToIntDef(Session['x'], 0)`).

### Application — dati condivisi da tutti

```
<%
  Application.Lock;
  Application['visite'] := IntToStr(StrToIntDef(Application['visite'], 0) + 1);
  Application.Unlock;
%>
```

`Lock` e `Unlock` servono quando si legge un valore e lo si riscrive: senza, due richieste contemporanee si
pestano i piedi. Se la pagina finisce o fallisce con il blocco preso, il server lo rilascia.

## Caricare file

```
<form method="post" enctype="multipart/form-data">
  <input type="hidden" name="token" value="<%= Session.CsrfToken %>">
  <input type="file" name="allegato">
</form>
```

```
<%! var I: Integer; Nome: string; %>
<%
  for I := 1 to Request.FileCount do
  begin
    Nome := Request.SafeFileName(I);
    if (Nome <> '') and Request.SaveFile(I, Nome) then
      Write('Salvato ' + Server.HTMLEncode(Nome));
  end;
%>
```

| | |
|---|---|
| `Request.FileCount` | quanti file sono arrivati |
| `Request.FileField(i)` | nome del campo del form |
| `Request.FileName(i)` | nome dato dal browser: è testo dell'utente, va codificato e non usato come nome di file |
| `Request.SafeFileName(i)` | lo stesso nome ridotto a lettere, cifre, `.`, `-`, `_`; può essere vuoto |
| `Request.FileType(i)`, `Request.FileSize(i)` | tipo dichiarato dal browser (non fidarsi) e dimensione in byte |
| `Request.SaveFile(i, 'nome')` | salva; falso se quel nome esiste già |

| `Server.UploadExists('nome')` | vero se quel file è stato salvato |
| `Response.SendFile('nome')` | manda il file al browser e termina la pagina |

I file finiscono nella cartella scelta da chi amministra il server (`--uploads`), fuori dal sito: una pagina
non può decidere dove scrivere né sovrascrivere. Per mostrare o far scaricare un file serve una pagina che lo
mandi, e che decide chi può averlo:

```
<%
  if Session['utente'] = '' then Response.Redirect('accedi.psp');
  if Server.UploadExists(Request.QueryString('nome')) then
    Response.SendFile(Request.QueryString('nome'));
  Response.Status := '404 Not Found';
%>
```

Poi `<img src="file.psp?nome=foto.jpg">`. Immagini, PDF, testo, audio e video vengono mostrati; ogni altro
tipo viene proposto come scaricamento. Non c'è un elenco dei file: i nomi salvati vanno tenuti nella base di
dati. Il nome non può finire in
`.psp` o `.inc`. Esempio completo: `www/carica.psp`.

## Leggere e scrivere dati

Le basi di dati le definisce chi amministra il server, dando a ciascuna un nome; la pagina usa quel nome e
non sa (né le serve sapere) dove sta la base:

    --db=messaggi=/var/lib/psp/messaggi.sqlite              SQLite, un file
    --db=negozio=postgres://psp:parola@127.0.0.1:5432/negozio    PostgreSQL
    --db=clienti=mysql://psp:parola@127.0.0.1:3306/clienti       MySQL o MariaDB

**La parola d'ordine non va scritta sulla riga di comando** fuori dalle prove: lì la legge chiunque abbia un
accesso alla macchina (`ps`), e il server avvisa. In servizio si usa uno di questi due modi:

- l'indirizzo nella sezione `[db]` del file di configurazione (`--config`), tenuto con permessi `600`;
- l'indirizzo senza parola d'ordine (`postgres://psp@host/base`) e la parola nella variabile d'ambiente
  `PSP_DB_<NOME>_PASSWORD` (per `negozio`: `PSP_DB_NEGOZIO_PASSWORD`).

In coda all'indirizzo si può chiedere un socket Unix (`?socket=/var/run/postgresql` per PostgreSQL, il file
del socket per MySQL) o la cifratura (`?tls=require`, oppure `?tls=verify&ca=/etc/psp/ca.pem` per controllare
anche chi risponde).

L'SQL è quello del motore scelto: le pagine non vengono tradotte da un dialetto all'altro.

```
<%
  DB.Prepare('messaggi', 'select autore, testo from messaggi where autore = :chi order by id desc');
  DB.Param('chi', Request.QueryString('autore'));
  while not DB.EOF do
  begin
%>
  <li><%= Server.HTMLEncode(DB.Field('autore')) %>: <%= Server.HTMLEncode(DB.Field('testo')) %></li>
<%
    DB.Next;
  end;
%>
```

```
<%
  DB.Prepare('messaggi', 'insert into messaggi (autore, testo) values (:autore, :testo)');
  DB.Param('autore', Request.Form('autore'));
  DB.Param('testo', Request.Form('testo'));
  DB.Execute;
%>
```

| | |
|---|---|
| `DB.Prepare('base', sql)` | prepara un'istruzione; chiude quella precedente |
| `DB.Param('nome', valore)` | valore di `:nome`: stringa, intero, reale, booleano (salvato come 0/1) |
| `DB.ParamNull('nome')` | `:nome` vale NULL |
| `DB.Execute` | esegue insert, update, delete…; restituisce quante righe ha toccato |
| `DB.EOF`, `DB.Next` | scorrono le righe di una select (la prima chiamata la esegue) |
| `DB.Field('col')`, `DB.FieldInt('col')`, `DB.FieldFloat('col')` | valore della colonna nella riga corrente |
| `DB.FieldIsNull('col')` | vero se la colonna è NULL (`Field` darebbe `''`) |
| `DB.FieldCount`, `DB.FieldName(i)` | colonne del risultato, da 1 |
| `DB.BeginTransaction('base')`, `DB.Commit('base')`, `DB.Rollback('base')` | più istruzioni che valgono tutte o nessuna |

Tre cose da sapere:

- **I valori si passano sempre con `:nome` e `DB.Param`.** Un'istruzione SQL che contiene un apice (`'`) viene
  rifiutata: scrivere `'… where nome = ''' + x + ''''` non è possibile, ed è voluto.
- **Ciò che si rilegge dalla base è ancora testo dell'utente**: va scritto con `Server.HTMLEncode`.
- Una transazione aperta e non confermata viene annullata quando la pagina finisce, anche per un errore.

- Con PostgreSQL e MySQL la connessione resta aperta e serve altre pagine: non lasciarci impostazioni
  (`SET …`) o tabelle temporanee contando che spariscano.
- Una query che dura più del tempo massimo della pagina viene interrotta dal server della base (non su
  SQLite; su MySQL di Oracle solo le `select`).

- **Una sola istruzione per volta:** `DB.Prepare` chiude quella precedente. Per interrogare la base dentro
  il ciclo di un'altra query, prima si copiano in un array le righe del ciclo esterno.

Esempi completi: `www/messaggi.psp`; un sito intero in `examples/emporio`.

## Codice all'avvio del sito

Se nella radice c'è un file `global.psp`, il server lo esegue una volta sola, prima di accettare richieste.
Serve a preparare ciò che le pagine si aspettano di trovare:

```
<%
  Application['visite'] := 0;
  DB.Prepare('messaggi', 'create table if not exists messaggi (id integer primary key, testo text)');
  DB.Execute;
%>
```

Nessun visitatore può richiederla, e ciò che scrive non va da nessuna parte. Se contiene un errore il
server non parte e lo dice.

## Form sicuri

Ogni form che modifica qualcosa porta un campo nascosto con il token della sessione, e la pagina che lo riceve
lo controlla:

```
<form method="post" action="salva.psp">
  <input type="hidden" name="token" value="<%= Session.CsrfToken %>">
  …
</form>
```

```
<%
  if not Session.CheckCsrf(Request.Form('token')) then
  begin
    Response.Status := '403 Forbidden';
    Response.Finish;
  end;
%>
```

Senza questo controllo una pagina di un altro sito può far inviare il form al browser di un tuo utente.

`Session.CsrfToken` non apre una sessione: a chi non ne ha una dà un token legato a un cookie (`PSPCSRF`),
che non occupa memoria sul server. Un modulo può quindi stare in una pagina pubblica visitata da chiunque.
Tre cose da sapere: il token va chiesto prima di `Response.Flush` (serve un cookie); dopo un riavvio del
server i moduli aperti da chi non aveva una sessione vanno ricaricati; un modulo mostrato prima che la
sessione nascesse resta valido anche dopo.

## Funzioni disponibili

- **Stringhe:** `Length`, `Copy`, `Pos`, `Delete`, `Insert`, `Trim`, `UpperCase`, `LowerCase`, `StringOfChar`,
  `Replicate`.
- **Testo UTF-8:** `Utf8Length(s)` e `Utf8Copy(s, da, quanti)` contano i caratteri; `Length` e `Copy` contano
  i byte (`Length('caffè')` dà 6).
- **Numeri:** `IntToStr`, `StrToInt`, `StrToIntDef`, `StrToFloat`, `FloatToStr`, `FormatFloat('0.00', x)`,
  `Round`, `Trunc`, `Int`, `Abs`, `Sqrt`, `Sin`, `Cos`, `Pi`.
- **Date:** `Now`, `Date` (un giorno vale 1.0, quindi `Now + 7` è fra una settimana),
  `FormatDateTime('yyyy-mm-dd hh:nn', d)`, `ParseDateTime('yyyy-mm-dd', s)`. Nel formato, `/` e `:` sono
  sostituiti dai separatori del sistema: per averli alla lettera vanno fra virgolette (`'dd"/"mm"/"yyyy'`).
- **Array e insiemi:** `SetLength`, `Low`, `High`, `Include`, `Exclude`.
- I numeri reali escono sempre con il punto (`FormatFloat('0.00', 2.5)` dà `2.50`): per la virgola si
  compone il testo dagli interi (vedi `Euro` in `examples/emporio/www/parti/negozio.inc`).
- Una variabile locale non può chiamarsi come una funzione della pagina («Duplicate identifier»).
- **Eccezioni:** `try … except … end`, `try … finally … end`, `RaiseException`, `ExceptionToString`.

Non esistono, e non si possono chiamare: funzioni per file, processi o rete. Uno script vede solo ciò che è
elencato in questo manuale.

## Mandare la pagina a pezzi

Di norma la pagina arriva al browser tutta insieme, quando è finita. Se una parte richiede tempo, si può
mandare subito l'inizio:

```
<h1>Rapporto</h1><p>Sto calcolando…</p>
<% Response.Flush; %>
<% … il lavoro lungo … %>
```

Dopo il primo `Response.Flush` le intestazioni sono già dal browser: `Response.Status`, `ContentType`,
`AddHeader`, i cookie, `Redirect`, `Clear`, `SendFile` danno errore, e così la prima scrittura in una
`Session` non ancora aperta (le serve un cookie). Quindi: controlli, redirect e sessione **prima**, `Flush`
dopo. Se la pagina fallisce dopo un `Flush`, il visitatore vede la pagina troncata invece di un errore.
Esempio: `www/prove/a-pezzi.psp`.

## Limiti

Ogni pagina ha un tempo massimo (5 secondi), una memoria massima (64 MB) e un output massimo (16 MB). Chi li
supera viene fermato e il visitatore riceve un errore 500; un `try … except` nella pagina non lo evita. Una
sessione contiene al più 64 KB; `Application` 1 MB in tutto.

## Quando qualcosa va storto

Avviando il server con `--dev`, l'errore compare nel browser con file, riga e colonna:

    saluto.psp(12,7): errore di compilazione: Unknown identifier 'Nmoe'

Senza `--dev` il visitatore vede un 500 generico e il dettaglio va nel registro del server.

## Differenze da ASP, in breve

| ASP (VBScript) | Qui (Pascal) |
|---|---|
| `Request.QueryString("x")` | `Request.QueryString('x')` |
| `Session("x") = "v"` | `Session['x'] := 'v'` |
| `Application("x")` | `Application['x']` |
| `Response.End` | `Response.Finish` |
| `Response.Flush` | `Response.Flush` |
| `Response.Cookies("n") = "v"` | `Response.Cookies['n'] := 'v'` |
| `<% If x Then %>…<% End If %>` | `<% if x then begin %>…<% end; %>` |
| valori di ogni tipo in `Session` | stringhe, interi, reali, booleani |
| `global.asa`, `Application_OnStart` | `global.psp` nella radice |
| `ADODB.Connection`, `Recordset` | oggetto `DB`, solo con parametri |
| `Server.CreateObject`, `Server.MapPath`, accesso ai file | non disponibili |
| `Class … End Class` (VBScript 5) | non disponibile: record e funzioni |
