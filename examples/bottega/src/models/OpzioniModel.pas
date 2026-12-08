unit OpzioniModel;

{ Un elenco di scelte per un modulo: paesi, tariffe di spedizione, modi di pagamento. }

{$mode objfpc}{$H+}

interface

uses
  SysUtils, Classes, pspbean, CarrelloModel;

type
  {$M+}
  IOpzioni = interface
    ['{0C1E6B8A-1B0E-4B56-9C55-6B0D3B1F0A06}']
    function Codice(I: Integer): string;
    function Nome(I: Integer): string;
    function Nota(I: Integer): string;
    function Importo(I: Integer): Integer;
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
    procedure CaricaPaesi;
    { Le tariffe della zona col costo già calcolato per questo carrello. }
    procedure CaricaTariffe(const Zona: string; Carrello: TCarrello);
    procedure CaricaPagamenti(Italia: Boolean);
  published
    function Codice(I: Integer): string;
    function Nome(I: Integer): string;
    function Nota(I: Integer): string;
    function Importo(I: Integer): Integer;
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

procedure TOpzioni.CaricaPaesi;
begin
  Db.Prepare(BASE, 'select codice, nome from paesi order by zona, nome');
  while not Db.EOF do
  begin
    Aggiungi(Db.Field('codice'), Db.Field('nome'), '', 0);
    Db.Next;
  end;
end;

{ Base, più un tanto per ogni chilo oltre il primo, gratis sopra una soglia di spesa. }
procedure TOpzioni.CaricaTariffe(const Zona: string; Carrello: TCarrello);
var
  Chili, Costo: Integer;
begin
  if Zona = 'IT' then FTitolo := 'Italia'
  else if Zona = 'IT-ISOLE' then FTitolo := 'Italia, isole'
  else if Zona = 'UE' then FTitolo := 'Unione Europea'
  else FTitolo := 'resto del mondo';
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
    Aggiungi(Db.Field('codice'), Db.Field('nome'), Db.Field('descrizione'), Costo);
    Db.Next;
  end;
end;

procedure TOpzioni.CaricaPagamenti(Italia: Boolean);
begin
  Aggiungi('carta', 'Carta di prova', 'Nessun dato richiesto: il pagamento è simulato.', 0);
  Aggiungi('bonifico', 'Bonifico bancario', 'L’ordine parte quando arriva il bonifico.', 0);
  if Italia then
    Aggiungi('contrassegno', 'Contrassegno', 'Paghi al corriere alla consegna (non con il ritiro in negozio).', CONTRASSEGNO_CENT);
end;

end.
