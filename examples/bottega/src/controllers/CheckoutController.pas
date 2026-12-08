unit CheckoutController;

{ GET /checkout mostra il modulo dei dati del cliente; POST /checkout li controlla: giusti,
  restano nella sessione e si passa alla conferma; sbagliati, il modulo torna con gli errori. }

{$mode objfpc}{$H+}

interface

uses
  BaseController, ModuloModel;

type
  TCheckoutController = class(TBottegaController)
  private
    function Modulo: TModulo;
    function CarrelloVuoto: Boolean;
    procedure MostraModulo;
    procedure Controlla(const Campo, Che: string; Massimo: Integer; Obbligatorio: Boolean);
  protected
    procedure Get; override;
    procedure Post; override;
  end;

implementation

uses
  SysUtils, Variants, pspmail, CarrelloModel, OpzioniModel, OrdineModel;

function SoloCifre(const Testo: string): Boolean;
var
  Indice: Integer;
begin
  Result := Testo <> '';
  for Indice := 1 to Length(Testo) do
    if not (Testo[Indice] in ['0'..'9']) then
      Exit(False);
end;

function TCheckoutController.Modulo: TModulo;
begin
  Result := TModulo(Bean('Modulo'));
end;

function TCheckoutController.CarrelloVuoto: Boolean;
begin
  Result := CarrelloPezzi(TestoCarrello) = 0;
  if Result then
    Redirect('/carrello');
end;

procedure TCheckoutController.MostraModulo;
begin
  Spedizioni.Paesi(TOpzioni(Bean('Paesi')));
  Mostra('I tuoi dati', 'checkout');
end;

procedure TCheckoutController.Controlla(const Campo, Che: string; Massimo: Integer; Obbligatorio: Boolean);
var
  Valore: string;
begin
  Valore := Modulo.Valore(Campo);
  if Obbligatorio and (Valore = '') then
    Modulo.Sbagliato(Campo, 'Scrivi ' + Che + '.')
  else if Length(UTF8Decode(Valore)) > Massimo then
    Modulo.Sbagliato(Campo, Format('Al massimo %d caratteri.', [Massimo]));
end;

procedure TCheckoutController.Get;
var
  Indice: Integer;
begin
  if CarrelloVuoto then
    Exit;
  for Indice := 0 to High(CAMPI_CLIENTE) do
    Modulo.Imposta(CAMPI_CLIENTE[Indice], VarToStr(GetSession('ck_' + CAMPI_CLIENTE[Indice])));
  if Modulo.Valore('paese') = '' then
    Modulo.Imposta('paese', 'IT');
  MostraModulo;
end;

procedure TCheckoutController.Post;
var
  Dati: TModulo;
  Indice: Integer;
  Valore: string;
begin
  if CarrelloVuoto then
    Exit;
  Dati := Modulo;
  for Indice := 0 to High(CAMPI_CLIENTE) do
    Dati.Imposta(CAMPI_CLIENTE[Indice], Trim(Form(CAMPI_CLIENTE[Indice])));
  Dati.Imposta('provincia', UpperCase(Dati.Valore('provincia')));
  Controlla('nome', 'il nome', 60, True);
  Controlla('cognome', 'il cognome', 60, True);
  Controlla('indirizzo', 'via e numero', 120, True);
  Controlla('citta', 'la città', 80, True);
  Controlla('telefono', 'il telefono', 30, False);
  Controlla('note', 'le note', 500, False);
  if not PspIsEmail(Dati.Valore('email')) then
    Dati.Sbagliato('email', 'Scrivi un indirizzo email valido: serve per la conferma.');
  if Spedizioni.ZonaDi(Dati.Valore('paese'), '') = '' then
    Dati.Sbagliato('paese', 'Scegli un paese dall’elenco.')
  else if Dati.Valore('paese') = 'IT' then
  begin
    Valore := Dati.Valore('cap');
    if (Length(Valore) <> 5) or not SoloCifre(Valore) then
      Dati.Sbagliato('cap', 'Il CAP italiano ha cinque cifre.');
    Valore := Dati.Valore('provincia');
    if (Length(Valore) <> 2) or not (Valore[1] in ['A'..'Z']) or not (Valore[2] in ['A'..'Z']) then
      Dati.Sbagliato('provincia', 'La sigla della provincia ha due lettere.');
  end
  else
    Controlla('cap', 'il codice postale', 12, True);
  if Dati.Errori > 0 then
  begin
    MostraModulo;
    Exit;
  end;
  for Indice := 0 to High(CAMPI_CLIENTE) do
    SetSession('ck_' + CAMPI_CLIENTE[Indice], Dati.Valore(CAMPI_CLIENTE[Indice]));
  SetSession('ck_ok', '1');
  Redirect('/conferma');
end;

end.
