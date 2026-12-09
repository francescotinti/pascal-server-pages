{ Riferimento per la bottega della versione Blaise: ciò che le regole del sito (examples/bottega,
  src/models) danno con ingressi fissati. Lo stesso programma, nel dialetto di Blaise, è
  blaise/examples/bottega/src/regole.pas: blaise/confronta.sh li compila tutti e due e vuole la
  stessa uscita, riga per riga. Un caso nuovo va aggiunto uguale in tutti e due. }
program bottega_regole;

{$mode objfpc}{$H+}

uses
  SysUtils, ModelBase, CarrelloModel, RigaModel, ElencoModel;

const
  IMPORTI: array[0..8] of Integer = (0, 5, 10, 99, 100, 1205, 123456, 1999999, 61);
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

procedure Carrello(Subtotali: array of Integer);
var
  Cesto: TCarrello;
  Riga: TRiga;
  Indice: Integer;
begin
  Cesto := TCarrello.Create;
  Cesto.SogliaGratis := 5000;
  for Indice := 0 to High(Subtotali) do
  begin
    Riga := TRiga.Create;
    Riga.Quanti := Indice + 1;
    Riga.Prezzo := Subtotali[Indice];
    Cesto.Aggiungi(Riga, 333 * (Indice + 1));
    WriteLn('carrello ', Cesto.Conta, ' ', Cesto.Pezzi, ' ', Cesto.Subtotale, ' ', Cesto.Imponibile, ' ', Cesto.Imposta, ' ',
      Cesto.PesoG, ' ', Cesto.PesoChili, ' ', SiNo(Cesto.SpedizioneGratis), ' ', Cesto.MancaAllaGratuita, ' ', Cesto.Riga(Indice).Importo);
  end;
  Cesto.Free;
end;

procedure Pagine(Totale, Pagina: Integer; const Indirizzo: string);
var
  Elenco: TElenco;
begin
  Elenco := TElenco.Create;
  Elenco.ImpostaPagine(Totale, Pagina);
  WriteLn('pagine ', Elenco.Totale, ' ', Elenco.Pagina, ' ', Elenco.Pagine, ' ', Elenco.Paginazione(Indirizzo));
  Elenco.Free;
end;

var
  Indice, Centesimi: Integer;
  Giusto: Boolean;
begin
  for Indice := 0 to High(IMPORTI) do
    WriteLn('euro ', IMPORTI[Indice], ' [', Euro(IMPORTI[Indice]), '] [', EuroSemplice(IMPORTI[Indice]), ']');
  WriteLn('codice ', Format('%.5d', [1]), ' ', Format('%.5d', [42]), ' ', Format('%.5d', [99999]), ' ', Format('%.5d', [100000]));
  for Indice := 0 to High(NUMERI) do
    WriteLn('numero [', NUMERI[Indice], '] ', StrToIntDef(NUMERI[Indice], -1));
  for Indice := 0 to High(CARRELLI) do
    WriteLn('testo [', CARRELLI[Indice], '] ', CarrelloQuanti(CARRELLI[Indice], 3), ' ', CarrelloPezzi(CARRELLI[Indice]), ' [',
      CarrelloImposta(CARRELLI[Indice], 3, 9), '] [', CarrelloImposta(CARRELLI[Indice], 17, 0), '] [',
      CarrelloImposta(CARRELLI[Indice], 4, 1), ']');
  Carrello([1, 61, 1234, 999, 2501]);
  Pagine(0, 1, 'categoria/cucina');
  Pagine(9, 5, 'categoria/cucina');
  Pagine(10, 2, 'categoria/cucina?o=prezzo');
  Pagine(40, 3, 'x?a="1"&b=<2>');
  Pagine(40, -2, 'listino');
  for Indice := 0 to High(PREZZI) do
  begin
    Giusto := EuroInCentesimi(PREZZI[Indice], Centesimi);
    WriteLn('prezzo [', PREZZI[Indice], '] ', SiNo(Giusto), ' ', Centesimi);
  end;
  for Indice := 0 to High(PAROLE) do
    WriteLn('parola [', PAROLE[Indice], '] ', SiNo(SlugCategoriaValido(PAROLE[Indice])), ' ', SiNo(ColoreValido(PAROLE[Indice])), ' ',
      SiNo(NomeUtenteValido(PAROLE[Indice])), ' ', TagliaFoto(PAROLE[Indice]), ' ', SiNo(RuoloPuo('catalogo', PAROLE[Indice])), ' [',
      Html(PAROLE[Indice] + '<&">'), ']');
  WriteLn('zone ', NomeZona('IT'), '|', NomeZona('IT-ISOLE'), '|', NomeZona('UE'), '|', NomeZona('boh'), ' ', Supplemento('contrassegno'),
    ' ', Supplemento('carta'), ' ', CasaDelRuolo('catalogo'), ' ', CasaDelRuolo('ordini'), ' ', SiNo(RuoloPuo('ordini', 'ordini')), ' ',
    SiNo(RuoloPuo('ordini', 'utenti')), ' ', SiNo(RuoloPuo('amministratore', 'utenti')), ' ', SiNo(RuoloPuo('boh', 'profilo')));
end.
