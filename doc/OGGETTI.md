# Oggetti Pascal nelle pagine

Nelle pagine non si dichiarano classi (limite dell'interprete). Le classi si scrivono in Free Pascal, nel
programma server, e si rendono disponibili alle pagine come variabili già pronte: come i bean passati a una
JSP con `setAttribute`. Ci sono due vie:

- **`pspbean`** (consigliata): una riga per oggetto; metodi e proprietà sono ricavati dalle informazioni di
  tipo della classe. È il resto di questo documento.
- **a mano**, dentro `pspengine.pas`: serve solo per ciò che `pspbean` non copre. È in fondo.

Esempio completo e funzionante: `examples/negozio/` (programma, unità con due oggetti, due pagine).

## In breve

    PspBeans.Add('Carrello', TCarrello, TypeInfo(ICarrello));          // uno nuovo per ogni pagina
    PspBeans.AddShared('Listino', TListino.Create, TypeInfo(IListino)); // uno solo per tutto il server
    PspRunHttpServer('negozio');                                        // oppure PspRunFcgiServer

e in ogni pagina:

    <% Carrello.Aggiungi('pane', 2); %>
    <p><%= Carrello.Pezzi %> pezzi, <%= Listino.Prezzo('pane') %> <%= Listino.Valuta %></p>

## La classe

    uses pspbean;

    type
      {$M+}
      ICarrello = interface
        ['{2B9C6D0E-6C51-4C0B-9B36-0C6B0E5A7A11}']
        procedure Aggiungi(const Articolo: string; Quanti: Integer);
        function Conta: Integer;
      end;
      {$M-}

      TCarrello = class(TPspBean, ICarrello)
      private
        function GetPezzi: Integer;
      public
        constructor Create; override;
      published
        procedure Aggiungi(const Articolo: string; Quanti: Integer);
        function Conta: Integer;
        property Pezzi: Integer read GetPezzi;
      end;

Tre cose da rispettare:

1. la classe deriva da `TPspBean`;
2. i metodi per le pagine sono dichiarati in un'interfaccia compilata con `{$M+}`, che la classe implementa;
3. nella classe quei metodi, e le proprietà per le pagine, stanno nella sezione `published`.

Che cosa vedono le pagine: **le proprietà `published` della classe e i metodi dell'interfaccia**, nient'altro
(un metodo pubblico fuori dall'interfaccia non esiste per le pagine). Una proprietà senza `write` è di sola
lettura anche nelle pagine.

**Perché serve l'interfaccia.** Free Pascal 3.2 conserva, per i metodi di una classe, solo nome e indirizzo;
i parametri e i tipi li conserva solo per i metodi di un'interfaccia compilata con `{$M+}`. `pspbean` prende
la firma dall'interfaccia e l'indirizzo dalla classe; il compilatore garantisce che coincidano. L'interfaccia
è anche l'elenco esplicito di ciò che il sito espone alle pagine. `TPspBean` non conta i riferimenti: la
vita dell'oggetto la decide il server, non l'interfaccia.

## Tipi ammessi

| Dove | Tipi |
|---|---|
| parametri e risultati dei metodi | interi (`Integer`, `Cardinal`, `Byte`, …), `Int64`, `Boolean`, `string`, `Double`, `Variant`, oggetti di una classe registrata |
| proprietà | gli stessi, meno `Int64`, `Variant` e gli oggetti |

- Parametri `const`, `var` e `out` funzionano (`out` nelle pagine è `var`).
- I reali devono essere `Double`: con `Extended` l'interprete passa valori sbagliati.
- Niente overload, array, record o enumerazioni come parametri; niente proprietà indicizzate (usa
  un metodo: `Riga(I)`).
- Un tipo non ammesso, un metodo non `published`, un'interfaccia senza `{$M+}`, un nome già usato
  (`Request`, `Session`, …): **l'errore arriva da `PspBeans.Add`, all'avvio**, e nomina classe, metodo e
  parametro. Non alla prima pagina.
- `PspBeanDeclarations(TCarrello, TypeInfo(ICarrello))` restituisce le dichiarazioni che le pagine vedranno,
  una per riga: utile per controllare e per documentare.

## Durata dell'oggetto

| Registrazione | Oggetto | Stato |
|---|---|---|
| `PspBeans.Add(nome, classe, interfaccia)` | creato con `Create` a ogni esecuzione di pagina, liberato alla fine | vuoto a ogni pagina: ciò che deve durare va in sessione o nella base dati |
| `PspBeans.AddShared(nome, oggetto, interfaccia)` | uno solo, liberato all'uscita del programma | condiviso da **più thread insieme**: i suoi metodi si proteggono con un lock |

L'oggetto è creato a ogni pagina, **anche se la pagina non lo usa**: il costruttore dev'essere leggero
(niente connessioni o letture di file lì dentro; si fanno al primo metodo che ne ha bisogno). Il costruttore è `constructor Create; override;` senza
parametri. Le registrazioni vanno fatte **prima** di creare il server: dopo, `Add` solleva un'eccezione.

## Che cosa vede l'oggetto della pagina che lo chiama

Dentro un metodo o una proprietà chiamati da una pagina, `TPspBean` offre (metodi protetti):

| Metodo | Equivale nelle pagine a |
|---|---|
| `GetSession('n')`, `SetSession('n', V)` | `Session['n']` (`SetSession` apre la sessione se non c'è) |
| `GetApplication('n')`, `SetApplication('n', V)` | `Application['n']` |
| `QueryString('n')`, `Form('n')`, `Cookie('n')`, `ServerVariable('n')` | i metodi di `Request` con lo stesso nome |
| `Db.Prepare`, `Db.Param`, `Db.Execute`, `Db.EOF`, `Db.Next`, `Db.Field…`, transazioni | l'oggetto `DB` |

- È così che un oggetto «per pagina» risulta già riempito per il visitatore corrente: rilegge il suo stato
  dalla sessione o dalla base dati (vedi `TCarrello` nell'esempio).
- `Db` è una sessione dati **a parte** da quella della pagina, comune agli oggetti durante la stessa
  esecuzione: l'istruzione che la pagina sta scorrendo non viene toccata; le transazioni della pagina e
  degli oggetti sono distinte; alla fine della pagina si chiude da sé. I valori vanno sempre come parametri
  (`Db.Param`), mai incollati nell'SQL. I nomi delle basi sono quelli di `--db`.
- **Regola pratica:** le scritture che devono riuscire o fallire insieme si fanno tutte dalla pagina oppure
  tutte dall'oggetto. Esempio di ciò che non va: la pagina apre una transazione e salva l'ordine, l'oggetto
  scala il magazzino; se la pagina annulla, il magazzino resta scalato.
- Valgono anche per un oggetto condiviso (`AddShared`): vede la pagina del thread che lo sta chiamando.
- Fuori da una chiamata di pagina (per esempio nel costruttore di un oggetto condiviso, creato prima del
  server) sollevano un'eccezione.
- `Response` non è accessibile: l'oggetto restituisce valori, a scrivere è la pagina.

## Oggetti restituiti da altri oggetti

    PspBeans.AddClass(TRiga, TypeInfo(IRiga));                 // prima della classe che la nomina
    PspBeans.Add('Carrello', TCarrello, TypeInfo(ICarrello));  // function Riga(I: Integer): TRiga;

    <%! var R: TRiga; %>
    <% R := Carrello.Riga(1); %> <%= R.Quanti %> × <%= R.Articolo %> = <%= R.Importo %>

- `AddClass` registra una classe senza variabile; nelle pagine il tipo ha il nome della classe Pascal. Anche
  le classi di `Add` e `AddShared` si possono usare così.
- Un metodo può restituire o ricevere un oggetto di una classe registrata; una proprietà no.
- **Di chi è l'oggetto restituito: di chi lo ha creato.** Il server non lo libera: l'oggetto che lo
  restituisce lo tiene in un suo elenco e lo libera nel proprio distruttore (per un oggetto «per pagina»:
  alla fine della pagina). Un oggetto condiviso che crea oggetti a ogni chiamata li accumulerebbe: lì si
  restituiscono solo oggetti che vivono quanto lui.
- `nil` è ammesso: la pagina lo riconosce con `if R = nil`; chiamare un metodo su `nil` è un errore della
  pagina, non un crash.
- Le pagine non creano oggetti (`TRiga.Create` non esiste) e non li liberano.

## Errori

Un'eccezione sollevata dall'oggetto diventa un errore della pagina, con file, riga e colonna della chiamata e
il messaggio dell'eccezione; la pagina può prenderla con `try … except`. Il messaggio arriva al visitatore
solo in modalità sviluppo: non metterci dati riservati.

## Il programma

Un server con oggetti propri è `pspd` con le registrazioni davanti (`examples/negozio/negozio.pas`):

    program negozio;
    {$mode objfpc}{$H+}
    uses
      {$ifdef unix}{$ifndef PSP_HEAPTRC}cmem,{$endif} cthreads,{$endif}
      pspmemlimit, pspdmain, carrello;
    begin
      RegistraNegozio;     // le PspBeans.Add…, in carrello.pas
      PspRunHttpServer('negozio');
    end.

`cmem` resta la prima unità. Opzioni, file di configurazione e arresto sono quelli di `pspd`. Si compila
come `pspd` (vedi `build.sh`: `-Fu` verso `src/` e verso Pascal Script).

Per FastCGI è uguale, con `pspfcgimain` e `PspRunFcgiServer('nome')` (`examples/negozio/negoziofcgi.pas`).
Conviene mettere le registrazioni in una procedura dell'unità degli oggetti (`RegistraNegozio`), chiamata
dai due programmi.

## Nella versione per Blaise

Le pagine sono le stesse (`examples/negozio/www` gira coi due programmi). Cambia come si dichiarano le
classi, perché Blaise conserva solo nome e indirizzo dei metodi `published`, non parametri né proprietà:
il collegamento lo scrive un **generatore**, `blaise/tools/pspbeans`, a ogni build.

    type
      TCarrello = class(TPspBean)
      private
        function GetPezzi: Int;
      published
        procedure Aggiungi(const Articolo: string; Quanti: Int);
        function Riga(Numero: Int): TRiga;
        property Pezzi: Int read GetPezzi;
      end;

    PspBeans().AddClass('TRiga');
    PspBeans().Add('Carrello', 'TCarrello');
    PspBeans().AddShared('Listino', 'TListino', IlListino);

    pspbeans --unit=negoziobeans --output=…/negoziobeans.pas carrello.pas    # prima di compilare

Esempio completo: `blaise/examples/negozio/` (`build.sh` fa i tre passi: generatore, unità generata, programma).

| | Free Pascal | Blaise |
|---|---|---|
| Che cosa vedono le pagine | i metodi dell'interfaccia `{$M+}` e le proprietà `published` | metodi e proprietà `published` della classe (anche ereditati da un'altra classe del sito): niente interfaccia |
| Registrazione | `PspBeans.Add('Carrello', TCarrello, TypeInfo(ICarrello))` | `PspBeans().Add('Carrello', 'TCarrello')`: la classe per nome; l'unità generata va nella `uses` del programma |
| Un tipo non ammesso, un nome doppio | errore all'avvio del server | errore del generatore, cioè **compilando**, con file, classe e membro |
| Tipi | interi, `Int64`, `Boolean`, `string`, `Double`, `Variant`, oggetti | interi, `Int64`, `Boolean`, `string`, `Float64`, oggetti; `Int64` anche nelle proprietà. Niente `Variant` |
| Parametri `var` e `out` | ammessi | rifiutati dal generatore |
| Sessione e `Application` dall'oggetto | `Variant` | `GetSession` dà un valore dell'interprete (`TPspValue`); `SessionText('n')` il testo; si scrive con `SetSession('n', PspText(…))` |
| Oggetto condiviso (`AddShared`) | vede la pagina del thread che lo chiama | **non vede la pagina**: `GetSession`, `Form`, `Db` e gli altri sollevano un'eccezione (vedi sotto) |
| Di chi è un oggetto restituito | di chi lo ha creato, che lo libera | di nessuno: Blaise conta i riferimenti |
| Due variabili con lo stesso oggetto | uguali (`=`) | uguali (`=`); `nil` c'è |

**Perché un oggetto condiviso non vede la pagina.** Nella versione per Free Pascal ogni richiesta ha il suo
thread, e il server ricorda lì quale pagina sta chiamando. In Blaise le richieste sono fibre che passano da
un thread all'altro: una variabile per thread si può usare (provato), ma se il metodo dell'oggetto fa
un'attesa di rete della libreria la fibra può riprendere su un altro thread, e l'oggetto vedrebbe la sessione
di **un altro visitatore**. Un difetto così non si accetta per comodità: ciò che a un oggetto condiviso serve
della pagina glielo passa la pagina come argomento. Un oggetto «per pagina» (`Add`), e quelli che lui
restituisce, la pagina la vedono come nella versione per Free Pascal.

Il costruttore è `constructor Create; override;` senza parametri, e chiama `inherited Create()`. In una classe
del sito non usare per un tipo nomi che cominciano per `vt` (`vtInteger`…): Blaise li ha già come costanti.

### Controller, intercettori e viste su Blaise

Ci sono, con lo stesso comportamento descritto più sotto: indirizzi con parametri, `Get`/`Post`/`Handle`,
token dei moduli (403), 405, `OnError`, intercettori, `--views`, `TPspForm`, `TPspTable`, `TPspDao`, JSON.
**Viste e pagine sono le stesse** (`examples/scheletro/www` e `src/views` girano coi due programmi, risposte
uguali: `blaise/confronta.sh`). **Il codice Pascal del sito invece si porta a mano**: controller, DAO e
modelli sono riscritti nel dialetto di Blaise (`blaise/examples/scheletro/src`), e le due copie vanno tenute
allineate. Che cosa cambia scrivendoli:

| | Free Pascal | Blaise |
|---|---|---|
| Registrazione | `PspBeans.AddController('/nota/{id}', TNotaController)` | uguale, con le parentesi: `PspBeans().AddController(…)`; `AddInterceptor(TClasse)`, `AddInterceptorFor('/admin', TClasse)` |
| Oggetti riempiti dal controller | qualunque classe registrata | la classe deriva da `TPspBean` e passa dal generatore: `CopyTo`, `MapRow` e `PspJsonOf` trovano le proprietà dall'elenco che il generatore scrive |
| `TPspForm`, `TPspTable` | `Add('Modulo', TPspForm, TypeInfo(…))` | `Add('Modulo', 'TPspForm')`: il loro collegamento è già nel motore (`pspstdbeans.pas`) |
| Dati in un DAO | `Db.Prepare`, `Db.Param('id', Id)` (`Variant`) | `Db()` è una funzione; un metodo per tipo: `Db().ParamText`, `ParamInteger`, `ParamFloat`, `ParamBoolean`, `ParamNull` |
| Basi per `TPspDao` | SQLite, PostgreSQL, MySQL | solo SQLite (chiave doppia → `EPspDuplicateKey` dal suo codice d'errore) |
| `InTransaction(Base, @Lavoro)` | uguale | uguale (`TPspDaoWork = procedure of object`) |
| JSON | `fpjson` (`TJSONObject`), `Json(Oggetto)` | `TPspJsonObject`, `TPspJsonArray` di `pspjson` (`AddText`, `AddInteger`, `AddFloat`, `AddBoolean`, `AddNull`, `AddObject`, `AddArray`), poi `Json(Risposta.Text())` |
| Numeri reali nel JSON | `1.2500000000000000E+001` | `12.5` |
| `Bind`, `OneOf`, `LoadFromSession` | `['nome', 'testo']` | uguale |
| Dialetto | | parentesi nelle chiamate senza argomenti, `Int`, `Float64`, niente `Free` |

**Portare un'unità di un sito**: `blaise/tools/traduci.py SORGENTE DESTINAZIONE` fa la parte ripetitiva
(parentesi, `Db()`, `Int`, parametri per tipo, `try`/`finally` con soli `Free`); non sovrascrive un file che c'è già; in testa allo script c'è l'elenco di ciò che resta a mano e che
il compilatore non sempre segnala (stringhe da 0, `Format('%.2d')` che Blaise sbaglia in silenzio,
`StrToIntDef`, liste, sessione). Poi si confrontano le risposte dei due programmi (`blaise/confronta.sh`).

Un sito intero: `blaise/examples/bottega/` è `examples/bottega` (negozio e area riservata) con le stesse
viste e la stessa `global.psp`. Una variabile condivisa fra richieste (lì: «le foto vecchie sono da
cercare») sta dietro un `TPspLock` creato all'avvio, non in una variabile del controller.

#### Il dispatcher (solo su Blaise)

Chi trova il controller di un indirizzo e lo esegue è una classe a sé, `TPspDispatcher` (unità
`pspdispatch`): il `DispatcherServlet` di Spring. Ogni passo è un metodo virtuale:

| Passo | Metodo | Di suo |
|---|---|---|
| trova | `Find(Method, RawPath, Params, Allowed)` | il primo modello registrato (`AddController`, `AddAction`) che corrisponde; fra le azioni di quel modello, quella del metodo |
| crea | `NewController(Handler, Context)` | un controller nuovo per la richiesta |
| attorno | `Applies(Interceptor, Path)` | gli intercettori di quell'indirizzo: `Before`, poi `After` al contrario |
| invoca | `Invoke(Controller, Context)` | `Controller.Handle()` |
| errore | `Failed(Controller, Context, E)` | `Controller.OnError(E)`, poi la classe degli errori del sito |
| non c'è | `MissingEntry` | nessun indirizzo corrisponde: la classe degli errori del sito, se c'è |
| non ammesso | `NotAllowedEntry` | l'indirizzo ha azioni, ma non per quel metodo: la stessa classe (`NotAllowed`), con 405 e `Allow` già messi |
| fallita | `PageFailedEntry` | pagina, vista o controller falliti senza che nessuno gestisse l'errore: la stessa classe (`PageFailed`), prima di `500.psp` |

Un sito che vuole cambiarne uno deriva la classe e la consegna prima di avviare il server:

    type
      TMioDispatcher = class(TPspDispatcher)
      protected
        procedure Invoke(Controller: TPspController; Context: TPspBeanContext); override;
      end;

    PspSetDispatcher(TMioDispatcher);
    PspRunHttpServer('sito');

Il dispatcher è uno per tutto il server e serve più richieste insieme: nei suoi campi non va nulla di
una richiesta. Senza `PspSetDispatcher` il comportamento è quello descritto in questo documento.

#### Più azioni per controller (solo su Blaise)

Con `AddController` una classe serve un indirizzo e ha `Get` e `Post`. Con `AddAction` una classe ha
più **azioni**, cioè metodi `published`, e ognuna si lega a un metodo HTTP e a un
indirizzo: è `@GetMapping` / `@PostMapping` su un metodo, scritto in una tabella invece che sopra il metodo.

    type
      TAdminOrdiniController = class(TAdminController)
      published
        procedure Elenco;
        procedure Scheda(const Codice: string);
        procedure CambiaStato(const Codice, Stato: string);
      end;

    PspBeans().AddAction('GET',  '/admin/ordini',          'TAdminOrdiniController', 'Elenco');
    PspBeans().AddAction('GET',  '/admin/ordini/{codice}', 'TAdminOrdiniController', 'Scheda');
    PspBeans().AddAction('POST', '/admin/ordini/{codice}', 'TAdminOrdiniController', 'CambiaStato');

- La classe si indica **per nome**, come gli oggetti delle pagine: il collegamento lo scrive il generatore,
  che quindi deve ricevere anche le unità dei controller (`pspbeans … src/models/*.pas src/controllers/*.pas`).
  Un nome di classe o di azione sbagliato ferma il programma all'avvio; una funzione nella sezione
  `published` di un controller, o un parametro di un tipo non ammesso, ferma la build.
- Metodi: `GET` (vale anche per `HEAD`), `POST`, `PUT`, `PATCH`, `DELETE`. Uno stesso modello può avere
  un'azione per metodo, non un'azione e un `AddController` insieme.
- Fra modelli diversi vince il primo registrato che corrisponde all'indirizzo, come sempre. Se quel modello
  non ha un'azione per il metodo della richiesta la risposta è **405** con l'intestazione `Allow`
  (`GET, HEAD, POST`): un modello registrato dopo non la scavalca.
- Un metodo che non è `GET` o `HEAD` vuole il token dei moduli, come `Post` (403 senza; `PostNeedsToken`
  per dire di no).
- L'azione la chiama `Handle`: chi la riscrive per un controllo comune (il ruolo, in `TAdminController`)
  finisce con `inherited Handle()`. `ActionName` dà il nome dell'azione in corso.
- Le azioni si ereditano: una classe derivata ha quelle della base.
- Intercettori, `OnError`, viste e tutto il resto valgono come per `Get` e `Post`.

**Argomenti legati.** I parametri di un'azione li riempie il motore dalla richiesta, **per nome**: sono
`@PathVariable` e `@RequestParam` senza annotazioni.

    procedure Scheda(Id: Int; Foto: Int);     { GET /admin/prodotti/{id}?foto=2 }

| | |
|---|---|
| Dove si cerca | nell'indirizzo, se il modello ha quel nome fra graffe; altrimenti nel modulo; altrimenti dopo il `?` |
| Nome del campo | il nome del parametro, **senza distinguere maiuscole e minuscole** come in Pascal: `PrezzoCent` legge `prezzocent`, `PrezzoCent`, `PREZZOCENT` (il primo che c'è). Un campo col trattino non può essere un nome Pascal: si legge con `Form` |
| Tipi | interi (`Int`, `Int64`…), `Boolean`, `string`, `Float64`, oppure una classe che deriva da `TPspRequestData` (più sotto); niente `var`, `out`, valori predefiniti |
| Manca o è vuoto | `0`, `False`, `''`: una casella non spuntata è `False`. **Nessun errore** (in Spring un `@RequestParam` che manca lo è): un campo obbligatorio si controlla nell'azione o con `TPspForm.Required` |
| Interi | cifre, con un meno davanti, al più 18 |
| Reali | col punto o con la virgola |
| `Boolean` | `1 true on si sì yes` · `0 false off no` |
| C'è ma non ha la forma del tipo | l'azione **non gira**: `BadRequest(Detail)`, che di suo risponde 400 con una riga di testo |

`BadRequest` si riscrive (è `protected`, `virtual`) per rispondere con una pagina del sito: nell'officina
`TOfficinaController` la tratta come un indirizzo che non c'è (404). Un controllo che va oltre la forma
(«fra 1 e 10», «un indirizzo di posta») resta a `TPspForm` o al codice dell'azione.

**Un oggetto intero come argomento.** Se il tipo di un parametro è una classe del sito che deriva da
`TPspRequestData` (e la sua unità è fra quelle date al generatore), il motore ne crea una e la riempie: è il
`@ModelAttribute` di Spring.

    type
      TDatiUtente = class(TPspRequestData)
      published
        property Nome: string read FNome write FNome;
        property Ruolo: string read FRuolo write FRuolo;
        property Attivo: Boolean read FAttivo write FAttivo;
      end;

    procedure Salva(Id: Int; Dati: TDatiUtente);     { POST /admin/utenti/{id} }

| | |
|---|---|
| Che cosa si riempie | ogni proprietà `published` **scrivibile** di tipo testo, intero, `Boolean` o reale; le altre non si toccano |
| Da quale campo | quello col nome della proprietà, cercato come gli altri argomenti (indirizzo, modulo, query; maiuscole e minuscole non contano). Il nome del parametro (`Dati`) non conta |
| Manca o è vuoto | la proprietà resta **come l'ha lasciata il costruttore** (per una casella da spuntare il valore di partenza dev'essere `False`: una casella non spuntata non manda nulla) |
| Non ha la forma del tipo | come sopra: `BadRequest`, l'azione non gira. Gli interi stanno in 32 bit |
| L'oggetto | è nuovo a ogni richiesta e vive quanto l'azione; non è uno degli oggetti del sito (`Bean('…')`) |

**Che cosa si espone, e chi lo controlla.** La richiesta può riempire *ogni* proprietà scrivibile, anche
quelle che il modulo non mostra: chi invia a mano può aggiungere `ruolo=admin` (in Spring è il «mass
assignment»). Le difese, dalla più forte:

1. **Compilando il sito**: il generatore accetta come argomento solo una classe che deriva da
   `TPspRequestData`. Passare il modello che si salva nella base (`TUtente`, che deriva da `TPspBean` e ha
   `Id`, `Ruolo`, `Impronta`) ferma la build con un messaggio che dice perché. `TPspRequestData` è un
   `TPspBean` senza nulla in più: derivarne è la dichiarazione «questi campi li decide chi invia».
2. **Nella classe**: ci vanno solo i campi del modulo; ciò che la richiesta non deve decidere sta senza
   `write` o fuori da `published`.
3. **Nell'azione** (a carico di chi programma): i controlli di merito. Un campo che è nella classe è comunque
   scelto da chi invia: «il ruolo è uno di quelli ammessi», «solo un amministratore cambia i ruoli»,
   lunghezze e obbligatorietà restano a `TPspForm` e al codice dell'azione. Il token dei moduli lo controlla
   già `Handle` prima di chiamare l'azione.

Nell'officina: `TProdottoController` (`PerIndirizzo`, `PerNumero`), `TAdminOrdiniController`,
`TAdminCategorieController`, `TAdminProdottiController` (con `TDatiProdotto`), `TAdminUtentiController` (con
`TDatiUtente`) e `TAdminProfiloController`; gli altri controller sono rimasti con `Get` e `Post`. Due cose che
lì si vedono: i campi che un visitatore può scrivere male (prezzo, giacenza) nell'oggetto sono **testi**, perché
l'errore va mostrato accanto al campo e questo lo fa `TPspForm` (un `Int` darebbe una pagina d'errore al primo
refuso); e `/admin/utenti/nuovo` è un indirizzo suo, registrato prima di `/admin/utenti/{id}`.

#### Errori e 404 in un punto solo (solo su Blaise)

Una classe per tutto il sito, il `@ControllerAdvice` di Spring:

    type
      TGestoreErrori = class(TPspErrorHandler)
      public
        procedure Missing; override;
        function Failed(Controller: TPspController; E: Exception): Boolean; override;
        procedure NotAllowed(const Allowed: string); override;
        function PageFailed(const Detail: string): Boolean; override;
      end;

    PspBeans().SetErrorHandler(TGestoreErrori);

- `Missing`: a quell'indirizzo non c'è un file, né un controller, né una pagina, **a qualunque
  profondità** (`/a/b/c`) e con qualunque metodo. Lo stato è già 404: resta da scegliere la vista. Non
  serve più un controller «prendi tutto» in fondo all'elenco (che prendeva solo gli indirizzi di un pezzo).
- `Failed`: un controller ha sollevato un'eccezione che il suo `OnError` non ha gestito. `True` = la
  risposta è quella preparata qui; `False` = errore 500 come sempre. Prima il controller, poi lei.
- `NotAllowed`: l'indirizzo ha azioni (`AddAction`), ma non per il metodo della richiesta. Lo stato è già 405 e
  l'intestazione `Allow` c'è già (`Allowed` ne è il testo, «GET, HEAD»): resta la vista. Di suo scrive una riga.
- `PageFailed`: una pagina, una vista o un controller sono falliti e nessuno ha gestito l'errore (nemmeno
  `Failed`): il server sta per rispondere 500. Lo stato è già 500; `Detail` è l'errore, già scritto nel
  registro: al visitatore non va mostrato. `True` = la risposta è quella preparata qui; `False` (così di suo)
  = `500.psp` o la pagina nuda del server. Per mostrarla il server **esegue una seconda volta** intercettori e
  classe degli errori: se falliscono anche lì (la base di dati spenta, la testata rotta) resta il 500 di sempre.
  Con `--dev` non è chiamata: si vede il dettaglio dell'errore.
- Ha gli strumenti di un controller (`Bean`, `View`, `Status`, `DevMode`…) e gli **intercettori le
  girano attorno**: la pagina d'errore ha la testata delle altre, e sotto un indirizzo protetto passa prima
  la guardia.
- Una per sito. Senza, tutto resta com'era: `404.psp` della radice o il 404 del server, `OnError` e 500.
- Un errore della classe stessa non torna a lei (`Failed` non è chiamata per i suoi errori).
- Non la riguardano: un argomento malformato (`BadRequest` del controller), il 405 che un controller senza
  azioni scrive da sé in `Handle`, il 405 di un file della radice chiesto con POST.

Nell'officina: `src/controllers/gestoreerrori.pas` (404, 405 e 500 con la pagina del sito, viste `404`, `405`,
`500`; 503 per gli errori della base di dati, che prima stava in `TOfficinaController.OnError`).

Esempio completo: `blaise/examples/scheletro/` (il suo `build.sh`: generatore sui modelli, poi il programma);
si prova con `SCHELETRO=~/.cache/psp/build/blaise-scheletro/scheletro examples/scheletro/prova.sh`.

## Controller: il codice prima della pagina («Model 2», MVC)

Un controller è una classe Pascal legata a un indirizzo. Gira **prima** della pagina, nella stessa
esecuzione: stessa sessione, stessa base dati (`Db`), stessi oggetti. Legge la richiesta, riempie gli
oggetti (i *model*) e sceglie la pagina che li mostra (la *view*).

    type
      TProdottoController = class(TPspController)
      protected
        procedure Get; override;                 // GET /prodotto/{id}
      end;

    procedure TProdottoController.Get;
    var
      S: TScheda;
    begin
      S := TScheda(Bean('Scheda'));              // lo stesso oggetto che la vista chiamerà Scheda
      if not Schede.Trova(QueryString('id'), S) then   // un DAO: le query non stanno nel controller
      begin
        NotFound;                                // stato 404…
        View('404');                             // …e la vista che lo dice
        Exit;
      end;
      View('prodotto');                          // views/prodotto.psp
    end;

    PspBeans.Add('Scheda', TScheda, TypeInfo(IScheda));
    PspBeans.AddController('/prodotto/{id}', TProdottoController);

| Nel controller | Che cosa fa |
|---|---|
| `Get`, `Post` | da riscrivere: la richiesta arrivata con GET (o HEAD) o con POST. Quella non riscritta risponde 405 |
| `PostNeedsToken` | `Post` viene chiamata solo se il campo `token` del modulo è giusto, altrimenti 403; riscritta per restituire `False`, il controllo lo fa `Post` (con `CsrfValid`) |
| `Handle` | smista su `Get` e `Post`; la riscrive chi vuole rispondere allo stesso modo a ogni metodo |
| `Bean('Nome')` | l'oggetto registrato con quel nome, per questa richiesta (eccezione se il nome non c'è) |
| `View('nome')` | la vista da mostrare: `nome.psp` nella cartella delle viste (`--views`); anche `View('ordine/fatto')` |
| `View('/cartella/pagina.psp')` | con la barra iniziale: una pagina del sito, dalla radice |
| `Redirect(URL)`, `RedirectPermanent(URL)` | 302 o 301; la vista non viene eseguita |
| `Status(Codice, Testo)`, `NotFound`, `MethodNotAllowed` | lo stato della risposta |
| `ContentType(V)`, `Write(S)` | risposta scritta dal controller (JSON, SVG): senza `View` il corpo è questo |
| `IsPost`, `CsrfToken`, `CsrfValid` | modulo inviato; token dei moduli (lo stesso di `Session.CsrfToken`) e suo controllo |
| `Flash('nome', V)`, `FlashValue('nome')` | un valore per la richiesta successiva (dopo un `Redirect`): chi lo legge lo consuma. Nelle pagine: `Flash('nome')`, `SetFlash('nome', V)` |
| `Json(Testo)` | risposta `application/json`; il testo da `PspJsonOf(Oggetto)` o `PspJsonText(…)` (unità `pspjson`, sopra `fpjson`) |
| `OnError(E)` | chiamata se `Get`/`Post` sollevano un'eccezione: se restituisce `True` la risposta è quella che ha preparato; scritta nella classe base vale per tutto il sito |
| `SendMail(A, Oggetto, Testo)`, `MailEnabled` | come `Server.SendMail` nelle pagine (stessi limiti) |
| `PublicUrl` | l'indirizzo pubblico del sito (`--public-url`), senza barra finale; `''` se non dato |
| `RandomToken`, `TokenHash(Token)` | un segreto casuale per un collegamento monouso, e l'impronta con cui conservarlo nella base |
| `SaveImageCropped(N, Nome, Larghezza, Altezza)`, `ResizeUpload(Origine, Nome, Larghezza, Altezza)`, `ResizeUploadCropped(...)`, `UploadKind(Nome)`, `UploadImageWidth(Nome)`, `UploadImageHeight(Nome)` | ritaglio alla proporzione chiesta; le stesse riduzioni da un file già salvato; tipo e misure di un file già salvato |
| `FileKind(N)`, `FileImageWidth(N)`, `FileImageHeight(N)`, `SaveImage(N, Nome, Larghezza, Altezza)` | il tipo vero del file dai suoi primi byte, le misure dell'immagine, e il salvataggio ridotto come `.jpg` o `.png` (vedi `MANUALE.md`, «Foto caricate») |
| `FileCount`, `FileField(N)`, `FileName(N)`, `FileType(N)`, `FileSize(N)`, `SaveFile(N, Nome)` | i file caricati, come in `Request` (N da 1; `FileName` è già ripulito) |
| `DevMode` | il server è avviato con `--dev`: per non nascondere gli errori a chi sviluppa |
| `UploadExists(Nome)`, `DeleteUpload(Nome)`, `SendFile(Nome)` | i file già nella cartella degli upload: c'è, toglilo, mandalo come risposta (niente vista) |
| `RateLimit(Chiave, Max, Secondi)`, `RateRetryAfter(Chiave)`, `RateClear(Chiave)` | limite ai tentativi: conta e dice se si è entro «Max ogni Secondi»; fra quanto riparte; azzera |
| `Header(Nome, Valore)` | un'intestazione della risposta |
| `RenewSession` | identificativo di sessione nuovo con gli stessi valori: da chiamare all'accesso (come `Session.Regenerate`) |
| `HasView` | è stata scelta una vista e non c'è un reindirizzamento: serve agli intercettori |
| `QueryString`, `Form`, `Cookie`, `ServerVariable`, `GetSession`, `SetSession`, `Db` | come in ogni oggetto |

