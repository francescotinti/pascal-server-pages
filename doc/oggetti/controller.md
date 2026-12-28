# Controller: il codice prima della pagina («Model 2», MVC)

[English](../en/objects/controllers.md) · **Italiano**

Fa parte di [`OGGETTI.md`](../OGGETTI.md).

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
      Scheda: TScheda;
    begin
      Scheda := TScheda(Bean('Scheda'));         // lo stesso oggetto che la vista chiamerà Scheda
      if not Schede().Trova(QueryString('id'), Scheda) then   // un DAO: le query non stanno nel controller
      begin
        NotFound();                              // stato 404…
        View('404');                             // …e la vista che lo dice
        Exit;
      end;
      View('prodotto');                          // views/prodotto.psp
    end;

    PspBeans().Add('Scheda', 'TScheda');
    PspBeans().AddController('/prodotto/{id}', TProdottoController);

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
| `OnceToken`, `OnceValid` | contro il doppio invio: un token nuovo per il campo `once` del modulo (apre la sessione), e il controllo, vero la prima volta che quel campo torna e mai più (`Session.OnceToken`, `Session.CheckOnce` nelle pagine) |
| `Flash('nome', V)`, `FlashValue('nome')` | un valore per la richiesta successiva (dopo un `Redirect`): chi lo legge lo consuma. Nelle pagine: `Flash('nome')`, `SetFlash('nome', V)` |
| `Json(Testo)` | risposta `application/json`; il testo da `PspJsonOf(Oggetto)` o da un `TPspJsonObject` (`Text()`), unità `pspjson` |
| `OnError(E)` | chiamata se `Get`/`Post` sollevano un'eccezione: se restituisce `True` la risposta è quella che ha preparato; scritta nella classe base vale per tutto il sito |
| `SendMail(A, Oggetto, Testo)`, `MailEnabled` | come `Server.SendMail` nelle pagine (stessi limiti) |
| `MailHtml(Html)`, `MailReplyTo(A)`, `MailCc(A)`, `MailBcc(A)`, `MailAttach(Nome, Tipo, Contenuto)`, `MailAttachUpload(Nome)` | preparano il prossimo `SendMail` del controller, come i metodi `Server.Mail…` nelle pagine (`MANUALE.md`, «HTML, copie e allegati») |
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
- Come ogni metodo di un oggetto, il controller **non è fermato dai limiti della pagina**, che contano le
  istruzioni dello script (le sue query sì: 5 secondi per istruzione).
- Un'eccezione che `OnError` gestisce non è più un errore 500: la risposta è la sua.

## Intercettori: codice attorno a ogni controller

    type
      TGuardia = class(TPspInterceptor)
      public
        function Before(Controller: TPspController): Boolean; override;
        procedure After(Controller: TPspController); override;
      end;

    PspBeans().AddInterceptor(TGuardia);

- `Before` gira prima del controller, nell'ordine di registrazione. Se restituisce `False` il controller
  non gira e la risposta è quella preparata lì (di solito `Redirect('/entra')`).
- `After` gira dopo il controller e prima della vista, in ordine inverso: riempie ciò che ogni vista si
  aspetta (nella bottega la testata: categorie, pezzi nel carrello, avviso). Gira anche dopo un'eccezione
  gestita da `OnError`; con `Controller.HasView` si evita il lavoro per JSON, immagini e reindirizzamenti.
- Un intercettore ha gli stessi strumenti di un controller (`Bean`, `Db`, sessione, `Redirect`…).
- `PspBeans().AddInterceptorFor('/admin', TGuardia)` lo lega a un pezzo del sito: gira per `/admin` e per
  tutto ciò che sta sotto (`/admin/ordini/7`), non per `/administrator`. Con `AddInterceptor` vale ovunque.
