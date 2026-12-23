(* I controlli sui valori nel motore, sopra la libreria validator: i validatori per nome ('email',
   'iban', 'date'...), i formati del sito (come si scrivono numeri e date) e il testo italiano di ogni
   rifiuto.

   Un validatore risponde con un motivo stabile ('format', 'checkdigit', 'tld'...). Il testo che legge
   chi ha sbagliato lo compone PspFaultText: cerca prima il testo del validatore per quel motivo
   ('iban.checkdigit'), poi quello del solo motivo ('checkdigit'). Un sito sostituisce i testi con
   PspSetFaultText, prima di avviare il server.

   Formati e testi si decidono all'avvio e poi si leggono soltanto: nessun lucchetto. *)
unit pspvalid;

interface

uses
  SysUtils, Generics.Collections, validator.core, validator.code, validator.isbn, validator.isin, validator.iban,
  validator.creditcard, validator.inet, validator.domain, validator.email, validator.url, validator.number,
  validator.date, validator.it, validator.eu, validator.phone;

const
  (* motivi del motore, accanto a quelli della libreria *)
  PspFaultRequired = 'required';
  PspFaultMaxLength = 'maxlength';
  PspFaultDigits = 'digits';
  PspFaultLetters = 'letters';
  PspFaultOneOf = 'oneof';
  (* un numero fuori da ciò che un intero può tenere: non c'è un limite da mostrare *)
  PspFaultTooSmall = 'toosmall';
  PspFaultTooLarge = 'toolarge';

(* I formati del sito. NumberStyle: 'italian' (1.234,5), 'english' (1,234.5), 'plain' (1234.5), 'easy'
   (virgola o punto per i decimali, niente migliaia). I modelli di data e ora sono quelli di
   TDateValidator (d dd M MM yyyy H HH m mm s ss). CurrencySymbols: i simboli ammessi accanto a un
   importo, divisi da spazi. Solleva un'eccezione per un valore sbagliato e allora non cambia nulla.
   Senza questa chiamata: 'easy', 'yyyy-MM-dd', 'H:mm', 'yyyy-MM-ddTH:mm' (ciò che mandano i campi
   date, time e datetime-local di un browser), '€ EUR' con due decimali. *)
procedure PspSetFormats(const NumberStyle, DatePattern, TimePattern, DateTimePattern, CurrencySymbols: string;
  CurrencyDecimals: Int);
procedure PspResetFormats;
function PspNumberStyle: TNumberStyle;
function PspNumberStyleName: string;
function PspDatePattern: string;
function PspTimePattern: string;
function PspDateTimePattern: string;
function PspCurrencySymbols: string;
function PspCurrencyDecimals: Int;
(* Lo stile dei numeri con quel nome; nil se non è uno dei quattro. *)
function PspNumberStyleNamed(const Name: string): TNumberStyle;

(* Il validatore con quel nome (senza badare a maiuscole); nil se non c'è. I nomi: PspValidatorNames.
   'integer', 'decimal', 'percent', 'currency', 'date', 'time', 'datetime' seguono i formati del sito. *)
function PspValidatorNamed(const Name: string): TValidator;
function PspValidatorNames: string;
(* Un validatore nuovo di quel tipo coi formati del sito e due limiti, scritti nella forma del valore
   ('18', '99.99', '2026-01-01'; '' se da quel lato non c'è limite). Kind: integer, decimal, percent,
   currency, date, time, datetime; un altro tipo, o un limite scritto male, solleva un'eccezione. *)
function PspLimitedValidator(const Kind, Minimum, Maximum: string): TValidator;
(* Aggiunge un validatore del sito, o ne sostituisce uno; prima di avviare il server. *)
procedure PspAddValidator(const Name: string; Validator: TValidator);

(* Il testo di un rifiuto. Nel testo: {field} l'etichetta del campo, {min} e {max} i limiti del
   validatore, {pattern} come va scritta una data ("gg/mm/aaaa"). *)
function PspFaultText(Validator: TValidator; const Fault, FieldLabel: string; Named: Boolean = True): string;
(* Il testo di un motivo del motore (PspFaultRequired...), con un limite da mostrare ('' se non c'è).
   Per tutti e due: i testi nostri cominciano con l'etichetta («Prezzo: il minimo è 1.»), se c'è e se
   Named è vero (falso quando l'etichetta è solo il nome del campo); quelli del sito la mettono dove
   scrivono {field}. *)
function PspRuleText(const Fault, FieldLabel, Limit: string; Named: Boolean = True): string;
(* Sostituisce un testo: la chiave è 'validatore.motivo' ('iban.checkdigit') o il solo motivo
   ('required'). Prima di avviare il server. *)
procedure PspSetFaultText(const Key, Text: string);
procedure PspResetFaultTexts;

(* Per le pagine: il motivo per cui Text non è un valore di quel tipo ('' se lo è), il valore in forma
   canonica ('' se non lo è), il testo del rifiuto. Un tipo che non esiste solleva un'eccezione. *)
function PspValueFault(const Kind, Text: string): string;
function PspCleanValue(const Kind, Text: string): string;
function PspValueMessage(const Kind, Text: string): string;

(* Un modello di data come lo legge una persona: 'd/M/yyyy' diventa 'g/m/aaaa'. *)
function PspPatternForPeople(const Pattern: string): string;

implementation

var
  GValidators: TDictionary<String, TValidator>;
  GNames: TList<String>;
  GDefaultTexts, GSiteTexts: TDictionary<String, String>;
  GStyle: TNumberStyle;
  GStyleName, GDatePattern, GTimePattern, GDateTimePattern, GCurrencySymbols: string;
  GCurrencyDecimals: Int;

function PspNumberStyleNamed(const Name: string): TNumberStyle;
begin
  case LowerCase(Name) of
    'italian': Result := ItalianNumbers();
    'english': Result := EnglishNumbers();
    'plain': Result := PlainNumbers();
    'easy': Result := EasyNumbers();
  else
    Result := nil;
  end;
end;

procedure PspAddValidator(const Name: string; Validator: TValidator);
var
  Key: string;
begin
  Key := LowerCase(Name);
  if Key = '' then
    raise Exception.Create('PspAddValidator: manca il nome');
  if Validator = nil then
    raise Exception.Create('PspAddValidator: manca il validatore di "' + Name + '"');
  if GValidators.ContainsKey(Key) then
    GValidators[Key] := Validator
  else
  begin
    GValidators.Add(Key, Validator);
    GNames.Add(Key);
  end;
end;

procedure PspSetFormats(const NumberStyle, DatePattern, TimePattern, DateTimePattern, CurrencySymbols: string;
  CurrencyDecimals: Int);
var
  Style: TNumberStyle;
  Day, Clock, Whole: TDateValidator;
begin
  Style := PspNumberStyleNamed(NumberStyle);
  if Style = nil then
    raise Exception.Create('formato dei numeri "' + NumberStyle + '": attesi italian, english, plain, easy');
  if (CurrencyDecimals < 0) or (CurrencyDecimals > 6) then
    raise Exception.Create('decimali di un importo: da 0 a 6');
  (* prima si creano tutti (un modello sbagliato solleva qui), poi si cambia *)
  try
    Day := TDateValidator.Create('date', DatePattern, '', '');
    Clock := TDateValidator.Create('time', TimePattern, '', '');
    Whole := TDateValidator.Create('datetime', DateTimePattern, '', '');
  except
    on Problem: Exception do
      raise Exception.Create('formato di date e ore: un modello non va bene (' + DatePattern + ', ' + TimePattern
        + ', ' + DateTimePattern + '); le lettere sono d dd M MM yyyy H HH m mm s ss');
  end;
  if not Day.HasDate or Day.HasTime or Clock.HasDate or not Clock.HasTime or not Whole.HasDate or not Whole.HasTime then
    raise Exception.Create('formato di date e ore: la data vuole giorno, mese e anno, l''ora ore e minuti, data e ora tutti e due');
  GStyle := Style;
  GStyleName := LowerCase(NumberStyle);
  GDatePattern := DatePattern;
  GTimePattern := TimePattern;
  GDateTimePattern := DateTimePattern;
  GCurrencySymbols := CurrencySymbols;
  GCurrencyDecimals := CurrencyDecimals;
  PspAddValidator('integer', NewIntegerValidator(Style));
  PspAddValidator('decimal', NewDecimalValidator(Style));
  PspAddValidator('percent', NewPercentValidator(Style));
  PspAddValidator('currency', NewCurrencyValidator(Style, CurrencySymbols, CurrencyDecimals));
  PspAddValidator('date', Day);
  PspAddValidator('time', Clock);
  PspAddValidator('datetime', Whole);
end;

procedure PspResetFormats;
begin
  PspSetFormats('easy', 'yyyy-MM-dd', 'H:mm', 'yyyy-MM-ddTH:mm', '€ EUR', 2);
end;

function PspNumberStyle: TNumberStyle;
begin
  Result := GStyle;
end;

function PspNumberStyleName: string;
begin
  Result := GStyleName;
end;

function PspDatePattern: string;
begin
  Result := GDatePattern;
end;

function PspTimePattern: string;
begin
  Result := GTimePattern;
end;

function PspDateTimePattern: string;
begin
  Result := GDateTimePattern;
end;

function PspCurrencySymbols: string;
begin
  Result := GCurrencySymbols;
end;

function PspCurrencyDecimals: Int;
begin
  Result := GCurrencyDecimals;
end;

function PspValidatorNamed(const Name: string): TValidator;
var
  Key: string;
begin
  Key := LowerCase(Name);
  if GValidators.ContainsKey(Key) then
    Result := GValidators[Key]
  else
    Result := nil;
end;

function WholeLimit(const Text: string; Otherwise: Int64): Int64;
begin
  Result := Otherwise;
  if (Text <> '') and (NewIntegerValidator(PlainNumbers()).Parse(Text, Result) <> FaultNone) then
    raise Exception.Create('il limite "' + Text + '" non è un numero intero');
end;

function PspLimitedValidator(const Kind, Minimum, Maximum: string): TValidator;
var
  Lower: string;
begin
  Lower := LowerCase(Kind);
  Result := nil;
  try
    case Lower of
      'integer':
        Result := TIntegerValidator.Create('integer', GStyle, WholeLimit(Minimum, NumberNoMin), WholeLimit(Maximum, NumberNoMax));
      'decimal':
        Result := TDecimalValidator.Create('decimal', GStyle, NumberAnyFraction, Minimum, Maximum, '');
      'percent':
        Result := TDecimalValidator.Create('percent', GStyle, NumberAnyFraction, Minimum, Maximum, '%');
      'currency':
        Result := TDecimalValidator.Create('currency', GStyle, GCurrencyDecimals, Minimum, Maximum, GCurrencySymbols);
      'date':
        Result := TDateValidator.Create('date', GDatePattern, Minimum, Maximum);
      'time':
        Result := TDateValidator.Create('time', GTimePattern, Minimum, Maximum);
      'datetime':
        Result := TDateValidator.Create('datetime', GDateTimePattern, Minimum, Maximum);
    end;
  except
    on Problem: Exception do
      raise Exception.Create('limiti di un valore "' + Kind + '" (' + Minimum + ', ' + Maximum
        + '): si scrivono come 18, 99.99, 2026-01-01, 18:00:00, 2026-01-01T18:00:00');
  end;
  if Result = nil then
    raise Exception.Create('i limiti valgono per integer, decimal, percent, currency, date, time, datetime, non per "'
      + Kind + '"');
end;

function PspValidatorNames: string;
var
  Index: Int;
begin
  Result := '';
  for Index := 0 to GNames.Count - 1 do
  begin
    if Index > 0 then
      Result := Result + ' ';
    Result := Result + GNames[Index];
  end;
end;

function PspPatternForPeople(const Pattern: string): string;
var
  Index, Character: Int;
begin
  Result := '';
  for Index := 0 to Length(Pattern) - 1 do
  begin
    Character := Pattern[Index];
    if Character = 100 then
      Result := Result + 'g'
    else if (Character = 77) or (Character = 109) then
      Result := Result + 'm'
    else if Character = 121 then
      Result := Result + 'a'
    else if Character = 72 then
      Result := Result + 'h'
    else
      Result := Result + Copy(Pattern, Index, 1);
  end;
end;

(* Mette i valori al posto dei segni, in una passata sola: ciò che entra non si rilegge (un'etichetta
   può contenere un segno). Un segno che non è dei nostri resta com'è. *)
function Filled(const Template, FieldLabel, Smallest, Largest, Pattern: string): string;
var
  Index, Close: Int;
  Mark: string;
begin
  Result := '';
  Index := 0;
  while Index < Length(Template) do
  begin
    Close := -1;
    if Template[Index] = 123 then
    begin
      Close := Index + 1;
      while (Close < Length(Template)) and (Template[Close] <> 125) and (Close - Index <= 8) do
        Close := Close + 1;
      if (Close >= Length(Template)) or (Template[Close] <> 125) then
        Close := -1;
    end;
    Mark := '';
    if Close > 0 then
      Mark := Copy(Template, Index + 1, Close - Index - 1);
    if Mark = 'field' then
      Result := Result + FieldLabel
    else if Mark = 'min' then
      Result := Result + Smallest
    else if Mark = 'max' then
      Result := Result + Largest
    else if Mark = 'pattern' then
      Result := Result + Pattern
    else
    begin
      Result := Result + Copy(Template, Index, 1);
      Close := Index;
    end;
    Index := Close + 1;
  end;
end;

(* Il testo di una chiave: quello del sito, se c'è, poi il nostro; '' se nessuno. *)
function TextOf(const Key: string): string;
begin
  if GSiteTexts.ContainsKey(Key) then
    Result := GSiteTexts[Key]
  else if GDefaultTexts.ContainsKey(Key) then
    Result := GDefaultTexts[Key]
  else
    Result := '';
end;

function TemplateOf(const Name, Fault: string): string;
begin
  (* un testo del sito, anche per il solo motivo, vale più di uno nostro *)
  if GSiteTexts.ContainsKey(Name + '.' + Fault) then
    Exit(GSiteTexts[Name + '.' + Fault]);
  if GSiteTexts.ContainsKey(Fault) then
    Exit(GSiteTexts[Fault]);
  Result := TextOf(Name + '.' + Fault);
  if Result = '' then
    Result := TextOf(Fault);
  if Result = '' then
    Result := TextOf('unknown');
end;

(* Il testo composto. Ai nostri l'etichetta va davanti, e la prima lettera diventa minuscola; a quelli
   del sito no: chi li scrive mette {field} dove vuole. *)
function Composed(const Name, Fault, FieldLabel, Smallest, Largest, Pattern: string; Named: Boolean): string;
var
  FromTheSite: Boolean;
begin
  FromTheSite := GSiteTexts.ContainsKey(Name + '.' + Fault) or GSiteTexts.ContainsKey(Fault);
  Result := Filled(TemplateOf(Name, Fault), FieldLabel, Smallest, Largest, Pattern);
  if Named and not FromTheSite and (FieldLabel <> '') and (Result <> '') then
    Result := FieldLabel + ': ' + LowerCase(Copy(Result, 0, 1)) + Copy(Result, 1, Length(Result) - 1);
end;

function PspRuleText(const Fault, FieldLabel, Limit: string; Named: Boolean): string;
begin
  Result := Composed('', Fault, FieldLabel, Limit, Limit, '', Named);
end;

function PspFaultText(Validator: TValidator; const Fault, FieldLabel: string; Named: Boolean): string;
var
  Name, Used, Smallest, Largest, Pattern: string;
  Whole: TIntegerValidator;
  Fraction: TDecimalValidator;
  Day: TDateValidator;
begin
  Name := '';
  Smallest := '';
  Largest := '';
  Pattern := '';
  if Validator <> nil then
  begin
    Name := Validator.Name;
    if Validator is TIntegerValidator then
    begin
      Whole := TIntegerValidator(Validator);
      if Whole.Min <> NumberNoMin then
        Smallest := IntToStr(Whole.Min);
      if Whole.Max <> NumberNoMax then
        Largest := IntToStr(Whole.Max);
    end
    else if Validator is TDecimalValidator then
    begin
      Fraction := TDecimalValidator(Validator);
      Smallest := Fraction.Min;
      Largest := Fraction.Max;
    end
    else if Validator is TDateValidator then
    begin
      Day := TDateValidator(Validator);
      Smallest := Day.Min;
      Largest := Day.Max;
      Pattern := PspPatternForPeople(Day.Pattern);
    end;
  end;
  Used := Fault;
  if Fault = FaultEmpty then
    Used := PspFaultRequired
  else if (Fault = FaultMin) and (Smallest = '') then
    Used := PspFaultTooSmall
  else if (Fault = FaultMax) and (Largest = '') then
    Used := PspFaultTooLarge;
  Result := Composed(Name, Used, FieldLabel, Smallest, Largest, Pattern, Named);
end;

procedure PspSetFaultText(const Key, Text: string);
begin
  if Key = '' then
    raise Exception.Create('PspSetFaultText: manca la chiave');
  if GSiteTexts.ContainsKey(Key) then
    GSiteTexts[Key] := Text
  else
    GSiteTexts.Add(Key, Text);
end;

procedure PspResetFaultTexts;
begin
  GSiteTexts := TDictionary<String, String>.Create();
end;

function Wanted(const Kind: string): TValidator;
begin
  Result := PspValidatorNamed(Kind);
  if Result = nil then
    raise Exception.Create('non c''è un controllo di nome "' + Kind + '" (ci sono: ' + PspValidatorNames() + ')');
end;

function PspValueFault(const Kind, Text: string): string;
begin
  Result := Wanted(Kind).Check(Text);
end;

function PspCleanValue(const Kind, Text: string): string;
var
  Fault: string;
begin
  Fault := Wanted(Kind).Validate(Text, Result);
  if Fault <> FaultNone then
    Result := '';
end;

function PspValueMessage(const Kind, Text: string): string;
var
  Validator: TValidator;
  Fault: string;
begin
  Validator := Wanted(Kind);
  Fault := Validator.Check(Text);
  if Fault = FaultNone then
    Result := ''
  else
    Result := PspFaultText(Validator, Fault, '');
end;

procedure Say(const Key, Text: string);
begin
  GDefaultTexts.Add(Key, Text);
end;

procedure DefaultTexts;
begin
  Say('unknown', 'Il valore non è accettato.');
  (* i motivi del motore *)
  Say('required', 'Il campo è obbligatorio.');
  Say('maxlength', 'Troppo lungo: al massimo {max} caratteri.');
  Say('digits', 'Servono {max} cifre.');
  Say('letters', 'Servono {max} lettere.');
  Say('oneof', 'Scegli uno dei valori proposti.');
  Say('toosmall', 'Il numero è troppo piccolo.');
  Say('toolarge', 'Il numero è troppo grande.');
  (* i motivi della libreria, per qualunque validatore *)
  Say('format', 'Il valore non è scritto nel modo giusto.');
  Say('length', 'La lunghezza non è quella giusta.');
  Say('checkdigit', 'Il codice non è giusto: controlla di averlo copiato bene.');
  Say('country', 'Il paese non è riconosciuto.');
  Say('brand', 'Questo circuito non è accettato.');
  Say('local', 'La parte prima della @ non è scritta bene.');
  Say('host', 'Il nome del sito non è scritto bene.');
  Say('tld', 'Il dominio non esiste: controlla la parte dopo l''ultimo punto.');
  Say('scheme', 'L''indirizzo deve cominciare con http:// o https://.');
  Say('port', 'La porta dell''indirizzo non è giusta.');
  Say('unsupported', 'Questo valore non è accettato.');
  Say('min', 'Il minimo è {min}.');
  Say('max', 'Il massimo è {max}.');
  Say('fraction', 'Troppi decimali.');
  Say('invalid', 'Il valore non esiste.');
  (* validatore per validatore *)
  Say('email.format', 'L''indirizzo di posta non è scritto bene.');
  Say('email.length', 'L''indirizzo di posta è troppo lungo.');
  Say('email.host', 'L''indirizzo di posta non è scritto bene dopo la @.');
  Say('url.format', 'L''indirizzo non è scritto bene.');
  Say('url.length', 'L''indirizzo è troppo lungo.');
  Say('domain.format', 'Il nome del dominio non è scritto bene.');
  Say('ip.format', 'L''indirizzo IP non è scritto bene.');
  Say('ipv4.format', 'L''indirizzo IP non è scritto bene.');
  Say('ipv6.format', 'L''indirizzo IP non è scritto bene.');
  Say('iban.format', 'L''IBAN non è scritto bene.');
  Say('iban.country', 'L''IBAN comincia con le due lettere di un paese che non lo usa.');
  Say('iban.length', 'L''IBAN non ha la lunghezza giusta per il suo paese.');
  Say('iban.checkdigit', 'L''IBAN non è giusto: controlla di averlo copiato bene.');
  Say('creditcard.format', 'Il numero della carta non è scritto bene.');
  Say('creditcard.length', 'Il numero della carta non ha la lunghezza giusta.');
  Say('creditcard.checkdigit', 'Il numero della carta non è giusto: controlla di averlo copiato bene.');
  Say('creditcard.brand', 'Questo circuito di carte non è accettato.');
  Say('isbn.format', 'L''ISBN non è scritto bene.');
  Say('isbn.length', 'Un ISBN ha 10 o 13 cifre.');
  Say('isbn.checkdigit', 'L''ISBN non è giusto: controlla di averlo copiato bene.');
  Say('ean13.length', 'Il codice a barre ha 13 cifre.');
  Say('ean8.length', 'Il codice a barre ha 8 cifre.');
  Say('integer.format', 'Scrivi un numero intero.');
  Say('integer.fraction', 'Scrivi un numero intero, senza decimali.');
  Say('decimal.format', 'Scrivi un numero.');
  Say('percent.format', 'Scrivi una percentuale.');
  Say('currency.format', 'Scrivi un importo.');
  Say('currency.fraction', 'Troppi decimali per un importo.');
  Say('date.format', 'Scrivi la data così: {pattern}.');
  Say('date.invalid', 'Questa data non esiste.');
  Say('date.min', 'La data non può essere prima del {min}.');
  Say('date.max', 'La data non può essere dopo il {max}.');
  Say('time.format', 'Scrivi l''ora così: {pattern}.');
  Say('time.invalid', 'Questa ora non esiste.');
  Say('time.min', 'L''ora non può essere prima delle {min}.');
  Say('time.max', 'L''ora non può essere dopo le {max}.');
  Say('datetime.format', 'Scrivi data e ora così: {pattern}.');
  Say('datetime.invalid', 'Questa data non esiste.');
  Say('ittaxcode.format', 'Il codice fiscale non è scritto bene.');
  Say('ittaxcode.length', 'Il codice fiscale ha 16 caratteri (11 cifre per una società).');
  Say('ittaxcode.invalid', 'Il codice fiscale non è giusto: la data di nascita che contiene non esiste.');
  Say('ittaxcode.checkdigit', 'Il codice fiscale non è giusto: controlla di averlo copiato bene.');
  Say('itvat.format', 'La partita IVA è fatta di sole cifre.');
  Say('itvat.length', 'La partita IVA ha 11 cifre.');
  Say('itvat.invalid', 'La partita IVA non è giusta: controlla di averla copiata bene.');
  Say('itvat.checkdigit', 'La partita IVA non è giusta: controlla di averla copiata bene.');
  Say('itpostcode.format', 'Il CAP è fatto di sole cifre.');
  Say('itpostcode.length', 'Il CAP ha 5 cifre.');
  Say('itpostcode.invalid', 'Questo CAP non esiste.');
  Say('euvat.format', 'La partita IVA non è scritta come vuole il suo paese.');
  Say('euvat.country', 'La partita IVA comincia con le due lettere del paese (IT, DE, FR…).');
  Say('euvat.invalid', 'La partita IVA non è giusta: controlla di averla copiata bene.');
  Say('euvat.checkdigit', 'La partita IVA non è giusta: controlla di averla copiata bene.');
  Say('phone.format', 'Il numero di telefono non è scritto bene.');
  Say('phone.country', 'Scrivi il numero col prefisso internazionale (+39…).');
  Say('phone.length', 'Il numero di telefono non ha la lunghezza giusta.');
end;

initialization
  GValidators := TDictionary<String, TValidator>.Create();
  GNames := TList<String>.Create();
  GDefaultTexts := TDictionary<String, String>.Create();
  GSiteTexts := TDictionary<String, String>.Create();
  DefaultTexts();
  PspAddValidator('email', EmailValidator());
  PspAddValidator('url', UrlValidator());
  PspAddValidator('domain', DomainValidator());
  PspAddValidator('ip', InetAddressValidator());
  PspAddValidator('ipv4', Inet4Validator());
  PspAddValidator('ipv6', Inet6Validator());
  PspAddValidator('iban', IbanValidator());
  (* qualsiasi circuito: lunghezza e cifra di controllo. L'elenco dei circuiti della libreria è
     corto (niente Maestro, UnionPay, Mir) e i suoi intervalli non sono verificati con una fonte:
     qui servirebbe solo a rifiutare carte buone. Chi vuole certi circuiti crea il suo validatore *)
  PspAddValidator('creditcard', TCreditCardValidator.Create(CardAnyBrand));
  PspAddValidator('isbn', IsbnValidator());
  PspAddValidator('issn', IssnValidator());
  PspAddValidator('isin', IsinValidator());
  PspAddValidator('ean13', Ean13Validator());
  PspAddValidator('ean8', Ean8Validator());
  PspAddValidator('upca', UpcAValidator());
  PspAddValidator('ittaxcode', ItalianTaxCodeValidator());
  PspAddValidator('itvat', ItalianVatValidator());
  PspAddValidator('itpostcode', ItalianPostcodeValidator());
  PspAddValidator('euvat', EuVatValidator());
  PspAddValidator('phone', PhoneValidator());
  PspAddValidator('itphone', ItalianPhoneValidator());
  PspResetFormats();

end.