Regole:

- **Indirizzi**: gli stessi modelli di `Server.Route` (`{nome}` = un pezzo, letto con `QueryString`), più
  `/` per la home. Un file vero a quell'indirizzo ha la precedenza; fra i modelli vince il primo
  registrato, e i controller vengono prima delle `Server.Route` di `global.psp`.
- **Cartella delle viste** (`--views=CARTELLA`, fuori dalla radice): il browser non può chiederle in nessun
  modo. Le inclusioni di una vista restano dentro quella cartella, e il `before.psp` che vale per le viste
  è quello della cartella delle viste (non quello della radice). Il nome dato a `View` ha solo lettere,
  cifre, `_`, `-` e `/`.
- In alternativa le viste possono stare nella radice, in una cartella che comincia con `_` (non servibile):
  `View('/_viste/prodotto.psp')`.
- Un controller nasce e muore con la richiesta: lo stato va negli oggetti, nella sessione o nella base.
- Un'eccezione nel controller è un errore 500 che nomina la classe; un errore nella vista indica file e
  riga della vista.
- Come ogni metodo di un oggetto, il controller **non è fermato dal tempo massimo della pagina** (le sue
  query sì).
- Un'eccezione che `OnError` gestisce non è più un errore 500: la risposta è la sua.

### Intercettori: codice attorno a ogni controller

    type
      TGuardia = class(TPspInterceptor)
      public
        function Before(Controller: TPspController): Boolean; override;
        procedure After(Controller: TPspController); override;
      end;

    PspBeans.AddInterceptor(TGuardia);

