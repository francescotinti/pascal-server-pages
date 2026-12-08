unit ConfermaController;

{ GET /conferma mostra spedizioni e pagamenti possibili; POST /conferma crea l'ordine.
  Prezzi, giacenze e tariffe si rileggono dalla base: dalla sessione e dal modulo arrivano solo
  le scelte. }

{$mode objfpc}{$H+}

interface

uses
  BaseController, CarrelloModel, ModuloModel, OpzioniModel;

type
  TConfermaController = class(TBottegaController)
  private
    FCarrello: TCarrello;
    FModulo: TModulo;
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
  Variants, ModelBase, OrdineModel;

function TConfermaController.Prepara: Boolean;
var
  Indice: Integer;
  Zona: string;
begin
  Result := False;
  FCarrello := TCarrello(Bean('Carrello'));
  Carrelli.Carica(FCarrello, TestoCarrello);
  if FCarrello.Conta = 0 then
  begin
    Redirect('/carrello');
    Exit;
  end;
  FModulo := TModulo(Bean('Modulo'));
  for Indice := 0 to High(CAMPI_CLIENTE) do
    FModulo.Imposta(CAMPI_CLIENTE[Indice], VarToStr(GetSession('ck_' + CAMPI_CLIENTE[Indice])));
  Zona := Spedizioni.ZonaDi(FModulo.Valore('paese'), FModulo.Valore('provincia'));
  if (VarToStr(GetSession('ck_ok')) <> '1') or (Zona = '') then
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
  if not Prepara then
    Exit;
  if FTariffe.Conta > 0 then
    FTariffe.Scelta := FTariffe.Codice(0);
  FPagamenti.Scelta := 'carta';
  Mostra('Spedizione e pagamento', 'conferma');
end;

procedure TConfermaController.Post;
var
  TariffaScelta: Integer;
  Modo, Codice: string;
begin
  if not Prepara then
    Exit;
  FTariffe.Scelta := Form('sped');
  FPagamenti.Scelta := Form('modo');
  TariffaScelta := FTariffe.Cerca(FTariffe.Scelta);
  Modo := FPagamenti.Scelta;
  if TariffaScelta < 0 then
    FModulo.Sbagliato('sped', 'Scegli come ricevere l’ordine.');
  if (FPagamenti.Cerca(Modo) < 0) or ((Modo = 'contrassegno') and (FTariffe.Scelta = 'ritiro')) then
    FModulo.Sbagliato('modo', 'Scegli un modo di pagamento.');
  if FModulo.Errori > 0 then
  begin
    Mostra('Spedizione e pagamento', 'conferma');
    Exit;
  end;
  Codice := Ordini.Crea(FCarrello, FModulo, FTariffe.Nome(TariffaScelta), FTariffe.Importo(TariffaScelta), Modo);
  if Codice = '' then
  begin
    SetSession('avviso', 'Nel frattempo un prodotto del carrello è finito o ne resta meno: controlla le quantità.');
    Redirect('/carrello');
    Exit;
  end;
  SetSession('carrello', '');
  SetSession('ordine', Codice);
  Redirect('/grazie/' + Codice);
end;

end.
