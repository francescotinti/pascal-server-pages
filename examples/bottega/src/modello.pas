unit modello;

{ La bottega, «Model 2»: qui stanno i dati e gli oggetti che le pagine mostrano.

  Tre strati, come in un'applicazione Spring con le JSP:
    modello.pas      gli oggetti (i «bean») e le funzioni che li riempiono dalla base di dati;
    controllori.pas  un controller per indirizzo: legge la richiesta, usa questo modello,
                     sceglie la vista;
    www/_viste       le pagine: mostrano gli oggetti, non interrogano la base e non decidono.

  Gli oggetti espongono alle pagine le proprietà published e i metodi dichiarati nella loro
  interfaccia ($M+). I prezzi sono interi in centesimi, IVA inclusa. }

{$mode objfpc}{$H+}

interface

uses
  SysUtils, Classes, Contnrs, pspbean, pspdb;

const
  BASE = 'bottega';
  IVA = 22;
  PER_PAGINA = 9;
  CONTRASSEGNO_CENT = 390;

type
  TProdotto = class(TPspBean)
  private
    FId, FPrezzo, FOra, FGiacenza, FPesoG, FVenduti: Integer;
    FNome, FDescrizione, FIndirizzo, FCategoria, FCategoriaSlug, FOffertaFinoAl: string;
    function GetInOfferta: Boolean;
  published
    property Id: Integer read FId;
    property Nome: string read FNome;
    property Descrizione: string read FDescrizione;
    { prezzo di listino e prezzo in vigore oggi (più basso se c'è un'offerta) }
    property Prezzo: Integer read FPrezzo;
    property Ora: Integer read FOra;
    property InOfferta: Boolean read GetInOfferta;
    property OffertaFinoAl: string read FOffertaFinoAl;
    property Giacenza: Integer read FGiacenza;
    property PesoG: Integer read FPesoG;
    property Venduti: Integer read FVenduti;
    { indirizzo ufficiale della pagina del prodotto, dalla radice: giardino/cesoie-da-potatura }
    property Indirizzo: string read FIndirizzo;
    property Categoria: string read FCategoria;
    property CategoriaSlug: string read FCategoriaSlug;
  end;

  TCategoria = class(TPspBean)
  private
    FId: Integer;
    FSlug, FNome, FDescrizione: string;
  published
    property Id: Integer read FId;
    property Slug: string read FSlug;
    property Nome: string read FNome;
    property Descrizione: string read FDescrizione;
  end;

  {$M+}
  IElenco = interface
    ['{0C1E6B8A-1B0E-4B56-9C55-6B0D3B1F0A01}']
    function Voce(I: Integer): TProdotto;
    function Paginazione(const Indirizzo: string): string;
  end;
  {$M-}

  { Un elenco di prodotti, con ciò che serve a mostrarlo a pagine. È il componente riusabile del
    sito: Paginazione produce i collegamenti «indietro, 1 2 3, avanti», come farebbe una
    libreria di tag. }
  TElenco = class(TPspBean, IElenco)
  private
    FVoci: TObjectList;
    FTitolo, FIndirizzo, FDescrizione, FOrdine: string;
    FTotale, FPagina, FPagine: Integer;
    function GetConta: Integer;
  public
    constructor Create; override;
    destructor Destroy; override;
    procedure Aggiungi(P: TProdotto);
    procedure Pagine_(Totale, Pagina: Integer);
  published
    function Voce(I: Integer): TProdotto;
    function Paginazione(const Indirizzo: string): string;
    property Conta: Integer read GetConta;
    property Titolo: string read FTitolo write FTitolo;
    property Descrizione: string read FDescrizione write FDescrizione;
    { l'indirizzo dell'elenco, senza parametri, e l'ordinamento in vigore }
    property Indirizzo: string read FIndirizzo write FIndirizzo;
    property Ordine: string read FOrdine write FOrdine;
    property Totale: Integer read FTotale;
    property Pagina: Integer read FPagina;
    property Pagine: Integer read FPagine;
  end;

  {$M+}
  ISito = interface
    ['{0C1E6B8A-1B0E-4B56-9C55-6B0D3B1F0A02}']
    function Categoria(I: Integer): TCategoria;
  end;

  IHome = interface
    ['{0C1E6B8A-1B0E-4B56-9C55-6B0D3B1F0A03}']
    function Arrivi: TElenco;
    function Offerte: TElenco;
    function Classifica(I: Integer): TElenco;
  end;

  IScheda = interface
    ['{0C1E6B8A-1B0E-4B56-9C55-6B0D3B1F0A04}']
    function Prodotto: TProdotto;
    function DatoNome(I: Integer): string;
    function DatoValore(I: Integer): string;
  end;
  {$M-}

  { Ciò che serve a ogni pagina: titolo, menu delle categorie, pezzi nel carrello, token dei
    moduli. Lo riempie il controller di base. }
  TSito = class(TPspBean, ISito)
  private
    FCategorie: TObjectList;
    FTitolo, FCanonico, FToken, FAvviso: string;
    FCarrelloPezzi: Integer;
    function GetCategorie: Integer;
  public
    constructor Create; override;
    destructor Destroy; override;
    function TrovaCategoria(const Slug: string): TCategoria;
    property Lista: TObjectList read FCategorie;
  published
    function Categoria(I: Integer): TCategoria;
    property Categorie: Integer read GetCategorie;
    property Titolo: string read FTitolo write FTitolo;
    property Canonico: string read FCanonico write FCanonico;
    property Token: string read FToken write FToken;
    property Avviso: string read FAvviso write FAvviso;
    property CarrelloPezzi: Integer read FCarrelloPezzi write FCarrelloPezzi;
  end;

  THome = class(TPspBean, IHome)
  private
    FArrivi, FOfferte: TElenco;
    FClassifiche: TObjectList;
    function GetClassifiche: Integer;
  public
    constructor Create; override;
    destructor Destroy; override;
    function NuovaClassifica: TElenco;
  published
    function Arrivi: TElenco;
    function Offerte: TElenco;
    function Classifica(I: Integer): TElenco;
    property Classifiche: Integer read GetClassifiche;
  end;

  TScheda = class(TPspBean, IScheda)
  private
    FProdotto: TProdotto;
    FDati: TStringList;
    FFoto: Integer;
    function GetDati: Integer;
  public
    constructor Create; override;
    destructor Destroy; override;
    procedure Imposta(P: TProdotto);
    property Dati_: TStringList read FDati;
  published
    function Prodotto: TProdotto;
    function DatoNome(I: Integer): string;
    function DatoValore(I: Integer): string;
    property Dati: Integer read GetDati;
    property Foto: Integer read FFoto write FFoto;
  end;

  TRiga = class(TPspBean)
  private
    FId, FQuanti, FPrezzo, FGiacenza: Integer;
    FNome, FIndirizzo: string;
    function GetImporto: Integer;
  published
    property Id: Integer read FId;
    property Nome: string read FNome;
    property Indirizzo: string read FIndirizzo;
    property Quanti: Integer read FQuanti;
    property Prezzo: Integer read FPrezzo;
    property Giacenza: Integer read FGiacenza;
    property Importo: Integer read GetImporto;
  end;

  {$M+}
  ICarrello = interface
    ['{0C1E6B8A-1B0E-4B56-9C55-6B0D3B1F0A05}']
    function Riga(I: Integer): TRiga;
  end;

  IOpzioni = interface
    ['{0C1E6B8A-1B0E-4B56-9C55-6B0D3B1F0A06}']
    function Codice(I: Integer): string;
    function Nome(I: Integer): string;
    function Nota(I: Integer): string;
    function Importo(I: Integer): Integer;
  end;

  IModulo = interface
    ['{0C1E6B8A-1B0E-4B56-9C55-6B0D3B1F0A07}']
    function Valore(const Campo: string): string;
    function Errore(const Campo: string): string;
  end;
  {$M-}

  { Il carrello del visitatore con prezzi e giacenze riletti dalla base: nella sessione stanno
    solo numeri di prodotto e quantità ("3=1;17=2;"). }
  TCarrello = class(TPspBean, ICarrello)
  private
    FRighe: TObjectList;
    FSubtotale, FPesoG, FSogliaGratis: Integer;
    function GetConta: Integer;
    function GetPezzi: Integer;
    function GetPesoChili: string;
    function GetSpedizioneGratis: Boolean;
    function GetMancaAllaGratuita: Integer;
    function GetImponibile: Integer;
    function GetImposta: Integer;
  public
    constructor Create; override;
    destructor Destroy; override;
    { Rilegge dalla base le righe scritte in Testo; i prodotti spariti si saltano. }
    procedure Carica(const Testo: string);
  published
    function Riga(I: Integer): TRiga;
    property Conta: Integer read GetConta;
    property Pezzi: Integer read GetPezzi;
    property Subtotale: Integer read FSubtotale;
    property Imponibile: Integer read GetImponibile;
    property Imposta: Integer read GetImposta;
    property PesoG: Integer read FPesoG;
    { il peso del pacco in chili, con la virgola: 1,9 }
    property PesoChili: string read GetPesoChili;
    { la spesa oltre la quale il corriere in Italia è gratuito (0 = mai) e quanto manca }
    property SogliaGratis: Integer read FSogliaGratis;
    property SpedizioneGratis: Boolean read GetSpedizioneGratis;
    property MancaAllaGratuita: Integer read GetMancaAllaGratuita;
  end;

  { Un elenco di scelte per un modulo: paesi, tariffe di spedizione, modi di pagamento. }
  TOpzioni = class(TPspBean, IOpzioni)
  private
    FCodici, FNomi, FNote: TStringList;
    FImporti: array of Integer;
    FScelta, FTitolo: string;
    function GetConta: Integer;
  public
    constructor Create; override;
    destructor Destroy; override;
    procedure Aggiungi(const ACodice, ANome, ANota: string; AImporto: Integer);
    function Cerca(const ACodice: string): Integer;
  published
    function Codice(I: Integer): string;
    function Nome(I: Integer): string;
    function Nota(I: Integer): string;
    function Importo(I: Integer): Integer;
    property Conta: Integer read GetConta;
    property Scelta: string read FScelta write FScelta;
    property Titolo: string read FTitolo write FTitolo;
  end;

  { I campi di un modulo con i loro errori: il controller li controlla, la pagina li rimostra. }
  TModulo = class(TPspBean, IModulo)
  private
    FValori, FErrori: TStringList;
    function GetErrori: Integer;
  public
    constructor Create; override;
    destructor Destroy; override;
    procedure Imposta(const Campo, AValore: string);
    procedure Sbagliato(const Campo, Messaggio: string);
  published
    function Valore(const Campo: string): string;
    function Errore(const Campo: string): string;
    property Errori: Integer read GetErrori;
  end;

  {$M+}
  IOrdine = interface
    ['{0C1E6B8A-1B0E-4B56-9C55-6B0D3B1F0A08}']
    function RigaNome(I: Integer): string;
    function RigaQuanti(I: Integer): Integer;
    function RigaImporto(I: Integer): Integer;
  end;
  {$M-}

  { Un ordine concluso, per la pagina di ringraziamento. }
  TOrdine = class(TPspBean, IOrdine)
  private
    FCodice, FStato, FDestinatario, FRecapito, FEmail, FSpedizione, FPagamento: string;
    FSpedizioneCent, FSupplementoCent, FMerceCent, FTotaleCent: Integer;
    FNomi: TStringList;
    FQuanti, FImporti: array of Integer;
    function GetRighe: Integer;
  public
    constructor Create; override;
    destructor Destroy; override;
    function Carica(const ACodice: string): Boolean;
  published
    function RigaNome(I: Integer): string;
    function RigaQuanti(I: Integer): Integer;
    function RigaImporto(I: Integer): Integer;
    property Righe: Integer read GetRighe;
    property Codice: string read FCodice;
    property Stato: string read FStato;
    property Destinatario: string read FDestinatario;
    property Recapito: string read FRecapito;
    property Email: string read FEmail;
    property Spedizione: string read FSpedizione;
    property Pagamento: string read FPagamento;
    property SpedizioneCent: Integer read FSpedizioneCent;
    property SupplementoCent: Integer read FSupplementoCent;
    property MerceCent: Integer read FMerceCent;
    property TotaleCent: Integer read FTotaleCent;
  end;

{ ---------- il catalogo: funzioni che riempiono gli oggetti dalla base ---------- }

function Oggi: string;
procedure CaricaCategorie(Db: TPspDbSession; Sito: TSito);
procedure UltimiArrivi(Db: TPspDbSession; Elenco: TElenco; Quanti: Integer);
procedure OfferteDelMese(Db: TPspDbSession; Elenco: TElenco; Quanti: Integer);
procedure PiuVenduti(Db: TPspDbSession; Categoria: Integer; Elenco: TElenco; Quanti: Integer);
{ Ordine è una delle parole ammesse (novita, prezzo, prezzo-giu, nome): ogni altra vale novita. }
procedure ProdottiDiCategoria(Db: TPspDbSession; Categoria: Integer; var Ordine: string; Pagina: Integer; Elenco: TElenco);
{ Il prodotto col numero Id, oppure con quello slug (e, se data, in quella categoria); nil se non
  c'è. L'oggetto è di chi chiama. }
function TrovaProdotto(Db: TPspDbSession; Id: Integer; const Slug, CategoriaSlug: string): TProdotto;
procedure CaricaDati(Db: TPspDbSession; Scheda: TScheda);

{ ---------- il carrello nella sessione ---------- }

function CarrelloQuanti(const Testo: string; Id: Integer): Integer;
{ Quanti = 0 toglie il prodotto. }
function CarrelloImposta(const Testo: string; Id, Quanti: Integer): string;
function CarrelloPezzi(const Testo: string): Integer;

{ ---------- spedizione e ordine ---------- }

{ '' se il paese non è servito. }
function ZonaDi(Db: TPspDbSession; const Paese, Provincia: string): string;
procedure CaricaPaesi(Db: TPspDbSession; Paesi: TOpzioni);
{ Le tariffe della zona col costo già calcolato per questo carrello. }
procedure CaricaTariffe(Db: TPspDbSession; const Zona: string; Carrello: TCarrello; Tariffe: TOpzioni);
{ Crea l'ordine in una transazione, scalando le giacenze solo se bastano. Restituisce il codice
  dell'ordine, oppure '' se nel frattempo un prodotto è finito (nulla è stato scritto). }
function CreaOrdine(Db: TPspDbSession; Carrello: TCarrello; Dati: TModulo; const Spedizione: string;
  SpedizioneCent: Integer; const Modo: string): string;

procedure RegistraModello;

implementation

const
  PREZZO_ORA = 'case when p.prezzo_offerta is not null and :oggi between p.offerta_dal and p.offerta_al then p.prezzo_offerta else p.prezzo end';
  { le colonne che LeggiProdotto si aspetta }
  SELEZIONE = 'select p.id, p.nome, p.descrizione, p.prezzo, p.peso_g, p.giacenza, p.indirizzo, p.offerta_al, ' +
    'c.nome as cat, c.slug as catslug, ' + PREZZO_ORA + ' as ora ';
  DA_PRODOTTI = 'from prodotti p join categorie c on c.id = p.categoria_id ';
  ISOLE = ' AG CL CT EN ME PA RG SR TP CA NU OR SS SU ';

function Oggi: string;
begin
  Result := FormatDateTime('yyyy-mm-dd', Now);
end;

function Html(const S: string): string;
begin
  Result := StringReplace(S, '&', '&amp;', [rfReplaceAll]);
  Result := StringReplace(Result, '<', '&lt;', [rfReplaceAll]);
  Result := StringReplace(Result, '>', '&gt;', [rfReplaceAll]);
  Result := StringReplace(Result, '"', '&quot;', [rfReplaceAll]);
end;

{ La riga corrente di una select fatta con SELEZIONE. }
function LeggiProdotto(Db: TPspDbSession): TProdotto;
begin
  Result := TProdotto.Create;
  Result.FId := Db.FieldInt('id');
  Result.FNome := Db.Field('nome');
  Result.FDescrizione := Db.Field('descrizione');
  Result.FPrezzo := Db.FieldInt('prezzo');
  Result.FOra := Db.FieldInt('ora');
  Result.FGiacenza := Db.FieldInt('giacenza');
  Result.FPesoG := Db.FieldInt('peso_g');
  Result.FIndirizzo := Db.Field('indirizzo');
  if Result.FIndirizzo = '' then
    Result.FIndirizzo := 'prodotto/' + IntToStr(Result.FId);
  Result.FOffertaFinoAl := Db.Field('offerta_al');
  Result.FCategoria := Db.Field('cat');
  Result.FCategoriaSlug := Db.Field('catslug');
end;

procedure Raccogli(Db: TPspDbSession; Elenco: TElenco; ConVenduti: Boolean);
var
  P: TProdotto;
begin
  while not Db.EOF do
  begin
    P := LeggiProdotto(Db);
    if ConVenduti then
      P.FVenduti := Db.FieldInt('venduti');
    Elenco.Aggiungi(P);
    Db.Next;
  end;
end;

{ ---------- oggetti ---------- }

function TProdotto.GetInOfferta: Boolean;
begin
  Result := FOra < FPrezzo;
end;

constructor TElenco.Create;
begin
  inherited;
  FVoci := TObjectList.Create(True);
  FPagina := 1;
  FPagine := 1;
end;

destructor TElenco.Destroy;
begin
  FVoci.Free;
  inherited;
end;

procedure TElenco.Aggiungi(P: TProdotto);
begin
  FVoci.Add(P);
end;

procedure TElenco.Pagine_(Totale, Pagina: Integer);
begin
  FTotale := Totale;
  FPagine := (Totale + PER_PAGINA - 1) div PER_PAGINA;
  if FPagine < 1 then
    FPagine := 1;
  FPagina := Pagina;
  if FPagina < 1 then
    FPagina := 1;
  if FPagina > FPagine then
    FPagina := FPagine;
end;

function TElenco.GetConta: Integer;
begin
  Result := FVoci.Count;
end;

function TElenco.Voce(I: Integer): TProdotto;
begin
  if (I < 0) or (I >= FVoci.Count) then
    raise Exception.CreateFmt('Elenco.Voce: nessuna voce %d', [I]);
  Result := TProdotto(FVoci[I]);
end;

{ Indirizzo è quello dell'elenco, già con i suoi parametri; qui si aggiunge solo la pagina. }
function TElenco.Paginazione(const Indirizzo: string): string;
var
  I: Integer;
  Con: string;

  function Verso(P: Integer): string;
  begin
    Result := Html(Indirizzo + Con + 'p=' + IntToStr(P));
  end;

begin
  if Pos('?', Indirizzo) > 0 then
    Con := '&'
  else
    Con := '?';
  Result := '<nav class="pagine" aria-label="Pagine">';
  if FPagina > 1 then
    Result := Result + '<a class="bottone" rel="prev" href="' + Verso(FPagina - 1) + '">← Indietro</a> '
  else
    Result := Result + '<span class="bottone spento">← Indietro</span> ';
  for I := 1 to FPagine do
    if I = FPagina then
      Result := Result + '<a class="qui" aria-current="page" href="' + Verso(I) + '">' + IntToStr(I) + '</a> '
    else
      Result := Result + '<a href="' + Verso(I) + '">' + IntToStr(I) + '</a> ';
  if FPagina < FPagine then
    Result := Result + '<a class="bottone" rel="next" href="' + Verso(FPagina + 1) + '">Avanti →</a>'
  else
    Result := Result + '<span class="bottone spento">Avanti →</span>';
  Result := Result + ' <span class="nota">Pagina ' + IntToStr(FPagina) + ' di ' + IntToStr(FPagine) + '</span></nav>';
end;

constructor TSito.Create;
begin
  inherited;
  FCategorie := TObjectList.Create(True);
end;

destructor TSito.Destroy;
begin
  FCategorie.Free;
  inherited;
end;

function TSito.GetCategorie: Integer;
begin
  Result := FCategorie.Count;
end;

function TSito.Categoria(I: Integer): TCategoria;
begin
  if (I < 0) or (I >= FCategorie.Count) then
    raise Exception.CreateFmt('Sito.Categoria: nessuna categoria %d', [I]);
  Result := TCategoria(FCategorie[I]);
end;

function TSito.TrovaCategoria(const Slug: string): TCategoria;
var
  I: Integer;
begin
  Result := nil;
  for I := 0 to FCategorie.Count - 1 do
    if TCategoria(FCategorie[I]).Slug = Slug then
      Result := TCategoria(FCategorie[I]);
end;

constructor THome.Create;
begin
  inherited;
  FArrivi := TElenco.Create;
  FOfferte := TElenco.Create;
  FClassifiche := TObjectList.Create(True);
end;

destructor THome.Destroy;
begin
  FArrivi.Free;
  FOfferte.Free;
  FClassifiche.Free;
  inherited;
end;

function THome.NuovaClassifica: TElenco;
begin
  Result := TElenco.Create;
  FClassifiche.Add(Result);
end;

function THome.GetClassifiche: Integer;
begin
  Result := FClassifiche.Count;
end;

function THome.Arrivi: TElenco;
begin
  Result := FArrivi;
end;

function THome.Offerte: TElenco;
begin
  Result := FOfferte;
end;

function THome.Classifica(I: Integer): TElenco;
begin
  if (I < 0) or (I >= FClassifiche.Count) then
    raise Exception.CreateFmt('Home.Classifica: nessuna classifica %d', [I]);
  Result := TElenco(FClassifiche[I]);
end;

constructor TScheda.Create;
begin
  inherited;
  FDati := TStringList.Create;
  FFoto := 1;
end;

destructor TScheda.Destroy;
begin
  FDati.Free;
  FProdotto.Free;
  inherited;
end;

procedure TScheda.Imposta(P: TProdotto);
begin
  FProdotto.Free;
  FProdotto := P;
end;

function TScheda.Prodotto: TProdotto;
begin
  if FProdotto = nil then
    raise Exception.Create('Scheda.Prodotto: nessun prodotto (la pagina va mostrata da un controller)');
  Result := FProdotto;
end;

function TScheda.GetDati: Integer;
begin
  Result := FDati.Count;
end;

function TScheda.DatoNome(I: Integer): string;
begin
  Result := FDati.Names[I];
end;

function TScheda.DatoValore(I: Integer): string;
begin
  Result := FDati.ValueFromIndex[I];
end;

function TRiga.GetImporto: Integer;
begin
  Result := FQuanti * FPrezzo;
end;

constructor TCarrello.Create;
begin
  inherited;
  FRighe := TObjectList.Create(True);
end;

destructor TCarrello.Destroy;
begin
  FRighe.Free;
  inherited;
end;

function TCarrello.GetConta: Integer;
begin
  Result := FRighe.Count;
end;

function TCarrello.GetPezzi: Integer;
var
  I: Integer;
begin
  Result := 0;
  for I := 0 to FRighe.Count - 1 do
    Inc(Result, TRiga(FRighe[I]).Quanti);
end;

{ L'IVA è già nei prezzi: la si scorpora per mostrarla. }
function TCarrello.GetImponibile: Integer;
begin
  Result := Round(FSubtotale * 100 / (100 + IVA));
end;

function TCarrello.GetImposta: Integer;
begin
  Result := FSubtotale - GetImponibile;
end;

function TCarrello.GetPesoChili: string;
var
  Etti: Integer;
begin
  Etti := (FPesoG + 50) div 100;
  Result := IntToStr(Etti div 10) + ',' + IntToStr(Etti mod 10);
end;

function TCarrello.GetSpedizioneGratis: Boolean;
begin
  Result := (FSogliaGratis > 0) and (FSubtotale >= FSogliaGratis);
end;

function TCarrello.GetMancaAllaGratuita: Integer;
begin
  if (FSogliaGratis > 0) and (FSubtotale < FSogliaGratis) then
    Result := FSogliaGratis - FSubtotale
  else
    Result := 0;
end;

function TCarrello.Riga(I: Integer): TRiga;
begin
  if (I < 0) or (I >= FRighe.Count) then
    raise Exception.CreateFmt('Carrello.Riga: nessuna riga %d', [I]);
  Result := TRiga(FRighe[I]);
end;

procedure TCarrello.Carica(const Testo: string);
var
  Parti: TStringList;
  I, Id, Q: Integer;
  R: TRiga;
begin
  FRighe.Clear;
  FSubtotale := 0;
  FPesoG := 0;
  Parti := TStringList.Create;
  try
    Parti.Delimiter := ';';
    Parti.StrictDelimiter := True;
    Parti.DelimitedText := Testo;
    for I := 0 to Parti.Count - 1 do
    begin
      Id := StrToIntDef(Parti.Names[I], 0);
      Q := StrToIntDef(Parti.ValueFromIndex[I], 0);
      if (Id <= 0) or (Q <= 0) then
        Continue;
      Db.Prepare(BASE, 'select p.nome, p.indirizzo, p.peso_g, p.giacenza, ' + PREZZO_ORA + ' as ora from prodotti p where p.id = :id');
      Db.Param('oggi', Oggi);
      Db.Param('id', Id);
      if Db.EOF then
        Continue;
      R := TRiga.Create;
      R.FId := Id;
      R.FQuanti := Q;
      R.FNome := Db.Field('nome');
      R.FIndirizzo := Db.Field('indirizzo');
      if R.FIndirizzo = '' then
        R.FIndirizzo := 'prodotto/' + IntToStr(Id);
      R.FPrezzo := Db.FieldInt('ora');
      R.FGiacenza := Db.FieldInt('giacenza');
      FRighe.Add(R);
      Inc(FSubtotale, Q * R.FPrezzo);
      Inc(FPesoG, Q * Db.FieldInt('peso_g'));
    end;
  finally
    Parti.Free;
  end;
  FSogliaGratis := 0;
  Db.Prepare(BASE, 'select gratis_da_cent from tariffe where zona = :z and codice = :c');
  Db.Param('z', 'IT');
  Db.Param('c', 'standard');
  if not Db.EOF then
    FSogliaGratis := Db.FieldInt('gratis_da_cent');
end;

constructor TOpzioni.Create;
begin
  inherited;
  FCodici := TStringList.Create;
  FNomi := TStringList.Create;
  FNote := TStringList.Create;
end;

destructor TOpzioni.Destroy;
begin
  FCodici.Free;
  FNomi.Free;
  FNote.Free;
  inherited;
end;

procedure TOpzioni.Aggiungi(const ACodice, ANome, ANota: string; AImporto: Integer);
begin
  FCodici.Add(ACodice);
  FNomi.Add(ANome);
  FNote.Add(ANota);
  SetLength(FImporti, FCodici.Count);
  FImporti[FCodici.Count - 1] := AImporto;
end;

function TOpzioni.Cerca(const ACodice: string): Integer;
begin
  if ACodice = '' then
    Result := -1
  else
    Result := FCodici.IndexOf(ACodice);
end;

function TOpzioni.GetConta: Integer;
begin
  Result := FCodici.Count;
end;

function TOpzioni.Codice(I: Integer): string;
begin
  Result := FCodici[I];
end;

function TOpzioni.Nome(I: Integer): string;
begin
  Result := FNomi[I];
end;

function TOpzioni.Nota(I: Integer): string;
begin
  Result := FNote[I];
end;

function TOpzioni.Importo(I: Integer): Integer;
begin
  Result := FImporti[I];
end;

constructor TModulo.Create;
begin
  inherited;
  FValori := TStringList.Create;
  FErrori := TStringList.Create;
end;

destructor TModulo.Destroy;
begin
  FValori.Free;
  FErrori.Free;
  inherited;
end;

procedure TModulo.Imposta(const Campo, AValore: string);
var
  I: Integer;
begin
  { non Values[]: un valore vuoto toglierebbe la voce, e un a capo nel valore la spezzerebbe }
  I := FValori.IndexOfName(Campo);
  if I >= 0 then
    FValori.Delete(I);
  FValori.Add(Campo + '=' + AValore);
end;

procedure TModulo.Sbagliato(const Campo, Messaggio: string);
begin
  if FErrori.IndexOfName(Campo) < 0 then
    FErrori.Add(Campo + '=' + Messaggio);
end;

function TModulo.Valore(const Campo: string): string;
var
  I: Integer;
begin
  I := FValori.IndexOfName(Campo);
  if I >= 0 then
    Result := FValori.ValueFromIndex[I]
  else
    Result := '';
end;

function TModulo.Errore(const Campo: string): string;
begin
  Result := FErrori.Values[Campo];
end;

function TModulo.GetErrori: Integer;
begin
  Result := FErrori.Count;
end;

constructor TOrdine.Create;
begin
  inherited;
  FNomi := TStringList.Create;
end;

destructor TOrdine.Destroy;
begin
  FNomi.Free;
  inherited;
end;

function TOrdine.GetRighe: Integer;
begin
  Result := FNomi.Count;
end;

function TOrdine.RigaNome(I: Integer): string;
begin
  Result := FNomi[I];
end;

function TOrdine.RigaQuanti(I: Integer): Integer;
begin
  Result := FQuanti[I];
end;

function TOrdine.RigaImporto(I: Integer): Integer;
begin
  Result := FImporti[I];
end;

function TOrdine.Carica(const ACodice: string): Boolean;
var
  Id, N: Integer;
begin
  Db.Prepare(BASE, 'select o.*, coalesce(p.nome, o.paese) as paese_nome from ordini o left join paesi p on p.codice = o.paese where o.codice = :c');
  Db.Param('c', ACodice);
  Result := not Db.EOF;
  if not Result then
    Exit;
  Id := Db.FieldInt('id');
  FCodice := Db.Field('codice');
  FStato := Db.Field('stato');
  FDestinatario := Db.Field('nome') + ' ' + Db.Field('cognome');
  FRecapito := Db.Field('indirizzo') + ', ' + Db.Field('cap') + ' ' + Db.Field('citta');
  if Db.Field('provincia') <> '' then
    FRecapito := FRecapito + ' (' + Db.Field('provincia') + ')';
  FRecapito := FRecapito + ', ' + Db.Field('paese_nome');
  FEmail := Db.Field('email');
  FSpedizione := Db.Field('spedizione');
  FPagamento := Db.Field('pagamento');
  FSpedizioneCent := Db.FieldInt('spedizione_cent');
  FSupplementoCent := Db.FieldInt('supplemento_cent');
  FMerceCent := Db.FieldInt('merce_cent');
  FTotaleCent := Db.FieldInt('totale_cent');
  FNomi.Clear;
  N := 0;
  Db.Prepare(BASE, 'select nome, quanti, prezzo_cent from ordini_righe where ordine_id = :o order by id');
  Db.Param('o', Id);
  while not Db.EOF do
  begin
    FNomi.Add(Db.Field('nome'));
    Inc(N);
    SetLength(FQuanti, N);
    SetLength(FImporti, N);
    FQuanti[N - 1] := Db.FieldInt('quanti');
    FImporti[N - 1] := Db.FieldInt('quanti') * Db.FieldInt('prezzo_cent');
    Db.Next;
  end;
end;

{ ---------- catalogo ---------- }

procedure CaricaCategorie(Db: TPspDbSession; Sito: TSito);
var
  C: TCategoria;
begin
  Sito.Lista.Clear;
  Db.Prepare(BASE, 'select id, slug, nome, descrizione from categorie order by ordine');
  while not Db.EOF do
  begin
    C := TCategoria.Create;
    C.FId := Db.FieldInt('id');
    C.FSlug := Db.Field('slug');
    C.FNome := Db.Field('nome');
    C.FDescrizione := Db.Field('descrizione');
    Sito.Lista.Add(C);
    Db.Next;
  end;
end;

procedure UltimiArrivi(Db: TPspDbSession; Elenco: TElenco; Quanti: Integer);
begin
  Db.Prepare(BASE, SELEZIONE + DA_PRODOTTI + 'order by p.arrivato desc, p.id desc limit :n');
  Db.Param('oggi', Oggi);
  Db.Param('n', Quanti);
  Raccogli(Db, Elenco, False);
end;

procedure OfferteDelMese(Db: TPspDbSession; Elenco: TElenco; Quanti: Integer);
begin
  Db.Prepare(BASE, SELEZIONE + DA_PRODOTTI +
    'where p.prezzo_offerta is not null and :oggi2 between p.offerta_dal and p.offerta_al ' +
    'order by (p.prezzo - p.prezzo_offerta) * 100 / p.prezzo desc, p.id limit :n');
  Db.Param('oggi', Oggi);
  Db.Param('oggi2', Oggi);
  Db.Param('n', Quanti);
  Raccogli(Db, Elenco, False);
end;

procedure PiuVenduti(Db: TPspDbSession; Categoria: Integer; Elenco: TElenco; Quanti: Integer);
begin
  Db.Prepare(BASE, SELEZIONE + ', sum(r.quanti) as venduti ' +
    'from ordini_righe r join ordini o on o.id = r.ordine_id join prodotti p on p.id = r.prodotto_id ' +
    'join categorie c on c.id = p.categoria_id ' +
    'where p.categoria_id = :c and o.creato >= :da group by p.id order by venduti desc, p.id limit :n');
  Db.Param('oggi', Oggi);
  Db.Param('c', Categoria);
  Db.Param('da', FormatDateTime('yyyy-mm-dd', Now - 30));
  Db.Param('n', Quanti);
  Raccogli(Db, Elenco, True);
end;

procedure ProdottiDiCategoria(Db: TPspDbSession; Categoria: Integer; var Ordine: string; Pagina: Integer; Elenco: TElenco);
var
  Come: string;
begin
  { l'ordinamento non può essere un parametro: si sceglie fra testi scritti qui }
  if Ordine = 'prezzo' then
    Come := 'ora, p.id'
  else if Ordine = 'prezzo-giu' then
    Come := 'ora desc, p.id'
  else if Ordine = 'nome' then
    Come := 'p.nome'
  else
  begin
    Ordine := 'novita';
    Come := 'p.arrivato desc, p.id desc';
  end;
  Db.Prepare(BASE, 'select count(*) as n from prodotti where categoria_id = :c');
  Db.Param('c', Categoria);
  Elenco.Pagine_(Db.FieldInt('n'), Pagina);
  Db.Prepare(BASE, SELEZIONE + DA_PRODOTTI + 'where p.categoria_id = :c order by ' + Come + ' limit :n offset :da');
  Db.Param('oggi', Oggi);
  Db.Param('c', Categoria);
  Db.Param('n', PER_PAGINA);
  Db.Param('da', (Elenco.Pagina - 1) * PER_PAGINA);
  Raccogli(Db, Elenco, False);
end;

function TrovaProdotto(Db: TPspDbSession; Id: Integer; const Slug, CategoriaSlug: string): TProdotto;
begin
  Result := nil;
  if Slug = '' then
  begin
    Db.Prepare(BASE, SELEZIONE + DA_PRODOTTI + 'where p.id = :id');
    Db.Param('id', Id);
  end
  else if CategoriaSlug = '' then
  begin
    Db.Prepare(BASE, SELEZIONE + DA_PRODOTTI + 'where p.slug = :s');
    Db.Param('s', Slug);
  end
  else
  begin
    Db.Prepare(BASE, SELEZIONE + DA_PRODOTTI + 'where p.slug = :s and c.slug = :c');
    Db.Param('s', Slug);
    Db.Param('c', CategoriaSlug);
  end;
  Db.Param('oggi', Oggi);
  if not Db.EOF then
    Result := LeggiProdotto(Db);
end;

procedure CaricaDati(Db: TPspDbSession; Scheda: TScheda);
begin
  Scheda.Dati_.Clear;
  Db.Prepare(BASE, 'select nome, valore from caratteristiche where prodotto_id = :p order by ordine');
  Db.Param('p', Scheda.Prodotto.Id);
  while not Db.EOF do
  begin
    Scheda.Dati_.Add(Db.Field('nome') + '=' + Db.Field('valore'));
    Db.Next;
  end;
end;

{ ---------- carrello ---------- }

function CarrelloQuanti(const Testo: string; Id: Integer): Integer;
var
  L: TStringList;
begin
  L := TStringList.Create;
  try
    L.Delimiter := ';';
    L.StrictDelimiter := True;
    L.DelimitedText := Testo;
    Result := StrToIntDef(L.Values[IntToStr(Id)], 0);
  finally
    L.Free;
  end;
end;

function CarrelloImposta(const Testo: string; Id, Quanti: Integer): string;
var
  L: TStringList;
  I: Integer;
begin
  L := TStringList.Create;
  try
    L.Delimiter := ';';
    L.StrictDelimiter := True;
    L.DelimitedText := Testo;
    for I := L.Count - 1 downto 0 do
      if (L[I] = '') or (L.Names[I] = IntToStr(Id)) then
        L.Delete(I);
    if Quanti > 0 then
      L.Add(IntToStr(Id) + '=' + IntToStr(Quanti));
    Result := '';
    for I := 0 to L.Count - 1 do
      Result := Result + L[I] + ';';
  finally
    L.Free;
  end;
end;

function CarrelloPezzi(const Testo: string): Integer;
var
  L: TStringList;
  I: Integer;
begin
  Result := 0;
  L := TStringList.Create;
  try
    L.Delimiter := ';';
    L.StrictDelimiter := True;
    L.DelimitedText := Testo;
    for I := 0 to L.Count - 1 do
      Inc(Result, StrToIntDef(L.ValueFromIndex[I], 0));
  finally
    L.Free;
  end;
end;

{ ---------- spedizione e ordine ---------- }

function ZonaDi(Db: TPspDbSession; const Paese, Provincia: string): string;
begin
  Result := '';
  Db.Prepare(BASE, 'select zona from paesi where codice = :c');
  Db.Param('c', Paese);
  if not Db.EOF then
    Result := Db.Field('zona');
  if (Result = 'IT') and (Length(Provincia) = 2) and (Pos(' ' + UpperCase(Provincia) + ' ', ISOLE) > 0) then
    Result := 'IT-ISOLE';
end;

procedure CaricaPaesi(Db: TPspDbSession; Paesi: TOpzioni);
begin
  Db.Prepare(BASE, 'select codice, nome from paesi order by zona, nome');
  while not Db.EOF do
  begin
    Paesi.Aggiungi(Db.Field('codice'), Db.Field('nome'), '', 0);
    Db.Next;
  end;
end;

{ Base, più un tanto per ogni chilo oltre il primo, gratis sopra una soglia di spesa. }
procedure CaricaTariffe(Db: TPspDbSession; const Zona: string; Carrello: TCarrello; Tariffe: TOpzioni);
var
  Chili, Costo: Integer;
begin
  Chili := (Carrello.PesoG + 999) div 1000;
  Db.Prepare(BASE, 'select codice, nome, descrizione, base_cent, kg_cent, gratis_da_cent from tariffe where zona = :z order by base_cent');
  Db.Param('z', Zona);
  while not Db.EOF do
  begin
    Costo := Db.FieldInt('base_cent');
    if Chili > 1 then
      Inc(Costo, (Chili - 1) * Db.FieldInt('kg_cent'));
    if (Db.FieldInt('gratis_da_cent') > 0) and (Carrello.Subtotale >= Db.FieldInt('gratis_da_cent')) then
      Costo := 0;
    Tariffe.Aggiungi(Db.Field('codice'), Db.Field('nome'), Db.Field('descrizione'), Costo);
    Db.Next;
  end;
end;

function CreaOrdine(Db: TPspDbSession; Carrello: TCarrello; Dati: TModulo; const Spedizione: string;
  SpedizioneCent: Integer; const Modo: string): string;
var
  I, Supplemento, Id: Integer;
  Stato: string;
begin
  Result := '';
  Supplemento := 0;
  if Modo = 'contrassegno' then
    Supplemento := CONTRASSEGNO_CENT;
  if Modo = 'carta' then
    Stato := 'pagato'
  else if Modo = 'bonifico' then
    Stato := 'in attesa del bonifico'
  else
    Stato := 'da pagare alla consegna';
  Db.BeginTransaction(BASE);
  try
    { le giacenze scendono solo se bastano: due clienti non comprano lo stesso ultimo pezzo }
    for I := 0 to Carrello.Conta - 1 do
    begin
      Db.Prepare(BASE, 'update prodotti set giacenza = giacenza - :q where id = :id and giacenza >= :q2');
      Db.Param('q', Carrello.Riga(I).Quanti);
      Db.Param('q2', Carrello.Riga(I).Quanti);
      Db.Param('id', Carrello.Riga(I).Id);
      if Db.Execute <> 1 then
      begin
        Db.Rollback(BASE);
        Exit;
      end;
    end;
    Db.Prepare(BASE, 'insert into ordini (creato, stato, nome, cognome, email, telefono, indirizzo, cap, citta, provincia, paese, note, ' +
      'spedizione, spedizione_cent, pagamento, supplemento_cent, merce_cent, totale_cent) values ' +
      '(:creato, :stato, :nome, :cognome, :email, :telefono, :indirizzo, :cap, :citta, :provincia, :paese, :note, ' +
      ':sped, :spedc, :pag, :supp, :merce, :tot)');
    Db.Param('creato', FormatDateTime('yyyy-mm-dd hh:nn', Now));
    Db.Param('stato', Stato);
    Db.Param('nome', Dati.Valore('nome'));
    Db.Param('cognome', Dati.Valore('cognome'));
    Db.Param('email', Dati.Valore('email'));
    Db.Param('telefono', Dati.Valore('telefono'));
    Db.Param('indirizzo', Dati.Valore('indirizzo'));
    Db.Param('cap', Dati.Valore('cap'));
    Db.Param('citta', Dati.Valore('citta'));
    Db.Param('provincia', Dati.Valore('provincia'));
    Db.Param('paese', Dati.Valore('paese'));
    Db.Param('note', Dati.Valore('note'));
    Db.Param('sped', Spedizione);
    Db.Param('spedc', SpedizioneCent);
    Db.Param('pag', Modo);
    Db.Param('supp', Supplemento);
    Db.Param('merce', Carrello.Subtotale);
    Db.Param('tot', Carrello.Subtotale + SpedizioneCent + Supplemento);
    Db.Execute;
    Id := Db.LastId(BASE);
    Result := 'BT' + FormatDateTime('yyyy', Now) + '-' + Format('%.5d', [Id]);
    Db.Prepare(BASE, 'update ordini set codice = :c where id = :id');
    Db.Param('c', Result);
    Db.Param('id', Id);
    Db.Execute;
    for I := 0 to Carrello.Conta - 1 do
    begin
      Db.Prepare(BASE, 'insert into ordini_righe (ordine_id, prodotto_id, nome, quanti, prezzo_cent) values (:o, :p, :n, :q, :c)');
      Db.Param('o', Id);
      Db.Param('p', Carrello.Riga(I).Id);
      Db.Param('n', Carrello.Riga(I).Nome);
      Db.Param('q', Carrello.Riga(I).Quanti);
      Db.Param('c', Carrello.Riga(I).Prezzo);
      Db.Execute;
    end;
    Db.Commit(BASE);
  except
    try
      Db.Rollback(BASE);
    except
    end;
    raise;
  end;
end;

{ Le classi che altri oggetti restituiscono vanno registrate prima di chi le nomina. I nomi
  delle variabili sono quelli che le pagine useranno. }
procedure RegistraModello;
begin
  PspBeans.AddClass(TProdotto, nil);
  PspBeans.AddClass(TCategoria, nil);
  PspBeans.AddClass(TRiga, nil);
  PspBeans.AddClass(TElenco, TypeInfo(IElenco));
  PspBeans.Add('Sito', TSito, TypeInfo(ISito));
  PspBeans.Add('Home', THome, TypeInfo(IHome));
  PspBeans.Add('Elenco', TElenco, TypeInfo(IElenco));
  PspBeans.Add('Scheda', TScheda, TypeInfo(IScheda));
  PspBeans.Add('Carrello', TCarrello, TypeInfo(ICarrello));
  PspBeans.Add('Modulo', TModulo, TypeInfo(IModulo));
  PspBeans.Add('Paesi', TOpzioni, TypeInfo(IOpzioni));
  PspBeans.Add('Tariffe', TOpzioni, TypeInfo(IOpzioni));
  PspBeans.Add('Pagamenti', TOpzioni, TypeInfo(IOpzioni));
  PspBeans.Add('Ordine', TOrdine, TypeInfo(IOrdine));
end;

end.