- `Before` gira prima del controller, nell'ordine di registrazione. Se restituisce `False` il controller
  non gira e la risposta è quella preparata lì (di solito `Redirect('/entra')`).
- `After` gira dopo il controller e prima della vista, in ordine inverso: riempie ciò che ogni vista si
  aspetta (nella bottega la testata: categorie, pezzi nel carrello, avviso). Gira anche dopo un'eccezione
  gestita da `OnError`; con `Controller.HasView` si evita il lavoro per JSON, immagini e reindirizzamenti.
- Un intercettore ha gli stessi strumenti di un controller (`Bean`, `Db`, sessione, `Redirect`…).
- `PspBeans.AddInterceptorFor('/admin', TGuardia)` lo lega a un pezzo del sito: gira per `/admin` e per
  tutto ciò che sta sotto (`/admin/ordini/7`), non per `/administrator`. Con `AddInterceptor` vale ovunque.

### Moduli: `TPspForm` (unità `pspform`)

    PspBeans.Add('Modulo', TPspForm, TypeInfo(IPspForm));

    Modulo := TPspForm(Bean('Modulo'));
    Modulo.Bind(['nome', 'email', 'cap']);              // dai campi inviati, senza spazi attorno
    Modulo.Required('nome', 'Scrivi il nome.');
    Modulo.Email('email', 'Indirizzo non valido.');
    Modulo.Digits('cap', 5, 'Il CAP ha cinque cifre.');
    if not Modulo.Valid then begin View('modulo'); Exit; end;
    Modulo.CopyTo(Cliente);                             // proprietà published con il nome dei campi

