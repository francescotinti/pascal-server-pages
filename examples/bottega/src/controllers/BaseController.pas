unit BaseController;

{ Ciò che fanno tutti i controller della bottega: preparare la testata di ogni vista, leggere
  un numero dalla richiesta, mettere un prodotto nel carrello. }

{$mode objfpc}{$H+}

interface

uses
  pspbean, SitoModel;

type
  { Ciò che fanno tutti: preparare la testata e rifiutare i moduli senza token. }
  TBottegaController = class(TPspController)
  protected
    function Sito: TSito;
    function TestoCarrello: string;
    procedure Mostra(const Titolo, Vista: string);
    procedure NonTrovata;
    function Intero(const Nome: string; Predefinito: Integer): Integer;
    { Mette nel carrello al più la giacenza; restituisce un avviso da mostrare, o ''. }
    function Metti(Id, Quanti: Integer; Somma: Boolean): string;
  end;

implementation

uses
  SysUtils, Variants, ProdottoModel, CarrelloModel;

function TBottegaController.Sito: TSito;
begin
  Result := TSito(Bean('Sito'));
end;

function TBottegaController.TestoCarrello: string;
begin
  Result := VarToStr(GetSession('carrello'));
end;

procedure TBottegaController.Mostra(const Titolo, Vista: string);
var
  S: TSito;
begin
  S := Sito;
  if S.Categorie = 0 then
    S.CaricaCategorie;
  S.Titolo := Titolo;
  S.CarrelloPezzi := CarrelloPezzi(TestoCarrello);
  S.Token := CsrfToken;
  { un avviso lasciato dalla richiesta precedente si mostra una volta sola }
  S.Avviso := VarToStr(GetSession('avviso'));
  if S.Avviso <> '' then
    SetSession('avviso', '');
  View(Vista);
end;

procedure TBottegaController.NonTrovata;
begin
  NotFound;
  Mostra('Pagina non trovata', '404');
end;

function TBottegaController.Intero(const Nome: string; Predefinito: Integer): Integer;
var
  S: string;
begin
  S := Form(Nome);
  if S = '' then
    S := QueryString(Nome);
  if Length(S) > 9 then
    Result := Predefinito
  else
    Result := StrToIntDef(S, Predefinito);
end;

function TBottegaController.Metti(Id, Quanti: Integer; Somma: Boolean): string;
var
  P: TProdotto;
  Testo: string;
begin
  Result := '';
  P := TrovaProdotto(Db, Id, '', '');
  if P = nil then
    Exit('Quel prodotto non è più in catalogo.');
  try
    Testo := TestoCarrello;
    if Somma then
      Inc(Quanti, CarrelloQuanti(Testo, Id));
    if Quanti > P.Giacenza then
    begin
      Quanti := P.Giacenza;
      Result := Format('Di «%s» ne restano solo %d.', [P.Nome, P.Giacenza]);
    end;
    if Quanti < 0 then
      Quanti := 0;
    SetSession('carrello', CarrelloImposta(Testo, Id, Quanti));
  finally
    P.Free;
  end;
end;

end.
