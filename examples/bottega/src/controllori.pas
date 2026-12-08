unit controllori;

{ I controller della bottega: uno per indirizzo. Ognuno legge la richiesta, chiede al modello,
  riempie gli oggetti che la pagina mostrerà e sceglie la vista; dopo un modulo inviato
  reindirizza. Nessuno scrive HTML: quello è delle viste in www/_viste. }

{$mode objfpc}{$H+}

interface

uses
  SysUtils, Classes, Variants, pspbean, pspmail, modello;

type
  { Ciò che fanno tutti: preparare la testata e rifiutare i moduli senza token. }
  TBottegaController = class(TPspController)
  protected
    function Sito: TSito;
    function TestoCarrello: string;
    procedure Mostra(const Titolo, Vista: string);
    procedure NonTrovata;
    { Vero se è un modulo inviato e il token è giusto; un modulo senza token è rifiutato (403). }
    function ModuloInviato: Boolean;
    function Intero(const Nome: string; Predefinito: Integer): Integer;
    { Mette nel carrello al più la giacenza; restituisce un avviso da mostrare, o ''. }
    function Metti(Id, Quanti: Integer; Somma: Boolean): string;
  end;

  THomeController = class(TBottegaController)
  public
    procedure Handle; override;
  end;

  TCategoriaController = class(TBottegaController)
  public
    procedure Handle; override;
  end;

  TProdottoController = class(TBottegaController)
  public
    procedure Handle; override;
  end;

  TCarrelloController = class(TBottegaController)
  public
    procedure Handle; override;
  end;

  { Lo stesso carrello per JavaScript: risponde JSON invece di una pagina. }
  TCarrelloApiController = class(TBottegaController)
  public
    procedure Handle; override;
  end;

  TCheckoutController = class(TBottegaController)
  public
    procedure Handle; override;
  end;

  TConfermaController = class(TBottegaController)
  public
    procedure Handle; override;
  end;

  TGrazieController = class(TBottegaController)
  public
    procedure Handle; override;
  end;

  TFotoController = class(TBottegaController)
  public
    procedure Handle; override;
  end;

  TNonTrovataController = class(TBottegaController)
  public
    procedure Handle; override;
  end;

procedure RegistraControllori;

implementation

const
  CAMPI: array[0..9] of string = ('nome', 'cognome', 'email', 'telefono', 'indirizzo', 'cap', 'citta',
    'provincia', 'paese', 'note');

{ ---------- comune ---------- }

function TBottegaController.Sito: TSito;
begin
  Result := TSito(Bean('Sito'));
end;

function TBottegaController.TestoCarrello: string;
begin
  Result := VarToStr(GetSession('carrello'));
end;

procedure TBottegaController.Mostra(const Titolo, Vista: string);
var
  S: TSito;
begin
  S := Sito;
  if S.Categorie = 0 then
    CaricaCategorie(Db, S);
  S.Titolo := Titolo;
  S.CarrelloPezzi := CarrelloPezzi(TestoCarrello);
  S.Token := CsrfToken;
  { un avviso lasciato dalla richiesta precedente si mostra una volta sola }
  S.Avviso := VarToStr(GetSession('avviso'));
  if S.Avviso <> '' then
    SetSession('avviso', '');
  View('/_viste/' + Vista + '.psp');
end;

procedure TBottegaController.NonTrovata;
begin
  NotFound;
  Mostra('Pagina non trovata', '404');
end;

function TBottegaController.ModuloInviato: Boolean;
begin
  Result := IsPost;
  if Result and not CsrfValid then
  begin
    Result := False;
    Status(403, 'Forbidden');
    ContentType('text/plain; charset=utf-8');
    Write('Modulo scaduto o non valido: torna indietro e ricarica la pagina.');
  end;
end;

function TBottegaController.Intero(const Nome: string; Predefinito: Integer): Integer;
var
  S: string;
begin
  S := Form(Nome);
  if S = '' then
    S := QueryString(Nome);
  if Length(S) > 9 then
    Result := Predefinito
  else
    Result := StrToIntDef(S, Predefinito);
end;

{ ---------- catalogo ---------- }

procedure THomeController.Handle;
var
  H: THome;
  I: Integer;
  C: TCategoria;
  E: TElenco;