| Metodo | Che cosa fa |
|---|---|
| `Bind(campi)`, `SetValue`, `LoadFromSession(campi, prefisso)`, `SaveToSession(prefisso)` | i valori |
| `Required`, `MaxLength`, `Email`, `Digits(campo, quante)`, `Letters(campo, quante)`, `OneOf(campo, ammessi)`, `Reject` | i controlli: ognuno con il suo messaggio; un campo tiene il primo errore; quelli sul formato lasciano passare il vuoto |
| `Valid`, `CopyTo(Oggetto)` | esito; valori nelle proprietà (testi, interi, booleani: un intero scritto male è un errore del campo) |
| nelle viste: `Modulo.Value('nome')`, `Modulo.Error('nome')`, `Modulo.ErrorCount` | per rimostrare il modulo |

### Tabelle: `TPspTable` (unità `psptable`)

Sul modello di DisplayTag: il controller dichiara colonne e righe, la vista scrive `<%= Tabella.Render %>`
e ottiene `<table>` con intestazioni che ordinano e collegamenti alle pagine.

    PspBeans.Add('Tabella', TPspTable, TypeInfo(IPspTable));

    Tabella.Setup('/listino', 15);                      // indirizzo e righe per pagina
    Tabella.AddColumn('nome', 'Prodotto', True);        // nome, titolo, ordinabile
    Tabella.AddColumn('prezzo', 'Prezzo', True, 'numero');   // con una classe CSS
    Tabella.ReadRequest('nome');                        // ?o=colonna&d=giu&p=3
    Tabella.Total := Prodotti.Quanti;
    Prodotti.Listino(Tabella.SortColumn, Tabella.Descending, Tabella.Offset, Tabella.PageSize, Elenco);
    Riga := Tabella.AddRow;
    Tabella.SetCell(Riga, 'nome', Prodotto.Nome);       // testo: esce protetto
    Tabella.SetCellHtml(Riga, 'prezzo', '<b>3,00 €</b>');

