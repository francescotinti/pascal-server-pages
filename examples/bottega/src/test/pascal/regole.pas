{ Le regole del sito con ingressi fissati (prezzi, carrello, numeri, pagine): PrintRules le stampa, una
  riga per caso. Il programma dei test del modulo (testrunner.pas) lo fa quando non gli si chiedono le
  prove dal vivo; server.snapshots.pas pretende quell'uscita registrata in tests/attese/regole.txt, nata dallo
  stesso programma della versione per Free Pascal (ramo fpc).
  Dopo un caso nuovo: ./build.sh snapshot -p record, e si guarda la differenza. }
unit regole;

interface

uses
  SysUtils, modelbase, carrellomodel, rigamodel, elencomodel;

procedure PrintRules;

implementation

const
  IMPORTI: array[0..8] of Int = (0, 5, 10, 99, 100, 1205, 123456, 1999999, 61);
  NUMERI: array[0..31] of string = ('4294967297', '9223372036854775807', '9223372036854775808', '-4294967295',
    '$1FFFFFFFF', '$FFFFFFFFFFFFFFFF', '$10000000000000000', '&777', '', '0', '7', '-7', '+7', ' 7', '7 ', '007', '2147483647', '2147483648',
    '-2147483648', '-2147483649', '$1F', '0x1f', 'x10', '%101', '&17', '$FFFFFFFF', '$100000000', '1e3', '--1', '$', '9a', #9'12');
  CARRELLI: array[0..11] of string = ('', '3=1;', '3=1;17=2;', '3=1;;17=2', 'abc', '5;', '3=x;4=2;', '3=1;3=5;', '=4;',
    '3=1=2;', '3 = 1; 4=2;', ';;');
  PREZZI: array[0..7] of string = ('12', '12,5', '12,50', '12.50', '0,05', '1234567', 'dodici', '12,345');
  PAROLE: array[0..9] of string = ('cucina', 'a', 'admin', '-testa', 'coda-', 'Maiuscola', 'due-parole', '#a1B2c3', '#12345', 'mini');

function SiNo(Valore: Boolean): string;
begin
  if Valore then
    Result := 'si'
  else
    Result := 'no';
end;

procedure Carrello(const Subtotali: array of Int);
var
  Cesto: TCarrello;
  Riga: TRiga;
  Indice: Int;
begin
  Cesto := TCarrello.Create();
  Cesto.SogliaGratis := 5000;
  for Indice := 0 to High(Subtotali) do
  begin
    Riga := TRiga.Create();
    Riga.Quanti := Indice + 1;
    Riga.Prezzo := Subtotali[Indice];
    Cesto.Aggiungi(Riga, 333 * (Indice + 1));
    WriteLn('carrello ' + IntToStr(Cesto.Conta) + ' ' + IntToStr(Cesto.Pezzi) + ' ' + IntToStr(Cesto.Subtotale) + ' '
      + IntToStr(Cesto.Imponibile) + ' ' + IntToStr(Cesto.Imposta) + ' ' + IntToStr(Cesto.PesoG) + ' ' + Cesto.PesoChili + ' '
      + SiNo(Cesto.SpedizioneGratis) + ' ' + IntToStr(Cesto.MancaAllaGratuita) + ' ' + IntToStr(Cesto.Riga(Indice).Importo));
  end;
end;

procedure Pagine(Totale, Pagina: Int; const Indirizzo: string);
var
  Elenco: TElenco;
begin
  Elenco := TElenco.Create();
  Elenco.ImpostaPagine(Totale, Pagina);
  WriteLn('pagine ' + IntToStr(Elenco.Totale) + ' ' + IntToStr(Elenco.Pagina) + ' ' + IntToStr(Elenco.Pagine) + ' '
    + Elenco.Paginazione(Indirizzo));
end;

procedure PrintRules;
var
  Indice, Centesimi: Int;
  Giusto: Boolean;
begin
  for Indice := 0 to High(IMPORTI) do
    WriteLn('euro ' + IntToStr(IMPORTI[Indice]) + ' [' + Euro(IMPORTI[Indice]) + '] [' + EuroSemplice(IMPORTI[Indice]) + ']');
  WriteLn('codice ' + Format('%.5d', [1]) + ' ' + Format('%.5d', [42]) + ' ' + Format('%.5d', [99999]) + ' ' + Format('%.5d', [100000]));
  for Indice := 0 to High(NUMERI) do
    WriteLn('numero [' + NUMERI[Indice] + '] ' + IntToStr(Numero(NUMERI[Indice], -1)));
  for Indice := 0 to High(CARRELLI) do
    WriteLn('testo [' + CARRELLI[Indice] + '] ' + IntToStr(CarrelloQuanti(CARRELLI[Indice], 3)) + ' '
      + IntToStr(CarrelloPezzi(CARRELLI[Indice])) + ' [' + CarrelloImposta(CARRELLI[Indice], 3, 9) + '] ['
      + CarrelloImposta(CARRELLI[Indice], 17, 0) + '] [' + CarrelloImposta(CARRELLI[Indice], 4, 1) + ']');
  Carrello([1, 61, 1234, 999, 2501]);
  Pagine(0, 1, 'categoria/cucina');
  Pagine(9, 5, 'categoria/cucina');
  Pagine(10, 2, 'categoria/cucina?o=prezzo');
  Pagine(40, 3, 'x?a="1"&b=<2>');
  Pagine(40, -2, 'listino');
  for Indice := 0 to High(PREZZI) do
  begin
    Centesimi := 0;
    Giusto := EuroInCentesimi(PREZZI[Indice], Centesimi);
    WriteLn('prezzo [' + PREZZI[Indice] + '] ' + SiNo(Giusto) + ' ' + IntToStr(Centesimi));
  end;
  for Indice := 0 to High(PAROLE) do
    WriteLn('parola [' + PAROLE[Indice] + '] ' + SiNo(SlugCategoriaValido(PAROLE[Indice])) + ' ' + SiNo(ColoreValido(PAROLE[Indice]))
      + ' ' + SiNo(NomeUtenteValido(PAROLE[Indice])) + ' ' + TagliaFoto(PAROLE[Indice]) + ' ' + SiNo(RuoloPuo('catalogo', PAROLE[Indice]))
      + ' [' + Html(PAROLE[Indice] + '<&">') + ']');
  WriteLn('zone ' + NomeZona('IT') + '|' + NomeZona('IT-ISOLE') + '|' + NomeZona('UE') + '|' + NomeZona('boh') + ' '
    + IntToStr(Supplemento('contrassegno')) + ' ' + IntToStr(Supplemento('carta')) + ' ' + CasaDelRuolo('catalogo') + ' '
    + CasaDelRuolo('ordini') + ' ' + SiNo(RuoloPuo('ordini', 'ordini')) + ' ' + SiNo(RuoloPuo('ordini', 'utenti')) + ' '
    + SiNo(RuoloPuo('amministratore', 'utenti')) + ' ' + SiNo(RuoloPuo('boh', 'profilo')));
end;

end.