begin
  H := THome(Bean('Home'));
  CaricaCategorie(Db, Sito);
  UltimiArrivi(Db, H.Arrivi, 5);
  OfferteDelMese(Db, H.Offerte, 5);
  for I := 0 to Sito.Categorie - 1 do
  begin
    C := Sito.Categoria(I);
    E := H.NuovaClassifica;
    E.Titolo := C.Nome;
    E.Indirizzo := 'categoria/' + C.Slug;
    PiuVenduti(Db, C.Id, E, 5);
  end;
  Mostra('Benvenuti', 'home');
end;

procedure TCategoriaController.Handle;
var
  C: TCategoria;
  E: TElenco;
  Ordine: string;
begin
  CaricaCategorie(Db, Sito);
  C := Sito.TrovaCategoria(QueryString('c'));
  if C = nil then
  begin
    NonTrovata;
    Exit;
  end;
  E := TElenco(Bean('Elenco'));
  Ordine := QueryString('o');
  ProdottiDiCategoria(Db, C.Id, Ordine, Intero('p', 1), E);
  E.Titolo := C.Nome;
  E.Descrizione := C.Descrizione;
  E.Indirizzo := 'categoria/' + C.Slug;
  E.Ordine := Ordine;
  Mostra(C.Nome, 'categoria');
end;

{ Tre indirizzi, un prodotto: /giardino/cesoie-da-potatura è quello ufficiale; /prodotto/nome e
  /prodotto/24 vi rimandano per sempre. }
procedure TProdottoController.Handle;
var
  P: TProdotto;
  S: TScheda;
  Chi, Verso: string;
  Ufficiale: Boolean;
begin
  Ufficiale := QueryString('cat') <> '';
  if Ufficiale then
    P := TrovaProdotto(Db, 0, QueryString('slug'), QueryString('cat'))
  else
  begin
    Chi := QueryString('id');
    if (Chi <> '') and (Length(Chi) <= 9) and (StrToIntDef(Chi, -1) > 0) then
      P := TrovaProdotto(Db, StrToInt(Chi), '', '')
    else
      P := TrovaProdotto(Db, 0, Chi, '');
  end;
  if P = nil then
  begin
    NonTrovata;
    Exit;
  end;
  if (not Ufficiale) and (Copy(P.Indirizzo, 1, 9) <> 'prodotto/') then
  begin
    Verso := '/' + P.Indirizzo;
    if QueryString('foto') <> '' then
      Verso := Verso + '?foto=' + IntToStr(Intero('foto', 1));
    P.Free;
    RedirectPermanent(Verso);
    Exit;
  end;
  S := TScheda(Bean('Scheda'));
  S.Imposta(P);
  CaricaDati(Db, S);
  S.Foto := Intero('foto', 1);
  if (S.Foto < 1) or (S.Foto > 4) then
    S.Foto := 1;
  Sito.Canonico := '/' + P.Indirizzo;
  Mostra(P.Nome, 'prodotto');
end;

{ ---------- carrello ---------- }

function TBottegaController.Metti(Id, Quanti: Integer; Somma: Boolean): string;
var
  P: TProdotto;
  Testo: string;
begin
  Result := '';
  P := TrovaProdotto(Db, Id, '', '');
  if P = nil then
    Exit('Quel prodotto non è più in catalogo.');
  try
    Testo := TestoCarrello;
    if Somma then
      Inc(Quanti, CarrelloQuanti(Testo, Id));
    if Quanti > P.Giacenza then
    begin
      Quanti := P.Giacenza;
      Result := Format('Di «%s» ne restano solo %d.', [P.Nome, P.Giacenza]);
    end;
    if Quanti < 0 then
      Quanti := 0;
    SetSession('carrello', CarrelloImposta(Testo, Id, Quanti));
  finally
    P.Free;
  end;
end;

procedure TCarrelloController.Handle;
var
  Azione, Avviso: string;
  Id: Integer;
