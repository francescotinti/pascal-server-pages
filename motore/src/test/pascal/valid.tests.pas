{ I controlli sui valori nel motore: validatori per nome, formati del sito, testi dei rifiuti, e le
  regole di TPspForm sopra di loro. }
unit valid.tests;

interface

uses
  blaise.testing, SysUtils, Generics.Collections, DateUtils, validator.core, validator.number, validator.date,
  validator.regex, pspscript, pspbean, pspform, pspvalid, testbeans, testbeansgen;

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
  end;

implementation

procedure TValidTests.TearDown;
begin
  PspResetFormats();
  PspResetFaultTexts();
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
  AssertEquals('L''indirizzo di posta non è scritto bene.', PspFaultText(PspValidatorNamed('email'), 'format', 'Posta'));
  AssertEquals('Il dominio non esiste: controlla la parte dopo l''ultimo punto.',
    PspFaultText(PspValidatorNamed('email'), 'tld', 'Posta'));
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
  AssertEquals('Troppo lungo: al massimo 40 caratteri.', PspRuleText('maxlength', 'Nome', '40'));
  AssertEquals('Servono 5 cifre.', PspRuleText('digits', 'CAP', '5'));
end;

procedure TValidTests.TheSiteReplacesTheTexts;
begin
  PspSetFaultText('required', 'Manca {field}.');
  PspSetFaultText('iban.checkdigit', '{field}: una cifra è sbagliata.');
  PspSetFaultText('min', 'Almeno {min}, per {field}.');
  AssertEquals('Manca il nome.', PspRuleText('required', 'il nome', ''));
  AssertEquals('Manca l''IBAN.', PspFaultText(PspValidatorNamed('iban'), 'empty', 'l''IBAN'));
  AssertEquals('Conto: una cifra è sbagliata.', PspFaultText(PspValidatorNamed('iban'), 'checkdigit', 'Conto'));
  AssertEquals('gli altri restano', 'L''IBAN non è scritto bene.', PspFaultText(PspValidatorNamed('iban'), 'format', 'Conto'));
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
  AssertEquals('Il campo è obbligatorio.', PspRuleText('required', 'il nome', ''));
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
  AssertEquals('Indirizzo di posta: L''indirizzo di posta non è scritto bene.', Form.ErrorLine(2));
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

initialization
  RegisterTest(TValidTests);

end.