- `SortColumn` è sempre uno dei nomi dichiarati ordinabili (altrimenti quello predefinito): il DAO lo
  traduce in un pezzo di SQL scritto da lui, e nell'SQL non arriva mai testo del visitatore.
- Nelle viste anche `Tabella.Pager`, `Tabella.Cell(riga, 'colonna')`, `RowCount`, `Total`, `Page`, `Pages`,
  `Caption`, `CssClass`, `EmptyText`. Esempio: `/listino` nella bottega.

### DAO: `TPspDao` (unità `pspdao`)

    TProdottoDao = class(TPspDao) … end;        Dao := TProdottoDao.Create(Db);

| Nel DAO | Che cosa fa |
|---|---|
| `MapRow(Oggetto)` | la riga corrente nelle proprietà published che hanno il nome delle colonne (`peso_g` → `PesoG`); colonne senza proprietà e valori NULL si saltano. Per i nomi diversi basta un `as` nella query |
| `InTransaction(Base, @Metodo)` | apre la transazione, esegue il metodo (senza parametri: ciò che gli serve sta nei campi del DAO), conferma; a un'eccezione annulla e la rilancia |
| `Guarded(@Metodo)` | esegue senza transazione, con la stessa traduzione degli errori |
| `EPspDataError`, `EPspDuplicateKey` | gli errori della base escono da `InTransaction` e `Guarded` con questa forma, qualunque sia il motore; il secondo per un'unicità violata |

