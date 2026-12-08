unit carrello;

{ Esempio di oggetti del sito (vedi doc/OGGETTI.md): un carrello che vive nella sessione del
  visitatore e un listino condiviso da tutto il server. }

{$mode objfpc}{$H+}

interface

uses
  SysUtils, Classes, SyncObjs, pspbean;

type
  { I metodi che le pagine possono chiamare si dichiarano in un'interfaccia compilata con $M+:
    è da qui che il server ne ricava nomi, parametri e tipi. }
  {$M+}
  ICarrello = interface
    ['{2B9C6D0E-6C51-4C0B-9B36-0C6B0E5A7A11}']
    procedure Aggiungi(const Articolo: string; Quanti: Integer);
    procedure Svuota;
    function Conta: Integer;
    function Articolo(I: Integer): string;
    function Quantita(I: Integer): Integer;
  end;

  IListino = interface
    ['{7D0F5A7C-3E0D-4E46-8C0B-5B5A3F2E9C22}']
    function Prezzo(const Articolo: string): Double;
    function Esiste(const Articolo: string): Boolean;
    procedure Imposta(const Articolo: string; Valore: Double);
  end;
  {$M-}

  { Uno per ogni esecuzione di pagina: il contenuto sta nella sessione, da cui viene riletto. }
  TCarrello = class(TPspBean, ICarrello)
  private
    FRighe: TStringList;   { articolo=quantità }
    procedure Salva;
    function GetPezzi: Integer;
  public
    constructor Create; override;
    destructor Destroy; override;
  published
    procedure Aggiungi(const Articolo: string; Quanti: Integer);
    procedure Svuota;
    function Conta: Integer;
    function Articolo(I: Integer): string;
    function Quantita(I: Integer): Integer;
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

implementation

uses
  Variants;

const
  Chiave = 'carrello';

constructor TCarrello.Create;
begin
  inherited Create;
  FRighe := TStringList.Create;
end;

destructor TCarrello.Destroy;
begin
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

function TCarrello.Articolo(I: Integer): string;
begin
  Carica(Self);
  if (I < 1) or (I > FRighe.Count) then
    raise Exception.CreateFmt('nessuna riga %d nel carrello', [I]);
  Result := FRighe.Names[I - 1];
end;

function TCarrello.Quantita(I: Integer): Integer;
begin
  Carica(Self);
  if (I < 1) or (I > FRighe.Count) then
    raise Exception.CreateFmt('nessuna riga %d nel carrello', [I]);
  Result := StrToIntDef(FRighe.ValueFromIndex[I - 1], 0);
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
