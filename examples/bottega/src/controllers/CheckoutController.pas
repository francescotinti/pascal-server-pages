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

function SoloCifre(const S: string): Boolean;
var
  I: Integer;
begin
  Result := S <> '';
  for I := 1 to Length(S) do
    if not (S[I] in ['0'..'9']) then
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
  V: string;
begin
  V := Modulo.Valore(Campo);
  if Obbligatorio and (V = '') then
    Modulo.Sbagliato(Campo, 'Scrivi ' + Che + '.')
  else if Length(UTF8Decode(V)) > Massimo then
    Modulo.Sbagliato(Campo, Format('Al massimo %d caratteri.', [Massimo]));
end;

procedure TCheckoutController.Get;
var
  I: Integer;
begin
  if CarrelloVuoto then
    Exit;
  for I := 0 to High(CAMPI_CLIENTE) do
    Modulo.Imposta(CAMPI_CLIENTE[I], VarToStr(GetSession('ck_' + CAMPI_CLIENTE[I])));
  if Modulo.Valore('paese') = '' then
    Modulo.Imposta('paese', 'IT');
  MostraModulo;
end;

procedure TCheckoutController.Post;
var
  M: TModulo;
  I: Integer;
  V: string;
begin
  if CarrelloVuoto then
    Exit;
  M := Modulo;
  for I := 0 to High(CAMPI_CLIENTE) do
    M.Imposta(CAMPI_CLIENTE[I], Trim(Form(CAMPI_CLIENTE[I])));
  M.Imposta('provincia', UpperCase(M.Valore('provincia')));
  Controlla('nome', 'il nome', 60, True);
  Controlla('cognome', 'il cognome', 60, True);
  Controlla('indirizzo', 'via e numero', 120, True);
  Controlla('citta', 'la città', 80, True);
  Controlla('telefono', 'il telefono', 30, False);
  Controlla('note', 'le note', 500, False);
  if not PspIsEmail(M.Valore('email')) then
    M.Sbagliato('email', 'Scrivi un indirizzo email valido: serve per la conferma.');
  if Spedizioni.ZonaDi(M.Valore('paese'), '') = '' then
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
    Controlla('cap', 'il codice postale', 12, True);
  if M.Errori > 0 then
  begin
    MostraModulo;
    Exit;
  end;
  for I := 0 to High(CAMPI_CLIENTE) do
    SetSession('ck_' + CAMPI_CLIENTE[I], M.Valore(CAMPI_CLIENTE[I]));
  SetSession('ck_ok', '1');
  Redirect('/conferma');
end;

end.
