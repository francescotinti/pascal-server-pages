unit ModuloModel;

{ I campi di un modulo con i loro errori: il controller li controlla, la vista li rimostra. }

{$mode objfpc}{$H+}

interface

uses
  Classes, pspbean;

type
  {$M+}
  IModulo = interface
    ['{0C1E6B8A-1B0E-4B56-9C55-6B0D3B1F0A07}']
    function Valore(const Campo: string): string;
    function Errore(const Campo: string): string;
  end;
  {$M-}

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

implementation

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
  Indice: Integer;
begin
  { non Values[]: un valore vuoto toglierebbe la voce, e un a capo nel valore la spezzerebbe }
  Indice := FValori.IndexOfName(Campo);
  if Indice >= 0 then
    FValori.Delete(Indice);
  FValori.Add(Campo + '=' + AValore);
end;

procedure TModulo.Sbagliato(const Campo, Messaggio: string);
begin
  if FErrori.IndexOfName(Campo) < 0 then
    FErrori.Add(Campo + '=' + Messaggio);
end;

function TModulo.Valore(const Campo: string): string;
var
  Indice: Integer;
begin
  Indice := FValori.IndexOfName(Campo);
  if Indice >= 0 then
    Result := FValori.ValueFromIndex[Indice]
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

end.
