{ Oggetti di prova per pspbean: ciò che un sito può dichiarare. Il collegamento (testbeansgen.pas)
  è scritto dal generatore; un test controlla che sia quello che il generatore scrive oggi. }
unit testbeans;

interface

uses
  SysUtils, StrUtils, Generics.Collections, DateUtils, pspscript, pspbean, psprules, pspmapping;

type
  TContatore = class;
  TReparto = class;

  { una classe base del sito: i suoi membri published passano a chi ne deriva }
  TConNome = class(TPspBean)
  private
    FNome: string;
  published
    function Saluto: string;
    property Nome: string read FNome write FNome;
  end;

  TPunto = class(TConNome)
  private
    FAscissa, FOrdinata: Float64;
    FAttivo: Boolean;
    FGrande: Int64;
  public
    { non per le pagine }
    function Segreto: string;
  published
    procedure Sposta(DeltaAscissa, DeltaOrdinata: Float64);
    function Distanza(Altro: TPunto): Float64;
    function Copia: TPunto;
    function Nessuno: TPunto;
    function Somma(Primo: Int; Secondo: Int64; const Etichetta: string; Doppio: Boolean): string;
    procedure Fallisce(const Motivo: string);
    { ciò che l'oggetto vede della pagina }
    function DallaPagina(const Campo: string): string;
    procedure InSessione(const Chiave, Valore: string);
    function DaSessione(const Chiave: string): string;
    property Ascissa: Float64 read FAscissa write FAscissa;
    property Ordinata: Float64 read FOrdinata;
    property Attivo: Boolean read FAttivo write FAttivo;
    property Grande: Int64 read FGrande write FGrande;
  end;

  { un modello: lo riempiono il modulo (CopyTo) e il DAO (MapRow), lo scrive PspJsonOf }
  TArticolo = class(TPspBean)
  private
    FId, FPrezzoCent: Int;
    FNome: string;
    FAttivo: Boolean;
    FPeso: Float64;
    FGrande: Int64;
    function GetDoppio: Int;
  public
    { le regole dei campi di un modulo che riempie un articolo, dichiarate una volta }
    procedure Rules(Into: TPspRuleSet); override;
  published
    property Id: Int read FId write FId;
    property Nome: string read FNome write FNome;
    property PrezzoCent: Int read FPrezzoCent write FPrezzoCent;
    property Peso: Float64 read FPeso write FPeso;
    property Attivo: Boolean read FAttivo write FAttivo;
    property Grande: Int64 read FGrande write FGrande;
    property Doppio: Int read GetDoppio;
  end;

  { le date di Blaise: proprietà, parametri e risultati }
  TScadenza = class(TPspBean)
  private
    FGiorno: TDate;
    FAlle: TTime;
    FQuando: TDateTime;
    FVisto: TInstant;
  published
    function Domani: TDate;
    function GiorniA(Altro: TDate): Int;
    function Insieme(Giorno: TDate; Ora: TTime): TDateTime;
    function UnOraDopo(Momento: TInstant): TInstant;
    property Giorno: TDate read FGiorno write FGiorno;
    property Alle: TTime read FAlle write FAlle;
    property Quando: TDateTime read FQuando write FQuando;
    property Visto: TInstant read FVisto write FVisto;
  end;

  { una classe che sta in una tabella e lo dice da sé (Mapping): una colonna col nome suo, una
    proprietà che nella tabella non c'è, le date }
  TConsegna = class(TPspBean)
  private
    FId: Int;
    FTitolo, FNota: string;
    FGiorno: TDate;
    FAlle: TTime;
    FQuando: TDateTime;
    FVisto: TInstant;
  public
    procedure Mapping(Into: TPspMapping); override;
  published
    property Id: Int read FId write FId;
    property Titolo: string read FTitolo write FTitolo;
    property Nota: string read FNota write FNota;
    property Giorno: TDate read FGiorno write FGiorno;
    property Alle: TTime read FAlle write FAlle;
    property Quando: TDateTime read FQuando write FQuando;
    property Visto: TInstant read FVisto write FVisto;
  end;

  { due classi legate, per il DAO generico: un articolo sta in un reparto (Reference), un reparto
    ha i suoi articoli (Children), in ordine di posto }
  TArticoloLegato = class(TPspBean)
  private
    FId, FRepartoId, FPosto: Int;
    FNome: string;
    FReparto: TReparto;
    FVicini: TList<TArticoloLegato>;
  public
    procedure Mapping(Into: TPspMapping); override;
  published
    property Id: Int read FId write FId;
    property Nome: string read FNome write FNome;
    property RepartoId: Int read FRepartoId write FRepartoId;
    property Posto: Int read FPosto write FPosto;
    property Reparto: TReparto read FReparto write FReparto;
    { una lista che nessuno dichiara come associazione }
    property Vicini: TList<TArticoloLegato> read FVicini write FVicini;
  end;

  TReparto = class(TPspBean)
  private
    FId: Int;
    FNome: string;
    FArticoli: TList<TArticoloLegato>;
  public
    procedure Mapping(Into: TPspMapping); override;
  published
    property Id: Int read FId write FId;
    property Nome: string read FNome write FNome;
    property Articoli: TList<TArticoloLegato> read FArticoli write FArticoli;
  end;

  { una classe che nel metodo Mapping dice anche lunghezze e vincoli, per lo schema scritto dalle classi }
  TTessera = class(TPspBean)
  private
    FId, FRepartoId: Int;
    FCodice, FTitolare: string;
    FReparto: TReparto;
  public
    procedure Mapping(Into: TPspMapping); override;
  published
    property Id: Int read FId write FId;
    property Codice: string read FCodice write FCodice;
    property Titolare: string read FTitolare write FTitolare;
    property RepartoId: Int read FRepartoId write FRepartoId;
    property Reparto: TReparto read FReparto write FReparto;
  end;

  { un conto con ciò che si conserva ma non si mostra: le proprietà della sezione public le
    vede chi conserva l'oggetto in una tabella, non le pagine, il JSON, i moduli }
  TConto = class(TPspBean)
  private
    FId, FTentativi: Int;
    FTitolare, FImpronta: string;
    FScadenza: TDate;
    FMovimenti: TList<TArticoloLegato>;
  public
    procedure Mapping(Into: TPspMapping); override;
    property Impronta: string read FImpronta write FImpronta;
    property Tentativi: Int read FTentativi write FTentativi;
    property Scadenza: TDate read FScadenza write FScadenza;
    { di sola lettura, e una lista: non si conservano }
    property Sigla: string read FTitolare;
    property Movimenti: TList<TArticoloLegato> read FMovimenti write FMovimenti;
  published
    property Id: Int read FId write FId;
    property Titolare: string read FTitolare write FTitolare;
  end;

  { lo stato di una pratica: i nomi fra parentesi sono ciò che si mostra e che si conserva }
  TStatoPratica = enum
    spAperta = ('aperta'),
    spInAttesa = ('in attesa'),
    spChiusa = ('chiusa')
  end;

  TUrgenza = (urNormale, urAlta, urSubito);

  { una classe con due proprietà di un tipo enumerato: una mostrata, una solo conservata }
  TPratica = class(TPspBean)
  private
    FId: Int;
    FTitolo: string;
    FStato: TStatoPratica;
    FUrgenza: TUrgenza;
  public
    procedure Mapping(Into: TPspMapping); override;
    property Urgenza: TUrgenza read FUrgenza write FUrgenza;
  published
    function Prossimo: TStatoPratica;
    procedure Porta(Verso: TStatoPratica);
    property Id: Int read FId write FId;
    property Titolo: string read FTitolo write FTitolo;
    property Stato: TStatoPratica read FStato write FStato;
  end;

  { condiviso da tutte le pagine }
  TContatore = class(TPspBean)
  private
    FValore: Int;
  published
    function Avanti: Int;
    function Modulo: string;
    property Valore: Int read FValore;
  end;

implementation

procedure TArticolo.Rules(Into: TPspRuleSet);
begin
  Into.SetLabel('nome', 'Nome');
  Into.Required('nome');
  Into.MaxLength('nome', 20);
  Into.SetLabel('prezzocent', 'Prezzo');
  Into.Required('prezzocent', 'Quanto costa?');
  Into.Range('prezzocent', 'integer', '1', '100000');
  Into.Accept('attivo');
end;

procedure TArticoloLegato.Mapping(Into: TPspMapping);
begin
  Into.Table('psp_prova_legati');
  Into.Database('orm');
  Into.Reference('Reparto', 'RepartoId');
end;

procedure TReparto.Mapping(Into: TPspMapping);
begin
  Into.Table('psp_prova_reparti');
  Into.Database('orm');
  Into.Children('Articoli', 'RepartoId', 'Posto');
end;

procedure TTessera.Mapping(Into: TPspMapping);
begin
  Into.Table('psp_prova_tessere');
  Into.Database('orm');
  { un codice vuoto si scrive NULL, e la colonna lo rifiuta }
  Into.Length('Codice', 12);
  Into.EmptyIsNull('Codice');
  Into.NotNull('Codice');
  Into.Unique('Codice');
  { senza reparto è NULL, non il reparto 0 }
  Into.Reference('Reparto', 'RepartoId');
  Into.EmptyIsNull('RepartoId');
  Into.ForeignKey('Reparto');
end;

procedure TPratica.Mapping(Into: TPspMapping);
begin
  Into.Table('psp_prova_pratiche');
  Into.Database('orm');
  { per numero; lo stato, senza dire nulla, per nome }
  Into.EnumByNumber('Urgenza');
end;

function TPratica.Prossimo: TStatoPratica;
begin
  if FStato = spChiusa then
    Result := spChiusa
  else
    Result := Succ(FStato);
end;

procedure TPratica.Porta(Verso: TStatoPratica);
begin
  FStato := Verso;
end;

procedure TConto.Mapping(Into: TPspMapping);
begin
  Into.Table('psp_prova_conti');
  Into.Database('orm');
end;

procedure TConsegna.Mapping(Into: TPspMapping);
begin
  Into.Table('psp_prova_consegne');
  Into.Database('orm');
  Into.Column('Titolo', 'title_text');
  Into.Skip('Nota');
end;

function TArticolo.GetDoppio: Int;
begin
  Result := FId * 2;
end;

function TConNome.Saluto: string;
begin
  Result := 'Ciao, ' + FNome + '!';
end;

function TPunto.Segreto: string;
begin
  Result := 'segreto';
end;

procedure TPunto.Sposta(DeltaAscissa, DeltaOrdinata: Float64);
begin
  FAscissa := FAscissa + DeltaAscissa;
  FOrdinata := FOrdinata + DeltaOrdinata;
end;

function TPunto.Distanza(Altro: TPunto): Float64;
begin
  if Altro = nil then
    raise Exception.Create('manca l''altro punto');
  Result := Abs(FAscissa - Altro.FAscissa) + Abs(FOrdinata - Altro.FOrdinata);
end;

function TPunto.Copia: TPunto;
begin
  Result := TPunto.Create();
  Result.FAscissa := FAscissa;
  Result.FOrdinata := FOrdinata;
  Result.FNome := FNome + ' (copia)';
end;

function TPunto.Nessuno: TPunto;
begin
  Result := nil;
end;

function TPunto.Somma(Primo: Int; Secondo: Int64; const Etichetta: string; Doppio: Boolean): string;
begin
  if Doppio then
    Result := Etichetta + IntToStr((Int64(Primo) + Secondo) * 2)
  else
    Result := Etichetta + IntToStr(Int64(Primo) + Secondo);
end;

procedure TPunto.Fallisce(const Motivo: string);
begin
  raise Exception.Create(Motivo);
end;

function TPunto.DallaPagina(const Campo: string): string;
begin
  Result := QueryString(Campo) + '|' + Form(Campo) + '|' + Cookie(Campo) + '|' + ServerVariable('REQUEST_METHOD');
end;

procedure TPunto.InSessione(const Chiave, Valore: string);
begin
  SetSession(Chiave, PspText(Valore));
end;

function TPunto.DaSessione(const Chiave: string): string;
begin
  Result := SessionText(Chiave);
end;

function TScadenza.Domani: TDate;
begin
  Result := DateAddDays(FGiorno, 1);
end;

function TScadenza.GiorniA(Altro: TDate): Int;
begin
  Result := DateDiffDays(FGiorno, Altro);
end;

function TScadenza.Insieme(Giorno: TDate; Ora: TTime): TDateTime;
begin
  Result := MakeDateTime(Giorno, Ora);
end;

function TScadenza.UnOraDopo(Momento: TInstant): TInstant;
begin
  Result := Momento.AddDuration(MakeDurationSeconds(3600));
end;

function TContatore.Avanti: Int;
begin
  FValore := FValore + 1;
  Result := FValore;
end;

function TContatore.Modulo: string;
begin
  Result := Form('x');
end;

end.
