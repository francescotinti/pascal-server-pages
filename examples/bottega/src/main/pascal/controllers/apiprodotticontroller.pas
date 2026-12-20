{ /api/prodotti — il catalogo come API REST, per un programma e non per un browser: JSON in
  entrata e in uscita, nessuna sessione, nessun token dei moduli (context.xml dichiara questi
  indirizzi api="true").

      GET    /api/prodotti?pagina=2     una pagina dell'elenco
      GET    /api/prodotti/7            un prodotto
      POST   /api/prodotti              ne crea uno (201, con l'indirizzo in Location)
      PUT    /api/prodotti/7            lo riscrive
      DELETE /api/prodotti/7            lo toglie dalla vendita (204): gli ordini fatti lo nominano

  Leggere è libero; scrivere vuole la chiave, che il programma prende dall'ambiente
  (BOTTEGA_API_KEY, almeno 16 caratteri) e chi chiama manda in «Authorization: Bearer …»:
  lo controlla TApiGuard, l'intercettore di questi indirizzi. Senza la chiave nell'ambiente le
  scritture sono spente. }
unit apiprodotticontroller;

interface

uses
  SysUtils, pspbean, prodottodao, categoriadao;

type
  { Ciò che chi chiama decide di un prodotto, e nient'altro: non il numero, non i venduti. }
  TProdottoDati = class(TPspRequestData)
  private
    FNome, FDescrizione, FColore: string;
    FCategoriaId, FPrezzo, FGiacenza, FPesoG: Int;
    FInVendita: Boolean;
  published
    property Nome: string read FNome write FNome;
    property Descrizione: string read FDescrizione write FDescrizione;
    { #rrggbb; se manca, grigio }
    property Colore: string read FColore write FColore;
    property CategoriaId: Int read FCategoriaId write FCategoriaId;
    { in centesimi }
    property Prezzo: Int read FPrezzo write FPrezzo;
    property Giacenza: Int read FGiacenza write FGiacenza;
    property PesoG: Int read FPesoG write FPesoG;
    property InVendita: Boolean read FInVendita write FInVendita;
  end;

  TApiProdottiController = class(TPspController)
  private
    FProdotti: TProdottoDao;
    FCategorie: TCategoriaDao;
    { Vero se i dati vanno bene; altrimenti ha già risposto 422 col motivo. }
    function Validi(Dati: TProdottoDati): Boolean;
    { Vero se la richiesta porta la chiave: vede anche i prodotti fuori vendita. }
    function HaLaChiave: Boolean;
    procedure Manca(Id: Int);
  published
    { li riceve dal file del sito, per tipo }
    property Prodotti: TProdottoDao read FProdotti write FProdotti;
    property Categorie: TCategoriaDao read FCategorie write FCategorie;
    procedure Elenco(Pagina: Int);
    procedure Scheda(Id: Int);
    procedure Crea(Dati: TProdottoDati);
    procedure Cambia(Id: Int; Dati: TProdottoDati);
    procedure Togli(Id: Int);
  end;

  { Attorno a /api/prodotti: chi scrive porta la chiave. }
  TApiGuard = class(TPspInterceptor)
  public
    function Before(Controller: TPspController): Boolean; override;
  end;

{ La chiave delle scritture, dall'ambiente; '' se manca o è troppo corta (allora sono spente). }
function ChiaveApi: string;

implementation

uses
  psputil, pspjson, prodottomodel, categoriamodel, elencomodel;

const
  PER_PAGINA = 20;
  CHIAVE_MINIMA = 16;

function ChiaveApi: string;
begin
  Result := GetEnvironmentVariable('BOTTEGA_API_KEY');
  if Length(Result) < CHIAVE_MINIMA then
    Result := '';
end;

function TApiGuard.Before(Controller: TPspController): Boolean;
var
  Metodo: string;
begin
  Metodo := ServerVariable('REQUEST_METHOD');
  if (Metodo = 'GET') or (Metodo = 'HEAD') then
    Exit(True);
  if ChiaveApi() = '' then
  begin
    Fail(503, 'Le scritture sono spente: il programma è partito senza BOTTEGA_API_KEY (almeno '
      + IntToStr(CHIAVE_MINIMA) + ' caratteri).');
    Exit(False);
  end;
  Result := SecretMatches(BearerToken(), ChiaveApi());
  if not Result then
    Unauthorized('Per scrivere serve la chiave: Authorization: Bearer …');
end;

function TApiProdottiController.HaLaChiave: Boolean;
begin
  Result := SecretMatches(BearerToken(), ChiaveApi());
end;

procedure TApiProdottiController.Manca(Id: Int);
begin
  Fail(404, 'Nessun prodotto col numero ' + IntToStr(Id) + '.');
end;

function TApiProdottiController.Validi(Dati: TProdottoDati): Boolean;
var
  Categoria: TCategoria;
  Posizione: Int;
  Colore: string;
begin
  Result := False;
  Dati.Nome := Trim(Dati.Nome);
  if Dati.Nome = '' then
  begin
    Unprocessable('Manca il nome.');
    Exit;
  end;
  if Dati.Prezzo <= 0 then
  begin
    Unprocessable('Il prezzo è in centesimi, maggiore di zero.');
    Exit;
  end;
  if (Dati.Giacenza < 0) or (Dati.PesoG < 0) then
  begin
    Unprocessable('Giacenza e peso non sono negativi.');
    Exit;
  end;
  Categoria := TCategoria.Create();
  if not Categorie.Trova(Dati.CategoriaId, Categoria) then
  begin
    Unprocessable('La categoria ' + IntToStr(Dati.CategoriaId) + ' non esiste.');
    Exit;
  end;
  Colore := LowerCase(Dati.Colore);
  if Colore = '' then
    Colore := '#888888';
  if (Length(Colore) <> 7) or (Colore[0] <> 35) then
  begin
    Unprocessable('Il colore si scrive #rrggbb.');
    Exit;
  end;
  for Posizione := 1 to 6 do
    if not (((Colore[Posizione] >= 48) and (Colore[Posizione] <= 57)) or ((Colore[Posizione] >= 97) and (Colore[Posizione] <= 102))) then
    begin
      Unprocessable('Il colore si scrive #rrggbb.');
      Exit;
    end;
  Dati.Colore := Colore;
  Result := True;
end;

procedure TApiProdottiController.Elenco(Pagina: Int);
var
  Trovati: TElenco;
  Lista: TPspJsonArray;
  Indice, Numero: Int;
  Tutti: Boolean;
begin
  Numero := Pagina;
  if Numero < 1 then
    Numero := 1;
  Tutti := HaLaChiave();
  Trovati := TElenco.Create();
  Prodotti.Listino('nome', False, (Numero - 1) * PER_PAGINA, PER_PAGINA, Trovati, Tutti);
  Lista := TPspJsonArray.Create();
  for Indice := 0 to Trovati.Conta - 1 do
    Lista.AddBean(Trovati.Voce(Indice));
  Json(PspJsonPage(Lista, Numero, PER_PAGINA, Prodotti.Quanti(Tutti)));
end;

procedure TApiProdottiController.Scheda(Id: Int);
var
  Trovato: TProdotto;
begin
  Trovato := Prodotti.PerAmministrazione(Id);
  { un prodotto fuori vendita lo vede solo chi ha la chiave }
  if (Trovato = nil) or (not Trovato.InVendita and not HaLaChiave()) then
    Manca(Id)
  else
    Json(PspJsonOf(Trovato));
end;

procedure TApiProdottiController.Crea(Dati: TProdottoDati);
var
  Id: Int;
begin
  if not Validi(Dati) then
    Exit;
  { nasce fuori vendita, come dall'area riservata; in vendita se chi chiama lo chiede }
  Id := Prodotti.Crea(Dati.Nome, Dati.Descrizione, PspUrlSlug(Dati.Nome), Dati.Colore, Dati.CategoriaId, Dati.Prezzo,
    Dati.Giacenza, Dati.PesoG);
  if Dati.InVendita then
    Prodotti.Aggiorna(Id, Dati.Nome, Dati.Descrizione, Dati.Colore, Dati.CategoriaId, Dati.Prezzo, Dati.Giacenza,
      Dati.PesoG, True);
  Created('/api/prodotti/' + IntToStr(Id));
  Json(PspJsonOf(Prodotti.PerAmministrazione(Id)));
end;

procedure TApiProdottiController.Cambia(Id: Int; Dati: TProdottoDati);
begin
  if Prodotti.PerAmministrazione(Id) = nil then
  begin
    Manca(Id);
    Exit;
  end;
  if not Validi(Dati) then
    Exit;
  Prodotti.Aggiorna(Id, Dati.Nome, Dati.Descrizione, Dati.Colore, Dati.CategoriaId, Dati.Prezzo, Dati.Giacenza,
    Dati.PesoG, Dati.InVendita);
  Json(PspJsonOf(Prodotti.PerAmministrazione(Id)));
end;

procedure TApiProdottiController.Togli(Id: Int);
var
  Trovato: TProdotto;
begin
  Trovato := Prodotti.PerAmministrazione(Id);
  if Trovato = nil then
  begin
    Manca(Id);
    Exit;
  end;
  Prodotti.Aggiorna(Trovato.Id, Trovato.Nome, Trovato.Descrizione, Trovato.Colore, Trovato.CategoriaId, Trovato.Prezzo,
    Trovato.Giacenza, Trovato.PesoG, False);
  NoContent();
end;

end.
