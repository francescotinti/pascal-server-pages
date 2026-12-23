{ I controlli sui valori nel motore: validatori per nome, formati del sito, testi dei rifiuti, e le
  regole di TPspForm sopra di loro. }
unit valid.tests;

interface

uses
  blaise.testing, SysUtils, Generics.Collections, DateUtils, validator.core, validator.number, validator.date,
  validator.regex, pspscript, pspbean, pspform, pspvalid, psprules, pspcontext, testbeans, testbeansgen;

type
  TValidTests = class(TTestCase)
  protected
    procedure TearDown; override;
  published
    procedure TheNamesOfTheValidators;
    procedure ValuesFromThePages;
    procedure TheFormatsOfTheSite;
    procedure WrongFormatsChangeNothing;
    procedure TheTextOfARefusal;
    procedure TheSiteReplacesTheTexts;
    procedure AValidatorOfTheSite;
    procedure TheFormChecks;
    procedure TheFormKeepsWhatWasWritten;
    procedure TheOldRulesWithoutAMessage;
    procedure TheListOfTheErrors;
    procedure ConvertedValuesReachTheObject;
    procedure ASetOfRules;
    procedure TheRulesOfAClass;
    procedure TheSiteFileReplacesFieldByField;
    procedure RulesWithANameOfTheirOwn;
    procedure TheFormatsInTheSiteFile;
    procedure TheSiteFileIsCheckedForRules;
    procedure TheBlockOfAField;
    procedure TheKindOfInput;
    procedure ChoicesAndTicks;
    procedure TheBoxOfTheErrors;
  end;

implementation

procedure TValidTests.TearDown;
begin
  PspResetFormats();
  PspResetFaultTexts();
  PspResetRules();
end;

procedure TValidTests.TheNamesOfTheValidators;
var
  Names: TList<String>;
  Index: Int;
begin
  AssertEquals('email url domain ip ipv4 ipv6 iban creditcard isbn issn isin ean13 ean8 upca ittaxcode itvat '
    + 'itpostcode euvat phone itphone integer decimal percent currency date time datetime', PspValidatorNames());
  Names := ValidatorSplit(PspValidatorNames(), 32);
  for Index := 0 to Names.Count - 1 do
    AssertTrue(Names[Index], PspValidatorNamed(Names[Index]) <> nil);
  AssertTrue(PspValidatorNamed('IBAN') = PspValidatorNamed('iban'));
  AssertTrue(PspValidatorNamed('codice') = nil);
  AssertTrue(PspValidatorNamed('') = nil);
end;

procedure TValidTests.ValuesFromThePages;
var
  Problem: string;
begin
  AssertEquals('', PspValueFault('iban', 'IT60 X054 2811 1010 0000 0123 456'));
  AssertEquals('IT60X0542811101000000123456', PspCleanValue('iban', 'it60 x054 2811 1010 0000 0123 456'));
  AssertEquals('checkdigit', PspValueFault('iban', 'IT61X0542811101000000123456'));
  AssertEquals('', PspCleanValue('iban', 'IT61X0542811101000000123456'));
  AssertEquals('L''IBAN non è giusto: controlla di averlo copiato bene.', PspValueMessage('iban', 'IT61X0542811101000000123456'));
  AssertEquals('', PspValueMessage('iban', 'IT60X0542811101000000123456'));
  AssertEquals('tld', PspValueFault('email', 'ada@gmail.cmo'));
  AssertEquals('+390612345678', PspCleanValue('itphone', '06 1234 5678'));
  AssertEquals('RSSMRA85T10A562S', PspCleanValue('ittaxcode', 'rssmra85t10a562s'));
  { una carta di un circuito che la libreria non elenca (Maestro) passa: si guarda solo la cifra di controllo }
  AssertEquals('6759649826438453', PspCleanValue('creditcard', '6759 6498 2643 8453'));
  AssertEquals('checkdigit', PspValueFault('creditcard', '6759649826438454'));
  AssertEquals('empty', PspValueFault('url', ''));
  AssertEquals('Il campo è obbligatorio.', PspValueMessage('url', ''));
  Problem := '';
  try
    PspValueFault('codice', 'x');
  except
    on Refusal: Exception do
      Problem := Refusal.Message;
  end;
  AssertTrue(Problem, Pos('non c''è un controllo di nome "codice" (ci sono: email url ', Problem) = 0);
end;

procedure TValidTests.TheFormatsOfTheSite;
begin
  { senza dire nulla: ciò che mandano i campi di un browser, e virgola o punto per i decimali }
  AssertEquals('easy', PspNumberStyleName());
  AssertEquals('yyyy-MM-dd', PspDatePattern());
  AssertEquals('12.5', PspCleanValue('decimal', '12,5'));
  AssertEquals('12.5', PspCleanValue('decimal', '12.5'));
  AssertEquals('2026-12-25', PspCleanValue('date', '2026-12-25'));
  AssertEquals('format', PspValueFault('date', '25/12/2026'));
  AssertEquals('18:05:00', PspCleanValue('time', '18:05'));
  AssertEquals('2026-12-25T18:05:00', PspCleanValue('datetime', '2026-12-25T18:05'));
  AssertEquals('9.90', PspCleanValue('currency', '€ 9,90'));
  AssertEquals('fraction', PspValueFault('currency', '9,901'));
  AssertEquals('12.5', PspCleanValue('percent', '12,5 %'));
  { un sito italiano }
  PspSetFormats('italian', 'd/M/yyyy', 'H.mm', 'd/M/yyyy H.mm', 'CHF', 3);
  AssertEquals('italian', PspNumberStyleName());
  AssertTrue(PspNumberStyle() = ItalianNumbers());
  AssertEquals('d/M/yyyy', PspDatePattern());
  AssertEquals('H.mm', PspTimePattern());
  AssertEquals('d/M/yyyy H.mm', PspDateTimePattern());
  AssertEquals('1234.5', PspCleanValue('decimal', '1.234,5'));
  AssertEquals('1234567', PspCleanValue('integer', '1.234.567'));
  AssertEquals('2026-12-25', PspCleanValue('date', '25/12/2026'));
  AssertEquals('format', PspValueFault('date', '2026-12-25'));
  AssertEquals('18:05:00', PspCleanValue('time', '18.05'));
  AssertEquals('2026-03-05T08:05:00', PspCleanValue('datetime', '5/3/2026 8.05'));
  AssertEquals('9.901', PspCleanValue('currency', 'CHF 9,901'));
  AssertEquals('format', PspValueFault('currency', '€ 9,90'));
  PspResetFormats();
  AssertEquals('2026-12-25', PspCleanValue('date', '2026-12-25'));
