{ GET /checkout mostra il modulo dei dati del cliente; POST /checkout li controlla: giusti,
  restano nella sessione e si passa alla conferma; sbagliati, il modulo torna con gli errori.
  Le regole dei campi stanno nel file del sito (context.xml, le regole di nome checkout): qui
  resta solo ciò che guarda due campi insieme, il CAP secondo il paese. }
unit checkoutcontroller;

interface

uses
  pspform, basecontroller;

type
  TCheckoutController = class(TBottegaController)
  private
    function Modulo: TPspForm;
    function CarrelloVuoto: Boolean;
    procedure MostraModulo;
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
var
  Paesi: TOpzioni;
  Indice: Int;
begin
  Paesi := TOpzioni(Bean('Paesi'));
  Spedizioni.Paesi(Paesi);
  { le voci dell'elenco a scelta, che la vista scrive con Modulo.Select('paese') }
  for Indice := 0 to Paesi.Conta - 1 do
    Modulo().AddOption('paese', Paesi.Codice(Indice), Paesi.Nome(Indice));
  Mostra('I tuoi dati', 'checkout');
end;

procedure TCheckoutController.Get;
begin
  if CarrelloVuoto() then
    Exit;
  Modulo().LoadFromSession(CAMPI_CLIENTE, 'ck_');
  if Modulo().Value('paese') = '' then
    Modulo().SetValue('paese', 'IT');
  { il modulo non è ancora stato inviato: le regole servono solo a disegnare le caselle }
  Modulo().PrepareAs('checkout');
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
  Dati.ValidateAs('checkout');
  if Spedizioni.ZonaDi(Dati.Value('paese'), '') = '' then
    Dati.Reject('paese', 'Scegli un paese dall’elenco.')
  else if Dati.Value('paese') = 'IT' then
  begin
    Dati.Required('cap', 'Il CAP italiano ha cinque cifre.');
    Dati.CheckAs('cap', 'itpostcode', 'Il CAP italiano ha cinque cifre.');
    Dati.Required('provincia', 'La sigla della provincia ha due lettere.');
    Dati.Letters('provincia', 2, 'La sigla della provincia ha due lettere.');
  end
  else
  begin
    Dati.Required('cap', 'Scrivi il codice postale.');
    Dati.MaxLength('cap', 12, 'Al massimo 12 caratteri.');
  end;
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
