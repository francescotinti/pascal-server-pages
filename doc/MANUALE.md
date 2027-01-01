# Scrivere pagine `.psp`

[English](en/MANUAL.md) · **Italiano**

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

## Tipi propri: record

Oltre agli oggetti che il server mette a disposizione (`Request`, `Response`, … e quelli che chi gestisce il
server ha aggiunto: classi compilate nel programma, vedi `OGGETTI.md`), una pagina dà una forma ai suoi dati
con i record, con funzioni e procedure che li ricevono, oppure con le classi (paragrafo successivo):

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

## Classi nella pagina

Una pagina può dichiarare classi e creare oggetti.

```
<%!
  type
    TCarrello = class
      Cliente: string;
      Pezzi: Integer;
      constructor Create(const Chi: string);
      procedure Aggiungi(Quanti: Integer);
      function Vuoto: Boolean;
    end;

  constructor TCarrello.Create(const Chi: string);
  begin
    Cliente := Chi;
  end;

  procedure TCarrello.Aggiungi(Quanti: Integer);
  begin
    Pezzi := Pezzi + Quanti;
  end;

  function TCarrello.Vuoto: Boolean;
  begin
    Result := Pezzi = 0;
  end;

  var Carrello: TCarrello;
%>
<% Carrello := TCarrello.Create('Ada'); Carrello.Aggiungi(2); %>
<%= Carrello.Cliente %>: <%= Carrello.Pezzi %> pezzi
```

- Nella classe si dichiarano i campi e le intestazioni dei metodi; il corpo di ogni metodo si scrive dopo, con
  `procedure Classe.Metodo`, e l'intestazione dev'essere la stessa.
- Un oggetto nasce con `Classe.Create(…)`. Senza un costruttore dichiarato vale `Create` senza argomenti. Una
  variabile non ancora assegnata vale `nil`, e usarla dà un errore con la riga della pagina.
- Dentro un metodo i campi e gli altri metodi si usano per nome, oppure con `Self.`; un campo nasconde una
  variabile globale con lo stesso nome.
- **Un oggetto non si copia**: `Secondo := Primo` dà due nomi allo stesso oggetto (un record invece si copia).
  `=` e `<>` dicono se sono lo stesso oggetto.
- Gli oggetti stanno dove sta ogni altro valore: variabili, parametri, risultati, `array of TCarrello`, campi
  di un record o di un altro oggetto. Due classi che si citano a vicenda si annunciano con `TAltra = class;`.
- **Un oggetto dura fino alla fine della pagina**, poi il server lo rilascia da sé. `Free` è accettato e non fa
  nulla; i distruttori non ci sono. Una pagina può creare al più un milione di oggetti.