begin
  if IsPost then
  begin
    if not ModuloInviato then
      Exit;
    Azione := Form('azione');
    Id := Intero('id', 0);
    Avviso := '';
    if Azione = 'aggiungi' then
      Avviso := Metti(Id, Intero('quanti', 1), True)
    else if Azione = 'cambia' then
      Avviso := Metti(Id, Intero('quanti', 1), False)
    else if Azione = 'togli' then
      SetSession('carrello', CarrelloImposta(TestoCarrello, Id, 0));
    if Avviso <> '' then
      SetSession('avviso', Avviso);
    { dopo un modulo si reindirizza: ricaricare la pagina non lo invia di nuovo }
    Redirect('/carrello');
    Exit;
  end;
  TCarrello(Bean('Carrello')).Carica(TestoCarrello);
  Mostra('Carrello', 'carrello');
end;

function Json(const S: string): string;
var
  I: Integer;
begin
  Result := '"';
  for I := 1 to Length(S) do
    case S[I] of
      '"': Result := Result + '\"';
      '\': Result := Result + '\\';
      #0..#31: Result := Result + '\u' + IntToHex(Ord(S[I]), 4);
      '<': Result := Result + '<';
    else
      Result := Result + S[I];
    end;
  Result := Result + '"';
end;

procedure TCarrelloApiController.Handle;
var
  Avviso: string;
begin
  ContentType('application/json; charset=utf-8');
  if not IsPost then
  begin
    Status(405, 'Method Not Allowed');
    Write('{"errore":"solo POST"}');
    Exit;
  end;
  if not CsrfValid then
  begin
    Status(403, 'Forbidden');
    Write('{"errore":"token non valido"}');
    Exit;
  end;
  Avviso := Metti(Intero('id', 0), Intero('quanti', 1), True);
  Write('{"pezzi":' + IntToStr(CarrelloPezzi(TestoCarrello)) + ',"avviso":' + Json(Avviso) + '}');
end;

{ ---------- checkout ---------- }

procedure Controlla(M: TModulo; const Campo, Che: string; Massimo: Integer; Obbligatorio: Boolean);
var
  V: string;
begin
  V := M.Valore(Campo);
  if Obbligatorio and (V = '') then
    M.Sbagliato(Campo, 'Scrivi ' + Che + '.')
  else if Length(UTF8Decode(V)) > Massimo then
    M.Sbagliato(Campo, Format('Al massimo %d caratteri.', [Massimo]));
end;

function SoloCifre(const S: string): Boolean;
var
  I: Integer;
begin
  Result := S <> '';
  for I := 1 to Length(S) do
    if not (S[I] in ['0'..'9']) then
      Exit(False);
end;

{ Primo passo: i dati del cliente. Giusti, restano nella sessione e si passa alla conferma. }
procedure TCheckoutController.Handle;
var
  M: TModulo;
  I: Integer;
  V: string;
begin
  if CarrelloPezzi(TestoCarrello) = 0 then
  begin
    Redirect('/carrello');
    Exit;
  end;
  M := TModulo(Bean('Modulo'));
  if IsPost then
  begin
    if not ModuloInviato then
      Exit;
    for I := 0 to High(CAMPI) do
      M.Imposta(CAMPI[I], Trim(Form(CAMPI[I])));
    M.Imposta('provincia', UpperCase(M.Valore('provincia')));
    Controlla(M, 'nome', 'il nome', 60, True);
    Controlla(M, 'cognome', 'il cognome', 60, True);
    Controlla(M, 'indirizzo', 'via e numero', 120, True);
    Controlla(M, 'citta', 'la città', 80, True);
    Controlla(M, 'telefono', 'il telefono', 30, False);
    Controlla(M, 'note', 'le note', 500, False);
    if not PspIsEmail(M.Valore('email')) then
      M.Sbagliato('email', 'Scrivi un indirizzo email valido: serve per la conferma.');
    if ZonaDi(Db, M.Valore('paese'), '') = '' then
      M.Sbagliato('paese', 'Scegli un paese dall’elenco.')
    else if M.Valore('paese') = 'IT' then
    begin
      V := M.Valore('cap');
      if (Length(V) <> 5) or not SoloCifre(V) then
        M.Sbagliato('cap', 'Il CAP italiano ha cinque cifre.');
      V := M.Valore('provincia');
      if (Length(V) <> 2) or not (V[1] in ['A'..'Z']) or not (V[2] in ['A'..'Z']) then
        M.Sbagliato('provincia', 'La sigla della provincia ha due lettere.');
    end
    else
      Controlla(M, 'cap', 'il codice postale', 12, True);
    if M.Errori = 0 then
    begin
      for I := 0 to High(CAMPI) do
        SetSession('ck_' + CAMPI[I], M.Valore(CAMPI[I]));
      SetSession('ck_ok', '1');
      Redirect('/conferma');
      Exit;
    end;
  end
  else
  begin
    for I := 0 to High(CAMPI) do
      M.Imposta(CAMPI[I], VarToStr(GetSession('ck_' + CAMPI[I])));
    if M.Valore('paese') = '' then
      M.Imposta('paese', 'IT');
  end;
  CaricaPaesi(Db, TOpzioni(Bean('Paesi')));
  Mostra('I tuoi dati', 'checkout');
