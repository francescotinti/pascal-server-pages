{ GET /conferma mostra spedizioni e pagamenti possibili; POST /conferma crea l'ordine.
  Prezzi, giacenze e tariffe si rileggono dalla base: dalla sessione e dal modulo arrivano solo
  le scelte. }
unit confermacontroller;

interface

uses
  basecontroller, carrellomodel, pspform, opzionimodel;

type
  TConfermaController = class(TBottegaController)
  private
    FCarrello: TCarrello;
    FModulo: TPspForm;
    FTariffe, FPagamenti: TOpzioni;
    { Carica carrello, dati del cliente, tariffe e pagamenti. Falso se manca qualcosa: ha già
      reindirizzato al passo da rifare. }
    function Prepara: Boolean;
  protected
    procedure Get; override;
    procedure Post; override;
  end;

implementation

uses
  pspscript, modelbase, ordinemodel;

function TConfermaController.Prepara: Boolean;
var
  Zona: string;
begin
  Result := False;
  FCarrello := TCarrello(Bean('Carrello'));
  Carrelli.Carica(FCarrello, TestoCarrello());
  if FCarrello.Conta = 0 then
  begin
    Redirect('/carrello');
    Exit;
  end;
  FModulo := TPspForm(Bean('Modulo'));
  FModulo.LoadFromSession(CAMPI_CLIENTE, 'ck_');
  Zona := Spedizioni.ZonaDi(FModulo.Value('paese'), FModulo.Value('provincia'));
  if (SessionText('ck_ok') <> '1') or (Zona = '') then
  begin
    Redirect('/checkout');
    Exit;
  end;
  FTariffe := TOpzioni(Bean('Tariffe'));
  Spedizioni.Tariffe(Zona, FCarrello, FTariffe);
  FTariffe.Titolo := NomeZona(Zona);
  FPagamenti := TOpzioni(Bean('Pagamenti'));
  FPagamenti.CaricaPagamenti((Zona = 'IT') or (Zona = 'IT-ISOLE'));
  Result := True;
end;

procedure TConfermaController.Get;
begin
  if not Prepara() then
    Exit;
  if FTariffe.Conta > 0 then
    FTariffe.Scelta := FTariffe.Codice(0);
  FPagamenti.Scelta := 'carta';
  Mostra('Spedizione e pagamento', 'conferma');
end;

procedure TConfermaController.Post;
var
  TariffaScelta: Int;
  Modo, Codice: string;
begin
  if not Prepara() then
    Exit;
  FTariffe.Scelta := Form('sped');
  FPagamenti.Scelta := Form('modo');
  TariffaScelta := FTariffe.Cerca(FTariffe.Scelta);
  Modo := FPagamenti.Scelta;
  if TariffaScelta < 0 then
    FModulo.Reject('sped', 'Scegli come ricevere l’ordine.');
  if (FPagamenti.Cerca(Modo) < 0) or ((Modo = 'contrassegno') and (FTariffe.Scelta = 'ritiro')) then
    FModulo.Reject('modo', 'Scegli un modo di pagamento.');
  if not FModulo.Valid() then
  begin
    Mostra('Spedizione e pagamento', 'conferma');
    Exit;
  end;
  Codice := Ordini.Crea(FCarrello, FModulo, FTariffe.Nome(TariffaScelta), FTariffe.Importo(TariffaScelta), Modo);
  if Codice = '' then
  begin
    LogWarn('ordine non creato: un prodotto del carrello è finito o ne resta meno');
    Flash('avviso', 'Nel frattempo un prodotto del carrello è finito o ne resta meno: controlla le quantità.');
    Redirect('/carrello');
    Exit;
  end;
  { nei registri del server: che cosa è successo, senza i dati di chi compra }
  LogInfo('ordine ' + Codice + ' ricevuto: ' + Modo + ', ' + FTariffe.Scelta);
  { la conferma per posta, dove il server ha la posta configurata: va nella coda dei lavori
    (<job-queue> in context.xml), così chi compra non aspetta il relay, e se il relay non risponde
    si riprova da sé }
  if MailEnabled() then
    SendMailLater(FModulo.Value('email'), 'Bottega: ordine ' + Codice,
      'Grazie ' + FModulo.Value('nome') + ','#10#10'abbiamo ricevuto il tuo ordine ' + Codice + '.'#10 +
      'Totale: ' + Euro(FCarrello.Subtotale + FTariffe.Importo(TariffaScelta) + Supplemento(Modo)) + #10 +
      'Consegna: ' + FTariffe.Nome(TariffaScelta) + #10);
  SetSession('carrello', PspText(''));
  SetSession('ordine', PspText(Codice));
  Redirect('/grazie/' + Codice);
end;

end.
