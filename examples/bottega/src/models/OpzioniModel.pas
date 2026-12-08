unit OpzioniModel;

{ Un elenco di scelte per un modulo: paesi, tariffe di spedizione, modi di pagamento. }

{$mode objfpc}{$H+}

interface

uses
  SysUtils, Classes, pspbean;

type
  {$M+}
  IOpzioni = interface
    ['{0C1E6B8A-1B0E-4B56-9C55-6B0D3B1F0A06}']
    function Codice(Indice: Integer): string;
    function Nome(Indice: Integer): string;
    function Nota(Indice: Integer): string;
    function Importo(Indice: Integer): Integer;
  end;
  {$M-}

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
    procedure CaricaPagamenti(Italia: Boolean);
  published
    function Codice(Indice: Integer): string;
    function Nome(Indice: Integer): string;
    function Nota(Indice: Integer): string;
    function Importo(Indice: Integer): Integer;
    property Conta: Integer read GetConta;
    property Scelta: string read FScelta write FScelta;
    property Titolo: string read FTitolo write FTitolo;
  end;

implementation

uses
  ModelBase;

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

function TOpzioni.Codice(Indice: Integer): string;
begin
  Result := FCodici[Indice];
end;

function TOpzioni.Nome(Indice: Integer): string;
begin
  Result := FNomi[Indice];
end;

function TOpzioni.Nota(Indice: Integer): string;
begin
  Result := FNote[Indice];
end;

function TOpzioni.Importo(Indice: Integer): Integer;
begin
  Result := FImporti[Indice];
end;

procedure TOpzioni.CaricaPagamenti(Italia: Boolean);
begin
  Aggiungi('carta', 'Carta di prova', 'Nessun dato richiesto: il pagamento è simulato.', 0);
  Aggiungi('bonifico', 'Bonifico bancario', 'L’ordine parte quando arriva il bonifico.', 0);
  if Italia then
    Aggiungi('contrassegno', 'Contrassegno', 'Paghi al corriere alla consegna (non con il ritiro in negozio).', CONTRASSEGNO_CENT);
end;

end.