### Come organizzare un sito: `examples/bottega`

    src/bottega.pas          il programma: registra e avvia
    src/BottegaConfig.pas    RegisterModels, RegisterControllers: nomi degli oggetti e indirizzi
    src/models/              una classe per file (CarrelloModel.pas → TCarrello): dati e regole, niente SQL
    src/dao/                 l'accesso ai dati (CarrelloDao.pas → TCarrelloDao): le query stanno solo qui
    src/controllers/         un controller per file (CarrelloController.pas → TCarrelloController)
    src/controllers/admin/   l'area riservata: guardia (AdminGuard), base col controllo del ruolo
                             (AdminController), accesso, ordini, prodotti e foto, utenti e profilo
    src/AdminConfig.pas      il primo amministratore, dall'ambiente del programma
    src/views/               le viste (.psp), le parti incluse, before.psp
    www/                     solo ciò che il browser può chiedere: stile, script, global.psp

Al compilatore servono le cartelle (`-Fusrc/models -Fusrc/dao -Fusrc/controllers`, vedi `build.sh`).

Chi chiama chi: il controller chiede a un DAO di riempire un model, poi sceglie la vista; la vista legge
il model. Un DAO è una classe Pascal qualunque (non un oggetto del sito) creata sulla sessione della base
della richiesta: `TProdottoDao.Create(Db)`, con `Db` quello del controller. Nella bottega la classe base
dei controller li crea al primo uso (`Prodotti.Trova(…)`, `Carrelli.Carica(…)`) e li libera alla fine.
Perché un DAO possa riempirli, i model hanno proprietà scrivibili: le viste, per convenzione, le leggono
soltanto. Il nome della base (`--db=bottega=…`) è scritto in un posto solo, `BaseDao.pas`.