end;

function FormatsRefused(const Style, Day, Clock, Whole: string; Decimals: Int): string;
begin
  Result := '';
  try
    PspSetFormats(Style, Day, Clock, Whole, '€', Decimals);
  except
    on Refusal: Exception do
      Result := Refusal.Message;
  end;
end;

procedure TValidTests.WrongFormatsChangeNothing;
begin
  AssertEquals('formato dei numeri "tedesco": attesi italian, english, plain, easy',
    FormatsRefused('tedesco', 'd/M/yyyy', 'H:mm', 'd/M/yyyy H:mm', 2));
  AssertTrue(Pos('un modello non va bene', FormatsRefused('italian', 'dd/MM/yy', 'H:mm', 'd/M/yyyy H:mm', 2)) >= 0);
  AssertTrue(Pos('la data vuole giorno, mese e anno', FormatsRefused('italian', 'H:mm', 'H:mm', 'd/M/yyyy H:mm', 2)) >= 0);
  AssertTrue(Pos('la data vuole giorno, mese e anno', FormatsRefused('italian', 'd/M/yyyy', 'H:mm', 'd/M/yyyy', 2)) >= 0);
  AssertEquals('decimali di un importo: da 0 a 6', FormatsRefused('italian', 'd/M/yyyy', 'H:mm', 'd/M/yyyy H:mm', 7));
  { nessuno dei tentativi ha lasciato qualcosa }
  AssertEquals('easy', PspNumberStyleName());
  AssertEquals('yyyy-MM-dd', PspDatePattern());
  AssertEquals('2026-12-25', PspCleanValue('date', '2026-12-25'));
end;

procedure TValidTests.TheTextOfARefusal;
var
  Age: TIntegerValidator;
  Share: TDecimalValidator;
  Year: TDateValidator;
begin
  { i testi nostri cominciano con l'etichetta, quando c'è }
  AssertEquals('Posta: l''indirizzo di posta non è scritto bene.', PspFaultText(PspValidatorNamed('email'), 'format', 'Posta'));
  AssertEquals('Posta: il dominio non esiste: controlla la parte dopo l''ultimo punto.',
    PspFaultText(PspValidatorNamed('email'), 'tld', 'Posta'));
  AssertEquals('un''etichetta che è solo il nome del campo non si scrive', 'Il dominio non esiste: controlla la parte dopo l''ultimo punto.',
    PspFaultText(PspValidatorNamed('email'), 'tld', 'posta', False));
  { un motivo senza un testo suo per quel validatore: quello del motivo; un motivo mai visto: uno per tutti }
  AssertEquals('La lunghezza non è quella giusta.', PspFaultText(PspValidatorNamed('issn'), 'length', ''));
  AssertEquals('Il valore non è accettato.', PspFaultText(PspValidatorNamed('issn'), 'mai-visto', ''));
  AssertEquals('Il valore non è scritto nel modo giusto.', PspFaultText(nil, 'format', ''));
  { vuoto è «obbligatorio» }
  AssertEquals('Il campo è obbligatorio.', PspFaultText(PspValidatorNamed('iban'), 'empty', ''));
  { i limiti, quando ci sono }
  Age := TIntegerValidator.Create('integer', PlainNumbers(), 18, 130);
  AssertEquals('Il minimo è 18.', PspFaultText(Age, Age.Check('17'), ''));
  AssertEquals('Il massimo è 130.', PspFaultText(Age, Age.Check('131'), ''));
  AssertEquals('Scrivi un numero intero, senza decimali.', PspFaultText(Age, Age.Check('18.5'), ''));
  AssertEquals('Scrivi un numero intero.', PspFaultText(Age, Age.Check('diciotto'), ''));
  AssertEquals('Il numero è troppo grande.',
    PspFaultText(PspValidatorNamed('integer'), PspValueFault('integer', '99999999999999999999'), ''));
  AssertEquals('Il numero è troppo piccolo.',
    PspFaultText(PspValidatorNamed('integer'), PspValueFault('integer', '-99999999999999999999'), ''));
  Share := TDecimalValidator.Create('percent', ItalianNumbers(), 2, '0', '100', '%');
  AssertEquals('Il massimo è 100.', PspFaultText(Share, Share.Check('100,5 %'), ''));
  AssertEquals('Il minimo è 0.', PspFaultText(Share, Share.Check('-1'), ''));
  AssertEquals('Troppi decimali.', PspFaultText(Share, Share.Check('1,234'), ''));
  AssertEquals('Scrivi una percentuale.', PspFaultText(Share, Share.Check('tanto'), ''));
  { le date dicono come vanno scritte }
  Year := TDateValidator.Create('date', 'd/M/yyyy', '2026-01-01', '2026-12-31');
  AssertEquals('Scrivi la data così: g/m/aaaa.', PspFaultText(Year, Year.Check('2026-12-25'), ''));
  AssertEquals('Questa data non esiste.', PspFaultText(Year, Year.Check('31/2/2026'), ''));
  AssertEquals('La data non può essere prima del 2026-01-01.', PspFaultText(Year, Year.Check('31/12/2025'), ''));
  AssertEquals('La data non può essere dopo il 2026-12-31.', PspFaultText(Year, Year.Check('1/1/2027'), ''));
  AssertEquals('Scrivi l''ora così: h:mm.', PspValueMessage('time', 'sera'));
  AssertEquals('Scrivi data e ora così: aaaa-mm-ggTh:mm.', PspValueMessage('datetime', 'ieri'));
  AssertEquals('gg/mm/aaaa hh:mm:ss', PspPatternForPeople('dd/MM/yyyy HH:mm:ss'));
  { i motivi del motore }
  AssertEquals('Nome: troppo lungo: al massimo 40 caratteri.', PspRuleText('maxlength', 'Nome', '40'));
  AssertEquals('CAP: servono 5 cifre.', PspRuleText('digits', 'CAP', '5'));
  AssertEquals('Servono 5 cifre.', PspRuleText('digits', '', '5'));
  AssertEquals('Servono 5 cifre.', PspRuleText('digits', 'cap', '5', False));
