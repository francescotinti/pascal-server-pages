{ Ciò che serve a ogni pagina (titolo, avviso, token dei moduli) e l'elenco degli appunti. }
unit paginamodel;

interface

uses
  SysUtils, Generics.Collections, pspbean, notamodel;

type
  { I metodi e le proprietà della sezione published sono ciò che le viste possono usare. }
  TPagina = class(TPspBean)
  private
    FNote: TList<TNota>;
    FTitolo, FAvviso, FToken: string;
    function GetConta: Int;
  public
    constructor Create; override;
    procedure Aggiungi(UnaNota: TNota);
  published
    function Nota(Indice: Int): TNota;
    property Conta: Int read GetConta;
    property Titolo: string read FTitolo write FTitolo;
    { un messaggio da mostrare una volta, dopo un reindirizzamento }
    property Avviso: string read FAvviso write FAvviso;
    { il token che ogni modulo inviato con POST deve riportare }
    property Token: string read FToken write FToken;
  end;

implementation

constructor TPagina.Create;
begin
  inherited Create();
  FNote := TList<TNota>.Create();
end;

procedure TPagina.Aggiungi(UnaNota: TNota);
begin
  FNote.Add(UnaNota);
end;

function TPagina.GetConta: Int;
begin
  Result := FNote.Count;
end;

function TPagina.Nota(Indice: Int): TNota;
begin
  if (Indice < 0) or (Indice >= FNote.Count) then
    raise Exception.Create('Pagina.Nota: nessuna nota ' + IntToStr(Indice));
  Result := FNote[Indice];
end;

end.