### Un'area riservata: `/admin` nella bottega

- **Chi entra**: gli utenti stanno nella base (`utenti`: nome, impronta della parola, ruolo, attivo), con
  `TUtente` e `TUtenteDao`. Il primo amministratore nasce dall'ambiente (`BOTTEGA_ADMIN`,
  `BOTTEGA_ADMIN_PASSWORD`, almeno 10 caratteri) quando la tabella è vuota; poi l'ambiente non conta più.
  Senza utenti e senza ambiente `/admin` dà 404. Parola dimenticata: un avvio con `BOTTEGA_ADMIN_RESET=1`
  e le due variabili ricrea quell'amministratore, o lo riporta attivo, con quella parola (poi va tolta).
- **Recupero per posta** (`AdminRecuperoController`, `RecuperoDao`): «Parola dimenticata?» compare in
  `/admin/entra` solo se il server ha posta e `--public-url`. `/admin/recupera` risponde allo stesso modo che
  l'utente esista o no, e ha un limite per indirizzo e per nome chiesto; se l'utente ha registrato un indirizzo
  (dal profilo, con la parola attuale, o da `/admin/utenti/{id}`) parte una lettera con
  `/admin/reimposta/<token>`, valido 30 minuti e una volta. Nella base c'è solo l'impronta del token.
- **Sessioni e parola**: `utenti.versione` cresce a ogni cambio di parola (profilo, amministratore, recupero,
  ambiente) e la sessione porta quella dell'accesso: la guardia le confronta, così un cambio di parola chiude
  le altre sessioni di quell'utente.
- **Ruoli**, un elenco fisso in `ModelBase` (`RuoloPuo`): `amministratore` tutto, `catalogo` prodotti, categorie e foto,
  `ordini` gli ordini. Una zona non nominata è solo dell'amministratore.
- **Guardia**: `TAdminGuard`, legato a `/admin`: chi non è entrato va a `/admin/entra`. Rilegge l'utente
  dalla base a ogni richiesta (chi viene disattivato o cambia ruolo lo sente subito) e riempie l'oggetto
  `Utente` per le viste. Il ruolo lo guarda `TAdminController.Handle`, la base dei controller dell'area:
  403 con una pagina, senza chiamare `Get` o `Post`. Non lo fa la guardia perché un intercettore che dice
  di no non può mostrare una vista.