- Un oggetto della pagina **si può mettere in `Session` e in `Application`** e ritrovare in un'altra pagina
  (vedi sotto, «Oggetti da una pagina all'altra»). Agli altri oggetti del server non si passa.
- Le classi compilate nel programma (modelli, oggetti del sito, ciò che un controller dà alla vista) sono
  un'altra cosa (`OGGETTI.md`); una classe della pagina non può prenderne il nome.
- Una classe può realizzare una o più **interfacce** (più sotto, «Interfacce»).
- **Non ci sono**: metodi di classe, overload, proprietà con indice.

**Oggetti da una pagina all'altra.** Un oggetto si assegna a `Session` (del visitatore) o ad `Application`
(di tutti) come un numero o un testo, e un'altra pagina lo rilegge in una variabile della sua classe:

```
<% Carrello.Aggiungi(2); Session['carrello'] := Carrello; %>      { una pagina }

<% Carrello := Session['carrello'];                               { un'altra }
   if Carrello = nil then Carrello := TCarrello.Create('nessuno'); %>
```

Il server lo serializza quando lo assegni e lo deserializza quando lo leggi, da solo: come un attributo di
sessione in una JSP con le sessioni serializzate. Da sapere:

- **Si salva una copia**: nome della classe e valore dei campi (numeri, testi, booleani, array, record, altri
  oggetti della pagina). Ciò che cambi dopo va riassegnato (`Session['carrello'] := Carrello`), e ogni lettura
  dà un oggetto nuovo. Il costruttore non viene rieseguito.
- **La classe va dichiarata dove la vedono tutte le pagine che usano l'oggetto**: `before.psp` o un file
  incluso. Chi legge deve avere una classe con lo stesso nome, altrimenti l'errore lo dice. I metodi non si
  salvano: valgono quelli della pagina che legge.
- Se la classe cambia fra un salvataggio e una lettura, un campo nuovo parte dal valore iniziale e uno
  tolto (o che ha cambiato tipo) si ignora.
- Una chiave mai scritta dà `nil`. Per `Application`, leggere, cambiare e riscrivere fra `Lock` e `Unlock`.
- Non si conserva un oggetto che contiene sé stesso (o più di 32 oggetti uno dentro l'altro), né uno che tiene
  un oggetto del server (`TProdotto`, una query): l'errore nomina il campo. Due campi che tengono lo stesso
  oggetto tornano come due oggetti distinti.
- Vale il tetto di ogni sessione (64 kB), e con `--sessions` l'oggetto sopravvive al riavvio.
- **Lo rilegge solo una pagina.** Il codice compilato (controller, modelli, oggetti del sito) non conosce le
  classi delle pagine: se legge quella chiave riceve un errore. Ciò che un controller deve leggere o decidere
  (il carrello di un negozio) conviene tenerlo in una classe compilata.

Una classe può **estenderne un'altra**: ne prende campi e metodi, ne aggiunge, e ridefinisce quelli che la
base ha dichiarato `virtual`.

```
<%!
  type
    TFigura = class
      Nome: string;
      constructor Create(const Come: string);
      function Area: Double; virtual; abstract;
      function Descrizione: string;
    end;

    TRettangolo = class(TFigura)
      Base, Altezza: Double;
      constructor Create(Larga, Alta: Double);
      function Area: Double; override;
    end;

  constructor TFigura.Create(const Come: string);
  begin
    Nome := Come;
  end;

  function TFigura.Descrizione: string;
  begin
    Result := Nome + ' di area ' + FormatFloat('0.00', Area);
  end;

  constructor TRettangolo.Create(Larga, Alta: Double);
  begin
    inherited Create('rettangolo');
    Base := Larga;
    Altezza := Alta;
  end;

  function TRettangolo.Area: Double;
  begin
    Result := Base * Altezza;
  end;

  var Figura: TFigura;
%>
<% Figura := TRettangolo.Create(2, 3.5); %>
<%= Figura.Descrizione %>
```

- `virtual;` nella base e `override;` nella classe che estende: vale il metodo della classe **dell'oggetto**,
  anche se la variabile è del tipo della base e anche quando a chiamarlo è un metodo della base (sopra,
  `Descrizione` usa l'`Area` del rettangolo). L'intestazione dev'essere la stessa. Le due parole si scrivono
  solo dentro la classe, non dove si scrive il corpo.
- Un metodo ridichiarato **senza** `override` nasconde quello della base: vale il tipo della variabile.
- `virtual; abstract;` dichiara un metodo senza corpo, da ridefinire; chiamarlo su un oggetto che non l'ha
  ridefinito è un errore d'esecuzione.
- `inherited Metodo(…)` chiama il metodo della base sullo stesso oggetto; `inherited;` da solo chiama quello
  con lo stesso nome e gli stessi argomenti (e non fa nulla se la base non ce l'ha). Il costruttore della base
  si chiama così, dal costruttore.
- Dove serve un oggetto della base va bene uno di una classe che la estende (variabili, parametri, array).
  Al contrario, `Rettangolo := Figura` riesce solo se l'oggetto è davvero un rettangolo, altrimenti è un
  errore d'esecuzione; `Figura is TRettangolo` lo chiede prima. `as` e la conversione `TRettangolo(Figura)`
  non ci sono.
- `TNuova = class(TBase);` dichiara una classe uguale alla base, con un altro nome.

Un sito intero che usa le classi nelle viste è `examples/bottega`: in `views/before.psp` i campi dei
moduli sono una classe `TCampo` con due classi che la estendono, e ogni vista scrive
`TCampoTesto.Create('nome', 'Nome', 'text').Scrivi`. Lì la scheda di un prodotto mostra anche i «Visti di
recente»: un oggetto `TVisti` tenuto in `Session`, come spiegato sopra.

**Visibilità e proprietà.** Dentro la classe `private`, `protected` e `public` aprono una sezione; senza
nulla i membri sono pubblici.

```
<%!
  type
    TConto = class
    private
      FSaldo: Double;
      FNome: string;
      procedure ScriviNome(const Nuovo: string);
    public
      function Versa(Quanto: Double): Boolean;
      property Saldo: Double read FSaldo;
      property Nome: string read FNome write ScriviNome;
    end;
%>
```

- `private`: il membro si usa solo nei metodi di quella classe. `protected`: anche nei metodi delle classi
  che la estendono. Usarlo altrove è un errore di compilazione, con riga e colonna.
- `property Nome: Tipo read … write …;` dà un nome pubblico a un dato: dopo `read` va un campo dello stesso
  tipo o una funzione senza parametri, dopo `write` un campo o una procedura con un solo parametro. Senza
  `write` la proprietà si legge soltanto (sopra, il saldo cambia solo con `Versa`).
- Chi usa l'oggetto scrive `Conto.Nome := 'Ada'` e `Conto.Saldo` come per un campo; se dietro c'è un metodo
  viene chiamato, e se è `virtual` vale quello della classe dell'oggetto.

**Interfacce.** Un'interfaccia dice che cosa un oggetto sa fare, senza dire come: è un elenco di intestazioni
di procedure e funzioni. Le classi che la realizzano non devono avere altro in comune, e una variabile del
tipo dell'interfaccia tiene un oggetto di una qualunque di loro.

```
<%!
  type
    IVoce = interface
      function Titolo: string;
      function Importo: Double;
    end;

    TArticolo = class(IVoce)
      Nome: string;
      Prezzo: Double;
      function Titolo: string;
      function Importo: Double;
    end;

    TSpedizione = class(IVoce)
      Chili: Integer;
      function Titolo: string;
      function Importo: Double;
    end;

  { … i corpi dei metodi … }

  var Conto: array of IVoce; Giro: Integer;
%>
<% for Giro := 0 to Length(Conto) - 1 do begin %>
<%= Conto[Giro].Titolo %>: <%= FormatFloat('0.00', Conto[Giro].Importo) %>
<% end; %>
```

- La classe nomina le interfacce dopo `class(`: `class(IVoce)`, `class(TBase, IVoce, IAltra)`. La classe
  da estendere, se c'è, è una sola e va per prima.
- La classe deve avere **ogni metodo** dell'interfaccia, `public` e con la stessa intestazione; può anche
  averlo ereditato, o dichiararlo `abstract` e lasciarlo a chi la estende. Se ne manca uno, l'errore di
  compilazione dice quale, alla riga dove la classe nomina l'interfaccia.
- Chi estende una classe ne realizza anche le interfacce, senza ripeterle.
- Un'interfaccia può estenderne un'altra: `IScontabile = interface(IVoce)`.
- Il tipo dell'interfaccia si usa dove si usa una classe: variabili, parametri, risultati, campi, array.
  Da lì si chiamano solo i metodi dell'interfaccia; vale sempre il metodo della classe **dell'oggetto**.
- `Voce is IScontabile` dice se l'oggetto realizza quell'interfaccia; se sì, lo si assegna a una variabile
  di quel tipo (`Scontabile := Voce`) o della sua classe. Un oggetto che non la realizza dà un errore con la
  riga della pagina.
- Un'interfaccia non si crea (`IVoce.Create` è un errore) e non ha campi né proprietà.
- Un campo del tipo di un'interfaccia si conserva in `Session` come gli altri: torna l'oggetto con la sua classe.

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
| `Request.Id` | l'identificativo di questa richiesta: lo stesso che sta nei registri del server e nell'intestazione `X-Request-Id` della risposta (da mostrare in una pagina d'errore: «comunicaci questo codice») |
| `Request.QueryString('n')` | parametro dell'URL (`?n=…`) |
| `Request.Form('n')` | campo di un form inviato con POST; oppure campo di un corpo JSON (più sotto) |
| `Request['n']` | prima l'URL, poi il form |
| `Request.Cookies('n')` | cookie |
| `Request.QueryCount('n')`, `Request.QueryItem('n', i)` | parametri ripetuti (`?c=1&c=2`): quanti sono e l'i-esimo, da 1 |
| `Request.FormCount('n')`, `Request.FormItem('n', i)` | lo stesso per il form |
| `Request.ServerVariables('n')` | `REQUEST_METHOD`, `QUERY_STRING`, `URL`, `PATH_INFO`, `REMOTE_ADDR`, e ogni intestazione come `HTTP_USER_AGENT` |

**Corpo JSON.** Una richiesta con `Content-Type: application/json` il cui corpo è un oggetto si legge come un
form: `{"nome": "Ada", "quanti": 3, "attivo": true}` dà `Request.Form('nome')` = `Ada`, `quanti` = `3`,
`attivo` = `true`. Un campo `null` è come un campo che manca; una lista o un oggetto dentro arrivano come
testo JSON compatto (`[1,2]`). Un corpo che non è JSON valido, o non è un oggetto, riceve **400** e la pagina
non parte. A chi parla JSON gli errori del server (400, 404, 405, 500) tornano in JSON:
`{"status":404,"title":"Not Found","detail":"/indirizzo"}`. Il token dei moduli vale anche qui: va nel campo `token` del corpo.

Un parametro che manca vale `''`. Un valore che arriva alla pagina è sempre UTF-8 valido e senza il carattere zero: una
richiesta che porta altro riceve **400** e la pagina non parte (il contenuto di un file caricato, invece, è quello che è).

### Response — ciò che esce

| | |
|---|---|
| `Response.Write(x)` | scrive nella pagina |
| `Response.Redirect('altra.psp')` | manda il browser altrove e termina la pagina |
| `Response.RedirectPermanent('/nuovo')` | lo stesso, ma per sempre (301): vedi «Indirizzi fatti col nome» |
| `Response.Finish` | termina la pagina inviando ciò che è stato scritto (in ASP: `Response.End`) |
| `Response.Clear` | butta via ciò che è stato scritto finora |
| `Response.Status := '404 Not Found'` | codice di stato |
| `Response.ContentType := 'text/plain; charset=utf-8'` | tipo di contenuto |
| `Response.AddHeader('X-Nome', 'valore')` | intestazione; una di sicurezza che il server mette da sé (`X-Frame-Options`, `Referrer-Policy`, `Cross-Origin-Opener-Policy`, `Content-Security-Policy`) scelta qui vale al posto della sua |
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
| `Server.SendMail(a, oggetto, testo)` | manda un messaggio di posta, vedi «Mandare posta» |
| `Server.MailHtml(html)`, `MailReplyTo(a)`, `MailCc(a)`, `MailBcc(a)`, `MailAttach(nome, tipo, contenuto)`, `MailAttachUpload(nome)` | preparano il prossimo `SendMail`: versione HTML, a chi rispondere, copie, allegati |
| `Server.MailEnabled` | vero se il server ha la posta configurata |
| `Server.PublicUrl` | come si chiama il sito da fuori (`https://negozio.example`, senza barra finale), o `''` se chi avvia il server non l'ha detto (`--public-url`): per i collegamenti assoluti nella posta, la sitemap, `rel="canonical"`. Non usare `Host` della richiesta: lo scrive il visitatore |
| `Server.Asset('stile.css')` | l'indirizzo di un file del sito con la sua versione in fondo (`stile.css?v=…`): finché il file non cambia il browser lo tiene un anno senza richiederlo, e quando cambia l'indirizzo è un altro. Per stile, script e immagini fisse: `<link rel="stylesheet" href="<%= Server.Asset('stile.css') %>">`. Errore se non è un file che il sito serve |
| `Server.RandomToken` | un segreto casuale di 64 cifre esadecimali, ogni volta diverso: per un collegamento che vale una volta (recupero della parola, conferma di un indirizzo) |
| `Server.TokenHash(token)` | l'impronta con cui conservare quel token nella base al posto suo (SHA-256, 64 cifre esadecimali): chi legge la base non può usare i collegamenti ancora validi. Non è per le parole d'ordine: per quelle c'è `PasswordHash` |
| `Server.Route(modello, pagina)` | solo in `global.psp`, vedi «Indirizzi con parametri» |

### Session — dati di un visitatore

| | |
|---|---|
| `Session['n']` | valore (stringa) in lettura e scrittura |
| `Session.Abandon` | chiude la sessione |
| `Session.Timeout := 30` | minuti di inattività prima della scadenza (default 20) |
| `Session.SessionID` | identificativo |
| `Session.CsrfToken`, `Session.CheckCsrf(v)` | protezione dei form, vedi sotto (non aprono una sessione) |
| `Session.OnceToken`, `Session.CheckOnce(v)` | un modulo che non si può inviare due volte, vedi sotto (`OnceToken` apre la sessione) |
| `Session.Regenerate` | nuovo identificativo, stessi dati: da chiamare dopo un login riuscito |

La sessione nasce alla prima scrittura. I valori possono essere stringhe, interi, reali o booleani, e
tornano con il loro tipo: `Session['visite'] := Session['visite'] + 1`. Un valore mai scritto è la stringa
vuota: prima di farci dei conti va inizializzato (o letto con `StrToIntDef(Session['x'], 0)`).

### Log — righe nei registri del server

```
<%
  Log.Info('ordine ' + Codice + ' ricevuto');
  Log.Warn('pagamento rifiutato: ' + Motivo);
  if Log.Enabled('debug') then
    Log.Debug('carrello: ' + Riepilogo());     { il testo si compone solo se qualcuno lo legge }
%>
```

| | |
|---|---|
| `Log.Trace(s)`, `Log.Debug(s)`, `Log.Info(s)`, `Log.Warn(s)`, `Log.Error(s)` | una riga nei registri, al livello detto |
| `Log.Enabled('debug')` | vero se una riga a quel livello verrebbe scritta (`trace`, `debug`, `info`, `warn`, `error`) |

Dove vanno le righe e da quale livello lo decide chi avvia il server, non la pagina: senza altro vanno
sull'uscita del programma da `info` in su (`--quiet`: da `warn`); con `--log-config` un file dice tutto
(`TECNICO.md`, «Registri»). Ogni pagina ha il suo logger, col nome preso dal percorso: `/admin/ordini.psp`
scrive come `page.admin.ordini` (la vista di un controller come `view.…`), così nel file dei registri si
alza o si abbassa il livello di una pagina o di una cartella (`logger.x.name = page.admin`,
`logger.x.level = debug`). Ogni riga porta l'identificativo della richiesta (`Request.Id`).

- Non scrivere nei registri parole d'ordine, token, numeri di carta, né più dati personali del necessario:
  i registri si conservano e li legge chi amministra il server.
- Gli a capo e i caratteri di controllo del testo diventano `?`: una riga resta una riga, anche se il
  testo viene da un visitatore.
- Una pagina scrive al più 1000 righe per richiesta (poi un avviso, e le altre sono scartate) e un testo
  oltre 8192 byte è tagliato.
- `Log` è un nome già preso: una variabile `Log` in una pagina dà «Duplicate identifier».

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
| `Request.FileKind(i)` | il tipo **vero**, dai primi byte del file: `image/jpeg`, `image/png`, `image/gif`, `image/webp`, `application/pdf`, `application/zip`; vuoto per tutto il resto. `FileType` è solo ciò che dichiara il browser: non fidarti |
| `Request.FileImageWidth(i)`, `Request.FileImageHeight(i)` | le misure dell'immagine come si vede; 0 se non è un'immagine |
| `Request.SaveImageCropped(i, 'nome.jpg', larghezza, altezza)` | come `SaveImage`, ma il risultato ha proprio quella proporzione: riempie il riquadro e taglia al centro ciò che avanza (miniature tutte uguali) |
| `Server.ResizeUpload('originale.jpg', 'nome.jpg', larghezza, altezza)`, `Server.ResizeUploadCropped(...)` | le stesse due riduzioni partendo da un file già salvato: per rifare le misure di una foto dal suo originale |
| `Server.UploadKind('nome')`, `Server.UploadImageWidth('nome')`, `Server.UploadImageHeight('nome')` | tipo vero e misure di un file già salvato |
| `Request.SaveImage(i, 'nome.jpg', larghezza, altezza)` | salva l'immagine ridotta perché stia in quelle misure (mai ingrandita), come JPEG o PNG secondo l'estensione del nome; falso se il nome esiste, se non è un'immagine leggibile o se è troppo grande |

| `Server.UploadExists('nome')` | vero se quel file è stato salvato |
| `Server.DeleteUpload('nome')` | lo toglie; falso se non c'era |
| `Server.UploadCount`, `Server.UploadName(i)` | quanti file ci sono e il nome dell'i-esimo (da 1, in ordine di nome, le maiuscole prima delle minuscole; al più 10000) |
| `Response.SendFile('nome')` | manda il file al browser e termina la pagina; a chi ne ha già la copia uguale risponde 304, senza rimandarlo |

I file arrivano nell'ordine in cui il modulo li manda. Un file vuoto è un file (di zero byte); un campo file
lasciato vuoto non conta. Un modulo arrivato a metà riceve 400 senza che la pagina venga eseguita.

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
| `DB.Param('nome', valore)` | valore di `:nome`: stringa, intero, reale, booleano (salvato come 0/1), `TDate`, `TTime`, `TDateTime` |
| `DB.ParamNull('nome')` | `:nome` vale NULL |
| `DB.Execute` | esegue insert, update, delete…; restituisce quante righe ha toccato |
| `DB.EOF`, `DB.Next` | scorrono le righe di una select (la prima chiamata la esegue) |
| `DB.Field('col')`, `DB.FieldInt('col')`, `DB.FieldFloat('col')` | valore della colonna nella riga corrente |
| `DB.FieldDate('col')`, `DB.FieldTime('col')`, `DB.FieldDateTime('col')`, `DB.FieldInstant('col')` | la colonna come `TDate`, `TTime`, `TDateTime`, `TInstant` (vedi «Date e ore») |
| `DB.FieldIsNull('col')` | vero se la colonna è NULL (`Field` darebbe `''`) |
| `DB.FieldCount`, `DB.FieldName(i)` | colonne del risultato, da 1 |
| `DB.BeginTransaction('base')`, `DB.Commit('base')`, `DB.Rollback('base')` | più istruzioni che valgono tutte o nessuna |
| `DB.LastId('base')` | l'identificativo generato dall'ultimo `insert` di questa pagina |
| `DB.Query('base', sql)` | un'altra istruzione, indipendente da quella di `DB.Prepare`: vedi sotto |

Tre cose da sapere:

- **I valori si passano sempre con `:nome` e `DB.Param`.** Un'istruzione SQL che contiene un apice (`'`) viene
  rifiutata: scrivere `'… where nome = ''' + x + ''''` non è possibile, ed è voluto.
- **Ciò che si rilegge dalla base è ancora testo dell'utente**: va scritto con `Server.HTMLEncode`.
- Una transazione aperta e non confermata viene annullata quando la pagina finisce, anche per un errore.

- Con PostgreSQL e MySQL la connessione resta aperta e serve altre pagine: non lasciarci impostazioni
  (`SET …`) o tabelle temporanee contando che spariscano.
- Un'istruzione che dura più di 5 secondi viene interrotta (su MySQL di Oracle solo le
  `select`): la pagina riceve un errore e, se era in una transazione, nulla resta scritto.

- **`DB.Prepare` chiude l'istruzione precedente.** Per interrogare o scrivere la base mentre si scorrono le
  righe di un'altra select si usa `DB.Query`, che restituisce un oggetto con gli stessi metodi di `DB`
  (`Param`, `ParamNull`, `Execute`, `EOF`, `Next`, `Field…`) più `Close`:

  ```
  <%! var q: TPspQuery; %>
  <%
    DB.Prepare('negozio', 'select id, nome from categorie order by nome');
    while not DB.EOF do
    begin
      q := DB.Query('negozio', 'select count(*) as n from prodotti where categoria_id = :c');
      q.Param('c', DB.FieldInt('id'));
      Write(Server.HTMLEncode(DB.Field('nome')) + ': ' + q.Field('n') + '<br>');
      q.Close;
      DB.Next;
    end;
  %>
  ```

  `Close` va chiamata quando l'istruzione non serve più (dentro un ciclo, a ogni giro): ne possono restare
  aperte al più 32. Non serve dopo `Execute`, né a fine pagina. Valgono le stesse regole di `DB.Prepare`
  (niente apici) e la stessa transazione della pagina.
- `DB.LastId` vale per gli `insert` fatti dalla stessa pagina; con PostgreSQL è un errore chiederlo prima di
  un `insert` che generi un identificativo.
- La connessione alla base non è nuova a ogni pagina: il server la tiene e la dà alla pagina successiva. Ciò
  che una pagina lascia sulla connessione (un `PRAGMA`, una tabella temporanea) lo trova chi arriva dopo:
  una pagina non conti su una connessione pulita, e non lasci nulla dietro di sé.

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

### Le tabelle: meglio le migrazioni

Per le tabelle c'è un modo più adatto di `create table if not exists` in `global.psp`, che sa creare ma non
cambiare: una cartella di file SQL numerati, fuori dalla radice, che il server applica all'avvio una volta
sola e nell'ordine dei numeri (`--migrations=messaggi=CARTELLA`, dove `messaggi` è il nome della base; un
sito col file del sito la dichiara lì: `<migrations db="messaggi" path="migrazioni"/>`).

    migrazioni/001_messaggi.sql      create table messaggi (id integer primary key, testo text);
    migrazioni/002_autore.sql        alter table messaggi add column autore text not null default '';

Ogni cambio dello schema è un file nuovo in coda: un file già applicato non si modifica (il server se ne
accorge e non parte). Un file è SQL puro, più istruzioni separate dal punto e virgola, eseguite insieme o per
niente; qui i testi fra apici si scrivono normalmente. Se un file fallisce il server non parte e dice file e
riga. `--migrate-status` dice a che punto è la base senza toccarla. Quando `global.psp` parte le
migrazioni sono già applicate. I particolari sono in `TECNICO.md`, «Migrazioni».

Dove l'SQL non basta (un valore ricavato con una funzione, una data contata da oggi) la migrazione si scrive
in Pascal: un file `.psp` nella stessa cartella e nella stessa numerazione.

    migrazioni/003_sigle.psp
    <%
      DB.Prepare('messaggi', 'select id, autore from messaggi');
      while not DB.EOF do
      begin
        Sigla := DB.Query('messaggi', 'update messaggi set sigla = :s where id = :id');
        Sigla.Param('s', UpperCase(DB.Field('autore')));
        Sigla.Param('id', DB.FieldInt('id'));
        Sigla.Execute;
        DB.Next;
      end;
    %>

(`Sigla: TPspQuery` va dichiarata in un blocco `<%! %>`.) Vale ciò che vale per `global.psp`: nessun
visitatore, nessuna risposta. In più, la transazione è del server: qui `DB.BeginTransaction`, `DB.Commit`
e `DB.Rollback` non si usano; se la pagina finisce bene tutto è confermato insieme, se fallisce non resta nulla.

## Indirizzi con parametri

In `global.psp` si possono dare alle pagine indirizzi senza `.psp` e senza `?`:

```
<%
  Server.Route('/prodotto/{id}', '/prodotto.psp');
  Server.Route('/blog/{anno}/{titolo}', '/articolo.psp');
%>
```

`/prodotto/42` esegue `prodotto.psp`, che legge il parametro con `Request.QueryString('id')`, come se
l'indirizzo fosse `prodotto.psp?id=42` (che continua a funzionare). Da sapere:

- un file vero a quell'indirizzo ha la precedenza; fra i modelli vince il primo definito;
- un `{nome}` vale un solo segmento, non vuoto; il valore arriva già decodificato (`caff%C3%A8` → `caffè`) ed
  è testo dell'utente come ogni altro parametro; se il visitatore aggiunge `?id=…` vince quello dell'indirizzo;
- la pagina deve esistere, altrimenti il server non parte; gli indirizzi si definiscono solo in `global.psp`
  (al più 200) e cambiano solo riavviando il server;
- a `/prodotto/42` i collegamenti relativi (`stile.css`, `carrello.psp`) puntano dentro `/prodotto/`: conviene
  mettere `<base href="/">` nella testata oppure scriverli dalla radice (`/stile.css`).

### Indirizzi fatti col nome, per i motori di ricerca

Per avere `/giardino/cesoie-da-potatura` al posto di `/prodotto/24` bastano gli indirizzi con parametri e
due funzioni:

- `UrlSlug('Cesoie da potatura')` dà `cesoie-da-potatura`: minuscole, lettere accentate ridotte alla lettera
  base (`Caffè` → `caffe`), tutto il resto un trattino, al più 80 caratteri. Va calcolato **quando si
  inserisce la riga** e salvato nella base in una colonna con indice unico, non ricalcolato a ogni pagina:
  così il prodotto si cerca per quella colonna. Due nomi possono dare lo stesso risultato (si aggiunge il
  numero) e un nome senza lettere latine dà `''`. Se poi il nome cambia l'indirizzo salvato resta quello:
  per i motori di ricerca è un bene; chi lo vuole cambiare deve rimandare dal vecchio al nuovo.
- `Response.RedirectPermanent(indirizzo)` è come `Response.Redirect` ma risponde 301: dice ai motori di
  ricerca che il vecchio indirizzo è sostituito dal nuovo.

```
<% { global.psp: i modelli più precisi prima, quello generico per ultimo }
  Server.Route('/prodotto/{id}', '/prodotto.psp');
  Server.Route('/{cat}/{slug}', '/prodotto.psp');
%>
```

La pagina cerca il prodotto per `cat` e `slug`; se è stata chiamata col numero, lo cerca per numero e
rimanda con `Response.RedirectPermanent` all'indirizzo ufficiale; se non lo trova risponde
`Response.Status := '404 Not Found'`. Nella testata conviene dichiarare l'indirizzo ufficiale con
`<link rel="canonical" href="…">`. Un modello generico come `/{cat}/{slug}` cattura ogni indirizzo di due
pezzi che non sia un file: è la pagina a dover rispondere 404 per quelli che non conosce. Esempio completo:
`examples/emporio` (`global.psp`, `prodotto.psp`).

## Pagine come viste di un controller

Un sito può anche essere fatto a strati (MVC): classi Pascal compilate nel programma (i *controller*)
leggono la richiesta e interrogano la base, e le pagine mostrano soltanto gli oggetti ricevuti. Le pagine
allora sono *viste* e stanno in una cartella fuori dalla radice del sito, indicata al server con
`--views=CARTELLA`: il browser non le può chiedere, le mostra solo un controller. Una vista è una pagina
come le altre; per convenzione non usa `DB` né `Request`, solo gli oggetti del sito. Per le viste valgono
il `before.psp` e le inclusioni della cartella delle viste, non quelli della radice. Come si scrivono i
controller: `doc/OGGETTI.md`; esempio: `examples/bottega`.

Vale anche senza `--views`: nella radice, **ciò che comincia con `_` non si può richiedere dal browser**,
ma si può includere e un controller lo può mostrare.

## Codice comune a tutte le pagine

Se nella radice c'è un file `before.psp`, il server lo mette in testa a ogni pagina, come se ciascuna
cominciasse con `<!--#include virtual="/before.psp"-->`. Le sue dichiarazioni (`<%! … %>`) sono quindi
disponibili ovunque, e il suo codice gira prima di quello della pagina: può controllare che il visitatore
sia entrato e, se no, mandarlo altrove con `Response.Redirect` (la pagina allora non gira).

```
<%!
function Html(const Testo: string): string;
begin
  Result := Server.HTMLEncode(Testo);
end;
%><%
  if (Session['utente'] = '') and (Request.ServerVariables('PATH_INFO') <> '/entra.psp') then
    Response.Redirect('/entra.psp');
%>
```

Attenzione:

- **un errore in `before.psp` è un errore di tutte le pagine**, comprese `404.psp` e `500.psp`: il visitatore
  vede l'errore generico del server. Dopo ogni modifica conviene aprire subito una pagina; meglio tenerci
  poche cose, e semplici;
- vale anche per le pagine d'errore: un `Response.Redirect` scritto lì scatta anche su un indirizzo
  inesistente, se non lo si esclude;
- non vale per `global.psp`, che gira senza visitatore;
- ciò che scrive fuori dai blocchi (anche un a capo) esce in testa a ogni pagina: chiudere un blocco e
  aprire il successivo sulla stessa riga (`%><%`);
- nessun visitatore può richiederla.

## Mandare posta

```
<%
  if Server.MailEnabled then
    if not Server.SendMail(Email, 'Ordine ricevuto', 'Grazie, il tuo ordine è il n. ' + Codice) then
      Write('Non siamo riusciti a mandarti la conferma.');
%>
```

`Server.SendMail(destinatario, oggetto, testo)` manda un messaggio di testo (UTF-8) a un indirizzo,
dal mittente scelto da chi avvia il server (`--mail-from`). Restituisce falso se la consegna non riesce: la
pagina prosegue e decide che fare. Sono invece errori della pagina: posta non configurata (per questo c'è
`Server.MailEnabled`), destinatario che non è un indirizzo solo e ben formato, oggetto vuoto, con un a capo
o oltre 200 byte, testo oltre 256 KB, più di 5 messaggi nella stessa pagina. Un indirizzo scritto dal
visitatore si può passare così com'è: se contiene altro oltre a un indirizzo è rifiutato.

Un modulo pubblico che manda posta a un indirizzo scelto dal visitatore può essere usato per infastidire
altri: va protetto con il token dei moduli e, se serve, con un limite per visitatore tenuto in sessione.

### HTML, copie e allegati

Ciò che un messaggio ha in più del testo si **prepara prima** di `SendMail`, e vale per quel messaggio
soltanto (riuscito o no): il `SendMail` dopo riparte da un messaggio di solo testo.

```
<%
  Server.MailHtml('<p>Grazie, il tuo ordine è il n. <b>' + Server.HTMLEncode(Codice) + '</b>.</p>');
  Server.MailReplyTo('assistenza@example.org');
  Server.MailBcc('archivio@example.org');
  Server.MailAttach('ordine-' + Codice + '.csv', 'text/csv', Righe);
  Server.MailAttachUpload('condizioni.pdf');
  Server.SendMail(Email, 'Ordine ricevuto', 'Grazie, il tuo ordine è il n. ' + Codice);
%>
```

| Metodo | Che cosa prepara |
|---|---|
| `Server.MailHtml(html)` | la versione HTML, accanto al testo di `SendMail`: chi legge vede l'una o l'altra, secondo il suo programma. Il testo va scritto lo stesso, e bene: c'è chi legge solo quello |
| `Server.MailReplyTo(indirizzo)` | a chi va la risposta di chi riceve, se non al mittente del sito |
| `Server.MailCc(indirizzo)`, `Server.MailBcc(indirizzo)` | una copia, e una copia nascosta (gli altri non la vedono); una chiamata per indirizzo, al più 10 in tutto |
| `Server.MailAttach(nome, tipo, contenuto)` | un allegato fatto dalla pagina: il nome che vedrà chi riceve, il tipo (`'text/csv'`, `'application/pdf'`; `''` = dall'estensione del nome), il contenuto |
| `Server.MailAttachUpload(nome)` | un file della cartella dei caricati (`--uploads`), col suo nome |

Al più 5 allegati e 10 MB in tutto per messaggio; l'HTML al più 256 KB, come il testo. Un indirizzo che
non è un indirizzo, un nome d'allegato con una barra o un a capo, un file che non c'è sono errori della
pagina, come per `SendMail`. Da ricordare:

- **nell'HTML i valori vanno passati da `Server.HTMLEncode`**, come in una pagina: ciò che ha scritto il
  visitatore (un nome, una nota) finirebbe altrimenti come HTML nella posta di chi riceve;
- le immagini dentro l'HTML non si allegano «in linea»: si mettono con un indirizzo assoluto
  (`Server.PublicUrl`), e molti programmi di posta le mostrano solo se chi legge lo chiede;
- un indirizzo scelto dal visitatore **non va messo in copia** senza i limiti di cui sopra: ogni copia
  è una lettera in più che parte a nome del sito;
- un relay può rifiutare un messaggio troppo grande per lui: la pagina riceve falso e il motivo è nei
  registri.

Dove va la posta lo decide chi avvia il server, non la pagina: una cartella, il relay della macchina, o
un fornitore di posta raggiunto col TLS e con utente e parola d'ordine (`--mail`, `--mail-ca`,
`--mail-password-file`: `TECNICO.md`, «Posta»). Se il relay rifiuta, la pagina riceve falso e il motivo
è nei registri del server.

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
Due cose da sapere: dopo un riavvio del
server i moduli aperti da chi non aveva una sessione vanno ricaricati; un modulo mostrato prima che la
sessione nascesse resta valido anche dopo.

### Un modulo che non si invia due volte

Un doppio clic su «Conferma», o il tasto «indietro» seguito da un altro invio, ripetono la stessa richiesta: due
ordini invece di uno. `Session.OnceToken` dà un token nuovo ogni volta che lo chiedi; `Session.CheckOnce(v)` è
vero la prima volta che lo riceve e mai più, anche se i due invii arrivano insieme.

```
<form method="post" action="ordina.psp">
  <input type="hidden" name="token" value="<%= Session.CsrfToken %>">
  <input type="hidden" name="once" value="<%= Session.OnceToken %>">
  …
</form>
```

```
<%
  if not Session.CheckOnce(Request.Form('once')) then
  begin
    Response.Redirect('ordini.psp');   { già ricevuto: si mostra l'esito, non si rifà }
    Response.Finish;
  end;
%>
```

Non sostituisce `CheckCsrf`: si usano tutti e due. `OnceToken` apre una sessione (il token sta lì), quindi va
nei moduli che fanno qualcosa che non si deve ripetere, non in ogni pagina. Una sessione ne tiene sedici:
chi apre un diciassettesimo modulo senza inviare gli altri trova scaduto il più vecchio. Se il modulo torna con
un errore (un campo sbagliato), il token è già usato: nel mostrarlo di nuovo se ne chiede un altro.

## Date e ore

Le date sono quelle di Blaise (unità `DateUtils`): cinque tipi distinti, fatti di numeri interi, ognuno con un
significato solo. Non c'è una data come numero reale.

| Tipo | Che cos'è | Campi | Metodi |
|---|---|---|---|
| `TDate` | un giorno del calendario, senza ora | `Year`, `Month`, `Day` | `DayOfWeek` (1 = lunedì … 7 = domenica), `IsLeapYear`, `DaysInMonth`, `ToString` (`2026-12-19`) |
| `TTime` | un'ora del giorno | `Hour`, `Minute`, `Second`, `Nanosecond` | `ToString` (`18:05:00`), `ToStringNano` |
| `TDateTime` | giorno e ora, senza fuso | `Date` (un `TDate`), `Time` (un `TTime`) | `ToString` (`2026-12-19T18:05:00`) |
| `TInstant` | un punto preciso nel tempo, in ora universale | `Nanoseconds` (dal 1970) | `ToUtcDateTime`, `ToLocalDateTime(fuso)`, `ToUnixSeconds`, `ToUnixMillis`, `ToString` (`2026-12-19T17:05:00Z`), `ToStringOffset(fuso)`, `Subtract(altro)` (una durata), `AddDuration(d)`, `SubtractDuration(d)`, `IsAfter(altro)`, `IsBefore(altro)`, `Equals(altro)` |
| `TDuration` | un intervallo, anche negativo | `Nanoseconds` | `TotalSeconds`, `TotalMilliseconds`, `TotalMinutes`, `TotalHours`, `TotalDays`, `IsNegative`, `Abs`, `ToString` (`PT3H25M10S`) |
| `TTimeZoneOffset` | la distanza dall'ora universale | `TotalSeconds` | `Hours`, `Minutes`, `ToString` (`+01:00`, `Z`) |

```
<%! var Oggi, Scadenza: TDate; Adesso: TDateTime; %>
<%
  Adesso := LocalNow(SystemOffset());          { giorno e ora del server }
  Oggi := Adesso.Date;
  Scadenza := DateAddDays(Oggi, 30);
  Scadenza.Day := 1;                           { i campi si assegnano; Oggi non cambia }
%>
<p>Oggi è il <%= FormatDateTime('dd"/"mm"/"yyyy', Oggi) %>, sono le <%= Adesso.Time.ToString() %>.</p>
<% if DateBefore(Oggi, Scadenza) then begin %><p>Scade il <%= Scadenza.ToString() %>.</p><% end; %>
```

- **Costruire:** `MakeDate(anno, mese, giorno)`, `MakeTime(ore, minuti, secondi)`, `MakeTimeNano`,
  `MakeDateTime(data, ora)`, `MakeInstantUtc(data, ora)`, `MakeInstantLocal(data, ora, fuso)`,
  `MakeInstantUnix(secondi)`, `MakeInstantUnixMillis`, `MakeDurationSeconds`, `MakeDurationMillis`,
  `MakeDurationNanos`, `MakeOffset(ore, minuti)`.
- **Adesso:** `InstantNow` (l'istante), `LocalNow(fuso)` (giorno e ora in quel fuso), `SystemOffset` (il fuso del
  server). Oggi: `LocalNow(SystemOffset()).Date`.
- **Leggere un testo** (solo ISO 8601): `ParseDate('2026-12-19')`, `ParseTime('18:05:00')`,
  `ParseDateTime('2026-12-19T18:05:00')`, `ParseInstant('2026-12-19T18:05:00+01:00')`, `ParseDuration('PT90M')`,
  `ParseOffset('+01:00')`. Un testo che non ha quella forma è un errore della pagina (si prende con
  `try … except`). **Non controllano che la data esista**: `ParseDate('2026-02-30')` e `MakeDate(2026, 2, 30)`
  danno un `TDate` col giorno 30, come in Blaise, e ciò che segue il testo non è guardato.
- **Controllare** (funzioni nostre, Blaise non le ha): `IsDate(testo)`, `IsTime(testo)`, `IsDateTime(testo)`
  sono vere se il testo è proprio `2026-12-19`, `18:05:00`, `2026-12-19T18:05:00`, senza altro in coda, e la
  data esiste; `IsValidDate(d)`, `IsValidTime(t)`, `IsValidDateTime(m)` lo dicono di un valore costruito con
  `MakeDate` o cambiato un campo alla volta. Un campo di un modulo si controlla prima di leggerlo:
  `if IsDate(Request.Form('nascita')) then Nascita := ParseDate(Request.Form('nascita'))`. Un
  `<input type="time">` manda `18:05`, senza secondi: si aggiunge `':00'`.
- **Calcolare:** `DateAddDays(d, n)`, `DateAddMonths`, `DateAddYears`, `DateDiffDays(a, b)` (giorni da `a` a
  `b`), `DurationAdd`, `DurationSubtract`, `DurationNegate`, `IsLeapYear(anno)`, `DaysInMonth(anno, mese)`,
  `DayOfWeek(d)`. `DateAddDays` e `DateDiffDays` valgono per gli anni dal 1678 al 2262 (in Blaise passano per un
  istante, che è un numero di nanosecondi): fuori da lì danno una data sbagliata, senza errore.
- **Confrontare:** `DateEquals(a, b)`, `DateBefore`, `DateAfter`; per gli istanti `IsAfter`, `IsBefore`,
  `Equals`. Due date non si confrontano con `=` o `<`.
- **Per chi legge:** `FormatDateTime(formato, valore)` con un `TDate`, un `TTime` o un `TDateTime` (è l'unica
  funzione che Blaise non ha): `FormatDateTime('dd"/"mm"/"yyyy hh":"nn', Adesso)`. Nel formato `d`, `m`, `y`,
  `h`, `n` (minuti), `s`, i nomi di giorni e mesi (`dddd`, `mmmm`, in inglese); `/` e `:` sono sostituiti
  dai separatori del sistema: per averli alla lettera vanno fra virgolette.
- Una variabile di questi tipi è un valore: assegnarla la copia, e cambiare un campo della copia non tocca
  l'originale. `<%= %>` non scrive una data: si scrive `Data.ToString()` o `FormatDateTime`. In `Session` e
  `Application` si conserva il testo (`Data.ToString()`) e si rilegge con `ParseDate`.
- Un metodo senza argomenti si può scrivere con o senza parentesi (`Data.ToString`, `Data.ToString()`).
- Gli oggetti del sito (quelli compilati nel programma) possono avere proprietà e metodi con questi tipi:
  `Ordine.Creato.Date.Year`, `FormatDateTime('dd/mm/yyyy', Nota.Creata)` (`OGGETTI.md`, «Tipi ammessi»).

Con una base di dati: `DB.Param('giorno', Data)` accetta un `TDate`, un `TTime` o un `TDateTime` (su PostgreSQL arriva
col suo tipo, e nell'SQL non serve `cast`; alle altre basi come testo ISO: `2026-12-19`, `18:05:00`,
`2026-12-19 18:05:00`); `DB.FieldDate('col')`,
`DB.FieldTime('col')` e `DB.FieldDateTime('col')` leggono una colonna di data o un testo ISO, di qualsiasi
anno (`FieldDate` di un'ora e `FieldTime` di una data senza ora sono un errore). Di una colonna nulla danno un errore: prima si chiede `DB.FieldIsNull('col')`. La data zero (`MakeDate(0, 0, 0)`, ciò che resta di un campo di data lasciato vuoto in un oggetto del sito) parte come `NULL`. `DB.FieldFloat` di una data è un errore.

Un **istante** (`TInstant`) è un punto nel tempo, senza fuso: `DB.Param('visto', InstantNow())` lo manda come ora
universale (su PostgreSQL è un `timestamptz`, altrove il testo ISO), e `DB.FieldInstant('col')` lo rilegge. Di una
colonna `timestamptz` dà l'istante esatto, qualunque sia il fuso della sessione; di una colonna senza fuso prende
data e ora come ora universale, cioè ciò che `DB.Param` vi aveva scritto. Vale per gli anni dal 1678 al 2261: fuori
da lì è un errore, e la colonna si legge con `DB.FieldDateTime`.

**Attenzione alle colonne senza fuso** (MySQL, MariaDB, SQLite, e `timestamp` di PostgreSQL): `DB.FieldInstant` non
può sapere in che fuso è stata scritta l'ora. Se la pagina vi ha salvato l'ora locale (`LocalNow(SystemOffset())`) e
poi la rilegge con `DB.FieldInstant`, l'istante è sbagliato di una o due ore, senza errore. La regola: in una
colonna che si rilegge con `DB.FieldInstant` si scrive sempre un `TInstant` (o l'ora universale), mai l'ora locale.

## Funzioni disponibili

- **Stringhe:** `Length`, `Copy`, `Pos`, `Delete`, `Insert`, `Trim`, `UpperCase`, `LowerCase`, `Chr`, `Ord`.
- **Testo UTF-8:** `Utf8Length(s)` e `Utf8Copy(s, da, quanti)` contano i caratteri; `Length` e `Copy` contano
  i byte (`Length('caffè')` dà 6).
- **Numeri:** `IntToStr`, `StrToInt`, `StrToIntDef`, `StrToFloat`, `FloatToStr`, `FormatFloat('0.00', x)`,
  `Round`, `Trunc`, `Abs`, `Inc`, `Dec`.
- **Numeri da mostrare:** `FormatNumber(x, decimali, sepDecimali, sepMigliaia)`:
  `FormatNumber(1234.5, 2, ',', '.')` dà `1.234,50`. Per gli importi tenuti in centesimi
  `FormatMoney(centesimi, ',', '.')`: `FormatMoney(123450, ',', '.')` dà `1.234,50` (non usare
  `centesimi / 100`: fra due interi `/` è una divisione intera).
- **Valori casuali:** `RandomToken` dà 32 cifre esadecimali non prevedibili (codici d'ordine, collegamenti
  di conferma); `RandomNumber(n)` un intero fra 0 e n − 1.
- **Foto caricate:** non mostrare mai l'originale (se lo tieni per rifare le misure con
  `Server.ResizeUpload`, non servirlo: ha ancora i dati della fotocamera). Controlla `Request.FileKind(i)`, poi chiama
  `Request.SaveImage` una volta per ogni misura che ti serve (per esempio 160 per le miniature, 600 e 1200
  per le pagine): l'immagine viene decodificata e riscritta, quindi ciò che non è davvero un'immagine non
  si salva, la foto del telefono esce dritta e i dati della fotocamera (posizione compresa) non passano.
  Legge JPEG, PNG, GIF e WebP; scrive `.jpg` (la trasparenza diventa bianco) o `.png`. Limiti: 8 milioni
  di punti per PNG, GIF, WebP e JPEG progressivi, 50 milioni per gli altri JPEG. SVG non è fra le
  immagini accettate: può contenere script.
- **Parole d'ordine:** nella base si salva `PasswordHash(parola)`, mai la parola; all'accesso
  `PasswordCheck(parolaScritta, improntaSalvata)`. L'impronta è lenta di proposito (circa due decimi di
  secondo) e ogni volta diversa. Dopo un accesso riuscito chiama `Session.Regenerate`.
- **Limite ai tentativi:** `Server.RateLimit('accesso:' + Request.ServerVariables('REMOTE_ADDR'), 5, 300)`
  conta un tentativo e dà falso quando sono più di 5 in 300 secondi: allora rispondi 429 senza controllare
  nulla. `Server.RateRetryAfter(chiave)` dice fra quanti secondi si riparte, `Server.RateClear(chiave)`
  azzera (dopo un accesso riuscito). Il conto è del server, non della sessione. Dietro un proxy serve
  `--trust-proxy`, altrimenti `REMOTE_ADDR` è l'indirizzo del proxy e tutti contano insieme.
- **Avvisi per la pagina successiva:** `SetFlash('avviso', 'Salvato.')` prima di `Response.Redirect`; la
  pagina d'arrivo lo legge con `Flash('avviso')`, una volta sola (alla lettura sparisce; vuoto se non c'è).
  Sta nella sessione: `SetFlash` la apre, `Flash` no.
- **Indirizzi:** `UrlSlug(s)`, vedi «Indirizzi fatti col nome».
- **Codici QR:** `QrCode(testo)` dà il codice QR di un testo (un indirizzo, di solito) come disegno SVG, da
  scrivere nella pagina com'è: `<div class="qr"><%= QrCode('https://example.com/') %></div>`. Il disegno è nero
  su bianco, col bordo chiaro che i lettori vogliono, quattro punti per quadretto: la misura a video si dà col
  CSS (`.qr svg { width: 12rem; height: 12rem; }`), e non va deformato né colorato chiaro su scuro. Il secondo
  argomento, se c'è, è quanto del codice può rovinarsi restando leggibile: `'L'` (7%), `'M'` (15%, quello
  usato se non lo si dice), `'Q'` (25%), `'H'` (30%); più correzione, più quadretti. Il testo va com'è, in
  UTF-8, fino a 2 331 byte col livello `M` (2 953 con `L`, 1 273 con `H`): più è lungo, più il codice è fitto
  e difficile da inquadrare (un indirizzo di cento caratteri si legge bene). Testo vuoto, troppo lungo o
  livello sconosciuto sono un errore della pagina. Il testo finisce nel disegno: non metterci ciò che non
  deve vedere chi guarda lo schermo.
- **Controlli dei campi:** `IsEmail(s)` (la forma, non l'esistenza della casella: prima della `@` lettere, cifre e i segni dello standard, in pezzi divisi da un punto solo; dopo, un nome di dominio che finisce con un dominio di primo livello esistente, anche con lettere accentate, come `ada@münchen.de`; `ada@gmail.cmo` e `ada@prova.example` sono rifiutati), `IsDigits(s)`,
  `OnlyChars(s, ammessi)` (vero se `s` non è vuota e ha solo caratteri di `ammessi`). Gli altri controlli si chiamano **per nome**: `IsValid(tipo, s)` (vero o falso), `ValueFault(tipo, s)` (il motivo del rifiuto, una parola che non cambia: `format`, `checkdigit`, `tld`, `min`…; vuoto se il valore va bene), `ValueMessage(tipo, s)` (il testo da mostrare a chi ha sbagliato), `CleanValue(tipo, s)` (il valore in una forma sola: `CleanValue('iban', 'it60 x054…')` dà l'IBAN senza spazi e in maiuscole, `CleanValue('decimal', '12,50')` dà `12.50`, `CleanValue('itphone', '06 1234 5678')` dà `+390612345678`; vuoto se il valore non va bene). I tipi: `email`, `url`, `domain`, `ip`, `ipv4`, `ipv6`, `iban`, `creditcard`, `isbn`, `issn`, `isin`, `ean13`, `ean8`, `upca`, `integer`, `decimal`, `percent`, `currency`, `date`, `time`, `datetime`, `ittaxcode` (codice fiscale), `itvat` (partita IVA), `itpostcode` (CAP), `euvat` (partita IVA con le due lettere del paese), `phone`, `itphone` (mette `+39` se manca), più quelli che il sito aggiunge; un tipo che non c'è è un errore della pagina. Due scorciatoie: `IsUrl(s)`, `IsIban(s)`. Dicono che un valore è scritto bene, non che esiste. Numeri e date si scrivono come ha deciso il sito (se non ha deciso: virgola o punto per i decimali, `2026-12-25`, `18:05`). **Nomi presi** da questa versione: una pagina che dichiara `IsValid`, `ValueFault`, `ValueMessage`, `CleanValue`, `IsUrl` o `IsIban` non compila più. Attenzione: **`StrToInt` di un testo che non è un numero è un errore
  della pagina**: un campo numerico si controlla con `IsDigits` o `StrToIntDef`.
- **Date:** vedi «Date e ore».
- **Array:** `array of` con `SetLength`, `Low`, `High`. Gli array di lunghezza fissa e gli insiemi non ci sono.
- `FormatFloat` e `FloatToStr` usano sempre il punto (`FormatFloat('0.00', 2.5)` dà `2.50`): per la virgola
  ci sono `FormatNumber` e `FormatMoney`.
- Una variabile locale non può chiamarsi come una funzione della pagina («Duplicate identifier»).
- **Eccezioni:** `try … except … end`, `try … finally … end`. Non ci sono `raise` né `on E: … do`: le istruzioni si
  scrivono subito dopo `except`.
- **Non ci sono** nemmeno `with`, le costanti dichiarate dentro una procedura e una sezione `type` dentro una procedura.

Non esistono, e non si possono chiamare: funzioni per file, processi o rete. Uno script vede solo ciò che è
elencato in questo manuale.

## La pagina arriva tutta insieme

La pagina arriva al browser quando è finita. `Response.Flush` (mandare subito l'inizio) non c'è: chiamarla è
un errore della pagina.

## Stile e script: in un file, non nella pagina

Un sito può dichiarare una politica dei contenuti (`Content-Security-Policy`, nel file del sito:
`TECNICO.md`, «Intestazioni di sicurezza»). Con la più comune, `default-src 'self'`, il browser accetta
solo ciò che viene dal sito stesso: `<link rel="stylesheet" href="stile.css">`, `<script src="sito.js">`,
le immagini del sito. Ignora invece ciò che è scritto dentro la pagina: un blocco `<style>`, un attributo
`style="…"`, uno `<script>` col codice dentro, `onclick="…"`. Il Pascal dei blocchi `<% … %>` non c'entra:
gira sul server, e il browser non lo vede. Il disegno di `QrCode` si vede anche con quella politica.

## Limiti

Ogni pagina può eseguire al più venti milioni di istruzioni, con al più 200 chiamate una dentro l'altra, e
scrivere al più 8 MB; un testo composto con `+` non supera gli 8 MB. Chi supera un limite viene fermato e il visitatore riceve un errore 500; un
`try … except` nella pagina non lo evita. Non c'è un tetto al tempo né alla memoria complessiva di una pagina; un'istruzione
SQL è interrotta dopo 5 secondi. Una sessione contiene al più 64 KB; `Application` 1 MB in tutto.

## Quando qualcosa va storto

Avviando il server con `--dev`, l'errore compare nel browser con file, riga e colonna:

    saluto.psp(12,7): errore di compilazione: identificatore sconosciuto: nmoe

Senza `--dev` il visitatore vede un 500 generico e il dettaglio va nel registro del server.

## Differenze da ASP, in breve

| ASP (VBScript) | Qui (Pascal) |
|---|---|
| `Request.QueryString("x")` | `Request.QueryString('x')` |
| `Session("x") = "v"` | `Session['x'] := 'v'` |
| `Application("x")` | `Application['x']` |
| `Response.End` | `Response.Finish` |
| `Response.Flush` | non disponibile: la pagina arriva tutta insieme |
| `Response.Cookies("n") = "v"` | `Response.Cookies['n'] := 'v'` |
| `<% If x Then %>…<% End If %>` | `<% if x then begin %>…<% end; %>` |
| valori di ogni tipo in `Session` | stringhe, interi, reali, booleani, oggetti delle classi della pagina |
| `global.asa`, `Application_OnStart` | `global.psp` nella radice |
| `ADODB.Connection`, `Recordset` | oggetto `DB`, solo con parametri |
| `Server.CreateObject`, `Server.MapPath`, accesso ai file | non disponibili |
| `Class … End Class` (VBScript 5) | `type T = class … end`, vedi «Classi nella pagina» |
