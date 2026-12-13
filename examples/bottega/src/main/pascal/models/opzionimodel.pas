{ Un elenco di scelte per un modulo: paesi, tariffe di spedizione, modi di pagamento. }
unit opzionimodel;

interface

uses
  SysUtils, Generics.Collections, pspbean;

type
  TOpzioni = class(TPspBean)
  private
    FCodici, FNomi, FNote: TList<String>;
    FImporti: TList<Int>;
    FScelta, FTitolo: string;
    function GetConta: Int;
    procedure Controlla(Indice: Int);
  public
    constructor Create; override;
    procedure Aggiungi(const ACodice, ANome, ANota: string; AImporto: Int);
    { La posizione di quel codice, −1 se non c'è. }
    function Cerca(const ACodice: string): Int;
    procedure CaricaPagamenti(Italia: Boolean);
  published
    function Codice(Indice: Int): string;
    function Nome(Indice: Int): string;
    function Nota(Indice: Int): string;
    function Importo(Indice: Int): Int;
    property Conta: Int read GetConta;
    property Scelta: string read FScelta write FScelta;
    property Titolo: string read FTitolo write FTitolo;
  end;

implementation

uses
  modelbase;

constructor TOpzioni.Create;
begin
  inherited Create();
  FCodici := TList<String>.Create();
  FNomi := TList<String>.Create();
  FNote := TList<String>.Create();
  FImporti := TList<Int>.Create();
end;

procedure TOpzioni.Aggiungi(const ACodice, ANome, ANota: string; AImporto: Int);
begin
  FCodici.Add(ACodice);
  FNomi.Add(ANome);
  FNote.Add(ANota);
  FImporti.Add(AImporto);
end;

{ Come TStringList.IndexOf della versione per Free Pascal: senza badare a maiuscole e minuscole. }
function TOpzioni.Cerca(const ACodice: string): Int;
var
  Indice: Int;
begin
  Result := -1;
  if ACodice = '' then
    Exit;
  for Indice := 0 to FCodici.Count - 1 do
    if LowerCase(FCodici[Indice]) = LowerCase(ACodice) then
    begin
      Result := Indice;
      Exit;
    end;
end;

function TOpzioni.GetConta: Int;
begin
  Result := FCodici.Count;
end;

procedure TOpzioni.Controlla(Indice: Int);
begin
  if (Indice < 0) or (Indice >= FCodici.Count) then
    raise Exception.Create('Opzioni: nessuna scelta ' + IntToStr(Indice));
end;

function TOpzioni.Codice(Indice: Int): string;
begin
  Controlla(Indice);
  Result := FCodici[Indice];
end;

function TOpzioni.Nome(Indice: Int): string;
begin
  Controlla(Indice);
  Result := FNomi[Indice];
end;

function TOpzioni.Nota(Indice: Int): string;
begin
  Controlla(Indice);
  Result := FNote[Indice];
end;

function TOpzioni.Importo(Indice: Int): Int;
begin
  Controlla(Indice);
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