- **Accesso**: un solo messaggio e lo stesso tempo per nome inesistente, utente disattivato e parola
  sbagliata (l'impronta si calcola sempre); `RenewSession` prima di segnare l'accesso. Al più 5 tentativi
  ogni 5 minuti per indirizzo e 10 per nome (`RateLimit`): oltre, 429 con `Retry-After` e la parola non
  viene nemmeno controllata.
- **Utenti** (`/admin/utenti`, solo amministratori): creare, cambiare ruolo, disattivare, dare una parola
  nuova. Nessuno cambia il proprio ruolo né si disattiva. `/admin/profilo`: ognuno cambia la sua parola,
  dando quella attuale.
- **Ordini e prodotti**: `TPspTable` per gli elenchi, `TPspForm` per la modifica, `Flash` per l'esito.
- **Foto**: fino a otto per prodotto, una riga ciascuna nella tabella `foto` (`FotoDao`: quali, in che ordine,
  da quale originale). Il tipo si legge dal file (`FileKind`), non da ciò che dichiara il browser. Si salva
  l'originale (`originale-foto-12.jpg`: nessun indirizzo lo serve, ha ancora i dati della fotocamera) e da lì
  `RifaiFoto` scrive tre misure, sempre JPEG (`foto-12-mini.jpg`…): miniatura e media quadrate, ritagliate al
  centro (160 e 600 punti), grande intera (1200). Il numero nel nome è quello della foto, non del prodotto:
  spostarla o toglierla non rinomina nulla. `/foto/{id}/{n}/{taglia}` manda la foto che il prodotto ha in
  posizione `n`; senza foto caricate valgono le quattro disegnate. «Rifai le misure» ripete lo stesso percorso
  dagli originali, per un prodotto o per tutti (due secondi per richiesta, poi propone di continuare). Le foto
  di quando ce n'era una sola per prodotto (`originale-prodotto-7.*`) si convertono alla prima apertura di
  `/admin/prodotti` dopo l'avvio.
- **Registro** (`RegistroDao`, `/admin/registro`, solo amministratore): chi ha fatto che cosa, da quale
  indirizzo. Ogni controller dell'area chiama `Registra(Azione, Oggetto, Dettaglio)` dopo un'azione riuscita
  (`prodotto.creato`, `foto.tolta`, `ordine.stato`, `utente.parola`…: la parte prima del punto è il gruppo per
  cui si filtra); un accesso fallito si scrive con `RegistraTentativo` e il nome provato. Non ci finisce mai
  una parola d'ordine. Le righe non si modificano dal sito; oltre ventimila si tolgono le più vecchie.
- **Catalogo** (ruolo `catalogo`): `/admin/prodotti/nuovo` crea un prodotto, che nasce fuori vendita;
  `/admin/categorie` crea, rinomina, riordina e toglie (solo se vuote) le categorie. Un prodotto non si
  cancella: `in_vendita = 0` lo toglie da negozio, listino, sitemap e carrelli (ogni lettura pubblica di
  `ProdottoDao` filtra `IN_VENDITA`; l'amministrazione usa `PerAmministrazione` e `Listino(…, True)`), mentre gli
  ordini fatti restano interi perché le loro righe hanno nome e prezzo propri. L'indirizzo ufficiale
  (`categoria/slug`) si riscrive quando il prodotto cambia categoria o la categoria cambia slug
  (`RiscriviIndirizzi`); l'indirizzo di prima rimanda con un 301. Lo slug di una categoria non può essere una
  parola che il sito usa come primo pezzo (`SlugCategoriaValido`). `PspUrlSlug` (unità `pspengine`) è
  l'`UrlSlug` delle pagine, per i programmi compilati.

### Per chi viene da Spring MVC

| Spring MVC | Qui |
|---|---|
| `DispatcherServlet`, `@RequestMapping("/prodotto/{id}")` | il server e `PspBeans.AddController('/prodotto/{id}', …)`; su Blaise il dispatcher è una classe sostituibile (`TPspDispatcher`, sopra) |
| `@GetMapping`, `@PostMapping` | `Get`, `Post` del controller (un controller per indirizzo, non per metodo); su Blaise anche `AddAction('GET', indirizzo, classe, azione)`: più metodi nella stessa classe |
| `@PathVariable`, `@RequestParam` | `QueryString('id')`, `Form('nome')`; su Blaise i parametri di un'azione, riempiti per nome (`procedure Scheda(Id: Int)`) |
| `@ModelAttribute` su un parametro | `TPspForm.CopyTo(Oggetto)`; su Blaise un parametro il cui tipo è una classe `TPspRequestData` (`procedure Salva(Dati: TDatiUtente)`) |
| `Model.addAttribute("scheda", …)` | `Bean('Scheda')`: l'oggetto esiste già, il controller lo riempie |
| nome logico della vista e `InternalResourceViewResolver` (`/WEB-INF/views/` + nome + `.jsp`) | `View('prodotto')` e `--views=CARTELLA` (+ nome + `.psp`) |
| `/WEB-INF`: non raggiungibile dal browser | la cartella delle viste sta fuori dalla radice |
| `return "redirect:/carrello"` | `Redirect('/carrello')` |
| `@ResponseBody` | `ContentType` + `Write`, senza `View` |
| token CSRF di Spring Security, obbligatorio nei POST | `PostNeedsToken` (sì, se non si dice altro) |
| classe `@Configuration` | l'unità di configurazione del sito (`BottegaConfig.pas`) |
| `HandlerInterceptor` (`preHandle`, `postHandle`), `@ModelAttribute` comuni | `TPspInterceptor` (`Before`, `After`) e `PspBeans.AddInterceptor` |
| `@ExceptionHandler` nel controller, `@ControllerAdvice` | `OnError` del controller; su Blaise anche `TPspErrorHandler` con `PspBeans().SetErrorHandler` (`Missing`, `Failed`, `NotAllowed`, `PageFailed`: le pagine d'errore di `web.xml`, `<error-page>`) |
| `@Valid`, `BindingResult`, `<form:errors>` | `TPspForm`: `Bind`, i controlli, `Valid`, `CopyTo`; nella vista `Modulo.Error('campo')` |
| `RedirectAttributes.addFlashAttribute` | `Flash('avviso', …)` prima di `Redirect`; poi `FlashValue` o, nella pagina, `Flash('avviso')` |
| `@ResponseBody` con Jackson | `Json(PspJsonOf(Oggetto))` |
| `@ExceptionHandler`, `@ControllerAdvice` | `OnError` nella classe base dei controller |
| `HandlerInterceptor` con `addPathPatterns("/admin/**")` | `PspBeans.AddInterceptorFor('/admin', …)` |
| `PasswordEncoder`, `changeSessionId()` di Spring Security | `PspPasswordHash` / `PspPasswordCheck`, `RenewSession` |
| `JavaMailSender`, `MultipartFile` | `SendMail`, `FileCount`… `SaveFile` del controller |
| DisplayTag (`<display:table>`, `sortable`, `pagesize`) | `TPspTable` e `<%= Tabella.Render %>` |
| `@Repository`, DAO | le classi di `src/dao/`, da `TPspDao`: SQL con parametri |
| `RowMapper`, `BeanPropertyRowMapper` | `MapRow(Oggetto)` |
| `TransactionTemplate`, `@Transactional` | `InTransaction(Base, @Metodo)` |
| `DataAccessException`, `DuplicateKeyException` | `EPspDataError`, `EPspDuplicateKey` |
| `@Autowired` (iniezione) | non c'è: i DAO li crea la classe base dei controller |
| `@Service`, Hibernate (entità, sessione, caricamento pigro, HQL) | non c'è: l'SQL si scrive, `MapRow` toglie solo le assegnazioni |

## Sicurezza

Il metodo di un oggetto è codice Pascal senza i limiti delle pagine: può aprire file, processi e rete, e
**non è fermato dal tempo massimo della pagina** (il limite agisce tra un'istruzione dello script e l'altra).
Quindi: ogni metodo controlla i suoi argomenti come se venissero da un estraneo, non riceve percorsi di
file né SQL dalla pagina, e non resta in attesa senza un proprio limite di tempo.

## Che cosa non c'è

- Le pagine non creano oggetti: usano quelli registrati e quelli che ricevono dai metodi.
- Nessun accesso a `Response` dall'oggetto; di `Request` solo i quattro metodi elencati (non i file
  caricati né i valori ripetuti).
- Proprietà di tipo oggetto, `Int64`, `Variant`; proprietà indicizzate; array e record come parametri.
- Durata «per sessione» automatica: si ottiene con `Add` più `GetSession`/`SetSession`.

## A mano, in `pspengine.pas`

Serve per ciò che `pspbean` non copre: proprietà indicizzate (`Session['n']`), proprietà `Variant`, oggetti
che devono scrivere nella risposta. È il modo in cui sono fatti `Request`, `Response`,
`Server`, `Session`, `Application`, `DB`. Cinque passi, tutti in `src/pspengine.pas`:

1. **La classe**, derivata da `TScriptObject` (ha `Ctx`, il contesto dell'esecuzione: richiesta, risposta,
   sessione). I metodi sono metodi normali.
2. **Dichiarazione per il compilatore**, in `ScriptOnUses`:

       C := Sender.AddClassN(nil, 'TPspCosa');
       C.RegisterMethod('function Doppio(N: Integer): Integer');
       C.RegisterProperty('Nome', 'string', iptRW);
       Sender.AddUsedVariableN('Cosa', 'TPspCosa');

3. **Indirizzi per l'esecuzione**, in `CreateImporter`, con i nomi in maiuscolo:

       C := Result.Add2(TScriptCosa, 'TPSPCOSA');
       C.RegisterMethod(@TScriptCosa.Doppio, 'DOPPIO');
       C.RegisterPropertyHelper(@CosaNomeR, @CosaNomeW, 'NOME');

   con le funzioni d'appoggio `procedure CosaNomeR(Self: TScriptCosa; var T: string)` e
   `procedure CosaNomeW(Self: TScriptCosa; const T: string)`.
4. **L'oggetto**: un campo in `TRunContext`, creato nel costruttore e liberato nel distruttore.
5. **Il legame con la variabile**, in `RunPage`:
   `SetVariantToClass(Exec.GetVarNo(Exec.GetVar('COSA')), Ctx.SCosa);`

Regole (un errore qui si vede solo a tempo di esecuzione):

- la stringa del passo 2 e il metodo vero devono coincidere: nessuno lo controlla, e una differenza dà
  valori sbagliati o un crash, non un errore di compilazione;
- reali `Double`, mai `Extended`; nomi diversi dalle funzioni predefinite dell'interprete;
- `RegisterPropertyHelper` subito dopo la `Add2` della sua classe, altrimenti il bytecode non si carica;
- `RegisterPropertyHelperName` non va usata: in scrittura la copia di Lazarus passa il valore per
  riferimento e quella di RemObjects per valore;
- un test per ogni metodo e proprietà, da eseguire su entrambi gli interpreti.