end;

procedure TValidTests.TheSiteReplacesTheTexts;
begin
  PspSetFaultText('required', 'Manca {field}.');
  PspSetFaultText('iban.checkdigit', '{field}: una cifra è sbagliata.');
  PspSetFaultText('min', 'Almeno {min}, per {field}.');
  AssertEquals('Manca il nome.', PspRuleText('required', 'il nome', ''));
  AssertEquals('Manca l''IBAN.', PspFaultText(PspValidatorNamed('iban'), 'empty', 'l''IBAN'));
  AssertEquals('Conto: una cifra è sbagliata.', PspFaultText(PspValidatorNamed('iban'), 'checkdigit', 'Conto'));
  AssertEquals('gli altri restano', 'Conto: l''IBAN non è scritto bene.', PspFaultText(PspValidatorNamed('iban'), 'format', 'Conto'));
  { un testo del sito per il solo motivo vale più del nostro per quel validatore }
  PspSetFaultText('format', 'Riscrivi {field}.');
  AssertEquals('Riscrivi Conto.', PspFaultText(PspValidatorNamed('iban'), 'format', 'Conto'));
  { un'etichetta che contiene un segno non viene riletta }
  AssertEquals('Almeno 18, per {min} e {field}.',
    PspFaultText(TIntegerValidator.Create('integer', PlainNumbers(), 18, 99), 'min', '{min} e {field}'));
  PspSetFaultText('oneof', 'Scegli {uno} fra {questi valori}, {field}');
  AssertEquals('un segno non nostro resta', 'Scegli {uno} fra {questi valori}, Taglia', PspRuleText('oneof', 'Taglia', ''));
  PspSetFaultText('required', 'Serve.');
  AssertEquals('Serve.', PspRuleText('required', 'il nome', ''));
  PspResetFaultTexts();
  AssertEquals('Nome: il campo è obbligatorio.', PspRuleText('required', 'Nome', ''));
end;

procedure TValidTests.AValidatorOfTheSite;
begin
  PspAddValidator('Plate', TRegexValidator.Create('plate', '[A-Z]{2}\d{3}[A-Z]{2}', True, RegexStepLimit));
  PspSetFaultText('plate.format', 'Una targa è fatta così: AB123CD.');
  AssertTrue(Pos(' plate', PspValidatorNames()) >= 0);
  AssertEquals('AB123CD', PspCleanValue('plate', ' AB123CD '));
  AssertEquals('Una targa è fatta così: AB123CD.', PspValueMessage('PLATE', 'ab123cd'));
end;

function NewForm: TPspForm;
begin
  Result := TPspForm.Create();
end;

procedure TValidTests.TheFormChecks;
var
  Form: TPspForm;
begin
  Form := NewForm();
  Form.SetValue('posta', 'ada@gmail.cmo');
  Form.SetValue('conto', 'it60 x054 2811 1010 0000 0123 456');
  Form.SetValue('telefono', '');
  Form.SetValue('nascita', '31/2/1990');
  Form.SetValue('anni', '17');
  Form.CheckAs('posta', 'email');
  Form.CheckAs('conto', 'iban');
  { un campo vuoto passa: l'obbligo è un'altra regola }
  Form.CheckAs('telefono', 'itphone');
  Form.Check('nascita', ItalianDateValidator());
  Form.Check('anni', TIntegerValidator.Create('integer', PlainNumbers(), 18, 130), 'Devi essere maggiorenne.');
  AssertFalse(Form.Valid());
  AssertEquals(3, Form.ErrorCount);
  AssertEquals('Il dominio non esiste: controlla la parte dopo l''ultimo punto.', Form.Error('posta'));
  AssertEquals('email.tld', Form.ErrorCode('posta'));
  AssertEquals('', Form.Error('conto'));
  AssertEquals('', Form.ErrorCode('conto'));
  AssertEquals('', Form.Error('telefono'));
  AssertEquals('Questa data non esiste.', Form.Error('nascita'));
  AssertEquals('date.invalid', Form.ErrorCode('nascita'));
  AssertEquals('il testo di chi chiama', 'Devi essere maggiorenne.', Form.Error('anni'));
  AssertEquals('integer.min', Form.ErrorCode('anni'));
  { il primo errore di un campo resta }
  Form.CheckAs('posta', 'url');
  AssertEquals('email.tld', Form.ErrorCode('posta'));
  Form.Reject('conto', 'Conto già usato.');
  AssertEquals('Conto già usato.', Form.Error('conto'));
  AssertEquals('', Form.ErrorCode('conto'));
end;

procedure TValidTests.TheFormKeepsWhatWasWritten;
var
  Form: TPspForm;
  Problem: string;
begin
  Form := NewForm();
  Form.SetValue('conto', 'it60 x054 2811 1010 0000 0123 456');
  Form.SetValue('prezzo', '€ 1.234,50');
  Form.SetValue('note', 'niente');
  Form.CheckAs('conto', 'iban');
  Form.Check('prezzo', NewCurrencyValidator(ItalianNumbers(), '€', 2));
  AssertTrue(Form.Valid());
  AssertEquals('da rimostrare', 'it60 x054 2811 1010 0000 0123 456', Form.Value('conto'));
  AssertEquals('da salvare', 'IT60X0542811101000000123456', Form.Clean('CONTO'));
  AssertEquals('€ 1.234,50', Form.Value('prezzo'));
  AssertEquals('1234.50', Form.Clean('prezzo'));
  AssertEquals('un campo senza controlli', 'niente', Form.Clean('note'));
  AssertEquals('', Form.Clean('mai-visto'));
  { un valore nuovo non tiene la forma di quello di prima }
  Form.SetValue('prezzo', 'gratis');
  AssertEquals('gratis', Form.Clean('prezzo'));
  Problem := '';
  try
    Form.CheckAs('note', 'codice');
  except
    on Refusal: Exception do
      Problem := Refusal.Message;
  end;
  AssertTrue(Problem, Pos('TPspForm.CheckAs: non c''è un controllo di nome "codice"', Problem) = 0);
end;

procedure TValidTests.TheOldRulesWithoutAMessage;
var
  Form: TPspForm;
begin
  Form := NewForm();
  Form.SetValue('nome', '');
  Form.SetValue('titolo', 'un titolo troppo lungo');
  Form.SetValue('cap', '2012');
  Form.SetValue('provincia', 'M1');
  Form.SetValue('taglia', 'XXL');
  Form.SetValue('posta', 'ada@example.cmo');
  Form.SetValue('altra', 'ada@example.com');
  Form.SetValue('paese', '');
  Form.Required('nome');
  Form.MaxLength('titolo', 10);
  Form.Digits('cap', 5);
  Form.Letters('provincia', 2);
  Form.OneOf('taglia', ['S', 'M', 'L']);
  Form.Email('posta');
  Form.Email('altra');
  Form.Required('paese', 'Scegli un paese.');
  AssertEquals('Il campo è obbligatorio.', Form.Error('nome'));
  AssertEquals('required', Form.ErrorCode('nome'));
  AssertEquals('Troppo lungo: al massimo 10 caratteri.', Form.Error('titolo'));
  AssertEquals('maxlength', Form.ErrorCode('titolo'));
  AssertEquals('Servono 5 cifre.', Form.Error('cap'));
  AssertEquals('Servono 2 lettere.', Form.Error('provincia'));
  AssertEquals('Scegli uno dei valori proposti.', Form.Error('taglia'));
  AssertEquals('oneof', Form.ErrorCode('taglia'));
  AssertEquals('email.tld', Form.ErrorCode('posta'));
  AssertEquals('', Form.Error('altra'));
  AssertEquals('ada@example.com', Form.Clean('altra'));
  AssertEquals('Scegli un paese.', Form.Error('paese'));
  AssertEquals('required', Form.ErrorCode('paese'));
  AssertEquals(7, Form.ErrorCount);
end;

procedure TValidTests.TheListOfTheErrors;
var
  Form: TPspForm;
begin
  PspSetFaultText('required', 'Manca: {field}.');
  Form := NewForm();
  Form.SetLabel('posta', 'Indirizzo di posta');
  Form.SetLabel('nome', 'Nome');
  Form.SetValue('posta', 'ada');
  Form.SetValue('nome', '');
  Form.SetValue('cap', '1');
  Form.Required('nome');
  Form.CheckAs('posta', 'email');
  Form.Digits('cap', 5);
  AssertEquals('Nome', Form.Caption('NOME'));
  AssertEquals('senza etichetta, il nome del campo', 'cap', Form.Caption('cap'));
  AssertEquals(3, Form.ErrorCount);
  AssertEquals('nome', Form.ErrorField(1));
  AssertEquals('Nome: Manca: Nome.', Form.ErrorLine(1));
  AssertEquals('posta', Form.ErrorField(2));
  AssertEquals('Indirizzo di posta: l''indirizzo di posta non è scritto bene.', Form.ErrorLine(2));
  AssertEquals('cap: Servono 5 cifre.', Form.ErrorLine(3));
  AssertEquals('', Form.ErrorField(0));
  AssertEquals('', Form.ErrorLine(4));
end;

procedure TValidTests.ConvertedValuesReachTheObject;
var
  Form: TPspForm;
  Deadline: TScadenza;
begin
  { scritte all'italiana, arrivano nell'oggetto come date di Blaise }
  PspSetFormats('italian', 'd/M/yyyy', 'H:mm', 'd/M/yyyy H:mm', '€', 2);
  Form := NewForm();
  Form.SetValue('giorno', '5/3/2026');
  Form.SetValue('alle', '8:05');
  Form.SetValue('quando', '25/12/2026 18:30');
  Form.CheckAs('giorno', 'date');
  Form.CheckAs('alle', 'time');
  Form.CheckAs('quando', 'datetime');
  AssertTrue(Form.Valid());
  Deadline := TScadenza.Create();
  Form.CopyTo(Deadline, 'numero no', 'data no');
  AssertTrue(Form.Error('giorno') + Form.Error('alle') + Form.Error('quando'), Form.Valid());
  AssertEquals('2026-03-05', Deadline.Giorno.ToString());
  AssertEquals('08:05:00', Deadline.Alle.ToString());
  AssertEquals('2026-12-25T18:30:00', Deadline.Quando.ToString());
  { senza il controllo, CopyTo legge come prima e la data all'italiana non passa }
  Form := NewForm();
  Form.SetValue('giorno', '5/3/2026');
  Form.CopyTo(Deadline, 'numero no', 'data no');
  AssertEquals('data no', Form.Error('giorno'));
end;

procedure TValidTests.ASetOfRules;
var
  Rules, Other: TPspRuleSet;
  Problem: string;
begin
  Rules := TPspRuleSet.Create();
  Rules.SetLabel('posta', 'Indirizzo di posta');
  Rules.Required('posta');
  Rules.MaxLength('posta', 120);
  Rules.CheckAs('posta', 'email');
  Rules.Digits('cap', 5);
  Rules.MaxLength('cap', 10);
  Rules.Accept('note');
  AssertEquals(3, Rules.Fields().Count);
  AssertEquals(5, Rules.Rules().Count);
  AssertTrue(Rules.HasField('POSTA'));
  AssertTrue(Rules.HasField('note'));
  AssertFalse(Rules.HasField('altro'));
  { ciò che serve a chi disegna il campo }
  AssertEquals('Indirizzo di posta', Rules.LabelOf('posta'));
  AssertEquals('', Rules.LabelOf('cap'));
  AssertTrue(Rules.IsRequired('posta'));
  AssertFalse(Rules.IsRequired('cap'));
  AssertEquals(120, Rules.MaxLengthOf('posta'));
  AssertEquals('il più stretto', 5, Rules.MaxLengthOf('cap'));
  AssertEquals(0, Rules.MaxLengthOf('note'));
  AssertEquals('email', Rules.KindOf('posta'));
  AssertEquals('', Rules.KindOf('cap'));
  { un altro elenco prende il posto dei campi che nomina }
  Other := TPspRuleSet.Create();
  Other.MaxLength('posta', 60);
  Other.Accept('telefono');
  Rules.ReplaceWith(Other);
  AssertEquals(4, Rules.Fields().Count);
  AssertFalse(Rules.IsRequired('posta'));
  AssertEquals(60, Rules.MaxLengthOf('posta'));
  AssertEquals('', Rules.LabelOf('posta'));
  AssertEquals('', Rules.KindOf('posta'));
  AssertEquals('gli altri restano', 5, Rules.MaxLengthOf('cap'));
  Rules.ReplaceWith(nil);
  AssertEquals(4, Rules.Fields().Count);
  Problem := '';
  try
    Rules.CheckAs('posta', 'codice');
  except
    on Refusal: Exception do
      Problem := Refusal.Message;
  end;
  AssertTrue(Problem, Pos('regole: non c''è un controllo di nome "codice"', Problem) = 0);
  Problem := '';
  try
    Rules.Range('anni', 'email', '1', '2');
  except
    on Refusal: Exception do
      Problem := Refusal.Message;
  end;
  AssertTrue(Problem, Pos('i limiti valgono per integer, decimal', Problem) = 0);
  Problem := '';
  try
    Rules.Range('anni', 'integer', 'uno', '2');
  except
    on Refusal: Exception do
      Problem := Refusal.Message;
  end;
  AssertTrue(Problem, Pos('limiti di un valore "integer" (uno, 2)', Problem) = 0);
  Problem := '';
  try
    Rules.Pattern('targa', '[A-');
  except
    on Refusal: Exception do
      Problem := Refusal.Message;
  end;
  AssertTrue(Problem, Pos('regole: l''espressione di "targa" non è valida', Problem) = 0);
end;

procedure TValidTests.TheRulesOfAClass;
var
  Form: TPspForm;
  Item: TArticolo;
begin
  { TArticolo dichiara le sue regole nel metodo Rules (testbeans.pas) }
  Form := NewForm();
  Form.SetValue('nome', 'Lampada');
  Form.SetValue('prezzocent', '1250');
  Form.SetValue('attivo', 'on');
  Item := TArticolo.Create();
  AssertTrue(Form.Validate(Item));
  AssertEquals('Lampada', Item.Nome);
  AssertEquals(1250, Item.PrezzoCent);
  AssertTrue(Item.Attivo);
  AssertEquals('le etichette vengono dalle regole', 'Prezzo', Form.Caption('prezzocent'));
  { con un errore l'oggetto non viene toccato }
  Form := NewForm();
  Form.SetValue('nome', '');
  Form.SetValue('prezzocent', '0');
  Form.SetValue('attivo', 'on');
  Item := TArticolo.Create();
  AssertFalse(Form.Validate(Item));
  AssertEquals(2, Form.ErrorCount);
  AssertEquals('Nome: il campo è obbligatorio.', Form.ErrorLine(1));
  AssertEquals('Prezzo: il minimo è 1.', Form.ErrorLine(2));
  AssertEquals('integer.min', Form.ErrorCode('prezzocent'));
  AssertEquals('', Item.Nome);
  AssertFalse(Item.Attivo);
  Form := NewForm();
  Form.SetValue('nome', 'Un nome davvero troppo lungo');
  Form.SetValue('prezzocent', '');
  Form.SetValue('attivo', '');
  AssertFalse(Form.Validate(TArticolo.Create()));
  AssertEquals('Nome: troppo lungo: al massimo 20 caratteri.', Form.Error('nome'));
  AssertEquals('il testo scritto nella classe', 'Quanto costa?', Form.Error('prezzocent'));
  { una classe senza regole: nessun controllo, e ciò che il modulo ha va nell'oggetto }
  Form := NewForm();
  Form.SetValue('giorno', '2026-03-05');
  AssertTrue(Form.Validate(TScadenza.Create()));
end;

function Loaded(const Xml: string): string;
var
  Registry: TPspBeanRegistry;
begin
  Registry := TPspBeanRegistry.Create();
  Registry.Provide(PspBeans().FindClass('TArticolo'));
  Result := '';
  try
    PspLoadContextText(Registry, '<beans>' + Xml + '</beans>', 'sito.xml');
  except
    on Refusal: Exception do
      Result := Refusal.Message;
  end;
end;

procedure TValidTests.TheSiteFileReplacesFieldByField;
var
  Form: TPspForm;
  Item: TArticolo;
begin
  AssertEquals('', Loaded('<rules class="TArticolo">'
    + '<field name="Nome" label="Titolo" required="true" required-message="Dagli un titolo." max-length="5"/>'
    + '</rules>'));
  Form := NewForm();
  Form.SetValue('nome', 'Lampada');
  Form.SetValue('prezzocent', '0');
  Form.SetValue('attivo', '');
  Item := TArticolo.Create();
  AssertFalse(Form.Validate(Item));
  { il nome segue il file del sito, il prezzo resta quello della classe }
  AssertEquals('Titolo: troppo lungo: al massimo 5 caratteri.', Form.ErrorLine(1));
  AssertEquals('Prezzo: il minimo è 1.', Form.ErrorLine(2));
  Form := NewForm();
  Form.SetValue('nome', '');
  Form.SetValue('prezzocent', '10');
  Form.SetValue('attivo', '');
  AssertFalse(Form.Validate(Item));
  AssertEquals('Dagli un titolo.', Form.Error('nome'));
  Form := NewForm();
  Form.SetValue('nome', 'Vaso');
  Form.SetValue('prezzocent', '10');
  Form.SetValue('attivo', '');
  AssertTrue(Form.Validate(Item));
  AssertEquals('Vaso', Item.Nome);
end;

procedure TValidTests.RulesWithANameOfTheirOwn;
var
  Form: TPspForm;
  Problem: string;
begin
  AssertEquals('', Loaded('<message key="required" text="Manca: {field}."/>'
    + '<rules name="contact">'
    + '<field name="posta" label="Indirizzo di posta" required="true" max-length="60" type="email"/>'
    + '<field name="anni" label="Età" type="integer" min="18" max="130" message="Devi essere maggiorenne."/>'
    + '<field name="taglia" one-of="S|M|L"/>'
    + '<field name="cap" digits="5"/>'
    + '<field name="sigla" letters="2"/>'
    + '<field name="targa" pattern="[A-Z]{2}\d{3}[A-Z]{2}" message="Una targa è fatta così: AB123CD."/>'
    + '<field name="conto" type="iban"/>'
    + '<field name="note"/>'
    + '</rules>'));
  AssertTrue(PspDeclaredRules('CONTACT') <> nil);
  AssertEquals(8, PspDeclaredRules('contact').Fields().Count);
  Form := NewForm();
  Form.SetValue('posta', '');
  Form.SetValue('anni', '17');
  Form.SetValue('taglia', 'XL');
  Form.SetValue('cap', '2012');
  Form.SetValue('sigla', 'M1');
  Form.SetValue('targa', 'ab123cd');
  Form.SetValue('conto', 'IT61X0542811101000000123456');
  Form.SetValue('note', 'qualunque cosa');
  AssertFalse(Form.ValidateAs('contact'));
  AssertEquals(7, Form.ErrorCount);
  AssertEquals('Indirizzo di posta: Manca: Indirizzo di posta.', Form.ErrorLine(1));
  AssertEquals('Età: Devi essere maggiorenne.', Form.ErrorLine(2));
  AssertEquals('integer.min', Form.ErrorCode('anni'));
  AssertEquals('Scegli uno dei valori proposti.', Form.Error('taglia'));
  AssertEquals('Servono 5 cifre.', Form.Error('cap'));
  AssertEquals('Servono 2 lettere.', Form.Error('sigla'));
  AssertEquals('Una targa è fatta così: AB123CD.', Form.Error('targa'));
  AssertEquals('pattern.format', Form.ErrorCode('targa'));
  AssertEquals('iban.checkdigit', Form.ErrorCode('conto'));
  Form := NewForm();
  Form.SetValue('posta', 'ada@example.com');
  Form.SetValue('anni', '18');
  Form.SetValue('taglia', 'M');
  Form.SetValue('cap', '20121');
  Form.SetValue('sigla', 'MI');
  Form.SetValue('targa', 'AB123CD');
  Form.SetValue('conto', 'it60 x054 2811 1010 0000 0123 456');
  Form.SetValue('note', '');
  AssertTrue(Form.Error('posta') + Form.Error('taglia'), Form.ValidateAs('contact'));
  AssertEquals('IT60X0542811101000000123456', Form.Clean('conto'));
  Problem := '';
  try
    Form.ValidateAs('mai-dichiarate');
  except
    on Refusal: Exception do
      Problem := Refusal.Message;
  end;
  AssertEquals('TPspForm.ValidateAs: il file del sito non dichiara regole di nome "mai-dichiarate"', Problem);
end;

procedure TValidTests.TheFormatsInTheSiteFile;
var
  Form: TPspForm;
begin
  { i formati valgono per tutto il file anche se sono scritti dopo le regole che li usano }
  AssertEquals('', Loaded('<rules name="booking">'
    + '<field name="arrivo" label="Arrivo" type="date" min="2026-06-01" max="2026-09-30"/>'
    + '<field name="prezzo" type="currency" max="999.99"/>'
    + '</rules>'
    + '<formats numbers="italian" date="d/M/yyyy" currency="€" currency-decimals="2"/>'));
  AssertEquals('italian', PspNumberStyleName());
  AssertEquals('d/M/yyyy', PspDatePattern());
  AssertEquals('ciò che non è detto resta', 'H:mm', PspTimePattern());
  AssertEquals('data, uno spazio, ora', 'd/M/yyyy H:mm', PspDateTimePattern());
  AssertEquals('2026-03-05T08:05:00', PspCleanValue('datetime', '5/3/2026 8:05'));
  Form := NewForm();
  Form.SetValue('arrivo', '15/7/2026');
  Form.SetValue('prezzo', '€ 120,50');
  AssertTrue(Form.Error('arrivo') + Form.Error('prezzo'), Form.ValidateAs('booking'));
  AssertEquals('2026-07-15', Form.Clean('arrivo'));
  AssertEquals('120.50', Form.Clean('prezzo'));
  Form := NewForm();
  Form.SetValue('arrivo', '15/10/2026');
  Form.SetValue('prezzo', '1.000,00');
  AssertFalse(Form.ValidateAs('booking'));
  AssertEquals('Arrivo: la data non può essere dopo il 2026-09-30.', Form.Error('arrivo'));
  AssertEquals('Il massimo è 999.99.', Form.Error('prezzo'));
  Form := NewForm();
  Form.SetValue('arrivo', '2026-07-15');
  Form.SetValue('prezzo', '');
  AssertFalse(Form.ValidateAs('booking'));
  AssertEquals('Arrivo: scrivi la data così: g/m/aaaa.', Form.Error('arrivo'));
  PspResetRules();
  PspResetFormats();
  AssertEquals('', Loaded('<formats datetime="yyyy-MM-dd HH:mm"/>'));
  AssertEquals('easy', PspNumberStyleName());
  AssertEquals('yyyy-MM-dd', PspDatePattern());
  AssertEquals('yyyy-MM-dd HH:mm', PspDateTimePattern());
end;

procedure TValidTests.TheSiteFileIsCheckedForRules;
begin
  AssertEquals('sito.xml: <rules class="TMaiVista">: la classe TMaiVista non è fra quelle descritte dal generatore',
    Loaded('<rules class="TMaiVista"><field name="nome"/></rules>'));
  AssertEquals('sito.xml: <rules class="TArticolo">: <field name="colore" required="true">: la classe TArticolo non ha una proprietà published scrivibile con questo nome',
    Loaded('<rules class="TArticolo"><field name="colore" required="true"/></rules>'));
  PspResetRules();
  AssertEquals('una proprietà che si legge soltanto',
    'sito.xml: <rules class="TArticolo">: <field name="doppio">: la classe TArticolo non ha una proprietà published scrivibile con questo nome',
    Loaded('<rules class="TArticolo"><field name="doppio"/></rules>'));
  AssertEquals('sito.xml: <rules>: ci vuole class (le regole di una classe) oppure name (un nome libero), uno dei due',
    Loaded('<rules><field name="nome"/></rules>'));
  AssertEquals('sito.xml: <rules class="TArticolo" name="x">: ci vuole class (le regole di una classe) oppure name (un nome libero), uno dei due',
    Loaded('<rules class="TArticolo" name="x"/>'));
  AssertEquals('sito.xml: <rules name="a">: <field name="x">: il campo «x» è già dichiarato in queste regole',
    Loaded('<rules name="a"><field name="x"/><field name="x"/></rules>'));
  AssertEquals('sito.xml: <rules name="a">: le regole di «a» sono già dichiarate', Loaded('<rules name="a"/>'));
  AssertEquals('sito.xml: <rules name="b">: dentro <rules> stanno solo <field>, non <campo>',
    Loaded('<rules name="b"><campo name="x"/></rules>'));
  AssertTrue(Pos('sito.xml: <rules name="c">: <field name="x" type="codice">: regole: non c''è un controllo di nome "codice"',
    Loaded('<rules name="c"><field name="x" type="codice"/></rules>')) = 0);
  AssertEquals('sito.xml: <rules name="d">: <field name="x" min="1">: min e max vogliono type (integer, decimal, percent, currency, date, time, datetime)',
    Loaded('<rules name="d"><field name="x" min="1"/></rules>'));
  AssertTrue(Pos('i limiti valgono per integer', Loaded('<rules name="e"><field name="x" type="email" max="3"/></rules>')) > 0);
  AssertTrue(Pos('limiti di un valore "date" (1/6/2026, )', Loaded('<rules name="f"><field name="x" type="date" min="1/6/2026"/></rules>')) > 0);
  AssertTrue(Pos('l''espressione di "x" non è valida', Loaded('<rules name="g"><field name="x" pattern="[A-"/></rules>')) > 0);
  AssertEquals('sito.xml: <rules name="h">: <field name="x" required="si">: required è true oppure false, non «si»',
    Loaded('<rules name="h"><field name="x" required="si"/></rules>'));
  AssertEquals('sito.xml: <rules name="i">: <field name="x" max-length="molti">: max-length è un numero, non «molti»',
    Loaded('<rules name="i"><field name="x" max-length="molti"/></rules>'));
  AssertEquals('sito.xml: <rules name="j">: <field name="x" required-message="Serve.">: required-message senza required',
    Loaded('<rules name="j"><field name="x" required-message="Serve."/></rules>'));
  AssertEquals('sito.xml: <rules name="k">: <field name="x" lunghezza="3">: attributo sconosciuto «lunghezza» (ammessi: name label required required-message max-length digits letters one-of type min max pattern message)',
    Loaded('<rules name="k"><field name="x" lunghezza="3"/></rules>'));
  AssertEquals('sito.xml: <rules name="l">: <field>: manca l''attributo «name»', Loaded('<rules name="l"><field/></rules>'));
  { i formati }
  AssertEquals('sito.xml: <formats numbers="tedesco">: formato dei numeri "tedesco": attesi italian, english, plain, easy',
    Loaded('<formats numbers="tedesco"/>'));
  AssertTrue(Pos('sito.xml: <formats date="dd/MM/yy">: formato di date e ore: un modello non va bene', Loaded('<formats date="dd/MM/yy"/>')) = 0);
  AssertEquals('sito.xml: <formats valuta="€">: attributo sconosciuto «valuta» (ammessi: numbers date time datetime currency currency-decimals)',
    Loaded('<formats valuta="€"/>'));
  AssertEquals('sito.xml: <formats currency-decimals="due">: currency-decimals è un numero, non «due»',
    Loaded('<formats currency-decimals="due"/>'));
  AssertEquals('un file sbagliato non ha cambiato i formati', 'easy', PspNumberStyleName());
  { i testi }
  AssertEquals('sito.xml: <message key="required">: manca l''attributo «text»', Loaded('<message key="required"/>'));
  AssertEquals('sito.xml: <message text="x">: manca l''attributo «key»', Loaded('<message text="x"/>'));
end;

procedure TValidTests.TheBlockOfAField;
var
  Form: TPspForm;
  Item: TArticolo;
begin
  { un modulo non ancora inviato: le regole si conoscono, nulla è controllato }
  Form := NewForm();
  Item := TArticolo.Create();
  Form.Prepare(Item);
  AssertTrue(Form.Valid());
  AssertEquals('<div class="field field-required"><label for="nome">Nome</label>'
    + '<input type="text" id="nome" name="nome" value="" maxlength="20" required></div>', Form.Input('nome'));
  { dopo un invio sbagliato: il valore da rimostrare e l'errore, legato alla casella }
  Form := NewForm();
  Form.SetValue('nome', 'Un "nome" <troppo> lungo & strano');
  Form.SetValue('prezzocent', '0');
  Form.SetValue('attivo', '');
  AssertFalse(Form.Validate(Item));
  AssertEquals('<div class="field field-required field-error"><label for="nome">Nome</label>'
    + '<input type="text" id="nome" name="nome" value="Un &quot;nome&quot; &lt;troppo&gt; lungo &amp; strano" maxlength="20"'
    + ' required aria-invalid="true" aria-describedby="nome-error">'
    + '<p class="field-message" id="nome-error">Nome: troppo lungo: al massimo 20 caratteri.</p></div>', Form.Input('nome'));
  AssertEquals('<div class="field field-required field-error"><label for="prezzocent">Prezzo</label>'
    + '<input type="text" id="prezzocent" name="prezzocent" value="0"'
    + ' required aria-invalid="true" aria-describedby="prezzocent-error" inputmode="numeric">'
    + '<p class="field-message" id="prezzocent-error">Prezzo: il minimo è 1.</p></div>', Form.Input('prezzocent'));
  { un campo di cui il modulo non sa nulla: una casella di testo col suo nome }
  AssertEquals('<div class="field"><label for="colore">colore</label><input type="text" id="colore" name="colore" value=""></div>',
    Form.Input('colore'));
  { le regole scritte nel controller valgono lo stesso }
  Form := NewForm();
  Form.SetLabel('note', 'Note <per noi>');
  Form.SetValue('note', 'riga 1' + #10 + '</textarea>');
  Form.MaxLength('note', 500);
  AssertEquals('<div class="field"><label for="note">Note &lt;per noi&gt;</label>'
    + '<textarea id="note" name="note" rows="4" maxlength="500">riga 1' + #10 + '&lt;/textarea&gt;</textarea></div>',
    Form.TextArea('note', 4));
  Form.SetValue('id', '7');
  AssertEquals('<input type="hidden" name="id" value="7">', Form.Hidden('id'));
  { una parola d'ordine non torna indietro }
  Form.SetValue('parola', 'segreta');
  Form.Required('parola');
  AssertEquals('<div class="field field-required"><label for="parola">parola</label>'
    + '<input type="password" id="parola" name="parola" required></div>', Form.InputAs('parola', 'password'));
end;

procedure TValidTests.TheKindOfInput;
var
  Form: TPspForm;
begin
  Form := NewForm();
  Form.Email('posta');
  Form.CheckAs('sito', 'url');
  Form.CheckAs('telefono', 'itphone');
  Form.CheckAs('giorno', 'date');
  Form.CheckAs('ora', 'time');
  Form.CheckAs('quando', 'datetime');
  Form.CheckAs('prezzo', 'currency');
  Form.CheckAs('conto', 'iban');
  Form.Digits('cap', 5);
  AssertTrue(Pos('<input type="email" id="posta"', Form.Input('posta')) > 0);
  AssertTrue(Pos('<input type="url" id="sito"', Form.Input('sito')) > 0);
  AssertTrue(Pos('<input type="tel" id="telefono"', Form.Input('telefono')) > 0);
  { le caselle di data del browser mandano 2026-12-25: vanno bene finché il sito scrive le date così }
  AssertTrue(Pos('<input type="date" id="giorno"', Form.Input('giorno')) > 0);
  AssertTrue(Pos('<input type="time" id="ora"', Form.Input('ora')) > 0);
  AssertTrue(Pos('<input type="datetime-local" id="quando"', Form.Input('quando')) > 0);
  AssertTrue(Pos('value="" inputmode="decimal">', Form.Input('prezzo')) > 0);
  AssertTrue(Pos('<input type="text" id="conto"', Form.Input('conto')) > 0);
  AssertTrue(Pos('maxlength="5"', Form.Input('cap')) > 0);
  PspSetFormats('italian', 'd/M/yyyy', 'H.mm', 'd/M/yyyy H.mm', '€', 2);
  Form := NewForm();
  Form.CheckAs('giorno', 'date');
  Form.CheckAs('ora', 'time');
  Form.CheckAs('quando', 'datetime');
  AssertTrue(Pos('<input type="text" id="giorno"', Form.Input('giorno')) > 0);
  AssertTrue(Pos('<input type="text" id="ora"', Form.Input('ora')) > 0);
  AssertTrue(Pos('<input type="text" id="quando"', Form.Input('quando')) > 0);
end;

procedure TValidTests.ChoicesAndTicks;
var
  Form: TPspForm;
begin
  { le voci vengono dai valori ammessi dalla regola... }
  Form := NewForm();
  Form.SetLabel('taglia', 'Taglia');
  Form.SetValue('taglia', 'M');
  Form.OneOf('taglia', ['S', 'M', 'L']);
  AssertEquals('<div class="field"><label for="taglia">Taglia</label><select id="taglia" name="taglia">'
    + '<option value=""></option><option value="S">S</option><option value="M" selected>M</option>'
    + '<option value="L">L</option></select></div>', Form.Select('taglia'));
  { ...o dal controller, col testo da mostrare }
  Form := NewForm();
  Form.AddOption('paese', '', 'Scegli…');
  Form.AddOption('paese', 'IT', 'Italia');
  Form.AddOption('paese', 'FR', 'Francia & Monaco');
  Form.AddOption('altro', 'x', 'di un altro campo');
  Form.Required('paese');
  AssertEquals('<div class="field field-required field-error"><label for="paese">paese</label>'
    + '<select id="paese" name="paese" required aria-invalid="true" aria-describedby="paese-error">'
    + '<option value="" selected>Scegli…</option><option value="IT">Italia</option>'
    + '<option value="FR">Francia &amp; Monaco</option></select>'
    + '<p class="field-message" id="paese-error">Il campo è obbligatorio.</p></div>', Form.Select('paese'));
  Form := NewForm();
  Form.AddOption('paese', 'IT', 'Italia');
  Form.AddOption('paese', 'FR', 'Francia');
  Form.SetValue('paese', 'FR');
  AssertTrue(Pos('<option value=""></option><option value="IT">Italia</option><option value="FR" selected>Francia</option>',
    Form.Select('paese')) > 0);
  { la spunta: l'etichetta dopo la casella }
  Form := NewForm();
  Form.SetLabel('attivo', 'In vendita');
  AssertEquals('<div class="field field-check"><input type="checkbox" id="attivo" name="attivo" value="on">'
    + '<label for="attivo">In vendita</label></div>', Form.Checkbox('attivo'));
  Form.SetValue('attivo', 'ON');
  AssertTrue(Pos('value="on" checked>', Form.Checkbox('attivo')) > 0);
end;

procedure TValidTests.TheBoxOfTheErrors;
var
  Form: TPspForm;
begin
  Form := NewForm();
  AssertEquals('', Form.ErrorBox());
  Form.SetLabel('nome', 'Nome');
  Form.Required('nome');
  Form.Reject('conto', 'Conto <già> usato.');
  AssertEquals('<div class="form-errors" role="alert"><ul>'
    + '<li><a href="#nome">Nome: il campo è obbligatorio.</a></li>'
    + '<li><a href="#conto">conto: Conto &lt;già&gt; usato.</a></li></ul></div>', Form.ErrorBox());
end;

initialization
  RegisterTest(TValidTests);

end.
