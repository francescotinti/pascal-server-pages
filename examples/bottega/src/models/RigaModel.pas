unit RigaModel;

{ Una riga del carrello. }

{$mode objfpc}{$H+}

interface

uses
  pspbean;

type
  TRiga = class(TPspBean)
  private
    FId, FQuanti, FPrezzo, FGiacenza: Integer;
    FNome, FIndirizzo: string;
    function GetImporto: Integer;
  published
    property Id: Integer read FId;
    property Nome: string read FNome;
    property Indirizzo: string read FIndirizzo;
    property Quanti: Integer read FQuanti;
    property Prezzo: Integer read FPrezzo;
    property Giacenza: Integer read FGiacenza;
    property Importo: Integer read GetImporto;
  end;

function NuovaRiga(AId, AQuanti, APrezzo, AGiacenza: Integer; const ANome, AIndirizzo: string): TRiga;

implementation

function TRiga.GetImporto: Integer;
begin
  Result := FQuanti * FPrezzo;
end;

function NuovaRiga(AId, AQuanti, APrezzo, AGiacenza: Integer; const ANome, AIndirizzo: string): TRiga;
begin
  Result := TRiga.Create;
  Result.FId := AId;
  Result.FQuanti := AQuanti;
  Result.FPrezzo := APrezzo;
  Result.FGiacenza := AGiacenza;
  Result.FNome := ANome;
  Result.FIndirizzo := AIndirizzo;
end;

end.
