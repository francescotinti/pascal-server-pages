{ Le regole del negozio che non dipendono dalla base di dati. I prezzi sono interi in centesimi,
  IVA inclusa. Stesse regole di examples/bottega/src/models/ModelBase.pas. }
unit modelbase;

interface

uses
  SysUtils, StrUtils, DateUtils, psputil;

const
  IVA = 22;
  PER_PAGINA = 9;
  CONTRASSEGNO_CENT = 390;

const
  { le misure in cui si salva una foto caricata: nome e lato più lungo, in punti }
  TAGLIE_FOTO: array[0..2] of string = ('mini', 'media', 'grande');
  LATI_FOTO: array[0..2] of Int = (160, 600, 1200);
  { i gruppi di azioni del registro: la parte prima del punto (prodotto.creato → prodotto) }
  GRUPPI_REGISTRO: array[0..9] of string = ('accesso', 'prodotto', 'foto', 'categoria', 'ordine', 'utente', 'recupero', 'token', 'logger', 'lavoro');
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
{ Il numero scritto in Testo, o Predefinito se non è un numero: le regole sono quelle di
  StrToIntDef di Free Pascal (spazi davanti, segno, le basi $, 0x, & e %; di un numero che non
  sta in 32 bit restano i 32 bit bassi, e si rifiuta solo oltre i 64), perché gli stessi
  indirizzi diano le stesse pagine nelle due versioni del sito. Chi non vuole numeri enormi
  guarda prima la lunghezza del testo, come fa Intero nei controller. }
function Numero(const Testo: string; Predefinito: Int): Int;
{ 1234 → «12,34», per un campo da modificare. }
function EuroSemplice(Centesimi: Int): string;
{ «12», «12,5», «12,50» o «12.50» → 1200, 1250, 1250, 1250. Falso se non è un importo. }
function EuroInCentesimi(const Testo: string; var Centesimi: Int): Boolean;
{ Una foto caricata si salva in tre misure, sempre JPEG: il nome del file di una misura
  ('foto-12-media.jpg': il numero è quello della foto, non del prodotto). }
function NomeFoto(Id: Int; const Taglia: string): string;
{ I nomi di prima, quando ogni prodotto aveva una foto sola: servono a convertire quelle già caricate. }
function NomeFotoVecchia(ProdottoId: Int; const Taglia: string): string;
function NomeOriginaleVecchio(ProdottoId: Int; const Estensione: string): string;
{ Il pezzo d'indirizzo di una categoria: da 2 a 40 fra minuscole, cifre e trattini, non in testa
  né in coda, e diverso dalle parole che il sito usa già come primo pezzo (admin, carrello…). }
