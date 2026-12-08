unit ModelBase;

{ Le regole del negozio che non dipendono dalla base di dati. I prezzi sono interi in centesimi,
  IVA inclusa. }

{$mode objfpc}{$H+}

interface

uses
  SysUtils;

const
  IVA = 22;
  PER_PAGINA = 9;
  CONTRASSEGNO_CENT = 390;

const
  { le misure in cui si salva una foto caricata: nome e lato più lungo, in punti }
  TAGLIE_FOTO: array[0..2] of string = ('mini', 'media', 'grande');
  LATI_FOTO: array[0..2] of Integer = (160, 600, 1200);
  { i gruppi di azioni del registro: la parte prima del punto (prodotto.creato → prodotto) }
  GRUPPI_REGISTRO: array[0..6] of string = ('accesso', 'prodotto', 'foto', 'categoria', 'ordine', 'utente', 'recupero');
  { quante foto può avere un prodotto }
  FOTO_MASSIME = 8;
  { miniatura e media sono quadrate, ritagliate al centro; la grande mostra la foto intera }
  QUADRATE_FOTO: array[0..2] of Boolean = (True, True, False);
  { i tipi accettati, come li riconosce il motore dal contenuto, e l'estensione dell'originale }
  TIPI_FOTO: array[0..2] of string = ('image/jpeg', 'image/png', 'image/webp');
  ESTENSIONI_FOTO: array[0..2] of string = ('.jpg', '.png', '.webp');
  { chi può entrare nell'area riservata, e che cosa vede }
  RUOLI: array[0..2] of string = ('amministratore', 'catalogo', 'ordini');
  DESCRIZIONI_RUOLI: array[0..2] of string = ('tutto, utenti compresi', 'prodotti, categorie e foto', 'gli ordini dei clienti');
  PAROLA_MINIMA = 10;
  { gli stati che un ordine può avere, per chi amministra }
  STATI_ORDINE: array[0..4] of string = ('pagato', 'in attesa del bonifico', 'da pagare alla consegna',
    'spedito', 'annullato');

{ I ruoli dell'area riservata. Zona è il pezzo d'indirizzo dopo /admin/ (ordini, prodotti,
  utenti, profilo, esci): l'amministratore può tutto, gli altri la propria zona; profilo e uscita
  sono di chiunque sia entrato; una zona che qui non è nominata è solo dell'amministratore. }
function RuoloValido(const Ruolo: string): Boolean;
function RuoloPuo(const Ruolo, Zona: string): Boolean;
{ Dove va chi è appena entrato. }
function CasaDelRuolo(const Ruolo: string): string;
{ Da 3 a 40 fra lettere minuscole, cifre, punto e trattino. }
function NomeUtenteValido(const Nome: string): Boolean;
{ Una parola d'ordine che si può accettare: da PAROLA_MINIMA a 200 caratteri. }
function ParolaAccettabile(const Parola: string): Boolean;
function Html(const Testo: string): string;
{ 1234 → «12,34», per un campo da modificare. }
function EuroSemplice(Centesimi: Integer): string;
{ «12», «12,5», «12,50» o «12.50» → 1200, 1250, 1250, 1250. Falso se non è un importo. }
function EuroInCentesimi(const Testo: string; out Centesimi: Integer): Boolean;
{ Una foto caricata si salva in tre misure, sempre JPEG: il nome del file di una misura
  ('foto-12-media.jpg': il numero è quello della foto, non del prodotto), e la misura valida più vicina a una parola qualsiasi. }
function NomeFoto(Id: Integer; const Taglia: string): string;
{ I nomi di prima, quando ogni prodotto aveva una foto sola: servono a convertire quelle già caricate. }
function NomeFotoVecchia(ProdottoId: Integer; const Taglia: string): string;
function NomeOriginaleVecchio(ProdottoId: Integer; const Estensione: string): string;
{ Il pezzo d'indirizzo di una categoria: da 2 a 40 fra minuscole, cifre e trattini, non in testa
  né in coda, e diverso dalle parole che il sito usa già come primo pezzo (admin, carrello…). }
function SlugCategoriaValido(const Slug: string): Boolean;
{ #rrggbb }
function ColoreValido(const Colore: string): Boolean;
function TagliaFoto(const Parola: string): string;
{ Il file caricato, tenuto così com'è per poter rifare le misure: non viene mai servito.
  L'estensione viene dal tipo vero del file ('' se non è fra quelli accettati). }
function NomeOriginale(Id: Integer; const Estensione: string): string;
function EstensioneFoto(const Tipo: string): string;
{ 1234 → «12,34 €». }
function Euro(Centesimi: Integer): string;
{ Quanto costa in più quel modo di pagamento. }
function Supplemento(const Modo: string): Integer;
{ Come si chiama per il cliente una zona di consegna (IT, IT-ISOLE, UE, MONDO). }
function NomeZona(const Zona: string): string;

implementation

function ParolaAccettabile(const Parola: string): Boolean;
begin
  Result := (Length(Parola) >= PAROLA_MINIMA) and (Length(Parola) <= 200);
end;

function Html(const Testo: string): string;
begin
  Result := StringReplace(Testo, '&', '&amp;', [rfReplaceAll]);
  Result := StringReplace(Result, '<', '&lt;', [rfReplaceAll]);
  Result := StringReplace(Result, '>', '&gt;', [rfReplaceAll]);
  Result := StringReplace(Result, '"', '&quot;', [rfReplaceAll]);
end;

function RuoloValido(const Ruolo: string): Boolean;
var
  Indice: Integer;
begin
  Result := False;
  for Indice := 0 to High(RUOLI) do
    if Ruolo = RUOLI[Indice] then
      Result := True;
end;

function RuoloPuo(const Ruolo, Zona: string): Boolean;
begin
  if not RuoloValido(Ruolo) then
    Result := False
  else if (Ruolo = 'amministratore') or (Zona = 'profilo') or (Zona = 'esci') then
    Result := True
  else if Ruolo = 'catalogo' then
    Result := (Zona = 'prodotti') or (Zona = 'categorie')
  else
    Result := Zona = 'ordini';
end;

function CasaDelRuolo(const Ruolo: string): string;
begin
  if Ruolo = 'catalogo' then
    Result := '/admin/prodotti'
  else
    Result := '/admin/ordini';
end;

function NomeUtenteValido(const Nome: string): Boolean;
var
  Posizione: Integer;
begin
  Result := (Length(Nome) >= 3) and (Length(Nome) <= 40);
  for Posizione := 1 to Length(Nome) do
    if not (Nome[Posizione] in ['a'..'z', '0'..'9', '.', '-']) then
      Result := False;
end;

function EuroSemplice(Centesimi: Integer): string;
begin
  Result := Format('%d,%.2d', [Centesimi div 100, Centesimi mod 100]);
end;

function EuroInCentesimi(const Testo: string; out Centesimi: Integer): Boolean;
var
  Intera, Decimale: string;
  Separatore, Posizione: Integer;
begin
  Centesimi := 0;
  Separatore := Pos(',', Testo);
  if Separatore = 0 then
    Separatore := Pos('.', Testo);
  if Separatore = 0 then
  begin
    Intera := Testo;
    Decimale := '00';
  end
  else
  begin
    Intera := Copy(Testo, 1, Separatore - 1);
    Decimale := Copy(Testo, Separatore + 1, 10);
    if Length(Decimale) = 1 then
      Decimale := Decimale + '0';
  end;
  Result := (Intera <> '') and (Length(Intera) <= 6) and (Length(Decimale) = 2);
  if not Result then
    Exit;
  for Posizione := 1 to Length(Intera) do
    if not (Intera[Posizione] in ['0'..'9']) then
      Exit(False);
  for Posizione := 1 to 2 do
    if not (Decimale[Posizione] in ['0'..'9']) then
      Exit(False);
  Centesimi := StrToInt(Intera) * 100 + StrToInt(Decimale);
end;

function NomeFoto(Id: Integer; const Taglia: string): string;
begin
  Result := 'foto-' + IntToStr(Id) + '-' + Taglia + '.jpg';
end;

function NomeFotoVecchia(ProdottoId: Integer; const Taglia: string): string;
begin
  Result := 'prodotto-' + IntToStr(ProdottoId) + '-' + Taglia + '.jpg';
end;

function NomeOriginaleVecchio(ProdottoId: Integer; const Estensione: string): string;
begin
  Result := 'originale-prodotto-' + IntToStr(ProdottoId) + Estensione;
end;

function SlugCategoriaValido(const Slug: string): Boolean;
const
  RISERVATI: array[0..11] of string = ('admin', 'api', 'carrello', 'categoria', 'checkout', 'conferma',
    'foto', 'grazie', 'listino', 'prodotto', 'robots', 'sitemap');
var
  Indice: Integer;
begin
  Result := (Length(Slug) >= 2) and (Length(Slug) <= 40) and (Slug[1] <> '-') and (Slug[Length(Slug)] <> '-');
  for Indice := 1 to Length(Slug) do
    if not (Slug[Indice] in ['a'..'z', '0'..'9', '-']) then
      Result := False;
  for Indice := 0 to High(RISERVATI) do
    if Slug = RISERVATI[Indice] then
      Result := False;
end;

function ColoreValido(const Colore: string): Boolean;
var
  Indice: Integer;
begin
  Result := (Length(Colore) = 7) and (Colore[1] = '#');
  if Result then
    for Indice := 2 to 7 do
      if not (Colore[Indice] in ['0'..'9', 'a'..'f', 'A'..'F']) then
        Result := False;
end;

function NomeOriginale(Id: Integer; const Estensione: string): string;
begin
  Result := 'originale-foto-' + IntToStr(Id) + Estensione;
end;

function EstensioneFoto(const Tipo: string): string;
var
  Indice: Integer;
begin
  Result := '';
  for Indice := 0 to High(TIPI_FOTO) do
    if Tipo = TIPI_FOTO[Indice] then
      Result := ESTENSIONI_FOTO[Indice];
end;

function TagliaFoto(const Parola: string): string;
var
  Indice: Integer;
begin
  for Indice := 0 to High(TAGLIE_FOTO) do
    if Parola = TAGLIE_FOTO[Indice] then
      Exit(Parola);
  Result := 'media';
end;

function Euro(Centesimi: Integer): string;
begin
  Result := Format('%d,%.2d €', [Centesimi div 100, Centesimi mod 100]);
end;

function Supplemento(const Modo: string): Integer;
begin
  if Modo = 'contrassegno' then
    Result := CONTRASSEGNO_CENT
  else
    Result := 0;
end;

function NomeZona(const Zona: string): string;
begin
  if Zona = 'IT' then Result := 'Italia'
  else if Zona = 'IT-ISOLE' then Result := 'Italia, isole'
  else if Zona = 'UE' then Result := 'Unione Europea'
  else Result := 'resto del mondo';
end;

end.
