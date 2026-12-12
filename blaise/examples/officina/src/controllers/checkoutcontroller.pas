{ GET /checkout mostra il modulo dei dati del cliente; POST /checkout li controlla: giusti,
  restano nella sessione e si passa alla conferma; sbagliati, il modulo torna con gli errori. }
unit checkoutcontroller;

interface

uses
  pspform, basecontroller;

type
  TCheckoutController = class(TOfficinaController)
  private
    function Modulo: TPspForm;
    function CarrelloVuoto: Boolean;
    procedure MostraModulo;
    procedure Controlla(const Campo, Che: string; Massimo: Int; Obbligatorio: Boolean);
  protected
    procedure Get; override;
    procedure Post; override;
  end;

implementation

uses
  pspscript, SysUtils, carrellomodel, opzionimodel, ordinemodel;

function TCheckoutController.Modulo: TPspForm;
begin
  Result := TPspForm(Bean('Modulo'));
end;

function TCheckoutController.CarrelloVuoto: Boolean;
begin
  Result := CarrelloPezzi(TestoCarrello()) = 0;
  if Result then
    Redirect('/carrello');
end;

procedure TCheckoutController.MostraModulo;
begin
  Spedizioni().Paesi(TOpzioni(Bean('Paesi')));
  Mostra('I tuoi dati', 'checkout');
end;

{ Obbligatorio e non più lungo di Massimo, con i messaggi del sito. }
procedure TCheckoutController.Controlla(const Campo, Che: string; Massimo: Int; Obbligatorio: Boolean);
begin
  if Obbligatorio then
    Modulo().Required(Campo, 'Scrivi ' + Che + '.');
  Modulo().MaxLength(Campo, Massimo, 'Al massimo ' + IntToStr(Massimo) + ' caratteri.');
end;

procedure TCheckoutController.Get;
begin
  if CarrelloVuoto() then
    Exit;
  Modulo().LoadFromSession(CAMPI_CLIENTE, 'ck_');
  if Modulo().Value('paese') = '' then
    Modulo().SetValue('paese', 'IT');
  MostraModulo();
end;

procedure TCheckoutController.Post;
var
  Dati: TPspForm;
begin
  if CarrelloVuoto() then
    Exit;
  Dati := Modulo();
  Dati.Bind(CAMPI_CLIENTE);
  Dati.SetValue('provincia', UpperCase(Dati.Value('provincia')));
  Controlla('nome', 'il nome', 60, True);
  Controlla('cognome', 'il cognome', 60, True);
  Controlla('indirizzo', 'via e numero', 120, True);
  Controlla('citta', 'la città', 80, True);
  Controlla('telefono', 'il telefono', 30, False);
  Controlla('note', 'le note', 500, False);
  Dati.Required('email', 'Scrivi un indirizzo email valido: serve per la conferma.');
  Dati.Email('email', 'Scrivi un indirizzo email valido: serve per la conferma.');
  if Spedizioni().ZonaDi(Dati.Value('paese'), '') = '' then
    Dati.Reject('paese', 'Scegli un paese dall’elenco.')
  else if Dati.Value('paese') = 'IT' then
  begin
    Dati.Required('cap', 'Il CAP italiano ha cinque cifre.');
    Dati.Digits('cap', 5, 'Il CAP italiano ha cinque cifre.');
    Dati.Required('provincia', 'La sigla della provincia ha due lettere.');
    Dati.Letters('provincia', 2, 'La sigla della provincia ha due lettere.');
  end
  else
    Controlla('cap', 'il codice postale', 12, True);
  if not Dati.Valid() then
  begin
    MostraModulo();
    Exit;
  end;
  Dati.SaveToSession('ck_');
  SetSession('ck_ok', PspText('1'));
  Redirect('/conferma');
end;

end.