end;

{ Secondo passo: spedizione e pagamento, poi l'ordine. Prezzi, giacenze e tariffe si rileggono
  dalla base: dalla sessione e dal modulo arrivano solo le scelte. }
procedure TConfermaController.Handle;
var
  M: TModulo;
  C: TCarrello;
  Tariffe, Pagamenti: TOpzioni;
  Zona, Modo, Codice: string;
  I, T: Integer;
  Italia: Boolean;
begin
  C := TCarrello(Bean('Carrello'));
  C.Carica(TestoCarrello);
  if C.Conta = 0 then
  begin
    Redirect('/carrello');
    Exit;
  end;
  M := TModulo(Bean('Modulo'));
  for I := 0 to High(CAMPI) do
    M.Imposta(CAMPI[I], VarToStr(GetSession('ck_' + CAMPI[I])));
  Zona := ZonaDi(Db, M.Valore('paese'), M.Valore('provincia'));
  if (VarToStr(GetSession('ck_ok')) <> '1') or (Zona = '') then
  begin
    Redirect('/checkout');
    Exit;
  end;
  Italia := (Zona = 'IT') or (Zona = 'IT-ISOLE');
  Tariffe := TOpzioni(Bean('Tariffe'));
  CaricaTariffe(Db, Zona, C, Tariffe);
  if Zona = 'IT' then Tariffe.Titolo := 'Italia'
  else if Zona = 'IT-ISOLE' then Tariffe.Titolo := 'Italia, isole'
  else if Zona = 'UE' then Tariffe.Titolo := 'Unione Europea'
  else Tariffe.Titolo := 'resto del mondo';
  Pagamenti := TOpzioni(Bean('Pagamenti'));
  Pagamenti.Aggiungi('carta', 'Carta di prova', 'Nessun dato richiesto: il pagamento è simulato.', 0);
  Pagamenti.Aggiungi('bonifico', 'Bonifico bancario', 'L’ordine parte quando arriva il bonifico.', 0);
  if Italia then
    Pagamenti.Aggiungi('contrassegno', 'Contrassegno', 'Paghi al corriere alla consegna (non con il ritiro in negozio).', CONTRASSEGNO_CENT);

  if IsPost then
  begin
    if not ModuloInviato then
      Exit;
    Tariffe.Scelta := Form('sped');
    Pagamenti.Scelta := Form('modo');
    T := Tariffe.Cerca(Tariffe.Scelta);
    Modo := Pagamenti.Scelta;
    if T < 0 then
      M.Sbagliato('sped', 'Scegli come ricevere l’ordine.');
    if (Pagamenti.Cerca(Modo) < 0) or ((Modo = 'contrassegno') and (Tariffe.Scelta = 'ritiro')) then
      M.Sbagliato('modo', 'Scegli un modo di pagamento.');
    if M.Errori = 0 then
    begin
      Codice := CreaOrdine(Db, C, M, Tariffe.Nome(T), Tariffe.Importo(T), Modo);
      if Codice = '' then
      begin
        SetSession('avviso', 'Nel frattempo un prodotto del carrello è finito o ne resta meno: controlla le quantità.');
        Redirect('/carrello');
        Exit;
      end;
      SetSession('carrello', '');
      SetSession('ordine', Codice);
      Redirect('/grazie/' + Codice);
      Exit;
    end;
  end
  else
  begin
    if Tariffe.Conta > 0 then
      Tariffe.Scelta := Tariffe.Codice(0);
    Pagamenti.Scelta := 'carta';
  end;
  Mostra('Spedizione e pagamento', 'conferma');
end;

