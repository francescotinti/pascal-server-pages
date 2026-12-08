unit carrello;

{ Esempio di oggetti del sito (vedi doc/OGGETTI.md): un carrello che vive nella sessione del
  visitatore e un listino condiviso da tutto il server. }

{$mode objfpc}{$H+}

interface

uses
  SysUtils, Classes, Contnrs, SyncObjs, pspbean;

type
  { I metodi che le pagine possono chiamare si dichiarano in un'interfaccia compilata con $M+:
    è da qui che il server ne ricava nomi, parametri e tipi. }
  TRiga = class;

  {$M+}
  { Un oggetto che un altro oggetto restituisce: Carrello.Riga(I). }
  IRiga = interface
    ['{5A1D3C2E-9F47-4E0A-8B6D-1E2F3A4B5C33}']
    function Importo: Double;
  end;

  ICarrello = interface
    ['{2B9C6D0E-6C51-4C0B-9B36-0C6B0E5A7A11}']
    procedure Aggiungi(const Articolo: string; Quanti: Integer);
    procedure Svuota;
    function Conta: Integer;
    function Riga(I: Integer): TRiga;
    function AggiungiDalModulo: Boolean;
  end;

  IListino = interface
    ['{7D0F5A7C-3E0D-4E46-8C0B-5B5A3F2E9C22}']
    function Prezzo(const Articolo: string): Double;
    function Esiste(const Articolo: string): Boolean;
    procedure Imposta(const Articolo: string; Valore: Double);
  end;
  {$M-}

  TListino = class;

  TRiga = class(TPspBean, IRiga)
  private
    FArticolo: string;
    FQuanti: Integer;
    FPrezzo: Double;
  published
    function Importo: Double;
    property Articolo: string read FArticolo;
    property Quanti: Integer read FQuanti;
    property Prezzo: Double read FPrezzo;
  end;

  { Uno per ogni esecuzione di pagina: il contenuto sta nella sessione, da cui viene riletto. }
  TCarrello = class(TPspBean, ICarrello)
  private
    FRighe: TStringList;   { articolo=quantità }
    FDate: TObjectList;    { le righe restituite alle pagine: restano del carrello }
    procedure Salva;
    function GetPezzi: Integer;
  public
    constructor Create; override;
    destructor Destroy; override;
  published
    procedure Aggiungi(const Articolo: string; Quanti: Integer);
    procedure Svuota;
    function Conta: Integer;
    function Riga(I: Integer): TRiga;
    { legge da sé i campi «articolo» e «quanti» del modulo inviato; falso se l'articolo non esiste }
    function AggiungiDalModulo: Boolean;
    { le proprietà published diventano proprietà nelle pagine, senza altro da scrivere }
    property Pezzi: Integer read GetPezzi;
  end;

  { Uno solo per tutto il server, chiamato da più thread insieme: si protegge con un lock. }
  TListino = class(TPspBean, IListino)
  private
    FPrezzi: TStringList;
    FLock: TCriticalSection;
    FValuta: string;
  public
    constructor Create; override;
    destructor Destroy; override;
  published
    function Prezzo(const Articolo: string): Double;
    function Esiste(const Articolo: string): Boolean;
    procedure Imposta(const Articolo: string; Valore: Double);
    property Valuta: string read FValuta write FValuta;
  end;

{ Le registrazioni del negozio, da chiamare prima di avviare il server. }
procedure RegistraNegozio;

implementation

uses
  Variants;

const
  Chiave = 'carrello';

var
  IlListino: TListino;

procedure RegistraNegozio;
begin
  IlListino := TListino.Create;
  { la classe delle righe prima di quella che le restituisce }
  PspBeans.AddClass(TRiga, TypeInfo(IRiga));
  { un Carrello nuovo per ogni pagina; un solo Listino per tutto il server }
  PspBeans.Add('Carrello', TCarrello, TypeInfo(ICarrello));
  PspBeans.AddShared('Listino', IlListino, TypeInfo(IListino));
end;

function TRiga.Importo: Double;
begin
  Result := FQuanti * FPrezzo;
end;

constructor TCarrello.Create;
begin
  inherited Create;
  FRighe := TStringList.Create;
  FDate := TObjectList.Create(True);
end;

destructor TCarrello.Destroy;
begin
  FDate.Free;
  FRighe.Free;
  inherited;
end;

{ Il contenuto si rilegge dalla sessione a ogni uso: l'oggetto nasce e muore con la pagina. }
function Carica(Bean: TCarrello): TStringList;
begin
  Result := Bean.FRighe;
  Result.Text := VarToStr(Bean.GetSession(Chiave));
end;

procedure TCarrello.Salva;
begin
  SetSession(Chiave, FRighe.Text);
end;

procedure TCarrello.Aggiungi(const Articolo: string; Quanti: Integer);
var
  I: Integer;
begin
  if (Quanti < 1) or (Quanti > 1000) then
    raise Exception.Create('quantità non valida');
  if (Articolo = '') or (Pos('=', Articolo) > 0) or (Pos(#10, Articolo) > 0) or (Pos(#13, Articolo) > 0) then
    raise Exception.Create('articolo non valido');
  Carica(Self);
  I := FRighe.IndexOfName(Articolo);
  if I >= 0 then
    FRighe.ValueFromIndex[I] := IntToStr(StrToIntDef(FRighe.ValueFromIndex[I], 0) + Quanti)
  else
    FRighe.Add(Articolo + '=' + IntToStr(Quanti));
  Salva;
end;

procedure TCarrello.Svuota;
begin
  FRighe.Clear;
  Salva;
end;

function TCarrello.Conta: Integer;
begin
  Result := Carica(Self).Count;
end;

function TCarrello.Riga(I: Integer): TRiga;
begin
  Carica(Self);
  if (I < 1) or (I > FRighe.Count) then
    raise Exception.CreateFmt('nessuna riga %d nel carrello', [I]);
  Result := TRiga.Create;
  FDate.Add(Result);
  Result.FArticolo := FRighe.Names[I - 1];
  Result.FQuanti := StrToIntDef(FRighe.ValueFromIndex[I - 1], 0);
  Result.FPrezzo := IlListino.Prezzo(Result.FArticolo);
end;

function TCarrello.AggiungiDalModulo: Boolean;
begin
  Result := IlListino.Esiste(Form('articolo'));
  if Result then
    Aggiungi(Form('articolo'), StrToIntDef(Form('quanti'), 1));
end;

function TCarrello.GetPezzi: Integer;
var
  I: Integer;
begin
  Result := 0;
  Carica(Self);
  for I := 0 to FRighe.Count - 1 do
    Inc(Result, StrToIntDef(FRighe.ValueFromIndex[I], 0));
end;

constructor TListino.Create;
begin
  inherited Create;
  FPrezzi := TStringList.Create;
  FLock := TCriticalSection.Create;
  FValuta := 'EUR';
end;

destructor TListino.Destroy;
begin
  FLock.Free;
  FPrezzi.Free;
  inherited;
end;

function TListino.Prezzo(const Articolo: string): Double;
var
  F: TFormatSettings;
begin
  F := DefaultFormatSettings;
  F.DecimalSeparator := '.';
  FLock.Acquire;
  try
    Result := StrToFloatDef(FPrezzi.Values[Articolo], 0, F);
  finally
    FLock.Release;
  end;
end;

function TListino.Esiste(const Articolo: string): Boolean;
begin
  FLock.Acquire;
  try
    Result := FPrezzi.IndexOfName(Articolo) >= 0;
  finally
    FLock.Release;
  end;
end;

procedure TListino.Imposta(const Articolo: string; Valore: Double);
var
  F: TFormatSettings;
begin
  F := DefaultFormatSettings;
  F.DecimalSeparator := '.';
  FLock.Acquire;
  try
    FPrezzi.Values[Articolo] := FloatToStr(Valore, F);
  finally
    FLock.Release;
  end;
end;

end.
