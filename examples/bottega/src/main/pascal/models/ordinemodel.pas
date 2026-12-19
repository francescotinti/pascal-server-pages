{ Un ordine concluso, per la pagina di ringraziamento. Lo crea e lo rilegge OrdineDao. }
unit ordinemodel;

interface

uses
  SysUtils, Generics.Collections, DateUtils, pspbean;

const
  { i dati del cliente raccolti dal checkout }
  CAMPI_CLIENTE: array[0..9] of string = ('nome', 'cognome', 'email', 'telefono', 'indirizzo', 'cap', 'citta',
    'provincia', 'paese', 'note');

type
  TOrdine = class(TPspBean)
  private
    FCreato: TDateTime;
    FCodice, FStato, FDestinatario, FRecapito, FEmail, FSpedizione, FPagamento: string;
    FSpedizioneCent, FSupplementoCent, FMerceCent, FTotaleCent: Int;
    FNomi: TList<String>;
    FQuanti, FImporti: TList<Int>;
    function GetRighe: Int;
    procedure Controlla(Indice: Int);
  public
    constructor Create; override;
    procedure AggiungiRiga(const Nome: string; Quanti, Importo: Int);
  published
    function RigaNome(Indice: Int): string;
    function RigaQuanti(Indice: Int): Int;
    function RigaImporto(Indice: Int): Int;
    property Righe: Int read GetRighe;
    property Codice: string read FCodice write FCodice;
    property Stato: string read FStato write FStato;
    property Creato: TDateTime read FCreato write FCreato;
    property Destinatario: string read FDestinatario write FDestinatario;
    property Recapito: string read FRecapito write FRecapito;
    property Email: string read FEmail write FEmail;
    property Spedizione: string read FSpedizione write FSpedizione;
    property Pagamento: string read FPagamento write FPagamento;
    property SpedizioneCent: Int read FSpedizioneCent write FSpedizioneCent;
    property SupplementoCent: Int read FSupplementoCent write FSupplementoCent;
    property MerceCent: Int read FMerceCent write FMerceCent;
    property TotaleCent: Int read FTotaleCent write FTotaleCent;
  end;

implementation

constructor TOrdine.Create;
begin
  inherited Create();
  FNomi := TList<String>.Create();
  FQuanti := TList<Int>.Create();
  FImporti := TList<Int>.Create();
end;

function TOrdine.GetRighe: Int;
begin
  Result := FNomi.Count;
end;

procedure TOrdine.Controlla(Indice: Int);
begin
  if (Indice < 0) or (Indice >= FNomi.Count) then
    raise Exception.Create('Ordine: nessuna riga ' + IntToStr(Indice));
end;

function TOrdine.RigaNome(Indice: Int): string;
begin
  Controlla(Indice);
  Result := FNomi[Indice];
end;

function TOrdine.RigaQuanti(Indice: Int): Int;
begin
  Controlla(Indice);
  Result := FQuanti[Indice];
end;

function TOrdine.RigaImporto(Indice: Int): Int;
begin
  Controlla(Indice);
  Result := FImporti[Indice];
end;

procedure TOrdine.AggiungiRiga(const Nome: string; Quanti, Importo: Int);
begin
  FNomi.Add(Nome);
  FQuanti.Add(Quanti);
  FImporti.Add(Importo);
end;

end.