function SlugCategoriaValido(const Slug: string): Boolean;
{ #rrggbb }
function ColoreValido(const Colore: string): Boolean;
{ La misura valida più vicina a una parola qualsiasi. }
function TagliaFoto(const Parola: string): string;
{ Il file caricato, tenuto così com'è per poter rifare le misure: non viene mai servito.
  L'estensione viene dal tipo vero del file ('' se non è fra quelli accettati). }
function NomeOriginale(Id: Int; const Estensione: string): string;
function EstensioneFoto(const Tipo: string): string;
{ 1234 → «12,34 €». }
function Euro(Centesimi: Int): string;
{ Una data con l'ora come la si mostra, «2026-12-19 18:05»; vuoto per la data zero (anno 0), e la
  sola data se è mezzanotte in punto (nella base c'era solo il giorno: l'ordine dimostrativo). }
function DataOra(const Momento: TDateTime): string;
{ lo stesso da un numero di secondi dal 1970 (così il motore tiene le date dei token); '' per zero }
function DataOraDaSecondi(Secondi: Int64): string;
{ Quanto costa in più quel modo di pagamento. }
function Supplemento(const Modo: string): Int;
{ Come si chiama per il cliente una zona di consegna (IT, IT-ISOLE, UE, MONDO). }
function NomeZona(const Zona: string): string;

implementation

const
  MINUSCOLE = 'abcdefghijklmnopqrstuvwxyz';
  CIFRE = '0123456789';

function ParolaAccettabile(const Parola: string): Boolean;
begin
  Result := (Length(Parola) >= PAROLA_MINIMA) and (Length(Parola) <= 200);
end;

function Html(const Testo: string): string;
begin
  Result := ReplaceAll(Testo, '&', '&amp;');
  Result := ReplaceAll(Result, '<', '&lt;');
  Result := ReplaceAll(Result, '>', '&gt;');
  Result := ReplaceAll(Result, '"', '&quot;');
end;

function Numero(const Testo: string; Predefinito: Int): Int;
const
  DUE_ALLA_32 = 4294967296;
var
  Posizione, Base, Cifra, Cifre, Significative, MassimeCifre: Int;
  Negativo: Boolean;
  Valore: Int64;
  Segno: UInt8;
begin
  Result := Predefinito;
  Posizione := 0;
  while (Posizione < Length(Testo)) and ((Testo[Posizione] = 32) or (Testo[Posizione] = 9)) do
    Posizione := Posizione + 1;
  Negativo := False;
  if (Posizione < Length(Testo)) and ((Testo[Posizione] = Ord('-')) or (Testo[Posizione] = Ord('+'))) then
  begin
    Negativo := Testo[Posizione] = Ord('-');
    Posizione := Posizione + 1;
  end;
  Base := 10;
  MassimeCifre := 19;
  if Posizione < Length(Testo) then
  begin
    Segno := Testo[Posizione];
    if (Segno = Ord('$')) or (Segno = Ord('x')) or (Segno = Ord('X')) then
    begin
      Base := 16;
      Posizione := Posizione + 1;
    end
    else if (Segno = Ord('0')) and (Posizione + 1 < Length(Testo))
      and ((Testo[Posizione + 1] = Ord('x')) or (Testo[Posizione + 1] = Ord('X'))) then
    begin
      Base := 16;
      Posizione := Posizione + 2;
    end
    else if Segno = Ord('%') then
    begin
      Base := 2;
      Posizione := Posizione + 1;
    end
    else if Segno = Ord('&') then
    begin
      Base := 8;
      Posizione := Posizione + 1;
    end;
  end;
  { quante cifre stanno in 64 bit }
  if Base = 16 then
    MassimeCifre := 16
  else if Base = 8 then
    MassimeCifre := 21
  else if Base = 2 then
    MassimeCifre := 64;
  Valore := 0;
  Cifre := 0;
  Significative := 0;
  while Posizione < Length(Testo) do
  begin
    Segno := Testo[Posizione];
    if (Segno >= Ord('0')) and (Segno <= Ord('9')) then
      Cifra := Segno - Ord('0')
    else if (Segno >= Ord('a')) and (Segno <= Ord('f')) then
      Cifra := Segno - Ord('a') + 10
    else if (Segno >= Ord('A')) and (Segno <= Ord('F')) then
      Cifra := Segno - Ord('A') + 10
    else
      Exit;
    if Cifra >= Base then
      Exit;
    if (Significative > 0) or (Cifra > 0) then
      Significative := Significative + 1;
    if Significative > MassimeCifre then
      Exit;
    if Base = 10 then
    begin
      if Valore > (9223372036854775807 - Cifra) div 10 then
        Exit;
      Valore := Valore * 10 + Cifra;
    end
    else
      { nelle altre basi bastano i 32 bit bassi }
      Valore := (Valore * Base + Cifra) mod DUE_ALLA_32;
    Cifre := Cifre + 1;
    Posizione := Posizione + 1;
  end;
  if Cifre = 0 then
    Exit;
  if Negativo then
    Valore := -Valore;
  { i 32 bit bassi, col segno }
  Valore := Valore mod DUE_ALLA_32;
  if Valore < 0 then
    Valore := Valore + DUE_ALLA_32;
  if Valore >= 2147483648 then
    Valore := Valore - DUE_ALLA_32;
  Result := Int(Valore);
end;

function RuoloValido(const Ruolo: string): Boolean;
var
  Indice: Int;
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
begin
  Result := (Length(Nome) >= 3) and (Length(Nome) <= 40) and PspOnlyChars(Nome, MINUSCOLE + CIFRE + '.-');
end;

function EuroSemplice(Centesimi: Int): string;
begin
  Result := Format('%d,%.2d', [Centesimi div 100, Centesimi mod 100]);
end;

function EuroInCentesimi(const Testo: string; var Centesimi: Int): Boolean;
var
  Intera, Decimale: string;
  Separatore: Int;
begin
  Centesimi := 0;
  Separatore := Pos(',', Testo);
  if Separatore < 0 then
    Separatore := Pos('.', Testo);
  if Separatore < 0 then
  begin
    Intera := Testo;
    Decimale := '00';
  end
  else
  begin
    Intera := Copy(Testo, 0, Separatore);
    Decimale := Copy(Testo, Separatore + 1, 10);
    if Length(Decimale) = 1 then
      Decimale := Decimale + '0';
  end;
  Result := (Intera <> '') and (Length(Intera) <= 6) and (Length(Decimale) = 2)
    and PspIsDigits(Intera) and PspIsDigits(Decimale);
  if Result then
    Centesimi := StrToInt(Intera) * 100 + StrToInt(Decimale);
end;

function NomeFoto(Id: Int; const Taglia: string): string;
begin
  Result := 'foto-' + IntToStr(Id) + '-' + Taglia + '.jpg';
end;

function NomeFotoVecchia(ProdottoId: Int; const Taglia: string): string;
begin
  Result := 'prodotto-' + IntToStr(ProdottoId) + '-' + Taglia + '.jpg';
end;

function NomeOriginaleVecchio(ProdottoId: Int; const Estensione: string): string;
begin
  Result := 'originale-prodotto-' + IntToStr(ProdottoId) + Estensione;
end;

function SlugCategoriaValido(const Slug: string): Boolean;
const
  RISERVATI: array[0..11] of string = ('admin', 'api', 'carrello', 'categoria', 'checkout', 'conferma',
    'foto', 'grazie', 'listino', 'prodotto', 'robots', 'sitemap');
var
  Indice: Int;
begin
  Result := (Length(Slug) >= 2) and (Length(Slug) <= 40) and (Slug[0] <> Ord('-'))
    and (Slug[Length(Slug) - 1] <> Ord('-')) and PspOnlyChars(Slug, MINUSCOLE + CIFRE + '-');
  for Indice := 0 to High(RISERVATI) do
    if Slug = RISERVATI[Indice] then
      Result := False;
end;

function ColoreValido(const Colore: string): Boolean;
begin
  Result := (Length(Colore) = 7) and (Colore[0] = Ord('#'))
    and PspOnlyChars(Copy(Colore, 1, 6), CIFRE + 'abcdefABCDEF');
end;

function NomeOriginale(Id: Int; const Estensione: string): string;
begin
  Result := 'originale-foto-' + IntToStr(Id) + Estensione;
end;

function EstensioneFoto(const Tipo: string): string;
var
  Indice: Int;
begin
  Result := '';
  for Indice := 0 to High(TIPI_FOTO) do
    if Tipo = TIPI_FOTO[Indice] then
      Result := ESTENSIONI_FOTO[Indice];
end;

function TagliaFoto(const Parola: string): string;
var
  Indice: Int;
begin
  for Indice := 0 to High(TAGLIE_FOTO) do
    if Parola = TAGLIE_FOTO[Indice] then
      Exit(Parola);
  Result := 'media';
end;

function DataOra(const Momento: TDateTime): string;
begin
  Result := '';
  if Momento.Date.Year > 0 then
  begin
    Result := Momento.Date.ToString();
    if (Momento.Time.Hour <> 0) or (Momento.Time.Minute <> 0) or (Momento.Time.Second <> 0) then
      Result := Result + ' ' + Copy(Momento.Time.ToString(), 0, 5);
  end;
end;

function DataOraDaSecondi(Secondi: Int64): string;
begin
  Result := '';
  if Secondi > 0 then
    Result := DataOra(MakeInstantUnix(Secondi).ToLocalDateTime(SystemOffset()));
end;

function Euro(Centesimi: Int): string;
begin
  Result := EuroSemplice(Centesimi) + ' €';
end;

function Supplemento(const Modo: string): Int;
begin
  if Modo = 'contrassegno' then
    Result := CONTRASSEGNO_CENT
  else
    Result := 0;
end;

function NomeZona(const Zona: string): string;
begin
  if Zona = 'IT' then
    Result := 'Italia'
  else if Zona = 'IT-ISOLE' then
    Result := 'Italia, isole'
  else if Zona = 'UE' then
    Result := 'Unione Europea'
  else
    Result := 'resto del mondo';
end;

end.
