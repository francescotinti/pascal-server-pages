unit PaginaModel;

{ Ciò che serve a ogni pagina (titolo, avviso, token dei moduli) e l'elenco degli appunti. }

{$mode objfpc}{$H+}

interface

uses
  SysUtils, Contnrs, pspbean, NotaModel;

type
  { I metodi che le viste possono chiamare si dichiarano in un'interfaccia con $M+: è da qui
    che il motore ne conosce parametri e risultato. Le proprietà non ne hanno bisogno. }
  {$M+}
  IPagina = interface
    ['{5E0B8E3C-2C4A-4B0E-9D2F-7A1C3E5B9D01}']
    function Nota(Indice: Integer): TNota;
  end;
  {$M-}

  TPagina = class(TPspBean, IPagina)
  private
    FNote: TObjectList;
    FTitolo, FAvviso, FToken: string;
    function GetConta: Integer;
  public
    constructor Create; override;
    destructor Destroy; override;
    procedure Aggiungi(UnaNota: TNota);
  published
    function Nota(Indice: Integer): TNota;
    property Conta: Integer read GetConta;
    property Titolo: string read FTitolo write FTitolo;
    { un messaggio da mostrare una volta, dopo un reindirizzamento }
    property Avviso: string read FAvviso write FAvviso;
    { il token che ogni modulo inviato con POST deve riportare }
    property Token: string read FToken write FToken;
  end;

implementation

constructor TPagina.Create;
begin
  inherited;
  FNote := TObjectList.Create(True);
end;

destructor TPagina.Destroy;
begin
  FNote.Free;
  inherited;
end;

procedure TPagina.Aggiungi(UnaNota: TNota);
begin
  FNote.Add(UnaNota);
end;

function TPagina.GetConta: Integer;
begin
  Result := FNote.Count;
end;

function TPagina.Nota(Indice: Integer): TNota;
begin
  if (Indice < 0) or (Indice >= FNote.Count) then
    raise Exception.CreateFmt('Pagina.Nota: nessuna nota %d', [Indice]);
  Result := TNota(FNote[Indice]);
end;

end.
