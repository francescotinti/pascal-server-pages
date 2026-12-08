unit OrdineModel;

{ Un ordine concluso, per la pagina di ringraziamento. Lo crea e lo rilegge OrdineDao. }

{$mode objfpc}{$H+}

interface

uses
  SysUtils, Classes, pspbean;

const
  { i dati del cliente raccolti dal checkout }
  CAMPI_CLIENTE: array[0..9] of string = ('nome', 'cognome', 'email', 'telefono', 'indirizzo', 'cap', 'citta',
    'provincia', 'paese', 'note');

type
  {$M+}
  IOrdine = interface
    ['{0C1E6B8A-1B0E-4B56-9C55-6B0D3B1F0A08}']
    function RigaNome(Indice: Integer): string;
    function RigaQuanti(Indice: Integer): Integer;
    function RigaImporto(Indice: Integer): Integer;
  end;
  {$M-}

  { Un ordine concluso, per la pagina di ringraziamento. }
  TOrdine = class(TPspBean, IOrdine)
  private
    FCreato, FCodice, FStato, FDestinatario, FRecapito, FEmail, FSpedizione, FPagamento: string;
    FSpedizioneCent, FSupplementoCent, FMerceCent, FTotaleCent: Integer;
    FNomi: TStringList;
    FQuanti, FImporti: array of Integer;
    function GetRighe: Integer;
  public
    constructor Create; override;
    destructor Destroy; override;
    procedure AggiungiRiga(const Nome: string; Quanti, Importo: Integer);
  published
    function RigaNome(Indice: Integer): string;
    function RigaQuanti(Indice: Integer): Integer;
    function RigaImporto(Indice: Integer): Integer;
    property Righe: Integer read GetRighe;
    property Codice: string read FCodice write FCodice;
    property Stato: string read FStato write FStato;
    property Creato: string read FCreato write FCreato;
    property Destinatario: string read FDestinatario write FDestinatario;
    property Recapito: string read FRecapito write FRecapito;
    property Email: string read FEmail write FEmail;
    property Spedizione: string read FSpedizione write FSpedizione;
    property Pagamento: string read FPagamento write FPagamento;
    property SpedizioneCent: Integer read FSpedizioneCent write FSpedizioneCent;
    property SupplementoCent: Integer read FSupplementoCent write FSupplementoCent;
    property MerceCent: Integer read FMerceCent write FMerceCent;
    property TotaleCent: Integer read FTotaleCent write FTotaleCent;
  end;

implementation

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

function TOrdine.RigaNome(Indice: Integer): string;
begin
  Result := FNomi[Indice];
end;

function TOrdine.RigaQuanti(Indice: Integer): Integer;
begin
  Result := FQuanti[Indice];
end;

function TOrdine.RigaImporto(Indice: Integer): Integer;
begin
  Result := FImporti[Indice];
end;

procedure TOrdine.AggiungiRiga(const Nome: string; Quanti, Importo: Integer);
var
  NumeroRighe: Integer;
begin
  FNomi.Add(Nome);
  NumeroRighe := FNomi.Count;
  SetLength(FQuanti, NumeroRighe);
  SetLength(FImporti, NumeroRighe);
  FQuanti[NumeroRighe - 1] := Quanti;
  FImporti[NumeroRighe - 1] := Importo;
end;

end.