{ L'ordine si mostra solo alla sessione che lo ha concluso: il codice è prevedibile. }
procedure TGrazieController.Handle;
var
  Codice: string;
begin
  Codice := QueryString('codice');
  if (Codice = '') or (VarToStr(GetSession('ordine')) <> Codice) or
    not TOrdine(Bean('Ordine')).Carica(Codice) then
  begin
    NonTrovata;
    Exit;
  end;
  Mostra('Grazie!', 'grazie');
end;

{ ---------- il resto ---------- }

{ Le foto dei prodotti sono disegnate qui, come SVG, dal nome e dal colore del prodotto: il sito
  dimostrativo non porta con sé file di immagini. }
procedure TFotoController.Handle;
var
  Id, N, I, Seme: Integer;
  Nome, Colore, Punti: string;
begin
  Id := StrToIntDef(QueryString('id'), 0);
  N := StrToIntDef(QueryString('n'), 1);
  if (N < 1) or (N > 4) then
    N := 1;
  Db.Prepare(BASE, 'select nome, colore from prodotti where id = :id');
  Db.Param('id', Id);
  if Db.EOF then
  begin
    NotFound;
    ContentType('text/plain; charset=utf-8');
    Write('Nessuna foto.');
    Exit;
  end;
  Nome := Db.Field('nome');
  Colore := Db.Field('colore');
  { il colore viene dalla base, ma finisce in un attributo: solo #rrggbb }
  if (Length(Colore) <> 7) or (Colore[1] <> '#') then
    Colore := '#888888';
  for I := 2 to 7 do
    if not (Colore[I] in ['0'..'9', 'a'..'f', 'A'..'F']) then
      Colore := '#888888';
  ContentType('image/svg+xml');
  Write('<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 600 600" width="600" height="600">');
  Write('<rect width="600" height="600" fill="#f4f1ea"/>');
  Seme := Id * 7 + N * 13;
  case N of
    1: Write('<circle cx="300" cy="280" r="170" fill="' + Colore + '"/>');
    2: Write('<rect x="130" y="110" width="340" height="340" rx="36" fill="' + Colore + '" transform="rotate(' + IntToStr(Seme mod 20 - 10) + ' 300 280)"/>');
    3:
      begin
        Punti := '';
        for I := 0 to 5 do
          Punti := Punti + IntToStr(300 + Round(180 * Cos(I * Pi / 3 + Seme))) + ',' + IntToStr(280 + Round(180 * Sin(I * Pi / 3 + Seme))) + ' ';
        Write('<polygon points="' + Trim(Punti) + '" fill="' + Colore + '"/>');
      end;
  else
    for I := 0 to 2 do
      Write('<circle cx="' + IntToStr(180 + I * 120) + '" cy="' + IntToStr(220 + ((Seme + I * 37) mod 120)) + '" r="80" fill="' + Colore + '" opacity="0.7"/>');
  end;
  Nome := StringReplace(StringReplace(StringReplace(Nome, '&', '&amp;', [rfReplaceAll]), '<', '&lt;', [rfReplaceAll]), '>', '&gt;', [rfReplaceAll]);
  Write('<text x="300" y="540" text-anchor="middle" font-family="Georgia, serif" font-size="30" fill="#333">' + Nome + '</text>');
  Write('</svg>');
end;

procedure TNonTrovataController.Handle;
begin
  NonTrovata;
end;

{ L'ordine conta: fra i modelli vince il primo, e /{cat}/{slug} prende ogni indirizzo di due
  pezzi rimasto. I file veri (stile.css, bottega.js) hanno comunque la precedenza. }
procedure RegistraControllori;
begin
  PspBeans.AddController('/', THomeController);
  PspBeans.AddController('/categoria/{c}', TCategoriaController);
  PspBeans.AddController('/prodotto/{id}', TProdottoController);
  PspBeans.AddController('/carrello', TCarrelloController);
  PspBeans.AddController('/api/carrello', TCarrelloApiController);
  PspBeans.AddController('/checkout', TCheckoutController);
  PspBeans.AddController('/conferma', TConfermaController);
  PspBeans.AddController('/grazie/{codice}', TGrazieController);
  PspBeans.AddController('/foto/{id}/{n}', TFotoController);
  PspBeans.AddController('/{cat}/{slug}', TProdottoController);
  PspBeans.AddController('/{altro}', TNonTrovataController);
end;

end.
